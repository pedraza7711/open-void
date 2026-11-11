# KIT DE LOS HITOS: INSTALACIONES EN USO (hf_)  ·  10/11/2026
#
# Los satelites de los cumulos (server/sectores.js, docs/plan_planetas_ricos.md): lo que rodea a un
# pueblo segun su funcion. A diferencia de los otros kits de hitos (restos, cosas abandonadas, atrezzo
# pequeño), esto son instalaciones GRANDES y en marcha, pensadas para verse desde el aire:
#
#   mineria      planta de mineral, cinta, tolva de carga, acopio
#   agricola     granero, silos de grano, invernadero, deposito de agua elevado, campo de cultivo
#   costa        grua de puerto, tanques, secadero
#   ciencia      cupula de observatorio, radiotelescopio, modulos de laboratorio, mastil de sensores
#   logistica    almacen, deposito de combustible, pista, contenedores
#   colonos      casa, aerogenerador, cobertizo con tractor
#   frontera     torre de vigia, barracon, radar, muro
#
# Recetas en server/hitos_recetas/funcional.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_funcional_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


# ------------------------------------------------------------ ayudas

def dos_aguas(g, m, w, d, y, h, k, vuelo=0.4):
    """Tejado a dos aguas con la cumbrera a lo largo de Z."""
    x, z = w / 2 + vuelo, d / 2 + vuelo
    g.hexa([m.p(-x, y, z), m.p(x, y, z), m.p(x, y, -z), m.p(-x, y, -z),
            m.p(-0.08, y + h, z), m.p(0.08, y + h, z), m.p(0.08, y + h, -z), m.p(-0.08, y + h, -z)], k)


def boveda(g, m, w, d, y, h, k, n=8, e=0.14):
    """Cubierta de medio cañon (eje en Z) de ancho w, fondo d y flecha h."""
    z0, z1 = -d / 2, d / 2
    pts = [(-w / 2 * math.cos(math.pi * i / n), y + h * math.sin(math.pi * i / n)) for i in range(n + 1)]
    for i in range(n):
        (xa, ya), (xb, yb) = pts[i], pts[i + 1]
        g.hexa([m.p(xa, ya - e, z1), m.p(xb, yb - e, z1), m.p(xb, yb - e, z0), m.p(xa, ya - e, z0),
                m.p(xa, ya, z1), m.p(xb, yb, z1), m.p(xb, yb, z0), m.p(xa, ya, z0)], k)


def timpano(g, m, w, y, h, z, k, n=8, e=0.2):
    """Cierre de una boveda: medio disco de pie en z."""
    pts = [(-w / 2, y), (w / 2, y)] + [(w / 2 * math.cos(math.pi * i / n), y + h * math.sin(math.pi * i / n)) for i in range(1, n)]
    poli(g, m.hijo((0, 0, z)), pts, e, k)


def hastial(g, m, w, y, h, z, k, e=0.2):
    """Cierre de un tejado a dos aguas: triangulo de pie en z."""
    poli(g, m.hijo((0, 0, z)), [(-w / 2, y), (w / 2, y), (0, y + h)], e, k)


def porton(g, m, x, z, w, h, k="chapa_pintada"):
    caja(g, m, x - w / 2, x + w / 2, 0.0, h, z - 0.06, z + 0.06, k)
    for i in range(1, 4):
        caja(g, m, x - w / 2, x + w / 2, h * i / 4 - 0.03, h * i / 4 + 0.03, z - 0.09, z + 0.09, "metal_osc")


def ventanas(g, m, x0, x1, y, z, n, alto=0.9, k="cristal"):
    paso = (x1 - x0) / n
    for i in range(n):
        caja(g, m, x0 + paso * (i + 0.2), x0 + paso * (i + 0.8), y, y + alto, z - 0.05, z + 0.05, k)


def celosia(g, m, a, b, s, k, r=0.07, tramos=5):
    """Viga de celosia de seccion cuadrada s entre a y b (verticales o inclinadas)."""
    A, B = Vector(a), Vector(b)
    eje = (B - A).normalized()
    u = eje.cross(Vector((0, 0, 1)))
    if u.length < 0.2:
        u = eje.cross(Vector((1, 0, 0)))
    u.normalize()
    v = eje.cross(u).normalized()
    esq = [u * s / 2 + v * s / 2, -u * s / 2 + v * s / 2, -u * s / 2 - v * s / 2, u * s / 2 - v * s / 2]
    for e in esq:
        tubo(g, m, tuple(A + e), tuple(B + e), r, k, lados=4)
    for i in range(tramos + 1):
        c = A.lerp(B, i / tramos)
        for j in range(4):
            tubo(g, m, tuple(c + esq[j]), tuple(c + esq[(j + 1) % 4]), r * 0.7, k, lados=3)
        if i < tramos:
            c2 = A.lerp(B, (i + 1) / tramos)
            for j in range(4):
                tubo(g, m, tuple(c + esq[j]), tuple(c2 + esq[(j + 1) % 4]), r * 0.6, k, lados=3)


def camion(g, m, k="naval_azul", caja_k="chapa"):
    for x in (-1.1, 1.1):
        for z in (-2.6, 0.2, 2.4):
            cil(g, m.hijo((x, 0.55, z), rot(roll=90)), 0, -0.2, 0, 0.55, 0.55, 0.4, "goma", lados=10)
    caja(g, m, -1.0, 1.0, 0.6, 1.0, -3.4, 3.4, "metal_osc")
    caja(g, m, -1.2, 1.2, 1.0, 2.9, -3.5, -1.6, k)
    caja(g, m, -1.1, 1.1, 2.0, 2.7, -3.56, -3.48, "cristal")
    caja(g, m, -1.25, 1.25, 1.0, 3.2, -1.3, 3.5, caja_k)


def farola(g, m, x, z, h=6.0):
    tubo(g, m, (x, 0, z), (x, h, z), 0.08, "metal_osc", lados=5)
    caja(g, m, x - 0.35, x + 0.35, h, h + 0.12, z - 0.15, z + 0.15, "luz_calida")
    g.ancla("luz", x, h - 0.3, z, 1.0, 0.86, 0.6, 32.0)


# ============================================================ MINERIA

def hf_planta_mineral():
    """Planta de tratamiento: tres cuerpos de chapa escalonados, chimenea y tuberias. 22 m de alto."""
    g = G(9101)
    m = M()
    caja(g, m, -9.0, -1.0, 0.0, 17.0, -5.0, 5.0, "chapa")
    dos_aguas(g, m.hijo((-5.0, 0, 0)), 8.0, 10.0, 17.0, 2.2, "oxido_claro")
    caja(g, m, -1.0, 6.0, 0.0, 11.0, -5.0, 5.0, "chapa_verde")
    dos_aguas(g, m.hijo((2.5, 0, 0)), 7.0, 10.0, 11.0, 1.8, "oxido_claro")
    caja(g, m, 6.0, 12.0, 0.0, 6.0, -4.0, 4.0, "chapa")
    caja(g, m, 5.8, 12.2, 6.0, 6.3, -4.2, 4.2, "oxido_osc")
    for y in (4.0, 8.5, 13.0):
        ventanas(g, m, -8.6, -1.4, y, -5.03, 5, 1.2, "cristal")
    ventanas(g, m, -0.6, 5.6, 6.5, -5.03, 4, 1.2, "cristal")
    porton(g, m, 9.0, -4.0, 4.0, 4.6)
    caja(g, m, 6.6, 11.4, 5.0, 5.3, -4.06, -4.0, "luz_calida")
    ventanas(g, m, -0.6, 5.6, 2.5, -5.04, 4, 1.2, "luz_calida")
    cil(g, m, -11.0, 0.0, 3.0, 1.1, 0.8, 24.0, "hormigon_viejo", lados=10)
    cil(g, m, -11.0, 21.0, 3.0, 0.95, 0.95, 1.2, "franja_aviso", lados=10)
    tubo(g, m, (-9.0, 12.0, 3.0), (-11.0, 12.0, 3.0), 0.5, "tubo", lados=8)
    for z in (-3.0, 0.0, 3.0):
        tubo(g, m, (6.0, 9.0, z), (9.0, 6.3, z), 0.35, "tubo", lados=6)
    g.ancla("baliza", -11.0, 24.2, 3.0)
    g.ancla("luz", 9.0, 5.2, -4.4, 1.0, 0.86, 0.6, 44.0)
    fx(g, -11.0, 24.0, 3.0, "humo")
    nucleo(g, 9.0, 1.2, -4.6)
    solido(g, -9.0, 12.0, 0, 11.0, -5.0, 5.0)
    return fin(g, "hf_planta_mineral", (25.0, 12.0), 24.0)


def hf_cinta():
    """Cinta transportadora inclinada de 26 m sobre caballetes, con su caseta de cabeza."""
    g = G(9102)
    m = M()
    a, b = (0.0, 1.2, -13.0), (0.0, 11.0, 11.0)
    celosia(g, m, (a[0], a[1] - 0.5, a[2]), (b[0], b[1] - 0.5, b[2]), 1.4, "naval_amarillo", r=0.08, tramos=9)
    mc = m.hijo((0, 0, 0))
    g.hexa([mc.p(-0.6, a[1] + 0.25, a[2]), mc.p(0.6, a[1] + 0.25, a[2]), mc.p(0.6, b[1] + 0.25, b[2]), mc.p(-0.6, b[1] + 0.25, b[2]),
            mc.p(-0.6, a[1] + 0.4, a[2]), mc.p(0.6, a[1] + 0.4, a[2]), mc.p(0.6, b[1] + 0.4, b[2]), mc.p(-0.6, b[1] + 0.4, b[2])], "goma")
    for t in (0.35, 0.68):
        z = a[2] + (b[2] - a[2]) * t
        y = a[1] + (b[1] - a[1]) * t - 1.2
        for x in (-1.5, 1.5):
            tubo(g, m, (x * 1.6, 0, z), (x * 0.5, y, z), 0.12, "metal_osc", lados=5)
        tubo(g, m, (-2.2, y * 0.45, z), (2.2, y * 0.45, z), 0.07, "metal_osc", lados=4)
    caja(g, m, -1.6, 1.6, 9.6, 12.6, 10.0, 13.6, "chapa")
    for x in (-1.4, 1.4):
        for z in (10.3, 13.3):
            tubo(g, m, (x, 0, z), (x, 9.6, z), 0.14, "metal_osc", lados=5)
    caja(g, m, -1.8, 1.8, 0.0, 1.6, -15.0, -12.0, "hormigon_viejo")
    solido(g, -1.8, 1.8, 0, 3.0, -15.0, -8.0)
    solido(g, -1.6, 1.6, 0, 12.6, 10.0, 13.6)
    return fin(g, "hf_cinta", (5.0, 29.0), 12.6)


def hf_tolva_carga():
    """Tolva de carga sobre portico, con un camion debajo."""
    g = G(9103)
    m = M()
    for x in (-3.4, 3.4):
        for z in (-3.0, 3.0):
            tubo(g, m, (x, 0, z), (x, 7.0, z), 0.22, "naval_amarillo", lados=6)
    for z in (-3.0, 3.0):
        tubo(g, m, (-3.4, 7.0, z), (3.4, 7.0, z), 0.2, "naval_amarillo", lados=5)
        tubo(g, m, (-3.4, 0.4, z), (3.4, 7.0, z), 0.09, "metal_osc", lados=4)
    for x in (-3.4, 3.4):
        tubo(g, m, (x, 7.0, -3.0), (x, 7.0, 3.0), 0.2, "naval_amarillo", lados=5)
    g.hexa([m.p(-1.0, 5.2, 1.0), m.p(1.0, 5.2, 1.0), m.p(1.0, 5.2, -1.0), m.p(-1.0, 5.2, -1.0),
            m.p(-3.6, 9.0, 3.2), m.p(3.6, 9.0, 3.2), m.p(3.6, 9.0, -3.2), m.p(-3.6, 9.0, -3.2)], "oxido_claro")
    caja(g, m, -3.7, 3.7, 9.0, 12.5, -3.3, 3.3, "chapa")
    caja(g, m, -3.9, 3.9, 12.5, 12.8, -3.5, 3.5, "oxido_osc")
    camion(g, m.hijo((0, 0, 0.4), rot(yaw=90)), "naval_naranja", "oxido_claro")
    g.ancla("luz", 0.0, 6.6, -3.2, 1.0, 0.86, 0.6, 36.0)
    nucleo(g, 3.8, 1.2, -3.4)
    solido(g, -3.7, 3.7, 5.0, 12.5, -3.3, 3.3)
    solido(g, -3.5, 3.5, 0, 3.2, -0.9, 1.7)
    return fin(g, "hf_tolva_carga", (8.4, 7.6), 12.8)


def hf_acopio():
    """Dos montones conicos de mineral, uno oscuro y otro rojizo."""
    g = G(9104)
    m = M()
    cil(g, m, -4.5, -0.3, 0.0, 8.0, 0.6, 7.5, "roca_gris", lados=14)
    cil(g, m, 6.0, -0.3, 2.0, 6.0, 0.5, 5.6, "estrato_osc", lados=12)
    cil(g, m, 3.0, -0.3, -6.0, 4.0, 0.4, 3.6, "arenisca", lados=10)
    solido(g, -9.0, -0.5, 0, 4.5, -4.0, 4.0)
    solido(g, 2.5, 9.5, 0, 3.4, -1.5, 5.5)
    return fin(g, "hf_acopio", (24.0, 18.0), 7.5)


# ============================================================ AGRICOLA

def hf_granero():
    """Granero rojo a dos aguas con porton doble y altillo. 12 x 20 m."""
    g = G(9201)
    m = M()
    caja(g, m, -6.0, 6.0, 0.0, 6.0, -10.0, 10.0, "naval_rojo")
    dos_aguas(g, m, 12.0, 20.0, 6.0, 4.2, "chapa", vuelo=0.6)
    for z in (-10.0, 10.0):
        hastial(g, m, 12.0, 6.0, 4.2, z, "naval_rojo")
    porton(g, m, 0.0, -10.05, 5.0, 4.6, "blanco_sucio")
    caja(g, m, -1.0, 1.0, 6.6, 8.2, -10.2, -10.1, "luz_calida")
    for z in (-6.0, 0.0, 6.0):
        caja(g, m, -6.06, -6.0, 2.4, 3.6, z - 0.8, z + 0.8, "cristal")
        caja(g, m, 6.0, 6.06, 2.4, 3.6, z - 0.8, z + 0.8, "cristal")
    g.ancla("luz", 0.0, 5.2, -10.6, 1.0, 0.86, 0.6, 40.0)
    nucleo(g, 3.2, 1.2, -10.4)
    solido(g, -6.0, 6.0, 0, 8.0, -10.0, 10.0)
    return fin(g, "hf_granero", (13.2, 21.2), 10.2)


def hf_silos_grano():
    """Tres silos de chapa de 15 m con techo conico, pasarela arriba y el elevador."""
    g = G(9202)
    m = M()
    for i, x in enumerate((-6.6, 0.0, 6.6)):
        cil(g, m, x, 0.0, 0.0, 3.0, 3.0, 13.0, "chapa" if i != 1 else "blanco_sucio", lados=14)
        cil(g, m, x, 13.0, 0.0, 3.15, 0.5, 2.4, "metal_viejo", lados=14)
        for y in (3.0, 6.5, 10.0):
            cil(g, m, x, y, 0.0, 3.06, 3.06, 0.18, "oxido_osc", lados=14)
        cil(g, m, x, -0.2, 0.0, 3.4, 3.4, 0.5, "hormigon_viejo", lados=14)
    caja(g, m, -7.5, 7.5, 15.4, 15.6, -0.6, 0.6, "metal_osc")
    for x in (-7.5, 7.5):
        tubo(g, m, (x, 15.6, -0.6), (x, 16.6, -0.6), 0.04, "metal_osc", lados=3)
    tubo(g, m, (-7.5, 16.6, -0.6), (7.5, 16.6, -0.6), 0.04, "metal_osc", lados=3)
    tubo(g, m, (-7.5, 16.6, 0.6), (7.5, 16.6, 0.6), 0.04, "metal_osc", lados=3)
    caja(g, m, -10.6, -9.4, 0.0, 17.5, -0.6, 0.6, "naval_azul")
    caja(g, m, -11.0, -9.0, 17.5, 19.0, -1.0, 1.0, "chapa")
    tubo(g, m, (-10.0, 17.0, 0.0), (-6.6, 15.6, 0.0), 0.25, "tubo", lados=6)
    g.ancla("baliza", -10.0, 19.2, 0.0)
    nucleo(g, -10.0, 1.2, -1.0)
    solido(g, -9.6, 9.6, 0, 13.0, -3.0, 3.0)
    solido(g, -10.6, -9.4, 0, 17.5, -0.6, 0.6)
    g.ancla("luz", 0.0, 6.0, -4.5, 1.0, 0.9, 0.7, 34.0)
    return fin(g, "hf_silos_grano", (22.0, 7.0), 19.0)


def hf_invernadero():
    """Invernadero de tunel de 9 x 24 m: arcos, cristal y las hileras verdes dentro."""
    g = G(9203)
    m = M()
    boveda(g, m, 9.0, 24.0, 0.6, 3.9, "cristal", n=8, e=0.08)
    caja(g, m, -4.5, -4.3, 0.0, 0.7, -12.0, 12.0, "hormigon")
    caja(g, m, 4.3, 4.5, 0.0, 0.7, -12.0, 12.0, "hormigon")
    for i in range(7):
        z = -12.0 + i * 4.0
        pts = [(-4.5 * math.cos(math.pi * j / 8), 0.6 + 3.95 * math.sin(math.pi * j / 8)) for j in range(9)]
        for j in range(8):
            tubo(g, m, (pts[j][0], pts[j][1], z), (pts[j + 1][0], pts[j + 1][1], z), 0.07, "blanco_sucio", lados=4)
    for z in (-12.0, 12.0):
        timpano(g, m, 9.0, 0.6, 3.9, z, "cristal", e=0.08)
    caja(g, m, -1.0, 1.0, 0.0, 2.4, -12.1, -12.0, "blanco_sucio")
    caja(g, m, -0.15, 0.15, 4.2, 4.3, -11.0, 11.0, "luz_calida")       # la linea de lamparas de cultivo
    for x in (-2.8, 0.0, 2.8):
        caja(g, m, x - 0.8, x + 0.8, 0.0, 0.5, -10.5, 10.5, "tierra_osc")
        caja(g, m, x - 0.6, x + 0.6, 0.5, 1.3, -10.3, 10.3, "hoja")
    g.ancla("luz", 0.0, 3.6, 0.0, 0.85, 0.6, 1.0, 32.0)
    nucleo(g, 1.6, 1.2, -12.4)
    solido(g, -4.5, 4.5, 0, 3.0, -12.0, 12.0)
    return fin(g, "hf_invernadero", (10.0, 25.0), 4.6)


def hf_deposito_agua():
    """Deposito de agua elevado: cuba sobre torre de celosia de 14 m."""
    g = G(9204)
    m = M()
    for (x, z) in ((-2.4, -2.4), (2.4, -2.4), (2.4, 2.4), (-2.4, 2.4)):
        tubo(g, m, (x, 0, z), (x * 0.8, 11.0, z * 0.8), 0.16, "metal_viejo", lados=5)
    for y in (3.0, 6.5, 10.0):
        s = 2.4 - 0.48 * y / 11.0
        for (a, b) in (((-s, -s), (s, -s)), ((s, -s), (s, s)), ((s, s), (-s, s)), ((-s, s), (-s, -s))):
            tubo(g, m, (a[0], y, a[1]), (b[0], y, b[1]), 0.07, "metal_osc", lados=4)
            tubo(g, m, (a[0], y - 3.0, a[1]), (b[0], y, b[1]), 0.05, "metal_osc", lados=3)
    cil(g, m, 0.0, 11.0, 0.0, 3.4, 3.4, 4.6, "blanco_sucio", lados=14)
    cil(g, m, 0.0, 15.6, 0.0, 3.5, 0.4, 1.6, "naval_azul", lados=14)
    cil(g, m, 0.0, 12.4, 0.0, 3.45, 3.45, 0.5, "naval_azul", lados=14)
    tubo(g, m, (0, 0, 0), (0, 11.0, 0), 0.3, "tubo", lados=6)
    g.ancla("baliza", 0.0, 17.4, 0.0)
    nucleo(g, 0.0, 1.2, -2.8)
    solido(g, -2.4, 2.4, 0, 16.0, -2.4, 2.4)
    g.ancla("luz", 0.0, 9.0, 0.0, 1.0, 0.9, 0.7, 26.0)
    return fin(g, "hf_deposito_agua", (7.2, 7.2), 17.4)


def hf_campo():
    """Parcela de cultivo de 30 x 30 m con los surcos (se pisa)."""
    g = G(9205)
    m = M()
    caja(g, m, -15.0, 15.0, -3.5, 0.05, -15.0, 15.0, "tierra_osc")      # zocalo hondo: en ladera hace de bancal
    for i in range(14):
        x = -13.6 + i * 2.1
        caja(g, m, x - 0.5, x + 0.5, 0.05, 0.55, -14.2, 14.2, "hoja" if i % 3 else "hoja_clara")
    return fin(g, "hf_campo", (30.0, 30.0), 0.6)


# ============================================================ COSTA

def hf_grua_puerto():
    """Grua portico de puerto de 22 m con la pluma y un contenedor colgado."""
    g = G(9301)
    m = M()
    for x in (-6.0, 6.0):
        for z in (-4.0, 4.0):
            celosia(g, m, (x, 0, z), (x, 16.0, z), 1.0, "naval_naranja", r=0.09, tramos=6)
        caja(g, m, x - 0.8, x + 0.8, 0.0, 0.8, -5.0, 5.0, "metal_osc")
    caja(g, m, -7.0, 7.0, 16.0, 17.6, -4.6, 4.6, "naval_naranja")
    caja(g, m, -2.0, 2.0, 17.6, 20.6, -2.5, 2.5, "chapa")
    ventanas(g, m, -1.8, 1.8, 18.6, -2.52, 3, 1.2, "cristal")
    celosia(g, m, (0, 18.5, -2.0), (0, 22.5, -22.0), 1.4, "naval_naranja", r=0.09, tramos=8)
    tubo(g, m, (0, 26.0, 0.0), (0, 22.5, -22.0), 0.05, "metal_osc", lados=3)
    tubo(g, m, (0, 20.6, 0.0), (0, 26.0, 0.0), 0.2, "naval_naranja", lados=5)
    tubo(g, m, (0, 21.6, -16.0), (0, 8.0, -16.0), 0.03, "metal_osc", lados=3)
    caja(g, m, -1.2, 1.2, 5.4, 8.0, -19.0, -13.0, "naval_azul")
    g.ancla("baliza", 0.0, 26.2, 0.0)
    g.ancla("luz", 0.0, 15.6, 0.0, 1.0, 0.9, 0.7, 44.0)
    nucleo(g, 6.0, 1.2, -5.4)
    solido(g, -6.8, -5.2, 0, 16.0, -5.0, 5.0)
    solido(g, 5.2, 6.8, 0, 16.0, -5.0, 5.0)
    return fin(g, "hf_grua_puerto", (14.0, 30.0), 26.0)


def hf_tanques():
    """Parque de tres tanques bajos con escalera en espiral y dique de contencion."""
    g = G(9302)
    m = M()
    for i, (x, z, r, h) in enumerate(((-7.5, 0.0, 5.5, 7.0), (6.0, -5.0, 4.5, 8.5), (6.5, 6.0, 4.0, 6.0))):
        cil(g, m, x, 0.0, z, r, r, h, ("blanco_sucio", "chapa", "blanco_sucio")[i], lados=16)
        cil(g, m, x, h, z, r + 0.08, r * 0.2, 0.9, "metal_viejo", lados=16)
        cil(g, m, x, h * 0.55, z, r + 0.04, r + 0.04, 0.5, ("naval_azul", "naval_rojo", "naval_amarillo")[i], lados=16)
        for j in range(10):
            a0, a1 = j * 0.5, (j + 1) * 0.5
            tubo(g, m, (x + math.cos(a0) * (r + 0.5), h * j / 10, z + math.sin(a0) * (r + 0.5)),
                 (x + math.cos(a1) * (r + 0.5), h * (j + 1) / 10, z + math.sin(a1) * (r + 0.5)), 0.08, "metal_osc", lados=3)
    for (a, b) in (((-14.5, -11.5), (12.5, -11.5)), ((12.5, -11.5), (12.5, 11.5)), ((12.5, 11.5), (-14.5, 11.5)), ((-14.5, 11.5), (-14.5, -11.5))):
        caja(g, m, min(a[0], b[0]) - 0.25, max(a[0], b[0]) + 0.25, 0.0, 1.0, min(a[1], b[1]) - 0.25, max(a[1], b[1]) + 0.25, "hormigon_viejo")
    tubo(g, m, (-2.0, 1.4, 0.0), (1.6, 1.4, -5.0), 0.3, "tubo", lados=6)
    tubo(g, m, (-2.0, 1.4, 0.0), (2.6, 1.4, 6.0), 0.3, "tubo", lados=6)
    nucleo(g, -14.9, 1.2, 0.0)
    solido(g, -13.0, -2.0, 0, 7.0, -5.5, 5.5)
    solido(g, 1.5, 10.5, 0, 8.5, -9.5, -0.5)
    solido(g, 2.5, 10.5, 0, 6.0, 2.0, 10.0)
    g.ancla("luz", -1.0, 6.0, 0.0, 1.0, 0.9, 0.7, 36.0)
    return fin(g, "hf_tanques", (28.0, 24.0), 9.4)


def hf_secadero():
    """Secadero: cuatro bastidores largos con redes y pescado al sol, y una caseta."""
    g = G(9303)
    m = M()
    for i in range(4):
        x = -6.0 + i * 4.0
        for z in (-8.0, 0.0, 8.0):
            tubo(g, m, (x - 1.0, 0, z), (x, 3.2, z), 0.08, "madera", lados=4)
            tubo(g, m, (x + 1.0, 0, z), (x, 3.2, z), 0.08, "madera", lados=4)
        tubo(g, m, (x, 3.2, -8.4), (x, 3.2, 8.4), 0.07, "madera_osc", lados=4)
        caja(g, m, x - 0.03, x + 0.03, 1.2, 3.1, -8.0, 8.0, ("lona_crema", "cuerda", "lona_vieja", "cuerda")[i])
    caja(g, m, 9.0, 13.0, 0.0, 2.8, -3.0, 3.0, "madera_clara")
    dos_aguas(g, m.hijo((11.0, 0, 0)), 4.0, 6.0, 2.8, 1.4, "oxido_claro")
    caja(g, m, 8.94, 9.0, 0.0, 2.0, -0.6, 0.6, "madera_osc")
    for z in (-6.0, 5.0):
        cil(g, m, 11.0, 0.0, z, 0.5, 0.5, 1.0, "naval_azul", lados=8)
    nucleo(g, 8.6, 1.2, 0.0)
    solido(g, 9.0, 13.0, 0, 2.8, -3.0, 3.0)
    g.ancla("luz", 8.4, 2.6, 0.0, 1.0, 0.82, 0.55, 24.0)
    return fin(g, "hf_secadero", (22.0, 17.0), 4.4)


# ============================================================ CIENCIA

def hf_cupula():
    """Observatorio: tambor de hormigon de 6 m de radio y cupula blanca con la rendija abierta."""
    g = G(9401)
    m = M()
    cil(g, m, 0.0, 0.0, 0.0, 6.2, 6.0, 5.0, "hormigon", lados=18)
    cil(g, m, 0.0, 5.0, 0.0, 6.3, 6.3, 0.5, "metal_viejo", lados=18)
    g.esfera(*m.p(0, 5.4, 0), 6.0, "blanco_tec", lados=18, anillos=8, achat=1.0)
    mr = m.hijo((0, 5.4, 0), rot(yaw=25))
    for i in range(6):
        a0, a1 = math.radians(8 + i * 14), math.radians(8 + (i + 1) * 14)
        g.hexa([mr.p(-0.9, 6.06 * math.sin(a0), -6.06 * math.cos(a0)), mr.p(0.9, 6.06 * math.sin(a0), -6.06 * math.cos(a0)),
                mr.p(0.9, 5.9 * math.sin(a0), -5.9 * math.cos(a0)), mr.p(-0.9, 5.9 * math.sin(a0), -5.9 * math.cos(a0)),
                mr.p(-0.9, 6.06 * math.sin(a1), -6.06 * math.cos(a1)), mr.p(0.9, 6.06 * math.sin(a1), -6.06 * math.cos(a1)),
                mr.p(0.9, 5.9 * math.sin(a1), -5.9 * math.cos(a1)), mr.p(-0.9, 5.9 * math.sin(a1), -5.9 * math.cos(a1))], "hueco")
    caja(g, m, -1.2, 1.2, 0.0, 2.6, -6.3, -6.0, "gris_tec")
    caja(g, m, -5.0, -1.8, 0.0, 3.2, -9.5, -6.0, "blanco_tec")
    ventanas(g, m, -4.8, -2.0, 1.4, -9.52, 3, 1.0, "luz_calida")
    g.ancla("luz", 0.0, 3.0, -6.6, 0.6, 0.8, 1.0, 32.0)
    nucleo(g, 0.0, 1.2, -6.6)
    solido(g, -6.0, 6.0, 0, 9.0, -6.0, 6.0)
    solido(g, -5.0, -1.8, 0, 3.2, -9.5, -6.0)
    return fin(g, "hf_cupula", (12.6, 16.0), 11.4)


def hf_radiotelescopio():
    """Radiotelescopio: plato de 16 m sobre montura, apuntando alto."""
    g = G(9402)
    m = M()
    cil(g, m, 0.0, 0.0, 0.0, 3.6, 3.0, 2.0, "hormigon", lados=12)
    cil(g, m, 0.0, 2.0, 0.0, 1.6, 1.3, 6.5, "blanco_tec", lados=10)
    caja(g, m, -2.4, 2.4, 8.5, 9.7, -1.2, 1.2, "gris_tec")
    mp = m.hijo((0, 10.2, 0), rot(yaw=30, pitch=-52))
    cil(g, mp, 0.0, 0.0, 0.0, 1.2, 8.0, 2.6, "blanco_tec", lados=20)
    cil(g, mp, 0.0, 2.6, 0.0, 8.0, 8.1, 0.12, "metal_viejo", lados=20)
    for k in range(3):
        a = math.tau * k / 3
        tubo(g, mp, (math.cos(a) * 6.0, 2.4, math.sin(a) * 6.0), (0, 8.2, 0), 0.07, "metal_osc", lados=4)
    cil(g, mp, 0.0, 7.8, 0.0, 0.5, 0.35, 0.9, "gris_tec", lados=8)
    for k in range(8):
        a = math.tau * k / 8
        tubo(g, mp, (math.cos(a) * 1.4, -0.1, math.sin(a) * 1.4), (math.cos(a) * 7.6, 2.4, math.sin(a) * 7.6), 0.06, "metal_osc", lados=3)
    g.ancla("baliza", 0.0, 17.5, 0.0)
    nucleo(g, 0.0, 1.2, -3.9)
    solido(g, -3.4, 3.4, 0, 9.0, -3.4, 3.4)
    g.ancla("luz", 0.0, 4.0, -4.6, 0.7, 0.85, 1.0, 30.0)
    return fin(g, "hf_radiotelescopio", (16.5, 16.5), 18.0)


def hf_modulos_lab():
    """Tres modulos de laboratorio unidos por pasillos, sobre patas, con su esclusa."""
    g = G(9403)
    m = M()
    for i, (x, z, yaw) in enumerate(((-7.0, 0.0, 0), (0.0, 0.0, 0), (7.0, 1.5, 0))):
        mm = m.hijo((x, 1.0, z), rot(yaw=yaw))
        boveda(g, mm, 5.0, 9.0, 0.0, 2.6, "blanco_tec" if i != 1 else "gris_tec", n=8, e=0.14)
        caja(g, mm, -2.5, 2.5, -0.3, 0.05, -4.5, 4.5, "gris_tec")
        for zz in (-4.5, 4.5):
            timpano(g, mm, 5.0, 0.0, 2.6, zz, "blanco_tec")
        caja(g, mm, -0.7, 0.7, 0.3, 1.4, -4.62, -4.52, "luz_calida" if i == 1 else "cristal")
        for (px, pz) in ((-2.0, -3.6), (2.0, -3.6), (2.0, 3.6), (-2.0, 3.6)):
            tubo(g, mm, (px, -1.0, pz), (px, -0.3, pz), 0.12, "metal_osc", lados=5)
        cil(g, mm, 0.0, 2.6, 2.0, 0.5, 0.4, 0.5, "naranja_tec", lados=8)
    caja(g, m, -4.6, -2.4, 1.0, 3.0, -1.0, 1.0, "gris_tec")
    caja(g, m, 2.4, 4.6, 1.0, 3.0, -0.4, 1.6, "gris_tec")
    caja(g, m, -8.0, -6.0, 0.9, 3.2, -6.4, -4.5, "naranja_tec")
    caja(g, m, -7.6, -6.4, 0.0, 0.9, -7.6, -6.4, "metal_osc")
    g.ancla("luz", -7.0, 3.4, -6.6, 0.7, 0.85, 1.0, 28.0)
    nucleo(g, -7.0, 1.6, -6.8)
    solido(g, -9.5, 9.5, 0, 3.6, -4.5, 6.0)
    return fin(g, "hf_modulos_lab", (20.0, 14.0), 4.4)


def hf_mastil_sensores():
    """Mastil de sensores de 30 m con vientos, anemometros y tres platos."""
    g = G(9404)
    m = M()
    H = 30.0
    celosia(g, m, (0, 0, 0), (0, H, 0), 0.9, "blanco_sucio", r=0.06, tramos=14)
    for k in range(3):
        a = math.tau * k / 3
        for y in (12.0, 24.0):
            tubo(g, m, (0, y, 0), (math.cos(a) * 11.0, 0.0, math.sin(a) * 11.0), 0.025, "metal_osc", lados=3)
        caja(g, m, math.cos(a) * 11.0 - 0.5, math.cos(a) * 11.0 + 0.5, 0.0, 0.5, math.sin(a) * 11.0 - 0.5, math.sin(a) * 11.0 + 0.5, "hormigon")
    for (y, yaw) in ((18.0, 20), (22.0, 150), (26.0, 260)):
        md = m.hijo((0, y, 0), rot(yaw=yaw, pitch=90))
        cil(g, md, 0.0, 0.6, 0.0, 0.2, 1.2, 0.5, "blanco_tec", lados=10)
    for y in (10.0, 20.0, H):
        tubo(g, m, (-1.6, y, 0), (1.6, y, 0), 0.04, "metal_osc", lados=3)
        for x in (-1.6, 1.6):
            cil(g, m, x, y, 0.0, 0.18, 0.18, 0.3, "gris_tec", lados=6)
    caja(g, m, -1.4, 1.4, 0.0, 2.2, 1.0, 3.4, "blanco_tec")
    g.ancla("baliza", 0.0, H + 0.4, 0.0)
    nucleo(g, 0.0, 1.2, 0.8)
    solido(g, -0.6, 0.6, 0, H, -0.6, 0.6)
    solido(g, -1.4, 1.4, 0, 2.2, 1.0, 3.4)
    g.ancla("luz", 0.0, 2.6, 2.2, 0.7, 0.85, 1.0, 22.0)
    return fin(g, "hf_mastil_sensores", (6.0, 6.0), H + 0.6)


# ============================================================ LOGISTICA

def hf_almacen():
    """Nave almacen de 18 x 30 m con cubierta curva, tres portones y muelle de carga."""
    g = G(9501)
    m = M()
    caja(g, m, -9.0, 9.0, 0.0, 6.0, -15.0, 15.0, "chapa")
    boveda(g, m, 18.6, 30.6, 6.0, 3.4, "metal_viejo", n=8, e=0.2)
    for z in (-15.0, 15.0):
        timpano(g, m, 18.0, 6.0, 3.3, z, "chapa")
    for x in (-5.5, 0.0, 5.5):
        porton(g, m, x, -15.05, 4.2, 4.8, "naval_azul")
    caja(g, m, -9.0, 9.0, 0.0, 1.1, -18.0, -15.0, "hormigon_viejo")
    caja(g, m, -9.0, 9.0, 5.0, 5.3, -18.4, -15.0, "oxido_claro")
    caja(g, m, -8.4, 8.4, 4.9, 5.0, -17.0, -16.6, "luz_calida")
    for x in (-8.6, 8.6):
        tubo(g, m, (x, 1.1, -18.0), (x, 5.0, -18.0), 0.1, "metal_osc", lados=4)
    caja(g, m, -9.04, -9.0, 3.4, 4.6, -12.0, 12.0, "cristal")
    caja(g, m, 9.0, 9.04, 3.4, 4.6, -12.0, 12.0, "cristal")
    for x in (-6.0, 6.0):
        g.ancla("luz", x, 4.7, -17.0, 1.0, 0.86, 0.6, 40.0)
    nucleo(g, 8.2, 2.3, -18.2)
    solido(g, -9.0, 9.0, 0, 8.0, -15.0, 15.0)
    solido(g, -9.0, 9.0, 0, 1.1, -18.0, -15.0)
    return fin(g, "hf_almacen", (19.0, 34.0), 9.4)


def hf_deposito_comb():
    """Deposito de combustible: dos tanques tumbados sobre cunas, surtidor con marquesina y cuba."""
    g = G(9502)
    m = M()
    for x in (-3.2, 3.2):
        mt = m.hijo((x, 3.0, 3.0), rot(pitch=90))
        cil(g, mt, 0.0, -6.0, 0.0, 2.2, 2.2, 12.0, "blanco_sucio", lados=14)
        cil(g, mt, 0.0, -6.4, 0.0, 1.5, 2.2, 0.4, "blanco_sucio", lados=14)
        cil(g, mt, 0.0, 6.0, 0.0, 2.2, 1.5, 0.4, "blanco_sucio", lados=14)
        cil(g, mt, 0.0, -1.0, 0.0, 2.24, 2.24, 2.0, "naval_rojo", lados=14)
        for z in (-1.5, 7.5):
            caja(g, m, x - 2.0, x + 2.0, 0.0, 1.4, z - 0.4, z + 0.4, "hormigon_viejo")
    for (a, b) in (((-7.0, -4.5), (7.0, -4.5)), ((7.0, -4.5), (7.0, 10.5)), ((7.0, 10.5), (-7.0, 10.5)), ((-7.0, 10.5), (-7.0, -4.5))):
        caja(g, m, min(a[0], b[0]) - 0.2, max(a[0], b[0]) + 0.2, 0.0, 0.8, min(a[1], b[1]) - 0.2, max(a[1], b[1]) + 0.2, "hormigon_viejo")
    caja(g, m, -5.0, 5.0, 4.4, 4.8, -13.0, -7.0, "naval_rojo")
    for x in (-4.4, 4.4):
        tubo(g, m, (x, 0, -10.0), (x, 4.4, -10.0), 0.18, "blanco_sucio", lados=6)
    for x in (-1.5, 1.5):
        caja(g, m, x - 0.4, x + 0.4, 0.0, 1.8, -10.4, -9.6, "naval_amarillo")
    caja(g, m, -5.0, 5.0, 4.3, 4.4, -13.0, -7.0, "luz_calida")
    g.ancla("luz", 0.0, 4.0, -10.0, 1.0, 0.9, 0.7, 40.0)
    nucleo(g, 0.0, 1.2, -10.8)
    solido(g, -5.4, 5.4, 0, 5.2, -3.4, 9.4)
    solido(g, -1.9, 1.9, 0, 1.8, -10.4, -9.6)
    return fin(g, "hf_deposito_comb", (14.6, 24.0), 5.4)


def hf_pista():
    """Losa de aterrizaje de 22 x 22 m con marcas y balizas en las esquinas (se pisa)."""
    g = G(9503)
    m = M()
    caja(g, m, -11.0, 11.0, -3.5, 0.12, -11.0, 11.0, "hormigon_osc")
    for (x0, x1, z0, z1) in ((-10.4, 10.4, -10.4, -9.9), (-10.4, 10.4, 9.9, 10.4), (-10.4, -9.9, -10.4, 10.4), (9.9, 10.4, -10.4, 10.4)):
        caja(g, m, x0, x1, 0.12, 0.14, z0, z1, "franja_aviso")
    caja(g, m, -3.0, 3.0, 0.12, 0.14, -0.4, 0.4, "pintura_blanca")
    caja(g, m, -3.0, -2.2, 0.12, 0.14, -4.0, 4.0, "pintura_blanca")
    caja(g, m, 2.2, 3.0, 0.12, 0.14, -4.0, 4.0, "pintura_blanca")
    for (x, z) in ((-10.6, -10.6), (10.6, -10.6), (10.6, 10.6), (-10.6, 10.6)):
        cil(g, m, x, 0.1, z, 0.18, 0.18, 0.5, "baliza_roja", lados=6)
        g.ancla("luz", x, 0.7, z, 1.0, 0.2, 0.1, 9.0)
    return fin(g, "hf_pista", (22.0, 22.0), 0.7)


def hf_contenedores():
    """Pila de once contenedores de colores, en tres alturas."""
    g = G(9504)
    rnd = random.Random(9504)
    m = M()
    colores = ("naval_azul", "naval_rojo", "naval_naranja", "chapa_verde", "naval_amarillo", "blanco_sucio", "oxido_claro")
    for (x, y, z, yaw) in ((-4.0, 0, -3.2, 0), (-4.0, 0, 0.0, 0), (-4.0, 0, 3.2, 0), (4.0, 0, -3.2, 0), (4.0, 0, 0.0, 0), (4.0, 0, 3.4, 4),
                           (-4.0, 2.6, -1.6, 0), (-4.0, 2.6, 1.7, 0), (4.0, 2.6, -1.6, 0), (4.2, 2.6, 2.0, -6), (-4.0, 5.2, 0.0, 3)):
        mc = m.hijo((x, y, z), rot(yaw=yaw))
        caja(g, mc, -3.05, 3.05, 0.0, 2.55, -1.25, 1.25, rnd.choice(colores))
        caja(g, mc, 3.05, 3.1, 0.2, 2.35, -1.1, 1.1, "metal_osc")
    solido(g, -7.1, -0.9, 0, 5.2, -4.5, 4.5)
    solido(g, 0.9, 7.2, 0, 5.2, -4.5, 4.7)
    g.ancla("luz", 0.0, 6.0, 0.0, 1.0, 0.9, 0.7, 30.0)
    return fin(g, "hf_contenedores", (14.6, 9.6), 7.8)


# ============================================================ COLONOS

def hf_casa():
    """Casa de colono: prefabricada de dos cuerpos con porche, chimenea, deposito y paneles en el tejado."""
    g = G(9601)
    m = M()
    caja(g, m, -5.0, 5.0, 0.3, 3.4, -4.0, 4.0, "blanco_sucio")
    dos_aguas(g, m.hijo(R=rot(yaw=90)), 8.0, 10.0, 3.4, 2.2, "naval_rojo", vuelo=0.5)
    for x in (-5.0, 5.0):
        poli(g, m.hijo((x, 0, 0), rot(yaw=90)), [(-4.0, 3.4), (4.0, 3.4), (0, 5.6)], 0.2, "blanco_sucio")
    caja(g, m, -5.0, 5.0, 0.0, 0.3, -6.4, 4.0, "hormigon")
    caja(g, m, -5.2, 5.2, 3.0, 3.2, -6.6, -4.0, "madera")
    for x in (-4.8, 0.0, 4.8):
        tubo(g, m, (x, 0.3, -6.3), (x, 3.0, -6.3), 0.09, "madera_osc", lados=4)
    caja(g, m, -0.6, 0.6, 0.3, 2.5, -4.06, -4.0, "madera_osc")
    for x in (-3.2, 3.2):
        caja(g, m, x - 0.8, x + 0.8, 1.4, 2.6, -4.06, -4.0, "luz_calida" if x > 0 else "cristal")
        caja(g, m, x - 0.8, x + 0.8, 1.4, 2.6, 4.0, 4.06, "cristal")
    cil(g, m, 3.4, 4.0, 1.2, 0.3, 0.3, 2.4, "piedra", lados=6)
    mp = m.hijo((-2.0, 4.55, -2.2), rot(pitch=-28.8))
    caja(g, mp, -2.0, 2.0, 0.0, 0.08, -1.4, 1.4, "panel_solar")
    cil(g, m, 6.4, 0.0, 2.0, 1.1, 1.1, 2.6, "naval_azul", lados=10)
    g.ancla("luz", 0.0, 2.7, -5.2, 1.0, 0.82, 0.55, 28.0)
    fx(g, 3.4, 6.5, 1.2, "humo")
    nucleo(g, 1.2, 1.4, -4.4)
    solido(g, -5.0, 5.0, 0, 3.4, -4.0, 4.0)
    return fin(g, "hf_casa", (13.0, 11.0), 6.4)


def hf_aerogenerador():
    """Aerogenerador de 26 m con tres palas."""
    g = G(9602)
    m = M()
    H = 26.0
    cil(g, m, 0.0, 0.0, 0.0, 1.5, 1.5, 0.6, "hormigon", lados=12)
    cil(g, m, 0.0, 0.6, 0.0, 0.9, 0.45, H - 0.6, "blanco_tec", lados=12)
    caja(g, m, -0.8, 0.8, H - 0.2, H + 1.4, -1.4, 2.6, "blanco_tec")
    mr = m.hijo((0, H + 0.6, -1.9), rot(roll=17))
    cil(g, mr.hijo(R=rot(pitch=90)), 0.0, -0.5, 0.0, 0.7, 0.3, 1.0, "gris_tec", lados=10)
    for k in range(3):
        mb = mr.hijo(R=rot(roll=120 * k))
        g.hexa([mb.p(-0.55, 0.6, 0.12), mb.p(0.55, 0.6, 0.12), mb.p(0.55, 0.6, -0.12), mb.p(-0.55, 0.6, -0.12),
                mb.p(-0.12, 11.5, 0.05), mb.p(0.12, 11.5, 0.05), mb.p(0.12, 11.5, -0.05), mb.p(-0.12, 11.5, -0.05)], "blanco_sucio")
    g.ancla("baliza", 0.0, H + 1.6, 0.0)
    nucleo(g, 0.0, 1.2, -1.2)
    solido(g, -0.9, 0.9, 0, H, -0.9, 0.9)
    return fin(g, "hf_aerogenerador", (5.0, 5.0), H + 12.0)


def hf_cobertizo():
    """Cobertizo abierto de chapa con un tractor, balas de paja y aperos."""
    g = G(9603)
    m = M()
    for x in (-6.0, 0.0, 6.0):
        tubo(g, m, (x, 0, -4.0), (x, 4.6, -4.0), 0.14, "madera_osc", lados=5)
        tubo(g, m, (x, 0, 4.0), (x, 3.4, 4.0), 0.14, "madera_osc", lados=5)
    g.hexa([m.p(-6.8, 3.4, 4.6), m.p(6.8, 3.4, 4.6), m.p(6.8, 4.6, -4.6), m.p(-6.8, 4.6, -4.6),
            m.p(-6.8, 3.55, 4.6), m.p(6.8, 3.55, 4.6), m.p(6.8, 4.75, -4.6), m.p(-6.8, 4.75, -4.6)], "oxido_claro")
    caja(g, m, -6.0, 6.0, 0.0, 3.3, 3.9, 4.1, "madera")
    mt = m.hijo((-3.0, 0, -0.5), rot(yaw=12))
    for x in (-0.95, 0.95):
        cil(g, mt.hijo((x, 0.9, 1.0), rot(roll=90)), 0, -0.25, 0, 0.9, 0.9, 0.5, "goma", lados=12)
        cil(g, mt.hijo((x, 0.5, -1.4), rot(roll=90)), 0, -0.15, 0, 0.5, 0.5, 0.3, "goma", lados=10)
    caja(g, mt, -0.6, 0.6, 0.7, 1.6, -2.0, 0.4, "chapa_verde")
    caja(g, mt, -0.75, 0.75, 1.2, 2.7, 0.2, 1.6, "chapa_verde")
    caja(g, mt, -0.7, 0.7, 1.9, 2.6, 0.14, 0.2, "cristal")
    tubo(g, mt, (0.4, 1.6, -1.6), (0.4, 2.6, -1.6), 0.06, "metal_osc", lados=4)
    for (x, z) in ((2.6, 1.8), (4.0, 1.8), (3.3, 0.4), (3.3, 1.6)):
        cil(g, m.hijo((x, 0.7 if (x, z) != (3.3, 1.6) else 2.0, z), rot(pitch=90)), 0, -0.6, 0, 0.7, 0.7, 1.2, "lona_amarilla", lados=10)
    nucleo(g, -3.0, 1.2, -2.8)
    solido(g, -4.0, -2.0, 0, 2.7, -2.5, 1.2)
    solido(g, 2.0, 4.7, 0, 2.7, -0.3, 2.6)
    g.ancla("luz", 0.0, 3.0, 0.0, 1.0, 0.82, 0.55, 26.0)
    return fin(g, "hf_cobertizo", (13.6, 9.2), 4.8)


# ============================================================ FRONTERA

def hf_torre_vigia():
    """Torre de vigia de 16 m: celosia, caseta acristalada con voladizo, foco y antena."""
    g = G(9701)
    m = M()
    for (x, z) in ((-2.0, -2.0), (2.0, -2.0), (2.0, 2.0), (-2.0, 2.0)):
        tubo(g, m, (x, 0, z), (x * 0.7, 12.0, z * 0.7), 0.16, "militar_gris", lados=5)
    for y in (3.0, 6.0, 9.0, 12.0):
        s = 2.0 - 0.6 * y / 12.0
        for (a, b) in (((-s, -s), (s, -s)), ((s, -s), (s, s)), ((s, s), (-s, s)), ((-s, s), (-s, -s))):
            tubo(g, m, (a[0], y, a[1]), (b[0], y, b[1]), 0.07, "metal_osc", lados=4)
            if y > 3.0:
                tubo(g, m, (a[0] * 1.08, y - 3.0, a[1] * 1.08), (b[0], y, b[1]), 0.05, "metal_osc", lados=3)
    caja(g, m, -2.8, 2.8, 12.0, 12.3, -2.8, 2.8, "metal_osc")
    caja(g, m, -2.2, 2.2, 12.3, 13.4, -2.2, 2.2, "militar_verde")
    caja(g, m, -2.2, 2.2, 13.4, 14.5, -2.2, 2.2, "cristal")
    caja(g, m, -1.6, 1.6, 14.3, 14.5, -2.24, -2.2, "luz_calida")
    caja(g, m, -2.7, 2.7, 14.5, 14.8, -2.7, 2.7, "militar_gris")
    for (x, z) in ((-2.75, -2.75), (2.75, -2.75), (2.75, 2.75), (-2.75, 2.75)):
        tubo(g, m, (x, 12.3, z), (x, 13.3, z), 0.04, "metal_osc", lados=3)
    for (a, b) in (((-2.75, -2.75), (2.75, -2.75)), ((2.75, -2.75), (2.75, 2.75)), ((2.75, 2.75), (-2.75, 2.75)), ((-2.75, 2.75), (-2.75, -2.75))):
        tubo(g, m, (a[0], 13.3, a[1]), (b[0], 13.3, b[1]), 0.04, "metal_osc", lados=3)
    cil(g, m.hijo((1.6, 15.2, -1.6), rot(pitch=70)), 0.0, 0.0, 0.0, 0.3, 0.5, 0.7, "metal_osc", lados=8)
    tubo(g, m, (-1.6, 14.8, 1.6), (-1.6, 19.0, 1.6), 0.05, "metal_osc", lados=3)
    for i in range(6):
        tubo(g, m, (0.3, i * 2.0, -2.3 + i * 0.1), (0.3, i * 2.0 + 2.0, -2.2 + i * 0.1), 0.04, "metal_osc", lados=3)
    g.ancla("baliza", -1.6, 19.2, 1.6)
    g.ancla("luz", 1.6, 15.0, -1.8, 1.0, 0.97, 0.88, 44.0)
    nucleo(g, 0.0, 1.2, -2.6)
    solido(g, -2.0, 2.0, 0, 14.8, -2.0, 2.0)
    return fin(g, "hf_torre_vigia", (6.0, 6.0), 19.0)


def hf_barracon():
    """Barracon alargado de chapa curva, con sacos terreros en la puerta y generador."""
    g = G(9702)
    m = M()
    boveda(g, m, 7.0, 20.0, 0.4, 3.6, "militar_verde", n=8, e=0.16)
    caja(g, m, -3.5, 3.5, 0.0, 0.4, -10.0, 10.0, "hormigon_viejo")
    for z in (-10.0, 10.0):
        timpano(g, m, 7.0, 0.4, 3.5, z, "militar_arena")
    caja(g, m, -0.7, 0.7, 0.4, 2.5, -10.12, -10.0, "militar_gris")
    caja(g, m, -0.9, 0.9, 2.6, 2.8, -10.14, -10.0, "luz_calida")
    for z in (-6.0, -2.0, 2.0, 6.0):
        for x in (-3.2, 3.2):
            caja(g, m, x - 0.25, x + 0.25, 1.3, 2.1, z - 0.6, z + 0.6, "cristal")
    for i in range(5):
        for j in range(3 - (1 if i in (0, 4) else 0)):
            caja(g, m, 1.4 + i * 0.75, 2.1 + i * 0.75, j * 0.35, j * 0.35 + 0.33, -11.6, -11.0, "lona_parda")
            caja(g, m, -5.1 + i * 0.75, -4.4 + i * 0.75, j * 0.35, j * 0.35 + 0.33, -11.6, -11.0, "lona_parda")
    caja(g, m, 4.2, 6.2, 0.0, 1.5, 4.0, 6.4, "militar_gris")
    tubo(g, m, (5.2, 1.5, 5.2), (5.2, 2.6, 5.2), 0.1, "oxido_osc", lados=5)
    g.ancla("luz", 0.0, 3.0, -10.6, 1.0, 0.86, 0.6, 28.0)
    nucleo(g, 1.1, 1.3, -10.4)
    solido(g, -3.5, 3.5, 0, 3.4, -10.0, 10.0)
    solido(g, 4.2, 6.2, 0, 1.5, 4.0, 6.4)
    return fin(g, "hf_barracon", (12.0, 22.0), 4.2)


def hf_radar():
    """Radar de vigilancia: antena de rejilla sobre torre baja y caseta de equipos."""
    g = G(9703)
    m = M()
    caja(g, m, -3.0, 3.0, 0.0, 3.4, -2.5, 2.5, "militar_gris")
    caja(g, m, -3.2, 3.2, 3.4, 3.7, -2.7, 2.7, "metal_osc")
    cil(g, m, 0.0, 3.7, 0.0, 0.9, 0.7, 5.0, "militar_gris", lados=10)
    mr = m.hijo((0, 9.4, 0), rot(yaw=35))
    cil(g, mr, 0.0, -0.7, 0.0, 0.6, 0.6, 0.7, "metal_osc", lados=8)
    for i in range(7):
        y = i * 0.75
        w = 5.5 * math.sqrt(max(0.05, 1 - ((y - 2.25) / 2.6) ** 2))
        caja(g, mr, -w, w, y, y + 0.1, -0.2 - 0.12 * (y - 2.25) ** 2, -0.05 - 0.12 * (y - 2.25) ** 2, "metal_viejo")
    for x in (-4.0, -2.0, 0.0, 2.0, 4.0):
        tubo(g, mr, (x, 0.3, -0.6), (x, 4.4, -0.6), 0.05, "metal_osc", lados=3)
    tubo(g, mr, (0, 2.2, -0.6), (0, 2.2, -3.0), 0.07, "metal_osc", lados=4)
    caja(g, mr, -0.4, 0.4, 1.9, 2.5, -3.3, -2.9, "militar_gris")
    caja(g, m, -0.6, 0.6, 0.0, 2.2, -2.56, -2.5, "metal_osc")
    g.ancla("baliza", 0.0, 14.4, 0.0)
    nucleo(g, 1.2, 1.2, -2.9)
    solido(g, -3.0, 3.0, 0, 3.7, -2.5, 2.5)
    solido(g, -0.9, 0.9, 3.7, 9.0, -0.9, 0.9)
    g.ancla("luz", 0.0, 3.0, -3.4, 1.0, 0.9, 0.7, 28.0)
    return fin(g, "hf_radar", (11.0, 11.0), 14.4)


def hf_muro():
    """Tramo de muro perimetral de 14 m: paneles de hormigon con alambre arriba y un bloque de sacos."""
    g = G(9704)
    m = M()
    for i in range(7):
        x = -7.0 + i * 2.0
        caja(g, m, x + 0.03, x + 1.97, 0.0, 3.0, -0.18, 0.18, "hormigon_viejo" if i % 3 else "hormigon_mancha")
        tubo(g, m, (x, 0, 0), (x, 3.5, 0), 0.08, "metal_osc", lados=4)
    tubo(g, m, (7.0, 0, 0), (7.0, 3.5, 0), 0.08, "metal_osc", lados=4)
    for y in (3.15, 3.4):
        tubo(g, m, (-7.0, y, 0), (7.0, y, 0), 0.025, "metal_viejo", lados=3)
    solido(g, -7.0, 7.0, 0, 3.0, -0.2, 0.2)
    return fin(g, "hf_muro", (14.2, 0.8), 3.6)


PIEZAS = [(f.__name__, f) for f in (
    hf_planta_mineral, hf_cinta, hf_tolva_carga, hf_acopio,
    hf_granero, hf_silos_grano, hf_invernadero, hf_deposito_agua, hf_campo,
    hf_grua_puerto, hf_tanques, hf_secadero,
    hf_cupula, hf_radiotelescopio, hf_modulos_lab, hf_mastil_sensores,
    hf_almacen, hf_deposito_comb, hf_pista, hf_contenedores,
    hf_casa, hf_aerogenerador, hf_cobertizo,
    hf_torre_vigia, hf_barracon, hf_radar, hf_muro,
)]
SUELO = ["hf_campo", "hf_pista"]

if not globals().get("SOLO_CONSTRUIR"):
    principal("funcional", "hf_", PIEZAS, SUELO)
