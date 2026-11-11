# KIT DE INTERIORES DE LOS PUEBLOS TEMPLADOS: las piezas (prefijo pti_) con que server/interiores.js
# amuebla, de una semilla, la cantina y la tienda de cada pueblo templado (las salas huecas de pt_cantina
# y pt_tienda de blender_pueblo_templado_kit.py). Mismo sistema que el kit pbi_ del desierto
# (tools/blender_pueblo_interior_kit.py): decorador @pieza(nombre, enganche, tenible), piezas a escala 1
# para estirar, neutros para teñir. Se exportan a client/assets/pueblo_templado/pti_<pieza>.glb y se
# mezclan en el kit.json de esa carpeta (y server/pueblo_templado_kit.json).
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_interior_templado_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_interior"]()           # o ns["genera_interior"](["pti_sofa", ...]) / ns["construye_interior"]([...])
#   En segundo plano:
#     "E:/BLENDER/blender.exe" -b --factory-startup --python tools/blender_pueblo_interior_templado_kit.py -- [piezas,separadas,por,comas]
#
# EL ESTILO (cuatro laminas del usuario, 16/10/2026): cabañas de TABLAS ANCHAS de madera calida (miel,
# nogal, cedro), algun lienzo de PANELES BLANCOS con remaches, porticos y marcos de COLOR (naranja),
# CHIMENEA de piedra clara con campana y repisa, ESTUFA de hierro, sofas y sillones grises de formas
# gruesas con COJINES naranjas, mesa baja con mantel y tazas, alfombras de triangulos, LAMPARA colgante
# de jaula con la bombilla vista, apliques de capsula, TIRA DE LUZ calida en el techo, baldas con plantas,
# mapas y cuadros de montañas, y VENTANALES con vistas (geodesico, rectangular de esquinas cortadas,
# ojo de buey) a un cañon con riscos, pinos y puentes colgantes.
#
# COORDENADAS: ejes de Godot y metros, como el kit pbi_. ENGANCHE:
#   suelo   origen en el centro de su huella, a ras del suelo de la sala (el generador la pone en y = SUELO)
#   pared   origen en la cara de la pared, a ras de suelo; la pieza sale hacia -Z (hacia la sala)
#   techo   origen en el techo (y = 0 es el techo) y cuelga hacia -Y
# TEÑIDO: las piezas de TEÑIBLES van en neutros (tn_1, tn_2, tn_3, tn_osc) y el cliente multiplica el
# color de vertice por el de la paleta (madera de las paredes, paneles, tapiceria, telas, acento).
# ANCLAS: luz [x, y, z, r, g, b, alcance], tele [x, y, z, ancho, alto].

import bpy
import bmesh
import json
import math
import os
import random
import sys

_g = globals()
_g.setdefault("SOLO_CONSTRUIR", False)
_solo = _g["SOLO_CONSTRUIR"]
_T = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_templado_kit.py", encoding="utf-8").read(), _T)
_D = _T["_D"]
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
botellas = _D["botellas"]
barril = _D["barril"]
caja_madera = _D["caja_madera"]
cartel_neon = _D["cartel_neon"]
COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
SALIDA = _T["SALIDA"]
SERVIDOR = _T["SERVIDOR"]
_D["SALIDA"] = SALIDA
PI = math.pi

MT.update({
    # neutros para teñir (el tinte da el color): tablas, paneles, tapiceria, telas
    "tn_1": material("pt_tn_1", (0.95, 0.95, 0.95), 0.9),
    "tn_2": material("pt_tn_2", (0.83, 0.83, 0.83), 0.9),
    "tn_3": material("pt_tn_3", (0.70, 0.70, 0.70), 0.9),
    "tn_osc": material("pt_tn_osc", (0.36, 0.36, 0.36), 0.95),
    # madera y piedra de los muebles
    "miel": material("pt_miel", (0.66, 0.40, 0.19), 0.8),
    "nogal": material("pt_nogal", (0.36, 0.21, 0.11), 0.85),
    "piedra_ch": material("pt_piedra_ch", (0.74, 0.72, 0.68), 0.95),
    "piedra_ch_osc": material("pt_piedra_ch_osc", (0.52, 0.50, 0.48), 0.95),
    "hollin": material("pt_hollin", (0.08, 0.07, 0.07), 1.0),
    "hierro": material("pt_hierro", (0.13, 0.13, 0.14), 0.6, 0.6),
    "laton": material("pt_laton", (0.78, 0.56, 0.24), 0.35, 0.85),
    "blanco_mueble": material("pt_blanco_mueble", (0.84, 0.83, 0.80), 0.6),
    "gris_tela": material("pt_gris_tela", (0.55, 0.55, 0.54), 0.95),
    "naranja": material("pt_naranja", (0.88, 0.42, 0.10), 0.85),
    "papel": material("pt_papel", (0.82, 0.74, 0.56), 0.95),
    "papel_osc": material("pt_papel_osc", (0.45, 0.36, 0.25), 0.95),
    "lienzo": material("pt_lienzo", (0.80, 0.72, 0.62), 0.95),
    "taza": material("pt_taza", (0.70, 0.70, 0.70), 0.5),
    "rojo": material("pt_rojo", (0.70, 0.12, 0.08), 0.6),
    # lo que brilla (va en su propio material)
    "fuego": material("pt_fuego", (1.0, 0.55, 0.15), 0.5, 0.0, (1.0, 0.45, 0.10), 7.0),
    "brasa": material("pt_brasa", (1.0, 0.25, 0.05), 0.5, 0.0, (1.0, 0.22, 0.04), 4.0),
    "bombilla": material("pt_bombilla", (1.0, 0.86, 0.6), 0.4, 0.0, (1.0, 0.78, 0.48), 6.0),
    "tira_led": material("pt_tira_led", (1.0, 0.75, 0.42), 0.4, 0.0, (1.0, 0.68, 0.32), 5.0),
    # la vista de los ventanales (de dia, con su propia luz para que no la apaguen las de dentro)
    "v_cielo": material("pt_v_cielo", (0.98, 0.84, 0.64), 0.9, 0.0, (0.98, 0.80, 0.58), 0.45),
    "v_cielo_alto": material("pt_v_cielo_alto", (0.72, 0.78, 0.82), 0.9, 0.0, (0.62, 0.70, 0.78), 0.4),
    "v_monte": material("pt_v_monte", (0.80, 0.64, 0.52), 0.9, 0.0, (0.80, 0.62, 0.48), 0.32),
    "v_risco": material("pt_v_risco", (0.80, 0.62, 0.44), 0.9, 0.0, (0.78, 0.58, 0.40), 0.26),
    "v_risco_osc": material("pt_v_risco_osc", (0.55, 0.40, 0.30), 0.9, 0.0, (0.55, 0.38, 0.27), 0.2),
    "v_pino": material("pt_v_pino", (0.30, 0.38, 0.22), 0.9, 0.0, (0.28, 0.36, 0.20), 0.2),
    "v_madera": material("pt_v_madera", (0.42, 0.28, 0.17), 0.9, 0.0, (0.40, 0.26, 0.15), 0.2),
    "v_rio": material("pt_v_rio", (0.55, 0.75, 0.82), 0.9, 0.0, (0.55, 0.75, 0.82), 0.4),
})
UNIDOS.update({
    "tn_1": (1.0, 0.25), "tn_2": (1.0, 0.25), "tn_3": (1.0, 0.25), "tn_osc": (1.0, 0.2),
    "miel": (0.95, 0.3), "nogal": (1.0, 0.25), "piedra_ch": (0.8, 0.45), "piedra_ch_osc": (0.85, 0.45),
    "hollin": (1.0, 0.1), "hierro": (1.0, 0.2), "laton": (0.9, 0.1), "blanco_mueble": (0.78, 0.2),
    "gris_tela": (0.9, 0.15), "naranja": (0.85, 0.15), "papel": (0.85, 0.2), "papel_osc": (0.9, 0.2),
    "lienzo": (0.85, 0.15), "taza": (0.85, 0.1), "rojo": (0.9, 0.1),
})

SUELO = 0.075
ENGANCHE = {}
TEÑIBLES = []
PIEZAS_INT = []


def pieza(nombre, enganche, tenible=False):
    def deco(fn):
        def hace():
            ENGANCHE[nombre] = enganche
            if tenible and nombre not in TEÑIBLES:
                TEÑIBLES.append(nombre)
            return fn()
        hace.nombre = nombre
        PIEZAS_INT.append((nombre, hace))
        return hace
    return deco


# ============================================================ ayudas

def aro(g, ext, inn, z0, z1, k):
    """Marco entre dos contornos (x, y) con el mismo numero de puntos, de z0 a z1."""
    n = len(ext)
    for j in range(n):
        j2 = (j + 1) % n
        (xa, ya), (xb, yb) = ext[j], ext[j2]
        (xc, yc), (xd, yd) = inn[j], inn[j2]
        g.hexa([(xa, ya, z0), (xb, yb, z0), (xd, yd, z0), (xc, yc, z0),
                (xa, ya, z1), (xb, yb, z1), (xd, yd, z1), (xc, yc, z1)], k)


def poligono_reg(cx, cy, r, n, a0=0.0, sy=1.0):
    return [(cx + math.cos(a0 + 2 * PI * i / n) * r, cy + math.sin(a0 + 2 * PI * i / n) * r * sy) for i in range(n)]


def a_rect(pts, cx, cy, hw, hh):
    """Cada punto del contorno, llevado en su direccion desde el centro hasta el rectangulo (para tapar
    las esquinas de la vista con un marco que llega al borde)."""
    out = []
    for (x, y) in pts:
        dx, dy = x - cx, y - cy
        s = min(hw / abs(dx) if abs(dx) > 1e-6 else 1e9, hh / abs(dy) if abs(dy) > 1e-6 else 1e9)
        out.append((cx + dx * s, cy + dy * s))
    return out


def barra_cuadrada(g, p0, p1, r, k):
    g.tubo(p0, p1, r, k, lados=4)


def tablas_h(g, x0, x1, y0, y1, z0, z1, n, a, ks=("tn_1", "tn_2", "tn_3"), junta="tn_osc", juntas=0.5):
    """n tablas horizontales en la cara z0 (mira a -Z), con su junta oscura detras y testas sueltas."""
    g.caja(x0, x1, y0, y1, z1 - 0.008, z1, junta)
    h = (y1 - y0) / n
    for j in range(n):
        ya, yb = y0 + j * h + 0.006, y0 + (j + 1) * h - 0.006
        k = a.choice(ks)
        sale = a.uniform(0.0, 0.006)
        if a.random() < juntas:
            xc = a.uniform(x0 + 0.2 * (x1 - x0), x1 - 0.2 * (x1 - x0))
            g.caja(x0, xc - 0.004, ya, yb, z0 - sale, z1 - 0.008, k)
            g.caja(xc + 0.004, x1, ya, yb, z0 - a.uniform(0.0, 0.006), z1 - 0.008, a.choice(ks))
        else:
            g.caja(x0, x1, ya, yb, z0 - sale, z1 - 0.008, k)
        # el canto de arriba un pelo comido (se ve la tabla)
        g.caja(x0, x1, yb - 0.012, yb, z0 - sale + 0.006, z0 - sale + 0.012, junta)


def taza(g, x, y, z, k="taza", giro=0.0):
    g.cil(x, y, z, 0.045, 0.04, 0.095, k, lados=8)
    g.cil(x, y + 0.085, z, 0.035, 0.035, 0.008, "nogal", lados=8)
    hx, hz = math.cos(giro) * 0.06, math.sin(giro) * 0.06
    g.tubo((x + hx * 0.7, y + 0.025, z + hz * 0.7), (x + hx, y + 0.05, z + hz), 0.012, k, lados=4)
    g.tubo((x + hx, y + 0.05, z + hz), (x + hx * 0.7, y + 0.075, z + hz * 0.7), 0.012, k, lados=4)


def maceta(g, x, y, z, r=0.12, h=0.2, hojas=6, alto=0.4, a=None, k="barro_cocido", colgante=False):
    a = a or g.azar
    g.cil(x, y, z, r * 0.78, r, h, k, lados=8)
    g.cil(x, y + h, z, r * 1.05, r * 1.05, 0.03, k, lados=8)
    g.cil(x, y + h + 0.005, z, r * 0.92, r * 0.92, 0.02, "tierra", lados=8)
    for i in range(hojas):
        an = i * 2 * PI / hojas + a.uniform(-0.3, 0.3)
        if colgante:
            # tallos que caen por el borde con hojas sueltas
            px, pz = x + math.cos(an) * r, z + math.sin(an) * r
            largo = a.uniform(0.25, 0.6)
            g.tubo((x, y + h + 0.05, z), (px, y + h + 0.02, pz), 0.008, "hoja", lados=3)
            g.tubo((px, y + h + 0.02, pz), (px + math.cos(an) * 0.05, y + h - largo, pz + math.sin(an) * 0.05), 0.006, "hoja", lados=3)
            for f in range(4):
                yy = y + h - largo * (f + 0.5) / 4
                g.esfera(px + math.cos(an) * 0.03 * f / 3, yy, pz + math.sin(an) * 0.03 * f / 3, 0.035,
                         a.choice(("hoja", "hoja_clara", "fruta_a")), lados=4, anillos=2, achat=0.5)
        else:
            inc = a.uniform(0.15, 0.45)
            px, pz = x + math.cos(an) * alto * inc, z + math.sin(an) * alto * inc
            g.tubo((x + math.cos(an) * 0.02, y + h, z + math.sin(an) * 0.02), (px, y + h + alto * a.uniform(0.7, 1.0), pz),
                   0.04, a.choice(("hoja", "hoja_clara")), lados=3, r1=0.004)


def objeto_liso(g, nombre, huella, alto):
    """Como g.objeto, pero SIN bisel: las piezas que el generador pone en losetas (tablas de la pared,
    suelo, techo). Con el bisel de 8 mm de objeto_blando cada borde de loseta se veia como una junta y
    la pared parecia de ladrillo y el suelo de baldosa."""
    pz = g.p
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(pz.v, [], [f[0] for f in pz.f])
    for m in pz.mats:
        me.materials.append(m)
    for pol, (_, mi) in zip(me.polygons, pz.f):
        pol.material_index = mi
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    for pol in me.polygons:
        pol.use_smooth = False
    _D["_une_materiales"](me, pz.mats)
    ob = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(ob)
    COLISIONES[nombre] = g.cajas
    ANCLAS[nombre] = g.anclas
    HUELLAS[nombre] = [round(huella[0], 2), round(huella[1], 2)]
    ALTURAS[nombre] = round(alto, 2)
    return ob


# ============================================================ estructura (se estiran)

@pieza("pti_tablas", "pared", True)
def _tablas():
    """Un metro de pared de tablas anchas (3 por metro de alto), con juntas y testas. Se estira."""
    g = G(901)
    # pocas testas: con muchas, la pared de losetas parece de ladrillo
    tablas_h(g, -0.5, 0.5, 0.0, 1.0, -0.035, 0.0, 3, g.azar, ks=("tn_1", "tn_2", "tn_1", "tn_3"), juntas=0.15)
    return objeto_liso(g, "pti_tablas", (1.0, 0.035), 1.0)


@pieza("pti_panel", "pared", True)
def _panel():
    """Panel blanco de chapa con remaches (laminas 3 y 4). 1 x 1 m, se estira."""
    g = G(902)
    g.caja(-0.5, 0.5, 0.0, 1.0, -0.02, 0.0, "tn_3")
    g.prisma(-0.47, 0.47, -0.035, -0.02, 0.03, 0.97, "tn_1", dentro=0.0)
    g.hexa([(-0.47, 0.03, -0.035), (0.47, 0.03, -0.035), (0.47, 0.97, -0.035), (-0.47, 0.97, -0.035),
            (-0.43, 0.07, -0.05), (0.43, 0.07, -0.05), (0.43, 0.93, -0.05), (-0.43, 0.93, -0.05)], "tn_1")
    for (x, y) in ((-0.41, 0.09), (0.41, 0.09), (-0.41, 0.91), (0.41, 0.91)):
        g.cil(x, y - 0.012, -0.05, 0.016, 0.016, 0.024, "tn_osc", lados=6)
        g.caja(x - 0.014, x + 0.014, y - 0.014, y + 0.014, -0.058, -0.05, "tn_osc")
    return g.objeto("pti_panel", (1.0, 0.06), 1.0, bisel=0.0)


@pieza("pti_rejilla", "pared")
def _rejilla():
    """Rejilla de ventilacion de los paneles (lamina 3)."""
    g = G(903)
    g.caja(-0.3, 0.3, 0.0, 0.3, -0.06, -0.045, "blanco_mueble")
    for j in range(6):
        y = 0.04 + j * 0.042
        g.hexa([(-0.25, y, -0.065), (0.25, y, -0.065), (0.25, y + 0.022, -0.065), (-0.25, y + 0.022, -0.065),
                (-0.25, y, -0.05), (0.25, y, -0.05), (0.25, y + 0.03, -0.05), (-0.25, y + 0.03, -0.05)], "hierro")
    return g.objeto("pti_rejilla", (0.6, 0.07), 0.3, bisel=0.0)


@pieza("pti_zocalo", "pared")
def _zocalo():
    g = G(904)
    g.caja(-0.5, 0.5, 0.0, 0.14, -0.04, 0.0, "nogal")
    g.hexa([(-0.5, 0.14, -0.04), (0.5, 0.14, -0.04), (0.5, 0.14, 0.0), (-0.5, 0.14, 0.0),
            (-0.5, 0.17, -0.02), (0.5, 0.17, -0.02), (0.5, 0.17, 0.0), (-0.5, 0.17, 0.0)], "nogal")
    return g.objeto("pti_zocalo", (1.0, 0.04), 0.17, bisel=0.0)


@pieza("pti_cielo", "techo")
def _cielo():
    """Dos metros de techo de tablas claras con sus juntas (se estira poco)."""
    g = G(905)
    a = g.azar
    g.caja(-1.0, 1.0, -0.012, 0.0, -1.0, 1.0, "tabla_osc")
    for j in range(9):
        z0 = -1.0 + j * (2.0 / 9)
        z1 = z0 + 2.0 / 9 - 0.012
        xc = a.uniform(-0.6, 0.6)
        for (xa, xb) in ((-1.0, xc - 0.004), (xc + 0.004, 1.0)):
            g.caja(xa, xb, -0.035 - a.uniform(0, 0.006), -0.012, z0 + 0.006, z1, a.choice(("tabla_clara", "tabla_clara", "miel")))
    return objeto_liso(g, "pti_cielo", (2.0, 2.0), 0.04)


@pieza("pti_viga", "techo")
def _viga():
    g = G(906)
    g.hexa([(-0.5, -0.0, -0.11), (0.5, 0.0, -0.11), (0.5, 0.0, 0.11), (-0.5, 0.0, 0.11),
            (-0.5, -0.24, -0.09), (0.5, -0.24, -0.09), (0.5, -0.24, 0.09), (-0.5, -0.24, 0.09)], "tabla_osc")
    g.caja(-0.5, 0.5, -0.27, -0.24, -0.07, 0.07, "tabla_osc")
    return g.objeto("pti_viga", (1.0, 0.22), 0.27, bisel=0.0)


@pieza("pti_tira_led", "techo")
def _tira_led():
    """Tira de luz calida del techo (lamina 2): canal blanco y la luz mirando a la sala. Se estira en x."""
    g = G(907)
    g.caja(-0.5, 0.5, -0.12, 0.0, -0.09, 0.09, "blanco_mueble")
    g.caja(-0.5, 0.5, -0.125, -0.12, -0.05, 0.05, "tira_led")
    g.caja(-0.5, 0.5, -0.1, -0.02, -0.095, -0.09, "tira_led")
    g.caja(-0.5, 0.5, -0.1, -0.02, 0.09, 0.095, "tira_led")
    return g.objeto("pti_tira_led", (1.0, 0.19), 0.13, bisel=0.0)


@pieza("pti_poste", "pared", True)
def _poste():
    """Poste de un portico de color contra la pared (lamina 4): 0,3 de ancho, se estira en alto."""
    g = G(908)
    g.caja(-0.16, 0.16, 0.0, 1.0, -0.22, 0.0, "tn_1")
    g.caja(-0.12, 0.12, 0.0, 1.0, -0.235, -0.22, "tn_2")
    return g.objeto("pti_poste", (0.32, 0.24), 1.0, bisel=0.0)


@pieza("pti_dintel", "techo", True)
def _dintel():
    """El travesaño de un portico, de pared a pared (se estira en x)."""
    g = G(909)
    g.caja(-0.5, 0.5, -0.3, 0.0, -0.16, 0.16, "tn_1")
    g.caja(-0.5, 0.5, -0.315, -0.3, -0.12, 0.12, "tn_2")
    return g.objeto("pti_dintel", (1.0, 0.32), 0.32, bisel=0.0)


@pieza("pti_cartela", "pared", True)
def _cartela():
    """La esquina achaflanada del portico (entre poste y travesaño): arriba, contra la pared."""
    g = G(910)
    g.hexa([(-0.16, 0.0, -0.22), (0.16, 0.0, -0.22), (0.16, 0.0, 0.0), (-0.16, 0.0, 0.0),
            (-0.16, 0.55, -0.75), (0.16, 0.55, -0.75), (0.16, 0.55, 0.0), (-0.16, 0.55, 0.0)], "tn_1")
    return g.objeto("pti_cartela", (0.32, 0.75), 0.55, bisel=0.0)


# ============================================================ suelos (parches de 1 x 1 m)

def _base_suelo(g):
    g.caja(-0.5, 0.5, 0.0, 0.05, -0.5, 0.5, "tabla_osc")


@pieza("pti_suelo_tablas", "suelo")
def _suelo_tablas():
    g = G(911)
    a = g.azar
    _base_suelo(g)
    # tablas enteras de lado a lado (con testas en cada una, el parche de 1 m parecia una baldosa)
    for j in range(5):
        z0 = -0.5 + j * 0.2
        g.caja(-0.5, 0.5, 0.05, SUELO - a.uniform(0.0, 0.003), z0 + 0.005, z0 + 0.195, a.choice(("miel", "tabla", "miel", "tabla")))
    return objeto_liso(g, "pti_suelo_tablas", (1.0, 1.0), SUELO)


@pieza("pti_suelo_ancho", "suelo")
def _suelo_ancho():
    g = G(912)
    a = g.azar
    _base_suelo(g)
    for j in range(3):
        z0 = -0.5 + j * (1.0 / 3)
        g.caja(-0.5, 0.5, 0.05, SUELO - a.uniform(0.0, 0.003), z0 + 0.005, z0 + 1.0 / 3 - 0.005, a.choice(("tabla", "nogal", "tabla")))
        for x in (-0.3, 0.3):
            g.cil(x, SUELO - 0.002, z0 + 1.0 / 6, 0.008, 0.008, 0.004, "hierro", lados=4)
    return objeto_liso(g, "pti_suelo_ancho", (1.0, 1.0), SUELO)


@pieza("pti_suelo_damero", "suelo")
def _suelo_damero():
    """Parquet en damero: cuatro cuadros de tres tablillas, alternando la direccion."""
    g = G(913)
    a = g.azar
    _base_suelo(g)
    for i in range(2):
        for j in range(2):
            x0, z0 = -0.5 + i * 0.5, -0.5 + j * 0.5
            for t in range(3):
                k = a.choice(("miel", "tabla_clara")) if (i + j) % 2 == 0 else a.choice(("tabla", "miel"))
                if (i + j) % 2 == 0:
                    g.caja(x0 + 0.006, x0 + 0.494, 0.05, SUELO, z0 + t / 6 + 0.005, z0 + (t + 1) / 6 - 0.005, k)
                else:
                    g.caja(x0 + t / 6 + 0.005, x0 + (t + 1) / 6 - 0.005, 0.05, SUELO, z0 + 0.006, z0 + 0.494, k)
    return objeto_liso(g, "pti_suelo_damero", (1.0, 1.0), SUELO)


# ============================================================ ventanas y ventanales con vistas

@pieza("pti_ventana", "pared")
def _ventana():
    """La cara de dentro de una ventana de la fachada (1 x 1 m, se estira): marco de tablas, cruceta y
    alfeizar. Por ella se ve la calle encendida (cristal esmerilado calido)."""
    g = G(921)
    g.caja(-0.58, 0.58, -0.1, 1.1, -0.05, 0.0, "tabla_clara")
    g.caja(-0.5, 0.5, 0.0, 1.0, -0.055, -0.04, "v_cielo")
    g.caja(-0.025, 0.025, 0.0, 1.0, -0.08, -0.05, "tabla_osc")
    g.caja(-0.5, 0.5, 0.47, 0.53, -0.08, -0.05, "tabla_osc")
    g.caja(-0.65, 0.65, -0.16, -0.06, -0.2, 0.0, "miel")
    return g.objeto("pti_ventana", (1.3, 0.2), 1.1, bisel=0.0)


def vista(g, x0, x1, y0, y1, zf, semilla, rio=False):
    """Un cañon de dia visto por un ventanal: cielo, sierras lejanas, dos riscos con pinos, puentes
    colgantes de tablas entre ellos y casas colgadas. Todo en capas de zf (fondo) hacia la sala."""
    a = random.Random(semilla)
    w, h = x1 - x0, y1 - y0
    # cielo: abajo calido, arriba pálido
    g.caja(x0, x1, y0, y0 + h * 0.55, zf, zf + 0.01, "v_cielo")
    g.caja(x0, x1, y0 + h * 0.55, y1, zf, zf + 0.01, "v_cielo_alto")
    # sierras lejanas (triangulos)
    zm = zf - 0.03
    x = x0
    while x < x1 - 0.05:
        ancho = min(a.uniform(0.5, 1.2) * w * 0.3, x1 - x)
        alto = a.uniform(0.15, 0.32) * h
        base = y0 + h * a.uniform(0.25, 0.35)
        g.placa([(x, base), (x + ancho, base), (x + ancho * a.uniform(0.35, 0.65), base + alto)], zm, zm - 0.01, "v_monte")
        x += ancho * 0.6
    g.caja(x0, x1, y0, y0 + h * 0.3, zm - 0.012, zm - 0.002, "v_monte")
    # el fondo del cañon (y el rio)
    if rio:
        g.placa([(x0 + w * 0.35, y0), (x0 + w * 0.6, y0), (x0 + w * 0.52, y0 + h * 0.3), (x0 + w * 0.47, y0 + h * 0.3)], zm - 0.03, zm - 0.035, "v_rio")
    # dos riscos, uno a cada lado, facetados
    zr = zf - 0.1
    for lado in (-1, 1):
        borde = x0 if lado < 0 else x1
        ancho = w * a.uniform(0.28, 0.38)
        cima = y0 + h * a.uniform(0.6, 0.85)
        dentro = borde - lado * ancho
        pts = [(borde, y0), (dentro + lado * 0.05 * w, y0), (dentro, y0 + h * 0.35), (dentro + lado * 0.04 * w, cima - h * 0.1),
               (borde - lado * ancho * 0.4, cima), (borde, cima + h * 0.05)]
        if lado > 0:
            pts = pts[::-1]
        # placa convexa a trozos: un abanico desde la base del borde
        for j in range(1, len(pts) - 1):
            g.placa([pts[0], pts[j], pts[j + 1]] if lado < 0 else [pts[0], pts[j], pts[j + 1]], zr, zr - 0.02,
                    "v_risco" if j % 2 else "v_risco_osc")
        # estratos y sombras
        for e in range(4):
            yy = y0 + h * (0.15 + e * 0.15)
            xa = borde - lado * ancho * a.uniform(0.5, 0.9)
            g.caja(min(borde, xa), max(borde, xa), yy, yy + h * 0.02, zr - 0.026, zr - 0.02, "v_risco_osc")
        # pinos en la cima
        for p in range(a.randint(2, 4)):
            px = borde - lado * ancho * a.uniform(0.15, 0.7)
            ph = h * a.uniform(0.08, 0.15)
            py = cima - h * 0.02
            for c in range(3):
                yb = py + ph * c * 0.28
                ra = ph * (0.3 - c * 0.07)
                g.placa([(px - ra, yb), (px + ra, yb), (px, yb + ph * 0.5)], zr - 0.03 - p * 0.004, zr - 0.035 - p * 0.004, "v_pino")
        # una casa colgada en el risco (lamina 1 y 2)
        hx = borde - lado * ancho * a.uniform(0.3, 0.6)
        hy = y0 + h * a.uniform(0.35, 0.55)
        g.caja(hx - w * 0.04, hx + w * 0.04, hy, hy + h * 0.07, zr - 0.04, zr - 0.03, "v_madera")
        g.placa([(hx - w * 0.05, hy + h * 0.07), (hx + w * 0.05, hy + h * 0.07), (hx, hy + h * 0.1)], zr - 0.045, zr - 0.035, "v_risco_osc")
        g.caja(hx - w * 0.012, hx + w * 0.012, hy + h * 0.02, hy + h * 0.045, zr - 0.046, zr - 0.04, "v_cielo")
    # puentes colgantes de tablas (catenaria a tramos, con barandilla)
    zp = zf - 0.07
    for b in range(a.randint(2, 3)):
        yb = y0 + h * (0.38 + b * 0.18 + a.uniform(-0.04, 0.04))
        n = 10
        flecha = h * 0.04
        prev = None
        for i in range(n + 1):
            t = i / n
            xx = x0 + w * t
            yy = yb - math.sin(t * PI) * flecha
            if prev:
                g.tubo((prev[0], prev[1], zp), (xx, yy, zp), 0.012, "v_madera", lados=4)
                g.tubo((prev[0], prev[1] + h * 0.05, zp), (xx, yy + h * 0.05, zp), 0.005, "v_madera", lados=3)
            g.tubo((xx, yy, zp), (xx, yy + h * 0.05, zp), 0.004, "v_madera", lados=3)
            prev = (xx, yy)
    return


def caja_ventanal(g, x0, x1, y0, y1, fondo, k="tabla_osc"):
    """El cajon del ventanal: lo que sale de la pared hacia la sala, forrado de tablas por dentro."""
    g.caja(x0 - 0.06, x0, y0, y1, -fondo, 0.0, k)
    g.caja(x1, x1 + 0.06, y0, y1, -fondo, 0.0, k)
    g.caja(x0 - 0.06, x1 + 0.06, y1, y1 + 0.06, -fondo, 0.0, k)
    g.caja(x0 - 0.06, x1 + 0.06, y0 - 0.06, y0, -fondo, 0.0, k)


@pieza("pti_ventanal_geo", "pared")
def _ventanal_geo():
    """Ventanal geodesico de doce lados (lamina 1), de 2,6 m, del suelo a casi el techo."""
    g = G(922)
    R, cx, cy = 1.3, 0.0, 1.75
    F = 0.42
    hw = hh = R + 0.12
    vista(g, cx - hw, cx + hw, cy - hh, cy + hh, -0.02, 922)
    caja_ventanal(g, cx - hw, cx + hw, cy - hh, cy + hh, F)
    inn = poligono_reg(cx, cy, R, 12, PI / 4)
    ext = a_rect(inn, cx, cy, hw, hh)
    aro(g, ext, inn, -F + 0.04, -F, "tabla")
    # el aro del cristal
    inn2 = poligono_reg(cx, cy, R - 0.1, 12, PI / 4)
    aro(g, inn, inn2, -F + 0.035, -F - 0.02, "tabla_osc")
    # la celosia: hexagono interior, radios y triangulos
    hexa_in = poligono_reg(cx, cy, R * 0.52, 6, PI / 4 + PI / 12)
    zc = -F + 0.01
    for i in range(12):
        p = inn2[i]
        q = hexa_in[(i // 2) % 6]
        q2 = hexa_in[((i + 1) // 2) % 6]
        barra_cuadrada(g, (p[0], p[1], zc), (q[0], q[1], zc), 0.03, "tabla_osc")
        if q2 != q:
            barra_cuadrada(g, (p[0], p[1], zc), (q2[0], q2[1], zc), 0.03, "tabla_osc")
    for i in range(6):
        p, q = hexa_in[i], hexa_in[(i + 1) % 6]
        barra_cuadrada(g, (p[0], p[1], zc), (q[0], q[1], zc), 0.03, "tabla_osc")
        if i % 2 == 0:
            barra_cuadrada(g, (p[0], p[1], zc), (cx, cy, zc), 0.03, "tabla_osc")
    # alfeizar con cojin para sentarse a mirar
    g.caja(cx - 1.0, cx + 1.0, cy - hh - 0.08, cy - hh + 0.02, -F - 0.3, 0.0, "miel")
    g.ancla("luz", cx, cy, -1.1, 1.0, 0.85, 0.66, 6.5)
    g.solido(cx - hw - 0.06, cx + hw + 0.06, 0.0, cy - hh + 0.02, -F - 0.3, 0.0)
    return g.objeto("pti_ventanal_geo", (2.0 * hw + 0.12, F + 0.3), cy + hh + 0.06, bisel=0.0)


@pieza("pti_ventanal", "pared")
def _ventanal():
    """Ventanal ancho de esquinas cortadas con montantes (laminas 2 y 4), de 3,2 x 1,7 m."""
    g = G(923)
    w, h, cy = 3.2, 1.7, 1.75
    F = 0.38
    x0, x1, y0, y1 = -w / 2, w / 2, cy - h / 2, cy + h / 2
    vista(g, x0, x1, y0, y1, -0.02, 923, rio=True)
    caja_ventanal(g, x0, x1, y0, y1, F)
    c = 0.38
    inn = [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]
    ext = [(x0, y0), (x1, y0), (x1, y0), (x1, y1), (x1, y1), (x0, y1), (x0, y1), (x0, y0)]
    # el marco con las esquinas cortadas: tramos rectos y triangulos de las esquinas
    for (pa, pb, pc) in (((x0, y0), (x0 + c, y0), (x0, y0 + c)), ((x1, y0), (x1, y0 + c), (x1 - c, y0)),
                         ((x1, y1), (x1 - c, y1), (x1, y1 - c)), ((x0, y1), (x0, y1 - c), (x0 + c, y1))):
        g.placa([pa, pb, pc], -F + 0.04, -F, "tabla")
    aro(g, [(x0 - 0.02, y0 - 0.02), (x1 + 0.02, y0 - 0.02), (x1 + 0.02, y1 + 0.02), (x0 - 0.02, y1 + 0.02)],
        [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -F + 0.04, -F, "tabla")
    inn2 = [(x0 + c + 0.06, y0 + 0.08), (x1 - c - 0.06, y0 + 0.08), (x1 - 0.08, y0 + c + 0.06), (x1 - 0.08, y1 - c - 0.06),
            (x1 - c - 0.06, y1 - 0.08), (x0 + c + 0.06, y1 - 0.08), (x0 + 0.08, y1 - c - 0.06), (x0 + 0.08, y0 + c + 0.06)]
    aro(g, inn, inn2, -F + 0.035, -F - 0.03, "hierro")
    zc = -F + 0.01
    for xm in (-w / 6, w / 6):
        barra_cuadrada(g, (xm, y0 + 0.05, zc), (xm, y1 - 0.05, zc), 0.035, "hierro")
    yt = y0 + h * 0.7
    barra_cuadrada(g, (x0 + 0.05, yt, zc), (x1 - 0.05, yt, zc), 0.03, "hierro")
    for (xa, xb) in ((x0 + 0.05, -w / 6), (w / 6, x1 - 0.05)):
        barra_cuadrada(g, (xa, yt, zc), ((xa + xb) / 2, y1 - 0.06, zc), 0.025, "hierro")
        barra_cuadrada(g, ((xa + xb) / 2, y1 - 0.06, zc), (xb, yt, zc), 0.025, "hierro")
    # repisa baja
    g.caja(x0 - 0.1, x1 + 0.1, y0 - 0.1, y0, -F - 0.12, 0.0, "miel")
    g.ancla("luz", 0.0, cy, -1.1, 1.0, 0.85, 0.66, 6.5)
    return g.objeto("pti_ventanal", (w + 0.32, F + 0.12), y1 + 0.06, bisel=0.0)


@pieza("pti_ojo_buey", "pared")
def _ojo_buey():
    """Ventana redonda (lamina 3) de 1,1 m con su repisa y hojas secas."""
    g = G(924)
    R, cx, cy = 0.55, 0.0, 1.6
    F = 0.3
    hw = hh = R + 0.1
    vista(g, cx - hw, cx + hw, cy - hh, cy + hh, -0.02, 924)
    caja_ventanal(g, cx - hw, cx + hw, cy - hh, cy + hh, F)
    inn = poligono_reg(cx, cy, R, 16, PI / 4)
    ext = a_rect(inn, cx, cy, hw, hh)
    aro(g, ext, inn, -F + 0.03, -F, "tabla")
    inn2 = poligono_reg(cx, cy, R - 0.09, 16, PI / 4)
    aro(g, inn, inn2, -F + 0.03, -F - 0.04, "hierro")
    g.caja(cx - 0.75, cx + 0.75, cy - hh - 0.12, cy - hh - 0.06, -F - 0.12, 0.0, "miel")
    for (x, kk) in ((-0.5, "naranja"), (0.35, "fruta_a"), (0.55, "lona_roja")):
        g.placa([(x, -F - 0.02), (x + 0.06, -F - 0.08), (x + 0.12, -F - 0.03), (x + 0.05, -F + 0.02)],
                cy - hh - 0.06, cy - hh - 0.055, kk)
    return g.objeto("pti_ojo_buey", (2 * hw + 0.12, F + 0.12), cy + hh + 0.06, bisel=0.0)


# ============================================================ la barra

def _barra_cuerpo(g):
    a = g.azar
    g.caja(-0.5, 0.5, 0.0, 0.97, -0.58, -0.05, "nogal")
    # el frente de tablas verticales
    for i in range(6):
        x = -0.5 + i / 6
        g.caja(x + 0.004, x + 1 / 6 - 0.004, 0.08, 0.92, -0.61 - a.uniform(0, 0.006), -0.58, a.choice(("miel", "tabla", "miel")))
    g.caja(-0.5, 0.5, 0.0, 0.08, -0.6, -0.05, "nogal")
    # tablero grueso con el canto en chaflan
    g.hexa([(-0.5, 0.97, -0.72), (0.5, 0.97, -0.72), (0.5, 0.97, 0.04), (-0.5, 0.97, 0.04),
            (-0.5, 1.07, -0.75), (0.5, 1.07, -0.75), (0.5, 1.07, 0.04), (-0.5, 1.07, 0.04)], "miel")
    # reposapies de laton
    g.tubo((-0.5, 0.2, -0.72), (0.5, 0.2, -0.72), 0.025, "laton", lados=6)
    g.tubo((0.0, 0.2, -0.72), (0.0, 0.2, -0.6), 0.015, "laton", lados=4)
    # balda del camarero
    g.caja(-0.48, 0.48, 0.72, 0.76, -0.04, 0.15, "nogal")
    g.solido(-0.5, 0.5, 0.0, 1.07, -0.75, 0.04)


@pieza("pti_barra", "suelo")
def _barra():
    """Un metro de barra de madera (el cliente en -Z, el camarero detras)."""
    g = G(931)
    _barra_cuerpo(g)
    taza(g, 0.22, 1.07, -0.45, "miel", 0.5)
    return g.objeto("pti_barra", (1.0, 0.8), 1.07, bisel=0.0)


@pieza("pti_barra_grifos", "suelo")
def _barra_grifos():
    g = G(932)
    _barra_cuerpo(g)
    g.caja(-0.3, 0.3, 1.07, 1.09, -0.45, -0.15, "hierro")
    g.cil(0.0, 1.07, -0.12, 0.06, 0.06, 0.38, "laton", lados=8)
    for x in (-0.18, 0.0, 0.18):
        g.tubo((x, 1.38, -0.12), (x, 1.38, -0.3), 0.02, "laton", lados=6)
        g.tubo((x, 1.38, -0.3), (x, 1.3, -0.3), 0.015, "laton", lados=4)
        g.cil(x, 1.4, -0.14, 0.022, 0.03, 0.16, "nogal", lados=6)
    g.tubo((-0.2, 1.38, -0.12), (0.2, 1.38, -0.12), 0.03, "laton", lados=6)
    taza(g, -0.35, 1.07, -0.5, "taza", 1.0)
    return g.objeto("pti_barra_grifos", (1.0, 0.8), 1.56, bisel=0.0)


@pieza("pti_barra_caja", "suelo")
def _barra_caja():
    g = G(933)
    _barra_cuerpo(g)
    # caja registradora antigua de laton y madera
    g.hexa([(-0.22, 1.07, -0.3), (0.22, 1.07, -0.3), (0.22, 1.07, 0.0), (-0.22, 1.07, 0.0),
            (-0.22, 1.2, -0.2), (0.22, 1.2, -0.2), (0.22, 1.32, 0.0), (-0.22, 1.32, 0.0)], "laton")
    g.caja(-0.24, 0.24, 1.07, 1.13, -0.34, 0.02, "nogal")
    for i in range(3):
        for j in range(4):
            g.cil(-0.12 + j * 0.08, 1.2 + i * 0.035 - 0.08 * (2 - i) * 0.4, -0.22 + i * 0.07, 0.018, 0.018, 0.02, "blanco_mueble", lados=5)
    g.caja(-0.12, 0.12, 1.32, 1.42, -0.02, 0.02, "laton")
    g.caja(-0.1, 0.1, 1.34, 1.4, -0.025, -0.02, "papel")
    return g.objeto("pti_barra_caja", (1.0, 0.8), 1.42, bisel=0.0)


@pieza("pti_botellero", "pared")
def _botellero():
    """Botellero de pared de 2 m: mueble bajo de puertas, tres baldas de botellas con luz debajo,
    tazas colgadas y un tonel."""
    g = G(934)
    a = g.azar
    g.caja(-1.0, 1.0, 0.0, 0.92, -0.55, 0.0, "nogal")
    for x in (-0.75, -0.25, 0.25, 0.75):
        g.caja(x - 0.23, x + 0.23, 0.1, 0.85, -0.57, -0.55, "miel")
        g.caja(x + (0.17 if x < 0 else -0.19), x + (0.19 if x < 0 else -0.17), 0.45, 0.6, -0.6, -0.57, "laton")
    g.caja(-1.04, 1.04, 0.92, 0.98, -0.6, 0.0, "miel")
    tablas_h(g, -1.0, 1.0, 0.98, 2.9, -0.03, 0.0, 6, a, ks=("tabla", "tabla_osc", "nogal"), junta="hollin")
    for yb in (1.4, 1.85, 2.3):
        g.caja(-0.98, 0.98, yb - 0.045, yb, -0.3, -0.03, "miel")
        g.caja(-0.95, 0.95, yb - 0.055, yb - 0.045, -0.26, -0.24, "tira_led")
        botellas(g, -0.92, 0.92, yb, -0.16)
        for x in (-0.7, 0.7):
            g.hexa([(x - 0.02, yb - 0.045, -0.03), (x + 0.02, yb - 0.045, -0.03), (x + 0.02, yb - 0.045, -0.25), (x - 0.02, yb - 0.045, -0.25),
                    (x - 0.02, yb - 0.25, -0.03), (x + 0.02, yb - 0.25, -0.03), (x + 0.02, yb - 0.25, -0.05), (x - 0.02, yb - 0.25, -0.05)], "hierro")
    for x in (-1.0, 1.0):
        g.caja(x - 0.05, x + 0.05, 0.98, 2.85, -0.32, 0.0, "nogal")
    g.caja(-1.06, 1.06, 2.75, 2.88, -0.36, 0.0, "nogal")
    # tazas colgadas de ganchos bajo la balda de arriba
    for k in range(5):
        x = -0.6 + k * 0.3
        g.tubo((x, 2.25, -0.2), (x, 2.18, -0.2), 0.006, "laton", lados=3)
        taza(g, x, 2.04, -0.2, a.choice(("taza", "miel", "naranja")), 0.0)
    g.solido(-1.0, 1.0, 0.0, 2.88, -0.6, 0.0)
    return g.objeto("pti_botellero", (2.1, 0.6), 2.88, bisel=0.0)


@pieza("pti_tele", "pared")
def _tele():
    """La pantalla de las carreras en un marco de tablas, con dos altavoces de madera."""
    g = G(935)
    w, h, y = 3.4, 1.9, 2.3
    g.caja(-w / 2 - 0.16, w / 2 + 0.16, y - h / 2 - 0.16, y + h / 2 + 0.16, -0.1, 0.0, "nogal")
    g.caja(-w / 2 - 0.08, w / 2 + 0.08, y - h / 2 - 0.08, y + h / 2 + 0.08, -0.12, -0.1, "hierro")
    g.caja(-w / 2, w / 2, y - h / 2, y + h / 2, -0.13, -0.12, "pantalla")
    for s in (-1, 1):
        x = s * (w / 2 + 0.45)
        g.caja(x - 0.22, x + 0.22, y - 0.55, y + 0.25, -0.32, 0.0, "miel")
        g.cil(x, y - 0.3, -0.32, 0.12, 0.12, 0.0, "hierro", lados=10)
        g.caja(x - 0.12, x + 0.12, y - 0.42, y - 0.18, -0.33, -0.32, "hierro")
        g.caja(x - 0.06, x + 0.06, y + 0.02, y + 0.14, -0.33, -0.32, "hierro")
    g.ancla("tele", 0.0, y, -0.135, w, h)
    return g.objeto("pti_tele", (w + 1.4, 0.34), y + h / 2 + 0.16, bisel=0.0)


@pieza("pti_rotulo", "pared")
def _rotulo():
    """Cartel de tablas con una jarra de neon."""
    g = G(936)
    g.caja(-0.95, 0.95, -0.05, 0.85, -0.05, 0.0, "nogal")
    g.caja(-0.88, 0.88, 0.02, 0.78, -0.06, -0.05, "tabla_osc")
    cartel_neon(g, 0.0, 0.0, -0.06, 1.6, 0.75, "neon_naranja", copa=True)
    return g.objeto("pti_rotulo", (1.9, 0.2), 0.85, bisel=0.0)


# ============================================================ el fuego

@pieza("pti_chimenea", "pared")
def _chimenea():
    """Chimenea de piedra clara (lamina 1): hogar, boca con troncos y llamas, repisa de madera con velas,
    campana que se estrecha y tiro hasta el techo; atizadores al lado."""
    g = G(941)
    a = g.azar
    # el hogar y la base
    g.caja(-1.15, 1.15, 0.0, 0.16, -0.95, 0.0, "piedra_ch_osc")
    g.caja(-1.1, 1.1, 0.16, 0.19, -0.9, 0.0, "piedra_ch")
    # la boca (fondo de hollin) y su contorno de piedras
    g.caja(-0.55, 0.55, 0.19, 1.05, -0.3, 0.0, "hollin")
    g.caja(-0.95, -0.55, 0.19, 1.4, -0.6, 0.0, "piedra_ch")
    g.caja(0.55, 0.95, 0.19, 1.4, -0.6, 0.0, "piedra_ch")
    g.caja(-0.55, 0.55, 1.05, 1.4, -0.6, 0.0, "piedra_ch")
    g.caja(-0.55, 0.55, 0.19, 0.21, -0.6, -0.3, "hollin")
    for i in range(9):
        an = PI * i / 8
        x, y = math.cos(an) * 0.68, 0.45 + math.sin(an) * 0.7
        g.caja(x - 0.11, x + 0.11, y - 0.09, y + 0.09, -0.64, -0.58, a.choice(("piedra_ch", "piedra_ch_osc")))
    # troncos, brasas y llamas
    for (x0, x1, z) in ((-0.35, 0.3, -0.35), (-0.25, 0.38, -0.45), (-0.3, 0.2, -0.4)):
        g.tubo((x0, 0.27, z), (x1, 0.27 + (0.12 if z < -0.42 else 0.0), z), 0.06, "tabla_osc", lados=6)
    g.caja(-0.4, 0.4, 0.21, 0.25, -0.5, -0.3, "brasa")
    for (x, h, r) in ((-0.15, 0.45, 0.12), (0.08, 0.6, 0.14), (0.25, 0.38, 0.1), (-0.3, 0.3, 0.08)):
        g.hexa([(x - r, 0.3, -0.42), (x + r, 0.3, -0.42), (x + r * 0.6, 0.3, -0.32), (x - r * 0.6, 0.3, -0.32),
                (x - 0.01, 0.3 + h, -0.38), (x + 0.01, 0.3 + h, -0.38), (x + 0.01, 0.3 + h, -0.37), (x - 0.01, 0.3 + h, -0.37)], "fuego")
    # repisa
    g.caja(-1.2, 1.2, 1.4, 1.56, -0.72, 0.02, "miel")
    for (x, hv) in ((0.75, 0.22), (0.88, 0.15), (0.62, 0.12)):
        g.cil(x, 1.56, -0.4, 0.035, 0.035, hv, "blanco_mueble", lados=6)
        g.esfera(x, 1.56 + hv + 0.03, -0.4, 0.018, "bombilla", lados=4, anillos=2, achat=1.6)
    g.caja(-0.95, -0.55, 1.56, 1.86, -0.25, -0.2, "lienzo")
    g.caja(-0.93, -0.57, 1.58, 1.84, -0.255, -0.25, "v_monte")
    # campana y tiro (hasta 3,6: lo de mas queda dentro del techo)
    g.hexa([(-0.9, 1.56, -0.6), (0.9, 1.56, -0.6), (0.9, 1.56, 0.0), (-0.9, 1.56, 0.0),
            (-0.48, 2.5, -0.38), (0.48, 2.5, -0.38), (0.48, 2.5, 0.0), (-0.48, 2.5, 0.0)], "piedra_ch")
    g.caja(-0.48, 0.48, 2.5, 3.6, -0.38, 0.0, "piedra_ch")
    for (x, y) in ((-0.3, 1.85), (0.35, 2.1), (-0.15, 2.7), (0.25, 3.05), (-0.32, 3.3), (0.1, 2.35)):
        zf = -0.38 - (0.22 * max(0.0, 2.5 - y) / 0.94) - 0.005
        g.caja(x - 0.12, x + 0.12, y - 0.06, y + 0.06, zf - 0.04, zf + 0.02, "piedra_ch_osc")
    # atizadores
    g.cil(1.05, 0.19, -0.75, 0.1, 0.1, 0.03, "hierro", lados=6)
    g.tubo((1.05, 0.2, -0.75), (1.05, 0.95, -0.75), 0.012, "hierro", lados=4)
    for (dx, k) in ((-0.05, "rojo"), (0.0, "hierro"), (0.05, "rojo")):
        g.tubo((1.05 + dx, 0.22, -0.75), (1.05 + dx * 1.2, 0.85, -0.75), 0.01, "hierro", lados=4)
        g.cil(1.05 + dx * 1.2, 0.85, -0.75, 0.016, 0.016, 0.1, k, lados=5)
    g.ancla("luz", 0.0, 0.7, -0.95, 1.0, 0.5, 0.18, 7.5)
    g.solido(-1.15, 1.15, 0.0, 3.6, -0.95, 0.0)
    return g.objeto("pti_chimenea", (2.4, 0.95), 3.6, bisel=0.0)


@pieza("pti_estufa", "pared")
def _estufa():
    """Estufa de hierro de leña con el cristal encendido, sobre una losa, con su chapa de piedra en la
    pared, el tubo hasta el techo y una tetera encima."""
    g = G(942)
    a = g.azar
    g.caja(-0.65, 0.65, 0.0, 0.05, -1.1, 0.0, "piedra_ch_osc")
    for i in range(3):
        for j in range(5):
            x = -0.6 + i * 0.4 + (0.2 if j % 2 else 0.0)
            if x + 0.39 > 0.62:
                continue
            g.caja(x + 0.01, x + 0.39, 0.05 + j * 0.36 + 0.01, 0.05 + (j + 1) * 0.36 - 0.01, -0.04, 0.0, a.choice(("piedra_ch", "piedra_ch_osc")))
    z = -0.6
    for (x, zz) in ((-0.28, z - 0.25), (0.28, z - 0.25), (-0.28, z + 0.25), (0.28, z + 0.25)):
        g.cil(x, 0.05, zz, 0.03, 0.045, 0.2, "hierro", lados=6)
    g.caja(-0.36, 0.36, 0.25, 0.95, z - 0.32, z + 0.32, "hierro")
    g.caja(-0.4, 0.4, 0.95, 1.0, z - 0.36, z + 0.36, "hierro")
    g.caja(-0.24, 0.24, 0.38, 0.78, z - 0.335, z - 0.32, "hierro")
    g.caja(-0.18, 0.18, 0.43, 0.73, z - 0.34, z - 0.335, "fuego")
    g.tubo((0.28, 0.6, z - 0.34), (0.28, 0.6, z - 0.42), 0.015, "laton", lados=4)
    g.cil(0.0, 1.0, z + 0.1, 0.1, 0.1, 0.5, "hierro", lados=10)
    g.tubo((0.0, 1.5, z + 0.1), (0.0, 2.3, z + 0.1), 0.1, "hierro", lados=10)
    g.tubo((0.0, 2.3, z + 0.1), (0.0, 2.45, -0.15), 0.1, "hierro", lados=10)
    g.tubo((0.0, 2.45, -0.15), (0.0, 2.45, 0.0), 0.1, "hierro", lados=10)
    g.cil(0.0, 2.35, -0.05, 0.16, 0.16, 0.2, "hierro", lados=10)
    # tetera
    g.cil(-0.15, 1.0, z - 0.12, 0.12, 0.09, 0.16, "naranja", lados=10)
    g.cil(-0.15, 1.16, z - 0.12, 0.04, 0.04, 0.03, "hierro", lados=6)
    g.tubo((-0.27, 1.06, z - 0.12), (-0.36, 1.15, z - 0.12), 0.015, "naranja", lados=4)
    g.ancla("luz", 0.0, 0.6, -1.2, 1.0, 0.52, 0.2, 6.0)
    g.solido(-0.4, 0.4, 0.0, 1.5, z - 0.36, 0.0)
    return g.objeto("pti_estufa", (1.3, 1.1), 2.6, bisel=0.0)


@pieza("pti_lena", "suelo")
def _lena():
    g = G(943)
    a = g.azar
    for f in range(4):
        n = 5 - f
        for i in range(n):
            x = -0.45 + (i + f * 0.5) * 0.18
            y = 0.08 + f * 0.14
            l = a.uniform(0.38, 0.48)
            g.tubo((x, y, -l / 2), (x, y, l / 2), 0.075, a.choice(("tabla", "tabla_osc", "nogal")), lados=6)
            g.cil(x, y - 0.06, -l / 2 - 0.004, 0.06, 0.06, 0.0, "tabla_clara", lados=6)
    g.solido(-0.55, 0.55, 0.0, 0.6, -0.27, 0.27)
    return g.objeto("pti_lena", (1.1, 0.55), 0.6, bisel=0.0)


# ============================================================ estar: sofas, sillones, mesa baja, alfombras

def _sofa(g, L):
    """Sofa de formas gruesas (lamina 1): base, asientos, respaldo inclinado y brazos achaflanados.
    Mira a -Z (quien se sienta mira a -Z)."""
    hw = L / 2
    g.caja(-hw, hw, 0.08, 0.42, -0.45, 0.45, "tn_2")
    for x in (-hw + 0.08, hw - 0.08):
        for z in (-0.38, 0.38):
            g.caja(x - 0.04, x + 0.04, 0.0, 0.08, z - 0.04, z + 0.04, "tn_osc")
    n = 2 if L > 1.5 else 1
    w = (L - 0.44) / n
    for i in range(n):
        x0 = -hw + 0.22 + i * w
        g.hexa([(x0 + 0.01, 0.42, -0.47), (x0 + w - 0.01, 0.42, -0.47), (x0 + w - 0.01, 0.42, 0.22), (x0 + 0.01, 0.42, 0.22),
                (x0 + 0.03, 0.58, -0.45), (x0 + w - 0.03, 0.58, -0.45), (x0 + w - 0.03, 0.58, 0.22), (x0 + 0.03, 0.58, 0.22)], "tn_1")
        g.hexa([(x0 + 0.01, 0.42, 0.22), (x0 + w - 0.01, 0.42, 0.22), (x0 + w - 0.01, 0.42, 0.45), (x0 + 0.01, 0.42, 0.45),
                (x0 + 0.02, 0.95, 0.32), (x0 + w - 0.02, 0.95, 0.32), (x0 + w - 0.02, 0.95, 0.45), (x0 + 0.02, 0.95, 0.45)], "tn_2")
    for s in (-1, 1):
        xa, xb = (s * hw, s * (hw - 0.22))
        x0, x1 = min(xa, xb), max(xa, xb)
        g.hexa([(x0, 0.08, -0.47), (x1, 0.08, -0.47), (x1, 0.08, 0.45), (x0, 0.08, 0.45),
                (x0 + 0.02, 0.68, -0.44), (x1 - 0.02, 0.68, -0.44), (x1 - 0.02, 0.72, 0.45), (x0 + 0.02, 0.72, 0.45)], "tn_1")
        g.caja(x0 + 0.02, x1 - 0.02, 0.68, 0.71, -0.44, 0.3, "tn_3")
    g.solido(-hw, hw, 0.0, 0.72, -0.47, 0.45)


@pieza("pti_sofa", "suelo", True)
def _p_sofa():
    g = G(951)
    _sofa(g, 2.2)
    return g.objeto("pti_sofa", (2.2, 0.95), 0.95, bisel=0.0)


@pieza("pti_sillon", "suelo", True)
def _p_sillon():
    g = G(952)
    _sofa(g, 1.05)
    return g.objeto("pti_sillon", (1.05, 0.95), 0.95, bisel=0.0)


@pieza("pti_cojin", "suelo", True)
def _cojin():
    """Cojin facetado apoyado en un respaldo (inclinado hacia +Z): el generador lo pone en el asiento."""
    g = G(953)
    w, hh, t = 0.44, 0.42, 0.07
    inc = 0.18

    def p(x, y, z):
        return (x, y, z + y * inc)
    ext = [(-w / 2, 0.02), (w / 2, 0.0), (w / 2 - 0.02, hh), (-w / 2 + 0.02, hh - 0.02)]
    cen = (0.0, hh / 2)
    for j in range(4):
        (x0, y0), (x1, y1) = ext[j], ext[(j + 1) % 4]
        for s in (-1, 1):
            g.hexa([p(x0, y0, 0.0), p(x1, y1, 0.0), p(cen[0], cen[1], s * t), p(cen[0], cen[1], s * t),
                    p(x0, y0, 0.0), p(x1, y1, 0.0), p(cen[0] + 0.001, cen[1] + 0.001, s * t), p(cen[0] + 0.001, cen[1] + 0.001, s * t)],
                   "tn_1" if (j + (s > 0)) % 2 else "tn_2")
    return g.objeto("pti_cojin", (0.46, 0.25), 0.43, bisel=0.0)


@pieza("pti_mesa_centro", "suelo")
def _mesa_centro():
    """Mesa baja (lamina 1): tablero claro con estante, camino de mesa naranja, una manta doblada y tres tazas."""
    g = G(954)
    a = g.azar
    W, D = 1.3, 0.7
    g.hexa([(-W / 2, 0.36, -D / 2), (W / 2, 0.36, -D / 2), (W / 2, 0.36, D / 2), (-W / 2, 0.36, D / 2),
            (-W / 2 - 0.02, 0.44, -D / 2 - 0.02), (W / 2 + 0.02, 0.44, -D / 2 - 0.02), (W / 2 + 0.02, 0.44, D / 2 + 0.02), (-W / 2 - 0.02, 0.44, D / 2 + 0.02)], "blanco_mueble")
    for (xa, xb) in ((-W / 2, -W / 2 + 0.1), (W / 2 - 0.1, W / 2)):
        g.caja(xa, xb, 0.0, 0.36, -D / 2, D / 2, "blanco_mueble")
    g.caja(-W / 2 + 0.1, W / 2 - 0.1, 0.1, 0.14, -D / 2 + 0.03, D / 2 - 0.03, "miel")
    # camino de mesa naranja que cae por las dos testas
    g.caja(-W / 2 - 0.03, W / 2 + 0.03, 0.44, 0.45, -0.14, 0.14, "naranja")
    for (xa, xb) in ((-W / 2 - 0.03, -W / 2), (W / 2, W / 2 + 0.03)):
        g.caja(xa, xb, 0.25, 0.45, -0.14, 0.14, "naranja")
    # manta doblada que cae por un lado
    g.hexa([(-0.1, 0.45, -0.3), (0.35, 0.45, -0.3), (0.35, 0.45, 0.3), (-0.1, 0.45, 0.3),
            (-0.08, 0.5, -0.28), (0.33, 0.5, -0.28), (0.33, 0.5, 0.28), (-0.08, 0.5, 0.28)], "gris_tela")
    g.hexa([(0.0, 0.45, -D / 2 - 0.02), (0.3, 0.45, -D / 2 - 0.02), (0.3, 0.45, -0.3), (0.0, 0.45, -0.3),
            (0.02, 0.2, -D / 2 - 0.05), (0.28, 0.18, -D / 2 - 0.05), (0.28, 0.45, -D / 2 - 0.03), (0.02, 0.45, -D / 2 - 0.03)], "gris_tela")
    for (x, z) in ((-0.45, -0.15), (-0.32, 0.12), (0.45, 0.18)):
        taza(g, x, 0.45, z, "taza", a.uniform(0, 6.28))
    g.solido(-W / 2, W / 2, 0.0, 0.45, -D / 2, D / 2)
    return g.objeto("pti_mesa_centro", (W + 0.06, D + 0.1), 0.55, bisel=0.0)


@pieza("pti_alfombra", "suelo", True)
def _alfombra():
    """Alfombra de triangulos (lamina 2), 2,8 x 2 m."""
    g = G(955)
    a = g.azar
    W, D = 2.8, 2.0
    g.caja(-W / 2, W / 2, 0.0, 0.01, -D / 2, D / 2, "tn_osc")
    g.caja(-W / 2 + 0.08, W / 2 - 0.08, 0.01, 0.013, -D / 2 + 0.08, D / 2 - 0.08, "tn_1")
    nx, nz = 7, 5
    cw, cd = (W - 0.16) / nx, (D - 0.16) / nz
    for i in range(nx):
        for j in range(nz):
            x0, z0 = -W / 2 + 0.08 + i * cw, -D / 2 + 0.08 + j * cd
            q = a.random()
            if q < 0.35:
                continue
            k = "tn_3" if q < 0.75 else "tn_osc"
            if (i + j) % 2:
                tri = [(x0, z0), (x0 + cw, z0), (x0, z0 + cd)]
            else:
                tri = [(x0 + cw, z0), (x0 + cw, z0 + cd), (x0, z0 + cd)]
            g.poligono(tri[::-1], 0.013, 0.016, k)
    return g.objeto("pti_alfombra", (W, D), 0.02, bisel=0.0)


@pieza("pti_alfombra_b", "suelo", True)
def _alfombra_b():
    """Alfombra lisa con cenefa de rombos, 2,2 x 1,5 m."""
    g = G(956)
    W, D = 2.2, 1.5
    g.caja(-W / 2, W / 2, 0.0, 0.01, -D / 2, D / 2, "tn_1")
    for s in (-1, 1):
        g.caja(-W / 2 + 0.1, W / 2 - 0.1, 0.01, 0.013, s * (D / 2 - 0.14) - 0.04, s * (D / 2 - 0.14) + 0.04, "tn_osc")
        for k in range(9):
            x = -W / 2 + 0.25 + k * (W - 0.5) / 8
            zc = s * (D / 2 - 0.28)
            g.poligono([(x, zc - 0.07), (x + 0.07, zc), (x, zc + 0.07), (x - 0.07, zc)][::-1], 0.01, 0.014, "tn_3")
    return g.objeto("pti_alfombra_b", (W, D), 0.02, bisel=0.0)


# ============================================================ mesas y asientos

@pieza("pti_mesa", "suelo")
def _mesa():
    """Mesa de tablas para cuatro, con jarra, tazas y una vela."""
    g = G(961)
    a = g.azar
    W, D = 1.2, 0.85
    for i in range(4):
        z0 = -D / 2 + i * D / 4
        g.caja(-W / 2, W / 2, 0.72, 0.78, z0 + 0.004, z0 + D / 4 - 0.004, a.choice(("miel", "tabla_clara", "miel")))
    g.caja(-W / 2 + 0.06, W / 2 - 0.06, 0.66, 0.72, -D / 2 + 0.06, D / 2 - 0.06, "nogal")
    for x in (-W / 2 + 0.1, W / 2 - 0.1):
        for z in (-D / 2 + 0.1, D / 2 - 0.1):
            g.hexa([(x - 0.05, 0.0, z - 0.05), (x + 0.05, 0.0, z - 0.05), (x + 0.05, 0.0, z + 0.05), (x - 0.05, 0.0, z + 0.05),
                    (x - 0.045, 0.72, z - 0.045), (x + 0.045, 0.72, z - 0.045), (x + 0.045, 0.72, z + 0.045), (x - 0.045, 0.72, z + 0.045)], "nogal")
    g.caja(-W / 2 + 0.1, W / 2 - 0.1, 0.15, 0.19, -0.02, 0.02, "nogal")
    g.cil(0.1, 0.78, 0.05, 0.08, 0.07, 0.2, "taza", lados=8)
    g.tubo((0.18, 0.84, 0.05), (0.22, 0.92, 0.05), 0.012, "taza", lados=4)
    for (x, z) in ((-0.35, -0.2), (0.38, 0.22), (-0.3, 0.25)):
        taza(g, x, 0.78, z, a.choice(("miel", "taza", "naranja")), a.uniform(0, 6.28))
    g.cil(-0.05, 0.78, -0.15, 0.03, 0.03, 0.12, "blanco_mueble", lados=6)
    g.esfera(-0.05, 0.92, -0.15, 0.016, "bombilla", lados=4, anillos=2, achat=1.6)
    g.solido(-W / 2, W / 2, 0.0, 0.8, -D / 2, D / 2)
    return g.objeto("pti_mesa", (W, D), 0.95, bisel=0.0)


@pieza("pti_silla", "suelo")
def _silla():
    """Silla de madera con respaldo de tablillas (quien se sienta mira a -Z)."""
    g = G(962)
    g.caja(-0.22, 0.22, 0.44, 0.49, -0.22, 0.2, "miel")
    for x in (-0.18, 0.18):
        g.caja(x - 0.025, x + 0.025, 0.0, 0.44, -0.2, -0.15, "nogal")
        g.hexa([(x - 0.025, 0.0, 0.15), (x + 0.025, 0.0, 0.15), (x + 0.025, 0.0, 0.2), (x - 0.025, 0.0, 0.2),
                (x - 0.025, 0.98, 0.22), (x + 0.025, 0.98, 0.22), (x + 0.025, 0.98, 0.27), (x - 0.025, 0.98, 0.27)], "nogal")
    for y in (0.62, 0.76, 0.9):
        g.caja(-0.17, 0.17, y, y + 0.08, 0.17 + (y - 0.44) * 0.09, 0.2 + (y - 0.44) * 0.09, "miel")
    g.caja(-0.17, 0.17, 0.18, 0.21, -0.19, -0.16, "nogal")
    return g.objeto("pti_silla", (0.46, 0.5), 0.98, bisel=0.0)


@pieza("pti_taburete", "suelo")
def _taburete():
    """Taburete alto de barra: asiento redondo de madera, patas abiertas y aro de laton."""
    g = G(963)
    g.cil(0.0, 0.74, 0.0, 0.2, 0.19, 0.06, "miel", lados=10)
    for k in range(4):
        an = k * PI / 2 + PI / 4
        g.tubo((math.cos(an) * 0.12, 0.74, math.sin(an) * 0.12), (math.cos(an) * 0.2, 0.0, math.sin(an) * 0.2), 0.025, "nogal", lados=4)
    pts = [(math.cos(k * PI / 4) * 0.175, math.sin(k * PI / 4) * 0.175) for k in range(8)]
    for k in range(8):
        (x0, z0), (x1, z1) = pts[k], pts[(k + 1) % 8]
        g.tubo((x0, 0.28, z0), (x1, 0.28, z1), 0.012, "laton", lados=4)
    return g.objeto("pti_taburete", (0.42, 0.42), 0.8, bisel=0.0)


# ============================================================ la tienda

def _mostrador_cuerpo(g, vitrina=False):
    a = g.azar
    g.caja(-1.0, 1.0, 0.0, 0.95, -0.6, 0.0, "nogal")
    if vitrina:
        g.caja(-0.92, 0.92, 0.2, 0.85, -0.605, -0.6, "cristal")
        for (x, k) in ((-0.6, "naranja_tec"), (-0.15, "laton"), (0.35, "verde_mil"), (0.7, "hierro")):
            g.caja(x - 0.15, x + 0.15, 0.45, 0.6, -0.5, -0.2, k)
        g.caja(-0.95, 0.95, 0.4, 0.45, -0.55, -0.05, "miel")
    else:
        for i in range(10):
            x = -1.0 + i * 0.2
            g.caja(x + 0.004, x + 0.196, 0.08, 0.9, -0.63 - a.uniform(0, 0.006), -0.6, a.choice(("miel", "tabla", "tabla_clara")))
    g.hexa([(-1.05, 0.95, -0.7), (1.05, 0.95, -0.7), (1.05, 0.95, 0.04), (-1.05, 0.95, 0.04),
            (-1.05, 1.04, -0.72), (1.05, 1.04, -0.72), (1.05, 1.04, 0.04), (-1.05, 1.04, 0.04)], "miel")
    g.solido(-1.05, 1.05, 0.0, 1.04, -0.72, 0.04)


@pieza("pti_mostrador", "suelo")
def _mostrador():
    """Mostrador de 2 m (el cliente en -Z): caja de laton, bascula y un cajon de genero."""
    g = G(971)
    _mostrador_cuerpo(g)
    g.hexa([(-0.85, 1.04, -0.3), (-0.45, 1.04, -0.3), (-0.45, 1.04, 0.0), (-0.85, 1.04, 0.0),
            (-0.85, 1.16, -0.22), (-0.45, 1.16, -0.22), (-0.45, 1.28, 0.0), (-0.85, 1.28, 0.0)], "laton")
    g.caja(0.25, 0.65, 1.04, 1.09, -0.45, -0.05, "hierro")
    g.cil(0.45, 1.09, -0.25, 0.04, 0.04, 0.12, "hierro", lados=6)
    g.cil(0.45, 1.21, -0.25, 0.17, 0.17, 0.03, "laton", lados=12)
    caja_madera(g, -0.1, -0.3, y=1.04, l=0.4, k="tabla_clara", solido=False)
    return g.objeto("pti_mostrador", (2.1, 0.76), 1.45, bisel=0.0)


@pieza("pti_mostrador_vitrina", "suelo")
def _mostrador_vitrina():
    g = G(972)
    _mostrador_cuerpo(g, vitrina=True)
    g.caja(-0.3, 0.3, 1.04, 1.13, -0.4, -0.1, "verde_mil")
    taza(g, 0.6, 1.04, -0.3, "naranja", 0.0)
    return g.objeto("pti_mostrador_vitrina", (2.1, 0.76), 1.13, bisel=0.0)


def _estanteria(g, genero):
    """Estanteria de tablas con escuadras de hierro (lamina 3): 2,1 m de ancho y 2,4 de alto."""
    a = g.azar
    for x in (-1.0, 1.0):
        g.caja(x - 0.05, x + 0.05, 0.0, 2.4, -0.45, 0.0, "nogal")
    g.caja(-1.0, 1.0, 0.0, 0.1, -0.45, -0.4, "nogal")
    for yb in (0.42, 1.08, 1.74, 2.4):
        g.caja(-1.0, 1.0, yb - 0.05, yb, -0.45, 0.0, "miel")
        x = -0.92
        while x < 0.75:
            q = a.random()
            if genero == "herramientas":
                if q < 0.3:
                    # caja de herramientas
                    g.caja(x, x + 0.4, yb, yb + 0.2, -0.35, -0.1, a.choice(("rojo", "naranja", "verde_mil")))
                    g.tubo((x + 0.08, yb + 0.25, -0.22), (x + 0.32, yb + 0.25, -0.22), 0.015, "hierro", lados=4)
                    x += 0.45
                elif q < 0.55:
                    g.cil(x + 0.12, yb, -0.22, 0.11, 0.11, 0.08, "goma", lados=10)
                    g.cil(x + 0.12, yb + 0.08, -0.22, 0.1, 0.1, 0.08, "goma", lados=10)
                    x += 0.28
                elif q < 0.8:
                    for i in range(3):
                        g.tubo((x + 0.05 + i * 0.06, yb + 0.01, -0.35), (x + 0.05 + i * 0.06, yb + 0.01, -0.1), 0.018, "hierro", lados=5)
                    x += 0.25
                else:
                    x += 0.2
            elif genero == "repuestos":
                w = a.uniform(0.25, 0.42)
                g.caja(x, x + w, yb, yb + a.uniform(0.2, 0.4), -0.4, -0.08, a.choice(("tabla_clara", "papel", "blanco_tec", "naranja_tec")))
                if a.random() < 0.4:
                    g.caja(x + 0.05, x + w - 0.05, yb + 0.06, yb + 0.12, -0.405, -0.4, "papel_osc")
                x += w + 0.05
            else:
                if q < 0.4:
                    g.cil(x + 0.1, yb, -0.22, 0.09, 0.09, 0.22, "cristal", lados=8)
                    g.cil(x + 0.1, yb + 0.02, -0.22, 0.08, 0.08, 0.15, a.choice(("fruta_r", "fruta_a", "naranja", "hoja_clara")), lados=8)
                    g.cil(x + 0.1, yb + 0.22, -0.22, 0.07, 0.07, 0.03, "laton", lados=8)
                    x += 0.23
                elif q < 0.7:
                    g.prisma(x, x + 0.35, -0.38, -0.08, yb, yb + 0.3, a.choice(("lona_crema", "papel")), dentro=0.06)
                    g.caja(x + 0.1, x + 0.25, yb + 0.3, yb + 0.33, -0.25, -0.2, "cuerda")
                    x += 0.4
                else:
                    barril(g, x + 0.15, -0.22, y=yb, h=0.3, r=0.13, k="tabla_clara", solido=False)
                    x += 0.32
    if a.random() < 0.7:
        maceta(g, 0.6, 2.4, -0.22, r=0.1, h=0.16, hojas=7, alto=0.35, a=a)
    g.solido(-1.05, 1.05, 0.0, 2.4, -0.45, 0.0)


@pieza("pti_estanteria_herramientas", "pared")
def _est_herr():
    g = G(973)
    _estanteria(g, "herramientas")
    return g.objeto("pti_estanteria_herramientas", (2.1, 0.45), 2.8, bisel=0.0)


@pieza("pti_estanteria_repuestos", "pared")
def _est_rep():
    g = G(974)
    _estanteria(g, "repuestos")
    return g.objeto("pti_estanteria_repuestos", (2.1, 0.45), 2.8, bisel=0.0)


@pieza("pti_estanteria_viveres", "pared")
def _est_viv():
    g = G(975)
    _estanteria(g, "viveres")
    return g.objeto("pti_estanteria_viveres", (2.1, 0.45), 2.8, bisel=0.0)


@pieza("pti_banco_trabajo", "pared")
def _banco_trabajo():
    """Mesa de trabajo de tablas (lamina 3): alicates de mango rojo, llaves, caja de piezas, un mapa
    extendido, el mapa grande en la pared y un flexo."""
    g = G(976)
    a = g.azar
    for i in range(6):
        z0 = -0.75 + i * 0.125
        g.caja(-1.2, 1.2, 0.85, 0.92, z0 + 0.004, z0 + 0.121, a.choice(("miel", "tabla", "miel")))
    for x in (-1.12, 1.12):
        for z in (-0.68, -0.07):
            g.caja(x - 0.05, x + 0.05, 0.0, 0.85, z - 0.05, z + 0.05, "nogal")
    g.caja(-1.1, 1.1, 0.2, 0.25, -0.7, -0.05, "nogal")
    caja_madera(g, -0.7, -0.4, y=0.25, l=0.5, k="tabla_clara", solido=False)
    # sobre la mesa
    g.caja(0.2, 0.95, 0.92, 0.925, -0.6, -0.15, "papel")
    for (x0, x1, z0, z1) in ((0.3, 0.5, -0.5, -0.38), (0.55, 0.85, -0.45, -0.25), (0.35, 0.45, -0.3, -0.2)):
        g.caja(x0, x1, 0.925, 0.928, z0, z1, "papel_osc")
    g.caja(-0.4, -0.05, 0.92, 1.0, -0.35, -0.2, "hierro")
    for i in range(3):
        g.caja(-0.38 + i * 0.11, -0.3 + i * 0.11, 0.98, 1.06, -0.33, -0.22, a.choice(("rojo", "laton", "hierro")))
    for (x, z, an) in ((-0.95, -0.5, 0.3), (-0.75, -0.55, -0.2)):
        g.tubo((x, 0.935, z), (x + math.cos(an) * 0.2, 0.935, z + math.sin(an) * 0.2), 0.015, "rojo", lados=4)
        g.tubo((x, 0.935, z), (x - math.cos(an) * 0.1, 0.935, z - math.sin(an) * 0.1), 0.012, "hierro", lados=4)
    # flexo
    g.cil(1.0, 0.92, -0.15, 0.08, 0.08, 0.03, "hierro", lados=8)
    g.tubo((1.0, 0.95, -0.15), (0.95, 1.4, -0.2), 0.012, "hierro", lados=4)
    g.tubo((0.95, 1.4, -0.2), (0.75, 1.45, -0.35), 0.012, "hierro", lados=4)
    g.cil(0.72, 1.33, -0.37, 0.09, 0.05, 0.12, "naranja", lados=8)
    g.esfera(0.72, 1.33, -0.37, 0.035, "bombilla", lados=5, anillos=3)
    # el mapa de la pared, con chinchetas
    g.caja(-0.9, 0.5, 1.2, 2.1, -0.015, 0.0, "papel")
    a2 = random.Random(77)
    for _ in range(6):
        cx, cy = a2.uniform(-0.75, 0.35), a2.uniform(1.35, 1.95)
        pts = [(cx + math.cos(t) * a2.uniform(0.06, 0.16), cy + math.sin(t) * a2.uniform(0.04, 0.12)) for t in (0, 1.2, 2.4, 3.6, 4.8)]
        g.placa(pts, -0.016, -0.02, "papel_osc")
    for (x, y) in ((-0.85, 2.05), (0.45, 2.05), (-0.85, 1.25), (0.45, 1.25), (-0.2, 1.6)):
        g.cil(x, y, -0.02, 0.012, 0.012, 0.0, "rojo", lados=5)
        g.esfera(x, y, -0.025, 0.015, "rojo", lados=5, anillos=3)
    g.solido(-1.2, 1.2, 0.0, 0.95, -0.75, 0.0)
    return g.objeto("pti_banco_trabajo", (2.4, 0.75), 2.1, bisel=0.0)


@pieza("pti_aparador", "pared")
def _aparador():
    """Aparador blanco de 2 m (lamina 2): puertas con tirador, encimera de madera, armarios altos con
    luz debajo y dos jarrones facetados."""
    g = G(977)
    g.caja(-1.0, 1.0, 0.0, 0.1, -0.55, -0.05, "hierro")
    g.caja(-1.0, 1.0, 0.1, 0.9, -0.6, 0.0, "blanco_mueble")
    g.caja(-0.98, 0.98, 0.04, 0.09, -0.5, -0.45, "tira_led")
    for x in (-0.5, 0.5):
        g.caja(x - 0.48, x + 0.48, 0.12, 0.88, -0.61, -0.6, "blanco_mueble")
        g.caja(x - 0.15, x + 0.15, 0.78, 0.8, -0.63, -0.61, "hierro")
    g.caja(-1.02, 1.02, 0.9, 0.95, -0.64, 0.0, "miel")
    g.caja(-1.0, 1.0, 1.75, 2.5, -0.38, 0.0, "blanco_mueble")
    for x in (-0.5, 0.5):
        g.caja(x - 0.48, x + 0.48, 1.77, 2.48, -0.39, -0.38, "blanco_mueble")
        g.caja(x - 0.12, x + 0.12, 1.83, 1.85, -0.41, -0.39, "hierro")
    g.caja(-0.98, 0.98, 1.74, 1.75, -0.3, -0.2, "tira_led")
    for (x, h, r, k) in ((-0.5, 0.42, 0.11, "gris_tela"), (0.1, 0.26, 0.15, "lienzo")):
        g.cil(x, 0.95, -0.3, r * 0.6, r, h * 0.45, k, lados=6)
        g.cil(x, 0.95 + h * 0.45, -0.3, r, r * 0.35, h * 0.55, k, lados=6)
    maceta(g, 0.7, 0.95, -0.3, r=0.09, h=0.14, hojas=6, alto=0.3)
    g.solido(-1.0, 1.0, 0.0, 0.95, -0.64, 0.0)
    return g.objeto("pti_aparador", (2.04, 0.64), 2.5, bisel=0.0)


@pieza("pti_consola", "pared")
def _consola():
    """Consola de pared (lamina 2): marco gris, dos pantallas azules y un atril inclinado de mandos."""
    g = G(978)
    g.caja(-0.55, 0.55, 1.1, 2.25, -0.08, 0.0, "gris_tec")
    g.caja(-0.5, 0.5, 1.15, 2.2, -0.09, -0.08, "metal_osc")
    g.caja(-0.46, -0.04, 1.6, 2.15, -0.095, -0.09, "pantalla")
    g.caja(0.02, 0.46, 1.85, 2.15, -0.095, -0.09, "holo_azul")
    g.caja(0.02, 0.46, 1.6, 1.8, -0.095, -0.09, "pantalla")
    g.hexa([(-0.55, 1.05, -0.05), (0.55, 1.05, -0.05), (0.55, 1.05, -0.5), (-0.55, 1.05, -0.5),
            (-0.55, 1.25, -0.05), (0.55, 1.25, -0.05), (0.55, 1.12, -0.5), (-0.55, 1.12, -0.5)], "gris_tec")
    for i in range(4):
        g.caja(-0.45 + i * 0.24, -0.27 + i * 0.24, 1.17 - i * 0.0, 1.2, -0.42, -0.3, "pantalla" if i % 2 else "holo_azul")
    g.caja(-0.45, 0.45, 0.95, 1.05, -0.3, -0.05, "metal_osc")
    return g.objeto("pti_consola", (1.1, 0.5), 2.25, bisel=0.0)


@pieza("pti_cajas", "suelo")
def _cajas():
    g = G(979)
    caja_madera(g, -0.32, 0.0, l=0.75, k="tabla_clara")
    caja_madera(g, -0.27, 0.0, y=0.75, l=0.5, giro=1, k="miel")
    caja_madera(g, 0.42, 0.1, l=0.55, k="tabla")
    return g.objeto("pti_cajas", (1.45, 0.85), 1.25, bisel=0.0)


@pieza("pti_barriles", "suelo")
def _barriles():
    g = G(980)
    barril(g, -0.33, 0.0, h=0.9, r=0.3, k="miel")
    barril(g, 0.33, 0.08, h=0.9, r=0.3, k="tabla")
    g.caja(-0.5, 0.5, 0.9, 0.93, -0.25, 0.25, "tabla_osc")
    taza(g, 0.2, 0.93, 0.0, "taza", 1.0)
    return g.objeto("pti_barriles", (1.3, 0.75), 0.95, bisel=0.0)


@pieza("pti_planta", "suelo")
def _planta():
    """Planta grande de hojas de espada en una maceta de barro (lamina 4)."""
    g = G(981)
    a = g.azar
    g.cil(0.0, 0.0, 0.0, 0.2, 0.25, 0.42, "barro_cocido", lados=8)
    g.cil(0.0, 0.42, 0.0, 0.27, 0.27, 0.05, "barro_cocido", lados=8)
    g.cil(0.0, 0.43, 0.0, 0.23, 0.23, 0.03, "tierra", lados=8)
    for k in range(11):
        an = k * 2.4 + a.uniform(-0.2, 0.2)
        r0 = a.uniform(0.0, 0.1)
        alto = a.uniform(0.6, 1.1)
        sale = a.uniform(0.1, 0.35)
        g.tubo((math.cos(an) * r0, 0.45, math.sin(an) * r0), (math.cos(an) * (r0 + sale), 0.45 + alto, math.sin(an) * (r0 + sale)),
               0.05, a.choice(("hoja", "hoja_clara", "hoja")), lados=3, r1=0.004)
    g.solido(-0.25, 0.25, 0.0, 0.5, -0.25, 0.25)
    return g.objeto("pti_planta", (0.6, 0.6), 1.5, bisel=0.0)


# ============================================================ en las paredes

@pieza("pti_cuadro", "pared")
def _cuadro():
    """Cuadro de montañas con el sol (lamina 2), de 1,4 x 0,75; el origen en el centro del cuadro."""
    g = G(982)
    w, h = 1.4, 0.75
    g.caja(-w / 2 - 0.05, w / 2 + 0.05, -h / 2 - 0.05, h / 2 + 0.05, -0.05, 0.0, "nogal")
    g.caja(-w / 2, w / 2, -h / 2, h / 2, -0.055, -0.05, "lienzo")
    g.placa(poligono_reg(0.15, 0.12, 0.09, 8), -0.055, -0.06, "fruta_a")
    for (x0, x1, xc, yt, k) in ((-0.7, 0.1, -0.3, 0.15, "piedra_ch_osc"), (-0.2, 0.7, 0.35, 0.05, "gris_tela"),
                                (-0.7, -0.05, -0.45, -0.1, "nogal"), (0.0, 0.7, 0.45, -0.18, "papel_osc")):
        g.placa([(x0, -h / 2), (x1, -h / 2), (xc, yt)], -0.06, -0.065, k)
    return g.objeto("pti_cuadro", (w + 0.1, 0.07), h + 0.1, bisel=0.0)


@pieza("pti_cuadro_b", "pared")
def _cuadro_b():
    """Cuadro de esquirlas naranjas y grises (lamina 4), de 0,9 x 1,1."""
    g = G(983)
    a = g.azar
    w, h = 0.9, 1.1
    g.caja(-w / 2 - 0.05, w / 2 + 0.05, -h / 2 - 0.05, h / 2 + 0.05, -0.05, 0.0, "hierro")
    g.caja(-w / 2, w / 2, -h / 2, h / 2, -0.055, -0.05, "blanco_mueble")
    for i in range(7):
        cx, cy = a.uniform(-0.25, 0.25), a.uniform(-0.35, 0.35)
        pts = [(cx + a.uniform(-0.2, -0.05), cy + a.uniform(-0.2, 0.0)), (cx + a.uniform(0.05, 0.2), cy + a.uniform(-0.1, 0.05)),
               (cx + a.uniform(-0.05, 0.1), cy + a.uniform(0.1, 0.25))]
        g.placa(pts, -0.056 - i * 0.002, -0.058 - i * 0.002, a.choice(("naranja", "piedra_ch_osc", "hierro", "fruta_a", "rojo")))
    return g.objeto("pti_cuadro_b", (w + 0.1, 0.07), h + 0.1, bisel=0.0)


@pieza("pti_mapa", "pared")
def _mapa():
    """Mapa de la comarca clavado en la pared (lamina 3), 1,3 x 0,85, origen en el centro."""
    g = G(984)
    a = g.azar
    w, h = 1.3, 0.85
    g.caja(-w / 2, w / 2, -h / 2, h / 2, -0.012, 0.0, "papel")
    g.caja(-w / 2, -w / 2 + 0.04, -h / 2, h / 2, -0.016, -0.012, "papel_osc")
    for _ in range(7):
        cx, cy = a.uniform(-0.5, 0.5), a.uniform(-0.3, 0.3)
        pts = [(cx + math.cos(t) * a.uniform(0.05, 0.14), cy + math.sin(t) * a.uniform(0.04, 0.1)) for t in (0, 1.25, 2.5, 3.75, 5.0)]
        g.placa(pts, -0.013, -0.016, "papel_osc")
    g.placa([(0.1, 0.0), (0.13, 0.04), (0.1, 0.12), (0.07, 0.04)], -0.017, -0.02, "rojo")
    for (x, y) in ((-0.6, 0.38), (0.6, 0.38), (-0.6, -0.38), (0.6, -0.38)):
        g.esfera(x, y, -0.02, 0.016, "rojo", lados=5, anillos=3)
    return g.objeto("pti_mapa", (w, 0.03), h, bisel=0.0)


@pieza("pti_balda", "pared")
def _balda():
    """Balda de pared con escuadras, macetas (una colgante) y un trasto; el origen a la altura de la balda."""
    g = G(985)
    a = g.azar
    g.caja(-0.6, 0.6, -0.04, 0.0, -0.28, 0.0, "miel")
    for x in (-0.42, 0.42):
        g.hexa([(x - 0.02, 0.0 - 0.04, -0.02), (x + 0.02, -0.04, -0.02), (x + 0.02, -0.04, -0.24), (x - 0.02, -0.04, -0.24),
                (x - 0.02, -0.3, -0.02), (x + 0.02, -0.3, -0.02), (x + 0.02, -0.3, -0.05), (x - 0.02, -0.3, -0.05)], "hierro")
    maceta(g, -0.35, 0.0, -0.14, r=0.08, h=0.13, hojas=6, alto=0.28, a=a)
    maceta(g, 0.1, 0.0, -0.14, r=0.09, h=0.13, hojas=6, a=a, colgante=True)
    g.caja(0.32, 0.5, 0.0, 0.2, -0.22, -0.06, a.choice(("naranja", "hierro", "verde_mil")))
    g.caja(0.34, 0.48, 0.2, 0.23, -0.2, -0.08, "hierro")
    return g.objeto("pti_balda", (1.2, 0.28), 0.6, bisel=0.0)


@pieza("pti_aplique", "pared")
def _aplique():
    """Aplique de capsula con rejilla (lamina 3); el origen a la altura de la luz."""
    g = G(986)
    g.caja(-0.1, 0.1, -0.16, 0.16, -0.03, 0.0, "hierro")
    g.tubo((0.0, 0.0, -0.03), (0.0, 0.0, -0.1), 0.03, "hierro", lados=6)
    g.esfera(0.0, 0.0, -0.17, 0.09, "bombilla", lados=8, anillos=5, achat=1.0)
    g.cil(0.0, -0.09, -0.17, 0.095, 0.095, 0.02, "hierro", lados=8)
    for k in range(4):
        an = k * PI / 2
        g.tubo((math.cos(an) * 0.095, -0.08, -0.17 + math.sin(an) * 0.095), (math.cos(an) * 0.06, 0.07, -0.17 + math.sin(an) * 0.06), 0.008, "hierro", lados=3)
    g.ancla("luz", 0.0, 0.0, -0.45, 1.0, 0.75, 0.45, 5.5)
    return g.objeto("pti_aplique", (0.2, 0.27), 0.32, bisel=0.0)


# ============================================================ del techo

@pieza("pti_lampara", "techo")
def _lampara():
    """Lampara colgante de jaula facetada con la bombilla vista (lamina 1)."""
    g = G(991)
    y = -1.05
    g.cil(0.0, -0.04, 0.0, 0.07, 0.07, 0.04, "hierro", lados=8)
    g.tubo((0.0, -0.04, 0.0), (0.0, y + 0.3, 0.0), 0.008, "hierro", lados=4)
    g.cil(0.0, y + 0.22, 0.0, 0.035, 0.035, 0.08, "hierro", lados=6)
    g.esfera(0.0, y + 0.12, 0.0, 0.065, "bombilla", lados=8, anillos=5, achat=1.2)
    arriba = (0.0, y + 0.3, 0.0)
    abajo = (0.0, y - 0.12, 0.0)
    medio = [(math.cos(k * PI / 3) * 0.17, y + 0.08, math.sin(k * PI / 3) * 0.17) for k in range(6)]
    for k in range(6):
        g.tubo(arriba, medio[k], 0.007, "laton", lados=3)
        g.tubo(abajo, medio[k], 0.007, "laton", lados=3)
        g.tubo(medio[k], medio[(k + 1) % 6], 0.007, "laton", lados=3)
    g.ancla("luz", 0.0, y, 0.0, 1.0, 0.78, 0.48, 8.0)
    return g.objeto("pti_lampara", (0.36, 0.36), 1.2, bisel=0.0)


@pieza("pti_foco", "techo")
def _foco():
    """Foco redondo empotrado (lamina 3)."""
    g = G(992)
    g.cil(0.0, -0.03, 0.0, 0.16, 0.16, 0.03, "laton", lados=12)
    g.cil(0.0, -0.035, 0.0, 0.12, 0.12, 0.006, "bombilla", lados=12)
    g.ancla("luz", 0.0, -0.4, 0.0, 1.0, 0.8, 0.55, 6.0)
    return g.objeto("pti_foco", (0.32, 0.32), 0.04, bisel=0.0)


# ============================================================ catalogo y exportacion

def construye_interior(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("pti_") and (not solo or o.name.split(".")[0] in solo):
            bpy.data.objects.remove(o, do_unlink=True)
    obs = []
    for nombre, fn in PIEZAS_INT:
        if solo and nombre not in solo:
            continue
        obs.append(fn())
    return obs


def genera_interior(solo=None):
    obs = construye_interior(solo)
    res = []
    for ob in obs:
        res.append((ob.name, exporta(ob, ob.name), len(ob.data.polygons)))
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
    except Exception:
        viejo = {}
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k.startswith("pti_")})
    # se mezcla con lo que habia (regenerar unas pocas piezas no borra las demas)
    ant = viejo.get("interior", {})
    eng = dict(ant.get("enganche", {}))
    eng.update(ENGANCHE)
    ten = set(ant.get("tenibles", [])) - set(ENGANCHE) | set(TEÑIBLES)
    viejo["interior"] = {"enganche": eng, "tenibles": sorted(ten), "suelo": SUELO}
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(viejo, f, indent=0)
    return res


if not _solo:
    _arg = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 1 else ""
    for nombre, kb, caras in genera_interior([s for s in _arg.split(",") if s] or None):
        print("[INTERIOR T] %-30s %4d KB  %5d caras" % (nombre, kb, caras))
