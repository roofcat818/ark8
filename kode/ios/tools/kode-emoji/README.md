# KODE EMOJİ üretim aracı

KODE EMOJİ paketini ("Köz Mürekkep" tarzı) yeniden üretir.

## Kaynaklar
- Microsoft Fluent Emoji, Flat SVG (MIT), commit `1ffb34c`
- Google Noto Emoji 2D SVG (Apache 2.0), commit `3f09871` — Fluent'te olmayan emojiler
- Noto region-flags waved SVG (kamu malı) — ülke bayrakları
- Unicode `emoji-test.txt` 18.0 — hedef liste (fully-qualified emojiler)
- `custom/` — KODE'ye özel, Unicode'da olmayan emojiler (aşağıya bakın)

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
- `emoji.pack`: art arda eklenmiş WebP görselleri (72 px; en yaygın emojiler ve KODE'ye özel büyük emojiler için ayrıca 180 px).
- `index.json`: `emoji` ve `large` sözlükleri, FE0F'siz küçük harfli onaltılık kod noktası dizisini (`1f44d_1f3fd`) `[başlangıç, uzunluk]` ile eşler. `groups` seçici kategorileridir.
- `Licenses/`: uygulamada gösterilen lisans metinleri.

## KODE'ye özel emojiler (`custom/`)
Unicode'da bulunmayan emojiler `custom/custom.json` ile eklenir. Her kayıt `build_pack.py` tarafından
Unicode listesinden sonra paketlenir; `--custom <klasör>` ile başka bir klasör verilebilir.

```json
{
  "emoji": [
    {
      "codepoints": "1F3F4 E006B E006B E0074 E0063 E007F",
      "name": "KKTC bayrağı",
      "svg": "kktc.svg",
      "kind": "flag",
      "large": true,
      "group": "Bayraklar",
      "after": "🇹🇷"
    }
  ],
  "front": { "Bayraklar": ["🇹🇷", "1F3F4 E006B E006B E0074 E0063 E007F"] }
}
```

- `codepoints`: boşlukla ya da `_` ile ayrılmış onaltılık kod noktaları. Anahtar, diğer emojilerdeki gibi FE0F atılarak üretilir.
- `svg`: klasör içindeki SVG dosyası. `kind`: `flag`, `noto` ya da `fluent` (restyle hattını seçer).
- `large`: `true` ise 180 px sürüm de üretilir.
- `group`: seçici grubunun Türkçe başlığı. `after`: bu emojinin hemen ardına yerleştirilecek mevcut emoji.
- `front`: listedeki emojileri grubun önüne, genel simgelerden sonra ve ülke bayraklarından önce taşır.

Şu an tek kayıt KKTC bayrağıdır. KKTC bayrağı Unicode emoji değildir; KODE'ye özel etiket dizisiyle
kodlanır: 🏴 (U+1F3F4) + "kktc" etiket harfleri (U+E006B U+E006B U+E0074 U+E0063) + CANCEL TAG (U+E007F).
Diğer platformlarda bu dizi siyah bayrak olarak görünür. Çizim `custom/make_kktc.py` ile KKTC Millî Eğitim
ve Kültür Bakanlığı ölçü sayfasındaki oranlardan sıfırdan üretilir ve Noto dalgalı bayrak şablonuna oturtulur
(`python custom/make_kktc.py custom/kktc.svg`).

## Dönüşüm
`restyle.py`: Köz renk eşlemesi, mürekkep dış kontur, hafif büyütme, sağ alt gölge ve sağ üstte köz parıltısı. Bayraklarda ülke renkleri tanınsın diye renk eşlemesi yarı güçte uygulanır.
