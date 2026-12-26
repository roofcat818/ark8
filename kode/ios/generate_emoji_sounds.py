#!/usr/bin/env python3
"""Synthesize short uncompressed WAV effects for MSN-style emoji animations."""
from __future__ import annotations

import math
import struct
import wave
from pathlib import Path

RATE = 22050
OUT = Path(__file__).resolve().parent / "KODE"


def write_wav(name: str, samples: list[float]) -> None:
    path = OUT / f"{name}.wav"
    with wave.open(str(path), "w") as handle:
        handle.setnchannels(1)
        handle.setsampwidth(2)
        handle.setframerate(RATE)
        frames = b"".join(struct.pack("<h", max(-32767, min(32767, int(sample * 32767)))) for sample in samples)
        handle.writeframes(frames)
    print(f"Wrote {path}")


def env(i: int, n: int, attack: float = 0.02, release: float = 0.2) -> float:
    t = i / max(n - 1, 1)
    a = min(1.0, t / attack) if attack > 0 else 1.0
    r = min(1.0, (1.0 - t) / release) if release > 0 else 1.0
    return a * r


def tone(freq: float, duration: float, volume: float = 0.35, noise: float = 0.0) -> list[float]:
    n = int(RATE * duration)
    out: list[float] = []
    seed = 17
    for i in range(n):
        seed = (1103515245 * seed + 12345) & 0x7FFFFFFF
        hiss = ((seed / 0x7FFFFFFF) * 2 - 1) * noise
        sample = math.sin(2 * math.pi * freq * i / RATE) * volume + hiss
        out.append(sample * env(i, n))
    return out


def splash() -> list[float]:
    n = int(RATE * 0.45)
    out: list[float] = []
    seed = 91
    for i in range(n):
        seed = (1103515245 * seed + 12345) & 0x7FFFFFFF
        noise = ((seed / 0x7FFFFFFF) * 2 - 1)
        freq = 420 + 900 * (i / n)
        sample = noise * 0.28 + math.sin(2 * math.pi * freq * i / RATE) * 0.12
        out.append(sample * env(i, n, 0.01, 0.45))
    return out


def kiss() -> list[float]:
    return tone(880, 0.08, 0.22) + tone(1320, 0.12, 0.28) + tone(990, 0.16, 0.18)


def shatter() -> list[float]:
    n = int(RATE * 0.55)
    out: list[float] = []
    seed = 3
    for i in range(n):
        seed = (1664525 * seed + 1013904223) & 0xFFFFFFFF
        noise = ((seed / 0xFFFFFFFF) * 2 - 1)
        click = 0.55 if i % 180 < 8 else 0.0
        out.append((noise * 0.35 + click) * env(i, n, 0.005, 0.5))
    return out


def winter() -> list[float]:
    return tone(1568, 0.18, 0.22) + tone(2093, 0.22, 0.2) + tone(1318, 0.28, 0.16)


def christmas() -> list[float]:
    return tone(523, 0.16, 0.24) + tone(659, 0.16, 0.24) + tone(784, 0.28, 0.26)


def rain() -> list[float]:
    n = int(RATE * 0.7)
    out: list[float] = []
    seed = 44
    for i in range(n):
        seed = (1103515245 * seed + 12345) & 0x7FFFFFFF
        drop = 0.4 if seed % 900 < 12 else 0.0
        hiss = ((seed / 0x7FFFFFFF) * 2 - 1) * 0.08
        out.append((drop + hiss) * env(i, n, 0.04, 0.2))
    return out


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    write_wav("fx-splash", splash())
    write_wav("fx-kiss", kiss())
    write_wav("fx-shatter", shatter())
    write_wav("fx-winter", winter())
    write_wav("fx-christmas", christmas())
    write_wav("fx-rain", rain())


if __name__ == "__main__":
    main()
