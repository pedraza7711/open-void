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
        w_bsdf.inputs["Color"].default_value = (0.012, 0.015, 0.022, 1.0)
        w_bsdf.inputs["Strength"].default_value = 0.45

    return main_col

def add_procedural_panel_bump(nodes, links, bsdf, strength=0.16, scale=40.0):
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
    voronoi_panel.inputs['Scale'].default_value = 8.0
    links.new(mapping.outputs['Vector'], voronoi_panel.inputs['Vector'])

    panel_ramp = nodes.new('ShaderNodeValToRGB')
    panel_ramp.color_ramp.elements[0].position = 0.0
    panel_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    panel_ramp.color_ramp.elements[1].position = 0.08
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
    bevel.inputs['Radius'].default_value = 0.06

    dot = nodes.new('ShaderNodeVectorMath')
    dot.operation = 'DOT_PRODUCT'
    links.new(geom.outputs['Normal'], dot.inputs[0])
    links.new(bevel.outputs['Normal'], dot.inputs[1])

    sub = nodes.new('ShaderNodeMath')
    sub.operation = 'SUBTRACT'
    sub.inputs[0].default_value = 1.0
    links.new(dot.outputs['Value'], sub.inputs[1])

    wear_noise = nodes.new('ShaderNodeTexNoise')
    wear_noise.inputs['Scale'].default_value = 35.0

    mult = nodes.new('ShaderNodeMath')
    mult.operation = 'MULTIPLY'
    links.new(sub.outputs['Value'], mult.inputs[0])
    links.new(wear_noise.outputs['Fac'], mult.inputs[1])

    wear_ramp = nodes.new('ShaderNodeValToRGB')
    wear_ramp.color_ramp.elements[0].position = 0.005
    wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    wear_ramp.color_ramp.elements[1].position = 0.09
    wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(mult.outputs['Value'], wear_ramp.inputs['Fac'])

    # Mix base color with bright metallic silver edge wear (#E2E8F0)
    mix_col = nodes.new('ShaderNodeMixRGB')
    mix_col.inputs['Color1'].default_value = srgb_to_linear(base_color_hex)
    mix_col.inputs['Color2'].default_value = srgb_to_linear("E2E8F0")
    links.new(wear_ramp.outputs['Color'], mix_col.inputs['Factor'])
    links.new(mix_col.outputs['Color'], bsdf.inputs['Base Color'])

    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    rough_noise = nodes.new('ShaderNodeTexNoise')
    rough_noise.inputs['Scale'].default_value = 30.0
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
    mix_rough.inputs['Color2'].default_value = (0.05, 0.05, 0.05, 1.0)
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

    # 1. Graphite Slate Hull (#2B2A36)
    mat_graphite = bpy.data.materials.new(name="MAT_Graphite_Slate_Hull")
    nodes_g = mat_graphite.node_tree.nodes
    links_g = mat_graphite.node_tree.links
    bsdf_g = nodes_g.get("Principled BSDF")
    if bsdf_g:
        bsdf_g.inputs["Base Color"].default_value = srgb_to_linear("2B2A36")
        bsdf_g.inputs["Metallic"].default_value = 0.80
        bsdf_g.inputs["Roughness"].default_value = 0.28
        add_industrial_pbr_roughness_and_wear(nodes_g, links_g, bsdf_g, "2B2A36", min_rough=0.15, max_rough=0.42)
        add_procedural_panel_bump(nodes_g, links_g, bsdf_g, strength=0.16, scale=36.0)
    materials['graphite_hull'] = mat_graphite

    # 2. Deep Violet / Purple Armor (#A044CD)
    mat_violet = bpy.data.materials.new(name="MAT_Violet_Deep_Armor")
    nodes_v = mat_violet.node_tree.nodes
    links_v = mat_violet.node_tree.links
    bsdf_v = nodes_v.get("Principled BSDF")
    if bsdf_v:
        bsdf_v.inputs["Base Color"].default_value = srgb_to_linear("A044CD")
        bsdf_v.inputs["Metallic"].default_value = 0.55
        bsdf_v.inputs["Roughness"].default_value = 0.28
        add_industrial_pbr_roughness_and_wear(nodes_v, links_v, bsdf_v, "A044CD", min_rough=0.16, max_rough=0.45)
        add_procedural_panel_bump(nodes_v, links_v, bsdf_v, strength=0.14, scale=40.0)
    materials['violet_armor'] = mat_violet

    # 3. Brushed Steel Mechanical Accents (#8A95A5)
    mat_steel = bpy.data.materials.new(name="MAT_Brushed_Steel_Accent")
    nodes_s = mat_steel.node_tree.nodes
    links_s = mat_steel.node_tree.links
    bsdf_s = nodes_s.get("Principled BSDF")
    if bsdf_s:
        bsdf_s.inputs["Base Color"].default_value = srgb_to_linear("8A95A5")
        bsdf_s.inputs["Metallic"].default_value = 0.92
        bsdf_s.inputs["Roughness"].default_value = 0.15
        add_industrial_pbr_roughness_and_wear(nodes_s, links_s, bsdf_s, "8A95A5", min_rough=0.08, max_rough=0.30)
    materials['steel_accent'] = mat_steel

    # 4. Intense Neon Cyan Emission (#00FFFF, Strength 7.0)
    mat_cyan_glow = bpy.data.materials.new(name="MAT_Neon_Cyan_Glow")
    nodes_cy = mat_cyan_glow.node_tree.nodes
    bsdf_cy = nodes_cy.get("Principled BSDF")
    if bsdf_cy:
        emit_color = srgb_to_linear("00FFFF")
        bsdf_cy.inputs["Base Color"].default_value = emit_color
        for input_name in ["Emission Color", "Emission"]:
            if input_name in bsdf_cy.inputs:
                bsdf_cy.inputs[input_name].default_value = emit_color
                break
        if "Emission Strength" in bsdf_cy.inputs:
            bsdf_cy.inputs["Emission Strength"].default_value = 7.0
    materials['cyan_glow'] = mat_cyan_glow

    # 5. Dual Thruster Engine Gradient Glow (#00FFFF Cyan to #FF00FF Magenta, Strength 7.0)
    mat_engine_glow = bpy.data.materials.new(name="MAT_Engine_Gradient_Glow")
    nodes_eg = mat_engine_glow.node_tree.nodes
    links_eg = mat_engine_glow.node_tree.links
    bsdf_eg = nodes_eg.get("Principled BSDF")
    if bsdf_eg:
        tex_coord = nodes_eg.new('ShaderNodeTexCoord')
        mapping = nodes_eg.new('ShaderNodeMapping')
        links_eg.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

        gradient = nodes_eg.new('ShaderNodeTexGradient')
        gradient.gradient_type = 'RADIAL'
        links_eg.new(mapping.outputs['Vector'], gradient.inputs['Vector'])

        color_ramp = nodes_eg.new('ShaderNodeValToRGB')
        color_ramp.color_ramp.elements[0].position = 0.0
        color_ramp.color_ramp.elements[0].color = srgb_to_linear("00FFFF")
        color_ramp.color_ramp.elements[1].position = 0.85
        color_ramp.color_ramp.elements[1].color = srgb_to_linear("FF00FF")
        links_eg.new(gradient.outputs['Color'], color_ramp.inputs['Fac'])

        links_eg.new(color_ramp.outputs['Color'], bsdf_eg.inputs['Base Color'])
        for input_name in ["Emission Color", "Emission"]:
            if input_name in bsdf_eg.inputs:
                links_eg.new(color_ramp.outputs['Color'], bsdf_eg.inputs[input_name])
                break
        if "Emission Strength" in bsdf_eg.inputs:
            bsdf_eg.inputs["Emission Strength"].default_value = 7.0
    materials['engine_glow'] = mat_engine_glow

    # 6. Flight Deck Dark Composite Asphalt (#1C1D21)
    mat_deck = bpy.data.materials.new(name="MAT_Flight_Deck_Composite")
    nodes_d = mat_deck.node_tree.nodes
    links_d = mat_deck.node_tree.links
    bsdf_d = nodes_d.get("Principled BSDF")
    if bsdf_d:
        bsdf_d.inputs["Base Color"].default_value = srgb_to_linear("1C1D21")
        bsdf_d.inputs["Metallic"].default_value = 0.40
        bsdf_d.inputs["Roughness"].default_value = 0.45
        add_procedural_panel_bump(nodes_d, links_d, bsdf_d, strength=0.22, scale=50.0)
    materials['deck_dark'] = mat_deck

    # 7. Procedural Hazard Striping Material (Amber Yellow & Dark Carbon Black)
    mat_hazard = bpy.data.materials.new(name="MAT_Hazard_Stripes")
    nodes_h = mat_hazard.node_tree.nodes
    links_h = mat_hazard.node_tree.links
    bsdf_h = nodes_h.get("Principled BSDF")
    if bsdf_h:
        tex_coord = nodes_h.new('ShaderNodeTexCoord')
        mapping = nodes_h.new('ShaderNodeMapping')
        mapping.inputs['Rotation'].default_value[2] = math.radians(45)
        mapping.inputs['Scale'].default_value[0] = 12.0
        links_h.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

        wave_tex = nodes_h.new('ShaderNodeTexWave')
        wave_tex.wave_type = 'BANDS'
        wave_tex.bands_direction = 'X'
        wave_tex.inputs['Scale'].default_value = 16.0
        wave_tex.inputs['Distortion'].default_value = 0.0
        links_h.new(mapping.outputs['Vector'], wave_tex.inputs['Vector'])

        color_ramp = nodes_h.new('ShaderNodeValToRGB')
        color_ramp.color_ramp.elements[0].position = 0.48
        color_ramp.color_ramp.elements[0].color = srgb_to_linear("F59E0B") # Warning Amber Yellow
        color_ramp.color_ramp.elements[1].position = 0.52
        color_ramp.color_ramp.elements[1].color = srgb_to_linear("111827") # Dark Carbon Black
        links_h.new(wave_tex.outputs['Color'], color_ramp.inputs['Fac'])

        links_h.new(color_ramp.outputs['Color'], bsdf_h.inputs['Base Color'])
        for input_name in ["Emission Color", "Emission"]:
            if input_name in bsdf_h.inputs:
                links_h.new(color_ramp.outputs['Color'], bsdf_h.inputs[input_name])
                break
        if "Emission Strength" in bsdf_h.inputs:
            bsdf_h.inputs["Emission Strength"].default_value = 7.0
        bsdf_h.inputs["Metallic"].default_value = 0.30
        bsdf_h.inputs["Roughness"].default_value = 0.35
    materials['hazard_stripes'] = mat_hazard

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

def create_cylinder_primitive(name, location, scale, vertices=32, rotation=(0,0,0), col=None, mat=None, apply_bevel=True, bevel_width=0.03):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=vertices, radius1=0.5, radius2=0.5, depth=1.0)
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

def create_tapered_wedge(name, location, scale, taper_front=0.5, taper_top=0.8, rotation=(0,0,0), col=None, mat=None, apply_bevel=True, bevel_width=0.04):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    
    # Scale front vertices (+Y) inwards to taper bow
    for v in bm.verts:
        if v.co.y > 0:
            v.co.x *= taper_front
            v.co.z *= taper_top
            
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

# -------------------------------------------------------------
# BUILD SUPER-CARRIER MODEL
# -------------------------------------------------------------

def build_scifi_super_carrier(col, mats):
    m_graphite = mats['graphite_hull']
    m_violet = mats['violet_armor']
    m_steel = mats['steel_accent']
    m_cyan = mats['cyan_glow']
    m_engine = mats['engine_glow']
    m_deck = mats['deck_dark']
    m_hazard = mats['hazard_stripes']

    parts = []

    print("Building Core Hull & Sponsons...")
    # 1. Main Core Fuselage (Massive Heavy Capital Chassis)
    # Length Y = 38m, Width X = 14m, Height Z = 6.5m
    core_hull = create_tapered_wedge(
        "SuperCarrier_Core_Hull",
        location=(0.0, 0.0, 0.0),
        scale=(14.0, 38.0, 6.5),
        taper_front=0.65,
        taper_top=0.85,
        col=col, mat=m_graphite, bevel_width=0.05
    )
    parts.append(core_hull)

    # Ventral Keel Ridge (Lower Heavy Armor Spine)
    ventral_keel = create_tapered_wedge(
        "Ventral_Keel_Spine",
        location=(0.0, 1.0, -3.8),
        scale=(9.0, 32.0, 3.2),
        taper_front=0.5,
        taper_top=0.7,
        rotation=(math.radians(180), 0, 0),
        col=col, mat=m_violet, bevel_width=0.04
    )
    parts.append(ventral_keel)

    # Front Armor Wedge Prow Cap (Heavy Frontal Ram / Prow Shield)
    prow_cap = create_tapered_wedge(
        "SuperCarrier_Prow_Cap",
        location=(0.0, 18.2, 0.2),
        scale=(8.5, 6.0, 5.5),
        taper_front=0.25,
        taper_top=0.6,
        col=col, mat=m_violet, bevel_width=0.04
    )
    parts.append(prow_cap)

    # Prow Emissive Sensor Crest
    prow_sensor = create_primitive_box(
        "Prow_Sensor_Emissive_Strip",
        location=(0.0, 20.8, 0.4),
        scale=(2.2, 0.8, 0.8),
        col=col, mat=m_cyan, apply_bevel=False
    )
    parts.append(prow_sensor)

    # -------------------------------------------------------------
    # REQUIREMENT 2: BAHÍAS DE LANZAMIENTO LATERALES (PORT & STARBOARD)
    # Grandes cavidades de lanzamiento en babor y estribor con luz emisiva cian intensa
    # -------------------------------------------------------------
    print("Building Port & Starboard Side Launch Bays...")
    for side in [-1, 1]:
        s_name = "Port" if side == -1 else "Starboard"
        x_pos = side * 10.5
        
        # Heavy Side Armor Wing Sponson
        sponson = create_tapered_wedge(
            f"Sponson_Main_{s_name}",
            location=(x_pos, -1.0, -0.5),
            scale=(7.2, 30.0, 5.5),
            taper_front=0.7,
            taper_top=0.9,
            col=col, mat=m_graphite, bevel_width=0.04
        )
        parts.append(sponson)

        # Violet Sponson Outer Armor Belt Trim
        belt = create_primitive_box(
            f"Sponson_Armor_Belt_{s_name}",
            location=(x_pos + (side * 3.4), -1.0, 0.0),
            scale=(1.2, 28.0, 4.2),
            col=col, mat=m_violet, bevel_width=0.04
        )
        parts.append(belt)

        # External Sponson Launch Apron with Hazard Warning Stripes
        apron = create_primitive_box(
            f"Sponson_Launch_Apron_{s_name}",
            location=(x_pos + (side * 2.8), 1.0, -2.4),
            scale=(2.2, 18.0, 0.6),
            col=col, mat=m_hazard, bevel_width=0.03
        )
        parts.append(apron)

        # 2 Large Recessed Launch Bay Cavities per side (Forward Bay & Aft Bay)
        for bay_idx, y_center in enumerate([5.5, -5.5]):
            b_label = f"Fwd_{bay_idx}" if bay_idx == 0 else f"Aft_{bay_idx}"
            
            # Recessed Launch Tunnel Cavity (Carved into Sponson Flank)
            cavity = create_primitive_box(
                f"Launch_Bay_Cavity_{s_name}_{b_label}",
                location=(x_pos + (side * 1.6), y_center, -0.2),
                scale=(4.8, 9.2, 3.2),
                col=col, mat=m_deck, bevel_width=0.02
            )
            parts.append(cavity)

            # Intense Cyan Emissive Launch Bay Inner Ceiling & Floor Wall Strips
            inner_glow_top = create_primitive_box(
                f"Launch_Bay_Glow_Top_{s_name}_{b_label}",
                location=(x_pos + (side * 1.0), y_center, 1.1),
                scale=(3.6, 8.5, 0.4),
                col=col, mat=m_cyan, apply_bevel=False
            )
            inner_glow_bot = create_primitive_box(
                f"Launch_Bay_Glow_Bot_{s_name}_{b_label}",
                location=(x_pos + (side * 1.0), y_center, -1.4),
                scale=(3.6, 8.5, 0.4),
                col=col, mat=m_cyan, apply_bevel=False
            )
            inner_glow_rear = create_primitive_box(
                f"Launch_Bay_Glow_Rear_{s_name}_{b_label}",
                location=(x_pos + (side * 0.2), y_center, -0.2),
                scale=(0.3, 8.0, 2.6),
                col=col, mat=m_cyan, apply_bevel=False
            )
            parts.extend([inner_glow_top, inner_glow_bot, inner_glow_rear])

            # Inner Magnetic Launch Catapult Rail
            catapult_rail = create_primitive_box(
                f"Launch_Catapult_Rail_{s_name}_{b_label}",
                location=(x_pos + (side * 1.2), y_center, -1.2),
                scale=(0.9, 8.8, 0.25),
                col=col, mat=m_steel, bevel_width=0.02
            )
            parts.append(catapult_rail)

            # Overhanging Heavy Armor Canopy Frame over launch bay opening
            canopy = create_primitive_box(
                f"Launch_Bay_Canopy_{s_name}_{b_label}",
                location=(x_pos + (side * 3.3), y_center, 1.4),
                scale=(2.0, 10.0, 1.0),
                col=col, mat=m_violet, bevel_width=0.03
            )
            parts.append(canopy)

    # -------------------------------------------------------------
    # REQUIREMENT 1: PISTA DE VUELO SUPERIOR (TOP FLIGHT DECK)
    # Cubierta de vuelo rectangular alargada con marcaciones de pista en cian neón y 4 compuertas cuadradas de hangar
    # -------------------------------------------------------------
    print("Building Top Flight Deck & 4 Hangar Doors...")

    # Superior Flight Deck Sub-Base Structure
    flight_deck_base = create_primitive_box(
        "Top_Flight_Deck_Base_Structure",
        location=(0.0, 1.0, 3.6),
        scale=(11.8, 30.0, 0.8),
        col=col, mat=m_graphite, bevel_width=0.04
    )
    parts.append(flight_deck_base)

    # Flight Deck Surface Runway Plate (Dark Composite Asphalt)
    flight_deck_runway = create_primitive_box(
        "Top_Flight_Deck_Runway_Plate",
        location=(0.0, 1.0, 4.05),
        scale=(10.5, 29.0, 0.3),
        col=col, mat=m_deck, bevel_width=0.02
    )
    parts.append(flight_deck_runway)

    # Violet Runway Edge Trim Armor Borders
    for side in [-1, 1]:
        border = create_primitive_box(
            f"Runway_Edge_Trim_{side}",
            location=(side * 5.4, 1.0, 4.15),
            scale=(0.7, 29.2, 0.35),
            col=col, mat=m_violet, bevel_width=0.03
        )
        parts.append(border)

    # NEON CYAN RUNWAY MARKINGS (#00FFFF Emissive Centerline, Borders, & Landing Target Stripes)
    # A. Centerline Emissive Dashed Stripes (14 Segments along length)
    for i in range(14):
        y_stripe = -12.5 + (i * 2.0)
        stripe = create_primitive_box(
            f"Runway_Centerline_Stripe_{i}",
            location=(0.0, y_stripe, 4.22),
            scale=(0.45, 1.1, 0.05),
            col=col, mat=m_cyan, apply_bevel=False
        )
        parts.append(stripe)

    # B. Bow & Stern Runway Threshold Boundary Glow Bar Lines
    threshold_bow = create_primitive_box(
        "Runway_Threshold_Bow",
        location=(0.0, 14.8, 4.22),
        scale=(8.8, 0.45, 0.05),
        col=col, mat=m_cyan, apply_bevel=False
    )
    threshold_stern = create_primitive_box(
        "Runway_Threshold_Stern",
        location=(0.0, -12.8, 4.22),
        scale=(8.8, 0.45, 0.05),
        col=col, mat=m_cyan, apply_bevel=False
    )
    parts.extend([threshold_bow, threshold_stern])

    # C. Outer Runway Boundary Glowing Edge Strips
    for side in [-1, 1]:
        edge_strip = create_primitive_box(
            f"Runway_Edge_Glow_Strip_{side}",
            location=(side * 4.9, 1.0, 4.22),
            scale=(0.18, 27.5, 0.05),
            col=col, mat=m_cyan, apply_bevel=False
        )
        parts.append(edge_strip)

    # D. 4 COMPUERTAS CUADRADAS DE HANGAR (4 Square Hangar Doors Embedded in Flight Deck)
    # Spaced evenly along the deck Y positions: +10.5, +3.5, -3.5, -10.5
    hangar_y_positions = [10.5, 3.5, -3.5, -10.5]
    for idx, hy in enumerate(hangar_y_positions):
        # Recessed Heavy Steel Frame Outer Rim
        h_frame = create_primitive_box(
            f"Hangar_Door_Frame_{idx}",
            location=(0.0, hy, 4.15),
            scale=(4.0, 4.0, 0.15),
            col=col, mat=m_steel, bevel_width=0.03
        )
        parts.append(h_frame)

        # Hangar Caution Border Frame (Hazard Stripe Trim)
        h_caution = create_primitive_box(
            f"Hangar_Door_Caution_Border_{idx}",
            location=(0.0, hy, 4.18),
            scale=(3.7, 3.7, 0.12),
            col=col, mat=m_hazard, bevel_width=0.02
        )
        parts.append(h_caution)

        # Square Hangar Elevator Door Main Panel
        h_door = create_primitive_box(
            f"Hangar_Door_Panel_{idx}",
            location=(0.0, hy, 4.22),
            scale=(3.1, 3.1, 0.08),
            col=col, mat=m_graphite, bevel_width=0.02
        )
        parts.append(h_door)

        # 4 Glowing Cyan Corner LED Guide Markers per Hangar Door
        for cx in [-1.55, 1.55]:
            for cy in [-1.55, 1.55]:
                led = create_primitive_box(
                    f"Hangar_Door_LED_{idx}_{cx}_{cy}",
                    location=(cx, hy + cy, 4.25),
                    scale=(0.3, 0.3, 0.06),
                    col=col, mat=m_cyan, apply_bevel=False
                )
                parts.append(led)

    # -------------------------------------------------------------
    # REQUIREMENT 3: TORRE DE MANDO Y MÁSTIL (COMMAND TOWER & ANTENNA MAST)
    # Superestructura escalonada de puente con miradores horizontales emisivos cian y mástil alto de sensores/antenas
    # -------------------------------------------------------------
    print("Building Tiered Command Bridge Superstructure & Antenna Mast...")

    bridge_x = 3.6
    bridge_y = -4.5
    bridge_z_base = 4.2

    # Tier 1 Bridge Base Deck
    t1_bridge = create_tapered_wedge(
        "Bridge_Tier1_Base",
        location=(bridge_x, bridge_y, bridge_z_base + 0.8),
        scale=(3.8, 10.0, 1.6),
        taper_front=0.75,
        taper_top=0.85,
        col=col, mat=m_graphite, bevel_width=0.03
    )
    parts.append(t1_bridge)

    # Tier 1 Horizontal Emissive Cyan Viewport Ribbon
    t1_viewport = create_primitive_box(
        "Bridge_Tier1_Horizontal_Viewport",
        location=(bridge_x, bridge_y + 0.5, bridge_z_base + 1.2),
        scale=(3.9, 8.5, 0.28),
        col=col, mat=m_cyan, apply_bevel=False
    )
    parts.append(t1_viewport)

    # Tier 2 Command Deck (Stepped up superstructure)
    t2_bridge = create_tapered_wedge(
        "Bridge_Tier2_Command_Deck",
        location=(bridge_x, bridge_y - 0.5, bridge_z_base + 2.2),
        scale=(3.0, 7.5, 1.4),
        taper_front=0.7,
        taper_top=0.8,
        col=col, mat=m_violet, bevel_width=0.03
    )
    parts.append(t2_bridge)

    # Tier 2 Horizontal Emissive Cyan Viewport Ribbon
    t2_viewport = create_primitive_box(
        "Bridge_Tier2_Horizontal_Viewport",
        location=(bridge_x, bridge_y, bridge_z_base + 2.5),
        scale=(3.1, 6.2, 0.25),
        col=col, mat=m_cyan, apply_bevel=False
    )
    parts.append(t2_viewport)

    # Tier 3 Flag Bridge Citadel (Top Step)
    t3_bridge = create_tapered_wedge(
        "Bridge_Tier3_Citadel",
        location=(bridge_x, bridge_y - 1.0, bridge_z_base + 3.4),
        scale=(2.2, 5.0, 1.2),
        taper_front=0.6,
        taper_top=0.75,
        col=col, mat=m_graphite, bevel_width=0.03
    )
    parts.append(t3_bridge)

    # Tier 3 Top Panoramic Viewport Band
    t3_viewport = create_primitive_box(
        "Bridge_Tier3_Horizontal_Viewport",
        location=(bridge_x, bridge_y - 0.8, bridge_z_base + 3.7),
        scale=(2.3, 4.2, 0.22),
        col=col, mat=m_cyan, apply_bevel=False
    )
    parts.append(t3_viewport)

    # High-Altitude Sensor & Antenna Mast (Rising high above bridge superstructure)
    mast_base_z = bridge_z_base + 4.0
    mast_y = bridge_y - 1.5

    # Main Structural Lattice Spire Column
    mast_spire = create_primitive_box(
        "Sensor_Mast_Main_Spire",
        location=(bridge_x, mast_y, mast_base_z + 3.5),
        scale=(0.45, 0.45, 7.0),
        col=col, mat=m_steel, bevel_width=0.02
    )
    parts.append(mast_spire)

    # Dual Cross-Arm Sensor Gantry Platforms
    gantry1 = create_primitive_box(
        "Sensor_Mast_Gantry_Lower",
        location=(bridge_x, mast_y, mast_base_z + 3.0),
        scale=(3.6, 0.7, 0.25),
        col=col, mat=m_steel, bevel_width=0.02
    )
    gantry2 = create_primitive_box(
        "Sensor_Mast_Gantry_Upper",
        location=(bridge_x, mast_y, mast_base_z + 5.5),
        scale=(2.8, 0.6, 0.22),
        col=col, mat=m_steel, bevel_width=0.02
    )
    parts.extend([gantry1, gantry2])

    # Rotating Primary Long-Range Radar Array Bar
    radar_bar = create_primitive_box(
        "Sensor_Mast_Radar_Array",
        location=(bridge_x, mast_y + 0.3, mast_base_z + 6.5),
        scale=(4.5, 0.35, 0.7),
        col=col, mat=m_violet, bevel_width=0.02
    )
    parts.append(radar_bar)

    # Sensor Array Optical Nodes & Antenna Needles
    for side in [-1, 1]:
        pod = create_cylinder_primitive(
            f"Sensor_Pod_{side}",
            location=(bridge_x + (side * 1.6), mast_y, mast_base_z + 3.0),
            scale=(0.5, 0.5, 0.9),
            col=col, mat=m_cyan, bevel_width=0.02
        )
        needle = create_cylinder_primitive(
            f"Antenna_Needle_{side}",
            location=(bridge_x + (side * 1.2), mast_y, mast_base_z + 6.0),
            scale=(0.1, 0.1, 2.2),
            col=col, mat=m_steel, apply_bevel=False
        )
        parts.extend([pod, needle])

    # Top Mast Navigation Signal Beacon (Cyan Emissive Core)
    top_beacon = create_primitive_box(
        "Sensor_Mast_Beacon",
        location=(bridge_x, mast_y, mast_base_z + 7.2),
        scale=(0.35, 0.35, 0.5),
        col=col, mat=m_cyan, apply_bevel=False
    )
    parts.append(top_beacon)

    # -------------------------------------------------------------
    # REQUIREMENT 4: SISTEMA DE PROPULSIÓN (9 MOTORES)
    # Matriz posterior de 9 propulsores circulares con gradiente cian/magenta (#00FFFF / #FF00FF, Strength 22.0)
    # -------------------------------------------------------------
    print("Building Rear 9-Engine Thruster Matrix System...")

    # Rear Transom Engine Housing Bulkhead
    engine_bulkhead = create_tapered_wedge(
        "Engine_Rear_Bulkhead_Transom",
        location=(0.0, -18.2, 0.2),
        scale=(13.8, 4.5, 6.2),
        taper_front=0.85,
        taper_top=0.9,
        rotation=(0, 0, math.radians(180)),
        col=col, mat=m_graphite, bevel_width=0.04
    )
    parts.append(engine_bulkhead)

    # Violet Engine Armor Surround Cowl
    engine_cowl = create_primitive_box(
        "Engine_Bulkhead_Armor_Cowl",
        location=(0.0, -19.2, 0.2),
        scale=(14.2, 1.8, 6.4),
        col=col, mat=m_violet, bevel_width=0.04
    )
    parts.append(engine_cowl)

    # 9 Circular Thruster Grid Assemblies (3 Rows x 3 Columns Matrix)
    # X spacing = 4.0m, Z spacing = 1.9m
    engine_positions = []
    x_offsets = [-4.0, 0.0, 4.0]
    z_offsets = [1.9, 0.2, -1.5]  # Top row, Mid row, Bot row

    eng_counter = 0
    for row_idx, z_pos in enumerate(z_offsets):
        for col_idx, x_pos in enumerate(x_offsets):
            eng_counter += 1
            e_name = f"Engine_Thruster_{eng_counter}_R{row_idx+1}C{col_idx+1}"

            # Outer Engine Shroud Ring (Heavy Steel Nozzle Rim)
            shroud = create_cylinder_primitive(
                f"{e_name}_Shroud",
                location=(x_pos, -19.6, z_pos),
                scale=(2.6, 1.8, 2.6),
                rotation=(math.radians(90), 0, 0),
                col=col, mat=m_steel, bevel_width=0.03
            )
            parts.append(shroud)

            # Violet Engine Shield Trim Ring
            trim_ring = create_cylinder_primitive(
                f"{e_name}_TrimRing",
                location=(x_pos, -19.4, z_pos),
                scale=(2.8, 0.6, 2.8),
                rotation=(math.radians(90), 0, 0),
                col=col, mat=m_violet, bevel_width=0.02
            )
            parts.append(trim_ring)

            # Inner Recessed Combustion Core (Gradient Emissive Core: Cyan to Magenta #00FFFF / #FF00FF, Strength 22.0)
            core = create_cylinder_primitive(
                f"{e_name}_Gradient_Core",
                location=(x_pos, -19.8, z_pos),
                scale=(2.15, 0.4, 2.15),
                rotation=(math.radians(90), 0, 0),
                col=col, mat=m_engine, apply_bevel=False
            )
            parts.append(core)

            # Thrust Vector Vanes / Heat Sink Flaps (4 cruciform vanes per engine)
            for vane_angle in [0, 90, 180, 270]:
                rad = math.radians(vane_angle)
                vx = x_pos + 1.1 * math.cos(rad)
                vz = z_pos + 1.1 * math.sin(rad)
                vane = create_primitive_box(
                    f"{e_name}_Vane_{vane_angle}",
                    location=(vx, -19.9, vz),
                    scale=(0.18, 0.5, 0.45),
                    rotation=(0, math.radians(vane_angle), 0),
                    col=col, mat=m_steel, apply_bevel=False
                )
                parts.append(vane)

    # 5. Point-Defense Turrets & Surface Greebles
    print("Building Defense Turrets & Structural Greebles...")
    turret_locs = [
        (-5.0, 12.0, 4.3),
        (5.0, 12.0, 4.3),
        (-5.2, -12.0, 4.3),
        (-6.0, 2.0, 3.8),
        (-8.5, 8.0, 1.8),
        (8.5, 8.0, 1.8),
        (-8.5, -4.0, 1.8),
        (8.5, -4.0, 1.8)
    ]

    for t_idx, t_loc in enumerate(turret_locs):
        # Turret Swivel Base Ring
        t_base = create_cylinder_primitive(
            f"PD_Turret_Base_{t_idx}",
            location=t_loc,
            scale=(1.4, 0.4, 1.4),
            col=col, mat=m_violet, bevel_width=0.02
        )
        parts.append(t_base)

        # Turret Gun Housing Cupola
        t_housing = create_primitive_box(
            f"PD_Turret_Housing_{t_idx}",
            location=(t_loc[0], t_loc[1], t_loc[2] + 0.35),
            scale=(1.0, 1.2, 0.6),
            col=col, mat=m_graphite, bevel_width=0.02
        )
        parts.append(t_housing)

        # Dual Autocannon Barrels
        for bx in [-0.25, 0.25]:
            barrel = create_cylinder_primitive(
                f"PD_Turret_Barrel_{t_idx}_{bx}",
                location=(t_loc[0] + bx, t_loc[1] + 0.8, t_loc[2] + 0.35),
                scale=(0.15, 1.4, 0.15),
                rotation=(math.radians(90), 0, 0),
                col=col, mat=m_steel, apply_bevel=False
            )
            parts.append(barrel)

    print(f"Super-Carrier construction complete! Total components: {len(parts)}")
    return parts

# -------------------------------------------------------------
# LIGHTING, CAMERA, COMPOSITOR & EXPORT
# -------------------------------------------------------------

def setup_studio_lighting(col):
    # Key Light (Warm Key - 3/4 Front Right Top)
    key_light_data = bpy.data.lights.new(name="Key_Light", type='SPOT')
    key_light_data.energy = 110000
    key_light_data.spot_size = math.radians(75)
    key_light_data.spot_blend = 0.3
    key_light_data.color = (1.0, 0.96, 0.90)
    key_light_obj = bpy.data.objects.new(name="Key_Light", object_data=key_light_data)
    key_light_obj.location = Vector((28.0, 30.0, 22.0))
    key_light_obj.rotation_euler = (math.radians(38), math.radians(-22), math.radians(-38))
    col.objects.link(key_light_obj)

    # Fill Light (Cool Soft Fill - 3/4 Front Left)
    fill_light_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_light_data.energy = 45000
    fill_light_data.size = 22.0
    fill_light_data.color = (0.6, 0.78, 1.0)
    fill_light_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_light_data)
    fill_light_obj.location = Vector((-26.0, 22.0, 12.0))
    fill_light_obj.rotation_euler = (math.radians(20), math.radians(45), math.radians(-90))
    col.objects.link(fill_light_obj)

    # Overhead Sun / Top Deck Illuminator
    sun_data = bpy.data.lights.new(name="Sun_Top", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.98, 0.95)
    sun_obj = bpy.data.objects.new(name="Sun_Top", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    col.objects.link(sun_obj)

    # Port Launch Bay Accent Light (Cyan Fill Highlight)
    port_accent_data = bpy.data.lights.new(name="Port_Launch_Accent", type='POINT')
    port_accent_data.energy = 35000
    port_accent_data.color = srgb_to_linear("00FFFF")[:3]
    port_accent_obj = bpy.data.objects.new(name="Port_Launch_Accent", object_data=port_accent_data)
    port_accent_obj.location = Vector((-16.0, 0.0, 0.0))
    col.objects.link(port_accent_obj)

    # Starboard Launch Bay Accent Light
    stbd_accent_data = bpy.data.lights.new(name="Stbd_Launch_Accent", type='POINT')
    stbd_accent_data.energy = 35000
    stbd_accent_data.color = srgb_to_linear("00FFFF")[:3]
    stbd_accent_obj = bpy.data.objects.new(name="Stbd_Launch_Accent", object_data=stbd_accent_data)
    stbd_accent_obj.location = Vector((16.0, 0.0, 0.0))
    col.objects.link(stbd_accent_obj)

    # Rear Engine Backlight Rim Light
    engine_rim_data = bpy.data.lights.new(name="Engine_Rim_Light", type='SPOT')
    engine_rim_data.energy = 75000
    engine_rim_data.spot_size = math.radians(85)
    engine_rim_data.color = srgb_to_linear("FF00FF")[:3] # Magenta Rim accent
    engine_rim_obj = bpy.data.objects.new(name="Engine_Rim_Light", object_data=engine_rim_data)
    engine_rim_obj.location = Vector((0.0, -32.0, 10.0))
    engine_rim_obj.rotation_euler = (math.radians(-65), 0, 0)
    col.objects.link(engine_rim_obj)

    # Bottom Bounce Fill
    bounce_data = bpy.data.lights.new(name="Bounce_Light", type='AREA')
    bounce_data.energy = 3500
    bounce_data.size = 25.0
    bounce_data.color = (0.25, 0.35, 0.5)
    bounce_obj = bpy.data.objects.new(name="Bounce_Light", object_data=bounce_data)
    bounce_obj.location = Vector((0.0, 0.0, -14.0))
    bounce_obj.rotation_euler = (math.radians(180), 0, 0)
    col.objects.link(bounce_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 42 # Wide enough to frame the entire 38-meter capital super-carrier
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)

    # HERO PERSPECTIVE SHOT: Stern framing with 9 thrusters, top deck, and command tower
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
        glare.inputs['Threshold'].default_value = 0.70
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.4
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
    print("=== Building Sci-Fi Super-Carrier AAA (Asset 03 - Sci-Fi Super-Carrier) ===")
    col = clean_scene()
    mats = create_materials()
    ship_parts = build_scifi_super_carrier(col, mats)
    setup_studio_lighting(col)
    setup_camera(col)

    preview_path = r"E:\naves mmo\blender\scifi_super_carrier_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_super_carrier.glb"

    render_preview(preview_path)
    export_glb(glb_path)
    print("=== All tasks executed successfully! ===")

if __name__ == "__main__":
    main()
