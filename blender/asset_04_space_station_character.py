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
    
    # World setup: Dark deep-space backdrop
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
    voronoi_panel.inputs['Scale'].default_value = 10.0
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

    # 1. Graphite Chassis (#2B2E33)
    m_graphite = bpy.data.materials.new("Mat_GraphiteChassis")
    m_graphite.use_nodes = True
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#2B2E33')
    bsdf.inputs['Metallic'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.35
    add_panel_bump(nodes, links, bsdf, strength=0.18, scale=40.0)
    mats['graphite'] = m_graphite

    # 2. Industrial Orange (#D95D24)
    m_orange = bpy.data.materials.new("Mat_IndustrialOrange")
    m_orange.use_nodes = True
    nodes = m_orange.node_tree.nodes
    links = m_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#D95D24')
    bsdf.inputs['Metallic'].default_value = 0.40
    bsdf.inputs['Roughness'].default_value = 0.30
    add_panel_bump(nodes, links, bsdf, strength=0.12, scale=30.0)
    mats['orange'] = m_orange

    # 3. Industrial Yellow (#FFB800)
    m_yellow = bpy.data.materials.new("Mat_IndustrialYellow")
    m_yellow.use_nodes = True
    nodes = m_yellow.node_tree.nodes
    links = m_yellow.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#FFB800')
    bsdf.inputs['Metallic'].default_value = 0.50
    bsdf.inputs['Roughness'].default_value = 0.32
    add_panel_bump(nodes, links, bsdf, strength=0.10, scale=25.0)
    mats['yellow'] = m_yellow

    # 4. Photovoltaic Panels (#1E2530)
    m_solar = bpy.data.materials.new("Mat_SolarPanels")
    m_solar.use_nodes = True
    nodes = m_solar.node_tree.nodes
    links = m_solar.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#1E2530')
    bsdf.inputs['Metallic'].default_value = 0.95
    bsdf.inputs['Roughness'].default_value = 0.12
    add_panel_bump(nodes, links, bsdf, strength=0.25, scale=80.0)
    mats['solar'] = m_solar

    # 5. Warm White Emissive Windows (#FFF4D0)
    m_win = bpy.data.materials.new("Mat_EmissiveWindows")
    m_win.use_nodes = True
    nodes = m_win.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    win_col = srgb_to_linear('#FFF4D0')
    bsdf.inputs['Base Color'].default_value = win_col
    bsdf.inputs['Emission Color'].default_value = win_col
    bsdf.inputs['Emission Strength'].default_value = 10.0
    mats['windows'] = m_win

    # 6. Cyan Lights / Sensors (#00E5FF)
    m_cyan = bpy.data.materials.new("Mat_EmissiveCyan")
    m_cyan.use_nodes = True
    nodes = m_cyan.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    cyan_col = srgb_to_linear('#00E5FF')
    bsdf.inputs['Base Color'].default_value = cyan_col
    bsdf.inputs['Emission Color'].default_value = cyan_col
    bsdf.inputs['Emission Strength'].default_value = 15.0
    mats['cyan_light'] = m_cyan

    # 7. Dark Slate Metallic Trim (#15171A)
    m_dark = bpy.data.materials.new("Mat_DarkMetal")
    m_dark.use_nodes = True
    nodes = m_dark.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#15171A')
    bsdf.inputs['Metallic'].default_value = 0.90
    bsdf.inputs['Roughness'].default_value = 0.25
    mats['dark_metal'] = m_dark

    # 8. Engine Thruster Glow (#00E5FF)
    m_engine_glow = bpy.data.materials.new("Mat_EngineGlow")
    m_engine_glow.use_nodes = True
    nodes = m_engine_glow.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    glow_col = srgb_to_linear('#00E5FF')
    bsdf.inputs['Base Color'].default_value = glow_col
    bsdf.inputs['Emission Color'].default_value = glow_col
    bsdf.inputs['Emission Strength'].default_value = 25.0
    mats['engine_glow'] = m_engine_glow

    return mats

def assign_material(obj, mat):
    if len(obj.data.materials) == 0:
        obj.data.materials.append(mat)
    else:
        obj.data.materials[0] = mat

def create_mesh_object(name, col):
    mesh = bpy.data.meshes.new(name + "_Mesh")
    obj = bpy.data.objects.new(name, mesh)
    col.objects.link(obj)
    return obj, mesh

# --- GEOMETRY GENERATORS ---

def build_central_spine(col, mats):
    """ Builds the main longitudinal core spine of the station """
    obj, mesh = create_mesh_object("Station_CentralSpine", col)
    bm = bmesh.new()

    # Core cylinder extending from Y = -8.5 to Y = +6.8
    segments = 16
    r_core = 1.75
    y_min, y_max = -8.5, +6.8
    
    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=segments,
        radius1=r_core,
        radius2=r_core,
        depth=(y_max - y_min),
        matrix=Matrix.Translation((0, (y_min + y_max) / 2.0, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )

    ring_positions = [-7.0, -4.8, -2.5, 0.0, +2.5, +4.8, +6.2]
    for y_pos in ring_positions:
        bmesh.ops.create_cone(
            bm,
            cap_ends=True,
            cap_tris=False,
            segments=16,
            radius1=r_core + 0.18,
            radius2=r_core + 0.18,
            depth=0.5,
            matrix=Matrix.Translation((0, y_pos, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
        )

    for angle_deg in [0, 90, 180, 270]:
        rad_rot = Matrix.Rotation(math.radians(angle_deg), 4, 'Y')
        rad_pos = rad_rot @ Vector((0, 0, r_core + 0.35))
        bmesh.ops.create_cube(
            bm,
            size=1.0,
            matrix=Matrix.Translation((rad_pos.x, 0, rad_pos.z)) @
                   rad_rot @
                   Matrix.Scale(0.12, 4, (1, 0, 0)) @
                   Matrix.Scale(5.5, 4, (0, 1, 0)) @
                   Matrix.Scale(0.6, 4, (0, 0, 1))
        )

    bm.to_mesh(mesh)
    bm.free()
    assign_material(obj, mats['graphite'])
    return obj

def build_docking_port(col, mats):
    """ Builds the front cylindrical docking port with yellow rim and cyan lights """
    obj_port, mesh_port = create_mesh_object("DockingPort_Housing", col)
    bm = bmesh.new()

    y_front = -8.5
    y_dock_tip = -10.4
    r_port = 2.05

    bmesh.ops.create_cone(
        bm,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=r_port,
        radius2=r_port * 0.95,
        depth=abs(y_dock_tip - y_front),
        matrix=Matrix.Translation((0, (y_front + y_dock_tip) / 2.0, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )

    bm.to_mesh(mesh_port)
    bm.free()
    assign_material(obj_port, mats['graphite'])

    # Industrial Yellow Outer Rim / Collar
    obj_rim, mesh_rim = create_mesh_object("DockingPort_YellowRim", col)
    bm_rim = bmesh.new()

    bmesh.ops.create_cone(
        bm_rim,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=r_port + 0.25,
        radius2=r_port + 0.25,
        depth=0.45,
        matrix=Matrix.Translation((0, -10.2, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )
    
    for i in range(8):
        angle = i * (2.0 * math.pi / 8.0)
        lx = (r_port + 0.15) * math.cos(angle)
        lz = (r_port + 0.15) * math.sin(angle)
        rot_m = Matrix.Rotation(angle, 4, 'Y')
        bmesh.ops.create_cube(
            bm_rim,
            size=1.0,
            matrix=Matrix.Translation((lx, -10.3, lz)) @ rot_m @ Matrix.Scale(0.2, 4, (1, 0, 0)) @ Matrix.Scale(0.6, 4, (0, 1, 0)) @ Matrix.Scale(0.4, 4, (0, 0, 1))
        )

    bm_rim.to_mesh(mesh_rim)
    bm_rim.free()
    assign_material(obj_rim, mats['yellow'])

    # Inner Airlock Cone (Industrial Orange accent)
    obj_inner, mesh_inner = create_mesh_object("DockingPort_InnerFunnel", col)
    bm_in = bmesh.new()
    bmesh.ops.create_cone(
        bm_in,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=r_port * 0.75,
        radius2=r_port * 0.50,
        depth=0.8,
        matrix=Matrix.Translation((0, -10.5, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )
    bm_in.to_mesh(mesh_inner)
    bm_in.free()
    assign_material(obj_inner, mats['orange'])

    # Cyan Nav Lights (#00E5FF) around yellow rim
    obj_cyan, mesh_cyan = create_mesh_object("DockingPort_CyanLights", col)
    bm_cyan = bmesh.new()
    for i in range(8):
        angle = i * (2.0 * math.pi / 8.0) + (math.pi / 8.0)
        cx = (r_port + 0.28) * math.cos(angle)
        cz = (r_port + 0.28) * math.sin(angle)
        bmesh.ops.create_cone(
            bm_cyan,
            cap_ends=True,
            cap_tris=False,
            segments=12,
            radius1=0.12,
            radius2=0.12,
            depth=0.30,
            matrix=Matrix.Translation((cx, -10.35, cz)) @ Matrix.Rotation(math.radians(90), 4, 'X')
        )
    bm_cyan.to_mesh(mesh_cyan)
    bm_cyan.free()
    assign_material(obj_cyan, mats['cyan_light'])

def build_habitat_rings(col, mats):
    """ Builds 2 parallel habitat rings with 4 connecting arms at 90° and emissive windows """
    ring_y_coords = [-2.5, +2.5]
    r_outer = 6.0
    r_inner = 4.4
    ring_depth = 1.35

    obj_ring, mesh_ring = create_mesh_object("HabitatRings_Chassis", col)
    bm_ring = bmesh.new()

    for y_center in ring_y_coords:
        segments = 32
        for i in range(segments):
            a1 = i * (2.0 * math.pi / segments)
            a2 = (i + 1) * (2.0 * math.pi / segments)
            mid_a = (a1 + a2) / 2.0
            
            x_pos = ((r_outer + r_inner) / 2.0) * math.cos(mid_a)
            z_pos = ((r_outer + r_inner) / 2.0) * math.sin(mid_a)
            
            w_radial = (r_outer - r_inner)
            rot_z = Matrix.Rotation(mid_a, 4, 'Y')
            
            bmesh.ops.create_cube(
                bm_ring,
                size=1.0,
                matrix=Matrix.Translation((x_pos, y_center, z_pos)) @
                       rot_z @
                       Matrix.Scale(w_radial, 4, (0, 0, 1)) @
                       Matrix.Scale(ring_depth, 4, (0, 1, 0)) @
                       Matrix.Scale(0.68, 4, (1, 0, 0))
            )

    bm_ring.to_mesh(mesh_ring)
    bm_ring.free()
    assign_material(obj_ring, mats['graphite'])

    obj_orange, mesh_orange = create_mesh_object("HabitatRings_OrangeTrim", col)
    bm_orange = bmesh.new()

    for y_center in ring_y_coords:
        for i in range(16):
            angle = i * (2.0 * math.pi / 16)
            ox = (r_outer + 0.08) * math.cos(angle)
            oz = (r_outer + 0.08) * math.sin(angle)
            rot_z = Matrix.Rotation(angle, 4, 'Y')

            bmesh.ops.create_cube(
                bm_orange,
                size=1.0,
                matrix=Matrix.Translation((ox, y_center, oz)) @
                       rot_z @
                       Matrix.Scale(0.20, 4, (1, 0, 0)) @
                       Matrix.Scale(ring_depth + 0.1, 4, (0, 1, 0)) @
                       Matrix.Scale(0.58, 4, (0, 0, 1))
            )

    bm_orange.to_mesh(mesh_orange)
    bm_orange.free()
    assign_material(obj_orange, mats['orange'])

    obj_arms, mesh_arms = create_mesh_object("HabitatRings_ConnectingArms", col)
    bm_arms = bmesh.new()

    r_core = 1.75
    arm_length = r_inner - r_core + 0.2

    for y_center in ring_y_coords:
        for angle_deg in [0, 90, 180, 270]:
            angle_rad = math.radians(angle_deg)
            rot_y = Matrix.Rotation(angle_rad, 4, 'Y')
            
            arm_mid_r = (r_core + r_inner) / 2.0
            ax = arm_mid_r * math.sin(angle_rad)
            az = arm_mid_r * math.cos(angle_rad)

            bmesh.ops.create_cube(
                bm_arms,
                size=1.0,
                matrix=Matrix.Translation((ax, y_center, az)) @
                       rot_y @
                       Matrix.Scale(0.68, 4, (1, 0, 0)) @
                       Matrix.Scale(0.85, 4, (0, 1, 0)) @
                       Matrix.Scale(arm_length, 4, (0, 0, 1))
            )

            gusset_r = r_core + 0.5
            gx = gusset_r * math.sin(angle_rad)
            gz = gusset_r * math.cos(angle_rad)
            bmesh.ops.create_cube(
                bm_arms,
                size=1.0,
                matrix=Matrix.Translation((gx, y_center, gz)) @
                       rot_y @
                       Matrix.Scale(1.05, 4, (1, 0, 0)) @
                       Matrix.Scale(1.05, 4, (0, 1, 0)) @
                       Matrix.Scale(0.55, 4, (0, 0, 1))
            )

    for angle_deg in [0, 90, 180, 270]:
        angle_rad = math.radians(angle_deg)
        rot_y = Matrix.Rotation(angle_rad, 4, 'Y')
        cx = (r_outer - 0.4) * math.sin(angle_rad)
        cz = (r_outer - 0.4) * math.cos(angle_rad)

        bmesh.ops.create_cube(
            bm_arms,
            size=1.0,
            matrix=Matrix.Translation((cx, 0.0, cz)) @
                   rot_y @
                   Matrix.Scale(0.48, 4, (1, 0, 0)) @
                   Matrix.Scale(5.3, 4, (0, 1, 0)) @
                   Matrix.Scale(0.48, 4, (0, 0, 1))
        )

    bm_arms.to_mesh(mesh_arms)
    bm_arms.free()
    assign_material(obj_arms, mats['graphite'])

    obj_win, mesh_win = create_mesh_object("HabitatRings_EmissiveWindows", col)
    bm_win = bmesh.new()

    for y_center in ring_y_coords:
        for i in range(32):
            angle = i * (2.0 * math.pi / 32)
            wx = (r_outer + 0.04) * math.cos(angle)
            wz = (r_outer + 0.04) * math.sin(angle)
            rot_z = Matrix.Rotation(angle, 4, 'Y')

            for y_off in [-0.32, +0.32]:
                bmesh.ops.create_cube(
                    bm_win,
                    size=1.0,
                    matrix=Matrix.Translation((wx, y_center + y_off, wz)) @
                           rot_z @
                           Matrix.Scale(0.08, 4, (1, 0, 0)) @
                           Matrix.Scale(0.20, 4, (0, 1, 0)) @
                           Matrix.Scale(0.38, 4, (0, 0, 1))
                )

        for i in range(16):
            angle = i * (2.0 * math.pi / 16) + (math.pi / 16)
            wx = (r_inner - 0.04) * math.cos(angle)
            wz = (r_inner - 0.04) * math.sin(angle)
            rot_z = Matrix.Rotation(angle, 4, 'Y')

            bmesh.ops.create_cube(
                bm_win,
                size=1.0,
                matrix=Matrix.Translation((wx, y_center, wz)) @
                       rot_z @
                       Matrix.Scale(0.08, 4, (1, 0, 0)) @
                       Matrix.Scale(0.28, 4, (0, 1, 0)) @
                       Matrix.Scale(0.42, 4, (0, 0, 1))
            )

    bm_win.to_mesh(mesh_win)
    bm_win.free()
    assign_material(obj_win, mats['windows'])

def build_solar_array_x(col, mats):
    """ Builds array of 4 solar wings in 'X' pattern around rear chassis """
    y_mount = 4.8
    r_chassis = 1.75

    obj_frame, mesh_frame = create_mesh_object("SolarArray_Frames", col)
    bm_frame = bmesh.new()

    x_angles = [45, 135, 225, 315]
    wing_length = 6.4
    wing_width = 1.75
    panel_thick = 0.08

    for angle_deg in x_angles:
        rad = math.radians(angle_deg)
        rot_y = Matrix.Rotation(rad, 4, 'Y')

        hub_x = r_chassis * math.sin(rad)
        hub_z = r_chassis * math.cos(rad)
        bmesh.ops.create_cone(
            bm_frame,
            cap_ends=True,
            cap_tris=False,
            segments=16,
            radius1=0.42,
            radius2=0.42,
            depth=1.1,
            matrix=Matrix.Translation((hub_x, y_mount, hub_z)) @ rot_y @ Matrix.Rotation(math.radians(90), 4, 'X')
        )

        boom_length = 1.8
        boom_mid_r = r_chassis + (boom_length / 2.0)
        bx = boom_mid_r * math.sin(rad)
        bz = boom_mid_r * math.cos(rad)
        bmesh.ops.create_cube(
            bm_frame,
            size=1.0,
            matrix=Matrix.Translation((bx, y_mount, bz)) @
                   rot_y @
                   Matrix.Scale(0.20, 4, (1, 0, 0)) @
                   Matrix.Scale(0.20, 4, (0, 1, 0)) @
                   Matrix.Scale(boom_length, 4, (0, 0, 1))
        )

        panel_start_r = r_chassis + boom_length
        panel_mid_r = panel_start_r + (wing_length / 2.0)
        px = panel_mid_r * math.sin(rad)
        pz = panel_mid_r * math.cos(rad)

        bmesh.ops.create_cube(
            bm_frame,
            size=1.0,
            matrix=Matrix.Translation((px, y_mount, pz)) @
                   rot_y @
                   Matrix.Scale(0.12, 4, (1, 0, 0)) @
                   Matrix.Scale(0.12, 4, (0, 1, 0)) @
                   Matrix.Scale(wing_length, 4, (0, 0, 1))
        )

        for seg in range(5):
            seg_r = panel_start_r + (seg * (wing_length / 4.0))
            sx = seg_r * math.sin(rad)
            sz = seg_r * math.cos(rad)
            bmesh.ops.create_cube(
                bm_frame,
                size=1.0,
                matrix=Matrix.Translation((sx, y_mount, sz)) @
                       rot_y @
                       Matrix.Scale(wing_width + 0.1, 4, (1, 0, 0)) @
                       Matrix.Scale(0.14, 4, (0, 1, 0)) @
                       Matrix.Scale(0.12, 4, (0, 0, 1))
            )

    bm_frame.to_mesh(mesh_frame)
    bm_frame.free()
    assign_material(obj_frame, mats['dark_metal'])

    obj_panels, mesh_panels = create_mesh_object("SolarArray_Panels", col)
    bm_panels = bmesh.new()

    for angle_deg in x_angles:
        rad = math.radians(angle_deg)
        rot_y = Matrix.Rotation(rad, 4, 'Y')
        panel_start_r = r_chassis + 1.8
        
        for seg in range(4):
            seg_mid_r = panel_start_r + (seg + 0.5) * (wing_length / 4.0)
            sx = seg_mid_r * math.sin(rad)
            sz = seg_mid_r * math.cos(rad)

            bmesh.ops.create_cube(
                bm_panels,
                size=1.0,
                matrix=Matrix.Translation((sx, y_mount, sz)) @
                       rot_y @
                       Matrix.Scale(wing_width, 4, (1, 0, 0)) @
                       Matrix.Scale(panel_thick, 4, (0, 1, 0)) @
                       Matrix.Scale((wing_length / 4.0) - 0.10, 4, (0, 0, 1))
            )

    bm_panels.to_mesh(mesh_panels)
    bm_panels.free()
    assign_material(obj_panels, mats['solar'])

    obj_hinge, mesh_hinge = create_mesh_object("SolarArray_OrangeHinges", col)
    bm_hinge = bmesh.new()

    for angle_deg in x_angles:
        rad = math.radians(angle_deg)
        rot_y = Matrix.Rotation(rad, 4, 'Y')
        hx = (r_chassis + 0.5) * math.sin(rad)
        hz = (r_chassis + 0.5) * math.cos(rad)

        bmesh.ops.create_cube(
            bm_hinge,
            size=1.0,
            matrix=Matrix.Translation((hx, y_mount, hz)) @
                   rot_y @
                   Matrix.Scale(0.32, 4, (1, 0, 0)) @
                   Matrix.Scale(0.32, 4, (0, 1, 0)) @
                   Matrix.Scale(0.32, 4, (0, 0, 1))
        )

    bm_hinge.to_mesh(mesh_hinge)
    bm_hinge.free()
    assign_material(obj_hinge, mats['orange'])

def build_rear_thrusters(col, mats):
    """ Builds block of 5 rear thrusters (1 central large main + 4 auxiliary peripheral) """
    # Bring thrusters slightly forward to Y = 6.8 so they are fully framed and illuminated
    y_rear_plate = 6.8
    
    # Rear Engine Mount Bulkhead Plate
    obj_plate, mesh_plate = create_mesh_object("Engine_BulkheadPlate", col)
    bm_plate = bmesh.new()
    bmesh.ops.create_cone(
        bm_plate,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=2.2,
        radius2=2.0,
        depth=0.8,
        matrix=Matrix.Translation((0, y_rear_plate + 0.4, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )
    bm_plate.to_mesh(mesh_plate)
    bm_plate.free()
    assign_material(obj_plate, mats['graphite'])

    # 1. Main Central Thruster Nozzle & Heavy Ribbed Housing
    obj_main_thr, mesh_main_thr = create_mesh_object("Thruster_Main_Exterior", col)
    bm_main = bmesh.new()

    # Outer bell nozzle extending from Y = 7.2 to Y = 9.2
    bmesh.ops.create_cone(
        bm_main,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=0.80,
        radius2=1.35,
        depth=2.0,
        matrix=Matrix.Translation((0, y_rear_plate + 1.8, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )

    # 6 Orange Heat Radiator Fins around Main Nozzle Exterior
    for i in range(6):
        fa = i * (2.0 * math.pi / 6)
        fx = 1.05 * math.cos(fa)
        fz = 1.05 * math.sin(fa)
        rot_f = Matrix.Rotation(fa, 4, 'Y')
        bmesh.ops.create_cube(
            bm_main,
            size=1.0,
            matrix=Matrix.Translation((fx, y_rear_plate + 1.8, fz)) @
                   rot_f @
                   Matrix.Scale(0.14, 4, (1, 0, 0)) @
                   Matrix.Scale(1.9, 4, (0, 1, 0)) @
                   Matrix.Scale(0.40, 4, (0, 0, 1))
        )

    bm_main.to_mesh(mesh_main_thr)
    bm_main.free()
    assign_material(obj_main_thr, mats['dark_metal'])

    # Central Thruster Emissive Core & Rim Glow
    obj_main_core, mesh_main_core = create_mesh_object("Thruster_Main_GlowCore", col)
    bm_main_core = bmesh.new()
    bmesh.ops.create_cone(
        bm_main_core,
        cap_ends=True,
        segments=20,
        radius1=0.65,
        radius2=0.08,
        depth=1.6,
        matrix=Matrix.Translation((0, y_rear_plate + 1.7, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )
    # Bright emissive rim ring at mouth of central thruster nozzle
    bmesh.ops.create_cone(
        bm_main_core,
        cap_ends=True,
        cap_tris=False,
        segments=24,
        radius1=1.36,
        radius2=1.36,
        depth=0.15,
        matrix=Matrix.Translation((0, y_rear_plate + 2.75, 0)) @ Matrix.Rotation(math.radians(90), 4, 'X')
    )
    bm_main_core.to_mesh(mesh_main_core)
    bm_main_core.free()
    assign_material(obj_main_core, mats['engine_glow'])

    # 2. 4 Auxiliary Peripheral Thrusters (Angled slightly outward at 15° so all 4 bells face forward/3-quarter camera view)
    obj_aux_thr, mesh_aux_thr = create_mesh_object("Thrusters_Auxiliary_Exterior", col)
    bm_aux = bmesh.new()

    aux_offset = 1.45
    aux_configs = [
        (+aux_offset, +aux_offset, math.radians(-12), math.radians(12)),
        (+aux_offset, -aux_offset, math.radians(12), math.radians(12)),
        (-aux_offset, +aux_offset, math.radians(-12), math.radians(-12)),
        (-aux_offset, -aux_offset, math.radians(12), math.radians(-12))
    ]

    for ax, az, rot_pitch, rot_yaw in aux_configs:
        rot_matrix = Matrix.Rotation(math.radians(90), 4, 'X') @ Matrix.Rotation(rot_pitch, 4, 'X') @ Matrix.Rotation(rot_yaw, 4, 'Z')
        bmesh.ops.create_cone(
            bm_aux,
            cap_ends=True,
            cap_tris=False,
            segments=16,
            radius1=0.45,
            radius2=0.72,
            depth=1.6,
            matrix=Matrix.Translation((ax, y_rear_plate + 1.5, az)) @ rot_matrix
        )

    bm_aux.to_mesh(mesh_aux_thr)
    bm_aux.free()
    assign_material(obj_aux_thr, mats['graphite'])

    # Auxiliary Thruster Emissive Cores & Outer Glow Rims
    obj_aux_core, mesh_aux_core = create_mesh_object("Thrusters_Auxiliary_GlowCore", col)
    bm_aux_core = bmesh.new()

    for ax, az, rot_pitch, rot_yaw in aux_configs:
        rot_matrix = Matrix.Rotation(math.radians(90), 4, 'X') @ Matrix.Rotation(rot_pitch, 4, 'X') @ Matrix.Rotation(rot_yaw, 4, 'Z')
        bmesh.ops.create_cone(
            bm_aux_core,
            cap_ends=True,
            segments=14,
            radius1=0.38,
            radius2=0.05,
            depth=1.2,
            matrix=Matrix.Translation((ax, y_rear_plate + 1.4, az)) @ rot_matrix
        )
        # Emissive ring at auxiliary nozzle mouth
        bmesh.ops.create_cone(
            bm_aux_core,
            cap_ends=True,
            cap_tris=False,
            segments=16,
            radius1=0.73,
            radius2=0.73,
            depth=0.12,
            matrix=Matrix.Translation((ax, y_rear_plate + 2.25, az)) @ rot_matrix
        )

    bm_aux_core.to_mesh(mesh_aux_core)
    bm_aux_core.free()
    assign_material(obj_aux_core, mats['engine_glow'])

def build_space_station(col, mats):
    """ Assembles all components of the Space Station Character """
    spine = build_central_spine(col, mats)
    docking = build_docking_port(col, mats)
    rings = build_habitat_rings(col, mats)
    solars = build_solar_array_x(col, mats)
    thrusters = build_rear_thrusters(col, mats)

def setup_studio_lighting(col):
    # Key Light (Warm Key from front upper-right)
    key_data = bpy.data.lights.new(name="Key_Light", type='AREA')
    key_data.energy = 8500
    key_data.size = 18.0
    key_data.color = (1.0, 0.94, 0.86)
    key_obj = bpy.data.objects.new(name="Key_Light", object_data=key_data)
    key_obj.location = Vector((25.0, -30.0, 20.0))
    key_obj.rotation_euler = (math.radians(52), math.radians(12), math.radians(-32))
    col.objects.link(key_obj)

    # Fill Light (Cool Fill from front left)
    fill_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_data.energy = 4200
    fill_data.size = 22.0
    fill_data.color = (0.50, 0.70, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    fill_obj.location = Vector((-24.0, -18.0, 8.0))
    fill_obj.rotation_euler = (math.radians(35), math.radians(-40), math.radians(120))
    col.objects.link(fill_obj)

    # Rim / Backlight (Intense Rim highlighting rear chassis, thrusters & solar wings)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_data.energy = 9500
    rim_data.size = 20.0
    rim_data.color = (0.8, 0.92, 1.0)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = Vector((8.0, 26.0, -8.0))
    rim_obj.rotation_euler = (math.radians(-125), math.radians(15), math.radians(-10))
    col.objects.link(rim_obj)

    # Dedicated Rear Engine Light (Highlighting 5 rear thrusters)
    eng_light_data = bpy.data.lights.new(name="Engine_Highlight_Light", type='AREA')
    eng_light_data.energy = 6000
    eng_light_data.size = 10.0
    eng_light_data.color = (0.5, 0.85, 1.0)
    eng_light_obj = bpy.data.objects.new(name="Engine_Highlight_Light", object_data=eng_light_data)
    eng_light_obj.location = Vector((12.0, 14.0, 8.0))
    eng_light_obj.rotation_euler = (math.radians(-50), math.radians(30), math.radians(-30))
    col.objects.link(eng_light_obj)

    # Bottom Bounce Light
    bounce_data = bpy.data.lights.new(name="Bounce_Light", type='AREA')
    bounce_data.energy = 2800
    bounce_data.size = 25.0
    bounce_data.color = (0.3, 0.4, 0.55)
    bounce_obj = bpy.data.objects.new(name="Bounce_Light", object_data=bounce_data)
    bounce_obj.location = Vector((0.0, 0.0, -16.0))
    bounce_obj.rotation_euler = (math.radians(180), 0, 0)
    col.objects.link(bounce_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 38
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)

    # EXACT CAMERA POSITION AND TARGET SPECIFIED IN REQUIREMENTS:
    cam_obj.location = Vector((16.0, -20.0, 12.0))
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
        glare.inputs['Threshold'].default_value = 0.65
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.3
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
    print("=== Building Space Station Character (Asset 04) ===")
    col = clean_scene()
    mats = create_materials()
    build_space_station(col, mats)
    setup_studio_lighting(col)
    setup_camera(col)

    preview_path = r"E:\naves mmo\blender\space_station_character_preview.png"
    glb_path = r"E:\naves mmo\client\assets\space_station_character.glb"

    render_preview(preview_path)
    export_glb(glb_path)
    print("=== Space Station Character asset creation completed successfully! ===")

if __name__ == "__main__":
    main()
