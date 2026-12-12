#!/usr/bin/env python3
"""Draws the project picture for CurseForge: a shield in the addon's teal with a gold coin,
on a dark tile. 512 x 512, written as PNG.    python3 .github/curseforge/make_logo.py logo.png"""
import math
import struct
import sys
import zlib

N = 512
TEAL, DEEP, GOLD, DARK = (0.05, 0.82, 0.62), (0.03, 0.36, 0.30), (1.0, 0.82, 0.0), (0.07, 0.08, 0.10)


def mix(a, b, t):
    t = max(0.0, min(1.0, t))
    return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))


def cover(d, px=1.0 / N):          # how much of a pixel lies inside, from the distance to the edge
    return max(0.0, min(1.0, 0.5 - d / px))


def tile(x, y, r=0.17):            # distance to the rounded square that fills the picture
    dx, dy = abs(x) - (0.5 - r), abs(y) - (0.5 - r)
    return math.hypot(max(dx, 0), max(dy, 0)) + min(max(dx, dy), 0) - r


def shield(x, y):                  # a heater shield: straight top and shoulders, two arcs to a point
    w, top, y0, tip = 0.27, -0.33, -0.05, 0.36
    r = (w * w + (tip - y0) ** 2) / (2 * w)
    if y > y0:
        d = max(math.hypot(x - (w - r), y - y0), math.hypot(x + (w - r), y - y0)) - r
    else:
        d = abs(x) - w
    return max(d, top - y)


def pixel(i, j):
    x, y = (i + 0.5) / N - 0.5, (j + 0.5) / N - 0.5
    alpha = cover(tile(x, y))
    c = mix((0.11, 0.12, 0.15), DARK, (y + 0.5) * 1.2)
    sx, sy = x + 0.035, y + 0.01                              # the shield sits a little left of the middle
    d = shield(sx, sy)
    c = mix(c, (0, 0, 0), cover(d - 0.02) * 0.55)             # its shadow
    c = mix(c, TEAL, cover(d))                                # the rim
    face = mix(mix(DEEP, TEAL, 0.38), DEEP, (sy + 0.33) / 0.7)
    if sx < 0:
        face = mix(face, TEAL, 0.16)                          # the lit half
    c = mix(c, face, cover(d + 0.05))
    c = mix(c, TEAL, cover(abs(sx) - 0.012) * cover(d + 0.05) * 0.9)          # the ridge down the middle
    cx, cy = x - 0.215, y - 0.235                             # the coin
    dc = math.hypot(cx, cy) - 0.135
    c = mix(c, DARK, cover(dc - 0.022))
    c = mix(c, GOLD, cover(dc))
    c = mix(c, (0.80, 0.58, 0.0), cover(abs(dc + 0.035) - 0.009))
    c = mix(c, (1.0, 0.93, 0.55), cover(math.hypot(cx + 0.045, cy + 0.05) - 0.022))
    return c, alpha


def main(path):
    rows = bytearray()
    for j in range(N):
        rows.append(0)
        for i in range(N):
            c, a = pixel(i, j)
            rows += bytes(int(round(255 * max(0.0, min(1.0, v)))) for v in (*c, a))

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    with open(path, "wb") as f:
        f.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 6, 0, 0, 0))
                + chunk(b"IDAT", zlib.compress(bytes(rows), 9)) + chunk(b"IEND", b""))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "logo.png")
