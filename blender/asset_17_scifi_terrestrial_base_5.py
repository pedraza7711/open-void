import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

# -------------------------------------------------------------
# COLOR CONVERSION & UTILITIES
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

# -------------------------------------------------------------
# PRIMITIVE HELPER CREATORS
# -------------------------------------------------------------
def create_box(name, location, scale, rotation=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    return obj

def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    return obj

def create_sphere(name, location, radius, rotation=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=location, segments=32, ring_count=16)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    return obj

def create_cone(name, location, radius1, radius2, depth, vertices=32, rotation=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    return obj

# -------------------------------------------------------------
# MATERIAL CREATION
# -------------------------------------------------------------
def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35):
    base_color = srgb_to_linear(base_color_hex)
    bsdf.inputs['Base Color'].default_value = base_color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    tex_noise.inputs['Scale'].default_value = 80.0
    tex_noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.04
    bump.inputs['Distance'].default_value = 0.01
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    output.location = (400, 0)
    bsdf.location = (0, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    mapping.inputs['Scale'].default_value = Vector((6.0, 6.0, 6.0))
    
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 6.0
    
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#E6B800") # Safety Gold / Yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#1A1A1A") # Dark Charcoal
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    
    bsdf.inputs['Metallic'].default_value = 0.2
    bsdf.inputs['Roughness'].default_value = 0.4
    return mat

def create_materials():
    mats = {}
    
    # 1. Industrial Safety Orange (#E65C00)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#E65C00", metallic=0.25, roughness=0.35)
    mats['orange'] = mat_orange

    # 2. Graphite Chassis (#2B303A)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#2B303A", metallic=0.75, roughness=0.25)
    mats['graphite'] = mat_graphite

    # 3. Emissive Cyan/Green Glass (#00FFC8)
    mat_cyan = bpy.data.materials.new(name="Mat_EmissiveCyan")
    mat_cyan.use_nodes = True
    nodes = mat_cyan.node_tree.nodes
    links = mat_cyan.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#00FFC8")
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#00FFC8")
    bsdf.inputs['Emission Strength'].default_value = 8.0
    bsdf.inputs['Roughness'].default_value = 0.1
    mats['cyan_emit'] = mat_cyan

    # 4. Lightning Yellow Power Core (#FFD700)
    mat_yellow = bpy.data.materials.new(name="Mat_YellowPowerCore")
    mat_yellow.use_nodes = True
    nodes = mat_yellow.node_tree.nodes
    links = mat_yellow.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#FFD700")
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#FFD700")
    bsdf.inputs['Emission Strength'].default_value = 10.0
    bsdf.inputs['Roughness'].default_value = 0.15
    mats['yellow_core'] = mat_yellow

    # 5. Hazard Stripes (#E6B800 / #1A1A1A)
    mats['hazard'] = create_hazard_stripe_material()

    # 6. Chrome Pistons (#D0D5DD)
    mat_chrome = bpy.data.materials.new(name="Mat_ChromePiston")
    mat_chrome.use_nodes = True
    nodes = mat_chrome.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#D0D5DD")
    bsdf.inputs['Metallic'].default_value = 0.95
    bsdf.inputs['Roughness'].default_value = 0.1
    mats['chrome'] = mat_chrome

    # 7. Bronze / Gold Turbine Fan Blades (#CD7F32)
    mat_bronze = bpy.data.materials.new(name="Mat_BronzeTurbine")
    mat_bronze.use_nodes = True
    nodes = mat_bronze.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#CD7F32")
    bsdf.inputs['Metallic'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.25
    mats['bronze'] = mat_bronze

    # 8. Dark Alien Soil Terrain (#1A1D24)
    mat_terrain = bpy.data.materials.new(name="Mat_AlienTerrain")
    mat_terrain.use_nodes = True
    nodes = mat_terrain.node_tree.nodes
    links = mat_terrain.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#1A1D24", metallic=0.1, roughness=0.85)
    mats['terrain'] = mat_terrain

    # 9. Alien Coral Magenta (#E03C8A)
    mat_coral_magenta = bpy.data.materials.new(name="Mat_CoralMagenta")
    mat_coral_magenta.use_nodes = True
    nodes = mat_coral_magenta.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#E03C8A")
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#E03C8A")
    bsdf.inputs['Emission Strength'].default_value = 4.0
    bsdf.inputs['Roughness'].default_value = 0.4
    mats['coral_magenta'] = mat_coral_magenta

    # 10. Alien Coral Violet (#6C3CE0)
    mat_coral_purple = bpy.data.materials.new(name="Mat_CoralPurple")
    mat_coral_purple.use_nodes = True
    nodes = mat_coral_purple.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#6C3CE0")
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#6C3CE0")
    bsdf.inputs['Emission Strength'].default_value = 4.0
    bsdf.inputs['Roughness'].default_value = 0.4
    mats['coral_purple'] = mat_coral_purple

    return mats

# -------------------------------------------------------------
# BASE STRUCTURE BUILDING
# -------------------------------------------------------------
def build_base_structure(mats, collection):
    bevel_objs = []

    # ---------------------------------------------------------
    # 0. TERRAIN PLATE & ALIEN CORALS
    # ---------------------------------------------------------
    terrain = create_cylinder("Alien_Terrain_Base", (0.0, 0.0, -0.4), radius=16.0, depth=0.8, vertices=48, mat=mats['terrain'])
    
    # Generate alien coral clusters around legs and terrain edge
    coral_configs = [
        # (x, y, scale, mat_key)
        (-6.0, -4.0, 1.2, 'coral_magenta'),
        (6.5, -3.5, 1.0, 'coral_purple'),
        (-7.5, 3.5, 0.9, 'coral_magenta'),
        (7.0, 4.0, 1.1, 'coral_purple'),
        (0.0, -10.5, 1.4, 'coral_magenta'),
        (-3.5, -9.0, 0.8, 'coral_purple'),
        (4.0, -9.5, 1.0, 'coral_magenta'),
        (8.5, 0.0, 1.3, 'coral_purple'),
        (-8.5, 0.0, 1.1, 'coral_magenta'),
        (0.0, 10.5, 1.2, 'coral_purple'),
        (3.5, 9.0, 0.8, 'coral_magenta'),
        (-4.0, 9.5, 1.0, 'coral_purple'),
    ]

    for c_i, (cx, cy, c_scale, c_mat) in enumerate(coral_configs):
        # Coral stem dome
        stem = create_cone(f"Coral_Stem_{c_i}", (cx, cy, 0.4 * c_scale), radius1=0.4 * c_scale, radius2=0.1 * c_scale, depth=0.8 * c_scale, vertices=16, mat=mats[c_mat])
        # Coral bulb cap
        cap = create_sphere(f"Coral_Bulb_{c_i}", (cx, cy, 0.8 * c_scale), radius=0.5 * c_scale, mat=mats[c_mat])
        cap.scale[2] = 1.3
        # Bioluminescent cyan sprouts surrounding base
        for s_i in range(5):
            sang = s_i * (2.0 * math.pi / 5.0)
            sx = cx + (0.45 * c_scale) * math.cos(sang)
            sy = cy + (0.45 * c_scale) * math.sin(sang)
            sprout = create_sphere(f"Coral_Sprout_{c_i}_{s_i}", (sx, sy, 0.25), radius=0.12 * c_scale, mat=mats['cyan_emit'])
            sprout.scale[2] = 1.6

    # ---------------------------------------------------------
    # 1. 6 HYDRAULIC LANDING LEGS (3-SEGMENT PISTONS & FOOTPADS)
    # ---------------------------------------------------------
    leg_angles = [30, 90, 150, 210, 270, 330] # 6 legs around chassis
    leg_radius = 8.5
    
    for l_i, ang_deg in enumerate(leg_angles):
        ang_rad = math.radians(ang_deg)
        lx = leg_radius * math.cos(ang_rad)
        ly = leg_radius * math.sin(ang_rad)
        
        # Segment 1: Thigh / Hip Bracket on Chassis
        hip_x = (leg_radius - 2.2) * math.cos(ang_rad)
        hip_y = (leg_radius - 2.2) * math.sin(ang_rad)
        hip = create_box(f"Leg_Hip_{l_i}", (hip_x, hip_y, 1.8), scale=Vector((1.2, 0.8, 0.6)), rotation=(0, 0, ang_rad), mat=mats['graphite'])
        bevel_objs.append(hip)

        # Segment 2: Angled Upper Strut
        mid_x = (leg_radius - 1.1) * math.cos(ang_rad)
        mid_y = (leg_radius - 1.1) * math.sin(ang_rad)
        strut = create_cylinder(f"Leg_Strut_{l_i}", (mid_x, mid_y, 1.2), radius=0.25, depth=1.6, vertices=16, rotation=(0, math.radians(25), ang_rad), mat=mats['graphite'])
        bevel_objs.append(strut)

        # Segment 3: Chrome Piston Shaft
        piston = create_cylinder(f"Leg_Piston_{l_i}", (lx, ly, 0.6), radius=0.14, depth=1.2, vertices=16, mat=mats['chrome'])
        
        # Zapata / Footpad at Z=0.1
        footpad = create_cylinder(f"Leg_Footpad_{l_i}", (lx, ly, 0.1), radius=0.9, depth=0.2, vertices=24, mat=mats['graphite'])
        bevel_objs.append(footpad)
        # Footpad detail ring & central spike
        ring = create_cylinder(f"Leg_FootRing_{l_i}", (lx, ly, 0.22), radius=0.7, depth=0.08, vertices=24, mat=mats['orange'])
        bevel_objs.append(ring)
        spike = create_cone(f"Leg_FootSpike_{l_i}", (lx, ly, 0.0), radius1=0.15, radius2=0.01, depth=0.4, vertices=16, mat=mats['chrome'])

    # ---------------------------------------------------------
    # 2. MAIN CHASSIS & CENTRAL SUBSTRUCTURE
    # ---------------------------------------------------------
    # Lower Heavy Hull Frame
    main_chassis = create_box("Main_Chassis_Base", (0.0, 0.0, 1.6), scale=Vector((10.0, 12.0, 1.2)), mat=mats['graphite'])
    bevel_objs.append(main_chassis)
    
    # Octagonal Center Hub Plate
    center_hub = create_cylinder("Center_Hub_Plate", (0.0, 0.0, 2.3), radius=5.5, depth=0.4, vertices=8, mat=mats['orange'])
    bevel_objs.append(center_hub)
    
    # Mechanized Lower Ramp extending forward
    ramp_base = create_box("Entry_Ramp_Base", (0.0, 3.5, 0.8), scale=Vector((2.4, 4.0, 0.3)), rotation=(math.radians(-12), 0, 0), mat=mats['graphite'])
    bevel_objs.append(ramp_base)
    ramp_trim = create_box("Entry_Ramp_HazardTrim", (0.0, 3.5, 0.96), scale=Vector((2.6, 3.8, 0.05)), rotation=(math.radians(-12), 0, 0), mat=mats['hazard'])

    # ---------------------------------------------------------
    # 3. STEPPED SEMI-OCTAGONAL COMMAND DOME (UPPER DECK)
    # ---------------------------------------------------------
    # Tier 1 Command Base (Industrial Orange)
    cmd_tier1 = create_cylinder("Command_Dome_Tier1", (0.0, 0.5, 3.0), radius=3.8, depth=1.0, vertices=8, rotation=(0, 0, math.radians(22.5)), mat=mats['orange'])
    bevel_objs.append(cmd_tier1)
    
    # Tier 2 Slanted Stepped Hull (Graphite)
    cmd_tier2 = create_cylinder("Command_Dome_Tier2", (0.0, 0.5, 3.8), radius=3.2, depth=0.8, vertices=8, rotation=(0, 0, math.radians(22.5)), mat=mats['graphite'])
    bevel_objs.append(cmd_tier2)

    # Tier 3 Roof Shell (Industrial Orange)
    cmd_tier3 = create_cylinder("Command_Dome_Tier3", (0.0, 0.5, 4.4), radius=2.5, depth=0.6, vertices=8, rotation=(0, 0, math.radians(22.5)), mat=mats['orange'])
    bevel_objs.append(cmd_tier3)

    # Panoramic Emissive Visors (Cyan/Green Emissive #00FFC8)
    visor_angles = [0, 45, 90, 135, 180, 225, 270, 315]
    for v_i, v_ang in enumerate(visor_angles):
        vr = math.radians(v_ang)
        vx = 2.9 * math.cos(vr)
        vy = 0.5 + 2.9 * math.sin(vr)
        visor_panel = create_box(f"Command_Visor_Panel_{v_i}", (vx, vy, 3.8), scale=Vector((1.1, 0.15, 0.5)), rotation=(0, 0, vr + math.radians(90)), mat=mats['cyan_emit'])

    # Roof Sensor Mast & Antenna Array
    antenna_base = create_cylinder("Command_Antenna_Base", (0.0, 0.5, 4.8), radius=0.6, depth=0.3, vertices=16, mat=mats['graphite'])
    bevel_objs.append(antenna_base)
    antenna_spike = create_cylinder("Command_Antenna_Spike", (0.0, 0.5, 5.8), radius=0.06, depth=1.8, vertices=12, mat=mats['chrome'])
    dish = create_cone("Command_Radar_Dish", (0.8, 0.5, 5.2), radius1=0.5, radius2=0.05, depth=0.2, vertices=16, rotation=(math.radians(35), math.radians(20), 0), mat=mats['orange'])
    bevel_objs.append(dish)

    # ---------------------------------------------------------
    # 4. 3 U-SHAPED DOCKING BAYS (TRIDENT / CLOVERLEAF FORMATION)
    # ---------------------------------------------------------
    # Bay 1: Central Forward Bay (+Y)
    # Bay 2: Left Side Bay (-X)
    # Bay 3: Right Side Bay (+X)
    bay_configs = [
        ("Bay_Central_Forward", Vector((0.0, 6.8, 2.1)), 0.0),
        ("Bay_Left_Side", Vector((-6.5, 1.8, 2.1)), math.radians(-75)),
        ("Bay_Right_Side", Vector((6.5, 1.8, 2.1)), math.radians(75)),
    ]

    for b_name, b_pos, b_rot in bay_configs:
        # U-shaped Bay Floor Pad
        bay_floor = create_cylinder(f"{b_name}_Pad", b_pos, radius=2.4, depth=0.4, vertices=24, rotation=(0, 0, b_rot), mat=mats['graphite'])
        bevel_objs.append(bay_floor)
        
        # Sunken Inner Floor Light Ring (Emissive Cyan)
        floor_ring = create_cylinder(f"{b_name}_LightRing", b_pos + Vector((0, 0, 0.22)), radius=2.0, depth=0.05, vertices=24, mat=mats['cyan_emit'])

        # U-shaped Enclosure Outer Wall (Industrial Orange)
        wall_outer = create_cylinder(f"{b_name}_WallOuter", b_pos + Vector((0, 0, 0.6)), radius=2.6, depth=1.2, vertices=24, rotation=(0, 0, b_rot), mat=mats['orange'])
        bevel_objs.append(wall_outer)

        # U-shaped Hazard Edge Trim
        hazard_rim = create_cylinder(f"{b_name}_HazardRim", b_pos + Vector((0, 0, 1.25)), radius=2.62, depth=0.1, vertices=24, rotation=(0, 0, b_rot), mat=mats['hazard'])

        # Side Docking Guidance Posts
        post_l = create_box(f"{b_name}_Post_L", b_pos + Vector((-1.6, 1.2, 1.2)), scale=Vector((0.4, 0.4, 1.2)), mat=mats['graphite'])
        post_r = create_box(f"{b_name}_Post_R", b_pos + Vector((1.6, 1.2, 1.2)), scale=Vector((0.4, 0.4, 1.2)), mat=mats['graphite'])
        bevel_objs.extend([post_l, post_r])

    # ---------------------------------------------------------
    # 5. 3 ROBOTIC CRAWLERS / DROIDS (6-LEGGED SPIDER ROVERS)
    # ---------------------------------------------------------
    droid_positions = [
        (0.0, 6.8, 2.4, 0.0),           # Inside Central Bay
        (-6.2, 1.8, 2.4, math.radians(-45)), # Inside Left Bay
        (1.2, 3.2, 0.9, math.radians(30)),   # On Access Ramp
    ]

    for d_i, (dx, dy, dz, d_rot) in enumerate(droid_positions):
        # Crawler Body Chassis
        d_body = create_box(f"Crawler_Body_{d_i}", (dx, dy, dz + 0.25), scale=Vector((0.8, 0.9, 0.35)), rotation=(0, 0, d_rot), mat=mats['orange'])
        bevel_objs.append(d_body)
        
        # Top Sensor Turret / Dome
        d_dome = create_sphere(f"Crawler_Turret_{d_i}", (dx, dy, dz + 0.48), radius=0.25, mat=mats['graphite'])
        d_lens = create_sphere(f"Crawler_Lens_{d_i}", (dx, dy + 0.15, dz + 0.52), radius=0.08, mat=mats['cyan_emit'])

        # 6 Articulated Spider Legs
        for leg_k in range(6):
            side = -1 if leg_k % 2 == 0 else 1
            row = leg_k // 2
            lx_off = side * 0.55
            ly_off = (row - 1) * 0.35
            
            # Leg Hip joint
            leg_hip = create_box(f"Crawler_{d_i}_LegHip_{leg_k}", (dx + lx_off, dy + ly_off, dz + 0.2), scale=Vector((0.25, 0.1, 0.1)), rotation=(0, 0, d_rot), mat=mats['graphite'])
            # Leg Strut touching pad
            leg_foot = create_cylinder(f"Crawler_{d_i}_LegFoot_{leg_k}", (dx + lx_off * 1.3, dy + ly_off, dz + 0.08), radius=0.04, depth=0.25, rotation=(0, math.radians(20 * side), d_rot), mat=mats['chrome'])

    # ---------------------------------------------------------
    # 6. REAR UTILITY HOUSING, 2x2 QUAD-TURBINE ARRAY & YELLOW POWER CORE
    # ---------------------------------------------------------
    # Rear Structural Block (-Y)
    rear_housing = create_box("Rear_Utility_Housing", (0.0, -6.2, 2.8), scale=Vector((7.2, 4.0, 2.6)), mat=mats['graphite'])
    bevel_objs.append(rear_housing)

    # Heat Radiator Cooling Fins on sides of rear block
    for f_i in range(5):
        fin_y = -4.8 - (f_i * 0.6)
        fin_l = create_box(f"Cooling_Fin_L_{f_i}", (-3.7, fin_y, 2.8), scale=Vector((0.2, 0.3, 2.0)), mat=mats['orange'])
        fin_r = create_box(f"Cooling_Fin_R_{f_i}", (3.7, fin_y, 2.8), scale=Vector((0.2, 0.3, 2.0)), mat=mats['orange'])
        bevel_objs.extend([fin_l, fin_r])

    # Rear Grille Frame for 2x2 Turbine Array
    turbine_frame = create_box("Turbine_Array_Frame", (0.0, -8.2, 3.2), scale=Vector((6.4, 0.6, 3.6)), mat=mats['graphite'])
    bevel_objs.append(turbine_frame)
    turbine_hazard = create_box("Turbine_Array_HazardRim", (0.0, -8.2, 5.05), scale=Vector((6.5, 0.62, 0.15)), mat=mats['hazard'])

    # 4 Large Circular Turbines in 2x2 Matrix
    # Matrix Offsets: Top-Left (-1.8, Z=4.1), Top-Right (1.8, Z=4.1), Bottom-Left (-1.8, Z=2.3), Bottom-Right (1.8, Z=2.3)
    t_positions = [
        ("TL", -1.8, 4.1),
        ("TR", 1.8, 4.1),
        ("BL", -1.8, 2.3),
        ("BR", 1.8, 2.3),
    ]

    for t_name, tx, tz in t_positions:
        # Turbine Outer Cowling
        cowling = create_cylinder(f"Turbine_Cowling_{t_name}", (tx, -8.5, tz), radius=1.1, depth=0.8, vertices=32, rotation=(math.radians(90), 0, 0), mat=mats['graphite'])
        bevel_objs.append(cowling)

        # Turbine Inner Duct Wall (Orange)
        duct = create_cylinder(f"Turbine_Duct_{t_name}", (tx, -8.55, tz), radius=0.95, depth=0.82, vertices=32, rotation=(math.radians(90), 0, 0), mat=mats['orange'])
        bevel_objs.append(duct)

        # Bronze/Gold Multi-Blade Fan Rotor (#CD7F32)
        fan_hub = create_cylinder(f"Turbine_Hub_{t_name}", (tx, -8.6, tz), radius=0.35, depth=0.4, vertices=16, rotation=(math.radians(90), 0, 0), mat=mats['bronze'])
        bevel_objs.append(fan_hub)

        for blade_i in range(8):
            blade_ang = blade_i * (math.pi / 4.0)
            bx = tx + 0.55 * math.cos(blade_ang)
            bz = tz + 0.55 * math.sin(blade_ang)
            blade = create_box(f"Turbine_Blade_{t_name}_{blade_i}", (bx, -8.65, bz), scale=Vector((0.45, 0.05, 0.12)), rotation=(math.radians(90), 0, blade_ang + math.radians(25)), mat=mats['bronze'])

    # Central Lightning Power Core (#FFD700 Emissive Strength 10.0)
    # Positioned dead-center between the 4 turbines at (0.0, -8.6, 3.2)
    core_housing = create_cylinder("Central_Energy_Housing", (0.0, -8.45, 3.2), radius=0.85, depth=0.3, vertices=8, rotation=(math.radians(90), 0, math.radians(22.5)), mat=mats['graphite'])
    bevel_objs.append(core_housing)
    
    # Glowing Yellow Lightning Core Element
    core_glow = create_cylinder("Central_Energy_Core_Glow", (0.0, -8.62, 3.2), radius=0.65, depth=0.15, vertices=8, rotation=(math.radians(90), 0, math.radians(22.5)), mat=mats['yellow_core'])

    # Lightning Bolt Hazard Icon Bar Overlay
    bolt_v = create_box("Energy_Bolt_Vertical", (0.0, -8.7, 3.2), scale=Vector((0.15, 0.04, 0.8)), rotation=(0, math.radians(25), 0), mat=mats['hazard'])

    # Heavy Curved High-Pressure Conduits / Cables
    for pipe_i, px in enumerate([-3.2, -2.8, 2.8, 3.2]):
        pipe = create_cylinder(f"Power_Conduit_{pipe_i}", (px, -6.5, 3.2), radius=0.12, depth=3.0, vertices=16, rotation=(math.radians(90), 0, 0), mat=mats['graphite'])
        bevel_objs.append(pipe)

    # ---------------------------------------------------------
    # APPLY BEVEL & WEIGHTED NORMALS TO ALL STRUCTURAL OBJECTS
    # ---------------------------------------------------------
    for obj in bevel_objs:
        apply_bevel_and_weighted_normals(obj, width=0.04, segments=3)

# -------------------------------------------------------------
# LIGHTING & CAMERA SETUP
# -------------------------------------------------------------
def setup_lighting(collection):
    # Key Sun Light (Warm studio key)
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 4.8
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.location = (18.0, -18.0, 22.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    collection.objects.link(key_obj)

    # Cool Fill Light
    fill_data = bpy.data.lights.new(name="Fill_Cool", type='SUN')
    fill_data.energy = 2.2
    fill_data.color = (0.65, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cool", fill_data)
    fill_obj.location = (-16.0, 12.0, 16.0)
    fill_obj.rotation_euler = (math.radians(60), math.radians(-30), math.radians(120))
    collection.objects.link(fill_obj)

    # Back Rim Light
    rim_data = bpy.data.lights.new(name="Rim_Light", type='SUN')
    rim_data.energy = 4.2
    rim_data.color = (1.0, 0.65, 0.25)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (0.0, 20.0, 15.0)
    rim_obj.rotation_euler = (math.radians(120), math.radians(0), math.radians(180))
    collection.objects.link(rim_obj)

    # Underglow Point Fill for Bioluminescence Accent
    bio_data = bpy.data.lights.new(name="Bio_Underglow", type='POINT')
    bio_data.energy = 350.0
    bio_data.color = (0.0, 1.0, 0.78) # Cyan glow
    bio_obj = bpy.data.objects.new("Bio_Underglow", bio_data)
    bio_obj.location = (0.0, 0.0, 1.5)
    collection.objects.link(bio_obj)

def setup_camera(collection):
    # Camera 3/4 isometric en (18.0, -22.0, 14.0) apuntando a (0, 0, 1.0)
    cam_data = bpy.data.cameras.new(name="Camera_Isometric")
    cam_obj = bpy.data.objects.new("Camera_Isometric", cam_data)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    
    # Point camera at target (0.0, 0.0, 1.0)
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    cam_data.lens = 50 # Clean studio 3/4 perspective
    
    collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj

# -------------------------------------------------------------
# RENDER & EXPORT PIPELINE
# -------------------------------------------------------------
def configure_render():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    
    # Cycles background render configuration
    cycles = scene.cycles
    cycles.samples = 128
    cycles.use_denoising = True
    cycles.denoiser = 'OPENIMAGEDENOISE'
    
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

def main():
    print("=== Starting Asset 17: Sci-Fi Terrestrial Base Design #5 Building ===")
    col = clean_scene()
    mats = create_materials()
    build_base_structure(mats, col)
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    # Target output paths
    preview_path = r"E:\naves mmo\blender\scifi_terrestrial_base_5_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_terrestrial_base_5.glb"

    # Ensure parent output directories exist
    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

    # 1. Render Preview PNG
    bpy.context.scene.render.filepath = preview_path
    print(f"Rendering studio preview image to: {preview_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    # 2. Export GLB Model
    print(f"Exporting GLB model to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_apply=True
    )
    print("GLB export complete!")
    print("=== Asset 17 successfully created and exported! ===")

if __name__ == '__main__':
    main()
