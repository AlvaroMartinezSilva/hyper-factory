"""Draw the item-port sprites: a flat dark plate with an arrow, green for inputs and orange for outputs.

Inputs sit on the west and north edges and outputs on the east and south edges, so every arrow points east or south
(into the building for inputs, out of it for outputs). No dependencies: the PNGs are written with zlib.
Run from the repo root: python tools/make_port_sprites.py
"""
from pathlib import Path
import struct, zlib

SIZE = 64
SS = 4  # samples per pixel side, for smooth edges
OUT = Path(__file__).resolve().parents[1] / "mod/hyper-factory/graphics/ports"


def inside_round_rect(x, y, lo, hi, r):
    if not (lo <= x <= hi and lo <= y <= hi):
        return False
    cx = min(max(x, lo + r), hi - r)
    cy = min(max(y, lo + r), hi - r)
    return (x - cx) ** 2 + (y - cy) ** 2 <= r * r


def in_triangle(p, a, b, c):
    def sign(p1, p2, p3):
        return (p1[0] - p3[0]) * (p2[1] - p3[1]) - (p2[0] - p3[0]) * (p1[1] - p3[1])
    d1, d2, d3 = sign(p, a, b), sign(p, b, c), sign(p, c, a)
    return not ((d1 < 0 or d2 < 0 or d3 < 0) and (d1 > 0 or d2 > 0 or d3 > 0))


def arrow_east(x, y):
    """Arrow pointing +x, centred on the tile."""
    shaft = 12 <= x <= 36 and 26 <= y <= 38
    head = in_triangle((x, y), (34, 14), (34, 50), (54, 32))
    return shaft or head


def pixel(x, y, color, south):
    if south:  # reflect across the diagonal: east becomes south
        x, y = y, x
    if not inside_round_rect(x, y, 2, 62, 9):
        return (0, 0, 0, 0)
    if arrow_east(x, y):
        return color + (255,)
    if not inside_round_rect(x, y, 6, 58, 6):  # border ring
        return color + (230,)
    return (34, 34, 38, 235)


def render(color, south):
    rows = []
    for py in range(SIZE):
        row = bytearray([0])  # filter type: none
        for px in range(SIZE):
            acc = [0, 0, 0, 0]
            for sy in range(SS):
                for sx in range(SS):
                    r, g, b, a = pixel(px + (sx + 0.5) / SS, py + (sy + 0.5) / SS, color, south)
                    acc[0] += r * a; acc[1] += g * a; acc[2] += b * a; acc[3] += a
            n = SS * SS
            alpha = acc[3] / n
            if acc[3] > 0:
                row += bytes([round(acc[0] / acc[3]), round(acc[1] / acc[3]), round(acc[2] / acc[3]), round(alpha)])
            else:
                row += bytes([0, 0, 0, 0])
        rows.append(bytes(row))
    return b"".join(rows)


def write_png(path, raw):
    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body) & 0xFFFFFFFF)
    png = b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", SIZE, SIZE, 8, 6, 0, 0, 0))
    png += chunk(b"IDAT", zlib.compress(raw, 9)) + chunk(b"IEND", b"")
    path.write_bytes(png)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    colors = {"input": (90, 220, 90), "output": (255, 140, 50)}
    for kind, color in colors.items():
        for name, south in (("east", False), ("south", True)):
            write_png(OUT / f"{kind}-{name}.png", render(color, south))
            print("wrote", OUT / f"{kind}-{name}.png")
