#!/usr/bin/env python3
"""KODE EMOJİ paketini üretir.

Çıktı (kode/ios/KODE/KODEEmoji/):
  emoji.pack   — art arda eklenmiş WebP görselleri
  index.json   — kod noktası dizisi -> [başlangıç, uzunluk], büyük sürümler ve seçici grupları

Kullanım:
  python build_pack.py --src <kaynak klasörü>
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
    a = ap.parse_args()

    version, uni = read_unicode(os.path.join(a.src, "emoji-test.txt"))
    fluent = fluent_sources(os.path.join(a.src, "fluent"))
    noto = noto_sources(os.path.join(a.src, "noto", "2D", "svg"))
    flags = noto_sources(os.path.join(a.src, "noto", "third_party", "region-flags", "waved-svg"))
    alias = aliases(os.path.join(a.src, "noto", "emoji_aliases.txt"))

    common = set()
    for line in open(os.path.join(HERE, "common_emoji.txt"), encoding="utf-8"):
        if line.startswith("#"):
            continue
        for e in line.split():
            common.add(key(map(ord, e)))

    jobs, missing, counts = [], [], {"fluent": 0, "noto": 0, "flag": 0}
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
        groups.append({"title": title, "emoji": items})

    index = {"format": 1, "unicode": version, "size": SIZE, "largeSize": LARGE,
             "pack": "emoji.pack", "emoji": small, "large": large, "groups": groups}
    with open(os.path.join(a.out, "index.json"), "w", encoding="utf-8") as f:
        json.dump(index, f, ensure_ascii=False, separators=(",", ":"), sort_keys=True)

    report = {"unicode": version, "target": len(uni), "packed": len(small), "large": len(large),
              "sources": counts, "missing": [f'{u["key"]} {u["name"]}' for u in missing],
              "unknownCommon": sorted(common - set(small)), "packBytes": len(blob)}
    with open(os.path.join(HERE, "pack_report.json"), "w", encoding="utf-8") as f:
        json.dump(report, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
