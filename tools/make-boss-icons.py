"""Makes src/resources/boss_<id>.png, the boss pictures on notice cards (flat in resources/: only top-level
files are known to work on Beta).

Each is cut from the boss's render on the RuneScape Wiki's Bosses page (https://runescape.wiki/w/Bosses):
a square around the face, scaled down to the card's icon size (view/card.lua ICON_SIZE).

Usage (from the repo root; needs Pillow): python tools/make-boss-icons.py
The client only sees resource files that existed when it started: restart it after adding a picture.
"""
import io
import os
import urllib.parse
import urllib.request

from PIL import Image

SIZE = 28
OUT = os.path.join("src", "resources")
WIKI = "https://runescape.wiki/images/"

# boss id -> (wiki image, centre x, centre y, side) of the face square, in the full-size image's pixels.
CROPS = {
    "amascut": ("Amascut,_the_Devourer.png", 236, 101, 222),
    "vorago": ("Vorago.png", 455, 360, 360),
    "solak": ("Solak,_Guardian_of_the_Grove.png", 584, 225, 350),
    "zamorak": ("Zamorak,_Lord_of_Chaos.png", 300, 215, 270),
    "aod": ("Nex,_Angel_of_Death.png", 330, 280, 220),
    "croesus": ("Croesus.png", 578, 196, 393),
    "sanctum": ("Nakatra,_Devourer_Eternal.png", 540, 245, 240),   # Nakatra, the Sanctum's last boss
}


def fetch(name):
    req = urllib.request.Request(WIKI + urllib.parse.quote(name), headers={"User-Agent": "noticeboard-icon-tool"})
    with urllib.request.urlopen(req) as r:
        return Image.open(io.BytesIO(r.read())).convert("RGBA")


def square(im, cx, cy, side):
    """The square of the given side centred at (cx, cy); parts outside the image are transparent."""
    x0, y0 = round(cx - side / 2), round(cy - side / 2)
    out = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    out.alpha_composite(im.crop((max(x0, 0), max(y0, 0), min(x0 + side, im.width), min(y0 + side, im.height))),
                        (max(-x0, 0), max(-y0, 0)))
    return out


def main():
    os.makedirs(OUT, exist_ok=True)
    for bid, (name, cx, cy, side) in CROPS.items():
        icon = square(fetch(name), cx, cy, side).resize((SIZE, SIZE), Image.LANCZOS)
        path = os.path.join(OUT, "boss_" + bid + ".png")
        icon.save(path, optimize=True)
        print(path)


if __name__ == "__main__":
    main()
