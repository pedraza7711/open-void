# KIT DE LOS HITOS: CAMPAMENTOS (hc_)
#
# Gente que vive (o vivia hasta hace poco) a la intemperie: nomadas del desierto con sus tiendas de
# franjas y su mastil de banderas, prospectores con su torre de sondeo y su antena hecha de chatarra,
# chatarreros con su monton de desguace y su grua de trípode, y cazadores con su atalaya de madera,
# pieles secando y trampas. Tiendas de varias formas (dos aguas, piel conica, yurta, cupula, rota),
# toldos, hogueras que aun arden, un speeder viejo, un carro, deposito de agua, tendedero, mesas...
# Recetas en server/hitos_recetas/campamentos.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_campamentos_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def _tienda_dos_aguas(g, m, w, L, h, k, k_suelo="lona_parda", puerta=True):
    """Tienda de dos aguas: dos faldones de lona, los vientos y la puerta abierta (frente a -Z)."""
    for lado in (-1, 1):
        g.hexa([m.p(lado * w / 2, 0.05, -L / 2), m.p(0, h, -L / 2), m.p(0, h, L / 2), m.p(lado * w / 2, 0.05, L / 2),
                m.p(lado * (w / 2 - 0.05), 0.05, -L / 2), m.p(0, h - 0.06, -L / 2), m.p(0, h - 0.06, L / 2),
                m.p(lado * (w / 2 - 0.05), 0.05, L / 2)], k)
    # trasera cerrada y delantera con la puerta recogida
    g.hexa([m.p(-w / 2, 0.05, L / 2), m.p(w / 2, 0.05, L / 2), m.p(0, h, L / 2), m.p(0, h, L / 2),
            m.p(-w / 2, 0.05, L / 2 - 0.04), m.p(w / 2, 0.05, L / 2 - 0.04), m.p(0, h, L / 2 - 0.04), m.p(0, h, L / 2 - 0.04)], k)
    if puerta:
        for lado in (-1, 1):
            g.hexa([m.p(lado * w / 2, 0.05, -L / 2), m.p(lado * w * 0.18, 0.05, -L / 2), m.p(0, h, -L / 2), m.p(0, h, -L / 2),
                    m.p(lado * w / 2, 0.05, -L / 2 - 0.04), m.p(lado * w * 0.18, 0.05, -L / 2 - 0.04), m.p(0, h, -L / 2 - 0.04),
                    m.p(0, h, -L / 2 - 0.04)], k)
        caja(g, m, -w * 0.18, w * 0.18, 0.0, h * 0.8, -L / 2 + 0.02, -L / 2 + 0.1, "hueco")
    tubo(g, m, (0, 0, -L / 2 - 0.05), (0, h + 0.2, -L / 2 - 0.05), 0.04, "madera", lados=5)
    tubo(g, m, (0, 0, L / 2 + 0.05), (0, h + 0.2, L / 2 + 0.05), 0.04, "madera", lados=5)
    for z in (-L / 2, L / 2):
        tubo(g, m, (0, h + 0.15, z), (0, 0.0, z + (1.2 if z > 0 else -1.2)), 0.012, "cuerda", lados=3)
    caja(g, m, -w / 2 + 0.1, w / 2 - 0.1, 0.0, 0.05, -L / 2, L / 2, k_suelo)


def hc_tienda_a():
    g = G(7101)
    _tienda_dos_aguas(g, M(), 2.6, 3.2, 1.9, "lona_crema")
    nucleo(g, 0.0, 0.8, -1.8)
    solido(g, -1.3, 1.3, 0, 1.9, -1.6, 1.6)
    return fin(g, "hc_tienda_a", (2.8, 5.8), 2.1)


def hc_tienda_b():
    """Tienda grande de lona azul con su porche de toldo delante."""
    g = G(7102)
    m = M()
    _tienda_dos_aguas(g, m, 3.4, 4.4, 2.4, "lona_azul")
    for x in (-1.6, 1.6):
        tubo(g, m, (x, 0, -4.4), (x, 2.0, -4.4), 0.04, "metal_viejo", lados=5)
    g.hexa([m.p(-1.8, 2.0, -4.5), m.p(1.8, 2.0, -4.5), m.p(1.8, 2.3, -2.2), m.p(-1.8, 2.3, -2.2),
            m.p(-1.8, 2.04, -4.5), m.p(1.8, 2.04, -4.5), m.p(1.8, 2.34, -2.2), m.p(-1.8, 2.34, -2.2)], "lona_azul")
    caja(g, m, -0.6, 0.6, 0.7, 0.75, -3.8, -3.0, "madera_clara")
    for x in (-0.5, 0.5):
        tubo(g, m, (x, 0, -3.4), (x, 0.7, -3.4), 0.03, "madera", lados=4)
    nucleo(g, 0.0, 0.9, -3.4)
    solido(g, -1.7, 1.7, 0, 2.4, -2.2, 2.2)
    return fin(g, "hc_tienda_b", (3.8, 9.0), 2.5)


def hc_tienda_piel():
    """Tienda conica de pieles cosidas sobre varas, con humo por arriba."""
    g = G(7103)
    rnd = random.Random(7103)
    m = M()
    n = 10
    R, H = 2.3, 4.2
    for j in range(n):
        a0, a1 = math.tau * j / n, math.tau * (j + 1) / n
        k = "piel" if j % 3 else "piel_clara"
        if j == 0:
            continue                                   # la entrada
        g.hexa([m.p(math.cos(a0) * R, 0.0, math.sin(a0) * R), m.p(math.cos(a1) * R, 0.0, math.sin(a1) * R),
                 m.p(math.cos(a1) * 0.3, H * 0.85, math.sin(a1) * 0.3), m.p(math.cos(a0) * 0.3, H * 0.85, math.sin(a0) * 0.3),
                 m.p(math.cos(a0) * (R - 0.05), 0.0, math.sin(a0) * (R - 0.05)), m.p(math.cos(a1) * (R - 0.05), 0.0, math.sin(a1) * (R - 0.05)),
                 m.p(math.cos(a1) * 0.26, H * 0.85, math.sin(a1) * 0.26), m.p(math.cos(a0) * 0.26, H * 0.85, math.sin(a0) * 0.26)], k)
    for j in range(7):
        a = math.tau * j / 7 + 0.2
        tubo(g, m, (math.cos(a) * R * 1.02, 0, math.sin(a) * R * 1.02), (-math.cos(a) * 0.35, H + 0.9, -math.sin(a) * 0.35), 0.04, "madera_osc", lados=4)
    for j in range(4):
        a = math.tau * j / 4
        poli(g, m.hijo((math.cos(a) * R * 0.75, H * 0.45, math.sin(a) * R * 0.75), rot(yaw=-math.degrees(a) + 90, pitch=-20)),
             [(-0.2, -0.2), (0.2, -0.2), (0.0, 0.25)], 0.02, "naval_rojo")
    fx(g, 0, H + 0.6, 0, "humo")
    nucleo(g, R, 0.8, 0.0)
    solido(g, -1.8, 1.8, 0, 3.0, -1.8, 1.8)
    return fin(g, "hc_tienda_piel", (4.8, 4.8), H + 1.0)


def hc_yurta():
    """Yurta: pared redonda de fieltro con celosia, techo conico y su puerta pintada."""
    g = G(7104)
    m = M()
    R = 3.0
    n = 16
    cil(g, m, 0, 0, 0, R, R, 1.7, "lona_crema", lados=n)
    for j in range(n):
        a = math.tau * j / n
        tubo(g, m, (math.cos(a) * (R + 0.03), 0.3, math.sin(a) * (R + 0.03)), (math.cos(a + 0.4) * (R + 0.03), 1.5, math.sin(a + 0.4) * (R + 0.03)), 0.02, "cuerda", lados=3)
    cil(g, m, 0, 1.7, 0, R + 0.15, 0.5, 1.4, "tela_franjas", lados=n)
    cil(g, m, 0, 3.1, 0, 0.5, 0.45, 0.2, "madera_osc", lados=8)
    caja(g, m, -0.5, 0.5, 0.0, 1.5, -R - 0.06, -R + 0.1, "naval_rojo")
    for y in (0.4, 0.9, 1.3):
        caja(g, m, -0.45, 0.45, y, y + 0.06, -R - 0.08, -R - 0.05, "naval_amarillo")
    fx(g, 0, 3.4, 0, "humo")
    nucleo(g, 0.0, 0.8, -R - 0.2)
    solido(g, -R, R, 0, 3.0, -R, R)
    return fin(g, "hc_yurta", (6.4, 6.4), 3.4)


def hc_cupula():
    """Tienda de cupula de prospector: tela tensa y varillas cruzadas."""
    g = G(7105)
    m = M()
    g.esfera(0, 0.0, 0, 1.6, "naval_naranja", lados=12, anillos=6, achat=0.75)
    for j in range(3):
        a = math.tau * j / 6
        for t in range(8):
            t0, t1 = math.pi * t / 8, math.pi * (t + 1) / 8
            tubo(g, m, (math.cos(a) * math.cos(t0) * 1.62, math.sin(t0) * 1.22, math.sin(a) * math.cos(t0) * 1.62),
                 (math.cos(a) * math.cos(t1) * 1.62, math.sin(t1) * 1.22, math.sin(a) * math.cos(t1) * 1.62), 0.02, "metal_osc", lados=3)
    caja(g, m, -0.4, 0.4, 0.0, 0.8, -1.62, -1.45, "hueco")
    caja(g, m, -1.8, 1.8, -0.4, 0.02, -1.8, 1.8, "tierra_osc")
    nucleo(g, 0.0, 0.6, -1.7)
    solido(g, -1.5, 1.5, 0, 1.2, -1.5, 1.5)
    return fin(g, "hc_cupula", (3.6, 3.6), 1.3)


def hc_tienda_rota():
    """Tienda hundida por el viento: la lona sobre el suelo y una vara partida."""
    g = G(7106)
    rnd = random.Random(7106)
    tela(g, M(), 3.0, 3.6, 0.9, "lona_crema", rnd, n=5)
    tubo(g, M(), (0.0, 0.0, -1.8), (0.3, 1.1, -1.9), 0.04, "madera", lados=5)
    tubo(g, M(), (0.3, 0.4, 1.7), (1.6, 0.05, 2.4), 0.04, "madera", lados=5)
    solido(g, -1.5, 1.5, 0, 0.6, -1.8, 1.8)
    return fin(g, "hc_tienda_rota", (3.6, 4.6), 1.2)


def _toldo(g, m, w, d, h, k):
    for x in (-w / 2, w / 2):
        for z in (-d / 2, d / 2):
            tubo(g, m, (x, 0, z), (x, h + (0.3 if z > 0 else 0), z), 0.04, "madera", lados=5)
    g.hexa([m.p(-w / 2, h, -d / 2), m.p(w / 2, h, -d / 2), m.p(w / 2, h + 0.3, d / 2), m.p(-w / 2, h + 0.3, d / 2),
            m.p(-w / 2, h + 0.03, -d / 2), m.p(w / 2, h + 0.03, -d / 2), m.p(w / 2, h + 0.33, d / 2), m.p(-w / 2, h + 0.33, d / 2)], k)


def hc_toldo_a():
    """Toldo de franjas con alfombra y cojines debajo (nomadas)."""
    g = G(7111)
    m = M()
    _toldo(g, m, 4.0, 3.2, 2.0, "tela_franjas")
    caja(g, m, -1.6, 1.6, 0.0, 0.03, -1.2, 1.2, "naval_rojo")
    for i, x in enumerate((-1.2, -0.4, 0.6, 1.3)):
        g.esfera(*m.p(x, 0.2, 0.9 - (i % 2) * 0.3), 0.3, "lona_crema" if i % 2 else "lona_azul", lados=8, anillos=4, achat=0.5)
    caja(g, m, -0.4, 0.4, 0.0, 0.35, -0.4, 0.4, "madera_osc")
    nucleo(g, 0.0, 0.6, 0.0)
    solido(g, -2.0, 2.0, 0, 2.3, -1.6, 1.6)
    return fin(g, "hc_toldo_a", (4.4, 3.6), 2.4)


def hc_toldo_b():
    """Lona tendida entre dos postes y un speeder, para la sombra (prospectores)."""
    g = G(7112)
    m = M()
    _toldo(g, m, 3.2, 2.6, 1.8, "lona_verde_osc")
    caja(g, m, -1.0, 1.0, 0.7, 0.75, -0.5, 0.5, "metal_viejo")
    for x in (-0.9, 0.9):
        tubo(g, m, (x, 0, 0), (x, 0.7, 0), 0.03, "metal_osc", lados=4)
    caja(g, m, -0.6, -0.2, 0.75, 0.95, -0.2, 0.2, "pantalla")
    caja(g, m, 0.2, 0.8, 0.75, 0.9, -0.3, 0.3, "militar_arena")
    nucleo(g, 0.0, 0.9, -0.6)
    solido(g, -1.6, 1.6, 0, 2.1, -1.3, 1.3)
    return fin(g, "hc_toldo_b", (3.6, 3.0), 2.2)


def _hoguera(g, m, rnd, olla=True):
    for j in range(10):
        a = math.tau * j / 10
        roca(g, m, math.cos(a) * 0.75, 0.1, math.sin(a) * 0.75, 0.22, 0.18, 0.22, "roca", rnd.randint(1, 9999), n=8)
    caja(g, m, -0.5, 0.5, 0.0, 0.08, -0.5, 0.5, "ceniza")
    for j in range(5):
        a = rnd.uniform(0, math.tau)
        tubo(g, m, (math.cos(a) * 0.4, 0.1, math.sin(a) * 0.4), (-math.cos(a) * 0.1, 0.35, -math.sin(a) * 0.1), 0.07, "brasa", lados=5)
    if olla:
        for j in range(3):
            a = math.tau * j / 3
            tubo(g, m, (math.cos(a) * 0.7, 0, math.sin(a) * 0.7), (0, 1.3, 0), 0.03, "metal_osc", lados=4)
        cil(g, m, 0, 0.55, 0, 0.24, 0.26, 0.35, "metal_osc", lados=8)
    fx(g, 0, 0.3, 0, "fuego")
    g.ancla("luz", 0, 0.5, 0, 1.0, 0.45, 0.15, 12.0)


def hc_hoguera_a():
    """Hoguera con olla y troncos para sentarse alrededor."""
    g = G(7121)
    rnd = random.Random(7121)
    _hoguera(g, M(), rnd)
    for j in range(3):
        a = math.tau * j / 3 + 0.5
        tubo(g, M(), (math.cos(a) * 1.9 - math.sin(a) * 0.7, 0.2, math.sin(a) * 1.9 + math.cos(a) * 0.7),
             (math.cos(a) * 1.9 + math.sin(a) * 0.7, 0.2, math.sin(a) * 1.9 - math.cos(a) * 0.7), 0.2, "tronco", lados=7)
    nucleo(g, 0.0, 0.4, 0.0)
    solido(g, -0.9, 0.9, 0, 0.4, -0.9, 0.9)
    return fin(g, "hc_hoguera_a", (4.6, 4.6), 1.4)


def hc_hoguera_b():
    """Fuego de bidon: un bidon cortado con brasas y una parrilla, rodeado de cajas como asientos."""
    g = G(7122)
    rnd = random.Random(7122)
    m = M()
    cil(g, m, 0, 0, 0, 0.35, 0.35, 0.8, "oxido_osc", lados=10)
    for j in range(4):
        tubo(g, m, (rnd.uniform(-0.2, 0.2), 0.8, rnd.uniform(-0.2, 0.2)), (rnd.uniform(-0.2, 0.2), 0.95, rnd.uniform(-0.2, 0.2)), 0.07, "brasa", lados=5)
    caja(g, m, -0.4, 0.4, 0.95, 0.98, -0.4, 0.4, "metal_osc")
    for j in range(3):
        a = math.tau * j / 3 + 0.3
        caja(g, M((math.cos(a) * 1.4, 0, math.sin(a) * 1.4), rot(yaw=rnd.uniform(0, 90))), -0.3, 0.3, 0.0, 0.5, -0.3, 0.3, "madera")
    fx(g, 0, 1.0, 0, "fuego")
    g.ancla("luz", 0, 1.1, 0, 1.0, 0.45, 0.15, 10.0)
    nucleo(g, 0.0, 0.6, 0.0)
    solido(g, -0.4, 0.4, 0, 0.9, -0.4, 0.4)
    return fin(g, "hc_hoguera_b", (3.6, 3.6), 1.0)


def hc_speeder():
    """Un speeder viejo de colono, sin un patin, apoyado en una piedra."""
    g = G(7131)
    rnd = random.Random(7131)
    m = M((0, 0.55, 0), rot(roll=-10))
    tubo(g, m, (0, 0, 1.6), (0, 0.1, -1.4), 0.4, "naval_rojo", lados=8, r1=0.25)
    caja(g, m, -0.3, 0.3, 0.3, 0.45, -0.2, 0.7, "goma")
    tubo(g, m, (-0.5, 0.6, -1.0), (0.5, 0.6, -1.0), 0.04, "metal_osc", lados=4)
    cil(g, m.hijo((0, 0, 1.6), rot(pitch=90)), 0, 0, 0, 0.32, 0.38, 0.4, "casco_quemado", lados=8)
    caja(g, m, -0.75, -0.6, -0.5, -0.35, -1.2, 1.2, "metal_viejo")
    roca(g, M(), 0.8, 0.25, 0.0, 0.5, 0.4, 0.5, "roca", 7132, n=10)
    caja(g, M((1.4, 0.05, 0.9), rot(yaw=30)), -0.08, 0.08, -0.06, 0.06, -1.2, 1.2, "metal_viejo")
    nucleo(g, 0.0, 0.9, 0.0)
    solido(g, -0.8, 0.8, 0, 1.2, -1.6, 2.0)
    return fin(g, "hc_speeder", (3.2, 4.0), 1.3)


def hc_carro():
    """Remolque de dos ruedas cargado de fardos y cajas, con la lanza en el suelo."""
    g = G(7132)
    rnd = random.Random(7132)
    m = M((0, 0.0, 0), rot(pitch=-5))
    caja(g, m, -1.0, 1.0, 0.7, 0.85, -1.5, 1.5, "madera")
    for x in (-1.0, 1.0):
        caja(g, m, x - 0.05, x + 0.05, 0.85, 1.3, -1.5, 1.5, "madera_osc")
        cil(g, m.hijo((x * 1.12, 0.5, 0.2), rot(roll=90)), 0, -0.1, 0, 0.5, 0.5, 0.2, "goma", lados=12)
    tubo(g, m, (0, 0.75, -1.5), (0, 0.05, -3.2), 0.06, "madera_osc", lados=5)
    for i in range(4):
        x, z = rnd.uniform(-0.6, 0.6), -1.0 + i * 0.65
        if i % 2:
            caja(g, m, x - 0.35, x + 0.35, 0.85, 1.45, z - 0.3, z + 0.3, "militar_arena")
        else:
            cil(g, M((x, 1.2, z), rot(roll=90)), 0, -0.45, 0, 0.3, 0.3, 0.9, "lona_parda", lados=8)
    nucleo(g, 0.0, 1.0, 1.6)
    solido(g, -1.1, 1.1, 0, 1.5, -1.5, 1.5)
    return fin(g, "hc_carro", (2.6, 6.6), 1.6)


def hc_deposito_agua():
    """Deposito de agua sobre cuatro patas, con su grifo y el charco debajo."""
    g = G(7133)
    rnd = random.Random(7133)
    m = M()
    for x in (-0.8, 0.8):
        for z in (-0.8, 0.8):
            tubo(g, m, (x, -0.3, z), (x * 0.9, 2.2, z * 0.9), 0.06, "metal_viejo", lados=5)
    cil(g, m, 0, 2.2, 0, 1.1, 1.1, 1.8, "naval_azul", lados=12)
    cil(g, m, 0, 4.0, 0, 1.12, 0.3, 0.3, "naval_azul", lados=12)
    tubo(g, m, (0.9, 2.3, 0), (1.1, 1.0, 0), 0.04, "metal_osc", lados=4)
    disco(g, m, 1.2, 0.2, 0.8, -0.03, 0.02, "agua", lados=10, rnd=rnd, irregular=0.3)
    nucleo(g, 1.1, 1.0, 0.0)
    solido(g, -1.1, 1.1, 0, 4.2, -1.1, 1.1)
    return fin(g, "hc_deposito_agua", (3.0, 2.6), 4.4)


def hc_tendedero():
    """Cuerda entre dos varas con ropa tendida de colores."""
    g = G(7134)
    rnd = random.Random(7134)
    m = M()
    for x in (-2.4, 2.4):
        tubo(g, m, (x, 0, 0), (x, 2.0, 0), 0.04, "madera", lados=5)
    cable(g, m, (-2.4, 1.9, 0), (2.4, 1.9, 0), 0.15, "cuerda", r=0.01, n=6)
    for i in range(6):
        x = -2.0 + i * 0.8
        y = 1.9 - 0.15 * 4 * ((x + 2.4) / 4.8) * (1 - (x + 2.4) / 4.8)
        k = rnd.choice(("naval_rojo", "lona_azul", "lona_crema", "naval_amarillo", "tela_franjas"))
        caja(g, m.hijo((x, y, 0), rot(roll=rnd.uniform(-6, 6))), -0.3, 0.3, -rnd.uniform(0.5, 0.9), 0.0, -0.01, 0.01, k)
    solido(g, -2.4, 2.4, 0, 2.0, -0.1, 0.1)
    return fin(g, "hc_tendedero", (5.2, 1.0), 2.1)


def hc_cajas():
    g = G(7135)
    rnd = random.Random(7135)
    for i in range(6):
        s = rnd.uniform(0.3, 0.5)
        x, z = rnd.uniform(-1.0, 1.0), rnd.uniform(-0.8, 0.8)
        y = 0.0 if i < 4 else 0.85
        caja(g, M((x, y, z), rot(yaw=rnd.uniform(0, 90))), -s, s, 0, s * 1.6, -s, s, rnd.choice(("madera", "militar_arena", "madera_clara")))
    for i in range(3):
        roca(g, M(), rnd.uniform(-1.4, 1.4), 0.2, rnd.uniform(-1.2, 1.2), 0.35, 0.3, 0.3, "lona_parda", 7140 + i, n=8)
    solido(g, -1.4, 1.4, 0, 1.2, -1.2, 1.2)
    return fin(g, "hc_cajas", (3.2, 2.8), 1.6)


def hc_mesa():
    """Mesa plegable con mapas, una lampara y una radio."""
    g = G(7136)
    m = M()
    caja(g, m, -1.0, 1.0, 0.75, 0.8, -0.5, 0.5, "madera_clara")
    for x in (-0.9, 0.9):
        tubo(g, m, (x, 0, -0.4), (x, 0.75, 0.4), 0.03, "metal_osc", lados=4)
        tubo(g, m, (x, 0, 0.4), (x, 0.75, -0.4), 0.03, "metal_osc", lados=4)
    caja(g, m, -0.7, 0.2, 0.8, 0.81, -0.35, 0.35, "lona_crema")
    caja(g, m, 0.4, 0.85, 0.8, 1.05, -0.2, 0.2, "militar_verde")
    cil(g, m, 0.6, 1.05, 0.0, 0.02, 0.02, 0.4, "metal_osc", lados=3)
    cil(g, m, -0.8, 0.8, 0.3, 0.08, 0.06, 0.25, "luz_calida", lados=6)
    g.ancla("luz", -0.8, 1.0, 0.3, 1.0, 0.7, 0.4, 6.0)
    for x in (-1.5, 1.5):
        caja(g, m, x - 0.25, x + 0.25, 0.0, 0.45, -0.25, 0.25, "madera")
    nucleo(g, 0.0, 0.9, -0.6)
    solido(g, -1.0, 1.0, 0, 0.8, -0.5, 0.5)
    return fin(g, "hc_mesa", (3.6, 1.4), 1.5)


def hc_antena_casera():
    """Antena hecha de chatarra: mastil de tubos empalmados, una tapa de bidon de plato y cables."""
    g = G(7141)
    rnd = random.Random(7141)
    m = M((0, 0, 0), rot(roll=3))
    for i in range(3):
        tubo(g, m, (rnd.uniform(-0.05, 0.05), i * 2.6, 0), (rnd.uniform(-0.05, 0.05), (i + 1) * 2.6 + 0.2, 0), 0.08 - i * 0.02, rnd.choice(("metal_viejo", "oxido_claro", "naval_azul")), lados=5)
    plato(g, (0.3, 6.0, 0.2), (0.5, 0.6, 0.3), 0.7, 0.2, "oxido_claro", lados=10, anillos=2)
    for j in range(4):
        tubo(g, m, (0, 7.8, 0), (rnd.uniform(-0.6, 0.6), 8.3, rnd.uniform(-0.6, 0.6)), 0.015, "metal_osc", lados=3)
    for j in range(3):
        a = math.tau * j / 3
        cable(g, m, (0, 5.0, 0), (math.cos(a) * 3.0, 0.2, math.sin(a) * 3.0), 0.08, "cuerda", r=0.012, n=3)
        roca(g, M(), math.cos(a) * 3.0, 0.15, math.sin(a) * 3.0, 0.3, 0.25, 0.3, "roca", 7150 + j, n=8)
    nucleo(g, 0.0, 0.8, 0.3)
    solido(g, -0.2, 0.2, 0, 8.0, -0.2, 0.2)
    return fin(g, "hc_antena_casera", (6.6, 6.6), 8.4)


def hc_perforadora():
    """Torre de sondeo de prospector: tripode de tubos, motor y la varilla en el suelo."""
    g = G(7142)
    rnd = random.Random(7142)
    m = M()
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 2.0, -0.3, math.sin(a) * 2.0), (0, 7.0, 0), 0.08, "naval_amarillo", lados=5)
    tubo(g, m, (0, 7.0, 0), (0, -0.5, 0), 0.06, "metal_viejo", lados=5)
    caja(g, m, -0.6, 0.6, 0.0, 0.9, 0.8, 1.8, "naval_amarillo")
    tubo(g, m, (0.3, 0.9, 1.3), (0.3, 1.8, 1.3), 0.06, "casco_quemado", lados=5)
    cil(g, m, 0, 7.0, 0, 0.25, 0.25, 0.3, "metal_osc", lados=8)
    for i in range(5):
        tubo(g, m, (1.6 + i * 0.12, 0.05, -1.4), (1.6 + i * 0.12, 0.05, 1.4), 0.04, "metal_viejo", lados=4)
    disco(g, m, 0, 0, 1.0, -0.04, 0.05, "tierra_osc", lados=10, rnd=rnd, irregular=0.3)
    fx(g, 0.3, 1.9, 1.3, "humo")
    nucleo(g, 0.0, 1.0, 1.9)
    solido(g, -0.6, 0.6, 0, 7.0, -0.6, 1.8)
    return fin(g, "hc_perforadora", (4.6, 4.6), 7.3)


def hc_desguace():
    """El monton de chatarra de los chatarreros: alto, se ve de lejos, con un ala asomando."""
    g = G(7151)
    rnd = random.Random(7151)
    escombro_monton(g, M(), rnd, 0, 0, 3.6, n=18, k=("casco_quemado", "metal_viejo", "oxido_claro", "naval_azul", "oxido_osc"))
    for i in range(10):
        mc = M((rnd.uniform(-2.5, 2.5), rnd.uniform(0.3, 2.2), rnd.uniform(-2.5, 2.5)),
               rot(yaw=rnd.uniform(0, 360), pitch=rnd.uniform(-60, 60), roll=rnd.uniform(-60, 60)))
        poli(g, mc, dentado(rnd, rnd.uniform(0.8, 2.0), rnd.uniform(0.6, 1.4)), 0.05, rnd.choice(("naval_blanco", "naval_rojo", "oxido_claro", "metal_viejo")))
    poli(g, M((1.0, 2.0, -0.5), rot(yaw=30, pitch=-50)), [(0, 0), (3.0, 1.0), (3.2, 1.8), (0, 1.6)], 0.1, "naval_blanco")
    for i in range(4):
        cil(g, M((rnd.uniform(-2, 2), rnd.uniform(0.3, 1.5), rnd.uniform(-2, 2)), rot(roll=rnd.uniform(0, 90), yaw=rnd.uniform(0, 360))), 0, -0.4, 0, 0.3, 0.3, 0.8, "goma", lados=10)
    nucleo(g, 0.0, 1.0, -3.4)
    solido(g, -3.0, 3.0, 0, 3.0, -3.0, 3.0)
    return fin(g, "hc_desguace", (8.4, 8.4), 4.4)


def hc_grua_casera():
    """Cabria de chatarrero: dos patas en A, polea y un motor de nave colgando."""
    g = G(7152)
    m = M()
    for x in (-2.0, 2.0):
        tubo(g, m, (x, -0.3, -0.8), (0, 5.0, 0), 0.1, "oxido_claro", lados=5)
        tubo(g, m, (x, -0.3, 0.8), (0, 5.0, 0), 0.1, "oxido_claro", lados=5)
    cil(g, m.hijo((0, 4.9, 0), rot(roll=90)), 0, -0.1, 0, 0.25, 0.25, 0.2, "metal_osc", lados=8)
    tubo(g, m, (0, 4.8, 0), (0, 2.6, 0), 0.02, "metal_osc", lados=3)
    cil(g, m.hijo((0, 2.0, 0), rot(pitch=80)), 0, -0.9, 0, 0.55, 0.65, 1.8, "metal_viejo", lados=10)
    cil(g, m.hijo((0, 2.0, 0), rot(pitch=80)), 0, 0.9, 0, 0.65, 0.8, 0.5, "casco_quemado", lados=10)
    caja(g, m, 1.2, 2.2, 0.0, 0.8, 1.6, 2.4, "metal_osc")
    nucleo(g, 0.0, 1.0, -1.0)
    solido(g, -2.0, 2.0, 0, 5.0, -0.9, 0.9)
    return fin(g, "hc_grua_casera", (4.8, 4.8), 5.3)


def hc_banco_trabajo():
    g = G(7153)
    rnd = random.Random(7153)
    m = M()
    caja(g, m, -1.4, 1.4, 0.85, 0.95, -0.5, 0.5, "metal_viejo")
    for x in (-1.3, 1.3):
        caja(g, m, x - 0.06, x + 0.06, 0.0, 0.85, -0.45, 0.45, "metal_osc")
    caja(g, m, -1.0, -0.4, 0.95, 1.25, -0.3, 0.2, "naval_rojo")
    caja(g, m, 0.2, 0.6, 0.95, 1.05, -0.2, 0.2, "metal_osc")
    cil(g, m, 1.0, 0.95, 0.1, 0.12, 0.12, 0.3, "cobre", lados=8)
    caja(g, m, -1.4, 1.4, 0.95, 2.2, 0.48, 0.52, "madera")
    for i in range(5):
        tubo(g, m, (-1.2 + i * 0.5, 1.9, 0.46), (-1.2 + i * 0.5, 1.4, 0.46), 0.02, "metal_osc", lados=3)
    nucleo(g, 0.0, 1.0, -0.6)
    solido(g, -1.4, 1.4, 0, 1.0, -0.5, 0.5)
    return fin(g, "hc_banco_trabajo", (3.0, 1.4), 2.3)


def hc_atalaya():
    """Atalaya de cazadores: cuatro troncos, escalera y la caseta de arriba con tejado de chapa."""
    g = G(7161)
    m = M()
    H = 6.0
    for x in (-1.0, 1.0):
        for z in (-1.0, 1.0):
            tubo(g, m, (x * 1.3, -0.4, z * 1.3), (x * 0.9, H, z * 0.9), 0.12, "tronco", lados=6)
    for y in (2.0, 4.0):
        s = 1.3 - 0.4 * y / H
        for a, b in (((-s, -s), (s, s)), ((s, -s), (-s, s))):
            tubo(g, m, (a[0], y - 1.0, a[1]), (b[0], y + 0.6, b[1]), 0.05, "madera", lados=4)
    caja(g, m, -1.2, 1.2, H, H + 0.12, -1.2, 1.2, "madera")
    for lado in range(4):
        g.push(0, 0, 0, lado)
        caja(g, M(), -1.2, 1.2, H + 0.12, H + 1.0, -1.2, -1.12, "madera_osc")
        g.pop()
    for x in (-1.1, 1.1):
        for z in (-1.1, 1.1):
            tubo(g, m, (x, H, z), (x, H + 2.0, z), 0.05, "madera", lados=4)
    caja(g, m.hijo((0, H + 2.0, 0), rot(roll=8)), -1.5, 1.5, 0.0, 0.06, -1.5, 1.5, "oxido_claro")
    for y in range(int(H / 0.4)):
        tubo(g, m, (-0.25, 0.3 + y * 0.4, -1.6), (0.25, 0.3 + y * 0.4, -1.6), 0.03, "madera", lados=3)
    tubo(g, m, (-0.25, 0, -1.6), (-0.25, H, -1.2), 0.04, "madera", lados=4)
    tubo(g, m, (0.25, 0, -1.6), (0.25, H, -1.2), 0.04, "madera", lados=4)
    nucleo(g, 0.0, 0.8, -1.8)
    solido(g, -1.3, 1.3, 0, H + 1.0, -1.3, 1.3)
    return fin(g, "hc_atalaya", (3.4, 3.8), H + 2.2)


def hc_pieles():
    """Bastidores con pieles estiradas secandose al sol."""
    g = G(7162)
    rnd = random.Random(7162)
    for i in range(3):
        mb = M((-2.0 + i * 2.0, 0, rnd.uniform(-0.3, 0.3)), rot(yaw=rnd.uniform(-15, 15), pitch=rnd.uniform(-12, 0)))
        for x in (-0.8, 0.8):
            tubo(g, mb, (x, 0, 0), (x, 2.0, 0), 0.04, "madera", lados=4)
        tubo(g, mb, (-0.85, 1.9, 0), (0.85, 1.9, 0), 0.04, "madera", lados=4)
        tubo(g, mb, (-0.85, 0.3, 0), (0.85, 0.3, 0), 0.04, "madera", lados=4)
        poli(g, mb, [(-0.65, 0.4), (-0.4, 0.35), (0.4, 0.38), (0.68, 0.5), (0.6, 1.8), (0, 1.85), (-0.6, 1.75)], 0.02,
             rnd.choice(("piel", "piel_clara")))
    solido(g, -3.0, 3.0, 0, 2.0, -0.3, 0.3)
    return fin(g, "hc_pieles", (6.4, 1.6), 2.1)


def hc_trampas():
    g = G(7163)
    rnd = random.Random(7163)
    for i in range(3):
        mc = M((rnd.uniform(-1.5, 1.5), 0, rnd.uniform(-1.2, 1.2)), rot(yaw=rnd.uniform(0, 360)))
        caja(g, mc, -0.5, 0.5, 0.0, 0.05, -0.35, 0.35, "madera")
        for x in (-0.5, 0.5):
            for z in (-0.35, 0.35):
                tubo(g, mc, (x, 0, z), (x, 0.7, z), 0.015, "metal_osc", lados=3)
        for j in range(5):
            x = -0.5 + j * 0.25
            tubo(g, mc, (x, 0.7, -0.35), (x, 0.7, 0.35), 0.01, "metal_osc", lados=3)
            tubo(g, mc, (x, 0.0, -0.35), (x, 0.7, -0.35), 0.01, "metal_osc", lados=3)
    solido(g, -1.8, 1.8, 0, 0.7, -1.4, 1.4)
    return fin(g, "hc_trampas", (4.2, 3.6), 0.8)


def hc_trofeo():
    """Poste con una calavera de cuernos y cintas: marca el territorio de los cazadores."""
    g = G(7164)
    m = M()
    tubo(g, m, (0, -0.6, 0), (0, 3.4, 0), 0.1, "tronco", lados=6)
    g.esfera(0, 3.4, -0.15, 0.35, "hueso", lados=8, anillos=5, achat=0.8)
    for lado in (-1, 1):
        tubo(g, m, (lado * 0.2, 3.6, -0.1), (lado * 0.9, 4.3, 0.1), 0.07, "hueso_viejo", lados=5, r1=0.03)
        tubo(g, m, (lado * 0.9, 4.3, 0.1), (lado * 1.1, 4.9, 0.3), 0.03, "hueso_viejo", lados=4, r1=0.01)
    for j in range(3):
        caja(g, m.hijo((0.1, 2.6 - j * 0.15, 0.1), rot(roll=-10 + j * 12)), 0.0, 0.05, -0.9, 0.0, -0.02, 0.02, ("naval_rojo", "lona_azul", "naval_amarillo")[j])
    solido(g, -0.2, 0.2, 0, 3.4, -0.2, 0.2)
    return fin(g, "hc_trofeo", (2.4, 1.0), 5.0)


def hc_mastil_banderas():
    """Mastil alto de nomadas con banderas de colores: se ve a kilometros."""
    g = G(7171)
    rnd = random.Random(7171)
    m = M()
    tubo(g, m, (0, -1.0, 0), (0, 11.0, 0), 0.12, "madera_osc", lados=6, r1=0.07)
    for j in range(3):
        a = math.tau * j / 3
        cable(g, m, (0, 9.0, 0), (math.cos(a) * 4.0, 0.1, math.sin(a) * 4.0), 0.1, "cuerda", r=0.012, n=3)
        roca(g, M(), math.cos(a) * 4.0, 0.15, math.sin(a) * 4.0, 0.35, 0.3, 0.35, "roca", 7172 + j, n=8)
    for i in range(4):
        y = 10.6 - i * 0.9
        k = ("naval_rojo", "naval_amarillo", "lona_azul", "tela_franjas")[i]
        mb = m.hijo((0.08, y, 0), rot(yaw=rnd.uniform(-20, 20)))
        g.hexa([mb.p(0, 0, 0), mb.p(1.6 - i * 0.2, -0.1, 0.2), mb.p(1.6 - i * 0.2, -0.6, 0.25), mb.p(0, -0.7, 0),
                mb.p(0, 0, 0.02), mb.p(1.6 - i * 0.2, -0.1, 0.22), mb.p(1.6 - i * 0.2, -0.6, 0.27), mb.p(0, -0.7, 0.02)], k)
    nucleo(g, 0.0, 1.0, 0.3)
    solido(g, -0.2, 0.2, 0, 11.0, -0.2, 0.2)
    return fin(g, "hc_mastil_banderas", (8.4, 8.4), 11.0)


def hc_horno():
    """Horno de barro de los nomadas, con su boca ennegrecida."""
    g = G(7172)
    m = M()
    g.esfera(0, 0.0, 0, 1.0, "barro_cocido", lados=10, anillos=6, achat=0.85)
    caja(g, m, -0.3, 0.3, 0.0, 0.5, -1.02, -0.85, "hollin")
    caja(g, m, -1.2, 1.2, -0.3, 0.12, -1.2, 1.2, "piedra")
    solido(g, -1.0, 1.0, 0, 0.9, -1.0, 1.0)
    return fin(g, "hc_horno", (2.4, 2.4), 0.95)


PIEZAS = [
    ("hc_tienda_a", hc_tienda_a), ("hc_tienda_b", hc_tienda_b), ("hc_tienda_piel", hc_tienda_piel), ("hc_yurta", hc_yurta),
    ("hc_cupula", hc_cupula), ("hc_tienda_rota", hc_tienda_rota), ("hc_toldo_a", hc_toldo_a), ("hc_toldo_b", hc_toldo_b),
    ("hc_hoguera_a", hc_hoguera_a), ("hc_hoguera_b", hc_hoguera_b), ("hc_speeder", hc_speeder), ("hc_carro", hc_carro),
    ("hc_deposito_agua", hc_deposito_agua), ("hc_tendedero", hc_tendedero), ("hc_cajas", hc_cajas), ("hc_mesa", hc_mesa),
    ("hc_antena_casera", hc_antena_casera), ("hc_perforadora", hc_perforadora), ("hc_desguace", hc_desguace),
    ("hc_grua_casera", hc_grua_casera), ("hc_banco_trabajo", hc_banco_trabajo), ("hc_atalaya", hc_atalaya),
    ("hc_pieles", hc_pieles), ("hc_trampas", hc_trampas), ("hc_trofeo", hc_trofeo), ("hc_mastil_banderas", hc_mastil_banderas),
    ("hc_horno", hc_horno),
]
SUELO = ["hc_tienda_rota"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("campamentos", "hc_", PIEZAS, SUELO)
