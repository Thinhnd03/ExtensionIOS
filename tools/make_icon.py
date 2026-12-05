"""Draws the app icon (Extension's logo: a 2 x 2 grid of white tiles, the top-right one turned a little, on green) at 1024 x 1024,
full bleed and opaque as iOS wants it (the system rounds the corners). Pure Python, no packages:
    python tools/make_icon.py
writes Extension/Assets.xcassets/AppIcon.appiconset/AppIcon.png."""
import math
import os
import struct
import zlib

N = 1024
S = N / 64  # the logo is drawn on a 64 x 64 grid (public/extension/logo.svg of the website)
TOP = (0x1F, 0xA8, 0x1F)  # a lighter green at the top, the logo's green (#008000) lower down
BOTTOM = (0x00, 0x75, 0x00)

# The logo on its 64 grid: a 2 x 2 grid of square tiles of 14 with gaps of 7 (x 13..48, y 14..49); the top-right
# tile is the add-on: the same tile in the same cell, only turned a little.
LOGO_TILES = [(13, 14, 14, 14), (13, 35, 14, 14), (34, 35, 14, 14)]
TURNED = (41, 21, 7, math.radians(15))  # center x, center y (the top-right cell's center), half side, angle

# Balanced for the icon: the 2 x 2 grid itself is centered on the canvas (the turned tile stays in its cell, so the
# grid never shifts), and scaled so the grid is 5/8 of the icon, Apple's grid for the main shape.
GRID = (13, 14, 48, 49)  # left, top, right, bottom
SCALE = 64 * 5 / 8 / (GRID[2] - GRID[0])
CX, CY = (GRID[0] + GRID[2]) / 2, (GRID[1] + GRID[3]) / 2


def place(x, y):
    """A point of the logo grid -> the same point on the icon grid (centered, scaled)."""
    return 32 + (x - CX) * SCALE, 32 + (y - CY) * SCALE


TILES = [(*place(x, y), w * SCALE, h * SCALE) for x, y, w, h in LOGO_TILES]
_tx, _ty = place(TURNED[0], TURNED[1])
TURN = (_tx * S, _ty * S, TURNED[2] * SCALE * S, math.cos(TURNED[3]), math.sin(TURNED[3]))


def in_turned(x, y):
    cx, cy, h, c, s = TURN
    dx, dy = x - cx, y - cy
    return abs(dx * c + dy * s) <= h and abs(-dx * s + dy * c) <= h


def overlap(a0, a1, b0, b1):
    return max(0.0, min(a1, b1) - max(a0, b0))


def coverage(px, py):
    """How much of pixel (px, py) is white (0..1)."""
    c = 0.0
    for x, y, w, h in TILES:
        c += overlap(px, px + 1, x * S, (x + w) * S) * overlap(py, py + 1, y * S, (y + h) * S)
    cx, cy, h = TURN[0], TURN[1], TURN[2] * 1.42
    if abs(px + 0.5 - cx) < h + 1 and abs(py + 0.5 - cy) < h + 1:
        hits = 0
        for i in range(4):
            for j in range(4):
                if in_turned(px + (i + 0.5) / 4, py + (j + 0.5) / 4):
                    hits += 1
        c += hits / 16
    return min(1.0, c)


def main():
    rows = []
    for py in range(N):
        t = py / (N - 1)
        bg = [round(TOP[k] + (BOTTOM[k] - TOP[k]) * t) for k in range(3)]
        row = bytearray([0])  # filter: none
        for px in range(N):
            a = coverage(px, py)
            row += bytes(round(bg[k] + (255 - bg[k]) * a) for k in range(3))
        rows.append(bytes(row))
    raw = zlib.compress(b"".join(rows), 9)

    def chunk(kind, data):
        return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)

    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", N, N, 8, 2, 0, 0, 0))
    png += chunk(b"IDAT", raw) + chunk(b"IEND", b"")
    here = os.path.dirname(os.path.abspath(__file__))
    out = os.path.join(here, "..", "Extension", "Assets.xcassets", "AppIcon.appiconset", "AppIcon.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    with open(out, "wb") as f:
        f.write(png)
    print("wrote", os.path.normpath(out), len(png), "bytes")


if __name__ == "__main__":
    main()
