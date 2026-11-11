# KIT DE LOS HITOS: MILITAR (hv_)
#
# Restos de una guerra que nadie recuerda bien: tanques (enteros y con la torreta volada), un blindado
# de ruedas, bunkeres de hormigon (casamata y cupula medio enterrada), trincheras con sacos terreros,
# alambradas y erizos, un cañon, una bateria antiaerea caida, el puesto de control con su barrera y su
# torre de vigia con foco, tienda de mando, cajas de municion, crateres de obus y dos andadores
# colosales (uno tumbado, otro arrodillado: lo que se ve desde lejos). Pintura militar gastada.
# Recetas en server/hitos_recetas/militar.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_militar_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


def _casco_tanque(g, m, k, L=6.4, W=3.2):
    g.hexa([m.p(-W / 2, 0.5, -L / 2 + 0.6), m.p(W / 2, 0.5, -L / 2 + 0.6), m.p(W / 2, 0.5, L / 2), m.p(-W / 2, 0.5, L / 2),
            m.p(-W / 2, 1.6, -L / 2), m.p(W / 2, 1.6, -L / 2), m.p(W / 2, 1.6, L / 2 - 0.2), m.p(-W / 2, 1.6, L / 2 - 0.2)], k)
    for x in (-W / 2 - 0.25, W / 2 + 0.25):
        caja(g, m, x - 0.35, x + 0.35, 0.0, 1.0, -L / 2 + 0.3, L / 2 - 0.1, "metal_osc")
        for z in [(-L / 2 + 0.8) + i * (L - 1.4) / 4 for i in range(5)]:
            cil(g, m.hijo((x, 0.45, z), rot(roll=90)), 0, -0.3, 0, 0.42, 0.42, 0.6, "goma", lados=10)
        caja(g, m, x - 0.45, x + 0.45, 1.0, 1.1, -L / 2 + 0.2, L / 2, k)


def _torreta(g, m, k, canon=4.2):
    g.hexa([m.p(-1.3, 0.0, -1.2), m.p(1.3, 0.0, -1.2), m.p(1.3, 0.0, 1.5), m.p(-1.3, 0.0, 1.5),
            m.p(-1.0, 0.9, -0.9), m.p(1.0, 0.9, -0.9), m.p(1.0, 0.9, 1.3), m.p(-1.0, 0.9, 1.3)], k)
    cil(g, m, 0.5, 0.9, 0.4, 0.35, 0.35, 0.25, "metal_osc", lados=8)
    tubo(g, m, (0, 0.45, -1.1), (0, 0.5, -1.1 - canon), 0.13, "metal_viejo", lados=8)
    cil(g, m.hijo((0, 0.5, -1.0 - canon), rot(pitch=90)), 0, -0.25, 0, 0.18, 0.18, 0.5, "metal_osc", lados=8)


def hv_tanque_a():
    """Tanque entero, comido por el oxido, con el cañon bajo y una cadena salida."""
    g = G(11101)
    m = M((0, 0, 0), rot(roll=3))
    _casco_tanque(g, m, "militar_verde")
    _torreta(g, m.hijo((0, 1.6, 0.4), rot(yaw=-25, pitch=4)), "militar_verde")
    caja(g, M((2.3, 0.05, -3.8), rot(yaw=20)), -0.3, 0.3, 0.0, 0.08, -2.4, 0.0, "metal_osc")
    for i in range(5):
        caja(g, m, -1.4 + i * 0.7, -1.1 + i * 0.7, 1.6, 1.62, -2.0, 2.0, "oxido_claro")
    nucleo(g, -2.4, 1.2, 0.0)
    solido(g, -2.0, 2.0, 0, 2.6, -3.2, 3.2)
    return fin(g, "hv_tanque_a", (5.0, 9.0), 2.8)


def hv_tanque_b():
    """Tanque con la torreta volada (anda tirada al lado: hv_torreta_suelta) y el casco quemado."""
    g = G(11102)
    rnd = random.Random(11102)
    m = M((0, 0, 0), rot(roll=-4))
    _casco_tanque(g, m, "militar_arena")
    disco(g, m, 0, 0.4, 1.0, 1.55, 1.62, "hollin", lados=12)
    for i in range(6):
        mc = m.hijo((rnd.uniform(-1.2, 1.2), 1.62, rnd.uniform(-2.0, 2.4)), rot(yaw=rnd.uniform(0, 360)))
        poli(g, mc.hijo(R=rot(pitch=90)), dentado(rnd, rnd.uniform(0.5, 1.0), rnd.uniform(0.4, 0.8)), 0.03, "casco_quemado")
    fx(g, 0, 2.0, 0.4, "humo")
    nucleo(g, -2.4, 1.2, 0.0)
    solido(g, -2.0, 2.0, 0, 1.8, -3.2, 3.2)
    return fin(g, "hv_tanque_b", (5.0, 7.0), 2.0)


def hv_torreta_suelta():
    g = G(11103)
    _torreta(g, M((0, 1.15, 0), rot(roll=160, yaw=40)), "militar_arena", canon=3.0)
    solido(g, -1.4, 1.4, 0, 1.2, -1.4, 1.4)
    return fin(g, "hv_torreta_suelta", (4.0, 6.0), 1.4)


def hv_blindado():
    """Transporte blindado de seis ruedas con la rampa de atras bajada."""
    g = G(11104)
    m = M((0, 0, 0), rot(roll=-5))
    g.hexa([m.p(-1.4, 0.8, -3.6), m.p(1.4, 0.8, -3.6), m.p(1.4, 0.8, 3.0), m.p(-1.4, 0.8, 3.0),
            m.p(-1.3, 2.4, -2.6), m.p(1.3, 2.4, -2.6), m.p(1.3, 2.6, 3.0), m.p(-1.3, 2.6, 3.0)], "militar_gris")
    for x in (-1.45, 1.45):
        for z in (-2.4, 0.0, 2.2):
            cil(g, m.hijo((x, 0.65, z), rot(roll=90)), 0, -0.3, 0, 0.65, 0.65, 0.55, "goma", lados=12)
    caja(g, M((0, 0.4, 4.1), rot(pitch=-30)), -1.1, 1.1, -0.06, 0.06, -1.2, 0.0, "militar_gris")
    caja(g, m, -1.2, 1.2, 0.8, 2.3, 2.95, 3.05, "hueco")
    cil(g, m, 0, 2.5, -0.6, 0.5, 0.45, 0.4, "militar_gris", lados=8)
    tubo(g, m, (0, 2.7, -0.9), (0, 2.75, -2.6), 0.06, "metal_osc", lados=6)
    nucleo(g, 0.0, 1.2, 4.3)
    solido(g, -1.8, 1.8, 0, 2.6, -3.6, 3.0)
    return fin(g, "hv_blindado", (4.0, 9.0), 3.0)


def hv_bunker_a():
    """Casamata de hormigon: tronera alargada, entrada por detras con sacos y el tubo de ventilacion."""
    g = G(11111)
    rnd = random.Random(11111)
    m = M()
    g.hexa([m.p(-3.4, -0.6, -2.8), m.p(3.4, -0.6, -2.8), m.p(3.4, -0.6, 2.8), m.p(-3.4, -0.6, 2.8),
            m.p(-2.9, 2.6, -2.3), m.p(2.9, 2.6, -2.3), m.p(2.9, 2.6, 2.3), m.p(-2.9, 2.6, 2.3)], "hormigon_viejo")
    caja(g, m, -3.0, 3.0, 2.6, 3.0, -2.4, 2.4, "hormigon_mancha")
    caja(g, m, -2.0, 2.0, 1.3, 1.7, -2.7, -2.3, "hueco")
    caja(g, m, -0.7, 0.7, -0.4, 1.9, 2.4, 2.9, "hueco")
    for i in range(10):
        a = math.pi * i / 9
        roca(g, m, math.cos(a) * 1.8, 0.25 + (i % 2) * 0.35, 3.6 + math.sin(a) * 0.9, 0.45, 0.22, 0.3, "militar_arena", 11120 + i, n=8)
    tubo(g, m, (1.8, 3.0, 1.2), (1.8, 4.0, 1.2), 0.15, "metal_viejo", lados=6)
    nucleo(g, 0.0, 1.0, -2.9)
    solido(g, -3.2, 3.2, 0, 3.0, -2.6, 2.6)
    return fin(g, "hv_bunker_a", (7.2, 8.0), 4.0)


def hv_bunker_b():
    """Cupula de hormigon medio enterrada, con la tronera mirando al horizonte."""
    g = G(11112)
    m = M()
    g.esfera(0, -1.0, 0, 3.4, "hormigon_viejo", lados=14, anillos=8, achat=0.75)
    caja(g, m, -1.4, 1.4, 0.7, 1.1, -3.4, -2.6, "hueco")
    caja(g, m, -1.5, 1.5, 1.1, 1.3, -3.6, -2.5, "hormigon_mancha")
    roca(g, m, 2.8, 0.2, 1.4, 1.2, 0.6, 1.0, "tierra", 11113, n=10)
    nucleo(g, 0.0, 1.0, -3.6)
    solido(g, -2.6, 2.6, 0, 1.6, -2.6, 2.6)
    return fin(g, "hv_bunker_b", (7.0, 7.0), 1.6)


def hv_trinchera():
    """Tramo de trinchera en zigzag: la zanja y los sacos terreros en el borde (se pisa)."""
    g = G(11121)
    rnd = random.Random(11121)
    pts = [(-8.0, -1.0), (-3.0, 1.0), (2.0, -1.0), (8.0, 1.0)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        g.hexa([(x0, -1.6, z0 - 0.7), (x1, -1.6, z1 - 0.7), (x1, -1.6, z1 + 0.7), (x0, -1.6, z0 + 0.7),
                (x0, 0.02, z0 - 0.7), (x1, 0.02, z1 - 0.7), (x1, 0.02, z1 + 0.7), (x0, 0.02, z0 + 0.7)], "hueco")
        n = int(math.hypot(x1 - x0, z1 - z0) / 0.7)
        for i in range(n):
            t = (i + 0.5) / n
            x, z = x0 + (x1 - x0) * t, z0 + (z1 - z0) * t
            roca(g, M(), x, 0.18, z - 1.1, 0.42, 0.2, 0.28, "militar_arena", rnd.randint(1, 9999), n=8)
            if rnd.random() < 0.6:
                roca(g, M(), x, 0.48, z - 1.1, 0.42, 0.2, 0.28, "militar_arena", rnd.randint(1, 9999), n=8)
    return fin(g, "hv_trinchera", (17.0, 4.6), 0.7)


def hv_sacos():
    """Muro curvo de sacos terreros, tres alturas, a matajunta."""
    g = G(11122)
    rnd = random.Random(11122)
    for f in range(3):
        n = 9 - f
        for i in range(n):
            a = math.pi * 0.15 + math.pi * 0.7 * (i + 0.5 * (f % 2) + 0.25) / 9
            r = 3.0
            mc = M((math.cos(a) * r, f * 0.32, -math.sin(a) * r + 2.2), rot(yaw=math.degrees(a) + 90 + rnd.uniform(-6, 6)))
            g.hexa([mc.p(-0.42, 0.0, -0.26), mc.p(0.42, 0.0, -0.26), mc.p(0.42, 0.0, 0.26), mc.p(-0.42, 0.0, 0.26),
                    mc.p(-0.36, 0.32, -0.2), mc.p(0.36, 0.32, -0.2), mc.p(0.36, 0.32, 0.2), mc.p(-0.36, 0.32, 0.2)],
                   rnd.choice(("militar_arena", "lona_parda", "militar_arena")))
    solido(g, -2.8, 2.8, 0, 1.0, -1.0, 0.0)
    return fin(g, "hv_sacos", (6.4, 3.0), 1.0)


def hv_alambrada():
    """Alambrada de espino en rollos sobre piquetes."""
    g = G(11123)
    m = M()
    for i in range(6):
        x = -6.0 + i * 2.4
        tubo(g, m, (x, -0.3, 0), (x, 1.3, 0), 0.04, "metal_viejo", lados=4)
    for j in range(16):
        z0 = -6.6 + j * 0.85
        for t in range(6):
            a0, a1 = math.tau * t / 6, math.tau * (t + 1) / 6
            tubo(g, m, (z0 + t * 0.14, 0.6 + math.sin(a0) * 0.55, math.cos(a0) * 0.55),
                 (z0 + (t + 1) * 0.14, 0.6 + math.sin(a1) * 0.55, math.cos(a1) * 0.55), 0.012, "metal_osc", lados=3)
    solido(g, -6.5, 6.5, 0, 1.2, -0.6, 0.6)
    return fin(g, "hv_alambrada", (13.6, 1.6), 1.3)


def hv_erizos():
    """Erizos antitanque: tres vigas cruzadas, en hilera de cuatro."""
    g = G(11124)
    rnd = random.Random(11124)
    for i in range(4):
        me = M((-4.5 + i * 3.0, 0.75, rnd.uniform(-0.4, 0.4)), rot(yaw=rnd.uniform(0, 90)))
        for R in (rot(roll=45), rot(roll=-45), rot(pitch=45, yaw=90)):
            mm = me.hijo(R=R)
            caja(g, mm, -0.1, 0.1, -1.1, 1.1, -0.1, 0.1, "oxido_osc")
    solido(g, -5.6, 5.6, 0, 1.5, -1.0, 1.0)
    return fin(g, "hv_erizos", (12.0, 2.6), 1.6)


def hv_canon():
    """Pieza de artilleria de campaña con el escudo y las patas abiertas, apuntando al cielo."""
    g = G(11131)
    m = M()
    for x in (-1.1, 1.1):
        cil(g, m.hijo((x, 0.75, 0), rot(roll=90)), 0, -0.12, 0, 0.75, 0.75, 0.24, "goma", lados=14)
    caja(g, m, -1.0, 1.0, 0.65, 0.85, -0.3, 0.3, "militar_verde")
    for l in (-1, 1):
        tubo(g, m, (l * 0.3, 0.7, 0.2), (l * 1.6, 0.05, 3.6), 0.1, "militar_verde", lados=5)
    poli(g, m.hijo((0, 0.9, -0.5)), [(-1.2, 0), (1.2, 0), (1.0, 1.4), (-1.0, 1.4)], 0.06, "militar_verde")
    tubo(g, m, (0, 1.2, 0.2), (0, 3.4, -3.2), 0.12, "metal_viejo", lados=8)
    nucleo(g, 0.8, 1.0, 0.6)
    solido(g, -1.3, 1.3, 0, 1.6, -0.6, 0.8)
    return fin(g, "hv_canon", (3.6, 7.6), 3.5)


def hv_antiaerea():
    """Bateria antiaerea de cuatro tubos, arrancada de su base y volcada."""
    g = G(11132)
    m = M((0, 1.0, 0), rot(roll=58, yaw=20))
    cil(g, m, 0, -0.8, 0, 1.4, 1.2, 0.8, "militar_gris", lados=12)
    caja(g, m, -1.0, 1.0, 0.0, 1.4, -0.8, 0.8, "militar_gris")
    for x in (-0.6, -0.2, 0.2, 0.6):
        tubo(g, m, (x, 0.9, -0.6), (x, 2.4, -4.6), 0.1, "metal_viejo", lados=6)
    caja(g, m, -0.8, 0.8, 0.6, 1.2, 0.8, 1.2, "goma")
    cil(g, M(), 0, -0.6, 0, 1.8, 1.8, 0.7, "hormigon_roto", lados=12)
    nucleo(g, 0.0, 1.0, -2.0)
    solido(g, -1.8, 1.8, 0, 2.4, -1.8, 1.8)
    return fin(g, "hv_antiaerea", (6.0, 8.0), 3.4)


def hv_caseta_control():
    """Garita de puesto de control con su barrera levantada a medias."""
    g = G(11141)
    m = M()
    caja(g, m, -1.2, 1.2, 0.0, 2.5, -1.2, 1.2, "militar_gris")
    for z in (-1.21,):
        caja(g, m, -1.0, 1.0, 1.2, 2.0, z - 0.02, z + 0.02, "cristal_roto")
    caja(g, m, -1.4, 1.4, 2.5, 2.7, -1.4, 1.4, "metal_viejo")
    caja(g, m, 1.4, 1.8, 0.0, 1.1, -0.2, 0.2, "naval_rojo")
    mb = M((1.6, 1.05, 0), rot(roll=-20))
    caja(g, mb, 0.0, 6.0, -0.08, 0.08, -0.06, 0.06, "naval_blanco")
    for i in range(3):
        caja(g, mb, 0.8 + i * 1.8, 1.6 + i * 1.8, -0.09, 0.09, -0.07, 0.07, "naval_rojo")
    caja(g, m, 7.2, 7.6, 0.0, 1.0, -0.2, 0.2, "naval_rojo")
    cil(g, m, 0.8, 2.7, 0.8, 0.12, 0.12, 0.2, "baliza_roja", lados=8)
    g.ancla("baliza", 0.8, 2.8, 0.8)
    nucleo(g, 0.0, 1.0, -1.4)
    solido(g, -1.2, 1.2, 0, 2.7, -1.2, 1.2)
    return fin(g, "hv_caseta_control", (9.4, 2.8), 3.0)


def hv_torre_vigia():
    """Torre de vigia de acero con su garita y el foco (aun se enciende)."""
    g = G(11142)
    m = M()
    H = 8.0
    for x in (-1.2, 1.2):
        for z in (-1.2, 1.2):
            tubo(g, m, (x * 1.3, -0.4, z * 1.3), (x, H, z), 0.1, "militar_verde", lados=5)
    for y in (2.5, 5.0):
        s = 1.2 * (1.3 - 0.3 * y / H)
        for (a, b) in (((-s, -s), (s, -s)), ((s, -s), (s, s)), ((s, s), (-s, s)), ((-s, s), (-s, -s))):
            tubo(g, m, (a[0], y, a[1]), (b[0], y, b[1]), 0.05, "metal_osc", lados=4)
    caja(g, m, -1.5, 1.5, H, H + 0.15, -1.5, 1.5, "metal_viejo")
    caja(g, m, -1.5, 1.5, H + 0.15, H + 1.1, -1.5, -1.42, "militar_verde")
    caja(g, m, -1.5, -1.42, H + 0.15, H + 1.1, -1.5, 1.5, "militar_verde")
    caja(g, m, 1.42, 1.5, H + 0.15, H + 1.1, -1.5, 1.5, "militar_verde")
    for x in (-1.45, 1.45):
        for z in (-1.45, 1.45):
            tubo(g, m, (x, H, z), (x, H + 2.3, z), 0.04, "metal_osc", lados=4)
    caja(g, m, -1.8, 1.8, H + 2.3, H + 2.45, -1.8, 1.8, "militar_verde")
    cil(g, m.hijo((0.9, H + 1.4, -1.3), rot(pitch=70)), 0, 0, 0, 0.3, 0.38, 0.5, "metal_osc", lados=10)
    cil(g, m.hijo((0.9, H + 1.4, -1.3), rot(pitch=70)), 0, 0.5, 0, 0.36, 0.36, 0.03, "luz_blanca", lados=10)
    g.ancla("luz", 0.9, H + 1.4, -1.9, 1.0, 0.95, 0.85, 22.0)
    nucleo(g, 0.0, 1.0, -1.8)
    solido(g, -1.5, 1.5, 0, H + 2.4, -1.5, 1.5)
    return fin(g, "hv_torre_vigia", (3.8, 3.8), H + 2.5)


def hv_tienda_mando():
    """Tienda de mando de lona verde con su antena de varilla y mesa de mapas fuera."""
    g = G(11143)
    m = M()
    caja(g, m, -2.4, 2.4, 0.0, 1.6, -3.0, 3.0, "lona_verde_osc")
    for z in (-3.0, 3.0):
        g.hexa([m.p(-2.4, 1.6, z), m.p(2.4, 1.6, z), m.p(0, 2.8, z), m.p(0, 2.8, z),
                m.p(-2.4, 1.6, z + (0.04 if z < 0 else -0.04)), m.p(2.4, 1.6, z + (0.04 if z < 0 else -0.04)),
                m.p(0, 2.8, z + (0.04 if z < 0 else -0.04)), m.p(0, 2.8, z + (0.04 if z < 0 else -0.04))], "lona_verde_osc")
    for l in (-1, 1):
        g.hexa([m.p(l * 2.45, 1.6, -3.05), m.p(0, 2.85, -3.05), m.p(0, 2.85, 3.05), m.p(l * 2.45, 1.6, 3.05),
                m.p(l * 2.4, 1.6, -3.05), m.p(0, 2.8, -3.05), m.p(0, 2.8, 3.05), m.p(l * 2.4, 1.6, 3.05)], "lona_verde_osc")
    caja(g, m, -0.6, 0.6, 0.0, 1.8, -3.05, -2.95, "hueco")
    tubo(g, m, (2.8, 0, 2.6), (2.8, 6.0, 2.6), 0.03, "metal_osc", lados=4)
    caja(g, m, -0.8, 0.8, 0.75, 0.8, -4.6, -3.8, "metal_viejo")
    caja(g, m, -0.6, 0.4, 0.8, 0.81, -4.5, -3.9, "lona_crema")
    for x in (-0.7, 0.7):
        tubo(g, m, (x, 0, -4.2), (x, 0.75, -4.2), 0.03, "metal_osc", lados=4)
    nucleo(g, 0.0, 0.9, -4.0)
    solido(g, -2.4, 2.4, 0, 2.8, -3.0, 3.0)
    return fin(g, "hv_tienda_mando", (6.2, 10.0), 6.0)


def hv_municion():
    """Cajas de municion apiladas y un par abiertas, con los proyectiles dentro."""
    g = G(11144)
    rnd = random.Random(11144)
    for i in range(7):
        x, z = rnd.uniform(-1.4, 1.4), rnd.uniform(-1.0, 1.0)
        y = 0.0 if i < 5 else 0.5
        mc = M((x, y, z), rot(yaw=rnd.uniform(-20, 20)))
        caja(g, mc, -0.5, 0.5, 0.0, 0.5, -0.25, 0.25, "militar_verde")
        caja(g, mc, -0.45, 0.45, 0.5, 0.52, -0.2, 0.2, "naval_amarillo")
        if i in (1, 4):
            for j in range(4):
                tubo(g, mc, (-0.35 + j * 0.23, 0.4, -0.15), (-0.35 + j * 0.23, 0.4, 0.15), 0.07, "cobre", lados=6)
    solido(g, -1.8, 1.8, 0, 1.0, -1.3, 1.3)
    return fin(g, "hv_municion", (3.8, 2.8), 1.1)


def hv_crateres():
    """Crateres de obus en grupo, con tierra levantada (se pisan)."""
    g = G(11145)
    rnd = random.Random(11145)
    for c in range(4):
        cx, cz, r = rnd.uniform(-5, 5), rnd.uniform(-5, 5), rnd.uniform(1.2, 2.2)
        disco(g, M(), cx, cz, r, -0.4, -0.02, "tierra_osc", lados=12, rnd=rnd, irregular=0.2)
        for j in range(8):
            a = math.tau * j / 8
            roca(g, M(), cx + math.cos(a) * (r + 0.3), 0.1, cz + math.sin(a) * (r + 0.3), 0.6, 0.25, 0.4, "tierra", rnd.randint(1, 9999), n=8)
    return fin(g, "hv_crateres", (14.0, 14.0), 0.5)


def hv_bandera():
    """Mastil con una bandera hecha jirones (de una faccion que ya no existe)."""
    g = G(11146)
    rnd = random.Random(11146)
    m = M((0, 0, 0), rot(roll=-4))
    tubo(g, m, (0, -0.6, 0), (0, 8.0, 0), 0.07, "metal_viejo", lados=6)
    for i in range(5):
        y = 7.8 - i * 0.3
        L = 2.4 * rnd.uniform(0.4, 1.0)
        caja(g, m.hijo((0.07, y, 0), rot(yaw=rnd.uniform(-10, 10), roll=rnd.uniform(-8, 8))), 0.0, L, -0.3, 0.0, -0.01, 0.01,
             ("naval_rojo", "militar_arena", "naval_rojo", "hollin", "naval_rojo")[i])
    for j in range(4):
        roca(g, M(), rnd.uniform(-0.6, 0.6), 0.2, rnd.uniform(-0.6, 0.6), 0.4, 0.25, 0.35, "militar_arena", 11150 + j, n=8)
    solido(g, -0.2, 0.2, 0, 8.0, -0.2, 0.2)
    return fin(g, "hv_bandera", (3.2, 2.0), 8.1)


def _pierna_mech(g, m, rnd, k):
    tubo(g, m, (0, 0, 0), (0, -3.4, -0.8), 0.55, k, lados=8)
    g.esfera(*m.p(0, -3.4, -0.8), 0.75, "metal_osc", lados=8, anillos=5)
    tubo(g, m, (0, -3.4, -0.8), (0, -6.6, 0.4), 0.45, k, lados=8)
    caja(g, m.hijo((0, -6.8, 0.4)), -0.9, 0.9, -0.3, 0.2, -1.4, 1.0, "metal_osc")


def hv_mech_a():
    """Andador colosal tumbado de lado: el cuerpo, la cabina rota y las patas extendidas (se ve de lejos)."""
    g = G(11161)
    rnd = random.Random(11161)
    m = M((0, 2.6, 0), rot(roll=78, yaw=10))
    caja(g, m, -2.4, 2.4, -1.8, 1.8, -2.6, 2.6, "militar_gris")
    caja(g, m, -1.6, 1.6, 1.8, 3.0, -2.0, 0.8, "militar_gris")
    caja(g, m, -1.3, 1.3, 2.0, 2.8, -2.05, -1.95, "cristal_roto")
    for l in (-1, 1):
        mp = m.hijo((l * 2.6, -1.0, 0.0), rot(pitch=rnd.uniform(-40, 30), roll=l * 15))
        _pierna_mech(g, mp, rnd, "militar_gris")
        tubo(g, m, (l * 2.6, 0.6, -1.2), (l * 3.4, -0.6, -5.4), 0.3, "metal_viejo", lados=6)
    for i in range(4):
        caja(g, m, -2.45, 2.45, -1.0 + i * 0.6, -0.8 + i * 0.6, -2.65, 2.65, "oxido_claro")
    fx(g, 0, 3.0, 0, "chispas")
    nucleo(g, 0.0, 1.0, -3.0)
    solido(g, -3.0, 3.0, 0, 5.0, -3.0, 3.0)
    return fin(g, "hv_mech_a", (14.0, 12.0), 5.6)


def hv_mech_b():
    """Andador arrodillado, con una pierna doblada y el cañon del brazo hundido en el suelo (11 m)."""
    g = G(11162)
    rnd = random.Random(11162)
    m = M((0, 6.6, 0), rot(pitch=10))
    caja(g, m, -2.4, 2.4, -1.6, 2.0, -2.4, 2.4, "militar_arena")
    caja(g, m, -1.4, 1.4, 2.0, 3.4, -2.2, 0.6, "militar_arena")
    caja(g, m, -1.1, 1.1, 2.3, 3.1, -2.25, -2.15, "cristal_roto")
    for l in (-1, 1):
        cadera = m.p(l * 2.6, -1.2, 0)
        rod = (l * 2.8, 1.0 if l < 0 else 3.4, -3.0 if l < 0 else -1.2)
        pie = (l * 2.8, 0.3, 0.6 if l < 0 else -3.6)
        tubo(g, M(), cadera, rod, 0.6, "militar_arena", lados=8)
        g.esfera(*rod, 0.8, "metal_osc", lados=8, anillos=5)
        tubo(g, M(), rod, pie, 0.5, "militar_arena", lados=8)
        caja(g, M(pie), -0.9, 0.9, -0.3, 0.3, -1.2, 1.0, "metal_osc")
    tubo(g, M(), m.p(2.6, 1.0, -0.4), (3.6, 2.0, -4.6), 0.4, "militar_arena", lados=8)
    tubo(g, M(), (3.6, 2.0, -4.6), (3.8, -0.4, -6.4), 0.3, "metal_viejo", lados=8)
    tubo(g, M(), m.p(-2.6, 1.0, -0.4), (-3.8, 4.2, -3.6), 0.4, "militar_arena", lados=8)
    cil(g, m, 0, 3.4, -0.6, 0.12, 0.1, 0.25, "baliza_roja", lados=8)
    g.ancla("baliza", 0, 10.2, -0.6)
    nucleo(g, 0.0, 1.0, -3.4)
    solido(g, -3.0, 3.0, 0, 10.0, -2.8, 2.8)
    return fin(g, "hv_mech_b", (9.0, 13.0), 10.6)


def hv_mech_pierna():
    """Una pierna de andador arrancada, tirada en el suelo."""
    g = G(11163)
    rnd = random.Random(11163)
    _pierna_mech(g, M((0, 0.8, 3.4), rot(pitch=-80, yaw=20)), rnd, "militar_gris")
    hierros(g, M((0, 0.8, 3.4)), rnd, -0.4, 0.4, 0.0, 0.0, n=4, largo=0.8)
    solido(g, -1.0, 1.0, 0, 1.4, -3.6, 3.6)
    return fin(g, "hv_mech_pierna", (3.0, 8.4), 1.8)


PIEZAS = [
    ("hv_tanque_a", hv_tanque_a), ("hv_tanque_b", hv_tanque_b), ("hv_torreta_suelta", hv_torreta_suelta),
    ("hv_blindado", hv_blindado), ("hv_bunker_a", hv_bunker_a), ("hv_bunker_b", hv_bunker_b),
    ("hv_trinchera", hv_trinchera), ("hv_sacos", hv_sacos), ("hv_alambrada", hv_alambrada), ("hv_erizos", hv_erizos),
    ("hv_canon", hv_canon), ("hv_antiaerea", hv_antiaerea), ("hv_caseta_control", hv_caseta_control),
    ("hv_torre_vigia", hv_torre_vigia), ("hv_tienda_mando", hv_tienda_mando), ("hv_municion", hv_municion),
    ("hv_crateres", hv_crateres), ("hv_bandera", hv_bandera),
    ("hv_mech_a", hv_mech_a), ("hv_mech_b", hv_mech_b), ("hv_mech_pierna", hv_mech_pierna),
]
SUELO = ["hv_trinchera", "hv_crateres"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("militar", "hv_", PIEZAS, SUELO)
