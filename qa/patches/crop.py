#!/usr/bin/env python3
"""Crop and enlarge a region of a `qa shot` PNG, with no PIL/ImageMagick.

    python3 -I qa/patches/crop.py SHOT.png X Y W H [SCALE] [OUT.png]

Nearest-neighbour SCALE (default 4). Writes OUT (default
qa/.runtime/crops/<shot>-XxY.png) and prints its path: then Read it.
Handles 8-bit RGB/RGBA non-interlaced PNGs, which is what `qa shot` makes.
"""
import os
import struct
import sys
import zlib


def read_png(path):
    data = open(path, "rb").read()
    assert data[:8] == b"\x89PNG\r\n\x1a\n", "not a PNG"
    pos, idat, w = 8, b"", None
    while pos < len(data):
        (n,) = struct.unpack(">I", data[pos:pos + 4])
        kind, body = data[pos + 4:pos + 8], data[pos + 8:pos + 8 + n]
        pos += 12 + n
        if kind == b"IHDR":
            w, h, depth, ctype, _, _, interlace = struct.unpack(">IIBBBBB", body)
            assert depth == 8 and ctype in (2, 6) and interlace == 0, "unsupported PNG"
            bpp = 3 if ctype == 2 else 4
        elif kind == b"IDAT":
            idat += body
    raw, stride, rows, prev = zlib.decompress(idat), w * bpp, [], bytearray(w * bpp)
    for y in range(h):
        f, line = raw[y * (stride + 1)], bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b, c = prev[i], prev[i - bpp] if i >= bpp else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + (a + b) // 2) & 255
            elif f == 4:
                p = a + b - c
                pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
                line[i] = (line[i] + (a if pa <= pb and pa <= pc else b if pb <= pc else c)) & 255
        rows.append(line)
        prev = line
    return w, h, bpp, rows


def write_png(path, w, h, bpp, rows):
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 2 if bpp == 3 else 6, 0, 0, 0)
    raw = b"".join(b"\x00" + bytes(r) for r in rows)
    with open(path, "wb") as out:
        out.write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", ihdr) + chunk(b"IDAT", zlib.compress(raw)) + chunk(b"IEND", b""))


def main(argv):
    src, x, y, cw, ch = argv[0], *map(int, argv[1:5])
    scale = int(argv[5]) if len(argv) > 5 else 4
    w, h, bpp, rows = read_png(src)
    cw, ch = min(cw, w - x), min(ch, h - y)
    out_rows = []
    for row in rows[y:y + ch]:
        px = [row[(x + i) * bpp:(x + i + 1) * bpp] for i in range(cw)]
        line = b"".join(p * scale for p in px)
        out_rows.extend([line] * scale)
    root = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", ".runtime", "crops")
    os.makedirs(root, exist_ok=True)
    stem = os.path.splitext(os.path.basename(src))[0]
    out = argv[6] if len(argv) > 6 else os.path.join(root, f"{stem}-{x}x{y}.png")
    write_png(out, cw * scale, ch * scale, bpp, out_rows)
    print(os.path.abspath(out))


if __name__ == "__main__":
    main(sys.argv[1:])
