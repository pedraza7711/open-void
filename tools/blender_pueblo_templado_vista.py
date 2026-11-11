# Vista de un pueblo TEMPLADO generado (server/pueblos_templado.js) en Blender, sin el juego: monta
# las piezas del kit pt_ segun el plano (giro libre `a`), el terreno de la rejilla con su agua, la
# tierra pisada, y renderiza unas vistas.
#
#   node server/tests/pueblo_templado_prueba.js <plano.json> [bosque|costa|ladera] [n]
#   y con Blender abierto y el MCP:
#     PLANO = r"...plano.json"; VISTAS = [((x, y, z), (mx, my, mz), lente, r"salida.png"), ...]
#     exec(open(r"E:\naves mmo\tools\blender_pueblo_templado_vista.py", encoding="utf-8").read())
#   Posiciones en ejes de GODOT (x, y arriba, z) del marco del pueblo. Sin VISTAS: cenital y oblicua.

import bpy
import io
import contextlib
import json
import math
from mathutils import Vector

# (sirve tambien para el exotico: KIT_RUTA, UNIDO, SUELO_COLOR y NOCHE antes del exec)
KIT = globals().get("KIT_RUTA", r"E:\naves mmo\tools\blender_pueblo_templado_kit.py")
UNIDO = globals().get("UNIDO", "pt_unido")
SUELO_COLOR = globals().get("SUELO_COLOR", (0.24, 0.40, 0.14))
NOCHE = globals().get("NOCHE", False)


def g2b(x, y, z):
    return Vector((x, -z, y))


def limpia():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.users == 0:
            bpy.data.meshes.remove(me)


def construye_kit():
    ns = {"SOLO_CONSTRUIR": True, "__name__": "kit"}
    with contextlib.redirect_stdout(io.StringIO()):
        exec(open(KIT, encoding="utf-8").read(), ns)
        obs = ns["construye_todo"]()
    mallas = {}
    for ob in obs:
        mallas[ob.name] = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
    # el color de vertice en el material unido
    m = bpy.data.materials.get(UNIDO)
    if m and m.use_nodes:
        nt = m.node_tree
        at = nt.nodes.get("_col") or nt.nodes.new("ShaderNodeVertexColor")
        at.name = "_col"
        at.layer_name = "Col"
        nt.links.new(at.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    return mallas, ns


def material_simple(nombre, color, emision=0.0, alfa=1.0, rough=1.0):
    m = bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = rough
    if alfa < 1.0:
        p.inputs["Alpha"].default_value = alfa
    if emision:
        p.inputs["Emission Color"].default_value = (*color, 1)
        p.inputs["Emission Strength"].default_value = emision
    return m


def malla(nombre, vs, fs, mat):
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(vs, [], fs)
    me.materials.append(mat)
    ob = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def terreno(rej):
    paso, n, al, ag = rej["paso"], rej["n"], rej["alturas"], rej["aguas"]
    vs, fs = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            vs.append(tuple(g2b(-n * paso / 2 + i * paso, al[j][i], -n * paso / 2 + j * paso)))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            fs.append((a, a + 1, a + n + 2, a + n + 1))
    ob = malla("terreno", vs, fs, material_simple("v_cesped", SUELO_COLOR))
    for p in ob.data.polygons:
        p.use_smooth = True
    # el agua: a la cota de la lamina (suelo + profundidad donde la hay)
    nivel = None
    for j in range(n + 1):
        for i in range(n + 1):
            if ag[j][i] > 0.3:
                nivel = al[j][i] + ag[j][i]
                break
        if nivel is not None:
            break
    if nivel is not None:
        S = n * paso / 2
        malla("agua", [tuple(g2b(-S, nivel, -S)), tuple(g2b(S, nivel, -S)), tuple(g2b(S, nivel, S)), tuple(g2b(-S, nivel, S))],
              [(0, 1, 2, 3)], material_simple("v_agua", (0.08, 0.32, 0.42), rough=0.15))
    return al


def monta(datos, mallas, ns):
    pl = datos["plano"]
    zocalo = material_simple("v_zocalo", (0.40, 0.40, 0.39))
    for p in pl["piezas"]:
        me = mallas.get(p["n"])
        if me is None:
            continue
        ob = bpy.data.objects.new(p["n"], me)
        ob.location = g2b(p["x"], p["y"], p["z"])
        a = p.get("a", p["r"] * math.pi / 2)
        ob.rotation_euler = (0, 0, -a)
        s = p.get("s", 1)
        ob.scale = (s, s, s)
        bpy.context.scene.collection.objects.link(ob)
        if p.get("cim"):
            hw, hd = ns["HUELLAS"].get(p["n"], [2, 2])
            c = p["cim"]
            vs = []
            for (dx, dz) in ((-hw / 2, -hd / 2), (hw / 2, -hd / 2), (hw / 2, hd / 2), (-hw / 2, hd / 2)):
                x = dx * math.cos(a) - dz * math.sin(a)
                z = dx * math.sin(a) + dz * math.cos(a)
                vs.append((p["x"] + x * 0.98, p["z"] + z * 0.98))
            v3 = [tuple(g2b(x, p["y"] - c, z)) for (x, z) in vs] + [tuple(g2b(x, p["y"] + 0.02, z)) for (x, z) in vs]
            malla("cim", v3, [(0, 1, 2, 3), (4, 7, 6, 5), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], zocalo)
    rej = datos["rejilla"]

    def alt(x, z):
        paso, n, al = rej["paso"], rej["n"], rej["alturas"]
        i = min(max((x + n * paso / 2) / paso, 0), n - 1.001)
        j = min(max((z + n * paso / 2) / paso, 0), n - 1.001)
        i0, j0 = int(i), int(j)
        fi, fj = i - i0, j - j0
        a = al[j0][i0] * (1 - fi) + al[j0][i0 + 1] * fi
        b = al[j0 + 1][i0] * (1 - fi) + al[j0 + 1][i0 + 1] * fi
        return a * (1 - fj) + b * fj
    pisada = material_simple("v_pisada", (0.42, 0.31, 0.20))
    for sv in pl.get("suelos", []):
        cx, cz, w, d = sv[0], sv[1], sv[2], sv[3]
        g = sv[4] if len(sv) > 4 else 0.0
        nx, nz = max(2, int(w)), max(2, int(d))
        vs, fs = [], []
        for j in range(nz + 1):
            for i in range(nx + 1):
                lx, lz = -w / 2 + w * i / nx, -d / 2 + d * j / nz
                x = cx + lx * math.cos(g) - lz * math.sin(g)
                z = cz + lx * math.sin(g) + lz * math.cos(g)
                vs.append(tuple(g2b(x, alt(x, z) + 0.05, z)))
        for j in range(nz):
            for i in range(nx):
                a0 = j * (nx + 1) + i
                fs.append((a0, a0 + 1, a0 + nx + 2, a0 + nx + 1))
        malla("pisada", vs, fs, pisada)


def luz_y_camara():
    sol = bpy.data.lights.new("sol", "SUN")
    sol.energy = 0.5 if NOCHE else 3.4
    sol.color = (0.6, 0.6, 1.0) if NOCHE else (1.0, 0.92, 0.80)
    sol.angle = 0.03
    so = bpy.data.objects.new("sol", sol)
    so.rotation_euler = (math.radians(45), 0, math.radians(150))
    bpy.context.scene.collection.objects.link(so)
    w = bpy.context.scene.world or bpy.data.worlds.new("w")
    bpy.context.scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.10, 0.07, 0.24, 1) if NOCHE else (0.58, 0.72, 0.90, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 0.35 if NOCHE else 0.9
    sc = bpy.context.scene
    ids = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in ids else 'BLENDER_EEVEE_NEXT'
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 900
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.exposure = 0.3 if NOCHE else -0.4


def foto(pos, mira, lente, ruta):
    cam = bpy.data.objects.get("cam")
    if cam is None:
        cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
        bpy.context.scene.collection.objects.link(cam)
    cam.data.lens = lente
    cam.data.clip_end = 2000
    cam.location = g2b(*pos)
    cam.rotation_euler = (g2b(*mira) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = cam
    bpy.context.scene.render.filepath = ruta
    bpy.ops.render.render(write_still=True)


datos = json.load(open(PLANO, encoding="utf-8"))
limpia()
mallas, _ns = construye_kit()
terreno(datos["rejilla"])
monta(datos, mallas, _ns)
luz_y_camara()
base = PLANO[:-5]
y0 = datos["plano"]["pista"]["centro"][1]
vistas = globals().get("VISTAS") or [
    ((0.0, y0 + 190.0, -40.0), (0.0, y0, 0.0), 30, base + "_cenital.png"),
    ((-70.0, y0 + 45.0, -80.0), (0.0, y0 + 2.0, 10.0), 28, base + "_oblicua.png"),
]
for (pos, mira, lente, ruta) in vistas:
    foto(pos, mira, lente, ruta)
result = {"ok": True, "piezas": len(datos["plano"]["piezas"])}
