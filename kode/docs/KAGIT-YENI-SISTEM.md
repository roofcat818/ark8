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

Alan evinin üst bandı Alan kapağını ve Alan fotoğrafını gösterir. Kapak yoksa `ui-04` pine geçişi kalır. Yönetici kapağa veya fotoğrafa dokununca doğrudan değişir. Alan ayarlarında Alan kapağı ve Alan fotoğrafı üstte büyük durur. Dokununca doğrudan değişir. Ayrı bir değiştir düğmesi yoktur.

Gelen aramada arayanın giydiği kıyafet mini profil kartı olarak çıkar: kapak arkada, poz çerçevenin içinde, seviye yuvada.

Boş sohbet, dolu sohbet ekranının boş halidir. Aynı başlık, aynı yazı çubuğu, aynı yerleşim.

## Canlı Masa ve çember

Çember, Sahne’deki arkadaş grubu ekranıdır. Masa ile ilgisi yoktur.

Canlı Masa’nın kabul hedefi `ui-31`dir. Bu aşamada Masa kurulmaz; kararlar Masa aşaması içindir.

`ui-31` genişletilmiş Canlı Masa’dır: üstte koltuklar çemberde durur, altında Sessiz / Hoparlör / Küçült / Ayrıl, altta `#genel` sohbeti akar.

Masa aşamasında kapanan sahip kararları:

1. Koltukları bağlayan çember çizgisi daha görünür olur. Renk ve kalınlık kâğıt paletinde güçlenir.
2. Koltuklar mevcut Spark çerçevesini mevcut ölçüde kullanır.
3. Konuşma göstergesi, çerçevenin arkasında duran yumuşak bir ışık halkasıdır. Halka konuşanın ses düzeyine göre nabız atar. Çerçeve çizimi değişmez.

Küçültülmüş Masa `ui-32`dir: oda sohbetinin üstünde ince şerit, yüzler ve Aç.

## Emekli

Sahip onayladı. Arayüzden kalkar. Sunucu uçları bu aşamada durur.

- Eski Akış gönderi listesi
- Hikâyeler ve hikâye izleyici
- KODE World
- Beğeni / gönderiye Spark
- Üstteki paylaş kalemi ve Hikâye / Gönderi sayfası

Hikâye izleyici maketi `ui-28` çizilmiş olsa da emeklidir, yapılmaz.

Sunucuda şimdilik duran, arayüzü kalmayan uçlar:

- `/v1/feed/put`, `/v1/feed/get`, `/v1/feed/list`
- `/v1/score/add`, `/v1/score/get`
- `/v1/world/put`, `/v1/world/get`, `/v1/world/list`, `/v1/world/delete`, `/v1/world/report`, `/v1/world/block`, `/v1/world/unblock`, `/v1/world/blocks`, `/v1/world/spark`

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
| ui-03 Sohbet | kâğıt maket | Sonraki aşama |
| ui-04 Alan evi | kâğıt maket | Bu aşamanın Alan evi. Üst bant Alan kapağını, işaret Alan fotoğrafını gösterir |
| ui-05 Alan odası | kâğıt maket | Sonraki aşama |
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
| ui-29 Çıkartma çekmecesi | kâğıt maket | |
| ui-30 Boş sohbet | kâğıt maket | Dolu sohbetle aynı kabuk |
| ui-31 Canlı Masa + sohbet | kâğıt maket | Masa aşamasının hedefi. Üstte çember koltuk, Sessiz / Hoparlör / Küçült / Ayrıl, altta `#genel` sohbeti |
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
2. Sohbet içi, boş sohbet, kişiler, aramalar, grup. `ui-03`, `ui-19`–`ui-22`, `ui-26`, `ui-27`, `ui-29`, `ui-30`.
3. Alan odası, ayarlar, Masa. `ui-05`, `ui-23`, `ui-31`, `ui-32`. Masa hedefi `ui-31`: üstte çember koltuk, Sessiz / Hoparlör / Küçült / Ayrıl, altta `#genel` sohbeti. Küçültülmüş Masa `ui-32` oda sohbetinin üstündedir. Çember çizgisi kâğıt paletinde daha görünür olur. Koltuklar mevcut Spark çerçevesini mevcut ölçüde kullanır. Konuşma, çerçevenin arkasında ses düzeyine göre nabız atan yumuşak ışık halkasıdır; çerçeve çizimi değişmez.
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
