# ============================================================
#  ASTEROIDES CON ROCKFORM
#
#  Mismo flujo que las rocas del planeta (rocas_rockform.py), pero para el
#  espacio: la roca se ve por todos lados, asi que no hay base enterrada ni
#  degradado de suelo, y se le anaden cosas que solo tiene un asteroide:
#
#    - crateres de impacto (cuenco + reborde) sobre la alta;
#    - guias de dos lobulos (binarios de contacto, forma de cacahuete);
#    - "montones de escombros": muchas formas de RockForm apelmazadas
#      (densidad alta) en vez de una sola.
#
#  Salida:
#    client/assets/rocas/asteroides_rf.glb         dos mallas por asteroide:
#        <nombre>_hi  (TRIS_HI tri, Godot le genera los LOD al importar)
#        <nombre>_lo  (TRIS_LO tri, para las pequenas y el cinturon lejano)
#        <nombre>_mini (TRIS_MINI tri, para la grava: miles a la vez)
#    client/assets/rocas/asteroides_rf_normal.png  atlas 4x4: normal en
#        rojo y verde, oclusion en azul (Godot rehace el azul de la normal)
#
#  Uso (Blender 5.2):
#    E:/BLENDER/blender.exe -b --python "blender/asteroides_rockform.py"
#    E:/BLENDER/blender.exe -b --python "blender/asteroides_rockform.py" -- --previa
#      (--previa solo pinta las altas en una hoja de contacto, sin exportar)
#  Despues: godot --headless --path client --import
#
#  Al cambiar la lista tocar tambien RocasMalla.ASTEROIDES_RF.
#  Medidas: centrado en el origen y semieje mayor 0,5 (como la SphereMesh
#  de radio 0,5 que sustituye).
# ============================================================

import bpy, bmesh, mathutils, os, math, random, sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RF_BLEND = os.path.join(RAIZ, "blender", "rockform", "assets", "RockForm_v140_B5.blend")
SALIDA = os.path.join(RAIZ, "client", "assets", "rocas")
GLB = os.path.join(SALIDA, "asteroides_rf.glb")
NORMAL = os.path.join(SALIDA, "asteroides_rf_normal.png")
PREVIA = os.path.join(RAIZ, "blender", "_asteroides_previa.png")

TRIS_HI = 1600
TRIS_LO = 320
TRIS_MINI = 96
CELDA = 512
COLUMNAS = 4

# [nombre, formas, medidas de la guia, semilla, densidad, textura, fuerza,
#  crateres, guia ("caja" | "doble")]
ASTEROIDES = [
    ["ast_patata_a", "SIG02: Spheroids", (2.2, 1.7, 1.5), 1, 0.5, "RF_DRF_V5_33.jpg", 1.0, 7, "caja"],
    ["ast_patata_b", "SIG02: Spheroids", (2.6, 1.6, 1.4), 4, 0.5, "RF_DRF_V7_20.jpg", 1.1, 5, "caja"],
    ["ast_canto_a", "SIG07: Boulders", (2.0, 1.9, 1.6), 2, 0.5, "RF_DRF_V3_05.jpg", 1.0, 6, "caja"],
    ["ast_bilobulo_a", "SIG02: Spheroids", (2.0, 1.7, 1.6), 5, 0.5, "RF_DRF_V5_21.jpg", 1.0, 4, "doble"],
    ["ast_bilobulo_b", "SIG07: Boulders", (1.8, 1.6, 1.4), 9, 0.5, "RF_DRF_V8_13.jpg", 1.0, 3, "doble"],
    ["ast_escombros_a", "SIG07: Boulders", (2.4, 2.2, 2.0), 3, 1.6, "RF_DRF_V2_17.jpg", 0.8, 2, "caja"],
    ["ast_escombros_b", "SIG16: Frags", (2.4, 2.0, 1.8), 6, 1.6, "RF_DRF_V4_26.jpg", 0.8, 1, "caja"],
    ["ast_frag_a", "SIG16: Frags", (2.2, 1.8, 1.2), 11, 0.5, "RF_DRF_V5_34.jpg", 1.0, 2, "caja"],
    ["ast_bilobulo_c", "SIG16: Frags", (2.0, 1.5, 1.4), 21, 0.5, "RF_DRF_V7_26.jpg", 1.0, 4, "doble"],
    ["ast_esquirla_b", "SIG17: Tall Shards", (1.8, 1.6, 3.0), 8, 0.5, "RF_DRF_V7_30.jpg", 1.0, 0, "caja"],
    ["ast_losa_a", "SIG08: Jagged Slabs", (2.6, 2.0, 1.1), 12, 0.5, "RF_DRF_V7_36.jpg", 1.0, 3, "caja"],
    ["ast_bloque_a", "SIG22: Cracked Blocks", (2.0, 1.9, 1.7), 4, 0.5, "RF_DRF_V8_26.jpg", 1.0, 3, "caja"],
    ["ast_basalto_a", "SIG04: Hex Columns", (2.4, 2.0, 1.7), 10, 0.6, "RF_DRF_V3_27.jpg", 0.9, 1, "caja"],
    ["ast_cristal_a", "SIG19: Diamond Columns", (2.2, 1.9, 1.9), 13, 0.6, "RF_DRF_V2_40.jpg", 0.9, 0, "caja"],
    ["ast_laja_a", "SIG14: Fractured Slabs", (2.6, 2.0, 1.3), 14, 0.5, "RF_DRF_V5_33.jpg", 1.0, 2, "caja"],
    ["ast_hemis_a", "SIG20: Hemispheres", (2.2, 2.0, 1.8), 15, 0.5, "RF_DRF_V3_05.jpg", 1.0, 6, "caja"],
]


def setp(mod, valores):
    entradas = mod.properties.inputs
    for k, v in valores.items():
        getattr(entradas, k).value = v


def prepara_escena():
    bpy.ops.wm.read_homefile(use_empty=True)
    bpy.ops.wm.append(directory=RF_BLEND + "/Collection/", filename="RockForm Assets", link=False)
    for lc in bpy.context.view_layer.layer_collection.children:
        if lc.name == "RockForm Assets":
            lc.exclude = True
    sc = bpy.context.scene
    sc.render.engine = "CYCLES"
    sc.cycles.device = "CPU"
    col = bpy.data.collections.new("Asteroides")
    sc.collection.children.link(col)
    return col


def guia(col, nombre, dims, tipo):
    me = bpy.data.meshes.new(nombre + "_guia")
    bm = bmesh.new()
    if tipo == "doble":
        # Dos lobulos que se tocan: el grande y uno de un 70 %.
        a = bmesh.ops.create_cube(bm, size=1.0)["verts"]
        bmesh.ops.scale(bm, vec=dims, verts=a)
        bmesh.ops.translate(bm, vec=(-dims[0] * 0.42, 0, 0), verts=a)
        b = bmesh.ops.create_cube(bm, size=1.0)["verts"]
        bmesh.ops.scale(bm, vec=[d * 0.7 for d in dims], verts=b)
        bmesh.ops.translate(bm, vec=(dims[0] * 0.45, dims[1] * 0.08, dims[2] * 0.1), verts=b)
    else:
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=dims, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    g = bpy.data.objects.new(nombre + "_guia", me)
    col.objects.link(g)
    g.hide_render = True
    return g


def formacion(col, a):
    nombre, sig, dims, semilla, dens, tex, fuerza, _, tipo = a
    g = guia(col, nombre, dims, tipo)
    o = bpy.data.objects.new(nombre + "_rf", bpy.data.meshes.new(nombre + "_rf"))
    col.objects.link(o)
    m = o.modifiers.new("RF Shape Formation", "NODES")
    m.node_group = bpy.data.node_groups["RF_SetShape"]
    setp(m, {"Input_3": g, "Input_2": bpy.data.collections[sig], "Input_11": semilla,
             "Input_17": dens, "Input_19": 0.08, "Input_9": 0.5, "Input_10": 1.0})
    m2 = o.modifiers.new("RF Material and Displacer", "NODES")
    m2.node_group = bpy.data.node_groups["RF_SetMat"]
    setp(m2, {"Input_3": bpy.data.images[tex], "Input_5": fuerza})
    return o, g


def crateres(me, n, semilla):
    """Cuencos con reborde, empujados a lo largo de la normal del centro."""
    if n <= 0:
        return
    rng = random.Random(semilla * 7717)
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.index_update()
    bm.normal_update()
    vs = list(bm.verts)
    xs = [v.co.x for v in vs]
    ys = [v.co.y for v in vs]
    zs = [v.co.z for v in vs]
    largo = max(max(xs) - min(xs), max(ys) - min(ys), max(zs) - min(zs))
    normales = [v.normal.copy() for v in vs]
    for k in range(n):
        c = rng.choice(vs)
        cc = c.co.copy()
        # Uno grande y el resto pequenos, como en las fotos de sondas.
        r = largo * (rng.uniform(0.22, 0.34) if k == 0 else rng.uniform(0.06, 0.16))
        # Normal media de la zona: la del vertice suelto es puro ruido.
        nc = mathutils.Vector()
        for v in vs:
            if (v.co - cc).length_squared < r * r:
                nc += normales[v.index]
        if nc.length < 1e-6:
            continue
        nc.normalize()
        hondo = r * rng.uniform(0.28, 0.38)
        reborde = r * 0.1
        r2 = (r * 1.6) ** 2
        for v in vs:
            d2 = (v.co - cc).length_squared
            if d2 > r2 or normales[v.index].dot(nc) < -0.3:
                continue
            t = math.sqrt(d2) / r
            h = 0.0
            if t < 1.0:
                h -= hondo * (1.0 - t * t)
            h += reborde * math.exp(-((t - 1.0) / 0.22) ** 2)
            v.co += nc * h
    bm.to_mesh(me)
    bm.free()


def alta(col, a):
    o, g = formacion(col, a)
    bpy.context.view_layer.update()
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(o.evaluated_get(dg))
    me.name = a[0] + "_alta"
    me.materials.clear()
    crateres(me, a[7], a[3])
    hi = bpy.data.objects.new(a[0] + "_alta", me)
    col.objects.link(hi)
    hi.matrix_world = o.matrix_world.copy()
    for p in me.polygons:
        p.use_smooth = True
    bpy.data.objects.remove(o)
    bpy.data.objects.remove(g)
    return hi


def decima(col, src, nombre, tris):
    me = src.data.copy()
    me.name = nombre
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    lo = bpy.data.objects.new(nombre, me)
    col.objects.link(lo)
    lo.matrix_world = src.matrix_world.copy()
    d = lo.modifiers.new("dec", "DECIMATE")
    d.decimate_type = "COLLAPSE"
    d.ratio = tris / max(len(me.polygons), 1)
    d.use_collapse_triangulate = True
    with bpy.context.temp_override(object=lo, active_object=lo, selected_editable_objects=[lo]):
        bpy.ops.object.modifier_apply(modifier="dec")
    for p in me.polygons:
        p.use_smooth = True
    return lo


def uv_en_celda(lo, i, filas):
    for l in list(lo.data.uv_layers):
        lo.data.uv_layers.remove(l)
    lo.data.uv_layers.new(name="UVMap")
    bpy.ops.object.select_all(action="DESELECT")
    lo.select_set(True)
    bpy.context.view_layer.objects.active = lo
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_all(action="SELECT")
    bpy.ops.uv.smart_project(angle_limit=1.15, island_margin=0.006, correct_aspect=False)
    bpy.ops.object.mode_set(mode="OBJECT")
    tx, ty = i % COLUMNAS, i // COLUMNAS
    for d in lo.data.uv_layers[0].data:
        u, v = d.uv
        d.uv = ((tx + 0.01 + u * 0.98) / COLUMNAS, (ty + 0.01 + v * 0.98) / filas)


def hornea_normales(pares, img):
    mat = bpy.data.materials.new("ast_bake")
    mat.use_nodes = True
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = img
    mat.node_tree.nodes.active = tn
    b = bpy.context.scene.render.bake
    b.use_selected_to_active = True
    b.cage_extrusion = 0.15
    b.max_ray_distance = 0.4
    b.margin = 6
    b.use_clear = False
    b.target = "IMAGE_TEXTURES"
    b.normal_space = "TANGENT"
    bpy.context.scene.cycles.samples = 1
    for hi, lo in pares:
        lo.data.materials.clear()
        lo.data.materials.append(mat)
        bpy.ops.object.select_all(action="DESELECT")
        hi.select_set(True)
        lo.select_set(True)
        bpy.context.view_layer.objects.active = lo
        bpy.ops.object.bake(type="NORMAL")
        print("  normales:", lo.name)
    for _, lo in pares:
        lo.data.materials.clear()


def hornea_ao(pares, img):
    """Oclusion de la media a su celda del atlas, cada una sola en escena.

    Va a textura y no a color de vertice: el color por esquina impedia que
    Godot generase los LOD, y asi los crateres tienen mas resolucion."""
    sc = bpy.context.scene
    if sc.world is None:
        sc.world = bpy.data.worlds.new("mundo")
    # Rocas de 3-4 m antes de normalizar: el cuenco de un crater, no mas.
    sc.world.light_settings.distance = 0.6
    sc.cycles.samples = 64
    mat = bpy.data.materials.new("ast_bake_ao")
    mat.use_nodes = True
    tn = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tn.image = img
    mat.node_tree.nodes.active = tn
    b = sc.render.bake
    b.use_selected_to_active = False
    b.target = "IMAGE_TEXTURES"
    b.margin = 6
    b.use_clear = False
    todos = [o for o in bpy.data.objects if o.type == "MESH"]
    for _, lo in pares:
        lo.data.materials.clear()
        lo.data.materials.append(mat)
        for o in todos:
            o.hide_render = o is not lo
        bpy.ops.object.select_all(action="DESELECT")
        lo.select_set(True)
        bpy.context.view_layer.objects.active = lo
        bpy.ops.object.bake(type="AO")
        lo.data.materials.clear()
        print("  oclusion:", lo.name)
    for o in todos:
        o.hide_render = False


def junta(normal, ao):
    """Normal en rojo y verde (Godot rehace el azul), oclusion en azul."""
    import numpy as np
    n = np.empty(len(normal.pixels), dtype=np.float32)
    a = np.empty(len(ao.pixels), dtype=np.float32)
    normal.pixels.foreach_get(n)
    ao.pixels.foreach_get(a)
    n[2::4] = a[0::4]
    normal.pixels.foreach_set(n)
    normal.update()


def normaliza(objs, ref):
    """Centra en la caja de `ref` y escala a semieje mayor 0,5."""
    mw = ref.matrix_world.copy()
    vs = [mw @ v.co for v in ref.data.vertices]
    lo_ = mathutils.Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
    hi_ = mathutils.Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
    c = (lo_ + hi_) / 2
    k = 0.5 / max((hi_ - lo_) / 2)
    t = mathutils.Matrix.Scale(k, 4) @ mathutils.Matrix.Translation(-c)
    for o in objs:
        me = o.data
        me.transform(t @ o.matrix_world)
        o.matrix_world = mathutils.Matrix()
        me.update()


def previa(his):
    """Hoja de contacto de las altas, en solido, para elegir formas."""
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_WORKBENCH"
    sc.display.shading.light = "STUDIO"
    sc.display.shading.show_cavity = True
    sc.render.resolution_x = 1600
    sc.render.resolution_y = 1600
    filas = math.ceil(len(his) / COLUMNAS)
    # Cada una a semieje 1, en una rejilla vista de frente.
    for i, hi in enumerate(his):
        vs = [v.co for v in hi.data.vertices]
        lo_ = mathutils.Vector((min(v.x for v in vs), min(v.y for v in vs), min(v.z for v in vs)))
        hi_ = mathutils.Vector((max(v.x for v in vs), max(v.y for v in vs), max(v.z for v in vs)))
        k = 1.0 / max((hi_ - lo_) / 2)
        hi.data.transform(mathutils.Matrix.Scale(k, 4) @ mathutils.Matrix.Translation(-(lo_ + hi_) / 2))
        hi.matrix_world = mathutils.Matrix.Translation(((i % COLUMNAS) * 2.4, 0.0, -(i // COLUMNAS) * 2.4)) \
            @ mathutils.Euler((math.radians(-20), math.radians(10), math.radians(30))).to_matrix().to_4x4()
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = COLUMNAS * 2.4
    cam.location = ((COLUMNAS - 1) * 1.2, -20.0, -(filas - 1) * 1.2)
    cam.rotation_euler = (math.radians(90), 0, 0)
    sc.camera = cam
    sc.render.filepath = PREVIA
    bpy.ops.render.render(write_still=True)
    print("previa:", PREVIA)


def main():
    solo_previa = "--previa" in sys.argv
    col = prepara_escena()
    filas = math.ceil(len(ASTEROIDES) / COLUMNAS)
    his = []
    for i, a in enumerate(ASTEROIDES):
        hi = alta(col, a)
        # Separadas: el horneado de una no debe ver la de al lado.
        hi.location = ((i % COLUMNAS) * 14.0, (i // COLUMNAS) * 14.0, 0.0)
        bpy.context.view_layer.update()
        his.append(hi)
        print("alta", a[0], len(hi.data.polygons), "caras")
    if solo_previa:
        previa(his)
        return

    img = bpy.data.images.new("ast_normal_atlas", CELDA * COLUMNAS, CELDA * filas, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0.5, 0.5, 1.0, 1.0)
    pares = []
    bajas = []
    for i, (a, hi) in enumerate(zip(ASTEROIDES, his)):
        h = decima(col, hi, a[0] + "_hi", TRIS_HI)
        uv_en_celda(h, i, filas)
        # La baja sale de la media: el colapso conserva las UV, asi que
        # comparte celda del atlas (las normales casan de sobra a lo lejos).
        l = decima(col, h, a[0] + "_lo", TRIS_LO)
        m = decima(col, l, a[0] + "_mini", TRIS_MINI)
        pares.append((hi, h))
        bajas.append((hi, h, l, m))
        print("asteroide", a[0], len(h.data.polygons), "/", len(l.data.polygons), "/", len(m.data.polygons), "tri")
    hornea_normales(pares, img)
    for hi in his:
        hi.hide_render = True
        hi.hide_viewport = True
    ao = bpy.data.images.new("ast_ao_atlas", img.size[0], img.size[1], alpha=False)
    ao.colorspace_settings.name = "Non-Color"
    ao.generated_color = (1.0, 1.0, 1.0, 1.0)
    hornea_ao(pares, ao)
    junta(img, ao)
    los = [o for b in bajas for o in b[1:]]
    for b in bajas:
        normaliza(list(b[1:]), b[1])
    os.makedirs(SALIDA, exist_ok=True)
    img.filepath_raw = NORMAL
    img.file_format = "PNG"
    img.save()
    bpy.ops.object.select_all(action="DESELECT")
    for o in los:
        o.select_set(True)
    bpy.context.view_layer.objects.active = los[0]
    bpy.ops.export_scene.gltf(filepath=GLB, use_selection=True, export_format="GLB",
                              export_tangents=True, export_materials="NONE",
                              export_vertex_color="NONE", export_apply=True)
    print("hecho:", GLB, NORMAL)


main()
