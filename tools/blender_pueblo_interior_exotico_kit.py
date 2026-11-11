# KIT DE INTERIORES DE LOS PUEBLOS EXOTICOS: las piezas (prefijo pei_) con que server/interiores.js
# amuebla, de una semilla, la cantina y la tienda de cada pueblo exotico (las salas huecas de pe_cantina y
# pe_tienda de blender_pueblo_exotico_kit.py). Mismo sistema y MISMOS PAPELES que el kit pti_ del templado
# (tools/blender_pueblo_interior_templado_kit.py, del que se reutilizan las ayudas): cada pieza pti_ tiene
# su pei_ con la misma huella, el mismo enganche y las mismas anclas, para que el generador de madera sirva
# tal cual (interiores.js traduce los nombres con N()). Se exportan a client/assets/pueblo_exotico/pei_*.glb
# y se mezclan en el kit.json de esa carpeta (y server/pueblo_exotico_kit.json).
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_interior_exotico_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_interior"]()           # o ns["genera_interior"](["pei_sofa", ...]) / ns["construye_interior"]([...])
#
# EL ESTILO (cinco laminas del usuario, 17/10/2026): modulos por dentro de PANELES BLANCOS de esquinas
# achaflanadas con remaches, TIRAS DE LUZ CALIDA en el techo y en las juntas, COSTILLAS achaflanadas que
# cruzan el techo, remates y marcos NARANJAS, sofas AZULES en U con mesa de pedestal, consolas de pared con
# pantallas azules, pupitres con HOLOGRAMAS naranjas, CAPSULAS cilindricas encendidas, sillas naranjas,
# alguna pared de TABLAS de madera calida (el camarote), apliques de capsula, plantas MORADAS facetadas y
# cristales en macetas, estanterias de CULTIVO con luces de colores, y VENTANALES octogonales u ojos de buey
# que dan al PANTANO DE NOCHE: cipreses con musgo que brilla, setas luminosas, agua oscura y los modulos.
#
# COORDENADAS y ENGANCHE: los del kit pti_ (suelo / pared / techo). TEÑIDO: tn_1, tn_2, tn_3, tn_osc.

import bpy
import json
import math
import os
import random
import sys

_g = globals()
_g.setdefault("SOLO_CONSTRUIR", False)
_solo = _g["SOLO_CONSTRUIR"]
_T = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_interior_templado_kit.py", encoding="utf-8").read(), _T)
_D = _T["_D"]
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
botellas = _D["botellas"]
barril = _D["barril"]
caja_madera = _D["caja_madera"]
cartel_neon = _D["cartel_neon"]
COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
aro = _T["aro"]
poligono_reg = _T["poligono_reg"]
a_rect = _T["a_rect"]
barra_cuadrada = _T["barra_cuadrada"]
tablas_h = _T["tablas_h"]
taza = _T["taza"]
objeto_liso = _T["objeto_liso"]
_sofa = _T["_sofa"]
SALIDA = r"E:\naves mmo\client\assets\pueblo_exotico"
SERVIDOR = r"E:\naves mmo\server\pueblo_exotico_kit.json"
_D["SALIDA"] = SALIDA
# el material unico de fuera del exotico (el cliente le pone el shader de polvo)
_D["MAT_UNIDO"] = material("pe_unido", (1.0, 1.0, 1.0), 0.8)
PI = math.pi

MT.update({
    "b_int": material("pe_b_int", (0.86, 0.85, 0.82), 0.55),
    "b_int_2": material("pe_b_int_2", (0.74, 0.74, 0.72), 0.6),
    "g_int": material("pe_g_int", (0.52, 0.53, 0.55), 0.6),
    "g_int_osc": material("pe_g_int_osc", (0.24, 0.25, 0.27), 0.6),
    "n_int": material("pe_n_int", (0.93, 0.43, 0.10), 0.55),
    "n_int_osc": material("pe_n_int_osc", (0.62, 0.26, 0.06), 0.6),
    "m_int": material("pe_m_int", (0.58, 0.34, 0.17), 0.8),
    "m_int_osc": material("pe_m_int_osc", (0.36, 0.21, 0.11), 0.85),
    "azul_int": material("pe_azul_int", (0.26, 0.42, 0.56), 0.9),
    "tierra_int": material("pe_tierra_int", (0.22, 0.15, 0.10), 1.0),
    "morado_int": material("pe_morado_int", (0.46, 0.26, 0.62), 0.85),
    "morado_int_osc": material("pe_morado_int_osc", (0.28, 0.14, 0.42), 0.85),
    "turquesa_int": material("pe_turquesa_int", (0.16, 0.52, 0.52), 0.85),
    "verde_int": material("pe_verde_int", (0.24, 0.50, 0.22), 0.85),
    # lo que brilla
    "holo_n": material("pe_holo_n", (1.0, 0.58, 0.18), 0.4, 0.0, (1.0, 0.50, 0.12), 3.0),
    "holo_c": material("pe_holo_c", (0.45, 0.85, 1.0), 0.4, 0.0, (0.35, 0.80, 1.0), 2.4),
    "led_c": material("pe_led_c", (1.0, 0.76, 0.46), 0.4, 0.0, (1.0, 0.68, 0.34), 3.0),
    "capsula": material("pe_capsula", (1.0, 0.62, 0.22), 0.4, 0.0, (1.0, 0.52, 0.14), 4.0),
    "cristal_cap": material("pe_cristal_cap", (1.0, 0.75, 0.45), 0.08, 0.0, (1.0, 0.55, 0.2), 0.35, 0.4),
    "boton_r": material("pe_boton_r", (1.0, 0.2, 0.15), 0.4, 0.0, (1.0, 0.15, 0.1), 3.0),
    "boton_v": material("pe_boton_v", (0.3, 1.0, 0.45), 0.4, 0.0, (0.25, 1.0, 0.4), 3.0),
    "boton_a": material("pe_boton_a", (1.0, 0.8, 0.2), 0.4, 0.0, (1.0, 0.75, 0.15), 3.0),
    "cultivo_m": material("pe_cultivo_m", (0.95, 0.45, 1.0), 0.4, 0.0, (0.9, 0.35, 1.0), 3.5),
    "cultivo_c": material("pe_cultivo_c", (0.4, 0.8, 1.0), 0.4, 0.0, (0.3, 0.7, 1.0), 3.5),
    "brillo_hongo": material("pe_brillo_hongo", (0.45, 1.0, 0.9), 0.4, 0.0, (0.3, 0.95, 0.85), 2.0),
    "brillo_hongo_m": material("pe_brillo_hongo_m", (0.85, 0.5, 1.0), 0.4, 0.0, (0.75, 0.4, 1.0), 2.0),
    "cristal_terra": material("pe_cristal_terra", (0.6, 0.85, 0.9), 0.05, 0.0, (0.3, 0.6, 0.6), 0.15, 0.3),
    # la vista del pantano de noche (con luz propia: las de dentro no la apagan)
    "vn_cielo": material("pe_vn_cielo", (0.10, 0.12, 0.32), 0.9, 0.0, (0.10, 0.12, 0.34), 0.45),
    "vn_cielo_alto": material("pe_vn_cielo_alto", (0.06, 0.06, 0.20), 0.9, 0.0, (0.06, 0.06, 0.22), 0.4),
    "vn_monte": material("pe_vn_monte", (0.08, 0.08, 0.18), 0.9, 0.0, (0.08, 0.08, 0.2), 0.3),
    "vn_agua": material("pe_vn_agua", (0.06, 0.14, 0.30), 0.9, 0.0, (0.06, 0.16, 0.34), 0.35),
    "vn_suelo": material("pe_vn_suelo", (0.07, 0.16, 0.10), 0.9, 0.0, (0.06, 0.16, 0.10), 0.22),
    "vn_tronco": material("pe_vn_tronco", (0.12, 0.09, 0.08), 0.9, 0.0, (0.12, 0.09, 0.08), 0.15),
    "vn_copa": material("pe_vn_copa", (0.08, 0.16, 0.12), 0.9, 0.0, (0.07, 0.15, 0.11), 0.2),
    "vn_musgo": material("pe_vn_musgo", (0.45, 1.0, 0.35), 0.9, 0.0, (0.40, 1.0, 0.30), 1.1),
    "vn_seta_c": material("pe_vn_seta_c", (0.35, 0.9, 1.0), 0.9, 0.0, (0.30, 0.85, 1.0), 1.3),
    "vn_seta_m": material("pe_vn_seta_m", (0.75, 0.45, 1.0), 0.9, 0.0, (0.70, 0.40, 1.0), 1.2),
    "vn_seta_v": material("pe_vn_seta_v", (0.5, 1.0, 0.55), 0.9, 0.0, (0.45, 1.0, 0.5), 1.2),
    "vn_pie": material("pe_vn_pie", (0.55, 0.75, 0.8), 0.9, 0.0, (0.45, 0.65, 0.7), 0.5),
    "vn_modulo": material("pe_vn_modulo", (0.42, 0.40, 0.40), 0.9, 0.0, (0.40, 0.38, 0.38), 0.3),
    "vn_ventana": material("pe_vn_ventana", (1.0, 0.72, 0.38), 0.9, 0.0, (1.0, 0.65, 0.3), 1.6),
    "vn_estrella": material("pe_vn_estrella", (1.0, 1.0, 1.0), 0.9, 0.0, (1.0, 1.0, 1.0), 1.5),
})
UNIDOS.update({
    "b_int": (0.64, 0.2), "b_int_2": (0.66, 0.2), "g_int": (0.85, 0.2), "g_int_osc": (1.0, 0.2),
    "n_int": (0.82, 0.15), "n_int_osc": (0.9, 0.15), "m_int": (0.95, 0.25), "m_int_osc": (1.0, 0.25),
    "azul_int": (0.9, 0.1), "tierra_int": (1.0, 0.2), "morado_int": (0.9, 0.05), "morado_int_osc": (1.0, 0.05),
    "turquesa_int": (0.9, 0.05), "verde_int": (0.9, 0.05),
})

SUELO = 0.075
ENGANCHE = {}
TEÑIBLES = []
PIEZAS_INT = []


def pieza(nombre, enganche, tenible=False):
    def deco(fn):
        def hace():
            ENGANCHE[nombre] = enganche
            if tenible and nombre not in TEÑIBLES:
                TEÑIBLES.append(nombre)
            return fn()
        hace.nombre = nombre
        PIEZAS_INT.append((nombre, hace))
        return hace
    return deco


def placa_cham(g, x0, x1, y0, y1, z0, z1, c, k):
    """Placa rectangular de esquinas achaflanadas (c) en el plano de la pared, de z0 a z1."""
    pts = [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]
    g.placa(pts, z0, z1, k)


def pantallita(g, x, y, z, w, h, k="pantalla", marco="g_int_osc"):
    """Pantalla pequeña de consola con su marco (cara en z, mirando a -Z)."""
    g.caja(x - w / 2 - 0.03, x + w / 2 + 0.03, y - h / 2 - 0.03, y + h / 2 + 0.03, z - 0.02, z, marco)
    g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, z - 0.025, z - 0.02, k)
    for i in range(3):
        g.caja(x - w / 2 + 0.03, x - w / 2 + 0.03 + w * (0.3 + 0.2 * i), y + h / 2 - 0.05 - i * 0.05, y + h / 2 - 0.035 - i * 0.05,
               z - 0.027, z - 0.025, "holo_c")


def botonera(g, x, y, z, n=6, a=None):
    a = a or g.azar
    for i in range(n):
        g.caja(x + i * 0.07, x + i * 0.07 + 0.05, y, y + 0.04, z - 0.015, z, a.choice(("boton_r", "boton_v", "boton_a", "g_int")))


# ============================================================ estructura (se estiran)

@pieza("pei_tablas", "pared", True)
def _tablas():
    """Un metro de pared de tablas anchas (el camarote): mas anchas y lisas que las del templado."""
    g = G(1901)
    tablas_h(g, -0.5, 0.5, 0.0, 1.0, -0.035, 0.0, 3, g.azar, ks=("tn_1", "tn_2", "tn_1"), juntas=0.1)
    return objeto_liso(g, "pei_tablas", (1.0, 0.035), 1.0)


@pieza("pei_panel", "pared", True)
def _panel():
    """Panel blanco de modulo (laminas 1, 3 y 4): marco hundido, placa achaflanada que sale un pelo y cuatro
    remaches. 1 x 1 m, se estira (teñible: blanco roto, crema, gris perla)."""
    g = G(1902)
    g.caja(-0.5, 0.5, 0.0, 1.0, -0.02, 0.0, "tn_3")
    placa_cham(g, -0.47, 0.47, 0.03, 0.97, -0.02, -0.04, 0.09, "tn_1")
    placa_cham(g, -0.42, 0.42, 0.08, 0.92, -0.04, -0.05, 0.06, "tn_2")
    for (x, y) in ((-0.44, 0.06), (0.44, 0.06), (-0.44, 0.94), (0.44, 0.94)):
        g.cil(x, y - 0.012, -0.04, 0.015, 0.015, 0.024, "tn_osc", lados=6)
    return objeto_liso(g, "pei_panel", (1.0, 0.06), 1.0)


@pieza("pei_rejilla", "pared")
def _rejilla():
    """Consola de pared con dos pantallas azules y botonera (lamina 1): sustituye a la rejilla."""
    g = G(1903)
    placa_cham(g, -0.3, 0.3, -0.25, 0.3, 0.0, -0.05, 0.06, "g_int")
    pantallita(g, -0.12, 0.08, -0.05, 0.26, 0.3)
    pantallita(g, 0.15, 0.12, -0.05, 0.18, 0.2, "holo_c")
    botonera(g, -0.24, -0.18, -0.05, 6)
    return g.objeto("pei_rejilla", (0.6, 0.07), 0.3, bisel=0.0)


@pieza("pei_zocalo", "pared")
def _zocalo():
    """Zocalo gris oscuro con la tira de luz calida encima (lamina 4)."""
    g = G(1904)
    g.caja(-0.5, 0.5, 0.0, 0.12, -0.04, 0.0, "g_int_osc")
    g.caja(-0.5, 0.5, 0.12, 0.15, -0.03, 0.0, "led_c")
    g.caja(-0.5, 0.5, 0.15, 0.17, -0.04, 0.0, "b_int_2")
    return g.objeto("pei_zocalo", (1.0, 0.04), 0.17, bisel=0.0)


@pieza("pei_cielo", "techo")
def _cielo():
    """Dos metros de techo de paneles blancos achaflanados con junta (se estira poco)."""
    g = G(1905)
    g.caja(-1.0, 1.0, -0.012, 0.0, -1.0, 1.0, "g_int")
    for (cx, cz) in ((-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5)):
        pts = [(cx - 0.47 + 0.08, cz - 0.47), (cx + 0.47 - 0.08, cz - 0.47), (cx + 0.47, cz - 0.47 + 0.08), (cx + 0.47, cz + 0.47 - 0.08),
               (cx + 0.47 - 0.08, cz + 0.47), (cx - 0.47 + 0.08, cz + 0.47), (cx - 0.47, cz + 0.47 - 0.08), (cx - 0.47, cz - 0.47 + 0.08)]
        g.poligono(pts, -0.035, -0.012, "b_int")
    return objeto_liso(g, "pei_cielo", (2.0, 2.0), 0.04)


@pieza("pei_viga", "techo")
def _viga():
    """Costilla achaflanada del techo (laminas 1 y 4): perfil blanco que baja y una ranura de luz calida."""
    g = G(1906)
    g.hexa([(-0.5, 0.0, -0.13), (0.5, 0.0, -0.13), (0.5, 0.0, 0.13), (-0.5, 0.0, 0.13),
            (-0.5, -0.22, -0.07), (0.5, -0.22, -0.07), (0.5, -0.22, 0.07), (-0.5, -0.22, 0.07)], "b_int")
    g.caja(-0.5, 0.5, -0.27, -0.22, -0.07, 0.07, "b_int_2")
    g.caja(-0.5, 0.5, -0.275, -0.27, -0.025, 0.025, "led_c")
    return g.objeto("pei_viga", (1.0, 0.22), 0.27, bisel=0.0)


@pieza("pei_tira_led", "techo")
def _tira_led():
    """Tira de luz calida del techo (laminas 1 y 4), en canal blanco. Se estira en x."""
    g = G(1907)
    g.caja(-0.5, 0.5, -0.1, 0.0, -0.09, 0.09, "b_int")
    g.caja(-0.5, 0.5, -0.11, -0.1, -0.06, 0.06, "led_c")
    return g.objeto("pei_tira_led", (1.0, 0.19), 0.13, bisel=0.0)


@pieza("pei_poste", "pared", True)
def _poste():
    """Montante de un portico (lamina 2, el marco naranja del techo): achaflanado, se estira en alto."""
    g = G(1908)
    g.hexa([(-0.16, 0.0, -0.22), (0.16, 0.0, -0.22), (0.16, 0.0, 0.0), (-0.16, 0.0, 0.0),
            (-0.16, 1.0, -0.22), (0.16, 1.0, -0.22), (0.16, 1.0, 0.0), (-0.16, 1.0, 0.0)], "tn_1")
    g.caja(-0.1, 0.1, 0.0, 1.0, -0.235, -0.22, "tn_2")
    return g.objeto("pei_poste", (0.32, 0.24), 1.0, bisel=0.0)


@pieza("pei_dintel", "techo", True)
def _dintel():
    g = G(1909)
    g.hexa([(-0.5, 0.0, -0.16), (0.5, 0.0, -0.16), (0.5, 0.0, 0.16), (-0.5, 0.0, 0.16),
            (-0.5, -0.3, -0.12), (0.5, -0.3, -0.12), (0.5, -0.3, 0.12), (-0.5, -0.3, 0.12)], "tn_1")
    g.caja(-0.5, 0.5, -0.31, -0.3, -0.05, 0.05, "led_c")
    return g.objeto("pei_dintel", (1.0, 0.32), 0.32, bisel=0.0)


@pieza("pei_cartela", "pared", True)
def _cartela():
    g = G(1910)
    g.hexa([(-0.16, 0.0, -0.22), (0.16, 0.0, -0.22), (0.16, 0.0, 0.0), (-0.16, 0.0, 0.0),
            (-0.16, 0.55, -0.75), (0.16, 0.55, -0.75), (0.16, 0.55, 0.0), (-0.16, 0.55, 0.0)], "tn_1")
    return g.objeto("pei_cartela", (0.32, 0.75), 0.55, bisel=0.0)


# ============================================================ suelos (parches de 1 x 1 m)

def _base_suelo(g):
    g.caja(-0.5, 0.5, 0.0, 0.05, -0.5, 0.5, "g_int_osc")


@pieza("pei_suelo_placas", "suelo")
def _suelo_placas():
    """Placas grises achaflanadas con junta clara (laminas 1 y 4)."""
    g = G(1911)
    _base_suelo(g)
    g.caja(-0.5, 0.5, 0.05, SUELO - 0.004, -0.5, 0.5, "b_int_2")
    pts = [(-0.44, -0.48), (0.44, -0.48), (0.48, -0.44), (0.48, 0.44), (0.44, 0.48), (-0.44, 0.48), (-0.48, 0.44), (-0.48, -0.44)]
    g.poligono(pts, SUELO - 0.004, SUELO, "g_int")
    return objeto_liso(g, "pei_suelo_placas", (1.0, 1.0), SUELO)


@pieza("pei_suelo_franja", "suelo")
def _suelo_franja():
    """Suelo de losas blancas grandes con la junta gris (lamina 2)."""
    g = G(1912)
    _base_suelo(g)
    # (el cliente embaldosa la sala con este metro: una raya por parche se veia cada metro; solo la
    # cuadricula gris de las juntas)
    g.caja(-0.5, 0.5, 0.05, SUELO, -0.5, 0.5, "b_int_2")
    g.caja(-0.5, 0.5, SUELO, SUELO + 0.002, 0.48, 0.5, "g_int")
    g.caja(0.48, 0.5, SUELO, SUELO + 0.002, -0.5, 0.48, "g_int")
    return objeto_liso(g, "pei_suelo_franja", (1.0, 1.0), SUELO)


@pieza("pei_suelo_tablas", "suelo")
def _suelo_tablas():
    """Tarima de madera calida (el camarote)."""
    g = G(1913)
    a = g.azar
    _base_suelo(g)
    for j in range(4):
        z0 = -0.5 + j * 0.25
        g.caja(-0.5, 0.5, 0.05, SUELO - a.uniform(0.0, 0.003), z0 + 0.005, z0 + 0.245, a.choice(("m_int", "m_int", "m_int_osc")))
    return objeto_liso(g, "pei_suelo_tablas", (1.0, 1.0), SUELO)


# ============================================================ ventanas y ventanales al pantano

@pieza("pei_ventana", "pared")
def _ventana():
    """Cara de dentro de una ventana de la fachada: marco gris achaflanado, cristal calido y alfeizar."""
    g = G(1921)
    placa_cham(g, -0.58, 0.58, -0.1, 1.1, -0.05, 0.0, 0.12, "b_int_2")
    g.caja(-0.5, 0.5, 0.0, 1.0, -0.055, -0.04, "vn_cielo")
    g.caja(-0.02, 0.02, 0.0, 1.0, -0.075, -0.05, "g_int_osc")
    g.caja(-0.65, 0.65, -0.16, -0.06, -0.2, 0.0, "n_int")
    return g.objeto("pei_ventana", (1.3, 0.2), 1.1, bisel=0.0)


def vista(g, x0, x1, y0, y1, zf, semilla):
    """El pantano de noche visto por un ventanal (laminas 1-4): cielo azul oscuro con estrellas, monte
    lejano, el agua con los reflejos de las setas, la orilla, modulos con ventanas encendidas, cipreses con
    musgo que brilla y setas luminosas. Capas de zf (fondo) hacia la sala."""
    a = random.Random(semilla)
    w, h = x1 - x0, y1 - y0
    g.caja(x0, x1, y0 + h * 0.45, y1, zf, zf + 0.01, "vn_cielo_alto")
    g.caja(x0, x1, y0, y0 + h * 0.45, zf, zf + 0.01, "vn_cielo")
    for _ in range(int(w * 6)):
        sx, sy = a.uniform(x0, x1), a.uniform(y0 + h * 0.6, y1)
        g.caja(sx - 0.008, sx + 0.008, sy - 0.008, sy + 0.008, zf - 0.005, zf, "vn_estrella")
    zm = zf - 0.02
    x = x0
    while x < x1 - 0.05:
        an = min(a.uniform(0.6, 1.2) * w * 0.35, x1 - x)
        base = y0 + h * 0.36
        g.placa([(x, base), (x + an, base), (x + an * 0.5, base + a.uniform(0.06, 0.14) * h)], zm, zm - 0.01, "vn_monte")
        x += an * 0.7
    # el agua y la orilla
    za = zf - 0.04
    g.caja(x0, x1, y0, y0 + h * 0.36, za - 0.01, za, "vn_agua")
    for _ in range(int(w * 3)):
        rx, ry = a.uniform(x0, x1), a.uniform(y0 + h * 0.05, y0 + h * 0.3)
        g.caja(rx - w * 0.03, rx + w * 0.03, ry, ry + h * 0.012, za - 0.012, za - 0.01, a.choice(("vn_seta_c", "vn_seta_m", "vn_musgo")))
    zo = zf - 0.06
    isla_x = a.uniform(x0 + w * 0.2, x0 + w * 0.5)
    g.placa([(isla_x - w * 0.35, y0 + h * 0.25), (isla_x + w * 0.4, y0 + h * 0.25), (isla_x + w * 0.3, y0 + h * 0.36),
             (isla_x - w * 0.25, y0 + h * 0.36)], zo, zo - 0.01, "vn_suelo")
    # modulos con ventanas encendidas en la isla
    for i in range(a.randint(2, 4)):
        mx = isla_x - w * 0.22 + i * w * 0.15
        g.caja(mx - w * 0.06, mx + w * 0.06, y0 + h * 0.33, y0 + h * 0.43, zo - 0.02, zo - 0.012, "vn_modulo")
        g.caja(mx - w * 0.02, mx + w * 0.02, y0 + h * 0.36, y0 + h * 0.4, zo - 0.024, zo - 0.02, "vn_ventana")
    # cipreses: tronco, copas planas y musgo colgante encendido
    zc = zf - 0.1
    for i in range(a.randint(2, 3)):
        cx = x0 + w * (0.12 + 0.38 * i + a.uniform(-0.05, 0.05))
        g.caja(cx - w * 0.025, cx + w * 0.025, y0 + h * 0.3, y1, zc, zc + 0.01, "vn_tronco")
        for j in range(3):
            yy = y0 + h * a.uniform(0.7, 0.95)
            ww = w * a.uniform(0.12, 0.2)
            ox = a.uniform(-0.08, 0.08) * w
            g.placa([(cx + ox - ww, yy), (cx + ox + ww, yy), (cx + ox + ww * 0.7, yy + h * 0.05), (cx + ox - ww * 0.7, yy + h * 0.05)],
                    zc - 0.01, zc - 0.02, "vn_copa")
            for m in range(5):
                mx = cx + ox + a.uniform(-ww * 0.9, ww * 0.9)
                g.caja(mx - 0.012, mx + 0.012, yy - h * a.uniform(0.08, 0.2), yy, zc - 0.025, zc - 0.02, "vn_musgo")
    # setas luminosas en primer plano y en la isla
    zs = zf - 0.14
    for i in range(a.randint(4, 7)):
        sx = a.uniform(x0 + w * 0.05, x1 - w * 0.05)
        sy = y0 + h * a.uniform(0.04, 0.32)
        hh = h * a.uniform(0.08, 0.25)
        r = hh * a.uniform(0.35, 0.6)
        k = a.choice(("vn_seta_c", "vn_seta_m", "vn_seta_v"))
        g.caja(sx - r * 0.12, sx + r * 0.12, sy, sy + hh, zs - i * 0.004, zs - i * 0.004 + 0.008, "vn_pie")
        g.placa([(sx - r, sy + hh), (sx + r, sy + hh), (sx + r * 0.6, sy + hh + r * 0.45), (sx - r * 0.6, sy + hh + r * 0.45)],
                zs - i * 0.004, zs - i * 0.004 - 0.01, k)


def caja_ventanal(g, x0, x1, y0, y1, fondo, k="b_int_2"):
    g.caja(x0 - 0.06, x0, y0, y1, -fondo, 0.0, k)
    g.caja(x1, x1 + 0.06, y0, y1, -fondo, 0.0, k)
    g.caja(x0 - 0.06, x1 + 0.06, y1, y1 + 0.06, -fondo, 0.0, k)
    g.caja(x0 - 0.06, x1 + 0.06, y0 - 0.06, y0, -fondo, 0.0, k)


@pieza("pei_ventanal_oct", "pared")
def _ventanal_oct():
    """Ventanal OCTOGONAL grande (laminas 1 y 4), de 2,7 m, con marco gris achaflanado y alfeizar."""
    g = G(1922)
    R, cx, cy = 1.3, 0.0, 1.75
    F = 0.42
    hw = hh = R + 0.12
    vista(g, cx - hw, cx + hw, cy - hh, cy + hh, -0.02, 1922)
    caja_ventanal(g, cx - hw, cx + hw, cy - hh, cy + hh, F)
    inn = poligono_reg(cx, cy, R, 8, PI / 8)
    ext = a_rect(inn, cx, cy, hw, hh)
    aro(g, ext, inn, -F + 0.04, -F, "b_int")
    inn2 = poligono_reg(cx, cy, R - 0.12, 8, PI / 8)
    aro(g, inn, inn2, -F + 0.035, -F - 0.03, "g_int")
    g.caja(cx - 1.1, cx + 1.1, cy - hh - 0.08, cy - hh + 0.02, -F - 0.3, 0.0, "b_int")
    g.caja(cx - 1.0, cx + 1.0, cy - hh - 0.09, cy - hh - 0.08, -F - 0.28, -F - 0.1, "led_c")
    g.ancla("luz", cx, cy, -1.1, 0.6, 0.75, 1.0, 6.5)
    g.solido(cx - hw - 0.06, cx + hw + 0.06, 0.0, cy - hh + 0.02, -F - 0.3, 0.0)
    return g.objeto("pei_ventanal_oct", (2.0 * hw + 0.12, F + 0.3), cy + hh + 0.06, bisel=0.0)


@pieza("pei_ventanal", "pared")
def _ventanal():
    """Ventanal ancho de esquinas cortadas (lamina 2), 3,2 x 1,7, con el remate naranja debajo."""
    g = G(1923)
    w, h, cy = 3.2, 1.7, 1.75
    F = 0.38
    x0, x1, y0, y1 = -w / 2, w / 2, cy - h / 2, cy + h / 2
    vista(g, x0, x1, y0, y1, -0.02, 1923)
    caja_ventanal(g, x0, x1, y0, y1, F)
    c = 0.38
    for (pa, pb, pc) in (((x0, y0), (x0 + c, y0), (x0, y0 + c)), ((x1, y0), (x1, y0 + c), (x1 - c, y0)),
                         ((x1, y1), (x1 - c, y1), (x1, y1 - c)), ((x0, y1), (x0, y1 - c), (x0 + c, y1))):
        g.placa([pa, pb, pc], -F + 0.04, -F, "b_int")
    aro(g, [(x0 - 0.02, y0 - 0.02), (x1 + 0.02, y0 - 0.02), (x1 + 0.02, y1 + 0.02), (x0 - 0.02, y1 + 0.02)],
        [(x0, y0), (x1, y0), (x1, y1), (x0, y1)], -F + 0.04, -F, "b_int")
    inn = [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)]
    inn2 = [(x0 + c + 0.06, y0 + 0.08), (x1 - c - 0.06, y0 + 0.08), (x1 - 0.08, y0 + c + 0.06), (x1 - 0.08, y1 - c - 0.06),
            (x1 - c - 0.06, y1 - 0.08), (x0 + c + 0.06, y1 - 0.08), (x0 + 0.08, y1 - c - 0.06), (x0 + 0.08, y0 + c + 0.06)]
    aro(g, inn, inn2, -F + 0.035, -F - 0.03, "g_int")
    g.caja(x0 - 0.1, x1 + 0.1, y0 - 0.1, y0, -F - 0.12, 0.0, "b_int")
    placa_cham(g, -0.9, 0.9, y0 - 0.32, y0 - 0.14, -0.02, -0.05, 0.06, "n_int")
    g.ancla("luz", 0.0, cy, -1.1, 0.6, 0.75, 1.0, 6.5)
    return g.objeto("pei_ventanal", (w + 0.32, F + 0.12), y1 + 0.06, bisel=0.0)


@pieza("pei_ojo_buey", "pared")
def _ojo_buey():
    """Ojo de buey del camarote (lamina 3): aro grueso de madera y aro gris."""
    g = G(1924)
    R, cx, cy = 0.55, 0.0, 1.6
    F = 0.3
    hw = hh = R + 0.1
    vista(g, cx - hw, cx + hw, cy - hh, cy + hh, -0.02, 1924)
    caja_ventanal(g, cx - hw, cx + hw, cy - hh, cy + hh, F)
    inn = poligono_reg(cx, cy, R, 16, PI / 4)
    ext = a_rect(inn, cx, cy, hw, hh)
    aro(g, ext, inn, -F + 0.03, -F, "b_int")
    inn2 = poligono_reg(cx, cy, R - 0.1, 16, PI / 4)
    aro(g, inn, inn2, -F + 0.03, -F - 0.05, "m_int_osc")
    g.caja(cx - 0.75, cx + 0.75, cy - hh - 0.12, cy - hh - 0.06, -F - 0.12, 0.0, "m_int")
    return g.objeto("pei_ojo_buey", (2 * hw + 0.12, F + 0.12), cy + hh + 0.06, bisel=0.0)


# ============================================================ la barra

def _barra_cuerpo(g):
    """Barra blanca achaflanada con franja naranja y tira de luz al pie."""
    g.hexa([(-0.5, 0.0, -0.55), (0.5, 0.0, -0.55), (0.5, 0.0, -0.05), (-0.5, 0.0, -0.05),
            (-0.5, 0.97, -0.62), (0.5, 0.97, -0.62), (0.5, 0.97, -0.05), (-0.5, 0.97, -0.05)], "b_int")
    g.caja(-0.5, 0.5, 0.0, 0.07, -0.6, -0.05, "g_int_osc")
    g.caja(-0.5, 0.5, 0.07, 0.1, -0.58, -0.55, "led_c")
    g.hexa([(-0.5, 0.45, -0.6), (0.5, 0.45, -0.6), (0.5, 0.45, -0.585), (-0.5, 0.45, -0.585),
            (-0.5, 0.6, -0.61), (0.5, 0.6, -0.61), (0.5, 0.6, -0.595), (-0.5, 0.6, -0.595)], "n_int")
    g.hexa([(-0.5, 0.97, -0.72), (0.5, 0.97, -0.72), (0.5, 0.97, 0.04), (-0.5, 0.97, 0.04),
            (-0.5, 1.07, -0.75), (0.5, 1.07, -0.75), (0.5, 1.07, 0.04), (-0.5, 1.07, 0.04)], "g_int")
    g.tubo((-0.5, 0.2, -0.7), (0.5, 0.2, -0.7), 0.025, "n_int", lados=6)
    g.caja(-0.48, 0.48, 0.72, 0.76, -0.04, 0.15, "b_int_2")
    g.solido(-0.5, 0.5, 0.0, 1.07, -0.75, 0.04)


@pieza("pei_barra", "suelo")
def _barra():
    g = G(1931)
    _barra_cuerpo(g)
    taza(g, 0.22, 1.07, -0.45, "b_int", 0.5)
    return g.objeto("pei_barra", (1.0, 0.8), 1.07, bisel=0.0)


@pieza("pei_barra_grifos", "suelo")
def _barra_grifos():
    """Barra con el surtidor: torre blanca con tres grifos de luz y una pantallita."""
    g = G(1932)
    _barra_cuerpo(g)
    g.caja(-0.15, 0.15, 1.07, 1.5, -0.25, -0.05, "b_int")
    for x in (-0.1, 0.0, 0.1):
        g.tubo((x, 1.38, -0.25), (x, 1.38, -0.36), 0.02, "g_int", lados=6)
        g.tubo((x, 1.38, -0.36), (x, 1.3, -0.36), 0.015, "g_int", lados=4)
        g.cil(x, 1.4, -0.26, 0.022, 0.022, 0.06, "holo_c", lados=6)
    g.caja(-0.12, 0.12, 1.45, 1.53, -0.26, -0.25, "pantalla")
    taza(g, -0.35, 1.07, -0.5, "taza", 1.0)
    return g.objeto("pei_barra_grifos", (1.0, 0.8), 1.56, bisel=0.0)


@pieza("pei_barra_caja", "suelo")
def _barra_caja():
    """Barra con el terminal de cobro (pantalla inclinada y lector)."""
    g = G(1933)
    _barra_cuerpo(g)
    g.hexa([(-0.2, 1.07, -0.3), (0.2, 1.07, -0.3), (0.2, 1.07, 0.0), (-0.2, 1.07, 0.0),
            (-0.2, 1.12, -0.25), (0.2, 1.12, -0.25), (0.2, 1.36, 0.0), (-0.2, 1.36, 0.0)], "g_int")
    g.hexa([(-0.17, 1.13, -0.24), (0.17, 1.13, -0.24), (0.17, 1.13, -0.235), (-0.17, 1.13, -0.235),
            (-0.17, 1.33, -0.02), (0.17, 1.33, -0.02), (0.17, 1.33, -0.015), (-0.17, 1.33, -0.015)], "holo_n")
    g.caja(0.25, 0.4, 1.07, 1.1, -0.4, -0.25, "g_int_osc")
    g.caja(0.28, 0.37, 1.1, 1.105, -0.37, -0.28, "boton_v")
    return g.objeto("pei_barra_caja", (1.0, 0.8), 1.42, bisel=0.0)


@pieza("pei_botellero", "pared")
def _botellero():
    """Botellero de pared de 2 m: armario bajo blanco, baldas iluminadas con botellas y tazas, y armarios
    altos de esquinas achaflanadas (lamina 4)."""
    g = G(1934)
    a = g.azar
    g.caja(-1.0, 1.0, 0.0, 0.92, -0.55, 0.0, "b_int")
    for x in (-0.75, -0.25, 0.25, 0.75):
        placa_cham(g, x - 0.23, x + 0.23, 0.1, 0.85, -0.55, -0.57, 0.04, "b_int_2")
        g.caja(x - 0.08, x + 0.08, 0.78, 0.8, -0.59, -0.57, "g_int_osc")
    g.caja(-1.04, 1.04, 0.92, 0.98, -0.6, 0.0, "g_int")
    g.caja(-1.0, 1.0, 0.98, 2.4, -0.03, 0.0, "b_int_2")
    for yb in (1.4, 1.85):
        g.caja(-0.98, 0.98, yb - 0.045, yb, -0.3, -0.03, "b_int")
        g.caja(-0.95, 0.95, yb - 0.055, yb - 0.045, -0.26, -0.24, "led_c")
        botellas(g, -0.92, 0.92, yb, -0.16)
    for k in range(5):
        taza(g, -0.6 + k * 0.3, 0.98, -0.25, a.choice(("taza", "n_int", "b_int")), 0.0)
    g.caja(-1.0, 1.0, 2.3, 2.88, -0.4, 0.0, "b_int")
    for x in (-0.5, 0.5):
        placa_cham(g, x - 0.47, x + 0.47, 2.33, 2.85, -0.4, -0.41, 0.05, "b_int_2")
        g.caja(x - 0.12, x + 0.12, 2.38, 2.4, -0.43, -0.41, "g_int_osc")
    g.caja(-0.98, 0.98, 2.29, 2.3, -0.32, -0.22, "led_c")
    g.solido(-1.0, 1.0, 0.0, 2.88, -0.6, 0.0)
    return g.objeto("pei_botellero", (2.1, 0.6), 2.88, bisel=0.0)


@pieza("pei_tele", "pared")
def _tele():
    """La pantalla de las carreras en un marco blanco achaflanado con remate naranja y dos consolas."""
    g = G(1935)
    w, h, y = 3.4, 1.9, 2.3
    placa_cham(g, -w / 2 - 0.18, w / 2 + 0.18, y - h / 2 - 0.18, y + h / 2 + 0.18, 0.0, -0.1, 0.2, "b_int")
    g.caja(-w / 2 - 0.06, w / 2 + 0.06, y - h / 2 - 0.06, y + h / 2 + 0.06, -0.12, -0.1, "g_int_osc")
    g.caja(-w / 2, w / 2, y - h / 2, y + h / 2, -0.13, -0.12, "pantalla")
    g.caja(-0.8, 0.8, y - h / 2 - 0.16, y - h / 2 - 0.1, -0.12, -0.1, "n_int")
    for s in (-1, 1):
        x = s * (w / 2 + 0.45)
        placa_cham(g, x - 0.22, x + 0.22, y - 0.55, y + 0.35, 0.0, -0.12, 0.05, "g_int")
        pantallita(g, x, y + 0.05, -0.12, 0.3, 0.4)
        botonera(g, x - 0.18, y - 0.45, -0.12, 5)
    g.ancla("tele", 0.0, y, -0.135, w, h)
    return g.objeto("pei_tele", (w + 1.4, 0.34), y + h / 2 + 0.18, bisel=0.0)


@pieza("pei_rotulo", "pared")
def _rotulo():
    """Cartel blanco con una jarra de neon naranja."""
    g = G(1936)
    placa_cham(g, -0.95, 0.95, -0.05, 0.85, 0.0, -0.05, 0.12, "b_int")
    g.caja(-0.85, 0.85, 0.02, 0.78, -0.06, -0.05, "g_int_osc")
    cartel_neon(g, 0.0, 0.0, -0.06, 1.6, 0.75, "neon_naranja", copa=True)
    return g.objeto("pei_rotulo", (1.9, 0.2), 0.85, bisel=0.0)


# ============================================================ lo que hace de fuego

@pieza("pei_terrario", "pared")
def _terrario():
    """TERRARIO de setas luminosas (el «fuego» del exotico): urna de cristal de 2,4 m sobre un mueble
    blanco, con tierra, musgo, setas que brillan en cian y morado y un ciprés pequeño; encima, una consola
    con pantallas y la tira de luz. El rincon de estar mira hacia aqui."""
    g = G(1941)
    a = g.azar
    g.caja(-1.15, 1.15, 0.0, 0.7, -0.95, 0.0, "b_int")
    g.caja(-1.15, 1.15, 0.0, 0.07, -0.97, 0.0, "g_int_osc")
    g.caja(-1.1, 1.1, 0.07, 0.1, -0.97, -0.94, "led_c")
    placa_cham(g, -1.1, 1.1, 0.12, 0.6, -0.95, -0.96, 0.06, "b_int_2")
    # tierra y musgo
    g.caja(-1.1, 1.1, 0.7, 0.85, -0.9, -0.05, "tierra_int")
    for _ in range(14):
        x, z = a.uniform(-1.0, 1.0), a.uniform(-0.8, -0.15)
        g.esfera(x, 0.85, z, a.uniform(0.06, 0.14), a.choice(("verde_int", "turquesa_int")), lados=6, anillos=3, achat=0.5)
    # setas que brillan
    for _ in range(11):
        x, z = a.uniform(-0.95, 0.95), a.uniform(-0.75, -0.2)
        hh = a.uniform(0.12, 0.55)
        r = hh * a.uniform(0.35, 0.6)
        k = a.choice(("brillo_hongo", "brillo_hongo_m"))
        g.cil(x, 0.85, z, r * 0.15, r * 0.12, hh, "b_int", lados=5)
        g.cil(x, 0.85 + hh, z, r, r * 0.3, r * 0.5, k, lados=8)
    # arbolito con musgo
    g.cil(0.6, 0.85, -0.5, 0.05, 0.03, 0.9, "m_int_osc", lados=5)
    g.cil(0.6, 1.7, -0.5, 0.3, 0.2, 0.1, "verde_int", lados=7)
    for k in range(5):
        an = k * 1.25
        g.caja(0.6 + math.cos(an) * 0.22 - 0.01, 0.6 + math.cos(an) * 0.22 + 0.01, 1.4, 1.7, -0.5 + math.sin(an) * 0.22 - 0.01,
               -0.5 + math.sin(an) * 0.22 + 0.01, "brillo_hongo")
    # la urna
    g.caja(-1.1, 1.1, 0.85, 1.95, -0.92, -0.9, "cristal_terra")
    for x in (-1.1, 1.1):
        g.caja(x - 0.03, x + 0.03, 0.7, 2.0, -0.95, -0.03, "g_int")
    g.caja(-1.13, 1.13, 1.95, 2.05, -0.95, 0.0, "b_int")
    g.caja(-1.08, 1.08, 1.94, 1.95, -0.85, -0.1, "led_c")
    # consola encima
    placa_cham(g, -1.0, 1.0, 2.3, 3.2, 0.0, -0.06, 0.12, "g_int")
    pantallita(g, -0.5, 2.75, -0.06, 0.7, 0.6)
    pantallita(g, 0.45, 2.85, -0.06, 0.6, 0.4, "holo_c")
    botonera(g, 0.2, 2.45, -0.06, 8)
    g.ancla("luz", 0.0, 1.3, -1.2, 0.5, 0.95, 1.0, 7.0)
    g.solido(-1.15, 1.15, 0.0, 2.05, -0.95, 0.0)
    return g.objeto("pei_terrario", (2.4, 0.95), 3.6, bisel=0.0)


@pieza("pei_capsula", "pared")
def _capsula():
    """Capsula de laboratorio de la lamina 2: base blanca octogonal con remate naranja, cilindro de
    cristal con un bidon dentro y el suelo encendido, tapa con tubo a la pared y pantallita."""
    g = G(1942)
    z = -0.6
    g.cil(0.0, 0.0, z, 0.6, 0.62, 0.12, "g_int_osc", lados=8)
    g.cil(0.0, 0.12, z, 0.55, 0.58, 0.5, "b_int", lados=8)
    g.cil(0.0, 0.42, z, 0.585, 0.585, 0.08, "n_int", lados=8)
    g.cil(0.0, 0.62, z, 0.42, 0.42, 0.04, "capsula", lados=12)
    g.cil(0.0, 0.62, z, 0.45, 0.45, 1.2, "cristal_cap", lados=12)
    g.cil(0.0, 0.66, z, 0.16, 0.16, 0.45, "b_int", lados=10)
    g.cil(0.0, 0.8, z, 0.165, 0.165, 0.12, "n_int", lados=10)
    g.cil(0.0, 1.82, z, 0.5, 0.48, 0.2, "b_int", lados=8)
    g.cil(0.0, 1.9, z, 0.51, 0.51, 0.06, "n_int", lados=8)
    g.cil(0.0, 2.02, z, 0.15, 0.15, 0.4, "g_int", lados=8)
    g.tubo((0.0, 2.38, z), (0.0, 2.38, 0.0), 0.15, "g_int", lados=8)
    g.caja(-0.12, 0.12, 0.25, 0.4, z - 0.6, z - 0.57, "holo_n")
    g.ancla("luz", 0.0, 0.9, -1.2, 1.0, 0.55, 0.2, 6.0)
    g.solido(-0.6, 0.6, 0.0, 2.0, z - 0.6, 0.0)
    return g.objeto("pei_capsula", (1.3, 1.1), 2.6, bisel=0.0)


@pieza("pei_maceta_cristal", "suelo")
def _maceta_cristal():
    """Maceta de barro con un racimo de cristales morados facetados (lamina 4); hace de leña."""
    g = G(1943)
    a = g.azar
    for (x, s) in ((-0.25, 1.0), (0.28, 0.75)):
        g.cil(x, 0.0, 0.0, 0.16 * s, 0.2 * s, 0.3 * s, "barro_cocido", lados=8)
        g.cil(x, 0.3 * s, 0.0, 0.21 * s, 0.21 * s, 0.04, "barro_cocido", lados=8)
        for k in range(5):
            an = k * 1.3 + a.uniform(-0.2, 0.2)
            hh = a.uniform(0.25, 0.55) * s
            g.tubo((x + math.cos(an) * 0.03, 0.32 * s, math.sin(an) * 0.03),
                   (x + math.cos(an) * 0.12 * s, 0.32 * s + hh, math.sin(an) * 0.12 * s), 0.05 * s, a.choice(("morado_int", "morado_int_osc")), lados=5, r1=0.005)
    g.solido(-0.5, 0.5, 0.0, 0.5, -0.25, 0.25)
    return g.objeto("pei_maceta_cristal", (1.1, 0.55), 0.6, bisel=0.0)


# ============================================================ estar

@pieza("pei_sofa", "suelo", True)
def _p_sofa():
    """Sofa (lamina 1, azul por tinte): el mismo cuerpo grueso del templado."""
    g = G(1951)
    _sofa(g, 2.2)
    return g.objeto("pei_sofa", (2.2, 0.95), 0.95, bisel=0.0)


@pieza("pei_sillon", "suelo", True)
def _p_sillon():
    g = G(1952)
    _sofa(g, 1.05)
    return g.objeto("pei_sillon", (1.05, 0.95), 0.95, bisel=0.0)


@pieza("pei_cojin", "suelo", True)
def _cojin():
    ob = _T["_cojin"]()
    return _renombra(ob, "pei_cojin")


@pieza("pei_mesa_centro", "suelo")
def _mesa_centro():
    """Mesa baja de pedestal (lamina 1): tablero gris de cantos blancos achaflanados sobre una columna."""
    g = G(1954)
    W, D = 1.3, 0.7
    g.caja(-0.3, 0.3, 0.0, 0.05, -0.2, 0.2, "g_int_osc")
    g.cil(0.0, 0.05, 0.0, 0.1, 0.12, 0.33, "b_int", lados=8)
    g.hexa([(-W / 2, 0.38, -D / 2), (W / 2, 0.38, -D / 2), (W / 2, 0.38, D / 2), (-W / 2, 0.38, D / 2),
            (-W / 2 - 0.03, 0.44, -D / 2 - 0.03), (W / 2 + 0.03, 0.44, -D / 2 - 0.03), (W / 2 + 0.03, 0.44, D / 2 + 0.03), (-W / 2 - 0.03, 0.44, D / 2 + 0.03)], "b_int")
    g.caja(-W / 2 + 0.06, W / 2 - 0.06, 0.44, 0.445, -D / 2 + 0.06, D / 2 - 0.06, "g_int")
    for (x, z) in ((-0.4, -0.15), (0.38, 0.14)):
        taza(g, x, 0.445, z, "b_int", 0.5)
    g.solido(-W / 2, W / 2, 0.0, 0.45, -D / 2, D / 2)
    return g.objeto("pei_mesa_centro", (W + 0.06, D + 0.1), 0.55, bisel=0.0)


def _renombra(ob, nuevo):
    viejo = ob.name
    ob.name = nuevo
    ob.data.name = nuevo
    for t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
        if viejo in t:
            t[nuevo] = t.pop(viejo)
    return ob


@pieza("pei_alfombra", "suelo", True)
def _alfombra():
    """Alfombra octogonal lisa con un aro (2,8 x 2 m)."""
    g = G(1955)
    W, D = 2.8, 2.0
    pts = [(-W / 2 + 0.4, -D / 2), (W / 2 - 0.4, -D / 2), (W / 2, -D / 2 + 0.4), (W / 2, D / 2 - 0.4),
           (W / 2 - 0.4, D / 2), (-W / 2 + 0.4, D / 2), (-W / 2, D / 2 - 0.4), (-W / 2, -D / 2 + 0.4)]
    g.poligono(pts[::-1], 0.0, 0.01, "tn_1")
    inn = [(x * 0.82, z * 0.78) for (x, z) in pts]
    g.poligono(inn[::-1], 0.01, 0.013, "tn_3")
    inn2 = [(x * 0.74, z * 0.68) for (x, z) in pts]
    g.poligono(inn2[::-1], 0.013, 0.016, "tn_1")
    return g.objeto("pei_alfombra", (W, D), 0.02, bisel=0.0)


@pieza("pei_alfombra_b", "suelo", True)
def _alfombra_b():
    """Alfombrilla de rayas (2,2 x 1,5 m)."""
    g = G(1956)
    W, D = 2.2, 1.5
    g.caja(-W / 2, W / 2, 0.0, 0.01, -D / 2, D / 2, "tn_1")
    for k in range(5):
        z = -D / 2 + 0.2 + k * (D - 0.4) / 4
        g.caja(-W / 2 + 0.08, W / 2 - 0.08, 0.01, 0.013, z - 0.04, z + 0.04, "tn_osc" if k % 2 else "tn_3")
    return g.objeto("pei_alfombra_b", (W, D), 0.02, bisel=0.0)


# ============================================================ mesas y asientos

@pieza("pei_mesa", "suelo")
def _mesa():
    """Mesa blanca de pedestal (laminas 2 y 4) con tablero gris, vasos y una pantallita."""
    g = G(1961)
    W, D = 1.2, 0.85
    g.cil(0.0, 0.0, 0.0, 0.3, 0.32, 0.05, "g_int_osc", lados=8)
    g.cil(0.0, 0.05, 0.0, 0.08, 0.1, 0.68, "b_int", lados=8)
    g.hexa([(-W / 2, 0.72, -D / 2), (W / 2, 0.72, -D / 2), (W / 2, 0.72, D / 2), (-W / 2, 0.72, D / 2),
            (-W / 2 - 0.02, 0.78, -D / 2 - 0.02), (W / 2 + 0.02, 0.78, -D / 2 - 0.02), (W / 2 + 0.02, 0.78, D / 2 + 0.02), (-W / 2 - 0.02, 0.78, D / 2 + 0.02)], "b_int")
    g.caja(-W / 2 + 0.05, W / 2 - 0.05, 0.78, 0.785, -D / 2 + 0.05, D / 2 - 0.05, "g_int")
    for (x, z) in ((-0.35, -0.2), (0.38, 0.22)):
        taza(g, x, 0.785, z, "b_int", 1.0)
    g.caja(-0.12, 0.12, 0.785, 0.8, -0.08, 0.08, "holo_c")
    g.solido(-W / 2, W / 2, 0.0, 0.8, -D / 2, D / 2)
    return g.objeto("pei_mesa", (W, D), 0.95, bisel=0.0)


@pieza("pei_silla", "suelo")
def _silla():
    """Silla de la lamina 2: armazon blanco de patin y asiento y respaldo NARANJAS."""
    g = G(1962)
    for x in (-0.2, 0.2):
        g.caja(x - 0.025, x + 0.025, 0.0, 0.04, -0.22, 0.22, "b_int")
        g.hexa([(x - 0.025, 0.04, -0.15), (x + 0.025, 0.04, -0.15), (x + 0.025, 0.04, -0.1), (x - 0.025, 0.04, -0.1),
                (x - 0.025, 0.44, -0.05), (x + 0.025, 0.44, -0.05), (x + 0.025, 0.44, 0.0), (x - 0.025, 0.44, 0.0)], "b_int")
    g.caja(-0.23, 0.23, 0.42, 0.46, -0.22, 0.2, "b_int")
    g.caja(-0.21, 0.21, 0.46, 0.52, -0.21, 0.18, "n_int")
    g.hexa([(-0.23, 0.46, 0.17), (0.23, 0.46, 0.17), (0.23, 0.46, 0.22), (-0.23, 0.46, 0.22),
            (-0.23, 0.98, 0.25), (0.23, 0.98, 0.25), (0.23, 0.98, 0.3), (-0.23, 0.98, 0.3)], "b_int")
    g.hexa([(-0.2, 0.5, 0.15), (0.2, 0.5, 0.15), (0.2, 0.5, 0.17), (-0.2, 0.5, 0.17),
            (-0.2, 0.95, 0.23), (0.2, 0.95, 0.23), (0.2, 0.95, 0.25), (-0.2, 0.95, 0.25)], "n_int")
    return g.objeto("pei_silla", (0.46, 0.5), 0.98, bisel=0.0)


@pieza("pei_taburete", "suelo")
def _taburete():
    """Taburete alto: asiento naranja en una columna blanca con aro."""
    g = G(1963)
    g.cil(0.0, 0.0, 0.0, 0.19, 0.2, 0.04, "g_int_osc", lados=8)
    g.cil(0.0, 0.04, 0.0, 0.045, 0.05, 0.7, "b_int", lados=8)
    g.cil(0.0, 0.28, 0.0, 0.16, 0.16, 0.025, "g_int", lados=10)
    g.cil(0.0, 0.72, 0.0, 0.19, 0.2, 0.05, "b_int", lados=10)
    g.cil(0.0, 0.77, 0.0, 0.18, 0.18, 0.03, "n_int", lados=10)
    return g.objeto("pei_taburete", (0.42, 0.42), 0.8, bisel=0.0)


# ============================================================ la tienda

def _mostrador_cuerpo(g, vitrina=False):
    g.hexa([(-1.0, 0.0, -0.55), (1.0, 0.0, -0.55), (1.0, 0.0, 0.0), (-1.0, 0.0, 0.0),
            (-1.0, 0.95, -0.62), (1.0, 0.95, -0.62), (1.0, 0.95, 0.0), (-1.0, 0.95, 0.0)], "b_int")
    g.caja(-1.0, 1.0, 0.0, 0.07, -0.6, 0.0, "g_int_osc")
    g.caja(-1.0, 1.0, 0.07, 0.1, -0.58, -0.55, "led_c")
    if vitrina:
        g.caja(-0.92, 0.92, 0.25, 0.85, -0.63, -0.62, "cristal")
        for (x, k) in ((-0.6, "n_int"), (-0.15, "holo_c"), (0.35, "morado_int"), (0.7, "g_int")):
            g.caja(x - 0.15, x + 0.15, 0.45, 0.6, -0.5, -0.2, k)
        g.caja(-0.95, 0.95, 0.4, 0.45, -0.55, -0.05, "g_int")
    else:
        g.hexa([(-0.9, 0.45, -0.6), (0.9, 0.45, -0.6), (0.9, 0.45, -0.585), (-0.9, 0.45, -0.585),
                (-0.9, 0.6, -0.61), (0.9, 0.6, -0.61), (0.9, 0.6, -0.595), (-0.9, 0.6, -0.595)], "n_int")
    g.hexa([(-1.05, 0.95, -0.7), (1.05, 0.95, -0.7), (1.05, 0.95, 0.04), (-1.05, 0.95, 0.04),
            (-1.05, 1.04, -0.72), (1.05, 1.04, -0.72), (1.05, 1.04, 0.04), (-1.05, 1.04, 0.04)], "g_int")
    g.solido(-1.05, 1.05, 0.0, 1.04, -0.72, 0.04)


@pieza("pei_mostrador", "suelo")
def _mostrador():
    """Mostrador de 2 m con el terminal y una caja de genero."""
    g = G(1971)
    _mostrador_cuerpo(g)
    g.hexa([(-0.85, 1.04, -0.3), (-0.45, 1.04, -0.3), (-0.45, 1.04, 0.0), (-0.85, 1.04, 0.0),
            (-0.85, 1.1, -0.25), (-0.45, 1.1, -0.25), (-0.45, 1.3, 0.0), (-0.85, 1.3, 0.0)], "g_int")
    g.hexa([(-0.82, 1.11, -0.24), (-0.48, 1.11, -0.24), (-0.48, 1.11, -0.235), (-0.82, 1.11, -0.235),
            (-0.82, 1.28, -0.02), (-0.48, 1.28, -0.02), (-0.48, 1.28, -0.015), (-0.82, 1.28, -0.015)], "holo_n")
    caja_madera(g, 0.3, -0.3, y=1.04, l=0.4, k="b_int_2", solido=False)
    return g.objeto("pei_mostrador", (2.1, 0.76), 1.45, bisel=0.0)


@pieza("pei_mostrador_vitrina", "suelo")
def _mostrador_vitrina():
    g = G(1972)
    _mostrador_cuerpo(g, vitrina=True)
    g.cil(0.5, 1.04, -0.3, 0.06, 0.08, 0.08, "g_int", lados=8)
    g.esfera(0.5, 1.15, -0.3, 0.05, "brillo_hongo", lados=6, anillos=3)
    return g.objeto("pei_mostrador_vitrina", (2.1, 0.76), 1.13, bisel=0.0)


def _estanteria(g, genero):
    """Estanteria blanca de 2,1 x 2,4 m con la tira de luz bajo cada balda: CULTIVO (bandejas de plantas
    con luces de colores, lamina 5), REPUESTOS (cajas y piezas) o VIVERES (botes y sacos)."""
    a = g.azar
    for x in (-1.0, 1.0):
        g.caja(x - 0.05, x + 0.05, 0.0, 2.4, -0.45, 0.0, "b_int")
    g.caja(-1.0, 1.0, 0.0, 0.1, -0.45, -0.4, "g_int_osc")
    g.caja(-1.0, 1.0, 0.1, 2.4, -0.02, 0.0, "b_int_2")
    for yb in (0.42, 1.08, 1.74, 2.4):
        g.caja(-1.0, 1.0, yb - 0.05, yb, -0.45, 0.0, "b_int")
        if yb < 2.3:
            k = ("cultivo_m", "cultivo_c", "led_c")[int(yb * 3) % 3] if genero == "cultivo" else "led_c"
            g.caja(-0.95, 0.95, yb + 0.5, yb + 0.52, -0.35, -0.25, k)
        x = -0.92
        while x < 0.75:
            q = a.random()
            if genero == "cultivo":
                g.caja(x, x + 0.5, yb, yb + 0.1, -0.4, -0.08, "g_int")
                g.caja(x + 0.02, x + 0.48, yb + 0.1, yb + 0.11, -0.38, -0.1, "tierra_int")
                kk = a.choice(("morado_int", "turquesa_int", "verde_int"))
                for i in range(4):
                    for j in range(2):
                        an = a.uniform(0, 6.28)
                        px, pz = x + 0.08 + i * 0.11, -0.33 + j * 0.15
                        g.tubo((px, yb + 0.11, pz), (px + math.cos(an) * 0.06, yb + 0.25, pz + math.sin(an) * 0.06), 0.035, kk, lados=3, r1=0.004)
                x += 0.55
            elif genero == "repuestos":
                w = a.uniform(0.25, 0.42)
                g.caja(x, x + w, yb, yb + a.uniform(0.2, 0.4), -0.4, -0.08, a.choice(("b_int_2", "g_int", "n_int", "g_int_osc")))
                if a.random() < 0.4:
                    g.caja(x + 0.05, x + w - 0.05, yb + 0.06, yb + 0.12, -0.405, -0.4, "holo_c")
                x += w + 0.05
            else:
                if q < 0.5:
                    g.cil(x + 0.1, yb, -0.22, 0.09, 0.09, 0.22, "cristal", lados=8)
                    g.cil(x + 0.1, yb + 0.02, -0.22, 0.08, 0.08, 0.15, a.choice(("fruta_r", "fruta_a", "morado_int", "turquesa_int")), lados=8)
                    g.cil(x + 0.1, yb + 0.22, -0.22, 0.07, 0.07, 0.03, "g_int", lados=8)
                    x += 0.23
                else:
                    g.prisma(x, x + 0.35, -0.38, -0.08, yb, yb + 0.3, a.choice(("lona_crema", "b_int_2")), dentro=0.06)
                    x += 0.4
    g.solido(-1.05, 1.05, 0.0, 2.4, -0.45, 0.0)


@pieza("pei_estanteria_cultivo", "pared")
def _est_cul():
    g = G(1973)
    _estanteria(g, "cultivo")
    return g.objeto("pei_estanteria_cultivo", (2.1, 0.45), 2.8, bisel=0.0)


@pieza("pei_estanteria_repuestos", "pared")
def _est_rep():
    g = G(1974)
    _estanteria(g, "repuestos")
    return g.objeto("pei_estanteria_repuestos", (2.1, 0.45), 2.8, bisel=0.0)


@pieza("pei_estanteria_viveres", "pared")
def _est_viv():
    g = G(1975)
    _estanteria(g, "viveres")
    return g.objeto("pei_estanteria_viveres", (2.1, 0.45), 2.8, bisel=0.0)


@pieza("pei_banco_trabajo", "pared")
def _banco_trabajo():
    """Pupitre del laboratorio (lamina 2): mesa blanca con cajonera naranja, teclado, el HOLOGRAMA naranja
    de un plano sobre la mesa, un panel holografico inclinado y el mapa holografico en la pared."""
    g = G(1976)
    g.hexa([(-1.2, 0.85, -0.75), (1.2, 0.85, -0.75), (1.2, 0.85, 0.0), (-1.2, 0.85, 0.0),
            (-1.2, 0.92, -0.75), (1.2, 0.92, -0.75), (1.2, 0.92, 0.0), (-1.2, 0.92, 0.0)], "b_int")
    for x in (-1.15, 1.15):
        g.caja(x - 0.05, x + 0.05, 0.0, 0.85, -0.7, -0.05, "b_int")
    g.caja(-1.05, -0.45, 0.2, 0.85, -0.7, -0.05, "b_int_2")
    for y in (0.3, 0.52):
        g.caja(-1.0, -0.5, y, y + 0.18, -0.72, -0.7, "n_int")
    g.caja(-0.25, 0.25, 0.92, 0.94, -0.6, -0.4, "g_int_osc")
    # holograma de un plano, flotando sobre la mesa
    g.caja(0.3, 1.0, 0.95, 0.955, -0.65, -0.15, "holo_n")
    for k in range(4):
        g.caja(0.38 + k * 0.15, 0.42 + k * 0.15, 0.955, 1.05 + k * 0.03, -0.45, -0.35, "holo_n")
    # panel inclinado
    g.hexa([(-0.4, 0.95, -0.25), (0.2, 0.95, -0.25), (0.2, 0.95, -0.24), (-0.4, 0.95, -0.24),
            (-0.4, 1.6, -0.05), (0.2, 1.6, -0.05), (0.2, 1.6, -0.04), (-0.4, 1.6, -0.04)], "holo_n")
    # mapa holografico en la pared
    g.caja(-0.9, 0.6, 1.25, 2.1, -0.03, -0.02, "g_int_osc")
    g.caja(-0.88, 0.58, 1.27, 2.08, -0.035, -0.03, "holo_n")
    a2 = random.Random(1976)
    for _ in range(6):
        cx, cy = a2.uniform(-0.75, 0.45), a2.uniform(1.4, 1.95)
        pts = [(cx + math.cos(t) * a2.uniform(0.06, 0.16), cy + math.sin(t) * a2.uniform(0.04, 0.12)) for t in (0, 1.2, 2.4, 3.6, 4.8)]
        g.placa(pts, -0.036, -0.04, "n_int_osc")
    g.solido(-1.2, 1.2, 0.0, 0.95, -0.75, 0.0)
    return g.objeto("pei_banco_trabajo", (2.4, 0.75), 2.1, bisel=0.0)


@pieza("pei_aparador", "pared")
def _aparador():
    """Cocinita de la lamina 4: muebles bajos blancos con placa encendida, horno y fregadero, armarios altos
    achaflanados con luz debajo, y una cafetera."""
    g = G(1977)
    g.caja(-1.0, 1.0, 0.0, 0.1, -0.55, -0.05, "g_int_osc")
    g.caja(-1.0, 1.0, 0.1, 0.9, -0.6, 0.0, "b_int")
    placa_cham(g, -0.95, -0.3, 0.15, 0.85, -0.6, -0.61, 0.04, "b_int_2")
    g.caja(-0.88, -0.37, 0.25, 0.65, -0.615, -0.61, "capsula")
    g.caja(-0.88, -0.37, 0.7, 0.75, -0.62, -0.615, "g_int_osc")
    for x in (0.0, 0.6):
        placa_cham(g, x - 0.28, x + 0.28, 0.15, 0.85, -0.6, -0.61, 0.04, "b_int_2")
    g.caja(-1.02, 1.02, 0.9, 0.95, -0.64, 0.0, "g_int")
    for (x, z) in ((-0.8, -0.45), (-0.5, -0.45), (-0.8, -0.2), (-0.5, -0.2)):
        g.cil(x, 0.95, z, 0.09, 0.09, 0.005, "holo_n", lados=10)
    g.caja(0.15, 0.65, 0.92, 0.951, -0.5, -0.15, "g_int_osc")
    g.tubo((0.4, 0.95, -0.08), (0.4, 1.25, -0.08), 0.015, "g_int", lados=5)
    g.tubo((0.4, 1.25, -0.08), (0.4, 1.25, -0.28), 0.015, "g_int", lados=5)
    g.cil(0.85, 0.95, -0.3, 0.08, 0.08, 0.22, "b_int", lados=8)
    g.caja(0.8, 0.9, 1.05, 1.1, -0.39, -0.38, "holo_c")
    g.caja(-1.0, 1.0, 1.75, 2.5, -0.38, 0.0, "b_int")
    for x in (-0.67, 0.0, 0.67):
        placa_cham(g, x - 0.31, x + 0.31, 1.78, 2.47, -0.38, -0.39, 0.05, "b_int_2")
        g.caja(x - 0.015, x + 0.015, 1.83, 1.95, -0.41, -0.39, "g_int_osc")
    g.caja(-0.98, 0.98, 1.74, 1.75, -0.3, -0.2, "led_c")
    g.solido(-1.0, 1.0, 0.0, 0.95, -0.64, 0.0)
    return g.objeto("pei_aparador", (2.04, 0.64), 2.5, bisel=0.0)


@pieza("pei_consola", "pared")
def _consola():
    """Consola de pared de la lamina 1: marco blanco achaflanado, pantalla grande azul y atril de mandos
    con botones de colores."""
    g = G(1978)
    placa_cham(g, -0.55, 0.55, 1.1, 2.25, 0.0, -0.08, 0.1, "b_int")
    pantallita(g, 0.0, 1.8, -0.08, 0.8, 0.6)
    g.hexa([(-0.55, 1.0, -0.05), (0.55, 1.0, -0.05), (0.55, 1.0, -0.45), (-0.55, 1.0, -0.45),
            (-0.55, 1.2, -0.05), (0.55, 1.2, -0.05), (0.55, 1.08, -0.45), (-0.55, 1.08, -0.45)], "b_int_2")
    for i in range(2):
        for j in range(5):
            g.caja(-0.42 + j * 0.17, -0.3 + j * 0.17, 1.12 - i * 0.04, 1.14 - i * 0.04, -0.4 + i * 0.12, -0.32 + i * 0.12,
                   ("boton_r", "boton_a", "boton_v", "holo_c", "g_int")[(i + j) % 5])
    g.caja(-0.45, 0.45, 0.95, 1.0, -0.3, -0.05, "g_int_osc")
    return g.objeto("pei_consola", (1.1, 0.5), 2.25, bisel=0.0)


@pieza("pei_cajas", "suelo")
def _cajas():
    """Contenedores de carga blancos y naranjas apilados (lamina 5)."""
    g = G(1979)
    for (x, y, l, k) in ((-0.32, 0.0, 0.75, "b_int"), (-0.27, 0.75, 0.5, "n_int"), (0.42, 0.0, 0.55, "g_int")):
        g.caja(x - l / 2, x + l / 2, y, y + l * 0.9, -l / 2 * 0.9, l / 2 * 0.9, k)
        g.caja(x - l / 2 - 0.01, x + l / 2 + 0.01, y + l * 0.35, y + l * 0.45, -l / 2 * 0.9 - 0.01, l / 2 * 0.9 + 0.01, "g_int_osc")
    g.solido(-0.7, 0.7, 0.0, 1.1, -0.4, 0.4)
    return g.objeto("pei_cajas", (1.45, 0.85), 1.25, bisel=0.0)


@pieza("pei_barriles", "suelo")
def _barriles():
    """Bidones blancos con cinchos naranjas (lamina 5)."""
    g = G(1980)
    for (x, z) in ((-0.33, 0.0), (0.33, 0.08)):
        g.cil(x, 0.0, z, 0.3, 0.3, 0.9, "b_int", lados=10)
        for y in (0.2, 0.7):
            g.cil(x, y, z, 0.31, 0.31, 0.06, "n_int", lados=10)
        g.cil(x, 0.9, z, 0.22, 0.22, 0.03, "g_int", lados=10)
    g.solido(-0.65, 0.65, 0.0, 0.9, -0.35, 0.4)
    return g.objeto("pei_barriles", (1.3, 0.75), 0.95, bisel=0.0)


@pieza("pei_planta", "suelo")
def _planta():
    """Planta alienigena en maceta (lamina 4): tallos con hojas MORADAS facetadas y un capullo turquesa."""
    g = G(1981)
    a = g.azar
    g.cil(0.0, 0.0, 0.0, 0.2, 0.25, 0.42, "barro_cocido", lados=8)
    g.cil(0.0, 0.42, 0.0, 0.27, 0.27, 0.05, "barro_cocido", lados=8)
    g.cil(0.0, 0.43, 0.0, 0.23, 0.23, 0.03, "tierra_int", lados=8)
    for k in range(7):
        an = k * 0.9 + a.uniform(-0.2, 0.2)
        alto = a.uniform(0.4, 0.9)
        px, pz = math.cos(an) * a.uniform(0.15, 0.3), math.sin(an) * a.uniform(0.15, 0.3)
        g.tubo((0.0, 0.45, 0.0), (px, 0.45 + alto, pz), 0.02, "morado_int_osc", lados=4)
        g.esfera(px, 0.45 + alto, pz, a.uniform(0.12, 0.2), a.choice(("morado_int", "morado_int_osc")), lados=5, anillos=3, achat=0.45)
    g.esfera(0.05, 1.45, 0.0, 0.12, "turquesa_int", lados=6, anillos=3, achat=0.8)
    g.solido(-0.25, 0.25, 0.0, 0.5, -0.25, 0.25)
    return g.objeto("pei_planta", (0.6, 0.6), 1.5, bisel=0.0)


# ============================================================ en las paredes

@pieza("pei_cuadro", "pared")
def _cuadro():
    """Pantalla de pared con datos (sustituye al cuadro): marco blanco, pantalla azul con graficas."""
    g = G(1982)
    w, h = 1.4, 0.75
    placa_cham(g, -w / 2 - 0.06, w / 2 + 0.06, -h / 2 - 0.06, h / 2 + 0.06, 0.0, -0.05, 0.08, "b_int")
    g.caja(-w / 2, w / 2, -h / 2, h / 2, -0.055, -0.05, "pantalla")
    a = g.azar
    for i in range(6):
        hh = a.uniform(0.1, 0.5)
        g.caja(-0.6 + i * 0.12, -0.53 + i * 0.12, -h / 2 + 0.08, -h / 2 + 0.08 + hh, -0.058, -0.055, "holo_c")
    g.caja(0.15, 0.6, 0.1, 0.3, -0.058, -0.055, "holo_n")
    return g.objeto("pei_cuadro", (w + 0.1, 0.07), h + 0.1, bisel=0.0)


@pieza("pei_cuadro_b", "pared")
def _cuadro_b():
    """Panel de control vertical (laminas 1 y 3): pantallita, dos diales y botonera."""
    g = G(1983)
    w, h = 0.9, 1.1
    placa_cham(g, -w / 2, w / 2, -h / 2, h / 2, 0.0, -0.06, 0.08, "g_int")
    pantallita(g, 0.0, 0.25, -0.06, 0.6, 0.35)
    for x in (-0.2, 0.2):
        g.cil(x, -0.1, -0.06, 0.1, 0.1, 0.0, "g_int_osc", lados=12)
        g.p
        g.caja(x - 0.08, x + 0.08, -0.12, -0.08, -0.07, -0.06, "holo_c")
    botonera(g, -0.3, -0.42, -0.06, 8)
    return g.objeto("pei_cuadro_b", (w + 0.1, 0.07), h + 0.1, bisel=0.0)


@pieza("pei_mapa", "pared")
def _mapa():
    """Mapa holografico naranja del sistema (lamina 2), 1,3 x 0,85."""
    g = G(1984)
    a = g.azar
    w, h = 1.3, 0.85
    g.caja(-w / 2 - 0.03, w / 2 + 0.03, -h / 2 - 0.03, h / 2 + 0.03, -0.02, 0.0, "g_int_osc")
    g.caja(-w / 2, w / 2, -h / 2, h / 2, -0.025, -0.02, "holo_n")
    for _ in range(7):
        cx, cy = a.uniform(-0.5, 0.5), a.uniform(-0.3, 0.3)
        pts = [(cx + math.cos(t) * a.uniform(0.05, 0.14), cy + math.sin(t) * a.uniform(0.04, 0.1)) for t in (0, 1.25, 2.5, 3.75, 5.0)]
        g.placa(pts, -0.026, -0.029, "n_int_osc")
    return g.objeto("pei_mapa", (w, 0.03), h, bisel=0.0)


@pieza("pei_balda", "pared")
def _balda():
    """Balda blanca con una planta morada, libros y una taza (lamina 4)."""
    g = G(1985)
    a = g.azar
    g.caja(-0.6, 0.6, -0.04, 0.0, -0.28, 0.0, "b_int")
    g.cil(-0.35, 0.0, -0.14, 0.07, 0.09, 0.14, "barro_cocido", lados=8)
    for k in range(5):
        an = k * 1.25
        g.tubo((-0.35, 0.14, -0.14), (-0.35 + math.cos(an) * 0.1, 0.32, -0.14 + math.sin(an) * 0.1), 0.012, "morado_int_osc", lados=3)
        g.esfera(-0.35 + math.cos(an) * 0.1, 0.32, -0.14 + math.sin(an) * 0.1, 0.07, "morado_int", lados=5, anillos=3, achat=0.5)
    for i in range(4):
        g.caja(0.05 + i * 0.07, 0.11 + i * 0.07, 0.0, a.uniform(0.18, 0.26), -0.24, -0.06, a.choice(("n_int", "g_int", "azul_int", "b_int_2")))
    taza(g, 0.45, 0.0, -0.14, "b_int", 0.5)
    return g.objeto("pei_balda", (1.2, 0.28), 0.6, bisel=0.0)


@pieza("pei_aplique", "pared")
def _aplique():
    """Aplique de capsula de la lamina 3: cilindro de luz calida con una banda gris."""
    g = G(1986)
    g.caja(-0.08, 0.08, -0.16, 0.16, -0.03, 0.0, "g_int")
    g.cil(0.0, -0.15, -0.12, 0.085, 0.085, 0.3, "led_c", lados=10)
    g.cil(0.0, -0.03, -0.12, 0.09, 0.09, 0.08, "g_int_osc", lados=10)
    g.ancla("luz", 0.0, 0.0, -0.45, 1.0, 0.75, 0.45, 5.5)
    return g.objeto("pei_aplique", (0.2, 0.27), 0.32, bisel=0.0)


# ============================================================ del techo

@pieza("pei_lampara", "techo")
def _lampara():
    """Lampara colgante de cupula blanca con el aro de luz calida."""
    g = G(1991)
    y = -1.05
    g.cil(0.0, -0.04, 0.0, 0.07, 0.07, 0.04, "g_int", lados=8)
    g.tubo((0.0, -0.04, 0.0), (0.0, y + 0.22, 0.0), 0.008, "g_int_osc", lados=4)
    g.cil(0.0, y, 0.0, 0.17, 0.05, 0.22, "b_int", lados=12)
    g.cil(0.0, y - 0.01, 0.0, 0.15, 0.15, 0.012, "led_c", lados=12)
    g.ancla("luz", 0.0, y - 0.1, 0.0, 1.0, 0.78, 0.48, 8.0)
    return g.objeto("pei_lampara", (0.36, 0.36), 1.2, bisel=0.0)


@pieza("pei_foco", "techo")
def _foco():
    """Plafon cuadrado con marco naranja (lamina 2)."""
    g = G(1992)
    g.caja(-0.16, 0.16, -0.04, 0.0, -0.16, 0.16, "n_int")
    g.caja(-0.12, 0.12, -0.045, -0.04, -0.12, 0.12, "led_c")
    g.ancla("luz", 0.0, -0.4, 0.0, 1.0, 0.85, 0.65, 6.0)
    return g.objeto("pei_foco", (0.32, 0.32), 0.04, bisel=0.0)


# ============================================================ catalogo y exportacion

def construye_interior(solo=None):
    for o in list(bpy.data.objects):
        if o.name.split(".")[0].startswith("pei_") and (not solo or o.name.split(".")[0] in solo):
            bpy.data.objects.remove(o, do_unlink=True)
    for o in list(bpy.data.objects):
        if o.name.startswith("pti_cojin"):
            bpy.data.objects.remove(o, do_unlink=True)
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
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
    except Exception:
        viejo = {}
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k.startswith("pei_")})
    ant = viejo.get("interior", {})
    eng = dict(ant.get("enganche", {}))
    eng.update(ENGANCHE)
    ten = set(ant.get("tenibles", [])) - set(ENGANCHE) | set(TEÑIBLES)
    viejo["interior"] = {"enganche": eng, "tenibles": sorted(ten), "suelo": SUELO}
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(viejo, f, indent=0)
    return res


if not _solo:
    _arg = sys.argv[sys.argv.index("--") + 1] if "--" in sys.argv and len(sys.argv) > sys.argv.index("--") + 1 else ""
    for nombre, kb, caras in genera_interior([s for s in _arg.split(",") if s] or None):
        print("[INTERIOR E] %-30s %4d KB  %5d caras" % (nombre, kb, caras))
