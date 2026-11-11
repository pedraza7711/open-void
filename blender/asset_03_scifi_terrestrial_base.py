import bpy
import bmesh
import math
from mathutils import Vector, Euler, Matrix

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
    bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel_mod.width = width
    bevel_mod.segments = segments
    bevel_mod.limit_method = 'ANGLE'
    bevel_mod.angle_limit = math.radians(30)
    bevel_mod.harden_normals = True
    
    wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn_mod.keep_sharp = True

def add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.2, roughness=0.35, min_rough=0.2, max_rough=0.6):
    base_color = srgb_to_linear(base_color_hex)
    bsdf.inputs['Base Color'].default_value = base_color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    # 1. Bevel-based Edge Wear & Silver Metallic Highlights
    geom = nodes.new('ShaderNodeNewGeometry')
    bevel = nodes.new('ShaderNodeBevel')
    bevel.inputs['Radius'].default_value = 0.035
    
    dot = nodes.new('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    links.new(geom.outputs['Normal'], dot.inputs[0])
    links.new(bevel.outputs['Normal'], dot.inputs[1])
    
    sub = nodes.new('ShaderNodeMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[0].default_value = 1.0
    links.new(dot.outputs['Value'], sub.inputs[1])
    
    wear_noise = nodes.new('ShaderNodeTexNoise')
    wear_noise.inputs['Scale'].default_value = 45.0
    
    mult = nodes.new('ShaderNodeMath')
    mult.operation = 'MULTIPLY'
    links.new(sub.outputs['Value'], mult.inputs[0])
    links.new(wear_noise.outputs['Fac'], mult.inputs[1])
    
    wear_ramp = nodes.new('ShaderNodeValToRGB')
    wear_ramp.color_ramp.elements[0].position = 0.01
    wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    wear_ramp.color_ramp.elements[1].position = 0.055
    wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(mult.outputs['Value'], wear_ramp.inputs['Fac'])
    
    mix_col = nodes.new('ShaderNodeMix')
    mix_col.data_type = 'RGBA'
    links.new(wear_ramp.outputs['Color'], mix_col.inputs['Factor'])
    mix_col.inputs[6].default_value = base_color
    mix_col.inputs[7].default_value = (0.75, 0.78, 0.82, 1.0) # Worn metal silver edge
    links.new(mix_col.outputs[2], bsdf.inputs['Base Color'])

    # 2. Surface Roughness Noise Variation
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    
    rough_noise = nodes.new('ShaderNodeTexNoise')
    rough_noise.inputs['Scale'].default_value = 25.0
    rough_noise.inputs['Detail'].default_value = 5.0
    links.new(mapping.outputs['Vector'], rough_noise.inputs['Vector'])
    
    rough_ramp = nodes.new('ShaderNodeValToRGB')
    rough_ramp.color_ramp.elements[0].position = 0.0
    rough_ramp.color_ramp.elements[0].color = (min_rough, min_rough, min_rough, 1.0)
    rough_ramp.color_ramp.elements[1].position = 1.0
    rough_ramp.color_ramp.elements[1].color = (max_rough, max_rough, max_rough, 1.0)
    links.new(rough_noise.outputs['Fac'], rough_ramp.inputs['Fac'])
    links.new(rough_ramp.outputs['Color'], bsdf.inputs['Roughness'])

    # 3. Micro-Panel Noise Bump
    bump_node = nodes.new('ShaderNodeBump')
    bump_node.inputs['Strength'].default_value = 0.12
    bump_node.inputs['Distance'].default_value = 0.01
    
    panel_noise = nodes.new('ShaderNodeTexNoise')
    panel_noise.inputs['Scale'].default_value = 35.0
    panel_noise.inputs['Detail'].default_value = 4.0
    links.new(mapping.outputs['Vector'], panel_noise.inputs['Vector'])
    links.new(panel_noise.outputs['Fac'], bump_node.inputs['Height'])
    links.new(bump_node.outputs['Normal'], bsdf.inputs['Normal'])

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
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
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#F5A623") # Industrial Hazard Yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#1A1A1A") # Dark Charcoal Black
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    
    bsdf.inputs['Metallic'].default_value = 0.1
    bsdf.inputs['Roughness'].default_value = 0.35
    return mat

def create_materials():
    mats = {}
    
    # 1. Industrial Orange (#E65C00)
    mat_orange = bpy.data.materials.new(name="Mat_Industrial_Orange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex="#E65C00", metallic=0.2, roughness=0.32)
    mats['orange'] = mat_orange

    # 2. Charcoal Chassis (#2B2D31)
    mat_charcoal = bpy.data.materials.new(name="Mat_Charcoal_Chassis")
    mat_charcoal.use_nodes = True
    nodes = mat_charcoal.node_tree.nodes
    links = mat_charcoal.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex="#2B2D31", metallic=0.85, roughness=0.28)
    mats['charcoal'] = mat_charcoal

    # 3. Concrete Pillar with Mud Staining (#686C66 / Mud #3F382E)
    mat_pillar = bpy.data.materials.new(name="Mat_Pillar_Concrete")
    mat_pillar.use_nodes = True
    nodes = mat_pillar.node_tree.nodes
    links = mat_pillar.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#686C66")
    bsdf.inputs['Metallic'].default_value = 0.2
    bsdf.inputs['Roughness'].default_value = 0.65
    
    # Mud Gradient at bottom Z
    tex_coord = nodes.new('ShaderNodeTexCoord')
    separate_xyz = nodes.new('ShaderNodeSeparateXYZ')
    links.new(tex_coord.outputs['Object'], separate_xyz.inputs['Vector'])
    
    mud_ramp = nodes.new('ShaderNodeValToRGB')
    mud_ramp.color_ramp.elements[0].position = -0.5
    mud_ramp.color_ramp.elements[0].color = srgb_to_linear("#3F382E") # Muddy algae dark brown
    mud_ramp.color_ramp.elements[1].position = 0.4
    mud_ramp.color_ramp.elements[1].color = srgb_to_linear("#686C66") # Weathered concrete
    links.new(separate_xyz.outputs['Z'], mud_ramp.inputs['Fac'])
    links.new(mud_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    mats['pillar'] = mat_pillar

    # 4. Swamp Water (#2A3B28)
    mat_water = bpy.data.materials.new(name="Mat_Swamp_Water")
    mat_water.use_nodes = True
    bsdf = mat_water.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#2A3B28")
    bsdf.inputs['Metallic'].default_value = 0.05
    bsdf.inputs['Roughness'].default_value = 0.12
    mats['water'] = mat_water

    # 5. Wooden Pier Planks (#5C4A3E)
    mat_wood = bpy.data.materials.new(name="Mat_Wooden_Dock")
    mat_wood.use_nodes = True
    bsdf = mat_wood.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#5C4A3E")
    bsdf.inputs['Metallic'].default_value = 0.0
    bsdf.inputs['Roughness'].default_value = 0.78
    mats['wood'] = mat_wood

    # 6. Steel Grates & Stairs (#5A6068)
    mat_steel = bpy.data.materials.new(name="Mat_Steel_Grates")
    mat_steel.use_nodes = True
    bsdf = mat_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#5A6068")
    bsdf.inputs['Metallic'].default_value = 0.9
    bsdf.inputs['Roughness'].default_value = 0.22
    mats['steel'] = mat_steel

    # 7. Purple Reactor Core (#9D00FF, Strength 12.0)
    mat_purple = bpy.data.materials.new(name="Mat_Purple_Reactor")
    mat_purple.use_nodes = True
    bsdf = mat_purple.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#9D00FF")
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#9D00FF")
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 12.0
    mats['purple_reactor'] = mat_purple

    # 8. Hazard Stripes
    mats['hazard'] = create_hazard_stripe_material("Mat_Hazard_Stripes")

    # 9. Cyan LED Nodes (#00F0FF, Strength 10.0)
    mat_cyan = bpy.data.materials.new(name="Mat_Cyan_LED")
    mat_cyan.use_nodes = True
    bsdf = mat_cyan.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#00F0FF")
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#00F0FF")
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 10.0
    mats['cyan_led'] = mat_cyan

    # 10. Yellow LED Nodes (#FFB700, Strength 8.0)
    mat_yellow = bpy.data.materials.new(name="Mat_Yellow_LED")
    mat_yellow.use_nodes = True
    bsdf = mat_yellow.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#FFB700")
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#FFB700")
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 8.0
    mats['yellow_led'] = mat_yellow

    # 11. Fan Blades (#191B1F)
    mat_fan = bpy.data.materials.new(name="Mat_Cooling_Fans")
    mat_fan.use_nodes = True
    bsdf = mat_fan.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#191B1F")
    bsdf.inputs['Metallic'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.35
    mats['fan'] = mat_fan

    return mats

# ==============================================================================
# GEOMETRY CREATION HELPERS
# ==============================================================================

def add_box(col, name, size=(1,1,1), loc=(0,0,0), rot=(0,0,0), mat=None, bevel=True, bevel_w=0.04):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    scale_mat = Matrix.Scale(size[0], 4, (1,0,0)) @ Matrix.Scale(size[1], 4, (0,1,0)) @ Matrix.Scale(size[2], 4, (0,0,1))
    bm.transform(scale_mat)
    bm.to_mesh(mesh)
    bm.free()
    
    mesh.shade_smooth()
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot)
    
    if mat:
        obj.data.materials.append(mat)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=bevel_w)
    return obj

def add_cylinder(col, name, radius=1.0, depth=2.0, sides=16, loc=(0,0,0), rot=(0,0,0), mat=None, bevel=False):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, radius1=radius, radius2=radius, depth=depth, segments=sides)
    bm.to_mesh(mesh)
    bm.free()
    
    mesh.shade_smooth()
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot)
    
    if mat:
        obj.data.materials.append(mat)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=0.03)
    return obj

def add_octagonal_module(col, name, width=10.0, depth=10.0, height=3.2, chamfer=2.2, loc=(0,0,0), rot=(0,0,0), mat=None):
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    
    w2, d2, h2 = width / 2.0, depth / 2.0, height / 2.0
    c = chamfer
    
    # 8 points around rectangle with chamfered corners
    verts_2d = [
        (-w2 + c, -d2), (w2 - c, -d2),
        (w2, -d2 + c),  (w2, d2 - c),
        (w2 - c, d2),   (-w2 + c, d2),
        (-w2, d2 - c),  (-w2, -d2 + c)
    ]
    
    bm = bmesh.new()
    bottom_verts = [bm.verts.new((x, y, -h2)) for x, y in verts_2d]
    top_verts = [bm.verts.new((x, y, h2)) for x, y in verts_2d]
    
    bm.faces.new(bottom_verts)
    bm.faces.new(reversed(top_verts))
    
    n = len(verts_2d)
    for i in range(n):
        i_next = (i + 1) % n
        bm.faces.new([bottom_verts[i], bottom_verts[i_next], top_verts[i_next], top_verts[i]])
        
    bm.to_mesh(mesh)
    bm.free()
    
    mesh.shade_smooth()
    obj.location = Vector(loc)
    obj.rotation_euler = Euler(rot)
    
    if mat:
        obj.data.materials.append(mat)
    apply_bevel_and_weighted_normals(obj, width=0.04, segments=3)
    return obj

# ==============================================================================
# MAIN ASSET BUILDING FUNCTION
# ==============================================================================

def build_scifi_terrestrial_base(col, mats):
    print("Building Sci-Fi Terrestrial Base (Asset 03)...")

    # --------------------------------------------------------------------------
    # 1. DIORAMA BASE & ENVIRONMENT (Swamp Water & Mud Terrain)
    # --------------------------------------------------------------------------
    add_box(col, "Swamp_Water_Slab", size=(28.0, 28.0, 0.8), loc=(0, 0, -3.6), mat=mats['water'], bevel=False)
    add_box(col, "Mud_Terrain_Bottom", size=(30.0, 30.0, 1.0), loc=(0, 0, -4.4), mat=mats['pillar'], bevel=False)
    
    # Swamp cattails & reeds around water edge
    for i in range(16):
        angle = (i / 16.0) * math.tau
        rx = math.cos(angle) * 12.5 + ((i % 3) - 1) * 0.5
        ry = math.sin(angle) * 12.5 + ((i % 2) - 0.5) * 0.5
        add_cylinder(col, f"Swamp_Reed_{i}", radius=0.04, depth=1.8, sides=6, loc=(rx, ry, -3.0), mat=mats['pillar'])

    # --------------------------------------------------------------------------
    # 2. SUBSTRUCTURE: 4 MASSIVE CORNER SUPPORT PILLARS
    # --------------------------------------------------------------------------
    pillar_coords = [(-7.5, -7.5), (7.5, -7.5), (7.5, 7.5), (-7.5, 7.5)]
    
    for idx, (px, py) in enumerate(pillar_coords):
        p_prefix = f"Pillar_{idx+1}"
        
        # Flared Footing in water
        add_box(col, f"{p_prefix}_Footing", size=(3.2, 3.2, 1.2), loc=(px, py, -3.2), mat=mats['pillar'], bevel_w=0.06)
        
        # Main Rectangular Column Body (Elevation -2.6 to +2.4m, height = 5.0m)
        add_box(col, f"{p_prefix}_Main_Column", size=(2.4, 2.4, 5.0), loc=(px, py, -0.1), mat=mats['pillar'], bevel_w=0.05)
        
        # Canted Top Cap (Supporting deck frame)
        add_box(col, f"{p_prefix}_Top_Cap", size=(3.0, 3.0, 0.8), loc=(px, py, 2.4), mat=mats['charcoal'], bevel_w=0.04)
        
        # Exposed Steel Lattice Truss Insets inside Pillars
        for side in range(4):
            rot_z = side * (math.pi / 2.0)
            offset_x = math.cos(rot_z) * 1.21
            offset_y = math.sin(rot_z) * 1.21
            
            # Recessed truss panel
            add_box(col, f"{p_prefix}_Truss_Panel_{side}", size=(1.2, 0.08, 3.8), 
                    loc=(px + offset_x, py + offset_y, -0.1), rot=(0, 0, rot_z), mat=mats['charcoal'], bevel=False)
            
            # Diagonal steel reinforcement bars inside recess
            add_box(col, f"{p_prefix}_Truss_Diag1_{side}", size=(0.06, 0.06, 4.0), 
                    loc=(px + offset_x, py + offset_y, -0.1), rot=(0, math.radians(25), rot_z), mat=mats['steel'], bevel=False)
            add_box(col, f"{p_prefix}_Truss_Diag2_{side}", size=(0.06, 0.06, 4.0), 
                    loc=(px + offset_x, py + offset_y, -0.1), rot=(0, math.radians(-25), rot_z), mat=mats['steel'], bevel=False)
                    
        # Maintenance Ladder on side of pillar
        ladder_x = px + (1.28 if px > 0 else -1.28)
        for step in range(10):
            sz = -2.5 + step * 0.48
            add_box(col, f"{p_prefix}_Ladder_Step_{step}", size=(0.08, 0.6, 0.04), loc=(ladder_x, py, sz), mat=mats['steel'], bevel=False)

    # --------------------------------------------------------------------------
    # 3. SUPERSTRUCTURE: MAIN OCTAGONAL HABITAT & FRAME
    # --------------------------------------------------------------------------
    # Underbelly Heavy Support Girders (Structural Cross Frame)
    add_box(col, "Frame_Girder_X", size=(17.0, 2.2, 0.9), loc=(0, 0, 2.35), mat=mats['charcoal'], bevel_w=0.05)
    add_box(col, "Frame_Girder_Y", size=(2.2, 17.0, 0.9), loc=(0, 0, 2.35), mat=mats['charcoal'], bevel_w=0.05)
    
    # Main Octagonal Hull Module (Industrial Orange #E65C00)
    main_hull = add_octagonal_module(col, "Main_Hab_Octagon_Hull", width=11.6, depth=11.6, height=3.2, chamfer=2.8, loc=(0, 0, 4.4), mat=mats['orange'])
    
    # Roof Chamfered Top Structure / Armor Deck
    add_octagonal_module(col, "Roof_Armor_Deck", width=10.2, depth=10.2, height=0.6, chamfer=2.4, loc=(0, 0, 6.3), mat=mats['charcoal'])
    
    # Ventilation Grates & Structural Ribs on Roof
    for r in range(4):
        rot_r = r * (math.pi / 2.0)
        rx = math.cos(rot_r) * 3.2
        ry = math.sin(rot_r) * 3.2
        add_box(col, f"Roof_Grate_{r}", size=(2.8, 1.4, 0.12), loc=(rx, ry, 6.65), rot=(0, 0, rot_r), mat=mats['steel'], bevel=False)

    # Perimeter Wall Recessed Armor Panels & Cutline Detailing
    for side in range(8):
        angle = side * (math.pi / 4.0)
        px = math.cos(angle) * 5.7
        py = math.sin(angle) * 5.7
        add_box(col, f"Wall_Armor_Plate_{side}", size=(2.2, 0.15, 2.0), loc=(px, py, 4.4), rot=(0, 0, angle + math.pi/2), mat=mats['orange'], bevel_w=0.03)

    # --------------------------------------------------------------------------
    # 4. FRONT BALCONY, AIRLOCK & GANGWAY STAIRCASE TO FLOATING WOODEN DOCK
    # --------------------------------------------------------------------------
    # Front Airlock Door Frame (Y = -5.8)
    add_box(col, "Front_Airlock_Frame", size=(2.4, 0.4, 2.2), loc=(0, -5.8, 4.0), mat=mats['charcoal'], bevel_w=0.04)
    add_box(col, "Front_Airlock_Door", size=(1.8, 0.1, 1.9), loc=(0, -5.82, 3.9), mat=mats['steel'], bevel=False)
    
    # Cyan LED Indicator frame surrounding door
    add_box(col, "Cyan_LED_Door_Top", size=(2.0, 0.12, 0.1), loc=(0, -5.9, 5.05), mat=mats['cyan_led'], bevel=False)
    add_box(col, "Cyan_LED_Door_Left", size=(0.1, 0.12, 2.0), loc=(-1.0, -5.9, 4.0), mat=mats['cyan_led'], bevel=False)
    add_box(col, "Cyan_LED_Door_Right", size=(0.1, 0.12, 2.0), loc=(1.0, -5.9, 4.0), mat=mats['cyan_led'], bevel=False)
    
    # Front Balcony Deck (Z = 2.8, extending forward)
    add_box(col, "Front_Balcony_Floor", size=(6.0, 2.6, 0.25), loc=(0, -7.0, 2.8), mat=mats['steel'], bevel_w=0.03)
    
    # Balcony Steel Handrails
    add_box(col, "Balcony_Rail_Front", size=(6.0, 0.08, 0.9), loc=(0, -8.25, 3.35), mat=mats['steel'], bevel=False)
    add_box(col, "Balcony_Rail_Left", size=(0.08, 2.5, 0.9), loc=(-2.95, -7.0, 3.35), mat=mats['steel'], bevel=False)
    add_box(col, "Balcony_Rail_Right", size=(0.08, 2.5, 0.9), loc=(2.95, -7.0, 3.35), mat=mats['steel'], bevel=False)
    
    # Angled Gangway Metal Staircase descending to dock (Z = 2.8 down to Z = -3.0)
    add_box(col, "Stair_Stringer_Left", size=(0.1, 7.0, 0.25), loc=(-1.4, -10.5, -0.1), rot=(math.radians(38), 0, 0), mat=mats['steel'], bevel=False)
    add_box(col, "Stair_Stringer_Right", size=(0.1, 7.0, 0.25), loc=(1.4, -10.5, -0.1), rot=(math.radians(38), 0, 0), mat=mats['steel'], bevel=False)
    
    for step in range(12):
        sy = -8.2 - step * 0.45
        sz = 2.6 - step * 0.46
        add_box(col, f"Stair_Tread_{step}", size=(2.6, 0.35, 0.08), loc=(0, sy, sz), mat=mats['steel'], bevel=False)

    # Floating Wooden Pier / Dock (#5C4A3E) at Z = -3.0
    add_box(col, "Pier_Subframe", size=(5.2, 5.0, 0.2), loc=(0, -13.0, -3.15), mat=mats['charcoal'], bevel=False)
    
    # Individual Wooden Planks
    for p in range(14):
        py = -10.6 - p * 0.34
        add_box(col, f"Pier_Plank_{p}", size=(4.8, 0.30, 0.08), loc=(0, py, -3.0), mat=mats['wood'], bevel_w=0.01)
        
    # Floating Pontoon Cylinders under dock
    add_cylinder(col, "Pontoon_Float_Left", radius=0.45, depth=4.8, sides=12, loc=(-1.8, -13.0, -3.45), rot=(math.pi/2, 0, 0), mat=mats['charcoal'])
    add_cylinder(col, "Pontoon_Float_Right", radius=0.45, depth=4.8, sides=12, loc=(1.8, -13.0, -3.45), rot=(math.pi/2, 0, 0), mat=mats['charcoal'])

    # --------------------------------------------------------------------------
    # 5. REAR PURPLE REACTOR CORE & 6 COOLING TURBINES MATRIX
    # --------------------------------------------------------------------------
    # Posterior Reactor Module (Y = +5.5 to +8.8, Z = 4.4)
    add_octagonal_module(col, "Rear_Reactor_Housing", width=5.6, depth=3.8, height=2.8, chamfer=1.2, loc=(0, 7.2, 4.4), mat=mats['charcoal'])
    
    # Core Aperture Frame & Purple Emissive Lens (#9D00FF, Strength 12.0)
    add_cylinder(col, "Reactor_Aperture_Ring", radius=1.3, depth=0.3, sides=24, loc=(0, 9.1, 4.4), rot=(math.pi/2, 0, 0), mat=mats['steel'], bevel=True)
    add_cylinder(col, "Reactor_Emissive_Lens", radius=1.05, depth=0.15, sides=24, loc=(0, 9.18, 4.4), rot=(math.pi/2, 0, 0), mat=mats['purple_reactor'])

    # Curved L-Shaped Conduit Pipes routing energy from core
    for p_side in [-1.6, 1.6]:
        add_cylinder(col, f"Reactor_Conduit_Vert_{p_side}", radius=0.22, depth=2.4, sides=12, loc=(p_side, 7.8, 5.2), mat=mats['steel'])
        add_cylinder(col, f"Reactor_Conduit_Horiz_{p_side}", radius=0.22, depth=2.0, sides=12, loc=(p_side, 6.8, 6.3), rot=(math.pi/2, 0, 0), mat=mats['steel'])

    # 2x3 COOLING FAN ARRAY MODULE (Rear-Left/Right Wing Structure)
    fan_housing = add_box(col, "Cooling_Fan_Bank_Housing", size=(5.2, 1.4, 3.4), loc=(-4.8, 6.5, 4.4), mat=mats['charcoal'], bevel_w=0.04)
    
    # Matrix of 6 (2 rows x 3 columns) Cooling Turbines
    for row in range(2):
        for col_idx in range(3):
            fx = -6.4 + col_idx * 1.6
            fz = 3.6 + row * 1.6
            f_prefix = f"Turbine_R{row}_C{col_idx}"
            
            # Fan Shroud Outer Ring
            add_cylinder(col, f"{f_prefix}_Shroud", radius=0.65, depth=0.3, sides=16, loc=(fx, 7.2, fz), rot=(math.pi/2, 0, 0), mat=mats['steel'], bevel=True)
            # Rear Purple Exhaust Ring Glow
            add_cylinder(col, f"{f_prefix}_GlowRing", radius=0.55, depth=0.08, sides=16, loc=(fx, 7.25, fz), rot=(math.pi/2, 0, 0), mat=mats['purple_reactor'])
            # Center Hub
            add_cylinder(col, f"{f_prefix}_Hub", radius=0.18, depth=0.35, sides=12, loc=(fx, 7.22, fz), rot=(math.pi/2, 0, 0), mat=mats['charcoal'])
            
            # 5 Fan Blades
            for b in range(5):
                b_angle = (b / 5.0) * math.tau
                add_box(col, f"{f_prefix}_Blade_{b}", size=(0.42, 0.04, 0.12), 
                        loc=(fx + math.cos(b_angle)*0.32, 7.21, fz + math.sin(b_angle)*0.32), 
                        rot=(b_angle, math.radians(25), 0), mat=mats['fan'], bevel=False)

    # --------------------------------------------------------------------------
    # 6. 4 DEFENSIVE TWIN-BARREL TURRETS & HAZARD STRIPES
    # --------------------------------------------------------------------------
    turret_positions = [(-5.5, -5.5), (5.5, -5.5), (5.5, 5.5), (-5.5, 5.5)]
    
    for t_idx, (tx, ty) in enumerate(turret_positions):
        t_prefix = f"Defensive_Turret_{t_idx+1}"
        tz = 6.6
        
        # Rotating Octagonal Turret Mount Base (Hazard Stripes Material)
        add_cylinder(col, f"{t_prefix}_Mount", radius=1.1, depth=0.4, sides=8, loc=(tx, ty, tz), mat=mats['hazard'], bevel=True)
        
        # Turret Gun Pod Housing
        add_box(col, f"{t_prefix}_Housing", size=(1.2, 1.5, 0.7), loc=(tx, ty - 0.2, tz + 0.5), mat=mats['charcoal'], bevel_w=0.03)
        
        # Twin Auto-Cannon Barrels
        for b_side in [-0.28, 0.28]:
            # Barrel pipe
            add_cylinder(col, f"{t_prefix}_Barrel_{b_side}", radius=0.08, depth=2.0, sides=12, loc=(tx + b_side, ty - 1.2, tz + 0.5), rot=(math.pi/2, 0, 0), mat=mats['steel'])
            # Muzzle Brake Tip
            add_cylinder(col, f"{t_prefix}_Muzzle_{b_side}", radius=0.12, depth=0.3, sides=12, loc=(tx + b_side, ty - 2.15, tz + 0.5), rot=(math.pi/2, 0, 0), mat=mats['charcoal'])
            
        # Target Sensor Cyan LED node on top of gun pod
        add_box(col, f"{t_prefix}_Target_LED", size=(0.2, 0.2, 0.12), loc=(tx, ty - 0.3, tz + 0.9), mat=mats['cyan_led'], bevel=False)

    # --------------------------------------------------------------------------
    # 7. SENSORS, ANTENNAS & LED INDICATORS
    # --------------------------------------------------------------------------
    # Roof Antenna Mast & Radar Array
    add_cylinder(col, "Antenna_Mast", radius=0.08, depth=2.5, sides=8, loc=(3.5, 3.5, 7.8), mat=mats['steel'])
    add_cylinder(col, "Radar_Dish", radius=0.7, depth=0.12, sides=16, loc=(3.5, 3.5, 9.0), rot=(math.radians(35), 0, math.radians(45)), mat=mats['charcoal'])
    
    # Yellow LED Sensor Nodes (#FFB700, Strength 8.0)
    yellow_sensor_locs = [
        (4.2, 4.2, 6.8), (-4.2, 4.2, 6.8),
        (0.0, 5.2, 6.8), (0.0, -5.2, 6.8)
    ]
    for ys_idx, yloc in enumerate(yellow_sensor_locs):
        add_box(col, f"Yellow_Sensor_LED_{ys_idx}", size=(0.25, 0.25, 0.25), loc=yloc, mat=mats['yellow_led'], bevel=False)

    print("Sci-Fi Terrestrial Base construction complete!")

# ==============================================================================
# STUDIO LIGHTING, CAMERA, COMPOSITOR & RENDER / EXPORT
# ==============================================================================

def setup_studio_lighting(col):
    # 1. Main Sun Light (Key Light)
    sun_data = bpy.data.lights.new(name="Sun_Key_Light", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.96, 0.90)
    sun_obj = bpy.data.objects.new(name="Sun_Key_Light", object_data=sun_data)
    sun_obj.rotation_euler = Euler((math.radians(48), math.radians(24), math.radians(-38)))
    col.objects.link(sun_obj)

    # 2. Cool Sky Fill Light
    fill_data = bpy.data.lights.new(name="Fill_Area_Light", type='AREA')
    fill_data.energy = 1400
    fill_data.size = 18.0
    fill_data.color = (0.42, 0.62, 0.85)
    fill_obj = bpy.data.objects.new(name="Fill_Area_Light", object_data=fill_data)
    fill_obj.location = Vector((-14.0, -18.0, 16.0))
    fill_obj.rotation_euler = Euler((math.radians(50), math.radians(-20), math.radians(-130)))
    col.objects.link(fill_obj)

    # 3. Rear Purple Reactor Glow Spotlight
    purple_light_data = bpy.data.lights.new(name="Purple_Reactor_Spot", type='SPOT')
    purple_light_data.energy = 6000
    purple_light_data.spot_size = math.radians(75)
    purple_light_data.spot_blend = 0.3
    purple_light_data.color = srgb_to_linear("#9D00FF")[:3]
    purple_light_obj = bpy.data.objects.new(name="Purple_Reactor_Spot", object_data=purple_light_data)
    purple_light_obj.location = Vector((-2.0, 14.0, 8.0))
    purple_light_obj.rotation_euler = Euler((math.radians(-65), math.radians(-10), math.radians(170)))
    col.objects.link(purple_light_obj)

    # 4. Cyan Top Accent Rim Light
    cyan_rim_data = bpy.data.lights.new(name="Cyan_Rim_Spot", type='SPOT')
    cyan_rim_data.energy = 3500
    cyan_rim_data.spot_size = math.radians(80)
    cyan_rim_data.spot_blend = 0.4
    cyan_rim_data.color = srgb_to_linear("#00F0FF")[:3]
    cyan_rim_obj = bpy.data.objects.new(name="Cyan_Rim_Spot", object_data=cyan_rim_data)
    cyan_rim_obj.location = Vector((12.0, -14.0, 12.0))
    cyan_rim_obj.rotation_euler = Euler((math.radians(40), math.radians(30), math.radians(-40)))
    col.objects.link(cyan_rim_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Isometric_Camera")
    cam_data.lens = 60
    cam_obj = bpy.data.objects.new("Studio_Isometric_Camera", cam_data)
    
    # Exact required camera position (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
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
    glare.inputs['Type'].default_value = 'Bloom'
    if 'Threshold' in glare.inputs:
        glare.inputs['Threshold'].default_value = 0.8
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.3
        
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
    
    print(f"Rendering studio preview PNG to: {output_png}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

def export_glb(output_glb):
    print(f"Exporting clean GLB model to: {output_glb}")
    bpy.ops.export_scene.gltf(
        filepath=output_glb,
        export_format='GLB',
        export_apply=True,
        export_materials='EXPORT'
    )
    print("GLB export complete!")

def main():
    print("=== Building Sci-Fi Terrestrial Base (Asset 03 - AAA Orthographic Base) ===")
    col = clean_scene()
    mats = create_materials()
    build_scifi_terrestrial_base(col, mats)
    setup_studio_lighting(col)
    setup_camera(col)
    
    preview_path = r"E:\naves mmo\blender\scifi_terrestrial_base_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_terrestrial_base.glb"
    
    render_preview(preview_path)
    export_glb(glb_path)
    print("=== All tasks executed successfully! ===")

if __name__ == "__main__":
    main()
