import bpy
import math
import os
import bmesh
import mathutils

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        scene.collection.children.link(coll)

def create_material(name, color, metallic=0.0, roughness=0.5, emission_color=None, emission_strength=1.0, transmission=0.0):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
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
        
    if emission_color and emission_strength > 0:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength

    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (300, 0)
    mat.node_tree.links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def create_hazard_stripe_material(name="Mat_HazardStripe"):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-800, 0)
    
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.location = (-600, 0)
    mapping.inputs['Rotation'].default_value = (0, 0, math.radians(45))
    mapping.inputs['Scale'].default_value = (4.0, 4.0, 4.0)
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.location = (-400, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if 'Scale' in wave.inputs:
        wave.inputs['Scale'].default_value = 4.0
    if 'Distortion' in wave.inputs:
        wave.inputs['Distortion'].default_value = 0.0
    
    ramp = nodes.new(type='ShaderNodeValToRGB')
    ramp.location = (-200, 0)
    ramp.color_ramp.interpolation = 'CONSTANT'
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = (0.05, 0.05, 0.05, 1.0)
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = (0.95, 0.70, 0.11, 1.0)
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (100, 0)
    bsdf.inputs['Roughness'].default_value = 0.4
    bsdf.inputs['Metallic'].default_value = 0.1
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (400, 0)
    
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    return mat

def add_bevel_and_weighted_normals(obj, width=0.04, segments=3):
    bpy.context.view_layer.objects.active = obj
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    if hasattr(bevel, "harden_normals"):
        bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    if hasattr(wn, "keep_sharp"):
        wn.keep_sharp = True

def build_ship():
    reset_scene()
    
    # Materials setup
    # Industrial Orange (#D95B1E)
    mat_orange = create_material("Mat_Orange", (0.85, 0.35, 0.12, 1.0), metallic=0.12, roughness=0.35)
    # Chassis Steel (#343940)
    mat_dark_steel = create_material("Mat_DarkSteel", (0.20, 0.22, 0.25, 1.0), metallic=0.85, roughness=0.35)
    # Tungsten (#202326)
    mat_tungsten = create_material("Mat_Tungsten", (0.12, 0.13, 0.15, 1.0), metallic=0.92, roughness=0.20)
    # Safety Hazard Yellow (#F1B31C)
    mat_yellow = create_material("Mat_Yellow", (0.95, 0.70, 0.11, 1.0), metallic=0.1, roughness=0.40)
    # Warm Windshield Glass (#FFF275 -> RGB 1.0, 0.95, 0.46, subtle non-blown-out glow)
    mat_glass = create_material("Mat_Glass", (1.0, 0.90, 0.35, 1.0), metallic=0.1, roughness=0.15, emission_color=(1.0, 0.90, 0.35, 1.0), emission_strength=0.8)
    # Emissive Incandescent Amber/Yellow (#FFF275)
    mat_emissive_yellow = create_material("Mat_EmissiveYellow", (1.0, 0.95, 0.46, 1.0), emission_color=(1.0, 0.95, 0.46, 1.0), emission_strength=15.0)
    # Chrome for pistons
    mat_chrome = create_material("Mat_Chrome", (0.88, 0.88, 0.88, 1.0), metallic=0.98, roughness=0.08)
    # Procedural Hazard Stripe
    mat_hazard = create_hazard_stripe_material()

    collection = bpy.data.collections.get("Collection")

    root = bpy.data.objects.new("IndustrialSpaceship_Asset36", None)
    collection.objects.link(root)

    # -------------------------------------------------------------
    # 1. COCKPIT MODULE (Cabina Trapezoidal Frontal)
    # -------------------------------------------------------------
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -7.6, 1.6))
    cockpit = bpy.context.active_object
    cockpit.name = "Cockpit_Hull"
    cockpit.scale = (4.2, 3.2, 2.4)
    cockpit.parent = root
    bpy.ops.object.transform_apply(scale=True)
    cockpit.data.materials.append(mat_orange)

    # Taper front & slope roof
    bpy.context.view_layer.objects.active = cockpit
    bpy.ops.object.mode_set(mode='EDIT')
    bm = bmesh.from_edit_mesh(cockpit.data)
    for v in bm.verts:
        if v.co.y < 0:
            fac = abs(v.co.y) / 1.6
            v.co.x *= (1.0 - fac * 0.25)
            if v.co.z > 0:
                v.co.z -= fac * 0.35
    bmesh.update_edit_mesh(cockpit.data)
    bpy.ops.object.mode_set(mode='OBJECT')
    add_bevel_and_weighted_normals(cockpit, width=0.05)

    # Windshield Frame & Glass (Parabrisas Warm Yellow)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -8.7, 2.05))
    windshield = bpy.context.active_object
    windshield.name = "Cockpit_Windshield"
    windshield.scale = (3.2, 0.55, 0.90)
    windshield.rotation_euler = (math.radians(25), 0, 0)
    windshield.parent = root
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    windshield.data.materials.append(mat_glass)

    # Windshield Frame Border
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -8.72, 2.05))
    win_frame = bpy.context.active_object
    win_frame.name = "Cockpit_Windshield_Frame"
    win_frame.scale = (3.35, 0.45, 1.0)
    win_frame.rotation_euler = (math.radians(25), 0, 0)
    win_frame.parent = root
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    win_frame.data.materials.append(mat_dark_steel)

    # Side Viewports
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 2.12, -7.6, 1.8))
        side_win = bpy.context.active_object
        side_win.name = f"Cockpit_SideWindow_{'R' if side>0 else 'L'}"
        side_win.scale = (0.1, 1.6, 0.7)
        side_win.parent = root
        bpy.ops.object.transform_apply(scale=True)
        side_win.data.materials.append(mat_glass)

    # Lower Nose Floodlight Plate & 2x2 Headlights
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -9.15, 0.8))
    nose_plate = bpy.context.active_object
    nose_plate.name = "Nose_Light_Plate"
    nose_plate.scale = (2.2, 0.3, 1.0)
    nose_plate.parent = root
    bpy.ops.object.transform_apply(scale=True)
    nose_plate.data.materials.append(mat_dark_steel)

    # 4 Headlights (2x2 grid)
    for dx in [-0.6, 0.6]:
        for dz in [0.55, 1.05]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=0.15, location=(dx, -9.3, dz))
            lamp = bpy.context.active_object
            lamp.name = f"Headlight_{dx}_{dz}"
            lamp.rotation_euler = (math.radians(90), 0, 0)
            lamp.parent = root
            bpy.ops.object.transform_apply(rotation=True)
            lamp.data.materials.append(mat_emissive_yellow)

            # Point light source
            light_data = bpy.data.lights.new(name=f"Light_Headlight_{dx}_{dz}", type='POINT')
            light_data.color = (1.0, 0.95, 0.46)
            light_data.energy = 80.0
            light_data.shadow_soft_size = 0.1
            light_obj = bpy.data.objects.new(name=f"Light_Headlight_{dx}_{dz}", object_data=light_data)
            light_obj.location = (dx, -9.45, dz)
            light_obj.parent = root
            collection.objects.link(light_obj)

    # -------------------------------------------------------------
    # 2. BULLDOZER / MINING SHOVEL (Pala Minera Frontal)
    # -------------------------------------------------------------
    # Shovel Bucket Base / Outer Shell
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -10.6, 0.1))
    bucket = bpy.context.active_object
    bucket.name = "Shovel_Bucket"
    bucket.scale = (6.2, 2.0, 2.0)
    bucket.parent = root
    bpy.ops.object.transform_apply(scale=True)

    bpy.context.view_layer.objects.active = bucket
    bpy.ops.object.mode_set(mode='EDIT')
    bm = bmesh.from_edit_mesh(bucket.data)
    for v in bm.verts:
        if v.co.y < 0 and v.co.z > -0.4:
            v.co.y += 0.5
        if v.co.z < 0:
            v.co.y -= 0.3
    bmesh.update_edit_mesh(bucket.data)
    bpy.ops.object.mode_set(mode='OBJECT')
    bucket.data.materials.append(mat_orange)
    add_bevel_and_weighted_normals(bucket, width=0.05)

    # Inner Dark Steel Bed Liner
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -10.45, 0.15))
    bucket_inner = bpy.context.active_object
    bucket_inner.name = "Shovel_Inner_Liner"
    bucket_inner.scale = (5.7, 1.5, 1.7)
    bucket_inner.parent = root
    bpy.ops.object.transform_apply(scale=True)
    bucket_inner.data.materials.append(mat_dark_steel)

    # Tungsten Teeth on Bottom Lip (7 prominent heavy teeth)
    tooth_count = 7
    width_span = 5.6
    step = width_span / (tooth_count - 1)
    for i in range(tooth_count):
        tx = -width_span/2.0 + i * step
        bpy.ops.mesh.primitive_cone_add(radius1=0.25, radius2=0.05, depth=1.0, location=(tx, -11.65, -0.75))
        tooth = bpy.context.active_object
        tooth.name = f"Shovel_Tooth_{i}"
        tooth.rotation_euler = (math.radians(-75), 0, 0)
        tooth.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        tooth.data.materials.append(mat_tungsten)
        add_bevel_and_weighted_normals(tooth, width=0.03)

    # Heavy Hydraulic Arms (Dual articulated piston assemblies)
    for side in [-1, 1]:
        arm_x = side * 2.8

        # Main Outer Hydraulic Cylinder (Dark Steel)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.22, depth=3.8, location=(arm_x, -8.6, 0.2))
        cyl = bpy.context.active_object
        cyl.name = f"Hydraulic_Cylinder_{'R' if side>0 else 'L'}"
        cyl.rotation_euler = (math.radians(65), 0, 0)
        cyl.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        cyl.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(cyl, width=0.03)

        # Inner Chrome Piston Rod
        bpy.ops.mesh.primitive_cylinder_add(radius=0.14, depth=3.4, location=(arm_x, -9.8, -0.35))
        piston = bpy.context.active_object
        piston.name = f"Hydraulic_Piston_{'R' if side>0 else 'L'}"
        piston.rotation_euler = (math.radians(65), 0, 0)
        piston.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        piston.data.materials.append(mat_chrome)

        # Heavy Hinge Mount Brackets
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(arm_x, -7.2, 0.7))
        bracket = bpy.context.active_object
        bracket.name = f"Hydraulic_Bracket_{'R' if side>0 else 'L'}"
        bracket.scale = (0.6, 0.7, 0.7)
        bracket.parent = root
        bpy.ops.object.transform_apply(scale=True)
        bracket.data.materials.append(mat_dark_steel)

        # Bucket Pivot Pin Joint
        bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=0.6, location=(arm_x, -10.3, -0.55))
        pin = bpy.context.active_object
        pin.name = f"Hydraulic_Pivot_Pin_{'R' if side>0 else 'L'}"
        pin.rotation_euler = (0, math.radians(90), 0)
        pin.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        pin.data.materials.append(mat_tungsten)

    # -------------------------------------------------------------
    # 3. CENTRAL CHASSIS TRUSS LATTICE (Chasis Central)
    # -------------------------------------------------------------
    girder_offsets = [
        (-1.8, 0.2), (1.8, 0.2),
        (-1.8, 2.2), (1.8, 2.2)
    ]
    for idx, (gx, gz) in enumerate(girder_offsets):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=9.5, location=(gx, -1.25, gz))
        g = bpy.context.active_object
        g.name = f"Chassis_Girder_{idx}"
        g.rotation_euler = (math.radians(90), 0, 0)
        g.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        g.data.materials.append(mat_dark_steel)

    bays = 6
    y_start = -5.5
    y_end = 3.0
    y_step = (y_end - y_start) / bays

    for b in range(bays + 1):
        cy = y_start + b * y_step
        for gz in [0.2, 2.2]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=3.6, location=(0, cy, gz))
            bar = bpy.context.active_object
            bar.name = f"Chassis_Crossbar_{b}_{gz}"
            bar.rotation_euler = (0, math.radians(90), 0)
            bar.parent = root
            bpy.ops.object.transform_apply(rotation=True)
            bar.data.materials.append(mat_dark_steel)

        for gx in [-1.8, 1.8]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=2.0, location=(gx, cy, 1.2))
            post = bpy.context.active_object
            post.name = f"Chassis_Post_{b}_{gx}"
            post.parent = root
            post.data.materials.append(mat_dark_steel)

    # Diagonal X-Braces
    for b in range(bays):
        y1 = y_start + b * y_step
        y2 = y_start + (b + 1) * y_step
        ymid = (y1 + y2) / 2.0
        dy = y2 - y1
        dz = 2.0
        length = math.sqrt(dy*dy + dz*dz)
        angle = math.atan2(dz, dy)

        for gx in [-1.8, 1.8]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=length, location=(gx, ymid, 1.2))
            d1 = bpy.context.active_object
            d1.name = f"Chassis_X1_{b}_{gx}"
            d1.rotation_euler = (math.radians(90) - angle, 0, 0)
            d1.parent = root
            bpy.ops.object.transform_apply(rotation=True)
            d1.data.materials.append(mat_dark_steel)

            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=length, location=(gx, ymid, 1.2))
            d2 = bpy.context.active_object
            d2.name = f"Chassis_X2_{b}_{gx}"
            d2.rotation_euler = (math.radians(90) + angle, 0, 0)
            d2.parent = root
            bpy.ops.object.transform_apply(rotation=True)
            d2.data.materials.append(mat_dark_steel)

    # Internal Mechanical Tanks & Conduit Pipes
    for t_idx, tx in enumerate([-0.8, 0.8]):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=6.0, location=(tx, -1.0, 1.2))
        tank = bpy.context.active_object
        tank.name = f"Fuel_Tank_{t_idx}"
        tank.rotation_euler = (math.radians(90), 0, 0)
        tank.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        tank.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(tank, width=0.03)

    for px, pz in [(-1.5, 0.4), (1.5, 0.4), (-1.5, 2.0), (1.5, 2.0)]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.09, depth=8.5, location=(px, -1.25, pz))
        pipe = bpy.context.active_object
        pipe.name = f"Exposed_Pipe_{px}_{pz}"
        pipe.rotation_euler = (math.radians(90), 0, 0)
        pipe.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        pipe.data.materials.append(mat_orange)

    # Top Hazard Guard Rails
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 1.9, -1.25, 2.35))
        rail = bpy.context.active_object
        rail.name = f"Hazard_Guard_Rail_{'R' if side>0 else 'L'}"
        rail.scale = (0.2, 8.5, 0.15)
        rail.parent = root
        bpy.ops.object.transform_apply(scale=True)
        rail.data.materials.append(mat_hazard)

    # -------------------------------------------------------------
    # 4. VTOL NACELLES / PODS (4 Nacelas Laterales)
    # -------------------------------------------------------------
    pod_positions = [
        ("Front_L", -5.2, -3.8, 1.0),
        ("Front_R",  5.2, -3.8, 1.0),
        ("Rear_L",  -5.2,  3.2, 1.0),
        ("Rear_R",   5.2,  3.2, 1.0)
    ]

    for name, px, py, pz in pod_positions:
        # Cross strut
        strut_x = px / 2.0
        strut_w = abs(px) - 1.8
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(strut_x, py, pz))
        strut = bpy.context.active_object
        strut.name = f"VTOL_Strut_{name}"
        strut.scale = (strut_w, 0.9, 0.5)
        strut.parent = root
        bpy.ops.object.transform_apply(scale=True)
        strut.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(strut, width=0.03)

        # Main Pod Body
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, pz))
        pod = bpy.context.active_object
        pod.name = f"VTOL_Pod_Body_{name}"
        pod.scale = (2.2, 3.8, 1.8)
        pod.parent = root
        bpy.ops.object.transform_apply(scale=True)
        pod.data.materials.append(mat_orange)
        add_bevel_and_weighted_normals(pod, width=0.06)

        # Middle Corrugated Bellows
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, pz))
        bellows = bpy.context.active_object
        bellows.name = f"VTOL_Pod_Bellows_{name}"
        bellows.scale = (2.3, 1.2, 1.9)
        bellows.parent = root
        bpy.ops.object.transform_apply(scale=True)
        bellows.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(bellows, width=0.02)

        # Hazard Yellow Rings
        for b_offset in [-1.4, 1.4]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py + b_offset, pz))
            band = bpy.context.active_object
            band.name = f"VTOL_Pod_HazardBand_{name}_{b_offset}"
            band.scale = (2.25, 0.4, 1.85)
            band.parent = root
            bpy.ops.object.transform_apply(scale=True)
            band.data.materials.append(mat_yellow)

        # Front & Rear Louvered Radiator Grilles
        for g_dir, g_y in [("Front", py - 1.95), ("Rear", py + 1.95)]:
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, g_y, pz))
            grille = bpy.context.active_object
            grille.name = f"VTOL_Grille_{name}_{g_dir}"
            grille.scale = (1.8, 0.15, 1.4)
            grille.parent = root
            bpy.ops.object.transform_apply(scale=True)
            grille.data.materials.append(mat_dark_steel)

            for fin_idx in range(5):
                fz = pz - 0.5 + fin_idx * 0.25
                bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, g_y + (0.1 if g_dir=="Front" else -0.1), fz))
                fin = bpy.context.active_object
                fin.name = f"VTOL_Fin_{name}_{g_dir}_{fin_idx}"
                fin.scale = (1.6, 0.1, 0.06)
                fin.rotation_euler = (math.radians(30), 0, 0)
                fin.parent = root
                bpy.ops.object.transform_apply(scale=True, rotation=True)
                fin.data.materials.append(mat_dark_steel)

        # Bottom Thruster Vent
        bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=0.4, location=(px, py, pz - 1.0))
        vent = bpy.context.active_object
        vent.name = f"VTOL_BottomVent_{name}"
        vent.parent = root
        vent.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(vent, width=0.03)

    # -------------------------------------------------------------
    # 5. REAR REACTOR & ENGINES (Popa con 4 Motores 2x2)
    # -------------------------------------------------------------
    # Reactor Block Body
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 6.0, 1.5))
    reactor = bpy.context.active_object
    reactor.name = "Rear_Reactor_Block"
    reactor.scale = (5.4, 5.0, 3.2)
    reactor.parent = root
    bpy.ops.object.transform_apply(scale=True)
    reactor.data.materials.append(mat_orange)

    bpy.context.view_layer.objects.active = reactor
    bpy.ops.object.mode_set(mode='EDIT')
    bm = bmesh.from_edit_mesh(reactor.data)
    for v in bm.verts:
        if v.co.z > 0 and v.co.y > 0:
            v.co.y -= 0.4
            v.co.z -= 0.3
    bmesh.update_edit_mesh(reactor.data)
    bpy.ops.object.mode_set(mode='OBJECT')
    add_bevel_and_weighted_normals(reactor, width=0.06)

    # Rear Upper Sloped Hazard Chamfer
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 7.8, 2.7))
    reactor_hazard = bpy.context.active_object
    reactor_hazard.name = "Rear_Reactor_Hazard_Plate"
    reactor_hazard.scale = (5.2, 1.2, 0.4)
    reactor_hazard.rotation_euler = (math.radians(-30), 0, 0)
    reactor_hazard.parent = root
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    reactor_hazard.data.materials.append(mat_hazard)

    # Engine Aft Mounting Plate
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 8.6, 1.5))
    aft_plate = bpy.context.active_object
    aft_plate.name = "Engine_Aft_Mounting_Plate"
    aft_plate.scale = (4.8, 0.4, 3.0)
    aft_plate.parent = root
    bpy.ops.object.transform_apply(scale=True)
    aft_plate.data.materials.append(mat_dark_steel)

    # 4 Main Propulsion Nozzles (2x2 Matrix at Stern)
    nozzle_positions = [
        ("Top_L",    -1.35, 0.6, 2.25),
        ("Top_R",     1.35, 0.6, 2.25),
        ("Bottom_L", -1.35, 0.6, 0.75),
        ("Bottom_R",  1.35, 0.6, 0.75)
    ]

    for name, nx, ny_offset, nz in nozzle_positions:
        nozzle_y = 8.8 + ny_offset
        # Outer Nozzle Bell (Dark Steel)
        bpy.ops.mesh.primitive_cone_add(radius1=0.95, radius2=0.70, depth=1.4, location=(nx, nozzle_y, nz))
        nozzle = bpy.context.active_object
        nozzle.name = f"Engine_Nozzle_{name}"
        nozzle.rotation_euler = (math.radians(-90), 0, 0)
        nozzle.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        nozzle.data.materials.append(mat_dark_steel)
        add_bevel_and_weighted_normals(nozzle, width=0.03)

        # Nozzle Glowing Lip Ring (Yellow Emissive Ring around outer edge for visible glow from 3/4 angle)
        bpy.ops.mesh.primitive_torus_add(major_radius=0.95, minor_radius=0.08, location=(nx, nozzle_y + 0.68, nz))
        lip = bpy.context.active_object
        lip.name = f"Engine_Lip_{name}"
        lip.rotation_euler = (math.radians(90), 0, 0)
        lip.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        lip.data.materials.append(mat_emissive_yellow)

        # Inner Emissive Glow Cone
        bpy.ops.mesh.primitive_cone_add(radius1=0.68, radius2=0.10, depth=0.8, location=(nx, nozzle_y - 0.2, nz))
        core = bpy.context.active_object
        core.name = f"Engine_EmissiveCore_{name}"
        core.rotation_euler = (math.radians(-90), 0, 0)
        core.parent = root
        bpy.ops.object.transform_apply(rotation=True)
        core.data.materials.append(mat_emissive_yellow)

        # Point Light inside thruster to cast glowing light onto surrounding structure
        light_data = bpy.data.lights.new(name=f"Light_Engine_{name}", type='POINT')
        light_data.color = (1.0, 0.95, 0.46)
        light_data.energy = 400.0
        light_data.shadow_soft_size = 0.4
        light_obj = bpy.data.objects.new(name=f"Light_Engine_{name}", object_data=light_data)
        light_obj.location = (nx, nozzle_y + 0.5, nz)
        light_obj.parent = root
        collection.objects.link(light_obj)

    # Side Radiator Panels
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side * 2.75, 6.0, 1.5))
        rad = bpy.context.active_object
        rad.name = f"Reactor_Radiator_{'R' if side>0 else 'L'}"
        rad.scale = (0.15, 3.8, 2.2)
        rad.parent = root
        bpy.ops.object.transform_apply(scale=True)
        rad.data.materials.append(mat_dark_steel)

    return root

def setup_studio_and_camera():
    scene = bpy.context.scene
    collection = bpy.data.collections.get("Collection")

    # Dark Neutral Studio Floor
    bpy.ops.mesh.primitive_plane_add(size=120.0, location=(0, 0, -1.2))
    floor = bpy.context.active_object
    floor.name = "Studio_Floor"
    mat_floor = create_material("Mat_StudioFloor", (0.05, 0.06, 0.08, 1.0), metallic=0.2, roughness=0.7)
    floor.data.materials.append(mat_floor)

    # 3/4 Isometric Studio Camera at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 55
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    cam_obj.location = (18.0, -22.0, 14.0)
    collection.objects.link(cam_obj)
    scene.camera = cam_obj

    # Camera Target Empty at (0, 0, 1.0)
    target_obj = bpy.data.objects.new("CameraTarget", None)
    target_obj.location = (0.0, 0.0, 1.0)
    collection.objects.link(target_obj)

    tt = cam_obj.constraints.new(type='TRACK_TO')
    tt.target = target_obj
    tt.track_axis = 'TRACK_NEGATIVE_Z'
    tt.up_axis = 'UP_Y'

    # Studio Lights
    key_data = bpy.data.lights.new(name="Light_Key", type='AREA')
    key_data.energy = 1600.0
    key_data.size = 12.0
    key_data.color = (1.0, 0.96, 0.92)
    key_obj = bpy.data.objects.new("Light_Key", key_data)
    key_obj.location = (16.0, -18.0, 20.0)
    key_obj.rotation_euler = (math.radians(45), 0, math.radians(35))
    collection.objects.link(key_obj)

    fill_data = bpy.data.lights.new(name="Light_Fill", type='AREA')
    fill_data.energy = 600.0
    fill_data.size = 15.0
    fill_data.color = (0.75, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Light_Fill", fill_data)
    fill_obj.location = (-18.0, -15.0, 10.0)
    fill_obj.rotation_euler = (math.radians(30), 0, math.radians(-45))
    collection.objects.link(fill_obj)

    rim_data = bpy.data.lights.new(name="Light_Rim", type='SPOT')
    rim_data.energy = 3500.0
    rim_data.spot_size = math.radians(60)
    rim_data.color = (1.0, 0.90, 0.75)
    rim_obj = bpy.data.objects.new("Light_Rim", rim_data)
    rim_obj.location = (-10.0, 22.0, 16.0)
    rim_obj.rotation_euler = (math.radians(-130), 0, math.radians(160))
    collection.objects.link(rim_obj)

    # World Environment
    scene.use_nodes = True
    world = scene.world
    if world is None:
        world = bpy.data.worlds.new("StudioWorld")
        scene.world = world
    world.use_nodes = True
    w_nodes = world.node_tree.nodes
    w_nodes.clear()
    bg = w_nodes.new(type='ShaderNodeBackground')
    bg.inputs['Color'].default_value = (0.04, 0.05, 0.07, 1.0)
    bg.inputs['Strength'].default_value = 0.8
    w_out = w_nodes.new(type='ShaderNodeOutputWorld')
    world.node_tree.links.new(bg.outputs['Background'], w_out.inputs['Surface'])

def export_and_render():
    glb_path = r"E:\naves mmo\client\assets\industrial_spaceship.glb"
    png_path = r"E:\naves mmo\blender\industrial_spaceship_preview.png"

    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(os.path.dirname(png_path), exist_ok=True)

    # Export GLB
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        export_apply=True,
        export_yup=True
    )
    print("GLB export complete.")

    # Render Preview PNG using CYCLES
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True

    scene.render.filepath = png_path
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    print(f"Rendering studio preview image to: {png_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete.")

if __name__ == "__main__":
    print("Building Industrial Spaceship (Asset #36)...")
    build_ship()
    setup_studio_and_camera()
    export_and_render()
    print("Asset 36 build pipeline completed successfully.")
