#!/usr/bin/env python3
"""Puts each raw iPhone screenshot in an App Store frame: a headline on the
icon's night-sky navy, with the screen below it. Output keeps Apple's 1320x2868."""
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageFont

W, H = 1320, 2868
BOLD = "/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf"
SEMI = "/usr/share/fonts/opentype/inter/Inter-SemiBold.otf"
GOLD = (242, 194, 48)


def frame(src, out, title, sub):
    bg = Image.new("RGB", (W, H))
    d = ImageDraw.Draw(bg)
    top, bot = (4, 9, 32), (27, 48, 110)
    for y in range(H):
        t = y / H
        d.line([(0, y), (W, y)], fill=tuple(int(top[i] + (bot[i] - top[i]) * t) for i in range(3)))
    # a few stars
    import random
    r = random.Random(7)
    for _ in range(90):
        x, y, s = r.randrange(W), r.randrange(560), r.choice([2, 2, 3, 4])
        d.ellipse([x, y, x + s, y + s], fill=(255, 255, 255, 180))

    # headline (wraps to two lines at most)
    f = ImageFont.truetype(BOLD, 118)
    words, lines, cur = title.split(), [], ""
    for w in words:
        test = (cur + " " + w).strip()
        if d.textlength(test, font=f) > W - 160 and cur:
            lines.append(cur); cur = w
        else:
            cur = test
    lines.append(cur)
    y = 170 + (68 if len(lines) == 1 else 0)   # one-line titles sit centred in the same band
    for ln in lines:
        d.text((W / 2, y), ln, font=f, fill="white", anchor="ma"); y += 136
    fs = ImageFont.truetype(SEMI, 58)
    d.text((W / 2, y + 26), sub, font=fs, fill=GOLD, anchor="ma")

    # the screen, scaled, with rounded corners and a soft shadow, running off the bottom
    shot = Image.open(src).convert("RGB")
    sw = int(W * 0.84); sh = int(shot.height * sw / shot.width)
    shot = shot.resize((sw, sh), Image.LANCZOS)
    x0, y0 = (W - sw) // 2, 170 + 2 * 136 + 196   # every screen starts at the same height
    mask = Image.new("L", (sw, sh), 0)
    ImageDraw.Draw(mask).rounded_rectangle([0, 0, sw - 1, sh - 1], radius=110, fill=255)
    shadow = Image.new("L", (W, H), 0)
    ImageDraw.Draw(shadow).rounded_rectangle([x0, y0 + 20, x0 + sw, y0 + sh + 20], radius=110, fill=150)
    shadow = shadow.filter(ImageFilter.GaussianBlur(40))
    bg.paste(Image.new("RGB", (W, H), (0, 0, 0)), (0, 0), shadow)
    # thin bezel
    ImageDraw.Draw(bg).rounded_rectangle([x0 - 14, y0 - 14, x0 + sw + 14, y0 + sh + 14], radius=124, fill=(14, 18, 30))
    bg.paste(shot, (x0, y0), mask)
    bg.save(out, optimize=True)


if __name__ == "__main__":
    frame(*sys.argv[1:5])
