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

# Helper to safely set BSDF properties in Blender 4.x / 5.x
def set_bsdf_input(bsdf, name_primary, name_fallback, value):
    if name_primary in bsdf.inputs:
        bsdf.inputs[name_primary].default_value = value
    elif name_fallback in bsdf.inputs:
        bsdf.inputs[name_fallback].default_value = value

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

def create_icosphere(name, location, radius, subdivisions=3, rotation=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_ico_sphere_add(radius=radius, subdivisions=subdivisions, location=location)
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
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', base_color)
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', metallic)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', roughness)
    
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    tex_noise.inputs['Scale'].default_value = 75.0
    tex_noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.06
    bump.inputs['Distance'].default_value = 0.015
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
    
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.2)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.4)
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

    # 2. Graphite Chassis (#2C3036)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#2C3036", metallic=0.75, roughness=0.25)
    mats['graphite'] = mat_graphite

    # 3. Translucent Bio-Marine Cyan Glass (#00E5FF)
    mat_glass_cyan = bpy.data.materials.new(name="Mat_BioMarineCyanGlass")
    mat_glass_cyan.use_nodes = True
    nodes = mat_glass_cyan.node_tree.nodes
    links = mat_glass_cyan.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#00E5FF", 0.95))
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.05)
    set_bsdf_input(bsdf, 'IOR', 'IOR', 1.45)
    set_bsdf_input(bsdf, 'Transmission Weight', 'Transmission', 0.95)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#00E5FF"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 2.0)
    mats['glass_cyan'] = mat_glass_cyan

    # 4. Bioluminescent Cyan Emissive Flora (#00FFC8)
    mat_cyan_emit = bpy.data.materials.new(name="Mat_FloraCyanEmit")
    mat_cyan_emit.use_nodes = True
    nodes = mat_cyan_emit.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#00FFC8"))
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#00FFC8"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 10.0)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.15)
    mats['cyan_emit'] = mat_cyan_emit

    # 5. Bioluminescent Violet/Purple Emissive Flora (#9D4EDD)
    mat_purple_emit = bpy.data.materials.new(name="Mat_FloraPurpleEmit")
    mat_purple_emit.use_nodes = True
    nodes = mat_purple_emit.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#9D4EDD"))
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#9D4EDD"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 10.0)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.15)
    mats['purple_emit'] = mat_purple_emit

    # 6. Incandescent Amber Thrusters (#FFB300, Strength 12.0)
    mat_amber_engine = bpy.data.materials.new(name="Mat_AmberThruster")
    mat_amber_engine.use_nodes = True
    nodes = mat_amber_engine.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#FFB300"))
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#FFB300"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 12.0)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.1)
    mats['amber_engine'] = mat_amber_engine

    # 7. Hazard Stripes (#E6B800 / #1A1A1A)
    mats['hazard'] = create_hazard_stripe_material()

    # 8. Chrome Steel Anchor Cables & Clamps (#D0D5DD)
    mat_chrome = bpy.data.materials.new(name="Mat_ChromeSteel")
    mat_chrome.use_nodes = True
    nodes = mat_chrome.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#D0D5DD"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.95)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.1)
    mats['chrome'] = mat_chrome

    # 9. Rocky Alien Terrain (#1E222A)
    mat_terrain = bpy.data.materials.new(name="Mat_RockyTerrain")
    mat_terrain.use_nodes = True
    nodes = mat_terrain.node_tree.nodes
    links = mat_terrain.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#1E222A", metallic=0.1, roughness=0.85)
    mats['terrain'] = mat_terrain

    # 10. Hydroponic Trays (#3A404A)
    mat_hydroponic = bpy.data.materials.new(name="Mat_HydroponicBed")
    mat_hydroponic.use_nodes = True
    nodes = mat_hydroponic.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#3A404A"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.5)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.4)
    mats['hydroponic'] = mat_hydroponic

    # 11. Pressure Tanks Metallic Blue-Grey (#2A3545)
    mat_pressure = bpy.data.materials.new(name="Mat_PressureTank")
    mat_pressure.use_nodes = True
    nodes = mat_pressure.node_tree.nodes
    links = mat_pressure.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#2A3545", metallic=0.8, roughness=0.3)
    mats['pressure_tank'] = mat_pressure

    return mats

# -------------------------------------------------------------
# BASE STRUCTURE BUILDING
# -------------------------------------------------------------
def build_base_structure(mats, collection):
    bevel_objs = []

    # ---------------------------------------------------------
    # 0. TERRAIN PLATE & ROCKY BOULDERS + 4 ANCHOR BLOCKS
    # ---------------------------------------------------------
    # Rocky terrain island plate with faceted edges
    terrain = create_cylinder("Rocky_Terrain_Base", (0.0, 0.0, -0.6), radius=16.5, depth=1.2, vertices=36, mat=mats['terrain'])
    
    # Scatter rocky boulders around ground terrain for natural rocky landscape look
    boulder_configs = [
        (-12.0, -8.0, 0.2, 1.4, 0.9),
        (11.0, -11.0, 0.15, 1.2, 0.8),
        (-9.0, 11.0, 0.25, 1.5, 1.1),
        (12.0, 8.0, 0.2, 1.3, 0.85),
        (0.0, -13.0, 0.1, 1.8, 0.9),
        (-13.0, 0.0, 0.1, 1.6, 1.0),
        (13.0, 0.0, 0.1, 1.5, 0.8),
        (0.0, 13.0, 0.1, 1.7, 0.95),
    ]
    for b_i, (bx, by, bz, bs, bh) in enumerate(boulder_configs):
        boulder = create_icosphere(f"Terrain_Boulder_{b_i}", (bx, by, bz), radius=bs, subdivisions=2, mat=mats['terrain'])
        boulder.scale[2] = bh

    # 4 Steel Ground Anchor Blocks placed on terrain
    anchor_coords = [
        (10.0, -10.0, 0.2),
        (-10.0, -10.0, 0.2),
        (10.0, 10.0, 0.2),
        (-10.0, 10.0, 0.2)
    ]
    anchor_objs = []
    for idx, (ax, ay, az) in enumerate(anchor_coords):
        block = create_box(f"Anchor_Block_{idx}", (ax, ay, az), scale=(1.6, 1.6, 0.8), mat=mats['graphite'])
        bevel_objs.append(block)
        
        # Heavy pin / clamp on block
        pin = create_cylinder(f"Anchor_Pin_{idx}", (ax, ay, az + 0.5), radius=0.4, depth=0.6, vertices=16, mat=mats['chrome'])
        anchor_objs.append((ax, ay, az + 0.5))

    # ---------------------------------------------------------
    # 1. CENTRAL NUCLEUS & OCTAGONAL BUNKER
    # ---------------------------------------------------------
    # Octagonal main bunker body
    bunker_base = create_cylinder("Octagonal_Bunker_Base", (0.0, 0.0, 1.5), radius=4.5, depth=2.2, vertices=8, mat=mats['orange'])
    bevel_objs.append(bunker_base)
    
    # Upper rim plate of bunker
    bunker_rim = create_cylinder("Bunker_Upper_Rim", (0.0, 0.0, 2.65), radius=4.7, depth=0.3, vertices=8, mat=mats['graphite'])
    bevel_objs.append(bunker_rim)
    
    # Lower skirt / foundation ring
    bunker_skirt = create_cylinder("Bunker_Skirt", (0.0, 0.0, 0.3), radius=4.9, depth=0.4, vertices=8, mat=mats['graphite'])
    bevel_objs.append(bunker_skirt)

    # Octagonal side reinforcement pillars/ribs (8 vertical struts)
    for i in range(8):
        ang = i * (2.0 * math.pi / 8.0)
        rx = 4.5 * math.cos(ang)
        ry = 4.5 * math.sin(ang)
        strut = create_box(f"Bunker_Strut_{i}", (rx, ry, 1.5), scale=(0.3, 0.3, 2.2), rotation=(0, 0, ang), mat=mats['graphite'])
        bevel_objs.append(strut)
        
        # Hazard stripe plates on 4 main faces
        if i % 2 == 0:
            px = 4.45 * math.cos(ang)
            py = 4.45 * math.sin(ang)
            hplate = create_box(f"Hazard_Plate_{i}", (px, py, 1.5), scale=(0.08, 1.2, 0.5), rotation=(0, 0, ang), mat=mats['hazard'])

    # ---------------------------------------------------------
    # 2. INTERNAL HYDROPONIC BEDS & BIOLUMINESCENT FLORA
    # ---------------------------------------------------------
    # Circular hydroponic ring beds inside the core
    hydro_ring = create_cylinder("Hydroponic_Ring_Bed", (0.0, 0.0, 2.9), radius=3.2, depth=0.3, vertices=24, mat=mats['hydroponic'])
    hydro_inner = create_cylinder("Hydroponic_Inner_Core", (0.0, 0.0, 3.1), radius=1.2, depth=0.4, vertices=16, mat=mats['graphite'])
    bevel_objs.append(hydro_inner)
    
    # Bioluminescent Flora inside the bio-marine dome
    flora_locations = [
        # (x, y, z, scale, mat_key)
        (1.8, 0.8, 3.2, 0.8, 'cyan_emit'),
        (-1.5, 1.2, 3.2, 0.9, 'purple_emit'),
        (1.2, -1.8, 3.2, 0.7, 'purple_emit'),
        (-1.8, -1.0, 3.2, 0.85, 'cyan_emit'),
        (0.0, 2.2, 3.2, 0.75, 'cyan_emit'),
        (0.0, -2.2, 3.2, 0.9, 'purple_emit'),
        (2.2, 0.0, 3.2, 0.8, 'cyan_emit'),
        (-2.2, 0.0, 3.2, 0.7, 'purple_emit'),
        (0.8, 0.8, 3.3, 0.6, 'cyan_emit'),
        (-0.8, -0.8, 3.3, 0.6, 'purple_emit'),
    ]
    
    for f_idx, (fx, fy, fz, fscale, fmat) in enumerate(flora_locations):
        # Organic alien stalk / coral shape
        stalk = create_cone(f"Flora_Stalk_{f_idx}", (fx, fy, fz + 0.4 * fscale), radius1=0.25 * fscale, radius2=0.08 * fscale, depth=0.8 * fscale, mat=mats[fmat])
        # Glowing bulb cap
        cap = create_icosphere(f"Flora_Cap_{f_idx}", (fx, fy, fz + 0.8 * fscale), radius=0.35 * fscale, subdivisions=2, mat=mats[fmat])
        cap.scale[2] = 1.4
        
        # Tiny surrounding bioluminescent spores
        for s_i in range(3):
            sang = s_i * (2.0 * math.pi / 3.0)
            sx = fx + (0.3 * fscale) * math.cos(sang)
            sy = fy + (0.3 * fscale) * math.sin(sang)
            spore = create_sphere(f"Spore_{f_idx}_{s_i}", (sx, sy, fz + 0.3 * fscale), radius=0.08 * fscale, mat=mats['cyan_emit' if fmat == 'purple_emit' else 'purple_emit'])

    # ---------------------------------------------------------
    # 3. GEODESIC BIO-MARINE DOME
    # ---------------------------------------------------------
    # Main Translucent Cyan Glass Dome (upper hemisphere topping the bunker)
    dome_glass = create_icosphere("BioMarine_Geodesic_Dome", (0.0, 0.0, 2.7), radius=3.8, subdivisions=3, mat=mats['glass_cyan'])
    
    # Structural Geodesic Frame Ribs (Octagonal & Ring Overlays)
    dome_ring_low = create_cylinder("Dome_Frame_Ring_Low", (0.0, 0.0, 2.85), radius=3.82, depth=0.15, vertices=16, mat=mats['graphite'])
    dome_ring_mid = create_cylinder("Dome_Frame_Ring_Mid", (0.0, 0.0, 4.4), radius=3.0, depth=0.12, vertices=12, mat=mats['graphite'])
    dome_ring_top = create_cylinder("Dome_Frame_Ring_Top", (0.0, 0.0, 5.8), radius=1.6, depth=0.1, vertices=8, mat=mats['graphite'])
    
    # Vertical Arching Struts framing the dome
    for i in range(8):
        ang = i * (2.0 * math.pi / 8.0)
        arch = create_box(f"Dome_Arch_{i}", (0.0, 0.0, 4.5), scale=(0.12, 3.85, 0.12), rotation=(math.radians(35), 0, ang), mat=mats['graphite'])

    # Roof Sensor / Comms Spire atop the dome
    spire_base = create_cylinder("Roof_Spire_Base", (0.0, 0.0, 6.4), radius=0.6, depth=0.3, vertices=12, mat=mats['graphite'])
    spire_mast = create_cylinder("Roof_Spire_Mast", (0.0, 0.0, 7.3), radius=0.1, depth=1.5, vertices=8, mat=mats['chrome'])
    spire_beacon = create_sphere("Roof_Spire_Beacon", (0.0, 0.0, 8.1), radius=0.22, mat=mats['cyan_emit'])
    bevel_objs.extend([spire_base])

    # ---------------------------------------------------------
    # 4. 4 RADIAL WALKWAYS & CURVED CYAN WINDOWS (CRUCIFORM LAYOUT)
    # ---------------------------------------------------------
    # Directions: 0=East (+X), 1=North (+Y), 2=West (-X), 3=South (-Y)
    walkway_configs = [
        ("East_Engineering_Wing", 0.0, (6.5, 0.0, 1.2), (5.5, 2.2, 1.6)),
        ("North_BioHab_Wing", math.pi / 2.0, (0.0, 6.5, 1.2), (2.2, 5.5, 1.6)),
        ("West_CargoRamp_Wing", math.pi, (-6.5, 0.0, 1.2), (5.5, 2.2, 1.6)),
        ("South_HydroControl_Wing", -math.pi / 2.0, (0.0, -6.5, 1.2), (2.2, 5.5, 1.6)),
    ]

    for w_name, w_rot, w_pos, w_size in walkway_configs:
        # Main walkway body structure
        walkway_body = create_box(w_name, w_pos, w_size, rotation=(0, 0, w_rot), mat=mats['graphite'])
        bevel_objs.append(walkway_body)
        
        # Industrial orange top roof cap
        roof_cap = create_box(f"{w_name}_RoofCap", (w_pos[0], w_pos[1], w_pos[2] + w_size[2]/2 + 0.1), 
                              (w_size[0] * 0.95, w_size[1] * 0.95, 0.2), rotation=(0, 0, w_rot), mat=mats['orange'])
        bevel_objs.append(roof_cap)
        
        # Curved Cyan Window Canopy along the side walls of each walkway
        if w_rot in [0.0, math.pi]: # Along X axis
            win1 = create_cylinder(f"{w_name}_Win_North", (w_pos[0], w_pos[1] + w_size[1]/2, w_pos[2] + 0.2), radius=0.45, depth=w_size[0]*0.8, rotation=(0, math.pi/2, 0), mat=mats['glass_cyan'])
            win2 = create_cylinder(f"{w_name}_Win_South", (w_pos[0], w_pos[1] - w_size[1]/2, w_pos[2] + 0.2), radius=0.45, depth=w_size[0]*0.8, rotation=(0, math.pi/2, 0), mat=mats['glass_cyan'])
        else: # Along Y axis
            win1 = create_cylinder(f"{w_name}_Win_East", (w_pos[0] + w_size[0]/2, w_pos[1], w_pos[2] + 0.2), radius=0.45, depth=w_size[1]*0.8, rotation=(math.pi/2, 0, 0), mat=mats['glass_cyan'])
            win2 = create_cylinder(f"{w_name}_Win_West", (w_pos[0] - w_size[0]/2, w_pos[1], w_pos[2] + 0.2), radius=0.45, depth=w_size[1]*0.8, rotation=(math.pi/2, 0, 0), mat=mats['glass_cyan'])

        # Hazard stripe trims along walkway base edges
        h_trim = create_box(f"{w_name}_HazardTrim", (w_pos[0], w_pos[1], w_pos[2] - w_size[2]/2 + 0.1),
                            (w_size[0], w_size[1], 0.15), rotation=(0, 0, w_rot), mat=mats['hazard'])
        
        # Undercarriage support pillars down to terrain
        pillar1 = create_cylinder(f"{w_name}_Pillar1", (w_pos[0] * 1.1, w_pos[0]*0.0 + w_pos[1]*1.1, 0.2), radius=0.3, depth=1.6, vertices=16, mat=mats['graphite'])
        bevel_objs.append(pillar1)

    # Extra West Wing Detail: Cargo Door & Access Ramp with Hazard Markings
    ramp = create_box("Cargo_Access_Ramp", (-9.8, 0.0, 0.35), scale=(2.2, 2.0, 0.15), rotation=(0, math.radians(-12), 0), mat=mats['hazard'])
    door_frame = create_box("Cargo_Door_Frame", (-9.2, 0.0, 1.2), scale=(0.3, 2.1, 1.5), mat=mats['orange'])
    bevel_objs.extend([ramp, door_frame])

    # ---------------------------------------------------------
    # 5. ARRAY OF 4 VERTICAL PRESSURE TANKS UNDER HULL
    # ---------------------------------------------------------
    # Positioned underneath the front/side hull chassis (-X / -Y quadrant)
    tank_coords = [
        (-4.2, -2.8, -0.1),
        (-2.8, -4.2, -0.1),
        (-5.5, -2.8, -0.1),
        (-4.2, -4.2, -0.1)
    ]
    
    for t_idx, (tx, ty, tz) in enumerate(tank_coords):
        # Vertical pressure cylinder
        tank_body = create_cylinder(f"Pressure_Tank_{t_idx}", (tx, ty, tz), radius=0.55, depth=2.0, vertices=24, mat=mats['pressure_tank'])
        tank_top = create_sphere(f"Pressure_Tank_Top_{t_idx}", (tx, ty, tz + 1.0), radius=0.55, mat=mats['pressure_tank'])
        tank_bot = create_sphere(f"Pressure_Tank_Bot_{t_idx}", (tx, ty, tz - 1.0), radius=0.55, mat=mats['pressure_tank'])
        bevel_objs.append(tank_body)
        
        # Steel Clamps / Brackets around tank
        clamp1 = create_cylinder(f"Tank_Clamp_Upper_{t_idx}", (tx, ty, tz + 0.5), radius=0.6, depth=0.12, vertices=24, mat=mats['chrome'])
        clamp2 = create_cylinder(f"Tank_Clamp_Lower_{t_idx}", (tx, ty, tz - 0.5), radius=0.6, depth=0.12, vertices=24, mat=mats['chrome'])
        
        # Yellow safety band around midsection
        safety_band = create_cylinder(f"Tank_Safety_Band_{t_idx}", (tx, ty, tz), radius=0.57, depth=0.4, vertices=24, mat=mats['hazard'])
        
        # Glowing pressure gauge dial
        gauge_housing = create_cylinder(f"Tank_Gauge_{t_idx}", (tx + 0.55, ty, tz + 0.3), radius=0.15, depth=0.1, rotation=(0, math.pi/2, 0), mat=mats['graphite'])
        gauge_dial = create_cylinder(f"Tank_Dial_{t_idx}", (tx + 0.6, ty, tz + 0.3), radius=0.12, depth=0.05, rotation=(0, math.pi/2, 0), mat=mats['cyan_emit'])

    # ---------------------------------------------------------
    # 6. REAR PROSPULSION BLOCK & 9-THRUSTER MATRIX (1 LARGE + 8 PERIPHERAL)
    # ---------------------------------------------------------
    # Engine housing block mounted on East (+X) wing
    engine_block = create_box("Engine_Rear_Housing", (9.5, 0.0, 1.3), scale=(1.8, 3.4, 2.0), mat=mats['graphite'])
    engine_shield = create_box("Engine_Heat_Shield", (10.4, 0.0, 1.3), scale=(0.2, 3.6, 2.2), mat=mats['orange'])
    bevel_objs.extend([engine_block, engine_shield])
    
    # 9-Thruster Matrix: 1 Central Dominant + 8 Peripheral Ring Thrusters
    # Central Dominant Thruster Nozzle & Glowing Exhaust Ring
    center_nozzle = create_cone("Thruster_Center_Nozzle", (10.7, 0.0, 1.3), radius1=0.9, radius2=1.2, depth=1.0, vertices=32, rotation=(0, math.pi/2, 0), mat=mats['graphite'])
    center_glow = create_cylinder("Thruster_Center_Glow", (10.85, 0.0, 1.3), radius=1.05, depth=0.3, vertices=32, rotation=(0, math.pi/2, 0), mat=mats['amber_engine'])
    center_ring = create_cylinder("Thruster_Center_Rim", (10.9, 0.0, 1.3), radius=1.22, depth=0.1, vertices=32, rotation=(0, math.pi/2, 0), mat=mats['amber_engine'])
    bevel_objs.append(center_nozzle)

    # 8 Peripheral Thrusters arranged in a ring around the center nozzle
    ring_radius = 1.35
    for p_i in range(8):
        p_ang = p_i * (2.0 * math.pi / 8.0)
        py = ring_radius * math.cos(p_ang)
        pz = 1.3 + ring_radius * math.sin(p_ang)
        
        periph_nozzle = create_cone(f"Thruster_Peripheral_{p_i}", (10.6, py, pz), radius1=0.3, radius2=0.45, depth=0.8, vertices=24, rotation=(0, math.pi/2, 0), mat=mats['graphite'])
        periph_glow = create_cylinder(f"Thruster_Peripheral_Glow_{p_i}", (10.78, py, pz), radius=0.4, depth=0.25, vertices=24, rotation=(0, math.pi/2, 0), mat=mats['amber_engine'])
        periph_rim = create_cylinder(f"Thruster_Peripheral_Rim_{p_i}", (10.85, py, pz), radius=0.47, depth=0.08, vertices=24, rotation=(0, math.pi/2, 0), mat=mats['amber_engine'])
        bevel_objs.append(periph_nozzle)

    # Auxiliary underside hover nozzles (VTOL thrusters)
    vtol_coords = [(4.0, 3.0, 0.2), (4.0, -3.0, 0.2), (-4.0, 3.0, 0.2), (-4.0, -3.0, 0.2)]
    for v_i, (vx, vy, vz) in enumerate(vtol_coords):
        v_nozzle = create_cone(f"VTOL_Nozzle_{v_i}", (vx, vy, vz), radius1=0.5, radius2=0.3, depth=0.6, vertices=24, rotation=(math.pi, 0, 0), mat=mats['graphite'])
        v_glow = create_cylinder(f"VTOL_Glow_{v_i}", (vx, vy, vz - 0.2), radius=0.35, depth=0.15, vertices=24, rotation=(math.pi, 0, 0), mat=mats['amber_engine'])
        bevel_objs.append(v_nozzle)

    # ---------------------------------------------------------
    # 7. 4 STEEL TENSION ANCHOR CABLES
    # ---------------------------------------------------------
    # Connecting upper/mid fuselage corners down to 4 ground anchor blocks
    cable_attachments = [
        # (Start Pos on Hull, End Pos on Anchor Block)
        (Vector((5.5, -3.0, 2.0)), Vector((10.0, -10.0, 0.5))),
        (Vector((-5.5, -3.0, 2.0)), Vector((-10.0, -10.0, 0.5))),
        (Vector((5.5, 3.0, 2.0)), Vector((10.0, 10.0, 0.5))),
        (Vector((-5.5, 3.0, 2.0)), Vector((-10.0, 10.0, 0.5))),
    ]

    for c_i, (p_start, p_end) in enumerate(cable_attachments):
        vec = p_end - p_start
        length = vec.length
        mid_pt = (p_start + p_end) * 0.5
        
        # Calculate rotation alignment from (0,0,1) to cable direction
        rot_quat = vec.to_track_quat('Z', 'X')
        rot_euler = rot_quat.to_euler()
        
        cable = create_cylinder(f"Anchor_Cable_{c_i}", mid_pt, radius=0.08, depth=length, vertices=16, rotation=rot_euler, mat=mats['chrome'])
        
        # Tensioner turnbuckle cylinder in mid-cable
        turnbuckle = create_cylinder(f"Cable_Turnbuckle_{c_i}", mid_pt, radius=0.16, depth=0.6, vertices=16, rotation=rot_euler, mat=mats['graphite'])
        bevel_objs.append(turnbuckle)

    # ---------------------------------------------------------
    # APPLY BEVEL & WEIGHTED NORMALS TO ALL STRUCTURAL OBJECTS
    # ---------------------------------------------------------
    for obj in bevel_objs:
        apply_bevel_and_weighted_normals(obj, width=0.04, segments=3)

# -------------------------------------------------------------
# LIGHTING & CAMERA SETUP
# -------------------------------------------------------------
def setup_lighting(collection):
    # Key Sun Light (Warm industrial studio key)
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 5.0
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.location = (18.0, -18.0, 22.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    collection.objects.link(key_obj)

    # Cool Fill Light
    fill_data = bpy.data.lights.new(name="Fill_Cool", type='SUN')
    fill_data.energy = 2.4
    fill_data.color = (0.6, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cool", fill_data)
    fill_obj.location = (-16.0, 12.0, 16.0)
    fill_obj.rotation_euler = (math.radians(60), math.radians(-30), math.radians(120))
    collection.objects.link(fill_obj)

    # Back Rim Light (Warm Amber Rim highlight)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='SUN')
    rim_data.energy = 4.5
    rim_data.color = (1.0, 0.65, 0.25)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (0.0, 20.0, 15.0)
    rim_obj.rotation_euler = (math.radians(120), math.radians(0), math.radians(180))
    collection.objects.link(rim_obj)

    # Bio-Marine Underglow Point Light (Cyan)
    bio_data = bpy.data.lights.new(name="Bio_Underglow", type='POINT')
    bio_data.energy = 450.0
    bio_data.color = (0.0, 0.9, 1.0) # Bright Cyan glow
    bio_obj = bpy.data.objects.new("Bio_Underglow", bio_data)
    bio_obj.location = (0.0, 0.0, 1.8)
    collection.objects.link(bio_obj)

    # Engine Amber Exhaust Point Light
    engine_light_data = bpy.data.lights.new(name="Engine_Amber_Light", type='POINT')
    engine_light_data.energy = 600.0
    engine_light_data.color = (1.0, 0.7, 0.0) # Amber glow
    engine_light_obj = bpy.data.objects.new("Engine_Amber_Light", engine_light_data)
    engine_light_obj.location = (11.5, 0.0, 1.3)
    collection.objects.link(engine_light_obj)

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
    
    cam_data.lens = 50 # 3/4 studio view
    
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
    print("=== Starting Asset 18: Sci-Fi Terrestrial Base Character #2 (Bio-Marine Base) Building ===")
    col = clean_scene()
    mats = create_materials()
    build_base_structure(mats, col)
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    # Target output paths
    preview_path = r"E:\naves mmo\blender\scifi_bio_marine_base_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_bio_marine_base.glb"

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
    print("=== Asset 18 successfully created and exported! ===")

if __name__ == '__main__':
    main()
