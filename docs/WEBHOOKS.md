# Webhooks

Webhooks send the new matches of your saved searches to your own system (CRM,
spreadsheet automation, chat bot) as soon as the daily digest finds them, instead of you
polling the [API](API.md). Each event is an HTTPS `POST` with a JSON body, signed with a
secret only you and LicitaRadar know.

## Setting up

1. Sign in and open **`/webhooks`** (linked from the "API" and "Minhas buscas" pages).
2. Enter the URL that will receive the events and, optionally, a description. Up to 5
   webhooks per account.
3. Copy the **signing secret** (`whsec_…`) shown on the webhook's page into the receiving
   system and verify every request with it (below).
4. Click **"Enviar evento de teste"**: a `ping` event is sent once and its outcome appears in
   the delivery log ("Últimas entregas") a few seconds later.

URL rules (they protect LicitaRadar's own network — SSRF):

- `https://` only, no `user:password@` in the URL;
- the host must resolve to **public** addresses only: loopback (`localhost`, `127.0.0.1`,
  `::1`), private networks (`10/8`, `172.16/12`, `192.168/16`, `fc00::/7`), link-local
  and cloud metadata (`169.254.0.0/16`), carrier-grade NAT, multicast, documentation and
  reserved ranges are refused, also as IPv4-mapped IPv6;
- the address is checked when the URL is saved **and again on every delivery**; the
  request goes to the address that was checked, without proxies, and redirects are not
  followed (a `3xx` is a failed delivery).

To try webhooks while developing, use a public HTTPS tunnel or a request inspector
service; local addresses are always refused.

## Events

Every event has the same envelope:

```json
{
  "id": "6f1d2c1e-6d0b-4a51-9a53-2b8a1d6e0c55",
  "type": "saved_search.matches",
  "created_at": "2026-11-30T07:00:04-03:00",
  "data": { "...": "depends on the type" }
}
```

### `saved_search.matches`

Sent by the daily digest (07:00, Brasília) for **each saved search with new matches**, to
every active webhook of the account. It carries the same tenders as the e-mail: the new
matches with the closest deadlines (at most 20 per search) and how many there are in all.
Only saved searches that are active, have daily alerts on (`notify_daily`) and belong to a
confirmed account produce events.

```json
{
  "id": "6f1d2c1e-6d0b-4a51-9a53-2b8a1d6e0c55",
  "type": "saved_search.matches",
  "created_at": "2026-11-30T07:00:04-03:00",
  "data": {
    "saved_search": {
      "id": 7,
      "name": "Buffet em PE",
      "criteria": { "q": "buffet", "niche": null, "states": ["PE"], "modality_ids": [], "min_value": null, "max_value": null, "closing_within": null },
      "active": true,
      "notify_daily": true,
      "last_notified_at": "2026-11-29T07:00:03-03:00",
      "created_at": "2026-11-20T10:31:00-03:00",
      "updated_at": "2026-11-29T07:00:03-03:00",
      "links": {
        "self": "https://licitaradar.example.com/api/v1/saved_searches/7",
        "tenders": "https://licitaradar.example.com/api/v1/tenders?q=buffet&states%5B%5D=PE",
        "page": "https://licitaradar.example.com/licitacoes?q=buffet&states%5B%5D=PE"
      }
    },
    "total_count": 23,
    "remaining_count": 3,
    "tenders": [
      {
        "id": 42,
        "object": "Contratação de serviço de buffet para eventos institucionais",
        "proposals_close_at": "2026-12-04T09:00:00-03:00",
        "estimated_value": "48000.0",
        "…": "same fields as GET /api/v1/tenders (docs/API.md)"
      }
    ]
  }
}
```

- `tenders` use exactly the format of `GET /api/v1/tenders`; `total_count` counts every
  new match and `remaining_count` the ones not listed (open `saved_search.links.page` or
  query `saved_search.links.tenders` to see them).
- `saved_search.last_notified_at` is the previous digest's time (the event is built before
  it moves).

### `ping`

The test event of the "Enviar evento de teste" button. It is sent once (no retries), also
to a webhook that is turned off, and its failure does not count towards turning the
webhook off.

```json
{
  "id": "0d9c4c36-91f4-4c1f-9a4e-0f4f1f5b7f21",
  "type": "ping",
  "created_at": "2026-11-30T10:15:00-03:00",
  "data": {
    "message": "Evento de teste do LicitaRadar: se você recebeu isto, o webhook está funcionando.",
    "webhook": { "id": 3, "url": "https://crm.example.com/hooks/licitaradar", "description": "CRM comercial" }
  }
}
```

## Request headers

| Header | Example | Meaning |
| --- | --- | --- |
| `Content-Type` | `application/json` | |
| `User-Agent` | `LicitaRadar-Webhooks/1.0 (+https://github.com/Dhonatan/licitaradar)` | |
| `X-LicitaRadar-Event` | `saved_search.matches` | Event type (also in the body) |
| `X-LicitaRadar-Delivery` | `6f1d2c1e-…` | Event id (= body `id`); **the same on every retry** — use it to ignore duplicates |
| `X-LicitaRadar-Timestamp` | `1764496804` | Unix time of this attempt (also inside the signature) |
| `X-LicitaRadar-Signature` | `t=1764496804,v1=5257a869…` | HMAC-SHA256 signature, see below |

## Verifying the signature

`v1` is the hex HMAC-SHA256 of `"<t>.<raw body>"` with the webhook's secret as the key.
To verify a request:

1. Read `t` and `v1` from `X-LicitaRadar-Signature` (there may be more than one `v1`;
   any match is valid).
2. Reject the request if `t` is more than 5 minutes away from your clock (replays).
3. Compute the HMAC over the **raw body bytes** as received (before any JSON parsing) and
   compare it with `v1` in constant time.

Ruby:

```ruby
require "openssl"

def valid_licitaradar_signature?(header, body, secret, tolerance: 300)
  parts = header.to_s.split(",").map { |part| part.strip.split("=", 2) }
  timestamp = parts.find { |key, _| key == "t" }&.last.to_i
  return false if (Time.now.to_i - timestamp).abs > tolerance

  expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{body}")
  parts.select { |key, _| key == "v1" }.any? do |_, signature|
    signature.bytesize == expected.bytesize && OpenSSL.fixed_length_secure_compare(signature, expected)
  end
end

# Rails: valid_licitaradar_signature?(request.headers["X-LicitaRadar-Signature"], request.raw_post, ENV["LICITARADAR_WEBHOOK_SECRET"])
```

Node.js:

```js
const crypto = require("crypto");

function validLicitaRadarSignature(header, rawBody, secret, toleranceSeconds = 300) {
  const parts = (header || "").split(",").map((part) => part.trim().split("="));
  const timestamp = Number((parts.find(([key]) => key === "t") || [])[1]);
  if (!timestamp || Math.abs(Date.now() / 1000 - timestamp) > toleranceSeconds) return false;

  const expected = crypto.createHmac("sha256", secret).update(`${timestamp}.${rawBody}`).digest("hex");
  return parts
    .filter(([key]) => key === "v1")
    .some(([, signature]) => signature && signature.length === expected.length &&
      crypto.timingSafeEqual(Buffer.from(signature), Buffer.from(expected)));
}
```

Python:

```python
import hashlib, hmac, time

def valid_licitaradar_signature(header, raw_body: bytes, secret: str, tolerance=300):
    parts = [part.strip().split("=", 1) for part in (header or "").split(",") if "=" in part]
    timestamp = next((value for key, value in parts if key == "t"), "")
    if not timestamp.isdigit() or abs(time.time() - int(timestamp)) > tolerance:
        return False
    expected = hmac.new(secret.encode(), f"{timestamp}.".encode() + raw_body, hashlib.sha256).hexdigest()
    return any(hmac.compare_digest(value, expected) for key, value in parts if key == "v1")
```

"Gerar novo segredo" replaces the secret at once; the old one stops being used for the
next attempt (also for retries of earlier events).

## Responses, retries and turning off

- Answer with any **2xx** status within 10 seconds (connection: 5 s). Do the heavy work
  after answering (queue it). The answer body is ignored (the first 2,000 bytes are kept in
  the log).
- Anything else — another status, a timeout, a TLS or connection error — is a failed
  attempt. A `saved_search.matches` delivery is retried **5 times**, 1 min, 5 min, 30 min,
  2 h and 6 h after each failure (6 attempts over about 8.5 hours). Retries keep the same
  body and `X-LicitaRadar-Delivery`, with a new timestamp and signature.
- A URL that now resolves to a non-public address fails at once, without retries.
- After **5 deliveries in a row** failed for good, the webhook is **turned off** and the
  account owner gets an e-mail. Nothing is sent while it is off (events of that time are
  not sent later). Fix the receiver, send a test event and click **"Reativar"**; that
  clears the failure count. A successful delivery also clears it.
- The delivery log keeps 30 days (the page shows the latest 50 deliveries).

Events can arrive more than once (a retry after a slow answer that did arrive) and in any
order: deduplicate by `X-LicitaRadar-Delivery` and use the tenders' `id`.

## Implementation notes

- `lib/webhooks/` (framework-independent, tested with `ruby bin/test-lib`):
  `Webhooks::Signature`, `Webhooks::AddressGuard` (URL and address rules) and
  `Webhooks::HttpSender` (the POST: pinned address, no proxy, no redirects, timeouts, read
  limits).
- `WebhookEndpoint` (URL, secret, on/off, failure streak) and `WebhookDelivery` (event,
  event id, the exact JSON body that is signed, status, attempts, response code/body,
  error). `WebhookDelivery#attempt!` makes one attempt and schedules the next one through
  `DeliverWebhookJob`.
- `SavedSearches::Digest#deliver` calls `Webhooks::Dispatcher.saved_search_matches` after
  recording the e-mailed tenders; `Webhooks::Events` builds the `data` with the API v1
  serializers.
- The secret is stored in plain text (it is needed to sign). Encrypting it with Active
  Record encryption is on the roadmap.
