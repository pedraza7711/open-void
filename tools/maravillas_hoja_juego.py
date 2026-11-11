# Junta las fotos del banco real de una maravilla (client/tests/maravilla_real.gd) en una hoja
# rotulada de dos columnas, para mandarla al movil.
#   python tools/maravillas_hoja_juego.py <carpeta de fotos> <salida.jpg>
import glob
import os
import sys

from PIL import Image, ImageDraw, ImageFont

ROTULOS = {
    "1_lejos_6km": "A 6 km", "2_aire_2km": "Desde el aire, a 2,5 km", "3_media": "Media distancia",
    "4_cerca": "Cerca", "5_suelo": "A ras de suelo", "6_atardecer": "Atardecer",
    "7_atardecer_lado": "Atardecer, de lado", "6_noche": "De noche", "7_noche_suelo": "De noche, a ras de suelo",
    "6_erupcion": "En erupción", "7_erupcion_3km": "En erupción, a 3 km",
}


def main():
    carpeta, salida = sys.argv[1], sys.argv[2]
    try:
        fuente = ImageFont.truetype("C:/Windows/Fonts/segoeuib.ttf", 26)
    except OSError:
        fuente = ImageFont.load_default()
    ims = []
    for ruta in sorted(glob.glob(os.path.join(carpeta, "[0-9]_*.png"))):
        im = Image.open(ruta).convert("RGB").resize((960, 540))
        clave = os.path.splitext(os.path.basename(ruta))[0]
        txt = ROTULOS.get(clave, clave)
        dr = ImageDraw.Draw(im)
        dr.rectangle((0, 0, dr.textlength(txt, font=fuente) + 24, 40), fill=(15, 15, 18))
        dr.text((12, 5), txt, font=fuente, fill=(240, 240, 240))
        ims.append(im)
    hoja = Image.new("RGB", (1920, 540 * ((len(ims) + 1) // 2)), (15, 15, 18))
    for i, im in enumerate(ims):
        hoja.paste(im, ((i % 2) * 960, (i // 2) * 540))
    hoja.save(salida, quality=86)
    print(salida, len(ims))


main()
