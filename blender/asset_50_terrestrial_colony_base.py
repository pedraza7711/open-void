import bpy
import math
import os
import random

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

def create_pbr_material(name, color, metallic=0.0, roughness=0.5, emission_color=None, emission_strength=0.0, transmission=0.0, ior=1.45, add_noise=True):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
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

    if add_noise and transmission < 0.5 and not (emission_color and emission_strength > 5.0):
        tex_coord = nodes.new(type='ShaderNodeTexCoord')
        tex_coord.location = (-800, -200)
        
        noise = nodes.new(type='ShaderNodeTexNoise')
        noise.location = (-600, -200)
        noise.inputs['Scale'].default_value = 45.0
        noise.inputs['Detail'].default_value = 4.0
        noise.inputs['Roughness'].default_value = 0.5
        
        bump = nodes.new(type='ShaderNodeBump')
        bump.location = (-300, -200)
        bump.inputs['Strength'].default_value = 0.05
        bump.inputs['Distance'].default_value = 0.02
        
        links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
        links.new(noise.outputs['Factor'], bump.inputs['Height'])
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (300, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def create_hazard_stripe_material(name="Mat_HazardStripe"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-800, 0)
    
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.location = (-600, 0)
    mapping.inputs['Rotation'].default_value = (0, 0, math.radians(45))
    mapping.inputs['Scale'].default_value = (3.0, 3.0, 3.0)
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.location = (-400, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if 'Scale' in wave.inputs:
        wave.inputs['Scale'].default_value = 5.0
    if 'Distortion' in wave.inputs:
        wave.inputs['Distortion'].default_value = 0.0
    
    ramp = nodes.new(type='ShaderNodeValToRGB')
    ramp.location = (-200, 0)
    ramp.color_ramp.interpolation = 'CONSTANT'
    
    col_yellow = hex_to_linear("#F5B000")
    col_dark = hex_to_linear("#1A1A1A")
    
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = col_dark
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = col_yellow
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (100, 0)
    bsdf.inputs['Roughness'].default_value = 0.35
    bsdf.inputs['Metallic'].default_value = 0.2
    
    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (400, 0)
    
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def apply_hard_surface_modifiers(obj, bevel_width=0.04):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = bevel_width
    bev.segments = 3
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30.0)
    bev.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def add_point_light(name, location, color, energy, radius=0.5):
    l_data = bpy.data.lights.new(name=name, type='POINT')
    l_data.color = color[:3]
    l_data.energy = energy
    l_data.shadow_soft_size = radius
    l_obj = bpy.data.objects.new(name=name, object_data=l_data)
    l_obj.location = location
    bpy.context.collection.objects.link(l_obj)
    return l_obj

def build_octagonal_bunker(location, name_prefix, materials):
    x_off, y_off, z_off = location
    bunker_objs = []
    
    # 1. Lower Octagonal Deck
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.5, depth=2.2, location=(x_off, y_off, z_off + 1.1))
    hull1 = bpy.context.active_object
    hull1.name = f"{name_prefix}_HullLower"
    hull1.data.materials.append(materials['orange'])
    apply_hard_surface_modifiers(hull1)
    bunker_objs.append(hull1)
    
    # 2. Upper Octagonal Deck
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=3.2, depth=1.6, location=(x_off, y_off, z_off + 3.0))
    hull2 = bpy.context.active_object
    hull2.name = f"{name_prefix}_HullUpper"
    hull2.data.materials.append(materials['orange'])
    apply_hard_surface_modifiers(hull2)
    bunker_objs.append(hull2)

    # Chassis Band
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.6, depth=0.4, location=(x_off, y_off, z_off + 0.3))
    band = bpy.context.active_object
    band.name = f"{name_prefix}_ChassisBand"
    band.data.materials.append(materials['chassis'])
    apply_hard_surface_modifiers(band)
    bunker_objs.append(band)

    # 3. Warm Windows Ring (around lower & upper)
    for angle in range(0, 360, 45):
        rad = math.radians(angle)
        wx = x_off + 4.35 * math.cos(rad)
        wy = y_off + 4.35 * math.sin(rad)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, z_off + 1.5))
        win = bpy.context.active_object
        win.scale = (0.15, 0.9, 0.45)
        win.rotation_euler = (0, 0, rad)
        win.data.materials.append(materials['warm_emit'])
        bunker_objs.append(win)

    # Rooftop Hatch & Comms Mast
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.2, depth=0.3, location=(x_off, y_off, z_off + 3.95))
    hatch = bpy.context.active_object
    hatch.data.materials.append(materials['chassis'])
    bunker_objs.append(hatch)

    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.1, depth=2.5, location=(x_off, y_off, z_off + 5.2))
    mast = bpy.context.active_object
    mast.data.materials.append(materials['steel'])
    bunker_objs.append(mast)

    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(x_off, y_off, z_off + 6.45))
    beacon = bpy.context.active_object
    beacon.data.materials.append(materials['warm_emit'])
    bunker_objs.append(beacon)

    # Dish Antenna
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.8, depth=0.15, location=(x_off + 0.8, y_off + 0.8, z_off + 4.2))
    dish = bpy.context.active_object
    dish.rotation_euler = (math.radians(35), math.radians(15), 0)
    dish.data.materials.append(materials['steel'])
    bunker_objs.append(dish)

    return bunker_objs

def build_biodome(location, name_prefix, materials):
    bx, by, bz = location
    dome_objs = []
    
    # 1. Base Ring
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=2.6, depth=0.6, location=(bx, by, bz + 0.3))
    bring = bpy.context.active_object
    bring.name = f"{name_prefix}_Ring"
    bring.data.materials.append(materials['chassis'])
    apply_hard_surface_modifiers(bring)
    dome_objs.append(bring)
    
    # 2. Glass Dome
    bpy.ops.mesh.primitive_uv_sphere_add(radius=2.5, location=(bx, by, bz + 0.6))
    dome = bpy.context.active_object
    dome.name = f"{name_prefix}_Glass"
    dome.scale = (1.0, 1.0, 0.8)
    dome.data.materials.append(materials['glass'])
    dome_objs.append(dome)

    # 3. Inner Core Glow
    bpy.ops.mesh.primitive_uv_sphere_add(radius=1.2, location=(bx, by, bz + 1.0))
    core = bpy.context.active_object
    core.data.materials.append(materials['warm_emit'])
    dome_objs.append(core)

    # Inner vegetation/plants
    for _ in range(5):
        px = bx + random.uniform(-1.0, 1.0)
        py = by + random.uniform(-1.0, 1.0)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=random.uniform(0.3, 0.6), location=(px, py, bz + 0.8))
        veg = bpy.context.active_object
        veg.data.materials.append(materials['plant'])
        dome_objs.append(veg)

    # Ribs
    for r in range(4):
        rad = math.radians(r * 45)
        bpy.ops.mesh.primitive_torus_add(major_radius=2.52, minor_radius=0.06, location=(bx, by, bz + 0.6))
        rib = bpy.context.active_object
        rib.rotation_euler = (math.radians(90), 0, rad)
        rib.data.materials.append(materials['chassis'])
        dome_objs.append(rib)

    add_point_light(f"Light_{name_prefix}", (bx, by, bz + 1.5), hex_to_linear("#FFF395"), 150.0, 0.8)
    return dome_objs

def build_corridor(p1, p2, name_prefix, materials):
    x1, y1, z1 = p1
    x2, y2, z2 = p2
    
    dx = x2 - x1
    dy = y2 - y1
    dz = z2 - z1
    dist = math.sqrt(dx*dx + dy*dy + dz*dz)
    
    cx = (x1 + x2) / 2.0
    cy = (y1 + y2) / 2.0
    cz = (z1 + z2) / 2.0
    
    yaw = math.atan2(dy, dx)
    pitch = math.atan2(dz, math.sqrt(dx*dx + dy*dy))
    
    # Corridor Tube
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.9, depth=dist, location=(cx, cy, cz))
    tube = bpy.context.active_object
    tube.name = f"{name_prefix}_Tube"
    tube.rotation_euler = (math.pi/2 - pitch, 0, yaw + math.pi/2)
    tube.data.materials.append(materials['chassis'])
    apply_hard_surface_modifiers(tube, bevel_width=0.03)
    
    # Hazard collar in middle
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.98, depth=dist*0.4, location=(cx, cy, cz))
    collar = bpy.context.active_object
    collar.name = f"{name_prefix}_HazardCollar"
    collar.rotation_euler = (math.pi/2 - pitch, 0, yaw + math.pi/2)
    collar.data.materials.append(materials['hazard'])

    # Cyan LED strips on side
    for sign in [-1, 1]:
        lx = cx + sign * 0.92 * math.cos(yaw + math.pi/2)
        ly = cy + sign * 0.92 * math.sin(yaw + math.pi/2)
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.06, depth=dist, location=(lx, ly, cz + 0.3))
        strip = bpy.context.active_object
        strip.rotation_euler = (math.pi/2 - pitch, 0, yaw + math.pi/2)
        strip.data.materials.append(materials['cyan_emit'])

def main():
    print("Building Mega Terrestrial Colony Base (Asset 50 - Rebuilt with 4 Bunkers & 12 Domes)...")
    reset_scene()
    
    # ----------------------------------------------------
    # Materials
    # ----------------------------------------------------
    materials = {
        'orange': create_pbr_material("Mat_Orange", hex_to_linear("#E65C00"), metallic=0.15, roughness=0.35),
        'chassis': create_pbr_material("Mat_Chassis", hex_to_linear("#2B3036"), metallic=0.85, roughness=0.35),
        'steel': create_pbr_material("Mat_Steel", hex_to_linear("#6C747E"), metallic=0.90, roughness=0.25),
        'glass': create_pbr_material("Mat_Glass", (0.8, 0.95, 1.0, 0.3), roughness=0.05, transmission=0.92, ior=1.45),
        'plant': create_pbr_material("Mat_Plant", hex_to_linear("#4B8B44"), metallic=0.0, roughness=0.6),
        'warm_emit': create_pbr_material("Mat_WarmEmit", hex_to_linear("#FFF395"), emission_color=hex_to_linear("#FFF395"), emission_strength=12.0),
        'amber_emit': create_pbr_material("Mat_AmberEmit", hex_to_linear("#FF6600"), emission_color=hex_to_linear("#FF6600"), emission_strength=15.0),
        'cyan_emit': create_pbr_material("Mat_CyanEmit", hex_to_linear("#00F0FF"), emission_color=hex_to_linear("#00F0FF"), emission_strength=15.0),
        'hazard': create_hazard_stripe_material("Mat_Hazard")
    }

    # ----------------------------------------------------
    # 4 Interconnected Octagonal Bunkers
    # ----------------------------------------------------
    bunker_positions = [
        (0.0, 0.0, 0.0),       # B0: Center
        (22.0, 18.0, 0.0),     # B1: North-East
        (-22.0, 18.0, 0.0),    # B2: North-West
        (0.0, -24.0, 0.0)      # B3: South (Front)
    ]
    
    for idx, pos in enumerate(bunker_positions):
        build_octagonal_bunker(pos, f"Bunker_{idx}", materials)

    # Connect Bunkers with Corridors (B0 to B1, B0 to B2, B0 to B3, B1 to B2)
    build_corridor(bunker_positions[0], bunker_positions[1], "Corr_B0_B1", materials)
    build_corridor(bunker_positions[0], bunker_positions[2], "Corr_B0_B2", materials)
    build_corridor(bunker_positions[0], bunker_positions[3], "Corr_B0_B3", materials)
    build_corridor(bunker_positions[1], bunker_positions[2], "Corr_B1_B2", materials)

    # ----------------------------------------------------
    # 12 Habitational Biodomes (3 per Bunker)
    # ----------------------------------------------------
    dome_offsets = [
        # B0 Domes (Center)
        (0.0, 12.0, 0.0), (-11.0, 0.0, 0.0), (11.0, 0.0, 0.0),
        # B1 Domes (NE)
        (33.0, 18.0, 0.0), (22.0, 29.0, 0.0), (31.0, 8.0, 0.0),
        # B2 Domes (NW)
        (-33.0, 18.0, 0.0), (-22.0, 29.0, 0.0), (-31.0, 8.0, 0.0),
        # B3 Domes (South)
        (-12.0, -32.0, 0.0), (12.0, -32.0, 0.0), (0.0, -36.0, 0.0)
    ]
    
    # Connect each dome to its parent bunker
    bunker_indices = [0,0,0, 1,1,1, 2,2,2, 3,3,3]
    for d_idx, d_pos in enumerate(dome_offsets):
        b_pos = bunker_positions[bunker_indices[d_idx]]
        build_biodome(d_pos, f"Dome_{d_idx}", materials)
        build_corridor(b_pos, d_pos, f"Corr_B{bunker_indices[d_idx]}_D{d_idx}", materials)

    # ----------------------------------------------------
    # Rear Power Reactor Module on Center Bunker B0 (-Y rear direction)
    # ----------------------------------------------------
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 8.0, 1.8))
    p_block = bpy.context.active_object
    p_block.scale = (5.0, 4.0, 2.5)
    p_block.data.materials.append(materials['orange'])
    apply_hard_surface_modifiers(p_block)

    # 4 Thruster Nozzles 2x2
    for tx in [-1.4, 1.4]:
        for tz in [1.0, 2.5]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.9, depth=1.6, location=(tx, 10.2, tz))
            nozz = bpy.context.active_object
            nozz.rotation_euler = (math.radians(90), 0, 0)
            nozz.data.materials.append(materials['chassis'])
            
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.75, depth=0.2, location=(tx, 10.9, tz))
            core = bpy.context.active_object
            core.rotation_euler = (math.radians(90), 0, 0)
            core.data.materials.append(materials['amber_emit'])
            
            add_point_light(f"Light_Thruster_{tx}_{tz}", (tx, 12.0, tz), hex_to_linear("#FF6600"), 400.0, 1.0)

    # 2 Vertical Cyan Coolant Tanks
    for cx in [-3.2, 3.2]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.75, depth=3.2, location=(cx, 8.0, 2.0))
        ctank = bpy.context.active_object
        ctank.data.materials.append(materials['cyan_emit'])
        add_point_light(f"Light_Coolant_{cx}", (cx, 8.0, 2.0), hex_to_linear("#00F0FF"), 300.0, 1.0)

    # ----------------------------------------------------
    # Hydraulic Stilts & Rocky Ground Base
    # ----------------------------------------------------
    # Ground Plate
    bpy.ops.mesh.primitive_cylinder_add(vertices=32, radius=42.0, depth=1.0, location=(0.0, -4.0, -0.6))
    ground = bpy.context.active_object
    ground.name = "Terrain_Base"
    mat_ground = create_pbr_material("Mat_Ground", hex_to_linear("#1E2228"), metallic=0.1, roughness=0.9)
    ground.data.materials.append(mat_ground)

    # Random rocks
    for _ in range(40):
        rx = random.uniform(-38.0, 38.0)
        ry = random.uniform(-38.0, 38.0)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=random.uniform(0.6, 2.2), location=(rx, ry, -0.2))
        rock = bpy.context.active_object
        rock.data.materials.append(mat_ground)

    # ----------------------------------------------------
    # Studio Lighting Setup
    # ----------------------------------------------------
    # Key Sun Light
    sun_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.96, 0.90)
    sun_obj = bpy.data.objects.new(name="Sun_Key", object_data=sun_data)
    sun_obj.rotation_euler = (math.radians(48), math.radians(18), math.radians(-32))
    bpy.context.collection.objects.link(sun_obj)

    # Front Fill Area Light
    fill_data = bpy.data.lights.new(name="Fill_Area", type='AREA')
    fill_data.energy = 4000.0
    fill_data.size = 35.0
    fill_data.color = (0.75, 0.90, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Area", object_data=fill_data)
    fill_obj.location = (30.0, -40.0, 25.0)
    fill_obj.rotation_euler = (math.radians(40), 0, math.radians(30))
    bpy.context.collection.objects.link(fill_obj)

    # ----------------------------------------------------
    # Camera Setup (Framed to capture the Mega Colony)
    # ----------------------------------------------------
    cam_data = bpy.data.cameras.new(name="Studio_Camera")
    cam_data.lens = 28.0
    cam_obj = bpy.data.objects.new(name="Studio_Camera", object_data=cam_data)
    cam_obj.location = (42.0, -52.0, 34.0)
    
    # Track to target
    target_obj = bpy.data.objects.new("CamTarget", None)
    target_obj.location = (0.0, -4.0, 2.0)
    bpy.context.collection.objects.link(target_obj)
    
    tt = cam_obj.constraints.new(type='TRACK_TO')
    tt.target = target_obj
    tt.track_axis = 'TRACK_NEGATIVE_Z'
    tt.up_axis = 'UP_Y'
    
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    # ----------------------------------------------------
    # Export & Render
    # ----------------------------------------------------
    glb_path = r"E:\naves mmo\client\assets\terrestrial_colony_base.glb"
    preview_png_path = r"E:\naves mmo\blender\terrestrial_colony_base_preview.png"
    
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    os.makedirs(os.path.dirname(preview_png_path), exist_ok=True)
    
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(filepath=glb_path, export_format='GLB')
    
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 64
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.filepath = preview_png_path
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.exposure = 0.5
    
    print(f"Rendering preview to: {preview_png_path}")
    bpy.ops.render.render(write_still=True)
    print("Mega Terrestrial Colony Base execution complete!")

if __name__ == "__main__":
    main()
