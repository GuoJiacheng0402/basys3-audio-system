#!/usr/bin/env python3
"""Convert an image (PNG/JPG with optional alpha) to a 24x30 RGB565 .mem ROM (padded to 1024 entries)."""
import sys
from PIL import Image, ImageEnhance


def convert(src_path: str, dst_path: str, width: int = 24, height: int = 30, pad_to: int = 1024) -> None:
    im = Image.open(src_path).convert("RGBA")
    bbox = im.split()[3].getbbox()
    if bbox:
        im = im.crop(bbox)

    bg = Image.new("RGBA", im.size, (0, 0, 0, 255))
    bg.alpha_composite(im)
    rgb = bg.convert("RGB").resize((width, height), Image.Resampling.BOX)
    alpha = im.split()[3].resize((width, height), Image.Resampling.BOX)

    rgb = ImageEnhance.Color(rgb).enhance(1.15)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.08)

    px_rgb, px_a = rgb.load(), alpha.load()
    lines = []
    for y in range(height):
        for x in range(width):
            if px_a[x, y] < 90:
                val = 0
            else:
                r, g, b = px_rgb[x, y]
                val = ((r >> 3) << 11) | ((g >> 2) << 5) | (b >> 3)
            lines.append(f"{val:04X}")

    lines.extend(["0000"] * (pad_to - len(lines)))
    with open(dst_path, "w", encoding="ascii") as f:
        f.write("\n".join(lines) + "\n")
    print(f"Wrote {len(lines)} entries ({width}x{height} RGB565) to {dst_path}")


if __name__ == "__main__":
    if len(sys.argv) != 3:
        raise SystemExit(f"Usage: {sys.argv[0]} <input_image> <output.mem>")
    convert(sys.argv[1], sys.argv[2])
