# KODE Cloudflare relay

E2EE-opaque relay on Cloudflare Workers + Durable Objects. Live delivery still uses sealed envelopes. Chat history is stored separately in `ChatLogV1` as ciphertext only: the Worker never receives or writes message plaintext. Call media stays short-lived and is not copied into chat history. Undelivered envelopes still expire after about 24 hours; history records stay until the author deletes them, the account is deleted, or the conversation hits the per-chat cap.

## What clients use

HTTPS routes:

- `POST /v1/send`, `POST /v1/poll`, `POST /v1/ack`, `POST /v1/inbox/purge`
- `POST /v1/handshake/create|claim|poll`
- `POST/GET /v1/call-audio` (`kind=audio|video|video_off|hangup|decline`)
- `POST/GET /v1/call-signal`
- now-playing routes
- `GET /health`

New routes:

- `GET /v1/ws` — hibernatable WebSocket for instant envelopes, presence, call signals, and call media
- `POST /v1/turn-credentials` — short-lived Cloudflare Realtime TURN ICE servers
- `POST /v1/sfu/status|join|push|pull|renegotiate|close|leave|roster|camera` — signed SFU proxy; Durable Object roster per room
- `GET /v1/gifs` and `GET /v1/gif` — retired. The app talks to KLIPY directly.
- `POST /v1/klipy/key` — signed clients receive the KLIPY client key. The Worker does not proxy GIF search or media.
- `POST /v1/world/report` — content reports. Optional `scope`: `world` (default), `feed` (friends feed post/story id) or `user` (identity hex)
- `POST /v1/feed/put|get|list` — signed R2 ciphertext store for KODE Feed (Worker never sees plaintext)
- `POST /v1/alan/put|take` — RAM-only Alan invite cards, 24 h TTL
- `POST /v1/chat/send|history|catchup|edit|delete|pin|unpin|conversations` — encrypted chat history. See `CHAT-HISTORY-API.md`.
- `POST /v1/chat/attach/put|get` — sealed attachment bytes in R2 bucket `kode-chat`

`ALLOWED_COUNTRIES` defaults to `TR`. Empty means allow all. Non-matching `request.cf.country` gets HTTP 451 `region_not_allowed`, except `/health`. Create R2 bucket `kode-feed` and bind it as `FEED_BUCKET` before deploy. Create R2 bucket `kode-chat` and bind it as `CHAT_BUCKET` before history attachments are used. Text history works without that bucket.

Deploying this Worker adds Durable Object class `ChatLogV1` through migration tag `v7-chat-log`. Existing `RelayHubV4`, `CallRosterV4`, and `AccountDirectoryV2` data is left in place. There is no rewrite of old envelope rows: those still expire on the 24 hour delivery TTL. History starts empty and fills as clients send new sealed records. Account rows gain an optional `chat:{identity}` conversation index on first history write.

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
