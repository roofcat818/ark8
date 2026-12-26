#!/usr/bin/env python3
"""Render the KODE Gizli Mühür icon for the Windows desktop build."""
from __future__ import annotations

import importlib.util
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
IOS_SCRIPT = ROOT.parent / "ios" / "generate_app_icon.py"
OUT_PNG = ROOT / "icons" / "icon.png"
OUT_ICO = ROOT / "icons" / "icon.ico"


def load_renderer():
    spec = importlib.util.spec_from_file_location("kode_icon", IOS_SCRIPT)
    if spec is None or spec.loader is None:
        raise SystemExit("missing iOS icon script")
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


def main() -> None:
    module = load_renderer()
    image = module.render()
    OUT_PNG.parent.mkdir(parents=True, exist_ok=True)
    image.save(OUT_PNG, format="PNG", optimize=True)
    image.save(OUT_ICO, format="ICO", sizes=[(16, 16), (32, 32), (48, 48), (64, 64), (128, 128), (256, 256)])
    print(f"Wrote {OUT_PNG} and {OUT_ICO}")


if __name__ == "__main__":
    main()
