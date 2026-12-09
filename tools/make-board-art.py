"""Makes the Board tab's notices-on-cork artwork in src/resources/ (flat: only top-level files are known to work
on Beta), copied from the "Parchment on cork" look in mockups/index.html:

- parchment.png (228 x 236, about a card's size, so it barely stretches): the mockup's note gradient (170deg,
  #F3E4BD -> #E6D09C at 70% -> #DCC48C) with a faint grain. Every text colour is checked against its darkest
  pixel for WCAG AA contrast (tests/test_card.lua PARCHMENT_DARKEST).
- shadow.png (252 x 260): the note's drop shadow (0 6px 12px rgba(0,0,0,.45)), a card-sized block blurred
  in a 12 px margin, which the board lays under each card (view/board.lua SHADOW).
- cork.png (64 x 64, seamless, tiled): the mockup's cork, #B48550 with its three kinds of speckle.
- shade_top.png (1 x 32) and shade_left.png (32 x 1): the mockup's inset shadow (inset 0 0 30px
  rgba(50,25,5,.6)), as strips the board lays along its edges (flipped for the bottom and right).
- pin.png (16 x 16, view/card.lua PIN_SIZE): pale, so the card can tint it with the purpose's colour.

Seeded, so a rerun gives the same files.

Usage (from the repo root; needs Pillow): python tools/make-board-art.py
The client only sees resource files that existed when it started: restart it after adding a picture.
"""
import math
import os
import random

from PIL import Image, ImageDraw, ImageFilter

OUT = os.path.join("src", "resources")

CARD_W, CARD_H = 228, 236
BLUR = 12                          # the shadow's margin around the card (view/board.lua SHADOW.blur)
SHADE = 32                         # depth of the cork's edge shading (view/board.lua)


def lerp(a, b, t):
    return tuple(round(x + (y - x) * t) for x, y in zip(a, b))


def note_colour(t):
    # The mockup's stops: #F3E4BD at 0, #E6D09C at 70%, #DCC48C at 100%.
    if t < 0.7:
        return lerp((0xF3, 0xE4, 0xBD), (0xE6, 0xD0, 0x9C), t / 0.7)
    return lerp((0xE6, 0xD0, 0x9C), (0xDC, 0xC4, 0x8C), (t - 0.7) / 0.3)


def parchment(rng):
    """Returns the image and its darkest pixel."""
    w, h = CARD_W, CARD_H
    # CSS 170deg points down and a little to the left: project each pixel on that direction.
    a = math.radians(170)
    dx, dy = math.sin(a), -math.cos(a)
    span = abs(dx) * w + abs(dy) * h
    sheet = Image.new("RGBA", (w, h))
    px = sheet.load()
    for y in range(h):
        for x in range(w):
            t = ((x - (w if dx < 0 else 0)) * dx + y * dy) / span
            n = rng.randint(-3, 3)
            px[x, y] = tuple(max(0, min(255, v + n)) for v in note_colour(min(1.0, max(0.0, t)))) + (255,)
    darkest = min(sheet.get_flattened_data(), key=lambda p: 0.2126 * p[0] + 0.7152 * p[1] + 0.0722 * p[2])
    return sheet, darkest


def shadow():
    img = Image.new("RGBA", (CARD_W + 2 * BLUR, CARD_H + 2 * BLUR), (0, 0, 0, 0))
    ImageDraw.Draw(img).rectangle((BLUR, BLUR, BLUR + CARD_W - 1, BLUR + CARD_H - 1), fill=(0, 0, 0, round(0.45 * 255)))
    return img.filter(ImageFilter.GaussianBlur(BLUR / 2))   # CSS blur 12 = sigma 6


def cork(rng):
    size, scale = 64, 4   # speckles drawn 4x larger, then scaled down for soft edges
    big = size * scale
    img = Image.new("RGBA", (size, size), (0xB4, 0x85, 0x50, 255))
    layer = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)

    # The mockup's three speckle layers, as (colour, radius, one speckle per this many square pixels).
    kinds = (((90, 55, 25, 140), 1.4, 23 * 19), ((240, 205, 150, 115), 1.2, 31 * 27), ((70, 40, 15, 128), 1.8, 37 * 41))
    for colour, radius, per in kinds:
        for _ in range(round(size * size / per)):
            x, y, r = rng.uniform(0, size) * scale, rng.uniform(0, size) * scale, radius * scale
            # Drawn at every wrapped offset, so the tile has no seams.
            for ox in (-big, 0, big):
                for oy in (-big, 0, big):
                    draw.ellipse((x + ox - r, y + oy - r, x + ox + r, y + oy + r), fill=colour)
    # On its own layer: drawing a part-transparent colour straight onto the image would replace its pixels
    # (and their alpha) instead of blending.
    img.alpha_composite(layer.resize((size, size), Image.LANCZOS))
    return img


def shade_alpha(d):
    """The mockup's inset shadow d px in from the edge: a 30px blur (sigma 15) of everything outside, at .6."""
    return 0.6 * 0.5 * math.erfc(d / (15 * math.sqrt(2)))


def shade(horizontal):
    colour = (50, 25, 5)
    img = Image.new("RGBA", (SHADE, 1) if horizontal else (1, SHADE))
    for d in range(SHADE):
        img.putpixel((d, 0) if horizontal else (0, d), colour + (round(255 * shade_alpha(d + 0.5)),))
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
    paper, darkest = parchment(rng)
    images = (("parchment", paper), ("shadow", shadow()), ("cork", cork(rng)), ("shade_top", shade(False)), ("shade_left", shade(True)),
              ("pin", pin()))
    for name, img in images:
        path = os.path.join(OUT, name + ".png")
        img.save(path)
        print(path, img.size)
    print("parchment's darkest pixel: 0x%02X%02X%02XFF" % darkest[:3])


if __name__ == "__main__":
    main()
