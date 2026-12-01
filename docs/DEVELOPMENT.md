# Development guide

Read `README.md` for what the product is. The active plan is `docs/sprint/PLAN.md` and
progress is logged in `docs/sprint/LOG.md`.

## Ground rules

- Ruby 3.3.13, Rails 8.1, PostgreSQL. Hotwire/import maps, plain CSS — **no Node build**.
- Style: rubocop-rails-omakase (double quotes, spaces inside array brackets: `[ 1, 2 ]`,
  `private` with indented methods below it).
- `lib/pncp/` must stay **framework-independent** (stdlib only). Its tests live in
  `test/lib/` and run with `ruby bin/test-lib`.
- Never hit the real PNCP API in tests: use `PncpTestSupport::FakeTransport` (lib tests) or
  WebMock (Rails tests) with the fictional fixtures in `test/fixtures/files/pncp/`.
- Never commit secrets or real personal data. Fixtures use fictional agencies and CNPJs
  like `00000000000191`.
- Small, focused commits with clear messages (conventional prefixes: `feat:`, `fix:`,
  `test:`, `docs:`, `chore:`, `refactor:`, `ci:`).

## Offline work and generated files

If your environment cannot reach rubygems.org or pncp.gov.br:

- Run `ruby bin/test-lib` locally (no gems needed) for anything in `lib/`.
- Rails code is verified by GitHub Actions. After pushing, check the run with the GitHub
  API (`/repos/Dhonatan/licitaradar/actions/runs`) and fix failures before moving on.
- CI regenerates `Gemfile.lock` and `db/schema.rb` and commits them back to `main` as
  `github-actions[bot]`. **Always `git pull --rebase origin main` before starting work.**
- Do not hand-edit `db/schema.rb` or `Gemfile.lock`; write migrations / edit the Gemfile.
- Adding a gem: edit the `Gemfile` only. Every CI job runs `bundle lock` before
  installing (setup-ruby uses deployment mode when a lockfile exists, which would reject a
  changed Gemfile), and the Rails job commits the updated `Gemfile.lock`.

## Domain notes

- `/v1/contratacoes/proposta` = tenders with proposals still open (needs `dataFinal`,
  `codigoModalidadeContratacao`, `pagina`). It does **not** accept `dataInicial`.
- `/v1/contratacoes/publicacao` = tenders published in a window (`dataInicial`, `dataFinal`).
- HTTP 204 means "no results". Page size max is 500.
- Keyword filters are ignored by the API — search happens in our database.
- Dates are Brasília local time without offset; `valorTotalEstimado == 0` usually means
  a confidential estimate, not a free purchase.
- Public page of a tender: `https://pncp.gov.br/app/editais/{cnpj}/{ano}/{sequencial}`.

## Tender documents and items

- `Pncp::IntegrationClient` (`lib/pncp/`) reads the public GET endpoints of the PNCP
  **integration** API (`https://pncp.gov.br/api/pncp`, "Manual de Integração", 11.8 and
  11.13): `/v1/orgaos/{cnpj}/compras/{ano}/{sequencial}/arquivos` (not paginated) and
  `.../itens?pagina=&tamanhoPagina=` (a plain list without totals: read until a short or
  repeated page, 50 per page, at most 40 pages). The manual describes the fields under
  `documentos`/`itens`; the API answers a bare JSON array — both are accepted.
  `Pncp::HttpClient` holds the retries shared with `Pncp::Client`; `Pncp::Values` the
  parsing shared by the normalizers.
- `DocumentNormalizer` / `ItemNormalizer` map to `tender_documents` / `tender_items`
  (unique per tender + `sequence` / `number`, `ON DELETE CASCADE` with the tender).
  Documents with `statusAtivo: false` are dropped; item values sent as 0 with
  `orcamentoSigiloso: true` become nil ("sigiloso").
- Details are fetched **on demand**: the tender page has a lazy Turbo Frame
  (`/tenders/:id/details`) and `GET /api/v1/tenders/:id` asks for them too; both call
  `Tender#request_details_fetch`, which enqueues `FetchTenderDetailsJob` when the details
  were never fetched or `source_updated_at` changed since (`details_source_updated_at`), at
  most once per `Tender::DETAILS_REQUEST_INTERVAL` (conditional UPDATE on
  `details_requested_at`). The frame polls every 3 s (Stimulus `frame-reload`, up to
  `TendersController::MAX_DETAILS_POLLS`) while nothing was fetched; stale details are
  shown while the refresh runs. The sync never fetches details.
- `Tenders::FetchDetails` replaces the rows (upsert + delete what disappeared) and copies
  item descriptions to `tenders.items_text` (max 50,000 chars) for search.
  `FetchTenderDetailsJob` retries `Pncp::Error` twice (2 min apart) and reports the last
  failure; 4xx answers are reported without retrying.
- Tests stub the endpoints with `stub_tender_details(tender)` and build addressable tenders
  with `create_fetchable_tender` (`test/test_helpers/pncp_details_test_helper.rb`).

## Search notes

- `tenders.searchable` is a stored generated `tsvector` (Portuguese config) over object,
  additional info, agency and unit names (weight A) and `items_text` (weight D, so item
  matches rank lower), with accents folded by `translate()`.
  `unaccent()` can't be used there (not immutable) and custom SQL functions or text
  search configurations would not survive `db/schema.rb`. Any query text must be folded
  with `Tender.fold_accents` before reaching `websearch_to_tsquery`/`to_tsquery`.
- `Tenders::Search` is the single entry point for searching (UI today; API and saved
  searches later). It only returns tenders open for proposals.
- Niche presets live in `config/niches.yml`. Portuguese stemming is aggressive: check
  new keywords with `SELECT to_tsvector('portuguese', 'palavra')` — e.g. "publicidade"
  and "pública" share the stem `public`, so niches use phrases instead of that word.
- `bin/rails db:seed` loads 30 fictional tenders (idempotent) for working offline.

## Accounts and saved searches

- Authentication is the Rails 8 generator's design, written by hand: `User`
  (`has_secure_password`, e-mail normalized to lowercase), `Session` rows referenced by a
  signed http-only cookie, `Current.user`, and the `Authentication` concern. **Every
  controller requires login by default**; public ones call `allow_unauthenticated_access`.
- Login, sign-up and password-reset requests are rate limited (10 per 3 minutes per IP)
  with Rails' `rate_limit`, which counts in `Rails.cache`. Tests use a memory store that is
  cleared before every integration test; in production the cache must be shared by all
  app processes (the default file store is, on a single host).
- Integration tests sign in with `sign_in_as(user)` (no login request, so no rate limit);
  `create_user` and `create_open_tender` live in `test/test_helpers/`.
- The default locale is `pt-BR` (`config/locales/pt-BR.yml`: validation messages and
  attribute names). Missing keys fall back to Rails' English, so number/date helpers keep
  their explicit formats — add Portuguese keys only for what the UI shows.
- E-mail confirmation: `users.confirmed_at` is nil until the link of
  `EmailConfirmationsMailer#confirm` is opened (`generates_token_for :email_confirmation`,
  3 days; the token embeds `email_address` and `unconfirmed_email`, so it dies when either
  changes). Sign-up sends it; `/email_confirmations/new` resends it (same answer for any
  address); signed-in unconfirmed users see a banner with a resend button. Changing the
  e-mail on `/account` (current password required) stores the new address in
  `unconfirmed_email`: login and alerts keep the old one until the new one is confirmed.
  A password reset also confirms the address. **Only confirmed users get alerts**
  (`SavedSearch.notifiable` joins `User.confirmed`). `create_user` in tests makes confirmed
  users unless `confirmed: false`.
- `SavedSearch` stores the `Tenders::Search` params: `query` (= `q`), `niche_slug`
  (= `niche`) and the other filters in `filters` jsonb. They are normalized by
  `Tenders::Search` before validation; `saved_search.search` rebuilds the search.
- `SavedSearches::Matcher` = matches of the saved search (open tenders only) that were
  published, updated on the PNCP or first synced since `last_notified_at` (no limit when
  nil) and have no `Notification` row for that search yet. `Notification.record!` writes
  those rows in bulk; the unique index guarantees a tender is never alerted twice per search.

## Daily digest and background jobs

- `SavedSearches::Digest.new(user)` builds one e-mail per user: a section per active
  saved search with `notify_daily`, the 20 most urgent new matches plus a count of the
  rest. `#deliver` sends `DigestMailer#daily` (with `deliver_now`: the sections are not
  serializable and the job already runs in the background), records the tenders shown
  as `Notification`s and sets `last_notified_at` = the moment the matches were looked up,
  for every checked search (even without news). Matches beyond the 20 are **not** recorded
  and fall out of the "since" window: the e-mail says how many there were and links to the
  full results.
- `SendDailyDigestsJob` loops over the users with notifiable searches; one failing user is
  reported to `Rails.error` and does not stop the others. Re-running it only sends news.
- Unsubscribe: `generates_token_for :digest_unsubscribe` (saved search) and
  `:digest_unsubscribe_all` (user); `/unsubscribe/:token` shows a confirmation on GET and
  unsubscribes on POST (also the RFC 8058 one-click POST, so that action skips CSRF).
- Solid Queue runs jobs in production with its tables **in the primary database** (the
  `CreateSolidQueueTables` migration mirrors the gem's `queue_schema.rb`; no
  `connects_to`). When upgrading `solid_queue`, check its release notes for schema changes
  and add a migration. Development keeps the default async adapter; run `bin/jobs` to try
  the recurring schedule. `test/config/recurring_schedule_test.rb` validates
  `config/recurring.yml` with Solid Queue itself and checks the run times.

## Watchlist, reminders, notes, calendar and CSV

- `Watch` = user + tender (unique, at most `Watch::MAX_PER_USER` = 500 per user), with the
  private `note` (plain text, 5,000 chars, blank stored as nil) and the reminder columns.
  `Watch.watch!(user, tender)` is the idempotent way to create one. `Watch` is in
  `Tenders::Archive::KEPT_WHEN_REFERENCED_BY`: watched tenders are never archived.
- "Acompanhar" is `POST/DELETE /licitacoes/:tender_id/watch` (`WatchesController`), answered
  with `watches/toggle.turbo_stream.erb` (swaps `dom_id(tender, :watch)` and, on the tender
  page, the note container `dom_id(tender, :watch_note)`); without Turbo it redirects back.
  Signed-out visitors get a link to `GET /licitacoes/:id/watch`, which requires login and then
  redirects to the tender. The results page loads the watched ids of the page in one query.
- "Minhas licitações" is `/minhas-licitacoes` (`watches_path`), ordered by
  `Watch.by_deadline` (open first by deadline, then closed, then no deadline). Status
  badges come from `Tender#proposals_status` (`open`, `closing_today`, `closed`,
  `unknown`), shared with the API.
- Notes: `Watches::NotesController` (`/licitacoes/:tender_id/watch/note`, show/edit/update)
  inside the Turbo Frame `dom_id(watch, :note)`; frame requests get the partial
  `watches/notes/_note`, plain requests a normal page and a redirect to the tender.
- Deadline reminders: `users.deadline_reminder_days` (0 = off, 1, 3 default, 7; set on
  "Minha conta" through `ReminderSettingsController`). `Watch.due_for_reminder(days, now)`
  = open tenders closing by the end of the day `days` calendar days ahead whose
  `reminded_close_at` differs from the current deadline. `Watches::DeadlineReminder`
  sends one e-mail per confirmed user (`ReminderMailer#deadlines`, with the notes) and
  stores the deadline each watch was reminded about only after the e-mail left.
  `SendDeadlineRemindersJob` runs daily at 07:30 (`config/recurring.yml`).
- Calendar: `users.calendar_token` (`has_secure_token`, 32 chars) and
  `GET /calendario/:token.ics` (`CalendarFeedsController`, no login — the token is the
  secret; 404 otherwise). `Watches::Calendar` writes RFC 5545 by hand (CRLF, TEXT escaping,
  folding at 75 octets): one event per watched deadline from 30 days ago on, the 30
  minutes before the deadline, UID `licitaradar-user-<id>-tender-<id>`. Notes are never
  included. `POST /calendar_token` regenerates the token.
- CSV: `Tenders::CsvExport` yields the BOM + header and then rows read in offset batches
  of 500 from an **ordered** relation (`Tenders::Search#ordered_scope`, or
  `user.watches.by_deadline` with `notes: true`), at most 5,000 rows. `;` separator,
  decimal comma, `dd/mm/aaaa hh:mm`, formula-looking text prefixed with `'`. The
  `CsvStreaming` concern sets the download headers and assigns the enumerator to
  `response_body` (with `Last-Modified`, so `Rack::ETag` does not buffer it). The results
  CSV (`/licitacoes.csv?...`) requires login and is rate limited (20 per 10 minutes per user);
  the watchlist CSV is `/minhas-licitacoes.csv`.

## Public pages and SEO

- URLs are in Portuguese. The search is `/licitacoes` and a tender is
  `/licitacoes/:id-slug` (`Tender#to_param`, slug from the object, at most 80 chars).
  Only the id is used to find it, so `TendersController#show` redirects (301) the bare id
  and outdated slugs to the current URL. Old `/tenders...` URLs (sent in e-mails) redirect
  to `/licitacoes...` in `config/routes.rb`. The API keeps plain ids in its own links.
- State landing pages share the prefix: `/licitacoes/:uf` (two letters, lower case; upper
  case redirects) is declared before the tender routes, whose ids must start with a digit.
  Niche pages are `/nichos/:slug`. Both include the `LandingPage` concern: a fixed
  `Tenders::Search` (sort by deadline, paginated), `Tenders::Totals` and the
  `landing_pages/_directory` links to every state and niche (also on the home page).
- `Agency` is not a table: `Agency.find(cnpj)` reads the agency from its tenders (name of
  the most recently updated one, the city/UF where most of them are; index on
  `tenders.agency_cnpj`). `/orgaos/:cnpj` takes the 14 digits; `agency_link(tender)` links
  agency names everywhere (plain text without a valid CNPJ).
- `/estatisticas`: `Tenders::Statistics.cached` computes plain hashes once per Brasília date
  (`Rails.cache`, 1 day). Bars are inline SVG (`stat_bar`), no JavaScript or inline styles.
- Every public page sets `content_for :title` and `content_for :meta_description`; the
  layout builds the description, the canonical URL (public host + path, only `page` kept),
  Open Graph tags and `meta robots` (`content_for :robots`; filtered or paginated search
  results are `noindex, follow`). Helpers are in `ApplicationHelper`.
- Absolute URLs for search engines use `public_base_url`: `https://APP_HOST` in production
  (`config.x.public_base_url`), the request's base URL elsewhere.
- `/sitemap.xml` is a sitemap index of `/sitemaps/paginas.xml` (home, statistics, states,
  niches), `/sitemaps/orgaos-N.xml` (agencies with open tenders) and
  `/sitemaps/licitacoes-N.xml` (open tenders only), `SitemapsController::URLS_PER_FILE`
  (10,000) per file. `/robots.txt` is generated (`RobotsController`): it keeps private
  pages, filtered searches, exports and detail frames out and points to the sitemap.
  **New public pages must be added to the sitemap; new private paths to robots.txt.**

## JSON API

- `Api::V1::BaseController < ActionController::API`: no cookies/CSRF; `Authorization:
  Bearer <token>` resolved by `ApiToken.authenticate` (SHA-256 digest lookup, `last_used_at`
  written at most once a minute); `rate_limit` 300 / 5 min per token; JSON errors
  `{ error: { code, message, details } }`; `wrap_parameters false` (bodies must use the
  `saved_search` root key).
- Serializers are plain Ruby classes in `app/serializers/api/v1/` taking the record and
  the controller (for URL helpers). Decimal values are strings; times ISO 8601.
- Tender filters are exactly `Tenders::Search`'s; invalid values are ignored and
  `meta.filters` echoes what was applied. Saved search criteria use the same names
  (`q` ↔ `query`, `niche` ↔ `niche_slug`).
- Update `docs/API.md` with every API change.

## Webhooks

- Documented for users in `docs/WEBHOOKS.md`. Framework-independent parts live in
  `lib/webhooks/` (tested by `ruby bin/test-lib`): `Signature` (HMAC-SHA256 of
  `"<t>.<body>"`), `AddressGuard` (https only, every resolved address must be public) and
  `HttpSender` (connects to the checked address via `Net::HTTP#ipaddr=`, no proxy, no
  redirects, timeouts and read limits).
- `WebhookEndpoint` (max 5 per user, secret `whsec_…`, `active`, failure streak) and
  `WebhookDelivery` (the exact signed JSON body, status, attempts, response). Deliveries
  have no `tender_id`, so `Tenders::Archive` ignores them; finished ones older than 30 days
  are pruned when new ones are created.
- `SavedSearches::Digest#deliver` → `Webhooks::Dispatcher.saved_search_matches` (one event
  per section, same event id for every endpoint) → `DeliverWebhookJob` →
  `WebhookDelivery#attempt!`, which re-enqueues itself with `RETRY_DELAYS` and, after the
  last failure, calls `WebhookEndpoint#record_failure!` (turns it off at 5 in a row and
  sends `WebhookMailer#disabled`).
- **Tests never use DNS:** `WebhooksTestHelper` replaces `Webhooks::AddressGuard.resolver`
  (every host is a public address except `interno.example.com` and
  `nao-existe.example.com`); stub endpoint URLs with WebMock. `create_webhook_endpoint`
  builds one.

## Sync reliability

- Three layers of retries: `Pncp::Client` retries each request (429/5xx/network errors,
  exponential backoff); `Tenders::Sync` isolates modalities (one failing modality is a
  failed `SyncRun`, the others continue); `SyncOpenTendersJob` re-enqueues itself for the
  failed modalities only (`attempt` 2 after 15 min, 3 after 45 more) and, when the last
  attempt fails, reports `SyncOpenTendersJob::SyncFailed` to `Rails.error` and e-mails
  `ADMIN_EMAIL` (`AdminMailer#sync_failed`; nothing is sent when it is unset).
- `SyncRun#attempt` says which try a run was. Runs left `running` for more than
  `SyncRun::ABANDONED_AFTER` (a process died mid-sync) are closed as failed at the start
  of the next sync.
- Tests that need a failing modality stub HTTP 400: the client does not retry it, so no
  backoff sleeps slow the suite down. `with_env` (test/test_helpers) sets ENV variables
  for one block.
- `/status` (`StatusController`, `SystemStatus`) shows the latest run and last success
  per modality, counts and the Solid Queue queue, behind HTTP basic auth with
  `STATUS_USERNAME`/`STATUS_PASSWORD` (404 when they are unset). A modality is healthy
  when its latest run did not fail and it succeeded in the last `SystemStatus::STALE_AFTER`
  (12 h). `/status.json` answers 503 when any competitive modality is unhealthy, for
  uptime monitors.

## Archiving old tenders

- `Tenders::Archive` deletes tenders whose proposals closed more than `ARCHIVE_AFTER_DAYS`
  (default 180) days ago — or, without a closing date, last updated that long ago — in
  batches with `delete_all`. Tenders referenced by any model in
  `Tenders::Archive::KEPT_WHEN_REFERENCED_BY` (`Notification`, `Watch`) are kept so old
  digest links keep working. **Every new table with a `tender_id` (watchlists, documents,
  items...) must be added there or decide explicitly to cascade.**
- `ArchiveOldTendersJob` runs it weekly (`config/recurring.yml`, Sundays 03:15) and logs
  the counts; `bin/rails tenders:archive` runs it by hand.

## Error reporting

- Report handled errors with `Rails.error.report(error, handled: true, context: { ... })`.
  `ErrorReporting` (`lib/error_reporting.rb`, required by its initializer because it is
  needed at boot — it is ignored by the autoloader) logs every report and forwards it to
  Sentry when `SENTRY_DSN` is set (`config/initializers/sentry.rb`). Context keys matching
  `config.filter_parameters` are filtered; records and jobs are logged as `User#12` /
  `SomeJob (job <id>)`. Keep e-mail addresses and tokens out of exception messages.
