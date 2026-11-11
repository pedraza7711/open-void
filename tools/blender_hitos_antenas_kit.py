# KIT DE LOS HITOS: ANTENAS Y TECNICA (ha_)
#
# La infraestructura que alguien planto en medio de la nada y luego olvido: torres de comunicaciones
# de celosia (enteras, dobladas, caidas), repetidores, parabolicas, faros de navegacion con su luz que
# aun gira, estaciones meteorologicas pequeñas (mastil con anemometro, garita, lanzador de globos),
# huertos solares, generadores, aerogeneradores y postes con cable. Lo alto se ve de lejos y de noche
# lleva su luz roja. Recetas en server/hitos_recetas/antenas.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_antenas_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def _zapata(g, m, x, z, s=0.6):
    caja(g, m, x - s, x + s, -0.8, 0.25, z - s, z + s, "hormigon_viejo")


def _torre(g, m, H, base, cima, k="naval_blanco", k2="naval_rojo", pasos=None, rnd=None):
    """Torre de celosia de tres patas que se estrecha: patas, anillos y diagonales; franjas rojas/blancas."""
    pasos = pasos or max(4, int(H / 3))
    pts = lambda y: [(math.cos(a) * (base + (cima - base) * y / H), y, math.sin(a) * (base + (cima - base) * y / H))
                     for a in (math.pi / 2, math.pi / 2 + math.tau / 3, math.pi / 2 + 2 * math.tau / 3)]
    for i in range(pasos):
        y0, y1 = H * i / pasos, H * (i + 1) / pasos
        c = k if i % 2 == 0 else k2
        p0, p1 = pts(y0), pts(y1)
        for j in range(3):
            tubo(g, m, p0[j], p1[j], 0.09, c, lados=5)
            tubo(g, m, p0[j], p1[(j + 1) % 3], 0.035, "metal_osc", lados=4)
            tubo(g, m, p1[j], p1[(j + 1) % 3], 0.04, "metal_osc", lados=4)


def _parabolica(g, m, c, eje, R, k="naval_blanco"):
    plato(g, c, eje, R, R * 0.3, k, lados=14, anillos=3)


def ha_torre_a():
    """Torre de comunicaciones de 26 m: celosia roja y blanca, parabolicas, paneles y la luz de aviso."""
    g = G(6101)
    m = M()
    H = 26.0
    _torre(g, m, H, 2.2, 0.6)
    for x, z in ((0, 2.2), (1.9, -1.1), (-1.9, -1.1)):
        _zapata(g, m, x, z)
    _parabolica(g, m, (0.4, H * 0.62, 0.9), (0.2, 0.0, 1.0), 1.0)
    _parabolica(g, m, (-0.6, H * 0.75, -0.5), (-1.0, 0.1, -0.4), 0.7)
    for j in range(3):
        a = math.tau * j / 3
        caja(g, m.hijo((math.cos(a) * 0.9, H * 0.88, math.sin(a) * 0.9), rot(yaw=-math.degrees(a))), -0.08, 0.08, -0.7, 0.7, -0.25, 0.25, "naval_blanco")
    tubo(g, m, (0, H, 0), (0, H + 3.5, 0), 0.06, "metal_osc", lados=5)
    cil(g, m, 0, H + 3.5, 0, 0.14, 0.1, 0.25, "baliza_roja", lados=8)
    g.ancla("baliza", 0, H + 3.65, 0)
    g.ancla("luz", 0, H + 3.6, 0, 1.0, 0.12, 0.05, 18.0)
    nucleo(g, 0.0, 1.0, 0.0)
    solido(g, -2.2, 2.2, 0, H, -2.2, 2.2)
    return fin(g, "ha_torre_a", (5.4, 5.4), H + 3.8)


def ha_torre_b():
    """La misma torre doblada a media altura por un temporal: la punta cuelga hacia un lado."""
    g = G(6102)
    m = M()
    H1 = 14.0
    _torre(g, m, H1, 2.2, 1.35)
    for x, z in ((0, 2.2), (1.9, -1.1), (-1.9, -1.1)):
        _zapata(g, m, x, z)
    m2 = M((0, H1, 0), rot(roll=-115, yaw=20))
    _torre(g, m2, 11.0, 1.35, 0.6, k="naval_blanco", k2="naval_rojo")
    _parabolica(g, m2, m2.p(0.4, 6.0, 0.9), (0.8, 0.3, 0.6), 0.9)
    nucleo(g, 0.0, 1.0, 0.0)
    solido(g, -2.2, 2.2, 0, H1, -2.2, 2.2)
    return fin(g, "ha_torre_b", (10.0, 6.0), H1 + 6.0)


def ha_torre_caida():
    """La torre entera en el suelo, de una pieza, con la zapata arrancada."""
    g = G(6103)
    m = M((0, 1.0, -12.0), rot(pitch=90 - 3))
    _torre(g, m, 24.0, 1.8, 0.6)
    caja(g, M((0, 0, -12.5)), -1.6, 1.6, -0.6, 0.8, -1.0, 1.0, "hormigon_roto")
    _parabolica(g, m, m.p(0.8, 15.0, -0.6), (0.6, 1.0, 0.0), 0.9)
    solido(g, -1.8, 1.8, 0, 2.2, -12.5, 12.5)
    return fin(g, "ha_torre_caida", (5.0, 26.0), 2.6)


def ha_caseta():
    """Caseta de equipos: hormigon, puerta de chapa, rejilla del aire acondicionado y bandeja de cables."""
    g = G(6104)
    m = M()
    caja(g, m, -2.2, 2.2, 0.0, 2.6, -1.6, 1.6, "hormigon_viejo")
    caja(g, m, -2.3, 2.3, 2.6, 2.8, -1.7, 1.7, "hormigon_mancha")
    caja(g, m, -0.5, 0.5, 0.0, 2.1, -1.65, -1.58, "chapa_pintada")
    caja(g, m, 1.0, 1.9, 1.0, 1.8, -1.66, -1.6, "metal_osc")
    for i in range(5):
        caja(g, m, 1.05, 1.85, 1.08 + i * 0.15, 1.12 + i * 0.15, -1.68, -1.66, "metal_viejo")
    caja(g, m, 2.2, 2.9, 0.0, 1.0, -0.6, 0.6, "metal_viejo")
    tubo(g, m, (-1.5, 2.8, 0), (-1.5, 3.4, 0), 0.08, "metal_osc", lados=6)
    caja(g, m, -1.9, -1.1, 3.4, 3.5, -0.4, 0.4, "metal_osc")
    nucleo(g, 0.0, 1.0, -1.7)
    solido(g, -2.2, 2.9, 0, 2.8, -1.6, 1.6)
    return fin(g, "ha_caseta", (5.4, 3.6), 3.6)


def ha_repetidor_a():
    """Mastil de 12 m con tres antenas de sector, su panel solar y la caja de baterias al pie."""
    g = G(6111)
    m = M()
    H = 12.0
    cil(g, m, 0, -0.8, 0, 0.6, 0.6, 1.0, "hormigon_viejo", lados=8)
    cil(g, m, 0, 0.2, 0, 0.18, 0.12, H, "metal_viejo", lados=8)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (0, H - 1.0, 0), (math.cos(a) * 0.6, H - 1.0, math.sin(a) * 0.6), 0.04, "metal_osc", lados=4)
        caja(g, m.hijo((math.cos(a) * 0.65, H - 1.6, math.sin(a) * 0.65), rot(yaw=-math.degrees(a) + 90)), -0.15, 0.15, 0.0, 1.4, -0.06, 0.06, "naval_blanco")
    caja(g, m.hijo((0, 3.0, 0.3), rot(pitch=-35)), -0.8, 0.8, -0.03, 0.03, 0.0, 1.3, "panel_solar")
    caja(g, m, -0.5, 0.5, 0.2, 1.3, 0.25, 0.7, "naval_blanco")
    for j in range(3):
        a = math.tau * j / 3 + 0.5
        cable(g, m, (0, H * 0.7, 0), (math.cos(a) * 5.5, 0.1, math.sin(a) * 5.5), 0.1, "metal_osc", r=0.015, n=3)
        caja(g, m, math.cos(a) * 5.5 - 0.3, math.cos(a) * 5.5 + 0.3, -0.4, 0.2, math.sin(a) * 5.5 - 0.3, math.sin(a) * 5.5 + 0.3, "hormigon_viejo")
    cil(g, m, 0, H, 0, 0.1, 0.08, 0.2, "baliza_roja", lados=8)
    g.ancla("baliza", 0, H + 0.12, 0)
    nucleo(g, 0.0, 0.8, 0.8)
    solido(g, -0.6, 0.6, 0, H, -0.6, 0.6)
    return fin(g, "ha_repetidor_a", (11.4, 11.4), H + 0.3)


def ha_repetidor_b():
    """Poste de repetidor improvisado: tubo atado a un bidon lleno de piedras, antena yagi y una bateria."""
    g = G(6112)
    rnd = random.Random(6112)
    m = M((0, 0, 0), rot(roll=4))
    cil(g, m, 0, 0, 0, 0.35, 0.35, 0.9, "oxido_claro", lados=10)
    tubo(g, m, (0, 0.2, 0), (0, 7.0, 0), 0.06, "metal_viejo", lados=6)
    tubo(g, m, (-0.1, 6.6, -1.2), (-0.1, 6.6, 1.2), 0.03, "metal_osc", lados=4)
    for i in range(7):
        z = -1.0 + i * 0.33
        tubo(g, m, (-0.1, 6.6, z), (-0.1 + 0.35 - i * 0.03, 6.6, z), 0.015, "metal_osc", lados=3)
        tubo(g, m, (-0.1, 6.6, z), (-0.1 - 0.35 + i * 0.03, 6.6, z), 0.015, "metal_osc", lados=3)
    caja(g, M(), 0.6, 1.3, 0.0, 0.5, -0.3, 0.3, "naval_amarillo")
    cable(g, M(), (0.0, 1.2, 0.0), (0.9, 0.45, 0.0), 0.2, "goma", r=0.02, n=4)
    for i in range(4):
        roca(g, M(), rnd.uniform(-0.8, 0.8), 0.1, rnd.uniform(-0.8, 0.8), 0.3, 0.25, 0.3, "roca", 6120 + i, n=8)
    nucleo(g, 0.9, 0.5, 0.0)
    solido(g, -0.4, 0.4, 0, 7.0, -0.4, 0.4)
    return fin(g, "ha_repetidor_b", (2.8, 2.8), 7.2)


def ha_parabolica_a():
    """Parabolica de 6 m sobre su pedestal: el plato orientado al cielo."""
    g = G(6113)
    m = M()
    cil(g, m, 0, -0.6, 0, 1.4, 1.2, 1.4, "hormigon_viejo", lados=10)
    cil(g, m, 0, 0.8, 0, 0.5, 0.5, 2.2, "naval_blanco", lados=10)
    caja(g, m, -0.7, 0.7, 2.6, 3.4, -0.6, 0.6, "metal_viejo")
    _parabolica(g, m, (0, 4.2, 0.3), (0.0, 0.8, 0.6), 3.0)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 2.4, 4.6 + math.sin(a) * 1.2, 0.6 + math.sin(a) * 1.4), (0, 6.0, 1.6), 0.04, "metal_osc", lados=4)
    nucleo(g, 0.0, 1.0, 0.0)
    solido(g, -1.4, 1.4, 0, 3.4, -1.4, 1.4)
    return fin(g, "ha_parabolica_a", (6.4, 6.4), 7.0)


def ha_parabolica_b():
    """El plato caido de canto contra el suelo, roto."""
    g = G(6114)
    m = M()
    _parabolica(g, m, (0, 2.4, 0), (0.15, 0.1, 1.0), 2.6, k="blanco_sucio")
    tubo(g, m, (0, 2.4, 0.4), (0.4, 0.2, 2.6), 0.08, "metal_viejo", lados=5)
    hierros(g, m, random.Random(6114), -0.4, 0.4, 0.1, 2.6, n=3, largo=0.6)
    solido(g, -2.4, 2.4, 0, 4.8, -0.6, 1.2)
    return fin(g, "ha_parabolica_b", (5.4, 3.4), 5.0)


def ha_faro_a():
    """Faro de navegacion: torre troncoconica a franjas, galeria y la linterna que aun gira de noche."""
    g = G(6121)
    m = M()
    H = 16.0
    cil(g, m, 0, -1.0, 0, 2.4, 2.4, 1.4, "hormigon_viejo", lados=12)
    for i in range(4):
        y0 = 0.4 + i * (H - 0.4) / 4
        r0 = 1.8 - i * 0.25
        cil(g, m, 0, y0, 0, r0, r0 - 0.25, (H - 0.4) / 4, "naval_blanco" if i % 2 == 0 else "naval_rojo", lados=12)
    cil(g, m, 0, H, 0, 1.4, 1.4, 0.2, "metal_osc", lados=12)
    for j in range(12):
        a = math.tau * j / 12
        tubo(g, m, (math.cos(a) * 1.35, H + 0.2, math.sin(a) * 1.35), (math.cos(a) * 1.35, H + 1.1, math.sin(a) * 1.35), 0.03, "metal_osc", lados=3)
    cil(g, m, 0, H + 0.2, 0, 0.7, 0.7, 1.4, "luz_blanca", lados=10)
    cil(g, m, 0, H + 1.6, 0, 0.9, 0.2, 0.7, "naval_rojo", lados=10)
    caja(g, m, -0.5, 0.5, 0.4, 2.4, -1.85, -1.7, "chapa_pintada")
    g.ancla("luz", 0, H + 0.9, 0, 1.0, 0.95, 0.85, 40.0)
    g.ancla("baliza", 0, H + 0.9, 0)
    fx(g, 0, H + 0.9, 0, "faro")
    nucleo(g, 0.0, 1.0, -1.9)
    solido(g, -1.8, 1.8, 0, H, -1.8, 1.8)
    return fin(g, "ha_faro_a", (4.8, 4.8), H + 2.4)


def ha_faro_b():
    """Torreta de destellos metalica, de 9 m, con escalera y plataforma."""
    g = G(6122)
    m = M()
    H = 9.0
    for x in (-1.0, 1.0):
        for z in (-1.0, 1.0):
            tubo(g, m, (x * 1.4, -0.5, z * 1.4), (x * 0.6, H, z * 0.6), 0.08, "naval_amarillo", lados=5)
            _zapata(g, m, x * 1.4, z * 1.4, 0.4)
    for i in range(1, 4):
        y = H * i / 4
        s = 1.4 - 0.8 * y / H
        for (a, b) in (((-s, -s), (s, -s)), ((s, -s), (s, s)), ((s, s), (-s, s)), ((-s, s), (-s, -s))):
            tubo(g, m, (a[0], y, a[1]), (b[0], y, b[1]), 0.04, "metal_osc", lados=4)
    caja(g, m, -0.9, 0.9, H, H + 0.12, -0.9, 0.9, "metal_viejo")
    cil(g, m, 0, H + 0.12, 0, 0.3, 0.3, 0.5, "luz_blanca", lados=8)
    tubo(g, m, (0, H + 0.6, 0), (0, H + 2.4, 0), 0.04, "metal_osc", lados=4)
    g.ancla("luz", 0, H + 0.4, 0, 1.0, 0.95, 0.9, 25.0)
    g.ancla("baliza", 0, H + 0.4, 0)
    nucleo(g, 0.0, 1.0, 0.0)
    solido(g, -1.4, 1.4, 0, H, -1.4, 1.4)
    return fin(g, "ha_faro_b", (3.6, 3.6), H + 2.4)


def ha_balizas_suelo():
    """Tres balizas de suelo en hilera (marcaban una pista que ya no existe)."""
    g = G(6123)
    for i in range(3):
        z = -4.0 + i * 4.0
        cil(g, M(), 0, -0.2, z, 0.25, 0.2, 0.6, "naval_amarillo", lados=8)
        cil(g, M(), 0, 0.4, z, 0.14, 0.12, 0.18, "luz_verde", lados=8)
        g.ancla("baliza", 0, 0.5, z)
    return fin(g, "ha_balizas_suelo", (1.0, 9.0), 0.7)


def ha_meteo_mastil():
    """Mastil de 10 m con anemometro de cazoletas, veleta y sensores."""
    g = G(6131)
    m = M()
    cil(g, m, 0, -0.6, 0, 0.5, 0.5, 0.8, "hormigon_viejo", lados=8)
    tubo(g, m, (0, 0.2, 0), (0, 10.0, 0), 0.07, "metal_viejo", lados=6)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (0, 10.0, 0), (math.cos(a) * 0.45, 10.0, math.sin(a) * 0.45), 0.02, "metal_osc", lados=3)
        g.esfera(*M().p(math.cos(a) * 0.45, 10.0, math.sin(a) * 0.45), 0.09, "naval_blanco", lados=6, anillos=3, achat=0.6)
    tubo(g, m, (0, 9.2, 0), (0, 9.2, 0.9), 0.02, "metal_osc", lados=3)
    poli(g, m.hijo((0, 9.2, 0.9), rot(yaw=90)), [(0, -0.2), (0.4, -0.2), (0.4, 0.2), (0, 0.2)], 0.02, "naval_rojo")
    for y in (3.0, 6.0):
        caja(g, m, -0.15, 0.15, y, y + 0.4, 0.1, 0.35, "naval_blanco")
    for j in range(3):
        a = math.tau * j / 3
        cable(g, m, (0, 7.0, 0), (math.cos(a) * 4.0, 0.1, math.sin(a) * 4.0), 0.08, "metal_osc", r=0.012, n=3)
    nucleo(g, 0.0, 0.8, 0.4)
    solido(g, -0.3, 0.3, 0, 10.0, -0.3, 0.3)
    return fin(g, "ha_meteo_mastil", (8.4, 8.4), 10.3)


def ha_meteo_garita():
    """Garita de instrumentos: caja blanca de lamas sobre cuatro patas."""
    g = G(6132)
    m = M()
    for x in (-0.5, 0.5):
        for z in (-0.4, 0.4):
            tubo(g, m, (x, -0.3, z), (x, 1.1, z), 0.04, "madera_clara", lados=4)
    caja(g, m, -0.6, 0.6, 1.1, 1.9, -0.5, 0.5, "naval_blanco")
    for i in range(6):
        caja(g, m, -0.62, 0.62, 1.15 + i * 0.12, 1.2 + i * 0.12, -0.52, -0.5, "blanco_sucio")
    caja(g, m.hijo((0, 1.9, 0), rot(roll=8)), -0.75, 0.75, 0.0, 0.08, -0.6, 0.6, "naval_blanco")
    nucleo(g, 0.0, 1.4, -0.6)
    solido(g, -0.6, 0.6, 0, 2.0, -0.5, 0.5)
    return fin(g, "ha_meteo_garita", (1.6, 1.4), 2.1)


def ha_meteo_globos():
    """Caseta de lanzamiento de globos sonda: tejado abatible abierto y un globo desinflado tirado."""
    g = G(6133)
    rnd = random.Random(6133)
    m = M()
    caja(g, m, -1.6, 1.6, 0.0, 2.2, -1.6, 1.6, "naval_blanco")
    caja(g, m, -1.5, 1.5, 0.3, 2.2, -1.5, 1.5, "hueco")
    caja(g, m.hijo((-1.6, 2.2, 0), rot(roll=-120)), 0.0, 1.6, 0.0, 0.08, -1.6, 1.6, "naval_blanco")
    caja(g, m.hijo((1.6, 2.2, 0), rot(roll=120)), -1.6, 0.0, 0.0, 0.08, -1.6, 1.6, "naval_blanco")
    cil(g, m, 1.0, 0.3, 1.0, 0.25, 0.25, 1.4, "metal_viejo", lados=8)
    tela(g, M((3.2, 0, -0.5)), 2.6, 2.0, 0.35, "lona_crema", rnd, n=4)
    nucleo(g, 0.0, 1.0, -1.7)
    solido(g, -1.6, 1.6, 0, 2.2, -1.6, 1.6)
    return fin(g, "ha_meteo_globos", (7.4, 3.6), 3.2)


def _fila_paneles(g, m, n, rotos=0, rnd=None):
    for i in range(n):
        x = -n * 1.1 + 2.2 * i + 1.1
        roto = rnd and i < rotos
        for z in (-0.6, 0.6):
            tubo(g, m, (x - 0.8, -0.3, z), (x - 0.8, 0.9 + z * 0.5, z), 0.04, "metal_viejo", lados=4)
            tubo(g, m, (x + 0.8, -0.3, z), (x + 0.8, 0.9 + z * 0.5, z), 0.04, "metal_viejo", lados=4)
        mp = m.hijo((x, 1.0, 0), rot(pitch=-26 + (rnd.uniform(-30, 40) if roto else 0), roll=(rnd.uniform(-25, 25) if roto else 0)))
        caja(g, mp, -1.0, 1.0, -0.03, 0.03, -0.9, 0.9, "panel_solar")
        caja(g, mp, -1.03, 1.03, -0.05, -0.03, -0.93, 0.93, "metal_viejo")


def ha_paneles_a():
    g = G(6141)
    _fila_paneles(g, M(), 4, rnd=random.Random(6141))
    nucleo(g, 0.0, 1.0, -1.2)
    solido(g, -4.4, 4.4, 0, 1.4, -1.0, 1.0)
    return fin(g, "ha_paneles_a", (9.2, 2.4), 1.6)


def ha_paneles_b():
    """Fila de paneles con la mitad arrancados por el viento."""
    g = G(6142)
    rnd = random.Random(6142)
    _fila_paneles(g, M(), 5, rotos=3, rnd=rnd)
    for i in range(2):
        mc = M((rnd.uniform(-4, 4), 0.1, rnd.uniform(2, 4)), rot(yaw=rnd.uniform(0, 360), roll=rnd.uniform(-10, 10)))
        caja(g, mc, -1.0, 1.0, -0.03, 0.03, -0.9, 0.9, "panel_solar")
    solido(g, -5.5, 5.5, 0, 1.4, -1.0, 1.0)
    return fin(g, "ha_paneles_b", (11.4, 8.0), 1.8)


def ha_baterias():
    """Armarios de baterias con sus rejillas, uno con la puerta abierta."""
    g = G(6143)
    m = M()
    for i, x in enumerate((-1.0, 0.0, 1.0)):
        caja(g, m, x - 0.45, x + 0.45, 0.0, 1.8, -0.4, 0.4, "militar_gris")
        for j in range(3):
            caja(g, m, x - 0.35, x + 0.35, 1.3 + j * 0.12, 1.36 + j * 0.12, -0.42, -0.4, "metal_osc")
    caja(g, m.hijo((1.45, 0, -0.4), rot(yaw=-110)), 0.0, 0.88, 0.05, 1.75, -0.03, 0.0, "militar_gris")
    caja(g, m, 0.6, 1.4, 0.2, 1.2, -0.35, 0.3, "naval_amarillo")
    caja(g, m, -1.6, 1.6, -0.3, 0.0, -0.6, 0.6, "hormigon_viejo")
    nucleo(g, 1.0, 1.0, -0.5)
    solido(g, -1.5, 1.5, 0, 1.8, -0.45, 0.45)
    return fin(g, "ha_baterias", (3.4, 1.6), 1.9)


def ha_generador_a():
    """Grupo electrogeno en su contenedor: escape humeante, deposito y el cuadro de mandos."""
    g = G(6151)
    m = M()
    caja(g, m, -2.4, 2.4, 0.0, 2.4, -1.1, 1.1, "naval_amarillo")
    for x in (-1.8, -0.6, 0.6, 1.8):
        caja(g, m, x - 0.45, x + 0.45, 0.8, 2.0, -1.13, -1.1, "metal_osc")
    caja(g, m, -2.5, 2.5, -0.3, 0.0, -1.2, 1.2, "metal_viejo")
    tubo(g, m, (1.6, 2.4, 0.4), (1.6, 3.8, 0.4), 0.12, "casco_quemado", lados=8)
    cil(g, m, -3.4, 0.0, 0.0, 0.6, 0.6, 1.1, "oxido_claro", lados=10)
    caja(g, m, 2.4, 2.6, 0.8, 1.8, -0.4, 0.4, "pantalla")
    fx(g, 1.6, 3.9, 0.4, "humo")
    nucleo(g, 2.7, 1.2, 0.0)
    solido(g, -4.0, 2.5, 0, 2.4, -1.1, 1.1)
    return fin(g, "ha_generador_a", (8.2, 2.6), 3.9)


def _aero(g, m, H, palas_rotas=False, rnd=None):
    cil(g, m, 0, -0.8, 0, 1.0, 1.0, 1.0, "hormigon_viejo", lados=10)
    cil(g, m, 0, 0.2, 0, 0.35, 0.2, H, "naval_blanco", lados=10)
    caja(g, m, -0.3, 0.3, H - 0.1, H + 0.5, -0.4, 1.2, "naval_blanco")
    cil(g, m.hijo((0, H + 0.2, -0.45), rot(pitch=90)), 0, 0, 0, 0.25, 0.1, 0.3, "naval_blanco", lados=8)
    for j in range(3):
        a = math.tau * j / 3 + 0.3
        L = 4.5 if not (palas_rotas and j > 0) else rnd.uniform(1.0, 2.2)
        mp = M((0, H + 0.2, -0.55), Matrix.Rotation(a, 3, 'Z'))
        poli(g, mp, [(-0.18, 0), (0.18, 0), (0.08, L), (-0.08, L)], 0.06, "naval_blanco")


def ha_aerogenerador_a():
    g = G(6152)
    _aero(g, M(), 12.0)
    nucleo(g, 0.0, 1.0, 0.0)
    solido(g, -0.5, 0.5, 0, 12.0, -0.5, 0.5)
    return fin(g, "ha_aerogenerador_a", (3.0, 3.0), 17.0)


def ha_aerogenerador_b():
    """Con dos palas partidas: una esta en el suelo."""
    g = G(6153)
    rnd = random.Random(6153)
    _aero(g, M(), 10.0, palas_rotas=True, rnd=rnd)
    poli(g, M((2.6, 0.08, 1.4), rot(pitch=90, yaw=30)), [(-0.18, 0), (0.18, 0), (0.08, 3.6), (-0.08, 3.6)], 0.06, "blanco_sucio")
    solido(g, -0.5, 0.5, 0, 10.0, -0.5, 0.5)
    return fin(g, "ha_aerogenerador_b", (7.0, 6.0), 13.0)


def ha_poste():
    """Poste de madera con cruceta, aisladores y el cable roto colgando."""
    g = G(6161)
    m = M((0, 0, 0), rot(roll=5))
    tubo(g, m, (0, -1.0, 0), (0, 8.0, 0), 0.14, "madera_osc", lados=6, r1=0.11)
    caja(g, m, -1.2, 1.2, 7.3, 7.45, -0.08, 0.08, "madera_osc")
    for x in (-1.0, 0.0, 1.0):
        cil(g, m, x, 7.45, 0, 0.06, 0.04, 0.25, "naval_blanco", lados=6)
    cable(g, m, (-1.0, 7.6, 0), (-1.3, 0.1, 2.5), 0.5, "goma", r=0.015, n=6)
    cable(g, m, (1.0, 7.6, 0), (1.0, 6.0, -6.0), 1.2, "goma", r=0.015, n=6)
    nucleo(g, 0.0, 1.0, 0.2)
    solido(g, -0.2, 0.2, 0, 8.0, -0.2, 0.2)
    return fin(g, "ha_poste", (2.6, 2.6), 8.2)


def ha_bobinas():
    """Bobinas de cable abandonadas, una tumbada y desenrollada."""
    g = G(6162)
    rnd = random.Random(6162)
    for i, (x, z, tumb) in enumerate(((-1.2, 0, False), (1.0, 0.6, False), (0.6, -1.6, True))):
        mb = M((x, 0.0 if not tumb else 0.25, z), rot(pitch=90 if tumb else 0, yaw=rnd.uniform(0, 360)))
        if tumb:
            mb = M((x, 0.9, z), rot(roll=90, yaw=rnd.uniform(0, 360)))
        for y in (0.0, 1.0):
            cil(g, mb, 0, y, 0, 0.9, 0.9, 0.08, "madera", lados=12)
        cil(g, mb, 0, 0.08, 0, 0.6, 0.6, 0.92, "goma", lados=12)
    cable(g, M(), (0.6, 0.5, -1.0), (3.4, 0.05, -3.0), 0.0, "goma", r=0.04, n=5)
    solido(g, -2.1, 1.9, 0, 1.1, -2.4, 1.5)
    return fin(g, "ha_bobinas", (6.0, 5.2), 1.9)


def ha_bidones():
    g = G(6163)
    rnd = random.Random(6163)
    for i in range(7):
        x, z = rnd.uniform(-1.5, 1.5), rnd.uniform(-1.2, 1.2)
        k = rnd.choice(("naval_rojo", "naval_azul", "oxido_claro", "naval_amarillo"))
        if rnd.random() < 0.3:
            cil(g, M((x, 0.3, z), rot(roll=90, yaw=rnd.uniform(0, 360))), 0, -0.45, 0, 0.3, 0.3, 0.9, k, lados=10)
        else:
            cil(g, M(), x, 0.0, z, 0.3, 0.3, 0.9, k, lados=10)
    solido(g, -1.6, 1.6, 0, 0.9, -1.4, 1.4)
    return fin(g, "ha_bidones", (3.8, 3.4), 0.95)


PIEZAS = [
    ("ha_torre_a", ha_torre_a), ("ha_torre_b", ha_torre_b), ("ha_torre_caida", ha_torre_caida), ("ha_caseta", ha_caseta),
    ("ha_repetidor_a", ha_repetidor_a), ("ha_repetidor_b", ha_repetidor_b),
    ("ha_parabolica_a", ha_parabolica_a), ("ha_parabolica_b", ha_parabolica_b),
    ("ha_faro_a", ha_faro_a), ("ha_faro_b", ha_faro_b), ("ha_balizas_suelo", ha_balizas_suelo),
    ("ha_meteo_mastil", ha_meteo_mastil), ("ha_meteo_garita", ha_meteo_garita), ("ha_meteo_globos", ha_meteo_globos),
    ("ha_paneles_a", ha_paneles_a), ("ha_paneles_b", ha_paneles_b), ("ha_baterias", ha_baterias),
    ("ha_generador_a", ha_generador_a), ("ha_aerogenerador_a", ha_aerogenerador_a), ("ha_aerogenerador_b", ha_aerogenerador_b),
    ("ha_poste", ha_poste), ("ha_bobinas", ha_bobinas), ("ha_bidones", ha_bidones),
]
SUELO = ["ha_balizas_suelo"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("antenas", "ha_", PIEZAS, SUELO)
