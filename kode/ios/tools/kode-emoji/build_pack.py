#!/usr/bin/env python3
"""KODE EMOJİ paketini üretir.

Çıktı (kode/ios/KODE/KODEEmoji/):
  emoji.pack   — art arda eklenmiş WebP görselleri
  index.json   — kod noktası dizisi -> [başlangıç, uzunluk], büyük sürümler ve seçici grupları

Kullanım:
  python build_pack.py --src <kaynak klasörü>

KODE'ye özel emojiler custom/ klasöründen eklenir (bkz. README.md).
"""
import argparse, glob, io, json, os, re, sys
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from restyle import restyle  # noqa: E402

TONES = ["Default", "Light", "Medium-Light", "Medium", "Medium-Dark", "Dark"]
GROUPS = {
    "Smileys & Emotion": "Yüzler",
    "People & Body": "İnsanlar",
    "Animals & Nature": "Doğa",
    "Food & Drink": "Yiyecek",
    "Travel & Places": "Seyahat",
    "Activities": "Aktiviteler",
    "Objects": "Nesneler",
    "Symbols": "Semboller",
    "Flags": "Bayraklar",
}
SIZE, LARGE, QUALITY = 72, 180, 82


def key(cps):
    return "_".join("%x" % c for c in cps if c != 0xFE0F)


def read_unicode(path):
    version, group, out = "", "", []
    for line in open(path, encoding="utf-8"):
        if line.startswith("# Version:"):
            version = line.split(":", 1)[1].strip()
        if line.startswith("# group:"):
            group = line.split(":", 1)[1].strip()
        if "; fully-qualified" not in line:
            continue
        head, tail = line.split(";", 1)
        cps = [int(x, 16) for x in head.split()]
        m = re.search(r"# \S+ (E[0-9.]+) (.*)$", tail.strip())
        out.append(dict(key=key(cps), cps=cps, glyph="".join(map(chr, cps)), group=group,
                        ver=m.group(1), name=m.group(2)))
    return version, out


def fluent_sources(root):
    res = {}
    for md in sorted(glob.glob(os.path.join(root, "assets", "*", "metadata.json"))):
        d = os.path.dirname(md)
        j = json.load(open(md, encoding="utf-8"))
        if os.path.isdir(os.path.join(d, "Flat")):
            pairs = [(j["unicode"], os.path.join(d, "Flat"))]
        else:
            pairs = [(u, os.path.join(d, t, "Flat")) for t, u in zip(TONES, j["unicodeSkintones"])]
        for u, folder in pairs:
            svgs = sorted(glob.glob(os.path.join(folder, "*.svg")))
            if svgs:
                res[key(int(x, 16) for x in u.split())] = svgs[0]
    return res


def noto_sources(folder):
    res = {}
    for p in sorted(glob.glob(os.path.join(folder, "emoji_u*.svg"))):
        res[key(int(x, 16) for x in os.path.basename(p)[7:-4].split("_"))] = p
    return res


def aliases(path):
    res = {}
    if os.path.exists(path):
        for line in open(path, encoding="utf-8"):
            line = line.split("#")[0].strip()
            if ";" in line:
                a, b = line.split(";")
                res[key(int(x, 16) for x in a.split("_"))] = b
    return res


def parse_cps(text):
    return [int(x, 16) for x in text.replace("_", " ").split()]


def glyph_of(cps):
    return "".join(map(chr, cps))


def load_custom(folder):
    """custom/custom.json içindeki KODE'ye özel emojileri okur."""
    manifest = os.path.join(folder, "custom.json")
    if not os.path.exists(manifest):
        return [], {}
    j = json.load(open(manifest, encoding="utf-8"))
    entries = []
    for e in j.get("emoji", []):
        cps = parse_cps(e["codepoints"])
        entries.append(dict(key=key(cps), cps=cps, glyph=glyph_of(cps), name=e.get("name", ""),
                            kind=e.get("kind", "noto"), svg=os.path.join(folder, e["svg"]),
                            large=bool(e.get("large", False)), group=e.get("group"),
                            after=e.get("after")))
    hexchars = set("0123456789abcdefABCDEF_ ")
    front = {g: [glyph_of(parse_cps(x)) if x and all(c in hexchars for c in x) else x for x in items]
             for g, items in j.get("front", {}).items()}
    return entries, front


def place_custom(items, entries, front_items):
    """Özel emojileri gruba yerleştirir; front listesindekileri ülke bayraklarının önüne alır."""
    items = list(items)
    for e in entries:
        if e["glyph"] in items:
            continue
        if e.get("after") and e["after"] in items:
            items.insert(items.index(e["after"]) + 1, e["glyph"])
        else:
            items.append(e["glyph"])
    if front_items:
        moved = [g for g in front_items if g in items]
        rest = [g for g in items if g not in moved]
        # Genel bayrak simgelerinden (🏁 🚩 … 🏴‍☠️) sonra, ülke bayraklarından önce.
        lead = 0
        while lead < len(rest) and not any(0x1F1E6 <= ord(c) <= 0x1F1FF for c in rest[lead]):
            lead += 1
        items = rest[:lead] + moved + rest[lead:]
    return items


def encode(im):
    buf = io.BytesIO()
    im.save(buf, "WEBP", quality=QUALITY, alpha_quality=90, method=5)
    return buf.getvalue()


def work(job):
    k, kind, path, large = job
    svg = open(path, encoding="utf-8", errors="replace").read()
    small = encode(restyle(svg, SIZE, kind))
    big = encode(restyle(svg, LARGE, kind)) if large else None
    return k, small, big


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--src", required=True, help="fetch_sources.sh ile indirilen klasör")
    ap.add_argument("--out", default=os.path.normpath(os.path.join(HERE, "..", "..", "KODE", "KODEEmoji")))
    ap.add_argument("--jobs", type=int, default=os.cpu_count())
    ap.add_argument("--custom", default=os.path.join(HERE, "custom"),
                    help="KODE'ye özel emoji klasörü (custom.json + SVG dosyaları)")
    a = ap.parse_args()

    version, uni = read_unicode(os.path.join(a.src, "emoji-test.txt"))
    fluent = fluent_sources(os.path.join(a.src, "fluent"))
    noto = noto_sources(os.path.join(a.src, "noto", "2D", "svg"))
    flags = noto_sources(os.path.join(a.src, "noto", "third_party", "region-flags", "waved-svg"))
    alias = aliases(os.path.join(a.src, "noto", "emoji_aliases.txt"))
    custom, front = load_custom(a.custom)

    common = set()
    for line in open(os.path.join(HERE, "common_emoji.txt"), encoding="utf-8"):
        if line.startswith("#"):
            continue
        for e in line.split():
            common.add(key(map(ord, e)))

    jobs, missing, counts = [], [], {"fluent": 0, "noto": 0, "flag": 0, "custom": 0}
    for u in uni:
        k = u["key"]
        if k in fluent:
            kind, p = "fluent", fluent[k]
        elif k in noto:
            kind, p = "noto", noto[k]
        elif k in flags:
            kind, p = "flag", flags[k]
        elif alias.get(k) in flags:
            kind, p = "flag", flags[alias[k]]
        elif alias.get(k) in noto:
            kind, p = "noto", noto[alias[k]]
        else:
            missing.append(u)
            continue
        counts[kind] += 1
        jobs.append((k, kind, p, k in common))

    custom_by_group = {}
    packed_keys = {j[0] for j in jobs}
    for e in custom:
        if e["key"] in packed_keys:
            raise SystemExit(f"özel emoji Unicode listesinde zaten var: {e['key']}")
        if not os.path.exists(e["svg"]):
            raise SystemExit(f"özel emoji SVG bulunamadı: {e['svg']}")
        counts["custom"] += 1
        jobs.append((e["key"], e["kind"], e["svg"], e["large"] or e["key"] in common))
        custom_by_group.setdefault(e["group"], []).append(e)

    with Pool(a.jobs) as pool:
        results = pool.map(work, jobs, chunksize=16)

    os.makedirs(a.out, exist_ok=True)
    blob, small, large = bytearray(), {}, {}
    for k, s, b in results:
        small[k] = [len(blob), len(s)]
        blob += s
        if b:
            large[k] = [len(blob), len(b)]
            blob += b
    with open(os.path.join(a.out, "emoji.pack"), "wb") as f:
        f.write(blob)

    groups = []
    for g, title in GROUPS.items():
        items = [u["glyph"] for u in uni
                 if u["group"] == g and u["key"] in small
                 and not any(0x1F3FB <= c <= 0x1F3FF for c in u["cps"])]
        items = place_custom(items, [e for e in custom_by_group.get(title, []) if e["key"] in small],
                             front.get(title))
        groups.append({"title": title, "emoji": items})

    index = {"format": 1, "unicode": version, "size": SIZE, "largeSize": LARGE,
             "pack": "emoji.pack", "emoji": small, "large": large, "groups": groups}
    with open(os.path.join(a.out, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)

    report = {"unicode": version, "target": len(uni), "packed": len(small), "large": len(large),
              "sources": counts, "missing": [f'{u["key"]} {u["name"]}' for u in missing],
              "unknownCommon": sorted(common - set(small)), "packBytes": len(blob),
              "custom": [f'{e["key"]} {e["name"]}' for e in custom]}
    with open(os.path.join(HERE, "pack_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
