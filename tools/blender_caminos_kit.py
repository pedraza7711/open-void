# KIT DE LOS CAMINOS Y LAS CARAVANAS (cm_)  -  24/10/2026
#
# Lo que va por los caminos entre la ciudad y los pueblos (server/caminos.js, caravanas.js):
#   - los VEHICULOS de las caravanas: la cabeza tractora de repulsion y sus remolques (contenedores o
#     carga con lona), el tractor de orugas de la nieve con su trineo, el rover de seis ruedas y el
#     carro del colono con su toldo;
#   - el ATREZZO de la pista: poste del tendido (con anclas para el cable), mojon de km, poste de
#     señales (los brazos y los rotulos los pone el cliente), tramo de pasarela para los vados, tramo
#     de muelle y la baliza de nieve.
#
# Sale con la base comun de los hitos (materiales ht_, color de vertice en un solo material) a
# client/assets/caminos/ con su kit.json; el cliente la lee con PuebloDesierto.malla (prefijo cm_).
# Ejes de Godot; el FRENTE de los vehiculos es -Z.
#
#   "E:/BLENDER/blender.exe" -b --python tools/blender_caminos_kit.py [-- --hoja X.png] [--solo a,b]

import math
import random
from mathutils import Vector, Matrix

_H = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_hitos_comun.py", encoding="utf-8").read(), _H)
_H["RAIZ_ASSETS"] = r"E:\naves mmo\client\assets"
_H["RAIZ_SERVIDOR"] = r"E:\naves mmo\server\caminos_kit"
globals().update({k: v for k, v in _H.items() if not k.startswith("__") and k != "SOLO_CONSTRUIR"})


# ------------------------------------------------------------ ayudas

def _rueda(g, m, x, y, z, r, ancho, k="goma", llanta="metal_viejo"):
    """Rueda con el eje en X."""
    tubo(g, m, (x - ancho / 2, y, z), (x + ancho / 2, y, z), r, k, lados=12)
    tubo(g, m, (x - ancho / 2 - 0.02, y, z), (x + ancho / 2 + 0.02, y, z), r * 0.55, llanta, lados=8)


def _patin(g, m, x, y, z0, z1, r=0.32, k="metal_osc"):
    """Gondola de repulsion bajo el chasis (a lo largo de Z) con su brillo azul debajo."""
    tubo(g, m, (x, y, z0), (x, y, z1), r, k, lados=10)
    tubo(g, m, (x, y, z0 - 0.25), (x, y, z0), r * 0.6, k, lados=10, r1=r)
    tubo(g, m, (x, y, z1), (x, y, z1 + 0.25), r, k, lados=10, r1=r * 0.6)
    caja(g, m, x - r * 0.55, x + r * 0.55, y - r - 0.04, y - r + 0.02, z0 + 0.3, z1 - 0.3, "holo_azul")


def _faro(g, m, x, y, z, r=0.12, k="luz_blanca"):
    cil(g, m.hijo((x, y, z), rot(pitch=90)), 0, -0.06, 0, r, r, 0.12, k, lados=10)


def _caja_carga(g, m, x0, x1, y0, y1, z0, z1, k):
    """Contenedor con nervios verticales y marcos en las esquinas."""
    caja(g, m, x0, x1, y0, y1, z0, z1, k)
    n = max(2, int((z1 - z0) / 0.55))
    for i in range(1, n):
        z = z0 + (z1 - z0) * i / n
        for x in (x0 - 0.03, x1 + 0.03):
            caja(g, m, x - 0.025, x + 0.025, y0 + 0.08, y1 - 0.08, z - 0.05, z + 0.05, k)
    for x in (x0, x1):
        for z in (z0, z1):
            caja(g, m, x - 0.07, x + 0.07, y0, y1, z - 0.07, z + 0.07, "metal_osc")


# ------------------------------------------------------------ vehiculos

def cm_tractor():
    """Cabeza tractora de repulsion: cabina adelantada con parabrisas inclinado, motor detras con
    escapes, dos gondolas debajo, faros, barra de luces naranja y el enganche."""
    g = G(7101)
    m = M()
    y0 = 0.75
    # chasis
    caja(g, m, -1.15, 1.15, y0, y0 + 0.45, -3.0, 2.9, "metal_osc")
    for x in (-0.85, 0.85):
        _patin(g, m, x, y0 - 0.1, -2.6, 2.4)
    # cabina: base, cuerpo y parabrisas (prisma que entra por delante)
    caja(g, m, -1.25, 1.25, y0 + 0.45, y0 + 1.25, -3.1, -0.7, "naval_amarillo")
    g.hexa([m.p(-1.2, y0 + 1.25, -2.95), m.p(1.2, y0 + 1.25, -2.95), m.p(1.2, y0 + 1.25, -0.7), m.p(-1.2, y0 + 1.25, -0.7),
            m.p(-1.12, y0 + 2.3, -2.25), m.p(1.12, y0 + 2.3, -2.25), m.p(1.12, y0 + 2.3, -0.75), m.p(-1.12, y0 + 2.3, -0.75)], "naval_amarillo")
    g.hexa([m.p(-1.13, y0 + 1.33, -3.0), m.p(1.13, y0 + 1.33, -3.0), m.p(1.13, y0 + 1.33, -2.9), m.p(-1.13, y0 + 1.33, -2.9),
            m.p(-1.05, y0 + 2.22, -2.33), m.p(1.05, y0 + 2.22, -2.33), m.p(1.05, y0 + 2.22, -2.23), m.p(-1.05, y0 + 2.22, -2.23)], "cristal")
    for s in (-1, 1):
        caja(g, m, s * 1.25 - 0.03, s * 1.25 + 0.03, y0 + 1.4, y0 + 2.05, -2.2, -1.0, "cristal")
        # retrovisores
        tubo(g, m, (s * 1.25, y0 + 1.7, -2.4), (s * 1.6, y0 + 1.75, -2.5), 0.03, "metal_osc", lados=4)
        caja(g, m, s * 1.6 - 0.06, s * 1.6 + 0.06, y0 + 1.6, y0 + 1.95, -2.55, -2.45, "metal_osc")
    caja(g, m, -1.0, 1.0, y0 + 2.3, y0 + 2.4, -2.1, -0.85, "naval_amarillo")
    caja(g, m, -0.75, 0.75, y0 + 2.4, y0 + 2.55, -1.9, -1.75, "luz_naranja")
    # parachoques y faros
    caja(g, m, -1.3, 1.3, y0 + 0.2, y0 + 0.55, -3.3, -3.05, "metal_viejo")
    for x in (-0.85, -0.55, 0.55, 0.85):
        _faro(g, m, x, y0 + 0.85, -3.12)
    caja(g, m, -0.4, 0.4, y0 + 0.62, y0 + 1.1, -3.13, -3.08, "metal_osc")  # rejilla
    # motor y deposito
    caja(g, m, -1.05, 1.05, y0 + 0.45, y0 + 1.55, -0.6, 1.4, "metal_viejo")
    for z in (-0.4, 0.0, 0.4, 0.8, 1.2):
        caja(g, m, -1.08, 1.08, y0 + 1.2, y0 + 1.3, z - 0.04, z + 0.04, "metal_osc")
    for s in (-1, 1):
        cil(g, m, s * 0.75, y0 + 1.55, -0.45, 0.11, 0.09, 1.4, "metal", lados=8)
        cil(g, m, s * 0.75, y0 + 2.95, -0.45, 0.13, 0.13, 0.06, "metal_osc", lados=8)
        tubo(g, m, (s * 1.2, y0 + 0.75, 0.0), (s * 1.2, y0 + 0.75, 1.3), 0.32, "metal", lados=10)  # depositos
    # quinta rueda / enganche
    caja(g, m, -0.6, 0.6, y0 + 0.45, y0 + 0.6, 1.6, 2.8, "metal_osc")
    cil(g, m, 0, y0 + 0.6, 2.4, 0.35, 0.35, 0.12, "metal_viejo", lados=12)
    tubo(g, m, (0, y0 + 0.3, 2.9), (0, y0 + 0.3, 3.4), 0.08, "metal_osc", lados=6)
    for s in (-1, 1):
        caja(g, m, s * 1.0 - 0.1, s * 1.0 + 0.1, y0 + 0.3, y0 + 0.6, 2.85, 2.95, "baliza_roja")
    g.ancla("enganche", 0, y0 + 0.3, 3.45)
    g.ancla("luz", 0, y0 + 0.9, -3.4, 1.0, 0.95, 0.85, 22.0)
    solido(g, -1.3, 1.3, 0.3, y0 + 2.5, -3.3, 2.95)
    return fin(g, "cm_tractor", (2.6, 6.6), y0 + 2.6)


def _remolque(nombre, semilla, carga):
    g = G(semilla)
    m = M()
    y0 = 0.7
    rnd = random.Random(semilla)
    # lanza y plataforma
    tubo(g, m, (0, y0 + 0.3, -4.0), (0, y0 + 0.3, -3.3), 0.08, "metal_osc", lados=6)
    for s in (-1, 1):
        tubo(g, m, (0, y0 + 0.3, -3.4), (s * 0.9, y0 + 0.3, -2.9), 0.07, "metal_osc", lados=6)
    caja(g, m, -1.2, 1.2, y0, y0 + 0.32, -2.9, 3.2, "metal_osc")
    for z in (-2.9, 3.2):
        caja(g, m, -1.22, 1.22, y0 + 0.05, y0 + 0.3, z - 0.06, z + 0.06, "naval_naranja")
    for x in (-0.85, 0.85):
        _patin(g, m, x, y0 - 0.12, -2.4, 2.7, r=0.28)
    if carga == "contenedores":
        c1 = rnd.choice(("naval_azul", "naval_rojo", "militar_verde", "naval_blanco"))
        c2 = rnd.choice(("naval_naranja", "naval_azul", "militar_gris", "naval_rojo"))
        _caja_carga(g, m, -1.1, 1.1, y0 + 0.32, y0 + 2.5, -2.8, 0.05, c1)
        _caja_carga(g, m, -1.1, 1.1, y0 + 0.32, y0 + 2.2, 0.2, 3.05, c2)
    else:
        # carga bajo lona atada, bidones y cajas sueltas detras
        caja(g, m, -1.08, 1.08, y0 + 0.32, y0 + 1.7, -2.75, 1.4, "lona_crema")
        g.hexa([m.p(-1.08, y0 + 1.7, -2.75), m.p(1.08, y0 + 1.7, -2.75), m.p(1.08, y0 + 1.7, 1.4), m.p(-1.08, y0 + 1.7, 1.4),
                m.p(-0.7, y0 + 2.15, -2.6), m.p(0.7, y0 + 2.15, -2.6), m.p(0.7, y0 + 2.15, 1.25), m.p(-0.7, y0 + 2.15, 1.25)], "lona_crema")
        for z in (-2.2, -1.2, -0.2, 0.8):
            for s in (-1, 1):
                tubo(g, m, (s * 1.1, y0 + 0.35, z), (s * 1.1, y0 + 1.72, z), 0.025, "cuerda", lados=4)
                tubo(g, m, (s * 1.1, y0 + 1.72, z), (s * 0.7, y0 + 2.17, z), 0.025, "cuerda", lados=4)
            tubo(g, m, (-0.7, y0 + 2.17, z), (0.7, y0 + 2.17, z), 0.025, "cuerda", lados=4)
        for i in range(4):
            x = -0.75 + i * 0.5
            cil(g, m, x, y0 + 0.32, 2.15, 0.22, 0.22, 0.85, rnd.choice(("naval_azul", "naval_rojo", "metal_viejo")), lados=10)
        caja(g, m, -1.0, -0.1, y0 + 0.32, y0 + 0.9, 2.55, 3.1, "madera")
        caja(g, m, 0.1, 1.0, y0 + 0.32, y0 + 0.75, 2.6, 3.1, "madera_clara")
    # pilotos traseros
    for s in (-1, 1):
        caja(g, m, s * 1.05 - 0.12, s * 1.05 + 0.12, y0 + 0.1, y0 + 0.25, 3.25, 3.28, "baliza_roja")
    g.ancla("enganche", 0, y0 + 0.3, 3.45)
    g.ancla("lanza", 0, y0 + 0.3, -4.0)
    solido(g, -1.2, 1.2, 0.3, y0 + 2.4, -3.0, 3.2)
    return fin(g, nombre, (2.5, 7.5), y0 + 2.5)


def cm_remolque_a():
    """Remolque de repulsion con dos contenedores de colores."""
    return _remolque("cm_remolque_a", 7102, "contenedores")


def cm_remolque_b():
    """Remolque de repulsion con la carga bajo una lona atada, bidones y cajas."""
    return _remolque("cm_remolque_b", 7103, "lona")


def cm_oruga():
    """Tractor de orugas de la nieve: dos orugas anchas, cabina naranja de cristal grande,
    faros en el techo, pala delantera y enganche."""
    g = G(7104)
    m = M()
    for s in (-1, 1):
        x = s * 1.05
        caja(g, m, x - 0.35, x + 0.35, 0.05, 0.85, -2.2, 2.0, "goma")
        for z in [-2.0 + i * 0.4 for i in range(11)]:
            caja(g, m, x - 0.37, x + 0.37, 0.0, 0.08, z - 0.06, z + 0.06, "metal_osc")
        for z in (-1.7, -0.6, 0.5, 1.6):
            tubo(g, m, (x - 0.38, 0.45, z), (x + 0.38, 0.45, z), 0.3, "metal_viejo", lados=10)
        tubo(g, m, (x - 0.36, 0.45, -2.2), (x + 0.36, 0.45, -2.2), 0.4, "goma", lados=12)
        tubo(g, m, (x - 0.36, 0.45, 2.0), (x + 0.36, 0.45, 2.0), 0.4, "goma", lados=12)
    caja(g, m, -0.75, 0.75, 0.4, 1.1, -2.3, 2.1, "metal_osc")
    caja(g, m, -1.1, 1.1, 1.1, 1.5, -2.4, 2.2, "naval_naranja")
    # cabina
    caja(g, m, -0.95, 0.95, 1.5, 1.75, -2.0, 0.4, "naval_naranja")
    caja(g, m, -0.92, 0.92, 1.75, 2.6, -1.95, 0.35, "cristal")
    for x in (-0.93, 0.93):
        for z in (-1.95, -0.8, 0.35):
            caja(g, m, x - 0.05, x + 0.05, 1.75, 2.6, z - 0.05, z + 0.05, "naval_naranja")
    caja(g, m, -1.0, 1.0, 2.6, 2.75, -2.05, 0.45, "naval_blanco")
    for x in (-0.7, -0.25, 0.25, 0.7):
        _faro(g, m, x, 2.85, -2.0, r=0.1)
        caja(g, m, x - 0.06, x + 0.06, 2.75, 2.85, -1.95, -1.85, "metal_osc")
    cil(g, m, 0.6, 2.75, -0.2, 0.09, 0.09, 0.14, "luz_naranja", lados=8)
    # pala
    caja(g, m, -1.5, 1.5, 0.15, 1.05, -3.05, -2.85, "naval_amarillo")
    for s in (-1, 1):
        tubo(g, m, (s * 0.8, 0.7, -2.9), (s * 0.7, 1.0, -2.3), 0.07, "metal_osc", lados=6)
    # motor detras y escape
    caja(g, m, -0.9, 0.9, 1.5, 2.1, 0.5, 2.1, "naval_naranja")
    cil(g, m, -0.6, 2.1, 1.7, 0.08, 0.08, 0.9, "metal", lados=8)
    tubo(g, m, (0, 0.6, 2.1), (0, 0.6, 2.6), 0.08, "metal_osc", lados=6)
    g.ancla("enganche", 0, 0.6, 2.65)
    g.ancla("luz", 0, 2.9, -2.2, 1.0, 0.95, 0.85, 26.0)
    solido(g, -1.5, 1.5, 0.0, 2.8, -3.05, 2.2)
    return fin(g, "cm_oruga", (3.0, 5.7), 2.9)


def cm_trineo():
    """Trineo de carga de la nieve: dos esquis curvados por delante, plataforma, cajas y bidones
    atados y una lona; la lanza por delante."""
    g = G(7105)
    m = M()
    rnd = random.Random(7105)
    for s in (-1, 1):
        x = s * 0.95
        caja(g, m, x - 0.12, x + 0.12, 0.0, 0.08, -2.4, 2.4, "metal_viejo")
        tubo(g, m, (x, 0.04, -2.4), (x, 0.45, -2.85), 0.06, "metal_viejo", lados=6)
        for z in (-1.8, -0.6, 0.6, 1.8):
            tubo(g, m, (x, 0.08, z), (x, 0.5, z), 0.05, "metal_osc", lados=5)
    caja(g, m, -1.1, 1.1, 0.5, 0.62, -2.4, 2.4, "madera")
    for z in [-2.3 + i * 0.3 for i in range(16)]:
        caja(g, m, -1.12, 1.12, 0.62, 0.65, z, z + 0.24, "madera_clara")
    _caja_carga(g, m, -1.0, 0.1, 0.65, 1.75, -2.2, -0.4, rnd.choice(("naval_azul", "militar_gris")))
    caja(g, m, 0.2, 1.0, 0.65, 1.35, -2.2, -1.2, "madera")
    caja(g, m, 0.2, 1.0, 0.65, 1.1, -1.1, -0.4, "madera_osc")
    caja(g, m, -1.0, 1.0, 0.65, 1.45, -0.2, 1.6, "lona_azul")
    g.hexa([m.p(-1.0, 1.45, -0.2), m.p(1.0, 1.45, -0.2), m.p(1.0, 1.45, 1.6), m.p(-1.0, 1.45, 1.6),
            m.p(-0.6, 1.8, -0.1), m.p(0.6, 1.8, -0.1), m.p(0.6, 1.8, 1.5), m.p(-0.6, 1.8, 1.5)], "lona_azul")
    for i in range(3):
        cil(g, m, -0.6 + i * 0.6, 0.65, 2.05, 0.22, 0.22, 0.8, "naval_rojo", lados=10)
    tubo(g, m, (0, 0.5, -2.4), (0, 0.55, -3.4), 0.06, "metal_osc", lados=6)
    for s in (-1, 1):
        tubo(g, m, (0, 0.55, -3.0), (s * 0.9, 0.5, -2.4), 0.05, "metal_osc", lados=6)
    g.ancla("lanza", 0, 0.55, -3.4)
    g.ancla("enganche", 0, 0.5, 2.5)
    solido(g, -1.1, 1.1, 0.0, 1.8, -2.5, 2.5)
    return fin(g, "cm_trineo", (2.3, 6.3), 1.85)


def cm_rover():
    """Rover de seis ruedas de los colonos: chasis alto, cabina con faros, caja de carga con
    jaulas y bidones, antena y panel solar plegado."""
    g = G(7106)
    m = M()
    rnd = random.Random(7106)
    for z in (-1.9, 0.0, 1.9):
        for s in (-1, 1):
            _rueda(g, m, s * 1.25, 0.62, z, 0.62, 0.45)
            tubo(g, m, (s * 0.7, 0.75, z), (s * 1.0, 0.65, z), 0.08, "metal_osc", lados=6)
    caja(g, m, -0.95, 0.95, 0.75, 1.15, -2.7, 2.6, "metal_osc")
    for s in (-1, 1):
        caja(g, m, s * 1.25 - 0.3, s * 1.25 + 0.3, 1.28, 1.36, -2.5, 2.5, "militar_arena")  # guardabarros
    # cabina
    caja(g, m, -1.0, 1.0, 1.15, 1.55, -2.85, -0.7, "militar_arena")
    g.hexa([m.p(-1.0, 1.55, -2.6), m.p(1.0, 1.55, -2.6), m.p(1.0, 1.55, -0.7), m.p(-1.0, 1.55, -0.7),
            m.p(-0.92, 2.45, -2.0), m.p(0.92, 2.45, -2.0), m.p(0.92, 2.45, -0.75), m.p(-0.92, 2.45, -0.75)], "militar_arena")
    g.hexa([m.p(-0.9, 1.62, -2.67), m.p(0.9, 1.62, -2.67), m.p(0.9, 1.62, -2.58), m.p(-0.9, 1.62, -2.58),
            m.p(-0.84, 2.38, -2.08), m.p(0.84, 2.38, -2.08), m.p(0.84, 2.38, -1.99), m.p(-0.84, 2.38, -1.99)], "cristal")
    for s in (-1, 1):
        caja(g, m, s * 1.0 - 0.03, s * 1.0 + 0.03, 1.65, 2.2, -1.85, -0.95, "cristal")
    tubo(g, m, (-1.0, 2.5, -2.05), (1.0, 2.5, -2.05), 0.05, "metal_osc", lados=6)
    for x in (-0.6, -0.2, 0.2, 0.6):
        _faro(g, m, x, 2.6, -2.1, r=0.09)
    for x in (-0.7, 0.7):
        _faro(g, m, x, 1.35, -2.88)
    caja(g, m, -1.05, 1.05, 0.8, 1.1, -3.05, -2.85, "metal_viejo")
    # caja de carga
    caja(g, m, -1.0, 1.0, 1.15, 1.25, -0.6, 2.6, "metal_viejo")
    for s in (-1, 1):
        for z in (-0.5, 0.5, 1.5, 2.5):
            tubo(g, m, (s * 0.98, 1.25, z), (s * 0.98, 1.95, z), 0.03, "metal_osc", lados=4)
        tubo(g, m, (s * 0.98, 1.95, -0.5), (s * 0.98, 1.95, 2.5), 0.03, "metal_osc", lados=4)
    _caja_carga(g, m, -0.85, 0.2, 1.25, 2.05, -0.45, 1.0, rnd.choice(("naval_azul", "naval_naranja")))
    for i in range(3):
        cil(g, m, 0.55, 1.25, -0.2 + i * 0.5, 0.2, 0.2, 0.75, "naval_rojo", lados=10)
    caja(g, m, -0.85, 0.85, 1.25, 1.75, 1.2, 2.45, "lona_verde_osc")
    tubo(g, m, (0.7, 2.45, -1.0), (0.7, 4.3, -1.0), 0.025, "metal_osc", lados=4)
    cil(g, m, 0.7, 4.3, -1.0, 0.05, 0.05, 0.08, "baliza_roja", lados=6)
    caja(g, m, -0.85, 0.1, 2.46, 2.52, -1.9, -0.8, "panel_solar")
    g.ancla("luz", 0, 1.4, -3.2, 1.0, 0.95, 0.85, 20.0)
    solido(g, -1.6, 1.6, 0.0, 2.6, -3.05, 2.7)
    return fin(g, "cm_rover", (3.2, 6.0), 4.4)


def cm_colono():
    """Carro de colono de repulsion: plataforma de tablas sobre dos gondolas, toldo de lona en arcos,
    banco del conductor delante con su consola, enseres colgando y un deposito de agua."""
    g = G(7107)
    m = M()
    rnd = random.Random(7107)
    y0 = 0.7
    for x in (-0.8, 0.8):
        _patin(g, m, x, y0 - 0.12, -2.3, 2.3, r=0.27)
    caja(g, m, -1.15, 1.15, y0, y0 + 0.2, -2.8, 2.6, "madera_osc")
    for z in [-2.75 + i * 0.27 for i in range(20)]:
        caja(g, m, -1.17, 1.17, y0 + 0.2, y0 + 0.24, z, z + 0.22, "madera")
    for s in (-1, 1):
        caja(g, m, s * 1.12 - 0.05, s * 1.12 + 0.05, y0 + 0.24, y0 + 0.75, -1.5, 2.6, "madera")
    # arcos y toldo (tiras de lona entre arcos)
    arcos = [-1.4, -0.4, 0.6, 1.6, 2.5]
    n = 9
    lona = rnd.choice(("lona_crema", "piel_clara", "lona_crema"))
    for z in arcos:
        prev = None
        for i in range(n + 1):
            a = math.pi * i / n
            p = (math.cos(a) * 1.12, y0 + 0.75 + math.sin(a) * 1.25, z)
            if prev:
                tubo(g, m, prev, p, 0.035, "madera_osc", lados=4)
            prev = p
    for j in range(n):
        a0, a1 = math.pi * j / n, math.pi * (j + 1) / n
        q0 = (math.cos(a0) * 1.15, y0 + 0.75 + math.sin(a0) * 1.28)
        q1 = (math.cos(a1) * 1.15, y0 + 0.75 + math.sin(a1) * 1.28)
        z0, z1 = arcos[0] - 0.1, arcos[-1] + 0.1
        g.hexa([m.p(q0[0], q0[1], z0), m.p(q1[0], q1[1], z0), m.p(q1[0] * 0.97, q1[1] - 0.04, z0),
                m.p(q0[0] * 0.97, q0[1] - 0.04, z0),
                m.p(q0[0], q0[1], z1), m.p(q1[0], q1[1], z1), m.p(q1[0] * 0.97, q1[1] - 0.04, z1),
                m.p(q0[0] * 0.97, q0[1] - 0.04, z1)], lona)
    # banco del conductor y consola
    caja(g, m, -0.9, 0.9, y0 + 0.24, y0 + 0.65, -2.6, -1.8, "madera_clara")
    caja(g, m, -0.9, 0.9, y0 + 0.65, y0 + 1.15, -1.85, -1.7, "madera_clara")
    caja(g, m, -0.5, 0.5, y0 + 0.24, y0 + 0.95, -2.95, -2.75, "metal_viejo")
    caja(g, m, -0.35, 0.35, y0 + 0.9, y0 + 0.98, -2.9, -2.7, "pantalla")
    for x in (-0.95, 0.95):
        _faro(g, m, x, y0 + 0.4, -2.85, r=0.1, k="luz_calida")
    # enseres: bidones, cubo colgado, deposito
    cil(g, m.hijo((0, y0 + 0.55, 2.0), rot(pitch=90)), 0.0, -1.0, 0.0, 0.42, 0.42, 1.0, "metal", lados=12)
    for z in (-0.6, 0.4, 1.2):
        cil(g, m, rnd.choice((-1, 1)) * 1.3, y0 - 0.1, z, 0.16, 0.14, 0.42, rnd.choice(("metal_viejo", "naval_rojo", "madera")), lados=8)
    g.ancla("luz", 0, y0 + 0.5, -3.1, 1.0, 0.8, 0.5, 12.0)
    solido(g, -1.2, 1.2, 0.3, y0 + 2.0, -2.9, 2.7)
    return fin(g, "cm_colono", (2.5, 5.6), y0 + 2.05)


# ------------------------------------------------------------ atrezzo de la pista

def cm_poste():
    """Poste del tendido: madera de 8 m con cruceta, tres aisladores y un tirante; anclas donde
    se cuelga el cable (cable_i, cable_c, cable_d)."""
    g = G(7201)
    m = M()
    cil(g, m, 0, -0.8, 0, 0.16, 0.12, 8.8, "madera_osc", lados=8)
    caja(g, m, -1.15, 1.15, 7.2, 7.38, -0.09, 0.09, "madera")
    for x in (-1.0, 0.0, 1.0):
        y = 7.38 if x else 8.0
        cil(g, m, x, y, 0, 0.06, 0.05, 0.22, "naval_blanco", lados=8)
        g.ancla({-1.0: "cable_i", 0.0: "cable_c", 1.0: "cable_d"}[x], x, y + 0.22, 0)
    tubo(g, m, (-0.7, 6.6, 0), (0, 7.25, 0), 0.04, "madera", lados=4)
    tubo(g, m, (0.7, 6.6, 0), (0, 7.25, 0), 0.04, "madera", lados=4)
    caja(g, m, -0.12, 0.12, 2.8, 3.1, -0.17, -0.1, "naval_amarillo")  # placa
    solido(g, -0.15, 0.15, 0, 8, -0.15, 0.15)
    return fin(g, "cm_poste", (2.4, 0.4), 8.2)


def cm_mojon():
    """Mojon kilometrico de piedra con la cabeza pintada y la franja blanca."""
    g = G(7202)
    m = M()
    caja(g, m, -0.22, 0.22, -0.3, 0.55, -0.12, 0.12, "piedra_tallada")
    g.hexa([m.p(-0.22, 0.55, -0.12), m.p(0.22, 0.55, -0.12), m.p(0.22, 0.55, 0.12), m.p(-0.22, 0.55, 0.12),
            m.p(-0.13, 0.82, -0.1), m.p(0.13, 0.82, -0.1), m.p(0.13, 0.82, 0.1), m.p(-0.13, 0.82, 0.1)], "naval_rojo")
    caja(g, m, -0.225, 0.225, 0.3, 0.42, -0.125, 0.125, "naval_blanco")
    solido(g, -0.22, 0.22, 0, 0.8, -0.12, 0.12)
    return fin(g, "cm_mojon", (0.5, 0.3), 0.85)


def cm_senal():
    """Poste de las señales de un cruce: mastil de metal con caperuza y farol; los brazos con los
    rotulos los cuelga el cliente (anclas brazo_0..3)."""
    g = G(7203)
    m = M()
    caja(g, m, -0.35, 0.35, -0.4, 0.15, -0.35, 0.35, "hormigon_viejo")
    cil(g, m, 0, 0.15, 0, 0.07, 0.06, 3.5, "metal_viejo", lados=8)
    cil(g, m, 0, 3.65, 0, 0.12, 0.02, 0.25, "metal_osc", lados=8)
    tubo(g, m, (0, 3.45, 0), (0.45, 3.45, 0), 0.025, "metal_osc", lados=4)
    cil(g, m, 0.45, 3.2, 0, 0.08, 0.08, 0.22, "luz_calida", lados=8)
    for i in range(4):
        g.ancla("brazo_%d" % i, 0, 3.05 - i * 0.42, 0)
    g.ancla("luz", 0.45, 3.25, 0, 1.0, 0.8, 0.5, 8.0)
    solido(g, -0.1, 0.1, 0, 3.6, -0.1, 0.1)
    return fin(g, "cm_senal", (0.8, 0.8), 3.9)


def cm_brazo():
    """Un brazo de señal en flecha (1,6 m, apunta a +X), tablon pintado con el borde oscuro."""
    g = G(7204)
    m = M()
    poli(g, m, [(0.05, -0.17), (1.35, -0.17), (1.6, 0.0), (1.35, 0.17), (0.05, 0.17)], 0.05, "naval_blanco")
    poli(g, m.hijo((0, 0, 0)), [(0.0, -0.2), (1.38, -0.2), (1.66, 0.0), (1.38, 0.2), (0.0, 0.2)], 0.03, "madera_osc")
    return fin(g, "cm_brazo", (1.7, 0.4), 0.4)


def cm_pasarela():
    """Tramo de pasarela de tablones de 4 m (a lo largo de Z), 2,6 m de ancho, sobre pilotes que
    bajan 2 m, con barandilla de cuerda."""
    g = G(7205)
    m = M()
    rnd = random.Random(7205)
    for z in (-1.9, 1.9):
        caja(g, m, -1.35, 1.35, 0.25, 0.4, z - 0.1, z + 0.1, "madera_osc")
        for x in (-1.2, 1.2):
            cil(g, m, x, -2.0, z, 0.11, 0.1, 3.2, "madera_osc", lados=7)
    for x in (-0.7, 0.7):
        caja(g, m, x - 0.08, x + 0.08, 0.3, 0.45, -2.0, 2.0, "madera")
    z = -2.0
    while z < 2.0:
        w = rnd.uniform(0.18, 0.26)
        caja(g, m, -1.3 + rnd.uniform(-0.05, 0.05), 1.3 + rnd.uniform(-0.05, 0.05), 0.45, 0.52, z, z + w - 0.02,
             rnd.choice(("madera", "madera_clara", "madera")))
        z += w
    for x in (-1.2, 1.2):
        tubo(g, m, (x, 1.2, -1.9), (x, 1.12, 0.0), 0.02, "cuerda", lados=4)
        tubo(g, m, (x, 1.12, 0.0), (x, 1.2, 1.9), 0.02, "cuerda", lados=4)
        for zz in (-1.9, 1.9):
            tubo(g, m, (x, 0.5, zz), (x, 1.25, zz), 0.05, "madera_osc", lados=5)
    solido(g, -1.35, 1.35, 0.2, 0.52, -2.0, 2.0)
    return fin(g, "cm_pasarela", (2.7, 4.0), 1.3)


def cm_muelle():
    """Tramo de muelle de 6 m (a lo largo de Z) y 3,6 de ancho: losa de tablones sobre pilotes que
    bajan 5 m, defensas de goma y un noray."""
    g = G(7206)
    m = M()
    rnd = random.Random(7206)
    for z in (-2.6, 0.0, 2.6):
        for x in (-1.6, 1.6):
            cil(g, m, x, -5.0, z, 0.2, 0.18, 5.8, "madera_osc", lados=8)
        caja(g, m, -1.85, 1.85, 0.35, 0.6, z - 0.15, z + 0.15, "madera_osc")
    z = -3.0
    while z < 3.0:
        w = rnd.uniform(0.22, 0.3)
        caja(g, m, -1.85, 1.85, 0.6, 0.7, z, z + w - 0.025, rnd.choice(("madera", "madera_clara")))
        z += w
    for z in (-2.0, 2.0):
        tubo(g, m, (1.9, 0.3, z - 0.3), (1.9, 0.3, z + 0.3), 0.14, "goma", lados=8)
        tubo(g, m, (-1.9, 0.3, z - 0.3), (-1.9, 0.3, z + 0.3), 0.14, "goma", lados=8)
    cil(g, m, 1.4, 0.7, 1.2, 0.14, 0.12, 0.35, "metal_osc", lados=10)
    cil(g, m, 1.4, 1.05, 1.2, 0.2, 0.2, 0.06, "metal_osc", lados=10)
    solido(g, -1.85, 1.85, 0.3, 0.7, -3.0, 3.0)
    return fin(g, "cm_muelle", (3.8, 6.0), 1.1)


def cm_baliza():
    """Baliza de nieve: estaca de 2 m con franjas rojas y blancas y un reflector naranja."""
    g = G(7207)
    m = M()
    for i in range(5):
        cil(g, m, 0, -0.4 + i * 0.48, 0, 0.045, 0.045, 0.48, "naval_rojo" if i % 2 else "naval_blanco", lados=6)
    caja(g, m, -0.06, 0.06, 1.6, 1.78, -0.055, -0.04, "luz_naranja")
    solido(g, -0.05, 0.05, 0, 2.0, -0.05, 0.05)
    return fin(g, "cm_baliza", (0.12, 0.12), 2.0)


PIEZAS = [
    ("cm_tractor", cm_tractor), ("cm_remolque_a", cm_remolque_a), ("cm_remolque_b", cm_remolque_b),
    ("cm_oruga", cm_oruga), ("cm_trineo", cm_trineo), ("cm_rover", cm_rover), ("cm_colono", cm_colono),
    ("cm_poste", cm_poste), ("cm_mojon", cm_mojon), ("cm_senal", cm_senal), ("cm_brazo", cm_brazo),
    ("cm_pasarela", cm_pasarela), ("cm_muelle", cm_muelle), ("cm_baliza", cm_baliza),
]

if __name__ == "__main__" or True:
    principal("caminos", "cm_", PIEZAS, ())
