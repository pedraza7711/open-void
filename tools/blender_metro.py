# Subte de las ciudades: ascensor, estaciones, tunel, tren, salas por las que pasa el tren, galeria
# comercial y droide vendedor. Exportados a client/assets/metro/<pieza>.glb
#
# Se ejecuta DENTRO de Blender (MCP: exec(open(RUTA, encoding="utf-8").read())). Reutiliza material()
# y Pieza de blender_decoracion.py (solo las definiciones, sin generar nada).
#
# COORDENADAS: todo se modela en los ejes de GODOT (x, y ARRIBA, z) y en metros "de persona" (1,8 de
# alto): el juego coloca el subte dentro del nodo del hangar, que va escalado a 1,8 igual que el piloto
# a pie. El adaptador G convierte a los ejes de Blender ((x, y, z) -> (x, -z, y)) y el exportador los
# devuelve a y-arriba, asi que lo que se escribe aqui es lo que se ve en el juego.
#
# CONVENCIONES DE PIEZA (el codigo del juego las conoce):
#   ascensor  origen en el suelo, pegado al muro (x=0); el interior va hacia -x, la puerta esta en x=-2,6
#   estacion  centrada en x=0, suelo del anden a y=0, foso de las vias a y=-1,1
#   tunel     10 de largo, centrado en x=0, suelo (balasto) a y=-1,1
#   tren      un coche de 20, centrado, suelo a y=0
#   hoja      una hoja de puerta, ancho a lo largo de z, origen en el suelo

import bpy
import bmesh
import json
import math
import os
from mathutils import Vector

_ruta_base = r"E:\naves mmo\tools\blender_decoracion.py"
_texto = open(_ruta_base, encoding="utf-8").read()
_corte = _texto.index("# id, funcion, nombre, categoria")
_espacio = {}
exec(_texto[:_corte], _espacio)
material = _espacio["material"]
Pieza = _espacio["Pieza"]

SALIDA_METRO = r"E:\naves mmo\client\assets\metro"
os.makedirs(SALIDA_METRO, exist_ok=True)


# ------------------------------------------------------------ materiales
def mat_metro():
    m = {}
    m["hormigon"] = material("mt_hormigon", (0.36, 0.37, 0.40), 0.9)
    m["hormigon2"] = material("mt_hormigon_osc", (0.20, 0.21, 0.24), 0.9)
    m["metal"] = material("mt_metal", (0.16, 0.18, 0.22), 0.45, 0.8)
    m["metal_cl"] = material("mt_metal_claro", (0.55, 0.58, 0.63), 0.4, 0.8)
    m["amarillo"] = material("mt_amarillo", (0.85, 0.65, 0.05), 0.7)
    m["negro"] = material("mt_negro", (0.03, 0.03, 0.04), 0.8)
    m["blanco"] = material("mt_blanco", (0.80, 0.82, 0.85), 0.6)
    m["luz"] = material("mt_luz", (1.0, 0.96, 0.85), 0.4, 0.0, (1.0, 0.95, 0.82), 2.6)
    m["cian"] = material("mt_cian", (0.3, 0.8, 1.0), 0.3, 0.0, (0.25, 0.75, 1.0), 2.2)
    m["ambar"] = material("mt_ambar", (1.0, 0.6, 0.2), 0.3, 0.0, (1.0, 0.55, 0.15), 2.2)
    m["rojo"] = material("mt_rojo", (0.9, 0.15, 0.1), 0.3, 0.0, (1.0, 0.1, 0.05), 2.5)
    m["verde"] = material("mt_verde_luz", (0.3, 1.0, 0.5), 0.3, 0.0, (0.2, 1.0, 0.4), 2.5)
    m["cristal"] = material("mt_cristal", (0.60, 0.78, 0.92), 0.05, 0.0, None, 0.0, 0.16)
    m["agua"] = material("mt_agua", (0.05, 0.22, 0.30), 0.1, 0.0, (0.05, 0.35, 0.45), 1.2)
    m["roca"] = material("mt_roca", (0.14, 0.13, 0.13), 1.0)
    m["roca2"] = material("mt_roca_clara", (0.24, 0.22, 0.20), 1.0)
    m["teal"] = material("mt_teal", (0.05, 0.42, 0.40), 0.5, 0.3)
    m["naranja"] = material("mt_naranja", (0.85, 0.36, 0.08), 0.5, 0.3)
    m["asiento"] = material("mt_asiento", (0.10, 0.22, 0.30), 0.9)
    m["madera"] = material("mt_madera", (0.40, 0.27, 0.16), 0.8)
    m["planta"] = material("mt_planta", (0.10, 0.34, 0.12), 0.9)
    m["nucleo"] = material("mt_nucleo", (1.0, 0.45, 0.12), 0.3, 0.0, (1.0, 0.40, 0.08), 2.4)
    m["cristales"] = material("mt_cristales", (0.6, 0.35, 1.0), 0.2, 0.0, (0.55, 0.30, 1.0), 3.0)
    m["cristales2"] = material("mt_cristales2", (0.2, 0.9, 1.0), 0.2, 0.0, (0.15, 0.85, 1.0), 3.0)
    m["toldo1"] = material("mt_toldo1", (0.65, 0.16, 0.14), 0.9)
    m["toldo2"] = material("mt_toldo2", (0.14, 0.42, 0.55), 0.9)
    m["toldo3"] = material("mt_toldo3", (0.75, 0.62, 0.20), 0.9)
    return m


MT = mat_metro()


class G:
    """Adaptador: se escribe en ejes de Godot (x, y arriba, z); se dibuja en los de Blender."""

    def __init__(self, nombres):
        self.n = list(nombres)
        self.p = Pieza([MT[k] for k in self.n])

    def i(self, k):
        return self.n.index(k)

    def caja(self, x0, x1, y0, y1, z0, z1, k):
        """Caja por limites en ejes de Godot (los limites se ordenan solos)."""
        x0, x1 = min(x0, x1), max(x0, x1)
        y0, y1 = min(y0, y1), max(y0, y1)
        z0, z1 = min(z0, z1), max(z0, z1)
        if x1 - x0 < 1e-6 or y1 - y0 < 1e-6 or z1 - z0 < 1e-6:
            return
        mi = self.i(k)
        X0, X1, Y0, Y1, Z0, Z1 = x0, x1, -z1, -z0, y0, y1
        self.p.hexa([(X0, Y0, Z0), (X1, Y0, Z0), (X1, Y1, Z0), (X0, Y1, Z0),
                     (X0, Y0, Z1), (X1, Y0, Z1), (X1, Y1, Z1), (X0, Y1, Z1)], mi)

    def hexa(self, pts, k):
        """8 puntos (x, y, z) de Godot: 4 de una capa y 4 de la otra, en orden ciclico."""
        self.p.hexa([(x, -z, y) for (x, y, z) in pts], self.i(k))

    def cil(self, cx, y0, cz, r0, r1, h, k, lados=12):
        self.p.cil(cx, -cz, y0, r0, r1, h, self.i(k), lados=lados)

    def tubo(self, a, b, r0, r1, k, lados=8):
        self.p.tubo((a[0], -a[2], a[1]), (b[0], -b[2], b[1]), r0, r1, self.i(k), lados=lados)

    def esfera(self, cx, cy, cz, r, k, lados=10, anillos=6, achat=1.0):
        self.p.esfera(cx, -cz, cy, r, self.i(k), lados=lados, anillos=anillos, achat=achat)

    def objeto(self, nombre):
        return self.p.objeto(nombre)


def exporta_metro(ob, nombre):
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA_METRO, nombre + ".glb")
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True)
    return os.path.getsize(ruta) // 1024


# ------------------------------------------------------------ hoja de puerta
def hoja():
    g = G(["metal_cl", "metal", "cian", "amarillo", "cristal"])
    g.caja(-0.035, 0.035, 0.0, 2.3, -0.42, 0.42, "metal_cl")               # la hoja: ancho a lo largo de z
    g.caja(-0.045, 0.045, 0.0, 0.18, -0.42, 0.42, "amarillo")              # franja de peligro abajo
    g.caja(-0.04, 0.04, 1.15, 1.95, -0.30, 0.30, "cristal")                # ventanilla
    g.caja(-0.04, 0.04, 0.4, 2.2, 0.40, 0.44, "metal")                     # borde de cierre
    g.caja(-0.04, 0.04, 0.4, 2.2, -0.44, -0.40, "metal")
    g.caja(-0.05, 0.05, 2.05, 2.12, -0.38, 0.38, "cian")                   # tira de luz
    return g.objeto("metro_hoja")


# ------------------------------------------------------------ ascensor (alcoba)
def ascensor():
    """Alcoba de ascensor: la puerta mira a -x, la pared del fondo esta en x=0. 2,6 de fondo, 3,6 de
    ancho y 3,9 de alto: cabe bajo la mezzanina del hangar (3,1 sobre el suelo)."""
    g = G(["hormigon", "hormigon2", "metal", "metal_cl", "luz", "cian", "amarillo", "negro", "ambar", "rojo"])
    D, W, H = 2.6, 1.8, 3.0
    g.caja(-D, 0, 0.0, 0.06, -W, W, "hormigon2")                              # suelo
    g.caja(-D + 0.2, -0.3, 0.06, 0.08, -1.2, 1.2, "amarillo")                 # marca de suelo
    g.caja(-D, 0, H, H + 0.15, -W - 0.15, W + 0.15, "metal")                  # techo
    g.caja(-D + 0.5, -0.5, H - 0.03, H, -0.9, 0.9, "luz")                     # panel de luz
    for s in (-1, 1):                                                          # paredes laterales
        g.caja(-D, 0, 0.0, H, s * W, s * (W + 0.15), "hormigon")
        g.caja(-D - 0.1, -D + 0.05, 0.0, H, s * W, s * (W + 0.15), "metal")
    g.caja(-0.3, 0, 0.0, H, -W, W, "hormigon2")                                # pared del fondo
    g.caja(-0.34, -0.30, 1.1, 2.75, -1.1, 1.1, "metal")                         # panel del fondo
    g.caja(-0.36, -0.34, 2.0, 2.65, -0.9, 0.9, "cian")                          # pantalla del fondo (el texto va en el juego)
    # frente con hueco de puerta de 1,6 x 2,3
    xf = -D - 0.1
    g.caja(xf, xf + 0.1, 0.0, H, -W - 0.15, -0.8, "hormigon")
    g.caja(xf, xf + 0.1, 0.0, H, 0.8, W + 0.15, "hormigon")
    g.caja(xf, xf + 0.1, 2.3, H, -0.8, 0.8, "hormigon")
    # marco del portal, saliente, con tira de neon
    g.caja(xf - 0.12, xf, 0.0, 2.45, -0.95, -0.8, "metal_cl")
    g.caja(xf - 0.12, xf, 0.0, 2.45, 0.8, 0.95, "metal_cl")
    g.caja(xf - 0.12, xf, 2.3, 2.45, -0.95, 0.95, "metal_cl")
    g.caja(xf - 0.13, xf - 0.115, 0.1, 2.3, -0.84, -0.80, "cian")
    g.caja(xf - 0.13, xf - 0.115, 0.1, 2.3, 0.80, 0.84, "cian")
    g.caja(xf - 0.13, xf - 0.115, 2.30, 2.34, -0.84, 0.84, "cian")
    # rotulo encima de la puerta (fondo del cartel; el texto es del juego)
    g.caja(xf - 0.16, xf - 0.06, 2.5, 2.97, -1.5, 1.5, "negro")
    g.caja(xf - 0.17, xf - 0.16, 2.53, 2.94, -1.45, 1.45, "cian")
    # guias de la puerta: canal en el suelo y dintel
    g.caja(xf - 0.03, xf + 0.13, 0.0, 0.05, -1.0, 1.0, "metal")
    g.caja(xf - 0.03, xf + 0.13, 2.3, 2.42, -1.0, 1.0, "metal")
    # pasamanos y botonera
    for s in (-1, 1):
        g.tubo((-D + 0.4, 1.0, s * (W - 0.05)), (-0.35, 1.0, s * (W - 0.05)), 0.03, 0.03, "metal_cl", 6)
    g.tubo((-0.4, 1.0, -W + 0.05), (-0.4, 1.0, W - 0.05), 0.03, 0.03, "metal_cl", 6)
    g.caja(-1.5, -1.1, 1.0, 1.5, W - 0.10, W, "metal")                         # botonera
    for k in range(3):
        g.caja(-1.42 + k * 0.12, -1.34 + k * 0.12, 1.32 - k * 0.06, 1.38 - k * 0.06, W - 0.13, W - 0.10, "cian" if k != 1 else "ambar")
    return g.objeto("metro_ascensor")


# ------------------------------------------------------------ tunel
def seccion_tunel(g, x0, x1, ancho=4.5, alto=6.5, piso=-1.1):
    """Caja de hormigon con chaflanes arriba, aceras a los lados y vias en el centro."""
    e = 0.6
    g.caja(x0, x1, piso - e, piso, -ancho - e, ancho + e, "hormigon2")                     # solera
    for s in (-1, 1):
        g.caja(x0, x1, piso, alto, s * ancho, s * (ancho + e), "hormigon")                # muros
        g.caja(x0, x1, piso, piso + 1.0, s * 2.6, s * ancho, "hormigon2")                 # acera de servicio
        g.caja(x0, x1, piso + 1.0, piso + 1.06, s * 2.6, s * 2.85, "amarillo")            # borde amarillo
        g.tubo((x0, piso + 1.0 + 1.0, s * (ancho - 0.15)), (x1, piso + 1.0 + 1.0, s * (ancho - 0.15)), 0.035, 0.035, "metal_cl", 5)
        g.caja(x0, x1, alto - 0.9, alto, s * (ancho - 0.9), s * ancho, "hormigon")        # chaflan superior (escalonado)
    g.caja(x0, x1, alto, alto + e, -ancho - e, ancho + e, "hormigon")                     # techo


def vias(g, x0, x1, piso=-1.1):
    g.caja(x0, x1, piso, piso + 0.18, -1.5, 1.5, "roca")                                   # balasto
    for s in (-1, 1):
        g.caja(x0, x1, piso + 0.18, piso + 0.34, s * 0.72 - 0.05, s * 0.72 + 0.05, "metal_cl")   # carriles
    x = x0 + 0.4
    while x < x1:
        g.caja(x - 0.12, x + 0.12, piso + 0.18, piso + 0.24, -1.05, 1.05, "hormigon2")     # traviesas
        x += 0.8


def tunel():
    g = G(["hormigon", "hormigon2", "metal_cl", "amarillo", "roca", "luz", "ambar", "metal", "cian", "rojo"])
    seccion_tunel(g, -5.0, 5.0)
    vias(g, -5.0, 5.0)
    for s in (-1, 1):                                                                       # bandejas de cables
        g.caja(-5.0, 5.0, 3.3, 3.45, s * 4.3, s * 4.5, "metal")
        g.caja(-5.0, 5.0, 4.3, 4.45, s * 4.3, s * 4.5, "metal")
        g.caja(-5.0, 5.0, 5.6, 5.66, s * 2.2 - 0.12, s * 2.2 + 0.12, "luz")               # tiras de luz del techo
    for x in (-5.0, 0.0):                                                                   # cuadernas
        for s in (-1, 1):
            g.caja(x, x + 0.35, -1.1, 6.5, s * 4.35, s * 4.5, "hormigon2")
        g.caja(x, x + 0.35, 6.3, 6.5, -4.5, 4.5, "hormigon2")
    g.caja(-1.0, 1.0, 6.2, 6.3, -0.2, 0.2, "ambar")                                        # senal
    g.caja(2.5, 2.9, 2.4, 3.0, 4.36, 4.42, "rojo")
    return g.objeto("metro_tunel")


# ------------------------------------------------------------ estacion
def estacion(abierta_z=False):
    """Sala de andenes: 26 de largo, 18 de ancho, 9 de alto. Las vias van por un foso central. Si
    `abierta_z`, la pared de +z se abre 20 de ancho hacia la galeria comercial."""
    g = G(["hormigon", "hormigon2", "metal", "metal_cl", "luz", "cian", "amarillo", "roca", "negro", "madera",
           "ambar", "teal", "planta"])
    L, A, H = 13.0, 9.0, 9.0
    e = 0.6
    # andenes (a y=0) y foso de vias (a y=-1,1)
    for s in (-1, 1):
        g.caja(-L, L, -e, 0.0, s * 2.6, s * A, "hormigon2")                                 # losa del anden
        g.caja(-L, L, -1.1, 0.0, s * 2.45, s * 2.6, "hormigon")                             # pared del foso
        g.caja(-L, L, 0.0, 0.06, s * 2.6, s * 2.95, "amarillo")                             # borde de seguridad
        g.caja(-L, L, 0.06, 0.09, s * 2.95, s * 3.3, "metal")                               # banda tactil
    g.caja(-L, L, -1.1 - e, -1.1, -2.6, 2.6, "hormigon2")
    vias(g, -L, L)
    # techo con paneles de luz
    g.caja(-L, L, H, H + e, -A - e, A + e, "hormigon2")
    for z in (-4.5, 4.5):
        for x in (-9.0, -3.0, 3.0, 9.0):
            g.caja(x - 1.6, x + 1.6, H - 0.06, H, z - 0.5, z + 0.5, "luz")
    # paredes laterales; la de +z puede abrirse a la galeria
    g.caja(-L, L, -1.1, H, -A - e, -A, "hormigon")
    if abierta_z:
        g.caja(10.0, L, -1.1, H, A, A + e, "hormigon")
        g.caja(-L, -10.0, -1.1, H, A, A + e, "hormigon")
        g.caja(-10.0, 10.0, 6.5, H, A, A + e, "hormigon")                                   # dintel de la abertura
    else:
        g.caja(-L, L, -1.1, H, A, A + e, "hormigon")
    # testeros con la boca del tunel (9 de ancho x 7,6 de alto)
    for s in (-1, 1):
        xa, xb = (L, L + e) if s > 0 else (-L - e, -L)
        g.caja(xa, xb, -1.1, H, -A - e, -4.5, "hormigon")
        g.caja(xa, xb, -1.1, H, 4.5, A + e, "hormigon")
        g.caja(xa, xb, 6.5, H, -4.5, 4.5, "hormigon")
    # columnas
    for x in (-9.0, -3.0, 3.0, 9.0):
        for z in (-5.4, 5.4):
            g.cil(x, 0.0, z, 0.36, 0.36, H, "hormigon", 10)
            g.cil(x, 0.0, z, 0.42, 0.42, 0.25, "metal", 10)
            g.cil(x, 2.0, z, 0.38, 0.38, 0.08, "cian", 10)
    # bancos, pantallas y carteles
    for x in (-8.0, -1.5, 5.0):
        for z, sg in ((-8.4, 1), (8.4, -1)):
            if abierta_z and z > 0:
                continue
            g.caja(x, x + 2.2, 0.45, 0.55, z - 0.3, z + 0.3, "madera")
            g.caja(x, x + 2.2, 0.0, 0.45, z - 0.25, z + 0.25, "metal")
    for x in (-6.0, 6.0):
        for s in (-1, 1):
            if abierta_z and s > 0:
                continue
            g.caja(x - 1.2, x + 1.2, 2.6, 3.6, s * (A - 0.12), s * (A - 0.03), "negro")
            g.caja(x - 1.1, x + 1.1, 2.7, 3.5, s * (A - 0.14), s * (A - 0.12), "cian")
    # rotulos colgantes sobre el andén (el nombre lo pone el juego)
    for s in (-1, 1):
        g.caja(-3.0, 3.0, 5.6, 6.5, s * 4.0 - 0.06, s * 4.0 + 0.06, "negro")
        g.caja(-2.9, 2.9, 5.7, 6.4, s * 4.0 - 0.07, s * 4.0 + 0.07, "teal")
        g.tubo((-2.5, H, s * 4.0), (-2.5, 6.5, s * 4.0), 0.03, 0.03, "metal", 5)
        g.tubo((2.5, H, s * 4.0), (2.5, 6.5, s * 4.0), 0.03, 0.03, "metal", 5)
    # tuneles: acera y muros dentro de la sala para que la boca no quede pelada
    return g.objeto("metro_estacion_b" if abierta_z else "metro_estacion")


# ------------------------------------------------------------ tren
def tren():
    """Un coche de 20 de largo por 3,4 de ancho. Suelo a y=0 (enrasado con el anden). Puertas de 1,6 en
    x=-5,5 y x=+5,5 por AMBOS lados."""
    g = G(["metal", "metal_cl", "teal", "cristal", "luz", "negro", "asiento", "amarillo", "hormigon2", "rojo",
           "cian", "naranja", "blanco"])
    L, A, H = 10.0, 1.7, 3.5
    g.caja(-L, L, -0.5, 0.0, -A, A, "metal")                                               # bastidor
    g.caja(-L + 0.3, L - 0.3, 0.0, 0.05, -A + 0.15, A - 0.15, "hormigon2")                # suelo interior
    g.caja(-L + 0.3, L - 0.3, 0.05, 0.07, -0.25, 0.25, "amarillo")                        # franja central
    puertas = (-5.5, 5.5)
    for s in (-1, 1):
        zi, zo = s * (A - 0.16), s * A
        za, zb = (zi, zo) if s > 0 else (zo, zi)
        # tramos de pared entre puertas, con hueco de ventana
        tramos = [(-L, puertas[0] - 0.8), (puertas[0] + 0.8, puertas[1] - 0.8), (puertas[1] + 0.8, L)]
        for (a, b) in tramos:
            g.caja(a, b, 0.0, 0.9, za, zb, "metal")
            g.caja(a, b, 2.5, H - 0.25, za, zb, "metal")
            g.caja(a + 0.3, b - 0.3, 0.9, 2.5, (za + zb) / 2 - 0.02, (za + zb) / 2 + 0.02, "cristal")
            g.caja(a, b, 1.1, 1.2, za - (0.01 if s > 0 else 0), zb + (0.01 if s < 0 else 0), "teal")   # franja de color
        for p in puertas:                                                                   # sobre la puerta y jambas
            g.caja(p - 0.8, p + 0.8, 2.3, 2.5, za, zb, "metal")
            g.caja(p - 0.9, p - 0.8, 0.0, 2.5, za, zb, "metal_cl")
            g.caja(p + 0.8, p + 0.9, 0.0, 2.5, za, zb, "metal_cl")
            g.caja(p - 0.5, p + 0.5, 2.36, 2.44, s * (A + 0.005), s * (A + 0.02), "cian")
    # techo redondeado (chaflanes) y equipo
    g.caja(-L, L, H - 0.25, H, -A + 0.3, A - 0.3, "metal")
    g.caja(-3.0, 3.0, H, H + 0.35, -0.6, 0.6, "metal_cl")                                   # aire acondicionado
    g.caja(-8.0, -6.0, H, H + 0.25, -0.5, 0.5, "metal_cl")
    # testeros: cabina de conduccion con parabrisas
    for s in (-1, 1):
        x = s * L
        g.caja(x if s > 0 else x - 0.2, x + 0.2 if s > 0 else x, 0.0, H, -A, A, "metal")
        # morro inclinado
        g.hexa([(s * L, 0.0, -A), (s * (L + 1.6), 0.0, -A + 0.6), (s * (L + 1.6), 0.0, A - 0.6), (s * L, 0.0, A),
                (s * L, H - 0.25, -A), (s * (L + 0.9), H - 0.9, -A + 0.7), (s * (L + 0.9), H - 0.9, A - 0.7), (s * L, H - 0.25, A)], "teal")
        g.hexa([(s * (L + 0.905), 1.1, -A + 0.9), (s * (L + 0.92), 1.1, A - 0.9), (s * (L + 0.92), 1.1, A - 0.9), (s * (L + 0.905), 1.1, -A + 0.9),
                (s * (L + 0.905), H - 1.0, -A + 0.9), (s * (L + 0.92), H - 1.0, A - 0.9), (s * (L + 0.92), H - 1.0, A - 0.9), (s * (L + 0.905), H - 1.0, -A + 0.9)], "cristal")
        g.caja(s * (L + 1.5), s * (L + 1.62), 0.5, 0.7, -A + 0.7, -A + 1.1, "luz")            # faros
        g.caja(s * (L + 1.5), s * (L + 1.62), 0.5, 0.7, A - 1.1, A - 0.7, "luz")
        g.caja(s * (L + 1.5), s * (L + 1.62), 0.9, 1.0, -0.5, 0.5, "rojo")
    # interior: asientos, barras, luces, mapa
    for s in (-1, 1):
        for (a, b) in ((-L + 0.6, -6.5), (-4.5, 4.5), (6.5, L - 0.6)):
            g.caja(a, b, 0.0, 0.45, s * (A - 0.7), s * (A - 0.2), "metal")
            g.caja(a, b, 0.45, 0.55, s * (A - 0.7), s * (A - 0.2), "asiento")
            g.caja(a, b, 0.55, 1.15, s * (A - 0.28), s * (A - 0.2), "asiento")
    for x in (-8.0, -2.5, 2.5, 8.0):
        g.tubo((x, 0.0, 0.0), (x, H - 0.35, 0.0), 0.03, 0.03, "metal_cl", 6)
    g.tubo((-L + 0.4, H - 0.6, 0.0), (L - 0.4, H - 0.6, 0.0), 0.03, 0.03, "metal_cl", 6)
    g.caja(-L + 0.4, L - 0.4, H - 0.3, H - 0.25, -0.35, 0.35, "luz")                       # luz corrida
    for s in (-1, 1):
        g.caja(s * (L - 0.25) - 0.02, s * (L - 0.25) + 0.02, 2.2, 2.9, -0.9, 0.9, "cian")  # pantalla de destino
    # bogies
    for x in (-6.5, 6.5):
        g.caja(x - 1.6, x + 1.6, -1.0, -0.5, -1.4, 1.4, "negro")
        for s in (-1, 1):
            for dx in (-1.0, 1.0):
                g.cil(x + dx, -1.05, s * 0.72 - 0.2, 0.32, 0.32, 0.4, "metal", 10)
    return g.objeto("metro_tren")


# ------------------------------------------------------------ montaje
def genera_base():
    resultado = {}
    for k in [o for o in bpy.data.objects if o.name.startswith("metro_")]:
        bpy.data.objects.remove(k, do_unlink=True)
    piezas = [("metro_hoja", hoja), ("metro_ascensor", ascensor), ("metro_tunel", tunel),
              ("metro_estacion", lambda: estacion(False)), ("metro_estacion_b", lambda: estacion(True)),
              ("metro_tren", tren)]
    objs = []
    for nombre, fn in piezas:
        ob = fn()
        ob.name = nombre
        objs.append((nombre, ob))
    return objs
