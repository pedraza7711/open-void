import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if not bpy.data.scenes:
        bpy.data.scenes.new("Scene")
    scene = bpy.data.scenes[0]
    bpy.context.window.scene = scene
    return scene

scene = reset_scene()

# Collection setup
collection = scene.collection

# --- MATERIALS SETUP ---
def create_materials():
    mats = {}
    
    # 1. Industrial Orange (#D96B27 -> sRGB 0.85, 0.42, 0.15)
    mat_orange = bpy.data.materials.new(name="Mat_Orange_Industrial")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.85, 0.42, 0.15, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.12
        bsdf.inputs['Roughness'].default_value = 0.35
        
        # Procedural noise for industrial surface wear
        noise = nodes.new('ShaderNodeTexNoise')
        noise.inputs['Scale'].default_value = 40.0
        bump = nodes.new('ShaderNodeBump')
        bump.inputs['Strength'].default_value = 0.02
        mat_orange.node_tree.links.new(noise.outputs['Factor'], bump.inputs['Height'])
        mat_orange.node_tree.links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    mats['orange'] = mat_orange

    # 2. Graphite Steel (#2B343D -> sRGB 0.17, 0.20, 0.24)
    mat_steel = bpy.data.materials.new(name="Mat_Graphite_Steel")
    mat_steel.use_nodes = True
    nodes = mat_steel.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.17, 0.20, 0.24, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.85
        bsdf.inputs['Roughness'].default_value = 0.25
    mats['steel'] = mat_steel

    # 3. Hazard Stripes (#E6B800 / #1A1A1A)
    mat_hazard = bpy.data.materials.new(name="Mat_Hazard_Stripes")
    mat_hazard.use_nodes = True
    nodes = mat_hazard.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        tex_coord = nodes.new('ShaderNodeTexCoord')
        mapping = nodes.new('ShaderNodeMapping')
        mapping.inputs['Rotation'].default_value = (0.0, 0.0, math.radians(45.0))
        mapping.inputs['Scale'].default_value = (8.0, 8.0, 8.0)
        
        math_mod = nodes.new('ShaderNodeMath')
        math_mod.operation = 'MODULO'
        math_mod.inputs[1].default_value = 1.0
        
        color_ramp = nodes.new('ShaderNodeValToRGB')
        color_ramp.color_ramp.interpolation = 'CONSTANT'
        color_ramp.color_ramp.elements[0].position = 0.0
        color_ramp.color_ramp.elements[0].color = (0.9, 0.72, 0.0, 1.0)
        color_ramp.color_ramp.elements[1].position = 0.5
        color_ramp.color_ramp.elements[1].color = (0.1, 0.1, 0.1, 1.0)
        
        links = mat_hazard.node_tree.links
        links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
        links.new(mapping.outputs['Vector'], math_mod.inputs[0])
        links.new(math_mod.outputs['Value'], color_ramp.inputs['Fac'])
        links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
        bsdf.inputs['Metallic'].default_value = 0.15
        bsdf.inputs['Roughness'].default_value = 0.4
    mats['hazard'] = mat_hazard

    # 4. Yellow Emissive Spotlights (#FFF099, Strength 18.0)
    mat_yellow = bpy.data.materials.new(name="Mat_Spotlight_Yellow")
    mat_yellow.use_nodes = True
    nodes = mat_yellow.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (1.0, 0.94, 0.6, 1.0)
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = (1.0, 0.94, 0.6, 1.0)
            bsdf.inputs['Emission Strength'].default_value = 18.0
    mats['yellow'] = mat_yellow

    # 5. Cyan Marine Beacons (#00F0D0, Strength 12.0)
    mat_cyan = bpy.data.materials.new(name="Mat_Cyan_Beacon")
    mat_cyan.use_nodes = True
    nodes = mat_cyan.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.0, 0.94, 0.82, 1.0)
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = (0.0, 0.94, 0.82, 1.0)
            bsdf.inputs['Emission Strength'].default_value = 12.0
    mats['cyan'] = mat_cyan

    # 6. Refractive Dome Glass
    mat_glass = bpy.data.materials.new(name="Mat_Refractive_Glass")
    mat_glass.use_nodes = True
    nodes = mat_glass.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.85, 0.95, 1.0, 1.0)
        bsdf.inputs['Roughness'].default_value = 0.04
        bsdf.inputs['IOR'].default_value = 1.45
        if 'Transmission Weight' in bsdf.inputs:
            bsdf.inputs['Transmission Weight'].default_value = 1.0
        elif 'Transmission' in bsdf.inputs:
            bsdf.inputs['Transmission'].default_value = 1.0
    mats['glass'] = mat_glass

    # 7. Warm Interior Emission (#FFB366, Strength 15.0)
    mat_warm = bpy.data.materials.new(name="Mat_Warm_Interior")
    mat_warm.use_nodes = True
    nodes = mat_warm.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (1.0, 0.7, 0.4, 1.0)
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = (1.0, 0.7, 0.4, 1.0)
            bsdf.inputs['Emission Strength'].default_value = 15.0
    mats['warm'] = mat_warm

    # 8. Dark Underbelly Steel
    mat_dark = bpy.data.materials.new(name="Mat_Dark_Steel")
    mat_dark.use_nodes = True
    nodes = mat_dark.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.08, 0.1, 0.12, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.9
        bsdf.inputs['Roughness'].default_value = 0.3
    mats['dark'] = mat_dark

    # 9. Chrome / Silver Accents
    mat_chrome = bpy.data.materials.new(name="Mat_Chrome_Accent")
    mat_chrome.use_nodes = True
    nodes = mat_chrome.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = (0.95, 0.95, 0.98, 1.0)
        bsdf.inputs['Metallic'].default_value = 0.95
        bsdf.inputs['Roughness'].default_value = 0.15
    mats['chrome'] = mat_chrome

    return mats

mats = create_materials()

# Helper modifier application
def add_bevel(obj, width=0.035, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30.0)

def set_smooth(obj):
    if hasattr(obj.data, "polygons"):
        for p in obj.data.polygons:
            p.use_smooth = True

# Primitive Builders
def create_cube(name, size, location=(0,0,0), scale=(1,1,1), rotation=(0,0,0), material=None):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=size)
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = location
    obj.scale = scale
    obj.rotation_euler = rotation
    if material:
        obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj

def create_cylinder(name, radius, depth, location=(0,0,0), rotation=(0,0,0), segments=32, material=None):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=segments, radius1=radius, radius2=radius, depth=depth)
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = location
    obj.rotation_euler = rotation
    if material:
        obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj

def create_uv_sphere(name, radius, location=(0,0,0), segments=32, rings=16, material=None):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segments, v_segments=rings, radius=radius)
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = location
    if material:
        obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj

# ----------------------------------------------------
# 1. CHASSIS & MAIN BODY
# ----------------------------------------------------
def build_chassis():
    # Main Hull Base (Upper Shell - Orange)
    hull_main = create_cube("Hull_Main_Upper", 1.0, location=(0.0, 0.0, 1.8), scale=(2.4, 5.2, 1.4), material=mats['orange'])
    add_bevel(hull_main, width=0.04)

    # Lower Underbelly (Dark Steel Keel)
    hull_belly = create_cube("Hull_Main_Belly", 1.0, location=(0.0, 0.0, 0.85), scale=(2.2, 5.0, 0.6), material=mats['dark'])
    add_bevel(hull_belly, width=0.03)

    # Side Armor Plates & Structural Ribs (Graphite Steel)
    for side in [-1, 1]:
        # Heavy Frame Rails along the side
        rail_top = create_cube(f"Frame_Rail_Top_{side}", 1.0, location=(side * 1.22, 0.0, 2.2), scale=(0.15, 5.2, 0.2), material=mats['steel'])
        rail_bot = create_cube(f"Frame_Rail_Bot_{side}", 1.0, location=(side * 1.22, 0.0, 0.8), scale=(0.15, 5.2, 0.2), material=mats['steel'])
        
        # Vertical Structural Ribs (5 along length)
        for i in range(5):
            y_pos = -2.2 + i * 1.1
            rib = create_cube(f"Frame_Rib_{side}_{i}", 1.0, location=(side * 1.22, y_pos, 1.5), scale=(0.18, 0.15, 1.3), material=mats['steel'])
            add_bevel(rib, width=0.02)
            
            # Heavy Bolted End Caps
            cap_top = create_cylinder(f"Rib_Bolt_Top_{side}_{i}", 0.06, 0.08, location=(side * 1.3, y_pos, 2.25), rotation=(0, math.radians(90), 0), material=mats['chrome'])
            cap_bot = create_cylinder(f"Rib_Bolt_Bot_{side}_{i}", 0.06, 0.08, location=(side * 1.3, y_pos, 0.75), rotation=(0, math.radians(90), 0), material=mats['chrome'])

    # Top Deck Hatch Panels & Ventilation Housings
    deck_hatch_1 = create_cube("Deck_Hatch_1", 1.0, location=(0.0, -1.2, 2.53), scale=(1.2, 1.4, 0.08), material=mats['steel'])
    deck_hatch_2 = create_cube("Deck_Hatch_2", 1.0, location=(0.0, 0.8, 2.53), scale=(1.2, 1.4, 0.08), material=mats['steel'])
    add_bevel(deck_hatch_1, width=0.02)
    add_bevel(deck_hatch_2, width=0.02)

    # Top Center Lift Hooks / Heavy Tow Loops
    for y_hook in [-1.5, 0.5, 1.5]:
        hook = create_cylinder(f"Tow_Hook_{y_hook}", 0.12, 0.1, location=(0.0, y_hook, 2.62), rotation=(0, 0, 0), material=mats['chrome'])

build_chassis()

# ----------------------------------------------------
# 2. FRONT COCKPIT & SPOTLIGHT MATRIX
# ----------------------------------------------------
def build_cockpit_and_spotlights():
    # Sloped Cockpit Nose Block (Industrial Orange)
    cockpit_base = create_cube("Cockpit_Nose", 1.0, location=(0.0, -3.1, 1.55), scale=(2.1, 1.4, 1.3), rotation=(math.radians(18.0), 0, 0), material=mats['orange'])
    add_bevel(cockpit_base, width=0.04)

    # Glass Windshield Pane (Upper Nose)
    windshield = create_cube("Cockpit_Windshield", 1.0, location=(0.0, -3.2, 1.95), scale=(1.8, 0.8, 0.45), rotation=(math.radians(25.0), 0, 0), material=mats['glass'])

    # Front Spotlight Array Housing (Recessed Graphite Steel Plate below windshield)
    housing = create_cube("Spotlight_Housing_Plate", 1.0, location=(0.0, -3.72, 1.25), scale=(1.7, 0.15, 0.85), material=mats['steel'])
    add_bevel(housing, width=0.02)

    # 4 Spotlights in 2x2 Matrix
    spot_offsets = [
        (-0.5, 1.45),
        ( 0.5, 1.45),
        (-0.5, 1.05),
        ( 0.5, 1.05)
    ]
    
    for idx, (x_off, z_off) in enumerate(spot_offsets):
        # Spotlight Bezel Ring
        bezel = create_cylinder(f"Spotlight_Bezel_{idx}", 0.22, 0.18, location=(x_off, -3.8, z_off), rotation=(math.radians(90.0), 0, 0), material=mats['steel'])
        # Yellow Emissive Lens
        lens = create_cylinder(f"Spotlight_Lens_{idx}", 0.18, 0.06, location=(x_off, -3.88, z_off), rotation=(math.radians(90.0), 0, 0), material=mats['yellow'])
        
        # Real Point Light for studio lighting effect
        light_data = bpy.data.lights.new(name=f"Spotlight_Lamp_{idx}", type='POINT')
        light_data.color = (1.0, 0.94, 0.6)
        light_data.energy = 250.0
        light_data.shadow_soft_size = 0.2
        light_obj = bpy.data.objects.new(name=f"Spotlight_Lamp_{idx}", object_data=light_data)
        light_obj.location = (x_off, -4.1, z_off)
        collection.objects.link(light_obj)

    # Bumper Guard Rail (Front Bottom)
    bumper = create_cube("Front_Bumper_Guard", 1.0, location=(0.0, -3.7, 0.55), scale=(2.3, 0.3, 0.25), material=mats['dark'])
    add_bevel(bumper, width=0.03)

build_cockpit_and_spotlights()

# ----------------------------------------------------
# 3. PORT TOOL ARM (3-Finger Mechanical Claw)
# ----------------------------------------------------
def build_port_claw_arm():
    # Mount base on Port side (-X = -1.4, Y = -2.5, Z = 1.0)
    mount = create_cube("Claw_Arm_Mount", 1.0, location=(-1.4, -2.5, 1.0), scale=(0.3, 0.5, 0.4), material=mats['steel'])
    
    # Shoulder Joint Turret
    shoulder = create_cylinder("Claw_Arm_Shoulder", 0.22, 0.35, location=(-1.6, -2.7, 1.0), rotation=(0, math.radians(90.0), 0), material=mats['orange'])
    
    # Upper Arm Segment (Graphite Steel with Orange Plate)
    upper_arm = create_cube("Claw_Upper_Arm", 1.0, location=(-1.7, -3.1, 0.9), scale=(0.2, 0.8, 0.22), rotation=(math.radians(-15.0), 0, 0), material=mats['steel'])
    add_bevel(upper_arm, width=0.02)
    
    # Upper Hydraulic Piston
    piston_cyl = create_cylinder("Claw_Piston_Cyl", 0.07, 0.5, location=(-1.5, -2.9, 1.15), rotation=(math.radians(75.0), 0, 0), material=mats['steel'])
    piston_rod = create_cylinder("Claw_Piston_Rod", 0.04, 0.45, location=(-1.5, -3.1, 1.1), rotation=(math.radians(75.0), 0, 0), material=mats['chrome'])
    
    # Elbow Joint
    elbow = create_cylinder("Claw_Elbow", 0.16, 0.25, location=(-1.7, -3.5, 0.8), rotation=(0, math.radians(90.0), 0), material=mats['orange'])
    
    # Forearm Segment extending forward
    forearm = create_cube("Claw_Forearm", 1.0, location=(-1.7, -3.9, 0.75), scale=(0.18, 0.7, 0.18), material=mats['steel'])
    
    # Wrist Hub
    wrist = create_cylinder("Claw_Wrist_Hub", 0.24, 0.15, location=(-1.7, -4.3, 0.75), rotation=(math.radians(90.0), 0, 0), material=mats['steel'])
    
    # 3 Curved Mechanical Gripper Fingers
    for f_idx in range(3):
        angle = f_idx * (2.0 * math.pi / 3.0)
        fx = -1.7 + 0.18 * math.cos(angle)
        fz = 0.75 + 0.18 * math.sin(angle)
        
        # Base Finger Segment
        f_base = create_cube(f"Claw_Finger_Base_{f_idx}", 1.0, location=(fx, -4.45, fz), scale=(0.06, 0.25, 0.06), rotation=(0, 0, angle), material=mats['steel'])
        # Curved Tip Finger
        f_tip = create_cube(f"Claw_Finger_Tip_{f_idx}", 1.0, location=(fx, -4.65, fz), scale=(0.04, 0.2, 0.04), rotation=(math.radians(-25.0), 0, angle), material=mats['orange'])

build_port_claw_arm()

# ----------------------------------------------------
# 4. STARBOARD DRILL ARM (Spiral Auger Drill)
# ----------------------------------------------------
def build_starboard_drill_arm():
    # Heavy Mount on Starboard side (+X = +1.4, Y = -2.5, Z = 1.0)
    mount = create_cube("Drill_Arm_Mount", 1.0, location=(1.4, -2.5, 1.0), scale=(0.3, 0.5, 0.4), material=mats['steel'])
    
    # Dual Support Arms
    arm1 = create_cube("Drill_Support_Arm_Top", 1.0, location=(1.65, -3.0, 1.1), scale=(0.18, 0.9, 0.14), rotation=(math.radians(-10.0), 0, 0), material=mats['steel'])
    arm2 = create_cube("Drill_Support_Arm_Bot", 1.0, location=(1.65, -3.0, 0.8), scale=(0.18, 0.9, 0.14), rotation=(math.radians(-10.0), 0, 0), material=mats['steel'])
    
    # Rotary Drill Motor Housing (Cylindrical Motor with Cooling Fins & Hazard Stripes)
    motor = create_cylinder("Drill_Motor_Housing", 0.35, 0.8, location=(1.65, -3.6, 0.95), rotation=(math.radians(90.0), 0, 0), material=mats['hazard'])
    add_bevel(motor, width=0.03)
    
    # Motor Rear End Cap & Hydraulic Lines
    motor_cap = create_cylinder("Drill_Motor_Cap", 0.38, 0.12, location=(1.65, -3.15, 0.95), rotation=(math.radians(90.0), 0, 0), material=mats['dark'])
    
    # Build Helical Spiral Auger Drill Mesh using bmesh
    mesh = bpy.data.meshes.new("Spiral_Drill_Mesh")
    obj = bpy.data.objects.new("Spiral_Auger_Drill", mesh)
    
    bm = bmesh.new()
    steps = 100
    turns = 4.0
    length = 1.5
    radius = 0.32
    shaft_radius = 0.16
    
    # Generate helix vertices
    vert_ring = []
    for i in range(steps + 1):
        t = i / steps
        y = -t * length
        angle = t * turns * 2.0 * math.pi
        
        # Taper drill tip at front end (last 18%)
        taper = 1.0 - max(0.0, (t - 0.82) / 0.18)
        r_curr = radius * taper
        s_curr = shaft_radius * taper
        
        v_inner = bm.verts.new((s_curr * math.cos(angle), y, s_curr * math.sin(angle)))
        v_outer = bm.verts.new((r_curr * math.cos(angle), y, r_curr * math.sin(angle)))
        v_center = bm.verts.new((0.0, y, 0.0))
        vert_ring.append((v_inner, v_outer, v_center))
        
    for i in range(steps):
        v_in0, v_out0, v_c0 = vert_ring[i]
        v_in1, v_out1, v_c1 = vert_ring[i+1]
        
        # Blade face
        bm.faces.new((v_in0, v_out0, v_out1, v_in1))
        # Core shaft face
        bm.faces.new((v_in0, v_in1, v_c1, v_c0))
        
    bm.to_mesh(mesh)
    bm.free()
    
    obj.location = (1.65, -4.0, 0.95)
    obj.data.materials.append(mats['steel'])
    collection.objects.link(obj)
    
    # Diamond Cutter Tip (Sharp Cone at front end Y = -5.55)
    tip = create_cylinder("Drill_Diamond_Tip", 0.16, 0.35, location=(1.65, -5.6, 0.95), rotation=(math.radians(-90.0), 0, 0), material=mats['chrome'])

build_starboard_drill_arm()

# ----------------------------------------------------
# 5. 6 ARTICULATED HYDRAULIC LEGS & FLAT FEET (ZAPATAS)
# ----------------------------------------------------
def build_legs():
    # 3 Legs per side: Front (Y = -1.8), Mid (Y = 0.0), Rear (Y = +1.8)
    leg_y_positions = [-1.8, 0.0, 1.8]
    
    for side in [-1, 1]:  # -1 = Port, 1 = Starboard
        for leg_i, y_pos in enumerate(leg_y_positions):
            prefix = f"Leg_{'Port' if side==-1 else 'Stbd'}_{leg_i}"
            
            # Segment 1: Hip Mount Swivel Bracket (attached to lower belly)
            hip_mount = create_cube(f"{prefix}_HipMount", 1.0, location=(side * 1.25, y_pos, 0.95), scale=(0.35, 0.45, 0.35), material=mats['steel'])
            add_bevel(hip_mount, width=0.02)
            
            # Segment 1 Coxa Joint Swivel Pin
            coxa_pin = create_cylinder(f"{prefix}_CoxaPin", 0.15, 0.4, location=(side * 1.45, y_pos, 0.95), rotation=(0, math.radians(90.0), 0), material=mats['orange'])
            
            # Segment 2: Upper Leg / Thigh (Extending outward and slightly up/down)
            # Thigh starts at (side * 1.5, y_pos, 0.95) and ends at Knee (side * 2.3, y_pos, 1.35)
            knee_x = side * 2.35
            knee_z = 1.35
            
            thigh = create_cube(f"{prefix}_Thigh", 1.0, location=(side * 1.9, y_pos, 1.15), scale=(0.85, 0.22, 0.22), rotation=(0, side * math.radians(-25.0), 0), material=mats['steel'])
            add_bevel(thigh, width=0.03)
            
            # Primary Hydraulic Cylinder (Between Hip & Thigh)
            p_cyl = create_cylinder(f"{prefix}_HydPistonCyl", 0.07, 0.65, location=(side * 1.7, y_pos + 0.12, 1.1), rotation=(0, side * math.radians(-25.0), 0), material=mats['steel'])
            p_rod = create_cylinder(f"{prefix}_HydPistonRod", 0.04, 0.6, location=(side * 2.0, y_pos + 0.12, 1.2), rotation=(0, side * math.radians(-25.0), 0), material=mats['chrome'])
            
            # Knee Joint Assembly (Hinge Cylinder + Cyan Status Indicator)
            knee = create_cylinder(f"{prefix}_KneeJoint", 0.2, 0.32, location=(knee_x, y_pos, knee_z), rotation=(math.radians(90.0), 0, 0), material=mats['orange'])
            knee_light = create_cylinder(f"{prefix}_KneeBeacon", 0.08, 0.34, location=(knee_x, y_pos, knee_z), rotation=(math.radians(90.0), 0, 0), material=mats['cyan'])
            
            # Segment 3: Lower Leg / Shin (Extending from Knee down to Ankle at Z = -0.7m)
            # Ankle position: (side * 2.7, y_pos, -0.7)
            shin = create_cube(f"{prefix}_Shin", 1.0, location=(side * 2.52, y_pos, 0.3), scale=(0.3, 0.2, 2.0), rotation=(0, side * math.radians(12.0), 0), material=mats['steel'])
            add_bevel(shin, width=0.03)
            
            # Secondary Shin Hydraulic Strut
            s_cyl = create_cylinder(f"{prefix}_ShinStrutCyl", 0.06, 0.7, location=(side * 2.4, y_pos - 0.1, 0.5), rotation=(0, side * math.radians(12.0), 0), material=mats['steel'])
            s_rod = create_cylinder(f"{prefix}_ShinStrutRod", 0.035, 0.65, location=(side * 2.55, y_pos - 0.1, 0.0), rotation=(0, side * math.radians(12.0), 0), material=mats['chrome'])
            
            # Ankle Ball Joint
            ankle = create_uv_sphere(f"{prefix}_AnkleBall", 0.16, location=(side * 2.7, y_pos, -0.7), material=mats['steel'])
            
            # FLAT FOOTPAD (Zapata Plana) resting on Ground at Z = -0.85m
            # Size: 0.7m wide (X), 0.9m long (Y), 0.14m thick (Z)
            foot = create_cube(f"{prefix}_ZapataPad", 1.0, location=(side * 2.7, y_pos, -0.78), scale=(0.7, 0.9, 0.14), material=mats['dark'])
            add_bevel(foot, width=0.02)
            
            # Foot Top Plate / Stabilizer Bracket (Industrial Orange)
            foot_top = create_cube(f"{prefix}_ZapataTopPlate", 1.0, location=(side * 2.7, y_pos, -0.68), scale=(0.55, 0.7, 0.06), material=mats['orange'])
            
            # Ground Anchor Corner Spikes (4 per foot)
            for dx in [-0.28, 0.28]:
                for dy in [-0.38, 0.38]:
                    spike = create_cylinder(f"{prefix}_Spike_{dx}_{dy}", 0.04, 0.12, location=(side * 2.7 + dx, y_pos + dy, -0.87), material=mats['chrome'])

build_legs()

# ----------------------------------------------------
# 6. SIDE BALLAST PODS & HAZARD STRIPES
# ----------------------------------------------------
def build_ballast_pods():
    for side in [-1, 1]:  # -1 = Port, 1 = Starboard
        prefix = f"Ballast_Pod_{'Port' if side==-1 else 'Stbd'}"
        
        # Main Ballast Tank Cylindrical Body
        pod_body = create_cylinder(f"{prefix}_MainTank", 0.42, 3.2, location=(side * 1.85, 0.0, 1.45), rotation=(math.radians(90.0), 0, 0), material=mats['orange'])
        add_bevel(pod_body, width=0.03)
        
        # Center Hazard Warning Band
        pod_hazard = create_cylinder(f"{prefix}_HazardBand", 0.43, 1.2, location=(side * 1.85, 0.0, 1.45), rotation=(math.radians(90.0), 0, 0), material=mats['hazard'])
        
        # Front Hydrodynamic Intake Grille
        intake_rim = create_cylinder(f"{prefix}_IntakeRim", 0.44, 0.15, location=(side * 1.85, -1.65, 1.45), rotation=(math.radians(90.0), 0, 0), material=mats['steel'])
        intake_mesh = create_cylinder(f"{prefix}_IntakeMesh", 0.38, 0.05, location=(side * 1.85, -1.72, 1.45), rotation=(math.radians(90.0), 0, 0), material=mats['dark'])
        
        # Rear Thruster Exhaust Nozzle
        nozzle = create_cylinder(f"{prefix}_ThrusterNozzle", 0.38, 0.25, location=(side * 1.85, 1.7, 1.45), rotation=(math.radians(90.0), 0, 0), material=mats['dark'])
        
        # External Hydrodynamic Conduit Pipes (Steel Pipes connecting pod to main hull)
        pipe_top = create_cylinder(f"{prefix}_PipeTop", 0.07, 3.4, location=(side * 1.5, 0.0, 1.85), rotation=(math.radians(90.0), 0, 0), material=mats['steel'])
        pipe_bot = create_cylinder(f"{prefix}_PipeBot", 0.07, 3.4, location=(side * 1.5, 0.0, 1.05), rotation=(math.radians(90.0), 0, 0), material=mats['steel'])
        
        # Mounting Clamps (3 along the pod)
        for y_c in [-1.1, 0.0, 1.1]:
            clamp = create_cube(f"{prefix}_Clamp_{y_c}", 1.0, location=(side * 1.65, y_c, 1.45), scale=(0.45, 0.14, 0.95), material=mats['steel'])
            add_bevel(clamp, width=0.02)

build_ballast_pods()

# ----------------------------------------------------
# 7. REAR POPA: REFRACTIVE GLASS DOME & DOCKING HATCH
# ----------------------------------------------------
def build_rear_popa():
    # Popa Wall Plate (Y = +2.6, Graphite Steel)
    popa_wall = create_cube("Popa_Back_Wall", 1.0, location=(0.0, 2.65, 1.65), scale=(2.2, 0.15, 1.7), material=mats['steel'])
    add_bevel(popa_wall, width=0.03)

    # A. Upper Section: Hemispherical Refractive Glass Observation Dome
    dome_center = (0.0, 2.7, 2.1)
    
    # Inner Warm Interior Light Core (Simulating illuminated interior manned station)
    interior_core = create_uv_sphere("Dome_Interior_Core", 0.5, location=dome_center, material=mats['warm'])
    
    # Real Warm Point Light inside dome
    dome_light_data = bpy.data.lights.new(name="Dome_Interior_Lamp", type='POINT')
    dome_light_data.color = (1.0, 0.7, 0.4)
    dome_light_data.energy = 180.0
    dome_light_obj = bpy.data.objects.new(name="Dome_Interior_Lamp", object_data=dome_light_data)
    dome_light_obj.location = dome_center
    collection.objects.link(dome_light_obj)

    # Hemispherical Glass Dome Outer Shell
    glass_dome = create_uv_sphere("Popa_Refractive_Glass_Dome", 0.75, location=dome_center, material=mats['glass'])

    # Protective Cage Grid Ribs over Dome (Graphite Steel Ribs)
    for r_idx in range(4):
        rot_z = r_idx * (math.pi / 4.0)
        rib = create_cylinder(f"Dome_Cage_Rib_{r_idx}", 0.77, 0.04, location=dome_center, rotation=(0, math.radians(90.0), rot_z), material=mats['steel'])

    # Dome Base Mounting Collar Ring
    dome_collar = create_cylinder("Dome_Mounting_Collar", 0.82, 0.15, location=(0.0, 2.65, 2.1), rotation=(math.radians(90.0), 0, 0), material=mats['orange'])
    add_bevel(dome_collar, width=0.02)

    # B. Lower Section: Square High-Pressure Airlock Docking Hatch Port
    hatch_center = (0.0, 2.72, 1.05)
    
    # Outer Docking Port Square Frame (Industrial Orange)
    dock_frame = create_cube("Docking_Port_Frame", 1.0, location=hatch_center, scale=(1.4, 0.2, 1.4), material=mats['orange'])
    add_bevel(dock_frame, width=0.04)

    # Inner Recessed Hatch Door (Graphite Steel with Seam Seal)
    dock_door = create_cube("Docking_Port_Door", 1.0, location=(0.0, 2.78, 1.05), scale=(1.15, 0.08, 1.15), material=mats['steel'])
    
    # Center Manual Locking Hand-Wheel Mechanism
    wheel_hub = create_cylinder("Docking_Wheel_Hub", 0.1, 0.1, location=(0.0, 2.84, 1.05), rotation=(math.radians(90.0), 0, 0), material=mats['chrome'])
    wheel_rim = create_cylinder("Docking_Wheel_Rim", 0.25, 0.04, location=(0.0, 2.87, 1.05), rotation=(math.radians(90.0), 0, 0), material=mats['chrome'])

    # Corner Status Marker Lights (Yellow Emissive)
    for dx in [-0.58, 0.58]:
        for dz in [-0.58, 0.58]:
            m_light = create_cylinder(f"Docking_Marker_{dx}_{dz}", 0.05, 0.06, location=(dx, 2.82, 1.05 + dz), rotation=(math.radians(90.0), 0, 0), material=mats['yellow'])

    # Curved Umbilical Conduits / Heavy Pipes from Docking Port wrapping into chassis
    for side in [-1, 1]:
        pipe1 = create_cylinder(f"Popa_Umbilical_{side}_1", 0.06, 1.2, location=(side * 0.95, 2.5, 1.05), rotation=(0, math.radians(90.0), 0), material=mats['steel'])
        pipe2 = create_cylinder(f"Popa_Umbilical_{side}_2", 0.06, 1.1, location=(side * 1.45, 2.0, 1.05), rotation=(math.radians(90.0), 0, 0), material=mats['steel'])

build_rear_popa()

# ----------------------------------------------------
# 8. CYAN MARINE BEACONS & AMBIENT LIGHTING
# ----------------------------------------------------
def build_beacons():
    beacon_locations = [
        (0.0, -1.0, 2.58),    # Spine Front Top
        (0.0, 0.8, 2.58),     # Spine Rear Top
        (-1.85, -1.6, 1.95),  # Left Pod Front Top
        (1.85, -1.6, 1.95),   # Right Pod Front Top
        (-1.85, 1.6, 1.95),   # Left Pod Rear Top
        (1.85, 1.6, 1.95),    # Right Pod Rear Top
        (-0.7, 2.75, 1.78),   # Popa Rear Left
        (0.7, 2.75, 1.78),    # Popa Rear Right
    ]
    
    for idx, loc in enumerate(beacon_locations):
        # Cyan Emissive Beacon Housing & Dome Lens
        base = create_cylinder(f"Cyan_Beacon_Base_{idx}", 0.09, 0.06, location=loc, material=mats['steel'])
        lens = create_uv_sphere(f"Cyan_Beacon_Lens_{idx}", 0.07, location=(loc[0], loc[1], loc[2] + 0.05), material=mats['cyan'])
        
        # Real Cyan Point Light for ambient glow
        c_light_data = bpy.data.lights.new(name=f"Cyan_Beacon_Lamp_{idx}", type='POINT')
        c_light_data.color = (0.0, 0.94, 0.82)
        c_light_data.energy = 80.0
        c_light_obj = bpy.data.objects.new(name=f"Cyan_Beacon_Lamp_{idx}", object_data=c_light_data)
        c_light_obj.location = (loc[0], loc[1], loc[2] + 0.1)
        collection.objects.link(c_light_obj)

build_beacons()

# ----------------------------------------------------
# 9. STUDIO ENVIRONMENT & LIGHTING SETUP
# ----------------------------------------------------
def setup_studio():
    # Studio Seabed Ground Plane at Z = -0.86m
    mesh_g = bpy.data.meshes.new("Ground_Mesh")
    obj_g = bpy.data.objects.new("Studio_Ground", mesh_g)
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=16, y_segments=16, size=40.0)
    bm.to_mesh(mesh_g)
    bm.free()
    obj_g.location = (0.0, 0.0, -0.86)
    obj_g.data.materials.append(mats['dark'])
    collection.objects.link(obj_g)

    # 1. Key Light (Top-Front-Right Warm White Studio Light)
    key_data = bpy.data.lights.new(name="Key_Light", type='AREA')
    key_data.color = (1.0, 0.95, 0.88)
    key_data.energy = 4500.0
    key_data.size = 8.0
    key_obj = bpy.data.objects.new(name="Key_Light", object_data=key_data)
    key_obj.location = (15.0, -18.0, 16.0)
    key_obj.rotation_euler = (math.radians(48.0), 0, math.radians(38.0))
    collection.objects.link(key_obj)

    # 2. Fill Light (Deep Cyan Marine Ambient Light from Left)
    fill_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_data.color = (0.05, 0.6, 0.8)
    fill_data.energy = 2200.0
    fill_data.size = 12.0
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    fill_obj.location = (-16.0, -14.0, 10.0)
    fill_obj.rotation_euler = (math.radians(55.0), 0, math.radians(-45.0))
    collection.objects.link(fill_obj)

    # 3. Rim Light (Backlight from Popa to highlight silhouettes)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_data.color = (0.8, 0.92, 1.0)
    rim_data.energy = 3200.0
    rim_data.size = 6.0
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = (0.0, 18.0, 12.0)
    rim_obj.rotation_euler = (math.radians(-40.0), 0, math.radians(180.0))
    collection.objects.link(rim_obj)

    # Camera at (18.0, -22.0, 14.0) pointing at (0.0, 0.0, 1.0)
    cam_data = bpy.data.cameras.new(name="Studio_Camera")
    cam_data.lens = 50.0
    cam_obj = bpy.data.objects.new(name="Studio_Camera", object_data=cam_data)
    cam_obj.location = (18.0, -22.0, 14.0)
    
    # Track To Constraint pointing at target (0,0,1)
    target_obj = bpy.data.objects.new("Cam_Target", None)
    target_obj.location = (0.0, 0.0, 1.0)
    collection.objects.link(target_obj)
    
    track = cam_obj.constraints.new(type='TRACK_TO')
    track.target = target_obj
    track.track_axis = 'TRACK_NEGATIVE_Z'
    track.up_axis = 'UP_Y'
    
    collection.objects.link(cam_obj)
    scene.camera = cam_obj

setup_studio()

# ----------------------------------------------------
# 10. RENDER PREVIEW & GLB EXPORT
# ----------------------------------------------------
def render_and_export():
    # Render Settings
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = r"E:\naves mmo\blender\underwater_station_character_preview.png"
    
    # Configure Render Engine (CYCLES or EEVEE Next for high quality studio render)
    if hasattr(bpy.types, "RenderSettings"):
        # Use Cycles for ultra clean studio lighting preview
        scene.render.engine = 'CYCLES'
        scene.cycles.samples = 128
        scene.cycles.use_adaptive_sampling = True
        if hasattr(scene.cycles, "use_denoising"):
            scene.cycles.use_denoising = True
    
    print("Rendering studio preview to E:\\naves mmo\\blender\\underwater_station_character_preview.png...")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    # GLB Export Path: E:\naves mmo\client\assets\underwater_station_character.glb
    glb_path = r"E:\naves mmo\client\assets\underwater_station_character.glb"
    print(f"Exporting GLB to {glb_path}...")
    
    # Deselect ground and lights for clean asset export, or export all model objects
    bpy.ops.object.select_all(action='DESELECT')
    for obj in collection.objects:
        if "Studio_Ground" not in obj.name and obj.type == 'MESH':
            obj.select_set(True)
            
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_materials='EXPORT',
        export_attributes=True
    )
    print("GLB export complete!")

render_and_export()
