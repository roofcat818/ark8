# KODE

KODE, kayıt gerektirmeyen, iz bırakmayan, neo-BBM esintili yerel bir iOS sohbet uygulamasıdır. Bu klasör `roofcat818/ark8` içindeki mevcut Flutter projesinden tamamen ayrıdır; KODE’nin tüm kodu, testleri ve belgeleri yalnızca `kode/` altındadır.

## Mimari

| Katman | Görev |
| --- | --- |
| `kode/ios` | Yerel SwiftUI istemci (iOS 17+). Kimlik, oturum ve kasa cihazda kalır. |
| `kode/ios/Packages/KODECore` | Platformdan bağımsız kripto, dolgu, kör posta kutusu, ratchet ve imha motoru. |
| `kode/relay-server` | Sıfır log, yalnızca RAM, mühürlü gönderici rölesi (Node yedek). |
| `kode/relay-worker` | Aynı sözleşme, Cloudflare Workers + Durable Objects + TURN. |

### Kimlik
İlk açılışta cihaz Curve25519 + Ed25519 anahtar çifti üretir. Özel anahtarlar iOS Keychain’de `WhenUnlockedThisDeviceOnly` ile durur. Kısa kod `KODE-XXXX-XXXX` biçimindedir. Telefon, e-posta veya hesap yoktur.

### Mühürlü gönderici ve kör posta kutusu
Röle, kimin kime yazdığını bilmez. Her kişi çifti paylaşılan sır + saatlik epoch ile dönen 32 baytlık posta kutusu jetonu türetir. Gönderen kimliği yalnızca AES-GCM yükünün içindedir. Röle yalnızca opak jeton ve sabit boyutlu blob görür.

### Sabit boyut ve sahte trafik
Tüm zarflar şifrelemeden önce 4 KB / 16 KB / 64 KB kovalarına kriptografik rastgele dolgu ile oturtulur. `Ayarlar → Ağ & Arama Gizliliği → Sahte Trafik` açıkken uygulama aynı boyutta kukla zarfları rastgele aralıklarla gönderir.

### Hibrit PQ-hazır anahtar değişimi
Faz 1 klasik X25519 kullanır. `HybridKEM` katmanı `X25519KEM` ile birlikte boş bir `PQKEMSlot` taşır. İleride ML-KEM-768 gibi bir KEM eklendiğinde kök anahtar `HKDF(X25519 || PQ)` ile türetilir; posta kutusu, dolgu ve mühürlü gönderici çerçevesi değişmez. Her kişi için ayrı oturum anahtarı ve her mesaj için simetrik ratchet vardır (ileri gizlilik + uzlaşma sonrası toparlanma).

### Yerel kasa ve 24 saat imha
Mesajlar ve arama kaydı Keychain korumalı simetrik anahtarla AES-GCM olarak saklanır. Dosyalar iCloud/iTunes yedeklerinden `isExcludedFromBackup` ile çıkarılır. `URLCache` bellek ve disk kapasitesi sıfırlanır. Süre dolunca veya dinlenmiş sesli nota yanıt verilince içerik RAM ve kasadan silinir.

### Tuzak PIN ve Hesabı İmha Et
Kilit ekranında tuzak PIN girilirse anahtarlar, sohbetler ve arama kaydı sessizce silinir; uygulama boş bir KODE olarak açılır. `Ayarlar` ekranındaki **Hesabı İmha Et** aynı imhayı onay penceresinden sonra çalıştırır: Keychain, kimlik, profil fotoğrafı, mesajlar, arama kaydı silinir, kör posta kutusu aboneliği kapanır ve sıfır kayıt açılış ekranına dönülür.

## Röle sunucusunu çalıştırma

```bash
cd kode/relay-server
npm install
npm test
npm run dev
```

Varsayılan adres: `ws://127.0.0.1:8080` (`PORT` veya `KODE_RELAY_PORT`). Durum sayfası: `GET /`. Sağlık kontrolü: `GET /health`. Davet: `POST /invite` ve `POST /invite/take`. Süreç IP, User-Agent veya başlık yazmaz; diske zarf yazmaz.

Docker:

```bash
cd kode/relay-server
docker build -t kode-relay .
docker run --rm -p 8080:8080 kode-relay
```

## Swift çekirdek testleri

Linux veya macOS üzerinde:

```bash
cd kode/ios/Packages/KODECore
swift test
```

## Xcode’da açma ve TestFlight

1. Xcode 15+ ile `kode/ios/KODE.xcodeproj` dosyasını açın. Proje yoksa:
   ```bash
   cd kode/ios
   python3 generate_xcodeproj.py
   # veya: xcodegen generate
   ```
2. `KODE` hedefini seçin → **Signing & Capabilities**.
3. **Team** olarak Apple Developer hesabınızı seçin.
4. **Bundle Identifier** değerini kendi kimliğinizle değiştirin (ör. `com.sirketiniz.kode`).
5. Gerçek cihazda bir kez çalıştırıp Kamera, Mikrofon ve Face ID izinlerini doğrulayın.
6. Şema: `KODE`, hedef: **Any iOS Device (arm64)**.
7. **Product → Archive**.
8. Organizer’da **Distribute App → App Store Connect → Upload**.
9. App Store Connect’te uygulamayı oluşturun, derlemeyi TestFlight’a alın, iç testçileri ekleyin.

iOS varsayılan röle adresi `kode/ios/Packages/KODECore/Sources/KODECore/RelayConfig.swift` içindeki `KodeRelayConfig.baseURL` sabitinden okunur (`https://kode-relay.kode-relay.workers.dev`). Ayarlar’da sunucu adresi veya demo anahtarı gösterilmez. iOS önce `wss://…/v1/ws` dener; yükseltme olmazsa HTTPS `POST /v1/send` ve `POST /v1/poll` yedekte kalır. Node röle `kode/relay-server` değişmeden durur. Android istemcisi bu turda Worker’a taşınmadı.

Ses ve kamera aramaları her aramadan önce `POST /v1/turn-credentials` ile kısa ömürlü Cloudflare TURN (UDP/TCP/TLS 443) alır; `TURN_KEY_ID` / `TURN_KEY_API_TOKEN` yoksa uç `stun:stun.cloudflare.com:3478` döner. Birincil medya yolu Cloudflare Realtime SFU’dur: Worker `SFU_APP_ID` / `SFU_APP_TOKEN` ile oturum açar, istemci jetonu görmez. Kareler `RTCFrameCryptor` ile uçtan uca şifrelenir; SFU yalnızca şifreli kare görür. SFU sırları yoksa veya kare şifreleme kurulamazsa 1:1 arama mevcut P2P DTLS yoluna düşer. Şifresiz SFU medyası gönderilmez. Offer/answer/ICE, mevcut arama anahtarıyla AES-GCM mühürlenir ve kimlik anahtarıyla imzalanır; DTLS parmak izi SDP ile birlikte bağlanır. Sinyal rölede yalnızca opak blob olarak `POST/GET /v1/call-signal` veya WebSocket üzerinden durur. ICE yaklaşık 7 saniyede bağlanmazsa arama mevcut şifreli relay ses/JPEG yoluna düşer; arayüzde **Doğrudan bağlantı**, **SFU · uçtan uca şifreli** veya **Relay üzerinden** görünür. GIF araması `/v1/gifs` üzerinden kalır; GIF dosyaları `/v1/gif` ile Worker’dan akar, alıcı IP’si GIPHY’ye gitmez. Sekmeler: Sohbetler, Alanlar, KODE Feed, Ayarlar. KODE Feed yalnızca arkadaşlara gider; hikâye 12 saat, gönderi 24 saat sonra silinir. Worker yalnızca şifreli bayt tutar. KODE şu an yalnızca Türkiye’den kullanılabilir.

Worker dağıtımı: `kode/relay-worker/README.md`.

## Tema ve dil

Varsayılan vurgu **KODE Kızıl `#C81E32`** (basılı `#A81628`). Yüzey temaları: Saf Siyah (OLED), Grafit Koyu (varsayılan), Gece Taşı, Kağıt Açık. Dil: Sistem, Türkçe, English, Deutsch, Español, Français, Русский, العربية (RTL), 中文, 日本語, Português.

Varsayılan uygulama ikonu **Gizli Mühür**: OLED siyah zemin, kızıl sekizgen mühür ve ortadan ikiye ayrılmış iç şifre halkası. İkonu yeniden üretmek için:

```bash
cd kode/ios
python3 generate_app_icon.py
```

## Ücretsiz Apple ID ile yükleme (AltStore / SideStore / Sideloadly)

GitHub’da **KODE iOS CI** çalıştıktan sonra ilgili çalışmanın **Artifacts** bölümünden `KODE-unsigned-ipa` dosyasını indirin. İçindeki `KODE.ipa` imzasızdır. AltStore, SideStore veya Sideloadly’yi açın, ücretsiz iCloud Apple ID’nizle giriş yapın ve `KODE.ipa` dosyasını iPhone’a yükleyin. Ücretsiz hesaplarda uygulama genelde 7 günde bir yeniden imzalanmalıdır. İlk açılışta **Ayarlar → Genel → VPN ve Cihaz Yönetimi** altından geliştirici uygulamasına güvenin.

## CI

`.github/workflows/kode-ios-ci.yml` `pull_request`, `main` dalına `push` ve `workflow_dispatch` ile çalışır; aynı ref üzerindeki eski koşular iptal edilir. Röle testleri, `swift test`, `macos-26-intel` üzerinde `xcodebuild`, iOS birim testleri ve imzasız `KODE.ipa` üretimi yapılır.
