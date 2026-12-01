# Relatório do Sprint 2 (25 a 29 de novembro de 2026)

**Resultado:** o LicitaRadar chega à **v0.2.0**. Além do produto central do sprint 1, agora
tem confirmação de e-mail, relatório de erros (Sentry opcional), arquivamento de licitações
antigas, documentos e itens de cada edital (com busca nos itens), lista de licitações
acompanhadas com notas, lembretes de prazo e feed de calendário, exportação CSV, páginas
públicas por órgão, estado e nicho, estatísticas, SEO completo, **webhooks** assinados e
uma **API v1 completa** descrita em **OpenAPI 3.1**. Os cinco dias planejados foram
entregues sem tarefas adiadas, e a `main` termina o sprint **verde** em todos os jobs do CI.

Como no sprint 1, tudo foi verificado por testes automatizados (WebMock + fixtures
fictícias) e pelo GitHub Actions. O app **ainda não rodou contra o PNCP real nem foi
publicado**: o primeiro deploy ([#7](https://github.com/Dhonatan/licitaradar/issues/7))
continua sendo o passo mais importante antes de novas funcionalidades.

---

## 1. O que foi construído, por dia

### Dia 6 (qua, 25/11) — Preparação para o lançamento
- **Confirmação de e-mail** ([#2](https://github.com/Dhonatan/licitaradar/issues/2)):
  `confirmed_at` e `unconfirmed_email` em `users`, link assinado válido por 3 dias, e-mail
  no cadastro, página para reenviar, aviso para contas não confirmadas e página "Minha
  conta" com troca de e-mail (o endereço novo só vale depois de confirmado). Resumos
  diários e lembretes só vão para endereços confirmados.
- **Relatório de erros** ([#6](https://github.com/Dhonatan/licitaradar/issues/6)):
  `ErrorReporting` registra no log todo `Rails.error.report` (com contexto filtrado) e envia
  ao Sentry quando `SENTRY_DSN` existe.
- **Arquivamento** ([#4](https://github.com/Dhonatan/licitaradar/issues/4)):
  `Tenders::Archive` + job semanal (domingo 03:15) apagam licitações encerradas há mais de
  180 dias que não foram alertadas nem estão acompanhadas.
- Contadores da página inicial em cache por 5 minutos.

### Dia 7 (qui, 26/11) — Documentos e itens dos editais
- `Pncp::IntegrationClient` (API de integração do PNCP: `/arquivos` e `/itens` paginados),
  `DocumentNormalizer` e `ItemNormalizer`, com código HTTP e de conversão compartilhado
  (`Pncp::HttpClient`, `Pncp::Values`).
- Tabelas `tender_documents` e `tender_items`, `Tenders::FetchDetails` e
  `FetchTenderDetailsJob`: busca **sob demanda** (primeira visita à página ou à API),
  renovada quando o PNCP altera a licitação, no máximo uma vez a cada 10 minutos.
- Página da licitação com "Documentos do edital" e "Itens" num Turbo Frame preguiçoso que
  se recarrega enquanto a busca acontece.
- Descrições dos itens entram na busca (`items_text`, peso menor que o objeto).
- `documents` e `items` em `GET /api/v1/tenders/:id`.

### Dia 8 (sex, 27/11) — Acompanhamento, lembretes, notas e exportação
- Botão **"Acompanhar"** (Turbo Stream) e página **"Minhas licitações"** ordenada por
  prazo, com selos (aberta, encerra hoje, encerrada).
- **Lembretes de prazo** por e-mail (1, 3 ou 7 dias antes; padrão 3), nunca duas vezes
  para o mesmo prazo e de novo se o órgão mudar o prazo; job diário às 07:30.
- **Notas privadas** por licitação acompanhada, editadas na própria página.
- **Feed de calendário** `.ics` secreto (`/calendario/:token.ics`, RFC 5545 escrito à mão)
  com botão para gerar um novo link.
- **CSV** dos resultados (até 5.000 linhas, com login e limite de uso) e da lista
  acompanhada, prontos para o Excel em português (BOM, `;`, vírgula decimal).
- `GET/POST/DELETE /api/v1/watches`.

### Dia 9 (sáb, 28/11) — Páginas públicas, SEO e estatísticas
- Páginas de **órgão** (`/orgaos/:cnpj`), **estado** (`/licitacoes/pe`) e **nicho**
  (`/nichos/eventos`) com totais e licitações abertas; nomes de órgãos viram links.
- **Estatísticas públicas** (`/estatisticas`) por estado, modalidade, nicho e prazos da
  semana, com barras em SVG, calculadas uma vez por dia.
- **SEO**: título e descrição por página, URL canônica, Open Graph, `noindex` em buscas
  filtradas, índice de sitemaps (páginas, órgãos e licitações abertas) e `robots.txt`
  gerado.
- **URLs amigáveis** `/licitacoes/:id-slug`; os endereços antigos `/tenders...` redirecionam
  com 301.

### Dia 10 (dom, 29/11) — Webhooks, API completa e v0.2.0
- **Webhooks** ([`docs/WEBHOOKS.md`](../WEBHOOKS.md)):
  - até 5 endereços https por conta, cada um com segredo `whsec_…`;
  - evento `saved_search.matches` enviado pelo job do resumo diário, um por busca salva
    com novidades, com os mesmos dados do e-mail (até 20 licitações + total) no formato da
    API v1;
  - assinatura `X-LicitaRadar-Signature: t=<timestamp>,v1=<HMAC-SHA256 de "t.corpo">`,
    cabeçalhos de evento, id da entrega (igual em todas as tentativas) e timestamp;
  - novas tentativas após 1 min, 5 min, 30 min, 2 h e 6 h (Active Job);
  - histórico de entregas (situação, tentativas, código HTTP, erro), botão "Enviar evento
    de teste" (`ping`, com limite de uso), "Gerar novo segredo", desativar/reativar,
    editar e excluir em `/webhooks`;
  - **desativação automática** após 5 entregas seguidas com falha, com e-mail ao dono;
  - **proteção contra SSRF**: só https, sem usuário/senha na URL, todos os IPs resolvidos
    precisam ser públicos (loopback, redes privadas, link-local/metadados de nuvem, CGNAT,
    multicast, faixas reservadas e IPv6 equivalentes são recusados); a checagem é refeita
    a cada entrega e a conexão vai para o IP checado, sem proxy e sem seguir redirecionamentos;
  - as partes independentes de framework (`lib/webhooks`: assinatura, guarda de endereços
    e envio HTTP) têm testes próprios em Ruby puro, inclusive com um servidor HTTP local.
- **API v1 completa** ([#3](https://github.com/Dhonatan/licitaradar/issues/3), fechada):
  `PATCH`/`PUT /api/v1/saved_searches/:id` (atualização parcial, mesmos nomes e erros do
  `POST`), `GET /api/v1/saved_searches/:id/notifications` (licitações já enviadas,
  paginadas), `GET /api/v1/niches`, `GET /api/v1/modalities` e `GET /api/v1/states`.
- **OpenAPI 3.1** em [`docs/openapi.yaml`](../openapi.yaml), com um teste que falha se uma
  rota da API não estiver documentada (ou vice-versa), se um `$ref` não resolver ou se um
  parâmetro de caminho faltar.
- README, ROADMAP e CHANGELOG (**v0.2.0**); issue [#8](https://github.com/Dhonatan/licitaradar/issues/8)
  (backlog de CSV, webhooks e estatísticas) fechada; issues
  [#9](https://github.com/Dhonatan/licitaradar/issues/9),
  [#10](https://github.com/Dhonatan/licitaradar/issues/10) e
  [#11](https://github.com/Dhonatan/licitaradar/issues/11) abertas para o que falta.

## 2. O que foi construído, por área

| Área | Entregas do sprint 2 |
| --- | --- |
| Contas e segurança | Confirmação de e-mail, troca de e-mail com reconfirmação, limites de uso em formulários sensíveis, segredos de webhook, guarda SSRF |
| Dados do PNCP | Cliente da API de integração, documentos e itens sob demanda, busca nos itens, arquivamento semanal |
| Engajamento | Lista "Minhas licitações", notas, lembretes de prazo, feed de calendário, CSV, webhooks |
| Páginas públicas e SEO | Órgãos, estados, nichos, estatísticas, URLs amigáveis, canonical, Open Graph, sitemaps, robots.txt |
| API e integrações | Documentos/itens no detalhe, watches, PATCH de buscas, licitações enviadas, listas de referência, OpenAPI 3.1, webhooks |
| Operação | Sentry opcional, log estruturado de erros, cache de contadores, smoke test do Docker cobrindo as páginas novas |
| Documentação | `DEVELOPMENT.md` (seções novas para cada área), `API.md`, `WEBHOOKS.md`, `openapi.yaml`, `DEPLOY.md`, `PERFORMANCE.md` |

## 3. Testes e CI

| Medida | Fim do sprint 1 | Fim do sprint 2 |
| --- | --- | --- |
| Suíte Rails (`bin/rails test`, inclui `test/lib`) | 292 execuções | **639 execuções, 3.427 asserções, 0 falhas** |
| Testes de `lib/` em Ruby puro (`ruby bin/test-lib`) | 38 execuções | **82 execuções, 307 asserções** |
| Arquivos de teste | — | 85 |

- O CI roda 5 jobs a cada push: testes de `lib/` em Ruby puro, RuboCop (bloqueante),
  Brakeman, testes Rails com PostgreSQL e build da imagem Docker com smoke test (que agora
  abre também `/licitacoes`, páginas de estado e nicho, `/estatisticas`, `/sitemap.xml` e
  `/robots.txt`).
- Sprint 2: 31 execuções do CI na `main` (contando a deste relatório), **8 vermelhas**, todas corrigidas no
  push seguinte (minutos depois). Nenhuma ficou vermelha no fim de um dia:
  - Dia 6: gems novas do Sentry ainda fora do `Gemfile.lock` no job Docker (o job passou a
    rodar `bundle lock` antes do build);
  - Dia 7: e-mails de um teste anterior vazando para outro no mesmo processo (agora
    limpos antes de cada teste) e duas classes de teste com o mesmo nome;
  - Dia 8: um bug real (texto não numérico desligava os lembretes, corrigido) e dois
    erros em testes novos;
  - Dia 9: um teste lendo o link da API no lugar errado e o smoke test do Docker esperando
    404 onde agora há redirecionamento;
  - Dia 10: o servidor HTTP de teste do envio de webhooks guardava só o primeiro pacote da
    requisição (problema do teste, não do código).
- O `Gemfile.lock` e o `db/schema.rb` continuam sendo regenerados e commitados pelo CI
  (`github-actions[bot]`).

## 4. O que falta ou é frágil

- **Nada foi testado contra o PNCP real** neste ambiente (rede bloqueada): formato real das
  respostas de `/arquivos` e `/itens`, limite de `tamanhoPagina` e volume da sincronização.
  É a primeira verificação depois do deploy.
- **Sem deploy público ainda** ([#7](https://github.com/Dhonatan/licitaradar/issues/7)):
  e-mails reais (resumo, lembretes, confirmação, webhook desativado), feed de calendário em
  Google Agenda/Outlook, prévias de links (Open Graph) e Search Console nunca foram
  conferidos de verdade.
- **Webhooks:**
  - só disparam para buscas com alerta diário por e-mail ligado (vêm do job do resumo);
  - o segredo fica em texto no banco (necessário para assinar; criptografia em repouso está
    na issue [#9](https://github.com/Dhonatan/licitaradar/issues/9));
  - a resolução de DNS na validação usa o resolvedor do Ruby (`Resolv`), que pode demorar
    alguns segundos com um domínio lento; por isso criar/editar webhooks tem limite de uso;
  - eventos que caem enquanto o webhook está desativado não são reenviados depois.
- **Busca nos itens é parcial:** só cobre licitações cujos detalhes já foram buscados
  (alguém abriu a página ou chamou a API) — issue
  [#10](https://github.com/Dhonatan/licitaradar/issues/10).
- **Cache local por processo:** limites de uso, contadores e estatísticas usam
  `Rails.cache`; com mais de um host é preciso um cache compartilhado
  ([#5](https://github.com/Dhonatan/licitaradar/issues/5)).
- **Autenticação do portal:** a API só aceita tokens pessoais, que não devem ficar num app
  de navegador — issue [#11](https://github.com/Dhonatan/licitaradar/issues/11).
- Contas antigas não foram marcadas como confirmadas: depois do deploy, quem já existia
  precisa confirmar o e-mail para voltar a receber alertas (ver LOG do Dia 6).
- Textos das páginas de estado/nicho são modelos genéricos; não há imagem Open Graph.

## 5. Riscos

| Risco | Impacto | Mitigação |
| --- | --- | --- |
| Formato real da API de integração do PNCP diferente do manual | Documentos/itens não aparecem | Cliente aceita as variações conhecidas; erros vão para o log/Sentry; checar após o deploy |
| Instabilidade ou lentidão do PNCP | Sincronização atrasada | Três camadas de novas tentativas, alerta por e-mail, `/status` com JSON 503 para monitores |
| E-mails caindo em spam | Usuário não recebe alertas | Confirmação de e-mail, `List-Unsubscribe`, configurar SPF/DKIM/DMARC no provedor (DEPLOY.md) |
| Webhook usado para sondar a rede interna (SSRF) | Vazamento de dados internos | Só https, IPs públicos checados no cadastro e em cada entrega, conexão ao IP checado, sem proxy e sem redirecionamento |
| Receptor de webhook lento ou fora do ar | Fila ocupada, entregas perdidas | Timeouts curtos, leitura limitada, 6 tentativas, desativação automática com aviso |
| Crescimento do banco | Custo e lentidão | Arquivamento semanal, histórico de webhooks de 30 dias, índices verificados por testes de plano |
| Raspagem das páginas públicas/CSV | Carga e custo | CSV com login e limite; sitemap só com abertas; limites de uso na API |
| Um único desenvolvedor | Conhecimento concentrado | `DEVELOPMENT.md`, logs diários, OpenAPI e testes que documentam o comportamento |

## 6. Commits por dia

Commits do bot (`chore: regenerate Gemfile.lock and db/schema.rb [skip ci]`) ficam de fora.

**Planejamento (24/11)**
- `4779641` docs: plan sprint 2 (launch readiness, documents, watchlist, public pages, webhooks)

**Dia 6 — Preparação para o lançamento**
- `8e8cee7` feat: track e-mail confirmation and pending e-mail changes on users
- `2ff2ed4` feat: confirm e-mail addresses on sign-up and on e-mail changes
- `1ac4420` feat: send daily digests only to users who confirmed their e-mail
- `4933380` feat: log every Rails.error report and forward it to Sentry when configured
- `beea0e2` feat: archive tenders closed more than 180 days ago every week
- `01d636a` ci: refresh Gemfile.lock before building the Docker image
- `c084acc` perf: cache the home page counters for 5 minutes
- `3e6c337` docs: log day 6 and tick the pre-launch hardening tasks

**Dia 7 — Documentos e itens**
- `b070729` refactor(pncp): share HTTP retries and value parsing between clients and normalizers
- `a4a8f56` feat(pncp): fetch tender documents and items from the PNCP integration API
- `642d37d` feat: store tender documents and items, fetched by a background job
- `d1972a6` test: clear sent e-mails before every test
- `84e7d1c` feat: show the tender documents and items on the tender page
- `6f46f99` test: rename the tender details frame test to avoid a class name clash
- `42f0674` feat: search tender items as well
- `be06755` feat(api): include documents and items in GET /api/v1/tenders/:id
- `93db7d7` docs: document tender documents and items (development guide, README, env example)
- `87bd336` docs: log day 7 and tick the tender documents and items tasks

**Dia 8 — Acompanhamento, lembretes, notas e exportação**
- `ff28458` feat: watch tenders and list them on "Minhas licitações"
- `35ca394` feat: e-mail reminders before the proposals deadline of watched tenders
- `181fb15` fix: refuse non-numeric deadline reminder settings instead of turning reminders off
- `fb35f86` feat: private notes on watched tenders, edited inline
- `0f2afeb` feat: secret iCalendar feed with the deadlines of watched tenders
- `6f23534` test: expect the escaped semicolon in the calendar summary
- `344acb1` feat: CSV export of search results and of the watchlist
- `c1ee5c4` test: pass the search params as a hash in the CSV export test
- `885a6cc` feat(api): GET/POST/DELETE /api/v1/watches
- `81a188b` docs: document the watchlist, reminders, notes, calendar feed and CSV export
- `a9ab069` docs: log day 8 and tick the watchlist, reminders, notes and exports tasks

**Dia 9 — Páginas públicas, SEO e estatísticas**
- `17a7114` feat: public agency pages with totals and open tenders, linked from agency names
- `7bd3353` feat: landing pages with the open tenders of each state and niche
- `d03da54` feat: public statistics page with open tenders by day, state, modality and niche
- `fbfce52` feat: per-page titles, meta descriptions, canonical URLs and Open Graph tags
- `ab34e17` feat: sitemap index with pages, agencies and open tenders, and a generated robots.txt
- `7c27b3e` feat: friendly tender URLs at /licitacoes/:id-slug, old /tenders URLs redirect
- `58f888d` test: query counts of the agency, landing pages and tenders sitemap
- `ab31a78` test: read the API tender links under data
- `03ca1d1` ci: smoke test /licitacoes and the new public pages in the Docker job
- `b8c5e6a` docs: document the public pages, statistics, friendly URLs, sitemaps and robots.txt
- `cc8dafe` docs: log day 9 and tick the public pages, SEO and statistics tasks

**Dia 10 — Webhooks, API completa e v0.2.0**
- `0a46be3` feat: webhook signatures, SSRF address guard and HTTP sender in lib/webhooks
- `4fec761` feat: webhook endpoints and signed saved_search.matches deliveries with retries
- `c299fc5` feat: webhooks page with delivery log, test event, new secret and on/off switch
- `5ff88f0` test: read the whole request body in the webhook sender's test server
- `d065f4d` docs: webhooks guide with events, headers, signature verification and retries
- `ad37248` feat: complete API v1 with saved search updates, sent tenders and reference lists
- `0fc8fca` docs: OpenAPI 3.1 description of API v1, tested against the routes
- `64da6be` docs: v0.2.0 in README, ROADMAP and CHANGELOG
- mais o commit deste relatório (REPORT-2, LOG, PLAN)

No total, o sprint 2 tem cerca de 50 commits de trabalho (mais 9 do bot), com
aproximadamente 11 mil linhas adicionadas em 235 arquivos.

## 7. Próximos passos sugeridos

1. **Primeiro deploy público** ([#7](https://github.com/Dhonatan/licitaradar/issues/7)) —
   antes de qualquer funcionalidade nova. Checklist: sincronização real de todas as
   modalidades e o tempo que leva; abrir algumas licitações e conferir documentos/itens no
   log; receber de verdade os e-mails de confirmação, resumo e lembrete (SPF/DKIM);
   assinar o `.ics` no Google Agenda e no Outlook; enviar o sitemap ao Search Console;
   testar um webhook com um receptor real; marcar como confirmadas as contas antigas de
   confiança; configurar `SENTRY_DSN` e um monitor de uptime em `/status.json`.
2. **Fase 2 — Portal React** ([#1](https://github.com/Dhonatan/licitaradar/issues/1)):
   - decidir a autenticação do navegador e CORS ([#11](https://github.com/Dhonatan/licitaradar/issues/11));
   - gerar um cliente TypeScript a partir de `docs/openapi.yaml`;
   - telas: painel com oportunidades e prazos, busca com filtros (listas de nichos,
     modalidades e estados já disponíveis na API), detalhe com documentos e itens, buscas
     salvas (com edição via `PATCH` e histórico de enviadas), "Minhas licitações" com notas;
   - gestão de webhooks e tokens pela API ([#9](https://github.com/Dhonatan/licitaradar/issues/9)).
3. **Cache compartilhado** quando houver mais de um container
   ([#5](https://github.com/Dhonatan/licitaradar/issues/5)) — Solid Cache no mesmo
   PostgreSQL é o caminho mais simples.
4. **Pré-busca de documentos e itens** das licitações abertas, com limite de requisições
   ([#10](https://github.com/Dhonatan/licitaradar/issues/10)), depois de medir o PNCP real.
5. **Webhooks, segunda etapa** ([#9](https://github.com/Dhonatan/licitaradar/issues/9)):
   segredo criptografado, envio sem depender do e-mail, eventos de lembrete de prazo e de
   mudança em licitação acompanhada.
6. **Restante do roadmap** (`ROADMAP.md`):
   - Fase 3 — dados mais profundos: indexar os PDFs dos editais, resultados (quem ganhou e
     por quanto), análise de mercado por nicho, cobertura de municípios no PNCP;
   - Fase 4 — negócio: planos e cobrança, alertas por WhatsApp/Telegram, checklist de
     documentos e validade de certidões, contas de equipe para consultorias;
   - backlog: interface em outros idiomas, filtro por órgão na busca/API, textos próprios
     nas páginas de estado/nicho, imagem Open Graph.
