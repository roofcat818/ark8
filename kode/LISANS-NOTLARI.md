# Lisans ve uyum notları (Build 34)

## GIPHY
- Uygulama GIPHY API'sine doğrudan bağlanır. Mesajlarda yalnızca GIF kimliği ve rendition adı taşınır; medya adresi gösterim anında GIPHY'den alınır ve değiştirilmeden yüklenir.
- Anahtar: `ios/Config/GIPHY.local.xcconfig.example` dosyasını `ios/Config/GIPHY.local.xcconfig` olarak kopyalayıp `GIPHY_API_KEY` değerini girin. Bu dosya git'e girmez. Alternatif: `xcodebuild ... GIPHY_API_KEY=<anahtar>`.
- Info.plist anahtarı: `GIPHYAPIKey = $(GIPHY_API_KEY)`.
- Eski repoda açıkta kalan GIPHY anahtarı GIPHY geliştirici panelinden iptal edilmelidir.
- Atıf logosu: `Assets.xcassets/PoweredByGiphy.imageset`, kaynak https://media.giphy.com/giphy-attribution-marks.zip (`Poweredby_640px-Black_HorizLogo.png`).
- Relay'deki eski GIF rotaları 410 döner.

## Spotify
- `Assets.xcassets/SpotifyLogo.imageset` ve `SpotifyIcon.imageset`: https://developer.spotify.com/documentation/design adresindeki 2024 logo paketleri (beyaz sürümler).

## Yasal metinler
- `link-worker/src/legal.ts`: `LEGAL_CONTACT_EMAIL`, `LEGAL_CONTROLLER_NAME`, `LEGAL_CONTROLLER_ADDRESS` doldurulup `LEGAL_DRAFT = false` yapılmalı.
- `ios/KODE/KodeLegal.swift`: `KodeLegal.contactEmail` aynı adresle güncellenmeli.

## Açık kaynak lisansları
- `ios/KODE/Licenses/` klasörü pakete klasör olarak eklenir. Yeni lisans eklemek için metin dosyasını ve ayrı bir `<ad>.licenses.json` dosyasını bu klasöre koymak yeterlidir.
