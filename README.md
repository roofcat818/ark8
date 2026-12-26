# ARK8

**ARK8** is a private-circle messenger for Android and iOS. The name joins Noah’s Ark with the eight chosen survivors: an exclusive, zero-trace sanctuary for a closed circle. It is a modern BBM-style client: anonymous 8-character PINs, QR contact adds, `D` / `R` receipts, and `PING!`. There is **no web browser client**. Distribute the Android APK by private link and iOS builds through TestFlight or Ad Hoc.

The product rule is simple: **leave no trace**. Unread messages and undelivered relay envelopes may live up to **8 days**. Once a message is opened within 24 hours of sending, the normal **24-hour** ceiling applies (or a shorter per-chat timer: `30s`, `5m`, `1h`, `6h`, `24h`). If the recipient opens a message that is already older than 24 hours, that chat’s history starts a live **08:00** self-destruct countdown and is permanently wiped after 8 minutes. Call logs and chat-delete tombstones still expire after 24 hours. There is no “forever / off” setting.

## Architecture

| Layer | What it does |
| --- | --- |
| Flutter app (`mobile/`) | Android & iOS only. Identity keys live in platform secure storage. UI is a matte charcoal luxury shell with warm amber accents. |
| Protocol (`packages/protocol` + Dart port) | X3DH + Double Ratchet using X25519, Ed25519, HKDF-SHA256, HMAC-SHA256, XChaCha20-Poly1305 (`@noble/*` and `package:cryptography`). |
| Relay (`relay/`) | Zero-knowledge WebSocket + HTTPS. Stores public pre-key bundles and opaque envelopes. Deletes envelopes on ACK. Never logs client IPs. |
| TURN (`ark8-turn`) | coturn with REST credentials. Clients force `iceTransportPolicy: relay` so peers never see each other’s IPs. |

### Identity
On first launch the app generates Ed25519 + X25519 keys, derives an 8-character PIN (`XXXX-XXXX`), and shows a scannable QR card. The relay can require an invite code when `INVITE_REQUIRED=true`; the default is open registration with a nickname.

### Retention
- Client vault: purge on launch, on every query, and every 30 seconds.
- Unread inbound messages stay readable for up to 8 days. After they are opened within 24 hours of sending, they follow the 24-hour ceiling or the shorter per-chat timer.
- Opening a message older than 24 hours starts an 8-minute wipe of that chat’s local history and shows the `08:00` countdown in the chat UI.
- Relay: undelivered envelope TTL is clamped to 8 days even if `ENVELOPE_TTL_MS` is set higher. Envelopes are still deleted immediately on delivery ACK. Sweeps run on an interval and on read.
- The chat header keeps a 64px circular portrait of the contact’s ARK8 character and saved name centered, with a subtle ARK8 label. Encrypted voice and video call buttons sit on the top-right. There is no last-seen or online timestamp.

### Chat deletion
- One-sided wipe: local messages and the chat record disappear immediately; a `chat_delete_request` is sent to the peer; the relay stores a 24h tombstone hash.
- Mutual wipe: once both participants delete, session state, conversation metadata, and queued envelopes for that pair are permanently purged.

### Calls and offline
WebRTC signaling travels inside the Double Ratchet channel. Nearby BLE / Wi-Fi Direct / MultipeerConnectivity transports exchange already-E2EE envelopes when the internet is unavailable. An encrypted outbox flushes when the relay reconnects.

### Nudge and winks
- **Nudge / Titreşim** is an E2EE control message. The sender’s full-body ARK8 character reaches forward, grabs the left and right edges of the phone screen, and shakes the entire screen in sync with a strong native vibration, including when the phone is in silent/vibrate mode while the app is open. Each chat may send **2 nudges per rolling 24 hours**. The Efekt drawer shows the remaining quota (`2/2`). Extra inbound nudges from a modified client are dropped. Android uses `Vibrator` / `VibratorManager` with `VibrationEffect.createWaveform`; iOS uses `kSystemSoundID_Vibrate` plus a Core Haptics multi-pulse pattern.
- The eight original full-screen POV effects are **Nudge**, **Kiss**, **Water Balloon**, **Hug**, **Knock**, **High Five**, **Shhh**, and **Wink**. Each overlay renders the sender’s chosen full-body ARK8 character as a transparent glass layer over the live chat, with a light vignette rather than an opaque cover. Knock leans in and taps twice: the first knock draws a hairline glass star, the second expands silver-white fracture lines and micro-sparkles, then the glass heals. Knock does not vibrate. Water Balloon winds up, throws a glossy coral latex balloon with a tied knot and sloshing water inside, then bursts into colored latex scraps and a clear aqua splash whose droplets slide down the glass. Kiss lifts the hand to the mouth, sweeps it forward in a blown-kiss flourish, and stamps a crimson lipstick kiss onto the glass with rosy mist and pink sparkles. The other winks travel inside Double Ratchet and expire with the same 24-hour hard TTL as every other message.
- Each anonymous profile picks one of **eight original ARK8 robotic-human characters** (KITE, ROOK, VANE, HEX male; LUMEN, NYX, SOL, WISP female). They are shaded metallic-graphite full-body figures with articulated limbs, luminous visors, and distinct accent trim. Circular avatars crop a head-and-shoulders portrait. Only the compact id (`ark8_char_1` … `ark8_char_8`) is sent in encrypted profile, wink, and nudge payloads. Profile photos are never uploaded; chat photos are view-once only.
- The UI follows the phone OS language on launch, with a Settings selector that defaults to System/Auto. Complete localizations ship for Turkish, English, Spanish, German, French, Arabic (RTL), Russian, Portuguese, Japanese, and Chinese, falling back to English.
- The composer is a clean attach / message / emoji / mic bar. The emoji button opens a 4-tab drawer: Emoji, GIF, Sticker, and Efekt. Stickers and GIFs are end-to-end encrypted, stored only in the local vault, purged after 24 hours, and destroyed by mutual chat wipe.
- Encrypted **voice notes** stay in the vault until the recipient listens. The first listen starts a live **08:00** countdown; when it expires, or on mutual wipe, the audio buffer is erased and the bubble is removed. Voice notes are never written to Music, Files, or other device storage.
- Chat **photos and videos are view-once**. The timeline shows only a compact pill (`1` + localized Photo/Video + lock + amber unopened dot). Tapping opens a screenshot-protected full-screen viewer a single time. After close, the pill switches to **1 Açıldı** with a warm amber countdown pill, vault bytes are zeroed immediately, reopen is refused, and nothing is saved to the camera roll, gallery, or Photos.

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

Coverage includes X3DH, Double Ratchet forward secrecy, out-of-order decrypt, tamper rejection, invite gating, envelope delivery/deletion, offline outbox flush, unread 8-day retention, 24h read purge, late-open 8-minute wipe, single-side vs mutual chat wipe, the 2/24h nudge limit, the eight POV effects, wink expiry, character-id wink payloads, locale resolution, and sticker/GIF retention.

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

## iOS TestFlight (iPhone)

The iOS project is ready for TestFlight:

- Bundle ID: `app.ark8.messenger`
- Display name: `ARK8`
- Deployment target: iOS 15.0
- Export compliance: `ITSAppUsesNonExemptEncryption` is `false` because ARK8 uses standard published algorithms (X25519, Ed25519, HKDF-SHA256, HMAC-SHA256, XChaCha20-Poly1305) and does not implement proprietary non-exempt cryptography.
- Usage strings are present for Camera, Microphone, Face ID, Bluetooth, Photos, and Local Network.
- `ios/ExportOptions.plist` exports an App Store / TestFlight IPA.
- This Flutter project uses Swift Package Manager. Run `pod install` only if a `Podfile` appears after `flutter pub get`.

### One-time Apple setup

1. Join the Apple Developer Program.
2. In Certificates, Identifiers & Profiles, create an App ID for `app.ark8.messenger` with Push Notifications left off unless you add them later. Enable any capabilities the profile needs for Camera, Microphone, and Face ID (those are usage descriptions, not extra entitlements).
3. In App Store Connect, create an iOS app named **ARK8** with bundle ID `app.ark8.messenger`.
4. Create an App Store distribution certificate and an App Store provisioning profile for `app.ark8.messenger`.
5. Create an App Store Connect API key with App Manager access. Download the `.p8` once.

### Fastest path on a Mac

```bash
cd mobile
flutter pub get
flutter build ipa --release --export-options-plist=ios/ExportOptions.plist
```

1. Open `ios/Runner.xcworkspace` in Xcode if signing needs a team: set your Team, keep bundle id `app.ark8.messenger`, and leave signing Automatic.
2. Upload `mobile/build/ios/ipa/*.ipa` with the Transporter app, or:
   ```bash
   xcrun altool --upload-app --type ios --file build/ios/ipa/*.ipa \
     --apiKey YOUR_KEY_ID --apiIssuer YOUR_ISSUER_ID
   ```
   Put `AuthKey_YOUR_KEY_ID.p8` in `~/.appstoreconnect/private_keys/` first.
3. Wait for the App Store Connect processing email.
4. In App Store Connect → ARK8 → TestFlight, add yourself as an internal tester.
5. On the iPhone, install **TestFlight**, open the invite, and install ARK8.

If Xcode asks about export compliance, the Info.plist key already answers it. If Apple still prompts, choose that the app uses standard encryption for private messaging.

### GitHub Actions upload

The workflow `.github/workflows/ios-testflight.yml` builds on `macos-latest` and uploads to TestFlight. Run it from **Actions → iOS TestFlight → Run workflow**, or push a tag `ios-*`.

Add these repository secrets:

| Secret | Value |
| --- | --- |
| `BUILD_CERTIFICATE_BASE64` | Base64 of the Apple Distribution `.p12` |
| `P12_PASSWORD` | Password for that `.p12` |
| `BUILD_PROVISION_PROFILE_BASE64` | Base64 of the App Store `.mobileprovision` |
| `KEYCHAIN_PASSWORD` | Any random password used only on the runner |
| `APP_STORE_CONNECT_API_KEY_ID` | Key ID from App Store Connect |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID from App Store Connect |
| `APP_STORE_CONNECT_API_KEY_BASE64` | Base64 of the `.p8` API key |

Encode files on a Mac:

```bash
base64 -i Certificates.p12 | pbcopy          # BUILD_CERTIFICATE_BASE64
base64 -i ARK8_AppStore.mobileprovision | pbcopy
base64 -i AuthKey_XXXXXXXXXX.p8 | pbcopy
```

After the workflow succeeds, install the build from TestFlight on the iPhone. Incrementing is automatic: the workflow sets the iOS build number to the GitHub run number.

Ad Hoc remains available from Xcode Organizer if you prefer a registered-device IPA instead of TestFlight.

## Free unsigned IPA (Windows 10 + Sideloadly)

You can install ARK8 on an iPhone without a paid Apple Developer account.

1. On GitHub, open **Actions → iOS unsigned IPA → Run workflow**.
2. When the run finishes, download the `ARK8-unsigned-ipa` artifact and unzip it to get `ARK8-unsigned.ipa`.
3. On Windows 10, install [Sideloadly](https://sideloadly.io/) and Apple’s iTunes / iCloud drivers if Sideloadly asks for them.
4. Connect the iPhone with a cable, trust the computer, and open Sideloadly.
5. Drag `ARK8-unsigned.ipa` into Sideloadly, sign in with a free Apple ID, and click **Start**.
6. On the iPhone, open **Settings → General → VPN & Device Management**, trust the developer profile, then launch ARK8.

A free Apple ID sideload lasts 7 days. Re-run Sideloadly with the same IPA to refresh it. This unsigned workflow does not need App Store Connect secrets.

The same IPA can be built on a Mac:

```bash
cd mobile
flutter pub get
flutter build ios --release --no-codesign
mkdir -p Payload
cp -R build/ios/iphoneos/Runner.app Payload/Runner.app
zip -r ARK8-unsigned.ipa Payload
```

No web build is produced or supported.

## Operator notes

- Change `ARK8-INVITE` and `change-me-turn-secret` before real use.
- The relay stores public keys and ciphertext only.
- TURN is mandatory for calls; do not disable relay-only ICE if IP privacy matters.
