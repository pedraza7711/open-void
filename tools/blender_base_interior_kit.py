# KIT DEL INTERIOR DE LAS BASES DEL DESIERTO: las piezas con que se monta el interior de una base
# (server/estaciones.js con el tema 'base_desierto'), exportadas a client/assets/base_interior/bi_*.glb.
#
#     E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_base_interior_kit.py"
#
# Es el kit de las estaciones (tools/blender_estacion_kit.py) con el LENGUAJE DEL DESIERTO: se carga
# entero (sus pasillos, salas, puerta, tapon y compuerta) y se construye con otra paleta -hormigon
# arenoso, chapa oscura, acentos naranja de faccion, pantallas ambar- y otro prefijo (bi_ en vez de
# est_). Encima, las SALAS COLOSALES, de 3 x 3 celdas (24 x 24 m, techo a 8 m):
#
#   bi_mando_central       el centro de mando: mesa holografica con el planeta y la base, anillo de
#                          puestos, la pantalla tactica gigante y la pasarela del oficial.
#   bi_garaje              garaje de vehiculos: grua portico sobre railes con un contenedor colgado,
#                          buggies aparcados, bancos de herramientas y bidones.
#   bi_barracones          literas en filas, taquillas, la mesa larga del rancho.
#   bi_hidroponia          tanques de cultivo con plantas bajo lamparas magenta, deposito de agua.
#   bi_nucleo_geotermico   el pozo del nucleo: columna incandescente que sube del suelo al techo, con
#                          anillos de refrigeracion, intercambiadores y tuberias que salen a las paredes.
#
# EL FORMATO ES EL DEL KIT DE ESTACIONES: ejes de Godot, metros, una pieza centrada en el origen con
# el suelo en y=0, y cada caja solida apuntada en colisiones.json (cliente y servidor: es lo que
# pisa el piloto y lo que para un disparo). En una colosal, la pieza la pone el juego en el centro
# del bloque de 3 x 3; sus huecos de puerta estan donde caen las puertas de cada celda (x = -8, 0, 8
# en cada pared) y el juego tapa los que no llevan a ningun sitio con bi_pared_cierre.
#
# LO QUE NO SE PUEDE TAPAR: los enemigos (server/estacion_ia.js) van de puerta a puerta por la cruz
# de paso de cada celda (|x| o |z| < 1,3 del centro de la celda) y rodean lo del centro por puntos a
# ~2 m de el. Asi que lo solido de las colosales va en los cuadrantes de cada celda (1,5-3,7 m del
# centro de la celda en x y en z), lo del centro de la sala cabe en 1,4 m de radio, y todo lo grande
# -la grua, las pasarelas, los anillos del nucleo- va por encima de la cabeza y sin colision. Las
# esquinas de fuera de las cuatro celdas de esquina (a 10,7 m del centro) quedan libres: ahi van las
# cajas de botin.

import bpy
import json
import math
import os
import random

_ruta_kit = r"E:\naves mmo\tools\blender_estacion_kit.py"
K = {"SOLO_CONSTRUIR": True, "__name__": "kit_estacion"}
exec(compile(open(_ruta_kit, encoding="utf-8").read(), _ruta_kit, "exec"), K)
material = K["material"]

SALIDA = r"E:\naves mmo\client\assets\base_interior"
os.makedirs(SALIDA, exist_ok=True)
K["SALIDA"] = SALIDA

# ------------------------------------------------------------ la paleta del desierto
# Las mismas claves que el kit de estaciones (sus funciones las usan por nombre), otros colores.
# "luz" se llama bi_luz: el cliente la tine con la luz del tema, como es_luz.
K["MT"] = {
    "panel": material("bi_panel", (0.56, 0.50, 0.42), 0.85, 0.05),
    "panel_osc": material("bi_panel_osc", (0.25, 0.22, 0.19), 0.7, 0.2),
    "suelo": material("bi_suelo", (0.22, 0.19, 0.16), 0.85, 0.2),
    "rejilla": material("bi_rejilla", (0.26, 0.24, 0.21), 0.5, 0.8),
    "metal": material("bi_metal", (0.50, 0.47, 0.43), 0.4, 0.85),
    "amarillo": material("bi_amarillo", (0.92, 0.42, 0.06), 0.55),
    "negro": material("bi_negro", (0.035, 0.03, 0.028), 0.8),
    "luz": material("bi_luz", (1.0, 0.86, 0.66), 0.4, 0.0, (1.0, 0.86, 0.66), 3.0),
    "pantalla": material("bi_pantalla", (1.0, 0.62, 0.22), 0.3, 0.0, (1.0, 0.55, 0.15), 2.2),
    "rojo": material("bi_rojo", (0.9, 0.1, 0.08), 0.3, 0.0, (1.0, 0.08, 0.05), 2.5),
    "verde": material("bi_verde", (0.3, 1.0, 0.5), 0.3, 0.0, (0.2, 1.0, 0.45), 2.2),
    "nucleo": material("bi_nucleo", (1.0, 0.45, 0.1), 0.3, 0.0, (1.0, 0.4, 0.06), 6.0),
    "tela": material("bi_tela", (0.44, 0.39, 0.29), 0.95),
    "oxido": material("bi_oxido", (0.42, 0.2, 0.08), 0.95, 0.2),
    "cristal": material("bi_cristal", (0.7, 0.62, 0.5), 0.05, 0.0, None, 0.0, 0.3),
    "zocalo": material("bi_zocalo", (0.30, 0.26, 0.22), 0.8, 0.1),
    "pared_alta": material("bi_pared_alta", (0.70, 0.63, 0.53), 0.9, 0.0),
    "marco": material("bi_marco", (0.42, 0.39, 0.35), 0.5, 0.5),
    "guia": material("bi_guia", (0.88, 0.40, 0.06), 0.6),
    "guia_naranja": material("bi_guia_naranja", (0.88, 0.40, 0.06), 0.6),
    "placa_techo": material("bi_placa_techo", (0.60, 0.56, 0.50), 0.9),
    "hueco_techo": material("bi_hueco_techo", (0.03, 0.025, 0.02), 0.9),
    "baldosa_a": material("bi_baldosa_a", (0.55, 0.50, 0.43), 0.6, 0.0),
    "baldosa_b": material("bi_baldosa_b", (0.24, 0.21, 0.18), 0.6, 0.0),
    "hormigon": material("bi_hormigon", (0.50, 0.45, 0.38), 0.95),
    "tuberia": material("bi_tuberia", (0.46, 0.40, 0.31), 0.55, 0.6),
    "tuberia_roja": material("bi_tuberia_roja", (0.62, 0.22, 0.06), 0.55, 0.4),
    "carcasa": material("bi_carcasa", (0.72, 0.67, 0.58), 0.5, 0.3),
    "blanco": material("bi_blanco", (0.84, 0.80, 0.72), 0.6),
    "pant_fondo": material("bi_pant_fondo", (0.04, 0.025, 0.01), 0.2, 0.0, (0.09, 0.05, 0.01), 1.0),
    "pant_linea": material("bi_pant_linea", (1.0, 0.65, 0.25), 0.3, 0.0, (1.0, 0.6, 0.2), 3.5),
    "pant_ambar": material("bi_pant_ambar", (1.0, 0.6, 0.15), 0.3, 0.0, (1.0, 0.55, 0.1), 3.5),
    "pant_verde": material("bi_pant_verde", (0.3, 1.0, 0.45), 0.3, 0.0, (0.25, 1.0, 0.4), 3.0),
    "pant_tenue": material("bi_pant_tenue", (0.35, 0.2, 0.08), 0.3, 0.0, (0.3, 0.16, 0.05), 1.2),
    "holo": material("bi_holo", (1.0, 0.6, 0.25), 0.2, 0.0, (1.0, 0.55, 0.15), 2.5, 0.35),
    "carcasa_osc": material("bi_carcasa_osc", (0.14, 0.125, 0.11), 0.45, 0.4),
    "tecla": material("bi_tecla", (0.55, 0.52, 0.48), 0.6, 0.0),
    "beis": material("bi_beis", (0.74, 0.66, 0.52), 0.6, 0.0),
    "madera": material("bi_madera", (0.40, 0.28, 0.17), 0.75, 0.0),
    "corcho": material("bi_corcho", (0.58, 0.42, 0.26), 0.95, 0.0),
    "pizarra": material("bi_pizarra", (0.88, 0.86, 0.82), 0.3, 0.0),
    "muestra": material("bi_muestra", (0.4, 0.95, 0.35), 0.3, 0.0, (0.3, 0.85, 0.25), 1.8, 0.7),
    "verde_militar": material("bi_verde_militar", (0.40, 0.36, 0.24), 0.75, 0.1),
    "casco": material("bi_casco", (0.62, 0.58, 0.50), 0.45, 0.4),
    "carton": material("bi_carton", (0.58, 0.44, 0.27), 0.95, 0.0),
    "garrafa": material("bi_garrafa", (0.85, 0.55, 0.2), 0.1, 0.0, None, 0.0, 0.45),
    # --- Lo nuevo de las colosales ---
    "planta": material("bi_planta", (0.18, 0.55, 0.16), 0.8, 0.0),
    "planta_clara": material("bi_planta_clara", (0.42, 0.75, 0.22), 0.8, 0.0),
    "magenta": material("bi_magenta", (1.0, 0.3, 0.85), 0.3, 0.0, (1.0, 0.25, 0.8), 3.5),
    "agua": material("bi_agua", (0.25, 0.55, 0.65), 0.05, 0.0, (0.05, 0.15, 0.2), 0.6, 0.6),
    "lava": material("bi_lava", (1.0, 0.25, 0.04), 0.4, 0.0, (1.0, 0.22, 0.02), 9.0),
    "neumatico": material("bi_neumatico", (0.06, 0.055, 0.05), 0.9, 0.0),
    "chapa_faccion": material("bi_chapa_faccion", (0.86, 0.42, 0.08), 0.5, 0.3),
}
MT = K["MT"]

# Que las piezas salgan como bi_* (las funciones del kit les ponen est_*).
_objeto_est = K["G"].objeto


def _objeto_bi(self, nombre):
    return _objeto_est(self, nombre.replace("est_", "bi_", 1))


K["G"].objeto = _objeto_bi

G = K["G"]
caja_lado = K["caja_lado"]
tubo_lado = K["tubo_lado"]
tramos = K["tramos"]
marco_panel = K["marco_panel"]
franjas_peligro = K["franjas_peligro"]
lampara_jaula = K["lampara_jaula"]
marco_local = K["marco_local"]
marco_pared = K["marco_pared"]
caja_t = K["caja_t"]
tubo_t = K["tubo_t"]
monitor = K["monitor"]
consola_mando = K["consola_mando"]
contenido_pantalla = K["contenido_pantalla"]
CELDA = K["CELDA"]
E = K["E"]
PUERTA_A = K["PUERTA_A"]
PUERTA_H = K["PUERTA_H"]

ALTO_C = 8.0            # techo de las colosales
MC = 1.5 * CELDA        # 12: medio lado
TECHO_C = ALTO_C - 0.35
CENTROS = (-CELDA, 0.0, CELDA)   # centros de celda (y de los huecos de puerta) a lo largo de cada pared


# ------------------------------------------------------------ la cascara de una colosal
def muro_colosal(g, lado, acento="chapa_faccion"):
    """Una pared de 24 m con tres huecos de puerta (uno por celda), contrafuertes de hormigon, la
    franja guia, paneles grandes, banderolas de faccion y una pasarela alta de decorado."""
    z0, z1 = -MC, -MC + E
    huecos = [(c - PUERTA_A, c + PUERTA_A) for c in CENTROS]
    for (a, b) in tramos(-MC, MC, huecos):
        caja_lado(g, lado, a, b, 0, ALTO_C, z0, z1, "panel", True)
    for (a, b) in huecos:
        caja_lado(g, lado, a, b, PUERTA_H, ALTO_C, z0, z1, "panel", True)
    hs = [(a - 0.16, b + 0.16) for (a, b) in huecos]
    for (a, b) in tramos(-MC + E, MC - E, hs):
        caja_lado(g, lado, a, b, 0.0, 1.2, z1, z1 + 0.04, "zocalo")
        caja_lado(g, lado, a, b, 1.2, 1.26, z1, z1 + 0.06, "marco")
        caja_lado(g, lado, a, b, 1.26, TECHO_C, z1, z1 + 0.015, "pared_alta")
        caja_lado(g, lado, a, b, 1.42, 1.56, z1 + 0.015, z1 + 0.03, "guia")
        caja_lado(g, lado, a, b, 0.0, 0.12, z1 + 0.04, z1 + 0.06, "negro")
    # Contrafuertes de hormigon entre los huecos y en las esquinas (sin colision: pegados a la pared,
    # 25 cm, no estorban el paso, que va por el centro de cada celda).
    for x in (-11.2, -4.0, 4.0, 11.2):
        caja_lado(g, lado, x - 0.35, x + 0.35, 0, ALTO_C, z1, z1 + 0.25, "hormigon")
        caja_lado(g, lado, x - 0.42, x + 0.42, 0, 0.5, z1, z1 + 0.32, "zocalo")
        caja_lado(g, lado, x - 0.36, x + 0.36, 5.6, 5.75, z1 + 0.25, z1 + 0.3, "guia")
        lampara_jaula(g, lado, x, 3.4, z1 + 0.25)
    # Paneles grandes enmarcados entre contrafuertes.
    for (a, b) in ((-10.6, -9.6), (-6.4, -4.7), (-3.3, -1.6), (1.6, 3.3), (4.7, 6.4), (9.6, 10.6)):
        marco_panel(g, lado, a, b, 1.9, 4.6, z1 + 0.015)
    # Banderolas de la faccion colgadas entre los huecos, sobre la pasarela.
    for x in (-4.0, 4.0):
        caja_lado(g, lado, x - 0.8, x + 0.8, 5.9, 7.6, z1 + 0.26, z1 + 0.29, acento)
        caja_lado(g, lado, x - 0.8, x + 0.8, 7.55, 7.65, z1 + 0.25, z1 + 0.32, "metal")
        for k in range(3):
            caja_lado(g, lado, x - 0.5, x + 0.5, 6.4 + k * 0.32, 6.5 + k * 0.32, z1 + 0.29, z1 + 0.3, "negro")
    # Marcos de los tres huecos, con franjas de peligro y la luz de encima.
    for c in CENTROS:
        caja_lado(g, lado, c - PUERTA_A - 0.18, c - PUERTA_A, 0, PUERTA_H + 0.18, z1, z1 + 0.08, "metal")
        caja_lado(g, lado, c + PUERTA_A, c + PUERTA_A + 0.18, 0, PUERTA_H + 0.18, z1, z1 + 0.08, "metal")
        caja_lado(g, lado, c - PUERTA_A - 0.18, c + PUERTA_A + 0.18, PUERTA_H, PUERTA_H + 0.18, z1, z1 + 0.08, "metal")
        franjas_peligro(g, lado, c - PUERTA_A - 0.16, c - PUERTA_A - 0.02, 0.0, PUERTA_H, z1 + 0.08)
        franjas_peligro(g, lado, c + PUERTA_A + 0.02, c + PUERTA_A + 0.16, 0.0, PUERTA_H, z1 + 0.08)
        caja_lado(g, lado, c - 0.9, c + 0.9, PUERTA_H + 0.25, PUERTA_H + 0.32, z1, z1 + 0.05, "luz")
    # Pasarela alta a lo largo de la pared (decorado), con barandilla y mensulas.
    zc = z1 + 1.3
    caja_lado(g, lado, -MC + E, MC - E, 4.35, 4.45, z1, zc, "rejilla")
    caja_lado(g, lado, -MC + E, MC - E, 4.3, 4.35, zc - 0.05, zc, "amarillo")
    for x in range(-11, 12, 2):
        caja_lado(g, lado, x - 0.03, x + 0.03, 4.45, 5.5, zc - 0.05, zc, "metal")
        tubo_lado(g, lado, (x, 4.3, z1), (x, 3.7, z1), 0.04, "metal", 6)
        tubo_lado(g, lado, (x, 3.7, z1), (x, 4.3, zc - 0.1), 0.03, "metal", 6)
    for y in (5.0, 5.5):
        tubo_lado(g, lado, (-MC + E, y, zc - 0.03), (MC - E, y, zc - 0.03), 0.025, "amarillo", 6)
    # Conductos gruesos bajo el techo.
    tubo_lado(g, lado, (-MC + E, 7.0, z1 + 0.35), (MC - E, 7.0, z1 + 0.35), 0.2, "tuberia", 12)
    tubo_lado(g, lado, (-MC + E, 7.45, z1 + 0.8), (MC - E, 7.45, z1 + 0.8), 0.1, "tuberia_roja", 8)


def base_colosal(g, suelo="hormigon"):
    g.caja(-MC, MC, -0.2, 0.0, -MC, MC, "suelo", True)
    g.caja(-MC, MC, ALTO_C, ALTO_C + 0.2, -MC, MC, "panel_osc", True)
    L = MC - E
    if suelo == "hormigon":
        g.caja(-L, L, 0.0, 0.004, -L, L, "hormigon")
        for k in range(-10, 11, 2):
            g.caja(k - 0.02, k + 0.02, 0.004, 0.008, -L, L, "negro")
            g.caja(-L, L, 0.004, 0.008, k - 0.02, k + 0.02, "negro")
    else:
        g.caja(-L, L, 0.0, 0.004, -L, L, suelo)
    # Las calles pintadas de puerta a puerta (las cruces de paso de las celdas).
    for c in CENTROS:
        for s in (-1, 1):
            g.caja(c + s * 1.25 - 0.05, c + s * 1.25 + 0.05, 0.0, 0.012, -L, L, "amarillo")
            g.caja(-L, L, 0.0, 0.012, c + s * 1.25 - 0.05, c + s * 1.25 + 0.05, "amarillo")
    # Techo: cerchas de acero y campanas de luz sobre cada centro de celda.
    for x in (-10.0, -6.0, -2.0, 2.0, 6.0, 10.0):
        g.caja(x - 0.15, x + 0.15, TECHO_C, ALTO_C, -L, L, "panel_osc")
        g.caja(x - 0.24, x + 0.24, TECHO_C - 0.1, TECHO_C, -L, L, "marco")
        for z in range(-11, 12, 2):
            g.tubo((x, TECHO_C, z), (x, ALTO_C, z + 1), 0.035, "metal", 5)
    for x in CENTROS:
        for z in CENTROS:
            g.tubo((x, TECHO_C, z), (x, 6.3, z), 0.02, "negro", 4)
            g.cil(x, 5.85, z, 0.65, 0.15, 0.45, "carcasa", 16)
            g.cil(x, 5.83, z, 0.48, 0.48, 0.03, "luz", 16)
    for lado in range(4):
        muro_colosal(g, lado)


def cuadrantes(celdas=None):
    """Los centros de los cuadrantes de cada celda (a 2,6 m del centro de la celda en x y z), menos
    las esquinas de fuera de las celdas de esquina (donde van las cajas de botin)."""
    out = []
    for cx in CENTROS:
        for cz in CENTROS:
            if celdas is not None and (cx, cz) not in celdas:
                continue
            for sx in (-1, 1):
                for sz in (-1, 1):
                    x, z = cx + sx * 2.6, cz + sz * 2.6
                    if abs(cx) > 1 and abs(cz) > 1 and sx * cx > 0 and sz * cz > 0:
                        continue
                    out.append((x, z, cx, cz))
    return out


# ------------------------------------------------------------ las cinco colosales
def sala_mando_central(variante):
    g = G()
    azar = random.Random(1100 + variante)
    base_colosal(g, "baldosa_b")
    # La mesa holografica: grande, con el planeta y la base encima.
    g.cil(0, 0.0, 0, 1.35, 1.1, 1.0, "carcasa_osc", 32, solido=True)
    g.cil(0, 0.0, 0, 1.42, 1.42, 0.1, "negro", 32)
    g.cil(0, 1.0, 0, 1.3, 1.3, 0.07, "marco", 32)
    g.cil(0, 1.07, 0, 1.22, 1.22, 0.01, "pant_fondo", 32)
    for r in (1.18, 0.8, 0.45):
        g.p.anillo(0, 0, 1.085, r, 0.012, g.i("pant_linea"), seg=40, plano="xy")
    g.cil(0, 1.08, 0, 0.1, 0.5, 0.35, "holo", 20)
    g.p.esfera(0, 0, 2.35, 0.75, g.i("holo"), lados=20, anillos=12)
    g.p.anillo(0, 0, 2.35, 1.05, 0.02, g.i("pant_linea"), seg=48, plano="xy")
    g.p.anillo(0, 0, 2.35, 1.2, 0.012, g.i("holo"), seg=48, plano="xy")
    # La base en miniatura junto al planeta: bloques ambar.
    for (a, b, h) in ((0.9, 0.2, 0.2), (1.1, 0.4, 0.12), (0.95, -0.15, 0.3), (1.2, 0.05, 0.08)):
        g.caja(a - 0.07, a + 0.07, 1.6, 1.6 + h, b - 0.07, b + 0.07, "holo")
    # El anillo de puestos alrededor (en los cuadrantes del centro), mirando a la mesa.
    for sx in (-1, 1):
        for sz in (-1, 1):
            consola_mando(g, sx * 2.5, sz * 2.5, azar)
            g.cajas.append([sx * 2.5, 0.5, sz * 2.5, 1.3, 1.0, 1.3])
    # Puestos tacticos y mesas de mapas en los cuadrantes de las celdas de los lados.
    for (x, z, cx, cz) in cuadrantes([(c, d) for c in CENTROS for d in CENTROS if (c, d) != (0.0, 0.0)]):
        if azar.random() < 0.45:
            # Mesa de mapas con el plano iluminado.
            g.caja(x - 0.9, x + 0.9, 0.0, 0.9, z - 0.7, z + 0.7, "carcasa_osc", True)
            g.caja(x - 0.85, x + 0.85, 0.9, 0.93, z - 0.65, z + 0.65, "pant_fondo")
            for k in range(4):
                g.caja(x - 0.7, x - 0.7 + azar.uniform(0.4, 1.3), 0.935, 0.94, z - 0.5 + k * 0.3, z - 0.47 + k * 0.3, "pant_linea")
        else:
            consola_mando(g, x, z, azar)
            g.cajas.append([x, 0.5, z, 1.3, 1.0, 1.3])
    # La pantalla tactica gigante en la pared N, y la pasarela del oficial delante (decorado, arriba).
    T = marco_pared(0, 0.3, MC)
    caja_t(g, T, -7.0, 7.0, 2.2, 6.6, 0.0, 0.12, "carcasa_osc")
    caja_t(g, T, -6.8, 6.8, 2.4, 6.4, 0.12, 0.14, "pant_fondo")
    for k in range(9):
        caja_t(g, T, -6.5 + k * 1.6, -6.4 + k * 1.6, 2.6, 6.2, 0.14, 0.15, "pant_tenue")
    contenido_pantalla(g, T, -6.5, -1.0, 2.6, 6.2, 0.15, "mapa", azar)
    contenido_pantalla(g, T, 1.0, 6.5, 2.6, 6.2, 0.15, "radar", azar)
    caja_t(g, T, -3.0, 3.0, 6.7, 7.2, 0.0, 0.3, "chapa_faccion")
    # Focos rojos de alerta en las esquinas.
    for sx in (-1, 1):
        for sz in (-1, 1):
            g.cil(sx * 11.2, 6.4, sz * 11.2, 0.22, 0.18, 0.3, "rojo", 12)
    return g.objeto("est_mando_central_v%d" % variante)


def buggy(g, x, z, giro, azar):
    """Un buggy del desierto aparcado: chasis, jaula antivuelco, cuatro ruedas grandes. Cabe en 2 x 1,6."""
    T = marco_local(x, 0.0, z, giro)
    caja_t(g, T, -0.7, 0.7, 0.45, 0.8, -0.95, 0.95, "chapa_faccion")
    caja_t(g, T, -0.6, 0.6, 0.8, 1.0, -0.2, 0.6, "carcasa_osc")
    caja_t(g, T, -0.65, 0.65, 0.8, 0.9, -0.95, -0.55, "carcasa")
    for sx in (-1, 1):
        tubo_t(g, T, (sx * 0.6, 0.8, -0.35), (sx * 0.5, 1.6, -0.1), 0.04, "metal", 6)
        tubo_t(g, T, (sx * 0.5, 1.6, -0.1), (sx * 0.5, 1.6, 0.65), 0.04, "metal", 6)
        tubo_t(g, T, (sx * 0.5, 1.6, 0.65), (sx * 0.6, 0.8, 0.85), 0.04, "metal", 6)
        for sz in (-0.7, 0.7):
            p = T(sx * 0.78, 0.38, sz)
            g.p.tubo((p[0] - 0.15 * math.cos(giro), -(p[2] + 0.15 * math.sin(giro)), p[1]),
                     (p[0] + 0.15 * math.cos(giro), -(p[2] - 0.15 * math.sin(giro)), p[1]),
                     0.38, 0.38, g.i("neumatico"), lados=14)
    tubo_t(g, T, (-0.5, 1.6, 0.25), (0.5, 1.6, 0.25), 0.04, "metal", 6)
    caja_t(g, T, -0.3, 0.3, 1.0, 1.25, 0.95, 1.05, "rojo")


def sala_garaje(variante):
    g = G()
    azar = random.Random(1200 + variante)
    base_colosal(g)
    # Plataforma elevadora en el centro (tijera bajada).
    g.cil(0, 0.0, 0, 1.3, 1.3, 0.25, "amarillo", 24, solido=True)
    g.cil(0, 0.25, 0, 1.2, 1.2, 0.06, "rejilla", 24)
    for k in range(8):
        a = k * math.pi / 4
        g.p.caja_rot(math.cos(a) * 1.15, -math.sin(a) * 1.15, 0.0, 0.25, 0.08, 0.26, -a, g.i("negro"))
    # Buggies en los cuadrantes de las celdas de los lados, bancos y bidones en el resto.
    for (x, z, cx, cz) in cuadrantes([(c, d) for c in CENTROS for d in CENTROS if (c, d) != (0.0, 0.0)]):
        r = azar.random()
        if r < 0.5:
            buggy(g, x, z, azar.choice([0.0, math.pi / 2, math.pi, -math.pi / 2]) + azar.uniform(-0.15, 0.15), azar)
            g.cajas.append([round(x, 3), 0.75, round(z, 3), 1.9, 1.5, 1.9])
        elif r < 0.75:
            # Banco de herramientas con su panel perforado.
            g.caja(x - 0.9, x + 0.9, 0.0, 0.9, z - 0.45, z + 0.45, "carcasa_osc", True)
            g.caja(x - 0.95, x + 0.95, 0.9, 0.96, z - 0.5, z + 0.5, "madera")
            g.caja(x - 0.9, x + 0.9, 0.96, 2.0, z + 0.4, z + 0.45, "corcho")
            for k in range(7):
                xx = x - 0.75 + k * 0.25
                g.caja(xx - 0.03, xx + 0.03, 1.2 + azar.uniform(0, 0.5), 1.9, z + 0.35, z + 0.4,
                       azar.choice(["rojo", "metal", "amarillo"]))
        else:
            # Bidones de combustible en palet.
            g.caja(x - 0.9, x + 0.9, 0.0, 0.14, z - 0.9, z + 0.9, "madera", True)
            for bx in (-0.45, 0.45):
                for bz in (-0.45, 0.45):
                    g.cil(x + bx, 0.14, z + bz, 0.38, 0.38, 1.1, azar.choice(["tuberia_roja", "chapa_faccion", "oxido"]), 14,
                          solido=False)
            g.cajas.append([round(x, 3), 0.62, round(z, 3), 1.8, 1.24, 1.8])
    # La GRUA PORTICO: dos railes en lo alto de las paredes E y O, el puente de lado a lado y el carro
    # con su gancho, que sostiene un contenedor a 4 m (todo por encima de la cabeza, sin colision).
    for sx in (-1, 1):
        x = sx * (MC - 0.6)
        g.caja(x - 0.25, x + 0.25, 6.4, 6.7, -MC + E, MC - E, "amarillo")
        for z in range(-10, 11, 4):
            g.caja(x - 0.2 * sx, x + 0.35 * sx, 6.0, 6.4, z - 0.15, z + 0.15, "metal")
    zp = 2.5
    g.caja(-MC + 0.4, MC - 0.4, 6.7, 7.3, zp - 0.4, zp + 0.4, "amarillo")
    for k in range(-11, 12, 1):
        g.caja(k - 0.04, k + 0.04, 6.75, 7.25, zp - 0.42, zp - 0.38, "negro")
    for sx in (-1, 1):
        g.caja(sx * (MC - 0.6) - 0.4, sx * (MC - 0.6) + 0.4, 6.6, 7.4, zp - 0.6, zp + 0.6, "carcasa_osc")
    g.caja(-4.6, -3.4, 6.3, 6.75, zp - 0.5, zp + 0.5, "carcasa_osc")
    for dz in (-0.3, 0.3):
        g.tubo((-4.0, 6.3, zp + dz), (-4.0, 4.6, zp + dz * 0.4), 0.02, "metal", 4)
    g.caja(-4.3, -3.7, 4.4, 4.6, zp - 0.3, zp + 0.3, "amarillo")
    # El contenedor colgado (2,4 x 2,4 x 5 m), a 2,4 m del suelo: se pasa por debajo.
    g.caja(-5.2, -2.8, 2.4, 4.4, zp - 2.5, zp + 2.5, "chapa_faccion")
    for k in range(-2, 3):
        g.caja(-5.22, -2.78, 2.45, 4.35, zp + k - 0.04, zp + k + 0.04, "oxido")
    g.caja(-5.25, -2.75, 2.4, 2.5, zp - 2.55, zp + 2.55, "negro")
    # Rampas de acceso de vehiculos pintadas junto a la pared S.
    for k in range(6):
        x = -9.0 + k * 0.6
        g.caja(x, x + 0.3, 0.0, 0.015, MC - 2.0, MC - 0.4, "amarillo" if k % 2 == 0 else "negro")
    return g.objeto("est_garaje_v%d" % variante)


def litera(g, x, z, giro, azar):
    """Litera doble con colchones, escalerilla y la manta revuelta. Cabe en 2 x 1."""
    T = marco_local(x, 0.0, z, giro)
    for sx in (-1, 1):
        for sz in (-1, 1):
            caja_t(g, T, sx * 0.95 - 0.04, sx * 0.95 + 0.04, 0.0, 1.95, sz * 0.42 - 0.04, sz * 0.42 + 0.04, "metal")
    for y in (0.35, 1.3):
        caja_t(g, T, -0.98, 0.98, y, y + 0.07, -0.45, 0.45, "verde_militar")
        caja_t(g, T, -0.92, 0.92, y + 0.07, y + 0.2, -0.4, 0.4, "tela")
        caja_t(g, T, 0.55, 0.88, y + 0.2, y + 0.3, -0.35, 0.35, "blanco")
        caja_t(g, T, -0.9, azar.uniform(-0.2, 0.3), y + 0.2, y + 0.24, -0.42, 0.42, "chapa_faccion")
    for k in range(4):
        caja_t(g, T, -0.98, -0.94, 0.4 + k * 0.3, 0.44 + k * 0.3, 0.42, 0.55, "metal")


def sala_barracones(variante):
    g = G()
    azar = random.Random(1300 + variante)
    base_colosal(g, "baldosa_a")
    # La mesa larga del rancho en el centro, con sus bancos.
    g.caja(-1.2, 1.2, 0.0, 0.78, -0.5, 0.5, "madera", True)
    g.caja(-1.25, 1.25, 0.74, 0.8, -0.55, 0.55, "madera")
    for s in (-1, 1):
        g.caja(-1.1, 1.1, 0.0, 0.45, s * 0.85 - 0.18, s * 0.85 + 0.18, "madera")
    for k in range(5):
        x = -0.9 + k * 0.45
        g.cil(x, 0.8, azar.uniform(-0.3, 0.3), 0.06, 0.06, 0.1, azar.choice(["metal", "blanco"]), 10)
    # Literas en los cuadrantes; en algunos, taquillas dobles.
    for (x, z, cx, cz) in cuadrantes([(c, d) for c in CENTROS for d in CENTROS if (c, d) != (0.0, 0.0)]):
        if azar.random() < 0.75:
            litera(g, x, z, 0.0 if abs(cz) > abs(cx) else math.pi / 2, azar)
            g.cajas.append([round(x, 3), 1.0, round(z, 3)] + ([2.0, 2.0, 1.0] if abs(cz) > abs(cx) else [1.0, 2.0, 2.0]))
        else:
            g.caja(x - 0.9, x + 0.9, 0.0, 2.0, z - 0.3, z + 0.3, "verde_militar", True)
            for k in range(4):
                xx = x - 0.9 + k * 0.45
                g.caja(xx + 0.02, xx + 0.43, 0.05, 1.95, z + 0.3, z + 0.32, "casco")
                g.caja(xx + 0.15, xx + 0.3, 1.5, 1.8, z + 0.32, z + 0.33, "rejilla")
    # Cuerdas de tender y ropa colgada, por encima de la cabeza.
    for z in (-4.0, 4.0):
        g.tubo((-MC + 1, 2.6, z), (MC - 1, 2.6, z), 0.008, "negro", 4)
        for k in range(10):
            x = -10.0 + k * 2.2 + azar.uniform(-0.3, 0.3)
            g.caja(x - 0.3, x + 0.3, 2.0, 2.6, z - 0.02, z + 0.02, azar.choice(["tela", "verde_militar", "blanco", "chapa_faccion"]))
    return g.objeto("est_barracones_v%d" % variante)


def tanque_cultivo(g, x, z, giro, azar):
    """Una bandeja de cultivo hidroponico con plantas y su lampara magenta encima. Cabe en 2 x 1."""
    T = marco_local(x, 0.0, z, giro)
    caja_t(g, T, -0.95, 0.95, 0.0, 0.85, -0.45, 0.45, "carcasa")
    caja_t(g, T, -0.9, 0.9, 0.85, 0.88, -0.4, 0.4, "agua")
    for k in range(12):
        px = -0.8 + (k % 6) * 0.32
        pz = -0.2 if k < 6 else 0.2
        h = azar.uniform(0.25, 0.6)
        p = T(px, 0.88, pz)
        g.p.esfera(p[0], -p[2], p[1] + h * 0.6, 0.14 + h * 0.15, g.i(azar.choice(["planta", "planta_clara"])), lados=6, anillos=4, achat=1.3)
        g.tubo(p, (p[0], p[1] + h * 0.5, p[2]), 0.015, "planta", 4)
    # Lampara de cultivo colgada: barra magenta.
    caja_t(g, T, -0.9, 0.9, 2.2, 2.28, -0.15, 0.15, "carcasa_osc")
    caja_t(g, T, -0.85, 0.85, 2.17, 2.2, -0.1, 0.1, "magenta")
    for sx in (-0.8, 0.8):
        tubo_t(g, T, (sx, 2.28, 0.0), (sx, 3.6, 0.0), 0.01, "negro", 4)


def sala_hidroponia(variante):
    g = G()
    azar = random.Random(1400 + variante)
    base_colosal(g, "rejilla")
    # El deposito de agua del centro, con su escalerilla y las tuberias que salen hacia el techo.
    g.cil(0, 0.0, 0, 1.3, 1.3, 2.4, "carcasa", 32, solido=True)
    g.cil(0, 2.4, 0, 1.3, 0.9, 0.4, "carcasa", 32)
    for y in (0.6, 1.4, 2.2):
        g.p.anillo(0, 0, y, 1.32, 0.04, g.i("metal"), seg=32, plano="xy")
    g.caja(-0.25, 0.25, 0.4, 2.0, 1.3, 1.34, "agua")
    for a in (0.0, math.pi / 2, math.pi, 3 * math.pi / 2):
        g.tubo((math.cos(a) * 0.6, 2.8, math.sin(a) * 0.6), (math.cos(a) * 0.6, 6.8, math.sin(a) * 0.6), 0.1, "tuberia", 10)
    # Bandejas de cultivo en los cuadrantes, en hileras.
    for (x, z, cx, cz) in cuadrantes([(c, d) for c in CENTROS for d in CENTROS if (c, d) != (0.0, 0.0)]):
        giro = 0.0 if abs(cz) > abs(cx) else math.pi / 2
        tanque_cultivo(g, x, z, giro, azar)
        g.cajas.append([round(x, 3), 0.44, round(z, 3)] + ([1.9, 0.88, 0.9] if giro == 0.0 else [0.9, 0.88, 1.9]))
    # Riego: tuberias finas por el techo con goteros.
    for z in (-8.0, 0.0, 8.0):
        for s in (-1, 1):
            g.tubo((-MC + 1, 3.7, z + s * 2.6), (MC - 1, 3.7, z + s * 2.6), 0.035, "tuberia", 6)
    # Luz magenta suave en lo alto: paneles grandes en el techo.
    for x in (-8.0, 8.0):
        for z in (-8.0, 8.0):
            g.caja(x - 1.5, x + 1.5, TECHO_C - 0.15, TECHO_C - 0.1, z - 1.5, z + 1.5, "magenta")
    return g.objeto("est_hidroponia_v%d" % variante)


def sala_nucleo_geotermico(variante):
    g = G()
    azar = random.Random(1500 + variante)
    base_colosal(g)
    # El pozo: un anillo de rejilla en el suelo alrededor de la columna y el resplandor de abajo.
    g.p.anillo(0, 0, 0.01, 1.9, 0.06, g.i("amarillo"), seg=48, plano="xy")
    for k in range(12):
        a = k * math.pi / 6
        g.p.caja_rot(math.cos(a) * 1.65, -math.sin(a) * 1.65, 0.0, 0.5, 0.08, 0.02, -a, g.i("lava"))
    # La columna: incandescente, de suelo a techo, con camisa de acero a trozos.
    g.cil(0, 0.0, 0, 1.25, 1.25, ALTO_C, "lava", 24, solido=True)
    for y0 in (0.0, 1.6, 3.4, 5.2, 6.8):
        g.cil(0, y0, 0, 1.38, 1.38, 0.5, "metal", 24)
        for k in range(8):
            a = k * math.pi / 4
            g.p.caja_rot(math.cos(a) * 1.38, -math.sin(a) * 1.38, y0 - 0.05, 0.12, 0.25, 0.6, -a, g.i("panel_osc"))
    # Anillos de refrigeracion alrededor, por encima de la cabeza, sujetos por radios.
    for y, r in ((3.0, 3.2), (5.2, 4.2)):
        g.p.anillo(0, 0, y, r, 0.12, g.i("tuberia"), seg=48, plano="xy", lados=8)
        for k in range(6):
            a = k * math.pi / 3 + 0.3
            g.tubo((math.cos(a) * 1.4, y, math.sin(a) * 1.4), (math.cos(a) * r, y, math.sin(a) * r), 0.07, "metal", 6)
    # Tuberias gruesas del nucleo a las cuatro paredes, por el techo.
    for a in (0.0, math.pi / 2, math.pi, 3 * math.pi / 2):
        g.tubo((math.cos(a) * 1.4, 6.4, math.sin(a) * 1.4), (math.cos(a) * (MC - 0.6), 6.4, math.sin(a) * (MC - 0.6)), 0.3,
               "tuberia_roja", 12)
    # Intercambiadores de calor y consolas en los cuadrantes.
    for (x, z, cx, cz) in cuadrantes([(c, d) for c in CENTROS for d in CENTROS if (c, d) != (0.0, 0.0)]):
        if azar.random() < 0.6:
            g.cil(x, 0.0, z, 0.8, 0.8, 3.2, "carcasa", 20, solido=True)
            g.cil(x, 3.2, z, 0.8, 0.4, 0.4, "carcasa", 20)
            for y in (0.6, 1.6, 2.6):
                g.p.anillo(x, -z, y, 0.82, 0.04, g.i("chapa_faccion"), seg=24, plano="xy")
            g.tubo((x, 3.6, z), (x, 6.4, z), 0.12, "tuberia", 8)
            g.caja(x - 0.3, x + 0.3, 1.2, 1.6, z + 0.79, z + 0.83, "pant_ambar")
        else:
            consola_mando(g, x, z, azar)
            g.cajas.append([x, 0.5, z, 1.3, 1.0, 1.3])
    # Vapor de las juntas (lo anima el cliente).
    g.efecto("vapor", 1.4, 3.6, 0.0, 1.0, 0.2, 0.0)
    g.efecto("vapor", -1.4, 5.5, 0.3, -1.0, 0.1, 0.0)
    return g.objeto("est_nucleo_geotermico_v%d" % variante)


COLOSALES = {"mando_central": sala_mando_central, "garaje": sala_garaje, "barracones": sala_barracones,
             "hidroponia": sala_hidroponia, "nucleo_geotermico": sala_nucleo_geotermico}


def construye_todo():
    obs = []
    # Las bases estan en uso: siempre la variante 0, enteras (TEMA_BASE de
    # server/estaciones.js tiene decadencia 0,12: nunca sale otra).
    for v in (0,):
        for mod, masc in K["PASILLOS"].items():
            obs.append(K["pasillo"](masc, "est_%s_v%d" % (mod, v), v))
        for mod, fn in K["SALAS"].items():
            obs.append(fn(v))
        for mod, fn in COLOSALES.items():
            ob = fn(v)
            K["ALTOS"][ob.name] = ALTO_C
            obs.append(ob)
    obs.append(K["puerta"]())
    obs.append(K["pared_cierre"]())
    obs.append(K["evacuacion"]())
    return obs


def genera_todo():
    obs = construye_todo()
    res = []
    for ob in obs:
        res.append((ob.name, K["exporta"](ob, ob.name), len(ob.data.polygons)))
    datos = {"celda": CELDA, "alto": K["ALTO"], "piezas": K["COLISIONES"], "fx": K["FX"], "huecos": K["HUECOS"],
             "altos": K["ALTOS"]}
    for ruta in (os.path.join(SALIDA, "colisiones.json"), r"E:\naves mmo\server\base_interior_colisiones.json"):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[KIT] %-30s %4d KB  %5d caras" % (nombre, kb, caras))
