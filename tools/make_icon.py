"""Draws the app icon (Extension's logo: three white tiles and a fourth lifted and turned, on green) at 1024 x 1024,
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

# axis-aligned white tiles: x, y, w, h on the 64 grid (slightly larger and centered for the icon)
TILES = [(13, 14, 14, 14), (13, 35, 14, 14), (34, 35, 14, 14)]
# the turned tile: a square of side 14 rotated 45 degrees around (43, 18) = a diamond
DIAMOND = (43 * S, 18 * S, 14 / math.sqrt(2) * S)


def overlap(a0, a1, b0, b1):
    return max(0.0, min(a1, b1) - max(a0, b0))


def coverage(px, py):
    """How much of pixel (px, py) is white (0..1)."""
    c = 0.0
    for x, y, w, h in TILES:
        c += overlap(px, px + 1, x * S, (x + w) * S) * overlap(py, py + 1, y * S, (y + h) * S)
    cx, cy, r = DIAMOND
    if abs(px + 0.5 - cx) + abs(py + 0.5 - cy) < r + 1.5:
        hits = 0
        for i in range(4):
            for j in range(4):
                if abs(px + (i + 0.5) / 4 - cx) + abs(py + (j + 0.5) / 4 - cy) <= r:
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
