import bpy
import bmesh
import math
import mathutils

def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Ensure a collection exists
    if not bpy.context.scene.collection.objects:
        pass
    for obj in list(bpy.data.objects):
        bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes):
        bpy.data.meshes.remove(mesh, do_unlink=True)
    for mat in list(bpy.data.materials):
        bpy.data.materials.remove(mat, do_unlink=True)
    for cam in list(bpy.data.cameras):
        bpy.data.cameras.remove(cam, do_unlink=True)
    for light in list(bpy.data.lights):
        bpy.data.lights.remove(light, do_unlink=True)

# -------------------------------------------------------------
# MATERIAL GENERATION
# -------------------------------------------------------------
def create_materials():
    mats = {}

    # 1. Safety Orange (#E66014)
    mat_orange = bpy.data.materials.new('Mat_SafetyOrange')
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (0.90, 0.38, 0.08, 1.0) # #E66014
    bsdf.inputs['Metallic'].default_value = 0.15
    bsdf.inputs['Roughness'].default_value = 0.35
    
    # Micro noise bump
    tex_coord = nodes.new('ShaderNodeTexCoord')
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 25.0
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.08
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mats['Orange'] = mat_orange

    # 2. Dark Chassis Steel (#1A1D24)
    mat_dark = bpy.data.materials.new('Mat_DarkChassis')
    mat_dark.use_nodes = True
    nodes = mat_dark.node_tree.nodes
    links = mat_dark.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (0.10, 0.11, 0.14, 1.0) # Dark Charcoal
    bsdf.inputs['Metallic'].default_value = 0.80
    bsdf.inputs['Roughness'].default_value = 0.38
    tex_coord = nodes.new('ShaderNodeTexCoord')
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 30.0
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.05
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mats['Dark'] = mat_dark

    # 3. Steel Lattice Girders (#2B303A)
    mat_steel = bpy.data.materials.new('Mat_SteelGirders')
    mat_steel.use_nodes = True
    nodes = mat_steel.node_tree.nodes
    links = mat_steel.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (0.17, 0.19, 0.23, 1.0)
    bsdf.inputs['Metallic'].default_value = 0.88
    bsdf.inputs['Roughness'].default_value = 0.28
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mats['Steel'] = mat_steel

    # 4. Tinted Glass (#111820)
    mat_glass = bpy.data.materials.new('Mat_TintedGlass')
    mat_glass.use_nodes = True
    nodes = mat_glass.node_tree.nodes
    links = mat_glass.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (0.06, 0.09, 0.12, 1.0) # #111820
    bsdf.inputs['Transmission Weight'].default_value = 0.85
    bsdf.inputs['Roughness'].default_value = 0.08
    bsdf.inputs['Metallic'].default_value = 0.20
    bsdf.inputs['IOR'].default_value = 1.52
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mats['Glass'] = mat_glass

    # 5. Hazard Stripe (#FFB400 / #1A1A1A)
    mat_hazard = bpy.data.materials.new('Mat_HazardStripe')
    mat_hazard.use_nodes = True
    nodes = mat_hazard.node_tree.nodes
    links = mat_hazard.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Metallic'].default_value = 0.3
    bsdf.inputs['Roughness'].default_value = 0.4
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    wave = nodes.new('ShaderNodeTexWave')
    ramp = nodes.new('ShaderNodeValToRGB')
    
    mapping.inputs['Rotation'].default_value[2] = 0.785398 # 45 deg
    mapping.inputs['Scale'].default_value[0] = 5.0
    wave.wave_type = 'BANDS'
    wave.inputs['Scale'].default_value = 4.0
    
    cr = ramp.color_ramp
    cr.elements[0].position = 0.48
    cr.elements[0].color = (1.0, 0.705, 0.0, 1.0) # #FFB400 Yellow
    cr.elements[1].position = 0.52
    cr.elements[1].color = (0.1, 0.1, 0.1, 1.0) # #1A1A1A Black
    
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mats['Hazard'] = mat_hazard

    # 6. Cyan LED (#00F0FF, Strength 15.0)
    mat_cyan = bpy.data.materials.new('Mat_CyanLED')
    mat_cyan.use_nodes = True
    nodes = mat_cyan.node_tree.nodes
    links = mat_cyan.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (0.0, 0.94, 1.0, 1.0) # #00F0FF
    emission.inputs['Strength'].default_value = 15.0
    links.new(emission.outputs['Emission'], out.inputs['Surface'])
    mats['Cyan'] = mat_cyan

    # 7. Repulsor Lava Glow (#FF5500, Strength 30.0)
    mat_repulsor = bpy.data.materials.new('Mat_RepulsorLavaGlow')
    mat_repulsor.use_nodes = True
    nodes = mat_repulsor.node_tree.nodes
    links = mat_repulsor.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (1.0, 0.33, 0.0, 1.0) # #FF5500
    emission.inputs['Strength'].default_value = 30.0
    links.new(emission.outputs['Emission'], out.inputs['Surface'])
    mats['RepulsorGlow'] = mat_repulsor

    # 8. Magma Lava (#FF3300, Strength 30.0)
    mat_lava = bpy.data.materials.new('Mat_MagmaLava')
    mat_lava.use_nodes = True
    nodes = mat_lava.node_tree.nodes
    links = mat_lava.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    emission = nodes.new('ShaderNodeEmission')
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 3.5
    noise.inputs['Detail'].default_value = 4.0
    ramp = nodes.new('ShaderNodeValToRGB')
    cr = ramp.color_ramp
    cr.elements[0].position = 0.2
    cr.elements[0].color = (0.08, 0.04, 0.02, 1.0) # Dark crust
    cr.elements[1].position = 0.5
    cr.elements[1].color = (1.0, 0.20, 0.0, 1.0) # #FF3300 Magma red
    
    # Add yellow hot spots
    elem2 = cr.elements.new(0.85)
    elem2.color = (1.0, 0.85, 0.1, 1.0) # Hot yellow
    
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], emission.inputs['Color'])
    emission.inputs['Strength'].default_value = 30.0
    links.new(emission.outputs['Emission'], out.inputs['Surface'])
    mats['Lava'] = mat_lava

    # 9. Basalt Rock
    mat_basalt = bpy.data.materials.new('Mat_BasaltRock')
    mat_basalt.use_nodes = True
    nodes = mat_basalt.node_tree.nodes
    links = mat_basalt.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = (0.08, 0.07, 0.07, 1.0)
    bsdf.inputs['Roughness'].default_value = 0.92
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 15.0
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.35
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    mats['Basalt'] = mat_basalt

    # 10. Engine Glow (#FF6600)
    mat_engine = bpy.data.materials.new('Mat_EngineGlow')
    mat_engine.use_nodes = True
    nodes = mat_engine.node_tree.nodes
    links = mat_engine.node_tree.links
    nodes.clear()
    out = nodes.new('ShaderNodeOutputMaterial')
    emission = nodes.new('ShaderNodeEmission')
    emission.inputs['Color'].default_value = (1.0, 0.40, 0.0, 1.0)
    emission.inputs['Strength'].default_value = 25.0
    links.new(emission.outputs['Emission'], out.inputs['Surface'])
    mats['EngineGlow'] = mat_engine

    return mats

# -------------------------------------------------------------
# HELPER FUNCTIONS FOR PRIMITIVE CREATION
# -------------------------------------------------------------
def create_mesh_object(name, verts, faces, material=None, location=(0,0,0), scale=(1,1,1), rotation=(0,0,0)):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj.location = location
    obj.scale = scale
    obj.rotation_euler = rotation
    if material:
        obj.data.materials.append(material)
    bpy.context.scene.collection.objects.link(obj)
    return obj

def create_cube(name, location=(0,0,0), scale=(1,1,1), rotation=(0,0,0), material=None):
    verts = [
        (-0.5, -0.5, -0.5), (0.5, -0.5, -0.5), (0.5, 0.5, -0.5), (-0.5, 0.5, -0.5),
        (-0.5, -0.5, 0.5), (0.5, -0.5, 0.5), (0.5, 0.5, 0.5), (-0.5, 0.5, 0.5)
    ]
    faces = [(0,1,2,3), (4,7,6,5), (0,4,5,1), (1,5,6,2), (2,6,7,3), (4,0,3,7)]
    return create_mesh_object(name, verts, faces, material, location, scale, rotation)

def create_cylinder(name, location=(0,0,0), radius=1.0, depth=2.0, segments=16, rotation=(0,0,0), material=None):
    verts = []
    # Bottom circle verts
    for i in range(segments):
        angle = 2 * math.pi * i / segments
        verts.append((radius * math.cos(angle), radius * math.sin(angle), -depth / 2.0))
    # Top circle verts
    for i in range(segments):
        angle = 2 * math.pi * i / segments
        verts.append((radius * math.cos(angle), radius * math.sin(angle), depth / 2.0))
    
    faces = []
    # Side faces
    for i in range(segments):
        next_i = (i + 1) % segments
        faces.append((i, next_i, next_i + segments, i + segments))
    # Bottom cap & top cap
    faces.append([i for i in range(segments-1, -1, -1)])
    faces.append([i + segments for i in range(segments)])
    
    return create_mesh_object(name, verts, faces, material, location, (1,1,1), rotation)

def create_cone(name, location=(0,0,0), radius_bottom=1.0, radius_top=0.0, depth=2.0, segments=16, rotation=(0,0,0), material=None):
    verts = []
    # Bottom circle verts
    for i in range(segments):
        angle = 2 * math.pi * i / segments
        verts.append((radius_bottom * math.cos(angle), radius_bottom * math.sin(angle), -depth / 2.0))
    
    if radius_top > 0:
        for i in range(segments):
            angle = 2 * math.pi * i / segments
            verts.append((radius_top * math.cos(angle), radius_top * math.sin(angle), depth / 2.0))
        faces = []
        for i in range(segments):
            next_i = (i + 1) % segments
            faces.append((i, next_i, next_i + segments, i + segments))
        faces.append([i for i in range(segments-1, -1, -1)])
        faces.append([i + segments for i in range(segments)])
    else:
        # Single top vertex
        top_idx = segments
        verts.append((0, 0, depth / 2.0))
        faces = []
        for i in range(segments):
            next_i = (i + 1) % segments
            faces.append((i, next_i, top_idx))
        faces.append([i for i in range(segments-1, -1, -1)])

    return create_mesh_object(name, verts, faces, material, location, (1,1,1), rotation)

def create_prism(name, location=(0,0,0), radius=1.0, depth=2.0, sides=8, rotation=(0,0,0), material=None):
    return create_cylinder(name, location, radius, depth, sides, rotation, material)

def add_bevel_and_normals(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30)
    bev.harden_normals = True
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

# -------------------------------------------------------------
# SCENE GEOMETRY CONSTRUCTION
# -------------------------------------------------------------
def build_station(mats):
    all_bevel_objs = []

    # =========================================================
    # 1. TERRENO DE MAGMA Y LAVA
    # =========================================================
    # Basalt terrain ground
    ground = create_cube('Terrain_BasaltGround', location=(0, 0, -4.5), scale=(45.0, 45.0, 1.0), material=mats['Basalt'])
    
    # Lava trench bed (curved channel beneath front of station)
    lava_bed = create_cube('Terrain_LavaTrench', location=(0, -2.0, -4.4), scale=(14.0, 32.0, 0.4), material=mats['Lava'])
    lava_bed.rotation_euler[2] = math.radians(15)

    # Surrounding rocky basalt ridges
    for i in range(8):
        ang = i * (2 * math.pi / 8) + 0.3
        rx = 16.0 * math.cos(ang)
        ry = 16.0 * math.sin(ang)
        rock = create_cube(f'Terrain_BasaltRock_{i}', location=(rx, ry, -3.8), 
                           scale=(4.0 + i%3, 5.0 + i%2, 2.5), rotation=(0.1*i, 0.15*i, ang), material=mats['Basalt'])

    # =========================================================
    # 2. CORE CENTRAL OCTOGONAL & DOMO
    # =========================================================
    # Central octagonal core hull
    core_hull = create_prism('Core_OctagonalHull', location=(0, 0, 0.8), radius=3.2, depth=2.4, sides=8, material=mats['Dark'])
    all_bevel_objs.append(core_hull)

    # Core orange collar ring
    core_ring = create_prism('Core_OrangeRing', location=(0, 0, 1.95), radius=3.35, depth=0.3, sides=8, material=mats['Orange'])
    all_bevel_objs.append(core_ring)

    # Core faceted observation dome
    core_dome = create_prism('Core_FacetedGlassDome', location=(0, 0, 2.65), radius=2.2, depth=1.2, sides=8, material=mats['Glass'])
    all_bevel_objs.append(core_dome)

    # Dome top roof cap & sensor spike
    core_dome_cap = create_prism('Core_DomeCap', location=(0, 0, 3.3), radius=0.9, depth=0.15, sides=8, material=mats['Dark'])
    sensor_spike = create_cylinder('Core_SensorSpike', location=(0, 0, 3.7), radius=0.08, depth=0.7, segments=8, material=mats['Steel'])
    sensor_tip = create_cylinder('Core_SensorTip', location=(0, 0, 4.1), radius=0.12, depth=0.15, segments=8, material=mats['Cyan'])

    # Walkway grating around core
    walkway_grate = create_prism('Core_WalkwayGrate', location=(0, 0, -0.3), radius=4.2, depth=0.15, sides=8, material=mats['Steel'])
    walkway_rail = create_prism('Core_WalkwayRail', location=(0, 0, 0.2), radius=4.25, depth=0.8, sides=8, material=mats['Dark'])

    # =========================================================
    # 3. CHASIS EN CRUZ Y VIGAS CELOSÍA (LATTICE GIRDERS)
    # =========================================================
    # Main longitudinal central beam (front to back)
    main_beam = create_cube('Chassis_LongitudinalBeam', location=(0, 0, 0.2), scale=(1.8, 14.0, 1.2), material=mats['Steel'])
    all_bevel_objs.append(main_beam)

    # Main transverse cross beam (left to right outriggers)
    transverse_beam = create_cube('Chassis_TransverseBeam', location=(0, 0, 0.2), scale=(11.0, 1.8, 1.2), material=mats['Steel'])
    all_bevel_objs.append(transverse_beam)

    # Diagonal Lattice Structural Girders (4 corners connecting core to outrigger pods)
    pod_positions = [
        (-4.5, -3.2, "FL"),
        (4.5, -3.2, "FR"),
        (-4.5, 3.2, "RL"),
        (4.5, 3.2, "RR")
    ]

    for px, py, tag in pod_positions:
        # Diagonal strut
        dx = px / 2.0
        dy = py / 2.0
        dist = math.hypot(px, py)
        ang = math.atan2(py, px)
        strut = create_cube(f'Chassis_LatticeStrut_{tag}', location=(dx, dy, 0.4), scale=(dist*0.85, 0.45, 0.45), 
                            rotation=(0, 0, ang), material=mats['Steel'])
        
        # Hazard stripe structural panel on lattice connection
        hazard_panel = create_cube(f'Chassis_HazardPanel_{tag}', location=(dx*1.2, dy*1.2, 0.7), scale=(1.4, 0.8, 0.12),
                                   rotation=(0, 0, ang), material=mats['Hazard'])

    # =========================================================
    # 4. PODS LATERALES (OUTRIGGER PODS) & REPULSORES
    # =========================================================
    for px, py, tag in pod_positions:
        # Base pod octagonal body
        pod_body = create_prism(f'Pod_Body_{tag}', location=(px, py, 0.5), radius=1.6, depth=1.6, sides=8, material=mats['Dark'])
        all_bevel_objs.append(pod_body)

        # Pod top faceted glass dome / machinery cap
        if "F" in tag: # Forward pods have faceted glass domes
            pod_dome = create_prism(f'Pod_GlassDome_{tag}', location=(px, py, 1.45), radius=1.1, depth=0.7, sides=8, material=mats['Glass'])
            pod_bumper = create_prism(f'Pod_Bumper_{tag}', location=(px, py, 0.8), radius=1.75, depth=0.25, sides=8, material=mats['Orange'])
            all_bevel_objs.append(pod_bumper)
        else: # Rear pods have machinery vent tops + hazard stripes
            pod_mach = create_cube(f'Pod_Machinery_{tag}', location=(px, py, 1.45), scale=(2.0, 2.0, 0.6), material=mats['Orange'])
            pod_vent = create_cube(f'Pod_Vent_{tag}', location=(px, py, 1.8), scale=(1.4, 1.4, 0.2), material=mats['Hazard'])
            all_bevel_objs.append(pod_mach)

        # 4 Gravitational Repulsor Discs (underside of each pod)
        rep_base = create_cylinder(f'Repulsor_Base_{tag}', location=(px, py, -0.5), radius=1.4, depth=0.4, segments=16, material=mats['Dark'])
        rep_housing = create_cylinder(f'Repulsor_Housing_{tag}', location=(px, py, -0.75), radius=1.1, depth=0.2, segments=16, material=mats['Steel'])
        # Fiery Orange Emissive Ring (#FF5500, Strength 30.0)
        rep_ring = create_cylinder(f'Repulsor_EmissiveRing_{tag}', location=(px, py, -0.88), radius=0.9, depth=0.1, segments=16, material=mats['RepulsorGlow'])
        rep_core = create_cylinder(f'Repulsor_CoreNode_{tag}', location=(px, py, -0.92), radius=0.4, depth=0.12, segments=12, material=mats['Cyan'])

    # =========================================================
    # 5. PROA (POW COCKPIT) & DUAL TURRETS
    # =========================================================
    prow_y = -6.2
    # Main Angular Armored Cockpit Nose (Safety Orange #E66014)
    cockpit_hull = create_cube('Prow_CockpitHull', location=(0, prow_y, 0.9), scale=(2.8, 4.0, 1.8), material=mats['Orange'])
    cockpit_hull.rotation_euler[0] = math.radians(-12) # Slanted forward nose angle
    all_bevel_objs.append(cockpit_hull)

    # Cockpit slitted multi-pane window canopy (Tinted Glass #111820)
    window_main = create_cube('Prow_WindshieldMain', location=(0, prow_y - 1.2, 1.25), scale=(2.2, 1.2, 0.7), material=mats['Glass'])
    window_main.rotation_euler[0] = math.radians(-30)

    # Cockpit chin armor plate
    cockpit_chin = create_cube('Prow_CockpitChin', location=(0, prow_y - 0.8, 0.1), scale=(2.4, 2.6, 0.8), material=mats['Dark'])
    all_bevel_objs.append(cockpit_chin)

    # Twin Dual-Barreled Gun Turrets (under chin at left & right)
    turret_positions = [(-1.5, prow_y - 0.5, "Port"), (1.5, prow_y - 0.5, "Starboard")]
    for tx, ty, ttag in turret_positions:
        # Turret mount pivot base
        t_base = create_cylinder(f'Turret_Base_{ttag}', location=(tx, ty, -0.3), radius=0.55, depth=0.3, segments=12, material=mats['Dark'])
        t_housing = create_cube(f'Turret_Housing_{ttag}', location=(tx, ty - 0.2, -0.4), scale=(0.7, 0.9, 0.5), material=mats['Steel'])
        # Dual barrels
        b1 = create_cylinder(f'Turret_Barrel1_{ttag}', location=(tx - 0.18, ty - 0.85, -0.4), radius=0.08, depth=1.1, segments=8, rotation=(math.radians(90), 0, 0), material=mats['Dark'])
        b2 = create_cylinder(f'Turret_Barrel2_{ttag}', location=(tx + 0.18, ty - 0.85, -0.4), radius=0.08, depth=1.1, segments=8, rotation=(math.radians(90), 0, 0), material=mats['Dark'])
        # Barrel tip cyan sensors
        b1_tip = create_cylinder(f'Turret_Tip1_{ttag}', location=(tx - 0.18, ty - 1.42, -0.4), radius=0.09, depth=0.1, segments=8, rotation=(math.radians(90), 0, 0), material=mats['Cyan'])
        b2_tip = create_cylinder(f'Turret_Tip2_{ttag}', location=(tx + 0.18, ty - 1.42, -0.4), radius=0.09, depth=0.1, segments=8, rotation=(math.radians(90), 0, 0), material=mats['Cyan'])

    # =========================================================
    # 6. HERRAMIENTAS: TALADRO DE PLASMA (BABOR) Y GARRA (ESTRIBOR)
    # =========================================================
    # Port Side Plasma Drill (Babor, X = -2.8, Y = -7.5, Z = -1.2)
    drill_x, drill_y, drill_z = -2.8, -7.5, -1.2
    drill_arm = create_cube('Tool_DrillMountArm', location=(-2.0, -6.8, -0.5), scale=(1.2, 0.4, 0.4), material=mats['Steel'])
    drill_housing = create_cylinder('Tool_DrillHousing', location=(drill_x, drill_y, drill_z + 0.6), radius=0.7, depth=1.2, segments=12, material=mats['Dark'])
    
    # Conical spiral plasma drill bit
    drill_bit1 = create_cone('Tool_DrillCone1', location=(drill_x, drill_y, drill_z - 0.3), radius_bottom=0.65, radius_top=0.35, depth=0.8, segments=12, material=mats['Steel'])
    drill_bit2 = create_cone('Tool_DrillCone2', location=(drill_x, drill_y, drill_z - 0.9), radius_bottom=0.35, radius_top=0.05, depth=0.8, segments=10, material=mats['Dark'])
    drill_emitter = create_sphere_node = create_cylinder('Tool_DrillPlasmaCore', location=(drill_x, drill_y, drill_z - 1.32), radius=0.08, depth=0.15, segments=8, material=mats['Cyan'])

    # Starboard Side Mechanical Claw (Estribor, X = +2.8, Y = -7.5, Z = -1.2)
    claw_x, claw_y, claw_z = 2.8, -7.5, -1.2
    claw_arm = create_cube('Tool_ClawMountArm', location=(2.0, -6.8, -0.5), scale=(1.2, 0.4, 0.4), material=mats['Steel'])
    claw_wrist = create_cylinder('Tool_ClawWrist', location=(claw_x, claw_y, claw_z + 0.6), radius=0.6, depth=0.8, segments=12, material=mats['Dark'])
    claw_palm = create_prism('Tool_ClawPalm', location=(claw_x, claw_y, claw_z + 0.1), radius=0.5, depth=0.3, sides=6, material=mats['Steel'])

    # 3 articulated claw fingers
    for i in range(3):
        fang = i * (2 * math.pi / 3)
        fx = claw_x + 0.45 * math.cos(fang)
        fy = claw_y + 0.45 * math.sin(fang)
        finger1 = create_cube(f'Tool_ClawFingerUpper_{i}', location=(fx, fy, claw_z - 0.3), scale=(0.14, 0.14, 0.6), 
                              rotation=(0.35*math.sin(fang), -0.35*math.cos(fang), fang), material=mats['Orange'])
        finger2 = create_cube(f'Tool_ClawFingerTip_{i}', location=(fx*1.05, fy*1.05, claw_z - 0.75), scale=(0.10, 0.10, 0.5), 
                              rotation=(0.6*math.sin(fang), -0.6*math.cos(fang), fang), material=mats['Dark'])

    # =========================================================
    # 7. GRÚA INDUSTRIAL EN EL TECHO (ROOF CRANE)
    # =========================================================
    crane_y = -3.2
    crane_base = create_cylinder('Roof_CraneTurretBase', location=(0, crane_y, 2.0), radius=0.6, depth=0.4, segments=12, material=mats['Dark'])
    crane_hinge = create_cube('Roof_CraneHinge', location=(0, crane_y, 2.3), scale=(0.5, 0.6, 0.4), material=mats['Steel'])
    
    # Orange lattice crane boom angled outward/downward
    crane_boom = create_cube('Roof_CraneBoomArm', location=(0, crane_y - 1.5, 2.8), scale=(0.35, 3.2, 0.35), material=mats['Orange'])
    crane_boom.rotation_euler[0] = math.radians(20) # Angled boom
    all_bevel_objs.append(crane_boom)

    # Winch pulley wheel
    winch_pulley = create_cylinder('Roof_CraneWinchPulley', location=(0, crane_y - 2.9, 2.3), radius=0.3, depth=0.15, segments=12, rotation=(0, math.radians(90), 0), material=mats['Dark'])
    
    # Winch tension cable dropping down to lava trench
    winch_cable = create_cylinder('Roof_CraneTensionCable', location=(0, crane_y - 2.9, -0.6), radius=0.04, depth=5.6, segments=6, material=mats['Steel'])
    
    # Dangling 4-pronged mechanical grapple claw at cable end
    grapple_hub = create_cylinder('Roof_CraneGrappleHub', location=(0, crane_y - 2.9, -3.4), radius=0.25, depth=0.2, segments=8, material=mats['Dark'])
    for i in range(4):
        gang = i * (math.pi / 2)
        gx = 0.2 * math.cos(gang)
        gy = crane_y - 2.9 + 0.2 * math.sin(gang)
        gprong = create_cube(f'Roof_CraneGrappleProng_{i}', location=(gx, gy, -3.6), scale=(0.06, 0.06, 0.3), 
                             rotation=(0.4*math.sin(gang), -0.4*math.cos(gang), gang), material=mats['Orange'])

    # =========================================================
    # 8. POPA Y DISIPACIÓN: 5 ALETAS Y TOBERAS
    # =========================================================
    aft_y = 5.2
    aft_hull = create_cube('Aft_PowerBlock', location=(0, aft_y, 0.9), scale=(3.4, 4.0, 1.8), material=mats['Dark'])
    all_bevel_objs.append(aft_hull)

    aft_upper_housing = create_cube('Aft_UpperHousing', location=(0, aft_y, 1.9), scale=(2.8, 3.2, 0.6), material=mats['Orange'])
    all_bevel_objs.append(aft_upper_housing)

    # 5 Parallel Vertical Cooling Fins (5 Aletas verticales disipadoras de calor)
    fin_x_positions = [-1.6, -0.8, 0.0, 0.8, 1.6]
    for idx, fx in enumerate(fin_x_positions):
        fin = create_cube(f'Aft_CoolingFin_{idx+1}', location=(fx, aft_y, 2.8), scale=(0.08, 2.8, 1.2), material=mats['Steel'])
        all_bevel_objs.append(fin)

    # 2 Main Engine Nozzles (Toberas principales de motor traseras)
    engine_positions = [(-1.5, aft_y + 2.2, "Left"), (1.5, aft_y + 2.2, "Right")]
    for ex, ey, etag in engine_positions:
        nozzle_casing = create_cylinder(f'Engine_NozzleCasing_{etag}', location=(ex, ey, 0.8), radius=0.75, depth=1.4, segments=16, rotation=(math.radians(90), 0, 0), material=mats['Dark'])
        nozzle_ring = create_cylinder(f'Engine_NozzleRing_{etag}', location=(ex, ey + 0.5, 0.8), radius=0.82, depth=0.2, segments=16, rotation=(math.radians(90), 0, 0), material=mats['Steel'])
        nozzle_core = create_cylinder(f'Engine_NozzleEmissiveCore_{etag}', location=(ex, ey - 0.2, 0.8), radius=0.6, depth=0.2, segments=16, rotation=(math.radians(90), 0, 0), material=mats['EngineGlow'])

    # =========================================================
    # 9. TIRAS LED Y SENSORES CIAN (#00F0FF, Strength 15.0)
    # =========================================================
    # Cockpit LED strips
    led_prow_l = create_cube('LED_ProwStrip_Port', location=(-1.35, -6.2, 1.2), scale=(0.06, 3.2, 0.06), rotation=(-0.2, 0, 0), material=mats['Cyan'])
    led_prow_r = create_cube('LED_ProwStrip_Starboard', location=(1.35, -6.2, 1.2), scale=(0.06, 3.2, 0.06), rotation=(-0.2, 0, 0), material=mats['Cyan'])

    # Side Pod LED rings
    for px, py, tag in pod_positions:
        led_pod = create_prism(f'LED_PodRing_{tag}', location=(px, py, 1.1), radius=1.65, depth=0.06, sides=8, material=mats['Cyan'])

    # Core rim LED ring
    led_core = create_prism('LED_CoreRim', location=(0, 0, 2.05), radius=3.25, depth=0.06, sides=8, material=mats['Cyan'])

    # =========================================================
    # 10. APLICAR BEVEL MODIFIER A TODAS LAS PIEZAS PRINCIPALES
    # =========================================================
    for obj in all_bevel_objs:
        add_bevel_and_normals(obj, width=0.04, segments=3)

# -------------------------------------------------------------
# LIGHTING & CAMERA SETUP
# -------------------------------------------------------------
def setup_lighting():
    # Key Sun Light (Warm studio key light)
    sun_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.94, 0.88)
    sun_obj = bpy.data.objects.new("Sun_Key", sun_data)
    sun_obj.location = (15.0, -15.0, 20.0)
    sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))
    bpy.context.scene.collection.objects.link(sun_obj)

    # Cool Fill Light
    fill_data = bpy.data.lights.new(name="Fill_Cool", type='SUN')
    fill_data.energy = 1.8
    fill_data.color = (0.7, 0.85, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cool", fill_data)
    fill_obj.location = (-15.0, 10.0, 15.0)
    fill_obj.rotation_euler = (math.radians(60), math.radians(-30), math.radians(120))
    bpy.context.scene.collection.objects.link(fill_obj)

    # Lava Underbelly Warm Point Light
    lava_light_data = bpy.data.lights.new(name="Lava_Underglow", type='POINT')
    lava_light_data.energy = 800.0
    lava_light_data.color = (1.0, 0.3, 0.05)
    lava_light_obj = bpy.data.objects.new("Lava_Underglow", lava_light_data)
    lava_light_obj.location = (0.0, -3.0, -2.5)
    bpy.context.scene.collection.objects.link(lava_light_obj)

def setup_camera():
    # Camera 3/4 isometric en (18.0, -22.0, 14.0) apuntando a (0, 0, 1.0)
    cam_data = bpy.data.cameras.new(name="Camera_Isometric")
    cam_obj = bpy.data.objects.new("Camera_Isometric", cam_data)
    cam_obj.location = (18.0, -22.0, 14.0)
    
    # Point at (0, 0, 1.0)
    target = mathutils.Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    cam_data.lens = 50 # Standard isometric lens
    
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj

# -------------------------------------------------------------
# RENDER & EXPORT PIPELINE
# -------------------------------------------------------------
def configure_render():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    
    # Configure Cycles for high quality fast background render
    cycles = scene.cycles
    cycles.samples = 128
    cycles.use_denoising = True
    cycles.denoiser = 'OPENIMAGEDENOISE'
    
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

def main():
    print("=== Starting Sci-Fi Heavy Control Station Generation ===")
    clean_scene()
    mats = create_materials()
    build_station(mats)
    setup_lighting()
    setup_camera()
    configure_render()

    # Render Preview PNG
    preview_path = r"E:\naves mmo\blender\scifi_heavy_control_station_preview.png"
    bpy.context.scene.render.filepath = preview_path
    print(f"Rendering studio preview image to: {preview_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    # Export GLB Model
    glb_path = r"E:\naves mmo\client\assets\scifi_heavy_control_station.glb"
    print(f"Exporting GLB model to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_apply=True
    )
    print("GLB export complete!")
    print("=== All tasks completed successfully! ===")

if __name__ == '__main__':
    main()
