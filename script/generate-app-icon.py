#!/usr/bin/env python3
import os
import struct
import subprocess
import sys
import zlib
from pathlib import Path


ICONSET_FILES = [
    ("icon_16x16.png", 16),
    ("icon_16x16@2x.png", 32),
    ("icon_32x32.png", 32),
    ("icon_32x32@2x.png", 64),
    ("icon_128x128.png", 128),
    ("icon_128x128@2x.png", 256),
    ("icon_256x256.png", 256),
    ("icon_256x256@2x.png", 512),
    ("icon_512x512.png", 512),
    ("icon_512x512@2x.png", 1024),
]


def blend(dst, src):
    sr, sg, sb, sa = src
    if sa == 255:
        return src
    if sa == 0:
        return dst
    dr, dg, db, da = dst
    a = sa / 255.0
    inv = 1.0 - a
    return (
        int(sr * a + dr * inv),
        int(sg * a + dg * inv),
        int(sb * a + db * inv),
        min(255, int(sa + da * inv)),
    )


def rounded_rect_contains(x, y, left, top, right, bottom, radius):
    if x < left or x >= right or y < top or y >= bottom:
        return False
    if left + radius <= x < right - radius:
        return True
    if top + radius <= y < bottom - radius:
        return True

    cx = left + radius if x < left + radius else right - radius - 1
    cy = top + radius if y < top + radius else bottom - radius - 1
    return (x - cx) * (x - cx) + (y - cy) * (y - cy) <= radius * radius


def draw_rounded_rect(pixels, size, box, radius, color):
    left, top, right, bottom = box
    for y in range(max(0, top), min(size, bottom)):
        row = y * size
        for x in range(max(0, left), min(size, right)):
            if rounded_rect_contains(x, y, left, top, right, bottom, radius):
                pixels[row + x] = blend(pixels[row + x], color)


def draw_gradient_rounded_rect(pixels, size, box, radius):
    left, top, right, bottom = box
    c1 = (15, 98, 202)
    c2 = (31, 183, 166)
    c3 = (58, 95, 214)
    width = max(right - left - 1, 1)
    height = max(bottom - top - 1, 1)
    for y in range(max(0, top), min(size, bottom)):
        row = y * size
        for x in range(max(0, left), min(size, right)):
            if not rounded_rect_contains(x, y, left, top, right, bottom, radius):
                continue
            tx = (x - left) / width
            ty = (y - top) / height
            mix = min(1.0, max(0.0, (tx + ty) / 2.0))
            r = int(c1[0] * (1.0 - mix) + c2[0] * mix)
            g = int(c1[1] * (1.0 - mix) + c2[1] * mix)
            b = int(c1[2] * (1.0 - mix) + c2[2] * mix)
            highlight = max(0.0, 1.0 - abs((tx - ty) - 0.18) * 4.0) * 0.14
            r = min(255, int(r * (1.0 - highlight) + c3[0] * highlight))
            g = min(255, int(g * (1.0 - highlight) + c3[1] * highlight))
            b = min(255, int(b * (1.0 - highlight) + c3[2] * highlight))
            pixels[row + x] = (r, g, b, 255)


def draw_rect(pixels, size, box, color):
    left, top, right, bottom = box
    for y in range(max(0, top), min(size, bottom)):
        row = y * size
        for x in range(max(0, left), min(size, right)):
            pixels[row + x] = blend(pixels[row + x], color)


def draw_triangle(pixels, size, points, color):
    (x1, y1), (x2, y2), (x3, y3) = points
    min_x = max(0, min(x1, x2, x3))
    max_x = min(size - 1, max(x1, x2, x3))
    min_y = max(0, min(y1, y2, y3))
    max_y = min(size - 1, max(y1, y2, y3))
    denom = ((y2 - y3) * (x1 - x3) + (x3 - x2) * (y1 - y3))
    if denom == 0:
        return
    for y in range(min_y, max_y + 1):
        row = y * size
        for x in range(min_x, max_x + 1):
            a = ((y2 - y3) * (x - x3) + (x3 - x2) * (y - y3)) / denom
            b = ((y3 - y1) * (x - x3) + (x1 - x3) * (y - y3)) / denom
            c = 1.0 - a - b
            if a >= 0 and b >= 0 and c >= 0:
                pixels[row + x] = blend(pixels[row + x], color)


def draw_line(pixels, size, x1, y1, x2, y2, width, color):
    min_x = max(0, min(x1, x2) - width)
    max_x = min(size - 1, max(x1, x2) + width)
    min_y = max(0, min(y1, y2) - width)
    max_y = min(size - 1, max(y1, y2) + width)
    dx = x2 - x1
    dy = y2 - y1
    length_sq = dx * dx + dy * dy
    radius = width / 2.0
    for y in range(min_y, max_y + 1):
        row = y * size
        for x in range(min_x, max_x + 1):
            if length_sq == 0:
                dist_sq = (x - x1) * (x - x1) + (y - y1) * (y - y1)
            else:
                t = max(0.0, min(1.0, ((x - x1) * dx + (y - y1) * dy) / length_sq))
                px = x1 + t * dx
                py = y1 + t * dy
                dist_sq = (x - px) * (x - px) + (y - py) * (y - py)
            if dist_sq <= radius * radius:
                pixels[row + x] = blend(pixels[row + x], color)


def render_bitmap_text(pixels, size, text, left, top, scale, color):
    font = {
        "M": ["10001", "11011", "10101", "10101", "10001", "10001", "10001"],
        "D": ["11110", "10001", "10001", "10001", "10001", "10001", "11110"],
    }
    cursor = left
    for char in text:
        glyph = font[char]
        for gy, row in enumerate(glyph):
            for gx, value in enumerate(row):
                if value == "1":
                    draw_rect(
                        pixels,
                        size,
                        (
                            cursor + gx * scale,
                            top + gy * scale,
                            cursor + (gx + 1) * scale - max(1, scale // 10),
                            top + (gy + 1) * scale - max(1, scale // 10),
                        ),
                        color,
                    )
        cursor += (len(glyph[0]) + 1) * scale


def write_png(path, size, pixels):
    raw = bytearray()
    for y in range(size):
        raw.append(0)
        for x in range(size):
            raw.extend(pixels[y * size + x])

    def chunk(kind, data):
        return (
            struct.pack(">I", len(data))
            + kind
            + data
            + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)
        )

    png = bytearray(b"\x89PNG\r\n\x1a\n")
    png.extend(chunk(b"IHDR", struct.pack(">IIBBBBB", size, size, 8, 6, 0, 0, 0)))
    png.extend(chunk(b"IDAT", zlib.compress(bytes(raw), 9)))
    png.extend(chunk(b"IEND", b""))
    Path(path).write_bytes(png)


def render_base_icon(path):
    size = 1024
    pixels = [(0, 0, 0, 0)] * (size * size)

    draw_rounded_rect(pixels, size, (112, 122, 922, 942), 190, (0, 0, 0, 45))
    draw_rounded_rect(pixels, size, (96, 78, 928, 910), 188, (0, 0, 0, 24))
    draw_gradient_rounded_rect(pixels, size, (96, 76, 928, 908), 188)

    draw_rounded_rect(pixels, size, (260, 178, 786, 852), 48, (0, 0, 0, 42))
    draw_rounded_rect(pixels, size, (244, 154, 780, 832), 48, (255, 255, 255, 248))

    draw_triangle(pixels, size, [(690, 154), (780, 244), (690, 244)], (226, 236, 246, 255))
    draw_line(pixels, size, 690, 244, 780, 244, 5, (186, 200, 216, 180))
    draw_line(pixels, size, 690, 154, 780, 244, 5, (186, 200, 216, 180))

    dark = (24, 58, 89, 255)
    render_bitmap_text(pixels, size, "MD", 294, 312, 39, dark)
    draw_rect(pixels, size, (492, 610, 532, 704), dark)
    draw_triangle(pixels, size, [(444, 682), (580, 682), (512, 762)], dark)

    for y in (720, 770):
        draw_rounded_rect(pixels, size, (330, y, 694, y + 18), 9, (150, 164, 181, 120))

    write_png(path, size, pixels)


def main():
    if len(sys.argv) != 3:
        raise SystemExit("usage: generate-app-icon.py ICONSET_DIR ICNS_PATH")

    iconset_dir = Path(sys.argv[1])
    icns_path = Path(sys.argv[2])
    iconset_dir.mkdir(parents=True, exist_ok=True)
    icns_path.parent.mkdir(parents=True, exist_ok=True)

    base_png = iconset_dir / "icon_512x512@2x.png"
    render_base_icon(base_png)

    for filename, size in ICONSET_FILES:
        target = iconset_dir / filename
        if target == base_png:
            continue
        subprocess.run(
            ["sips", "-z", str(size), str(size), str(base_png), "--out", str(target)],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )

    if icns_path.exists():
        icns_path.unlink()
    subprocess.run(["iconutil", "-c", "icns", str(iconset_dir), "-o", str(icns_path)], check=True)


if __name__ == "__main__":
    main()
