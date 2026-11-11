import bpy
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def create_materials():
    materials = {}
    
    # 1. Industrial Orange (#D95D24 -> linear ~ (0.697, 0.109, 0.013, 1.0))
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.697, 0.109, 0.013, 1.0)
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.25
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.38
        
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 150.0
    if 'Detail' in tex_noise.inputs:
        tex_noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new(type='ShaderNodeBump')
    bump.location = (-200, -100)
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.05
    if 'Distance' in bump.inputs:
        bump.inputs['Distance'].default_value = 0.01
    links.new(tex_noise.outputs[0], bump.inputs['Height'])
    if 'Normal' in node_bsdf.inputs:
        links.new(bump.outputs['Normal'], node_bsdf.inputs['Normal'])
    
    materials['orange'] = mat_orange

    # 2. Graphite Chassis (#2B2E34 -> linear ~ (0.024, 0.028, 0.036, 1.0))
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.024, 0.028, 0.036, 1.0)
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.85
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.32
        
    tex_noise_g = nodes.new(type='ShaderNodeTexNoise')
    tex_noise_g.location = (-400, -100)
    if 'Scale' in tex_noise_g.inputs:
        tex_noise_g.inputs['Scale'].default_value = 120.0
    
    bump_g = nodes.new(type='ShaderNodeBump')
    bump_g.location = (-200, -100)
    if 'Strength' in bump_g.inputs:
        bump_g.inputs['Strength'].default_value = 0.04
    links.new(tex_noise_g.outputs[0], bump_g.inputs['Height'])
    if 'Normal' in node_bsdf.inputs:
        links.new(bump_g.outputs['Normal'], node_bsdf.inputs['Normal'])
        
    materials['graphite'] = mat_graphite

    # 3. Steel Pipes (#8A9099 -> linear ~ (0.25, 0.28, 0.32, 1.0))
    mat_steel = bpy.data.materials.new(name="Mat_SteelPipes")
    nodes = mat_steel.node_tree.nodes
    links = mat_steel.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.25, 0.28, 0.32, 1.0)
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.95
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.20
        
    materials['steel'] = mat_steel

    # 4. Hazard Stripe Material (Yellow #D4A017 / Black #1A1A1A)
    mat_hazard = bpy.data.materials.new(name="Mat_HazardStripe")
    nodes = mat_hazard.node_tree.nodes
    links = mat_hazard.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (500, 0)
    node_bsdf.location = (200, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-600, 0)
    
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.location = (-400, 0)
    mapping.inputs['Rotation'].default_value = (0, 0, math.radians(45.0))
    mapping.inputs['Scale'].default_value = (8.0, 8.0, 8.0)
    links.new(tex_coord.outputs[0], mapping.inputs[0])
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.location = (-200, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if 'Scale' in wave.inputs:
        wave.inputs['Scale'].default_value = 5.0
    if 'Distortion' in wave.inputs:
        wave.inputs['Distortion'].default_value = 0.0
    links.new(mapping.outputs[0], wave.inputs[0])
    
    ramp = nodes.new(type='ShaderNodeValToRGB')
    ramp.location = (0, 0)
    ramp.color_ramp.interpolation = 'CONSTANT'
    ramp.color_ramp.elements[0].position = 0.5
    ramp.color_ramp.elements[0].color = (0.655, 0.345, 0.007, 1.0) # Yellow
    ramp.color_ramp.elements[1].color = (0.008, 0.008, 0.008, 1.0) # Black
    links.new(wave.outputs[0], ramp.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        links.new(ramp.outputs[0], node_bsdf.inputs['Base Color'])
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.3
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.4
        
    materials['hazard'] = mat_hazard

    # 5. Emissive Cyan (#00F0FF, Strength 10.0)
    mat_cyan = bpy.data.materials.new(name="Mat_CyanEmissive")
    nodes = mat_cyan.node_tree.nodes
    links = mat_cyan.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    cyan_color = (0.0, 0.866, 1.0, 1.0)
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = cyan_color
    if 'Emission Color' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Color'].default_value = cyan_color
    elif 'Emission' in node_bsdf.inputs:
        node_bsdf.inputs['Emission'].default_value = cyan_color
    if 'Emission Strength' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Strength'].default_value = 10.0
        
    materials['cyan'] = mat_cyan

    # 6. Perforated Mesh Cage Material
    mat_mesh = bpy.data.materials.new(name="Mat_PerforatedMesh")
    nodes = mat_mesh.node_tree.nodes
    links = mat_mesh.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.05, 0.06, 0.07, 1.0)
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.90
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.25
        
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-600, 0)
    voro = nodes.new(type='ShaderNodeTexVoronoi')
    voro.location = (-400, 0)
    if 'Scale' in voro.inputs:
        voro.inputs['Scale'].default_value = 40.0
    links.new(tex_coord.outputs[0], voro.inputs[0])
    
    bump_m = nodes.new(type='ShaderNodeBump')
    bump_m.location = (-200, 0)
    if 'Strength' in bump_m.inputs:
        bump_m.inputs['Strength'].default_value = 0.4
    links.new(voro.outputs[0], bump_m.inputs['Height'])
    if 'Normal' in node_bsdf.inputs:
        links.new(bump_m.outputs['Normal'], node_bsdf.inputs['Normal'])
        
    materials['mesh'] = mat_mesh

    # 7. Dark Glass Screen
    mat_screen = bpy.data.materials.new(name="Mat_GlassScreen")
    nodes = mat_screen.node_tree.nodes
    links = mat_screen.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.01, 0.03, 0.05, 1.0)
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.1
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.05
        
    materials['screen'] = mat_screen
    
    return materials

def set_smooth_shading(obj):
    if obj and obj.type == 'MESH' and obj.data:
        for poly in obj.data.polygons:
            poly.use_smooth = True

def add_bevel_and_normals(obj, width=0.04, segments=4):
    if not obj or obj.type != 'MESH':
        return
    set_smooth_shading(obj)
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30.0)
    bev.miter_outer = 'MITER_ARC'
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_primitive_cube(name, location, scale, rotation=(0,0,0), material=None, parent=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    set_smooth_shading(obj)
    if material:
        obj.data.materials.append(material)
    if parent:
        obj.parent = parent
    return obj

def create_primitive_cylinder(name, location, radius, depth, rotation=(0,0,0), vertices=48, material=None, parent=None):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=vertices, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    set_smooth_shading(obj)
    if material:
        obj.data.materials.append(material)
    if parent:
        obj.parent = parent
    return obj

def build_octagonal_fuselage(materials):
    """ Builds the main oblong octagonal central module """
    bpy.ops.mesh.primitive_cylinder_add(radius=1.0, depth=1.0, vertices=8, location=(0, 0, 2.2), rotation=(0, 0, math.radians(22.5)))
    fuselage = bpy.context.active_object
    fuselage.name = "Central_Octagonal_Fuselage"
    fuselage.scale = (4.2, 3.2, 2.0)
    fuselage.data.materials.append(materials['orange'])
    add_bevel_and_normals(fuselage, width=0.05, segments=4)
    
    belt = create_primitive_cube("Fuselage_Graphite_Belt", (0, 0, 1.2), (8.6, 6.6, 0.4), material=materials['graphite'], parent=fuselage)
    belt.scale = (1.02, 1.02, 0.2)
    add_bevel_and_normals(belt, width=0.03)

    upper_belt = create_primitive_cube("Fuselage_Upper_Belt", (0, 0, 3.1), (8.6, 6.6, 0.3), material=materials['graphite'])
    upper_belt.scale = (4.3, 3.3, 0.3)
    add_bevel_and_normals(upper_belt, width=0.03)

    # Modular Recessed Armor Panels
    f_panel = create_primitive_cube("Panel_Front_Armor", (0, -3.22, 2.2), (3.2, 0.1, 1.4), material=materials['orange'])
    add_bevel_and_normals(f_panel, width=0.02)
    
    f_screen = create_primitive_cube("Front_Status_Screen", (0, -3.28, 2.6), (1.4, 0.05, 0.4), material=materials['screen'])
    f_screen_border = create_primitive_cube("Front_Screen_LightBar", (0, -3.29, 2.83), (1.5, 0.04, 0.05), material=materials['cyan'])

    # Roof Spine & Observation Hub
    roof_spine = create_primitive_cube("Roof_Spine_Block", (0, 0, 3.4), (2.8, 2.0, 0.4), material=materials['orange'])
    add_bevel_and_normals(roof_spine, width=0.03)
    
    roof_hatch = create_primitive_cube("Roof_Access_Hatch", (0, 0.4, 3.65), (1.2, 1.0, 0.15), material=materials['graphite'])
    add_bevel_and_normals(roof_hatch, width=0.02)

    handle1 = create_primitive_cylinder("Hatch_Handle_1", (-0.4, 0.4, 3.75), 0.03, 0.4, rotation=(0, math.radians(90), 0), material=materials['steel'])
    handle2 = create_primitive_cylinder("Hatch_Handle_2", (0.4, 0.4, 3.75), 0.03, 0.4, rotation=(0, math.radians(90), 0), material=materials['steel'])

    antenna_base = create_primitive_cylinder("Antenna_Base", (-1.1, -0.6, 3.65), 0.25, 0.1, material=materials['graphite'])
    antenna_rod = create_primitive_cylinder("Antenna_Rod", (-1.1, -0.6, 4.3), 0.03, 1.2, material=materials['steel'])
    antenna_tip = create_primitive_cylinder("Antenna_Tip_Light", (-1.1, -0.6, 4.95), 0.05, 0.1, material=materials['cyan'])

    for sx in [-1, 1]:
        for sy in [-1, 1]:
            strip = create_primitive_cube(f"LED_Strip_{sx}_{sy}", (sx * 3.8, sy * 2.8, 2.2), (0.1, 0.1, 1.8), material=materials['cyan'])

    return fuselage

def build_hvac_cooling_block(materials):
    """ Builds HVAC Cooling Block with 2x2 top fans, 3 rear fans & louvers """
    hvac_main = create_primitive_cube("HVAC_Main_Body", (3.8, 1.2, 2.1), (2.8, 3.4, 2.4), material=materials['graphite'])
    add_bevel_and_normals(hvac_main, width=0.04)

    trim_top = create_primitive_cube("HVAC_Orange_Trim_Top", (3.8, 1.2, 3.32), (2.85, 3.45, 0.08), material=materials['orange'])
    add_bevel_and_normals(trim_top, width=0.02)
    
    trim_bottom = create_primitive_cube("HVAC_Orange_Trim_Bottom", (3.8, 1.2, 0.95), (2.9, 3.5, 0.15), material=materials['orange'])
    add_bevel_and_normals(trim_bottom, width=0.02)

    # 1. Top Surface: 4 Exhaust Fans (2x2 Grid)
    fan_positions_top = [
        (3.0, 0.4), (4.6, 0.4),
        (3.0, 2.0), (4.6, 2.0)
    ]
    for i, (fx, fy) in enumerate(fan_positions_top):
        cowl = create_primitive_cylinder(f"HVAC_Top_FanCowl_{i+1}", (fx, fy, 3.38), 0.6, 0.14, material=materials['graphite'])
        well = create_primitive_cylinder(f"HVAC_Top_FanWell_{i+1}", (fx, fy, 3.35), 0.52, 0.12, material=materials['graphite'])
        hub = create_primitive_cylinder(f"HVAC_Top_FanHub_{i+1}", (fx, fy, 3.36), 0.15, 0.15, material=materials['steel'])
        
        for b in range(8):
            angle = math.radians(b * 45)
            bx = fx + 0.3 * math.cos(angle)
            by = fy + 0.3 * math.sin(angle)
            blade = create_primitive_cube(f"HVAC_Top_Blade_{i+1}_{b}", (bx, by, 3.35), (0.35, 0.08, 0.02), rotation=(math.radians(15), 0, angle), material=materials['graphite'])
            
        ring = create_primitive_cylinder(f"HVAC_Top_FanRing_{i+1}", (fx, fy, 3.46), 0.56, 0.04, material=materials['steel'])
        cross1 = create_primitive_cube(f"HVAC_Top_Cross1_{i+1}", (fx, fy, 3.47), (1.1, 0.04, 0.02), material=materials['steel'])
        cross2 = create_primitive_cube(f"HVAC_Top_Cross2_{i+1}", (fx, fy, 3.47), (0.04, 1.1, 0.02), material=materials['steel'])

    # 2. Rear Wall: 3 Vertically Aligned Exhaust Fans
    for j in range(3):
        fz = 1.3 + j * 0.75
        cowl_r = create_primitive_cylinder(f"HVAC_Rear_FanCowl_{j+1}", (3.8, 2.92, fz), 0.32, 0.1, rotation=(math.radians(90), 0, 0), material=materials['graphite'])
        well_r = create_primitive_cylinder(f"HVAC_Rear_FanWell_{j+1}", (3.8, 2.90, fz), 0.28, 0.1, rotation=(math.radians(90), 0, 0), material=materials['steel'])
        for b in range(6):
            angle = math.radians(b * 60)
            blade_r = create_primitive_cube(f"HVAC_Rear_Blade_{j+1}_{b}", (3.8 + 0.15*math.cos(angle), 2.9, fz + 0.15*math.sin(angle)), (0.2, 0.02, 0.06), rotation=(0, angle, 0), material=materials['graphite'])

    # 3. Side Wall: Recessed Louver Slats
    louver_frame = create_primitive_cube("HVAC_Louver_Frame", (5.22, 1.2, 2.1), (0.1, 2.2, 1.6), material=materials['graphite'])
    add_bevel_and_normals(louver_frame, width=0.02)
    
    for s in range(9):
        sz = 1.4 + s * 0.16
        slat = create_primitive_cube(f"HVAC_Louver_Slat_{s+1}", (5.24, 1.2, sz), (0.06, 2.0, 0.04), rotation=(math.radians(35), 0, 0), material=materials['orange'])

    # 4. Coolant Conduits
    pipe1 = create_primitive_cylinder("HVAC_Pipe_Upper", (2.4, 0.2, 2.6), 0.12, 1.8, rotation=(0, math.radians(90), 0), material=materials['steel'])
    pipe2 = create_primitive_cylinder("HVAC_Pipe_Lower", (2.4, 0.2, 1.6), 0.12, 1.8, rotation=(0, math.radians(90), 0), material=materials['steel'])
    
    for px in [1.6, 3.1]:
        flange1 = create_primitive_cylinder(f"HVAC_Pipe1_Flange_{px}", (px, 0.2, 2.6), 0.16, 0.06, rotation=(0, math.radians(90), 0), material=materials['graphite'])
        flange2 = create_primitive_cylinder(f"HVAC_Pipe2_Flange_{px}", (px, 0.2, 1.6), 0.16, 0.06, rotation=(0, math.radians(90), 0), material=materials['graphite'])

    return hvac_main

def build_pressure_silos(materials):
    """ Builds 2 vertical cylindrical pressure silos on the left side """
    silo_positions = [(-3.8, -0.9), (-3.8, 1.1)]
    
    for idx, (sx, sy) in enumerate(silo_positions):
        tank = create_primitive_cylinder(f"Silo_Tank_{idx+1}", (sx, sy, 2.3), 0.72, 3.2, vertices=48, material=materials['steel'])
        
        top_cap = create_primitive_cylinder(f"Silo_TopCap_{idx+1}", (sx, sy, 3.9), 0.74, 0.3, vertices=48, material=materials['orange'])
        add_bevel_and_normals(top_cap, width=0.04)
        
        bot_cap = create_primitive_cylinder(f"Silo_BotCap_{idx+1}", (sx, sy, 0.7), 0.74, 0.3, vertices=48, material=materials['orange'])
        add_bevel_and_normals(bot_cap, width=0.04)

        mesh_cage = create_primitive_cylinder(f"Silo_MeshCage_{idx+1}", (sx, sy, 2.3), 0.78, 2.4, vertices=48, material=materials['mesh'])
        
        ring_top = create_primitive_cylinder(f"Silo_RingTop_{idx+1}", (sx, sy, 3.5), 0.81, 0.08, vertices=48, material=materials['graphite'])
        ring_mid = create_primitive_cylinder(f"Silo_RingMid_{idx+1}", (sx, sy, 2.3), 0.81, 0.08, vertices=48, material=materials['graphite'])
        ring_bot = create_primitive_cylinder(f"Silo_RingBot_{idx+1}", (sx, sy, 1.1), 0.81, 0.08, vertices=48, material=materials['graphite'])
        
        for a in range(4):
            ang = math.radians(a * 90)
            strut_x = sx + 0.80 * math.cos(ang)
            strut_y = sy + 0.80 * math.sin(ang)
            strut = create_primitive_cylinder(f"Silo_Strut_{idx+1}_{a+1}", (strut_x, strut_y, 2.3), 0.03, 2.4, material=materials['graphite'])

        light = create_primitive_cube(f"Silo_Light_{idx+1}", (sx - 0.81, sy, 3.5), (0.05, 0.2, 0.06), material=materials['cyan'])

    connect_pipe = create_primitive_cylinder("Silos_Bridge_Pipe", (-3.8, 0.1, 3.0), 0.08, 2.0, rotation=(math.radians(90), 0, 0), material=materials['steel'])
    elbow_pipe = create_primitive_cylinder("Silos_To_Main_Pipe", (-2.7, 0.1, 3.0), 0.1, 2.2, rotation=(0, math.radians(90), 0), material=materials['steel'])
    valve_body = create_primitive_cylinder("Silo_Valve_Body", (-3.2, 0.1, 3.0), 0.14, 0.15, rotation=(0, math.radians(90), 0), material=materials['graphite'])
    valve_wheel = create_primitive_cylinder("Silo_Valve_Wheel", (-3.2, 0.1, 3.15), 0.25, 0.04, rotation=(math.radians(90), 0, 0), material=materials['orange'])

def build_airlock_and_stairs(materials):
    """ Builds frontal airlock door with hazard stripes, access ramp & stairs """
    frame = create_primitive_cube("Airlock_Frame_Housing", (0, -3.3, 1.6), (2.2, 0.6, 2.2), material=materials['graphite'])
    add_bevel_and_normals(frame, width=0.04)

    header_hazard = create_primitive_cube("Airlock_Header_HazardStripe", (0, -3.61, 2.5), (2.1, 0.04, 0.35), material=materials['hazard'])
    
    apron_hazard_L = create_primitive_cube("Airlock_Apron_Hazard_L", (-0.95, -3.61, 0.7), (0.3, 0.04, 0.6), material=materials['hazard'])
    apron_hazard_R = create_primitive_cube("Airlock_Apron_Hazard_R", (0.95, -3.61, 0.7), (0.3, 0.04, 0.6), material=materials['hazard'])

    door_L = create_primitive_cube("Airlock_Door_Left", (-0.45, -3.55, 1.6), (0.85, 0.08, 1.4), material=materials['orange'])
    door_R = create_primitive_cube("Airlock_Door_Right", (0.45, -3.55, 1.6), (0.85, 0.08, 1.4), material=materials['orange'])
    add_bevel_and_normals(door_L, width=0.02)
    add_bevel_and_normals(door_R, width=0.02)

    gasket = create_primitive_cube("Airlock_Door_Gasket", (0, -3.59, 1.6), (0.04, 0.02, 1.4), material=materials['graphite'])
    status_bar = create_primitive_cube("Airlock_Status_LightBar", (0, -3.61, 2.28), (1.2, 0.04, 0.06), material=materials['cyan'])

    keypad_box = create_primitive_cube("Airlock_Keypad_Box", (-1.12, -3.4, 1.6), (0.05, 0.25, 0.35), material=materials['graphite'])
    keypad_screen = create_primitive_cube("Airlock_Keypad_Screen", (-1.15, -3.4, 1.65), (0.02, 0.18, 0.18), material=materials['cyan'])

    stair_base = create_primitive_cube("Stairs_Platform_Top", (0, -3.9, 0.7), (1.8, 0.8, 0.2), material=materials['graphite'])
    add_bevel_and_normals(stair_base, width=0.02)

    for step in range(5):
        sy = -4.3 - step * 0.25
        sz = 0.5 - step * 0.1
        tread = create_primitive_cube(f"Stair_Tread_{step+1}", (0, sy, sz), (1.6, 0.22, 0.08), material=materials['graphite'])
        add_bevel_and_normals(tread, width=0.01)

    for side in [-0.85, 0.85]:
        post1 = create_primitive_cylinder(f"Handrail_Post1_{side}", (side, -3.8, 1.1), 0.025, 0.6, material=materials['steel'])
        post2 = create_primitive_cylinder(f"Handrail_Post2_{side}", (side, -5.2, 0.5), 0.025, 0.6, material=materials['steel'])
        rail = create_primitive_cylinder(f"Handrail_Slope_{side}", (side, -4.5, 0.8), 0.025, 1.6, rotation=(math.radians(22), 0, 0), material=materials['steel'])

def build_twin_turrets(materials):
    """ Builds 2 automated dual-barrel defense turrets on spherical ball mounts """
    turret_configs = [
        ("Turret_FrontRoof", (0.0, -1.2, 3.85)),
        ("Turret_SidePlatform", (2.2, -2.4, 2.45))
    ]
    
    for name, (tx, ty, tz) in turret_configs:
        base_plinth = create_primitive_cylinder(f"{name}_Plinth", (tx, ty, tz), 0.5, 0.1, vertices=32, material=materials['graphite'])
        ball = create_primitive_cylinder(f"{name}_BallMount", (tx, ty, tz + 0.15), 0.35, 0.3, vertices=32, material=materials['graphite'])
        add_bevel_and_normals(ball, width=0.02)
        
        housing = create_primitive_cube(f"{name}_Housing", (tx, ty - 0.1, tz + 0.35), (0.55, 0.65, 0.35), rotation=(math.radians(-10), 0, 0), material=materials['graphite'])
        add_bevel_and_normals(housing, width=0.02)
        
        armor_top = create_primitive_cube(f"{name}_TopArmor", (tx, ty - 0.1, tz + 0.53), (0.58, 0.68, 0.06), rotation=(math.radians(-10), 0, 0), material=materials['orange'])
        add_bevel_and_normals(armor_top, width=0.01)

        lens = create_primitive_cylinder(f"{name}_OpticLens", (tx, ty - 0.43, tz + 0.38), 0.08, 0.05, rotation=(math.radians(80), 0, 0), material=materials['cyan'])

        for side in [-0.18, 0.18]:
            barrel_x = tx + side
            barrel_y = ty - 0.8
            barrel_z = tz + 0.32
            
            sleeve = create_primitive_cylinder(f"{name}_Sleeve_{side}", (barrel_x, ty - 0.45, barrel_z), 0.06, 0.3, rotation=(math.radians(80), 0, 0), material=materials['steel'])
            barrel = create_primitive_cylinder(f"{name}_Barrel_{side}", (barrel_x, barrel_y, barrel_z), 0.035, 0.7, rotation=(math.radians(80), 0, 0), material=materials['steel'])
            muzzle = create_primitive_cylinder(f"{name}_Muzzle_{side}", (barrel_x, ty - 1.15, barrel_z), 0.045, 0.12, rotation=(math.radians(80), 0, 0), material=materials['graphite'])

def build_graphite_chassis_plinth(materials):
    """ Builds elevated industrial graphite chassis foundation """
    chassis = create_primitive_cube("Chassis_Plinth_Base", (0, 0, 0.2), (9.4, 7.2, 0.4), material=materials['graphite'])
    add_bevel_and_normals(chassis, width=0.04)

    skid_L = create_primitive_cube("Chassis_Skid_Left", (-4.6, 0, 0.0), (0.4, 7.4, 0.2), material=materials['graphite'])
    skid_R = create_primitive_cube("Chassis_Skid_Right", (4.6, 0, 0.0), (0.4, 7.4, 0.2), material=materials['graphite'])
    add_bevel_and_normals(skid_L, width=0.02)
    add_bevel_and_normals(skid_R, width=0.02)

    for sx in [-4.4, 4.4]:
        for sy in [-3.2, 3.2]:
            foot = create_primitive_cube(f"Chassis_Foot_{sx}_{sy}", (sx, sy, -0.05), (0.7, 0.7, 0.15), material=materials['graphite'])
            add_bevel_and_normals(foot, width=0.02)

    panel1 = create_primitive_cube("Chassis_JunctionBox_1", (-2.0, -3.61, 0.25), (0.6, 0.05, 0.25), material=materials['orange'])
    panel2 = create_primitive_cube("Chassis_JunctionBox_2", (2.0, -3.61, 0.25), (0.6, 0.05, 0.25), material=materials['orange'])
    
    cable1 = create_primitive_cylinder("Chassis_Cable_1", (-2.2, -3.65, 0.1), 0.02, 0.4, rotation=(math.radians(90), 0, 0), material=materials['steel'])
    cable2 = create_primitive_cylinder("Chassis_Cable_2", (2.2, -3.65, 0.1), 0.02, 0.4, rotation=(math.radians(90), 0, 0), material=materials['steel'])

def build_studio_environment():
    """ Sets up studio backdrop, camera and balanced studio lighting """
    bpy.ops.mesh.primitive_plane_add(size=60.0, location=(0, 0, -0.12))
    ground = bpy.context.active_object
    ground.name = "Studio_Ground"
    
    mat_ground = bpy.data.materials.new(name="Mat_StudioGround")
    nodes = mat_ground.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf and 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.02, 0.03, 0.05, 1.0)
    if bsdf and 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.6
    ground.data.materials.append(mat_ground)

    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 85
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    
    cam_obj.location = (18.0, -22.0, 14.0)
    
    target = Vector((0.0, 0.0, 1.0))
    direction = target - cam_obj.location
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    # World Environment Soft Ambient Light
    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("StudioWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    w_bg = world.node_tree.nodes.get("Background")
    if w_bg:
        w_bg.inputs['Color'].default_value = (0.04, 0.05, 0.07, 1.0)
        w_bg.inputs['Strength'].default_value = 0.8

    # Key Light (Sun)
    key_data = bpy.data.lights.new(name="KeyLight", type='SUN')
    key_data.energy = 4.0
    key_data.color = (1.0, 0.96, 0.90)
    key_obj = bpy.data.objects.new(name="KeyLight", object_data=key_data)
    bpy.context.scene.collection.objects.link(key_obj)
    key_obj.location = (12.0, -16.0, 18.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))

    # Fill Light (Area Light - Soft Blue)
    fill_data = bpy.data.lights.new(name="FillLight", type='AREA')
    fill_data.energy = 3500.0
    fill_data.color = (0.65, 0.82, 1.0)
    fill_data.size = 12.0
    fill_obj = bpy.data.objects.new(name="FillLight", object_data=fill_data)
    bpy.context.scene.collection.objects.link(fill_obj)
    fill_obj.location = (-15.0, -10.0, 12.0)
    fill_obj.rotation_euler = (math.radians(50), math.radians(-20), math.radians(120))

    # Rim Light (Area Light - Crisp Backlight)
    rim_data = bpy.data.lights.new(name="RimLight", type='AREA')
    rim_data.energy = 3200.0
    rim_data.color = (0.85, 0.95, 1.0)
    rim_data.size = 10.0
    rim_obj = bpy.data.objects.new(name="RimLight", object_data=rim_data)
    bpy.context.scene.collection.objects.link(rim_obj)
    rim_obj.location = (-10.0, 18.0, 15.0)
    rim_obj.rotation_euler = (math.radians(-45), math.radians(30), math.radians(-45))

def setup_render_settings(output_png_path):
    scene = bpy.context.scene
    
    scene.render.engine = 'CYCLES'
    if hasattr(scene, 'cycles'):
        scene.cycles.samples = 64
        scene.cycles.use_denoising = True
        scene.cycles.device = 'CPU'
        
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.filepath = output_png_path
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

def export_glb_file(glb_path):
    bpy.ops.object.select_all(action='DESELECT')
    for obj in bpy.context.scene.objects:
        if obj.name not in ["Studio_Ground", "StudioCamera", "KeyLight", "FillLight", "RimLight"]:
            obj.select_set(True)
            
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True
    )
    print(f"GLB asset exported successfully to: {glb_path}")

def main():
    print("--- Starting Sci-Fi Terrestrial Outpost #2 3D Generation ---")
    reset_scene()
    
    materials = create_materials()
    print("Materials created.")
    
    build_graphite_chassis_plinth(materials)
    build_octagonal_fuselage(materials)
    build_hvac_cooling_block(materials)
    build_pressure_silos(materials)
    build_airlock_and_stairs(materials)
    build_twin_turrets(materials)
    print("Outpost 3D geometry built.")

    build_studio_environment()
    print("Studio environment, camera and lighting configured.")

    preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_outpost_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_terrestrial_outpost.glb"

    setup_render_settings(preview_png_path)
    print("Rendering preview PNG...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)

    print("--- Process Completed Successfully! ---")

if __name__ == "__main__":
    main()
