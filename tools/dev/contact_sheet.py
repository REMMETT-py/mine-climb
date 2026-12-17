#!/usr/bin/env python3
"""Tiles the pictures of a folder into contact sheets (sheet_00.png, ...).

Usage: contact_sheet.py DIR [COLS] [ROWS]
Each picture is shown at 640 x 360 with its file name, so a whole level can be
read at a glance. Workspace tool (needs Pillow); not part of CI.
"""
import glob
import os
import sys

from PIL import Image, ImageDraw


def main():
    folder = sys.argv[1]
    cols = int(sys.argv[2]) if len(sys.argv) > 2 else 3
    rows = int(sys.argv[3]) if len(sys.argv) > 3 else 3
    names = sorted(n for n in glob.glob(os.path.join(folder, "*.png")) if not os.path.basename(n).startswith("sheet_"))
    per = cols * rows
    for s in range(0, len(names), per):
        sheet = Image.new("RGB", (cols * 640, rows * 360))
        draw = ImageDraw.Draw(sheet)
        for k, name in enumerate(names[s:s + per]):
            x, y = (k % cols) * 640, (k // cols) * 360
            sheet.paste(Image.open(name).convert("RGB").resize((640, 360)), (x, y))
            label = os.path.basename(name)[:-4]
            draw.rectangle((x, y, x + 8 + 7 * len(label), y + 16), fill=(0, 0, 0))
            draw.text((x + 4, y + 2), label, fill=(255, 255, 255))
        out = os.path.join(folder, "sheet_%02d.png" % (s // per))
        sheet.save(out)
        print(out)


if __name__ == "__main__":
    main()
