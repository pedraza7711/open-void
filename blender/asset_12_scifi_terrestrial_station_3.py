import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    """ Resets the Blender scene, removing default objects """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def hex_to_linear(hex_str, strength=1.0):
    """ Converts hex color string to linear RGBA tuple """
    hex_str = hex_str.lstrip('#')
    r, g, b = [int(hex_str[i:i+2], 16) / 255.0 for i in (0, 2, 4)]
    def srgb_to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (srgb_to_lin(r)*strength, srgb_to_lin(g)*strength, srgb_to_lin(b)*strength, 1.0)

def apply_bevel_and_smooth(obj, width=0.04, segments=3):
    """ Applies smooth shading, Bevel modifier, and Weighted Normal for CAD AAA shading """
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    
    if hasattr(obj.data, "polygons"):
        for poly in obj.data.polygons:
            poly.use_smooth = True
            
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_materials():
    """ Creates all AAA PBR and emissive materials for Sci-Fi Terrestrial Station Design #3 """
    materials = {}
    
    # 1. Industrial Orange (#D9591D)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    
    c_orange = hex_to_linear("#D9591D")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_orange
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.25
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.38
        
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 120.0
    if 'Detail' in tex_noise.inputs:
        tex_noise.inputs['Detail'].default_value = 4.0
        
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.05
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['orange'] = mat_orange

    # 2. Graphite Chassis (#2B2E33)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    
    c_graphite = hex_to_linear("#2B2E33")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_graphite
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.85
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.30
        
    tex_noise_g = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise_g.inputs:
        tex_noise_g.inputs['Scale'].default_value = 100.0
    bump_g = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump_g.inputs:
        bump_g.inputs['Strength'].default_value = 0.04
    links.new(tex_noise_g.outputs['Factor'], bump_g.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump_g.outputs['Normal'], bsdf.inputs['Normal'])
    materials['graphite'] = mat_graphite

    # 3. Steel Lattice (#3A3F47)
    mat_steel = bpy.data.materials.new(name="Mat_SteelLattice")
    mat_steel.use_nodes = True
    nodes = mat_steel.node_tree.nodes
    links = mat_steel.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    c_steel = hex_to_linear("#3A3F47")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_steel
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.90
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.25
    materials['steel'] = mat_steel

    # 4. Hazard Yellow (#F2AD1F)
    mat_hz_yellow = bpy.data.materials.new(name="Mat_HazardYellow")
    mat_hz_yellow.use_nodes = True
    nodes = mat_hz_yellow.node_tree.nodes
    links = mat_hz_yellow.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = hex_to_linear("#F2AD1F")
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.20
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.40
    materials['hazard_yellow'] = mat_hz_yellow

    # 5. Hazard Black (#1A1A1A)
    mat_hz_black = bpy.data.materials.new(name="Mat_HazardBlack")
    mat_hz_black.use_nodes = True
    nodes = mat_hz_black.node_tree.nodes
    links = mat_hz_black.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = hex_to_linear("#1A1A1A")
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.50
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.45
    materials['hazard_black'] = mat_hz_black

    # 6. Cyan Neon Emission Datum Line (#00E5FF, Strength 8.0)
    mat_cyan_emit = bpy.data.materials.new(name="Mat_CyanDatumNeon")
    mat_cyan_emit.use_nodes = True
    nodes = mat_cyan_emit.node_tree.nodes
    links = mat_cyan_emit.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    c_cyan = hex_to_linear("#00E5FF")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_cyan
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = c_cyan
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 8.0
    materials['cyan_emissive'] = mat_cyan_emit

    # 7. Observatory Glass (#00C8FF)
    mat_glass = bpy.data.materials.new(name="Mat_ObservatoryGlass")
    mat_glass.use_nodes = True
    nodes = mat_glass.node_tree.nodes
    links = mat_glass.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    c_glass = hex_to_linear("#00C8FF")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_glass
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.10
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.10
    if 'Transmission' in bsdf.inputs:
        bsdf.inputs['Transmission'].default_value = 0.60
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = c_glass
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 3.0
    materials['observatory_glass'] = mat_glass

    # 8. Thruster Glow (#FF5500, Strength 12.0)
    mat_thruster = bpy.data.materials.new(name="Mat_ThrusterGlow")
    mat_thruster.use_nodes = True
    nodes = mat_thruster.node_tree.nodes
    links = mat_thruster.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    c_orange_glow = hex_to_linear("#FF5500")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_orange_glow
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = c_orange_glow
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 12.0
    materials['thruster_glow'] = mat_thruster

    # 9. Solar Cells (#111625)
    mat_solar = bpy.data.materials.new(name="Mat_SolarCell")
    mat_solar.use_nodes = True
    nodes = mat_solar.node_tree.nodes
    links = mat_solar.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = hex_to_linear("#111625")
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.92
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.15
    materials['solar_cell'] = mat_solar

    # 10. Crane Yellow (#E69D00)
    mat_crane = bpy.data.materials.new(name="Mat_CraneYellow")
    mat_crane.use_nodes = True
    nodes = mat_crane.node_tree.nodes
    links = mat_crane.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = hex_to_linear("#E69D00")
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.35
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.35
    materials['crane_yellow'] = mat_crane

    return materials

def create_octagonal_hull(name, length, width, height, bevel_corner=0.8):
    """ Helper to build an octagonal oblong fuselage block """
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    w2 = width / 2.0
    l2 = length / 2.0
    h2 = height / 2.0
    bc = bevel_corner
    
    # 8-vertex cross section extruded along Y
    # Top chamfers & bottom chamfers
    verts = [
        # Front face (+Y)
        (-w2 + bc,  l2,  h2),
        ( w2 - bc,  l2,  h2),
        ( w2,       l2,  h2 - bc),
        ( w2,       l2, -h2 + bc),
        ( w2 - bc,  l2, -h2),
        (-w2 + bc,  l2, -h2),
        (-w2,       l2, -h2 + bc),
        (-w2,       l2,  h2 - bc),
        
        # Back face (-Y)
        (-w2 + bc, -l2,  h2),
        ( w2 - bc, -l2,  h2),
        ( w2,      -l2,  h2 - bc),
        ( w2,      -l2, -h2 + bc),
        ( w2 - bc, -l2, -h2),
        (-w2 + bc, -l2, -h2),
        (-w2,      -l2, -h2 + bc),
        (-w2,      -l2,  h2 - bc),
    ]
    
    faces = [
        # Caps
        (0, 1, 2, 3, 4, 5, 6, 7), # Front cap
        (15, 14, 13, 12, 11, 10, 9, 8), # Back cap
        # Side quads
        (0, 8, 9, 1),
        (1, 9, 10, 2),
        (2, 10, 11, 3),
        (3, 11, 12, 4),
        (4, 12, 13, 5),
        (5, 13, 14, 6),
        (6, 14, 15, 7),
        (7, 15, 8, 0),
    ]
    
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    bpy.context.scene.collection.objects.link(obj)
    return obj

def build_main_hull(materials):
    """ Builds Main Oblong Octagonal Module and modular graphite paneling """
    # Primary Fuselage
    hull = create_octagonal_hull("Main_Octagonal_Fuselage", length=12.5, width=5.6, height=2.4, bevel_corner=0.7)
    hull.location = (0.0, 0.0, 0.0)
    hull.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(hull, width=0.04, segments=3)
    
    # Graphite Outer Chasis Skeleton Ribs (Modular frames)
    for y_pos in [-4.5, -1.5, 1.5, 4.5]:
        rib = create_octagonal_hull(f"Graphite_Frame_Rib_{y_pos}", length=0.45, width=5.75, height=2.5, bevel_corner=0.75)
        rib.location = (0.0, y_pos, 0.0)
        rib.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(rib, width=0.03, segments=3)

    # Inset Graphite Utility Panels on flanks
    for side in [-1, 1]:
        panel = create_octagonal_hull(f"Side_Panel_{side}", length=8.0, width=0.15, height=1.4, bevel_corner=0.3)
        panel.location = (side * 2.82, 0.0, 0.0)
        panel.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(panel, width=0.02, segments=2)

    # Top Structural Lattice Girders
    for y_pos in [-3.0, 0.0, 3.0]:
        girder = bpy.data.objects.new(f"Top_Lattice_Girder_{y_pos}", None)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, y_pos, 1.25))
        g_obj = bpy.context.active_object
        g_obj.name = f"Top_Lattice_Girder_{y_pos}"
        g_obj.scale = (5.2, 0.3, 0.15)
        g_obj.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(g_obj, width=0.02)

def build_lower_keel_and_impellers(materials):
    """ Builds Submerged Keel, 3 embedded horizontal impeller fans, and 4 stabilization fins """
    # Submerged Keel Pontoon Hull
    keel = create_octagonal_hull("Submerged_Keel_Pontoon", length=11.5, width=4.2, height=1.6, bevel_corner=0.5)
    keel.location = (0.0, -0.2, -1.5)
    keel.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(keel, width=0.04, segments=3)

    # 3 Embedded Horizontal Thruster Impellers in Keel Bottom
    for i, y_pos in enumerate([-3.2, 0.0, 3.2]):
        # Impeller Outer Shroud Ring
        bpy.ops.mesh.primitive_cylinder_add(radius=0.95, depth=0.45, location=(0.0, y_pos, -2.1))
        shroud = bpy.context.active_object
        shroud.name = f"Keel_Impeller_Shroud_{i}"
        shroud.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(shroud, width=0.03)
        
        # Emissive Core
        bpy.ops.mesh.primitive_cylinder_add(radius=0.75, depth=0.1, location=(0.0, y_pos, -2.05))
        core = bpy.context.active_object
        core.name = f"Keel_Impeller_Core_{i}"
        core.data.materials.append(materials['cyan_emissive'])
        
        # 6 Turbine Blades inside
        for b in range(6):
            angle = b * (math.pi / 3.0)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, y_pos, -2.1))
            blade = bpy.context.active_object
            blade.name = f"Keel_Impeller_Blade_{i}_{b}"
            blade.scale = (0.75, 0.12, 0.08)
            blade.rotation_euler = (0.0, 0.0, angle)
            blade.data.materials.append(materials['graphite'])

    # 4 Hydrodynamic / Aerodynamic Stabilizer Fins
    fin_locs = [(-2.3, -3.5, -1.2, math.radians(-35)),
                ( 2.3, -3.5, -1.2, math.radians( 35)),
                (-2.3,  2.5, -1.2, math.radians(-35)),
                ( 2.3,  2.5, -1.2, math.radians( 35))]
    for i, (fx, fy, fz, f_rot) in enumerate(fin_locs):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(fx, fy, fz))
        fin = bpy.context.active_object
        fin.name = f"Stabilizer_Fin_{i}"
        fin.scale = (1.4, 1.8, 0.12)
        fin.rotation_euler = (0.2, f_rot, 0.0)
        fin.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(fin, width=0.02)

def build_front_bow_and_prongs(materials):
    """ Builds Bow Forward Cab and Triple Heavy Prongs / Skids """
    # Forward Nose Cockpit Module
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 6.8, 0.3))
    cab = bpy.context.active_object
    cab.name = "Forward_Cockpit_Cab"
    cab.scale = (4.4, 2.2, 1.8)
    cab.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(cab, width=0.05, segments=3)

    # Front Observatory Windows (Slanted)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 7.8, 0.6))
    win = bpy.context.active_object
    win.name = "Cockpit_Front_Window"
    win.scale = (3.2, 0.3, 0.9)
    win.rotation_euler = (math.radians(-25), 0.0, 0.0)
    win.data.materials.append(materials['observatory_glass'])

    # Bow Bumper Mounting Block
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 8.0, -0.6))
    bumper = bpy.context.active_object
    bumper.name = "Bow_Bumper_Block"
    bumper.scale = (4.8, 0.8, 1.0)
    bumper.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(bumper, width=0.03)

    # Triple Heavy Forward Prongs / Cannons / Skids
    prong_xs = [-1.6, 0.0, 1.6]
    for i, px in enumerate(prong_xs):
        # Base Mount
        bpy.ops.mesh.primitive_cylinder_add(radius=0.35, depth=1.2, location=(px, 8.2, -0.6))
        mount = bpy.context.active_object
        mount.rotation_euler = (math.radians(90), 0.0, 0.0)
        mount.data.materials.append(materials['graphite'])
        
        # Long Tine / Prong Barrel
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, 9.6, -0.7))
        prong = bpy.context.active_object
        prong.name = f"Bow_Prong_Tine_{i}"
        prong.scale = (0.32, 2.6, 0.45)
        prong.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(prong, width=0.03)
        
        # Tip Spike
        bpy.ops.mesh.primitive_cone_add(radius1=0.22, radius2=0.05, depth=0.8, location=(px, 11.0, -0.7))
        tip = bpy.context.active_object
        tip.rotation_euler = (math.radians(-90), 0.0, 0.0)
        tip.data.materials.append(materials['orange'])

def build_helipad_and_hazard(materials):
    """ Builds Helipad Deck, geometric diagonal hazard stripes, landing marks, and floodlights """
    # Deck Platform surface
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.2, 1.25))
    deck = bpy.context.active_object
    deck.name = "Helipad_Deck_Surface"
    deck.scale = (4.8, 4.4, 0.12)
    deck.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(deck, width=0.02)

    # Helipad Steel Lattice Perimeter Railing
    for side in [-2.45, 2.45]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, 2.2, 1.45))
        rail = bpy.context.active_object
        rail.scale = (0.1, 4.4, 0.25)
        rail.data.materials.append(materials['steel'])

    # Geometric Diagonal Hazard Stripes along Helipad Front & Back Rims
    for rim_y in [0.0, 4.4]:
        for idx in range(16):
            hx = -2.25 + idx * 0.3
            mat = materials['hazard_yellow'] if idx % 2 == 0 else materials['hazard_black']
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(hx, rim_y, 1.33))
            stripe = bpy.context.active_object
            stripe.name = f"Helipad_Hazard_Stripe_{rim_y}_{idx}"
            stripe.scale = (0.26, 0.2, 0.06)
            stripe.rotation_euler = (0.0, 0.0, math.radians(35))
            stripe.data.materials.append(mat)

    # Helipad Landing "H" Emblem & Guidance Circle
    # Guidance Ring (Torus / Cylinders)
    bpy.ops.mesh.primitive_cylinder_add(radius=1.3, depth=0.04, location=(0.0, 2.2, 1.32))
    ring = bpy.context.active_object
    ring.name = "Helipad_Circle_Ring"
    ring.data.materials.append(materials['hazard_yellow'])

    # Central Inner Disc
    bpy.ops.mesh.primitive_cylinder_add(radius=1.1, depth=0.05, location=(0.0, 2.2, 1.31))
    disc = bpy.context.active_object
    disc.data.materials.append(materials['graphite'])

    # "H" Bars
    # Bar Left
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.45, 2.2, 1.35))
    h_l = bpy.context.active_object
    h_l.scale = (0.18, 1.2, 0.04)
    h_l.data.materials.append(materials['hazard_yellow'])
    # Bar Right
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.45, 2.2, 1.35))
    h_r = bpy.context.active_object
    h_r.scale = (0.18, 1.2, 0.04)
    h_r.data.materials.append(materials['hazard_yellow'])
    # Bar Mid
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.2, 1.35))
    h_m = bpy.context.active_object
    h_m.scale = (0.9, 0.18, 0.04)
    h_m.data.materials.append(materials['hazard_yellow'])

    # 4 Corner Floodlight Posts
    corners = [(-2.3, 0.1), (2.3, 0.1), (-2.3, 4.3), (2.3, 4.3)]
    for cx, cy in corners:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=0.6, location=(cx, cy, 1.55))
        post = bpy.context.active_object
        post.data.materials.append(materials['steel'])
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, 1.88))
        lamp = bpy.context.active_object
        lamp.scale = (0.18, 0.18, 0.12)
        lamp.data.materials.append(materials['cyan_emissive'])

def build_command_tower(materials):
    """ Builds 2-Tier Command Deck, Observatory Windows, Antennas, Radar Dome """
    # Tier 1 Base Habitat Deck
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -3.2, 2.2))
    t1 = bpy.context.active_object
    t1.name = "Command_Tower_Tier1"
    t1.scale = (4.4, 3.8, 1.8)
    t1.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(t1, width=0.04, segments=3)

    # Tier 1 Armor Panels & Ventilation Outlets
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 2.25, -3.2, 2.2))
        vent = bpy.context.active_object
        vent.scale = (0.12, 2.8, 1.2)
        vent.data.materials.append(materials['graphite'])

    # Tier 2 Observatory Bridge Deck (Hexagonal windowed control cabin)
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=1.8, depth=1.4, location=(0.0, -3.2, 3.6))
    t2 = bpy.context.active_object
    t2.name = "Command_Tower_Tier2_Observatory"
    t2.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(t2, width=0.04)

    # Observatory Windows Ring
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=1.85, depth=0.7, location=(0.0, -3.2, 3.7))
    win_ring = bpy.context.active_object
    win_ring.name = "Observatory_Windows_Ring"
    win_ring.data.materials.append(materials['observatory_glass'])

    # Roof Sensor Mast & Antenna Array
    bpy.ops.mesh.primitive_cylinder_add(radius=0.1, depth=2.2, location=(0.0, -3.2, 5.0))
    mast = bpy.context.active_object
    mast.name = "Command_Antenna_Mast"
    mast.data.materials.append(materials['steel'])

    # Radar Dish
    bpy.ops.mesh.primitive_cylinder_add(radius=0.75, depth=0.12, location=(-0.9, -3.2, 4.8))
    dish = bpy.context.active_object
    dish.name = "Radar_Dish"
    dish.rotation_euler = (0.5, 0.4, 0.0)
    dish.data.materials.append(materials['graphite'])

    # Warning Light Beacons
    for side in [-1.2, 1.2]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=0.25, location=(side, -3.2, 4.4))
        beacon = bpy.context.active_object
        beacon.data.materials.append(materials['cyan_emissive'])

def build_crane(materials):
    """ Builds Yellow Industrial Mini-Crane on deck with jib arm, hoist cable, and hook """
    crane_base_loc = (0.0, -0.6, 1.4)
    
    # Swivel Base Platform
    bpy.ops.mesh.primitive_cylinder_add(radius=0.65, depth=0.25, location=crane_base_loc)
    base = bpy.context.active_object
    base.name = "Crane_Swivel_Base"
    base.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(base, width=0.02)

    # Pedestal Turret Frame
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.6, 1.75))
    pedestal = bpy.context.active_object
    pedestal.name = "Crane_Pedestal"
    pedestal.scale = (0.7, 0.7, 0.45)
    pedestal.data.materials.append(materials['crane_yellow'])
    apply_bevel_and_smooth(pedestal, width=0.03)

    # Main Articulated Boom Arm (Slanted upwards towards +Y)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.2, 2.5))
    boom = bpy.context.active_object
    boom.name = "Crane_Boom_Arm"
    boom.scale = (0.28, 2.2, 0.28)
    boom.rotation_euler = (math.radians(-35), 0.0, 0.0)
    boom.data.materials.append(materials['crane_yellow'])
    apply_bevel_and_smooth(boom, width=0.02)

    # Jib Extension Arm
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.1, 3.0))
    jib = bpy.context.active_object
    jib.name = "Crane_Jib_Extension"
    jib.scale = (0.2, 1.4, 0.2)
    jib.rotation_euler = (math.radians(10), 0.0, 0.0)
    jib.data.materials.append(materials['steel'])

    # Hoist Cable Drum & Steel Wire
    bpy.ops.mesh.primitive_cylinder_add(radius=0.03, depth=1.6, location=(0.0, 1.7, 2.2))
    cable = bpy.context.active_object
    cable.name = "Crane_Hoist_Cable"
    cable.data.materials.append(materials['steel'])

    # Heavy Yellow Hook Assembly
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.7, 1.3))
    hook_block = bpy.context.active_object
    hook_block.name = "Crane_Hook_Block"
    hook_block.scale = (0.22, 0.22, 0.35)
    hook_block.data.materials.append(materials['crane_yellow'])

    # Hook Curve (Torus / Ring)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.15, minor_radius=0.04, location=(0.0, 1.7, 1.0))
    hook = bpy.context.active_object
    hook.name = "Crane_Hook_Ring"
    hook.rotation_euler = (math.radians(90), 0.0, 0.0)
    hook.data.materials.append(materials['graphite'])

def build_turrets(materials):
    """ Builds 2 Double Defensive Turrets on the lateral flanks with heat sink cooling fins """
    turret_positions = [
        (-3.2, 1.5, 0.3, math.radians(-30)), # Left Turret
        ( 3.2, 1.5, 0.3, math.radians( 30))  # Right Turret
    ]
    
    for i, (tx, ty, tz, rot_z) in enumerate(turret_positions):
        # Flank Mounting Sponson Arm
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx * 0.85, ty, tz))
        sponson = bpy.context.active_object
        sponson.scale = (0.8, 0.8, 0.3)
        sponson.data.materials.append(materials['graphite'])

        # Circular Rotation Base Ring
        bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=0.2, location=(tx, ty, tz + 0.2))
        t_base = bpy.context.active_object
        t_base.name = f"Defensive_Turret_Base_{i}"
        t_base.data.materials.append(materials['steel'])

        # Armored Gun Housing Box
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx, ty, tz + 0.55))
        housing = bpy.context.active_object
        housing.name = f"Defensive_Turret_Housing_{i}"
        housing.scale = (0.85, 1.1, 0.5)
        housing.rotation_euler = (0.0, 0.0, rot_z)
        housing.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(housing, width=0.03)

        # Rear Heat Sink Cooling Fins (Slotted plates behind barrels)
        for f in range(4):
            fy = -0.3 + f * 0.15
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx, ty + fy, tz + 0.6))
            fin = bpy.context.active_object
            fin.scale = (0.9, 0.04, 0.4)
            fin.rotation_euler = (0.0, 0.0, rot_z)
            fin.data.materials.append(materials['graphite'])

        # Dual Heavy Barrel Cannons
        for b_side in [-0.22, 0.22]:
            # Barrel vector offset based on rot_z
            cos_r = math.cos(rot_z)
            sin_r = math.sin(rot_z)
            bx = tx + b_side * cos_r
            by = ty + b_side * sin_r + 0.6 * cos_r
            
            bpy.ops.mesh.primitive_cylinder_add(radius=0.09, depth=1.5, location=(bx, by, tz + 0.55))
            barrel = bpy.context.active_object
            barrel.name = f"Turret_Barrel_{i}_{b_side}"
            barrel.rotation_euler = (math.radians(90), 0.0, rot_z)
            barrel.data.materials.append(materials['steel'])
            apply_bevel_and_smooth(barrel, width=0.01)

            # Muzzle Flash / Recess Ring
            bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=0.2, location=(bx, by + 0.7 * cos_r, tz + 0.55))
            muzzle = bpy.context.active_object
            muzzle.rotation_euler = (math.radians(90), 0.0, rot_z)
            muzzle.data.materials.append(materials['graphite'])

def build_cyan_datum_and_thrusters(materials):
    """ Builds Cyan Datum Line, Stern Wall with 4 Thrusters, and 2 Deployable Solar Panels """
    # 1. Cyan Neon Emission Horizontal Datum Line along sides
    for side in [-2.82, 2.82]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, 0.0, 0.0))
        datum = bpy.context.active_object
        datum.name = f"Cyan_Datum_Line_Side_{side}"
        datum.scale = (0.06, 12.0, 0.12)
        datum.data.materials.append(materials['cyan_emissive'])

    # 2. Stern Wall & 4 Circular Main Thrusters (2x2 Matrix)
    # Stern Backing Wall
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -6.3, 0.0))
    stern = bpy.context.active_object
    stern.name = "Stern_Engines_Wall"
    stern.scale = (4.8, 0.3, 2.2)
    stern.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(stern, width=0.04)

    # 4 Engines (Upper-Left, Upper-Right, Lower-Left, Lower-Right)
    thruster_coords = [
        (-1.4, -0.6), (1.4, -0.6),
        (-1.4,  0.6), (1.4,  0.6)
    ]
    for i, (ex, ez) in enumerate(thruster_coords):
        # Outer Cylindrical Engine Shroud
        bpy.ops.mesh.primitive_cylinder_add(radius=0.8, depth=0.8, location=(ex, -6.6, ez))
        shroud = bpy.context.active_object
        shroud.name = f"Main_Thruster_Shroud_{i}"
        shroud.rotation_euler = (math.radians(90), 0.0, 0.0)
        shroud.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(shroud, width=0.03)

        # Graphite Inner Rim
        bpy.ops.mesh.primitive_cylinder_add(radius=0.68, depth=0.82, location=(ex, -6.6, ez))
        irim = bpy.context.active_object
        irim.rotation_euler = (math.radians(90), 0.0, 0.0)
        irim.data.materials.append(materials['graphite'])

        # Emissive Core Glow
        bpy.ops.mesh.primitive_cylinder_add(radius=0.55, depth=0.2, location=(ex, -6.7, ez))
        glow = bpy.context.active_object
        glow.name = f"Main_Thruster_Glow_{i}"
        glow.rotation_euler = (math.radians(90), 0.0, 0.0)
        glow.data.materials.append(materials['thruster_glow'])

    # 3. 2 Deployable Solar Panel Arrays (Left & Right Stern Flanks)
    for side in [-1, 1]:
        px = side * 3.8
        py = -4.2
        pz = -0.2
        
        # Articulated Hinged Mounting Arm
        bpy.ops.mesh.primitive_cylinder_add(radius=0.1, depth=1.2, location=(side * 3.1, py, pz))
        arm = bpy.context.active_object
        arm.rotation_euler = (0.0, math.radians(side * 75), 0.0)
        arm.data.materials.append(materials['steel'])

        # Solar Panel Frame
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, pz))
        p_frame = bpy.context.active_object
        p_frame.name = f"Solar_Panel_Frame_{side}"
        p_frame.scale = (1.6, 3.2, 0.08)
        p_frame.rotation_euler = (math.radians(15), 0.0, math.radians(side * -10))
        p_frame.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(p_frame, width=0.02)

        # 3x6 Photovoltaic Grid Cells Inset
        for row in range(6):
            for col in range(3):
                cx = px - 0.5 + col * 0.5
                cy = py - 1.2 + row * 0.48
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, pz + 0.05))
                cell = bpy.context.active_object
                cell.scale = (0.42, 0.42, 0.02)
                cell.rotation_euler = (math.radians(15), 0.0, math.radians(side * -10))
                cell.data.materials.append(materials['solar_cell'])

def build_studio_environment():
    """ Sets up isometric camera at (18, -22, 14) pointing to (0, 0, 1) and 3-point studio lighting """
    # Camera setup
    cam_data = bpy.data.cameras.new(name="StudioCamera")
    cam_data.lens = 55.0
    cam_obj = bpy.data.objects.new(name="StudioCamera", object_data=cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    
    cam_location = Vector((18.0, -22.0, 14.0))
    target_location = Vector((0.0, 0.0, 1.0))
    
    cam_obj.location = cam_location
    direction = target_location - cam_location
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_mode = 'QUATERNION'
    cam_obj.rotation_quaternion = rot_quat
    
    bpy.context.scene.camera = cam_obj

    # Studio Lighting Setup
    # Key Sun Light (Warm Key)
    key_light_data = bpy.data.lights.new(name="KeySunLight", type='SUN')
    key_light_data.energy = 4.5
    key_light_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new(name="KeySunLight", object_data=key_light_data)
    bpy.context.scene.collection.objects.link(key_obj)
    key_obj.location = (15.0, -15.0, 20.0)
    key_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))

    # Fill Area Light (Cool Soft Fill)
    fill_light_data = bpy.data.lights.new(name="FillAreaLight", type='AREA')
    fill_light_data.energy = 350.0
    fill_light_data.color = (0.75, 0.85, 1.0)
    fill_light_data.size = 12.0
    fill_obj = bpy.data.objects.new(name="FillAreaLight", object_data=fill_light_data)
    bpy.context.scene.collection.objects.link(fill_obj)
    fill_obj.location = (-15.0, -10.0, 12.0)
    fill_obj.rotation_euler = (math.radians(50), math.radians(-20), math.radians(40))

    # Rim Back Light (High Intensity Cyan/White Rim)
    rim_light_data = bpy.data.lights.new(name="RimBackLight", type='AREA')
    rim_light_data.energy = 600.0
    rim_light_data.color = (0.85, 0.95, 1.0)
    rim_light_data.size = 14.0
    rim_obj = bpy.data.objects.new(name="RimBackLight", object_data=rim_light_data)
    bpy.context.scene.collection.objects.link(rim_obj)
    rim_obj.location = (-12.0, 18.0, 15.0)
    rim_obj.rotation_euler = (math.radians(-40), math.radians(25), math.radians(-35))

    # World Background Color (Dark Studio Slate)
    world = bpy.context.scene.world
    if world is None:
        world = bpy.data.worlds.new("StudioWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.04, 0.05, 0.07, 1.0)
        bg_node.inputs['Strength'].default_value = 0.8

def setup_render_settings(output_png_path):
    """ Configures Cycles render engine for high quality 1920x1080 PNG preview """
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
    """ Exports all station mesh objects to production ready GLB file """
    bpy.ops.object.select_all(action='DESELECT')
    exclude_names = ["StudioCamera", "KeySunLight", "FillAreaLight", "RimBackLight"]
    for obj in bpy.context.scene.objects:
        if obj.name not in exclude_names:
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
    print("=== Starting Sci-Fi Terrestrial Station Design #3 Generation (Asset 12) ===")
    reset_scene()
    
    materials = create_materials()
    print("1. Materials created (Industrial Orange, Graphite Chassis, Steel, Hazard Yellow/Black, Cyan Datum Neon, Thrusters).")
    
    build_main_hull(materials)
    print("2. Main Oblong Octagonal Fuselage & Graphite Skeleton frame created.")
    
    build_lower_keel_and_impellers(materials)
    print("3. Submerged Keel, 3 horizontal impeller fans, and 4 stabilizer fins created.")
    
    build_front_bow_and_prongs(materials)
    print("4. Bow forward cab, front window, and triple heavy prongs / skids created.")
    
    build_helipad_and_hazard(materials)
    print("5. Helipad platform, steel lattice railing, diagonal hazard stripes, and 'H' emblem created.")
    
    build_command_tower(materials)
    print("6. 2-Tier Command Tower, observatory windows, radar dish, and antenna mast created.")
    
    build_crane(materials)
    print("7. Industrial Mini-Crane, boom arm, hoist cable, and hook created.")
    
    build_turrets(materials)
    print("8. 2 Double Defensive Turrets with heat sink fins created.")
    
    build_cyan_datum_and_thrusters(materials)
    print("9. Cyan Datum emission line, 4 rear main thrusters, and 2 deployable solar panels created.")

    build_studio_environment()
    print("10. Studio environment, camera (18, -22, 14) pointing to (0, 0, 1), and lighting configured.")

    preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_station_3_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_terrestrial_station_3.glb"

    setup_render_settings(preview_png_path)
    print("11. Rendering studio preview PNG (1920x1080)...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)
    print("=== Asset 12 Generation & Export Complete! ===")

if __name__ == "__main__":
    main()
