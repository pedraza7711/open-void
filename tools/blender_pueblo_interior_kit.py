# KIT DE INTERIORES DE LOS PUEBLOS DEL DESIERTO: las piezas (prefijo pbi_) con que server/interiores.js
# amuebla, de una semilla, la cantina y la tienda de cada pueblo (las salas huecas de pb_cantina*,
# pb_tienda* de blender_pueblo_kit.py). Se exportan a client/assets/pueblo/pbi_<pieza>.glb y se mezclan
# en kit.json (y server/pueblo_kit.json): cajas solidas, huella, altura y anclas, como el resto del kit.
#
#   Con Blender abierto y el MCP:  exec(open(r"E:\naves mmo\tools\blender_pueblo_interior_kit.py", encoding="utf-8").read())
#   (SOLO_CONSTRUIR = True antes: solo construye, no exporta; genera_interior() exporta todo).
#
# COORDENADAS: ejes de Godot y metros, como el kit de fuera. Tres clases de pieza (lo que dice ENGANCHE):
#   suelo   origen en el centro de su huella, a ras del suelo de la sala (el generador la pone en y = SUELO)
#   pared   origen en la cara de la pared, a ras de suelo; la pieza sale hacia -Z (hacia la sala)
#   techo   origen en el techo (y = 0 es el techo) y cuelga hacia -Y
# Las que llevan "e" en el plano se estiran (enlucidos, vigas, pilares, arcos, cielo): estan hechas a
# escala 1 (1 m) para eso.
#
# TEÑIDO: las piezas de TEÑIBLES estan hechas en blanco y gris neutros ("tela", "tela_osc", "cal") y el
# cliente les pone el color de la paleta del pueblo con el color por instancia de la MultiMesh (que
# multiplica el color de vertice). Las demas van con su color.
#
# ANCLAS: luz [x, y, z, r, g, b, alcance] (faroles), tele [x, y, z, ancho, alto] (la pantalla, mira a -Z).

import bpy
import math
import os
import json

_g = globals()
_g.setdefault("SOLO_CONSTRUIR", False)
_solo = _g["SOLO_CONSTRUIR"]
_g["SOLO_CONSTRUIR"] = True
exec(open(r"E:\naves mmo\tools\blender_pueblo_kit.py", encoding="utf-8").read(), _g)
_g["SOLO_CONSTRUIR"] = _solo

# Neutros para teñir (blanco y gris: el tinte da el color)
MT["tela"] = material("pb_tela", (0.92, 0.9, 0.86), 0.95)
MT["tela_osc"] = material("pb_tela_osc", (0.5, 0.48, 0.45), 0.95)
MT["cal"] = material("pb_cal", (0.95, 0.93, 0.88), 0.95)
UNIDOS["tela"] = (0.8, 0.15)
UNIDOS["tela_osc"] = (0.8, 0.15)
UNIDOS["cal"] = (0.8, 0.3)

SUELO = 0.075
ENGANCHE = {}
TEÑIBLES = []


def pieza(nombre, enganche, tenible=False):
    def deco(fn):
        def hace():
            ENGANCHE[nombre] = enganche
            if tenible:
                TEÑIBLES.append(nombre)
            return fn()
        hace.nombre = nombre
        PIEZAS_INT.append((nombre, hace))
        return hace
    return deco


PIEZAS_INT = []


# ------------------------------------------------------------ estructura (se estiran)

@pieza("pbi_enlucido", "pared", True)
def _enlucido():
    g = G(301)
    g.caja(-0.5, 0.5, 0.0, 1.0, -0.02, 0.0, "cal")
    return g.objeto("pbi_enlucido", (1.0, 0.02), 1.0, bisel=0.0)


@pieza("pbi_zocalo", "pared", True)
def _zocalo():
    g = G(302)
    g.caja(-0.5, 0.5, 0.0, 1.0, -0.035, 0.0, "tela_osc")
    return g.objeto("pbi_zocalo", (1.0, 0.035), 1.0, bisel=0.0)


@pieza("pbi_moldura", "pared")
def _moldura():
    g = G(303)
    g.caja(-0.5, 0.5, 0.0, 0.07, -0.06, 0.0, "madera_osc")
    return g.objeto("pbi_moldura", (1.0, 0.06), 0.07, bisel=0.0)


@pieza("pbi_cielo", "techo")
def _cielo():
    g = G(304)
    g.caja(-0.5, 0.5, -0.03, 0.0, -0.5, 0.5, "madera_clara")
    for k in range(5):
        z = -0.4 + k * 0.2
        g.caja(-0.5, 0.5, -0.034, -0.03, z - 0.008, z + 0.008, "madera")
    return g.objeto("pbi_cielo", (1.0, 1.0), 0.03, bisel=0.0)


@pieza("pbi_viga", "techo")
def _viga():
    g = G(305)
    g.tubo((-0.5, -0.13, 0.0), (0.5, -0.13, 0.0), 0.12, "madera", lados=7)
    return g.objeto("pbi_viga", (1.0, 0.25), 0.25, bisel=0.0)


@pieza("pbi_pilar", "suelo", True)
def _pilar():
    g = G(306)
    g.prisma(-0.25, 0.25, -0.25, 0.25, 0.0, 1.0, "cal", dentro=0.02)
    g.solido(-0.25, 0.25, 0.0, 1.0, -0.25, 0.25)
    return g.objeto("pbi_pilar", (0.5, 0.5), 1.0, bisel=0.0)


@pieza("pbi_basa", "suelo")
def _basa():
    g = G(307)
    g.caja(-0.32, 0.32, 0.0, 0.22, -0.32, 0.32, "piedra_osc")
    g.caja(-0.29, 0.29, 0.22, 0.28, -0.29, 0.29, "piedra")
    return g.objeto("pbi_basa", (0.64, 0.64), 0.28, bisel=0.0)


@pieza("pbi_zapata", "techo")
def _zapata():
    g = G(308)
    g.caja(-0.65, 0.65, -0.22, 0.0, -0.17, 0.17, "madera")
    g.hexa([(-0.65, -0.22, -0.16), (0.65, -0.22, -0.16), (0.65, -0.22, 0.16), (-0.65, -0.22, 0.16),
            (-0.3, -0.42, -0.16), (0.3, -0.42, -0.16), (0.3, -0.42, 0.16), (-0.3, -0.42, 0.16)], "madera_osc")
    return g.objeto("pbi_zapata", (1.3, 0.34), 0.42, bisel=0.0)


@pieza("pbi_arco", "suelo", True)
def _arco():
    """Enjutas de un arco entre dos pilares: hueco de x -1..1, arranca en y = 0 y llega a y = 1.
    El generador lo estira (sx = media luz, sy = del arranque al techo)."""
    g = G(309)
    arco_placa(g, -1.0, 1.0, 0.0, 1.0, -0.25, 0.25, "cal", flecha=0.9, n=12)
    return g.objeto("pbi_arco", (2.0, 0.5), 1.0, bisel=0.0)


# ------------------------------------------------------------ suelos (parches de 1 x 1 m)

@pieza("pbi_suelo_baldosa", "suelo")
def _suelo_baldosa():
    g = G(311)
    g.caja(-0.5, 0.5, 0.0, 0.05, -0.5, 0.5, "madera_osc")
    for i in range(2):
        for j in range(2):
            k = "barro_cocido" if (i + j) % 2 == 0 else "revoque_t"
            x0, z0 = -0.5 + i * 0.5, -0.5 + j * 0.5
            g.caja(x0 + 0.015, x0 + 0.485, 0.05, SUELO, z0 + 0.015, z0 + 0.485, k)
    return g.objeto("pbi_suelo_baldosa", (1.0, 1.0), SUELO, bisel=0.0)


@pieza("pbi_suelo_losa", "suelo")
def _suelo_losa():
    g = G(312)
    a = g.azar
    g.caja(-0.5, 0.5, 0.0, 0.05, -0.5, 0.5, "piedra_osc")
    for (x0, x1, z0, z1) in ((-0.5, 0.05, -0.5, 0.0), (0.05, 0.5, -0.5, 0.1), (-0.5, -0.1, 0.0, 0.5), (-0.1, 0.5, 0.1, 0.5)):
        k = a.choice(("piedra", "hormigon", "piedra"))
        g.caja(x0 + 0.02, x1 - 0.02, 0.05, SUELO - a.uniform(0.0, 0.006), z0 + 0.02, z1 - 0.02, k)
    return g.objeto("pbi_suelo_losa", (1.0, 1.0), SUELO, bisel=0.0)


@pieza("pbi_suelo_tablas", "suelo")
def _suelo_tablas():
    g = G(313)
    a = g.azar
    g.caja(-0.5, 0.5, 0.0, 0.05, -0.5, 0.5, "madera_osc")
    for j in range(5):
        z0 = -0.5 + j * 0.2
        g.caja(-0.5, 0.5, 0.05, SUELO, z0 + 0.008, z0 + 0.192, a.choice(("madera", "madera_clara", "madera")))
    return g.objeto("pbi_suelo_tablas", (1.0, 1.0), SUELO, bisel=0.0)


# ------------------------------------------------------------ la barra

def _barra_cuerpo(g):
    g.caja(-0.5, 0.5, 0.0, 0.95, -0.6, -0.05, "madera_osc")
    for x in (-0.25, 0.25):
        g.caja(x - 0.2, x + 0.2, 0.12, 0.85, -0.625, -0.6, "madera")
    g.caja(-0.5, 0.5, 0.95, 1.03, -0.74, 0.04, "madera_clara")
    g.caja(-0.5, 0.5, 0.15, 0.19, -0.71, -0.67, "metal")
    for x in (-0.3, 0.3):
        g.caja(x - 0.02, x + 0.02, 0.0, 0.17, -0.69, -0.66, "metal")
    g.caja(-0.5, 0.5, 0.0, 0.08, -0.62, -0.05, "madera_osc")
    g.solido(-0.5, 0.5, 0.0, 1.03, -0.74, 0.04)


@pieza("pbi_barra", "suelo")
def _barra():
    """Un metro de barra. El cliente esta en -Z; el camarero detras (+Z)."""
    g = G(321)
    _barra_cuerpo(g)
    g.cil(0.2, 1.03, -0.45, 0.045, 0.05, 0.13, "fruta_a", lados=6)
    return g.objeto("pbi_barra", (1.0, 0.8), 1.03, bisel=0.0)


@pieza("pbi_barra_grifos", "suelo")
def _barra_grifos():
    g = G(322)
    _barra_cuerpo(g)
    g.cil(0.0, 1.03, -0.25, 0.07, 0.07, 0.06, "metal", lados=8)
    g.cil(0.0, 1.09, -0.25, 0.03, 0.03, 0.36, "metal", lados=6)
    for x in (-0.12, 0.12):
        g.tubo((x, 1.42, -0.25), (x, 1.42, -0.45), 0.022, "metal", lados=6)
        g.cil(x, 1.44, -0.25, 0.028, 0.028, 0.14, "madera_osc", lados=6)
    g.tubo((-0.12, 1.42, -0.25), (0.12, 1.42, -0.25), 0.03, "metal", lados=6)
    g.cil(-0.35, 1.03, -0.5, 0.045, 0.05, 0.13, "fruta_a", lados=6)
    return g.objeto("pbi_barra_grifos", (1.0, 0.8), 1.5, bisel=0.0)


@pieza("pbi_barra_caja", "suelo")
def _barra_caja():
    g = G(323)
    _barra_cuerpo(g)
    g.caja(-0.22, 0.22, 1.03, 1.3, -0.35, 0.05, "gris_tec")
    g.caja(-0.18, 0.18, 1.15, 1.27, -0.37, -0.35, "pantalla")
    return g.objeto("pbi_barra_caja", (1.0, 0.8), 1.3, bisel=0.0)


@pieza("pbi_botellero", "pared")
def _botellero():
    """Botellero de pared de 2 m: mueble bajo y tres baldas de botellas."""
    g = G(324)
    g.caja(-1.0, 1.0, 0.0, 0.95, -0.55, 0.0, "madera_osc")
    g.caja(-1.05, 1.05, 0.95, 1.01, -0.6, 0.0, "madera_clara")
    for yb in (1.45, 1.9, 2.35):
        g.caja(-0.95, 0.95, yb - 0.04, yb, -0.3, 0.0, "madera")
        botellas(g, -0.9, 0.9, yb, -0.15)
    for x in (-1.0, 1.0):
        g.caja(x - 0.05, x + 0.05, 1.01, 2.75, -0.32, 0.0, "madera_osc")
    g.caja(-1.05, 1.05, 2.75, 2.85, -0.34, 0.0, "madera_osc")
    g.solido(-1.0, 1.0, 0.0, 2.85, -0.6, 0.0)
    return g.objeto("pbi_botellero", (2.0, 0.6), 2.85, bisel=0.0)


@pieza("pbi_rotulo", "pared")
def _rotulo():
    """Rotulo de neon de pared (una copa)."""
    g = G(325)
    cartel_neon(g, 0.0, 0.0, 0.0, 1.6, 0.75, "neon_naranja", copa=True)
    return g.objeto("pbi_rotulo", (1.6, 0.16), 0.75, bisel=0.0)


# ------------------------------------------------------------ para sentarse

@pieza("pbi_taburete", "suelo")
def _taburete():
    g = G(331)
    taburete(g, 0.0, 0.0, alto=0.75)
    return g.objeto("pbi_taburete", (0.4, 0.4), 0.82, bisel=0.0)


@pieza("pbi_taburete_bajo", "suelo")
def _taburete_bajo():
    g = G(332)
    taburete(g, 0.0, 0.0, alto=0.48, r=0.19)
    return g.objeto("pbi_taburete_bajo", (0.38, 0.38), 0.55, bisel=0.0)


@pieza("pbi_mesa", "suelo")
def _mesa():
    g = G(333)
    r = 0.55
    g.cil(0.0, 0.0, 0.0, 0.28, 0.2, 0.06, "madera_osc", lados=10)
    g.cil(0.0, 0.0, 0.0, 0.06, 0.06, 0.74, "madera_osc", lados=8)
    g.cil(0.0, 0.74, 0.0, r, r, 0.05, "madera", lados=14)
    g.cil(0.2, 0.79, 0.1, 0.04, 0.045, 0.11, "fruta_a", lados=6)
    g.cil(-0.15, 0.79, -0.2, 0.04, 0.045, 0.11, "blanco_tec", lados=6)
    g.solido(-0.42, 0.42, 0.0, 0.8, -0.42, 0.42)
    return g.objeto("pbi_mesa", (1.1, 1.1), 0.9, bisel=0.0)


@pieza("pbi_mesa_baja", "suelo")
def _mesa_baja():
    """Mesa baja de bandeja de laton con la tetera y los vasos (para sentarse en cojines)."""
    g = G(334)
    for k in range(4):
        ang = k * math.pi / 2 + math.pi / 4
        g.caja(math.cos(ang) * 0.3 - 0.03, math.cos(ang) * 0.3 + 0.03, 0.0, 0.36, math.sin(ang) * 0.3 - 0.03,
               math.sin(ang) * 0.3 + 0.03, "madera_osc")
    g.cil(0.0, 0.36, 0.0, 0.5, 0.52, 0.05, "fruta_a", lados=8)
    g.cil(0.0, 0.41, 0.0, 0.46, 0.46, 0.01, "metal", lados=8)
    g.cil(0.0, 0.42, 0.0, 0.08, 0.1, 0.12, "metal", lados=8)
    g.esfera(0.0, 0.57, 0.0, 0.05, "metal", lados=6, anillos=4)
    g.tubo((0.09, 0.48, 0.0), (0.2, 0.56, 0.0), 0.015, "metal", lados=4)
    for k in range(4):
        ang = k * 1.57 + 0.4
        g.cil(math.cos(ang) * 0.28, 0.42, math.sin(ang) * 0.28, 0.03, 0.035, 0.08, "lona_azul" if k % 2 else "fruta_r", lados=6)
    g.solido(-0.4, 0.4, 0.0, 0.45, -0.4, 0.4)
    return g.objeto("pbi_mesa_baja", (1.04, 1.04), 0.6, bisel=0.0)


@pieza("pbi_cojin", "suelo", True)
def _cojin():
    g = G(335)
    g.prisma(-0.31, 0.31, -0.31, 0.31, 0.0, 0.17, "tela", dentro=0.05)
    g.caja(-0.3, 0.3, 0.07, 0.1, -0.3, 0.3, "tela_osc")
    g.caja(-0.08, 0.08, 0.17, 0.19, -0.08, 0.08, "tela_osc")
    return g.objeto("pbi_cojin", (0.62, 0.62), 0.19, bisel=0.0)


@pieza("pbi_banco_obra", "pared")
def _banco_obra():
    """Poyo de obra corrido de 2 m contra la pared."""
    g = G(336)
    g.prisma(-1.0, 1.0, -0.55, 0.0, 0.0, 0.42, "piedra", dentro=0.02)
    g.caja(-1.0, 1.0, 0.0, 0.08, -0.57, -0.5, "piedra_osc")
    g.solido(-1.0, 1.0, 0.0, 0.45, -0.55, 0.0)
    return g.objeto("pbi_banco_obra", (2.0, 0.55), 0.45, bisel=0.0)


@pieza("pbi_colchon", "pared", True)
def _colchon():
    """El colchon y los cojines de respaldo de un poyo (se tiñe)."""
    g = G(337)
    g.prisma(-0.98, 0.98, -0.53, -0.02, 0.42, 0.56, "tela", dentro=0.03)
    for x in (-0.65, 0.0, 0.65):
        g.hexa([(x - 0.3, 0.56, -0.22), (x + 0.3, 0.56, -0.22), (x + 0.3, 0.56, -0.02), (x - 0.3, 0.56, -0.02),
                (x - 0.27, 1.0, -0.12), (x + 0.27, 1.0, -0.12), (x + 0.27, 1.0, -0.01), (x - 0.27, 1.0, -0.01)], "tela_osc")
    g.caja(-0.98, 0.98, 0.5, 0.52, -0.535, -0.525, "tela_osc")
    return g.objeto("pbi_colchon", (1.96, 0.53), 1.0, bisel=0.0)


@pieza("pbi_alfombra", "suelo", True)
def _alfombra():
    g = G(338)
    g.caja(-1.2, 1.2, 0.0, 0.01, -0.8, 0.8, "tela_osc")
    g.caja(-1.08, 1.08, 0.01, 0.014, -0.68, 0.68, "tela")
    for k in range(5):
        x = -0.8 + k * 0.4
        g.hexa([(x, 0.014, -0.25), (x + 0.15, 0.014, 0.0), (x + 0.15, 0.017, 0.0), (x, 0.017, -0.25),
                (x - 0.15, 0.014, 0.0), (x, 0.014, 0.25), (x, 0.017, 0.25), (x - 0.15, 0.017, 0.0)], "tela_osc")
    for z in (-0.55, 0.55):
        g.caja(-1.0, 1.0, 0.014, 0.017, z - 0.03, z + 0.03, "tela_osc")
    for x in (-1.2, 1.2):
        for j in range(14):
            z = -0.75 + j * 0.115
            g.caja(min(x, x + 0.12 * (1 if x > 0 else -1)), max(x, x + 0.12 * (1 if x > 0 else -1)), 0.0, 0.006, z - 0.01, z + 0.01, "tela")
    return g.objeto("pbi_alfombra", (2.6, 1.6), 0.02, bisel=0.0)


@pieza("pbi_alfombra_b", "suelo", True)
def _alfombra_b():
    g = G(339)
    g.caja(-1.0, 1.0, 0.0, 0.01, -0.7, 0.7, "tela")
    for k in range(7):
        z = -0.6 + k * 0.2
        g.caja(-0.95, 0.95, 0.01, 0.013, z - 0.04, z + 0.04, "tela_osc")
    g.caja(-0.92, 0.92, 0.013, 0.016, -0.08, 0.08, "tela")
    return g.objeto("pbi_alfombra_b", (2.0, 1.4), 0.02, bisel=0.0)


# ------------------------------------------------------------ paredes

@pieza("pbi_tapiz", "pared", True)
def _tapiz():
    """Tapiz de 1,2 x 1,6 colgado de una vara; la vara a 0 (el generador lo sube a su altura)."""
    g = G(341)
    g.tubo((-0.72, 0.05, -0.06), (0.72, 0.05, -0.06), 0.025, "tela_osc", lados=5)
    g.caja(-0.6, 0.6, -1.6, 0.0, -0.05, -0.03, "tela")
    for f in (0.15, 0.5, 0.85):
        g.caja(-0.59, 0.59, -1.6 * f - 0.06, -1.6 * f + 0.06, -0.056, -0.05, "tela_osc")
    g.hexa([(0.0, -0.62, -0.057), (0.2, -0.8, -0.057), (0.2, -0.8, -0.06), (0.0, -0.62, -0.06),
            (-0.2, -0.8, -0.057), (0.0, -0.98, -0.057), (0.0, -0.98, -0.06), (-0.2, -0.8, -0.06)], "tela_osc")
    for j in range(10):
        x = -0.54 + j * 0.12
        g.caja(x - 0.012, x + 0.012, -1.72, -1.6, -0.045, -0.035, "tela_osc")
    return g.objeto("pbi_tapiz", (1.44, 0.07), 1.77, bisel=0.0)


@pieza("pbi_nicho", "pared")
def _nicho():
    """Alacena de obra en la pared, con arco y tinajas (de 0,9 a 2,25 m)."""
    g = G(342)
    g.caja(-0.6, 0.6, 0.85, 0.95, -0.28, 0.0, "piedra")
    g.caja(-0.6, -0.45, 0.95, 2.25, -0.22, 0.0, "piedra")
    g.caja(0.45, 0.6, 0.95, 2.25, -0.22, 0.0, "piedra")
    arco_placa(g, -0.45, 0.45, 1.85, 2.25, -0.22, 0.0, "piedra", n=8)
    g.caja(-0.45, 0.45, 0.95, 2.2, -0.02, 0.0, "hueco")
    g.caja(-0.45, 0.45, 1.4, 1.44, -0.2, 0.0, "madera")
    for (x, y, h) in ((-0.2, 0.95, 0.38), (0.15, 0.95, 0.3), (-0.05, 1.44, 0.3), (0.25, 1.44, 0.25)):
        tinaja(g, x, -0.11, y=y, h=h, r=0.08 + h * 0.15, k="barro_cocido" if x < 0.1 else "lona_azul")
    return g.objeto("pbi_nicho", (1.2, 0.28), 2.25, bisel=0.0)


@pieza("pbi_farol_pared", "pared")
def _farol_pared():
    g = G(343)
    farol_pared(g, 0.0, 1.9, 0.0)
    return g.objeto("pbi_farol_pared", (0.3, 0.5), 2.3, bisel=0.0)


@pieza("pbi_ventana", "pared")
def _ventana():
    """La cara de dentro de una ventana encendida, de 1 m de ancho y 1 de alto (se estira)."""
    g = G(344)
    ventana_dentro(g, 0.0, 0.0, 1.0, 0.0, 1.0)
    return g.objeto("pbi_ventana", (1.0, 0.16), 1.0, bisel=0.0)


@pieza("pbi_tele", "pared")
def _tele():
    """La pantalla de las carreras (el cliente pone encima la imagen) con su altavoz."""
    g = G(345)
    w, h, y = 3.4, 1.9, 2.3
    g.caja(-w / 2 - 0.12, w / 2 + 0.12, y - h / 2 - 0.12, y + h / 2 + 0.12, -0.12, 0.0, "metal_osc")
    g.caja(-w / 2, w / 2, y - h / 2, y + h / 2, -0.13, -0.12, "pantalla")
    g.caja(-0.6, 0.6, y - h / 2 - 0.5, y - h / 2 - 0.15, -0.2, 0.0, "metal_osc")
    g.ancla("tele", 0.0, y, -0.135, w, h)
    return g.objeto("pbi_tele", (3.64, 0.2), y + h / 2 + 0.12, bisel=0.0)


# ------------------------------------------------------------ techo

@pieza("pbi_farol", "techo")
def _farol():
    g = G(351)
    farol_colgado(g, 0.0, 0.0, 0.0, -1.1)
    return g.objeto("pbi_farol", (0.4, 0.4), 1.1, bisel=0.0)


@pieza("pbi_motor", "techo")
def _motor():
    g = G(352)
    g.tubo((0.0, 0.0, 0.0), (0.0, -0.9, 0.0), 0.015, "metal_osc", lados=4)
    g.cil(0.0, -1.5, 0.0, 0.3, 0.32, 0.6, "metal", lados=10)
    g.cil(0.0, -1.6, 0.0, 0.18, 0.22, 0.1, "tubo", lados=8)
    for k in range(4):
        ang = k * 1.57
        g.caja(math.cos(ang) * 0.32 - 0.04, math.cos(ang) * 0.32 + 0.04, -1.4, -1.0, math.sin(ang) * 0.32 - 0.04,
               math.sin(ang) * 0.32 + 0.04, "oxido")
    return g.objeto("pbi_motor", (0.7, 0.7), 1.6, bisel=0.0)


@pieza("pbi_helice", "techo")
def _helice():
    g = G(353)
    g.tubo((0.0, 0.0, 0.0), (0.0, -0.9, 0.0), 0.015, "metal_osc", lados=4)
    g.cil(0.0, -1.05, 0.0, 0.1, 0.1, 0.15, "metal_osc", lados=8)
    for k in range(3):
        ang = k * 2.094
        g.tubo((0.0, -1.0, 0.0), (math.cos(ang) * 0.6, -1.0, math.sin(ang) * 0.6), 0.05, "oxido", lados=4)
    return g.objeto("pbi_helice", (1.2, 1.2), 1.1, bisel=0.0)


# ------------------------------------------------------------ trastos de suelo

@pieza("pbi_tinajas", "suelo")
def _tinajas():
    g = G(361)
    for (x, z, h, k) in ((0.0, 0.0, 0.7, "barro_cocido"), (0.38, 0.18, 0.5, "revoque_t"), (-0.3, 0.25, 0.42, "barro_cocido")):
        tinaja(g, x, z, h=h, r=0.12 + h * 0.18, k=k)
    g.solido(-0.45, 0.6, 0.0, 0.7, -0.25, 0.5)
    return g.objeto("pbi_tinajas", (1.1, 0.8), 0.7, bisel=0.0)


@pieza("pbi_barriles", "suelo")
def _barriles():
    g = G(362)
    barril(g, -0.35, 0.0, h=0.9, r=0.32)
    barril(g, 0.35, 0.1, h=0.9, r=0.32, k="madera")
    return g.objeto("pbi_barriles", (1.4, 0.8), 0.9, bisel=0.0)


@pieza("pbi_cajas", "suelo")
def _cajas():
    g = G(363)
    caja_madera(g, -0.32, 0.0, l=0.8)
    caja_madera(g, -0.27, 0.0, y=0.8, l=0.55, giro=1)
    caja_madera(g, 0.43, 0.1, l=0.6)
    return g.objeto("pbi_cajas", (1.5, 0.9), 1.35, bisel=0.0)


@pieza("pbi_planta", "suelo")
def _planta():
    g = G(364)
    a = g.azar
    g.cil(0.0, 0.0, 0.0, 0.2, 0.26, 0.45, "barro_cocido", lados=10)
    g.cil(0.0, 0.45, 0.0, 0.24, 0.24, 0.02, "arena", lados=10)
    g.cil(0.0, 0.45, 0.0, 0.03, 0.025, 0.7, "tronco", lados=5)
    for k in range(7):
        ang = k * 0.9 + a.uniform(-0.2, 0.2)
        g.tubo((0.0, 1.12, 0.0), (math.cos(ang) * 0.55, 0.95 + a.uniform(-0.1, 0.15), math.sin(ang) * 0.55), 0.05,
               a.choice(("hoja", "hoja_clara")), lados=3, r1=0.01)
    g.solido(-0.26, 0.26, 0.0, 0.5, -0.26, 0.26)
    return g.objeto("pbi_planta", (1.1, 1.1), 1.2, bisel=0.0)


# ------------------------------------------------------------ la tienda

def _mostrador_cuerpo(g, vitrina=False):
    g.caja(-1.0, 1.0, 0.0, 0.95, -0.6, 0.0, "madera_osc")
    g.caja(-1.05, 1.05, 0.95, 1.03, -0.68, 0.04, "madera")
    if vitrina:
        g.caja(-0.92, 0.92, 0.2, 0.85, -0.605, -0.6, "cristal")
        for (x, k) in ((-0.6, "naranja_tec"), (-0.15, "blanco_tec"), (0.35, "verde_mil"), (0.7, "metal")):
            g.caja(x - 0.15, x + 0.15, 0.45, 0.62, -0.5, -0.2, k)
    else:
        for x in (-0.5, 0.5):
            g.caja(x - 0.4, x + 0.4, 0.1, 0.85, -0.625, -0.6, "madera")
    g.solido(-1.05, 1.05, 0.0, 1.03, -0.68, 0.04)


@pieza("pbi_mostrador", "suelo")
def _mostrador():
    """Mostrador de 2 m de la tienda: el cliente en -Z, el chatarrero detras (+Z). Caja y bascula."""
    g = G(371)
    _mostrador_cuerpo(g)
    g.caja(-0.8, -0.35, 1.03, 1.3, -0.35, 0.0, "gris_tec")
    g.caja(-0.77, -0.38, 1.15, 1.27, -0.37, -0.35, "pantalla")
    g.caja(0.3, 0.8, 1.03, 1.08, -0.45, -0.05, "metal")
    g.cil(0.55, 1.08, -0.25, 0.18, 0.18, 0.03, "metal", lados=12)
    return g.objeto("pbi_mostrador", (2.1, 0.72), 1.3, bisel=0.0)


@pieza("pbi_mostrador_vitrina", "suelo")
def _mostrador_vitrina():
    g = G(372)
    _mostrador_cuerpo(g, vitrina=True)
    g.caja(-0.3, 0.3, 1.03, 1.12, -0.4, -0.1, "verde_mil")
    return g.objeto("pbi_mostrador_vitrina", (2.1, 0.72), 1.12, bisel=0.0)


def _estanteria(g, genero):
    a = g.azar
    for x in (-1.0, 1.0):
        g.caja(x - 0.04, x + 0.04, 0.0, 2.6, -0.5, 0.0, "metal_osc" if genero != "viveres" else "madera_osc")
    for yb in (0.35, 1.05, 1.75, 2.45):
        g.caja(-1.0, 1.0, yb - 0.04, yb, -0.5, 0.0, ("oxido" if a.random() < 0.3 else "metal") if genero != "viveres" else "madera")
        x = -0.9
        while x < 0.7:
            q = a.random()
            if genero == "chatarra":
                if q < 0.35:
                    g.cil(x + 0.15, yb, -0.25, 0.14, 0.14, a.uniform(0.25, 0.55), a.choice(("metal", "tubo", "oxido")), lados=10)
                    x += 0.35
                elif q < 0.6:
                    g.tubo((x, yb + 0.06, -0.25), (x + 0.5, yb + 0.06, -0.25), 0.06, "tubo", lados=6)
                    g.tubo((x, yb + 0.18, -0.2), (x + 0.5, yb + 0.18, -0.2), 0.05, "oxido", lados=6)
                    x += 0.6
                elif q < 0.85:
                    g.cil(x + 0.2, yb, -0.25, 0.2, 0.2, 0.12, "goma", lados=10)
                    x += 0.45
                else:
                    x += 0.3
            elif genero == "repuestos":
                w = a.uniform(0.3, 0.5)
                g.caja(x, x + w, yb, yb + a.uniform(0.2, 0.42), -0.45, -0.05, a.choice(("blanco_tec", "gris_tec", "naranja_tec", "verde_mil")))
                if a.random() < 0.3:
                    g.caja(x + 0.05, x + w - 0.05, yb + 0.1, yb + 0.13, -0.455, -0.45, "holo_azul")
                x += w + 0.05
            else:
                if q < 0.5:
                    tinaja(g, x + 0.15, -0.25, y=yb, h=a.uniform(0.3, 0.45), r=0.12, k=a.choice(("barro_cocido", "revoque_t")))
                    x += 0.32
                elif q < 0.8:
                    g.cil(x + 0.13, yb, -0.25, 0.12, 0.12, 0.42, "agua", lados=8)
                    g.cil(x + 0.13, yb + 0.42, -0.25, 0.05, 0.05, 0.06, "lona_azul", lados=6)
                    x += 0.3
                else:
                    g.caja(x, x + 0.4, yb, yb + 0.25, -0.42, -0.08, "lona_crema")
                    x += 0.45
    g.solido(-1.05, 1.05, 0.0, 2.6, -0.5, 0.0)


@pieza("pbi_estanteria_chatarra", "pared")
def _est_chatarra():
    g = G(373)
    _estanteria(g, "chatarra")
    return g.objeto("pbi_estanteria_chatarra", (2.1, 0.5), 2.6, bisel=0.0)


@pieza("pbi_estanteria_repuestos", "pared")
def _est_repuestos():
    g = G(374)
    _estanteria(g, "repuestos")
    return g.objeto("pbi_estanteria_repuestos", (2.1, 0.5), 2.6, bisel=0.0)


@pieza("pbi_estanteria_viveres", "pared")
def _est_viveres():
    g = G(375)
    _estanteria(g, "viveres")
    return g.objeto("pbi_estanteria_viveres", (2.1, 0.5), 2.6, bisel=0.0)


@pieza("pbi_vitrina", "suelo")
def _vitrina():
    g = G(376)
    g.caja(-0.6, 0.6, 0.0, 0.5, -0.3, 0.3, "madera_osc")
    g.caja(-0.58, 0.58, 0.5, 0.95, -0.28, 0.28, "cristal")
    g.caja(-0.6, 0.6, 0.95, 1.0, -0.3, 0.3, "madera")
    for (x, k) in ((-0.35, "holo_azul"), (0.0, "naranja_tec"), (0.35, "blanco_tec")):
        g.caja(x - 0.12, x + 0.12, 0.5, 0.7, -0.12, 0.12, k)
    g.solido(-0.6, 0.6, 0.0, 1.0, -0.3, 0.3)
    return g.objeto("pbi_vitrina", (1.2, 0.6), 1.0, bisel=0.0)


@pieza("pbi_banco_trabajo", "pared")
def _banco_trabajo():
    g = G(377)
    a = g.azar
    g.caja(-1.3, 1.3, 0.85, 0.92, -0.75, 0.0, "madera")
    for x in (-1.2, 1.2):
        for z in (-0.68, -0.08):
            g.caja(x - 0.05, x + 0.05, 0.0, 0.85, z - 0.05, z + 0.05, "metal_osc")
    g.caja(-1.25, 1.25, 0.25, 0.3, -0.7, -0.05, "madera_osc")
    g.caja(-1.3, 1.3, 1.2, 2.3, -0.03, 0.0, "madera_clara")
    for k in range(9):
        x = -1.1 + k * 0.27
        if a.random() < 0.5:
            g.caja(x - 0.02, x + 0.02, 1.45, 2.0, -0.06, -0.03, "metal")
            g.caja(x - 0.07, x + 0.07, 1.9, 2.05, -0.07, -0.03, "metal_osc")
        else:
            g.caja(x - 0.1, x + 0.1, 1.6, 1.8, -0.06, -0.03, "metal_osc")
    g.caja(0.6, 0.9, 0.92, 1.12, -0.55, -0.35, "verde_mil")
    g.cil(-0.6, 0.92, -0.4, 0.15, 0.12, 0.25, "naranja_tec", lados=8)
    g.caja(-0.2, 0.3, 0.92, 0.97, -0.6, -0.2, "blanco_tec")
    g.solido(-1.3, 1.3, 0.0, 0.95, -0.75, 0.0)
    return g.objeto("pbi_banco_trabajo", (2.6, 0.75), 2.3, bisel=0.0)


@pieza("pbi_chatarra", "suelo")
def _chatarra():
    g = G(378)
    a = g.azar
    for _ in range(11):
        x, z = a.uniform(-0.55, 0.55), a.uniform(-0.4, 0.4)
        g.caja(x - 0.22, x + 0.22, 0.0, a.uniform(0.1, 0.45), z - 0.18, z + 0.18, a.choice(("oxido", "metal", "gris_tec", "tubo")))
    g.tubo((-0.6, 0.35, -0.2), (0.5, 0.55, 0.3), 0.06, "tubo", lados=6)
    g.solido(-0.7, 0.7, 0.0, 0.5, -0.55, 0.55)
    return g.objeto("pbi_chatarra", (1.4, 1.1), 0.6, bisel=0.0)


# ------------------------------------------------------------ catalogo y exportacion

def construye_interior(solo=None):
    obs = []
    for nombre, fn in PIEZAS_INT:
        if solo and nombre not in solo:
            continue
        obs.append(fn())
    return obs


def genera_interior(solo=None):
    obs = construye_interior(solo)
    res = []
    for ob in obs:
        res.append((ob.name, exporta(ob, ob.name), len(ob.data.polygons)))
    with open(SERVIDOR, encoding="utf-8") as f:
        viejo = json.load(f)
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k.startswith("pbi_")})
    # se mezcla con lo que habia (regenerar unas pocas piezas no borra las demas)
    ant = viejo.get("interior", {})
    eng = dict(ant.get("enganche", {}))
    eng.update(ENGANCHE)
    ten = set(ant.get("tenibles", [])) - set(ENGANCHE) | set(TEÑIBLES)
    viejo["interior"] = {"enganche": eng, "tenibles": sorted(ten), "suelo": SUELO}
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(viejo, f, indent=0)
    return res


if not _g.get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_interior():
        print("[INTERIOR] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
