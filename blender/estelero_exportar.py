# ============================================================
#  Exporta el estelero a Godot: client/assets/fauna/estelero/estelero.glb
#
#     E:/BLENDER/blender.exe -b blender/estelero.blend --python blender/estelero_exportar.py
#
#  - Solo los huesos de deformación y todas las acciones (a 30 fps).
#  - Las plumas del cuerpo van en tres versiones: lod0 (todas), lod1 (menos
#    y más grandes) y lod2 (ninguna: de lejos basta la piel pintada). Godot
#    las alterna con visibility_range. Las remeras, la cola y las cintas van
#    siempre: son la silueta.
#  - Pico, mandíbula, patas y cuerpo se deciman (salen del campo fino).
#  - No guarda el .blend.
# ============================================================

import bpy, os, sys
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import estelero
import estelero_rig

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "client", "assets", "fauna", "estelero", "estelero.glb")

rig = bpy.data.objects["estelero_rig"]
cuerpo = bpy.data.objects["estelero_cuerpo"]
plumas = bpy.data.objects["estelero_plumas"]
plumas.name = "estelero_plumas_lod0"
mat = plumas.data.materials[0]
ala = estelero.info_ala()
ob = estelero.plumas_cuerpo(cuerpo, n=700, semilla=6, nombre="estelero_plumas_lod1", ensancha=1.8)
ob.data.materials.append(mat)
estelero_rig.pesar_tarjetas(ob, rig, ala, cuerpo)
print("plumas lod1:", len(ob.data.polygons), "caras")

# las piezas que salen del campo fino traen demasiadas caras para lo que miden
def _ctx(o):
    return bpy.context.temp_override(object=o, active_object=o, selected_objects=[o],
                                     selected_editable_objects=[o])


for nombre, caras in (("estelero_pico", 700), ("estelero_mandibula", 450), ("estelero_patas", 600),
                      ("estelero_cuerpo", 3200)):
    o = bpy.data.objects[nombre]
    dec = o.modifiers.new("decima", 'DECIMATE')
    dec.ratio = caras / max(len(o.data.polygons), 1)
    with _ctx(o):
        bpy.ops.object.modifier_move_to_index(modifier=dec.name, index=0)
        bpy.ops.object.modifier_apply(modifier=dec.name)
    print(nombre, len(o.data.polygons), "caras")

for o in bpy.context.view_layer.objects:
    o.select_set(False)
exportar = [rig] + [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == rig]
for o in exportar:
    o.hide_set(False)
    o.hide_render = False
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
print("exporta:", sorted(o.name for o in exportar))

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
