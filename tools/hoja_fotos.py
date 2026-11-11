"""Junta varias fotos en una hoja con su nombre debajo.
   python tools/hoja_fotos.py salida.jpg columnas foto1.png foto2.png ..."""
import sys, os
from PIL import Image, ImageDraw, ImageFont

salida, cols, fotos = sys.argv[1], int(sys.argv[2]), sys.argv[3:]
ims = [Image.open(f).convert("RGB") for f in fotos]
w = 640
ims = [im.resize((w, int(im.height * w / im.width))) for im in ims]
h = max(im.height for im in ims) + 34
filas = (len(ims) + cols - 1) // cols
hoja = Image.new("RGB", (w * cols, h * filas), (24, 24, 28))
d = ImageDraw.Draw(hoja)
try:
    fuente = ImageFont.truetype("arial.ttf", 22)
except OSError:
    fuente = ImageFont.load_default()
for i, (im, f) in enumerate(zip(ims, fotos)):
    x, y = (i % cols) * w, (i // cols) * h
    hoja.paste(im, (x, y))
    d.text((x + 10, y + im.height + 5), os.path.splitext(os.path.basename(f))[0], fill=(230, 230, 230), font=fuente)
hoja.save(salida, quality=88)
