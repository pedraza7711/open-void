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
scene.name = "CloudGasStationScene"

main_coll = bpy.data.collections.new("CloudGasStationCollection")
scene.collection.children.link(main_coll)

# ==========================================
# 1. MATERIAL CREATION (PBR + GLTF COMPATIBLE)
# ==========================================
def create_material(name, color, metallic=0.0, roughness=0.5, emission=None, emission_strength=1.0, alpha=1.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    bsdf.inputs['Base Color'].default_value = color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    if alpha < 1.0:
        bsdf.inputs['Alpha'].default_value = alpha
        mat.blend_method = 'BLEND'

    if emission:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission
            bsdf.inputs['Emission Strength'].default_value = emission_strength
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission
            
    return mat

# Required exact hex colors:
# Slate Gray Chassis (#2B2D31) -> (0.1686, 0.1765, 0.1921, 1.0)
# Polished Pipes (#555B66) -> (0.3333, 0.3568, 0.4000, 1.0)
# Industrial Orange Tanks (#E65100) -> (0.9020, 0.3176, 0.0000, 1.0)
# Rear Thruster Glow Amber/Yellow (#FFE58F) -> (1.0000, 0.8980, 0.5607, 1.0), emission strength 12.0

mat_chassis = create_material("MAT_SlateChassis", (0.1686, 0.1765, 0.1921, 1.0), metallic=0.75, roughness=0.32)
mat_pipes = create_material("MAT_PolishedPipes", (0.3333, 0.3568, 0.4000, 1.0), metallic=0.92, roughness=0.18)
mat_tanks = create_material("MAT_IndustrialOrange", (0.9020, 0.3176, 0.0000, 1.0), metallic=0.30, roughness=0.35)
mat_hazard_yellow = create_material("MAT_HazardYellow", (1.0000, 0.7569, 0.0275, 1.0), metallic=0.10, roughness=0.25, emission=(1.0000, 0.7569, 0.0275, 1.0), emission_strength=2.0)
mat_hazard_black = create_material("MAT_HazardBlack", (0.0800, 0.0800, 0.0900, 1.0), metallic=0.40, roughness=0.35)
mat_thruster_amber = create_material("MAT_ThrusterAmber", (1.0000, 0.8980, 0.5607, 1.0), emission=(1.0000, 0.8980, 0.5607, 1.0), emission_strength=12.0)
mat_suction_glow = create_material("MAT_SuctionGlow", (0.0000, 0.8500, 1.0000, 1.0), emission=(0.0000, 0.8500, 1.0000, 1.0), emission_strength=8.0)
mat_dark_metal = create_material("MAT_DarkMetal", (0.0600, 0.0700, 0.0900, 1.0), metallic=0.85, roughness=0.25)
mat_antigrav_glow = create_material("MAT_AntigravGlow", (0.0000, 0.9000, 1.0000, 1.0), emission=(0.0000, 0.9000, 1.0000, 1.0), emission_strength=15.0)
mat_light_red = create_material("MAT_BeaconRed", (1.0, 0.1, 0.1, 1.0), emission=(1.0, 0.1, 0.1, 1.0), emission_strength=8.0)
mat_light_green = create_material("MAT_BeaconGreen", (0.1, 1.0, 0.3, 1.0), emission=(0.1, 1.0, 0.3, 1.0), emission_strength=8.0)

# Root Parent Empty
root_obj = bpy.data.objects.new("Cloud_Gas_Station_Root", None)
main_coll.objects.link(root_obj)

def add_bevel_and_wn(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(35)
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_cube(name, size=1.0, scale=(1,1,1), location=(0,0,0), rotation=(0,0,0), mat=None, bevel=True):
    bpy.ops.mesh.primitive_cube_add(size=size, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if bevel:
        add_bevel_and_wn(obj)
    obj.parent = root_obj
    return obj

def create_cylinder(name, radius=1.0, depth=2.0, location=(0,0,0), rotation=(0,0,0), vertices=32, mat=None, bevel=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    if bevel:
        add_bevel_and_wn(obj, width=0.03, segments=3)
    obj.parent = root_obj
    return obj

def create_sphere(name, radius=1.0, location=(0,0,0), mat=None, bevel=False):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=24, radius=radius, location=location)
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    bpy.ops.object.shade_smooth()
    obj.parent = root_obj
    return obj

def create_cone(name, radius1=1.0, radius2=0.0, depth=2.0, location=(0,0,0), rotation=(0,0,0), vertices=32, mat=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2, depth=depth, location=location, rotation=rotation)
    obj = bpy.context.active_object
    obj.name = name
    if mat:
        obj.data.materials.append(mat)
    add_bevel_and_wn(obj, width=0.03, segments=3)
    obj.parent = root_obj
    return obj

# ==========================================
# 2. MAIN CHASSIS & CENTRAL DECK
# ==========================================
print("Building Main Chassis & Central Deck...")
# Main deck hull block
main_deck = create_cube("Main_Deck", size=1.0, scale=(7.4, 8.5, 1.2), location=(0, 0, 0), mat=mat_chassis)

# Lower ventral keelson / armor keel
ventral_keel = create_cube("Ventral_Keel", size=1.0, scale=(5.8, 9.0, 0.9), location=(0, 0, -0.9), mat=mat_dark_metal)

# Side armor girders
create_cube("Side_Skirt_Port", size=1.0, scale=(0.4, 8.8, 1.4), location=(-3.8, 0, 0.1), mat=mat_dark_metal)
create_cube("Side_Skirt_Starboard", size=1.0, scale=(0.4, 8.8, 1.4), location=(3.8, 0, 0.1), mat=mat_dark_metal)

# Central spine deck plate & walkways
create_cube("Central_Spine_Plate", size=1.0, scale=(2.2, 8.2, 0.15), location=(0, 0, 0.65), mat=mat_dark_metal)

# Catwalk hazard borders
create_cube("Spine_Hazard_Left", size=1.0, scale=(0.15, 8.0, 0.16), location=(-1.1, 0, 0.66), mat=mat_hazard_yellow)
create_cube("Spine_Hazard_Right", size=1.0, scale=(0.15, 8.0, 0.16), location=(1.1, 0, 0.66), mat=mat_hazard_yellow)

# ==========================================
# 3. CENTRAL DECK: 2x3 SPHERICAL GAS TANKS (#E65100) & PIPING NETWORK
# ==========================================
print("Building 2x3 Industrial Orange Gas Tanks & Polished Pipes...")

tank_x_coords = [-2.4, 2.4]
tank_y_coords = [-2.8, 0.0, 2.8]
tank_z = 1.85
tank_radius = 1.25

for ix, x in enumerate(tank_x_coords):
    for iy, y in enumerate(tank_y_coords):
        tank_name = f"Gas_Sphere_{ix+1}_{iy+1}"
        # Sphere in Industrial Orange (#E65100)
        sphere = create_sphere(tank_name, radius=tank_radius, location=(x, y, tank_z), mat=mat_tanks)
        
        # Equatorial steel mounting flange ring
        ring = create_cylinder(f"{tank_name}_Flange", radius=tank_radius * 1.02, depth=0.14, location=(x, y, tank_z), mat=mat_dark_metal)
        
        # Top pressure valve cap & beacon
        valve = create_cylinder(f"{tank_name}_Valve", radius=0.25, depth=0.35, location=(x, y, tank_z + tank_radius + 0.12), mat=mat_dark_metal)
        create_cylinder(f"{tank_name}_Beacon", radius=0.08, depth=0.1, location=(x, y, tank_z + tank_radius + 0.32), mat=mat_thruster_amber)
        
        # Support Cradles anchoring sphere to deck
        create_cube(f"{tank_name}_Cradle_Inner", size=1.0, scale=(0.3, 0.3, 1.2), location=(x + (0.5 if x < 0 else -0.5), y, tank_z - 0.7), mat=mat_dark_metal)
        create_cube(f"{tank_name}_Cradle_Base", size=1.0, scale=(0.9, 0.9, 0.25), location=(x, y, tank_z - 1.1), mat=mat_chassis)
        
        # Connection pipes into central manifold
        pipe_dir = 1.0 if x < 0 else -1.0
        create_cylinder(f"{tank_name}_PipeConn", radius=0.12, depth=abs(x) - 0.9, location=(x + pipe_dir * ((abs(x) - 0.9)/2 + 0.4), y, tank_z - 0.2), rotation=(0, math.radians(90), 0), mat=mat_pipes)

# Main Polished Feeder Lines (#555B66) along Y axis
create_cylinder("Main_Pipe_Spine_Left", radius=0.18, depth=9.5, location=(-1.1, 0, tank_z - 0.2), rotation=(math.radians(90), 0, 0), mat=mat_pipes)
create_cylinder("Main_Pipe_Spine_Right", radius=0.18, depth=9.5, location=(1.1, 0, tank_z - 0.2), rotation=(math.radians(90), 0, 0), mat=mat_pipes)
create_cylinder("Upper_Gas_Header_Pipe", radius=0.22, depth=8.5, location=(0, 0, tank_z + 1.55), rotation=(math.radians(90), 0, 0), mat=mat_pipes)

# Vertical header support posts
for y in tank_y_coords:
    create_cylinder(f"Header_Support_{y}", radius=0.1, depth=1.6, location=(0, y, tank_z + 0.75), mat=mat_dark_metal)

# ==========================================
# 4. FRONT MODULE: 2 VENTURI SUCTION FUNNELS & 4 COLLECTOR CANNONS
# ==========================================
print("Building Front Suction Module (2 Venturi Funnels & 4 Collector Cannons)...")

# Front intake bulkhead base
front_bulkhead = create_cube("Front_Bulkhead", size=1.0, scale=(6.6, 2.5, 1.8), location=(0, 4.8, 0.3), mat=mat_chassis)
front_nose_cap = create_cube("Front_Nose_Cap", size=1.0, scale=(5.4, 1.8, 1.4), location=(0, 6.8, 0.4), mat=mat_dark_metal)

# 2 Lower Venturi Suction Funnels
venturi_x = [-2.2, 2.2]
for idx, vx in enumerate(venturi_x):
    v_name = f"Venturi_Funnel_{idx+1}"
    # Outer tapered venturi housing (cone flared outwards facing forward +Y)
    v_outer = create_cone(f"{v_name}_Outer", radius1=1.45, radius2=0.75, depth=2.8, location=(vx, 6.2, -0.9), rotation=(math.radians(100), 0, 0), mat=mat_chassis)
    
    # Inner constriction ring / sleeve
    v_sleeve = create_cylinder(f"{v_name}_Sleeve", radius=0.76, depth=2.9, location=(vx, 6.2, -0.9), rotation=(math.radians(100), 0, 0), mat=mat_pipes)
    
    # Inner glowing suction intake mouth
    v_glow = create_cylinder(f"{v_name}_GlowMouth", radius=0.68, depth=0.2, location=(vx, 7.55, -1.13), rotation=(math.radians(100), 0, 0), mat=mat_suction_glow)
    
    # Front intake grill rim ring
    v_rim = create_cylinder(f"{v_name}_Rim", radius=1.5, depth=0.15, location=(vx, 7.6, -1.14), rotation=(math.radians(100), 0, 0), mat=mat_hazard_yellow)
    
    # Suction intake struts
    for angle in [0, 60, 120, 180, 240, 300]:
        rad = math.radians(angle)
        sx = vx + math.cos(rad) * 0.9
        sz = -1.13 + math.sin(rad) * 0.9
        create_cylinder(f"{v_name}_Strut_{angle}", radius=0.04, depth=1.3, location=(sx, 7.5, sz), rotation=(math.radians(100), 0, 0), mat=mat_dark_metal)

# 4 Extended Collector Cannons (arranged in 2x2 grid extending forward)
cannon_coords = [
    (-2.4, 0.4),  # Lower left
    ( 2.4, 0.4),  # Lower right
    (-2.4, 2.0),  # Upper left
    ( 2.4, 2.0)   # Upper right
]

for idx, (cx, cz) in enumerate(cannon_coords):
    c_name = f"Collector_Cannon_{idx+1}"
    # Cannon main barrel extending from Y = 6.0 to Y = 9.8
    barrel = create_cylinder(f"{c_name}_Barrel", radius=0.32, depth=4.2, location=(cx, 7.9, cz), rotation=(math.radians(90), 0, 0), mat=mat_dark_metal)
    
    # Inner polished collector sleeve (#555B66)
    sleeve = create_cylinder(f"{c_name}_PolishedSleeve", radius=0.34, depth=1.5, location=(cx, 7.5, cz), rotation=(math.radians(90), 0, 0), mat=mat_pipes)
    
    # Front collector nozzle bell
    nozzle = create_cone(f"{c_name}_NozzleBell", radius1=0.48, radius2=0.30, depth=0.9, location=(cx, 9.85, cz), rotation=(math.radians(-90), 0, 0), mat=mat_pipes)
    
    # Magnetic collector ring inside nozzle tip
    ring_glow = create_cylinder(f"{c_name}_TipGlow", radius=0.38, depth=0.1, location=(cx, 10.25, cz), rotation=(math.radians(90), 0, 0), mat=mat_suction_glow)
    
    # Hazard warning bands on cannon barrels
    band1 = create_cylinder(f"{c_name}_HazardBand", radius=0.33, depth=0.25, location=(cx, 8.8, cz), rotation=(math.radians(90), 0, 0), mat=mat_hazard_yellow)
    band2 = create_cylinder(f"{c_name}_BlackBand", radius=0.33, depth=0.25, location=(cx, 9.1, cz), rotation=(math.radians(90), 0, 0), mat=mat_hazard_black)

# Cross-bracing framework connecting the 4 collector cannons
create_cube("Cannon_Brace_Horiz_Low", size=1.0, scale=(4.6, 0.25, 0.2), location=(0, 7.8, 0.4), mat=mat_dark_metal)
create_cube("Cannon_Brace_Horiz_Top", size=1.0, scale=(4.6, 0.25, 0.2), location=(0, 7.8, 2.0), mat=mat_dark_metal)
create_cube("Cannon_Brace_Vert_Left", size=1.0, scale=(0.2, 0.25, 1.8), location=(-2.4, 7.8, 1.2), mat=mat_dark_metal)
create_cube("Cannon_Brace_Vert_Right", size=1.0, scale=(0.2, 0.25, 1.8), location=(2.4, 7.8, 1.2), mat=mat_dark_metal)

# ==========================================
# 5. PORT & STARBOARD FLOATING HELIPADS WITH HAZARD STRIPES
# ==========================================
print("Building Port & Starboard Floating Helipads with Hazard Trim...")

helipad_sides = [
    ("Port", -9.2),
    ("Starboard", 9.2)
]

for side_name, hx in helipad_sides:
    hz = 0.5
    hy = 0.0
    
    # Heavy outrigger lattice truss extending from main chassis to helipad
    arm_dir = 1.0 if hx > 0 else -1.0
    arm_center_x = (3.7 * arm_dir + hx) / 2.0
    arm_len = abs(hx - 3.7 * arm_dir)
    
    # Main horizontal support beam
    create_cube(f"Helipad_Arm_Main_{side_name}", size=1.0, scale=(arm_len, 1.2, 0.45), location=(arm_center_x, hy, hz - 0.2), mat=mat_chassis)
    # Diagonal brace beam
    create_cube(f"Helipad_Arm_Brace_{side_name}", size=1.0, scale=(arm_len * 0.9, 0.35, 0.35), location=(arm_center_x, hy - 1.2, hz - 0.4), rotation=(0, math.radians(-12 * arm_dir), 0), mat=mat_dark_metal)
    
    # Helipad Main Deck (Octagonal / Rounded Hex shape)
    pad_base = create_cylinder(f"Helipad_Deck_{side_name}", radius=2.85, depth=0.42, location=(hx, hy, hz), vertices=8, mat=mat_chassis)
    
    # Top Deck Surface Plate
    pad_top = create_cylinder(f"Helipad_Surface_{side_name}", radius=2.70, depth=0.06, location=(hx, hy, hz + 0.22), vertices=8, mat=mat_dark_metal)
    
    # Outer Hazard Warning Ring (Hazard Yellow & Black segments)
    hazard_ring_yellow = create_cylinder(f"Helipad_HazardRing_Y_{side_name}", radius=2.84, depth=0.12, location=(hx, hy, hz + 0.16), vertices=8, mat=mat_hazard_yellow)
    
    # Printed 'H' Landing Mark on Helipad center
    create_cube(f"Helipad_H_Bar1_{side_name}", size=1.0, scale=(0.28, 1.8, 0.04), location=(hx - 0.5, hy, hz + 0.26), mat=mat_hazard_yellow, bevel=False)
    create_cube(f"Helipad_H_Bar2_{side_name}", size=1.0, scale=(0.28, 1.8, 0.04), location=(hx + 0.5, hy, hz + 0.26), mat=mat_hazard_yellow, bevel=False)
    create_cube(f"Helipad_H_Cross_{side_name}", size=1.0, scale=(1.20, 0.30, 0.04), location=(hx, hy, hz + 0.26), mat=mat_hazard_yellow, bevel=False)
    
    # Perimeter Hazard Ring Trim Segments (Black stripes alternating)
    for i in range(8):
        angle = i * (360 / 8) + 22.5
        rad = math.radians(angle)
        sx = hx + math.cos(rad) * 2.76
        sy = hy + math.sin(rad) * 2.76
        create_cube(f"Helipad_HazardStrip_{side_name}_{i}", size=1.0, scale=(0.4, 0.4, 0.14), location=(sx, sy, hz + 0.18), rotation=(0, 0, rad), mat=mat_hazard_black, bevel=False)

    # Perimeter Safety Light Beacons (Red on Port, Green on Starboard)
    beacon_mat = mat_light_red if side_name == "Port" else mat_light_green
    for i in range(4):
        angle = i * 90 + 45
        rad = math.radians(angle)
        bx = hx + math.cos(rad) * 2.75
        by = hy + math.sin(rad) * 2.75
        create_cylinder(f"Helipad_Beacon_{side_name}_{i}", radius=0.09, depth=0.25, location=(bx, by, hz + 0.32), mat=beacon_mat)

    # Underside Floating Anti-Gravity Thruster Discs
    for i in range(3):
        angle = i * 120
        rad = math.radians(angle)
        px = hx + math.cos(rad) * 1.5
        py = hy + math.sin(rad) * 1.5
        create_cylinder(f"Helipad_AntigravPod_{side_name}_{i}", radius=0.65, depth=0.25, location=(px, py, hz - 0.3), mat=mat_dark_metal)
        create_cylinder(f"Helipad_AntigravGlow_{side_name}_{i}", radius=0.55, depth=0.08, location=(px, py, hz - 0.42), mat=mat_antigrav_glow)

# ==========================================
# 6. REAR REFINERY: 3 VERTICAL SMOKESTACKS WITH HAZARD TIPS & 4 REAR THRUSTERS (2x2)
# ==========================================
print("Building Rear Refinery (3 Vertical Smokestacks with Hazard Tips & 4 Rear Thrusters 2x2)...")

# Rear refinery module base housing
refinery_base = create_cube("Refinery_Base", size=1.0, scale=(6.8, 4.5, 2.2), location=(0, -4.5, 0.5), mat=mat_chassis)
refinery_tower = create_cube("Refinery_Tower", size=1.0, scale=(5.2, 3.2, 1.8), location=(0, -4.5, 2.4), mat=mat_dark_metal)

# Cooling radiator fins on refinery sides
for side in [-1, 1]:
    for i in range(6):
        fy = -3.2 - i * 0.45
        create_cube(f"Radiator_Fin_{side}_{i}", size=1.0, scale=(0.15, 0.2, 1.6), location=(3.45 * side, fy, 0.6), mat=mat_dark_metal)

# 3 Vertical Cylindrical Smokestacks with Hazard Tips
stack_x_coords = [-1.8, 0.0, 1.8]
stack_y = -5.0

for idx, sx in enumerate(stack_x_coords):
    s_name = f"Smokestack_{idx+1}"
    # Main vertical stack cylinder (height 6.5m, extending up to Z = 7.5)
    stack_main = create_cylinder(f"{s_name}_Main", radius=0.52, depth=5.5, location=(sx, stack_y, 4.25), mat=mat_dark_metal)
    
    # Polished reinforcement rings along stack
    create_cylinder(f"{s_name}_Ring1", radius=0.55, depth=0.12, location=(sx, stack_y, 2.5), mat=mat_pipes)
    create_cylinder(f"{s_name}_Ring2", radius=0.55, depth=0.12, location=(sx, stack_y, 4.5), mat=mat_pipes)
    
    # Top Smokestack Tip with Hazard Warning Rings (#FFC107 & #1A1A1A)
    tip_yellow = create_cylinder(f"{s_name}_HazardTip_Yellow", radius=0.54, depth=0.8, location=(sx, stack_y, 6.8), mat=mat_hazard_yellow)
    tip_black_stripe1 = create_cylinder(f"{s_name}_HazardStrip_1", radius=0.55, depth=0.2, location=(sx, stack_y, 6.6), mat=mat_hazard_black)
    tip_black_stripe2 = create_cylinder(f"{s_name}_HazardStrip_2", radius=0.55, depth=0.2, location=(sx, stack_y, 7.0), mat=mat_hazard_black)
    
    # Stack exhaust mouth cap & heat glow
    create_cylinder(f"{s_name}_ExhaustMouth", radius=0.44, depth=0.15, location=(sx, stack_y, 7.22), mat=mat_thruster_amber)

# Connecting gas intake manifolds from spheres into refinery stacks
for sx in stack_x_coords:
    create_cylinder(f"Refinery_FeederPipe_{sx}", radius=0.14, depth=2.8, location=(sx, -3.2, 1.9), rotation=(math.radians(45), 0, 0), mat=mat_pipes)

# 4 Rear Thrusters in 2x2 Grid (Yellow/Amber Glow #FFE58F, Strength 12.0)
thruster_2x2_coords = [
    (-2.1, -0.4),  # Lower left
    ( 2.1, -0.4),  # Lower right
    (-2.1,  1.5),  # Upper left
    ( 2.1,  1.5)   # Upper right
]

for idx, (tx, tz) in enumerate(thruster_2x2_coords):
    t_name = f"Rear_Thruster_{idx+1}"
    # Thruster mounting block
    create_cube(f"{t_name}_Mount", size=1.0, scale=(1.2, 0.8, 1.2), location=(tx, -6.8, tz), mat=mat_dark_metal)
    
    # Engine outer bell nozzle (dark metal, extending backward -Y)
    nozzle_bell = create_cone(f"{t_name}_NozzleBell", radius1=0.95, radius2=0.70, depth=1.6, location=(tx, -7.8, tz), rotation=(math.radians(-90), 0, 0), mat=mat_dark_metal)
    
    # Outer gimbal ring
    gimbal = create_cylinder(f"{t_name}_GimbalRing", radius=0.98, depth=0.18, location=(tx, -7.3, tz), rotation=(math.radians(90), 0, 0), mat=mat_chassis)
    
    # Inner Thruster Flame Emission Cone (Yellow/Amber #FFE58F, Strength 12.0)
    flame_glow = create_cone(f"{t_name}_FlameGlow", radius1=0.72, radius2=0.05, depth=1.8, location=(tx, -8.6, tz), rotation=(math.radians(-90), 0, 0), mat=mat_thruster_amber)
    
    # Core nozzle emitter disk inside bell
    core_disk = create_cylinder(f"{t_name}_CoreDisk", radius=0.68, depth=0.10, location=(tx, -7.78, tz), rotation=(math.radians(90), 0, 0), mat=mat_thruster_amber)

# ==========================================
# 7. STUDIO LIGHTING & CAMERA SETUP
# ==========================================
print("Setting up Studio Lighting & Camera...")

cam_data = bpy.data.cameras.new("StudioCamera")
cam_data.lens = 45
cam_data.clip_start = 0.1
cam_data.clip_end = 1000.0

cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
main_coll.objects.link(cam_obj)
scene.camera = cam_obj

# Camera exact requirement: (18.0, -22.0, 14.0) pointing directly at (0.0, 0.0, 1.0)
cam_loc = mathutils.Vector((18.0, -22.0, 14.0))
target_loc = mathutils.Vector((0.0, 0.0, 1.0))
cam_obj.location = cam_loc
direction = target_loc - cam_loc
cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

# Studio Lighting Setup
# 1. Key Light (Warm Sun)
key_light_data = bpy.data.lights.new(name="KeySun", type='SUN')
key_light_data.energy = 6.5
key_light_data.color = (1.0, 0.96, 0.90)
key_light_obj = bpy.data.objects.new("KeySun", key_light_data)
key_light_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
main_coll.objects.link(key_light_obj)

# 2. Fill Area Light
fill_light_data = bpy.data.lights.new(name="FillLight", type='AREA')
fill_light_data.energy = 1200.0
fill_light_data.size = 22.0
fill_light_data.color = (0.7, 0.85, 1.0)
fill_light_obj = bpy.data.objects.new("FillLight", fill_light_data)
fill_light_obj.location = (-20.0, 15.0, 15.0)
dir_fill = target_loc - fill_light_obj.location
fill_light_obj.rotation_euler = dir_fill.to_track_quat('-Z', 'Y').to_euler()
main_coll.objects.link(fill_light_obj)

# 3. Rim Area Light (Golden Warm Rim for thrusters & refinery stacks)
rim_light_data = bpy.data.lights.new(name="RimLight", type='AREA')
rim_light_data.energy = 1600.0
rim_light_data.size = 18.0
rim_light_data.color = (1.0, 0.82, 0.50)
rim_light_obj = bpy.data.objects.new("RimLight", rim_light_data)
rim_light_obj.location = (18.0, -22.0, 8.0)
dir_rim = target_loc - rim_light_obj.location
rim_light_obj.rotation_euler = dir_rim.to_track_quat('-Z', 'Y').to_euler()
main_coll.objects.link(rim_light_obj)

# World background settings
world = bpy.data.worlds.new("StudioWorld")
scene.world = world
world.use_nodes = True
bg_node = world.node_tree.nodes.get("Background")
if bg_node:
    bg_node.inputs['Color'].default_value = (0.07, 0.09, 0.12, 1.0)
    bg_node.inputs['Strength'].default_value = 1.0

# Compositor Bloom setup
def setup_compositor(scene):
    group = bpy.data.node_groups.new('CompositorTree', type='CompositorNodeTree')
    scene.compositing_node_group = group
    nodes = group.nodes
    links = group.links

    rlayers = nodes.new('CompositorNodeRLayers')
    glare = nodes.new('CompositorNodeGlare')
    if 'Type' in glare.inputs:
        glare.inputs['Type'].default_value = 'Bloom'
    if 'Threshold' in glare.inputs:
        glare.inputs['Threshold'].default_value = 0.55
    if 'Strength' in glare.inputs:
        glare.inputs['Strength'].default_value = 1.4

    n_out = nodes.new('NodeGroupOutput')
    group.interface.new_socket(name='Image', in_out='OUTPUT', socket_type='NodeSocketColor')

    links.new(rlayers.outputs['Image'], glare.inputs['Image'])
    links.new(glare.outputs['Image'], n_out.inputs['Image'])

setup_compositor(scene)

# ==========================================
# 8. RENDER PREVIEW PNG & EXPORT GLB
# ==========================================
preview_path = r"E:\naves mmo\blender\cloud_gas_station_preview.png"
glb_path = r"E:\naves mmo\client\assets\cloud_gas_station.glb"

scene.render.engine = 'BLENDER_EEVEE'
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.resolution_percentage = 100
scene.render.filepath = preview_path
scene.render.image_settings.file_format = 'PNG'

print(f"Rendering studio preview image to: {preview_path}...")
bpy.ops.render.render(write_still=True)
print(f"Preview image rendered successfully: {preview_path}")

print(f"Exporting GLB model to: {glb_path}...")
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
