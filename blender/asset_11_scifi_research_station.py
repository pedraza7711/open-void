import bpy
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    """ Cleans up existing objects and creates a clean scene collection """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def hex_to_linear(hex_str):
    """ Converts hex color to Blender linear RGBA tuple """
    hex_str = hex_str.lstrip('#')
    r, g, b = [int(hex_str[i:i+2], 16) / 255.0 for i in (0, 2, 4)]
    def srgb_to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (srgb_to_lin(r), srgb_to_lin(g), srgb_to_lin(b), 1.0)

def apply_bevel_and_smooth(obj, bevel_width=0.04, segments=3):
    """ Applies smooth shading, Bevel modifier, and Weighted Normal for CAD AAA shading """
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.select_all(action='DESELECT')
    obj.select_set(True)
    
    if hasattr(obj.data, "polygons"):
        for poly in obj.data.polygons:
            poly.use_smooth = True
            
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = bevel_width
    bevel.segments = segments
    bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_materials():
    materials = {}
    
    # 1. Industrial Orange (#D7551D) with micro-noise PBR & edge wear
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_orange = hex_to_linear("#D7551D")
    
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 50.0
    if 'Detail' in tex_noise.inputs:
        tex_noise.inputs['Detail'].default_value = 4.0
        
    c_ramp = nodes.new(type='ShaderNodeValToRGB')
    c_ramp.color_ramp.elements[0].position = 0.3
    c_ramp.color_ramp.elements[0].color = (c_orange[0] * 0.8, c_orange[1] * 0.8, c_orange[2] * 0.8, 1.0)
    c_ramp.color_ramp.elements[1].position = 0.7
    c_ramp.color_ramp.elements[1].color = c_orange
    
    links.new(tex_noise.outputs['Factor'], c_ramp.inputs['Fac'])
    if 'Base Color' in bsdf.inputs:
        links.new(c_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.25
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.40
        
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.05
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['industrial_orange'] = mat_orange

    # 2. Steel Gray / Lattice Bridge (#2E3339)
    mat_steel = bpy.data.materials.new(name="Mat_SteelLattice")
    mat_steel.use_nodes = True
    nodes = mat_steel.node_tree.nodes
    links = mat_steel.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_steel = hex_to_linear("#2E3339")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_steel
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.85
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.35
    materials['steel_lattice'] = mat_steel

    # 3. Hazard Stripes Material (#F1C40F / #1C2833)
    mat_hazard = bpy.data.materials.new(name="Mat_HazardStripes")
    mat_hazard.use_nodes = True
    nodes = mat_hazard.node_tree.nodes
    links = mat_hazard.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45.0)
    mapping.inputs['Scale'].default_value[0] = 8.0
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if 'Scale' in wave.inputs:
        wave.inputs['Scale'].default_value = 12.0
    if 'Distortion' in wave.inputs:
        wave.inputs['Distortion'].default_value = 0.0
    
    c_ramp = nodes.new(type='ShaderNodeValToRGB')
    c_ramp.color_ramp.interpolation = 'CONSTANT'
    c_ramp.color_ramp.elements[0].position = 0.5
    c_ramp.color_ramp.elements[0].color = hex_to_linear("#1C2833") # Dark slate
    c_ramp.color_ramp.elements[1].position = 0.5
    c_ramp.color_ramp.elements[1].color = hex_to_linear("#F1C40F") # Hazard Yellow
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], c_ramp.inputs['Fac'])
    if 'Base Color' in bsdf.inputs:
        links.new(c_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.4
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.3
    materials['hazard_stripes'] = mat_hazard

    # 4. Geodesic Dome Cyan Glass & Interior Glow (#00E5FF)
    mat_dome_glass = bpy.data.materials.new(name="Mat_DomeGlass")
    mat_dome_glass.use_nodes = True
    nodes = mat_dome_glass.node_tree.nodes
    links = mat_dome_glass.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_cyan = hex_to_linear("#00E5FF")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (c_cyan[0] * 0.4 + 0.6, c_cyan[1] * 0.4 + 0.6, 1.0, 1.0)
    if 'Transmission' in bsdf.inputs:
        bsdf.inputs['Transmission'].default_value = 0.85
    elif 'Transmission Weight' in bsdf.inputs:
        bsdf.inputs['Transmission Weight'].default_value = 0.85
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.08
    if 'IOR' in bsdf.inputs:
        bsdf.inputs['IOR'].default_value = 1.45
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = c_cyan
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 1.8
    materials['dome_glass'] = mat_dome_glass

    # 5. Cyan LED / Scanner Glow (#00E5FF)
    mat_cyan_led = bpy.data.materials.new(name="Mat_CyanLED")
    mat_cyan_led.use_nodes = True
    nodes = mat_cyan_led.node_tree.nodes
    links = mat_cyan_led.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_cyan
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = c_cyan
    if 'Emission Strength' in bsdf.inputs:
        bsdf.inputs['Emission Strength'].default_value = 5.0
    materials['cyan_led'] = mat_cyan_led

    # 6. Arctic Snow & Frost (#EBF3F9)
    mat_snow = bpy.data.materials.new(name="Mat_ArcticSnow")
    mat_snow.use_nodes = True
    nodes = mat_snow.node_tree.nodes
    links = mat_snow.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_snow = hex_to_linear("#EBF3F9")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_snow
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.90
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.05
    
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 80.0
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.15
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['arctic_snow'] = mat_snow

    # 7. Water Tank Blue (#0077BE)
    mat_water = bpy.data.materials.new(name="Mat_WaterTankBlue")
    mat_water.use_nodes = True
    nodes = mat_water.node_tree.nodes
    links = mat_water.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_blue = hex_to_linear("#0077BE")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_blue
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.3
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.25
    materials['water_tank'] = mat_water

    # 8. Energy Tank Yellow (#FFCC00)
    mat_energy = bpy.data.materials.new(name="Mat_EnergyTankYellow")
    mat_energy.use_nodes = True
    nodes = mat_energy.node_tree.nodes
    links = mat_energy.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_energy = hex_to_linear("#FFCC00")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_energy
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.4
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.3
    materials['energy_tank'] = mat_energy

    # 9. Dark Slate Alloy / Dark Framing (#1C2833)
    mat_dark_slate = bpy.data.materials.new(name="Mat_DarkSlate")
    mat_dark_slate.use_nodes = True
    nodes = mat_dark_slate.node_tree.nodes
    links = mat_dark_slate.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    c_dark = hex_to_linear("#1C2833")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_dark
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.8
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.35
    materials['dark_slate'] = mat_dark_slate

    # 10. Solar Panel Cell Dark Metallic Blue
    mat_solar = bpy.data.materials.new(name="Mat_SolarPanel")
    mat_solar.use_nodes = True
    nodes = mat_solar.node_tree.nodes
    links = mat_solar.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs[0], out_node.inputs[0])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.01, 0.04, 0.12, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.95
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.15
    materials['solar_panel'] = mat_solar

    return materials

def build_arctic_stilts(materials):
    """ 5. Arctic Support in 6 angled Steel Stilts with snow/frost caps (#EBF3F9) """
    stilt_coords = [
        # Front 2 stilts
        (2.8, 5.0, 3.2), (-2.8, 5.0, 3.2),
        # Central 2 stilts
        (3.0, 0.0, 3.2), (-3.0, 0.0, 3.2),
        # Rear 2 stilts
        (2.8, -5.0, 3.2), (-2.8, -5.0, 3.2)
    ]
    
    # Ground snow terrain plane
    bpy.ops.mesh.primitive_plane_add(size=35.0, location=(0, 0, 0))
    ground = bpy.context.active_object
    ground.name = "Arctic_Ground"
    ground.data.materials.append(materials['arctic_snow'])
    
    for i, (sx, sy, sz) in enumerate(stilt_coords):
        # Angled steel leg
        angle_sign_x = 1.0 if sx > 0 else -1.0
        stilt_rot_y = math.radians(12.0 * angle_sign_x)
        
        bpy.ops.mesh.primitive_cylinder_add(
            radius=0.25,
            depth=sz + 0.4,
            location=(sx * 1.15, sy, (sz / 2.0) - 0.1)
        )
        stilt = bpy.context.active_object
        stilt.name = f"Stilt_SteelLeg_{i+1}"
        stilt.rotation_euler[1] = stilt_rot_y
        stilt.data.materials.append(materials['steel_lattice'])
        apply_bevel_and_smooth(stilt, bevel_width=0.02, segments=2)
        
        # Heavy arctic footing pad
        bpy.ops.mesh.primitive_cylinder_add(
            radius=0.7,
            depth=0.3,
            location=(sx * 1.3, sy, 0.15)
        )
        footing = bpy.context.active_object
        footing.name = f"Stilt_Footing_{i+1}"
        footing.data.materials.append(materials['dark_slate'])
        apply_bevel_and_smooth(footing, bevel_width=0.03, segments=3)
        
        # Snow cap accumulation on footing top
        bpy.ops.mesh.primitive_cylinder_add(
            radius=0.75,
            depth=0.18,
            location=(sx * 1.3, sy, 0.35)
        )
        snow_cap = bpy.context.active_object
        snow_cap.name = f"Stilt_SnowCap_{i+1}"
        snow_cap.scale = (1.05, 1.05, 0.7)
        snow_cap.data.materials.append(materials['arctic_snow'])
        apply_bevel_and_smooth(snow_cap, bevel_width=0.04, segments=3)
        
        # Diagonal cross-bracing strut to chassis
        bpy.ops.mesh.primitive_cylinder_add(
            radius=0.10,
            depth=2.2,
            location=(sx * 0.7, sy, sz * 0.75)
        )
        strut = bpy.context.active_object
        strut.name = f"Stilt_Brace_{i+1}"
        strut.rotation_euler[1] = -stilt_rot_y * 1.8
        strut.data.materials.append(materials['steel_lattice'])

def build_front_module(materials):
    """ 1. Front Module & Escóter: Chamfered industrial orange fuselage, airlock with hazard frame, satellite dish, scanner cannons """
    # Main fuselage chamfered body (Y = 4.5 to 8.0, Z = 3.2 to 5.2)
    bpy.ops.mesh.primitive_cube_add(location=(0, 6.25, 4.2))
    fuse = bpy.context.active_object
    fuse.name = "Front_Fuselage"
    fuse.scale = (2.2, 1.8, 1.0) # Length 3.6m, Width 4.4m, Height 2.0m
    fuse.data.materials.append(materials['industrial_orange'])
    apply_bevel_and_smooth(fuse, bevel_width=0.06, segments=4)
    
    # Front angled nose cap / Escóter nose
    bpy.ops.mesh.primitive_cube_add(location=(0, 8.3, 4.2))
    nose = bpy.context.active_object
    nose.name = "Front_Escoter_Nose"
    nose.scale = (1.8, 0.4, 0.8)
    nose.rotation_euler[0] = math.radians(15.0)
    nose.data.materials.append(materials['dark_slate'])
    apply_bevel_and_smooth(nose, bevel_width=0.04, segments=3)
    
    # Armored airlock door gate (Front facing Y = 8.7)
    bpy.ops.mesh.primitive_cube_add(location=(0, 8.45, 4.0))
    door = bpy.context.active_object
    door.name = "Airlock_Gate_Door"
    door.scale = (1.1, 0.1, 0.75)
    door.data.materials.append(materials['dark_slate'])
    apply_bevel_and_smooth(door, bevel_width=0.03, segments=3)
    
    # Hazard Frame surrounding the airlock gate (#F1C40F / #1C2833)
    bpy.ops.mesh.primitive_cube_add(location=(0, 8.42, 4.0))
    hazard_frame = bpy.context.active_object
    hazard_frame.name = "Airlock_HazardFrame"
    hazard_frame.scale = (1.35, 0.08, 0.95)
    hazard_frame.data.materials.append(materials['hazard_stripes'])
    apply_bevel_and_smooth(hazard_frame, bevel_width=0.02, segments=2)
    
    # Parabolic Satellite Dish mounted on top-front fuselage
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.9, location=(1.4, 6.8, 5.7))
    dish = bpy.context.active_object
    dish.name = "Satellite_Dish_Parabolic"
    dish.scale = (1.0, 0.35, 1.0)
    dish.rotation_euler = (math.radians(45.0), math.radians(20.0), math.radians(-30.0))
    dish.data.materials.append(materials['dark_slate'])
    apply_bevel_and_smooth(dish, bevel_width=0.02, segments=2)
    
    # Dish feed horn probe
    bpy.ops.mesh.primitive_cone_add(radius1=0.08, radius2=0.02, depth=0.6, location=(1.7, 7.1, 6.0))
    feed = bpy.context.active_object
    feed.name = "Satellite_FeedHorn"
    feed.rotation_euler = (math.radians(45.0), math.radians(20.0), math.radians(-30.0))
    feed.data.materials.append(materials['cyan_led'])
    
    # Dual Scanner Cannons / Sensor Turrets (Left & Right of front module)
    for sign_x in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.18, depth=1.2, location=(sign_x * 2.35, 7.2, 4.2))
        cannon = bpy.context.active_object
        cannon.name = f"Scanner_Cannon_{'L' if sign_x < 0 else 'R'}"
        cannon.rotation_euler[0] = math.radians(90.0)
        cannon.data.materials.append(materials['dark_slate'])
        apply_bevel_and_smooth(cannon, bevel_width=0.02, segments=2)
        
        # Scanner lens tip glowing cyan
        bpy.ops.mesh.primitive_cylinder_add(radius=0.15, depth=0.15, location=(sign_x * 2.35, 7.8, 4.2))
        lens = bpy.context.active_object
        lens.name = f"Scanner_Lens_{'L' if sign_x < 0 else 'R'}"
        lens.rotation_euler[0] = math.radians(90.0)
        lens.data.materials.append(materials['cyan_led'])

def build_central_bridge_and_dome(materials):
    """ 2 & 3. Central Steel Lattice Bridge, Geodesic Dome, Top Sensor Mast with cyan LEDs, and Hazard Safety Ladder """
    # 3. Central Lattice Bridge Chassis (Steel #2E3339)
    bpy.ops.mesh.primitive_cube_add(location=(0, 0.0, 3.4))
    bridge_base = bpy.context.active_object
    bridge_base.name = "Central_Bridge_Chassis"
    bridge_base.scale = (1.9, 3.2, 0.4) # Connecting Y = -3.2 to +3.2
    bridge_base.data.materials.append(materials['steel_lattice'])
    apply_bevel_and_smooth(bridge_base, bevel_width=0.04, segments=3)
    
    # Steel X-Truss / Lattice diagonal members along bridge sides
    for y_pos in [-2.0, 0.0, 2.0]:
        for sign_x in [-1, 1]:
            # Angled X brace 1
            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=2.4, location=(sign_x * 1.85, y_pos, 4.0))
            x_bar1 = bpy.context.active_object
            x_bar1.name = "Bridge_XTruss_1"
            x_bar1.rotation_euler = (math.radians(35.0), 0, 0)
            x_bar1.data.materials.append(materials['steel_lattice'])
            
            # Angled X brace 2
            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=2.4, location=(sign_x * 1.85, y_pos, 4.0))
            x_bar2 = bpy.context.active_object
            x_bar2.name = "Bridge_XTruss_2"
            x_bar2.rotation_euler = (math.radians(-35.0), 0, 0)
            x_bar2.data.materials.append(materials['steel_lattice'])

    # Vertical Access Ladder enclosed in Hazard Safety Cage
    bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=3.8, location=(-1.3, 0.0, 2.2))
    rail1 = bpy.context.active_object
    rail1.name = "Ladder_Rail_L"
    rail1.data.materials.append(materials['steel_lattice'])
    
    bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=3.8, location=(-0.9, 0.0, 2.2))
    rail2 = bpy.context.active_object
    rail2.name = "Ladder_Rail_R"
    rail2.data.materials.append(materials['steel_lattice'])
    
    # Ladder rungs
    for r_z in [0.6, 1.1, 1.6, 2.1, 2.6, 3.1, 3.6]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.02, depth=0.4, location=(-1.1, 0.0, r_z))
        rung = bpy.context.active_object
        rung.name = "Ladder_Rung"
        rung.rotation_euler[1] = math.radians(90.0)
        rung.data.materials.append(materials['steel_lattice'])

    # Hazard Safety Cage enclosing the vertical ladder
    bpy.ops.mesh.primitive_cylinder_add(radius=0.45, depth=3.6, location=(-1.1, -0.15, 2.2))
    cage = bpy.context.active_object
    cage.name = "Ladder_HazardSafetyCage"
    cage.scale = (0.7, 0.7, 1.0)
    cage.data.materials.append(materials['hazard_stripes'])
    apply_bevel_and_smooth(cage, bevel_width=0.02, segments=2)

    # 2. Geodesic Dome (Laboratory Glass with Cyan Interior Lighting)
    # Octagonal/cylindrical collar base for the dome
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=2.3, depth=0.8, location=(0, 0.0, 4.0))
    dome_base = bpy.context.active_object
    dome_base.name = "Dome_Collar_Base"
    dome_base.data.materials.append(materials['industrial_orange'])
    apply_bevel_and_smooth(dome_base, bevel_width=0.04, segments=3)

    # Geodesic Dome sphere (Icosphere) sitting on top
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=3, radius=2.25, location=(0, 0.0, 4.8))
    dome = bpy.context.active_object
    dome.name = "Geodesic_Lab_Dome"
    dome.scale = (1.0, 1.0, 0.85)
    dome.data.materials.append(materials['dome_glass'])
    apply_bevel_and_smooth(dome, bevel_width=0.02, segments=2)

    # Dome internal laboratory core glowing light
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=(0, 0.0, 4.8))
    core_light = bpy.context.active_object
    core_light.name = "Dome_Lab_CoreGlow"
    core_light.data.materials.append(materials['cyan_led'])

    # Top Sensor Mast mounted on top of the dome
    bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=2.2, location=(0, 0.0, 7.6))
    mast = bpy.context.active_object
    mast.name = "Top_Sensor_Mast"
    mast.data.materials.append(materials['dark_slate'])
    apply_bevel_and_smooth(mast, bevel_width=0.02, segments=2)

    # Cyan LED Sensor Rings & Array on the mast
    for m_z in [7.2, 7.8, 8.4]:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.28, minor_radius=0.05, location=(0, 0.0, m_z))
        ring = bpy.context.active_object
        ring.name = "Mast_Sensor_CyanLED_Ring"
        ring.data.materials.append(materials['cyan_led'])
        
    # Topmost scanner spire tip
    bpy.ops.mesh.primitive_cone_add(radius1=0.15, radius2=0.01, depth=0.8, location=(0, 0.0, 9.0))
    spire = bpy.context.active_object
    spire.name = "Mast_Scanner_SpireTip"
    spire.data.materials.append(materials['cyan_led'])

def build_rear_and_biocontainment(materials):
    """ 4. Rear Module & Biocontainment: 2 extractors, 4 deployable solar panels, lateral biocontainment pods, H2O tank blue, ENERGY tank yellow """
    # Rear main module fuselage body (Y = -3.5 to -7.5)
    bpy.ops.mesh.primitive_cube_add(location=(0, -5.5, 4.2))
    rear_body = bpy.context.active_object
    rear_body.name = "Rear_Module_Fuselage"
    rear_body.scale = (2.4, 2.0, 1.1)
    rear_body.data.materials.append(materials['industrial_orange'])
    apply_bevel_and_smooth(rear_body, bevel_width=0.06, segments=4)

    # 2 Top Ventilation Fan Extractors
    for sign_x in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=0.4, location=(sign_x * 1.2, -5.5, 5.5))
        ext = bpy.context.active_object
        ext.name = f"Top_Ventilation_Extractor_{'L' if sign_x < 0 else 'R'}"
        ext.data.materials.append(materials['dark_slate'])
        apply_bevel_and_smooth(ext, bevel_width=0.03, segments=3)
        
        # Extractor grill fan blades core
        bpy.ops.mesh.primitive_cylinder_add(radius=0.5, depth=0.1, location=(sign_x * 1.2, -5.5, 5.7))
        fan = bpy.context.active_object
        fan.name = f"Extractor_FanGrill_{'L' if sign_x < 0 else 'R'}"
        fan.data.materials.append(materials['steel_lattice'])

    # 4 Deployable Solar Panels (2 on Left side, 2 on Right side, angled outwards)
    solar_positions = [
        (-3.6, -4.2, 5.2, math.radians(-25.0)),
        (-3.6, -6.8, 5.2, math.radians(-25.0)),
        (3.6, -4.2, 5.2, math.radians(25.0)),
        (3.6, -6.8, 5.2, math.radians(25.0))
    ]
    for idx, (px, py, pz, rot_y) in enumerate(solar_positions):
        # Solar panel frame
        bpy.ops.mesh.primitive_cube_add(location=(px, py, pz))
        frame = bpy.context.active_object
        frame.name = f"Solar_Panel_Frame_{idx+1}"
        frame.scale = (1.2, 0.9, 0.05)
        frame.rotation_euler[1] = rot_y
        frame.data.materials.append(materials['dark_slate'])
        apply_bevel_and_smooth(frame, bevel_width=0.015, segments=2)
        
        # Solar cell grid face
        bpy.ops.mesh.primitive_cube_add(location=(px, py, pz + 0.03))
        cell = bpy.context.active_object
        cell.name = f"Solar_Cell_Face_{idx+1}"
        cell.scale = (1.1, 0.82, 0.02)
        cell.rotation_euler[1] = rot_y
        cell.data.materials.append(materials['solar_panel'])

        # Extension hinge arm to fuselage
        sign_x = -1.0 if px < 0 else 1.0
        bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=1.2, location=(px - sign_x * 0.7, py, pz - 0.3))
        arm = bpy.context.active_object
        arm.name = f"Solar_Hinge_Arm_{idx+1}"
        arm.rotation_euler[1] = math.radians(90.0)
        arm.data.materials.append(materials['steel_lattice'])

    # Lateral Biocontainment Pods with Cyan Viewports (#00E5FF)
    for sign_x in [-1, 1]:
        # Capsule/Cylinder pod body mounted on module flank
        bpy.ops.mesh.primitive_cylinder_add(radius=0.7, depth=2.6, location=(sign_x * 2.85, -5.5, 3.8))
        pod = bpy.context.active_object
        pod.name = f"Biocontainment_Pod_{'L' if sign_x < 0 else 'R'}"
        pod.rotation_euler[0] = math.radians(90.0)
        pod.data.materials.append(materials['dark_slate'])
        apply_bevel_and_smooth(pod, bevel_width=0.04, segments=3)
        
        # Cyan glowing glass viewport window strip
        bpy.ops.mesh.primitive_cylinder_add(radius=0.72, depth=1.4, location=(sign_x * (2.85 + 0.1 * sign_x), -5.5, 3.8))
        win = bpy.context.active_object
        win.name = f"Biocontainment_Viewport_{'L' if sign_x < 0 else 'R'}"
        win.rotation_euler[0] = math.radians(90.0)
        win.scale = (0.35, 1.0, 1.0)
        win.data.materials.append(materials['dome_glass'])

    # Water Tank Blue (#0077BE) mounted on rear right flank
    bpy.ops.mesh.primitive_cylinder_add(radius=0.55, depth=2.2, location=(1.8, -7.6, 3.8))
    h2o_tank = bpy.context.active_object
    h2o_tank.name = "Tank_H2O_Blue"
    h2o_tank.rotation_euler[0] = math.radians(90.0)
    h2o_tank.data.materials.append(materials['water_tank'])
    apply_bevel_and_smooth(h2o_tank, bevel_width=0.03, segments=3)
    
    # Tank metal end caps & straps
    for cap_y in [-6.5, -8.7]:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.56, minor_radius=0.04, location=(1.8, cap_y, 3.8))
        strap = bpy.context.active_object
        strap.name = "H2O_Tank_Strap"
        strap.rotation_euler[0] = math.radians(90.0)
        strap.data.materials.append(materials['dark_slate'])

    # Energy Tank Yellow (#FFCC00) mounted on rear left flank
    bpy.ops.mesh.primitive_cylinder_add(radius=0.55, depth=2.2, location=(-1.8, -7.6, 3.8))
    energy_tank = bpy.context.active_object
    energy_tank.name = "Tank_ENERGY_Yellow"
    energy_tank.rotation_euler[0] = math.radians(90.0)
    energy_tank.data.materials.append(materials['energy_tank'])
    apply_bevel_and_smooth(energy_tank, bevel_width=0.03, segments=3)

    for cap_y in [-6.5, -8.7]:
        bpy.ops.mesh.primitive_torus_add(major_radius=0.56, minor_radius=0.04, location=(-1.8, cap_y, 3.8))
        strap = bpy.context.active_object
        strap.name = "ENERGY_Tank_Strap"
        strap.rotation_euler[0] = math.radians(90.0)
        strap.data.materials.append(materials['dark_slate'])

def build_studio_environment():
    """ 7. Studio Camera 3/4 Isometric at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0) and AAA Lighting """
    # Camera creation
    cam_data = bpy.data.cameras.new(name="StudioCamera")
    cam_data.lens = 50.0 # Standard / slightly telephoto for clear 3/4 isometric perspective
    cam_obj = bpy.data.objects.new(name="StudioCamera", object_data=cam_data)
    bpy.context.scene.collection.objects.link(cam_obj)
    
    cam_pos = Vector((18.0, -22.0, 14.0))
    target_pos = Vector((0.0, 0.0, 1.0))
    
    cam_obj.location = cam_pos
    direction = target_pos - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    bpy.context.scene.camera = cam_obj

    # Studio Lighting Setup
    # Key Sun Light (Warm directional sunlight)
    sun_data = bpy.data.lights.new(name="KeySunLight", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.96, 0.90)
    sun_obj = bpy.data.objects.new(name="KeySunLight", object_data=sun_data)
    bpy.context.scene.collection.objects.link(sun_obj)
    sun_obj.location = (15.0, -15.0, 20.0)
    sun_obj.rotation_euler = (math.radians(45), math.radians(15), math.radians(-30))

    # Fill Area Light (Cool ambient soft light)
    fill_data = bpy.data.lights.new(name="FillAreaLight", type='AREA')
    fill_data.energy = 2200.0
    fill_data.color = (0.75, 0.88, 1.0)
    fill_data.size = 18.0
    fill_obj = bpy.data.objects.new(name="FillAreaLight", object_data=fill_data)
    bpy.context.scene.collection.objects.link(fill_obj)
    fill_obj.location = (-16.0, -12.0, 12.0)
    fill_obj.rotation_euler = (math.radians(50), math.radians(-20), math.radians(110))

    # Rim Back Light (Crisp Arctic Rim Highlight)
    rim_data = bpy.data.lights.new(name="RimBackLight", type='AREA')
    rim_data.energy = 3500.0
    rim_data.color = (0.85, 0.95, 1.0)
    rim_data.size = 14.0
    rim_obj = bpy.data.objects.new(name="RimBackLight", object_data=rim_data)
    bpy.context.scene.collection.objects.link(rim_obj)
    rim_obj.location = (-12.0, 18.0, 15.0)
    rim_obj.rotation_euler = (math.radians(-40), math.radians(25), math.radians(-35))

    # Dome Interior Light for extra punch through glass
    dome_light_data = bpy.data.lights.new(name="Dome_Interior_Light", type='POINT')
    dome_light_data.energy = 400.0
    dome_light_data.color = hex_to_linear("#00E5FF")[:3]
    dome_light_obj = bpy.data.objects.new(name="Dome_Interior_Light", object_data=dome_light_data)
    bpy.context.scene.collection.objects.link(dome_light_obj)
    dome_light_obj.location = (0.0, 0.0, 5.0)

def setup_render_settings(output_png_path):
    """ Configures render engine for high quality 1920x1080 PNG preview """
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
    """ Exports research station asset mesh objects to production ready GLB file """
    bpy.ops.object.select_all(action='DESELECT')
    exclude_names = ["StudioCamera", "KeySunLight", "FillAreaLight", "RimBackLight", "Dome_Interior_Light"]
    for obj in bpy.context.scene.objects:
        if obj.name not in exclude_names:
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
    print("=== Starting Sci-Fi Research Station 3D Generation (Asset 11) ===")
    reset_scene()
    
    materials = create_materials()
    print("1. Materials created (Industrial Orange, Steel Lattice, Hazard Stripes, Dome Cyan Glass, Arctic Snow, Tanks).")
    
    build_arctic_stilts(materials)
    print("2. Arctic support on 6 angled steel stilts with snow/frost caps created.")
    
    build_front_module(materials)
    print("3. Front Module & Escóter (orange fuselage, airlock door, hazard frame, satellite dish, scanner cannons) created.")
    
    build_central_bridge_and_dome(materials)
    print("4. Central steel lattice bridge, geodesic laboratory glass dome, top sensor mast, and safety cage ladder created.")
    
    build_rear_and_biocontainment(materials)
    print("5. Rear module, 2 ventilation extractors, 4 deployable solar panels, biocontainment pods, blue H2O tank & yellow ENERGY tank created.")

    build_studio_environment()
    print("6. Studio environment, camera (18, -22, 14) pointing to (0, 0, 1) and lighting configured.")

    preview_png_path = r"E:\naves mmo\blender\scifi_research_station_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_research_station.glb"

    setup_render_settings(preview_png_path)
    print("7. Rendering studio preview PNG (1920x1080)...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)

    print("=== Sci-Fi Research Station Asset 11 Completed Successfully! ===")

if __name__ == "__main__":
    main()
