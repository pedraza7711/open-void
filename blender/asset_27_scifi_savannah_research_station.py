import bpy
import math
import random
import os
from mathutils import Vector, Euler, Matrix

# ==========================================
# CONSTANTS & PATHS (Asset #27)
# ==========================================
OUTPUT_GLB = r"E:\naves mmo\client\assets\scifi_savannah_research_station.glb"
OUTPUT_PNG = r"E:\naves mmo\blender\scifi_savannah_research_station_preview.png"

# Color Palette AAA
HEX_ORANGE_IND    = (0.878, 0.369, 0.102, 1.0)  # #E05E1A Industrial Safety Orange
HEX_GRAPHITE      = (0.212, 0.231, 0.259, 1.0)  # #363B42 Dark Graphite Chassis
HEX_ARMOR_GRAY    = (0.450, 0.480, 0.520, 1.0)  # #737A85 Armor Plating Gray
HEX_GLASS_BLUE    = (0.231, 0.357, 0.459, 1.0)  # #3B5B75 Tinted Observation Glass
HEX_CYAN_TANK     = (0.267, 0.714, 0.882, 1.0)  # #44B6E1 Cyan Emissive Fluid
HEX_HAZARD_YEL    = (0.890, 0.659, 0.078, 1.0)  # #E3A814 High-Vis Hazard Yellow
HEX_HAZARD_DRK    = (0.102, 0.102, 0.102, 1.0)  # #1A1A1A Hazard Dark Strip
HEX_SOLAR_BLUE    = (0.106, 0.212, 0.365, 1.0)  # #1B365D Photovoltaic Solar Blue
HEX_EXHAUST_GLOW  = (1.000, 0.350, 0.050, 1.0)  # #FF590D Exhaust Heat Glow
HEX_CONCRETE_PAD  = (0.320, 0.340, 0.360, 1.0)  # Concrete Foundation Pad
HEX_HEADLIGHT_WHT = (1.000, 0.950, 0.800, 1.0)  # Headlight White

# ==========================================
# CLEANUP & INITIALIZATION
# ==========================================
def clean_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(confirm=False)
    for collection in [bpy.data.meshes, bpy.data.materials, bpy.data.lights, bpy.data.cameras]:
        for block in collection:
            collection.remove(block)

# ==========================================
# UTILITY HELPER FUNCTIONS
# ==========================================
def apply_bevel(obj, width=0.04, segments=3):
    """Applies a high-quality Bevel modifier with Weighted Normal for AAA hard edges."""
    mod_bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    mod_bevel.width = width
    mod_bevel.segments = segments
    mod_bevel.limit_method = 'ANGLE'
    mod_bevel.angle_limit = math.radians(35.0)
    
    mod_wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    mod_wn.keep_sharp = True

def add_primitive_cylinder(name, radius, depth, location, rotation=(0,0,0), vertices=16, material=None):
    bpy.ops.mesh.primitive_cylinder_add(
        radius=radius, depth=depth, vertices=vertices,
        location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if material:
        obj.data.materials.append(material)
    return obj

def add_primitive_cube(name, size, location, scale=(1,1,1), rotation=(0,0,0), material=None):
    bpy.ops.mesh.primitive_cube_add(size=size, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    if material:
        obj.data.materials.append(material)
    return obj

# ==========================================
# MATERIAL CREATION PBR & EMISSIVE
# ==========================================
def create_materials():
    mats = {}

    # 1. Industrial Safety Orange (#E05E1A)
    mat_orange = bpy.data.materials.new(name="Mat_Industrial_Orange")
    mat_orange.use_nodes = True
    bsdf_o = mat_orange.node_tree.nodes.get("Principled BSDF")
    bsdf_o.inputs['Base Color'].default_value = HEX_ORANGE_IND
    bsdf_o.inputs['Metallic'].default_value = 0.3
    bsdf_o.inputs['Roughness'].default_value = 0.35
    mats['orange'] = mat_orange

    # 2. Graphite Chassis (#363B42)
    mat_graphite = bpy.data.materials.new(name="Mat_Graphite_Chassis")
    mat_graphite.use_nodes = True
    bsdf_g = mat_graphite.node_tree.nodes.get("Principled BSDF")
    bsdf_g.inputs['Base Color'].default_value = HEX_GRAPHITE
    bsdf_g.inputs['Metallic'].default_value = 0.8
    bsdf_g.inputs['Roughness'].default_value = 0.3
    mats['graphite'] = mat_graphite

    # 3. Armor Gray (#737A85)
    mat_armor = bpy.data.materials.new(name="Mat_Armor_Gray")
    mat_armor.use_nodes = True
    bsdf_a = mat_armor.node_tree.nodes.get("Principled BSDF")
    bsdf_a.inputs['Base Color'].default_value = HEX_ARMOR_GRAY
    bsdf_a.inputs['Metallic'].default_value = 0.6
    bsdf_a.inputs['Roughness'].default_value = 0.4
    mats['armor'] = mat_armor

    # 4. Glass Tint Blue (#3B5B75)
    mat_glass = bpy.data.materials.new(name="Mat_Observation_Glass")
    mat_glass.use_nodes = True
    bsdf_gl = mat_glass.node_tree.nodes.get("Principled BSDF")
    bsdf_gl.inputs['Base Color'].default_value = HEX_GLASS_BLUE
    bsdf_gl.inputs['Metallic'].default_value = 0.9
    bsdf_gl.inputs['Roughness'].default_value = 0.1
    bsdf_gl.inputs['Transmission Weight'].default_value = 0.85
    mats['glass'] = mat_glass

    # 5. Emissive Cyan Fluid (#44B6E1, Strength 12.0)
    mat_cyan = bpy.data.materials.new(name="Mat_Cyan_Fluid_Tank")
    mat_cyan.use_nodes = True
    bsdf_c = mat_cyan.node_tree.nodes.get("Principled BSDF")
    bsdf_c.inputs['Base Color'].default_value = HEX_CYAN_TANK
    bsdf_c.inputs['Emission Color'].default_value = HEX_CYAN_TANK
    bsdf_c.inputs['Emission Strength'].default_value = 12.0
    bsdf_c.inputs['Roughness'].default_value = 0.15
    mats['cyan_emissive'] = mat_cyan

    # 6. Hazard Stripes (Yellow / Black Procedural Wave)
    mat_hazard = bpy.data.materials.new(name="Mat_Hazard_Stripes")
    mat_hazard.use_nodes = True
    nodes_h = mat_hazard.node_tree.nodes
    links_h = mat_hazard.node_tree.links
    bsdf_h = nodes_h.get("Principled BSDF")

    node_texcoord = nodes_h.new(type='ShaderNodeTexCoord')
    node_mapping = nodes_h.new(type='ShaderNodeMapping')
    node_mapping.inputs['Rotation'].default_value[2] = math.radians(45.0)
    node_mapping.inputs['Scale'].default_value[0] = 6.0

    node_wave = nodes_h.new(type='ShaderNodeTexWave')
    node_wave.wave_type = 'BANDS'
    node_wave.bands_direction = 'X'
    node_wave.inputs['Scale'].default_value = 8.0

    node_ramp = nodes_h.new(type='ShaderNodeValToRGB')
    node_ramp.color_ramp.interpolation = 'CONSTANT'
    node_ramp.color_ramp.elements[0].position = 0.5
    node_ramp.color_ramp.elements[0].color = HEX_HAZARD_DRK
    node_ramp.color_ramp.elements[1].position = 0.501
    node_ramp.color_ramp.elements[1].color = HEX_HAZARD_YEL

    links_h.new(node_texcoord.outputs['Generated'], node_mapping.inputs['Vector'])
    links_h.new(node_mapping.outputs['Vector'], node_wave.inputs['Vector'])
    links_h.new(node_wave.outputs['Color'], node_ramp.inputs['Factor'])
    links_h.new(node_ramp.outputs['Color'], bsdf_h.inputs['Base Color'])
    bsdf_h.inputs['Roughness'].default_value = 0.4
    mats['hazard'] = mat_hazard

    # 7. Exhaust Heat Glow (#FF590D, Strength 15.0)
    mat_exhaust = bpy.data.materials.new(name="Mat_Exhaust_Glow")
    mat_exhaust.use_nodes = True
    bsdf_e = mat_exhaust.node_tree.nodes.get("Principled BSDF")
    bsdf_e.inputs['Base Color'].default_value = HEX_EXHAUST_GLOW
    bsdf_e.inputs['Emission Color'].default_value = HEX_EXHAUST_GLOW
    bsdf_e.inputs['Emission Strength'].default_value = 15.0
    mats['exhaust_glow'] = mat_exhaust

    # 8. Photovoltaic Solar Panels (#1B365D)
    mat_solar = bpy.data.materials.new(name="Mat_Solar_Panel")
    mat_solar.use_nodes = True
    bsdf_s = mat_solar.node_tree.nodes.get("Principled BSDF")
    bsdf_s.inputs['Base Color'].default_value = HEX_SOLAR_BLUE
    bsdf_s.inputs['Metallic'].default_value = 0.95
    bsdf_s.inputs['Roughness'].default_value = 0.15
    mats['solar'] = mat_solar

    # 9. Foundation Pad / Concrete Pad
    mat_pad = bpy.data.materials.new(name="Mat_Foundation_Pad")
    mat_pad.use_nodes = True
    bsdf_p = mat_pad.node_tree.nodes.get("Principled BSDF")
    bsdf_p.inputs['Base Color'].default_value = HEX_CONCRETE_PAD
    bsdf_p.inputs['Metallic'].default_value = 0.15
    bsdf_p.inputs['Roughness'].default_value = 0.6
    mats['pad'] = mat_pad

    # 10. Headlight Emissive
    mat_hl = bpy.data.materials.new(name="Mat_Headlight")
    mat_hl.use_nodes = True
    bsdf_hl = mat_hl.node_tree.nodes.get("Principled BSDF")
    bsdf_hl.inputs['Base Color'].default_value = HEX_HEADLIGHT_WHT
    bsdf_hl.inputs['Emission Color'].default_value = HEX_HEADLIGHT_WHT
    bsdf_hl.inputs['Emission Strength'].default_value = 18.0
    mats['headlight'] = mat_hl

    return mats

# ==========================================
# MODELING: FOUNDATION BASE SLAB
# ==========================================
def build_foundation_base(mats):
    """Builds the main elevated concrete/metal foundation slab pad with bevels and floor grid."""
    # Main platform slab
    slab = add_primitive_cube("Foundation_Slab", size=1.0, location=(0.0, 0.0, 0.25), scale=(28.0, 24.0, 0.5), material=mats['pad'])
    apply_bevel(slab, width=0.08, segments=3)

    # Perimeter border frame
    frame = add_primitive_cube("Foundation_Frame", size=1.0, location=(0.0, 0.0, 0.52), scale=(28.4, 24.4, 0.1), material=mats['graphite'])
    
    # Concrete pad floor tiles grid pattern
    for x in [-9.0, 0.0, 9.0]:
        for y in [-7.0, 0.0, 7.0]:
            tile = add_primitive_cube(f"Pad_Tile_{x}_{y}", size=1.0, location=(x, y, 0.53), scale=(8.5, 6.5, 0.02), material=mats['armor'])
            apply_bevel(tile, width=0.03, segments=2)

    # Base support feet under slab
    for bx in [-13.0, -4.0, 4.0, 13.0]:
        for by in [-11.0, 0.0, 11.0]:
            foot = add_primitive_cylinder(f"Slab_Foot_{bx}_{by}", radius=0.6, depth=0.5, location=(bx, by, -0.01), vertices=8, material=mats['graphite'])

# ==========================================
# MODELING: 2 OBSERVATION TOWERS
# ==========================================
def build_observation_tower(name_prefix, location, mats, lattice_height=4.2, is_tower_1=True):
    """Builds an elevated octagonal observation tower with steel lattice legs, 360 panoramic glass windows, and rooftop antenna masts."""
    tx, ty, tz_start = location
    
    # 1. 4-Legged Steel Lattice Base Support
    leg_offset = 1.6
    leg_coords = [
        (-leg_offset, -leg_offset),
        ( leg_offset, -leg_offset),
        ( leg_offset,  leg_offset),
        (-leg_offset,  leg_offset)
    ]
    
    for i, (lx, ly) in enumerate(leg_coords):
        # Angled main leg strut
        leg = add_primitive_cylinder(
            f"{name_prefix}_Leg_{i+1}", radius=0.18, depth=lattice_height,
            location=(tx + lx*0.7, ty + ly*0.7, tz_start + lattice_height/2.0),
            vertices=8, material=mats['graphite']
        )
        angle_x = -0.12 if ly > 0 else 0.12
        angle_y = 0.12 if lx > 0 else -0.12
        leg.rotation_euler = (angle_x, angle_y, 0)
        
        # Base mounting pad
        add_primitive_cube(
            f"{name_prefix}_LegPad_{i+1}", size=1.0,
            location=(tx + lx, ty + ly, tz_start + 0.1),
            scale=(0.7, 0.7, 0.2), material=mats['graphite']
        )

    # Horizontal Lattice Braces
    for h in [1.4, 2.8]:
        brace_z = tz_start + h
        add_primitive_cylinder(
            f"{name_prefix}_RingBrace_{h}", radius=leg_offset*0.85, depth=0.12,
            location=(tx, ty, brace_z), vertices=8, material=mats['graphite']
        )

    # 2. Main Tower Pod Base Platform
    pod_base_z = tz_start + lattice_height
    pod_platform = add_primitive_cylinder(
        f"{name_prefix}_Platform", radius=2.2, depth=0.4,
        location=(tx, ty, pod_base_z), vertices=8, material=mats['orange']
    )
    apply_bevel(pod_platform, width=0.04)

    # Under-pod support cone
    add_primitive_cylinder(
        f"{name_prefix}_UnderCone", radius=1.6, depth=0.8,
        location=(tx, ty, pod_base_z - 0.4), vertices=8, material=mats['graphite']
    )

    # 3. Mid Equipment Cabin (Octagonal Module)
    cabin_height = 1.3
    cabin_z = pod_base_z + 0.2 + cabin_height/2.0
    cabin = add_primitive_cylinder(
        f"{name_prefix}_Cabin", radius=1.9, depth=cabin_height,
        location=(tx, ty, cabin_z), vertices=8, material=mats['armor']
    )
    apply_bevel(cabin, width=0.04)

    # Armor plating strips around cabin
    for a in range(4):
        angle = math.radians(a * 90)
        px = tx + math.cos(angle) * 1.92
        py = ty + math.sin(angle) * 1.92
        add_primitive_cube(
            f"{name_prefix}_ArmorStrip_{a}", size=1.0,
            location=(px, py, cabin_z), scale=(0.3, 0.1, 1.1),
            rotation=(0, 0, angle), material=mats['orange']
        )

    # 4. Upper Panoramic 360° Glass Cupola (#3B5B75 Glass)
    cupola_z = cabin_z + cabin_height/2.0 + 0.75
    add_primitive_cylinder(
        f"{name_prefix}_CupolaGlass", radius=1.75, depth=1.3,
        location=(tx, ty, cupola_z), vertices=8, material=mats['glass']
    )
    
    # Octagonal window frames/mullions
    for w in range(8):
        w_angle = math.radians(w * 45)
        wx = tx + math.cos(w_angle) * 1.76
        wy = ty + math.sin(w_angle) * 1.76
        add_primitive_cylinder(
            f"{name_prefix}_Mullion_{w}", radius=0.06, depth=1.32,
            location=(wx, wy, cupola_z), vertices=6, material=mats['graphite']
        )

    # Cupola Roof Cap
    roof_z = cupola_z + 0.65 + 0.15
    roof_cap = add_primitive_cylinder(
        f"{name_prefix}_RoofCap", radius=2.0, depth=0.3,
        location=(tx, ty, roof_z), vertices=8, material=mats['orange']
    )
    apply_bevel(roof_cap, width=0.04)

    # 5. High-Visibility Rooftop Antenna & Satellite Array
    dish_z = roof_z + 0.15
    if is_tower_1:
        # Tower 1 (West Front): Large Parabolic Dish & Vertical Antenna Spire
        add_primitive_cylinder(f"{name_prefix}_DishMast", radius=0.12, depth=1.2, location=(tx - 0.4, ty - 0.2, dish_z + 0.6), vertices=8, material=mats['graphite'])
        
        # Dish reflector bowl
        dish = add_primitive_cylinder(f"{name_prefix}_DishHead", radius=1.3, depth=0.25, location=(tx - 0.5, ty - 0.5, dish_z + 1.4), vertices=16, material=mats['armor'])
        dish.rotation_euler = (math.radians(60.0), 0, math.radians(15.0))
        
        # Cyan emissive feed needle
        add_primitive_cylinder(f"{name_prefix}_DishFeed", radius=0.06, depth=0.7, location=(tx - 0.5, ty - 0.8, dish_z + 1.55), vertices=8, material=mats['cyan_emissive'])
        
        # High-Altitude Vertical Antenna Spire with Crossbar & Beacon
        add_primitive_cylinder(f"{name_prefix}_SpireMain", radius=0.08, depth=3.2, location=(tx + 0.6, ty + 0.2, dish_z + 1.6), vertices=8, material=mats['graphite'])
        add_primitive_cube(f"{name_prefix}_SpireCross", size=1.0, location=(tx + 0.6, ty + 0.2, dish_z + 2.4), scale=(1.4, 0.08, 0.08), material=mats['orange'])
        add_primitive_cylinder(f"{name_prefix}_Beacon1", radius=0.09, depth=0.25, location=(tx + 0.6, ty + 0.2, dish_z + 3.2), vertices=8, material=mats['cyan_emissive'])
    else:
        # Tower 2 (East Rear/Right): High Sensor Spire + Secondary Dish
        add_primitive_cylinder(f"{name_prefix}_CommsSpire", radius=0.1, depth=3.5, location=(tx, ty, dish_z + 1.75), vertices=8, material=mats['graphite'])
        # Dual Crossbars
        add_primitive_cube(f"{name_prefix}_Crossbar1", size=1.0, location=(tx, ty, dish_z + 2.2), scale=(1.8, 0.1, 0.1), material=mats['orange'])
        add_primitive_cube(f"{name_prefix}_Crossbar2", size=1.0, location=(tx, ty, dish_z + 3.0), scale=(1.2, 0.1, 0.1), material=mats['graphite'])
        # Beacon tip
        add_primitive_cylinder(f"{name_prefix}_BeaconTip", radius=0.1, depth=0.3, location=(tx, ty, dish_z + 3.5), vertices=8, material=mats['cyan_emissive'])
        
        # Auxiliary Radar Dish
        dish2 = add_primitive_cylinder(f"{name_prefix}_SmallDish", radius=0.8, depth=0.2, location=(tx - 0.7, ty - 0.4, dish_z + 0.8), vertices=12, material=mats['armor'])
        dish2.rotation_euler = (math.radians(50.0), 0, math.radians(-30.0))

# ==========================================
# MODELING: CENTRAL ORANGE BUNKER & HAZARD RAMP
# ==========================================
def build_central_bunker_and_ramp(mats):
    """Builds the main central octagonal hub in orange (#E05E1A) with deployed hazard ramp."""
    cb_center = (0.0, 0.0, 2.2)
    bunker = add_primitive_cylinder("Central_Bunker_Hull", radius=4.2, depth=3.2, location=cb_center, vertices=8, material=mats['orange'])
    apply_bevel(bunker, width=0.05, segments=3)

    # Base Chassis Skirt (#363B42 Graphite)
    skirt = add_primitive_cylinder("Central_Bunker_Skirt", radius=4.4, depth=0.8, location=(0.0, 0.0, 0.9), vertices=8, material=mats['graphite'])
    apply_bevel(skirt, width=0.04)

    # Bunker Upper Roof Deck
    roof_deck = add_primitive_cylinder("Central_Bunker_RoofDeck", radius=4.0, depth=0.3, location=(0.0, 0.0, 3.9), vertices=8, material=mats['armor'])
    apply_bevel(roof_deck, width=0.04)

    # Roof Center Skylight/Dome
    add_primitive_cylinder("Central_Roof_Dome", radius=1.8, depth=0.4, location=(0.0, 0.0, 4.1), vertices=12, material=mats['glass'])

    # Roof Air Intake/Vent Modules
    for angle_deg in [45, 135, 225, 315]:
        rad = math.radians(angle_deg)
        vx = math.cos(rad) * 2.8
        vy = math.sin(rad) * 2.8
        vent = add_primitive_cube(f"Bunker_Vent_{angle_deg}", size=1.0, location=(vx, vy, 4.15), scale=(0.8, 0.6, 0.3), rotation=(0, 0, rad), material=mats['graphite'])
        apply_bevel(vent, width=0.02)

    # Heavy Pressure Gate Airlock Frame (Front Y = -3.8)
    gate_frame = add_primitive_cube("Airlock_Gate_Frame", size=1.0, location=(0.0, -3.9, 2.0), scale=(3.2, 0.6, 2.4), material=mats['graphite'])
    apply_bevel(gate_frame, width=0.04)

    # Inner Door Panel
    add_primitive_cube("Airlock_Door_Panel", size=1.0, location=(0.0, -3.85, 2.0), scale=(2.6, 0.2, 2.0), material=mats['armor'])

    # Status Light Bar over Gate
    add_primitive_cube("Airlock_Light_Bar", size=1.0, location=(0.0, -4.1, 3.1), scale=(1.8, 0.15, 0.12), material=mats['cyan_emissive'])

    # ----------------------------------------------------
    # Deployed Hangar Hazard Ramp
    # ----------------------------------------------------
    ramp_length = 5.8
    ramp_width = 3.2
    ramp_thickness = 0.15
    ramp_angle = math.radians(12.0)
    
    ramp_center_y = -3.9 - (ramp_length / 2.0) * math.cos(ramp_angle)
    ramp_center_z = 1.0 - (ramp_length / 2.0) * math.sin(ramp_angle)

    ramp_obj = add_primitive_cube("Hazard_Loading_Ramp", size=1.0, location=(0.0, ramp_center_y, ramp_center_z), scale=(ramp_width, ramp_length, ramp_thickness), rotation=(ramp_angle, 0, 0), material=mats['hazard'])
    apply_bevel(ramp_obj, width=0.03)

    # Side Guard Rails on Ramp
    for side in [-1, 1]:
        rx = side * (ramp_width/2.0 + 0.08)
        rail = add_primitive_cube(f"Ramp_GuardRail_{side}", size=1.0, location=(rx, ramp_center_y, ramp_center_z + 0.35), scale=(0.1, ramp_length, 0.5), rotation=(ramp_angle, 0, 0), material=mats['graphite'])
        apply_bevel(rail, width=0.02)
        
        # Hydraulic Actuator Piston
        add_primitive_cylinder(f"Ramp_Piston_{side}", radius=0.08, depth=1.6, location=(side * (ramp_width/2.0 - 0.2), -4.8, 1.25), rotation=(math.radians(40.0), 0, 0), vertices=8, material=mats['armor'])

# ==========================================
# MODELING: ENERGY MODULE (4 EXHAUSTS & 2 CYAN TANKS)
# ==========================================
def build_energy_module(location, mats):
    """Builds the Energy Generator Module with 4 large exhaust nozzles (2x2 facing front/camera -Y) and 2 glowing cyan tanks."""
    ex, ey, ez = location
    
    # 1. Main Generator Housing Box
    gen_box = add_primitive_cube("Energy_Generator_Housing", size=1.0, location=(ex, ey, ez + 1.4), scale=(4.0, 3.2, 2.4), material=mats['orange'])
    apply_bevel(gen_box, width=0.05)

    # Reinforced Graphite Frame Base
    gen_base = add_primitive_cube("Energy_Module_Base", size=1.0, location=(ex, ey, ez + 0.3), scale=(4.2, 3.4, 0.6), material=mats['graphite'])
    apply_bevel(gen_base, width=0.04)

    # 2. 4 Large Exhaust Ports (2x2 Grid facing Front/Camera Y = ey - 1.6)
    exhaust_positions = [
        (ex - 1.1, ez + 1.0),
        (ex + 1.1, ez + 1.0),
        (ex - 1.1, ez + 2.0),
        (ex + 1.1, ez + 2.0)
    ]
    
    for i, (ex_pos, ez_pos) in enumerate(exhaust_positions):
        # Outer Nozzle Shroud
        shroud = add_primitive_cylinder(
            f"Exhaust_Shroud_{i+1}", radius=0.6, depth=0.8,
            location=(ex_pos, ey - 1.6, ez_pos), rotation=(math.radians(90.0), 0, 0),
            vertices=16, material=mats['graphite']
        )
        apply_bevel(shroud, width=0.03)

        # Metallic Rim Ring
        add_primitive_cylinder(
            f"Exhaust_Rim_{i+1}", radius=0.64, depth=0.15,
            location=(ex_pos, ey - 1.95, ez_pos), rotation=(math.radians(90.0), 0, 0),
            vertices=16, material=mats['armor']
        )

        # Emissive Interior Cone (#FF590D Glow)
        add_primitive_cylinder(
            f"Exhaust_GlowCore_{i+1}", radius=0.48, depth=0.5,
            location=(ex_pos, ey - 1.5, ez_pos), rotation=(math.radians(90.0), 0, 0),
            vertices=16, material=mats['exhaust_glow']
        )

        # Point Light inside each exhaust nozzle
        light_data = bpy.data.lights.new(name=f"Exhaust_Light_{i+1}", type='POINT')
        light_data.energy = 250.0
        light_data.color = (1.0, 0.35, 0.05)
        light_obj = bpy.data.objects.new(name=f"Exhaust_Light_{i+1}", object_data=light_data)
        bpy.context.collection.objects.link(light_obj)
        light_obj.location = (ex_pos, ey - 2.1, ez_pos)

    # 3. 2 Vertical Cylindrical Cyan Fluid Tanks (#44B6E1, Strength 12.0) on East Face (X = ex + 2.4)
    tank_coords = [
        (ex + 2.4, ey - 0.7),
        (ex + 2.4, ey + 0.7)
    ]
    
    for t, (tx, ty) in enumerate(tank_coords):
        # Cyan Emissive Fluid Cylinder
        add_primitive_cylinder(
            f"Cyan_Fluid_Tank_{t+1}", radius=0.6, depth=2.6,
            location=(tx, ty, ez + 1.6), vertices=16, material=mats['cyan_emissive']
        )
        
        # Protective Outer Cage Rings
        for ch in [ez + 0.6, ez + 1.6, ez + 2.6]:
            add_primitive_cylinder(
                f"Tank_CageRing_{t+1}_{ch}", radius=0.65, depth=0.08,
                location=(tx, ty, ch), vertices=12, material=mats['graphite']
            )
            
        # Top and Bottom Metal Endcaps
        add_primitive_cylinder(f"Tank_CapTop_{t+1}", radius=0.62, depth=0.2, location=(tx, ty, ez + 2.9), vertices=16, material=mats['armor'])
        add_primitive_cylinder(f"Tank_CapBot_{t+1}", radius=0.62, depth=0.2, location=(tx, ty, ez + 0.3), vertices=16, material=mats['armor'])

        # Fluid Pipes
        add_primitive_cylinder(f"Tank_Pipe_{t+1}", radius=0.09, depth=0.8, location=(tx - 0.4, ty, ez + 1.6), rotation=(0, math.radians(90.0), 0), vertices=8, material=mats['graphite'])

        # Cyan Tank Point Light
        tlight_data = bpy.data.lights.new(name=f"CyanTank_Light_{t+1}", type='POINT')
        tlight_data.energy = 250.0
        tlight_data.color = (0.267, 0.714, 0.882)
        tlight_obj = bpy.data.objects.new(name=f"CyanTank_Light_{t+1}", object_data=tlight_data)
        bpy.context.collection.objects.link(tlight_obj)
        tlight_obj.location = (tx + 0.4, ty, ez + 1.6)

# ==========================================
# MODELING: ROVERS 4X4 & DEFENSIVE TURRETS
# ==========================================
def build_rover_4x4(name, location, rotation_z, mats):
    """Builds a compact 4x4 sci-fi exploration rover parked on/near the ramp."""
    rx, ry, rz = location
    
    rover_main = add_primitive_cube(f"{name}_Chassis", size=1.0, location=(rx, ry, rz + 0.45), scale=(1.3, 2.4, 0.55), rotation=(0, 0, rotation_z), material=mats['graphite'])
    apply_bevel(rover_main, width=0.03)

    rot_mat = Matrix.Rotation(rotation_z, 4, 'Z')
    
    def local_to_global(local_pos):
        vec = Vector(local_pos)
        vec.rotate(rot_mat)
        return Vector((rx, ry, rz)) + vec

    # Orange Body Cabin Shell
    cabin_pos = local_to_global((0.0, -0.1, 0.8))
    cabin = add_primitive_cube(f"{name}_CabinShell", size=1.0, location=cabin_pos, scale=(1.2, 1.5, 0.6), rotation=(0, 0, rotation_z), material=mats['orange'])
    apply_bevel(cabin, width=0.03)

    # Tinted Blue Glass Windshield
    glass_pos = local_to_global((0.0, -0.45, 0.95))
    add_primitive_cube(f"{name}_Windshield", size=1.0, location=glass_pos, scale=(1.05, 0.65, 0.4), rotation=(math.radians(20.0), 0, rotation_z), material=mats['glass'])

    # 4 Oversized Off-Road Wheels
    wheel_offsets = [
        (-0.8, -0.8),
        ( 0.8, -0.8),
        (-0.8,  0.8),
        ( 0.8,  0.8)
    ]
    
    for i, (wx, wy) in enumerate(wheel_offsets):
        w_pos = local_to_global((wx, wy, 0.38))
        add_primitive_cylinder(
            f"{name}_Tire_{i+1}", radius=0.4, depth=0.35,
            location=w_pos, rotation=(0, math.radians(90.0), rotation_z),
            vertices=12, material=mats['graphite']
        )
        add_primitive_cylinder(
            f"{name}_Rim_{i+1}", radius=0.24, depth=0.37,
            location=w_pos, rotation=(0, math.radians(90.0), rotation_z),
            vertices=8, material=mats['armor']
        )

    # Front Headlights
    hl_pos = local_to_global((0.0, -1.22, 0.55))
    add_primitive_cube(f"{name}_HeadlightBar", size=1.0, location=hl_pos, scale=(0.9, 0.08, 0.14), rotation=(0, 0, rotation_z), material=mats['headlight'])

    # Rear Utility Cargo Box & Antenna
    rack_pos = local_to_global((0.0, 0.85, 0.85))
    add_primitive_cube(f"{name}_CargoBox", size=1.0, location=rack_pos, scale=(0.9, 0.65, 0.45), rotation=(0, 0, rotation_z), material=mats['armor'])
    
    ant_pos = local_to_global((0.4, 0.95, 1.4))
    add_primitive_cylinder(f"{name}_Antenna", radius=0.03, depth=1.0, location=ant_pos, rotation=(0, 0, rotation_z), vertices=6, material=mats['graphite'])

def build_defensive_turret(name, location, rotation_z, mats):
    """Builds a dual-barrel automated defensive turret on roof hardpoints."""
    tx, ty, tz = location
    
    # 1. Circular Swivel Base
    base = add_primitive_cylinder(f"{name}_Base", radius=0.85, depth=0.3, location=(tx, ty, tz + 0.15), vertices=12, material=mats['graphite'])
    apply_bevel(base, width=0.02)

    # 2. Armored Mantlet Housing
    housing = add_primitive_cube(f"{name}_Housing", size=1.0, location=(tx, ty, tz + 0.6), scale=(1.1, 1.2, 0.65), rotation=(0, 0, rotation_z), material=mats['orange'])
    apply_bevel(housing, width=0.03)

    # 3. Dual Heavy Cannon Barrels
    rot_mat = Matrix.Rotation(rotation_z, 4, 'Z')
    for side in [-0.28, 0.28]:
        local_b_pos = (side, -0.85, 0.6)
        vec = Vector(local_b_pos)
        vec.rotate(rot_mat)
        b_pos = Vector((tx, ty, tz)) + vec
        
        add_primitive_cylinder(
            f"{name}_Barrel_{side}", radius=0.08, depth=1.3,
            location=b_pos, rotation=(math.radians(90.0), 0, rotation_z),
            vertices=8, material=mats['graphite']
        )
        local_m_pos = (side, -1.45, 0.6)
        vec_m = Vector(local_m_pos)
        vec_m.rotate(rot_mat)
        m_pos = Vector((tx, ty, tz)) + vec_m
        add_primitive_cylinder(
            f"{name}_Muzzle_{side}", radius=0.1, depth=0.15,
            location=m_pos, rotation=(math.radians(90.0), 0, rotation_z),
            vertices=8, material=mats['armor']
        )

# ==========================================
# MODELING: AUXILIARY PODS & SOLAR ARRAYS
# ==========================================
def build_auxiliary_pods_and_corridors(mats):
    """Builds pressurized interconnecting corridors, wing pods, and rooftop solar panel arrays."""
    # 1. North Lab Wing Pod (X = -1.0, Y = 6.5, Z = 0.5 to 3.5)
    pod1 = add_primitive_cylinder("North_Lab_Pod", radius=3.2, depth=2.8, location=(-1.0, 6.5, 1.9), vertices=8, material=mats['armor'])
    apply_bevel(pod1, width=0.04)

    # Orange Roof Trim
    add_primitive_cylinder("North_Pod_RoofTrim", radius=3.3, depth=0.2, location=(-1.0, 6.5, 3.4), vertices=8, material=mats['orange'])

    # 2. East Rear Auxiliary Pod (X = 7.0, Y = 3.5, Z = 0.5 to 3.0)
    pod2 = add_primitive_cylinder("East_Rear_Pod", radius=2.8, depth=2.4, location=(7.0, 3.5, 1.7), vertices=8, material=mats['orange'])
    apply_bevel(pod2, width=0.04)

    # 3. Pressurized Corrugated Connecting Corridors
    corridor_specs = [
        ("Corridor_Bunker_To_North", (0.0, 3.0, 2.0), (-1.0, 4.5, 2.0), 0.9),
        ("Corridor_Bunker_To_East",  (3.0, 1.0, 2.0), (5.2, 2.5, 2.0), 0.9),
        ("Corridor_Bunker_To_Tower1", (-3.0, -2.0, 2.0), (-5.0, -3.2, 2.0), 0.8),
        ("Corridor_Bunker_To_Energy", (2.5, -1.0, 2.0), (4.5, -1.5, 2.0), 0.8)
    ]

    for name, p1, p2, rad in corridor_specs:
        v1, v2 = Vector(p1), Vector(p2)
        diff = v2 - v1
        dist = diff.length
        mid = (v1 + v2) / 2.0
        
        phi = math.atan2(diff.y, diff.x)
        theta = math.acos(diff.z / dist) if dist > 0 else 0
        
        corr = add_primitive_cylinder(name, radius=rad, depth=dist, location=mid, vertices=12, material=mats['graphite'])
        corr.rotation_euler = (0, theta, phi + math.radians(90.0))
        
        for r_factor in [0.25, 0.5, 0.75]:
            r_pos = v1.lerp(v2, r_factor)
            ring = add_primitive_cylinder(f"{name}_Ring_{r_factor}", radius=rad+0.06, depth=0.12, location=r_pos, vertices=12, material=mats['orange'])
            ring.rotation_euler = corr.rotation_euler

    # 4. Photovoltaic Solar Panel Arrays on North Pod Roof
    for sx in [-2.0, 0.2]:
        s_pos = (-1.0 + sx, 6.5, 3.6)
        add_primitive_cube(f"Solar_Mount_{sx}", size=1.0, location=(s_pos[0], s_pos[1], s_pos[2] + 0.1), scale=(0.2, 0.2, 0.2), material=mats['graphite'])
        add_primitive_cube(f"Solar_Panel_{sx}", size=1.0, location=(s_pos[0], s_pos[1], s_pos[2] + 0.25), scale=(1.8, 2.8, 0.06), rotation=(math.radians(15.0), 0, math.radians(20.0)), material=mats['solar'])
        add_primitive_cube(f"Solar_Frame_{sx}", size=1.0, location=(s_pos[0], s_pos[1], s_pos[2] + 0.24), scale=(1.86, 2.86, 0.04), rotation=(math.radians(15.0), 0, math.radians(20.0)), material=mats['armor'])

# ==========================================
# CAMERA, LIGHTING & STUDIO ENVIRONMENT
# ==========================================
def setup_camera_and_lighting():
    """Sets up the 3/4 isometric camera at (21.0, -26.0, 15.5) pointing to (0, 0, 2.2)."""
    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 43.0
    cam_data.clip_start = 0.1
    cam_data.clip_end = 200.0

    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    cam_pos = Vector((21.0, -26.0, 15.5))
    target = Vector((0.0, 0.0, 2.2))
    cam_obj.location = cam_pos

    direction = target - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    # Studio Lighting Setup
    key_data = bpy.data.lights.new(name="Key_Sun", type='SUN')
    key_data.energy = 5.0
    key_data.color = (1.00, 0.94, 0.85)
    key_obj = bpy.data.objects.new(name="Key_Sun", object_data=key_data)
    key_obj.rotation_euler = (math.radians(45.0), math.radians(25.0), math.radians(-35.0))
    bpy.context.collection.objects.link(key_obj)

    fill_data = bpy.data.lights.new(name="Fill_Sun", type='SUN')
    fill_data.energy = 2.4
    fill_data.color = (0.65, 0.80, 1.00)
    fill_obj = bpy.data.objects.new(name="Fill_Sun", object_data=fill_data)
    fill_obj.rotation_euler = (math.radians(35.0), math.radians(-45.0), math.radians(125.0))
    bpy.context.collection.objects.link(fill_obj)

    rim_data = bpy.data.lights.new(name="Rim_Light", type='POINT')
    rim_data.energy = 500.0
    rim_data.color = (0.75, 0.90, 1.00)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = (-15.0, 18.0, 12.0)
    bpy.context.collection.objects.link(rim_obj)

    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("SavannahWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.04, 0.045, 0.055, 1.0)
        bg_node.inputs['Strength'].default_value = 0.6

# ==========================================
# RENDER & EXPORT EXECUTOR
# ==========================================
def run_render_and_export():
    """Renders 1920x1080 preview PNG and exports full GLB model."""
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    
    if scene.render.engine == 'CYCLES':
        scene.cycles.samples = 64
        scene.cycles.use_denoising = True
        scene.cycles.device = 'CPU'

    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.filepath = OUTPUT_PNG
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    print(f"Rendering studio preview image to {OUTPUT_PNG}...")
    bpy.ops.render.render(write_still=True)
    print("Render completed successfully!")

    # Export to GLB format
    print(f"Exporting 3D asset GLB to {OUTPUT_GLB}...")
    os.makedirs(os.path.dirname(OUTPUT_GLB), exist_ok=True)
    os.makedirs(os.path.dirname(OUTPUT_PNG), exist_ok=True)
    
    bpy.ops.export_scene.gltf(
        filepath=OUTPUT_GLB,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT',
        export_lights=True
    )
    print("GLB export completed successfully!")

# ==========================================
# MAIN ASSEMBLY
# ==========================================
def main():
    print("Starting Assembly for Sci-Fi Savannah Research Station (Asset #27)...")
    clean_scene()
    
    print("Creating PBR Materials & Shaders...")
    mats = create_materials()

    print("Building Foundation Base Pad Slab...")
    build_foundation_base(mats)

    print("Building Central Orange Bunker & Deployed Hazard Ramp...")
    build_central_bunker_and_ramp(mats)

    print("Building 2 Observation Towers (Towers 1 & 2)...")
    # Tower 1 (West Front): elevated at (-7.0, -4.5, 0.5), fully visible on the left!
    build_observation_tower("Tower_1_West", (-7.0, -4.5, 0.5), mats, lattice_height=4.2, is_tower_1=True)
    # Tower 2 (East Wing Rear/Right): elevated at (7.0, 7.5, 0.5), fully visible on the right, perfectly framed inside camera!
    build_observation_tower("Tower_2_East", (7.0, 7.5, 0.5), mats, lattice_height=4.2, is_tower_1=False)

    print("Building Energy Module with 4 Exhausts & 2 Cyan Fluid Tanks...")
    # Placed on East/South wing facing camera side (Y = -1.8)
    build_energy_module((5.5, -1.8, 0.5), mats)

    print("Building Auxiliary Pods, Connecting Corridors & Solar Arrays...")
    build_auxiliary_pods_and_corridors(mats)

    print("Building 2 Exploration Rovers 4x4...")
    # Rover 1 parked near the bottom of the hazard ramp facing right
    build_rover_4x4("Rover_1", (-1.0, -8.2, 0.5), math.radians(-30.0), mats)
    # Rover 2 parked on the front-right slab facing left/up
    build_rover_4x4("Rover_2", (5.5, -7.5, 0.5), math.radians(135.0), mats)

    print("Building 2 Defensive Turrets...")
    # Turret 1 on North Lab Pod Roof
    build_defensive_turret("Turret_1", (-1.0, 6.5, 3.4), math.radians(30.0), mats)
    # Turret 2 on East Rear Pod Roof
    build_defensive_turret("Turret_2", (7.0, 3.5, 2.9), math.radians(-45.0), mats)

    print("Setting up 3/4 Isometric Camera and Studio Lights...")
    setup_camera_and_lighting()

    print("Executing Cycles Render and GLB Export...")
    run_render_and_export()
    print("Sci-Fi Savannah Research Station (Asset #27) Completed Successfully!")

if __name__ == "__main__":
    main()
