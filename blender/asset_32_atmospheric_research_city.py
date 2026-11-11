import bpy
import math
import mathutils
import os

def clean_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    for block in bpy.data.meshes:
        bpy.data.meshes.remove(block)
    for block in bpy.data.materials:
        bpy.data.materials.remove(block)
    for block in bpy.data.lights:
        bpy.data.lights.remove(block)
    for block in bpy.data.cameras:
        bpy.data.cameras.remove(block)

def hex_to_rgb(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (r, g, b, 1.0)

def create_pbr_material(name, base_hex, metallic=0.1, roughness=0.4, emission_hex=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    
    # Get or create Principled BSDF
    bsdf = nodes.get("Principled BSDF")
    if not bsdf:
        bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
        output = nodes.get("Material Output")
        links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
        
    bsdf.inputs['Base Color'].default_value = hex_to_rgb(base_hex)
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    if emission_hex and emission_strength > 0.0:
        bsdf.inputs['Emission Color'].default_value = hex_to_rgb(emission_hex)
        bsdf.inputs['Emission Strength'].default_value = emission_strength
        
    return mat

def apply_bevel_and_normals(obj, width=0.04, segments=3):
    if obj.type != 'MESH':
        return
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shade_smooth()
    
    # Add Bevel Modifier
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    bevel.limit_method = 'ANGLE'
    bevel.angle_limit = math.radians(30)
    
    # Add Weighted Normal Modifier
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def add_window_strips(parent_obj, radius, z_center, num_windows, window_mat, window_scale=(0.15, 0.4, 0.08)):
    for i in range(num_windows):
        angle = (2.0 * math.pi / num_windows) * i
        x = radius * math.cos(angle)
        y = radius * math.sin(angle)
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x, y, z_center))
        win = bpy.context.active_object
        win.name = f"Window_{parent_obj.name}_{i}"
        win.scale = window_scale
        win.rotation_euler = (0, 0, angle + math.pi/2)
        
        if win.data.materials:
            win.data.materials[0] = window_mat
        else:
            win.data.materials.append(window_mat)

def build_atmospheric_research_city():
    clean_scene()
    
    # --- Materials ---
    mat_orange = create_pbr_material("Mat_Terracotta", "#D85A38", metallic=0.15, roughness=0.4)
    mat_dark = create_pbr_material("Mat_DarkMetal", "#1E2228", metallic=0.8, roughness=0.3)
    mat_gold = create_pbr_material("Mat_GoldAccent", "#D4A237", metallic=0.85, roughness=0.25)
    mat_solar = create_pbr_material("Mat_SolarPanel", "#102A3C", metallic=0.9, roughness=0.15)
    mat_emissive_yellow = create_pbr_material("Mat_EmissiveYellow", "#FFC438", emission_hex="#FFC438", emission_strength=12.0)
    mat_emissive_thruster = create_pbr_material("Mat_EmissiveThruster", "#FFC438", emission_hex="#FF9A00", emission_strength=15.0)
    mat_emissive_cyan = create_pbr_material("Mat_EmissiveCyan", "#38D8C4", emission_hex="#38D8C4", emission_strength=10.0)
    mat_glass = create_pbr_material("Mat_Glass", "#70A0C0", metallic=0.1, roughness=0.1)

    # Master Collection / Root
    main_collection = bpy.context.scene.collection
    
    # ----------------------------------------------------
    # 1. CENTRAL STEPPED DISC HUB
    # ----------------------------------------------------
    # Bottom inverted cone belly
    bpy.ops.mesh.primitive_cone_add(radius1=4.8, radius2=2.2, depth=1.2, location=(0, 0, -0.2))
    hub_belly = bpy.context.active_object
    hub_belly.name = "Hub_Belly"
    hub_belly.data.materials.append(mat_dark)
    apply_bevel_and_normals(hub_belly, 0.05, 3)
    
    # Main lower tier ring
    bpy.ops.mesh.primitive_cylinder_add(radius=4.8, depth=0.8, location=(0, 0, 0.8))
    hub_tier1 = bpy.context.active_object
    hub_tier1.name = "Hub_Tier1"
    hub_tier1.data.materials.append(mat_orange)
    apply_bevel_and_normals(hub_tier1, 0.04, 3)
    add_window_strips(hub_tier1, 4.82, 0.8, 24, mat_emissive_yellow, (0.08, 0.3, 0.12))
    
    # Dark waist gap ring
    bpy.ops.mesh.primitive_cylinder_add(radius=4.5, depth=0.3, location=(0, 0, 1.35))
    hub_waist = bpy.context.active_object
    hub_waist.name = "Hub_Waist"
    hub_waist.data.materials.append(mat_dark)
    add_window_strips(hub_waist, 4.52, 1.35, 16, mat_emissive_yellow, (0.1, 0.4, 0.1))
    
    # Middle tier disc
    bpy.ops.mesh.primitive_cylinder_add(radius=4.0, depth=0.7, location=(0, 0, 1.85))
    hub_tier2 = bpy.context.active_object
    hub_tier2.name = "Hub_Tier2"
    hub_tier2.data.materials.append(mat_orange)
    apply_bevel_and_normals(hub_tier2, 0.04, 3)
    add_window_strips(hub_tier2, 4.02, 1.85, 20, mat_emissive_yellow, (0.08, 0.25, 0.1))
    
    # Upper tier disc
    bpy.ops.mesh.primitive_cylinder_add(radius=3.0, depth=0.6, location=(0, 0, 2.5))
    hub_tier3 = bpy.context.active_object
    hub_tier3.name = "Hub_Tier3"
    hub_tier3.data.materials.append(mat_orange)
    apply_bevel_and_normals(hub_tier3, 0.04, 3)
    
    # Crown ring & roof deck
    bpy.ops.mesh.primitive_cylinder_add(radius=2.0, depth=0.4, location=(0, 0, 3.0))
    hub_crown = bpy.context.active_object
    hub_crown.name = "Hub_Crown"
    hub_crown.data.materials.append(mat_dark)
    apply_bevel_and_normals(hub_crown, 0.03, 3)

    # --- Antenna Spire & Parabolic Dishes ---
    # Main vertical mast
    bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=7.0, location=(0, 0, 6.7))
    spire_mast = bpy.context.active_object
    spire_mast.name = "Spire_Mast"
    spire_mast.data.materials.append(mat_dark)
    
    # Cross truss frames along mast
    for z_pos in [4.0, 5.5, 7.0, 8.5]:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.7, minor_radius=0.04, location=(0, 0, z_pos))
        ring = bpy.context.active_object
        ring.name = f"Spire_Ring_{z_pos}"
        ring.data.materials.append(mat_gold)
        
        # 4 diagonal struts
        for a in [0, math.pi/2, math.pi, 3*math.pi/2]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.03, depth=0.9, location=(0.35*math.cos(a), 0.35*math.sin(a), z_pos - 0.2))
            strut = bpy.context.active_object
            strut.rotation_euler = (0.3*math.sin(a), -0.3*math.cos(a), a)
            strut.data.materials.append(mat_dark)

    # Parabolic satellite dishes (4 dishes pointing different directions)
    dish_specs = [
        {"loc": (0.8, 0.5, 5.2), "rot": (math.radians(35), math.radians(20), math.radians(40)), "radius": 0.9, "name": "Dish_1"},
        {"loc": (-0.8, -0.6, 6.4), "rot": (math.radians(-30), math.radians(-25), math.radians(-120)), "radius": 0.75, "name": "Dish_2"},
        {"loc": (-0.6, 0.8, 7.8), "rot": (math.radians(45), math.radians(-15), math.radians(135)), "radius": 0.6, "name": "Dish_3"},
        {"loc": (0.5, -0.7, 9.0), "rot": (math.radians(-20), math.radians(40), math.radians(-45)), "radius": 0.5, "name": "Dish_4"},
    ]
    for d in dish_specs:
        # Dish parabolic bowl (paraboloid hemisphere)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=d["radius"], location=d["loc"])
        dish = bpy.context.active_object
        dish.name = d["name"]
        dish.scale = (1.0, 1.0, 0.35)
        dish.rotation_euler = d["rot"]
        dish.data.materials.append(mat_gold)
        apply_bevel_and_normals(dish, 0.02, 2)
        
        # Dish central feed horn rod
        feed_loc = mathutils.Vector(d["loc"]) + mathutils.Vector((0, 0, 0.2))
        bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=d["radius"]*0.8, location=feed_loc)
        horn = bpy.context.active_object
        horn.rotation_euler = d["rot"]
        horn.data.materials.append(mat_dark)

    # Top beacon light sphere on mast
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.2, location=(0, 0, 10.3))
    beacon = bpy.context.active_object
    beacon.name = "Spire_Beacon"
    beacon.data.materials.append(mat_emissive_cyan)

    # ----------------------------------------------------
    # 2. RADIAL GANGWAY CORRIDORS (CROSS 90°)
    # ----------------------------------------------------
    directions = [
        ("Forward", 0, math.pi/2, (0, 5.2, 0.8)),
        ("Rear", 0, -math.pi/2, (0, -5.2, 0.8)),
        ("Port", math.pi/2, 0, (-5.2, 0, 0.8)),
        ("Starboard", -math.pi/2, 0, (5.2, 0, 0.8)),
    ]
    for name, rot_x, rot_z, loc in directions:
        # Main tube
        is_y = (loc[0] == 0)
        scale_val = (0.7, 2.5, 0.7) if is_y else (2.5, 0.7, 0.7)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
        corridor = bpy.context.active_object
        corridor.name = f"Gangway_{name}"
        corridor.scale = scale_val
        corridor.data.materials.append(mat_orange)
        apply_bevel_and_normals(corridor, 0.04, 3)
        
        # Support collar rings
        bpy.ops.mesh.primitive_torus_add(major_radius=0.85, minor_radius=0.08, location=loc)
        collar = bpy.context.active_object
        collar.name = f"Gangway_Collar_{name}"
        collar.rotation_euler = (math.pi/2 if is_y else 0, math.pi/2 if not is_y else 0, 0)
        collar.data.materials.append(mat_gold)

    # ----------------------------------------------------
    # 3. FORWARD MODULE (+Y: COMMAND & OPERATIONS)
    # ----------------------------------------------------
    # Command Hull (Nose)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 9.2, 0.9))
    cmd_hull = bpy.context.active_object
    cmd_hull.name = "Command_Hull"
    cmd_hull.scale = (2.2, 3.8, 1.4)
    cmd_hull.data.materials.append(mat_orange)
    apply_bevel_and_normals(cmd_hull, 0.06, 3)
    
    # Tapered nose tip
    bpy.ops.mesh.primitive_cone_add(radius1=1.1, radius2=0.3, depth=2.2, location=(0, 12.0, 0.8))
    cmd_nose = bpy.context.active_object
    cmd_nose.name = "Command_Nose"
    cmd_nose.rotation_euler = (math.pi/2, 0, 0)
    cmd_nose.data.materials.append(mat_dark)
    apply_bevel_and_normals(cmd_nose, 0.04, 3)
    
    # Cockpit multi-pane glass viewports
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 10.4, 1.4))
    cockpit = bpy.context.active_object
    cockpit.name = "Cockpit_Glass"
    cockpit.scale = (1.6, 1.5, 0.5)
    cockpit.rotation_euler = (math.radians(-15), 0, 0)
    cockpit.data.materials.append(mat_glass)
    
    # Inner glowing instrument panel light cast behind glass
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 10.3, 1.35))
    cockpit_glow = bpy.context.active_object
    cockpit_glow.scale = (1.4, 1.2, 0.3)
    cockpit_glow.data.materials.append(mat_emissive_yellow)

    # Chin Turrets / Dual Sensor Probes (Underneath bow)
    for x_side in [-0.55, 0.55]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.15, depth=1.6, location=(x_side, 11.2, 0.2))
        turret = bpy.context.active_object
        turret.name = f"Chin_Turret_{x_side}"
        turret.rotation_euler = (math.pi/2, 0, 0)
        turret.data.materials.append(mat_dark)
        apply_bevel_and_normals(turret, 0.02, 2)
        
        # Emissive tip sensor
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=(x_side, 12.0, 0.2))
        tip = bpy.context.active_object
        tip.data.materials.append(mat_emissive_cyan)

    # Auxiliary Forward Winglet Outriggers
    for side, x_pos in [("L", -1.8), ("R", 1.8)]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(x_pos, 9.5, 0.8))
        winglet = bpy.context.active_object
        winglet.name = f"Forward_Winglet_{side}"
        winglet.scale = (1.2, 1.8, 0.25)
        winglet.rotation_euler = (0, math.radians(15 if side=="L" else -15), 0)
        winglet.data.materials.append(mat_gold)
        apply_bevel_and_normals(winglet, 0.03, 3)

    # Docked Mini Scout Vessel (Belly hardpoint)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 8.2, -0.3))
    scout = bpy.context.active_object
    scout.name = "Docked_Scout_Vessel"
    scout.scale = (0.9, 1.8, 0.4)
    scout.data.materials.append(mat_orange)
    apply_bevel_and_normals(scout, 0.03, 3)

    # ----------------------------------------------------
    # 4. STERN MODULE (-Y: PROPULSION & SOLAR WINGS)
    # ----------------------------------------------------
    # Rear Structural Block / Power Spine
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -9.0, 0.9))
    stern_spine = bpy.context.active_object
    stern_spine.name = "Stern_Power_Spine"
    stern_spine.scale = (2.2, 3.6, 1.5)
    stern_spine.data.materials.append(mat_dark)
    apply_bevel_and_normals(stern_spine, 0.05, 3)
    
    # 4 Large Curved Photovoltaic / Radiator Wings
    # Upper left, Upper right, Lower left, Lower right
    wing_configs = [
        ("Upper_Left", -3.6, -9.2, 3.2, math.radians(25), math.radians(-15)),
        ("Upper_Right", 3.6, -9.2, 3.2, math.radians(-25), math.radians(15)),
        ("Lower_Left", -3.6, -9.2, -1.4, math.radians(-25), math.radians(-15)),
        ("Lower_Right", 3.6, -9.2, -1.4, math.radians(25), math.radians(15)),
    ]
    for w_name, wx, wy, wz, rot_z_angle, rot_x_angle in wing_configs:
        # Gold framing structure
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, wz))
        frame = bpy.context.active_object
        frame.name = f"Solar_Frame_{w_name}"
        frame.scale = (2.6, 4.2, 0.16)
        frame.rotation_euler = (rot_x_angle, 0, rot_z_angle)
        frame.data.materials.append(mat_gold)
        apply_bevel_and_normals(frame, 0.03, 3)
        
        # Photovoltaic inner panel
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, wz))
        panel = bpy.context.active_object
        panel.name = f"Solar_Panel_{w_name}"
        panel.scale = (2.4, 4.0, 0.18)
        panel.rotation_euler = (rot_x_angle, 0, rot_z_angle)
        panel.data.materials.append(mat_solar)

    # --- Quad Main Thrusters (2x2 Grid) ---
    # Engine Casing Block
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -11.6, 0.9))
    eng_block = bpy.context.active_object
    eng_block.name = "Engine_Casing_Block"
    eng_block.scale = (3.2, 1.6, 3.0)
    eng_block.data.materials.append(mat_dark)
    apply_bevel_and_normals(eng_block, 0.05, 3)
    
    # 4 Thruster Nozzles 2x2 Grid
    thruster_positions = [
        ("Upper_Left", -1.1, -12.4, 1.8),
        ("Upper_Right", 1.1, -12.4, 1.8),
        ("Lower_Left", -1.1, -12.4, 0.0),
        ("Lower_Right", 1.1, -12.4, 0.0),
    ]
    for t_name, tx, ty, tz in thruster_positions:
        # Outer Nozzle Cylinder
        bpy.ops.mesh.primitive_cylinder_add(radius=0.75, depth=1.6, location=(tx, ty, tz))
        nozzle = bpy.context.active_object
        nozzle.name = f"Thruster_Nozzle_{t_name}"
        nozzle.rotation_euler = (math.pi/2, 0, 0)
        nozzle.data.materials.append(mat_dark)
        apply_bevel_and_normals(nozzle, 0.03, 3)
        
        # Nozzle Gold Accent Ring
        bpy.ops.mesh.primitive_torus_add(major_radius=0.78, minor_radius=0.06, location=(tx, ty-0.4, tz))
        ring = bpy.context.active_object
        ring.rotation_euler = (math.pi/2, 0, 0)
        ring.data.materials.append(mat_gold)
        
        # Inner Glowing Core Cone
        bpy.ops.mesh.primitive_cone_add(radius1=0.65, radius2=0.2, depth=1.0, location=(tx, ty+0.2, tz))
        core = bpy.context.active_object
        core.name = f"Thruster_Core_{t_name}"
        core.rotation_euler = (math.pi/2, 0, 0)
        core.data.materials.append(mat_emissive_thruster)
        
        # Point Light inside thruster for realistic Bloom / Light Casting
        light_data = bpy.data.lights.new(name=f"Thruster_Light_Data_{t_name}", type='POINT')
        light_data.color = (1.0, 0.72, 0.2) # Warm yellow-orange #FFC438
        light_data.energy = 180.0
        light_data.shadow_soft_size = 0.5
        light_obj = bpy.data.objects.new(name=f"Thruster_Light_{t_name}", object_data=light_data)
        light_obj.location = (tx, ty - 0.8, tz)
        main_collection.objects.link(light_obj)

    # ----------------------------------------------------
    # 5. PORT MODULE (-X: RESEARCH & LIVING DOMES)
    # ----------------------------------------------------
    # Port Module Base Hub
    bpy.ops.mesh.primitive_cylinder_add(radius=2.6, depth=1.2, location=(-8.2, 0, 0.6))
    port_hub = bpy.context.active_object
    port_hub.name = "Port_Research_Base"
    port_hub.data.materials.append(mat_orange)
    apply_bevel_and_normals(port_hub, 0.04, 3)
    add_window_strips(port_hub, 2.62, 0.6, 12, mat_emissive_yellow, (0.1, 0.3, 0.1))
    
    # Glass Habitation Dome (Hemisphere)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=2.2, location=(-8.2, 0, 1.2))
    port_dome = bpy.context.active_object
    port_dome.name = "Port_Habitation_Dome"
    port_dome.scale = (1.0, 1.0, 0.7)
    port_dome.data.materials.append(mat_glass)
    
    # Dome Structural Geodesic Framing Rings
    bpy.ops.mesh.primitive_torus_add(major_radius=2.22, minor_radius=0.06, location=(-8.2, 0, 1.4))
    dome_ring1 = bpy.context.active_object
    dome_ring1.data.materials.append(mat_gold)
    
    bpy.ops.mesh.primitive_torus_add(major_radius=1.5, minor_radius=0.05, location=(-8.2, 0, 2.1))
    dome_ring2 = bpy.context.active_object
    dome_ring2.data.materials.append(mat_gold)

    # Dome Top Communication Dish
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.5, location=(-8.2, 0, 2.7))
    top_dish = bpy.context.active_object
    top_dish.scale = (1.0, 1.0, 0.3)
    top_dish.data.materials.append(mat_gold)

    # ----------------------------------------------------
    # 6. STARBOARD MODULE (+X: LOGISTICS & DOCKING BAY)
    # ----------------------------------------------------
    # Starboard Hangar / Cargo Bay Block
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(8.4, 0, 0.8))
    stbd_block = bpy.context.active_object
    stbd_block.name = "Starboard_Docking_Bay"
    stbd_block.scale = (3.6, 3.2, 1.8)
    stbd_block.data.materials.append(mat_orange)
    apply_bevel_and_normals(stbd_block, 0.05, 3)
    
    # Open Recessed Hangar Opening Frame
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(10.0, 0, 0.8))
    stbd_door = bpy.context.active_object
    stbd_door.name = "Hangar_Door_Frame"
    stbd_door.scale = (0.6, 2.4, 1.3)
    stbd_door.data.materials.append(mat_dark)
    apply_bevel_and_normals(stbd_door, 0.03, 3)
    
    # Internal Runway Guide Lights
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(10.05, 0, 0.8))
    stbd_lights = bpy.context.active_object
    stbd_lights.scale = (0.2, 2.2, 1.1)
    stbd_lights.data.materials.append(mat_emissive_yellow)

    # Cargo Crane Gantry Arm
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(8.4, 1.8, 1.8))
    crane = bpy.context.active_object
    crane.scale = (0.3, 1.8, 0.3)
    crane.data.materials.append(mat_gold)
    apply_bevel_and_normals(crane, 0.02, 2)

    # ----------------------------------------------------
    # 7. EXTRA SCENE LIGHTS & LIGHTING SETUP
    # ----------------------------------------------------
    # Key Sun Light (Warm White)
    sun_data = bpy.data.lights.new(name="Sun_Key_Data", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.96, 0.90)
    sun_obj = bpy.data.objects.new(name="Sun_Key", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(45), math.radians(30), math.radians(-35))
    main_collection.objects.link(sun_obj)
    
    # Fill Area Light (Soft Cool Cyan/Blue)
    fill_data = bpy.data.lights.new(name="Fill_Light_Data", type='AREA')
    fill_data.energy = 220.0
    fill_data.color = (0.65, 0.82, 1.0)
    fill_data.size = 12.0
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    fill_obj.location = (-15.0, 15.0, 10.0)
    fill_obj.rotation_euler = (math.radians(40), math.radians(-20), math.radians(130))
    main_collection.objects.link(fill_obj)
    
    # Rim Back Light (Gold Accent Rim)
    rim_data = bpy.data.lights.new(name="Rim_Light_Data", type='SUN')
    rim_data.energy = 3.0
    rim_data.color = (1.0, 0.82, 0.45)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.rotation_euler = (math.radians(-60), math.radians(-40), math.radians(140))
    main_collection.objects.link(rim_obj)

    # ----------------------------------------------------
    # 8. CAMERA SETUP (EXACT TASK SPECIFICATIONS)
    # Camera at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
    # ----------------------------------------------------
    cam_data = bpy.data.cameras.new(name="Studio_Camera_Data")
    cam_data.lens = 70.0
    cam_obj = bpy.data.objects.new(name="Studio_Camera", object_data=cam_data)
    cam_obj.location = (18.0, -22.0, 14.0)
    
    # Direction vector calculation from camera to target (0, 0, 1.0)
    target_loc = mathutils.Vector((0.0, 0.0, 1.0))
    dir_vec = target_loc - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    main_collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    
    # World Background Shading
    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("World")
        bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = hex_to_rgb("#0B0E14")
        bg_node.inputs['Strength'].default_value = 0.5

    # Render settings
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 128
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    
    # Render preview path
    preview_path = r"E:\naves mmo\blender\atmospheric_research_city_preview.png"
    scene.render.filepath = preview_path
    
    print("Building scene complete. Starting render...")
    bpy.ops.render.render(write_still=True)
    print(f"Render preview saved to {preview_path}")

    # Export GLB path
    glb_path = r"E:\naves mmo\client\assets\atmospheric_research_city.glb"
    print(f"Exporting GLB to {glb_path}...")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        export_apply=True
    )
    print("GLB export complete.")

if __name__ == "__main__":
    build_atmospheric_research_city()
