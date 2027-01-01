# Kâğıt yeni sistem

Bu belge sıcak kâğıt işinin bağlayıcı özetidir. Kaynak, sahibin seçtiği tasarım niyetidir. Eski ajan talimatındaki “plan belgelerinden özellik uydurma” ve “Spark yerinde kalır” cümleleri bu niyetle çelişirse vizyon ve maketler geçerlidir.

Kabul: ekran ilgili maketle aynı yerleşimde durur. Eski ekranı kâğıt rengine boyamak kabul değildir.

Sahibin önceki asistan Atlas ile konuşmasındaki mavi mesajlar ve orada onaylanan kararlar bu belgenin parçasıdır.

## Bilgi mimarisi

Dört kapı. Alt çubuk uygulamanın haritasıdır. Sıra: Sohbet, Alan, Sahne, Sen.

| Sekme | İş |
|---|---|
| Sohbet | DM, grup, kişiler, arama geçmişi, Ses İzi |
| Alan | Topluluk, metin ve ses odaları, Canlı Masa, davet |
| Sahne | Karakter, iz, çember, görev, mağaza, stüdyo. Spark’ın yeni hali |
| Sen | Profil, durum, müzik, gizlilik, ayarlar |

Bildirim ve şimdi çalan üst şeritte kalır. Sohbet evinde bunlar başlığın sağındaki haplardır. Spark üst köşede durmaz; Sahne sekmesidir. Gönderi veya hikâye paylaş kalemi kalkmıştır.

Koyu zemin arama, Sen kahramanı ve sahne kartındadır. Diğer zemin kâğıttır.

## Sahne sistemi

Seçilen yön **A — Sahne**. B Mozaik ve C Bağ seçilmedi.

Herkes bir Spark karakteri seçer ve uygulamada o karakter olarak görünür. Karakterler: Mıstık, Pera, Duman, Löp ve sahip olunan diğer yüzler. Çember, arkadaş grubudur. Örnek ad: Kod Ekibi. Çember, Canlı Masa değildir.

1. İlk açılış `ui-16` tanıtımıdır: Sohbet, Alan, Arama. Karakter seçimi bu ekranda yoktur.
2. Karakter seçimi ve “Sahneyi aç” Sahne sekmesine ilk girişte olur. “Sahneyi aç” kişinin köşesini kurar. Sonraki Sahne ziyaretlerinde seçim tekrarlanmaz.
3. Sahne sekmesi Spark sekmesinin yerini alır. Üstte arkadaşların yuvarlak karakterleri durur. Kaydırınca sahne büyür. Satır örneği: “Pera yeni poz açtı, bugün sahnesinde 3 iz var.”
4. Sahne ziyareti: karakter ortada, başkalarının bıraktığı notlar altta. **İz bırak** o sahneye herkese açık not bırakır. **Yaz** özel mesajdır. Altta o kişinin Alan’ına geçiş vardır.
5. İz, gönderi ve beğeninin yerini alır. Kişi kendi karakterinin bir pozunu seçer ve bir cümle yazar. İz o sahnede kalır, grup görür.
6. Çember ekranı: ortada sen, çevrede arkadaşlar. Altta yapılacaklar: “Lara ilk sahnesini açtı, karşıla”, “Ece’nin sahnesine 3 iz geldi, bak”, “Arda 2 gündür uğramadı, iz bırak”. Görevler karşılamayı ve ziyareti ödüllendirir. Mağaza, stüdyo ve görevler Sahne’nin altındadır.

Mağaza yalnız satın alır: Spark bakiyesi, istek listesi, Nadir / Özel / Karakter filtreleri, uygulamadaki gerçek fiyatlar. Stüdyo yalnız sahip olunanı giydirir. Stüdyo iki kiptir:

- **Hazır paket.** Her karakterin paketi profil kartı gibi durur. Kapak arkada, poz çerçevenin içinde, seviye çerçevenin yuvasında, çıkartmalar altta. **Kullan** tek dokunuşla giydirir.
- **Karıştır.** Poz, çerçeve ve kapak ayrı seçilir. Kapak karakterden bağımsızdır.

Emekli çerçeveler ve Duman Canavar görünmez.

Profil kartı giyilen kapak, poz, çerçeve ve seviyeyi gösterir. Ad, KODE adı, durum ve kısa not durur. Sohbet yüzünden, Alan üyesinden ve Sahne yüzünden açılır. Düğmeler: Mesaj, Ara, Sahne.

Avatar görünen her yerde mevcut Spark çerçevesi, mevcut ölçü ve oranıyla durur: Sahne yüz rayı ve sahne kartı, sohbet listesi, Alan üye yüzleri, profil kartı, gelen arama, Canlı Masa koltukları. Çerçeve yeniden çizilmez, boyanmaz, kırpılmaz. Sen kahramanı `ui-07`deki gibi çerçevesizdir: 112 pt daire, 3 pt `#F3EADC` kenar.

Liste satırı tek bileşendir: `KagitRow`. `TASARIM-SISTEMI.md` Satır kuralı geçerlidir. Yüz yuvası 52 pt, ad 16/700, önizleme 13 `muted`, saat 11, dikey pay 12, sabit yükseklik 76 pt. Çerçeveli yüz Üyeler rayındaki 36 pt deliği kullanır. Çerçeve tuvali yuvanın biraz dışına taşabilir; satır yüksekliği değişmez. Sohbet Mesajlar, Kişiler ve Aramalar bu satırı kullanır. Ayar kartları satır kartı olarak kalır. Alanlar listesi kapak kartıdır, bu satır değildir.

Alan evinin üst bandı Alan kapağını ve Alan fotoğrafını gösterir. Kapak yoksa `ui-04` pine geçişi kalır. Yönetici kapağa veya fotoğrafa dokununca doğrudan değişir. Alan ayarlarında Alan kapağı ve Alan fotoğrafı üstte büyük durur. Dokununca doğrudan değişir. Ayrı bir değiştir düğmesi yoktur.

Alan listesinin ayrı kâğıt maketi yoktur. `SAYFA-ENVANTERI.md` bu sayfayı `ui-04` kalıbı sayar: Alan satırı, oluştur, katıl. `EKRANLAR.md` `ui-04`ün `AlanlarView` yerine geçtiğini yazar; `ui-05` oda sohbeti, `ui-24` Canlı Masa’dır. Liste Alan evindeki Alanlar düğmesinden açılır. Satır kapak küçük resmi, Alan fotoğrafı, ad, üye sayısı, canlı Masa ve okunmamışı gösterir. Oluştur, katıl ve davet mevcut `createAlan`, `joinAlan` ve `KozAlanInviteView` yolunu kullanır.

Gelen aramada arayanın giydiği kıyafet mini profil kartı olarak çıkar: kapak arkada, poz çerçevenin içinde, seviye yuvada.

Boş sohbet, dolu sohbet ekranının boş halidir. Aynı başlık, aynı yazı çubuğu, aynı yerleşim.

## Sohbet yazı çubuğu ve Lightning

Bu kararlar Sohbet ve Alan sohbet aşamaları içindir. Bu aşamada sohbet ekranı kurulmaz.

Her sohbet yazı çubuğunda emoji, GIF ve çıkartma durur: bire bir sohbet, grup, Alan odası / `#kanal`, Masa sohbeti. Üçü de depodaki mevcut paketleri açar. Sistem emojisi, yeni emoji çizimi ve yeni çıkartma paketi kullanılmaz.

GIF mevcut KLIPY çekmecesidir. Çıkartma mevcut Spark çekmecesidir; Mıstık çekmecesinin kâğıt maketi `ui-29`dur. Sahip örneği “ui-27 Mıstık çekmecesi” dedi; pakette `ui-27` yeni ankettir, çekmece `ui-29`dur.

### KODE emoji paketi

Yazı çubuğundaki emoji düğmesi `EmojiStickerDrawer`ı açar. Çizimler `KODEEmojiStore` üzerinden `KODEEmojiGlyph` ile gelir. Ayarlardaki “KODE Emoji” anahtarı varsayılan açıktır; kapanınca aynı karakterler iPhone görünümüne düşer. Sohbet aşaması paketi kaynak olarak korur, yerine sistem klavyesi koymaz.

- `kode/ios/KODE/KODEEmoji/emoji.pack` — paketlenmiş WebP görseller, 72 px; 301 emoji için ayrıca 180 px
- `kode/ios/KODE/KODEEmoji/index.json` — Unicode 18.0, 3964 emoji, 9 grup: Yüzler, İnsanlar, Doğa, Yiyecek, Seyahat, Aktiviteler, Nesneler, Semboller, Bayraklar
- `kode/ios/KODE/KODEEmoji/Licenses/` — Fluent MIT, Noto Apache 2.0, bayrak lisansı
- `kode/ios/tools/kode-emoji/` — paketi üretir. `custom/` içindeki tek KODE’ye özel kayıt KKTC bayrağıdır
- `kode/ios/KODE/EmojiCatalog.swift` — seçici kategorileri; paket okunamazsa kısa yedek liste
- `kode/ios/KODE/KODEEmojiRenderer.swift` — `KODEEmojiStore`, `KODEEmojiGlyph`
- `kode/ios/KODE/KODEEmojiAnimationViews.swift` — hareketli emoji
- `kode/ios/Packages/KODECore/Sources/KODECore/KODEEmojiIndex.swift` — dizin ve `KODEEmojiAnimation`
- `kode/ios/Packages/KODECore/Sources/KODECore/KODEEmojiMotion.swift` — hareket
- `kode/ios/Packages/KODECore/Sources/KODECore/EmojiSearch.swift` — arama
- `kode/ios/KODE/ChatPickerPanel.swift` — `EmojiStickerDrawer`
- `kode/ios/KODE/SettingsViews.swift` — “KODE Emoji” anahtarı
- `kode/ios/KODE/Models.swift` — `settings.kodeEmoji`

`kode-yedek` içinde `emoji.pack` yoktur. Emoji işinin eski kaydı `kode-yedek/kod/build48/kode-spark-emoji.bundle`dır.

### Spark avatar çıkartma paketleri

Çıkartma düğmesi `SparkStickerPickerDrawer`ı açar. Her Spark avatarının kendi paketi vardır. Göndermek için o avatarın mağaza kalemi `ownedSparkItems` içinde olmalıdır. `KODEStickerWire.canSend(pack:ownedItems:)` bunu `character.storeItemID` ile denetler. Eski genel `spark_avatar` kalemi Mıstık paketini açmaz.

Çekmece bütün karakterleri gösterir. Sahip olunmayan paket kilitlidir: yüz soluk, kilit işareti, “çıkartmaları kilitli”. Gönderim `AppModelMessaging`, `AppModelSocial` ve grup yazı çubuğunda aynı kapıdan geçer. Sahip değilse ileti gitmez.

| Paket | Kapı | Katalog | Görseller |
|---|---|---|---|
| Mıstık | `spark_avatar_mistik` | `MistikSticker.current` 10 + `legacy` 10 | `MistikSticker_01-selam` … `MistikSticker_10-gag`, eski paket `MistikPose_*` |
| Duman | `spark_avatar_duman` | `SparkSticker.dumanAll` | `DumanSticker_01-selam` … `DumanSticker_10-gag` |
| Pera | `spark_avatar_pera` | `SparkSticker.peraAll` | `PeraSticker_01-selam` … `PeraSticker_10-gag` |
| Kaptan Tuş | `spark_avatar_kaptan` | `SparkSticker.kaptanAll` | `KaptanPose_kaptan`, `piyano`, `alkis`, `dalgali`, `sok`, `dil`, `selam`, `kahkaha`, `bekle`, `kactim` |
| Löp | `spark_avatar_lop` | `SparkSticker.lopAll` | `LopSticker_01-selam` … `LopSticker_10-gag` |
| Minder | `spark_avatar_minder` | `SparkSticker.minderAll` | `MinderSticker_01-selam` … `MinderSticker_10-gag` |
| Sakal | `spark_avatar_sakal` | `SparkSticker.sakalAll` | `SakalSticker_01-selam` … `SakalSticker_10-gag` |

Katalog: `kode/ios/Packages/KODECore/Sources/KODECore/SparkStore.swift` (`MistikSticker`, `SparkSticker`, `KODEStickerWire`) ve Löp / Minder / Sakal için `kode/ios/Packages/KODECore/Sources/KODECore/OzelSparkCharacters.swift`. Görseller: `kode/ios/KODE/Assets.xcassets/`. Sahiplik: `kode/ios/KODE/AppModelSpark.swift` `ownsSparkCharacter`. Tel: `[[kode:sticker:paket:id]]`.

`kode-yedek` içinde çıkartma PNG’si yoktur. Çizim betikleri: `kode-yedek/cizim-31-aralik/animasyon/scripts/export_stickers.py`, `fix_duman_stickers.py`, `cleanup_stickers_r2.py`.

`EmojiCatalog.swift` içindeki `KODEStickers` SF Symbol listesidir. Sohbet yazı çubuğu bunu kullanmaz.

Mevcut dosyalar, sohbet aşaması bunları korur:

- `kode/ios/KODE/ChatScreen.swift` — bire bir yazı çubuğu, emoji, `GIFDrawer`, çıkartma
- `kode/ios/KODE/ThreadChatViews.swift` — grup yazı çubuğu, emoji, GIF ve çıkartma
- `kode/ios/KODE/AlanViews.swift` — Alan odası yazı çubuğu, emoji, GIF ve çıkartma
- `kode/ios/KODE/ChatPickerPanel.swift` — `EmojiStickerDrawer`, `SparkStickerPickerDrawer`
- `kode/ios/KODE/KlipyClient.swift` — KLIPY GIF istemcisi

Sahip kararı: Lightning yalnız düzenli bire bir sohbettedir. Grup, Alan odası ve Masa Lightning göstermez. Alan odası yazı çubuğundaki Masa Lightning düğmesi kalkar: `AlanLightningComposerButton` ve `sendAlanTableLightning`. Bire bir Lightning durur: `NudgeComposerButton`, `sendNudge`, `NudgeBurstOverlay`, `SparkNudgeFloodOverlay`. Eski Masa Lightning iletisi gelirse satır saklanır, gösteri oynamaz. Ayrı bir röle ucu yoktur; oda iletisi `alanLightning` türü olarak durur ve kullanılmaz. Her Spark avatarının kendi Lightning animasyonu ve ikonu vardır. Güç tasarrufu Lightning gösterisini durdurmaz. Sohbet aşaması bu kodu ve varlıkları olduğu gibi korur:

- `kode/ios/KODE/ConveniencePack.swift` — `NudgeComposerButton`
- `kode/ios/KODE/SparkCharacterViews.swift` — `SparkVibrationIcon`, `SparkNudgeFloodOverlay`
- `kode/ios/KODE/MistikAvatarViews.swift` — `MistikVibrationIcon`, `MistikNudgeFloodOverlay`
- `kode/ios/KODE/RareSparkCharacterViews.swift` — `KaptanNudgeShowOverlay`
- `kode/ios/KODE/OzelSparkCharacterViews.swift` — `LopNudgeShowOverlay`, `MinderNudgeShowOverlay`, `SakalNudgeShowOverlay`
- `kode/ios/KODE/DesignSystem.swift` — `NudgeBurstOverlay`, `LightningStormOverlay`, `NudgeSystemLine`
- `kode/ios/KODE/RootView.swift` — Lightning katmanı, `NudgeShakeModifier`
- `kode/ios/KODE/ChatScreen.swift` — bire bir sohbet Lightning satırı ve sarsıntı
- `kode/ios/KODE/AppModelMessaging.swift` — `sendNudge`
- `kode/ios/KODE/Models.swift` — `NudgeBurstState`, ileti türü `nudge`
- `kode/ios/KODE/fx-nudge.wav` — Lightning sesi
- `kode/ios/Packages/KODECore/Sources/KODECore/NudgePolicy.swift` — Lightning aralığı
- `kode/ios/KODE/SettingsViews.swift` — Lightning izni

## Canlı Masa ve çember

Çember, Sahne’deki arkadaş grubu ekranıdır. Masa ile ilgisi yoktur.

Canlı Masa’nın kabul hedefi `ui-31`dir. Bu aşamada Masa kurulmaz; kararlar Masa aşaması içindir.

`ui-31` genişletilmiş Canlı Masa’dır: üstte koltuklar çemberde durur, altında yuvarlak kâğıt düğmeler, altta `#genel` sohbeti akar.

Masa aşamasında kapanan sahip kararları:

1. Koltukları bağlayan çember çizgisi daha görünür olur. Renk ve kalınlık kâğıt paletinde güçlenir.
2. Koltuklar mevcut Spark çerçevesini mevcut ölçüde kullanır.
3. Konuşma göstergesi, çerçevenin arkasında duran yumuşak bir ışık halkasıdır. Halka konuşanın ses düzeyine göre nabız atar. Çerçeve çizimi değişmez.
4. `ui-31`deki Sessiz düğmesinin dolu noktası kalkar. İkon net mikrofon / mikrofon-üstü-çizgi olur ve sessiz durumunu gösterir.
5. Kamera ve Ekran paylaş düğmeleri eklenir. Sıra: Sessiz, Kamera, Ekran paylaş, Hoparlör, Küçült, Ayrıl. Altı düğme 390 pt genişlikte aynı sıraya sığar: yan boşluk 16, sütun yaklaşık 60, daire 44, etiket 10 pt. En uzun etiket “Ekran paylaş”tır. Sığmazsa o etiket iki satıra iner; düğme düşmez.
6. Eski notlar ekran paylaşımını bekletmişti. Sahip düğmenin durmasını istedi. Masa aşamasında Ekran paylaş mevcut akışa bağlanır: `toggleCallScreenShare`, `BroadcastPickerButton`, `ScreenShareViewer`. Kod: `kode/ios/KODE/AppModelCalls.swift`, `kode/ios/KODE/AlanSahneViews.swift`, `kode/ios/KODE/RootView.swift`.

Küçültülmüş Masa `ui-32`dir: oda sohbetinin üstünde ince şerit, yüzler ve Aç. Masa sohbetinin yazı çubuğunda da KODE emoji paketi, GIF ve sahip olunan Spark çıkartma paketleri durur. Lightning Masa’da yoktur.

## Emekli

Sahip onayladı. Arayüzden ve relay worker’dan kalkar. Worker bu değişiklikte deploy edilmez.

- Eski Akış gönderi listesi
- Hikâyeler ve hikâye izleyici
- KODE World
- Beğeni / gönderiye Spark
- Üstteki paylaş kalemi ve Hikâye / Gönderi sayfası

Hikâye izleyici maketi `ui-28` çizilmiş olsa da emeklidir, yapılmaz.

Kaldırılan dosyalar: `KodeFeedView.swift`, `WorldViews.swift`, `StoryExtrasViews.swift`, relay `world.ts`, `test/world.test.ts`, `test/world-spark.test.ts`. Bildirim kutusu `FeedActivityView.swift` içinde durur.

Kaldırılan uçlar: `/v1/feed/list`, `/v1/score/add`, `/v1/world/put`, `/v1/world/get`, `/v1/world/list`, `/v1/world/delete`, `/v1/world/report`, `/v1/world/block`, `/v1/world/unblock`, `/v1/world/blocks`, `/v1/world/spark`.

Duran uçlar: sohbet medyası için `/v1/feed/put` (yalnız `media`) ve `/v1/feed/get`; Spark bakiyesi için `/v1/score/get`; bildirim için `/v1/report`. `FEED_BUCKET` / `kode-feed` kapak, kasa yedeği, görev, mağaza ve medya için durur. Ayrı bir Durable Object sınıfı yok, `deleted_classes` migration gerekmez.

Emekli olmayan her özellik planlanan girişten ulaşılır kalır.

## Sunucu ihtiyacı

Bugün var: hesap, arkadaş, mesaj, grup, Alan, Masa, arama, mağaza, istek listesi, görev defteri, Spark bakiyesi.

Sahne için yok, sonra yazılacak:

- Sahne kaydı
- İz (poz + cümle)
- Ziyaret
- Çember sıcaklığı (yeni gelen, soğuyan bağ). Mevcut `/v1/circle/*` arkadaş grafiğidir, Sahne çemberi değildir.
- Görev olayları: sahneye uğra, yeni geleni karşıla, kendi sahneni aç

İz, gönderi ucuna yazılmaz. Sahte sunucu çağrısı yapılmaz. Eksik veri, bayrak arkasında yerel örnek veriyle gösterilir.

## Ekran listesi

Durumlar:

- **kâğıt maket** — `ui-XX` sıcak kâğıt çizimi var
- **yalnız eski vizyon** — koyu ilk çizim var, kâğıt maket yok
- **çizilmedi** — ne kâğıt ne vizyon maketi yok
- **emekli** — çizilmiş olsa da yapılmaz

Atlas konuşması sırasında çember, sahne ziyareti, iz bırakma ve küçük Masa kâğıt dilinde yoktu. Sahip, mevcut çember ve sahne parçalarının atılmamasını istedi. Sonraki pakette `ui-32`, `ui-33`, `ui-34` ve `ui-35` kâğıt maket olarak duruyor. Bu belge güncel paketi esas alır. Kâğıt maket varsa hedef odur. Eski vizyon çizimi fikir kaydı olarak kalır, atılmaz.

| Ekran | Durum | Not |
|---|---|---|
| ui-01 Kapılar | kâğıt maket | Harita |
| ui-02 Sohbet listesi | kâğıt maket | Bu aşamanın Sohbet evi |
| ui-03 Sohbet | kâğıt maket | Sonraki aşama. Yazı çubuğunda KODE emoji, GIF ve Spark çıkartma. Lightning yalnız bire bir sohbette |
| ui-04 Alan evi | kâğıt maket | Bu aşamanın Alan evi. Üst bant Alan kapağını, işaret Alan fotoğrafını gösterir |
| Alan listesi | çizilmedi | `ui-04` kalıbı. Satır, oluştur, katıl. Ayrı maket yok |
| ui-05 Alan odası | kâğıt maket | Sonraki aşama. Yazı çubuğunda KODE emoji, GIF ve Spark çıkartma. Lightning yok |
| ui-06 Arama | kâğıt maket | Sonraki aşama |
| ui-07 Sen | kâğıt maket | Bu aşamanın Sen evi. Kahraman çerçevesiz kalır |
| ui-08 Sahne | kâğıt maket | Bu aşamanın Sahne evi |
| ui-09 Mağaza | kâğıt maket | Yalnız satın alır |
| ui-10 Paket | kâğıt maket | |
| ui-11 Stüdyo ilk çizim | kâğıt maket | Karıştır |
| ui-12 Çerçeve ve kapak | kâğıt maket | |
| ui-13 Hazır paket ve karıştır | kâğıt maket | |
| ui-14 Profil kartı | kâğıt maket | Mesaj, Ara, Sahne |
| ui-15 Giriş | kâğıt maket | |
| ui-16 İlk açılış tanıtımı | kâğıt maket | İlk açılış budur: Sohbet, Alan, Arama. Karakter seçimi burada yoktur |
| ui-17 Kilit | kâğıt maket | |
| ui-18 / ui-18b Gelen arama | kâğıt maket | ui-18b giyimli mini kart |
| ui-19 Kişiler | kâğıt maket | |
| ui-20 Aramalar | kâğıt maket | |
| ui-21 Arkadaş ekle | kâğıt maket | KODE adı ve QR |
| ui-22 Grup | kâğıt maket | |
| ui-23 Alan ayarları | kâğıt maket | Kapağa ve fotoğrafa dokununca değişir |
| ui-24 Canlı Masa | kâğıt maket | Çember koltuk, sohbet yok. Sahip isteği ui-31 |
| ui-25 Görevler | kâğıt maket | |
| ui-26 Medya | kâğıt maket | |
| ui-27 Yeni anket | kâğıt maket | |
| ui-28 Hikâye izleyici | emekli | Çizildi, yapılmaz |
| ui-29 Çıkartma çekmecesi | kâğıt maket | Mıstık çekmecesi. Her sohbet yazı çubuğu mevcut Spark paketlerini açar; paket avatar sahibine kilitlidir |
| ui-30 Boş sohbet | kâğıt maket | Dolu sohbetle aynı kabuk |
| ui-31 Canlı Masa + sohbet | kâğıt maket | Masa aşamasının hedefi. Üstte çember koltuk. Düğmeler: Sessiz, Kamera, Ekran paylaş, Hoparlör, Küçült, Ayrıl. Altta `#genel` sohbeti |
| ui-32 Küçük Masa | kâğıt maket | Oda sohbetinin üstündeki küçültülmüş Masa şeridi |
| ui-33 Çember | kâğıt maket | Atlas sırasında kâğıtta yoktu, sonra çizildi. Masa değildir |
| ui-34 Sahne ziyareti | kâğıt maket | Atlas sırasında kâğıtta yoktu, sonra çizildi. Alan düğmesi makette yok; sahip kararı duruyor |
| ui-35 İz bırak | kâğıt maket | Atlas sırasında kâğıtta yoktu, sonra çizildi |
| Vizyon 01 yön A | yalnız eski vizyon | Seçilen yönün koyu çizimi |
| Vizyon 02 yön B | yalnız eski vizyon | Seçilmedi |
| Vizyon 03 yön C | yalnız eski vizyon | Seçilmedi |
| Vizyon 04 ilk koşu | yalnız eski vizyon | Karakter seç, Sahneyi aç. Kâğıt maket yok |
| Vizyon 05 sahneler | yalnız eski vizyon | Kâğıt karşılığı ui-08 |
| Vizyon 06 ziyaret | yalnız eski vizyon | Kâğıt karşılığı ui-34. Alan düğmesi vizyonda var |
| Vizyon 07 iz bırak | yalnız eski vizyon | Kâğıt karşılığı ui-35 |
| Vizyon 08 çember | yalnız eski vizyon | Kâğıt karşılığı ui-33 |
| Vizyon 09 görev ve mağaza | yalnız eski vizyon | Kâğıt karşılığı ui-25 ve ui-09 |
| Sahne ilk açılış, kâğıt dilinde | çizilmedi | Vizyon 04 eski dilde. Sahne sekmesine ilk girişte, karakter yoksa aynı seçim kâğıt kalıbıyla görünür |

## Bu aşama

Yapılan: belge, krom, dört sekme evi, ui-01 önizlemesi, emekli girişlerin kalkması.

İlk açılış `ui-16` tanıtımıdır. Karakter seçimi uygulama açılışında durmaz.

Sahne evi ui-08 yerleşimindedir. Yüz rayı kaydırınca sahne değişir. Sahne sekmesine ilk girişte karakter yoksa seçim görünür; kâğıt maketi olmadığı için vizyon 04’ün kâğıt kalıbıdır. “Sahneyi aç” köşeyi kurar.

Yapılmayan: sohbet içi, Alan odası, mağaza, stüdyo, çember, ziyaret, iz bırakma, Masa’nın yeni yerleşimi. Sahne evindeki İz bırak ve Yaz düğmeleri durur. İz bırak tam ekranı sonraki aşamadadır. Yaz, o kişi bir sohbetse mevcut sohbeti açar.

Sahne evi örnek sahne verisini `-KODEKagitSahneSample` veya kabul çekimi `-KODEKagitStage1Tabs` ile gösterir. Bayrak yoksa yerel arkadaş ve kendi karakter kullanılır; iz sayısı uydurulmaz.

## Aşama sırası

1. Belge, krom, dört ev, emekli girişler. Bu aşama. Sahne evi ui-08. Karakter seçimi Sahne sekmesine ilk giriştedir.
2. Sohbet içi, boş sohbet, kişiler, aramalar, grup. `ui-03`, `ui-19`–`ui-22`, `ui-26`, `ui-27`, `ui-29`, `ui-30`. Her yazı çubuğunda mevcut KODE emoji paketi, GIF ve sahip olunan Spark çıkartma paketleri. Sistem emojisi ve yeni paket yok. Lightning yalnız bire bir sohbette; mevcut animasyon ve ikon dosyaları korunur.
3. Alan odası, ayarlar, Masa. `ui-05`, `ui-23`, `ui-31`, `ui-32`. Masa hedefi `ui-31`: üstte çember koltuk, Sessiz / Kamera / Ekran paylaş / Hoparlör / Küçült / Ayrıl, altta `#genel` sohbeti. Küçültülmüş Masa `ui-32` oda sohbetinin üstündedir. Çember çizgisi kâğıt paletinde daha görünür olur. Koltuklar mevcut Spark çerçevesini mevcut ölçüde kullanır. Konuşma, çerçevenin arkasında ses düzeyine göre nabız atan yumuşak ışık halkasıdır; çerçeve çizimi değişmez. Alan odası ve Masa yazı çubuğunda KODE emoji paketi, GIF ve Spark çıkartma paketleri durur. Lightning bu ekranlarda yoktur.
4. Arama ve gelen arama. `ui-06`, `ui-18b`.
5. Sahne çemberi, ziyaret, iz, Sahne ilk giriş seçiminin tam ekranı. `ui-33`, `ui-34`, `ui-35`. Sunucu bu aşamada gerekir.
6. Görevler. `ui-25`.
7. Mağaza ve paket. `ui-09`, `ui-10`.
8. Stüdyo ve profil kartı. `ui-11`–`ui-14`.
9. Giriş, tanıtım, kilit. `ui-15`–`ui-17`. Tanıtım `ui-16` olarak kalır: Sohbet, Alan, Arama.

## Açık sorular

- Hikâye davet kartı Alan davetinin hikâye yoluydı. Hikâye emekli. Davet kartının yeni yeri karar bekler.
- Kapandı: ilk açılış `ui-16` tanıtımıdır (Sohbet, Alan, Arama). Karakter seçimi ve “Sahneyi aç” Sahne sekmesine ilk girişte olur.
- Atlas notu: sistem arkadaşlığı kuruyor; kimin ne oynadığı ve birlikte oynama bağı zayıf. Bu belge oyun özelliği uydurmaz.
- Beğeniyle gelen Spark’ın kesilip kesilmeyeceği sunucu kararıdır. Arayüz beğeniyi göstermez.
- `ui-34` ziyaret maketinde Alan düğmesi yok. Sahip kararı: ziyaret ekranının altında o kişinin Alan’ına geçiş durur. Çizim ile karar ayrışıyor.
