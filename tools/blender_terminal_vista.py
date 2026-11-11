# VISTA DE UNA TERMINAL DE VIAJEROS en Blender, sin arrancar el juego: monta el plano que escribe
# server/tests/terminal_prueba.js. Las piezas tp_ las copia de la escena (kit construido con
# tools/blender_pueblo_terminal_kit.py) y las de los otros kits (pinos, cactus, setas, islas y
# barcos del mar) las importa de sus GLB la primera vez. Suelo plano del color del bioma (o el mar
# en calma a -cubierta), sol, cielo y fotos.
#   Por el MCP:
#     PLANO = r"C:\...\terminal.json"; VISTAS = [("nombre", (x, y, z), (mx, my, mz), lente), ...]
#     SALIDA = r"C:\...\carpeta"
#     exec(open(r"E:\naves mmo\tools\blender_terminal_vista.py", encoding="utf-8").read())
# Coordenadas de las vistas en ejes de GODOT del marco de la terminal (y arriba).
import bpy
import json
import math
import os
from mathutils import Vector

G = globals()
datos = json.load(open(G["PLANO"], encoding="utf-8"))
sc = bpy.context.scene
ASSETS = r"E:\naves mmo\client\assets"
CARPETA = {"tp": "terminal", "pm": "pueblo_mar", "pe": "pueblo_exotico", "pt": "pueblo_templado", "pn": "pueblo_nieve", "pb": "pueblo"}
SUELOS = {"pradera": (0.20, 0.36, 0.10), "bosque": (0.16, 0.28, 0.09), "desierto": (0.78, 0.60, 0.34),
          "nieve": (0.86, 0.88, 0.92), "exotico": (0.14, 0.18, 0.14)}


def g2b(x, y, z):
    return Vector((x, -z, y))


for o in list(bpy.data.objects):
    if o.name.startswith("_vt"):
        bpy.data.objects.remove(o, do_unlink=True)
for o in sc.collection.objects:
    o.hide_render = True
col = bpy.data.collections.get("_vt_terminal") or bpy.data.collections.new("_vt_terminal")
if col.name not in sc.collection.children:
    sc.collection.children.link(col)
for o in list(col.objects):
    bpy.data.objects.remove(o, do_unlink=True)
alm = bpy.data.collections.get("_kits_importados") or bpy.data.collections.new("_kits_importados")
if alm.name not in sc.collection.children:
    sc.collection.children.link(alm)
alm.hide_render = True
alm.hide_viewport = True


def malla(n):
    """La malla de una pieza: de la escena (tp_ construido) o importada de su GLB."""
    o = bpy.data.objects.get(n)
    if o is not None and o.type == 'MESH':
        return o.data
    o = bpy.data.objects.get("_imp_" + n)
    if o is not None:
        return o.data
    ruta = os.path.join(ASSETS, CARPETA.get(n[:2], "pueblo"), n + ".glb")
    if not os.path.exists(ruta):
        return None
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=ruta)
    nuevos = [x for x in bpy.data.objects if x not in antes]
    me = None
    for x in nuevos:
        if x.type == 'MESH' and me is None:
            x.name = "_imp_" + n
            for c in list(x.users_collection):
                c.objects.unlink(x)
            alm.objects.link(x)
            x.matrix_world.identity() if False else None
            me = x.data
        elif x.type != 'MESH':
            bpy.data.objects.remove(x, do_unlink=True)
    return me


def copia(n, x, y, z, a=0.0, s=1.0):
    me = malla(n)
    if me is None:
        return None
    ob = bpy.data.objects.new("_vt_" + n, me)
    col.objects.link(ob)
    ob.location = g2b(x, y, z)
    ob.rotation_euler = (0, 0, -a)
    ob.scale = (s, s, s)
    return ob


# el color de vertice en los materiales unidos
for m in bpy.data.materials:
    if m.use_nodes and (m.name.endswith("_unido") or m.name == "pb_barro"):
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
        at.name = "_col"
        at.layer_name = "Col"
        nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])

faltan = set()
for p in datos["piezas"]:
    a = p.get("a", p.get("r", 0) * math.pi / 2)
    if copia(p["n"], p["x"], p.get("y", 0.0), p["z"], a, p.get("s", 1.0)) is None:
        faltan.add(p["n"])
for v in datos.get("vida", {}).get("barcos", []) + datos.get("vida", {}).get("trineos", []):
    r = v["ruta"]
    if len(r) > 1:
        a = math.atan2(r[1][0] - r[0][0], -(r[1][2] - r[0][2]))
        copia(v["n"], r[0][0], r[0][1], r[0][2], a)
# los materiales importados ya: otra pasada
for m in bpy.data.materials:
    if m.use_nodes and (m.name.endswith("_unido") or m.name == "pb_barro"):
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
        at.name = "_col"
        at.layer_name = "Col"
        nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])

mar = datos.get("variante") == "mar"
S = 900.0
yb = -datos.get("cubierta", 2.2) if mar else -0.02
me = bpy.data.meshes.new("_vt_suelo")
me.from_pydata([(-S, -S, yb), (S, -S, yb), (S, S, yb), (-S, S, yb)], [], [(0, 1, 2, 3)])
su = bpy.data.objects.new("_vt_suelo", me)
sc.collection.objects.link(su)
ms = bpy.data.materials.get("_vt_suelo_m") or bpy.data.materials.new("_vt_suelo_m")
ms.use_nodes = True
b = ms.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (0.02, 0.32, 0.40, 1) if mar else (*SUELOS.get(datos.get("variante"), (0.2, 0.35, 0.1)), 1)
b.inputs["Roughness"].default_value = 0.15 if mar else 0.95
me.materials.append(ms)

sol = bpy.data.objects.new("_vt_sol", bpy.data.lights.new("_vt_sol", "SUN"))
sol.data.energy = G.get("SOL", 3.4)
sol.rotation_euler = (math.radians(48), 0, math.radians(140))
sc.collection.objects.link(sol)
w = sc.world or bpy.data.worlds.new("Mundo")
sc.world = w
w.use_nodes = True
bg = w.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.50, 0.70, 0.92, 1)
bg.inputs["Strength"].default_value = 1.0

cam = bpy.data.objects.new("_vt_cam", bpy.data.cameras.new("_vt_cam"))
sc.collection.objects.link(cam)
sc.camera = cam
sc.view_settings.view_transform = 'Standard'
sc.view_settings.exposure = G.get("EXPOSICION", -0.3)
sc.render.resolution_x, sc.render.resolution_y = G.get("RES", (1600, 1000))
hechas = []
for (nombre, pos, mira, lente) in G.get("VISTAS", []):
    cam.location = g2b(*pos)
    cam.rotation_euler = (g2b(*mira) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    cam.data.lens = lente
    cam.data.clip_end = 3000
    sc.render.filepath = os.path.join(G["SALIDA"], nombre + ".png")
    bpy.ops.render.render(write_still=True)
    hechas.append(sc.render.filepath)
result = {"fotos": hechas, "faltan": sorted(faltan), "piezas": len(datos["piezas"])}
