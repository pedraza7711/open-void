# KIT DE LAS TERMINALES DE PASAJEROS: las piezas con que server/terminales.js monta, de una semilla,
# cada terminal de viajeros de un planeta (docs/pasajeros_fase6 y las seis laminas del usuario del
# 03/11/2026). Mismo sistema que los pueblos (tools/blender_pueblo_kit.py y los de nieve, templado,
# exotico y mar, de los que se hereda todo: G, objeto_blando, _une_materiales, exporta, los modulos
# blancos y naranjas, la plataforma del mar, pasarelas, barandas, barcos, farolas...), con prefijo
# tp_ y su propia carpeta:
#   client/assets/terminal/tp_<pieza>.glb  +  kit.json  (copia en server/terminal_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_terminal_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()            # o ns["genera_solo"](["tp_sala_a", ...]) / ns["construye_todo"](["..."])
#
# COORDENADAS: las de los otros kits. Ejes de GODOT (x, y arriba, z), metros, FRENTE de cada pieza a -Z,
# origen en el centro de la huella a ras del suelo.
#
# EL ESTILO (laminas del 03/11/2026): una estacion de autobuses del espacio, low-poly limpia y luminosa.
# En medio, la PLATAFORMA DE ATERRIZAJE (octogonal o redonda, alzada medio metro, asfalto gris con el
# circulo y la H blancos, canto blanco con la franja NARANJA, focos verdes y blancos y rampas con
# barandilla naranja). Alrededor, un anillo de LOSAS HEXAGONALES (grises, blancas o arena, con juntas
# oscuras y alguna naranja) y en el borde los EDIFICIOS: salas de espera de cristal con filas de
# asientos naranjas dentro, la taquilla con el cartel de SALIDAS verde, un vestibulo grande de dos
# alturas, domos de cristal con el anillo cian, marquesinas con bancos; y en las losas, bancos de
# madera, maquinas de billetes naranjas, paneles de salidas y hologramas, papeleras verdes, jardineras
# con arboles. Autobuses aparcados, robots de servicio. En el mar, todo sobre las islas del kit pm_.
#
# ANCLAS: las de los otros kits (luz, baliza, terminal, mira, puerta, cable) y dos nuevas:
#   pantalla  x, y, z, ancho, alto, lado   un cartel de salidas que el cliente rellena con el tablon
#                                          (frente -Z de la pieza girado `lado` cuartos)
#   sentado   x, y, z, giro               un sitio donde puede sentarse alguien (la cadera, mirando -Z
#                                          girado `giro` rad) para la gente que espera

import bpy
import json
import math
import os
import random
from mathutils import Vector

_M = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_mar_kit.py", encoding="utf-8").read(), _M)
_E = _M["_E"]
_T = _M["_T"]
_D = _M["_D"]
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
rect_redondo = _T["rect_redondo"]
placa_solar = _T["placa_solar"]
contorno = _M["contorno"]
anillo = _M["anillo"]
escala = _M["escala"]
caja_rot = _M["caja_rot"]
rot2 = _M["rot2"]
bloque = _M["bloque"]
cornisa = _M["cornisa"]
ventana_m = _M["ventana_m"]
puerta_m = _M["puerta_m"]
aire = _M["aire"]
antena = _M["antena"]
azotea = _M["azotea"]
rotulo = _M["rotulo"]

SALIDA = r"E:\naves mmo\client\assets\terminal"
SERVIDOR = r"E:\naves mmo\server\terminal_kit.json"
os.makedirs(SALIDA, exist_ok=True)
_D["SALIDA"] = SALIDA

PI = math.pi

MT.update({
    # --- losas y suelos
    "losa_gris": material("tp_losa_gris", (0.62, 0.63, 0.64), 0.85),
    "losa_gris_osc": material("tp_losa_gris_osc", (0.46, 0.47, 0.49), 0.85),
    "losa_blanca": material("tp_losa_blanca", (0.86, 0.85, 0.82), 0.8),
    "losa_arena": material("tp_losa_arena", (0.88, 0.80, 0.64), 0.85),
    "junta": material("tp_junta", (0.20, 0.21, 0.23), 0.9),
    "asfalto": material("tp_asfalto", (0.25, 0.25, 0.26), 0.9),
    "asfalto_claro": material("tp_asfalto_claro", (0.33, 0.33, 0.34), 0.9),
    # --- asientos y madera
    "asiento_n": material("tp_asiento_n", (0.92, 0.46, 0.10), 0.6),
    "asiento_n_osc": material("tp_asiento_n_osc", (0.62, 0.28, 0.06), 0.65),
    "madera_b": material("tp_madera_b", (0.62, 0.38, 0.20), 0.85),
    "madera_b_osc": material("tp_madera_b_osc", (0.40, 0.24, 0.13), 0.9),
    "metal_b": material("tp_metal_b", (0.36, 0.37, 0.40), 0.5),
    "verde_pap": material("tp_verde_pap", (0.20, 0.52, 0.30), 0.7),
    # --- el naranja de las laminas (el del mar, con el desgaste y la luz, salia salmon en el juego)
    "naranja_m": material("tp_naranja_m", (0.98, 0.42, 0.02), 0.5),
    # --- vehiculos y robots
    "bus_blanco": material("tp_bus_blanco", (0.88, 0.88, 0.86), 0.45),
    "bus_gris": material("tp_bus_gris", (0.52, 0.55, 0.60), 0.45),
    "robot_blanco": material("tp_robot_blanco", (0.82, 0.84, 0.86), 0.4),
    "robot_azul": material("tp_robot_azul", (0.42, 0.62, 0.78), 0.45),
    "robot_gris": material("tp_robot_gris", (0.40, 0.42, 0.46), 0.5),
    # --- naturaleza
    "cactus": material("tp_cactus", (0.30, 0.52, 0.24), 0.85),
    "cactus_osc": material("tp_cactus_osc", (0.20, 0.38, 0.17), 0.9),
    "copa": material("tp_copa", (0.34, 0.58, 0.22), 0.85),
    "copa_osc": material("tp_copa_osc", (0.22, 0.44, 0.16), 0.9),
    "copa_clara": material("tp_copa_clara", (0.48, 0.68, 0.26), 0.85),
    "tronco_b": material("tp_tronco_b", (0.36, 0.24, 0.15), 0.9),
    "hierba": material("tp_hierba", (0.40, 0.62, 0.20), 0.95),
    "tierra_b": material("tp_tierra_b", (0.36, 0.26, 0.18), 0.95),
    # --- lo que brilla y lo transparente (aparte)
    "cristal_tp": material("tp_cristal", (0.62, 0.82, 0.90), 0.05, 0.0, (0.35, 0.55, 0.62), 0.25, 0.45),
    "cristal_domo": material("tp_cristal_domo", (0.70, 0.88, 0.95), 0.03, 0.0, (0.40, 0.65, 0.72), 0.2, 0.32),
    "holo": material("tp_holo", (0.45, 0.90, 1.0), 0.2, 0.0, (0.30, 0.85, 1.0), 1.4, 0.45),
    "pantalla_v": material("tp_pantalla_v", (0.04, 0.16, 0.06), 0.3, 0.0, (0.20, 0.80, 0.28), 0.55),
    "pantalla_n": material("tp_pantalla_n", (0.05, 0.06, 0.07), 0.3),
    "anillo_cian": material("tp_anillo_cian", (0.35, 0.95, 1.0), 0.3, 0.0, (0.25, 0.90, 1.0), 3.0),
    "foco_verde": material("tp_foco_verde", (0.45, 1.0, 0.55), 0.3, 0.0, (0.35, 1.0, 0.45), 4.0),
    "foco_blanco": material("tp_foco_blanco", (1.0, 1.0, 0.95), 0.3, 0.0, (1.0, 0.98, 0.9), 4.0),
    "faro_bus": material("tp_faro_bus", (1.0, 0.95, 0.80), 0.3, 0.0, (1.0, 0.92, 0.75), 3.0),
    "ojo_robot": material("tp_ojo_robot", (0.40, 1.0, 0.50), 0.3, 0.0, (0.30, 1.0, 0.40), 3.0),
})

UNIDOS.update({
    "losa_gris": (0.8, 0.25), "losa_gris_osc": (0.85, 0.25), "losa_blanca": (0.74, 0.2), "losa_arena": (0.78, 0.25),
    "junta": (1.0, 0.1), "asfalto": (0.95, 0.3), "asfalto_claro": (0.92, 0.3),
    "asiento_n": (0.8, 0.1), "asiento_n_osc": (0.85, 0.1), "madera_b": (0.85, 0.2), "madera_b_osc": (0.9, 0.2),
    "metal_b": (0.9, 0.15), "verde_pap": (0.85, 0.15),
    "bus_blanco": (0.74, 0.15), "bus_gris": (0.85, 0.15), "robot_blanco": (0.76, 0.05), "robot_azul": (0.82, 0.05),
    "robot_gris": (0.9, 0.05), "naranja_m": (0.95, 0.1),
    "cactus": (0.85, 0.0), "cactus_osc": (0.9, 0.0), "copa": (0.85, 0.0), "copa_osc": (0.9, 0.0), "copa_clara": (0.82, 0.0),
    "tronco_b": (0.9, 0.1), "hierba": (0.85, 0.0), "tierra_b": (0.9, 0.0),
})
_D["ADOBE"] = {"casco_m", "bus_blanco", "bus_gris", "robot_blanco"}
_D["MAT_UNIDO"] = material("tp_unido", (1.0, 1.0, 1.0), 0.8)

COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
for _t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
    _t.clear()

ALZA_PAD = 0.3           # lo que sube la plataforma sobre las losas (server/terminales.js ALZA_PAD)
R_PAD = 22.0             # radio al vertice de la plataforma (server/terminales.js R_PAD)
R_LOSA = 6.0             # radio al vertice de una losa hexagonal (server/terminales.js R_LOSA)
ALTO_LOSA = 0.22         # la cara de arriba de las losas (server/terminales.js ALTO_LOSA)


# ============================================================ suelos

def pad(nombre, lados, semilla):
    """La plataforma de aterrizaje (laminas 1-6): canto blanco con la franja naranja y su zocalo
    gris, alzada ALZA_PAD; asfalto, el circulo blanco grande, la H, flechas, quemaduras de tobera y
    la corona de focos verdes y blancos en el borde. Con 8 lados, octogonal; con muchos, redonda.
    Dos huecos en el canto (+X y -X) para las rampas."""
    g = G(semilla)
    a = g.azar
    R = R_PAD
    h = ALZA_PAD
    cos_l = math.cos(PI / lados)
    ap = R * cos_l
    f = lambda d: (ap + d) / ap
    c0 = contorno(lados, R, PI / lados if lados == 8 else 0.0)
    g.poligono(escala(c0, f(0.05)), -0.3, 0.12, "gris_m_osc")
    g.poligono(escala(c0, f(0.0)), 0.12, h - 0.12, "casco_m")
    g.poligono(escala(c0, f(0.03)), h * 0.42, h * 0.62, "naranja_m")
    anillo(g, escala(c0, f(0.0)), escala(c0, f(-0.55)), h - 0.12, h + 0.05, "casco_m")
    g.poligono(escala(c0, f(-0.55)), h - 0.2, h, "asfalto")
    anillo(g, escala(c0, f(-0.75)), escala(c0, f(-1.0)), h, h + 0.012, "naranja_m")
    circ = lambda r, m=64: contorno(m, r)
    anillo(g, circ(14.6), circ(14.0), h, h + 0.016, "linea_blanca")
    anillo(g, circ(5.2, 40), circ(4.8, 40), h, h + 0.016, "linea_blanca")
    for (x0, x1, z0, z1) in ((-2.2, -1.5, -2.6, 2.6), (1.5, 2.2, -2.6, 2.6), (-1.5, 1.5, -0.32, 0.32)):
        g.poligono([(x0, z0), (x1, z0), (x1, z1), (x0, z1)], h, h + 0.018, "linea_blanca")
    # las marcas amarillas de aproximacion (laminas 3 y 6): dos rayas hacia las rampas
    for s in (-1, 1):
        g.poligono([(s * 6.5, -0.25), (s * 11.5, -0.25), (s * 11.5, 0.25), (s * 6.5, 0.25)], h, h + 0.016, "amarillo_m")
    for _ in range(6):
        t, rr = a.uniform(0, 2 * PI), a.uniform(6.0, 12.0)
        cx, cz = math.cos(t) * rr, math.sin(t) * rr
        m = a.randint(8, 11)
        g.poligono([(cx + math.cos(2 * PI * j / m) * a.uniform(0.8, 1.6), cz + math.sin(2 * PI * j / m) * a.uniform(0.8, 1.6)) for j in range(m)],
                   h + 0.004, h + 0.008, "asfalto_claro")
    # focos del borde: verdes y blancos alternos (los de las laminas)
    nf = 16 if lados == 8 else 20
    for j in range(nf):
        t = 2 * PI * (j + 0.5) / nf
        rr = ap - 0.9 if lados == 8 else R - 0.9
        x, z = math.cos(t) * rr, math.sin(t) * rr
        if abs(z) < 2.6:
            continue
        g.cil(x, h, z, 0.2, 0.18, 0.07, "gris_m_osc", lados=8)
        g.cil(x, h + 0.07, z, 0.12, 0.1, 0.05, "foco_verde" if j % 2 else "foco_blanco", lados=8)
        if j % 2 == 0:
            g.ancla("baliza", x, h + 0.3, z)
    # bajada del canto hacia las rampas: huecos en +X y -X (el generador pone las rampas ahi)
    for s in (-1, 1):
        g.caja(s * (ap - 0.6) - 0.6, s * (ap - 0.6) + 0.6, h - 0.02, h + 0.01, -1.6, 1.6, "asfalto")
    # colision: la cara de arriba la da el allanado; el costado, una caja por cuarto
    for k in range(4):
        an = k * PI / 4
        w = 2 * ap * 0.98
        c, s = abs(math.cos(an)), abs(math.sin(an))
        g.solido(-w / 2 * 0.72, w / 2 * 0.72, 0.0, h, -w / 2 * 0.72, w / 2 * 0.72)
    g.ancla("terminal_pista", 0.0, h, 0.0)
    return g.objeto(nombre, (2 * R + 0.4, 2 * R + 0.4), h + 0.3, bisel=0.0)


def losa_hex(nombre, k, semilla, borde="naranja_m", juntas=True):
    """Losa hexagonal del paseo (laminas 2-6): un vertice en +X, cara de arriba a ALTO_LOSA, canto
    con la franja de color, junta oscura alrededor y, dentro, un dibujo de juntas (hexagono interior
    y radios, como en las laminas 2 y 3)."""
    g = G(semilla)
    R = R_LOSA
    c0 = contorno(6, R)
    ap = R * math.cos(PI / 6)
    f = lambda d: (ap + d) / ap
    g.poligono(escala(c0, f(0.0)), -0.3, ALTO_LOSA - 0.08, "gris_m_osc")
    g.poligono(escala(c0, f(-0.02)), ALTO_LOSA - 0.12, ALTO_LOSA - 0.02, borde)
    g.poligono(escala(c0, f(-0.14)), ALTO_LOSA - 0.05, ALTO_LOSA, k)
    if juntas:
        # (las juntas, 2 mm por encima de la cara: si tocan sus vertices, remove_doubles las suelda,
        # recalc_face_normals le da la vuelta a la cara de arriba y el bisel la tapa de adobe: salia salmon)
        J0, J1 = ALTO_LOSA + 0.002, ALTO_LOSA + 0.006
        anillo(g, escala(c0, f(-0.15)), escala(c0, f(-0.24)), J0, J1, "junta")
        ci = contorno(6, R * 0.48)
        anillo(g, ci, escala(ci, 0.97), J0, J1, "junta")
        for j in range(6):
            x0, z0 = ci[j]
            x1, z1 = c0[j][0] * 0.95, c0[j][1] * 0.95
            ang = math.atan2(z1 - z0, x1 - x0)
            L = math.hypot(x1 - x0, z1 - z0)
            caja_rot(g, (x0 + x1) / 2, (z0 + z1) / 2, ang, L, 0.07, J0, J1, "junta")
    return g.objeto(nombre, (2 * R, 2 * ap), ALTO_LOSA, bisel=0.0)


def losa_jardin(nombre, semilla, arena=False):
    """Losa hexagonal con un parterre en medio (laminas 5 y 6): bordillo blanco, tierra o arena y
    hierba; el arbol o los cactus los pone el generador encima."""
    g = G(semilla)
    a = g.azar
    R = R_LOSA
    c0 = contorno(6, R)
    ap = R * math.cos(PI / 6)
    f = lambda d: (ap + d) / ap
    g.poligono(escala(c0, f(0.0)), -0.3, ALTO_LOSA - 0.08, "gris_m_osc")
    g.poligono(escala(c0, f(-0.14)), ALTO_LOSA - 0.05, ALTO_LOSA, "losa_gris")
    anillo(g, escala(c0, f(-1.1)), escala(c0, f(-1.45)), ALTO_LOSA, ALTO_LOSA + 0.35, "casco_m")
    g.poligono(escala(c0, f(-1.45)), ALTO_LOSA, ALTO_LOSA + 0.28, "losa_arena" if arena else "hierba")
    for _ in range(14 if not arena else 6):
        t = a.uniform(0, 2 * PI)
        rr = a.uniform(0.8, ap - 2.0)
        x, z = math.cos(t) * rr, math.sin(t) * rr
        if arena:
            g.esfera(x, ALTO_LOSA + 0.3, z, a.uniform(0.12, 0.25), "roca_m", lados=6, anillos=3, achat=0.6)
        else:
            for _k in range(3):
                g.tubo((x, ALTO_LOSA + 0.28, z), (x + a.uniform(-0.1, 0.1), ALTO_LOSA + a.uniform(0.5, 0.75), z + a.uniform(-0.1, 0.1)),
                       0.03, "copa_clara", lados=3, r1=0.0)
    g.solido(-ap + 1.3, ap - 1.3, 0.0, ALTO_LOSA + 0.35, -ap + 1.3, ap - 1.3)
    return g.objeto(nombre, (2 * R, 2 * ap), ALTO_LOSA + 0.4, bisel=0.0)


def rampa(nombre, semilla):
    """Rampa de la losa a la plataforma (lamina 3): 6 m a lo largo de -Z subiendo ALZA_PAD, con el
    suelo rayado y barandillas naranjas a los dos lados."""
    g = G(semilla)
    L, W = 6.0, 3.4
    y0, y1 = ALTO_LOSA, ALTO_LOSA + ALZA_PAD
    # sube hacia -Z (la plataforma queda delante)
    g.hexa([(-W / 2, -0.2, L / 2), (W / 2, -0.2, L / 2), (W / 2, -0.2, -L / 2), (-W / 2, -0.2, -L / 2),
            (-W / 2, y0, L / 2), (W / 2, y0, L / 2), (W / 2, y1, -L / 2), (-W / 2, y1, -L / 2)], "asfalto")
    for k in range(9):
        z = L / 2 - 0.35 - k * 0.66
        y = y0 + (y1 - y0) * (L / 2 - z) / L
        g.caja(-W / 2 + 0.25, W / 2 - 0.25, y, y + 0.015, z - 0.12, z + 0.12, "gris_m")
    for s in (-1, 1):
        x = s * (W / 2 - 0.05)
        g.hexa([(x - 0.12, -0.2, L / 2), (x + 0.12, -0.2, L / 2), (x + 0.12, -0.2, -L / 2), (x - 0.12, -0.2, -L / 2),
                (x - 0.12, y0 + 0.1, L / 2), (x + 0.12, y0 + 0.1, L / 2), (x + 0.12, y1 + 0.1, -L / 2), (x - 0.12, y1 + 0.1, -L / 2)], "casco_m")
        for t in (0.08, 0.5, 0.92):
            z = L / 2 - t * L
            y = y0 + (y1 - y0) * t
            g.cil(x, y, z, 0.05, 0.05, 1.0, "casco_m", lados=6)
        g.tubo((x, y0 + 1.0, L / 2 - 0.08 * L), (x, y1 + 1.0, -L / 2 + 0.08 * L), 0.06, "naranja_m", lados=6)
        g.tubo((x, y0 + 0.55, L / 2 - 0.08 * L), (x, y1 + 0.55, -L / 2 + 0.08 * L), 0.035, "casco_m", lados=5)
        g.solido(x - 0.08, x + 0.08, y0, y1 + 1.0, -L / 2, L / 2)
    return g.objeto(nombre, (W, L), y1 + 1.1, bisel=0.0)


# ============================================================ edificios

def asiento_fila(g, x, y, z, n, lado=0, paso=0.62, color="asiento_n"):
    """Fila de asientos de sala de espera (laminas 2, 4, 5): bancada de metal y n sillas de
    plastico naranja con respaldo, mirando a -Z (girada `lado` cuartos)."""
    g.push(x, y, z, lado)
    L = n * paso
    g.caja(-L / 2, L / 2, 0.36, 0.42, -0.05, 0.05, "metal_b")
    for s in (-1, 1):
        g.caja(s * (L / 2 - 0.15) - 0.03, s * (L / 2 - 0.15) + 0.03, 0.0, 0.4, -0.2, 0.2, "metal_b")
    for i in range(n):
        xx = -L / 2 + paso * (i + 0.5)
        g.caja(xx - paso * 0.44, xx + paso * 0.44, 0.42, 0.48, -0.24, 0.2, color)
        g.hexa([(xx - paso * 0.44, 0.48, 0.16), (xx + paso * 0.44, 0.48, 0.16), (xx + paso * 0.44, 0.48, 0.24), (xx - paso * 0.44, 0.48, 0.24),
                (xx - paso * 0.42, 0.92, 0.26), (xx + paso * 0.42, 0.92, 0.26), (xx + paso * 0.42, 0.92, 0.33), (xx - paso * 0.42, 0.92, 0.33)], color)
    g.pop()


def cartel_salidas(g, x, y, zw, w, h, lado=0):
    """Cartel de SALIDAS (laminas 2-6): caja gris oscura con la pantalla verde; el cliente escribe
    encima los destinos de verdad (ancla pantalla)."""
    g.caja(x - w / 2 - 0.1, x + w / 2 + 0.1, y - h / 2 - 0.1, y + h / 2 + 0.1, zw - 0.16, zw, "gris_m_osc")
    g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, zw - 0.18, zw - 0.16, "pantalla_v")
    g.ancla("pantalla", x, y, zw - 0.19, w, h, lado)


def marco_naranja(g, x0, x1, y0, y1, zw, grueso=0.18):
    """El marco naranja de los ventanales y las puertas (todas las laminas)."""
    g.caja(x0 - grueso, x1 + grueso, y1, y1 + grueso, zw - 0.14, zw + 0.02, "naranja_m")
    g.caja(x0 - grueso, x1 + grueso, y0 - grueso, y0, zw - 0.14, zw + 0.02, "naranja_m")
    for x in (x0 - grueso / 2, x1 + grueso / 2):
        g.caja(x - grueso / 2, x + grueso / 2, y0, y1, zw - 0.14, zw + 0.02, "naranja_m")


def lucernarios(g, x0, x1, z0, z1, y, n):
    """Lucernarios de la cubierta (laminas 2-4): marco blanco y cristal azul."""
    L = (x1 - x0) / n
    for i in range(n):
        xa = x0 + i * L + 0.4
        xb = xa + L - 0.8
        g.caja(xa - 0.12, xb + 0.12, y, y + 0.22, z0 - 0.12, z1 + 0.12, "casco_m")
        g.caja(xa, xb, y + 0.22, y + 0.26, z0, z1, "vidrio_m")


def sala_espera(nombre, semilla, L=10.0, W=6.0, puertas=(0.0,), hueco_frente=True):
    """Sala de espera (laminas 2, 4, 5): caja blanca de esquinas redondas con la franja naranja, la
    fachada -Z de CRISTAL con montantes y marco naranja, dentro FILAS DE ASIENTOS NARANJAS, el cartel
    de salidas sobre la puerta y lucernarios. Las puertas, en `puertas` (x)."""
    g = G(semilla)
    a = g.azar
    H = 4.0
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    # el casco: tres paredes y la cubierta (el frente es de cristal)
    g.poligono(rect_redondo(0, 0, L, W, 0.6), 0.0, 0.25, "gris_m_osc")
    g.caja(x0, x1, 0.0, 0.12, z0, z1, "losa_blanca")
    g.caja(x0, x0 + 0.35, 0.0, H, z0, z1, "casco_m", solido=True)
    g.caja(x1 - 0.35, x1, 0.0, H, z0, z1, "casco_m", solido=True)
    g.caja(x0, x1, 0.0, H, z1 - 0.35, z1, "casco_m", solido=True)
    g.poligono(rect_redondo(0, 0, L + 0.1, W + 0.1, 0.65), H - 0.1, H + 0.55, "casco_m")
    g.poligono(rect_redondo(0, 0, L + 0.16, W + 0.16, 0.68), H - 0.75, H - 0.45, "naranja_m")
    g.solido(x0, x1, H - 0.1, H + 0.55, z0, z1)
    # pilastras naranjas en las esquinas del frente (laminas 2-4)
    for xa in (x0, x1 - 0.55):
        g.caja(xa - 0.04, xa + 0.59, 0.25, H + 0.4, z0 - 0.06, z0 + 0.5, "naranja_m")
    # el frente de cristal: zocalo, cristal, montantes cada ~1,4 m y travesano
    zw = z0 + 0.05
    g.caja(x0 + 0.35, x1 - 0.35, 0.0, 0.35, zw, zw + 0.2, "casco_m")
    g.caja(x0 + 0.35, x1 - 0.35, 0.35, H - 0.75, zw + 0.06, zw + 0.1, "cristal_tp")
    n = max(3, int(L / 1.4))
    for i in range(n + 1):
        x = x0 + 0.35 + i * (L - 0.7) / n
        g.caja(x - 0.06, x + 0.06, 0.35, H - 0.75, zw, zw + 0.14, "marco_m")
    g.caja(x0 + 0.35, x1 - 0.35, 2.55, 2.65, zw, zw + 0.14, "marco_m")
    for px in puertas:
        marco_naranja(g, px - 0.8, px + 0.8, 0.12, 2.4, zw - 0.02)
        g.caja(px - 0.04, px + 0.04, 0.12, 2.4, zw - 0.04, zw + 0.02, "gris_m_osc")
        cartel_salidas(g, px, 3.0, zw - 0.05, 1.8, 0.42)
        g.ancla("puerta", px, 0.0, z0 - 1.0, 0)
        g.ancla("luz", px, 2.7, z0 - 0.8, 1.0, 0.85, 0.6, 6.0)
    g.solido(x0, x1, 0.0, H - 0.75, zw, zw + 0.14) if not hueco_frente else None
    # dentro: filas de asientos (de espaldas a la pared, mirando al cristal y a la pista)
    filas = max(1, int((W - 2.2) / 1.5))
    for fz in range(filas):
        zz = z1 - 1.0 - fz * 1.5
        xx = x0 + 1.0
        while xx + 2.6 < x1 - 0.8:
            nn = a.randint(3, 5)
            ancho = nn * 0.62
            if xx + ancho > x1 - 0.8:
                nn = int((x1 - 0.8 - xx) / 0.62)
                ancho = nn * 0.62
            if nn >= 2 and all(abs(xx + ancho / 2 - px) > ancho / 2 + 0.8 or fz > 0 for px in puertas):
                asiento_fila(g, xx + ancho / 2, 0.12, zz, nn)
                for i in range(nn):
                    g.ancla("sentado", xx + 0.62 * (i + 0.5), 0.12 + 0.55, zz - 0.02, 0.0)
            xx += ancho + 0.9
    # pantalla grande en la pared del fondo, maquina de cafe y plantas
    cartel_salidas(g, x0 + L * 0.3, 2.6, z1 - 0.36, 2.2, 0.8, 2)
    g.caja(x1 - 1.3, x1 - 0.4, 0.12, 1.9, z1 - 1.0, z1 - 0.38, "naranja_m")
    g.caja(x1 - 1.2, x1 - 0.5, 1.1, 1.6, z1 - 1.02, z1 - 1.0, "pantalla_m")
    for xp in (x0 + 0.8, x1 - 1.8):
        g.cil(xp, 0.12, z1 - 0.8, 0.28, 0.22, 0.5, "casco_m", lados=10)
        g.esfera(xp, 0.95, z1 - 0.8, 0.42, "copa", lados=8, anillos=5)
    g.caja(x0 + 0.5, x1 - 0.5, H - 0.9, H - 0.85, z0 + 0.4, z1 - 0.4, "losa_blanca")
    g.ancla("luz", 0.0, H - 1.0, 0.0, 1.0, 0.92, 0.8, 9.0)
    lucernarios(g, x0 + 0.6, x1 - 0.6, -W / 2 + 1.0, W / 2 - 1.0, H + 0.55, max(2, int(L / 4)))
    azotea_pequena = a.random() < 0.6
    if azotea_pequena:
        aire(g, x1 - 1.4, H + 0.55, z1 - 1.2, 1)
    # costado: bajante y cuadro
    g.tubo((x1 + 0.12, H + 0.4, z1 - 0.6), (x1 + 0.12, 0.05, z1 - 0.6), 0.07, "gris_m", lados=6)
    g.ancla("cable", x0 + 0.4, H, z0)
    g.ancla("cable", x1 - 0.4, H, z0)
    return g.objeto(nombre, (L + 0.4, W + 2.2), H + 1.2, bisel=0.1)


def taquilla(nombre, semilla):
    """Taquilla de billetes (laminas 2 y 4): caseta blanca y naranja con DOS ventanillas con
    mostrador, el cartel verde de salidas grande encima, la marquesina corta y dos maquinas al lado
    (las pone el generador)."""
    g = G(semilla)
    L, W, H = 6.4, 4.6, 3.6
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    bloque(g, x0, x1, z0, z1, 0.0, H)
    g.poligono(rect_redondo(0, 0, L + 0.06, W + 0.06, 0.53), 0.0, 0.3, "gris_m_osc")
    g.poligono(rect_redondo(0, 0, L + 0.12, W + 0.12, 0.56), 1.0, 1.15, "naranja_m")
    cornisa(g, x0, x1, z0, z1, H - 0.1)
    # dos ventanillas con mostrador y rejilla
    for x in (-1.5, 1.5):
        marco_naranja(g, x - 0.9, x + 0.9, 1.15, 2.4, z0)
        g.caja(x - 0.9, x + 0.9, 1.15, 2.4, z0 + 0.02, z0 + 0.05, "cristal_tp")
        g.caja(x - 1.0, x + 1.0, 1.0, 1.1, z0 - 0.45, z0, "casco_m")
        g.caja(x - 0.2, x + 0.2, 1.15, 1.3, z0 - 0.02, z0 + 0.01, "gris_m_osc")
        g.caja(x - 0.5, x + 0.5, 1.9, 2.3, z0 + 0.8, z0 + 0.85, "pantalla_m")
    # marquesina y cartel
    g.caja(x0 - 0.3, x1 + 0.3, 2.75, 2.9, z0 - 1.3, z0, "casco_m")
    g.caja(x0 - 0.3, x1 + 0.3, 2.68, 2.75, z0 - 1.3, z0 - 1.2, "naranja_m")
    cartel_salidas(g, 0.0, 3.3, z0 - 0.02, 3.6, 0.55)
    g.ancla("luz", 0.0, 2.5, z0 - 0.8, 1.0, 0.9, 0.7, 7.0)
    g.ancla("puesto_atiende", 1.5, 0.0, z0 + 0.6, 2)
    azotea(g, x0, x1, z0, z1, H + 0.32, g.azar, ("aire", "antena"))
    return g.objeto(nombre, (L + 0.6, W + 2.6), H + 3.0, bisel=0.12)


def vestibulo(nombre, semilla, L=18.0, W=10.0):
    """El vestibulo principal (laminas 6 y 4): dos alturas, la planta baja con la gran puerta de
    cristal bajo la marquesina naranja, la de arriba con una banda corrida de ventanales oscuros y
    lucernarios; el cartel grande de SALIDAS sobre la puerta y la terminal de los encargos delante
    (ancla terminal: es donde se toman los viajeros)."""
    g = G(semilla)
    a = g.azar
    H = 7.6
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    bloque(g, x0, x1, z0, z1, 0.0, H)
    g.poligono(rect_redondo(0, 0, L + 0.06, W + 0.06, 0.53), 0.0, 0.3, "gris_m_osc")
    g.poligono(rect_redondo(0, 0, L + 0.14, W + 0.14, 0.57), 3.4, 3.7, "naranja_m")
    cornisa(g, x0, x1, z0, z1, H - 0.1, alto=0.5)
    # banda de ventanales de arriba en las cuatro caras (oscuros, como en la lamina 6)
    for (lado, ancho, zw) in ((0, L, z0), (2, L, z0), (1, W, -L / 2), (3, W, -L / 2)):
        g.push(0, 0, 0, lado)
        util = ancho - 1.6
        n = max(2, int(util / 1.8))
        g.caja(-util / 2, util / 2, 4.2, 6.6, zw - 0.04, zw + 0.02, "vidrio_m_osc")
        for i in range(n + 1):
            x = -util / 2 + i * util / n
            g.caja(x - 0.07, x + 0.07, 4.2, 6.6, zw - 0.12, zw + 0.02, "casco_m")
        g.caja(-util / 2 - 0.1, util / 2 + 0.1, 4.05, 4.2, zw - 0.2, zw + 0.02, "casco_m")
        g.pop()
    # bandas verticales naranjas a los lados de la entrada y en las esquinas (laminas 4 y 6)
    for xa in (-4.2, 3.6, x0 - 0.05, x1 - 0.55):
        g.caja(xa, xa + 0.6, 0.3, H + 0.2, z0 - 0.1, z0 + 0.3, "naranja_m")
    # planta baja: el gran acristalado de la entrada y ventanas a los lados
    marco_naranja(g, -3.2, 3.2, 0.12, 3.0, z0, grueso=0.24)
    g.caja(-3.2, 3.2, 0.12, 3.0, z0 + 0.02, z0 + 0.06, "cristal_tp")
    for x in (-1.6, 0.0, 1.6):
        g.caja(x - 0.06, x + 0.06, 0.12, 3.0, z0 - 0.06, z0 + 0.02, "marco_m")
    for x in (-L / 2 + 2.4, L / 2 - 2.4):
        ventana_m(g, x, 1.8, z0, 2.4, 1.3)
    # marquesina naranja de la entrada con columnas
    g.caja(-4.6, 4.6, 3.05, 3.3, z0 - 3.0, z0, "casco_m")
    g.caja(-4.65, 4.65, 2.95, 3.06, z0 - 3.05, z0 - 2.9, "naranja_m")
    for x in (-4.2, 4.2):
        g.cil(x, 0.0, z0 - 2.7, 0.14, 0.14, 3.05, "casco_m", lados=10, solido=True)
    g.caja(-3.6, 3.6, 2.98, 3.0, z0 - 2.8, z0 - 0.2, "foco_blanco")
    cartel_salidas(g, 0.0, 3.9, z0 - 0.06, 5.2, 0.7)
    cartel_salidas(g, -6.0, 2.0, z0 - 0.04, 1.6, 0.9)
    # el reloj de la fachada
    g.cil(6.0, 5.4, z0 - 0.05, 0.75, 0.75, 0.12, "casco_m", lados=20)
    g.caja(5.97, 6.03, 5.4, 5.95, z0 - 0.08, z0 - 0.06, "negro_m")
    g.caja(6.0, 6.4, 5.37, 5.43, z0 - 0.08, z0 - 0.06, "negro_m")
    g.ancla("puerta", 0.0, 0.0, z0 - 1.0, 0)
    g.ancla("luz", 0.0, 2.6, z0 - 1.6, 1.0, 0.9, 0.7, 10.0)
    g.ancla("terminal", 2.3, 0.0, z0 - 1.6)
    g.ancla("mira", 2.3, 1.4, z0 - 0.4)
    lucernarios(g, x0 + 1.5, x1 - 1.5, -W / 2 + 2.0, W / 2 - 2.0, H + 0.42, 4)
    azotea(g, x0, x1, z0, z1, H + 0.42, a, ("aire", "aire", "antena", "parabolica"))
    g.ancla("cable", x0 + 0.4, H, z0)
    g.ancla("cable", x1 - 0.4, H, z0)
    return g.objeto(nombre, (L + 0.6, W + 4.0), H + 4.0, bisel=0.14)


def domo(nombre, semilla, R=4.6):
    """El domo de cristal (lamina 1): base redonda blanca con la franja naranja, cupula de cristal
    con nervios blancos, el ANILLO CIAN en el suelo, asientos en corro dentro y la puerta con marco
    cian."""
    g = G(semilla)
    a = g.azar
    yb = 0.8
    g.poligono(contorno(28, R + 0.15), -0.2, 0.15, "gris_m_osc")
    g.poligono(contorno(28, R), 0.15, yb, "casco_m")
    g.poligono(contorno(28, R + 0.04), yb - 0.32, yb - 0.16, "naranja_m")
    g.poligono(contorno(28, R - 0.2), yb, yb + 0.03, "losa_blanca")
    anillo(g, contorno(40, R * 0.62), contorno(40, R * 0.55), yb + 0.03, yb + 0.05, "anillo_cian")
    # la cupula: anillos de cristal entre nervios
    nm, na = 14, 6
    for j in range(na):
        t0, t1 = (j / na) * PI / 2, ((j + 1) / na) * PI / 2
        r0, r1 = R * math.cos(t0) - 0.1, R * math.cos(t1) - 0.1
        y0, y1 = yb + R * 0.8 * math.sin(t0), yb + R * 0.8 * math.sin(t1)
        for i in range(nm):
            p0, p1 = 2 * PI * i / nm, 2 * PI * (i + 1) / nm
            q = [(math.cos(p0) * r0, y0, math.sin(p0) * r0), (math.cos(p1) * r0, y0, math.sin(p1) * r0),
                 (math.cos(p1) * r1, y1, math.sin(p1) * r1), (math.cos(p0) * r1, y1, math.sin(p0) * r1)]
            g.hexa(q + [(x * 0.99, y, z * 0.99) for (x, y, z) in q], "cristal_domo")
        g.poligono(contorno(nm, r0 + 0.04), y0 - 0.04, y0 + 0.04, "casco_m") if j > 0 else None
    for i in range(nm):
        p = 2 * PI * i / nm
        pts = [(math.cos(p) * (R * math.cos(t / 8 * PI / 2) - 0.05), yb + R * 0.8 * math.sin(t / 8 * PI / 2),
                math.sin(p) * (R * math.cos(t / 8 * PI / 2) - 0.05)) for t in range(9)]
        for k in range(8):
            g.tubo(pts[k], pts[k + 1], 0.05, "casco_m", lados=4)
    g.cil(0.0, yb + R * 0.8 - 0.1, 0.0, 0.5, 0.2, 0.3, "casco_m", lados=12)
    # dentro: banco en corro y una mesa
    for i in range(6):
        p = 2 * PI * (i + 0.5) / 6 + PI / 2
        if abs(math.sin(p) + 1) < 0.3:
            continue
        x, z = math.cos(p) * (R - 1.1), math.sin(p) * (R - 1.1)
        g.push(x, yb, z, 0)
        caja_rot(g, 0, 0, -p + PI / 2, 1.4, 0.5, 0.0, 0.45, "asiento_n")
        g.pop()
        g.ancla("sentado", x, yb + 0.55, z, -p - PI / 2)
    g.cil(0.0, yb, 0.0, 0.5, 0.5, 0.75, "casco_m", lados=12)
    g.cil(0.0, yb + 0.75, 0.0, 0.8, 0.8, 0.05, "naranja_m", lados=14)
    # la puerta (al frente, -Z) con el marco cian y escalones
    zf = -R
    g.caja(-0.9, 0.9, yb, yb + 2.4, zf - 0.1, zf + 0.4, "casco_m")
    g.caja(-0.75, 0.75, yb, yb + 2.2, zf - 0.12, zf - 0.1, "anillo_cian")
    g.caja(-0.65, 0.65, yb, yb + 2.1, zf - 0.14, zf - 0.12, "cristal_tp")
    for k in range(3):
        g.caja(-0.9, 0.9, 0.0, yb - k * 0.27, zf - 0.4 - k * 0.32, zf - 0.08 - k * 0.32, "casco_m")
    g.ancla("puerta", 0.0, 0.0, zf - 1.6, 0)
    g.ancla("luz", 0.0, yb + 2.4, 0.0, 0.7, 0.95, 1.0, 7.0)
    g.solido(-R * 0.7, R * 0.7, 0.0, yb + R * 0.8, -R * 0.7, R * 0.7)
    return g.objeto(nombre, (2 * R + 0.4, 2 * R + 1.4), yb + R * 0.8 + 0.4, bisel=0.0)


def marquesina(nombre, semilla, L=8.0):
    """Marquesina de anden (lamina 1): cubierta blanca de bordes redondos con el canto naranja, tres
    porticos, paneles de cristal al fondo, dos bancos de madera y un cartel pequeño."""
    g = G(semilla)
    D = 2.8
    H = 3.0
    g.poligono(rect_redondo(0, 0, L + 0.6, D + 0.4, 0.4), H, H + 0.22, "casco_m")
    g.poligono(rect_redondo(0, 0, L + 0.66, D + 0.46, 0.43), H + 0.02, H + 0.12, "naranja_m")
    for x in (-L / 2, 0.0, L / 2):
        g.caja(x - 0.09, x + 0.09, 0.0, H, D / 2 - 0.25, D / 2 - 0.05, "casco_m", solido=True)
        g.caja(x - 0.09, x + 0.09, H - 0.6, H, -D / 2 + 0.2, D / 2 - 0.05, "casco_m")
    g.caja(-L / 2, L / 2, 0.4, H - 0.3, D / 2 - 0.18, D / 2 - 0.14, "cristal_tp")
    g.caja(-L / 2, L / 2, 0.3, 0.4, D / 2 - 0.22, D / 2 - 0.1, "marco_m")
    g.solido(-L / 2, L / 2, 0.0, H, D / 2 - 0.22, D / 2 - 0.05)
    for x in (-L / 4, L / 4):
        g.push(x, 0.0, 0.3, 0)
        banco_madera(g, 2.6)
        g.pop()
        for i in range(3):
            g.ancla("sentado", x - 0.85 + i * 0.85, 0.5, 0.3 - 0.02, 0.0)
    cartel_salidas(g, 0.0, H - 0.4, D / 2 - 0.2, 1.4, 0.36, 0)
    g.caja(-L / 2, L / 2, H - 0.05, H, -D / 2 + 0.3, -D / 2 + 0.4, "foco_blanco")
    g.ancla("luz", 0.0, H - 0.3, 0.0, 1.0, 0.92, 0.8, 7.0)
    return g.objeto(nombre, (L + 0.8, D + 0.6), H + 0.3, bisel=0.0)


def pasillo(nombre, semilla, L=6.0):
    """Pasillo acristalado entre dos edificios (lamina 6): zocalo blanco, cristal y cubierta curva
    blanca con la franja naranja. A lo largo de x."""
    g = G(semilla)
    W, H = 3.0, 3.0
    g.caja(-L / 2, L / 2, 0.0, 0.5, -W / 2, W / 2, "casco_m", solido=True)
    for s in (-1, 1):
        g.caja(-L / 2, L / 2, 0.5, H - 0.2, s * W / 2 - 0.04, s * W / 2 + 0.04, "cristal_tp")
        for i in range(4):
            x = -L / 2 + 0.1 + i * (L - 0.2) / 3
            g.caja(x - 0.06, x + 0.06, 0.5, H - 0.2, s * W / 2 - 0.08, s * W / 2 + 0.08, "casco_m")
    pts = [(math.cos(t / 8 * PI) * (W / 2 + 0.15), H - 0.2 + math.sin(t / 8 * PI) * 0.8) for t in range(9)]
    for i in range(8):
        (z0, y0), (z1, y1) = pts[i], pts[i + 1]
        g.hexa([(-L / 2, y0, z0), (L / 2, y0, z0), (L / 2, y1, z1), (-L / 2, y1, z1),
                (-L / 2, y0 + 0.12, z0), (L / 2, y0 + 0.12, z0), (L / 2, y1 + 0.12, z1), (-L / 2, y1 + 0.12, z1)],
               "naranja_m" if i in (1, 6) else "casco_m")
    g.solido(-L / 2, L / 2, 0.0, H + 0.6, -W / 2, W / 2)
    return g.objeto(nombre, (L, W + 0.4), H + 0.8, bisel=0.0)


# ============================================================ mobiliario

def banco_madera(g, L=2.4):
    """Banco de listones de madera con patas grises (todas las laminas), frente -Z."""
    for s in (-1, 1):
        x = s * (L / 2 - 0.25)
        g.caja(x - 0.05, x + 0.05, 0.0, 0.45, -0.25, 0.22, "metal_b")
        g.caja(x - 0.05, x + 0.05, 0.42, 0.9, 0.18, 0.26, "metal_b")
    for k in range(3):
        z = -0.24 + k * 0.15
        g.caja(-L / 2, L / 2, 0.42, 0.48, z, z + 0.12, "madera_b" if k != 1 else "madera_b_osc")
    for k in range(2):
        y = 0.62 + k * 0.17
        g.caja(-L / 2, L / 2, y, y + 0.12, 0.22, 0.27, "madera_b")


def banco(nombre, semilla, L=2.4):
    g = G(semilla)
    banco_madera(g, L)
    for i in range(3):
        g.ancla("sentado", -L / 3 + i * L / 3, 0.5, -0.02, 0.0)
    g.solido(-L / 2, L / 2, 0.0, 0.9, -0.28, 0.28)
    return g.objeto(nombre, (L + 0.1, 0.7), 1.0, bisel=0.0)


def asientos(nombre, semilla, n=4):
    g = G(semilla)
    asiento_fila(g, 0.0, 0.0, 0.0, n)
    for i in range(n):
        g.ancla("sentado", -n * 0.31 + 0.62 * (i + 0.5), 0.55, -0.02, 0.0)
    g.solido(-n * 0.31, n * 0.31, 0.0, 0.92, -0.25, 0.33)
    return g.objeto(nombre, (n * 0.62 + 0.1, 0.7), 1.0, bisel=0.0)


def maquina(nombre, semilla):
    """Maquina de billetes (laminas 4 y 2): cuerpo naranja de esquinas redondas, frontal blanco con
    la pantalla azul, teclado, ranura y bandeja; base gris."""
    g = G(semilla)
    g.caja(-0.45, 0.45, 0.0, 0.15, -0.35, 0.35, "gris_m_osc")
    g.poligono(rect_redondo(0, 0, 0.84, 0.64, 0.12), 0.15, 1.75, "naranja_m")
    g.caja(-0.36, 0.36, 0.3, 1.62, -0.33, -0.28, "casco_m")
    g.hexa([(-0.3, 1.05, -0.34), (0.3, 1.05, -0.34), (0.3, 1.05, -0.33), (-0.3, 1.05, -0.33),
            (-0.3, 1.5, -0.3), (0.3, 1.5, -0.3), (0.3, 1.5, -0.29), (-0.3, 1.5, -0.29)], "pantalla_m")
    for i in range(3):
        for j in range(3):
            g.caja(-0.24 + i * 0.1, -0.17 + i * 0.1, 0.78 + j * 0.07, 0.83 + j * 0.07, -0.36, -0.33, "gris_m_osc")
    g.caja(0.08, 0.26, 0.9, 0.93, -0.36, -0.33, "negro_m")
    g.caja(-0.2, 0.2, 0.42, 0.55, -0.37, -0.33, "negro_m")
    g.caja(-0.42, 0.42, 1.75, 1.85, -0.32, 0.32, "casco_m")
    g.solido(-0.42, 0.42, 0.0, 1.85, -0.33, 0.33)
    return g.objeto(nombre, (0.9, 0.8), 1.9, bisel=0.0)


def panel_salidas(nombre, semilla, alto=2.4):
    """Panel de salidas exento (laminas 5 y 6): dos patas grises, la caja con la pantalla verde por
    las dos caras (se llega por los dos lados)."""
    g = G(semilla)
    w, h = 1.7, 1.0
    for s in (-1, 1):
        g.caja(s * 0.75 - 0.06, s * 0.75 + 0.06, 0.0, alto - h / 2, -0.06, 0.06, "gris_m", solido=True)
    g.caja(-w / 2 - 0.12, w / 2 + 0.12, alto - h / 2 - 0.12, alto + h / 2 + 0.12, -0.14, 0.14, "gris_m_osc")
    g.caja(-w / 2, w / 2, alto - h / 2, alto + h / 2, -0.16, -0.14, "pantalla_v")
    g.caja(-w / 2, w / 2, alto - h / 2, alto + h / 2, 0.14, 0.16, "pantalla_v")
    g.caja(-w / 2 - 0.12, w / 2 + 0.12, alto + h / 2 + 0.12, alto + h / 2 + 0.2, -0.16, 0.16, "naranja_m")
    g.ancla("pantalla", 0.0, alto, -0.17, w, h, 0)
    g.ancla("pantalla", 0.0, alto, 0.17, w, h, 2)
    return g.objeto(nombre, (w + 0.3, 0.4), alto + h / 2 + 0.25, bisel=0.0)


def holo(nombre, semilla):
    """Panel holografico (lamina 3): un pie gris bajo con su luz cian y la lamina transparente
    inclinada con «iconos»."""
    g = G(semilla)
    g.caja(-0.5, 0.5, 0.0, 0.25, -0.18, 0.18, "gris_m_osc", solido=True)
    g.caja(-0.45, 0.45, 0.25, 0.28, -0.12, 0.12, "anillo_cian")
    g.hexa([(-0.85, 0.35, -0.05), (0.85, 0.35, -0.05), (0.85, 0.35, -0.03), (-0.85, 0.35, -0.03),
            (-0.85, 1.65, 0.12), (0.85, 1.65, 0.12), (0.85, 1.65, 0.14), (-0.85, 1.65, 0.14)], "holo")
    for (x, y, w, h) in ((-0.5, 1.2, 0.5, 0.3), (0.3, 1.25, 0.6, 0.18), (0.3, 0.95, 0.6, 0.18), (-0.3, 0.7, 1.0, 0.1)):
        t0 = (y - h / 2 - 0.35) / 1.3
        g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, -0.065 + 0.17 * t0, -0.055 + 0.17 * t0, "anillo_cian")
    g.ancla("luz", 0.0, 1.0, -0.3, 0.4, 0.9, 1.0, 2.5)
    return g.objeto(nombre, (1.8, 0.5), 1.7, bisel=0.0)


def papelera(nombre, semilla):
    """Papelera verde con el aro gris (laminas 2-6)."""
    g = G(semilla)
    g.caja(-0.26, 0.26, 0.0, 0.85, -0.26, 0.26, "verde_pap", solido=True)
    g.caja(-0.29, 0.29, 0.78, 0.92, -0.29, 0.29, "gris_m")
    g.caja(-0.15, 0.15, 0.86, 0.93, -0.3, -0.28, "negro_m")
    g.caja(-0.2, 0.2, 0.35, 0.55, -0.27, -0.26, "casco_m")
    return g.objeto(nombre, (0.6, 0.6), 0.95, bisel=0.0)


def maceta(nombre, semilla):
    """Macetero blanco de borde naranja con una mata (laminas 2 y 6)."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, 0.0, 0.0, 0.32, 0.4, 0.6, "casco_m", lados=10, solido=True)
    g.cil(0.0, 0.55, 0.0, 0.42, 0.42, 0.08, "naranja_m", lados=10)
    for _ in range(5):
        g.esfera(a.uniform(-0.15, 0.15), 0.85 + a.uniform(0, 0.25), a.uniform(-0.15, 0.15), a.uniform(0.22, 0.32),
                 a.choice(("copa", "copa_osc", "cactus")), lados=7, anillos=4)
    return g.objeto(nombre, (0.9, 0.9), 1.3, bisel=0.0)


# ============================================================ vehiculos y robots

def autobus(nombre, semilla, k="bus_blanco"):
    """Autobus de linea (lamina 4): caja blanca de esquinas redondas, faldon gris, la franja de
    color, ventanas oscuras corridas, parabrisas grande, puertas, ruedas y faros. Frente a -Z."""
    g = G(semilla)
    L, W, H = 11.5, 2.55, 3.1
    g.poligono(rect_redondo(0, 0, W, L, 0.35), 0.45, H, k)
    g.poligono(rect_redondo(0, 0, W + 0.04, L + 0.04, 0.37), 0.3, 0.75, "gris_m_osc")
    g.poligono(rect_redondo(0, 0, W + 0.05, L + 0.05, 0.38), 1.2, 1.35, "naranja_m")
    g.poligono(rect_redondo(0, 0, W - 0.3, L - 0.6, 0.25), H, H + 0.3, "casco_m")
    for s in (-1, 1):
        g.caja(s * W / 2 - 0.02, s * W / 2 + 0.02, 1.55, 2.6, -L / 2 + 2.0, L / 2 - 0.6, "vidrio_m_osc")
        for i in range(7):
            z = -L / 2 + 2.0 + i * (L - 2.6) / 6
            g.caja(s * W / 2 - 0.035, s * W / 2 + 0.035, 1.55, 2.6, z - 0.06, z + 0.06, k)
        for z in (-L / 2 + 2.0, L / 2 - 2.3):
            g.cil(s * (W / 2 - 0.2), 0.48, z, 0.48, 0.48, 0.32, "goma_m", lados=12) if False else None
            g.tubo((s * (W / 2 - 0.36), 0.48, z), (s * (W / 2 + 0.02), 0.48, z), 0.48, "goma_m", lados=12)
            g.tubo((s * (W / 2 + 0.0), 0.48, z), (s * (W / 2 + 0.04), 0.48, z), 0.26, "gris_m", lados=10)
    # puertas en el costado derecho (+X)
    for z in (-L / 2 + 1.0, 0.6):
        g.caja(W / 2 - 0.01, W / 2 + 0.03, 0.4, 2.65, z - 0.55, z + 0.55, "vidrio_m")
        g.caja(W / 2 + 0.02, W / 2 + 0.04, 0.4, 2.65, z - 0.03, z + 0.03, "gris_m_osc")
    # frente: parabrisas, cartel de linea y faros
    g.caja(-W / 2 + 0.15, W / 2 - 0.15, 1.3, 2.75, -L / 2 - 0.03, -L / 2 + 0.02, "vidrio_m_osc")
    g.caja(-W / 2 + 0.3, W / 2 - 0.3, 2.78, 3.0, -L / 2 - 0.05, -L / 2 + 0.02, "pantalla_n")
    g.caja(-0.6, 0.6, 2.82, 2.96, -L / 2 - 0.06, -L / 2 - 0.05, "pantalla_v")
    for s in (-1, 1):
        g.caja(s * (W / 2 - 0.45) - 0.22, s * (W / 2 - 0.45) + 0.22, 0.75, 0.95, -L / 2 - 0.04, -L / 2, "faro_bus")
    g.caja(-W / 2 + 0.1, W / 2 - 0.1, 0.4, 0.62, -L / 2 - 0.08, -L / 2 + 0.1, "gris_m_osc")
    g.caja(-W / 2 + 0.15, W / 2 - 0.15, 1.3, 2.8, L / 2 - 0.02, L / 2 + 0.03, "vidrio_m_osc")
    for s in (-1, 1):
        g.caja(s * (W / 2 - 0.35) - 0.15, s * (W / 2 - 0.35) + 0.15, 0.75, 1.05, L / 2, L / 2 + 0.04, "luz_roja_m")
    g.solido(-W / 2, W / 2, 0.3, H + 0.3, -L / 2, L / 2)
    return g.objeto(nombre, (W + 0.2, L + 0.2), H + 0.35, bisel=0.12)


def robot(nombre, semilla, k="robot_blanco", alto=False):
    """Robot de servicio (lamina 2): tronco de caja redondeada, cabeza con visor verde, brazos
    cortos, y debajo dos ORUGAS de tanque (pedido del usuario, 03/11/2026: nada de pies): cinta de
    goma con tacos, tres ruedas con buje y guardabarros del color del robot; o el alto de cabeza
    azul. Frente a -Z, apoyado sobre y = 0."""
    g = G(semilla)
    s_ = 1.25 if alto else 1.0
    R, Z, A = 0.12, 0.25, 0.075          # radio de las ruedas de los extremos, su z, medio ancho de la cinta
    for s in (-1, 1):
        x = s * 0.21
        # la cinta: dos medias lunas en los extremos y el tramo recto entre ellas
        for z in (-Z, Z):
            g.tubo((x - A, R, z), (x + A, R, z), R, "goma_m", lados=10)
        g.caja(x - A, x + A, 0.0, 2 * R, -Z, Z, "goma_m")
        # los tacos de la cinta, arriba y en los extremos
        for i in range(7):
            z = -Z + i * (2 * Z) / 6
            g.caja(x - A - 0.005, x + A + 0.005, 2 * R - 0.005, 2 * R + 0.02, z - 0.022, z + 0.022, "gris_m_osc")
        for z, sz in ((-Z - R, -1), (Z + R, 1)):
            g.caja(x - A - 0.005, x + A + 0.005, R - 0.03, R + 0.03, z - (0.02 if sz > 0 else -0.005), z + (0.005 if sz > 0 else 0.02), "gris_m_osc")
        # las ruedas: bujes grises en la cara de fuera (dos grandes y una de apoyo en medio)
        xo = x + s * A
        for z, r in ((-Z, 0.085), (0.0, 0.07), (Z, 0.085)):
            g.tubo((xo, R if r > 0.08 else 0.09, z), (xo + s * 0.018, R if r > 0.08 else 0.09, z), r, "robot_gris", lados=8)
            g.tubo((xo + s * 0.018, R if r > 0.08 else 0.09, z), (xo + s * 0.03, R if r > 0.08 else 0.09, z), r * 0.4, "negro_m", lados=6)
        # el guardabarros, del color del robot
        g.caja(x - A - 0.015, x + A + 0.015, 2 * R + 0.03, 2 * R + 0.06, -Z - 0.08, Z + 0.08, k)
    # el chasis entre las orugas, que sube hasta el tronco
    g.caja(-0.14, 0.14, 0.08, 0.3, -0.2, 0.2, "robot_gris")
    g.cil(0.0, 0.3, 0.0, 0.12, 0.1, 0.5 * s_ - 0.3, "robot_gris", lados=8)
    g.poligono(rect_redondo(0, 0, 0.55, 0.38, 0.1), 0.5 * s_, 1.05 * s_, k)
    g.caja(-0.18, 0.18, 0.7 * s_, 0.9 * s_, -0.2, -0.19, "pantalla_m")
    for s in (-1, 1):
        g.tubo((s * 0.3, 0.98 * s_, 0.0), (s * 0.36, 0.7 * s_, -0.08), 0.06, "robot_gris", lados=6)
        g.esfera(s * 0.37, 0.66 * s_, -0.1, 0.07, "robot_gris", lados=6, anillos=4)
    g.cil(0.0, 1.05 * s_, 0.0, 0.06, 0.06, 0.08, "robot_gris", lados=6)
    hk = "robot_azul" if alto else k
    g.poligono(rect_redondo(0, 0, 0.42, 0.36, 0.12), 1.13 * s_, 1.13 * s_ + 0.34, hk)
    g.caja(-0.15, 0.15, 1.13 * s_ + 0.12, 1.13 * s_ + 0.22, -0.19, -0.18, "negro_m")
    for s in (-1, 1):
        g.caja(s * 0.07 - 0.03, s * 0.07 + 0.03, 1.13 * s_ + 0.15, 1.13 * s_ + 0.19, -0.2, -0.19, "ojo_robot")
    g.cil(0.0, 1.13 * s_ + 0.34, 0.0, 0.02, 0.02, 0.2, "robot_gris", lados=4)
    g.esfera(0.0, 1.13 * s_ + 0.56, 0.0, 0.04, "luz_roja_m", lados=5, anillos=3)
    return g.objeto(nombre, (0.8, 0.8), 1.13 * s_ + 0.6, bisel=0.0)


# ============================================================ naturaleza

def cactus(nombre, semilla):
    """Cactus de columna low-poly (lamina 2): tronco facetado con uno a tres brazos y algun bulto."""
    g = G(semilla)
    a = g.azar
    H = a.uniform(1.8, 3.4)
    g.cil(0.0, 0.0, 0.0, 0.26, 0.22, H, "cactus", lados=7)
    g.esfera(0.0, H, 0.0, 0.22, "cactus", lados=7, anillos=3, achat=0.7)
    for _ in range(a.randint(1, 3)):
        t = a.uniform(0, 2 * PI)
        y = a.uniform(0.6, H * 0.6)
        L = a.uniform(0.35, 0.6)
        x, z = math.cos(t) * (0.2 + L), math.sin(t) * (0.2 + L)
        g.tubo((math.cos(t) * 0.15, y, math.sin(t) * 0.15), (x, y, z), 0.15, "cactus_osc", lados=6)
        h2 = a.uniform(0.5, 1.1)
        g.cil(x, y - 0.05, z, 0.16, 0.14, h2, "cactus", lados=6)
        g.esfera(x, y + h2 - 0.05, z, 0.14, "cactus", lados=6, anillos=3, achat=0.7)
    g.solido(-0.3, 0.3, 0.0, H, -0.3, 0.3)
    return g.objeto(nombre, (1.6, 1.6), H + 0.25, bisel=0.0)


def arbol(nombre, semilla, alto=4.5):
    """Arbol de copa redonda low-poly (laminas 5 y 6): tronco con dos ramas y tres o cuatro bolas
    de hoja facetadas en verdes distintos."""
    g = G(semilla)
    a = g.azar
    H = alto * a.uniform(0.85, 1.15)
    g.cil(0.0, 0.0, 0.0, 0.2, 0.13, H * 0.6, "tronco_b", lados=6, solido=True)
    for s in (-1, 1):
        g.tubo((0.0, H * 0.45, 0.0), (s * 0.7, H * 0.68, a.uniform(-0.3, 0.3)), 0.09, "tronco_b", lados=5)
    for (x, y, z, r) in ((0.0, H * 0.82, 0.0, H * 0.28), (H * 0.17, H * 0.7, 0.1, H * 0.2), (-H * 0.16, H * 0.72, -0.12, H * 0.21),
                         (0.05, H * 0.95, 0.15, H * 0.17)):
        g.esfera(x, y, z, r, a.choice(("copa", "copa_osc", "copa_clara")), lados=7, anillos=5)
    return g.objeto(nombre, (H * 0.7, H * 0.7), H * 1.15, bisel=0.0)


def adapta(fn, nuevo):
    return _E["adapta"](fn, nuevo)


# ============================================================ lista de piezas

def _piezas():
    E = _E
    M = _M
    out = [
        ("tp_pad_oct", lambda: pad("tp_pad_oct", 8, 6001)),
        ("tp_pad_redondo", lambda: pad("tp_pad_redondo", 48, 6002)),
        ("tp_losa_gris", lambda: losa_hex("tp_losa_gris", "losa_gris", 6011)),
        ("tp_losa_blanca", lambda: losa_hex("tp_losa_blanca", "losa_blanca", 6012)),
        ("tp_losa_naranja", lambda: losa_hex("tp_losa_naranja", "naranja_m", 6013, borde="naranja_m_osc", juntas=False)),
        ("tp_losa_arena", lambda: losa_hex("tp_losa_arena", "losa_arena", 6014)),
        ("tp_losa_jardin", lambda: losa_jardin("tp_losa_jardin", 6015)),
        ("tp_losa_jardin_arena", lambda: losa_jardin("tp_losa_jardin_arena", 6016, arena=True)),
        ("tp_rampa", lambda: rampa("tp_rampa", 6021)),
        ("tp_sala_a", lambda: sala_espera("tp_sala_a", 6101, 10.0, 6.0, puertas=(-2.5,))),
        ("tp_sala_b", lambda: sala_espera("tp_sala_b", 6102, 14.0, 6.4, puertas=(-3.5, 3.5))),
        ("tp_sala_c", lambda: sala_espera("tp_sala_c", 6103, 8.0, 5.6, puertas=(0.0,))),
        ("tp_taquilla", lambda: taquilla("tp_taquilla", 6111)),
        ("tp_vestibulo", lambda: vestibulo("tp_vestibulo", 6121)),
        ("tp_vestibulo_b", lambda: vestibulo("tp_vestibulo_b", 6122, 15.0, 9.0)),
        ("tp_domo", lambda: domo("tp_domo", 6131)),
        ("tp_domo_p", lambda: domo("tp_domo_p", 6132, 3.6)),
        ("tp_marquesina", lambda: marquesina("tp_marquesina", 6141)),
        ("tp_marquesina_larga", lambda: marquesina("tp_marquesina_larga", 6142, 12.0)),
        ("tp_pasillo", lambda: pasillo("tp_pasillo", 6151)),
        ("tp_modulo_a", lambda: E["modulo"]("tp_modulo_a", 7.0, 6161, puertas=(-1.2,))),
        ("tp_modulo_b", lambda: E["modulo"]("tp_modulo_b", 9.6, 6162, puertas=(1.6,), que=("respiradero", "equipo", "solar", "baliza"))),
        ("tp_banco", lambda: banco("tp_banco", 6201)),
        ("tp_asientos", lambda: asientos("tp_asientos", 6202)),
        ("tp_maquina", lambda: maquina("tp_maquina", 6203)),
        ("tp_panel", lambda: panel_salidas("tp_panel", 6204)),
        ("tp_holo", lambda: holo("tp_holo", 6205)),
        ("tp_papelera", lambda: papelera("tp_papelera", 6206)),
        ("tp_maceta", lambda: maceta("tp_maceta", 6207)),
        ("tp_farola", lambda: adapta(lambda: M["farola_m"]("tp_farola"), "tp_farola")),
        ("tp_baliza", lambda: adapta(lambda: M["bolardo_luz"]("tp_baliza"), "tp_baliza")),
        ("tp_bus", lambda: autobus("tp_bus", 6301)),
        ("tp_bus_gris", lambda: autobus("tp_bus_gris", 6302, "bus_gris")),
        ("tp_robot", lambda: robot("tp_robot", 6311)),
        ("tp_robot_alto", lambda: robot("tp_robot_alto", 6312, "robot_blanco", alto=True)),
        ("tp_cactus_a", lambda: cactus("tp_cactus_a", 6401)),
        ("tp_cactus_b", lambda: cactus("tp_cactus_b", 6402)),
        ("tp_cactus_c", lambda: cactus("tp_cactus_c", 6403)),
        ("tp_arbol_a", lambda: arbol("tp_arbol_a", 6411)),
        ("tp_arbol_b", lambda: arbol("tp_arbol_b", 6412, 3.6)),
        ("tp_arbol_c", lambda: arbol("tp_arbol_c", 6413, 5.5)),
        ("tp_terminal", lambda: adapta(E["terminal"], "tp_terminal")),
    ]
    return out


def construye_todo(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("tp_") or ((o.name[:3] in ("pm_", "pe_", "pt_")) and solo is None):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("tp_") and me.users == 0:
            bpy.data.meshes.remove(me)
    obs = []
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        ob = fn()
        if ob.name != nombre:
            ob.name = nombre
        obs.append(ob)
    return obs


def _escribe(datos):
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_todo():
    obs = construye_todo()
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    datos = {"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS}
    _escribe(datos)
    return res


def genera_solo(nombres):
    """Regenera solo esas piezas y las mezcla en el kit.json que ya hay."""
    obs = construye_todo(nombres)
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
    except Exception:
        viejo = {}
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k in nombres})
    _escribe(viejo)
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[TERMINAL] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
