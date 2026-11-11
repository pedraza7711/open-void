# PUESTOS DE CARGA: los cinco modelos de superficie, adaptados al oficio de
# transportista.
#
#   E:/BLENDER/blender.exe -b --python "E:/naves mmo/blender/puestos_carga.py"
#   (PREVIEW=0 en el entorno para no renderizar las fotos)
#
# NO toca los scripts originales (asset_*.py): importa el GLB que generaron y
# le monta encima lo que hace falta para trabajar con cajas:
#
#   - quita el diorama (el suelo y las rocas de la maqueta): el suelo lo pone
#     el juego, una cubierta plana con talud que sigue al terreno;
#   - MUELLE DE EXPEDICION delante de la entrada: ranuras de pale numeradas
#     donde aparecen las cajas de los contratos, porticos con cartel y focos;
#   - MUELLE DE RECEPCION en un lateral: un almacen con puertas enrollables y
#     bahias de entrega numeradas pintadas en el suelo, con luz de estado y
#     arco de escaner;
#   - TERMINAL DE CONTRATOS junto al muelle;
#   - PISTA DE ATERRIZAJE con marcas, balizas y manga de viento, unida al
#     muelle por una pasarela con luces de guia;
#   - atrezzo de carga (pales, contenedores, carretilla).
#
# Escribe client/assets/puestos/puesto_<tipo>.glb y server/puestos_modelos.json.
# El JSON es LA fuente de la distribucion: ranuras, bahias, terminal, pista y
# cajas de colision salen de los objetos que este script coloca, no de una tabla
# escrita a mano que pudiera desviarse del modelo (la misma regla que
# catalogo_decoracion.json).
#
# EJES: Blender es Z arriba; el exportador glTF pasa (x, y, z) a (x, z, -y). El
# JSON va ya en coordenadas de Godot, con el origen del puesto en el centro del
# modelo a ras de cubierta. Los cinco modelos tienen la entrada hacia -Y de
# Blender (+Z en Godot): ahi va el muelle.

import bpy
import bmesh
import json
import math
import os
from mathutils import Vector

ASSETS = r"E:\naves mmo\client\assets"
SALIDA = os.path.join(ASSETS, "puestos")
MANIFIESTO = r"E:\naves mmo\server\puestos_modelos.json"
PREVIEWS = r"E:\naves mmo\blender"
os.makedirs(SALIDA, exist_ok=True)
HAZ_PREVIEW = os.environ.get("PREVIEW", "1") != "0"

# ------------------------------------------------------------------ los cinco
# fuente: GLB original. elevar: cuanto sube el modelo para que su suelo quede a
# z=0 (el comms tenia el diorama a -0,4). cols x filas: ranuras del muelle.
# bahias: bahias de entrega. quita: prefijos de objetos de maqueta que sobran.
# (La pista es igual en todos: ver PISTA_RADIO.)
PUESTOS = [
    {"tipo": "puerto_industrial", "fuente": "scifi_outpost_character", "nombre": "Puerto Industrial",
     "elevar": 0.0, "cols": 4, "filas": 4, "bahias": 4,
     "quita": ["Outpost_Ground_Terrain"], "decima": {}},
    {"tipo": "investigacion", "fuente": "scifi_savannah_research_station", "nombre": "Estación de Investigación",
     "elevar": 0.0, "cols": 4, "filas": 2, "bahias": 4,
     "quita": [], "decima": {}},
    {"tipo": "deposito", "fuente": "scifi_terrestrial_station_2", "nombre": "Depósito de Seguridad",
     "elevar": 0.0, "cols": 3, "filas": 3, "bahias": 4,
     "quita": [], "decima": {}},
    {"tipo": "avanzado", "fuente": "scifi_terrestrial_station_comms", "nombre": "Puesto Avanzado",
     "elevar": 0.4, "cols": 3, "filas": 2, "bahias": 2,
     "quita": ["Diorama_RockyGround", "Ground_RockDetail"], "decima": {}},
    {"tipo": "colonia", "fuente": "terrestrial_colony_base", "nombre": "Colonia Agrícola",
     "elevar": 0.0, "cols": 4, "filas": 3, "bahias": 4,
     "quita": ["Terrain_Base"], "quita_material": {"Icosphere": "Mat_Ground"},
     "decima": {"Torus": 0.12, "Sphere": 0.10, "Dome": 0.45}},
]

# LA PISTA, pensada para la Freelancer MAX (38 m de largo y 36 de alas, la
# nave de todos desde el 26/9/2026): un circulo pintado de PISTA_RADIO y,
# alrededor de su centro, HOLGURA_NAVE libre de edificios, muelle y almacen.
# Es lo que barre la nave posada en el centro con CUALQUIER rumbo: la cola
# con la rampa bajada llega a 25 m del centro y las puntas de las alas a
# 18 de lado (hipotenusa ~31). Las pistas de antes (8-11 m, junto al
# muelle) eran para la nave pequeña y la Freelancer tapaba el muelle y
# dejaba la rampa colgando fuera de la plataforma.
PISTA_RADIO = 20.0
HOLGURA_NAVE = 31.0
# Y la plataforma llega, como poco, hasta el pie de la rampa de una nave
# posada en el centro de la pista con la cola hacia fuera (25 m) y un paso.
HOLGURA_RAMPA = 27.0

PASO_RANURA = 2.4        # separacion entre centros de ranura
LADO_RANURA = 2.0        # lado del recuadro pintado
PALE = (1.2, 1.2, 0.14)  # el pale fijo de cada ranura: la caja se apoya a 0,14
ANCHO_BAHIA = 4.6
FONDO_BAHIA = 4.6
ALTO_ALMACEN = 5.2
FONDO_ALMACEN = 6.0


# ------------------------------------------------------------------ materiales
def material(nombre, color, rug=0.6, metal=0.0, emision=None, fuerza=0.0, alfa=1.0):
    m = bpy.data.materials.get(nombre)
    if m is None:
        m = bpy.data.materials.new(nombre)
        m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    p.inputs["Roughness"].default_value = rug
    p.inputs["Metallic"].default_value = metal
    e = emision if emision is not None else (0.0, 0.0, 0.0)
    p.inputs["Emission Color"].default_value = (e[0], e[1], e[2], 1.0)
    p.inputs["Emission Strength"].default_value = fuerza
    if alfa < 1.0:
        p.inputs["Alpha"].default_value = alfa
    return m


def materiales():
    # Colores lineales. Calibrados para la luz del juego (sol 2,6, ambiente
    # 0,24 en Main.tscn): con esa luz un albedo de 0,4 ya sale casi blanco, asi
    # que el hormigon y el acero van oscuros y las marcas no pasan de 0,75.
    return {
        "placa": material("PT_placa_muelle", (0.075, 0.078, 0.085), 0.55, 0.6),
        "hormigon": material("PT_hormigon", (0.16, 0.155, 0.15), 0.9),
        "pista": material("PT_pista", (0.055, 0.058, 0.064), 0.8, 0.2),
        "blanco": material("PT_pintura_blanca", (0.70, 0.70, 0.68), 0.7),
        "amarillo": material("PT_pintura_amarilla", (0.78, 0.50, 0.06), 0.6),
        "negro": material("PT_pintura_negra", (0.02, 0.02, 0.02), 0.7),
        "acero": material("PT_acero", (0.20, 0.21, 0.23), 0.45, 0.8),
        "grafito": material("PT_grafito", (0.045, 0.05, 0.058), 0.5, 0.6),
        "naranja": material("PT_naranja", (0.62, 0.17, 0.035), 0.4, 0.3),
        "chapa": material("PT_chapa_almacen", (0.22, 0.24, 0.26), 0.6, 0.5),
        "puerta": material("PT_puerta_enrollable", (0.33, 0.30, 0.22), 0.55, 0.4),
        "madera": material("PT_madera_pale", (0.30, 0.19, 0.09), 0.9),
        "cont_azul": material("PT_contenedor_azul", (0.03, 0.10, 0.25), 0.6, 0.3),
        "cont_rojo": material("PT_contenedor_rojo", (0.30, 0.04, 0.03), 0.6, 0.3),
        "cont_verde": material("PT_contenedor_verde", (0.06, 0.16, 0.07), 0.6, 0.3),
        "cian": material("PT_luz_cian", (0.2, 0.8, 1.0), 0.3, 0.0, (0.1, 0.8, 1.0), 6.0),
        "ambar": material("PT_luz_ambar", (1.0, 0.6, 0.15), 0.3, 0.0, (1.0, 0.55, 0.1), 6.0),
        "foco": material("PT_foco", (1.0, 0.95, 0.85), 0.2, 0.0, (1.0, 0.93, 0.80), 12.0),
        "rojo": material("PT_baliza", (1.0, 0.15, 0.1), 0.3, 0.0, (1.0, 0.1, 0.05), 8.0),
        "pantalla": material("PT_pantalla_terminal", (0.05, 0.25, 0.35), 0.2, 0.0, (0.15, 0.75, 1.0), 4.0),
        "manga": material("PT_manga_viento", (0.8, 0.25, 0.05), 0.8),
    }


# ------------------------------------------------------------------ geometria
class Malla:
    """Acumula geometria en un bmesh y la vuelca en UN objeto.

    Con la API de datos, sin bpy.ops de mallas: en segundo plano no hay objeto
    activo. Cada llamada añade una pieza con el indice de material dado."""

    def __init__(self, mats):
        self.bm = bmesh.new()
        self.mats = mats

    def _mat(self, caras, i):
        for f in caras:
            f.material_index = i

    def caja(self, cx, cy, z0, sx, sy, sz, i, giro=0.0):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = r["verts"]
        c, s = math.cos(giro), math.sin(giro)
        for v in vs:
            x, y, z = v.co.x * sx, v.co.y * sy, (v.co.z + 0.5) * sz
            v.co = Vector((cx + x * c - y * s, cy + x * s + y * c, z0 + z))
        self._mat(set(f for v in vs for f in v.link_faces), i)

    def cil(self, cx, cy, z0, r, h, i, lados=16, r2=None):
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=lados,
                                    radius1=r, radius2=r if r2 is None else r2, depth=h)
        for v in res["verts"]:
            v.co = Vector((v.co.x + cx, v.co.y + cy, v.co.z + h / 2 + z0))
        self._mat(set(f for v in res["verts"] for f in v.link_faces), i)

    def anillo(self, cx, cy, z0, r_in, r_out, h, i, lados=48):
        vs_top, vs_bot = [], []
        for k in range(lados):
            a = 2 * math.pi * k / lados
            ca, sa = math.cos(a), math.sin(a)
            vs_bot.append((self.bm.verts.new((cx + ca * r_in, cy + sa * r_in, z0)),
                           self.bm.verts.new((cx + ca * r_out, cy + sa * r_out, z0))))
            vs_top.append((self.bm.verts.new((cx + ca * r_in, cy + sa * r_in, z0 + h)),
                           self.bm.verts.new((cx + ca * r_out, cy + sa * r_out, z0 + h))))
        caras = []
        for k in range(lados):
            j = (k + 1) % lados
            ti, to = vs_top[k]; tj_i, tj_o = vs_top[j]
            bi, bo = vs_bot[k]; bj_i, bj_o = vs_bot[j]
            caras.append(self.bm.faces.new((ti, to, tj_o, tj_i)))
            caras.append(self.bm.faces.new((bi, bj_i, bj_o, bo)))
            caras.append(self.bm.faces.new((to, bo, bj_o, tj_o)))
            caras.append(self.bm.faces.new((ti, tj_i, bj_i, bi)))
        self._mat(caras, i)

    def tubo(self, a, b, r, i, lados=8):
        a, b = Vector(a), Vector(b)
        d = b - a
        L = d.length
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=lados,
                                    radius1=r, radius2=r, depth=L)
        rot = d.to_track_quat('Z', 'Y')
        for v in res["verts"]:
            v.co = rot @ v.co + (a + b) / 2
        self._mat(set(f for v in res["verts"] for f in v.link_faces), i)

    def objeto(self, nombre, coleccion):
        me = bpy.data.meshes.new(nombre)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(nombre, me)
        coleccion.objects.link(ob)
        return ob


def texto(cadena, x, y, z, alto, mat, coleccion, nombre, tumbado=False, giro=0.0, extruido=0.0):
    """Texto convertido a malla. tumbado: pintado en el suelo, leyendose desde
    -Y (desde donde llega el piloto). Si no, de pie mirando a -Y."""
    cu = bpy.data.curves.new(nombre + "_c", 'FONT')
    cu.body = cadena
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.size = alto
    cu.extrude = extruido
    ob = bpy.data.objects.new(nombre + "_t", cu)
    coleccion.objects.link(ob)
    ob.location = (x, y, z)
    if tumbado:
        ob.rotation_euler = (0.0, 0.0, giro)
    else:
        ob.rotation_euler = (math.pi / 2, 0.0, giro)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(ob.evaluated_get(dg))
    mw = ob.matrix_world.copy()
    bpy.data.objects.remove(ob)
    bpy.data.curves.remove(cu)
    me.transform(mw)
    me.materials.clear()
    me.materials.append(mat)
    res = bpy.data.objects.new(nombre, me)
    coleccion.objects.link(res)
    return res


def vacio(nombre, x, y, z, coleccion, props=None):
    e = bpy.data.objects.new(nombre, None)
    e.location = (x, y, z)
    e.empty_display_size = 0.5
    coleccion.objects.link(e)
    for k, v in (props or {}).items():
        e[k] = v
    return e


def a_godot(x, y, z):
    return [round(x, 3), round(z, 3), round(-y, 3)]


# ------------------------------------------------------------------ el modelo
def importa(cfg):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=os.path.join(ASSETS, cfg["fuente"] + ".glb"))
    col = bpy.context.scene.collection
    fuera = []
    for o in list(bpy.context.scene.objects):
        if any(o.name.startswith(p) for p in cfg["quita"]):
            fuera.append(o)
        for pref, mat in cfg.get("quita_material", {}).items():
            if o.type == 'MESH' and o.name.startswith(pref) and any(m and m.name == mat for m in o.data.materials):
                fuera.append(o)
        # la camara y el objetivo de la maqueta tampoco son del juego
        if o.type in ('CAMERA', 'LIGHT') or o.name.startswith("CamTarget"):
            fuera.append(o)
    for o in set(fuera):
        bpy.data.objects.remove(o, do_unlink=True)
    # Menos triangulos donde la maqueta derrochaba (los anillos de las cupulas
    # de la colonia eran 55 000 de sus 93 000).
    dg = bpy.context.evaluated_depsgraph_get()
    for o in list(bpy.context.scene.objects):
        if o.type != 'MESH':
            continue
        for pref, ratio in cfg["decima"].items():
            if o.name.startswith(pref) and len(o.data.polygons) > 200:
                mod = o.modifiers.new("dec", 'DECIMATE')
                mod.ratio = ratio
                dg = bpy.context.evaluated_depsgraph_get()
                nuevo = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
                o.modifiers.clear()
                viejo = o.data
                o.data = nuevo
                if viejo.users == 0:
                    bpy.data.meshes.remove(viejo)
    if cfg["elevar"]:
        for o in bpy.context.scene.objects:
            if o.parent is None:
                o.location.z += cfg["elevar"]
    bpy.context.view_layer.update()
    return col


def caja_mundo(o):
    mn = Vector((1e9,) * 3)
    mx = Vector((-1e9,) * 3)
    for c in o.bound_box:
        w = o.matrix_world @ Vector(c)
        for i in range(3):
            mn[i] = min(mn[i], w[i])
            mx[i] = max(mx[i], w[i])
    return mn, mx


def colisiones_del_edificio():
    """Cajas de colision de lo que el piloto no debe atravesar: toda pieza del
    modelo original que toca el suelo y tiene algo de altura. Las contenidas en
    otra se descartan."""
    cajas = []
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        mn, mx = caja_mundo(o)
        alto = mx.z - max(mn.z, 0.0)
        if mn.z > 1.6 or alto < 0.45:
            continue
        if (mx.x - mn.x) < 0.25 and (mx.y - mn.y) < 0.25:
            continue
        cajas.append([mn.x, mn.y, max(mn.z, 0.0), mx.x, mx.y, mx.z])
    cajas.sort(key=lambda c: -(c[3] - c[0]) * (c[4] - c[1]) * (c[5] - c[2]))
    fuera = []
    for c in cajas:
        dentro = any(k[0] - 0.05 <= c[0] and k[1] - 0.05 <= c[1] and k[2] - 0.05 <= c[2] and
                     k[3] + 0.05 >= c[3] and k[4] + 0.05 >= c[4] and k[5] + 0.05 >= c[5] for k in fuera)
        if not dentro:
            fuera.append(c)
    return fuera


def edificio_bbox():
    mn = Vector((1e9,) * 3)
    mx = Vector((-1e9,) * 3)
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        a, b = caja_mundo(o)
        for i in range(3):
            mn[i] = min(mn[i], a[i])
            mx[i] = max(mx[i], b[i])
    return mn, mx


# ------------------------------------------------------------------ el kit
def franja_peligro(M, x0, y0, x1, y1, z, ancho, iA, iN, paso=0.5):
    """Borde de peligro: bloques alternos amarillo/negro a lo largo de un
    segmento. Geometria y no textura: el exportador glTF no se lleva los
    nodos procedurales."""
    L = math.hypot(x1 - x0, y1 - y0)
    n = max(1, int(L / paso))
    g = math.atan2(y1 - y0, x1 - x0)
    for k in range(n):
        t = (k + 0.5) / n
        M.caja(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t, z, L / n, ancho, 0.012, iA if k % 2 == 0 else iN, g)


def recuadro(M, cx, cy, sx, sy, z, grosor, i):
    M.caja(cx, cy - sy / 2 + grosor / 2, z, sx, grosor, 0.01, i)
    M.caja(cx, cy + sy / 2 - grosor / 2, z, sx, grosor, 0.01, i)
    M.caja(cx - sx / 2 + grosor / 2, cy, z, grosor, sy - 2 * grosor, 0.01, i)
    M.caja(cx + sx / 2 - grosor / 2, cy, z, grosor, sy - 2 * grosor, 0.01, i)


def monta_kit(cfg, col, mats):
    bmn, bmx = edificio_bbox()
    colis = colisiones_del_edificio()
    ocupado = [caja_mundo(o) for o in bpy.context.scene.objects if o.type == 'MESH']

    def libre(x0, y0, x1, y1, margen=1.5):
        for a, b in ocupado:
            if a.x < x1 + margen and b.x > x0 - margen and a.y < y1 + margen and b.y > y0 - margen:
                return False
        return True

    def libre_circulo(x, y, r):
        for a, b in ocupado:
            dx = max(a.x - x, 0.0, x - b.x)
            dy = max(a.y - y, 0.0, y - b.y)
            if dx * dx + dy * dy < r * r:
                return False
        return True

    L = [mats[k] for k in ("placa", "hormigon", "pista", "blanco", "amarillo", "negro", "acero",
                           "grafito", "naranja", "chapa", "puerta", "madera", "cont_azul",
                           "cont_rojo", "cont_verde", "cian", "ambar", "foco", "manga")]
    I = {k: n for n, k in enumerate(("placa", "hormigon", "pista", "blanco", "amarillo", "negro", "acero",
                                     "grafito", "naranja", "chapa", "puerta", "madera", "cont_azul",
                                     "cont_rojo", "cont_verde", "cian", "ambar", "foco", "manga"))}
    M = Malla(L)
    datos = {"ranuras": [], "bahias": [], "colisiones": []}

    cols, filas = cfg["cols"], cfg["filas"]
    W = cols * PASO_RANURA + 1.2
    D = filas * PASO_RANURA + 1.6
    fy = bmn.y - 1.8                       # linea del frente del edificio
    cx = 0.0

    # --- MUELLE DE EXPEDICION: placa, borde de peligro, ranuras con pale
    M.caja(cx, fy - D / 2, 0.0, W, D, 0.02, I["placa"])
    franja_peligro(M, cx - W / 2, fy - D + 0.12, cx + W / 2, fy - D + 0.12, 0.02, 0.24, I["amarillo"], I["negro"])
    franja_peligro(M, cx - W / 2 + 0.12, fy - D, cx - W / 2 + 0.12, fy, 0.02, 0.24, I["amarillo"], I["negro"])
    franja_peligro(M, cx + W / 2 - 0.12, fy - D, cx + W / 2 - 0.12, fy, 0.02, 0.24, I["amarillo"], I["negro"])
    n = 0
    for f in range(filas):
        for c in range(cols):
            x = cx - (cols - 1) * PASO_RANURA / 2 + c * PASO_RANURA
            y = fy - 1.2 - PASO_RANURA / 2 - f * PASO_RANURA + 0.4
            recuadro(M, x, y, LADO_RANURA, LADO_RANURA, 0.02, 0.07, I["amarillo"])
            # pale fijo: tres largueros y cinco tablas
            for k in (-1, 0, 1):
                M.caja(x, y + k * 0.5, 0.02, PALE[0], 0.12, 0.08, I["madera"])
            for k in range(5):
                M.caja(x - 0.5 + k * 0.25, y, 0.10, 0.2, PALE[1], 0.04, I["madera"])
            n += 1
            texto(str(n), x, y - LADO_RANURA / 2 - 0.22, 0.035, 0.32, mats["blanco"], col, "num_ranura_%d" % n,
                  tumbado=True)
            datos["ranuras"].append({"n": n, "pos": a_godot(x, y, PALE[2])})
    # portico con cartel sobre el fondo del muelle, dos focos colgados
    for s in (-1, 1):
        M.caja(cx + s * (W / 2 + 0.2), fy - 0.3, 0.0, 0.35, 0.35, 5.0, I["grafito"])
        M.caja(cx + s * (W / 2 + 0.2), fy - 0.3, 0.0, 0.5, 0.5, 0.3, I["amarillo"])
        datos["colisiones"].append([cx + s * (W / 2 + 0.2) - 0.18, fy - 0.48, 0.0, cx + s * (W / 2 + 0.2) + 0.18, fy - 0.12, 5.0])
    M.caja(cx, fy - 0.3, 4.6, W + 0.9, 0.45, 0.6, I["naranja"])
    M.caja(cx, fy - 0.54, 4.72, W * 0.7, 0.03, 0.36, I["negro"])
    texto("EXPEDICIÓN", cx, fy - 0.57, 4.9, 0.3, mats["ambar"], col, "cartel_expedicion")
    for s in (-0.3, 0.3):
        M.caja(cx + s * W, fy - 0.8, 4.35, 0.5, 0.3, 0.2, I["grafito"])
        M.caja(cx + s * W, fy - 0.8, 4.32, 0.42, 0.24, 0.04, I["foco"])

    # --- TERMINAL DE CONTRATOS, en la esquina izquierda del muelle
    tx, ty = cx - W / 2 - 1.2, fy - 1.4
    M.caja(tx, ty, 0.0, 0.9, 0.6, 1.05, I["grafito"])
    M.caja(tx, ty - 0.08, 1.05, 0.95, 0.5, 0.12, I["naranja"])
    M.caja(tx, ty, 1.15, 0.12, 0.12, 0.9, I["acero"])
    M.caja(tx, ty + 0.3, 2.1, 1.3, 0.1, 0.5, I["naranja"])
    texto("CONTRATOS", tx, ty + 0.24, 2.35, 0.2, mats["cian"], col, "cartel_contratos")
    pant = Malla([mats["pantalla"], mats["grafito"]])
    pant.caja(tx, ty - 0.02, 1.25, 0.8, 0.06, 0.55, 1, giro=0.0)
    pant.caja(tx, ty - 0.06, 1.3, 0.72, 0.02, 0.45, 0)
    pant.objeto("PT_pantalla_terminal", col)
    datos["terminal"] = {"pos": a_godot(tx, ty - 0.9, 0.0), "mira": a_godot(tx, ty, 1.4)}
    datos["colisiones"].append([tx - 0.45, ty - 0.3, 0.0, tx + 0.45, ty + 0.3, 1.6])

    # --- MUELLE DE RECEPCION: almacen con puertas enrollables y bahias
    nb = cfg["bahias"]
    wal = nb * ANCHO_BAHIA + 0.6
    # El almacen va pegado al muelle y se desliza hacia +X hasta no pisar el
    # edificio: en la colonia, ponerlo mas alla de todo el modelo lo dejaba a
    # cuarenta metros de las ranuras.
    y_frente = fy + 0.5
    xs = cx + W / 2 + 3.0
    while not libre(xs, y_frente, xs + wal, y_frente + FONDO_ALMACEN):
        xs += 0.5
    M.caja(xs + wal / 2, y_frente + FONDO_ALMACEN / 2, 0.0, wal, FONDO_ALMACEN, ALTO_ALMACEN, I["chapa"])
    M.caja(xs + wal / 2, y_frente + FONDO_ALMACEN / 2, ALTO_ALMACEN, wal + 0.4, FONDO_ALMACEN + 0.4, 0.25, I["grafito"])
    M.caja(xs + wal / 2, y_frente - 0.05, 0.0, wal + 0.1, 0.1, 0.35, I["amarillo"])
    for k in range(int(wal / 0.8)):                      # nervios de la chapa
        M.caja(xs + 0.4 + k * 0.8, y_frente - 0.03, 0.35, 0.08, 0.06, ALTO_ALMACEN - 0.35, I["grafito"])
    datos["colisiones"].append([xs, y_frente, 0.0, xs + wal, y_frente + FONDO_ALMACEN, ALTO_ALMACEN + 0.25])
    texto("RECEPCIÓN DE MERCANCÍA", xs + wal / 2, y_frente - 0.12, ALTO_ALMACEN - 0.55, 0.36,
          mats["blanco"], col, "cartel_recepcion")
    luces = []
    for b in range(nb):
        bx = xs + 0.3 + ANCHO_BAHIA / 2 + b * ANCHO_BAHIA
        by = y_frente - 0.5 - FONDO_BAHIA / 2
        # puerta enrollable con lamas
        M.caja(bx, y_frente - 0.06, 0.0, 3.4, 0.08, 3.6, I["puerta"])
        for k in range(12):
            M.caja(bx, y_frente - 0.11, 0.15 + k * 0.29, 3.4, 0.03, 0.05, I["grafito"])
        M.caja(bx, y_frente - 0.1, 3.6, 3.8, 0.25, 0.35, I["naranja"])
        texto("ALMACÉN %d" % (b + 1), bx, y_frente - 0.25, 4.25, 0.28, mats["blanco"], col, "cartel_bahia_%d" % (b + 1))
        # luz de estado: material PROPIO por bahia, asi el cliente la tine de
        # verde cuando es la de tu contrato
        lm = material("PT_luz_bahia_%d" % (b + 1), (1.0, 0.6, 0.15), 0.3, 0.0, (1.0, 0.55, 0.1), 5.0)
        lz = Malla([lm])
        lz.caja(bx + 1.95, y_frente - 0.14, 3.0, 0.22, 0.12, 0.22, 0)
        luces.append(lz.objeto("PT_luz_bahia_%d" % (b + 1), col))
        # recuadro, numero grande y arco de escaner a la entrada
        recuadro(M, bx, by, ANCHO_BAHIA - 0.6, FONDO_BAHIA, 0.02, 0.12, I["blanco"])
        franja_peligro(M, bx - (ANCHO_BAHIA - 0.6) / 2, by - FONDO_BAHIA / 2 - 0.2,
                       bx + (ANCHO_BAHIA - 0.6) / 2, by - FONDO_BAHIA / 2 - 0.2, 0.02, 0.2,
                       I["amarillo"], I["negro"])
        texto(str(b + 1), bx, by - 0.6, 0.035, 1.6, mats["amarillo"], col, "num_bahia_%d" % (b + 1), tumbado=True)
        for s in (-1, 1):
            M.caja(bx + s * 1.85, by - FONDO_BAHIA / 2, 0.0, 0.16, 0.16, 3.2, I["acero"])
            M.caja(bx + s * 1.85, by - FONDO_BAHIA / 2, 0.4, 0.06, 0.18, 2.4, I["cian"])
            datos["colisiones"].append([bx + s * 1.85 - 0.08, by - FONDO_BAHIA / 2 - 0.08, 0.0,
                                        bx + s * 1.85 + 0.08, by - FONDO_BAHIA / 2 + 0.08, 3.2])
        M.caja(bx, by - FONDO_BAHIA / 2, 3.2, 3.86, 0.2, 0.18, I["acero"])
        M.caja(bx, by - FONDO_BAHIA / 2 - 0.11, 3.24, 3.4, 0.02, 0.08, I["cian"])
        # el rectangulo util va en coordenadas de Godot: centro y medidas
        c = a_godot(bx, by, 0.0)
        datos["bahias"].append({"n": b + 1, "centro": c, "ancho": round(ANCHO_BAHIA - 0.6, 3),
                                "fondo": round(FONDO_BAHIA, 3)})

    # --- PISTA DE ATERRIZAJE, con pasarela hasta la terminal
    # Lo que ya ocupa el kit (el muelle con su terminal y el almacen con sus
    # bahias) tambien cuenta: la nave posada no puede taparlo.
    ocupado.append((Vector((tx - 0.6, fy - D - 0.3, 0)), Vector((cx + W / 2 + 0.6, fy, 5))))
    ocupado.append((Vector((xs, y_frente - 0.9 - FONDO_BAHIA, 0)), Vector((xs + wal, y_frente + FONDO_ALMACEN, 5))))
    # El sitio libre mas cercano a la terminal: delante del muelle o a su
    # izquierda (en la rejilla, el primero que deja HOLGURA_NAVE sin pisar nada).
    R = PISTA_RADIO
    Hn = HOLGURA_NAVE
    mejor = None
    for iy in range(0, 90):
        cy_ = fy - D - 1.0 - iy * 1.0
        for ix in range(0, 140):
            for sx in (-1, 1):
                cx_ = tx + sx * ix * 1.0
                d = math.hypot(cx_ - tx, cy_ - ty)
                if mejor is not None and d >= mejor[0]:
                    continue
                if libre_circulo(cx_, cy_, Hn):
                    mejor = (d, cx_, cy_)
    px, py = mejor[1], mejor[2]
    M.cil(px, py, 0.0, R, 0.03, I["pista"], lados=64)
    M.anillo(px, py, 0.03, R - 0.7, R - 0.35, 0.01, I["amarillo"])
    M.anillo(px, py, 0.03, R * 0.62 - 0.12, R * 0.62, 0.01, I["blanco"])
    h = R * 0.36
    M.caja(px - h * 0.55, py, 0.03, 0.34, h * 1.6, 0.01, I["blanco"])
    M.caja(px + h * 0.55, py, 0.03, 0.34, h * 1.6, 0.01, I["blanco"])
    M.caja(px, py, 0.03, h * 1.1, 0.34, 0.01, I["blanco"])
    balizas = []
    for k in range(12):
        a = 2 * math.pi * k / 12
        bz = Malla([mats["rojo"], mats["grafito"]])
        bz.cil(px + math.cos(a) * (R + 0.35), py + math.sin(a) * (R + 0.35), 0.0, 0.14, 0.08, 1, lados=8)
        bz.cil(px + math.cos(a) * (R + 0.35), py + math.sin(a) * (R + 0.35), 0.08, 0.08, 0.12, 0, lados=8)
        balizas.append(bz.objeto("PT_baliza_%02d" % k, col))
    # pasarela con luces de guia, en linea recta del borde de la pista a la
    # terminal de contratos
    ang = math.atan2(ty - py, tx - px)
    ux, uy = math.cos(ang), math.sin(ang)
    x0, y0 = px + ux * (R - 0.3), py + uy * (R - 0.3)
    x1, y1 = tx - ux * 1.4, ty - uy * 1.4
    largo = math.hypot(x1 - x0, y1 - y0)
    if largo > 0.5:
        M.caja((x0 + x1) / 2, (y0 + y1) / 2, 0.0, largo, 2.2, 0.025, I["hormigon"], ang)
        for k in range(int(largo / 1.6) + 1):
            for s in (-1, 1):
                M.cil(x0 + ux * (0.4 + k * 1.6) - uy * s * 1.2, y0 + uy * (0.4 + k * 1.6) + ux * s * 1.2,
                      0.0, 0.07, 0.1, I["cian"], lados=6)
    # manga de viento
    mx_, my_ = px - R - 1.6, py + R * 0.55
    M.cil(mx_, my_, 0.0, 0.07, 5.5, I["acero"], lados=8)
    M.cil(mx_ + 0.9, my_, 5.2, 0.32, 1.6, I["manga"], lados=10, r2=0.14)
    datos["colisiones"].append([mx_ - 0.1, my_ - 0.1, 0.0, mx_ + 0.1, my_ + 0.1, 5.5])
    datos["pista"] = {"centro": a_godot(px, py, 0.0), "radio": R}
    ocupado.append((Vector((px - Hn, py - Hn, 0)), Vector((px + Hn, py + Hn, 5))))

    # --- FOCOS en las esquinas del muelle y atrezzo de carga
    for s in (-1, 1):
        fx, fy2 = cx + s * (W / 2 + 0.9), fy - D - 0.8
        M.cil(fx, fy2, 0.0, 0.12, 7.0, I["grafito"], lados=8)
        M.caja(fx, fy2, 0.0, 0.6, 0.6, 0.35, I["amarillo"])
        M.caja(fx - s * 0.3, fy2 + 0.3, 6.9, 0.8, 0.5, 0.35, I["grafito"])
        M.caja(fx - s * 0.3, fy2 + 0.3, 6.86, 0.7, 0.42, 0.04, I["foco"])
        datos["colisiones"].append([fx - 0.3, fy2 - 0.3, 0.0, fx + 0.3, fy2 + 0.3, 7.0])
        # bolardo
        M.cil(cx + s * (W / 2 - 0.3), fy - D - 0.35, 0.0, 0.16, 0.8, I["amarillo"], lados=10)
    # contenedores apilados junto al almacen, en la franja de delante
    kx, ky = xs + wal + 2.2, y_frente - 3.2
    for j, (dz, m) in enumerate(((0.0, "cont_azul"), (2.6, "cont_rojo"))):
        M.caja(kx, ky, dz, 2.44, 6.0, 2.59, I[m])
        for k in range(9):
            M.caja(kx - 1.23, ky - 2.8 + k * 0.7, dz + 0.1, 0.03, 0.12, 2.39, I["grafito"])
    M.caja(kx, ky + 6.4, 0.0, 2.44, 6.0, 2.59, I["cont_verde"])
    if not libre(kx - 1.25, ky + 3.4, kx + 1.25, ky + 9.4, 0.3):
        print("AVISO: el contenedor verde pisa el edificio en", cfg["tipo"])
    datos["colisiones"].append([kx - 1.25, ky - 3.0, 0.0, kx + 1.25, ky + 3.0, 5.2])
    datos["colisiones"].append([kx - 1.25, ky + 3.4, 0.0, kx + 1.25, ky + 9.4, 2.6])
    ocupado.append((Vector((kx - 1.25, ky - 3.0, 0)), Vector((kx + 1.25, ky + 9.4, 5.2))))
    # pales vacios apilados y una carretilla de mano
    for k in range(4):
        M.caja(xs - 1.2, y_frente - 1.8, k * 0.15, 1.2, 1.2, 0.13, I["madera"])
    cx2, cy2 = xs - 1.4, y_frente - 3.6
    M.caja(cx2, cy2, 0.08, 0.6, 0.06, 1.2, I["acero"])
    M.caja(cx2, cy2 - 0.25, 0.08, 0.6, 0.5, 0.04, I["acero"])
    for s in (-1, 1):
        M.cil(cx2 + s * 0.28, cy2 + 0.04, 0.0, 0.12, 0.1, I["grafito"], lados=10)

    kit = M.objeto("Kit_muelle", col)

    # --- anclas para el cliente
    vacio("PT_terminal", tx, ty - 0.9, 0.0, col)
    vacio("PT_pista", px, py, 0.0, col, {"radio": R})
    for r in datos["ranuras"]:
        pass

    # colisiones: las del edificio original + las del kit, en Godot
    todas = colis + datos["colisiones"]
    datos["colisiones"] = []
    for c in todas:
        a = a_godot((c[0] + c[3]) / 2, (c[1] + c[4]) / 2, (c[2] + c[5]) / 2)
        datos["colisiones"].append({"c": a, "t": [round(c[3] - c[0], 3), round(c[5] - c[2], 3), round(c[4] - c[1], 3)]})

    # huella: la distancia mas lejana de cualquier vertice al origen, mas
    # margen, y como poco hasta el pie de la rampa de la nave en la pista
    # (HOLGURA_RAMPA). Por vertices y no por cajas envolventes: el kit es
    # una sola malla y su caja inflaba la plataforma -y con ella el desnivel
    # de terreno que tiene que salvar- en decenas de metros.
    lejos = 0.0
    for o in bpy.context.scene.objects:
        if o.type != 'MESH':
            continue
        mw = o.matrix_world
        for v in o.data.vertices:
            w = mw @ v.co
            lejos = max(lejos, math.hypot(w.x, w.y))
    datos["huella"] = round(max(lejos + 4.0, math.hypot(px, py) + HOLGURA_RAMPA), 2)
    datos["frente"] = round(-fy, 3)
    return datos, balizas, luces


# ------------------------------------------------------------------ foto
def foto(cfg, datos):
    esc = bpy.context.scene
    for motor in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            esc.render.engine = motor
            break
        except TypeError:
            continue
    esc.render.resolution_x = 1280
    esc.render.resolution_y = 720
    mundo = bpy.data.worlds.new("cielo")
    mundo.use_nodes = True
    mundo.node_tree.nodes["Background"].inputs[0].default_value = (0.20, 0.26, 0.36, 1.0)
    mundo.node_tree.nodes["Background"].inputs[1].default_value = 0.6
    esc.world = mundo
    # suelo provisional solo para la foto (no se exporta)
    me = bpy.data.meshes.new("suelo_foto")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=1, y_segments=1, size=datos["huella"] * 1.3)
    bm.to_mesh(me)
    bm.free()
    me.materials.append(material("foto_suelo", (0.18, 0.14, 0.10), 0.95))
    s = bpy.data.objects.new("suelo_foto", me)
    esc.collection.objects.link(s)
    sol = bpy.data.lights.new("sol", 'SUN')
    sol.energy = 2.6
    so = bpy.data.objects.new("sol", sol)
    so.rotation_euler = (math.radians(50), 0.0, math.radians(35))
    esc.collection.objects.link(so)
    cam = bpy.data.cameras.new("cam")
    cam.lens = 28
    co = bpy.data.objects.new("cam", cam)
    r = datos["huella"]
    co.location = (r * 0.55, -r * 1.25, r * 0.75)
    esc.collection.objects.link(co)
    obj = bpy.data.objects.new("mira", None)
    obj.location = (0.0, -r * 0.2, 0.0)
    esc.collection.objects.link(obj)
    t = co.constraints.new('TRACK_TO')
    t.target = obj
    esc.camera = co
    esc.render.filepath = os.path.join(PREVIEWS, "puesto_%s_preview.png" % cfg["tipo"])
    bpy.ops.render.render(write_still=True)
    for o in (s, so, co, obj):
        bpy.data.objects.remove(o, do_unlink=True)


def fusiona():
    """Todo lo estatico en UNA malla (una superficie por material): la
    maqueta traia 130-320 objetos sueltos, o sea otras tantas llamadas de
    dibujo por puesto. Se quedan sueltos los PT_*, que el cliente anima o
    tine (balizas, luces de bahia, pantalla)."""
    objs = [o for o in bpy.context.scene.objects if o.type == 'MESH' and not o.name.startswith("PT_")]
    if len(objs) < 2:
        return
    activo = objs[0]
    with bpy.context.temp_override(active_object=activo, object=activo,
                                   selected_objects=objs, selected_editable_objects=objs):
        bpy.ops.object.join()
    activo.name = "Puesto_estatico"


def exporta(cfg):
    ruta = os.path.join(SALIDA, "puesto_%s.glb" % cfg["tipo"])
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_extras=True, export_lights=False,
                              export_cameras=False)
    return ruta


def tris():
    n = 0
    for o in bpy.context.scene.objects:
        if o.type == 'MESH':
            n += sum(len(p.vertices) - 2 for p in o.data.polygons)
    return n


def main():
    manifiesto = {"version": 1, "nota": "GENERADO por blender/puestos_carga.py: no editar a mano",
                  "tipos": {}}
    for cfg in PUESTOS:
        col = importa(cfg)
        mats = materiales()
        datos, balizas, luces = monta_kit(cfg, col, mats)
        n = tris()
        fusiona()
        exporta(cfg)
        if HAZ_PREVIEW:
            foto(cfg, datos)
        datos.update({"modelo": "res://assets/puestos/puesto_%s.glb" % cfg["tipo"],
                      "nombre": cfg["nombre"], "triangulos": n,
                      "balizas": len(balizas), "nBahias": cfg["bahias"]})
        manifiesto["tipos"][cfg["tipo"]] = datos
        print("PUESTO %s: %d triangulos, %d ranuras, %d bahias, %d colisiones, huella %.1f m"
              % (cfg["tipo"], n, len(datos["ranuras"]), len(datos["bahias"]), len(datos["colisiones"]),
                 datos["huella"]))
    with open(MANIFIESTO, "w", encoding="utf-8") as f:
        json.dump(manifiesto, f, ensure_ascii=False, indent=1)
    print("MANIFIESTO", MANIFIESTO)


main()
