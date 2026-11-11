import bpy
import math
import os
import mathutils

def create_spire():
    # Clear existing scene objects
    bpy.ops.wm.read_factory_settings(use_empty=True)
    
    # Create main scene collection
    scene = bpy.context.scene
    scene.name = "Scene"
    
    # Set render engine to CYCLES for high quality rendering
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.film_transparent = False
    
    # Enable Color Management / Filmic or AgX
    scene.display_settings.display_device = 'sRGB'
    scene.view_settings.view_transform = 'Standard'
    scene.view_settings.look = 'Medium High Contrast'
    
    # World Background setup
    if scene.world is None:
        scene.world = bpy.data.worlds.new("World")
    scene.world.use_nodes = True
    bg_node = scene.world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.02, 0.03, 0.05, 1.0)
        bg_node.inputs['Strength'].default_value = 0.5
        
    # Helper materials function
    def create_materials():
        mats = {}
        
        # 1. Industrial High-Vis Orange
        mat_orange = bpy.data.materials.new(name="Mat_Orange_Industrial")
        mat_orange.use_nodes = True
        nodes = mat_orange.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        # Hex #D96621 in sRGB -> Linear sRGB: (0.672, 0.133, 0.012, 1.0)
        bsdf.inputs['Base Color'].default_value = (0.672, 0.133, 0.012, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.75
        bsdf.inputs['Roughness'].default_value = 0.32
        mats['orange'] = mat_orange
        
        # 2. Graphite Metal
        mat_graphite = bpy.data.materials.new(name="Mat_Graphite_Metal")
        mat_graphite.use_nodes = True
        nodes = mat_graphite.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        # Hex #3A404A -> Linear sRGB: (0.043, 0.051, 0.063, 1.0)
        bsdf.inputs['Base Color'].default_value = (0.043, 0.051, 0.063, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.88
        bsdf.inputs['Roughness'].default_value = 0.38
        mats['graphite'] = mat_graphite

        # 3. Transparent Glass Chamber
        mat_glass = bpy.data.materials.new(name="Mat_Glass_Chamber")
        mat_glass.use_nodes = True
        nodes = mat_glass.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        # Hex #A0BDC9 -> Linear sRGB: (0.35, 0.50, 0.57, 1.0)
        bsdf.inputs['Base Color'].default_value = (0.35, 0.50, 0.57, 1.0)
        bsdf.inputs['Transmission Weight'].default_value = 0.88
        bsdf.inputs['Roughness'].default_value = 0.06
        bsdf.inputs['IOR'].default_value = 1.45
        mats['glass'] = mat_glass

        # 4. Plasma Core Emission
        mat_plasma = bpy.data.materials.new(name="Mat_Plasma_Core")
        mat_plasma.use_nodes = True
        nodes = mat_plasma.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        # Hex #FFB72B -> Linear sRGB: (1.0, 0.47, 0.03, 1.0)
        bsdf.inputs['Base Color'].default_value = (1.0, 0.47, 0.03, 1.0)
        bsdf.inputs['Emission Color'].default_value = (1.0, 0.47, 0.03, 1.0)
        bsdf.inputs['Emission Strength'].default_value = 25.0
        mats['plasma'] = mat_plasma

        # 5. Hazard Stripes (Yellow/Black)
        mat_hazard = bpy.data.materials.new(name="Mat_Hazard_Stripes")
        mat_hazard.use_nodes = True
        nodes = mat_hazard.node_tree.nodes
        links = mat_hazard.node_tree.links
        
        # Clear default nodes for hazard procedural texture
        nodes.clear()
        out_node = nodes.new(type='ShaderNodeOutputMaterial')
        bsdf_h = nodes.new(type='ShaderNodeBsdfPrincipled')
        tex_coord = nodes.new(type='ShaderNodeTexCoord')
        mapping = nodes.new(type='ShaderNodeMapping')
        wave_tex = nodes.new(type='ShaderNodeTexWave')
        val_to_rgb = nodes.new(type='ShaderNodeValToRGB')
        
        mapping.inputs['Scale'].default_value[0] = 5.0
        mapping.inputs['Scale'].default_value[1] = 5.0
        mapping.inputs['Rotation'].default_value[2] = math.radians(45)
        
        wave_tex.wave_type = 'RINGS' if hasattr(wave_tex, 'wave_type') else 'BANDS'
        wave_tex.bands_direction = 'X'
        wave_tex.inputs['Scale'].default_value = 12.0
        wave_tex.inputs['Distortion'].default_value = 0.0
        
        # ColorRamp for sharp yellow/black stripes
        val_to_rgb.color_ramp.interpolation = 'CONSTANT'
        # Element 0: Black #1E1E1E -> (0.012, 0.012, 0.012, 1)
        val_to_rgb.color_ramp.elements[0].position = 0.0
        val_to_rgb.color_ramp.elements[0].color = (0.012, 0.012, 0.012, 1.0)
        # Element 1: Yellow #F3BF1C -> (0.88, 0.52, 0.01, 1)
        elem1 = val_to_rgb.color_ramp.elements.new(0.5)
        elem1.color = (0.88, 0.52, 0.01, 1.0)
        
        links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
        links.new(mapping.outputs['Vector'], wave_tex.inputs['Vector'])
        links.new(wave_tex.outputs['Color'], val_to_rgb.inputs['Fac'])
        links.new(val_to_rgb.outputs['Color'], bsdf_h.inputs['Base Color'])
        links.new(bsdf_h.outputs['BSDF'], out_node.inputs['Surface'])
        
        bsdf_h.inputs['Roughness'].default_value = 0.4
        bsdf_h.inputs['Metallic'].default_value = 0.3
        mats['hazard'] = mat_hazard

        # 6. Steel Grating Floor
        mat_grating = bpy.data.materials.new(name="Mat_Steel_Grating")
        mat_grating.use_nodes = True
        nodes = mat_grating.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        bsdf.inputs['Base Color'].default_value = (0.08, 0.09, 0.11, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.9
        bsdf.inputs['Roughness'].default_value = 0.3
        mats['grating'] = mat_grating

        # 7. Status Cyan Light
        mat_cyan = bpy.data.materials.new(name="Mat_Emissive_Cyan")
        mat_cyan.use_nodes = True
        nodes = mat_cyan.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        bsdf.inputs['Base Color'].default_value = (0.0, 0.75, 1.0, 1.0)
        bsdf.inputs['Emission Color'].default_value = (0.0, 0.75, 1.0, 1.0)
        bsdf.inputs['Emission Strength'].default_value = 15.0
        mats['cyan'] = mat_cyan

        # 8. Beacon Red Light
        mat_red = bpy.data.materials.new(name="Mat_Emissive_Red")
        mat_red.use_nodes = True
        nodes = mat_red.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        bsdf.inputs['Base Color'].default_value = (1.0, 0.05, 0.02, 1.0)
        bsdf.inputs['Emission Color'].default_value = (1.0, 0.05, 0.02, 1.0)
        bsdf.inputs['Emission Strength'].default_value = 20.0
        mats['red'] = mat_red

        return mats

    materials = create_materials()

    # Helper function to apply material and Bevel modifier
    def apply_props(obj, mat, add_bevel=True, bevel_width=0.04):
        if mat:
            if len(obj.data.materials) == 0:
                obj.data.materials.append(mat)
            else:
                obj.data.materials[0] = mat
        if add_bevel:
            mod = obj.modifiers.new(name="Bevel", type='BEVEL')
            mod.width = bevel_width
            mod.segments = 3
            mod.limit_method = 'ANGLE'
            mod.angle_limit = math.radians(35)
            # Weighted normal
            mod_wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')

    # Main Collection
    main_coll = bpy.context.collection

    # -------------------------------------------------------------
    # 1. CENTRAL PLASMA CHAMBER & CORE
    # -------------------------------------------------------------
    # Glass Cylinder
    bpy.ops.mesh.primitive_cylinder_add(radius=1.8, depth=6.5, location=(0, 0, 6.0), vertices=32)
    glass_cyl = bpy.context.active_object
    glass_cyl.name = "Glass_Plasma_Chamber"
    apply_props(glass_cyl, materials['glass'], add_bevel=True, bevel_width=0.03)

    # Plasma Core Sphere
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.1, location=(0, 0, 6.0), segments=32, ring_count=16)
    plasma_core = bpy.context.active_object
    plasma_core.name = "Plasma_Fusion_Core"
    apply_props(plasma_core, materials['plasma'], add_bevel=False)

    # Inner Core Point Lights for strong real illumination
    for offset in [(-0.5, 0, 6.0), (0.5, 0, 6.0), (0, -0.5, 6.0), (0, 0.5, 6.0)]:
        light_data = bpy.data.lights.new(name="Core_Point_Light", type='POINT')
        light_data.energy = 600.0
        light_data.color = (1.0, 0.5, 0.05)
        light_data.shadow_soft_size = 0.8
        light_obj = bpy.data.objects.new(name="Core_Point_Light", object_data=light_data)
        light_obj.location = offset
        main_coll.objects.link(light_obj)

    # 4 Magnetic Toroidal Rings around Glass Chamber
    ring_z_coords = [3.8, 5.2, 6.8, 8.2]
    for idx, z_pos in enumerate(ring_z_coords):
        # Main Torus Ring
        bpy.ops.mesh.primitive_torus_add(
            major_radius=2.1, minor_radius=0.18,
            location=(0, 0, z_pos), major_segments=48, minor_segments=16
        )
        torus_ring = bpy.context.active_object
        torus_ring.name = f"Magnetic_Torus_Ring_{idx+1}"
        apply_props(torus_ring, materials['graphite'], add_bevel=False)

        # Emissive Inner Accent Ring
        bpy.ops.mesh.primitive_torus_add(
            major_radius=1.92, minor_radius=0.05,
            location=(0, 0, z_pos), major_segments=48, minor_segments=12
        )
        accent_ring = bpy.context.active_object
        accent_ring.name = f"Magnetic_Accent_Ring_{idx+1}"
        apply_props(accent_ring, materials['plasma'], add_bevel=False)

    # Core Mounting Struts (Graphite)
    for i in range(8):
        angle = i * (2 * math.pi / 8)
        x = math.cos(angle) * 2.3
        y = math.sin(angle) * 2.3
        for z in [3.5, 8.5]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, y, z))
            strut = bpy.context.active_object
            strut.scale = (0.15, 0.15, 0.8)
            strut.rotation_euler[2] = angle
            strut.name = f"Core_Mount_Strut_{i}_{z}"
            apply_props(strut, materials['graphite'], add_bevel=True, bevel_width=0.02)

    # -------------------------------------------------------------
    # 2. OCTAGONAL INDUSTRIAL SPIRE EXOSKELETON
    # -------------------------------------------------------------
    # 8 Vertical Columns (High-Vis Orange)
    for i in range(8):
        angle = i * (2 * math.pi / 8)
        r = 2.75
        x = math.cos(angle) * r
        y = math.sin(angle) * r
        
        # Main Column Shaft
        bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=26.0, location=(x, y, 2.0), vertices=8)
        col = bpy.context.active_object
        col.rotation_euler[2] = angle + math.pi/8
        col.name = f"Octagonal_Column_{i+1}"
        apply_props(col, materials['orange'], add_bevel=True, bevel_width=0.04)

        # Outer Armor Plates on Columns
        for z_plate in [-4.0, 1.0, 6.0, 11.0]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x * 1.08, y * 1.08, z_plate))
            plate = bpy.context.active_object
            plate.scale = (0.28, 0.38, 1.6)
            plate.rotation_euler[2] = angle
            plate.name = f"Armor_Plate_{i+1}_{z_plate}"
            apply_props(plate, materials['orange'], add_bevel=True, bevel_width=0.04)

    # Ring Trusses / Horizontal Girders connecting the 8 columns
    truss_levels = [-6.0, -2.0, 2.8, 9.2, 13.0, 16.0]
    for z_truss in truss_levels:
        # Octagonal Perimeter Framing Ring
        bpy.ops.mesh.primitive_cylinder_add(radius=2.85, depth=0.25, location=(0, 0, z_truss), vertices=8)
        ring_frame = bpy.context.active_object
        ring_frame.name = f"Octagonal_Frame_Ring_{z_truss}"
        apply_props(ring_frame, materials['graphite'], add_bevel=True, bevel_width=0.03)

    # -------------------------------------------------------------
    # 3. CATWALKS, BALCONIES & HAZARD STRIPES
    # -------------------------------------------------------------
    # Platform 1: Main Base Balcony (Z = 0.0m)
    bpy.ops.mesh.primitive_cylinder_add(radius=4.2, depth=0.3, location=(0, 0, 0.0), vertices=32)
    plat1 = bpy.context.active_object
    plat1.name = "Main_Balcony_Floor"
    apply_props(plat1, materials['grating'], add_bevel=True, bevel_width=0.03)

    # Outer Ledge Ring for Hazard Stripes (Z = 0.0m)
    bpy.ops.mesh.primitive_torus_add(major_radius=4.25, minor_radius=0.12, location=(0, 0, 0.0), major_segments=32, minor_segments=8)
    hazard1 = bpy.context.active_object
    hazard1.name = "Balcony_Hazard_Ledge_1"
    apply_props(hazard1, materials['hazard'], add_bevel=False)

    # Safety Railings for Balcony 1
    num_posts = 16
    for i in range(num_posts):
        ang = i * (2 * math.pi / num_posts)
        px = math.cos(ang) * 4.15
        py = math.sin(ang) * 4.15
        bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=1.1, location=(px, py, 0.7), vertices=8)
        post = bpy.context.active_object
        post.name = f"Railing_Post_{i}"
        apply_props(post, materials['graphite'], add_bevel=False)

    # Handrail Ring
    bpy.ops.mesh.primitive_torus_add(major_radius=4.15, minor_radius=0.05, location=(0, 0, 1.25), major_segments=32, minor_segments=8)
    handrail = bpy.context.active_object
    handrail.name = "Handrail_Ring_1"
    apply_props(handrail, materials['orange'], add_bevel=False)

    # Platform 2: Upper Maintenance Ring (Z = 9.5m)
    bpy.ops.mesh.primitive_cylinder_add(radius=3.5, depth=0.25, location=(0, 0, 9.5), vertices=32)
    plat2 = bpy.context.active_object
    plat2.name = "Upper_Catwalk_Floor"
    apply_props(plat2, materials['grating'], add_bevel=True, bevel_width=0.03)

    bpy.ops.mesh.primitive_torus_add(major_radius=3.55, minor_radius=0.1, location=(0, 0, 9.5), major_segments=32, minor_segments=8)
    hazard2 = bpy.context.active_object
    hazard2.name = "Catwalk_Hazard_Ledge_2"
    apply_props(hazard2, materials['hazard'], add_bevel=False)

    # Upper Handrail Ring
    bpy.ops.mesh.primitive_torus_add(major_radius=3.5, minor_radius=0.04, location=(0, 0, 10.4), major_segments=32, minor_segments=8)
    handrail2 = bpy.context.active_object
    handrail2.name = "Handrail_Ring_2"
    apply_props(handrail2, materials['orange'], add_bevel=False)

    # Airlock / Entrance Bay Module on Front (+Y side)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 3.4, 0.9))
    airlock = bpy.context.active_object
    airlock.scale = (1.8, 1.5, 1.4)
    airlock.name = "Airlock_Entry_Module"
    apply_props(airlock, materials['orange'], add_bevel=True, bevel_width=0.04)

    # Airlock Door Frame (Graphite)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 4.16, 0.8))
    door = bpy.context.active_object
    door.scale = (1.1, 0.1, 1.1)
    door.name = "Airlock_Door"
    apply_props(door, materials['graphite'], add_bevel=True, bevel_width=0.02)

    # Status Lights on Airlock
    for lx in [-0.7, 0.7]:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(lx, 4.22, 1.4), segments=12, ring_count=8)
        st_light = bpy.context.active_object
        st_light.name = f"Status_Light_{lx}"
        apply_props(st_light, materials['cyan'], add_bevel=False)

    # -------------------------------------------------------------
    # 4. PIPING NETWORK & REAR RADIATOR GRID
    # -------------------------------------------------------------
    # Fluid / Power Pipes (6 vertical runs along outer columns)
    pipe_angles = [math.radians(a) for a in [30, 75, 120, 210, 255, 300]]
    for idx, p_ang in enumerate(pipe_angles):
        pr = 2.45
        px = math.cos(p_ang) * pr
        py = math.sin(p_ang) * pr
        bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=22.0, location=(px, py, 1.0), vertices=12)
        pipe = bpy.context.active_object
        pipe.name = f"Vertical_Pipe_{idx+1}"
        apply_props(pipe, materials['graphite'], add_bevel=False)

        # Pipe Junction Rings / Flanges
        for pz in [-4.0, 1.0, 5.0, 9.0, 13.0]:
            bpy.ops.mesh.primitive_torus_add(major_radius=0.12, minor_radius=0.03, location=(px, py, pz), major_segments=16, minor_segments=8)
            flange = bpy.context.active_object
            flange.name = f"Pipe_Flange_{idx+1}_{pz}"
            apply_props(flange, materials['orange'], add_bevel=False)

    # Rear Radiator Grid (-Y Side Aft)
    # Radiator Base Housing
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -3.2, 5.0))
    rad_housing = bpy.context.active_object
    rad_housing.scale = (2.2, 1.0, 4.5)
    rad_housing.name = "Radiator_Housing_Rear"
    apply_props(rad_housing, materials['graphite'], add_bevel=True, bevel_width=0.04)

    # Radiator Vertical Cooling Fins Array (20 Fins)
    fin_count = 18
    start_x = -0.9
    end_x = 0.9
    step_x = (end_x - start_x) / (fin_count - 1)
    for i in range(fin_count):
        fx = start_x + i * step_x
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(fx, -3.75, 5.0))
        fin = bpy.context.active_object
        fin.scale = (0.03, 0.45, 4.2)
        fin.name = f"Radiator_Fin_{i+1}"
        apply_props(fin, materials['graphite'], add_bevel=True, bevel_width=0.01)

    # Radiator Top & Bottom Manifold Pipes
    for rz in [2.8, 7.2]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=2.1, location=(0, -3.8, rz), vertices=12)
        manif = bpy.context.active_object
        manif.rotation_euler[1] = math.radians(90)
        manif.name = f"Radiator_Manifold_{rz}"
        apply_props(manif, materials['orange'], add_bevel=False)

    # -------------------------------------------------------------
    # 5. LOWER EXHAUST NOZZLE & STABILIZATION NEEDLES
    # -------------------------------------------------------------
    # Inverted Conical Exhaust Nozzle (Z = -6.0 to -11.0)
    bpy.ops.mesh.primitive_cone_add(radius1=2.5, radius2=0.85, depth=5.0, location=(0, 0, -8.5), vertices=32)
    nozzle = bpy.context.active_object
    nozzle.name = "Lower_Exhaust_Cone"
    apply_props(nozzle, materials['orange'], add_bevel=True, bevel_width=0.04)

    # Inner Cone Heat Shield (Graphite)
    bpy.ops.mesh.primitive_cone_add(radius1=2.2, radius2=0.65, depth=4.8, location=(0, 0, -8.5), vertices=32)
    nozzle_in = bpy.context.active_object
    nozzle_in.name = "Lower_Exhaust_Inner"
    apply_props(nozzle_in, materials['graphite'], add_bevel=False)

    # Glow Ring inside lower nozzle
    bpy.ops.mesh.primitive_torus_add(major_radius=0.75, minor_radius=0.06, location=(0, 0, -10.8), major_segments=32, minor_segments=8)
    nozzle_glow = bpy.context.active_object
    nozzle_glow.name = "Nozzle_Plasma_Glow"
    apply_props(nozzle_glow, materials['plasma'], add_bevel=False)

    # 8 Vertical Stabilization Spikes / Needles (Z = -11.0 to -16.5)
    for i in range(8):
        ang = i * (2 * math.pi / 8)
        nr = 0.8
        nx = math.cos(ang) * nr
        ny = math.sin(ang) * nr
        bpy.ops.mesh.primitive_cone_add(radius1=0.08, radius2=0.01, depth=5.5, location=(nx, ny, -13.5), vertices=12)
        needle = bpy.context.active_object
        needle.rotation_euler[0] = math.pi # Pointing downward
        needle.name = f"Stabilization_Needle_{i+1}"
        apply_props(needle, materials['graphite'], add_bevel=False)

    # Central Main Keel Spike (Z = -11.0 to -17.5)
    bpy.ops.mesh.primitive_cone_add(radius1=0.35, radius2=0.02, depth=7.0, location=(0, 0, -14.0), vertices=16)
    main_spike = bpy.context.active_object
    main_spike.rotation_euler[0] = math.pi
    main_spike.name = "Central_Keel_Spike"
    apply_props(main_spike, materials['orange'], add_bevel=True, bevel_width=0.03)

    # -------------------------------------------------------------
    # 6. TOP CROWN & ANTENNA SPIRE
    # -------------------------------------------------------------
    # Top Crown Base Ring (Z = 16.5m)
    bpy.ops.mesh.primitive_cylinder_add(radius=2.2, depth=1.0, location=(0, 0, 16.5), vertices=32)
    crown = bpy.context.active_object
    crown.name = "Top_Crown_Base"
    apply_props(crown, materials['orange'], add_bevel=True, bevel_width=0.04)

    # Crown Louvers / Vents (8 fins)
    for i in range(8):
        ang = i * (2 * math.pi / 8)
        lx = math.cos(ang) * 1.8
        ly = math.sin(ang) * 1.8
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, ly, 17.2))
        louver = bpy.context.active_object
        louver.scale = (0.15, 0.4, 0.6)
        louver.rotation_euler[2] = ang
        louver.name = f"Crown_Louver_{i+1}"
        apply_props(louver, materials['graphite'], add_bevel=True, bevel_width=0.02)

    # Top Central Lightning Rod / Antenna (Z = 17.0 to 21.0)
    bpy.ops.mesh.primitive_cone_add(radius1=0.25, radius2=0.02, depth=4.0, location=(0, 0, 19.0), vertices=16)
    antenna = bpy.context.active_object
    antenna.name = "Top_Antenna_Spire"
    apply_props(antenna, materials['graphite'], add_bevel=False)

    # Red Beacon Light on Tip (Z = 21.0m)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.15, location=(0, 0, 21.0), segments=16, ring_count=12)
    beacon = bpy.context.active_object
    beacon.name = "Top_Red_Beacon"
    apply_props(beacon, materials['red'], add_bevel=False)

    # Add Beacon Point Light
    b_light_data = bpy.data.lights.new(name="Beacon_Light", type='POINT')
    b_light_data.energy = 200.0
    b_light_data.color = (1.0, 0.05, 0.02)
    b_light_obj = bpy.data.objects.new(name="Beacon_Light_Obj", object_data=b_light_data)
    b_light_obj.location = (0, 0, 21.0)
    main_coll.objects.link(b_light_obj)

    # -------------------------------------------------------------
    # 7. STUDIO LIGHTING & CAMERA SETUP
    # -------------------------------------------------------------
    # Sun / Main Key Light
    key_light_data = bpy.data.lights.new(name="Studio_Key_Sun", type='SUN')
    key_light_data.energy = 4.5
    key_light_data.color = (1.0, 0.95, 0.88) # Warm sun
    key_light_data.angle = math.radians(2.0)
    key_light = bpy.data.objects.new(name="Studio_Key_Sun", object_data=key_light_data)
    key_light.location = (25.0, -30.0, 30.0)
    key_light.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
    main_coll.objects.link(key_light)

    # Cool Fill Light
    fill_light_data = bpy.data.lights.new(name="Studio_Fill_Light", type='AREA')
    fill_light_data.energy = 800.0
    fill_light_data.color = (0.5, 0.75, 1.0) # Cool blue fill
    fill_light_data.size = 15.0
    fill_light = bpy.data.objects.new(name="Studio_Fill_Light", object_data=fill_light_data)
    fill_light.location = (-25.0, 20.0, 15.0)
    fill_light.rotation_euler = (math.radians(60), 0, math.radians(135))
    main_coll.objects.link(fill_light)

    # High-intensity Orange Rim Light
    rim_light_data = bpy.data.lights.new(name="Studio_Rim_Light", type='AREA')
    rim_light_data.energy = 1200.0
    rim_light_data.color = (1.0, 0.5, 0.1) # Vibrant orange rim
    rim_light_data.size = 12.0
    rim_light = bpy.data.objects.new(name="Studio_Rim_Light", object_data=rim_light_data)
    rim_light.location = (-15.0, 25.0, 8.0)
    rim_light.rotation_euler = (math.radians(70), 0, math.radians(150))
    main_coll.objects.link(rim_light)

    # Bottom Accent Light pointing up
    bottom_light_data = bpy.data.lights.new(name="Studio_Bottom_Light", type='POINT')
    bottom_light_data.energy = 500.0
    bottom_light_data.color = (0.1, 0.6, 1.0)
    bottom_light = bpy.data.objects.new(name="Studio_Bottom_Light", object_data=bottom_light_data)
    bottom_light.location = (0, 0, -18.0)
    main_coll.objects.link(bottom_light)

    # Camera Setup:
    # Camera at (46.0, -58.0, 10.0) pointing to (0.0, 0.0, 1.5)
    cam_data = bpy.data.cameras.new(name="Isometric_3_4_Camera")
    cam_data.lens = 26.0
    cam_obj = bpy.data.objects.new(name="Isometric_3_4_Camera", object_data=cam_data)
    cam_obj.location = (46.0, -58.0, 10.0)
    
    # Calculate orientation vector towards (0, 0, 1.5)
    target = mathutils.Vector((0.0, 0.0, 1.5))
    cam_pos = mathutils.Vector((46.0, -58.0, 10.0))
    direction = target - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    main_coll.objects.link(cam_obj)
    scene.camera = cam_obj

    # -------------------------------------------------------------
    # 8. EXPORT GLB & RENDER PREVIEW PNG
    # -------------------------------------------------------------
    glb_path = r"E:\naves mmo\client\assets\cloud_city_spire.glb"
    png_path = r"E:\naves mmo\blender\cloud_city_spire_preview.png"
    
    # Ensure export directories exist
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(os.path.dirname(png_path), exist_ok=True)
    
    # Export GLB
    print(f"Exporting GLB to {glb_path}...")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_materials='EXPORT',
        export_apply=True
    )
    print("GLB export complete.")

    # Render Preview PNG
    print(f"Rendering studio preview PNG to {png_path}...")
    scene.render.filepath = png_path
    bpy.ops.render.render(write_still=True)
    print("Render complete.")

if __name__ == "__main__":
    create_spire()
