"""The AutoLazy icon: asleep: a big Z and two small ones drifting up.

Run from the addon folder: python -B .dev/make_icon.py media/AutoLazy-Icon.tga [preview folder]
(Pillow). It writes a 64x64 32-bit TGA, as the 1.12 client reads; with a
preview folder, two enlarged PNGs to look at. The look is the family's
(ActionBars' first): a dark round backdrop, the addons' orange, the part that
matters lit."""
import sys
from PIL import Image, ImageDraw, ImageFilter

S = 256
ORANGE, ORANGE_HI, ORANGE_LO = (255, 158, 56), (255, 214, 150), (178, 110, 39)
DIM, DIM_HI, DIM_LO = (120, 92, 66), (170, 140, 110), (84, 64, 46)
BLACK = (0, 0, 0, 255)


def tray(d, g):  # AutoLazy: asleep. A big Z and two smaller ones drifting up
    def zed(x, y, s, col, w):
        pts = [(x, y), (x + s, y), (x + s, y + w), (x + w * 1.2, y + s - w), (x + s, y + s - w),
               (x + s, y + s), (x, y + s), (x, y + s - w), (x + s - w * 1.2, y + w), (x, y + w)]
        out = [(px + (6 if px > x + s / 2 else -6), py + (6 if py > y + s / 2 else -6)) for px, py in pts]
        d.polygon(out, fill=BLACK)
        d.polygon(pts, fill=col)
        return pts
    big = zed(44, 112, 96, ORANGE, 24)
    g.polygon(big, fill=(255, 158, 56, 140))
    d.rectangle((52, 116, 132, 122), fill=ORANGE_HI)
    zed(146, 78, 52, DIM_HI, 14)
    zed(186, 44, 30, DIM, 9)


def render(draw):
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(img).ellipse((6, 6, S - 6, S - 6), fill=(12, 10, 8, 235))
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    draw(ImageDraw.Draw(layer), ImageDraw.Draw(glow))
    out = Image.alpha_composite(img, glow.filter(ImageFilter.GaussianBlur(10)))
    out = Image.alpha_composite(out, layer)
    mask = Image.new("L", (S, S), 0)
    ImageDraw.Draw(mask).ellipse((6, 6, S - 6, S - 6), fill=255)
    out.putalpha(Image.composite(out.getchannel("A"), Image.new("L", (S, S), 0), mask))
    return out.resize((64, 64), Image.LANCZOS)


small = render(tray)
small.save(sys.argv[1])
if len(sys.argv) < 3:
    sys.exit()
from pathlib import Path
out_dir = Path(sys.argv[2])
small.resize((256, 256), Image.NEAREST).save(out_dir / "preview_big.png")
# What the minimap shows: 20x20 on a green map.
bg = Image.new("RGBA", (40, 40), (90, 110, 80, 255))
bg.alpha_composite(small.resize((20, 20), Image.LANCZOS), (10, 10))
bg.resize((160, 160), Image.NEAREST).save(out_dir / "preview_minimap.png")
