import bpy
import math
import os
try:
    from PIL import Image
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

# ----------------------------------------------------
# 1. Clean existing scene completely
# ----------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)

# ----------------------------------------------------
# 2. Color Conversions & Helper Functions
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

# Colors specified in prompt & reference
COLOR_ORANGE        = hex_to_rgba("D85820")  # Industrial Orange Octagonal Dome
COLOR_GRAPHITE      = hex_to_rgba("2B3036")  # Graphite Chassis / Frame
COLOR_HAZARD_YELLOW = hex_to_rgba("EAA823")  # Hazard Yellow / Straps
COLOR_HAZARD_BLACK  = hex_to_rgba("1A1A1A")  # Hazard Black
COLOR_STEEL_DARK    = hex_to_rgba("1A1D20")  # Dark Metallic Treads & Engine
COLOR_STEEL_LIGHT   = hex_to_rgba("7A8288")  # Hydraulics & Structural Pipes
COLOR_TANK_STEEL    = hex_to_rgba("4A5056")  # Pressure Tanks Metallic
COLOR_SPOTLIGHT     = hex_to_rgba("FFF176")  # Warm White Spotlights (#FFF176)
COLOR_CYAN_FLUID    = hex_to_rgba("4DD0E1")  # Glowing Cyan Fluid (#4DD0E1)
COLOR_WINDOW        = hex_to_rgba("1D2A38")  # Dark Tinted Glass

def apply_bevel_and_smooth(obj, width=0.04, segments=3):
    """Applies Bevel modifier and Weighted Normal for crisp AAA sci-fi edges."""
    if not obj or obj.type != 'MESH':
        return
    
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shade_smooth()

    # Bevel Modifier
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    bevel.limit_method = 'ANGLE'
    bevel.angle_limit = math.radians(35)

    # Weighted Normal
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

# ----------------------------------------------------
# 3. Create AAA Materials
# ----------------------------------------------------
def create_materials():
    mats = {}

    # 1. Industrial Orange (#D85820)
    m_orange = bpy.data.materials.new(name="Mat_Industrial_Orange")
    m_orange.use_nodes = True
    bsdf = m_orange.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_ORANGE
    bsdf.inputs["Metallic"].default_value = 0.35
    bsdf.inputs["Roughness"].default_value = 0.32
    mats["Orange"] = m_orange

    # 2. Graphite Chassis (#2B3036) with Micro-Noise PBR
    m_graphite = bpy.data.materials.new(name="Mat_Graphite_Chassis")
    m_graphite.use_nodes = True
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_GRAPHITE
    bsdf.inputs["Metallic"].default_value = 0.85
    bsdf.inputs["Roughness"].default_value = 0.30
    
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 50.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.04
    links.new(noise.outputs["Factor"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mats["Graphite"] = m_graphite

    # 3. Hazard Stripe Procedural Material
    m_hazard = bpy.data.materials.new(name="Mat_Hazard_Stripes")
    m_hazard.use_nodes = True
    nodes = m_hazard.node_tree.nodes
    links = m_hazard.node_tree.links
    bsdf_h = nodes.get("Principled BSDF")
    tex_coord = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value[2] = math.radians(45)
    mapping.inputs["Scale"].default_value[0] = 6.0
    wave = nodes.new("ShaderNodeTexWave")
    wave.inputs["Scale"].default_value = 6.0
    wave.inputs["Distortion"].default_value = 0.0
    val_to_rgb = nodes.new("ShaderNodeValToRGB")
    val_to_rgb.color_ramp.interpolation = 'CONSTANT'
    val_to_rgb.color_ramp.elements[0].position = 0.5
    val_to_rgb.color_ramp.elements[0].color = COLOR_HAZARD_BLACK
    val_to_rgb.color_ramp.elements[1].position = 0.501
    val_to_rgb.color_ramp.elements[1].color = COLOR_HAZARD_YELLOW
    links.new(tex_coord.outputs["Generated"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], wave.inputs["Vector"])
    links.new(wave.outputs["Color"], val_to_rgb.inputs["Factor"])
    links.new(val_to_rgb.outputs["Color"], bsdf_h.inputs["Base Color"])
    bsdf_h.inputs["Roughness"].default_value = 0.35
    mats["Hazard"] = m_hazard

    # 4. Dark Steel for Track Treads & Mechanics
    m_steel_dark = bpy.data.materials.new(name="Mat_Steel_Dark")
    m_steel_dark.use_nodes = True
    bsdf = m_steel_dark.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_STEEL_DARK
    bsdf.inputs["Metallic"].default_value = 0.90
    bsdf.inputs["Roughness"].default_value = 0.25
    mats["SteelDark"] = m_steel_dark

    # 5. Light Steel for Hydraulics & Framework
    m_steel_light = bpy.data.materials.new(name="Mat_Steel_Light")
    m_steel_light.use_nodes = True
    bsdf = m_steel_light.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_STEEL_LIGHT
    bsdf.inputs["Metallic"].default_value = 0.85
    bsdf.inputs["Roughness"].default_value = 0.28
    mats["SteelLight"] = m_steel_light

    # 6. Pressure Tank Metallic Body
    m_tank = bpy.data.materials.new(name="Mat_Tank_Steel")
    m_tank.use_nodes = True
    bsdf = m_tank.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_TANK_STEEL
    bsdf.inputs["Metallic"].default_value = 0.88
    bsdf.inputs["Roughness"].default_value = 0.25
    mats["TankSteel"] = m_tank

    # 7. Yellow Tank Straps (#EAA823)
    m_straps = bpy.data.materials.new(name="Mat_Yellow_Straps")
    m_straps.use_nodes = True
    bsdf = m_straps.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_HAZARD_YELLOW
    bsdf.inputs["Metallic"].default_value = 0.40
    bsdf.inputs["Roughness"].default_value = 0.30
    mats["YellowStraps"] = m_straps

    # 8. Warm White Spotlight Emissive (#FFF176, Strength 8.0)
    m_spot = bpy.data.materials.new(name="Mat_Spotlight_Emit")
    m_spot.use_nodes = True
    bsdf = m_spot.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_SPOTLIGHT
    bsdf.inputs["Emission Color"].default_value = COLOR_SPOTLIGHT
    bsdf.inputs["Emission Strength"].default_value = 8.0
    mats["SpotlightEmit"] = m_spot

    # 9. Glowing Cyan Fluid Emissive (#4DD0E1, Strength 10.0)
    m_cyan = bpy.data.materials.new(name="Mat_Cyan_Fluid")
    m_cyan.use_nodes = True
    bsdf = m_cyan.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_CYAN_FLUID
    bsdf.inputs["Emission Color"].default_value = COLOR_CYAN_FLUID
    bsdf.inputs["Emission Strength"].default_value = 10.0
    mats["CyanFluid"] = m_cyan

    # 10. Window Glass Tinted
    m_win = bpy.data.materials.new(name="Mat_Window_Glass")
    m_win.use_nodes = True
    bsdf = m_win.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_WINDOW
    bsdf.inputs["Metallic"].default_value = 0.1
    bsdf.inputs["Roughness"].default_value = 0.1
    mats["Window"] = m_win

    return mats

# ----------------------------------------------------
# 4. Primitive Mesh Generators & Detailing Helpers
# ----------------------------------------------------
def create_box(name, location, size, mat=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(scale=True, rotation=False)
    if mat:
        obj.data.materials.append(mat)
    return obj

def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0,0,0), mat=None):
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=depth, vertices=vertices, 
        location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    return obj

def create_sphere(name, location, radius, segments=32, ring_count=16, mat=None):
    bpy.ops.mesh.primitive_uv_sphere_add(
        radius=radius, segments=segments, ring_count=ring_count,
        location=location
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    return obj

def create_octagonal_dome(name, location, radius, height, mat=None):
    """Creates a faceted octagonal central dome for the station core."""
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=height, vertices=8, 
        location=location
    )
    obj = bpy.context.active_object
    obj.name = name
    # Rotate by 22.5 deg for symmetrical front facet
    obj.rotation_euler[2] = math.radians(22.5)
    if mat:
        obj.data.materials.append(mat)
    return obj

# ----------------------------------------------------
# 5. Build Main Heavy Station Modules
# ----------------------------------------------------
def build_mining_station(mats):
    station_root = bpy.data.objects.new("Station_Root", None)
    bpy.context.collection.objects.link(station_root)

    # ------------------------------------------------
    # A. Graphite Heavy Chassis & Under-Carriage
    # ------------------------------------------------
    chassis_base = create_box(
        "Chassis_Base", (0.0, 0.0, 1.6), (6.2, 9.5, 1.2), mats["Graphite"]
    )
    chassis_base.parent = station_root
    apply_bevel_and_smooth(chassis_base, width=0.05)

    # Lower Skid / Underbelly Armor
    underbelly = create_box(
        "Underbelly_Armor", (0.0, 0.0, 0.7), (5.4, 8.5, 0.8), mats["SteelDark"]
    )
    underbelly.parent = station_root
    apply_bevel_and_smooth(underbelly, width=0.04)

    # Side Structural Mounting Plates for Outriggers & Suspension
    for side in [-1, 1]:
        plate = create_box(
            f"Side_Mount_Plate_{side}", (side * 3.15, 0.0, 1.6), (0.4, 8.8, 1.0), mats["SteelDark"]
        )
        plate.parent = station_root
        apply_bevel_and_smooth(plate, width=0.03)

    # ------------------------------------------------
    # B. Central Octagonal Orange Dome Core (#D85820)
    # ------------------------------------------------
    # Main Octagonal Dome Body
    oct_dome = create_octagonal_dome(
        "Octagonal_Orange_Dome", (0.0, 0.0, 3.8), radius=3.2, height=3.0, mat=mats["Orange"]
    )
    oct_dome.parent = station_root
    apply_bevel_and_smooth(oct_dome, width=0.05)

    # Upper Sloped Octagonal Roof Cap
    roof_cap = create_octagonal_dome(
        "Dome_Roof_Cap", (0.0, 0.0, 5.5), radius=2.6, height=0.6, mat=mats["Graphite"]
    )
    roof_cap.parent = station_root
    apply_bevel_and_smooth(roof_cap, width=0.04)

    # Dome Reinforced Base Ring
    base_ring = create_cylinder(
        "Dome_Base_Ring", (0.0, 0.0, 2.3), radius=3.35, depth=0.3, vertices=16, mat=mats["SteelDark"]
    )
    base_ring.parent = station_root
    apply_bevel_and_smooth(base_ring, width=0.03)

    # Inset Command Glass Windows around the Octagon
    for i in range(8):
        angle = math.radians(i * 45 + 22.5)
        wx = math.sin(angle) * 3.05
        wy = math.cos(angle) * 3.05
        win = create_box(
            f"Dome_Window_{i}", (wx, wy, 4.3), (0.7, 0.15, 0.5), mats["Window"]
        )
        win.rotation_euler[2] = -angle
        win.parent = station_root
        
        # Window Bevel Frame
        wframe = create_box(
            f"Dome_Window_Frame_{i}", (wx, wy, 4.3), (0.85, 0.22, 0.65), mats["Graphite"]
        )
        wframe.rotation_euler[2] = -angle
        wframe.parent = station_root
        apply_bevel_and_smooth(wframe, width=0.02)

    # Roof Deck Maintenance Equipment & Vents
    vent1 = create_box("Roof_Vent_1", (-1.1, 0.8, 5.9), (0.8, 1.2, 0.25), mats["SteelDark"])
    vent1.parent = station_root
    vent2 = create_box("Roof_Vent_2", (1.1, 0.8, 5.9), (0.8, 1.2, 0.25), mats["SteelDark"])
    vent2.parent = station_root

    # Roof Antennas Mast & Radar Dish
    antenna_base = create_cylinder("Antenna_Base", (0.0, 1.2, 5.9), 0.25, 0.4, mat=mats["SteelLight"])
    antenna_base.parent = station_root
    antenna_mast = create_cylinder("Antenna_Mast", (0.0, 1.2, 6.8), 0.05, 1.8, mat=mats["SteelLight"])
    antenna_mast.parent = station_root

    radar_dish = create_cylinder("Radar_Dish", (-1.2, -1.0, 6.1), 0.65, 0.1, vertices=16, mat=mats["Orange"])
    radar_dish.rotation_euler = (math.radians(35), math.radians(-20), 0)
    radar_dish.parent = station_root

    # Rear Roof Mini-Crane (Mini-grúa trasera en el techo)
    crane_base = create_cylinder("Crane_Base", (0.0, -2.2, 5.9), 0.35, 0.4, mat=mats["Graphite"])
    crane_base.parent = station_root
    crane_boom = create_box("Crane_Boom", (0.0, -2.8, 6.6), (0.18, 1.6, 0.18), mats["Orange"])
    crane_boom.rotation_euler[0] = math.radians(25)
    crane_boom.parent = station_root
    apply_bevel_and_smooth(crane_boom, width=0.02)
    
    crane_piston = create_cylinder("Crane_Piston", (0.0, -2.5, 6.25), 0.04, 0.7, mat=mats["SteelLight"])
    crane_piston.rotation_euler[0] = math.radians(45)
    crane_piston.parent = station_root

    crane_hook = create_cylinder("Crane_Hook", (0.0, -3.4, 6.0), 0.02, 0.8, mat=mats["SteelDark"])
    crane_hook.parent = station_root

    # ------------------------------------------------
    # C. 4 Continuous Heavy Track Assemblies (4 Orugas Masivas)
    # Positions: Front-Left (-3.8, 4.0), Front-Right (3.8, 4.0),
    #            Rear-Left (-3.8, -4.0), Rear-Right (3.8, -4.0)
    # ------------------------------------------------
    track_positions = [
        ("FL", -3.8,  3.8),
        ("FR",  3.8,  3.8),
        ("RL", -3.8, -3.8),
        ("RR",  3.8, -3.8),
    ]

    for label, tx, ty in track_positions:
        t_root = bpy.data.objects.new(f"Track_Assembly_{label}", None)
        t_root.location = (tx, ty, 0.0)
        t_root.parent = station_root
        bpy.context.collection.objects.link(t_root)

        # Track Frame / Side Armor Plates
        t_frame = create_box(f"Track_Frame_{label}", (0, 0, 0.85), (0.9, 3.4, 0.9), mats["Graphite"])
        t_frame.parent = t_root
        apply_bevel_and_smooth(t_frame, width=0.04)

        # Front & Rear Sprocket / Idler Wheels
        sprocket_f = create_cylinder(f"Sprocket_F_{label}", (0, 1.4, 0.85), 0.45, 0.85, vertices=16, 
                                     rotation=(0, math.radians(90), 0), mat=mats["SteelDark"])
        sprocket_f.parent = t_root
        apply_bevel_and_smooth(sprocket_f, width=0.02)

        sprocket_r = create_cylinder(f"Sprocket_R_{label}", (0, -1.4, 0.85), 0.45, 0.85, vertices=16, 
                                     rotation=(0, math.radians(90), 0), mat=mats["SteelDark"])
        sprocket_r.parent = t_root
        apply_bevel_and_smooth(sprocket_r, width=0.02)

        # Road Rollers (Bogies)
        for rx in [-0.9, -0.3, 0.3, 0.9]:
            roller = create_cylinder(f"Roller_{label}_{rx}", (0, rx, 0.5), 0.28, 0.80, vertices=12,
                                     rotation=(0, math.radians(90), 0), mat=mats["SteelLight"])
            roller.parent = t_root

        # Continuous Track Tread Belt / Individual Link Pads
        # Upper track run
        upper_run = create_box(f"Track_Run_Upper_{label}", (0, 0, 1.35), (0.95, 2.9, 0.12), mats["SteelDark"])
        upper_run.parent = t_root
        apply_bevel_and_smooth(upper_run, width=0.02)
        # Lower track ground run
        lower_run = create_box(f"Track_Run_Lower_{label}", (0, 0, 0.15), (0.95, 2.9, 0.12), mats["SteelDark"])
        lower_run.parent = t_root
        apply_bevel_and_smooth(lower_run, width=0.02)

        # Front & Rear Curved Tread Belts
        front_curved = create_cylinder(f"Track_Cap_F_{label}", (0, 1.4, 0.85), 0.52, 0.94, vertices=16,
                                       rotation=(0, math.radians(90), 0), mat=mats["SteelDark"])
        front_curved.parent = t_root
        rear_curved = create_cylinder(f"Track_Cap_R_{label}", (0, -1.4, 0.85), 0.52, 0.94, vertices=16,
                                      rotation=(0, math.radians(90), 0), mat=mats["SteelDark"])
        rear_curved.parent = t_root

        # Dual Hydraulic Shock Absorbers connecting track assembly to main chassis
        shock_dir = -1 if tx < 0 else 1
        for sy in [-0.8, 0.8]:
            # Cylinder Outer Sleeve
            sleeve = create_cylinder(f"Shock_Sleeve_{label}_{sy}", (shock_dir * 0.4, sy, 1.5), 0.12, 0.7, mat=mats["SteelDark"])
            sleeve.parent = t_root
            apply_bevel_and_smooth(sleeve, width=0.015)
            # Piston Rod
            piston = create_cylinder(f"Shock_Piston_{label}_{sy}", (shock_dir * 0.4, sy, 1.85), 0.07, 0.6, mat=mats["SteelLight"])
            piston.parent = t_root
            # Yellow Accent Ring
            ring = create_cylinder(f"Shock_Ring_{label}_{sy}", (shock_dir * 0.4, sy, 1.6), 0.13, 0.08, mat=mats["YellowStraps"])
            ring.parent = t_root

    # ------------------------------------------------
    # D. 4 Spherical Pressure Tanks Lateral (4 Tanques Esféricos)
    # Mounted on tubular outrigger arms (2 Port, 2 Starboard)
    # Positions: Port Front (-4.8, 2.2), Port Rear (-4.8, -2.2)
    #            Starboard Front (4.8, 2.2), Starboard Rear (4.8, -2.2)
    # ------------------------------------------------
    tank_positions = [
        ("PF", -4.8,  2.2, 2.5),
        ("PR", -4.8, -2.2, 2.5),
        ("SF",  4.8,  2.2, 2.5),
        ("SR",  4.8, -2.2, 2.5),
    ]

    for label, px, py, pz in tank_positions:
        # Outrigger Tubular Arm connecting chassis to tank
        arm_dir = -1 if px < 0 else 1
        arm = create_cylinder(f"Outrigger_Arm_{label}", (arm_dir * 3.8, py, pz - 0.5), 0.18, 2.2, 
                              rotation=(0, math.radians(90 * arm_dir), 0), mat=mats["SteelLight"])
        arm.parent = station_root
        apply_bevel_and_smooth(arm, width=0.02)

        # Diagonal Strut Bracket
        strut = create_cylinder(f"Outrigger_Strut_{label}", (arm_dir * 3.6, py, pz - 0.9), 0.12, 1.6,
                                rotation=(0, math.radians(45 * arm_dir), 0), mat=mats["SteelDark"])
        strut.parent = station_root

        # Spherical Pressure Tank
        tank_sphere = create_sphere(f"Pressure_Tank_{label}", (px, py, pz), radius=1.35, segments=32, ring_count=24, mat=mats["TankSteel"])
        tank_sphere.parent = station_root
        apply_bevel_and_smooth(tank_sphere, width=0.03)

        # Equatorial Weld Seam Ring
        weld_ring = create_cylinder(f"Tank_Weld_{label}", (px, py, pz), 1.37, 0.08, vertices=32, mat=mats["SteelDark"])
        weld_ring.parent = station_root

        # Top Inspection Hatch & Pressure Relief Valve
        hatch = create_cylinder(f"Tank_Hatch_{label}", (px, py, pz + 1.32), 0.35, 0.12, vertices=16, mat=mats["Graphite"])
        hatch.parent = station_root
        valve = create_cylinder(f"Tank_Valve_{label}", (px, py, pz + 1.42), 0.08, 0.25, vertices=12, mat=mats["YellowStraps"])
        valve.parent = station_root

        # Yellow Support Straps / Cinchas Amarillas (#EAA823)
        # 2 Crisscross / Horizontal Straps wrapping around the sphere
        strap_h1 = create_cylinder(f"Strap_H1_{label}", (px, py, pz + 0.45), 1.37, 0.14, vertices=32, mat=mats["YellowStraps"])
        strap_h1.parent = station_root
        strap_h2 = create_cylinder(f"Strap_H2_{label}", (px, py, pz - 0.45), 1.37, 0.14, vertices=32, mat=mats["YellowStraps"])
        strap_h2.parent = station_root

        # Vertical Strap Band
        strap_v = create_cylinder(f"Strap_V_{label}", (px, py, pz), 1.37, 0.14, vertices=32,
                                  rotation=(math.radians(90), 0, 0), mat=mats["YellowStraps"])
        strap_v.parent = station_root

        # Heavy Connecting Pipe to Core
        pipe = create_cylinder(f"Tank_Pipe_{label}", (arm_dir * 3.4, py, pz), 0.09, 1.8,
                               rotation=(0, math.radians(90 * arm_dir), 0), mat=mats["Orange"])
        pipe.parent = station_root

    # ------------------------------------------------
    # E. Front Airlock Entrance & Spotlights (Esclusa Hazard y Focos)
    # ------------------------------------------------
    # Recessed Front Door Vestibule Frame
    vestibule = create_box("Front_Vestibule", (0.0, 4.75, 2.5), (1.8, 0.6, 1.6), mats["Graphite"])
    vestibule.parent = station_root
    apply_bevel_and_smooth(vestibule, width=0.04)

    # Airlock Frame with Hazard Stripes (#EAA823 / #1A1A1A at 45°)
    hazard_frame = create_box("Airlock_Hazard_Frame", (0.0, 5.02, 2.5), (1.5, 0.12, 1.3), mats["Hazard"])
    hazard_frame.parent = station_root
    apply_bevel_and_smooth(hazard_frame, width=0.03)

    # Inset Metallic Door
    airlock_door = create_box("Airlock_Door", (0.0, 4.96, 2.5), (1.1, 0.1, 1.0), mats["SteelDark"])
    airlock_door.parent = station_root
    apply_bevel_and_smooth(airlock_door, width=0.02)

    # Door Center Handle & Status Light
    door_handle = create_box("Door_Handle", (0.2, 5.03, 2.5), (0.1, 0.08, 0.3), mats["YellowStraps"])
    door_handle.parent = station_root

    # 2 Warm White Front Spotlights (#FFF176, Strength 8.0)
    spot_positions = [
        ("Spot_L", -1.2, 5.0, 3.2),
        ("Spot_R",  1.2, 5.0, 3.2),
    ]

    for s_name, sx, sy, sz in spot_positions:
        # Spotlight Housing Body
        spot_housing = create_cylinder(f"{s_name}_Housing", (sx, sy, sz), 0.22, 0.35, vertices=16,
                                       rotation=(math.radians(90), 0, 0), mat=mats["Graphite"])
        spot_housing.parent = station_root
        apply_bevel_and_smooth(spot_housing, width=0.02)

        # Emissive Glass Lens (#FFF176)
        spot_lens = create_cylinder(f"{s_name}_Lens", (sx, sy + 0.17, sz), 0.19, 0.04, vertices=16,
                                    rotation=(math.radians(90), 0, 0), mat=mats["SpotlightEmit"])
        spot_lens.parent = station_root

        # Protective Metal Cage Grill
        grill = create_box(f"{s_name}_Grill", (sx, sy + 0.19, sz), (0.38, 0.02, 0.38), mats["SteelDark"])
        grill.parent = station_root

        # Actual Blender Point Light for real illumination in Blender 5.x
        sp_light_data = bpy.data.lights.new(name=f"{s_name}_LightData", type='POINT')
        sp_light_data.color = (1.0, 0.945, 0.463)  # #FFF176 linear sRGB approx
        sp_light_data.energy = 500.0  # Bright warm spotlight
        sp_light_obj = bpy.data.objects.new(name=f"{s_name}_PointLight", object_data=sp_light_data)
        sp_light_obj.location = (sx, sy + 0.3, sz)
        sp_light_obj.parent = station_root
        bpy.context.collection.objects.link(sp_light_obj)

    # ------------------------------------------------
    # F. Popa with Reactor Engine Nozzle & Glowing Cyan Container
    # ------------------------------------------------
    # Popa Rear Module Frame
    popa_housing = create_box("Popa_Module", (0.0, -4.75, 2.5), (3.6, 1.2, 2.0), mats["Graphite"])
    popa_housing.parent = station_root
    apply_bevel_and_smooth(popa_housing, width=0.05)

    # Massive Circular Reactor Engine Nozzle / Main Thruster
    reactor_base = create_cylinder("Reactor_Mount", (0.0, -5.35, 2.2), 1.1, 0.3, vertices=24,
                                   rotation=(math.radians(90), 0, 0), mat=mats["SteelDark"])
    reactor_base.parent = station_root
    apply_bevel_and_smooth(reactor_base, width=0.03)

    reactor_bell = create_cylinder("Reactor_Nozzle_Bell", (0.0, -5.6, 2.2), 0.95, 0.5, vertices=24,
                                   rotation=(math.radians(90), 0, 0), mat=mats["SteelDark"])
    reactor_bell.parent = station_root
    apply_bevel_and_smooth(reactor_bell, width=0.03)

    # Reactor Interior Glow Rim
    reactor_core = create_cylinder("Reactor_Core_Glow", (0.0, -5.55, 2.2), 0.7, 0.1, vertices=24,
                                   rotation=(math.radians(90), 0, 0), mat=mats["SpotlightEmit"])
    reactor_core.parent = station_root

    # 2 Upper Exhaust Stacks / Pipes rising from popa deck
    for side in [-1, 1]:
        ex_pipe = create_cylinder(f"Exhaust_Pipe_{side}", (side * 1.2, -4.6, 3.8), 0.18, 1.2, vertices=16, mat=mats["SteelDark"])
        ex_pipe.parent = station_root
        apply_bevel_and_smooth(ex_pipe, width=0.02)
        
        ex_tip = create_cylinder(f"Exhaust_Tip_{side}", (side * 1.2, -4.6, 4.45), 0.22, 0.15, vertices=16, mat=mats["Graphite"])
        ex_tip.parent = station_root

    # Vertical Glowing Cyan Fluid Container (#4DD0E1, Strength 10.0)
    cyan_tube_base = create_cylinder("Cyan_Tube_Base", (1.4, -3.6, 2.6), 0.35, 0.2, vertices=16, mat=mats["Graphite"])
    cyan_tube_base.parent = station_root

    cyan_tube_top = create_cylinder("Cyan_Tube_Top", (1.4, -3.6, 4.2), 0.35, 0.2, vertices=16, mat=mats["Graphite"])
    cyan_tube_top.parent = station_root

    # Inner Glowing Cyan Fluid Cylinder
    cyan_fluid_core = create_cylinder("Cyan_Fluid_Core", (1.4, -3.6, 3.4), 0.28, 1.4, vertices=20, mat=mats["CyanFluid"])
    cyan_fluid_core.parent = station_root

    # Outer Glass Sheath
    cyan_glass = create_cylinder("Cyan_Glass_Sheath", (1.4, -3.6, 3.4), 0.32, 1.42, vertices=20, mat=mats["Window"])
    cyan_glass.parent = station_root

    # Corresponding Blender Point Light for cyan ambient glow
    cyan_light_data = bpy.data.lights.new(name="Cyan_Fluid_LightData", type='POINT')
    cyan_light_data.color = (0.302, 0.820, 0.882)  # #4DD0E1 linear sRGB
    cyan_light_data.energy = 400.0  # Vibrant cyan glow
    cyan_light_obj = bpy.data.objects.new(name="Cyan_Fluid_PointLight", object_data=cyan_light_data)
    cyan_light_obj.location = (1.4, -3.6, 3.4)
    cyan_light_obj.parent = station_root
    bpy.context.collection.objects.link(cyan_light_obj)

    print("Mobile Mining Station asset built successfully with all 6 AAA specification modules!")

# ----------------------------------------------------
# 6. Studio Lighting & Scene Setup
# ----------------------------------------------------
def setup_lighting():
    # Sun Light (Key Light)
    sun_data = bpy.data.lights.new(name="Sun_Key_Light", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.97, 0.92)
    sun_obj = bpy.data.objects.new(name="Sun_Key_Light", object_data=sun_data)
    sun_obj.location = (20.0, -20.0, 25.0)
    sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
    bpy.context.collection.objects.link(sun_obj)

    # Studio Front Soft Area Light
    area1_data = bpy.data.lights.new(name="Front_Studio_Light", type='AREA')
    area1_data.energy = 4500.0
    area1_data.size = 18.0
    area1_data.color = (0.92, 0.95, 1.0)
    area1_obj = bpy.data.objects.new(name="Front_Studio_Light", object_data=area1_data)
    area1_obj.location = (18.0, -22.0, 16.0)
    area1_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
    bpy.context.collection.objects.link(area1_obj)

    # Cool Cyan Fill Area Light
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
# 7. Camera Setup (3/4 Isometric)
# Location: (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.0)
# ----------------------------------------------------
def setup_camera():
    cam_data = bpy.data.cameras.new(name="Studio_Camera")
    cam_data.lens = 42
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
# 8. Main Execution Entry Point
# ----------------------------------------------------
def main():
    print("Building Sci-Fi Station Asset #31: Tracked Mobile Mining Station...")
    
    mats = create_materials()
    build_mining_station(mats)
    setup_lighting()
    setup_camera()

    # Paths as specified
    glb_path = r"E:\naves mmo\client\assets\scifi_tracked_mobile_mining_station.glb"
    preview_png_path = r"E:\naves mmo\blender\scifi_tracked_mobile_mining_station_preview.png"

    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(os.path.dirname(preview_png_path), exist_ok=True)

    # ------------------------------------------------
    # Export GLB Model
    # ------------------------------------------------
    print(f"Exporting GLB model to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB'
    )
    print("GLB export completed successfully!")

    # ------------------------------------------------
    # Render Preview PNG (Cycles, 1920x1080)
    # ------------------------------------------------
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 64
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = preview_png_path
    scene.view_settings.exposure = 0.5
    scene.view_settings.view_transform = 'AgX'

    # World Environment Background
    world = bpy.data.worlds.new(name="Studio_World")
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs["Color"].default_value = (0.05, 0.07, 0.10, 1.0)
        bg_node.inputs["Strength"].default_value = 0.7
    scene.world = world

    print(f"Rendering preview PNG to: {preview_png_path}")
    bpy.ops.render.render(write_still=True)
    print("Preview render finished successfully!")

    # ------------------------------------------------
    # Verification: PIL Image check for non-black output
    # ------------------------------------------------
    if HAS_PIL and os.path.exists(preview_png_path):
        img = Image.open(preview_png_path)
        extrema = img.getextrema()
        print(f"PIL Verification - Image Size: {img.size}, Extrema: {extrema}")
        has_content = any(e[1] > 10 for e in extrema[:3])
        if has_content:
            print("SUCCESS: Preview image verified with valid render content!")
        else:
            print("WARNING: Preview image appears pitch black!")
    else:
        print(f"Render output saved to {preview_png_path} (Size: {os.path.getsize(preview_png_path) if os.path.exists(preview_png_path) else 'N/A'} bytes)")

if __name__ == "__main__":
    main()
