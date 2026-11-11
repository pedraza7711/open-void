import bpy
import bmesh
import math
import random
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
    
    # World setup: Deep dark studio environment
    if scene.world is None:
        world = bpy.data.worlds.new("SpaceWorld")
        scene.world = world
    else:
        world = scene.world
    world.use_nodes = True
    w_nodes = world.node_tree.nodes
    w_bsdf = w_nodes.get("Background")
    if w_bsdf:
        w_bsdf.inputs["Color"].default_value = (0.010, 0.012, 0.018, 1.0)
        w_bsdf.inputs["Strength"].default_value = 0.40

    return main_col

def add_bevel_modifier(obj, width=0.04, segments=3):
    mod = obj.modifiers.new(name="Bevel", type='BEVEL')
    mod.width = width
    mod.segments = segments
    if hasattr(mod, 'harden_normals'):
        mod.harden_normals = True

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

    # 1. Industrial Orange (#E06A26)
    m_orange = bpy.data.materials.new("Mat_IndustrialOrange")
    nodes = m_orange.node_tree.nodes
    links = m_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#E06A26')
    bsdf.inputs['Metallic'].default_value = 0.40
    bsdf.inputs['Roughness'].default_value = 0.28
    add_panel_bump(nodes, links, bsdf, strength=0.12, scale=30.0)
    mats['orange'] = m_orange

    # 2. Structural Graphite (#3A3D40)
    m_graphite = bpy.data.materials.new("Mat_StructuralGraphite")
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#3A3D40')
    bsdf.inputs['Metallic'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.35
    add_panel_bump(nodes, links, bsdf, strength=0.18, scale=40.0)
    mats['graphite'] = m_graphite

    # 3. Steel Saws & Mechanics (#787D82)
    m_steel = bpy.data.materials.new("Mat_SteelSaws")
    nodes = m_steel.node_tree.nodes
    links = m_steel.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#787D82')
    bsdf.inputs['Metallic'].default_value = 0.95
    bsdf.inputs['Roughness'].default_value = 0.18
    add_panel_bump(nodes, links, bsdf, strength=0.10, scale=50.0)
    mats['steel'] = m_steel

    # 4. Chrome Hydraulic Pistons (#D0D5DD)
    m_chrome = bpy.data.materials.new("Mat_ChromeHydraulics")
    nodes = m_chrome.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#D0D5DD')
    bsdf.inputs['Metallic'].default_value = 0.98
    bsdf.inputs['Roughness'].default_value = 0.08
    mats['chrome'] = m_chrome

    # 5. Hazard Stripes (Procedural Yellow #F2B824 & Dark Grey #1A1A1A)
    m_hazard = bpy.data.materials.new("Mat_HazardStripes")
    nodes = m_hazard.node_tree.nodes
    links = m_hazard.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Metallic'].default_value = 0.50
    bsdf.inputs['Roughness'].default_value = 0.35

    tc = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = 0.785398  # 45 deg

    sep = nodes.new('ShaderNodeSeparateXYZ')
    links.new(tc.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], sep.inputs['Vector'])

    add_xy = nodes.new('ShaderNodeMath')
    add_xy.operation = 'ADD'
    links.new(sep.outputs['X'], add_xy.inputs[0])
    links.new(sep.outputs['Y'], add_xy.inputs[1])

    mod_node = nodes.new('ShaderNodeMath')
    mod_node.operation = 'MODULO'
    mod_node.inputs[1].default_value = 0.4
    links.new(add_xy.outputs['Value'], mod_node.inputs[0])

    ramp = nodes.new('ShaderNodeValToRGB')
    yell_col = srgb_to_linear('#F2B824')
    dark_col = srgb_to_linear('#1A1A1A')
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = yell_col
    ramp.color_ramp.elements[1].position = 0.20
    ramp.color_ramp.elements[1].color = yell_col
    ramp.color_ramp.elements.new(0.201)
    ramp.color_ramp.elements[2].color = dark_col
    ramp.color_ramp.elements.new(0.40)
    ramp.color_ramp.elements[3].color = dark_col
    links.new(mod_node.outputs['Value'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    mats['hazard'] = m_hazard

    # 6. Asteroid Rock Material (#4A4540)
    m_asteroid = bpy.data.materials.new("Mat_AsteroidRock")
    nodes = m_asteroid.node_tree.nodes
    links = m_asteroid.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#4A4540')
    bsdf.inputs['Metallic'].default_value = 0.05
    bsdf.inputs['Roughness'].default_value = 0.88

    bump_ast = nodes.new('ShaderNodeBump')
    bump_ast.inputs['Strength'].default_value = 0.65
    bump_ast.inputs['Distance'].default_value = 0.12

    tc_ast = nodes.new('ShaderNodeTexCoord')
    noise_ast = nodes.new('ShaderNodeTexNoise')
    noise_ast.inputs['Scale'].default_value = 8.0
    noise_ast.inputs['Detail'].default_value = 8.0
    noise_ast.inputs['Roughness'].default_value = 0.7
    links.new(tc_ast.outputs['Object'], noise_ast.inputs['Vector'])

    voro_ast = nodes.new('ShaderNodeTexVoronoi')
    voro_ast.inputs['Scale'].default_value = 5.0
    links.new(tc_ast.outputs['Object'], voro_ast.inputs['Vector'])

    mix_ast = nodes.new('ShaderNodeMath')
    mix_ast.operation = 'ADD'
    links.new(noise_ast.outputs['Fac'], mix_ast.inputs[0])
    links.new(voro_ast.outputs['Distance'], mix_ast.inputs[1])

    links.new(mix_ast.outputs['Value'], bump_ast.inputs['Height'])
    links.new(bump_ast.outputs['Normal'], bsdf.inputs['Normal'])
    mats['asteroid'] = m_asteroid

    # 7. Conveyor Rubber (#22252A)
    m_rubber = bpy.data.materials.new("Mat_ConveyorRubber")
    nodes = m_rubber.node_tree.nodes
    links = m_rubber.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#22252A')
    bsdf.inputs['Metallic'].default_value = 0.10
    bsdf.inputs['Roughness'].default_value = 0.60
    mats['rubber'] = m_rubber

    # 8. Gauge Dial White (#E8E8E5)
    m_dial = bpy.data.materials.new("Mat_GaugeDial")
    nodes = m_dial.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#E8E8E5')
    bsdf.inputs['Metallic'].default_value = 0.0
    bsdf.inputs['Roughness'].default_value = 0.20
    mats['dial'] = m_dial

    # 9. Gauge Brass Rim (#C59B27)
    m_brass = bpy.data.materials.new("Mat_GaugeBrass")
    nodes = m_brass.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#C59B27')
    bsdf.inputs['Metallic'].default_value = 0.90
    bsdf.inputs['Roughness'].default_value = 0.25
    mats['brass'] = m_brass

    # 10. Emissive Green LED (#00FF44)
    m_green_led = bpy.data.materials.new("Mat_EmissiveGreen")
    nodes = m_green_led.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    g_col = srgb_to_linear('#00FF44')
    bsdf.inputs['Base Color'].default_value = g_col
    bsdf.inputs['Emission Color'].default_value = g_col
    bsdf.inputs['Emission Strength'].default_value = 10.0
    mats['led_green'] = m_green_led

    # 11. Emissive Red LED (#FF2200)
    m_red_led = bpy.data.materials.new("Mat_EmissiveRed")
    nodes = m_red_led.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    r_col = srgb_to_linear('#FF2200')
    bsdf.inputs['Base Color'].default_value = r_col
    bsdf.inputs['Emission Color'].default_value = r_col
    bsdf.inputs['Emission Strength'].default_value = 10.0
    mats['led_red'] = m_red_led

    # 12. Glass Sight Window (#5090C0)
    m_glass = bpy.data.materials.new("Mat_GlassSight")
    nodes = m_glass.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    gl_col = srgb_to_linear('#5090C0')
    bsdf.inputs['Base Color'].default_value = gl_col
    bsdf.inputs['Metallic'].default_value = 0.1
    bsdf.inputs['Roughness'].default_value = 0.1
    if 'Transmission Weight' in bsdf.inputs:
        bsdf.inputs['Transmission Weight'].default_value = 0.8
    bsdf.inputs['Emission Color'].default_value = gl_col
    bsdf.inputs['Emission Strength'].default_value = 2.0
    mats['glass'] = m_glass

    return mats

def build_intake_crusher_shroud(col, mats):
    # Main octagonal casing shroud at front (y = -4.0, z = 1.2)
    shroud_mesh = bpy.data.meshes.new("Crusher_Shroud")
    shroud_obj = bpy.data.objects.new("Crusher_Shroud", shroud_mesh)
    col.objects.link(shroud_obj)
    shroud_obj.location = Vector((0.0, -4.5, 1.2))

    bm = bmesh.new()
    # Create outer octagonal ring extrusion
    radius_outer = 3.6
    radius_inner = 2.4
    depth = 2.2
    segments = 8

    verts_front_outer = []
    verts_back_outer = []
    verts_front_inner = []
    verts_back_inner = []

    for i in range(segments):
        angle = (2 * math.pi / segments) * i + math.pi / 8
        ca = math.cos(angle)
        sa = math.sin(angle)

        v_fo = bm.verts.new((ca * radius_outer, -depth / 2, sa * radius_outer))
        v_bo = bm.verts.new((ca * radius_outer, depth / 2, sa * radius_outer))
        v_fi = bm.verts.new((ca * radius_inner, -depth / 2, sa * radius_inner))
        v_bi = bm.verts.new((ca * radius_inner, depth / 2, sa * radius_inner))

        verts_front_outer.append(v_fo)
        verts_back_outer.append(v_bo)
        verts_front_inner.append(v_fi)
        verts_back_inner.append(v_bi)

    bm.verts.ensure_lookup_table()

    # Create outer ring faces, inner tunnel faces, and front/back rim faces
    for i in range(segments):
        next_i = (i + 1) % segments
        # Outer face
        bm.faces.new([verts_front_outer[i], verts_front_outer[next_i], verts_back_outer[next_i], verts_back_outer[i]])
        # Inner tunnel face
        bm.faces.new([verts_front_inner[next_i], verts_front_inner[i], verts_back_inner[i], verts_back_inner[next_i]])
        # Front rim face
        bm.faces.new([verts_front_outer[i], verts_front_inner[i], verts_front_inner[next_i], verts_front_outer[next_i]])
        # Back rim face
        bm.faces.new([verts_back_inner[i], verts_back_outer[i], verts_back_outer[next_i], verts_back_inner[next_i]])

    bm.to_mesh(shroud_mesh)
    bm.free()

    shroud_obj.data.materials.append(mats['orange'])
    add_bevel_modifier(shroud_obj, width=0.05, segments=3)

    # Front hazard trim plate
    trim_mesh = bpy.data.meshes.new("Shroud_Hazard_Trim")
    trim_obj = bpy.data.objects.new("Shroud_Hazard_Trim", trim_mesh)
    col.objects.link(trim_obj)
    trim_obj.location = shroud_obj.location + Vector((0.0, -0.05, 0.0))

    bm = bmesh.new()
    for i in range(segments):
        angle = (2 * math.pi / segments) * i + math.pi / 8
        ca = math.cos(angle)
        sa = math.sin(angle)
        v_fo = bm.verts.new((ca * (radius_outer + 0.05), -0.15, sa * (radius_outer + 0.05)))
        v_bo = bm.verts.new((ca * (radius_outer + 0.05), 0.0, sa * (radius_outer + 0.05)))
        v_fi = bm.verts.new((ca * (radius_inner + 0.2), -0.15, sa * (radius_inner + 0.2)))
        v_bi = bm.verts.new((ca * (radius_inner + 0.2), 0.0, sa * (radius_inner + 0.2)))
        verts_front_outer.append(v_fo)
    # Simple thin ring mesh for hazard stripes
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=8, radius1=radius_outer+0.02, radius2=radius_outer+0.02, depth=0.15)
    bm.to_mesh(trim_mesh)
    bm.free()
    trim_obj.data.materials.append(mats['hazard'])

    # Inner Crusher Teeth Ring (Jagged metal teeth along perimeter)
    teeth_col = []
    for i in range(16):
        angle = (2 * math.pi / 16) * i
        t_obj = bpy.data.objects.new(f"Crusher_Tooth_{i}", None)
        bpy.ops.mesh.primitive_cone_add(vertices=4, radius1=0.25, radius2=0.02, depth=0.6, location=(0,0,0))
        t_mesh_obj = bpy.context.active_object
        t_mesh_obj.name = f"Crusher_Tooth_{i}"
        t_mesh_obj.location = shroud_obj.location + Vector((math.cos(angle)*2.25, -0.3, math.sin(angle)*2.25))
        # Rotate tooth pointing inward
        t_mesh_obj.rotation_euler = Euler((math.pi/2, 0, angle + math.pi/2), 'XYZ')
        t_mesh_obj.data.materials.append(mats['graphite'])
        col.objects.link(t_mesh_obj)
        if t_mesh_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(t_mesh_obj)

    # DUAL CIRCULAR SAW DISCS (Parallel heavy serrated saw blades facing front/angle)
    for saw_idx in [-1, 1]:
        saw_x_offset = saw_idx * 1.55
        saw_mesh = bpy.data.meshes.new(f"Circular_Saw_{saw_idx}")
        saw_obj = bpy.data.objects.new(f"Circular_Saw_{saw_idx}", saw_mesh)
        col.objects.link(saw_obj)
        # Position so teeth bite into the front sides of the trapped rock
        saw_obj.location = shroud_obj.location + Vector((saw_x_offset, -0.4, 0.0))
        saw_obj.rotation_euler = Euler((math.pi / 2, 0.0, saw_idx * math.pi / 6), 'XYZ') # Facing Y axis with slight angle

        bm = bmesh.new()
        # Create large circular saw blade with sharp teeth along outer radius
        saw_radius = 2.2
        saw_thickness = 0.12
        saw_segments = 36
        
        disc_verts_front = []
        disc_verts_back = []

        for i in range(saw_segments):
            angle = (2 * math.pi / saw_segments) * i
            # Alternate tooth tips for sharp cutting edges
            r = saw_radius if i % 2 == 0 else (saw_radius - 0.45)
            ca = math.cos(angle)
            sa = math.sin(angle)
            v_f = bm.verts.new((ca * r, sa * r, -saw_thickness / 2))
            v_b = bm.verts.new((ca * r, sa * r, saw_thickness / 2))
            disc_verts_front.append(v_f)
            disc_verts_back.append(v_b)

        bm.verts.ensure_lookup_table()
        for i in range(saw_segments):
            next_i = (i + 1) % saw_segments
            bm.faces.new([disc_verts_front[i], disc_verts_front[next_i], disc_verts_back[next_i], disc_verts_back[i]])

        bm.to_mesh(saw_mesh)
        bm.free()

        saw_obj.data.materials.append(mats['steel'])
        add_bevel_modifier(saw_obj, width=0.02, segments=2)

        # Central Saw Spindle Motor Hub
        bpy.ops.mesh.primitive_cylinder_add(radius=0.55, depth=0.6, location=saw_obj.location)
        spindle = bpy.context.active_object
        spindle.name = f"Saw_Spindle_{saw_idx}"
        spindle.rotation_euler = saw_obj.rotation_euler
        spindle.data.materials.append(mats['graphite'])
        col.objects.link(spindle)
        if spindle.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(spindle)

    # 2 MINI DEFENSIVE TURRETS (Top and Bottom of outer shroud ring)
    turret_positions = [
        Vector((0.0, -4.5, 4.7)),  # Top
        Vector((0.0, -4.5, -2.3))  # Bottom
    ]
    for idx, pos in enumerate(turret_positions):
        # Base dome
        bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=0.3, location=pos)
        t_base = bpy.context.active_object
        t_base.name = f"Turret_Base_{idx}"
        t_base.data.materials.append(mats['graphite'])
        col.objects.link(t_base)
        if t_base.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(t_base)

        # Turret Head
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=pos + Vector((0.0, -0.2, 0.3 if idx==0 else -0.3)))
        t_head = bpy.context.active_object
        t_head.name = f"Turret_Head_{idx}"
        t_head.scale = Vector((0.7, 0.9, 0.5))
        t_head.data.materials.append(mats['orange'])
        add_bevel_modifier(t_head, width=0.03, segments=2)
        col.objects.link(t_head)
        if t_head.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(t_head)

        # Twin Cannon Barrels
        for b_side in [-0.2, 0.2]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.07, depth=1.1, location=pos + Vector((b_side, -0.8, 0.3 if idx==0 else -0.3)))
            b_obj = bpy.context.active_object
            b_obj.name = f"Turret_Barrel_{idx}_{b_side}"
            b_obj.rotation_euler = Euler((math.pi / 2, 0.0, 0.0), 'XYZ')
            b_obj.data.materials.append(mats['steel'])
            col.objects.link(b_obj)
            if b_obj.name in bpy.context.scene.collection.objects:
                bpy.context.scene.collection.objects.unlink(b_obj)

        # Sensor LED
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.09, location=pos + Vector((0.0, -0.65, (0.5 if idx==0 else -0.5))))
        led_obj = bpy.context.active_object
        led_obj.name = f"Turret_LED_{idx}"
        led_obj.data.materials.append(mats['led_red'] if idx==0 else mats['led_green'])
        col.objects.link(led_obj)
        if led_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(led_obj)

def build_asteroid_and_clamps(col, mats):
    # Trapped Asteroid Rock in Front Crusher Zone (y = -4.5, z = 1.2)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=1.8, location=(0.0, -4.5, 1.2))
    ast_obj = bpy.context.active_object
    ast_obj.name = "Trapped_Asteroid"
    
    # Deform vertices to create irregular asteroid shapes, craters and jagged facets
    random.seed(42)
    mesh = ast_obj.data
    for v in mesh.vertices:
        p = v.co
        # Displacement noise formula
        disp = (math.sin(p.x * 3.0) * math.cos(p.y * 3.0) * math.sin(p.z * 3.0)) * 0.35
        disp += (math.sin(p.x * 7.0) * math.cos(p.z * 7.0)) * 0.15
        # Flatten somewhat on X for crushed profile
        v.co = p * (1.0 + disp)
        v.co.x *= 0.85

    mesh.update()
    ast_obj.data.materials.append(mats['asteroid'])
    col.objects.link(ast_obj)
    if ast_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(ast_obj)

    # 4 HYDRAULIC CLAMPING ARMS & PISTONS
    clamp_coords = [
        (Vector((-2.4, -4.5, 2.4)), Vector((0.7, 0.0, -0.7))),   # Upper Left
        (Vector((2.4, -4.5, 2.4)), Vector((-0.7, 0.0, -0.7))),    # Upper Right
        (Vector((-2.4, -4.5, -0.0)), Vector((0.7, 0.0, 0.5))),   # Lower Left
        (Vector((2.4, -4.5, -0.0)), Vector((-0.7, 0.0, 0.5)))    # Lower Right
    ]

    for idx, (origin, dir_vec) in enumerate(clamp_coords):
        # Cylinder housing (Graphite)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=1.2, location=origin)
        cyl_obj = bpy.context.active_object
        cyl_obj.name = f"Clamp_Cylinder_{idx}"
        rot = dir_vec.to_track_quat('-Z', 'Y').to_euler()
        cyl_obj.rotation_euler = rot
        cyl_obj.data.materials.append(mats['graphite'])
        col.objects.link(cyl_obj)
        if cyl_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(cyl_obj)

        # Chrome Piston Rod
        rod_pos = origin + dir_vec * 0.8
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=1.0, location=rod_pos)
        rod_obj = bpy.context.active_object
        rod_obj.name = f"Clamp_Rod_{idx}"
        rod_obj.rotation_euler = rot
        rod_obj.data.materials.append(mats['chrome'])
        col.objects.link(rod_obj)
        if rod_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(rod_obj)

        # Gripper Claw Pad
        pad_pos = origin + dir_vec * 1.3
        bpy.ops.mesh.primitive_cube_add(size=0.45, location=pad_pos)
        pad_obj = bpy.context.active_object
        pad_obj.name = f"Clamp_Pad_{idx}"
        pad_obj.scale = Vector((1.0, 1.2, 0.4))
        pad_obj.rotation_euler = rot
        pad_obj.data.materials.append(mats['orange'])
        add_bevel_modifier(pad_obj, width=0.02, segments=2)
        col.objects.link(pad_obj)
        if pad_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(pad_obj)

def build_conveyor_system(col, mats):
    # Main Spine Conveyor Track (Runs from y = -4.0 to y = 3.5, z = -0.5 to z = 1.0)
    start_pos = Vector((0.0, -4.0, -0.4))
    end_pos = Vector((0.0, 3.2, 0.8))
    spine_vec = end_pos - start_pos
    length = spine_vec.length
    center_pos = (start_pos + end_pos) * 0.5

    # Conveyor Bed Chassis
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center_pos)
    bed_obj = bpy.context.active_object
    bed_obj.name = "Conveyor_Bed_Chassis"
    bed_obj.scale = Vector((2.2, length, 0.4))
    # Angle bed upwards slightly along Y
    angle_y = math.atan2(spine_vec.z, spine_vec.y)
    bed_obj.rotation_euler = Euler((angle_y, 0.0, 0.0), 'XYZ')
    bed_obj.data.materials.append(mats['graphite'])
    add_bevel_modifier(bed_obj, width=0.04, segments=2)
    col.objects.link(bed_obj)
    if bed_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(bed_obj)

    # Conveyor Belt Loop Rubber Surface
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=center_pos + Vector((0.0, 0.0, 0.22)))
    belt_obj = bpy.context.active_object
    belt_obj.name = "Conveyor_Belt_Rubber"
    belt_obj.scale = Vector((1.9, length * 0.98, 0.1))
    belt_obj.rotation_euler = Euler((angle_y, 0.0, 0.0), 'XYZ')
    belt_obj.data.materials.append(mats['rubber'])
    col.objects.link(belt_obj)
    if belt_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(belt_obj)

    # Side Guide Rails (Hazard stripe painted rails on left and right)
    for side in [-1.15, 1.15]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=center_pos + Vector((side, 0.0, 0.35)))
        rail_obj = bpy.context.active_object
        rail_obj.name = f"Conveyor_Rail_{side}"
        rail_obj.scale = Vector((0.12, length, 0.3))
        rail_obj.rotation_euler = Euler((angle_y, 0.0, 0.0), 'XYZ')
        rail_obj.data.materials.append(mats['hazard'])
        col.objects.link(rail_obj)
        if rail_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(rail_obj)

    # Support Trusses / Girders underneath conveyor bed
    for i in range(5):
        t_factor = (i + 1) / 6.0
        t_pos = start_pos.lerp(end_pos, t_factor) - Vector((0.0, 0.0, 0.6))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=t_pos)
        truss_obj = bpy.context.active_object
        truss_obj.name = f"Conveyor_Truss_{i}"
        truss_obj.scale = Vector((2.6, 0.25, 0.8))
        truss_obj.data.materials.append(mats['graphite'])
        col.objects.link(truss_obj)
        if truss_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(truss_obj)

    # Crushed Ore Chunks Riding on Conveyor Belt
    random.seed(101)
    for i in range(12):
        t_fac = random.uniform(0.1, 0.9)
        ore_pos = start_pos.lerp(end_pos, t_fac) + Vector((random.uniform(-0.6, 0.6), 0.0, 0.38))
        ore_scale = random.uniform(0.12, 0.28)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=ore_scale, location=ore_pos)
        ore_obj = bpy.context.active_object
        ore_obj.name = f"Mined_Ore_Chunk_{i}"
        ore_obj.scale = Vector((1.0, random.uniform(0.8, 1.4), random.uniform(0.7, 1.1)))
        ore_obj.data.materials.append(mats['asteroid'])
        col.objects.link(ore_obj)
        if ore_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(ore_obj)

def build_refinery_tower(col, mats):
    # Central Refinery Vessel (Location: y = 2.8, z = 3.2)
    tower_loc = Vector((0.0, 2.8, 3.2))

    # Main Refinery Shell Cylinder
    bpy.ops.mesh.primitive_cylinder_add(radius=1.8, depth=5.2, location=tower_loc)
    tower_obj = bpy.context.active_object
    tower_obj.name = "Refinery_Main_Tower"
    tower_obj.data.materials.append(mats['orange'])
    add_bevel_modifier(tower_obj, width=0.04, segments=3)
    col.objects.link(tower_obj)
    if tower_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(tower_obj)

    # Structural Reinforcement Bands & Heat Radiator Rings around Tower
    for z_off in [-2.0, -0.7, 0.6, 1.8]:
        bpy.ops.mesh.primitive_cylinder_add(radius=1.92, depth=0.22, location=tower_loc + Vector((0.0, 0.0, z_off)))
        ring_obj = bpy.context.active_object
        ring_obj.name = f"Refinery_Ring_{z_off}"
        ring_obj.data.materials.append(mats['graphite'])
        add_bevel_modifier(ring_obj, width=0.02, segments=2)
        col.objects.link(ring_obj)
        if ring_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(ring_obj)

    # Top Conical Chimney / Exhaust Stack
    chimney_loc = tower_loc + Vector((0.0, 0.0, 3.3))
    bpy.ops.mesh.primitive_cone_add(radius1=1.6, radius2=0.9, depth=1.4, location=chimney_loc)
    chimney_obj = bpy.context.active_object
    chimney_obj.name = "Refinery_Chimney_Stack"
    chimney_obj.data.materials.append(mats['graphite'])
    add_bevel_modifier(chimney_obj, width=0.03, segments=2)
    col.objects.link(chimney_obj)
    if chimney_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(chimney_obj)

    # Chimney Exhaust Cap / Vent Hood
    bpy.ops.mesh.primitive_cylinder_add(radius=1.05, depth=0.2, location=chimney_loc + Vector((0.0, 0.0, 0.8)))
    hood_obj = bpy.context.active_object
    hood_obj.name = "Chimney_Vent_Hood"
    hood_obj.data.materials.append(mats['orange'])
    col.objects.link(hood_obj)
    if hood_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(hood_obj)

    # ANALOG PRESSURE GAUGE / MANOMETER (Mounted on front right of refinery tower face)
    gauge_loc = tower_loc + Vector((1.3, -1.35, 0.8))
    # Gauge Body Base Fitting
    bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=0.15, location=gauge_loc)
    g_body = bpy.context.active_object
    g_body.name = "Manometer_Body"
    g_body.rotation_euler = Euler((math.pi / 4, 0.0, -math.pi / 4), 'XYZ')
    g_body.data.materials.append(mats['brass'])
    col.objects.link(g_body)
    if g_body.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(g_body)

    # Gauge White Dial Face
    g_dial_loc = gauge_loc + Vector((-0.04, -0.04, 0.02))
    bpy.ops.mesh.primitive_cylinder_add(radius=0.38, depth=0.05, location=g_dial_loc)
    g_dial = bpy.context.active_object
    g_dial.name = "Manometer_Dial_Face"
    g_dial.rotation_euler = g_body.rotation_euler
    g_dial.data.materials.append(mats['dial'])
    col.objects.link(g_dial)
    if g_dial.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(g_dial)

    # Gauge Red Needle Pointer
    g_needle_loc = g_dial_loc + Vector((-0.03, -0.03, 0.02))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=g_needle_loc)
    g_needle = bpy.context.active_object
    g_needle.name = "Manometer_Red_Needle"
    g_needle.scale = Vector((0.04, 0.28, 0.02))
    g_needle.rotation_euler = Euler((math.pi / 4, 0.2, -math.pi / 3), 'XYZ')
    g_needle.data.materials.append(mats['led_red'])
    col.objects.link(g_needle)
    if g_needle.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(g_needle)

    # Brass Fitting Pipe
    bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=0.8, location=gauge_loc + Vector((0.0, 0.3, -0.3)))
    pipe_obj = bpy.context.active_object
    pipe_obj.name = "Manometer_Brass_Pipe"
    pipe_obj.data.materials.append(mats['brass'])
    col.objects.link(pipe_obj)
    if pipe_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(pipe_obj)

    # External Pipe System (Connecting Refinery to Rear Storage Tanks)
    pipe_coords = [
        # Left Tank Connection Pipe
        [(0.0, 2.8, 2.0), (-2.4, 3.2, 2.0), (-3.5, 5.5, 2.0)],
        # Right Tank Connection Pipe
        [(0.0, 2.8, 2.0), (2.4, 3.2, 2.0), (3.5, 5.5, 2.0)]
    ]
    for p_idx, path in enumerate(pipe_coords):
        for segment in range(len(path) - 1):
            p1 = Vector(path[segment])
            p2 = Vector(path[segment + 1])
            p_mid = (p1 + p2) * 0.5
            p_dir = p2 - p1
            bpy.ops.mesh.primitive_cylinder_add(radius=0.14, depth=p_dir.length, location=p_mid)
            p_seg = bpy.context.active_object
            p_seg.name = f"Refinery_Pipe_{p_idx}_{segment}"
            p_seg.rotation_euler = p_dir.to_track_quat('-Z', 'Y').to_euler()
            p_seg.data.materials.append(mats['steel'])
            col.objects.link(p_seg)
            if p_seg.name in bpy.context.scene.collection.objects:
                bpy.context.scene.collection.objects.unlink(p_seg)

def build_rear_tanks(col, mats):
    # 2 VERTICAL CYLINDRICAL TANKS (x = -3.5 and x = +3.5, y = 6.2, z = 2.4)
    tank_offsets = [-3.5, 3.5]
    for idx, x_off in enumerate(tank_offsets):
        tank_loc = Vector((x_off, 6.2, 2.4))

        # Main Tank Body Cylinder
        bpy.ops.mesh.primitive_cylinder_add(radius=1.35, depth=4.6, location=tank_loc)
        tank_obj = bpy.context.active_object
        tank_obj.name = f"Storage_Tank_{idx}"
        tank_obj.data.materials.append(mats['orange'])
        add_bevel_modifier(tank_obj, width=0.04, segments=3)
        col.objects.link(tank_obj)
        if tank_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(tank_obj)

        # Domed Cap Top
        bpy.ops.mesh.primitive_uv_sphere_add(radius=1.35, location=tank_loc + Vector((0.0, 0.0, 2.3)))
        cap_obj = bpy.context.active_object
        cap_obj.name = f"Tank_Dome_Cap_{idx}"
        cap_obj.scale = Vector((1.0, 1.0, 0.5))
        cap_obj.data.materials.append(mats['graphite'])
        col.objects.link(cap_obj)
        if cap_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(cap_obj)

        # Hazard Warning Stripes Wrap at Base of Tank
        bpy.ops.mesh.primitive_cylinder_add(radius=1.38, depth=0.8, location=tank_loc + Vector((0.0, 0.0, -1.9)))
        base_hz = bpy.context.active_object
        base_hz.name = f"Tank_Hazard_Base_{idx}"
        base_hz.data.materials.append(mats['hazard'])
        col.objects.link(base_hz)
        if base_hz.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(base_hz)

        # Sight Glass Viewport / Liquid Level Gauge Window
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=tank_loc + Vector((0.0, -1.30, 0.3)))
        sight_obj = bpy.context.active_object
        sight_obj.name = f"Tank_Sight_Glass_{idx}"
        sight_obj.scale = Vector((0.2, 0.12, 1.8))
        sight_obj.data.materials.append(mats['glass'])
        col.objects.link(sight_obj)
        if sight_obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(sight_obj)

        # Tripod Support Legs (3 legs anchoring tank to station chassis)
        for leg_i in range(3):
            leg_angle = (2 * math.pi / 3) * leg_i + math.pi / 6
            leg_dir = Vector((math.cos(leg_angle) * 1.5, math.sin(leg_angle) * 1.5, -2.4))
            leg_loc = tank_loc + leg_dir * 0.5
            bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=2.4, location=leg_loc)
            leg_obj = bpy.context.active_object
            leg_obj.name = f"Tank_Leg_{idx}_{leg_i}"
            leg_obj.rotation_euler = leg_dir.to_track_quat('-Z', 'Y').to_euler()
            leg_obj.data.materials.append(mats['graphite'])
            col.objects.link(leg_obj)
            if leg_obj.name in bpy.context.scene.collection.objects:
                bpy.context.scene.collection.objects.unlink(leg_obj)

    # Rear Slanted Discharge Chute / Waste Rock Chute (Between rear tanks)
    chute_loc = Vector((0.0, 6.5, 0.4))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=chute_loc)
    chute_obj = bpy.context.active_object
    chute_obj.name = "Rear_Discharge_Chute"
    chute_obj.scale = Vector((1.8, 2.8, 0.3))
    chute_obj.rotation_euler = Euler((math.radians(25), 0.0, 0.0), 'XYZ')
    chute_obj.data.materials.append(mats['graphite'])
    add_bevel_modifier(chute_obj, width=0.03, segments=2)
    col.objects.link(chute_obj)
    if chute_obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(chute_obj)

def build_utility_mining_drone(col, mats):
    # Small Mining Drone Shuttle (Location: x = 6.2, y = 0.5, z = 3.8)
    drone_loc = Vector((6.2, 0.5, 3.8))
    
    # Drone Main Hull
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=drone_loc)
    hull = bpy.context.active_object
    hull.name = "Utility_Drone_Hull"
    hull.scale = Vector((0.8, 1.4, 0.5))
    hull.rotation_euler = Euler((math.radians(-15), math.radians(20), math.radians(-35)), 'XYZ')
    hull.data.materials.append(mats['orange'])
    add_bevel_modifier(hull, width=0.03, segments=2)
    col.objects.link(hull)
    if hull.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(hull)

    # Twin Engine Thrusters
    for side in [-0.5, 0.5]:
        e_pos = drone_loc + Vector((side * 0.7, 0.6, 0.1))
        bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=0.6, location=e_pos)
        eng = bpy.context.active_object
        eng.name = f"Utility_Drone_Engine_{side}"
        eng.rotation_euler = hull.rotation_euler
        eng.data.materials.append(mats['graphite'])
        col.objects.link(eng)
        if eng.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(eng)

    # Front Mining Laser / Sensor Visor LED
    visor_pos = drone_loc + Vector((-0.2, -0.6, -0.1))
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.14, location=visor_pos)
    vis = bpy.context.active_object
    vis.name = "Utility_Drone_Visor"
    vis.data.materials.append(mats['led_green'])
    col.objects.link(vis)
    if vis.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(vis)

def setup_studio_lighting(col):
    # Key Light (Sun / Area light, warm key)
    key_data = bpy.data.lights.new(name="Key_Light", type='AREA')
    key_data.energy = 5500
    key_data.size = 18.0
    key_data.color = (1.0, 0.94, 0.88)
    key_obj = bpy.data.objects.new(name="Key_Light", object_data=key_data)
    key_obj.location = Vector((22.0, -18.0, 20.0))
    key_obj.rotation_euler = (math.radians(52), math.radians(15), math.radians(-38))
    col.objects.link(key_obj)

    # Fill Light (Cool blue fill)
    fill_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_data.energy = 2200
    fill_data.size = 22.0
    fill_data.color = (0.55, 0.72, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    fill_obj.location = Vector((-20.0, -15.0, 14.0))
    fill_obj.rotation_euler = (math.radians(45), math.radians(-25), math.radians(45))
    col.objects.link(fill_obj)

    # Rim / Back Light (Bright crisp cyan/white silhouette rim)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_data.energy = 6800
    rim_data.size = 16.0
    rim_data.color = (0.8, 0.95, 1.0)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = Vector((-10.0, 24.0, 18.0))
    rim_obj.rotation_euler = (math.radians(-45), math.radians(30), math.radians(-140))
    col.objects.link(rim_obj)

    # Bottom Bounce Light (Highlighting underside hazard stripes & conveyor)
    bounce_data = bpy.data.lights.new(name="Bounce_Light", type='AREA')
    bounce_data.energy = 2000
    bounce_data.size = 20.0
    bounce_data.color = (0.4, 0.5, 0.6)
    bounce_obj = bpy.data.objects.new(name="Bounce_Light", object_data=bounce_data)
    bounce_obj.location = Vector((0.0, 0.0, -12.0))
    bounce_obj.rotation_euler = (math.radians(180), 0, 0)
    col.objects.link(bounce_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 42
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)

    # EXACT CAMERA POSITION SPECIFIED: (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.5)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.5))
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
        glare.inputs['Threshold'].default_value = 0.65
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.2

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
    print(f"Exporting GLB model to: {output_glb}")
    bpy.ops.export_scene.gltf(
        filepath=output_glb,
        export_format='GLB',
        export_apply=True,
        export_materials='EXPORT'
    )
    print("GLB export complete!")

def main():
    print("=== Building Asteroid Processing Station (Asset 05) ===")
    col = clean_scene()
    mats = create_materials()

    build_intake_crusher_shroud(col, mats)
    build_asteroid_and_clamps(col, mats)
    build_conveyor_system(col, mats)
    build_refinery_tower(col, mats)
    build_rear_tanks(col, mats)
    build_utility_mining_drone(col, mats)

    setup_studio_lighting(col)
    setup_camera(col)

    preview_path = r"E:\naves mmo\blender\asteroid_processing_station_preview.png"
    glb_path = r"E:\naves mmo\client\assets\asteroid_processing_station.glb"

    render_preview(preview_path)
    export_glb(glb_path)
    print("=== Asteroid Processing Station Asset creation completed successfully! ===")

if __name__ == "__main__":
    main()
