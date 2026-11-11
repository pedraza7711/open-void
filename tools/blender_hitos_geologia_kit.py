# KIT DE LOS HITOS: GEOLOGIA (hg_)
#
# Lo raro que hace el propio planeta: arcos de roca (simple y doble), chimeneas de hada con su
# sombrero de roca dura, geiseres sobre su monticulo de travertino (el chorro lo anima el cliente,
# ancla fx "geiser") y terrazas de pozas, cristales gigantes que brillan (violeta, cian, ambar), rocas
# en equilibrio imposible, el crater con su meteorito de grietas encendidas, fumarolas de azufre con
# vapor, bocas de cueva, columnas de basalto, setas de roca, afloramientos de estratos, grietas, y el
# esqueleto de una bestia colosal (costillas, craneo, vertebras, huesos sueltos).
# Recetas en server/hitos_recetas/geologia.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_geologia_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def _arco(g, rnd, ancho, alto, grueso, k, k2):
    """Arco natural macizo: un tronco de roca continuo por un semiovalo (mas gordo en las patas) con
    bultos encima para que no parezca un tubo."""
    n = 16
    pts = []
    for j in range(n + 1):
        t = math.pi * j / n
        pts.append((math.cos(t) * ancho / 2, math.sin(t) * alto - (1.0 if j in (0, n) else 0.0), 0.0))
    for j in range(n):
        t = math.pi * (j + 0.5) / n
        pata = 1.0 + 0.9 * (1.0 - math.sin(t)) ** 2
        tubo(g, M(), pts[j], pts[j + 1], grueso * pata * rnd.uniform(0.92, 1.05), k if j % 4 else k2, lados=7)
    for j in range(0, n + 1, 2):
        t = math.pi * j / n
        pata = 1.0 + 0.9 * (1.0 - math.sin(t)) ** 2
        s = grueso * pata
        roca(g, M(), pts[j][0], pts[j][1], rnd.uniform(-0.2, 0.2), s * 1.05, s * 0.9, s * 1.15, k2 if j % 4 else k,
             rnd.randint(1, 99999), n=12, plano=False)
    for x in (-ancho / 2, ancho / 2):
        roca(g, M(), x, 0.6, 0, grueso * 2.2, grueso * 1.6, grueso * 1.8, k2, rnd.randint(1, 99999), n=16)


def hg_arco_a():
    g = G(10101)
    rnd = random.Random(10101)
    _arco(g, rnd, 16.0, 13.0, 2.0, "arenisca", "estrato_osc")
    nucleo(g, 0.0, 1.0, -2.6)
    solido(g, -10.0, -6.0, 0, 13.0, -2.2, 2.2)
    solido(g, 6.0, 10.0, 0, 13.0, -2.2, 2.2)
    return fin(g, "hg_arco_a", (22.0, 6.0), 16.0)


def hg_arco_b():
    """Arco pequeño y fino, de roca clara, que parece a punto de caerse."""
    g = G(10102)
    rnd = random.Random(10102)
    _arco(g, rnd, 9.0, 6.5, 1.0, "arenisca_clara", "arenisca")
    nucleo(g, 0.0, 1.0, -1.6)
    solido(g, -6.0, -3.5, 0, 6.5, -1.2, 1.2)
    solido(g, 3.5, 6.0, 0, 6.5, -1.2, 1.2)
    return fin(g, "hg_arco_b", (12.0, 3.4), 8.0)


def _chimenea(g, m, rnd, H, r, k, sombrero="estrato_osc"):
    """Chimenea de hada: fuste continuo que se estrecha con abultamientos de capas, y el sombrero."""
    tramos = max(4, int(H / 1.2))
    prev = (0.0, -0.8, 0.0)
    for i in range(tramos):
        f = (i + 1) / tramos
        q = (rnd.uniform(-0.12, 0.12), -0.8 + (H + 0.8) * f, rnd.uniform(-0.12, 0.12))
        ri = r * (1.0 - 0.45 * f) * rnd.uniform(0.9, 1.05)
        tubo(g, m, prev, q, ri * 1.08, k, lados=8, r1=ri)
        roca(g, m, q[0], q[1] - 0.3, q[2], ri * 1.25, 0.45, ri * 1.2, k, rnd.randint(1, 99999), n=10, plano=False)
        prev = q
    roca(g, m, prev[0], H + 0.35, prev[2], r * 1.3, 0.65, r * 1.2, sombrero, rnd.randint(1, 99999), n=14, plano=False)
    return H + 1.0


def hg_chimenea_a():
    g = G(10111)
    rnd = random.Random(10111)
    h = _chimenea(g, M(), rnd, 11.0, 1.6, "arenisca_clara")
    solido(g, -1.4, 1.4, 0, h, -1.4, 1.4)
    return fin(g, "hg_chimenea_a", (4.0, 4.0), h)


def hg_chimenea_b():
    g = G(10112)
    rnd = random.Random(10112)
    h = _chimenea(g, M(), rnd, 7.0, 1.3, "toba", "basalto")
    solido(g, -1.2, 1.2, 0, h, -1.2, 1.2)
    return fin(g, "hg_chimenea_b", (3.4, 3.4), h)


def hg_chimenea_c():
    """Tres chimeneas pegadas de alturas distintas."""
    g = G(10113)
    rnd = random.Random(10113)
    h = 0
    for (x, z, H, r) in ((0, 0, 9.0, 1.3), (2.4, 0.8, 6.0, 1.0), (-1.8, 1.6, 4.0, 1.1)):
        h = max(h, _chimenea(g, M((x, 0, z)), rnd, H, r, "arenisca"))
    solido(g, -2.6, 3.2, 0, h, -1.2, 2.6)
    return fin(g, "hg_chimenea_c", (6.6, 5.0), h)


def hg_geiser():
    """Geiser: monticulo de travertino en terrazas, la poza humeante y la boca (el chorro lo pone el cliente)."""
    g = G(10121)
    rnd = random.Random(10121)
    m = M()
    for i, (r, y) in enumerate(((7.0, 0.0), (5.2, 0.6), (3.6, 1.2), (2.2, 1.8))):
        disco(g, m, rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), r, y - 0.6, y + 0.15, "travertino" if i % 2 == 0 else "toba",
              lados=16, rnd=rnd, irregular=0.12)
    disco(g, m, 0, 0, 1.4, 1.95, 2.02, "agua_geiser", lados=14)
    cil(g, m, 0, 1.6, 0, 0.45, 0.35, 0.5, "azufre", lados=10)
    for j in range(5):
        a = rnd.uniform(0, math.tau)
        disco(g, m, math.cos(a) * 4.4, math.sin(a) * 4.4, 0.9, 0.62, 0.68, "agua_geiser", lados=8, rnd=rnd, irregular=0.2)
    fx(g, 0, 2.1, 0, "geiser")
    nucleo(g, 0.0, 2.2, -2.4)
    solido(g, -3.6, 3.6, 0, 1.4, -3.6, 3.6)
    return fin(g, "hg_geiser", (14.0, 14.0), 2.2)


def hg_terrazas():
    """Terrazas de pozas escalonadas de travertino blanco (se pisan)."""
    g = G(10122)
    rnd = random.Random(10122)
    m = M()
    for i in range(5):
        z = -4.0 + i * 2.0
        y = i * 0.35
        disco(g, m, rnd.uniform(-0.5, 0.5), z, rnd.uniform(1.8, 2.6), y - 0.4, y + 0.1, "travertino", lados=12, rnd=rnd, irregular=0.18)
        disco(g, m, rnd.uniform(-0.3, 0.3), z, 1.2, y + 0.1, y + 0.13, "agua_geiser", lados=10, rnd=rnd, irregular=0.2)
    fx(g, 0, 0.8, 0, "vapor")
    return fin(g, "hg_terrazas", (6.0, 12.0), 1.8)


def _cristal(g, m, rnd, base, L, r, k, inclina=25):
    a = rnd.uniform(0, 360)
    mc = m.hijo(base, rot(yaw=a, pitch=rnd.uniform(-inclina, inclina), roll=rnd.uniform(-inclina, inclina)))
    tubo(g, mc, (0, -0.5, 0), (0, L * 0.82, 0), r, k, lados=6)
    tubo(g, mc, (0, L * 0.82, 0), (0, L, 0), r, k, lados=6, r1=0.01)


def _drusa(nombre, semilla, k, n, L, r, luz):
    g = G(semilla)
    rnd = random.Random(semilla)
    m = M()
    roca(g, m, 0, 0.0, 0, L * 0.35, L * 0.18, L * 0.35, "basalto", semilla, n=14)
    for i in range(n):
        d = rnd.uniform(0, L * 0.25)
        a = rnd.uniform(0, math.tau)
        f = 1.0 - d / (L * 0.4)
        _cristal(g, m, rnd, (math.cos(a) * d, 0.2, math.sin(a) * d), L * f * rnd.uniform(0.5, 1.0), r * f * rnd.uniform(0.7, 1.1), k)
    g.ancla("luz", 0, L * 0.4, 0, *luz, L * 1.6)
    fx(g, 0, L * 0.5, 0, "brillo")
    nucleo(g, 0.0, 0.8, -L * 0.35)
    solido(g, -L * 0.3, L * 0.3, 0, L * 0.8, -L * 0.3, L * 0.3)
    return fin(g, nombre, (L * 0.9, L * 0.9), L)


def hg_cristales_a():
    return _drusa("hg_cristales_a", 10131, "cristal_violeta", 14, 9.0, 0.7, (0.6, 0.35, 1.0))


def hg_cristales_b():
    return _drusa("hg_cristales_b", 10132, "cristal_cian", 9, 12.0, 0.8, (0.3, 0.85, 0.95))


def hg_cristales_c():
    return _drusa("hg_cristales_c", 10133, "cristal_ambar", 18, 5.0, 0.4, (1.0, 0.6, 0.25))


def hg_cristales_d():
    return _drusa("hg_cristales_d", 10134, "cristal_verde", 11, 7.0, 0.55, (0.35, 1.0, 0.45))


def hg_equilibrio_a():
    """Roca enorme sobre una punta minima."""
    g = G(10141)
    rnd = random.Random(10141)
    roca(g, M(), 0, 0.5, 0, 1.6, 1.4, 1.4, "arenisca", 10142, n=14)
    roca(g, M(), 0.3, 1.9, 0, 0.35, 0.5, 0.35, "estrato_osc", 10143, n=10, plano=False)
    roca(g, M(), 0.6, 4.6, 0.2, 3.2, 2.3, 2.6, "arenisca", 10144, n=20, plano=False)
    nucleo(g, 0.0, 0.8, -1.8)
    solido(g, -1.6, 1.6, 0, 2.2, -1.4, 1.4)
    solido(g, -2.6, 3.8, 2.6, 6.8, -2.4, 2.8)
    return fin(g, "hg_equilibrio_a", (6.8, 5.6), 7.0)


def hg_equilibrio_b():
    """Pila de cantos rodados uno encima de otro, cada vez mas grandes."""
    g = G(10145)
    rnd = random.Random(10145)
    y = 0.0
    for i, s in enumerate((0.8, 1.1, 1.5, 1.2)):
        h = s * 0.75
        roca(g, M(), rnd.uniform(-0.2, 0.2), y + h * 0.85, rnd.uniform(-0.2, 0.2), s, h, s * 0.9, "roca_gris" if i % 2 else "piedra_tallada",
             10150 + i, n=16, plano=False)
        y += h * 1.3
    solido(g, -1.4, 1.4, 0, y, -1.4, 1.4)
    return fin(g, "hg_equilibrio_b", (3.4, 3.4), y + 0.3)


def hg_crater():
    """Crater de impacto de 30 m: corona levantada de roca y el fondo hundido (se pisa)."""
    g = G(10161)
    rnd = random.Random(10161)
    for j in range(28):
        a = math.tau * j / 28
        r = 14.0 + rnd.uniform(-1.0, 1.0)
        roca(g, M(), math.cos(a) * r, 0.4, math.sin(a) * r, 2.6, rnd.uniform(1.0, 1.8), 2.0,
             rnd.choice(("roca_gris", "estrato_osc", "tierra_osc")), 10200 + j, n=10)
    disco(g, M(), 0, 0, 12.5, -1.0, -0.05, "basalto", lados=20, rnd=rnd, irregular=0.08)
    for j in range(12):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(17, 24)
        roca(g, M(), math.cos(a) * d, 0.1, math.sin(a) * d, rnd.uniform(0.4, 0.9), 0.4, rnd.uniform(0.4, 0.9), "roca_gris", 10250 + j, n=8)
    return fin(g, "hg_crater", (36.0, 36.0), 2.2)


def hg_meteorito():
    """El meteorito: negro, picado, con grietas que aun brillan."""
    g = G(10162)
    rnd = random.Random(10162)
    roca(g, M(), 0, 1.0, 0, 2.2, 1.8, 1.9, "obsidiana", 10163, n=22, plano=False)
    for j in range(7):
        a = rnd.uniform(0, math.tau)
        tubo(g, M(), (math.cos(a) * 1.6, rnd.uniform(0.4, 2.2), math.sin(a) * 1.6),
             (math.cos(a + 0.4) * 1.7, rnd.uniform(0.4, 2.2), math.sin(a + 0.4) * 1.7), 0.08, "lava", lados=4)
    disco(g, M(), 0, 0, 3.6, -0.08, 0.05, "hollin", lados=14, rnd=rnd, irregular=0.25)
    g.ancla("luz", 0, 1.4, 0, 1.0, 0.4, 0.1, 9.0)
    fx(g, 0, 2.6, 0, "humo")
    nucleo(g, 0.0, 1.0, -2.4)
    solido(g, -2.0, 2.0, 0, 2.8, -1.8, 1.8)
    return fin(g, "hg_meteorito", (7.2, 7.2), 3.0)


def hg_fumarola_a():
    """Cono de azufre con la boca humeante y costras amarillas."""
    g = G(10171)
    rnd = random.Random(10171)
    m = M()
    cil(g, m, 0, -0.5, 0, 3.4, 0.8, 3.4, "toba", lados=12)
    cil(g, m, 0, 2.9, 0, 0.8, 0.9, 0.2, "azufre", lados=12)
    for j in range(9):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0.8, 3.0)
        roca(g, m, math.cos(a) * d, 2.4 - d * 0.75, math.sin(a) * d, 0.5, 0.25, 0.4, "azufre", 10180 + j, n=8)
    disco(g, m, 0, 0, 5.0, -0.06, 0.04, "azufre", lados=14, rnd=rnd, irregular=0.3)
    fx(g, 0, 3.1, 0, "vapor")
    nucleo(g, 0.0, 1.0, -3.4)
    solido(g, -2.6, 2.6, 0, 2.9, -2.6, 2.6)
    return fin(g, "hg_fumarola_a", (10.0, 10.0), 3.1)


def hg_fumarola_b():
    """Grieta humeante entre rocas ennegrecidas, con un charco de azufre (baja)."""
    g = G(10172)
    rnd = random.Random(10172)
    for j in range(7):
        roca(g, M(), rnd.uniform(-2.5, 2.5), 0.3, rnd.uniform(-1.5, 1.5), rnd.uniform(0.6, 1.3), 0.6, rnd.uniform(0.6, 1.2),
             rnd.choice(("basalto", "hollin", "azufre")), 10190 + j, n=10)
    caja(g, M(), -2.4, 2.4, -0.2, 0.02, -0.25, 0.25, "hollin")
    disco(g, M(), 1.5, 2.2, 1.4, -0.03, 0.03, "azufre", lados=10, rnd=rnd, irregular=0.3)
    fx(g, -1.0, 0.3, 0, "vapor")
    fx(g, 1.2, 0.3, 0, "vapor")
    nucleo(g, 0.0, 0.6, -1.8)
    solido(g, -2.8, 2.8, 0, 0.9, -1.6, 1.6)
    return fin(g, "hg_fumarola_b", (6.4, 6.0), 1.4)


def hg_cueva():
    """Boca de cueva en un afloramiento: la roca encima, la boca negra y piedras delante."""
    g = G(10181)
    rnd = random.Random(10181)
    m = M()
    roca(g, m, 0, 2.6, 3.2, 7.0, 4.6, 5.2, "roca_gris", 10182, n=30)
    roca(g, m, -4.0, 1.2, 1.4, 2.4, 2.2, 2.6, "estrato_osc", 10183, n=14)
    roca(g, m, 4.2, 1.4, 1.8, 2.6, 2.6, 2.4, "estrato_osc", 10184, n=14)
    g.hexa([m.p(-2.4, 0.0, -1.2), m.p(2.4, 0.0, -1.2), m.p(1.4, 3.2, -1.2), m.p(-1.6, 3.4, -1.2),
            m.p(-2.4, 0.0, 1.8), m.p(2.4, 0.0, 1.8), m.p(1.4, 3.2, 1.8), m.p(-1.6, 3.4, 1.8)], "hueco")
    for j in range(5):
        roca(g, m, rnd.uniform(-3, 3), 0.25, rnd.uniform(-4, -1.8), 0.5, 0.4, 0.5, "roca_gris", 10185 + j, n=8)
    fx(g, 0, 1.5, -1.0, "cueva")
    nucleo(g, 0.0, 1.0, -2.0)
    solido(g, -7.0, -2.4, 0, 6.0, -1.0, 8.0)
    solido(g, 2.4, 7.0, 0, 6.0, -1.0, 8.0)
    solido(g, -2.4, 2.4, 3.4, 6.0, -1.0, 8.0)
    solido(g, -2.4, 2.4, 0, 6.0, 2.0, 8.0)
    return fin(g, "hg_cueva", (15.0, 17.0), 7.5)


def hg_basalto():
    """Columnas de basalto hexagonales apretadas, de alturas distintas."""
    g = G(10191)
    rnd = random.Random(10191)
    m = M()
    r = 0.55
    for i in range(-3, 4):
        for j in range(-3, 4):
            x = i * r * 1.75 + (j % 2) * r * 0.87
            z = j * r * 1.5
            d = math.hypot(x, z)
            if d > 3.4:
                continue
            h = 6.5 * (1.0 - d / 4.2) * rnd.uniform(0.7, 1.15) + 0.5
            cil(g, m, x, -0.6, z, r, r, h, "basalto", lados=6)
    nucleo(g, 0.0, 1.0, -3.6)
    solido(g, -3.0, 3.0, 0, 5.0, -3.0, 3.0)
    return fin(g, "hg_basalto", (7.0, 7.0), 7.0)


def hg_seta_roca():
    """Seta de roca: pie fino comido por el viento y un sombrero ancho."""
    g = G(10192)
    rnd = random.Random(10192)
    roca(g, M(), 0, 0.2, 0, 1.3, 0.6, 1.3, "arenisca", 10193, n=12)
    tubo(g, M(), (0, 0.3, 0), (0.2, 3.0, 0), 0.7, "arenisca", lados=8, r1=0.45)
    roca(g, M(), 0.2, 3.6, 0, 2.6, 0.9, 2.2, "estrato_osc", 10194, n=16, plano=False)
    solido(g, -0.8, 0.8, 0, 3.0, -0.8, 0.8)
    solido(g, -2.4, 2.8, 2.9, 4.4, -2.2, 2.2)
    return fin(g, "hg_seta_roca", (5.4, 4.6), 4.5)


def hg_estratos():
    """Afloramiento en capas de colores (una mesa pequeña), con derrubios al pie."""
    g = G(10195)
    rnd = random.Random(10195)
    m = M()
    y = -0.5
    for i, k in enumerate(("estrato_osc", "arenisca", "arenisca_clara", "piedra_roja", "arenisca", "estrato_osc")):
        h = rnd.uniform(0.7, 1.2)
        s = 5.0 - i * 0.35
        roca(g, m, rnd.uniform(-0.2, 0.2), y + h / 2, rnd.uniform(-0.2, 0.2), s, h * 0.6, s * 0.7, k, 10200 + i, n=16, plano=False)
        y += h
    for j in range(8):
        a = rnd.uniform(0, math.tau)
        roca(g, m, math.cos(a) * 5.4, 0.2, math.sin(a) * 4.0, 0.6, 0.4, 0.6, "arenisca", 10210 + j, n=8)
    nucleo(g, 0.0, 1.0, -4.2)
    solido(g, -4.4, 4.4, 0, y, -3.2, 3.2)
    return fin(g, "hg_estratos", (12.0, 9.6), y + 0.4)


def hg_grieta():
    """Grieta en el suelo, larga y oscura, con los bordes levantados (se pisa)."""
    g = G(10196)
    rnd = random.Random(10196)
    pts = []
    x = 0.0
    for i in range(12):
        z = -9.0 + i * 1.6
        x += rnd.uniform(-0.4, 0.4)
        pts.append((x, z))
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        w = rnd.uniform(0.3, 0.7)
        g.hexa([(x0 - w, -2.0, z0), (x0 + w, -2.0, z0), (x1 + w, -2.0, z1), (x1 - w, -2.0, z1),
                (x0 - w, 0.02, z0), (x0 + w, 0.02, z0), (x1 + w, 0.02, z1), (x1 - w, 0.02, z1)], "hueco")
        for l in (-1, 1):
            roca(g, M(), x0 + l * (w + 0.5), 0.05, z0, 0.6, 0.25, 0.9, "tierra_osc", rnd.randint(1, 9999), n=8)
    return fin(g, "hg_grieta", (4.0, 19.0), 0.4)


# ------------------------------------------------------------ el esqueleto colosal

def _hueso(g, m, a, b, r, k="hueso"):
    tubo(g, m, a, b, r, k, lados=7)
    for p in (a, b):
        g.esfera(*m.p(*p), r * 1.5, k, lados=7, anillos=4, achat=0.8)


def hg_costillas():
    """La caja toracica: costillas curvas en dos hileras, saliendo del suelo como arcos (se ve de lejos)."""
    g = G(10301)
    rnd = random.Random(10301)
    m = M()
    for i in range(8):
        z = -7.0 + i * 2.0
        alto = 9.0 * math.sin(math.pi * (i + 0.6) / 8.6)
        for l in (-1, 1):
            if rnd.random() < 0.12:
                continue
            prev = (l * 0.6, alto, z)
            for t in range(1, 6):
                f = t / 5
                q = (l * (0.6 + 4.6 * math.sin(f * math.pi * 0.62)), alto * (1.0 - f * f) - 0.5 * f, z + 0.3 * f)
                tubo(g, m, prev, q, 0.32 - 0.04 * t, "hueso" if i % 2 else "hueso_viejo", lados=6)
                prev = q
    for i in range(9):
        z = -8.0 + i * 2.0
        g.esfera(*m.p(0, 9.0 * math.sin(math.pi * (i + 0.6) / 8.6) + 0.2, z), 0.7, "hueso_viejo", lados=7, anillos=4, achat=0.8)
    nucleo(g, 0.0, 1.0, -8.5)
    for l in (-1, 1):
        solido(g, l * 3.0 - 2.0, l * 3.0 + 2.0, 0, 5.0, -7.0, 7.0)
    return fin(g, "hg_costillas", (11.0, 17.0), 10.0)


def hg_craneo():
    """El craneo: alargado, con las cuencas oscuras, la mandibula suelta y dos cuernos enormes."""
    g = G(10302)
    rnd = random.Random(10302)
    m = M((0, 1.6, 0), rot(roll=12, pitch=-8))
    g.esfera(*m.p(0, 0.2, 1.2), 2.2, "hueso", lados=12, anillos=8, achat=0.75)
    tubo(g, m, (0, -0.2, 0.0), (0, -0.6, -4.2), 1.7, "hueso", lados=8, r1=0.8)
    for l in (-1, 1):
        g.esfera(*m.p(l * 1.1, 0.7, -0.6), 0.6, "hueco", lados=8, anillos=4)
        prev = (l * 1.5, 1.4, 1.6)
        for t in range(1, 6):
            f = t / 5
            q = (l * (1.5 + 3.4 * f), 1.4 + 3.2 * math.sin(f * 2.2), 1.6 + 2.0 * f)
            tubo(g, m, prev, q, 0.55 - 0.09 * t, "hueso_viejo", lados=6)
            prev = q
    mj = M((0.6, 0.35, -2.2), rot(yaw=18, roll=-6))
    tubo(g, mj, (-1.2, 0, 0.8), (-0.4, 0, -3.0), 0.35, "hueso_viejo", lados=6)
    tubo(g, mj, (1.2, 0, 0.8), (0.4, 0, -3.0), 0.35, "hueso_viejo", lados=6)
    for j in range(5):
        g.esfera(*m.p(rnd.uniform(-0.8, 0.8), -1.2, -3.2 + j * 0.5), 0.18, "hueso", lados=5, anillos=3, achat=1.6)
    nucleo(g, 0.0, 1.0, -5.0)
    solido(g, -2.4, 2.4, 0, 4.0, -4.6, 3.4)
    return fin(g, "hg_craneo", (12.0, 11.0), 8.0)


def hg_vertebras():
    """La columna vertebral: vertebras grandes en fila curva, medio enterradas."""
    g = G(10303)
    rnd = random.Random(10303)
    m = M()
    for i in range(12):
        t = i / 11
        x = math.sin(t * 2.4) * 3.0
        z = -10.0 + t * 20.0
        s = 1.0 - abs(t - 0.4) * 0.8
        mv = M((x, 0.3, z), rot(yaw=math.degrees(math.cos(t * 2.4) * 0.4), roll=rnd.uniform(-10, 10)))
        cil(g, mv.hijo(R=rot(pitch=90)), 0, -0.4 * s, 0, 0.7 * s, 0.7 * s, 0.8 * s, "hueso_viejo", lados=8)
        tubo(g, mv, (0, 0.5 * s, 0), (0, 1.8 * s, 0.3), 0.18 * s, "hueso", lados=5)
        for l in (-1, 1):
            tubo(g, mv, (0, 0.2, 0), (l * 1.3 * s, 0.4, 0), 0.14 * s, "hueso", lados=5)
    solido(g, -3.4, 3.4, 0, 1.4, -10.4, 10.4)
    return fin(g, "hg_vertebras", (8.0, 22.0), 2.2)


def hg_huesos():
    """Huesos largos sueltos (un femur del tamaño de un camion) y unos cuantos menores."""
    g = G(10304)
    rnd = random.Random(10304)
    _hueso(g, M((0, 0.6, 0), rot(yaw=30)), (0, 0, -4.0), (0, 0.3, 4.0), 0.55)
    for i in range(4):
        mh = M((rnd.uniform(-4, 4), 0.25, rnd.uniform(-4, 4)), rot(yaw=rnd.uniform(0, 360)))
        L = rnd.uniform(1.2, 2.6)
        _hueso(g, mh, (0, 0, -L), (0, 0.1, L), 0.2, "hueso_viejo")
    solido(g, -2.6, 2.6, 0, 1.4, -4.0, 4.0)
    return fin(g, "hg_huesos", (10.0, 10.0), 1.6)


def hg_penasco_a():
    g = G(10401)
    roca(g, M(), 0, 2.4, 0, 4.2, 3.4, 3.6, "roca_gris", 10402, n=24)
    roca(g, M(), 3.8, 0.8, 1.6, 1.6, 1.2, 1.4, "roca_gris", 10403, n=12)
    solido(g, -3.6, 3.6, 0, 4.8, -3.0, 3.0)
    return fin(g, "hg_penasco_a", (11.0, 8.0), 5.6)


def hg_penasco_b():
    g = G(10404)
    roca(g, M(), 0, 1.6, 0, 3.0, 2.6, 2.2, "arenisca", 10405, n=20)
    roca(g, M(), -2.6, 0.6, -1.6, 1.2, 1.0, 1.2, "estrato_osc", 10406, n=10)
    solido(g, -2.6, 2.6, 0, 3.6, -1.8, 1.8)
    return fin(g, "hg_penasco_b", (8.0, 6.0), 4.2)


PIEZAS = [
    ("hg_arco_a", hg_arco_a), ("hg_arco_b", hg_arco_b),
    ("hg_chimenea_a", hg_chimenea_a), ("hg_chimenea_b", hg_chimenea_b), ("hg_chimenea_c", hg_chimenea_c),
    ("hg_geiser", hg_geiser), ("hg_terrazas", hg_terrazas),
    ("hg_cristales_a", hg_cristales_a), ("hg_cristales_b", hg_cristales_b), ("hg_cristales_c", hg_cristales_c),
    ("hg_cristales_d", hg_cristales_d),
    ("hg_equilibrio_a", hg_equilibrio_a), ("hg_equilibrio_b", hg_equilibrio_b),
    ("hg_crater", hg_crater), ("hg_meteorito", hg_meteorito),
    ("hg_fumarola_a", hg_fumarola_a), ("hg_fumarola_b", hg_fumarola_b), ("hg_cueva", hg_cueva),
    ("hg_basalto", hg_basalto), ("hg_seta_roca", hg_seta_roca), ("hg_estratos", hg_estratos), ("hg_grieta", hg_grieta),
    ("hg_costillas", hg_costillas), ("hg_craneo", hg_craneo), ("hg_vertebras", hg_vertebras), ("hg_huesos", hg_huesos),
    ("hg_penasco_a", hg_penasco_a), ("hg_penasco_b", hg_penasco_b),
]
SUELO = ["hg_terrazas", "hg_crater", "hg_grieta"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("geologia", "hg_", PIEZAS, SUELO)
