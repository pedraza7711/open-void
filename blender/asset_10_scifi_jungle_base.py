import bpy
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    """ Cleans up scene objects and creates clean active collection """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def create_bevel_and_smooth(obj, bevel_width=0.04, segments=3):
    """ Applies smooth shading, Bevel modifier, and Weighted Normal for CAD AAA shading """
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    
    if hasattr(obj.data, "polygons"):
        for poly in obj.data.polygons:
            poly.use_smooth = True
            
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = bevel_width
    bevel.segments = segments
    bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_materials():
    materials = {}
    
    # 1. Olive Camo Stilts (#2E3B2B -> linear ~ (0.025, 0.043, 0.022, 1.0)) with Moss Noise Mix
    mat_olive = bpy.data.materials.new(name="Mat_OliveCamo")
    nodes = mat_olive.node_tree.nodes
    links = mat_olive.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 45.0
    if 'Detail' in tex_noise.inputs:
        tex_noise.inputs['Detail'].default_value = 5.0

    c_ramp = nodes.new(type='ShaderNodeValToRGB')
    c_ramp.color_ramp.elements[0].position = 0.35
    c_ramp.color_ramp.elements[0].color = (0.025, 0.043, 0.022, 1.0) # Olive Camo
    c_ramp.color_ramp.elements[1].position = 0.70
    c_ramp.color_ramp.elements[1].color = (0.068, 0.148, 0.027, 1.0) # Moss Green
    
    links.new(tex_noise.outputs['Factor'], c_ramp.inputs['Fac'])
    if 'Base Color' in bsdf.inputs:
        links.new(c_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.35
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.48
        
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.08
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['olive_camo'] = mat_olive

    # 2. Moss Green Tint (#4A6B2F -> linear ~ (0.068, 0.148, 0.027, 1.0))
    mat_moss = bpy.data.materials.new(name="Mat_MossTint")
    nodes = mat_moss.node_tree.nodes
    links = mat_moss.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.068, 0.148, 0.027, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.05
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.85
        
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 30.0
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.22
    links.new(tex_noise.outputs[0], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['moss'] = mat_moss

    # 3. Jungle Soil & Mud Ground
    mat_ground = bpy.data.materials.new(name="Mat_JungleGround")
    nodes = mat_ground.node_tree.nodes
    links = mat_ground.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 18.0
    c_ramp_g = nodes.new(type='ShaderNodeValToRGB')
    c_ramp_g.color_ramp.elements[0].position = 0.3
    c_ramp_g.color_ramp.elements[0].color = (0.015, 0.025, 0.012, 1.0) # Mud
    c_ramp_g.color_ramp.elements[1].position = 0.7
    c_ramp_g.color_ramp.elements[1].color = (0.045, 0.10, 0.020, 1.0) # Moss ground
    links.new(tex_noise.outputs['Factor'], c_ramp_g.inputs['Fac'])

    if 'Base Color' in bsdf.inputs:
        links.new(c_ramp_g.outputs['Color'], bsdf.inputs['Base Color'])
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.0
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.88
        
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.4
    links.new(tex_noise.outputs[0], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['ground'] = mat_ground

    # 4. Industrial Orange (#D4521B -> linear ~ (0.627, 0.082, 0.010, 1.0))
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.627, 0.082, 0.010, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.25
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.35
        
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 140.0
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.04
    links.new(tex_noise.outputs[0], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['orange'] = mat_orange

    # 5. Translucent Glass (Geodesic Dome)
    mat_glass = bpy.data.materials.new(name="Mat_TranslucentGlass")
    nodes = mat_glass.node_tree.nodes
    links = mat_glass.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.85, 0.92, 1.0, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.0
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.06
    if 'Transmission Weight' in bsdf.inputs:
        bsdf.inputs['Transmission Weight'].default_value = 0.88
    elif 'Transmission' in bsdf.inputs:
        bsdf.inputs['Transmission'].default_value = 0.88
    if 'IOR' in bsdf.inputs:
        bsdf.inputs['IOR'].default_value = 1.45
    materials['glass'] = mat_glass

    # 6. Titanium Skeleton (#8A9099 -> linear ~ (0.25, 0.28, 0.32, 1.0))
    mat_titanium = bpy.data.materials.new(name="Mat_TitaniumSkeleton")
    nodes = mat_titanium.node_tree.nodes
    links = mat_titanium.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.25, 0.28, 0.32, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.9
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.22
    materials['titanium'] = mat_titanium

    # 7. Warm Interior Light (#FFB443 -> linear ~ (1.0, 0.45, 0.057, 1.0))
    mat_warm_light = bpy.data.materials.new(name="Mat_WarmInteriorLight")
    nodes = mat_warm_light.node_tree.nodes
    links = mat_warm_light.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    warm_color = (1.0, 0.45, 0.057, 1.0)
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = warm_color
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = warm_color
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 14.0
    materials['warm_light'] = mat_warm_light

    # 8. Industrial Yellow (#F3AD1B -> linear ~ (0.90, 0.41, 0.009, 1.0))
    mat_yellow = bpy.data.materials.new(name="Mat_IndustrialYellow")
    nodes = mat_yellow.node_tree.nodes
    links = mat_yellow.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.90, 0.41, 0.009, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.3
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.3
    materials['yellow'] = mat_yellow

    # 9. Hazard Stripe Material (Procedural 45° stripes)
    mat_hazard = bpy.data.materials.new(name="Mat_HazardStripe")
    nodes = mat_hazard.node_tree.nodes
    links = mat_hazard.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    v_rot = nodes.new(type='ShaderNodeVectorRotate')
    v_rot.rotation_type = 'AXIS_ANGLE'
    if 'Angle' in v_rot.inputs:
        v_rot.inputs['Angle'].default_value = math.radians(45)
    if 'Axis' in v_rot.inputs:
        v_rot.inputs['Axis'].default_value = (0.0, 0.0, 1.0)
        
    sep_xyz = nodes.new(type='ShaderNodeSeparateXYZ')
    math_mult = nodes.new(type='ShaderNodeMath')
    math_mult.operation = 'MULTIPLY'
    math_mult.inputs[1].default_value = 8.0
    
    math_frac = nodes.new(type='ShaderNodeMath')
    math_frac.operation = 'FRACT'
    
    c_ramp = nodes.new(type='ShaderNodeValToRGB')
    c_ramp.color_ramp.elements[0].position = 0.48
    c_ramp.color_ramp.elements[0].color = (0.90, 0.41, 0.009, 1.0) # Yellow
    c_ramp.color_ramp.elements[1].position = 0.50
    c_ramp.color_ramp.elements[1].color = (0.015, 0.015, 0.015, 1.0) # Dark Graphite
    
    links.new(tex_coord.outputs['Generated'], v_rot.inputs['Vector'])
    links.new(v_rot.outputs['Vector'], sep_xyz.inputs['Vector'])
    links.new(sep_xyz.outputs['X'], math_mult.inputs[0])
    links.new(math_mult.outputs[0], math_frac.inputs[0])
    links.new(math_frac.outputs[0], c_ramp.inputs['Fac'])
    if 'Base Color' in bsdf.inputs:
        links.new(c_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.4
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.35
        
    links.new(bsdf.outputs[0], out_node.inputs[0])
    materials['hazard_stripe'] = mat_hazard

    # 10. Damp Teak Wood (#5C4033 -> linear ~ (0.106, 0.048, 0.031, 1.0))
    mat_teak = bpy.data.materials.new(name="Mat_TeakWood")
    nodes = mat_teak.node_tree.nodes
    links = mat_teak.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.106, 0.048, 0.031, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.05
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.42
        
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 80.0
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.08
    links.new(tex_noise.outputs[0], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['teak'] = mat_teak

    # 11. Dark Graphite Metal (#1A1D20 -> linear ~ (0.015, 0.018, 0.022, 1.0))
    mat_dark = bpy.data.materials.new(name="Mat_DarkMetal")
    nodes = mat_dark.node_tree.nodes
    links = mat_dark.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.015, 0.018, 0.022, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.85
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.3
    materials['dark_metal'] = mat_dark

    # 12. Cyan Steam Glow Vents
    mat_cyan_glow = bpy.data.materials.new(name="Mat_CyanSteamGlow")
    nodes = mat_cyan_glow.node_tree.nodes
    links = mat_cyan_glow.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    cyan_color = (0.1, 0.8, 1.0, 1.0)
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = cyan_color
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = cyan_color
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 6.0
    materials['cyan_glow'] = mat_cyan_glow

    return materials

def build_jungle_terrain_and_stilts(materials):
    """ 1. Pilotes de Sustentación Selvática (4 main tall support stilts + tropical ground) """

    # Tropical Jungle Ground Slab
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=22.0, depth=0.6, location=(0, 0, -0.3))
    ground = bpy.context.active_object
    ground.name = "Jungle_Terrain_Slab"
    ground.data.materials.append(materials['ground'])

    # Organic terrain micro-mounds / rocks scattered
    for i in range(16):
        angle = (i / 16.0) * math.pi * 2
        r = 5.0 + (i % 4) * 3.5
        x = math.cos(angle) * r
        y = math.sin(angle) * r
        sz = 0.8 + (i % 4) * 0.4
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=sz, location=(x, y, -0.1))
        rock = bpy.context.active_object
        rock.name = f"Jungle_Rock_{i+1}"
        rock.scale = (1.4, 1.0, 0.5)
        rock.data.materials.append(materials['moss'])

    # 4 Main Support Stilts (Elevated Jungle Base)
    stilt_coords = [
        (-4.5, -4.5),
        (4.5, -4.5),
        (-4.5, 4.5),
        (4.5, 4.5)
    ]
    
    for idx, (sx, sy) in enumerate(stilt_coords):
        # Heavy Foundation Pad
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, 0.2))
        pad = bpy.context.active_object
        pad.name = f"Stilt_Footing_{idx+1}"
        pad.scale = (1.6, 1.6, 0.4)
        pad.data.materials.append(materials['moss'])
        create_bevel_and_smooth(pad, 0.04, 3)

        # Main Vertical Olive Camo Column
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.45, depth=4.2, location=(sx, sy, 2.1))
        stilt = bpy.context.active_object
        stilt.name = f"Stilt_Column_{idx+1}"
        stilt.data.materials.append(materials['olive_camo'])
        create_bevel_and_smooth(stilt, 0.03, 3)

        # Lower Moss Coating Sleeve on Column
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.48, depth=1.2, location=(sx, sy, 0.8))
        sleeve = bpy.context.active_object
        sleeve.name = f"Stilt_MossSleeve_{idx+1}"
        sleeve.data.materials.append(materials['moss'])
        create_bevel_and_smooth(sleeve, 0.03, 3)

        # Hydraulic Dampener Collar at Top
        bpy.ops.mesh.primitive_torus_add(major_radius=0.55, minor_radius=0.08, location=(sx, sy, 3.8))
        torus = bpy.context.active_object
        torus.name = f"Stilt_Collar_{idx+1}"
        torus.data.materials.append(materials['dark_metal'])

    # Under-frame Diagonal Cross Trusses
    truss_pairs = [
        ((-4.5, -4.5, 3.6), (4.5, -4.5, 3.6)),
        ((-4.5, 4.5, 3.6), (4.5, 4.5, 3.6)),
        ((-4.5, -4.5, 3.6), (-4.5, 4.5, 3.6)),
        ((4.5, -4.5, 3.6), (4.5, 4.5, 3.6)),
        # Diagonal X-bracing
        ((-4.5, -4.5, 1.0), (4.5, -4.5, 3.8)),
        ((4.5, -4.5, 1.0), (-4.5, -4.5, 3.8)),
        ((-4.5, 4.5, 1.0), (4.5, 4.5, 3.8)),
        ((4.5, 4.5, 1.0), (-4.5, 4.5, 3.8))
    ]
    
    for idx, (p1, p2) in enumerate(truss_pairs):
        v1 = Vector(p1)
        v2 = Vector(p2)
        center = (v1 + v2) * 0.5
        dir_vec = v2 - v1
        length = dir_vec.length
        rot_quat = dir_vec.to_track_quat('Z', 'Y')
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.14, depth=length, location=center)
        beam = bpy.context.active_object
        beam.name = f"Underframe_Truss_{idx+1}"
        beam.rotation_euler = rot_quat.to_euler()
        beam.data.materials.append(materials['dark_metal'])
        create_bevel_and_smooth(beam, 0.02, 2)

def build_main_platform_and_walkways(materials):
    """ 2. Pasarelas Híbridas (Madera Tecla + Metal + Puente Elevadizo Hazard 45°) """

    # Main Steel Chassis Plinth Deck
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=5.8, depth=0.4, location=(0, 0, 4.2))
    plinth = bpy.context.active_object
    plinth.name = "Main_Chassis_Plinth"
    plinth.data.materials.append(materials['dark_metal'])
    create_bevel_and_smooth(plinth, 0.05, 3)

    # Teak Wood Deck Flooring Rings/Planks
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=5.7, depth=0.08, location=(0, 0, 4.44))
    wood_deck = bpy.context.active_object
    wood_deck.name = "Teak_Wood_Deck"
    wood_deck.data.materials.append(materials['teak'])
    create_bevel_and_smooth(wood_deck, 0.02, 2)

    # Metal Guardrail Post System & Walkway Perimeter
    num_posts = 16
    rail_radius = 5.6
    for i in range(num_posts):
        angle = (i / num_posts) * math.pi * 2
        px = math.cos(angle) * rail_radius
        py = math.sin(angle) * rail_radius
        
        # Don't place rails in the front drawbridge portal area (-Y direction)
        if py < -3.8 and abs(px) < 2.0:
            continue

        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.06, depth=1.1, location=(px, py, 5.0))
        post = bpy.context.active_object
        post.name = f"Rail_Post_{i+1}"
        post.data.materials.append(materials['dark_metal'])

    # Double Horizontal Guardrails (Torus arcs)
    for h_z in [4.85, 5.45]:
        bpy.ops.mesh.primitive_torus_add(major_radius=5.6, minor_radius=0.04, location=(0, 0, h_z))
        rail = bpy.context.active_object
        rail.name = f"Guardrail_Ring_{h_z}"
        rail.data.materials.append(materials['dark_metal'])

    # Front Drawbridge / Extended Access Ramp with 45° Hazard Stripes
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -8.0, 3.6))
    bridge = bpy.context.active_object
    bridge.name = "Front_Drawbridge_Ramp"
    bridge.scale = (2.6, 6.0, 0.25)
    bridge.rotation_euler = (math.radians(-5.0), 0.0, 0.0) # Slight incline downwards
    bridge.data.materials.append(materials['hazard_stripe'])
    create_bevel_and_smooth(bridge, 0.04, 3)

    # Teak Wood Center Track on Drawbridge
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -8.0, 3.73))
    teak_track = bpy.context.active_object
    teak_track.name = "Drawbridge_Teak_Track"
    teak_track.scale = (1.6, 5.8, 0.06)
    teak_track.rotation_euler = (math.radians(-5.0), 0.0, 0.0)
    teak_track.data.materials.append(materials['teak'])

    # Drawbridge Side Beams & Hydraulic Lift Arms
    for side in [-1.35, 1.35]:
        # Side Structural Steel Beam
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, -8.0, 3.7))
        side_beam = bpy.context.active_object
        side_beam.name = f"Drawbridge_SideBeam_{'L' if side<0 else 'R'}"
        side_beam.scale = (0.15, 6.0, 0.35)
        side_beam.rotation_euler = (math.radians(-5.0), 0.0, 0.0)
        side_beam.data.materials.append(materials['dark_metal'])
        create_bevel_and_smooth(side_beam, 0.03, 3)

        # Hydraulic Cylinder Lift Piston
        v1 = Vector((side * 1.1, -4.5, 4.6))
        v2 = Vector((side * 1.1, -8.5, 3.6))
        center = (v1 + v2) * 0.5
        dir_vec = v2 - v1
        rot_quat = dir_vec.to_track_quat('Z', 'Y')
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.12, depth=dir_vec.length, location=center)
        piston = bpy.context.active_object
        piston.name = f"Drawbridge_HydraulicPiston_{'L' if side<0 else 'R'}"
        piston.rotation_euler = rot_quat.to_euler()
        piston.data.materials.append(materials['olive_camo'])
        create_bevel_and_smooth(piston, 0.02, 2)

def build_octagonal_module_and_dome(materials):
    """ 3. Módulo Octogonal Industrial Naranja + Domo Geodésico de Cristal con Luz Interior Cálida """

    # Main Octagonal Fuselage Module
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=3.8, depth=3.8, location=(0.0, 0.0, 6.38))
    oct_module = bpy.context.active_object
    oct_module.name = "Central_Octagonal_Fuselage"
    oct_module.rotation_euler = (0, 0, math.radians(22.5)) # Oriented octagonal face
    oct_module.data.materials.append(materials['orange'])
    create_bevel_and_smooth(oct_module, 0.04, 3)

    # Octagonal Corner Beams / Columns in Dark Graphite
    for i in range(8):
        angle = math.radians(22.5) + (i / 8.0) * math.pi * 2
        cx = math.cos(angle) * 3.82
        cy = math.sin(angle) * 3.82
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, 6.38))
        col = bpy.context.active_object
        col.name = f"Octagon_CornerCol_{i+1}"
        col.scale = (0.22, 0.22, 3.82)
        col.rotation_euler = (0, 0, angle)
        col.data.materials.append(materials['dark_metal'])
        create_bevel_and_smooth(col, 0.03, 3)

    # Recessed Front Airlock Entrance Port
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -3.6, 5.4))
    airlock = bpy.context.active_object
    airlock.name = "Front_Airlock_Portal"
    airlock.scale = (1.6, 0.6, 2.0)
    airlock.data.materials.append(materials['dark_metal'])
    create_bevel_and_smooth(airlock, 0.04, 3)

    # Airlock Door Panels with Yellow Hazard Trim
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -3.85, 5.4))
    door = bpy.context.active_object
    door.name = "Airlock_Door_Panels"
    door.scale = (1.3, 0.1, 1.8)
    door.data.materials.append(materials['hazard_stripe'])

    # Lateral Reinforced Window Portals
    for side in [-3.6, 3.6]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.6, depth=0.3, location=(side, 0.0, 6.5))
        win_frame = bpy.context.active_object
        win_frame.name = f"Window_Frame_{'R' if side>0 else 'L'}"
        win_frame.rotation_euler = (0, math.radians(90), 0)
        win_frame.data.materials.append(materials['dark_metal'])
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.5, depth=0.32, location=(side, 0.0, 6.5))
        win_glass = bpy.context.active_object
        win_glass.name = f"Window_Glass_{'R' if side>0 else 'L'}"
        win_glass.rotation_euler = (0, math.radians(90), 0)
        win_glass.data.materials.append(materials['glass'])

    # Geodesic Dome Deck Roof Plinth
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=3.2, depth=0.25, location=(0.0, 0.0, 8.4))
    dome_roof = bpy.context.active_object
    dome_roof.name = "Dome_Base_Plinth"
    dome_roof.rotation_euler = (0, 0, math.radians(22.5))
    dome_roof.data.materials.append(materials['dark_metal'])
    create_bevel_and_smooth(dome_roof, 0.03, 3)

    # Translucent Geodesic Habitat Glass Dome
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=2.8, location=(0.0, 0.0, 8.5))
    glass_dome = bpy.context.active_object
    glass_dome.name = "Geodesic_Glass_Dome"
    glass_dome.scale = (1.0, 1.0, 0.85)
    glass_dome.data.materials.append(materials['glass'])

    # Titanium Skeleton Geodesic Ribs wrapping the dome
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=2.83, location=(0.0, 0.0, 8.5))
    titanium_skel = bpy.context.active_object
    titanium_skel.name = "Titanium_Dome_Skeleton"
    titanium_skel.scale = (1.0, 1.0, 0.85)
    wf = titanium_skel.modifiers.new(name="Wireframe", type='WIREFRAME')
    wf.thickness = 0.06
    wf.use_boundary = True
    titanium_skel.data.materials.append(materials['titanium'])

    # Warm Interior Habitat Lighting Core (Emits warm light through translucent glass)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=1.0, depth=1.5, location=(0.0, 0.0, 9.2))
    interior_core = bpy.context.active_object
    interior_core.name = "Interior_Warm_Light_Core"
    interior_core.data.materials.append(materials['warm_light'])

    # Point light object inside the dome for Cycles interior rendering
    light_data = bpy.data.lights.new(name="Dome_Interior_Light", type='POINT')
    light_data.energy = 3000.0
    light_data.color = (1.0, 0.70, 0.26) # Warm light
    light_obj = bpy.data.objects.new(name="Dome_Interior_Light", object_data=light_data)
    bpy.context.scene.collection.objects.link(light_obj)
    light_obj.location = (0.0, 0.0, 9.3)

def build_thermal_array(materials):
    """ 4. Matriz Térmica de 12 Embudos Amarillos (3x4) sobre Rejilla de Disipación (Roof Deck Extension) """

    # Extended Roof Balcony Platform on Front-Right roof deck for high visibility
    array_center_x = 4.2
    array_center_y = -1.2
    array_z = 8.4

    # Balcony support frame
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(array_center_x, array_center_y, array_z))
    array_base = bpy.context.active_object
    array_base.name = "Thermal_Array_Base_Frame"
    array_base.scale = (2.4, 3.2, 0.3)
    array_base.data.materials.append(materials['dark_metal'])
    create_bevel_and_smooth(array_base, 0.03, 3)

    # Radiator Heat Dissipation Grille Mesh
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(array_center_x, array_center_y, array_z + 0.16))
    mesh_grille = bpy.context.active_object
    mesh_grille.name = "Heat_Dissipation_Grille"
    mesh_grille.scale = (2.2, 3.0, 0.05)
    mesh_grille.data.materials.append(materials['dark_metal'])

    # 12 Industrial Yellow Diffuser Funnels (3 Columns x 4 Rows)
    cols = 3 # Along X
    rows = 4 # Along Y
    
    dx = 0.65
    dy = 0.68
    
    start_x = array_center_x - ((cols - 1) * dx * 0.5)
    start_y = array_center_y - ((rows - 1) * dy * 0.5)
    
    count = 1
    for r in range(rows):
        for c in range(cols):
            fx = start_x + (c * dx)
            fy = start_y + (r * dy)
            fz = array_z + 0.2
            
            # Tapered Conical Yellow Diffuser Funnel
            bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.26, radius2=0.14, depth=0.45, location=(fx, fy, fz + 0.22))
            funnel = bpy.context.active_object
            funnel.name = f"Thermal_Funnel_{count}"
            funnel.data.materials.append(materials['yellow'])
            create_bevel_and_smooth(funnel, 0.02, 2)
            
            # Dark Interior Exhaust Vent Collar
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.15, depth=0.1, location=(fx, fy, fz + 0.42))
            vent_rim = bpy.context.active_object
            vent_rim.name = f"Funnel_Rim_{count}"
            vent_rim.data.materials.append(materials['dark_metal'])
            
            count += 1

def build_geothermal_plant(materials):
    """ 5. Planta Geotérmica Posterior (2 Tanques Verticales Gemelos con Franjas Hazard y Conductos) """

    plant_center_y = 5.2
    plant_z = 4.4

    # Geothermal Structural Base Sub-frame
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, plant_center_y, plant_z + 0.2))
    plant_base = bpy.context.active_object
    plant_base.name = "Geothermal_Plant_BaseFrame"
    plant_base.scale = (5.6, 2.4, 0.4)
    plant_base.data.materials.append(materials['dark_metal'])
    create_bevel_and_smooth(plant_base, 0.04, 3)

    # 2 Twin Vertical Geothermal Pressure Tanks
    tank_offsets = [-2.0, 2.0]
    for idx, tx in enumerate(tank_offsets):
        # Main Vertical Tank Body
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.9, depth=4.6, location=(tx, plant_center_y, plant_z + 2.5))
        tank = bpy.context.active_object
        tank.name = f"Geothermal_Tank_{idx+1}"
        tank.data.materials.append(materials['dark_metal'])
        create_bevel_and_smooth(tank, 0.04, 3)

        # Prominent Central Hazard Warning Bands
        for b_i in range(4):
            b_z = plant_z + 1.6 + (b_i * 0.45)
            b_mat = materials['yellow'] if b_i % 2 == 0 else materials['dark_metal']
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.95, depth=0.4, location=(tx, plant_center_y, b_z))
            band = bpy.context.active_object
            band.name = f"Tank_HazardBand_{idx+1}_{b_i+1}"
            band.data.materials.append(b_mat)
            create_bevel_and_smooth(band, 0.02, 2)

        # Conical Top Steam Exhaust Nozzle
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.9, radius2=0.38, depth=0.8, location=(tx, plant_center_y, plant_z + 5.1))
        nozzle = bpy.context.active_object
        nozzle.name = f"Steam_Exhaust_Nozzle_{idx+1}"
        nozzle.data.materials.append(materials['olive_camo'])
        create_bevel_and_smooth(nozzle, 0.03, 3)

        # Cyan Steam Glow Ring
        bpy.ops.mesh.primitive_torus_add(major_radius=0.42, minor_radius=0.06, location=(tx, plant_center_y, plant_z + 5.5))
        steam_ring = bpy.context.active_object
        steam_ring.name = f"Steam_Glow_Ring_{idx+1}"
        steam_ring.data.materials.append(materials['cyan_glow'])

    # Interconnected Heavy Steam Manifold Conduit Pipes
    pipe_path_coords = [
        ((-2.0, plant_center_y, plant_z + 3.4), (2.0, plant_center_y, plant_z + 3.4), 0.18),
        ((-2.0, plant_center_y + 0.6, plant_z + 0.4), (-2.0, plant_center_y + 0.6, 0.4), 0.20),
        ((2.0, plant_center_y + 0.6, plant_z + 0.4), (2.0, plant_center_y + 0.6, 0.4), 0.20),
        ((-1.4, plant_center_y - 0.8, plant_z + 2.2), (-1.4, 3.2, plant_z + 2.2), 0.16),
        ((1.4, plant_center_y - 0.8, plant_z + 2.2), (1.4, 3.2, plant_z + 2.2), 0.16),
    ]

    for idx, (p1, p2, rad) in enumerate(pipe_path_coords):
        v1 = Vector(p1)
        v2 = Vector(p2)
        center = (v1 + v2) * 0.5
        dir_vec = v2 - v1
        rot_quat = dir_vec.to_track_quat('Z', 'Y')
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=rad, depth=dir_vec.length, location=center)
        pipe = bpy.context.active_object
        pipe.name = f"Steam_Pipe_{idx+1}"
        pipe.rotation_euler = rot_quat.to_euler()
        pipe.data.materials.append(materials['dark_metal'])
        create_bevel_and_smooth(pipe, 0.02, 2)

def build_studio_environment():
    """ Sets up studio backdrop, camera framed to capture entire base (0 to 12m height) """
    
    # Studio Backdrop / Ground Plane
    bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0, 0, -0.32))
    ground = bpy.context.active_object
    ground.name = "Studio_Ground"
    
    mat_ground = bpy.data.materials.new(name="Mat_StudioBackdrop")
    bsdf = mat_ground.node_tree.nodes.get("Principled BSDF")
    if bsdf and 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.015, 0.022, 0.030, 1.0)
    if bsdf and 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.65
    ground.data.materials.append(mat_ground)

    # Studio Camera Setup - Positioned at 3/4 view, framed from ground to top dome
    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 45 # Wider focal length so entire structure fits cleanly
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    
    # Camera location at (18.0, -22.0, 14.0) with focal point at center height (0.0, -1.0, 5.2)
    cam_obj.location = (18.0, -22.0, 14.0)
    target = Vector((0.0, -1.0, 5.2))
    direction = target - cam_obj.location
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    # World Environment Ambient Lighting
    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("StudioWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    w_bg = world.node_tree.nodes.get("Background")
    if w_bg:
        w_bg.inputs['Color'].default_value = (0.04, 0.05, 0.08, 1.0)
        w_bg.inputs['Strength'].default_value = 1.2

    # Key Sunlight (Warm Solar Key)
    key_data = bpy.data.lights.new(name="KeySunLight", type='SUN')
    key_data.energy = 5.0
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new(name="KeySunLight", object_data=key_data)
    bpy.context.scene.collection.objects.link(key_obj)
    key_obj.location = (18.0, -20.0, 22.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(18), math.radians(-32))

    # Fill Area Light (Cool Soft Sky Fill)
    fill_data = bpy.data.lights.new(name="FillAreaLight", type='AREA')
    fill_data.energy = 4500.0
    fill_data.color = (0.60, 0.80, 1.0)
    fill_data.size = 18.0
    fill_obj = bpy.data.objects.new(name="FillAreaLight", object_data=fill_data)
    bpy.context.scene.collection.objects.link(fill_obj)
    fill_obj.location = (-18.0, -14.0, 14.0)
    fill_obj.rotation_euler = (math.radians(52), math.radians(-22), math.radians(115))

    # Rim Back Light (Crisp Titanium Highlight Rim)
    rim_data = bpy.data.lights.new(name="RimBackLight", type='AREA')
    rim_data.energy = 4200.0
    rim_data.color = (0.85, 0.95, 1.0)
    rim_data.size = 15.0
    rim_obj = bpy.data.objects.new(name="RimBackLight", object_data=rim_data)
    bpy.context.scene.collection.objects.link(rim_obj)
    rim_obj.location = (-14.0, 22.0, 16.0)
    rim_obj.rotation_euler = (math.radians(-42), math.radians(28), math.radians(-40))

def setup_render_settings(output_png_path):
    """ Configures Cycles rendering engine for 1920x1080 PNG preview """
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
    """ Exports all base asset mesh objects to production ready GLB file """
    bpy.ops.object.select_all(action='DESELECT')
    for obj in bpy.context.scene.objects:
        if obj.name not in ["Studio_Ground", "StudioCamera", "KeySunLight", "FillAreaLight", "RimBackLight", "Dome_Interior_Light"]:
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
    print("=== Starting Sci-Fi Jungle Base 3D Generation (Asset 10) ===")
    reset_scene()
    
    materials = create_materials()
    print("Materials created successfully.")
    
    build_jungle_terrain_and_stilts(materials)
    print("1. Jungle support stilts & ground created.")
    
    build_main_platform_and_walkways(materials)
    print("2. Hybrid walkways & drawbridge created.")
    
    build_octagonal_module_and_dome(materials)
    print("3. Central octagonal module & geodesic habitat dome created.")
    
    build_thermal_array(materials)
    print("4. 12-funnel thermal array grid created.")
    
    build_geothermal_plant(materials)
    print("5. Rear geothermal plant created.")

    build_studio_environment()
    print("Studio environment, camera (18, -22, 14) and lighting configured.")

    preview_png_path = r"E:\naves mmo\blender\scifi_jungle_base_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_jungle_base.glb"

    setup_render_settings(preview_png_path)
    print("Rendering studio preview PNG (1920x1080)...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)

    print("=== Sci-Fi Jungle Base Asset 10 Completed Successfully! ===")

if __name__ == "__main__":
    main()
