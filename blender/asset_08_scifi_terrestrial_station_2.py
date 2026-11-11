import bpy
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    """ Resets the Blender scene, removing all default objects and collections. """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def create_materials():
    """ Creates all AAA PBR and emissive materials for Sci-Fi Terrestrial Station Design #2 """
    materials = {}
    
    # 1. Industrial Orange (#D95D24 -> linear ~ (0.697, 0.109, 0.015, 1.0))
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.697, 0.109, 0.015, 1.0)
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
    mat_graphite.use_nodes = True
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

    # 3. Steel Pipes / Refinery Steel (#5A626A -> linear ~ (0.101, 0.122, 0.145, 1.0))
    mat_steel = bpy.data.materials.new(name="Mat_SteelPipes")
    mat_steel.use_nodes = True
    nodes = mat_steel.node_tree.nodes
    links = mat_steel.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.101, 0.122, 0.145, 1.0)
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.95
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.20
        
    materials['steel'] = mat_steel

    # 4. Panoramic Amber Glass (#FF9900 -> linear ~ (1.0, 0.324, 0.0, 1.0))
    mat_amber = bpy.data.materials.new(name="Mat_AmberGlass")
    mat_amber.use_nodes = True
    nodes = mat_amber.node_tree.nodes
    links = mat_amber.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    amber_color = (1.0, 0.324, 0.0, 1.0)
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = amber_color
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.1
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.08
    if 'Transmission Weight' in node_bsdf.inputs:
        node_bsdf.inputs['Transmission Weight'].default_value = 0.65
    if 'Emission Color' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Color'].default_value = amber_color
    elif 'Emission' in node_bsdf.inputs:
        node_bsdf.inputs['Emission'].default_value = amber_color
    if 'Emission Strength' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Strength'].default_value = 2.5
        
    materials['amber'] = mat_amber

    # 5. Hazard Stripe Material (#F2A900 / #111111)
    mat_hazard = bpy.data.materials.new(name="Mat_HazardStripe")
    mat_hazard.use_nodes = True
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
    ramp.color_ramp.elements[0].color = (0.885, 0.402, 0.0, 1.0) # Hazard Yellow #F2A900
    ramp.color_ramp.elements[1].color = (0.003, 0.003, 0.003, 1.0) # Dark Gray #111111
    links.new(wave.outputs[0], ramp.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        links.new(ramp.outputs[0], node_bsdf.inputs['Base Color'])
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.3
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.4
        
    materials['hazard'] = mat_hazard

    # 6. Emissive Cyan (#00F0FF, Strength 8.0)
    mat_cyan = bpy.data.materials.new(name="Mat_CyanEmissive")
    mat_cyan.use_nodes = True
    nodes = mat_cyan.node_tree.nodes
    links = mat_cyan.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    cyan_color = (0.0, 0.867, 1.0, 1.0)
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = cyan_color
    if 'Emission Color' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Color'].default_value = cyan_color
    elif 'Emission' in node_bsdf.inputs:
        node_bsdf.inputs['Emission'].default_value = cyan_color
    if 'Emission Strength' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Strength'].default_value = 8.0
        
    materials['cyan'] = mat_cyan

    # 7. Dome Translucent Glass (Presurized Domes)
    mat_dome_glass = bpy.data.materials.new(name="Mat_DomeGlass")
    mat_dome_glass.use_nodes = True
    nodes = mat_dome_glass.node_tree.nodes
    links = mat_dome_glass.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    glass_color = (0.05, 0.45, 0.65, 1.0)
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = glass_color
    if 'Metallic' in node_bsdf.inputs:
        node_bsdf.inputs['Metallic'].default_value = 0.1
    if 'Roughness' in node_bsdf.inputs:
        node_bsdf.inputs['Roughness'].default_value = 0.05
    if 'Transmission Weight' in node_bsdf.inputs:
        node_bsdf.inputs['Transmission Weight'].default_value = 0.80
    if 'Emission Color' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Color'].default_value = (0.0, 0.3, 0.5, 1.0)
    elif 'Emission' in node_bsdf.inputs:
        node_bsdf.inputs['Emission'].default_value = (0.0, 0.3, 0.5, 1.0)
    if 'Emission Strength' in node_bsdf.inputs:
        node_bsdf.inputs['Emission Strength'].default_value = 1.0
        
    materials['dome_glass'] = mat_dome_glass

    # 8. Dark Mesh Security Grille
    mat_mesh = bpy.data.materials.new(name="Mat_PerforatedMesh")
    mat_mesh.use_nodes = True
    nodes = mat_mesh.node_tree.nodes
    links = mat_mesh.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    node_out.location = (400, 0)
    node_bsdf.location = (0, 0)
    links.new(node_bsdf.outputs[0], node_out.inputs[0])
    
    if 'Base Color' in node_bsdf.inputs:
        node_bsdf.inputs['Base Color'].default_value = (0.03, 0.04, 0.05, 1.0)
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
    
    return materials

def set_smooth_shading(obj):
    if obj and obj.type == 'MESH' and obj.data:
        for poly in obj.data.polygons:
            poly.use_smooth = True

def add_bevel_and_normals(obj, width=0.04, segments=3):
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

def create_primitive_cylinder(name, location, radius, depth, rotation=(0,0,0), vertices=32, material=None, parent=None):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=vertices, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    set_smooth_shading(obj)
    if material:
        obj.data.materials.append(material)
    if parent:
        obj.parent = parent
    return obj

def create_primitive_sphere(name, location, radius, rotation=(0,0,0), segments=32, rings=16, material=None, parent=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=location, rotation=rotation, segments=segments, ring_count=rings)
    obj = bpy.context.active_object
    obj.name = name
    set_smooth_shading(obj)
    if material:
        obj.data.materials.append(material)
    if parent:
        obj.parent = parent
    return obj

# ----------------------------------------------------
# 1. Base Structural Plinth & Ground Chassis
# ----------------------------------------------------
def build_base_plinth(materials):
    """ Builds the underlying heavy structural frame and plinth foundations """
    # Main platform plinth
    plinth = create_primitive_cube("Main_Plinth_Platform", (0, 0, 0.4), (16.0, 20.0, 0.8), material=materials['graphite'])
    add_bevel_and_normals(plinth, width=0.05, segments=3)

    # Perimeter support beams & footing pads
    for x in [-7.5, 7.5]:
        for y in [-9.0, -4.0, 1.0, 6.0, 9.0]:
            footing = create_primitive_cube(f"Footing_Pad_{x}_{y}", (x, y, 0.1), (1.4, 1.4, 0.2), material=materials['steel'])
            add_bevel_and_normals(footing, width=0.02)
            pillar = create_primitive_cylinder(f"Piling_Shaft_{x}_{y}", (x, y, -0.3), 0.35, 0.8, material=materials['graphite'])

    # Foundation hazard strip edge trims
    trim_left = create_primitive_cube("Plinth_Trim_Left", (-8.05, 0, 0.75), (0.2, 19.8, 0.2), material=materials['hazard'])
    trim_right = create_primitive_cube("Plinth_Trim_Right", (8.05, 0, 0.75), (0.2, 19.8, 0.2), material=materials['hazard'])
    
    return plinth

# ----------------------------------------------------
# 2. Torre de Control Octogonal Central
# ----------------------------------------------------
def build_central_command_tower(materials):
    """ Builds the central two-tiered octagonal command tower with amber panoramic glass and rooftop antennas """
    # Lower octagonal tower housing (Orange #D95D24)
    bpy.ops.mesh.primitive_cylinder_add(radius=3.2, depth=2.8, vertices=8, location=(0, 0, 2.2), rotation=(0, 0, math.radians(22.5)))
    tower_lower = bpy.context.active_object
    tower_lower.name = "Command_Tower_Lower_Octagon"
    tower_lower.data.materials.append(materials['orange'])
    add_bevel_and_normals(tower_lower, width=0.04, segments=3)

    # Graphite collar belt between tiers
    collar = create_primitive_cylinder("Tower_Intertier_Collar", (0, 0, 3.7), 3.4, 0.4, vertices=8, rotation=(0, 0, math.radians(22.5)), material=materials['graphite'])
    add_bevel_and_normals(collar, width=0.03)

    # Upper Panoramic Observation Deck Ring (Amber Glass #FF9900)
    glass_ring = create_primitive_cylinder("Panoramic_Amber_Glass_Ring", (0, 0, 4.4), 3.0, 1.0, vertices=16, material=materials['amber'])
    add_bevel_and_normals(glass_ring, width=0.02)

    # Window structural mullions (Graphite frame pillars around octagonal window ring)
    for i in range(8):
        angle = i * (math.pi / 4) + math.radians(22.5)
        mx = math.cos(angle) * 3.05
        my = math.sin(angle) * 3.05
        mullion = create_primitive_cube(f"Window_Mullion_{i}", (mx, my, 4.4), (0.25, 0.25, 1.02), rotation=(0, 0, angle), material=materials['graphite'])

    # Tower Roof Cap (Industrial Orange)
    roof_cap = create_primitive_cylinder("Tower_Roof_Cap", (0, 0, 5.1), 3.3, 0.4, vertices=8, rotation=(0, 0, math.radians(22.5)), material=materials['orange'])
    add_bevel_and_normals(roof_cap, width=0.03)

    # Cyan LED position strip around roof perimeter
    cyan_ring = create_primitive_cylinder("Tower_Roof_Cyan_LED", (0, 0, 5.32), 3.2, 0.08, vertices=16, material=materials['cyan'])

    # Rooftop Sensors & Antennas Array
    # 1. Main Comms Mast
    mast_base = create_primitive_cylinder("Comms_Mast_Base", (0, 0, 5.6), 0.6, 0.4, vertices=12, material=materials['graphite'])
    mast_pole = create_primitive_cylinder("Comms_Mast_Pole", (0, 0, 7.0), 0.08, 2.4, material=materials['steel'])
    mast_tip = create_primitive_sphere("Comms_Mast_Beacon", (0, 0, 8.25), 0.15, material=materials['cyan'])

    # 2. Rotating Radar Dish
    dish_mount = create_primitive_cube("Radar_Mount", (1.2, 0.8, 5.6), (0.4, 0.4, 0.6), material=materials['graphite'])
    dish = create_primitive_cylinder("Radar_Dish", (1.2, 0.8, 6.2), 0.8, 0.12, rotation=(math.radians(30), 0, math.radians(45)), vertices=16, material=materials['steel'])
    dish_core = create_primitive_sphere("Radar_Center_Node", (1.2, 0.8, 6.2), 0.18, material=materials['amber'])

    # 3. Quad Corner Sensor Pods
    for dx, dy in [(-1.6, -1.6), (1.6, -1.6), (-1.6, 1.6), (1.6, 1.6)]:
        pod = create_primitive_cylinder("Sensor_Pod", (dx, dy, 5.5), 0.25, 0.4, material=materials['graphite'])
        lens = create_primitive_sphere("Sensor_Lens", (dx, dy, 5.7), 0.12, material=materials['cyan'])

    return tower_lower

# ----------------------------------------------------
# 3. Muro Defensivo en U, Portón y 2 Torretas
# ----------------------------------------------------
def build_u_defensive_wall_and_turrets(materials):
    """ Builds the U-shaped perimeter wall around the forward courtyard, sliding blast door, and 2 dual-barrel turrets """
    # Forward courtyard enclosure bounds (Y: -3.0 to -9.5, X: -6.5 to 6.5)
    
    # 1. Front Wall Segments (Left and Right of gate)
    # Front Left Wall
    w_fl = create_primitive_cube("Wall_Front_Left", (-4.2, -9.5, 1.8), (3.6, 0.8, 2.0), material=materials['graphite'])
    add_bevel_and_normals(w_fl, width=0.04, segments=3)
    
    # Front Right Wall
    w_fr = create_primitive_cube("Wall_Front_Right", (4.2, -9.5, 1.8), (3.6, 0.8, 2.0), material=materials['graphite'])
    add_bevel_and_normals(w_fr, width=0.04, segments=3)

    # 2. Side Walls (Left and Right wings of U-shape)
    w_sl = create_primitive_cube("Wall_Side_Left", (-6.2, -5.5, 1.8), (0.8, 7.2, 2.0), material=materials['graphite'])
    add_bevel_and_normals(w_sl, width=0.04, segments=3)

    w_sr = create_primitive_cube("Wall_Side_Right", (6.2, -5.5, 1.8), (0.8, 7.2, 2.0), material=materials['graphite'])
    add_bevel_and_normals(w_sr, width=0.04, segments=3)

    # Orange Top Armor Capping Louvers
    cap_fl = create_primitive_cube("Wall_Cap_Front_Left", (-4.2, -9.5, 2.85), (3.7, 0.9, 0.15), material=materials['orange'])
    cap_fr = create_primitive_cube("Wall_Cap_Front_Right", (4.2, -9.5, 2.85), (3.7, 0.9, 0.15), material=materials['orange'])
    cap_sl = create_primitive_cube("Wall_Cap_Side_Left", (-6.2, -5.5, 2.85), (0.9, 7.3, 0.15), material=materials['orange'])
    cap_sr = create_primitive_cube("Wall_Cap_Side_Right", (6.2, -5.5, 2.85), (0.9, 7.3, 0.15), material=materials['orange'])

    # Cyan LED safety light strips along wall top edges
    led_fl = create_primitive_cube("LED_Front_Left", (-4.2, -9.5, 2.95), (3.5, 0.1, 0.05), material=materials['cyan'])
    led_fr = create_primitive_cube("LED_Front_Right", (4.2, -9.5, 2.95), (3.5, 0.1, 0.05), material=materials['cyan'])

    # 3. Central Sliding Blast Gate Assembly
    gate_frame_l = create_primitive_cube("Gate_Pillar_L", (-2.2, -9.5, 2.0), (0.6, 1.0, 2.4), material=materials['orange'])
    gate_frame_r = create_primitive_cube("Gate_Pillar_R", (2.2, -9.5, 2.0), (0.6, 1.0, 2.4), material=materials['orange'])
    gate_arch = create_primitive_cube("Gate_Arch_Header", (0, -9.5, 3.0), (5.0, 1.0, 0.4), material=materials['graphite'])
    add_bevel_and_normals(gate_frame_l, width=0.03)
    add_bevel_and_normals(gate_frame_r, width=0.03)

    # Double sliding blast doors (Slid partially open for dynamic look)
    door_l = create_primitive_cube("Blast_Door_Left", (-1.1, -9.5, 1.7), (1.9, 0.3, 2.0), material=materials['steel'])
    door_r = create_primitive_cube("Blast_Door_Right", (1.1, -9.5, 1.7), (1.9, 0.3, 2.0), material=materials['steel'])
    
    # Hazard stripes across blast door bottom
    h_door_l = create_primitive_cube("Door_Hazard_L", (-1.1, -9.66, 1.0), (1.92, 0.02, 0.4), material=materials['hazard'])
    h_door_r = create_primitive_cube("Door_Hazard_R", (1.1, -9.66, 1.0), (1.92, 0.02, 0.4), material=materials['hazard'])

    # Electronic Access Keypad Panel
    keypad = create_primitive_cube("Gate_Access_Panel", (-2.52, -9.2, 1.8), (0.05, 0.4, 0.6), material=materials['graphite'])
    keypad_screen = create_primitive_cube("Keypad_Screen", (-2.54, -9.2, 1.85), (0.02, 0.3, 0.3), material=materials['cyan'])

    # 4. Front Corner Bastion Nodes (Turret Platforms)
    for bx, name_side in [(-6.2, "Left"), (6.2, "Right")]:
        bastion = create_primitive_cylinder(f"Bastion_Node_{name_side}", (bx, -9.5, 1.8), 1.4, 2.2, vertices=8, material=materials['orange'])
        add_bevel_and_normals(bastion, width=0.04)
        
        b_ring = create_primitive_cylinder(f"Bastion_Ring_{name_side}", (bx, -9.5, 2.95), 1.5, 0.15, vertices=8, material=materials['graphite'])
        
        # Dual-Barrel Automated Turrets
        turret_base = create_primitive_cylinder(f"Turret_Base_{name_side}", (bx, -9.5, 3.1), 1.1, 0.3, vertices=12, material=materials['graphite'])
        turret_housing = create_primitive_cube(f"Turret_Housing_{name_side}", (bx, -9.5, 3.5), (1.2, 1.4, 0.7), rotation=(0, 0, math.radians(-15 if bx > 0 else 15)), material=materials['orange'])
        add_bevel_and_normals(turret_housing, width=0.03)

        # Target Optic Sensor
        optic = create_primitive_sphere(f"Turret_Optic_{name_side}", (bx + (0.3 if bx < 0 else -0.3), -10.1, 3.6), 0.15, material=materials['cyan'])

        # Dual Heavy Cannon Barrels
        rot_y = math.radians(-15 if bx > 0 else 15)
        for offset_x in [-0.3, 0.3]:
            # Barrels angled forward/downward slightly
            barrel = create_primitive_cylinder(f"Turret_Barrel_{name_side}_{offset_x}", 
                                               (bx + offset_x, -10.4, 3.45), 
                                               0.09, 1.4, 
                                               rotation=(math.radians(80), 0, rot_y), 
                                               material=materials['steel'])
            muzzle = create_primitive_cylinder(f"Turret_Muzzle_{name_side}_{offset_x}", 
                                               (bx + offset_x, -11.05, 3.35), 
                                               0.12, 0.2, 
                                               rotation=(math.radians(80), 0, rot_y), 
                                               material=materials['graphite'])

# ----------------------------------------------------
# 4. Domos de Almacenamiento Presurizados y Passarelas
# ----------------------------------------------------
def build_pressurized_domes_and_wings(materials):
    """ Builds the lateral wing walkways and twin pressurized storage domes on left/right flanks """
    # Left & Right Wing Walkways
    for side_x, side_name in [(-6.0, "Left"), (6.0, "Right")]:
        # Walkway tube
        walkway = create_primitive_cube(f"Walkway_Tube_{side_name}", (side_x / 2.0, 0, 1.8), (math.copysign(3.5, side_x), 1.4, 1.2), material=materials['graphite'])
        add_bevel_and_normals(walkway, width=0.03)
        
        # Hazard stripe border on walkway top
        w_hazard = create_primitive_cube(f"Walkway_Hazard_{side_name}", (side_x / 2.0, 0, 2.42), (math.copysign(3.2, side_x), 1.35, 0.04), material=materials['hazard'])

        # Auxiliary Utility Hub Bunker
        hub = create_primitive_cube(f"Wing_Hub_Bunker_{side_name}", (side_x, 0, 1.6), (2.4, 2.8, 1.8), material=materials['orange'])
        add_bevel_and_normals(hub, width=0.04)

        # Pressurized Hemispherical Storage Dome (#DomeGlass translucent dome + interior cage)
        dome_base = create_primitive_cylinder(f"Dome_Collar_{side_name}", (side_x, 2.5, 1.5), 1.8, 0.4, vertices=16, material=materials['graphite'])
        add_bevel_and_normals(dome_base, width=0.03)

        # Glass Hemisphere Dome
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.75, location=(side_x, 2.5, 1.6), ring_count=16, segments=32)
        dome = bpy.context.active_object
        dome.name = f"Pressurized_Dome_{side_name}"
        # Cut lower half in scale or position
        dome.scale = (1.0, 1.0, 0.75)
        dome.data.materials.append(materials['dome_glass'])
        set_smooth_shading(dome)

        # Internal glowing storage core inside dome
        core = create_primitive_cylinder(f"Dome_Internal_Core_{side_name}", (side_x, 2.5, 2.0), 0.5, 1.2, material=materials['cyan'])

        # External Structural Cage Ribs around Dome
        for angle_deg in [0, 45, 90, 135]:
            rad = math.radians(angle_deg)
            rib = create_primitive_cylinder(f"Dome_Rib_{side_name}_{angle_deg}", (side_x, 2.5, 2.15), 1.78, 0.08, rotation=(math.radians(90), 0, rad), vertices=16, material=materials['steel'])

# ----------------------------------------------------
# 5. Refinería Trasera, Radiador Lateral y 3 Escapes
# ----------------------------------------------------
def build_rear_refinery_and_exhausts(materials):
    """ Builds the rear refinery module, right flank heat radiator, and 3 massive circular reactor exhaust nozzles """
    # Main posterior refinery block (Y: 2.0 to 8.0)
    refinery_block = create_primitive_cube("Rear_Refinery_Block", (0, 4.8, 2.2), (7.0, 6.0, 2.6), material=materials['graphite'])
    add_bevel_and_normals(refinery_block, width=0.05, segments=3)

    # Top Orange Armor Deck Plates
    top_deck = create_primitive_cube("Refinery_Top_Armor", (0, 4.8, 3.55), (6.8, 5.8, 0.2), material=materials['orange'])
    add_bevel_and_normals(top_deck, width=0.03)

    # --- Right Flank Louvered Heat Radiator Panel ---
    rad_frame = create_primitive_cube("Right_Radiator_Frame", (3.55, 4.8, 2.2), (0.2, 4.8, 2.2), material=materials['graphite'])
    add_bevel_and_normals(rad_frame, width=0.02)
    # Radiator vertical fins/louvers
    for i in range(12):
        y_pos = 2.6 + (i * 0.4)
        fin = create_primitive_cube(f"Radiator_Fin_{i}", (3.62, y_pos, 2.2), (0.12, 0.08, 1.9), material=materials['steel'])

    # --- Left Flank Maintenance Access & Fluid Valve Bay ---
    bay_frame = create_primitive_cube("Left_Valve_Bay_Frame", (-3.55, 4.8, 2.2), (0.2, 4.8, 2.2), material=materials['orange'])
    add_bevel_and_normals(bay_frame, width=0.02)
    for i in range(3):
        v_tank = create_primitive_cylinder(f"Fluid_Pressure_Tank_{i}", (-3.7, 3.2 + (i * 1.5), 2.2), 0.35, 1.6, rotation=(math.radians(90), 0, 0), material=materials['steel'])

    # --- 3 Massive Circular Reactor Exhaust Nozzles ---
    # Positioned at rear of refinery block (Y: 7.8, Z: 2.2)
    exhaust_positions = [(-2.2, 7.8, 2.2), (0.0, 8.1, 2.4), (2.2, 7.8, 2.2)]
    
    for idx, pos in enumerate(exhaust_positions):
        # Outer Nozzle Shroud (Graphite)
        shroud = create_primitive_cylinder(f"Reactor_Exhaust_Shroud_{idx+1}", pos, 1.1, 1.8, rotation=(math.radians(90), 0, 0), vertices=24, material=materials['graphite'])
        add_bevel_and_normals(shroud, width=0.03)

        # Orange Accent Ring Collar
        collar = create_primitive_cylinder(f"Reactor_Exhaust_Collar_{idx+1}", (pos[0], pos[1] + 0.4, pos[2]), 1.15, 0.3, rotation=(math.radians(90), 0, 0), vertices=24, material=materials['orange'])

        # Chrome Heat Shield Ring Rim
        rim = create_primitive_cylinder(f"Reactor_Exhaust_Rim_{idx+1}", (pos[0], pos[1] + 0.9, pos[2]), 1.05, 0.15, rotation=(math.radians(90), 0, 0), vertices=24, material=materials['steel'])

        # Inner Glowing Thermal Core (Amber/Cyan heat radiation emission)
        core_mat = materials['amber'] if idx == 1 else materials['cyan']
        core = create_primitive_cylinder(f"Reactor_Thermal_Core_{idx+1}", (pos[0], pos[1] - 0.2, pos[2]), 0.7, 0.4, rotation=(math.radians(90), 0, 0), vertices=16, material=core_mat)

# ----------------------------------------------------
# 6. Plataforma 3-Fan de Enfriamiento y Mallas
# ----------------------------------------------------
def build_tri_fan_cooling_platform(materials):
    """ Builds the tri-lobed top cooling platform with 3 large mesh fans and hazard border trims """
    # Tri-fan deck housing on upper rear deck (Z: 3.7)
    fan_deck = create_primitive_cube("TriFan_Deck_Plattform", (0, 4.8, 3.8), (6.4, 5.2, 0.3), material=materials['graphite'])
    add_bevel_and_normals(fan_deck, width=0.03)

    # 3 Fan Openings (1 Center Rear, 2 Side Flanks)
    fan_coords = [(0.0, 5.6, 4.0), (-2.0, 4.0, 4.0), (2.0, 4.0, 4.0)]

    for idx, (fx, fy, fz) in enumerate(fan_coords):
        # Fan Housing Outer Octagonal Rim (Hazard Yellow/Black #F2A900 / #111111)
        rim = create_primitive_cylinder(f"Fan_Housing_Rim_{idx+1}", (fx, fy, fz), 1.05, 0.2, vertices=16, material=materials['hazard'])
        add_bevel_and_normals(rim, width=0.02)

        # Fan Inner Recessed Well
        well = create_primitive_cylinder(f"Fan_Recessed_Well_{idx+1}", (fx, fy, fz - 0.1), 0.95, 0.2, vertices=16, material=materials['graphite'])

        # Rotating Fan Blade Assembly (6 Blades)
        hub = create_primitive_cylinder(f"Fan_Hub_{idx+1}", (fx, fy, fz - 0.05), 0.25, 0.15, material=materials['steel'])
        for b in range(6):
            b_angle = b * (math.pi / 3)
            blade = create_primitive_cube(f"Fan_Blade_{idx+1}_{b}", 
                                         (fx + math.cos(b_angle)*0.55, fy + math.sin(b_angle)*0.55, fz - 0.05), 
                                         (0.65, 0.18, 0.03), 
                                         rotation=(0, math.radians(15), b_angle), 
                                         material=materials['steel'])

        # Dark Mesh Security Grille Top Cover (#PerforatedMesh)
        grille = create_primitive_cylinder(f"Fan_Mesh_Grille_{idx+1}", (fx, fy, fz + 0.11), 0.96, 0.02, vertices=16, material=materials['mesh'])

    # Hazard stripe borders on deck sides
    deck_h_l = create_primitive_cube("TriFan_Hazard_Left", (-3.22, 4.8, 3.96), (0.04, 5.1, 0.05), material=materials['hazard'])
    deck_h_r = create_primitive_cube("TriFan_Hazard_Right", (3.22, 4.8, 3.96), (0.04, 5.1, 0.05), material=materials['hazard'])

# ----------------------------------------------------
# 7. Red de Tuberías Cromaticas de Acero (#5A626A)
# ----------------------------------------------------
def build_chromatic_pipe_network(materials):
    """ Builds the detailed network of chromatic steel refinery pipes connecting modules, domes, and exhaust systems """
    # Main longitudinal supply header pipes (Left & Right top of refinery block)
    for px in [-2.8, 2.8]:
        # Long header pipe
        header = create_primitive_cylinder(f"Pipe_Header_{px}", (px, 3.8, 3.75), 0.12, 6.2, rotation=(math.radians(90), 0, 0), material=materials['steel'])
        # Pipe mounting brackets
        for py in [1.5, 3.5, 5.5]:
            bracket = create_primitive_cube(f"Pipe_Bracket_{px}_{py}", (px, py, 3.65), (0.35, 0.15, 0.25), material=materials['graphite'])

    # Lateral cross pipes connecting Central Tower to Domes
    for side_x in [-1, 1]:
        pipe_lat = create_primitive_cylinder(f"Pipe_Dome_Feed_{side_x}", (side_x * 3.8, 2.5, 2.4), 0.1, 2.4, rotation=(0, math.radians(90), 0), material=materials['steel'])
        joint = create_primitive_sphere(f"Pipe_Elbow_Joint_{side_x}", (side_x * 4.9, 2.5, 2.4), 0.16, material=materials['graphite'])

    # Vertical feeder pipes rising to Tri-Fan deck
    for py in [3.0, 6.0]:
        v_pipe = create_primitive_cylinder(f"Vertical_Feed_Pipe_{py}", (0, py, 3.0), 0.14, 1.6, material=materials['steel'])
        v_valve = create_primitive_cylinder(f"Pipe_Valve_Wheel_{py}", (0, py, 3.4), 0.28, 0.05, rotation=(math.radians(90), 0, 0), material=materials['orange'])

# ----------------------------------------------------
# Studio Environment & Lighting Setup
# ----------------------------------------------------
def build_studio_environment():
    """ Configures the dark studio ground floor, 3-point lighting setup, and camera """
    # Studio Ground Floor Shadow Catcher Pedestal
    ground = create_primitive_cube("Studio_Ground", (0, 0, -0.05), (50.0, 50.0, 0.1), material=None)
    g_mat = bpy.data.materials.new(name="Mat_StudioGround")
    g_mat.use_nodes = True
    g_nodes = g_mat.node_tree.nodes
    g_bsdf = g_nodes.get("Principled BSDF")
    if g_bsdf:
        if 'Base Color' in g_bsdf.inputs:
            g_bsdf.inputs['Base Color'].default_value = (0.02, 0.025, 0.03, 1.0)
        if 'Roughness' in g_bsdf.inputs:
            g_bsdf.inputs['Roughness'].default_value = 0.5
    ground.data.materials.append(g_mat)

    # World Background Lighting
    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("StudioWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    w_bg = world.node_tree.nodes.get("Background")
    if w_bg:
        w_bg.inputs['Color'].default_value = (0.03, 0.04, 0.06, 1.0)
        w_bg.inputs['Strength'].default_value = 0.6

    # 1. Key Light (Warm Key Sun Light)
    key_data = bpy.data.lights.new(name="KeyLight", type='SUN')
    key_data.energy = 4.5
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new(name="KeyLight", object_data=key_data)
    bpy.context.scene.collection.objects.link(key_obj)
    key_obj.location = (18.0, -22.0, 20.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))

    # 2. Fill Light (Soft Cool Cyan Area Light)
    fill_data = bpy.data.lights.new(name="FillLight", type='AREA')
    fill_data.energy = 3800.0
    fill_data.color = (0.6, 0.85, 1.0)
    fill_data.size = 14.0
    fill_obj = bpy.data.objects.new(name="FillLight", object_data=fill_data)
    bpy.context.scene.collection.objects.link(fill_obj)
    fill_obj.location = (-18.0, -15.0, 14.0)
    fill_obj.rotation_euler = (math.radians(50), math.radians(-20), math.radians(125))

    # 3. Rim Light (High Contrast Crisp Backlight)
    rim_data = bpy.data.lights.new(name="RimLight", type='AREA')
    rim_data.energy = 3600.0
    rim_data.color = (0.85, 0.95, 1.0)
    rim_data.size = 12.0
    rim_obj = bpy.data.objects.new(name="RimLight", object_data=rim_data)
    bpy.context.scene.collection.objects.link(rim_obj)
    rim_obj.location = (-12.0, 20.0, 16.0)
    rim_obj.rotation_euler = (math.radians(-45), math.radians(30), math.radians(-45))

    # 4. Camera (3/4 Isometric Camera at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0))
    cam_data = bpy.data.cameras.new(name="StudioCamera")
    cam_data.lens = 55.0
    cam_obj = bpy.data.objects.new(name="StudioCamera", object_data=cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    
    cam_pos = Vector((18.0, -22.0, 14.0))
    target_pos = Vector((0.0, 0.0, 1.0))
    cam_obj.location = cam_pos
    
    # Calculate orientation tracking to target
    direction = target_pos - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    bpy.context.scene.camera = cam_obj

def setup_render_settings(output_png_path):
    """ Configures render engine settings for Cycles high-quality preview render """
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
    """ Exports all station 3D mesh objects to a clean GLB asset """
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
    print("--- Starting Sci-Fi Terrestrial Station Design #2 3D Generation ---")
    reset_scene()
    
    materials = create_materials()
    print("Materials created successfully.")
    
    # Build complete station assembly
    build_base_plinth(materials)
    build_central_command_tower(materials)
    build_u_defensive_wall_and_turrets(materials)
    build_pressurized_domes_and_wings(materials)
    build_rear_refinery_and_exhausts(materials)
    build_tri_fan_cooling_platform(materials)
    build_chromatic_pipe_network(materials)
    print("Station 3D geometry fully constructed.")

    build_studio_environment()
    print("Studio environment, lights and 3/4 isometric camera configured.")

    preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_station_2_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_terrestrial_station_2.glb"

    setup_render_settings(preview_png_path)
    print("Rendering preview PNG in background mode...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)

    print("--- Process Completed Successfully! ---")

if __name__ == "__main__":
    main()
