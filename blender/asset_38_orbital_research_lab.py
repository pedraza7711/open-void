import bpy
import math
import os
import bmesh
import mathutils

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        scene.collection.children.link(coll)

def hex_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (r**2.2, g**2.2, b**2.2, 1.0)

def create_material(name, color, metallic=0.0, roughness=0.5, emission_color=None, emission_strength=1.0, add_noise=True):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (0, 0)
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = color
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = metallic
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = roughness
        
    if emission_color and emission_strength > 0:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength

    if add_noise and not (emission_color and emission_strength > 5.0):
        # Micro industrial noise / bump
        tex_coord = nodes.new(type='ShaderNodeTexCoord')
        tex_coord.location = (-800, -200)
        
        noise = nodes.new(type='ShaderNodeTexNoise')
        noise.location = (-600, -200)
        noise.inputs['Scale'].default_value = 45.0
        noise.inputs['Detail'].default_value = 4.0
        noise.inputs['Roughness'].default_value = 0.5
        
        bump = nodes.new(type='ShaderNodeBump')
        bump.location = (-300, -200)
        bump.inputs['Strength'].default_value = 0.08
        bump.inputs['Distance'].default_value = 0.02
        
        links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
        links.new(noise.outputs['Factor'], bump.inputs['Height'])
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (300, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def create_hazard_stripe_material(name="Mat_HazardStripe"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-800, 0)
    
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.location = (-600, 0)
    mapping.inputs['Rotation'].default_value = (0, 0, math.radians(45))
    mapping.inputs['Scale'].default_value = (6.0, 6.0, 6.0)
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.location = (-400, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if 'Scale' in wave.inputs:
        wave.inputs['Scale'].default_value = 6.0
    if 'Distortion' in wave.inputs:
        wave.inputs['Distortion'].default_value = 0.0
    
    ramp = nodes.new(type='ShaderNodeValToRGB')
    ramp.location = (-200, 0)
    ramp.color_ramp.interpolation = 'CONSTANT'
    
    # #E6A119 (Hazard Yellow) & #1A1A1A (Dark Grey/Black)
    col_yellow = hex_to_linear("#E6A119")
    col_dark = hex_to_linear("#1A1A1A")
    
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = col_dark
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = col_yellow
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (100, 0)
    bsdf.inputs['Roughness'].default_value = 0.35
    bsdf.inputs['Metallic'].default_value = 0.2
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (400, 0)
    
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def add_bevel_and_weighted_normals(obj, width=0.04, segments=3):
    bpy.context.view_layer.objects.active = obj
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    if hasattr(bevel, "harden_normals"):
        bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    if hasattr(wn, "keep_sharp"):
        wn.keep_sharp = True

def build_orbital_research_lab():
    reset_scene()
    
    # Materials exact color specifications
    mat_orange = create_material("Mat_IndustrialOrange", hex_to_linear("#E65C23"), metallic=0.15, roughness=0.35)
    mat_graphite = create_material("Mat_Graphite", hex_to_linear("#3D434B"), metallic=0.80, roughness=0.25)
    mat_white_hull = create_material("Mat_WhiteHull", (0.82, 0.85, 0.88, 1.0), metallic=0.10, roughness=0.30)
    mat_dark_steel = create_material("Mat_DarkSteel", (0.15, 0.17, 0.20, 1.0), metallic=0.90, roughness=0.20)
    
    # Windshield Dark Tinted Glass (#1E2B37)
    mat_windshield = create_material("Mat_Windshield", hex_to_linear("#1E2B37"), metallic=0.85, roughness=0.08)
    
    # Cyan LED Emissive Displays (#88D9EC, Strength 8.0)
    col_cyan = hex_to_linear("#88D9EC")
    mat_cyan_led = create_material("Mat_CyanLED", col_cyan, emission_color=col_cyan, emission_strength=8.0, add_noise=False)
    
    # Warm Yellow Engine Emissive (#FBE269, Strength 15.0)
    col_yellow = hex_to_linear("#FBE269")
    mat_engine_yellow = create_material("Mat_EngineYellow", col_yellow, emission_color=col_yellow, emission_strength=15.0, add_noise=False)
    
    # Hazard Stripe
    mat_hazard = create_hazard_stripe_material("Mat_HazardStripe")
    
    collection = bpy.data.collections.get("Collection")
    root = bpy.data.objects.new("OrbitalResearchLab_Asset38", None)
    collection.objects.link(root)

    # =========================================================================
    # SECTION 1: PROA - MORRO PIRAMIDAL FACETADO Y ANTENAS
    # =========================================================================
    # 1.1 Faceted Pyramid Nose Hull
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -7.5, 0.8))
    nose = bpy.context.active_object
    nose.name = "Nose_FacetedPyramid"
    nose.scale = (4.0, 5.0, 2.8)
    nose.parent = root
    bpy.ops.object.transform_apply(scale=True)
    nose.data.materials.append(mat_white_hull)

    # Shape Pyramid Tapering & Chamfers with BMesh
    bpy.context.view_layer.objects.active = nose
    bpy.ops.object.mode_set(mode='EDIT')
    bm = bmesh.from_edit_mesh(nose.data)
    for v in bm.verts:
        if v.co.y < 0: # Front vertices taper towards nose tip
            dist = abs(v.co.y) / 2.5
            v.co.x *= (1.0 - dist * 0.45)
            v.co.z *= (1.0 - dist * 0.35)
            if v.co.z > 0:
                v.co.z -= dist * 0.3 # Slanted roof nose slope
    bmesh.update_edit_mesh(nose.data)
    bpy.ops.object.mode_set(mode='OBJECT')
    add_bevel_and_weighted_normals(nose, width=0.05, segments=3)

    # Nose Tip Sensor Cone & Forward Probe
    bpy.ops.mesh.primitive_cone_add(radius1=0.7, radius2=0.2, depth=1.2, location=(0, -10.6, 0.4))
    probe_base = bpy.context.active_object
    probe_base.name = "Nose_SensorProbeBase"
    probe_base.rotation_euler = (math.radians(-90), 0, 0)
    probe_base.parent = root
    bpy.ops.object.transform_apply(rotation=True)
    probe_base.data.materials.append(mat_graphite)

    bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=2.0, location=(0, -11.8, 0.4))
    probe_needle = bpy.context.active_object
    probe_needle.name = "Nose_SensorNeedle"
    probe_needle.rotation_euler = (math.radians(90), 0, 0)
    probe_needle.parent = root
    bpy.ops.object.transform_apply(rotation=True)
    probe_needle.data.materials.append(mat_dark_steel)

    # 1.2 Dark Tinted Windshield Array (#1E2B37)
    # Upper main windshield band
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -8.2, 1.85))
    glass_top = bpy.context.active_object
    glass_top.name = "Cockpit_Windshield_Main"
    glass_top.scale = (2.6, 1.6, 0.45)
    glass_top.rotation_euler = (math.radians(-22), 0, 0)
    glass_top.parent = root
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    glass_top.data.materials.append(mat_windshield)
    add_bevel_and_weighted_normals(glass_top, width=0.02, segments=2)

    # Side Viewport Stripes
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 1.85, -7.2, 1.2))
        win_side = bpy.context.active_object
        win_side.name = f"Cockpit_Window_Side_{'R' if side>0 else 'L'}"
        win_side.scale = (0.2, 2.2, 0.5)
        win_side.rotation_euler = (0, math.radians(15 * side), 0)
        win_side.parent = root
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        win_side.data.materials.append(mat_windshield)

    # 1.3 Sistema de Antenas de Proa (Parabolic Dish Antenna & Telemetry Mast)
    # Dish Turret Base on Bow Roof
    bpy.ops.mesh.primitive_cylinder_add(radius=0.9, depth=0.4, location=(0, -6.2, 2.4))
    turret = bpy.context.active_object
    turret.name = "Bow_AntennaTurret_Base"
    turret.parent = root
    turret.data.materials.append(mat_graphite)
    add_bevel_and_weighted_normals(turret, width=0.03, segments=2)

    # Gimbal Arm
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -6.2, 2.85))
    gimbal = bpy.context.active_object
    gimbal.name = "Bow_AntennaGimbal"
    gimbal.scale = (0.35, 0.35, 0.5)
    gimbal.parent = root
    gimbal.data.materials.append(mat_dark_steel)

    # Parabolic Dish Antenna (Concave dish reflector)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.4, location=(0, -6.2, 3.8), segments=24, ring_count=16)
    dish = bpy.context.active_object
    dish.name = "Bow_ParabolicDish"
    
    # Slice half sphere in local space BEFORE rotation/transform apply
    bpy.context.view_layer.objects.active = dish
    bpy.ops.object.mode_set(mode='EDIT')
    bm_dish = bmesh.from_edit_mesh(dish.data)
    verts_to_delete = [v for v in bm_dish.verts if v.co.z < 0]
    bmesh.ops.delete(bm_dish, geom=verts_to_delete, context='VERTS')
    bmesh.update_edit_mesh(dish.data)
    bpy.ops.object.mode_set(mode='OBJECT')

    dish.scale = (1.0, 1.0, 0.35)
    dish.rotation_euler = (math.radians(-35), 0, math.radians(25))
    dish.parent = root
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    dish.data.materials.append(mat_white_hull)
    add_bevel_and_weighted_normals(dish, width=0.02, segments=2)

    # Dish Center Feed Horn & Quad Support Struts
    bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=0.9, location=(0.15, -6.5, 4.0))
    feed_horn = bpy.context.active_object
    feed_horn.name = "Bow_DishFeedHorn"
    feed_horn.parent = root
    feed_horn.data.materials.append(mat_graphite)

    # Telemetry Antenna Mast beside dish
    bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=3.2, location=(-1.1, -5.8, 3.5))
    mast = bpy.context.active_object
    mast.name = "Bow_TelemetryMast"
    mast.rotation_euler = (0, math.radians(-10), 0)
    mast.parent = root
    bpy.ops.object.transform_apply(rotation=True)
    mast.data.materials.append(mat_dark_steel)

    # Cross Dipole Antennas on Mast
    for z_off in [3.2, 4.0, 4.6]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.03, depth=1.2, location=(-1.1, -5.8, z_off))
        dipole = bpy.context.active_object
        dipole.name = f"Bow_Dipole_{z_off}"
        dipole.rotation_euler = (math.radians(90), 0, math.radians(45))
        dipole.parent = root
        dipole.data.materials.append(mat_graphite)


    # =========================================================================
    # SECTION 2: ESPINA CENTRAL DE VIGAS CELOSÍA Y TUBERÍAS EXPUESTAS
    # =========================================================================
    # Central Core Module Spine Tube
    bpy.ops.mesh.primitive_cylinder_add(radius=1.2, depth=8.0, location=(0, -0.5, 0.8))
    core_tube = bpy.context.active_object
    core_tube.name = "Spine_CoreTube"
    core_tube.rotation_euler = (math.radians(90), 0, 0)
    core_tube.parent = root
    bpy.ops.object.transform_apply(rotation=True)
    core_tube.data.materials.append(mat_graphite)
    add_bevel_and_weighted_normals(core_tube, width=0.03, segments=2)

    # 4 Outer Corner Beams of the Lattice Truss Frame
    truss_coords = [(-1.7, 2.2), (1.7, 2.2), (-1.7, -0.6), (1.7, -0.6)]
    for idx, (tx, tz) in enumerate(truss_coords):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx, -0.5, tz))
        beam = bpy.context.active_object
        beam.name = f"Spine_LongitudinalBeam_{idx}"
        beam.scale = (0.22, 8.2, 0.22)
        beam.parent = root
        bpy.ops.object.transform_apply(scale=True)
        beam.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(beam, width=0.02, segments=2)

    # Transverse Structural Rings / Collars
    for y_pos in [-4.0, -2.0, 0.0, 2.0, 3.5]:
        bpy.ops.mesh.primitive_torus_add(major_radius=2.1, minor_radius=0.12, location=(0, y_pos, 0.8))
        ring = bpy.context.active_object
        ring.name = f"Spine_CollarRing_{y_pos}"
        ring.rotation_euler = (math.radians(90), 0, 0)
        ring.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        ring.data.materials.append(mat_orange)

    # Diagonal Lattice Truss Cross Bracing Members
    for y_start in [-4.0, -2.0, 0.0, 2.0]:
        y_mid = y_start + 1.0
        # Cross diagonals on top and side planes
        for side_sign in [-1, 1]:
            # Top diagonal X-brace
            bpy.ops.mesh.primitive_cylinder_add(radius=0.05, depth=2.8, location=(0, y_mid, 2.2))
            diag = bpy.context.active_object
            diag.name = f"Spine_TrussDiag_Top_{y_start}_{side_sign}"
            diag.rotation_euler = (0, math.radians(48 * side_sign), math.radians(35))
            diag.parent = root
            diag.data.materials.append(mat_graphite)

    # Exposed Piping & Conduits Running along Spine
    pipe_offsets = [
        (-1.1, 2.35, 0.09), (1.1, 2.35, 0.09),
        (-2.2, 0.8, 0.08),  (2.2, 0.8, 0.08),
        (0.0, -0.7, 0.10),  (0.0, 2.35, 0.12)
    ]
    for p_idx, (px, pz, pradius) in enumerate(pipe_offsets):
        bpy.ops.mesh.primitive_cylinder_add(radius=pradius, depth=8.4, location=(px, -0.5, pz))
        pipe = bpy.context.active_object
        pipe.name = f"Spine_ExposedPipe_{p_idx}"
        pipe.rotation_euler = (math.radians(90), 0, 0)
        pipe.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        # Alternate materials for pipe conduits
        pipe_mat = mat_orange if p_idx % 2 == 0 else mat_dark_steel
        pipe.data.materials.append(pipe_mat)

    # Pipe Manifolds & Connector Clamps along Spine
    for y_clamp in [-3.2, -1.0, 1.2, 2.8]:
        for cx in [-1.1, 1.1]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, y_clamp, 2.35))
            clamp = bpy.context.active_object
            clamp.name = f"Pipe_Clamp_{y_clamp}_{cx}"
            clamp.scale = (0.3, 0.2, 0.3)
            clamp.parent = root
            bpy.ops.object.transform_apply(scale=True)
            clamp.data.materials.append(mat_graphite)


    # =========================================================================
    # SECTION 3: 4 TANQUES CILÍNDRICOS LATERALES DE RECURSOS CON HAZARD Y LED CIAN
    # =========================================================================
    # 4 Horizontal Resource Tanks: 2 Port (-X), 2 Starboard (+X)
    tank_positions = [
        ("Port_Front", -4.2, -2.2, 0.6),
        ("Port_Rear",  -4.2,  1.6, 0.6),
        ("Starboard_Front", 4.2, -2.2, 0.6),
        ("Starboard_Rear",  4.2,  1.6, 0.6)
    ]

    for tank_name, tx, ty, tz in tank_positions:
        # Main Tank Cylinder
        bpy.ops.mesh.primitive_cylinder_add(radius=1.1, depth=3.6, location=(tx, ty, tz))
        tank = bpy.context.active_object
        tank.name = f"Tank_Main_{tank_name}"
        tank.rotation_euler = (math.radians(90), 0, 0)
        tank.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        tank.data.materials.append(mat_white_hull)
        add_bevel_and_weighted_normals(tank, width=0.04, segments=3)

        # Hemispherical End Caps
        for end_sign, end_y in [(-1, ty - 1.8), (1, ty + 1.8)]:
            bpy.ops.mesh.primitive_uv_sphere_add(radius=1.1, location=(tx, end_y, tz))
            cap = bpy.context.active_object
            cap.name = f"Tank_Cap_{tank_name}_{'Front' if end_sign<0 else 'Rear'}"
            cap.scale = (1.0, 0.5, 1.0)
            cap.parent = root
            bpy.ops.object.transform_apply(scale=True)
            cap.data.materials.append(mat_graphite)

        # Structural Support Mounting Arms connecting tank to Central Spine
        for arm_y in [ty - 1.0, ty + 1.0]:
            sign_x = -1 if tx < 0 else 1
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx - sign_x * 1.0, arm_y, tz))
            arm = bpy.context.active_object
            arm.name = f"Tank_MountArm_{tank_name}_{arm_y}"
            arm.scale = (1.4, 0.25, 0.35)
            arm.parent = root
            bpy.ops.object.transform_apply(scale=True)
            arm.data.materials.append(mat_graphite)
            add_bevel_and_weighted_normals(arm, width=0.02, segments=2)

        # Hazard Band Rings (#E6A119 & #1A1A1A) around front & rear edges of tank
        for band_y in [ty - 1.2, ty + 1.2]:
            bpy.ops.mesh.primitive_cylinder_add(radius=1.12, depth=0.45, location=(tx, band_y, tz))
            band = bpy.context.active_object
            band.name = f"Tank_HazardBand_{tank_name}_{band_y}"
            band.rotation_euler = (math.radians(90), 0, 0)
            band.parent = root
            bpy.ops.object.transform_apply(rotation=True)
            band.data.materials.append(mat_hazard)

        # Cyan LED Emission Display Strip Screen (#88D9EC, Strength 8.0)
        outward_sign = -1 if tx < 0 else 1
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx + outward_sign * 1.11, ty, tz))
        led_screen = bpy.context.active_object
        led_screen.name = f"Tank_LED_Screen_{tank_name}"
        led_screen.scale = (0.05, 1.8, 0.4)
        led_screen.parent = root
        bpy.ops.object.transform_apply(scale=True)
        led_screen.data.materials.append(mat_cyan_led)

        # Point Light near Cyan Display to cast actual illuminated glow onto tank & spine
        light_cyan_data = bpy.data.lights.new(name=f"Light_Cyan_{tank_name}", type='POINT')
        light_cyan_data.color = (col_cyan[0], col_cyan[1], col_cyan[2])
        light_cyan_data.energy = 90.0
        light_cyan_data.shadow_soft_size = 0.3
        light_cyan_obj = bpy.data.objects.new(name=f"Light_Cyan_{tank_name}", object_data=light_cyan_data)
        light_cyan_obj.location = (tx + outward_sign * 1.6, ty, tz)
        light_cyan_obj.parent = root
        collection.objects.link(light_cyan_obj)


    # =========================================================================
    # SECTION 4: BLOQUE POSTERIOR MASIVO DE REACTOR (INDUSTRIAL ORANGE & GRAPHITE)
    # =========================================================================
    # 4.1 Main Reactor Block Chassis (Y = +4.0 to +9.6)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 6.8, 1.0))
    reactor_body = bpy.context.active_object
    reactor_body.name = "Reactor_Block_Chassis"
    reactor_body.scale = (5.6, 5.6, 4.2)
    reactor_body.parent = root
    bpy.ops.object.transform_apply(scale=True)
    reactor_body.data.materials.append(mat_orange)

    # Slanted Chamfers on Reactor Roof & Side Edges
    bpy.context.view_layer.objects.active = reactor_body
    bpy.ops.object.mode_set(mode='EDIT')
    bm_r = bmesh.from_edit_mesh(reactor_body.data)
    for v in bm_r.verts:
        if v.co.z > 0 and v.co.y > 6.8: # Rear upper slope
            v.co.z -= 0.5
        if abs(v.co.x) > 2.0:
            v.co.x *= 0.92
    bmesh.update_edit_mesh(reactor_body.data)
    bpy.ops.object.mode_set(mode='OBJECT')
    add_bevel_and_weighted_normals(reactor_body, width=0.06, segments=3)

    # Reactor Lower Structural Cradle (Graphite #3D434B)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 6.8, -1.0))
    reactor_base = bpy.context.active_object
    reactor_base.name = "Reactor_Cradle_Base"
    reactor_base.scale = (5.8, 5.8, 0.8)
    reactor_base.parent = root
    bpy.ops.object.transform_apply(scale=True)
    reactor_base.data.materials.append(mat_graphite)
    add_bevel_and_weighted_normals(reactor_base, width=0.04, segments=2)

    # Industrial Cooling Vents & Heat Sink Ribs on Reactor Sides
    for side in [-1, 1]:
        for r_y in [4.8, 6.0, 7.2, 8.4]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 2.85, r_y, 1.0))
            vent = bpy.context.active_object
            vent.name = f"Reactor_CoolingVent_{'R' if side>0 else 'L'}_{r_y}"
            vent.scale = (0.2, 0.8, 2.8)
            vent.parent = root
            bpy.ops.object.transform_apply(scale=True)
            vent.data.materials.append(mat_graphite)


    # =========================================================================
    # SECTION 5: 4 ALETAS RADIADORAS EN X (X-SHAPED RADIATOR FINS)
    # =========================================================================
    # 4 Large Rectangular Radiator Fins mounted at 45 degree angles on the Rear Reactor Block
    radiator_angles = [
        ("TopRight",   45,  2.5,  2.6),
        ("TopLeft",   -45, -2.5,  2.6),
        ("BottomRight", 135, 2.5, -0.6),
        ("BottomLeft", -135,-2.5, -0.6)
    ]

    for rad_name, angle_deg, rx, rz in radiator_angles:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, 7.2, rz))
        fin = bpy.context.active_object
        fin.name = f"RadiatorFin_{rad_name}"
        fin.scale = (3.2, 4.2, 0.12)
        fin.rotation_euler = (math.radians(12), math.radians(angle_deg), 0)
        fin.parent = root
        bpy.ops.object.transform_apply(scale=True, rotation=True)
        fin.data.materials.append(mat_graphite)
        add_bevel_and_weighted_normals(fin, width=0.02, segments=2)

        # Corrugated Heat Pipe Trim along Radiator Fin Edges
        bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=4.2, location=(rx * 1.4, 7.2, rz * 1.4))
        hpipe = bpy.context.active_object
        hpipe.name = f"RadiatorHeatPipe_{rad_name}"
        hpipe.rotation_euler = (math.radians(12), math.radians(angle_deg), 0)
        hpipe.parent = root
        hpipe.data.materials.append(mat_orange)


    # =========================================================================
    # SECTION 6: POPA 2X2 THRUSTERS (4 PROPULSORES CIRCULARES INCANDESCENTES)
    # =========================================================================
    # Rear Engine Mounting Plate (Popa face at Y = +9.6)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 9.6, 1.0))
    engine_plate = bpy.context.active_object
    engine_plate.name = "Stern_EngineMountPlate"
    engine_plate.scale = (4.8, 0.4, 3.6)
    engine_plate.parent = root
    bpy.ops.object.transform_apply(scale=True)
    engine_plate.data.materials.append(mat_graphite)
    add_bevel_and_weighted_normals(engine_plate, width=0.03, segments=2)

    # 4 Thrusters in 2x2 Matrix
    thruster_positions = [
        ("TopLeft",    -1.4, 2.0),
        ("TopRight",    1.4, 2.0),
        ("BottomLeft", -1.4, 0.0),
        ("BottomRight", 1.4, 0.0)
    ]

    for name, nx, nz in thruster_positions:
        nozzle_y = 9.8
        # Outer Engine Bell
        bpy.ops.mesh.primitive_cone_add(radius1=0.95, radius2=0.70, depth=1.2, location=(nx, nozzle_y, nz))
        nozzle = bpy.context.active_object
        nozzle.name = f"Thruster_Nozzle_{name}"
        nozzle.rotation_euler = (math.radians(-90), 0, 0)
        nozzle.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        nozzle.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(nozzle, width=0.03, segments=2)

        # Outer Rim Ring
        bpy.ops.mesh.primitive_torus_add(major_radius=0.95, minor_radius=0.06, location=(nx, nozzle_y + 0.6, nz))
        rim = bpy.context.active_object
        rim.name = f"Thruster_Rim_{name}"
        rim.rotation_euler = (math.radians(90), 0, 0)
        rim.parent = root
        rim.data.materials.append(mat_graphite)

        # Inner Emissive Glowing Core Cone (#FBE269, Strength 15.0)
        bpy.ops.mesh.primitive_cone_add(radius1=0.75, radius2=0.10, depth=0.9, location=(nx, nozzle_y - 0.15, nz))
        core = bpy.context.active_object
        core.name = f"Thruster_EmissiveCore_{name}"
        core.rotation_euler = (math.radians(-90), 0, 0)
        core.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        core.data.materials.append(mat_engine_yellow)

        # Point Light inside thruster nozzle for realistic warm glowing bloom onto hull & background
        light_data = bpy.data.lights.new(name=f"Light_Engine_{name}", type='POINT')
        light_data.color = (col_yellow[0], col_yellow[1], col_yellow[2])
        light_data.energy = 450.0
        light_data.shadow_soft_size = 0.4
        light_obj = bpy.data.objects.new(name=f"Light_Engine_{name}", object_data=light_data)
        light_obj.location = (nx, nozzle_y + 0.4, nz)
        light_obj.parent = root
        collection.objects.link(light_obj)

    # RCS Thruster Pods on Bow/Spine sides
    for rcs_x in [-2.4, 2.4]:
        for rcs_y in [-5.5, 3.2]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rcs_x, rcs_y, 0.8))
            rcs_pod = bpy.context.active_object
            rcs_pod.name = f"RCS_Pod_{rcs_x}_{rcs_y}"
            rcs_pod.scale = (0.35, 0.4, 0.35)
            rcs_pod.parent = root
            bpy.ops.object.transform_apply(scale=True)
            rcs_pod.data.materials.append(mat_graphite)

    return root

def setup_studio_and_camera():
    scene = bpy.context.scene
    collection = bpy.data.collections.get("Collection")

    # Dark Neutral Studio Floor
    bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0, 0, -3.2))
    floor = bpy.context.active_object
    floor.name = "Studio_Floor"
    mat_floor = create_material("Mat_StudioFloor", (0.05, 0.06, 0.08, 1.0), metallic=0.2, roughness=0.7, add_noise=False)
    floor.data.materials.append(mat_floor)

    # 3/4 Isometric Studio Camera at (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.0)
    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 55
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    cam_obj.location = (18.0, -22.0, 14.0)
    collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Camera Target Empty at (0.0, 0.0, 1.0)
    target_obj = bpy.data.objects.new("CameraTarget", None)
    target_obj.location = (0.0, 0.0, 1.0)
    collection.objects.link(target_obj)

    tt = cam_obj.constraints.new(type='TRACK_TO')
    tt.target = target_obj
    tt.track_axis = 'TRACK_NEGATIVE_Z'
    tt.up_axis = 'UP_Y'

    # Studio Lights
    key_data = bpy.data.lights.new(name="Light_Key", type='AREA')
    key_data.energy = 1800.0
    key_data.size = 12.0
    key_data.color = (1.0, 0.96, 0.92)
    key_obj = bpy.data.objects.new("Light_Key", key_data)
    key_obj.location = (16.0, -18.0, 20.0)
    key_obj.rotation_euler = (math.radians(45), 0, math.radians(35))
    collection.objects.link(key_obj)

    fill_data = bpy.data.lights.new(name="Light_Fill", type='AREA')
    fill_data.energy = 700.0
    fill_data.size = 15.0
    fill_data.color = (0.75, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Light_Fill", fill_data)
    fill_obj.location = (-18.0, -15.0, 10.0)
    fill_obj.rotation_euler = (math.radians(30), 0, math.radians(-45))
    collection.objects.link(fill_obj)

    rim_data = bpy.data.lights.new(name="Light_Rim", type='SPOT')
    rim_data.energy = 3800.0
    rim_data.spot_size = math.radians(60)
    rim_data.color = (1.0, 0.90, 0.75)
    rim_obj = bpy.data.objects.new("Light_Rim", rim_data)
    rim_obj.location = (-10.0, 22.0, 16.0)
    rim_obj.rotation_euler = (math.radians(-130), 0, math.radians(160))
    collection.objects.link(rim_obj)

    # World Environment Setup (Blender 5.x standard node background)
    scene.use_nodes = True
    world = scene.world
    if world is None:
        world = bpy.data.worlds.new("StudioWorld")
        scene.world = world
    world.use_nodes = True
    w_nodes = world.node_tree.nodes
    w_nodes.clear()
    bg = w_nodes.new(type='ShaderNodeBackground')
    bg.inputs['Color'].default_value = (0.04, 0.05, 0.07, 1.0)
    bg.inputs['Strength'].default_value = 0.8
    w_out = w_nodes.new(type='ShaderNodeOutputWorld')
    world.node_tree.links.new(bg.outputs['Background'], w_out.inputs['Surface'])

def export_and_render():
    glb_path = r"E:\naves mmo\client\assets\orbital_research_lab.glb"
    png_path = r"E:\naves mmo\blender\orbital_research_lab_preview.png"

    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(os.path.dirname(png_path), exist_ok=True)

    # Export GLB
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        export_apply=True,
        export_yup=True
    )
    print("GLB export complete.")

    # Render Preview PNG using CYCLES
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True

    scene.render.filepath = png_path
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    print(f"Rendering studio preview image to: {png_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete.")

if __name__ == "__main__":
    print("Building Orbital Research Lab (Asset #38)...")
    build_orbital_research_lab()
    setup_studio_and_camera()
    export_and_render()
    print("Asset 38 build pipeline completed successfully.")
