import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler, Matrix

# =============================================================
# Asset 24 - Sci-Fi Jungle Base Design #2 (Base Habitada con Dron)
# Blender 5.2.1 LTS (NO scene.node_tree -> sin compositor)
# Bloom = materiales emisivos + point lights por foco
# =============================================================

random.seed(2424)

# -------------------------------------------------------------
# COLOR & UTILITIES
# -------------------------------------------------------------
def srgb_to_linear(hex_str, alpha=1.0):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (to_lin(r), to_lin(g), to_lin(b), alpha)


def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if len(bpy.data.scenes) == 0:
        scene = bpy.data.scenes.new("Scene")
    else:
        scene = bpy.data.scenes[0]
    bpy.context.window.scene = scene
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    main_col = bpy.data.collections.new("Collection")
    scene.collection.children.link(main_col)
    return main_col


def apply_bevel_and_weighted_normals(obj, width=0.04, segments=3):
    """AAA spec: Bevel 0.04m / 3 segments + Weighted Normal."""
    if not obj or obj.type != 'MESH':
        return
    try:
        bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        bevel_mod.width = width
        bevel_mod.segments = segments
        bevel_mod.limit_method = 'ANGLE'
        bevel_mod.angle_limit = math.radians(30)
        bevel_mod.harden_normals = True
        wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn_mod.keep_sharp = True
    except Exception as e:
        print(f"Warning: Could not apply modifiers to {obj.name}: {e}")


def set_bsdf_input(bsdf, name_primary, name_fallback, value):
    if name_primary in bsdf.inputs:
        bsdf.inputs[name_primary].default_value = value
    elif name_fallback in bsdf.inputs:
        bsdf.inputs[name_fallback].default_value = value


# -------------------------------------------------------------
# PRIMITIVE HELPERS
# -------------------------------------------------------------
def create_box(name, location, scale, rotation=(0, 0, 0), mat=None, collection=None, bevel=True, bevel_width=0.04):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=bevel_width)
    return obj


def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0, 0, 0),
                    mat=None, collection=None, bevel=True, bevel_width=0.03, scale=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                        location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if scale:
        obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=bevel_width)
    return obj


def create_cone(name, location, radius1, radius2, depth, vertices=32, rotation=(0, 0, 0),
                mat=None, collection=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2,
                                    depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj


def create_sphere(name, location, radius, mat=None, collection=None, segments=24, rings=12,
                  scale=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings,
                                         radius=radius, location=location)
    obj = bpy.context.active_object
    obj.name = name
    if scale:
        obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    bpy.ops.object.shade_smooth()
    return obj


def create_torus(name, location, major_r, minor_r, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_torus_add(location=location, major_radius=major_r,
                                     minor_radius=minor_r, major_segments=28, minor_segments=10)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    bpy.ops.object.shade_smooth()
    return obj


def add_point_light(col, name, location, color_hex, energy, size=0.4):
    ld = bpy.data.lights.new(name=name, type='POINT')
    ld.energy = energy
    ld.color = srgb_to_linear(color_hex)[:3]
    ld.shadow_soft_size = size
    lo = bpy.data.objects.new(name=name, object_data=ld)
    lo.location = location
    col.objects.link(lo)
    return lo


# -------------------------------------------------------------
# MATERIALS SETUP
# -------------------------------------------------------------
def create_materials():
    mats = {}

    # Helper for noise texturing
    def add_pbr_noise(mat, bsdf, scale=35.0, detail=4.0, roughness_val=0.4, bump_strength=0.08):
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        links = mat.node_tree.links

        noise = nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = scale
        noise.inputs['Detail'].default_value = detail

        bump = nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = bump_strength
        bump.inputs['Distance'].default_value = 0.02

        links.new(noise.outputs['Factor'], bump.inputs['Height'])
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

    # 1. Industrial Orange (#D95F26)
    m1 = bpy.data.materials.new("IndustrialOrange")
    m1.use_nodes = True
    b1 = m1.node_tree.nodes.get("Principled BSDF")
    b1.inputs['Base Color'].default_value = srgb_to_linear("#D95F26")
    set_bsdf_input(b1, 'Metallic', 'Metallic', 0.15)
    set_bsdf_input(b1, 'Roughness', 'Roughness', 0.35)
    add_pbr_noise(m1, b1, scale=40.0, bump_strength=0.06)
    mats['orange'] = m1

    # 2. Graphite Chassis (#3A3F47)
    m2 = bpy.data.materials.new("GraphiteChassis")
    m2.use_nodes = True
    b2 = m2.node_tree.nodes.get("Principled BSDF")
    b2.inputs['Base Color'].default_value = srgb_to_linear("#3A3F47")
    set_bsdf_input(b2, 'Metallic', 'Metallic', 0.75)
    set_bsdf_input(b2, 'Roughness', 'Roughness', 0.38)
    add_pbr_noise(m2, b2, scale=50.0, bump_strength=0.1)
    mats['graphite'] = m2

    # 3. Dark Metal Trim (#1C2026)
    m3 = bpy.data.materials.new("DarkMetalTrim")
    m3.use_nodes = True
    b3 = m3.node_tree.nodes.get("Principled BSDF")
    b3.inputs['Base Color'].default_value = srgb_to_linear("#1C2026")
    set_bsdf_input(b3, 'Metallic', 'Metallic', 0.85)
    set_bsdf_input(b3, 'Roughness', 'Roughness', 0.25)
    mats['dark_metal'] = m3

    # 4. Tropical Jungle Foliage (#4D6236)
    m4 = bpy.data.materials.new("JungleFoliage")
    m4.use_nodes = True
    b4 = m4.node_tree.nodes.get("Principled BSDF")
    b4.inputs['Base Color'].default_value = srgb_to_linear("#4D6236")
    set_bsdf_input(b4, 'Metallic', 'Metallic', 0.0)
    set_bsdf_input(b4, 'Roughness', 'Roughness', 0.65)
    mats['foliage'] = m4

    # 5. Jungle Ground Terrain (#2A361B)
    m5 = bpy.data.materials.new("JungleGround")
    m5.use_nodes = True
    b5 = m5.node_tree.nodes.get("Principled BSDF")
    b5.inputs['Base Color'].default_value = srgb_to_linear("#2A361B")
    set_bsdf_input(b5, 'Metallic', 'Metallic', 0.05)
    set_bsdf_input(b5, 'Roughness', 'Roughness', 0.85)
    add_pbr_noise(m5, b5, scale=20.0, bump_strength=0.25)
    mats['ground'] = m5

    # 6. Solar Panel Blue (#4A6984)
    m6 = bpy.data.materials.new("SolarPanelBlue")
    m6.use_nodes = True
    b6 = m6.node_tree.nodes.get("Principled BSDF")
    b6.inputs['Base Color'].default_value = srgb_to_linear("#4A6984")
    set_bsdf_input(b6, 'Metallic', 'Metallic', 0.70)
    set_bsdf_input(b6, 'Roughness', 'Roughness', 0.18)
    mats['solar_blue'] = m6

    # 7. Bright Yellow Emission Terminal (#F4D03F, Strength 10.0)
    m7 = bpy.data.materials.new("EmissiveYellow")
    m7.use_nodes = True
    b7 = m7.node_tree.nodes.get("Principled BSDF")
    b7.inputs['Base Color'].default_value = srgb_to_linear("#F4D03F")
    if 'Emission' in b7.inputs:
        b7.inputs['Emission'].default_value = srgb_to_linear("#F4D03F")
    elif 'Emission Color' in b7.inputs:
        b7.inputs['Emission Color'].default_value = srgb_to_linear("#F4D03F")
    if 'Emission Strength' in b7.inputs:
        b7.inputs['Emission Strength'].default_value = 10.0
    mats['emissive_yellow'] = m7

    # 8. Cyan Window & Status Emission (#00E5FF, Strength 8.0)
    m8 = bpy.data.materials.new("EmissiveCyan")
    m8.use_nodes = True
    b8 = m8.node_tree.nodes.get("Principled BSDF")
    b8.inputs['Base Color'].default_value = srgb_to_linear("#00E5FF")
    if 'Emission' in b8.inputs:
        b8.inputs['Emission'].default_value = srgb_to_linear("#00E5FF")
    elif 'Emission Color' in b8.inputs:
        b8.inputs['Emission Color'].default_value = srgb_to_linear("#00E5FF")
    if 'Emission Strength' in b8.inputs:
        b8.inputs['Emission Strength'].default_value = 8.0
    mats['emissive_cyan'] = m8

    # 9. Red Warning Emission (#FF3300, Strength 6.0)
    m9 = bpy.data.materials.new("EmissiveRed")
    m9.use_nodes = True
    b9 = m9.node_tree.nodes.get("Principled BSDF")
    b9.inputs['Base Color'].default_value = srgb_to_linear("#FF3300")
    if 'Emission' in b9.inputs:
        b9.inputs['Emission'].default_value = srgb_to_linear("#FF3300")
    elif 'Emission Color' in b9.inputs:
        b9.inputs['Emission Color'].default_value = srgb_to_linear("#FF3300")
    if 'Emission Strength' in b9.inputs:
        b9.inputs['Emission Strength'].default_value = 6.0
    mats['emissive_red'] = m9

    # 10. Hazard Stripes Material (#E5AE24 / #111111)
    m10 = bpy.data.materials.new("HazardStripes")
    m10.use_nodes = True
    nodes10 = m10.node_tree.nodes
    links10 = m10.node_tree.links
    b10 = nodes10.get("Principled BSDF")
    
    tex_coord = nodes10.new('ShaderNodeTexCoord')
    mapping = nodes10.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    mapping.inputs['Scale'].default_value[0] = 8.0
    
    wave = nodes10.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 5.0
    wave.inputs['Distortion'].default_value = 0.0
    
    val_to_rgb = nodes10.new('ShaderNodeValToRGB')
    val_to_rgb.color_ramp.interpolation = 'CONSTANT'
    val_to_rgb.color_ramp.elements[0].position = 0.5
    val_to_rgb.color_ramp.elements[0].color = srgb_to_linear("#111111")
    val_to_rgb.color_ramp.elements[1].position = 0.501
    val_to_rgb.color_ramp.elements[1].color = srgb_to_linear("#E5AE24")
    
    links10.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links10.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links10.new(wave.outputs['Color'], val_to_rgb.inputs['Factor'])
    links10.new(val_to_rgb.outputs['Color'], b10.inputs['Base Color'])
    set_bsdf_input(b10, 'Roughness', 'Roughness', 0.4)
    mats['hazard'] = m10

    # 11. White Painted Steel (#D0D5DD)
    m11 = bpy.data.materials.new("WhiteSteel")
    m11.use_nodes = True
    b11 = m11.node_tree.nodes.get("Principled BSDF")
    b11.inputs['Base Color'].default_value = srgb_to_linear("#D0D5DD")
    set_bsdf_input(b11, 'Metallic', 'Metallic', 0.20)
    set_bsdf_input(b11, 'Roughness', 'Roughness', 0.30)
    mats['white_steel'] = m11

    return mats


# -------------------------------------------------------------
# 1. GROUND TERRAIN & X-TRUSS SUPPORTS WITH VINES
# -------------------------------------------------------------
def build_ground_and_supports(mats, col):
    print("Building Ground & X-Truss Support Legs with Jungle Vines...")
    
    # Large Ground Base Slab
    ground = create_box("Ground_Terrain", (0.0, 0.0, -0.4), (24.0, 24.0, 0.8),
                        mat=mats['ground'], collection=col, bevel=False)
    
    # Ground details / rock mounds
    for i in range(8):
        rx = random.uniform(-9.0, 9.0)
        ry = random.uniform(-9.0, 9.0)
        rz = random.uniform(-0.1, 0.3)
        rs = random.uniform(1.2, 3.2)
        create_sphere(f"Ground_Rock_{i}", (rx, ry, rz), radius=rs,
                      mat=mats['ground'], collection=col, scale=(1.2, 1.0, 0.4))

    # X-Truss Pillars elevating the base (Z=0.0 to Z=3.6)
    # Positions of 6 main support leg columns under main module
    leg_coords = [
        ( 3.6,  3.2), (-3.6,  3.2),
        ( 3.6, -1.2), (-3.6, -1.2),
        ( 3.6, -5.2), (-3.6, -5.2),
    ]

    for idx, (lx, ly) in enumerate(leg_coords):
        # Anchor pad on ground
        create_box(f"Leg_Pad_{idx}", (lx, ly, 0.15), (1.2, 1.2, 0.3),
                   mat=mats['dark_metal'], collection=col)
        
        # Main vertical pillar leg
        create_box(f"Leg_Pillar_{idx}", (lx, ly, 1.8), (0.45, 0.45, 3.3),
                   mat=mats['graphite'], collection=col)

        # Diagonal X-lattice struts between pillars
        if lx > 0 and (idx % 2 == 0):
            opposite_x = -lx
            mid_y = ly
            # X-brace strut 1
            b1 = create_box(f"XBrace_A_{idx}", (0.0, mid_y, 1.8), (7.4, 0.15, 0.15),
                            rotation=(0, math.radians(22), 0), mat=mats['graphite'], collection=col, bevel=False)
            b2 = create_box(f"XBrace_B_{idx}", (0.0, mid_y, 1.8), (7.4, 0.15, 0.15),
                            rotation=(0, math.radians(-22), 0), mat=mats['graphite'], collection=col, bevel=False)

        # Vines and jungle foliage climbing up the legs
        vine_count = 5
        for v in range(vine_count):
            angle = (v / vine_count) * math.tau + random.uniform(-0.3, 0.3)
            vr = 0.35
            vx = lx + math.cos(angle) * vr
            vy = ly + math.sin(angle) * vr
            # Twisted vine tendril cylinder
            v_height = random.uniform(1.8, 3.2)
            v_obj = create_cylinder(f"Vine_Leg_{idx}_{v}", (vx, vy, v_height * 0.5),
                                    radius=0.06, depth=v_height, vertices=10,
                                    rotation=(random.uniform(-0.1, 0.1), random.uniform(-0.1, 0.1), angle),
                                    mat=mats['foliage'], collection=col, bevel=False)
            
            # Foliage clusters on vines
            for f in range(3):
                fz = random.uniform(0.5, v_height)
                fx = vx + random.uniform(-0.25, 0.25)
                fy = vy + random.uniform(-0.25, 0.25)
                create_sphere(f"Leaf_Cluster_{idx}_{v}_{f}", (fx, fy, fz),
                              radius=random.uniform(0.25, 0.5), mat=mats['foliage'],
                              collection=col, scale=(1.2, 0.8, 0.6))

    # Hanging vine tendrils underneath main platform
    for h in range(12):
        hx = random.uniform(-4.0, 4.0)
        hy = random.uniform(-5.0, 3.5)
        hz = random.uniform(1.2, 2.8)
        hl = random.uniform(1.0, 2.2)
        create_cylinder(f"Hanging_Vine_{h}", (hx, hy, hz), radius=0.04, depth=hl,
                        mat=mats['foliage'], collection=col, bevel=False)


# -------------------------------------------------------------
# 2. MAIN RECTANGULAR MODULE
# -------------------------------------------------------------
def build_main_rectangular_module(mats, col):
    print("Building Main Rectangular Module...")

    # Base chassis platform frame (Z = 3.3 to Z = 3.7)
    base_frame = create_box("Main_Chassis_Platform", (0.0, -1.0, 3.5), (8.6, 11.2, 0.5),
                            mat=mats['graphite'], collection=col)

    # Primary Orange Module Block (Z = 5.5, size 8.0 x 10.4 x 3.6)
    main_block = create_box("Main_Module_Body", (0.0, -1.0, 5.5), (8.0, 10.4, 3.5),
                            mat=mats['orange'], collection=col, bevel_width=0.05)

    # Dark graphite side wall panel recessed stripes
    for side in [-1, 1]:
        px = side * 4.02
        for p in range(4):
            py = -5.0 + (p * 2.5)
            create_box(f"Side_Panel_Recess_{side}_{p}", (px, py, 5.5), (0.12, 1.8, 2.4),
                       mat=mats['graphite'], collection=col)

    # Front Access Ramp with Guardrails & Hazard Stripes
    # Front entrance is on Y = -6.2 side, door frame at Z = 4.8
    entrance_frame = create_box("Entrance_Door_Frame", (0.0, -6.25, 4.8), (2.8, 0.3, 2.4),
                                mat=mats['dark_metal'], collection=col)
    door_panel = create_box("Entrance_Door_Panel", (0.0, -6.22, 4.8), (2.2, 0.1, 2.0),
                            mat=mats['graphite'], collection=col)
    
    # Door status indicator light
    create_box("Door_Status_Light", (0.0, -6.32, 6.0), (0.6, 0.08, 0.12),
               mat=mats['emissive_cyan'], collection=col, bevel=False)
    add_point_light(col, "Light_Door_Status", (0.0, -6.4, 6.0), "#00E5FF", 1200.0, size=0.2)

    # Sloped Ramp leading down from entrance (Y=-6.2, Z=3.5) to ground (Y=-11.0, Z=0.2)
    ramp_length = 5.2
    ramp_angle = math.radians(-32)
    ramp = create_box("Access_Ramp", (0.0, -8.7, 1.85), (2.4, ramp_length, 0.25),
                      rotation=(ramp_angle, 0, 0), mat=mats['graphite'], collection=col)
    
    # Ramp tread center non-slip strip with hazard stripes
    ramp_tread = create_box("Access_Ramp_Hazard_Tread", (0.0, -8.7, 1.99), (1.8, ramp_length - 0.2, 0.02),
                            rotation=(ramp_angle, 0, 0), mat=mats['hazard'], collection=col, bevel=False)

    # Ramp Handrails / Guardrails on left & right sides
    for side in [-1, 1]:
        hx = side * 1.15
        # Top Rail bar
        create_box(f"Ramp_Handrail_{side}", (hx, -8.7, 2.5), (0.08, ramp_length, 0.08),
                   rotation=(ramp_angle, 0, 0), mat=mats['hazard'], collection=col, bevel=False)
        # Vertical Stanchions
        for s in range(5):
            sy = -6.5 - (s * 1.05)
            sz = 3.6 - (s * 0.65)
            create_cylinder(f"Stanchion_{side}_{s}", (hx, sy, sz), radius=0.04, depth=0.9,
                            mat=mats['dark_metal'], collection=col, bevel=False)

    # Roof Ventilation Cage & Vents (Rejillas de ventilación de techo en jaula)
    # Cage structure mounted on main roof (Z = 7.3)
    cage_base = create_box("Roof_Vent_Cage_Frame", (0.0, 1.5, 7.4), (4.2, 4.2, 0.5),
                           mat=mats['graphite'], collection=col)
    
    # Vent Grilles inside cage
    for vx in [-1.1, 1.1]:
        for vy in [0.5, 2.5]:
            vent_housing = create_box(f"Vent_Housing_{vx}_{vy}", (vx, vy, 7.65), (1.6, 1.6, 0.3),
                                      mat=mats['dark_metal'], collection=col)
            # Louvered grilles
            for g in range(6):
                gy = vy - 0.5 + (g * 0.2)
                create_box(f"Vent_Louver_{vx}_{vy}_{g}", (vx, gy, 7.82), (1.4, 0.08, 0.08),
                           rotation=(math.radians(35), 0, 0), mat=mats['graphite'], collection=col, bevel=False)

    # Protective Cage Bars surrounding the roof vents
    cage_corners = [(-2.1, -0.6), (2.1, -0.6), (-2.1, 3.6), (2.1, 3.6)]
    for cx, cy in cage_corners:
        create_cylinder(f"Cage_Post_{cx}_{cy}", (cx, cy, 7.8), radius=0.05, depth=0.8,
                        mat=mats['dark_metal'], collection=col, bevel=False)
    
    # Perimeter top guard bar around cage
    create_box("Cage_Top_Bar_N", (0.0, 3.6, 8.2), (4.3, 0.1, 0.1), mat=mats['graphite'], collection=col, bevel=False)
    create_box("Cage_Top_Bar_S", (0.0, -0.6, 8.2), (4.3, 0.1, 0.1), mat=mats['graphite'], collection=col, bevel=False)
    create_box("Cage_Top_Bar_E", (2.1, 1.5, 8.2), (0.1, 4.3, 0.1), mat=mats['graphite'], collection=col, bevel=False)
    create_box("Cage_Top_Bar_W", (-2.1, 1.5, 8.2), (0.1, 4.3, 0.1), mat=mats['graphite'], collection=col, bevel=False)


# -------------------------------------------------------------
# 3. SECONDARY CYLINDRICAL POD & DUAL STACKED BRIDGES
# -------------------------------------------------------------
def build_secondary_pod_and_bridges(mats, col):
    print("Building Secondary Cylindrical Pod & Stacked Bridges...")

    pod_center = Vector((-7.2, -0.5, 5.2))

    # Support legs for cylindrical pod
    for pa in [math.radians(45), math.radians(135), math.radians(225), math.radians(315)]:
        pr = 1.8
        plx = pod_center.x + math.cos(pa) * pr
        ply = pod_center.y + math.sin(pa) * pr
        create_cylinder(f"Pod_Leg_{pa}", (plx, ply, 1.8), radius=0.25, depth=3.6,
                        mat=mats['graphite'], collection=col)
        # Vines wrapped on pod legs
        create_cylinder(f"Pod_Leg_Vine_{pa}", (plx + 0.1, ply + 0.1, 1.8), radius=0.05, depth=3.5,
                        mat=mats['foliage'], collection=col, bevel=False)

    # Main Cylindrical Pod Body (Radius=2.2m, Depth=4.2m)
    pod_body = create_cylinder("Secondary_Pod_Body", pod_center, radius=2.2, depth=4.2,
                               vertices=32, mat=mats['orange'], collection=col, bevel_width=0.04)

    # Top Dome Cap
    top_cap = create_cone("Secondary_Pod_TopDome", (pod_center.x, pod_center.y, pod_center.z + 2.3),
                          radius1=2.2, radius2=0.8, depth=0.6, vertices=32,
                          mat=mats['graphite'], collection=col)
    
    # Bottom Taper Cone
    bot_cap = create_cone("Secondary_Pod_BotCone", (pod_center.x, pod_center.y, pod_center.z - 2.3),
                          radius1=2.2, radius2=1.0, depth=0.6, vertices=32,
                          mat=mats['graphite'], collection=col)

    # Cyan Observation Window Ring
    win_ring = create_cylinder("Secondary_Pod_WindowRing", (pod_center.x, pod_center.y, pod_center.z + 0.4),
                               radius=2.23, depth=0.45, vertices=32,
                               mat=mats['emissive_cyan'], collection=col, bevel=False)
    add_point_light(col, "Light_Pod_Windows", (pod_center.x, pod_center.y, pod_center.z + 0.4),
                    "#00E5FF", 2500.0, size=0.8)

    # Structural Rib Rings on Pod
    for rz in [pod_center.z - 1.2, pod_center.z + 1.4]:
        create_torus(f"Pod_Rib_Ring_{rz}", (pod_center.x, pod_center.y, rz),
                     major_r=2.24, minor_r=0.08, mat=mats['dark_metal'], collection=col)

    # DUAL STACKED TUBULAR BRIDGES / TUNNELS (2 túneles tubulares apilados)
    # Upper Bridge at Z = 6.0, Lower Bridge at Z = 4.2
    bridge_y = -0.5
    bridge_span = 3.2  # distance from main module wall (X=-4.0) to pod wall (X=-5.0)
    bridge_center_x = -5.6

    for idx, bz in enumerate([6.0, 4.2]):
        # Main tubular corridor pipe
        bridge_tube = create_cylinder(f"Stacked_Bridge_Tube_{idx}", (bridge_center_x, bridge_y, bz),
                                      radius=0.75, depth=bridge_span, vertices=24,
                                      rotation=(0, math.radians(90), 0),
                                      mat=mats['graphite'], collection=col)

        # Flange Collar Rings at ends
        for fx in [-4.05, -7.15]:
            create_torus(f"Bridge_Flange_{idx}_{fx}", (fx, bridge_y, bz),
                         major_r=0.82, minor_r=0.07, rotation=(0, math.radians(90), 0),
                         mat=mats['dark_metal'], collection=col)

        # Strip Light along the tubular bridge
        create_box(f"Bridge_Light_Strip_{idx}", (bridge_center_x, bridge_y - 0.76, bz), (bridge_span - 0.4, 0.05, 0.12),
                   mat=mats['emissive_cyan'], collection=col, bevel=False)
        add_point_light(col, f"Light_Bridge_{idx}", (bridge_center_x, bridge_y - 0.8, bz),
                        "#00E5FF", 1500.0, size=0.3)


# -------------------------------------------------------------
# 4. REAR YELLOW TERMINAL, GAS TANKS & ROOF QUADCOPTER DRONE
# -------------------------------------------------------------
def build_rear_terminal_gas_and_drone(mats, col):
    print("Building Rear Yellow Terminal, Gas Tanks & Roof Drone...")

    # REAR YELLOW TERMINAL SCREEN (Pantalla terminal trasera en amarillo emisivo brillante)
    # Positioned on rear face of main module (Y = 4.2, Z = 5.6)
    terminal_frame = create_box("Rear_Terminal_Housing", (0.0, 4.25, 5.6), (3.2, 0.4, 2.2),
                                mat=mats['dark_metal'], collection=col)
    
    # Glowing Yellow Screen Panel (#F4D03F, Strength 10.0)
    terminal_screen = create_box("Rear_Terminal_Screen", (0.0, 4.41, 5.7), (2.8, 0.08, 1.8),
                                 mat=mats['emissive_yellow'], collection=col, bevel=False)
    
    # High-intensity point light for yellow screen bloom & environmental casting
    add_point_light(col, "Light_Yellow_Terminal", (0.0, 4.6, 5.7), "#F4D03F", 6500.0, size=0.5)

    # Control Console Desk underneath terminal screen
    console_desk = create_box("Rear_Console_Desk", (0.0, 4.5, 4.2), (3.4, 0.8, 0.6),
                              mat=mats['graphite'], collection=col)
    # Keyboard & button panel on desk
    create_box("Rear_Console_Keyboard", (0.0, 4.4, 4.52), (2.4, 0.5, 0.08),
               rotation=(math.radians(-15), 0, 0), mat=mats['dark_metal'], collection=col, bevel=False)

    # 2 VERTICAL GAS TANKS (2 tanques verticales de gas)
    # Positioned near rear-left corner (X = -2.8, Y = 4.3, Z = 5.2)
    tank_coords = [(-2.8, 4.2), (-2.0, 4.4)]
    for idx, (tx, ty) in enumerate(tank_coords):
        # Cylinder body
        create_cylinder(f"Gas_Tank_Body_{idx}", (tx, ty, 5.2), radius=0.45, depth=2.4,
                        vertices=24, mat=mats['graphite'], collection=col)
        # Top Dome Cap
        create_sphere(f"Gas_Tank_Dome_{idx}", (tx, ty, 6.4), radius=0.45,
                      mat=mats['orange'], collection=col)
        # Mounting straps / rings
        for sz in [4.4, 6.0]:
            create_torus(f"Gas_Tank_Strap_{idx}_{sz}", (tx, ty, sz), major_r=0.47, minor_r=0.04,
                         mat=mats['hazard'], collection=col)
        # Valve & Pressure Gauge
        create_cylinder(f"Gas_Tank_Valve_{idx}", (tx, ty, 6.9), radius=0.08, depth=0.3,
                        mat=mats['dark_metal'], collection=col, bevel=False)
        create_sphere(f"Gas_Tank_Gauge_{idx}", (tx, ty + 0.45, 6.2), radius=0.12,
                      mat=mats['emissive_yellow'], collection=col)

    # ROOF RECON QUADCOPTER DRONE (Dron quadcopter posado en cubierta superior)
    # Helipad on rear roof (X = 0.0, Y = -3.5, Z = 7.35)
    helipad = create_box("Roof_Helipad_Base", (0.0, -3.5, 7.3), (3.6, 3.6, 0.1),
                         mat=mats['graphite'], collection=col)
    helipad_marking = create_box("Roof_Helipad_Border", (0.0, -3.5, 7.36), (3.4, 3.4, 0.02),
                                 mat=mats['hazard'], collection=col, bevel=False)

    # Drone Center Position (Z = 7.9, sitting on helipad)
    drone_center = Vector((0.0, -3.5, 7.95))

    # Drone Central Body Chassis
    drone_body = create_box("Drone_Chassis", drone_center, (0.7, 0.7, 0.35),
                            mat=mats['orange'], collection=col, bevel_width=0.02)
    # Sensor dome underneath drone
    create_sphere("Drone_Sensor_Dome", (drone_center.x, drone_center.y, drone_center.z - 0.2), radius=0.22,
                  mat=mats['emissive_cyan'], collection=col)
    add_point_light(col, "Light_Drone_Sensor", (drone_center.x, drone_center.y, drone_center.z - 0.25),
                    "#00E5FF", 800.0, size=0.15)

    # 4 Diagonal Rotor Arms & Propellers
    arm_angles = [math.radians(45), math.radians(135), math.radians(225), math.radians(315)]
    for a_idx, ang in enumerate(arm_angles):
        arm_dist = 0.95
        rx = drone_center.x + math.cos(ang) * arm_dist
        ry = drone_center.y + math.sin(ang) * arm_dist
        rz = drone_center.z
        
        # Diagonal Arm Tube
        create_box(f"Drone_Arm_{a_idx}", ((drone_center.x + rx)*0.5, (drone_center.y + ry)*0.5, rz),
                   (arm_dist, 0.08, 0.08), rotation=(0, 0, ang), mat=mats['graphite'], collection=col, bevel=False)
        
        # Motor Cylinder Housing
        create_cylinder(f"Drone_Motor_{a_idx}", (rx, ry, rz + 0.1), radius=0.18, depth=0.25,
                        mat=mats['dark_metal'], collection=col)

        # Dual Propeller Blades
        create_box(f"Drone_Prop_A_{a_idx}", (rx, ry, rz + 0.25), (0.7, 0.08, 0.02),
                   rotation=(0, 0, ang + math.radians(20)), mat=mats['dark_metal'], collection=col, bevel=False)
        create_box(f"Drone_Prop_B_{a_idx}", (rx, ry, rz + 0.25), (0.08, 0.7, 0.02),
                   rotation=(0, 0, ang + math.radians(20)), mat=mats['dark_metal'], collection=col, bevel=False)

        # Red Beacon Lights on arm tips
        create_sphere(f"Drone_Tip_Light_{a_idx}", (rx, ry, rz + 0.22), radius=0.05,
                      mat=mats['emissive_red'], collection=col)

    # Landing Gear Skids resting on helipad
    for side in [-0.3, 0.3]:
        create_box(f"Drone_Skid_{side}", (drone_center.x + side, drone_center.y, drone_center.z - 0.4),
                   (0.06, 1.0, 0.06), mat=mats['graphite'], collection=col, bevel=False)


# -------------------------------------------------------------
# 5. 3 VERTICAL EXHAUSTS & 3 INCLINED SOLAR PANELS
# -------------------------------------------------------------
def build_exhausts_and_solar_panels(mats, col):
    print("Building 3 Vertical Exhaust Stacks & 3 Inclined Solar Panels...")

    # 3 VERTICAL EXHAUST STACKS (3 toberas de escape cilíndricas en pared lateral derecha +X)
    # Located along right wall face (X = 4.15, Z = 5.8)
    exhaust_y_coords = [-3.2, -1.0, 1.2]
    for idx, ey in enumerate(exhaust_y_coords):
        ex = 4.15
        # Vertical Pipe Cylinder (Depth = 3.6m)
        create_cylinder(f"Exhaust_Pipe_{idx}", (ex, ey, 5.8), radius=0.28, depth=3.6,
                        vertices=24, mat=mats['graphite'], collection=col)

        # Heat Shield Outer Sleeve
        create_cylinder(f"Exhaust_Shield_{idx}", (ex + 0.05, ey, 5.6), radius=0.34, depth=2.2,
                        vertices=24, mat=mats['dark_metal'], collection=col)

        # Top Bevel Nozzle Rim
        create_cone(f"Exhaust_Nozzle_{idx}", (ex, ey, 7.7), radius1=0.28, radius2=0.40, depth=0.4,
                    vertices=24, mat=mats['dark_metal'], collection=col)

        # Interior Heat Glow Core (Orange/Red emission)
        create_cylinder(f"Exhaust_Glow_Core_{idx}", (ex, ey, 7.6), radius=0.22, depth=0.2,
                        mat=mats['emissive_red'], collection=col, bevel=False)
        add_point_light(col, f"Light_Exhaust_{idx}", (ex, ey, 7.8), "#FF3300", 1200.0, size=0.25)

    # 3 INCLINED SOLAR PANELS (3 paneles solares azules inclinados en borde superior)
    # Positioned along right roof overhang (X = 4.3, Z = 7.4) angled ~30 degrees
    solar_y_coords = [-4.0, -1.6, 0.8]
    panel_angle = math.radians(35)

    for idx, sy in enumerate(solar_y_coords):
        sx = 4.4
        sz = 7.5

        # Angle mounting strut frame
        create_box(f"Solar_Strut_{idx}", (sx - 0.3, sy, sz - 0.2), (0.6, 0.12, 0.4),
                   mat=mats['dark_metal'], collection=col)

        # Blue Solar Panel Grid Frame (Size 2.2m x 1.4m x 0.08m)
        create_box(f"Solar_Frame_{idx}", (sx + 0.4, sy, sz + 0.4), (1.6, 2.2, 0.08),
                   rotation=(0, panel_angle, 0), mat=mats['dark_metal'], collection=col)

        # Solar Glass Photovoltaic Array Surface (#4A6984)
        create_box(f"Solar_Surface_{idx}", (sx + 0.4, sy, sz + 0.44), (1.45, 2.05, 0.02),
                   rotation=(0, panel_angle, 0), mat=mats['solar_blue'], collection=col, bevel=False)

        # Grid lines dividing solar cells
        for g in range(3):
            gy = sy - 0.6 + (g * 0.6)
            create_box(f"Solar_Gridline_{idx}_{g}", (sx + 0.4, gy, sz + 0.46), (1.46, 0.03, 0.01),
                       rotation=(0, panel_angle, 0), mat=mats['white_steel'], collection=col, bevel=False)


# -------------------------------------------------------------
# LIGHTING, CAMERA, RENDER SETUP
# -------------------------------------------------------------
def setup_lighting(col):
    print("Setting up Studio & Environment Lighting...")
    
    # Sun Light (Key Warm Sunlight)
    sun_data = bpy.data.lights.new(name="Sun_Jungle_Key", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.94, 0.85)
    sun_obj = bpy.data.objects.new("Sun_Jungle_Key", sun_data)
    sun_obj.rotation_euler = (math.radians(52), math.radians(12), math.radians(-38))
    col.objects.link(sun_obj)

    # Fill Light (Ambient Cyan/Green Jungle Bounce)
    fill_data = bpy.data.lights.new(name="Fill_Jungle_Ambient", type='AREA')
    fill_data.energy = 8500.0
    fill_data.size = 20.0
    fill_data.color = (0.55, 0.82, 0.70)
    fill_obj = bpy.data.objects.new("Fill_Jungle_Ambient", fill_data)
    fill_obj.location = (20.0, -20.0, 12.0)
    fdir = Vector((0.0, 0.0, 4.0)) - fill_obj.location
    fill_obj.rotation_euler = fdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(fill_obj)

    # Rim Light (Warm Rear Backlight for Silhouette pop)
    rim_data = bpy.data.lights.new(name="Rim_Light_Back", type='AREA')
    rim_data.energy = 12000.0
    rim_data.size = 15.0
    rim_data.color = (1.0, 0.88, 0.70)
    rim_obj = bpy.data.objects.new("Rim_Light_Back", rim_data)
    rim_obj.location = (-16.0, 18.0, 16.0)
    rdir = Vector((0.0, 0.0, 4.0)) - rim_obj.location
    rim_obj.rotation_euler = rdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(rim_obj)

    # Ground Bounce Fill Light
    add_point_light(col, "Ground_Jungle_Bounce", (0.0, -2.0, 0.5), "#4D6236", 5000.0, size=5.0)


def setup_camera(col):
    print("Setting up 3/4 Isometric Camera...")
    cam_data = bpy.data.cameras.new(name="Camera_Iso_3_4")
    cam_obj = bpy.data.objects.new("Camera_Iso_3_4", cam_data)
    
    # Required spec: Position (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.0)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    cam_obj.rotation_euler = dir_vec.to_track_quat('-Z', 'Y').to_euler()
    cam_data.lens = 45
    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def add_world_background():
    world = bpy.data.worlds.new("StudioWorld") if not bpy.data.worlds else bpy.data.worlds[0]
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs['Color'].default_value = srgb_to_linear("#121B24")
        bg.inputs['Strength'].default_value = 0.65


def configure_render():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    try:
        scene.cycles.device = 'GPU'
    except Exception:
        pass
    cycles = scene.cycles
    cycles.samples = 128
    cycles.use_denoising = True
    try:
        cycles.max_bounces = 12
        cycles.transparent_max_bounces = 16
    except Exception:
        pass
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.film_transparent = False

    # Blender 5.x check: avoid broken node_tree compositor setup that turns render black
    if getattr(scene, "node_tree", None) is not None:
        try:
            scene.use_nodes = True
            nt = scene.node_tree
            nt.nodes.clear()
            rl = nt.nodes.new('CompositorNodeRLayers')
            glare = nt.nodes.new('CompositorNodeGlare')
            try:
                opts = [i.identifier for i in glare.bl_rna.properties['glare_type'].enum_items]
                glare.glare_type = 'BLOOM' if 'BLOOM' in opts else 'FOG_GLOW'
                glare.quality = 'HIGH'
                glare.threshold = 1.0
            except Exception:
                pass
            comp = nt.nodes.new('CompositorNodeComposite')
            rl.location = (-300, 0); glare.location = (0, 0); comp.location = (300, 0)
            nt.links.new(rl.outputs['Image'], glare.inputs['Image'])
            nt.links.new(glare.outputs['Image'], comp.inputs['Image'])
        except Exception as e:
            print(f"Compositor setup skipped: {e}")
    else:
        print("Blender 5.x detected: Bloom handled via emissive materials + point lights.")


# -------------------------------------------------------------
# MAIN EXECUTION
# -------------------------------------------------------------
def main():
    print("=== Starting Asset 24: Sci-Fi Jungle Base Design #2 ===")
    col = clean_scene()
    mats = create_materials()

    build_ground_and_supports(mats, col)
    build_main_rectangular_module(mats, col)
    build_secondary_pod_and_bridges(mats, col)
    build_rear_terminal_gas_and_drone(mats, col)
    build_exhausts_and_solar_panels(mats, col)

    add_world_background()
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    preview_path = r"E:\naves mmo\blender\scifi_jungle_base_2_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_jungle_base_2.glb"

    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

    # 1. Export GLB
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT'
    )
    print("GLB export complete.")

    # 2. Render PNG Preview
    print(f"Rendering PNG preview to: {preview_path}")
    bpy.context.scene.render.filepath = preview_path
    bpy.ops.render.render(write_still=True)
    print("PNG preview render complete.")

if __name__ == "__main__":
    main()
