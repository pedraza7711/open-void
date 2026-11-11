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
    return main_col

def add_procedural_panel_bump(nodes, links, bsdf, strength=0.14, scale=45.0):
    bump_node = nodes.new('ShaderNodeBump')
    bump_node.inputs['Strength'].default_value = strength
    bump_node.inputs['Distance'].default_value = 0.012

    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    # Noise bump for fine industrial surface grain
    noise_bump = nodes.new('ShaderNodeTexNoise')
    noise_bump.inputs['Scale'].default_value = scale
    noise_bump.inputs['Detail'].default_value = 6.0
    noise_bump.inputs['Roughness'].default_value = 0.65
    links.new(mapping.outputs['Vector'], noise_bump.inputs['Vector'])

    # Voronoi F1 for crisp armor micro-panel cutlines
    voronoi_panel = nodes.new('ShaderNodeTexVoronoi')
    voronoi_panel.feature = 'F1'
    voronoi_panel.distance = 'EUCLIDEAN'
    voronoi_panel.inputs['Scale'].default_value = 7.5
    links.new(mapping.outputs['Vector'], voronoi_panel.inputs['Vector'])

    # ColorRamp to convert Voronoi distance to sharp engraved panel seam lines
    panel_ramp = nodes.new('ShaderNodeValToRGB')
    panel_ramp.color_ramp.elements[0].position = 0.0
    panel_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    panel_ramp.color_ramp.elements[1].position = 0.075
    panel_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    links.new(voronoi_panel.outputs['Distance'], panel_ramp.inputs['Fac'])

    # Combine surface noise bump and panel groove cutouts
    mix_bump = nodes.new('ShaderNodeMath')
    mix_bump.operation = 'MULTIPLY'
    links.new(noise_bump.outputs['Fac'], mix_bump.inputs[0])
    links.new(panel_ramp.outputs['Color'], mix_bump.inputs[1])

    links.new(mix_bump.outputs['Value'], bump_node.inputs['Height'])
    links.new(bump_node.outputs['Normal'], bsdf.inputs['Normal'])

def add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex, min_rough=0.16, max_rough=0.58):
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

    # Mix base color with bright silver metallic edge wear (#E2E8F0)
    mix_col = nodes.new('ShaderNodeMixRGB')
    mix_col.inputs['Color1'].default_value = srgb_to_linear(base_color_hex)
    mix_col.inputs['Color2'].default_value = srgb_to_linear("E2E8F0") # Pure bright silver specular edge
    links.new(wear_ramp.outputs['Color'], mix_col.inputs['Factor'])
    links.new(mix_col.outputs['Color'], bsdf.inputs['Base Color'])

    # 2. Industrial Noise Roughness Map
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

    # On silver edge wear, lower roughness to 0.08 for bright metallic edge flashes!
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

def add_thermal_engine_gradient(nodes, links, bsdf):
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])

    gradient = nodes.new('ShaderNodeTexGradient')
    gradient.gradient_type = 'SPHERICAL'
    links.new(mapping.outputs['Vector'], gradient.inputs['Vector'])

    # Color ramp: Center = Pure White (#FFFFFF), Mid = Plasma Orange (#FF8C00), Edge = Deep Flame (#FF2200)
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.0
    color_ramp.color_ramp.elements[0].color = (1.0, 1.0, 1.0, 1.0) # Incandescent pure white center
    color_ramp.color_ramp.elements[1].position = 0.35
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("FF8C00") # Plasma orange halo
    
    if len(color_ramp.color_ramp.elements) < 3:
        color_ramp.color_ramp.elements.new(0.80)
    color_ramp.color_ramp.elements[2].position = 0.80
    color_ramp.color_ramp.elements[2].color = srgb_to_linear("FF2200") # Deep flame edge

    links.new(gradient.outputs['Fac'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])

    if "Emission Color" in bsdf.inputs:
        links.new(color_ramp.outputs['Color'], bsdf.inputs['Emission Color'])

    # Emission strength ramp: Center = 35.0, Outer = 15.0
    strength_ramp = nodes.new('ShaderNodeValToRGB')
    strength_ramp.color_ramp.elements[0].position = 0.0
    strength_ramp.color_ramp.elements[0].color = (35.0, 35.0, 35.0, 1.0)
    strength_ramp.color_ramp.elements[1].position = 0.6
    strength_ramp.color_ramp.elements[1].color = (15.0, 15.0, 15.0, 1.0)
    links.new(gradient.outputs['Fac'], strength_ramp.inputs['Fac'])

    if "Emission Strength" in bsdf.inputs:
        links.new(strength_ramp.outputs['Color'], bsdf.inputs['Emission Strength'])

def create_materials():
    materials = {}
    
    # 1. Slate Blue Main Hull (#2B3544)
    mat_hull = bpy.data.materials.new(name="MAT_Slate_Blue_Hull")
    nodes_hull = mat_hull.node_tree.nodes
    links_hull = mat_hull.node_tree.links
    bsdf_hull = nodes_hull.get("Principled BSDF")
    if bsdf_hull:
        bsdf_hull.inputs["Base Color"].default_value = srgb_to_linear("2B3544")
        bsdf_hull.inputs["Metallic"].default_value = 0.25
        bsdf_hull.inputs["Roughness"].default_value = 0.38
        add_industrial_pbr_roughness_and_wear(nodes_hull, links_hull, bsdf_hull, "2B3544", min_rough=0.16, max_rough=0.55)
        add_procedural_panel_bump(nodes_hull, links_hull, bsdf_hull, strength=0.14, scale=45.0)
    materials['hull'] = mat_hull
    
    # 2. Industrial Yellow Trim (#EBB028)
    mat_yellow = bpy.data.materials.new(name="MAT_Industrial_Yellow_Trim")
    nodes_y = mat_yellow.node_tree.nodes
    links_y = mat_yellow.node_tree.links
    bsdf_y = nodes_y.get("Principled BSDF")
    if bsdf_y:
        bsdf_y.inputs["Base Color"].default_value = srgb_to_linear("EBB028")
        bsdf_y.inputs["Metallic"].default_value = 0.30
        bsdf_y.inputs["Roughness"].default_value = 0.28
        add_industrial_pbr_roughness_and_wear(nodes_y, links_y, bsdf_y, "EBB028", min_rough=0.14, max_rough=0.48)
        add_procedural_panel_bump(nodes_y, links_y, bsdf_y, strength=0.12, scale=50.0)
    materials['yellow'] = mat_yellow
    
    # 3. Amber Reflective Solar Panel (#F5B800)
    mat_solar = bpy.data.materials.new(name="MAT_Amber_Solar_Panel")
    nodes_sol = mat_solar.node_tree.nodes
    links_sol = mat_solar.node_tree.links
    bsdf_sol = nodes_sol.get("Principled BSDF")
    if bsdf_sol:
        bsdf_sol.inputs["Base Color"].default_value = srgb_to_linear("F5B800")
        bsdf_sol.inputs["Metallic"].default_value = 0.85
        bsdf_sol.inputs["Roughness"].default_value = 0.08
        if "Specular IOR Level" in bsdf_sol.inputs:
            bsdf_sol.inputs["Specular IOR Level"].default_value = 0.90
        elif "Specular" in bsdf_sol.inputs:
            bsdf_sol.inputs["Specular"].default_value = 0.90
        add_procedural_panel_bump(nodes_sol, links_sol, bsdf_sol, strength=0.04, scale=80.0)
    materials['solar'] = mat_solar
    
    # 4. Gunmetal Alloy (#3A414D)
    mat_gunmetal = bpy.data.materials.new(name="MAT_Gunmetal_Alloy")
    nodes_gm = mat_gunmetal.node_tree.nodes
    links_gm = mat_gunmetal.node_tree.links
    bsdf_gm = nodes_gm.get("Principled BSDF")
    if bsdf_gm:
        bsdf_gm.inputs["Base Color"].default_value = srgb_to_linear("3A414D")
        bsdf_gm.inputs["Metallic"].default_value = 0.92
        bsdf_gm.inputs["Roughness"].default_value = 0.22
        add_industrial_pbr_roughness_and_wear(nodes_gm, links_gm, bsdf_gm, "3A414D", min_rough=0.12, max_rough=0.45)
        add_procedural_panel_bump(nodes_gm, links_gm, bsdf_gm, strength=0.10, scale=60.0)
    materials['gunmetal'] = mat_gunmetal
    
    # 5. Cockpit Armored Glass (#D49500 / Dark Gold Tint)
    mat_glass = bpy.data.materials.new(name="MAT_Cockpit_Glass")
    bsdf_g = mat_glass.node_tree.nodes.get("Principled BSDF")
    if bsdf_g:
        bsdf_g.inputs["Base Color"].default_value = srgb_to_linear("D49500")
        bsdf_g.inputs["Metallic"].default_value = 0.50
        bsdf_g.inputs["Roughness"].default_value = 0.05
        if "Transmission Weight" in bsdf_g.inputs:
            bsdf_g.inputs["Transmission Weight"].default_value = 0.5
        elif "Transmission" in bsdf_g.inputs:
            bsdf_g.inputs["Transmission"].default_value = 0.5
    materials['glass'] = mat_glass
    
    # 6. Thermal Engine Gradient Glow (Center White #FFFFFF 35.0, Halo #FF8C00 18.0)
    mat_glow = bpy.data.materials.new(name="MAT_Plasma_Engine_Glow")
    nodes_gl = mat_glow.node_tree.nodes
    links_gl = mat_glow.node_tree.links
    bsdf_gl = nodes_gl.get("Principled BSDF")
    if bsdf_gl:
        add_thermal_engine_gradient(nodes_gl, links_gl, bsdf_gl)
    materials['glow'] = mat_glow

    # 7. Pure White Hot Core Material (#FFFFFF, Emission Strength 35.0)
    mat_core_white = bpy.data.materials.new(name="MAT_Engine_Core_White")
    bsdf_cw = mat_core_white.node_tree.nodes.get("Principled BSDF")
    if bsdf_cw:
        bsdf_cw.inputs["Base Color"].default_value = (1.0, 1.0, 1.0, 1.0)
        if "Emission Color" in bsdf_cw.inputs:
            bsdf_cw.inputs["Emission Color"].default_value = (1.0, 1.0, 1.0, 1.0)
            bsdf_cw.inputs["Emission Strength"].default_value = 35.0
        elif "Emission" in bsdf_cw.inputs:
            bsdf_cw.inputs["Emission"].default_value = (1.0, 1.0, 1.0, 1.0)
    materials['core_white'] = mat_core_white
    
    return materials

def apply_aaa_modifiers(obj, bevel_width=0.04, segments=3):
    if not obj or obj.type != 'MESH':
        return
    mesh = obj.data
    for p in mesh.polygons:
        p.use_smooth = True
        
    bevel = obj.modifiers.new(name="AAA_Bevel", type='BEVEL')
    bevel.width = bevel_width
    bevel.segments = segments
    bevel.limit_method = 'ANGLE'
    bevel.angle_limit = math.radians(30.0)
    bevel.use_clamp_overlap = True
    bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="AAA_WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True
    wn.mode = 'FACE_AREA'

def assign_material(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)

def add_cube(name, loc, scale, mat, col, apply_mod=True, bevel_width=0.04):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = loc
    obj.scale = scale
    col.objects.link(obj)
    if mat:
        assign_material(obj, mat)
    if apply_mod:
        apply_aaa_modifiers(obj, bevel_width=bevel_width)
    return obj

def add_cylinder(name, loc, radius, depth, rot_euler, mat, col, vertices=24, apply_mod=True, bevel_width=0.02):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, radius1=radius, radius2=radius, depth=depth, segments=vertices)
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = loc
    obj.rotation_euler = rot_euler
    col.objects.link(obj)
    if mat:
        assign_material(obj, mat)
    if apply_mod:
        apply_aaa_modifiers(obj, bevel_width=bevel_width)
    return obj

def build_solar_command_ship(col, mats):
    ship_root = bpy.data.objects.new("Solar_Command_Ship", None)
    col.objects.link(ship_root)
    
    # -------------------------------------------------------------
    # 1. MAIN FUSELAGE / HULL (Chamfered Heavy Capital Ship Fuselage)
    # -------------------------------------------------------------
    hull_mesh = bpy.data.meshes.new("Main_Hull_Mesh")
    hull_obj = bpy.data.objects.new("Main_Hull", hull_mesh)
    col.objects.link(hull_obj)
    hull_obj.parent = ship_root
    assign_material(hull_obj, mats['hull'])
    
    bm = bmesh.new()
    
    def get_section_verts(y, w, h, top_taper=0.7, bot_taper=0.8, z_off=0.0):
        hw = w * 0.5
        hh = h * 0.5
        top_w = hw * top_taper
        bot_w = hw * bot_taper
        return [
            Vector((-top_w, y, z_off + hh)),    # 0: top left
            Vector((top_w, y, z_off + hh)),     # 1: top right
            Vector((hw, y, z_off + hh * 0.3)),  # 2: mid-top right
            Vector((hw, y, z_off - hh * 0.4)),  # 3: mid-bot right
            Vector((bot_w, y, z_off - hh)),     # 4: bot right
            Vector((-bot_w, y, z_off - hh)),    # 5: bot left
            Vector((-hw, y, z_off - hh * 0.4)), # 6: mid-bot left
            Vector((-hw, y, z_off + hh * 0.3)), # 7: mid-top left
        ]
    
    s0 = [bm.verts.new(v) for v in get_section_verts(-5.5, 4.4, 3.0, 0.75, 0.85, 0.0)]
    s1 = [bm.verts.new(v) for v in get_section_verts(-2.0, 4.8, 3.2, 0.70, 0.80, 0.1)]
    s2 = [bm.verts.new(v) for v in get_section_verts(3.5, 4.2, 2.8, 0.65, 0.75, 0.0)]
    s3 = [bm.verts.new(v) for v in get_section_verts(5.2, 2.8, 2.0, 0.50, 0.65, -0.1)]
    s4 = [bm.verts.new(v) for v in get_section_verts(7.2, 1.0, 0.9, 0.40, 0.50, -0.3)]
    
    sections = [s0, s1, s2, s3, s4]
    
    bm.faces.new(reversed(s0))
    bm.faces.new(s4)
    
    for i in range(len(sections) - 1):
        sec_a = sections[i]
        sec_b = sections[i+1]
        for j in range(8):
            j_next = (j + 1) % 8
            bm.faces.new([sec_a[j], sec_a[j_next], sec_b[j_next], sec_b[j]])
            
    bm.to_mesh(hull_mesh)
    bm.free()
    apply_aaa_modifiers(hull_obj, bevel_width=0.04, segments=3)
    
    # -------------------------------------------------------------
    # 2. MICRO-PANELS & GREEBLE CUTOUTS (Armor Cutouts & Recessed Plates)
    # -------------------------------------------------------------
    # Raised Armor Plates along Spine
    for p in range(5):
        py = -4.0 + p * 1.8
        pw = 1.1 - p * 0.08
        spine_plate = add_cube(f"Spine_Armor_Plate_{p}", Vector((0.0, py, 1.68)), Vector((pw, 1.2, 0.12)), mats['hull'], col, bevel_width=0.03)
        spine_plate.parent = ship_root

    # Flank Armor Panels (Left & Right)
    for side in [-1, 1]:
        for idx, (py, pz, sy, sz) in enumerate([(-3.5, 0.2, 2.2, 0.9), (-0.5, 0.3, 2.5, 1.0), (2.2, 0.1, 2.0, 0.8)]):
            flank_plate = add_cube(f"Flank_Armor_Plate_{'L' if side==-1 else 'R'}_{idx}", 
                                   Vector((side * 2.38, py, pz)), 
                                   Vector((0.14, sy, sz)), 
                                   mats['hull'], col, bevel_width=0.025)
            flank_plate.parent = ship_root
            
            # Recessed Greeble Cutout inside plate
            cutout = add_cube(f"Flank_Cutout_{'L' if side==-1 else 'R'}_{idx}",
                              Vector((side * 2.42, py, pz)),
                              Vector((0.08, sy * 0.6, sz * 0.5)),
                              mats['gunmetal'], col, bevel_width=0.015)
            cutout.parent = ship_root

    # Underside / Belly Greeble Boxes & Vents
    for b in range(4):
        by = -3.8 + b * 2.2
        belly_box = add_cube(f"Belly_Greeble_Box_{b}", Vector((0.0, by, -1.55)), Vector((1.8 - b*0.2, 1.4, 0.25)), mats['gunmetal'], col, bevel_width=0.02)
        belly_box.parent = ship_root
        
        belly_vent = add_cube(f"Belly_Vent_{b}", Vector((0.0, by, -1.68)), Vector((1.2 - b*0.15, 0.8, 0.12)), mats['yellow'], col, bevel_width=0.015)
        belly_vent.parent = ship_root

    # -------------------------------------------------------------
    # 3. INDUSTRIAL YELLOW ARMOR TRIM & ACCENTS
    # -------------------------------------------------------------
    nose_trim1 = add_cube("Nose_Trim_Left", Vector((-0.85, 6.0, -0.2)), Vector((0.35, 1.8, 0.45)), mats['yellow'], col, bevel_width=0.04)
    nose_trim1.rotation_euler = (math.radians(-10), math.radians(25), math.radians(-15))
    nose_trim1.parent = ship_root
    
    nose_trim2 = add_cube("Nose_Trim_Right", Vector((0.85, 6.0, -0.2)), Vector((0.35, 1.8, 0.45)), mats['yellow'], col, bevel_width=0.04)
    nose_trim2.rotation_euler = (math.radians(-10), math.radians(-25), math.radians(15))
    nose_trim2.parent = ship_root

    stripe_l = add_cube("Stripe_Left", Vector((-2.25, 0.8, 0.1)), Vector((0.25, 5.0, 0.5)), mats['yellow'], col, bevel_width=0.04)
    stripe_l.parent = ship_root
    
    stripe_r = add_cube("Stripe_Right", Vector((2.25, 0.8, 0.1)), Vector((0.25, 5.0, 0.5)), mats['yellow'], col, bevel_width=0.04)
    stripe_r.parent = ship_root

    spine_frame = add_cube("Spine_Frame", Vector((0.0, 1.0, 1.65)), Vector((1.4, 5.2, 0.25)), mats['yellow'], col, bevel_width=0.04)
    spine_frame.parent = ship_root

    # -------------------------------------------------------------
    # 4. COCKPIT & TACTICAL COMMAND BRIDGE (CUPOLA)
    # -------------------------------------------------------------
    cockpit_frame = add_cube("Cockpit_Frame", Vector((0.0, 4.8, 1.15)), Vector((1.5, 1.8, 0.75)), mats['yellow'], col, bevel_width=0.04)
    cockpit_frame.rotation_euler = (math.radians(-12), 0, 0)
    cockpit_frame.parent = ship_root

    cockpit_glass = add_cube("Cockpit_Glass", Vector((0.0, 4.95, 1.22)), Vector((1.35, 1.5, 0.65)), mats['glass'], col, bevel_width=0.02)
    cockpit_glass.rotation_euler = (math.radians(-12), 0, 0)
    cockpit_glass.parent = ship_root
    
    cupola_base = add_cube("Cupola_Base", Vector((0.0, -2.5, 1.95)), Vector((2.0, 2.4, 0.65)), mats['hull'], col, bevel_width=0.04)
    cupola_base.parent = ship_root
    
    cupola_trim = add_cube("Cupola_Trim", Vector((0.0, -2.5, 2.35)), Vector((2.1, 2.5, 0.15)), mats['yellow'], col, bevel_width=0.04)
    cupola_trim.parent = ship_root
    
    cupola_glass = add_cube("Cupola_Glass_Slits", Vector((0.0, -2.5, 2.2)), Vector((1.85, 2.25, 0.25)), mats['glass'], col, bevel_width=0.02)
    cupola_glass.parent = ship_root

    # Bridge Sensor Antenna Mast Greeble
    antenna_base = add_cube("Bridge_Antenna_Base", Vector((0.0, -1.8, 2.48)), Vector((0.4, 0.6, 0.2)), mats['gunmetal'], col, bevel_width=0.015)
    antenna_base.parent = ship_root
    antenna_mast = add_cylinder("Bridge_Antenna_Mast", Vector((0.0, -1.8, 2.85)), 0.04, 0.75, (0, 0, 0), mats['yellow'], col, bevel_width=0.01)
    antenna_mast.parent = ship_root

    # -------------------------------------------------------------
    # 5. AMBER SOLAR PANEL ARRAYS (Dual Sloped Longitudinal Wings)
    # -------------------------------------------------------------
    for side in [-1, 1]:
        wing_housing = add_cube(f"Solar_Wing_Housing_{'L' if side==-1 else 'R'}", 
                                Vector((side * 2.3, 0.8, 1.6)), 
                                Vector((1.5, 4.6, 0.15)), 
                                mats['yellow'], col, bevel_width=0.04)
        wing_housing.rotation_euler = (0, math.radians(side * -22), 0)
        wing_housing.parent = ship_root
        
        solar_surface = add_cube(f"Solar_Surface_{'L' if side==-1 else 'R'}", 
                                 Vector((side * 2.3, 0.8, 1.68)), 
                                 Vector((1.38, 4.4, 0.08)), 
                                 mats['solar'], col, bevel_width=0.02)
        solar_surface.rotation_euler = (0, math.radians(side * -22), 0)
        solar_surface.parent = ship_root
        
        for g in range(-2, 3):
            grid_bar = add_cube(f"Solar_Grid_{'L' if side==-1 else 'R'}_{g}",
                                Vector((side * 2.3, 0.8 + g * 0.9, 1.72)),
                                Vector((1.4, 0.08, 0.06)),
                                mats['gunmetal'], col, bevel_width=0.01)
            grid_bar.rotation_euler = (0, math.radians(side * -22), 0)
            grid_bar.parent = ship_root

    # -------------------------------------------------------------
    # 6. ARMAMENT: 4 FRONT CANNONS & RCS THRUSTER ATTITUDE BLOCKS
    # -------------------------------------------------------------
    for side in [-1, 1]:
        turret = add_cube(f"Chin_Turret_{'L' if side==-1 else 'R'}", Vector((side * 0.7, 4.5, -0.95)), Vector((0.45, 0.9, 0.45)), mats['yellow'], col, bevel_width=0.03)
        turret.parent = ship_root
        
        sleeve = add_cylinder(f"Chin_Sleeve_{'L' if side==-1 else 'R'}", Vector((side * 0.7, 5.4, -0.95)), 0.16, 1.2, (math.radians(90), 0, 0), mats['gunmetal'], col, bevel_width=0.02)
        sleeve.parent = ship_root
        
        barrel = add_cylinder(f"Chin_Barrel_{'L' if side==-1 else 'R'}", Vector((side * 0.7, 6.6, -0.95)), 0.11, 2.0, (math.radians(90), 0, 0), mats['gunmetal'], col, bevel_width=0.01)
        barrel.parent = ship_root
        
        muzzle = add_cylinder(f"Chin_Muzzle_{'L' if side==-1 else 'R'}", Vector((side * 0.7, 7.65, -0.95)), 0.13, 0.3, (math.radians(90), 0, 0), mats['yellow'], col, bevel_width=0.02)
        muzzle.parent = ship_root

    for side in [-1, 1]:
        flank_turret = add_cube(f"Flank_Turret_{'L' if side==-1 else 'R'}", Vector((side * 2.4, 2.5, -0.4)), Vector((0.4, 0.8, 0.4)), mats['yellow'], col, bevel_width=0.03)
        flank_turret.parent = ship_root
        
        flank_barrel = add_cylinder(f"Flank_Barrel_{'L' if side==-1 else 'R'}", Vector((side * 2.4, 3.5, -0.4)), 0.09, 1.6, (math.radians(90), 0, 0), mats['gunmetal'], col, bevel_width=0.01)
        flank_barrel.parent = ship_root
        
        flank_tip = add_cylinder(f"Flank_Tip_{'L' if side==-1 else 'R'}", Vector((side * 2.4, 4.35, -0.4)), 0.10, 0.2, (math.radians(90), 0, 0), mats['yellow'], col, bevel_width=0.01)
        flank_tip.parent = ship_root

    # Quad RCS Attitude Thruster Blocks (Nose Port/Starboard)
    for side in [-1, 1]:
        rcs_block = add_cube(f"RCS_Nose_{'L' if side==-1 else 'R'}", Vector((side * 1.3, 6.2, 0.1)), Vector((0.25, 0.4, 0.25)), mats['gunmetal'], col, bevel_width=0.015)
        rcs_block.parent = ship_root
        for rx, rz in [(-0.1, 0.0), (0.1, 0.0), (0.0, 0.1), (0.0, -0.1)]:
            rcs_nozzle = add_cylinder(f"RCS_Nozzle_{'L' if side==-1 else 'R'}_{rx}_{rz}", Vector((side * 1.45 + rx, 6.2, 0.1 + rz)), 0.035, 0.1, (0, math.radians(side * 90), 0), mats['yellow'], col, bevel_width=0.005)
            rcs_nozzle.parent = ship_root

    # -------------------------------------------------------------
    # 7. EXTERNAL ALLOY CONDUITS & PIPING
    # -------------------------------------------------------------
    for side in [-1, 1]:
        pipe = add_cylinder(f"Lateral_Pipe_{'L' if side==-1 else 'R'}", 
                            Vector((side * 2.35, -0.5, 0.3)), 
                            0.09, 6.5, 
                            (math.radians(90), 0, 0), 
                            mats['gunmetal'], col, bevel_width=0.01)
        pipe.parent = ship_root
        
        for py in [-3.2, -1.0, 1.2, 2.5]:
            ring = add_cylinder(f"Pipe_Ring_{'L' if side==-1 else 'R'}_{py}", 
                                Vector((side * 2.35, py, 0.3)), 
                                0.12, 0.15, 
                                (math.radians(90), 0, 0), 
                                mats['yellow'], col, bevel_width=0.01)
            ring.parent = ship_root

    spine_pipe = add_cylinder("Spine_Pipe", Vector((0.0, -0.5, 1.82)), 0.10, 7.0, (math.radians(90), 0, 0), mats['gunmetal'], col, bevel_width=0.01)
    spine_pipe.parent = ship_root
    for py in [-3.8, -1.5, 0.8, 2.8]:
        s_ring = add_cylinder(f"Spine_Ring_{py}", Vector((0.0, py, 1.82)), 0.13, 0.15, (math.radians(90), 0, 0), mats['yellow'], col, bevel_width=0.01)
        s_ring.parent = ship_root

    # -------------------------------------------------------------
    # 8. OUTRIGGER STABILIZER PODS (Twin Lateral Thruster Pods)
    # -------------------------------------------------------------
    for side in [-1, 1]:
        strut = add_cube(f"Outrigger_Strut_{'L' if side==-1 else 'R'}", 
                         Vector((side * 2.8, -3.2, 0.0)), 
                         Vector((1.2, 0.6, 0.3)), 
                         mats['gunmetal'], col, bevel_width=0.03)
        strut.rotation_euler = (0, 0, math.radians(side * -10))
        strut.parent = ship_root
        
        pod = add_cube(f"Outrigger_Pod_{'L' if side==-1 else 'R'}", 
                       Vector((side * 3.7, -3.2, 0.0)), 
                       Vector((0.7, 3.2, 0.9)), 
                       mats['hull'], col, bevel_width=0.04)
        pod.parent = ship_root
        
        pod_armor = add_cube(f"Outrigger_Armor_{'L' if side==-1 else 'R'}", 
                             Vector((side * 4.08, -3.2, 0.0)), 
                             Vector((0.15, 3.3, 0.95)), 
                             mats['yellow'], col, bevel_width=0.04)
        pod_armor.parent = ship_root

        # Pod Greeble Heat Sink Fins
        for f in range(4):
            fin = add_cube(f"Outrigger_Fin_{'L' if side==-1 else 'R'}_{f}",
                           Vector((side * 3.7, -2.2 - f * 0.5, 0.52)),
                           Vector((0.5, 0.12, 0.18)),
                           mats['gunmetal'], col, bevel_width=0.01)
            fin.parent = ship_root

        probe = add_cylinder(f"Outrigger_Probe_{'L' if side==-1 else 'R'}", 
                             Vector((side * 3.7, -1.5, 0.0)), 
                             0.18, 0.6, 
                             (math.radians(90), 0, 0), 
                             mats['yellow'], col, bevel_width=0.02)
        probe.parent = ship_root

        vent_housing = add_cylinder(f"Outrigger_Vent_{'L' if side==-1 else 'R'}", 
                                    Vector((side * 3.7, -4.85, 0.0)), 
                                    0.32, 0.4, 
                                    (math.radians(90), 0, 0), 
                                    mats['gunmetal'], col, bevel_width=0.02)
        vent_housing.parent = ship_root
        
        # Outrigger Plasma Vent Flame Halo (Orange)
        vent_glow = add_cylinder(f"Outrigger_Glow_{'L' if side==-1 else 'R'}", 
                                 Vector((side * 3.7, -5.0, 0.0)), 
                                 0.26, 0.12, 
                                 (math.radians(90), 0, 0), 
                                 mats['glow'], col, apply_mod=False)
        vent_glow.parent = ship_root

        # Outrigger Incandescent Thermal Core (Pure White 35.0)
        vent_core = add_cylinder(f"Outrigger_Core_{'L' if side==-1 else 'R'}", 
                                 Vector((side * 3.7, -4.95, 0.0)), 
                                 0.16, 0.10, 
                                 (math.radians(90), 0, 0), 
                                 mats['core_white'], col, apply_mod=False)
        vent_core.parent = ship_root

    # -------------------------------------------------------------
    # 9. STERN ENGINE CASING & 4 QUAD PLASMA ENGINE MATRIX
    # -------------------------------------------------------------
    stern_bulkhead = add_cube("Stern_Bulkhead", Vector((0.0, -5.8, 0.0)), Vector((4.0, 0.8, 2.6)), mats['hull'], col, bevel_width=0.04)
    stern_bulkhead.parent = ship_root
    
    stern_frame = add_cube("Stern_Frame", Vector((0.0, -6.1, 0.0)), Vector((4.1, 0.3, 2.7)), mats['yellow'], col, bevel_width=0.04)
    stern_frame.parent = ship_root

    engine_coords = [
        (-1.15, 0.65),  # Upper Left
        (1.15, 0.65),   # Upper Right
        (-1.15, -0.65), # Lower Left
        (1.15, -0.65),  # Lower Right
    ]
    
    for idx, (ex, ez) in enumerate(engine_coords):
        e_shroud = add_cube(f"Engine_Shroud_{idx+1}", Vector((ex, -6.2, ez)), Vector((0.95, 0.6, 0.95)), mats['yellow'], col, bevel_width=0.04)
        e_shroud.parent = ship_root
        
        e_nozzle = add_cylinder(f"Engine_Nozzle_{idx+1}", Vector((ex, -6.45, ez)), 0.44, 0.8, (math.radians(90), 0, 0), mats['gunmetal'], col, vertices=32, bevel_width=0.02)
        e_nozzle.parent = ship_root

        e_ring = add_cylinder(f"Engine_Inner_Ring_{idx+1}", Vector((ex, -6.7, ez)), 0.38, 0.3, (math.radians(90), 0, 0), mats['gunmetal'], col, vertices=32, bevel_width=0.01)
        e_ring.parent = ship_root
        
        # Thermal Gradient Outer Plasma Halo (#FF8C00 18.0)
        e_halo = add_cylinder(f"Engine_Plasma_Halo_{idx+1}", Vector((ex, -6.82, ez)), 0.34, 0.12, (math.radians(90), 0, 0), mats['glow'], col, vertices=32, apply_mod=False)
        e_halo.parent = ship_root

        # Thermal Gradient Pure White Hot Core (#FFFFFF 35.0)
        e_core = add_cylinder(f"Engine_Plasma_White_Core_{idx+1}", Vector((ex, -6.78, ez)), 0.20, 0.10, (math.radians(90), 0, 0), mats['core_white'], col, vertices=32, apply_mod=False)
        e_core.parent = ship_root

    # -------------------------------------------------------------
    # 10. ADDITIONAL GREEBLES & SENSOR ARRAY LIGHTS
    # -------------------------------------------------------------
    for v in range(4):
        vent = add_cube(f"Spine_Vent_{v}", Vector((0.0, -3.8 + v * 0.4, 1.62)), Vector((1.0, 0.15, 0.08)), mats['gunmetal'], col, bevel_width=0.01)
        vent.parent = ship_root

    light_top = add_cube("Sensor_Light_Top", Vector((0.0, 7.0, 0.1)), Vector((0.15, 0.2, 0.15)), mats['glow'], col, apply_mod=False)
    light_top.parent = ship_root
    
    light_bot = add_cube("Sensor_Light_Bot", Vector((0.0, 6.8, -0.4)), Vector((0.15, 0.2, 0.15)), mats['glow'], col, apply_mod=False)
    light_bot.parent = ship_root

    return ship_root

def setup_studio_lighting(col):
    # World: Deep Pitch Black Space Environment (#010204)
    world = bpy.data.worlds.new("Studio_World")
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs["Color"].default_value = (0.003, 0.005, 0.010, 1.0) # Pitch black space
        bg_node.inputs["Strength"].default_value = 0.05
    bpy.context.scene.world = world

    # Key Light (Warm Star Light - Front Starboard Upper)
    key_light_data = bpy.data.lights.new(name="Key_Light", type='AREA')
    key_light_data.energy = 4500
    key_light_data.size = 6.0
    key_light_data.color = (1.0, 0.94, 0.85)
    key_light_obj = bpy.data.objects.new(name="Key_Light", object_data=key_light_data)
    key_light_obj.location = Vector((13.0, -13.0, 9.0))
    key_light_obj.rotation_euler = (math.radians(45), math.radians(25), math.radians(-35))
    col.objects.link(key_light_obj)

    # Fill Light (Cool Dark Space Shadow Fill)
    fill_light_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_light_data.energy = 1200
    fill_light_data.size = 12.0
    fill_light_data.color = (0.12, 0.20, 0.38)
    fill_light_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_light_data)
    fill_light_obj.location = Vector((-14.0, 5.0, 4.0))
    fill_light_obj.rotation_euler = (math.radians(50), math.radians(-30), math.radians(40))
    col.objects.link(fill_light_obj)

    # DIRECTIVE 2: High-Contrast Intense Cyan/Blue Rim Light (Babor / Techo)
    rim_light_data = bpy.data.lights.new(name="Rim_Light_Port", type='SPOT')
    rim_light_data.energy = 38000 # Powerful Rim Light
    rim_light_data.spot_size = math.radians(85)
    rim_light_data.spot_blend = 0.35
    rim_light_data.color = srgb_to_linear("0088FF")[:3] # Electric intense blue rim (#0088FF)
    rim_light_obj = bpy.data.objects.new(name="Rim_Light_Port", object_data=rim_light_data)
    rim_light_obj.location = Vector((-12.0, -14.0, 9.0))
    rim_light_obj.rotation_euler = (math.radians(-62), math.radians(22), math.radians(18))
    col.objects.link(rim_light_obj)

    # Secondary Cyan Top-Edge Rim Light (Techo Accent Rim)
    rim_top_data = bpy.data.lights.new(name="Rim_Light_Top", type='SPOT')
    rim_top_data.energy = 24000
    rim_top_data.spot_size = math.radians(80)
    rim_top_data.spot_blend = 0.4
    rim_top_data.color = srgb_to_linear("00D5FF")[:3] # Crisp cyan top edge highlight (#00D5FF)
    rim_top_obj = bpy.data.objects.new(name="Rim_Light_Top", object_data=rim_top_data)
    rim_top_obj.location = Vector((-4.0, -16.0, 11.0))
    rim_top_obj.rotation_euler = (math.radians(-55), math.radians(10), math.radians(5))
    col.objects.link(rim_top_obj)

    # Bottom Bounce Light
    bounce_light_data = bpy.data.lights.new(name="Bounce_Light", type='AREA')
    bounce_light_data.energy = 400
    bounce_light_data.size = 12.0
    bounce_light_data.color = (0.25, 0.35, 0.5)
    bounce_light_obj = bpy.data.objects.new(name="Bounce_Light", object_data=bounce_light_data)
    bounce_light_obj.location = Vector((0.0, 0.0, -8.0))
    bounce_light_obj.rotation_euler = (math.radians(180), 0, 0)
    col.objects.link(bounce_light_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 60
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)
    
    cam_obj.location = Vector((14.0, -16.0, 9.0))
    target = Vector((0.0, 0.5, 0.3))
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
        glare.inputs['Threshold'].default_value = 0.75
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
    print(f"Exporting clean GLB model to: {output_glb}")
    bpy.ops.export_scene.gltf(
        filepath=output_glb,
        export_format='GLB',
        export_apply=True,
        export_materials='EXPORT'
    )
    print("GLB export complete!")

def main():
    print("=== Building Solar Command Ship (Asset 01 - AAA Final Revision) ===")
    col = clean_scene()
    mats = create_materials()
    ship = build_solar_command_ship(col, mats)
    setup_studio_lighting(col)
    setup_camera(col)
    
    preview_path = r"E:\naves mmo\blender\solar_command_ship_preview.png"
    glb_path = r"E:\naves mmo\client\assets\solar_command_ship.glb"
    
    render_preview(preview_path)
    export_glb(glb_path)
    print("=== All tasks executed successfully! ===")

if __name__ == "__main__":
    main()
