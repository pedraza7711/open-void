# VISTA DE UN ASENTAMIENTO DEL MAR en Blender, sin arrancar el juego: monta el plano que escribe
# server/tests/pueblo_mar_prueba.js con las piezas del kit YA CONSTRUIDAS en la escena (copias que
# comparten malla), pone el mar en calma a -CUBIERTA, sol y cielo, y saca fotos.
#   Por el MCP (con el kit construido: ns["construye_todo"]() de tools/blender_pueblo_mar_kit.py):
#     PLANO = r"C:\...\mar.json"; VISTAS = [("nombre", (x, y, z), (mx, my, mz), lente), ...]
#     SALIDA = r"C:\...\carpeta"; NOCHE = False
#     exec(open(r"E:\naves mmo\tools\blender_pueblo_mar_vista.py", encoding="utf-8").read())
# Coordenadas de las vistas en ejes de GODOT del marco del puesto (y arriba).
import bpy
import json
import math
import os
from mathutils import Vector

G = globals()
datos = json.load(open(G["PLANO"], encoding="utf-8"))
sc = bpy.context.scene


def g2b(x, y, z):
    return Vector((x, -z, y))


# fuera la vista anterior; las piezas del kit, ocultas en el render
for o in list(bpy.data.objects):
    if o.name.startswith("_vm"):
        bpy.data.objects.remove(o, do_unlink=True)
for o in sc.collection.objects:
    o.hide_render = True
col = bpy.data.collections.get("_vm_pueblo") or bpy.data.collections.new("_vm_pueblo")
if col.name not in sc.collection.children:
    sc.collection.children.link(col)
for o in list(col.objects):
    bpy.data.objects.remove(o, do_unlink=True)

# el color de vertice en el material unido
for m in bpy.data.materials:
    if m.use_nodes and m.name.endswith("_unido"):
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
        at.name = "_col"
        at.layer_name = "Col"
        nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])


def copia(n, x, y, z, a=0.0, s=1.0):
    src = bpy.data.objects.get(n)
    if src is None:
        return None
    ob = bpy.data.objects.new("_vm_" + n, src.data)
    col.objects.link(ob)
    ob.location = g2b(x, y, z)
    ob.rotation_euler = (0, 0, -a)
    ob.scale = (s, s, s)
    return ob


faltan = set()
for p in datos["piezas"]:
    a = p.get("a", p.get("r", 0) * math.pi / 2)
    if copia(p["n"], p["x"], p.get("y", 0.0), p["z"], a, p.get("s", 1.0)) is None:
        faltan.add(p["n"])
# la vida: las barcas y drones en su primer punto
for v in datos.get("vida", {}).get("barcos", []) + datos.get("vida", {}).get("drones", []) + datos.get("vida", {}).get("trineos", []):
    r = v["ruta"]
    if len(r) > 1:
        a = math.atan2(r[1][0] - r[0][0], -(r[1][2] - r[0][2]))
        copia(v["n"], r[0][0], r[0][1], r[0][2], a)

# el mar
cub = datos.get("cubierta", 2.2)
S = 900.0
me = bpy.data.meshes.new("_vm_mar")
me.from_pydata([(-S, -S, -cub), (S, -S, -cub), (S, S, -cub), (-S, S, -cub)], [], [(0, 1, 2, 3)])
mar = bpy.data.objects.new("_vm_mar", me)
sc.collection.objects.link(mar)
mm = bpy.data.materials.get("_vm_mar_m") or bpy.data.materials.new("_vm_mar_m")
mm.use_nodes = True
b = mm.node_tree.nodes["Principled BSDF"]
b.inputs["Base Color"].default_value = (0.02, 0.32, 0.40, 1)
b.inputs["Roughness"].default_value = 0.15
me.materials.append(mm)
# fondo marino claro, un poco por debajo (el turquesa de las laminas)
me2 = bpy.data.meshes.new("_vm_fondo")
me2.from_pydata([(-S, -S, -cub - 6), (S, -S, -cub - 6), (S, S, -cub - 6), (-S, S, -cub - 6)], [], [(0, 1, 2, 3)])
fo = bpy.data.objects.new("_vm_fondo", me2)
sc.collection.objects.link(fo)

# sol y cielo
noche = G.get("NOCHE", False)
sol = bpy.data.objects.new("_vm_sol", bpy.data.lights.new("_vm_sol", "SUN"))
sol.data.energy = 0.25 if noche else 3.4
sol.rotation_euler = (math.radians(48), 0, math.radians(140))
sc.collection.objects.link(sol)
w = sc.world or bpy.data.worlds.new("Mundo")
sc.world = w
w.use_nodes = True
bg = w.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (0.03, 0.04, 0.10, 1) if noche else (0.50, 0.70, 0.92, 1)
bg.inputs["Strength"].default_value = 0.4 if noche else 1.0

cam = bpy.data.objects.new("_vm_cam", bpy.data.cameras.new("_vm_cam"))
sc.collection.objects.link(cam)
sc.camera = cam
sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] else 'BLENDER_EEVEE'
sc.view_settings.view_transform = 'Standard'
sc.view_settings.exposure = G.get("EXPOSICION", -0.3)
sc.render.resolution_x, sc.render.resolution_y = G.get("RES", (1600, 1000))
sc.render.film_transparent = False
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
