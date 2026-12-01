# Roadmap

Work is organized in phases. Phase 1 is a one-week bootstrap sprint (day-by-day plan in
[`docs/sprint/PLAN.md`](docs/sprint/PLAN.md)); everything after it is the work ahead.

## Phase 1 — Core product (Nov 17–22, 2026)

- [x] Rails 8.1 skeleton, CI (lib tests, Rails tests, RuboCop, Brakeman)
- [x] PNCP API client: pagination, retries with backoff, 204 handling
- [x] Normalizer: Brasília times, decimals, CNPJ, public PNCP URL
- [x] LGPD: mask CPF numbers in free text
- [x] `tenders` table with Portuguese full-text search column
- [x] Idempotent sync (upsert by PNCP control number) + `SyncRun` audit log
- [x] Public search page: keywords, state, modality, value range, "closing soon"
- [x] Niche presets (marketing & communication, events, IT services)
- [x] Accounts, saved searches and match engine
- [x] Daily digest e-mail + recurring jobs (Solid Queue)
- [x] JSON API v1 (token auth) for the future portal ([`docs/API.md`](docs/API.md))
- [x] Seeds with fictional data
- [x] Sync retries, admin alert e-mail, status page, friendly error pages
- [x] Docker image, deploy guide ([`docs/DEPLOY.md`](docs/DEPLOY.md))

Released as **v0.1.0** ([`CHANGELOG.md`](CHANGELOG.md)); sprint report in
[`docs/sprint/REPORT.md`](docs/sprint/REPORT.md).

## Sprint 2 — Launch readiness and engagement (Nov 25–29, 2026)

- [x] E-mail confirmation before the first digest ([#2](https://github.com/Dhonatan/licitaradar/issues/2))
- [x] Error reporting service ([#6](https://github.com/Dhonatan/licitaradar/issues/6))
- [x] Archive tenders closed for a long time ([#4](https://github.com/Dhonatan/licitaradar/issues/4))
- [x] Tender documents and items from the PNCP, searchable items
- [x] Watchlist, deadline reminders, private notes, calendar feed, CSV export
- [x] Public agency, state and niche pages, statistics, SEO (sitemap, canonical, Open Graph)
- [x] Webhooks for saved search alerts ([`docs/WEBHOOKS.md`](docs/WEBHOOKS.md))
- [x] API v1 completion: `PATCH` saved searches, sent tenders per search, niches,
      modalities and states ([#3](https://github.com/Dhonatan/licitaradar/issues/3)), OpenAPI 3.1 spec

Released as **v0.2.0**; report in [`docs/sprint/REPORT-2.md`](docs/sprint/REPORT-2.md).

## Before a public launch

- [ ] First deploy with real configuration, live sync check, screenshots ([#7](https://github.com/Dhonatan/licitaradar/issues/7))
- [ ] Shared cache store for rate limits with more than one web container ([#5](https://github.com/Dhonatan/licitaradar/issues/5))
- [ ] Check against the real PNCP: documents/items endpoints, sync volumes

## Phase 2 — React portal ([#1](https://github.com/Dhonatan/licitaradar/issues/1))

- [ ] React + TypeScript single-page portal consuming the JSON API (typed client generated
      from [`docs/openapi.yaml`](docs/openapi.yaml))
- [ ] Browser-safe authentication for the portal (session or short-lived tokens instead of
      personal API tokens), CORS if served from another origin
- [x] API additions for the portal: `PATCH` saved searches, niches, modalities and states
      lists ([#3](https://github.com/Dhonatan/licitaradar/issues/3))
- [ ] Dashboard: open opportunities, deadlines calendar, saved searches, watchlist
- [x] Tender detail with documents list (PNCP `/arquivos` endpoint) — in the API since v0.2.0
- [ ] Shareable filtered views for consultants and their clients
- [ ] Manage webhooks and API tokens through the API

## Phase 3 — Deeper data

- [ ] Download and index tender documents (edital PDFs) for full-text search
- [ ] Results: who won, at what price (contracts and price registration minutes)
- [ ] Market analysis per niche: average prices, most active agencies, competitors
- [ ] Coverage report: which municipalities are (not yet) publishing on the PNCP

## Phase 4 — Business

- [ ] Plans and billing (free tier + paid alerts)
- [ ] WhatsApp / Telegram alerts
- [ ] Document checklist and certificate expiry reminders (CND, FGTS, etc.)
- [ ] Team accounts for consultancies

## Ideas / backlog

- i18n of the UI (pt-BR first, English and Spanish later)
- Background prefetch of documents and items of open tenders (complete item search)
- Encrypt webhook secrets at rest (Active Record encryption); webhooks without the e-mail
  digest; more events (deadline reminders, watched tender changed)
- Agency filter in the search and the API; hand-written intros for landing pages
- Open Graph image for link previews
