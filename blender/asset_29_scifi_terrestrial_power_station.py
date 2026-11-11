import bpy
import math
import os

# Clean existing scene completely
bpy.ops.wm.read_factory_settings(use_empty=True)

# ----------------------------------------------------
# Helper Functions & Color Conversions
# ----------------------------------------------------
def srgb_to_linearrgb(c):
    if c <= 0.04045:
        return c / 12.92
    else:
        return ((c + 0.055) / 1.055) ** 2.4

def hex_to_rgba(hex_str, alpha=1.0):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (srgb_to_linearrgb(r), srgb_to_linearrgb(g), srgb_to_linearrgb(b), alpha)

# Colors according to specs:
# 1. Industrial Orange: #E85D17
# 2. Graphite Chassis: #363C44
# 3. Hazard Yellow: #F5B000
# 4. Hazard Black: #1A1A1A
# 5. Neon Green Emissive: #00FF66 (Strength 12.0+)
# 6. Dark Steel: #2B3036
# 7. Light Metal / Steel: #6C757D
COLOR_ORANGE = hex_to_rgba("E85D17")
COLOR_GRAPHITE = hex_to_rgba("363C44")
COLOR_HAZARD_YELLOW = hex_to_rgba("F5B000")
COLOR_HAZARD_BLACK = hex_to_rgba("1A1A1A")
COLOR_NEON_GREEN = hex_to_rgba("00FF66")
COLOR_DARK_STEEL = hex_to_rgba("2B3036")
COLOR_LIGHT_STEEL = hex_to_rgba("6C757D")
COLOR_RED_EMIT = hex_to_rgba("FF2200")

# Material Creation
def create_materials():
    mats = {}
    
    # 1. Industrial Orange (#E85D17)
    m_orange = bpy.data.materials.new(name="Mat_Industrial_Orange")
    bsdf = m_orange.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_ORANGE
    bsdf.inputs["Metallic"].default_value = 0.35
    bsdf.inputs["Roughness"].default_value = 0.30
    mats["Orange"] = m_orange

    # 2. Graphite Chassis (#363C44) with Micro-Noise PBR
    m_graphite = bpy.data.materials.new(name="Mat_Graphite_Chassis")
    bsdf = m_graphite.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_GRAPHITE
    bsdf.inputs["Metallic"].default_value = 0.85
    bsdf.inputs["Roughness"].default_value = 0.32
    
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 50.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.04
    links.new(noise.outputs["Factor"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mats["Graphite"] = m_graphite

    # 3. Hazard Yellow (#F5B000)
    m_hazard_y = bpy.data.materials.new(name="Mat_Hazard_Yellow")
    bsdf = m_hazard_y.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_HAZARD_YELLOW
    bsdf.inputs["Metallic"].default_value = 0.20
    bsdf.inputs["Roughness"].default_value = 0.35
    mats["Hazard_Yellow"] = m_hazard_y

    # 4. Hazard Black (#1A1A1A)
    m_hazard_b = bpy.data.materials.new(name="Mat_Hazard_Black")
    bsdf = m_hazard_b.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_HAZARD_BLACK
    bsdf.inputs["Metallic"].default_value = 0.60
    bsdf.inputs["Roughness"].default_value = 0.45
    mats["Hazard_Black"] = m_hazard_b

    # 5. Neon Green Coolant Fluid Emissive (#00FF66, Strength 15.0)
    m_green_emit = bpy.data.materials.new(name="Mat_Green_Coolant_Emit")
    bsdf = m_green_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_NEON_GREEN
    bsdf.inputs["Emission Color"].default_value = COLOR_NEON_GREEN
    bsdf.inputs["Emission Strength"].default_value = 15.0
    mats["Green_Emit"] = m_green_emit

    # 6. Coolant Canister Glass (Transparent Polycarbonate)
    m_glass = bpy.data.materials.new(name="Mat_Coolant_Glass")
    bsdf = m_glass.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.80, 0.98, 0.90, 0.3)
    bsdf.inputs["Roughness"].default_value = 0.08
    bsdf.inputs["Transmission Weight"].default_value = 0.90
    bsdf.inputs["IOR"].default_value = 1.48
    mats["Glass"] = m_glass

    # 7. Dark Steel (#2B3036)
    m_dark_steel = bpy.data.materials.new(name="Mat_Dark_Steel")
    bsdf = m_dark_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_DARK_STEEL
    bsdf.inputs["Metallic"].default_value = 0.90
    bsdf.inputs["Roughness"].default_value = 0.35
    mats["Dark_Steel"] = m_dark_steel

    # 8. Light Steel (#6C757D)
    m_light_steel = bpy.data.materials.new(name="Mat_Light_Steel")
    bsdf = m_light_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_LIGHT_STEEL
    bsdf.inputs["Metallic"].default_value = 0.88
    bsdf.inputs["Roughness"].default_value = 0.28
    mats["Light_Steel"] = m_light_steel

    # 9. Red Light Emissive (#FF2200)
    m_red_emit = bpy.data.materials.new(name="Mat_Red_Emit")
    bsdf = m_red_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_RED_EMIT
    bsdf.inputs["Emission Color"].default_value = COLOR_RED_EMIT
    bsdf.inputs["Emission Strength"].default_value = 12.0
    mats["Red_Emit"] = m_red_emit

    return mats

MATS = create_materials()

def apply_bevel(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.harden_normals = True

def apply_weighted_normal(obj):
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def assign_material(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)

# ----------------------------------------------------
# 1. Platform Foundation & Ground Base
# ----------------------------------------------------
def build_base_platform():
    # Octagonal Main Platform Base
    bpy.ops.mesh.primitive_cylinder_add(radius=9.2, depth=0.5, vertices=8, location=(0, 0, 0.25))
    plat = bpy.context.active_object
    plat.name = "Platform_Base"
    plat.rotation_euler.z = math.radians(22.5) # Align edges cleanly
    assign_material(plat, MATS["Dark_Steel"])
    apply_bevel(plat, width=0.05, segments=3)
    apply_weighted_normal(plat)

    # Perimeter Hazard Border Trim
    bpy.ops.mesh.primitive_cylinder_add(radius=9.4, depth=0.15, vertices=8, location=(0, 0, 0.45))
    trim = bpy.context.active_object
    trim.name = "Platform_Trim"
    trim.rotation_euler.z = math.radians(22.5)
    assign_material(trim, MATS["Hazard_Yellow"])
    apply_bevel(trim, width=0.02, segments=2)

    # Inner Metal Floor Plate
    bpy.ops.mesh.primitive_cylinder_add(radius=8.8, depth=0.1, vertices=16, location=(0, 0, 0.55))
    floor = bpy.context.active_object
    floor.name = "Platform_Floor_Plate"
    assign_material(floor, MATS["Graphite"])

# ----------------------------------------------------
# 2. Central Octagonal Core (Orange Dome + Graphite Chassis)
# ----------------------------------------------------
def build_central_core():
    # Lower Graphite Chassis Hub
    bpy.ops.mesh.primitive_cylinder_add(radius=3.5, depth=2.0, vertices=8, location=(0, 0, 1.5))
    hub = bpy.context.active_object
    hub.name = "Central_Core_Chassis"
    hub.rotation_euler.z = math.radians(22.5)
    assign_material(hub, MATS["Graphite"])
    apply_bevel(hub, width=0.04, segments=3)
    apply_weighted_normal(hub)

    # Perimeter Riveted Collar Flange
    bpy.ops.mesh.primitive_cylinder_add(radius=3.7, depth=0.25, vertices=8, location=(0, 0, 1.2))
    collar = bpy.context.active_object
    collar.name = "Central_Core_Collar"
    collar.rotation_euler.z = math.radians(22.5)
    assign_material(collar, MATS["Dark_Steel"])
    apply_bevel(collar, width=0.03, segments=2)

    # Rivets around collar
    for i in range(16):
        angle = i * (2 * math.pi / 16)
        rx = 3.65 * math.cos(angle)
        ry = 3.65 * math.sin(angle)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.07, location=(rx, ry, 1.2))
        bolt = bpy.context.active_object
        bolt.name = f"Core_Rivet_{i}"
        assign_material(bolt, MATS["Light_Steel"])

    # Industrial Orange Flattened Octagonal Dome (#E85D17)
    bpy.ops.mesh.primitive_cone_add(radius1=3.4, radius2=2.2, depth=1.2, vertices=8, location=(0, 0, 3.1))
    dome = bpy.context.active_object
    dome.name = "Central_Orange_Dome"
    dome.rotation_euler.z = math.radians(22.5)
    assign_material(dome, MATS["Orange"])
    apply_bevel(dome, width=0.04, segments=3)
    apply_weighted_normal(dome)

    # Top Central Octagonal Cap Plate (Graphite)
    bpy.ops.mesh.primitive_cylinder_add(radius=2.2, depth=0.3, vertices=8, location=(0, 0, 3.85))
    cap = bpy.context.active_object
    cap.name = "Central_Dome_Cap"
    cap.rotation_euler.z = math.radians(22.5)
    assign_material(cap, MATS["Graphite"])
    apply_bevel(cap, width=0.03, segments=3)

    # Central Core Vent Grid & Status Light
    bpy.ops.mesh.primitive_cylinder_add(radius=1.2, depth=0.1, vertices=12, location=(0, 0, 4.05))
    vent = bpy.context.active_object
    vent.name = "Central_Vent_Plate"
    assign_material(vent, MATS["Dark_Steel"])

    bpy.ops.mesh.primitive_cylinder_add(radius=0.4, depth=0.15, vertices=12, location=(0, 0, 4.12))
    core_beacon = bpy.context.active_object
    core_beacon.name = "Central_Status_Beacon"
    assign_material(core_beacon, MATS["Green_Emit"])

    # 6 Radial Conduit Junction Boxes around the central hub
    for i in range(6):
        angle = i * math.pi / 3.0
        jx = 3.6 * math.cos(angle)
        jy = 3.6 * math.sin(angle)
        bpy.ops.mesh.primitive_cube_add(size=0.6, location=(jx, jy, 1.2))
        jbox = bpy.context.active_object
        jbox.name = f"Conduit_Junction_{i}"
        jbox.rotation_euler.z = angle
        assign_material(jbox, MATS["Dark_Steel"])
        apply_bevel(jbox, width=0.02, segments=2)

# ----------------------------------------------------
# 3. 3 Bunker Entrance Modules with Hazard Ramps
# ----------------------------------------------------
def build_bunker_entrances():
    # 3 Bunker Entrances at angles 0°, 120°, 240° (0, 2.0944, 4.1888 rad)
    angles = [0.0, math.radians(120), math.radians(240)]

    for idx, angle in enumerate(angles):
        radius_pos = 5.8
        bx = radius_pos * math.cos(angle)
        by = radius_pos * math.sin(angle)

        # Bunker Container Group Parent / Alignment
        # Bunker main hull body
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
        bunker = bpy.context.active_object
        bunker.name = f"Bunker_Module_{idx+1}"
        bunker.scale = (2.8, 3.2, 1.8)
        bunker.location = (bx, by, 1.4)
        bunker.rotation_euler.z = angle
        assign_material(bunker, MATS["Graphite"])
        apply_bevel(bunker, width=0.04, segments=3)
        apply_weighted_normal(bunker)

        # Bunker Roof Armored Plate (Industrial Orange Accent)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 0))
        roof = bpy.context.active_object
        roof.name = f"Bunker_Roof_Plate_{idx+1}"
        roof.scale = (2.6, 3.0, 0.25)
        roof.location = (bx, by, 2.4)
        roof.rotation_euler.z = angle
        assign_material(roof, MATS["Orange"])
        apply_bevel(roof, width=0.03, segments=2)

        # Outer Door Frame Portal
        # Calculate portal position extending outwards radially
        portal_dist = radius_pos + 1.6
        px = portal_dist * math.cos(angle)
        py = portal_dist * math.sin(angle)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 1.35))
        portal = bpy.context.active_object
        portal.name = f"Bunker_Portal_Frame_{idx+1}"
        portal.scale = (2.4, 0.4, 1.7)
        portal.rotation_euler.z = angle
        assign_material(portal, MATS["Dark_Steel"])
        apply_bevel(portal, width=0.03, segments=2)

        # Hazard Frame Archway (#F5B000 / #1A1A1A 45-degree stripes above lintel)
        lintel_dist = portal_dist + 0.05
        lx = lintel_dist * math.cos(angle)
        ly = lintel_dist * math.sin(angle)

        # Main Lintel Arch Header
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, ly, 2.05))
        lintel = bpy.context.active_object
        lintel.name = f"Hazard_Lintel_{idx+1}"
        lintel.scale = (2.3, 0.15, 0.4)
        lintel.rotation_euler.z = angle
        assign_material(lintel, MATS["Hazard_Yellow"])

        # Create geometric 45° angled hazard black stripes across the lintel
        num_stripes = 7
        stripe_width = 0.22
        for s in range(num_stripes):
            offset_x = (s - (num_stripes - 1) / 2.0) * stripe_width
            # Rotate offset according to angle
            osx = lx - offset_x * math.sin(angle)
            osy = ly + offset_x * math.cos(angle)

            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(osx, osy, 2.05))
            stripe = bpy.context.active_object
            stripe.name = f"Hazard_Stripe_{idx+1}_{s}"
            stripe.scale = (0.1, 0.18, 0.42)
            stripe.rotation_euler.z = angle + math.radians(45) # 45 degree hazard slant
            assign_material(stripe, MATS["Hazard_Black"])

        # Recessed Airlock Blast Door
        door_dist = radius_pos + 1.45
        dx = door_dist * math.cos(angle)
        dy = door_dist * math.sin(angle)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(dx, dy, 1.15))
        door = bpy.context.active_object
        door.name = f"Airlock_Door_{idx+1}"
        door.scale = (1.6, 0.1, 1.3)
        door.rotation_euler.z = angle
        assign_material(door, MATS["Graphite"])

        # Airlock Door Center Seam & Hydraulic Pistons
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(dx, dy, 1.15))
        seam = bpy.context.active_object
        seam.name = f"Door_Seam_{idx+1}"
        seam.scale = (0.04, 0.14, 1.32)
        seam.rotation_euler.z = angle
        assign_material(seam, MATS["Light_Steel"])

        # Door Status Indicator LEDs (Red/Green)
        led_dist = portal_dist + 0.2
        led_x1 = led_dist * math.cos(angle) - 1.0 * math.sin(angle)
        led_y1 = led_dist * math.sin(angle) + 1.0 * math.cos(angle)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(led_x1, led_y1, 1.9))
        led1 = bpy.context.active_object
        led1.name = f"Door_LED_Green_{idx+1}"
        assign_material(led1, MATS["Green_Emit"])

        led_x2 = led_dist * math.cos(angle) + 1.0 * math.sin(angle)
        led_y2 = led_dist * math.sin(angle) - 1.0 * math.cos(angle)
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(led_x2, led_y2, 1.9))
        led2 = bpy.context.active_object
        led2.name = f"Door_LED_Red_{idx+1}"
        assign_material(led2, MATS["Red_Emit"])

        # Sloped Hazard Ramp (#E85D17 Ramp with inclined slope down to ground)
        ramp_dist = portal_dist + 1.2
        rmx = ramp_dist * math.cos(angle)
        rmy = ramp_dist * math.sin(angle)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rmx, rmy, 0.35))
        ramp = bpy.context.active_object
        ramp.name = f"Hazard_Ramp_{idx+1}"
        ramp.scale = (1.8, 2.0, 0.12)
        
        # Tilt ramp downwards towards exterior ground
        # Tilt angle around local X or Y depending on orientation
        ramp.rotation_euler = (0.0, math.radians(-14), angle)
        # Re-position slightly to seat on ground smoothly
        ramp.location.z = 0.30
        assign_material(ramp, MATS["Orange"])
        apply_bevel(ramp, width=0.02, segments=2)

        # Ramp Side Safety Curbs with Yellow Hazard Stripes
        curb_offsets = [-0.95, 0.95]
        for c_idx, c_off in enumerate(curb_offsets):
            cx = rmx + c_off * math.cos(angle + math.pi/2)
            cy = rmy + c_off * math.sin(angle + math.pi/2)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, 0.42))
            curb = bpy.context.active_object
            curb.name = f"Ramp_Curb_{idx+1}_{c_idx+1}"
            curb.scale = (0.12, 2.0, 0.18)
            curb.rotation_euler = (0.0, math.radians(-14), angle)
            assign_material(curb, MATS["Hazard_Yellow"])

# ----------------------------------------------------
# 4. 3 Elevated Power Generator Towers with 9 Chimneys & Green Coolant Canisters
# ----------------------------------------------------
def build_power_towers():
    # 3 Generator Towers positioned at 60°, 180°, 300° (alternating with bunkers)
    tower_angles = [math.radians(60), math.radians(180), math.radians(300)]

    for idx, angle in enumerate(tower_angles):
        radius_pos = 6.2
        tx = radius_pos * math.cos(angle)
        ty = radius_pos * math.sin(angle)

        # Tower Base Foundation Block
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx, ty, 0.8))
        tbase = bpy.context.active_object
        tbase.name = f"Tower_Base_{idx+1}"
        tbase.scale = (2.8, 2.8, 0.8)
        tbase.rotation_euler.z = angle
        assign_material(tbase, MATS["Dark_Steel"])
        apply_bevel(tbase, width=0.04, segments=3)

        # Main Vertical Tower Body (Steel Grey Chassis)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx, ty, 3.8))
        tbody = bpy.context.active_object
        tbody.name = f"Tower_Main_Body_{idx+1}"
        tbody.scale = (2.4, 2.4, 5.2)
        tbody.rotation_euler.z = angle
        assign_material(tbody, MATS["Graphite"])
        apply_bevel(tbody, width=0.04, segments=3)
        apply_weighted_normal(tbody)

        # 4 Vertical Industrial Orange Corner Pillars (#E85D17)
        pillar_offsets = [(-1.15, -1.15), (1.15, -1.15), (1.15, 1.15), (-1.15, 1.15)]
        for p_i, (px_off, py_off) in enumerate(pillar_offsets):
            # Transform local pillar offset by tower rotation angle
            world_px = tx + px_off * math.cos(angle) - py_off * math.sin(angle)
            world_py = ty + px_off * math.sin(angle) + py_off * math.cos(angle)

            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(world_px, world_py, 3.9))
            pillar = bpy.context.active_object
            pillar.name = f"Tower_Pillar_{idx+1}_{p_i+1}"
            pillar.scale = (0.28, 0.28, 5.4)
            pillar.rotation_euler.z = angle
            assign_material(pillar, MATS["Orange"])
            apply_bevel(pillar, width=0.02, segments=2)

        # Structural X-Bracing Beams on front & back outer faces
        face_dirs = [1.18, -1.18]
        for f_i, f_off in enumerate(face_dirs):
            center_x = tx + f_off * math.cos(angle)
            center_y = ty + f_off * math.sin(angle)

            # Diagonal beam 1 (\)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(center_x, center_y, 3.9))
            xbeam1 = bpy.context.active_object
            xbeam1.name = f"XBeam1_{idx+1}_{f_i+1}"
            xbeam1.scale = (0.12, 2.3, 0.12)
            xbeam1.rotation_euler = (math.radians(50), 0, angle)
            assign_material(xbeam1, MATS["Dark_Steel"])

            # Diagonal beam 2 (/)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(center_x, center_y, 3.9))
            xbeam2 = bpy.context.active_object
            xbeam2.name = f"XBeam2_{idx+1}_{f_i+1}"
            xbeam2.scale = (0.12, 2.3, 0.12)
            xbeam2.rotation_euler = (math.radians(-50), 0, angle)
            assign_material(xbeam2, MATS["Dark_Steel"])

        # Heat-Sink Ventilation Louver Grilles on side walls
        side_dirs = [1.18, -1.18]
        for s_i, s_off in enumerate(side_dirs):
            side_x = tx - s_off * math.sin(angle)
            side_y = ty + s_off * math.cos(angle)

            for l_i in range(8):
                lz = 2.0 + l_i * 0.45
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side_x, side_y, lz))
                slat = bpy.context.active_object
                slat.name = f"Radiator_Slat_{idx+1}_{s_i}_{l_i}"
                slat.scale = (1.6, 0.08, 0.12)
                slat.rotation_euler.z = angle
                assign_material(slat, MATS["Light_Steel"])

        # Tower Top Roof Plate Header
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(tx, ty, 6.5))
        top_plate = bpy.context.active_object
        top_plate.name = f"Tower_Top_Plate_{idx+1}"
        top_plate.scale = (2.6, 2.6, 0.3)
        top_plate.rotation_euler.z = angle
        assign_material(top_plate, MATS["Dark_Steel"])
        apply_bevel(top_plate, width=0.03, segments=2)

        # ----------------------------------------------------
        # 9 Chimneys total (3 Cylindrical Chimneys per tower)
        # ----------------------------------------------------
        # Placed in a line/cluster on each tower top roof
        chimney_offsets = [-0.65, 0.0, 0.65]
        for c_i, c_off in enumerate(chimney_offsets):
            cx = tx + c_off * math.cos(angle + math.pi/2)
            cy = ty + c_off * math.sin(angle + math.pi/2)
            cz = 7.7 # Height top

            # Main Metallic Exhaust Chimney Cylinder
            bpy.ops.mesh.primitive_cylinder_add(radius=0.32, depth=2.1, vertices=16, location=(cx, cy, cz))
            chimney = bpy.context.active_object
            chimney.name = f"Tower_Chimney_{idx+1}_{c_i+1}"
            assign_material(chimney, MATS["Dark_Steel"])
            apply_bevel(chimney, width=0.02, segments=2)

            # Base Flange Ring
            bpy.ops.mesh.primitive_cylinder_add(radius=0.42, depth=0.2, vertices=16, location=(cx, cy, 6.75))
            c_base = bpy.context.active_object
            c_base.name = f"Chimney_Base_{idx+1}_{c_i+1}"
            assign_material(c_base, MATS["Graphite"])

            # Orange Accent Reinforcement Band
            bpy.ops.mesh.primitive_cylinder_add(radius=0.34, depth=0.15, vertices=16, location=(cx, cy, cz + 0.4))
            c_band = bpy.context.active_object
            c_band.name = f"Chimney_Band_{idx+1}_{c_i+1}"
            assign_material(c_band, MATS["Orange"])

            # Top Exhaust Rim Lip
            bpy.ops.mesh.primitive_cylinder_add(radius=0.36, depth=0.12, vertices=16, location=(cx, cy, cz + 1.0))
            c_lip = bpy.context.active_object
            c_lip.name = f"Chimney_Lip_{idx+1}_{c_i+1}"
            assign_material(c_lip, MATS["Light_Steel"])

            # Inner Heat Glow Aperture
            bpy.ops.mesh.primitive_cylinder_add(radius=0.25, depth=0.05, vertices=12, location=(cx, cy, cz + 1.05))
            c_glow = bpy.context.active_object
            c_glow.name = f"Chimney_Glow_{idx+1}_{c_i+1}"
            assign_material(c_glow, MATS["Red_Emit"])

        # ----------------------------------------------------
        # Emissive Green Coolant Canisters (2 per tower = 6 total)
        # ----------------------------------------------------
        canister_side_offsets = [-1.35, 1.35]
        for cn_i, cn_off in enumerate(canister_side_offsets):
            can_x = tx + cn_off * math.sin(angle)
            can_y = ty - cn_off * math.cos(angle)
            can_z = 3.6

            # Glass Outer Sleeve
            bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=2.4, vertices=16, location=(can_x, can_y, can_z))
            c_glass = bpy.context.active_object
            c_glass.name = f"Coolant_Glass_{idx+1}_{cn_i+1}"
            assign_material(c_glass, MATS["Glass"])

            # Inner Glowing Neon Green Fluid Core (#00FF66, Strength 15.0)
            bpy.ops.mesh.primitive_cylinder_add(radius=0.16, depth=2.2, vertices=16, location=(can_x, can_y, can_z))
            c_fluid = bpy.context.active_object
            c_fluid.name = f"Coolant_Fluid_{idx+1}_{cn_i+1}"
            assign_material(c_fluid, MATS["Green_Emit"])

            # Top & Bottom Metallic Endcaps / Mounting Brackets
            for cap_z in [can_z + 1.25, can_z - 1.25]:
                bpy.ops.mesh.primitive_cylinder_add(radius=0.26, depth=0.15, vertices=16, location=(can_x, can_y, cap_z))
                cn_cap = bpy.context.active_object
                cn_cap.name = f"Canister_Cap_{idx+1}_{cn_i+1}_{cap_z:.1f}"
                assign_material(cn_cap, MATS["Dark_Steel"])

            # DEDICATED GREEN POINT LIGHT for vibrant glow cast onto the tower
            light_data = bpy.data.lights.new(name=f"Coolant_Light_{idx+1}_{cn_i+1}", type='POINT')
            light_data.color = (0.0, 1.0, 0.4) # Neon Green tint
            light_data.energy = 250.0
            light_data.shadow_soft_size = 0.4
            
            light_obj = bpy.data.objects.new(name=f"Coolant_Light_{idx+1}_{cn_i+1}", object_data=light_data)
            light_obj.location = (can_x, can_y, can_z)
            bpy.context.collection.objects.link(light_obj)

# ----------------------------------------------------
# 5. Exposed Terrestrial Conduit Pipes & Fittings
# ----------------------------------------------------
def build_exposed_pipes():
    # Connect central core (r=3.5) to the 3 towers (r=6.2) and 3 bunker modules (r=5.8)
    all_angles = [
        0.0, math.radians(60), math.radians(120),
        math.radians(180), math.radians(240), math.radians(300)
    ]

    for p_i, angle in enumerate(all_angles):
        # Dual parallel pipes
        pipe_offsets = [-0.22, 0.22]
        for po_i, p_off in enumerate(pipe_offsets):
            start_r = 3.4
            end_r = 5.8
            length = end_r - start_r
            mid_r = (start_r + end_r) / 2.0

            # Calculate mid point along radius + perpendicular offset
            mid_x = mid_r * math.cos(angle) + p_off * math.cos(angle + math.pi/2)
            mid_y = mid_r * math.sin(angle) + p_off * math.sin(angle + math.pi/2)

            bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=length, vertices=12, location=(mid_x, mid_y, 0.72))
            pipe = bpy.context.active_object
            pipe.name = f"Conduit_Pipe_{p_i}_{po_i}"
            # Align cylinder along radial vector (rotated from Z axis to XY plane)
            pipe.rotation_euler = (math.radians(90), 0, angle + math.radians(90))
            assign_material(pipe, MATS["Dark_Steel"])
            apply_bevel(pipe, width=0.015, segments=2)

            # Hydraulic Pipe Couplings / Flanges at ends
            for f_r in [start_r + 0.2, end_r - 0.2]:
                fx = f_r * math.cos(angle) + p_off * math.cos(angle + math.pi/2)
                fy = f_r * math.sin(angle) + p_off * math.sin(angle + math.pi/2)
                bpy.ops.mesh.primitive_cylinder_add(radius=0.17, depth=0.12, vertices=12, location=(fx, fy, 0.72))
                flange = bpy.context.active_object
                flange.name = f"Pipe_Flange_{p_i}_{po_i}_{f_r:.1f}"
                flange.rotation_euler = (math.radians(90), 0, angle + math.radians(90))
                assign_material(flange, MATS["Orange"])

            # Ground Support Saddle Anchors
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mid_x, mid_y, 0.55))
            saddle = bpy.context.active_object
            saddle.name = f"Pipe_Saddle_{p_i}_{po_i}"
            saddle.scale = (0.35, 0.35, 0.25)
            saddle.rotation_euler.z = angle
            assign_material(saddle, MATS["Graphite"])

# ----------------------------------------------------
# Main Scene Construction Execution
# ----------------------------------------------------
print("Building Sci-Fi Terrestrial Power Station #29...")
build_base_platform()
build_central_core()
build_bunker_entrances()
build_power_towers()
build_exposed_pipes()

# Background Ground Floor for Studio Context
bpy.ops.mesh.primitive_plane_add(size=150.0, location=(0, 0, 0.0))
ground = bpy.context.active_object
ground.name = "Terrestrial_Ground_Plane"
m_ground = bpy.data.materials.new(name="Mat_Ground_Terrain")
g_bsdf = m_ground.node_tree.nodes.get("Principled BSDF")
g_bsdf.inputs["Base Color"].default_value = (0.08, 0.10, 0.12, 1.0)
g_bsdf.inputs["Roughness"].default_value = 0.85
ground.data.materials.append(m_ground)

# ----------------------------------------------------
# Studio Lighting Setup (High Quality Key, Fill, Rim & Ambience)
# ----------------------------------------------------
# Key Sun Light
sun_data = bpy.data.lights.new(name="Key_Sun_Light", type='SUN')
sun_data.energy = 8.5
sun_data.color = (1.0, 0.96, 0.90) # Warm sunlight
sun_obj = bpy.data.objects.new(name="Key_Sun_Light", object_data=sun_data)
sun_obj.location = (20.0, -20.0, 25.0)
sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
bpy.context.collection.objects.link(sun_obj)

# Front Studio Soft Area Light
area1_data = bpy.data.lights.new(name="Front_Studio_Light", type='AREA')
area1_data.energy = 4500.0
area1_data.size = 18.0
area1_data.color = (0.9, 0.95, 1.0)
area1_obj = bpy.data.objects.new(name="Front_Studio_Light", object_data=area1_data)
area1_obj.location = (18.0, -22.0, 16.0)
area1_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
bpy.context.collection.objects.link(area1_obj)

# Fill Area Light (Cool Cyan Tint)
fill_data = bpy.data.lights.new(name="Fill_Area_Light", type='AREA')
fill_data.energy = 2200.0
fill_data.size = 15.0
fill_data.color = (0.4, 0.75, 1.0)
fill_obj = bpy.data.objects.new(name="Fill_Area_Light", object_data=fill_data)
fill_obj.location = (-20.0, 15.0, 14.0)
fill_obj.rotation_euler = (math.radians(35), math.radians(-25), math.radians(125))
bpy.context.collection.objects.link(fill_obj)

# Rim Spot Light
rim_data = bpy.data.lights.new(name="Rim_Spot_Light", type='SPOT')
rim_data.energy = 3500.0
rim_data.color = (1.0, 0.9, 0.8)
rim_obj = bpy.data.objects.new(name="Rim_Spot_Light", object_data=rim_data)
rim_obj.location = (0.0, 22.0, 18.0)
rim_obj.rotation_euler = (math.radians(-50), 0, 0)
bpy.context.collection.objects.link(rim_obj)

# ----------------------------------------------------
# Camera Setup: 3/4 Isometric Camera
# Target location: (0, 0, 1.0)
# Camera location: (18.0, -22.0, 14.0)
# ----------------------------------------------------
cam_data = bpy.data.cameras.new(name="Studio_Camera")
cam_data.lens = 38
cam_obj = bpy.data.objects.new(name="Studio_Camera", object_data=cam_data)
cam_obj.location = (18.0, -22.0, 14.0)

target_obj = bpy.data.objects.new('CamTarget', None)
target_obj.location = (0.0, 0.0, 1.0)
bpy.context.collection.objects.link(target_obj)

tt = cam_obj.constraints.new(type='TRACK_TO')
tt.target = target_obj
tt.track_axis = 'TRACK_NEGATIVE_Z'
tt.up_axis = 'UP_Y'

bpy.context.collection.objects.link(cam_obj)
bpy.context.scene.camera = cam_obj

# ----------------------------------------------------
# File Paths & Directories
# ----------------------------------------------------
glb_path = r"E:\naves mmo\client\assets\scifi_terrestrial_power_station.glb"
preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_power_station_preview.png"

os.makedirs(os.path.dirname(glb_path), exist_ok=True)
os.makedirs(os.path.dirname(preview_png_path), exist_ok=True)

# Export GLB Model
print(f"Exporting GLB model to {glb_path}...")
bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format='GLB'
)
print("GLB export successful!")

# Configure Render Settings (Blender 5.x compatible)
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 64
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.image_settings.file_format = 'PNG'
scene.render.filepath = preview_png_path
scene.view_settings.exposure = 0.5
scene.view_settings.view_transform = 'AgX'

# World environment background
world = bpy.data.worlds.new(name="Studio_World")
world.use_nodes = True
bg_node = world.node_tree.nodes.get("Background")
if bg_node:
    bg_node.inputs["Color"].default_value = (0.05, 0.07, 0.10, 1.0)
    bg_node.inputs["Strength"].default_value = 0.7
scene.world = world

print(f"Rendering studio preview PNG to {preview_png_path}...")
bpy.ops.render.render(write_still=True)
print("Preview render completed successfully!")
