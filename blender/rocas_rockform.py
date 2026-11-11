# ============================================================
#  ROCAS DEL PLANETA CON ROCKFORM
#
#  Genera las rocas sembradas del planeta con los nodos del add-on RockForm
#  (blender/rockform) y las deja listas para Godot:
#
#    client/assets/rocas/rockform_rocas.glb    una malla por roca (<nombre>_low)
#    client/assets/rocas/rockform_normal.png   atlas de normales comun
#
#  Uso (Blender 5.2, sin abrir nada):
#    E:/BLENDER/blender.exe -b --python "blender/rocas_rockform.py"
#  Despues: godot --headless --path client --import
#
#  Al añadir o quitar rocas hay que tocar tambien VegetacionMallas.ROCAS_RF
#  (nombre del nodo y familia).
#
#  Por roca: la formacion en alta (RF_SetShape + RF_SetMat, ~80.000 tri),
#  reducida a TRIS triangulos; UV en su celda del atlas; normales horneadas
#  desde la alta; oclusion a color de vertice por un degradado de base a
#  cresta (como malla_roca); y normalizada a semiancho 0,65 con el origen a
#  un 20 % de la altura (eso queda enterrado).
#
#  No hace falta instalar el add-on: se adjunta su coleccion de assets y se
#  ponen los dos modificadores a mano. En Blender 5.2 los parametros de los
#  nodos van por mod.properties.inputs.<id>.value (mod['Input_3'] ya no
#  existe, y por eso el add-on tal cual no funciona en 5.2). Las texturas de
#  RockForm solo desplazan la geometria: no van al juego.
# ============================================================

import bpy, bmesh, mathutils, os, math

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RF_BLEND = os.path.join(RAIZ, "blender", "rockform", "assets", "RockForm_v140_B5.blend")
SALIDA = os.path.join(RAIZ, "client", "assets", "rocas")
GLB = os.path.join(SALIDA, "rockform_rocas.glb")
NORMAL = os.path.join(SALIDA, "rockform_normal.png")

TRIS = 700
CELDA = 512      # px por roca en el atlas
COLUMNAS = 4

# [nombre, coleccion de formas de RockForm, medidas de la guia (m), semilla]
ROCAS = [
    ["canto_a", "SIG07: Boulders", (2.0, 2.0, 1.4), 1],
    ["canto_b", "SIG07: Boulders", (2.4, 1.6, 1.2), 7],
    ["canto_c", "SIG02: Spheroids", (2.0, 1.8, 1.5), 3],
    ["losa_a", "SIG08: Jagged Slabs", (2.6, 2.0, 1.2), 2],
    ["losa_b", "SIG14: Fractured Slabs", (2.6, 2.2, 1.0), 5],
    ["bloque_a", "SIG22: Cracked Blocks", (2.0, 2.0, 1.6), 4],
    ["pico_a", "SIG09: Dull Peaks", (2.0, 2.0, 2.4), 6],
    ["aguja_a", "SIG23: Hoodoos", (1.6, 1.6, 3.0), 8],
    ["columna_a", "SIG04: Hex Columns", (2.0, 2.0, 2.2), 9],
    ["columna_b", "SIG15: Fractured Columns", (2.0, 1.8, 2.6), 10],
    ["frag_a", "SIG16: Frags", (2.2, 2.0, 1.2), 11],
    ["laja_a", "SIG21: Slates", (2.6, 2.2, 1.0), 12],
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
    col = bpy.data.collections.new("Rocas")
    sc.collection.children.link(col)
    return col


def alta(col, nombre, sig, dims, semilla):
    me = bpy.data.meshes.new(nombre + "_guia")
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=dims, verts=bm.verts)
    bm.to_mesh(me)
    bm.free()
    guia = bpy.data.objects.new(nombre + "_guia", me)
    col.objects.link(guia)
    guia.hide_render = True
    o = bpy.data.objects.new(nombre, bpy.data.meshes.new(nombre))
    col.objects.link(o)
    m = o.modifiers.new("RF Shape Formation", "NODES")
    m.node_group = bpy.data.node_groups["RF_SetShape"]
    setp(m, {"Input_3": guia, "Input_2": bpy.data.collections[sig], "Input_11": semilla,
             "Input_17": 0.5, "Input_19": 0.08, "Input_9": 0.5, "Input_10": 1.0})
    m2 = o.modifiers.new("RF Material and Displacer", "NODES")
    m2.node_group = bpy.data.node_groups["RF_SetMat"]
    setp(m2, {"Input_3": bpy.data.images["RF_DRF_V5_33.jpg"], "Input_5": 1.0})
    return o


def baja(col, hi):
    dg = bpy.context.evaluated_depsgraph_get()
    me = bpy.data.meshes.new_from_object(hi.evaluated_get(dg))
    me.name = hi.name + "_low"
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.triangulate(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    lo = bpy.data.objects.new(hi.name + "_low", me)
    col.objects.link(lo)
    lo.matrix_world = hi.matrix_world.copy()
    d = lo.modifiers.new("dec", "DECIMATE")
    d.decimate_type = "COLLAPSE"
    d.ratio = TRIS / max(len(me.polygons), 1)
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
    mat = bpy.data.materials.new("rf_bake")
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


def hornea_ao(los):
    sc = bpy.context.scene
    sc.cycles.samples = 64
    b = sc.render.bake
    b.use_selected_to_active = False
    b.target = "VERTEX_COLORS"
    for lo in los:
        ca = lo.data.color_attributes.new("Col", "BYTE_COLOR", "CORNER")
        lo.data.color_attributes.active_color = ca
        # Cada roca sola en escena: la de al lado no le hace sombra.
        for o in los:
            o.hide_render = o is not lo
        bpy.ops.object.select_all(action="DESELECT")
        lo.select_set(True)
        bpy.context.view_layer.objects.active = lo
        bpy.ops.object.bake(type="AO")
        print("  oclusion:", lo.name)
    for o in los:
        o.hide_render = False


def normaliza(lo):
    me = lo.data
    me.transform(lo.matrix_world)
    lo.matrix_world = mathutils.Matrix()
    xs = [v.co.x for v in me.vertices]
    ys = [v.co.y for v in me.vertices]
    zs = [v.co.z for v in me.vertices]
    cx = (min(xs) + max(xs)) / 2
    cy = (min(ys) + max(ys)) / 2
    z0 = min(zs) + 0.2 * (max(zs) - min(zs))
    k = 0.65 / max(max(xs) - cx, max(ys) - cy)
    me.transform(mathutils.Matrix.Scale(k, 4) @ mathutils.Matrix.Translation((-cx, -cy, -z0)))
    # Oclusion por degradado de base a cresta, como malla_roca.
    zs = [v.co.z for v in me.vertices]
    zmin, zmax = min(zs), max(zs)
    col = me.color_attributes["Col"].data
    for poly in me.polygons:
        for li in poly.loop_indices:
            z = me.vertices[me.loops[li].vertex_index].co.z
            t = max(0.0, min(1.0, (z - zmin) / (zmax - zmin)))
            g = 0.7 + 0.3 * t
            a = 0.35 + 0.65 * col[li].color[0]
            col[li].color = (a * g, a * g, a * g, 1.0)
    me.update()


def main():
    col = prepara_escena()
    filas = math.ceil(len(ROCAS) / COLUMNAS)
    img = bpy.data.images.new("rf_normal_atlas", CELDA * COLUMNAS, CELDA * filas, alpha=False)
    img.colorspace_settings.name = "Non-Color"
    img.generated_color = (0.5, 0.5, 1.0, 1.0)
    pares = []
    for i, (nombre, sig, dims, semilla) in enumerate(ROCAS):
        hi = alta(col, nombre, sig, dims, semilla)
        # Separadas: la guia de una no debe cruzarse con el horneado de otra.
        hi.location = ((i % COLUMNAS) * 12.0, (i // COLUMNAS) * 12.0, 0.0)
        bpy.data.objects[nombre + "_guia"].location = hi.location
        bpy.context.view_layer.update()
        lo = baja(col, hi)
        uv_en_celda(lo, i, filas)
        pares.append((hi, lo))
        print("roca", nombre, len(lo.data.polygons), "tri")
    hornea_normales(pares, img)
    los = [lo for _, lo in pares]
    for hi, _ in pares:
        hi.hide_render = True
        hi.hide_viewport = True
    hornea_ao(los)
    for lo in los:
        normaliza(lo)
    os.makedirs(SALIDA, exist_ok=True)
    img.filepath_raw = NORMAL
    img.file_format = "PNG"
    img.save()
    bpy.ops.object.select_all(action="DESELECT")
    for lo in los:
        lo.select_set(True)
    bpy.context.view_layer.objects.active = los[0]
    bpy.ops.export_scene.gltf(filepath=GLB, use_selection=True, export_format="GLB",
                              export_tangents=True, export_materials="NONE",
                              export_vertex_color="ACTIVE", export_apply=True)
    print("hecho:", GLB, NORMAL)


main()
