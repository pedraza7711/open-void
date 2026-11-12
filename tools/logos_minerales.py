# LOGOS DE LOS MINERALES: el emblema que llevan las cajas de mineral refinado.
#
#   python "E:/naves mmo/tools/logos_minerales.py"
#
# Salen a client/assets/cajas/logos/<id>.png (512 px, fondo transparente). Los
# pega CajasModelos.gd en las cuatro caras y en la tapa de cada caja
# caja_M_mineral.glb, sobre los paneles oscuros que deja para eso
# tools/blender_cajas_carga.py. Tienen que leerse de lejos y en la penumbra de
# la bodega: un hexagono del color del mineral, un simbolo distinto para cada
# uno y la abreviatura. Los colores son los de CajasModelos.COLOR_REFINADO.

import math
import os
from PIL import Image, ImageDraw, ImageFont

SALIDA = r"E:\naves mmo\client\assets\cajas\logos"
FUENTE = r"C:\Windows\Fonts\bahnschrift.ttf"
N = 512
K = 4                       # supermuestreo para que los bordes salgan suaves
S = N * K

MINERALES = {
    "feldespato": ("FELD", (255, 176, 58)),
    "corindon": ("CORI", (60, 230, 190)),
    "agua_pesada": ("AGUA", (90, 160, 255)),
    "piroxeno": ("PIRO", (205, 105, 255)),
    # Los del mar (server/yacimientos.js, POR_PROFUNDIDAD).
    "salmuera": ("SALM", (255, 178, 214)),
    "cristal_abisal": ("CRIS", (66, 242, 173)),
    "clatrato_de_gas": ("CLAT", (255, 128, 66)),
}


def hexagono(cx, cy, r, giro=math.pi / 6):
    return [(cx + r * math.cos(giro + i * math.pi / 3), cy + r * math.sin(giro + i * math.pi / 3)) for i in range(6)]


def rombo(cx, cy, w, h):
    return [(cx, cy - h / 2), (cx + w / 2, cy), (cx, cy + h / 2), (cx - w / 2, cy)]


def oscuro(c, f):
    return tuple(int(v * f) for v in c) + (255,)


def simbolo(d, id, c, cx, cy, u):
    """El dibujo de cada mineral, centrado en (cx, cy); u = unidad de tamaño."""
    claro = c + (255,)
    medio = oscuro(c, 0.62)
    if id == "feldespato":
        # tres pepitas facetadas, como un monton de mineral
        for dx, dy, e in ((-0.55, 0.25, 0.8), (0.55, 0.25, 0.8), (0.0, -0.35, 1.0)):
            x, y = cx + dx * u, cy + dy * u
            w, h = 1.0 * u * e, 1.15 * u * e
            d.polygon(rombo(x, y, w, h), fill=claro)
            d.polygon([(x, y - h / 2), (x + w / 2, y), (x, y + h / 2), (x, y)], fill=medio)
    elif id == "corindon":
        # dos prismas de cristal, uno alto y otro corto
        for dx, alto, ancho in ((-0.38, 2.0, 0.62), (0.42, 1.45, 0.55)):
            x = cx + dx * u
            base = cy + 0.95 * u
            top = base - alto * u
            pico = top - 0.45 * u
            w = ancho * u
            d.polygon([(x - w / 2, base), (x - w / 2, top), (x, pico), (x + w / 2, top), (x + w / 2, base)], fill=claro)
            d.polygon([(x, base), (x, pico), (x + w / 2, top), (x + w / 2, base)], fill=medio)
    elif id == "agua_pesada":
        # una gota con dos atomos orbitando
        r = 0.78 * u
        gy = cy + 0.25 * u
        d.ellipse([cx - r, gy - r, cx + r, gy + r], fill=claro)
        d.polygon([(cx - r * 0.86, gy - r * 0.5), (cx, gy - 2.25 * r), (cx + r * 0.86, gy - r * 0.5)], fill=claro)
        d.ellipse([cx - r * 0.45, gy - r * 0.15, cx + r * 0.05, gy + r * 0.45], fill=medio)
        for ax, ay in ((-1.25, -0.55), (1.25, -0.55)):
            q = 0.26 * u
            px, py = cx + ax * u, cy + ay * u
            d.ellipse([px - q, py - q, px + q, py + q], fill=claro)
            d.line([(px, py), (cx + ax * 0.5 * u, cy + (ay + 0.35) * u)], fill=claro, width=int(0.09 * u))
    elif id == "piroxeno":
        # piramide de cristal con destellos (el mineral raro)
        top = cy - 1.25 * u
        base = cy + 0.95 * u
        d.polygon([(cx, top), (cx + 1.05 * u, base), (cx - 1.05 * u, base)], fill=claro)
        d.polygon([(cx, top), (cx + 1.05 * u, base), (cx + 0.15 * u, base)], fill=medio)
        for ang in (-150, -110, -70, -30):
            a = math.radians(ang)
            r0, r1 = 1.35 * u, 1.65 * u
            d.line([(cx + r0 * math.cos(a), cy - 0.25 * u + r0 * math.sin(a)),
                    (cx + r1 * math.cos(a), cy - 0.25 * u + r1 * math.sin(a))], fill=claro, width=int(0.13 * u))


    elif id == "salmuera":
        # cubos de sal sobre una ola
        for dx, dy, e in ((-0.6, 0.05, 0.75), (0.55, 0.15, 0.6), (0.0, -0.55, 0.85)):
            x, y, w = cx + dx * u, cy + dy * u, 0.9 * u * e
            d.rectangle([x - w / 2, y - w / 2, x + w / 2, y + w / 2], fill=claro)
            d.polygon([(x + w / 2, y - w / 2), (x + w / 2, y + w / 2), (x - w / 2, y + w / 2)], fill=medio)
        pts = [(cx - 1.4 * u + i * 0.07 * u, cy + 0.95 * u + math.sin(i * 0.35) * 0.18 * u) for i in range(41)]
        d.line(pts, fill=claro, width=int(0.14 * u))
    elif id == "cristal_abisal":
        # un racimo de agujas de cristal que crece del lecho
        base = cy + 0.95 * u
        for ang, largo, ancho in ((-28, 1.7, 0.42), (0, 2.15, 0.5), (26, 1.55, 0.4)):
            a = math.radians(ang - 90)
            x1, y1 = cx + math.cos(a) * largo * u, base + math.sin(a) * largo * u
            nx, ny = -math.sin(a) * ancho * u / 2, math.cos(a) * ancho * u / 2
            d.polygon([(cx - nx, base - ny), (cx + nx, base + ny), (x1, y1)], fill=claro)
            d.polygon([(cx, base), (cx + nx, base + ny), (x1, y1)], fill=medio)
        d.line([(cx - 1.2 * u, base), (cx + 1.2 * u, base)], fill=claro, width=int(0.12 * u))
    elif id == "clatrato_de_gas":
        # un cubo de hielo con una llama encima: el hielo que arde
        w = 1.25 * u
        y0 = cy + 0.3 * u
        d.rectangle([cx - w / 2, y0, cx + w / 2, y0 + w * 0.75], fill=claro)
        d.rectangle([cx, y0, cx + w / 2, y0 + w * 0.75], fill=medio)
        d.polygon([(cx - 0.5 * u, y0 - 0.05 * u), (cx - 0.35 * u, y0 - 0.9 * u), (cx - 0.05 * u, y0 - 0.55 * u),
                   (cx + 0.05 * u, y0 - 1.45 * u), (cx + 0.3 * u, y0 - 0.7 * u), (cx + 0.5 * u, y0 - 0.05 * u)], fill=claro)


def logo(id, abrev, color):
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    c = S / 2
    # hexagono: borde del color del mineral, relleno oscuro
    d.polygon(hexagono(c, c, S * 0.49), fill=color + (255,))
    d.polygon(hexagono(c, c, S * 0.44), fill=(14, 16, 20, 255))
    d.polygon(hexagono(c, c, S * 0.405), outline=oscuro(color, 0.55), width=int(S * 0.008))
    simbolo(d, id, color, c, c - S * 0.075, S * 0.15)
    f = ImageFont.truetype(FUENTE, int(S * 0.125))
    f.set_variation_by_name("Bold")
    caja = d.textbbox((0, 0), abrev, font=f)
    w = caja[2] - caja[0]
    d.text((c - w / 2 - caja[0], c + S * 0.17 - caja[1]), abrev, font=f, fill=color + (255,))
    return im.resize((N, N), Image.LANCZOS)


def main():
    os.makedirs(SALIDA, exist_ok=True)
    for id, (abrev, color) in MINERALES.items():
        logo(id, abrev, color).save(os.path.join(SALIDA, id + ".png"))
        print("logo", id)


main()
