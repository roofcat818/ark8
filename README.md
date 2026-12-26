# ARK8

**ARK8** is a private-circle messenger for Android and iOS. The name joins Noah’s Ark with the eight chosen survivors: an exclusive, zero-trace sanctuary for a closed circle. It is a modern BBM-style client: anonymous 8-character PINs, QR contact adds, `D` / `R` receipts, and `PING!`. There is **no web browser client**. Distribute the Android APK by private link and iOS builds through TestFlight or Ad Hoc.

The product rule is simple: **leave no trace**. Every message, call log, undelivered envelope, and chat-delete tombstone has a hard maximum lifetime of **24 hours** (`86,400` seconds). Per-chat disappearing timers may be shorter (`30s`, `5m`, `1h`, `6h`, `24h`). There is no “forever / off” setting.

## Architecture

| Layer | What it does |
| --- | --- |
| Flutter app (`mobile/`) | Android & iOS only. Identity keys live in platform secure storage. UI is a minimal dark Arcade-Noir shell. |
| Protocol (`packages/protocol` + Dart port) | X3DH + Double Ratchet using X25519, Ed25519, HKDF-SHA256, HMAC-SHA256, XChaCha20-Poly1305 (`@noble/*` and `package:cryptography`). |
| Relay (`relay/`) | Zero-knowledge WebSocket + HTTPS. Stores public pre-key bundles and opaque envelopes. Deletes envelopes on ACK. Never logs client IPs. |
| TURN (`ark8-turn`) | coturn with REST credentials. Clients force `iceTransportPolicy: relay` so peers never see each other’s IPs. |

### Identity
On first launch the app generates Ed25519 + X25519 keys, derives an 8-character PIN (`XXXX-XXXX`), and shows a scannable QR card. The relay can require an invite code (`ARK8-INVITE` by default).

### Retention
- Client vault: purge on launch, on every query, and every 30 seconds.
- Relay: TTL is clamped to 24 hours even if `ENVELOPE_TTL_MS` is set higher. Sweeps run on an interval and on read.
- Records older than 24 hours cannot be read.

### Chat deletion
- One-sided wipe: local messages and the chat record disappear immediately; a `chat_delete_request` is sent to the peer; the relay stores a 24h tombstone hash.
- Mutual wipe: once both participants delete, session state, conversation metadata, and queued envelopes for that pair are permanently purged.

### Calls and offline
WebRTC signaling travels inside the Double Ratchet channel. Nearby BLE / Wi-Fi Direct / MultipeerConnectivity transports exchange already-E2EE envelopes when the internet is unavailable. An encrypted outbox flushes when the relay reconnects.

### Nudge and winks
- **Nudge / Titreşim** is an E2EE control message that shakes the chat and fires a haptic pulse. Each chat may send **2 nudges per rolling 24 hours**. The composer shows the remaining quota (`2/2`). Extra inbound nudges from a modified client are dropped.
- Encrypted winks are a small curated set: **Kiss**, **Water Balloon**, **Hug**, and **Ping/Spark**. Kiss, Water Balloon, and Hug play as original full-screen POV overlays that use the sender’s avatar (canvas-drawn, no third-party art or sound). They travel inside Double Ratchet and expire with the same 24-hour hard TTL as every other message.
- The UI follows the phone OS language on launch, with a Settings selector that defaults to System/Auto. Complete localizations ship for Turkish, English, Spanish, German, French, Arabic (RTL), Russian, Portuguese, Japanese, and Chinese, falling back to English.
- The composer includes a standard emoji grid, an original ARK8 sticker pack drawn in-app, and GIF attachments. Stickers and GIFs are end-to-end encrypted, stored only in the local vault, purged after 24 hours, and destroyed by mutual chat wipe.

### Device privacy
- Android: `FLAG_SECURE` blocks screenshots, recordings, and recents thumbnails.
- iOS: screenshot / recording notices plus a blur shield in the app switcher.
- Local biometric + PIN lock, and a panic wipe that destroys keys and messages.

## Run the relay and TURN server

```bash
docker compose up --build
```

Services:
- `ark8-relay` on `8443`
- `ark8-turn` (coturn) on `3478`

Edit `INVITE_CODES`, `TURN_SECRET`, and `TURN_URLS` in `docker-compose.yml` before inviting anyone. Put TLS in front of the relay for production (`TLS_CERT` / `TLS_KEY` or a reverse proxy). Point the mobile app at that relay URL.

## Tests

```bash
npm install
npm test
cd mobile && flutter test
```

Coverage includes X3DH, Double Ratchet forward secrecy, out-of-order decrypt, tamper rejection, invite gating, envelope delivery/deletion, offline outbox flush, 24h purge, single-side vs mutual chat wipe, the 2/24h nudge limit, wink expiry, hug/avatar wink payloads, locale resolution, and sticker/GIF retention.

## Android APK (private link)

```bash
cd mobile
flutter pub get
# Create a keystore once:
keytool -genkey -v -keystore ark8-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias ark8
# android/key.properties:
#   storePassword=...
#   keyPassword=...
#   keyAlias=ark8
#   storeFile=../ark8-release.jks
flutter build apk --release
```

The signed APK is `mobile/build/app/outputs/flutter-apk/app-release.apk`. Host that file on a private URL and share it only with your circle. Package id: `app.ark8.messenger`.

## iOS TestFlight / Ad Hoc

On a Mac with Xcode:

```bash
cd mobile
flutter pub get
cd ios && pod install && cd ..
open ios/Runner.xcworkspace
```

1. Set the team and confirm bundle id `app.ark8.messenger`.
2. Product → Archive.
3. Distribute to TestFlight, or export an Ad Hoc IPA for registered devices.

No web build is produced or supported.

## Operator notes

- Change `ARK8-INVITE` and `change-me-turn-secret` before real use.
- The relay stores public keys and ciphertext only.
- TURN is mandatory for calls; do not disable relay-only ICE if IP privacy matters.
