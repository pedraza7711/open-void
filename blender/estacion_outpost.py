import bpy
import math
import os

# ============================================================
#  ESTACIÓN / OUTPOST PLANETARIO SCI-FI (BLENDER 5.2)
# ============================================================

def cleanup_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete()
    for col in list(bpy.data.collections):
        if col.name != "Collection":
            bpy.data.collections.remove(col)

def apply_bevel(obj, width=0.04, segments=2):
    try:
        mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        mod.width = width
        mod.segments = segments
        bpy.context.view_layer.objects.active = obj
        bpy.ops.object.modifier_apply(modifier="Bevel")
    except Exception:
        pass

def create_pbr_material(name, base_color, metallic=0.0, roughness=0.5, emission_color=None, emission_strength=0.0):
    if name in bpy.data.materials:
        bpy.data.materials.remove(bpy.data.materials[name])
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = base_color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        if emission_color and "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = emission_color
            bsdf.inputs["Emission Strength"].default_value = emission_strength
    return mat

def build_outpost():
    cleanup_scene()
    
    # Materiales PBR
    mat_orange = create_pbr_material("Mat_Outpost_Orange", (0.85, 0.35, 0.05, 1.0), metallic=0.15, roughness=0.35)
    mat_dark_steel = create_pbr_material("Mat_Dark_Steel", (0.10, 0.12, 0.15, 1.0), metallic=0.88, roughness=0.25)
    mat_machined_metal = create_pbr_material("Mat_Machined_Metal", (0.45, 0.48, 0.52, 1.0), metallic=0.95, roughness=0.18)
    mat_hazard = create_pbr_material("Mat_Hazard_Yellow", (0.92, 0.72, 0.05, 1.0), metallic=0.1, roughness=0.4)
    mat_glass_cyan = create_pbr_material("Mat_Visor_Cyan", (0.05, 0.75, 0.95, 1.0), metallic=0.2, roughness=0.05, emission_color=(0.05, 0.75, 0.95, 1.0), emission_strength=3.5)
    mat_fan_black = create_pbr_material("Mat_Fan_Black", (0.04, 0.04, 0.05, 1.0), metallic=0.7, roughness=0.5)

    outpost_col = bpy.data.collections.new("Outpost_Station")
    bpy.context.scene.collection.children.link(outpost_col)

    def add_box(name, loc, scale, mat):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.scale = scale
        bpy.ops.object.transform_apply(scale=True)
        obj.data.materials.append(mat)
        return obj

    def add_cyl(name, loc, radius, depth, rot=(0,0,0), mat=mat_dark_steel):
        bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.rotation_euler = rot
        bpy.ops.object.transform_apply(rotation=True)
        obj.data.materials.append(mat)
        return obj

    # 1. PLATAFORMA BASE (SKIRTING BASE)
    base_pad = add_box("Outpost_BasePad", (0, 0, 0.4), (14.0, 7.5, 0.8), mat_dark_steel)
    apply_bevel(base_pad, 0.08, 2)

    # 2. MÓDULO CENTRAL DE COMANDO Y ESCLUSA
    center_mod = add_box("Outpost_CenterModule", (0, 0, 2.2), (4.8, 5.2, 2.8), mat_orange)
    apply_bevel(center_mod, 0.15, 3)

    airlock_frame = add_box("Outpost_AirlockFrame", (0, -2.65, 1.8), (2.2, 0.35, 2.0), mat_dark_steel)
    airlock_door = add_box("Outpost_AirlockDoor", (0, -2.55, 1.7), (1.7, 0.15, 1.6), mat_machined_metal)
    hazard_visor = add_box("Outpost_HazardVisor", (0, -2.75, 2.85), (2.3, 0.45, 0.22), mat_hazard)

    # Escalinata frontal (4 escalones)
    for i in range(4):
        add_box(f"Outpost_Step_{i}", (0, -2.9 - i * 0.35, 0.9 - i * 0.18), (2.0, 0.32, 0.16), mat_dark_steel)

    # Ventana / Visor Cian lateral
    add_box("Outpost_VisorWindow", (2.42, -0.5, 2.4), (0.1, 1.6, 0.8), mat_glass_cyan)

    # 3. TORRETAS DEFENSIVAS DE DOBLE CAÑÓN
    turret_positions = [(-1.8, -1.8, 3.7), (1.2, 1.8, 3.7)]
    for idx, t_pos in enumerate(turret_positions):
        add_cyl(f"Outpost_TurretBase_{idx}", t_pos, 0.45, 0.25, mat=mat_dark_steel)
        
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.35, location=(t_pos[0], t_pos[1], t_pos[2] + 0.2))
        t_head = bpy.context.active_object
        t_head.name = f"Outpost_TurretHead_{idx}"
        t_head.scale = (1.0, 1.0, 0.65)
        bpy.ops.object.transform_apply(scale=True)
        t_head.data.materials.append(mat_dark_steel)

        for b_side in [-0.12, 0.12]:
            add_cyl(f"Outpost_Barrel_{idx}_{b_side}", (t_pos[0] + b_side, t_pos[1] - 0.45, t_pos[2] + 0.2), 0.045, 0.8, (math.radians(90), 0, 0), mat_machined_metal)

    # 4. MÓDULO IZQUIERDO (SILOS Y TUBERÍAS)
    silo_x_coords = [-3.8, -5.6]
    for idx, s_x in enumerate(silo_x_coords):
        add_cyl(f"Outpost_Silo_{idx}", (s_x, 0, 2.6), 0.95, 3.6, mat=mat_orange)

        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.95, location=(s_x, 0, 4.4))
        dome = bpy.context.active_object
        dome.name = f"Outpost_SiloDome_{idx}"
        dome.scale = (1.0, 1.0, 0.4)
        bpy.ops.object.transform_apply(scale=True)
        dome.data.materials.append(mat_dark_steel)

        add_cyl(f"Outpost_SiloMesh_{idx}", (s_x, 0, 2.6), 0.98, 0.8, mat=mat_dark_steel)

        for ang in [0, 120, 240]:
            rad_ang = math.radians(ang)
            px = s_x + math.cos(rad_ang) * 0.98
            py = math.sin(rad_ang) * 0.98
            add_box(f"Outpost_SiloCol_{idx}_{ang}", (px, py, 2.6), (0.12, 0.12, 3.5), mat_machined_metal)

    # Tuberías conectoras
    for p_y in [-0.6, 0.6]:
        add_cyl(f"Outpost_Pipe_{p_y}", (-3.0, p_y, 3.2), 0.12, 2.4, (0, math.radians(90), 0), mat_machined_metal)

    # 5. MÓDULO DERECHO (REFRIGERACIÓN HVAC)
    hvac_module = add_box("Outpost_HVACModule", (4.2, 0, 2.4), (3.6, 5.0, 3.2), mat_orange)
    apply_bevel(hvac_module, 0.12, 2)

    # Extractores superiores 2x2
    fan_coords = [(3.4, -1.2), (5.0, -1.2), (3.4, 1.2), (5.0, 1.2)]
    for idx, (fx, fy) in enumerate(fan_coords):
        add_cyl(f"Outpost_FanRim_{idx}", (fx, fy, 4.1), 0.65, 0.2, mat=mat_dark_steel)
        add_cyl(f"Outpost_FanCenter_{idx}", (fx, fy, 4.05), 0.55, 0.08, mat=mat_fan_black)

    # Rejillas laterales louvers
    for i in range(3):
        add_box(f"Outpost_Louver_{i}", (6.02, -1.4 + i * 1.4, 2.4), (0.08, 1.0, 1.8), mat_dark_steel)

    # 6. ANTENAS Y SENSORES
    add_cyl("Outpost_AntennaMast", (0.8, 1.6, 4.5), 0.04, 1.8, mat=mat_machined_metal)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(0.8, 1.6, 5.4))
    dish = bpy.context.active_object
    dish.name = "Outpost_AntennaDish"
    dish.scale = (1.0, 1.0, 0.3)
    dish.rotation_euler = (math.radians(30), 0, 0)
    bpy.ops.object.transform_apply(scale=True)
    dish.data.materials.append(mat_dark_steel)

    # 7. ANCLAR A NODO RAÍZ Y EXPORTAR GLB
    ancla = bpy.data.objects.new("ESTACION_OUTPOST", None)
    outpost_col.objects.link(ancla)
    
    for ob in list(bpy.data.objects):
        if ob is not ancla and ob.parent is None:
            ob.parent = ancla

    assets_dir = r"E:/naves mmo/client/assets"
    os.makedirs(assets_dir, exist_ok=True)
    export_path = os.path.join(assets_dir, "estacion_outpost.glb")

    for ob in bpy.data.objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = ancla

    bpy.ops.export_scene.gltf(
        filepath=export_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_materials='EXPORT'
    )
    print(f"[OUTPOST] Estación espacial creada y exportada con éxito en: {export_path}")
    return export_path

if __name__ == "__main__":
    build_outpost()
