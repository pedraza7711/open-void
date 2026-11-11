import sys, os
from PIL import Image, ImageDraw, ImageFont
d = sys.argv[1]; out = sys.argv[2]
et = dict(e.split('=', 1) for e in open(os.path.join(d, 'etiquetas.txt'), encoding='utf-8').read().split('|'))
ids = sys.argv[3].split(',')
f = ImageFont.truetype("arialbd.ttf", 24); fs = ImageFont.truetype("arial.ttf", 17)
cab = 36; H = 300
cols = [("v3/{}_16km.png", "ANTES 16 km", 300), ("{}_globo.png", "AHORA planeta", 600), ("{}_16km.png", "AHORA 16 km", 300), ("{}_4km.png", "AHORA 4 km", 300)]
W = sum(c[2] for c in cols)
im = Image.new("RGB", (W, (H + cab) * len(ids)), (18, 18, 22)); dr = ImageDraw.Draw(im)
for k, i in enumerate(ids):
    y = k * (H + cab); x = 0
    dr.text((8, y + 6), et.get(i, i), font=f, fill=(255, 210, 140))
    for patron, nombre, w in cols:
        im.paste(Image.open(os.path.join(d, patron.format(i))).resize((w, H)), (x, y + cab))
        dr.text((x + 6, y + cab + 4), nombre, font=fs, fill=(255, 255, 255))
        x += w
im.save(out); print(out)
