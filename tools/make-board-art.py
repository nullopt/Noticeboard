"""Makes src/resources/parchment.png, cork.png and pin.png, the Board tab's notices-on-cork artwork (flat in
resources/: only top-level files are known to work on Beta).

- parchment.png (96 x 96): drawn as a 3 x 3 slice. The outer 16 px (view/card.lua PARCHMENT_MARGIN) darken
  toward the edge and keep their width; only the middle stretches to the card's size.
- cork.png (64 x 64): seamless, tiled behind the board's grid.
- pin.png (16 x 16, view/card.lua PIN_SIZE): pale, so the card can tint it with the purpose's colour.

Seeded, so a rerun gives the same files.

Usage (from the repo root; needs Pillow): python tools/make-board-art.py
The client only sees resource files that existed when it started: restart it after adding a picture.
"""
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join("src", "resources")
MARGIN = 16


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def parchment(rng):
    size = 96
    top, bottom, edge = (0xF3, 0xE4, 0xBD), (0xDC, 0xC4, 0x8C), (0xC9, 0xAE, 0x72)
    img = Image.new("RGBA", (size, size))
    px = img.load()
    for y in range(size):
        base = lerp(top, bottom, y / (size - 1))
        for x in range(size):
            # How far into the edge band this pixel is: 0 inside, 1 at the outer edge.
            d = min(x, y, size - 1 - x, size - 1 - y)
            t = max(0.0, (MARGIN - d) / MARGIN) ** 2
            c = lerp(base, edge, t)
            n = rng.randint(-6, 6)
            px[x, y] = tuple(max(0, min(255, v + n)) for v in c) + (255,)
    return img


def cork(rng):
    size = 64
    img = Image.new("RGBA", (size, size), (0xB4, 0x85, 0x50, 255))
    # Speckles go on their own layer: drawing a part-transparent colour straight onto the image would
    # replace its pixels (and their alpha) instead of blending.
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    def speckles(count, colour):
        for _ in range(count):
            x, y, r = rng.randrange(size), rng.randrange(size), rng.choice((0, 0, 0, 1))
            # Draw each speckle at every wrapped offset, so the tile has no seams.
            for ox in (-size, 0, size):
                for oy in (-size, 0, size):
                    draw.ellipse((x + ox - r, y + oy - r, x + ox + r, y + oy + r), fill=colour)

    speckles(220, (90, 55, 25, 110))
    speckles(120, (225, 185, 125, 80))
    img.alpha_composite(layer)
    return img


def pin():
    size, scale = 16, 4   # drawn 4x larger, then scaled down for smooth edges
    big = size * scale
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    shadow = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    ImageDraw.Draw(shadow).ellipse((3 * scale, 4 * scale, 15 * scale, 16 * scale), fill=(0, 0, 0, 110))
    img.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(scale)))
    draw = ImageDraw.Draw(img)
    draw.ellipse((1 * scale, 1 * scale, 13 * scale, 13 * scale), fill=(0x9A, 0x9A, 0x9A, 255))
    draw.ellipse((2 * scale, 2 * scale, 12 * scale, 12 * scale), fill=(0xF0, 0xF0, 0xF0, 255))
    draw.ellipse((4 * scale, 3 * scale, 7 * scale, 6 * scale), fill=(255, 255, 255, 255))
    return img.resize((size, size), Image.LANCZOS)


def main():
    rng = random.Random(7)
    os.makedirs(OUT, exist_ok=True)
    for name, img in (("parchment", parchment(rng)), ("cork", cork(rng)), ("pin", pin())):
        path = os.path.join(OUT, name + ".png")
        img.save(path)
        print(path, img.size)


if __name__ == "__main__":
    main()
