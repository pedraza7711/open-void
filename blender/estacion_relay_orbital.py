import bpy
import math
import os

# ============================================================
#  ESTACIÓN ESPACIAL 2: ORBITAL RELAY & FUELING HUB (BLENDER 5.2)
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

def build_orbital_relay():
    cleanup_scene()

    # Materiales PBR
    mat_white_titanium = create_pbr_material("Mat_Relay_White", (0.88, 0.90, 0.92, 1.0), metallic=0.75, roughness=0.22)
    mat_dark_gunmetal = create_pbr_material("Mat_Relay_Gunmetal", (0.12, 0.14, 0.18, 1.0), metallic=0.90, roughness=0.28)
    mat_cobalt_blue = create_pbr_material("Mat_Relay_Cobalt", (0.08, 0.45, 0.85, 1.0), metallic=0.60, roughness=0.30)
    mat_solar = create_pbr_material("Mat_Solar_Cells", (0.02, 0.08, 0.25, 1.0), metallic=0.85, roughness=0.10)
    mat_cyan_glow = create_pbr_material("Mat_Cyan_Plasma", (0.05, 0.85, 1.0, 1.0), metallic=0.2, roughness=0.05, emission_color=(0.05, 0.85, 1.0, 1.0), emission_strength=7.0)
    mat_beacon_red = create_pbr_material("Mat_Beacon_Red", (1.0, 0.1, 0.05, 1.0), metallic=0.1, roughness=0.2, emission_color=(1.0, 0.1, 0.05, 1.0), emission_strength=10.0)

    relay_col = bpy.data.collections.new("Relay_Station")
    bpy.context.scene.collection.children.link(relay_col)

    def add_box(name, loc, scale, mat):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.scale = scale
        bpy.ops.object.transform_apply(scale=True)
        obj.data.materials.append(mat)
        return obj

    def add_cyl(name, loc, radius, depth, rot=(0,0,0), mat=mat_dark_gunmetal):
        bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, location=loc)
        obj = bpy.context.active_object
        obj.name = name
        obj.rotation_euler = rot
        bpy.ops.object.transform_apply(rotation=True)
        obj.data.materials.append(mat)
        return obj

    # 1. NÚCLEO CENTRAL Y TORRE PRINCIPAL (CENTRAL HUB & SPIRE)
    hub_core = add_cyl("Relay_CentralHub", (0, 0, 0), 1.8, 6.0, mat=mat_white_titanium)
    apply_bevel(hub_core, 0.1, 3)

    # Anillos mecánicos de soporte del núcleo
    add_cyl("Relay_HubRing_Top", (0, 0, 2.2), 2.0, 0.4, mat=mat_dark_gunmetal)
    add_cyl("Relay_HubRing_Bot", (0, 0, -2.2), 2.0, 0.4, mat=mat_dark_gunmetal)

    # Mástil superior de comunicaciones
    add_cyl("Relay_TopSpire", (0, 0, 4.2), 0.25, 2.4, mat=mat_dark_gunmetal)
    
    # Antena Parabólica Principal en la cúspide
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.1, location=(0, 0, 5.2))
    dish = bpy.context.active_object
    dish.name = "Relay_MainDish"
    dish.scale = (1.0, 1.0, 0.25)
    dish.rotation_euler = (math.radians(180), 0, 0)
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    dish.data.materials.append(mat_white_titanium)

    # Luz de baliza roja en la punta
    add_cyl("Relay_BeaconLight", (0, 0, 5.6), 0.08, 0.25, mat=mat_beacon_red)

    # 2. ANILLO GIRATORIO HABITABLE & ENERGÍA (ROTATING HABITAT RING)
    ring_num_segments = 16
    ring_radius = 5.8
    for i in range(ring_num_segments):
        angle = (2.0 * math.pi / ring_num_segments) * i
        rx = math.cos(angle) * ring_radius
        ry = math.sin(angle) * ring_radius
        
        pod = add_box(f"Relay_RingSegment_{i}", (rx, ry, 0), (1.4, 1.4, 0.9), mat_white_titanium if i % 2 == 0 else mat_cobalt_blue)
        pod.rotation_euler = (0, 0, angle)
        bpy.ops.object.transform_apply(rotation=True)

    # Rayos estructurales de conexión entre núcleo y anillo (4 brazos)
    for ang_deg in [0, 90, 180, 270]:
        rad_a = math.radians(ang_deg)
        bx = math.cos(rad_a) * (ring_radius * 0.5)
        by = math.sin(rad_a) * (ring_radius * 0.5)
        arm = add_box(f"Relay_SupportArm_{ang_deg}", (bx, by, 0), (ring_radius, 0.35, 0.35), mat_dark_gunmetal)
        arm.rotation_euler = (0, 0, rad_a)
        bpy.ops.object.transform_apply(rotation=True)

    # 3. PANELES SOLARES Y RADIADORES (SOLAR WINGS & RADIATORS)
    solar_arm_angles = [45, 135, 225, 315]
    for idx, s_ang in enumerate(solar_arm_angles):
        rad_s = math.radians(s_ang)
        sx = math.cos(rad_s) * 8.2
        sy = math.sin(rad_s) * 8.2
        
        # Brazo extensor
        ext = add_box(f"Relay_SolarExtension_{idx}", (sx * 0.6, sy * 0.6, 0), (3.8, 0.2, 0.2), mat_dark_gunmetal)
        ext.rotation_euler = (0, 0, rad_s)
        bpy.ops.object.transform_apply(rotation=True)

        # Matriz de paneles fotovoltaicos
        wing = add_box(f"Relay_SolarWing_{idx}", (sx, sy, 0), (3.2, 1.8, 0.06), mat_solar)
        wing.rotation_euler = (0, math.radians(90), rad_s)
        bpy.ops.object.transform_apply(rotation=True)

    # 4. TANQUES DE COMBUSTIBLE ESFÉRICOS (FUEL PODS)
    fuel_coords = [
        (2.8, 0, -2.4), (-2.8, 0, -2.4),
        (0, 2.8, -2.4), (0, -2.8, -2.4)
    ]
    for idx, (fx, fy, fz) in enumerate(fuel_coords):
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.9, location=(fx, fy, fz))
        tank = bpy.context.active_object
        tank.name = f"Relay_FuelSphere_{idx}"
        tank.data.materials.append(mat_cobalt_blue)
        
        # Anillo metálico de amarre
        add_cyl(f"Relay_FuelFrame_{idx}", (fx, fy, fz), 0.95, 0.25, mat=mat_dark_gunmetal)

    # 5. ANILLO INFERIOR DE IMPULSIÓN Y REACTORES DE PLASMA (CYAN GLOW)
    add_cyl("Relay_PlasmaCore_Rim", (0, 0, -3.2), 1.6, 0.5, mat=mat_dark_gunmetal)
    add_cyl("Relay_PlasmaCore_Glow", (0, 0, -3.4), 1.4, 0.4, mat=mat_cyan_glow)

    # Ventanas de control en la cubierta superior (Anillo de miradores)
    for i in range(8):
        ang_w = (2.0 * math.pi / 8.0) * i
        wx = math.cos(ang_w) * 1.82
        wy = math.sin(ang_w) * 1.82
        add_box(f"Relay_Visor_{i}", (wx, wy, 1.8), (0.1, 0.6, 0.35), mat_cyan_glow)

    # 6. ANCLAR A NODO RAÍZ Y EXPORTAR GLB
    ancla = bpy.data.objects.new("ESTACION_RELAY_ORBITAL", None)
    relay_col.objects.link(ancla)

    for ob in list(bpy.data.objects):
        if ob is not ancla and ob.parent is None:
            ob.parent = ancla

    assets_dir = r"E:/naves mmo/client/assets"
    os.makedirs(assets_dir, exist_ok=True)
    export_path = os.path.join(assets_dir, "estacion_relay_orbital.glb")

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
    print(f"[RELAY] Estación espacial orbital creada y exportada con éxito en: {export_path}")
    return export_path

if __name__ == "__main__":
    build_orbital_relay()
