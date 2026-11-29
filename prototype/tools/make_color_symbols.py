#!/usr/bin/env python3
"""Makes assets/art/color_symbols.png: one outlined symbol per barrel color, in a row, for the
"Color symbols" setting (design/accessibility/color-symbols.md). Shapes follow the design mockup."""
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw

OUT = Path(__file__).resolve().parent.parent / "assets/art/color_symbols.png"
ORDER = "ROYGBPKWNS"  # palette letters; scripts/ui/color_symbols.gd uses the same order
CELL, SS = 128, 4  # cell size in the atlas; supersampling
INK_R, OUTLINE = 44, 14  # symbol radius and outline width, in atlas pixels
DARK_INK = "YWGS"  # pale barrels get dark symbols, the rest white ones


def mask_of(key):
    size = CELL * SS
    m = Image.new("L", (size, size), 0)
    d = ImageDraw.Draw(m)
    cx = cy = size / 2
    r = INK_R * SS

    def poly(pts):
        d.polygon([(cx + x * r, cy + y * r) for x, y in pts], fill=255)

    def disc(x, y, rr, fill=255):
        d.ellipse([cx + (x - rr) * r, cy + (y - rr) * r, cx + (x + rr) * r, cy + (y + rr) * r], fill=fill)

    if key == "R":  # heart
        disc(-.42, -.25, .5); disc(.42, -.25, .5); poly([(-.9, -.05), (.9, -.05), (0, .95)])
    elif key == "O":
        poly([(0, -.95), (1, .75), (-1, .75)])
    elif key == "Y":  # star
        poly([(math.cos(math.radians(a)) * (1.05 if i % 2 == 0 else .45),
               math.sin(math.radians(a)) * (1.05 if i % 2 == 0 else .45)) for i, a in enumerate(range(-90, 270, 36))])
    elif key == "G":
        poly([(-.75, -.75), (.75, -.75), (.75, .75), (-.75, .75)])
    elif key == "B":  # drop
        disc(0, .3, .62); poly([(-.57, .06), (0, -1), (.57, .06)])
    elif key == "P":
        poly([(0, -1), (.8, 0), (0, 1), (-.8, 0)])
    elif key == "K":  # crescent
        disc(0, 0, 1); disc(.55, -.25, .9, 0)
    elif key == "W":  # ring
        disc(0, 0, .88); disc(0, 0, .46, 0)
    elif key == "N":  # two bars
        for y in (-.42, .42):
            poly([(-.9, y - .22), (.9, y - .22), (.9, y + .22), (-.9, y + .22)])
    elif key == "S":  # flower
        for a in range(-90, 270, 72):
            disc(.58 * math.cos(math.radians(a)), .58 * math.sin(math.radians(a)), .4)
        disc(0, 0, .4)
    return m


def cell(key):
    ink = mask_of(key)
    halo = ink.copy()
    for ring in (0.5, 1.0):  # the ink stamped all around itself gives an even outline
        for i in range(48):
            a = math.tau * i / 48
            halo = ImageChops.lighter(halo, ImageChops.offset(ink, round(math.cos(a) * OUTLINE * SS * ring),
                                                              round(math.sin(a) * OUTLINE * SS * ring)))
    ink_rgb, halo_rgb = ((60, 42, 30), (255, 255, 255)) if key in DARK_INK else ((255, 255, 255), (40, 26, 18))
    out = Image.new("RGBA", ink.size, (*halo_rgb, 0))
    out.paste(Image.new("RGBA", ink.size, (*halo_rgb, 255)), mask=halo)
    out.paste(Image.new("RGBA", ink.size, (*ink_rgb, 255)), mask=ink)
    return out.resize((CELL, CELL), Image.LANCZOS)


def main():
    sheet = Image.new("RGBA", (CELL * len(ORDER), CELL), (0, 0, 0, 0))
    for i, key in enumerate(ORDER):
        sheet.paste(cell(key), (i * CELL, 0))
    sheet.save(OUT)
    print(OUT)


if __name__ == "__main__":
    main()
