import bpy
import bmesh
import math
from mathutils import Vector, Euler, Matrix

def srgb_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        
    return (to_lin(r), to_lin(g), to_lin(b), 1.0)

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
    
    # World setup: Dark volcanic atmosphere
    if scene.world is None:
        world = bpy.data.worlds.new("VolcanicWorld")
        scene.world = world
    else:
        world = scene.world
    world.use_nodes = True
    w_nodes = world.node_tree.nodes
    w_bsdf = w_nodes.get("Background")
    if w_bsdf:
        w_bsdf.inputs["Color"].default_value = (0.015, 0.012, 0.010, 1.0)
        w_bsdf.inputs["Strength"].default_value = 0.35

    return main_col

def add_panel_bump(nodes, links, bsdf, strength=0.15, scale=35.0):
    bump_node = nodes.new('ShaderNodeBump')
    bump_node.inputs['Strength'].default_value = strength
    bump_node.inputs['Distance'].default_value = 0.015

    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    noise_bump = nodes.new('ShaderNodeTexNoise')
    noise_bump.inputs['Scale'].default_value = scale
    noise_bump.inputs['Detail'].default_value = 5.0
    noise_bump.inputs['Roughness'].default_value = 0.6
    links.new(mapping.outputs['Vector'], noise_bump.inputs['Vector'])

    voronoi_panel = nodes.new('ShaderNodeTexVoronoi')
    voronoi_panel.feature = 'F1'
    voronoi_panel.distance = 'EUCLIDEAN'
    voronoi_panel.inputs['Scale'].default_value = 12.0
    links.new(mapping.outputs['Vector'], voronoi_panel.inputs['Vector'])

    panel_ramp = nodes.new('ShaderNodeValToRGB')
    panel_ramp.color_ramp.elements[0].position = 0.0
    panel_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    panel_ramp.color_ramp.elements[1].position = 0.06
    panel_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(voronoi_panel.outputs['Distance'], panel_ramp.inputs['Fac'])

    mix_bump = nodes.new('ShaderNodeMath')
    mix_bump.operation = 'MULTIPLY'
    links.new(noise_bump.outputs['Fac'], mix_bump.inputs[0])
    links.new(panel_ramp.outputs['Color'], mix_bump.inputs[1])

    links.new(mix_bump.outputs['Value'], bump_node.inputs['Height'])
    links.new(bump_node.outputs['Normal'], bsdf.inputs['Normal'])

def create_materials():
    mats = {}

    # 1. Volcanic Basalt Rock (#18191B)
    m_rock = bpy.data.materials.new("Mat_VolcanicRock")
    m_rock.use_nodes = True
    nodes = m_rock.node_tree.nodes
    links = m_rock.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#18191B')
    bsdf.inputs['Metallic'].default_value = 0.05
    bsdf.inputs['Roughness'].default_value = 0.90
    add_panel_bump(nodes, links, bsdf, strength=0.35, scale=18.0)
    mats['rock'] = m_rock

    # 2. Molten Lava Pool (#FF3300, Strength 30.0 required by spec)
    m_lava = bpy.data.materials.new("Mat_MoltenLava")
    m_lava.use_nodes = True
    nodes = m_lava.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    lava_col = srgb_to_linear('#FF3300')
    bsdf.inputs['Base Color'].default_value = lava_col
    bsdf.inputs['Emission Color'].default_value = lava_col
    bsdf.inputs['Emission Strength'].default_value = 30.0
    mats['lava'] = m_lava

    # 3. Industrial Safety Orange (#E2671A)
    m_orange = bpy.data.materials.new("Mat_IndustrialOrange")
    m_orange.use_nodes = True
    nodes = m_orange.node_tree.nodes
    links = m_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#E2671A')
    bsdf.inputs['Metallic'].default_value = 0.30
    bsdf.inputs['Roughness'].default_value = 0.35
    add_panel_bump(nodes, links, bsdf, strength=0.14, scale=30.0)
    mats['orange'] = m_orange

    # 4. Hazard Stripes (#F3AD1B & #1E2023 45° diagonal stripes)
    m_hazard = bpy.data.materials.new("Mat_HazardStripes")
    m_hazard.use_nodes = True
    nodes = m_hazard.node_tree.nodes
    links = m_hazard.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Metallic'].default_value = 0.40
    bsdf.inputs['Roughness'].default_value = 0.35
    
    tc = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    mapping.inputs['Scale'].default_value = Vector((10.0, 10.0, 10.0))
    
    math_frac = nodes.new('ShaderNodeMath')
    math_frac.operation = 'FRACT'
    
    math_thresh = nodes.new('ShaderNodeMath')
    math_thresh.operation = 'GREATER_THAN'
    math_thresh.inputs[1].default_value = 0.5
    
    mix_rgb = nodes.new('ShaderNodeMix')
    mix_rgb.data_type = 'RGBA'
    mix_rgb.inputs[6].default_value = srgb_to_linear('#F3AD1B')
    mix_rgb.inputs[7].default_value = srgb_to_linear('#1E2023')
    
    links.new(tc.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], math_frac.inputs[0])
    links.new(math_frac.outputs['Value'], math_thresh.inputs[0])
    links.new(math_thresh.outputs['Value'], mix_rgb.inputs['Factor'])
    links.new(mix_rgb.outputs[2], bsdf.inputs['Base Color'])
    mats['hazard'] = m_hazard

    # 5. Graphite Chassis Armor (#2B2E33)
    m_graphite = bpy.data.materials.new("Mat_GraphiteChassis")
    m_graphite.use_nodes = True
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#2B2E33')
    bsdf.inputs['Metallic'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.40
    add_panel_bump(nodes, links, bsdf, strength=0.20, scale=35.0)
    mats['graphite'] = m_graphite

    # 6. Incandescent Core Glow (#FFAA00, Strength 25.0)
    m_core = bpy.data.materials.new("Mat_IncandescentCore")
    m_core.use_nodes = True
    nodes = m_core.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    core_col = srgb_to_linear('#FFAA00')
    bsdf.inputs['Base Color'].default_value = core_col
    bsdf.inputs['Emission Color'].default_value = core_col
    bsdf.inputs['Emission Strength'].default_value = 25.0
    mats['core_glow'] = m_core

    # 7. Red Beacon Signal Light (#FF001C, Strength 12.0)
    m_beacon = bpy.data.materials.new("Mat_RedBeacon")
    m_beacon.use_nodes = True
    nodes = m_beacon.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    beacon_col = srgb_to_linear('#FF001C')
    bsdf.inputs['Base Color'].default_value = beacon_col
    bsdf.inputs['Emission Color'].default_value = beacon_col
    bsdf.inputs['Emission Strength'].default_value = 12.0
    mats['beacon'] = m_beacon

    # 8. Hydraulic Steel (#88909A)
    m_steel = bpy.data.materials.new("Mat_HydraulicSteel")
    m_steel.use_nodes = True
    nodes = m_steel.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#88909A')
    bsdf.inputs['Metallic'].default_value = 0.95
    bsdf.inputs['Roughness'].default_value = 0.20
    mats['steel'] = m_steel

    # 9. Cockpit Glass (#12161A with Amber Glow #FFAA00)
    m_glass = bpy.data.materials.new("Mat_CockpitGlass")
    m_glass.use_nodes = True
    nodes = m_glass.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#12161A')
    bsdf.inputs['Metallic'].default_value = 0.10
    bsdf.inputs['Roughness'].default_value = 0.15
    bsdf.inputs['Transmission Weight'].default_value = 0.30
    bsdf.inputs['Emission Color'].default_value = srgb_to_linear('#FFAA00')
    bsdf.inputs['Emission Strength'].default_value = 6.0
    mats['glass'] = m_glass

    # 10. Rubber Accordion Corridor (#202226)
    m_rubber = bpy.data.materials.new("Mat_RubberAccordion")
    m_rubber.use_nodes = True
    nodes = m_rubber.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#202226')
    bsdf.inputs['Metallic'].default_value = 0.10
    bsdf.inputs['Roughness'].default_value = 0.75
    mats['rubber'] = m_rubber

    # 11. Geothermal Exhaust Glow (#FF5500, Strength 15.0)
    m_exhaust = bpy.data.materials.new("Mat_GeothermalExhaust")
    m_exhaust.use_nodes = True
    nodes = m_exhaust.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    exh_col = srgb_to_linear('#FF5500')
    bsdf.inputs['Base Color'].default_value = exh_col
    bsdf.inputs['Emission Color'].default_value = exh_col
    bsdf.inputs['Emission Strength'].default_value = 15.0
    mats['exhaust_glow'] = m_exhaust

    return mats

def finalize_object(obj, col, bevel_width=0.04, segments=3):
    col.objects.link(obj)
    
    # Smooth shading setup
    mesh = obj.data
    for p in mesh.polygons:
        p.use_smooth = True
        
    if bevel_width > 0:
        bev = obj.modifiers.new(name="Bevel", type='BEVEL')
        bev.width = bevel_width
        bev.segments = segments
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(35)
        
        wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn.keep_sharp = True

# --- Geometry BMesh Primitives ---

def add_box(bm, width, length, height, transform=None, mat_idx=0):
    matrix = transform if transform else Matrix.Identity(4)
    old_faces = set(bm.faces)
    res = bmesh.ops.create_cube(bm, size=1.0, matrix=Matrix.Scale(width, 4, (1,0,0)) @ Matrix.Scale(length, 4, (0,1,0)) @ Matrix.Scale(height, 4, (0,0,1)))
    for v in res['verts']:
        v.co = matrix @ v.co
    new_faces = set(bm.faces) - old_faces
    for f in new_faces:
        f.material_index = mat_idx
    return res['verts']

def add_cylinder(bm, radius, depth, segments=16, transform=None, axis='Z', mat_idx=0):
    matrix = transform if transform else Matrix.Identity(4)
    if axis == 'X':
        rot = Matrix.Rotation(math.radians(90), 4, 'Y')
    elif axis == 'Y':
        rot = Matrix.Rotation(math.radians(90), 4, 'X')
    else:
        rot = Matrix.Identity(4)
        
    old_faces = set(bm.faces)
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segments,
        radius1=radius, radius2=radius, depth=depth,
        matrix=matrix @ rot
    )
    new_faces = set(bm.faces) - old_faces
    for f in new_faces:
        f.material_index = mat_idx
    return res['verts']

def add_cone(bm, radius_bottom, radius_top, depth, segments=16, transform=None, axis='Z', mat_idx=0):
    matrix = transform if transform else Matrix.Identity(4)
    if axis == 'X':
        rot = Matrix.Rotation(math.radians(90), 4, 'Y')
    elif axis == 'Y':
        rot = Matrix.Rotation(math.radians(90), 4, 'X')
    else:
        rot = Matrix.Identity(4)
        
    old_faces = set(bm.faces)
    res = bmesh.ops.create_cone(
        bm, cap_ends=True, cap_tris=False, segments=segments,
        radius1=radius_bottom, radius2=radius_top, depth=depth,
        matrix=matrix @ rot
    )
    new_faces = set(bm.faces) - old_faces
    for f in new_faces:
        f.material_index = mat_idx
    return res['verts']

def add_helical_auger(bm, radius_base, radius_tip, length, turns=4.5, flutes=2, axis='Z', transform=None, mat_idx=0):
    """ Builds a heavy helical mining drill bit """
    matrix = transform if transform else Matrix.Identity(4)
    steps = int(turns * 24)
    
    # 1. Central tapered shaft
    add_cone(bm, radius_base * 0.7, radius_tip * 0.7, length, segments=16, transform=matrix, axis=axis, mat_idx=mat_idx)
    
    # 2. Helical spiral thread blades
    for flute in range(flutes):
        phase = flute * (2.0 * math.pi / flutes)
        for i in range(steps):
            t0 = i / float(steps)
            t1 = (i + 1) / float(steps)
            
            z0 = (t0 - 0.5) * length
            z1 = (t1 - 0.5) * length
            
            r0 = radius_base * (1.0 - t0) + radius_tip * t0
            r1 = radius_base * (1.0 - t1) + radius_tip * t1
            
            a0 = t0 * turns * 2.0 * math.pi + phase
            a1 = t1 * turns * 2.0 * math.pi + phase
            
            # Blade quad vertices
            p0_in = Vector((r0 * 0.5 * math.cos(a0), r0 * 0.5 * math.sin(a0), z0))
            p0_out = Vector((r0 * math.cos(a0), r0 * math.sin(a0), z0))
            p1_in = Vector((r1 * 0.5 * math.cos(a1), r1 * 0.5 * math.sin(a1), z1))
            p1_out = Vector((r1 * math.cos(a1), r1 * math.sin(a1), z1))
            
            if axis == 'Y':
                rot_y = Matrix.Rotation(math.radians(90), 4, 'X')
                p0_in = rot_y @ p0_in
                p0_out = rot_y @ p0_out
                p1_in = rot_y @ p1_in
                p1_out = rot_y @ p1_out
            elif axis == 'X':
                rot_x = Matrix.Rotation(math.radians(90), 4, 'Y')
                p0_in = rot_x @ p0_in
                p0_out = rot_x @ p0_out
                p1_in = rot_x @ p1_in
                p1_out = rot_x @ p1_out

            v0 = bm.verts.new(matrix @ p0_in)
            v1 = bm.verts.new(matrix @ p0_out)
            v2 = bm.verts.new(matrix @ p1_out)
            v3 = bm.verts.new(matrix @ p1_in)
            
            f = bm.faces.new((v0, v1, v2, v3))
            f.material_index = mat_idx

def add_accordion_tube(bm, radius_outer, radius_inner, length, num_ribs=10, transform=None, axis='Y', mat_idx=0):
    """ Builds a flexible corrugated accordion bellows corridor """
    matrix = transform if transform else Matrix.Identity(4)
    rib_step = length / float(num_ribs * 2)
    
    for i in range(num_ribs * 2):
        y0 = (i / float(num_ribs * 2) - 0.5) * length
        y1 = ((i + 1) / float(num_ribs * 2) - 0.5) * length
        r0 = radius_outer if (i % 2 == 0) else radius_inner
        r1 = radius_inner if (i % 2 == 0) else radius_outer
        
        tr_seg = matrix @ Matrix.Translation((0, (y0 + y1) * 0.5, 0))
        add_cone(bm, r0, r1, abs(y1 - y0), segments=20, transform=tr_seg, axis=axis, mat_idx=mat_idx)

def add_ladder(bm, width, height, rungs=4, transform=None, mat_idx=0):
    matrix = transform if transform else Matrix.Identity(4)
    rail_r = 0.03
    # Side rails
    tr_l = matrix @ Matrix.Translation((-width * 0.5, 0, 0))
    tr_r = matrix @ Matrix.Translation((width * 0.5, 0, 0))
    add_cylinder(bm, rail_r, height, segments=8, transform=tr_l, axis='Z', mat_idx=mat_idx)
    add_cylinder(bm, rail_r, height, segments=8, transform=tr_r, axis='Z', mat_idx=mat_idx)
    
    # Rungs
    step_z = height / float(rungs + 1)
    for i in range(rungs):
        z = (i + 1) * step_z - height * 0.5
        tr_rung = matrix @ Matrix.Translation((0, 0, z))
        add_cylinder(bm, 0.02, width, segments=8, transform=tr_rung, axis='X', mat_idx=mat_idx)

# --- Main Component Builders ---

def build_volcanic_diorama(col, mats):
    """ Builds the volcanic basalt rock diorama plate & glowing molten lava pit """
    bm_rock = bmesh.new()
    bm_lava = bmesh.new()

    # 1. Primary Volcanic Basalt Plate (18m x 22m x 1.2m plate)
    tr_base = Matrix.Translation((0, 0, -0.6))
    add_box(bm_rock, 20.0, 24.0, 1.2, transform=tr_base, mat_idx=0)
    
    # Irregular slab steps and rock formations around terrain edges
    rock_offsets = [
        (-8.5, -9.0, 0.2, 3.5, 4.5, 0.8),
        (8.0, -8.5, 0.1, 4.0, 5.0, 0.7),
        (-9.0, 7.5, 0.3, 4.5, 4.0, 0.9),
        (7.5, 8.5, 0.25, 4.2, 4.8, 0.85),
        (-5.0, -10.5, 0.15, 6.0, 3.0, 0.6),
        (6.0, -10.0, 0.2, 5.5, 3.5, 0.7),
        (-7.0, 10.5, 0.2, 5.0, 3.2, 0.75),
    ]
    for rx, ry, rz, rw, rl, rh in rock_offsets:
        tr_r = Matrix.Translation((rx, ry, rz)) @ Matrix.Rotation(math.radians((rx*17)%30), 4, 'Z')
        add_box(bm_rock, rw, rl, rh, transform=tr_r, mat_idx=0)

    # 2. Diagonal Molten Lava Pit / Crevasse (cutting front-right terrain)
    # Lava surface pool
    tr_lava = Matrix.Translation((5.5, -4.5, -0.15)) @ Matrix.Rotation(math.radians(25), 4, 'Z')
    add_box(bm_lava, 5.5, 16.0, 0.4, transform=tr_lava, mat_idx=0)
    
    # Secondary molten crack near center
    tr_lava2 = Matrix.Translation((-3.5, 3.0, -0.2)) @ Matrix.Rotation(math.radians(-40), 4, 'Z')
    add_box(bm_lava, 3.0, 10.0, 0.35, transform=tr_lava2, mat_idx=0)

    # 3. Glowing molten rings where rear vertical drills penetrate the ground
    drill_glow_pos = [(-2.2, 5.8, 0.02), (2.2, 5.8, 0.02)]
    for gx, gy, gz in drill_glow_pos:
        tr_ring = Matrix.Translation((gx, gy, gz))
        add_cylinder(bm_lava, 1.2, 0.1, segments=20, transform=tr_ring, axis='Z', mat_idx=0)

    # Convert to objects
    mesh_rock = bpy.data.meshes.new("Mesh_VolcanicTerrain")
    bm_rock.to_mesh(mesh_rock)
    bm_rock.free()
    obj_rock = bpy.data.objects.new("Volcanic_Rock_Base", mesh_rock)
    obj_rock.data.materials.append(mats['rock'])
    finalize_object(obj_rock, col, bevel_width=0.06, segments=3)

    mesh_lava = bpy.data.meshes.new("Mesh_MoltenLava")
    bm_lava.to_mesh(mesh_lava)
    bm_lava.free()
    obj_lava = bpy.data.objects.new("Molten_Lava_Pool", mesh_lava)
    obj_lava.data.materials.append(mats['lava'])
    col.objects.link(obj_lava)

def build_front_module(col, mats):
    """ Builds Front Command Cockpit, Mining Nose Array, and Thermal Anchor Legs """
    bm = bmesh.new()
    
    y_front = -5.2
    z_cabin = 2.4
    
    # Mat Indices: 0: Orange, 1: Graphite, 2: Hazard, 3: Steel, 4: Glass, 5: Core Glow
    
    # 1. Command Cabin Hull (Reinforced Industrial Orange #E2671A)
    tr_cabin = Matrix.Translation((0, y_front, z_cabin))
    add_box(bm, 3.4, 4.2, 2.2, transform=tr_cabin, mat_idx=0)
    
    # Slanted Brow Roof Armor
    tr_roof = Matrix.Translation((0, y_front - 0.4, z_cabin + 1.2)) @ Matrix.Rotation(math.radians(-12), 4, 'X')
    add_box(bm, 3.2, 3.4, 0.6, transform=tr_roof, mat_idx=0)
    
    # 2. Cockpit Faceted Windshield (5-Pane Amber Glass #12161A + Glow)
    tr_glass = Matrix.Translation((0, y_front - 2.12, z_cabin + 0.3)) @ Matrix.Rotation(math.radians(22), 4, 'X')
    add_box(bm, 2.8, 0.15, 1.2, transform=tr_glass, mat_idx=4)
    
    # Windshield Frame & Sill
    tr_sill = Matrix.Translation((0, y_front - 2.15, z_cabin - 0.4))
    add_box(bm, 3.0, 0.2, 0.3, transform=tr_sill, mat_idx=1)
    
    # Hazard Stripe Brow Trim
    tr_hazard_brow = Matrix.Translation((0, y_front - 2.13, z_cabin + 0.95))
    add_box(bm, 3.1, 0.18, 0.22, transform=tr_hazard_brow, mat_idx=2)
    
    # Roof Vent & Radiator Cowl
    tr_vent = Matrix.Translation((0, y_front + 0.5, z_cabin + 1.55))
    add_box(bm, 1.6, 1.8, 0.35, transform=tr_vent, mat_idx=1)
    for i in range(5):
        tr_slat = Matrix.Translation((0, y_front + 0.1 + i*0.3, z_cabin + 1.75))
        add_box(bm, 1.4, 0.1, 0.08, transform=tr_slat, mat_idx=1)
        
    # Antenna Spike Mount (Left Roof)
    tr_ant_base = Matrix.Translation((-1.3, y_front - 1.2, z_cabin + 1.5))
    add_cylinder(bm, 0.12, 0.4, segments=12, transform=tr_ant_base, axis='Z', mat_idx=1)
    tr_ant_spike = Matrix.Translation((-1.3, y_front - 1.2, z_cabin + 2.4))
    add_cylinder(bm, 0.03, 1.4, segments=8, transform=tr_ant_spike, axis='Z', mat_idx=3)
    # Red Beacon at top of antenna
    tr_beacon = Matrix.Translation((-1.3, y_front - 1.2, z_cabin + 3.15))
    add_cylinder(bm, 0.07, 0.15, segments=12, transform=tr_beacon, axis='Z', mat_idx=5)
    
    # Side Airlock Door & Ladder (Left & Right)
    for side in [-1, 1]:
        # Door Recess
        tr_door = Matrix.Translation((side * 1.72, y_front + 0.2, z_cabin - 0.1))
        add_box(bm, 0.1, 1.2, 1.6, transform=tr_door, mat_idx=1)
        # Door Sill Hazard Trim
        tr_hsill = Matrix.Translation((side * 1.73, y_front + 0.2, z_cabin - 0.95))
        add_box(bm, 0.08, 1.3, 0.15, transform=tr_hsill, mat_idx=2)
        # 3-Rung Hanging Ladder
        tr_ladder = Matrix.Translation((side * 1.78, y_front + 0.2, z_cabin - 1.6))
        add_ladder(bm, 0.6, 0.9, rungs=3, transform=tr_ladder, mat_idx=3)

    # 3. Mining Nose Array (Mascarón Minero Frontal)
    # Central graphite mount socket
    y_nose = y_front - 2.4
    z_nose = z_cabin - 0.4
    tr_socket = Matrix.Translation((0, y_nose, z_nose))
    add_cylinder(bm, 1.1, 0.9, segments=20, transform=tr_socket, axis='Y', mat_idx=1)
    
    # Heavy side tilt trunnions & pistons
    for side in [-1, 1]:
        tr_trunnion = Matrix.Translation((side * 1.25, y_nose, z_nose))
        add_cylinder(bm, 0.45, 0.4, segments=16, transform=tr_trunnion, axis='X', mat_idx=1)
        tr_piston = Matrix.Translation((side * 1.45, y_nose + 0.6, z_nose - 0.3)) @ Matrix.Rotation(math.radians(-25), 4, 'X')
        add_cylinder(bm, 0.15, 1.2, segments=12, transform=tr_piston, axis='Y', mat_idx=3)

    # 5 Front Mining Barrels / Lasers:
    # 4 Outer Heavy Cylindrical Cutter Barrels (Square layout)
    outer_offsets = [(-0.65, 0.65), (0.65, 0.65), (-0.65, -0.65), (0.65, -0.65)]
    for bx, bz in outer_offsets:
        tr_barrel = Matrix.Translation((bx, y_nose - 0.9, z_nose + bz))
        add_cylinder(bm, 0.26, 1.1, segments=16, transform=tr_barrel, axis='Y', mat_idx=1)
        # Helical drill tip on outer barrels
        tr_tip = Matrix.Translation((bx, y_nose - 1.5, z_nose + bz))
        add_helical_auger(bm, 0.25, 0.05, 0.6, turns=3.0, flutes=2, axis='Y', transform=tr_tip, mat_idx=3)

    # 1 Central Primary Heavy Mining Laser / Optic Core (5th Barrel)
    tr_center_laser = Matrix.Translation((0, y_nose - 0.9, z_nose))
    add_cylinder(bm, 0.38, 1.2, segments=20, transform=tr_center_laser, axis='Y', mat_idx=1)
    # Glowing Optic Lens Core
    tr_laser_lens = Matrix.Translation((0, y_nose - 1.52, z_nose))
    add_cylinder(bm, 0.32, 0.15, segments=20, transform=tr_laser_lens, axis='Y', mat_idx=5)
    
    # 2 Lower Extended Plasma Cutting Barrels
    for side in [-1, 1]:
        tr_lower_gun = Matrix.Translation((side * 0.45, y_nose - 1.2, z_nose - 0.75))
        add_cylinder(bm, 0.12, 1.4, segments=12, transform=tr_lower_gun, axis='Y', mat_idx=3)

    # 4. Front Hydraulic Thermal Anchor Legs (Left & Right)
    for side in [-1, 1]:
        # Upper hip joint attached to cabin frame
        tr_hip = Matrix.Translation((side * 1.8, y_front - 0.8, z_cabin - 0.8))
        add_box(bm, 0.5, 0.8, 0.6, transform=tr_hip, mat_idx=1)
        
        # Angled leg upper strut
        tr_strut = Matrix.Translation((side * 2.5, y_front - 0.9, z_cabin - 1.6)) @ Matrix.Rotation(math.radians(side * 28), 4, 'Y') @ Matrix.Rotation(math.radians(-15), 4, 'X')
        add_box(bm, 0.4, 0.4, 1.4, transform=tr_strut, mat_idx=0)
        
        # Hydraulic piston cylinder
        tr_pist = Matrix.Translation((side * 2.7, y_front - 0.8, z_cabin - 2.2))
        add_cylinder(bm, 0.14, 1.2, segments=12, transform=tr_pist, axis='Z', mat_idx=3)
        
        # Heavy rectangular foot pad resting on basalt rock
        tr_foot = Matrix.Translation((side * 2.8, y_front - 0.8, 0.15))
        add_box(bm, 1.1, 1.4, 0.3, transform=tr_foot, mat_idx=1)

    # Instantiate Front Module Object
    mesh_front = bpy.data.meshes.new("Mesh_FrontModule")
    bm.to_mesh(mesh_front)
    bm.free()
    
    obj_front = bpy.data.objects.new("Front_Command_Module", mesh_front)
    obj_front.data.materials.append(mats['orange'])       # 0
    obj_front.data.materials.append(mats['graphite'])     # 1
    obj_front.data.materials.append(mats['hazard'])       # 2
    obj_front.data.materials.append(mats['steel'])        # 3
    obj_front.data.materials.append(mats['glass'])        # 4
    obj_front.data.materials.append(mats['core_glow'])    # 5
    
    finalize_object(obj_front, col, bevel_width=0.04, segments=3)

def build_middle_module(col, mats):
    """ Builds Bellows Corridors, Central Hub, Side Service Pods, and Vertical Support Legs """
    bm = bmesh.new()
    
    # 1. Front Accordion Bellows Corridor (connecting Front & Middle)
    tr_bellows1 = Matrix.Translation((0, -2.5, 2.2))
    add_accordion_tube(bm, radius_outer=1.25, radius_inner=1.05, length=1.8, num_ribs=9, transform=tr_bellows1, axis='Y', mat_idx=4)
    
    # 2. Central Service Hub (Graphite & Orange Frame)
    y_hub = 0.0
    z_hub = 2.3
    tr_hub = Matrix.Translation((0, y_hub, z_hub))
    add_box(bm, 3.2, 3.2, 2.1, transform=tr_hub, mat_idx=1)
    
    # Hub Top Hatch & Status Panel
    tr_hatch = Matrix.Translation((0, y_hub, z_hub + 1.1))
    add_box(bm, 1.8, 1.8, 0.15, transform=tr_hatch, mat_idx=0)
    tr_hatch_glow = Matrix.Translation((0, y_hub, z_hub + 1.2))
    add_box(bm, 0.8, 0.8, 0.08, transform=tr_hatch_glow, mat_idx=5)
    
    # 3. Rear Accordion Bellows Corridor (connecting Middle & Rear)
    tr_bellows2 = Matrix.Translation((0, 2.5, 2.3))
    add_accordion_tube(bm, radius_outer=1.3, radius_inner=1.1, length=1.8, num_ribs=9, transform=tr_bellows2, axis='Y', mat_idx=4)

    # 4. Left & Right Side Service Wings / Pods
    for side in [-1, 1]:
        # Lateral Extension Beams
        tr_beam = Matrix.Translation((side * 2.4, y_hub, z_hub))
        add_box(bm, 1.8, 1.2, 0.8, transform=tr_beam, mat_idx=1)
        
        # Side Service Pod Hull (Orange & Graphite)
        x_pod = side * 4.2
        tr_pod = Matrix.Translation((x_pod, y_hub, z_hub))
        add_box(bm, 2.0, 3.6, 2.2, transform=tr_pod, mat_idx=0)
        
        # Front Airlock Door on Side Pod
        tr_pod_door = Matrix.Translation((x_pod, y_hub - 1.82, z_hub - 0.1))
        add_box(bm, 1.2, 0.1, 1.6, transform=tr_pod_door, mat_idx=1)
        # Door Sill Hazard Trim
        tr_pod_hsill = Matrix.Translation((x_pod, y_hub - 1.83, z_hub - 0.95))
        add_box(bm, 1.3, 0.08, 0.15, transform=tr_pod_hsill, mat_idx=2)
        # 3-Rung Hanging Ladder under Front Pod Door
        tr_pod_ladder = Matrix.Translation((x_pod, y_hub - 1.88, z_hub - 1.6))
        add_ladder(bm, 0.6, 0.9, rungs=3, transform=tr_pod_ladder, mat_idx=3)
        
        # Outer Louvered Cooling Grilles
        tr_grille = Matrix.Translation((x_pod + side * 1.02, y_hub, z_hub + 0.1))
        add_box(bm, 0.08, 2.2, 1.2, transform=tr_grille, mat_idx=1)
        
        # 2 Vertical Hydraulic Support Legs per Side Pod (4 Legs Total)
        for leg_y in [-1.1, 1.1]:
            # Upper Leg Socket
            tr_sock = Matrix.Translation((x_pod, y_hub + leg_y, z_hub - 1.2))
            add_box(bm, 0.6, 0.6, 0.4, transform=tr_sock, mat_idx=1)
            # Vertical Hydraulic Post
            tr_post = Matrix.Translation((x_pod, y_hub + leg_y, z_hub - 2.1))
            add_cylinder(bm, 0.16, 1.5, segments=12, transform=tr_post, axis='Z', mat_idx=3)
            # Wide Rectangular Foot Pad resting on basalt rock
            tr_pod_foot = Matrix.Translation((x_pod, y_hub + leg_y, 0.15))
            add_box(bm, 1.2, 1.2, 0.25, transform=tr_pod_foot, mat_idx=1)

    # Instantiate Middle Module Object
    mesh_mid = bpy.data.meshes.new("Mesh_MiddleModule")
    bm.to_mesh(mesh_mid)
    bm.free()
    
    obj_mid = bpy.data.objects.new("Middle_Service_Module", mesh_mid)
    obj_mid.data.materials.append(mats['orange'])       # 0
    obj_mid.data.materials.append(mats['graphite'])     # 1
    obj_mid.data.materials.append(mats['hazard'])       # 2
    obj_mid.data.materials.append(mats['steel'])        # 3
    obj_mid.data.materials.append(mats['rubber'])       # 4
    obj_mid.data.materials.append(mats['core_glow'])    # 5
    
    finalize_object(obj_mid, col, bevel_width=0.04, segments=3)

def build_rear_module(col, mats):
    """ Builds Rear Geothermal Generator, 2 Exhaust Chimneys, 3 Vertical Core Lights, 2 Horizontal & 2 Vertical Drills """
    bm = bmesh.new()
    
    y_rear = 5.6
    z_rear = 2.6
    
    # Mat Indices: 0: Graphite, 1: Orange, 2: Core Glow, 3: Exhaust Glow, 4: Steel, 5: Hazard
    
    # 1. Main Generator Refractory Armor Chassis (Graphite #2B2E33)
    tr_chassis = Matrix.Translation((0, y_rear, z_rear))
    add_box(bm, 3.8, 4.6, 2.6, transform=tr_chassis, mat_idx=0)
    
    # Structural Orange Ribbing & Side Cowls
    tr_cowl_l = Matrix.Translation((-2.0, y_rear, z_rear))
    add_box(bm, 0.4, 4.2, 2.2, transform=tr_cowl_l, mat_idx=1)
    tr_cowl_r = Matrix.Translation((2.0, y_rear, z_rear))
    add_box(bm, 0.4, 4.2, 2.2, transform=tr_cowl_r, mat_idx=1)
    
    # Side Radiator Heat Dissipation Louvers
    for side in [-1, 1]:
        tr_rad = Matrix.Translation((side * 2.22, y_rear, z_rear))
        add_box(bm, 0.08, 3.0, 1.4, transform=tr_rad, mat_idx=0)
        # Inner Glowing Radiator Backing
        tr_rad_glow = Matrix.Translation((side * 2.18, y_rear, z_rear))
        add_box(bm, 0.04, 2.8, 1.2, transform=tr_rad_glow, mat_idx=3)

    # 2. Top Geothermal Exhaust Chimneys (2 Smokestacks)
    for chim_x in [-1.0, 1.0]:
        tr_chim_base = Matrix.Translation((chim_x, y_rear - 0.8, z_rear + 1.4))
        add_cylinder(bm, 0.45, 0.3, segments=16, transform=tr_chim_base, axis='Z', mat_idx=0)
        
        tr_chim_stack = Matrix.Translation((chim_x, y_rear - 0.8, z_rear + 2.1))
        add_cylinder(bm, 0.35, 1.2, segments=16, transform=tr_chim_stack, axis='Z', mat_idx=0)
        
        # Chimney Heat Glow Ring Inside Nozzle
        tr_chim_glow = Matrix.Translation((chim_x, y_rear - 0.8, z_rear + 2.72))
        add_cylinder(bm, 0.28, 0.08, segments=16, transform=tr_chim_glow, axis='Z', mat_idx=3)

    # 3. Rear 3 Vertical Incandescent Core Lights (3 Núcleos Traseros #FFAA00, Strength 25.0)
    # Aligned vertically down rear spine
    core_z_positions = [z_rear + 0.7, z_rear, z_rear - 0.7]
    for cz in core_z_positions:
        # Concentric Graphite Bezel Ring
        tr_bezel = Matrix.Translation((0, y_rear + 2.32, cz))
        add_cylinder(bm, 0.55, 0.12, segments=24, transform=tr_bezel, axis='Y', mat_idx=0)
        # Glowing Reactor Lens Core
        tr_core = Matrix.Translation((0, y_rear + 2.38, cz))
        add_cylinder(bm, 0.42, 0.1, segments=24, transform=tr_core, axis='Y', mat_idx=2)

    # Flanking Generator Housings (Left & Right of Rear Core)
    for side in [-1, 1]:
        tr_gen_housing = Matrix.Translation((side * 1.3, y_rear + 2.25, z_rear))
        add_cylinder(bm, 0.45, 0.6, segments=16, transform=tr_gen_housing, axis='Y', mat_idx=0)

    # 4. Top Dual Horizontal Auger Drills (Twin Heavy Conical Tunneling Drills)
    for drill_x in [-1.1, 1.1]:
        tr_hdrill_mount = Matrix.Translation((drill_x, y_rear + 1.2, z_rear + 1.5))
        add_box(bm, 0.5, 0.8, 0.5, transform=tr_hdrill_mount, mat_idx=0)
        
        tr_hdrill = Matrix.Translation((drill_x, y_rear + 2.8, z_rear + 1.5))
        add_helical_auger(bm, radius_base=0.45, radius_tip=0.06, length=2.2, turns=4.5, flutes=2, axis='Y', transform=tr_hdrill, mat_idx=4)

    # 5. Bottom Twin Vertical Ground Penetrating Auger Drills
    for vdrill_x in [-2.2, 2.2]:
        # Heavy Telescoping Upper Shaft
        tr_vshaft = Matrix.Translation((vdrill_x, y_rear + 0.2, z_rear - 1.8))
        add_cylinder(bm, 0.35, 1.2, segments=16, transform=tr_vshaft, axis='Z', mat_idx=0)
        
        # Helical Drill Shaft plunging deep into basalt rock diorama
        tr_vdrill = Matrix.Translation((vdrill_x, y_rear + 0.2, z_rear - 3.1))
        add_helical_auger(bm, radius_base=0.48, radius_tip=0.08, length=2.4, turns=5.0, flutes=2, axis='Z', transform=tr_vdrill, mat_idx=4)

    # Instantiate Rear Module Object
    mesh_rear = bpy.data.meshes.new("Mesh_RearModule")
    bm.to_mesh(mesh_rear)
    bm.free()
    
    obj_rear = bpy.data.objects.new("Rear_Geothermal_Module", mesh_rear)
    obj_rear.data.materials.append(mats['graphite'])       # 0
    obj_rear.data.materials.append(mats['orange'])         # 1
    obj_rear.data.materials.append(mats['core_glow'])      # 2
    obj_rear.data.materials.append(mats['exhaust_glow'])   # 3
    obj_rear.data.materials.append(mats['steel'])          # 4
    obj_rear.data.materials.append(mats['hazard'])         # 5
    
    finalize_object(obj_rear, col, bevel_width=0.04, segments=3)

def add_signal_beacons(col, mats):
    """ Adds Red Signal Beacon Lights (#FF001C, Strength 12.0) on key vertices & antennas """
    bm = bmesh.new()
    
    beacon_locations = [
        # Top Rear Corners
        (-1.8, 7.8, 4.0),
        (1.8, 7.8, 4.0),
        # Side Wing Outer Tips
        (-5.3, 0.0, 3.5),
        (5.3, 0.0, 3.5),
        # Mining Nose Frame Corners
        (-1.7, -7.5, 2.0),
        (1.7, -7.5, 2.0),
    ]
    
    for bx, by, bz in beacon_locations:
        tr_bbase = Matrix.Translation((bx, by, bz))
        add_cylinder(bm, 0.08, 0.15, segments=12, transform=tr_bbase, axis='Z', mat_idx=0)
        tr_bglow = Matrix.Translation((bx, by, bz + 0.12))
        add_cylinder(bm, 0.06, 0.12, segments=12, transform=tr_bglow, axis='Z', mat_idx=1)
        
    mesh_beacons = bpy.data.meshes.new("Mesh_SignalBeacons")
    bm.to_mesh(mesh_beacons)
    bm.free()
    
    obj_beacons = bpy.data.objects.new("Signal_Beacons", mesh_beacons)
    obj_beacons.data.materials.append(mats['graphite'])  # 0
    obj_beacons.data.materials.append(mats['beacon'])    # 1
    finalize_object(obj_beacons, col, bevel_width=0.02, segments=2)

def build_volcanic_station(col, mats):
    """ Assembles the complete Volcanic Station Character asset """
    build_volcanic_diorama(col, mats)
    build_front_module(col, mats)
    build_middle_module(col, mats)
    build_rear_module(col, mats)
    add_signal_beacons(col, mats)

# --- Studio Lighting & Camera Setup ---

def setup_studio_lighting(col):
    # 1. Warm Key Light (Front-Upper Right)
    key_data = bpy.data.lights.new(name="Key_Light", type='AREA')
    key_data.energy = 9500
    key_data.size = 20.0
    key_data.color = (1.0, 0.94, 0.86)
    key_obj = bpy.data.objects.new(name="Key_Light", object_data=key_data)
    key_obj.location = Vector((22.0, -28.0, 18.0))
    key_obj.rotation_euler = (math.radians(52), math.radians(12), math.radians(-32))
    col.objects.link(key_obj)

    # 2. Cool Fill Light (Front Left)
    fill_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_data.energy = 5000
    fill_data.size = 25.0
    fill_data.color = (0.55, 0.72, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    fill_obj.location = Vector((-22.0, -20.0, 10.0))
    fill_obj.rotation_euler = (math.radians(38), math.radians(-38), math.radians(115))
    col.objects.link(fill_obj)

    # 3. Volcanic Molten Lava Rim / Ground Underglow Light
    lava_light_data = bpy.data.lights.new(name="Lava_Underglow_Light", type='AREA')
    lava_light_data.energy = 7500
    lava_light_data.size = 18.0
    lava_light_data.color = (1.0, 0.35, 0.05)
    lava_light_obj = bpy.data.objects.new(name="Lava_Underglow_Light", object_data=lava_light_data)
    lava_light_obj.location = Vector((10.0, -6.0, 0.5))
    lava_light_obj.rotation_euler = (math.radians(-75), math.radians(25), math.radians(-45))
    col.objects.link(lava_light_obj)

    # 4. Rear Geothermal Core & Chimney Highlight Light
    rear_light_data = bpy.data.lights.new(name="Rear_Core_Light", type='AREA')
    rear_light_data.energy = 6000
    rear_light_data.size = 14.0
    rear_light_data.color = (1.0, 0.75, 0.4)
    rear_light_obj = bpy.data.objects.new(name="Rear_Core_Light", object_data=rear_light_data)
    rear_light_obj.location = Vector((-10.0, 24.0, 12.0))
    rear_light_obj.rotation_euler = (math.radians(-130), math.radians(-15), math.radians(15))
    col.objects.link(rear_light_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 38
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)

    # EXACT CAMERA POSITION SPECIFIED IN REQUIREMENTS:
    # 3/4 isometric camera at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    direction = target - cam_obj.location
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj

def setup_compositor(scene):
    group = bpy.data.node_groups.new('CompositorTree', type='CompositorNodeTree')
    scene.compositing_node_group = group
    nodes = group.nodes
    links = group.links

    rlayers = nodes.new('CompositorNodeRLayers')
    glare = nodes.new('CompositorNodeGlare')
    if 'Type' in glare.inputs:
        glare.inputs['Type'].default_value = 'Bloom'
    if 'Threshold' in glare.inputs:
        glare.inputs['Threshold'].default_value = 1.0
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 0.6
    if 'Quality' in glare.inputs:
        glare.inputs['Quality'].default_value = 'High'

    n_out = nodes.new('NodeGroupOutput')
    group.interface.new_socket(name='Image', in_out='OUTPUT', socket_type='NodeSocketColor')

    links.new(rlayers.outputs['Image'], glare.inputs['Image'])
    links.new(glare.outputs['Image'], n_out.inputs['Image'])

def render_preview(output_png):
    scene = bpy.context.scene
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.filepath = output_png
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    setup_compositor(scene)

    print(f"Rendering preview PNG to: {output_png}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

def export_glb(output_glb):
    print(f"Exporting GLB model to: {output_glb}")
    bpy.ops.export_scene.gltf(
        filepath=output_glb,
        export_format='GLB',
        export_apply=True,
        export_materials='EXPORT'
    )
    print("GLB export complete!")

def main():
    print("=== Building Volcanic Station Character (Asset 05) ===")
    col = clean_scene()
    mats = create_materials()
    build_volcanic_station(col, mats)
    setup_studio_lighting(col)
    setup_camera(col)

    preview_path = r"E:\naves mmo\blender\volcanic_station_character_preview.png"
    glb_path = r"E:\naves mmo\client\assets\volcanic_station_character.glb"

    render_preview(preview_path)
    export_glb(glb_path)
    print("=== Volcanic Station Character asset creation completed successfully! ===")

if __name__ == "__main__":
    main()
