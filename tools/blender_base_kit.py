# KIT DE LAS BASES DEL DESIERTO: las piezas con que server/bases.js monta cada base enemiga de los
# planetas aridos (exterior). Se exportan a client/assets/base/bd_<pieza>.glb, mas
# client/assets/base/colisiones.json (copia en server/base_colisiones.json) con las cajas solidas,
# la huella y los puntos de interes (anclas) de cada pieza.
#
#     E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_base_kit.py"
#   o, con Blender abierto y el MCP:  exec(open(r"E:\naves mmo\tools\blender_base_kit.py", encoding="utf-8").read())
#   (con SOLO=["bd_hangar", ...] definido antes solo construye esas, sin exportar si SOLO_CONSTRUIR).
#
# COORDENADAS: como blender_estacion_kit.py, todo se escribe en ejes de GODOT (x, y arriba, z) y en
# metros. El origen de cada pieza es el CENTRO DE SU HUELLA a ras de suelo y su FRENTE mira a -Z
# (ahi van puertas y portones). El generador solo la gira en cuartos de vuelta, asi que las cajas de
# colision siguen siendo cajas alineadas a los ejes.
#
# EL ESTILO (las laminas de referencia): hormigon claro polvoriento con aristas achaflanadas
# ("sigilo angular"), chapa gris, acentos naranja que el juego tiñe por faccion (material bd_acento
# y bd_luz_acento), franjas de peligro, luces de baliza rojas, ventanas calidas. Cuatro "heroes" -la
# pieza central de cada arquetipo- con la compuerta blindada que lleva al interior.
#
# ANCLAS (en colisiones.json, por pieza): puntos donde el generador pone cosas.
#   puerta     la compuerta del interior (heroes): [x, y, z, lado]
#   puesto     donde se planta un guardia (centinela): [x, y, z]
#   nido       donde se tumba un francotirador: [x, y, z]
#   humo       una columna de humo que anima el cliente: [x, y, z]
#   luz        una OmniLight que pone el cliente: [x, y, z, r, g, b, alcance]
#   vls        boca de un lanzador antiaereo: [x, y, z]
#   gira       subnodo que el cliente hace girar (radar): [nombre, vel]

import bpy
import bmesh
import json
import math
import os
import random
from mathutils import Vector

_ruta_base = r"E:\naves mmo\tools\blender_decoracion.py"
_texto = open(_ruta_base, encoding="utf-8").read()
_corte = _texto.index("# id, funcion, nombre, categoria")
_espacio = {}
exec(_texto[:_corte], _espacio)
material = _espacio["material"]
Pieza = _espacio["Pieza"]

SALIDA = r"E:\naves mmo\client\assets\base"
SERVIDOR = r"E:\naves mmo\server\base_colisiones.json"
os.makedirs(SALIDA, exist_ok=True)

MT = {
    "hormigon": material("bd_hormigon", (0.50, 0.46, 0.40), 0.92),
    "hormigon_osc": material("bd_hormigon_osc", (0.29, 0.27, 0.24), 0.95),
    "panel": material("bd_panel", (0.60, 0.58, 0.55), 0.7, 0.15),
    "panel_osc": material("bd_panel_osc", (0.26, 0.26, 0.27), 0.65, 0.35),
    "metal": material("bd_metal", (0.44, 0.45, 0.47), 0.4, 0.85),
    "metal_osc": material("bd_metal_osc", (0.10, 0.10, 0.11), 0.5, 0.7),
    "acento": material("bd_acento", (0.85, 0.40, 0.07), 0.6, 0.1),
    "amarillo": material("bd_amarillo", (0.82, 0.60, 0.06), 0.6),
    "negro": material("bd_negro", (0.03, 0.03, 0.035), 0.8),
    "cristal": material("bd_cristal", (0.04, 0.06, 0.08), 0.08, 0.6),
    "ventana": material("bd_ventana", (1.0, 0.78, 0.45), 0.4, 0.0, (1.0, 0.72, 0.38), 2.2),
    "luz": material("bd_luz", (1.0, 0.97, 0.9), 0.4, 0.0, (1.0, 0.95, 0.85), 5.0),
    "luz_roja": material("bd_luz_roja", (1.0, 0.1, 0.06), 0.3, 0.0, (1.0, 0.08, 0.04), 6.0),
    "luz_acento": material("bd_luz_acento", (1.0, 0.55, 0.15), 0.3, 0.0, (1.0, 0.5, 0.1), 4.0),
    "pantalla": material("bd_pantalla", (0.2, 0.8, 1.0), 0.3, 0.0, (0.15, 0.7, 1.0), 2.5),
    "verde": material("bd_verde", (0.35, 1.0, 0.35), 0.4, 0.0, (0.3, 1.0, 0.3), 2.0),
    "planta": material("bd_planta", (0.16, 0.42, 0.12), 0.85),
    "cupula": material("bd_cupula", (0.55, 0.78, 0.70), 0.05, 0.1, None, 0.0, 0.35),
    "arena": material("bd_arena", (0.62, 0.43, 0.27), 1.0),
    "oxido": material("bd_oxido", (0.36, 0.18, 0.08), 0.95, 0.2),
    "goma": material("bd_goma", (0.05, 0.05, 0.05), 0.9),
    "lona": material("bd_lona", (0.48, 0.42, 0.31), 0.95),
    "rojo": material("bd_rojo", (0.75, 0.08, 0.06), 0.6),
    "blanco": material("bd_blanco", (0.85, 0.85, 0.83), 0.6),
    "saco": material("bd_saco", (0.55, 0.47, 0.33), 1.0),
}

COLISIONES = {}
ANCLAS = {}
HUELLAS = {}
ALTURAS = {}


def rq(x, z, lado):
    """(x, z) girado `lado` cuartos de vuelta N->E (como estaciones.js: el lado s acaba en s+lado)."""
    for _ in range(lado % 4):
        x, z = -z, x
    return x, z


class G:
    """Se escribe en ejes de Godot; se dibuja en los de Blender ((x, y, z) -> (x, -z, y)).
    Lleva una pila de marcos (desplazamiento + cuartos de vuelta) para escribir un detalle una vez
    y ponerlo en cualquier cara o esquina."""

    def __init__(self):
        self.n = list(MT.keys())
        self.p = Pieza([MT[k] for k in self.n])
        self.cajas = []
        self.anclas = {}
        self.pila = [(0.0, 0.0, 0.0, 0)]

    # --- marcos
    def push(self, ox=0.0, oy=0.0, oz=0.0, lado=0):
        px, py, pz, pl = self.pila[-1]
        a, b = rq(ox, oz, pl)
        self.pila.append((px + a, py + oy, pz + b, (pl + lado) % 4))

    def pop(self):
        self.pila.pop()

    def t(self, x, y, z):
        px, py, pz, pl = self.pila[-1]
        a, b = rq(x, z, pl)
        return (px + a, py + y, pz + b)

    def i(self, k):
        return self.n.index(k)

    # --- primitivas
    def caja(self, x0, x1, y0, y1, z0, z1, k, solido=False):
        a = self.t(x0, y0, z0)
        b = self.t(x1, y1, z1)
        x0, x1 = min(a[0], b[0]), max(a[0], b[0])
        y0, y1 = min(a[1], b[1]), max(a[1], b[1])
        z0, z1 = min(a[2], b[2]), max(a[2], b[2])
        if x1 - x0 < 1e-6 or y1 - y0 < 1e-6 or z1 - z0 < 1e-6:
            return
        X0, X1, Y0, Y1, Z0, Z1 = x0, x1, -z1, -z0, y0, y1
        self.p.hexa([(X0, Y0, Z0), (X1, Y0, Z0), (X1, Y1, Z0), (X0, Y1, Z0),
                     (X0, Y0, Z1), (X1, Y0, Z1), (X1, Y1, Z1), (X0, Y1, Z1)], self.i(k))
        if solido:
            self.solido_abs(x0, x1, y0, y1, z0, z1)

    def solido(self, x0, x1, y0, y1, z0, z1):
        """Caja de colision sin malla (en el marco actual)."""
        a = self.t(x0, y0, z0)
        b = self.t(x1, y1, z1)
        self.solido_abs(min(a[0], b[0]), max(a[0], b[0]), min(a[1], b[1]), max(a[1], b[1]),
                        min(a[2], b[2]), max(a[2], b[2]))

    def solido_abs(self, x0, x1, y0, y1, z0, z1):
        self.cajas.append([round((x0 + x1) / 2, 3), round((y0 + y1) / 2, 3), round((z0 + z1) / 2, 3),
                           round(x1 - x0, 3), round(y1 - y0, 3), round(z1 - z0, 3)])

    def hexa(self, pts, k):
        """8 puntos (capa de abajo y capa de arriba, en orden ciclico) en ejes de Godot."""
        q = []
        for (x, y, z) in pts:
            a = self.t(x, y, z)
            q.append((a[0], -a[2], a[1]))
        self.p.hexa(q, self.i(k))

    def prisma(self, x0, x1, z0, z1, y0, y1, k, dentro=0.0, dx0=None, dx1=None, dz0=None, dz1=None):
        """Bloque cuya cara de arriba entra `dentro` por cada lado (o lo que digan dx0..dz1):
        los muros y bunkeres angulosos de las laminas."""
        a = dentro if dx0 is None else dx0
        b = dentro if dx1 is None else dx1
        c = dentro if dz0 is None else dz0
        d = dentro if dz1 is None else dz1
        self.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1),
                   (x0 + a, y1, z0 + c), (x1 - b, y1, z0 + c), (x1 - b, y1, z1 - d), (x0 + a, y1, z1 - d)], k)

    def cil(self, cx, y0, cz, r0, r1, h, k, lados=16, solido=False):
        a = self.t(cx, y0, cz)
        self.p.cil(a[0], -a[2], a[1], r0, r1, h, self.i(k), lados=lados)
        if solido:
            r = max(r0, r1) * 0.85
            self.solido_abs(a[0] - r, a[0] + r, a[1], a[1] + h, a[2] - r, a[2] + r)

    def tubo(self, p0, p1, r, k, lados=8, r1=None):
        a = self.t(*p0)
        b = self.t(*p1)
        self.p.tubo((a[0], -a[2], a[1]), (b[0], -b[2], b[1]), r, r if r1 is None else r1, self.i(k), lados=lados)

    def esfera(self, cx, cy, cz, r, k, lados=12, anillos=7, achat=1.0):
        a = self.t(cx, cy, cz)
        self.p.esfera(a[0], -a[2], a[1], r, self.i(k), lados=lados, anillos=anillos, achat=achat)

    def cupula(self, cx, y0, cz, r, k, lados=28, anillos=9, alto=1.0):
        """Media esfera abierta por abajo (la tapa la pone el muro de la base)."""
        a = self.t(cx, y0, cz)
        p = self.p
        b = len(p.v)
        for i in range(anillos + 1):
            fi = (math.pi / 2) * i / anillos
            for j in range(lados):
                th = 2 * math.pi * j / lados
                p.v.append((a[0] + math.cos(fi) * math.cos(th) * r, -a[2] + math.cos(fi) * math.sin(th) * r,
                            a[1] + math.sin(fi) * r * alto))
        for i in range(anillos):
            for j in range(lados):
                j2 = (j + 1) % lados
                r0 = b + i * lados
                r1 = r0 + lados
                p.f.append(([r0 + j, r0 + j2, r1 + j2, r1 + j], self.i(k)))

    def loft(self, anillos, k, tapa=True):
        """Une anillos de puntos (todos con el mismo numero, en ejes de Godot): torres que se
        estrechan, chimeneas hiperbolicas, espiras."""
        p = self.p
        n = len(anillos[0])
        b = len(p.v)
        for an in anillos:
            for (x, y, z) in an:
                a = self.t(x, y, z)
                p.v.append((a[0], -a[2], a[1]))
        for i in range(len(anillos) - 1):
            for j in range(n):
                j2 = (j + 1) % n
                r0 = b + i * n
                r1 = r0 + n
                p.f.append(([r0 + j, r0 + j2, r1 + j2, r1 + j], self.i(k)))
        if tapa:
            p.f.append((list(range(b + n - 1, b - 1, -1)), self.i(k)))
            ult = b + (len(anillos) - 1) * n
            p.f.append((list(range(ult, ult + n)), self.i(k)))

    def ancla(self, tipo, *vals):
        """Punto de interes en el marco actual (las coordenadas se transforman; el resto no)."""
        x, y, z = vals[0], vals[1], vals[2]
        a = self.t(x, y, z)
        resto = list(vals[3:])
        if tipo == "puerta":
            resto = [(int(resto[0]) + self.pila[-1][3]) % 4]
        self.anclas.setdefault(tipo, []).append([round(a[0], 3), round(a[1], 3), round(a[2], 3)] + resto)

    def objeto(self, nombre, huella, alto):
        ob = self.p.objeto(nombre)
        COLISIONES[nombre] = self.cajas
        ANCLAS[nombre] = self.anclas
        HUELLAS[nombre] = [round(huella[0], 2), round(huella[1], 2)]
        ALTURAS[nombre] = round(alto, 2)
        return ob


def exporta(ob, nombre):
    for o in bpy.context.view_layer.objects:
        if o is not None:
            o.select_set(False)
    ob.select_set(True)
    for h in ob.children:
        h.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA, nombre + ".glb")
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True)
    return os.path.getsize(ruta) // 1024


# ============================================================ detalles comunes
def costuras(g, x0, x1, y0, y1, z, paso=2.4, k="hormigon_osc", sale=0.03):
    """Juntas verticales de los paneles sobre una cara N (z = cara, hacia -z)."""
    n = max(1, int((x1 - x0) / paso))
    for i in range(1, n):
        x = x0 + (x1 - x0) * i / n
        g.caja(x - 0.04, x + 0.04, y0, y1, z - sale, z, k)


def franja(g, x0, x1, y0, y1, z, k="acento", sale=0.04):
    g.caja(x0, x1, y0, y1, z - sale, z, k)


def peligro(g, x0, x1, y0, y1, z, sale=0.04, paso=0.5):
    n = max(1, int((x1 - x0) / paso))
    for i in range(n):
        a = x0 + (x1 - x0) * i / n
        b = x0 + (x1 - x0) * (i + 1) / n
        g.caja(a, b, y0, y1, z - sale, z, "amarillo" if i % 2 == 0 else "negro")


def ventanas(g, x0, x1, y0, y1, z, n, k="ventana"):
    """Fila de ventanas sobre una cara N: marco oscuro, cristal encendido o apagado."""
    paso = (x1 - x0) / n
    for i in range(n):
        a = x0 + paso * i + paso * 0.15
        b = x0 + paso * (i + 1) - paso * 0.15
        g.caja(a - 0.06, b + 0.06, y0 - 0.06, y1 + 0.06, z - 0.06, z, "metal_osc")
        g.caja(a, b, y0, y1, z - 0.09, z - 0.06, k if (i * 7 + int(y0 * 3)) % 4 else "cristal")


def baliza(g, x, y, z, k="luz_roja"):
    g.cil(x, y, z, 0.12, 0.12, 0.25, "metal_osc", lados=8)
    g.esfera(x, y + 0.36, z, 0.13, k, lados=8, anillos=5)


def antena(g, x, y, z, h, r=0.06):
    g.tubo((x, y, z), (x, y + h, z), r, "metal", lados=6, r1=r * 0.4)
    baliza(g, x, y + h, z)


def parabolica(g, x, y, z, r=1.2, giro=0.0, inclina=0.6):
    """Antena parabolica sobre pie (aprox: cono poco profundo)."""
    g.cil(x, y, z, 0.18, 0.12, 1.2, "metal", lados=8)
    c = (x, y + 1.4, z)
    d = Vector((math.sin(giro) * math.cos(inclina), math.sin(inclina), -math.cos(giro) * math.cos(inclina)))
    centro = Vector(c) + d * 0.2
    g.tubo(c, tuple(centro), 0.1, "metal_osc", lados=6)
    borde = centro + d * 0.45
    g.tubo(tuple(centro), tuple(borde), 0.15, "blanco", lados=20, r1=r)
    g.tubo(tuple(borde), tuple(borde + d * 1.0), 0.03, "metal", lados=4, r1=0.02)


def ventilador(g, x, y, z, r=0.9):
    """Unidad de climatizacion de tejado (las cajas con aspas de la lamina 1)."""
    g.caja(x - r - 0.15, x + r + 0.15, y, y + 0.7, z - r - 0.15, z + r + 0.15, "panel_osc")
    g.cil(x, y + 0.7, z, r, r, 0.08, "metal_osc", lados=16)
    for a in range(4):
        t = a * math.pi / 2 + 0.4
        g.tubo((x, y + 0.8, z), (x + math.cos(t) * r * 0.9, y + 0.8, z + math.sin(t) * r * 0.9), 0.1, "metal", lados=4)


def rejilla(g, x0, x1, y0, y1, z, k="metal_osc"):
    n = max(2, int((y1 - y0) / 0.18))
    g.caja(x0, x1, y0, y1, z - 0.03, z, "negro")
    for i in range(n):
        y = y0 + (y1 - y0) * (i + 0.5) / n
        g.caja(x0, x1, y - 0.03, y + 0.03, z - 0.08, z - 0.03, k)


def tuberia_pared(g, x0, x1, y, z, r=0.18, k="metal"):
    g.tubo((x0, y, z - r - 0.05), (x1, y, z - r - 0.05), r, k, lados=10)
    n = max(1, int((x1 - x0) / 2.0))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        g.caja(x - 0.06, x + 0.06, y - r - 0.08, y + r + 0.08, z - 0.08, z, "metal_osc")


def porton(g, ancho, alto, z, abierto=False):
    """Porton blindado sobre una cara N: marco con franjas, hojas con nervios."""
    a = ancho / 2
    g.caja(-a - 0.5, a + 0.5, alto, alto + 0.5, z - 0.35, z, "panel_osc")
    for s in (-1, 1):
        g.caja(s * a - 0.25 * (1 - s) - 0.0, s * a + 0.25 * (1 + s) * 1.0 - 0.0 if s > 0 else s * a, 0, alto, z - 0.35, z, "panel_osc")
    peligro(g, -a, a, alto + 0.08, alto + 0.42, z - 0.35, paso=0.6)
    if not abierto:
        g.caja(-a, a, 0, alto, z - 0.2, z - 0.05, "metal")
        for i in range(1, 5):
            y = alto * i / 5
            g.caja(-a, a, y - 0.08, y + 0.08, z - 0.28, z - 0.2, "panel_osc")
        g.caja(-0.05, 0.05, 0, alto, z - 0.3, z - 0.2, "negro")
    else:
        g.caja(-a, a, alto - 0.6, alto, z - 0.2, z - 0.05, "metal")
        g.caja(-a, a, 0, alto - 0.6, z + 0.2, z + 0.3, "negro")


def compuerta(g, z, ancho=4.0, alto=4.2):
    """La compuerta blindada que baja al interior: hexagonal, enmarcada, con luces y consola."""
    a = ancho / 2
    # Marco en relieve: un portico anguloso
    g.prisma(-a - 1.4, a + 1.4, z - 1.2, z, 0, alto + 1.6, "hormigon_osc", dx0=0.6, dx1=0.6, dz0=0.6, dz1=0.0)
    # Hueco y hojas (oscuras, con nervio central y franjas)
    g.caja(-a, a, 0, alto, z - 1.25, z - 1.2, "negro")
    for s in (-1, 1):
        g.caja(s * 0.06 if s > 0 else -a, a if s > 0 else -0.06, 0.05, alto - 0.05, z - 1.32, z - 1.25, "metal")
        for i in range(1, 4):
            y = alto * i / 4
            g.caja(s * 0.06 if s > 0 else -a + 0.2, a - 0.2 if s > 0 else -0.06, y - 0.06, y + 0.06, z - 1.4, z - 1.32, "panel_osc")
    peligro(g, -a, a, alto + 0.1, alto + 0.5, z - 1.25, paso=0.5)
    g.caja(-a - 0.1, -a + 0.1, 0, alto, z - 1.35, z - 1.2, "luz_acento")
    g.caja(a - 0.1, a + 0.1, 0, alto, z - 1.35, z - 1.2, "luz_acento")
    # Consola al lado
    g.caja(a + 0.5, a + 1.1, 0, 1.3, z - 1.7, z - 1.2, "panel_osc", solido=True)
    g.caja(a + 0.58, a + 1.02, 0.9, 1.25, z - 1.75, z - 1.7, "pantalla")
    baliza(g, -a - 0.9, alto + 1.6, z - 0.9)
    baliza(g, a + 0.9, alto + 1.6, z - 0.9)
    g.ancla("puerta", 0.0, 0.0, z - 1.6, 0)
    g.ancla("luz", 0.0, alto + 0.8, z - 2.6, 1.0, 0.6, 0.25, 10.0)


def escalerilla(g, x, z, y0, y1, k="metal"):
    g.tubo((x - 0.25, y0, z), (x - 0.25, y1, z), 0.035, k, lados=5)
    g.tubo((x + 0.25, y0, z), (x + 0.25, y1, z), 0.035, k, lados=5)
    n = int((y1 - y0) / 0.35)
    for i in range(n):
        y = y0 + 0.2 + i * 0.35
        g.tubo((x - 0.25, y, z), (x + 0.25, y, z), 0.025, k, lados=4)


def barandilla(g, x0, x1, y, z, k="amarillo"):
    g.tubo((x0, y + 1.05, z), (x1, y + 1.05, z), 0.04, k, lados=6)
    g.tubo((x0, y + 0.55, z), (x1, y + 0.55, z), 0.03, k, lados=6)
    n = max(1, int(abs(x1 - x0) / 1.5))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        g.tubo((x, y, z), (x, y + 1.05, z), 0.035, k, lados=6)


def sacos(g, x0, x1, z, y=0.0, filas=3):
    """Parapeto de sacos terreros a lo largo de x."""
    n = max(1, int((x1 - x0) / 0.62))
    for f in range(filas):
        for i in range(n - (f % 2)):
            x = x0 + 0.31 + i * 0.62 + (0.31 if f % 2 else 0)
            g.esfera(x, y + 0.13 + f * 0.24, z, 0.32, "saco", lados=8, anillos=4, achat=0.42)


# ============================================================ HEROES
def heroe_torre_sensor(var=0):
    """Lamina 1: la espira-sensor afilada sobre una base de contrafuertes angulosos."""
    g = G()
    alto = 58.0 if var == 0 else 46.0
    B = 13.0
    # Base escalonada de contrafuertes (cuatro alas en cruz + nucleo)
    g.prisma(-B, B, -B, B, 0, 3.0, "hormigon_osc", dentro=0.8)
    g.solido(-B, B, 0, 3.0, -B, B)
    for lado in range(4):
        g.push(lado=lado)
        g.prisma(-6.5, 6.5, -B - 4.0, -6.0, 0, 9.0, "hormigon", dx0=2.0, dx1=2.0, dz0=5.0, dz1=0.0)
        g.solido(-6.5, 6.5, 0, 8.0, -B - 4.0, -6.0)
        costuras(g, -6.0, 6.0, 0.5, 2.8, -B - 4.0, paso=2.0)
        franja(g, -6.0, 6.0, 2.9, 3.2, -B - 4.0)
        g.pop()
    # Nucleo que se estrecha (octogono achaflanado en tres tramos)
    def anillo(r, y, ch=0.32):
        pts = []
        for j in range(8):
            a = math.pi / 8 + j * math.pi / 4
            rr = r * (1.0 if j % 2 == 0 else 1.0 - ch * 0.2)
            pts.append((math.cos(a) * rr, y, math.sin(a) * rr))
        return pts
    tramos = [(8.2, 3.0), (7.6, 14.0), (6.0, 16.0), (5.2, 30.0), (4.2, 32.0), (3.0, alto - 8.0), (1.2, alto - 2.0), (0.25, alto)]
    g.loft([anillo(r, y) for (r, y) in tramos], "panel")
    g.solido(-6.5, 6.5, 3.0, alto * 0.6, -6.5, 6.5)
    # Franjas de luz y ventanas en vertical sobre el nucleo
    for lado in range(4):
        g.push(lado=lado)
        g.caja(-0.5, 0.5, 16.5, alto - 10.0, -5.3, -4.6, "panel_osc")
        g.caja(-0.18, 0.18, 17.0, alto - 11.0, -5.4, -5.3, "luz_acento")
        ventanas(g, -3.0, 3.0, 10.0, 11.4, -7.65, 3)
        ventanas(g, -2.2, 2.2, 24.0, 25.2, -5.75, 2)
        g.pop()
    # Aletas de sensor
    for lado in range(4):
        g.push(lado=lado)
        g.prisma(-0.35, 0.35, -9.5, -5.0, 14.0, 38.0, "hormigon", dz0=3.5, dx0=0.1, dx1=0.1)
        g.pop()
    # Antenas en la punta
    antena(g, 0.0, alto, 0.0, 9.0, r=0.18)
    antena(g, 1.0, alto - 6.0, 0.6, 5.0)
    antena(g, -0.9, alto - 7.0, -0.5, 4.0)
    for y in (20.0, 34.0):
        baliza(g, 0.0, y, -5.9)
    # Compuerta al frente, en el ala N
    g.push(0, 0, -B - 4.0)
    compuerta(g, 0.0)
    g.pop()
    # Puestos de vigia sobre las alas (y del tejado a 9 m)
    for lado in (1, 3):
        g.push(lado=lado)
        g.ancla("puesto", 0.0, 9.0, -B - 1.0)
        sacos(g, -2.0, 2.0, -B - 2.5, y=9.0, filas=2)
        g.pop()
    g.ancla("luz", 0.0, 12.0, -16.0, 1.0, 0.85, 0.7, 26.0)
    return g.objeto("bd_heroe_torre_sensor_v%d" % var, (2 * B + 8.0, 2 * B + 8.0), alto + 9.0)


def heroe_espira_nucleo(var=0):
    """Lamina 2: espira del reactor geotermico, cilindrica, con anillos y franjas naranja."""
    g = G()
    alto = 64.0 if var == 0 else 52.0
    # Zocalo circular escalonado
    g.cil(0, 0, 0, 14.0, 13.0, 2.5, "hormigon_osc", lados=24)
    g.cil(0, 2.5, 0, 11.0, 10.0, 6.0, "hormigon", lados=24)
    g.solido(-12.5, 12.5, 0, 2.5, -12.5, 12.5)
    g.solido(-9.5, 9.5, 2.5, 8.5, -9.5, 9.5)
    # Fuste en tramos
    y = 8.5
    for (r0, r1, h, k) in [(7.5, 7.0, 10.0, "panel"), (7.8, 7.8, 1.2, "acento"), (6.6, 6.0, 12.0, "panel"),
                           (7.0, 7.0, 1.0, "metal_osc"), (5.6, 5.0, 12.0, "panel"), (6.2, 6.2, 1.4, "acento"),
                           (4.6, 3.6, alto - 46.0, "panel"), (3.8, 1.0, 6.0, "panel_osc")]:
        g.cil(0, y, 0, r0, r1, h, k, lados=24)
        y += h
    g.solido(-6.5, 6.5, 8.5, alto - 10, -6.5, 6.5)
    # Nervios verticales con franja de luz
    for j in range(6):
        a = j * math.pi / 3
        c, s = math.cos(a), math.sin(a)
        g.tubo((c * 7.4, 9.0, s * 7.4), (c * 5.0, 40.0, s * 5.0), 0.35, "metal_osc", lados=6)
        g.tubo((c * 7.6, 10.0, s * 7.6), (c * 5.2, 38.0, s * 5.2), 0.12, "luz_acento", lados=4)
    # Plataforma intermedia con barandilla (anillo)
    g.cil(0, 21.0, 0, 10.5, 10.5, 0.5, "metal_osc", lados=24)
    for j in range(24):
        a0 = j * math.pi / 12
        a1 = (j + 1) * math.pi / 12
        g.tubo((math.cos(a0) * 10.3, 22.5, math.sin(a0) * 10.3), (math.cos(a1) * 10.3, 22.5, math.sin(a1) * 10.3), 0.05, "amarillo", lados=4)
        g.tubo((math.cos(a0) * 10.3, 21.5, math.sin(a0) * 10.3), (math.cos(a0) * 10.3, 22.5, math.sin(a0) * 10.3), 0.04, "amarillo", lados=4)
    # Arranques de puente (las pasarelas de la lamina 2) a E y O
    for lado in (1, 3):
        g.push(lado=lado)
        g.caja(-1.6, 1.6, 17.0, 18.0, -16.0, -6.0, "panel_osc")
        g.caja(-1.8, -1.5, 18.0, 19.0, -16.0, -6.0, "metal")
        g.caja(1.5, 1.8, 18.0, 19.0, -16.0, -6.0, "metal")
        g.prisma(-1.0, 1.0, -16.0, -14.0, 0, 17.0, "hormigon", dentro=0.2)
        g.solido(-1.0, 1.0, 0, 17.0, -16.0, -14.0)
        g.pop()
    # Tuberias que bajan al suelo
    for j in range(4):
        a = math.pi / 4 + j * math.pi / 2
        c, s = math.cos(a), math.sin(a)
        g.tubo((c * 9.0, 2.5, s * 9.0), (c * 7.0, 14.0, s * 7.0), 0.5, "metal", lados=10)
        g.tubo((c * 13.5, 0.0, s * 13.5), (c * 9.0, 2.5, s * 9.0), 0.5, "metal", lados=10)
    antena(g, 0, alto, 0, 10.0, r=0.2)
    antena(g, 1.6, alto - 4.0, 0, 6.0)
    g.push(0, 0, -11.0)
    compuerta(g, 0.0)
    g.pop()
    g.ancla("puesto", 0.0, 21.5, -10.0)
    g.ancla("nido", 9.5, 21.5, 2.0)
    g.ancla("humo", 0.0, alto + 1.0, 0.0)
    g.ancla("luz", 0.0, 10.0, -14.0, 1.0, 0.6, 0.25, 30.0)
    return g.objeto("bd_heroe_espira_nucleo_v%d" % var, (28.0, 32.0), alto + 10.0)


def heroe_torres_cupula(var=0):
    """Lamina 3: torres de procesado atmosferico entre dos cupulas, con tuberias presurizadas."""
    g = G()
    # Plataforma
    g.prisma(-24, 24, -14, 14, 0, 2.0, "hormigon_osc", dentro=0.6)
    g.solido(-24, 24, 0, 2.0, -14, 14)
    # Cupulas (dos o una segun variante)
    for s in ((-1, 1) if var == 0 else (1,)):
        cx = s * 15.0
        g.cil(cx, 2.0, 0, 9.5, 9.5, 2.5, "panel", lados=28)
        g.cupula(cx, 4.5, 0, 9.5, "panel", alto=0.62)
        for j in range(8):
            a = j * math.pi / 4
            g.tubo((cx + math.cos(a) * 9.6, 4.5, math.sin(a) * 9.6), (cx + math.cos(a) * 2.0, 10.0, math.sin(a) * 2.0), 0.12, "metal_osc", lados=4)
        g.cil(cx, 10.3, 0, 2.2, 1.6, 0.8, "metal_osc", lados=12)
        g.solido(cx - 8.0, cx + 8.0, 2.0, 9.5, -8.0, 8.0)
    # Torre principal: bloque alto con contrafuertes y torres secundarias
    def torre(cx, cz, w, d, h):
        g.prisma(cx - w, cx + w, cz - d, cz + d, 2.0, h, "panel", dentro=0.5)
        g.solido(cx - w, cx + w, 2.0, h, cz - d, cz + d)
        for s in (-1, 1):
            x0 = cx + s * w
            g.prisma(min(x0, x0 + s * 1.4), max(x0, x0 + s * 1.4), cz - d * 0.6, cz + d * 0.6, 2.0, h * 0.7,
                     "hormigon", dentro=0.3)
        g.push(cx, 0, cz - d)
        costuras(g, -w + 0.4, w - 0.4, 3.0, h - 2.0, 0.0, paso=1.6, k="panel_osc")
        for y in range(8, int(h) - 4, 9):
            ventanas(g, -w + 0.8, w - 0.8, y, y + 1.2, -0.05, 3)
        g.pop()
        g.caja(cx - w + 0.3, cx + w - 0.3, h, h + 1.5, cz - d + 0.3, cz + d - 0.3, "panel_osc")
        ventilador(g, cx - w * 0.4, h + 1.5, cz, 0.7)
        antena(g, cx + w * 0.4, h + 1.5, cz, 6.0)
    torre(0.0, 0.0, 4.5, 4.5, 52.0 if var == 0 else 44.0)
    torre(-4.0, 7.5, 2.5, 2.5, 36.0)
    torre(5.0, 7.0, 2.2, 2.2, 30.0)
    # Tuberias presurizadas que corren por la plataforma
    for z in (-11.5, 11.5):
        g.tubo((-24, 2.6, z), (24, 2.6, z), 0.6, "metal", lados=12)
        g.tubo((-24, 3.9, z), (24, 3.9, z), 0.4, "acento", lados=10)
        for x in range(-22, 23, 4):
            g.caja(x - 0.15, x + 0.15, 2.0, 4.5, z - 0.8, z + 0.8, "metal_osc")
    g.push(0, 0, -14.0)
    compuerta(g, 0.0)
    g.pop()
    g.ancla("nido", -15.0, 10.6, 0.0)
    g.ancla("puesto", 0.0, 53.5 if var == 0 else 45.5, 0.0)
    g.ancla("luz", 0.0, 8.0, -17.0, 1.0, 0.75, 0.5, 30.0)
    return g.objeto("bd_heroe_torres_cupula_v%d" % var, (48.0, 30.0), 60.0)


def heroe_chimeneas(var=0):
    """Lamina 4: dos torres inyectoras hiperbolicas e inclinadas sobre la nave de proceso."""
    g = G()
    # Nave de proceso (larga, con contrafuertes y tejado escalonado)
    L, W = 26.0, 9.0
    g.prisma(-L, L, -W, W, 0, 9.0, "panel", dx0=0.0, dx1=0.0, dz0=1.6, dz1=1.6)
    g.solido(-L, L, 0, 9.0, -W, W)
    g.caja(-L + 2, L - 2, 9.0, 12.0, -W + 3.0, W - 3.0, "hormigon")
    g.solido(-L + 2, L - 2, 9.0, 12.0, -W + 3.0, W - 3.0)
    for x in range(-int(L) + 4, int(L) - 3, 6):
        for s in (-1, 1):
            g.push(x, 0, 0, 0 if s < 0 else 2)
            g.prisma(-0.9, 0.9, -W - 2.2, -W, 0, 7.0, "hormigon_osc", dz0=1.8)
            g.pop()
        ventilador(g, x, 12.0, 0, 1.0)
    g.push(0, 0, -W)
    for x in range(-int(L) + 7, int(L) - 6, 6):
        g.push(x, 0, 0)
        ventanas(g, -1.5, 1.5, 5.5, 6.6, -1.6, 2)
        g.pop()
    franja(g, -L + 1, L - 1, 3.8, 4.2, -1.65)
    g.pop()
    # Las dos chimeneas
    alto = 48.0 if var == 0 else 40.0
    for (cx, inc) in ((-12.0, -0.10), (12.0, 0.08)):
        anillos = []
        n = 9
        for i in range(n + 1):
            t = i / n
            y = 9.0 + t * alto
            r = 7.0 - 3.2 * math.sin(t * math.pi * 0.85) + (0.6 if i == n else 0.0)
            ox = cx + inc * (y - 9.0)
            pts = []
            for j in range(20):
                a = 2 * math.pi * j / 20
                pts.append((ox + math.cos(a) * r, y, math.sin(a) * r))
            anillos.append(pts)
        g.loft(anillos, "hormigon", tapa=False)
        # interior negro de la boca
        top = 9.0 + alto
        ox = cx + inc * alto
        g.cil(ox, top - 3.0, 0, 3.8, 3.8, 2.9, "negro", lados=20)
        # Franjas naranja y escalerilla
        g.cil(cx + inc * 4.0, 12.5, 0, 6.6, 6.5, 0.6, "acento", lados=20)
        g.cil(cx + inc * (alto * 0.7), 9.0 + alto * 0.7, 0, 4.4, 4.5, 0.5, "acento", lados=20)
        g.solido(cx - 5.5, cx + 5.5, 9.0, 9.0 + alto * 0.8, -5.5, 5.5)
        g.ancla("humo", ox, top + 0.5, 0.0)
        baliza(g, ox + 3.9, top, 0.0)
    g.push(0, 0, -W - 2.2)
    compuerta(g, 0.0)
    g.pop()
    g.ancla("nido", 0.0, 12.0, -3.0)
    g.ancla("puesto", -20.0, 9.0, -6.0)
    g.ancla("puesto", 20.0, 9.0, 6.0)
    g.ancla("luz", 0.0, 8.0, -15.0, 1.0, 0.8, 0.55, 32.0)
    return g.objeto("bd_heroe_chimeneas_v%d" % var, (2 * L + 2, 2 * W + 8.0), alto + 12.0)


# ============================================================ EDIFICIOS
def hab_modulo():
    """Modulo habitacional: caja de esquinas achaflanadas con puerta, ventanas y tejado tecnico."""
    g = G()
    X, Z, H = 5.0, 3.0, 3.6
    g.prisma(-X, X, -Z, Z, 0, H, "panel", dentro=0.25)
    g.solido(-X, X, 0, H, -Z, Z)
    g.caja(-X - 0.1, X + 0.1, 0, 0.5, -Z - 0.1, Z + 0.1, "hormigon_osc")
    franja(g, -X + 0.3, X - 0.3, 2.6, 2.8, -Z + 0.02)
    ventanas(g, -X + 0.6, -1.4, 1.5, 2.3, -Z + 0.06, 2)
    ventanas(g, 1.4, X - 0.6, 1.5, 2.3, -Z + 0.06, 2)
    g.caja(-0.7, 0.7, 0, 2.3, -Z - 0.05, -Z + 0.1, "metal_osc")
    g.caja(-0.55, 0.55, 0.05, 2.2, -Z - 0.08, -Z - 0.05, "metal")
    g.caja(-0.9, 0.9, 2.3, 2.6, -Z - 0.5, -Z + 0.1, "panel_osc")
    ventilador(g, -2.0, H, 0.0, 0.6)
    g.caja(1.2, 3.8, H, H + 0.6, -1.2, 1.2, "panel_osc")
    antena(g, 3.5, H + 0.6, 0.8, 2.5)
    g.ancla("luz", 0.0, 2.8, -Z - 1.0, 1.0, 0.8, 0.55, 7.0)
    return g.objeto("bd_hab_modulo", (2 * X, 2 * Z), H + 3.0)


def hospital():
    g = G()
    X, Z, H = 5.0, 3.5, 3.8
    g.prisma(-X, X, -Z, Z, 0, H, "blanco", dentro=0.3)
    g.solido(-X, X, 0, H, -Z, Z)
    g.caja(-X - 0.1, X + 0.1, 0, 0.5, -Z - 0.1, Z + 0.1, "hormigon_osc")
    # Cruz roja en el frente y en el tejado
    g.caja(-0.25, 0.25, 1.6, 3.0, -Z + 0.22, -Z + 0.3, "rojo")
    g.caja(-0.7, 0.7, 2.05, 2.55, -Z + 0.2, -Z + 0.3, "rojo")
    g.caja(-0.4, 0.4, H, H + 0.02, -1.5, 1.5, "rojo")
    g.caja(-1.5, 1.5, H, H + 0.02, -0.4, 0.4, "rojo")
    ventanas(g, -X + 0.6, -1.4, 1.5, 2.3, -Z + 0.12, 2)
    ventanas(g, 1.4, X - 0.6, 1.5, 2.3, -Z + 0.12, 2)
    g.caja(-X + 0.4, -X + 2.4, 0, 2.4, -Z - 1.8, -Z, "panel_osc")
    g.caja(-X + 0.6, -X + 2.2, 0.05, 2.2, -Z - 1.85, -Z - 1.8, "metal")
    g.ancla("luz", 0.0, 3.0, -Z - 1.0, 0.9, 1.0, 0.9, 7.0)
    return g.objeto("bd_hospital", (2 * X, 2 * Z), H + 0.5)


def bunker_municion():
    """Bunker bajo, de taludes inclinados y porton blindado (el 'ammo bunker')."""
    g = G()
    X, Z, H = 4.5, 4.5, 3.2
    g.prisma(-X, X, -Z, Z, 0, H, "hormigon", dentro=1.3)
    g.solido(-X, X, 0, H * 0.8, -Z, Z)
    g.caja(-X + 1.4, X - 1.4, H, H + 0.25, -Z + 1.4, Z - 1.4, "hormigon_osc")
    g.push(0, 0, -Z + 0.9)
    g.prisma(-2.0, 2.0, -0.9, 0.0, 0, 2.8, "hormigon_osc", dentro=0.2)
    porton(g, 2.8, 2.3, -0.9)
    g.pop()
    peligro(g, -X + 0.5, X - 0.5, 0.0, 0.4, -Z, paso=0.5)
    ventilador(g, 0.0, H + 0.25, 1.0, 0.5)
    baliza(g, 1.8, H + 0.25, -1.0)
    return g.objeto("bd_bunker_municion", (2 * X, 2 * Z), H + 1.0)


def hangar():
    """Hangar grande de frente abierto, con tejado de chapa en diente y viga puente."""
    g = G()
    X, Z, H = 15.0, 10.0, 10.0
    # Muros laterales y trasero (angulosos)
    for s in (-1, 1):
        g.prisma(s * X - (1.2 if s > 0 else 0.0), s * X + (0.0 if s > 0 else 1.2), -Z, Z, 0, H, "hormigon", dx0=0.4 if s < 0 else 0.0, dx1=0.4 if s > 0 else 0.0)
        g.solido(min(s * X, s * X - s * 1.2), max(s * X, s * X - s * 1.2), 0, H, -Z, Z)
    g.prisma(-X, X, Z - 1.2, Z, 0, H, "hormigon", dz1=0.4)
    g.solido(-X, X, 0, H, Z - 1.2, Z)
    # Tejado: losa con dientes de sierra
    g.caja(-X - 0.4, X + 0.4, H, H + 0.6, -Z - 0.6, Z + 0.4, "panel_osc")
    for i in range(5):
        x0 = -X + i * (2 * X / 5)
        g.hexa([(x0, H + 0.6, -Z), (x0 + 2 * X / 5, H + 0.6, -Z), (x0 + 2 * X / 5, H + 0.6, Z), (x0, H + 0.6, Z),
                (x0, H + 2.4, -Z), (x0 + 0.3, H + 2.4, -Z), (x0 + 0.3, H + 2.4, Z), (x0, H + 2.4, Z)], "panel")
        g.caja(x0 + 0.05, x0 + 0.28, H + 0.7, H + 2.3, -Z + 0.5, Z - 0.5, "ventana")
    # Dintel frontal con franjas
    g.caja(-X, X, H - 1.6, H, -Z - 0.5, -Z + 0.6, "panel_osc")
    peligro(g, -X + 0.6, X - 0.6, H - 1.4, H - 1.0, -Z - 0.5, paso=0.8)
    # Suelo interior y marcas
    g.caja(-X + 1.2, X - 1.2, 0, 0.06, -Z, Z - 1.2, "hormigon_osc")
    g.caja(-0.15, 0.15, 0.06, 0.08, -Z + 1, Z - 3, "amarillo")
    # Grua puente
    g.caja(-X + 1.3, X - 1.3, H - 2.3, H - 1.8, 2.0, 2.6, "amarillo")
    g.caja(-1.0, 1.0, H - 2.8, H - 2.3, 1.7, 2.9, "metal_osc")
    g.tubo((0, H - 2.8, 2.3), (0, 3.5, 2.3), 0.03, "metal", lados=4)
    g.cil(0, 3.2, 2.3, 0.35, 0.2, 0.4, "amarillo", lados=8)
    # Banco de trabajo y armarios al fondo
    for x in (-10.0, -6.0, 6.0, 10.0):
        g.caja(x - 1.4, x + 1.4, 0, 2.2, Z - 2.0, Z - 1.2, "panel_osc", solido=True)
        g.caja(x - 1.3, x + 1.3, 1.6, 2.0, Z - 2.05, Z - 2.0, "acento")
    g.caja(-3.0, 3.0, 0, 0.95, Z - 3.4, Z - 2.4, "metal", solido=True)
    # Luces de techo
    for x in (-8.0, 0.0, 8.0):
        g.caja(x - 1.2, x + 1.2, H - 0.25, H - 0.05, -2.0, -1.6, "luz")
        g.ancla("luz", x, H - 1.0, -2.0, 1.0, 0.92, 0.8, 16.0)
    antena(g, X - 1.0, H + 0.6, Z - 1.0, 4.0)
    g.ancla("puesto", 0.0, 0.0, -Z - 2.0)
    g.ancla("vehiculo", 0.0, 0.0, -1.0)
    return g.objeto("bd_hangar", (2 * X, 2 * Z), H + 3.0)


def centro_mando():
    """Centro de mando: dos plantas, mirador acristalado en voladizo, antenas y radar."""
    g = G()
    X, Z, H = 8.0, 6.0, 4.0
    g.prisma(-X, X, -Z, Z, 0, H, "hormigon", dentro=0.4)
    g.solido(-X, X, 0, H, -Z, Z)
    g.prisma(-X + 1.2, X - 1.2, -Z - 1.2, Z - 1.2, H, 2 * H, "panel", dx0=0.3, dx1=0.3, dz0=-0.4, dz1=0.3)
    g.solido(-X + 1.2, X - 1.2, H, 2 * H, -Z - 1.2, Z - 1.2)
    # Mirador: cristal corrido inclinado en la planta alta
    g.hexa([(-X + 1.6, H + 1.0, -Z - 1.25), (X - 1.6, H + 1.0, -Z - 1.25), (X - 1.6, H + 1.0, -Z - 1.0), (-X + 1.6, H + 1.0, -Z - 1.0),
            (-X + 1.6, 2 * H - 0.6, -Z - 1.6), (X - 1.6, 2 * H - 0.6, -Z - 1.6), (X - 1.6, 2 * H - 0.6, -Z - 1.35), (-X + 1.6, 2 * H - 0.6, -Z - 1.35)], "cristal")
    for i in range(8):
        x = -X + 1.6 + i * (2 * X - 3.2) / 7
        g.tubo((x, H + 1.0, -Z - 1.3), (x, 2 * H - 0.6, -Z - 1.65), 0.06, "metal_osc", lados=4)
    g.caja(-X + 2.0, X - 2.0, H + 1.6, H + 2.0, -Z - 0.9, -Z - 0.8, "pantalla")
    # Puerta de planta baja
    g.push(0, 0, -Z)
    porton(g, 2.4, 2.6, 0.0)
    ventanas(g, -X + 0.8, -2.0, 1.4, 2.4, -0.02, 2)
    ventanas(g, 2.0, X - 0.8, 1.4, 2.4, -0.02, 2)
    g.pop()
    # Tejado
    g.caja(-X + 1.0, X - 1.0, 2 * H, 2 * H + 0.4, -Z - 1.4, Z - 1.0, "panel_osc")
    ventilador(g, -4.0, 2 * H + 0.4, 2.0, 0.8)
    ventilador(g, -1.5, 2 * H + 0.4, 2.0, 0.8)
    antena(g, 5.5, 2 * H + 0.4, 3.0, 8.0, r=0.1)
    antena(g, 6.2, 2 * H + 0.4, 1.5, 5.0)
    parabolica(g, 3.0, 2 * H + 0.4, 0.0, r=1.0, giro=0.6)
    # Radar giratorio: subnodo aparte
    g.cil(-4.5, 2 * H + 0.4, -2.5, 0.4, 0.3, 1.2, "metal")
    g.ancla("gira", -4.5, 2 * H + 1.6, -2.5, "bd_radar_cabeza", 0.8)
    g.ancla("puesto", 0.0, 2 * H + 0.4, -4.0)
    g.ancla("nido", 2.0, 2 * H + 0.4, 3.0)
    g.ancla("luz", 0.0, 3.0, -Z - 2.0, 1.0, 0.8, 0.55, 10.0)
    return g.objeto("bd_centro_mando", (2 * X, 2 * Z + 1.2), 2 * H + 9.0)


def radar_cabeza():
    """La cabeza del radar (gira en el cliente)."""
    g = G()
    g.caja(-0.5, 0.5, 0, 0.5, -0.5, 0.5, "panel_osc")
    g.hexa([(-2.4, 0.5, -0.2), (2.4, 0.5, -0.2), (2.4, 0.5, 0.0), (-2.4, 0.5, 0.0),
            (-2.4, 1.9, -0.6), (2.4, 1.9, -0.6), (2.4, 1.9, -0.4), (-2.4, 1.9, -0.4)], "blanco")
    for i in range(7):
        x = -2.1 + i * 0.7
        g.caja(x - 0.03, x + 0.03, 0.55, 1.85, -0.25, -0.05, "metal_osc")
    baliza(g, 0.0, 1.9, -0.5)
    return g.objeto("bd_radar_cabeza", (4.8, 1.0), 2.2)


def almacen():
    g = G()
    X, Z, H = 10.0, 5.0, 6.5
    g.prisma(-X, X, -Z, Z, 0, H, "panel", dx0=0.0, dx1=0.0, dz0=0.6, dz1=0.6)
    g.solido(-X, X, 0, H, -Z, Z)
    g.hexa([(-X - 0.3, H, -Z + 0.3), (X + 0.3, H, -Z + 0.3), (X + 0.3, H, Z - 0.3), (-X - 0.3, H, Z - 0.3),
            (-X - 0.3, H + 1.6, -0.6), (X + 0.3, H + 1.6, -0.6), (X + 0.3, H + 1.6, 0.6), (-X - 0.3, H + 1.6, 0.6)], "metal")
    g.push(0, 0, -Z + 0.6)
    for x in (-5.0, 5.0):
        g.push(x, 0, 0)
        porton(g, 4.0, 4.2, 0.0)
        g.pop()
    costuras(g, -X + 0.2, X - 0.2, 0.3, H - 0.3, 0.0, paso=2.0, k="panel_osc")
    franja(g, -X, X, H - 1.2, H - 0.9, -0.05)
    g.pop()
    g.push(0, 0, Z, 2)
    tuberia_pared(g, -X + 0.5, X - 0.5, 4.5, 0.0, r=0.25)
    g.pop()
    baliza(g, -X + 0.5, H + 0.2, -Z + 0.8)
    baliza(g, X - 0.5, H + 0.2, -Z + 0.8)
    g.ancla("luz", 0.0, H - 1.0, -Z - 1.5, 1.0, 0.85, 0.65, 14.0)
    return g.objeto("bd_almacen", (2 * X, 2 * Z), H + 1.6)


def planta_energia():
    """Planta de energia: bloque con disipadores, transformadores y cableado."""
    g = G()
    X, Z, H = 7.0, 5.0, 5.0
    g.prisma(-X, X, -Z, Z, 0, H, "hormigon", dentro=0.6)
    g.solido(-X, X, 0, H, -Z, Z)
    # Ventiladores grandes en el tejado (rejilla de 2x3 como la lamina 1)
    for i in range(3):
        for j in range(2):
            ventilador(g, -4.0 + i * 4.0, H, -2.0 + j * 4.0, 1.4)
    # Aletas disipadoras a los lados
    for s in (-1, 1):
        for k in range(10):
            z = -Z + 0.6 + k * (2 * Z - 1.2) / 9
            g.caja(min(s * X, s * (X + 0.9)), max(s * X, s * (X + 0.9)), 0.6, H - 1.0, z - 0.04, z + 0.04, "metal")
    # Transformadores delante
    for x in (-3.5, 3.5):
        g.caja(x - 1.2, x + 1.2, 0, 2.2, -Z - 2.6, -Z - 0.6, "panel_osc", solido=True)
        for k in range(3):
            g.cil(x - 0.6 + k * 0.6, 2.2, -Z - 1.6, 0.12, 0.08, 1.0, "blanco", lados=6)
        peligro(g, x - 1.2, x + 1.2, 1.6, 1.9, -Z - 2.6, paso=0.4)
    g.push(0, 0, -Z + 0.6)
    porton(g, 2.0, 2.4, 0.0)
    g.pop()
    g.ancla("luz", 0.0, 3.0, -Z - 3.0, 1.0, 0.75, 0.4, 10.0)
    return g.objeto("bd_planta_energia", (2 * X + 1.8, 2 * Z + 2.6), H + 1.0)


def cupula_bioma():
    """Cupula de cristal con vegetacion dentro (lamina 4: Biome Dome)."""
    g = G()
    R = 9.0
    g.cil(0, 0, 0, R + 0.5, R + 0.4, 1.2, "hormigon", lados=32)
    g.solido(-R, R, 0, 1.2, -R, R)
    g.cupula(0, 1.2, 0, R, "cupula", lados=32, anillos=10, alto=0.8)
    g.solido(-R * 0.7, R * 0.7, 1.2, R * 0.7, -R * 0.7, R * 0.7)
    # Costillas del entramado
    for j in range(12):
        a = j * math.pi / 6
        prev = None
        for i in range(11):
            fi = (math.pi / 2) * i / 10
            p = (math.cos(fi) * math.cos(a) * (R + 0.05), 1.2 + math.sin(fi) * R * 0.8, math.cos(fi) * math.sin(a) * (R + 0.05))
            if prev:
                g.tubo(prev, p, 0.08, "metal", lados=4)
            prev = p
    for i in (3, 6):
        fi = (math.pi / 2) * i / 10
        r = math.cos(fi) * (R + 0.05)
        y = 1.2 + math.sin(fi) * R * 0.8
        for j in range(24):
            a0 = j * math.pi / 12
            a1 = (j + 1) * math.pi / 12
            g.tubo((math.cos(a0) * r, y, math.sin(a0) * r), (math.cos(a1) * r, y, math.sin(a1) * r), 0.07, "metal", lados=4)
    # Arboles y arbustos dentro
    rnd = random.Random(7)
    for k in range(14):
        a = rnd.random() * 2 * math.pi
        d = rnd.random() * (R - 2.5)
        x, z = math.cos(a) * d, math.sin(a) * d
        h = 1.5 + rnd.random() * 3.0
        g.tubo((x, 1.2, z), (x, 1.2 + h, z), 0.12, "oxido", lados=5)
        g.esfera(x, 1.2 + h + 0.6, z, 1.0 + rnd.random() * 0.8, "planta", lados=8, anillos=5)
    # Esclusa de entrada
    g.push(0, 0, -R - 0.4)
    g.caja(-1.6, 1.6, 0, 3.0, -2.2, 0.6, "panel", solido=True)
    g.caja(-1.0, 1.0, 0.1, 2.5, -2.25, -2.2, "metal_osc")
    g.pop()
    g.ancla("luz", 0.0, 4.0, 0.0, 0.7, 1.0, 0.6, 12.0)
    return g.objeto("bd_cupula_bioma", (2 * R + 1, 2 * R + 3), R + 1.5)


def tanques():
    """Tres depositos cilindricos con escalerillas y colector."""
    g = G()
    for (x, z, r, h) in ((-4.0, 0.0, 2.6, 7.0), (2.0, -2.0, 2.2, 6.0), (2.6, 3.0, 1.8, 5.0)):
        g.cil(x, 0, z, r + 0.2, r + 0.2, 0.5, "hormigon_osc", lados=20)
        g.cil(x, 0.5, z, r, r, h, "blanco", lados=20, solido=True)
        g.esfera(x, 0.5 + h, z, r, "blanco", lados=20, anillos=8, achat=0.3)
        g.cil(x, 0.5 + h * 0.35, z, r + 0.05, r + 0.05, 0.4, "acento", lados=20)
        escalerilla(g, x, z - r - 0.15, 0.5, 0.5 + h)
        g.tubo((x, 1.2, z), (0.0, 1.2, 5.5), 0.22, "metal", lados=8)
    g.caja(-1.0, 1.0, 0, 1.6, 5.0, 6.2, "panel_osc", solido=True)
    return g.objeto("bd_tanques", (13.0, 13.0), 9.0)


def hidroponia():
    """Invernadero abierto de estanterias verdes (lamina 2: hydro-farm)."""
    g = G()
    X, Z = 7.0, 4.5
    g.caja(-X, X, 0, 0.3, -Z, Z, "hormigon_osc", solido=False)
    for fila in range(3):
        z = -Z + 1.5 + fila * 3.0
        for piso in range(4):
            y = 0.3 + piso * 0.9
            g.caja(-X + 0.6, X - 0.6, y, y + 0.08, z - 0.6, z + 0.6, "metal")
            g.caja(-X + 0.7, X - 0.7, y + 0.08, y + 0.32, z - 0.5, z + 0.5, "planta")
            g.caja(-X + 0.7, X - 0.7, y + 0.78, y + 0.82, z - 0.45, z + 0.45, "verde")
        for x in (-X + 0.6, 0.0, X - 0.6):
            g.caja(x - 0.05, x + 0.05, 0.3, 3.9, z - 0.62, z + 0.62, "metal_osc")
        g.solido(-X + 0.6, X - 0.6, 0.3, 3.9, z - 0.6, z + 0.6)
    # Techo de lona sobre portico
    for x in (-X, X):
        for z in (-Z, Z):
            g.tubo((x, 0.3, z), (x, 4.6, z), 0.1, "metal", lados=6)
    g.hexa([(-X, 4.6, -Z), (X, 4.6, -Z), (X, 4.6, Z), (-X, 4.6, Z),
            (-X, 4.7, -Z), (X, 4.7, -Z), (X, 4.7, Z), (-X, 4.7, Z)], "lona")
    g.ancla("luz", 0.0, 3.5, 0.0, 0.5, 1.0, 0.45, 10.0)
    return g.objeto("bd_hidroponia", (2 * X, 2 * Z), 4.8)


# ============================================================ CONECTORES
def tuberia_recta():
    """10 m de tuberia doble sobre caballetes (eje Z)."""
    g = G()
    for z in (-5.0, -1.67, 1.67, 5.0):
        g.caja(-1.4, 1.4, 0, 0.3, z - 0.3, z + 0.3, "hormigon_osc")
        g.caja(-1.2, -1.0, 0.3, 2.0, z - 0.1, z + 0.1, "metal_osc")
        g.caja(1.0, 1.2, 0.3, 2.0, z - 0.1, z + 0.1, "metal_osc")
        g.caja(-1.2, 1.2, 1.9, 2.05, z - 0.12, z + 0.12, "metal_osc")
    g.tubo((-0.55, 1.45, -5.0), (-0.55, 1.45, 5.0), 0.42, "metal", lados=12)
    g.tubo((0.55, 1.35, -5.0), (0.55, 1.35, 5.0), 0.32, "acento", lados=12)
    g.solido(-1.2, 1.2, 0.3, 2.0, -5.0, 5.0)
    return g.objeto("bd_tuberia_recta", (2.8, 10.0), 2.1)


def tuberia_codo():
    """Codo de 90 grados que une el lado N (-Z) con el O (-X), en una celda de 5 x 5 m."""
    g = G()
    pasos = 6
    for (ox, r, k, y) in ((-0.55, 0.42, "metal", 1.45), (0.55, 0.32, "acento", 1.35)):
        prev = None
        R = 2.5 + ox
        for i in range(pasos + 1):
            a = (math.pi / 2) * i / pasos
            p = (-2.5 + R * math.cos(a), y, -2.5 + R * math.sin(a))
            if prev:
                g.tubo(prev, p, r, k, lados=12)
            prev = p
    g.caja(-1.4, 1.4, 0, 0.3, -0.3, 0.3, "hormigon_osc")
    g.solido(-2.5, 2.5, 0.3, 2.0, -2.5, 2.5)
    return g.objeto("bd_tuberia_codo", (5.0, 5.0), 2.1)


def pasarela():
    """10 m de pasarela elevada sobre patas (eje Z): puente entre edificios."""
    g = G()
    Y = 6.0
    g.caja(-1.3, 1.3, Y - 0.3, Y, -5.0, 5.0, "metal_osc")
    for i in range(10):
        z = -5.0 + i + 0.5
        g.caja(-1.25, 1.25, Y, Y + 0.03, z - 0.45, z + 0.45, "metal")
    for s in (-1, 1):
        g.push(s * 1.25, 0, 0, 1)
        barandilla(g, -5.0, 5.0, Y, 0.0)
        g.pop()
        g.caja(s * 1.3 - 0.15, s * 1.3 + 0.15, Y - 0.9, Y - 0.3, -5.0, 5.0, "panel_osc")
    for z in (-4.5, 4.5):
        for s in (-1, 1):
            g.prisma(s * 1.0 - 0.3, s * 1.0 + 0.3, z - 0.3, z + 0.3, 0, Y - 0.3, "hormigon", dentro=0.06)
        g.caja(-1.3, 1.3, Y - 1.4, Y - 0.9, z - 0.25, z + 0.25, "panel_osc")
        g.solido(-1.3, 1.3, 0, Y - 0.3, z - 0.3, z + 0.3)
    g.tubo((0.0, Y - 0.6, -5.0), (0.0, Y - 0.6, 5.0), 0.2, "metal", lados=8)
    g.ancla("luz", 0.0, Y + 2.0, 0.0, 1.0, 0.85, 0.6, 8.0)
    return g.objeto("bd_pasarela", (2.6, 10.0), Y + 1.2)


def muro():
    """10 m de muro perimetral anguloso, con contrafuertes y almenas (eje X, cara exterior a -Z)."""
    g = G()
    H = 4.5
    g.prisma(-5.0, 5.0, -0.9, 0.6, 0, H, "hormigon", dx0=0.0, dx1=0.0, dz0=0.6, dz1=0.15)
    g.solido(-5.0, 5.0, 0, H, -0.9, 0.6)
    for x in (-3.4, 3.4):
        g.prisma(x - 0.5, x + 0.5, -2.0, -0.9, 0, H - 0.6, "hormigon_osc", dz0=1.0, dx0=0.15, dx1=0.15)
    for i in range(5):
        x = -4.0 + i * 2.0
        g.caja(x - 0.55, x + 0.55, H, H + 0.6, -0.3, 0.45, "hormigon")
    costuras(g, -5.0, 5.0, 0.2, H - 0.8, -0.85, paso=2.5)
    franja(g, -5.0, 5.0, 0.0, 0.5, -0.9, k="hormigon_osc")
    # Pasillo de ronda por dentro
    g.caja(-5.0, 5.0, 2.9, 3.1, 0.6, 1.6, "metal_osc")
    g.solido(-5.0, 5.0, 2.9, 3.1, 0.6, 1.6)
    return g.objeto("bd_muro", (10.0, 3.6), H + 0.6)


def muro_esquina():
    """Bastion de esquina: torreon de 5 x 5 que une dos tramos de muro."""
    g = G()
    H = 6.0
    g.prisma(-2.6, 2.6, -2.6, 2.6, 0, H, "hormigon", dentro=0.5)
    g.solido(-2.6, 2.6, 0, H, -2.6, 2.6)
    g.caja(-2.3, 2.3, H, H + 0.25, -2.3, 2.3, "hormigon_osc")
    for lado in range(4):
        g.push(lado=lado)
        for x in (-1.6, 0.0, 1.6):
            g.caja(x - 0.4, x + 0.4, H + 0.25, H + 1.0, -2.3, -1.8, "hormigon")
        g.caja(-0.6, 0.6, H - 1.6, H - 1.3, -2.15, -2.05, "negro")
        g.pop()
    baliza(g, 0.0, H + 0.25, 0.0)
    g.ancla("puesto", 0.0, H + 0.25, 0.0)
    g.ancla("luz", 0.0, H + 2.0, 0.0, 1.0, 0.85, 0.6, 18.0)
    return g.objeto("bd_muro_esquina", (5.2, 5.2), H + 1.5)


def muro_porton():
    """Tramo de 10 m con porton de vehiculos abierto entre dos pilonos."""
    g = G()
    H = 6.0
    for s in (-1, 1):
        g.prisma(s * 3.8 - 1.2, s * 3.8 + 1.2, -1.4, 1.0, 0, H, "hormigon", dentro=0.35)
        g.solido(s * 3.8 - 1.2, s * 3.8 + 1.2, 0, H, -1.4, 1.0)
        baliza(g, s * 3.8, H, -0.2)
        g.caja(s * 2.75 - 0.08, s * 2.75 + 0.08, 0, H - 0.4, -1.5, -1.4, "luz_acento")
    g.caja(-2.6, 2.6, H - 1.2, H - 0.4, -1.2, 0.8, "panel_osc")
    peligro(g, -2.6, 2.6, H - 1.1, H - 0.6, -1.2, paso=0.5)
    # Barrera levadiza
    g.caja(-2.5, 2.4, 1.0, 1.15, -2.0, -1.85, "amarillo")
    g.caja(2.4, 2.9, 0, 1.3, -2.2, -1.6, "panel_osc", solido=True)
    g.ancla("puesto", -3.8, 0.0, -2.6)
    g.ancla("luz", 0.0, H - 0.8, -2.5, 1.0, 0.85, 0.6, 14.0)
    return g.objeto("bd_muro_porton", (10.0, 3.0), H + 0.6)


def barrera():
    """Barrera tipo 'jersey' de 3 m (los bloques de la lamina 1)."""
    g = G()
    g.hexa([(-1.5, 0, -0.35), (1.5, 0, -0.35), (1.5, 0, 0.35), (-1.5, 0, 0.35),
            (-1.5, 0.3, -0.33), (1.5, 0.3, -0.33), (1.5, 0.3, 0.33), (-1.5, 0.3, 0.33)], "hormigon")
    g.hexa([(-1.5, 0.3, -0.33), (1.5, 0.3, -0.33), (1.5, 0.3, 0.33), (-1.5, 0.3, 0.33),
            (-1.5, 1.05, -0.14), (1.5, 1.05, -0.14), (1.5, 1.05, 0.14), (-1.5, 1.05, 0.14)], "hormigon")
    g.caja(-1.5, 1.5, 0.75, 0.85, -0.22, 0.22, "acento")
    g.solido(-1.5, 1.5, 0, 1.05, -0.35, 0.35)
    return g.objeto("bd_barrera", (3.0, 0.7), 1.05)


def plataforma():
    """Plataforma de aterrizaje de 20 x 20 con marcas, luces y escalones (decorado: nadie aterriza)."""
    g = G()
    S = 10.0
    g.prisma(-S, S, -S, S, 0, 0.6, "hormigon_osc", dentro=0.3)
    g.caja(-S + 0.6, S - 0.6, 0.6, 0.62, -S + 0.6, S - 0.6, "panel_osc")
    # Marca circular y H
    for j in range(32):
        a0 = j * math.pi / 16
        a1 = (j + 1) * math.pi / 16
        g.tubo((math.cos(a0) * 6.5, 0.64, math.sin(a0) * 6.5), (math.cos(a1) * 6.5, 0.64, math.sin(a1) * 6.5), 0.18, "amarillo", lados=4)
    g.caja(-2.2, -1.5, 0.62, 0.66, -3.0, 3.0, "amarillo")
    g.caja(1.5, 2.2, 0.62, 0.66, -3.0, 3.0, "amarillo")
    g.caja(-1.5, 1.5, 0.62, 0.66, -0.35, 0.35, "amarillo")
    peligro(g, -S + 0.6, S - 0.6, 0.62, 0.66, -S + 1.2, sale=0.6, paso=1.0)
    for lado in range(4):
        g.push(lado=lado)
        for x in (-S + 1.0, 0.0, S - 1.0):
            g.cil(x, 0.62, -S + 0.9, 0.12, 0.12, 0.12, "luz_acento", lados=6)
        g.pop()
    g.solido(-S, S, 0, 0.6, -S, S)
    g.ancla("vehiculo", 0.0, 0.62, 0.0)
    return g.objeto("bd_plataforma", (2 * S, 2 * S), 0.7)


# ============================================================ DEFENSAS
def vls():
    """Lanzador antiaereo VLS: bloque blindado de 4 x 4 con 8 celdas y tapas, mas el radar de guiado."""
    g = G()
    g.prisma(-2.4, 2.4, -2.4, 2.4, 0, 2.2, "hormigon_osc", dentro=0.4)
    g.caja(-1.9, 1.9, 2.2, 2.6, -1.9, 1.9, "panel_osc")
    for i in range(4):
        for j in range(2):
            x = -1.35 + i * 0.9
            z = -0.55 + j * 1.1
            g.caja(x - 0.38, x + 0.38, 2.6, 2.66, z - 0.45, z + 0.45, "metal")
            g.caja(x - 0.3, x + 0.3, 2.66, 2.7, z - 0.38, z + 0.38, "acento")
            g.ancla("vls", x, 2.75, z)
    peligro(g, -1.9, 1.9, 2.2, 2.6, -1.9, paso=0.4)
    g.cil(2.0, 2.2, 2.0, 0.25, 0.2, 1.6, "metal", lados=8)
    g.caja(1.5, 2.5, 3.8, 4.6, 1.9, 2.1, "blanco")
    baliza(g, -2.0, 2.2, -2.0)
    g.solido(-2.4, 2.4, 0, 2.7, -2.4, 2.4)
    return g.objeto("bd_vls", (4.8, 4.8), 4.6)


def torre_vigia():
    """Torre de vigia de 10 m con garita, foco y escalerilla."""
    g = G()
    Y = 10.0
    for (x, z) in ((-1.4, -1.4), (1.4, -1.4), (1.4, 1.4), (-1.4, 1.4)):
        g.tubo((x * 1.3, 0, z * 1.3), (x, Y, z), 0.16, "metal_osc", lados=6)
        g.caja(x * 1.3 - 0.35, x * 1.3 + 0.35, 0, 0.4, z * 1.3 - 0.35, z * 1.3 + 0.35, "hormigon_osc")
    for y in (3.0, 6.5):
        for lado in range(4):
            g.push(lado=lado)
            f = 1.0 + 0.3 * (1 - y / Y)
            g.tubo((-1.4 * f, y, -1.4 * f), (1.4 * f, y + 2.0, -1.4 * f), 0.07, "metal", lados=4)
            g.pop()
    g.prisma(-2.2, 2.2, -2.2, 2.2, Y, Y + 0.4, "panel_osc", dentro=0.0)
    for lado in range(4):
        g.push(lado=lado)
        g.caja(-2.2, 2.2, Y + 0.4, Y + 1.3, -2.2, -2.0, "panel")
        g.pop()
    for (x, z) in ((-2.0, -2.0), (2.0, -2.0), (2.0, 2.0), (-2.0, 2.0)):
        g.caja(x - 0.1, x + 0.1, Y + 1.3, Y + 3.0, z - 0.1, z + 0.1, "metal_osc")
    g.prisma(-2.6, 2.6, -2.6, 2.6, Y + 3.0, Y + 3.6, "panel_osc", dentro=0.8)
    escalerilla(g, 0.0, 2.25, 0.0, Y + 0.4)
    # Foco
    g.cil(1.5, Y + 1.3, -1.6, 0.25, 0.3, 0.45, "metal_osc", lados=10)
    g.caja(1.25, 1.75, Y + 1.5, Y + 1.7, -2.05, -1.95, "luz")
    baliza(g, 0.0, Y + 3.6, 0.0)
    g.solido(-1.9, 1.9, 0, Y, -1.9, 1.9)
    g.solido(-2.2, 2.2, Y, Y + 1.3, -2.2, 2.2)
    g.ancla("puesto", 0.0, Y + 0.4, 0.0)
    g.ancla("luz", 1.5, Y + 1.5, -3.5, 1.0, 0.95, 0.85, 24.0)
    return g.objeto("bd_torre_vigia", (5.2, 5.2), Y + 4.2)


def nido():
    """Nido de francotirador: parapeto de sacos con lona, para tejados y alturas."""
    g = G()
    for lado in range(4):
        if lado == 2:
            continue
        g.push(lado=lado)
        sacos(g, -1.6, 1.6, -1.5, filas=3)
        g.pop()
    for (x, z) in ((-1.6, -1.6), (1.6, -1.6), (1.6, 1.6), (-1.6, 1.6)):
        g.tubo((x, 0, z), (x, 2.1, z), 0.05, "metal", lados=4)
    g.hexa([(-1.8, 2.1, -1.8), (1.8, 2.1, -1.8), (1.8, 2.0, 1.8), (-1.8, 2.0, 1.8),
            (-1.8, 2.16, -1.8), (1.8, 2.16, -1.8), (1.8, 2.06, 1.8), (-1.8, 2.06, 1.8)], "lona")
    g.caja(0.5, 1.3, 0, 0.5, 0.6, 1.2, "panel_osc")
    g.ancla("nido", 0.0, 0.0, 0.0)
    return g.objeto("bd_nido", (3.6, 3.6), 2.2)


def torreta_railgun():
    """Torreta pesada de railgun (decorado amenazante junto a los portones)."""
    g = G()
    g.prisma(-1.8, 1.8, -1.8, 1.8, 0, 1.6, "hormigon_osc", dentro=0.4)
    g.cil(0, 1.6, 0, 1.3, 1.1, 0.8, "panel_osc", lados=16)
    g.prisma(-1.0, 1.0, -1.2, 1.4, 2.4, 3.6, "panel", dx0=0.2, dx1=0.2, dz0=0.6, dz1=0.1)
    for s in (-0.35, 0.35):
        g.caja(s - 0.15, s + 0.15, 2.8, 3.1, -4.6, -1.0, "metal_osc")
        g.caja(s - 0.08, s + 0.08, 2.85, 3.05, -4.7, -4.6, "luz_acento")
    g.caja(-0.9, 0.9, 3.6, 3.75, -0.5, 0.9, "acento")
    g.solido(-1.8, 1.8, 0, 3.6, -1.8, 1.8)
    return g.objeto("bd_torreta_railgun", (3.6, 3.6), 3.8)


def inhibidor():
    """Mastil del inhibidor de guerra electronica."""
    g = G()
    g.prisma(-1.2, 1.2, -1.2, 1.2, 0, 1.0, "hormigon_osc", dentro=0.2)
    g.cil(0, 1.0, 0, 0.5, 0.35, 4.0, "panel", lados=10)
    for y in (2.5, 3.6, 4.6):
        for j in range(3):
            a = j * 2 * math.pi / 3
            g.caja(math.cos(a) * 0.5 - 0.2, math.cos(a) * 0.5 + 0.2, y, y + 0.7, math.sin(a) * 0.5 - 0.2, math.sin(a) * 0.5 + 0.2, "blanco")
    g.cil(0, 5.0, 0, 0.6, 0.6, 0.3, "acento", lados=10)
    antena(g, 0, 5.3, 0, 3.0)
    g.solido(-1.2, 1.2, 0, 5.0, -1.2, 1.2)
    return g.objeto("bd_inhibidor", (2.4, 2.4), 8.5)


def mastil_parabolicas():
    g = G()
    g.prisma(-1.4, 1.4, -1.4, 1.4, 0, 0.8, "hormigon_osc", dentro=0.2)
    parabolica(g, -0.5, 0.8, 0.0, r=1.4, giro=0.4, inclina=0.7)
    parabolica(g, 0.7, 0.8, 0.5, r=0.9, giro=2.4, inclina=0.5)
    antena(g, 0.8, 0.8, -0.8, 4.0)
    g.solido(-1.4, 1.4, 0, 2.2, -1.4, 1.4)
    return g.objeto("bd_parabolicas", (2.8, 2.8), 5.0)


def foco_torre():
    """Torre de focos de 8 m."""
    g = G()
    g.caja(-0.6, 0.6, 0, 0.3, -0.6, 0.6, "hormigon_osc")
    g.tubo((0, 0.3, 0), (0, 8.0, 0), 0.12, "metal", lados=8, r1=0.08)
    g.caja(-1.0, 1.0, 8.0, 8.1, -0.2, 0.2, "metal_osc")
    for x in (-0.7, 0.0, 0.7):
        g.caja(x - 0.25, x + 0.25, 8.1, 8.6, -0.35, -0.15, "metal_osc")
        g.caja(x - 0.2, x + 0.2, 8.15, 8.55, -0.37, -0.35, "luz")
    g.solido(-0.3, 0.3, 0, 8.0, -0.3, 0.3)
    g.ancla("luz", 0.0, 7.6, -1.5, 1.0, 0.95, 0.85, 22.0)
    return g.objeto("bd_foco", (1.2, 1.2), 8.6)


# ============================================================ ATREZO Y VEHICULOS
def contenedor():
    g = G()
    X, Z, H = 3.0, 1.25, 2.6
    g.caja(-X, X, 0, H, -Z, Z, "acento", solido=True)
    for i in range(16):
        x = -X + 0.2 + i * (2 * X - 0.4) / 15
        g.caja(x - 0.05, x + 0.05, 0.1, H - 0.1, -Z - 0.04, -Z, "acento")
        g.caja(x - 0.05, x + 0.05, 0.1, H - 0.1, Z, Z + 0.04, "acento")
    for x in (-X, X):
        g.caja(x - 0.06, x + 0.06, 0, H, -Z - 0.06, Z + 0.06, "metal_osc")
    g.caja(-X, X, H - 0.1, H, -Z - 0.06, Z + 0.06, "metal_osc")
    g.caja(-X, X, 0, 0.1, -Z - 0.06, Z + 0.06, "metal_osc")
    return g.objeto("bd_contenedor", (2 * X, 2 * Z), H)


def cajas_pila():
    g = G()
    rnd = random.Random(3)
    for (x, z, n) in ((-0.7, -0.6, 3), (0.7, -0.6, 2), (-0.7, 0.6, 2), (0.7, 0.6, 1), (1.9, 0.0, 1)):
        for k in range(n):
            s = 0.55 + rnd.random() * 0.08
            k_ = ["lona", "panel_osc", "oxido"][(k + int(x * 3)) % 3]
            g.caja(x - s, x + s, k * 1.12, k * 1.12 + 1.1, z - s, z + s, k_)
            g.caja(x - s - 0.02, x + s + 0.02, k * 1.12 + 0.45, k * 1.12 + 0.6, z - s - 0.02, z + s + 0.02, "metal_osc")
    g.solido(-1.3, 2.5, 0, 2.2, -1.2, 1.2)
    return g.objeto("bd_cajas", (3.8, 2.4), 3.4)


def bidones():
    g = G()
    for (x, z) in ((-0.6, -0.35), (0.0, -0.35), (0.6, -0.35), (-0.3, 0.3), (0.3, 0.3)):
        g.cil(x, 0, z, 0.3, 0.3, 0.9, "acento" if (x * 10) % 2 else "rojo", lados=12)
        g.cil(x, 0.3, z, 0.31, 0.31, 0.05, "metal_osc", lados=12)
        g.cil(x, 0.6, z, 0.31, 0.31, 0.05, "metal_osc", lados=12)
    g.solido(-0.9, 0.9, 0, 0.9, -0.65, 0.6)
    return g.objeto("bd_bidones", (1.8, 1.3), 0.9)


def rueda(g, x, y, z, r=0.55, ancho=0.4):
    g.tubo((x - ancho / 2, y, z), (x + ancho / 2, y, z), r, "goma", lados=14)
    g.tubo((x - ancho / 2 - 0.01, y, z), (x + ancho / 2 + 0.01, y, z), r * 0.55, "metal_osc", lados=8)


def rover():
    """Rover de reconocimiento sigiloso (lamina 1, panel de vehiculos)."""
    g = G()
    g.prisma(-1.1, 1.1, -2.4, 2.2, 0.6, 1.3, "panel", dx0=0.1, dx1=0.1, dz0=0.5, dz1=0.2)
    g.prisma(-0.9, 0.9, -1.0, 1.3, 1.3, 2.0, "panel_osc", dx0=0.25, dx1=0.25, dz0=0.6, dz1=0.2)
    g.caja(-0.75, 0.75, 1.45, 1.85, -1.05, -0.95, "cristal")
    for x in (-1.15, 1.15):
        for z in (-1.6, 0.0, 1.5):
            rueda(g, x, 0.55, z)
    g.caja(-0.3, 0.3, 2.0, 2.15, 0.2, 0.8, "acento")
    antena(g, 0.7, 2.0, 1.0, 1.5, r=0.03)
    g.solido(-1.4, 1.4, 0, 2.0, -2.4, 2.2)
    return g.objeto("bd_rover", (2.8, 4.6), 2.2)


def apc():
    """Transporte blindado 'Bastion' de seis ruedas."""
    g = G()
    g.prisma(-1.5, 1.5, -3.6, 3.4, 0.7, 1.8, "panel", dx0=0.0, dx1=0.0, dz0=0.9, dz1=0.3)
    g.prisma(-1.4, 1.4, -2.4, 3.2, 1.8, 2.8, "panel", dx0=0.35, dx1=0.35, dz0=0.6, dz1=0.2)
    g.caja(-1.1, 1.1, 2.1, 2.5, -2.45, -2.35, "cristal")
    for x in (-1.6, 1.6):
        for z in (-2.4, 0.0, 2.3):
            rueda(g, x, 0.65, z, r=0.65, ancho=0.5)
    g.cil(0.0, 2.8, 0.8, 0.6, 0.55, 0.45, "panel_osc", lados=10)
    g.tubo((0.0, 3.05, 0.6), (0.0, 3.1, -1.4), 0.07, "metal_osc", lados=6)
    franja(g, -1.4, 1.4, 1.2, 1.4, -3.6 + 0.01)
    g.solido(-1.8, 1.8, 0, 2.8, -3.6, 3.4)
    return g.objeto("bd_apc", (3.6, 7.0), 3.3)


def canonera():
    """Canonera VTOL 'Wraith' aparcada (lamina 1): fuselaje anguloso, alas con gondolas."""
    g = G()
    # Fuselaje: loft de secciones hexagonales de proa a cola (-Z es la proa)
    def seccion(z, w, h, y0):
        return [(-w, y0 + h * 0.35, z), (-w * 0.6, y0, z), (w * 0.6, y0, z), (w, y0 + h * 0.35, z), (w * 0.5, y0 + h, z), (-w * 0.5, y0 + h, z)]
    g.loft([seccion(-7.5, 0.15, 0.3, 2.1), seccion(-5.5, 1.0, 1.4, 1.5), seccion(-2.0, 1.6, 2.2, 1.2),
            seccion(2.5, 1.5, 2.1, 1.3), seccion(5.5, 0.8, 1.2, 1.9), seccion(7.0, 0.4, 0.6, 2.3)], "panel")
    g.hexa([(-0.8, 2.75, -5.2), (0.8, 2.75, -5.2), (0.6, 3.2, -3.0), (-0.6, 3.2, -3.0),
            (-0.7, 2.9, -5.0), (0.7, 2.9, -5.0), (0.5, 3.45, -3.1), (-0.5, 3.45, -3.1)], "cristal")
    # Alas y gondolas
    for s in (-1, 1):
        g.hexa([(s * 1.4, 2.4, -1.0), (s * 6.5, 2.6, 0.8), (s * 6.5, 2.6, 2.2), (s * 1.4, 2.4, 3.0),
                (s * 1.4, 2.7, -1.0), (s * 6.5, 2.75, 0.8), (s * 6.5, 2.75, 2.2), (s * 1.4, 2.7, 3.0)], "panel_osc")
        g.tubo((s * 6.0, 2.7, -0.5), (s * 6.0, 2.7, 3.2), 0.75, "panel", lados=10, r1=0.6)
        g.cil(s * 6.0, 2.0, 3.2, 0.5, 0.5, 0.2, "luz_acento", lados=10)
        g.tubo((s * 1.0, 0.0, -4.0), (s * 1.0, 1.5, -4.0), 0.1, "metal_osc", lados=6)
        g.tubo((s * 1.5, 0.0, 2.5), (s * 1.5, 1.4, 2.5), 0.12, "metal_osc", lados=6)
        g.caja(s * 1.5 - 0.3, s * 1.5 + 0.3, 0, 0.1, 2.2, 2.8, "goma")
    for s in (-1, 1):
        g.hexa([(s * 0.3, 2.9, 5.5), (s * 0.4, 2.9, 7.0), (s * 0.4, 3.0, 7.0), (s * 0.3, 3.0, 5.5),
                (s * 1.6, 4.6, 6.6), (s * 1.6, 4.6, 7.6), (s * 1.6, 4.7, 7.6), (s * 1.6, 4.7, 6.6)], "panel_osc")
    franja(g, -0.8, 0.8, 2.0, 2.3, -5.4)
    g.tubo((0, 1.6, -6.8), (0, 1.6, -8.4), 0.08, "metal_osc", lados=6)
    g.solido(-1.6, 1.6, 0, 3.4, -7.0, 7.0)
    g.solido(-6.8, 6.8, 2.0, 3.4, -1.0, 3.2)
    return g.objeto("bd_canonera", (13.6, 15.0), 4.8)


def grua():
    """Grua portico de carga (lamina 1: service crane / lamina 4)."""
    g = G()
    H = 9.0
    for x in (-4.5, 4.5):
        for z in (-1.5, 1.5):
            g.caja(x - 0.25, x + 0.25, 0, H, z - 0.25, z + 0.25, "amarillo", solido=True)
        g.caja(x - 0.3, x + 0.3, 0, 0.6, -2.0, 2.0, "panel_osc")
        g.tubo((x, 1.0, -1.5), (x, H - 1.0, 1.5), 0.08, "amarillo", lados=4)
    g.caja(-5.0, 5.0, H, H + 0.8, -1.8, 1.8, "amarillo")
    peligro(g, -5.0, 5.0, H, H + 0.8, -1.8, paso=0.8)
    g.caja(-0.8, 0.8, H - 0.6, H, -1.0, 1.0, "metal_osc")
    g.tubo((0, H - 0.6, 0), (0, 3.0, 0), 0.03, "metal", lados=4)
    g.cil(0, 2.6, 0, 0.3, 0.2, 0.4, "amarillo", lados=8)
    baliza(g, 4.5, H + 0.8, 0)
    return g.objeto("bd_grua", (10.0, 4.0), H + 1.4)


def generador_portatil():
    g = G()
    g.caja(-1.0, 1.0, 0, 1.2, -0.6, 0.6, "acento", solido=True)
    rejilla(g, -0.8, 0.8, 0.2, 1.0, -0.6)
    g.caja(-0.3, 0.3, 1.2, 1.5, -0.2, 0.2, "metal_osc")
    g.tubo((0.0, 1.5, 0.0), (0.0, 2.2, 0.0), 0.06, "metal_osc", lados=6)
    return g.objeto("bd_generador", (2.0, 1.2), 2.2)


# ============================================================ todo
HEROES = [lambda: heroe_torre_sensor(0), lambda: heroe_torre_sensor(1), lambda: heroe_espira_nucleo(0),
          lambda: heroe_espira_nucleo(1), lambda: heroe_torres_cupula(0), lambda: heroe_torres_cupula(1),
          lambda: heroe_chimeneas(0), lambda: heroe_chimeneas(1)]
PIEZAS = [hab_modulo, hospital, bunker_municion, hangar, centro_mando, radar_cabeza, almacen, planta_energia,
          cupula_bioma, tanques, hidroponia, tuberia_recta, tuberia_codo, pasarela, muro, muro_esquina,
          muro_porton, barrera, plataforma, vls, torre_vigia, nido, torreta_railgun, inhibidor,
          mastil_parabolicas, foco_torre, contenedor, cajas_pila, bidones, rover, apc, canonera, grua,
          generador_portatil]


def construye_todo(solo=None):
    obs = []
    for fn in HEROES + PIEZAS:
        ob = fn()
        if solo and ob.name not in solo:
            bpy.data.objects.remove(ob)
            continue
        obs.append(ob)
    return obs


def escribe_tablas():
    datos = {"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS}
    for ruta in (os.path.join(SALIDA, "colisiones.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_todo():
    obs = construye_todo()
    res = []
    for ob in obs:
        res.append((ob.name, exporta(ob, ob.name), len(ob.data.polygons)))
    escribe_tablas()
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[BASE] %-30s %4d KB  %5d caras" % (nombre, kb, caras))
