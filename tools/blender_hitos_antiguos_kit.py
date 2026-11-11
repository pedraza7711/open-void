# KIT DE LOS HITOS: ANTIGUOS (hx_)
#
# Lo que estaba aqui antes que nadie: monolitos negros con glifos que aun brillan, obeliscos (enteros y
# partidos), menhires para levantar circulos, trilitos, altares, arcos tallados, estatuas colosales
# (sentada, la cabeza medio enterrada, la mano que sale del suelo), una piramide escalonada, columnas
# (enteras, partidas, caidas), losas con glifos, braseros, la esfera perfecta y el sarcofago. Piedra
# trabajada con aristas blandas; lo unico que brilla son los glifos (cian o ambar).
# Recetas en server/hitos_recetas/antiguos.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_antiguos_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def glifos(g, m, rnd, x0, x1, y0, y1, z, k="glifo_cian", n=6, fila=True):
    """Glifos tallados que brillan en una cara (plano z, mirando a -Z): rayas y cuadros cortos."""
    filas = max(1, int((y1 - y0) / 0.5)) if fila else 1
    for f in range(filas):
        y = y0 + (f + 0.5) * (y1 - y0) / filas
        x = x0 + 0.1
        while x < x1 - 0.15:
            w = rnd.uniform(0.08, 0.3)
            h = rnd.choice((0.06, 0.06, 0.2, 0.3))
            if rnd.random() < 0.8:
                caja(g, m, x, min(x + w, x1 - 0.05), y - h / 2, y + h / 2, z - 0.02, z + 0.01, k)
            x += w + rnd.uniform(0.06, 0.14)


def _bloque(g, m, x0, x1, y0, y1, z0, z1, k, rnd=None, desgaste=0.0):
    """Bloque de piedra con las esquinas de arriba algo comidas."""
    if rnd and desgaste > 0:
        d = [rnd.uniform(0, desgaste) for _ in range(4)]
        g.hexa([m.p(x0, y0, z0), m.p(x1, y0, z0), m.p(x1, y0, z1), m.p(x0, y0, z1),
                m.p(x0 + d[0], y1 - d[0], z0 + d[0]), m.p(x1 - d[1], y1 - d[1], z0 + d[1]),
                m.p(x1 - d[2], y1 - d[2], z1 - d[2]), m.p(x0 + d[3], y1 - d[3], z1 - d[3])], k)
    else:
        caja(g, m, x0, x1, y0, y1, z0, z1, k)


def hx_monolito_a():
    """Losa negra de 9 m, perfecta, con dos columnas de glifos que brillan."""
    g = G(9101)
    rnd = random.Random(9101)
    m = M()
    caja(g, m, -1.4, 1.4, -1.2, 9.0, -0.5, 0.5, "obsidiana")
    glifos(g, m, rnd, -1.1, -0.2, 1.0, 8.0, -0.5)
    glifos(g, m, rnd, 0.2, 1.1, 1.0, 8.0, -0.5)
    disco(g, m, 0, 0, 3.4, -0.1, 0.08, "piedra_oscura", lados=8)
    g.ancla("luz", 0, 4.0, -1.2, 0.3, 0.85, 1.0, 10.0)
    fx(g, 0, 4.0, -0.6, "glifo")
    nucleo(g, 0.0, 1.2, -0.7)
    solido(g, -1.4, 1.4, 0, 9.0, -0.5, 0.5)
    return fin(g, "hx_monolito_a", (6.8, 6.8), 9.0)


def hx_monolito_b():
    """Monolito de piedra clara, rajado e inclinado, con los glifos apagados salvo uno."""
    g = G(9102)
    rnd = random.Random(9102)
    m = M((0, 0, 0), rot(roll=-9, pitch=4))
    _bloque(g, m, -1.2, 1.2, -1.5, 4.2, -0.6, 0.6, "piedra_tallada", rnd, 0.0)
    m2 = m.hijo((0.15, 4.25, 0), rot(roll=6))
    _bloque(g, m2, -1.15, 1.1, 0.0, 3.0, -0.58, 0.58, "piedra_tallada", rnd, 0.35)
    glifos(g, m, rnd, -0.9, 0.9, 0.8, 3.8, -0.6, k="piedra_oscura")
    glifos(g, m2, rnd, -0.3, 0.6, 1.0, 1.6, -0.58, k="glifo_ambar")
    roca(g, M(), 1.6, 0.2, 0.5, 0.6, 0.4, 0.5, "piedra_tallada", 9103, n=10)
    nucleo(g, 0.0, 1.2, -0.8)
    solido(g, -1.3, 1.3, 0, 7.0, -0.7, 0.7)
    return fin(g, "hx_monolito_b", (3.4, 2.2), 7.3)


def hx_monolito_c():
    """Pilar de bloques apilados, cada uno girado sobre el de abajo: se retuerce hacia arriba."""
    g = G(9104)
    rnd = random.Random(9104)
    y = -1.0
    for i in range(8):
        h = rnd.uniform(0.8, 1.2)
        s = 1.1 - i * 0.07
        mb = M((rnd.uniform(-0.05, 0.05), y, 0), rot(yaw=i * 11))
        _bloque(g, mb, -s, s, 0.0, h, -s, s, "piedra_roja" if i % 3 else "piedra_oscura", rnd, 0.12)
        if i in (3, 5):
            glifos(g, mb, rnd, -s + 0.1, s - 0.1, 0.2, h - 0.2, -s, k="glifo_cian", fila=False)
        y += h
    nucleo(g, 0.0, 1.0, -1.2)
    solido(g, -1.1, 1.1, 0, y, -1.1, 1.1)
    return fin(g, "hx_monolito_c", (2.4, 2.4), y)


def _obelisco(g, m, H, b, k):
    t = b * 0.62
    g.hexa([m.p(-b, 0, -b), m.p(b, 0, -b), m.p(b, 0, b), m.p(-b, 0, b),
            m.p(-t, H, -t), m.p(t, H, -t), m.p(t, H, t), m.p(-t, H, t)], k)
    g.hexa([m.p(-t, H, -t), m.p(t, H, -t), m.p(t, H, t), m.p(-t, H, t),
            m.p(0, H + t * 1.4, 0), m.p(0, H + t * 1.4, 0), m.p(0, H + t * 1.4, 0), m.p(0, H + t * 1.4, 0)], "bronce")


def hx_obelisco_a():
    """Obelisco de 14 m sobre su basa escalonada, con piramidion de bronce."""
    g = G(9111)
    rnd = random.Random(9111)
    m = M()
    for i, s in enumerate((2.6, 2.1, 1.6)):
        caja(g, m, -s, s, -0.8 + i * 0.6 if i == 0 else i * 0.6 - 0.2, i * 0.6 + 0.4, -s, s, "piedra_tallada")
    _obelisco(g, m.hijo((0, 1.6, 0)), 12.5, 0.95, "marmol")
    glifos(g, m.hijo((0, 1.6, 0)), rnd, -0.6, 0.6, 2.0, 9.0, -0.9, k="glifo_ambar", n=4)
    nucleo(g, 0.0, 1.0, -2.8)
    solido(g, -2.6, 2.6, 0, 1.6, -2.6, 2.6)
    solido(g, -1.0, 1.0, 0, 14.0, -1.0, 1.0)
    return fin(g, "hx_obelisco_a", (5.4, 5.4), 15.5)


def hx_obelisco_b():
    """Obelisco caido y partido en tres trozos, junto a su basa vacia."""
    g = G(9112)
    rnd = random.Random(9112)
    caja(g, M(), -2.2, 2.2, -0.6, 1.0, -2.2, 2.2, "piedra_tallada")
    z = 3.0
    for i, (L, b0, b1) in enumerate(((4.5, 0.95, 0.85), (4.0, 0.85, 0.74), (4.2, 0.74, 0.6))):
        mb = M((rnd.uniform(-0.5, 0.5), b0 * 0.9, z), rot(pitch=90, yaw=rnd.uniform(-12, 12), roll=rnd.uniform(-25, 25)))
        g.hexa([mb.p(-b0, 0, -b0), mb.p(b0, 0, -b0), mb.p(b0, 0, b0), mb.p(-b0, 0, b0),
                mb.p(-b1, L, -b1), mb.p(b1, L, -b1), mb.p(b1, L, b1), mb.p(-b1, L, b1)], "marmol")
        z += L + rnd.uniform(0.4, 1.2)
    nucleo(g, 0.0, 1.0, -2.4)
    solido(g, -2.2, 2.2, 0, 1.0, -2.2, 2.2)
    solido(g, -1.2, 1.2, 0, 1.8, 2.6, z)
    return fin(g, "hx_obelisco_b", (5.0, z + 2.6), 2.0)


def _menhir(nombre, semilla, H, k):
    g = G(semilla)
    rnd = random.Random(semilla)
    m = M((0, 0, 0), rot(roll=rnd.uniform(-6, 6), pitch=rnd.uniform(-5, 5)))
    roca(g, m, 0, H * 0.45 - 0.8, 0, 0.9, H * 0.6, 0.55, k, semilla, n=18, plano=False)
    if rnd.random() < 0.6:
        glifos(g, m, rnd, -0.3, 0.3, H * 0.4, H * 0.6, -0.5, k="glifo_cian", fila=False)
    solido(g, -0.7, 0.7, 0, H, -0.5, 0.5)
    return fin(g, nombre, (2.0, 1.4), H)


def hx_menhir_a():
    return _menhir("hx_menhir_a", 9121, 4.6, "piedra_tallada")


def hx_menhir_b():
    return _menhir("hx_menhir_b", 9122, 3.2, "piedra_oscura")


def hx_menhir_c():
    return _menhir("hx_menhir_c", 9123, 5.4, "piedra_verde")


def hx_trilito():
    """Dos piedras de pie y el dintel encima."""
    g = G(9124)
    rnd = random.Random(9124)
    m = M()
    for x in (-1.6, 1.6):
        _bloque(g, m, x - 0.6, x + 0.6, -1.0, 5.0, -0.5, 0.5, "piedra_tallada", rnd, 0.15)
    _bloque(g, m.hijo((0, 0, 0), rot(roll=2)), -2.6, 2.6, 5.0, 6.0, -0.55, 0.55, "piedra_tallada", rnd, 0.2)
    glifos(g, m, rnd, -2.2, 2.2, 5.2, 5.8, -0.55, k="glifo_ambar", fila=False)
    nucleo(g, 0.0, 1.0, -0.8)
    solido(g, -2.2, -1.0, 0, 5.0, -0.5, 0.5)
    solido(g, 1.0, 2.2, 0, 5.0, -0.5, 0.5)
    return fin(g, "hx_trilito", (5.6, 1.6), 6.1)


def hx_altar():
    """Mesa de piedra con un glifo grande encendido y las ofrendas encima."""
    g = G(9125)
    rnd = random.Random(9125)
    m = M()
    caja(g, m, -1.6, 1.6, -0.4, 0.2, -1.0, 1.0, "piedra_oscura")
    _bloque(g, m, -1.2, 1.2, 0.2, 1.0, -0.7, 0.7, "piedra_tallada", rnd, 0.08)
    caja(g, m, -1.4, 1.4, 1.0, 1.2, -0.85, 0.85, "piedra_tallada")
    for j in range(8):
        a = math.tau * j / 8
        caja(g, m.hijo((0, 1.21, 0), rot(yaw=math.degrees(a))), -0.03, 0.03, 0.0, 0.02, 0.15, 0.55, "glifo_cian")
    for i in range(4):
        cil(g, m, rnd.uniform(-1.1, 1.1), 1.2, rnd.uniform(-0.6, 0.6), 0.08, 0.06, 0.15, rnd.choice(("cobre", "bronce", "metal_viejo")), lados=6)
    g.ancla("luz", 0, 1.6, 0, 0.3, 0.85, 1.0, 6.0)
    nucleo(g, 0.0, 1.0, -1.1)
    solido(g, -1.4, 1.4, 0, 1.2, -0.85, 0.85)
    return fin(g, "hx_altar", (3.4, 2.2), 1.3)


def hx_arco_tallado():
    """Arco de 8 m tallado en bloques: dos jambas, dovelas y la clave con un glifo."""
    g = G(9131)
    rnd = random.Random(9131)
    m = M()
    for x in (-3.2, 3.2):
        for i in range(4):
            _bloque(g, m, x - 0.8, x + 0.8, -0.8 + i * 1.3 if i else -0.8, 0.5 + i * 1.3, -0.8, 0.8, "piedra_tallada", rnd, 0.1)
    n = 9
    for j in range(n):
        a0, a1 = math.pi * j / n, math.pi * (j + 1) / n
        R0, R1 = 2.4, 4.0
        g.hexa([m.p(math.cos(a0) * R0 * 1.0, 4.4 + math.sin(a0) * R0, -0.8), m.p(math.cos(a0) * R1, 4.4 + math.sin(a0) * R1, -0.8),
                m.p(math.cos(a1) * R1, 4.4 + math.sin(a1) * R1, -0.8), m.p(math.cos(a1) * R0, 4.4 + math.sin(a1) * R0, -0.8),
                m.p(math.cos(a0) * R0, 4.4 + math.sin(a0) * R0, 0.8), m.p(math.cos(a0) * R1, 4.4 + math.sin(a0) * R1, 0.8),
                m.p(math.cos(a1) * R1, 4.4 + math.sin(a1) * R1, 0.8), m.p(math.cos(a1) * R0, 4.4 + math.sin(a1) * R0, 0.8)],
               "piedra_tallada" if j != n // 2 else "piedra_oscura")
    glifos(g, m, rnd, -0.5, 0.5, 7.2, 8.0, -0.81, k="glifo_cian", fila=False)
    glifos(g, m, rnd, -3.8, -2.6, 0.8, 4.0, -0.81, k="glifo_cian")
    g.ancla("luz", 0, 6.5, -1.4, 0.3, 0.85, 1.0, 8.0)
    nucleo(g, -3.2, 1.2, -1.0)
    solido(g, -4.0, -2.4, 0, 8.0, -0.8, 0.8)
    solido(g, 2.4, 4.0, 0, 8.0, -0.8, 0.8)
    return fin(g, "hx_arco_tallado", (8.4, 2.0), 8.6)


def hx_arco_roto():
    """Media puerta: una jamba entera con el arranque del arco y los bloques del resto por el suelo."""
    g = G(9132)
    rnd = random.Random(9132)
    m = M()
    for i in range(4):
        _bloque(g, m, -4.0, -2.4, -0.8 + i * 1.3 if i else -0.8, 0.5 + i * 1.3, -0.8, 0.8, "piedra_tallada", rnd, 0.15)
    for j in range(3):
        a0, a1 = math.pi * (8 - j) / 9, math.pi * (9 - j) / 9
        g.hexa([m.p(math.cos(a1) * 2.4 - 0.0, 4.4 + math.sin(a1) * 2.4, -0.8), m.p(math.cos(a1) * 4.0, 4.4 + math.sin(a1) * 4.0, -0.8),
                m.p(math.cos(a0) * 4.0, 4.4 + math.sin(a0) * 4.0, -0.8), m.p(math.cos(a0) * 2.4, 4.4 + math.sin(a0) * 2.4, -0.8),
                m.p(math.cos(a1) * 2.4, 4.4 + math.sin(a1) * 2.4, 0.8), m.p(math.cos(a1) * 4.0, 4.4 + math.sin(a1) * 4.0, 0.8),
                m.p(math.cos(a0) * 4.0, 4.4 + math.sin(a0) * 4.0, 0.8), m.p(math.cos(a0) * 2.4, 4.4 + math.sin(a0) * 2.4, 0.8)], "piedra_tallada")
    for i in range(6):
        mb = M((rnd.uniform(0, 5), 0.35, rnd.uniform(-2, 2)), rot(yaw=rnd.uniform(0, 360), roll=rnd.uniform(-20, 20)))
        _bloque(g, mb, -0.7, 0.7, -0.3, 0.6, -0.6, 0.6, "piedra_tallada", rnd, 0.2)
    nucleo(g, -3.2, 1.2, -1.0)
    solido(g, -4.0, -2.4, 0, 6.0, -0.8, 0.8)
    return fin(g, "hx_arco_roto", (10.4, 4.6), 7.4)


def hx_estatua_sentada():
    """Figura colosal sentada en un trono, sin rasgos, con las manos sobre las rodillas (11 m)."""
    g = G(9141)
    rnd = random.Random(9141)
    m = M()
    k = "piedra_tallada"
    _bloque(g, m, -3.0, 3.0, -0.8, 1.0, -3.0, 3.0, "piedra_oscura", rnd, 0.1)
    _bloque(g, m, -2.4, 2.4, 1.0, 4.4, -0.2, 2.6, k, rnd, 0.15)           # el trono
    _bloque(g, m, -2.4, 2.4, 4.4, 8.4, 1.8, 2.6, k, rnd, 0.2)             # respaldo
    _bloque(g, m, -1.8, 1.8, 4.4, 8.0, 0.4, 2.0, k, rnd, 0.3)             # torso
    g.esfera(*m.p(0, 9.1, 1.1), 1.0, k, lados=10, anillos=6, achat=1.2)    # cabeza
    caja(g, m, -1.2, 1.2, 9.6, 10.4, 0.6, 1.6, "piedra_oscura")            # tocado
    for x in (-1.1, 1.1):
        _bloque(g, m, x - 0.6, x + 0.6, 4.4, 5.4, -2.6, 0.6, k, rnd, 0.15)  # muslos
        _bloque(g, m, x - 0.6, x + 0.6, 1.0, 5.4, -2.9, -1.8, k, rnd, 0.1)  # piernas
        _bloque(g, m, x - 0.5, x + 0.5, 5.3, 5.8, -2.4, -0.4, k, rnd, 0.1)  # manos
        caja(g, m, x - 0.65, x + 0.65, 1.0, 1.4, -3.3, -1.7, k)             # pies
    glifos(g, m, random.Random(9142), -2.2, 2.2, 1.4, 3.8, -0.2, k="glifo_ambar")
    nucleo(g, 0.0, 1.2, -3.2)
    solido(g, -2.4, 2.4, 0, 10.0, -3.0, 2.6)
    return fin(g, "hx_estatua_sentada", (6.4, 6.4), 10.4)


def hx_cabeza():
    """La cabeza de una estatua colosal, medio enterrada y ladeada, mirando al cielo."""
    g = G(9143)
    rnd = random.Random(9143)
    m = M((0, 1.4, 0), rot(roll=24, pitch=-12))
    g.esfera(*m.p(0, 0, 0), 2.6, "piedra_tallada", lados=12, anillos=8, achat=1.25)
    caja(g, m, -0.3, 0.3, -0.6, 0.9, -2.75, -2.3, "piedra_tallada")             # nariz
    for x in (-0.95, 0.95):
        caja(g, m, x - 0.45, x + 0.45, 0.55, 0.8, -2.55, -2.35, "piedra_oscura")  # ojos cerrados
    caja(g, m, -0.7, 0.7, -1.3, -1.15, -2.45, -2.25, "piedra_oscura")
    caja(g, m, -2.0, 2.0, 2.4, 3.4, -1.0, 1.4, "piedra_oscura")                  # tocado
    glifos(g, m, rnd, -1.6, 1.6, 2.6, 3.2, -1.0, k="glifo_cian", fila=False)
    _monton = random.Random(9144)
    for i in range(8):
        a = _monton.uniform(0, math.tau)
        roca(g, M(), math.cos(a) * 2.8, 0.2, math.sin(a) * 2.8, 0.9, 0.5, 0.9, "tierra", 9150 + i, n=9)
    nucleo(g, 0.0, 1.0, -3.0)
    solido(g, -2.6, 2.6, 0, 4.0, -2.6, 2.6)
    return fin(g, "hx_cabeza", (7.4, 7.4), 5.6)


def hx_mano():
    """Una mano de piedra gigante que sale del suelo, con la palma abierta al cielo."""
    g = G(9145)
    rnd = random.Random(9145)
    m = M((0, 0, 0), rot(roll=8, pitch=-6))
    tubo(g, m, (0, -1.2, 0), (0, 2.2, 0), 1.1, "piedra_tallada", lados=10, r1=0.95)
    caja(g, m, -1.2, 1.2, 2.0, 3.6, -0.5, 0.5, "piedra_tallada")
    for i, x in enumerate((-0.9, -0.3, 0.3, 0.9)):
        L = (2.2, 2.6, 2.5, 1.9)[i]
        mf = m.hijo((x, 3.6, 0), rot(pitch=-12 - i * 4))
        tubo(g, mf, (0, 0, 0), (0, L * 0.55, 0), 0.26, "piedra_tallada", lados=6)
        tubo(g, mf, (0, L * 0.55, 0), (0, L, -0.35), 0.23, "piedra_tallada", lados=6)
    mp = m.hijo((-1.2, 2.6, -0.2), rot(roll=50))
    tubo(g, mp, (0, 0, 0), (0, 1.6, -0.3), 0.3, "piedra_tallada", lados=6)
    caja(g, m, -0.6, 0.6, 2.8, 2.82, -0.52, -0.5, "glifo_ambar")
    disco(g, M(), 0, 0, 2.2, -0.08, 0.2, "tierra_osc", lados=10, rnd=rnd, irregular=0.3)
    nucleo(g, 0.0, 1.0, -1.4)
    solido(g, -1.2, 1.2, 0, 6.0, -0.8, 0.8)
    return fin(g, "hx_mano", (4.6, 4.6), 6.6)


def hx_piramide():
    """Piramide escalonada de 5 terrazas (10 m) con la escalinata por delante y el santuario arriba."""
    g = G(9151)
    rnd = random.Random(9151)
    m = M()
    y = -0.8
    for i in range(5):
        s = 9.0 - i * 1.7
        h = 2.0 if i else 2.8
        _bloque(g, m, -s, s, y, y + h, -s, s, "piedra_tallada" if i % 2 == 0 else "arenisca", rnd, 0.15)
        y += h
    caja(g, m, -1.8, 1.8, y, y + 2.2, -1.8, 1.8, "piedra_oscura")
    caja(g, m, -0.6, 0.6, y, y + 1.6, -1.85, -1.75, "hueco")
    escalones = 18
    for j in range(escalones):
        yy = -0.8 + (y + 0.8) * j / escalones
        zz = -9.4 + (9.4 - 1.9) * j / escalones
        caja(g, m, -1.4, 1.4, yy, yy + (y + 0.8) / escalones, zz, zz + 0.6, "piedra_tallada")
    glifos(g, m, rnd, -1.6, 1.6, y + 1.7, y + 2.1, -1.8, k="glifo_cian", fila=False)
    g.ancla("luz", 0, y + 1.0, -2.4, 0.3, 0.85, 1.0, 10.0)
    nucleo(g, 0.0, 1.0, -9.8)
    solido(g, -9.0, 9.0, 0, 2.0, -9.0, 9.0)
    solido(g, -5.6, 5.6, 0, 6.0, -5.6, 5.6)
    solido(g, -2.2, 2.2, 0, y + 2.2, -2.2, 2.2)
    return fin(g, "hx_piramide", (18.6, 19.8), y + 2.2)


def hx_escalinata():
    """Escalera ancha que sube a nada: lo que queda de un templo."""
    g = G(9152)
    rnd = random.Random(9152)
    m = M()
    for j in range(8):
        _bloque(g, m, -3.0, 3.0, -0.6, 0.35 * (j + 1), -3.0 + j * 0.6, 2.0, "piedra_tallada", rnd, 0.06)
    for x in (-3.4, 3.4):
        caja(g, m, x - 0.4, x + 0.4, -0.6, 3.6, -3.0, 2.0, "piedra_oscura")
    nucleo(g, 0.0, 1.0, -3.2)
    solido(g, -3.8, 3.8, 0, 2.8, -3.0, 2.0)
    return fin(g, "hx_escalinata", (8.0, 5.4), 3.6)


def _columna(g, m, H, rnd, k="marmol", capitel=True):
    caja(g, m, -0.9, 0.9, -0.6, 0.4, -0.9, 0.9, "piedra_tallada")
    tambores = max(1, int(H / 1.4))
    for i in range(tambores):
        y0 = 0.4 + i * (H - 0.4) / tambores
        cil(g, m.hijo((rnd.uniform(-0.03, 0.03), 0, 0)), 0, y0, 0, 0.6, 0.58, (H - 0.4) / tambores - 0.04, k, lados=12)
    if capitel:
        cil(g, m, 0, H, 0, 0.62, 0.85, 0.4, k, lados=12)
        caja(g, m, -0.95, 0.95, H + 0.4, H + 0.7, -0.95, 0.95, k)


def hx_columna_a():
    g = G(9161)
    _columna(g, M(), 7.0, random.Random(9161))
    solido(g, -0.9, 0.9, 0, 7.7, -0.9, 0.9)
    return fin(g, "hx_columna_a", (2.0, 2.0), 7.7)


def hx_columna_b():
    """Columna partida a media altura, la punta rota."""
    g = G(9162)
    rnd = random.Random(9162)
    _columna(g, M(), 3.4, rnd, capitel=False)
    roca(g, M(), 0, 3.5, 0, 0.6, 0.35, 0.6, "marmol", 9163, n=12)
    solido(g, -0.9, 0.9, 0, 3.8, -0.9, 0.9)
    return fin(g, "hx_columna_b", (2.0, 2.0), 3.9)


def hx_columna_caida():
    """Los tambores de una columna caida en hilera, y el capitel suelto."""
    g = G(9164)
    rnd = random.Random(9164)
    z = -3.5
    for i in range(4):
        cil(g, M((rnd.uniform(-0.3, 0.3), 0.58, z), rot(pitch=90, yaw=rnd.uniform(-10, 10))), 0, 0, 0, 0.6, 0.58, 1.6, "marmol", lados=12)
        z += 1.7 + rnd.uniform(0.0, 0.4)
    caja(g, M((1.4, 0, z), rot(yaw=30, roll=12)), -0.95, 0.95, 0.0, 0.6, -0.95, 0.95, "marmol")
    solido(g, -0.7, 0.7, 0, 1.2, -3.5, z)
    return fin(g, "hx_columna_caida", (4.0, 10.0), 1.3)


def hx_losa_glifos():
    """Losa del suelo con un circulo de glifos encendidos (se pisa)."""
    g = G(9171)
    rnd = random.Random(9171)
    m = M()
    caja(g, m, -3.0, 3.0, -0.3, 0.06, -3.0, 3.0, "piedra_oscura")
    for j in range(24):
        a = math.tau * j / 24
        r = 2.2 if j % 2 else 2.4
        caja(g, m.hijo((math.cos(a) * r, 0.06, math.sin(a) * r), rot(yaw=-math.degrees(a))), -0.05, 0.05, 0.0, 0.02, -0.2, 0.2, "glifo_cian")
    for j in range(6):
        a = math.tau * j / 6
        caja(g, m.hijo((math.cos(a) * 1.2, 0.06, math.sin(a) * 1.2), rot(yaw=-math.degrees(a))), -0.25, 0.25, 0.0, 0.02, -0.06, 0.06, "glifo_cian")
    g.ancla("luz", 0, 0.8, 0, 0.3, 0.85, 1.0, 7.0)
    nucleo(g, 0.0, 0.4, 0.0)
    return fin(g, "hx_losa_glifos", (6.2, 6.2), 0.2)


def hx_losas():
    """Enlosado roto, con huecos y alguna losa levantada (se pisa)."""
    g = G(9172)
    rnd = random.Random(9172)
    for i in range(-3, 4):
        for j in range(-3, 4):
            if rnd.random() < 0.3:
                continue
            mb = M((i * 1.5, 0, j * 1.5), rot(yaw=rnd.uniform(-4, 4), roll=rnd.uniform(-3, 3) if rnd.random() < 0.2 else 0))
            caja(g, mb, -0.7, 0.7, -0.25, rnd.uniform(0.0, 0.12), -0.7, 0.7, rnd.choice(("piedra_tallada", "arenisca", "piedra_tallada")))
    return fin(g, "hx_losas", (10.6, 10.6), 0.3)


def hx_brasero():
    """Brasero de piedra sobre un pedestal: aun arde (o algo arde dentro)."""
    g = G(9173)
    m = M()
    caja(g, m, -0.6, 0.6, -0.3, 1.4, -0.6, 0.6, "piedra_tallada")
    cil(g, m, 0, 1.4, 0, 0.6, 0.9, 0.6, "piedra_oscura", lados=10)
    cil(g, m, 0, 1.8, 0, 0.6, 0.6, 0.2, "brasa", lados=10)
    fx(g, 0, 2.1, 0, "fuego")
    g.ancla("luz", 0, 2.4, 0, 1.0, 0.5, 0.2, 9.0)
    solido(g, -0.6, 0.6, 0, 2.0, -0.6, 0.6)
    return fin(g, "hx_brasero", (1.8, 1.8), 2.1)


def hx_esfera():
    """Esfera de piedra perfecta de 3 m, sobre un anillo de bronce."""
    g = G(9174)
    m = M()
    cil(g, m, 0, -0.2, 0, 1.3, 1.3, 0.4, "bronce", lados=16)
    g.esfera(0, 1.55, 0, 1.5, "piedra_oscura", lados=16, anillos=10)
    for j in range(4):
        a = math.tau * j / 4
        caja(g, m.hijo((math.cos(a) * 1.49, 1.55, math.sin(a) * 1.49), rot(yaw=-math.degrees(a) + 90)), -0.25, 0.25, -0.03, 0.03, -0.01, 0.01, "glifo_cian")
    nucleo(g, 0.0, 1.0, -1.6)
    solido(g, -1.4, 1.4, 0, 3.0, -1.4, 1.4)
    return fin(g, "hx_esfera", (3.2, 3.2), 3.1)


def hx_sarcofago():
    """Sarcofago de piedra con la tapa corrida de lado: esta vacio."""
    g = G(9175)
    rnd = random.Random(9175)
    m = M()
    _bloque(g, m, -0.9, 0.9, -0.2, 1.1, -1.4, 1.4, "piedra_oscura", rnd, 0.05)
    caja(g, m, -0.7, 0.7, 0.3, 1.11, -1.2, 1.2, "hueco")
    mt = M((0.7, 1.1, 0.2), rot(yaw=18, roll=-8))
    _bloque(g, mt, -0.95, 0.95, 0.0, 0.3, -1.45, 1.45, "piedra_tallada", rnd, 0.06)
    glifos(g, mt, rnd, -0.7, 0.7, 0.05, 0.25, -1.45, k="glifo_ambar", fila=False)
    nucleo(g, 0.0, 1.0, -1.6)
    solido(g, -0.9, 0.9, 0, 1.2, -1.4, 1.4)
    return fin(g, "hx_sarcofago", (3.0, 3.4), 1.5)


PIEZAS = [
    ("hx_monolito_a", hx_monolito_a), ("hx_monolito_b", hx_monolito_b), ("hx_monolito_c", hx_monolito_c),
    ("hx_obelisco_a", hx_obelisco_a), ("hx_obelisco_b", hx_obelisco_b),
    ("hx_menhir_a", hx_menhir_a), ("hx_menhir_b", hx_menhir_b), ("hx_menhir_c", hx_menhir_c),
    ("hx_trilito", hx_trilito), ("hx_altar", hx_altar), ("hx_arco_tallado", hx_arco_tallado), ("hx_arco_roto", hx_arco_roto),
    ("hx_estatua_sentada", hx_estatua_sentada), ("hx_cabeza", hx_cabeza), ("hx_mano", hx_mano),
    ("hx_piramide", hx_piramide), ("hx_escalinata", hx_escalinata),
    ("hx_columna_a", hx_columna_a), ("hx_columna_b", hx_columna_b), ("hx_columna_caida", hx_columna_caida),
    ("hx_losa_glifos", hx_losa_glifos), ("hx_losas", hx_losas), ("hx_brasero", hx_brasero), ("hx_esfera", hx_esfera),
    ("hx_sarcofago", hx_sarcofago),
]
SUELO = ["hx_losa_glifos", "hx_losas"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("antiguos", "hx_", PIEZAS, SUELO)
