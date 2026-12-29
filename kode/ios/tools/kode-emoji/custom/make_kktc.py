#!/usr/bin/env python3
"""KKTC bayrağını resmi ölçüleriyle çizer ve Noto dalgalı bayrak şablonuna oturtur.

Ölçüler (G = bayrak genişliği, L = 1.5 G), KKTC Millî Eğitim ve Kültür Bakanlığı
ölçü sayfası / Wikipedia "Dimensions" tablosu:
  A = 1/2 G   dış hilal çemberinin merkezinin göndere uzaklığı
  B = 1/2 G   dış hilal çemberinin çapı
  C = 1/16 G  iç ve dış hilal merkezleri arası
  D = 2/5 G   iç hilal çemberinin çapı
  E = 1/3 G   yıldız çemberi ile iç hilal çemberi arası (iç çemberin sol kenarından yıldızın sol ucuna)
  F = 1/4 G   yıldız çemberinin çapı
  N = 1/10 G  kırmızı şerit genişliği
  O = 1/10 G  şeridin kenara uzaklığı (beyaz şerit)
Hilal sağa açılır, yıldız hilalin sağındadır ve bir ucu hilale (sola) bakar.
Renkler: kırmızı #E30A17, beyaz #FFFFFF (Türkiye bayrağıyla aynı kırmızı).
Çizim sıfırdan, geometrik tanımlardan üretilir; hazır bir SVG kopyalanmaz.
"""
import math, sys
import numpy as np

G = 600.0
L = 1.5 * G
RED, WHITE = "#E30A17", "#FFFFFF"

# Noto region-flags waved-svg şablonu (1000x1000 görünüm).
X0, X1 = 8.0, 992.0
H = 672.0
TOP = [[(8, 195.25), (178.83, 110.03), (349.03, 140.83), (521.26, 167.28)],
       [(521.26, 167.28), (676.47, 191.12), (833.42, 211.85), (992, 132.75)]]
OUTLINE = ("M8,195.25 C178.83,110.03 349.03,140.83 521.26,167.28 C676.47,191.12 833.42,211.85 992,132.75 "
           "L992,804.75 C821.17,889.97 650.97,859.17 478.74,832.72 C323.53,808.88 166.58,788.15 8,867.25 L8,195.25")
BORDER = (OUTLINE + " M39.25,214.64 L39.25,819.14 C345.81,690.88 650.43,915.18 960.75,785.36 "
          "L960.75,180.86 C654.19,309.12 349.57,84.82 39.25,214.64")


def _bez(p, t):
    p = np.asarray(p, float)
    t = np.asarray(t)[:, None]
    return (1 - t) ** 3 * p[0] + 3 * (1 - t) ** 2 * t * p[1] + 3 * (1 - t) * t ** 2 * p[2] + t ** 3 * p[3]


_ts = np.linspace(0, 1, 4001)
_top = np.vstack([_bez(TOP[0], _ts), _bez(TOP[1], _ts)])
_order = np.argsort(_top[:, 0])
_top = _top[_order]


def top_y(x):
    return np.interp(x, _top[:, 0], _top[:, 1])


def wave(pts):
    """Düz bayrak koordinatını (0..L, 0..G) dalgalı şablona taşır."""
    out = []
    for x, y in pts:
        X = X0 + (X1 - X0) * x / L
        Y = float(top_y(X)) + H * y / G
        out.append((X, Y))
    return out


def path(pts, close=True):
    d = "M" + " L".join("%.2f,%.2f" % p for p in pts)
    return d + (" Z" if close else "")


def shifted_top(v):
    """Üst kenar eğrisini v (0..1) oranında aşağı kaydırır: yatay şerit sınırı."""
    dy = v * H
    def c(p):
        return "%.2f,%.2f" % (p[0], p[1] + dy)
    (a, b, cc, d), (_, e, f, g) = TOP
    return "M%s C%s %s %s C%s %s %s" % (c(a), c(b), c(cc), c(d), c(e), c(f), c(g))


def stripe(v0, v1):
    top = shifted_top(v0)
    bot = shifted_top(v1)
    # alt sınırı sağdan sola geri çiz
    nums = bot.replace("M", "").replace("C", "").split()
    pts = [tuple(map(float, n.split(","))) for n in nums]
    p0, p1, p2, p3, p4, p5, p6 = pts
    back = "L%.2f,%.2f C%.2f,%.2f %.2f,%.2f %.2f,%.2f C%.2f,%.2f %.2f,%.2f %.2f,%.2f Z" % (
        p6 + p5 + p4 + p3 + p2 + p1 + p0)
    return top + " " + back


def arc(cx, cy, r, a0, a1, n):
    return [(cx + r * math.cos(a0 + (a1 - a0) * i / n), cy + r * math.sin(a0 + (a1 - a0) * i / n)) for i in range(n + 1)]


def crescent():
    ox, oy, ro = G / 2, G / 2, G / 4            # A, B
    ix, iy, ri = ox + G / 16, G / 2, G / 5      # C, D
    # kesişim noktaları
    d = ix - ox
    a = (d * d + ro * ro - ri * ri) / (2 * d)
    h = math.sqrt(ro * ro - a * a)
    px, py = ox + a, h
    # dış yay: üst kesişimden sol taraftan dolaşıp alt kesişime
    ao_top = math.atan2(-py, px - ox)
    ao_bot = math.atan2(py, px - ox)
    outer = arc(ox, oy, ro, ao_top, ao_bot - 2 * math.pi, 240)
    # iç yay: alt kesişimden sol taraftan dolaşıp üst kesişime (hilalin iç kenarı)
    ai_bot = math.atan2(py, px - ix)
    ai_top = math.atan2(-py, px - ix)
    inner = arc(ix, iy, ri, ai_bot, ai_top - 2 * math.pi, 240)  # sol taraftan, hilalin iç kenarı
    return outer + inner


def star():
    r = G / 8                                   # F / 2
    left = G / 2 - G / 4 + G / 5 + G / 3        # iç çemberin sol kenarı + E
    cx, cy = left + r, G / 2
    pts = []
    for i in range(10):
        ang = math.pi + i * math.pi / 5          # bir uç sola (hilale) bakar
        rr = r if i % 2 == 0 else r * math.sin(math.pi / 10) / math.sin(3 * math.pi / 10)
        pts.append((cx + rr * math.cos(ang), cy + rr * math.sin(ang)))
    return pts


def build():
    parts = ['<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 1000 1000">', "  <defs/>",
             '  <path fill="%s" d="%s"/>' % (WHITE, OUTLINE),
             '  <path fill="%s" d="%s"/>' % (RED, stripe(0.1, 0.2)),
             '  <path fill="%s" d="%s"/>' % (RED, stripe(0.8, 0.9)),
             '  <path fill="%s" fill-rule="evenodd" d="%s"/>' % (RED, path(wave(crescent()))),
             '  <path fill="%s" d="%s"/>' % (RED, path(wave(star()))),
             '  <path fill="#1A1A1A" opacity="0.2" d="%s"/>' % BORDER,
             "</svg>", ""]
    return "\n".join(parts)


if __name__ == "__main__":
    open(sys.argv[1], "w", encoding="utf-8").write(build())
