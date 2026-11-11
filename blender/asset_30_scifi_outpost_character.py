import bpy
import math
import os
try:
    from PIL import Image
    HAS_PIL = True
except ImportError:
    HAS_PIL = False

# ----------------------------------------------------
# Clean existing scene completely
# ----------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)

# ----------------------------------------------------
# Color Conversions & Helper Functions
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
COLOR_ORANGE = hex_to_rgba("DF6E2B")       # Industrial Orange
COLOR_GRAPHITE = hex_to_rgba("363B42")     # Graphite Chassis
COLOR_HAZARD_YELLOW = hex_to_rgba("EAA627")# Hazard Yellow
COLOR_HAZARD_BLACK = hex_to_rgba("1A1A1A") # Hazard Black
COLOR_HABITAT_WIN = hex_to_rgba("5B7B8E")  # Habitat Window Glass
COLOR_DARK_STEEL = hex_to_rgba("2B3036")   # Dark Steel
COLOR_LIGHT_STEEL = hex_to_rgba("6C757D")  # Light Steel
COLOR_SOLAR_BLUE = hex_to_rgba("1B3B6F")   # Solar Panel Blue
COLOR_RESOURCE_AMBER = hex_to_rgba("FFAA22") # Resource Core Amber Glow
COLOR_CYAN_EMIT = hex_to_rgba("00E5FF")    # Cyan Thruster/Status Glow
COLOR_WHITE_EMIT = hex_to_rgba("FFFFFF")   # Headlight White Emit
COLOR_TIRE_RUBBER = hex_to_rgba("1C1E22")  # Rover Tire Rubber

# ----------------------------------------------------
# Create Materials
# ----------------------------------------------------
def create_materials():
    mats = {}

    # 1. Industrial Orange (#DF6E2B)
    m_orange = bpy.data.materials.new(name="Mat_Industrial_Orange")
    bsdf = m_orange.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_ORANGE
    bsdf.inputs["Metallic"].default_value = 0.35
    bsdf.inputs["Roughness"].default_value = 0.30
    mats["Orange"] = m_orange

    # 2. Graphite Chassis (#363B42) with Micro-Noise PBR
    m_graphite = bpy.data.materials.new(name="Mat_Graphite_Chassis")
    bsdf = m_graphite.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_GRAPHITE
    bsdf.inputs["Metallic"].default_value = 0.85
    bsdf.inputs["Roughness"].default_value = 0.32
    nodes = m_graphite.node_tree.nodes
    links = m_graphite.node_tree.links
    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 45.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.04
    links.new(noise.outputs["Factor"], bump.inputs["Height"])
    links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    mats["Graphite"] = m_graphite

    # 3. Hazard Stripe Procedural Material
    m_hazard = bpy.data.materials.new(name="Mat_Hazard_Stripes")
    nodes = m_hazard.node_tree.nodes
    links = m_hazard.node_tree.links
    bsdf_h = nodes.get("Principled BSDF")
    tex_coord = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value[2] = math.radians(45)
    mapping.inputs["Scale"].default_value[0] = 6.0
    wave = nodes.new("ShaderNodeTexWave")
    wave.inputs["Scale"].default_value = 5.0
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
    bsdf_h.inputs["Roughness"].default_value = 0.4
    mats["Hazard"] = m_hazard

    # 4. Habitat Window Glass (#5B7B8E)
    m_window = bpy.data.materials.new(name="Mat_Habitat_Window")
    bsdf = m_window.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_HABITAT_WIN
    bsdf.inputs["Roughness"].default_value = 0.10
    bsdf.inputs["Transmission Weight"].default_value = 0.50
    bsdf.inputs["Emission Color"].default_value = COLOR_HABITAT_WIN
    bsdf.inputs["Emission Strength"].default_value = 2.0
    mats["Habitat_Window"] = m_window

    # 5. Transparent Silo Glass
    m_glass = bpy.data.materials.new(name="Mat_Silo_Glass")
    bsdf = m_glass.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.85, 0.95, 1.0, 0.25)
    bsdf.inputs["Roughness"].default_value = 0.08
    bsdf.inputs["Transmission Weight"].default_value = 0.90
    bsdf.inputs["IOR"].default_value = 1.48
    mats["Glass"] = m_glass

    # 6. Silo Resource Core (Amber Glow)
    m_core = bpy.data.materials.new(name="Mat_Resource_Core")
    bsdf = m_core.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_RESOURCE_AMBER
    bsdf.inputs["Emission Color"].default_value = COLOR_RESOURCE_AMBER
    bsdf.inputs["Emission Strength"].default_value = 4.0
    bsdf.inputs["Roughness"].default_value = 0.5
    mats["Resource_Core"] = m_core

    # 7. Dark Steel
    m_dark_steel = bpy.data.materials.new(name="Mat_Dark_Steel")
    bsdf = m_dark_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_DARK_STEEL
    bsdf.inputs["Metallic"].default_value = 0.90
    bsdf.inputs["Roughness"].default_value = 0.35
    mats["Dark_Steel"] = m_dark_steel

    # 8. Light Steel
    m_light_steel = bpy.data.materials.new(name="Mat_Light_Steel")
    bsdf = m_light_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_LIGHT_STEEL
    bsdf.inputs["Metallic"].default_value = 0.88
    bsdf.inputs["Roughness"].default_value = 0.25
    mats["Light_Steel"] = m_light_steel

    # 9. Solar Blue Panel
    m_solar = bpy.data.materials.new(name="Mat_Solar_Panel")
    bsdf = m_solar.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_SOLAR_BLUE
    bsdf.inputs["Metallic"].default_value = 0.95
    bsdf.inputs["Roughness"].default_value = 0.15
    mats["Solar"] = m_solar

    # 10. Emissive Lights
    m_cyan_emit = bpy.data.materials.new(name="Mat_Cyan_Emit")
    bsdf = m_cyan_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_CYAN_EMIT
    bsdf.inputs["Emission Color"].default_value = COLOR_CYAN_EMIT
    bsdf.inputs["Emission Strength"].default_value = 12.0
    mats["Cyan_Emit"] = m_cyan_emit

    m_white_emit = bpy.data.materials.new(name="Mat_White_Emit")
    bsdf = m_white_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_WHITE_EMIT
    bsdf.inputs["Emission Color"].default_value = COLOR_WHITE_EMIT
    bsdf.inputs["Emission Strength"].default_value = 15.0
    mats["White_Emit"] = m_white_emit

    m_amber_emit = bpy.data.materials.new(name="Mat_Amber_Emit")
    bsdf = m_amber_emit.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_RESOURCE_AMBER
    bsdf.inputs["Emission Color"].default_value = COLOR_RESOURCE_AMBER
    bsdf.inputs["Emission Strength"].default_value = 10.0
    mats["Amber_Emit"] = m_amber_emit

    # 11. Tire Rubber
    m_tire = bpy.data.materials.new(name="Mat_Tire_Rubber")
    bsdf = m_tire.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = COLOR_TIRE_RUBBER
    bsdf.inputs["Metallic"].default_value = 0.05
    bsdf.inputs["Roughness"].default_value = 0.85
    mats["Tire"] = m_tire

    return mats

MATS = create_materials()

# ----------------------------------------------------
# Geometry Helpers
# ----------------------------------------------------
def apply_bevel_and_smooth(obj, width=0.04, segments=3):
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.shade_smooth()
    
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(35.0)
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def add_box(name, size, location, rotation=(0,0,0), material=None, bevel=True):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = size
    obj.rotation_euler = rotation
    bpy.ops.object.transform_apply(scale=True, rotation=False)
    if material:
        obj.data.materials.append(material)
    if bevel:
        apply_bevel_and_smooth(obj, width=min(size)*0.06, segments=3)
    return obj

def add_cylinder(name, radius, depth, location, rotation=(0,0,0), vertices=32, material=None, bevel=False):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=vertices, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    bpy.ops.object.transform_apply(scale=True, rotation=False)
    if material:
        obj.data.materials.append(material)
    if bevel:
        apply_bevel_and_smooth(obj, width=radius*0.05, segments=3)
    return obj

# ----------------------------------------------------
# 1. Ground & Structural Stilts/Trusses
# ----------------------------------------------------
def build_ground_and_foundation():
    # Ground terrain plate
    bpy.ops.mesh.primitive_plane_add(size=60.0, location=(0, 0, 0.0))
    ground = bpy.context.active_object
    ground.name = "Outpost_Ground_Terrain"
    m_ground = bpy.data.materials.new(name="Mat_Ground_Terrain")
    g_bsdf = m_ground.node_tree.nodes.get("Principled BSDF")
    g_bsdf.inputs["Base Color"].default_value = hex_to_rgba("14181F")
    g_bsdf.inputs["Roughness"].default_value = 0.85
    ground.data.materials.append(m_ground)

    # Base Concrete Pad / Steel Deck under central facility
    add_box("Base_Pad", (16.0, 14.0, 0.4), (0, 0, 0.2), material=MATS["Graphite"], bevel=True)

    # Steel Stilt Columns supporting elevated sections
    stilt_coords = [
        (-6.0, -4.5), (-6.0, 4.5), (6.0, -4.5), (6.0, 4.5),
        (-2.0, -4.5), (-2.0, 4.5), (2.0, -4.5), (2.0, 4.5),
        (8.5, -3.0), (8.5, 3.0), (12.0, -3.0), (12.0, 3.0)
    ]
    for x, y in stilt_coords:
        # Vertical column
        add_cylinder(f"Stilt_Leg_{x}_{y}", 0.25, 2.2, (x, y, 1.1), material=MATS["Dark_Steel"], bevel=False)
        # Footing plate
        add_box(f"Stilt_Foot_{x}_{y}", (0.8, 0.8, 0.2), (x, y, 0.5), material=MATS["Graphite"], bevel=True)

# ----------------------------------------------------
# 2. Central Elevated Orange Bunker
# ----------------------------------------------------
def build_central_bunker():
    # Main Orange Bunker Body (Z elevated 2.2 to 5.2)
    bunker_center = (0.0, 0.0, 3.7)
    add_box("Central_Bunker_Main", (10.0, 8.0, 3.0), bunker_center, material=MATS["Orange"], bevel=True)

    # Graphite Lower Undercarriage Frame
    add_box("Bunker_Undercarriage", (10.4, 8.4, 0.6), (0.0, 0.0, 2.0), material=MATS["Graphite"], bevel=True)

    # Graphite Perimeter Trim Band
    add_box("Bunker_Trim_Band", (10.3, 8.3, 0.3), (0.0, 0.0, 3.7), material=MATS["Graphite"], bevel=True)

    # Side Reinforcement Ribs
    for x in [-4.2, -2.1, 0.0, 2.1, 4.2]:
        add_box(f"Rib_Front_{x}", (0.3, 0.2, 2.8), (x, -4.05, 3.7), material=MATS["Dark_Steel"], bevel=False)
        add_box(f"Rib_Back_{x}", (0.3, 0.2, 2.8), (x, 4.05, 3.7), material=MATS["Dark_Steel"], bevel=False)

    # Solar Panel Array on Central Roof
    solar_base = add_box("Roof_Solar_Frame", (3.5, 2.5, 0.15), (0.0, 0.0, 5.28), material=MATS["Graphite"], bevel=True)
    add_box("Roof_Solar_Cells", (3.3, 2.3, 0.05), (0.0, 0.0, 5.38), material=MATS["Solar"], bevel=False)

# ----------------------------------------------------
# 3. Observation / Command Dome on Top
# ----------------------------------------------------
def build_observation_dome():
    # Trapezoidal Observation Tower Base
    add_box("Command_Tower_Base", (4.2, 3.6, 1.4), (0.0, 0.0, 5.9), material=MATS["Graphite"], bevel=True)
    
    # Slanted / Trapezoidal Glass Window Ring
    add_box("Command_Dome_Cabin", (3.8, 3.2, 1.0), (0.0, 0.0, 7.0), material=MATS["Orange"], bevel=True)
    # Slanted Dark Windows
    add_box("Command_Window_Front", (3.2, 0.1, 0.6), (0.0, -1.55, 7.0), material=MATS["Habitat_Window"], bevel=False)
    add_box("Command_Window_Back", (3.2, 0.1, 0.6), (0.0, 1.55, 7.0), material=MATS["Habitat_Window"], bevel=False)
    add_box("Command_Window_Left", (0.1, 2.6, 0.6), (-1.85, 0.0, 7.0), material=MATS["Habitat_Window"], bevel=False)
    add_box("Command_Window_Right", (0.1, 2.6, 0.6), (1.85, 0.0, 7.0), material=MATS["Habitat_Window"], bevel=False)

    # Roof Cap
    add_box("Command_Roof_Cap", (3.9, 3.3, 0.3), (0.0, 0.0, 7.6), material=MATS["Graphite"], bevel=True)

    # Satellite Dish Antenna
    dish_stem = add_cylinder("Satellite_Stem", 0.08, 0.8, (1.2, 0.8, 8.0), material=MATS["Dark_Steel"])
    dish = add_cylinder("Satellite_Dish", 0.7, 0.1, (1.2, 0.8, 8.4), rotation=(math.radians(35), math.radians(20), 0), material=MATS["Light_Steel"])
    add_cylinder("Dish_Feed", 0.05, 0.4, (1.3, 0.6, 8.6), material=MATS["Dark_Steel"])

    # High Communication Antenna Spire Array
    add_cylinder("Antenna_Spire_Main", 0.06, 2.5, (-1.2, -0.8, 8.85), material=MATS["Dark_Steel"])
    add_cylinder("Antenna_Crossbar", 0.03, 1.0, (-1.2, -0.8, 9.5), rotation=(0, math.radians(90), 0), material=MATS["Light_Steel"])
    # Warning Beacon Light at Top
    add_cylinder("Beacon_Light", 0.1, 0.25, (-1.2, -0.8, 10.2), material=MATS["Amber_Emit"])
    
    # Point light for beacon glow
    beacon_lp = bpy.data.lights.new(name="Beacon_Point_Light", type='POINT')
    beacon_lp.energy = 150.0
    beacon_lp.color = (1.0, 0.6, 0.0)
    beacon_lp_obj = bpy.data.objects.new("Beacon_Point_Light", beacon_lp)
    beacon_lp_obj.location = (-1.2, -0.8, 10.3)
    bpy.context.collection.objects.link(beacon_lp_obj)

# ----------------------------------------------------
# 4. Roof Extractors / Turbines
# ----------------------------------------------------
def build_roof_turbines():
    # 4 Circular roof extractors embedded in central bunker roof
    turbine_offsets = [(-3.6, -2.5), (-3.6, 2.5), (3.6, -2.5), (3.6, 2.5)]
    for i, (tx, ty) in enumerate(turbine_offsets):
        # Housing cowl
        add_cylinder(f"Turbine_Cowl_{i}", 0.8, 0.4, (tx, ty, 5.3), material=MATS["Graphite"], bevel=True)
        # Inner vent fan recess
        add_cylinder(f"Turbine_Inner_{i}", 0.68, 0.2, (tx, ty, 5.42), material=MATS["Dark_Steel"])
        # Fan Blades
        for b in range(6):
            angle = math.radians(b * 60)
            bx = tx + math.cos(angle) * 0.3
            by = ty + math.sin(angle) * 0.3
            add_box(f"Blade_{i}_{b}", (0.45, 0.1, 0.04), (bx, by, 5.45), rotation=(0, 0, angle + math.radians(15)), material=MATS["Light_Steel"])
        # Outer steel protective grille ring
        add_cylinder(f"Turbine_Grille_Cap_{i}", 0.72, 0.05, (tx, ty, 5.52), material=MATS["Dark_Steel"])

# ----------------------------------------------------
# 5. 4 Corner Transparent Glass Silos & Cages
# ----------------------------------------------------
def build_four_silos():
    silo_positions = [
        (-6.2, -5.2, "Front_Left"),
        (6.2, -5.2, "Front_Right"),
        (-6.2, 5.2, "Rear_Left"),
        (-9.2, 0.0, "Outer_Side_Left")
    ]

    for sx, sy, sname in silo_positions:
        # Base Ring Pedestal
        add_cylinder(f"Silo_Base_{sname}", 1.4, 0.6, (sx, sy, 0.5), material=MATS["Graphite"], bevel=True)

        # Transparent Glass Cylinder (Hourglass / Silo Container)
        glass_silo = add_cylinder(f"Silo_Glass_{sname}", 1.1, 4.2, (sx, sy, 2.8), material=MATS["Glass"], bevel=False)

        # Inner Resource Glowing Core (Sand/Amber mineral)
        core = add_cylinder(f"Silo_Core_{sname}", 0.85, 3.6, (sx, sy, 2.8), material=MATS["Resource_Core"], bevel=False)

        # Silo Top Cap & Pressure Dome
        add_cylinder(f"Silo_Cap_{sname}", 1.25, 0.5, (sx, sy, 5.15), material=MATS["Graphite"], bevel=True)
        add_cylinder(f"Silo_Vent_Valve_{sname}", 0.35, 0.4, (sx, sy, 5.5), material=MATS["Dark_Steel"])

        # External Steel Cage Framework (4 Struts + 3 Ring Bands)
        for strut_idx in range(4):
            sang = math.radians(strut_idx * 90 + 45)
            st_x = sx + math.cos(sang) * 1.25
            st_y = sy + math.sin(sang) * 1.25
            add_cylinder(f"Strut_{sname}_{strut_idx}", 0.07, 4.5, (st_x, st_y, 2.95), material=MATS["Dark_Steel"])

        for ring_z in [1.5, 2.9, 4.3]:
            add_cylinder(f"Ring_{sname}_{ring_z}", 1.28, 0.08, (sx, sy, ring_z), material=MATS["Dark_Steel"])

        # Heavy Supply Pipes connecting Silos to Main Bunker
        # Route pipe towards central bunker (0,0)
        p_target_x = 0.0 if abs(sx) < 8 else -4.5
        pipe_dx = (p_target_x - sx) * 0.4
        pipe_dy = (0.0 - sy) * 0.4
        add_cylinder(f"Pipe_Conn_{sname}", 0.12, 2.2, (sx + pipe_dx, sy + pipe_dy, 1.2), 
                     rotation=(math.radians(90), math.radians(45), math.radians(30)), material=MATS["Light_Steel"])

        # Local Amber Point Light inside Silo Core
        silo_lp = bpy.data.lights.new(name=f"Silo_Light_{sname}", type='POINT')
        silo_lp.energy = 250.0
        silo_lp.color = (1.0, 0.65, 0.1)
        silo_lp_obj = bpy.data.objects.new(f"Silo_Light_{sname}", silo_lp)
        silo_lp_obj.location = (sx, sy, 2.8)
        bpy.context.collection.objects.link(silo_lp_obj)

# ----------------------------------------------------
# 6. Main Airlock Door & Hazard Ramp
# ----------------------------------------------------
def build_front_hazard_ramp():
    # Airlock Door Frame on Front Face of Bunker
    add_box("Airlock_Frame", (3.2, 0.3, 2.6), (0.0, -4.1, 3.4), material=MATS["Hazard"], bevel=True)
    # Recessed Airlock Heavy Metallic Door
    add_box("Airlock_Door", (2.6, 0.15, 2.2), (0.0, -4.0, 3.3), material=MATS["Graphite"], bevel=False)
    add_box("Door_Seam", (0.05, 0.2, 2.0), (0.0, -3.98, 3.3), material=MATS["Dark_Steel"])
    # Door Status Light
    add_box("Airlock_Light", (0.6, 0.1, 0.15), (0.0, -4.2, 4.8), material=MATS["Cyan_Emit"])

    # Angled Incline Hazard Ramp (down to Z=0.2)
    # Length along Y is approx 5.0m, angle approx -22 degrees
    ramp_angle = math.radians(-22)
    ramp_length = 5.4
    ramp_cx = 0.0
    ramp_cy = -6.4
    ramp_cz = 1.3
    ramp_main = add_box("Ramp_Surface", (2.8, ramp_length, 0.2), (ramp_cx, ramp_cy, ramp_cz), 
                        rotation=(ramp_angle, 0, 0), material=MATS["Graphite"], bevel=True)

    # Hazard Striped Side Rails along Ramp
    add_box("Ramp_Rail_Left", (0.2, ramp_length, 0.35), (-1.4, ramp_cy, ramp_cz + 0.15), 
            rotation=(ramp_angle, 0, 0), material=MATS["Hazard"], bevel=False)
    add_box("Ramp_Rail_Right", (0.2, ramp_length, 0.35), (1.4, ramp_cy, ramp_cz + 0.15), 
            rotation=(ramp_angle, 0, 0), material=MATS["Hazard"], bevel=False)

    # Hydraulic Actuator Struts under Ramp
    add_cylinder(f"Ramp_Hydraulic_L", 0.08, 1.8, (-1.1, -6.0, 0.6), rotation=(math.radians(35), 0, 0), material=MATS["Light_Steel"])
    add_cylinder(f"Ramp_Hydraulic_R", 0.08, 1.8, (1.1, -6.0, 0.6), rotation=(math.radians(35), 0, 0), material=MATS["Light_Steel"])

# ----------------------------------------------------
# 7. Habitat Wing (Right Side Module)
# ----------------------------------------------------
def build_habitat_wing():
    # Long rectangular living pod extended to the right (X from 4.0 to 12.0)
    hab_center = (8.0, 1.0, 3.8)
    add_box("Habitat_Pod_Main", (7.5, 4.8, 2.5), hab_center, material=MATS["Orange"], bevel=True)

    # Lower Graphite Frame & Conduit Channel
    add_box("Habitat_Frame_Bottom", (7.6, 5.0, 0.4), (8.0, 1.0, 2.35), material=MATS["Graphite"], bevel=True)

    # Long Horizontal Windows (Front and Rear faces of habitat)
    add_box("Hab_Window_Strip_Front", (6.0, 0.1, 0.5), (8.0, -1.42, 3.9), material=MATS["Habitat_Window"], bevel=False)
    add_box("Hab_Window_Strip_Rear", (6.0, 0.1, 0.5), (8.0, 3.42, 3.9), material=MATS["Habitat_Window"], bevel=False)

    # Window Divider Grids
    for wx in [6.0, 8.0, 10.0]:
        add_box(f"Hab_Win_Div_F_{wx}", (0.1, 0.15, 0.55), (wx, -1.42, 3.9), material=MATS["Dark_Steel"])
        add_box(f"Hab_Win_Div_R_{wx}", (0.1, 0.15, 0.55), (wx, 3.42, 3.9), material=MATS["Dark_Steel"])

    # 2 Rear Vertical Thrusters / Exhaust Nozzles on far-right wall
    for tz, ty in [(3.4, 2.0), (4.2, 2.0)]:
        add_cylinder(f"Thruster_Housing_{tz}", 0.45, 0.8, (11.9, ty, tz), rotation=(0, math.radians(90), 0), material=MATS["Graphite"], bevel=True)
        add_cylinder(f"Thruster_Cone_{tz}", 0.35, 0.6, (12.2, ty, tz), rotation=(0, math.radians(90), 0), material=MATS["Dark_Steel"])
        add_cylinder(f"Thruster_Glow_{tz}", 0.28, 0.1, (12.3, ty, tz), rotation=(0, math.radians(90), 0), material=MATS["Cyan_Emit"])
        
        # Thruster Cyan Point Light
        th_lp = bpy.data.lights.new(name=f"Thruster_Light_{tz}", type='POINT')
        th_lp.energy = 200.0
        th_lp.color = (0.0, 0.9, 1.0)
        th_lp_obj = bpy.data.objects.new(f"Thruster_Light_{tz}", th_lp)
        th_lp_obj.location = (12.4, ty, tz)
        bpy.context.collection.objects.link(th_lp_obj)

    # 2 Tilted Upper Radiators on Habitat Roof (slatted cooling fins)
    for rx in [6.5, 9.5]:
        rad_base = add_box(f"Radiator_Mount_{rx}", (2.2, 1.8, 0.15), (rx, 1.0, 5.15), material=MATS["Graphite"], bevel=True)
        # Tilted radiator fins
        rad_panel = add_box(f"Radiator_Panel_{rx}", (2.0, 1.6, 0.1), (rx, 1.0, 5.5), 
                            rotation=(math.radians(30), 0, 0), material=MATS["Dark_Steel"], bevel=False)
        # Slatted cooling fins
        for fin in range(6):
            fy = -0.6 + fin * 0.24
            add_box(f"Rad_Fin_{rx}_{fin}", (1.9, 0.05, 0.2), (rx, 1.0 + fy, 5.55 + fy*0.5), 
                    rotation=(math.radians(30), 0, 0), material=MATS["Light_Steel"])

    # Solar panel on habitat roof center
    add_box("Hab_Solar_Frame", (3.0, 1.6, 0.1), (8.0, -0.6, 5.15), material=MATS["Graphite"], bevel=True)
    add_box("Hab_Solar_Cells", (2.8, 1.4, 0.05), (8.0, -0.6, 5.22), material=MATS["Solar"], bevel=False)

# ----------------------------------------------------
# 8. Docking Platform with 4x4 Rover & L-Crane
# ----------------------------------------------------
def build_docking_deck_and_crane():
    # Elevated Side Deck Platform (X from 5.0 to 11.0, Y from -6.5 to -2.0)
    deck_cx = 8.0
    deck_cy = -4.25
    deck_cz = 2.0
    
    # Deck Floor & Hazard Border Edging
    add_box("Docking_Deck_Plank", (5.8, 4.2, 0.3), (deck_cx, deck_cy, deck_cz), material=MATS["Graphite"], bevel=True)
    add_box("Docking_Deck_Border_Front", (5.9, 0.2, 0.35), (deck_cx, -6.35, deck_cz), material=MATS["Hazard"], bevel=False)
    add_box("Docking_Deck_Border_Right", (0.2, 4.3, 0.35), (10.9, deck_cy, deck_cz), material=MATS["Hazard"], bevel=False)

    # Access Grid Stairs from Deck to Ground
    # Stairs lead down right side (X=11.2 to 12.8)
    for step in range(6):
        sz = 1.9 - step * 0.32
        sy = -5.8 + step * 0.4
        add_box(f"Stair_Step_{step}", (1.2, 0.35, 0.08), (11.5, sy, sz), material=MATS["Dark_Steel"], bevel=False)
    # Stair Handrails
    add_cylinder("Stair_Rail_L", 0.04, 2.5, (10.9, -4.8, 1.3), rotation=(math.radians(-38), 0, 0), material=MATS["Light_Steel"])
    add_cylinder("Stair_Rail_R", 0.04, 2.5, (12.1, -4.8, 1.3), rotation=(math.radians(-38), 0, 0), material=MATS["Light_Steel"])

    # Heavy L-shaped Overhead Crane (Grúa)
    crane_base_loc = (5.5, -6.0, 2.15)
    # Swivel Base & Post
    add_cylinder("Crane_Base_Pedestal", 0.45, 0.5, crane_base_loc, material=MATS["Dark_Steel"], bevel=True)
    add_cylinder("Crane_Vertical_Mast", 0.25, 4.0, (5.5, -6.0, 4.15), material=MATS["Graphite"], bevel=False)
    
    # L-Boom Arm (Angled out horizontally over rover deck)
    # Hazard Striped Boom
    add_box("Crane_Boom_Arm", (0.35, 4.2, 0.4), (5.5, -4.0, 6.0), material=MATS["Hazard"], bevel=True)
    add_box("Crane_Diagonal_Brace", (0.2, 2.2, 0.2), (5.5, -5.0, 5.1), rotation=(math.radians(-42), 0, 0), material=MATS["Dark_Steel"])

    # Winch Drum & Hook Cable
    add_cylinder("Winch_Drum", 0.3, 0.5, (5.5, -3.2, 6.2), rotation=(0, math.radians(90), 0), material=MATS["Dark_Steel"])
    add_cylinder("Crane_Cable", 0.03, 2.2, (5.5, -3.2, 4.9), material=MATS["Light_Steel"])
    # Heavy Metal Cargo Hook
    add_cylinder("Crane_Hook_Ring", 0.18, 0.1, (5.5, -3.2, 3.7), material=MATS["Dark_Steel"])
    add_box("Crane_Hook_Jaws", (0.1, 0.25, 0.3), (5.5, -3.2, 3.5), material=MATS["Light_Steel"], bevel=False)

    # Crane Spotlight
    add_cylinder("Crane_Spotlight_Body", 0.2, 0.35, (5.5, -3.1, 5.7), rotation=(math.radians(60), 0, 0), material=MATS["Graphite"])
    add_cylinder("Crane_Spotlight_Lens", 0.18, 0.05, (5.5, -3.1, 5.5), rotation=(math.radians(60), 0, 0), material=MATS["White_Emit"])
    
    crane_spot = bpy.data.lights.new(name="Crane_Spotlight", type='SPOT')
    crane_spot.energy = 400.0
    crane_spot.color = (1.0, 0.95, 0.85)
    crane_spot.spot_size = math.radians(45)
    crane_spot_obj = bpy.data.objects.new("Crane_Spotlight", crane_spot)
    crane_spot_obj.location = (5.5, -3.1, 5.5)
    crane_spot_obj.rotation_euler = (math.radians(60), 0, 0)
    bpy.context.collection.objects.link(crane_spot_obj)

# ----------------------------------------------------
# 9. 4x4 Off-Road Utility Rover
# ----------------------------------------------------
def build_rover_4x4():
    # Rover parked on side deck at X=8.2, Y=-4.2, Z=2.15
    rover_loc = (8.2, -4.2, 2.65)
    rx, ry, rz = rover_loc

    # Main Chassis Frame
    add_box("Rover_Chassis", (1.6, 2.6, 0.3), (rx, ry, rz), material=MATS["Graphite"], bevel=True)
    # Industrial Orange Body Shell
    add_box("Rover_Body_Shell", (1.5, 2.4, 0.45), (rx, ry, rz + 0.35), material=MATS["Orange"], bevel=True)
    
    # Open-Top Roll Cage Trusses
    add_cylinder("Roll_Bar_FL", 0.04, 0.9, (rx - 0.65, ry - 0.7, rz + 0.85), material=MATS["Dark_Steel"])
    add_cylinder("Roll_Bar_FR", 0.04, 0.9, (rx + 0.65, ry - 0.7, rz + 0.85), material=MATS["Dark_Steel"])
    add_cylinder("Roll_Bar_RL", 0.04, 0.9, (rx - 0.65, ry + 0.7, rz + 0.85), material=MATS["Dark_Steel"])
    add_cylinder("Roll_Bar_RR", 0.04, 0.9, (rx + 0.65, ry + 0.7, rz + 0.85), material=MATS["Dark_Steel"])
    add_box("Roll_Cage_Top_L", (0.08, 1.45, 0.08), (rx - 0.65, ry, rz + 1.3), material=MATS["Dark_Steel"])
    add_box("Roll_Cage_Top_R", (0.08, 1.45, 0.08), (rx + 0.65, ry, rz + 1.3), material=MATS["Dark_Steel"])

    # Seats & Dashboard Console
    add_box("Rover_Seat_L", (0.45, 0.45, 0.4), (rx - 0.35, ry - 0.1, rz + 0.55), material=MATS["Graphite"], bevel=True)
    add_box("Rover_Seat_R", (0.45, 0.45, 0.4), (rx + 0.35, ry - 0.1, rz + 0.55), material=MATS["Graphite"], bevel=True)
    add_box("Rover_Dashboard", (1.2, 0.25, 0.3), (rx, ry - 0.65, rz + 0.6), material=MATS["Dark_Steel"])
    add_cylinder("Rover_Steering_Wheel", 0.15, 0.04, (rx - 0.35, ry - 0.55, rz + 0.75), rotation=(math.radians(45), 0, 0), material=MATS["Light_Steel"])

    # Front Bumper & Twin Headlights
    add_box("Rover_Front_Bumper", (1.7, 0.2, 0.25), (rx, ry - 1.3, rz + 0.2), material=MATS["Dark_Steel"], bevel=True)
    add_cylinder("Rover_Headlight_L", 0.12, 0.08, (rx - 0.5, ry - 1.32, rz + 0.3), rotation=(math.radians(90), 0, 0), material=MATS["White_Emit"])
    add_cylinder("Rover_Headlight_R", 0.12, 0.08, (rx + 0.5, ry - 1.32, rz + 0.3), rotation=(math.radians(90), 0, 0), material=MATS["White_Emit"])

    # Headlight Point Light
    rover_head_lp = bpy.data.lights.new(name="Rover_Headlight_Light", type='POINT')
    rover_head_lp.energy = 180.0
    rover_head_lp.color = (1.0, 0.98, 0.9)
    rover_head_lp_obj = bpy.data.objects.new("Rover_Headlight_Light", rover_head_lp)
    rover_head_lp_obj.location = (rx, ry - 1.5, rz + 0.3)
    bpy.context.collection.objects.link(rover_head_lp_obj)

    # 4 Oversized All-Terrain Tires
    wheel_coords = [
        (-0.95, -0.85, "FL"), (0.95, -0.85, "FR"),
        (-0.95, 0.85, "RL"), (0.95, 0.85, "RR")
    ]
    for wx_off, wy_off, wname in wheel_coords:
        w_x = rx + wx_off
        w_y = ry + wy_off
        w_z = rz - 0.15
        # Tire Rubber Tread Ring
        add_cylinder(f"Rover_Tire_{wname}", 0.45, 0.35, (w_x, w_y, w_z), rotation=(0, math.radians(90), 0), material=MATS["Tire"])
        # Metal Wheel Rim
        add_cylinder(f"Rover_Rim_{wname}", 0.28, 0.38, (w_x, w_y, w_z), rotation=(0, math.radians(90), 0), material=MATS["Light_Steel"])

# ----------------------------------------------------
# Execute Model Assembly
# ----------------------------------------------------
print("Building Sci-Fi Outpost Character Reference #30...")
build_ground_and_foundation()
build_central_bunker()
build_observation_dome()
build_roof_turbines()
build_four_silos()
build_front_hazard_ramp()
build_habitat_wing()
build_docking_deck_and_crane()
build_rover_4x4()

# ----------------------------------------------------
# Studio Lighting Setup (Key, Fill, Rim & Ambient)
# ----------------------------------------------------
# Key Sun Light
sun_data = bpy.data.lights.new(name="Key_Sun_Light", type='SUN')
sun_data.energy = 8.5
sun_data.color = (1.0, 0.96, 0.90)
sun_obj = bpy.data.objects.new(name="Key_Sun_Light", object_data=sun_data)
sun_obj.location = (20.0, -20.0, 25.0)
sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-35))
bpy.context.collection.objects.link(sun_obj)

# Studio Soft Front Area Light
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
# Camera Setup (3/4 Isometric)
# Location: (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.0)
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
# Export GLB & Render Preview PNG
# ----------------------------------------------------
glb_path = r"E:\naves mmo\client\assets\scifi_outpost_character.glb"
preview_png_path = r"E:\naves mmo\blender\scifi_outpost_character_preview.png"

os.makedirs(os.path.dirname(glb_path), exist_ok=True)
os.makedirs(os.path.dirname(preview_png_path), exist_ok=True)

# Export GLB
print(f"Exporting GLB model to {glb_path}...")
bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format='GLB'
)
print("GLB export completed successfully!")

# Configure Render Settings for Cycles (Blender 5.x compatible)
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

# ----------------------------------------------------
# Verification: PIL Image check for non-black output
# ----------------------------------------------------
if HAS_PIL and os.path.exists(preview_png_path):
    img = Image.open(preview_png_path)
    extrema = img.getextrema()
    print(f"PIL verification - Image size: {img.size}, Extrema: {extrema}")
    # Verify image is not entirely black (channel max > 10)
    has_content = any(e[1] > 10 for e in extrema[:3])
    if has_content:
        print("SUCCESS: Preview image contains valid visual render content!")
    else:
        print("WARNING: Preview image appears pitch black!")
else:
    print(f"Render output saved to {preview_png_path} (Size: {os.path.getsize(preview_png_path) if os.path.exists(preview_png_path) else 'N/A'} bytes)")
