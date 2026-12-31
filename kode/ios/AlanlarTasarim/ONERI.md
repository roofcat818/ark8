# Alanlar tasarım önerisi

Durum: yalnızca öneri. Yayın uygulamasına alınmadı. TestFlight yok. Birleştirilmeyecek.

Simülatörde bugünkü akış (`-KODEAlanDemo`, Kod Ekibi) gezildi: liste, Alan’a giriş, oda değiştirme, Masa, davet, Kodi, üyeler.

## Bugünkü akışta görülenler

- Liste kullanılabilir. Üstte hâlâ Alanlarım / Kod Ekibi seçimi duruyor. Kart “3 oda” diyor; ses odası Sohbet çiplerde yok.
- Alan’a girince sohbetten önce üst üste denetim var: seçim, Alan başlığı, üyeler, Davet et, Kodi robotu, oda çipleri, Canlı Masa, yazı alanı, alt bar. Mesaj alanı kısa kalıyor; sabit not kesiliyor.
- Oda değiştirmek tek dokunuş. Çipler yalnızca yazı odalarını gösteriyor. Masa çubuğu boş Duyurular odasında da duruyor.
- Masa’yı büyütünce sohbet tamamen kapanıyor. İki masa ve boş koltuklar ayrı bir ekran.
- Davet ayrı bir sayfa. İnsan daveti ile Kodi satırı aynı sayfada.
- Kodi robotu sohbeti bırakıp uzun bir komut listesi açıyor. Oylama zaten sohbette duruyor; düğme aynı işi ikinci kez yapıyor.
- Üye sayfası işe yarıyor, ama her satırda Rol ver ve çıkar duruyor.

## Önerilen yön: Doğrudan oda

Alanlar sekmesi bir liste açar. Bir Alan’a dokununca son kullanılan oda sohbeti açılır.

- Liste: ad, son mesaj, saat, okunmamış, masada biri varsa yeşil nokta. Oluşturma ve bağlantıyla katılma tek `+` düğmesinde. Alanlarım / Alan adı seçimi kalkar.
- Alan içi başlık: geri, Alan adı, oda adı. Oda adına dokununca yazı ve ses odaları aynı listede açılır. Üye sayısı aynı başlıkta; üyeler ve davet oradan açılır.
- Kodi ayrı düğme değildir. Sohbette bot olarak yazar; oylama kartı mesajın altındadır. Komut listesi gerekirse yazı alanından `/` ile açılır.
- Masa sohbetin üstünde ince bir şerittir: kim konuşuyor ve Katıl. Katılınca şerit koltuklara açılır. Sessiz, hoparlör ve Ayrıl oradadır. Sohbet altta durmaya devam eder.
- Ayarlar başlıktaki Alan adından açılır: kapak, odalar, üyeler ve davet, Kodi, bildirimler, ayrıl.

Performans: liste tek kaydırma yüzeyidir. Açık Alan yalnızca seçili odanın mesajlarını ve masa özetini tutar. Diğer odalar, oda sayfası açılınca yüklenir.

## İkinci yön: Alan sahnesi

Alan’a girince önce kapak ve oda listesi görünür. Sohbet bir dokunuş sonra açılır. Kapak ve odalar daha görünürdür; her girişte bir adım ekler. Günlük kullanım için doğrudan oda daha uygundur.

## Ekranlar

Maketler `-KODEAlanlarTasarim` ile açılır. Yayın Alanlar ekranı değişmedi.
