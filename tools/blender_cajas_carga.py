# CAJAS DE CARGA: 3 tallas x 5 categorias = 15 modelos.
#
#   E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_cajas_carga.py"
#
# Salen a client/assets/cajas/caja_<talla>_<categoria>.glb. Las MEDIDAS no se
# deciden aqui: se leen de server/cajas_tallas.json, que es con lo que el
# servidor valida la bodega (apilar, solapes, altura). Si una caja se viera mas
# grande de lo que ocupa, otra se meteria dentro al colocarla.
#
# EJES (Blender, Z arriba): origen en el CENTRO DE LA BASE, frente a -Y (el
# exportador glTF lo deja en +Z de Godot). Todo cabe en la caja de medidas.
#
# Cada categoria tiene que leerse de un vistazo, de dia y de noche, porque
# decide como hay que tratarla:
#   normal       caja de lamas de madera con cantoneras y rotulo
#   fragil       carton reforzado con franjas blancas/rojas y copa pintada
#   refrigerada  contenedor aislado blanco con franja azul encendida
#   peligrosa    bidon/caja amarilla con franjas negras y rombo
#   valiosa      caja blindada gris oscuro con cerradura ambar y remaches
#   mineral      (solo M) caja de acero de la refineria de a bordo: banda clara
#                que el juego tiñe del color del mineral (material cj_banda) y un
#                panel oscuro en cada cara y en la tapa donde el juego pone el
#                logo del mineral (CajasModelos.gd, assets/cajas/logos)
#
#   SOLO=mineral E:/BLENDER/blender.exe -b --python ...   rehace solo esa

import bpy
import bmesh
import json
import math
import os
from mathutils import Vector

SALIDA = r"E:\naves mmo\client\assets\cajas"
TALLAS = json.load(open(r"E:\naves mmo\server\cajas_tallas.json", encoding="utf-8"))["tallas"]
os.makedirs(SALIDA, exist_ok=True)


def material(nombre, color, rug=0.6, metal=0.0, emision=None, fuerza=0.0):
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
    return m


class Malla:
    def __init__(self, mats):
        self.bm = bmesh.new()
        self.mats = mats

    def caja(self, cx, cy, z0, sx, sy, sz, i):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        for v in r["verts"]:
            v.co = Vector((cx + v.co.x * sx, cy + v.co.y * sy, z0 + (v.co.z + 0.5) * sz))
        for f in set(f for v in r["verts"] for f in v.link_faces):
            f.material_index = i

    def cil(self, cx, cy, z0, r, h, i, lados=16, eje='Z'):
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, cap_tris=False, segments=lados,
                                    radius1=r, radius2=r, depth=h)
        for v in res["verts"]:
            x, y, z = v.co.x, v.co.y, v.co.z
            if eje == 'Y':
                x, y, z = x, z, y
            elif eje == 'X':
                x, y, z = z, y, x
            v.co = Vector((cx + x, cy + y, z0 + z + (h / 2 if eje == 'Z' else 0.0)))
        for f in set(f for v in res["verts"] for f in v.link_faces):
            f.material_index = i

    def objeto(self, nombre):
        me = bpy.data.meshes.new(nombre)
        bmesh.ops.recalc_face_normals(self.bm, faces=self.bm.faces[:])
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(nombre, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def texto(cadena, x, y, z, alto, mat, nombre, giro=0.0, tumbado=False):
    cu = bpy.data.curves.new(nombre + "_c", 'FONT')
    cu.body = cadena
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.size = alto
    ob = bpy.data.objects.new(nombre + "_t", cu)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = (x, y, z)
    ob.rotation_euler = (0.0, 0.0, giro) if tumbado else (math.pi / 2, 0.0, giro)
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
    bpy.context.scene.collection.objects.link(res)
    return res


M = {
    "madera": material("cj_madera", (0.36, 0.22, 0.10), 0.85),
    "madera_osc": material("cj_madera_osc", (0.17, 0.10, 0.05), 0.9),
    "acero": material("cj_acero", (0.25, 0.26, 0.28), 0.45, 0.8),
    "acero_osc": material("cj_acero_osc", (0.06, 0.065, 0.075), 0.45, 0.8),
    "carton": material("cj_carton", (0.42, 0.29, 0.15), 0.95),
    "blanco": material("cj_blanco", (0.72, 0.73, 0.72), 0.5),
    "rojo": material("cj_rojo", (0.55, 0.04, 0.03), 0.6),
    "azul_luz": material("cj_azul_luz", (0.2, 0.6, 1.0), 0.3, 0.0, (0.2, 0.65, 1.0), 5.0),
    "escarcha": material("cj_escarcha", (0.78, 0.86, 0.92), 0.25),
    "amarillo": material("cj_amarillo", (0.80, 0.52, 0.03), 0.5, 0.1),
    "negro": material("cj_negro", (0.015, 0.015, 0.015), 0.7),
    "oro": material("cj_oro", (0.83, 0.55, 0.16), 0.3, 1.0),
    "ambar": material("cj_ambar", (1.0, 0.6, 0.1), 0.3, 0.0, (1.0, 0.55, 0.08), 6.0),
    "verde": material("cj_verde", (0.2, 1.0, 0.4), 0.3, 0.0, (0.2, 1.0, 0.35), 4.0),
    "pintura": material("cj_pintura_blanca", (0.80, 0.80, 0.78), 0.7),
    "banda": material("cj_banda", (0.85, 0.85, 0.85), 0.35, 0.2),
    "panel": material("cj_panel", (0.035, 0.038, 0.045), 0.8, 0.1),
}
ORDEN = list(M.keys())
I = {k: n for n, k in enumerate(ORDEN)}


def cantoneras(g, w, d, h, k, mat):
    """Refuerzos en las 8 esquinas (y los largueros verticales)."""
    for sx in (-1, 1):
        for sy in (-1, 1):
            g.caja(sx * (w / 2 - k / 2), sy * (d / 2 - k / 2), 0.0, k + 0.01, k + 0.01, h, I[mat])


def normal(w, d, h, talla):
    g = Malla([M[k] for k in ORDEN])
    g.caja(0, 0, 0.0, w - 0.02, d - 0.02, h, I["madera"])
    # lamas horizontales en las cuatro caras (en relieve 1 cm)
    n = max(3, int(h / 0.16))
    for k in range(n):
        z = 0.03 + k * (h - 0.06) / n
        g.caja(0, 0, z, w, d, (h - 0.06) / n * 0.72, I["madera"])
    cantoneras(g, w, d, h, 0.07, "madera_osc")
    for z in (0.0, h - 0.05):
        g.caja(0, 0, z, w + 0.005, d + 0.005, 0.05, I["madera_osc"])
    return g


def fragil(w, d, h, talla):
    g = Malla([M[k] for k in ORDEN])
    g.caja(0, 0, 0.0, w - 0.01, d - 0.01, h, I["carton"])
    # franjas rojas y blancas horizontales
    for k, m in enumerate(("rojo", "blanco", "rojo")):
        g.caja(0, 0, h * 0.42 + k * h * 0.06, w, d, h * 0.06, I[m])
    cantoneras(g, w, d, h, 0.05, "blanco")
    return g


def refrigerada(w, d, h, talla):
    g = Malla([M[k] for k in ORDEN])
    g.caja(0, 0, 0.0, w - 0.02, d - 0.02, h, I["blanco"])
    g.caja(0, 0, h - 0.06, w, d, 0.06, I["acero"])
    g.caja(0, 0, 0.0, w, d, 0.06, I["acero"])
    # franja azul encendida alrededor
    g.caja(0, 0, h * 0.62, w + 0.01, d + 0.01, 0.035, I["azul_luz"])
    # escarcha en la tapa y manijas laterales
    g.caja(0, 0, h - 0.002, w * 0.8, d * 0.8, 0.01, I["escarcha"])
    for sx in (-1, 1):
        g.caja(sx * (w / 2 + 0.01), 0, h * 0.45, 0.03, d * 0.4, 0.05, I["acero_osc"])
    # panel de temperatura en el frente
    g.caja(0, -d / 2 - 0.005, h * 0.3, w * 0.28, 0.02, h * 0.16, I["acero_osc"])
    g.caja(0, -d / 2 - 0.012, h * 0.33, w * 0.2, 0.01, h * 0.08, I["verde"])
    return g


def peligrosa(w, d, h, talla):
    g = Malla([M[k] for k in ORDEN])
    g.caja(0, 0, 0.0, w - 0.02, d - 0.02, h, I["amarillo"])
    # franjas negras diagonales -aproximadas con bloques escalonados- en la base
    for k in range(int(w / 0.12)):
        if k % 2 == 0:
            x = -w / 2 + 0.06 + k * 0.12
            g.caja(x, 0, 0.0, 0.12, d + 0.005, 0.1, I["negro"])
    cantoneras(g, w, d, h, 0.06, "acero_osc")
    g.caja(0, 0, h - 0.04, w + 0.005, d + 0.005, 0.04, I["acero_osc"])
    return g


def valiosa(w, d, h, talla):
    g = Malla([M[k] for k in ORDEN])
    g.caja(0, 0, 0.0, w - 0.02, d - 0.02, h, I["acero_osc"])
    for z in (0.0, h - 0.06):
        g.caja(0, 0, z, w, d, 0.06, I["acero"])
    cantoneras(g, w, d, h, 0.08, "acero")
    # franja dorada y cerradura
    g.caja(0, 0, h * 0.5, w + 0.008, d + 0.008, 0.03, I["oro"])
    g.caja(0, -d / 2 - 0.01, h * 0.42, 0.14, 0.03, 0.16, I["acero"])
    g.caja(0, -d / 2 - 0.02, h * 0.47, 0.06, 0.01, 0.05, I["ambar"])
    # remaches
    for sx in (-1, 1):
        for sz in (0.2, 0.8):
            g.cil(sx * (w / 2 - 0.12), -d / 2 - 0.004, h * sz, 0.02, 0.01, I["acero"], lados=8, eje='Y')
    return g


def mineral(w, d, h, talla):
    """Caja de mineral refinado: acero cepillado, cantoneras, banda y paneles para el logo."""
    g = Malla([M[k] for k in ORDEN])
    g.caja(0, 0, 0.0, w - 0.03, d - 0.03, h, I["acero"])
    # marcos de la base y de la tapa
    for z in (0.0, h - 0.05):
        g.caja(0, 0, z, w, d, 0.05, I["acero_osc"])
    cantoneras(g, w, d, h, 0.075, "acero_osc")
    # la banda del color del mineral, abajo, alrededor
    g.caja(0, 0, h * 0.12, w - 0.005, d - 0.005, 0.07, I["banda"])
    # paneles del logo: uno por cara, y otro en la tapa
    lado = min(w, h) * 0.52
    zc = h * 0.6
    for sx, sy in ((0, -1), (0, 1), (-1, 0), (1, 0)):
        if sy:
            g.caja(0, sy * (d / 2 - 0.012), zc - lado / 2, lado, 0.012, lado, I["panel"])
        else:
            g.caja(sx * (w / 2 - 0.012), 0, zc - lado / 2, 0.012, lado, lado, I["panel"])
    g.caja(0, 0, h - 0.01, w * 0.56, d * 0.56, 0.012, I["panel"])
    # asas a los lados
    for sx in (-1, 1):
        g.caja(sx * (w / 2 + 0.012), 0, h * 0.62, 0.025, d * 0.36, 0.035, I["acero_osc"])
        for sy in (-1, 1):
            g.caja(sx * (w / 2 + 0.006), sy * d * 0.17, h * 0.58, 0.02, 0.03, 0.08, I["acero_osc"])
    # patas para la horquilla de la transpaleta
    for sx in (-1, 1):
        g.caja(sx * (w / 2 - 0.12), 0, -0.0, 0.16, d - 0.02, 0.045, I["acero_osc"])
    return g


def rotulos(cat, w, d, h, nombre):
    """Rotulos pintados: frente y lateral."""
    objs = []
    et = {"normal": "CARGA", "fragil": "FRÁGIL", "refrigerada": "2-6 °C", "peligrosa": "PELIGRO",
          "valiosa": "VALOR", "mineral": "REFINADO"}[cat]
    col = {"normal": M["pintura"], "fragil": M["rojo"], "refrigerada": M["acero_osc"],
           "peligrosa": M["negro"], "valiosa": M["oro"], "mineral": M["negro"]}[cat]
    if cat == "mineral":
        # pintado sobre la banda, en negro
        alto_b = 0.045
        return [texto(et, 0, -d / 2 - 0.006, h * 0.12 + 0.035, alto_b, col, nombre + "_rot_f"),
                texto(et, w / 2 + 0.006, 0, h * 0.12 + 0.035, alto_b, col, nombre + "_rot_l", giro=math.pi / 2),
                texto(et, 0, d / 2 + 0.006, h * 0.12 + 0.035, alto_b, col, nombre + "_rot_b", giro=math.pi),
                texto(et, -w / 2 - 0.006, 0, h * 0.12 + 0.035, alto_b, col, nombre + "_rot_i", giro=-math.pi / 2)]
    alto_txt = min(h * 0.16, w * 0.14)
    z_txt = h * (0.78 if cat in ("fragil", "valiosa") else 0.7)
    objs.append(texto(et, 0, -d / 2 - 0.013, z_txt, alto_txt, col, nombre + "_rot_f"))
    objs.append(texto(et, w / 2 + 0.013, 0, z_txt, alto_txt, col, nombre + "_rot_l", giro=math.pi / 2))
    if cat == "peligrosa":
        # rombo de mercancia peligrosa en el frente
        g = Malla([M["blanco"], M["rojo"]])
        s = min(w, h) * 0.22
        me = g
        me.caja(0, -d / 2 - 0.012, h * 0.28, s, 0.01, s, 1)
        o = me.objeto(nombre + "_rombo")
        o.rotation_euler = (0.0, math.radians(45), 0.0)
        o.location = (0, 0, 0)
        objs.append(o)
    if cat == "fragil":
        # copa (simbolo de fragil): caliz de dos cajas en la cara lateral
        g = Malla([M["rojo"]])
        s = min(d, h) * 0.18
        g.caja(-w / 2 - 0.012, 0, h * 0.22, 0.01, s * 0.9, s * 0.8, 0)
        g.caja(-w / 2 - 0.012, 0, h * 0.22 - s * 0.55, 0.01, s * 0.14, s * 0.55, 0)
        g.caja(-w / 2 - 0.012, 0, h * 0.22 - s * 0.62, 0.01, s * 0.6, s * 0.08, 0)
        objs.append(g.objeto(nombre + "_copa"))
    return objs


FABRICA = {"normal": normal, "fragil": fragil, "refrigerada": refrigerada, "peligrosa": peligrosa,
           "valiosa": valiosa, "mineral": mineral}
# Lo que no se fabrica en todas las tallas (server/cajas.js, PRODUCTOS.tallas).
SOLO_TALLAS = {"mineral": ("M",)}


def _recrea():
    global M
    M = {
        "madera": material("cj_madera", (0.36, 0.22, 0.10), 0.85),
        "madera_osc": material("cj_madera_osc", (0.17, 0.10, 0.05), 0.9),
        "acero": material("cj_acero", (0.25, 0.26, 0.28), 0.45, 0.8),
        "acero_osc": material("cj_acero_osc", (0.06, 0.065, 0.075), 0.45, 0.8),
        "carton": material("cj_carton", (0.42, 0.29, 0.15), 0.95),
        "blanco": material("cj_blanco", (0.72, 0.73, 0.72), 0.5),
        "rojo": material("cj_rojo", (0.55, 0.04, 0.03), 0.6),
        "azul_luz": material("cj_azul_luz", (0.2, 0.6, 1.0), 0.3, 0.0, (0.2, 0.65, 1.0), 5.0),
        "escarcha": material("cj_escarcha", (0.78, 0.86, 0.92), 0.25),
        "amarillo": material("cj_amarillo", (0.80, 0.52, 0.03), 0.5, 0.1),
        "negro": material("cj_negro", (0.015, 0.015, 0.015), 0.7),
        "oro": material("cj_oro", (0.83, 0.55, 0.16), 0.3, 1.0),
        "ambar": material("cj_ambar", (1.0, 0.6, 0.1), 0.3, 0.0, (1.0, 0.55, 0.08), 6.0),
        "verde": material("cj_verde", (0.2, 1.0, 0.4), 0.3, 0.0, (0.2, 1.0, 0.35), 4.0),
        "pintura": material("cj_pintura_blanca", (0.80, 0.80, 0.78), 0.7),
        "banda": material("cj_banda", (0.85, 0.85, 0.85), 0.35, 0.2),
        "panel": material("cj_panel", (0.035, 0.038, 0.045), 0.8, 0.1),
    }


def main2():
    hechos = 0
    for talla, t in TALLAS.items():
        w, h, d = t["medidas"]
        for cat, fn in FABRICA.items():
            if cat in SOLO_TALLAS and talla not in SOLO_TALLAS[cat]:
                continue
            if os.environ.get("SOLO") and cat != os.environ["SOLO"]:
                continue
            bpy.ops.wm.read_factory_settings(use_empty=True)
            _recrea()
            nombre = "caja_%s_%s" % (talla, cat)
            g = fn(w, d, h, talla)
            cuerpo = g.objeto(nombre)
            objs = [cuerpo] + rotulos(cat, w, d, h, nombre)
            with bpy.context.temp_override(active_object=cuerpo, object=cuerpo,
                                           selected_objects=objs, selected_editable_objects=objs):
                bpy.ops.object.join()
            cuerpo.name = nombre
            bpy.ops.object.select_all(action='SELECT')
            bpy.ops.export_scene.gltf(filepath=os.path.join(SALIDA, nombre + ".glb"), export_format='GLB',
                                      use_selection=True, export_apply=True)
            hechos += 1
    print("HECHAS", hechos)
    # foto de muestra de las quince
    if os.environ.get("PREVIEW", "1") != "0":
        foto()


def foto():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    x = 0.0
    for talla in TALLAS:
        y = 0.0
        for cat in FABRICA:
            if not os.path.exists(os.path.join(SALIDA, "caja_%s_%s.glb" % (talla, cat))):
                continue
            bpy.ops.import_scene.gltf(filepath=os.path.join(SALIDA, "caja_%s_%s.glb" % (talla, cat)))
            for o in bpy.context.selected_objects:
                o.location = (y, x, 0.0)
            y += 1.8
        x += 1.9
    esc = bpy.context.scene
    for motor in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
        try:
            esc.render.engine = motor
            break
        except TypeError:
            continue
    esc.render.resolution_x = 1280
    esc.render.resolution_y = 640
    w = bpy.data.worlds.new("w")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.3, 0.33, 0.38, 1)
    esc.world = w
    sol = bpy.data.lights.new("sol", 'SUN')
    sol.energy = 3.0
    so = bpy.data.objects.new("sol", sol)
    so.rotation_euler = (math.radians(45), 0, math.radians(30))
    esc.collection.objects.link(so)
    cam = bpy.data.cameras.new("c")
    co = bpy.data.objects.new("c", cam)
    co.location = (3.6, -6.5, 4.2)
    co.rotation_euler = (math.radians(58), 0, 0)
    cam.lens = 30
    esc.collection.objects.link(co)
    esc.camera = co
    esc.render.filepath = r"E:\naves mmo\tools\_preview_cajas.png"
    bpy.ops.render.render(write_still=True)


main2()
