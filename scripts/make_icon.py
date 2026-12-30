"""Generates the batcam app icon (1024x1024) with Pillow.

Run: python scripts/make_icon.py
Outputs:
  batcam/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png
  assets/icon.png
"""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
SIZE = 1024
SS = 3
W = SIZE * SS

ACCENT = (215, 255, 63, 255)
ACCENT_SOFT = (170, 220, 50, 255)
DARK = (6, 8, 7, 255)


def s(v):
    return int(round(v * SS))


def poly(points):
    return [(s(x), s(y)) for x, y in points]


def mirror(points):
    return [(1024 - x, y) for x, y in points]


def main():
    # Radial-ish background gradient.
    bg = Image.new("RGBA", (W, W), (4, 5, 6, 255))
    px = bg.load()
    for y in range(W):
        for x in range(W):
            dx = (x - W * 0.5) / (W * 0.62)
            dy = (y - W * 0.46) / (W * 0.62)
            d = min(1.0, (dx * dx + dy * dy) ** 0.5)
            v = int(20 * (1 - d) ** 2)
            px[x, y] = (4 + int(v * 0.72), 6 + v, 5 + int(v * 0.25), 255)

    draw = ImageDraw.Draw(bg, "RGBA")

    # Soft glow behind the emblem.
    glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([s(210), s(170), s(814), s(774)], fill=(215, 255, 63, 62))
    glow = glow.filter(ImageFilter.GaussianBlur(s(58)))
    bg = Image.alpha_composite(bg, glow)
    draw = ImageDraw.Draw(bg, "RGBA")

    # Left wing.
    left_wing = [
        (452, 486), (386, 402), (286, 330), (126, 298), (84, 380),
        (172, 384), (106, 522), (234, 482), (292, 628), (374, 572),
        (430, 640), (462, 570),
    ]
    right_wing = mirror(left_wing)
    draw.polygon(poly(left_wing), fill=ACCENT)
    draw.polygon(poly(right_wing), fill=ACCENT)

    # Wing finger accents cut into the silhouette.
    for pts in [
        [(300, 372), (176, 350), (262, 414)],
        [(274, 430), (152, 470), (252, 462)],
        [(328, 488), (236, 552), (330, 528)],
    ]:
        draw.polygon(poly(pts), fill=(7, 9, 8, 255))
        draw.polygon(poly(mirror(pts)), fill=(7, 9, 8, 255))

    # Ears.
    draw.polygon(poly([(430, 306), (398, 142), (500, 268)]), fill=ACCENT)
    draw.polygon(poly(mirror([(430, 306), (398, 142), (500, 268)])), fill=ACCENT)
    # Inner ears.
    draw.polygon(poly([(440, 286), (420, 194), (474, 270)]), fill=(7, 9, 8, 255))
    draw.polygon(poly(mirror([(440, 286), (420, 194), (474, 270)])), fill=(7, 9, 8, 255))

    # Head + torso.
    draw.ellipse([s(408), s(256), s(616), s(452)], fill=ACCENT)
    draw.ellipse([s(402), s(396), s(622), s(690)], fill=ACCENT)
    # Tail-less low body / shoulders.
    draw.polygon(poly([(404, 520), (352, 690), (420, 664), (452, 730), (512, 696),
                       (572, 730), (604, 664), (672, 690), (620, 520)]), fill=ACCENT)

    # Camera lens in the chest.
    cx, cy = 512, 548
    draw.ellipse([s(cx - 110), s(cy - 110), s(cx + 110), s(cy + 110)], fill=(7, 9, 8, 255))
    draw.ellipse([s(cx - 88), s(cy - 88), s(cx + 88), s(cy + 88)], fill=ACCENT_SOFT)
    draw.ellipse([s(cx - 70), s(cy - 70), s(cx + 70), s(cy + 70)], fill=(7, 9, 8, 255))
    draw.ellipse([s(cx - 52), s(cy - 52), s(cx + 52), s(cy + 52)], fill=(20, 34, 34, 255))
    draw.ellipse([s(cx - 34), s(cy - 34), s(cx + 34), s(cy + 34)], fill=(33, 62, 74, 255))
    draw.ellipse([s(cx - 22), s(cy - 30), s(cx - 2), s(cy - 10)], fill=(215, 255, 63, 220))
    draw.ellipse([s(cx + 12), s(cy + 14), s(cx + 22), s(cy + 24)], fill=(215, 255, 63, 160))

    # Eyes (small, set into the lime head).
    draw.ellipse([s(450), s(330), s(486), s(366)], fill=(7, 9, 8, 255))
    draw.ellipse([s(538), s(330), s(574), s(366)], fill=(7, 9, 8, 255))
    draw.ellipse([s(460), s(338), s(472), s(350)], fill=ACCENT)
    draw.ellipse([s(548), s(338), s(560), s(350)], fill=ACCENT)

    # Subtle border.
    draw.rounded_rectangle([s(14), s(14), s(1010), s(1010)], radius=s(210), outline=(255, 255, 255, 22), width=s(5))

    icon = bg.resize((SIZE, SIZE), Image.LANCZOS).convert("RGB")
    outputs = [
        ROOT / "batcam" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png",
        ROOT / "assets" / "icon.png",
    ]
    for out in outputs:
        out.parent.mkdir(parents=True, exist_ok=True)
        icon.save(out, "PNG", optimize=True)
        print("wrote", out)


if __name__ == "__main__":
    main()
