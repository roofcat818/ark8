#!/usr/bin/env python3
"""KODE EMOJİ — "Köz Mürekkep" (A) yeniden biçimlendirme hattı.

Kaynaklar yalnızca açık lisanslı setlerdir (Fluent Emoji Flat, Noto Emoji 2D).
Apple emoji çizimleri kullanılmaz ve iz sürülmez.
"""
import colorsys, io, re
import numpy as np
import resvg_py
from PIL import Image, ImageDraw, ImageFilter

INK = "#0C0F1B"
PAPER = "#F4EDE4"

# ---------------------------------------------------------------- color utils
def _hx(h):
    h = h.lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))

def _tohex(t):
    return "#%02x%02x%02x" % tuple(max(0, min(255, int(round(v)))) for v in t)

def _hsl(col):
    r, g, b = _hx(col)
    h, l, s = colorsys.rgb_to_hls(r / 255, g / 255, b / 255)
    return h * 360, s, l

def _mk(H, S, L):
    return _tohex([x * 255 for x in colorsys.hls_to_rgb((H % 360) / 360, max(0, min(1, L)), max(0, min(1, S)))])

def _is_skin(H, S, L):
    # Fluent ten tonları: #e4b29a, #c68d7b, #a56953, #8b5c56, #6d4534 ... (H 8-32, orta doygunluk)
    return 8 <= H <= 32 and 0.18 <= S <= 0.62 and 0.22 <= L <= 0.9

NAMED = {"white": "#ffffff", "black": "#000000"}

def map_A(col):
    """Yön A — Köz Mürekkep: sıcak kayısı/köz tonları."""
    c = NAMED.get(col.lower(), col.lower())
    if c == "none" or not c.startswith("#") or len(c) not in (4, 7):
        return col
    if c == "#ffffff":
        return PAPER
    if c == "#000000":
        return "#14121F"
    H, S, L = _hsl(c)
    if L < 0.17:
        return "#171426"
    if S < 0.13:
        return _mk(28, 0.22, L * 0.96) if L > 0.5 else _mk(250, 0.18, L)
    if _is_skin(H, S, L):
        return _mk(H + 3, S * 0.9, min(0.9, L * 1.02))
    if 32 < H < 70:
        return _mk(25 + (H - 32) * 0.25, min(1, S * 0.95), min(0.80, L + 0.07))
    if H <= 32 or H >= 335:
        hh = H if H <= 32 else H - 360
        return _mk(6 + hh * 0.25, min(1, S * 0.88), min(0.78, L + 0.05))
    if 70 <= H < 165:
        return _mk(150 + (H - 70) * 0.2, S * 0.75, L)
    if 165 <= H < 255:
        return _mk(202 + (H - 165) * 0.3, S * 0.8, min(0.74, L * 1.03))
    return _mk(345 + (H - 255) * 0.15, min(0.85, S * 0.85), L + 0.03)  # pembe/eflatun -> mercan-gül


NAMED.update({"gray": "#808080", "grey": "#808080", "yellow": "#ffff00", "red": "#ff0000",
              "blue": "#0000ff", "green": "#008000", "orange": "#ffa500", "silver": "#c0c0c0"})

def map_flag(col):
    """Bayraklar: aynı Köz eşlemesi, ülke renkleri tanınsın diye yarı güçte."""
    c = NAMED.get(col.lower(), col.lower())
    m = map_A(c)
    if m == c or not m.startswith("#"):
        return m
    a, b = _hx(c), _hx(m)
    return _tohex([x * 0.5 + y * 0.5 for x, y in zip(a, b)])

def _wrap(fn):
    def f(col):
        m = re.fullmatch(r"rgba?\(\s*(\d+)\s*,\s*(\d+)\s*,\s*(\d+)\s*(?:,\s*([\d.]+))?\s*\)", col)
        if m:
            r, g, b = _hx(fn(_tohex([int(m.group(i)) for i in (1, 2, 3)])))
            return f"rgba({r},{g},{b},{m.group(4)})" if m.group(4) else f"rgb({r},{g},{b})"
        return fn(col)
    return f

def recolor(svg, fn):
    fn = _wrap(fn)
    svg = re.sub(r'(fill|stroke|stop-color)="([^"]+)"', lambda m: f'{m.group(1)}="{fn(m.group(2))}"', svg)
    svg = re.sub(r'(fill|stroke|stop-color):\s*([^;"]+)', lambda m: f'{m.group(1)}:{fn(m.group(2).strip())}', svg)
    return svg

def _inner(svg):
    m = re.search(r"<svg[^>]*>", svg)
    body = svg[m.end():svg.rindex("</svg>")]
    body = re.sub(r"<i:aipgf.*?</i:aipgf>", "", body, flags=re.S)
    body = re.sub(r'\s+i:\w+="[^"]*"', "", body)
    vb = [float(v) for v in re.split(r"[\s,]+", re.search(r'viewBox="([^"]+)"', m.group(0)).group(1).strip())]
    return body, vb

def outline(svg, color=INK, radius=1.55, pad=4, scale=1.03, fit=1.0):
    body, (vx, vy, vw, vh) = _inner(svg)
    k = 32.0 / max(vw, vh) * fit
    if k != 1.0 or vx or vy:
        tx = (32 - vw * k) / 2 - vx * k
        ty = (32 - vh * k) / 2 - vy * k
        body = f'<g transform="translate({tx:.4f} {ty:.4f}) scale({k:.6f})">{body}</g>'
    off = 16 * (1 - scale)
    g = f'<g transform="translate({off:.3f} {off:.3f}) scale({scale})">{body}</g>'
    return (f'<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" '
            f'viewBox="{-pad} {-pad} {32 + 2 * pad} {32 + 2 * pad}"><defs>'
            f'<filter id="kode-outline" x="-20%" y="-20%" width="140%" height="140%" color-interpolation-filters="sRGB">'
            f'<feMorphology in="SourceAlpha" operator="dilate" radius="{radius}" result="d"/>'
            f'<feFlood flood-color="{color}"/><feComposite in2="d" operator="in"/></filter></defs>'
            f'<g filter="url(#kode-outline)">{g}</g>{g}</svg>')

def render(svg, size):
    return Image.open(io.BytesIO(bytes(resvg_py.svg_to_bytes(svg_string=svg, width=size, height=size)))).convert("RGBA")

# ---------------------------------------------------------------- raster steps
def _mask(im, thr=110):
    return np.asarray(im)[:, :, 3] > thr

def _dilate(m, r):
    k = max(1, int(round(r))) * 2 + 1
    return np.asarray(Image.fromarray((m * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(k))) > 127

def shade(im, strength):
    """Sağ alta doğru tutarlı, hafif gölge (yalnızca emoji piksellerinde)."""
    W, H = im.size
    arr = np.asarray(im).astype(np.float32).copy()
    Y, X = np.mgrid[0:H, 0:W]
    t = np.clip(((X + Y) / (W + H) - 0.42) / 0.58, 0, 1)
    f = 1 - strength * t
    arr[:, :, :3] *= f[:, :, None]
    return Image.fromarray(arr.astype(np.uint8))

def _corner(im):
    m = _mask(im)
    ys, xs = np.nonzero(m)
    j = np.argmax(xs.astype(float) - ys)
    return float(xs[j]), float(ys[j]), float(max(xs.max() - xs.min(), ys.max() - ys.min())), m

def glint(im, size_frac=0.15, col=(255, 236, 214, 255), edge=(12, 15, 27, 255), edge_frac=0.018):
    """A: sağ üstte 4 uçlu köz parıltısı."""
    W, H = im.size
    cx, cy, D, m = _corner(im)
    s = size_frac * D
    px, py = cx - s * 0.35, cy + s * 0.35
    px = min(max(px, s * 1.1), W - s * 1.1)
    py = min(max(py, s * 1.1), H - s * 1.1)
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    d = ImageDraw.Draw(lay)
    pts = []
    for i in range(8):
        a = -np.pi / 2 + i * np.pi / 4
        rr = s if i % 2 == 0 else s * 0.27
        pts.append((px + rr * np.cos(a), py + rr * np.sin(a)))
    d.polygon(pts, fill=col)
    fm = np.asarray(lay)[:, :, 3] > 100
    el = np.zeros((H, W, 4), np.uint8)
    el[_dilate(fm, edge_frac * W) & ~fm] = edge
    return Image.alpha_composite(Image.alpha_composite(im, Image.fromarray(el)), lay)


def restyle(svg, size=72, kind="fluent"):
    if kind == "flag":
        doc = outline(recolor(svg, map_flag), fit=0.9)
    elif kind == "noto":
        doc = outline(recolor(svg, map_A), fit=0.96)
    else:
        # Fluent: onaylı örnekle birebir aynı geometri.
        doc = _fluent(recolor(svg, map_A))
    im = shade(render(doc, size), 0.16)
    if not _mask(im).any():
        raise ValueError("boş çizim")
    return glint(im)

def _fluent(svg):
    body, _ = _inner(svg)
    return outline(f'<svg viewBox="0 0 32 32">{body}</svg>')
