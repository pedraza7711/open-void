# KIT DE LOS HITOS: CIENCIA Y SOCORRO (hs_)
#
# Gente que vino a medir el planeta, y quien pidio ayuda: balizas de socorro (mastil con destello y
# tripode desplegable), drones caidos (cuadricoptero, de ala fija y de carga), estaciones de muestreo
# con su sonda y bandejas de testigos, sensores sismicos y meteorologicos, laboratorios de campaña
# (cupula, contenedor, tienda blanca), mesas con instrumental, neveras de muestras, antena de satelite,
# terminal de informacion, estacas de topografo, maletas de material y el globo cautivo, que se ve
# desde muy lejos. Blancos, naranjas de seguridad y algun azul de agencia.
# Recetas en server/hitos_recetas/ciencia.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_ciencia_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def hs_baliza_a():
    """Baliza de socorro: mastil naranja de 6 m con destello, panel solar y caja de transmisor."""
    g = G(12101)
    m = M()
    cil(g, m, 0, -0.6, 0, 0.5, 0.5, 0.8, "hormigon_viejo", lados=8)
    tubo(g, m, (0, 0.2, 0), (0, 6.0, 0), 0.08, "naval_naranja", lados=6)
    for y in (1.5, 3.0, 4.5):
        cil(g, m, 0, y, 0, 0.1, 0.1, 0.3, "naval_blanco", lados=6)
    cil(g, m, 0, 6.0, 0, 0.2, 0.15, 0.4, "baliza_roja", lados=8)
    caja(g, m.hijo((0, 2.4, 0.3), rot(pitch=-40)), -0.6, 0.6, -0.03, 0.03, 0.0, 0.9, "panel_solar")
    caja(g, m, -0.35, 0.35, 0.8, 1.6, -0.45, -0.1, "naval_blanco")
    caja(g, m, -0.25, 0.25, 1.3, 1.5, -0.46, -0.44, "pantalla")
    g.ancla("baliza", 0, 6.2, 0)
    g.ancla("luz", 0, 6.2, 0, 1.0, 0.15, 0.05, 20.0)
    fx(g, 0, 6.2, 0, "destello")
    nucleo(g, 0.0, 1.2, -0.6)
    solido(g, -0.5, 0.5, 0, 6.0, -0.5, 0.5)
    return fin(g, "hs_baliza_a", (1.6, 1.6), 6.4)


def hs_baliza_b():
    """Baliza desplegable de tripode, con la luz giratoria y las pegatinas de la agencia."""
    g = G(12102)
    m = M((0, 0, 0), rot(roll=5))
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 1.0, 0, math.sin(a) * 1.0), (0, 2.2, 0), 0.05, "metal_viejo", lados=5)
    caja(g, m, -0.4, 0.4, 2.2, 3.0, -0.4, 0.4, "naval_naranja")
    caja(g, m, -0.41, 0.41, 2.5, 2.7, -0.41, 0.41, "naval_blanco")
    cil(g, m, 0, 3.0, 0, 0.22, 0.2, 0.35, "baliza_roja", lados=8)
    g.ancla("baliza", 0, 3.2, 0)
    fx(g, 0, 3.2, 0, "destello")
    nucleo(g, 0.0, 1.2, -0.6)
    solido(g, -0.5, 0.5, 0, 3.2, -0.5, 0.5)
    return fin(g, "hs_baliza_b", (2.4, 2.4), 3.4)


def hs_dron_a():
    """Cuadricoptero de reconocimiento estrellado: dos brazos rotos, una helice tirada."""
    g = G(12111)
    rnd = random.Random(12111)
    m = M((0, 0.35, 0), rot(roll=18, yaw=30))
    caja(g, m, -0.5, 0.5, -0.2, 0.2, -0.7, 0.7, "naval_blanco")
    g.esfera(*m.p(0, -0.25, -0.5), 0.2, "cristal", lados=8, anillos=4)
    for i, (x, z) in enumerate(((1.2, 1.2), (-1.2, 1.2), (1.2, -1.2), (-1.2, -1.2))):
        f = 1.0 if i < 2 else 0.5
        tubo(g, m, (0, 0, 0), (x * f, 0.05, z * f), 0.06, "naval_blanco", lados=5)
        if i < 2:
            cil(g, m, x, 0.05, z, 0.12, 0.12, 0.15, "metal_osc", lados=6)
            caja(g, m.hijo((x, 0.22, z), rot(yaw=rnd.uniform(0, 180))), -0.6, 0.6, -0.01, 0.01, -0.06, 0.06, "goma")
    caja(g, M((2.2, 0.03, 0.8), rot(yaw=40)), -0.6, 0.6, -0.01, 0.02, -0.06, 0.06, "goma")
    disco(g, M(), 0, 0, 1.4, -0.03, 0.03, "tierra_osc", lados=10, rnd=rnd, irregular=0.3)
    nucleo(g, 0.0, 0.5, -0.8)
    solido(g, -1.0, 1.0, 0, 0.7, -1.0, 1.0)
    return fin(g, "hs_dron_a", (5.0, 3.6), 0.9)


def hs_dron_b():
    """Dron de ala fija con el morro clavado y el ala doblada."""
    g = G(12112)
    rnd = random.Random(12112)
    m = M((0, 0.9, 0), rot(pitch=28, yaw=-15))
    tubo(g, m, (0, 0, 1.6), (0, 0, -1.4), 0.3, "militar_gris", lados=8, r1=0.18)
    poli(g, m.hijo((0, 0.1, 0.2), rot(pitch=90)), [(-2.6, 0), (2.6, 0), (2.4, 0.7), (-2.4, 0.7)], 0.06, "militar_gris")
    for l in (-1, 1):
        poli(g, m.hijo((l * 0.5, 0.2, 1.4), rot(yaw=90, roll=l * 30)), [(0, 0), (0.5, 0), (0.6, 0.6), (0.2, 0.6)], 0.04, "militar_gris")
    cil(g, m.hijo((0, 0, 1.7), rot(pitch=90)), 0, 0, 0, 0.1, 0.1, 0.15, "metal_osc", lados=6)
    escombro_monton(g, M((0, 0, -1.4)), rnd, 0, 0, 1.0, n=6, k=("tierra", "tierra_osc"))
    nucleo(g, 0.0, 0.8, 0.6)
    solido(g, -0.5, 0.5, 0, 1.5, -1.2, 1.8)
    return fin(g, "hs_dron_b", (6.0, 4.4), 2.2)


def hs_dron_c():
    """Dron de carga grande, posado de mala manera sobre su contenedor."""
    g = G(12113)
    m = M((0, 0, 0), rot(roll=-7))
    caja(g, m, -1.0, 1.0, 0.0, 1.2, -1.2, 1.2, "naval_naranja")
    caja(g, m, -0.8, 0.8, 1.2, 1.7, -0.9, 0.9, "naval_blanco")
    for (x, z) in ((2.0, 2.0), (-2.0, 2.0), (2.0, -2.0), (-2.0, -2.0)):
        tubo(g, m, (0, 1.5, 0), (x, 1.6, z), 0.1, "naval_blanco", lados=6)
        cil(g, m, x, 1.6, z, 0.9, 0.9, 0.15, "metal_osc", lados=12)
        cil(g, m, x, 1.4, z, 0.15, 0.15, 0.3, "metal_osc", lados=6)
    nucleo(g, 0.0, 0.8, -1.3)
    solido(g, -1.0, 1.0, 0, 1.8, -1.2, 1.2)
    return fin(g, "hs_dron_c", (6.0, 6.0), 1.9)


def hs_muestreo_a():
    """Estacion de muestreo: torre de sondeo ligera, motor y tubo saliendo del suelo."""
    g = G(12121)
    m = M()
    for x in (-0.8, 0.8):
        for z in (-0.8, 0.8):
            tubo(g, m, (x, -0.3, z), (x * 0.35, 4.6, z * 0.35), 0.05, "naval_blanco", lados=5)
    caja(g, m, -0.4, 0.4, 4.6, 4.8, -0.4, 0.4, "naval_blanco")
    tubo(g, m, (0, 4.6, 0), (0, -0.5, 0), 0.07, "metal_viejo", lados=6)
    caja(g, m, -0.4, 0.4, 1.6, 2.2, -0.4, 0.4, "naval_naranja")
    caja(g, m, 1.0, 1.8, 0.0, 0.8, -0.4, 0.4, "naval_azul")
    disco(g, m, 0, 0, 0.6, -0.03, 0.04, "tierra_osc", lados=10)
    nucleo(g, 0.0, 1.0, -1.0)
    solido(g, -0.8, 0.8, 0, 4.8, -0.8, 0.8)
    return fin(g, "hs_muestreo_a", (3.2, 2.2), 4.8)


def hs_testigos():
    """Bandejas con testigos de roca alineados, en su caballete."""
    g = G(12122)
    rnd = random.Random(12122)
    m = M()
    for x in (-1.0, 1.0):
        tubo(g, m, (x, 0, -0.5), (x, 0.8, 0.0), 0.04, "metal_osc", lados=4)
        tubo(g, m, (x, 0, 0.5), (x, 0.8, 0.0), 0.04, "metal_osc", lados=4)
    caja(g, m, -1.2, 1.2, 0.8, 0.86, -0.5, 0.5, "madera_clara")
    for i in range(5):
        z = -0.4 + i * 0.2
        x = -1.1
        while x < 1.0:
            L = rnd.uniform(0.2, 0.5)
            tubo(g, m, (x, 0.92, z), (x + L, 0.92, z), 0.05, rnd.choice(("roca_gris", "estrato_osc", "arenisca", "piedra_roja")), lados=6)
            x += L + 0.04
    solido(g, -1.2, 1.2, 0, 1.0, -0.5, 0.5)
    return fin(g, "hs_testigos", (2.6, 1.4), 1.1)


def hs_sensor_a():
    """Sensor sismico: pica clavada, cable al registrador y su antenita (en grupo de tres)."""
    g = G(12131)
    for i, (x, z) in enumerate(((0, 0), (2.2, 1.2), (-1.8, 1.6))):
        cil(g, M(), x, -0.4, z, 0.08, 0.05, 0.7, "metal_viejo", lados=6)
        caja(g, M(), x - 0.12, x + 0.12, 0.3, 0.5, z - 0.12, z + 0.12, "naval_naranja")
        if i == 0:
            caja(g, M(), -0.3, 0.3, 0.0, 0.4, -0.9, -0.5, "naval_azul")
            tubo(g, M(), (0.2, 0.4, -0.7), (0.2, 1.6, -0.7), 0.015, "metal_osc", lados=3)
        else:
            cable(g, M(), (x, 0.35, z), (0, 0.2, -0.7), 0.0, "goma", r=0.012, n=3)
    nucleo(g, 0.0, 0.5, -1.0)
    return fin(g, "hs_sensor_a", (4.8, 3.2), 1.7)


def hs_sensor_b():
    """Racimo de sensores meteorologicos en un poste: veleta, piranometro y caja."""
    g = G(12132)
    m = M()
    tubo(g, m, (0, -0.5, 0), (0, 3.2, 0), 0.05, "metal_viejo", lados=6)
    tubo(g, m, (-0.8, 3.0, 0), (0.8, 3.0, 0), 0.03, "metal_osc", lados=4)
    g.esfera(*m.p(-0.8, 3.15, 0), 0.12, "cristal", lados=8, anillos=4, achat=0.5)
    caja(g, m, 0.7, 0.9, 3.0, 3.3, -0.05, 0.05, "naval_naranja")
    poli(g, m.hijo((0.8, 3.3, 0), rot(yaw=90)), [(0, 0), (0.4, 0), (0.4, 0.2), (0, 0.2)], 0.02, "naval_naranja")
    caja(g, m, -0.25, 0.25, 1.2, 1.8, 0.06, 0.3, "naval_blanco")
    caja(g, m.hijo((0, 2.2, 0.1), rot(pitch=-30)), -0.4, 0.4, -0.02, 0.02, 0.0, 0.6, "panel_solar")
    nucleo(g, 0.0, 1.0, -0.5)
    solido(g, -0.15, 0.15, 0, 3.2, -0.15, 0.15)
    return fin(g, "hs_sensor_b", (2.0, 1.4), 3.4)


def hs_lab_cupula():
    """Modulo de laboratorio hinchable de cupula, con su esclusa y las ventanas redondas."""
    g = G(12141)
    m = M()
    g.esfera(0, 0.0, 0, 3.4, "naval_blanco", lados=16, anillos=8, achat=0.72)
    for j in range(5):
        a = math.tau * j / 5 + 0.3
        g.esfera(*m.p(math.cos(a) * 3.0, 1.4, math.sin(a) * 3.0), 0.35, "cristal", lados=8, anillos=4, achat=0.3)
    caja(g, m, -0.8, 0.8, 0.0, 2.0, -4.4, -2.8, "naval_naranja")
    caja(g, m, -0.5, 0.5, 0.0, 1.8, -4.45, -4.38, "hueco")
    cil(g, m, 1.8, 2.3, 0.5, 0.1, 0.1, 1.2, "metal_osc", lados=5)
    g.ancla("luz", 0, 2.0, -4.6, 0.9, 0.95, 1.0, 7.0)
    nucleo(g, 0.0, 1.0, -4.6)
    solido(g, -3.0, 3.0, 0, 2.4, -3.0, 3.0)
    solido(g, -0.8, 0.8, 0, 2.0, -4.4, -2.8)
    return fin(g, "hs_lab_cupula", (7.0, 8.8), 2.5)


def hs_lab_contenedor():
    """Contenedor-laboratorio: ventanas, climatizador, escalerilla y el logotipo de la agencia."""
    g = G(12142)
    m = M()
    caja(g, m, -3.0, 3.0, 0.3, 2.9, -1.2, 1.2, "naval_blanco")
    caja(g, m, -3.05, 3.05, 1.2, 1.4, -1.25, 1.25, "naval_azul")
    for x in (-2.0, 0.0):
        caja(g, m, x - 0.5, x + 0.5, 1.6, 2.4, -1.25, -1.2, "cristal")
    caja(g, m, 1.4, 2.2, 0.3, 2.3, -1.25, -1.2, "metal_osc")
    caja(g, m, 3.0, 3.5, 1.0, 2.2, -0.6, 0.6, "metal_viejo")
    for i in range(3):
        caja(g, m, 1.4, 2.2, i * 0.15, i * 0.15 + 0.1, -1.6 + i * 0.12, -1.2, "metal_viejo")
    g.esfera(*m.p(-1.0, 2.2, 1.25), 0.4, "naval_azul", lados=10, anillos=4, achat=0.1)
    for x in (-3.0, 3.0):
        for z in (-1.1, 1.1):
            caja(g, m, x - 0.15, x + 0.15, -0.3, 0.3, z - 0.15, z + 0.15, "metal_osc")
    g.ancla("luz", 1.8, 2.6, -1.5, 0.9, 0.95, 1.0, 6.0)
    nucleo(g, 1.8, 1.0, -1.8)
    solido(g, -3.0, 3.0, 0, 2.9, -1.2, 1.2)
    return fin(g, "hs_lab_contenedor", (7.2, 3.6), 3.0)


def hs_lab_tienda():
    """Tienda blanca de laboratorio de arcos, con el lateral recogido y las mesas dentro a la vista."""
    g = G(12143)
    m = M()
    n = 10
    for z in (-2.5, -0.8, 0.8, 2.5):
        for j in range(n):
            a0, a1 = math.pi * j / n, math.pi * (j + 1) / n
            tubo(g, m, (math.cos(a0) * 2.4, math.sin(a0) * 2.4, z), (math.cos(a1) * 2.4, math.sin(a1) * 2.4, z), 0.04, "metal_viejo", lados=4)
    for j in range(n):
        if j < 2:
            continue
        a0, a1 = math.pi * j / n, math.pi * (j + 1) / n
        g.hexa([m.p(math.cos(a0) * 2.42, math.sin(a0) * 2.42, -2.6), m.p(math.cos(a1) * 2.42, math.sin(a1) * 2.42, -2.6),
                m.p(math.cos(a1) * 2.42, math.sin(a1) * 2.42, 2.6), m.p(math.cos(a0) * 2.42, math.sin(a0) * 2.42, 2.6),
                m.p(math.cos(a0) * 2.38, math.sin(a0) * 2.38, -2.6), m.p(math.cos(a1) * 2.38, math.sin(a1) * 2.38, -2.6),
                m.p(math.cos(a1) * 2.38, math.sin(a1) * 2.38, 2.6), m.p(math.cos(a0) * 2.38, math.sin(a0) * 2.38, 2.6)], "naval_blanco")
    caja(g, m, 0.6, 2.0, 0.75, 0.8, -2.0, 2.0, "metal_viejo")
    caja(g, m, 1.0, 1.4, 0.8, 1.2, -1.2, -0.8, "pantalla")
    cil(g, m, 1.2, 0.8, 0.6, 0.12, 0.08, 0.5, "metal_osc", lados=6)
    nucleo(g, 1.4, 1.0, -2.0)
    solido(g, -2.4, 2.4, 0, 2.4, -2.6, 2.6)
    return fin(g, "hs_lab_tienda", (5.2, 5.6), 2.5)


def hs_neveras():
    """Neveras de muestras en fila, con sus pilotos verdes y las placas solares encima."""
    g = G(12151)
    m = M()
    for i in range(3):
        x = -1.6 + i * 1.6
        caja(g, m, x - 0.65, x + 0.65, 0.0, 1.5, -0.5, 0.5, "naval_blanco")
        caja(g, m, x - 0.5, x + 0.5, 1.2, 1.3, -0.52, -0.5, "luz_verde")
        caja(g, m.hijo((x, 1.55, 0), rot(pitch=-15)), -0.7, 0.7, -0.03, 0.03, -0.55, 0.55, "panel_solar")
    nucleo(g, 0.0, 1.0, -0.7)
    solido(g, -2.3, 2.3, 0, 1.6, -0.5, 0.5)
    return fin(g, "hs_neveras", (4.8, 1.4), 1.7)


def hs_antena_sat():
    """Antena de enlace por satelite en tripode, apuntando alto."""
    g = G(12152)
    m = M()
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 1.2, 0, math.sin(a) * 1.2), (0, 1.8, 0), 0.05, "metal_viejo", lados=5)
    tubo(g, m, (0, 1.7, 0), (0, 2.35, 0), 0.09, "metal_osc", lados=6)
    plato(g, (0, 2.4, 0), (0.0, 1.0, 0.7), 1.3, 0.35, "naval_blanco", lados=14, anillos=3)
    tubo(g, m, (0, 2.4, 0), (0, 3.3, 0.6), 0.03, "metal_osc", lados=4)
    caja(g, m, 0.8, 1.4, 0.0, 0.5, -0.3, 0.3, "naval_azul")
    nucleo(g, 0.0, 1.0, -1.3)
    solido(g, -0.4, 0.4, 0, 2.2, -0.4, 0.4)
    return fin(g, "hs_antena_sat", (3.0, 3.0), 3.4)


def hs_terminal():
    """Poste de informacion de la agencia: pantalla, logotipo y baliza."""
    g = G(12153)
    m = M()
    caja(g, m, -0.4, 0.4, -0.4, 0.2, -0.3, 0.3, "hormigon_viejo")
    caja(g, m, -0.3, 0.3, 0.2, 2.2, -0.15, 0.15, "naval_azul")
    caja(g, m, -0.25, 0.25, 1.3, 1.9, -0.17, -0.15, "pantalla")
    g.esfera(*m.p(0, 2.3, 0), 0.14, "luz_verde", lados=8, anillos=4)
    g.ancla("luz", 0, 2.3, 0, 0.3, 1.0, 0.4, 4.0)
    nucleo(g, 0.0, 1.4, -0.5)
    solido(g, -0.3, 0.3, 0, 2.2, -0.2, 0.2)
    return fin(g, "hs_terminal", (1.0, 0.8), 2.4)


def hs_estacas():
    """Estacas de topografo con banderines naranjas en rejilla (se pisa)."""
    g = G(12154)
    rnd = random.Random(12154)
    for i in range(4):
        for j in range(4):
            x, z = -6 + i * 4 + rnd.uniform(-0.3, 0.3), -6 + j * 4 + rnd.uniform(-0.3, 0.3)
            tubo(g, M(), (x, -0.2, z), (x, 0.8, z), 0.02, "madera_clara", lados=4)
            poli(g, M((x, 0.8, z), rot(yaw=rnd.uniform(0, 360))), [(0, 0), (0.25, -0.06), (0, -0.14)], 0.01, "naval_naranja")
    return fin(g, "hs_estacas", (13.0, 13.0), 0.9)


def hs_maletas():
    """Maletas rigidas de material, una abierta con instrumental."""
    g = G(12155)
    rnd = random.Random(12155)
    for i in range(5):
        mc = M((rnd.uniform(-1.2, 1.2), 0, rnd.uniform(-0.8, 0.8)), rot(yaw=rnd.uniform(0, 180)))
        k = rnd.choice(("naval_naranja", "militar_gris", "naval_amarillo"))
        caja(g, mc, -0.4, 0.4, 0.0, 0.25, -0.3, 0.3, k)
        if i == 2:
            caja(g, mc.hijo((0, 0.25, 0.3), rot(pitch=-100)), -0.4, 0.4, 0.0, 0.08, -0.6, 0.0, k)
            caja(g, mc, -0.3, 0.3, 0.25, 0.3, -0.25, 0.25, "goma")
            cil(g, mc, -0.1, 0.3, 0.0, 0.06, 0.06, 0.15, "cristal", lados=6)
    solido(g, -1.6, 1.6, 0, 0.3, -1.1, 1.1)
    return fin(g, "hs_maletas", (3.4, 2.4), 0.4)


def hs_globo():
    """Globo cautivo de observacion (a 20 m), con su cable y el torno al suelo: se ve desde muy lejos."""
    g = G(12161)
    m = M()
    caja(g, m, -1.0, 1.0, 0.0, 1.0, -1.0, 1.0, "naval_azul")
    cil(g, m.hijo((0, 0.9, 0), rot(roll=90)), 0, -0.5, 0, 0.4, 0.4, 1.0, "metal_osc", lados=10)
    tubo(g, m, (0, 1.0, 0), (0.6, 19.0, 0.4), 0.015, "metal_osc", lados=3)
    mg = M((0.6, 21.5, 0.4), rot(yaw=30))
    tubo(g, mg, (0, 0, -4.0), (0, 0, 3.0), 2.2, "naval_blanco", lados=14)
    g.esfera(*mg.p(0, 0, -4.0), 2.2, "naval_blanco", lados=14, anillos=6, achat=0.9)
    tubo(g, mg, (0, 0, 3.0), (0, 0, 4.2), 2.2, "naval_blanco", lados=14, r1=0.8)
    for R in (rot(), rot(roll=90), rot(roll=-90)):
        mm = mg.hijo(R=R)
        poli(g, mm.hijo((0, 1.6, 3.4), rot(yaw=90)), [(0, 0), (1.6, 0), (2.2, 1.6), (0.6, 1.6)], 0.06, "naval_naranja")
    caja(g, mg, -0.4, 0.4, -2.8, -2.3, -1.0, 1.0, "metal_osc")
    g.ancla("baliza", 0.6, 19.2, 0.4)
    nucleo(g, 0.0, 1.0, -1.2)
    solido(g, -1.0, 1.0, 0, 1.0, -1.0, 1.0)
    return fin(g, "hs_globo", (2.4, 2.4), 24.0)


PIEZAS = [
    ("hs_baliza_a", hs_baliza_a), ("hs_baliza_b", hs_baliza_b),
    ("hs_dron_a", hs_dron_a), ("hs_dron_b", hs_dron_b), ("hs_dron_c", hs_dron_c),
    ("hs_muestreo_a", hs_muestreo_a), ("hs_testigos", hs_testigos), ("hs_sensor_a", hs_sensor_a), ("hs_sensor_b", hs_sensor_b),
    ("hs_lab_cupula", hs_lab_cupula), ("hs_lab_contenedor", hs_lab_contenedor), ("hs_lab_tienda", hs_lab_tienda),
    ("hs_neveras", hs_neveras), ("hs_antena_sat", hs_antena_sat), ("hs_terminal", hs_terminal), ("hs_estacas", hs_estacas),
    ("hs_maletas", hs_maletas), ("hs_globo", hs_globo),
]
SUELO = ["hs_estacas", "hs_sensor_a"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("ciencia", "hs_", PIEZAS, SUELO)
