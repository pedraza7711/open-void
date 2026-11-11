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
    bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel_mod.width = width
    bevel_mod.segments = segments
    bevel_mod.limit_method = 'ANGLE'
    bevel_mod.angle_limit = math.radians(30)
    bevel_mod.harden_normals = True
    
    wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn_mod.keep_sharp = True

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

def create_torus(name, location, major_r, minor_r, rotation=(0, 0, 0), mat=None):
    bpy.ops.mesh.primitive_torus_add(major_radius=major_r, minor_radius=minor_r, location=location, major_segments=32, minor_segments=12)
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
    tex_noise.inputs['Scale'].default_value = 100.0
    tex_noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.05
    bump.inputs['Distance'].default_value = 0.01
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    mat = bpy.data.materials.new(name=name)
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
    mapping.inputs['Scale'].default_value = Vector((8.0, 8.0, 8.0))
    
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 5.0
    wave.inputs['Distortion'].default_value = 0.0
    wave.inputs['Detail'].default_value = 0.0
    
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#E5B20D") # Safety Yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#111111") # Dark Charcoal
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    
    bsdf.inputs['Metallic'].default_value = 0.2
    bsdf.inputs['Roughness'].default_value = 0.4
    return mat

def create_mushroom_cap_material(name="Mat_MushroomCap"):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    output.location = (500, 0)
    bsdf.location = (200, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    # Base color dark olive green
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#2E3A28")
    bsdf.inputs['Roughness'].default_value = 0.5
    bsdf.inputs['Metallic'].default_value = 0.05
    
    # Procedural bioluminescent spots
    tex_coord = nodes.new('ShaderNodeTexCoord')
    voronoi = nodes.new('ShaderNodeTexVoronoi')
    voronoi.feature = 'F1'
    voronoi.inputs['Scale'].default_value = 18.0
    
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.25
    color_ramp.color_ramp.elements[0].color = (0, 0, 0, 1)
    color_ramp.color_ramp.elements[1].position = 0.40
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#5EF4D4") # Emissive Cyan
    
    links.new(tex_coord.outputs['Object'], voronoi.inputs['Vector'])
    links.new(voronoi.outputs['Distance'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Emission Color'])
    bsdf.inputs['Emission Strength'].default_value = 8.0
    
    return mat

def create_materials():
    mats = {}
    
    # 1. Industrial Safety Orange (#E5601D)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#E5601D", metallic=0.20, roughness=0.35)
    mats['orange'] = mat_orange

    # 2. Graphite Chassis (#2E353D)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#2E353D", metallic=0.80, roughness=0.30)
    mats['graphite'] = mat_graphite

    # 3. Cyan Emissive (#5EF4D4, Strength 8.0)
    mat_cyan_emit = bpy.data.materials.new(name="Mat_CyanEmissive")
    nodes = mat_cyan_emit.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#5EF4D4")
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#5EF4D4")
    bsdf.inputs['Emission Strength'].default_value = 8.0
    mats['cyan_emit'] = mat_cyan_emit

    # 4. Glass Dome Tinted (#102B33)
    mat_glass = bpy.data.materials.new(name="Mat_GlassDome")
    nodes = mat_glass.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#102B33")
    bsdf.inputs['Transmission Weight'].default_value = 0.75
    bsdf.inputs['Roughness'].default_value = 0.10
    bsdf.inputs['Metallic'].default_value = 0.15
    bsdf.inputs['IOR'].default_value = 1.52
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#5EF4D4")
    bsdf.inputs['Emission Strength'].default_value = 1.5
    mats['glass'] = mat_glass

    # 5. Hazard Stripes (#E5B20D / #111111)
    mats['hazard'] = create_hazard_stripe_material()

    # 6. Walkway Metal Grating
    mat_grating = bpy.data.materials.new(name="Mat_Grating")
    nodes = mat_grating.node_tree.nodes
    links = mat_grating.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#22272E", metallic=0.85, roughness=0.40)
    mats['grating'] = mat_grating

    # 7. Olive Trunk / Stem (#4A5D3E)
    mat_olive = bpy.data.materials.new(name="Mat_OliveStem")
    nodes = mat_olive.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#4A5D3E")
    bsdf.inputs['Roughness'].default_value = 0.65
    bsdf.inputs['Metallic'].default_value = 0.05
    mats['olive'] = mat_olive

    # 8. Mushroom Cap Bioluminescent
    mats['mushroom_cap'] = create_mushroom_cap_material()

    # 9. Dark Base Ground / Concrete Pad (#181B20)
    mat_terrain = bpy.data.materials.new(name="Mat_TerrainPad")
    nodes = mat_terrain.node_tree.nodes
    links = mat_terrain.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#181B20", metallic=0.2, roughness=0.6)
    mats['terrain'] = mat_terrain

    return mats

# -------------------------------------------------------------
# GEOMETRY GENERATION HELPERS
# -------------------------------------------------------------
def create_octagonal_pod(name, location, radius, height, mats, collection, has_dome=True):
    pod_group = []
    lx, ly, lz = location
    
    # 1. Graphite Base Skirt / Chassis (Z=0 to Z=0.6)
    skirt_h = 0.6
    skirt = create_cylinder(f"{name}_ChassisBase", (lx, ly, lz + skirt_h*0.5), radius * 1.05, skirt_h, vertices=8, mat=mats['graphite'])
    pod_group.append(skirt)
    
    # Footing pads at 8 vertices
    for i in range(8):
        ang = i * (math.pi / 4.0)
        fx = lx + (radius * 1.08) * math.cos(ang)
        fy = ly + (radius * 1.08) * math.sin(ang)
        foot = create_box(f"{name}_Foot_{i}", (fx, fy, lz + 0.15), (0.45, 0.45, 0.3), mat=mats['graphite'])
        pod_group.append(foot)

    # 2. Main Octagonal Hull (Z=0.5 to Z=height)
    hull_h = height - 0.5
    hull = create_cylinder(f"{name}_OrangeHull", (lx, ly, lz + 0.5 + hull_h*0.5), radius, hull_h, vertices=8, mat=mats['orange'])
    pod_group.append(hull)

    # 3. Corner Graphite Pillars (8 vertical structural ribs)
    pillar_r = radius * 1.01
    for i in range(8):
        ang = i * (math.pi / 4.0) + (math.pi / 8.0) # centered on vertices
        px = lx + pillar_r * math.cos(ang)
        py = ly + pillar_r * math.sin(ang)
        pillar = create_box(f"{name}_Pillar_{i}", (px, py, lz + height * 0.5), (0.16, 0.16, height * 0.96), rotation=(0, 0, ang), mat=mats['graphite'])
        pod_group.append(pillar)

    # 4. Recessed Wall Panels & Windows
    for i in range(4):
        ang = i * (math.pi / 2.0)
        wx = lx + (radius * 0.98) * math.cos(ang)
        wy = ly + (radius * 0.98) * math.sin(ang)
        win = create_box(f"{name}_WindowPanel_{i}", (wx, wy, lz + height * 0.55), (1.2, 0.12, 0.7), rotation=(0, 0, ang), mat=mats['glass'])
        pod_group.append(win)

    # 5. Octagonal Roof Rim
    roof_z = lz + height
    roof_rim = create_cylinder(f"{name}_RoofRim", (lx, ly, roof_z + 0.125), radius * 1.02, 0.25, vertices=8, mat=mats['graphite'])
    pod_group.append(roof_rim)

    # 6. Upper Glass Dome with Cyan Emissive Grid
    if has_dome:
        dome_z = roof_z + 0.25
        # Dome glass sphere
        dome = create_sphere(f"{name}_GlassDome", (lx, ly, dome_z + 0.6), radius * 0.65, mat=mats['glass'])
        pod_group.append(dome)

        # Geometric Cyan Emissive Grid Ribs over Dome
        for rib_idx in range(4):
            rang = rib_idx * (math.pi / 4.0)
            rib = create_torus(f"{name}_DomeRib_{rib_idx}", (lx, ly, dome_z + 0.6), radius * 0.66, 0.04, rotation=(math.radians(90), 0, rang), mat=mats['cyan_emit'])
            pod_group.append(rib)

        # Crown Beacon / Antenna
        ant = create_cylinder(f"{name}_DomeAntenna", (lx, ly, dome_z + 1.35), 0.05, 0.6, vertices=12, mat=mats['graphite'])
        pod_group.append(ant)

    return pod_group

# -------------------------------------------------------------
# SPECIFIC MODULE BUILDERS
# -------------------------------------------------------------
def build_base_structure(mats, collection):
    bevel_objs = []
    
    # ---------------------------------------------------------
    # GROUND TERRAIN & CONCRETE BASE PAD
    # ---------------------------------------------------------
    pad = create_box("Ground_ConcretePad", (0, 0, -0.2), (24.0, 20.0, 0.4), mat=mats['terrain'])
    bevel_objs.append(pad)
    
    # Tech panel linework on pad
    for px in [-8.0, -4.0, 0.0, 4.0, 8.0]:
        strip = create_box(f"Pad_PanelLine_{px}", (px, 0, 0.01), (0.08, 19.0, 0.02), mat=mats['graphite'])

    # ---------------------------------------------------------
    # MODULE 1: POD LATERAL IZQUIERDO (Left Pod)
    # Octagonal orange pod, graphite chassis, cyan emissive dome
    # ---------------------------------------------------------
    left_pod_objs = create_octagonal_pod(
        name="Pod_Lateral_Izquierdo",
        location=(-6.0, 0.0, 0.0),
        radius=2.2,
        height=2.8,
        mats=mats,
        collection=collection,
        has_dome=True
    )
    bevel_objs.extend([o for o in left_pod_objs if 'Dome' not in o.name and 'Rib' not in o.name])

    # ---------------------------------------------------------
    # MODULE 2: POD LATERAL DERECHO (Right Pod)
    # Octagonal orange pod, graphite chassis, cyan emissive dome
    # ---------------------------------------------------------
    right_pod_objs = create_octagonal_pod(
        name="Pod_Lateral_Derecho",
        location=(6.0, 0.0, 0.0),
        radius=2.2,
        height=2.8,
        mats=mats,
        collection=collection,
        has_dome=True
    )
    bevel_objs.extend([o for o in right_pod_objs if 'Dome' not in o.name and 'Rib' not in o.name])

    # ---------------------------------------------------------
    # MODULE 3: CORREDOR FRONTAL DE ACCESO (Front Access Corridor)
    # Atmospheric airlock tunnel, ramp, hazard trims, status lights
    # ---------------------------------------------------------
    # Corridor Main Body
    corr_body = create_box("Corredor_Frontal_Hull", (0.0, -4.8, 1.25), (3.2, 3.6, 2.5), mat=mats['orange'])
    bevel_objs.append(corr_body)

    # Corridor Base Chassis Frame
    corr_frame = create_box("Corredor_Frontal_Chassis", (0.0, -4.8, 0.2), (3.4, 3.8, 0.4), mat=mats['graphite'])
    bevel_objs.append(corr_frame)

    # Front Airlock Outer Door Frame
    door_frame = create_box("Corredor_Airlock_Frame", (0.0, -6.6, 1.3), (3.0, 0.3, 2.4), mat=mats['graphite'])
    bevel_objs.append(door_frame)

    # Dual Sliding Airlock Doors
    for side, dx in [("Left", -0.6), ("Right", 0.6)]:
        door = create_box(f"Corredor_Door_{side}", (dx, -6.55, 1.25), (1.1, 0.1, 2.2), mat=mats['orange'])
        bevel_objs.append(door)

    # Access Ramp & Steps
    ramp = create_box("Corredor_AccessRamp", (0.0, -7.5, 0.15), (2.8, 1.6, 0.3), rotation=(math.radians(10), 0, 0), mat=mats['grating'])
    bevel_objs.append(ramp)

    # Hazard Stripe Threshold Trim
    threshold = create_box("Corredor_Hazard_Threshold", (0.0, -6.6, 0.05), (3.0, 0.4, 0.06), mat=mats['hazard'])

    # Status Monitor / Warning Lights above Airlock
    light_bar = create_box("Corredor_StatusLightBar", (0.0, -6.6, 2.4), (1.6, 0.2, 0.16), mat=mats['cyan_emit'])

    # ---------------------------------------------------------
    # MODULE 4: MÓDULO POSTERIOR ELEVADO DE 2 NIVELES (Rear Command Deck)
    # Level 1 Tech Base (Z=0..3.0), Level 2 Command Deck (Z=3.0..5.8)
    # Upper walkway connection, panoramic observation dome
    # ---------------------------------------------------------
    # Level 1 Tech Base (Octagonal, Radius 2.6, Height 3.0)
    l1_pod_objs = create_octagonal_pod(
        name="Modulo_Posterior_L1_TechBase",
        location=(0.0, 5.5, 0.0),
        radius=2.6,
        height=3.0,
        mats=mats,
        collection=collection,
        has_dome=False
    )
    bevel_objs.extend(l1_pod_objs)

    # Heavy Foundation Legs for L1
    for leg_x, leg_y in [(-2.5, 3.5), (2.5, 3.5), (-2.5, 7.5), (2.5, 7.5)]:
        leg = create_box(f"Rear_L1_Leg_{leg_x}_{leg_y}", (leg_x, leg_y, 0.8), (0.7, 0.7, 1.6), mat=mats['graphite'])
        bevel_objs.append(leg)

    # Level 2 Command Deck (Octagonal, Radius 2.1, Height 2.5, at Z=3.0)
    l2_pod_objs = create_octagonal_pod(
        name="Modulo_Posterior_L2_CommandBridge",
        location=(0.0, 5.5, 3.0),
        radius=2.1,
        height=2.5,
        mats=mats,
        collection=collection,
        has_dome=True # Panoramic dome top with cyan grid
    )
    bevel_objs.extend([o for o in l2_pod_objs if 'Dome' not in o.name and 'Rib' not in o.name])

    # Command Deck Panoramic Bridge Windows (Front Face)
    bridge_win = create_box("CommandBridge_PanoramicWindow", (0.0, 3.5, 4.3), (2.8, 0.2, 1.2), mat=mats['glass'])
    bevel_objs.append(bridge_win)

    # High-Gain Radar / Satellite Sensor Mast on Level 2 Roof
    mast = create_cylinder("CommandBridge_RadarMast", (0.0, 5.5, 6.2), 0.08, 1.2, vertices=16, mat=mats['graphite'])
    dish = create_sphere("CommandBridge_SatelliteDish", (0.0, 5.5, 6.8), 0.6, rotation=(math.radians(-30), 0, 0), mat=mats['orange'])
    bevel_objs.append(dish)

    # ---------------------------------------------------------
    # PASARELAS Y FRANJAS HAZARD (Walkways & Safety Guardrails)
    # Ground walkways + Upper Elevated Walkway at Z=3.2m
    # ---------------------------------------------------------
    # A. Central Ground Walkway Network (Cross connecting Front, Left, Right, Rear)
    w_center = create_box("Walkway_Central_Main", (0.0, -0.8, 0.3), (2.4, 7.6, 0.16), mat=mats['grating'])
    bevel_objs.append(w_center)

    w_side = create_box("Walkway_Side_Branch", (0.0, 0.0, 0.3), (8.0, 2.0, 0.16), mat=mats['grating'])
    bevel_objs.append(w_side)

    # Hazard Stripe Edge Borders for Walkways
    hazard_border_configs = [
        ((-3.9, 0.0, 0.31), (0.2, 2.0, 0.08)),
        ((3.9, 0.0, 0.31), (0.2, 2.0, 0.08)),
        ((0.0, -4.5, 0.31), (2.4, 0.2, 0.08)),
        ((-1.1, -1.0, 0.31), (0.2, 5.0, 0.08)),
        ((1.1, -1.0, 0.31), (0.2, 5.0, 0.08)),
    ]
    for idx, (h_loc, h_scale) in enumerate(hazard_border_configs):
        hb = create_box(f"Walkway_HazardBorder_{idx}", h_loc, h_scale, mat=mats['hazard'])

    # Guardrails (Barandillas de Seguridad) for Ground Walkways
    rail_positions = [
        (-1.25, -3.5), (-1.25, -1.5), (-1.25, 1.5), (-1.25, 3.0),
        (1.25, -3.5), (1.25, -1.5), (1.25, 1.5), (1.25, 3.0)
    ]
    for idx, (rx, ry) in enumerate(rail_positions):
        post = create_cylinder(f"Guardrail_Post_{idx}", (rx, ry, 0.8), 0.04, 1.0, vertices=12, mat=mats['graphite'])
        
    for side_x in [-1.25, 1.25]:
        for rail_z in [0.75, 1.25]:
            rail = create_cylinder(f"Guardrail_Bar_{side_x}_{rail_z}", (side_x, -0.25, rail_z), 0.03, 6.5, vertices=12, rotation=(math.radians(90), 0, 0), mat=mats['graphite'])

    # B. Upper-Level Elevated Walkway ("Pasarela Superior" at Z=3.2m)
    # Connecting Level 2 Command Module (Y=3.4) forward and to Pod Roofs
    upper_walkway = create_box("Pasarela_Superior_Elevada", (0.0, 3.2, 3.2), (2.2, 3.2, 0.16), mat=mats['grating'])
    bevel_objs.append(upper_walkway)

    # Steel Lattice Support Girders beneath Upper Walkway
    for gz in [1.0, 2.2]:
        for side_x in [-0.9, 0.9]:
            girder = create_box(f"Pasarela_GirderPillar_{side_x}_{gz}", (side_x, 3.2, gz), (0.16, 0.16, 1.2), mat=mats['graphite'])
            bevel_objs.append(girder)

    # Upper Walkway Guardrails & Hazard Trims
    for side_x in [-1.15, 1.15]:
        u_hb = create_box(f"Pasarela_UpperHazardBorder_{side_x}", (side_x, 3.2, 3.21), (0.16, 3.2, 0.08), mat=mats['hazard'])
        u_rail = create_cylinder(f"Pasarela_UpperRail_{side_x}", (side_x, 3.2, 4.0), 0.03, 3.2, vertices=12, rotation=(math.radians(90), 0, 0), mat=mats['graphite'])

    # ---------------------------------------------------------
    # TANQUES LATERALES Y TUBERÍAS (Twin Gas Tanks & Pipes on Right Wall)
    # 2 twin vertical pressure tanks mounted on right lateral pod wall
    # ---------------------------------------------------------
    tank_center = (8.4, 0.6, 0.5)
    for t_idx, tank_y in enumerate([-0.6, 0.6]):
        tx = tank_center[0]
        ty = tank_center[1] + tank_y
        tz = tank_center[2] + 1.2
        
        # Tank Vertical Cylinder
        tank = create_cylinder(f"Tanque_Lateral_Gas_{t_idx}", (tx, ty, tz), 0.6, 2.6, vertices=32, mat=mats['graphite'])
        bevel_objs.append(tank)

        # Orange Structural Mounting Bands
        for band_z in [tz - 0.7, tz + 0.7]:
            band = create_cylinder(f"Tanque_Band_{t_idx}_{band_z:.1f}", (tx, ty, band_z), 0.63, 0.2, vertices=32, mat=mats['orange'])
            bevel_objs.append(band)

        # Top Rounded Pressure Cap
        cap = create_sphere(f"Tanque_Cap_{t_idx}", (tx, ty, tz + 1.3), 0.6, mat=mats['graphite'])
        cap.scale[2] = 0.67
        bevel_objs.append(cap)

        # Cyan Pressure Gauge Indicator Dial
        gauge = create_cylinder(f"Tanque_PressureGauge_{t_idx}", (tx - 0.55, ty, tz + 0.3), 0.15, 0.1, vertices=16, rotation=(0, math.radians(90), 0), mat=mats['cyan_emit'])

        # Curved Tubular Conduits (Pipes curving from tank top into Right Pod wall)
        p_up = create_cylinder(f"Tanque_PipeUp_{t_idx}", (tx, ty, tz + 1.8), 0.08, 0.6, vertices=16, mat=mats['graphite'])
        p_elbow = create_sphere(f"Tanque_PipeElbow_{t_idx}", (tx, ty, tz + 2.1), 0.1, mat=mats['orange'])
        p_in = create_cylinder(f"Tanque_PipeInward_{t_idx}", (7.45, ty, tz + 2.1), 0.08, 1.9, vertices=16, rotation=(0, math.radians(90), 0), mat=mats['graphite'])

    # ---------------------------------------------------------
    # FLORA ALIENÍGENA BIOLUMINISCENTE (Bioluminescent Alien Fungi)
    # Olive trunks (#4A5D3E), flat caps stamped in cyan emissive (#5EF4D4, Strength 8.0)
    # Glowing sprouts at stem base
    # ---------------------------------------------------------
    shroom_clusters = [
        ((-8.5, -4.0, 0.0), 1.2, 0.15),
        ((-9.0, 3.5, 0.0), 1.0, -0.2),
        ((-4.2, -6.5, 0.0), 0.8, 0.1),
        ((4.5, -6.2, 0.0), 0.9, -0.15),
        ((8.8, -3.8, 0.0), 1.1, 0.1),
        ((8.5, 4.5, 0.0), 1.3, -0.25),
    ]

    for c_idx, (c_loc, c_scale, c_tilt) in enumerate(shroom_clusters):
        cx, cy, cz = c_loc
        
        # Main Mushroom Stem / Trunk (Olive green)
        trunk_h = 1.4 * c_scale
        trunk = create_cylinder(f"AlienMushroom_Trunk_{c_idx}", (cx, cy, cz + trunk_h * 0.5), 0.18 * c_scale, trunk_h, vertices=16, rotation=(c_tilt, 0, 0), mat=mats['olive'])

        # Flat Saucer Cap (Bioluminescent Cyan Pattern)
        cap_z = cz + trunk_h
        cap_r = 0.85 * c_scale
        cap = create_cylinder(f"AlienMushroom_Cap_{c_idx}", (cx, cy, cap_z), cap_r, 0.12 * c_scale, vertices=32, mat=mats['mushroom_cap'])

        # Secondary Smaller Mushroom in cluster
        sc_x = cx + 0.4 * c_scale
        sc_y = cy + 0.3 * c_scale
        sc_h = 0.8 * c_scale
        sc_trunk = create_cylinder(f"AlienMushroom_SubTrunk_{c_idx}", (sc_x, sc_y, cz + sc_h * 0.5), 0.10 * c_scale, sc_h, vertices=16, mat=mats['olive'])
        sc_cap = create_cylinder(f"AlienMushroom_SubCap_{c_idx}", (sc_x, sc_y, cz + sc_h), 0.45 * c_scale, 0.08 * c_scale, vertices=24, mat=mats['mushroom_cap'])

        # Glowing Bioluminescent Sprouts at base
        for s_idx in range(6):
            sang = s_idx * (math.pi / 3.0)
            sx = cx + (0.35 * c_scale) * math.cos(sang)
            sy = cy + (0.35 * c_scale) * math.sin(sang)
            sz = cz + 0.15
            sprout = create_sphere(f"AlienMushroom_Sprout_{c_idx}_{s_idx}", (sx, sy, sz), 0.08 * c_scale, mat=mats['cyan_emit'])
            sprout.scale[2] = 1.5

    # ---------------------------------------------------------
    # APPLY BEVEL AND WEIGHTED NORMALS TO ALL MAJOR STRUCTURAL OBJS
    # Bevel (0.04m, 3 segments, Weighted Normal)
    # ---------------------------------------------------------
    for obj in bevel_objs:
        apply_bevel_and_weighted_normals(obj, width=0.04, segments=3)

# -------------------------------------------------------------
# LIGHTING & CAMERA SETUP
# -------------------------------------------------------------
def setup_lighting(collection):
    # Key Sun Light (Warm studio key)
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 4.5
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.location = (18.0, -18.0, 22.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    collection.objects.link(key_obj)

    # Cool Fill Light
    fill_data = bpy.data.lights.new(name="Fill_Cool", type='SUN')
    fill_data.energy = 2.0
    fill_data.color = (0.65, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cool", fill_data)
    fill_obj.location = (-16.0, 12.0, 16.0)
    fill_obj.rotation_euler = (math.radians(60), math.radians(-30), math.radians(120))
    collection.objects.link(fill_obj)

    # Back Rim Light
    rim_data = bpy.data.lights.new(name="Rim_Light", type='SUN')
    rim_data.energy = 4.0
    rim_data.color = (1.0, 0.6, 0.2)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (0.0, 20.0, 15.0)
    rim_obj.rotation_euler = (math.radians(120), math.radians(0), math.radians(180))
    collection.objects.link(rim_obj)

    # Ground Point Fill for Bioluminescence Accent
    bio_data = bpy.data.lights.new(name="Bio_Underglow", type='POINT')
    bio_data.energy = 300.0
    bio_data.color = (0.37, 0.96, 0.83) # Cyan glow
    bio_obj = bpy.data.objects.new("Bio_Underglow", bio_data)
    bio_obj.location = (0.0, 0.0, 1.5)
    collection.objects.link(bio_obj)

def setup_camera(collection):
    # Camera 3/4 isometric en (18.0, -22.0, 14.0) apuntando a (0, 0, 1.0)
    cam_data = bpy.data.cameras.new(name="Camera_Isometric")
    cam_obj = bpy.data.objects.new("Camera_Isometric", cam_data)
    cam_obj.location = (18.0, -22.0, 14.0)
    
    # Point camera at (0.0, 0.0, 1.0)
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    cam_data.lens = 50 # Crisp studio perspective
    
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
    print("=== Starting Asset 16: Sci-Fi Base Character Reference Building ===")
    col = clean_scene()
    mats = create_materials()
    build_base_structure(mats, col)
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    # Output paths
    preview_path = r"E:\naves mmo\blender\scifi_base_character_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_base_character.glb"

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
    print("=== Asset 16 successfully created and exported! ===")

if __name__ == '__main__':
    main()
