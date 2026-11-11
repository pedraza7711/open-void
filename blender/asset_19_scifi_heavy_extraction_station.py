import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

# -------------------------------------------------------------
# COLOR CONVERSION & UTILITIES
# -------------------------------------------------------------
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
    if not obj or obj.type != 'MESH':
        return
    try:
        bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        bevel_mod.width = width
        bevel_mod.segments = segments
        bevel_mod.limit_method = 'ANGLE'
        bevel_mod.angle_limit = math.radians(30)
        bevel_mod.harden_normals = True
        
        wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn_mod.keep_sharp = True
    except Exception as e:
        print(f"Warning: Could not apply modifiers to {obj.name}: {e}")

def set_bsdf_input(bsdf, name_primary, name_fallback, value):
    if name_primary in bsdf.inputs:
        bsdf.inputs[name_primary].default_value = value
    elif name_fallback in bsdf.inputs:
        bsdf.inputs[name_fallback].default_value = value

# -------------------------------------------------------------
# PRIMITIVE HELPER CREATORS
# -------------------------------------------------------------
def create_box(name, location, scale, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_sphere(name, location, radius, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=location, segments=32, ring_count=16)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_cone(name, location, radius1, radius2, depth, vertices=32, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

# -------------------------------------------------------------
# MATERIAL CREATION
# -------------------------------------------------------------
def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35):
    base_color = srgb_to_linear(base_color_hex)
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', base_color)
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', metallic)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', roughness)
    
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    tex_noise.inputs['Scale'].default_value = 80.0
    tex_noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.05
    bump.inputs['Distance'].default_value = 0.015
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    output.location = (400, 0)
    bsdf.location = (0, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    mapping.inputs['Scale'].default_value = Vector((8.0, 8.0, 8.0))
    
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 8.0
    
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#F1C40F") # Industrial Yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#111111") # Dark Charcoal
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.2)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.4)
    return mat

def create_helipad_deck_material(name="Mat_HelipadDeck"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    
    base_color = srgb_to_linear("#23272A")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', base_color)
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.75)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.3)
    
    # Simple procedural noise for grip surface
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.inputs['Scale'].default_value = 120.0
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.08
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat

def create_force_field_material(name="Mat_ForceFieldDome"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    mat.blend_method = 'BLEND' if hasattr(mat, 'blend_method') else 'BLEND'
    
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    output.location = (500, 0)
    bsdf.location = (100, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    # Colors: Violet #8A2BE2 & Cyan #00F0FF
    violet = srgb_to_linear("#8A2BE2")
    cyan = srgb_to_linear("#00F0FF")
    
    fresnel = nodes.new('ShaderNodeFresnel')
    fresnel.location = (-400, 100)
    fresnel.inputs['IOR'].default_value = 1.25
    
    mix_rgb = nodes.new('ShaderNodeMix')
    mix_rgb.data_type = 'RGBA'
    mix_rgb.location = (-150, 100)
    mix_rgb.inputs[6].default_value = violet # Color1
    mix_rgb.inputs[7].default_value = cyan   # Color2
    links.new(fresnel.outputs['Factor'], mix_rgb.inputs[0]) # Factor
    
    links.new(mix_rgb.outputs[2], bsdf.inputs['Base Color'])
    
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.05)
    set_bsdf_input(bsdf, 'IOR', 'IOR', 1.25)
    set_bsdf_input(bsdf, 'Transmission Weight', 'Transmission', 0.82)
    set_bsdf_input(bsdf, 'Alpha', 'Alpha', 0.18)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', cyan)
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 2.5)
    return mat

def create_materials():
    mats = {}
    
    # 1. Industrial Orange (#D8541D)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#D8541D", metallic=0.25, roughness=0.35)
    mats['orange'] = mat_orange

    # 2. Graphite Chassis (#23272A)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#23272A", metallic=0.8, roughness=0.25)
    mats['graphite'] = mat_graphite

    # 3. Cyan Laser Beam Emissive (#00F0FF, Strength 15.0)
    mat_laser_cyan = bpy.data.materials.new(name="Mat_LaserCyanEmit")
    mat_laser_cyan.use_nodes = True
    nodes = mat_laser_cyan.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    cyan = srgb_to_linear("#00F0FF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', cyan)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', cyan)
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 15.0)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.1)
    mats['laser_cyan'] = mat_laser_cyan

    # 4. Cyan Optics & Light Emissive (#00F0FF, Strength 8.0)
    mat_optics_cyan = bpy.data.materials.new(name="Mat_CyanOpticsEmit")
    mat_optics_cyan.use_nodes = True
    nodes = mat_optics_cyan.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', cyan)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', cyan)
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 8.0)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.1)
    mats['optics_cyan'] = mat_optics_cyan

    # 5. Hazard Stripes (#F1C40F / #111111)
    mats['hazard'] = create_hazard_stripe_material()

    # 6. Helipad Deck (#23272A)
    mats['helipad_deck'] = create_helipad_deck_material()

    # 7. White "H" Marking (#FFFFFF)
    mat_white_h = bpy.data.materials.new(name="Mat_WhiteH")
    mat_white_h.use_nodes = True
    nodes = mat_white_h.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#FFFFFF"))
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.4)
    mats['white_h'] = mat_white_h

    # 8. Force Field Dome (Violet/Cyan Translucent)
    mats['force_field'] = create_force_field_material()

    # 9. White Frost / Escarcha (#EAEFF2)
    mat_frost = bpy.data.materials.new(name="Mat_WhiteFrost")
    mat_frost.use_nodes = True
    nodes = mat_frost.node_tree.nodes
    links = mat_frost.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#EAEFF2", metallic=0.05, roughness=0.85)
    mats['frost'] = mat_frost

    # 10. Chrome Steel (#D0D5DD)
    mat_chrome = bpy.data.materials.new(name="Mat_ChromeSteel")
    mat_chrome.use_nodes = True
    nodes = mat_chrome.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#D0D5DD"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.95)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.12)
    mats['chrome'] = mat_chrome

    # 11. Dark Steel Mud Conduits (#1A1C1E)
    mat_conduit = bpy.data.materials.new(name="Mat_MudConduit")
    mat_conduit.use_nodes = True
    nodes = mat_conduit.node_tree.nodes
    links = mat_conduit.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#1A1C1E", metallic=0.6, roughness=0.45)
    mats['conduit'] = mat_conduit

    return mats

# -------------------------------------------------------------
# MODELING BUILDING FUNCTIONS
# -------------------------------------------------------------

def build_octagonal_core(mats, collection):
    """Builds the main heavy octagonal bunker core and undercarriage."""
    print("Building Octagonal Heavy Bunker Core...")
    
    # 1. Main Octagonal Core Body (Radius 6.5m, Height 4.0m, Z center 3.2m)
    core = create_cylinder("Octagonal_Core_Main", (0, 0, 3.2), radius=6.5, depth=4.0, vertices=8, mat=mats['orange'], collection=collection)
    apply_bevel_and_weighted_normals(core, width=0.05, segments=3)
    
    # 2. Undercarriage Skirt (Graphite steel chassis underneath)
    under = create_cone("Octagonal_Undercarriage", (0, 0, 1.0), radius1=5.2, radius2=6.5, depth=1.8, vertices=8, mat=mats['graphite'], collection=collection)
    apply_bevel_and_weighted_normals(under, width=0.04, segments=3)

    # 3. Upper Deck Armor Lid (Radius 6.7m, Height 0.6m, Z center 5.4m)
    deck_lid = create_cylinder("Octagonal_Core_Lid", (0, 0, 5.4), radius=6.7, depth=0.6, vertices=8, mat=mats['graphite'], collection=collection)
    apply_bevel_and_weighted_normals(deck_lid, width=0.04, segments=3)

    # 4. Vertices Structural Pillars (8 vertical corner columns on the octagonal vertices)
    for i in range(8):
        angle = i * (math.pi / 4.0) + (math.pi / 8.0) # Offset to line up with vertices
        px = 6.4 * math.cos(angle)
        py = 6.4 * math.sin(angle)
        pillar = create_box(f"Core_Pillar_{i+1}", (px, py, 3.2), (0.6, 0.6, 4.2), rotation=(0, 0, angle), mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(pillar, width=0.03, segments=3)

    # 5. Wall Armor Inset Panels (8 side armor plates on the facets)
    for i in range(8):
        angle = i * (math.pi / 4.0)
        px = 6.1 * math.cos(angle)
        py = 6.1 * math.sin(angle)
        panel = create_box(f"Wall_Armor_Panel_{i+1}", (px, py, 3.2), (3.8, 0.3, 2.8), rotation=(0, 0, angle + math.pi/2), mat=mats['orange'], collection=collection)
        apply_bevel_and_weighted_normals(panel, width=0.03, segments=3)
        
        # Add vent louvers on 4 sides
        if i % 2 == 0:
            for v in range(3):
                vz = 2.4 + v * 0.7
                vent = create_box(f"Vent_Grille_{i+1}_{v}", (px * 0.98, py * 0.98, vz), (2.4, 0.4, 0.15), rotation=(math.radians(15), 0, angle + math.pi/2), mat=mats['graphite'], collection=collection)

    # 6. Roof Bastion Platforms (for turrets and drill tower mounts)
    bastion_l = create_box("Bastion_Mount_Left", (-4.2, 3.0, 5.6), (2.2, 2.2, 0.4), mat=mats['graphite'], collection=collection)
    bastion_r = create_box("Bastion_Mount_Right", (4.2, 3.0, 5.6), (2.2, 2.2, 0.4), mat=mats['graphite'], collection=collection)
    apply_bevel_and_weighted_normals(bastion_l, width=0.03, segments=3)
    apply_bevel_and_weighted_normals(bastion_r, width=0.03, segments=3)

def build_hydraulic_legs(mats, collection):
    """Builds 8 articulated hydraulic landing legs with rectangular footpads and frost build-up."""
    print("Building 8 Articulated Hydraulic Legs...")
    
    for i in range(8):
        angle = i * (math.pi / 4.0) # 0, 45, 90, 135, 180, 225, 270, 315 degrees
        rad_base = 6.2
        rad_foot = 10.5
        
        # Hip joint position on bunker chassis
        hx = rad_base * math.cos(angle)
        hy = rad_base * math.sin(angle)
        hz = 2.0
        
        # Footpad center on ground
        fx = rad_foot * math.cos(angle)
        fy = rad_foot * math.sin(angle)
        fz = 0.2 # Ground level zapata thickness center
        
        # 1. Hip Joint Pivot Bracket
        bracket = create_box(f"Leg_{i+1}_HipBracket", (hx, hy, hz), (0.9, 0.9, 0.8), rotation=(0, 0, angle), mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(bracket, width=0.03, segments=3)

        # 2. Main Upper Diagonal Strut (Angled down towards knee)
        kx = (hx + fx) * 0.55
        ky = (hy + fy) * 0.55
        kz = 1.3
        
        dir_vec = Vector((kx - hx, ky - hy, kz - hz))
        length = dir_vec.length
        rot_euler = dir_vec.to_track_quat('Z', 'Y').to_euler()
        
        upper_strut = create_cylinder(f"Leg_{i+1}_UpperStrut", ((hx+kx)/2, (hy+ky)/2, (hz+kz)/2), radius=0.28, depth=length, rotation=rot_euler, mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(upper_strut, width=0.02, segments=3)

        # 3. Hydraulic Piston Cylinder (Chrome interior piston rod)
        piston_rod = create_cylinder(f"Leg_{i+1}_PistonRod", ((hx+kx)/2, (hy+ky)/2, (hz+kz)/2), radius=0.15, depth=length * 1.05, rotation=rot_euler, mat=mats['chrome'], collection=collection)

        # 4. Knee Joint Knuckle
        knee = create_sphere(f"Leg_{i+1}_KneeJoint", (kx, ky, kz), radius=0.45, mat=mats['graphite'], collection=collection)

        # 5. Lower Leg Shin Strut (From knee down to foot)
        dir_shin = Vector((fx - kx, fy - ky, fz - kz))
        len_shin = dir_shin.length
        rot_shin = dir_shin.to_track_quat('Z', 'Y').to_euler()
        
        shin_strut = create_cylinder(f"Leg_{i+1}_ShinStrut", ((kx+fx)/2, (ky+fy)/2, (kz+fz)/2), radius=0.25, depth=len_shin, rotation=rot_shin, mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(shin_strut, width=0.02, segments=3)

        # 6. Rectangular Footpad / Zapata Rectangular (Oriented radially along the leg angle)
        # Size: 2.2m radial length x 1.4m width x 0.4m height
        footpad = create_box(f"Leg_{i+1}_Footpad", (fx, fy, fz), (2.2, 1.4, 0.4), rotation=(0, 0, angle), mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(footpad, width=0.04, segments=3)
        
        # Ground cleats under footpad
        cleat1 = create_box(f"Leg_{i+1}_Cleat1", (fx + 0.6 * math.cos(angle), fy + 0.6 * math.sin(angle), 0.02), (0.4, 1.2, 0.1), rotation=(0, 0, angle), mat=mats['chrome'], collection=collection)
        cleat2 = create_box(f"Leg_{i+1}_Cleat2", (fx - 0.6 * math.cos(angle), fy - 0.6 * math.sin(angle), 0.02), (0.4, 1.2, 0.1), rotation=(0, 0, angle), mat=mats['chrome'], collection=collection)

        # 7. Frost Accumulation Layer on Footpad (#EAEFF2)
        frost_cap = create_box(f"Leg_{i+1}_FrostCap", (fx, fy, fz + 0.22), (2.24, 1.44, 0.08), rotation=(0, 0, angle), mat=mats['frost'], collection=collection)
        apply_bevel_and_weighted_normals(frost_cap, width=0.02, segments=3)

def build_laser_drill_towers(mats, collection):
    """Builds 2 14-meter lattice laser drill towers inclined at 15° with interior emissive cyan laser beam and mud conduits."""
    print("Building 2 Lattice Laser Drill Towers...")
    
    tower_positions = [
        ("Left", -4.5, 3.2, 5.7),
        ("Right", 4.5, 3.2, 5.7)
    ]
    
    for side, tx, ty, tz in tower_positions:
        # Tilt angle 15° forward/outward
        tilt_x = math.radians(-15) if side == "Left" else math.radians(-15) # Tilted along Y/X
        tilt_y = math.radians(-10) if side == "Left" else math.radians(10)
        rot_tower = (tilt_x, tilt_y, 0)
        
        # Base Turret Swivel Mount
        base_mount = create_cylinder(f"DrillTower_{side}_Base", (tx, ty, tz), radius=1.3, depth=0.6, mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(base_mount, width=0.03, segments=3)

        # Tower height: 14.0m
        tower_height = 14.0
        center_z = tz + (tower_height / 2.0)
        
        # 1. 4 Corner Lattice Vertical Girders (Steel frame)
        base_w = 1.6
        top_w = 1.0
        sections = 7
        
        for c in range(4):
            # corner offsets
            cx_sign = -1 if c in [0, 3] else 1
            cy_sign = -1 if c in [0, 1] else 1
            
            # Create tapered corner bar using a thin box
            cb_x = tx + cx_sign * (base_w * 0.45)
            cb_y = ty + cy_sign * (base_w * 0.45)
            
            girder = create_box(f"Tower_{side}_CornerGirder_{c+1}", (cb_x, cb_y, center_z), (0.2, 0.2, tower_height), rotation=rot_tower, mat=mats['orange'] if c % 2 == 0 else mats['graphite'], collection=collection)
            apply_bevel_and_weighted_normals(girder, width=0.02, segments=3)

        # 2. Reticular Lattice Cross-Bracing (X-Truss girders along tower height)
        for s in range(sections):
            sz = tz + 0.8 + s * (tower_height / sections)
            
            # Horizontal square frame collars at s-levels
            collar = create_box(f"Tower_{side}_Collar_{s+1}", (tx, ty, sz), (base_w * 0.9, base_w * 0.9, 0.18), rotation=rot_tower, mat=mats['graphite'], collection=collection)
            apply_bevel_and_weighted_normals(collar, width=0.02, segments=3)

            # Diagonal X-Braces on outer faces
            x_angle1 = math.radians(35)
            x_angle2 = math.radians(-35)
            
            brace1 = create_box(f"Tower_{side}_XBraceA_{s+1}", (tx, ty + base_w*0.45, sz + 0.8), (base_w * 0.95, 0.08, 0.08), rotation=(x_angle1, 0, 0), mat=mats['graphite'], collection=collection)
            brace2 = create_box(f"Tower_{side}_XBraceB_{s+1}", (tx, ty + base_w*0.45, sz + 0.8), (base_w * 0.95, 0.08, 0.08), rotation=(x_angle2, 0, 0), mat=mats['graphite'], collection=collection)

        # 3. Interior Emissive Cyan Laser Beam (#00F0FF, Strength 15.0)
        laser_beam = create_cylinder(f"LaserBeam_{side}", (tx, ty, center_z), radius=0.32, depth=tower_height * 0.96, rotation=rot_tower, mat=mats['laser_cyan'], collection=collection)

        # 4. Laser Focusing Rings & Energy Coils (5 chrome rings along the core)
        for r in range(5):
            rz = tz + 1.5 + r * 2.5
            ring = create_cylinder(f"LaserRing_{side}_{r+1}", (tx, ty, rz), radius=0.6, depth=0.35, vertices=16, rotation=rot_tower, mat=mats['chrome'], collection=collection)
            apply_bevel_and_weighted_normals(ring, width=0.02, segments=3)

        # 5. Top Emitter Lens Housing
        top_z = tz + tower_height
        top_lens = create_cone(f"LaserEmitterHead_{side}", (tx, ty, top_z), radius1=0.8, radius2=0.3, depth=1.0, rotation=rot_tower, mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(top_lens, width=0.03, segments=3)

        # 6. Mud & Slurry Conduits (Conductos de lodo)
        # Heavy ribbed pipes curving from tower base to deck slurry pumps
        mud_pipe1 = create_cylinder(f"MudConduit_{side}_1", (tx - 0.9, ty - 0.5, tz + 2.5), radius=0.18, depth=5.5, rotation=(math.radians(20), math.radians(-15), 0), mat=mats['conduit'], collection=collection)
        mud_pipe2 = create_cylinder(f"MudConduit_{side}_2", (tx + 0.9, ty - 0.5, tz + 2.5), radius=0.18, depth=5.5, rotation=(math.radians(20), math.radians(15), 0), mat=mats['conduit'], collection=collection)
        apply_bevel_and_weighted_normals(mud_pipe1, width=0.02, segments=3)
        apply_bevel_and_weighted_normals(mud_pipe2, width=0.02, segments=3)

        # Slurry Pump Housing on Deck
        pump = create_box(f"SlurryPump_{side}", (tx, ty - 1.5, tz + 0.4), (1.4, 1.4, 0.8), mat=mats['orange'], collection=collection)
        apply_bevel_and_weighted_normals(pump, width=0.03, segments=3)

def build_cantilevered_helipad(mats, collection):
    """Builds elevated octagonal cantilevered landing pad at the stern with hazard borders and white 'H'."""
    print("Building Cantilevered Octagonal Helipad...")
    
    # Helipad position: Stern / Aft (Y = -8.5m, Z = 5.2m)
    hx, hy, hz = 0.0, -9.2, 5.2
    pad_radius = 4.8
    
    # 1. Cantilever Structural Support Truss (Heavy diagonal I-beams extending from rear core wall)
    truss1 = create_box("Helipad_SupportTruss_L", (-2.5, -6.0, 3.6), (0.4, 5.0, 0.5), rotation=(math.radians(25), 0, math.radians(-10)), mat=mats['graphite'], collection=collection)
    truss2 = create_box("Helipad_SupportTruss_R", (2.5, -6.0, 3.6), (0.4, 5.0, 0.5), rotation=(math.radians(25), 0, math.radians(10)), mat=mats['graphite'], collection=collection)
    truss_center = create_box("Helipad_SupportTruss_C", (0.0, -6.2, 3.8), (0.6, 5.2, 0.5), rotation=(math.radians(22), 0, 0), mat=mats['graphite'], collection=collection)
    
    apply_bevel_and_weighted_normals(truss1, width=0.03, segments=3)
    apply_bevel_and_weighted_normals(truss2, width=0.03, segments=3)
    apply_bevel_and_weighted_normals(truss_center, width=0.03, segments=3)

    # 2. Main Octagonal Landing Platform Deck (Radius 4.8m, Thickness 0.4m)
    pad_base = create_cylinder("Helipad_Octagonal_Pad", (hx, hy, hz), radius=pad_radius, depth=0.4, vertices=8, mat=mats['helipad_deck'], collection=collection)
    apply_bevel_and_weighted_normals(pad_base, width=0.04, segments=3)

    # 3. Outer Hazard Border Ring (#F1C40F / #111111)
    border_ring = create_cylinder("Helipad_Hazard_Border", (hx, hy, hz + 0.02), radius=pad_radius, depth=0.38, vertices=8, mat=mats['hazard'], collection=collection)
    border_ring.scale = (1.02, 1.02, 1.01)

    # Inset center pad (so hazard stripes are only around the rim)
    inner_pad = create_cylinder("Helipad_Inner_Surface", (hx, hy, hz + 0.04), radius=3.8, depth=0.4, vertices=8, mat=mats['helipad_deck'], collection=collection)

    # 4. White "H" Landing Marking (Geometry constructed H)
    # H consists of 2 vertical bars and 1 horizontal crossbar
    h_bar1 = create_box("Helipad_Marking_H1", (hx - 1.2, hy, hz + 0.25), (0.45, 2.6, 0.02), mat=mats['white_h'], collection=collection)
    h_bar2 = create_box("Helipad_Marking_H2", (hx + 1.2, hy, hz + 0.25), (0.45, 2.6, 0.02), mat=mats['white_h'], collection=collection)
    h_cross = create_box("Helipad_Marking_HCross", (hx, hy, hz + 0.25), (2.0, 0.45, 0.02), mat=mats['white_h'], collection=collection)

    # Landing Ring Circle around H
    h_ring = create_cylinder("Helipad_Marking_Ring", (hx, hy, hz + 0.24), radius=2.6, depth=0.015, vertices=32, mat=mats['white_h'], collection=collection)
    h_ring_inner = create_cylinder("Helipad_Marking_Ring_Cut", (hx, hy, hz + 0.245), radius=2.3, depth=0.02, vertices=32, mat=mats['helipad_deck'], collection=collection)

    # 5. Perimeter Navigation Lights (8 Cyan emissive lights around octagonal pad rim)
    for i in range(8):
        angle = i * (math.pi / 4.0)
        lx = hx + (pad_radius * 0.95) * math.cos(angle)
        ly = hy + (pad_radius * 0.95) * math.sin(angle)
        nav_light = create_cylinder(f"Helipad_NavLight_{i+1}", (lx, ly, hz + 0.22), radius=0.18, depth=0.1, mat=mats['optics_cyan'], collection=collection)

def build_roof_defensive_turrets(mats, collection):
    """Builds 2 dual kinetic/plasma defensive turrets on roof bastions with cyan optics."""
    print("Building 2 Roof Defensive Turrets...")
    
    turret_positions = [
        ("Left", -3.2, -1.8, 5.8),
        ("Right", 3.2, -1.8, 5.8)
    ]
    
    for side, tx, ty, tz in turret_positions:
        # Swivel Ring Base
        swivel = create_cylinder(f"Turret_{side}_SwivelBase", (tx, ty, tz + 0.15), radius=1.2, depth=0.3, vertices=16, mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(swivel, width=0.02, segments=3)

        # Armored Housing Box (angled armor)
        housing = create_box(f"Turret_{side}_Housing", (tx, ty, tz + 0.65), (1.6, 1.8, 0.7), rotation=(math.radians(-5), 0, 0), mat=mats['orange'], collection=collection)
        apply_bevel_and_weighted_normals(housing, width=0.03, segments=3)

        # Top Armor Crest
        crest = create_box(f"Turret_{side}_Crest", (tx, ty - 0.1, tz + 1.05), (1.2, 1.4, 0.2), mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(crest, width=0.02, segments=3)

        # Dual Cannon Barrels (Kinetic/Plasma barrels extending forward)
        barrel_y = ty + 1.6
        barrel_z = tz + 0.65
        
        b1 = create_cylinder(f"Turret_{side}_Barrel1", (tx - 0.45, barrel_y, barrel_z), radius=0.12, depth=2.4, rotation=(math.radians(90), 0, 0), mat=mats['graphite'], collection=collection)
        b2 = create_cylinder(f"Turret_{side}_Barrel2", (tx + 0.45, barrel_y, barrel_z), radius=0.12, depth=2.4, rotation=(math.radians(90), 0, 0), mat=mats['graphite'], collection=collection)
        apply_bevel_and_weighted_normals(b1, width=0.015, segments=3)
        apply_bevel_and_weighted_normals(b2, width=0.015, segments=3)

        # Muzzle Brakes
        mb1 = create_cylinder(f"Turret_{side}_Muzzle1", (tx - 0.45, ty + 2.7, barrel_z), radius=0.16, depth=0.4, rotation=(math.radians(90), 0, 0), mat=mats['chrome'], collection=collection)
        mb2 = create_cylinder(f"Turret_{side}_Muzzle2", (tx + 0.45, ty + 2.7, barrel_z), radius=0.16, depth=0.4, rotation=(math.radians(90), 0, 0), mat=mats['chrome'], collection=collection)

        # Cyan Optics Targeting Sensor Lens (#00F0FF)
        lens = create_cylinder(f"Turret_{side}_OpticsLens", (tx, ty + 0.9, tz + 0.9), radius=0.22, depth=0.15, rotation=(math.radians(90), 0, 0), mat=mats['optics_cyan'], collection=collection)

def build_force_field_dome(mats, collection):
    """Builds translucent force field dome covering the station."""
    print("Building Translucent Force Field Dome...")
    
    # Sphere radius 11.5m centered at (0, 0, 4.0)
    dome = create_sphere("ForceField_Dome", (0.0, 0.0, 4.2), radius=11.8, mat=mats['force_field'], collection=collection)
    
    # Flatten/scale slightly for aerodynamic bubble shape
    dome.scale = (1.05, 1.15, 0.9)

def setup_lighting(collection):
    """Sets up studio lighting key, fill, rim, and ground bounce."""
    print("Setting up Key, Fill, Rim & Ground Lights...")
    
    # 1. Main Sun Key Light
    key_light_data = bpy.data.lights.new(name="Sun_Key_Light", type='SUN')
    key_light_data.energy = 4.5
    key_light_data.color = (1.0, 0.95, 0.88) # Warm sun light
    key_light_obj = bpy.data.objects.new("Sun_Key_Light", key_light_data)
    key_light_obj.rotation_euler = (math.radians(45), math.radians(25), math.radians(-35))
    collection.objects.link(key_light_obj)

    # 2. Cool Cyan Fill Light
    fill_light_data = bpy.data.lights.new(name="Fill_Cyan_Light", type='POINT')
    fill_light_data.energy = 1200.0
    fill_light_data.color = (0.0, 0.75, 1.0) # Cool cyan soft fill
    fill_light_obj = bpy.data.objects.new("Fill_Cyan_Light", fill_light_data)
    fill_light_obj.location = (-18.0, 15.0, 12.0)
    collection.objects.link(fill_light_obj)

    # 3. Rim Light (High back highlight)
    rim_light_data = bpy.data.lights.new(name="Rim_High_Light", type='POINT')
    rim_light_data.energy = 2500.0
    rim_light_data.color = (0.8, 0.9, 1.0) # Crisp white rim
    rim_light_obj = bpy.data.objects.new("Rim_High_Light", rim_light_data)
    rim_light_obj.location = (0.0, 22.0, 20.0)
    collection.objects.link(rim_light_obj)

    # 4. Under-Glow Ground Light
    under_light_data = bpy.data.lights.new(name="Under_Ground_Light", type='POINT')
    under_light_data.energy = 800.0
    under_light_data.color = (0.0, 0.9, 1.0) # Cyan ground underglow
    under_light_obj = bpy.data.objects.new("Under_Ground_Light", under_light_data)
    under_light_obj.location = (0.0, 0.0, 0.5)
    collection.objects.link(under_light_obj)

def setup_camera(collection):
    """Sets up camera 3/4 isometric at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)."""
    print("Setting up Isometric 3/4 Camera...")
    
    cam_data = bpy.data.cameras.new(name="Camera_Isometric")
    cam_obj = bpy.data.objects.new("Camera_Isometric", cam_data)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    
    # Point camera at target (0.0, 0.0, 1.0)
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    cam_data.lens = 45 # Lens focal length for isometric feel
    
    collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj

def configure_render():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    
    cycles = scene.cycles
    cycles.samples = 128
    cycles.use_denoising = True
    
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

def main():
    print("=== Starting Asset 19: Sci-Fi Heavy Extraction Station Building ===")
    col = clean_scene()
    mats = create_materials()
    
    # Build model components according to AAA specs
    build_octagonal_core(mats, col)
    build_hydraulic_legs(mats, col)
    build_laser_drill_towers(mats, col)
    build_cantilevered_helipad(mats, col)
    build_roof_defensive_turrets(mats, col)
    build_force_field_dome(mats, col)
    
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    # Target output paths
    preview_path = r"E:\naves mmo\blender\scifi_heavy_extraction_station_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_heavy_extraction_station.glb"

    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

    # 1. Render Preview PNG
    bpy.context.scene.render.filepath = preview_path
    print(f"Rendering studio preview image to: {preview_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    # 2. Export GLB Model
    print(f"Exporting GLB model to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_apply=True
    )
    print("GLB export complete!")
    print("=== Asset 19 successfully created and exported! ===")

if __name__ == '__main__':
    main()
