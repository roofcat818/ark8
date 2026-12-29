# Köz yerleşim sistemi

Kaynak: `ios/KODE/KozLayout.swift`, `ios/KODE/KozDesign.swift` (KozBackdrop), `ios/KODE/KozBuild35.swift` (KozChromeSurface).

Kopuk görünümün nedenleri: her sayfanın kendi kutusuna göre çizdiği gradyan, başlık ve çubuklarda düz opak zeminler, kaydırma alanına sabitlenmiş kenar geçişleri ve sekme çubuğunun kırpılan içeriğin üstüne binmesi.

## Kurallar

1. **Tek zemin.** Her ekran `KozBackdrop()` ya da `.kozScreen()` kullanır. Işıma ekran koordinatlarına bağlıdır; sayfalar arasında çizgi oluşmaz. Düz `palette.background` kullanma.
2. **Çubuklar.** Üst bar, sekme çubuğu, sohbet başlığı ve yazma alanı `.kozChrome(.top)` / `.kozChrome(.bottom)` yüzeyini paylaşır. Bunlar VStack içinde dizilir; içerik altlarına girmez.
3. **Alt başlık.** Arama, sekme ve filtre satırları `.kozSubHeader { ... }` ile doğrudan kaydırma görünümüne bağlanır. Dinlenirken şeffaftır, içerik kayınca hafif malzeme alır.
4. **Boşluklar.** `KozLayout` değerleri ve `.kozContentInsets()` kullanılır. Yüzen düğmesi olan sayfalarda alt boşluk `KozLayout.fabClearance` olur.
5. **Yeni ekranlar.** Kaydırılan sayfa için `KozScrollScreen`, sohbet benzeri sayfa için `KozConversationScaffold`.
6. **Yasak.** Kaydırma alanının üstüne sabit geçiş veya gölge bandı koyma.
