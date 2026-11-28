"""Draw the mod thumbnail (512x512 PNG). Rendered at 4x and downsampled for antialiasing.

usage: make_thumbnail.py <out.png>
"""
import math
import random
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

S = 4                      # supersample factor
W = 512 * S
GOLD = (222, 178, 92)
GOLD_LIGHT = (250, 222, 150)
GOLD_DARK = (128, 88, 34)
EMBER = (232, 110, 40)


def radial_bg():
    small = Image.new("RGB", (256, 256))
    px = small.load()
    rnd = random.Random(7)
    for y in range(256):
        for x in range(256):
            d = math.hypot(x - 128, y - 110) / 181
            t = min(1.0, d) ** 1.3
            r = int(96 * (1 - t) + 14 * t)
            g = int(18 * (1 - t) + 6 * t)
            b = int(16 * (1 - t) + 8 * t)
            n = rnd.randint(-6, 6)
            px[x, y] = (max(0, r + n), max(0, g + n // 2), max(0, b + n // 2))
    return small.resize((W, W), Image.BICUBIC)


def gold_ring(d, box, width):
    x0, y0, x1, y1 = box
    d.rounded_rectangle(box, radius=40 * S, outline=GOLD_DARK, width=width + 6 * S)
    d.rounded_rectangle(box, radius=40 * S, outline=GOLD, width=width)
    inset = width + 10 * S
    d.rounded_rectangle((x0 + inset, y0 + inset, x1 - inset, y1 - inset),
                        radius=30 * S, outline=GOLD_DARK, width=2 * S)


def camera(d, cx, cy, scale):
    u = scale * S
    bw, bh = 230 * u, 150 * u
    # viewfinder hump
    d.rounded_rectangle((cx - 60 * u, cy - bh / 2 - 34 * u, cx + 30 * u, cy - bh / 2 + 10 * u),
                        radius=10 * u, fill=GOLD_DARK)
    d.rounded_rectangle((cx - 55 * u, cy - bh / 2 - 30 * u, cx + 25 * u, cy - bh / 2 + 10 * u),
                        radius=8 * u, fill=GOLD)
    # body
    d.rounded_rectangle((cx - bw / 2 - 4 * u, cy - bh / 2 - 4 * u, cx + bw / 2 + 4 * u, cy + bh / 2 + 4 * u),
                        radius=26 * u, fill=GOLD_DARK)
    d.rounded_rectangle((cx - bw / 2, cy - bh / 2, cx + bw / 2, cy + bh / 2), radius=22 * u, fill=GOLD)
    # top highlight strip
    d.rounded_rectangle((cx - bw / 2 + 14 * u, cy - bh / 2 + 10 * u, cx + bw / 2 - 14 * u, cy - bh / 2 + 22 * u),
                        radius=6 * u, fill=GOLD_LIGHT)
    # shutter button + flash
    d.rounded_rectangle((cx + 60 * u, cy - bh / 2 - 16 * u, cx + 95 * u, cy - bh / 2 + 4 * u), radius=6 * u, fill=GOLD_DARK)
    d.ellipse((cx - 98 * u, cy - 50 * u, cx - 74 * u, cy - 26 * u), fill=EMBER)
    # lens
    for r, col in ((62, GOLD_DARK), (54, (40, 14, 12)), (42, GOLD_DARK), (34, (24, 8, 10)), (16, (70, 22, 18))):
        d.ellipse((cx - r * u, cy + 6 * u - r * u, cx + r * u, cy + 6 * u + r * u), fill=col)
    d.ellipse((cx - 22 * u, cy - 14 * u, cx - 8 * u, cy + 0 * u), fill=GOLD_LIGHT)   # glint


def chevrons(d, x, y, size):
    u = size * S
    for i in range(2):
        ox = x + i * 34 * u
        pts = [(ox, y - 30 * u), (ox + 30 * u, y), (ox, y + 30 * u), (ox + 14 * u, y + 30 * u),
               (ox + 44 * u, y), (ox + 14 * u, y - 30 * u)]
        d.polygon(pts, fill=EMBER)


def text_centered(img, y, s, font, fill):
    d = ImageDraw.Draw(img)
    w = d.textlength(s, font=font)
    x = (W - w) / 2
    shadow = Image.new("L", img.size, 0)
    ImageDraw.Draw(shadow).text((x + 4 * S, y + 5 * S), s, font=font, fill=255)
    shadow = shadow.filter(ImageFilter.GaussianBlur(5 * S))
    img.paste((0, 0, 0), (0, 0), shadow)
    d.text((x, y), s, font=font, fill=fill, stroke_width=2 * S, stroke_fill=GOLD_DARK)


def main():
    img = radial_bg()
    d = ImageDraw.Draw(img)
    gold_ring(d, (14 * S, 14 * S, W - 14 * S, W - 14 * S), 8 * S)

    # glow behind the camera
    glow = Image.new("L", img.size, 0)
    ImageDraw.Draw(glow).ellipse((116 * S, 70 * S, 396 * S, 330 * S), fill=120)
    glow = glow.filter(ImageFilter.GaussianBlur(40 * S))
    img.paste(EMBER, (0, 0), glow)

    d = ImageDraw.Draw(img)
    camera(d, 230 * S, 200 * S, 1.0)
    chevrons(d, 370 * S, 205 * S, 1.0)

    font = ImageFont.truetype("C:/Windows/Fonts/constanb.ttf", 74 * S)
    text_centered(img, 330 * S, "CAMERA", font, GOLD_LIGHT)
    text_centered(img, 405 * S, "PRESETS", font, GOLD_LIGHT)

    img.resize((512, 512), Image.LANCZOS).save(sys.argv[1], optimize=True)
    print("wrote", sys.argv[1])


if __name__ == "__main__":
    main()
