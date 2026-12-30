# KODE Cloudflare relay

Zero-log, RAM-only, E2EE-opaque relay on Cloudflare Workers + Durable Objects (free plan). Message bytes stay in Durable Object RAM. SQLite-backed Durable Objects are declared only because the free plan requires `new_sqlite_classes`; this Worker never writes envelope, invite, handshake, or call media bytes to storage, KV, or logs.

## What clients use

Same HTTPS routes as the Node relay:

- `POST /v1/send`, `POST /v1/poll`, `POST /v1/ack`, `POST /v1/inbox/purge`
- `POST /invite`, `POST /invite/take`
- `POST /v1/handshake/create|claim|poll`
- `POST/GET /v1/call-audio` (`kind=audio|video|video_off|hangup|decline`)
- `POST/GET /v1/call-signal`
- `POST /v1/call-frame`, `POST /v1/call-poll`
- now-playing routes
- `GET /health`

New routes:

- `GET /v1/ws` — hibernatable WebSocket for instant envelopes, presence, call signals, and call media
- `POST /v1/turn-credentials` — short-lived Cloudflare Realtime TURN ICE servers
- `POST /v1/sfu/status|join|push|pull|renegotiate|close|leave|roster|camera` — signed SFU proxy; Durable Object roster per room
- `GET /v1/gifs`, `GET /v1/gif`, `GET /v1/gif/giphy/*` — retired (410). The app talks to KLIPY directly.
- `POST /v1/klipy/key` — signed clients receive the KLIPY client key. The Worker does not proxy GIF search or media.
- `POST /v1/world/report` — content reports. Optional `scope`: `world` (default), `feed` (friends feed post/story id) or `user` (identity hex)
- `POST /v1/feed/put|get|list` — signed R2 ciphertext store for KODE Feed (Worker never sees plaintext)
- `POST /v1/alan/put|take` — RAM-only Alan invite cards, 24 h TTL

`ALLOWED_COUNTRIES` defaults to `TR`. Empty means allow all. Non-matching `request.cf.country` gets HTTP 451 `region_not_allowed`, except `/health`. Create R2 bucket `kode-feed` and bind it as `FEED_BUCKET` before deploy.

SFU secrets: `SFU_APP_ID`, `SFU_APP_TOKEN`. Missing secrets return `sfu_unavailable` and clients keep the P2P path. KLIPY secret: `KLIPY_API_KEY`. `POST /v1/klipy/key` returns it only to a signed client. The app still calls KLIPY directly for search, trending, and media. A build-time `KLIPY_API_KEY` in `kode/ios/Config/KLIPY.xcconfig` wins when present.

Mutating routes and `/v1/ws` require the client's Ed25519 identity signature:

```
X-KODE-Key, X-KODE-Ts, X-KODE-Nonce, X-KODE-Sig
```

Canonical payload:

```
kode-relay-auth-v1
METHOD
/path?query
timestamp_ms
nonce
sha256_hex(body)
```

Unsigned or invalid-identity requests are rejected in the Worker before any Durable Object is touched.

## Abuse limits (free plan)

- Per-IP and per-identity Workers Rate Limiting bindings, plus isolate token buckets
- Per-identity call/TURN buckets
- At most 2 WebSockets per identity
- Strict hex/length/bucket/room validation
- JSON bodies capped at 8 MB; call frames at 64 KB
- Replay cache for auth nonces

Cloudflare already absorbs volumetric DDoS at the edge. These limits keep a noisy client from burning the free 100k requests/day budget.

## Deploy

Do not commit secrets. Use a free Cloudflare account.

1. Create a TURN key: Cloudflare dashboard → Realtime → TURN Server, or `npx cf realtime turn keys create --name kode`.
2. Save the key id as `TURN_KEY_ID` and the secret as `TURN_KEY_API_TOKEN`.
3. Create an API token with Workers edit + Account read. Export:

```bash
export CLOUDFLARE_API_TOKEN=...
export CLOUDFLARE_ACCOUNT_ID=...
```

4. From this directory:

```bash
npm install
npx wrangler secret put TURN_KEY_ID
npx wrangler secret put TURN_KEY_API_TOKEN
npx wrangler secret put SFU_APP_ID
npx wrangler secret put SFU_APP_TOKEN
bash scripts/deploy.sh
```

`scripts/deploy.sh` runs `npx wrangler deploy` with those env vars. After deploy, set the Worker URL in:

- `kode/ios/Packages/KODECore/Sources/KODECore/RelayConfig.swift` → `KodeRelayConfig.baseURL`
- `kode/ios/KODE/RelayConfig.swift` → `RelayConfig.baseURL`

Worker name in `wrangler.jsonc`: `kode-relay`  
Deployed URL: `https://kode-relay.kode-relay.workers.dev`

If `TURN_KEY_ID` or `TURN_KEY_API_TOKEN` is missing, `/v1/turn-credentials` returns STUN-only ICE servers (`stun:stun.cloudflare.com:3478`) instead of failing.

## Tests

```bash
npm install
npm test
npm run typecheck
```
