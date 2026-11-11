# Kit cv_ (construccion de vivienda): las piezas con las que el jugador levanta su
# casa a mano (server/vivienda_obra.js, server/catalogo_vivienda.json).
#
#     E:/BLENDER/blender.exe -b --python tools/blender_vivienda_kit.py
#
# o dentro de Blender (MCP): exec(open(RUTA, encoding="utf-8").read()).
#
# Reutiliza material() y Pieza de blender_decoracion.py, como blender_casas.py.
# Cada pieza sale en los tres acabados del catalogo (madera = biocompuesto,
# piedra, metal): cv_<pieza>_<acabado>.glb en client/assets/vivienda/. La hoja de
# la puerta va aparte (cv_hoja_<acabado>) para que el juego la abra.
#
# MEDIDAS (las de la rejilla del servidor): celda de 3 x 3 m, pisos de 3 m, paredes
# de 0,2 de grueso, suelos de 0,15 por debajo del nivel.
#
# CONVENCION: el exportador pasa (x, y, z) de Blender a (x, z, -y) de Godot. El
# FRENTE de una pieza (-z de Godot) es +y aqui. Origenes:
#   suelo, tejado, columna   centro de la celda, al nivel del suelo.
#   escalera                 centro de su primera celda; sube hacia +y y llega
#                            al piso de arriba al final de la segunda celda.
#   paredes, barandilla      centro del borde: corren a lo largo de x.
#   libres                   centro de su base.

import bpy
import math
import os

_ruta_base = r"E:\naves mmo\tools\blender_decoracion.py"
_texto = open(_ruta_base, encoding="utf-8").read()
_corte = _texto.index("# id, funcion, nombre, categoria")
_espacio = {}
exec(_texto[:_corte], _espacio)
material = _espacio["material"]
Pieza = _espacio["Pieza"]

SALIDA = r"E:\naves mmo\client\assets\vivienda"
os.makedirs(SALIDA, exist_ok=True)

C = 3.0            # celda
H = 3.0            # piso
G = 0.2            # grosor de pared
S = 0.15           # grosor de suelo
L = C / 2 + G / 2 - 0.001   # media pared a lo largo: se cruza en las esquinas sin enrasar
PUERTA_A, PUERTA_H = 1.2, 2.2
VEN_A, VEN_Z0, VEN_Z1 = 1.4, 0.9, 2.1

# Colores por acabado: pared, zocalo/estructura, suelo, tejado; rugosidad y metal.
ACABADOS = {
    "madera": dict(pared=(0.42, 0.29, 0.18), base=(0.24, 0.16, 0.10), suelo=(0.48, 0.34, 0.21),
                   techo=(0.32, 0.17, 0.11), rug=0.75, metal=0.0),
    "piedra": dict(pared=(0.60, 0.56, 0.49), base=(0.38, 0.36, 0.33), suelo=(0.52, 0.50, 0.46),
                   techo=(0.34, 0.29, 0.27), rug=0.9, metal=0.0),
    "metal": dict(pared=(0.44, 0.49, 0.54), base=(0.22, 0.25, 0.29), suelo=(0.36, 0.38, 0.41),
                  techo=(0.28, 0.31, 0.36), rug=0.45, metal=0.65),
}

VIDRIO = material("cv_vidrio", (0.55, 0.75, 0.88), 0.05, 0.0, (0.30, 0.50, 0.70), 0.6, 0.35)
LUZ = material("cv_luz", (1.0, 0.85, 0.6), 0.4, 0.0, (1.0, 0.78, 0.5), 6.0)
PLANTA = material("cv_planta", (0.16, 0.36, 0.12), 0.8)
TIERRA = material("cv_tierra", (0.20, 0.13, 0.08), 0.95)
LONA = material("cv_lona", (0.62, 0.22, 0.14), 0.85)
HERRAJE = material("cv_herraje", (0.15, 0.15, 0.16), 0.35, 0.9)


def ab(p, x0, x1, y0, y1, z0, z1, mi):
    if x1 - x0 < 1e-6 or y1 - y0 < 1e-6 or z1 - z0 < 1e-6:
        return
    p.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0),
            (x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], mi)


def recorta(u0, u1, z0, z1, huecos):
    """Rectangulos que cubren [u0,u1]x[z0,z1] menos los huecos (u0,u1,z0,z1)."""
    cortes = sorted(set([u0, u1] + [c for h in huecos for c in (max(h[0], u0), min(h[1], u1))]))
    out = []
    for a, b in zip(cortes, cortes[1:]):
        if b - a < 1e-6:
            continue
        en = [h for h in huecos if h[0] <= a + 1e-9 and h[1] >= b - 1e-9]
        zc = z0
        for h in sorted(en, key=lambda h: h[2]):
            if h[2] > zc:
                out.append((a, b, zc, h[2]))
            zc = max(zc, h[3])
        if z1 > zc:
            out.append((a, b, zc, z1))
    return out


def muro(p, huecos, alto, PARED, BASE):
    """Pared a lo largo de x con huecos, y su zocalo por las dos caras."""
    for (a, b, c, d) in recorta(-L, L, 0.0, alto, huecos):
        ab(p, a, b, -G / 2, G / 2, c, d, PARED)
    for (a, b, c, d) in recorta(-L, L, 0.0, min(0.14, alto), huecos):
        ab(p, a, b, -G / 2 - 0.012, G / 2 + 0.012, c, d, BASE)


def marco(p, h, mi, w=0.08, f=0.03):
    a, b, c, d = h
    for s in (-1, 1):
        y0, y1 = sorted((s * G / 2, s * (G / 2 + f)))
        if c > 0.01:
            ab(p, a - w, b + w, y0, y1, c - w, c, mi)
        ab(p, a - w, b + w, y0, y1, d, d + w, mi)
        ab(p, a - w, a, y0, y1, c, d, mi)
        ab(p, b, b + w, y0, y1, c, d, mi)


def pieza(nombre, ac):
    k = ACABADOS[ac]
    ms = [material("cv_%s_pared" % ac, k["pared"], k["rug"], k["metal"]),
          material("cv_%s_base" % ac, k["base"], k["rug"], k["metal"]),
          material("cv_%s_suelo" % ac, k["suelo"], k["rug"], k["metal"]),
          material("cv_%s_techo" % ac, k["techo"], k["rug"], k["metal"] * 0.5),
          VIDRIO, LUZ, PLANTA, TIERRA, LONA, HERRAJE]
    return Pieza(ms)


PARED, BASE, SUELO, TECHO, VD, LZ, PL, TI, LO, HE = range(10)


def suelo(p):
    ab(p, -C / 2, C / 2, -C / 2, C / 2, -S, -0.02, BASE)
    ab(p, -C / 2 + 0.01, C / 2 - 0.01, -C / 2 + 0.01, C / 2 - 0.01, -0.02, 0.0, SUELO)
    # Juntas: cuatro listones finos que marcan la celda desde arriba.
    for s in (-1, 1):
        ab(p, -C / 2, C / 2, s * C / 2 - 0.03, s * C / 2 + 0.03, -0.02, 0.001, BASE)
        ab(p, s * C / 2 - 0.03, s * C / 2 + 0.03, -C / 2, C / 2, -0.02, 0.001, BASE)


def techo_inclinado(p):
    z0, z1, g, v = 0.0, 1.5, 0.12, 0.25
    y0, y1 = -C / 2 - v, C / 2
    # Faldon: sube de y0 a y1.
    p.hexa([(-C / 2 - 0.05, y0, z0 - 0.05), (C / 2 + 0.05, y0, z0 - 0.05), (C / 2 + 0.05, y1, z1 - g),
            (-C / 2 - 0.05, y1, z1 - g),
            (-C / 2 - 0.05, y0, z0 + g - 0.05), (C / 2 + 0.05, y0, z0 + g - 0.05), (C / 2 + 0.05, y1, z1),
            (-C / 2 - 0.05, y1, z1)], TECHO)
    # Hastiales a los lados, para cerrar el triangulo por debajo.
    for s in (-1, 1):
        x0, x1 = sorted((s * (C / 2 - 0.0), s * (C / 2 - G)))
        p.hexa([(x0, -C / 2, 0.0), (x1, -C / 2, 0.0), (x1, C / 2, 0.0), (x0, C / 2, 0.0),
                (x0, -C / 2, 0.0 + 0.001), (x1, -C / 2, 0.001), (x1, C / 2, z1 - g), (x0, C / 2, z1 - g)], PARED)
    # Tejas: listones horizontales sobre el faldon.
    n = 7
    for i in range(n):
        t = (i + 0.5) / n
        y = y0 + (y1 - y0) * t
        z = z0 - 0.05 + g + (z1 - z0 + 0.05 - g) * t
        ab(p, -C / 2 - 0.05, C / 2 + 0.05, y - 0.04, y + 0.04, z, z + 0.035, BASE)


def escalera(p):
    n = 16
    paso = 2 * C / n
    sube = H / n
    ancho = 1.8
    for k in range(n):
        y0 = -C / 2 + k * paso
        ab(p, -ancho / 2, ancho / 2, y0, y0 + paso + 0.02, 0.0 if k == 0 else (k * sube - 0.06), (k + 1) * sube, SUELO)
    # Zancas: vigas inclinadas a los dos lados.
    for s in (-1, 1):
        x0, x1 = sorted((s * ancho / 2, s * (ancho / 2 + 0.1)))
        p.hexa([(x0, -C / 2, 0.0), (x1, -C / 2, 0.0), (x1, 1.5 * C, H - 0.25), (x0, 1.5 * C, H - 0.25),
                (x0, -C / 2, 0.35), (x1, -C / 2, 0.35), (x1, 1.5 * C, H + 0.05), (x0, 1.5 * C, H + 0.05)], BASE)
        # Pasamanos con dos postes.
        for t in (0.15, 0.85):
            y = -C / 2 + 2 * C * t
            z = H * t
            p.caja(s * (ancho / 2 + 0.05), y, z, 0.05, 0.05, 0.95, HE)
        p.tubo((s * (ancho / 2 + 0.05), -C / 2 + 2 * C * 0.1, H * 0.1 + 0.95),
               (s * (ancho / 2 + 0.05), -C / 2 + 2 * C * 0.9, H * 0.9 + 0.95), 0.03, 0.03, HE)


def columna(p):
    p.caja(0, 0, 0.0, 0.46, 0.46, 0.2, BASE)
    p.caja(0, 0, 0.2, 0.36, 0.36, H - 0.4, PARED)
    p.caja(0, 0, H - 0.2, 0.46, 0.46, 0.2, BASE)


def pared(p):
    muro(p, [], H, PARED, BASE)


def pared_puerta(p):
    h = (-PUERTA_A / 2, PUERTA_A / 2, 0.0, PUERTA_H)
    muro(p, [h], H, PARED, BASE)
    marco(p, h, BASE)


def hoja(p):
    """La puerta en si: gira sobre su bisagra, en x = 0; cerrada llena el hueco hacia +x."""
    a = PUERTA_A - 0.02
    ab(p, 0.0, a, -0.03, 0.03, 0.01, PUERTA_H - 0.01, BASE)
    for s in (-1, 1):
        y0, y1 = sorted((s * 0.03, s * 0.045))
        ab(p, 0.12, a - 0.12, y0, y1, 1.25, 2.05, PARED)
        ab(p, 0.12, a - 0.12, y0, y1, 0.15, 1.05, PARED)
        p.caja(a - 0.12, s * 0.07, 1.0, 0.12, 0.05, 0.04, HE)


def pared_ventana(p):
    h = (-VEN_A / 2, VEN_A / 2, VEN_Z0, VEN_Z1)
    muro(p, [h], H, PARED, BASE)
    ab(p, h[0], h[1], -0.012, 0.012, h[2], h[3], VD)
    marco(p, h, BASE)
    # Parteluz.
    ab(p, -0.03, 0.03, -0.03, 0.03, h[2], h[3], BASE)


def media_pared(p):
    muro(p, [], 1.2, PARED, BASE)
    ab(p, -L - 0.03, L + 0.03, -G / 2 - 0.04, G / 2 + 0.04, 1.2, 1.26, BASE)


def barandilla(p):
    for x in (-C / 2 + 0.05, 0.0, C / 2 - 0.05):
        p.caja(x, 0, 0.0, 0.07, 0.07, 1.0, BASE)
    ab(p, -C / 2, C / 2, -0.04, 0.04, 0.94, 1.0, BASE)
    ab(p, -C / 2, C / 2, -0.02, 0.02, 0.5, 0.54, HE)


def viga(p):
    ab(p, -1.5, 1.5, -0.125, 0.125, 2.7, 3.0, BASE)
    for x in (-1.2, 1.2):
        ab(p, x - 0.06, x + 0.06, -0.13, 0.13, 2.74, 2.96, HE)


def puntal(p):
    p.caja(0, 0, 0.0, 0.25, 0.25, 3.0, BASE)
    p.caja(0, 0, 0.0, 0.32, 0.32, 0.12, PARED)


def toldo(p):
    # Lona inclinada: alta atras (y = -0,75), baja delante.
    p.hexa([(-1.5, -0.75, 2.56), (1.5, -0.75, 2.56), (1.5, 0.75, 2.2), (-1.5, 0.75, 2.2),
            (-1.5, -0.75, 2.6), (1.5, -0.75, 2.6), (1.5, 0.75, 2.24), (-1.5, 0.75, 2.24)], LO)
    ab(p, -1.5, 1.5, -0.8, -0.7, 2.5, 2.62, BASE)
    for x in (-1.45, 1.45):
        p.tubo((x, -0.75, 2.55), (x, 0.72, 2.22), 0.02, 0.02, HE)


def farol(p):
    p.caja(0, 0, 0.0, 0.3, 0.3, 0.12, BASE)
    p.cil(0, 0, 0.12, 0.05, 0.04, 2.0, HE, lados=8)
    p.caja(0, 0, 2.05, 0.26, 0.26, 0.06, HE)
    p.caja(0, 0, 2.11, 0.2, 0.2, 0.22, LZ)
    p.cil(0, 0, 2.33, 0.18, 0.02, 0.07, HE, lados=4)


def valla(p):
    for x in (-0.95, 0.0, 0.95):
        p.caja(x, 0, 0.0, 0.1, 0.1, 1.0, BASE)
    for z in (0.3, 0.75):
        ab(p, -1.0, 1.0, -0.04, 0.04, z, z + 0.12, PARED)


def jardinera(p):
    ab(p, -0.8, 0.8, -0.3, 0.3, 0.0, 0.5, PARED)
    ab(p, -0.82, 0.82, -0.32, 0.32, 0.45, 0.52, BASE)
    ab(p, -0.74, 0.74, -0.24, 0.24, 0.5, 0.48 + 0.04, TI)
    for i, x in enumerate((-0.5, -0.15, 0.2, 0.52)):
        p.esfera(x, (-0.06 if i % 2 else 0.07), 0.62, 0.17 + 0.03 * (i % 2), PL, lados=8, anillos=5, achat=0.9)


PIEZAS = {
    "suelo": suelo, "techo_inclinado": techo_inclinado, "escalera": escalera, "columna": columna,
    "pared": pared, "pared_puerta": pared_puerta, "pared_ventana": pared_ventana,
    "media_pared": media_pared, "barandilla": barandilla,
    "viga": viga, "puntal": puntal, "toldo": toldo, "farol": farol, "valla": valla, "jardinera": jardinera,
    "hoja": hoja,
}


def exporta(ob, ruta):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True)


# Escena limpia: solo lo que se genera aqui.
for o in list(bpy.data.objects):
    if o.name.startswith("cv_"):
        bpy.data.objects.remove(o, do_unlink=True)

hechas = []
for ac in ACABADOS:
    for k, (id_, f) in enumerate(PIEZAS.items()):
        p = pieza(id_, ac)
        f(p)
        nombre = "cv_%s_%s" % (id_, ac)
        ob = p.objeto(nombre)
        exporta(ob, os.path.join(SALIDA, nombre + ".glb"))
        # Muestra en el visor: una fila por acabado.
        ob.location = (k * 4.5, list(ACABADOS).index(ac) * 9.0, 0.0)
        hechas.append(nombre)

result = {"n": len(hechas), "salida": SALIDA}
print("[KIT cv_] exportadas %d piezas en %s" % (len(hechas), SALIDA))
