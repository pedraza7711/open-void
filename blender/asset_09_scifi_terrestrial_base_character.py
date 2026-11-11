import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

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
    if not obj or obj.type != 'MESH':
        return
    bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel_mod.width = width
    bevel_mod.segments = segments
    bevel_mod.limit_method = 'ANGLE'
    bevel_mod.angle_limit = math.radians(30)
    bevel_mod.harden_normals = True
    
    wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn_mod.keep_sharp = True

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    output = nodes.new('ShaderNodeOutputMaterial')
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    output.location = (400, 0)
    bsdf.location = (0, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    mapping.inputs['Scale'].default_value = Vector((10.0, 10.0, 10.0))
    
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 6.0
    wave.inputs['Distortion'].default_value = 0.0
    wave.inputs['Detail'].default_value = 0.0
    
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#F4C430") # Safety Yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#1A1A1A") # Dark Charcoal
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    
    bsdf.inputs['Metallic'].default_value = 0.25
    bsdf.inputs['Roughness'].default_value = 0.35
    return mat

def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35):
    base_color = srgb_to_linear(base_color_hex)
    bsdf.inputs['Base Color'].default_value = base_color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    tex_noise.inputs['Scale'].default_value = 120.0
    tex_noise.inputs['Detail'].default_value = 4.0
    
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.05
    bump.inputs['Distance'].default_value = 0.01
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

def create_materials():
    mats = {}
    
    # 1. Industrial Orange (#E65C1E)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#E65C1E", metallic=0.25, roughness=0.35)
    mats['orange'] = mat_orange

    # 2. Graphite Steel (#2B2F33)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteSteel")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#2B2F33", metallic=0.85, roughness=0.28)
    mats['graphite'] = mat_graphite

    # 3. Foundation Concrete (#68696B)
    mat_concrete = bpy.data.materials.new(name="Mat_FoundationConcrete")
    mat_concrete.use_nodes = True
    nodes = mat_concrete.node_tree.nodes
    links = mat_concrete.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#68696B", metallic=0.08, roughness=0.75)
    mats['concrete'] = mat_concrete

    # 4. Yellow Safety / Tanks (#F4C430)
    mat_yellow = bpy.data.materials.new(name="Mat_YellowSafety")
    mat_yellow.use_nodes = True
    nodes = mat_yellow.node_tree.nodes
    links = mat_yellow.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#F4C430", metallic=0.2, roughness=0.32)
    mats['yellow'] = mat_yellow

    # 5. Hazard Stripes
    mats['hazard'] = create_hazard_stripe_material("Mat_HazardStripes")

    # 6. Translucent Dome Glass
    mat_glass = bpy.data.materials.new(name="Mat_DomeGlass")
    mat_glass.use_nodes = True
    bsdf = mat_glass.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#C0E8FF", alpha=0.45)
    bsdf.inputs['Metallic'].default_value = 0.05
    bsdf.inputs['Roughness'].default_value = 0.12
    if 'Transmission Weight' in bsdf.inputs:
        bsdf.inputs['Transmission Weight'].default_value = 0.85
    if 'Alpha' in bsdf.inputs:
        bsdf.inputs['Alpha'].default_value = 0.45
    mat_glass.blend_method = 'BLEND' if hasattr(mat_glass, 'blend_method') else 'BLEND'
    mats['glass'] = mat_glass

    # 7. Cyan Emissive LED (#00FFFF, Strength 15.0)
    mat_cyan = bpy.data.materials.new(name="Mat_CyanLED")
    mat_cyan.use_nodes = True
    bsdf = mat_cyan.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#00FFFF")
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#00FFFF")
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 15.0
    mats['cyan_led'] = mat_cyan

    # 8. Warm Interior Illumination (#FFB443, Strength 12.0)
    mat_warm = bpy.data.materials.new(name="Mat_WarmInterior")
    mat_warm.use_nodes = True
    bsdf = mat_warm.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#FFB443")
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#FFB443")
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 12.0
    mats['warm_led'] = mat_warm

    # 9. Refinery Steel (#5A626A)
    mat_steel = bpy.data.materials.new(name="Mat_RefinerySteel")
    mat_steel.use_nodes = True
    bsdf = mat_steel.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#5A626A")
    bsdf.inputs['Metallic'].default_value = 0.9
    bsdf.inputs['Roughness'].default_value = 0.25
    mats['steel'] = mat_steel

    # 10. Red Signal Beacon (#FF1E1E)
    mat_red = bpy.data.materials.new(name="Mat_RedBeacon")
    mat_red.use_nodes = True
    bsdf = mat_red.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#FF1E1E")
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = srgb_to_linear("#FF1E1E")
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 15.0
    mats['red_beacon'] = mat_red

    # 11. Dark Ground Disc
    mat_ground = bpy.data.materials.new(name="Mat_StudioGround")
    mat_ground.use_nodes = True
    bsdf = mat_ground.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = srgb_to_linear("#121417")
    bsdf.inputs['Roughness'].default_value = 0.8
    mats['studio_ground'] = mat_ground

    return mats

def build_base_plinth_and_walkways(mats):
    """ Build main concrete foundation plinth, deck platforms, ramps and cyan walkway lighting """
    # 1. Main Octagonal Base Plinth
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=11.0, depth=0.8, location=(0, 0, 0.4))
    plinth = bpy.context.active_object
    plinth.name = "Foundation_Plinth_Main"
    plinth.data.materials.append(mats['concrete'])
    apply_bevel_and_weighted_normals(plinth, width=0.05, segments=3)

    # Secondary Plinth Step
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=9.5, depth=0.4, location=(0, 0, 1.0))
    plinth2 = bpy.context.active_object
    plinth2.name = "Foundation_Plinth_Step"
    plinth2.data.materials.append(mats['concrete'])
    apply_bevel_and_weighted_normals(plinth2, width=0.04, segments=3)

    # Corner Support Blocks
    for i in range(8):
        angle = i * (math.pi / 4)
        px = math.cos(angle) * 10.2
        py = math.sin(angle) * 10.2
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 0.4))
        pillar = bpy.context.active_object
        pillar.name = f"Plinth_CornerBlock_{i}"
        pillar.scale = Vector((0.8, 0.8, 0.8))
        pillar.data.materials.append(mats['graphite'])
        apply_bevel_and_weighted_normals(pillar, width=0.03)

        # Small cyan LED cap on each pillar
        bpy.ops.mesh.primitive_cylinder_add(radius=0.15, depth=0.1, location=(px, py, 0.85))
        led = bpy.context.active_object
        led.name = f"Plinth_LED_{i}"
        led.data.materials.append(mats['cyan_led'])

    # Perimeter LED Trim Ring around Deck
    bpy.ops.mesh.primitive_torus_add(major_radius=9.55, minor_radius=0.06, major_segments=32, location=(0, 0, 1.2))
    trim = bpy.context.active_object
    trim.name = "Deck_Perimeter_CyanRing"
    trim.data.materials.append(mats['cyan_led'])

    # Main Ground Access Ramp
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -9.8, 0.5))
    ramp = bpy.context.active_object
    ramp.name = "Plinth_GroundRamp"
    ramp.scale = Vector((3.5, 4.0, 0.3))
    ramp.rotation_euler = (math.radians(-12), 0, 0)
    ramp.data.materials.append(mats['concrete'])
    apply_bevel_and_weighted_normals(ramp, width=0.04)

    # Ramp Hazard Side Rails
    for side in [-1.85, 1.85]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, -9.8, 0.75))
        rail = bpy.context.active_object
        rail.name = "Ramp_SideRail"
        rail.scale = Vector((0.2, 3.8, 0.4))
        rail.rotation_euler = (math.radians(-12), 0, 0)
        rail.data.materials.append(mats['orange'])
        apply_bevel_and_weighted_normals(rail, width=0.02)

def build_hab_dome_and_interior(mats):
    """ Build main translucent geodesic hab dome, interior core, warm lights, and secondary observation dome """
    # 1. Main Dome Interior Floor & Core Structure
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=4.2, depth=0.2, location=(-2.5, -1.0, 1.3))
    floor = bpy.context.active_object
    floor.name = "HabDome_InteriorFloor"
    floor.data.materials.append(mats['graphite'])

    # Central Core Column
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.6, depth=3.2, location=(-2.5, -1.0, 2.8))
    core = bpy.context.active_object
    core.name = "HabDome_CentralCore"
    core.data.materials.append(mats['orange'])
    apply_bevel_and_weighted_normals(core, width=0.03)

    # Core Terminal Consoles & Monitors
    for angle in [0, 90, 180, 270]:
        rad = math.radians(angle)
        cx = -2.5 + math.cos(rad) * 1.5
        cy = -1.0 + math.sin(rad) * 1.5
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, 2.0))
        console = bpy.context.active_object
        console.name = f"HabDome_Console_{angle}"
        console.scale = Vector((0.6, 0.8, 0.7))
        console.rotation_euler = (0, 0, rad)
        console.data.materials.append(mats['graphite'])
        apply_bevel_and_weighted_normals(console, width=0.02)

        # Monitor Screen (Glowing Warm/Cyan)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, 2.45))
        screen = bpy.context.active_object
        screen.name = f"HabDome_Screen_{angle}"
        screen.scale = Vector((0.4, 0.6, 0.25))
        screen.rotation_euler = (0, 0, rad)
        screen.data.materials.append(mats['warm_led'] if angle % 180 == 0 else mats['cyan_led'])

    # Interior Warm Lighting Sources (Point lights inside dome)
    light_data = bpy.data.lights.new(name="Dome_Interior_Light", type='POINT')
    light_data.energy = 800.0
    light_data.color = (1.0, 0.706, 0.263) # #FFB443
    light_data.shadow_soft_size = 1.5
    light_obj = bpy.data.objects.new(name="Dome_Interior_Light", object_data=light_data)
    bpy.context.scene.collection.objects.link(light_obj)
    light_obj.location = (-2.5, -1.0, 3.5)

    # 2. Main Geodesic Translucent Glass Dome
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=4.5, location=(-2.5, -1.0, 1.2))
    dome = bpy.context.active_object
    dome.name = "HabDome_GlassShell"
    # Cut bottom half of icosphere
    bm = bmesh.new()
    bm.from_mesh(dome.data)
    to_delete = [v for v in bm.verts if v.co.z < 0.0]
    bmesh.ops.delete(bm, geom=to_delete, context='VERTS')
    bm.to_mesh(dome.data)
    bm.free()
    dome.data.materials.append(mats['glass'])

    # Titanium Exoskeleton Ribs/Struts for Main Dome
    for i in range(6):
        rot_z = i * (math.pi / 3)
        bpy.ops.mesh.primitive_torus_add(major_radius=4.52, minor_radius=0.08, major_segments=32, location=(-2.5, -1.0, 1.2))
        rib = bpy.context.active_object
        rib.name = f"HabDome_TitaniumRib_{i}"
        rib.rotation_euler = (math.radians(90), 0, rot_z)
        rib.data.materials.append(mats['graphite'])

    # Titanium Base Collar Ring
    bpy.ops.mesh.primitive_torus_add(major_radius=4.52, minor_radius=0.12, major_segments=32, location=(-2.5, -1.0, 1.2))
    collar = bpy.context.active_object
    collar.name = "HabDome_CollarRing"
    collar.data.materials.append(mats['orange'])

    # Dome Top Spire Apex
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.4, radius2=0.05, depth=1.2, location=(-2.5, -1.0, 5.8))
    spire = bpy.context.active_object
    spire.name = "HabDome_TopSpire"
    spire.data.materials.append(mats['graphite'])
    apply_bevel_and_weighted_normals(spire, width=0.02)

    # 3. Pressurized Corridor Connector to Secondary Dome
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.9, depth=3.2, location=(-5.8, 1.8, 2.2))
    corr = bpy.context.active_object
    corr.name = "Corridor_AirlockTube"
    corr.rotation_euler = (math.radians(90), 0, math.radians(-50))
    corr.data.materials.append(mats['graphite'])
    apply_bevel_and_weighted_normals(corr, width=0.03)

    # Corridor Cyan LED Trim Rings
    for pos_f in [-1.0, 0.0, 1.0]:
        cx = -5.8 + pos_f * 0.8 * math.cos(math.radians(40))
        cy = 1.8 + pos_f * 0.8 * math.sin(math.radians(40))
        bpy.ops.mesh.primitive_torus_add(major_radius=0.95, minor_radius=0.05, location=(cx, cy, 2.2))
        c_led = bpy.context.active_object
        c_led.name = f"Corridor_LED_{pos_f}"
        c_led.rotation_euler = (math.radians(90), 0, math.radians(-50))
        c_led.data.materials.append(mats['cyan_led'])

    # 4. Secondary Observation Dome
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=2.2, location=(-7.5, 3.2, 1.2))
    dome2 = bpy.context.active_object
    dome2.name = "ObsDome_GlassShell"
    bm = bmesh.new()
    bm.from_mesh(dome2.data)
    to_delete = [v for v in bm.verts if v.co.z < 0.0]
    bmesh.ops.delete(bm, geom=to_delete, context='VERTS')
    bm.to_mesh(dome2.data)
    bm.free()
    dome2.data.materials.append(mats['glass'])

    # Secondary Dome Base Ring & Warm Interior Light
    bpy.ops.mesh.primitive_torus_add(major_radius=2.22, minor_radius=0.08, location=(-7.5, 3.2, 1.2))
    ring2 = bpy.context.active_object
    ring2.name = "ObsDome_BaseRing"
    ring2.data.materials.append(mats['orange'])

    light_data2 = bpy.data.lights.new(name="ObsDome_Light", type='POINT')
    light_data2.energy = 350.0
    light_data2.color = (1.0, 0.706, 0.263)
    light_obj2 = bpy.data.objects.new(name="ObsDome_Light", object_data=light_data2)
    bpy.context.scene.collection.objects.link(light_obj2)
    light_obj2.location = (-7.5, 3.2, 2.4)

def build_support_module(mats):
    """ Build Support & Air/Life Support Main Module with Hangar Door and Hazard Stripes """
    # Main Hull Block
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.5, 2.0, 3.2))
    hull = bpy.context.active_object
    hull.name = "SupportModule_MainHull"
    hull.scale = Vector((6.5, 5.5, 3.8))
    hull.data.materials.append(mats['graphite'])
    apply_bevel_and_weighted_normals(hull, width=0.06, segments=3)

    # Module Upper Roof Plating (Orange Accent)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.5, 2.0, 5.25))
    roof = bpy.context.active_object
    roof.name = "SupportModule_RoofPlate"
    roof.scale = Vector((6.1, 5.1, 0.4))
    roof.data.materials.append(mats['orange'])
    apply_bevel_and_weighted_normals(roof, width=0.04)

    # Armored Hangar Blast Door (Recessed in Module Front Y = -0.7)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.5, -0.7, 2.8))
    door_frame = bpy.context.active_object
    door_frame.name = "Hangar_DoorFrame"
    door_frame.scale = Vector((3.6, 0.4, 2.6))
    door_frame.data.materials.append(mats['steel'])
    apply_bevel_and_weighted_normals(door_frame, width=0.04)

    # Inner Door Panels with 45° Hazard Stripes
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.5, -0.85, 2.8))
    door = bpy.context.active_object
    door.name = "Hangar_HazardDoor"
    door.scale = Vector((3.2, 0.2, 2.2))
    door.data.materials.append(mats['hazard'])
    apply_bevel_and_weighted_normals(door, width=0.03)

    # Door Top Cyan Warning Light Strip
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.5, -0.92, 4.0))
    door_led = bpy.context.active_object
    door_led.name = "Hangar_DoorLED"
    door_led.scale = Vector((3.0, 0.15, 0.15))
    door_led.data.materials.append(mats['cyan_led'])

def build_dissipation_towers(mats):
    """ Build 4 Vertical Life Support & Dissipation Towers with Cooling Fins """
    tower_coords = [
        ( 5.2,  4.2), # Rear Right
        (-0.2,  4.2), # Rear Left
        ( 5.2, -0.2), # Front Right
        (-0.2, -0.2), # Front Left
    ]
    for i, (tx, ty) in enumerate(tower_coords):
        # Main Tower Shaft
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.7, depth=5.5, location=(tx, ty, 4.0))
        tower = bpy.context.active_object
        tower.name = f"DissipationTower_Shaft_{i}"
        tower.data.materials.append(mats['graphite'])
        apply_bevel_and_weighted_normals(tower, width=0.03)

        # Cooling Fins (Stack of 5 rings)
        for f in range(5):
            fz = 2.2 + f * 0.7
            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.9, depth=0.1, location=(tx, ty, fz))
            fin = bpy.context.active_object
            fin.name = f"DissipationTower_Fin_{i}_{f}"
            fin.data.materials.append(mats['steel'])
            apply_bevel_and_weighted_normals(fin, width=0.01)

        # Top Vented Exhaust Cap
        bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.85, radius2=0.5, depth=0.8, location=(tx, ty, 7.15))
        cap = bpy.context.active_object
        cap.name = f"DissipationTower_Cap_{i}"
        cap.data.materials.append(mats['orange'])
        apply_bevel_and_weighted_normals(cap, width=0.02)

        # Status Indicator LED Ring
        bpy.ops.mesh.primitive_torus_add(major_radius=0.72, minor_radius=0.05, location=(tx, ty, 6.7))
        led_ring = bpy.context.active_object
        led_ring.name = f"DissipationTower_LED_{i}"
        led_ring.data.materials.append(mats['cyan_led'])

def build_pressurized_tanks(mats):
    """ Build 3 Yellow Pressurized Gas/Fuel Tanks with Steel Bands & Pipe Connections """
    tank_offsets = [-1.4, 0.0, 1.4]
    for i, y_off in enumerate(tank_offsets):
        tx = 6.1
        ty = 2.0 + y_off
        tz = 2.2
        # Main Yellow Tank Body
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.6, depth=2.8, location=(tx, ty, tz))
        tank = bpy.context.active_object
        tank.name = f"PressurizedTank_Yellow_{i}"
        tank.rotation_euler = (math.radians(90), 0, 0)
        tank.data.materials.append(mats['yellow'])
        apply_bevel_and_weighted_normals(tank, width=0.04)

        # Domed Ends
        for end_sign in [-1, 1]:
            bpy.ops.mesh.primitive_uv_sphere_add(radius=0.6, location=(tx, ty + end_sign * 1.4, tz))
            end_cap = bpy.context.active_object
            end_cap.name = f"PressurizedTank_EndCap_{i}_{end_sign}"
            end_cap.scale = Vector((1.0, 0.5, 1.0))
            end_cap.data.materials.append(mats['yellow'])

        # Steel Mounting Bands (2 per tank)
        for b_sign in [-0.7, 0.7]:
            bpy.ops.mesh.primitive_torus_add(major_radius=0.62, minor_radius=0.04, location=(tx, ty + b_sign, tz))
            band = bpy.context.active_object
            band.name = f"PressurizedTank_Band_{i}_{b_sign}"
            band.rotation_euler = (math.radians(90), 0, 0)
            band.data.materials.append(mats['steel'])

        # Connecting Pipe Manifold into Module Wall
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.08, depth=0.8, location=(tx - 0.4, ty, tz))
        p_conn = bpy.context.active_object
        p_conn.name = f"PressurizedTank_PipeConn_{i}"
        p_conn.rotation_euler = (0, math.radians(90), 0)
        p_conn.data.materials.append(mats['steel'])

def build_rear_radiators_and_u_tubes(mats):
    """ Build 2 Rear Heat Dissipation Radiators with U-Tube Heat Exchange Ducts """
    for i, rx in enumerate([0.8, 4.2]):
        # Radiator Grille Frame
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, 4.9, 3.4))
        rad = bpy.context.active_object
        rad.name = f"RearRadiator_Frame_{i}"
        rad.scale = Vector((1.6, 0.4, 2.5))
        rad.data.materials.append(mats['graphite'])
        apply_bevel_and_weighted_normals(rad, width=0.03)

        # Radiator Cooling Fins
        for fin_idx in range(6):
            fz = 2.4 + fin_idx * 0.35
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, 5.0, fz))
            r_fin = bpy.context.active_object
            r_fin.name = f"RearRadiator_Fin_{i}_{fin_idx}"
            r_fin.scale = Vector((1.4, 0.25, 0.08))
            r_fin.data.materials.append(mats['steel'])

        # U-Tube Heat Exchange Conduits connecting Radiator to Hull
        for u_idx in range(2):
            uz = 2.6 + u_idx * 1.2
            # Curved U-Tube Torus segment
            bpy.ops.mesh.primitive_torus_add(major_radius=0.35, minor_radius=0.08, location=(rx, 5.2, uz))
            u_pipe = bpy.context.active_object
            u_pipe.name = f"Radiator_UTube_{i}_{u_idx}"
            u_pipe.rotation_euler = (0, math.radians(90), 0)
            u_pipe.data.materials.append(mats['steel'])

def build_helipad_and_rovers(mats):
    """ Build Elevated Octagonal Landing Pad with Access Ramp and 2 Parked 6x6 Exploration Rovers """
    # 1. Elevated Octagonal Helipad Deck
    pad_center = Vector((-6.5, -6.0, 2.4))
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.2, depth=0.4, location=pad_center)
    pad = bpy.context.active_object
    pad.name = "Helipad_OctagonalDeck"
    pad.data.materials.append(mats['concrete'])
    apply_bevel_and_weighted_normals(pad, width=0.05, segments=3)

    # Steel Under-Deck Support Legs (8 Pillars)
    for i in range(8):
        ang = i * (math.pi / 4)
        lx = pad_center.x + math.cos(ang) * 3.6
        ly = pad_center.y + math.sin(ang) * 3.6
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.2, depth=2.4, location=(lx, ly, 1.2))
        leg = bpy.context.active_object
        leg.name = f"Helipad_SupportLeg_{i}"
        leg.data.materials.append(mats['steel'])
        apply_bevel_and_weighted_normals(leg, width=0.02)

    # Helipad High-Contrast Yellow Border & "H" Marking
    bpy.ops.mesh.primitive_torus_add(major_radius=4.05, minor_radius=0.1, major_segments=8, location=(pad_center.x, pad_center.y, 2.62))
    pad_border = bpy.context.active_object
    pad_border.name = "Helipad_YellowBorder"
    pad_border.data.materials.append(mats['yellow'])

    # Helipad Center "H" Emblem
    # Left bar
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(pad_center.x - 0.8, pad_center.y, 2.62))
    h_l = bpy.context.active_object
    h_l.scale = Vector((0.3, 1.8, 0.04))
    h_l.data.materials.append(mats['yellow'])
    # Right bar
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(pad_center.x + 0.8, pad_center.y, 2.62))
    h_r = bpy.context.active_object
    h_r.scale = Vector((0.3, 1.8, 0.04))
    h_r.data.materials.append(mats['yellow'])
    # Center crossbar
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(pad_center.x, pad_center.y, 2.62))
    h_c = bpy.context.active_object
    h_c.scale = Vector((1.6, 0.3, 0.04))
    h_c.data.materials.append(mats['yellow'])

    # Perimeter Cyan Approach Lights (8 Lights)
    for i in range(8):
        ang = i * (math.pi / 4)
        px = pad_center.x + math.cos(ang) * 4.1
        py = pad_center.y + math.sin(ang) * 4.1
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.12, depth=0.15, location=(px, py, 2.68))
        pad_led = bpy.context.active_object
        pad_led.name = f"Helipad_CyanLED_{i}"
        pad_led.data.materials.append(mats['cyan_led'])

    # Helipad Access Ramp connecting to main plinth deck
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-3.8, -4.5, 1.8))
    h_ramp = bpy.context.active_object
    h_ramp.name = "Helipad_AccessRamp"
    h_ramp.scale = Vector((2.8, 1.4, 0.25))
    h_ramp.rotation_euler = (0, math.radians(22), math.radians(28))
    h_ramp.data.materials.append(mats['steel'])
    apply_bevel_and_weighted_normals(h_ramp, width=0.03)

    # 2. Parked 6x6 Exploration Rovers
    rover_configs = [
        # Rover 1 on Helipad deck
        {"pos": Vector((-7.2, -5.2, 2.85)), "rot_z": math.radians(35), "name": "Rover_Alpha_6x6"},
        # Rover 2 near ramp on plinth deck
        {"pos": Vector((-1.8, -6.5, 1.4)), "rot_z": math.radians(-40), "name": "Rover_Beta_6x6"}
    ]

    for r_cfg in rover_configs:
        rp = r_cfg["pos"]
        rz = r_cfg["rot_z"]
        rname = r_cfg["name"]

        # Rover Main Chassis Block
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=rp)
        r_chassis = bpy.context.active_object
        r_chassis.name = f"{rname}_Chassis"
        r_chassis.scale = Vector((1.6, 0.9, 0.45))
        r_chassis.rotation_euler = (0, 0, rz)
        r_chassis.data.materials.append(mats['orange'])
        apply_bevel_and_weighted_normals(r_chassis, width=0.03)

        # Cockpit Visor / Cabin
        # Local forward offset
        fw_x = math.cos(rz) * 0.3
        fw_y = math.sin(rz) * 0.3
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rp.x + fw_x, rp.y + fw_y, rp.z + 0.35))
        r_cab = bpy.context.active_object
        r_cab.name = f"{rname}_Cabin"
        r_cab.scale = Vector((0.9, 0.75, 0.4))
        r_cab.rotation_euler = (0, 0, rz)
        r_cab.data.materials.append(mats['graphite'])
        apply_bevel_and_weighted_normals(r_cab, width=0.02)

        # Glass Windshield
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rp.x + fw_x * 1.8, rp.y + fw_y * 1.8, rp.z + 0.4))
        r_glass = bpy.context.active_object
        r_glass.name = f"{rname}_Windshield"
        r_glass.scale = Vector((0.3, 0.65, 0.25))
        r_glass.rotation_euler = (0, math.radians(-20), rz)
        r_glass.data.materials.append(mats['cyan_led'])

        # 6 Heavy Off-Road Tires (3 per side)
        side_offsets = [-0.55, 0.55]
        length_offsets = [-0.65, 0.0, 0.65]

        for s_idx, s_off in enumerate(side_offsets):
            for l_idx, l_off in enumerate(length_offsets):
                # Calculate world position based on rotation
                tx = rp.x + math.cos(rz) * l_off - math.sin(rz) * s_off
                ty = rp.y + math.sin(rz) * l_off + math.cos(rz) * s_off
                tz = rp.z - 0.15

                bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.24, depth=0.18, location=(tx, ty, tz))
                tire = bpy.context.active_object
                tire.name = f"{rname}_Tire_{s_idx}_{l_idx}"
                tire.rotation_euler = (math.radians(90), 0, rz)
                tire.data.materials.append(mats['graphite'])
                apply_bevel_and_weighted_normals(tire, width=0.02)

                # Metallic Wheel Rim Hub
                bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.12, depth=0.2, location=(tx, ty, tz))
                rim = bpy.context.active_object
                rim.name = f"{rname}_Rim_{s_idx}_{l_idx}"
                rim.rotation_euler = (math.radians(90), 0, rz)
                rim.data.materials.append(mats['steel'])

        # Front Headlights (Cyan Emissive)
        hl_x = rp.x + math.cos(rz) * 0.85
        hl_y = rp.y + math.sin(rz) * 0.85
        for hl_s in [-0.3, 0.3]:
            hx = hl_x - math.sin(rz) * hl_s
            hy = hl_y + math.cos(rz) * hl_s
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.06, depth=0.08, location=(hx, hy, rp.z + 0.1))
            hl = bpy.context.active_object
            hl.name = f"{rname}_Headlight_{hl_s}"
            hl.rotation_euler = (0, math.radians(90), rz)
            hl.data.materials.append(mats['cyan_led'])

def build_comms_mast(mats):
    """ Build Telemetry & Antenna Mast with Parabolic Dish Antenna & Telemetry Coils """
    mast_base = Vector((2.5, 1.0, 5.4))

    # Lattice Mast Central Shaft
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.35, depth=6.0, location=(mast_base.x, mast_base.y, mast_base.z + 3.0))
    mast = bpy.context.active_object
    mast.name = "CommsMast_CentralShaft"
    mast.data.materials.append(mats['graphite'])
    apply_bevel_and_weighted_normals(mast, width=0.03)

    # Cross-Bracing Rings along Mast
    for rz_idx in range(5):
        rz_pos = mast_base.z + 0.8 + rz_idx * 1.0
        bpy.ops.mesh.primitive_torus_add(major_radius=0.42, minor_radius=0.05, location=(mast_base.x, mast_base.y, rz_pos))
        ring = bpy.context.active_object
        ring.name = f"CommsMast_BraceRing_{rz_idx}"
        ring.data.materials.append(mats['steel'])

    # Large Parabolic Dish Antenna (Oriented towards front/camera)
    dish_pos = Vector((mast_base.x - 0.8, mast_base.y - 0.8, mast_base.z + 4.5))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.8, location=dish_pos)
    dish = bpy.context.active_object
    dish.name = "CommsMast_ParabolicDish"
    dish.rotation_euler = (math.radians(-25), math.radians(-35), math.radians(-20))
    dish.scale = Vector((1.0, 0.3, 1.0))
    dish.data.materials.append(mats['steel'])

    # Dish Feed Horn Receiver Tip (Glowing Cyan)
    bpy.ops.mesh.primitive_cone_add(vertices=8, radius1=0.2, radius2=0.03, depth=0.8, location=(dish_pos.x + 0.4, dish_pos.y - 0.4, dish_pos.z + 0.4))
    feed = bpy.context.active_object
    feed.name = "CommsMast_DishFeedHorn"
    feed.rotation_euler = (math.radians(-25), math.radians(-35), math.radians(-20))
    feed.data.materials.append(mats['cyan_led'])

    # Omnidirectional Telemetry Spirals / Antennas
    for ant_idx in range(4):
        ang = ant_idx * (math.pi / 2.0)
        ax = mast_base.x + math.cos(ang) * 0.6
        ay = mast_base.y + math.sin(ang) * 0.6
        az = mast_base.z + 5.2
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.05, depth=2.2, location=(ax, ay, az))
        ant = bpy.context.active_object
        ant.name = f"CommsMast_TelemetrySpike_{ant_idx}"
        ant.data.materials.append(mats['steel'])

    # Top Warning Beacon Signal Light (Red Emissive)
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.3, location=(mast_base.x, mast_base.y, mast_base.z + 6.2))
    beacon = bpy.context.active_object
    beacon.name = "CommsMast_TopRedBeacon"
    beacon.data.materials.append(mats['red_beacon'])

def build_studio_environment():
    """ Configures studio ground floor disc, Key/Fill/Rim lighting and 3/4 isometric camera """
    # Studio Ground Disc
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=40.0, depth=0.2, location=(0, 0, -0.1))
    ground = bpy.context.active_object
    ground.name = "Studio_Ground"
    mat_ground = bpy.data.materials.get("Mat_StudioGround")
    if mat_ground:
        ground.data.materials.append(mat_ground)

    # 1. Key Light (High-Intensity Warm Sun/Area)
    key_data = bpy.data.lights.new(name="KeyLight", type='AREA')
    key_data.energy = 5500.0
    key_data.color = (1.0, 0.95, 0.88)
    key_data.size = 18.0
    key_obj = bpy.data.objects.new(name="KeyLight", object_data=key_data)
    bpy.context.scene.collection.objects.link(key_obj)
    key_obj.location = (20.0, -18.0, 22.0)
    key_obj.rotation_euler = (math.radians(40), math.radians(15), math.radians(40))

    # 2. Fill Light (Soft Cool Cyan Area Light)
    fill_data = bpy.data.lights.new(name="FillLight", type='AREA')
    fill_data.energy = 3800.0
    fill_data.color = (0.55, 0.85, 1.0)
    fill_data.size = 16.0
    fill_obj = bpy.data.objects.new(name="FillLight", object_data=fill_data)
    bpy.context.scene.collection.objects.link(fill_obj)
    fill_obj.location = (-22.0, -16.0, 16.0)
    fill_obj.rotation_euler = (math.radians(45), math.radians(-20), math.radians(120))

    # 3. Rim Light (Crisp High-Contrast Backlight)
    rim_data = bpy.data.lights.new(name="RimLight", type='AREA')
    rim_data.energy = 4200.0
    rim_data.color = (0.85, 0.95, 1.0)
    rim_data.size = 14.0
    rim_obj = bpy.data.objects.new(name="RimLight", object_data=rim_data)
    bpy.context.scene.collection.objects.link(rim_obj)
    rim_obj.location = (-14.0, 22.0, 18.0)
    rim_obj.rotation_euler = (math.radians(-45), math.radians(30), math.radians(-45))

    # 4. Studio Camera (3/4 Isometric Camera at (18.0, -22.0, 14.0) pointing to (0, 0, 3.2))
    cam_data = bpy.data.cameras.new(name="StudioCamera")
    cam_data.lens = 32.0
    cam_obj = bpy.data.objects.new(name="StudioCamera", object_data=cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)

    cam_pos = Vector((18.0, -22.0, 14.0))
    target_pos = Vector((0.0, 0.0, 3.2))
    cam_obj.location = cam_pos

    direction = target_pos - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    bpy.context.scene.camera = cam_obj

def setup_render_settings(output_png_path):
    """ Configures render engine settings for Cycles high-quality preview render """
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    if hasattr(scene, 'cycles'):
        scene.cycles.samples = 64
        scene.cycles.use_denoising = True
        scene.cycles.device = 'CPU'
        
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.filepath = output_png_path
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

def export_glb_file(glb_path):
    """ Exports all station 3D mesh objects to a clean GLB asset """
    bpy.ops.object.select_all(action='DESELECT')
    for obj in bpy.context.scene.objects:
        if obj.name not in ["Studio_Ground", "StudioCamera", "KeyLight", "FillLight", "RimLight", "Dome_Interior_Light", "ObsDome_Light"]:
            obj.select_set(True)
            
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True
    )
    print(f"GLB asset exported successfully to: {glb_path}")

def main():
    print("--- Starting Sci-Fi Terrestrial Base Character (Asset 09) 3D Generation ---")
    clean_scene()
    
    materials = create_materials()
    print("Materials created successfully.")

    # Build Base & Walkways
    build_base_plinth_and_walkways(materials)
    print("Base plinth and walkways built.")

    # Build Habitation Glass Domes & Interior
    build_hab_dome_and_interior(materials)
    print("Habitation glass domes and glowing interior built.")

    # Build Support Module & Hangar Door with Hazard Stripes
    build_support_module(materials)
    print("Support module and hazard hangar door built.")

    # Build Dissipation Towers
    build_dissipation_towers(materials)
    print("Dissipation towers built.")

    # Build Pressurized Fuel/Gas Tanks
    build_pressurized_tanks(mats=materials)
    print("Pressurized yellow tanks built.")

    # Build Rear Radiators & U-Tubes
    build_rear_radiators_and_u_tubes(materials)
    print("Rear radiators and U-tubes built.")

    # Build Helipad & 6x6 Rovers
    build_helipad_and_rovers(materials)
    print("Helipad and 6x6 rovers built.")

    # Build Comms Mast
    build_comms_mast(materials)
    print("Comms mast and dish antenna built.")

    # Build Studio Environment & Camera
    build_studio_environment()
    print("Studio environment, lighting and camera configured.")

    # Export paths
    preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_base_character_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_terrestrial_base_character.glb"

    setup_render_settings(preview_png_path)
    print("Rendering preview PNG in background mode...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)

    print("--- Asset 09 Generation Process Completed Successfully! ---")

if __name__ == "__main__":
    main()
