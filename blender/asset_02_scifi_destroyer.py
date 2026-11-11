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
    
    # World setup: Dark space backdrop
    if scene.world is None:
        world = bpy.data.worlds.new("SpaceWorld")
        scene.world = world
    else:
        world = scene.world
    world.use_nodes = True
    w_nodes = world.node_tree.nodes
    w_bsdf = w_nodes.get("Background")
    if w_bsdf:
        w_bsdf.inputs["Color"].default_value = (0.015, 0.02, 0.03, 1.0)
        w_bsdf.inputs["Strength"].default_value = 0.5

    return main_col

def add_procedural_panel_bump(nodes, links, bsdf, strength=0.15, scale=45.0):
    bump_node = nodes.new('ShaderNodeBump')
    bump_node.inputs['Strength'].default_value = strength
    bump_node.inputs['Distance'].default_value = 0.015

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
    voronoi_panel.inputs['Scale'].default_value = 8.0
    links.new(mapping.outputs['Vector'], voronoi_panel.inputs['Vector'])

    panel_ramp = nodes.new('ShaderNodeValToRGB')
    panel_ramp.color_ramp.elements[0].position = 0.0
    panel_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    panel_ramp.color_ramp.elements[1].position = 0.075
    panel_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(voronoi_panel.outputs['Distance'], panel_ramp.inputs['Fac'])

    mix_bump = nodes.new('ShaderNodeMath')
    mix_bump.operation = 'MULTIPLY'
    links.new(noise_bump.outputs['Fac'], mix_bump.inputs[0])
    links.new(panel_ramp.outputs['Color'], mix_bump.inputs[1])

    links.new(mix_bump.outputs['Value'], bump_node.inputs['Height'])
    links.new(bump_node.outputs['Normal'], bsdf.inputs['Normal'])

def add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex, min_rough=0.18, max_rough=0.50):
    geom = nodes.new('ShaderNodeNewGeometry')
    bevel = nodes.new('ShaderNodeBevel')
    bevel.inputs['Radius'].default_value = 0.05

    dot = nodes.new('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    links.new(geom.outputs['Normal'], dot.inputs[0])
    links.new(bevel.outputs['Normal'], dot.inputs[1])

    sub = nodes.new('ShaderNodeMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[0].default_value = 1.0
    links.new(dot.outputs['Value'], sub.inputs[1])

    wear_noise = nodes.new('ShaderNodeTexNoise')
    wear_noise.inputs['Scale'].default_value = 40.0

    mult = nodes.new('ShaderNodeMath')
    mult.operation = 'MULTIPLY'
    links.new(sub.outputs['Value'], mult.inputs[0])
    links.new(wear_noise.outputs['Fac'], mult.inputs[1])

    wear_ramp = nodes.new('ShaderNodeValToRGB')
    wear_ramp.color_ramp.elements[0].position = 0.005
    wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    wear_ramp.color_ramp.elements[1].position = 0.08
    wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(mult.outputs['Value'], wear_ramp.inputs['Fac'])

    # Mix base color with bright silver metallic edge wear (#E2E8F0)
    mix_col = nodes.new('ShaderNodeMixRGB')
    mix_col.inputs['Color1'].default_value = srgb_to_linear(base_color_hex)
    mix_col.inputs['Color2'].default_value = srgb_to_linear("E2E8F0")
    links.new(wear_ramp.outputs['Color'], mix_col.inputs['Factor'])
    links.new(mix_col.outputs['Color'], bsdf.inputs['Base Color'])

    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    rough_noise = nodes.new('ShaderNodeTexNoise')
    rough_noise.inputs['Scale'].default_value = 35.0
    rough_noise.inputs['Detail'].default_value = 6.0
    rough_noise.inputs['Roughness'].default_value = 0.65
    links.new(mapping.outputs['Vector'], rough_noise.inputs['Vector'])

    rough_ramp = nodes.new('ShaderNodeValToRGB')
    rough_ramp.color_ramp.elements[0].position = 0.0
    rough_ramp.color_ramp.elements[0].color = (min_rough, min_rough, min_rough, 1.0)
    rough_ramp.color_ramp.elements[1].position = 1.0
    rough_ramp.color_ramp.elements[1].color = (max_rough, max_rough, max_rough, 1.0)
    links.new(rough_noise.outputs['Fac'], rough_ramp.inputs['Fac'])

    mix_rough = nodes.new('ShaderNodeMixRGB')
    mix_rough.inputs['Color1'].default_value = (max_rough, max_rough, max_rough, 1.0)
    mix_rough.inputs['Color2'].default_value = (0.06, 0.06, 0.06, 1.0)
    links.new(rough_ramp.outputs['Color'], mix_rough.inputs['Color1'])
    links.new(wear_ramp.outputs['Color'], mix_rough.inputs['Factor'])
    links.new(mix_rough.outputs['Color'], bsdf.inputs['Roughness'])

    if "Metallic" in bsdf.inputs:
        mix_met = nodes.new('ShaderNodeMixRGB')
        current_met = bsdf.inputs["Metallic"].default_value
        mix_met.inputs['Color1'].default_value = (current_met, current_met, current_met, 1.0)
        mix_met.inputs['Color2'].default_value = (0.95, 0.95, 0.95, 1.0)
        links.new(wear_ramp.outputs['Color'], mix_met.inputs['Factor'])
        links.new(mix_met.outputs['Color'], bsdf.inputs['Metallic'])

def create_materials():
    materials = {}

    # 1. Crimson Red Satin Hull (#9E2A2B)
    mat_crimson = bpy.data.materials.new(name="MAT_Crimson_Satin_Hull")
    nodes_c = mat_crimson.node_tree.nodes
    links_c = mat_crimson.node_tree.links
    bsdf_c = nodes_c.get("Principled BSDF")
    if bsdf_c:
        bsdf_c.inputs["Base Color"].default_value = srgb_to_linear("9E2A2B")
        bsdf_c.inputs["Metallic"].default_value = 0.35
        bsdf_c.inputs["Roughness"].default_value = 0.30
        add_industrial_pbr_roughness_and_wear(nodes_c, links_c, bsdf_c, "9E2A2B", min_rough=0.18, max_rough=0.50)
        add_procedural_panel_bump(nodes_c, links_c, bsdf_c, strength=0.15, scale=40.0)
    materials['crimson_hull'] = mat_crimson

    # 2. Dark Graphite / Gunmetal Chassis (#2B2D31)
    mat_graphite = bpy.data.materials.new(name="MAT_Graphite_Chassis")
    nodes_g = mat_graphite.node_tree.nodes
    links_g = mat_graphite.node_tree.links
    bsdf_g = nodes_g.get("Principled BSDF")
    if bsdf_g:
        bsdf_g.inputs["Base Color"].default_value = srgb_to_linear("2B2D31")
        bsdf_g.inputs["Metallic"].default_value = 0.85
        bsdf_g.inputs["Roughness"].default_value = 0.25
        add_industrial_pbr_roughness_and_wear(nodes_g, links_g, bsdf_g, "2B2D31", min_rough=0.12, max_rough=0.45)
        add_procedural_panel_bump(nodes_g, links_g, bsdf_g, strength=0.12, scale=50.0)
    materials['graphite_chassis'] = mat_graphite

    # 3. Cockpit Tinted Armored Glass (#1E2024)
    mat_glass = bpy.data.materials.new(name="MAT_Cockpit_Tinted_Glass")
    nodes_gl = mat_glass.node_tree.nodes
    bsdf_gl = nodes_gl.get("Principled BSDF")
    if bsdf_gl:
        bsdf_gl.inputs["Base Color"].default_value = srgb_to_linear("1E2024")
        bsdf_gl.inputs["Metallic"].default_value = 0.95
        bsdf_gl.inputs["Roughness"].default_value = 0.04
        if "Specular IOR Level" in bsdf_gl.inputs:
            bsdf_gl.inputs["Specular IOR Level"].default_value = 0.95
        elif "Specular" in bsdf_gl.inputs:
            bsdf_gl.inputs["Specular"].default_value = 0.95
    materials['cockpit_glass'] = mat_glass

    # 4. Cyan / Ice White Engine Glow (#DDF7FF / #00E5FF, Strength 15.0)
    mat_cyan_glow = bpy.data.materials.new(name="MAT_Cyan_Engine_Glow")
    nodes_cy = mat_cyan_glow.node_tree.nodes
    bsdf_cy = nodes_cy.get("Principled BSDF")
    if bsdf_cy:
        base_color = srgb_to_linear("DDF7FF")
        emit_color = srgb_to_linear("00E5FF")
        bsdf_cy.inputs["Base Color"].default_value = base_color
        for input_name in ["Emission Color", "Emission"]:
            if input_name in bsdf_cy.inputs:
                bsdf_cy.inputs[input_name].default_value = emit_color
                break
        if "Emission Strength" in bsdf_cy.inputs:
            bsdf_cy.inputs["Emission Strength"].default_value = 15.0
    materials['cyan_glow'] = mat_cyan_glow

    # 5. Sensor Optics Lens (Glowing Cyan Core)
    mat_sensor = bpy.data.materials.new(name="MAT_Sensor_Optic")
    bsdf_sen = mat_sensor.node_tree.nodes.get("Principled BSDF")
    if bsdf_sen:
        sen_col = srgb_to_linear("00E5FF")
        bsdf_sen.inputs["Base Color"].default_value = sen_col
        for input_name in ["Emission Color", "Emission"]:
            if input_name in bsdf_sen.inputs:
                bsdf_sen.inputs[input_name].default_value = sen_col
                break
        if "Emission Strength" in bsdf_sen.inputs:
            bsdf_sen.inputs["Emission Strength"].default_value = 10.0
    materials['sensor_optic'] = mat_sensor

    # 6. Heat Sink Radiator Grilles (#18191C)
    mat_radiator = bpy.data.materials.new(name="MAT_Heat_Sink_Radiator")
    bsdf_rad = mat_radiator.node_tree.nodes.get("Principled BSDF")
    if bsdf_rad:
        bsdf_rad.inputs["Base Color"].default_value = srgb_to_linear("18191C")
        bsdf_rad.inputs["Metallic"].default_value = 0.95
        bsdf_rad.inputs["Roughness"].default_value = 0.35
    materials['radiator'] = mat_radiator

    # 7. Exposed Metallic Hydraulic Pipes / Conduits (#8A95A5 Bright Steel/Conduit)
    mat_pipe = bpy.data.materials.new(name="MAT_Hydraulic_Piping")
    nodes_p = mat_pipe.node_tree.nodes
    links_p = mat_pipe.node_tree.links
    bsdf_p = nodes_p.get("Principled BSDF")
    if bsdf_p:
        bsdf_p.inputs["Base Color"].default_value = srgb_to_linear("8A95A5")
        bsdf_p.inputs["Metallic"].default_value = 0.95
        bsdf_p.inputs["Roughness"].default_value = 0.12
        add_industrial_pbr_roughness_and_wear(nodes_p, links_p, bsdf_p, "8A95A5", min_rough=0.08, max_rough=0.28)
    materials['hydraulic_pipe'] = mat_pipe

    return materials

def apply_bevel_and_weighted_normal(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30)
    bev.miter_outer = 'MITER_ARC'

    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_primitive_box(name, location, scale, rotation=(0,0,0), col=None, mat=None, apply_bevel=True, bevel_width=0.04):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = Vector(location)
    obj.scale = Vector(scale)
    obj.rotation_euler = Euler(rotation)
    
    if col:
        col.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
        
    if apply_bevel:
        apply_bevel_and_weighted_normal(obj, width=bevel_width, segments=3)
        
    return obj

def create_octagonal_prism(name, location, scale, chamfer_ratio=0.32, rotation=(0,0,0), col=None, mat=None, apply_bevel=True, bevel_width=0.04):
    """
    Creates an 8-sided AAA octagonal fuselage section with 45-degree chamfers along the longitudinal axis.
    """
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    
    # Select the 4 longitudinal edges parallel to Y axis
    longitudinal_edges = [e for e in bm.edges if abs(e.verts[0].co.y - e.verts[1].co.y) > 0.8]
    
    # Chamfer (bevel) longitudinal edges to create true 45° octagonal cross-section
    chamfer_dist = min(0.5 * chamfer_ratio, 0.22)
    bmesh.ops.bevel(bm, geom=longitudinal_edges, offset=chamfer_dist, segments=1, profile=0.5, affect='EDGES')
    
    for f in bm.faces:
        f.smooth = True
        
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = Vector(location)
    obj.scale = Vector(scale)
    obj.rotation_euler = Euler(rotation)
    
    if col:
        col.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
        
    if apply_bevel:
        apply_bevel_and_weighted_normal(obj, width=bevel_width, segments=3)
        
    return obj

def create_primitive_cylinder(name, location, radius, depth, rotation=(0,0,0), vertices=32, col=None, mat=None, apply_bevel=True, bevel_width=0.02):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, radius1=radius, radius2=radius, depth=depth, segments=vertices)
    for f in bm.faces:
        f.smooth = True
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = Vector(location)
    obj.rotation_euler = Euler(rotation)
    
    if col:
        col.objects.link(obj)
    if mat:
        obj.data.materials.append(mat)
        
    if apply_bevel:
        apply_bevel_and_weighted_normal(obj, width=bevel_width, segments=3)
        
    return obj

# -------------------------------------------------------------
# BUILD SCI-FI DESTROYER GEOMETRY (AAA SPECIFICATION)
# -------------------------------------------------------------

def build_main_hull(col, mats):
    hull_group = []

    # 1. Main Octagonal Central Fuselage Core (45° Chamfered Cross-Section, Dark Graphite)
    core_chassis = create_octagonal_prism(
        "Hull_Core_Chassis",
        location=(0, 0, 0),
        scale=(3.8, 12.0, 2.6),
        chamfer_ratio=0.35,
        col=col,
        mat=mats['graphite_chassis'],
        bevel_width=0.06
    )
    hull_group.append(core_chassis)

    # Upper Sloped Octagonal Dorsal Spine (Crimson Red Satin #9E2A2B)
    dorsal_spine = create_octagonal_prism(
        "Hull_Dorsal_Spine",
        location=(0, 0.4, 1.4),
        scale=(3.2, 9.5, 1.2),
        chamfer_ratio=0.30,
        col=col,
        mat=mats['crimson_hull'],
        bevel_width=0.05
    )
    hull_group.append(dorsal_spine)

    # Dorsal Heat-Sink Radiator Fins (8 parallel cooling fins)
    for i in range(8):
        y_pos = -2.5 + i * 0.9
        rad_fin = create_primitive_box(
            f"Radiator_Fin_{i}",
            location=(0, y_pos, 2.05),
            scale=(2.4, 0.35, 0.25),
            col=col,
            mat=mats['radiator'],
            bevel_width=0.015
        )
        hull_group.append(rad_fin)

    # Ventral Octagonal Belly Armor Plating (Graphite #2B2D31)
    belly_plate = create_octagonal_prism(
        "Hull_Belly_Plate",
        location=(0, 0.2, -1.35),
        scale=(3.4, 10.0, 0.8),
        chamfer_ratio=0.30,
        col=col,
        mat=mats['graphite_chassis'],
        bevel_width=0.05
    )
    hull_group.append(belly_plate)

    # Lateral Armor Wings / Side Sponson Shrouds (Crimson Red Satin)
    for side, sign in [("Port", -1), ("Starboard", 1)]:
        side_armor = create_octagonal_prism(
            f"Hull_Side_Armor_{side}",
            location=(sign * 2.3, 0.5, 0.2),
            scale=(1.2, 9.0, 2.2),
            chamfer_ratio=0.25,
            rotation=(0, 0, sign * math.radians(6)),
            col=col,
            mat=mats['crimson_hull'],
            bevel_width=0.05
        )
        hull_group.append(side_armor)

        # Inset Mechanical Trench along sides
        trench = create_primitive_box(
            f"Hull_Side_Trench_{side}",
            location=(sign * 2.6, 0.2, 0.2),
            scale=(0.5, 7.5, 1.1),
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.02
        )
        hull_group.append(trench)

    return hull_group

def build_nose_and_cockpit(col, mats):
    nose_group = []

    # Forward Tapered Octagonal Nose Shroud (Crimson Red Satin #9E2A2B)
    nose_shroud = create_octagonal_prism(
        "Nose_Armor_Shroud",
        location=(0, 6.8, 0.2),
        scale=(3.0, 3.2, 2.2),
        chamfer_ratio=0.35,
        rotation=(math.radians(-6), 0, 0),
        col=col,
        mat=mats['crimson_hull'],
        bevel_width=0.05
    )
    nose_group.append(nose_shroud)

    # Bow Tip Wedge Shroud
    bow_tip = create_octagonal_prism(
        "Nose_Bow_Tip",
        location=(0, 8.2, 0.0),
        scale=(2.2, 1.6, 1.6),
        chamfer_ratio=0.30,
        rotation=(math.radians(-12), 0, 0),
        col=col,
        mat=mats['crimson_hull'],
        bevel_width=0.04
    )
    nose_group.append(bow_tip)

    # Angled Cockpit Visor Canopy (Dark Tinted Armored Glass #1E2024)
    cockpit_canopy = create_primitive_box(
        "Cockpit_Visor_Canopy",
        location=(0, 6.2, 1.35),
        scale=(2.0, 2.2, 0.7),
        rotation=(math.radians(24), 0, 0),
        col=col,
        mat=mats['cockpit_glass'],
        bevel_width=0.03
    )
    nose_group.append(cockpit_canopy)

    # Cockpit Armored Frame Border (Graphite #2B2D31)
    canopy_frame = create_primitive_box(
        "Cockpit_Canopy_Frame",
        location=(0, 6.3, 1.45),
        scale=(2.15, 2.3, 0.25),
        rotation=(math.radians(24), 0, 0),
        col=col,
        mat=mats['graphite_chassis'],
        bevel_width=0.02
    )
    nose_group.append(canopy_frame)

    # --- 2x2 RECESSED SENSOR MATRIX ---
    sensor_housing = create_primitive_box(
        "Sensor_Array_Housing",
        location=(0, 8.85, -0.1),
        scale=(1.4, 0.3, 1.4),
        rotation=(math.radians(10), 0, 0),
        col=col,
        mat=mats['graphite_chassis'],
        bevel_width=0.02
    )
    nose_group.append(sensor_housing)

    # 4 Recessed Sensor Optics (2x2 Matrix)
    sensor_positions = [
        (-0.4, 0.4),  # Top-Left
        (0.4, 0.4),   # Top-Right
        (-0.4, -0.4), # Bottom-Left
        (0.4, -0.4)   # Bottom-Right
    ]

    for idx, (sx, sz) in enumerate(sensor_positions):
        socket = create_primitive_cylinder(
            f"Sensor_Socket_{idx+1}",
            location=(sx, 8.98, -0.1 + sz),
            radius=0.22,
            depth=0.2,
            rotation=(math.radians(100), 0, 0),
            vertices=24,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.01
        )
        nose_group.append(socket)

        lens = create_primitive_cylinder(
            f"Sensor_Lens_{idx+1}",
            location=(sx, 9.02, -0.1 + sz),
            radius=0.16,
            depth=0.15,
            rotation=(math.radians(100), 0, 0),
            vertices=24,
            col=col,
            mat=mats['sensor_optic'],
            bevel_width=0.005
        )
        nose_group.append(lens)

    return nose_group

def build_articulated_turrets(col, mats):
    """
    Directive 1: Model 2 double-barrel turrets on the bow sides featuring:
    - Cylindrical rotating gimbal base (base giratoria cilíndrica)
    - Elevation pivot joint (pivote de elevación)
    - Ventilated cannon muzzles (bocas de cañón ventiladas con branquias/ranuras)
    """
    turret_group = []

    for side, sign in [("Port", -1), ("Starboard", 1)]:
        base_center = Vector((sign * 2.2, 5.6, -0.15))

        # 1. Recessed Hull Socket Ring
        socket_ring = create_primitive_cylinder(
            f"Turret_Socket_{side}",
            location=base_center + Vector((0, 0, -0.15)),
            radius=0.85,
            depth=0.18,
            rotation=(0, 0, 0),
            vertices=32,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.02
        )
        turret_group.append(socket_ring)

        # 2. Rotating Gimbal Base Disk (Base Giratoria Cilíndrica)
        gimbal_base = create_primitive_cylinder(
            f"Turret_Gimbal_Base_{side}",
            location=base_center + Vector((0, 0, 0.05)),
            radius=0.75,
            depth=0.30,
            rotation=(0, 0, sign * math.radians(12)),
            vertices=32,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.025
        )
        turret_group.append(gimbal_base)

        # Gimbal Azimuth Bevel Collar
        gimbal_collar = create_primitive_cylinder(
            f"Turret_Gimbal_Collar_{side}",
            location=base_center + Vector((0, 0, 0.22)),
            radius=0.62,
            depth=0.12,
            rotation=(0, 0, 0),
            vertices=32,
            col=col,
            mat=mats['radiator'],
            bevel_width=0.015
        )
        turret_group.append(gimbal_collar)

        # 3. Mechanical Elevation Pivot Trunnion (Pivote de Elevación)
        pivot_housing = create_primitive_cylinder(
            f"Turret_Elevation_Pivot_{side}",
            location=base_center + Vector((0, 0.1, 0.38)),
            radius=0.35,
            depth=0.95,
            rotation=(0, math.radians(90), 0),
            vertices=24,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.02
        )
        turret_group.append(pivot_housing)

        # Trunnion End Caps
        for end_sign in [-1, 1]:
            cap = create_primitive_cylinder(
                f"Turret_Pivot_Cap_{side}_{end_sign}",
                location=base_center + Vector((end_sign * 0.48, 0.1, 0.38)),
                radius=0.38,
                depth=0.10,
                rotation=(0, math.radians(90), 0),
                vertices=24,
                col=col,
                mat=mats['radiator'],
                bevel_width=0.01
            )
            turret_group.append(cap)

        # 4. Armored Turret Housing / Mantlet (Pitched upward 8° for dynamic combat pose)
        mantlet_loc = base_center + Vector((0, 0.35, 0.45))
        mantlet = create_octagonal_prism(
            f"Turret_Mantlet_{side}",
            location=mantlet_loc,
            scale=(0.95, 1.4, 0.7),
            chamfer_ratio=0.28,
            rotation=(math.radians(-8), 0, sign * math.radians(12)),
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.025
        )
        turret_group.append(mantlet)

        # Mantlet Crest Sloped Armor Plate
        mantlet_crest = create_primitive_box(
            f"Turret_Mantlet_Plate_{side}",
            location=mantlet_loc + Vector((0, 0, 0.4)),
            scale=(0.8, 1.1, 0.15),
            rotation=(math.radians(-8), 0, sign * math.radians(12)),
            col=col,
            mat=mats['crimson_hull'],
            bevel_width=0.015
        )
        turret_group.append(mantlet_crest)

        # 5. Twin Heavy Cannons with Ventilated Muzzles (Bocas de cañón ventiladas)
        for barrel_idx, offset_x in enumerate([-0.24, 0.24]):
            bx = base_center.x + offset_x
            by = base_center.y + 2.2
            bz = base_center.z + 0.45

            # Main Heavy Barrel Tube
            barrel = create_primitive_cylinder(
                f"Heavy_Cannon_Barrel_{side}_{barrel_idx+1}",
                location=(bx, by, bz),
                radius=0.13,
                depth=3.6,
                rotation=(math.radians(98), 0, sign * math.radians(12)),
                vertices=24,
                col=col,
                mat=mats['hydraulic_pipe'],
                bevel_width=0.01
            )
            turret_group.append(barrel)

            # Ribbed Heat-Sink Cooling Sleeve
            sleeve = create_primitive_cylinder(
                f"Cannon_Heat_Sink_{side}_{barrel_idx+1}",
                location=(bx, base_center.y + 1.2, bz),
                radius=0.19,
                depth=1.4,
                rotation=(math.radians(98), 0, sign * math.radians(12)),
                vertices=24,
                col=col,
                mat=mats['radiator'],
                bevel_width=0.015
            )
            turret_group.append(sleeve)

            # --- VENTILATED MUZZLE BRAKE (Bocas de Cañón Ventiladas) ---
            muzzle_loc = (bx, base_center.y + 3.95, bz)
            muzzle_main = create_primitive_cylinder(
                f"Cannon_Muzzle_Body_{side}_{barrel_idx+1}",
                location=muzzle_loc,
                radius=0.17,
                depth=0.55,
                rotation=(math.radians(98), 0, sign * math.radians(12)),
                vertices=24,
                col=col,
                mat=mats['graphite_chassis'],
                bevel_width=0.01
            )
            turret_group.append(muzzle_main)

            # Muzzle Ventilation Ribs / Gills (3 ringed venting slots)
            for v_idx in range(3):
                v_y = muzzle_loc[1] - 0.15 + (v_idx * 0.12)
                vent_ring = create_primitive_cylinder(
                    f"Cannon_Muzzle_Vent_{side}_{barrel_idx+1}_{v_idx+1}",
                    location=(bx, v_y, bz),
                    radius=0.20,
                    depth=0.04,
                    rotation=(math.radians(98), 0, sign * math.radians(12)),
                    vertices=24,
                    col=col,
                    mat=mats['radiator'],
                    bevel_width=0.005
                )
                turret_group.append(vent_ring)

            # Muzzle Recessed Bore Rim
            bore = create_primitive_cylinder(
                f"Cannon_Muzzle_Bore_{side}_{barrel_idx+1}",
                location=(bx, muzzle_loc[1] + 0.28, bz),
                radius=0.10,
                depth=0.08,
                rotation=(math.radians(98), 0, sign * math.radians(12)),
                vertices=24,
                col=col,
                mat=mats['radiator'],
                bevel_width=0.005
            )
            turret_group.append(bore)

    return turret_group

def build_side_nacelles_and_hydraulics(col, mats):
    """
    Directive 3 (Greebling): Exposed shiny metal hydraulic piping/conduits
    connecting the central octagonal fuselage to the lateral engine nacelles.
    """
    nacelle_group = []

    for side, sign in [("Port", -1), ("Starboard", 1)]:
        # Connecting Wing Strut (Graphite #2B2D31)
        strut = create_octagonal_prism(
            f"Nacelle_Strut_{side}",
            location=(sign * 3.1, -1.0, -0.2),
            scale=(1.4, 1.8, 0.6),
            chamfer_ratio=0.25,
            rotation=(0, sign * math.radians(-12), 0),
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.03
        )
        nacelle_group.append(strut)

        # Primary Lateral Nacelle Pod (Crimson Red Satin #9E2A2B)
        nacelle_pod = create_octagonal_prism(
            f"Nacelle_Pod_{side}",
            location=(sign * 3.9, -1.2, -0.2),
            scale=(1.3, 6.8, 1.6),
            chamfer_ratio=0.32,
            col=col,
            mat=mats['crimson_hull'],
            bevel_width=0.05
        )
        nacelle_group.append(nacelle_pod)

        # Front Intake Shroud
        intake_shroud = create_octagonal_prism(
            f"Nacelle_Intake_{side}",
            location=(sign * 3.9, 2.2, -0.2),
            scale=(1.1, 1.2, 1.4),
            chamfer_ratio=0.28,
            rotation=(math.radians(-10), 0, 0),
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.03
        )
        nacelle_group.append(intake_shroud)

        # Rear Thruster Bell
        rear_cap = create_primitive_cylinder(
            f"Nacelle_Thruster_{side}",
            location=(sign * 3.9, -4.5, -0.2),
            radius=0.55,
            depth=0.8,
            rotation=(math.radians(90), 0, 0),
            vertices=24,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.02
        )
        nacelle_group.append(rear_cap)

        # Auxiliary Thruster Cyan Glow
        thruster_glow = create_primitive_cylinder(
            f"Nacelle_Glow_{side}",
            location=(sign * 3.9, -4.8, -0.2),
            radius=0.42,
            depth=0.3,
            rotation=(math.radians(90), 0, 0),
            vertices=24,
            col=col,
            mat=mats['cyan_glow'],
            bevel_width=0.005
        )
        nacelle_group.append(thruster_glow)

        # --- EXPOSED SHINY METALLIC HYDRAULIC PIPING & MANIFOLDS ---
        pipe_specs = [
            (f"Hydraulic_Pipe_Top_{side}", (sign * 2.8, 0.4, 0.75), 0.14, 5.2, (0, math.radians(90), math.radians(8))),
            (f"Hydraulic_Pipe_Mid_{side}", (sign * 2.9, -1.2, 0.15), 0.13, 6.0, (0, math.radians(90), math.radians(-5))),
            (f"Hydraulic_Pipe_Rear_{side}", (sign * 3.0, -3.0, 0.5), 0.14, 3.8, (math.radians(10), math.radians(75 * sign), 0)),
            (f"Hydraulic_Conduit_Front_{side}", (sign * 2.7, 1.8, -0.2), 0.12, 3.2, (0, math.radians(85 * sign), math.radians(12)))
        ]

        for p_name, p_loc, p_rad, p_depth, p_rot in pipe_specs:
            pipe_obj = create_primitive_cylinder(
                p_name,
                location=p_loc,
                radius=p_rad,
                depth=p_depth,
                rotation=p_rot,
                vertices=24,
                col=col,
                mat=mats['hydraulic_pipe'],
                bevel_width=0.015
            )
            nacelle_group.append(pipe_obj)

            # Hydraulic Pipe Coupling / Flange Bracket
            flange = create_primitive_cylinder(
                f"{p_name}_Flange",
                location=p_loc,
                radius=p_rad * 1.35,
                depth=0.15,
                rotation=p_rot,
                vertices=24,
                col=col,
                mat=mats['graphite_chassis'],
                bevel_width=0.008
            )
            nacelle_group.append(flange)

    # Ventral Under-Hull Rail Loop
    rail_left = create_primitive_cylinder(
        "Ventral_Rail_Port",
        location=(-1.0, -0.5, -1.8),
        radius=0.11,
        depth=6.8,
        rotation=(math.radians(90), 0, 0),
        vertices=24,
        col=col,
        mat=mats['hydraulic_pipe'],
        bevel_width=0.015
    )
    nacelle_group.append(rail_left)

    rail_right = create_primitive_cylinder(
        "Ventral_Rail_Starboard",
        location=(1.0, -0.5, -1.8),
        radius=0.11,
        depth=6.8,
        rotation=(math.radians(90), 0, 0),
        vertices=24,
        col=col,
        mat=mats['hydraulic_pipe'],
        bevel_width=0.015
    )
    nacelle_group.append(rail_right)

    rail_cross = create_primitive_box(
        "Ventral_Rail_Crossbar",
        location=(0, -0.5, -1.8),
        scale=(2.0, 0.3, 0.15),
        col=col,
        mat=mats['graphite_chassis'],
        bevel_width=0.015
    )
    nacelle_group.append(rail_cross)

    return nacelle_group

def build_stern_and_engines(col, mats):
    """
    Directive 2: 4 main rear thrusters with active cyan plasma emission
    (#DDF7FF / #00E5FF, Emission Strength 15.0).
    """
    stern_group = []

    stern_bulkhead = create_octagonal_prism(
        "Stern_Bulkhead_Block",
        location=(0, -5.8, 0.1),
        scale=(3.6, 1.2, 2.5),
        chamfer_ratio=0.30,
        col=col,
        mat=mats['graphite_chassis'],
        bevel_width=0.06
    )
    stern_group.append(stern_bulkhead)

    stern_shroud = create_primitive_box(
        "Stern_Armor_Overhang",
        location=(0, -5.6, 1.35),
        scale=(3.4, 1.4, 0.5),
        col=col,
        mat=mats['crimson_hull'],
        bevel_width=0.04
    )
    stern_group.append(stern_shroud)

    # --- 4 MAIN ENGINES IN 2x2 MATRIX ---
    engine_matrix = [
        (-1.0, 0.65),  # Top-Left
        (1.0, 0.65),   # Top-Right
        (-1.0, -0.55), # Bottom-Left
        (1.0, -0.55)   # Bottom-Right
    ]

    for idx, (ex, ez) in enumerate(engine_matrix):
        eng_num = idx + 1

        nozzle_outer = create_primitive_cylinder(
            f"Main_Engine_Nozzle_{eng_num}",
            location=(ex, -6.3, ez),
            radius=0.75,
            depth=1.4,
            rotation=(math.radians(90), 0, 0),
            vertices=32,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.02
        )
        stern_group.append(nozzle_outer)

        nozzle_ring = create_primitive_cylinder(
            f"Main_Engine_Vectoring_Ring_{eng_num}",
            location=(ex, -6.95, ez),
            radius=0.82,
            depth=0.25,
            rotation=(math.radians(90), 0, 0),
            vertices=32,
            col=col,
            mat=mats['radiator'],
            bevel_width=0.015
        )
        stern_group.append(nozzle_ring)

        inner_core = create_primitive_cylinder(
            f"Main_Engine_Core_Rim_{eng_num}",
            location=(ex, -6.7, ez),
            radius=0.62,
            depth=0.4,
            rotation=(math.radians(90), 0, 0),
            vertices=32,
            col=col,
            mat=mats['graphite_chassis'],
            bevel_width=0.01
        )
        stern_group.append(inner_core)

        # Cyan Engine Reactor Glow Disk (#DDF7FF / #00E5FF, Strength 15.0)
        glow_emitter = create_primitive_cylinder(
            f"Main_Engine_Reactor_Glow_{eng_num}",
            location=(ex, -6.85, ez),
            radius=0.55,
            depth=0.2,
            rotation=(math.radians(90), 0, 0),
            vertices=32,
            col=col,
            mat=mats['cyan_glow'],
            bevel_width=0.005
        )
        stern_group.append(glow_emitter)

    return stern_group

def build_scifi_destroyer(col, mats):
    print("Building AAA Sci-Fi Destroyer geometry...")
    hull = build_main_hull(col, mats)
    nose = build_nose_and_cockpit(col, mats)
    turrets = build_articulated_turrets(col, mats)
    nacelles = build_side_nacelles_and_hydraulics(col, mats)
    engines = build_stern_and_engines(col, mats)
    
    all_parts = hull + nose + turrets + nacelles + engines
    print(f"Sci-Fi Destroyer built with {len(all_parts)} mesh components.")
    return all_parts

# -------------------------------------------------------------
# LIGHTING, CAMERA, RENDER & EXPORT
# -------------------------------------------------------------

def setup_studio_lighting(col):
    # Key Light (Warm Key - 3/4 Front Right Top)
    key_light_data = bpy.data.lights.new(name="Key_Light", type='SPOT')
    key_light_data.energy = 75000
    key_light_data.spot_size = math.radians(75)
    key_light_data.spot_blend = 0.3
    key_light_data.color = (1.0, 0.96, 0.90)
    key_light_obj = bpy.data.objects.new(name="Key_Light", object_data=key_light_data)
    key_light_obj.location = Vector((15.0, 16.0, 12.0))
    key_light_obj.rotation_euler = (math.radians(38), math.radians(-22), math.radians(-38))
    col.objects.link(key_light_obj)

    # Fill Light (Cool Soft Fill - 3/4 Front Left)
    fill_light_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_light_data.energy = 28000
    fill_light_data.size = 12.0
    fill_light_data.color = (0.6, 0.78, 1.0)
    fill_light_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_light_data)
    fill_light_obj.location = Vector((-14.0, 12.0, 6.0))
    fill_light_obj.rotation_euler = (math.radians(20), math.radians(45), math.radians(-90))
    col.objects.link(fill_light_obj)

    # Lower Front Fill Light (Belly & Weapon Turret Fill)
    belly_fill_data = bpy.data.lights.new(name="Belly_Fill_Light", type='AREA')
    belly_fill_data.energy = 22000
    belly_fill_data.size = 10.0
    belly_fill_data.color = (0.7, 0.8, 0.9)
    belly_fill_obj = bpy.data.objects.new(name="Belly_Fill_Light", object_data=belly_fill_data)
    belly_fill_obj.location = Vector((6.0, 10.0, -2.5))
    belly_fill_obj.rotation_euler = (math.radians(-15), math.radians(-20), math.radians(30))
    col.objects.link(belly_fill_obj)

    # Top Sun / Overhead Accent
    sun_data = bpy.data.lights.new(name="Sun_Top", type='SUN')
    sun_data.energy = 3.5
    sun_data.color = (1.0, 0.98, 0.95)
    sun_obj = bpy.data.objects.new(name="Sun_Top", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    col.objects.link(sun_obj)

    # Primary Cyan Rim Light (Port Rear Edge Highlight #00D5FF)
    rim_light_data = bpy.data.lights.new(name="Rim_Light_Port", type='SPOT')
    rim_light_data.energy = 35000
    rim_light_data.spot_size = math.radians(85)
    rim_light_data.spot_blend = 0.35
    rim_light_data.color = srgb_to_linear("00D5FF")[:3]
    rim_light_obj = bpy.data.objects.new(name="Rim_Light_Port", object_data=rim_light_data)
    rim_light_obj.location = Vector((-13.0, -14.0, 8.5))
    rim_light_obj.rotation_euler = (math.radians(-58), math.radians(22), math.radians(18))
    col.objects.link(rim_light_obj)

    # Bottom Bounce Light
    bounce_light_data = bpy.data.lights.new(name="Bounce_Light", type='AREA')
    bounce_light_data.energy = 1500
    bounce_light_data.size = 14.0
    bounce_light_data.color = (0.25, 0.35, 0.5)
    bounce_light_obj = bpy.data.objects.new(name="Bounce_Light", object_data=bounce_light_data)
    bounce_light_obj.location = Vector((0.0, 0.0, -8.0))
    bounce_light_obj.rotation_euler = (math.radians(180), 0, 0)
    col.objects.link(bounce_light_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 55
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)

    # HERO SHOT: Front 3/4 Perspective View showcasing nose, articulated turrets, hydraulics, & top spine
    cam_obj.location = Vector((14.5, 15.5, 9.5))
    target = Vector((0.0, 2.0, 0.2))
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
        glare.inputs['Threshold'].default_value = 0.80
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.2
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
    print("=== Building Sci-Fi Destroyer AAA (Asset 02 - Heavy Sci-Fi Destroyer) ===")
    col = clean_scene()
    mats = create_materials()
    ship_parts = build_scifi_destroyer(col, mats)
    setup_studio_lighting(col)
    setup_camera(col)

    preview_path = r"E:\naves mmo\blender\scifi_destroyer_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_destroyer.glb"

    render_preview(preview_path)
    export_glb(glb_path)
    print("=== All tasks executed successfully! ===")

if __name__ == "__main__":
    main()
