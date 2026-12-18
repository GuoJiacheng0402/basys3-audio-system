"""Turn OLED frame dumps (*.hex from sim/tb_screens.v) into PNG screenshots.

usage: python3 scripts/render_screens.py <dir with *.hex> <png output dir>
Needs Pillow (pip install pillow).
"""
import glob
import os
import sys

from PIL import Image

SCALE = 6


def rgb888(c):
    return ((c >> 11) * 255 // 31, ((c >> 5) & 63) * 255 // 63, (c & 31) * 255 // 31)


def main():
    src, dst = sys.argv[1], sys.argv[2]
    os.makedirs(dst, exist_ok=True)
    for path in sorted(glob.glob(os.path.join(src, "*.hex"))):
        lines = open(path).read().split("\n")
        pix = [int(x, 16) for x in lines[1:6145]]
        img = Image.new("RGB", (96, 64))
        img.putdata([rgb888(c) for c in pix])
        name = os.path.splitext(os.path.basename(path))[0] + ".png"
        img.resize((96 * SCALE, 64 * SCALE), Image.NEAREST).save(os.path.join(dst, name))
        print(name, lines[0])


if __name__ == "__main__":
    main()
