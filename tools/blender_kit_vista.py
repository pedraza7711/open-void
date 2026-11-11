# VISTA PREVIA DE UN KIT: coloca unas piezas ya construidas en fila sobre un suelo verde, pone sol,
# cielo y camara, hace que el material unido enseñe el color de vertice ("Col") y renderiza.
#   Por el MCP, despues de construir las piezas:
#     VISTA = {"piezas": ["pt_cabana_a", ...], "salida": r"C:\...\vista.png", "cam": (azimut, elevacion, dist),
#              "hueco": 2.0, "res": (1600, 900), "suelo": (0.30, 0.45, 0.20)}
#     exec(open(r"E:\naves mmo\tools\blender_kit_vista.py", encoding="utf-8").read())
# Las piezas se mueven (no se copian): la vista es solo para mirar.
import bpy
import math
from mathutils import Vector

V = globals().get("VISTA", {})
nombres = V.get("piezas", [])
hueco = V.get("hueco", 2.0)
sc = bpy.context.scene

# fuera lo que no sea de la vista
for o in list(sc.collection.objects):
    if o.name.startswith("_vista"):
        bpy.data.objects.remove(o, do_unlink=True)
for o in sc.collection.objects:
    o.hide_render = o.name not in nombres

# en fila (x de Blender), apoyadas en z = 0
x = 0.0
obs = [bpy.data.objects[n] for n in nombres if n in bpy.data.objects]
anchos = []
for o in obs:
    bb = [o.matrix_world @ Vector(c) for c in o.bound_box] if False else [Vector(c) for c in o.bound_box]
    w = max(c.x for c in bb) - min(c.x for c in bb)
    anchos.append(w)
total = sum(anchos) + hueco * (len(obs) - 1)
x = -total / 2
for o, w in zip(obs, anchos):
    bb = [Vector(c) for c in o.bound_box]
    cx = (max(c.x for c in bb) + min(c.x for c in bb)) / 2
    o.location = (x + w / 2 - cx, 0.0, 0.0)
    o.rotation_euler = (0, 0, 0)
    o.hide_render = False
    x += w + hueco

# el color de vertice en los materiales unidos
for m in bpy.data.materials:
    if not m.use_nodes:
        continue
    if m.name.endswith("_unido") or m.name in ("pb_barro", "pn_unido", "pt_unido", "pn_unido_dentro"):
        nt = m.node_tree
        bsdf = nt.nodes.get("Principled BSDF")
        if bsdf is None:
            continue
        at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
        at.name = "_col"
        at.layer_name = "Col"
        nt.links.new(at.outputs["Color"], bsdf.inputs["Base Color"])

# suelo
me = bpy.data.meshes.new("_vista_suelo")
S = max(60.0, total * 1.5)
me.from_pydata([(-S, -S, -0.02), (S, -S, -0.02), (S, S, -0.02), (-S, S, -0.02)], [], [(0, 1, 2, 3)])
su = bpy.data.objects.new("_vista_suelo", me)
sc.collection.objects.link(su)
ms = bpy.data.materials.get("_vista_suelo_m") or bpy.data.materials.new("_vista_suelo_m")
ms.use_nodes = True
ms.node_tree.nodes["Principled BSDF"].inputs["Base Color"].default_value = (*V.get("suelo", (0.25, 0.40, 0.16)), 1)
su.data.materials.append(ms)

# sol y cielo
sol = bpy.data.objects.new("_vista_sol", bpy.data.lights.new("_vista_sol", "SUN"))
sol.data.energy = V.get("sol", 3.2)
sol.rotation_euler = (math.radians(50), 0, math.radians(35))
sc.collection.objects.link(sol)
w = sc.world or bpy.data.worlds.new("Mundo")
sc.world = w
w.use_nodes = True
bg = w.node_tree.nodes.get("Background")
bg.inputs["Color"].default_value = (*V.get("cielo", (0.55, 0.68, 0.85)), 1)
bg.inputs["Strength"].default_value = V.get("cielo_fuerza", 0.9)

# camara
az, el, dist = V.get("cam", (-30.0, 22.0, total * 0.9 + 12))
cam = bpy.data.objects.new("_vista_cam", bpy.data.cameras.new("_vista_cam"))
sc.collection.objects.link(cam)
alto = V.get("mira_z", 2.0)
d = Vector((math.sin(math.radians(az)) * math.cos(math.radians(el)), -math.cos(math.radians(az)) * math.cos(math.radians(el)), math.sin(math.radians(el))))
cam.location = Vector((0, 0, alto)) + d * dist
cam.rotation_euler = (Vector((0, 0, alto)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
cam.data.lens = V.get("lente", 35)
sc.camera = cam
sc.render.engine = 'BLENDER_EEVEE_NEXT' if 'BLENDER_EEVEE_NEXT' in [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items] else 'BLENDER_EEVEE'
sc.view_settings.view_transform = 'Standard'
sc.view_settings.exposure = V.get("exposicion", -0.3)
sc.render.resolution_x, sc.render.resolution_y = V.get("res", (1600, 900))
sc.render.filepath = V["salida"]
bpy.ops.render.render(write_still=True)
result = {"ok": True, "piezas": [o.name for o in obs]}
