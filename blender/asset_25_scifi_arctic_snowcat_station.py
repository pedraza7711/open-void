import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler, Matrix

# =============================================================
# Asset 25 - Sci-Fi Arctic Mobile Exploration Research Station
# Sci-Fi Research Station Design #25 (Snowcat Station)
# Blender 5.2.1 LTS compliant (NO scene.node_tree)
# AAA Specs: Bevel 0.04m + Weighted Normal, PBR procedural micro-noise,
# Hazard stripes, 4 articulated treads, snowplow blade, geodesic dome,
# dual heavy thermal exhausts, arctic frost accumulation.
# =============================================================

random.seed(2525)

# Output paths
PREVIEW_PATH = r"E:\naves mmo\blender\scifi_arctic_snowcat_station_preview.png"
GLB_PATH = r"E:\naves mmo\client\assets\scifi_arctic_snowcat_station.glb"

os.makedirs(os.path.dirname(PREVIEW_PATH), exist_ok=True)
os.makedirs(os.path.dirname(GLB_PATH), exist_ok=True)


# -------------------------------------------------------------
# COLOR & UTILITIES
# -------------------------------------------------------------
def srgb_to_linear(hex_str, alpha=1.0):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0

    def to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4

    return (to_lin(r), to_lin(g), to_lin(b), alpha)


def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if len(bpy.data.scenes) == 0:
        scene = bpy.data.scenes.new("Scene")
    else:
        scene = bpy.data.scenes[0]
    bpy.context.window.scene = scene

    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)

    main_col = bpy.data.collections.new("Collection")
    scene.collection.children.link(main_col)
    return main_col


def apply_bevel_and_weighted_normals(obj, width=0.04, segments=3):
    """AAA spec: Bevel 0.04m / 3 segments + Weighted Normal."""
    if not obj or obj.type != 'MESH':
        return
    try:
        bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        bevel_mod.width = width
        bevel_mod.segments = segments
        bevel_mod.limit_method = 'ANGLE'
        bevel_mod.angle_limit = math.radians(30)
        bevel_mod.harden_normals = True

        wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn_mod.keep_sharp = True
    except Exception as e:
        print(f"Warning: Could not apply modifiers to {obj.name}: {e}")


def set_bsdf_input(bsdf, name_primary, name_fallback, value):
    if name_primary in bsdf.inputs:
        bsdf.inputs[name_primary].default_value = value
    elif name_fallback in bsdf.inputs:
        bsdf.inputs[name_fallback].default_value = value


# -------------------------------------------------------------
# PRIMITIVE HELPERS
# -------------------------------------------------------------
def create_box(name, location, scale, rotation=(0, 0, 0), mat=None, collection=None, bevel=True, bevel_width=0.04):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=bevel_width)
    return obj


def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0, 0, 0),
                    mat=None, collection=None, bevel=True, bevel_width=0.03, scale=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if scale:
        obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=bevel_width)
    return obj


def create_icosphere(name, location, radius=1.0, subdivisions=3, mat=None, collection=None, bevel=False):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdivisions, radius=radius, location=location)
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=0.02)
    return obj


# -------------------------------------------------------------
# MATERIALS CREATION
# -------------------------------------------------------------
def create_materials():
    mats = {}

    # 1. Industrial Safety Orange (#E65F2B)
    mat_orange = bpy.data.materials.new("MAT_Industrial_Orange")
    mat_orange.use_nodes = True
    bsdf_o = mat_orange.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_o, "Base Color", "Base Color", srgb_to_linear("#E65F2B"))
    set_bsdf_input(bsdf_o, "Metallic", "Metallic", 0.15)
    set_bsdf_input(bsdf_o, "Roughness", "Roughness", 0.35)
    mats['orange'] = mat_orange

    # 2. Dark Graphite Chassis (#34383F)
    mat_graphite = bpy.data.materials.new("MAT_Dark_Graphite")
    mat_graphite.use_nodes = True
    bsdf_g = mat_graphite.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_g, "Base Color", "Base Color", srgb_to_linear("#34383F"))
    set_bsdf_input(bsdf_g, "Metallic", "Metallic", 0.75)
    set_bsdf_input(bsdf_g, "Roughness", "Roughness", 0.45)
    mats['graphite'] = mat_graphite

    # 3. Heavy Dark Metal / Treads (#1E2228)
    mat_metal = bpy.data.materials.new("MAT_Tread_Metal")
    mat_metal.use_nodes = True
    bsdf_m = mat_metal.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_m, "Base Color", "Base Color", srgb_to_linear("#1E2228"))
    set_bsdf_input(bsdf_m, "Metallic", "Metallic", 0.88)
    set_bsdf_input(bsdf_m, "Roughness", "Roughness", 0.30)
    mats['tread_metal'] = mat_metal

    # 4. Chrome Pistons / Hydros (#D0D5DD)
    mat_chrome = bpy.data.materials.new("MAT_Chrome_Hydraulics")
    mat_chrome.use_nodes = True
    bsdf_c = mat_chrome.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_c, "Base Color", "Base Color", srgb_to_linear("#D0D5DD"))
    set_bsdf_input(bsdf_c, "Metallic", "Metallic", 0.98)
    set_bsdf_input(bsdf_c, "Roughness", "Roughness", 0.08)
    mats['chrome'] = mat_chrome

    # 5. Hazard Striping Procedural Material (#F1AF25 / #1A1A1A)
    mat_hazard = bpy.data.materials.new("MAT_Hazard_Stripes")
    mat_hazard.use_nodes = True
    nt = mat_hazard.node_tree
    nt.nodes.clear()

    out_node = nt.nodes.new('ShaderNodeOutputMaterial')
    bsdf_h = nt.nodes.new('ShaderNodeBsdfPrincipled')
    tex_coord = nt.nodes.new('ShaderNodeTexCoord')
    mapping = nt.nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value = (0, 0, math.radians(45))
    mapping.inputs['Scale'].default_value = (4.0, 4.0, 4.0)

    sep = nt.nodes.new('ShaderNodeSeparateXYZ')
    math_mult = nt.nodes.new('ShaderNodeMath')
    math_mult.operation = 'MULTIPLY'
    math_mult.inputs[1].default_value = 2.0

    math_mod = nt.nodes.new('ShaderNodeMath')
    math_mod.operation = 'MODULO'
    math_mod.inputs[1].default_value = 1.0

    cramp = nt.nodes.new('ShaderNodeValToRGB')
    cramp.color_ramp.interpolation = 'CONSTANT'
    cramp.color_ramp.elements[0].position = 0.0
    cramp.color_ramp.elements[0].color = srgb_to_linear("#F1AF25")
    cramp.color_ramp.elements.new(0.5)
    cramp.color_ramp.elements[1].color = srgb_to_linear("#1A1A1A")

    nt.links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    nt.links.new(mapping.outputs['Vector'], sep.inputs['Vector'])
    nt.links.new(sep.outputs['X'], math_mult.inputs[0])
    nt.links.new(math_mult.outputs['Value'], math_mod.inputs[0])
    nt.links.new(math_mod.outputs['Value'], cramp.inputs['Factor'])
    nt.links.new(cramp.outputs['Color'], bsdf_h.inputs['Base Color'])
    set_bsdf_input(bsdf_h, "Roughness", "Roughness", 0.3)

    nt.links.new(bsdf_h.outputs['BSDF'], out_node.inputs['Surface'])
    mats['hazard'] = mat_hazard

    # 6. Geodesic Glass Dome (Translucent Cyan/Blue Glass)
    mat_glass = bpy.data.materials.new("MAT_Dome_Glass")
    mat_glass.use_nodes = True
    bsdf_gl = mat_glass.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_gl, "Base Color", "Base Color", srgb_to_linear("#88E2F8", alpha=0.6))
    set_bsdf_input(bsdf_gl, "Roughness", "Roughness", 0.05)
    set_bsdf_input(bsdf_gl, "Transmission Weight", "Transmission", 0.85)
    set_bsdf_input(bsdf_gl, "IOR", "IOR", 1.45)
    mats['dome_glass'] = mat_glass

    # 7. Interior Lab Glow (#00E5FF Emissive Cyan)
    mat_lab_glow = bpy.data.materials.new("MAT_Lab_Interior_Glow")
    mat_lab_glow.use_nodes = True
    bsdf_lg = mat_lab_glow.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_lg, "Base Color", "Base Color", srgb_to_linear("#00E5FF"))
    if "Emission Color" in bsdf_lg.inputs:
        bsdf_lg.inputs["Emission Color"].default_value = srgb_to_linear("#00E5FF")
        bsdf_lg.inputs["Emission Strength"].default_value = 25.0
    mats['lab_glow'] = mat_lab_glow

    # 8. Solar Panel Deep Navy (#05132B)
    mat_solar = bpy.data.materials.new("MAT_Solar_Cells")
    mat_solar.use_nodes = True
    bsdf_sol = mat_solar.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_sol, "Base Color", "Base Color", srgb_to_linear("#05132B"))
    set_bsdf_input(bsdf_sol, "Metallic", "Metallic", 0.90)
    set_bsdf_input(bsdf_sol, "Roughness", "Roughness", 0.15)
    mats['solar'] = mat_solar

    # 9. Heavy Thermal Exhaust Glow (Internal Hot Orange #FF4500)
    mat_exhaust_glow = bpy.data.materials.new("MAT_Exhaust_Glow")
    mat_exhaust_glow.use_nodes = True
    bsdf_eg = mat_exhaust_glow.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_eg, "Base Color", "Base Color", srgb_to_linear("#FF4500"))
    if "Emission Color" in bsdf_eg.inputs:
        bsdf_eg.inputs["Emission Color"].default_value = srgb_to_linear("#FF4500")
        bsdf_eg.inputs["Emission Strength"].default_value = 35.0
    mats['exhaust_glow'] = mat_exhaust_glow

    # 10. Arctic Snow & Frost (#E0E6EA)
    mat_snow = bpy.data.materials.new("MAT_Arctic_Frost_Snow")
    mat_snow.use_nodes = True
    bsdf_sn = mat_snow.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_sn, "Base Color", "Base Color", srgb_to_linear("#E0E6EA"))
    set_bsdf_input(bsdf_sn, "Roughness", "Roughness", 0.75)
    if "Subsurface Weight" in bsdf_sn.inputs:
        bsdf_sn.inputs["Subsurface Weight"].default_value = 0.2
    mats['snow'] = mat_snow

    # 11. Headlight Emissive Warm Yellow/White (#FFF2C2)
    mat_headlight = bpy.data.materials.new("MAT_Headlight_Glow")
    mat_headlight.use_nodes = True
    bsdf_hl = mat_headlight.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_hl, "Base Color", "Base Color", srgb_to_linear("#FFF2C2"))
    if "Emission Color" in bsdf_hl.inputs:
        bsdf_hl.inputs["Emission Color"].default_value = srgb_to_linear("#FFF2C2")
        bsdf_hl.inputs["Emission Strength"].default_value = 30.0
    mats['headlight'] = mat_headlight

    # 12. Ground Arctic Tundra Ice/Snow (#CCD8E2)
    mat_ground = bpy.data.materials.new("MAT_Arctic_Ground")
    mat_ground.use_nodes = True
    bsdf_gr = mat_ground.node_tree.nodes.get("Principled BSDF")
    set_bsdf_input(bsdf_gr, "Base Color", "Base Color", srgb_to_linear("#BCCAD8"))
    set_bsdf_input(bsdf_gr, "Roughness", "Roughness", 0.60)
    mats['ground'] = mat_ground

    return mats


# -------------------------------------------------------------
# GEOMETRY BUILDERS
# -------------------------------------------------------------
def build_octagonal_main_hull(mats, col):
    """Builds the main mobile research core: Octagonal orange module on graphite sub-frame."""
    # Sub-chasis main frame (Graphite #34383F)
    frame_main = create_box("Chassis_Base_Frame", (0, 0, 2.0), (5.2, 8.4, 1.2), mat=mats['graphite'], collection=col)

    # Main Octagonal Module Body (Orange #E65F2B)
    # Created via 8-sided cylinder scaled into an octagonal fuselage shape
    hull_oct = create_cylinder("Octagonal_Research_Module", (0, 0.2, 3.8), radius=3.2, depth=7.4, vertices=8,
                               rotation=(math.radians(90), 0, math.radians(22.5)),
                               mat=mats['orange'], collection=col, bevel_width=0.05, scale=(1.1, 0.85, 1.0))

    # Upper deck armor plates / bevel roof cap
    roof_cap = create_box("Roof_Deck_Armor", (0, 0.2, 5.15), (4.2, 6.8, 0.3), mat=mats['orange'], collection=col)

    # Radial corridors (left and right airlocks)
    left_corridor = create_box("Airlock_Corridor_L", (-3.1, 0.4, 3.5), (1.4, 2.4, 2.0), mat=mats['graphite'], collection=col)
    right_corridor = create_box("Airlock_Corridor_R", (3.1, 0.4, 3.5), (1.4, 2.4, 2.0), mat=mats['graphite'], collection=col)

    # Airlock pressure doors
    door_l = create_box("Airlock_Door_L", (-3.82, 0.4, 3.5), (0.1, 1.4, 1.6), mat=mats['orange'], collection=col)
    door_r = create_box("Airlock_Door_R", (3.82, 0.4, 3.5), (0.1, 1.4, 1.6), mat=mats['orange'], collection=col)

    # Lateral structural ribbing / greebles along octagonal hull
    for side in [-1, 1]:
        for y_pos in [-2.5, -1.0, 0.5, 2.0, 3.5]:
            rib = create_box(f"Hull_Rib_{side}_{y_pos}", (side * 2.85, y_pos, 3.9), (0.2, 0.25, 2.3),
                             rotation=(0, side * math.radians(10), 0), mat=mats['graphite'], collection=col)

    # Heavy towing lugs / bumper mounts on rear and front frame
    for side in [-1, 1]:
        bumper_hatch = create_box(f"Bumper_Lug_{side}", (side * 1.8, -4.1, 1.8), (0.6, 0.5, 0.8), mat=mats['tread_metal'], collection=col)


def build_cockpit(mats, col):
    """Builds the trapezoidal forward command cockpit with windshield & heavy lights."""
    # Forward cockpit main shell (Trapezoidal box)
    cockpit = create_box("Cockpit_Trapezoid", (0, 4.4, 3.6), (3.6, 2.6, 2.2),
                         rotation=(math.radians(-12), 0, 0), mat=mats['orange'], collection=col, bevel_width=0.05)

    # Windshield armor frame & visor glass
    visor_glass = create_box("Cockpit_Windshield_Glass", (0, 5.5, 3.85), (2.8, 0.4, 1.1),
                             rotation=(math.radians(22), 0, 0), mat=mats['dome_glass'], collection=col, bevel_width=0.02)

    visor_frame = create_box("Cockpit_Windshield_Frame", (0, 5.48, 3.85), (3.0, 0.2, 1.25),
                             rotation=(math.radians(22), 0, 0), mat=mats['graphite'], collection=col, bevel_width=0.03)

    # Front Headlight bank (4 heavy spotlight enclosures)
    for x_offset in [-1.3, -0.6, 0.6, 1.3]:
        light_housing = create_box(f"Headlight_Housing_{x_offset}", (x_offset, 5.65, 3.0), (0.45, 0.35, 0.4),
                                   rotation=(math.radians(-10), 0, 0), mat=mats['graphite'], collection=col)
        light_lens = create_box(f"Headlight_Lens_{x_offset}", (x_offset, 5.8, 3.0), (0.35, 0.1, 0.3),
                                rotation=(math.radians(-10), 0, 0), mat=mats['headlight'], collection=col, bevel=False)

        # Real Blender light object per spotlight for proper illuminations
        light_data = bpy.data.lights.new(name=f"Spot_Headlight_Data_{x_offset}", type='SPOT')
        light_data.energy = 400.0
        light_data.color = (1.0, 0.95, 0.8)
        light_data.spot_size = math.radians(50)
        light_data.spot_blend = 0.3
        spot_obj = bpy.data.objects.new(name=f"Spot_Headlight_{x_offset}", object_data=light_data)
        spot_obj.location = (x_offset, 5.9, 3.0)
        spot_obj.rotation_euler = (math.radians(100), 0, 0)
        col.objects.link(spot_obj)


def build_4_snowcat_treads(mats, col):
    """Builds 4 continuous articulated track units with rollers, sprockets, tracks & hydraulic arms."""
    track_positions = [
        ("FL", -3.2, 2.6),   # Front Left
        ("FR", 3.2, 2.6),    # Front Right
        ("RL", -3.2, -2.6),  # Rear Left
        ("RR", 3.2, -2.6)    # Rear Right
    ]

    for name_suffix, x_pos, y_pos in track_positions:
        side_mult = 1 if x_pos > 0 else -1

        # 1. Main Track Housing / Mudguard Cover (Graphite + Orange cap)
        track_housing = create_box(f"Track_Housing_{name_suffix}", (x_pos, y_pos, 1.4), (1.1, 3.6, 1.2),
                                   mat=mats['graphite'], collection=col, bevel_width=0.04)

        mudguard = create_box(f"Track_Mudguard_{name_suffix}", (x_pos, y_pos, 2.05), (1.35, 3.8, 0.2),
                              mat=mats['orange'], collection=col, bevel_width=0.03)

        # 2. Continuous Tread Outer Loop (Articulated Metallic Track Belt)
        tread_belt = create_box(f"Tread_Belt_{name_suffix}", (x_pos, y_pos, 1.1), (1.05, 3.5, 1.4),
                                mat=mats['tread_metal'], collection=col, bevel_width=0.06)

        # Tread cleat / lug details along the track belt
        for i in range(12):
            angle = (i / 12.0) * math.pi * 2.0
            ty = y_pos + math.sin(angle) * 1.55
            tz = 1.1 + math.cos(angle) * 0.65
            cleat = create_box(f"Tread_Cleat_{name_suffix}_{i}", (x_pos, ty, tz), (1.15, 0.18, 0.1),
                               rotation=(angle, 0, 0), mat=mats['tread_metal'], collection=col, bevel=False)

        # 3. Drive Sprockets & Guide Rollers (Metallic wheels visible inside housing)
        # Front & Rear big sprockets
        sprocket_f = create_cylinder(f"Sprocket_F_{name_suffix}", (x_pos, y_pos + 1.35, 1.1), radius=0.55, depth=0.9,
                                     vertices=16, rotation=(0, math.radians(90), 0), mat=mats['tread_metal'], collection=col)
        sprocket_r = create_cylinder(f"Sprocket_R_{name_suffix}", (x_pos, y_pos - 1.35, 1.1), radius=0.55, depth=0.9,
                                     vertices=16, rotation=(0, math.radians(90), 0), mat=mats['tread_metal'], collection=col)

        # Lower road guide rollers (4 smaller wheels per track)
        for r_idx, r_y in enumerate([-0.9, -0.3, 0.3, 0.9]):
            roller = create_cylinder(f"Road_Roller_{name_suffix}_{r_idx}", (x_pos, y_pos + r_y, 0.75), radius=0.32, depth=0.85,
                                     vertices=16, rotation=(0, math.radians(90), 0), mat=mats['graphite'], collection=col)

        # 4. Suspension Hydraulic Arms (Connecting track assembly to main chassis)
        suspension_mount = create_box(f"Suspension_Mount_{name_suffix}", (x_pos - side_mult * 0.7, y_pos, 1.6), (0.4, 1.6, 0.5),
                                      mat=mats['graphite'], collection=col)

        piston_cylinder = create_cylinder(f"Hydraulic_Cylinder_{name_suffix}", (x_pos - side_mult * 0.75, y_pos, 1.7),
                                          radius=0.14, depth=1.2, rotation=(math.radians(15), 0, side_mult * math.radians(-30)),
                                          mat=mats['graphite'], collection=col)

        piston_shaft = create_cylinder(f"Hydraulic_Shaft_{name_suffix}", (x_pos - side_mult * 0.65, y_pos, 1.65),
                                       radius=0.08, depth=1.0, rotation=(math.radians(15), 0, side_mult * math.radians(-30)),
                                       mat=mats['chrome'], collection=col)


def build_snowplow_blade(mats, col):
    """Builds the articulated heavy frontal snowplow blade with tungsten teeth and hazard stripes."""
    blade_y = 6.4
    blade_z = 1.3

    # Main curved plow blade body (7.2m wide, spanning wider than treads)
    blade_main = create_box("Snowplow_Blade_Main", (0, blade_y, blade_z), (7.4, 0.35, 2.2),
                            rotation=(math.radians(-10), 0, 0), mat=mats['orange'], collection=col, bevel_width=0.05)

    # Hazard stripe front panel overlay (procedural angled yellow/black hazard material)
    hazard_panel = create_box("Snowplow_Hazard_Panel", (0, blade_y + 0.18, blade_z + 0.1), (7.0, 0.05, 1.4),
                              rotation=(math.radians(-10), 0, 0), mat=mats['hazard'], collection=col, bevel=False)

    # Heavy Tungsten scraper teeth along the bottom edge
    for t_idx in range(16):
        tx = -3.3 + t_idx * (6.6 / 15.0)
        tooth = create_box(f"Tungsten_Tooth_{t_idx}", (tx, blade_y + 0.12, 0.25), (0.3, 0.3, 0.4),
                           rotation=(math.radians(15), 0, 0), mat=mats['tread_metal'], collection=col, bevel_width=0.02)

    # Heavy structural ribbing reinforcement on back of blade
    for rib_x in [-3.0, -1.8, -0.6, 0.6, 1.8, 3.0]:
        rib = create_box(f"Plow_Rib_{rib_x}", (rib_x, blade_y - 0.2, blade_z), (0.15, 0.4, 2.0),
                         rotation=(math.radians(-10), 0, 0), mat=mats['graphite'], collection=col)

    # Dual Hydraulic Push Arms connecting blade to front chassis frame
    for side in [-1, 1]:
        arm_base = create_box(f"Plow_Arm_Mount_{side}", (side * 2.2, 4.8, 1.6), (0.4, 0.6, 0.6),
                              mat=mats['graphite'], collection=col)

        hydraulic_pipe = create_cylinder(f"Plow_Hydraulic_Pipe_{side}", (side * 2.2, 5.5, 1.55),
                                         radius=0.15, depth=1.6, rotation=(math.radians(85), 0, side * math.radians(-6)),
                                         mat=mats['graphite'], collection=col)

        chrome_ram = create_cylinder(f"Plow_Chrome_Ram_{side}", (side * 2.2, 5.8, 1.55),
                                     radius=0.09, depth=1.4, rotation=(math.radians(85), 0, side * math.radians(-6)),
                                     mat=mats['chrome'], collection=col)


def build_geodesic_dome_and_antennas(mats, col):
    """Builds rooftop geodesic observation dome, 2 orientable parabolic dishes & solar array."""
    # 1. Geodesic Observation Dome (Icosahedron hemisphere on roof deck)
    dome_center = (0, 0.4, 5.4)

    # Geodesic glass dome sphere
    dome_glass = create_icosphere("Geodesic_Observation_Dome", dome_center, radius=1.9, subdivisions=2,
                                  mat=mats['dome_glass'], collection=col)
    dome_glass.scale = (1.0, 1.0, 0.75)  # Squashed dome shape

    # Geodesic structural wireframe / base ring
    dome_ring = create_cylinder("Geodesic_Base_Ring", (0, 0.4, 5.3), radius=1.95, depth=0.3, vertices=32,
                                mat=mats['graphite'], collection=col, bevel_width=0.03)

    # Interior glowing research core (visible through translucent glass)
    lab_core = create_box("Interior_Lab_Console", (0, 0.4, 5.6), (1.2, 1.2, 0.6),
                          mat=mats['lab_glow'], collection=col, bevel=False)

    lab_light_data = bpy.data.lights.new(name="Lab_Interior_Light_Data", type='POINT')
    lab_light_data.energy = 300.0
    lab_light_data.color = (0.0, 0.9, 1.0)
    lab_light_obj = bpy.data.objects.new(name="Lab_Interior_Light", object_data=lab_light_data)
    lab_light_obj.location = (0, 0.4, 5.8)
    col.objects.link(lab_light_obj)

    # 2. Dual Steerable Parabolic Satellite Dishes
    dish_positions = [
        ("L", -1.8, -1.8, 5.4, math.radians(-25), math.radians(35)),
        ("R", 1.8, -1.8, 5.4, math.radians(20), math.radians(-40))
    ]

    for d_name, dx, dy, dz, rot_x, rot_z in dish_positions:
        # Telescopic mounting pedestal
        pedestal = create_cylinder(f"Dish_Pedestal_{d_name}", (dx, dy, dz + 0.3), radius=0.18, depth=0.9,
                                   mat=mats['graphite'], collection=col)

        swivel = create_icosphere(f"Dish_Swivel_{d_name}", (dx, dy, dz + 0.8), radius=0.28,
                                  mat=mats['orange'], collection=col)

        # Parabolic dish bowl (cylinder + inner inset glow feed horn)
        dish_bowl = create_cylinder(f"Dish_Bowl_{d_name}", (dx, dy, dz + 1.2), radius=0.95, depth=0.2, vertices=24,
                                    rotation=(rot_x, 0, rot_z), mat=mats['graphite'], collection=col)
        dish_bowl.scale = (1.0, 1.0, 0.4)

        feed_horn = create_cylinder(f"Dish_Feed_{d_name}", (dx, dy, dz + 1.4), radius=0.08, depth=0.5,
                                    rotation=(rot_x, 0, rot_z), mat=mats['chrome'], collection=col)

    # 3. Solar Panel Wings (Roof flank deployable arrays)
    for side in [-1, 1]:
        wing_hinge = create_box(f"Solar_Hinge_{side}", (side * 2.1, 1.8, 5.3), (0.2, 1.8, 0.2),
                                mat=mats['graphite'], collection=col)

        solar_panel = create_box(f"Solar_Panel_Array_{side}", (side * 3.3, 1.8, 5.35), (2.2, 1.8, 0.08),
                                 rotation=(0, side * math.radians(-12), 0), mat=mats['solar'], collection=col, bevel_width=0.02)

        # Metallic border frame around solar cells
        solar_border = create_box(f"Solar_Border_{side}", (side * 3.3, 1.8, 5.35), (2.3, 1.9, 0.06),
                                  rotation=(0, side * math.radians(-12), 0), mat=mats['graphite'], collection=col)


def build_rear_exhausts_and_radiators(mats, col):
    """Builds stern heavy horizontal thermal exhaust tubes & side radiator cooling vents."""
    stern_y = -3.8

    # 2 Heavy Cylindrical Thermal Exhaust Pipes
    for side in [-1, 1]:
        pipe_x = side * 1.5
        pipe_z = 3.2

        # Outer heat shield shroud
        shroud = create_cylinder(f"Exhaust_Shroud_{side}", (pipe_x, stern_y - 0.7, pipe_z), radius=0.55, depth=1.6,
                                 rotation=(math.radians(90), 0, 0), mat=mats['graphite'], collection=col, bevel_width=0.04)

        # Inner thermal pipe liner (Scorched dark metal)
        liner = create_cylinder(f"Exhaust_Liner_{side}", (pipe_x, stern_y - 0.75, pipe_z), radius=0.45, depth=1.65,
                                rotation=(math.radians(90), 0, 0), mat=mats['tread_metal'], collection=col, bevel=False)

        # Internal glowing thermal ring (Emissive heat glow)
        glow_ring = create_cylinder(f"Exhaust_Heat_Glow_{side}", (pipe_x, stern_y - 1.2, pipe_z), radius=0.38, depth=0.2,
                                    rotation=(math.radians(90), 0, 0), mat=mats['exhaust_glow'], collection=col, bevel=False)

        # Point light inside exhaust for real heat glow illumination
        ex_light_data = bpy.data.lights.new(name=f"Exhaust_Light_Data_{side}", type='POINT')
        ex_light_data.energy = 250.0
        ex_light_data.color = (1.0, 0.3, 0.0)
        ex_light_obj = bpy.data.objects.new(name=f"Exhaust_Light_{side}", object_data=ex_light_data)
        ex_light_obj.location = (pipe_x, stern_y - 1.5, pipe_z)
        col.objects.link(ex_light_obj)

    # Lateral Radiator Cooling Vents on stern hull flanks
    for side in [-1, 1]:
        rad_base = create_box(f"Radiator_Housing_{side}", (side * 2.8, -2.4, 3.4), (0.2, 2.2, 1.4),
                              mat=mats['graphite'], collection=col)

        # Cooling fins grid inside radiator vent
        for fin_i in range(8):
            fin_y = -3.2 + fin_i * 0.25
            fin = create_box(f"Radiator_Fin_{side}_{fin_i}", (side * 2.88, fin_y, 3.4), (0.1, 0.08, 1.2),
                             mat=mats['tread_metal'], collection=col, bevel=False)


def build_snow_accumulations(mats, col):
    """Builds procedural / 3D arctic frost snow accumulation caps on flat upper surfaces and rims."""
    # Snow on roof deck cap
    snow_roof = create_box("Snow_Roof_Accumulation", (0, 0.2, 5.33), (4.1, 6.6, 0.12),
                           mat=mats['snow'], collection=col, bevel_width=0.03)

    # Snow on top rim of snowplow blade
    snow_blade = create_box("Snow_Plow_Blade_Rim", (0, 6.45, 2.45), (7.3, 0.3, 0.15),
                            mat=mats['snow'], collection=col, bevel_width=0.04)

    # Snow caps on tread mudguards
    track_positions = [(-3.2, 2.6), (3.2, 2.6), (-3.2, -2.6), (3.2, -2.6)]
    for idx, (tx, ty) in enumerate(track_positions):
        snow_mud = create_box(f"Snow_Mudguard_Cap_{idx}", (tx, ty, 2.18), (1.3, 3.6, 0.1),
                              mat=mats['snow'], collection=col, bevel_width=0.03)

    # Frost patches on windshield visor frame top
    snow_visor = create_box("Snow_Windshield_Visor", (0, 5.5, 4.45), (2.9, 0.35, 0.1),
                            rotation=(math.radians(22), 0, 0), mat=mats['snow'], collection=col, bevel_width=0.02)


def build_ground_snow_terrain(mats, col):
    """Builds an arctic tundra ground terrain mesh with ice crags and tracks under vehicle."""
    bpy.ops.mesh.primitive_grid_add(x_subdivisions=40, y_subdivisions=40, size=35.0, location=(0, 0, 0))
    terrain = bpy.context.active_object
    terrain.name = "Arctic_Ground_Tundra"
    terrain.data.materials.append(mats['ground'])
    if terrain.name not in col.objects:
        col.objects.link(terrain)

    # Sculpt subtle terrain displacement for snow dunes and track ruts
    bm = bmesh.new()
    bm.from_mesh(terrain.data)
    for v in bm.verts:
        # Subtle snow dune wave function
        dist_c = math.sqrt(v.co.x ** 2 + v.co.y ** 2)
        dune_z = math.sin(v.co.x * 0.25) * 0.25 + math.cos(v.co.y * 0.2) * 0.3
        # Flatten slightly right under vehicle (X within -4..4, Y within -5..7)
        if -4.5 < v.co.x < 4.5 and -6.0 < v.co.y < 7.5:
            dune_z *= 0.15
        v.co.z = dune_z
    bm.to_mesh(terrain.data)
    bm.free()

    # Ice crags / rocks scattered around the background tundra
    for i in range(12):
        rx = random.uniform(-15.0, 15.0)
        ry = random.uniform(-14.0, 14.0)
        if -5.0 < rx < 5.0 and -7.0 < ry < 8.0:
            continue  # keep clear of vehicle center
        scale_xyz = (random.uniform(0.8, 2.2), random.uniform(0.8, 2.2), random.uniform(0.5, 1.5))
        crag = create_icosphere(f"Ice_Crag_{i}", (rx, ry, 0.2), radius=1.0, subdivisions=1,
                                mat=mats['snow'], collection=col)
        crag.scale = scale_xyz


# -------------------------------------------------------------
# LIGHTING & CAMERA SETUP
# -------------------------------------------------------------
def setup_lighting(col):
    """Sets up realistic arctic studio / environment lighting."""
    # Key Sun Light (Low Arctic Sun angle)
    sun_data = bpy.data.lights.new(name="Arctic_Key_Sun_Data", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (0.95, 0.98, 1.0)
    sun_data.angle = math.radians(5)
    sun_obj = bpy.data.objects.new(name="Arctic_Key_Sun", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(45), math.radians(-25), math.radians(40))
    col.objects.link(sun_obj)

    # Soft Fill Light (Atmospheric Cyan Ice Reflection)
    fill_data = bpy.data.lights.new(name="Arctic_Fill_Light_Data", type='SUN')
    fill_data.energy = 1.8
    fill_data.color = (0.7, 0.88, 1.0)
    fill_obj = bpy.data.objects.new(name="Arctic_Fill_Light", object_data=fill_data)
    fill_obj.rotation_euler = (math.radians(65), math.radians(135), math.radians(-30))
    col.objects.link(fill_obj)

    # Rim Light (Crisp Warm/Orange edge contrast)
    rim_data = bpy.data.lights.new(name="Arctic_Rim_Light_Data", type='SUN')
    rim_data.energy = 3.2
    rim_data.color = (1.0, 0.85, 0.6)
    rim_obj = bpy.data.objects.new(name="Arctic_Rim_Light", object_data=rim_data)
    rim_obj.rotation_euler = (math.radians(30), math.radians(-140), math.radians(160))
    col.objects.link(rim_obj)


def setup_camera(col):
    """Sets up camera at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)."""
    cam_data = bpy.data.cameras.new("Isometric_Camera")
    cam_data.lens = 50
    cam_obj = bpy.data.objects.new("Camera", cam_data)

    cam_pos = Vector((18.0, -22.0, 14.0))
    target_pos = Vector((0.0, 0.0, 1.0))

    cam_obj.location = cam_pos
    direction = target_pos - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj


def configure_render():
    """Configures Cycles / Eevee render settings for Blender 5.2.1 LTS."""
    scene = bpy.context.scene

    # Try Cycles engine first
    scene.render.engine = 'CYCLES'
    try:
        scene.cycles.device = 'GPU'
        prefs = bpy.context.preferences.addons['cycles'].preferences
        prefs.get_devices()
        for d in prefs.devices:
            d.use = True
    except Exception:
        scene.cycles.device = 'CPU'

    scene.cycles.samples = 128
    scene.cycles.use_denoising = True

    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.film_transparent = False


# -------------------------------------------------------------
# MAIN EXECUTION
# -------------------------------------------------------------
def main():
    print("=== Starting Asset 25: Sci-Fi Arctic Mobile Exploration Research Station ===")
    col = clean_scene()
    mats = create_materials()

    print("Building Octagonal Main Hull...")
    build_octagonal_main_hull(mats, col)

    print("Building Cockpit...")
    build_cockpit(mats, col)

    print("Building 4 Articulated Snowcat Treads...")
    build_4_snowcat_treads(mats, col)

    print("Building Snowplow Blade with Hazard Striping...")
    build_snowplow_blade(mats, col)

    print("Building Geodesic Dome & Antenna Array...")
    build_geodesic_dome_and_antennas(mats, col)

    print("Building Rear Thermal Exhausts & Radiator Vents...")
    build_rear_exhausts_and_radiators(mats, col)

    print("Building Arctic Frost Accumulations...")
    build_snow_accumulations(mats, col)

    print("Building Arctic Ground Tundra...")
    build_ground_snow_terrain(mats, col)

    print("Setting up Lighting & Camera...")
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    # 1. Export GLB
    print(f"Exporting GLB to: {GLB_PATH}")
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.export_scene.gltf(
        filepath=GLB_PATH,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT'
    )
    print("GLB export complete.")

    # 2. Render PNG Preview
    print(f"Rendering PNG preview to: {PREVIEW_PATH}")
    bpy.context.scene.render.filepath = PREVIEW_PATH
    bpy.ops.render.render(write_still=True)
    print("PNG preview render complete.")


if __name__ == "__main__":
    main()
