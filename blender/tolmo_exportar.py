# ============================================================
#  Exporta el tolmo a Godot: client/assets/fauna/tolmo/tolmo.glb
#
#     E:/BLENDER/blender.exe -b blender/tolmo.blend --python blender/tolmo_exportar.py
#
#  - Solo los huesos de deformación, más raiz y centro (sin ellos no hay root
#    motion) y todas las acciones, a 30 fps, con la IK horneada.
#  - Las piezas pequeñas y rígidas se juntan por material (dientes y garras,
#    fosas, ojos, párpados): un objeto por material y no decenas sueltos. Cada
#    vértice conserva su grupo, así que cada diente sigue a su hueso.
#  - La forma correctora del pecho (corr_lanzar) va como forma de la malla, con
#    su animación dentro de la acción de lanzar.
#  - No guarda el .blend.
# ============================================================

import bpy, os

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "client", "assets", "fauna", "tolmo", "tolmo.glb")

rig = bpy.data.objects["tolmo_rig"]


def _juntar(nombre, objs):
    objs = [o for o in objs if o is not None]
    if not objs:
        return None
    if len(objs) == 1:
        objs[0].name = nombre
        return objs[0]
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    for o in objs:
        o.hide_set(False)
        o.select_set(True)
    activo = objs[0]
    with bpy.context.temp_override(active_object=activo, object=activo, selected_objects=objs,
                                   selected_editable_objects=objs):
        bpy.ops.object.join()
    activo.name = nombre
    activo.data.name = nombre
    return activo


def de(*pref):
    # se vuelve a mirar cada vez: el join borra los objetos que absorbe
    return [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == rig and o.name.startswith(pref)]
_juntar("tolmo_dientes", de("diente_", "colmillo_", "garra_"))
_juntar("tolmo_fosas", de("tolmo_fosa_"))
_juntar("tolmo_ojos", de("tolmo_ojo_"))
_juntar("tolmo_parpados", de("tolmo_parpado_"))

# raiz y centro no deforman, pero el root motion vive en la raiz
for n in ("raiz", "centro"):
    rig.data.bones[n].use_deform = True

for o in bpy.context.view_layer.objects:
    o.select_set(False)
exportar = [rig] + [o for o in bpy.data.objects if o.type == 'MESH' and o.parent == rig
                    and not o.name.endswith("_alta")]
for o in exportar:
    o.hide_set(False)
    o.hide_render = False
    o.select_set(True)
bpy.context.view_layer.objects.active = rig
print("exporta:", [o.name for o in exportar[1:]], sum(len(o.data.polygons) for o in exportar[1:]), "caras")

rig.animation_data.action = None
cu = bpy.data.objects["tolmo_cuerpo"]
if cu.data.shape_keys and cu.data.shape_keys.animation_data:
    cu.data.shape_keys.animation_data.action = None
for kb in (cu.data.shape_keys.key_blocks if cu.data.shape_keys else []):
    if kb.name != "Basis":
        kb.value = 0.0
for pb in rig.pose.bones:
    pb.rotation_mode = 'QUATERNION'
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
    export_reset_pose_bones=True, export_morph=True, export_morph_normal=False,
    export_morph_animation=True)
print("glb:", SALIDA, os.path.getsize(SALIDA) // 1024, "KB")

# Lo que el glTF no lleva: la curva de la correctora (el exportador no recoge la de la forma cuando
# va en la acción del rig) y los datos de cada acción (fotograma en que suelta la piedra, el golpe,
# la mano, la velocidad de las marchas). Tolmo.gd los aplica al reproducir.
import json
datos = {"fps": 30, "acciones": {}}
for act in bpy.data.actions:
    if not act.use_fake_user or act.name.startswith("piedra"):
        continue
    d = {"fotogramas": int(act.frame_range[1]), "ciclo": bool(act.get("ciclo"))}
    for k in ("suelta", "golpe", "mano", "velocidad"):
        if k in act.keys():
            v = act[k]
            d[k] = v if isinstance(v, str) else round(float(v), 3)
    for capa in act.layers:
        for tira in capa.strips:
            for cb in tira.channelbags:
                for fc in cb.fcurves:
                    if fc.data_path.startswith('key_blocks["corr_lanzar"]'):
                        d["corr_lanzar"] = [round(fc.evaluate(f), 3) for f in range(d["fotogramas"] + 1)]
    datos["acciones"][act.name] = d
with open(os.path.join(os.path.dirname(SALIDA), "tolmo_datos.json"), "w", encoding="utf-8") as f:
    json.dump(datos, f, ensure_ascii=False, indent=1)
print("datos:", {k: sorted(v.keys()) for k, v in datos["acciones"].items()})
