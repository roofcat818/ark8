# KODE EMOJİ üretim aracı

KODE EMOJİ paketini ("Köz Mürekkep" tarzı) yeniden üretir.

## Kaynaklar
- Microsoft Fluent Emoji, Flat SVG (MIT), commit `1ffb34c`
- Google Noto Emoji 2D SVG (Apache 2.0), commit `3f09871` — Fluent'te olmayan emojiler
- Noto region-flags waved SVG (kamu malı) — ülke bayrakları
- Unicode `emoji-test.txt` 18.0 — hedef liste (fully-qualified emojiler)

Apple emoji çizimleri kullanılmaz ve iz sürülmez. Kaynak depolar büyük olduğu için repoya eklenmez.

## Yeniden üretme
```sh
cd kode/ios/tools/kode-emoji
python3 -m venv .venv && . .venv/bin/activate
pip install -r requirements.txt
./fetch_sources.sh /tmp/kode-emoji-src
python build_pack.py --src /tmp/kode-emoji-src
```

Çıktı `kode/ios/KODE/KODEEmoji/` klasörüne yazılır. Bu klasör Xcode projesine klasör referansı olarak eklenmiştir.

## Biçim
- `emoji.pack`: art arda eklenmiş WebP görselleri (72 px; en yaygın 300 emoji için ayrıca 180 px).
- `index.json`: `emoji` ve `large` sözlükleri, FE0F'siz küçük harfli onaltılık kod noktası dizisini (`1f44d_1f3fd`) `[başlangıç, uzunluk]` ile eşler. `groups` seçici kategorileridir.
- `Licenses/`: uygulamada gösterilen lisans metinleri.

## Dönüşüm
`restyle.py`: Köz renk eşlemesi, mürekkep dış kontur, hafif büyütme, sağ alt gölge ve sağ üstte köz parıltısı. Bayraklarda ülke renkleri tanınsın diye renk eşlemesi yarı güçte uygulanır.
