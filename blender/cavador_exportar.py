# ============================================================
#  Exporta el cavador de dunas a Godot: client/assets/fauna/cavador/cavador.glb
#
#     E:/BLENDER/blender.exe -b blender/cavador.blend --python blender/cavador_exportar.py
#
#  - Solo los huesos de deformación (sin raiz/centro no hay root motion: esos
#    dos se fuerzan a exportar) y todas las acciones, a 30 fps.
#  - Las piezas que salen del campo fino se deciman (traen demasiadas caras
#    para lo que miden). Placas, peines y pala ya salen ligeras.
#  - No guarda el .blend.
# ============================================================

import bpy, os, sys

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "client", "assets", "fauna", "cavador", "cavador.glb")

rig = bpy.data.objects["cavador_rig"]


def _ctx(o):
    return bpy.context.temp_override(object=o, active_object=o, selected_objects=[o],
                                     selected_editable_objects=[o])


for nombre, caras in (("cavador_cuerpo", 6000), ("cavador_aletas", 1800), ("cavador_snorkels", 900),
                      ("cavador_timon", 700), ("cavador_mandibula", 900), ("cavador_pala", 1600)):
    o = bpy.data.objects[nombre]
    antes = len(o.data.polygons)
    if antes > caras:
        dec = o.modifiers.new("decima", 'DECIMATE')
        dec.ratio = caras / antes
        with _ctx(o):
            bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
            bpy.ops.object.modifier_apply(modifier=dec.name)
    print(nombre, antes, "->", len(o.data.polygons), "caras")

# raiz y centro no deforman, pero el root motion vive en la raiz
for n in ("raiz", "centro"):
    rig.data.bones[n].use_deform = True

for o in bpy.context.view_layer.objects:
    o.select_set(False)
exportar = [rig] + [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == rig]
for o in exportar:
    o.hide_set(False)
    o.hide_render = False
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
print("exporta:", len(exportar), "objetos;", sum(len(o.data.polygons) for o in exportar[1:]), "caras")

rig.animation_data.action = None
for pb in rig.pose.bones:
    pb.location = (0, 0, 0)
    pb.rotation_quaternion = (1, 0, 0, 0)
bpy.context.scene.render.fps = 30
bpy.context.scene.render.fps_base = 1.0

os.makedirs(os.path.dirname(SALIDA), exist_ok=True)
bpy.ops.export_scene.gltf(
    filepath=SALIDA, export_format='GLB', use_selection=True, export_yup=True, export_apply=False,
    export_texcoords=True, export_normals=True, export_vertex_color='ACTIVE', export_skins=True,
    export_all_influences=False, export_def_bones=True, export_animations=True,
    export_animation_mode='ACTIONS', export_force_sampling=True, export_frame_step=1,
    export_optimize_animation_size=True, export_anim_single_armature=True,
    export_reset_pose_bones=True, export_morph=False)
print("glb:", SALIDA, os.path.getsize(SALIDA) // 1024, "KB")
