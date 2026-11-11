# KIT DE LOS PUEBLOS DEL DESIERTO: las piezas con que server/pueblos.js monta, de una semilla, cada
# pueblo de carga de los planetas aridos y de cañones (los puestos donde se toman los contratos de
# envio). Se exportan a client/assets/pueblo/pb_<pieza>.glb, mas client/assets/pueblo/kit.json (copia
# en server/pueblo_kit.json) con las cajas solidas, la huella, la altura y las anclas de cada pieza.
#
#     E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_pueblo_kit.py"
#   o, con Blender abierto y el MCP:  exec(open(r"E:\naves mmo\tools\blender_pueblo_kit.py", encoding="utf-8").read())
#   (con SOLO=["pb_casa_c_b", ...] definido antes solo construye esas; con SOLO_CONSTRUIR no exporta).
#
# COORDENADAS: como blender_base_kit.py, todo se escribe en ejes de GODOT (x, y arriba, z) y en
# metros. El origen de cada pieza es el CENTRO DE SU HUELLA a ras de suelo y su FRENTE mira a -Z
# (ahi van la puerta, el mostrador o la cara buena). El generador solo gira en cuartos de vuelta.
#
# EL ESTILO (las once laminas de referencia del usuario): pueblo de adobe estilizado, low-poly con
# aristas blandas. Cubos de barro encalado (blanco crema) y de barro rojo (terracota) apilados en
# escalones, con pretil en las azoteas, VIGAS de madera que asoman bajo el pretil, puertas y
# ventanas hundidas con dintel de madera, DESCONCHONES (placas irregulares de otro tono), escaleras
# de mano, toldos de lona de colores, tuberias grises bajando por las fachadas, trastos en las
# azoteas (parabolicas, antenas de television, paneles solares, molinillos, barriles, cajas). Entre
# medias, puestos de mercado, cajas, barriles, trineos de carga flotantes, palmeras y depositos de
# agua. La pista de aterrizaje es una losa de hormigon achaflanada con marcas amarillas.
#
# ANCLAS (en kit.json, por pieza): puntos donde el generador o el cliente ponen cosas.
#   techo      hueco plano de azotea: [x, y, z, ancho, fondo]   (trastos de azotea)
#   cable      punto alto de fachada para colgar cables y guirnaldas: [x, y, z]
#   luz        OmniLight que pone el cliente: [x, y, z, r, g, b, alcance]
#   baliza     luz de la pista que parpadea en corro: [x, y, z]
#   luzbahia   la luz de estado de una bahia de entrega: [x, y, z]
#   terminal   donde se planta el piloto para usar la terminal: [x, y, z] y hacia donde mira: mira
#   puestero   donde se pone de pie un vendedor (mirando a -Z de la pieza): [x, y, z]
#   puerta     puerta de entrada (a un interior, en una fase posterior): [x, y, z, lado]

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
_material_lineal = _espacio["material"]
Pieza = _espacio["Pieza"]


# COLOR (04/11/2026): todos los colores de estos kits (y de los que heredan de aqui: nieve,
# templado, exotico, mar, terminal, ruinas, hitos, caminos y sus interiores) se escriben en sRGB,
# el numero que se ve en pantalla. El Base Color de Blender es LINEAL: antes se guardaba tal cual
# y los pueblos salian blanquecinos (el cliente lo parcheaba al cargar, PuebloDesierto.COLOR_SRGB).
# Ahora se pasa a lineal aqui. La emision se deja como estaba (el parche tampoco la tocaba).
def srgb_a_lineal(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lineal_a_srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1.0 / 2.4) - 0.055


def material(nombre, color, *args, **kw):
    return _material_lineal(nombre, tuple(srgb_a_lineal(x) for x in color[:3]), *args, **kw)

SALIDA = r"E:\naves mmo\client\assets\pueblo"
SERVIDOR = r"E:\naves mmo\server\pueblo_kit.json"
os.makedirs(SALIDA, exist_ok=True)

# Los colores van algo por debajo de lo que se ve en las laminas: con el sol del juego un albedo de
# 0,5 ya sale blanco, y el cliente aun los pasa por el shader de polvo (PuebloDesierto.gd).
MT = {
    # --- barro
    "adobe_blanco": material("pb_adobe_blanco", (0.74, 0.68, 0.57), 0.95),
    "adobe_terracota": material("pb_adobe_terracota", (0.60, 0.26, 0.13), 0.95),
    "adobe_ocre": material("pb_adobe_ocre", (0.66, 0.44, 0.24), 0.95),
    "desconchon_b": material("pb_desconchon_b", (0.50, 0.38, 0.26), 1.0),
    "desconchon_t": material("pb_desconchon_t", (0.40, 0.17, 0.09), 1.0),
    "revoque_t": material("pb_revoque_t", (0.72, 0.47, 0.31), 1.0),
    "hueco": material("pb_hueco", (0.06, 0.045, 0.035), 1.0),
    "piedra": material("pb_piedra", (0.62, 0.56, 0.47), 0.95),
    "piedra_osc": material("pb_piedra_osc", (0.45, 0.40, 0.33), 0.95),
    # --- madera, lona, cuerda
    "madera": material("pb_madera", (0.40, 0.26, 0.15), 0.9),
    "madera_osc": material("pb_madera_osc", (0.25, 0.16, 0.09), 0.9),
    "madera_clara": material("pb_madera_clara", (0.58, 0.44, 0.27), 0.9),
    "cuerda": material("pb_cuerda", (0.50, 0.40, 0.27), 1.0),
    "lona_crema": material("pb_lona_crema", (0.70, 0.60, 0.42), 0.95),
    "lona_roja": material("pb_lona_roja", (0.66, 0.22, 0.15), 0.95),
    "lona_azul": material("pb_lona_azul", (0.17, 0.42, 0.56), 0.95),
    "lona_amarilla": material("pb_lona_amarilla", (0.82, 0.62, 0.14), 0.95),
    "lona_naranja": material("pb_lona_naranja", (0.80, 0.40, 0.14), 0.95),
    "lona_verde": material("pb_lona_verde", (0.30, 0.48, 0.38), 0.95),
    "lona_rosa": material("pb_lona_rosa", (0.72, 0.30, 0.45), 0.95),
    "lona_parda": material("pb_lona_parda", (0.52, 0.38, 0.28), 0.95),
    # --- metal y tecnica
    "metal": material("pb_metal", (0.48, 0.49, 0.50), 0.45, 0.8),
    "metal_osc": material("pb_metal_osc", (0.16, 0.17, 0.18), 0.5, 0.7),
    "tubo": material("pb_tubo", (0.24, 0.25, 0.27), 0.55, 0.5),
    "oxido": material("pb_oxido", (0.40, 0.22, 0.12), 0.95, 0.2),
    "panel_solar": material("pb_panel_solar", (0.07, 0.09, 0.24), 0.25, 0.6),
    "blanco_tec": material("pb_blanco_tec", (0.78, 0.78, 0.75), 0.5, 0.1),
    "gris_tec": material("pb_gris_tec", (0.50, 0.51, 0.52), 0.55, 0.2),
    "naranja_tec": material("pb_naranja_tec", (0.85, 0.42, 0.10), 0.55, 0.1),
    "verde_mil": material("pb_verde_mil", (0.30, 0.34, 0.24), 0.8),
    "goma": material("pb_goma", (0.05, 0.05, 0.05), 0.9),
    "cristal": material("pb_cristal", (0.10, 0.16, 0.18), 0.1, 0.5),
    # --- pista y suelo pintado
    "hormigon": material("pb_hormigon", (0.46, 0.42, 0.37), 0.95),
    "hormigon_osc": material("pb_hormigon_osc", (0.33, 0.30, 0.27), 0.95),
    "pintura": material("pb_pintura", (0.86, 0.62, 0.10), 0.7),
    "pintura_blanca": material("pb_pintura_blanca", (0.80, 0.78, 0.72), 0.7),
    # --- luces
    "luz_calida": material("pb_luz_calida", (1.0, 0.80, 0.50), 0.4, 0.0, (1.0, 0.70, 0.35), 3.0),
    "luz_naranja": material("pb_luz_naranja", (1.0, 0.50, 0.15), 0.4, 0.0, (1.0, 0.42, 0.08), 6.0),
    "holo_verde": material("pb_holo_verde", (0.30, 1.0, 0.65), 0.3, 0.0, (0.25, 1.0, 0.6), 4.0),
    "holo_azul": material("pb_holo_azul", (0.35, 0.80, 1.0), 0.3, 0.0, (0.3, 0.75, 1.0), 4.0),
    "neon_naranja": material("pb_neon_naranja", (1.0, 0.62, 0.20), 0.3, 0.0, (1.0, 0.55, 0.12), 5.0),
    "pantalla": material("pb_pantalla", (0.2, 0.75, 0.9), 0.3, 0.0, (0.15, 0.65, 0.85), 2.5),
    # --- vida y mercancia
    "hoja": material("pb_hoja", (0.22, 0.45, 0.16), 0.85),
    "hoja_clara": material("pb_hoja_clara", (0.40, 0.58, 0.20), 0.85),
    "tronco": material("pb_tronco", (0.42, 0.32, 0.20), 0.95),
    "agua": material("pb_agua", (0.18, 0.40, 0.42), 0.08, 0.0, None, 0.0),
    "barro_cocido": material("pb_barro_cocido", (0.60, 0.32, 0.18), 0.9),
    "fruta_r": material("pb_fruta_r", (0.70, 0.18, 0.12), 0.7),
    "fruta_a": material("pb_fruta_a", (0.85, 0.62, 0.15), 0.7),
    "fruta_v": material("pb_fruta_v", (0.35, 0.55, 0.18), 0.7),
    "piel": material("pb_piel", (0.42, 0.30, 0.22), 0.95),
    "piel_osc": material("pb_piel_osc", (0.26, 0.19, 0.14), 0.95),
    "arena": material("pb_arena", (0.70, 0.52, 0.30), 1.0),
}
ADOBE = {"adobe_blanco", "adobe_terracota", "adobe_ocre", "piedra", "piedra_osc", "revoque_t"}

# UN SOLO MATERIAL. Cada material de color liso pasa al color de vertice (lineal, ya
# multiplicado por su factor) y todos comparten "pb_barro": el cliente le pone el
# shader de polvo (base_desierto.gdshader con color_vertice) y la suciedad va en el
# alfa. Asi una casa son 2-3 superficies y no 20 (las llamadas de dibujo eran lo que
# costaba). Se quedan aparte los que brillan y los transparentes.
#   material -> (factor de albedo, suciedad)
UNIDOS = {
    "adobe_blanco": (0.72, 0.5), "adobe_terracota": (0.74, 0.45), "adobe_ocre": (0.74, 0.45),
    "desconchon_b": (0.9, 0.25), "desconchon_t": (0.9, 0.25), "revoque_t": (0.85, 0.3), "hueco": (1.0, 0.0),
    "piedra": (0.8, 0.55), "piedra_osc": (0.85, 0.5),
    "madera": (0.9, 0.3), "madera_osc": (0.95, 0.25), "madera_clara": (0.85, 0.35), "cuerda": (0.9, 0.2),
    "lona_crema": (0.72, 0.3), "lona_roja": (0.72, 0.3), "lona_azul": (0.72, 0.3), "lona_amarilla": (0.72, 0.3),
    "lona_naranja": (0.72, 0.3), "lona_verde": (0.72, 0.3), "lona_rosa": (0.72, 0.3), "lona_parda": (0.72, 0.3),
    "metal": (0.75, 0.35), "metal_osc": (1.0, 0.25), "tubo": (0.9, 0.3), "oxido": (0.9, 0.3),
    "panel_solar": (1.0, 0.15), "blanco_tec": (0.68, 0.35), "gris_tec": (0.75, 0.35), "naranja_tec": (0.8, 0.35),
    "verde_mil": (0.85, 0.35), "goma": (1.0, 0.2),
    "hormigon": (0.78, 0.45), "hormigon_osc": (0.85, 0.4), "pintura": (0.8, 0.45), "pintura_blanca": (0.75, 0.45),
    "hoja": (0.9, 0.1), "hoja_clara": (0.9, 0.1), "tronco": (0.9, 0.3), "barro_cocido": (0.85, 0.3),
    "fruta_r": (0.9, 0.05), "fruta_a": (0.9, 0.05), "fruta_v": (0.9, 0.05), "piel": (0.9, 0.2), "piel_osc": (0.9, 0.2),
    "arena": (0.9, 0.3),
}
MAT_UNIDO = material("pb_barro", (1.0, 1.0, 1.0), 0.9)

COLISIONES = {}
ANCLAS = {}
HUELLAS = {}
ALTURAS = {}


def rq(x, z, lado):
    """(x, z) girado `lado` cuartos de vuelta N->E (como bases.js)."""
    for _ in range(lado % 4):
        x, z = -z, x
    return x, z


class G:
    """Se escribe en ejes de Godot; se dibuja en los de Blender ((x, y, z) -> (x, -z, y)).
    Pila de marcos (desplazamiento + cuartos de vuelta) para escribir un detalle una vez y ponerlo
    en cualquier cara."""

    def __init__(self, semilla=1):
        self.n = list(MT.keys())
        self.p = Pieza([MT[k] for k in self.n])
        self.cajas = []
        self.anclas = {}
        self.pila = [(0.0, 0.0, 0.0, 0)]
        self.azar = random.Random(semilla)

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

    def _v(self, x, y, z):
        a = self.t(x, y, z)
        return (a[0], -a[2], a[1])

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
        a = self.t(x0, y0, z0)
        b = self.t(x1, y1, z1)
        self.solido_abs(min(a[0], b[0]), max(a[0], b[0]), min(a[1], b[1]), max(a[1], b[1]),
                        min(a[2], b[2]), max(a[2], b[2]))

    def solido_abs(self, x0, x1, y0, y1, z0, z1):
        self.cajas.append([round((x0 + x1) / 2, 3), round((y0 + y1) / 2, 3), round((z0 + z1) / 2, 3),
                           round(x1 - x0, 3), round(y1 - y0, 3), round(z1 - z0, 3)])

    def hexa(self, pts, k):
        self.p.hexa([self._v(*q) for q in pts], self.i(k))

    def prisma(self, x0, x1, z0, z1, y0, y1, k, dentro=0.0, d4=None):
        """Bloque cuya cara de arriba entra `dentro` por cada lado (o lo que diga d4 =
        (-x, +x, -z, +z)): muros de barro que se estrechan, cada uno a su aire, al subir."""
        a, b, c, d = d4 if d4 else (dentro, dentro, dentro, dentro)
        self.hexa([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1),
                   (x0 + a, y1, z0 + c), (x1 - b, y1, z0 + c), (x1 - b, y1, z1 - d), (x0 + a, y1, z1 - d)], k)

    def cil(self, cx, y0, cz, r0, r1, h, k, lados=12, solido=False):
        a = self.t(cx, y0, cz)
        self.p.cil(a[0], -a[2], a[1], r0, r1, h, self.i(k), lados=lados)
        if solido:
            r = max(r0, r1) * 0.85
            self.solido_abs(a[0] - r, a[0] + r, a[1], a[1] + h, a[2] - r, a[2] + r)

    def tubo(self, p0, p1, r, k, lados=6, r1=None):
        a = self._v(*p0)
        b = self._v(*p1)
        self.p.tubo(a, b, r, r if r1 is None else r1, self.i(k), lados=lados)

    def esfera(self, cx, cy, cz, r, k, lados=10, anillos=6, achat=1.0):
        a = self.t(cx, cy, cz)
        self.p.esfera(a[0], -a[2], a[1], r, self.i(k), lados=lados, anillos=anillos, achat=achat)

    def poligono(self, pts, y0, y1, k):
        """Prisma vertical de planta poligonal (x, z) entre y0 e y1: losas achaflanadas, manchas
        de pintura en el suelo."""
        p = self.p
        b = len(p.v)
        n = len(pts)
        for (x, z) in pts:
            p.v.append(self._v(x, y0, z))
        for (x, z) in pts:
            p.v.append(self._v(x, y1, z))
        p.f.append((list(range(b + n - 1, b - 1, -1)), self.i(k)))
        p.f.append((list(range(b + n, b + 2 * n)), self.i(k)))
        for j in range(n):
            j2 = (j + 1) % n
            p.f.append(([b + j, b + j2, b + n + j2, b + n + j], self.i(k)))

    def placa(self, pts, z0, z1, k):
        """Placa de contorno (x, y) entre z0 y z1 (en el marco actual): desconchones y carteles
        pegados a una fachada que mira a -Z."""
        p = self.p
        b = len(p.v)
        n = len(pts)
        for (x, y) in pts:
            p.v.append(self._v(x, y, z0))
        for (x, y) in pts:
            p.v.append(self._v(x, y, z1))
        p.f.append(([b + j for j in range(n)], self.i(k)))
        p.f.append(([b + n + j for j in range(n - 1, -1, -1)], self.i(k)))
        for j in range(n):
            j2 = (j + 1) % n
            p.f.append(([b + j, b + n + j, b + n + j2, b + j2], self.i(k)))

    def ancla(self, tipo, *vals):
        x, y, z = vals[0], vals[1], vals[2]
        a = self.t(x, y, z)
        resto = list(vals[3:])
        if tipo == "puerta":
            resto = [(int(resto[0]) + self.pila[-1][3]) % 4]
        if tipo == "techo" and self.pila[-1][3] % 2 == 1:
            resto = [resto[1], resto[0]]
        self.anclas.setdefault(tipo, []).append([round(a[0], 3), round(a[1], 3), round(a[2], 3)] + resto)

    def objeto(self, nombre, huella, alto, bisel=0.2):
        ob = objeto_blando(self.p, nombre, bisel)
        COLISIONES[nombre] = self.cajas
        ANCLAS[nombre] = self.anclas
        HUELLAS[nombre] = [round(huella[0], 2), round(huella[1], 2)]
        ALTURAS[nombre] = round(alto, 2)
        return ob


def objeto_blando(pz, nombre, bisel):
    """Como Pieza.objeto, pero las aristas del BARRO se biselan gordas (las esquinas blandas de las
    laminas) y las demas, un pelo."""
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(pz.v, [], [f[0] for f in pz.f])
    for m in pz.mats:
        me.materials.append(m)
    for p, (_, mi) in zip(me.polygons, pz.f):
        p.material_index = mi
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    nombres = [m.name for m in pz.mats]
    adobe = {i for i, nm in enumerate(nombres) if nm[3:] in ADOBE}
    bm.edges.ensure_lookup_table()
    blandas = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.87
               and all(f.material_index in adobe for f in e.link_faces)]
    if blandas and bisel > 0:
        try:
            bmesh.ops.bevel(bm, geom=blandas, offset=bisel, offset_type='OFFSET', segments=3,
                            affect='EDGES', clamp_overlap=True, profile=0.6)
        except Exception:
            pass
    bm.edges.ensure_lookup_table()
    vivas = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.87
             and not all(f.material_index in adobe for f in e.link_faces)]
    if vivas:
        try:
            bmesh.ops.bevel(bm, geom=vivas, offset=0.008, offset_type='OFFSET', segments=1,
                            affect='EDGES', clamp_overlap=True)
        except Exception:
            pass
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = False
    _une_materiales(me, pz.mats)
    ob = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _une_materiales(me, mats):
    """Los materiales de UNIDOS pasan a color de vertice y a "pb_barro"; el resto se queda."""
    claves = [m.name[3:] for m in mats]
    col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    quedan = [MAT_UNIDO]
    nuevo_idx = {}
    indices = []
    for i, m in enumerate(mats):
        if claves[i] not in UNIDOS:
            nuevo_idx[i] = len(quedan)
            quedan.append(m)
    for p in me.polygons:
        k = claves[p.material_index]
        if k in UNIDOS:
            fac, suc = UNIDOS[k]
            b = mats[p.material_index].node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value
            # el factor se aplica al numero sRGB y el resultado pasa a lineal (asi se veia con el
            # parche del cliente, que leia el color de vertice como sRGB)
            c = tuple(srgb_a_lineal(lineal_a_srgb(b[j]) * fac) for j in range(3)) + (suc,)
            ni = 0
        else:
            c = (1.0, 1.0, 1.0, 0.0)
            ni = nuevo_idx[p.material_index]
        for li in p.loop_indices:
            col.data[li].color = c
        indices.append(ni)
    # (materials.clear() deja todas las caras en el 0: los indices se ponen despues)
    me.materials.clear()
    for m in quedan:
        me.materials.append(m)
    me.polygons.foreach_set("material_index", indices)
    me.update()
    me.color_attributes.active_color = col


def exporta(ob, nombre):
    for o in bpy.context.view_layer.objects:
        if o is not None:
            o.select_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA, nombre + ".glb")
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_vertex_color='ACTIVE',
                              export_active_vertex_color_when_no_material=True)
    return os.path.getsize(ruta) // 1024


# ============================================================ detalles de fachada
# Todos se escriben en un marco donde la fachada es el plano z = zw y mira a -Z (afuera), x a lo
# largo de la fachada.

def desconchon(g, cx, cy, r, zw, k, alargado=1.0):
    """Mancha irregular de revoque caido (o de barro de otro tono) pegada a la fachada."""
    a = g.azar
    n = a.randint(11, 14)
    # contorno blando: radio con dos armonicos (sin picos de estrella)
    f1, f2 = a.uniform(0, 6.28), a.uniform(0, 6.28)
    k1, k2 = a.uniform(0.1, 0.25), a.uniform(0.05, 0.15)
    pts = []
    for j in range(n):
        th = 2 * math.pi * j / n
        rr = r * (1.0 + k1 * math.sin(2 * th + f1) + k2 * math.sin(3 * th + f2))
        pts.append((cx + math.cos(th) * rr * alargado, cy + math.sin(th) * rr * 0.75))
    g.placa(pts, zw + 0.06, zw - 0.007, k)


def viguetas(g, x0, x1, y, zw, sale=0.5, paso=1.15, r=0.13):
    """Las vigas del forjado que asoman de la fachada (rollizos con la punta mas clara)."""
    n = max(1, int((x1 - x0) / paso))
    for j in range(n):
        x = x0 + (j + 0.5) * (x1 - x0) / n + g.azar.uniform(-0.08, 0.08)
        s = sale * g.azar.uniform(0.8, 1.15)
        g.tubo((x, y, zw + 0.05), (x, y + g.azar.uniform(-0.04, 0.03), zw - s), r, "madera", lados=6)


def ventana(g, x, y, zw, w=0.75, h=0.85, postigo=False):
    g.caja(x - w / 2, x + w / 2, y, y + h, zw - 0.002, zw + 0.25, "hueco")
    # dintel de madera que sobresale a los lados
    g.caja(x - w / 2 - 0.22, x + w / 2 + 0.22, y + h, y + h + 0.16, zw - 0.09, zw + 0.05, "madera")
    # alfeizar
    g.caja(x - w / 2 - 0.05, x + w / 2 + 0.05, y - 0.07, y, zw - 0.08, zw + 0.03, "madera_osc")
    if postigo:
        g.caja(x - w / 2 - 0.02, x + w / 2 + 0.02, y + 0.03, y + h - 0.03, zw + 0.08, zw + 0.12, "madera_osc")
        for k in range(3):
            yy = y + 0.12 + k * (h - 0.24) / 2
            g.caja(x - w / 2 + 0.04, x + w / 2 - 0.04, yy, yy + 0.05, zw + 0.06, zw + 0.08, "madera")


def puerta(g, x, zw, w=1.15, h=2.15, abierta=False, k_puerta="madera_osc"):
    g.caja(x - w / 2, x + w / 2, 0.0, h, zw - 0.002, zw + 0.35, "hueco")
    if not abierta:
        g.caja(x - w / 2 + 0.04, x + w / 2 - 0.04, 0.02, h - 0.04, zw + 0.18, zw + 0.24, k_puerta)
        for k in range(4):
            xx = x - w / 2 + 0.12 + k * (w - 0.24) / 3
            g.caja(xx - 0.025, xx + 0.025, 0.05, h - 0.08, zw + 0.15, zw + 0.18, "madera")
        g.caja(x + w / 2 - 0.22, x + w / 2 - 0.16, 1.0, 1.08, zw + 0.12, zw + 0.18, "metal")
    # dintel grueso
    g.caja(x - w / 2 - 0.3, x + w / 2 + 0.3, h, h + 0.22, zw - 0.12, zw + 0.06, "madera")
    # escalon de piedra
    g.caja(x - w / 2 - 0.1, x + w / 2 + 0.1, 0.0, 0.14, zw - 0.45, zw + 0.02, "piedra_osc")


def tuberia_fachada(g, x, y0, y1, zw, r=0.11):
    """Bajante gris pegada a la fachada con su codo arriba (las laminas tienen muchas)."""
    z = zw - r - 0.06
    g.tubo((x, y0, z), (x, y1, z), r, "tubo", lados=8)
    g.tubo((x, y1, z), (x, y1 + 0.25, zw + 0.05), r, "tubo", lados=8)
    for yy in (y0 + 0.4, (y0 + y1) / 2, y1 - 0.3):
        g.caja(x - r - 0.04, x + r + 0.04, yy - 0.04, yy + 0.04, z - r - 0.03, zw, "metal_osc")
    g.cil(x, y0, z, r * 1.3, r * 1.1, 0.12, "tubo", lados=8)


def caja_electrica(g, x, y, zw):
    g.caja(x - 0.28, x + 0.28, y, y + 0.42, zw - 0.18, zw, "gris_tec")
    g.caja(x - 0.22, x + 0.22, y + 0.06, y + 0.36, zw - 0.19, zw - 0.18, "metal_osc")


def canalon(g, x, y, zw):
    """Gargola de madera que saca el agua de la azotea."""
    g.caja(x - 0.09, x + 0.09, y - 0.07, y + 0.07, zw - 0.55, zw + 0.1, "madera_clara")


def escalera_mano(g, x, z, y0, y1, ancho=0.55, inclina=0.35):
    """Escalera de mano de madera apoyada (de y0 a y1), separandose `inclina` del muro abajo."""
    for s in (-1, 1):
        g.tubo((x + s * ancho / 2, y0, z - inclina), (x + s * ancho / 2, y1 + 0.5, z), 0.045, "madera", lados=5)
    n = int((y1 - y0) / 0.38)
    for j in range(1, n + 1):
        f = j / (n + 1)
        y = y0 + (y1 + 0.5 - y0) * f
        zz = z - inclina * (1 - f)
        g.tubo((x - ancho / 2, y, zz), (x + ancho / 2, y, zz), 0.03, "madera_clara", lados=5)


def toldo_puerta(g, x, zw, ancho, alto, sale, k):
    """Toldo de lona sobre una puerta: la lona inclinada, dos palos y vientos de cuerda."""
    y0 = alto
    y1 = alto - 0.55
    zf = zw - sale
    g.hexa([(x - ancho / 2, y0, zw - 0.05), (x + ancho / 2, y0, zw - 0.05), (x + ancho / 2, y1, zf), (x - ancho / 2, y1, zf),
            (x - ancho / 2, y0 + 0.04, zw - 0.05), (x + ancho / 2, y0 + 0.04, zw - 0.05), (x + ancho / 2, y1 + 0.04, zf),
            (x - ancho / 2, y1 + 0.04, zf)], k)
    # faldon que cuelga
    g.caja(x - ancho / 2, x + ancho / 2, y1 - 0.28, y1 + 0.02, zf - 0.03, zf, k)
    for s in (-1, 1):
        g.tubo((x + s * (ancho / 2 - 0.05), 0, zf + 0.02), (x + s * (ancho / 2 - 0.05), y1 + 0.1, zf + 0.02), 0.05, "madera", lados=5)
        g.tubo((x + s * (ancho / 2 - 0.05), y1 + 0.05, zf), (x + s * (ancho / 2 + 0.25), 0, zf - 0.6), 0.012, "cuerda", lados=4)


def tela_colgada(g, x, ytop, zw, w, h, k):
    """Alfombra o lona tendida sobre el pretil, colgando por la fachada (con su doblez arriba)."""
    g.caja(x - w / 2, x + w / 2, ytop - 0.04, ytop + 0.05, zw - 0.06, zw + 0.32, k)
    g.hexa([(x - w / 2, ytop - h, zw - 0.09), (x + w / 2, ytop - h, zw - 0.09), (x + w / 2, ytop - h, zw - 0.05),
            (x - w / 2, ytop - h, zw - 0.05), (x - w / 2, ytop, zw - 0.07), (x + w / 2, ytop, zw - 0.07),
            (x + w / 2, ytop, zw - 0.03), (x - w / 2, ytop, zw - 0.03)], k)
    # dos franjas de otro color
    for f in (0.25, 0.7):
        yy = ytop - h * f
        g.caja(x - w / 2 + 0.01, x + w / 2 - 0.01, yy - 0.06, yy + 0.06, zw - 0.1, zw - 0.085, "lona_crema")
    # flecos
    for j in range(int(w / 0.12)):
        xx = x - w / 2 + 0.06 + j * 0.12
        g.caja(xx - 0.015, xx + 0.015, ytop - h - 0.12, ytop - h, zw - 0.08, zw - 0.06, "cuerda")


def farol_pared(g, x, y, zw):
    """Farol de pared con su brazo de hierro; deja un ancla de luz calida."""
    g.tubo((x, y + 0.35, zw), (x, y + 0.35, zw - 0.35), 0.025, "metal_osc", lados=5)
    g.caja(x - 0.12, x + 0.12, y - 0.05, y + 0.25, zw - 0.47, zw - 0.23, "metal_osc")
    g.caja(x - 0.09, x + 0.09, y - 0.02, y + 0.22, zw - 0.44, zw - 0.26, "luz_calida")
    g.prisma(x - 0.15, x + 0.15, zw - 0.5, zw - 0.2, y + 0.25, y + 0.36, "metal_osc", dentro=0.08)
    g.ancla("luz", x, y + 0.1, zw - 0.6, 1.0, 0.72, 0.42, 6.0)


def cortina_puerta(g, x, zw, w=1.15, h=2.15, k="lona_parda"):
    """Puerta sin hoja, con una cortina de lona recogida a un lado."""
    g.caja(x - w / 2, x + w / 2, 0.0, h, zw - 0.002, zw + 0.35, "hueco")
    g.hexa([(x - w / 2, 0.05, zw + 0.05), (x + 0.05, 0.05, zw + 0.05), (x + 0.05, 0.05, zw + 0.09), (x - w / 2, 0.05, zw + 0.09),
            (x - w / 2, h, zw + 0.05), (x + w / 2, h, zw + 0.05), (x + w / 2, h, zw + 0.09), (x - w / 2, h, zw + 0.09)], k)
    g.caja(x - w / 2 - 0.3, x + w / 2 + 0.3, h, h + 0.22, zw - 0.12, zw + 0.06, "madera")
    g.tubo((x - w / 2 - 0.1, h - 0.05, zw - 0.02), (x + w / 2 + 0.1, h - 0.05, zw - 0.02), 0.025, "madera_osc", lados=5)
    g.caja(x - w / 2 - 0.1, x + w / 2 + 0.1, 0.0, 0.14, zw - 0.45, zw + 0.02, "piedra_osc")


def escalera_obra(g, x0, x1, zw, y1, ac, sube=1, ancho=1.1):
    """Escalera de barro pegada a la fachada que sube de x0 (suelo) a x1 (azotea a altura y1) si
    sube=1, o al reves: peldaños macizos, zanca y un pretil bajo por fuera. Es solida (rampa de cajas)."""
    n = max(4, int(y1 / 0.24))
    largo = abs(x1 - x0)
    paso = largo / n
    for j in range(n):
        xa = x0 + sube * j * paso
        xb = xa + sube * paso
        ya = (j + 1) * y1 / n
        g.caja(min(xa, xb), max(xa, xb), 0.0, ya, zw - ancho, zw + 0.05, ac)
        # huella de madera en cada peldaño
        g.caja(min(xa, xb) + 0.01, max(xa, xb) - 0.01, ya, ya + 0.04, zw - ancho + 0.02, zw - 0.02, "madera_clara")
        g.solido(min(xa, xb), max(xa, xb), 0.0, ya, zw - ancho, zw)
    # pretil por fuera, siguiendo la pendiente
    pts = []
    g.hexa([(x0, 0.0, zw - ancho - 0.2), (x1, y1 - 0.2, zw - ancho - 0.2), (x1, y1 - 0.2, zw - ancho + 0.02), (x0, 0.0, zw - ancho + 0.02),
            (x0, 0.85, zw - ancho - 0.2), (x1, y1 + 0.75, zw - ancho - 0.2), (x1, y1 + 0.75, zw - ancho + 0.02),
            (x0, 0.85, zw - ancho + 0.02)], ac)


def ramada(g, x0, x1, z0, z1, y, k, alto=2.3):
    """Sombrajo de azotea: cuatro postes, travesaños de rollizo y una lona tensa por encima."""
    a0 = g.t(x0, y, z0)
    a1 = g.t(x1, y, z1)
    g.reservas = getattr(g, "reservas", []) + [(min(a0[0], a1[0]), max(a0[0], a1[0]), min(a0[2], a1[2]), max(a0[2], a1[2]))]
    for (x, z) in ((x0, z0), (x1, z0), (x0, z1), (x1, z1)):
        g.tubo((x, y, z), (x, y + alto, z), 0.07, "madera", lados=6)
    for z in (z0, z1):
        g.tubo((x0 - 0.2, y + alto, z), (x1 + 0.2, y + alto, z), 0.06, "madera", lados=6)
    for j in range(4):
        x = x0 + (x1 - x0) * (j + 0.5) / 4
        g.tubo((x, y + alto + 0.07, z0 - 0.2), (x, y + alto + 0.07, z1 + 0.2), 0.04, "madera_clara", lados=5)
    g.hexa([(x0 - 0.1, y + alto + 0.12, z0 - 0.1), (x1 + 0.1, y + alto + 0.12, z0 - 0.1), (x1 + 0.1, y + alto + 0.02, z1 + 0.1),
            (x0 - 0.1, y + alto + 0.02, z1 + 0.1), (x0 - 0.1, y + alto + 0.16, z0 - 0.1), (x1 + 0.1, y + alto + 0.16, z0 - 0.1),
            (x1 + 0.1, y + alto + 0.06, z1 + 0.1), (x0 - 0.1, y + alto + 0.06, z1 + 0.1)], k)
    # la lona cuelga un palmo por delante
    g.caja(x0 - 0.1, x1 + 0.1, y + alto - 0.3, y + alto + 0.12, z0 - 0.12, z0 - 0.08, k)


# ============================================================ la masa de una casa

class Bloque:
    def __init__(self, x0, x1, z0, z1, y0, y1, acabado):
        self.x0, self.x1, self.z0, self.z1, self.y0, self.y1 = x0, x1, z0, z1, y0, y1
        self.ac = acabado


def _desconchon_k(ac):
    return "desconchon_b" if ac == "adobe_blanco" else ("desconchon_t" if ac == "adobe_terracota" else "desconchon_b")


def _caras_libres(bl, bloques):
    """Por cada lado (0 -Z, 1 +X, 2 +Z, 3 -X) del bloque: los tramos [a, b] de la fachada (en x
    local de esa cara, de izquierda a derecha mirando la fachada) que no tapa otro bloque al mismo
    nivel. Se simplifica: una cara esta libre si ningun bloque la toca de lleno."""
    libres = {}
    for lado in range(4):
        tapada = False
        for o in bloques:
            if o is bl or o.y0 >= bl.y1 - 0.1 or o.y1 <= bl.y0 + 0.1:
                continue
            if lado == 0 and abs(o.z1 - bl.z0) < 0.05 and o.x0 <= bl.x0 + 0.1 and o.x1 >= bl.x1 - 0.1:
                tapada = True
            if lado == 2 and abs(o.z0 - bl.z1) < 0.05 and o.x0 <= bl.x0 + 0.1 and o.x1 >= bl.x1 - 0.1:
                tapada = True
            if lado == 1 and abs(o.x0 - bl.x1) < 0.05 and o.z0 <= bl.z0 + 0.1 and o.z1 >= bl.z1 - 0.1:
                tapada = True
            if lado == 3 and abs(o.x1 - bl.x0) < 0.05 and o.z0 <= bl.z0 + 0.1 and o.z1 >= bl.z1 - 0.1:
                tapada = True
        libres[lado] = not tapada
    return libres


def marco_cara(g, bl, lado):
    """Empuja un marco donde la cara `lado` del bloque es el plano z = zw mirando a -Z.
    Devuelve (medio_ancho, zw)."""
    cx = (bl.x0 + bl.x1) / 2
    cz = (bl.z0 + bl.z1) / 2
    w = bl.x1 - bl.x0
    d = bl.z1 - bl.z0
    g.push(cx, 0, cz, lado)
    if lado % 2 == 0:
        return w / 2, -d / 2
    return d / 2, -w / 2


def _bloque_hueco(g, bl, pretil):
    """Un bloque que se puede visitar por dentro (cantina, tienda): en vez de un macizo, cuatro muros
    de grueso `e` y un forjado de `techo` bajo la azotea. La fachada de delante (-Z) lleva los huecos
    de `bl.hueco["huecos"]` [(xa, xb, ya, yb)] abiertos de verdad. Las caras de dentro de los muros
    son las paredes de la sala; el suelo y el mobiliario van en la pieza <nombre>_dentro."""
    hq = bl.hueco
    e, techo = hq["e"], hq["techo"]
    a_, b_, c_, d_ = bl.d4
    x0, x1, z0, z1, y0, y1, ac = bl.x0, bl.x1, bl.z0, bl.z1, bl.y0, bl.y1, bl.ac
    # Muro de delante, troceado alrededor de los huecos
    hs = sorted(hq["huecos"])
    cortes = [x0]
    for (xa, xb, ya, yb) in hs:
        cortes += [xa, xb]
    cortes.append(x1)
    for j in range(len(cortes) - 1):
        xa, xb = cortes[j], cortes[j + 1]
        if xb - xa < 1e-4:
            continue
        izq = a_ if abs(xa - x0) < 1e-6 else 0.0
        dch = b_ if abs(xb - x1) < 1e-6 else 0.0
        if j % 2 == 0:
            g.prisma(xa, xb, z0, z0 + e, y0, y1, ac, d4=(izq, dch, c_, 0.0))
            g.solido(xa, xb, y0, y1 + pretil, z0, z0 + e)
        else:
            (_, _, ya, yb) = hs[j // 2]
            if ya > y0 + 1e-4:
                g.prisma(xa, xb, z0, z0 + e, y0, y0 + ya, ac, d4=(0.0, 0.0, c_ * ya / (y1 - y0), 0.0))
                g.solido(xa, xb, y0, y0 + ya, z0, z0 + e)
            g.hexa([(xa, y0 + yb, z0 + c_ * yb / (y1 - y0)), (xb, y0 + yb, z0 + c_ * yb / (y1 - y0)), (xb, y0 + yb, z0 + e),
                    (xa, y0 + yb, z0 + e), (xa, y1, z0 + c_), (xb, y1, z0 + c_), (xb, y1, z0 + e), (xa, y1, z0 + e)], ac)
            g.solido(xa, xb, y0 + yb, y1 + pretil, z0, z0 + e)
            # jambas y dintel de madera por dentro del hueco
            g.caja(xa - 0.02, xb + 0.02, y0 + yb - 0.12, y0 + yb, z0 + 0.03, z0 + e - 0.03, "madera")
    # Fondo y costados
    g.prisma(x0, x1, z1 - e, z1, y0, y1, ac, d4=(a_, b_, 0.0, d_))
    g.solido(x0, x1, y0, y1 + pretil, z1 - e, z1)
    g.prisma(x0, x0 + e, z0 + e, z1 - e, y0, y1, ac, d4=(a_, 0.0, 0.0, 0.0))
    g.solido(x0, x0 + e, y0, y1 + pretil, z0 + e, z1 - e)
    g.prisma(x1 - e, x1, z0 + e, z1 - e, y0, y1, ac, d4=(0.0, b_, 0.0, 0.0))
    g.solido(x1 - e, x1, y0, y1 + pretil, z0 + e, z1 - e)
    # Forjado (su cara de abajo es el techo de la sala)
    g.caja(x0 + e - 0.01, x1 - e + 0.01, y1 - techo, y1, z0 + e - 0.01, z1 - e + 0.01, ac)
    g.solido(x0 + e, x1 - e, y1 - techo, y1 + pretil, z0 + e, z1 - e)
    # Para el generador de interiores (server/interiores.js): la sala y lo que se abre en la fachada
    # (abertura: [xa, ya, z de la cara de dentro, xb, yb]).
    g.ancla("sala", x0 + e, y0, z0 + e)
    g.ancla("sala", x1 - e, y1 - techo, z1 - e)
    for (xa, xb, ya, yb) in hs:
        g.ancla("abertura", xa, y0 + ya, z0 + e, xb, y0 + yb)


def masa(g, bloques, pretil=0.55, puerta_en=None, techo_trastos=True, vigas=True):
    """Dibuja una casa hecha de bloques de barro apilados: muros que se estrechan, pretil en cada
    azotea con su suelo hundido, vigas, ventanas, desconchones, bajantes y canalones. Las cajas
    solidas son las de cada bloque. `puerta_en`: (bloque, x en la fachada frontal)."""
    a = g.azar
    for bl in bloques:
        h = bl.y1 - bl.y0
        bl.d4 = tuple(a.uniform(0.02, 0.05 + 0.008 * h) for _ in range(4))
        if getattr(bl, "hueco", None):
            _bloque_hueco(g, bl, pretil)
        else:
            g.prisma(bl.x0, bl.x1, bl.z0, bl.z1, bl.y0, bl.y1, bl.ac, d4=bl.d4)
            g.solido(bl.x0, bl.x1, bl.y0, bl.y1 + pretil, bl.z0, bl.z1)
        # pretil: cuatro muretes alrededor de la azotea (si no hay otro bloque encima entero)
        e = 0.28
        tapa = any(o is not bl and o.y0 >= bl.y1 - 0.05 and o.x0 <= bl.x0 + 0.1 and o.x1 >= bl.x1 - 0.1
                   and o.z0 <= bl.z0 + 0.1 and o.z1 >= bl.z1 - 0.1 for o in bloques)
        if not tapa:
            x0, x1, z0, z1, y = bl.x0 + 0.05, bl.x1 - 0.05, bl.z0 + 0.05, bl.z1 - 0.05, bl.y1
            g.prisma(x0, x1, z0, z0 + e, y - 0.02, y + pretil, bl.ac, dentro=0.03)
            g.prisma(x0, x1, z1 - e, z1, y - 0.02, y + pretil, bl.ac, dentro=0.03)
            g.prisma(x0, x0 + e, z0 + e, z1 - e, y - 0.02, y + pretil, bl.ac, dentro=0.03)
            g.prisma(x1 - e, x1, z0 + e, z1 - e, y - 0.02, y + pretil, bl.ac, dentro=0.03)
            # esquinas del pretil algo mas altas y redondeadas, como pilares de barro
            for (cx, cz) in ((x0, z0), (x1, z0), (x0, z1), (x1, z1)):
                if a.random() < 0.6:
                    sx = 1 if cx == x0 else -1
                    sz = 1 if cz == z0 else -1
                    hh = a.uniform(0.15, 0.35)
                    g.prisma(min(cx, cx + sx * 0.5), max(cx, cx + sx * 0.5), min(cz, cz + sz * 0.5), max(cz, cz + sz * 0.5),
                             y + pretil - 0.05, y + pretil + hh, bl.ac, dentro=0.06)
            # el suelo de la azotea, un poco mas oscuro (tierra apisonada)
            g.caja(x0 + e, x1 - e, y - 0.01, y + 0.03, z0 + e, z1 - e, "piedra_osc")
            # huecos de azotea para los trastos (lo que no tapa otro bloque)
            libre = [(x0 + e + 0.3, x1 - e - 0.3, z0 + e + 0.3, z1 - e - 0.3)]
            for o in bloques:
                if o is bl or abs(o.y0 - bl.y1) > 0.1:
                    continue
                # recorta el hueco al trozo mas grande que no pisa el bloque de encima
                nuevos = []
                for (ax0, ax1, az0, az1) in libre:
                    if o.x1 <= ax0 or o.x0 >= ax1 or o.z1 <= az0 or o.z0 >= az1:
                        nuevos.append((ax0, ax1, az0, az1))
                        continue
                    for c in ((ax0, o.x0 - 0.4, az0, az1), (o.x1 + 0.4, ax1, az0, az1),
                              (ax0, ax1, az0, o.z0 - 0.4), (ax0, ax1, o.z1 + 0.4, az1)):
                        if c[1] - c[0] > 1.0 and c[3] - c[2] > 1.0:
                            nuevos.append(c)
                libre = nuevos
            if techo_trastos:
                for (ax0, ax1, az0, az1) in libre:
                    if ax1 - ax0 >= 1.2 and az1 - az0 >= 1.2:
                        g.ancla("techo", (ax0 + ax1) / 2, y + 0.03, (az0 + az1) / 2, round(ax1 - ax0, 2), round(az1 - az0, 2))
        libres = _caras_libres(bl, bloques)
        kd = _desconchon_k(bl.ac)
        for lado in range(4):
            if not libres[lado]:
                continue
            mw, zw0 = marco_cara(g, bl, lado)
            # el muro se inclina hacia dentro: donde esta su cara a la altura y
            ins = bl.d4[(2, 1, 3, 0)[lado]]
            zf = (lambda y, zw0=zw0, ins=ins: zw0 + ins * max(0.0, min(1.0, (y - bl.y0) / h)))
            zw = zw0
            # vigas bajo el pretil
            if vigas and h > 2.0:
                viguetas(g, -mw + 0.4, mw - 0.4, bl.y1 - 0.38, zf(bl.y1))
            huecos = []
            # los huecos de verdad (y lo que se pinta alrededor) de un bloque visitable
            if getattr(bl, "hueco", None) and lado == 0:
                for (xa, xb, ya, yb) in bl.hueco["huecos"] + bl.hueco.get("reserva", []):
                    huecos.append((xa - 0.6, xb + 0.6, ya - 0.3, yb + 0.6))
            # ventanas
            hay_puerta = puerta_en is not None and puerta_en[0] is bl and lado == 0
            nv = max(1, int(mw * 2 / 3.0))
            plantas = max(1, int(round(h / 3.0)))
            for pl in range(plantas):
                yv = bl.y0 + pl * h / plantas + (1.25 if (bl.y0 < 0.1 and pl == 0) else 1.0)
                if yv + 1.0 > bl.y1 - 0.45:
                    continue
                for j in range(nv):
                    if a.random() < (0.45 if pl == 0 else 0.35):
                        continue
                    x = -mw + (j + 0.5) * (2 * mw / nv) + a.uniform(-0.3, 0.3)
                    if hay_puerta and pl == 0 and abs(x - puerta_en[1]) < 1.6:
                        continue
                    wv, hv = a.choice((0.6, 0.75, 0.9)), a.choice((0.7, 0.85, 1.0))
                    if getattr(bl, "hueco", None) and lado == 0 and any(hx0 - wv / 2 < x < hx1 + wv / 2 and hy0 - hv < yv < hy1 for (hx0, hx1, hy0, hy1) in huecos):
                        continue
                    ventana(g, x, yv, zf(yv + 0.5), w=wv, h=hv, postigo=a.random() < 0.3)
                    huecos.append((x - wv / 2 - 0.3, x + wv / 2 + 0.3, yv - 0.15, yv + hv + 0.2))
            if hay_puerta:
                if a.random() < 0.35:
                    cortina_puerta(g, puerta_en[1], zw, k=a.choice(("lona_parda", "lona_roja", "lona_azul")))
                else:
                    puerta(g, puerta_en[1], zw)
                lf = puerta_en[1] + a.choice((-1, 1)) * 1.0
                farol_pared(g, lf, 2.3, zf(2.5))
                huecos.append((puerta_en[1] - 0.95, puerta_en[1] + 0.95, 0.0, 2.5))
                huecos.append((lf - 0.25, lf + 0.25, 2.1, 2.8))
                g.ancla("puerta", puerta_en[1], 0.0, zw - 0.6, 0)
            if bl.y0 > 0.1 or a.random() < 0.4:
                if a.random() < 0.45 and mw > 2.0:
                    tela_colgada(g, a.uniform(-mw + 1.0, mw - 1.0), bl.y1 + 0.5, zf(bl.y1), a.uniform(0.8, 1.3),
                                 a.uniform(1.1, 1.8), a.choice(("lona_roja", "lona_azul", "lona_naranja", "lona_verde", "lona_rosa")))
            # desconchones (mas en el blanco), lejos de puertas y ventanas
            n = a.randint(2, 4) if bl.ac == "adobe_blanco" else a.randint(1, 3)
            for _ in range(int(n * (mw / 3.0 + 0.4))):
                for _intento in range(6):
                    yd = bl.y0 + a.uniform(0.3, h - 0.4)
                    xd = a.uniform(-mw + 0.5, mw - 0.5)
                    rd = a.uniform(0.22, 0.75)
                    al = a.uniform(0.9, 1.8)
                    if not any(hx0 - rd * al < xd < hx1 + rd * al and hy0 - rd < yd < hy1 + rd for (hx0, hx1, hy0, hy1) in huecos):
                        desconchon(g, xd, yd, rd, zf(yd), kd if a.random() < 0.8 else "revoque_t", al)
                        huecos.append((xd - rd * al, xd + rd * al, yd - rd * 0.75, yd + rd * 0.75))
                        break
            # bajante gris en algunas caras laterales
            if lado in (1, 3) and a.random() < 0.45 and h > 2.5:
                tuberia_fachada(g, a.uniform(-mw + 0.6, mw - 0.6), bl.y0, bl.y1 - 0.3, zf(bl.y1))
            if a.random() < 0.3 and bl.y0 < 0.1:
                caja_electrica(g, a.uniform(-mw + 0.6, mw - 0.6), 1.6, zf(1.8))
            if a.random() < 0.5:
                canalon(g, a.uniform(-mw + 0.5, mw - 0.5), bl.y1 + 0.05, zf(bl.y1))
            # punto alto para colgar cables y guirnaldas
            g.ancla("cable", 0.0 if mw < 3 else a.uniform(-mw + 1, mw - 1), bl.y1 - 0.2, zf(bl.y1) - 0.15)
            g.pop()


# ============================================================ las casas

def casa(nombre, bloques_def, acabados, puerta_x=0.0, extra=None, semilla=1):
    """Una casa: `bloques_def` es una lista de (x0, x1, z0, z1, y0, y1, indice_acabado)."""
    g = G(semilla)
    bloques = [Bloque(b[0], b[1], b[2], b[3], b[4], b[5], acabados[b[6]]) for b in bloques_def]
    masa(g, bloques, puerta_en=(bloques[0], puerta_x))
    if extra:
        extra(g, bloques)
    # los huecos de azotea que pisa un sombrajo o una escalera ya no valen para trastos
    for (rx0, rx1, rz0, rz1) in getattr(g, "reservas", []):
        g.anclas["techo"] = [t for t in g.anclas.get("techo", [])
                             if not (rx0 - t[3] / 2 < t[0] < rx1 + t[3] / 2 and rz0 - t[4] / 2 < t[2] < rz1 + t[4] / 2)]
    xs = [b.x0 for b in bloques] + [b.x1 for b in bloques]
    zs = [b.z0 for b in bloques] + [b.z1 for b in bloques]
    alto = max(b.y1 for b in bloques) + 0.55
    return g.objeto(nombre, (max(xs) - min(xs), max(zs) - min(zs)), alto)


def _escalera_a_terraza(bx, z_cara, y0, y1):
    def f(g, bloques):
        g.push(0, 0, 0, 0)
        escalera_mano(g, bx, z_cara, y0, y1)
        g.pop()
    return f


def _toldo_y_escalera(tx, tzw, color, ex, ez, ey0, ey1, lado_esc=0):
    def f(g, bloques):
        toldo_puerta(g, tx, tzw, 3.2, 2.9, 1.8, color)
        g.push(0, 0, 0, lado_esc)
        escalera_mano(g, ex, ez, ey0, ey1)
        g.pop()
    return f


CASAS = []


def _registra_casas():
    """Siete formas, cada una en dos acabados: blanco (con algun bloque terracota) y terracota."""
    formas = []
    # a: casita de una planta 6x5
    formas.append(("pb_casa_a", [(-3.0, 3.0, -2.5, 2.5, 0.0, 3.2, 0)], 0.6, None))
    # b: dos plantas rectas 7x6 con escalera de mano a la azotea por un lado
    formas.append(("pb_casa_b", [(-3.5, 3.5, -3.0, 3.0, 0.0, 6.0, 0)], -1.2,
                   lambda ac: (lambda g, bl: (g.push(0, 0, 0, 1), escalera_mano(g, 1.2, -3.5, 0.0, 6.0), g.pop()))))
    # c: planta 10x8 con un piso encima atras a la izquierda y escalera a la terraza
    formas.append(("pb_casa_c", [(-5.0, 5.0, -4.0, 4.0, 0.0, 3.4, 0), (-5.0, 0.5, 0.0, 4.0, 3.4, 6.6, 1)], 2.0,
                   lambda ac: _toldo_y_escalera(2.0, -4.0, "lona_crema", 4.3, -4.0, 0.0, 3.4)))
    # d: el escalonado grande de tres alturas (la lamina 1)
    formas.append(("pb_casa_d", [(-6.0, 6.0, -4.5, 4.5, 0.0, 3.4, 0), (-6.0, 2.0, -0.5, 4.5, 3.4, 6.6, 1),
                                 (-6.0, -1.5, 1.5, 4.5, 6.6, 9.4, 0)], 3.4,
                   lambda ac: (lambda g, bl: (escalera_mano(g, 0.5, -0.5, 3.4, 6.6), escalera_mano(g, -3.0, 1.5, 6.6, 9.4),
                                              toldo_puerta(g, 3.4, -4.5, 3.6, 2.9, 1.9, "lona_amarilla"),
                                              ramada(g, 2.6, 5.4, -4.0, -1.0, 3.4, "lona_crema")))))
    # torre de tres plantas 5x5
    formas.append(("pb_torre", [(-2.5, 2.5, -2.5, 2.5, 0.0, 8.8, 0)], 0.0, None))
    # e: en L de una planta con un cubo encima
    formas.append(("pb_casa_e", [(-5.5, 5.5, -5.0, 0.0, 0.0, 3.3, 0), (1.0, 5.5, 0.0, 5.0, 0.0, 3.3, 1),
                                 (1.0, 5.5, -2.5, 2.5, 3.3, 6.2, 0)], -2.5,
                   lambda ac: (lambda g, bl: escalera_mano(g, -0.5, -5.0, 0.0, 3.3))))
    # f: casa larga de una planta con dos puertas (fachada de tiendas)
    formas.append(("pb_casa_f", [(-7.0, 7.0, -3.0, 3.0, 0.0, 3.5, 0), (2.0, 7.0, -0.5, 3.0, 3.5, 6.4, 1)], -3.5,
                   lambda ac: (lambda g, bl: (puerta(g, 3.5, -3.0), toldo_puerta(g, -3.5, -3.0, 3.0, 2.9, 1.6, "lona_roja")))))
    # g: casa con escalera de obra por el costado derecho hasta la azotea, y sombrajo arriba
    formas.append(("pb_casa_g", [(-4.5, 4.5, -3.5, 3.5, 0.0, 3.6, 0)], -1.5,
                   lambda ac: (lambda g, bl: (g.push(0, 0, 0, 1), escalera_obra(g, -3.3, 3.0, -4.5, 3.6, ac[0]), g.pop(),
                                              ramada(g, -3.8, 0.5, -2.8, 2.8, 3.6, "lona_azul")))))
    # h: dos cubos de dos plantas pegados, uno mas alto, con escalera de obra al primero
    formas.append(("pb_casa_h", [(-6.0, 0.0, -3.5, 3.5, 0.0, 6.2, 0), (0.0, 6.0, -3.0, 3.5, 0.0, 3.4, 1)], -3.0,
                   lambda ac: (lambda g, bl: (escalera_obra(g, 0.6, 5.4, -3.0, 3.4, ac[1]),
                                              escalera_mano(g, -1.0, -3.5, 3.4, 6.2) if False else None,
                                              g.push(0, 0, 0, 2), escalera_mano(g, 3.0, -3.5, 0.0, 6.2), g.pop()))))
    acabados = {"b": ["adobe_blanco", "adobe_terracota"], "t": ["adobe_terracota", "adobe_blanco"],
                "o": ["adobe_ocre", "adobe_terracota"]}
    for (nombre, bl, px, extra) in formas:
        for suf in ("b", "t"):
            ac = acabados[suf]
            CASAS.append((nombre + "_" + suf, bl, ac, px, extra(ac) if extra else None))


_registra_casas()


def construye_casas(solo=None):
    obs = []
    for k, (nombre, bl, ac, px, extra) in enumerate(CASAS):
        if solo and nombre not in solo:
            continue
        obs.append(casa(nombre, bl, ac, px, extra, semilla=101 + k * 17))
    return obs


# ============================================================ numeros pintados
# Siete segmentos: a arriba, b arriba-dcha, c abajo-dcha, d abajo, e abajo-izq, f arriba-izq, g medio.
SEGMENTOS = {0: "abcdef", 1: "bc", 2: "abged", 3: "abgcd", 4: "fgbc", 5: "afgcd", 6: "afgedc", 7: "abc",
             8: "abcdefg", 9: "abcdfg"}


def _segmentos(cx, cy, alto, t):
    w = alto * 0.55
    h2 = alto / 2
    return {
        "a": (cx - w / 2, cx + w / 2, cy + h2 - t, cy + h2), "d": (cx - w / 2, cx + w / 2, cy - h2, cy - h2 + t),
        "g": (cx - w / 2, cx + w / 2, cy - t / 2, cy + t / 2), "f": (cx - w / 2, cx - w / 2 + t, cy, cy + h2),
        "b": (cx + w / 2 - t, cx + w / 2, cy, cy + h2), "e": (cx - w / 2, cx - w / 2 + t, cy - h2, cy),
        "c": (cx + w / 2 - t, cx + w / 2, cy - h2, cy),
    }


def digito(g, d, cx, cz, alto=0.9, k="pintura", y=0.0):
    """Un digito pintado en el suelo, leible de pie desde -Z ("arriba" del digito = +Z)."""
    segs = _segmentos(cx, cz, alto, alto * 0.13)
    for s in SEGMENTOS[d]:
        x0, x1, z0, z1 = segs[s]
        g.caja(-x1, -x0, y, y + 0.012, z0, z1, k)


def pieza_digito(d):
    g = G(d)
    digito(g, d, 0.0, 0.0, 1.0, "pintura_blanca", 0.01)
    return g.objeto("pb_dig_%d" % d, (0.6, 1.0), 0.03, bisel=0.0)


def digito_pared(g, d, cx, cy, zw, alto=0.6, k="pintura_blanca"):
    """Un digito pintado en una fachada que mira a -Z (leido desde fuera: x invertida)."""
    segs = _segmentos(cx, cy, alto, alto * 0.14)
    for s in SEGMENTOS[d]:
        x0, x1, y0, y1 = segs[s]
        g.caja(2 * cx - x1, 2 * cx - x0, y0, y1, zw - 0.015, zw + 0.01, k)


# ============================================================ la pista

PISTA_LADO = 36.0
PISTA_CHAFLAN = 6.0


def pista():
    """Losa de hormigon achaflanada a ras de suelo (5 cm), con juntas, un faldon que se pierde en la
    arena, marcas amarillas discontinuas, circulo de toma, quemaduras de toberas, escalerilla y las
    luces del perimetro (anclas `baliza`: las enciende el cliente en corro)."""
    g = G(7)
    a = g.azar
    L = PISTA_LADO / 2
    c = PISTA_CHAFLAN
    oct8 = [(-L + c, -L), (L - c, -L), (L, -L + c), (L, L - c), (L - c, L), (-L + c, L), (-L, L - c), (-L, -L + c)]
    f = (L + 1.0) / L
    g.poligono([(x * f, z * f) for (x, z) in oct8], -0.6, -0.02, "hormigon_osc")
    g.poligono(oct8, -0.3, 0.05, "hormigon")
    # juntas del hormigon cada 6 m
    for k in range(-2, 3):
        v = k * 6.0
        lim = L - 0.4 if abs(v) <= L - c else L - 0.4 - (abs(v) - (L - c))
        g.caja(v - 0.04, v + 0.04, 0.05, 0.056, -lim, lim, "hormigon_osc")
        g.caja(-lim, lim, 0.05, 0.056, v - 0.04, v + 0.04, "hormigon_osc")
    # quemaduras de toberas en el centro
    for _ in range(7):
        cx, cz = a.uniform(-6, 6), a.uniform(-6, 6)
        r = a.uniform(1.2, 3.2)
        n = 9
        pts = [(cx + math.cos(2 * math.pi * j / n) * r * a.uniform(0.7, 1.1),
                cz + math.sin(2 * math.pi * j / n) * r * a.uniform(0.7, 1.1)) for j in range(n)]
        g.poligono(pts, 0.05, 0.057, "hormigon_osc")
    # linea discontinua amarilla del perimetro, a 1,4 m del borde
    fi = (L - 1.4) / L
    oct_i = [(x * fi, z * fi) for (x, z) in oct8]
    for j in range(8):
        x0, z0 = oct_i[j]
        x1, z1 = oct_i[(j + 1) % 8]
        n = max(1, int(math.hypot(x1 - x0, z1 - z0) / 2.4))
        for s in range(n):
            f0, f1 = (s + 0.2) / n, (s + 0.75) / n
            ax, az = x0 + (x1 - x0) * f0, z0 + (z1 - z0) * f0
            bx, bz = x0 + (x1 - x0) * f1, z0 + (z1 - z0) * f1
            nx, nz = -(bz - az), (bx - ax)
            ln = math.hypot(nx, nz) or 1.0
            nx, nz = nx / ln * 0.14, nz / ln * 0.14
            g.poligono([(ax - nx, az - nz), (bx - nx, bz - nz), (bx + nx, bz + nz), (ax + nx, az + nz)], 0.05, 0.062, "pintura")
    # circulo de toma (discontinuo, amarillo) y anillo interior blanco
    for (R, ancho, n, paso, k) in ((9.5, 0.35, 28, 0.55, "pintura"), (6.0, 0.14, 40, 1.0, "pintura_blanca")):
        for s in range(n):
            t0 = 2 * math.pi * s / n
            t1 = t0 + 2 * math.pi / n * paso
            r0, r1 = R - ancho / 2, R + ancho / 2
            g.poligono([(math.cos(t0) * r0, math.sin(t0) * r0), (math.cos(t1) * r0, math.sin(t1) * r0),
                        (math.cos(t1) * r1, math.sin(t1) * r1), (math.cos(t0) * r1, math.sin(t0) * r1)], 0.05, 0.063, k)
    # galones en los cuatro lados rectos, apuntando al centro
    for lado in range(4):
        g.push(0, 0, 0, lado)
        for k in range(3):
            z = -L + 2.4 + k * 0.9
            g.poligono([(-1.6, z), (-1.6, z + 0.35), (0.0, z + 1.25), (1.6, z + 0.35), (1.6, z), (0.0, z + 0.9)], 0.05, 0.062, "pintura")
        g.pop()
    # luces del perimetro: carcasa baja de metal (la bombilla la pone el cliente)
    for j in range(8):
        x0, z0 = oct8[j]
        x1, z1 = oct8[(j + 1) % 8]
        for fr in (0.25, 0.75):
            x = (x0 + (x1 - x0) * fr) * (L - 0.5) / L
            z = (z0 + (z1 - z0) * fr) * (L - 0.5) / L
            g.cil(x, 0.05, z, 0.2, 0.17, 0.1, "metal_osc", lados=10)
            g.ancla("baliza", x, 0.2, z)
    return g.objeto("pb_pista", (PISTA_LADO + 2, PISTA_LADO + 2), 0.1, bisel=0.0)


# ============================================================ el muelle y las bahias

def ranura():
    """Hueco del muelle de expedicion: cuadro pintado de 2 m y un pale de madera (cara de arriba a
    0,14, donde el juego apoya las cajas)."""
    g = G(3)
    for (x0, x1, z0, z1) in ((-1.0, 1.0, -1.0, -0.88), (-1.0, 1.0, 0.88, 1.0), (-1.0, -0.88, -0.88, 0.88), (0.88, 1.0, -0.88, 0.88)):
        g.caja(x0, x1, 0.0, 0.012, z0, z1, "pintura")
    for x in (-0.55, 0.0, 0.55):
        g.caja(x - 0.06, x + 0.06, 0.0, 0.1, -0.6, 0.6, "madera")
    for k in range(7):
        z = -0.6 + 0.09 + k * 0.17
        g.caja(-0.6, 0.6, 0.1, 0.14, z - 0.065, z + 0.065, "madera_clara")
    return g.objeto("pb_ranura", (2.0, 2.0), 0.14, bisel=0.0)


def bahia():
    """Bahia de entrega: rectangulo pintado de 4 x 4,6 con franja de peligro en la boca (-Z), flecha
    y un poste con la luz de estado (ancla `luzbahia`: el cliente la pone ambar, verde o roja)."""
    g = G(4)
    W, D = 4.0, 4.6
    t = 0.14
    for (x0, x1, z0, z1) in ((-W / 2, W / 2, D / 2 - t, D / 2), (-W / 2, -W / 2 + t, -D / 2, D / 2), (W / 2 - t, W / 2, -D / 2, D / 2)):
        g.caja(x0, x1, 0.0, 0.012, z0, z1, "pintura")
    for k in range(8):
        x = -W / 2 + 0.2 + k * 0.45
        g.poligono([(x, -D / 2), (x + 0.22, -D / 2), (x + 0.5, -D / 2 + 0.35), (x + 0.28, -D / 2 + 0.35)], 0.0, 0.012, "pintura")
    g.poligono([(-0.25, -0.8), (-0.25, 0.3), (-0.6, 0.3), (0.0, 1.1), (0.6, 0.3), (0.25, 0.3), (0.25, -0.8)], 0.0, 0.013, "pintura_blanca")
    x, z = W / 2 + 0.25, -D / 2 + 0.3
    g.caja(x - 0.2, x + 0.2, 0.0, 0.15, z - 0.2, z + 0.2, "hormigon_osc")
    g.cil(x, 0.15, z, 0.07, 0.06, 2.3, "gris_tec", lados=8, solido=True)
    g.caja(x - 0.16, x + 0.16, 2.3, 2.75, z - 0.16, z + 0.16, "metal_osc")
    g.caja(x - 0.2, x + 0.2, 2.75, 2.8, z - 0.2, z + 0.2, "gris_tec")
    g.ancla("luzbahia", x, 2.52, z)
    g.caja(x - 0.12, x + 0.12, 1.1, 1.45, z - 0.2, z - 0.05, "metal_osc")
    g.caja(x - 0.09, x + 0.09, 1.15, 1.4, z - 0.21, z - 0.2, "pantalla")
    return g.objeto("pb_bahia", (W + 0.8, D), 2.8, bisel=0.0)


def almacen():
    """El almacen de recepcion: nave de barro ocre de 22 x 10 con cuatro persianas metalicas
    numeradas a 4,6 m entre ejes (las bahias van delante), marquesina de vigas y lona, un cuerpo
    alto con el cartel y luces sobre cada puerta."""
    g = G(11)
    W, D, H = 22.0, 10.0, 5.2
    bl = Bloque(-W / 2, W / 2, -D / 2, D / 2, 0.0, H, "adobe_ocre")
    bl2 = Bloque(-W / 2, -W / 2 + 7.0, -D / 2 + 3.0, D / 2, H, H + 3.0, "adobe_terracota")
    masa(g, [bl, bl2], puerta_en=None, vigas=True)
    zw = -D / 2
    for k in range(4):
        x = (k - 1.5) * 4.6
        g.caja(x - 1.75, x + 1.75, 0.0, 3.5, zw - 0.01, zw + 0.4, "hueco")
        g.caja(x - 1.7, x + 1.7, 0.0, 3.45, zw + 0.12, zw + 0.18, "gris_tec")
        for j in range(17):
            y = 0.1 + j * 0.2
            g.caja(x - 1.7, x + 1.7, y, y + 0.05, zw + 0.08, zw + 0.12, "metal")
        g.caja(x - 1.95, x - 1.75, 0.0, 3.7, zw - 0.12, zw + 0.05, "metal_osc")
        g.caja(x + 1.75, x + 1.95, 0.0, 3.7, zw - 0.12, zw + 0.05, "metal_osc")
        g.caja(x - 1.95, x + 1.95, 3.5, 3.95, zw - 0.25, zw + 0.05, "metal_osc")
        g.caja(x - 1.6, x + 1.6, 3.55, 3.62, zw - 0.27, zw - 0.25, "naranja_tec")
        digito_pared(g, k + 1, x, 4.45, zw + 0.02, 0.55)
        g.caja(x - 0.35, x + 0.35, 3.98, 4.08, zw - 0.45, zw, "metal_osc")
        g.caja(x - 0.3, x + 0.3, 3.96, 3.98, zw - 0.42, zw - 0.03, "luz_calida")
        g.ancla("luz", x, 3.8, zw - 0.8, 1.0, 0.85, 0.6, 7.0)
        for s in (-1, 1):
            g.caja(x + s * 2.05 - 0.1, x + s * 2.05 + 0.1, 0.3, 1.1, zw - 0.3, zw, "goma")
    # marquesina de vigas a lo largo de toda la fachada
    for k in range(12):
        x = -W / 2 + 0.6 + k * (W - 1.2) / 11
        g.tubo((x, 4.95, zw + 0.1), (x, 4.95, zw - 2.2), 0.1, "madera", lados=6)
    g.hexa([(-W / 2 + 0.3, 5.05, zw - 0.1), (W / 2 - 0.3, 5.05, zw - 0.1), (W / 2 - 0.3, 4.85, zw - 2.3), (-W / 2 + 0.3, 4.85, zw - 2.3),
            (-W / 2 + 0.3, 5.1, zw - 0.1), (W / 2 - 0.3, 5.1, zw - 0.1), (W / 2 - 0.3, 4.9, zw - 2.3), (-W / 2 + 0.3, 4.9, zw - 2.3)], "lona_crema")
    # cartel en el cuerpo alto
    zc = -D / 2 + 3.0
    g.caja(-W / 2 + 1.0, -W / 2 + 6.0, H + 1.2, H + 2.2, zc - 0.12, zc, "metal_osc")
    g.caja(-W / 2 + 1.1, -W / 2 + 5.9, H + 1.3, H + 2.1, zc - 0.15, zc - 0.12, "neon_naranja")
    g.caja(-W / 2 + 1.25, -W / 2 + 5.75, H + 1.45, H + 1.95, zc - 0.16, zc - 0.15, "metal_osc")
    return g.objeto("pb_almacen", (W, D), H + 3.6)


# ============================================================ la terminal de contratos

def terminal():
    """Terminal de contratos: mostrador de barro con una consola inclinada (la pantalla mira a -Z),
    tejadillo de lona y, detras, un mastil con el cartel holografico verde de las laminas."""
    g = G(21)
    g.prisma(-1.1, 1.1, -0.45, 0.45, 0.0, 1.0, "adobe_blanco", dentro=0.04)
    g.solido(-1.1, 1.1, 0.0, 1.0, -0.45, 0.45)
    g.caja(-1.18, 1.18, 1.0, 1.08, -0.55, 0.53, "madera")
    for k in range(3):
        desconchon(g, -0.6 + k * 0.6, 0.5, 0.18, -0.45, "desconchon_b")
    g.hexa([(-0.65, 1.08, -0.3), (0.65, 1.08, -0.3), (0.65, 1.08, 0.3), (-0.65, 1.08, 0.3),
            (-0.65, 1.42, 0.0), (0.65, 1.42, 0.0), (0.65, 1.62, 0.3), (-0.65, 1.62, 0.3)], "gris_tec")
    g.hexa([(-0.56, 1.13, -0.275), (0.56, 1.13, -0.275), (0.56, 1.13, -0.25), (-0.56, 1.13, -0.25),
            (-0.56, 1.41, -0.025), (0.56, 1.41, -0.025), (0.56, 1.41, 0.0), (-0.56, 1.41, 0.0)], "pantalla")
    g.caja(-0.45, 0.2, 1.08, 1.12, -0.5, -0.32, "metal_osc")
    g.caja(0.3, 0.55, 1.08, 1.16, -0.5, -0.34, "holo_verde")
    for s in (-1, 1):
        g.tubo((s * 1.05, 1.08, 0.4), (s * 1.05, 2.7, 0.4), 0.05, "madera", lados=6)
    g.hexa([(-1.4, 2.75, 0.6), (1.4, 2.75, 0.6), (1.4, 2.45, -1.0), (-1.4, 2.45, -1.0),
            (-1.4, 2.8, 0.6), (1.4, 2.8, 0.6), (1.4, 2.5, -1.0), (-1.4, 2.5, -1.0)], "lona_verde")
    g.caja(-1.4, 1.4, 2.25, 2.48, -1.03, -0.99, "lona_verde")
    g.cil(0.0, 0.0, 0.75, 0.09, 0.07, 4.6, "metal_osc", lados=8, solido=True)
    g.push(0.0, 4.0, 0.62, 0)
    for (x0, x1, y0, y1) in ((-0.55, 0.55, 0.45, 0.55), (-0.55, 0.55, -0.55, -0.45), (-0.55, -0.45, -0.45, 0.45), (0.45, 0.55, -0.45, 0.45)):
        g.caja(x0, x1, y0, y1, -0.05, 0.05, "holo_verde")
    g.caja(-0.62, 0.62, -0.62, 0.62, 0.06, 0.1, "metal_osc")
    g.caja(-0.2, 0.2, -0.2, 0.2, -0.03, 0.03, "holo_verde")
    # la misma cara por detras (se ve desde la plaza y desde la pista)
    for (x0, x1, y0, y1) in ((-0.55, 0.55, 0.45, 0.55), (-0.55, 0.55, -0.55, -0.45), (-0.55, -0.45, -0.45, 0.45), (0.45, 0.55, -0.45, 0.45)):
        g.caja(x0, x1, y0, y1, 0.1, 0.16, "holo_verde")
    g.caja(-0.2, 0.2, -0.2, 0.2, 0.1, 0.15, "holo_verde")
    g.pop()
    g.ancla("luz", 0.0, 3.0, -0.6, 0.4, 1.0, 0.7, 6.0)
    g.ancla("terminal", 0.0, 0.0, -1.0)
    g.ancla("mira", 0.0, 1.35, -0.1)
    return g.objeto("pb_terminal", (2.4, 1.6), 4.7)


# ============================================================ cantina, tienda y arco

# Grueso de los muros de los bloques visitables (y por tanto donde empiezan las salas).
CANT_E = 0.45
TIEN_E = 0.4

def cantina():
    """«La cantina»: dos plantas de barro, puerta doble ancha con porche de vigas, ventanas con luz
    calida, cartel de neon sobre la puerta, terraza con sombrajo, barriles y un banco. La puerta
    deja ancla para el interior (fase posterior)."""
    g = G(31)
    a = g.azar
    b0 = Bloque(-7.0, 7.0, -5.5, 5.5, 0.0, 4.0, "adobe_blanco")
    # La planta baja es la sala (la amuebla server/interiores.js): muros de 0,45 y la puerta abierta de verdad.
    b0.hueco = {"e": CANT_E, "techo": 0.35, "huecos": [(-1.2, 1.2, 0.0, 2.6)], "reserva": [(-5.6, -4.0, 1.1, 2.4), (4.0, 5.6, 1.1, 2.4)]}
    b1 = Bloque(-7.0, 1.5, -1.0, 5.5, 4.0, 7.4, "adobe_terracota")
    masa(g, [b0, b1], puerta_en=None)
    zw = -5.5
    # puerta de vaiven: dos medias hojas abiertas del todo contra las jambas, y el porche
    for s in (-1, 1):
        x = s * 1.12
        g.caja(min(x, x + s * 0.06), max(x, x + s * 0.06), 0.55, 2.0, zw + CANT_E + 0.02, zw + CANT_E + 1.12, "madera")
        for j in range(4):
            y = 0.75 + j * 0.3
            g.caja(min(x - s * 0.02, x), max(x - s * 0.02, x), y, y + 0.08, zw + CANT_E + 0.1, zw + CANT_E + 1.04, "madera_osc")
    g.caja(-1.8, 1.8, 2.6, 2.9, zw - 0.15, zw + 0.06, "madera")
    g.caja(-1.5, 1.5, 0.0, 0.1, zw - 0.5, zw + CANT_E, "piedra_osc")
    g.ancla("puerta", 0.0, 0.0, zw - 0.6, 0)
    for s in (-1, 1):
        g.tubo((s * 3.2, 0.0, zw - 2.6), (s * 3.2, 3.3, zw - 2.6), 0.11, "madera", lados=6)
    g.tubo((-3.6, 3.35, zw - 2.6), (3.6, 3.35, zw - 2.6), 0.1, "madera", lados=6)
    for k in range(7):
        x = -3.0 + k * 1.0
        g.tubo((x, 3.5, zw + 0.1), (x, 3.42, zw - 2.9), 0.075, "madera_clara", lados=5)
    g.hexa([(-3.6, 3.62, zw), (3.6, 3.62, zw), (3.6, 3.48, zw - 3.0), (-3.6, 3.48, zw - 3.0),
            (-3.6, 3.66, zw), (3.6, 3.66, zw), (3.6, 3.52, zw - 3.0), (-3.6, 3.52, zw - 3.0)], "lona_roja")
    g.caja(-3.6, 3.6, 3.15, 3.5, zw - 3.03, zw - 2.99, "lona_roja")
    # ventanas encendidas a los lados de la puerta
    for x in (-4.8, 4.8):
        g.caja(x - 0.8, x + 0.8, 1.1, 2.3, zw - 0.002, zw + 0.25, "luz_calida")
        g.caja(x - 0.85, x + 0.85, 1.1, 2.3, zw - 0.04, zw - 0.002, "madera_osc")
        g.caja(x - 0.75, x + 0.75, 1.15, 2.25, zw - 0.045, zw - 0.002, "luz_calida")
        g.caja(x - 0.04, x + 0.04, 1.15, 2.25, zw - 0.06, zw - 0.04, "madera_osc")
        g.caja(x - 0.75, x + 0.75, 1.68, 1.74, zw - 0.06, zw - 0.04, "madera_osc")
        g.caja(x - 1.0, x + 1.0, 2.3, 2.45, zw - 0.1, zw + 0.05, "madera")
        g.ancla("luz", x, 1.7, zw - 1.0, 1.0, 0.68, 0.38, 7.0)
        g.ancla("vdentro", x, 1.15, zw + CANT_E, 1.5, 2.25)
    # cartel de neon sobre el porche: marco y una copa estilizada
    g.push(0.0, 0.0, zw, 0)
    g.caja(-2.2, 2.2, 3.85, 5.0 - 0.1, -0.12, 0.0, "metal_osc")
    for (x0, x1, y0, y1) in ((-2.1, 2.1, 4.8, 4.86), (-2.1, 2.1, 3.92, 3.98), (-2.1, -2.04, 3.92, 4.86), (2.04, 2.1, 3.92, 4.86)):
        g.caja(x0, x1, y0, y1, -0.16, -0.12, "neon_naranja")
    g.hexa([(-0.45, 4.7, -0.16), (0.45, 4.7, -0.16), (0.45, 4.7, -0.13), (-0.45, 4.7, -0.13),
            (-0.08, 4.35, -0.16), (0.08, 4.35, -0.16), (0.08, 4.35, -0.13), (-0.08, 4.35, -0.13)], "neon_naranja")
    g.caja(-0.04, 0.04, 4.1, 4.35, -0.16, -0.13, "neon_naranja")
    g.caja(-0.3, 0.3, 4.05, 4.1, -0.16, -0.13, "neon_naranja")
    for k, x in enumerate((-1.6, -1.2, 1.2, 1.6)):
        g.caja(x - 0.12, x + 0.12, 4.15, 4.65, -0.16, -0.13, "holo_azul" if k % 2 else "neon_naranja")
    g.pop()
    g.ancla("luz", 0.0, 3.0, zw - 1.5, 1.0, 0.6, 0.3, 9.0)
    # barriles y banco junto a la puerta
    for (x, z) in ((-5.6, zw - 0.8), (-6.3, zw - 1.0), (5.9, zw - 0.9)):
        barril(g, x, z)
    g.caja(2.0, 3.8, 0.42, 0.5, zw - 0.6, zw - 0.2, "madera")
    for x in (2.15, 3.65):
        g.caja(x - 0.06, x + 0.06, 0.0, 0.42, zw - 0.55, zw - 0.25, "madera_osc")
    g.solido(2.0, 3.8, 0.0, 0.5, zw - 0.6, zw - 0.2)
    ramada(g, 2.0, 6.3, -4.8, 4.8, 4.0, "lona_amarilla")
    escalera_mano(g, -6.0, -1.0, 4.0, 7.4)
    return g.objeto("pb_cantina", (14.0, 11.0), 8.0)


def tienda():
    """Tienda de repuestos: un cubo de barro con mostrador abierto a la calle, toldo, mercancia
    colgada, cajas tecnicas y un cartel holografico azul."""
    g = G(41)
    b0 = Bloque(-4.0, 4.0, -3.5, 3.5, 0.0, 3.6, "adobe_terracota")
    # Hueca (la amuebla server/interiores.js): el mostrador da a la calle y a la sala, y la puerta lateral se abre.
    b0.hueco = {"e": TIEN_E, "techo": 0.3, "huecos": [(-2.8, 1.2, 1.05, 2.5), (2.1, 3.1, 0.0, 2.2)]}
    masa(g, [b0], puerta_en=None)
    zw = -3.5
    # hueco del mostrador
    g.caja(-2.9, 1.3, 0.9, 1.05, zw - 0.45, zw + 0.8, "madera")
    g.caja(-2.8, 1.2, 0.0, 0.9, zw - 0.25, zw + 0.7, "madera_osc")
    g.solido(-2.9, 1.3, 0.0, 1.05, zw - 0.45, zw + 0.8)
    g.caja(-3.1, 1.5, 2.5, 2.75, zw - 0.15, zw + 0.06, "madera")
    # mercancia sobre el mostrador
    g.caja(-2.5, -1.9, 1.05, 1.4, zw - 0.35, zw - 0.05, "blanco_tec")
    g.caja(-2.45, -1.95, 1.4, 1.43, zw - 0.3, zw - 0.1, "holo_azul")
    g.cil(-1.3, 1.05, zw - 0.2, 0.14, 0.14, 0.4, "metal", lados=10)
    g.caja(-0.8, 0.0, 1.05, 1.25, zw - 0.4, zw - 0.1, "verde_mil")
    g.p.anillo(*(lambda v: (v[0], v[1], v[2]))(g._v(0.6, 1.25, zw - 0.25)), 0.16, 0.04, g.i("metal_osc"), seg=10, plano="xy")
    # piezas colgadas del dintel
    for k, x in enumerate((-2.4, -1.6, -0.8, 0.0, 0.8)):
        g.tubo((x, 2.5, zw - 0.2), (x, 2.15, zw - 0.2), 0.01, "cuerda", lados=4)
        if k % 2:
            g.cil(x, 1.85, zw - 0.2, 0.1, 0.12, 0.3, "metal", lados=8)
        else:
            g.caja(x - 0.12, x + 0.12, 1.85, 2.15, zw - 0.25, zw - 0.15, "gris_tec")
    # puerta lateral, abierta hacia dentro, con su dintel y su escalon
    g.caja(3.03, 3.09, 0.03, 2.15, zw + TIEN_E + 0.02, zw + TIEN_E + 0.98, "madera_osc")
    for k in range(4):
        zz = zw + TIEN_E + 0.1 + k * 0.25
        g.caja(3.0, 3.03, 0.06, 2.1, zz, zz + 0.05, "madera")
    g.caja(1.8, 3.4, 2.2, 2.42, zw - 0.12, zw + 0.06, "madera")
    g.caja(2.0, 3.2, 0.0, 0.14, zw - 0.45, zw + TIEN_E, "piedra_osc")
    g.ancla("puerta", 2.6, 0.0, zw - 0.6, 0)
    toldo_puerta(g, -0.8, zw, 4.6, 3.1, 2.0, "lona_azul")
    g.ancla("puestero", -0.8, 0.0, zw + 1.15)
    # cartel holo azul en mastil corto sobre el pretil
    g.push(3.0, 4.3, zw + 0.2, 0)
    g.caja(-0.05, 0.05, -0.2, 0.2, -0.05, 0.05, "metal_osc")
    for (x0, x1, y0, y1) in ((-0.45, 0.45, 0.6, 0.68), (-0.45, 0.45, 0.2, 0.28), (-0.45, -0.37, 0.28, 0.6), (0.37, 0.45, 0.28, 0.6)):
        g.caja(x0, x1, y0, y1, -0.04, 0.04, "holo_azul")
    g.caja(-0.15, 0.15, 0.38, 0.5, -0.03, 0.03, "holo_azul")
    g.pop()
    cofre_tec(g, -3.65, zw - 0.9, 0)
    g.ancla("luz", -0.8, 2.2, zw - 1.2, 0.5, 0.8, 1.0, 6.0)
    return g.objeto("pb_tienda", (8.0, 7.0), 5.2)


# ============================================================ por dentro (cantina y tienda)
# Piezas que NO pone el generador: el cliente (LocalPueblo.gd) las cuelga de la cantina o la tienda
# con la misma transformacion y solo se dibujan de cerca. Mismo marco que su pieza: la puerta en -Z.
# Anclas de dentro:
#   sala        dos esquinas opuestas de la sala [x, y, z] (para saber si el piloto esta dentro)
#   luz         OmniLight de la sala: [x, y, z, r, g, b, alcance]
#   traga       sitio de una tragaperras «Orbital 5» (la monta el cliente), su frente a +Z: [x, y, z]
#   tele        la pantalla de las carreras: [x, y, z, ancho, alto] (mira a -Z)
#   barra       los dos extremos del sitio del cliente en la barra: [x, y, z]
#   camarero    [x, y, z, lado] / parroquiano [x, y, z, lado]  (lado: cuartos de vuelta; 0 mira a -Z)
#   mostrador   donde se le habla al chatarrero: [x, y, z]


def suelo_baldosas(g, x0, x1, z0, z1, paso, k1="piedra", k2="piedra_osc"):
    """Losa de barro cocido: baldosas de dos tonos con la junta oscura."""
    g.caja(x0, x1, 0.0, 0.05, z0, z1, "madera_osc")
    nx = max(1, int(round((x1 - x0) / paso)))
    nz = max(1, int(round((z1 - z0) / paso)))
    px, pz = (x1 - x0) / nx, (z1 - z0) / nz
    for i in range(nx):
        for j in range(nz):
            k = k1 if (i + j) % 2 == 0 else k2
            g.caja(x0 + i * px + 0.025, x0 + (i + 1) * px - 0.025, 0.05, 0.075, z0 + j * pz + 0.025, z0 + (j + 1) * pz - 0.025, k)
    g.solido(x0, x1, -0.3, 0.075, z0, z1)


def farol_colgado(g, x, z, ytecho, y, k="luz_calida"):
    """Farol de hierro colgado de una cadena (con su ancla de luz)."""
    g.tubo((x, ytecho, z), (x, y + 0.42, z), 0.012, "metal_osc", lados=4)
    g.prisma(x - 0.2, x + 0.2, z - 0.2, z + 0.2, y + 0.36, y + 0.48, "metal_osc", dentro=0.13)
    g.caja(x - 0.15, x + 0.15, y, y + 0.36, z - 0.15, z + 0.15, "metal_osc")
    g.caja(x - 0.13, x + 0.13, y + 0.03, y + 0.33, z - 0.155, z + 0.155, k)
    g.caja(x - 0.155, x + 0.155, y + 0.03, y + 0.33, z - 0.13, z + 0.13, k)
    g.ancla("luz", x, y - 0.1, z, 1.0, 0.7, 0.4, 7.5)


def taburete(g, x, z, alto=0.75, r=0.2):
    g.cil(x, 0.07, z, 0.16, 0.16, 0.04, "metal_osc", lados=8)
    g.cil(x, 0.07, z, 0.035, 0.035, alto - 0.07, "metal_osc", lados=6)
    g.cil(x, alto * 0.45, z, r * 0.8, r * 0.8, 0.025, "metal_osc", lados=8)
    g.cil(x, alto, z, r, r, 0.07, "lona_roja" if g.azar.random() < 0.5 else "madera", lados=10)


def mesa_redonda(g, x, z, r=0.55):
    g.cil(x, 0.075, z, 0.28, 0.2, 0.06, "madera_osc", lados=10)
    g.cil(x, 0.075, z, 0.06, 0.06, 0.68, "madera_osc", lados=8)
    g.cil(x, 0.74, z, r, r, 0.05, "madera", lados=14)
    g.solido(x - r * 0.75, x + r * 0.75, 0.0, 0.8, z - r * 0.75, z + r * 0.75)
    a = g.azar
    # vasos y una jarra
    for _ in range(a.randint(1, 3)):
        ang = a.uniform(0, 6.28)
        g.cil(x + math.cos(ang) * r * 0.5, 0.79, z + math.sin(ang) * r * 0.5, 0.04, 0.045, 0.11,
              a.choice(("fruta_a", "blanco_tec", "barro_cocido")), lados=6)
    for j in range(3):
        ang = j * 2.094 + a.uniform(-0.3, 0.3)
        taburete(g, x + math.cos(ang) * (r + 0.42), z + math.sin(ang) * (r + 0.42), alto=0.48, r=0.19)


def botellas(g, x0, x1, y, z, prof=0.22):
    a = g.azar
    x = x0 + 0.05
    while x < x1 - 0.06:
        r = a.uniform(0.035, 0.05)
        h = a.uniform(0.22, 0.34)
        k = a.choice(("hoja", "fruta_a", "barro_cocido", "blanco_tec", "lona_azul", "fruta_r"))
        zz = z + a.uniform(-prof * 0.25, prof * 0.25)
        g.cil(x, y, zz, r, r, h * 0.7, k, lados=6)
        g.cil(x, y + h * 0.7, zz, r, r * 0.4, h * 0.18, k, lados=6)
        g.cil(x, y + h * 0.88, zz, r * 0.38, r * 0.38, h * 0.12, k, lados=5)
        x += r * 2 + a.uniform(0.02, 0.07)


def tapiz(g, x, y, zw, w, h, k1, k2):
    """Tapiz colgado de una vara (en un marco de fachada: la pared es z = zw y mira a -Z)."""
    g.tubo((x - w / 2 - 0.12, y + 0.05, zw - 0.06), (x + w / 2 + 0.12, y + 0.05, zw - 0.06), 0.025, "madera_osc", lados=5)
    g.caja(x - w / 2, x + w / 2, y - h, y, zw - 0.05, zw - 0.03, k1)
    for f in (0.2, 0.5, 0.8):
        g.caja(x - w / 2 + 0.01, x + w / 2 - 0.01, y - h * f - 0.05, y - h * f + 0.05, zw - 0.056, zw - 0.05, k2)
    g.caja(x - 0.12, x + 0.12, y - h * 0.5 - 0.12, y - h * 0.5 + 0.12, zw - 0.06, zw - 0.056, "lona_crema")


def ventana_dentro(g, x, y0, y1, zw, w):
    """La cara de dentro de una ventana de cristal esmerilado (de dia parece que entra el sol)."""
    g.caja(x - w / 2 - 0.08, x + w / 2 + 0.08, y0 - 0.08, y1 + 0.08, zw - 0.04, zw + 0.002, "madera_osc")
    g.caja(x - w / 2, x + w / 2, y0, y1, zw - 0.05, zw - 0.002, "luz_calida")
    g.caja(x - 0.03, x + 0.03, y0, y1, zw - 0.07, zw - 0.04, "madera_osc")
    g.caja(x - w / 2, x + w / 2, (y0 + y1) / 2 - 0.03, (y0 + y1) / 2 + 0.03, zw - 0.07, zw - 0.04, "madera_osc")
    g.caja(x - w / 2 - 0.12, x + w / 2 + 0.12, y0 - 0.14, y0 - 0.06, zw - 0.16, zw, "madera")


def vigas_techo(g, x0, x1, z0, z1, y, paso=1.15, r=0.12):
    """Rollizos de lado a lado bajo el forjado y el entablado claro entre ellos."""
    n = max(2, int((z1 - z0) / paso))
    for j in range(n):
        z = z0 + (j + 0.5) * (z1 - z0) / n + g.azar.uniform(-0.05, 0.05)
        g.tubo((x0, y - r, z), (x1, y - r + g.azar.uniform(-0.03, 0.03), z), r, "madera", lados=7)
    g.caja(x0, x1, y - 0.03, y, z0, z1, "madera_clara")


# ============================================================ mas cantinas y tiendas (variantes)
# El generador elige, por la semilla del pueblo, una de cada (server/pueblos.js, VARIANTES). Todas son
# huecas (Bloque.hueco): lo de dentro lo pone server/interiores.js con el kit pbi_ (blender_pueblo_interior_kit.py).
# Anclas que usa el generador de interiores: sala, abertura, puerta, vdentro [x, y0, z, ancho, y1] (ventana
# que por dentro lleva cristal esmerilado) y puestero (el chatarrero, si atiende por un mostrador a la calle).


def arco_placa(g, xa, xb, ys, yt, z0, z1, k, flecha=None, n=10):
    """Enjuta de un arco: el rectangulo (xa..xb, ys..yt) menos el arco (de medio punto, o rebajado si no
    cabe) que arranca en ys. Hecha de tramos de cuatro lados (un poligono concavo se triangulaba mal y
    tapaba el hueco). De z0 a z1, en el marco actual."""
    r = (xb - xa) / 2
    f = min(r if flecha is None else flecha, yt - ys - 0.12)
    cx = (xa + xb) / 2
    pts = [(cx - math.cos(math.pi * j / n) * r, ys + math.sin(math.pi * j / n) * f) for j in range(n + 1)]
    for (x0, y0), (x1, y1) in zip(pts[:-1], pts[1:]):
        g.hexa([(x0, y0, z0), (x1, y1, z0), (x1, y1, z1), (x0, y0, z1),
                (x0, yt, z0), (x1, yt, z0), (x1, yt, z1), (x0, yt, z1)], k)


def soportal(g, xs, zw, prof, alto, ac, k_viga="madera"):
    """Soportal de arcos delante de una fachada (marco: fachada en z = zw mirando a -Z). `xs`: x de los
    pilares. Pilares de barro, arcos de medio punto, una cubierta plana con su pretil y vigas que asoman."""
    zf = zw - prof
    for x in xs:
        g.prisma(x - 0.32, x + 0.32, zf - 0.32, zf + 0.32, 0.0, alto, ac, dentro=0.04)
        g.solido(x - 0.32, x + 0.32, 0.0, alto, zf - 0.32, zf + 0.32)
        g.caja(x - 0.4, x + 0.4, 0.0, 0.25, zf - 0.4, zf + 0.4, "piedra_osc")
    arr = alto - 1.05
    for a, b in zip(xs[:-1], xs[1:]):
        arco_placa(g, a + 0.32, b - 0.32, arr, alto, zf - 0.32, zf + 0.32, ac)
    x0, x1 = xs[0] - 0.32, xs[-1] + 0.32
    g.caja(x0, x1, alto, alto + 0.35, zf - 0.32, zw, ac)
    g.prisma(x0, x1, zf - 0.32, zf, alto + 0.35, alto + 0.85, ac, dentro=0.03)
    g.caja(x0 + 0.05, x1 - 0.05, alto - 0.04, alto, zf + 0.3, zw - 0.05, "madera_clara")
    n = int((x1 - x0) / 1.0)
    for j in range(n):
        x = x0 + (j + 0.5) * (x1 - x0) / n
        g.tubo((x, alto - 0.12, zw), (x, alto - 0.12, zf - 0.45), 0.09, k_viga, lados=6)
    g.solido(x0, x1, alto, alto + 0.85, zf - 0.32, zw)


def reja(g, x, y0, y1, zw, w):
    """Reja de hierro delante de una ventana."""
    n = max(3, int(w / 0.14))
    for j in range(n + 1):
        xx = x - w / 2 + j * w / n
        g.caja(xx - 0.012, xx + 0.012, y0, y1, zw - 0.09, zw - 0.065, "metal_osc")
    for yy in (y0 + 0.05, (y0 + y1) / 2, y1 - 0.05):
        g.caja(x - w / 2 - 0.03, x + w / 2 + 0.03, yy - 0.015, yy + 0.015, zw - 0.1, zw - 0.06, "metal_osc")


def ventana_luz(g, x, y0, y1, zw, w, e, con_reja=False):
    """Ventana de cristal esmerilado encendida (como las de la cantina) y su ancla vdentro."""
    g.caja(x - w / 2, x + w / 2, y0, y1, zw - 0.002, zw + 0.25, "luz_calida")
    g.caja(x - w / 2 - 0.05, x + w / 2 + 0.05, y0 - 0.05, y1 + 0.05, zw - 0.04, zw - 0.002, "madera_osc")
    g.caja(x - w / 2, x + w / 2, y0, y1, zw - 0.045, zw - 0.002, "luz_calida")
    g.caja(x - 0.035, x + 0.035, y0, y1, zw - 0.06, zw - 0.04, "madera_osc")
    g.caja(x - w / 2, x + w / 2, (y0 + y1) / 2 - 0.03, (y0 + y1) / 2 + 0.03, zw - 0.06, zw - 0.04, "madera_osc")
    g.caja(x - w / 2 - 0.25, x + w / 2 + 0.25, y1 + 0.05, y1 + 0.2, zw - 0.1, zw + 0.05, "madera")
    g.caja(x - w / 2 - 0.08, x + w / 2 + 0.08, y0 - 0.12, y0 - 0.05, zw - 0.12, zw + 0.02, "madera_osc")
    if con_reja:
        reja(g, x, y0, y1, zw, w)
    g.ancla("vdentro", x, y0, zw + e, w, y1)
    g.ancla("luz", x, (y0 + y1) / 2, zw - 0.9, 1.0, 0.68, 0.38, 6.0)


def cartel_neon(g, x, y, zw, w, h, k="neon_naranja", copa=True):
    """Cartel de neon: marco oscuro, borde encendido y una copa o una botella."""
    g.push(x, 0.0, zw, 0)
    g.caja(-w / 2, w / 2, y, y + h, -0.12, 0.0, "metal_osc")
    for (x0, x1, y0, y1) in ((-w / 2 + 0.1, w / 2 - 0.1, y + h - 0.16, y + h - 0.1), (-w / 2 + 0.1, w / 2 - 0.1, y + 0.1, y + 0.16),
                             (-w / 2 + 0.1, -w / 2 + 0.16, y + 0.1, y + h - 0.1), (w / 2 - 0.16, w / 2 - 0.1, y + 0.1, y + h - 0.1)):
        g.caja(x0, x1, y0, y1, -0.16, -0.12, k)
    cy = y + h / 2
    if copa:
        g.hexa([(-0.4, cy + 0.32, -0.16), (0.4, cy + 0.32, -0.16), (0.4, cy + 0.32, -0.13), (-0.4, cy + 0.32, -0.13),
                (-0.07, cy, -0.16), (0.07, cy, -0.16), (0.07, cy, -0.13), (-0.07, cy, -0.13)], k)
        g.caja(-0.035, 0.035, cy - 0.22, cy, -0.16, -0.13, k)
        g.caja(-0.25, 0.25, cy - 0.27, cy - 0.22, -0.16, -0.13, k)
    else:
        g.caja(-0.12, 0.12, cy - 0.3, cy + 0.1, -0.16, -0.13, k)
        g.caja(-0.05, 0.05, cy + 0.1, cy + 0.32, -0.16, -0.13, k)
    g.pop()


def cantina_b():
    """Cantina cuadrada de barro ocre con soportal de tres arcos, ventanas con reja, una torreta encalada
    con cupula en la azotea y un sombrajo."""
    g = G(61)
    e = CANT_E
    b0 = Bloque(-6.0, 6.0, -6.0, 6.0, 0.0, 4.2, "adobe_ocre")
    b0.hueco = {"e": e, "techo": 0.35, "huecos": [(-1.2, 1.2, 0.0, 2.7)], "reserva": [(-4.3, -2.5, 1.0, 2.5), (2.5, 4.3, 1.0, 2.5)]}
    b1 = Bloque(-6.0, -2.0, 2.0, 6.0, 4.2, 7.0, "adobe_blanco")
    masa(g, [b0, b1], puerta_en=None)
    zw = -6.0
    g.caja(-1.6, 1.6, 2.7, 2.95, zw - 0.15, zw + 0.06, "madera")
    g.caja(-1.5, 1.5, 0.0, 0.1, zw - 0.6, zw + e, "piedra_osc")
    g.ancla("puerta", 0.0, 0.0, zw - 0.6, 0)
    for x in (-3.4, 3.4):
        ventana_luz(g, x, 1.2, 2.3, zw, 1.2, e, con_reja=True)
    soportal(g, [-5.4, -1.8, 1.8, 5.4], zw, 2.6, 3.3, "adobe_ocre")
    cartel_neon(g, 0.0, 3.9, zw - 2.6 - 0.33, 3.0, 1.0, "neon_naranja", copa=True)
    g.ancla("luz", 0.0, 2.6, zw - 1.4, 1.0, 0.6, 0.3, 9.0)
    # cupula sobre la torreta
    g.cil(-4.0, 7.0, 4.0, 1.45, 1.45, 0.25, "adobe_blanco", lados=16)
    g.esfera(-4.0, 7.25, 4.0, 1.4, "adobe_blanco", lados=16, anillos=6, achat=0.7)
    g.cil(-4.0, 8.2, 4.0, 0.06, 0.03, 0.7, "metal_osc", lados=5)
    ramada(g, 0.0, 5.3, -5.3, 1.0, 4.2, "lona_roja")
    for (x, z) in ((-5.6, zw - 3.4), (5.7, zw - 3.3)):
        barril(g, x, z)
    # escalera de mano por FUERA, contra la pared del fondo (la sala es hueca)
    g.push(0.0, 0.0, 0.0, 2)
    escalera_mano(g, -4.5, -6.0, 0.0, 4.2)
    g.pop()
    return g.objeto("pb_cantina_b", (12.0, 12.0), 8.9)


def cantina_c():
    """Cantina alargada de barro rojo: puerta a un lado, pergola de madera con lona por delante, tres
    ventanas encendidas y un cuerpo alto encalado en la otra punta."""
    g = G(71)
    e = CANT_E
    b0 = Bloque(-8.5, 8.5, -4.5, 4.5, 0.0, 3.9, "adobe_terracota")
    b0.hueco = {"e": e, "techo": 0.35, "huecos": [(-5.7, -3.3, 0.0, 2.6)],
                "reserva": [(-1.3, 1.3, 1.1, 2.3), (2.4, 4.6, 1.1, 2.3), (5.9, 8.1, 1.1, 2.3)]}
    b1 = Bloque(2.5, 8.5, -1.0, 4.5, 3.9, 7.2, "adobe_blanco")
    masa(g, [b0, b1], puerta_en=None)
    zw = -4.5
    g.caja(-6.1, -2.9, 2.6, 2.85, zw - 0.15, zw + 0.06, "madera")
    g.caja(-5.9, -3.1, 0.0, 0.1, zw - 0.6, zw + e, "piedra_osc")
    g.ancla("puerta", -4.5, 0.0, zw - 0.6, 0)
    # media puerta de vaiven abierta contra la jamba
    g.caja(-5.66, -5.6, 0.55, 2.0, zw + e + 0.02, zw + e + 1.1, "madera")
    for x in (0.0, 3.5, 7.0):
        ventana_luz(g, x, 1.1, 2.2, zw, 1.4, e)
    # pergola: postes, largueros y lona a tiras
    for x in (-8.0, -4.0, 0.0, 4.0):
        g.tubo((x, 0.0, zw - 2.4), (x, 3.1, zw - 2.4), 0.1, "madera", lados=6)
        g.solido(x - 0.12, x + 0.12, 0.0, 3.1, zw - 2.52, zw - 2.28)
    g.tubo((-8.3, 3.1, zw - 2.4), (4.3, 3.1, zw - 2.4), 0.1, "madera", lados=6)
    for j in range(13):
        x = -8.0 + j * 1.0
        g.tubo((x, 3.25, zw + 0.05), (x, 3.12, zw - 2.6), 0.06, "madera_clara", lados=5)
    for j, k in enumerate(("lona_crema", "lona_roja", "lona_crema", "lona_roja", "lona_crema", "lona_roja")):
        x0 = -8.2 + j * 2.1
        g.hexa([(x0, 3.33, zw), (x0 + 2.1, 3.33, zw), (x0 + 2.1, 3.2, zw - 2.6), (x0, 3.2, zw - 2.6),
                (x0, 3.37, zw), (x0 + 2.1, 3.37, zw), (x0 + 2.1, 3.24, zw - 2.6), (x0, 3.24, zw - 2.6)], k)
    cartel_neon(g, -4.5, 3.2, zw, 2.6, 0.62, "holo_azul", copa=False)
    g.ancla("luz", -4.5, 2.6, zw - 1.4, 1.0, 0.6, 0.3, 9.0)
    for x in (-7.3, -1.8):
        g.caja(x - 0.9, x + 0.9, 0.42, 0.5, zw - 0.6, zw - 0.2, "madera")
        g.caja(x - 0.8, x - 0.7, 0.0, 0.42, zw - 0.55, zw - 0.25, "madera_osc")
        g.caja(x + 0.7, x + 0.8, 0.0, 0.42, zw - 0.55, zw - 0.25, "madera_osc")
        g.solido(x - 0.9, x + 0.9, 0.0, 0.5, zw - 0.6, zw - 0.2)
    barril(g, 1.8, zw - 0.6)
    barril(g, 8.0, zw - 0.7)
    tela_colgada(g, 5.5, 7.7, -1.0, 1.2, 1.6, "lona_azul")
    return g.objeto("pb_cantina_c", (17.0, 9.0), 7.8)


def tienda_b():
    """Tienda honda de barro encalado: puerta en medio con su hoja abierta, dos ventanucos, toldo
    sobre la puerta, cajas apiladas y un cartel holografico en mastil."""
    g = G(81)
    e = TIEN_E
    b0 = Bloque(-3.5, 3.5, -4.5, 4.5, 0.0, 3.6, "adobe_blanco")
    b0.hueco = {"e": e, "techo": 0.3, "huecos": [(-0.6, 0.6, 0.0, 2.25)], "reserva": [(-2.8, -1.6, 1.2, 2.2), (1.6, 2.8, 1.2, 2.2)]}
    masa(g, [b0], puerta_en=None)
    zw = -4.5
    g.caja(0.56, 0.62, 0.03, 2.2, zw + e + 0.02, zw + e + 1.1, "madera_osc")
    g.caja(-1.0, 1.0, 2.25, 2.45, zw - 0.12, zw + 0.06, "madera")
    g.caja(-0.8, 0.8, 0.0, 0.12, zw - 0.45, zw + e, "piedra_osc")
    g.ancla("puerta", 0.0, 0.0, zw - 0.6, 0)
    for x in (-2.2, 2.2):
        ventana_luz(g, x, 1.2, 2.1, zw, 0.9, e, con_reja=True)
    toldo_puerta(g, 0.0, zw, 2.6, 3.0, 1.5, "lona_verde")
    caja_madera(g, -2.6, zw - 0.7, l=0.8)
    caja_madera(g, -2.6, zw - 0.7, y=0.8, l=0.55, giro=1)
    cofre_tec(g, 2.5, zw - 0.8, 0, luz="holo_verde")
    g.push(-2.4, 3.6, -2.5, 0)
    g.caja(-0.05, 0.05, 0.0, 1.0, -0.05, 0.05, "metal_osc")
    for (x0, x1, y0, y1) in ((-0.5, 0.5, 1.3, 1.38), (-0.5, 0.5, 0.9, 0.98), (-0.5, -0.42, 0.98, 1.3), (0.42, 0.5, 0.98, 1.3)):
        g.caja(x0, x1, y0, y1, -0.04, 0.04, "holo_verde")
    g.caja(-0.18, 0.18, 1.08, 1.2, -0.03, 0.03, "holo_verde")
    g.pop()
    return g.objeto("pb_tienda_b", (7.0, 9.0), 5.0)


def tienda_c():
    """Tienda ancha de barro ocre: un escaparate grande que es mostrador a la calle, con toldo a rayas
    y el chatarrero detras, y la puerta al lado."""
    g = G(91)
    e = TIEN_E
    b0 = Bloque(-5.0, 5.0, -3.5, 3.5, 0.0, 3.7, "adobe_ocre")
    b0.hueco = {"e": e, "techo": 0.3, "huecos": [(-4.0, 0.6, 1.0, 2.55), (2.0, 3.2, 0.0, 2.2)]}
    masa(g, [b0], puerta_en=None)
    zw = -3.5
    # el mostrador que da a la calle
    g.caja(-4.1, 0.7, 0.88, 1.03, zw - 0.45, zw + 0.8, "madera")
    g.caja(-4.0, 0.6, 0.0, 0.88, zw - 0.25, zw + 0.7, "madera_osc")
    for x in (-3.4, -2.2, -1.0, 0.2):
        g.caja(x - 0.3, x + 0.3, 0.2, 0.7, zw - 0.27, zw - 0.25, "madera")
    g.solido(-4.1, 0.7, 0.0, 1.03, zw - 0.45, zw + 0.8)
    for x in (-3.4, -1.7):
        g.caja(x - 0.25, x + 0.25, 1.03, 1.3, zw - 0.3, zw + 0.1, "naranja_tec" if x < -2 else "verde_mil")
    g.cil(-0.4, 1.03, zw - 0.15, 0.15, 0.15, 0.35, "metal", lados=10)
    g.ancla("puestero", -1.7, 0.0, zw + 1.15)
    # toldo a rayas sobre el escaparate
    for j in range(6):
        x0 = -4.4 + j * 0.9
        k = "lona_amarilla" if j % 2 == 0 else "lona_crema"
        g.hexa([(x0, 3.0, zw - 0.05), (x0 + 0.9, 3.0, zw - 0.05), (x0 + 0.9, 2.45, zw - 1.8), (x0, 2.45, zw - 1.8),
                (x0, 3.04, zw - 0.05), (x0 + 0.9, 3.04, zw - 0.05), (x0 + 0.9, 2.49, zw - 1.8), (x0, 2.49, zw - 1.8)], k)
        g.caja(x0, x0 + 0.9, 2.2, 2.47, zw - 1.83, zw - 1.8, k)
    for x in (-4.3, 0.8):
        g.tubo((x, 0.0, zw - 1.78), (x, 2.5, zw - 1.78), 0.05, "madera", lados=5)
    # puerta
    g.caja(3.13, 3.19, 0.03, 2.15, zw + e + 0.02, zw + e + 0.98, "madera_osc")
    g.caja(1.8, 3.4, 2.2, 2.42, zw - 0.12, zw + 0.06, "madera")
    g.caja(2.0, 3.2, 0.0, 0.14, zw - 0.45, zw + e, "piedra_osc")
    g.ancla("puerta", 2.6, 0.0, zw - 0.6, 0)
    farol_pared(g, 3.8, 2.2, zw)
    barril(g, 4.4, zw - 0.6, k="oxido")
    g.ancla("luz", -1.7, 2.2, zw - 1.2, 0.5, 0.8, 1.0, 6.0)
    return g.objeto("pb_tienda_c", (10.0, 7.0), 5.2)


def arco():
    """Arco de entrada al pueblo (lamina 5): dos machones de barro rojo, dintel grueso, vigas que
    asoman, tirantes de madera, cables colgando y desconchones. Hueco de 7 x 5,6."""
    g = G(51)
    a = g.azar
    for s in (-1, 1):
        x0, x1 = (s * 3.6, s * 5.6) if s > 0 else (s * 5.6, s * 3.6)
        g.prisma(x0, x1, -1.2, 1.2, 0.0, 7.4, "adobe_terracota", d4=(0.1, 0.1, 0.08, 0.08))
        g.solido(x0, x1, 0.0, 7.4, -1.2, 1.2)
        for lado in (0, 2):
            g.push((x0 + x1) / 2, 0, 0, lado)
            for _ in range(3):
                desconchon(g, a.uniform(-0.7, 0.7), a.uniform(0.6, 6.0), a.uniform(0.2, 0.45), -1.2 + 0.05, "desconchon_t")
            g.pop()
        # tirantes de madera en el intrados
        g.tubo((s * 3.55, 0.0, -0.9), (s * 3.55, 5.6, -0.9), 0.13, "madera", lados=6)
        g.tubo((s * 3.55, 0.0, 0.9), (s * 3.55, 5.6, 0.9), 0.13, "madera", lados=6)
        g.tubo((s * 3.5, 4.4, -0.9), (s * 2.6, 5.55, -0.9), 0.09, "madera_osc", lados=5)
        g.tubo((s * 3.5, 4.4, 0.9), (s * 2.6, 5.55, 0.9), 0.09, "madera_osc", lados=5)
    # dintel
    g.prisma(-3.6, 3.6, -1.2, 1.2, 5.6, 7.4, "adobe_terracota", dentro=0.06)
    g.solido(-3.6, 3.6, 5.6, 7.4, -1.2, 1.2)
    g.tubo((-3.8, 5.6, -0.9), (3.8, 5.6, -0.9), 0.13, "madera", lados=6)
    g.tubo((-3.8, 5.6, 0.9), (3.8, 5.6, 0.9), 0.13, "madera", lados=6)
    for k in range(8):
        x = -5.0 + k * 10.0 / 7
        g.tubo((x, 7.1, -1.7), (x, 7.1, 1.7), 0.11, "madera", lados=6)
    # cables que cuelgan del dintel (catenarias torcidas)
    for k in range(5):
        x0 = a.uniform(-3.3, -1.0)
        x1 = a.uniform(0.5, 3.3)
        z = a.uniform(-1.3, -1.1)
        caida = a.uniform(0.4, 1.2)
        pts = []
        for j in range(9):
            f = j / 8
            pts.append((x0 + (x1 - x0) * f, 5.5 - caida * 4 * f * (1 - f), z))
        for j in range(8):
            g.tubo(pts[j], pts[j + 1], 0.025, "goma", lados=4)
    return g.objeto("pb_arco", (11.2, 2.4), 7.5)


# ============================================================ atrezzo: helpers que se usan dentro de otras piezas

def barril(g, x, z, y=0.0, h=1.0, r=0.36, k="madera_clara", solido=True):
    """Barril de duelas con dos aros de hierro y tapa oscura."""
    g.cil(x, y, z, r * 0.9, r, h * 0.5, k, lados=12)
    g.cil(x, y + h * 0.5, z, r, r * 0.9, h * 0.5, k, lados=12)
    for yy in (0.15, 0.85):
        rr = r * (0.93 if yy < 0.5 else 0.93)
        g.cil(x, y + h * yy - 0.03, z, rr + 0.02, rr + 0.02, 0.06, "metal_osc", lados=12)
    g.cil(x, y + h, z, r * 0.86, r * 0.86, 0.02, "madera_osc", lados=12)
    if solido:
        g.solido(x - r, x + r, y, y + h, z - r, z + r)


def caja_madera(g, x, z, y=0.0, l=1.0, giro=0, k="madera_clara", solido=True):
    """Caja de madera con marco oscuro y aspa en las caras (como las de las laminas)."""
    s = l / 2
    g.push(x, y, z, giro)
    g.caja(-s, s, 0.0, l, -s, s, k)
    m = l * 0.09
    for lado in range(4):
        g.push(0, 0, 0, lado)
        zw = -s - 0.015
        g.caja(-s, s, 0.0, m, zw, zw + 0.02, "madera")
        g.caja(-s, s, l - m, l, zw, zw + 0.02, "madera")
        g.caja(-s, -s + m, 0.0, l, zw, zw + 0.02, "madera")
        g.caja(s - m, s, 0.0, l, zw, zw + 0.02, "madera")
        # aspa
        d = math.hypot(l - 2 * m, l - 2 * m)
        g.hexa([(-s + m, m, zw), (-s + m + m, m, zw), (-s + m + m, m, zw + 0.02), (-s + m, m, zw + 0.02),
                (s - m - m, l - m, zw), (s - m, l - m, zw), (s - m, l - m, zw + 0.02), (s - m - m, l - m, zw + 0.02)], "madera")
        g.pop()
    g.caja(-s, s, l, l + 0.015, -s, -s + m, "madera")
    g.caja(-s, s, l, l + 0.015, s - m, s, "madera")
    g.pop()
    if solido:
        g.solido(x - s, x + s, y, y + l, z - s, z + s)


def cofre_tec(g, x, z, giro=0, y=0.0, k="blanco_tec", luz="holo_azul"):
    """Cofre tecnico blanco/gris con tapa redondeada y franja de luz (lamina 10)."""
    g.push(x, y, z, giro)
    g.caja(-0.55, 0.55, 0.0, 0.08, -0.38, 0.38, "metal_osc")
    g.caja(-0.52, 0.52, 0.08, 0.62, -0.35, 0.35, k)
    g.prisma(-0.52, 0.52, -0.35, 0.35, 0.62, 0.78, k, dentro=0.08)
    g.caja(-0.4, 0.4, 0.4, 0.46, -0.365, -0.35, luz)
    for s in (-1, 1):
        g.caja(s * 0.52 - 0.02, s * 0.52 + 0.02, 0.25, 0.5, -0.12, 0.12, "metal_osc")
    g.caja(-0.55, 0.55, 0.6, 0.64, -0.37, 0.37, "gris_tec")
    g.pop()
    g.solido(x - 0.55, x + 0.55, y, y + 0.78, z - 0.4, z + 0.4)


def tinaja(g, x, z, y=0.0, h=0.6, r=0.22, k="barro_cocido"):
    g.cil(x, y, z, r * 0.6, r, h * 0.45, k, lados=10)
    g.cil(x, y + h * 0.45, z, r, r * 0.55, h * 0.4, k, lados=10)
    g.cil(x, y + h * 0.85, z, r * 0.45, r * 0.55, h * 0.15, k, lados=10)


def fruta_monton(g, x, z, y, w, d, k):
    a = g.azar
    for _ in range(int(w * d * 40)):
        g.esfera(x + a.uniform(-w / 2, w / 2), y + a.uniform(0.0, 0.08), z + a.uniform(-d / 2, d / 2), a.uniform(0.06, 0.09), k,
                 lados=6, anillos=4)


# ============================================================ puestos de mercado

COLORES_PUESTO = ["roja", "azul", "amarilla", "naranja"]


def puesto(forma, color):
    """Puesto de mercado de 3 x 2: mesa de tablones con mantel, toldo de lona sobre cuatro palos
    (inclinado, a dos aguas o con faldon), mercancia segun la forma (a: tinajas y telas; b:
    chatarra y piezas; c: fruta y sacos), cajas debajo y un taburete. El puestero, detras."""
    g = G(61 + COLORES_PUESTO.index(color) * 7 + ord(forma))
    a = g.azar
    k = "lona_" + color
    # mesa
    g.caja(-1.4, 1.4, 0.82, 0.9, -0.55, 0.55, "madera_clara")
    for (x, z) in ((-1.3, -0.45), (1.3, -0.45), (-1.3, 0.45), (1.3, 0.45)):
        g.caja(x - 0.05, x + 0.05, 0.0, 0.82, z - 0.05, z + 0.05, "madera")
    g.caja(-1.35, 1.35, 0.3, 0.36, -0.5, 0.5, "madera")
    g.solido(-1.4, 1.4, 0.0, 0.9, -0.55, 0.55)
    # mantel que cuelga por delante
    g.caja(-1.42, 1.42, 0.9, 0.92, -0.58, 0.56, "lona_crema" if forma != "b" else "lona_parda")
    g.caja(-1.42, 1.42, 0.5, 0.92, -0.6, -0.58, "lona_crema" if forma != "b" else "lona_parda")
    # palos y toldo
    alto_d, alto_t = (2.35, 2.75) if forma != "b" else (2.5, 2.5)
    for (x, z, h) in ((-1.5, -0.95, alto_d), (1.5, -0.95, alto_d), (-1.5, 0.95, alto_t), (1.5, 0.95, alto_t)):
        g.tubo((x, 0.0, z), (x, h, z), 0.045, "madera", lados=5)
    if forma == "b":
        # a dos aguas
        for s in (-1, 1):
            g.hexa([(-1.65, 2.5, s * 1.1), (1.65, 2.5, s * 1.1), (1.65, 2.95, 0.0), (-1.65, 2.95, 0.0),
                    (-1.65, 2.54, s * 1.1), (1.65, 2.54, s * 1.1), (1.65, 2.99, 0.0), (-1.65, 2.99, 0.0)], k)
        g.tubo((-1.6, 2.97, 0.0), (1.6, 2.97, 0.0), 0.04, "madera", lados=5)
    else:
        g.hexa([(-1.7, 2.75, 1.05), (1.7, 2.75, 1.05), (1.7, 2.3, -1.15), (-1.7, 2.3, -1.15),
                (-1.7, 2.79, 1.05), (1.7, 2.79, 1.05), (1.7, 2.34, -1.15), (-1.7, 2.34, -1.15)], k)
        # faldon festoneado
        for j in range(6):
            x0 = -1.7 + j * 3.4 / 6
            g.poligono_v = None
            g.hexa([(x0, 2.3, -1.15), (x0 + 3.4 / 6, 2.3, -1.15), (x0 + 3.4 / 6, 2.3, -1.12), (x0, 2.3, -1.12),
                    (x0 + 0.02, 2.02, -1.17), (x0 + 3.4 / 6 - 0.02, 2.02, -1.17), (x0 + 3.4 / 6 - 0.02, 2.02, -1.14), (x0 + 0.02, 2.02, -1.14)], k)
        if forma == "c":
            # una tira de lona de otro color
            g.caja(-1.7, 1.7, 2.33, 2.36, -0.6, -0.35, "lona_crema")
    # mercancia
    if forma == "a":
        for j in range(5):
            tinaja(g, -1.1 + j * 0.45, -0.15 + a.uniform(-0.15, 0.15), 0.92, a.uniform(0.35, 0.6), a.uniform(0.13, 0.2),
                   a.choice(("barro_cocido", "adobe_terracota", "verde_mil")))
        for j in range(3):
            g.caja(0.6 + j * 0.0, 1.25, 0.92 + j * 0.09, 1.0 + j * 0.09, 0.05, 0.45,
                   a.choice(("lona_roja", "lona_azul", "lona_verde", "lona_rosa", "lona_amarilla")))
        tinaja(g, -1.9, -0.6, 0.0, 0.8, 0.28)
        tinaja(g, 1.9, -0.4, 0.0, 0.7, 0.24, "verde_mil")
    elif forma == "b":
        for j in range(6):
            x = -1.15 + j * 0.45
            t = a.random()
            if t < 0.33:
                g.p.anillo(*g._v(x, 0.95, a.uniform(-0.3, 0.2)), a.uniform(0.1, 0.17), 0.035, g.i("metal"), seg=10, plano="xy")
            elif t < 0.66:
                g.tubo((x - 0.15, 0.97, -0.3), (x + 0.12, 0.97, 0.25), 0.05, a.choice(("tubo", "oxido", "metal")), lados=6)
            else:
                g.caja(x - 0.15, x + 0.15, 0.92, 1.12, -0.25, 0.1, a.choice(("gris_tec", "blanco_tec", "verde_mil")))
        g.esfera(0.9, 1.08, 0.25, 0.16, "blanco_tec", lados=8, anillos=5)
        g.caja(0.75, 1.05, 1.06, 1.1, 0.12, 0.2, "cristal")
        # piezas colgadas del toldo
        for x in (-1.0, 0.0, 1.0):
            g.tubo((x, 2.5, -0.8), (x, 2.0, -0.8), 0.01, "cuerda", lados=4)
            g.caja(x - 0.1, x + 0.1, 1.8, 2.0, -0.85, -0.75, "metal")
        # chatarra en el suelo
        g.tubo((-2.0, 0.15, -0.8), (-1.5, 0.12, 0.2), 0.12, "oxido", lados=8)
        g.cil(1.95, 0.0, -0.6, 0.3, 0.3, 0.2, "goma", lados=12)
        cofre_tec(g, 2.0, 0.4, 1, k="gris_tec", luz="holo_verde")
    else:
        for j in range(3):
            x = -0.95 + j * 0.95
            g.hexa([(x - 0.4, 0.92, -0.45), (x + 0.4, 0.92, -0.45), (x + 0.4, 0.92, 0.35), (x - 0.4, 0.92, 0.35),
                    (x - 0.4, 1.02, -0.5), (x + 0.4, 1.02, -0.5), (x + 0.4, 1.22, 0.35), (x - 0.4, 1.22, 0.35)], "madera_clara")
            fruta_monton(g, x, -0.05, 1.12, 0.7, 0.7, ("fruta_r", "fruta_a", "fruta_v")[j])
        for x in (-1.9, 1.95):
            g.cil(x, 0.0, -0.5, 0.25, 0.22, 0.6, "lona_parda", lados=8)
            g.esfera(x, 0.62, -0.5, 0.22, "lona_parda", lados=8, anillos=4, achat=0.5)
        caja_madera(g, 1.9, 0.3, l=0.6)
    # cajas bajo la mesa y taburete del puestero
    caja_madera(g, -0.7, 0.05, l=0.55, giro=1)
    caja_madera(g, 0.5, 0.0, l=0.5)
    g.cil(0.0, 0.0, 1.2, 0.2, 0.18, 0.5, "madera", lados=8)
    g.ancla("puestero", 0.0, 0.0, 0.95)
    return g.objeto("pb_puesto_%s_%s" % (forma, color), (3.6, 2.4), 3.0)


# ============================================================ cajas, barriles y trastos sueltos

def p_cajas(nombre, semilla, n):
    g = G(semilla)
    a = g.azar
    ocupado = []
    for _ in range(n):
        l = a.choice((0.6, 0.8, 1.0))
        for _i in range(20):
            x, z = a.uniform(-1.0, 1.0), a.uniform(-1.0, 1.0)
            if all(abs(x - ox) > (l + ol) / 2 or abs(z - oz) > (l + ol) / 2 for (ox, oz, ol, oy) in ocupado if oy == 0):
                caja_madera(g, x, z, l=l, giro=a.randint(0, 3), k=a.choice(("madera_clara", "madera_clara", "verde_mil")))
                ocupado.append((x, z, l, 0))
                break
    # alguna encima
    for (x, z, l, _) in list(ocupado)[:max(1, n // 3)]:
        if l >= 0.8:
            caja_madera(g, x + a.uniform(-0.1, 0.1), z + a.uniform(-0.1, 0.1), y=l, l=0.6, giro=a.randint(0, 3))
    return g.objeto(nombre, (3.0, 3.0), 2.0)


def p_barriles(nombre, semilla, n):
    g = G(semilla)
    a = g.azar
    pos = [(0.0, 0.0), (0.75, 0.15), (0.3, 0.72), (-0.5, 0.6), (-0.7, -0.2)]
    for (x, z) in pos[:n]:
        barril(g, x, z, k=a.choice(("madera_clara", "madera")))
    return g.objeto(nombre, (2.0, 2.0), 1.1)


def p_bidones():
    g = G(71)
    a = g.azar
    for (x, z) in ((0.0, 0.0), (0.62, 0.05), (0.3, 0.58), (-0.45, 0.45)):
        k = a.choice(("oxido", "naranja_tec", "tubo", "verde_mil"))
        g.cil(x, 0.0, z, 0.29, 0.29, 0.9, k, lados=12, solido=True)
        for yy in (0.3, 0.6):
            g.cil(x, yy, z, 0.3, 0.3, 0.04, k, lados=12)
        g.cil(x + 0.12, 0.9, z, 0.05, 0.05, 0.04, "metal_osc", lados=6)
    return g.objeto("pb_bidones", (1.6, 1.6), 1.0)


def p_cofres():
    g = G(72)
    cofre_tec(g, 0.0, 0.0, 0)
    cofre_tec(g, 1.2, 0.15, 1, k="gris_tec", luz="holo_verde")
    cofre_tec(g, 0.2, 0.0, 0, y=0.78, k="blanco_tec", luz="holo_azul")
    g.caja(-0.3, 0.6, 0.0, 0.5, 0.6, 1.1, "verde_mil", solido=True)
    g.caja(-0.25, 0.55, 0.5, 0.53, 0.65, 1.05, "metal_osc")
    return g.objeto("pb_cofres", (2.4, 1.6), 1.6)


def p_trineo(nombre, carga):
    """Trineo de carga flotante (laminas 1 y 10): chasis gris redondeado con franjas naranjas,
    dos patines con luz por debajo y la carga encima. Flota a 0,35 del suelo."""
    g = G(80 + len(nombre))
    y0 = 0.35
    g.prisma(-0.85, 0.85, -1.7, 1.7, y0, y0 + 0.35, "gris_tec", dentro=0.06)
    g.caja(-0.88, 0.88, y0 + 0.12, y0 + 0.2, -1.72, 1.72, "naranja_tec")
    g.caja(-0.8, 0.8, y0 + 0.35, y0 + 0.4, -1.6, 1.6, "metal_osc")
    for s in (-1, 1):
        g.caja(s * 0.6 - 0.18, s * 0.6 + 0.18, y0 - 0.12, y0, -1.4, 1.4, "metal_osc")
        g.caja(s * 0.6 - 0.12, s * 0.6 + 0.12, y0 - 0.14, y0 - 0.12, -1.3, 1.3, "holo_azul")
    # morro con faros y asidero atras
    g.caja(-0.6, 0.6, y0 + 0.1, y0 + 0.28, -1.75, -1.7, "luz_calida")
    g.tubo((-0.6, y0 + 0.4, 1.65), (-0.6, y0 + 1.0, 1.75), 0.03, "metal_osc", lados=5)
    g.tubo((0.6, y0 + 0.4, 1.65), (0.6, y0 + 1.0, 1.75), 0.03, "metal_osc", lados=5)
    g.tubo((-0.6, y0 + 1.0, 1.75), (0.6, y0 + 1.0, 1.75), 0.03, "metal_osc", lados=5)
    g.solido(-0.88, 0.88, 0.0, y0 + 0.4, -1.75, 1.75)
    yc = y0 + 0.4
    if carga == "cajas":
        caja_madera(g, -0.35, -0.9, y=yc, l=0.7)
        caja_madera(g, 0.35, -0.85, y=yc, l=0.6, giro=1)
        caja_madera(g, 0.0, 0.1, y=yc, l=0.8, k="verde_mil")
        caja_madera(g, -0.1, 0.1, y=yc + 0.8, l=0.5)
        cofre_tec(g, 0.0, 1.0, 1, y=yc, k="naranja_tec", luz="holo_azul")
    elif carga == "tec":
        cofre_tec(g, 0.0, -0.8, 0, y=yc)
        cofre_tec(g, 0.0, 0.3, 0, y=yc, k="gris_tec", luz="holo_verde")
        cofre_tec(g, 0.0, -0.8, 0, y=yc + 0.78, k="naranja_tec")
    return g.objeto(nombre, (1.8, 3.5), 2.0)


def p_tanque_agua():
    """La planta de agua de la lamina 7: un silo metalico sobre patas, un deposito oxidado, tuberias
    y una balsa con murete. 8 x 6."""
    g = G(90)
    # silo
    for (x, z) in ((-2.9, -1.6), (-1.1, -1.6), (-2.9, 0.2), (-1.1, 0.2)):
        g.tubo((x, 0.0, z), (x, 1.6, z), 0.08, "metal_osc", lados=6)
    g.cil(-2.0, 1.6, -0.7, 1.2, 1.2, 3.0, "metal", lados=16, solido=True)
    g.cil(-2.0, 4.6, -0.7, 1.2, 0.3, 0.7, "metal", lados=16)
    for yy in (2.3, 3.2, 4.1):
        g.cil(-2.0, yy, -0.7, 1.23, 1.23, 0.06, "metal_osc", lados=16)
    g.cil(-2.0, 5.3, -0.7, 0.15, 0.1, 0.4, "metal_osc", lados=8)
    g.solido(-3.2, -0.8, 0.0, 1.6, -1.9, 0.5)
    # deposito oxidado
    g.cil(2.0, 0.0, -0.9, 1.3, 1.3, 2.4, "oxido", lados=16, solido=True)
    g.cil(2.0, 2.4, -0.9, 1.33, 1.25, 0.3, "oxido", lados=16)
    g.cil(2.0, 1.0, -0.9, 1.34, 1.34, 0.08, "metal_osc", lados=16)
    # tuberias
    g.tubo((-0.8, 1.2, -0.7), (0.7, 1.2, -0.7), 0.15, "tubo", lados=8)
    g.tubo((-2.0, 1.6, 0.4), (-2.0, 0.3, 1.2), 0.12, "tubo", lados=8)
    g.tubo((-2.0, 0.3, 1.2), (-0.5, 0.3, 1.9), 0.12, "tubo", lados=8)
    g.tubo((2.0, 0.3, 0.4), (1.0, 0.3, 1.6), 0.12, "tubo", lados=8)
    g.caja(-0.2, 0.3, 0.9, 1.5, -1.0, -0.4, "gris_tec")
    # balsa con murete de piedra
    g.caja(-0.8, 2.6, -0.02, 0.35, 1.2, 1.5, "piedra", solido=True)
    g.caja(-0.8, 2.6, -0.02, 0.35, 2.9, 3.2, "piedra", solido=True)
    g.caja(-0.8, -0.5, -0.02, 0.35, 1.5, 2.9, "piedra", solido=True)
    g.caja(2.3, 2.6, -0.02, 0.35, 1.5, 2.9, "piedra", solido=True)
    g.caja(-0.5, 2.3, -0.1, 0.22, 1.5, 2.9, "agua")
    g.caja(1.3, 1.9, 0.0, 0.6, 1.0, 1.25, "metal_osc")
    return g.objeto("pb_tanque_agua", (7.0, 6.0), 5.7)


def p_palmera(nombre, semilla, alto):
    """Palmera low-poly: tronco curvo de anillos que se estrechan y un penacho de hojas arqueadas
    en dos verdes."""
    g = G(semilla)
    a = g.azar
    n = 9
    inc = a.uniform(0.6, 1.4)
    giro = a.uniform(0, 2 * math.pi)
    pts = []
    for j in range(n + 1):
        f = j / n
        d = inc * f * f
        pts.append((math.cos(giro) * d, alto * f, math.sin(giro) * d))
    for j in range(n):
        r0 = 0.24 - 0.1 * j / n
        g.tubo(pts[j], pts[j + 1], r0, "tronco", lados=7, r1=r0 * 0.88)
        g.cil(pts[j][0], pts[j][1] + 0.05, pts[j][2], r0 * 1.05, r0 * 1.05, 0.08, "piel_osc", lados=7)
    tx, ty, tz = pts[-1]
    g.esfera(tx, ty, tz, 0.3, "tronco", lados=7, anillos=4)
    nh = a.randint(8, 10)
    for h in range(nh):
        th = 2 * math.pi * h / nh + a.uniform(-0.2, 0.2)
        largo = a.uniform(2.2, 3.0)
        sube = a.uniform(0.2, 0.7)
        k = "hoja" if h % 2 else "hoja_clara"
        prev = (tx, ty + 0.1, tz)
        for s in range(4):
            f = (s + 1) / 4
            x = tx + math.cos(th) * largo * f
            z = tz + math.sin(th) * largo * f
            y = ty + 0.1 + sube * f * 2.0 - (f * f) * (sube * 2.0 + 1.0)
            ancho = 0.55 * math.sin(math.pi * (f * 0.85 + 0.08))
            g.p.lamina(g._v(*prev), (Vector(g._v(x, y, z)) - Vector(g._v(*prev))), ancho, (Vector(g._v(x, y, z)) - Vector(g._v(*prev))).length,
                       0.02, g.i(k), punta=0.75)
            prev = (x, y, z)
    g.solido(-0.25, 0.25, 0.0, 2.0, -0.25, 0.25)
    return g.objeto(nombre, (1.0, 1.0), alto + 0.8)


def p_arbusto(nombre, semilla):
    g = G(semilla)
    a = g.azar
    for _ in range(7):
        g.esfera(a.uniform(-0.5, 0.5), a.uniform(0.2, 0.5), a.uniform(-0.5, 0.5), a.uniform(0.3, 0.5),
                 a.choice(("hoja", "fruta_v", "piel")), lados=7, anillos=4, achat=0.7)
    return g.objeto(nombre, (1.4, 1.4), 1.0)


def p_molino():
    """Molinillo de azotea (lamina 1): mastil, gondola, cuatro palas y cola."""
    g = G(91)
    g.cil(0.0, 0.0, 0.0, 0.08, 0.05, 3.0, "metal_osc", lados=6)
    for s in (-1, 1):
        g.tubo((s * 0.6, 0.0, 0.0), (0.0, 1.6, 0.0), 0.03, "metal_osc", lados=4)
        g.tubo((0.0, 0.0, s * 0.6), (0.0, 1.6, 0.0), 0.03, "metal_osc", lados=4)
    g.caja(-0.12, 0.12, 2.95, 3.2, -0.35, 0.2, "gris_tec")
    g.caja(-0.02, 0.02, 2.9, 3.4, 0.2, 0.8, "metal")
    for j in range(4):
        th = math.pi / 2 * j + 0.3
        p0 = (0.0, 3.08, -0.4)
        p1 = (math.cos(th) * 1.1, 3.08 + math.sin(th) * 1.1, -0.45)
        g.p.lamina(g._v(*p0), Vector(g._v(*p1)) - Vector(g._v(*p0)), 0.22, 1.1, 0.02, g.i("madera_clara"), punta=0.6)
    return g.objeto("pb_molino", (1.4, 1.4), 4.3)


def plato(g, c, eje, R, prof, k, lados=16, anillos=4):
    """Plato parabolico de radio R y fondo `prof` con el centro en c y la boca mirando a `eje`
    (ejes de Godot). Con su canto de 3 cm para que no se vea de papel."""
    e = Vector(eje).normalized()
    aux = Vector((0, 1, 0)) if abs(e.y) < 0.9 else Vector((1, 0, 0))
    u = e.cross(aux).normalized()
    w = e.cross(u).normalized()
    p = g.p
    b = len(p.v)
    for i in range(anillos + 1):
        rr = R * i / anillos
        hh = prof * (rr / R) ** 2
        for j in range(lados):
            th = 2 * math.pi * j / lados
            q = Vector(c) + u * (math.cos(th) * rr) + w * (math.sin(th) * rr) + e * hh
            p.v.append(g._v(q.x, q.y, q.z))
    # cara de dentro
    for i in range(anillos):
        for j in range(lados):
            j2 = (j + 1) % lados
            a0 = b + i * lados
            a1 = a0 + lados
            p.f.append(([a0 + j, a1 + j, a1 + j2, a0 + j2], g.i(k)))
    # la de fuera, 3 cm detras
    b2 = len(p.v)
    for i in range(anillos + 1):
        rr = R * i / anillos
        hh = prof * (rr / R) ** 2 - 0.03
        for j in range(lados):
            th = 2 * math.pi * j / lados
            q = Vector(c) + u * (math.cos(th) * rr) + w * (math.sin(th) * rr) + e * hh
            p.v.append(g._v(q.x, q.y, q.z))
    for i in range(anillos):
        for j in range(lados):
            j2 = (j + 1) % lados
            a0 = b2 + i * lados
            a1 = a0 + lados
            p.f.append(([a0 + j, a0 + j2, a1 + j2, a1 + j], g.i("gris_tec")))
    ub = b + anillos * lados
    ub2 = b2 + anillos * lados
    for j in range(lados):
        j2 = (j + 1) % lados
        p.f.append(([ub + j, ub + j2, ub2 + j2, ub2 + j], g.i("gris_tec")))


def p_parabolica():
    """Parabolica de azotea: pie con patas, brazo y plato inclinado con su receptor."""
    g = G(92)
    g.caja(-0.35, 0.35, 0.0, 0.06, -0.35, 0.35, "metal_osc")
    for (x, z) in ((-0.3, -0.3), (0.3, -0.3), (0.0, 0.32)):
        g.tubo((x, 0.06, z), (0.0, 0.85, 0.0), 0.025, "metal_osc", lados=4)
    g.tubo((0.0, 0.06, 0.0), (0.0, 1.0, 0.0), 0.05, "metal_osc", lados=6)
    eje = (0.0, 0.55, -0.83)
    c = Vector((0.0, 1.05, 0.12))
    g.caja(-0.08, 0.08, 0.95, 1.12, -0.05, 0.2, "gris_tec")
    plato(g, tuple(c), eje, 0.62, 0.16, "blanco_tec")
    e = Vector(eje).normalized()
    foco = c + e * 0.6
    for ang in (0.0, 2.1, 4.2):
        aux = Vector((math.cos(ang), 0.0, math.sin(ang))) * 0.55
        borde = c + (aux - e * aux.dot(e)).normalized() * 0.58 + e * 0.15
        g.tubo(tuple(borde), tuple(foco), 0.012, "metal_osc", lados=4)
    g.cil(foco.x, foco.y - 0.05, foco.z, 0.05, 0.04, 0.12, "metal_osc", lados=6)
    return g.objeto("pb_parabolica", (1.4, 1.4), 1.9)


def p_antena():
    g = G(93)
    g.cil(0.0, 0.0, 0.0, 0.05, 0.035, 3.4, "metal_osc", lados=6)
    for j, y in enumerate((2.0, 2.5, 2.95, 3.3)):
        l = 1.3 - j * 0.22
        g.tubo((-l / 2, y, 0.0), (l / 2, y, 0.0), 0.018, "metal", lados=4)
        for k in range(5):
            x = -l / 2 + k * l / 4
            g.tubo((x, y, -0.25), (x, y, 0.25), 0.012, "metal", lados=4)
    for s in (-1, 1):
        g.tubo((0.0, 1.6, 0.0), (s * 0.7, 0.0, s * 0.3), 0.012, "cuerda", lados=3)
    return g.objeto("pb_antena", (1.4, 1.0), 3.5)


def p_panel_solar(nombre, n):
    """Paneles solares sobre bastidor inclinado (uno en azotea, o una fila en el suelo)."""
    g = G(94 + n)
    for j in range(n):
        x = (j - (n - 1) / 2) * 1.15
        g.tubo((x - 0.4, 0.0, 0.35), (x - 0.4, 0.9, 0.35), 0.03, "metal_osc", lados=4)
        g.tubo((x + 0.4, 0.0, 0.35), (x + 0.4, 0.9, 0.35), 0.03, "metal_osc", lados=4)
        g.tubo((x - 0.4, 0.0, -0.4), (x - 0.4, 0.35, -0.4), 0.03, "metal_osc", lados=4)
        g.tubo((x + 0.4, 0.0, -0.4), (x + 0.4, 0.35, -0.4), 0.03, "metal_osc", lados=4)
        g.hexa([(x - 0.55, 0.3, -0.6), (x + 0.55, 0.3, -0.6), (x + 0.55, 0.95, 0.55), (x - 0.55, 0.95, 0.55),
                (x - 0.55, 0.34, -0.6), (x + 0.55, 0.34, -0.6), (x + 0.55, 0.99, 0.55), (x - 0.55, 0.99, 0.55)], "gris_tec")
        for f in (0.33, 0.66):
            for c in range(3):
                xa = x - 0.5 + c * 0.34
                g.hexa([(xa + 0.02, 0.34 + 0.65 * (f - 0.32), -0.6 + 1.15 * (f - 0.32)), (xa + 0.32, 0.34 + 0.65 * (f - 0.32), -0.6 + 1.15 * (f - 0.32)),
                        (xa + 0.32, 0.34 + 0.65 * (f - 0.02), -0.6 + 1.15 * (f - 0.02)), (xa + 0.02, 0.34 + 0.65 * (f - 0.02), -0.6 + 1.15 * (f - 0.02)),
                        (xa + 0.02, 0.36 + 0.65 * (f - 0.32), -0.6 + 1.15 * (f - 0.32)), (xa + 0.32, 0.36 + 0.65 * (f - 0.32), -0.6 + 1.15 * (f - 0.32)),
                        (xa + 0.32, 0.36 + 0.65 * (f - 0.02), -0.6 + 1.15 * (f - 0.02)), (xa + 0.02, 0.36 + 0.65 * (f - 0.02), -0.6 + 1.15 * (f - 0.02))], "panel_solar")
    if n > 1:
        g.solido(-n * 0.6, n * 0.6, 0.0, 1.0, -0.6, 0.6)
    return g.objeto(nombre, (n * 1.2, 1.3), 1.0)


def p_tanque_techo():
    g = G(97)
    for (x, z) in ((-0.4, -0.4), (0.4, -0.4), (-0.4, 0.4), (0.4, 0.4)):
        g.tubo((x, 0.0, z), (x, 0.8, z), 0.04, "metal_osc", lados=4)
    g.caja(-0.55, 0.55, 0.8, 0.88, -0.55, 0.55, "madera")
    g.cil(0.0, 0.88, 0.0, 0.55, 0.55, 1.0, "verde_mil", lados=12)
    g.cil(0.0, 1.88, 0.0, 0.57, 0.5, 0.08, "metal_osc", lados=12)
    g.tubo((0.3, 0.95, 0.4), (0.3, 0.1, 0.9), 0.04, "tubo", lados=6)
    return g.objeto("pb_tanque_techo", (1.2, 1.2), 2.0)


def p_poste_baliza():
    """Poste con la luz naranja de las laminas (el de la esquina de la pista)."""
    g = G(98)
    g.caja(-0.3, 0.3, 0.0, 0.25, -0.3, 0.3, "hormigon_osc")
    g.cil(0.0, 0.25, 0.0, 0.08, 0.06, 3.6, "metal_osc", lados=8, solido=True)
    g.cil(0.0, 3.85, 0.0, 0.2, 0.2, 0.08, "metal_osc", lados=10)
    g.esfera(0.0, 4.12, 0.0, 0.2, "luz_naranja", lados=10, anillos=6)
    g.cil(0.0, 4.3, 0.0, 0.21, 0.12, 0.12, "metal_osc", lados=10)
    g.ancla("luz", 0.0, 4.1, 0.0, 1.0, 0.5, 0.15, 9.0)
    return g.objeto("pb_poste_baliza", (0.6, 0.6), 4.5)


def p_cartel_holo(nombre, k):
    """Cartel holografico (el cuadrado de luz de las laminas) en un pie de metal."""
    g = G(99)
    g.caja(-0.35, 0.35, 0.0, 0.12, -0.25, 0.25, "metal_osc")
    g.cil(0.0, 0.12, 0.0, 0.06, 0.05, 1.7, "metal_osc", lados=6, solido=True)
    g.push(0.0, 2.25, 0.0, 0)
    g.caja(-0.55, 0.55, -0.55, 0.55, 0.04, 0.1, "metal_osc")
    for (x0, x1, y0, y1) in ((-0.48, 0.48, 0.38, 0.48), (-0.48, 0.48, -0.48, -0.38), (-0.48, -0.38, -0.38, 0.38), (0.38, 0.48, -0.38, 0.38)):
        g.caja(x0, x1, y0, y1, -0.03, 0.04, k)
    g.caja(-0.18, 0.18, -0.18, 0.18, -0.02, 0.04, k)
    g.pop()
    g.ancla("luz", 0.0, 2.2, -0.5, 0.4, 1.0, 0.7, 4.0)
    return g.objeto(nombre, (1.1, 0.5), 2.8)


def p_farola():
    g = G(100)
    g.tubo((0.0, 0.0, 0.0), (0.0, 3.2, 0.0), 0.08, "madera", lados=6)
    g.tubo((0.0, 3.0, 0.0), (0.0, 3.0, -0.7), 0.05, "madera", lados=5)
    g.tubo((0.0, 2.6, 0.0), (0.0, 3.0, -0.4), 0.04, "madera", lados=5)
    g.tubo((0.0, 3.0, -0.7), (0.0, 2.75, -0.7), 0.01, "cuerda", lados=3)
    g.caja(-0.13, 0.13, 2.4, 2.75, -0.83, -0.57, "metal_osc")
    g.caja(-0.1, 0.1, 2.43, 2.72, -0.8, -0.6, "luz_calida")
    g.solido(-0.1, 0.1, 0.0, 3.0, -0.1, 0.1)
    g.ancla("luz", 0.0, 2.5, -0.7, 1.0, 0.72, 0.42, 7.0)
    return g.objeto("pb_farola", (0.4, 1.0), 3.3)


def p_escombros():
    g = G(101)
    a = g.azar
    for _ in range(9):
        x, z = a.uniform(-1.0, 1.0), a.uniform(-0.8, 0.8)
        t = a.random()
        if t < 0.3:
            g.tubo((x, 0.1, z), (x + a.uniform(-0.8, 0.8), a.uniform(0.1, 0.6), z + a.uniform(-0.8, 0.8)), a.uniform(0.05, 0.12),
                   a.choice(("oxido", "tubo", "metal")), lados=6)
        elif t < 0.6:
            g.p.caja_rot(*g._v(x, 0.0, z)[:2], 0.0, a.uniform(0.3, 0.8), a.uniform(0.2, 0.6), a.uniform(0.1, 0.4), a.uniform(0, 3),
                         g.i(a.choice(("gris_tec", "oxido", "metal_osc", "blanco_tec"))))
        else:
            g.cil(x, 0.0, z, a.uniform(0.2, 0.35), a.uniform(0.2, 0.35), a.uniform(0.1, 0.25), a.choice(("goma", "oxido")), lados=10)
    g.solido(-1.0, 1.0, 0.0, 0.5, -0.8, 0.8)
    return g.objeto("pb_escombros", (2.4, 2.0), 0.8)


def p_huerto():
    """Bancal de la colonia: surcos de tierra con brotes y una tuberia de riego por goteo."""
    g = G(103)
    a = g.azar
    g.caja(-3.1, 3.1, -0.05, 0.12, -2.1, 2.1, "piedra_osc")
    for j in range(6):
        z = -1.7 + j * 0.68
        g.prisma(-2.9, 2.9, z - 0.22, z + 0.22, 0.12, 0.32, "desconchon_t", dentro=0.1)
        g.tubo((-3.0, 0.34, z + 0.12), (3.0, 0.34, z + 0.12), 0.02, "goma", lados=4)
        for k in range(9):
            x = -2.6 + k * 0.65 + a.uniform(-0.1, 0.1)
            for h in range(3):
                th = h * 2.1 + a.uniform(0, 1)
                g.p.lamina(g._v(x, 0.3, z), Vector(g._v(x + math.cos(th) * 0.3, 0.7, z + math.sin(th) * 0.3)) - Vector(g._v(x, 0.3, z)),
                           0.12, 0.45, 0.01, g.i("hoja_clara" if h % 2 else "hoja"), punta=0.3)
    g.tubo((-3.1, 0.34, -2.0), (-3.1, 0.34, 2.0), 0.05, "tubo", lados=6)
    return g.objeto("pb_huerto", (6.2, 4.2), 0.8)


def p_contenedor():
    g = G(104)
    g.caja(-3.0, 3.0, 0.0, 2.6, -1.2, 1.2, "naranja_tec", solido=True)
    for k in range(16):
        x = -2.8 + k * 0.37
        for s in (-1, 1):
            g.caja(x - 0.06, x + 0.06, 0.15, 2.45, s * 1.2 - 0.04, s * 1.2 + 0.04, "oxido" if k % 5 == 0 else "naranja_tec")
    for (x, z) in ((-3.0, -1.2), (3.0, -1.2), (-3.0, 1.2), (3.0, 1.2)):
        g.caja(x - 0.1, x + 0.1, 0.0, 2.6, z - 0.1, z + 0.1, "metal_osc")
    g.caja(-3.0, 3.0, 2.5, 2.62, -1.25, 1.25, "metal_osc")
    g.caja(-3.05, -2.95, 0.2, 2.4, -1.0, 1.0, "gris_tec")
    return g.objeto("pb_contenedor", (6.2, 2.6), 2.65)


def p_grua():
    """Grua de carga del puerto industrial: castillete de celosia, pluma y gancho."""
    g = G(105)
    g.caja(-1.2, 1.2, 0.0, 0.4, -1.2, 1.2, "hormigon_osc", solido=True)
    for (x, z) in ((-0.6, -0.6), (0.6, -0.6), (-0.6, 0.6), (0.6, 0.6)):
        g.tubo((x, 0.4, z), (x * 0.6, 8.0, z * 0.6), 0.07, "naranja_tec", lados=6)
    for j in range(7):
        y = 0.4 + j * 1.1
        f = 1 - 0.4 * j / 7
        f2 = 1 - 0.4 * (j + 1) / 7
        for lado in range(4):
            g.push(0, 0, 0, lado)
            g.tubo((-0.6 * f, y, -0.6 * f), (0.6 * f2, y + 1.1, -0.6 * f2), 0.035, "naranja_tec", lados=4)
            g.pop()
    g.solido(-0.6, 0.6, 0.4, 8.0, -0.6, 0.6)
    g.caja(-0.6, 0.6, 8.0, 8.8, -0.6, 0.9, "gris_tec")
    g.caja(-0.35, 0.35, 8.1, 8.6, -0.62, -0.3, "cristal")
    g.caja(-0.2, 0.2, 8.6, 8.9, -0.2, 6.0, "naranja_tec")
    g.tubo((0.0, 8.9, 0.0), (0.0, 9.8, 0.0), 0.06, "naranja_tec", lados=5)
    g.tubo((0.0, 9.8, 0.0), (0.0, 8.9, 5.8), 0.025, "metal_osc", lados=4)
    g.tubo((0.0, 9.8, 0.0), (0.0, 8.9, -2.0), 0.025, "metal_osc", lados=4)
    g.caja(-0.4, 0.4, 8.2, 8.9, -2.2, -1.4, "hormigon_osc")
    g.tubo((0.0, 8.6, 4.8), (0.0, 4.0, 4.8), 0.015, "metal_osc", lados=3)
    g.caja(-0.15, 0.15, 3.7, 4.0, 4.65, 4.95, "amarillo" if "amarillo" in MT else "pintura")
    return g.objeto("pb_grua", (2.4, 2.4), 9.9)


def p_cupula():
    """Cupula de investigacion: cuerpo de barro bajo con una cupula de cristal y antena."""
    g = G(106)
    g.cil(0.0, 0.0, 0.0, 3.0, 2.9, 1.4, "adobe_blanco", lados=20, solido=True)
    g.p.esfera(*g._v(0.0, 1.4, 0.0), 2.7, g.i("cristal"), lados=18, anillos=10, achat=0.7)
    for j in range(6):
        th = j * math.pi / 3
        g.tubo((math.cos(th) * 2.7, 1.4, math.sin(th) * 2.7), (0.0, 3.3, 0.0), 0.04, "gris_tec", lados=4)
    g.cil(0.0, 3.25, 0.0, 0.05, 0.03, 1.4, "metal_osc", lados=5)
    g.esfera(0.0, 4.7, 0.0, 0.1, "luz_naranja", lados=6, anillos=4)
    puerta(g, 0.0, -2.95, w=1.1, h=1.4 + 0.6)
    g.ancla("luz", 0.0, 2.0, 0.0, 0.5, 0.9, 1.0, 6.0)
    return g.objeto("pb_cupula", (6.0, 6.0), 4.8)


def p_mastil():
    """Mastil de antenas de investigacion: celosia gris con parabolicas a varias alturas."""
    g = G(107)
    g.caja(-0.9, 0.9, 0.0, 0.3, -0.9, 0.9, "hormigon_osc", solido=True)
    for (x, z) in ((-0.4, -0.4), (0.4, -0.4), (0.0, 0.45)):
        g.tubo((x, 0.3, z), (x * 0.4, 10.0, z * 0.4), 0.05, "gris_tec", lados=5)
    for j in range(9):
        y = 0.6 + j * 1.05
        f = 1 - 0.6 * j / 9
        g.tubo((-0.4 * f, y, -0.4 * f), (0.4 * f, y + 0.5, -0.4 * f), 0.025, "gris_tec", lados=4)
        g.tubo((0.4 * f, y + 0.5, -0.4 * f), (0.0, y + 1.0, 0.45 * f), 0.025, "gris_tec", lados=4)
    g.solido(-0.4, 0.4, 0.3, 10.0, -0.4, 0.4)
    for (y, giro, r) in ((5.0, 0.0, 0.7), (7.2, 2.0, 0.5)):
        x, z = math.cos(giro) * 0.45, math.sin(giro) * 0.45
        g.tubo((0.0, y, 0.0), (x, y, z), 0.04, "gris_tec", lados=5)
        plato(g, (x, y, z), (math.cos(giro), 0.35, math.sin(giro)), r, r * 0.25, "blanco_tec")
    g.esfera(0.0, 10.15, 0.0, 0.12, "luz_naranja", lados=6, anillos=4)
    g.ancla("luz", 0.0, 10.1, 0.0, 1.0, 0.3, 0.1, 5.0)
    return g.objeto("pb_mastil", (1.8, 1.8), 10.3)


def p_depositos():
    """Depositos del deposito de seguridad: tres cilindros horizontales sobre cunas, con escalerilla."""
    g = G(108)
    for k in range(3):
        z = -2.2 + k * 2.2
        for x in (-2.0, 2.0):
            g.caja(x - 0.3, x + 0.3, 0.0, 0.6, z - 0.8, z + 0.8, "hormigon_osc")
        g.tubo((-3.0, 1.45, z), (3.0, 1.45, z), 0.95, "blanco_tec" if k != 1 else "gris_tec", lados=14)
        g.solido(-3.0, 3.0, 0.0, 2.4, z - 0.95, z + 0.95)
        g.caja(-0.4, 0.4, 2.35, 2.5, z - 0.2, z + 0.2, "metal_osc")
        g.caja(-3.0, 3.0, 1.35, 1.5, z - 0.97, z - 0.94, "naranja_tec")
    g.tubo((3.2, 0.3, -2.2), (3.2, 0.3, 2.2), 0.12, "tubo", lados=8)
    return g.objeto("pb_depositos", (6.6, 6.4), 2.6)


def p_generador():
    g = G(109)
    g.caja(-0.9, 0.9, 0.0, 0.15, -0.6, 0.6, "metal_osc")
    g.prisma(-0.85, 0.85, -0.55, 0.55, 0.15, 1.1, "verde_mil", dentro=0.06)
    g.solido(-0.9, 0.9, 0.0, 1.1, -0.6, 0.6)
    for k in range(5):
        y = 0.35 + k * 0.13
        g.caja(-0.6, 0.6, y, y + 0.05, -0.57, -0.55, "metal_osc")
    g.cil(0.5, 1.1, 0.2, 0.08, 0.08, 0.5, "tubo", lados=6)
    g.caja(-0.2, 0.2, 0.7, 0.9, -0.58, -0.56, "holo_verde")
    return g.objeto("pb_generador", (1.8, 1.2), 1.6)


def p_banco():
    g = G(110)
    g.caja(-1.0, 1.0, 0.42, 0.5, -0.2, 0.2, "madera")
    for x in (-0.85, 0.85):
        g.caja(x - 0.08, x + 0.08, 0.0, 0.42, -0.18, 0.18, "adobe_blanco")
    g.solido(-1.0, 1.0, 0.0, 0.5, -0.2, 0.2)
    return g.objeto("pb_banco", (2.0, 0.4), 0.5)


def p_alfombra():
    """Alfombra de mercader tendida en el suelo con mercancia encima (para el borde del mercado)."""
    g = G(111)
    a = g.azar
    g.caja(-1.1, 1.1, 0.0, 0.03, -0.75, 0.75, "lona_roja")
    g.caja(-0.95, 0.95, 0.03, 0.035, -0.6, 0.6, "lona_amarilla")
    g.caja(-0.8, 0.8, 0.035, 0.04, -0.45, 0.45, "lona_roja")
    for _ in range(6):
        tinaja(g, a.uniform(-0.8, 0.8), a.uniform(-0.5, 0.5), 0.04, a.uniform(0.2, 0.4), a.uniform(0.08, 0.14),
               a.choice(("barro_cocido", "metal", "verde_mil", "blanco_tec")))
    return g.objeto("pb_alfombra", (2.2, 1.5), 0.45)


def p_cajas_techo():
    g = G(112)
    caja_madera(g, 0.0, 0.0, l=0.7)
    caja_madera(g, 0.75, 0.1, l=0.6, giro=1)
    barril(g, -0.6, 0.5, h=0.8, r=0.3)
    return g.objeto("pb_cajas_techo", (2.0, 1.4), 0.8)


# ============================================================ catalogo y exportacion

def _piezas():
    """(nombre, funcion) de todo lo que no es casa."""
    out = [("pb_pista", pista), ("pb_ranura", ranura), ("pb_bahia", bahia), ("pb_almacen", almacen),
           ("pb_terminal", terminal), ("pb_cantina", cantina), ("pb_tienda", tienda),
           ("pb_cantina_b", cantina_b), ("pb_cantina_c", cantina_c), ("pb_tienda_b", tienda_b), ("pb_tienda_c", tienda_c), ("pb_arco", arco)]
    for d in range(10):
        out.append(("pb_dig_%d" % d, (lambda d=d: pieza_digito(d))))
    for forma in "abc":
        for color in COLORES_PUESTO:
            out.append(("pb_puesto_%s_%s" % (forma, color), (lambda f=forma, c=color: puesto(f, c))))
    out += [
        ("pb_cajas_a", lambda: p_cajas("pb_cajas_a", 201, 3)), ("pb_cajas_b", lambda: p_cajas("pb_cajas_b", 202, 5)),
        ("pb_cajas_c", lambda: p_cajas("pb_cajas_c", 203, 7)),
        ("pb_barriles_a", lambda: p_barriles("pb_barriles_a", 211, 2)), ("pb_barriles_b", lambda: p_barriles("pb_barriles_b", 212, 4)),
        ("pb_bidones", p_bidones), ("pb_cofres", p_cofres),
        ("pb_trineo_cajas", lambda: p_trineo("pb_trineo_cajas", "cajas")), ("pb_trineo_tec", lambda: p_trineo("pb_trineo_tec", "tec")),
        ("pb_trineo_vacio", lambda: p_trineo("pb_trineo_vacio", "")),
        ("pb_tanque_agua", p_tanque_agua),
        ("pb_palmera_a", lambda: p_palmera("pb_palmera_a", 221, 5.5)), ("pb_palmera_b", lambda: p_palmera("pb_palmera_b", 222, 7.0)),
        ("pb_palmera_c", lambda: p_palmera("pb_palmera_c", 223, 4.2)),
        ("pb_arbusto_a", lambda: p_arbusto("pb_arbusto_a", 231)), ("pb_arbusto_b", lambda: p_arbusto("pb_arbusto_b", 232)),
        ("pb_molino", p_molino), ("pb_parabolica", p_parabolica), ("pb_antena", p_antena),
        ("pb_panel_solar", lambda: p_panel_solar("pb_panel_solar", 1)), ("pb_paneles", lambda: p_panel_solar("pb_paneles", 4)),
        ("pb_tanque_techo", p_tanque_techo), ("pb_cajas_techo", p_cajas_techo),
        ("pb_poste_baliza", p_poste_baliza),
        ("pb_cartel_verde", lambda: p_cartel_holo("pb_cartel_verde", "holo_verde")),
        ("pb_cartel_azul", lambda: p_cartel_holo("pb_cartel_azul", "holo_azul")),
        ("pb_farola", p_farola), ("pb_escombros", p_escombros), ("pb_huerto", p_huerto),
        ("pb_contenedor", p_contenedor), ("pb_grua", p_grua), ("pb_cupula", p_cupula), ("pb_mastil", p_mastil),
        ("pb_depositos", p_depositos), ("pb_generador", p_generador), ("pb_banco", p_banco), ("pb_alfombra", p_alfombra),
    ]
    return out


def construye_todo(solo=None):
    obs = construye_casas(solo)
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        obs.append(fn())
    return obs


def escribe_tablas():
    datos = {"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS}
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_solo(nombres):
    """Regenera solo esas piezas y las mezcla en las tablas que ya hay (kit.json)."""
    obs = construye_todo(nombres)
    res = []
    for ob in obs:
        res.append((ob.name, exporta(ob, ob.name), len(ob.data.polygons)))
    with open(SERVIDOR, encoding="utf-8") as f:
        viejo = json.load(f)
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k in nombres})
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(viejo, f, indent=0)
    return res


def genera_todo():
    obs = construye_todo()
    res = []
    for ob in obs:
        res.append((ob.name, exporta(ob, ob.name), len(ob.data.polygons)))
    escribe_tablas()
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[PUEBLO] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
