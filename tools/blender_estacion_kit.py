# KIT DE LAS ESTACIONES ABANDONADAS: un modulo por tipo de celda del generador del servidor
# (server/estaciones.js), exportados a client/assets/estacion/est_<modulo>_v<variante>.glb, mas la
# hoja de puerta (est_puerta), el tapon de hueco (est_pared_cierre) y la compuerta de evacuacion del
# puente (est_evacuacion).
#
#     E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_estacion_kit.py"
#
# COORDENADAS: como blender_metro.py, todo se escribe en ejes de GODOT (x, y arriba, z) y en metros.
# Una celda mide CELDA x CELDA con su centro en el origen y el suelo en y=0. Lados: N es -z, E +x,
# S +z, O -x. El modulo es el CANONICO (giro 0); el juego lo gira. Los pasillos canonicos son los de
# estaciones.js: recto N-S, esquina N-E, T N-E-S, cruz.
#
# COLISION: cada caja que se escribe con solido=True se apunta tambien en colisiones.json, en las
# mismas coordenadas. El juego no hornea mallas (el trimesh del casco costo 6 fps): usa estas cajas,
# y el servidor las mismas para saber que tapa un disparo.
#
# EL DETALLE (inspirado en las instalaciones de Black Mesa): pared de dos tonos con zocalo oscuro y
# paneles enmarcados arriba, una franja guia de color, tuberias con abrazaderas bajo el techo, falso
# techo de placas con luminarias fluorescentes, marcos de puerta con franjas de peligro y luz de
# emergencia, suelos de baldosa, hormigon o chapa segun la sala. TODO ese detalle va SIN colision y
# pegado a paredes y techo: las cajas solidas son las mismas de siempre, y con ellas las rutas de
# los enemigos, los disparos y las pruebas.
#
# LAS VARIANTES (0 entera, 1 dañada, 2 destrozada) quitan placas del techo, descuelgan luminarias y
# cables, tiran escombros por el suelo y marcan fugas: todo sin colision. Donde hay una tuberia rota
# o un cable pelado se apunta un efecto en colisiones.json ("fx": vapor, chispas) que el cliente
# anima.

import bpy
import bmesh
import json
import math
import os
import random

_ruta_base = r"E:\naves mmo\tools\blender_decoracion.py"
_texto = open(_ruta_base, encoding="utf-8").read()
_corte = _texto.index("# id, funcion, nombre, categoria")
_espacio = {}
exec(_texto[:_corte], _espacio)
material = _espacio["material"]
Pieza = _espacio["Pieza"]

SALIDA = r"E:\naves mmo\client\assets\estacion"
os.makedirs(SALIDA, exist_ok=True)

CELDA = 8.0
M = CELDA / 2          # 4: el borde de la celda
E = 0.15               # media pared: la otra media es de la celda vecina
ALTO = 4.0             # techo de las salas
PUERTA_A = 1.2         # medio ancho del hueco de puerta (2,4)
PUERTA_H = 2.8
PAS = 1.6              # medio ancho util de un pasillo (3,2)
PAS_H = 3.2            # techo de los pasillos
PARED = 0.3            # grosor de las paredes de pasillo
TECHO_FALSO = 3.62     # el falso techo de placas de las salas

# El material "es_luz" es el que el juego tiñe con el color del tema: cada estacion luce distinta
# con las mismas mallas.
MT = {
    "panel": material("es_panel", (0.34, 0.36, 0.39), 0.65, 0.3),
    "panel_osc": material("es_panel_osc", (0.17, 0.18, 0.21), 0.6, 0.4),
    "suelo": material("es_suelo", (0.12, 0.13, 0.14), 0.8, 0.5),
    "rejilla": material("es_rejilla", (0.22, 0.23, 0.24), 0.5, 0.8),
    "metal": material("es_metal", (0.45, 0.47, 0.50), 0.35, 0.9),
    "amarillo": material("es_amarillo", (0.80, 0.58, 0.05), 0.6),
    "negro": material("es_negro", (0.03, 0.03, 0.035), 0.8),
    "luz": material("es_luz", (0.9, 0.95, 1.0), 0.4, 0.0, (0.9, 0.95, 1.0), 3.0),
    "pantalla": material("es_pantalla", (0.2, 0.7, 1.0), 0.3, 0.0, (0.15, 0.6, 1.0), 2.2),
    "rojo": material("es_rojo", (0.9, 0.1, 0.08), 0.3, 0.0, (1.0, 0.08, 0.05), 2.5),
    "verde": material("es_verde", (0.3, 1.0, 0.5), 0.3, 0.0, (0.2, 1.0, 0.45), 2.2),
    "nucleo": material("es_nucleo", (1.0, 0.5, 0.15), 0.3, 0.0, (1.0, 0.45, 0.1), 4.0),
    "tela": material("es_tela", (0.22, 0.26, 0.30), 0.95),
    "oxido": material("es_oxido", (0.30, 0.16, 0.08), 0.95, 0.2),
    "cristal": material("es_cristal", (0.55, 0.75, 0.9), 0.05, 0.0, None, 0.0, 0.25),
    # --- Los de Black Mesa ---
    "zocalo": material("es_zocalo", (0.16, 0.17, 0.18), 0.7, 0.2),
    "pared_alta": material("es_pared_alta", (0.52, 0.53, 0.52), 0.75, 0.1),
    "marco": material("es_marco", (0.40, 0.42, 0.44), 0.5, 0.5),
    "guia": material("es_guia", (0.10, 0.32, 0.70), 0.6),
    "guia_naranja": material("es_guia_naranja", (0.85, 0.35, 0.05), 0.6),
    "placa_techo": material("es_placa_techo", (0.60, 0.60, 0.57), 0.9),
    "hueco_techo": material("es_hueco_techo", (0.02, 0.02, 0.025), 0.9),
    "baldosa_a": material("es_baldosa_a", (0.46, 0.45, 0.42), 0.55, 0.0),
    "baldosa_b": material("es_baldosa_b", (0.13, 0.13, 0.14), 0.55, 0.0),
    "hormigon": material("es_hormigon", (0.30, 0.30, 0.29), 0.95),
    "tuberia": material("es_tuberia", (0.33, 0.37, 0.30), 0.55, 0.6),
    "tuberia_roja": material("es_tuberia_roja", (0.45, 0.07, 0.05), 0.55, 0.4),
    "carcasa": material("es_carcasa", (0.75, 0.76, 0.74), 0.5, 0.3),
    "blanco": material("es_blanco", (0.82, 0.82, 0.80), 0.6),
    # --- Pantallas con contenido (fondo oscuro, lineas encendidas) y lo de las salas nuevas ---
    "pant_fondo": material("es_pant_fondo", (0.01, 0.03, 0.04), 0.2, 0.0, (0.01, 0.07, 0.09), 1.0),
    "pant_linea": material("es_pant_linea", (0.3, 0.9, 1.0), 0.3, 0.0, (0.25, 0.85, 1.0), 3.5),
    "pant_ambar": material("es_pant_ambar", (1.0, 0.6, 0.15), 0.3, 0.0, (1.0, 0.55, 0.1), 3.5),
    "pant_verde": material("es_pant_verde", (0.3, 1.0, 0.45), 0.3, 0.0, (0.25, 1.0, 0.4), 3.0),
    "pant_tenue": material("es_pant_tenue", (0.1, 0.3, 0.35), 0.3, 0.0, (0.06, 0.25, 0.3), 1.2),
    "holo": material("es_holo", (0.3, 0.8, 1.0), 0.2, 0.0, (0.2, 0.7, 1.0), 2.5, 0.35),
    "carcasa_osc": material("es_carcasa_osc", (0.11, 0.115, 0.125), 0.45, 0.4),
    "tecla": material("es_tecla", (0.55, 0.56, 0.55), 0.6, 0.0),
    "beis": material("es_beis", (0.72, 0.68, 0.58), 0.6, 0.0),
    "madera": material("es_madera", (0.36, 0.25, 0.16), 0.75, 0.0),
    "corcho": material("es_corcho", (0.55, 0.4, 0.25), 0.95, 0.0),
    "pizarra": material("es_pizarra", (0.88, 0.9, 0.9), 0.3, 0.0),
    "muestra": material("es_muestra", (0.3, 0.9, 0.4), 0.3, 0.0, (0.2, 0.8, 0.3), 1.8, 0.7),
    "verde_militar": material("es_verde_militar", (0.2, 0.25, 0.15), 0.7, 0.1),
    "casco": material("es_casco", (0.62, 0.64, 0.66), 0.45, 0.4),
    "carton": material("es_carton", (0.55, 0.42, 0.26), 0.95, 0.0),
    "garrafa": material("es_garrafa", (0.4, 0.65, 0.9), 0.1, 0.0, None, 0.0, 0.45),
}

COLISIONES = {}
FX = {}
# Que lados CANONICOS de cada pieza de sala tienen hueco de puerta (si no esta, los cuatro). El juego
# solo tapa (pared_cierre / evacuacion) los huecos que no llevan a ningun sitio.
HUECOS = {}
# Alto del techo de cada pieza que no sea el de siempre (las salas grandes).
ALTOS = {}


class G:
    """Se escribe en ejes de Godot; se dibuja en los de Blender ((x, y, z) -> (x, -z, y))."""

    def __init__(self):
        self.n = list(MT.keys())
        self.p = Pieza([MT[k] for k in self.n])
        self.cajas = []
        self.fx = []

    def i(self, k):
        return self.n.index(k)

    def caja(self, x0, x1, y0, y1, z0, z1, k, solido=False):
        x0, x1 = min(x0, x1), max(x0, x1)
        y0, y1 = min(y0, y1), max(y0, y1)
        z0, z1 = min(z0, z1), max(z0, z1)
        if x1 - x0 < 1e-6 or y1 - y0 < 1e-6 or z1 - z0 < 1e-6:
            return
        X0, X1, Y0, Y1, Z0, Z1 = x0, x1, -z1, -z0, y0, y1
        self.p.hexa([(X0, Y0, Z0), (X1, Y0, Z0), (X1, Y1, Z0), (X0, Y1, Z0),
                     (X0, Y0, Z1), (X1, Y0, Z1), (X1, Y1, Z1), (X0, Y1, Z1)], self.i(k))
        if solido:
            self.cajas.append([round((x0 + x1) / 2, 3), round((y0 + y1) / 2, 3), round((z0 + z1) / 2, 3),
                               round(x1 - x0, 3), round(y1 - y0, 3), round(z1 - z0, 3)])

    def cil(self, cx, y0, cz, r0, r1, h, k, lados=16, solido=False):
        self.p.cil(cx, -cz, y0, r0, r1, h, self.i(k), lados=lados)
        if solido:
            r = max(r0, r1) * 0.9
            self.cajas.append([cx, round(y0 + h / 2, 3), cz, round(2 * r, 3), round(h, 3), round(2 * r, 3)])

    def tubo(self, a, b, r, k, lados=8):
        self.p.tubo((a[0], -a[2], a[1]), (b[0], -b[2], b[1]), r, r, self.i(k), lados=lados)

    def rot(self, cx, y0, cz, sx, sy, sz, giro, k):
        """Caja girada `giro` rad sobre el eje vertical (ejes de Godot; giro positivo = de +x a -z)."""
        self.p.caja_rot(cx, -cz, y0, sx, sz, sy, giro, self.i(k))

    def efecto(self, tipo, x, y, z, dx=0.0, dy=0.0, dz=0.0):
        """Un efecto que anima el cliente (vapor de una tuberia rota, chispas de un cable)."""
        self.fx.append([tipo, round(x, 3), round(y, 3), round(z, 3), round(dx, 3), round(dy, 3), round(dz, 3)])

    def objeto(self, nombre):
        ob = self.p.objeto(nombre)
        COLISIONES[nombre] = self.cajas
        if self.fx:
            FX[nombre] = self.fx
        return ob


def exporta(ob, nombre):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA, nombre + ".glb")
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True)
    return os.path.getsize(ruta) // 1024


# ------------------------------------------------------------ piezas comunes
def rot_xz(x, z, lado):
    """(x, z) escrito para el lado N, llevado al lado `lado` (giro N->E->S->O)."""
    for _ in range(lado):
        x, z = -z, x
    return x, z


def caja_lado(g, lado, x0, x1, y0, y1, z0, z1, k, solido=False):
    """Una caja escrita como si estuviera en el lado N, puesta en el lado que toque."""
    a = rot_xz(x0, z0, lado)
    b = rot_xz(x1, z1, lado)
    g.caja(a[0], b[0], y0, y1, a[1], b[1], k, solido)


def rot3(x, y, z, lado):
    a = rot_xz(x, z, lado)
    return (a[0], y, a[1])


def tubo_lado(g, lado, a, b, r, k, lados=8):
    g.tubo(rot3(a[0], a[1], a[2], lado), rot3(b[0], b[1], b[2], lado), r, k, lados)


def tramos(x0, x1, huecos):
    """Los trozos de [x0, x1] que no pisan ningun hueco (a, b)."""
    out = [(x0, x1)]
    for (a, b) in huecos:
        nuevo = []
        for (p, q) in out:
            if b <= p or a >= q:
                nuevo.append((p, q))
                continue
            if a > p:
                nuevo.append((p, a))
            if b < q:
                nuevo.append((b, q))
        out = nuevo
    return [(p, q) for (p, q) in out if q - p > 0.05]


def marco_panel(g, lado, x0, x1, y0, y1, z, k="marco", ancho=0.05, sale=0.025):
    """Un panel enmarcado sobre la pared (el marco en relieve, el panel ligeramente hundido)."""
    caja_lado(g, lado, x0, x1, y1 - ancho, y1, z, z + sale, k)
    caja_lado(g, lado, x0, x1, y0, y0 + ancho, z, z + sale, k)
    caja_lado(g, lado, x0, x0 + ancho, y0, y1, z, z + sale, k)
    caja_lado(g, lado, x1 - ancho, x1, y0, y1, z, z + sale, k)


def franjas_peligro(g, lado, x0, x1, y0, y1, z, sale=0.03, paso=0.22, vertical=True):
    """Franja amarilla y negra (a trozos alternos) a lo largo de un marco."""
    if vertical:
        n = max(1, int((y1 - y0) / paso))
        for k in range(n):
            a = y0 + k * (y1 - y0) / n
            b = y0 + (k + 1) * (y1 - y0) / n
            caja_lado(g, lado, x0, x1, a, b, z, z + sale, "amarillo" if k % 2 == 0 else "negro")
    else:
        n = max(1, int((x1 - x0) / paso))
        for k in range(n):
            a = x0 + k * (x1 - x0) / n
            b = x0 + (k + 1) * (x1 - x0) / n
            caja_lado(g, lado, a, b, y0, y1, z, z + sale, "amarillo" if k % 2 == 0 else "negro")


def lampara_jaula(g, lado, x, y, z):
    """Lampara de pared con su jaula: la luz la tiñe el tema."""
    caja_lado(g, lado, x - 0.12, x + 0.12, y - 0.1, y + 0.1, z, z + 0.05, "panel_osc")
    caja_lado(g, lado, x - 0.08, x + 0.08, y - 0.07, y + 0.07, z + 0.05, z + 0.13, "luz")
    for s in (-1, 1):
        caja_lado(g, lado, x + s * 0.09, x + s * 0.1, y - 0.09, y + 0.09, z + 0.05, z + 0.16, "metal")
    caja_lado(g, lado, x - 0.1, x + 0.1, y - 0.01, y + 0.01, z + 0.15, z + 0.16, "metal")


# ------------------------------------------------------------ paredes, suelos y techos de sala
def muro_sala(g, lado, con_hueco=True, guia="guia", tuberias=True, semilla=0):
    """Una pared de sala en el borde de la celda, con su hueco de puerta centrado (o sin el).
    Lo solido es lo de siempre; encima, el acabado de dos tonos, la franja guia y las tuberias."""
    z0, z1 = -M, -M + E
    if con_hueco:
        caja_lado(g, lado, -M, -PUERTA_A, 0, ALTO, z0, z1, "panel", True)
        caja_lado(g, lado, PUERTA_A, M, 0, ALTO, z0, z1, "panel", True)
        caja_lado(g, lado, -PUERTA_A, PUERTA_A, PUERTA_H, ALTO, z0, z1, "panel", True)
    else:
        caja_lado(g, lado, -M, M, 0, ALTO, z0, z1, "panel", True)
    huecos = [(-PUERTA_A - 0.16, PUERTA_A + 0.16)] if con_hueco else []
    # Zocalo oscuro hasta la cintura, con su moldura, y la pared clara encima.
    for (a, b) in tramos(-M + E, M - E, huecos):
        caja_lado(g, lado, a, b, 0.0, 1.1, z1, z1 + 0.03, "zocalo")
        caja_lado(g, lado, a, b, 1.1, 1.16, z1, z1 + 0.05, "marco")
        caja_lado(g, lado, a, b, 1.16, TECHO_FALSO, z1, z1 + 0.015, "pared_alta")
        # La franja guia: la que te lleva de una sala a otra en Black Mesa.
        caja_lado(g, lado, a, b, 1.3, 1.38, z1 + 0.015, z1 + 0.025, guia)
        caja_lado(g, lado, a, b, 0.0, 0.12, z1 + 0.03, z1 + 0.05, "negro")
    # Costillas de la pared y paneles enmarcados entre ellas.
    for x in (-3.0, 3.0):
        caja_lado(g, lado, x - 0.12, x + 0.12, 0, ALTO, z1, z1 + 0.12, "panel_osc")
        lampara_jaula(g, lado, x, 2.55, z1 + 0.12)
    for (a, b) in tramos(-2.85, 2.85, huecos):
        if b - a > 0.6:
            marco_panel(g, lado, a + 0.12, b - 0.12, 1.55, 3.3, z1 + 0.015)
    for (a, b) in ((-M + E, -3.15), (3.15, M - E)):
        marco_panel(g, lado, a + 0.05, b - 0.05, 1.55, 3.3, z1 + 0.015)
    if con_hueco:
        # Marco del hueco con franjas de peligro, la tira de luz arriba y la roja de emergencia.
        caja_lado(g, lado, -PUERTA_A - 0.16, -PUERTA_A, 0, PUERTA_H + 0.16, z1, z1 + 0.06, "metal")
        caja_lado(g, lado, PUERTA_A, PUERTA_A + 0.16, 0, PUERTA_H + 0.16, z1, z1 + 0.06, "metal")
        caja_lado(g, lado, -PUERTA_A - 0.16, PUERTA_A + 0.16, PUERTA_H, PUERTA_H + 0.16, z1, z1 + 0.06, "metal")
        franjas_peligro(g, lado, -PUERTA_A - 0.14, -PUERTA_A - 0.02, 0.0, PUERTA_H, z1 + 0.06)
        franjas_peligro(g, lado, PUERTA_A + 0.02, PUERTA_A + 0.14, 0.0, PUERTA_H, z1 + 0.06)
        caja_lado(g, lado, -0.9, 0.9, PUERTA_H + 0.2, PUERTA_H + 0.26, z1, z1 + 0.05, "luz")
        caja_lado(g, lado, 1.35, 1.6, PUERTA_H + 0.1, PUERTA_H + 0.3, z1, z1 + 0.1, "rojo")
        caja_lado(g, lado, 1.33, 1.62, PUERTA_H + 0.08, PUERTA_H + 0.1, z1, z1 + 0.12, "metal")
        # El cartel de la seccion junto a la puerta (placa oscura con su franja).
        caja_lado(g, lado, -2.2, -1.55, 1.6, 2.05, z1 + 0.015, z1 + 0.04, "negro")
        caja_lado(g, lado, -2.15, -1.6, 1.92, 1.99, z1 + 0.04, z1 + 0.045, guia)
        caja_lado(g, lado, -2.15, -1.8, 1.68, 1.82, z1 + 0.04, z1 + 0.045, "blanco")
    else:
        # Rejilla de ventilacion baja en una pared ciega.
        caja_lado(g, lado, -0.55, 0.55, 0.25, 0.75, z1 + 0.03, z1 + 0.05, "panel_osc")
        for k in range(6):
            y = 0.3 + k * 0.075
            caja_lado(g, lado, -0.5, 0.5, y, y + 0.03, z1 + 0.05, z1 + 0.07, "rejilla")
    if tuberias:
        # Dos tuberias bajo el falso techo, con sus abrazaderas cada metro y medio.
        zt1, zt2 = z1 + 0.14, z1 + 0.3
        tubo_lado(g, lado, (-M + E, 3.4, zt1), (M - E, 3.4, zt1), 0.07, "tuberia", 10)
        tubo_lado(g, lado, (-M + E, 3.2, zt2), (M - E, 3.2, zt2), 0.045, "tuberia_roja", 8)
        for x in (-3.4, -1.9, -0.4, 1.1, 2.6):
            caja_lado(g, lado, x - 0.03, x + 0.03, 3.12, 3.5, z1, zt2 + 0.07, "metal")


def suelo_techo_sala(g, suelo="baldosas", variante=0, semilla=0):
    """Las losas solidas de siempre, y encima el suelo y el falso techo de placas."""
    g.caja(-M, M, -0.2, 0.0, -M, M, "suelo", True)
    g.caja(-M, M, ALTO, ALTO + 0.2, -M, M, "panel_osc", True)
    azar = random.Random(semilla * 7 + variante)
    L = M - E
    if suelo == "baldosas":
        # Damero de baldosas de 0,8 m, como los pasillos de oficinas.
        n = 10
        t = 2 * L / n
        for i in range(n):
            for j in range(n):
                x0, z0 = -L + i * t, -L + j * t
                g.caja(x0, x0 + t, 0.0, 0.006, z0, z0 + t, "baldosa_a" if (i + j) % 2 == 0 else "baldosa_b")
    elif suelo == "hormigon":
        g.caja(-L, L, 0.0, 0.004, -L, L, "hormigon")
        # Juntas de dilatacion y la franja de seguridad alrededor.
        for k in (-2, 0, 2):
            g.caja(k - 0.02, k + 0.02, 0.004, 0.008, -L, L, "negro")
            g.caja(-L, L, 0.004, 0.008, k - 0.02, k + 0.02, "negro")
    else:
        # Chapa: planchas estriadas con sus juntas.
        g.caja(-L, L, 0.0, 0.004, -L, L, "rejilla")
        for k in range(-3, 4):
            g.caja(k - 0.015, k + 0.015, 0.004, 0.009, -L, L, "negro")
    # Rejilla central y franjas de seguridad: el suelo de una estacion no es liso.
    g.caja(-1.1, 1.1, 0.0, 0.02, -1.1, 1.1, "rejilla")
    for s in (-1, 1):
        g.caja(s * 3.2, s * 3.3, 0.0, 0.015, -3.3, 3.3, "amarillo")
        g.caja(-3.3, 3.3, 0.0, 0.015, s * 3.2, s * 3.3, "amarillo")
    # Falso techo: rejilla de perfiles con placas; dos luminarias fluorescentes.
    P = 3.3
    paso = 1.1
    faltan = set()
    if variante >= 1:
        for _ in range(3 if variante == 1 else 7):
            faltan.add((azar.randrange(6), azar.randrange(6)))
    for i in range(6):
        for j in range(6):
            x0, z0 = -P + i * paso, -P + j * paso
            hueco_luminaria = j in (2, 3) and i in (1, 4)
            if hueco_luminaria:
                continue
            if (i, j) in faltan:
                # Placa caida: se ve el hueco negro y cuelgan cables.
                g.caja(x0 + 0.02, x0 + paso - 0.02, TECHO_FALSO + 0.1, TECHO_FALSO + 0.12, z0 + 0.02,
                       z0 + paso - 0.02, "hueco_techo")
                cx, cz = x0 + paso / 2, z0 + paso / 2
                g.tubo((cx, TECHO_FALSO, cz), (cx + azar.uniform(-0.3, 0.3), TECHO_FALSO - azar.uniform(0.5, 1.2),
                                               cz + azar.uniform(-0.3, 0.3)), 0.012, "negro", 4)
                g.tubo((cx + 0.2, TECHO_FALSO, cz), (cx + 0.15, TECHO_FALSO - azar.uniform(0.3, 0.8), cz + 0.1),
                       0.01, "amarillo", 4)
                if variante == 2 and azar.random() < 0.5:
                    g.efecto("chispas", cx, TECHO_FALSO - 0.6, cz)
                continue
            g.caja(x0 + 0.02, x0 + paso - 0.02, TECHO_FALSO, TECHO_FALSO + 0.02, z0 + 0.02, z0 + paso - 0.02,
                   "placa_techo")
    for k in range(7):
        c = -P + k * paso
        g.caja(c - 0.02, c + 0.02, TECHO_FALSO - 0.02, TECHO_FALSO + 0.03, -P, P, "metal")
        g.caja(-P, P, TECHO_FALSO - 0.02, TECHO_FALSO + 0.03, c - 0.02, c + 0.02, "metal")
    # Por encima del falso techo, hasta la losa: el borde que se ve junto a las paredes.
    for s in (-1, 1):
        g.caja(-L, L, TECHO_FALSO, ALTO, s * P, s * L, "panel_osc")
        g.caja(s * P, s * L, TECHO_FALSO, ALTO, -P, P, "panel_osc")
    for i in (1, 4):
        x0 = -P + i * paso
        caida = variante == 2 and i == 4
        # Ocupa las dos placas centrales de su columna (j = 2 y 3): centrada en z = 0.
        luminaria(g, x0 + paso / 2, 0.0, caida, azar)


def luminaria(g, cx, cz, caida=False, azar=None):
    """Luminaria fluorescente de 2,2 x 0,6 m con dos tubos (los tiñe el tema). Caida: colgando de un
    extremo, torcida."""
    if not caida:
        g.caja(cx - 0.3, cx + 0.3, TECHO_FALSO - 0.06, TECHO_FALSO + 0.02, cz - 1.1, cz + 1.1, "carcasa")
        for s in (-1, 1):
            g.caja(cx + s * 0.13 - 0.04, cx + s * 0.13 + 0.04, TECHO_FALSO - 0.1, TECHO_FALSO - 0.06,
                   cz - 1.0, cz + 1.0, "luz")
        return
    # Descolgada: un extremo en el techo, el otro a media altura.
    g.caja(cx - 0.32, cx + 0.32, TECHO_FALSO + 0.1, TECHO_FALSO + 0.12, cz - 1.1, cz + 1.1, "hueco_techo")
    g.p.caja_rot(cx, -cz, TECHO_FALSO - 1.4, 0.6, 0.08, 1.4, 0.25, g.i("carcasa"))
    g.tubo((cx, TECHO_FALSO, cz - 1.0), (cx + 0.1, TECHO_FALSO - 0.8, cz - 0.6), 0.012, "negro", 4)
    g.efecto("chispas", cx, TECHO_FALSO - 0.3, cz - 0.9)


def sala_base(g, variante, semilla, sin_hueco_n=False, suelo="baldosas", guia="guia"):
    suelo_techo_sala(g, suelo, variante, semilla)
    for lado in range(4):
        muro_sala(g, lado, con_hueco=not (sin_hueco_n and lado == 0), guia=guia, semilla=semilla + lado)


def escombros(g, variante, semilla):
    """Lo roto: paneles caidos, cascotes, papeles, una rejilla de ventilacion en el suelo. Sin colision."""
    if variante == 0:
        return
    azar = random.Random(semilla)
    n = 6 if variante == 1 else 14
    for _ in range(n):
        x = azar.uniform(-3.3, 3.3)
        z = azar.uniform(-3.3, 3.3)
        # Fuera del paso central que une las puertas: se pisa, pero no en mitad del camino.
        if abs(x) < 1.3 or abs(z) < 1.3:
            continue
        a = azar.uniform(0.2, 0.7)
        b = azar.uniform(0.2, 0.7)
        if azar.random() < 0.35:
            # Una placa del techo en el suelo, inclinada.
            g.p.caja_rot(x, -z, 0.0, 0.55, 0.55, 0.03, azar.uniform(0, 3), g.i("placa_techo"))
        else:
            g.caja(x - a / 2, x + a / 2, 0.0, azar.uniform(0.03, 0.12), z - b / 2, z + b / 2,
                   azar.choice(["panel", "panel_osc", "oxido", "hormigon"]))
    # Papeles: laminas blancas finas por el suelo.
    for _ in range(4 if variante == 1 else 9):
        x = azar.uniform(-3.4, 3.4)
        z = azar.uniform(-3.4, 3.4)
        g.p.caja_rot(x, -z, 0.006, 0.21, 0.3, 0.003, azar.uniform(0, 3), g.i("blanco"))
    if variante == 2:
        # Una rejilla de ventilacion arrancada y marcas de quemado.
        g.p.caja_rot(2.2, -1.9, 0.0, 1.0, 0.6, 0.04, 0.4, g.i("rejilla"))
        for _ in range(4):
            x = azar.uniform(-3.5, 3.5)
            z = azar.uniform(-3.5, 3.5)
            g.caja(x - 0.6, x + 0.6, 0.0, 0.012, z - 0.5, z + 0.5, "negro")


def taquilla_pared(g, lado, x, z1):
    """Taquilla estrecha contra una pared, sin colision (va entre la puerta y la esquina)."""
    caja_lado(g, lado, x - 0.28, x + 0.28, 0.0, 2.0, z1, z1 + 0.4, "panel_osc")
    caja_lado(g, lado, x - 0.005, x + 0.005, 0.05, 1.95, z1 + 0.4, z1 + 0.41, "negro")
    for y in (1.65, 1.72, 1.79):
        caja_lado(g, lado, x - 0.2, x + 0.2, y, y + 0.03, z1 + 0.4, z1 + 0.415, "rejilla")


# ------------------------------------------------------------ pasillos
def pasillo(mascara, nombre, variante):
    """Pasillo de servicio con los lados abiertos de `mascara` (bit s = lado s). Cuadro central y un
    brazo por lado abierto hasta el borde de la celda."""
    g = G()
    A = PAS + PARED
    semilla = sum(ord(c) * (i + 1) for i, c in enumerate(nombre))
    azar = random.Random(semilla)
    g.caja(-A, A, -0.2, 0.0, -A, A, "suelo", True)
    g.caja(-A, A, PAS_H, PAS_H + 0.2, -A, A, "panel_osc", True)
    # Suelo de hormigon con la rejilla del canal central encima.
    g.caja(-PAS, PAS, 0.0, 0.004, -PAS, PAS, "hormigon")
    g.caja(-0.6, 0.6, 0.0, 0.02, -0.6, 0.6, "rejilla")
    g.caja(-0.45, 0.45, PAS_H - 0.08, PAS_H, -0.45, 0.45, "carcasa")
    g.caja(-0.35, 0.35, PAS_H - 0.1, PAS_H - 0.08, -0.35, 0.35, "luz")
    rota = variante >= 1 and azar.random() < 0.8
    fuga_lado = None
    for lado in range(4):
        abierto = mascara & (1 << lado)
        if abierto:
            # Brazo: suelo, techo, dos paredes.
            caja_lado(g, lado, -A, A, -0.2, 0.0, -M, -A, "suelo", True)
            caja_lado(g, lado, -A, A, PAS_H, PAS_H + 0.2, -M, -A, "panel_osc", True)
            caja_lado(g, lado, -PAS, PAS, 0.0, 0.004, -M, -A, "hormigon")
            caja_lado(g, lado, -0.5, 0.5, 0.0, 0.02, -M, -A, "rejilla")
            for s in (-1, 1):
                caja_lado(g, lado, s * PAS, s * A, 0, PAS_H, -M, -PAS, "panel", True)
                xi = s * PAS
                xa = s * (PAS - 0.03)
                # Pared de dos tonos, franja guia naranja (servicio) y el rodapie.
                caja_lado(g, lado, xi, xa, 0.0, 1.0, -M, -PAS, "zocalo")
                caja_lado(g, lado, s * (PAS - 0.05), xi, 1.0, 1.05, -M, -PAS, "marco")
                caja_lado(g, lado, s * (PAS - 0.01), xi, 1.05, PAS_H, -M, -PAS, "pared_alta")
                caja_lado(g, lado, s * (PAS - 0.02), s * (PAS - 0.01), 1.2, 1.28, -M, -PAS, "guia_naranja")
                # El manojo de tuberias: tres, de distinto grueso, con abrazaderas.
                for (y, dx, r, k) in ((2.55, 0.14, 0.085, "tuberia"), (2.8, 0.13, 0.05, "tuberia_roja"),
                                      (2.98, 0.1, 0.035, "metal")):
                    tubo_lado(g, lado, (s * (PAS - dx), y, -M), (s * (PAS - dx), y, -PAS), r, k, 10)
                for z in (-3.6, -2.6):
                    caja_lado(g, lado, s * (PAS - 0.24), xi, 2.42, 3.06, z - 0.03, z + 0.03, "metal")
                # Panel enmarcado en la pared clara.
                a, b = sorted((s * (PAS - 0.012), s * (PAS - 0.035)))
                caja_lado(g, lado, a, b, 1.35, 2.3, -3.7, -3.65, "marco")
                caja_lado(g, lado, a, b, 1.35, 2.3, -2.2, -2.15, "marco")
                caja_lado(g, lado, a, b, 1.35, 1.4, -3.7, -2.15, "marco")
                caja_lado(g, lado, a, b, 2.25, 2.3, -3.7, -2.15, "marco")
            # Bandeja de cables del techo y la luminaria del brazo.
            caja_lado(g, lado, -0.25, 0.25, PAS_H - 0.12, PAS_H - 0.1, -M, -A, "rejilla")
            for s2 in (-1, 1):
                caja_lado(g, lado, s2 * 0.25, s2 * 0.27, PAS_H - 0.2, PAS_H - 0.1, -M, -A, "metal")
            caida = rota and variante == 2 and lado == (semilla % 4) and mascara & (1 << lado)
            if caida:
                g.tubo(rot3(0.0, PAS_H - 0.1, -3.4, lado), rot3(0.25, 1.5, -2.9, lado), 0.012, "negro", 4)
                a3 = rot3(0.25, 1.5, -2.9, lado)
                g.p.caja_rot(a3[0], -a3[2], 1.35, 0.5, 0.5, 0.12, 0.6 + lado, g.i("carcasa"))
                e = rot3(0.0, PAS_H - 0.3, -3.3, lado)
                g.efecto("chispas", e[0], e[1], e[2])
            else:
                caja_lado(g, lado, -0.3, 0.3, PAS_H - 0.2, PAS_H - 0.12, -M + 0.4, -A - 0.2, "carcasa")
                caja_lado(g, lado, -0.22, 0.22, PAS_H - 0.22, PAS_H - 0.2, -M + 0.45, -A - 0.25, "luz")
            # Costilla en la boca del brazo con franjas: marca el paso de una celda a otra.
            for s in (-1, 1):
                caja_lado(g, lado, s * (PAS - 0.12), s * PAS, 0, PAS_H, -M, -M + 0.25, "panel_osc")
                franjas_peligro(g, lado, s * (PAS - 0.13), s * (PAS - 0.12), 0.0, 1.0, -M + 0.02, sale=0.2)
            caja_lado(g, lado, -PAS, PAS, PAS_H - 0.18, PAS_H, -M, -M + 0.25, "panel_osc")
            if rota and fuga_lado is None and azar.random() < 0.6:
                fuga_lado = lado
        else:
            # Lado cerrado: pared al fondo del cuadro central, con un panel de servicio y su pantalla.
            caja_lado(g, lado, -A, A, 0, PAS_H, -A, -PAS, "panel", True)
            caja_lado(g, lado, -PAS, PAS, 0.0, 1.0, -PAS, -PAS + 0.03, "zocalo")
            caja_lado(g, lado, -PAS, PAS, 1.05, PAS_H, -PAS, -PAS + 0.01, "pared_alta")
            caja_lado(g, lado, -PAS, PAS, 1.2, 1.28, -PAS + 0.01, -PAS + 0.02, "guia_naranja")
            caja_lado(g, lado, -0.5, 0.5, 1.0, 1.8, -PAS, -PAS + 0.06, "panel_osc")
            caja_lado(g, lado, -0.35, 0.35, 1.45, 1.7, -PAS + 0.06, -PAS + 0.08, "pantalla")
            for k in range(3):
                caja_lado(g, lado, -0.4 + k * 0.3, -0.3 + k * 0.3, 1.15, 1.3, -PAS + 0.06, -PAS + 0.08,
                          ("rojo", "verde", "amarillo")[k])
            # El manojo de tuberias sigue por esta pared: une las de los brazos de cada lado.
            for (y, dx, r, k) in ((2.55, 0.14, 0.085, "tuberia"), (2.8, 0.13, 0.05, "tuberia_roja"),
                                  (2.98, 0.1, 0.035, "metal")):
                tubo_lado(g, lado, (-PAS, y, -(PAS - dx)), (PAS, y, -(PAS - dx)), r, k, 10)
            # Caja de conexiones y el cable que baja a ella.
            caja_lado(g, lado, 0.8, 1.2, 2.2, 2.6, -PAS, -PAS + 0.15, "panel_osc")
            tubo_lado(g, lado, (1.0, 2.6, -PAS + 0.07), (1.0, PAS_H, -PAS + 0.07), 0.025, "negro", 5)
    if fuga_lado is not None:
        # Una tuberia pierde vapor: el cliente pone el chorro.
        s = 1 if semilla % 2 else -1
        p = rot3(s * (PAS - 0.14), 2.55, -3.1, fuga_lado)
        d = rot3(-s * 1.0, -0.3, 0.0, fuga_lado)
        g.efecto("vapor", p[0], p[1], p[2], d[0], d[1], d[2])
    escombros_pasillo(g, variante, semilla)
    return g.objeto(nombre)


def escombros_pasillo(g, variante, semilla):
    if variante == 0:
        return
    azar = random.Random(semilla + variante)
    for _ in range(4 if variante == 1 else 10):
        x = azar.uniform(-1.3, 1.3)
        z = azar.uniform(-3.6, 3.6)
        if azar.random() < 0.5:
            x, z = z, x
        if abs(x) > PAS - 0.2 and abs(z) > PAS - 0.2:
            continue
        a = azar.uniform(0.15, 0.5)
        if azar.random() < 0.3:
            g.p.caja_rot(x, -z, 0.006, 0.21, 0.3, 0.003, azar.uniform(0, 3), g.i("blanco"))
        else:
            g.caja(x - a / 2, x + a / 2, 0.0, azar.uniform(0.02, 0.08), z - a / 2, z + a / 2,
                   azar.choice(["panel", "oxido", "panel_osc", "hormigon"]))
    for _ in range(1 if variante == 1 else 3):
        x = azar.uniform(-1.2, 1.2)
        z = azar.uniform(-1.2, 1.2)
        g.tubo((x, PAS_H - 0.05, z), (x + 0.1, PAS_H - azar.uniform(0.6, 1.3), z), 0.02, "negro", 5)
    if variante == 2:
        # Un trozo de tuberia caido a lo largo, pegado a una pared.
        g.tubo((PAS - 0.3, 0.09, -3.5), (PAS - 0.45, 0.09, -2.0), 0.085, "tuberia", 10)


# ------------------------------------------------------------ salas
def sala_esclusa(variante):
    """La entrada, al estilo de una sala de descontaminacion. Sin hueco al N: ahi esta la compuerta
    a la nave, con su cerco de luz roja."""
    g = G()
    sala_base(g, variante, 11, sin_hueco_n=True, suelo="chapa", guia="guia_naranja")
    zf = -M + E
    g.caja(-1.6, 1.6, 0.0, 3.0, zf, zf + 0.25, "panel_osc")
    g.caja(-1.2, 1.2, 0.1, 2.6, zf + 0.25, zf + 0.32, "metal")
    g.caja(-1.25, 1.25, 2.6, 2.7, zf + 0.25, zf + 0.34, "rojo")
    for s in (-1, 1):
        g.caja(s * 1.25, s * 1.35, 0.1, 2.7, zf + 0.25, zf + 0.34, "rojo")
    for k in range(6):
        y = 0.3 + k * 0.4
        g.caja(-1.1, 1.1, y, y + 0.06, zf + 0.32, zf + 0.35, "amarillo" if k % 2 else "negro")
    # Suelo de la compuerta con franjas de peligro, y el cartel encima.
    for k in range(8):
        x = -1.6 + k * 0.4
        g.caja(x, x + 0.2, 0.0, 0.02, zf + 0.3, zf + 1.2, "amarillo")
        g.caja(x + 0.2, x + 0.4, 0.0, 0.02, zf + 0.3, zf + 1.2, "negro")
    g.caja(-0.8, 0.8, 3.05, 3.4, zf + 0.25, zf + 0.3, "negro")
    g.caja(-0.75, 0.75, 3.25, 3.32, zf + 0.3, zf + 0.31, "amarillo")
    # Panel de control de la esclusa a un lado.
    g.caja(1.9, 2.5, 1.1, 1.8, zf, zf + 0.12, "panel_osc")
    g.caja(1.95, 2.45, 1.25, 1.7, zf + 0.12, zf + 0.14, "pantalla")
    # Taquillas de trajes contra las paredes laterales, en las esquinas del N.
    for x in (-3.3, -2.6):
        g.caja(x - 0.3, x + 0.3, 0, 2.1, -M + E, -M + E + 0.55, "panel_osc", True)
        g.caja(x - 0.26, x + 0.26, 1.6, 1.9, -M + E + 0.55, -M + E + 0.57, "rejilla")
        g.caja(x - 0.005, x + 0.005, 0.05, 2.05, -M + E + 0.55, -M + E + 0.56, "negro")
    # Duchas de descontaminacion en el techo, a los lados del paso.
    for x in (-2.0, 2.0):
        g.cil(x, TECHO_FALSO - 0.25, -1.0, 0.18, 0.12, 0.25, "metal", 10)
        g.cil(x, TECHO_FALSO - 0.27, -1.0, 0.17, 0.17, 0.02, "rejilla", 10)
    escombros(g, variante, 11)
    return g.objeto("est_esclusa_v%d" % variante)


def sala_almacen(variante):
    g = G()
    sala_base(g, variante, 21, suelo="hormigon", guia="guia_naranja")
    # Estanteria doble en el centro, rodeable: los caminos de puerta a puerta pasan por los lados.
    # Se ve abierta (baldas, fondo fino y la carga), pero choca como el bloque entero.
    g.cajas.append([0.0, 1.1, 0.0, 2.0, 2.2, 0.7])
    g.caja(-1.0, 1.0, 0.0, 2.2, -0.03, 0.03, "panel_osc")
    g.caja(-1.0, 1.0, 0.0, 0.12, -0.35, 0.35, "panel_osc")
    for y in (0.5, 1.2, 1.9):
        g.caja(-1.05, 1.05, y, y + 0.05, -0.4, 0.4, "metal")
        for x in (-0.7, 0.0, 0.7):
            g.caja(x - 0.25, x + 0.25, y + 0.05, y + 0.4, -0.3, 0.3, "oxido" if (x + y) % 2 else "panel")
            # La etiqueta de cada caja.
            g.caja(x - 0.08, x + 0.08, y + 0.15, y + 0.25, -0.31, -0.3, "blanco")
    for x in (-1.0, 1.0):
        for z in (-0.35, 0.35):
            g.caja(x - 0.03, x + 0.03, 0.0, 2.3, z - 0.03, z + 0.03, "amarillo")
    # Baldas altas en las paredes, por encima de las cajas del suelo.
    for lado in range(4):
        for (a, b) in ((-2.9, -1.5), (1.5, 2.9)):
            caja_lado(g, lado, a, b, 2.2, 2.25, -M + E, -M + E + 0.4, "metal")
            for k in range(2):
                x = a + 0.2 + k * 0.6
                caja_lado(g, lado, x, x + 0.45, 2.25, 2.55, -M + E + 0.05, -M + E + 0.38, "oxido" if k else "panel")
    escombros(g, variante, 21)
    return g.objeto("est_almacen_v%d" % variante)


def sala_bodega(variante):
    g = G()
    sala_base(g, variante, 31, suelo="hormigon", guia="guia_naranja")
    # Contenedor grande en el centro y el rail de la grua en el techo.
    g.caja(-0.9, 0.9, 0.0, 1.6, -0.9, 0.9, "amarillo", True)
    for x in (-0.9, 0.9):
        g.caja(x - 0.03, x + 0.03, 0.0, 1.6, -0.92, 0.92, "negro")
    for k in range(5):
        x = -0.8 + k * 0.4
        g.caja(x, x + 0.08, 0.1, 1.5, -0.93, -0.9, "oxido")
    g.caja(-M, M, ALTO - 0.5, ALTO - 0.35, -0.12, 0.12, "metal")
    g.caja(-0.3, 0.3, ALTO - 0.9, ALTO - 0.5, -0.2, 0.2, "panel_osc")
    g.tubo((0, ALTO - 0.9, 0), (0, 1.8, 0), 0.02, "metal", 5)
    g.cil(0, 1.65, 0, 0.12, 0.05, 0.15, "amarillo", 8)
    # Marco de seguridad pintado en el suelo alrededor del contenedor.
    for s in (-1, 1):
        franja = [(-1.25, 1.25, s * 1.15, s * 1.25), (s * 1.15, s * 1.25, -1.25, 1.25)]
        for (x0, x1, z0, z1) in franja:
            g.caja(x0, x1, 0.0, 0.012, z0, z1, "amarillo")
    escombros(g, variante, 31)
    return g.objeto("est_bodega_v%d" % variante)


def sala_reactor(variante):
    g = G()
    sala_base(g, variante, 41, suelo="chapa", guia="guia_naranja")
    # El nucleo: columna brillante con su jaula. Se rodea por el anillo libre.
    g.cil(0, 0.0, 0, 1.05, 1.05, 0.35, "panel_osc", 20, solido=True)
    g.cil(0, 0.35, 0, 0.55, 0.55, ALTO - 0.35, "nucleo", 16, solido=True)
    for k in range(8):
        a = k * math.pi / 4
        x, z = math.cos(a) * 0.8, math.sin(a) * 0.8
        g.tubo((x, 0.35, z), (x, ALTO, z), 0.05, "metal", 6)
    for y in (1.2, 2.4):
        g.cil(0, y, 0, 0.85, 0.85, 0.08, "metal", 20)
    # Anillo de franjas de peligro en el suelo, alrededor de la base.
    for k in range(16):
        a = k * math.pi / 8
        g.p.caja_rot(math.cos(a) * 1.25, -math.sin(a) * 1.25, 0.0, 0.3, 0.25, 0.012, -a,
                     g.i("amarillo" if k % 2 else "negro"))
    # Conductos gruesos del nucleo al techo, por encima del paso.
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        x, z = math.cos(a) * 0.6, math.sin(a) * 0.6
        g.tubo((x, 3.2, z), (math.cos(a) * 3.3, TECHO_FALSO - 0.1, math.sin(a) * 3.3), 0.14, "tuberia", 10)
    # Carteles de radiacion en las cuatro paredes.
    for lado in range(4):
        caja_lado(g, lado, 1.7, 2.3, 1.7, 2.3, -M + E + 0.015, -M + E + 0.03, "amarillo")
        caja_lado(g, lado, 1.9, 2.1, 1.9, 2.1, -M + E + 0.03, -M + E + 0.035, "negro")
    escombros(g, variante, 41)
    return g.objeto("est_reactor_v%d" % variante)


def sala_enfermeria(variante):
    g = G()
    sala_base(g, variante, 51, suelo="baldosas", guia="guia")
    # Camilla en el centro, lampara encima y pantalla medica.
    g.caja(-0.45, 0.45, 0.0, 0.8, -1.0, 1.0, "panel", True)
    g.caja(-0.42, 0.42, 0.8, 0.9, -0.95, 0.95, "tela")
    g.caja(-0.4, 0.4, 0.9, 0.98, -0.95, -0.65, "blanco")
    g.cil(0, ALTO - 0.95, 0, 0.35, 0.2, 0.3, "panel", 14)
    g.cil(0, ALTO - 0.97, 0, 0.3, 0.3, 0.02, "luz", 14)
    g.tubo((0, ALTO - 0.65, 0), (0, TECHO_FALSO, 0), 0.03, "metal", 6)
    g.caja(0.6, 1.1, 0.0, 1.5, -0.2, 0.2, "panel_osc", True)
    g.caja(0.62, 1.08, 1.0, 1.4, 0.2, 0.22, "verde")
    # Armarios de pared con la cruz roja, y el riel de las cortinas en el techo.
    for lado in (1, 3):
        caja_lado(g, lado, 1.5, 2.8, 1.7, 2.6, -M + E, -M + E + 0.3, "blanco")
        caja_lado(g, lado, 2.08, 2.22, 1.95, 2.35, -M + E + 0.3, -M + E + 0.31, "rojo")
        caja_lado(g, lado, 1.95, 2.35, 2.08, 2.22, -M + E + 0.3, -M + E + 0.31, "rojo")
    for s in (-1, 1):
        g.caja(s * 1.3 - 0.02, s * 1.3 + 0.02, TECHO_FALSO - 0.05, TECHO_FALSO, -1.6, 1.6, "metal")
    escombros(g, variante, 51)
    return g.objeto("est_enfermeria_v%d" % variante)


def sala_camarotes(variante):
    g = G()
    sala_base(g, variante, 61, suelo="baldosas", guia="guia")
    # Mesa comun con bancos: aqui comia la tripulacion.
    g.caja(-0.9, 0.9, 0.0, 0.75, -0.45, 0.45, "panel", True)
    for s in (-1, 1):
        g.caja(-0.9, 0.9, 0.0, 0.45, s * 0.75, s * 1.05, "panel_osc", True)
    g.caja(-0.2, 0.2, 0.75, 0.9, -0.1, 0.1, "oxido")
    g.caja(0.3, 0.55, 0.75, 0.77, 0.1, 0.3, "blanco")
    g.cil(-0.5, 0.75, -0.2, 0.05, 0.05, 0.1, "blanco", 8)
    # Taquillas junto a las puertas, y una litera plegada en la pared.
    for lado in range(4):
        taquilla_pared(g, lado, -1.65, -M + E)
        caja_lado(g, lado, 1.45, 2.85, 1.3, 1.45, -M + E, -M + E + 0.25, "panel_osc")
        caja_lado(g, lado, 1.5, 2.8, 1.45, 1.52, -M + E, -M + E + 0.22, "tela")
    escombros(g, variante, 61)
    return g.objeto("est_camarotes_v%d" % variante)


# ------------------------------------------------------------ marcos locales, pantallas y consolas
def marco_local(ox, oy, oz, giro=0.0, inclina=0.0, pivote_y=0.0, pivote_z=0.0):
    """Una transformacion local -> estacion (ejes de Godot): primero se inclina `inclina` rad sobre el
    eje x local alrededor de (pivote_y, pivote_z), luego se gira `giro` rad sobre y (el +z local acaba
    mirando a (sin giro, 0, cos giro)) y se lleva a (ox, oy, oz)."""
    ci, si = math.cos(inclina), math.sin(inclina)
    cg, sg = math.cos(giro), math.sin(giro)

    def T(x, y, z):
        y, z = y - pivote_y, z - pivote_z
        y, z = y * ci - z * si, y * si + z * ci
        y, z = y + pivote_y, z + pivote_z
        return (ox + x * cg + z * sg, oy + y, oz - x * sg + z * cg)
    return T


def marco_pared(lado, sale=0.0, M_=None):
    """Transformacion para escribir sobre la cara interior de la pared `lado` de una sala: x a lo largo
    de la pared, y arriba, z hacia dentro de la sala (0 = la cara de la pared)."""
    borde = -(M_ if M_ is not None else M) + E + sale

    def T(x, y, z):
        return rot3(x, y, borde + z, lado)
    return T


def caja_t(g, T, x0, x1, y0, y1, z0, z1, k):
    """Una caja escrita en un marco local T (sin colision)."""
    x0, x1 = min(x0, x1), max(x0, x1)
    y0, y1 = min(y0, y1), max(y0, y1)
    z0, z1 = min(z0, z1), max(z0, z1)
    esq = []
    for y in (y0, y1):
        for (x, z) in ((x0, z0), (x1, z0), (x1, z1), (x0, z1)):
            p = T(x, y, z)
            esq.append((p[0], -p[2], p[1]))
    g.p.hexa(esq, g.i(k))


def tubo_t(g, T, a, b, r, k, lados=8):
    g.tubo(T(*a), T(*b), r, k, lados)


def contenido_pantalla(g, T, x0, x1, y0, y1, z, estilo, azar):
    """Lo que se ve en una pantalla (en su plano, a la altura z del marco T): lineas de texto, graficas,
    un radar o un plano. Pantallas oscuras con el contenido encendido, no placas que brillan enteras."""
    w, h = x1 - x0, y1 - y0
    m = min(w, h) * 0.08
    caja_t(g, T, x0, x1, y0, y1, z - 0.004, z, "pant_fondo")
    if estilo == "texto":
        n = max(3, int(h / 0.045))
        for k in range(n):
            y = y1 - m - k * (h - 2 * m) / n
            largo = w * azar.uniform(0.25, 0.85)
            col = "pant_ambar" if azar.random() < 0.12 else "pant_linea"
            caja_t(g, T, x0 + m, x0 + m + largo, y - 0.012, y, z, z + 0.002, col)
    elif estilo == "grafica":
        caja_t(g, T, x0 + m, x0 + m + 0.008, y0 + m, y1 - m, z, z + 0.002, "pant_linea")
        caja_t(g, T, x0 + m, x1 - m, y0 + m, y0 + m + 0.008, z, z + 0.002, "pant_linea")
        n = 9
        for k in range(n):
            x = x0 + 2 * m + k * (w - 3 * m) / n
            alto = (h - 3 * m) * azar.uniform(0.15, 0.95)
            caja_t(g, T, x, x + (w - 3 * m) / n * 0.6, y0 + m + 0.01, y0 + m + 0.01 + alto, z, z + 0.002,
                   "pant_ambar" if alto > (h - 3 * m) * 0.85 else "pant_verde")
    elif estilo == "radar":
        cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
        r = min(w, h) / 2 - m
        for rr in (r, r * 0.6):
            for k in range(20):
                a = k * 2 * math.pi / 20
                px, py = cx + math.cos(a) * rr, cy + math.sin(a) * rr
                caja_t(g, T, px - 0.01, px + 0.01, py - 0.01, py + 0.01, z, z + 0.002, "pant_verde")
        caja_t(g, T, cx - r, cx + r, cy - 0.003, cy + 0.003, z, z + 0.002, "pant_verde")
        caja_t(g, T, cx - 0.003, cx + 0.003, cy - r, cy + r, z, z + 0.002, "pant_verde")
        for _ in range(4):
            a = azar.uniform(0, 2 * math.pi)
            rr = azar.uniform(0.2, 0.9) * r
            px, py = cx + math.cos(a) * rr, cy + math.sin(a) * rr
            caja_t(g, T, px - 0.018, px + 0.018, py - 0.018, py + 0.018, z, z + 0.003, "rojo")
    else:
        # Plano: rejilla tenue y el contorno de unas salas unidas por pasillos.
        for k in range(1, 6):
            x = x0 + k * w / 6
            caja_t(g, T, x - 0.002, x + 0.002, y0 + m, y1 - m, z, z + 0.001, "pant_tenue")
            y = y0 + k * h / 6
            caja_t(g, T, x0 + m, x1 - m, y - 0.002, y + 0.002, z, z + 0.001, "pant_tenue")
        salas = [(azar.uniform(x0 + m, x1 - m - w * 0.2), azar.uniform(y0 + m, y1 - m - h * 0.25)) for _ in range(5)]
        for (sx, sy) in salas:
            sw, sh = w * azar.uniform(0.1, 0.2), h * azar.uniform(0.12, 0.25)
            for (a0, a1, b0, b1) in ((sx, sx + sw, sy, sy + 0.006), (sx, sx + sw, sy + sh - 0.006, sy + sh),
                                     (sx, sx + 0.006, sy, sy + sh), (sx + sw - 0.006, sx + sw, sy, sy + sh)):
                caja_t(g, T, a0, a1, b0, b1, z, z + 0.002, "pant_linea")
        px, py = salas[0]
        caja_t(g, T, px + 0.02, px + 0.05, py + 0.02, py + 0.05, z, z + 0.003, "pant_ambar")


def monitor(g, T, x0, x1, y0, y1, z, estilo, azar, marco=0.035, fondo=0.05):
    """Un monitor con su carcasa, el cristal oscuro, el contenido y un piloto de encendido."""
    caja_t(g, T, x0 - marco, x1 + marco, y0 - marco, y1 + marco, z, z + fondo, "carcasa_osc")
    caja_t(g, T, x0 - marco * 0.6, x1 + marco * 0.6, y0 - marco * 0.6, y1 + marco * 0.6, z + fondo,
           z + fondo + 0.006, "negro")
    contenido_pantalla(g, T, x0, x1, y0, y1, z + fondo + 0.012, estilo, azar)
    caja_t(g, T, x1 - 0.03, x1 - 0.015, y0 - marco * 0.8, y0 - marco * 0.4, z + fondo, z + fondo + 0.01, "verde")


def teclado(g, T, x0, x1, z0, z1, y, filas=4):
    """Teclado con sus teclas (y arriba en el marco T)."""
    caja_t(g, T, x0, x1, y, y + 0.02, z0, z1, "carcasa_osc")
    cols = max(6, int((x1 - x0) / 0.045))
    for f in range(filas):
        zz = z0 + 0.02 + f * (z1 - z0 - 0.04) / filas
        for c in range(cols):
            xx = x0 + 0.02 + c * (x1 - x0 - 0.04) / cols
            caja_t(g, T, xx, xx + (x1 - x0 - 0.04) / cols * 0.75, y + 0.02, y + 0.032, zz,
                   zz + (z1 - z0 - 0.04) / filas * 0.7, "tecla")


def botonera(g, T, x0, x1, z0, z1, y, azar):
    """Fila de interruptores y pilotos de colores."""
    caja_t(g, T, x0, x1, y, y + 0.015, z0, z1, "carcasa_osc")
    n = max(3, int((x1 - x0) / 0.07))
    for c in range(n):
        xx = x0 + 0.025 + c * (x1 - x0 - 0.05) / n
        col = azar.choice(["rojo", "verde", "pant_ambar", "tecla", "tecla"])
        caja_t(g, T, xx, xx + 0.03, y + 0.015, y + 0.04, (z0 + z1) / 2 - 0.015, (z0 + z1) / 2 + 0.015, col)


def consola_mando(g, cx, cz, azar):
    """Puesto de la sala de mando mirando al centro de la sala: mueble con zocalo, tablero inclinado con
    teclado y botonera, dos monitores en su brazo y cables al suelo. El +z local mira al operador."""
    giro = math.atan2(-cx, -cz)
    T = marco_local(cx, 0.0, cz, giro)
    # Mueble: cuerpo, zocalo retranqueado, paneles laterales y rejilla de ventilacion.
    caja_t(g, T, -0.62, 0.62, 0.08, 0.78, -0.32, 0.22, "carcasa_osc")
    caja_t(g, T, -0.58, 0.58, 0.0, 0.08, -0.28, 0.16, "negro")
    for s in (-1, 1):
        caja_t(g, T, s * 0.62 - 0.02, s * 0.62 + 0.02, 0.0, 0.95, -0.34, 0.3, "marco")
    for k in range(5):
        caja_t(g, T, -0.4, 0.4, 0.2 + k * 0.08, 0.23 + k * 0.08, 0.22, 0.225, "rejilla")
    # Tablero inclinado hacia el operador.
    Tt = marco_local(cx, 0.0, cz, giro, inclina=0.32, pivote_y=0.78, pivote_z=-0.3)
    caja_t(g, Tt, -0.62, 0.62, 0.78, 0.82, -0.32, 0.32, "marco")
    teclado(g, Tt, -0.3, 0.3, 0.02, 0.28, 0.82)
    botonera(g, Tt, -0.58, -0.34, -0.25, 0.25, 0.82, azar)
    botonera(g, Tt, 0.34, 0.58, -0.25, 0.25, 0.82, azar)
    # Una pantallita tactil embutida en el tablero, entre el teclado y los monitores.
    caja_t(g, Tt, -0.28, 0.28, 0.82, 0.83, -0.28, -0.04, "negro")
    caja_t(g, Tt, -0.25, 0.25, 0.83, 0.834, -0.26, -0.06, "pant_fondo")
    for k in range(4):
        caja_t(g, Tt, -0.22, -0.22 + azar.uniform(0.15, 0.42), 0.834, 0.836, -0.24 + k * 0.045, -0.225 + k * 0.045, "pant_linea")
    # Brazo con dos monitores algo girados hacia el operador.
    caja_t(g, T, -0.04, 0.04, 0.82, 1.15, -0.3, -0.24, "marco")
    caja_t(g, T, -0.55, 0.55, 1.13, 1.17, -0.3, -0.24, "marco")
    for s in (-1, 1):
        Tm = marco_local(*T(s * 0.3, 0.0, -0.24), giro - s * 0.25)
        estilo = azar.choice(["texto", "grafica", "radar", "mapa"])
        monitor(g, Tm, -0.24, 0.24, 1.2, 1.52, 0.0, estilo, azar)
    # Cables que bajan por detras al suelo.
    for s in (-0.2, 0.25):
        tubo_t(g, T, (s, 0.8, -0.34), (s + 0.05, 0.02, -0.5), 0.015, "negro", 5)


def mesa_holo(g, azar):
    """La mesa holografica del centro: base con rejilla, tablero oscuro con el plano de la estacion y
    un holograma translucido de la estacion encima."""
    g.cil(0, 0.0, 0, 0.9, 0.7, 0.9, "carcasa_osc", 24, solido=True)
    g.cil(0, 0.0, 0, 0.95, 0.95, 0.08, "negro", 24)
    g.cil(0, 0.9, 0, 0.82, 0.82, 0.06, "marco", 24)
    g.cil(0, 0.96, 0, 0.76, 0.76, 0.01, "pant_fondo", 24)
    g.p.anillo(0, 0, 0.975, 0.74, 0.012, g.i("pant_linea"), seg=32, plano="xy")
    g.p.anillo(0, 0, 0.975, 0.45, 0.008, g.i("pant_linea"), seg=24, plano="xy")
    for k in range(-3, 4):
        # Rejilla recortada al circulo del tablero.
        h = math.sqrt(max(0.0, 0.72 ** 2 - (k * 0.2) ** 2))
        g.caja(k * 0.2 - 0.004, k * 0.2 + 0.004, 0.97, 0.975, -h, h, "pant_tenue")
        g.caja(-h, h, 0.97, 0.975, k * 0.2 - 0.004, k * 0.2 + 0.004, "pant_tenue")
    # Holograma: la estacion en miniatura, bloques translucidos unidos por pasillos.
    celdas = [(0, 0), (1, 0), (1, 1), (2, 1), (0, -1), (-1, -1), (-1, 0), (2, 2)]
    for (a, b) in celdas:
        x, z = a * 0.18 - 0.1, b * 0.18
        g.caja(x - 0.07, x + 0.07, 1.15, 1.15 + azar.uniform(0.05, 0.14), z - 0.07, z + 0.07, "holo")
    g.caja(-0.3, 0.45, 1.17, 1.19, -0.01, 0.01, "holo")
    g.cil(0, 0.99, 0, 0.05, 0.3, 0.16, "holo", 16)
    # El pedestal lleva luz hacia arriba: el brillo del holograma.
    g.cil(0, 0.97, 0, 0.06, 0.06, 0.03, "pant_linea", 12)


def sala_puente(variante):
    """La sala de mando, la sala final. CANONICA: su unica puerta al S, la escotilla de evacuacion al N
    (la pone el juego en ese hueco) y paredes ciegas al E y al O. El generador la gira para que asi sea.
    Consolas de mando en las diagonales, la mesa holografica en el centro, una pantalla tactica en
    cada pared ciega y monitores en lo alto."""
    g = G()
    azar = random.Random(700 + variante)
    suelo_techo_sala(g, "chapa", variante, 71)
    for lado in range(4):
        muro_sala(g, lado, con_hueco=lado in (0, 2), guia="guia", semilla=71 + lado)
    HUECOS["est_puente_v%d" % variante] = [0, 2]
    mesa_holo(g, azar)
    # Anillo de luz en el suelo alrededor de la mesa y el aro del techo encima.
    g.p.anillo(0, 0, 0.01, 1.35, 0.025, g.i("pant_linea"), seg=40, plano="xy")
    # Plafon oscuro sobre la mesa con un aro fino de luz (sin deslumbrar).
    g.cil(0, TECHO_FALSO - 0.12, 0, 1.2, 1.2, 0.1, "carcasa_osc", 32)
    g.p.anillo(0, 0, TECHO_FALSO - 0.14, 1.1, 0.015, g.i("pant_linea"), seg=40, plano="xy")
    # Consolas en las cuatro diagonales (la colision, la de siempre).
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        cx, cz = math.cos(a) * 2.0, math.sin(a) * 2.0
        consola_mando(g, cx, cz, azar)
        g.cajas.append([round(cx, 3), 0.5, round(cz, 3), 0.75, 1.0, 0.75])
    # Pantallas tacticas en las paredes ciegas (E y O), centradas.
    for lado, estilo in ((1, "mapa"), (3, "radar")):
        T = marco_pared(lado, 0.015)
        caja_t(g, T, -1.55, 1.55, 1.25, 3.25, 0.0, 0.08, "carcasa_osc")
        caja_t(g, T, -1.5, 1.5, 1.3, 3.2, 0.08, 0.086, "negro")
        contenido_pantalla(g, T, -1.45, 1.45, 1.35, 3.15, 0.095, estilo, azar)
        # Cabecera con la franja guia y dos focos que la iluminan.
        caja_t(g, T, -1.55, 1.55, 3.25, 3.35, 0.0, 0.12, "marco")
        for s in (-1, 1):
            caja_t(g, T, s * 1.2 - 0.08, s * 1.2 + 0.08, 3.3, 3.42, 0.1, 0.3, "carcasa")
            caja_t(g, T, s * 1.2 - 0.06, s * 1.2 + 0.06, 3.28, 3.3, 0.12, 0.28, "luz")
        # Bajo la pantalla, un panel de control corrido.
        caja_t(g, T, -1.3, 1.3, 0.9, 1.1, 0.0, 0.18, "carcasa_osc")
        botonera(g, T, -1.25, 1.25, 0.03, 0.15, 1.1, azar)
    # Monitores pequeños en lo alto, a los lados de cada hueco y de cada pantalla grande.
    for lado in range(4):
        T = marco_pared(lado, 0.015)
        for (a, b) in ((-2.85, -1.85), (1.85, 2.85)):
            monitor(g, T, a, b, 2.2, 2.8, 0.0, azar.choice(["texto", "grafica", "mapa"]), azar)
            # Soporte de pared.
            caja_t(g, T, (a + b) / 2 - 0.05, (a + b) / 2 + 0.05, 2.8, 3.1, 0.0, 0.03, "marco")
    # Canaleta de cables por el techo hacia las consolas.
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        g.tubo((math.cos(a) * 1.2, TECHO_FALSO - 0.05, math.sin(a) * 1.2),
               (math.cos(a) * 3.4, TECHO_FALSO - 0.05, math.sin(a) * 3.4), 0.04, "negro", 6)
    escombros(g, variante, 71)
    return g.objeto("est_puente_v%d" % variante)


# ------------------------------------------------------------ salas nuevas (8 x 8)
# Reglas del reparto: un mueble en el centro (que los enemigos rodean por las diagonales, que quedan
# LIBRES), las esquinas son de las cajas de botin, y lo demas va en los FLANCOS de las puertas:
# pegado a la pared junto al marco, en |a| 1,3..2,15 a lo largo y 2,85..3,72 hacia la pared (cabe algo
# de 0,8 x 0,8). Nada en el suelo fuera de esos sitios; lo demas, colgado de paredes y techo.
FLANCOS = [(1.72, -3.28), (-1.72, -3.28), (1.72, 3.28), (-1.72, 3.28),
           (3.28, 1.72), (3.28, -1.72), (-3.28, 1.72), (-3.28, -1.72)]


def flanco_giro(x, z):
    """Hacia donde mira algo puesto en un flanco: al centro de la sala, perpendicular a su pared."""
    if abs(z) > abs(x):
        return 0.0 if z < 0 else math.pi
    return -math.pi / 2 if x > 0 else math.pi / 2

def sala_laboratorio(variante):
    g = G()
    azar = random.Random(810 + variante)
    sala_base(g, variante, 81, suelo="baldosas", guia="guia")
    # Isla de trabajo en el centro, con probetas, un microscopio y un monitor.
    g.caja(-0.9, 0.9, 0.0, 0.9, -0.4, 0.4, "blanco", True)
    g.caja(-0.95, 0.95, 0.9, 0.95, -0.45, 0.45, "carcasa_osc")
    for k in range(6):
        x = -0.7 + k * 0.12
        g.cil(x, 0.95, -0.25, 0.025, 0.025, azar.uniform(0.12, 0.2), "cristal", 8)
        g.cil(x, 0.96, -0.25, 0.02, 0.02, 0.06, azar.choice(["verde", "pant_ambar", "pant_linea"]), 8)
    g.cil(0.45, 0.95, 0.1, 0.08, 0.06, 0.05, "carcasa_osc", 10)
    g.tubo((0.45, 1.0, 0.1), (0.45, 1.35, 0.05), 0.03, "carcasa_osc", 8)
    g.tubo((0.45, 1.35, 0.05), (0.45, 1.25, 0.2), 0.025, "negro", 8)
    T = marco_local(-0.3, 0.95, 0.2, math.pi)
    monitor(g, T, -0.18, 0.18, 0.05, 0.3, 0.0, "grafica", azar)
    # Dos tanques de muestras en diagonal: cilindros de cristal con algo verde dentro.
    for (x, z) in (FLANCOS[0], FLANCOS[3], FLANCOS[5]):
        g.cil(x, 0.0, z, 0.42, 0.42, 0.25, "carcasa_osc", 18, solido=True)
        g.cil(x, 0.25, z, 0.34, 0.34, 1.7, "cristal", 18)
        g.cil(x, 0.3, z, 0.26, 0.26, 1.55, "muestra", 14)
        g.cil(x, 1.95, z, 0.42, 0.38, 0.25, "carcasa_osc", 18)
        g.tubo((x, 2.2, z), (x, TECHO_FALSO, z), 0.06, "tuberia", 8)
    # Campana extractora y pizarra en las paredes, carteles de riesgo biologico.
    for lado in range(4):
        T = marco_pared(lado, 0.015)
        caja_t(g, T, 1.5, 2.8, 2.2, 2.9, 0.0, 0.45, "blanco")
        caja_t(g, T, 1.55, 2.75, 2.2, 2.25, 0.4, 0.46, "marco")
        caja_t(g, T, -2.85, -1.6, 1.6, 2.4, 0.0, 0.02, "blanco")
        caja_t(g, T, -2.8, -1.65, 1.65, 2.35, 0.02, 0.025, "pizarra")
        for k in range(3):
            y = 2.2 - k * 0.15
            caja_t(g, T, -2.7, -2.7 + azar.uniform(0.3, 0.9), y, y + 0.02, 0.025, 0.03, "blanco")
        caja_t(g, T, 1.9, 2.3, 1.55, 1.95, 0.0, 0.02, "amarillo")
        g_cruz = [(2.05, 2.15, 1.6, 1.9), (1.95, 2.25, 1.7, 1.8)]
        for (a0, a1, b0, b1) in g_cruz:
            caja_t(g, T, a0, a1, b0, b1, 0.02, 0.025, "negro")
    escombros(g, variante, 81)
    return g.objeto("est_laboratorio_v%d" % variante)


def rack_servidores(g, x, z, azar, solido=True):
    """Un armario de servidores de 0,6 x 0,9 x 2 m con sus luces de actividad."""
    g.caja(x - 0.4, x + 0.4, 0.0, 2.0, z - 0.3, z + 0.3, "carcasa_osc", solido)
    for cara in (-1, 1):
        zc = z + cara * 0.305
        for k in range(12):
            y = 0.15 + k * 0.15
            g.caja(x - 0.36, x + 0.36, y, y + 0.1, min(zc, zc + cara * 0.01), max(zc, zc + cara * 0.01), "negro")
            for j in range(6):
                if azar.random() < 0.55:
                    xx = x - 0.32 + j * 0.05
                    g.caja(xx, xx + 0.02, y + 0.04, y + 0.06, min(zc, zc + cara * 0.018),
                           max(zc, zc + cara * 0.018), azar.choice(["verde", "verde", "pant_ambar", "pant_linea"]))


def sala_servidores(variante):
    g = G()
    azar = random.Random(820 + variante)
    sala_base(g, variante, 82, suelo="chapa", guia="guia")
    # Suelo tecnico: placas levantables con sus juntas y una abierta.
    for k in range(-3, 4):
        g.caja(k - 0.01, k + 0.01, 0.009, 0.012, -3.8, 3.8, "negro")
        g.caja(-3.8, 3.8, 0.009, 0.012, k - 0.01, k + 0.01, "negro")
    # Cuatro armarios en las diagonales y un terminal en el centro.
    for (x, z) in FLANCOS[:4]:
        rack_servidores(g, x, z + (0.12 if z < 0 else -0.12), azar)
        g.caja(x - 0.25, x + 0.25, 2.0, TECHO_FALSO, z - 0.08, z + 0.08, "rejilla")
    g.caja(-0.35, 0.35, 0.0, 1.0, -0.3, 0.3, "carcasa_osc", True)
    T = marco_local(0.0, 0.0, 0.0, 0.0, inclina=0.4, pivote_y=1.0, pivote_z=0.0)
    caja_t(g, T, -0.33, 0.33, 1.0, 1.02, -0.28, 0.28, "marco")
    teclado(g, T, -0.25, 0.25, 0.02, 0.24, 1.02, 3)
    monitor(g, marco_local(0.0, 1.05, -0.2, 0.0), -0.22, 0.22, 0.05, 0.35, 0.0, "texto", azar)
    # Bandejas de cable colgadas sobre los pasillos entre armarios.
    for s2 in (-1, 1):
        g.caja(-3.3, 3.3, TECHO_FALSO - 0.3, TECHO_FALSO - 0.27, s2 * 2.9 - 0.2, s2 * 2.9 + 0.2, "rejilla")
        for k in range(5):
            g.tubo((-3.2, TECHO_FALSO - 0.25, s2 * 2.9 - 0.15 + k * 0.07),
                   (3.2, TECHO_FALSO - 0.25, s2 * 2.9 - 0.15 + k * 0.07), 0.018,
                   azar.choice(["negro", "guia", "amarillo", "tuberia_roja"]), 5)
    # Y en los flancos E y O, dos armarios mas bajos (SAI) con su piloto.
    for (x, z) in FLANCOS[4:6]:
        g.caja(x - 0.3, x + 0.3, 0.0, 1.2, z - 0.4, z + 0.4, "carcasa_osc", True)
        g.caja(x - 0.305 if x > 0 else x + 0.3, x - 0.3 if x > 0 else x + 0.305, 0.9, 1.1, z - 0.2, z + 0.2, "pant_fondo")
        g.caja(x - 0.31 if x > 0 else x + 0.3, x - 0.3 if x > 0 else x + 0.31, 0.95, 1.05, z - 0.15, z + 0.0, "pant_verde")
    escombros(g, variante, 82)
    return g.objeto("est_servidores_v%d" % variante)


def sala_comedor(variante):
    g = G()
    azar = random.Random(830 + variante)
    sala_base(g, variante, 83, suelo="baldosas", guia="guia_naranja")
    # Mesas redondas en las diagonales con sus taburetes y bandejas.
    def mesa(x, z, r, taburetes):
        g.cil(x, 0.0, z, 0.1, 0.1, 0.72, "metal", 10)
        g.cil(x, 0.0, z, 0.3, 0.3, 0.04, "metal", 12)
        g.cil(x, 0.72, z, r, r, 0.04, "blanco", 24)
        g.cil(x, 0.71, z, r + 0.02, r + 0.02, 0.012, "metal", 24)
        g.cajas.append([x, 0.38, z, round(r * 1.5, 3), 0.76, round(r * 1.5, 3)])
        for k in range(taburetes):
            a = k * 2 * math.pi / taburetes + azar.uniform(-0.2, 0.2)
            sx, sz = x + math.cos(a) * (r + 0.28), z + math.sin(a) * (r + 0.28)
            g.cil(sx, 0.0, sz, 0.04, 0.04, 0.45, "metal", 8)
            g.cil(sx, 0.45, sz, 0.17, 0.17, 0.05, "tuberia_roja", 12)
        # Bandeja, vaso y una lata tirada.
        g.caja(x - 0.2, x + 0.1, 0.76, 0.78, z - 0.1, z + 0.15, "panel_osc")
        g.cil(x + 0.2, 0.76, z - 0.1, 0.04, 0.035, 0.1, "blanco", 8)
    # La mesa grande del centro (los enemigos la rodean por las diagonales).
    mesa(0.0, 0.0, 0.75, 5)
    # Dos mesas pequeñas pegadas a la pared, en flancos.
    for (x, z) in (FLANCOS[0], FLANCOS[3]):
        mesa(x, z + (0.2 if z < 0 else -0.2), 0.35, 0)
    # Carro de bandejas en otro flanco.
    x, z = FLANCOS[5]
    g.caja(x - 0.25, x + 0.25, 0.15, 1.0, z - 0.4, z + 0.4, "metal", True)
    for y in (0.3, 0.6, 0.9):
        g.caja(x - 0.23, x + 0.23, y, y + 0.02, z - 0.38, z + 0.38, "panel_osc")
    # En las paredes: el menu, maquinas expendedoras empotradas y un reloj.
    for lado in range(4):
        T = marco_pared(lado, 0.015)
        caja_t(g, T, 1.5, 2.8, 0.0, 2.0, 0.0, 0.25, "tuberia_roja")
        caja_t(g, T, 1.6, 2.35, 0.9, 1.85, 0.25, 0.26, "cristal")
        for k in range(4):
            y = 1.0 + k * 0.22
            caja_t(g, T, 1.65, 2.3, y, y + 0.015, 0.2, 0.24, "metal")
            for j in range(4):
                xx = 1.7 + j * 0.15
                caja_t(g, T, xx, xx + 0.09, y + 0.015, y + 0.13, 0.12, 0.22, azar.choice(["rojo", "verde", "amarillo", "guia"]))
        caja_t(g, T, 2.45, 2.7, 1.3, 1.6, 0.25, 0.26, "pant_ambar")
        caja_t(g, T, -2.8, -1.7, 1.7, 2.3, 0.0, 0.02, "negro")
        for k in range(5):
            caja_t(g, T, -2.7, -2.7 + azar.uniform(0.4, 0.9), 2.2 - k * 0.1, 2.21 - k * 0.1 + 0.015, 0.02, 0.025, "blanco")
    escombros(g, variante, 83)
    return g.objeto("est_comedor_v%d" % variante)


def monitor_crt(g, T, azar):
    """Un monitor de tubo beis sobre la mesa (el de las oficinas de Black Mesa)."""
    caja_t(g, T, -0.22, 0.22, 0.0, 0.34, -0.25, 0.12, "beis")
    caja_t(g, T, -0.16, 0.16, 0.05, 0.3, -0.45, -0.25, "beis")
    caja_t(g, T, -0.18, 0.18, 0.04, 0.3, 0.12, 0.13, "negro")
    contenido_pantalla(g, T, -0.15, 0.15, 0.07, 0.27, 0.135, azar.choice(["texto", "texto", "grafica"]), azar)
    caja_t(g, T, -0.1, 0.1, -0.03, 0.0, -0.15, 0.1, "beis")


def sala_oficinas(variante):
    g = G()
    azar = random.Random(840 + variante)
    sala_base(g, variante, 84, suelo="baldosas", guia="guia")
    # Cuatro puestos en las diagonales: mesa, monitor de tubo, teclado, silla y papeles.
    for (x, z) in FLANCOS[:4] + FLANCOS[6:8]:
        # Mesa contra la pared, en el flanco de una puerta; el +z local mira al centro, donde se
        # sienta quien trabaja.
        giro = flanco_giro(x, z)
        T = marco_local(x, 0.0, z, giro)
        caja_t(g, T, -0.4, 0.4, 0.72, 0.76, -0.3, 0.3, "madera")
        for s in (-1, 1):
            caja_t(g, T, s * 0.37 - 0.03, s * 0.37 + 0.03, 0.0, 0.72, -0.28, 0.28, "carcasa_osc")
        caja_t(g, T, 0.1, 0.34, 0.05, 0.7, -0.26, 0.26, "carcasa_osc")
        a = T(0.0, 0.0, 0.0)
        g.cajas.append([round(a[0], 3), 0.38, round(a[2], 3), 0.8, 0.76, 0.8])
        monitor_crt(g, marco_local(*T(-0.08, 0.76, -0.02), giro), azar)
        teclado(g, marco_local(*T(-0.08, 0.0, 0.0), giro), -0.18, 0.18, 0.14, 0.28, 0.76, 3)
        caja_t(g, T, 0.16, 0.38, 0.76, 0.79, 0.0, 0.26, "blanco")
        # Silla de oficina (sin colision), delante.
        cx, cy, cz = T(-0.08, 0.0, 0.62)
        g.cil(cx, 0.0, cz, 0.3, 0.3, 0.04, "negro", 5)
        g.cil(cx, 0.04, cz, 0.03, 0.03, 0.4, "metal", 6)
        g.cil(cx, 0.44, cz, 0.24, 0.24, 0.07, "tela", 12)
        Ts = marco_local(cx, 0.0, cz, giro)
        caja_t(g, Ts, -0.22, 0.22, 0.5, 0.95, 0.22, 0.28, "tela")
    # Archivador en el centro y un dispensador de agua de pared.
    g.caja(-0.3, 0.3, 0.0, 1.3, -0.3, 0.3, "marco", True)
    for k in range(4):
        y = 0.08 + k * 0.31
        g.caja(-0.26, 0.26, y, y + 0.27, 0.3, 0.31, "metal")
        g.caja(-0.08, 0.08, y + 0.2, y + 0.23, 0.31, 0.33, "negro")
    for lado in range(4):
        T = marco_pared(lado, 0.015)
        caja_t(g, T, 1.55, 2.8, 1.4, 2.3, 0.0, 0.02, "corcho")
        for k in range(5):
            px, py = azar.uniform(1.6, 2.5), azar.uniform(1.5, 2.1)
            caja_t(g, T, px, px + 0.2, py, py + 0.26, 0.02, 0.023, azar.choice(["blanco", "blanco", "amarillo"]))
        if lado % 2 == 0:
            # Dispensador de agua, entre el puesto del flanco y la esquina.
            caja_t(g, T, -3.0, -2.55, 0.0, 1.1, 0.0, 0.35, "blanco")
            tubo_t(g, T, (-2.78, 1.1, 0.17), (-2.78, 1.5, 0.17), 0.15, "garrafa", 12)
    escombros(g, variante, 84)
    return g.objeto("est_oficinas_v%d" % variante)


def valvula(g, T, x, y, z, r=0.14):
    """Volante rojo de una valvula (en el plano del marco T)."""
    tubo_t(g, T, (x, y, z), (x, y, z + 0.1), 0.025, "metal", 6)
    for k in range(10):
        a1, a2 = k * 2 * math.pi / 10, (k + 1) * 2 * math.pi / 10
        tubo_t(g, T, (x + math.cos(a1) * r, y + math.sin(a1) * r, z + 0.1),
               (x + math.cos(a2) * r, y + math.sin(a2) * r, z + 0.1), 0.018, "tuberia_roja", 5)
    for k in range(3):
        a = k * 2 * math.pi / 3
        tubo_t(g, T, (x, y, z + 0.1), (x + math.cos(a) * r, y + math.sin(a) * r, z + 0.1), 0.012, "tuberia_roja", 4)


def manometro(g, T, x, y, z):
    caja_t(g, T, x - 0.1, x + 0.1, y - 0.1, y + 0.1, z, z + 0.05, "metal")
    caja_t(g, T, x - 0.08, x + 0.08, y - 0.08, y + 0.08, z + 0.05, z + 0.055, "blanco")
    caja_t(g, T, x - 0.005, x + 0.06, y - 0.004, y + 0.004, z + 0.055, z + 0.06, "rojo")


def sala_maquinas(variante):
    g = G()
    azar = random.Random(850 + variante)
    sala_base(g, variante, 85, suelo="hormigon", guia="guia_naranja")
    # La bomba del soporte vital en el centro: cuerpo, motor, bridas y tuberias al techo.
    g.cil(0, 0.0, 0, 0.75, 0.75, 0.15, "carcasa_osc", 20, solido=True)
    g.cil(0, 0.15, 0, 0.55, 0.55, 1.4, "tuberia", 20, solido=True)
    for y in (0.35, 0.8, 1.3):
        g.cil(0, y, 0, 0.6, 0.6, 0.06, "metal", 20)
    g.cil(0, 1.55, 0, 0.35, 0.25, 0.4, "carcasa_osc", 16)
    for k in range(4):
        a = k * math.pi / 2 + math.pi / 4
        g.tubo((math.cos(a) * 0.3, 1.8, math.sin(a) * 0.3), (math.cos(a) * 0.5, TECHO_FALSO, math.sin(a) * 0.5),
               0.08, "tuberia", 10)
    T0 = marco_local(0.0, 0.0, 0.56, 0.0)
    valvula(g, T0, 0.0, 1.0, 0.0)
    manometro(g, T0, 0.25, 1.35, 0.0)
    # Tanques de presion en las diagonales, con sus franjas.
    for (x, z) in (FLANCOS[0], FLANCOS[3], FLANCOS[4], FLANCOS[7]):
        g.cil(x, 0.0, z, 0.4, 0.4, 2.2, "metal", 16, solido=True)
        g.cil(x, 2.2, z, 0.4, 0.2, 0.25, "metal", 16)
        g.cil(x, 1.0, z, 0.41, 0.41, 0.12, "amarillo", 16)
        g.cil(x, 1.12, z, 0.41, 0.41, 0.12, "negro", 16)
        # La tuberia de cada tanque sube y va a la bomba por encima del paso.
        g.tubo((x, 2.45, z), (x, 3.2, z), 0.05, "tuberia", 8)
        g.tubo((x, 3.2, z), (x * 0.15, 3.2, z * 0.15), 0.05, "tuberia", 8)
    # Paredes: manometros, valvulas y cuadros electricos.
    for lado in range(4):
        T = marco_pared(lado, 0.015)
        # Cuadro electrico en alto, por encima de los tanques de los flancos.
        caja_t(g, T, 1.55, 2.6, 2.6, 3.4, 0.0, 0.25, "carcasa_osc")
        caja_t(g, T, 1.6, 2.55, 2.65, 3.35, 0.25, 0.26, "marco")
        caja_t(g, T, 1.95, 2.2, 2.9, 3.15, 0.26, 0.27, "amarillo")
        for k in range(3):
            manometro(g, T, -2.6 + k * 0.35, 2.2, 0.0)
        valvula(g, T, -2.25, 1.5, 0.0, 0.18)
        tubo_t(g, T, (-2.25, 0.0, 0.1), (-2.25, 3.4, 0.1), 0.06, "tuberia_roja", 8)
    escombros(g, variante, 85)
    if variante >= 1:
        g.efecto("vapor", 0.6, 1.7, 0.2, 1.0, 0.3, 0.3)
    return g.objeto("est_maquinas_v%d" % variante)


def sala_armeria(variante):
    g = G()
    azar = random.Random(860 + variante)
    sala_base(g, variante, 86, suelo="chapa", guia="guia_naranja")
    # Banco de trabajo en el centro con un arma desmontada y herramientas.
    g.caja(-0.9, 0.9, 0.0, 0.9, -0.4, 0.4, "carcasa_osc", True)
    g.caja(-0.95, 0.95, 0.9, 0.95, -0.45, 0.45, "madera")
    g.caja(-0.5, 0.2, 0.95, 1.0, -0.06, 0.06, "negro")
    g.caja(0.2, 0.45, 0.95, 1.02, -0.04, 0.04, "carcasa_osc")
    g.caja(-0.5, -0.35, 0.95, 1.08, -0.05, 0.05, "negro")
    g.cil(0.6, 0.95, 0.25, 0.05, 0.05, 0.02, "metal", 8)
    g.caja(-0.8, -0.6, 0.95, 1.0, 0.2, 0.3, "amarillo")
    # Cajas de municion en las diagonales (bajas, con su franja y el cierre).
    # (Los flancos que no caen delante de los armeros de pared.)
    for (x, z) in (FLANCOS[1], FLANCOS[2], FLANCOS[5], FLANCOS[6]):
        # Pila de cajas de municion: 0,8 a lo largo de la pared, 0,5 de fondo.
        ax, az = (0.38, 0.25) if abs(z) > abs(x) else (0.25, 0.38)
        for k in range(2):
            y0 = k * 0.35
            g.caja(x - ax, x + ax, y0, y0 + 0.33, z - az, z + az, "verde_militar")
            g.caja(x - ax - 0.01, x + ax + 0.01, y0 + 0.24, y0 + 0.28, z - az - 0.01, z + az + 0.01, "amarillo")
        g.cajas.append([x, 0.35, z, round(2 * ax, 3), 0.7, round(2 * az, 3)])
    # Armeros de pared con fusiles y pistolas, tras su reja, y la luz de cierre.
    for lado in range(4):
        T = marco_pared(lado, 0.015)
        caja_t(g, T, 1.5, 2.85, 0.9, 2.5, 0.0, 0.2, "carcasa_osc")
        for k in range(4):
            x = 1.62 + k * 0.32
            # Un fusil de pie: culata, cuerpo y cañon.
            caja_t(g, T, x - 0.04, x + 0.04, 1.0, 1.35, 0.2, 0.26, "negro")
            caja_t(g, T, x - 0.03, x + 0.03, 1.35, 2.05, 0.21, 0.25, "carcasa_osc")
            caja_t(g, T, x - 0.012, x + 0.012, 2.05, 2.35, 0.22, 0.24, "metal")
        for k in range(8):
            x = 1.52 + k * 0.18
            caja_t(g, T, x, x + 0.015, 0.9, 2.5, 0.28, 0.3, "metal")
        caja_t(g, T, 1.5, 2.85, 2.48, 2.52, 0.2, 0.32, "metal")
        caja_t(g, T, -2.85, -1.6, 1.8, 2.1, 0.0, 0.18, "carcasa_osc")
        for k in range(3):
            x = -2.7 + k * 0.4
            caja_t(g, T, x, x + 0.25, 1.85, 1.95, 0.18, 0.2, "negro")
            caja_t(g, T, x + 0.02, x + 0.08, 1.75, 1.85, 0.18, 0.2, "negro")
        caja_t(g, T, -2.4, -2.05, 2.8, 3.0, 0.0, 0.12, "rojo")
    escombros(g, variante, 86)
    return g.objeto("est_armeria_v%d" % variante)


# ------------------------------------------------------------ salas grandes (2 x 2 celdas, 16 x 16 m)
# Ocupan cuatro celdas del plano. La pieza se centra en el centro del bloque; tiene hueco de puerta en
# el centro de cada uno de sus 8 tramos de pared (uno por celda y lado exterior) y el juego tapa los que
# no llevan a ningun sitio con el tapon de siempre. Techo a ALTO_G.
#
# Reparto: los pasos entre puertas van por las lineas x = +-4 y z = +-4; el mueble grande del centro
# cabe en |x|, |z| < 1,8 (asi las rutas en diagonal lo rodean); en cada pared hay una banda libre de
# 1,8 m entre sus dos puertas (|z| < 2,2, a mas de 5,6 del centro); las esquinas son de las cajas.
ALTO_G = 6.0
MG = CELDA          # 8: medio lado de la sala grande
TECHO_G = ALTO_G - 0.3


def muro_grande(g, lado, guia="guia"):
    z0, z1 = -MG, -MG + E
    huecos = [(-4 - PUERTA_A, -4 + PUERTA_A), (4 - PUERTA_A, 4 + PUERTA_A)]
    for (a, b) in tramos(-MG, MG, huecos):
        caja_lado(g, lado, a, b, 0, ALTO_G, z0, z1, "panel", True)
    for (a, b) in huecos:
        caja_lado(g, lado, a, b, PUERTA_H, ALTO_G, z0, z1, "panel", True)
    hs = [(a - 0.16, b + 0.16) for (a, b) in huecos]
    for (a, b) in tramos(-MG + E, MG - E, hs):
        caja_lado(g, lado, a, b, 0.0, 1.1, z1, z1 + 0.03, "zocalo")
        caja_lado(g, lado, a, b, 1.1, 1.16, z1, z1 + 0.05, "marco")
        caja_lado(g, lado, a, b, 1.16, TECHO_G, z1, z1 + 0.015, "pared_alta")
        caja_lado(g, lado, a, b, 1.3, 1.38, z1 + 0.015, z1 + 0.025, guia)
        caja_lado(g, lado, a, b, 0.0, 0.12, z1 + 0.03, z1 + 0.05, "negro")
    # Pilastras cada ~4 m (fuera de los huecos), con su lampara de jaula.
    for x in (-7.0, -1.0, 1.0, 7.0):
        caja_lado(g, lado, x - 0.15, x + 0.15, 0, ALTO_G, z1, z1 + 0.18, "panel_osc")
        lampara_jaula(g, lado, x, 2.55, z1 + 0.18)
    for (a, b) in ((-6.8, -5.3), (-2.7, -1.2), (1.2, 2.7), (5.3, 6.8)):
        marco_panel(g, lado, a, b, 1.55, 3.1, z1 + 0.015)
    # Marcos de los dos huecos, con franjas y la luz de emergencia.
    for c in (-4.0, 4.0):
        caja_lado(g, lado, c - PUERTA_A - 0.16, c - PUERTA_A, 0, PUERTA_H + 0.16, z1, z1 + 0.06, "metal")
        caja_lado(g, lado, c + PUERTA_A, c + PUERTA_A + 0.16, 0, PUERTA_H + 0.16, z1, z1 + 0.06, "metal")
        caja_lado(g, lado, c - PUERTA_A - 0.16, c + PUERTA_A + 0.16, PUERTA_H, PUERTA_H + 0.16, z1, z1 + 0.06, "metal")
        franjas_peligro(g, lado, c - PUERTA_A - 0.14, c - PUERTA_A - 0.02, 0.0, PUERTA_H, z1 + 0.06)
        franjas_peligro(g, lado, c + PUERTA_A + 0.02, c + PUERTA_A + 0.14, 0.0, PUERTA_H, z1 + 0.06)
        caja_lado(g, lado, c - 0.9, c + 0.9, PUERTA_H + 0.2, PUERTA_H + 0.26, z1, z1 + 0.05, "luz")
        caja_lado(g, lado, c + 1.35, c + 1.6, PUERTA_H + 0.1, PUERTA_H + 0.3, z1, z1 + 0.1, "rojo")
    # Pasarela alta a lo largo de la pared (decorado: no se sube), con barandilla y mensulas.
    zc = z1 + 1.1
    caja_lado(g, lado, -MG + E, MG - E, 3.45, 3.55, z1, zc, "rejilla")
    caja_lado(g, lado, -MG + E, MG - E, 3.4, 3.45, zc - 0.05, zc, "amarillo")
    for x in range(-7, 8, 2):
        caja_lado(g, lado, x - 0.03, x + 0.03, 3.55, 4.6, zc - 0.05, zc, "metal")
        tubo_lado(g, lado, (x, 3.4, z1), (x, 2.7, z1), 0.04, "metal", 6)
        tubo_lado(g, lado, (x, 2.7, z1), (x, 3.4, zc - 0.1), 0.03, "metal", 6)
    for y in (4.1, 4.6):
        tubo_lado(g, lado, (-MG + E, y, zc - 0.03), (MG - E, y, zc - 0.03), 0.025, "amarillo", 6)
    # Tuberias gruesas bajo el techo.
    tubo_lado(g, lado, (-MG + E, 5.2, z1 + 0.2), (MG - E, 5.2, z1 + 0.2), 0.12, "tuberia", 10)
    tubo_lado(g, lado, (-MG + E, 5.45, z1 + 0.45), (MG - E, 5.45, z1 + 0.45), 0.07, "tuberia_roja", 8)


def base_grande(g, variante, semilla, suelo="hormigon", guia="guia"):
    g.caja(-MG, MG, -0.2, 0.0, -MG, MG, "suelo", True)
    g.caja(-MG, MG, ALTO_G, ALTO_G + 0.2, -MG, MG, "panel_osc", True)
    L = MG - E
    if suelo == "hormigon":
        g.caja(-L, L, 0.0, 0.004, -L, L, "hormigon")
        for k in range(-6, 7, 2):
            g.caja(k - 0.02, k + 0.02, 0.004, 0.008, -L, L, "negro")
            g.caja(-L, L, 0.004, 0.008, k - 0.02, k + 0.02, "negro")
    else:
        g.caja(-L, L, 0.0, 0.004, -L, L, "rejilla")
        for k in range(-7, 8):
            g.caja(k - 0.015, k + 0.015, 0.004, 0.009, -L, L, "negro")
    # Las lineas de paso pintadas de puerta a puerta.
    for c in (-4.0, 4.0):
        g.caja(c - 1.25, c - 1.15, 0.0, 0.012, -L, L, "amarillo")
        g.caja(c + 1.15, c + 1.25, 0.0, 0.012, -L, L, "amarillo")
        g.caja(-L, L, 0.0, 0.012, c - 1.25, c - 1.15, "amarillo")
        g.caja(-L, L, 0.0, 0.012, c + 1.15, c + 1.25, "amarillo")
    # Techo industrial: cerchas con franjas, bandejas y campanas de luz colgadas.
    for x in (-6.0, -2.0, 2.0, 6.0):
        g.caja(x - 0.12, x + 0.12, TECHO_G, ALTO_G, -L, L, "panel_osc")
        g.caja(x - 0.2, x + 0.2, TECHO_G - 0.08, TECHO_G, -L, L, "marco")
        for z in range(-7, 8, 2):
            g.tubo((x, TECHO_G, z), (x, ALTO_G, z + 1), 0.03, "metal", 5)
    for z in (-4.0, 4.0):
        g.caja(-L, L, TECHO_G - 0.3, TECHO_G - 0.2, z - 0.2, z + 0.2, "rejilla")
    azar = random.Random(semilla * 3 + variante)
    for (x, z) in ((-4, -4), (4, -4), (-4, 4), (4, 4), (0, 0)):
        caida = variante == 2 and (x, z) == (4, -4)
        if caida:
            g.tubo((x, TECHO_G, z), (x + 0.6, 2.0, z + 0.4), 0.015, "negro", 4)
            g.p.caja_rot(x + 0.6, -(z + 0.4), 0.0, 0.8, 0.8, 0.3, 0.7, g.i("carcasa"))
            g.efecto("chispas", x, TECHO_G - 0.5, z)
            continue
        g.tubo((x, TECHO_G, z), (x, 4.9, z), 0.015, "negro", 4)
        g.cil(x, 4.5, z, 0.55, 0.12, 0.4, "carcasa", 16)
        g.cil(x, 4.48, z, 0.4, 0.4, 0.03, "luz", 16)
    for lado in range(4):
        muro_grande(g, lado, guia)


def escombros_grande(g, variante, semilla):
    if variante == 0:
        return
    azar = random.Random(semilla)
    for _ in range(12 if variante == 1 else 28):
        x = azar.uniform(-7.4, 7.4)
        z = azar.uniform(-7.4, 7.4)
        if min(abs(x - 4), abs(x + 4)) < 1.3 or min(abs(z - 4), abs(z + 4)) < 1.3:
            continue
        if azar.random() < 0.4:
            g.p.caja_rot(x, -z, 0.006, 0.21, 0.3, 0.003, azar.uniform(0, 3), g.i("blanco"))
        else:
            a = azar.uniform(0.2, 0.8)
            g.caja(x - a / 2, x + a / 2, 0.0, azar.uniform(0.03, 0.14), z - a / 2, z + a / 2,
                   azar.choice(["panel", "oxido", "hormigon", "panel_osc"]))


def hexa_g(g, pts, k):
    """Hexaedro dado por 8 puntos en ejes de Godot: 4 de abajo y 4 de arriba, en orden ciclico."""
    g.p.hexa([(x, -z, y) for (x, y, z) in pts], g.i(k))


def seccion(y0, y1, z, ab, aa):
    """Las 4 esquinas de una seccion transversal del casco en z: ancho `ab` abajo y `aa` arriba."""
    return [(-ab, y0, z), (ab, y0, z), (aa, y1, z), (-aa, y1, z)]


def lanzadera(g, azar):
    """Lanzadera de servicio posada en el centro del hangar, con el tren fuera y la rampa trasera bajada.
    Cabe en |x|, |z| < 1,8 (su colision, una caja). El morro mira al -z."""
    g.cajas.append([0.0, 1.1, 0.0, 3.2, 2.2, 3.5])
    # Casco: secciones que se estrechan hacia el morro y hacia arriba.
    secs = [(1.45, 0.62, 1.95, 0.75, 0.55),   # (z, y0, y1, medio ancho abajo, medio ancho arriba)
            (0.4, 0.55, 2.05, 0.95, 0.7),
            (-0.8, 0.6, 1.95, 0.9, 0.62),
            (-1.45, 0.75, 1.6, 0.55, 0.3),
            (-1.75, 0.95, 1.25, 0.18, 0.1)]
    for a, b in zip(secs, secs[1:]):
        pa = seccion(a[1], a[2], a[0], a[3], a[4])
        pb = seccion(b[1], b[2], b[0], b[3], b[4])
        # La cara de arriba de cada tramo: 4 de abajo = seccion a, 4 de arriba = seccion b (un tubo
        # de 4 lados entre las dos).
        hexa_g(g, [pa[0], pa[1], pb[1], pb[0], pa[3], pa[2], pb[2], pb[3]], "casco")
    # Cabina: el parabrisas en el tramo inclinado del morro, con su marco.
    hexa_g(g, [(-0.6, 1.62, -0.8), (0.6, 1.62, -0.8), (0.32, 1.52, -1.42), (-0.32, 1.52, -1.42),
               (-0.58, 1.97, -0.78), (0.58, 1.97, -0.78), (0.3, 1.63, -1.43), (-0.3, 1.63, -1.43)], "cristal")
    g.caja(-0.03, 0.03, 1.6, 2.0, -1.4, -0.78, "marco")
    # Alas cortas en flecha con luces de posicion en la punta.
    for s in (-1, 1):
        raiz_z0, raiz_z1 = -0.4, 0.9
        hexa_g(g, [(s * 0.9, 1.0, raiz_z0), (s * 1.72, 1.05, 0.35), (s * 1.72, 1.05, 0.85), (s * 0.9, 1.0, raiz_z1),
                   (s * 0.9, 1.14, raiz_z0), (s * 1.72, 1.12, 0.35), (s * 1.72, 1.12, 0.85), (s * 0.9, 1.14, raiz_z1)],
               "casco")
        g.caja(s * 1.7 - 0.04, s * 1.7 + 0.04, 1.05, 1.13, 0.3, 0.45, "rojo" if s < 0 else "verde")
        g.caja(s * 1.2, s * 1.55, 1.12, 1.125, 0.3, 0.8, "amarillo")
        # Motores bajo las alas: gondola, toberas y su brillo.
        g.tubo((s * 1.2, 0.85, -0.3), (s * 1.2, 0.85, 1.35), 0.26, "carcasa_osc", 14)
        g.tubo((s * 1.2, 0.85, 1.35), (s * 1.2, 0.85, 1.5), 0.22, "metal", 14)
        g.tubo((s * 1.2, 0.85, 1.48), (s * 1.2, 0.85, 1.52), 0.17, "nucleo", 12)
        g.tubo((s * 1.2, 0.85, -0.3), (s * 1.2, 0.85, -0.38), 0.2, "negro", 12)
    # Deriva de cola.
    hexa_g(g, [(-0.05, 2.0, 0.5), (0.05, 2.0, 0.5), (0.05, 2.0, 1.4), (-0.05, 2.0, 1.4),
               (-0.04, 2.6, 1.05), (0.04, 2.6, 1.05), (0.04, 2.6, 1.45), (-0.04, 2.6, 1.45)], "casco")
    g.caja(-0.06, 0.06, 2.5, 2.56, 1.2, 1.45, "rojo")
    # Lineas de panel, franja del casco y el numero (una placa oscura con su recuadro).
    for z in (-0.5, 0.1, 0.8):
        for s in (-1, 1):
            g.caja(s * 0.93, s * 0.95, 0.7, 1.9, z - 0.01, z + 0.01, "negro")
    g.caja(-0.97, 0.97, 1.3, 1.38, -0.7, 1.3, "amarillo")
    g.caja(0.94, 0.97, 1.5, 1.8, 0.2, 0.7, "negro")
    g.caja(-0.97, -0.94, 1.5, 1.8, 0.2, 0.7, "negro")
    # Luz de la cabina y la de aterrizaje bajo el morro.
    g.caja(-0.25, 0.25, 1.35, 1.4, -1.2, -0.9, "pant_linea")
    g.cil(0, 0.8, -1.3, 0.08, 0.08, 0.04, "luz", 10)
    # Tren: tres patas con su amortiguador y el pie.
    for (x, z) in ((0.0, -1.15), (-0.75, 0.9), (0.75, 0.9)):
        g.tubo((x, 0.62, z), (x, 0.12, z), 0.05, "metal", 6)
        g.tubo((x, 0.45, z), (x, 0.15, z), 0.08, "carcasa_osc", 8)
        g.cil(x, 0.0, z, 0.2, 0.2, 0.08, "negro", 10)
    # Rampa trasera bajada, con franjas.
    hexa_g(g, [(-0.55, 0.0, 1.78), (0.55, 0.0, 1.78), (0.55, 0.62, 1.4), (-0.55, 0.62, 1.4),
               (-0.55, 0.06, 1.78), (0.55, 0.06, 1.78), (0.55, 0.68, 1.4), (-0.55, 0.68, 1.4)], "rejilla")
    g.caja(-0.62, -0.55, 0.0, 0.1, 1.4, 1.8, "amarillo")
    g.caja(0.55, 0.62, 0.0, 0.1, 1.4, 1.8, "amarillo")


def sala_hangar(variante):
    g = G()
    azar = random.Random(900 + variante)
    base_grande(g, variante, 90, suelo="hormigon", guia="guia_naranja")
    # Plataforma de aterrizaje pintada y la lanzadera encima.
    g.p.anillo(0, 0, 0.012, 2.6, 0.08, g.i("amarillo"), seg=48, plano="xy")
    g.p.anillo(0, 0, 0.012, 2.3, 0.04, g.i("amarillo"), seg=48, plano="xy")
    for k in range(8):
        a = k * math.pi / 4
        g.p.caja_rot(math.cos(a) * 2.45, -math.sin(a) * 2.45, 0.0, 0.3, 0.12, 0.014, -a, g.i("rojo"))
    lanzadera(g, azar)
    # Bandas de pared: depositos de combustible con sus mangueras, y un banco de herramientas.
    for lado in range(4):
        T = marco_pared(lado, 0.0, MG)
        if lado % 2 == 0:
            for x in (-1.25, 0.0, 1.25):
                p = T(x, 0.0, 1.2)
                g.cil(p[0], 0.0, p[2], 0.5, 0.5, 2.6, "tuberia_roja", 16)
                g.cil(p[0], 2.6, p[2], 0.5, 0.28, 0.3, "tuberia_roja", 16)
                g.cil(p[0], 1.3, p[2], 0.51, 0.51, 0.1, "amarillo", 16)
            q = T(0.0, 1.3, 1.2)
            g.cajas.append([round(q[0], 3), 1.3, round(q[2], 3)] + ([3.5, 2.6, 1.0] if lado % 2 == 0 else [1.0, 2.6, 3.5]))
            tubo_t(g, T, (1.4, 0.5, 1.0), (2.2, 0.05, 2.0), 0.05, "negro", 6)
        else:
            caja_t(g, T, -1.7, 1.7, 0.0, 0.9, 0.0, 1.0, "carcasa_osc")
            caja_t(g, T, -1.75, 1.75, 0.9, 0.96, 0.0, 1.05, "madera")
            caja_t(g, T, -1.7, 1.7, 1.0, 2.6, 0.0, 0.05, "corcho")
            for k in range(8):
                x = -1.5 + k * 0.4
                caja_t(g, T, x, x + 0.06, 1.3 + azar.uniform(0, 0.8), 2.4, 0.05, 0.1, azar.choice(["rojo", "metal", "amarillo"]))
            q = T(0.0, 0.5, 0.5)
            g.cajas.append([round(q[0], 3), 0.48, round(q[2], 3)] + ([3.5, 0.96, 1.05] if lado % 2 == 0 else [1.05, 0.96, 3.5]))
    # Una grua de puente sobre todo el hangar.
    for s in (-1, 1):
        g.caja(-MG + E, MG - E, 4.9, 5.1, s * 6.0 - 0.15, s * 6.0 + 0.15, "amarillo")
    g.caja(1.3, 1.7, 4.7, 4.9, -6.0, 6.0, "amarillo")
    g.caja(1.2, 1.8, 4.3, 4.7, -0.4, 0.4, "carcasa_osc")
    g.tubo((1.5, 4.3, 0.0), (1.5, 2.6, 0.0), 0.02, "metal", 5)
    escombros_grande(g, variante, 91)
    return g.objeto("est_hangar_v%d" % variante)


def sala_nave_carga(variante):
    g = G()
    azar = random.Random(910 + variante)
    base_grande(g, variante, 92, suelo="hormigon", guia="guia_naranja")
    # En el centro, una torre de contenedores apilados (y la colision de la torre).
    g.cajas.append([0.0, 1.6, 0.0, 3.4, 3.2, 3.4])
    for (x, z, y, rot) in ((-0.85, -0.85, 0.0, 0.0), (0.85, -0.85, 0.0, 0.0), (-0.85, 0.85, 0.0, 0.0),
                           (0.85, 0.85, 0.0, 0.0), (0.0, -0.8, 1.6, 0.05), (0.0, 0.8, 1.6, -0.04)):
        col = azar.choice(["tuberia_roja", "guia", "amarillo", "verde_militar"])
        if y == 0.0:
            g.caja(x - 0.8, x + 0.8, y, y + 1.6, z - 0.8, z + 0.8, col)
            for k in range(6):
                xx = x - 0.7 + k * 0.28
                g.caja(xx, xx + 0.05, y + 0.08, y + 1.52, z + 0.8, z + 0.82, "negro")
        else:
            g.p.caja_rot(x, -z, y, 3.2, 1.55, 1.5, rot, g.i(col))
    # Estanterias altas en las bandas de pared, cargadas de cajas.
    for lado in range(4):
        T = marco_pared(lado, 0.0, MG)
        for x in (-1.85, 1.85):
            caja_t(g, T, x - 0.05, x + 0.05, 0.0, 4.2, 0.2, 1.3, "amarillo")
        for y in (0.1, 1.5, 2.9):
            caja_t(g, T, -1.85, 1.85, y, y + 0.08, 0.2, 1.3, "guia_naranja")
            for k in range(4):
                x = -1.7 + k * 0.85
                h = azar.uniform(0.6, 1.2)
                caja_t(g, T, x, x + 0.7, y + 0.08, y + 0.08 + h, 0.3, 1.2, azar.choice(["oxido", "panel", "carton", "carton"]))
        q = T(0.0, 0.0, 0.75)
        g.cajas.append([round(q[0], 3), 2.1, round(q[2], 3)] + ([3.8, 4.2, 1.15] if lado % 2 == 0 else [1.15, 4.2, 3.8]))
    escombros_grande(g, variante, 93)
    return g.objeto("est_nave_carga_v%d" % variante)


def sala_atrio_reactor(variante):
    g = G()
    azar = random.Random(920 + variante)
    base_grande(g, variante, 94, suelo="chapa", guia="guia_naranja")
    # El gran nucleo: columna de energia del suelo al techo en su jaula, anillos y conductos.
    g.cil(0, 0.0, 0, 1.75, 1.75, 0.5, "carcasa_osc", 32, solido=True)
    g.cil(0, 0.5, 0, 1.0, 1.0, ALTO_G - 0.5, "nucleo", 24, solido=True)
    for k in range(12):
        a = k * math.pi / 6
        g.tubo((math.cos(a) * 1.3, 0.5, math.sin(a) * 1.3), (math.cos(a) * 1.3, ALTO_G, math.sin(a) * 1.3), 0.07, "metal", 6)
    for y in (1.5, 3.0, 4.5):
        g.cil(0, y, 0, 1.4, 1.4, 0.12, "metal", 32)
        g.p.anillo(0, 0, y + 0.13, 1.42, 0.03, g.i("amarillo"), seg=32, plano="xy")
    for k in range(16):
        a = k * math.pi / 8
        g.p.caja_rot(math.cos(a) * 2.05, -math.sin(a) * 2.05, 0.0, 0.4, 0.3, 0.014, -a, g.i("amarillo" if k % 2 else "negro"))
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        g.tubo((math.cos(a) * 1.0, 4.8, math.sin(a) * 1.0), (math.cos(a) * 7.5, 5.3, math.sin(a) * 7.5), 0.22, "tuberia", 12)
    # Bandas de pared: turbinas horizontales con su carcasa y cuadros de control encima.
    for lado in range(4):
        T = marco_pared(lado, 0.0, MG)
        a = T(-1.6, 1.0, 0.9)
        b = T(1.6, 1.0, 0.9)
        g.tubo(a, b, 0.8, "tuberia", 20)
        for x in (-1.2, 0.0, 1.2):
            p0 = T(x, 1.0, 0.9)
            g.tubo(T(x - 0.06, 1.0, 0.9), T(x + 0.06, 1.0, 0.9), 0.85, "metal", 20)
        caja_t(g, T, -1.7, 1.7, 0.0, 0.25, 0.1, 1.7, "carcasa_osc")
        caja_t(g, T, -1.2, 1.2, 2.2, 3.1, 0.0, 0.2, "carcasa_osc")
        contenido_pantalla(g, T, -1.1, 1.1, 2.3, 3.0, 0.21, "grafica", azar)
        q = T(0.0, 0.0, 0.9)
        g.cajas.append([round(q[0], 3), 0.9, round(q[2], 3)] + ([3.4, 1.8, 1.7] if lado % 2 == 0 else [1.7, 1.8, 3.4]))
        caja_t(g, T, 2.3, 2.9, 1.7, 2.3, 0.0, 0.02, "amarillo")
        caja_t(g, T, 2.5, 2.7, 1.9, 2.1, 0.02, 0.025, "negro")
    escombros_grande(g, variante, 95)
    return g.objeto("est_atrio_reactor_v%d" % variante)


def sala_laboratorio_central(variante):
    g = G()
    azar = random.Random(930 + variante)
    base_grande(g, variante, 96, suelo="chapa", guia="guia")
    # La camara de contencion del centro: cilindro de cristal enorme con el especimen y sus brazos.
    g.cil(0, 0.0, 0, 1.75, 1.75, 0.6, "carcasa_osc", 32, solido=True)
    g.cil(0, 0.6, 0, 1.5, 1.5, 3.4, "cristal", 32, solido=True)
    g.cil(0, 0.7, 0, 1.1, 1.1, 3.1, "muestra", 24)
    g.cil(0, 4.0, 0, 1.75, 1.2, 0.8, "carcasa_osc", 32)
    for k in range(6):
        a = k * math.pi / 3
        g.tubo((math.cos(a) * 1.55, 0.6, math.sin(a) * 1.55), (math.cos(a) * 1.55, 4.0, math.sin(a) * 1.55), 0.06, "metal", 6)
        g.tubo((math.cos(a) * 1.2, 4.8, math.sin(a) * 1.2), (math.cos(a) * 2.5, TECHO_G, math.sin(a) * 2.5), 0.1, "tuberia", 8)
    g.p.anillo(0, 0, 0.62, 1.52, 0.04, g.i("pant_linea"), seg=40, plano="xy")
    # Bandas de pared: bancos de laboratorio con equipos, monitores y una vitrina.
    for lado in range(4):
        T = marco_pared(lado, 0.0, MG)
        caja_t(g, T, -1.85, 1.85, 0.0, 0.9, 0.0, 0.9, "blanco")
        caja_t(g, T, -1.9, 1.9, 0.9, 0.95, 0.0, 0.95, "carcasa_osc")
        for k in range(3):
            x = -1.3 + k * 1.3
            monitor(g, marco_local(*T(x, 0.95, 0.25), [0.0, -math.pi / 2, math.pi, math.pi / 2][lado]),
                    -0.25, 0.25, 0.1, 0.45, 0.0, azar.choice(["grafica", "texto", "mapa"]), azar)
        for k in range(8):
            x = -1.6 + k * 0.2
            p = T(x, 0.95, 0.7)
            g.cil(p[0], 0.95, p[2], 0.03, 0.03, azar.uniform(0.1, 0.22), "cristal", 8)
        caja_t(g, T, -2.0, 2.0, 1.9, 3.2, 0.0, 0.45, "blanco")
        caja_t(g, T, -1.95, 1.95, 1.95, 3.15, 0.45, 0.46, "cristal")
        q = T(0.0, 0.0, 0.47)
        g.cajas.append([round(q[0], 3), 0.475, round(q[2], 3)] + ([3.8, 0.95, 0.95] if lado % 2 == 0 else [0.95, 0.95, 3.8]))
    escombros_grande(g, variante, 97)
    return g.objeto("est_laboratorio_central_v%d" % variante)


# ------------------------------------------------------------ puerta, tapon y evacuacion
def puerta():
    """Hoja de puerta corredera: tapa el hueco entero, ancho a lo largo de x, origen en el suelo."""
    g = G()
    w = PUERTA_A + 0.05
    g.caja(-w, w, 0.0, PUERTA_H, -0.05, 0.05, "panel", True)
    # Refuerzos horizontales, franja de peligro abajo, ventanilla con rejilla.
    for y in (0.9, 1.25):
        g.caja(-w, w, y, y + 0.06, -0.065, 0.065, "marco")
    for k in range(10):
        x = -w + k * (2 * w / 10)
        g.caja(x, x + 2 * w / 10, 0.0, 0.25, -0.06, 0.06, "amarillo" if k % 2 == 0 else "negro")
    g.caja(-0.05, 0.05, 0.0, PUERTA_H, -0.07, 0.07, "negro")
    g.caja(-0.5, 0.5, 1.5, 2.1, -0.06, 0.06, "cristal")
    for x in (-0.25, 0.0, 0.25):
        g.caja(x - 0.01, x + 0.01, 1.5, 2.1, -0.065, 0.065, "metal")
    g.caja(-0.12, 0.12, 1.1, 1.3, -0.07, 0.07, "verde")
    return g.objeto("est_puerta")


def pared_cierre():
    """Tapa el hueco de puerta del lado N de una sala (el juego la gira al lado que toque)."""
    g = G()
    z1 = -M + E
    g.caja(-PUERTA_A, PUERTA_A, 0.0, PUERTA_H, -M, z1, "panel", True)
    g.caja(-PUERTA_A - 0.16, PUERTA_A + 0.16, 0.0, 1.1, z1, z1 + 0.03, "zocalo")
    g.caja(-PUERTA_A - 0.16, PUERTA_A + 0.16, 1.1, 1.16, z1, z1 + 0.05, "marco")
    g.caja(-PUERTA_A - 0.16, PUERTA_A + 0.16, 1.16, PUERTA_H + 0.16, z1, z1 + 0.015, "pared_alta")
    g.caja(-PUERTA_A - 0.16, PUERTA_A + 0.16, 1.3, 1.38, z1 + 0.015, z1 + 0.025, "guia")
    g.caja(-PUERTA_A, PUERTA_A, 0.0, 0.12, z1 + 0.03, z1 + 0.05, "negro")
    g.caja(-0.8, 0.8, 1.55, 2.4, z1 + 0.015, z1 + 0.04, "panel_osc")
    return g.objeto("est_pared_cierre")


def evacuacion():
    """La compuerta de evacuacion del puente: tapa un hueco sin salida de la sala final (como el tapon)
    y lleva la escotilla a la capsula que devuelve a la nave. Verde: es una salida."""
    g = G()
    z1 = -M + E
    g.caja(-PUERTA_A, PUERTA_A, 0.0, PUERTA_H, -M, z1, "panel", True)
    g.caja(-PUERTA_A - 0.16, PUERTA_A + 0.16, 0.0, 1.1, z1, z1 + 0.03, "zocalo")
    g.caja(-PUERTA_A - 0.16, PUERTA_A + 0.16, 1.16, PUERTA_H + 0.16, z1, z1 + 0.015, "pared_alta")
    # Marco grueso con franjas, escotilla redonda con su ojo de buey y el cerco verde.
    g.caja(-1.35, 1.35, 0.0, 3.05, z1, z1 + 0.22, "panel_osc")
    franjas_peligro(g, 0, -1.35, -1.15, 0.0, 3.05, z1 + 0.22)
    franjas_peligro(g, 0, 1.15, 1.35, 0.0, 3.05, z1 + 0.22)
    franjas_peligro(g, 0, -1.35, 1.35, 2.85, 3.05, z1 + 0.22, vertical=False)
    g.tubo((0, 1.35, z1 + 0.22), (0, 1.35, z1 + 0.34), 0.95, "metal", 24)
    g.tubo((0, 1.35, z1 + 0.34), (0, 1.35, z1 + 0.38), 0.3, "cristal", 18)
    g.p.anillo(0, -(z1 + 0.37), 1.35, 0.3, 0.035, g.i("marco"), seg=18, plano="xz")
    g.p.anillo(0, -(z1 + 0.36), 1.35, 0.97, 0.04, g.i("verde"), seg=28, plano="xz")
    # Volante de apertura y la palanca de emergencia a un lado.
    g.p.anillo(0, -(z1 + 0.42), 1.35, 0.5, 0.03, g.i("amarillo"), seg=16, plano="xz")
    for k in range(3):
        a = k * 2 * math.pi / 3
        g.tubo((0, 1.35, z1 + 0.42), (math.cos(a) * 0.5, 1.35 + math.sin(a) * 0.5, z1 + 0.42), 0.02, "amarillo", 5)
    g.caja(1.5, 1.95, 0.9, 1.7, z1, z1 + 0.14, "panel_osc")
    g.caja(1.58, 1.87, 1.2, 1.6, z1 + 0.14, z1 + 0.16, "verde")
    g.tubo((1.72, 1.05, z1 + 0.14), (1.72, 1.05, z1 + 0.45), 0.03, "rojo", 6)
    # El cartel: placa verde encima.
    g.caja(-0.9, 0.9, 3.15, 3.5, z1, z1 + 0.06, "verde")
    g.caja(-0.8, 0.8, 3.22, 3.28, z1 + 0.06, z1 + 0.07, "blanco")
    return g.objeto("est_evacuacion")


# ------------------------------------------------------------ todo
PASILLOS = {"pasillo_recto": 0b0101, "pasillo_esquina": 0b0011, "pasillo_t": 0b0111, "pasillo_cruz": 0b1111}
SALAS = {"esclusa": sala_esclusa, "almacen": sala_almacen, "bodega": sala_bodega, "reactor": sala_reactor,
         "enfermeria": sala_enfermeria, "camarotes": sala_camarotes, "puente": sala_puente,
         "laboratorio": sala_laboratorio, "servidores": sala_servidores, "comedor": sala_comedor,
         "oficinas": sala_oficinas, "maquinas": sala_maquinas, "armeria": sala_armeria}
# Las de 2 x 2 celdas.
GRANDES = {"hangar": sala_hangar, "nave_carga": sala_nave_carga, "atrio_reactor": sala_atrio_reactor,
           "laboratorio_central": sala_laboratorio_central}


def construye_todo():
    obs = []
    for v in range(3):
        for mod, masc in PASILLOS.items():
            obs.append(pasillo(masc, "est_%s_v%d" % (mod, v), v))
        for mod, fn in SALAS.items():
            obs.append(fn(v))
        for mod, fn in GRANDES.items():
            ob = fn(v)
            ALTOS[ob.name] = ALTO_G
            obs.append(ob)
    obs.append(puerta())
    obs.append(pared_cierre())
    obs.append(evacuacion())
    return obs


def genera_todo():
    obs = construye_todo()
    res = []
    for ob in obs:
        res.append((ob.name, exporta(ob, ob.name), len(ob.data.polygons)))
    # La misma tabla en el servidor: es la que decide que tapa un disparo, y tiene que ser
    # exactamente la que el cliente usa para caminar (server/tests/armas_mano.js lo comprueba).
    for ruta in (os.path.join(SALIDA, "colisiones.json"), r"E:\naves mmo\server\estacion_colisiones.json"):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump({"celda": CELDA, "alto": ALTO, "piezas": COLISIONES, "fx": FX, "huecos": HUECOS,
                       "altos": ALTOS}, f, indent=0)
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[KIT] %-28s %4d KB  %5d caras" % (nombre, kb, caras))
