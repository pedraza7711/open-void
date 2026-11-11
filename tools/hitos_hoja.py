# Junta las fotos de un kit de hitos (tools/blender_hitos_comun.py, hoja()) en una rejilla rotulada.
#   python tools/hitos_hoja.py <carpeta_fotos> <salida.png> [columnas]
import os
import sys
from PIL import Image, ImageDraw, ImageFont

carpeta, salida = sys.argv[1], sys.argv[2]
cols = int(sys.argv[3]) if len(sys.argv) > 3 else 6
fotos = sorted(f for f in os.listdir(carpeta) if f.endswith(".png"))
im0 = Image.open(os.path.join(carpeta, fotos[0]))
w, h = im0.size
rot = 28
filas = (len(fotos) + cols - 1) // cols
hoja = Image.new("RGB", (cols * w, filas * (h + rot)), (30, 30, 34))
try:
    fuente = ImageFont.truetype("arial.ttf", 20)
except Exception:
    fuente = ImageFont.load_default()
d = ImageDraw.Draw(hoja)
for i, f in enumerate(fotos):
    c, r = i % cols, i // cols
    hoja.paste(Image.open(os.path.join(carpeta, f)).convert("RGB"), (c * w, r * (h + rot)))
    d.text((c * w + 8, r * (h + rot) + h + 3), f.split("_", 1)[1][:-4], fill=(235, 235, 235), font=fuente)
hoja.save(salida)
print(salida, hoja.size)
