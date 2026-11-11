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
        w_bsdf.inputs["Color"].default_value = (0.005, 0.007, 0.012, 1.0)
        w_bsdf.inputs["Strength"].default_value = 0.40

    return main_col

def add_bevel_modifier(obj, width=0.04, segments=3):
    if obj and obj.type == 'MESH':
        mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        mod.width = width
        mod.segments = segments
        if hasattr(mod, 'harden_normals'):
            mod.harden_normals = True

def add_panel_bump(nodes, links, bsdf, strength=0.18, scale=35.0):
    bump_node = nodes.new('ShaderNodeBump')
    bump_node.inputs['Strength'].default_value = strength
    bump_node.inputs['Distance'].default_value = 0.018

    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    noise_bump = nodes.new('ShaderNodeTexNoise')
    noise_bump.inputs['Scale'].default_value = scale
    noise_bump.inputs['Detail'].default_value = 6.0
    noise_bump.inputs['Roughness'].default_value = 0.65
    links.new(mapping.outputs['Vector'], noise_bump.inputs['Vector'])

    voronoi_panel = nodes.new('ShaderNodeTexVoronoi')
    voronoi_panel.feature = 'F1'
    voronoi_panel.distance = 'EUCLIDEAN'
    voronoi_panel.inputs['Scale'].default_value = 16.0
    links.new(mapping.outputs['Vector'], voronoi_panel.inputs['Vector'])

    panel_ramp = nodes.new('ShaderNodeValToRGB')
    panel_ramp.color_ramp.elements[0].position = 0.0
    panel_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    panel_ramp.color_ramp.elements[1].position = 0.05
    panel_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(voronoi_panel.outputs['Distance'], panel_ramp.inputs['Fac'])

    mix_bump = nodes.new('ShaderNodeMath')
    mix_bump.operation = 'MULTIPLY'
    links.new(noise_bump.outputs['Fac'], mix_bump.inputs[0])
    links.new(panel_ramp.outputs['Color'], mix_bump.inputs[1])

    links.new(mix_bump.outputs['Value'], bump_node.inputs['Height'])
    links.new(bump_node.outputs['Normal'], bsdf.inputs['Normal'])

def add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex, min_rough=0.18, max_rough=0.55):
    # 1. Bevel & Curvature-based Edge Wear & Silver Metallic Highlights (#E2E8F0 / #C0C8D0)
    geom = nodes.new('ShaderNodeNewGeometry')
    bevel = nodes.new('ShaderNodeBevel')
    bevel.inputs['Radius'].default_value = 0.038

    dot = nodes.new('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    links.new(geom.outputs['Normal'], dot.inputs[0])
    links.new(bevel.outputs['Normal'], dot.inputs[1])

    sub = nodes.new('ShaderNodeMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[0].default_value = 1.0
    links.new(dot.outputs['Value'], sub.inputs[1])

    wear_noise = nodes.new('ShaderNodeTexNoise')
    wear_noise.inputs['Scale'].default_value = 42.0

    mult = nodes.new('ShaderNodeMath')
    mult.operation = 'MULTIPLY'
    links.new(sub.outputs['Value'], mult.inputs[0])
    links.new(wear_noise.outputs['Fac'], mult.inputs[1])

    wear_ramp = nodes.new('ShaderNodeValToRGB')
    wear_ramp.color_ramp.elements[0].position = 0.01
    wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    wear_ramp.color_ramp.elements[1].position = 0.06
    wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(mult.outputs['Value'], wear_ramp.inputs['Fac'])

    # Mix base color with bright silver metallic edge wear (#E2E8F0)
    mix_col = nodes.new('ShaderNodeMixRGB')
    mix_col.inputs['Color1'].default_value = srgb_to_linear(base_color_hex)
    mix_col.inputs['Color2'].default_value = srgb_to_linear("E2E8F0") # Metallic silver edge wear
    links.new(wear_ramp.outputs['Color'], mix_col.inputs['Factor'])
    links.new(mix_col.outputs['Color'], bsdf.inputs['Base Color'])

    # 2. Industrial Noise & Voronoi Roughness Map
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    rough_noise = nodes.new('ShaderNodeTexNoise')
    rough_noise.inputs['Scale'].default_value = 32.0
    rough_noise.inputs['Detail'].default_value = 5.0
    rough_noise.inputs['Roughness'].default_value = 0.60
    links.new(mapping.outputs['Vector'], rough_noise.inputs['Vector'])

    rough_ramp = nodes.new('ShaderNodeValToRGB')
    rough_ramp.color_ramp.elements[0].position = 0.0
    rough_ramp.color_ramp.elements[0].color = (min_rough, min_rough, min_rough, 1.0)
    rough_ramp.color_ramp.elements[1].position = 1.0
    rough_ramp.color_ramp.elements[1].color = (max_rough, max_rough, max_rough, 1.0)
    links.new(rough_noise.outputs['Fac'], rough_ramp.inputs['Fac'])

    # On silver edge wear, drop roughness to 0.08 for crisp specular edge flashes
    mix_rough = nodes.new('ShaderNodeMixRGB')
    mix_rough.inputs['Color1'].default_value = (max_rough, max_rough, max_rough, 1.0)
    mix_rough.inputs['Color2'].default_value = (0.08, 0.08, 0.08, 1.0)
    links.new(rough_ramp.outputs['Color'], mix_rough.inputs['Color1'])
    links.new(wear_ramp.outputs['Color'], mix_rough.inputs['Factor'])
    links.new(mix_rough.outputs['Color'], bsdf.inputs['Roughness'])

    # Boost metallic on worn edges
    if "Metallic" in bsdf.inputs:
        mix_met = nodes.new('ShaderNodeMixRGB')
        current_met = bsdf.inputs["Metallic"].default_value
        mix_met.inputs['Color1'].default_value = (current_met, current_met, current_met, 1.0)
        mix_met.inputs['Color2'].default_value = (0.95, 0.95, 0.95, 1.0)
        links.new(wear_ramp.outputs['Color'], mix_met.inputs['Factor'])
        links.new(mix_met.outputs['Color'], bsdf.inputs['Metallic'])

def create_emissive_material(name, color_hex, strength=6.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = srgb_to_linear(color_hex)
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = srgb_to_linear(color_hex)
            bsdf.inputs['Emission Strength'].default_value = strength
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = srgb_to_linear(color_hex)
    return mat

def create_materials():
    mats = {}

    # 1. Industrial Safety Orange (#D95B14)
    m_orange = bpy.data.materials.new("Mat_IndustrialOrange")
    m_orange.use_nodes = True
    nodes = m_orange.node_tree.nodes
    links = m_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#D95B14')
    bsdf.inputs['Metallic'].default_value = 0.40
    bsdf.inputs['Roughness'].default_value = 0.28
    add_panel_bump(nodes, links, bsdf, strength=0.15, scale=32.0)
    add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, '#D95B14', min_rough=0.18, max_rough=0.52)
    mats['orange'] = m_orange

    # 2. Structural Graphite / Anthracite (#23272A)
    m_graphite = bpy.data.materials.new("Mat_StructuralGraphite")
    m_graphite.use_nodes = True
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#23272A')
    bsdf.inputs['Metallic'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.32
    add_panel_bump(nodes, links, bsdf, strength=0.18, scale=40.0)
    add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, '#23272A', min_rough=0.20, max_rough=0.58)
    mats['graphite'] = m_graphite

    # 3. Galvanized Steel Ducts (#4A525D)
    m_ducts = bpy.data.materials.new("Mat_GalvanizedDucts")
    m_ducts.use_nodes = True
    nodes = m_ducts.node_tree.nodes
    links = m_ducts.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#4A525D')
    bsdf.inputs['Metallic'].default_value = 0.92
    bsdf.inputs['Roughness'].default_value = 0.22
    add_panel_bump(nodes, links, bsdf, strength=0.12, scale=45.0)
    add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, '#4A525D', min_rough=0.15, max_rough=0.48)
    mats['ducts'] = m_ducts

    # 4. Steel Lattice / Truss Metallic (#3A3F47)
    m_lattice = bpy.data.materials.new("Mat_SteelLattice")
    m_lattice.use_nodes = True
    nodes = m_lattice.node_tree.nodes
    links = m_lattice.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear('#3A3F47')
    bsdf.inputs['Metallic'].default_value = 0.94
    bsdf.inputs['Roughness'].default_value = 0.25
    add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, '#3A3F47', min_rough=0.18, max_rough=0.45)
    mats['lattice'] = m_lattice

    # 5. Hazard Warning Stripes (Yellow #E5A100 & Dark Charcoal #151719)
    m_hazard = bpy.data.materials.new("Mat_HazardStripes")
    m_hazard.use_nodes = True
    nodes = m_hazard.node_tree.nodes
    links = m_hazard.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Metallic'].default_value = 0.50
    bsdf.inputs['Roughness'].default_value = 0.32

    tc = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = 0.785398  # 45 deg
    mapping.inputs['Scale'].default_value[0] = 6.0

    sep = nodes.new('ShaderNodeSeparateXYZ')
    links.new(tc.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], sep.inputs['Vector'])

    math_wave = nodes.new('ShaderNodeMath')
    math_wave.operation = 'PINGPONG'
    math_wave.inputs[1].default_value = 0.5
    links.new(sep.outputs['X'], math_wave.inputs[0])

    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.interpolation = 'CONSTANT'
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = srgb_to_linear('#E5A100')
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = srgb_to_linear('#151719')

    links.new(math_wave.outputs['Value'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    add_panel_bump(nodes, links, bsdf, strength=0.10, scale=30.0)
    mats['hazard'] = m_hazard

    # 6. Amber Core & Reactor Emissive (#FF9900, Strength 18.0)
    mats['reactor_glow'] = create_emissive_material("Mat_AmberReactorGlow", '#FF9900', strength=18.0)

    # 7. Warm Amber Window Emissive (#FFB020, Strength 6.0 - AUDIT DIRECTIVE REQUIREMENT)
    mats['window_glow'] = create_emissive_material("Mat_WarmAmberWindowGlow", '#FFB020', strength=6.0)

    # 8. Thruster Nozzle Glow (#FF7700, Strength 22.0)
    mats['thruster_glow'] = create_emissive_material("Mat_ThrusterGlow", '#FF7700', strength=22.0)

    # 9. Cyan Beacon LED (#00E5FF, Strength 16.0)
    mats['cyan_led'] = create_emissive_material("Mat_CyanBeaconLED", '#00E5FF', strength=16.0)

    return mats

def link_and_unlink(obj, col):
    col.objects.link(obj)
    if obj.name in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.unlink(obj)

# -------------------------------------------------------------------
# BUILDER 1: Central Core Superstructure
# -------------------------------------------------------------------
def build_central_core(col, mats):
    print("Building Central Command Core...")
    
    # Octagonal Core Main Body
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.8, depth=7.0, location=(0, 0, 0))
    core = bpy.context.active_object
    core.name = "Central_Core_Body"
    core.data.materials.append(mats['graphite'])
    add_bevel_modifier(core, width=0.05, segments=3)
    link_and_unlink(core, col)

    # Octagonal Outer Armor Shell / Belt
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=5.2, depth=3.5, location=(0, 0, 0))
    belt = bpy.context.active_object
    belt.name = "Central_Core_Armor_Belt"
    belt.data.materials.append(mats['orange'])
    add_bevel_modifier(belt, width=0.04, segments=3)
    link_and_unlink(belt, col)

    # Core Top Deck Plate
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=4.6, depth=0.6, location=(0, 0, 3.8))
    top_deck = bpy.context.active_object
    top_deck.name = "Central_Core_Top_Deck"
    top_deck.data.materials.append(mats['graphite'])
    add_bevel_modifier(top_deck, width=0.03, segments=2)
    link_and_unlink(top_deck, col)

    # 2x2 Circular Reactor Vents / Cores on Roof
    offsets = [(-1.7, -1.7), (-1.7, 1.7), (1.7, -1.7), (1.7, 1.7)]
    for idx, (ox, oy) in enumerate(offsets):
        # Outer Reactor Housing
        bpy.ops.mesh.primitive_cylinder_add(radius=1.2, depth=0.8, location=(ox, oy, 4.1))
        rh = bpy.context.active_object
        rh.name = f"Reactor_Housing_{idx}"
        rh.data.materials.append(mats['graphite'])
        add_bevel_modifier(rh, width=0.03, segments=2)
        link_and_unlink(rh, col)

        # Containment Flange Ring
        bpy.ops.mesh.primitive_torus_add(major_radius=1.15, minor_radius=0.12, location=(ox, oy, 4.5))
        flange = bpy.context.active_object
        flange.name = f"Reactor_Flange_{idx}"
        flange.data.materials.append(mats['orange'])
        link_and_unlink(flange, col)

        # Emissive Core Vent Interior Disk
        bpy.ops.mesh.primitive_cylinder_add(radius=0.95, depth=0.4, location=(ox, oy, 4.2))
        rglow = bpy.context.active_object
        rglow.name = f"Reactor_Glow_Core_{idx}"
        rglow.data.materials.append(mats['reactor_glow'])
        link_and_unlink(rglow, col)

        # Concentric Inner Turbine / Coil Ring inside vent
        bpy.ops.mesh.primitive_torus_add(major_radius=0.6, minor_radius=0.08, location=(ox, oy, 4.35))
        coil = bpy.context.active_object
        coil.name = f"Reactor_Coil_{idx}"
        coil.data.materials.append(mats['ducts'])
        link_and_unlink(coil, col)

        # Protective Vent Grille Slats over Reactor
        for s in range(4):
            angle = s * (math.pi / 4)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ox, oy, 4.48))
            slat = bpy.context.active_object
            slat.name = f"Reactor_Slat_{idx}_{s}"
            slat.scale = (1.8, 0.08, 0.08)
            slat.rotation_euler = (0, 0, angle)
            slat.data.materials.append(mats['ducts'])
            link_and_unlink(slat, col)

    # Core Side Vent Windows / Glowing Amber Inserts
    for i in range(8):
        angle = i * (math.pi / 4) + (math.pi / 8)
        vx = math.cos(angle) * 4.82
        vy = math.sin(angle) * 4.82
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(vx, vy, 0))
        vent = bpy.context.active_object
        vent.name = f"Core_Side_Vent_{i}"
        vent.scale = (0.3, 1.2, 2.2)
        vent.rotation_euler = (0, 0, angle)
        vent.data.materials.append(mats['reactor_glow'])
        link_and_unlink(vent, col)

        # Vent Frame
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(vx * 1.01, vy * 1.01, 0))
        vf = bpy.context.active_object
        vf.name = f"Core_Side_Vent_Frame_{i}"
        vf.scale = (0.35, 1.35, 2.35)
        vf.rotation_euler = (0, 0, angle)
        vf.data.materials.append(mats['hazard'])
        link_and_unlink(vf, col)

    # Core Roof Antenna & Communications Spire
    bpy.ops.mesh.primitive_cylinder_add(radius=0.25, depth=4.0, location=(0, 0, 6.0))
    spire = bpy.context.active_object
    spire.name = "Central_Core_Spire"
    spire.data.materials.append(mats['ducts'])
    link_and_unlink(spire, col)

    # Spire Radar Dishes
    for dz in [5.2, 6.8]:
        bpy.ops.mesh.primitive_cone_add(radius1=0.7, radius2=0.1, depth=0.3, location=(0, 0, dz))
        dish = bpy.context.active_object
        dish.name = f"Core_Radar_Dish_{dz}"
        dish.rotation_euler = (math.radians(180), 0, 0)
        dish.data.materials.append(mats['orange'])
        link_and_unlink(dish, col)

    # Core Spire Beacon LED
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.22, location=(0, 0, 8.1))
    s_led = bpy.context.active_object
    s_led.name = "Spire_Beacon_LED"
    s_led.data.materials.append(mats['cyan_led'])
    link_and_unlink(s_led, col)

    # Underside Docking Cylinder
    bpy.ops.mesh.primitive_cylinder_add(radius=3.2, depth=2.5, location=(0, 0, -4.5))
    und_dock = bpy.context.active_object
    und_dock.name = "Central_Core_Lower_Dock"
    und_dock.data.materials.append(mats['graphite'])
    add_bevel_modifier(und_dock, width=0.04, segments=2)
    link_and_unlink(und_dock, col)

    # Underside Docking Ring Emission & Hazard trim
    bpy.ops.mesh.primitive_torus_add(major_radius=3.0, minor_radius=0.15, location=(0, 0, -5.7))
    dock_ring = bpy.context.active_object
    dock_ring.name = "Lower_Dock_Light_Ring"
    dock_ring.data.materials.append(mats['reactor_glow'])
    link_and_unlink(dock_ring, col)

# -------------------------------------------------------------------
# BUILDER 2: Four Radial X-Arms
# -------------------------------------------------------------------
def build_radial_x_arms(col, mats):
    print("Building 4 Radial X-Arms...")
    
    arm_angles = [0, math.pi / 2, math.pi, 3 * math.pi / 2]
    
    for idx, angle in enumerate(arm_angles):
        rot_matrix = Matrix.Rotation(angle, 4, 'Z')
        
        # 1. Main Spine Box Beam (extends from R=4.5 to R=23.0)
        arm_len = 18.5
        arm_center_r = 4.5 + arm_len / 2.0  # R=13.75
        
        pos = rot_matrix @ Vector((arm_center_r, 0, 0))
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=pos)
        spine = bpy.context.active_object
        spine.name = f"XArm_Spine_{idx}"
        spine.scale = (arm_len, 2.4, 2.2)
        spine.rotation_euler = (0, 0, angle)
        spine.data.materials.append(mats['graphite'])
        add_bevel_modifier(spine, width=0.04, segments=3)
        link_and_unlink(spine, col)

        # Connection Collar at Hub Junction
        junc_pos = rot_matrix @ Vector((4.6, 0, 0))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=junc_pos)
        junc = bpy.context.active_object
        junc.name = f"XArm_Junction_Collar_{idx}"
        junc.scale = (0.8, 2.8, 2.6)
        junc.rotation_euler = (0, 0, angle)
        junc.data.materials.append(mats['hazard'])
        link_and_unlink(junc, col)

        # Top CATWALK / Walkway with Hazard Edges
        cat_pos = rot_matrix @ Vector((arm_center_r, 0, 1.25))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=cat_pos)
        catwalk = bpy.context.active_object
        catwalk.name = f"XArm_Catwalk_{idx}"
        catwalk.scale = (arm_len, 1.6, 0.15)
        catwalk.rotation_euler = (0, 0, angle)
        catwalk.data.materials.append(mats['hazard'])
        link_and_unlink(catwalk, col)

        # Walkway Side Railings
        for side in [-0.85, 0.85]:
            rail_pos = rot_matrix @ Vector((arm_center_r, side, 1.55))
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=rail_pos)
            rail = bpy.context.active_object
            rail.name = f"XArm_Railing_{idx}_{side}"
            rail.scale = (arm_len, 0.06, 0.45)
            rail.rotation_euler = (0, 0, angle)
            rail.data.materials.append(mats['ducts'])
            link_and_unlink(rail, col)

        # 2. Steel Lattice Truss Framework (Diagonal Cross-Braces along Arm)
        num_truss_bays = 9
        bay_step = arm_len / num_truss_bays
        start_r = 4.8
        
        for b in range(num_truss_bays):
            br_x = start_r + (b + 0.5) * bay_step
            
            # Upper and Lower Cross Truss Tubes
            for tz in [1.3, -1.3]:
                t_pos = rot_matrix @ Vector((br_x, 0, tz))
                bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=2.8, location=t_pos)
                truss_tube = bpy.context.active_object
                truss_tube.name = f"XArm_Truss_Cross_{idx}_{b}_{tz}"
                truss_tube.rotation_euler = (math.radians(90), 0, angle)
                truss_tube.data.materials.append(mats['lattice'])
                link_and_unlink(truss_tube, col)

            # Diagonal Lattice Struts (X-Pattern on side profiles)
            for side in [-1.25, 1.25]:
                diag_pos = rot_matrix @ Vector((br_x, side, 0))
                bpy.ops.mesh.primitive_cylinder_add(radius=0.07, depth=2.6, location=diag_pos)
                diag_strut = bpy.context.active_object
                diag_strut.name = f"XArm_Diag_Strut_{idx}_{b}_{side}"
                diag_angle = math.radians(40) if b % 2 == 0 else math.radians(-40)
                diag_strut.rotation_euler = (diag_angle, 0, angle + math.pi/2)
                diag_strut.data.materials.append(mats['lattice'])
                link_and_unlink(diag_strut, col)

        # 3. Galvanized Conduit Pipes / Fuel Ducts running along arm flanks
        for py in [-1.35, 1.35]:
            pipe_pos = rot_matrix @ Vector((arm_center_r, py, 0.4))
            bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=arm_len, location=pipe_pos)
            pipe = bpy.context.active_object
            pipe.name = f"XArm_Pipe_{idx}_{py}"
            pipe.rotation_euler = (0, math.radians(90), angle)
            pipe.data.materials.append(mats['ducts'])
            link_and_unlink(pipe, col)

        # 4. Underside Utility Docking Cradles & Fuel Tanks
        for r_dock in [9.0, 18.0]:
            dock_pos = rot_matrix @ Vector((r_dock, 0, -1.6))
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=dock_pos)
            udock = bpy.context.active_object
            udock.name = f"XArm_Lower_Dock_{idx}_{r_dock}"
            udock.scale = (2.2, 2.8, 0.8)
            udock.rotation_euler = (0, 0, angle)
            udock.data.materials.append(mats['orange'])
            add_bevel_modifier(udock, width=0.03, segments=2)
            link_and_unlink(udock, col)

            # Docking Status LEDs
            for d_side in [-1.1, 1.1]:
                led_p = rot_matrix @ Vector((r_dock, d_side, -2.05))
                bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=led_p)
                dled = bpy.context.active_object
                dled.name = f"Dock_LED_{idx}_{r_dock}_{d_side}"
                dled.data.materials.append(mats['cyan_led'])
                link_and_unlink(dled, col)

            # Fuel Tanks attached to Cradle
            for side in [-1.6, 1.6]:
                tank_pos = rot_matrix @ Vector((r_dock, side, -1.6))
                bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=2.0, location=tank_pos)
                tank = bpy.context.active_object
                tank.name = f"XArm_Fuel_Tank_{idx}_{r_dock}_{side}"
                tank.rotation_euler = (0, math.radians(90), angle)
                tank.data.materials.append(mats['graphite'])
                add_bevel_modifier(tank, width=0.03, segments=2)
                link_and_unlink(tank, col)

        # 5. TERMINAL BLOCK AT ARM END (Radius = 23.0 to 26.5)
        end_r = 24.5
        end_pos = rot_matrix @ Vector((end_r, 0, 0))
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=end_pos)
        end_block = bpy.context.active_object
        end_block.name = f"XArm_Terminal_Block_{idx}"
        end_block.scale = (3.5, 3.8, 3.2)
        end_block.rotation_euler = (0, 0, angle)
        end_block.data.materials.append(mats['orange'])
        add_bevel_modifier(end_block, width=0.05, segments=3)
        link_and_unlink(end_block, col)

        # Terminal Block Hazard Collar
        collar_pos = rot_matrix @ Vector((end_r - 1.2, 0, 0))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=collar_pos)
        collar = bpy.context.active_object
        collar.name = f"XArm_Hazard_Collar_{idx}"
        collar.scale = (0.8, 4.0, 3.4)
        collar.rotation_euler = (0, 0, angle)
        collar.data.materials.append(mats['hazard'])
        link_and_unlink(collar, col)

        # 2x2 Thruster Nozzle Cluster on Arm End Cap
        th_offsets = [(-1.0, -0.9), (-1.0, 0.9), (1.0, -0.9), (1.0, 0.9)]
        for t_idx, (ty, tz) in enumerate(th_offsets):
            th_pos = rot_matrix @ Vector((end_r + 1.8, ty, tz))
            
            # Outer Nozzle Cone
            bpy.ops.mesh.primitive_cone_add(radius1=0.7, radius2=0.5, depth=1.0, location=th_pos)
            nozzle = bpy.context.active_object
            nozzle.name = f"XArm_Thruster_Nozzle_{idx}_{t_idx}"
            nozzle.rotation_euler = (0, math.radians(90), angle)
            nozzle.data.materials.append(mats['graphite'])
            add_bevel_modifier(nozzle, width=0.02, segments=2)
            link_and_unlink(nozzle, col)

            # Glowing Interior Core
            glow_pos = rot_matrix @ Vector((end_r + 1.4, ty, tz))
            bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=0.3, location=glow_pos)
            nglow = bpy.context.active_object
            nglow.name = f"XArm_Thruster_Glow_{idx}_{t_idx}"
            nglow.rotation_euler = (0, math.radians(90), angle)
            nglow.data.materials.append(mats['thruster_glow'])
            link_and_unlink(nglow, col)

        # Forward Sensor Booms / Double Turrets extending from Terminal Block
        for side in [-1.3, 1.3]:
            boom_pos = rot_matrix @ Vector((end_r + 2.8, side, 0.8))
            bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=3.2, location=boom_pos)
            boom = bpy.context.active_object
            boom.name = f"XArm_Sensor_Boom_{idx}_{side}"
            boom.rotation_euler = (0, math.radians(90), angle)
            boom.data.materials.append(mats['ducts'])
            link_and_unlink(boom, col)

            # Sensor Tip LED
            tip_pos = rot_matrix @ Vector((end_r + 4.4, side, 0.8))
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.18, location=tip_pos)
            tip = bpy.context.active_object
            tip.name = f"XArm_Sensor_Tip_{idx}_{side}"
            tip.data.materials.append(mats['cyan_led'])
            link_and_unlink(tip, col)

# -------------------------------------------------------------------
# BUILDER 3: Real Dual-Deck Habitat Ring with 32 Amber Window Pods
# -------------------------------------------------------------------
def build_habitat_ring(col, mats):
    print("Building Real Dual-Deck Habitat Ring (32 Pods, Amber Windows #FFB020)...")
    
    ring_radius_inner = 13.0
    ring_radius_outer = 16.5
    pod_r = (ring_radius_inner + ring_radius_outer) / 2.0  # R=14.75
    
    # 2 Distinct Decks (Upper Deck Z=+2.2, Lower Deck Z=-2.2) with clear 4.4m 3D separation
    z_upper = 2.2
    z_lower = -2.2
    deck_levels = [z_upper, z_lower]
    
    # 1. Four Structural Torus Beams (Upper Inner, Upper Outer, Lower Inner, Lower Outer)
    for z_level in deck_levels:
        for rad in [ring_radius_inner, ring_radius_outer]:
            bpy.ops.mesh.primitive_torus_add(major_radius=rad, minor_radius=0.32, location=(0, 0, z_level))
            ring_beam = bpy.context.active_object
            ring_beam.name = f"Habitat_Ring_Beam_Z{z_level}_R{rad}"
            ring_beam.data.materials.append(mats['graphite'])
            link_and_unlink(ring_beam, col)

    # 2. Vertical & Diagonal Lattice Ties ("Tirantes de Retícula") Connecting Upper and Lower Decks
    num_posts = 32
    for p in range(num_posts):
        p_angle = p * (2 * math.pi / num_posts)
        next_angle = (p + 1) * (2 * math.pi / num_posts)
        
        for rad in [ring_radius_inner, ring_radius_outer]:
            px = math.cos(p_angle) * rad
            py = math.sin(p_angle) * rad
            
            # Vertical Structural Tie Column
            bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=abs(z_upper - z_lower), location=(px, py, 0))
            post = bpy.context.active_object
            post.name = f"Habitat_Vertical_Tie_{p}_{rad}"
            post.data.materials.append(mats['lattice'])
            link_and_unlink(post, col)

            # Inter-deck Diagonal X-Brace Tie Struts (Tirantes Cruzados de Retícula)
            n_px = math.cos(next_angle) * rad
            n_py = math.sin(next_angle) * rad
            
            # Strut from Upper(p) to Lower(p+1)
            mid_x = (px + n_px) / 2.0
            mid_y = (py + n_py) / 2.0
            dx = n_px - px
            dy = n_py - py
            dz = z_lower - z_upper
            strut_len = math.sqrt(dx*dx + dy*dy + dz*dz)
            
            bpy.ops.mesh.primitive_cylinder_add(radius=0.10, depth=strut_len, location=(mid_x, mid_y, 0))
            strut = bpy.context.active_object
            strut.name = f"Habitat_XBrace_Tie_1_{p}_{rad}"
            pitch = math.atan2(dz, math.hypot(dx, dy))
            yaw = math.atan2(dy, dx)
            strut.rotation_euler = (0, math.pi/2 - pitch, yaw)
            strut.data.materials.append(mats['lattice'])
            link_and_unlink(strut, col)

    # 3. EXACTLY 32 MODULAR HABITAT PODS (16 Upper Deck + 16 Lower Deck)
    num_pods_per_deck = 16
    pod_count = 0

    for d_idx, z_pos in enumerate(deck_levels):
        deck_name = "Upper" if d_idx == 0 else "Lower"
        # Stagger lower deck pods slightly relative to upper deck for architectural rhythm
        angle_offset = 0.0 if d_idx == 0 else (math.pi / num_pods_per_deck)
        
        for i in range(num_pods_per_deck):
            angle = i * (2 * math.pi / num_pods_per_deck) + angle_offset
            rot_matrix = Matrix.Rotation(angle, 4, 'Z')
            pod_center = rot_matrix @ Vector((pod_r, 0, z_pos))
            pod_count += 1

            # Main Habitat Pod Hull (Chamfered Modular Box)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=pod_center)
            pod = bpy.context.active_object
            pod.name = f"Habitat_Pod_{deck_name}_{i}"
            pod.scale = (2.8, 2.2, 1.5)
            pod.rotation_euler = (0, 0, angle)
            pod.data.materials.append(mats['orange'])
            add_bevel_modifier(pod, width=0.05, segments=3)
            link_and_unlink(pod, col)

            # Pod Structural Graphite Frame & End Caps
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=pod_center)
            pframe = bpy.context.active_object
            pframe.name = f"Habitat_Pod_Frame_{deck_name}_{i}"
            pframe.scale = (2.9, 0.45, 1.6)
            pframe.rotation_euler = (0, 0, angle)
            pframe.data.materials.append(mats['graphite'])
            add_bevel_modifier(pframe, width=0.03, segments=2)
            link_and_unlink(pframe, col)

            # AUDIT DIRECTIVE 1: ROWS OF WARM AMBER EMISSIVE WINDOWS (#FFB020, Strength 6.0)
            # Two horizontal rows of window ports along the outer wall of each pod
            for row_z in [z_pos + 0.32, z_pos - 0.32]:
                for w_offset in [-0.7, 0.0, 0.7]:
                    w_pos = rot_matrix @ Vector((pod_r + 1.42, w_offset, row_z))
                    bpy.ops.mesh.primitive_cube_add(size=1.0, location=w_pos)
                    win = bpy.context.active_object
                    win.name = f"Amber_Window_{deck_name}_{i}_{row_z:.1f}_{w_offset:.1f}"
                    win.scale = (0.06, 0.42, 0.28)
                    win.rotation_euler = (0, 0, angle)
                    win.data.materials.append(mats['window_glow'])
                    link_and_unlink(win, col)

                    # Window Graphite Surround Bezel
                    bpy.ops.mesh.primitive_cube_add(size=1.0, location=w_pos)
                    wbezel = bpy.context.active_object
                    wbezel.name = f"Amber_Window_Bezel_{deck_name}_{i}_{row_z:.1f}_{w_offset:.1f}"
                    wbezel.scale = (0.04, 0.48, 0.34)
                    wbezel.rotation_euler = (0, 0, angle)
                    wbezel.data.materials.append(mats['graphite'])
                    link_and_unlink(wbezel, col)

            # Outer Observation Port Center Light Strips
            obs_pos = rot_matrix @ Vector((pod_r + 1.43, 0.0, z_pos))
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=obs_pos)
            obs_win = bpy.context.active_object
            obs_win.name = f"Amber_Obs_Window_{deck_name}_{i}"
            obs_win.scale = (0.08, 0.25, 0.85)
            obs_win.rotation_euler = (0, 0, angle)
            obs_win.data.materials.append(mats['window_glow'])
            link_and_unlink(obs_win, col)

            # External Heat Sink Radiator Panels Flanking Each Pod
            for r_side in [-1.2, 1.2]:
                rad_pos = rot_matrix @ Vector((pod_r + 1.45, r_side, z_pos))
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=rad_pos)
                rad_fin = bpy.context.active_object
                rad_fin.name = f"Habitat_Radiator_{deck_name}_{i}_{r_side}"
                rad_fin.scale = (0.18, 0.15, 1.3)
                rad_fin.rotation_euler = (0, 0, angle)
                rad_fin.data.materials.append(mats['ducts'])
                link_and_unlink(rad_fin, col)

    print(f"Successfully generated {pod_count} Habitat Pods with Warm Amber Windows!")

    # 4. Dual-Tier Radial Structural Spokes linking Habitat Ring to Central Core & X-Arms
    num_spokes = 16
    for s in range(num_spokes):
        s_angle = s * (2 * math.pi / num_spokes)
        rot_matrix = Matrix.Rotation(s_angle, 4, 'Z')
        
        for z_s in deck_levels:
            spoke_center = rot_matrix @ Vector(((4.8 + ring_radius_inner) / 2.0, 0, z_s * 0.7))
            spoke_len = ring_radius_inner - 4.8
            
            bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=spoke_len, location=spoke_center)
            spoke = bpy.context.active_object
            spoke.name = f"Ring_Core_Spoke_{s}_{z_s}"
            
            tilt = math.radians(10) if z_s > 0 else math.radians(-10)
            spoke.rotation_euler = (tilt, math.radians(90), s_angle)
            spoke.data.materials.append(mats['lattice'])
            link_and_unlink(spoke, col)

# -------------------------------------------------------------------
# STUDIO LIGHTING & CAMERA SETUP
# -------------------------------------------------------------------
def setup_studio_lighting(col):
    print("Setting up Studio Lighting...")
    
    # Key Light (Warm Sun/Area Light)
    key_data = bpy.data.lights.new(name="Key_Light", type='AREA')
    key_data.energy = 7500
    key_data.size = 22.0
    key_data.color = (1.0, 0.94, 0.88)
    key_obj = bpy.data.objects.new(name="Key_Light", object_data=key_data)
    key_obj.location = Vector((22.0, -18.0, 20.0))
    key_obj.rotation_euler = (math.radians(52), math.radians(15), math.radians(-38))
    col.objects.link(key_obj)

    # Fill Light (Cool Blue Area Light)
    fill_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_data.energy = 3200
    fill_data.size = 26.0
    fill_data.color = (0.55, 0.72, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    fill_obj.location = Vector((-20.0, -15.0, 14.0))
    fill_obj.rotation_euler = (math.radians(45), math.radians(-25), math.radians(45))
    col.objects.link(fill_obj)

    # Rim / Back Light (High Intensity Crisp Cyan Silhouette Rim)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_data.energy = 11000
    rim_data.size = 20.0
    rim_data.color = (0.7, 0.9, 1.0)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = Vector((-12.0, 24.0, 18.0))
    rim_obj.rotation_euler = (math.radians(-45), math.radians(30), math.radians(-140))
    col.objects.link(rim_obj)

    # Bottom Ambient Bounce Light
    bounce_data = bpy.data.lights.new(name="Bounce_Light", type='AREA')
    bounce_data.energy = 2800
    bounce_data.size = 24.0
    bounce_data.color = (0.45, 0.55, 0.65)
    bounce_obj = bpy.data.objects.new(name="Bounce_Light", object_data=bounce_data)
    bounce_obj.location = Vector((0.0, 0.0, -14.0))
    bounce_obj.rotation_euler = (math.radians(180), 0, 0)
    col.objects.link(bounce_obj)

def setup_camera(col):
    print("Setting up 3/4 Isometric Camera...")
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 40
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)

    # CAMERA POSITION: (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.0)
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
        glare.inputs['Threshold'].default_value = 0.55
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.4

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
    print("=== Building Deep Space Hub Station (Asset 06) ===")
    col = clean_scene()
    mats = create_materials()

    build_central_core(col, mats)
    build_radial_x_arms(col, mats)
    build_habitat_ring(col, mats)

    setup_studio_lighting(col)
    setup_camera(col)

    preview_path = r"E:\naves mmo\blender\deep_space_hub_station_preview.png"
    glb_path = r"E:\naves mmo\client\assets\deep_space_hub_station.glb"

    render_preview(preview_path)
    export_glb(glb_path)
    print("=== Deep Space Hub Station Asset creation completed successfully! ===")

if __name__ == "__main__":
    main()
