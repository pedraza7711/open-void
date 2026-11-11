# KIT DE LOS HITOS: NAUFRAGIOS (hn_)
#
# Lo que se cayo del cielo y se quedo donde cayo: capsulas de escape (enteras, de pie, partidas), su
# paracaidas tendido, una lanzadera clavada de morro y su cola con los motores, un caza pequeño con el
# ala arrancada, satelites caidos con los paneles doblados, sondas de patas, contenedores de
# suministros con su arnes, y lo que siempre queda alrededor: el surco, el crater de impacto, chapas,
# el asiento eyectado, toberas y depositos. Recetas de montaje en server/hitos_recetas/naufragios.js.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_hitos_naufragios_kit.py [-- --hoja X.png] [--solo a,b]
#
# Base comun y convenciones: tools/blender_hitos_comun.py (ejes de Godot, frente a -Z, metros).

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})

PINTURAS = ("naval_blanco", "naval_azul", "naval_rojo", "naval_amarillo", "naval_naranja", "casco_nave")


# ============================================================ capsulas de escape

def _capsula(g, m, rnd, k, r=1.3, L=3.6, escotilla=True, quemada=0.0):
    """Capsula de escape: cuerpo conico con escudo termico atras (+Z) y morro romo delante (-Z)."""
    # escudo termico (ancho, oscuro) y cuerpo conico
    cil(g, m.hijo(R=rot(pitch=90)), 0, L * 0.5 - 0.35, 0, r * 1.08, r * 1.05, 0.35, "casco_quemado", lados=16)
    tubo(g, m, (0, 0, L * 0.5 - 0.35), (0, 0, -L * 0.25), r, k, lados=16, r1=r * 0.78)
    tubo(g, m, (0, 0, -L * 0.25), (0, 0, -L * 0.5), r * 0.78, k, lados=16, r1=r * 0.45)
    tubo(g, m, (0, 0, -L * 0.5), (0, 0, -L * 0.5 - 0.25), r * 0.45, "metal_osc", lados=12, r1=r * 0.3)
    # franjas de hollin y paneles
    for j in range(5):
        a = math.tau * j / 5 + rnd.uniform(-0.2, 0.2)
        x, y = math.cos(a) * r * 0.92, math.sin(a) * r * 0.92
        tubo(g, m, (x, y, L * 0.45), (x * 0.82, y * 0.82, -L * 0.1), 0.08 + quemada * 0.1, "hollin", lados=4)
    # ventanuco y escotilla (abierta, colgando de su bisagra)
    caja(g, m.hijo((0, r * 0.78, -L * 0.22), rot(pitch=-14)), -0.25, 0.25, -0.03, 0.08, -0.22, 0.22, "cristal_roto")
    if escotilla:
        caja(g, m.hijo((r * 0.98, 0, 0.1), rot(roll=0)), -0.04, 0.08, -0.55, 0.55, -0.6, 0.6, "hueco")
        mh = m.hijo((r * 1.05, -0.55, 0.1), rot(roll=-115))
        caja(g, mh, -0.05, 0.05, 0.0, 1.1, -0.6, 0.6, k)
        caja(g, mh, 0.05, 0.12, 0.4, 0.7, -0.1, 0.1, "metal_osc")
    # toberas de maniobra
    for j in range(4):
        a = math.tau * j / 4 + 0.4
        cil(g, m.hijo((math.cos(a) * r * 0.8, math.sin(a) * r * 0.8, L * 0.1), rot(pitch=90)), 0, 0, 0, 0.12, 0.08, 0.2,
            "metal_osc", lados=6)


def hn_capsula_a():
    """Tumbada de lado, escotilla abierta: alguien salio."""
    g = G(5101)
    rnd = random.Random(5101)
    m = M((0, 1.15, 0), rot(roll=8, yaw=0))
    _capsula(g, m, rnd, "naval_blanco")
    raiz(g, M(), -1.4, 1.4, -1.6, 1.6, hondo=0.9)
    escombro_monton(g, M(), rnd, 0.4, 2.6, 1.2, n=6, k=("tierra", "tierra_osc", "roca"))
    nucleo(g, 1.4, 1.2, 0.1)
    solido(g, -1.3, 1.3, 0, 2.4, -2.0, 2.0)
    return fin(g, "hn_capsula_a", (3.2, 4.6), 2.6)


def hn_capsula_b():
    """De pie, medio enterrada de culo y chamuscada: bajo con el paracaidas roto."""
    g = G(5102)
    rnd = random.Random(5102)
    m = M((0, 0.6, 0), rot(pitch=-80, roll=6))
    _capsula(g, m, rnd, "naval_naranja", escotilla=False, quemada=1.0)
    disco(g, M(), 0, 0, 2.6, -0.05, 0.12, "ceniza", lados=14, rnd=rnd, irregular=0.25)
    escombro_monton(g, M(), rnd, 0, 0, 2.4, n=8, k=("tierra_osc", "ceniza", "roca"))
    nucleo(g, 0.9, 1.6, -0.6)
    solido(g, -1.3, 1.3, 0, 3.4, -1.3, 1.3)
    return fin(g, "hn_capsula_b", (4.6, 4.6), 3.8)


def hn_capsula_c():
    """Partida en dos: el escudo por un lado y el morro por otro, con los asientos a la vista."""
    g = G(5103)
    rnd = random.Random(5103)
    n = 16
    perfil = [(math.cos(math.tau * i / n) * 1.3, math.sin(math.tau * i / n) * 1.3) for i in range(n)]
    m1 = M((0, 1.2, 1.2), rot(yaw=12, roll=20))
    casco_tramo(g, m1, perfil, 0.0, 1.4, 0.1, "naval_azul", rnd, roto0=0.6, k_dentro="metal_osc")
    cil(g, m1.hijo(R=rot(pitch=90)), 0, 1.4, 0, 1.4, 1.38, 0.3, "casco_quemado", lados=16)
    m2 = M((0.6, 0.95, -2.0), rot(yaw=-25, roll=-60))
    perfil2 = [(x * 0.8, y * 0.8) for x, y in perfil]
    casco_tramo(g, m2, perfil2, -1.2, 0.0, 0.1, "naval_azul", rnd, roto1=0.5, k_dentro="metal_osc")
    tubo(g, m2, (0, 0, -1.2), (0, 0, -1.6), 1.04, "naval_azul", lados=16, r1=0.6)
    # asientos sueltos entre los dos trozos
    for i, (x, z) in enumerate([(-0.9, -0.3), (1.2, 0.2)]):
        ms = M((x, 0.0, z), rot(yaw=rnd.uniform(0, 360), roll=rnd.uniform(-30, 30)))
        caja(g, ms, -0.3, 0.3, 0.0, 0.15, -0.3, 0.3, "goma")
        caja(g, ms, -0.3, 0.3, 0.15, 1.0, 0.22, 0.32, "goma")
    for i in range(4):
        mc = M((rnd.uniform(-2, 2), 0.05, rnd.uniform(-2.5, 2.5)), rot(yaw=rnd.uniform(0, 360)))
        poli(g, mc.hijo(R=rot(pitch=90)), dentado(rnd, 0.9, 0.7), 0.04, rnd.choice(("naval_azul", "casco_quemado")))
    nucleo(g, 0.0, 0.6, -0.4)
    solido(g, -1.5, 1.5, 0, 2.4, 0.0, 2.6)
    solido(g, -0.6, 1.8, 0, 1.9, -3.0, -0.8)
    return fin(g, "hn_capsula_c", (4.4, 6.2), 2.6)


def _paracaidas(nombre, semilla, k, r):
    g = G(semilla)
    rnd = random.Random(semilla)
    tela(g, M(), r * 2.2, r * 1.6, 0.9, k, rnd, n=7)
    # los cordones, en abanico hasta un punto (donde estaba la capsula)
    for j in range(9):
        x = -r + 2 * r * j / 8
        cable(g, M(), (x, 0.3, -r * 0.7), (0, 0.15, -r * 1.6), 0.15, "cuerda", r=0.015, n=4)
    solido(g, -r, r, 0, 0.4, -r * 0.8, r * 0.8)
    return fin(g, nombre, (r * 2.4, r * 3.4), 1.0)


def hn_paracaidas_a():
    return _paracaidas("hn_paracaidas_a", 5111, "paracaidas_naranja", 3.4)


def hn_paracaidas_b():
    return _paracaidas("hn_paracaidas_b", 5112, "paracaidas_blanco", 2.6)


# ============================================================ lanzadera

def _perfil_lanzadera(s=1.0):
    return [(x * s, y * s) for (x, y) in perfil_super(1.9, 1.5, n=18, pot=3.2)]


def hn_lanzadera_a():
    """La lanzadera clavada de morro: la cabina enterrada en un monton de tierra, la cola al aire."""
    g = G(5121)
    rnd = random.Random(5121)
    m = M((0, 2.2, 0), rot(pitch=24, yaw=0))
    k = "naval_blanco"
    casco_tramo(g, m, _perfil_lanzadera(), -4.0, 5.5, 0.16, k, rnd, roto1=0.8, faltan=(5, 6), k_dentro="metal_osc")
    for z in (-2.5, 0.0, 2.5, 4.8):
        costilla(g, m, _perfil_lanzadera(), z, 0.08, "metal_osc")
    # franja de matricula y ventanas
    caja(g, m, -1.95, -1.88, -0.2, 0.25, -3.5, 4.5, "naval_azul")
    caja(g, m, 1.88, 1.95, -0.2, 0.25, -3.5, 4.5, "naval_azul")
    for z in (-2.6, -1.4, -0.2, 1.0):
        caja(g, m, 1.9, 1.96, 0.45, 0.85, z - 0.35, z + 0.35, "cristal_roto")
    # el morro, dentro de la tierra
    tubo(g, m, (0, 0, -4.0), (0, -0.2, -6.2), 1.7, k, lados=14, r1=0.7)
    escombro_monton(g, M((0, 0, -4.6)), rnd, 0, 0, 3.4, n=14, k=("tierra", "tierra_osc", "roca"))
    disco(g, M(), 0, -4.4, 4.2, -0.1, 0.35, "tierra_osc", lados=14, rnd=rnd, irregular=0.2)
    # el ala de babor aun puesta
    pts = [(0, -1.0), (4.2, 1.6), (4.6, 3.4), (0, 4.2)]
    poli(g, m.hijo((1.7, -0.6, 0.0), rot(pitch=90, roll=-6)), pts, 0.18, k)
    nucleo(g, 0.0, 1.0, 3.0)
    raiz(g, M(), -2, 2, -6, 2, hondo=1.8)
    solido(g, -2.0, 2.0, 0, 4.2, -5.0, 5.4)
    return fin(g, "hn_lanzadera_a", (7.0, 13.0), 6.4)


def hn_lanzadera_b():
    """La cola suelta: dos motores, el estabilizador y la rampa de carga caida."""
    g = G(5122)
    rnd = random.Random(5122)
    m = M((0, 1.75, 0), rot(roll=-14))
    k = "naval_blanco"
    casco_tramo(g, m, _perfil_lanzadera(), -2.0, 2.8, 0.16, k, rnd, roto0=0.9, k_dentro="metal_osc")
    for x in (-1.1, 1.1):
        cil(g, m.hijo((x, -0.3, 2.8), rot(pitch=90)), 0, 0, 0, 0.75, 0.65, 1.3, "metal_viejo", lados=12)
        cil(g, m.hijo((x, -0.3, 4.1), rot(pitch=90)), 0, 0, 0, 0.62, 0.8, 0.6, "casco_quemado", lados=12)
    poli(g, m.hijo((0, 1.4, 1.0), rot(yaw=90)), [(-1.5, 0), (2.0, 0), (2.6, 2.6), (0.6, 2.6)], 0.16, "naval_rojo")
    # rampa caida
    caja(g, M((0, 0.2, -3.2), rot(pitch=-8)), -1.4, 1.4, -0.08, 0.08, -2.2, 0.0, "metal_osc")
    nucleo(g, 0.0, 1.0, 0.0)
    raiz(g, M(), -2, 2, -2, 3, hondo=1.2)
    solido(g, -2.0, 2.0, 0, 3.4, -2.2, 4.6)
    return fin(g, "hn_lanzadera_b", (5.6, 9.6), 4.6)


def hn_lanzadera_ala():
    g = G(5123)
    rnd = random.Random(5123)
    m = M((0, 0.4, 0), rot(roll=12, yaw=20))
    pts = [(0, -1.2), (4.4, 1.4), (4.8, 3.4), (0.4, 4.4), (-0.3, 2.0)]
    poli(g, m.hijo(R=rot(pitch=90)), pts, 0.2, "naval_blanco")
    hierros(g, m, rnd, -0.4, 0.0, 0.0, -1.0, n=4, largo=0.8)
    solido(g, -0.4, 4.8, 0, 1.4, -4.4, 1.2)
    return fin(g, "hn_lanzadera_ala", (5.8, 6.0), 1.8)


def hn_cabina():
    """La cabina de la lanzadera arrancada, con la cristalera rota y los dos asientos."""
    g = G(5124)
    rnd = random.Random(5124)
    m = M((0, 1.2, 0), rot(roll=-18, pitch=-6))
    casco_tramo(g, m, _perfil_lanzadera(0.8), -0.6, 1.4, 0.12, "naval_blanco", rnd, roto1=0.7, k_dentro="metal_osc")
    tubo(g, m, (0, 0, -0.6), (0, -0.1, -2.6), 1.45, "naval_blanco", lados=14, r1=0.5)
    caja(g, m.hijo((0, 0.9, -1.1), rot(pitch=-30)), -1.0, 1.0, -0.05, 0.05, -0.8, 0.5, "cristal_roto")
    for x in (-0.6, 0.6):
        caja(g, m, x - 0.3, x + 0.3, -0.8, -0.65, -0.2, 0.4, "goma")
        caja(g, m, x - 0.3, x + 0.3, -0.65, 0.3, 0.35, 0.45, "goma")
    caja(g, m, -1.0, 1.0, -0.3, 0.2, -1.4, -1.1, "pantalla")
    nucleo(g, 0.0, 0.8, 0.2)
    raiz(g, M(), -1.4, 1.4, -2, 1.2, hondo=1.0)
    solido(g, -1.6, 1.6, 0, 2.4, -2.6, 1.4)
    return fin(g, "hn_cabina", (4.0, 5.0), 2.6)


# ============================================================ caza

def _caza(g, m, rnd, k, alas=(True, True), cabina_rota=False):
    tubo(g, m, (0, 0, 2.6), (0, 0, -1.2), 0.7, k, lados=10, r1=0.75)
    tubo(g, m, (0, 0, -1.2), (0, -0.1, -3.4), 0.75, k, lados=10, r1=0.18)
    caja(g, m.hijo((0, 0.55, -0.9), rot(pitch=-8)), -0.4, 0.4, 0.0, 0.42, -1.0, 0.6,
         "cristal_roto" if cabina_rota else "cristal")
    cil(g, m.hijo((0, 0, 2.6), rot(pitch=90)), 0, 0, 0, 0.62, 0.5, 0.7, "casco_quemado", lados=10)
    for lado, puesta in zip((-1, 1), alas):
        if puesta:
            poli(g, m.hijo((lado * 0.6, -0.1, 0.0), rot(pitch=90, roll=lado * -4)),
                 [(0, -0.6), (lado * 3.2, 1.2), (lado * 3.3, 2.2), (0, 2.4)], 0.12, k)
    poli(g, m.hijo((0, 0.6, 1.8), rot(yaw=90)), [(-0.4, 0), (1.0, 0), (1.3, 1.4), (0.5, 1.4)], 0.1, "naval_rojo")


def hn_caza_a():
    """Clavado de morro con la cola al cielo: se ve desde lejos."""
    g = G(5131)
    rnd = random.Random(5131)
    m = M((0, 2.0, 0), rot(pitch=40, yaw=10, roll=8))
    _caza(g, m, rnd, "naval_azul", alas=(True, False))
    escombro_monton(g, M((0, 0, -1.5)), rnd, 0, 0, 2.4, n=12, k=("tierra", "tierra_osc", "roca"))
    disco(g, M(), 0, -1.4, 3.0, -0.1, 0.25, "tierra_osc", lados=12, rnd=rnd, irregular=0.25)
    nucleo(g, 0.0, 1.4, 0.3)
    raiz(g, M(), -1, 1, -3, 1, hondo=1.5)
    solido(g, -1.0, 1.0, 0, 4.0, -2.6, 2.4)
    return fin(g, "hn_caza_a", (6.6, 6.6), 4.4)


def hn_caza_b():
    """Aterrizaje de panza: entero pero arrugado, con el tren roto y la cabina abierta."""
    g = G(5132)
    rnd = random.Random(5132)
    m = M((0, 0.62, 0), rot(roll=-7, yaw=0))
    _caza(g, m, rnd, "militar_gris", cabina_rota=True)
    caja(g, m.hijo((0, 0.9, -0.2), rot(pitch=60)), -0.42, 0.42, -0.04, 0.04, -0.3, 1.2, "cristal_roto")
    for x in (-1.2, 1.4):
        tubo(g, m, (x, -0.2, 0.4), (x * 1.3, -0.6, 1.4), 0.07, "metal_osc", lados=5)
    nucleo(g, 0.0, 1.1, -0.6)
    raiz(g, M(), -1, 1, -3, 2.5, hondo=0.8)
    solido(g, -3.4, 3.4, 0, 1.4, -3.4, 3.2)
    return fin(g, "hn_caza_b", (7.0, 7.0), 2.0)


def hn_caza_ala():
    g = G(5133)
    rnd = random.Random(5133)
    m = M((0, 0.25, 0), rot(roll=6, yaw=-30))
    poli(g, m.hijo(R=rot(pitch=90)), [(0, -0.6), (3.2, 1.2), (3.3, 2.2), (0, 2.4), (-0.2, 0.8)], 0.12, "naval_azul")
    hierros(g, m, rnd, -0.2, 0.0, 0.0, -0.8, n=3, largo=0.6)
    solido(g, -0.2, 3.3, 0, 0.6, -2.4, 0.6)
    return fin(g, "hn_caza_ala", (3.8, 3.4), 0.8)


def hn_motor():
    """Un motor suelto, de tobera ancha, medio hundido."""
    g = G(5134)
    rnd = random.Random(5134)
    m = M((0, 0.7, 0), rot(pitch=90, roll=8, yaw=20))
    cil(g, m, 0, -1.4, 0, 0.75, 0.8, 2.0, "metal_viejo", lados=14)
    cil(g, m, 0, 0.6, 0, 0.8, 1.05, 0.9, "casco_quemado", lados=14)
    for j in range(6):
        a = math.tau * j / 6
        tubo(g, m, (math.cos(a) * 0.8, -1.2, math.sin(a) * 0.8), (math.cos(a) * 0.82, 0.4, math.sin(a) * 0.82), 0.06, "cobre", lados=4)
    nucleo(g, 0.0, 0.9, 0.0)
    raiz(g, M(), -1, 1, -1, 1, hondo=0.8)
    solido(g, -1.0, 1.0, 0, 1.5, -1.6, 1.6)
    return fin(g, "hn_motor", (2.4, 3.8), 1.8)


def hn_tobera():
    g = G(5135)
    m = M((0, 0.6, 0), rot(pitch=80, roll=-20))
    cil(g, m, 0, 0, 0, 0.35, 0.9, 1.2, "casco_quemado", lados=12)
    cil(g, m, 0, -0.4, 0, 0.32, 0.35, 0.4, "cobre", lados=10)
    solido(g, -0.9, 0.9, 0, 1.2, -0.9, 0.9)
    return fin(g, "hn_tobera", (2.0, 2.0), 1.4)


# ============================================================ satelites y sondas

def _panel_solar(g, m, w, l, k="panel_solar", doblez=0.0):
    caja(g, m, -0.05, 0.05, -0.05, 0.05, 0.0, 0.4, "metal_osc")
    pasos = 3
    for i in range(pasos):
        mi = m.hijo((0, 0, 0.4 + i * l / pasos), rot(pitch=doblez * i))
        caja(g, mi, -w / 2, w / 2, -0.03, 0.03, 0.0, l / pasos - 0.05, k)
        caja(g, mi, -w / 2 - 0.04, w / 2 + 0.04, -0.04, 0.04, -0.03, 0.03, "dorado_termico")


def hn_satelite_a():
    """Caja con aislante dorado, la parabolica torcida y un panel solar doblado contra el suelo."""
    g = G(5141)
    rnd = random.Random(5141)
    m = M((0, 0.9, 0), rot(roll=24, yaw=15))
    caja(g, m, -0.9, 0.9, -0.9, 0.9, -1.1, 1.1, "dorado_termico")
    caja(g, m, -0.95, 0.95, -0.95, 0.95, -0.3, 0.3, "naval_blanco")
    tubo(g, m, (0, 0.9, 0), (0.2, 1.6, -0.2), 0.05, "metal_osc", lados=5)
    cil(g, m.hijo((0.2, 1.6, -0.2), rot(pitch=-30)), 0, 0, 0, 0.9, 0.2, 0.3, "naval_blanco", lados=14)
    _panel_solar(g, m.hijo((1.0, 0, 0), rot(yaw=90)), 1.4, 4.2, doblez=18)
    _panel_solar(g, m.hijo((-1.0, 0, 0), rot(yaw=-90, roll=30)), 1.4, 2.0, doblez=-30)
    disco(g, M(), 0, 0, 2.2, -0.08, 0.12, "tierra_osc", lados=12, rnd=rnd, irregular=0.3)
    nucleo(g, 0.0, 1.2, 0.0)
    solido(g, -1.2, 1.2, 0, 2.0, -1.4, 1.4)
    return fin(g, "hn_satelite_a", (9.0, 3.6), 2.8)


def hn_satelite_b():
    """Satelite cilindrico, clavado de lado y medio enterrado, con su antena de varilla."""
    g = G(5142)
    rnd = random.Random(5142)
    m = M((0, 0.6, 0), rot(roll=90, pitch=-20, yaw=40))
    cil(g, m, 0, -1.4, 0, 1.0, 1.0, 2.8, "naval_blanco", lados=12)
    for y in (-1.0, 0.0, 1.0):
        cil(g, m, 0, y - 0.05, 0, 1.03, 1.03, 0.1, "dorado_termico", lados=12)
    tubo(g, m, (0, 1.4, 0), (0, 3.4, 0.3), 0.03, "metal_osc", lados=4)
    for j in range(6):
        a = math.tau * j / 6
        caja(g, m.hijo((math.cos(a) * 1.0, 0.3, math.sin(a) * 1.0), rot(yaw=-math.degrees(a))), -0.02, 0.02, -0.4, 0.4,
             -0.3, 0.3, "panel_solar")
    escombro_monton(g, M(), rnd, -0.8, 0.8, 1.6, n=8, k=("tierra", "tierra_osc"))
    nucleo(g, 0.0, 1.0, 0.0)
    raiz(g, M(), -1, 1, -1.5, 1.5, hondo=1.0)
    solido(g, -1.4, 1.4, 0, 1.6, -1.6, 1.6)
    return fin(g, "hn_satelite_b", (4.0, 4.4), 2.6)


def hn_panel():
    g = G(5143)
    m = M((0, 0.15, 0), rot(yaw=25, roll=6))
    _panel_solar(g, m, 1.4, 5.0, doblez=8)
    solido(g, -0.8, 0.8, 0, 0.6, 0, 5.4)
    return fin(g, "hn_panel", (2.0, 6.0), 1.0)


def hn_sonda_a():
    """Sonda de patas, posada pero inclinada: el mastil de instrumentos y el brazo de muestreo."""
    g = G(5151)
    rnd = random.Random(5151)
    m = M((0, 1.3, 0), rot(roll=9))
    cil(g, m, 0, -0.4, 0, 1.1, 1.0, 0.9, "dorado_termico", lados=6)
    cil(g, m, 0, 0.5, 0, 0.9, 0.6, 0.5, "naval_blanco", lados=6)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 0.8, -0.2, math.sin(a) * 0.8), (math.cos(a) * 1.9, -1.4, math.sin(a) * 1.9), 0.06, "metal_viejo", lados=5)
        cil(g, M((math.cos(a) * 1.9 - 0.2, 0, math.sin(a) * 1.9)), 0, -0.05, 0, 0.3, 0.25, 0.1, "metal_osc", lados=8)
    tubo(g, m, (0.2, 1.0, 0), (0.2, 2.6, 0), 0.05, "metal_osc", lados=5)
    cil(g, m.hijo((0.2, 2.6, 0), rot(pitch=50)), 0, 0, 0, 0.5, 0.12, 0.2, "naval_blanco", lados=10)
    tubo(g, m, (-0.9, 0.0, 0), (-2.0, -0.6, 0.4), 0.05, "metal_viejo", lados=5)
    tubo(g, m, (-2.0, -0.6, 0.4), (-2.3, -1.3, 0.6), 0.05, "metal_viejo", lados=5)
    g.ancla("baliza", 0.2, 3.9, 0.0)
    nucleo(g, 0.0, 1.2, 0.0)
    solido(g, -1.0, 1.0, 0, 2.0, -1.0, 1.0)
    return fin(g, "hn_sonda_a", (4.6, 4.6), 4.2)


def hn_sonda_b():
    """Sonda volcada con la broca al aire."""
    g = G(5152)
    rnd = random.Random(5152)
    m = M((0, 0.9, 0), rot(roll=75, yaw=-20))
    cil(g, m, 0, -0.4, 0, 1.0, 0.9, 0.8, "naval_naranja", lados=6)
    cil(g, m, 0, 0.4, 0, 0.8, 0.5, 0.4, "naval_blanco", lados=6)
    tubo(g, m, (0, -0.4, 0), (0, -2.6, 0), 0.12, "metal_viejo", lados=6, r1=0.05)
    for j in range(8):
        y = -0.6 - j * 0.24
        cil(g, m, 0, y, 0, 0.18 - j * 0.01, 0.18 - j * 0.01, 0.06, "cobre", lados=6)
    for j in range(3):
        a = math.tau * j / 3
        tubo(g, m, (math.cos(a) * 0.8, 0.0, math.sin(a) * 0.8), (math.cos(a) * 1.6, 0.9, math.sin(a) * 1.6), 0.05, "metal_viejo", lados=5)
    nucleo(g, 0.0, 0.8, 0.0)
    solido(g, -1.0, 1.0, 0, 1.8, -1.0, 1.0)
    return fin(g, "hn_sonda_b", (5.2, 3.2), 2.0)


# ============================================================ suministros

def _contenedor_sum(g, m, rnd, k, abierto=False):
    caja(g, m, -1.0, 1.0, 0.0, 1.4, -1.6, 1.6, k)
    for z in (-1.2, 0.0, 1.2):
        caja(g, m, -1.03, 1.03, -0.02, 1.43, z - 0.08, z + 0.08, "metal_osc")
    caja(g, m, -0.6, 0.6, 0.6, 1.0, -1.65, -1.6, "naval_blanco")
    if abierto:
        caja(g, m.hijo((1.0, 0.0, 0), rot(roll=-100)), -0.04, 0.04, 0.0, 1.4, -1.5, 1.5, k)


def hn_contenedor_a():
    """Contenedor de suministros con las franjas de socorro y la baliza del arnes aun encendida."""
    g = G(5161)
    rnd = random.Random(5161)
    m = M((0, 0.0, 0), rot(roll=4, yaw=10))
    _contenedor_sum(g, m, rnd, "naval_naranja")
    for x in (-1.0, 1.0):
        cable(g, m, (x, 1.4, -1.2), (0, 2.4, 0), -0.1, "cuerda", r=0.02, n=3)
        cable(g, m, (x, 1.4, 1.2), (0, 2.4, 0), -0.1, "cuerda", r=0.02, n=3)
    cil(g, m, 0, 2.3, 0, 0.12, 0.12, 0.2, "baliza_roja", lados=8)
    g.ancla("baliza", 0.0, 2.45, 0.0)
    nucleo(g, 0.0, 0.8, -1.7)
    solido(g, -1.0, 1.0, 0, 1.4, -1.6, 1.6)
    return fin(g, "hn_contenedor_a", (2.4, 3.6), 2.6)


def hn_contenedor_b():
    """Reventado al caer: la tapa abierta y la carga desparramada."""
    g = G(5162)
    rnd = random.Random(5162)
    m = M((0, 0.0, 0), rot(roll=-8, yaw=-20))
    _contenedor_sum(g, m, rnd, "militar_verde", abierto=True)
    for i in range(7):
        mc = M((rnd.uniform(1.4, 3.6), 0.0, rnd.uniform(-2.0, 2.0)), rot(yaw=rnd.uniform(0, 360), roll=rnd.uniform(-10, 10)))
        s = rnd.uniform(0.25, 0.45)
        caja(g, mc, -s, s, 0, s * 1.2, -s, s, rnd.choice(("madera", "naval_blanco", "militar_arena")))
    nucleo(g, 0.0, 0.8, -1.7)
    solido(g, -1.0, 1.0, 0, 1.4, -1.6, 1.6)
    return fin(g, "hn_contenedor_b", (6.4, 4.8), 1.6)


def hn_contenedor_c():
    """Contenedor cilindrico de lanzamiento, en el suelo con su paracaidas de frenado."""
    g = G(5163)
    rnd = random.Random(5163)
    m = M((0, 0.8, 0), rot(pitch=90, yaw=30))
    cil(g, m, 0, -1.6, 0, 0.8, 0.8, 3.2, "naval_blanco", lados=12)
    cil(g, m, 0, 1.6, 0, 0.8, 0.3, 0.6, "naval_rojo", lados=12)
    for y in (-1.0, 0.0, 1.0):
        cil(g, m, 0, y - 0.06, 0, 0.83, 0.83, 0.12, "naval_amarillo", lados=12)
    tela(g, M((0, 0, 3.8)), 3.4, 2.4, 0.5, "paracaidas_blanco", rnd, n=5)
    nucleo(g, 0.0, 1.2, 0.0)
    solido(g, -0.9, 0.9, 0, 1.6, -1.9, 1.9)
    return fin(g, "hn_contenedor_c", (3.6, 7.4), 1.7)


# ============================================================ lo de alrededor

def hn_crater():
    """Crater de impacto pequeño: corona de tierra levantada y el fondo quemado (se pisa)."""
    g = G(5171)
    rnd = random.Random(5171)
    for j in range(16):
        a = math.tau * j / 16
        r = 4.2 + rnd.uniform(-0.5, 0.5)
        roca(g, M(), math.cos(a) * r, 0.1, math.sin(a) * r, 1.2, 0.5, 0.8, rnd.choice(("tierra", "tierra_osc")), 5800 + j, n=10)
    disco(g, M(), 0, 0, 3.6, -0.15, 0.04, "ceniza", lados=16, rnd=rnd, irregular=0.15)
    for i in range(6):
        roca(g, M(), rnd.uniform(-2, 2), 0.05, rnd.uniform(-2, 2), 0.3, 0.2, 0.3, "casco_quemado", 5850 + i, n=8)
    return fin(g, "hn_crater", (10.0, 10.0), 0.8)


def hn_surco():
    """El surco que abre una nave al arrastrarse: dos labios de tierra y el fondo removido."""
    g = G(5172)
    rnd = random.Random(5172)
    L = 22.0
    for i in range(11):
        z = -L / 2 + L * i / 10
        a = 1.0 - abs(i / 10 - 0.5) * 0.8
        for lado in (-1, 1):
            roca(g, M(), lado * (1.8 + rnd.uniform(-0.2, 0.3)), 0.05, z, 1.2, 0.55 * a, 1.4, "tierra", 5900 + i * 2 + (lado > 0), n=9)
    caja(g, M(), -1.5, 1.5, -0.12, 0.03, -L / 2, L / 2, "tierra_osc")
    return fin(g, "hn_surco", (5.0, L), 0.7)


def hn_chapas():
    g = G(5173)
    rnd = random.Random(5173)
    for i in range(9):
        mc = M((rnd.uniform(-3, 3), 0.04, rnd.uniform(-3, 3)), rot(yaw=rnd.uniform(0, 360), roll=rnd.uniform(-6, 6)))
        poli(g, mc.hijo(R=rot(pitch=90)), dentado(rnd, rnd.uniform(0.6, 1.5), rnd.uniform(0.5, 1.1)), 0.04,
             rnd.choice(PINTURAS + ("casco_quemado", "metal_viejo")))
    return fin(g, "hn_chapas", (7.0, 7.0), 0.4)


def hn_asiento():
    """El asiento eyectable, todavia con su cohete y el paracaidas a medio salir."""
    g = G(5174)
    rnd = random.Random(5174)
    m = M((0, 0.35, 0), rot(roll=70, yaw=30))
    caja(g, m, -0.35, 0.35, 0.0, 0.18, -0.35, 0.35, "goma")
    caja(g, m, -0.35, 0.35, 0.18, 1.2, 0.3, 0.42, "goma")
    caja(g, m, -0.4, 0.4, -0.1, 1.3, 0.42, 0.6, "militar_gris")
    cil(g, m, 0, -0.4, 0.5, 0.1, 0.1, 0.3, "casco_quemado", lados=6)
    tela(g, M((1.4, 0, 0.2)), 1.8, 1.4, 0.4, "paracaidas_naranja", rnd, n=4)
    solido(g, -0.6, 0.6, 0, 0.7, -0.7, 0.7)
    return fin(g, "hn_asiento", (3.6, 2.0), 0.9)


def hn_deposito():
    """Deposito de combustible esferico, abollado."""
    g = G(5175)
    g.esfera(0, 0.95, 0, 1.0, "metal_viejo", lados=12, anillos=8, achat=0.95)
    g.esfera(0.3, 1.2, -0.6, 0.45, "casco_quemado", lados=8, anillos=5, achat=0.6)
    cil(g, M(), 0, -0.2, 0, 0.5, 0.6, 0.3, "metal_osc", lados=8)
    solido(g, -1.0, 1.0, 0, 1.9, -1.0, 1.0)
    return fin(g, "hn_deposito", (2.2, 2.2), 2.0)


def hn_escombros():
    g = G(5176)
    rnd = random.Random(5176)
    escombro_monton(g, M(), rnd, 0, 0, 2.2, n=10, k=("casco_quemado", "metal_viejo", "tierra_osc"))
    for i in range(4):
        mc = M((rnd.uniform(-1.5, 1.5), 0.3, rnd.uniform(-1.5, 1.5)), rot(yaw=rnd.uniform(0, 360), pitch=rnd.uniform(-40, 40)))
        poli(g, mc, dentado(rnd, 1.0, 0.8), 0.05, rnd.choice(PINTURAS))
    solido(g, -1.4, 1.4, 0, 0.7, -1.4, 1.4)
    return fin(g, "hn_escombros", (5.0, 5.0), 1.4)


def hn_fuego():
    """Restos aun humeando: un monton de chatarra con brasas (el cliente le pone humo, ancla fx)."""
    g = G(5177)
    rnd = random.Random(5177)
    escombro_monton(g, M(), rnd, 0, 0, 1.4, n=8, k=("casco_quemado", "hollin", "ceniza"))
    for j in range(5):
        tubo(g, M(), (rnd.uniform(-0.6, 0.6), 0.1, rnd.uniform(-0.6, 0.6)), (rnd.uniform(-0.6, 0.6), 0.3, rnd.uniform(-0.6, 0.6)),
             0.08, "brasa", lados=5)
    disco(g, M(), 0, 0, 2.0, -0.06, 0.06, "ceniza", lados=12, rnd=rnd, irregular=0.3)
    fx(g, 0, 0.6, 0, "humo")
    g.ancla("luz", 0.0, 0.5, 0.0, 1.0, 0.42, 0.12, 8.0)
    solido(g, -1.0, 1.0, 0, 0.6, -1.0, 1.0)
    return fin(g, "hn_fuego", (4.0, 4.0), 1.0)


PIEZAS = [
    ("hn_capsula_a", hn_capsula_a), ("hn_capsula_b", hn_capsula_b), ("hn_capsula_c", hn_capsula_c),
    ("hn_paracaidas_a", hn_paracaidas_a), ("hn_paracaidas_b", hn_paracaidas_b),
    ("hn_lanzadera_a", hn_lanzadera_a), ("hn_lanzadera_b", hn_lanzadera_b), ("hn_lanzadera_ala", hn_lanzadera_ala),
    ("hn_cabina", hn_cabina),
    ("hn_caza_a", hn_caza_a), ("hn_caza_b", hn_caza_b), ("hn_caza_ala", hn_caza_ala), ("hn_motor", hn_motor),
    ("hn_tobera", hn_tobera),
    ("hn_satelite_a", hn_satelite_a), ("hn_satelite_b", hn_satelite_b), ("hn_panel", hn_panel),
    ("hn_sonda_a", hn_sonda_a), ("hn_sonda_b", hn_sonda_b),
    ("hn_contenedor_a", hn_contenedor_a), ("hn_contenedor_b", hn_contenedor_b), ("hn_contenedor_c", hn_contenedor_c),
    ("hn_crater", hn_crater), ("hn_surco", hn_surco), ("hn_chapas", hn_chapas), ("hn_asiento", hn_asiento),
    ("hn_deposito", hn_deposito), ("hn_escombros", hn_escombros), ("hn_fuego", hn_fuego),
]
SUELO = ["hn_crater", "hn_surco", "hn_chapas", "hn_paracaidas_a", "hn_paracaidas_b"]

if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    principal("naufragios", "hn_", PIEZAS, SUELO)
