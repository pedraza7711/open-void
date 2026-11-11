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

    noise_bump = nodes.new('ShaderNodeTexNoise')
    noise_bump.inputs['Scale'].default_value = scale
    noise_bump.inputs['Detail'].default_value = 6.0
    noise_bump.inputs['Roughness'].default_value = 0.65
    links.new(mapping.outputs['Vector'], noise_bump.inputs['Vector'])

    voronoi_panel = nodes.new('ShaderNodeTexVoronoi')
    voronoi_panel.feature = 'F1'
    voronoi_panel.distance = 'EUCLIDEAN'
    voronoi_panel.inputs['Scale'].default_value = 7.5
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

def add_industrial_pbr_roughness_and_wear(nodes, links, bsdf, base_color_hex, min_rough=0.18, max_rough=0.55):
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
    mix_rough.inputs['Color2'].default_value = (0.08, 0.08, 0.08, 1.0)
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

def make_emissive_material(name, color_hex, strength=12.0):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs["Base Color"].default_value = srgb_to_linear(color_hex)
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = srgb_to_linear(color_hex)
            bsdf.inputs["Emission Strength"].default_value = strength
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = srgb_to_linear(color_hex)
    return mat

def create_materials():
    materials = {}
    
    # 1. Industrial Orange (#E56B20)
    mat_orange = bpy.data.materials.new(name="MAT_Industrial_Orange")
    nodes_o = mat_orange.node_tree.nodes
    links_o = mat_orange.node_tree.links
    bsdf_o = nodes_o.get("Principled BSDF")
    if bsdf_o:
        bsdf_o.inputs["Base Color"].default_value = srgb_to_linear("E56B20")
        bsdf_o.inputs["Metallic"].default_value = 0.20
        bsdf_o.inputs["Roughness"].default_value = 0.32
        add_industrial_pbr_roughness_and_wear(nodes_o, links_o, bsdf_o, "E56B20", min_rough=0.18, max_rough=0.55)
        add_procedural_panel_bump(nodes_o, links_o, bsdf_o, strength=0.14, scale=45.0)
    materials['orange'] = mat_orange
    
    # 2. Graphite Steel Chassis (#34383D)
    mat_graphite = bpy.data.materials.new(name="MAT_Graphite_Steel")
    nodes_g = mat_graphite.node_tree.nodes
    links_g = mat_graphite.node_tree.links
    bsdf_g = nodes_g.get("Principled BSDF")
    if bsdf_g:
        bsdf_g.inputs["Base Color"].default_value = srgb_to_linear("34383D")
        bsdf_g.inputs["Metallic"].default_value = 0.85
        bsdf_g.inputs["Roughness"].default_value = 0.25
        add_industrial_pbr_roughness_and_wear(nodes_g, links_g, bsdf_g, "34383D", min_rough=0.12, max_rough=0.48)
        add_procedural_panel_bump(nodes_g, links_g, bsdf_g, strength=0.10, scale=60.0)
    materials['graphite'] = mat_graphite

    # 3. Safety Yellow (#F4B41A)
    mat_yellow = bpy.data.materials.new(name="MAT_Safety_Yellow")
    nodes_y = mat_yellow.node_tree.nodes
    links_y = mat_yellow.node_tree.links
    bsdf_y = nodes_y.get("Principled BSDF")
    if bsdf_y:
        bsdf_y.inputs["Base Color"].default_value = srgb_to_linear("F4B41A")
        bsdf_y.inputs["Metallic"].default_value = 0.15
        bsdf_y.inputs["Roughness"].default_value = 0.28
        add_industrial_pbr_roughness_and_wear(nodes_y, links_y, bsdf_y, "F4B41A", min_rough=0.15, max_rough=0.50)
        add_procedural_panel_bump(nodes_y, links_y, bsdf_y, strength=0.10, scale=50.0)
    materials['yellow'] = mat_yellow

    # 4. Tinted Cockpit Glass (#1E252B / Reflective Glass)
    mat_glass = bpy.data.materials.new(name="MAT_Tinted_Glass")
    nodes_gls = mat_glass.node_tree.nodes
    bsdf_gls = nodes_gls.get("Principled BSDF")
    if bsdf_gls:
        bsdf_gls.inputs["Base Color"].default_value = srgb_to_linear("1E252B")
        bsdf_gls.inputs["Metallic"].default_value = 0.60
        bsdf_gls.inputs["Roughness"].default_value = 0.05
        if "Specular IOR Level" in bsdf_gls.inputs:
            bsdf_gls.inputs["Specular IOR Level"].default_value = 0.95
        elif "Specular" in bsdf_gls.inputs:
            bsdf_gls.inputs["Specular"].default_value = 0.95
    materials['glass'] = mat_glass

    # 5. Safety Hazard Stripes (Procedural Diagonal Yellow / Dark Graphite)
    mat_hazard = bpy.data.materials.new(name="MAT_Hazard_Stripes")
    nodes_hz = mat_hazard.node_tree.nodes
    links_hz = mat_hazard.node_tree.links
    bsdf_hz = nodes_hz.get("Principled BSDF")
    if bsdf_hz:
        bsdf_hz.inputs["Metallic"].default_value = 0.30
        bsdf_hz.inputs["Roughness"].default_value = 0.30

        tc = nodes_hz.new('ShaderNodeTexCoord')
        mp = nodes_hz.new('ShaderNodeMapping')
        mp.inputs['Rotation'].default_value[2] = 0.785398 # 45 deg
        mp.inputs['Scale'].default_value[0] = 6.0

        math_node = nodes_hz.new('ShaderNodeMath')
        math_node.operation = 'MODULO'
        math_node.inputs[1].default_value = 1.0

        ramp = nodes_hz.new('ShaderNodeValToRGB')
        ramp.color_ramp.interpolation = 'CONSTANT'
        ramp.color_ramp.elements[0].position = 0.0
        ramp.color_ramp.elements[0].color = srgb_to_linear("F4B41A")
        ramp.color_ramp.elements[1].position = 0.5
        ramp.color_ramp.elements[1].color = srgb_to_linear("1E252B")

        links_hz.new(tc.outputs['Object'], mp.inputs['Vector'])
        links_hz.new(mp.outputs['Vector'], math_node.inputs[0])
        links_hz.new(math_node.outputs['Value'], ramp.inputs['Fac'])
        links_hz.new(ramp.outputs['Color'], bsdf_hz.inputs['Base Color'])
    materials['hazard'] = mat_hazard

    # 6. Thermal Engine Emissive Glow (#FFEE66, Strength 12.0)
    materials['glow'] = make_emissive_material("MAT_Amber_Engine_Glow", "FFEE66", strength=12.0)

    # 7. Headlight Array Emissive White/Yellow (#FFFFD0, Strength 15.0)
    materials['headlight'] = make_emissive_material("MAT_Headlight_Glow", "FFFFD0", strength=15.0)

    # 8. Laser Emitter Glow (#FF5500, Strength 12.0)
    materials['laser_glow'] = make_emissive_material("MAT_Laser_Glow", "FF5500", strength=12.0)

    # 9. Chrome / Silver Metallic Piping (#9AA5B5)
    mat_chrome = bpy.data.materials.new(name="MAT_Chrome_Pipes")
    bsdf_ch = mat_chrome.node_tree.nodes.get("Principled BSDF")
    if bsdf_ch:
        bsdf_ch.inputs["Base Color"].default_value = srgb_to_linear("9AA5B5")
        bsdf_ch.inputs["Metallic"].default_value = 0.95
        bsdf_ch.inputs["Roughness"].default_value = 0.12
    materials['chrome'] = mat_chrome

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

# -------------------------------------------------------------
# 1. OCTAGONAL NOSE & COCKPIT MODULE WITH LOADER SCOOP
# Orientation: Front Nose facing -Y (towards camera at Y=-22)
# -------------------------------------------------------------
def build_octagonal_cockpit(col, mats, parent_obj):
    mesh = bpy.data.meshes.new("Octagonal_Cockpit_Mesh")
    obj = bpy.data.objects.new("Octagonal_Cockpit", mesh)
    col.objects.link(obj)
    obj.parent = parent_obj
    assign_material(obj, mats['orange'])

    bm = bmesh.new()
    
    # 8-sided octagonal cross section generator
    def get_octagonal_verts(y, w, h, z_off=0.2):
        hw = w * 0.5
        hh = h * 0.5
        corner_w = hw * 0.45
        corner_h = hh * 0.45
        return [
            Vector((-corner_w, y, z_off + hh)),        # 0: Top-Left
            Vector((corner_w, y, z_off + hh)),         # 1: Top-Right
            Vector((hw, y, z_off + corner_h)),         # 2: Mid-Top-Right
            Vector((hw, y, z_off - corner_h)),         # 3: Mid-Bot-Right
            Vector((corner_w, y, z_off - hh)),         # 4: Bot-Right
            Vector((-corner_w, y, z_off - hh)),        # 5: Bot-Left
            Vector((-hw, y, z_off - corner_h)),        # 6: Mid-Bot-Left
            Vector((-hw, y, z_off + corner_h)),        # 7: Mid-Top-Left
        ]

    # Sections from chassis junction (Y=-3.6) to forward nose tip (Y=-8.5)
    s0 = [bm.verts.new(v) for v in get_octagonal_verts(-3.6, 3.8, 3.0, z_off=0.2)]
    s1 = [bm.verts.new(v) for v in get_octagonal_verts(-5.6, 4.0, 3.2, z_off=0.3)]
    s2 = [bm.verts.new(v) for v in get_octagonal_verts(-7.4, 2.8, 2.4, z_off=0.1)]
    s3 = [bm.verts.new(v) for v in get_octagonal_verts(-8.5, 1.6, 1.4, z_off=-0.1)]

    sections = [s0, s1, s2, s3]
    bm.faces.new(s0)
    bm.faces.new(reversed(s3))

    for i in range(len(sections) - 1):
        sec_a = sections[i]
        sec_b = sections[i + 1]
        for j in range(8):
            next_j = (j + 1) % 8
            v1 = sec_a[j]
            v2 = sec_a[next_j]
            v3 = sec_b[next_j]
            v4 = sec_b[j]
            bm.faces.new([v4, v3, v2, v1])

    bm.to_mesh(mesh)
    bm.free()
    apply_aaa_modifiers(obj, bevel_width=0.04, segments=3)

    # Glass Windows Canopy on Upper-Front Faces (Multi-pane Cockpit Canopy)
    glass_obj = add_cube("Cockpit_Glass_Canopy", Vector((0.0, -6.1, 1.78)), Vector((2.1, 2.2, 0.45)), mats['glass'], col)
    glass_obj.rotation_euler = (math.radians(-18), 0, 0)
    glass_obj.parent = parent_obj

    # Canopy Metal Frame Struts
    strut_center = add_cube("Canopy_Center_Strut", Vector((0.0, -6.1, 1.98)), Vector((0.14, 2.3, 0.14)), mats['graphite'], col)
    strut_center.rotation_euler = (math.radians(-18), 0, 0)
    strut_center.parent = parent_obj

    # Front Headlight Array (2x2 Grid on Nose Tip face Y=-8.52)
    frame = add_cube("Headlight_Housing", Vector((0.0, -8.52, 0.0)), Vector((1.1, 0.14, 0.9)), mats['graphite'], col)
    frame.parent = parent_obj
    
    light_offsets = [(-0.32, 0.22), (0.32, 0.22), (-0.32, -0.22), (0.32, -0.22)]
    for idx, (lx, lz) in enumerate(light_offsets):
        lens = add_cube(f"Headlight_Lens_{idx}", Vector((lx, -8.58, lz)), Vector((0.26, 0.08, 0.26)), mats['headlight'], col, apply_mod=False)
        lens.parent = parent_obj

    # Loader Scoop / Dozer Blade Underneath
    build_loader_scoop(col, mats, parent_obj)

def build_loader_scoop(col, mats, parent_obj):
    # Main Heavy Blade Body (Facing -Y)
    scoop_mesh = bpy.data.meshes.new("Loader_Scoop_Mesh")
    scoop_obj = bpy.data.objects.new("Loader_Scoop", scoop_mesh)
    col.objects.link(scoop_obj)
    scoop_obj.parent = parent_obj
    assign_material(scoop_obj, mats['graphite'])

    bm = bmesh.new()
    v0 = bm.verts.new((-1.8, -6.0, -0.3))
    v1 = bm.verts.new((1.8, -6.0, -0.3))
    v2 = bm.verts.new((2.0, -8.6, -0.8))
    v3 = bm.verts.new((-2.0, -8.6, -0.8))

    v4 = bm.verts.new((-2.1, -8.9, -1.5))
    v5 = bm.verts.new((2.1, -8.9, -1.5))
    v6 = bm.verts.new((1.9, -6.2, -1.2))
    v7 = bm.verts.new((-1.9, -6.2, -1.2))

    bm.faces.new([v3, v2, v1, v0])
    bm.faces.new([v4, v5, v2, v3])
    bm.faces.new([v7, v6, v5, v4])
    bm.faces.new([v0, v1, v6, v7])
    bm.faces.new([v7, v4, v3, v0])
    bm.faces.new([v2, v5, v6, v1])

    bm.to_mesh(scoop_mesh)
    bm.free()
    apply_aaa_modifiers(scoop_obj, bevel_width=0.03)

    # Vivid Orange Side Shields
    g_left = add_cube("Scoop_Guard_L", Vector((-2.0, -7.5, -0.9)), Vector((0.18, 2.6, 0.9)), mats['orange'], col)
    g_right = add_cube("Scoop_Guard_R", Vector((2.0, -7.5, -0.9)), Vector((0.18, 2.6, 0.9)), mats['orange'], col)
    g_left.parent = parent_obj
    g_right.parent = parent_obj

    # Digging Teeth along Front Scraping Edge (Safety Yellow)
    for t in range(7):
        tx = -1.65 + t * 0.55
        tooth = add_cube(f"Scoop_Tooth_{t}", Vector((tx, -9.08, -1.52)), Vector((0.22, 0.42, 0.14)), mats['yellow'], col)
        tooth.rotation_euler = (math.radians(-15), 0, 0)
        tooth.parent = parent_obj

    # Dual Heavy Hydraulic Pistons connecting Nose to Scoop Blade
    for side, sx in [("L", -1.9), ("R", 1.9)]:
        sleeve = add_cylinder(f"Hydraulic_Sleeve_{side}", Vector((sx, -5.6, -0.25)), 0.14, 1.6, (math.radians(-75), 0, 0), mats['graphite'], col)
        piston = add_cylinder(f"Hydraulic_Shaft_{side}", Vector((sx, -6.5, -0.65)), 0.08, 1.4, (math.radians(-75), 0, 0), mats['chrome'], col)
        sleeve.parent = parent_obj
        piston.parent = parent_obj

# -------------------------------------------------------------
# 2. CENTRAL RETICULAR SPINE (EXPOSED LATTICE CHASSIS)
# -------------------------------------------------------------
def build_central_reticular_spine(col, mats, parent_obj):
    # Main 4 Corner Beams of Chassis Frame
    beam_coords = [
        ((-1.6, 0.0, 1.3), (0.24, 7.6, 0.24)),   # Top-Left
        ((1.6, 0.0, 1.3), (0.24, 7.6, 0.24)),    # Top-Right
        ((-1.6, 0.0, -1.3), (0.24, 7.6, 0.24)),  # Bot-Left
        ((1.6, 0.0, -1.3), (0.24, 7.6, 0.24)),   # Bot-Right
    ]
    for idx, (loc, sz) in enumerate(beam_coords):
        bm_obj = add_cube(f"Spine_Long_Beam_{idx}", Vector(loc), Vector(sz), mats['graphite'], col)
        bm_obj.parent = parent_obj

    # Structural X-Truss Cross Bracing Along Mid Section
    num_bays = 5
    y_start, y_end = -3.2, 3.6
    step = (y_end - y_start) / num_bays

    for i in range(num_bays):
        y1 = y_start + i * step
        y2 = y1 + step
        ymid = (y1 + y2) * 0.5
        
        # Transverse Ring Braces
        r_top = add_cube(f"Truss_Ring_T_{i}", Vector((0.0, y1, 1.3)), Vector((3.2, 0.16, 0.18)), mats['graphite'], col)
        r_bot = add_cube(f"Truss_Ring_B_{i}", Vector((0.0, y1, -1.3)), Vector((3.2, 0.16, 0.18)), mats['graphite'], col)
        r_left = add_cube(f"Truss_Ring_L_{i}", Vector((-1.6, y1, 0.0)), Vector((0.18, 0.16, 2.6)), mats['graphite'], col)
        r_right = add_cube(f"Truss_Ring_R_{i}", Vector((1.6, y1, 0.0)), Vector((0.18, 0.16, 2.6)), mats['graphite'], col)
        for r in [r_top, r_bot, r_left, r_right]:
            r.parent = parent_obj

        # Diagonal X Struts (Side Bays Left & Right)
        strut1 = add_cylinder(f"X_Strut_L1_{i}", Vector((-1.6, ymid, 0.0)), 0.07, 2.8, (math.radians(60), 0, 0), mats['graphite'], col)
        strut2 = add_cylinder(f"X_Strut_L2_{i}", Vector((-1.6, ymid, 0.0)), 0.07, 2.8, (math.radians(-60), 0, 0), mats['graphite'], col)
        strut3 = add_cylinder(f"X_Strut_R1_{i}", Vector((1.6, ymid, 0.0)), 0.07, 2.8, (math.radians(60), 0, 0), mats['graphite'], col)
        strut4 = add_cylinder(f"X_Strut_R2_{i}", Vector((1.6, ymid, 0.0)), 0.07, 2.8, (math.radians(-60), 0, 0), mats['graphite'], col)
        for st in [strut1, strut2, strut3, strut4]:
            st.parent = parent_obj

    # Internal Machinery Bay (Cylindrical Fuel Pressure Tanks & Core)
    tank_l = add_cylinder("Fuel_Tank_Left", Vector((-0.75, 0.0, 0.0)), 0.58, 5.0, (math.radians(90), 0, 0), mats['graphite'], col)
    tank_r = add_cylinder("Fuel_Tank_Right", Vector((0.75, 0.0, 0.0)), 0.58, 5.0, (math.radians(90), 0, 0), mats['graphite'], col)
    band_l = add_cylinder("Tank_Band_L", Vector((-0.75, 0.0, 0.0)), 0.62, 1.4, (math.radians(90), 0, 0), mats['yellow'], col)
    band_r = add_cylinder("Tank_Band_R", Vector((0.75, 0.0, 0.0)), 0.62, 1.4, (math.radians(90), 0, 0), mats['yellow'], col)
    for t in [tank_l, tank_r, band_l, band_r]:
        t.parent = parent_obj

    # Exposed Mechanical Conduits & Power Cables
    for side, sx in [("L", -1.75), ("R", 1.75)]:
        pipe_top = add_cylinder(f"Pipes_Top_{side}", Vector((sx, 0.0, 1.42)), 0.10, 7.4, (math.radians(90), 0, 0), mats['chrome'], col)
        pipe_bot = add_cylinder(f"Pipes_Bot_{side}", Vector((sx, 0.0, -1.42)), 0.10, 7.4, (math.radians(90), 0, 0), mats['chrome'], col)
        pipe_top.parent = parent_obj
        pipe_bot.parent = parent_obj

    # Ventral Dual-Barrel Turret (Underside Belly)
    build_ventral_turret(col, mats, parent_obj)

def build_ventral_turret(col, mats, parent_obj):
    # Turret Base Mount & Neck
    turret_neck = add_cylinder("Ventral_Turret_Neck", Vector((0.0, -0.4, -1.45)), 0.60, 0.4, (0, 0, 0), mats['graphite'], col)
    turret_base = add_cylinder("Ventral_Turret_Base", Vector((0.0, -0.4, -1.68)), 1.1, 0.32, (0, 0, 0), mats['graphite'], col)
    turret_housing = add_cube("Ventral_Turret_Housing", Vector((0.0, -0.4, -2.02)), Vector((1.2, 1.4, 0.55)), mats['graphite'], col)
    turret_neck.parent = parent_obj
    turret_base.parent = parent_obj
    turret_housing.parent = parent_obj

    # Dual Heavy Laser / Cannon Barrels with Glowing Emitter Tips (Pointing -Y)
    for side, bx in [("L", -0.36), ("R", 0.36)]:
        barrel = add_cylinder(f"Turret_Barrel_{side}", Vector((bx, -1.5, -2.02)), 0.12, 2.2, (math.radians(95), 0, 0), mats['graphite'], col)
        tip = add_cylinder(f"Turret_Tip_{side}", Vector((bx, -2.55, -2.10)), 0.13, 0.26, (math.radians(95), 0, 0), mats['laser_glow'], col, apply_mod=False)
        barrel.parent = parent_obj
        tip.parent = parent_obj

# -------------------------------------------------------------
# 3. 4 LATERAL OUTRIGGER PODS (2 FRONT, 2 AFT)
# -------------------------------------------------------------
def build_side_pods(col, mats, parent_obj):
    pod_positions = [
        ("Pod_Front_Left", Vector((-4.4, -2.2, 0.2)), math.radians(-10)),
        ("Pod_Front_Right", Vector((4.4, -2.2, 0.2)), math.radians(10)),
        ("Pod_Rear_Left", Vector((-5.0, 2.4, 0.2)), math.radians(-15)),
        ("Pod_Rear_Right", Vector((5.0, 2.4, 0.2)), math.radians(15)),
    ]

    for name, pos, pylon_rot in pod_positions:
        px = pos.x * 0.5
        pylon = add_cube(f"{name}_Pylon", Vector((px, pos.y, pos.z)), Vector((abs(pos.x) * 0.6, 0.85, 0.3)), mats['graphite'], col)
        pylon.rotation_euler = (0, 0, pylon_rot)
        pylon.parent = parent_obj

        # Main Pod Nacelle Cylinder (Vivid Industrial Orange)
        pod_body = add_cylinder(f"{name}_Body", pos, 0.68, 4.0, (math.radians(90), 0, 0), mats['orange'], col, vertices=28)
        pod_body.parent = parent_obj

        # Dark Ribbed Radiator Cooling Fins Wrapped Around Middle
        fin_center = add_cylinder(f"{name}_Cooling_Fins", pos, 0.75, 1.7, (math.radians(90), 0, 0), mats['graphite'], col, vertices=28)
        fin_center.parent = parent_obj

        # Safety Yellow Accent Rings
        yellow_ring = add_cylinder(f"{name}_Yellow_Ring", pos + Vector((0, -1.15, 0)), 0.70, 0.38, (math.radians(90), 0, 0), mats['yellow'], col, vertices=28)
        yellow_ring.parent = parent_obj

        # Forward Intake Grille / Cone Tip
        tip_y = pos.y - 2.05
        intake_tip = add_cylinder(f"{name}_Intake", Vector((pos.x, tip_y, pos.z)), 0.55, 0.32, (math.radians(90), 0, 0), mats['graphite'], col, vertices=28)
        intake_tip.parent = parent_obj

# -------------------------------------------------------------
# 4. REAR STERN ENGINE BLOCK (POPA CON 4 MOTORES 2X2)
# Position: Rear stern facing +Y (Y = +5.4 to +7.2)
# -------------------------------------------------------------
def build_rear_engine_section(col, mats, parent_obj):
    # Heavy Stern Block Housing
    stern_box = add_cube("Stern_Engine_Housing", Vector((0.0, 5.4, 0.2)), Vector((4.6, 3.6, 3.2)), mats['graphite'], col)
    stern_box.parent = parent_obj

    # Top Armor Cover Plate (Industrial Orange)
    top_armor = add_cube("Stern_Top_Armor", Vector((0.0, 5.4, 1.86)), Vector((4.2, 3.4, 0.26)), mats['orange'], col)
    top_armor.parent = parent_obj

    # Safety Hazard Stripes on Top-Rear Edge and Side Frame Rails
    hazard_border = add_cube("Stern_Hazard_Trim", Vector((0.0, 7.18, 1.87)), Vector((4.5, 0.32, 0.28)), mats['hazard'], col)
    hazard_border.parent = parent_obj

    side_hazard_l = add_cube("Stern_Hazard_Side_L", Vector((-2.28, 5.4, -1.35)), Vector((0.16, 3.4, 0.32)), mats['hazard'], col)
    side_hazard_r = add_cube("Stern_Hazard_Side_R", Vector((2.28, 5.4, -1.35)), Vector((0.16, 3.4, 0.32)), mats['hazard'], col)
    side_hazard_l.parent = parent_obj
    side_hazard_r.parent = parent_obj

    # 4 Quad Engine Thrusters (2x2 Grid Array)
    engine_offsets = [
        ("UL", -1.4, 1.05),   # Upper-Left
        ("UR", 1.4, 1.05),    # Upper-Right
        ("DL", -1.4, -0.65),  # Down-Left
        ("DR", 1.4, -0.65),   # Down-Right
    ]

    for name, ex, ez in engine_offsets:
        ey = 7.2
        # Flared Outer Nozzle Bell
        nozzle = add_cylinder(f"Engine_Nozzle_{name}", Vector((ex, ey, ez)), 0.75, 1.5, (math.radians(90), 0, 0), mats['graphite'], col, vertices=24)
        nozzle.parent = parent_obj

        # Outer Heat Sink Ribs around Nozzle Bell
        rib = add_cylinder(f"Engine_Rib_{name}", Vector((ex, ey - 0.2, ez)), 0.80, 0.32, (math.radians(90), 0, 0), mats['orange'], col, vertices=24)
        rib.parent = parent_obj

        # Inner Glowing Amber/Yellow Emissive Core (#FFEE66, Strength 12.0)
        glow_core = add_cylinder(f"Engine_Glow_{name}", Vector((ex, ey + 0.45, ez)), 0.62, 0.35, (math.radians(90), 0, 0), mats['glow'], col, vertices=24, apply_mod=False)
        glow_core.parent = parent_obj

def build_industrial_spaceship(col, mats):
    ship_root = bpy.data.objects.new("Industrial_Spaceship", None)
    col.objects.link(ship_root)

    print("Building Octagonal Cockpit & Loader Scoop...")
    build_octagonal_cockpit(col, mats, ship_root)

    print("Building Central Reticular Spine Chassis & Ventral Turret...")
    build_central_reticular_spine(col, mats, ship_root)

    print("Building 4 Lateral Outrigger Pods...")
    build_side_pods(col, mats, ship_root)

    print("Building Rear 2x2 Engine Matrix & Hazard Markings...")
    build_rear_engine_section(col, mats, ship_root)

    return ship_root

# -------------------------------------------------------------
# LIGHTING, CAMERA, WORLD & COMPOSITOR
# -------------------------------------------------------------
def setup_world_and_lighting(col):
    # World Background Environment (Dark Slate Gray for clean PBR visibility)
    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("Studio_World")
        bpy.context.scene.world = world
    
    # 1. Key Light (High Intensity Warm Sunlight from Front-Right-Top)
    key_light_data = bpy.data.lights.new(name="Key_Light", type='SUN')
    key_light_data.energy = 5.0
    key_light_data.color = (1.0, 0.94, 0.88)
    key_light_obj = bpy.data.objects.new(name="Key_Light", object_data=key_light_data)
    key_light_obj.location = Vector((18.0, -22.0, 20.0))
    key_light_obj.rotation_euler = (math.radians(45), math.radians(22), math.radians(-35))
    col.objects.link(key_light_obj)
    
    # 2. Fill Light (Cool Soft Blue from Front-Left)
    fill_light_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_light_data.energy = 2800
    fill_light_data.size = 14.0
    fill_light_data.color = (0.65, 0.80, 1.0)
    fill_light_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_light_data)
    fill_light_obj.location = Vector((-16.0, -18.0, 10.0))
    fill_light_obj.rotation_euler = (math.radians(45), math.radians(-30), math.radians(45))
    col.objects.link(fill_light_obj)
    
    # 3. Ventral Upward Light (Dedicated light illuminating belly, loader scoop, teeth, and ventral turret)
    ventral_light_data = bpy.data.lights.new(name="Ventral_Light", type='AREA')
    ventral_light_data.energy = 3200
    ventral_light_data.size = 15.0
    ventral_light_data.color = (0.90, 0.95, 1.0)
    ventral_light_obj = bpy.data.objects.new(name="Ventral_Light", object_data=ventral_light_data)
    ventral_light_obj.location = Vector((6.0, -12.0, -10.0))
    ventral_light_obj.rotation_euler = (math.radians(130), math.radians(15), math.radians(-30))
    col.objects.link(ventral_light_obj)

    # 4. Kicker / Rim Light (High Intensity Backlight highlighting rear & engines)
    rim_light_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_light_data.energy = 3800
    rim_light_data.size = 10.0
    rim_light_data.color = (1.0, 0.95, 0.90)
    rim_light_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_light_data)
    rim_light_obj.location = Vector((-12.0, 18.0, 12.0))
    rim_light_obj.rotation_euler = (math.radians(-45), math.radians(20), math.radians(150))
    col.objects.link(rim_light_obj)

def setup_camera(col):
    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 55
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)
    
    # Studio Camera location at specified coordinates (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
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
        glare.inputs['Threshold'].default_value = 0.65
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.6
        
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
    print("=== Building Industrial Spaceship (Asset 09 - AAA Final Version) ===")
    col = clean_scene()
    mats = create_materials()
    ship = build_industrial_spaceship(col, mats)
    setup_world_and_lighting(col)
    setup_camera(col)
    
    preview_path = r"E:\naves mmo\blender\industrial_spaceship_preview.png"
    glb_path = r"E:\naves mmo\client\assets\industrial_spaceship.glb"
    
    render_preview(preview_path)
    export_glb(glb_path)
    print("=== Industrial Spaceship generation finished successfully! ===")

if __name__ == "__main__":
    main()
