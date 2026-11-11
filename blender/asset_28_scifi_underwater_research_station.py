import bpy
import math
import os

# Clean existing objects
bpy.ops.wm.read_factory_settings(use_empty=True)

# ----------------------------------------------------
# Helper Functions & Colors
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

# Specific Colors:
# 1. Ribs Orange: #D9531E
# 2. Golden Warm Core: #FFF2A1 (Strength 10.0+)
# 3. Hazard Stripes: Yellow #F4BD28 / Black #1A1A1A
# 4. Engine Cyan Glow: #00F0FF
COLOR_ORANGE = hex_to_rgba("D9531E")
COLOR_GOLD_EMISSION = hex_to_rgba("FFF2A1")
COLOR_HAZARD_YELLOW = hex_to_rgba("F4BD28")
COLOR_HAZARD_BLACK = hex_to_rgba("1A1A1A")
COLOR_CYAN_EMISSION = hex_to_rgba("00F0FF")
COLOR_DARK_HULL = hex_to_rgba("1C2128")
COLOR_LIGHT_HULL = hex_to_rgba("57606A")
COLOR_STEEL = hex_to_rgba("2B3036")

# Materials Creation
def create_materials():
    mats = {}
    
    # 1. Dark Hull with PBR Micro-Noise
    m_dark = bpy.data.materials.new(name="Mat_Dark_Hull")
    bsdf = m_dark.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_DARK_HULL
    bsdf.inputs["Metallic"].default_value = 0.85
    bsdf.inputs["Roughness"].default_value = 0.35
    
    nodes = m_dark.node_tree.nodes
    links = m_dark.node_tree.links
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 45.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.04
    links.new(noise.outputs["Factor"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mats["Dark_Hull"] = m_dark

    # 2. Light Hull
    m_light = bpy.data.materials.new(name="Mat_Light_Hull")
    bsdf = m_light.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_LIGHT_HULL
    bsdf.inputs["Metallic"].default_value = 0.90
    bsdf.inputs["Roughness"].default_value = 0.28
    mats["Light_Hull"] = m_light

    # 3. Orange Structural Ribs (#D9531E)
    m_orange = bpy.data.materials.new(name="Mat_Orange_Ribs")
    bsdf = m_orange.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_ORANGE
    bsdf.inputs["Metallic"].default_value = 0.35
    bsdf.inputs["Roughness"].default_value = 0.30
    mats["Orange_Ribs"] = m_orange

    # 4. Glass Dome
    m_glass = bpy.data.materials.new(name="Mat_Glass_Dome")
    bsdf = m_glass.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.85, 0.95, 1.0, 0.25)
    bsdf.inputs["Roughness"].default_value = 0.05
    bsdf.inputs["Transmission Weight"].default_value = 0.92
    bsdf.inputs["IOR"].default_value = 1.45
    mats["Glass_Dome"] = m_glass

    # 5. Inner Gold Warm Core Emission (#FFF2A1, Strength 20.0)
    m_gold_emit = bpy.data.materials.new(name="Mat_Gold_Emission")
    bsdf = m_gold_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_GOLD_EMISSION
    bsdf.inputs["Emission Color"].default_value = COLOR_GOLD_EMISSION
    bsdf.inputs["Emission Strength"].default_value = 25.0
    mats["Gold_Emission"] = m_gold_emit

    # 6. Hazard Yellow (#F4BD28)
    m_hazard_y = bpy.data.materials.new(name="Mat_Hazard_Yellow")
    bsdf = m_hazard_y.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_HAZARD_YELLOW
    bsdf.inputs["Metallic"].default_value = 0.2
    bsdf.inputs["Roughness"].default_value = 0.4
    mats["Hazard_Yellow"] = m_hazard_y

    # 7. Hazard Black (#1A1A1A)
    m_hazard_b = bpy.data.materials.new(name="Mat_Hazard_Black")
    bsdf = m_hazard_b.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_HAZARD_BLACK
    bsdf.inputs["Metallic"].default_value = 0.5
    bsdf.inputs["Roughness"].default_value = 0.5
    mats["Hazard_Black"] = m_hazard_b

    # 8. Thruster Cyan Emission (#00F0FF)
    m_cyan_emit = bpy.data.materials.new(name="Mat_Cyan_Emission")
    bsdf = m_cyan_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_CYAN_EMISSION
    bsdf.inputs["Emission Color"].default_value = COLOR_CYAN_EMISSION
    bsdf.inputs["Emission Strength"].default_value = 30.0
    mats["Cyan_Emission"] = m_cyan_emit

    # 9. Steel Anchor
    m_steel = bpy.data.materials.new(name="Mat_Steel_Anchor")
    bsdf = m_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_STEEL
    bsdf.inputs["Metallic"].default_value = 0.95
    bsdf.inputs["Roughness"].default_value = 0.40
    mats["Steel"] = m_steel

    return mats

MATS = create_materials()

def apply_bevel(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.harden_normals = True

def assign_material(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)

# ----------------------------------------------------
# 1. Central Drum & Glass Dome & 8 Orange Ribs
# ----------------------------------------------------
def build_central_hub():
    hub_objects = []

    # Main Drum Base
    bpy.ops.mesh.primitive_cylinder_add(radius=3.5, depth=2.2, vertices=32, location=(0, 0, 0))
    drum = bpy.context.active_object
    drum.name = "Central_Drum_Base"
    assign_material(drum, MATS["Dark_Hull"])
    apply_bevel(drum, width=0.04, segments=3)
    hub_objects.append(drum)

    # Upper Ring collar of drum
    bpy.ops.mesh.primitive_torus_add(major_radius=3.55, minor_radius=0.15, major_segments=32, minor_segments=12, location=(0, 0, 1.1))
    collar = bpy.context.active_object
    collar.name = "Drum_Upper_Collar"
    assign_material(collar, MATS["Orange_Ribs"])
    hub_objects.append(collar)

    # Glass Dome (Hemisphere)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=3.2, segments=32, ring_count=16, location=(0, 0, 1.1))
    dome = bpy.context.active_object
    dome.name = "Glass_Dome"
    
    # Slice bottom half of sphere
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.select_all(action='DESELECT')
    bpy.ops.object.mode_set(mode='OBJECT')
    for v in dome.data.vertices:
        if v.co.z < 0.0:
            v.select = True
    bpy.ops.object.mode_set(mode='EDIT')
    bpy.ops.mesh.delete(type='VERT')
    bpy.ops.object.mode_set(mode='OBJECT')
    
    assign_material(dome, MATS["Glass_Dome"])
    hub_objects.append(dome)

    # Inner Golden Glow Core (#FFF2A1, Strength 20.0)
    bpy.ops.mesh.primitive_cylinder_add(radius=1.2, depth=1.8, vertices=16, location=(0, 0, 2.0))
    core = bpy.context.active_object
    core.name = "Inner_Warm_Core"
    assign_material(core, MATS["Gold_Emission"])
    hub_objects.append(core)

    # Inner Mechanical Greeble Ring
    bpy.ops.mesh.primitive_torus_add(major_radius=1.8, minor_radius=0.1, major_segments=16, minor_segments=8, location=(0, 0, 2.0))
    greeble_ring = bpy.context.active_object
    greeble_ring.name = "Inner_Greeble_Ring"
    assign_material(greeble_ring, MATS["Light_Hull"])
    hub_objects.append(greeble_ring)

    # Dome Top Cap Ring
    bpy.ops.mesh.primitive_cylinder_add(radius=0.7, depth=0.3, vertices=16, location=(0, 0, 4.25))
    top_cap = bpy.context.active_object
    top_cap.name = "Dome_Top_Cap"
    assign_material(top_cap, MATS["Orange_Ribs"])
    apply_bevel(top_cap, width=0.02, segments=2)
    hub_objects.append(top_cap)

    # 8 Orange Structural Ribs over dome (#D9531E)
    rib_count = 8
    for i in range(rib_count):
        angle = (2 * math.pi / rib_count) * i
        bpy.ops.mesh.primitive_torus_add(major_radius=3.25, minor_radius=0.10, major_segments=32, minor_segments=8, location=(0, 0, 1.1))
        rib = bpy.context.active_object
        rib.name = f"Orange_Rib_{i}"
        
        rib.rotation_euler = (math.pi / 2, 0, angle)
        
        # Delete lower half of rib torus
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.select_all(action='DESELECT')
        bpy.ops.object.mode_set(mode='OBJECT')
        for v in rib.data.vertices:
            if v.co.z < 0.0:
                v.select = True
        bpy.ops.object.mode_set(mode='EDIT')
        bpy.ops.mesh.delete(type='VERT')
        bpy.ops.object.mode_set(mode='OBJECT')
        
        assign_material(rib, MATS["Orange_Ribs"])
        hub_objects.append(rib)

    # Warm Golden Light inside Dome (#FFF2A1)
    light_data = bpy.data.lights.new(name="Dome_Inner_Light", type='POINT')
    light_data.color = (1.0, 0.949, 0.631) # Warm golden yellow #FFF2A1
    light_data.energy = 2500.0 # High power for clear interior light
    light_obj = bpy.data.objects.new(name="Dome_Inner_Light", object_data=light_data)
    light_obj.location = (0, 0, 2.5)
    bpy.context.collection.objects.link(light_obj)
    hub_objects.append(light_obj)

    return hub_objects

# ----------------------------------------------------
# 2. 5 Radial Corridors & Sub-Modules & Front Command Module
# ----------------------------------------------------
def build_radial_corridors_and_modules():
    corridor_objects = []

    # 5 angles: 0 (Front +Y), 72 (Front-Right), 144 (Rear-Right), 216 (Rear-Left), 288 (Front-Left)
    angles_deg = [0, 72, 144, 216, 288]

    for idx, deg in enumerate(angles_deg):
        rad = math.radians(deg)
        dir_x = math.sin(rad)
        dir_y = math.cos(rad)

        arm_length = 5.5
        center_dist = 3.5 + arm_length / 2.0
        arm_x = dir_x * center_dist
        arm_y = dir_y * center_dist

        # Tubular Corridor Arm
        bpy.ops.mesh.primitive_cylinder_add(radius=0.75, depth=arm_length, vertices=24, location=(arm_x, arm_y, 0))
        arm = bpy.context.active_object
        arm.name = f"Corridor_Arm_{idx}"
        arm.rotation_euler = (math.pi / 2, 0, -rad)
        assign_material(arm, MATS["Dark_Hull"])
        apply_bevel(arm, width=0.03, segments=2)
        corridor_objects.append(arm)

        # Collar Rings along arm
        for ring_pos in [-1.5, 0.0, 1.5]:
            rx = dir_x * (center_dist + ring_pos)
            ry = dir_y * (center_dist + ring_pos)
            bpy.ops.mesh.primitive_torus_add(major_radius=0.82, minor_radius=0.08, major_segments=20, minor_segments=8, location=(rx, ry, 0))
            c_ring = bpy.context.active_object
            c_ring.name = f"Arm_Ring_{idx}_{ring_pos}"
            c_ring.rotation_euler = (math.pi / 2, 0, -rad)
            assign_material(c_ring, MATS["Orange_Ribs"])
            corridor_objects.append(c_ring)

        # Module Pod at end of arm
        end_dist = 3.5 + arm_length + 1.2
        mod_x = dir_x * end_dist
        mod_y = dir_y * end_dist

        if idx == 0:
            # ----------------------------------------------------
            # FRONT COMMAND MODULE (0° / +Y)
            # ----------------------------------------------------
            bpy.ops.mesh.primitive_cylinder_add(radius=1.5, depth=3.2, vertices=24, location=(mod_x, mod_y, 0.2))
            cmd_pod = bpy.context.active_object
            cmd_pod.name = "Front_Command_Module"
            cmd_pod.rotation_euler = (math.pi / 2, 0, -rad)
            assign_material(cmd_pod, MATS["Dark_Hull"])
            apply_bevel(cmd_pod, width=0.04, segments=3)
            corridor_objects.append(cmd_pod)

            # Front Nose Cone / Viewport
            bpy.ops.mesh.primitive_cone_add(radius1=1.5, radius2=0.8, depth=1.2, vertices=24, location=(mod_x, mod_y + 2.2, 0.2))
            nose = bpy.context.active_object
            nose.name = "Command_Module_Nose"
            nose.rotation_euler = (-math.pi / 2, 0, 0)
            assign_material(nose, MATS["Light_Hull"])
            apply_bevel(nose, width=0.03, segments=2)
            corridor_objects.append(nose)

            # Glass Window Cap
            bpy.ops.mesh.primitive_cylinder_add(radius=0.75, depth=0.2, vertices=16, location=(mod_x, mod_y + 2.8, 0.2))
            win = bpy.context.active_object
            win.name = "Command_Module_Window"
            win.rotation_euler = (math.pi / 2, 0, 0)
            assign_material(win, MATS["Glass_Dome"])
            corridor_objects.append(win)

            # Top Hatch with Wheel Handle
            bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=0.15, vertices=16, location=(mod_x, mod_y + 0.5, 1.75))
            hatch = bpy.context.active_object
            hatch.name = "Command_Top_Hatch"
            assign_material(hatch, MATS["Orange_Ribs"])
            corridor_objects.append(hatch)

            bpy.ops.mesh.primitive_torus_add(major_radius=0.25, minor_radius=0.04, major_segments=16, minor_segments=8, location=(mod_x, mod_y + 0.5, 1.88))
            hatch_wheel = bpy.context.active_object
            hatch_wheel.name = "Hatch_Wheel_Handle"
            assign_material(hatch_wheel, MATS["Hazard_Yellow"])
            corridor_objects.append(hatch_wheel)

            # 2 Twin-Barrel Defensive Turrets
            for t_side in [-1, 1]:
                tx = mod_x + (t_side * 1.6)
                ty = mod_y + 0.8
                tz = 0.2
                
                # Turret Mount Base Disc
                bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=0.2, vertices=16, location=(tx, ty, tz))
                t_base = bpy.context.active_object
                t_base.name = f"Defense_Turret_Base_{t_side}"
                t_base.rotation_euler = (0, t_side * (math.pi / 2), 0)
                assign_material(t_base, MATS["Light_Hull"])
                corridor_objects.append(t_base)

                # Turret Housing Block
                hx = tx + (t_side * 0.2)
                bpy.ops.mesh.primitive_cube_add(size=0.5, location=(hx, ty, tz))
                t_house = bpy.context.active_object
                t_house.name = f"Defense_Turret_Housing_{t_side}"
                assign_material(t_house, MATS["Dark_Hull"])
                apply_bevel(t_house, width=0.02, segments=2)
                corridor_objects.append(t_house)

                # Dual Gun Barrels
                for b_off in [-0.12, 0.12]:
                    by = ty + 0.5
                    bz = tz + b_off
                    bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=0.9, vertices=12, location=(hx, by, bz))
                    barrel = bpy.context.active_object
                    barrel.name = f"Turret_Barrel_{t_side}_{b_off}"
                    barrel.rotation_euler = (math.pi / 2, 0, 0)
                    assign_material(barrel, MATS["Steel"])
                    corridor_objects.append(barrel)

        else:
            # ----------------------------------------------------
            # SUB-MODULE PODS
            # ----------------------------------------------------
            bpy.ops.mesh.primitive_uv_sphere_add(radius=1.35, segments=24, ring_count=16, location=(mod_x, mod_y, 0))
            sub_pod = bpy.context.active_object
            sub_pod.name = f"Sub_Module_Pod_{idx}"
            assign_material(sub_pod, MATS["Dark_Hull"])
            apply_bevel(sub_pod, width=0.03, segments=2)
            corridor_objects.append(sub_pod)

            # Outer Armor Ring
            bpy.ops.mesh.primitive_torus_add(major_radius=1.4, minor_radius=0.1, major_segments=24, minor_segments=8, location=(mod_x, mod_y, 0))
            a_ring = bpy.context.active_object
            a_ring.name = f"Sub_Pod_Ring_{idx}"
            assign_material(a_ring, MATS["Orange_Ribs"])
            corridor_objects.append(a_ring)

            # Sensor Dome on top
            bpy.ops.mesh.primitive_cylinder_add(radius=0.4, depth=0.6, vertices=12, location=(mod_x, mod_y, 1.5))
            ant = bpy.context.active_object
            ant.name = f"Sub_Pod_Antenna_{idx}"
            assign_material(ant, MATS["Light_Hull"])
            corridor_objects.append(ant)

    return corridor_objects

# ----------------------------------------------------
# 3. Rear Propulsion Block (4 Octagonal Nozzles 2x2 Grid) & Hazard Stripes
# ----------------------------------------------------
def build_rear_propulsion():
    prop_objects = []

    py = -3.8
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, py, 0))
    eng_box = bpy.context.active_object
    eng_box.name = "Rear_Engine_Housing"
    eng_box.scale = (3.6, 2.2, 2.2)
    assign_material(eng_box, MATS["Dark_Hull"])
    apply_bevel(eng_box, width=0.04, segments=3)
    prop_objects.append(eng_box)

    # Hazard Stripe Bands on housing (#F4BD28 / #1A1A1A)
    for h_x in [-1.6, 1.6]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(h_x, py - 0.2, 0))
        h_band = bpy.context.active_object
        h_band.name = f"Engine_Hazard_Band_{h_x}"
        h_band.scale = (0.3, 2.3, 2.3)
        assign_material(h_band, MATS["Hazard_Yellow"])
        prop_objects.append(h_band)

    # 4 Octagonal Exhaust Nozzles (2x2 Grid)
    grid_offsets = [
        (-1.0, 0.6),  # Top-Left
        (1.0, 0.6),   # Top-Right
        (-1.0, -0.6), # Bottom-Left
        (1.0, -0.6)   # Bottom-Right
    ]

    for i, (gx, gz) in enumerate(grid_offsets):
        ny = py - 1.2
        # Octagonal Outer Nozzle Shroud
        bpy.ops.mesh.primitive_cylinder_add(radius=0.7, depth=1.0, vertices=8, location=(gx, ny, gz))
        nozzle = bpy.context.active_object
        nozzle.name = f"Octagonal_Nozzle_{i}"
        nozzle.rotation_euler = (math.pi / 2, 0, 0)
        assign_material(nozzle, MATS["Hazard_Black"])
        apply_bevel(nozzle, width=0.03, segments=2)
        prop_objects.append(nozzle)

        # Inner Nozzle Ring Rim (Hazard Yellow)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.68, minor_radius=0.06, major_segments=8, minor_segments=8, location=(gx, ny - 0.5, gz))
        n_rim = bpy.context.active_object
        n_rim.name = f"Nozzle_Rim_{i}"
        n_rim.rotation_euler = (math.pi / 2, 0, 0)
        assign_material(n_rim, MATS["Hazard_Yellow"])
        prop_objects.append(n_rim)

        # Thruster Flame Glow Core (Cyan Emission #00F0FF)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=0.3, vertices=16, location=(gx, ny - 0.3, gz))
        glow = bpy.context.active_object
        glow.name = f"Thruster_Glow_{i}"
        glow.rotation_euler = (math.pi / 2, 0, 0)
        assign_material(glow, MATS["Cyan_Emission"])
        prop_objects.append(glow)

        # Thruster Point Light
        t_light_data = bpy.data.lights.new(name=f"Thruster_Light_{i}", type='POINT')
        t_light_data.color = (0.0, 0.941, 1.0) # Cyan #00F0FF
        t_light_data.energy = 600.0 # Watts
        t_light_obj = bpy.data.objects.new(name=f"Thruster_Light_{i}", object_data=t_light_data)
        t_light_obj.location = (gx, ny - 0.8, gz)
        bpy.context.collection.objects.link(t_light_obj)
        prop_objects.append(t_light_obj)

    return prop_objects

# ----------------------------------------------------
# 4. 4 Hydraulic Legs & 3 Hanging Steel Sea Anchors
# ----------------------------------------------------
def build_legs_and_anchors():
    sub_objects = []

    # 4 HYDRAULIC TELESCOPIC LEGS with Flat Feet
    leg_angles = [45, 135, 225, 315]

    for i, deg in enumerate(leg_angles):
        rad = math.radians(deg)
        dir_x = math.sin(rad)
        dir_y = math.cos(rad)

        base_x = dir_x * 3.2
        base_y = dir_y * 3.2
        base_z = -0.5

        # Leg Upper Mount Bracket
        bpy.ops.mesh.primitive_cube_add(size=0.6, location=(base_x, base_y, base_z))
        bracket = bpy.context.active_object
        bracket.name = f"Leg_Bracket_{i}"
        assign_material(bracket, MATS["Dark_Hull"])
        apply_bevel(bracket, width=0.03, segments=2)
        sub_objects.append(bracket)

        foot_x = dir_x * 5.2
        foot_y = dir_y * 5.2
        foot_z = -3.8

        mid_x = (base_x + foot_x) / 2.0
        mid_y = (base_y + foot_y) / 2.0
        mid_z = (base_z + foot_z) / 2.0

        dx = foot_x - base_x
        dy = foot_y - base_y
        dz = foot_z - base_z
        length = math.sqrt(dx*dx + dy*dy + dz*dz)

        # Upper Leg Cylinder
        bpy.ops.mesh.primitive_cylinder_add(radius=0.25, depth=length * 0.55, vertices=16, location=(mid_x - dx*0.2, mid_y - dy*0.2, mid_z - dz*0.2))
        upper_leg = bpy.context.active_object
        upper_leg.name = f"Leg_Upper_Cylinder_{i}"

        rot_v = (base_x - foot_x, base_y - foot_y, base_z - foot_z)
        phi = math.atan2(rot_v[1], rot_v[0])
        theta = math.acos(rot_v[2] / length)
        upper_leg.rotation_euler = (0, theta, phi)

        assign_material(upper_leg, MATS["Dark_Hull"])
        apply_bevel(upper_leg, width=0.02, segments=2)
        sub_objects.append(upper_leg)

        # Lower Telescopic Piston Chrome Arm
        bpy.ops.mesh.primitive_cylinder_add(radius=0.16, depth=length * 0.55, vertices=16, location=(mid_x + dx*0.2, mid_y + dy*0.2, mid_z + dz*0.2))
        lower_leg = bpy.context.active_object
        lower_leg.name = f"Leg_Lower_Piston_{i}"
        lower_leg.rotation_euler = (0, theta, phi)
        assign_material(lower_leg, MATS["Light_Hull"])
        sub_objects.append(lower_leg)

        # Flat Foot Pad
        bpy.ops.mesh.primitive_cylinder_add(radius=0.9, depth=0.25, vertices=8, location=(foot_x, foot_y, foot_z))
        foot_pad = bpy.context.active_object
        foot_pad.name = f"Leg_Foot_Pad_{i}"
        assign_material(foot_pad, MATS["Orange_Ribs"])
        apply_bevel(foot_pad, width=0.03, segments=2)
        sub_objects.append(foot_pad)

        # Foot Sole
        bpy.ops.mesh.primitive_cylinder_add(radius=1.0, depth=0.1, vertices=8, location=(foot_x, foot_y, foot_z - 0.15))
        foot_sole = bpy.context.active_object
        foot_sole.name = f"Leg_Foot_Sole_{i}"
        assign_material(foot_sole, MATS["Hazard_Black"])
        sub_objects.append(foot_sole)


    # 3 HANGING HEAVY STEEL SEA ANCHORS
    anchor_angles = [0, 120, 240]
    for j, deg in enumerate(anchor_angles):
        rad = math.radians(deg)
        ax = math.sin(rad) * 2.2
        ay = math.cos(rad) * 2.2
        start_z = -1.1

        # Heavy Link Chains
        link_count = 8
        link_spacing = 0.32
        for l in range(link_count):
            lz = start_z - (l * link_spacing)
            bpy.ops.mesh.primitive_torus_add(major_radius=0.14, minor_radius=0.04, major_segments=12, minor_segments=6, location=(ax, ay, lz))
            chain_link = bpy.context.active_object
            chain_link.name = f"Anchor_Chain_{j}_link_{l}"
            if l % 2 == 1:
                chain_link.rotation_euler = (0, math.pi / 2, 0)
            assign_material(chain_link, MATS["Steel"])
            sub_objects.append(chain_link)

        # Anchor Body
        anchor_z = start_z - (link_count * link_spacing) - 0.4
        
        # Anchor Ring
        bpy.ops.mesh.primitive_torus_add(major_radius=0.22, minor_radius=0.05, major_segments=16, minor_segments=8, location=(ax, ay, anchor_z + 0.4))
        a_ring = bpy.context.active_object
        a_ring.name = f"Anchor_Ring_{j}"
        assign_material(a_ring, MATS["Steel"])
        sub_objects.append(a_ring)

        # Anchor Central Shank
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=1.2, vertices=12, location=(ax, ay, anchor_z - 0.2))
        shank = bpy.context.active_object
        shank.name = f"Anchor_Shank_{j}"
        assign_material(shank, MATS["Steel"])
        apply_bevel(shank, width=0.02, segments=2)
        sub_objects.append(shank)

        # Anchor Stock
        bpy.ops.mesh.primitive_cylinder_add(radius=0.09, depth=0.9, vertices=12, location=(ax, ay, anchor_z + 0.2))
        stock = bpy.context.active_object
        stock.name = f"Anchor_Stock_{j}"
        stock.rotation_euler = (math.pi / 2, 0, 0)
        assign_material(stock, MATS["Steel"])
        sub_objects.append(stock)

        # Anchor Crown & Fluke Arms
        bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=0.3, vertices=12, location=(ax, ay, anchor_z - 0.8))
        crown = bpy.context.active_object
        crown.name = f"Anchor_Crown_{j}"
        assign_material(crown, MATS["Steel"])
        sub_objects.append(crown)

        for side in [-1, 1]:
            bpy.ops.mesh.primitive_torus_add(major_radius=0.55, minor_radius=0.08, major_segments=16, minor_segments=8, location=(ax + (side * 0.35), ay, anchor_z - 0.6))
            arm = bpy.context.active_object
            arm.name = f"Anchor_Arm_{j}_{side}"
            arm.rotation_euler = (math.pi / 2, 0, 0)
            assign_material(arm, MATS["Steel"])
            sub_objects.append(arm)

            bpy.ops.mesh.primitive_cone_add(radius1=0.2, radius2=0.0, depth=0.4, vertices=4, location=(ax + (side * 0.8), ay, anchor_z - 0.35))
            fluke = bpy.context.active_object
            fluke.name = f"Anchor_Fluke_{j}_{side}"
            fluke.rotation_euler = (0, side * math.radians(-30), 0)
            assign_material(fluke, MATS["Steel"])
            sub_objects.append(fluke)

    return sub_objects

# ----------------------------------------------------
# Build Station Scene
# ----------------------------------------------------
print("Building Sci-Fi Underwater Research Station #28...")
build_central_hub()
build_radial_corridors_and_modules()
build_rear_propulsion()
build_legs_and_anchors()

# Ground Floor
bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0, 0, -4.0))
ground = bpy.context.active_object
ground.name = "Sea_Floor_Ground"
m_ground = bpy.data.materials.new(name="Mat_Sea_Floor")
g_bsdf = m_ground.node_tree.nodes.get("Principled BSDF")
g_bsdf.inputs["Base Color"].default_value = (0.12, 0.18, 0.24, 1.0)
g_bsdf.inputs["Roughness"].default_value = 0.75
ground.data.materials.append(m_ground)

# ----------------------------------------------------
# Studio Lighting Setup (High quality key, fill, rim + studio lights)
# ----------------------------------------------------
# Sun Key Light
sun_data = bpy.data.lights.new(name="Key_Sun_Light", type='SUN')
sun_data.energy = 10.0
sun_data.color = (1.0, 0.98, 0.95) # Crisp white key
sun_obj = bpy.data.objects.new(name="Key_Sun_Light", object_data=sun_data)
sun_obj.location = (15.0, -15.0, 20.0)
sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
bpy.context.collection.objects.link(sun_obj)

# Front Studio Area Light
area1_data = bpy.data.lights.new(name="Front_Studio_Light", type='AREA')
area1_data.energy = 5000.0
area1_data.size = 15.0
area1_data.color = (0.9, 0.95, 1.0)
area1_obj = bpy.data.objects.new(name="Front_Studio_Light", object_data=area1_data)
area1_obj.location = (15.0, -20.0, 15.0)
area1_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
bpy.context.collection.objects.link(area1_obj)

# Fill Area Light
fill_data = bpy.data.lights.new(name="Fill_Area_Light", type='AREA')
fill_data.energy = 2500.0
fill_data.size = 15.0
fill_data.color = (0.4, 0.7, 0.9)
fill_obj = bpy.data.objects.new(name="Fill_Area_Light", object_data=fill_data)
fill_obj.location = (-18.0, 10.0, 12.0)
fill_obj.rotation_euler = (math.radians(30), math.radians(-30), math.radians(120))
bpy.context.collection.objects.link(fill_obj)

# Rim Light
rim_data = bpy.data.lights.new(name="Rim_Spot_Light", type='SPOT')
rim_data.energy = 4000.0
rim_data.color = (0.8, 0.95, 1.0)
rim_obj = bpy.data.objects.new(name="Rim_Spot_Light", object_data=rim_data)
rim_obj.location = (0.0, 20.0, 16.0)
rim_obj.rotation_euler = (math.radians(-45), 0, 0)
bpy.context.collection.objects.link(rim_obj)

# ----------------------------------------------------
# Camera Setup: 3/4 Isometric Camera
# Location: (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
# ----------------------------------------------------
cam_data = bpy.data.cameras.new(name="Studio_Camera")
cam_data.lens = 50
cam_obj = bpy.data.objects.new(name="Studio_Camera", object_data=cam_data)
cam_obj.location = (18.0, -22.0, 14.0)

target_loc = (0.0, 0.0, 1.0)
dx = target_loc[0] - cam_obj.location[0]
dy = target_loc[1] - cam_obj.location[1]
dz = target_loc[2] - cam_obj.location[2]

dist_xy = math.sqrt(dx*dx + dy*dy)
pitch = math.atan2(dz, dist_xy)
yaw = math.atan2(dx, dy)

# Add Track To constraint
target_obj = bpy.data.objects.new('CamTarget', None)
target_obj.location = (0, 0, 1.0)
bpy.context.collection.objects.link(target_obj)
tt = cam_obj.constraints.new(type='TRACK_TO')
tt.target = target_obj
tt.track_axis = 'TRACK_NEGATIVE_Z'
tt.up_axis = 'UP_Y'
cam_data.lens = 35

bpy.context.collection.objects.link(cam_obj)
bpy.context.scene.camera = cam_obj

# ----------------------------------------------------
# Export GLB & Render Preview Setup
# ----------------------------------------------------
glb_path = r"E:\naves mmo\client\assets\scifi_underwater_research_station.glb"
preview_png_path = r"E:\naves mmo\blender\scifi_underwater_research_station_preview.png"

os.makedirs(os.path.dirname(glb_path), exist_ok=True)
os.makedirs(os.path.dirname(preview_png_path), exist_ok=True)

# Export GLB using export_scene.gltf
print(f"Exporting GLB model to {glb_path}...")
bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format='GLB'
)
print("GLB export successful!")

# Configure Render Settings
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 64
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.image_settings.file_format = 'PNG'
scene.render.filepath = preview_png_path
scene.view_settings.exposure = 0.5
scene.view_settings.view_transform = 'AgX'

# World environment background color
world = bpy.data.worlds.new(name="Underwater_World")
world.use_nodes = True
bg_node = world.node_tree.nodes.get("Background")
if bg_node:
    bg_node.inputs["Color"].default_value = (0.04, 0.08, 0.14, 1.0)
    bg_node.inputs["Strength"].default_value = 0.8
scene.world = world

print(f"Rendering studio preview PNG to {preview_png_path}...")
bpy.ops.render.render(write_still=True)
print("Preview render completed!")
