# LicitaRadar

**Open public tenders for your niche, without combing through government portals one by one.**

LicitaRadar watches Brazil's national public procurement portal — the
[PNCP (Portal Nacional de Contratações Públicas)](https://pncp.gov.br) — and turns its
raw open data into something a small business can actually use: a searchable list of
tenders that are **still open for proposals**, filtered for a niche (e.g. marketing,
events, IT services), plus daily e-mail alerts before the deadline.

> 🇧🇷 **Resumo:** o LicitaRadar coleta diariamente as licitações abertas no PNCP, faz busca
> em português (a API oficial ignora filtros de palavra-chave) e manda alertas por e-mail
> para empresas pequenas que querem vender para o governo sem pagar caro por isso.

## Who it is for

- Small and medium Brazilian companies (agencies, event producers, IT and service
  providers) that want to sell to the government but can't afford enterprise
  procurement-monitoring tools.
- Consultants who track tenders for several clients.

## Why

Since Law 14.133/2021, every public purchase in Brazil has to be published on the PNCP,
which exposes a free, open query API. In practice the API is hard to use directly:

- keyword filters are silently ignored — you get every tender, not the ones you asked for;
- results are split by modality and paginated, and the service is slow and flaky;
- dates come in Brasília local time without offsets, values are sometimes `0` (confidential);
- free-text fields occasionally contain personal data (CPF numbers).

LicitaRadar handles all of that once, so users only see relevant, clean opportunities.

## Features

- **Open tenders only.** Every 6 hours LicitaRadar pulls the tenders still open for
  proposals from the PNCP (competitive modalities: pregão, concorrência, dispensa, ...).
- **Search that works in Portuguese.** Keywords with or without accents, stemming
  ("eventos" finds "evento"), `"exact phrases"` and `-exclusions`, ranked by relevance;
  filters by state, modality, estimated value and "closes in N days".
- **Documents and items of each tender.** The tender page lists the edital, termo de
  referência and other files (linked to the PNCP) and the items with quantities and
  estimated values, fetched in the background the first time the page is opened; item
  descriptions become searchable too.
- **Niche presets.** One click for marketing & communication, events or IT
  (`config/niches.yml`).
- **Saved searches and a daily digest.** Save any search and get one e-mail every morning
  with what is new, most urgent deadlines first, with one-click unsubscribe.
- **Watchlist ("Minhas licitações").** Follow any tender with one click, keep private
  notes on it, get an e-mail 1, 3 or 7 days before the proposals deadline (again if the
  agency moves it) and subscribe to the deadlines from Google Agenda, Outlook or Apple
  Calendar through a secret `.ics` URL.
- **Public pages for search engines.** A page per agency (`/orgaos/:cnpj`), per state
  (`/licitacoes/pe`) and per niche (`/nichos/eventos`) with its open tenders and totals,
  public statistics (`/estatisticas`: open tenders and estimated value by state, modality
  and niche, deadlines of the week, inline SVG bars), friendly tender URLs
  (`/licitacoes/42-servico-de-buffet`), titles, descriptions, canonical and Open Graph
  tags, a sitemap of every open tender and a generated `robots.txt`.
- **CSV export** of search results (up to 5,000 rows) and of the watchlist, ready for Excel
  in Portuguese (UTF-8 with BOM, `;`, decimal comma).
- **Webhooks.** The new matches of each saved search can also go to your own system (CRM,
  spreadsheet automation, bot) as a signed JSON `POST`, with retries, a delivery log, a test
  button and protection against internal addresses ([`docs/WEBHOOKS.md`](docs/WEBHOOKS.md)).
- **JSON API v1** with bearer tokens, for integrations and the upcoming React portal:
  tenders, saved searches (and the tenders already sent for each), watchlist, niches,
  modalities and states ([`docs/API.md`](docs/API.md), OpenAPI 3.1 in
  [`docs/openapi.yaml`](docs/openapi.yaml)).
- **Built to run unattended.** Retries at three levels, an alert e-mail when the sync keeps
  failing, an admin status page (`/status`, also as JSON for uptime monitors) and a
  production Docker image smoke-tested in CI ([`docs/DEPLOY.md`](docs/DEPLOY.md)).
- **Privacy by default.** CPF numbers masked before storage, hashed passwords and API
  tokens, rate-limited login and API.

## Screenshots

> Screenshots will be added after the first public deploy. Until then, run the app locally
> with the fictional seed data (`bin/rails db:seed`) to see every page.

| Page | Path |
| --- | --- |
| Home (search box, niches, numbers) | `/` |
| Results with filters | `/licitacoes?niche=eventos` |
| Tender detail with deadline countdown | `/licitacoes/:id-slug` |
| Agency page | `/orgaos/:cnpj` |
| State and niche landing pages | `/licitacoes/pe`, `/nichos/eventos` |
| Public statistics | `/estatisticas` |
| Sitemap (index) | `/sitemap.xml` |
| Saved searches | `/saved_searches` |
| Webhooks and their delivery log | `/webhooks` |
| Watched tenders, notes and calendar link | `/minhas-licitacoes` |
| Daily digest e-mail (preview) | `/rails/mailers/digest_mailer/daily` |
| Deadline reminder e-mail (preview) | `/rails/mailers/reminder_mailer/deadlines` |
| Webhook turned off e-mail (preview) | `/rails/mailers/webhook_mailer/disabled` |
| Admin status | `/status` |

## Architecture

```mermaid
flowchart LR
  PNCP[("PNCP public API<br/>pncp.gov.br")]

  subgraph app["LicitaRadar (one Rails 8.1 app, one Docker image)"]
    direction TB
    Client["lib/pncp<br/>client · normalizer · CPF scrubber<br/>(plain Ruby)"]
    Sync["Tenders::Sync<br/>SyncOpenTendersJob"]
    Search["Tenders::Search<br/>(full-text + filters)"]
    Matcher["SavedSearches::Matcher<br/>SavedSearches::Digest"]
    Web["Web UI<br/>(Hotwire)"]
    API["JSON API v1<br/>(bearer tokens)"]
    Hooks["Webhooks<br/>(signed POST, retries)"]
    Status["/status"]
    Queue["Solid Queue<br/>recurring: sync 6/6 h, digest 07:00,<br/>deadline reminders 07:30"]
  end

  DB[("PostgreSQL<br/>tenders (tsvector + GIN), users,<br/>saved searches, notifications,<br/>watches, sync runs, Solid Queue tables")]
  SMTP["SMTP provider"]
  Users(["Users / integrations"])
  Portal(["React portal<br/>(Phase 2)"])

  PNCP -->|"open tenders, paginated"| Client --> Sync -->|"upsert"| DB
  Queue -->|"runs"| Sync
  Queue -->|"runs"| Matcher
  Search --> DB
  Matcher --> Search
  Matcher -->|"daily digest, admin alerts"| SMTP
  Matcher -->|"saved_search.matches"| Hooks
  Hooks -->|"HTTPS"| Receivers(["Users' systems<br/>(CRM, bots)"])
  Web --> Search
  API --> Search
  Status --> DB
  Users --> Web
  Users --> API
  Portal -.-> API
```

## Status

✅ **v0.2.0, Nov 29, 2026** — core product (sprint 1) plus launch readiness, documents
and items, watchlist, public pages, webhooks and a complete API v1 (sprint 2). Next: the
first public deploy and the React portal (Phase 2). See [`ROADMAP.md`](ROADMAP.md),
[`CHANGELOG.md`](CHANGELOG.md) and the sprint logs and reports in [`docs/sprint/`](docs/sprint).

| Area | State |
| --- | --- |
| PNCP API client (pagination, retries, 204 handling) | ✅ done, tested |
| Record normalization (Brasília times, decimals, CNPJ, public URL) | ✅ done, tested |
| LGPD: CPF masking in free-text fields | ✅ done, tested |
| Persistence (`tenders` with Portuguese full-text column) + idempotent sync | ✅ done, tested |
| Sync retries, admin alert e-mail, status page | ✅ done, tested |
| Search (accent-insensitive, ranked) + niche presets + public UI | ✅ done, tested |
| Recurring schedule: sync every 6 h, digest at 07:00 (Solid Queue) | ✅ done, tested |
| Accounts (sign-up, login, password reset) + saved searches + match engine | ✅ done, tested |
| Daily e-mail alerts (one digest per user, unsubscribe links) | ✅ done, tested |
| Watchlist, private notes, deadline reminders, calendar feed, CSV export | ✅ done, tested |
| Public agency, state and niche pages, statistics, SEO (sitemap, canonical, Open Graph) | ✅ done, tested |
| Webhooks with signatures, retries, delivery log and SSRF protection ([`docs/WEBHOOKS.md`](docs/WEBHOOKS.md)) | ✅ done, tested |
| JSON API v1 with bearer tokens ([`docs/API.md`](docs/API.md), [`docs/openapi.yaml`](docs/openapi.yaml)) | ✅ done, tested |
| Production Docker image + deploy guide ([`docs/DEPLOY.md`](docs/DEPLOY.md)) | ✅ done, smoke-tested in CI |
| React portal | 🗓️ planned (Phase 2) |

## Built with

- **Ruby 3.3 / Rails 8.1** (Hotwire, Propshaft, import maps — no Node build step)
- **PostgreSQL** (Portuguese full-text search)
- **Minitest** + WebMock, **RuboCop** (rails-omakase), **Brakeman**
- GitHub Actions CI

The PNCP integration lives in [`lib/pncp`](lib/pncp) as plain Ruby with **no Rails
dependency**, so it can be tested and reused on its own.

## Getting started

Requirements: Ruby 3.3.13, PostgreSQL 14+.

```bash
git clone https://github.com/Dhonatan/licitaradar.git
cd licitaradar
cp .env.example .env        # adjust DB credentials if needed
bin/setup                   # installs gems and prepares the database
bin/rails server            # http://localhost:3000
```

Try the PNCP client against the real API (no database needed):

```bash
bin/pncp-probe          # open "Pregão Eletrônico" tenders
bin/pncp-probe 8 PE     # open "Dispensa" tenders in Pernambuco
```

No access to the PNCP? Load 30 fictional tenders and open http://localhost:3000/licitacoes:

```bash
bin/rails db:seed
```

Load open tenders into your local database:

```bash
bin/rails pncp:sync                  # every competitive modality
MODALITIES=6,8 bin/rails pncp:sync   # only Pregão Eletrônico and Dispensa
```

Run the background jobs and the recurring schedule (`config/recurring.yml`: sync every
6 hours, daily digest at 07:00 Brasília time):

```bash
bin/jobs
```

Preview the daily digest e-mail at http://localhost:3000/rails/mailers/digest_mailer/daily.

The JSON API (`/api/v1`) is documented in [`docs/API.md`](docs/API.md) and
[`docs/openapi.yaml`](docs/openapi.yaml); create a token while signed in at
http://localhost:3000/api_tokens. Webhooks are set up at http://localhost:3000/webhooks
(they only accept public https URLs — use a tunnel to test locally, see
[`docs/WEBHOOKS.md`](docs/WEBHOOKS.md)).

## Deploying

One Docker image, one PostgreSQL database, an SMTP provider. Step-by-step for Render,
Fly.io, Kamal or any Docker host, the environment variables and the post-deploy checklist
are in [`docs/DEPLOY.md`](docs/DEPLOY.md).

```bash
docker build -t licitaradar .
docker run -p 3000:3000 -e DATABASE_URL=... -e SECRET_KEY_BASE=... -e APP_HOST=... \
  -e SOLID_QUEUE_IN_PUMA=1 licitaradar
```

## Running tests

```bash
bin/test-lib            # fast, framework-independent tests (plain Ruby + Minitest)
bin/rails test          # full suite (needs PostgreSQL)
bin/rubocop             # style
bin/brakeman            # security scan
```

## Project layout

```
lib/pncp/            PNCP API clients (consultation + integration), normalizers, PII scrubber (no Rails)
lib/webhooks/        webhook signatures, SSRF address guard and HTTP sender (no Rails)
app/                 Rails app (models, jobs, controllers, views)
app/services/        Tenders::Sync (PNCP → database), Tenders::FetchDetails (documents and
                     items of one tender) and Tenders::Search (query object)
app/services/saved_searches/  SavedSearches::Matcher (what a saved search should alert about)
                     and SavedSearches::Digest (one user's daily e-mail)
app/services/watches/  Watches::DeadlineReminder (one user's reminder e-mail) and
                     Watches::Calendar (iCalendar feed); Tenders::CsvExport (CSV downloads)
app/services/webhooks/  Webhooks::Dispatcher and Webhooks::Events (webhook deliveries)
app/controllers/api/ JSON API v1 (serializers in app/serializers/api/)
config/recurring.yml recurring jobs (Solid Queue)
config/locales/      Portuguese UI messages (English fallback)
config/niches.yml    niche presets (keywords per line of business)
public/              static error pages (404, 422, 500, ...) in Portuguese
test/lib/            tests for lib/ — run with bin/test-lib
test/                Rails tests
docs/                API (+ OpenAPI spec), webhooks, deploy guide, development guide, performance notes
docs/sprint/         day-by-day plan, log and reports of the sprints
Dockerfile           production image (bin/docker-entrypoint prepares the database)
```

## Data & privacy

- Only **public** procurement data from the PNCP is collected (open government data,
  Lei 14.133/2021, art. 174).
- CPF numbers found in free-text fields are masked before storage.
- Account passwords are stored only as bcrypt hashes; login, sign-up and password reset
  requests are rate limited.
- API tokens are stored only as SHA-256 hashes and shown once; every digest e-mail has
  unsubscribe links (and one-click `List-Unsubscribe` headers) that work without a login.
- Webhooks only call public https addresses (checked again before every request, no
  redirects) and every request is signed, so receivers can reject forged ones.
- The repository contains **only fictional sample data** (see `test/fixtures`).

## Contributing

Issues and pull requests are welcome. Please run `bin/test-lib`, `bin/rails test` and
`bin/rubocop` before opening a PR.

## License

[MIT](LICENSE) © 2026 Dhonatan
