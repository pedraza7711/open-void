import bpy
import math
import os

# ==============================================================================
# ASSET 51: SCI-FI LUNAR EXPLORATION BUGGY (AAA SPECIFICATION - 10/10 GEOMETRY)
# Master Model Generator - Fully Integrated, Zero Floating Elements
# ==============================================================================

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        scene.collection.children.link(coll)

def hex_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (r**2.2, g**2.2, b**2.2, 1.0)

def create_pbr_material(name, color, metallic=0.0, roughness=0.5, emission_color=None, emission_strength=0.0, transmission=0.0, ior=1.45):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (0, 0)
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = color
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = metallic
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = roughness
    if 'Transmission Weight' in bsdf.inputs:
        bsdf.inputs['Transmission Weight'].default_value = transmission
    elif 'Transmission' in bsdf.inputs:
        bsdf.inputs['Transmission'].default_value = transmission
    if 'IOR' in bsdf.inputs:
        bsdf.inputs['IOR'].default_value = ior
        
    if emission_color and emission_strength > 0:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength

    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (300, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def apply_hard_surface_modifiers(obj, bevel_width=0.025):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = bevel_width
    bev.segments = 3
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30.0)
    bev.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def add_point_light(name, location, color, energy, radius=0.3):
    l_data = bpy.data.lights.new(name=name, type='POINT')
    l_data.color = color[:3]
    l_data.energy = energy
    l_data.shadow_soft_size = radius
    l_obj = bpy.data.objects.new(name=name, object_data=l_data)
    l_obj.location = location
    bpy.context.collection.objects.link(l_obj)
    return l_obj

def build_single_wheel_mesh(location, is_right, wheel_name, materials):
    wx, wy, wz = location
    flip_sign = 1 if is_right else -1
    wheel_pieces = []
    
    # 1. Main Rubber Tire (Torus around X axis)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.70, minor_radius=0.30, location=(wx, wy, wz))
    tire = bpy.context.active_object
    tire.rotation_euler = (0, math.pi/2, 0)
    tire.data.materials.append(materials['rubber'])
    wheel_pieces.append(tire)
    
    # 2. 18 Paddle Lugs around tire
    for i in range(18):
        angle = (i / 18.0) * math.tau
        lx = wx
        ly = wy + 0.98 * math.cos(angle)
        lz = wz + 0.98 * math.sin(angle)
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, ly, lz))
        lug = bpy.context.active_object
        lug.scale = (0.60, 0.15, 0.09)
        lug.rotation_euler = (angle, 0, 0)
        lug.data.materials.append(materials['rubber'])
        wheel_pieces.append(lug)

    # 3. Bright Silver Rim Face
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.55, depth=0.35, location=(wx + flip_sign*0.18, wy, wz))
    rim = bpy.context.active_object
    rim.rotation_euler = (0, math.pi/2, 0)
    rim.data.materials.append(materials['rim_metal'])
    wheel_pieces.append(rim)

    # Shiny Chrome Outer Lip
    bpy.ops.mesh.primitive_torus_add(major_radius=0.56, minor_radius=0.04, location=(wx + flip_sign*0.35, wy, wz))
    lip = bpy.context.active_object
    lip.rotation_euler = (0, math.pi/2, 0)
    lip.data.materials.append(materials['chrome'])
    wheel_pieces.append(lip)

    # 5 Spokes
    for s in range(5):
        s_angle = (s / 5.0) * math.tau
        sp_y = wy + 0.28 * math.cos(s_angle)
        sp_z = wz + 0.28 * math.sin(s_angle)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx + flip_sign*0.36, sp_y, sp_z))
        spoke = bpy.context.active_object
        spoke.scale = (0.07, 0.12, 0.35)
        spoke.rotation_euler = (s_angle, 0, 0)
        spoke.data.materials.append(materials['chrome'])
        wheel_pieces.append(spoke)

    # 6 Lug Nuts
    for n in range(6):
        n_angle = (n / 6.0) * math.tau
        nx = wx + flip_sign*0.38
        ny = wy + 0.15 * math.cos(n_angle)
        nz = wz + 0.15 * math.sin(n_angle)
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.035, depth=0.08, location=(nx, ny, nz))
        nut = bpy.context.active_object
        nut.rotation_euler = (0, math.pi/2, 0)
        nut.data.materials.append(materials['chrome'])
        wheel_pieces.append(nut)

    # Center Hub Cap
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.10, depth=0.12, location=(wx + flip_sign*0.39, wy, wz))
    hubcap = bpy.context.active_object
    hubcap.rotation_euler = (0, math.pi/2, 0)
    hubcap.data.materials.append(materials['orange_panel'])
    wheel_pieces.append(hubcap)

    # JOIN ALL PIECES OF THIS WHEEL INTO A SINGLE SOLID MESH
    bpy.ops.object.select_all(action='DESELECT')
    for p in wheel_pieces:
        p.select_set(True)
    bpy.context.view_layer.objects.active = tire
    bpy.ops.object.join()
    
    wheel_mesh = bpy.context.active_object
    wheel_mesh.name = f"Wheel_{wheel_name}"
    
    # CRITICAL: Apply all rotation/scale so local axes align with World (X is pure axle axis)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Set wheel origin exactly at the wheel axle center (wx, wy, wz)
    saved_cursor = bpy.context.scene.cursor.location.copy()
    bpy.context.scene.cursor.location = (wx, wy, wz)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR', center='MEDIAN')
    bpy.context.scene.cursor.location = saved_cursor

    return wheel_mesh

def build_suspension(location, is_right, materials):
    wx, wy, wz = location
    flip_sign = 1 if is_right else -1
    cx = 1.0 * flip_sign
    
    # Upper A-Arm Wishbone
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=1.45, location=((wx + cx)/2.0, wy + 0.20, wz + 0.25))
    arm1 = bpy.context.active_object
    arm1.name = f"SuspArmUpper_{wx}_{wy}"
    arm1.rotation_euler = (math.radians(8), math.radians(90 * flip_sign), 0)
    arm1.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Lower A-Arm Wishbone
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.055, depth=1.45, location=((wx + cx)/2.0, wy - 0.10, wz - 0.20))
    arm2 = bpy.context.active_object
    arm2.name = f"SuspArmLower_{wx}_{wy}"
    arm2.rotation_euler = (0, math.radians(90 * flip_sign), 0)
    arm2.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Steering / Track Rod
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.035, depth=1.35, location=((wx + cx)/2.0, wy + 0.38, wz - 0.05))
    rod = bpy.context.active_object
    rod.name = f"TrackRod_{wx}_{wy}"
    rod.rotation_euler = (0, math.radians(90 * flip_sign), 0)
    rod.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Coilover Shock Shaft (Chrome)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=1.1, location=((wx*0.65 + cx*0.35), wy, wz + 0.15))
    shaft = bpy.context.active_object
    shaft.name = f"ShockShaft_{wx}_{wy}"
    shaft.rotation_euler = (0, math.radians(28 * flip_sign), 0)
    shaft.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Coil Spring Rings (Orange Coils)
    for sp in range(7):
        sp_z = wz - 0.22 + sp * 0.11
        bpy.ops.mesh.primitive_torus_add(major_radius=0.09, minor_radius=0.022, location=((wx*0.65 + cx*0.35), wy, sp_z))
        coil = bpy.context.active_object
        coil.name = f"ShockCoil_{wx}_{wy}_{sp}"
        coil.rotation_euler = (0, math.radians(28 * flip_sign), 0)
        coil.data.materials.append(materials['orange_panel'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

def build_fender(location, is_right, materials):
    wx, wy, wz = location
    flip_sign = 1 if is_right else -1
    
    # Solid Angular Fender Arch over wheel
    # 1. Top flat horizontal shield
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx - flip_sign*0.12, wy, wz + 1.05))
    ftop = bpy.context.active_object
    ftop.name = f"FenderTop_{wx}_{wy}"
    ftop.scale = (0.65, 1.45, 0.08)
    ftop.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(ftop, bevel_width=0.02)
    
    # 2. Front angled flare
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx - flip_sign*0.12, wy + 0.95, wz + 0.65))
    ffront = bpy.context.active_object
    ffront.name = f"FenderFront_{wx}_{wy}"
    ffront.scale = (0.65, 0.70, 0.08)
    ffront.rotation_euler = (math.radians(-42), 0, 0)
    ffront.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(ffront, bevel_width=0.02)

    # 3. Rear angled flare
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx - flip_sign*0.12, wy - 0.95, wz + 0.65))
    frear = bpy.context.active_object
    frear.name = f"FenderRear_{wx}_{wy}"
    frear.scale = (0.65, 0.70, 0.08)
    frear.rotation_euler = (math.radians(42), 0, 0)
    frear.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(frear, bevel_width=0.02)

    # 4. Fender Inboard Support Struts to Chassis
    for fy in [wy - 0.55, wy + 0.55]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.035, depth=0.75, location=(wx - flip_sign*0.48, fy, wz + 0.85))
        fstrut = bpy.context.active_object
        fstrut.name = f"FenderStrut_{wx}_{fy}"
        fstrut.rotation_euler = (0, math.radians(45 * flip_sign), 0)
        fstrut.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)


def main():
    print("Building 100% PERFECT AAA SPECIFICATION LUNAR BUGGY (10/10 GEOMETRY)...")
    reset_scene()
    
    # ----------------------------------------------------
    # Materials PBR Setup (Clean, High Contrast)
    # ----------------------------------------------------
    materials = {
        'body_titanium': create_pbr_material("Mat_BodyTitanium", hex_to_linear("#F8FAFC"), metallic=0.15, roughness=0.18),
        'chassis': create_pbr_material("Mat_ChassisTitanium", hex_to_linear("#23272D"), metallic=0.85, roughness=0.35),
        'rubber': create_pbr_material("Mat_RubberTire", hex_to_linear("#1A1C20"), metallic=0.0, roughness=0.85),
        'rim_metal': create_pbr_material("Mat_RimAlloy", hex_to_linear("#E2E8F0"), metallic=0.30, roughness=0.15),
        'chrome': create_pbr_material("Mat_Chrome", hex_to_linear("#FFFFFF"), metallic=0.99, roughness=0.03),
        'seat_orange': create_pbr_material("Mat_SeatOrange", hex_to_linear("#FF4400"), metallic=0.0, roughness=0.45),
        'orange_panel': create_pbr_material("Mat_OrangePanel", hex_to_linear("#FF5500"), metallic=0.25, roughness=0.25),
        'smoked_glass': create_pbr_material("Mat_SmokedGlass", (0.08, 0.12, 0.20, 0.35), roughness=0.02, transmission=0.92, ior=1.52),
        'led_white': create_pbr_material("Mat_LEDWhite", hex_to_linear("#00FFFF"), emission_color=hex_to_linear("#00FFFF"), emission_strength=40.0),
        'led_amber': create_pbr_material("Mat_LEDAmber", hex_to_linear("#FF8800"), emission_color=hex_to_linear("#FF8800"), emission_strength=30.0),
        'led_red': create_pbr_material("Mat_LEDRed", hex_to_linear("#FF1122"), emission_color=hex_to_linear("#FF1122"), emission_strength=30.0),
    }

    # ----------------------------------------------------
    # 1. Main Skid Plate, Sub-Frame & Side Rock Sliders
    # ----------------------------------------------------
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.45))
    skid = bpy.context.active_object
    skid.name = "SkidPlateMain"
    skid.scale = (2.1, 5.2, 0.45)
    skid.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(skid)

    # Lower Chamfer / Armor Belly pan
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.0, 0.20))
    belly = bpy.context.active_object
    belly.name = "BellyPan"
    belly.scale = (1.6, 4.6, 0.20)
    belly.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(belly)

    # Heavy Tubular Rock-Sliders / Nerf Bars along flanks (between front & rear wheels)
    for sx in [-1.15, 1.15]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.065, depth=2.4, location=(sx, 0.0, 0.45))
        slider = bpy.context.active_object
        slider.name = f"RockSlider_{sx}"
        slider.rotation_euler = (math.pi/2, 0, 0)
        slider.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Kick-out step tube
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=2.0, location=(sx * 1.12, 0.0, 0.45))
        step_bar = bpy.context.active_object
        step_bar.name = f"StepBar_{sx}"
        step_bar.rotation_euler = (math.pi/2, 0, 0)
        step_bar.data.materials.append(materials['orange_panel'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # 3 Connecting Outrigger Brackets per side
        for sy in [-0.85, 0.0, 0.85]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.04, depth=0.35, location=(sx * 0.95, sy, 0.45))
            bracket = bpy.context.active_object
            bracket.name = f"SliderOutrigger_{sx}_{sy}"
            bracket.rotation_euler = (0, math.pi/2, 0)
            bracket.data.materials.append(materials['chassis'])
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # ----------------------------------------------------
    # 2. Heavy Space-Frame Roll Cage
    # ----------------------------------------------------
    cage_nodes = [
        [(-1.05, -2.1, 0.70), (-1.05, -0.6, 1.95), (-1.05, 1.1, 1.95), (-1.05, 2.1, 0.70)],
        [(1.05, -2.1, 0.70), (1.05, -0.6, 1.95), (1.05, 1.1, 1.95), (1.05, 2.1, 0.70)]
    ]
    
    for rail in cage_nodes:
        for i in range(len(rail) - 1):
            p1, p2 = rail[i], rail[i+1]
            dx, dy, dz = p2[0]-p1[0], p2[1]-p1[1], p2[2]-p1[2]
            dist = math.sqrt(dx*dx + dy*dy + dz*dz)
            cx, cy, cz = (p1[0]+p2[0])/2, (p1[1]+p2[1])/2, (p1[2]+p2[2])/2
            pitch = math.atan2(dz, math.sqrt(dx*dx+dy*dy))
            yaw = math.atan2(dy, dx)
            
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.08, depth=dist, location=(cx, cy, cz))
            tube = bpy.context.active_object
            tube.rotation_euler = (math.pi/2 - pitch, 0, yaw + math.pi/2)
            tube.data.materials.append(materials['chassis'])
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Overhead Lateral Crossmembers & Gussets
    for y_pos in [-0.6, 0.4, 1.1]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.075, depth=2.1, location=(0, y_pos, 1.95))
        bar = bpy.context.active_object
        bar.rotation_euler = (0, math.pi/2, 0)
        bar.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Diagonal Windshield A-Pillar Braces
    for side_x in [-1.05, 1.05]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.05, depth=1.65, location=(side_x*0.75, 0.75, 1.25))
        diag = bpy.context.active_object
        diag.name = f"CageDiag_{side_x}"
        diag.rotation_euler = (math.radians(-48), math.radians(18 * (1 if side_x > 0 else -1)), 0)
        diag.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # ----------------------------------------------------
    # 3. Aggressive Faceted Front Stealth Nose & Winch
    # ----------------------------------------------------
    # Base hood foundation
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.75, 1.15))
    hood = bpy.context.active_object
    hood.name = "FrontHood"
    hood.scale = (2.15, 1.75, 0.55)
    hood.rotation_euler = (math.radians(-15), 0, 0)
    hood.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(hood)

    # Main sloped faceted nose plate
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 1.98, 1.10))
    nose_main = bpy.context.active_object
    nose_main.name = "NoseArmorMain"
    nose_main.scale = (1.85, 1.45, 0.28)
    nose_main.rotation_euler = (math.radians(-16), 0, 0)
    nose_main.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(nose_main)

    # Center V-crest power bulge plate
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.05, 1.22))
    bulge = bpy.context.active_object
    bulge.name = "NosePowerBulge"
    bulge.scale = (0.65, 1.20, 0.14)
    bulge.rotation_euler = (math.radians(-22), 0, 0)
    bulge.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(bulge)

    # Flush NACA cooling ducts on hood
    for nx in [-0.55, 0.55]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(nx, 2.12, 1.10))
        naca = bpy.context.active_object
        naca.name = f"NacaDuct_{nx}"
        naca.scale = (0.26, 0.58, 0.05)
        naca.rotation_euler = (math.radians(-14), math.radians(8 * (1 if nx > 0 else -1)), 0)
        naca.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Front Bumper Wedge
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.70, 0.62))
    bumper = bpy.context.active_object
    bumper.name = "FrontBumperWedge"
    bumper.scale = (1.7, 0.40, 0.30)
    bumper.rotation_euler = (math.radians(-18), 0, 0)
    bumper.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(bumper)

    # Heavy Expedition Winch in Bumper Center
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.14, depth=0.45, location=(0.0, 2.78, 0.62))
    winch_drum = bpy.context.active_object
    winch_drum.name = "WinchDrum"
    winch_drum.rotation_euler = (0, math.pi/2, 0)
    winch_drum.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Winch Fairlead Roller Housing & Hook
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.94, 0.62))
    fairlead = bpy.context.active_object
    fairlead.name = "WinchFairlead"
    fairlead.scale = (0.35, 0.06, 0.16)
    fairlead.data.materials.append(materials['orange_panel'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.07, minor_radius=0.02, location=(0.0, 3.02, 0.62))
    hook = bpy.context.active_object
    hook.name = "WinchHook"
    hook.rotation_euler = (math.pi/2, 0, 0)
    hook.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Lower Front Aluminum Skid Plate with Hex Cutouts
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.52, 0.28))
    skid_front = bpy.context.active_object
    skid_front.name = "SkidPlateFront"
    skid_front.scale = (1.5, 0.55, 0.08)
    skid_front.rotation_euler = (math.radians(-32), 0, 0)
    skid_front.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(skid_front)

    for hk in range(3):
        hx = -0.5 + hk * 0.5
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.09, depth=0.10, location=(hx, 2.58 - hk*0.03, 0.30))
        hexcut = bpy.context.active_object
        hexcut.name = f"SkidHexCut_{hk}"
        hexcut.rotation_euler = (math.radians(-30), 0, 0)
        hexcut.data.materials.append(materials['body_titanium'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Radiator Grille & Emissive Cyan Intercooler Fins
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 2.76, 0.40))
    grille = bpy.context.active_object
    grille.name = "RadiatorGrille"
    grille.scale = (1.1, 0.08, 0.24)
    grille.rotation_euler = (math.radians(-6), 0, 0)
    grille.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    for fk in range(7):
        fx = -0.42 + fk * 0.14
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(fx, 2.78, 0.40))
        fin = bpy.context.active_object
        fin.name = f"IntercoolerFin_{fk}"
        fin.scale = (0.02, 0.06, 0.20)
        fin.data.materials.append(materials['led_white'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Front Tow D-Rings
    for hx in [-0.95, 0.95]:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.09, minor_radius=0.025, location=(hx, 2.65, 0.48))
        ring = bpy.context.active_object
        ring.name = f"DRing_{hx}"
        ring.rotation_euler = (math.radians(90), 0, 0)
        ring.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Slim Multi-Cell LED Headlight Strips under Armored Brows
    for lx in [-0.75, 0.75]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, 2.68, 0.92))
        lid = bpy.context.active_object
        lid.name = f"HeadlightLid_{lx}"
        lid.scale = (0.42, 0.12, 0.08)
        lid.rotation_euler = (math.radians(-14), 0, math.radians(6 * (1 if lx > 0 else -1)))
        lid.data.materials.append(materials['body_titanium'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx, 2.70, 0.88))
        strip = bpy.context.active_object
        strip.name = f"LedStrip_{lx}"
        strip.scale = (0.36, 0.04, 0.05)
        strip.data.materials.append(materials['led_white'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        add_point_light(f"Light_Headlight_{lx}", (lx, 3.4, 0.88), hex_to_linear("#00FFFF"), 1200.0, 0.3)

    # Hydraulic Lines to Front Wheel Hubs
    for side_x in [-1, 1]:
        hx = side_x * 0.95
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.022, depth=0.75, location=(hx, 2.35, 0.60))
        hose = bpy.context.active_object
        hose.name = f"HydraulicLine_{side_x}"
        hose.rotation_euler = (0, math.radians(85 * side_x), math.radians(20))
        hose.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # ----------------------------------------------------
    # 4. Detailed Cockpit Interior (Dual Seats, Yoke, MFDs)
    # ----------------------------------------------------
    # Deflector Windshield
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.65, 1.50))
    glass = bpy.context.active_object
    glass.name = "Windshield"
    glass.scale = (1.95, 0.08, 0.82)
    glass.rotation_euler = (math.radians(-32), 0, 0)
    glass.data.materials.append(materials['smoked_glass'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Windshield Frame Surround
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.66, 1.90))
    wframe = bpy.context.active_object
    wframe.name = "WindshieldTopFrame"
    wframe.scale = (1.98, 0.08, 0.08)
    wframe.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Center Console Tunnel
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -0.15, 0.85))
    tunnel = bpy.context.active_object
    tunnel.name = "CenterConsoleTunnel"
    tunnel.scale = (0.35, 1.6, 0.35)
    tunnel.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Dual Cockpit Seats (Driver Left, Navigator Right)
    for seat_x in [-0.52, 0.52]:
        # Seat Bottom Cushion
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(seat_x, -0.25, 0.95))
        s_base = bpy.context.active_object
        s_base.name = f"SeatBase_{seat_x}"
        s_base.scale = (0.55, 0.65, 0.22)
        s_base.data.materials.append(materials['seat_orange'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Seat Backrest
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(seat_x, -0.58, 1.45))
        s_back = bpy.context.active_object
        s_back.name = f"SeatBack_{seat_x}"
        s_back.scale = (0.52, 0.18, 0.95)
        s_back.rotation_euler = (math.radians(16), 0, 0)
        s_back.data.materials.append(materials['seat_orange'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Headrest
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(seat_x, -0.72, 1.98))
        s_head = bpy.context.active_object
        s_head.name = f"SeatHeadrest_{seat_x}"
        s_head.scale = (0.32, 0.14, 0.24)
        s_head.rotation_euler = (math.radians(16), 0, 0)
        s_head.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # 5-Point Safety Harness Straps (Black with Chrome Buckles)
        for h_strap in [-0.15, 0.15]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(seat_x + h_strap, -0.55, 1.42))
            strap = bpy.context.active_object
            strap.name = f"HarnessStrap_{seat_x}_{h_strap}"
            strap.scale = (0.08, 0.02, 0.70)
            strap.rotation_euler = (math.radians(16), 0, 0)
            strap.data.materials.append(materials['chassis'])
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Center Harness Buckle
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.045, depth=0.03, location=(seat_x, -0.42, 1.15))
        buckle = bpy.context.active_object
        buckle.name = f"HarnessBuckle_{seat_x}"
        buckle.rotation_euler = (math.radians(16), 0, 0)
        buckle.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Dashboard Binnacle & MFD Screens
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.48, 1.25))
    dash = bpy.context.active_object
    dash.name = "Dashboard"
    dash.scale = (1.8, 0.35, 0.25)
    dash.rotation_euler = (math.radians(-20), 0, 0)
    dash.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    for mx in [-0.52, 0.52]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mx, 0.46, 1.28))
        mfd = bpy.context.active_object
        mfd.name = f"MfdScreen_{mx}"
        mfd.scale = (0.42, 0.02, 0.18)
        mfd.rotation_euler = (math.radians(-20), 0, 0)
        mfd.data.materials.append(materials['led_white'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Flight-Style Steering Yoke (Left Side Driver)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.03, depth=0.45, location=(-0.52, 0.22, 1.20))
    yoke_col = bpy.context.active_object
    yoke_col.name = "SteeringColumn"
    yoke_col.rotation_euler = (math.radians(35), 0, 0)
    yoke_col.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.mesh.primitive_torus_add(major_radius=0.18, minor_radius=0.025, location=(-0.52, 0.05, 1.32))
    yoke = bpy.context.active_object
    yoke.name = "SteeringYoke"
    yoke.rotation_euler = (math.radians(55), 0, 0)
    yoke.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Side Louvered Vents on Flanks
    for side_sign in [-1, 1]:
        px = 1.22 * side_sign
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, -1.0, 1.25))
        spanel = bpy.context.active_object
        spanel.scale = (0.16, 1.90, 0.95)
        spanel.data.materials.append(materials['body_titanium'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        apply_hard_surface_modifiers(spanel)

        for l in range(5):
            lz = 0.85 + l * 0.14
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px * 1.06, -1.0, lz))
            louv = bpy.context.active_object
            louv.scale = (0.08, 1.45, 0.04)
            louv.rotation_euler = (math.radians(25), 0, 0)
            louv.data.materials.append(materials['chassis'])
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # ----------------------------------------------------
    # 5. Detailed Technical Rear Bay, Diffuser & Life Support Payload
    # ----------------------------------------------------
    # Rear Deck Cargo Bed Floor
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -2.25, 1.30))
    bed = bpy.context.active_object
    bed.name = "RearCargoBed"
    bed.scale = (1.95, 1.10, 0.35)
    bed.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    apply_hard_surface_modifiers(bed)

    # Rear Perimeter Cargo Retention Rails
    for rx in [-0.95, 0.95]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.03, depth=1.05, location=(rx, -2.25, 1.58))
        rail = bpy.context.active_object
        rail.name = f"CargoSideRail_{rx}"
        rail.rotation_euler = (math.pi/2, 0, 0)
        rail.data.materials.append(materials['orange_panel'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.03, depth=1.9, location=(0.0, -2.75, 1.58))
    back_rail = bpy.context.active_object
    back_rail.name = "CargoBackRail"
    back_rail.rotation_euler = (0, math.pi/2, 0)
    back_rail.data.materials.append(materials['orange_panel'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Rear Faceted Armor Panels
    for pz in [-2.55, -1.95]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, pz, 1.15))
        rear_panel = bpy.context.active_object
        rear_panel.name = f"RearArmorPanel_{pz}"
        rear_panel.scale = (1.90, 0.30, 0.55)
        rear_panel.rotation_euler = (math.radians(38 * (1 if pz < -2.2 else -1)), 0, 0)
        rear_panel.data.materials.append(materials['body_titanium'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        apply_hard_surface_modifiers(rear_panel)

    # Life Support O2 & N2 Cylinders (White & Orange with Chrome Clamps)
    for ti, (tx, tmat) in enumerate([(-0.62, materials['body_titanium']), (-0.28, materials['orange_panel'])]):
        # Cylinder Body
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.12, depth=0.85, location=(tx, -2.15, 1.62))
        tank = bpy.context.active_object
        tank.name = f"LifeSupportTank_{ti}"
        tank.rotation_euler = (math.pi/2, 0, 0)
        tank.data.materials.append(tmat)
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Spherical End Caps
        for cap_y, cap_sign in [(-1.725, 1), (-2.575, -1)]:
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=(tx, cap_y, 1.62))
            cap = bpy.context.active_object
            cap.name = f"TankCap_{ti}_{cap_sign}"
            cap.data.materials.append(tmat)
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Chrome Mounting Clamps
        for clamp_y in [-1.90, -2.40]:
            bpy.ops.mesh.primitive_torus_add(major_radius=0.13, minor_radius=0.02, location=(tx, clamp_y, 1.62))
            clamp = bpy.context.active_object
            clamp.name = f"TankClamp_{ti}_{clamp_y}"
            clamp.rotation_euler = (math.pi/2, 0, 0)
            clamp.data.materials.append(materials['chrome'])
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Pelican-Style Tactical Hard Cases with Clasps
    for ci, cx in enumerate([-0.45, 0.45]):
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, -1.45, 1.48))
        case = bpy.context.active_object
        case.name = f"TacticalCase_{ci}"
        case.scale = (0.45, 0.65, 0.32)
        case.data.materials.append(materials['body_titanium'] if ci == 0 else materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        apply_hard_surface_modifiers(case, bevel_width=0.015)

        # Orange Quick-Release Handle
        bpy.ops.mesh.primitive_torus_add(major_radius=0.08, minor_radius=0.018, location=(cx, -1.45, 1.66))
        handle = bpy.context.active_object
        handle.name = f"CaseHandle_{ci}"
        handle.rotation_euler = (0, 0, math.pi/2)
        handle.data.materials.append(materials['orange_panel'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        # Chrome Corner Protectors
        for c_x in [-0.20, 0.20]:
            for c_y in [-0.28, 0.28]:
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx + c_x, -1.45 + c_y, 1.48))
                guard = bpy.context.active_object
                guard.name = f"CornerGuard_{ci}_{c_x}_{c_y}"
                guard.scale = (0.08, 0.08, 0.34)
                guard.data.materials.append(materials['chrome'])
                bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Twin Radiator Modules with Glowing Amber Fins & Electric Fans
    for rx in [-0.62, 0.62]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, -2.25, 1.28))
        rad = bpy.context.active_object
        rad.name = f"RadiatorModule_{rx}"
        rad.scale = (0.45, 0.55, 0.30)
        rad.rotation_euler = (math.radians(-12), 0, 0)
        rad.data.materials.append(materials['body_titanium'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        apply_hard_surface_modifiers(rad)

        for fk in range(5):
            fx = rx - 0.16 + fk * 0.08
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(fx, -2.45, 1.24))
            rfin = bpy.context.active_object
            rfin.name = f"RadFin_{rx}_{fk}"
            rfin.scale = (0.015, 0.30, 0.18)
            rfin.rotation_euler = (math.radians(12), 0, 0)
            rfin.data.materials.append(materials['led_amber'])
            bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.14, depth=0.08, location=(rx, -1.95, 1.34))
        fan = bpy.context.active_object
        fan.name = f"CoolFan_{rx}"
        fan.rotation_euler = (math.radians(90), 0, 0)
        fan.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Continuous Full-Width LED Brake & Reverse Light Strip
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -2.82, 1.10))
    brake_bar = bpy.context.active_object
    brake_bar.name = "BrakeLightBar"
    brake_bar.scale = (1.75, 0.04, 0.08)
    brake_bar.data.materials.append(materials['led_red'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Lower Aerodynamic Diffuser with 4 Vertical Strakes
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, -2.70, 0.50))
    diffuser = bpy.context.active_object
    diffuser.name = "RearDiffuser"
    diffuser.scale = (1.80, 0.55, 0.12)
    diffuser.rotation_euler = (math.radians(24), 0, 0)
    diffuser.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    for sf in range(4):
        sx = -0.65 + sf * 0.43
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, -2.72, 0.48))
        strake = bpy.context.active_object
        strake.name = f"DiffuserStrake_{sf}"
        strake.scale = (0.025, 0.52, 0.18)
        strake.rotation_euler = (math.radians(24), 0, 0)
        strake.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Twin Hexagonal Thermal Exhaust Ports with Glowing Heat Cores
    for ex in [-0.85, 0.85]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.11, depth=0.25, location=(ex, -2.85, 0.72))
        exh = bpy.context.active_object
        exh.name = f"ExhaustTip_{ex}"
        exh.rotation_euler = (math.radians(90), 0, 0)
        exh.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.07, depth=0.22, location=(ex, -2.84, 0.72))
        core = bpy.context.active_object
        core.name = f"ExhaustCore_{ex}"
        core.rotation_euler = (math.radians(90), 0, 0)
        core.data.materials.append(materials['led_amber'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Integrated Rear Boarding Ladder
    for ladder_side in [-0.22, 0.22]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.025, depth=0.75, location=(ladder_side, -2.85, 0.65))
        lrail = bpy.context.active_object
        lrail.name = f"LadderRail_{ladder_side}"
        lrail.rotation_euler = (math.radians(-15), 0, 0)
        lrail.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    for rung_z in [0.45, 0.65, 0.85]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.02, depth=0.44, location=(0.0, -2.85 - (rung_z-0.65)*0.25, rung_z))
        rung = bpy.context.active_object
        rung.name = f"LadderRung_{rung_z}"
        rung.rotation_euler = (0, math.pi/2, 0)
        rung.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # ----------------------------------------------------
    # 6. High-Gain Communications Dish & Whip Antenna
    # ----------------------------------------------------
    dc_x, dc_y, dc_z = 0.55, -2.35, 2.15
    dish_rot = (math.radians(45), math.radians(-20), 0)

    # Outer Thin Curved Shell
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.68, location=(dc_x, dc_y, dc_z))
    dish_sphere = bpy.context.active_object
    dish_sphere.name = "ParabolicDishShell"
    dish_sphere.scale = (1.0, 1.0, 0.25)
    dish_sphere.rotation_euler = dish_rot
    dish_sphere.data.materials.append(materials['body_titanium'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Thin Rolled Lip Rim Ring (Chrome)
    bpy.ops.mesh.primitive_torus_add(major_radius=0.68, minor_radius=0.025, location=(dc_x, dc_y, dc_z))
    dish_lip = bpy.context.active_object
    dish_lip.name = "ParabolicDishLip"
    dish_lip.rotation_euler = dish_rot
    dish_lip.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # 6 Backside Reinforcing Truss Ribs
    for r in range(6):
        r_angle = (r / 6.0) * math.tau
        rx = dc_x + 0.32 * math.cos(r_angle)
        ry = dc_y + 0.32 * math.sin(r_angle) * math.cos(math.radians(45))
        rz = dc_z + 0.32 * math.sin(r_angle) * math.sin(math.radians(45))
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, ry, rz))
        rib = bpy.context.active_object
        rib.name = f"DishTrussRib_{r}"
        rib.scale = (0.035, 0.32, 0.06)
        rib.rotation_euler = dish_rot
        rib.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Central Feed Horn & 3 Tripod Spar Struts
    fx = dc_x + 0.20
    fy = dc_y - 0.42
    fz = dc_z + 0.40

    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.075, radius2=0.02, depth=0.20, location=(fx, fy, fz))
    feed_horn = bpy.context.active_object
    feed_horn.name = "FeedHorn"
    feed_horn.rotation_euler = (math.radians(-45), math.radians(20), 0)
    feed_horn.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.035, location=(fx, fy - 0.08, fz + 0.08))
    sensor_tip = bpy.context.active_object
    sensor_tip.name = "FeedSensorTip"
    sensor_tip.data.materials.append(materials['led_white'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    for s in range(3):
        s_angle = (s / 3.0) * math.tau
        sx = dc_x + 0.64 * math.cos(s_angle)
        sy = dc_y + 0.64 * math.sin(s_angle) * math.cos(math.radians(45))
        sz = dc_z + 0.64 * math.sin(s_angle) * math.sin(math.radians(45))
        
        sdx, sdy, sdz = fx - sx, fy - sy, fz - sz
        s_dist = math.sqrt(sdx*sdx + sdy*sdy + sdz*sdz)
        scx, scy, scz = (sx + fx)/2, (sy + fy)/2, (sz + fz)/2
        s_pitch = math.atan2(sdz, math.sqrt(sdx*sdx + sdy*sdy))
        s_yaw = math.atan2(sdy, sdx)
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.014, depth=s_dist, location=(scx, scy, scz))
        strut = bpy.context.active_object
        strut.name = f"FeedStrut_{s}"
        strut.rotation_euler = (math.pi/2 - s_pitch, 0, s_yaw + math.pi/2)
        strut.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # Secondary Whip Antenna with Amber LED Beacon
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.022, depth=2.1, location=(-0.75, -2.15, 2.15))
    whip = bpy.context.active_object
    whip.name = "WhipAntenna"
    whip.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(-0.75, -2.15, 3.20))
    w_tip = bpy.context.active_object
    w_tip.name = "WhipBeacon"
    w_tip.data.materials.append(materials['led_amber'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    # ----------------------------------------------------
    # 7. 4 Independent Wheels, Suspensions & Fenders
    # ----------------------------------------------------
    wheel_coords = [
        (-1.5, 1.85, 0.4, False, 'FL'),
        (1.5, 1.85, 0.4, True, 'FR'),
        (-1.5, -1.85, 0.4, False, 'RL'),
        (1.5, -1.85, 0.4, True, 'RR')
    ]

    wheel_meshes = []
    for wx, wy, wz, is_r, w_name in wheel_coords:
        w_mesh = build_single_wheel_mesh((wx, wy, wz), is_r, w_name, materials)
        wheel_meshes.append(w_mesh)
        build_suspension((wx, wy, wz), is_r, materials)
        build_fender((wx, wy, wz), is_r, materials)

    # ----------------------------------------------------
    # 8. Animate Only The 4 Wheels (Pure Axle Spin around X)
    # ----------------------------------------------------
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 60
    
    total_rot = math.tau * 2.0  # 2 full rotations over 60 frames
    
    for w_mesh in wheel_meshes:
        w_mesh.animation_data_clear()
        w_mesh.rotation_mode = 'XYZ'
        
        # Frame 1: 0 rotation
        w_mesh.rotation_euler = (0, 0, 0)
        w_mesh.keyframe_insert(data_path="rotation_euler", frame=1)
        
        # Frame 61: exactly +4*pi rotation around X (reverse spin direction)
        w_mesh.rotation_euler = (total_rot, 0, 0)
        w_mesh.keyframe_insert(data_path="rotation_euler", frame=61)
        
        # Set Linear Interpolation
        if w_mesh.animation_data and w_mesh.animation_data.action:
            action = w_mesh.animation_data.action
            if hasattr(action, 'layers'):
                for layer in action.layers:
                    for strip in layer.strips:
                        for cb in strip.channelbags:
                            for fc in cb.fcurves:
                                for kf in fc.keyframe_points:
                                    kf.interpolation = 'LINEAR'
            elif hasattr(action, 'fcurves'):
                for fc in action.fcurves:
                    for kf in fc.keyframe_points:
                        kf.interpolation = 'LINEAR'

    print("Independent Wheel Pure Axle Animation Setup Complete!")

    # ----------------------------------------------------
    # 9. Lighting & Hero Camera Setup
    # ----------------------------------------------------
    sun_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    sun_data.energy = 7.0
    sun_data.color = (1.0, 0.98, 0.95)
    sun_obj = bpy.data.objects.new(name="Sun_Key", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(45), math.radians(-25), math.radians(35))
    bpy.context.collection.objects.link(sun_obj)

    fill_data = bpy.data.lights.new(name="Fill_Area", type='AREA')
    fill_data.energy = 4000.0
    fill_data.size = 20.0
    fill_data.color = (0.85, 0.92, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Area", object_data=fill_data)
    fill_obj.location = (-15.0, -18.0, 14.0)
    fill_obj.rotation_euler = (math.radians(40), 0, math.radians(40))
    bpy.context.collection.objects.link(fill_obj)

    cam_data = bpy.data.cameras.new(name="Studio_Camera")
    cam_data.lens = 38.0
    cam_obj = bpy.data.objects.new(name="Studio_Camera", object_data=cam_data)
    cam_obj.location = (8.5, 11.5, 6.8)
    
    target_obj = bpy.data.objects.new("CamTarget", None)
    target_obj.location = (0.0, 0.3, 0.8)
    bpy.context.collection.objects.link(target_obj)
    
    tt = cam_obj.constraints.new(type='TRACK_TO')
    tt.target = target_obj
    tt.track_axis = 'TRACK_NEGATIVE_Z'
    tt.up_axis = 'UP_Y'
    
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    # ----------------------------------------------------
    # 10. Save Blend & Export GLB
    # ----------------------------------------------------
    blend_path = r"E:\naves mmo\blender\buggyCHR.blend"
    glb_path = r"E:\naves mmo\client\assets\lunar_buggy.glb"
    preview_png_path = r"E:\naves mmo\blender\lunar_buggy_preview.png"
    
    print(f"Saving blend to: {blend_path}")
    bpy.ops.wm.save_mainfile(filepath=blend_path)
    
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(filepath=glb_path, export_format='GLB', export_animations=True)
    
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 256
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.filepath = preview_png_path
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.exposure = 0.6
    
    print(f"Rendering preview to: {preview_png_path}")
    bpy.ops.render.render(write_still=True)
    print("SUCCESS: 10/10 AAA Lunar Buggy Model Generated Perfectly!")

if __name__ == "__main__":
    main()
