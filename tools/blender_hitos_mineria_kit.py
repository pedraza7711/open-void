# KIT DE LOS HITOS: MINERIA Y OBRA (hm_)
#
# Explotaciones y obras que se pararon: bocaminas (de madera y de hormigon) con sus vagonetas y railes,
# escombreras, castilletes de pozo con su torno, excavadoras, volquetes y bulldozers, gruas (de torre
# y moviles), estructuras de acero a medio montar, oleoductos con un tramo reventado, bombas de
# balancin, depositos y la caseta de obra. Lo alto (castillete, grua, balancin) se ve de lejos.
# Recetas en server/hitos_recetas/mineria.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_mineria_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def _monticulo(g, m, rnd, r, h, k=("tierra", "tierra_osc", "roca"), n=6):
    """Montículo de tierra de una pieza (envolvente de puntos) con unas rocas encima."""
    roca(g, m, 0, -h * 0.25, 0, r, h * 1.25, r * 0.9, k[0], rnd.randint(1, 99999), n=40)
    for i in range(n):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0.3, 0.9) * r
        s = rnd.uniform(0.5, 1.2)
        y = h * (1.0 - (d / r) ** 2) * 0.8
        roca(g, m, math.cos(a) * d, y, math.sin(a) * d * 0.9, s, s * 0.7, s, rnd.choice(k), rnd.randint(1, 99999), n=10)


def hm_bocamina_a():
    """Bocamina de madera excavada en un monticulo: marcos de entibado, la boca negra y los railes saliendo."""
    g = G(8101)
    rnd = random.Random(8101)
    m = M()
    _monticulo(g, M((0, 0, 4.0)), rnd, 6.5, 6.0)
    caja(g, m, -1.6, 1.6, 0.0, 2.8, 0.2, 3.0, "hueco")
    for z in (0.0, 1.2):
        for x in (-1.7, 1.7):
            tubo(g, m, (x, -0.2, z), (x, 3.0, z), 0.16, "tronco", lados=6)
        tubo(g, m, (-1.9, 3.0, z), (1.9, 3.0, z), 0.18, "tronco", lados=6)
    caja(g, m.hijo((0, 3.4, -0.3), rot(roll=-4)), -1.4, 1.4, 0.0, 0.6, -0.05, 0.0, "madera_clara")
    for x in (-0.55, 0.55):
        tubo(g, m, (x, 0.05, 2.5), (x, 0.05, -6.0), 0.05, "oxido_osc", lados=4)
    for z in range(-6, 3):
        caja(g, m, -0.8, 0.8, 0.0, 0.06, z - 0.1, z + 0.1, "madera_osc")
    g.ancla("luz", 1.9, 2.6, -0.3, 1.0, 0.65, 0.3, 7.0)
    nucleo(g, 0.0, 1.0, -0.6)
    solido(g, -6.5, 6.5, 0, 5.0, 1.0, 10.5)
    return fin(g, "hm_bocamina_a", (13.0, 17.0), 6.5)


def hm_bocamina_b():
    """Bocamina industrial: portal de hormigon en la ladera, puerta de chapa a medio abrir y cartel."""
    g = G(8102)
    rnd = random.Random(8102)
    m = M()
    _monticulo(g, M((0, 0, 5.0)), rnd, 7.5, 7.0, k=("roca", "roca_gris", "tierra_osc"))
    caja(g, m, -3.0, 3.0, 0.0, 4.6, -0.5, 1.6, "hormigon_viejo")
    caja(g, m, -2.0, 2.0, 0.0, 3.4, -0.6, 1.7, "hueco")
    caja(g, m.hijo((-2.0, 0, -0.55), rot(yaw=-35)), 0.0, 2.0, 0.0, 3.3, -0.05, 0.05, "naval_amarillo")
    caja(g, m, -3.2, 3.2, 4.6, 5.0, -0.7, 1.8, "hormigon_mancha")
    caja(g, m, -1.4, 1.4, 3.6, 4.3, -0.62, -0.55, "blanco_sucio")
    for i in range(4):
        caja(g, m, -1.3 + i * 0.7, -0.9 + i * 0.7, 3.65, 3.75, -0.64, -0.62, "franja_aviso")
    for x in (-0.55, 0.55):
        tubo(g, m, (x, 0.05, 1.4), (x, 0.05, -7.0), 0.05, "oxido_osc", lados=4)
    for z in range(-7, 2):
        caja(g, m, -0.8, 0.8, 0.0, 0.06, z - 0.1, z + 0.1, "hormigon_viejo")
    nucleo(g, 0.0, 1.0, -0.8)
    solido(g, -7.5, 7.5, 0, 5.0, -0.5, 12.0)
    return fin(g, "hm_bocamina_b", (15.0, 19.0), 7.5)


def _vagoneta(g, m, k="oxido_claro", carga=True):
    g.hexa([m.p(-0.7, 0.4, -1.0), m.p(0.7, 0.4, -1.0), m.p(0.7, 0.4, 1.0), m.p(-0.7, 0.4, 1.0),
            m.p(-0.9, 1.3, -1.2), m.p(0.9, 1.3, -1.2), m.p(0.9, 1.3, 1.2), m.p(-0.9, 1.3, 1.2)], k)
    for x in (-0.55, 0.55):
        for z in (-0.6, 0.6):
            cil(g, m.hijo((x, 0.25, z), rot(roll=90)), 0, -0.06, 0, 0.22, 0.22, 0.12, "metal_osc", lados=8)
    if carga:
        g.esfera(*m.p(0, 1.25, 0), 0.75, "roca", lados=8, anillos=4, achat=0.45)


def hm_vagoneta_a():
    g = G(8111)
    _vagoneta(g, M())
    solido(g, -0.9, 0.9, 0, 1.4, -1.2, 1.2)
    return fin(g, "hm_vagoneta_a", (2.0, 2.6), 1.6)


def hm_vagoneta_b():
    """Volcada, con la carga desparramada."""
    g = G(8112)
    rnd = random.Random(8112)
    _vagoneta(g, M((0, 0.9, 0), rot(roll=95)), k="oxido_osc", carga=False)
    for i in range(6):
        roca(g, M(), rnd.uniform(-2.2, -0.6), 0.15, rnd.uniform(-1.0, 1.0), 0.35, 0.25, 0.35, "roca", 8120 + i, n=8)
    solido(g, -1.4, 0.9, 0, 1.8, -1.2, 1.2)
    return fin(g, "hm_vagoneta_b", (4.0, 2.6), 1.9)


def hm_railes():
    """Tramo de via estrecha suelto, con una traviesa levantada (se pisa)."""
    g = G(8113)
    m = M()
    for x in (-0.55, 0.55):
        tubo(g, m, (x, 0.08, -5.0), (x, 0.08, 5.0), 0.05, "oxido_osc", lados=4)
    for i in range(11):
        z = -5.0 + i
        caja(g, M((0, 0, z), rot(yaw=(14 if i == 6 else 0))), -0.8, 0.8, 0.0, 0.06, -0.1, 0.1, "madera_osc")
    return fin(g, "hm_railes", (1.8, 10.4), 0.2)


def hm_escombrera():
    """Monton alto de esteril: se ve de lejos."""
    g = G(8114)
    rnd = random.Random(8114)
    _monticulo(g, M(), rnd, 7.0, 6.0, k=("roca_gris", "tierra_osc", "roca", "estrato_osc"), n=20)
    solido(g, -5.0, 5.0, 0, 4.5, -5.0, 5.0)
    return fin(g, "hm_escombrera", (15.0, 15.0), 7.5)


def hm_castillete():
    """Castillete de pozo: estructura de acero de 16 m con dos poleas y el tirante inclinado."""
    g = G(8121)
    m = M()
    H = 16.0
    for x in (-1.8, 1.8):
        for z in (-1.8, 1.8):
            tubo(g, m, (x, -0.5, z), (x * 0.55, H, z * 0.55), 0.14, "naval_rojo", lados=5)
    for i in range(1, 5):
        y = H * i / 5
        s = 1.8 - 1.8 * 0.45 * y / H
        for (a, b) in (((-s, -s), (s, -s)), ((s, -s), (s, s)), ((s, s), (-s, s)), ((-s, s), (-s, -s))):
            tubo(g, m, (a[0], y, a[1]), (b[0], y, b[1]), 0.06, "metal_osc", lados=4)
    caja(g, m, -1.3, 1.3, H, H + 0.3, -1.3, 1.3, "metal_viejo")
    for x in (-0.6, 0.6):
        cil(g, m.hijo((x, H + 1.3, 0), rot(roll=90)), 0, -0.1, 0, 1.0, 1.0, 0.2, "metal_osc", lados=14)
    tubo(g, m, (0, H, 0), (0, 2.0, 12.0), 0.18, "naval_rojo", lados=5)
    tubo(g, m, (0.6, H + 1.3, 0), (0.6, 2.5, 11.0), 0.02, "metal_osc", lados=3)
    tubo(g, m, (-0.6, H + 1.3, 0), (-0.6, 2.5, 11.0), 0.02, "metal_osc", lados=3)
    cil(g, m, 0, -0.3, 0, 2.6, 2.6, 0.6, "hormigon_viejo", lados=12)
    caja(g, m, -1.2, 1.2, 0.0, 0.3, -1.2, 1.2, "hueco")
    nucleo(g, 0.0, 1.0, -2.8)
    solido(g, -1.8, 1.8, 0, H, -1.8, 1.8)
    return fin(g, "hm_castillete", (5.4, 14.0), H + 2.4)


def hm_torno():
    """Casa del torno: nave de chapa con el tambor dentro y la chimenea."""
    g = G(8122)
    m = M()
    caja(g, m, -3.0, 3.0, 0.0, 3.6, -2.5, 2.5, "oxido_claro")
    g.hexa([m.p(-3.2, 3.6, -2.7), m.p(3.2, 3.6, -2.7), m.p(3.2, 3.6, 2.7), m.p(-3.2, 3.6, 2.7),
            m.p(-3.2, 3.62, -2.7), m.p(3.2, 3.62, -2.7), m.p(0, 4.6, 2.7), m.p(0, 4.6, -2.7)], "chapa")
    caja(g, m, -1.0, 1.0, 1.2, 2.6, -2.55, -2.45, "hueco")
    cil(g, m.hijo((0, 1.9, -2.3), rot(roll=90)), 0, -0.8, 0, 0.6, 0.6, 1.6, "metal_osc", lados=12)
    cil(g, m, 2.2, 3.6, 1.6, 0.3, 0.25, 3.4, "oxido_osc", lados=8)
    caja(g, m, -0.6, 0.6, 0.0, 2.1, -2.55, -2.5, "chapa_pintada")
    nucleo(g, 0.0, 1.0, -2.7)
    solido(g, -3.0, 3.0, 0, 4.0, -2.5, 2.5)
    return fin(g, "hm_torno", (6.6, 5.6), 7.0)


def _orugas(g, m, L, w, k="metal_osc"):
    for x in (-w / 2, w / 2):
        caja(g, m, x - 0.35, x + 0.35, 0.0, 0.9, -L / 2, L / 2, k)
        for z in (-L / 2, L / 2):
            cil(g, m.hijo((x, 0.45, z), rot(roll=90)), 0, -0.36, 0, 0.45, 0.45, 0.72, k, lados=10)


def hm_excavadora_a():
    """Excavadora de cadenas con el brazo apoyado y la cuchara en el suelo."""
    g = G(8131)
    m = M()
    _orugas(g, m, 4.2, 2.6)
    caja(g, m, -1.5, 1.5, 0.9, 2.3, -1.6, 2.2, "naval_amarillo")
    caja(g, m, -1.5, -0.3, 2.3, 3.6, -1.6, 0.0, "naval_amarillo")
    caja(g, m, -1.4, -0.4, 2.5, 3.4, -1.65, -1.55, "cristal_roto")
    caja(g, m, -1.6, 1.6, 0.9, 2.2, 2.2, 2.9, "metal_osc")
    tubo(g, m, (0.6, 2.0, -1.4), (0.6, 5.2, -4.4), 0.3, "naval_amarillo", lados=6)
    tubo(g, m, (0.6, 5.2, -4.4), (0.6, 1.0, -7.0), 0.25, "naval_amarillo", lados=6)
    caja(g, M((0.6, 0.0, -7.4), rot(pitch=20)), -0.7, 0.7, 0.0, 0.9, -0.5, 0.5, "metal_osc")
    tubo(g, m, (0.6, 2.4, -1.2), (0.6, 4.6, -3.6), 0.1, "metal_viejo", lados=5)
    nucleo(g, -1.0, 1.4, -1.7)
    solido(g, -1.6, 1.6, 0, 3.6, -2.1, 2.9)
    return fin(g, "hm_excavadora_a", (3.6, 10.6), 5.6)


def hm_excavadora_b():
    """Otra, comida por el oxido, con el brazo alzado y la cabina sin cristales."""
    g = G(8132)
    m = M((0, 0, 0), rot(roll=4))
    _orugas(g, m, 4.0, 2.4, k="oxido_osc")
    caja(g, m, -1.4, 1.4, 0.9, 2.2, -1.5, 2.0, "oxido_claro")
    caja(g, m, -1.4, -0.3, 2.2, 3.4, -1.5, 0.0, "oxido_claro")
    caja(g, m, -1.3, -0.4, 2.4, 3.3, -1.55, -1.45, "hueco")
    tubo(g, m, (0.5, 2.0, -1.3), (0.5, 7.2, -3.2), 0.28, "oxido_claro", lados=6)
    tubo(g, m, (0.5, 7.2, -3.2), (0.5, 5.4, -5.6), 0.22, "oxido_claro", lados=6)
    caja(g, M((0.5, 4.6, -5.9), rot(pitch=-40)), -0.6, 0.6, 0.0, 0.8, -0.45, 0.45, "oxido_osc")
    nucleo(g, -1.0, 1.4, -1.6)
    solido(g, -1.6, 1.6, 0, 3.4, -2.0, 2.0)
    return fin(g, "hm_excavadora_b", (3.4, 8.2), 7.6)


def hm_volquete():
    """Volquete minero grande con la caja levantada."""
    g = G(8133)
    m = M()
    for x in (-1.6, 1.6):
        for z in (-2.2, 2.0):
            cil(g, m.hijo((x, 1.1, z), rot(roll=90)), 0, -0.45, 0, 1.1, 1.1, 0.9, "goma", lados=14)
    caja(g, m, -1.2, 1.2, 0.8, 1.8, -3.0, 3.0, "metal_osc")
    caja(g, m, -1.6, 1.6, 1.8, 3.4, -3.4, -1.6, "naval_amarillo")
    caja(g, m, -1.5, -0.2, 3.4, 4.2, -3.2, -2.0, "cristal_roto")
    mc = m.hijo((0, 2.0, 3.2), rot(pitch=32))
    g.hexa([mc.p(-1.8, 0.0, -4.6), mc.p(1.8, 0.0, -4.6), mc.p(1.8, 0.0, 0.0), mc.p(-1.8, 0.0, 0.0),
            mc.p(-2.0, 1.8, -4.8), mc.p(2.0, 1.8, -4.8), mc.p(2.0, 1.2, 0.2), mc.p(-2.0, 1.2, 0.2)], "naval_amarillo")
    nucleo(g, -1.7, 1.6, -2.6)
    solido(g, -2.0, 2.0, 0, 3.4, -3.4, 3.4)
    return fin(g, "hm_volquete", (4.4, 7.4), 5.4)


def hm_bulldozer():
    g = G(8134)
    m = M()
    _orugas(g, m, 3.6, 2.4)
    caja(g, m, -1.1, 1.1, 0.9, 2.1, -1.0, 1.8, "naval_amarillo")
    caja(g, m, -0.9, 0.9, 2.1, 3.2, 0.2, 1.6, "naval_amarillo")
    for x in (-0.85, 0.85):
        tubo(g, m, (x, 2.1, 0.2), (x, 3.2, 0.25), 0.05, "metal_osc", lados=4)
    caja(g, m, -0.95, 0.95, 3.2, 3.3, 0.1, 1.7, "naval_amarillo")
    g.hexa([m.p(-1.9, 0.0, -2.6), m.p(1.9, 0.0, -2.6), m.p(1.9, 0.0, -2.1), m.p(-1.9, 0.0, -2.1),
            m.p(-1.9, 1.5, -2.9), m.p(1.9, 1.5, -2.9), m.p(1.9, 1.5, -2.5), m.p(-1.9, 1.5, -2.5)], "metal_osc")
    for x in (-1.0, 1.0):
        tubo(g, m, (x, 0.8, -1.8), (x, 0.9, -2.5), 0.1, "metal_viejo", lados=5)
    nucleo(g, -1.3, 1.4, 0.6)
    solido(g, -1.9, 1.9, 0, 3.3, -2.9, 1.9)
    return fin(g, "hm_bulldozer", (4.0, 5.2), 3.4)


def hm_grua_torre():
    """Grua torre de obra de 22 m con la pluma y el contrapeso: lo mas alto de una obra parada."""
    g = G(8141)
    m = M()
    H = 22.0
    caja(g, m, -2.0, 2.0, -0.8, 0.6, -2.0, 2.0, "hormigon_viejo")
    celosia(g, m, (0, 0.6, 0), (0, H, 0), 1.6, "naval_amarillo", pasos=11, r=0.07)
    caja(g, m, -1.0, 1.0, H, H + 2.0, -1.0, 1.0, "naval_amarillo")
    caja(g, m, -0.9, 0.9, H + 0.3, H + 1.6, -1.05, -0.95, "cristal_roto")
    celosia(g, m, (0, H + 2.4, -1.0), (0, H + 2.4, -18.0), 1.0, "naval_amarillo", pasos=10, r=0.05)
    celosia(g, m, (0, H + 2.4, 1.0), (0, H + 2.4, 7.0), 1.0, "naval_amarillo", pasos=4, r=0.05)
    caja(g, m, -1.0, 1.0, H + 1.0, H + 2.4, 5.0, 7.0, "hormigon_viejo")
    tubo(g, m, (0, H + 2.0, 0), (0, H + 6.0, 0), 0.08, "naval_amarillo", lados=4)
    tubo(g, m, (0, H + 6.0, 0), (0, H + 2.9, -16.0), 0.03, "metal_osc", lados=3)
    tubo(g, m, (0, H + 6.0, 0), (0, H + 2.9, 6.5), 0.03, "metal_osc", lados=3)
    tubo(g, m, (0, H + 1.9, -12.0), (0, 6.0, -12.0), 0.02, "metal_osc", lados=3)
    caja(g, m, -0.3, 0.3, 5.4, 6.0, -12.3, -11.7, "naval_rojo")
    cil(g, m, 0, H + 6.0, 0, 0.12, 0.1, 0.2, "baliza_roja", lados=8)
    g.ancla("baliza", 0, H + 6.1, 0)
    nucleo(g, 0.0, 1.0, -2.1)
    solido(g, -1.0, 1.0, 0, H + 2.0, -1.0, 1.0)
    return fin(g, "hm_grua_torre", (4.4, 26.0), H + 6.3)


def hm_grua_movil():
    """Grua de cadenas con la pluma de celosia bajada hasta el suelo."""
    g = G(8142)
    m = M()
    _orugas(g, m, 4.4, 3.0)
    caja(g, m, -1.6, 1.6, 0.9, 2.6, -1.4, 2.4, "naval_rojo")
    caja(g, m, -1.6, -0.4, 2.6, 3.8, -1.4, 0.0, "naval_rojo")
    celosia(g, m, (0, 2.0, -1.4), (0, 0.6, -17.0), 1.0, "naval_amarillo", pasos=9, r=0.05)
    nucleo(g, -1.0, 1.4, -1.6)
    solido(g, -1.8, 1.8, 0, 3.8, -2.2, 2.4)
    return fin(g, "hm_grua_movil", (4.2, 20.0), 4.0)


def hm_estructura():
    """Esqueleto de acero de una nave a medio montar: pilares, vigas y una planta de forjado."""
    g = G(8143)
    rnd = random.Random(8143)
    m = M()
    for x in (-6, -2, 2, 6):
        for z in (-4, 0, 4):
            h = 8.0 if rnd.random() > 0.2 else rnd.uniform(3, 6)
            caja(g, m, x - 0.15, x + 0.15, -0.4, h, z - 0.15, z + 0.15, "oxido_claro")
            caja(g, m, x - 0.4, x + 0.4, -0.5, 0.1, z - 0.4, z + 0.4, "hormigon_viejo")
    for y in (4.0, 8.0):
        for z in (-4, 0, 4):
            if rnd.random() < 0.8:
                caja(g, m, -6.1, 6.1, y - 0.15, y + 0.15, z - 0.1, z + 0.1, "oxido_osc")
        for x in (-6, -2, 2, 6):
            if rnd.random() < 0.7:
                caja(g, m, x - 0.1, x + 0.1, y - 0.15, y + 0.15, -4.1, 4.1, "oxido_osc")
    caja(g, m, -6.1, -1.9, 3.85, 4.0, -4.1, 0.1, "hormigon_viejo")
    nucleo(g, 0.0, 1.0, -4.4)
    solido(g, -6.2, 6.2, 0, 8.0, -4.2, 4.2)
    return fin(g, "hm_estructura", (13.0, 9.0), 8.2)


def hm_tolva():
    """Tolva de cribado sobre patas con su cinta saliendo."""
    g = G(8151)
    m = M()
    for x in (-1.6, 1.6):
        for z in (-1.6, 1.6):
            tubo(g, m, (x, -0.3, z), (x * 0.82, 5.3, z * 0.82), 0.12, "oxido_claro", lados=5)
    g.hexa([m.p(-0.6, 4.0, -0.6), m.p(0.6, 4.0, -0.6), m.p(0.6, 4.0, 0.6), m.p(-0.6, 4.0, 0.6),
            m.p(-2.2, 7.0, -2.2), m.p(2.2, 7.0, -2.2), m.p(2.2, 7.0, 2.2), m.p(-2.2, 7.0, 2.2)], "oxido_claro")
    caja(g, m.hijo((0, 3.6, 0), rot(pitch=-18)), -0.5, 0.5, -0.1, 0.1, 0.0, 9.0, "goma")
    mc = m.hijo((0, 3.6, 0), rot(pitch=-18))
    for zc in (4.5, 8.5):
        p = mc.p(0, -0.1, zc)
        for x in (-0.45, 0.45):
            tubo(g, m, (x, -0.3, p[2]), (x, p[1], p[2]), 0.06, "oxido_claro", lados=4)
    tubo(g, m, (0, 0.0, 8.6), (0, 0.6 + 9.0 * math.sin(math.radians(18)) * 0.0 - 0.6, 8.6), 0.08, "metal_osc", lados=4)
    nucleo(g, 0.0, 1.0, -1.8)
    solido(g, -2.2, 2.2, 0, 7.0, -2.2, 2.2)
    return fin(g, "hm_tolva", (4.6, 13.0), 7.2)


def _tubo_oleo(g, m, L, r, k):
    tubo(g, m, (0, 1.2, -L / 2), (0, 1.2, L / 2), r, k, lados=12)
    for z in (-L / 2 + 1.0, L / 2 - 1.0):
        caja(g, m, -0.15, 0.15, -0.3, 1.2 - r, z - 0.15, z + 0.15, "metal_osc")
        caja(g, m, -r - 0.1, r + 0.1, 1.2 - r - 0.1, 1.2 - r, z - 0.2, z + 0.2, "metal_osc")
    for z in (-L / 2, L / 2):
        cil(g, m.hijo((0, 1.2, z), rot(pitch=90)), 0, -0.1, 0, r + 0.08, r + 0.08, 0.2, "metal_viejo", lados=12)


def hm_oleoducto_a():
    g = G(8161)
    _tubo_oleo(g, M(), 12.0, 0.5, "metal_viejo")
    solido(g, -0.6, 0.6, 0, 1.8, -6.0, 6.0)
    return fin(g, "hm_oleoducto_a", (1.6, 12.2), 1.8)


def hm_oleoducto_roto():
    """Un tramo reventado: el tubo partido y doblado, con la mancha negra en el suelo."""
    g = G(8162)
    rnd = random.Random(8162)
    m = M()
    _tubo_oleo(g, M((0, 0, -4.0)), 4.0, 0.5, "metal_viejo")
    tubo(g, M((0, 0, 2.0), rot(yaw=12, pitch=-14)), (0, 1.2, -1.8), (0, 1.2, 3.0), 0.5, "oxido_claro", lados=12)
    disco(g, m, 0.6, -0.4, 3.0, -0.03, 0.02, "hollin", lados=14, rnd=rnd, irregular=0.35)
    fx(g, 0.0, 1.2, -2.0, "vapor")
    nucleo(g, 0.8, 1.0, -1.8)
    solido(g, -0.6, 0.6, 0, 1.8, -6.0, 5.0)
    return fin(g, "hm_oleoducto_roto", (6.4, 12.0), 1.8)


def hm_valvulas():
    """Estacion de valvulas: tubos que salen del suelo, volantes rojos y una caseta."""
    g = G(8163)
    m = M()
    for i, x in enumerate((-1.5, 0.0, 1.5)):
        tubo(g, m, (x, -0.3, -1.0), (x, 1.2, -1.0), 0.25, "metal_viejo", lados=10)
        tubo(g, m, (x, 1.2, -1.0), (x, 1.2, 1.0), 0.25, "metal_viejo", lados=10)
        tubo(g, m, (x, 1.2, 1.0), (x, -0.3, 1.0), 0.25, "metal_viejo", lados=10)
        cil(g, m, x, 1.45, 0.0, 0.18, 0.18, 0.4, "metal_osc", lados=8)
        cil(g, m, x, 1.85, 0.0, 0.4, 0.4, 0.06, "naval_rojo", lados=10)
    caja(g, m, 2.5, 4.0, 0.0, 2.2, -1.0, 1.0, "chapa_pintada")
    nucleo(g, 0.0, 1.2, -1.5)
    solido(g, -1.8, 4.0, 0, 2.2, -1.3, 1.3)
    return fin(g, "hm_valvulas", (6.4, 3.0), 2.3)


def hm_balancin():
    """Bomba de balancin ("caballito") de 7 m, con la cabeza de caballo inclinada."""
    g = G(8164)
    m = M()
    caja(g, m, -1.0, 1.0, -0.4, 0.4, -4.0, 3.5, "hormigon_viejo")
    for x in (-0.8, 0.8):
        tubo(g, m, (x, 0.4, -1.0), (0.0, 4.5, 0.0), 0.12, "naval_azul", lados=5)
        tubo(g, m, (x, 0.4, 1.0), (0.0, 4.5, 0.0), 0.12, "naval_azul", lados=5)
    mb = m.hijo((0, 4.7, 0), rot(pitch=-10))
    caja(g, mb, -0.25, 0.25, -0.35, 0.35, -3.6, 3.4, "naval_azul")
    g.hexa([mb.p(-0.3, -1.4, -4.6), mb.p(0.3, -1.4, -4.6), mb.p(0.3, -1.4, -3.6), mb.p(-0.3, -1.4, -3.6),
            mb.p(-0.3, 0.6, -4.2), mb.p(0.3, 0.6, -4.2), mb.p(0.3, 0.6, -3.4), mb.p(-0.3, 0.6, -3.4)], "naval_azul")
    tubo(g, m, (0, 2.8, -4.1), (0, 0.4, -4.1), 0.03, "metal_osc", lados=3)
    cil(g, m, 0, 0.4, -4.1, 0.25, 0.25, 0.6, "metal_osc", lados=8)
    for x in (-0.6, 0.6):
        cil(g, m.hijo((x, 1.8, 2.6), rot(roll=90)), 0, -0.15, 0, 1.0, 1.0, 0.3, "metal_osc", lados=12)
    tubo(g, m, (0.0, 1.8, 2.6), (0, 4.2, 3.0), 0.08, "metal_viejo", lados=4)
    caja(g, m, -0.6, 0.6, 0.4, 1.4, 1.8, 3.4, "naval_amarillo")
    fx(g, 0, 4.7, 0, "balancin")
    nucleo(g, 1.1, 1.0, 0.0)
    solido(g, -1.0, 1.0, 0, 5.0, -4.6, 3.5)
    return fin(g, "hm_balancin", (2.4, 9.4), 6.6)


def hm_depositos():
    """Dos depositos cilindricos con escalera de caracol y pasarela entre ellos."""
    g = G(8165)
    m = M()
    for x in (-3.2, 3.2):
        cil(g, m, x, -0.3, 0, 2.6, 2.6, 5.5, "naval_blanco", lados=16)
        cil(g, m, x, 5.2, 0, 2.62, 0.6, 0.8, "naval_blanco", lados=16)
        for i in range(12):
            a0, a1 = i * 0.45, (i + 1) * 0.45
            tubo(g, m, (x + math.cos(a0) * 2.75, 0.3 + i * 0.42, math.sin(a0) * 2.75),
                 (x + math.cos(a1) * 2.75, 0.3 + (i + 1) * 0.42, math.sin(a1) * 2.75), 0.05, "metal_osc", lados=3)
        cil(g, m, x, 2.0, 0, 2.65, 2.65, 0.4, "oxido_claro", lados=16)
    caja(g, m, -0.7, 0.7, 5.4, 5.55, -0.5, 0.5, "metal_viejo")
    nucleo(g, 0.0, 1.0, -2.7)
    solido(g, -5.8, 5.8, 0, 6.0, -2.6, 2.6)
    return fin(g, "hm_depositos", (12.0, 5.6), 6.2)


def hm_caseta_obra():
    """Caseta de obra: contenedor-oficina con ventanas, escalones y el cartel de la empresa."""
    g = G(8171)
    m = M()
    caja(g, m, -3.0, 3.0, 0.2, 2.8, -1.2, 1.2, "blanco_sucio")
    caja(g, m, -3.1, 3.1, 2.8, 3.0, -1.3, 1.3, "metal_viejo")
    for x in (-2.0, 1.6):
        caja(g, m, x - 0.6, x + 0.6, 1.2, 2.2, -1.25, -1.2, "cristal_roto")
    caja(g, m, -0.4, 0.4, 0.2, 2.2, -1.25, -1.2, "metal_osc")
    for i in range(2):
        caja(g, m, -0.5, 0.5, i * 0.2, 0.2 + i * 0.2, -1.8 + i * 0.3, -1.2, "metal_viejo")
    caja(g, m, -1.5, 1.5, 3.0, 3.8, -0.05, 0.05, "naval_azul")
    for x in (-3.0, 3.0):
        for z in (-1.1, 1.1):
            caja(g, m, x - 0.15, x + 0.15, -0.3, 0.2, z - 0.15, z + 0.15, "hormigon_viejo")
    nucleo(g, 0.0, 1.0, -1.9)
    solido(g, -3.0, 3.0, 0, 3.0, -1.2, 1.2)
    return fin(g, "hm_caseta_obra", (6.4, 3.8), 3.9)


def hm_vallas():
    """Vallas de obra sueltas y conos, alguna tumbada."""
    g = G(8172)
    rnd = random.Random(8172)
    for i in range(4):
        mv = M((-3.0 + i * 2.1, 0, rnd.uniform(-0.3, 0.3)), rot(yaw=rnd.uniform(-20, 20), roll=(80 if i == 2 else 0)))
        if i == 2:
            mv = M((-3.0 + i * 2.1, 0.15, 0.6), rot(pitch=85, yaw=10))
        for x in (-0.9, 0.9):
            tubo(g, mv, (x, 0, 0), (x, 1.1, 0), 0.03, "metal_viejo", lados=4)
        caja(g, mv, -0.95, 0.95, 0.55, 1.05, -0.02, 0.02, "naval_naranja")
        caja(g, mv, -0.95, 0.95, 0.7, 0.85, -0.03, 0.03, "naval_blanco")
    for i in range(3):
        cil(g, M(), rnd.uniform(-3, 3), 0.0, rnd.uniform(1.2, 2.2), 0.22, 0.03, 0.7, "naval_naranja", lados=8)
    solido(g, -4.0, 4.0, 0, 1.1, -0.6, 0.6)
    return fin(g, "hm_vallas", (8.4, 4.8), 1.2)


def hm_tuberias():
    """Tubos apilados en piramide, esperando una obra que no llego."""
    g = G(8173)
    m = M()
    filas = [3, 2, 1]
    y = 0.45
    for n in filas:
        for i in range(n):
            x = (i - (n - 1) / 2) * 0.95
            tubo(g, m, (x, y, -4.0), (x, y, 4.0), 0.45, "metal_viejo", lados=10)
        y += 0.8
    for z in (-3.0, 3.0):
        caja(g, m, -1.6, 1.6, 0.0, 0.1, z - 0.12, z + 0.12, "madera_osc")
    solido(g, -1.5, 1.5, 0, 2.2, -4.0, 4.0)
    return fin(g, "hm_tuberias", (3.2, 8.2), 2.3)


PIEZAS = [
    ("hm_bocamina_a", hm_bocamina_a), ("hm_bocamina_b", hm_bocamina_b), ("hm_vagoneta_a", hm_vagoneta_a),
    ("hm_vagoneta_b", hm_vagoneta_b), ("hm_railes", hm_railes), ("hm_escombrera", hm_escombrera),
    ("hm_castillete", hm_castillete), ("hm_torno", hm_torno),
    ("hm_excavadora_a", hm_excavadora_a), ("hm_excavadora_b", hm_excavadora_b), ("hm_volquete", hm_volquete),
    ("hm_bulldozer", hm_bulldozer), ("hm_grua_torre", hm_grua_torre), ("hm_grua_movil", hm_grua_movil),
    ("hm_estructura", hm_estructura), ("hm_tolva", hm_tolva),
    ("hm_oleoducto_a", hm_oleoducto_a), ("hm_oleoducto_roto", hm_oleoducto_roto), ("hm_valvulas", hm_valvulas),
    ("hm_balancin", hm_balancin), ("hm_depositos", hm_depositos), ("hm_caseta_obra", hm_caseta_obra),
    ("hm_vallas", hm_vallas), ("hm_tuberias", hm_tuberias),
]
SUELO = ["hm_railes"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("mineria", "hm_", PIEZAS, SUELO)
