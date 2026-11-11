# VISTA DE UNA RUINA MONTADA: pone las piezas del kit de las ruinas (ya construidas en la escena, ver
# blender_ruinas_kit.py) segun el plano de server/ruinas.js, sobre una malla del terreno de verdad, y
# renderiza. El JSON lo escribe un script de Node (lista de {tipo, plano, alt, P, paso}).
#   Por el MCP:
#     PLANOS = r"C:\...\planos.json"; CUAL = 0; SALIDA = r"C:\...\ruina.png"; CAM = (azimut, elevacion, dist)
#     exec(open(r"E:\naves mmo\tools\blender_ruinas_vista.py", encoding="utf-8").read())
import bpy
import json
import math
from mathutils import Vector

datos = json.load(open(PLANOS, encoding="utf-8"))[globals().get("CUAL", 0)]
sc = bpy.context.scene
for o in list(sc.collection.objects):
    if o.name.startswith("_vr") or o.name.startswith("_vista"):
        bpy.data.objects.remove(o, do_unlink=True)
for o in sc.collection.objects:
    o.hide_render = True
    o.hide_viewport = True

# terreno: (x, z) de Godot -> (x, -z) de Blender, la cota en Z
alt, P, paso = datos["alt"], datos["P"], datos["paso"]
n = len(alt)
vs, fs = [], []
for j in range(n):
    for i in range(n):
        vs.append((-P + i * paso, -(-P + j * paso), alt[j][i]))
for j in range(n - 1):
    for i in range(n - 1):
        a = j * n + i
        fs.append((a, a + n, a + n + 1, a + 1))
me = bpy.data.meshes.new("_vr_suelo")
me.from_pydata(vs, [], fs)
su = bpy.data.objects.new("_vr_suelo", me)
sc.collection.objects.link(su)
ms = bpy.data.materials.get("_vr_suelo_m") or bpy.data.materials.new("_vr_suelo_m")
ms.use_nodes = True
ms.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*globals().get("SUELO", (0.36, 0.33, 0.24)), 1)
su.data.materials.append(ms)

# piezas: copias enlazadas
for k, p in enumerate(datos["plano"]["piezas"]):
    base = bpy.data.objects.get(p["n"])
    if base is None:
        continue
    ob = bpy.data.objects.new("_vr_%03d" % k, base.data)
    s = p.get("s", 1.0)
    ob.location = (p["x"], -p["z"], p["y"])
    ob.rotation_euler = (0, 0, -p["a"])
    ob.scale = (s, s, s)
    sc.collection.objects.link(ob)

# color de vertice en el material unido
for m in bpy.data.materials:
    if m.use_nodes and m.name.endswith("_unido"):
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
        at.name = "_col"
        at.layer_name = "Col"
        nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])

sol = bpy.data.objects.new("_vr_sol", bpy.data.lights.new("_vr_sol", "SUN"))
sol.data.energy = 3.4
sol.rotation_euler = (math.radians(48), 0, math.radians(35))
sc.collection.objects.link(sol)
w = sc.world or bpy.data.worlds.new("Mundo")
sc.world = w
w.use_nodes = True
w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.55, 0.68, 0.85, 1)
w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.8

az, el, dist = globals().get("CAM", (150.0, 40.0, 190.0))
cam = bpy.data.objects.new("_vr_cam", bpy.data.cameras.new("_vr_cam"))
sc.collection.objects.link(cam)
mira = Vector(globals().get("MIRA", (0.0, 0.0, 0.0)))
d = Vector((math.sin(math.radians(az)) * math.cos(math.radians(el)), -math.cos(math.radians(az)) * math.cos(math.radians(el)),
            math.sin(math.radians(el))))
cam.location = mira + d * dist
cam.rotation_euler = (mira - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam.data.lens = globals().get("LENTE", 35)
cam.data.clip_end = 2000
sc.camera = cam
sc.view_settings.view_transform = 'Standard'
sc.view_settings.exposure = -0.3
sc.render.resolution_x, sc.render.resolution_y = globals().get("RES", (1600, 900))
sc.render.filepath = SALIDA
bpy.ops.render.render(write_still=True)
result = {"ok": True, "piezas": len(datos["plano"]["piezas"])}
