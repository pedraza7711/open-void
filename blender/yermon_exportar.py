# ============================================================
#  Exporta el yermón a Godot: client/assets/fauna/yermon/yermon.glb
#
#     E:/BLENDER/blender.exe -b blender/yermon.blend --python blender/yermon_exportar.py
#
#  - Solo los huesos de deformación (los controles e IK se hornean en las
#    animaciones al muestrear).
#  - El casco (6.700 caras del campo fino) se decima a ~1.200.
#  - El pelo va en tres versiones: lod0 (todas las tarjetas), lod1 y lod2
#    con menos tarjetas y más anchas. Godot las alterna por distancia con
#    visibility_range (la decimación automática destrozaría las tarjetas).
#  - No guarda el .blend: lo de aquí solo vale para el glb.
# ============================================================

import bpy, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import yermon_pelo
import yermon_rig

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "client", "assets", "fauna", "yermon", "yermon.glb")

rig = bpy.data.objects["yermon_rig"]
cuerpo = bpy.data.objects["yermon_cuerpo"]
pelo = bpy.data.objects["yermon_pelo"]
pelo.name = "yermon_pelo_lod0"


def _ctx(ob):
    return bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob],
                                     selected_editable_objects=[ob])


# --- casco decimado ---
casco = bpy.data.objects["yermon_casco"]
dec = casco.modifiers.new("decima", 'DECIMATE')
dec.ratio = 1200 / max(len(casco.data.polygons), 1)
with _ctx(casco):
    bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
    bpy.ops.object.modifier_apply(modifier=dec.name)
print("casco:", len(casco.data.polygons), "caras")

# --- pelo para la media y la larga distancia ---
puntos = (yermon_pelo.TRAMOS + 1) * 2
mat_pelo = pelo.data.materials[0]
excluir = lambda P: (P[:, 2] > 2.7) & (P[:, 1] > 2.45) & (P[:, 1] < 3.15) & (abs(P[:, 0]) < 0.62)
for nivel, n, ancho in ((1, 1500, 1.6), (2, 480, 2.6)):
    ob = yermon_pelo.tarjetas(cuerpo, nombre="yermon_pelo_lod%d" % nivel, n_obj=n, semilla=7 + nivel,
                              excluir=excluir, ensancha=ancho)
    ob.data.materials.append(mat_pelo)
    yermon_rig.pesar_pelo(ob, cuerpo, rig, puntos)
    print("pelo lod%d:" % nivel, len(ob.data.polygons), "caras")

# --- selección: el rig y sus mallas, nada del estudio ---
for o in bpy.context.view_layer.objects:
    o.select_set(False)
exportar = [rig] + [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == rig]
for o in exportar:
    o.hide_set(False)
    o.hide_render = False
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
print("exporta:", sorted(o.name for o in exportar))

# todas las acciones; el rig empieza sin ninguna puesta (pose de reposo)
rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.location = (0, 0, 0)
    pb.rotation_quaternion = (1, 0, 0, 0)

# las claves están a 30 fps (yermon_anim.FPS); con la escena a 24 el glb
# estiraba todas las animaciones un 25 %
bpy.context.scene.render.fps = 30
bpy.context.scene.render.fps_base = 1.0

os.makedirs(os.path.dirname(SALIDA), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=SALIDA,
    export_format='GLB',
    use_selection=True,
    export_yup=True,
    export_apply=False,
    export_texcoords=True,
    export_normals=True,
    export_vertex_color='ACTIVE',
    export_skins=True,
    export_all_influences=False,
    export_def_bones=True,
    export_animations=True,
    export_animation_mode='ACTIONS',
    export_force_sampling=True,
    export_frame_step=1,
    export_optimize_animation_size=True,
    export_anim_single_armature=True,
    export_reset_pose_bones=True,
    export_morph=False,
)
print("glb:", SALIDA, os.path.getsize(SALIDA) // 1024, "KB")
