#!/usr/bin/env python3
"""Bake leaf-cluster card textures (RGBA) from the ambientCG LeafSet023 single-leaf atlas.

Writes assets/textures/leaf/leaf_cluster.png: a 2x1 atlas of two different twig clusters,
each leaf rotated/scaled/tinted, with a thin brown twig. Used by the procedural trees.
"""
import math, os, random
from PIL import Image, ImageDraw, ImageEnhance

D = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "assets", "textures", "leaf")
col = Image.open(os.path.join(D, "leaf_color.jpg")).convert("RGB")
opa = Image.open(os.path.join(D, "leaf_opacity.jpg")).convert("L")
W, H = col.size
leaves = []
for r in range(3):
    for c in range(2):
        box = (c * W // 2, r * H // 3, (c + 1) * W // 2, (r + 1) * H // 3)
        rgba = col.crop(box).copy()
        rgba.putalpha(opa.crop(box))
        rgba = rgba.crop(rgba.getbbox())
        leaves.append(rgba)

S = 1024
out = Image.new("RGBA", (S * 2, S), (60, 75, 30, 0))
rnd = random.Random(7)
for cell in range(2):
    canvas = Image.new("RGBA", (S, S), (60, 75, 30, 0))
    draw = ImageDraw.Draw(canvas)
    # Main twig from bottom-centre upwards with side twigs; leaves attach along them.
    twigs = []
    base = (S * 0.5, S * 0.98)
    tip = (S * (0.5 + rnd.uniform(-0.08, 0.08)), S * 0.08)
    twigs.append((base, tip))
    for i in range(7):
        t = 0.25 + i * 0.1
        p = (base[0] + (tip[0] - base[0]) * t, base[1] + (tip[1] - base[1]) * t)
        side = -1 if i % 2 else 1
        ang = math.radians(rnd.uniform(25, 55)) * side
        ln = S * rnd.uniform(0.22, 0.36) * (1.1 - t * 0.6)
        q = (p[0] + math.sin(ang) * ln, p[1] - math.cos(ang) * ln)
        twigs.append((p, q))
    for (a, b) in twigs:
        draw.line([a, b], fill=(78, 58, 38, 255), width=7)
    for k in range(95):
        (a, b) = twigs[rnd.randrange(len(twigs))]
        t = rnd.uniform(0.15, 1.0)
        p = (a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t)
        leaf = leaves[rnd.randrange(len(leaves))]
        sc = rnd.uniform(0.17, 0.27) * S / leaf.width
        lf = leaf.resize((max(8, int(leaf.width * sc)), max(8, int(leaf.height * sc))), Image.LANCZOS)
        # Leaf stem is on the left: rotate so the blade points away from the twig.
        base_ang = math.degrees(math.atan2(-(b[1] - a[1]), b[0] - a[0]))
        rot = base_ang + rnd.choice([-1, 1]) * rnd.uniform(30, 80)
        rgb = lf.convert("RGB")
        rgb = ImageEnhance.Brightness(rgb).enhance(rnd.uniform(0.55, 1.0))
        rgb = ImageEnhance.Color(rgb).enhance(rnd.uniform(0.8, 1.15))
        lf = Image.merge("RGBA", (*rgb.split(), lf.split()[3]))
        lf = lf.rotate(rot, resample=Image.BICUBIC, expand=True)
        # Stem start (left middle) ends up near the rotated image's centre-left; good enough offset.
        rad = math.radians(rot)
        off = (math.cos(rad) * lf.width * 0.25, -math.sin(rad) * lf.height * 0.25)
        x = int(p[0] + off[0] - lf.width / 2)
        y = int(p[1] + off[1] - lf.height / 2)
        canvas.alpha_composite(lf, (max(0, min(S - lf.width, x)), max(0, min(S - lf.height, y))))
    out.paste(canvas, (cell * S, 0))

# Bleed colour into transparent texels so mipmaps don't get dark/white halos.
px = out.load()
avg = (72, 92, 34)
for y in range(out.height):
    for x in range(out.width):
        r, g, b, a = px[x, y]
        if a < 128:
            px[x, y] = (avg[0], avg[1], avg[2], a)
out.save(os.path.join(D, "leaf_cluster.png"))
print("ok")
