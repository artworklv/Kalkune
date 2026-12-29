#!/usr/bin/env python3
"""The files of the page before the engine runs, from the pictures and the font of the menu. Run it after a change of game/menu/art or of the texts in game/shell.html.

  uv run --no-project --with pillow --with fonttools --with brotli python tools/front.py

data/ui/front.webp  the picture of the first page (game/menu/front.gd) at rest, 480 x 270
data/ui/share.png   the same at 1200 x 630, for a link that somebody shares
data/ui/front.woff2 the letters of game/shell.html. The licence keeps the name of the font for the complete one, so this part has another name.
"""
import re
from io import BytesIO
from pathlib import Path

from fontTools import subset
from fontTools.ttLib import TTFont
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
ART, OUT, CODE = ROOT / "game/menu/art", ROOT / "data/ui", (ROOT / "game/menu/front.gd").read_text()


def picture() -> Image.Image:
    sky, land, things = (Image.open(ART / f"{n}.webp").convert("RGBA") for n in ("sky", "land", "things"))
    sky.alpha_composite(land)
    rows = re.findall(r"\[Rect2\((\d+), (\d+), (\d+), (\d+)\), Vector2\((\d+), (\d+)\)", CODE)
    assert len(rows) == CODE.split("const THINGS")[1].split("\n]")[0].count("Rect2("), "front.gd has another form"
    for x, y, w, h, to_x, to_y in (map(int, r) for r in rows):
        sky.alpha_composite(things.crop((x, y, x + w, y + h)), (to_x, to_y))
    # the flare of game/menu/flare.gdshader: a light and its core
    x, y = map(int, re.search(r"const HAND := Vector2\((\d+), (\d+)\)", CODE).groups())
    light = Image.new("RGBA", sky.size)
    ImageDraw.Draw(light).ellipse((x - 14, y - 16, x + 14, y + 12), fill=(255, 74, 40, 150))
    sky.alpha_composite(light.filter(ImageFilter.GaussianBlur(7)))
    ImageDraw.Draw(sky).rectangle((x - 1, y - 3, x, y - 1), fill=(255, 226, 190, 255))
    return sky.convert("RGB")


def share(front: Image.Image) -> Image.Image:
    k = 3      # whole px, so that they stay sharp: 400 x 210 of the picture
    left, top = 60, 34
    return front.crop((left, top, left + 1200 // k, top + 630 // k)).resize((1200, 630), Image.NEAREST).quantize(128, dither=Image.Dither.NONE)


def letters() -> TTFont:
    text = "".join(re.findall(r"/\* texts \*/(.*?)/\* end \*/", (ROOT / "game/shell.html").read_text(), re.S)) + "".join(map(chr, range(32, 127)))      # (and the names of files)
    font = TTFont(ROOT / "game/hud/font/press-start-2p.ttf")
    cut = subset.Subsetter(subset.Options(layout_features=[], name_IDs=["*"], notdef_outline=True))
    cut.populate(text=text)
    cut.subset(font)
    for row in font["name"].names:
        if row.nameID in (1, 3, 4, 6, 16):
            row.string = "KalkuneFront" if row.nameID == 6 else "Kalkune Front"
    font.flavor = "woff2"
    return font


front = picture()
front.save(OUT / "front.webp", lossless=True, quality=100, method=6)
share(front).save(OUT / "share.png", optimize=True)
letters().save(OUT / "front.woff2")
for name in ("front.webp", "share.png", "front.woff2"):
    print(name, (OUT / name).stat().st_size)
