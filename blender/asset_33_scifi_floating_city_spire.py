import bpy
import math
import os
from mathutils import Vector, Euler, Matrix

def build_asset_33():
    # Reset scene
    bpy.ops.wm.read_factory_settings(use_empty=True)
    
    # Create scene collection
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.length_unit = 'METERS'

    # Color Helper
    def hex_to_rgb(hex_str, alpha=1.0):
        hex_str = hex_str.lstrip('#')
        r = int(hex_str[0:2], 16) / 255.0
        g = int(hex_str[2:4], 16) / 255.0
        b = int(hex_str[4:6], 16) / 255.0
        return (r**2.2, g**2.2, b**2.2, alpha)

    # Material Creator
    def create_mat(name, color_hex, metallic=0.1, roughness=0.4, emission_hex=None, emission_strength=1.0, transmission=0.0):
        mat = bpy.data.materials.new(name=name)
        mat.use_nodes = True
        nodes = mat.node_tree.nodes
        bsdf = nodes.get("Principled BSDF")
        
        col = hex_to_rgb(color_hex)
        if "Base Color" in bsdf.inputs:
            bsdf.inputs["Base Color"].default_value = col
        if "Metallic" in bsdf.inputs:
            bsdf.inputs["Metallic"].default_value = metallic
        if "Roughness" in bsdf.inputs:
            bsdf.inputs["Roughness"].default_value = roughness
            
        if emission_hex:
            e_col = hex_to_rgb(emission_hex)
            if "Emission Color" in bsdf.inputs:
                bsdf.inputs["Emission Color"].default_value = e_col
            elif "Emission" in bsdf.inputs:
                bsdf.inputs["Emission"].default_value = e_col
            if "Emission Strength" in bsdf.inputs:
                bsdf.inputs["Emission Strength"].default_value = emission_strength
                
        if transmission > 0.0:
            if "Transmission Weight" in bsdf.inputs:
                bsdf.inputs["Transmission Weight"].default_value = transmission
            elif "Transmission" in bsdf.inputs:
                bsdf.inputs["Transmission"].default_value = transmission
                
        return mat

    # Create Core Materials
    mat_orange = create_mat("Mat_OrangePanel", "#D9541D", metallic=0.2, roughness=0.35)
    mat_graphite = create_mat("Mat_GraphiteChassis", "#373D45", metallic=0.6, roughness=0.4)
    mat_dark_metal = create_mat("Mat_DarkMetal", "#1E2228", metallic=0.85, roughness=0.3)
    mat_hazard_yellow = create_mat("Mat_HazardYellow", "#F4B323", metallic=0.1, roughness=0.4)
    mat_hazard_black = create_mat("Mat_HazardBlack", "#1A1A1A", metallic=0.3, roughness=0.5)
    mat_window = create_mat("Mat_EmissiveWindow", "#FFE57F", metallic=0.0, roughness=0.2, emission_hex="#FFE57F", emission_strength=8.0)
    mat_cyan = create_mat("Mat_EmissiveCyan", "#00E5FF", metallic=0.0, roughness=0.1, emission_hex="#00E5FF", emission_strength=12.0)
    mat_red = create_mat("Mat_EmissiveRed", "#FF2A2A", metallic=0.0, roughness=0.1, emission_hex="#FF2A2A", emission_strength=10.0)
    mat_glass = create_mat("Mat_Glass", "#88C5E8", metallic=0.1, roughness=0.08, transmission=0.85)
    mat_helipad_deck = create_mat("Mat_HelipadDeck", "#22262C", metallic=0.3, roughness=0.6)
    mat_helipad_white = create_mat("Mat_HelipadWhite", "#FFFFFF", metallic=0.1, roughness=0.3)

    # Mesh Helper Functions
    def add_mesh_obj(name, mesh_data):
        obj = bpy.data.objects.new(name, mesh_data)
        bpy.context.collection.objects.link(obj)
        return obj

    def assign_mat(obj, mat):
        if not obj.data.materials:
            obj.data.materials.append(mat)
        else:
            obj.data.materials[0] = mat

    def apply_bevel(obj, width=0.04, segments=3):
        bev = obj.modifiers.new(name="Bevel", type='BEVEL')
        bev.width = width
        bev.segments = segments
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(40)
        
        wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn.keep_sharp = True

    # Main Collection
    root_obj = bpy.data.objects.new("Torre_Flotante_Asset_33", None)
    bpy.context.collection.objects.link(root_obj)

    # ---------------------------------------------------------
    # 1. BASE HULL PLATFORM & VTOL ENGINES
    # ---------------------------------------------------------
    # Floating Base Platform
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=6.2, depth=1.8, location=(0, 0, -3.4))
    base_hull = bpy.context.active_object
    base_hull.name = "Base_Hull"
    base_hull.parent = root_obj
    assign_mat(base_hull, mat_graphite)
    apply_bevel(base_hull, width=0.05)

    # Base Bottom Inset Ring
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.5, depth=0.8, location=(0, 0, -4.5))
    base_bottom = bpy.context.active_object
    base_bottom.name = "Base_Bottom_Plate"
    base_bottom.parent = root_obj
    assign_mat(base_bottom, mat_dark_metal)

    # Central VTOL Heavy Nozzle
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=2.4, radius2=1.4, depth=1.6, location=(0, 0, -5.2))
    central_nozzle = bpy.context.active_object
    central_nozzle.name = "Central_VTOL_Nozzle"
    central_nozzle.parent = root_obj
    assign_mat(central_nozzle, mat_dark_metal)

    # Central Thruster Inner Emission Disk
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.3, depth=0.1, location=(0, 0, -5.9))
    central_glow = bpy.context.active_object
    central_glow.name = "Central_VTOL_Glow"
    central_glow.parent = root_obj
    assign_mat(central_glow, mat_cyan)

    # Central Thruster Point Light
    light_data_c = bpy.data.lights.new(name="Light_Central_VTOL", type='POINT')
    light_data_c.color = (0.0, 0.8, 1.0)
    light_data_c.energy = 800.0
    light_data_c.shadow_soft_size = 0.5
    light_obj_c = bpy.data.objects.new(name="Light_Central_VTOL", object_data=light_data_c)
    light_obj_c.location = (0, 0, -6.5)
    light_obj_c.parent = root_obj
    bpy.context.collection.objects.link(light_obj_c)

    # 4 Corner VTOL Thrusters
    corner_coords = [(-4.6, -4.6), (4.6, -4.6), (4.6, 4.6), (-4.6, 4.6)]
    for i, (cx, cy) in enumerate(corner_coords):
        # Heavy Outrigger Arm
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx*0.65, cy*0.65, -3.4))
        pylon = bpy.context.active_object
        pylon.scale = (1.8, 1.8, 0.8)
        pylon.name = f"VTOL_Pylon_{i+1}"
        pylon.parent = root_obj
        assign_mat(pylon, mat_graphite)
        apply_bevel(pylon, width=0.03)

        # Thruster Nacelle Housing
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.2, depth=2.4, location=(cx, cy, -3.8))
        nacelle = bpy.context.active_object
        nacelle.name = f"VTOL_Nacelle_{i+1}"
        nacelle.parent = root_obj
        assign_mat(nacelle, mat_graphite)
        apply_bevel(nacelle, width=0.04)

        # Hazard Ring around housing
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.24, depth=0.5, location=(cx, cy, -3.8))
        hazard_ring = bpy.context.active_object
        hazard_ring.name = f"VTOL_HazardRing_{i+1}"
        hazard_ring.parent = root_obj
        assign_mat(hazard_ring, mat_hazard_yellow)

        # Hazard Black Stripes (accent ring)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.25, depth=0.25, location=(cx, cy, -3.8))
        stripe_ring = bpy.context.active_object
        stripe_ring.name = f"VTOL_StripeRing_{i+1}"
        stripe_ring.parent = root_obj
        assign_mat(stripe_ring, mat_hazard_black)

        # Top Intake Grid
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=1.0, depth=0.15, location=(cx, cy, -2.55))
        intake = bpy.context.active_object
        intake.name = f"VTOL_Intake_{i+1}"
        intake.parent = root_obj
        assign_mat(intake, mat_dark_metal)

        # Lower Thrust Nozzle Bell
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=1.1, radius2=0.8, depth=0.8, location=(cx, cy, -5.2))
        nozzle = bpy.context.active_object
        nozzle.name = f"VTOL_Nozzle_{i+1}"
        nozzle.parent = root_obj
        assign_mat(nozzle, mat_dark_metal)

        # Inner Glow Core
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.75, depth=0.1, location=(cx, cy, -5.55))
        glow_disk = bpy.context.active_object
        glow_disk.name = f"VTOL_GlowDisk_{i+1}"
        glow_disk.parent = root_obj
        assign_mat(glow_disk, mat_cyan)

        # Point Light under each thruster
        l_data = bpy.data.lights.new(name=f"Light_VTOL_{i+1}", type='POINT')
        l_data.color = (0.0, 0.85, 1.0)
        l_data.energy = 500.0
        l_data.shadow_soft_size = 0.4
        l_obj = bpy.data.objects.new(name=f"Light_VTOL_{i+1}", object_data=l_data)
        l_obj.location = (cx, cy, -6.0)
        l_obj.parent = root_obj
        bpy.context.collection.objects.link(l_obj)

    # ---------------------------------------------------------
    # 2. 5-TIER STEPPED CENTRAL SPIRE TOWER
    # ---------------------------------------------------------
    # TIER 1: Industrial Base Module (Z = -2.5 to 2.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.8, depth=4.5, location=(0, 0, -0.25))
    tier1 = bpy.context.active_object
    tier1.name = "Spire_Tier1_Base"
    tier1.parent = root_obj
    assign_mat(tier1, mat_orange)
    apply_bevel(tier1, width=0.04)

    # Tier 1 Corner Pillars
    for angle in [45, 135, 225, 315]:
        rad = math.radians(angle)
        px = 4.6 * math.cos(rad)
        py = 4.6 * math.sin(rad)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, -0.25))
        pillar = bpy.context.active_object
        pillar.scale = (0.6, 0.6, 4.6)
        pillar.rotation_euler = (0, 0, rad)
        pillar.name = f"Tier1_Pillar_{angle}"
        pillar.parent = root_obj
        assign_mat(pillar, mat_graphite)

    # Tier 1 Windows & Louvers
    for i in range(4):
        ang = math.radians(i * 90)
        wx = 4.4 * math.cos(ang)
        wy = 4.4 * math.sin(ang)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, 0.2))
        win = bpy.context.active_object
        win.scale = (0.2, 2.2, 0.4)
        win.rotation_euler = (0, 0, ang)
        win.name = f"Tier1_Window_{i+1}"
        win.parent = root_obj
        assign_mat(win, mat_window)

    # TIER 2: Lower Spire Module (Z = 2.0 to 6.5)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=4.0, radius2=3.4, depth=4.5, location=(0, 0, 4.25))
    tier2 = bpy.context.active_object
    tier2.name = "Spire_Tier2"
    tier2.parent = root_obj
    assign_mat(tier2, mat_orange)
    apply_bevel(tier2, width=0.04)

    # Tier 2 Structural Vertical Ribs
    for i in range(8):
        ang = math.radians(i * 45 + 22.5)
        rx = 3.65 * math.cos(ang)
        ry = 3.65 * math.sin(ang)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, ry, 4.25))
        rib = bpy.context.active_object
        rib.scale = (0.25, 0.35, 4.5)
        rib.rotation_euler = (0, 0, ang)
        rib.name = f"Tier2_Rib_{i+1}"
        rib.parent = root_obj
        assign_mat(rib, mat_graphite)

    # Tier 2 Double Level Emissive Windows
    for level, z_pos in enumerate([3.2, 5.2]):
        for i in range(4):
            ang = math.radians(i * 90 + 45)
            wx = 3.6 * math.cos(ang)
            wy = 3.6 * math.sin(ang)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, z_pos))
            w = bpy.context.active_object
            w.scale = (0.15, 1.8, 0.5)
            w.rotation_euler = (0, 0, ang)
            w.name = f"Tier2_Win_L{level}_{i+1}"
            w.parent = root_obj
            assign_mat(w, mat_window)

    # TIER 3: Mid Spire & Glass Staircase Core (Z = 6.5 to 11.0)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=3.3, radius2=2.8, depth=4.5, location=(0, 0, 8.75))
    tier3 = bpy.context.active_object
    tier3.name = "Spire_Tier3"
    tier3.parent = root_obj
    assign_mat(tier3, mat_graphite)
    apply_bevel(tier3, width=0.04)

    # Tier 3 Orange Armor Plates
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=3.35, radius2=2.85, depth=2.0, location=(0, 0, 8.0))
    t3_armor = bpy.context.active_object
    t3_armor.name = "Tier3_ArmorPlate"
    t3_armor.parent = root_obj
    assign_mat(t3_armor, mat_orange)

    # EXTERNAL GLASS ZIGZAG STAIRCASE UNIT
    # 3 diagonal glass tube segments spiraling along outer front-left face
    stair_pts = [
        (-2.2, -2.2, 6.8),
        (-2.8, -1.2, 8.2),
        (-2.2, -2.2, 9.6),
        (-2.8, -1.2, 11.0)
    ]
    for idx in range(len(stair_pts)-1):
        p1 = Vector(stair_pts[idx])
        p2 = Vector(stair_pts[idx+1])
        mid = (p1 + p2) * 0.5
        vec = p2 - p1
        length = vec.length
        
        # Diagonal Glass Enclosure
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=mid)
        glass_seg = bpy.context.active_object
        glass_seg.scale = (0.7, 0.7, length)
        # Orient cube along vector
        rot_quad = vec.to_track_quat('Z', 'Y')
        glass_seg.rotation_euler = rot_quad.to_euler()
        glass_seg.name = f"Glass_Staircase_Seg_{idx+1}"
        glass_seg.parent = root_obj
        assign_mat(glass_seg, mat_glass)
        apply_bevel(glass_seg, width=0.02)

        # Internal Stair Step Plate
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=mid)
        step_plate = bpy.context.active_object
        step_plate.scale = (0.55, 0.55, length*0.9)
        step_plate.rotation_euler = rot_quad.to_euler()
        step_plate.name = f"Stair_Steps_{idx+1}"
        step_plate.parent = root_obj
        assign_mat(step_plate, mat_window)

    # Staircase Interior Warm Point Light
    stair_light_data = bpy.data.lights.new(name="Light_Staircase", type='POINT')
    stair_light_data.color = (1.0, 0.85, 0.4)
    stair_light_data.energy = 400.0
    stair_light_obj = bpy.data.objects.new(name="Light_Staircase", object_data=stair_light_data)
    stair_light_obj.location = (-2.5, -1.8, 8.8)
    stair_light_obj.parent = root_obj
    bpy.context.collection.objects.link(stair_light_obj)

    # TIER 4: Helipad Junction & Control Deck (Z = 11.0 to 15.0)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=2.7, radius2=2.2, depth=4.0, location=(0, 0, 13.0))
    tier4 = bpy.context.active_object
    tier4.name = "Spire_Tier4_ControlDeck"
    tier4.parent = root_obj
    assign_mat(tier4, mat_orange)
    apply_bevel(tier4, width=0.04)

    # Angled Panoramic Windows around Control Deck
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=2.75, depth=0.8, location=(0, 0, 13.8))
    control_win = bpy.context.active_object
    control_win.name = "ControlDeck_Windows"
    control_win.parent = root_obj
    assign_mat(control_win, mat_window)

    # TIER 5: Upper Spire Crown (Z = 15.0 to 19.0)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=2.0, radius2=1.0, depth=4.0, location=(0, 0, 17.0))
    tier5 = bpy.context.active_object
    tier5.name = "Spire_Tier5_Crown"
    tier5.parent = root_obj
    assign_mat(tier5, mat_graphite)
    apply_bevel(tier5, width=0.04)

    # Tier 5 Orange Accent Bands
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=1.8, radius2=1.4, depth=1.5, location=(0, 0, 16.5))
    t5_band = bpy.context.active_object
    t5_band.name = "Tier5_OrangeBand"
    t5_band.parent = root_obj
    assign_mat(t5_band, mat_orange)

    # TELECOM ANTENNA NEEDLE (Z = 19.0 to 26.0)
    # Main Needle Shaft
    bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.8, radius2=0.05, depth=7.0, location=(0, 0, 22.5))
    needle = bpy.context.active_object
    needle.name = "Telecom_Antenna_Needle"
    needle.parent = root_obj
    assign_mat(needle, mat_dark_metal)

    # Satellite Dish Transmitters on Needle
    dish_angles = [60, 240]
    for d_idx, d_ang in enumerate(dish_angles):
        rad = math.radians(d_ang)
        dx = 0.9 * math.cos(rad)
        dy = 0.9 * math.sin(rad)
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.6, radius2=0.0, depth=0.3, location=(dx, dy, 20.5))
        dish = bpy.context.active_object
        dish.rotation_euler = (math.radians(70), 0, rad)
        dish.name = f"Satellite_Dish_{d_idx+1}"
        dish.parent = root_obj
        assign_mat(dish, mat_graphite)

    # Top Beacon Blinking Red Light
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(0, 0, 26.0))
    beacon = bpy.context.active_object
    beacon.name = "Telecom_Beacon_Light"
    beacon.parent = root_obj
    assign_mat(beacon, mat_red)

    b_light_data = bpy.data.lights.new(name="Light_Beacon", type='POINT')
    b_light_data.color = (1.0, 0.1, 0.1)
    b_light_data.energy = 600.0
    b_light_obj = bpy.data.objects.new(name="Light_Beacon", object_data=b_light_data)
    b_light_obj.location = (0, 0, 26.2)
    b_light_obj.parent = root_obj
    bpy.context.collection.objects.link(b_light_obj)

    # ---------------------------------------------------------
    # 3. CANTILEVERED HELIPAD DECK IN 'H' (Upper Level)
    # ---------------------------------------------------------
    # Outrigger Support Truss Beams extending to front-right (X=4.2, Y=-2.5, Z=13.0)
    helipad_center = Vector((4.2, -2.5, 12.8))

    # Heavy Cantilever Beam
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.1, -1.25, 12.4))
    cant_beam = bpy.context.active_object
    cant_beam.scale = (4.5, 0.8, 0.6)
    cant_beam.rotation_euler = (0, math.radians(-10), math.radians(-30))
    cant_beam.name = "Helipad_Cantilever_Beam"
    cant_beam.parent = root_obj
    assign_mat(cant_beam, mat_dark_metal)
    apply_bevel(cant_beam, width=0.03)

    # Diagonal Under-Support Strut
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.3, -1.35, 11.2))
    strut = bpy.context.active_object
    strut.scale = (4.2, 0.5, 0.4)
    strut.rotation_euler = (0, math.radians(22), math.radians(-30))
    strut.name = "Helipad_Under_Strut"
    strut.parent = root_obj
    assign_mat(strut, mat_graphite)

    # Helipad Main Deck (Octagonal Plate)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.2, depth=0.5, location=helipad_center)
    pad_deck = bpy.context.active_object
    pad_deck.name = "Helipad_Deck_Plate"
    pad_deck.parent = root_obj
    assign_mat(pad_deck, mat_helipad_deck)
    apply_bevel(pad_deck, width=0.04)

    # Painted Yellow Landing Circle Ring (flush geometry)
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=3.2, depth=0.52, location=helipad_center)
    yellow_ring_outer = bpy.context.active_object
    yellow_ring_outer.name = "Helipad_YellowRing_Outer"
    yellow_ring_outer.parent = root_obj
    assign_mat(yellow_ring_outer, mat_hazard_yellow)

    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=2.7, depth=0.54, location=helipad_center)
    yellow_ring_inner = bpy.context.active_object
    yellow_ring_inner.name = "Helipad_YellowRing_Inner"
    yellow_ring_inner.parent = root_obj
    assign_mat(yellow_ring_inner, mat_helipad_deck)

    # EMBEDDED WHITE "H" LOGO GEOMETRY
    # Left vertical leg of H
    h_pos = helipad_center + Vector((0, 0, 0.28))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=h_pos + Vector((-0.8, 0, 0)))
    h_leg1 = bpy.context.active_object
    h_leg1.scale = (0.4, 2.2, 0.05)
    h_leg1.name = "Helipad_H_Leg1"
    h_leg1.parent = root_obj
    assign_mat(h_leg1, mat_helipad_white)

    # Right vertical leg of H
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=h_pos + Vector((0.8, 0, 0)))
    h_leg2 = bpy.context.active_object
    h_leg2.scale = (0.4, 2.2, 0.05)
    h_leg2.name = "Helipad_H_Leg2"
    h_leg2.parent = root_obj
    assign_mat(h_leg2, mat_helipad_white)

    # Center crossbar of H
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=h_pos)
    h_bar = bpy.context.active_object
    h_bar.scale = (1.6, 0.4, 0.05)
    h_bar.name = "Helipad_H_Crossbar"
    h_bar.parent = root_obj
    assign_mat(h_bar, mat_helipad_white)

    # Perimeter Floodlights & Safety Net Beacons around Helipad
    for p_i in range(8):
        p_ang = math.radians(p_i * 45 + 22.5)
        px = helipad_center.x + 4.1 * math.cos(p_ang)
        py = helipad_center.y + 4.1 * math.sin(p_ang)
        pz = helipad_center.z + 0.35
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=(px, py, pz))
        h_light = bpy.context.active_object
        h_light.name = f"Helipad_Beacon_{p_i+1}"
        h_light.parent = root_obj
        assign_mat(h_light, mat_cyan if p_i % 2 == 0 else mat_hazard_yellow)

    # ---------------------------------------------------------
    # 4. LATERAL OUTRIGGER ARMS (LEFT & RIGHT)
    # ---------------------------------------------------------
    # LEFT OUTRIGGER: Docked Utility Exploration Craft
    left_arm_pos = Vector((-4.5, 0.5, 7.5))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-3.0, 0.3, 7.5))
    l_arm = bpy.context.active_object
    l_arm.scale = (3.2, 0.7, 0.5)
    l_arm.name = "Outrigger_Arm_Left"
    l_arm.parent = root_obj
    assign_mat(l_arm, mat_graphite)
    apply_bevel(l_arm, width=0.03)

    # Docking Platform
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=2.2, depth=0.4, location=left_arm_pos)
    dock_pad = bpy.context.active_object
    dock_pad.name = "Docking_Pad_Left"
    dock_pad.parent = root_obj
    assign_mat(dock_pad, mat_dark_metal)

    # DOCKED UTILITY EXPLORATION CRAFT (Scout Shuttle)
    shuttle_pos = left_arm_pos + Vector((0, 0, 0.8))
    # Shuttle Main Fuselage
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.9, depth=2.8, location=shuttle_pos)
    shuttle_body = bpy.context.active_object
    shuttle_body.rotation_euler = (math.radians(90), 0, math.radians(45))
    shuttle_body.name = "Shuttle_Fuselage"
    shuttle_body.parent = root_obj
    assign_mat(shuttle_body, mat_orange)
    apply_bevel(shuttle_body, width=0.03)

    # Cockpit Canopy Glass
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.7, location=shuttle_pos + Vector((0, -0.9, 0.3)))
    canopy = bpy.context.active_object
    canopy.scale = (0.8, 1.2, 0.6)
    canopy.name = "Shuttle_Cockpit_Canopy"
    canopy.parent = root_obj
    assign_mat(canopy, mat_glass)

    # Shuttle Delta Wings
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=shuttle_pos + Vector((0, 0.2, 0)))
    wings = bpy.context.active_object
    wings.scale = (2.6, 1.2, 0.12)
    wings.name = "Shuttle_Wings"
    wings.parent = root_obj
    assign_mat(wings, mat_graphite)

    # Shuttle Twin Rear Thrusters with Cyan Emission
    for s_side in [-0.5, 0.5]:
        t_pos = shuttle_pos + Vector((s_side, 1.3, 0))
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.3, depth=0.6, location=t_pos)
        s_thr = bpy.context.active_object
        s_thr.rotation_euler = (math.radians(90), 0, 0)
        s_thr.name = f"Shuttle_Thruster_{s_side}"
        s_thr.parent = root_obj
        assign_mat(s_thr, mat_dark_metal)

        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.22, depth=0.05, location=t_pos + Vector((0, 0.3, 0)))
        s_glow = bpy.context.active_object
        s_glow.rotation_euler = (math.radians(90), 0, 0)
        s_glow.name = f"Shuttle_Glow_{s_side}"
        s_glow.parent = root_obj
        assign_mat(s_glow, mat_cyan)

    # RIGHT OUTRIGGER: Power Reactor Module & 4 Propulsion Thrusters
    right_arm_pos = Vector((4.5, -0.5, 7.5))
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(3.0, -0.3, 7.5))
    r_arm = bpy.context.active_object
    r_arm.scale = (3.2, 0.7, 0.5)
    r_arm.name = "Outrigger_Arm_Right"
    r_arm.parent = root_obj
    assign_mat(r_arm, mat_graphite)
    apply_bevel(r_arm, width=0.03)

    # Power Reactor Cylinder Body
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.1, depth=3.6, location=right_arm_pos)
    reactor = bpy.context.active_object
    reactor.rotation_euler = (math.radians(90), 0, 0)
    reactor.name = "Power_Reactor_Pod"
    reactor.parent = root_obj
    assign_mat(reactor, mat_graphite)
    apply_bevel(reactor, width=0.04)

    # Glowing Reactor Energy Rings around cylinder
    for r_z in [-1.0, 0.0, 1.0]:
        bpy.ops.mesh.primitive_torus_add(major_radius=1.15, minor_radius=0.08, location=right_arm_pos + Vector((0, r_z, 0)))
        ring = bpy.context.active_object
        ring.rotation_euler = (math.radians(90), 0, 0)
        ring.name = f"Reactor_EnergyRing_{r_z}"
        ring.parent = root_obj
        assign_mat(ring, mat_cyan)

    # 4 Rear/Side Propulsion Thrusters (Quad Cluster) on Power Module
    for r_x in [-0.55, 0.55]:
        for r_z in [-0.55, 0.55]:
            p_thr_pos = right_arm_pos + Vector((r_x, 1.85, r_z))
            bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.4, radius2=0.25, depth=0.7, location=p_thr_pos)
            p_thr = bpy.context.active_object
            p_thr.rotation_euler = (math.radians(-90), 0, 0)
            p_thr.name = f"Reactor_Thruster_{r_x}_{r_z}"
            p_thr.parent = root_obj
            assign_mat(p_thr, mat_dark_metal)

            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.28, depth=0.05, location=p_thr_pos + Vector((0, 0.35, 0)))
            p_glow = bpy.context.active_object
            p_glow.rotation_euler = (math.radians(-90), 0, 0)
            p_glow.name = f"Reactor_Glow_{r_x}_{r_z}"
            p_glow.parent = root_obj
            assign_mat(p_glow, mat_cyan)

    # ---------------------------------------------------------
    # 5. LIGHTING & CAMERA SETUP FOR PREVIEW RENDER
    # ---------------------------------------------------------
    # Key Light (Sun)
    sun_data = bpy.data.lights.new(name="Sun_KeyLight", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.95, 0.88)
    sun_obj = bpy.data.objects.new(name="Sun_KeyLight", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(45), math.radians(25), math.radians(-50))
    bpy.context.collection.objects.link(sun_obj)

    # Fill Light (Cool Sky Light)
    fill_data = bpy.data.lights.new(name="Fill_SkyLight", type='SUN')
    fill_data.energy = 1.8
    fill_data.color = (0.65, 0.8, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_SkyLight", object_data=fill_data)
    fill_obj.rotation_euler = (math.radians(-30), math.radians(-40), math.radians(120))
    bpy.context.collection.objects.link(fill_obj)

    # Rim Accent Light
    rim_data = bpy.data.lights.new(name="Rim_Light", type='POINT')
    rim_data.energy = 1200.0
    rim_data.color = (1.0, 0.6, 0.3)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = (-15.0, 18.0, 20.0)
    bpy.context.collection.objects.link(rim_obj)

    # CAMERA SETUP
    cam_data = bpy.data.cameras.new(name="Camera")
    cam_data.lens = 28.0
    cam_data.clip_start = 0.1
    cam_data.clip_end = 500.0
    cam_obj = bpy.data.objects.new(name="Camera", object_data=cam_data)
    
    # Exact specs requirement: Camera at (28.0, -34.0, 22.0) pointing at (0, 0, 3.0)
    cam_loc = Vector((28.0, -34.0, 22.0))
    target_loc = Vector((0.0, 0.0, 3.0))
    cam_obj.location = cam_loc
    
    # Calculate orientation vector towards target
    dir_vec = target_loc - cam_loc
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    bpy.context.collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Ground Studio Base Plane (dark background far below)
    bpy.ops.mesh.primitive_plane_add(size=300.0, location=(0, 0, -20.0))
    ground = bpy.context.active_object
    ground.name = "Studio_Ground"
    assign_mat(ground, create_mat("Mat_StudioGround", "#101216", metallic=0.0, roughness=0.9))

    # Render settings
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    print("Torre Flotante Atmosférica asset 33 built successfully.")

build_asset_33()

# ---------------------------------------------------------
# EXPORT & RENDER
# ---------------------------------------------------------
glb_out_path = r"E:\naves mmo\client\assets\scifi_floating_city_spire.glb"
preview_png_path = r"E:\naves mmo\blender\scifi_floating_city_spire_preview.png"

# Ensure output folders exist
os.makedirs(os.path.dirname(glb_out_path), exist_ok=True)
os.makedirs(os.path.dirname(preview_png_path), exist_ok=True)

# Export GLB
print(f"Exporting GLB to: {glb_out_path}")
bpy.ops.export_scene.gltf(
    filepath=glb_out_path,
    export_format='GLB',
    use_selection=False,
    export_apply=True
)

# Render PNG Preview
print(f"Rendering preview PNG to: {preview_png_path}")
bpy.context.scene.render.filepath = preview_png_path
bpy.ops.render.render(write_still=True)
print("Rendering completed!")
