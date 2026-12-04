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

# The logo on its 64 grid: three square tiles of 14 with gaps of 7, and a fourth turned 45 degrees (a diamond)
# lifted above the right column.
LOGO_TILES = [(13, 14, 14, 14), (13, 35, 14, 14), (34, 35, 14, 14)]
LOGO_DIAMOND = (43, 18, 14 / math.sqrt(2))  # center x, center y, half diagonal

# Balanced for the icon: the whole drawing is centered on the canvas (the logo's own drawing sits up and to the right),
# and scaled so its larger side is 5/8 of the icon, Apple's grid for the main shape: equal room on every side.
_left = min([x for x, _, _, _ in LOGO_TILES] + [LOGO_DIAMOND[0] - LOGO_DIAMOND[2]])
_right = max([x + w for x, _, w, _ in LOGO_TILES] + [LOGO_DIAMOND[0] + LOGO_DIAMOND[2]])
_top = min([y for _, y, _, _ in LOGO_TILES] + [LOGO_DIAMOND[1] - LOGO_DIAMOND[2]])
_bottom = max([y + h for _, y, _, h in LOGO_TILES] + [LOGO_DIAMOND[1] + LOGO_DIAMOND[2]])
SCALE = 64 * 5 / 8 / max(_right - _left, _bottom - _top)
CX, CY = (_left + _right) / 2, (_top + _bottom) / 2


def place(x, y):
    """A point of the logo grid -> the same point on the icon grid (centered, scaled)."""
    return 32 + (x - CX) * SCALE, 32 + (y - CY) * SCALE


TILES = [(*place(x, y), w * SCALE, h * SCALE) for x, y, w, h in LOGO_TILES]
DIAMOND = (*(v * S for v in place(LOGO_DIAMOND[0], LOGO_DIAMOND[1])), LOGO_DIAMOND[2] * SCALE * S)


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
