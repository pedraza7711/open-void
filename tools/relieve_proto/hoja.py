import sys, os
from PIL import Image, ImageDraw, ImageFont
d = sys.argv[1]; out = sys.argv[2]
nombres = sys.argv[3].split(',')
etiquetas = dict(e.split('=') for e in sys.argv[4].split('|'))
f = ImageFont.truetype("arialbd.ttf", 26); fs = ImageFont.truetype("arial.ttf", 18)
cab = 40; H = 360
W = 720 + 360 + 360
im = Image.new("RGB", (W, (H + cab) * len(nombres)), (18, 18, 22)); dr = ImageDraw.Draw(im)
for k, n in enumerate(nombres):
    y = k * (H + cab)
    dr.text((10, y + 7), etiquetas.get(n, n), font=f, fill=(255, 210, 140))
    dr.text((735, y + 12), "16 km", font=fs, fill=(200, 200, 200)); dr.text((1095, y + 12), "4 km", font=fs, fill=(200, 200, 200))
    im.paste(Image.open(os.path.join(d, n + "_globo.png")).resize((720, 360)), (0, y + cab))
    im.paste(Image.open(os.path.join(d, n + "_16km.png")), (720, y + cab))
    im.paste(Image.open(os.path.join(d, n + "_4km.png")), (1080, y + cab))
im.save(out); print(out)
