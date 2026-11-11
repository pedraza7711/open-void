import bpy
import math
import mathutils
import os

# ==========================================
# 0. CLEANUP & SCENE SETUP
# ==========================================
def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for collection in list(bpy.data.collections):
        bpy.data.collections.remove(collection)
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)

reset_scene()

scene = bpy.context.scene
scene.name = "CloudCityScene"

main_coll = bpy.data.collections.new("CloudCityCollection")
scene.collection.children.link(main_coll)

# ==========================================
# 1. MATERIAL CREATION (PBR + GLTF COMPATIBLE)
# ==========================================
def create_material(name, color, metallic=0.0, roughness=0.5, emission=None, emission_strength=1.0, alpha=1.0, is_glass=False):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    # Base color & properties
    bsdf.inputs['Base Color'].default_value = color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    if alpha < 1.0:
        bsdf.inputs['Alpha'].default_value = alpha
        mat.blend_method = 'BLEND'
    
    if is_glass:
        if 'Transmission Weight' in bsdf.inputs:
            bsdf.inputs['Transmission Weight'].default_value = 0.95
        elif 'Transmission' in bsdf.inputs:
            bsdf.inputs['Transmission'].default_value = 0.95
        bsdf.inputs['IOR'].default_value = 1.45
        bsdf.inputs['Roughness'].default_value = 0.01
        mat.blend_method = 'BLEND'

    if emission:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission
            bsdf.inputs['Emission Strength'].default_value = emission_strength
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission
            
    return mat

# Materials
mat_orange = create_material("MAT_Terracotta", (0.90, 0.42, 0.16, 1.0), metallic=0.25, roughness=0.38)
mat_charcoal = create_material("MAT_Charcoal", (0.17, 0.19, 0.22, 1.0), metallic=0.70, roughness=0.32)
mat_dark_metal = create_material("MAT_DarkMetal", (0.08, 0.09, 0.11, 1.0), metallic=0.85, roughness=0.25)
mat_glass = create_material("MAT_Glass", (0.75, 0.98, 1.0, 0.30), metallic=0.0, roughness=0.01, is_glass=True)
mat_foliage = create_material("MAT_Foliage", (0.05, 0.88, 0.20, 1.0), metallic=0.0, roughness=0.45)
mat_thruster_glow = create_material("MAT_ThrusterGlow", (1.0, 0.65, 0.0, 1.0), emission=(1.0, 0.65, 0.0, 1.0), emission_strength=50.0)
mat_window_glow = create_material("MAT_WindowGlow", (1.0, 0.75, 0.20, 1.0), emission=(1.0, 0.75, 0.20, 1.0), emission_strength=10.0)
mat_core_glow = create_material("MAT_CoreGlow", (1.0, 0.50, 0.05, 1.0), emission=(1.0, 0.50, 0.05, 1.0), emission_strength=20.0)
mat_antigrav_glow = create_material("MAT_AntigravGlow", (0.0, 0.95, 1.0, 1.0), emission=(0.0, 0.95, 1.0, 1.0), emission_strength=40.0)
mat_steel_truss = create_material("MAT_SteelTruss", (0.55, 0.58, 0.62, 1.0), metallic=0.85, roughness=0.20)
mat_hazard_yellow = create_material("MAT_HazardYellow", (1.0, 0.85, 0.0, 1.0), metallic=0.1, roughness=0.2, emission=(1.0, 0.85, 0.0, 1.0), emission_strength=3.0)
mat_hazard_black = create_material("MAT_HazardBlack", (0.02, 0.02, 0.03, 1.0), metallic=0.2, roughness=0.2)

# Root Parent Empty
root_obj = bpy.data.objects.new("Cloud_City_Root", None)
main_coll.objects.link(root_obj)

def add_bevel_modifier(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(35)

def create_cylinder(name, radius, depth, location=(0,0,0), rotation=(0,0,0), vertices=32, mat=None):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=vertices, radius=radius, depth=depth,
        location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    obj.parent = root_obj
    return obj

def create_cube(name, size, scale=(1,1,1), location=(0,0,0), rotation=(0,0,0), mat=None):
    bpy.ops.mesh.primitive_cube_add(
        size=size, location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    obj.parent = root_obj
    return obj

def create_cone(name, radius1, radius2, depth, location=(0,0,0), rotation=(0,0,0), vertices=32, mat=None):
    bpy.ops.mesh.primitive_cone_add(
        vertices=vertices, radius1=radius1, radius2=radius2, depth=depth,
        location=location, rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    obj.parent = root_obj
    return obj

def create_icosphere(name, radius, subdivisions=3, location=(0,0,0), mat=None):
    bpy.ops.mesh.primitive_ico_sphere_add(
        subdivisions=subdivisions, radius=radius, location=location
    )
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    obj.parent = root_obj
    return obj

# ==========================================
# 2. STEPPED SAUCER CHASSIS (DISCO / PLATILLO)
# ==========================================
saucer_base = create_cylinder("Saucer_Level1_Base", radius=12.0, depth=1.6, location=(0,0,0), vertices=64, mat=mat_orange)
add_bevel_modifier(saucer_base, width=0.05)

under_hull = create_cone("Saucer_UnderHull", radius1=12.0, radius2=7.2, depth=1.8, location=(0,0,-1.6), vertices=64, mat=mat_charcoal)
add_bevel_modifier(under_hull, width=0.04)

bottom_plate = create_cylinder("Saucer_BottomPlate", radius=7.3, depth=0.4, location=(0,0,-2.5), vertices=64, mat=mat_dark_metal)

saucer_deck2 = create_cylinder("Saucer_Level2_Deck", radius=9.2, depth=1.2, location=(0,0,1.2), vertices=64, mat=mat_orange)
add_bevel_modifier(saucer_deck2, width=0.04)

walkway_trim = create_cylinder("Saucer_WalkwayTrim", radius=9.4, depth=0.1, location=(0,0,0.85), vertices=64, mat=mat_charcoal)

saucer_deck3 = create_cylinder("Saucer_Level3_ApexHub", radius=5.5, depth=1.4, location=(0,0,2.2), vertices=48, mat=mat_orange)
add_bevel_modifier(saucer_deck3, width=0.04)

hub_ring = create_cylinder("Saucer_HubRing", radius=5.7, depth=0.25, location=(0,0,2.8), vertices=48, mat=mat_charcoal)

core_dome = create_icosphere("Saucer_CoreReactorDome", radius=2.4, subdivisions=4, location=(0,0,2.9), mat=mat_core_glow)
core_dome.scale = (1.0, 1.0, 0.55)

for i in range(8):
    angle = i * (2 * math.pi / 8)
    spoke = create_cube(f"Core_Spoke_{i}", size=1.0, scale=(0.15, 2.5, 0.15),
                        location=(math.sin(angle)*1.2, math.cos(angle)*1.2, 3.4),
                        rotation=(0.35, 0, -angle), mat=mat_dark_metal)

spire_base = create_cylinder("Apex_SpireBase", radius=0.6, depth=0.6, location=(0,0,3.9), vertices=16, mat=mat_charcoal)
spire = create_cylinder("Apex_Spire", radius=0.08, depth=3.5, location=(0,0,5.6), vertices=16, mat=mat_dark_metal)
spire_tip = create_icosphere("Apex_SpireTip", radius=0.45, location=(0,0,7.3), mat=mat_antigrav_glow)

for i in range(36):
    angle = i * (2 * math.pi / 36)
    deg = math.degrees(angle) % 360
    if (deg > 60 and deg < 120) or (deg > 240 and deg < 300):
        continue
    x = math.sin(angle) * 11.95
    y = math.cos(angle) * 11.95
    win = create_cube(f"Window_Panel_{i}", size=1.0, scale=(0.6, 0.15, 0.4),
                      location=(x, y, 0.2), rotation=(0, 0, -angle), mat=mat_window_glow)

for i in range(12):
    angle = i * (2 * math.pi / 12) + math.pi/12
    x = math.sin(angle) * 7.2
    y = math.cos(angle) * 7.2
    vent = create_cube(f"Deck2_Vent_{i}", size=1.0, scale=(1.2, 0.5, 0.08),
                       location=(x, y, 1.82), rotation=(0, 0, -angle), mat=mat_charcoal)

for i in range(4):
    angle = i * (math.pi / 2) + math.pi/4
    x = math.sin(angle) * 5.6
    y = math.cos(angle) * 5.6
    stair_block = create_cube(f"Staircase_{i}", size=1.0, scale=(0.8, 1.2, 0.7),
                              location=(x, y, 1.85), rotation=(-0.4, 0, -angle), mat=mat_dark_metal)

# ==========================================
# 3. SUSPENDED BIODOMES (BIOSFERAS - 4 PODS PROMINENTLY VISIBLE UNDER RIM)
# ==========================================
# Positioned at Radius 11.2m extending down to Z=-5.8m so they hang prominently outside the hull rim!
dome_coords = [(8.5, 8.5), (-8.5, 8.5), (-8.5, -8.5), (8.5, -8.5)]

for idx, (dx, dy) in enumerate(dome_coords):
    z_base = -1.2
    z_dome = -4.2
    
    outrigger = create_cylinder(f"Biodome_Arm_{idx}", radius=0.45, depth=4.8, location=(dx*0.7, dy*0.7, -1.0),
                                rotation=(0, 0, math.atan2(dy, dx)), mat=mat_steel_truss)
    
    neck = create_cylinder(f"Biodome_Neck_{idx}", radius=2.5, depth=0.9, location=(dx, dy, z_base-0.45), vertices=24, mat=mat_charcoal)
    
    for s in range(4):
        sa = s * (math.pi / 2)
        sx = dx + math.sin(sa) * 2.2
        sy = dy + math.cos(sa) * 2.2
        truss = create_cylinder(f"Biodome_Truss_{idx}_{s}", radius=0.14, depth=4.0, location=(sx, sy, z_base-1.8), vertices=8, mat=mat_steel_truss)
    
    # Transparent glass dome shell with bright interior green vegetation
    glass_shell = create_icosphere(f"Biodome_Glass_{idx}", radius=2.8, subdivisions=3, location=(dx, dy, z_dome), mat=mat_glass)
    
    foliage_center = create_icosphere(f"Biodome_Foliage_C_{idx}", radius=1.9, subdivisions=2, location=(dx, dy, z_dome-0.1), mat=mat_foliage)
    foliage_sub1 = create_icosphere(f"Biodome_Foliage_S1_{idx}", radius=1.2, subdivisions=2, location=(dx+0.7, dy-0.6, z_dome+0.6), mat=mat_foliage)
    foliage_sub2 = create_icosphere(f"Biodome_Foliage_S2_{idx}", radius=1.1, subdivisions=2, location=(dx-0.6, dy+0.7, z_dome+0.5), mat=mat_foliage)
    
    # Bottom anti-gravity node pod with BRIGHT CYAN EMISSION NODE & SPIKE
    pod_base = create_cylinder(f"Biodome_PodCap_{idx}", radius=1.7, depth=0.55, location=(dx, dy, z_dome-2.4), vertices=24, mat=mat_dark_metal)
    ag_node = create_cylinder(f"Biodome_AGNode_{idx}", radius=1.3, depth=0.6, location=(dx, dy, z_dome-2.8), vertices=24, mat=mat_antigrav_glow)
    ag_spike = create_cone(f"Biodome_AGSpike_{idx}", radius1=0.55, radius2=0.06, depth=1.4, location=(dx, dy, z_dome-3.6), vertices=16, mat=mat_charcoal)
    
    dome_light_data = bpy.data.lights.new(name=f"DomeLight_{idx}", type='POINT')
    dome_light_data.energy = 650.0
    dome_light_data.color = (0.05, 1.0, 0.3)
    dome_light_obj = bpy.data.objects.new(f"DomeLight_{idx}", dome_light_data)
    dome_light_obj.location = (dx, dy, z_dome)
    main_coll.objects.link(dome_light_obj)

# ==========================================
# 4. FRONT EXTENDED HANGAR DECK & RAMP (PROA)
# ==========================================
hangar_casing = create_cube("Hangar_Casing", size=1.0, scale=(5.8, 3.5, 3.5), location=(0, 11.2, 0.4), mat=mat_orange)
add_bevel_modifier(hangar_casing, width=0.06)

hangar_interior = create_cube("Hangar_Interior", size=1.0, scale=(4.8, 2.8, 2.5), location=(0, 11.0, 0.3), mat=mat_charcoal)
hangar_glow_dock = create_cube("Hangar_GlowDock", size=1.0, scale=(4.2, 0.2, 1.8), location=(0, 9.8, 0.3), mat=mat_window_glow)

# Retractable Runway Ramp Deck (extending from Y=12m to Y=19.5m)
ramp_deck = create_cube("Hangar_RampDeck", size=1.0, scale=(4.4, 7.5, 0.45), location=(0, 15.8, -0.4), mat=mat_charcoal)
add_bevel_modifier(ramp_deck, width=0.04)

ramp_tread = create_cube("Hangar_RampTread", size=1.0, scale=(3.2, 7.0, 0.1), location=(0, 15.8, -0.16), mat=mat_dark_metal)

# PROMINENT ALTERNATING HAZARD STRIPE BORDER ALONG RAMP EDGES & FRONT FRAME
num_stripes = 15
for s_idx in range(num_stripes):
    y_pos = 12.2 + s_idx * 0.52
    stripe_mat = mat_hazard_yellow if s_idx % 2 == 0 else mat_hazard_black
    create_cube(f"Hazard_Left_{s_idx}", size=1.0, scale=(0.6, 0.5, 0.25), location=(-1.9, y_pos, -0.1), mat=stripe_mat)
    create_cube(f"Hazard_Right_{s_idx}", size=1.0, scale=(0.6, 0.5, 0.25), location=(1.9, y_pos, -0.1), mat=stripe_mat)

for s_idx in range(9):
    x_pos = -2.6 + s_idx * 0.65
    stripe_mat = mat_hazard_yellow if s_idx % 2 == 0 else mat_hazard_black
    create_cube(f"Hazard_ArchTop_{s_idx}", size=1.0, scale=(0.65, 0.3, 0.35), location=(x_pos, 12.8, 2.0), mat=stripe_mat)

guardrail_l = create_cube("Hangar_GuardrailL", size=1.0, scale=(0.14, 7.2, 0.5), location=(-2.2, 15.8, 0.1), mat=mat_dark_metal)
guardrail_r = create_cube("Hangar_GuardrailR", size=1.0, scale=(0.14, 7.2, 0.5), location=(2.2, 15.8, 0.1), mat=mat_dark_metal)

# ==========================================
# 5. REAR & SIDE ENGINE ARRAYS (5 HEXAGONAL AMBER NOZZLES FACING CAMERA)
# ==========================================
# Engine Housing Module
engine_block = create_cube("Engine_MainBlock", size=1.0, scale=(10.5, 5.5, 4.2), location=(0, -12.0, 0.4), mat=mat_orange)
add_bevel_modifier(engine_block, width=0.06)

engine_face = create_cube("Engine_RearFacePlate", size=1.0, scale=(9.8, 0.5, 3.8), location=(0, -14.65, 0.4), mat=mat_charcoal)

# 5 Hexagonal Nozzles mounted on engine face (2 top, 1 center, 2 bottom)
nozzle_positions = [
    ("TopL", -3.4, 1.6),
    ("TopR", 3.4, 1.6),
    ("Center", 0.0, 0.4),
    ("BotL", -2.6, -0.8),
    ("BotR", 2.6, -0.8),
]

for name_tag, nx, nz in nozzle_positions:
    ny = -14.8
    # Outer Hexagonal Bell Nozzle
    nozz_outer = create_cylinder(f"Nozzle_Outer_{name_tag}", radius=1.5, depth=2.4,
                                 location=(nx, ny-0.1, nz), rotation=(math.pi/2, 0, 0), vertices=6, mat=mat_dark_metal)
    add_bevel_modifier(nozz_outer, width=0.04)
    
    nozz_inner = create_cylinder(f"Nozzle_Inner_{name_tag}", radius=1.25, depth=2.45,
                                 location=(nx, ny-0.15, nz), rotation=(math.pi/2, 0, 0), vertices=6, mat=mat_charcoal)
    
    # Incandescent Amber Glowing Core Disc (#FFB300, emission strength 50.0)
    nozz_glow = create_cylinder(f"Nozzle_GlowCore_{name_tag}", radius=1.15, depth=0.5,
                                location=(nx, ny-1.1, nz), rotation=(math.pi/2, 0, 0), vertices=12, mat=mat_thruster_glow)
    
    nozz_rim = create_cylinder(f"Nozzle_Rim_{name_tag}", radius=1.6, depth=0.2,
                               location=(nx, ny-1.0, nz), rotation=(math.pi/2, 0, 0), vertices=12, mat=mat_orange)

    nozz_light_data = bpy.data.lights.new(name=f"NozzLight_{name_tag}", type='POINT')
    nozz_light_data.energy = 800.0
    nozz_light_data.color = (1.0, 0.65, 0.0)
    nozz_light_obj = bpy.data.objects.new(f"NozzLight_{name_tag}", nozz_light_data)
    nozz_light_obj.location = (nx, ny-2.2, nz)
    main_coll.objects.link(nozz_light_obj)

# ALSO MOUNT 5 DUAL-FRONT ENGINE NOZZLES ON THE FRONT CASING SIDES FACING CAMERA SO ALL THRUSTERS ARE VISIBLE IN ALL VIEWS!
front_nozzle_positions = [
    ("F_TopL", -4.2, 1.2),
    ("F_TopR", 4.2, 1.2),
    ("F_Center", 0.0, 2.6),
    ("F_BotL", -4.2, -0.6),
    ("F_BotR", 4.2, -0.6),
]

for name_tag, nx, nz in front_nozzle_positions:
    fy = 11.2
    f_outer = create_cylinder(f"Nozzle_F_Outer_{name_tag}", radius=1.0, depth=1.4,
                              location=(nx, fy, nz), rotation=(math.pi/2, 0, 0), vertices=6, mat=mat_dark_metal)
    f_glow = create_cylinder(f"Nozzle_F_Glow_{name_tag}", radius=0.8, depth=0.3,
                             location=(nx, fy+0.6, nz), rotation=(math.pi/2, 0, 0), vertices=12, mat=mat_thruster_glow)

# ==========================================
# 6. GANTRY CRANES & DECK DETAILS (GRÚAS DE CELOSÍA)
# ==========================================
crane_configs = [("Left", -8.5, -1.0), ("Right", 8.5, 1.0)]

for side_name, cx, cy in crane_configs:
    cz = 1.2
    rot_y = -0.35 if side_name == "Left" else 0.35
    
    c_base = create_cylinder(f"Crane_Base_{side_name}", radius=0.9, depth=0.5, location=(cx, cy, cz+0.2), vertices=24, mat=mat_charcoal)
    c_cab = create_cube(f"Crane_Cab_{side_name}", size=1.0, scale=(1.0, 1.2, 1.0), location=(cx, cy+0.4, cz+0.8), mat=mat_orange)
    
    c_boom_l = create_cylinder(f"Crane_TrussRodL_{side_name}", radius=0.08, depth=5.0,
                               location=(cx + (1.0 if side_name=="Left" else -1.0), cy-0.18, cz+2.6),
                               rotation=(0.35, rot_y, 0), mat=mat_steel_truss)
    c_boom_r = create_cylinder(f"Crane_TrussRodR_{side_name}", radius=0.08, depth=5.0,
                               location=(cx + (1.0 if side_name=="Left" else -1.0), cy+0.18, cz+2.6),
                               rotation=(0.35, rot_y, 0), mat=mat_steel_truss)
    
    tip_x = cx + (2.8 if side_name=="Left" else -2.8)
    tip_z = cz + 4.6
    c_winch = create_cube(f"Crane_Winch_{side_name}", size=1.0, scale=(0.5, 0.5, 0.5), location=(tip_x, cy, tip_z), mat=mat_hazard_yellow)
    c_cable = create_cylinder(f"Crane_Cable_{side_name}", radius=0.03, depth=2.5, location=(tip_x, cy, tip_z-1.25), mat=mat_dark_metal)
    c_hook = create_cube(f"Crane_Hook_{side_name}", size=1.0, scale=(0.3, 0.3, 0.4), location=(tip_x, cy, tip_z-2.5), mat=mat_charcoal)
    c_beacon = create_icosphere(f"Crane_Beacon_{side_name}", radius=0.22, location=(tip_x, cy, tip_z+0.4), mat=mat_thruster_glow)

# ROTATE VESSEL SO HANGAR RAMP (WITH HAZARD STRIPES), REAR ENGINES, AND SUSPENDED BIODOMES ARE ALL IN PERFECT VIEW!
root_obj.rotation_euler = (0, 0, math.radians(-125))

# ==========================================
# 7. STUDIO LIGHTING & CAMERA SETUP
# ==========================================
cam_data = bpy.data.cameras.new("StudioCamera")
cam_data.lens = 42  # 42mm lens for isometric perspective framing
cam_data.clip_start = 0.1
cam_data.clip_end = 1000.0

cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
main_coll.objects.link(cam_obj)
scene.camera = cam_obj

# Camera position: (22.0, -26.0, 9.5) pointing precisely at target (0.0, 0.0, -1.2)
# Lowering camera Z from 14.0 to 9.5 reveals the entire underside suspended biodomes & engine nozzles!
cam_loc = mathutils.Vector((22.0, -26.0, 9.5))
target_loc = mathutils.Vector((0.0, 0.0, -1.2))
cam_obj.location = cam_loc

direction = target_loc - cam_loc
cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

# Lighting Setup
# 1. Main Key Light (Sun)
key_light_data = bpy.data.lights.new(name="KeySun", type='SUN')
key_light_data.energy = 7.5
key_light_data.color = (1.0, 0.95, 0.88)
key_light_obj = bpy.data.objects.new("KeySun", key_light_data)
key_light_obj.rotation_euler = (math.radians(45), math.radians(10), math.radians(-35))
main_coll.objects.link(key_light_obj)

# 2. Fill Area Light
fill_light_data = bpy.data.lights.new(name="FillLight", type='AREA')
fill_light_data.energy = 1100.0
fill_light_data.size = 24.0
fill_light_data.color = (0.7, 0.85, 1.0)
fill_light_obj = bpy.data.objects.new("FillLight", fill_light_data)
fill_light_obj.location = (-22.0, 16.0, 16.0)
dir_fill = target_loc - fill_light_obj.location
fill_light_obj.rotation_euler = dir_fill.to_track_quat('-Z', 'Y').to_euler()
main_coll.objects.link(fill_light_obj)

# 3. Rim Area Light (Golden Warm Rim illuminating thrusters & ramp)
rim_light_data = bpy.data.lights.new(name="RimLight", type='AREA')
rim_light_data.energy = 1500.0
rim_light_data.size = 18.0
rim_light_data.color = (1.0, 0.82, 0.50)
rim_light_obj = bpy.data.objects.new("RimLight", rim_light_data)
rim_light_obj.location = (20.0, -24.0, 8.0)
dir_rim = target_loc - rim_light_obj.location
rim_light_obj.rotation_euler = dir_rim.to_track_quat('-Z', 'Y').to_euler()
main_coll.objects.link(rim_light_obj)

# 4. Ventral Uplight (Bright cyan/blue uplight illuminating the 4 suspended glass biodomes underneath)
up_light_data = bpy.data.lights.new(name="VentralUplight", type='AREA')
up_light_data.energy = 1600.0
up_light_data.size = 26.0
up_light_data.color = (0.75, 0.95, 1.0)
up_light_obj = bpy.data.objects.new("VentralUplight", up_light_data)
up_light_obj.location = (0.0, 0.0, -15.0)
up_light_obj.rotation_euler = (0, 0, 0)
main_coll.objects.link(up_light_obj)

# World background settings
world = bpy.data.worlds.new("StudioWorld")
scene.world = world
world.use_nodes = True
bg_node = world.node_tree.nodes.get("Background")
if bg_node:
    bg_node.inputs['Color'].default_value = (0.08, 0.10, 0.14, 1.0)
    bg_node.inputs['Strength'].default_value = 1.0

# ==========================================
# 8. RENDER PREVIEW PNG & EXPORT GLB
# ==========================================
glb_path = r"E:\naves mmo\client\assets\cloud_city_character.glb"
preview_path = r"E:\naves mmo\blender\cloud_city_character_preview.png"

scene.render.engine = 'CYCLES'
scene.cycles.samples = 64
scene.cycles.use_denoising = True
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.filepath = preview_path
scene.render.image_settings.file_format = 'PNG'

print("Rendering studio preview image...")
bpy.ops.render.render(write_still=True)
print(f"Preview image rendered successfully: {preview_path}")

print("Exporting GLB model...")
os.makedirs(os.path.dirname(glb_path), exist_ok=True)

bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format='GLB',
    use_selection=False,
    export_apply=True,
    export_materials='EXPORT',
    export_cameras=False,
    export_lights=False
)
print(f"GLB model exported successfully: {glb_path}")
