# Hoja de aprobacion de una maravilla: las 4 vistas de blender/maravillas.py (lejos, media, suelo
# con la nave y atardecer/noche) en una rejilla 2x2 con su rotulo, para mandarla al movil.
#
#   python tools/maravillas_hoja.py <carpeta> <tipo> <semilla> [titulo]

import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROTULOS = {"1": "Lejos", "2": "Media distancia", "3": "A ras de suelo", "4": "Otra luz"}


def fuente(t):
    for f in ("C:/Windows/Fonts/segoeuib.ttf", "C:/Windows/Fonts/arialbd.ttf"):
        if os.path.exists(f):
            return ImageFont.truetype(f, t)
    return ImageFont.load_default()


def main():
    carpeta, tipo, sem = sys.argv[1], sys.argv[2], sys.argv[3]
    titulo = sys.argv[4] if len(sys.argv) > 4 else "%s %s" % (tipo, sem)
    vistas = sorted(glob.glob(os.path.join(carpeta, "%s_%s_[1-4]_*.png" % (tipo, sem))))
    if not vistas:
        raise SystemExit("sin vistas")
    im0 = Image.open(vistas[0])
    w, h = im0.size
    w2, h2 = w // 2, h // 2
    cab = 56
    hoja = Image.new("RGB", (w2 * 2, h2 * 2 + cab), (18, 20, 24))
    d = ImageDraw.Draw(hoja)
    d.text((16, 12), titulo, fill=(240, 236, 228), font=fuente(30))
    for k, ruta in enumerate(vistas[:4]):
        im = Image.open(ruta).convert("RGB").resize((w2, h2), Image.LANCZOS)
        x, y = (k % 2) * w2, cab + (k // 2) * h2
        hoja.paste(im, (x, y))
        n = os.path.basename(ruta).split("_")[2]
        rot = ROTULOS.get(n, "")
        if n == "4":
            rot = "De noche" if "noche" in ruta else ("Junto a la poza" if "poza" in ruta else ("Bajo la copa" if "copa" in ruta else ("En erupción" if "erupcion" in ruta else "Atardecer")))
        d.rectangle((x, y, x + 12 + len(rot) * 13, y + 34), fill=(0, 0, 0))
        d.text((x + 8, y + 4), rot, fill=(255, 255, 255), font=fuente(22))
    salida = os.path.join(carpeta, "hoja_%s_%s.jpg" % (tipo, sem))
    hoja.save(salida, quality=90)
    print(salida)


main()
