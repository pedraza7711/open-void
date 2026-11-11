# MARAVILLAS AL JUEGO (24/10/2026): de la alta aprobada (maravillas.py) a lo que carga Godot.
#
#   "E:/BLENDER/blender.exe" -b --factory-startup --python blender/maravillas_juego.py -- \
#       --tipo arco --semilla 0 [--salida client/assets/maravillas] [--res 4096]
#
# La roca (arco, afloramiento y bloques de la geoda) va HORNEADA: tres niveles de detalle sacados de
# la alta por decimado, cada uno con su desplegado UV y sus dos texturas horneadas DESDE LA ALTA:
#   - color: el color por vertice de la alta (estratos, barniz, cavidad) por la oclusion de la baja;
#   - normal: en espacio de OBJETO y ya con los ejes de Godot (x, z, -y de Blender), asi el shader no
#     depende de las tangentes de cada nivel.
# El cristal no se hornea: son prismas planos. Sus niveles salen de la misma semilla quitando los
# prismas cortos (maravillas.LARGO_MIN), con el color por esquina R altura, G vetas, B azar de cara.
#
# Sale <tipo>_<semilla>.glb (mallas roca_0..2 y cristal_0..2, sin materiales), sus texturas
# <tipo>_<semilla>_r<k>_color/_normal y <tipo>_<semilla>.json (medidas, pies, color) en `salida` y
# una copia del json en server/maravillas_kit/ (lo usa server/maravillas.js para colocarla).
# Despues: godot --headless --path client --import

import bpy
import bmesh
import importlib.util
import json
import math
import os
import random
import sys
import time
from mathutils import Matrix, Vector

RAIZ = r"E:\naves mmo"
os.environ["MARAVILLAS_MODULO"] = "1"
_spec = importlib.util.spec_from_file_location("maravillas", os.path.join(RAIZ, "blender", "maravillas.py"))
MA = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(MA)

# Triangulos por nivel de la roca (cerca, media, lejos) y lado de sus texturas (el de cerca, --res).
TRIS = {"arco": (70000, 9000, 1400), "cristales": (30000, 5000, 900), "cascada": (130000, 16000, 2600),
        "arbol": (110000, 14000, 3000), "geiser": (90000, 12000, 2000), "volcan": (150000, 22000, 4000)}
# Las pozas del geiser por nivel: lado de la rejilla (m). Cada nivel con la suya: el decimado de una
# lamina plana se comia los vertices de dentro (y con ellos el azul hondo del centro).
AGUA_PASO = (1.0, 2.5, 6.0)
TEX = (None, 1024, 256)
# El cristal: largo minimo de prisma por nivel (el 0 lleva bisel).
CRISTAL_MIN = (0.0, 5.0, 18.0)


def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"tipo": "arco", "semilla": 0, "salida": os.path.join(RAIZ, "client", "assets", "maravillas"), "res": 4096}
    i = 0
    while i < len(a):
        k = a[i]
        if k in ("--tipo", "--salida"):
            o[k[2:]] = a[i + 1]; i += 1
        elif k in ("--semilla", "--res"):
            o[k[2:]] = int(a[i + 1]); i += 1
        i += 1
    return o


def gpu():
    """Cycles en la grafica si la hay (el horneado de oclusion en CPU tarda minutos)."""
    try:
        pr = bpy.context.preferences.addons["cycles"].preferences
        for tipo in ("OPTIX", "CUDA", "HIP", "ONEAPI"):
            try:
                pr.compute_device_type = tipo
                pr.get_devices()
                devs = [d for d in pr.devices if d.type == tipo]
                if devs:
                    for d in pr.devices:
                        d.use = d.type == tipo
                    bpy.context.scene.cycles.device = "GPU"
                    print("[JUEGO] cycles en", tipo, [d.name for d in devs])
                    return
            except Exception:
                pass
    except Exception as e:
        print("[JUEGO] sin gpu:", e)
    print("[JUEGO] cycles en CPU")


def activo(ob, otros=()):
    bpy.ops.object.select_all(action="DESELECT")
    for o in otros:
        o.select_set(True)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def une(obs, nombre):
    if len(obs) > 1:
        with bpy.context.temp_override(active_object=obs[0], object=obs[0], selected_editable_objects=list(obs),
                                       selected_objects=list(obs)):
            bpy.ops.object.join()
    obs[0].name = nombre
    return obs[0]


def sin_bajos(ob, cota=-3.0):
    """Fuera las caras que miran abajo por debajo del suelo (las panzas de los pies): enterradas
    siempre, y en el desplegado eran las islas mas grandes."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    fuera = [f for f in bm.faces if f.calc_center_median().z < cota and f.normal.z < -0.3]
    bmesh.ops.delete(bm, geom=fuera, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return len(fuera)


def tris_de(me):
    return sum(len(p.vertices) - 2 for p in me.polygons)


def reducida(src, tris, nombre):
    me = src.data.copy()
    lo = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(lo)
    d = lo.modifiers.new("dec", "DECIMATE")
    d.decimate_type = "COLLAPSE"
    d.ratio = min(1.0, tris / max(1, tris_de(me)))
    d.use_collapse_triangulate = True
    with bpy.context.temp_override(object=lo, active_object=lo, selected_editable_objects=[lo]):
        bpy.ops.object.modifier_apply(modifier="dec")
    for at in list(lo.data.color_attributes):
        lo.data.color_attributes.remove(at)
    for p in lo.data.polygons:
        p.use_smooth = True
    return lo


def escala_paredes(me, factor):
    """Las islas UV que son pared (mas verticales que horizontales) crecen `factor` veces: el empaquetado
    guarda las proporciones, asi el cantil se lleva mas textura que la hierba de la meseta."""
    bm = bmesh.new()
    bm.from_mesh(me)
    uv = bm.loops.layers.uv.active
    bm.faces.ensure_lookup_table()
    visto = set()
    for f0 in bm.faces:
        if f0.index in visto:
            continue
        isla = [f0]
        visto.add(f0.index)
        k = 0
        while k < len(isla):
            f = isla[k]
            k += 1
            for lp in f.loops:
                e = lp.edge
                for f2 in e.link_faces:
                    if f2.index in visto:
                        continue
                    # Conectadas si comparten las UV de los dos extremos de la arista.
                    a = {l.vert.index: l[uv].uv.copy() for l in f.loops if l.vert in e.verts}
                    b = {l.vert.index: l[uv].uv.copy() for l in f2.loops if l.vert in e.verts}
                    if all((a[v] - b[v]).length < 1e-6 for v in a if v in b):
                        visto.add(f2.index)
                        isla.append(f2)
        area = sum(f.calc_area() for f in isla) or 1.0
        nz = sum(abs(f.normal.z) * f.calc_area() for f in isla) / area
        if nz < 0.6:
            ls = [l for f in isla for l in f.loops]
            c = sum((l[uv].uv for l in ls), Vector((0, 0))) / len(ls)
            for l in ls:
                l[uv].uv = c + (l[uv].uv - c) * factor
    bm.to_mesh(me)
    bm.free()


def despliega(lo, margen, suavizado=40, pared=1.0):
    """Islas UV grandes: el desplegado se hace sobre una COPIA muy suavizada (misma topologia) y las
    UV se copian a la de verdad. Sobre la decimada tal cual, el grano esculpido rompia la superficie
    en miles de islas de pocos triangulos (textura desperdiciada y costuras por todas partes)."""
    for l in list(lo.data.uv_layers):
        lo.data.uv_layers.remove(l)
    lo.data.uv_layers.new(name="UVMap")
    lisa = bpy.data.objects.new(lo.name + "_lisa", lo.data.copy())
    bpy.context.scene.collection.objects.link(lisa)
    if suavizado:
        s = lisa.modifiers.new("lisa", "SMOOTH")
        s.factor = 1.0
        s.iterations = suavizado
        with bpy.context.temp_override(object=lisa, active_object=lisa, selected_editable_objects=[lisa]):
            bpy.ops.object.modifier_apply(modifier="lisa")
    activo(lisa)
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=math.radians(66), island_margin=margen, correct_aspect=True,
                             area_weight=1.0)
    if pared != 1.0:
        bpy.ops.object.mode_set(mode="OBJECT")
        escala_paredes(lisa.data, pared)
        bpy.ops.object.mode_set(mode="EDIT")
        bpy.ops.mesh.select_all(action="SELECT")
    try:
        bpy.ops.uv.pack_islands(rotate=True, margin=margen)
    except Exception as e:
        print("[JUEGO] pack:", e)
    bpy.ops.object.mode_set(mode="OBJECT")
    uv = [0.0] * (len(lisa.data.loops) * 2)
    lisa.data.uv_layers[0].data.foreach_get("uv", uv)
    lo.data.uv_layers[0].data.foreach_set("uv", uv)
    me = lisa.data
    bpy.data.objects.remove(lisa, do_unlink=True)
    bpy.data.meshes.remove(me)


def imagen(nombre, lado, dato):
    img = bpy.data.images.new(nombre, lado, lado, alpha=False, float_buffer=False)
    img.colorspace_settings.name = "Non-Color" if dato else "sRGB"
    return img


def mat_destino(lo, img):
    m = bpy.data.materials.new("hornea_" + img.name)
    MA._nodos(m)
    tn = m.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = img
    m.node_tree.nodes.active = tn
    lo.data.materials.clear()
    lo.data.materials.append(m)


def mat_emite_color(alta):
    """La alta emite su color por vertice: el horneado EMIT lo copia tal cual a la baja."""
    m = bpy.data.materials.new("emite_col")
    MA._nodos(m)
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(vc.outputs["Color"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    alta.data.materials.clear()
    alta.data.materials.append(m)
    alta.data.polygons.foreach_set("material_index", [0] * len(alta.data.polygons))


def hornea(tipo_b, alta, lo, img, ext, rayo, margen, muestras=1, a_si_misma=False):
    sc = bpy.context.scene
    b = sc.render.bake
    b.use_selected_to_active = not a_si_misma
    b.cage_extrusion = ext
    b.max_ray_distance = rayo
    b.margin = margen
    b.use_clear = True
    b.target = "IMAGE_TEXTURES"
    if tipo_b == "NORMAL":
        b.normal_space = "OBJECT"
        # Ejes de Godot (el glb lleva Y arriba): x, z, -y de Blender.
        b.normal_r, b.normal_g, b.normal_b = "POS_X", "POS_Z", "NEG_Y"
    sc.cycles.samples = muestras
    mat_destino(lo, img)
    if a_si_misma:
        activo(lo)
    else:
        activo(lo, [alta])
    t0 = time.time()
    bpy.ops.object.bake(type=tipo_b)
    print("[JUEGO]   %s %s %dpx %.0fs" % (tipo_b, lo.name, img.size[0], time.time() - t0))


def guarda(img, ruta, jpg=False):
    img.filepath_raw = ruta
    if jpg:
        img.file_format = "JPEG"
        bpy.context.scene.render.image_settings.quality = 92
    else:
        img.file_format = "PNG"
    img.save()


def mat_emite_atributo(alta, nombre):
    """La alta emite un atributo de vertice (en gris): el horneado EMIT lo copia a la baja."""
    m = bpy.data.materials.new("emite_" + nombre)
    MA._nodos(m)
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = nombre
    em = nt.nodes.new("ShaderNodeEmission")
    nt.links.new(at.outputs["Fac"], em.inputs["Color"])
    nt.links.new(em.outputs["Emission"], out.inputs["Surface"])
    alta.data.materials.clear()
    alta.data.materials.append(m)


def enterrado_fuera(ob, cota=0.0):
    """Fuera las caras con todos sus vertices por debajo de `cota` (lo llano del geiser va bajo el suelo
    del juego: ni se ve ni debe gastar triangulos ni textura)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    fuera = [f for f in bm.faces if max(v.co.z for v in f.verts) < cota]
    bmesh.ops.delete(bm, geom=fuera, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.update()
    return len(fuera)


def agua_niveles(info):
    """Las pozas en tres niveles, cada uno de su rejilla (con su color por hondura) y ya a su cota."""
    X, baja = info["X"], info["BAJA"]
    out = []
    for k, paso in enumerate(AGUA_PASO):
        # Retirada del labio solo en el de cerca: en los gruesos se comia las pozas de las terrazas.
        lo = MA.agua_por_niveles("agua_%d" % k, info["nivel"], info["h"], -X * 0.9, X * 0.9, -X * 0.9, X * 0.9, paso,
                                 retira=(k == 0))
        lo.data.transform(Matrix.Translation((0.0, 0.0, -baja)))
        lo.data.color_attributes.active_color = lo.data.color_attributes["Col"]
        print("[JUEGO] agua_%d: %d tris" % (k, tris_de(lo.data)))
        out.append(lo)
    return out


def color_por_oclusion(col, ao, fuerza=0.6):
    import numpy as np
    c = np.empty(len(col.pixels), dtype=np.float32)
    a = np.empty(len(ao.pixels), dtype=np.float32)
    col.pixels.foreach_get(c)
    ao.pixels.foreach_get(a)
    f = 1.0 - fuerza + fuerza * a[0::4]
    for k in range(3):
        c[k::4] *= f
    col.pixels.foreach_set(c)
    col.update()


def roca_niveles(alta, nombre_base, salida, res, S, ocultar_ao=()):
    """Los tres niveles de la roca, cada uno con su color y su normal horneados desde la alta."""
    sc = bpy.context.scene
    niveles = []
    for k, tris in enumerate(TRIS[ACT["tipo"]]):
        lado = res if k == 0 else TEX[k]
        lo = reducida(alta, tris, "roca_%d" % k)
        despliega(lo, 0.0025 if k == 0 else 0.006, pared=2.5 if ACT["tipo"] == "cascada" else 1.0)
        ext = S * (0.006, 0.016, 0.045)[k]
        margen = max(4, lado // 256)
        mat_emite_color(alta)
        col = imagen("%s_r%d_color" % (nombre_base, k), lado, False)
        hornea("EMIT", alta, lo, col, ext, ext * 2.2, margen)
        nor = imagen("%s_r%d_normal" % (nombre_base, k), lado, True)
        hornea("NORMAL", alta, lo, nor, ext, ext * 2.2, margen)
        # Oclusion de la baja consigo misma (y con los cristales): lo de debajo del arco, los huecos
        # entre bloques. La alta, fuera de la escena mientras tanto (taparia a la baja).
        ao = imagen("%s_r%d_ao" % (nombre_base, k), lado, True)
        # (El volcan mide kilometros: con la oclusion a esa escala se oscurecian laderas enteras.)
        sc.world.light_settings.distance = S * (0.03 if ACT["tipo"] == "volcan" else 0.12)
        ocultos = [alta] + [n for n in niveles] + list(ocultar_ao)
        for o in ocultos:
            o.hide_render = True
        hornea("AO", alta, lo, ao, 0, 0, margen, muestras=32 if k == 0 else 64, a_si_misma=True)
        for o in ocultos:
            o.hide_render = False
        color_por_oclusion(col, ao)
        if ACT["tipo"] in ("geiser", "volcan"):
            # Lo mojado y el hielo liso (brilla) o la lava viva (el shader le pone las grietas al rojo), en
            # una textura gris pequeña con el mismo nombre para los dos.
            mat_emite_atributo(alta, "Brillo" if ACT["tipo"] == "geiser" else "Lava")
            bri = imagen("%s_r%d_brillo" % (nombre_base, k), max(64, lado // 4), True)
            hornea("EMIT", alta, lo, bri, ext, ext * 2.2, max(2, margen // 4))
            guarda(bri, os.path.join(salida, bri.name + ".png"))
        guarda(col, os.path.join(salida, col.name + (".jpg" if k == 0 else ".png")), jpg=(k == 0))
        guarda(nor, os.path.join(salida, nor.name + ".png"))
        lo.data.materials.clear()
        niveles.append(lo)
        print("[JUEGO] roca_%d: %d tris" % (k, tris_de(lo.data)))
    return niveles


def color_cristal(oc):
    """Color por ESQUINA: R altura relativa y G vetas (del "Col" por vertice) y B el azar de la cara."""
    me = oc.data
    col = me.color_attributes["Col"]
    cara = me.attributes["Cara"]
    nuevo = me.color_attributes.new("Color", "FLOAT_COLOR", "CORNER")
    vals = []
    for p in me.polygons:
        c = cara.data[p.index].value
        for li in p.loop_indices:
            v = me.loops[li].vertex_index
            r, g = col.data[v].color[0], col.data[v].color[1]
            vals.extend((r, g, c, 1.0))
    nuevo.data.foreach_set("color", vals)
    me.color_attributes.remove(col)
    me.attributes.remove(me.attributes["Cara"])
    me.color_attributes.active_color = me.color_attributes["Color"]
    for p in me.polygons:
        p.use_smooth = False


def pies(obs, celda=15.0, cota=2.5):
    """Donde toca el suelo: celdas de `celda` m con vertices por debajo de `cota` (en ejes de Godot)."""
    vistas = {}
    for ob in obs:
        for v in ob.data.vertices:
            if v.co.z < cota:
                k = (round(v.co.x / celda), round(v.co.y / celda))
                if k not in vistas or v.co.z < vistas[k]:
                    vistas[k] = v.co.z
    out = [[round(k[0] * celda, 1), round(-k[1] * celda, 1)] for k in sorted(vistas)]
    if len(out) > 90:
        paso = len(out) / 90.0
        out = [out[int(i * paso)] for i in range(90)]
    return out


def medidas(obs):
    r = 0.0
    alto = 0.0
    lo = 0.0
    for ob in obs:
        for v in ob.data.vertices:
            r = max(r, math.hypot(v.co.x, v.co.y))
            alto = max(alto, v.co.z)
            lo = min(lo, v.co.z)
    return r, alto, lo


def g(x, y, z=0.0):
    """De Blender (z arriba) a Godot (y arriba): (x, z, -y)."""
    return [round(x, 2), round(z, 2), round(-y, 2)]


def recorta(ob, x0, x1, y0, y1):
    """Fuera las caras con el centro fuera del rectangulo (los rios largos: fuera del nucleo los pinta el
    terreno)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    fuera = [f for f in bm.faces if not (x0 <= f.calc_center_median().x <= x1 and y0 <= f.calc_center_median().y <= y1)]
    bmesh.ops.delete(bm, geom=fuera, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return len(ob.data.polygons)


def sin_faldon(ob, x0, x1, y0, y1, ancho=4.0):
    """Fuera las paredes verticales del borde del nucleo (el faldon del solido): en el juego ese borde se
    funde con el terreno y quedan enterradas."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    fuera = []
    for f in bm.faces:
        c = f.calc_center_median()
        if abs(f.normal.z) < 0.35 and min(c.x - x0, x1 - c.x, c.y - y0, y1 - c.y) < ancho:
            fuera.append(f)
    bmesh.ops.delete(bm, geom=fuera, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()
    return len(fuera)


def caida_a_color(ob):
    """El atributo "caida" de la cortina al color por vertice (R), que es lo que viaja en el glb."""
    me = ob.data
    at = me.attributes.get("caida")
    n = len(me.vertices)
    vals = [0.0] * n
    if at:
        at.data.foreach_get("value", vals)
        me.attributes.remove(at)
    c = me.color_attributes.new("Color", "FLOAT_COLOR", "POINT")
    c.data.foreach_set("color", [v for t in vals for v in (t, 0.0, 0.0, 1.0)])
    me.color_attributes.active_color = c


def arboles_nucleo(puntos, rnd, x0, x1, y0, y1, evita=("Cortina", "Rio", "Poza", "Rocio", "agua")):
    """Los arboles del diseño que caen en el nucleo, posados con un rayo como en maravillas.siembra (sin
    crear objetos): [x, y, z (Godot), alto, especie]. La especie, del juego (arboles_estilizados)."""
    dg = bpy.context.evaluated_depsgraph_get()
    sc = bpy.context.scene
    arb = ["estil_fron_comun", "estil_fron_grande", "estil_fron_medio_a", "estil_fron_medio_b", "estil_fron_viejo",
           "estil_fron_abedul", "estil_pino_abeto", "estil_pino_cipres", "estil_fron_joven_a"]
    bus = ["estil_arbusto_grande", "estil_arbusto_peque"]
    out = []
    for (x, y, alto) in puntos:
        if not (x0 + 8 < x < x1 - 8 and y0 + 8 < y < y1 - 8):
            continue
        ok, loc, nor, _i, ob, _m = sc.ray_cast(dg, Vector((x, y, 2000.0)), Vector((0, 0, -1)))
        if not ok or ob is None or any(ob.name.startswith(e) for e in evita) or nor.z < 0.82:
            continue
        lista = bus if alto < 4.0 else arb
        esp = "%s_%d" % (lista[rnd.randrange(len(lista))], 1 + rnd.randrange(2))
        out.append(g(loc.x, loc.y, loc.z - 0.3) + [round(alto, 1), esp])
    return out


ACT = {}


def main():
    o = args()
    ACT.update(o)
    tipo, sem = o["tipo"], o["semilla"]
    salida = o["salida"]
    os.makedirs(salida, exist_ok=True)
    t0 = time.time()
    MA.limpia()
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    gpu()
    if sc.world is None:
        sc.world = bpy.data.worlds.new("Mundo")
    nombre = "%s_%d" % (tipo, sem)
    info_extra = {}
    aguas_glb = []
    cristales = []
    if tipo == "arco":
        obs, info = MA.arco(sem)
        rocas = obs
    elif tipo == "cristales":
        MA.LARGO_MIN[0] = CRISTAL_MIN[0]
        obs, info = MA.cristales(sem, bisel=1)
        rocas = obs[1:]
        c0 = obs[0]
        c0.name = "cristal_0"
        cristales.append(c0)
        for k in (1, 2):
            MA.LARGO_MIN[0] = CRISTAL_MIN[k]
            ck, _ = MA.cristales(sem, bisel=False, solo_cristal=True)
            ck[0].name = "cristal_%d" % k
            cristales.append(ck[0])
        MA.LARGO_MIN[0] = 0.0
        info_extra["color"] = [round(x, 3) for x in info["color"]]
    elif tipo == "arbol":
        obs, info = MA.arbol(sem)
        rocas = obs[:2]
        # La copa en tres niveles: menos tarjetas y mas grandes cuanto mas lejos (misma silueta).
        h0 = obs[2]
        h0.name = "hojas_0"
        hojas = [h0]
        for k, (dens, esc) in ((1, (0.3, 1.55)), (2, (0.09, 2.6))):
            hojas.append(MA.copa(info["racimos"], random.Random(sem * 31 + k), nombre="hojas_%d" % k, densidad=dens, escala=esc))
        for h in hojas:
            h.data.color_attributes.active_color = h.data.color_attributes["Col"]
        aguas_glb = hojas
        info_extra["tarjetas"] = [len(h.data.polygons) for h in hojas]
    elif tipo == "geiser":
        obs, info = MA.geiser(sem)
        rocas = obs
        # Las rocas de alrededor no van (el planeta pone las suyas), ni lo enterrado.
        bpy.data.objects.remove(info["rocas"], do_unlink=True)
        print("[JUEGO] caras enterradas fuera:", enterrado_fuera(obs[0], 0.0))
        aguas_glb = agua_niveles(info)
        bpy.data.objects.remove(info["aguas"][0], do_unlink=True)
        b = info["boca"]
        # Vapor: centro y radios en ejes de Godot (x, z, -y) y la densidad.
        info_extra.update({
            "estilo": sem % 3, "hielo": bool(info["hielo"]),
            "boca": g(b.x, b.y, b.z), "chorro": round(info["chorro"], 1),
            "vapores": [g(c.x, c.y, c.z) + [round(r.x, 1), round(r.z, 1), round(r.y, 1), round(d, 3)] for c, r, d in info["vapores"]],
            "viento": [round(MA.VIENTO.x, 3), 0.0, round(-MA.VIENTO.y, 3)],
        })
    elif tipo == "volcan":
        obs, info = MA.volcan(sem)
        rocas = obs[:1]
        print("[JUEGO] caras enterradas fuera:", enterrado_fuera(obs[0], -0.3))
        if len(obs) > 1:
            lago = obs[1]
            lago.name = "lago_0"
            lago.data.transform(lago.matrix_world)
            lago.matrix_world.identity()
            aguas_glb = [lago]
        b = info["boca"]
        # El humo: la base, el radio y la altura de la columna (de las bocanadas de Blender) y su densidad.
        hm = info["humo"]
        base = hm[0][0]
        cima = max(hm, key=lambda e: e[0].z)[0]
        info_extra.update({
            "estilo": info["estilo"], "boca": g(b.x, b.y, b.z),
            "humo": g(base.x, base.y, base.z) + [round(hm[0][1].x, 1), round(cima.z - base.z, 1), round(hm[0][2], 3)],
            "vapores": [g(c.x, c.y, c.z) + [round(r.x, 1), round(r.z, 1), round(r.y, 1), round(d, 3)] for c, r, d in info["vapores"]],
            "luces": [g(p.x, p.y, p.z) + [round(a, 1)] for p, a in info["luces_lava"]],
            "viento": [round(MA.VIENTO.x, 3), 0.0, round(-MA.VIENTO.y, 3)],
        })
    elif tipo == "cascada":
        obs, info = MA.cascada(sem)
        rocas = obs[:2]
        bpy.data.objects.remove(obs[2], do_unlink=True)        # el paisaje: en el juego, el planeta
        x0, x1, y0, y1 = info["nucleo"]
        hgt = info["h"]
        # Los arboles del nucleo, el agua recortada al nucleo y lo que el juego necesita para montarla.
        info_extra["arboles"] = arboles_nucleo(info["arboleda"], random.Random(sem + 11), x0, x1, y0, y1)
        cort = [a for a in info["aguas"] if a.name.startswith("Cortina")]
        lam = [a for a in info["aguas"] if not a.name.startswith("Cortina")]
        for a in lam:
            recorta(a, x0, x1, y0, y1)
        lam = [a for a in lam if len(a.data.polygons)]
        for a in cort:
            caida_a_color(a)
        agua_c = une(cort, "agua_cortina")
        agua_l = une(lam, "agua_lamina") if lam else None
        aguas_glb = [agua_c] + ([agua_l] if agua_l else [])
        print("[JUEGO] faldon quitado:", sin_faldon(rocas[0], x0, x1, y0, y1))
        N = 65
        rej = []
        for j in range(N):
            # Fila j: z de Godot de z0 = -y1 a z1 = -y0 (es decir, y de Blender de y1 a y0).
            yb = y1 - (y1 - y0) * j / (N - 1)
            for i in range(N):
                xb = x0 + (x1 - x0) * i / (N - 1)
                rej.append(round(hgt(xb, yb), 2))
        ra, rb = info["rio_arriba"], info["rio_abajo"]
        info_extra.update({
            "nucleo": [round(x0, 1), round(x1, 1), round(-y1, 1), round(-y0, 1)],
            "diseno": {"n": N, "h": rej},
            "rio_arriba": g(ra[0], ra[1], hgt(ra[0], ra[1])), "rio_abajo": g(rb[0], rb[1], hgt(rb[0], rb[1])),
            "ancho_rio": round(info["W"], 1), "salto": round(info["H"], 1), "estilo": info["estilo"],
            "labio": g(info["lab"][0], info["lab"][1], info["H"]),
            "nieblas": [g(x, y, z) + [round(r, 1), round(a, 1)] for (x, y, z, r, a) in info["nieblas"]],
            "saltos": [g(x, y, z) + [round(w, 1)] for (x, y, z, w) in info["saltos"]],
        })
    else:
        raise SystemExit("tipo desconocido: " + tipo)
    print("[JUEGO] %s: alta hecha en %.0fs" % (nombre, time.time() - t0))
    radio, alto, bajo = medidas(rocas + cristales[:1] + (aguas_glb[:1] if tipo == "arbol" else []))
    pies_ = pies(rocas + cristales[:1])
    alta = une(rocas, "roca_alta")
    print("[JUEGO] caras de debajo quitadas:", sin_bajos(alta))
    S = max(info["ancho"], info["alto"])
    # Los cristales tapan la roca en la oclusion (no en el color: la luz pasa).
    # La copa no tapa la oclusion del tronco (sin su material, las tarjetas serian cuadrados opacos).
    niveles = roca_niveles(alta, nombre, salida, o["res"], S, ocultar_ao=aguas_glb if tipo in ("arbol", "geiser", "volcan") else ())
    for c in cristales:
        color_cristal(c)
        print("[JUEGO] %s: %d tris" % (c.name, tris_de(c.data)))
    # Fuera la alta; al glb, los niveles.
    bpy.data.objects.remove(alta, do_unlink=True)
    sale = niveles + cristales + (aguas_glb if tipo in ("cascada", "arbol", "geiser", "volcan") else [])
    for ob in list(bpy.data.objects):
        if ob not in sale:
            bpy.data.objects.remove(ob, do_unlink=True)
    activo(sale[0], sale[1:])
    glb = os.path.join(salida, nombre + ".glb")
    bpy.ops.export_scene.gltf(filepath=glb, use_selection=True, export_format="GLB", export_materials="NONE",
                              export_vertex_color="ACTIVE", export_tangents=False, export_apply=True)
    ficha = {
        "tipo": tipo, "semilla": sem, "nombre": nombre,
        "ancho": round(info["ancho"], 1), "fondo": round(info["fondo"], 1),
        "alto": round(alto, 1), "bajo": round(bajo, 1), "radio": round(radio, 1),
        "pies": pies_,
        "lods": {"roca": [tris_de(n.data) for n in niveles], "cristal": [tris_de(c.data) for c in cristales]},
        "res": o["res"],
    }
    ficha.update(info_extra)
    for ruta in (os.path.join(salida, nombre + ".json"), os.path.join(RAIZ, "server", "maravillas_kit", nombre + ".json")):
        os.makedirs(os.path.dirname(ruta), exist_ok=True)
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(ficha, f, ensure_ascii=False, indent=1)
    print("[JUEGO] hecho %s en %.0fs: %s" % (nombre, time.time() - t0, glb))


main()
