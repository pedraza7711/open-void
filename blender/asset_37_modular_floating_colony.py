import bpy
import math
import os
import bmesh
import mathutils

def hex_to_linear(hex_str, alpha=1.0):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    
    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    
    return (to_lin(r), to_lin(g), to_lin(b), alpha)

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        scene.collection.children.link(coll)

def create_pbr_material(name, color, metallic=0.1, roughness=0.35, noise_scale=25.0, bump_strength=0.12):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    noise = nodes.new(type='ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = noise_scale
    noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new(type='ShaderNodeBump')
    bump.inputs['Distance'].default_value = 0.005
    bump.inputs['Strength'].default_value = bump_strength
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    return mat

def create_glass_material(name, color, transmission=0.85, roughness=0.08, emission_color=None, emission_strength=2.0):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    nodes.clear()
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = color
    bsdf.inputs['Metallic'].default_value = 0.1
    bsdf.inputs['Roughness'].default_value = roughness
    if 'Transmission Weight' in bsdf.inputs:
        bsdf.inputs['Transmission Weight'].default_value = transmission
    elif 'Transmission' in bsdf.inputs:
        bsdf.inputs['Transmission'].default_value = transmission
        
    if emission_color and emission_strength > 0:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength
            
    output = nodes.new(type='ShaderNodeOutputMaterial')
    mat.node_tree.links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def create_emissive_material(name, color, strength=15.0):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    nodes.clear()
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = color
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = color
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = strength
        
    output = nodes.new(type='ShaderNodeOutputMaterial')
    mat.node_tree.links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def create_hazard_stripe_material(name="Mat_HazardStripe"):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45.0)
    mapping.inputs['Scale'].default_value[0] = 6.0
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    
    color_ramp = nodes.new(type='ShaderNodeValToRGB')
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    color_ramp.color_ramp.elements[0].position = 0.5
    color_ramp.color_ramp.elements[0].color = hex_to_linear("111111")
    color_ramp.color_ramp.elements[1].position = 0.5
    color_ramp.color_ramp.elements[1].color = hex_to_linear("F3B319")
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.inputs['Roughness'].default_value = 0.35
    bsdf.inputs['Metallic'].default_value = 0.2
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    return mat

def add_bevel_and_normals(obj, width=0.04, segments=3):
    bpy.context.view_layer.objects.active = obj
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    if hasattr(bevel, "harden_normals"):
        bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    if hasattr(wn, "keep_sharp"):
        wn.keep_sharp = True

def build_colony():
    reset_scene()
    collection = bpy.data.collections.get("Collection")
    
    # -------------------------------------------------------------
    # MATERIALS SETUP
    # -------------------------------------------------------------
    # 1. Industrial Orange (#E6621B)
    mat_orange = create_pbr_material("Mat_Orange", hex_to_linear("E6621B"), metallic=0.15, roughness=0.35, bump_strength=0.10)
    # 2. Charcoal Steel (#3B4148)
    mat_charcoal = create_pbr_material("Mat_CharcoalSteel", hex_to_linear("3B4148"), metallic=0.85, roughness=0.30, bump_strength=0.15)
    # 3. Tungsten Metal (#1E2226)
    mat_tungsten = create_pbr_material("Mat_Tungsten", hex_to_linear("1E2226"), metallic=0.92, roughness=0.22, bump_strength=0.15)
    # 4. Safety Accent Yellow (#F3B319)
    mat_yellow = create_pbr_material("Mat_Yellow", hex_to_linear("F3B319"), metallic=0.10, roughness=0.40, bump_strength=0.08)
    # 5. Viewport Cyan Glass (#6EC3D4)
    mat_cyan_glass = create_glass_material("Mat_CyanGlass", hex_to_linear("6EC3D4"), transmission=0.85, roughness=0.06, emission_color=hex_to_linear("6EC3D4"), emission_strength=2.5)
    # 6. Incandescent Thruster Yellow (#FFF395)
    mat_emissive_yellow = create_emissive_material("Mat_EmissiveYellow", hex_to_linear("FFF395"), strength=15.0)
    # 7. Procedural Hazard Stripe
    mat_hazard = create_hazard_stripe_material("Mat_HazardStripe")
    
    # Root Object
    root = bpy.data.objects.new("ModularFloatingColony_Asset37", None)
    collection.objects.link(root)
    
    # -------------------------------------------------------------
    # 1. FRONT MAIN SPHERICAL MODULE (Bow Command Pod)
    # Location: (0, -9.0, 3.5), Radius = 4.2m
    # -------------------------------------------------------------
    main_sphere_loc = (0.0, -9.0, 3.5)
    
    bpy.ops.mesh.primitive_uv_sphere_add(segments=36, ring_count=18, radius=4.2, location=main_sphere_loc)
    sphere_main = bpy.context.active_object
    sphere_main.name = "FrontMainSphere_Hull"
    sphere_main.parent = root
    sphere_main.data.materials.append(mat_orange)
    bpy.ops.object.shade_smooth()
    
    # Equatorial Belt / Ring for Main Sphere
    bpy.ops.mesh.primitive_cylinder_add(vertices=36, radius=4.35, depth=1.4, location=main_sphere_loc)
    belt_main = bpy.context.active_object
    belt_main.name = "FrontMainSphere_EquatorialBelt"
    belt_main.parent = root
    belt_main.data.materials.append(mat_charcoal)
    add_bevel_and_normals(belt_main, width=0.03, segments=2)
    
    # Equatorial Recessed Panel Cuts on Belt
    for i in range(8):
        ang = i * (math.pi / 4.0)
        px = math.cos(ang) * 4.38
        py = -9.0 + math.sin(ang) * 4.38
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 3.5))
        cut = bpy.context.active_object
        cut.name = f"FrontMainSphere_BeltPlate_{i}"
        cut.scale = (0.3, 0.3, 1.1)
        cut.rotation_euler = (0, 0, ang)
        cut.parent = root
        cut.data.materials.append(mat_yellow)
    
    # Front Viewport Eye (Cyan Glass Lens + Hazard Bezel)
    # Positioned at front of main sphere: Y = -13.0, Z = 3.5
    eye_center = (0.0, -13.0, 3.5)
    
    # Outer Bezel Ring (Hazard material)
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.9, depth=0.4, location=(0.0, -12.9, 3.5))
    bezel_outer = bpy.context.active_object
    bezel_outer.name = "FrontEye_HazardBezel"
    bezel_outer.rotation_euler = (math.radians(90), 0, 0)
    bezel_outer.parent = root
    bezel_outer.data.materials.append(mat_hazard)
    add_bevel_and_normals(bezel_outer, width=0.04, segments=2)
    
    # Inner Bezel Frame (Charcoal Steel)
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.65, depth=0.5, location=(0.0, -13.05, 3.5))
    bezel_inner = bpy.context.active_object
    bezel_inner.name = "FrontEye_CharcoalFrame"
    bezel_inner.rotation_euler = (math.radians(90), 0, 0)
    bezel_inner.parent = root
    bezel_inner.data.materials.append(mat_charcoal)
    
    # Viewport Convex Glass Lens (Cyan Glass)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=1.5, location=(0.0, -12.8, 3.5))
    glass_lens = bpy.context.active_object
    glass_lens.name = "FrontEye_CyanGlassLens"
    glass_lens.scale = (1.0, 0.4, 1.0)
    glass_lens.parent = root
    glass_lens.data.materials.append(mat_cyan_glass)
    bpy.ops.object.shade_smooth()
    
    # Internal Optics Core (Emissive glowing ring behind lens)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.9, minor_radius=0.15, location=(0.0, -12.6, 3.5))
    optics_core = bpy.context.active_object
    optics_core.name = "FrontEye_OpticsCore"
    optics_core.rotation_euler = (math.radians(90), 0, 0)
    optics_core.parent = root
    optics_core.data.materials.append(mat_emissive_yellow)
    
    # Top Antenna Spires (3 communications antennae on top of Main Sphere)
    antenna_positions = [(0.0, -9.0, 7.8), (-0.7, -9.6, 7.5), (0.7, -9.6, 7.5)]
    for idx, (ax, ay, az) in enumerate(antenna_positions):
        height = 2.4 if idx == 0 else 1.8
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.08, depth=height, location=(ax, ay, az + height/2.0))
        spire = bpy.context.active_object
        spire.name = f"FrontSphere_Antenna_{idx}"
        spire.parent = root
        spire.data.materials.append(mat_tungsten)
        
        # Antenna Base Ring
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.25, depth=0.3, location=(ax, ay, az))
        abase = bpy.context.active_object
        abase.name = f"FrontSphere_AntennaBase_{idx}"
        abase.parent = root
        abase.data.materials.append(mat_charcoal)
        
        # Tip Nav Light
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.12, location=(ax, ay, az + height))
        tip = bpy.context.active_object
        tip.name = f"FrontSphere_AntennaTip_{idx}"
        tip.parent = root
        tip.data.materials.append(mat_cyan_glass)
        
    # Dual Forward Probe Sensors / Cannons (Lower Front)
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.15, depth=2.2, location=(side * 1.4, -13.2, 1.8))
        probe = bpy.context.active_object
        probe.name = f"FrontProbe_Barrel_{'R' if side>0 else 'L'}"
        probe.rotation_euler = (math.radians(90), 0, 0)
        probe.parent = root
        probe.data.materials.append(mat_tungsten)
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.28, depth=0.6, location=(side * 1.4, -12.4, 1.8))
        pbase = bpy.context.active_object
        pbase.name = f"FrontProbe_Mount_{'R' if side>0 else 'L'}"
        pbase.rotation_euler = (math.radians(90), 0, 0)
        pbase.parent = root
        pbase.data.materials.append(mat_charcoal)

    # -------------------------------------------------------------
    # 2. CENTRAL OCTAGONAL HUB / DISTRIBUTOR
    # Location: (0.0, 0.0, 3.5), Height = 4.2m, Radius = 3.0m
    # -------------------------------------------------------------
    hub_loc = (0.0, 0.0, 3.5)
    
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=3.2, depth=4.2, location=hub_loc)
    hub_main = bpy.context.active_object
    hub_main.name = "CentralHub_OctagonBody"
    hub_main.parent = root
    hub_main.data.materials.append(mat_charcoal)
    add_bevel_and_normals(hub_main, width=0.05, segments=3)
    
    # Hub Outer Armor Side Panels (Orange Accent Plates)
    for i in range(8):
        ang = i * (math.pi / 4.0) + (math.pi / 8.0)
        px = math.cos(ang) * 3.25
        py = math.sin(ang) * 3.25
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 3.5))
        panel = bpy.context.active_object
        panel.name = f"CentralHub_ArmorPlate_{i}"
        panel.scale = (0.1, 2.1, 3.4)
        panel.rotation_euler = (0, 0, ang + math.pi/2.0)
        panel.parent = root
        panel.data.materials.append(mat_orange)
        add_bevel_and_normals(panel, width=0.03, segments=2)

    # Central Hub Top Deck & Access Hatch
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=2.5, depth=0.4, location=(0.0, 0.0, 5.7))
    top_deck = bpy.context.active_object
    top_deck.name = "CentralHub_TopDeck"
    top_deck.parent = root
    top_deck.data.materials.append(mat_tungsten)
    
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1.4, depth=0.3, location=(0.0, 0.0, 5.95))
    deck_dome = bpy.context.active_object
    deck_dome.name = "CentralHub_DeckDome"
    deck_dome.parent = root
    deck_dome.data.materials.append(mat_charcoal)
    
    # Radial Utility Conduit Sleeves on Hub
    sleeve_directions = [
        ("Front", 0.0, -3.2, 3.5, math.radians(90), 0, 0),
        ("Rear", 0.0, 3.2, 3.5, math.radians(90), 0, 0),
        ("Port", -3.2, 0.0, 3.5, 0, math.radians(90), 0),
        ("Starboard", 3.2, 0.0, 3.5, 0, math.radians(90), 0),
    ]
    for sname, sx, sy, sz, rx, ry, rz in sleeve_directions:
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.9, depth=0.8, location=(sx, sy, sz))
        sleeve = bpy.context.active_object
        sleeve.name = f"CentralHub_Sleeve_{sname}"
        sleeve.rotation_euler = (rx, ry, rz)
        sleeve.parent = root
        sleeve.data.materials.append(mat_charcoal)
        add_bevel_and_normals(sleeve, width=0.03, segments=2)

    # -------------------------------------------------------------
    # 3. LATTICE TRUSS SPINE & CATWALK
    # Connecting Front Main Sphere (Y = -5.0) to Central Hub (Y = -2.5)
    # -------------------------------------------------------------
    # Central Utility Conduit Pipe
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.75, depth=4.2, location=(0.0, -4.75, 3.5))
    spine_pipe = bpy.context.active_object
    spine_pipe.name = "Spine_UtilityPipe"
    spine_pipe.rotation_euler = (math.radians(90), 0, 0)
    spine_pipe.parent = root
    spine_pipe.data.materials.append(mat_charcoal)
    
    # 4 Corner Longitudinal Truss Beams
    truss_corners = [(-1.1, 2.4), (1.1, 2.4), (-1.1, 4.6), (1.1, 4.6)]
    for idx, (cx, cz) in enumerate(truss_corners):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, -4.75, cz))
        beam = bpy.context.active_object
        beam.name = f"Spine_LongitudinalBeam_{idx}"
        beam.scale = (0.15, 4.0, 0.15)
        beam.parent = root
        beam.data.materials.append(mat_tungsten)
        
    # Diagonal X-Bracing Struts along spine
    for step in range(3):
        y_start = -6.5 + step * 1.3
        # Side X-braces
        for side in [-1, 1]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.06, depth=1.8, location=(side * 1.1, y_start + 0.65, 3.5))
            strut1 = bpy.context.active_object
            strut1.name = f"Spine_XBrace_SideA_{step}_{side}"
            strut1.rotation_euler = (math.radians(35), 0, 0)
            strut1.parent = root
            strut1.data.materials.append(mat_charcoal)
            
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.06, depth=1.8, location=(side * 1.1, y_start + 0.65, 3.5))
            strut2 = bpy.context.active_object
            strut2.name = f"Spine_XBrace_SideB_{step}_{side}"
            strut2.rotation_euler = (math.radians(-35), 0, 0)
            strut2.parent = root
            strut2.data.materials.append(mat_charcoal)

    # Catwalk Platform & Safety Handrails along Spine
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -4.75, 2.35))
    catwalk_deck = bpy.context.active_object
    catwalk_deck.name = "Spine_CatwalkDeck"
    catwalk_deck.scale = (1.6, 4.0, 0.08)
    catwalk_deck.parent = root
    catwalk_deck.data.materials.append(mat_yellow)
    
    # Handrails (Port & Starboard)
    for side in [-1, 1]:
        # Top Rail
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.04, depth=4.0, location=(side * 0.78, -4.75, 3.0))
        rail = bpy.context.active_object
        rail.name = f"Spine_Handrail_Top_{'R' if side>0 else 'L'}"
        rail.rotation_euler = (math.radians(90), 0, 0)
        rail.parent = root
        rail.data.materials.append(mat_charcoal)
        
        # Vertical Stanchion Posts
        for p_idx in range(5):
            py = -6.5 + p_idx * 0.9
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.03, depth=0.65, location=(side * 0.78, py, 2.68))
            post = bpy.context.active_object
            post.name = f"Spine_Handrail_Post_{p_idx}_{'R' if side>0 else 'L'}"
            post.parent = root
            post.data.materials.append(mat_charcoal)

    # -------------------------------------------------------------
    # 4. FIVE SECONDARY SPHERICAL MODULES
    # Radius = 2.2m each
    # 1: Top Hub Sphere (0, 0, 7.8)
    # 2: Port Lateral Sphere (-6.4, 0, 3.5)
    # 3: Starboard Lateral Sphere (6.4, 0, 3.5)
    # 4: Port Rear Sphere (-4.8, 7.0, 5.8)
    # 5: Starboard Rear Sphere (4.8, 7.0, 5.8)
    # -------------------------------------------------------------
    secondary_spheres_data = [
        ("TopHubSphere", 0.0, 0.0, 7.8, "Top"),
        ("PortLateralSphere", -6.4, 0.0, 3.5, "Port"),
        ("StarboardLateralSphere", 6.4, 0.0, 3.5, "Starboard"),
        ("PortRearSphere", -4.8, 7.0, 5.8, "PortRear"),
        ("StarboardRearSphere", 4.8, 7.0, 5.8, "StarboardRear")
    ]
    
    for name, sx, sy, sz, position in secondary_spheres_data:
        # Main Secondary Sphere Mesh
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=2.2, location=(sx, sy, sz))
        sphere_sec = bpy.context.active_object
        sphere_sec.name = f"{name}_Hull"
        sphere_sec.parent = root
        sphere_sec.data.materials.append(mat_orange)
        bpy.ops.object.shade_smooth()
        
        # Equatorial Belt
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=2.28, depth=0.7, location=(sx, sy, sz))
        belt_sec = bpy.context.active_object
        belt_sec.name = f"{name}_EquatorialBelt"
        belt_sec.parent = root
        belt_sec.data.materials.append(mat_charcoal)
        add_bevel_and_normals(belt_sec, width=0.03, segments=2)
        
        # End Cap / Maintenance Hatch on outward pole
        cap_offset = (0, 0, 2.22) if position == "Top" else ((2.22 if sx > 0 else -2.22), 0, 0)
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.9, depth=0.25, location=(sx + cap_offset[0], sy + cap_offset[1], sz + cap_offset[2]))
        cap = bpy.context.active_object
        cap.name = f"{name}_EndCap"
        if position != "Top":
            cap.rotation_euler = (0, math.radians(90), 0)
        cap.parent = root
        cap.data.materials.append(mat_tungsten)
        
        # Small Nav / Indicator Light on End Cap
        bpy.ops.mesh.primitive_uv_sphere_add(segments=12, ring_count=6, radius=0.15, location=(sx + cap_offset[0]*1.05, sy + cap_offset[1]*1.05, sz + cap_offset[2]*1.05))
        nlight = bpy.context.active_object
        nlight.name = f"{name}_NavLight"
        nlight.parent = root
        nlight.data.materials.append(mat_cyan_glass)

    # Structural Connecting Conduits / Arms for Secondary Spheres
    # 1. Top Sphere Vertical Pylon
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.75, depth=2.4, location=(0.0, 0.0, 5.6))
    top_pylon = bpy.context.active_object
    top_pylon.name = "Pylon_TopSphere"
    top_pylon.parent = root
    top_pylon.data.materials.append(mat_charcoal)
    add_bevel_and_normals(top_pylon, width=0.03, segments=2)
    
    # 2. Port & Starboard Lateral Sphere Angled Pylons
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.70, depth=3.4, location=(side * 4.5, 0.0, 3.5))
        lat_pylon = bpy.context.active_object
        lat_pylon.name = f"Pylon_LateralSphere_{'R' if side>0 else 'L'}"
        lat_pylon.rotation_euler = (0, math.radians(90), 0)
        lat_pylon.parent = root
        lat_pylon.data.materials.append(mat_charcoal)
        add_bevel_and_normals(lat_pylon, width=0.03, segments=2)
        
        # Secondary diagonal support strut
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.25, depth=3.8, location=(side * 3.8, 1.2, 3.5))
        diag_strut = bpy.context.active_object
        diag_strut.name = f"Strut_LateralDiagonal_{'R' if side>0 else 'L'}"
        diag_strut.rotation_euler = (math.radians(-30), math.radians(side * 45), 0)
        diag_strut.parent = root
        diag_strut.data.materials.append(mat_tungsten)

    # 3. Port & Starboard Rear Spheres Mounting Brackets
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.55, depth=2.2, location=(side * 3.4, 7.0, 5.2))
        rear_bracket = bpy.context.active_object
        rear_bracket.name = f"Bracket_RearSphere_{'R' if side>0 else 'L'}"
        rear_bracket.rotation_euler = (0, math.radians(side * 45), 0)
        rear_bracket.parent = root
        rear_bracket.data.materials.append(mat_charcoal)

    # -------------------------------------------------------------
    # 5. REAR ENGINE BLOCK & 4-ENGINE DIAMOND MATRIX
    # Location: (0, 8.5, 3.5), Size: (X: 6.6m, Y: 4.6m, Z: 5.2m)
    # -------------------------------------------------------------
    engine_block_loc = (0.0, 8.5, 3.5)
    
    # Main Engine Block Frame (Octagonal bevelled housing)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=engine_block_loc)
    eng_block = bpy.context.active_object
    eng_block.name = "RearEngineBlock_MainHousing"
    eng_block.scale = (6.6, 4.6, 5.2)
    eng_block.parent = root
    eng_block.data.materials.append(mat_charcoal)
    add_bevel_and_normals(eng_block, width=0.12, segments=3)
    
    # Side Armor Plates (Industrial Orange)
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 3.35, 8.5, 3.5))
        eng_side_armor = bpy.context.active_object
        eng_side_armor.name = f"RearEngineBlock_SideArmor_{'R' if side>0 else 'L'}"
        eng_side_armor.scale = (0.15, 4.2, 4.8)
        eng_side_armor.parent = root
        eng_side_armor.data.materials.append(mat_orange)
        add_bevel_and_normals(eng_side_armor, width=0.04, segments=2)

    # Hazard Stripe Decal Trim along Upper & Lower Stern Edges
    for z_pos in [6.15, 0.85]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 10.82, z_pos))
        trim = bpy.context.active_object
        trim.name = f"RearEngineBlock_HazardTrim_Z{int(z_pos)}"
        trim.scale = (6.4, 0.1, 0.4)
        trim.parent = root
        trim.data.materials.append(mat_hazard)

    # Radiator Heat Grills on Top of Engine Block
    for i in range(4):
        gy = 6.8 + i * 1.1
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, gy, 6.12))
        grill = bpy.context.active_object
        grill.name = f"EngineBlock_RadiatorGrill_{i}"
        grill.scale = (4.4, 0.6, 0.15)
        grill.parent = root
        grill.data.materials.append(mat_tungsten)

    # 4 PRIMARY ENGINES IN DIAMOND MATRIX
    # Matrix Positions:
    # 1. Top Engine: (0.0, 10.8, 5.3)
    # 2. Bottom Engine: (0.0, 10.8, 1.7)
    # 3. Left (Port) Engine: (-2.3, 10.8, 3.5)
    # 4. Right (Starboard) Engine: (2.3, 10.8, 3.5)
    engine_matrix = [
        ("Top", 0.0, 5.3),
        ("Bottom", 0.0, 1.7),
        ("Port", -2.3, 3.5),
        ("Starboard", 2.3, 3.5)
    ]
    
    nozzle_y = 10.8
    for ename, ex, ez in engine_matrix:
        # Outer Cylindrical Engine Housing Mount
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=1.35, depth=1.6, location=(ex, nozzle_y - 0.8, ez))
        emount = bpy.context.active_object
        emount.name = f"Engine_HousingMount_{ename}"
        emount.rotation_euler = (math.radians(90), 0, 0)
        emount.parent = root
        emount.data.materials.append(mat_charcoal)
        add_bevel_and_normals(emount, width=0.04, segments=2)
        
        # Conical Thrust Nozzle (Charcoal Outer)
        bpy.ops.mesh.primitive_cone_add(radius1=1.28, radius2=0.9, depth=1.6, location=(ex, nozzle_y, ez))
        nozzle = bpy.context.active_object
        nozzle.name = f"Engine_Nozzle_{ename}"
        nozzle.rotation_euler = (math.radians(-90), 0, 0)
        nozzle.parent = root
        nozzle.data.materials.append(mat_tungsten)
        add_bevel_and_normals(nozzle, width=0.03, segments=2)
        
        # Yellow Accent Lip Ring around Nozzle Exit
        bpy.ops.mesh.primitive_torus_add(major_radius=1.26, minor_radius=0.08, location=(ex, nozzle_y + 0.8, ez))
        elip = bpy.context.active_object
        elip.name = f"Engine_YellowLip_{ename}"
        elip.rotation_euler = (math.radians(90), 0, 0)
        elip.parent = root
        elip.data.materials.append(mat_yellow)
        
        # Glowing Incandescent Emissive Cone Core (Warm Yellow #FFF395, Strength 15.0)
        bpy.ops.mesh.primitive_cone_add(radius1=1.05, radius2=0.2, depth=1.2, location=(ex, nozzle_y - 0.2, ez))
        ecore = bpy.context.active_object
        ecore.name = f"Engine_EmissiveCore_{ename}"
        ecore.rotation_euler = (math.radians(-90), 0, 0)
        ecore.parent = root
        ecore.data.materials.append(mat_emissive_yellow)
        
        # Point Light inside nozzle to illuminate engine interior & surrounding hull
        elight_data = bpy.data.lights.new(name=f"Light_Engine_{ename}", type='POINT')
        elight_data.color = hex_to_linear("FFF395")[0:3]
        elight_data.energy = 600.0
        elight_data.shadow_soft_size = 0.5
        elight_obj = bpy.data.objects.new(name=f"Light_Engine_{ename}", object_data=elight_data)
        elight_obj.location = (ex, nozzle_y + 0.6, ez)
        elight_obj.parent = root
        collection.objects.link(elight_obj)

    # -------------------------------------------------------------
    # 6. LOWER BOOSTER POD (Pod Booster Inferior)
    # Location: Underneath Central Hub & Engine Block
    # Position: (0, 3.5, -0.6), Radius = 1.3m, Length = 8.2m
    # -------------------------------------------------------------
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.3, depth=8.2, location=(0.0, 3.5, -0.6))
    booster_body = bpy.context.active_object
    booster_body.name = "LowerBoosterPod_Body"
    booster_body.rotation_euler = (math.radians(90), 0, 0)
    booster_body.parent = root
    booster_body.data.materials.append(mat_charcoal)
    add_bevel_and_normals(booster_body, width=0.05, segments=2)
    
    # Forward Intake Scoop / Nose Cap
    bpy.ops.mesh.primitive_cone_add(radius1=1.32, radius2=0.6, depth=1.4, location=(0.0, -1.3, -0.6))
    booster_intake = bpy.context.active_object
    booster_intake.name = "LowerBoosterPod_IntakeScoop"
    booster_intake.rotation_euler = (math.radians(90), 0, 0)
    booster_intake.parent = root
    booster_intake.data.materials.append(mat_tungsten)
    
    # Rear Exhaust Nozzle for Lower Booster Pod
    bpy.ops.mesh.primitive_cone_add(radius1=1.2, radius2=0.8, depth=1.4, location=(0.0, 8.3, -0.6))
    booster_nozzle = bpy.context.active_object
    booster_nozzle.name = "LowerBoosterPod_Nozzle"
    booster_nozzle.rotation_euler = (math.radians(-90), 0, 0)
    booster_nozzle.parent = root
    booster_nozzle.data.materials.append(mat_tungsten)
    
    # Inner glowing core for booster nozzle
    bpy.ops.mesh.primitive_cone_add(radius1=0.9, radius2=0.15, depth=1.0, location=(0.0, 8.1, -0.6))
    bcore = bpy.context.active_object
    bcore.name = "LowerBoosterPod_EmissiveCore"
    bcore.rotation_euler = (math.radians(-90), 0, 0)
    bcore.parent = root
    bcore.data.materials.append(mat_emissive_yellow)
    
    # Yellow Structural Cinch Bands on Booster Pod
    cinch_positions = [0.0, 3.5, 6.5]
    for idx, cy in enumerate(cinch_positions):
        bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=1.36, depth=0.45, location=(0.0, cy, -0.6))
        cinch = bpy.context.active_object
        cinch.name = f"LowerBoosterPod_YellowCinch_{idx}"
        cinch.rotation_euler = (math.radians(90), 0, 0)
        cinch.parent = root
        cinch.data.materials.append(mat_yellow)

    # Vertical Support Struts linking Lower Booster Pod to Central Hub & Engine Block
    strut_locations = [(0.0, 0.0, 1.4), (0.0, 7.5, 1.4)]
    for idx, (sx, sy, sz) in enumerate(strut_locations):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, sz))
        hstrut = bpy.context.active_object
        hstrut.name = f"Booster_HeavySupportStrut_{idx}"
        hstrut.scale = (0.7, 0.8, 2.8)
        hstrut.parent = root
        hstrut.data.materials.append(mat_charcoal)
        add_bevel_and_normals(hstrut, width=0.03, segments=2)

    # -------------------------------------------------------------
    # 7. GREEBLES & ADDITIONAL DETAILS
    # Underside Mounting Lugs / Landing Pads & Plumbing Conduits
    # -------------------------------------------------------------
    # External Hydraulic Fluid Lines running along Y axis
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.08, depth=14.0, location=(side * 2.8, -1.0, 4.8))
        pipe = bpy.context.active_object
        pipe.name = f"Greeble_HydraulicPipe_{'R' if side>0 else 'L'}"
        pipe.rotation_euler = (math.radians(90), 0, 0)
        pipe.parent = root
        pipe.data.materials.append(mat_tungsten)

    # Underside Docking Lugs / Pads
    lug_coords = [(-2.0, -8.0, -0.7), (2.0, -8.0, -0.7), (-2.5, 5.0, -0.7), (2.5, 5.0, -0.7)]
    for idx, (lx, ly, lz) in enumerate(lug_coords):
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.45, depth=0.4, location=(lx, ly, lz))
        lug = bpy.context.active_object
        lug.name = f"Greeble_DockingLug_{idx}"
        lug.parent = root
        lug.data.materials.append(mat_charcoal)

    return root

def setup_studio_and_camera():
    scene = bpy.context.scene
    collection = bpy.data.collections.get("Collection")
    
    # Dark Neutral Studio Floor
    bpy.ops.mesh.primitive_plane_add(size=200.0, location=(0, 0, -2.5))
    floor = bpy.context.active_object
    floor.name = "Studio_Floor"
    mat_floor = create_pbr_material("Mat_StudioFloor", hex_to_linear("0D0E12"), metallic=0.2, roughness=0.65, bump_strength=0.05)
    floor.data.materials.append(mat_floor)
    
    # Studio Camera: 3/4 Isometric Perspective at (28.0, -34.0, 22.0) pointing to (0.0, 0.0, 3.0)
    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 50
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    cam_obj.location = (28.0, -34.0, 22.0)
    collection.objects.link(cam_obj)
    scene.camera = cam_obj
    
    # Camera Target Empty at (0.0, 0.0, 3.0)
    target_obj = bpy.data.objects.new("CameraTarget", None)
    target_obj.location = (0.0, 0.0, 3.0)
    collection.objects.link(target_obj)
    
    tt = cam_obj.constraints.new(type='TRACK_TO')
    tt.target = target_obj
    tt.track_axis = 'TRACK_NEGATIVE_Z'
    tt.up_axis = 'UP_Y'
    
    # Studio Lighting Setup
    # Key Light (Warm Key)
    key_data = bpy.data.lights.new(name="Light_Key", type='AREA')
    key_data.energy = 2200.0
    key_data.size = 14.0
    key_data.color = (1.0, 0.96, 0.92)
    key_obj = bpy.data.objects.new("Light_Key", key_data)
    key_obj.location = (24.0, -26.0, 26.0)
    key_obj.rotation_euler = (math.radians(45), 0, math.radians(35))
    collection.objects.link(key_obj)
    
    # Fill Light (Cool Cool Blue Fill)
    fill_data = bpy.data.lights.new(name="Light_Fill", type='AREA')
    fill_data.energy = 900.0
    fill_data.size = 18.0
    fill_data.color = (0.75, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Light_Fill", fill_data)
    fill_obj.location = (-24.0, -20.0, 16.0)
    fill_obj.rotation_euler = (math.radians(35), 0, math.radians(-45))
    collection.objects.link(fill_obj)
    
    # Rim Light (Warm Golden Rim from Stern)
    rim_data = bpy.data.lights.new(name="Light_Rim", type='SPOT')
    rim_data.energy = 4500.0
    rim_data.spot_size = math.radians(65)
    rim_data.color = (1.0, 0.90, 0.70)
    rim_obj = bpy.data.objects.new("Light_Rim", rim_data)
    rim_obj.location = (-16.0, 32.0, 22.0)
    rim_obj.rotation_euler = (math.radians(-130), 0, math.radians(160))
    collection.objects.link(rim_obj)
    
    # World Environment
    scene.use_nodes = True
    world = scene.world
    if world is None:
        world = bpy.data.worlds.new("StudioWorld")
        scene.world = world
    world.use_nodes = True
    w_nodes = world.node_tree.nodes
    w_nodes.clear()
    bg = w_nodes.new(type='ShaderNodeBackground')
    bg.inputs['Color'].default_value = (0.03, 0.04, 0.06, 1.0)
    bg.inputs['Strength'].default_value = 0.8
    w_out = w_nodes.new(type='ShaderNodeOutputWorld')
    world.node_tree.links.new(bg.outputs['Background'], w_out.inputs['Surface'])

def export_and_render():
    glb_path = r"E:\naves mmo\client\assets\modular_floating_colony.glb"
    png_preview_path1 = r"E:\naves mmo\blender\scifi_modular_floating_colony_preview.png"
    png_preview_path2 = r"E:\naves mmo\blender\modular_floating_colony_preview.png"
    
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(os.path.dirname(png_preview_path1), exist_ok=True)
    
    # Export GLB
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        export_apply=True,
        export_yup=True
    )
    print("GLB export complete.")
    
    # Configure CYCLES Render Engine
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    
    # Render Preview 1
    print(f"Rendering studio preview image to: {png_preview_path1}")
    scene.render.filepath = png_preview_path1
    bpy.ops.render.render(write_still=True)
    print("Render 1 complete.")
    
    # Render Preview 2 (Copy)
    print(f"Saving copy preview image to: {png_preview_path2}")
    scene.render.filepath = png_preview_path2
    bpy.ops.render.render(write_still=True)
    print("Render 2 complete.")

if __name__ == "__main__":
    print("Building Modular Floating Colony (Design #37)...")
    build_colony()
    setup_studio_and_camera()
    export_and_render()
    print("Asset 37 build pipeline completed successfully.")
