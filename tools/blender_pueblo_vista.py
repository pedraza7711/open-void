# Vista de un pueblo generado (server/pueblos.js) en Blender, sin arrancar el juego: monta las
# piezas del kit segun el plano, el terreno de la rejilla, cables y luces aproximadas, y renderiza.
#
#   node server/tests/pueblo_plano_prueba.js <plano.json> [semilla] [tipo]
#   y con Blender abierto y el MCP:
#     PLANO = r"...plano.json"; VISTAS = [((x, y, z), (mx, my, mz), lente, r"salida.png"), ...]
#     exec(open(r"E:\naves mmo\tools\blender_pueblo_vista.py", encoding="utf-8").read())
#   Las posiciones de VISTAS van en ejes de GODOT (x, y arriba, z) del marco del pueblo.

import bpy
import json
import math
from mathutils import Vector

KIT = r"E:\naves mmo\tools\blender_pueblo_kit.py"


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
    exec(open(KIT, encoding="utf-8").read(), ns)
    obs = ns["construye_todo"]()
    mallas = {}
    for ob in obs:
        mallas[ob.name] = ob.data
        bpy.data.objects.remove(ob, do_unlink=True)
    return mallas, ns


def material_simple(nombre, color, emision=0.0):
    m = bpy.data.materials.get(nombre) or bpy.data.materials.new(nombre)
    m.use_nodes = True
    p = m.node_tree.nodes["Principled BSDF"]
    p.inputs["Base Color"].default_value = (*color, 1)
    p.inputs["Roughness"].default_value = 1.0
    if emision:
        p.inputs["Emission Color"].default_value = (*color, 1)
        p.inputs["Emission Strength"].default_value = emision
    return m


def terreno(rej):
    paso, n, al = rej["paso"], rej["n"], rej["alturas"]
    vs, fs = [], []
    for j in range(n + 1):
        for i in range(n + 1):
            x = -n * paso / 2 + i * paso
            z = -n * paso / 2 + j * paso
            vs.append(tuple(g2b(x, al[j][i], z)))
    for j in range(n):
        for i in range(n):
            a = j * (n + 1) + i
            fs.append((a, a + 1, a + n + 2, a + n + 1))
    me = bpy.data.meshes.new("terreno")
    me.from_pydata(vs, [], fs)
    me.materials.append(material_simple("v_arena", (0.78, 0.56, 0.30)))
    for p in me.polygons:
        p.use_smooth = True
    ob = bpy.data.objects.new("terreno", me)
    bpy.context.scene.collection.objects.link(ob)


def cable(a, b, caida, mat, r=0.025, farolillos=False, lona=None):
    pts = []
    for j in range(13):
        f = j / 12
        pts.append(Vector(a) * (1 - f) + Vector(b) * f - Vector((0, caida * 4 * f * (1 - f), 0)))
    if lona is not None:
        vs = []
        for p in pts:
            vs.append(tuple(g2b(p.x - 0.0, p.y, p.z - 0.6)))
            vs.append(tuple(g2b(p.x, p.y - 0.05, p.z + 0.6)))
        fs = [(2 * j, 2 * j + 1, 2 * j + 3, 2 * j + 2) for j in range(12)]
        me = bpy.data.meshes.new("lona")
        me.from_pydata(vs, [], fs)
        me.materials.append(lona)
        ob = bpy.data.objects.new("lona", me)
        bpy.context.scene.collection.objects.link(ob)
        return
    for j in range(12):
        p0, p1 = g2b(*pts[j]), g2b(*pts[j + 1])
        d = p1 - p0
        me = bpy.data.meshes.new("c")
        u = d.normalized()
        aux = Vector((0, 0, 1)) if abs(u.z) < 0.9 else Vector((1, 0, 0))
        v1 = u.cross(aux).normalized() * r
        v2 = u.cross(v1).normalized() * r
        vs = [tuple(p0 + v1), tuple(p0 + v2), tuple(p0 - v1), tuple(p0 - v2), tuple(p1 + v1), tuple(p1 + v2), tuple(p1 - v1), tuple(p1 - v2)]
        me.from_pydata(vs, [], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)])
        me.materials.append(mat)
        ob = bpy.data.objects.new("c", me)
        bpy.context.scene.collection.objects.link(ob)
    if farolillos:
        colores = [(1.0, 0.25, 0.1), (1.0, 0.6, 0.1), (0.2, 0.5, 1.0), (1.0, 0.4, 0.1)]
        for j in range(1, 12, 2):
            p = pts[j]
            m = material_simple("v_farol_%d" % (j % 4), colores[j % 4], 3.0)
            me = bpy.data.meshes.new("f")
            c = g2b(p.x, p.y - 0.35, p.z)
            s = 0.16
            vs = [tuple(c + Vector((dx, dy, dz))) for dx in (-s, s) for dy in (-s, s) for dz in (-0.22, 0.22)]
            me.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
            me.materials.append(m)
            ob = bpy.data.objects.new("f", me)
            bpy.context.scene.collection.objects.link(ob)


def monta(datos, mallas):
    pl = datos["plano"]
    zocalo = material_simple("v_zocalo", (0.5, 0.42, 0.32))
    for p in pl["piezas"]:
        me = mallas.get(p["n"])
        if me is None:
            continue
        ob = bpy.data.objects.new(p["n"], me)
        ob.location = g2b(p["x"], p["y"], p["z"])
        ob.rotation_euler = (0, 0, -p["r"] * math.pi / 2)
        s = p.get("s", 1)
        ob.scale = (s, s, s)
        bpy.context.scene.collection.objects.link(ob)
        if p.get("cim"):
            hw, hd = _ns["HUELLAS"].get(p["n"], [2, 2])
            if p["r"] % 2:
                hw, hd = hd, hw
            hw, hd, c = hw * 0.98 / 2, hd * 0.98 / 2, p["cim"]
            vs = [tuple(g2b(p["x"] + dx, p["y"] + dy, p["z"] + dz)) for dx in (-hw, hw) for dy in (-c, 0.02) for dz in (-hd, hd)]
            me2 = bpy.data.meshes.new("cim")
            me2.from_pydata(vs, [], [(0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3)])
            me2.materials.append(zocalo)
            o2 = bpy.data.objects.new("cim", me2)
            bpy.context.scene.collection.objects.link(o2)
    # tierra pisada: rejilla de 1 m sobre el terreno, un pelo por encima
    pisada = material_simple("v_pisada", (0.56, 0.40, 0.25))
    rej = datos["rejilla"]
    def alt(x, z):
        paso, n, al = rej["paso"], rej["n"], rej["alturas"]
        i = (x + n * paso / 2) / paso
        j = (z + n * paso / 2) / paso
        i0, j0 = int(i), int(j)
        fi, fj = i - i0, j - j0
        a = al[j0][i0] * (1 - fi) + al[j0][i0 + 1] * fi
        b = al[j0 + 1][i0] * (1 - fi) + al[j0 + 1][i0 + 1] * fi
        return a * (1 - fj) + b * fj
    for (cx, cz, w, d) in pl.get("suelos", []):
        nx, nz = max(2, int(w)), max(2, int(d))
        vs, fs = [], []
        for j in range(nz + 1):
            for i in range(nx + 1):
                x = cx - w / 2 + w * i / nx
                z = cz - d / 2 + d * j / nz
                vs.append(tuple(g2b(x, alt(x, z) + 0.03, z)))
        for j in range(nz):
            for i in range(nx):
                a = j * (nx + 1) + i
                fs.append((a, a + 1, a + nx + 2, a + nx + 1))
        me = bpy.data.meshes.new("pisada")
        me.from_pydata(vs, [], fs)
        me.materials.append(pisada)
        ob = bpy.data.objects.new("pisada", me)
        bpy.context.scene.collection.objects.link(ob)
    negro = material_simple("v_cable", (0.05, 0.05, 0.05))
    for c in pl["cables"]:
        lona = material_simple("v_lona_" + c["c"], {"roja": (0.66, 0.22, 0.15), "azul": (0.17, 0.42, 0.56),
                                                     "amarilla": (0.82, 0.62, 0.14), "naranja": (0.8, 0.4, 0.14)}.get(c["c"], (0.7, 0.6, 0.4))) if c["t"] == "lona" else None
        cable(c["a"], c["b"], c["caida"], negro, farolillos=c["t"] == "guirnalda", lona=lona)


def luz_y_camara():
    sol = bpy.data.lights.new("sol", "SUN")
    sol.energy = 3.4
    sol.color = (1.0, 0.88, 0.72)
    sol.angle = 0.03
    so = bpy.data.objects.new("sol", sol)
    so.rotation_euler = (math.radians(48), 0, math.radians(140))
    bpy.context.scene.collection.objects.link(so)
    w = bpy.context.scene.world or bpy.data.worlds.new("w")
    bpy.context.scene.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.86, 0.66, 0.46, 1)
    w.node_tree.nodes["Background"].inputs[1].default_value = 1.0
    sc = bpy.context.scene
    ids = [e.identifier for e in bpy.types.RenderSettings.bl_rna.properties['engine'].enum_items]
    sc.render.engine = 'BLENDER_EEVEE' if 'BLENDER_EEVEE' in ids else 'BLENDER_EEVEE_NEXT'
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 900
    sc.view_settings.view_transform = 'Standard'
    sc.view_settings.exposure = -0.5
    try:
        sc.eevee.use_shadows = True
    except Exception:
        pass


def foto(desde, mira, lente, ruta):
    cam = bpy.data.objects.get("cam")
    if cam is None:
        cd = bpy.data.cameras.new("cam")
        cam = bpy.data.objects.new("cam", cd)
        bpy.context.scene.collection.objects.link(cam)
    cam.data.lens = lente
    cam.data.clip_end = 2000
    cam.location = g2b(*desde)
    d = g2b(*mira) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.camera = cam
    bpy.context.scene.render.filepath = ruta
    bpy.ops.render.render(write_still=True)


limpia()
_mallas, _ns = construye_kit()
_datos = json.load(open(PLANO, encoding="utf-8"))
terreno(_datos["rejilla"])
monta(_datos, _mallas)
luz_y_camara()
for (desde, mira, lente, ruta) in VISTAS:
    foto(desde, mira, lente, ruta)
result = {"piezas": len(_datos["plano"]["piezas"])}
