# Lisans ve uyum notları (Build 34)

## KLIPY
- Uygulama KLIPY API'sine doğrudan bağlanır. Mesajlarda yalnızca GIF slug ve rendition adı taşınır; medya adresi gösterim anında KLIPY'den alınır ve değiştirilmeden yüklenir.
- Arama ve trend istekleri `content_filter=high` kullanır. Reklam nesneleri (`type=ad`) gösterilmez.
- Anahtar: derleme zamanı anahtarı varsa o kullanılır. Yoksa uygulama imzalı `POST /v1/klipy/key` ile Worker sırrı `KLIPY_API_KEY` değerini alır ve cihazda önbelleğe koyar. Arama ve medya yine doğrudan KLIPY'ye gider.
- İsteğe bağlı derleme anahtarı: `ios/Config/KLIPY.local.xcconfig.example` dosyasını `ios/Config/KLIPY.local.xcconfig` olarak kopyalayıp `KLIPY_API_KEY` değerini girin. Bu dosya git'e girmez. Boş bırakmak yayın betiklerini durdurmaz.
- Info.plist anahtarı: `KLIPYAPIKey = $(KLIPY_API_KEY)`.
- Zorunlu atıf: GIF arama alanı yer tutucusu `Search KLIPY`. `Powered by KLIPY` işareti GIF çekmecesinde görünür.
- Eski GIPHY mesajları doğrudan GIPHY medya adresinden oynatılmaya çalışılır; adres yoksa balon yeniden denenebilir şekilde boş kalır.
- Relay'deki eski GIF rotaları 410 döner.

## Spotify
- `Assets.xcassets/SpotifyLogo.imageset` ve `SpotifyIcon.imageset`: https://developer.spotify.com/documentation/design adresindeki 2024 logo paketleri (beyaz sürümler).

## Yasal metinler
- `link-worker/src/legal.ts`: `LEGAL_CONTACT_EMAIL`, `LEGAL_CONTROLLER_NAME`, `LEGAL_CONTROLLER_ADDRESS` doldurulup `LEGAL_DRAFT = false` yapılmalı.
- `ios/KODE/KodeLegal.swift`: `KodeLegal.contactEmail` aynı adresle güncellenmeli.

## Açık kaynak lisansları
- `ios/KODE/Licenses/` klasörü pakete klasör olarak eklenir. Yeni lisans eklemek için metin dosyasını ve ayrı bir `<ad>.licenses.json` dosyasını bu klasöre koymak yeterlidir.
