#!/usr/bin/env python3
"""Render KODE's default Gizli Mühür (Stealth) AppIcon.

Apple AppIcon assets must be opaque RGB PNGs. iOS applies the squircle mask,
so this draws a full-bleed 1024x1024 mark and writes AppIcon.appiconset/AppIcon.png.
"""
from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = 1024
SCALE = 4
MARGIN = 0.14
BG = (6, 6, 8)  # #060608
CRIMSON = (200, 30, 50)  # #C81E32
DOT = (224, 30, 55)  # #E01E37
OUT = Path(__file__).resolve().parent / "KODE/Assets.xcassets/AppIcon.appiconset/AppIcon.png"


def octagon(cx: float, cy: float, radius: float) -> list[tuple[float, float]]:
    """Regular octagon with flat top/bottom/left/right sides."""
    points: list[tuple[float, float]] = []
    for i in range(8):
        angle = math.radians(22.5 + i * 45.0)
        points.append((cx + radius * math.cos(angle), cy - radius * math.sin(angle)))
    return points


def lerp(a: tuple[float, float], b: tuple[float, float], t: float) -> tuple[float, float]:
    return (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)


def _norm(dx: float, dy: float) -> tuple[float, float]:
    length = math.hypot(dx, dy) or 1.0
    return dx / length, dy / length


def miter_stroke(points: list[tuple[float, float]], width: float) -> list[tuple[float, float]]:
    """Closed-looking butt-capped stroke polygon with sharp miter joins."""
    half = width / 2.0
    left: list[tuple[float, float]] = []
    right: list[tuple[float, float]] = []
    last = len(points) - 1
    for i, point in enumerate(points):
        if i == 0:
            dx, dy = _norm(points[1][0] - point[0], points[1][1] - point[1])
            nx, ny = -dy, dx
            left.append((point[0] + nx * half, point[1] + ny * half))
            right.append((point[0] - nx * half, point[1] - ny * half))
            continue
        if i == last:
            dx, dy = _norm(point[0] - points[i - 1][0], point[1] - points[i - 1][1])
            nx, ny = -dy, dx
            left.append((point[0] + nx * half, point[1] + ny * half))
            right.append((point[0] - nx * half, point[1] - ny * half))
            continue
        d1 = _norm(point[0] - points[i - 1][0], point[1] - points[i - 1][1])
        d2 = _norm(points[i + 1][0] - point[0], points[i + 1][1] - point[1])
        n1 = (-d1[1], d1[0])
        n2 = (-d2[1], d2[0])
        mx, my = _norm(n1[0] + n2[0], n1[1] + n2[1])
        denom = mx * n1[0] + my * n1[1]
        miter = half / denom if abs(denom) > 1e-6 else half
        left.append((point[0] + mx * miter, point[1] + my * miter))
        right.append((point[0] - mx * miter, point[1] - my * miter))
    return left + list(reversed(right))


def render() -> Image.Image:
    canvas = SIZE * SCALE
    image = Image.new("RGB", (canvas, canvas), BG)
    draw = ImageDraw.Draw(image)
    cx = cy = canvas / 2.0

    # 14% margin is measured to the outer octagon's bounding box.
    half_box = canvas * (0.5 - MARGIN)
    outer_radius = half_box / math.cos(math.radians(22.5))
    outer_stroke = 44 * SCALE
    inner_hole = outer_radius - outer_stroke / math.cos(math.radians(22.5))

    draw.polygon(octagon(cx, cy, outer_radius), fill=CRIMSON)
    draw.polygon(octagon(cx, cy, inner_hole), fill=BG)

    inner_radius = inner_hole * 0.78
    inner_stroke = 30 * SCALE
    verts = octagon(cx, cy, inner_radius)
    # verts: 0 right-upper, 1 top-right, 2 top-left, 3 left-upper,
    #        4 left-lower, 5 bottom-left, 6 bottom-right, 7 right-lower
    gap = 0.18
    top_left = lerp(verts[2], verts[1], gap)
    top_right = lerp(verts[1], verts[2], gap)
    bottom_left = lerp(verts[5], verts[6], gap)
    bottom_right = lerp(verts[6], verts[5], gap)

    left_bracket = [top_left, verts[2], verts[3], verts[4], verts[5], bottom_left]
    right_bracket = [top_right, verts[1], verts[0], verts[7], verts[6], bottom_right]
    draw.polygon(miter_stroke(left_bracket, inner_stroke), fill=CRIMSON)
    draw.polygon(miter_stroke(right_bracket, inner_stroke), fill=CRIMSON)

    dot_r = 54 * SCALE
    draw.ellipse((cx - dot_r, cy - dot_r, cx + dot_r, cy + dot_r), fill=DOT)

    return image.resize((SIZE, SIZE), Image.Resampling.LANCZOS).convert("RGB")


def validate(path: Path) -> None:
    with Image.open(path) as image:
        if image.size != (SIZE, SIZE):
            raise SystemExit(f"AppIcon must be {SIZE}x{SIZE}, got {image.size}")
        if image.mode != "RGB":
            raise SystemExit(f"AppIcon must be opaque RGB, got {image.mode}")
        pixels = image.load()
        if pixels[0, 0] != BG or pixels[SIZE - 1, SIZE - 1] != BG:
            raise SystemExit("AppIcon corners must stay full-bleed OLED black")
        if pixels[SIZE // 2, SIZE // 2] != DOT:
            raise SystemExit("AppIcon center must be the solid crimson vault dot")


def main() -> None:
    OUT.parent.mkdir(parents=True, exist_ok=True)
    render().save(OUT, format="PNG", optimize=True)
    validate(OUT)
    print(f"Wrote opaque {SIZE}x{SIZE} RGB {OUT}")


if __name__ == "__main__":
    main()
