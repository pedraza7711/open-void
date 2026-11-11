import bpy
import bmesh
import math
import os

# ==============================================================================
#  ESTACIÓN / OUTPOST TERRESTRE SCI-FI (BLENDER 5.2 - CALIDAD AAA)
#  Exporta GLB: E:\naves mmo\client\assets\estacion_outpost_refina.glb
#  Render PNG: E:\naves mmo\blender\estacion_outpost_refina_preview.png
# ==============================================================================

def clean_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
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

def create_pbr_material(name, base_color=(0.5, 0.5, 0.5, 1.0), metallic=0.0, roughness=0.5, emission_color=(0,0,0,1), emission_strength=0.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    if bsdf:
        bsdf.inputs['Base Color'].default_value = base_color
        bsdf.inputs['Metallic'].default_value = metallic
        bsdf.inputs['Roughness'].default_value = roughness
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength
    return mat

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 10.0
    wave.inputs['Distortion'].default_value = 0.0
    wave.inputs['Detail'].default_value = 0.0
    
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.48
    color_ramp.color_ramp.elements[0].color = (0.95, 0.72, 0.05, 1.0)
    color_ramp.color_ramp.elements[1].position = 0.52
    color_ramp.color_ramp.elements[1].color = (0.02, 0.02, 0.02, 1.0)
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    bsdf.inputs['Metallic'].default_value = 0.1
    bsdf.inputs['Roughness'].default_value = 0.35
    return mat

def build_materials():
    mats = {
        'orange': create_pbr_material('Mat_Industrial_Orange', base_color=(0.85, 0.32, 0.04, 1.0), metallic=0.15, roughness=0.35),
        'graphite': create_pbr_material('Mat_Graphite_Dark', base_color=(0.09, 0.11, 0.14, 1.0), metallic=0.85, roughness=0.28),
        'steel': create_pbr_material('Mat_Machined_Steel', base_color=(0.48, 0.50, 0.54, 1.0), metallic=0.95, roughness=0.18),
        'hazard': create_hazard_stripe_material('Mat_Hazard_Stripes'),
        'visor_cyan': create_pbr_material('Mat_Visor_Cyan', base_color=(0.05, 0.8, 1.0, 1.0), metallic=0.2, roughness=0.05, emission_color=(0.05, 0.8, 1.0, 1.0), emission_strength=6.0),
        'fan_black': create_pbr_material('Mat_Fan_Blades', base_color=(0.04, 0.04, 0.05, 1.0), metallic=0.8, roughness=0.45),
        'em_orange': create_pbr_material('Mat_Emissive_Orange', base_color=(1.0, 0.40, 0.01, 1.0), emission_color=(1.0, 0.40, 0.01, 1.0), emission_strength=30.0),
        'em_red': create_pbr_material('Mat_Emissive_Red', base_color=(1.0, 0.03, 0.03, 1.0), emission_color=(1.0, 0.03, 0.03, 1.0), emission_strength=35.0),
        'em_green': create_pbr_material('Mat_Emissive_Green', base_color=(0.02, 1.0, 0.1, 1.0), emission_color=(0.02, 1.0, 0.1, 1.0), emission_strength=25.0),
        'em_white': create_pbr_material('Mat_Emissive_White', base_color=(1.0, 0.98, 0.90, 1.0), emission_color=(1.0, 0.98, 0.90, 1.0), emission_strength=40.0),
    }
    return mats

# ==============================================================================
#  GEOMETRY HELPERS
# ==============================================================================

def add_box(collection, name, size=(1,1,1), loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
    dx, dy, dz = size[0]/2.0, size[1]/2.0, size[2]/2.0
    verts = [
        (-dx, -dy, -dz), (dx, -dy, -dz), (dx, dy, -dz), (-dx, dy, -dz),
        (-dx, -dy, dz),  (dx, -dy, dz),  (dx, dy, dz),  (-dx, dy, dz)
    ]
    faces = [
        (0,1,2,3), (4,7,6,5), (0,4,5,1), (1,5,6,2), (2,6,7,3), (4,0,3,7)
    ]
    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    collection.objects.link(obj)
    return obj

def add_cylinder(collection, name, radius=1.0, height=2.0, segments=24, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
    verts = []
    half_h = height / 2.0
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        verts.append((radius * math.cos(angle), radius * math.sin(angle), -half_h))
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        verts.append((radius * math.cos(angle), radius * math.sin(angle), half_h))
    
    c_bot_idx = len(verts)
    verts.append((0, 0, -half_h))
    c_top_idx = len(verts)
    verts.append((0, 0, half_h))

    faces = []
    for i in range(segments):
        nxt = (i + 1) % segments
        faces.append((i, nxt, nxt + segments, i + segments))
    for i in range(segments):
        nxt = (i + 1) % segments
        faces.append((c_bot_idx, nxt, i))
        faces.append((c_top_idx, i + segments, nxt + segments))

    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    collection.objects.link(obj)
    return obj

def add_dome(collection, name, radius=1.0, height_scale=0.5, segments=24, rings=12, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
    verts = []
    faces = []
    # Generate upper hemisphere
    for r in range(rings + 1):
        phi = (math.pi / 2.0) * (r / rings) # 0 to pi/2
        z = radius * math.sin(phi) * height_scale
        ring_r = radius * math.cos(phi)
        for s in range(segments):
            theta = 2.0 * math.pi * (s / segments)
            x = ring_r * math.cos(theta)
            y = ring_r * math.sin(theta)
            verts.append((x, y, z))

    for r in range(rings):
        for s in range(segments):
            s_next = (s + 1) % segments
            v1 = r * segments + s
            v2 = r * segments + s_next
            v3 = (r + 1) * segments + s_next
            v4 = (r + 1) * segments + s
            faces.append((v1, v2, v3, v4))

    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    collection.objects.link(obj)
    return obj

def add_torus(collection, name, major_r=1.0, minor_r=0.1, maj_seg=24, min_seg=12, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
    verts = []
    faces = []
    for i in range(maj_seg):
        u = 2.0 * math.pi * i / maj_seg
        cos_u, sin_u = math.cos(u), math.sin(u)
        for j in range(min_seg):
            v = 2.0 * math.pi * j / min_seg
            cos_v, sin_v = math.cos(v), math.sin(v)
            x = (major_r + minor_r * cos_v) * cos_u
            y = (major_r + minor_r * cos_v) * sin_u
            z = minor_r * sin_v
            verts.append((x, y, z))

    for i in range(maj_seg):
        i_next = (i + 1) % maj_seg
        for j in range(min_seg):
            j_next = (j + 1) % min_seg
            v1 = i * min_seg + j
            v2 = i_next * min_seg + j
            v3 = i_next * min_seg + j_next
            v4 = i * min_seg + j_next
            faces.append((v1, v2, v3, v4))

    mesh = bpy.data.meshes.new(name + "_mesh")
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    if mat:
        obj.data.materials.append(mat)
    if parent:
        obj.parent = parent
    collection.objects.link(obj)
    return obj

# ==============================================================================
#  BUILD TERRESTRIAL SCI-FI OUTPOST
# ==============================================================================

def create_outpost():
    print("Clearing scene...")
    clean_scene()
    
    collection = bpy.data.collections.new("Outpost_Terrestrial_Refinery")
    bpy.context.scene.collection.children.link(collection)
    
    mats = build_materials()
    
    # Root Empty Node for Clean Hierarchy
    root_obj = bpy.data.objects.new("ESTACION_OUTPOST", None)
    collection.objects.link(root_obj)
    
    # --------------------------------------------------------------------------
    # 1. GROUND BASE & FOUNDATION SKIRTING
    # --------------------------------------------------------------------------
    # Main Graphite Base Pad
    base_pad = add_box(collection, "Base_Pad", size=(15.8, 8.6, 0.8), loc=(0, -0.2, 0.4), mat=mats['graphite'], parent=root_obj)
    
    # Angled Blast Skirting along outer edge
    skirt_front = add_box(collection, "Base_Skirt_Front", size=(15.8, 0.6, 0.5), loc=(0, -4.6, 0.25), rot=(math.radians(25), 0, 0), mat=mats['graphite'], parent=root_obj)
    skirt_back  = add_box(collection, "Base_Skirt_Back", size=(15.8, 0.6, 0.5), loc=(0, 4.2, 0.25), rot=(math.radians(-25), 0, 0), mat=mats['graphite'], parent=root_obj)
    skirt_left  = add_box(collection, "Base_Skirt_Left", size=(0.6, 8.6, 0.5), loc=(-8.0, -0.2, 0.25), rot=(0, math.radians(-25), 0), mat=mats['graphite'], parent=root_obj)
    skirt_right = add_box(collection, "Base_Skirt_Right", size=(0.6, 8.6, 0.5), loc=(8.0, -0.2, 0.25), rot=(0, math.radians(25), 0), mat=mats['graphite'], parent=root_obj)
    
    # Corner Concrete/Steel Anchor Blocks
    for cx in [-7.6, 7.6]:
        for cy in [-4.1, 3.7]:
            add_box(collection, f"Base_Anchor_{cx}_{cy}", size=(0.9, 0.9, 0.9), loc=(cx, cy, 0.45), mat=mats['steel'], parent=root_obj)

    # Main Front Staircase (5 Steps)
    for i in range(5):
        sy = -4.5 - (i * 0.32)
        sz = 0.7 - (i * 0.14)
        add_box(collection, f"Stair_Step_{i}", size=(2.4, 0.3, 0.14), loc=(0, sy, sz), mat=mats['graphite'], parent=root_obj)
        # Low floor safety light
        add_box(collection, f"Stair_Light_L_{i}", size=(0.08, 0.08, 0.16), loc=(-1.25, sy, sz + 0.08), mat=mats['em_green'], parent=root_obj)
        add_box(collection, f"Stair_Light_R_{i}", size=(0.08, 0.08, 0.16), loc=(1.25, sy, sz + 0.08), mat=mats['em_green'], parent=root_obj)
        
    # Stair Handrails
    add_box(collection, "Stair_Rail_L", size=(0.06, 1.8, 0.8), loc=(-1.3, -5.1, 0.8), rot=(math.radians(22), 0, 0), mat=mats['steel'], parent=root_obj)
    add_box(collection, "Stair_Rail_R", size=(0.06, 1.8, 0.8), loc=(1.3, -5.1, 0.8), rot=(math.radians(22), 0, 0), mat=mats['steel'], parent=root_obj)

    # --------------------------------------------------------------------------
    # 2. CENTRAL HABITAT & COMMAND MODULE
    # --------------------------------------------------------------------------
    # Main Hab Body
    hab_main = add_box(collection, "Hab_Main_Body", size=(5.2, 5.8, 3.4), loc=(0, -0.2, 2.5), mat=mats['orange'], parent=root_obj)
    
    # Roof Slanted Deflector Plates (Hard-Surface Aesthetic)
    hab_roof_front = add_box(collection, "Hab_Roof_Plate_F", size=(5.25, 2.4, 0.25), loc=(0, -1.8, 4.25), rot=(math.radians(-12), 0, 0), mat=mats['graphite'], parent=root_obj)
    hab_roof_back  = add_box(collection, "Hab_Roof_Plate_B", size=(5.25, 2.4, 0.25), loc=(0, 1.4, 4.25), rot=(math.radians(12), 0, 0), mat=mats['graphite'], parent=root_obj)
    
    # Front Airlock Frame & Blast Door Assembly
    airlock_frame = add_box(collection, "Airlock_Frame", size=(2.6, 0.45, 2.4), loc=(0, -3.2, 2.0), mat=mats['graphite'], parent=root_obj)
    airlock_door_L = add_box(collection, "Airlock_Door_L", size=(0.95, 0.15, 1.9), loc=(-0.48, -3.1, 1.95), mat=mats['steel'], parent=root_obj)
    airlock_door_R = add_box(collection, "Airlock_Door_R", size=(0.95, 0.15, 1.9), loc=(0.48, -3.1, 1.95), mat=mats['steel'], parent=root_obj)
    
    # Door latch bolts and detail lines
    for dz in [1.3, 1.95, 2.5]:
        add_box(collection, f"Airlock_Bolt_{dz}", size=(2.0, 0.22, 0.06), loc=(0, -3.05, dz), mat=mats['graphite'], parent=root_obj)

    # Overhead Hazard Stripe Frame Visor
    add_box(collection, "Airlock_Hazard_Banner", size=(2.8, 0.5, 0.3), loc=(0, -3.25, 3.3), mat=mats['hazard'], parent=root_obj)
    
    # Airlock Status Keypad & Indicator Panel
    add_box(collection, "Airlock_Terminal", size=(0.3, 0.12, 0.5), loc=(1.5, -3.15, 2.0), mat=mats['graphite'], parent=root_obj)
    add_box(collection, "Airlock_Status_Red", size=(0.08, 0.05, 0.08), loc=(1.5, -3.1, 2.18), mat=mats['em_red'], parent=root_obj)
    add_box(collection, "Airlock_Status_Green", size=(0.08, 0.05, 0.08), loc=(1.5, -3.1, 2.06), mat=mats['em_green'], parent=root_obj)

    # High-Mounted Cyan Sensor Viewport
    add_box(collection, "Visor_Window_Frame", size=(0.12, 2.0, 0.9), loc=(2.62, -0.6, 2.7), mat=mats['graphite'], parent=root_obj)
    add_box(collection, "Visor_Window_Glass", size=(0.08, 1.8, 0.7), loc=(2.65, -0.6, 2.7), mat=mats['visor_cyan'], parent=root_obj)
    add_box(collection, "Visor_Sunshade_Hood", size=(0.35, 2.1, 0.12), loc=(2.65, -0.6, 3.2), rot=(0, 0, math.radians(-15)), mat=mats['graphite'], parent=root_obj)

    # Roof Access Hatch & Greebles
    add_cylinder(collection, "Roof_Hatch_Base", radius=0.55, height=0.15, loc=(-1.5, 0.8, 4.3), mat=mats['graphite'], parent=root_obj)
    add_torus(collection, "Roof_Hatch_Wheel", major_r=0.25, minor_r=0.03, loc=(-1.5, 0.8, 4.4), mat=mats['steel'], parent=root_obj)

    # --------------------------------------------------------------------------
    # 3. LEFT MODULE - DUAL RESOURCE STORAGE SILOS & GREEBLE GRID
    # --------------------------------------------------------------------------
    # Left Sub-Base Platform
    left_sub_base = add_box(collection, "Silo_Sub_Base", size=(4.8, 5.8, 0.6), loc=(-4.8, -0.2, 0.7), mat=mats['graphite'], parent=root_obj)
    
    # Twin Silos (Silo 1 & Silo 2)
    silo_x_positions = [-3.7, -5.9]
    for idx, sx in enumerate(silo_x_positions):
        # Main Cylinder Tank
        add_cylinder(collection, f"Silo_Tank_{idx}", radius=1.05, height=4.2, loc=(sx, -0.2, 3.1), mat=mats['orange'], parent=root_obj)
        
        # Upper & Lower Graphite Accent Bands
        add_cylinder(collection, f"Silo_Band_Top_{idx}", radius=1.08, height=0.25, loc=(sx, -0.2, 4.9), mat=mats['graphite'], parent=root_obj)
        add_cylinder(collection, f"Silo_Band_Bot_{idx}", radius=1.08, height=0.25, loc=(sx, -0.2, 1.2), mat=mats['graphite'], parent=root_obj)
        add_cylinder(collection, f"Silo_Band_Mid_{idx}", radius=1.08, height=0.20, loc=(sx, -0.2, 3.1), mat=mats['graphite'], parent=root_obj)

        # Silo Top Dome
        add_dome(collection, f"Silo_Dome_{idx}", radius=1.05, height_scale=0.5, loc=(sx, -0.2, 5.2), mat=mats['graphite'], parent=root_obj)
        # Cap Exhaust Port & Emissive Indicator Ring
        add_cylinder(collection, f"Silo_Exhaust_{idx}", radius=0.45, height=0.2, loc=(sx, -0.2, 5.75), mat=mats['steel'], parent=root_obj)
        add_torus(collection, f"Silo_Emissive_Ring_{idx}", major_r=0.48, minor_r=0.04, loc=(sx, -0.2, 5.7), mat=mats['em_orange'], parent=root_obj)

        # EXTERNAL GREEBLE CAGE (6 Vertical Pillars + Horizontal Cage Rings)
        for col_idx in range(6):
            ang = math.radians(col_idx * 60)
            px = sx + math.cos(ang) * 1.14
            py = -0.2 + math.sin(ang) * 1.14
            add_cylinder(collection, f"Silo_Pillar_{idx}_{col_idx}", radius=0.045, height=4.2, loc=(px, py, 3.1), mat=mats['steel'], parent=root_obj)

        for ring_z in [1.8, 2.5, 3.7, 4.4]:
            add_torus(collection, f"Silo_CageRing_{idx}_{ring_z}", major_r=1.14, minor_r=0.03, loc=(sx, -0.2, ring_z), mat=mats['steel'], parent=root_obj)

        # Front Pressure Meter Panel
        add_box(collection, f"Silo_Meter_Box_{idx}", size=(0.25, 0.1, 0.35), loc=(sx, -1.28, 2.8), mat=mats['graphite'], parent=root_obj)
        add_cylinder(collection, f"Silo_Meter_Dial_{idx}", radius=0.08, height=0.04, loc=(sx, -1.33, 2.8), rot=(math.radians(90), 0, 0), mat=mats['em_green'], parent=root_obj)

    # Interconnecting Pipes (Connecting Silos together & to Center Hab)
    add_cylinder(collection, "Pipe_Silo_Connect_Top", radius=0.12, height=2.2, loc=(-4.8, -0.2, 4.5), rot=(0, math.radians(90), 0), mat=mats['steel'], parent=root_obj)
    add_cylinder(collection, "Pipe_Silo_Connect_Bot", radius=0.12, height=2.2, loc=(-4.8, -0.2, 1.8), rot=(0, math.radians(90), 0), mat=mats['steel'], parent=root_obj)
    
    # Large Manifold Elbow Pipe into Central Hab
    add_cylinder(collection, "Pipe_Hab_Manifold_1", radius=0.16, height=1.6, loc=(-2.6, -0.8, 3.5), rot=(0, math.radians(90), 0), mat=mats['steel'], parent=root_obj)
    add_cylinder(collection, "Pipe_Hab_Manifold_2", radius=0.16, height=1.6, loc=(-2.6, 0.4, 3.5), rot=(0, math.radians(90), 0), mat=mats['steel'], parent=root_obj)

    # --------------------------------------------------------------------------
    # 4. RIGHT MODULE - THERMAL HVAC COOLING UNIT
    # --------------------------------------------------------------------------
    # Main HVAC Body
    hvac_body = add_box(collection, "HVAC_Main_Body", size=(4.6, 5.6, 3.4), loc=(4.6, -0.2, 2.5), mat=mats['orange'], parent=root_obj)
    hvac_roof = add_box(collection, "HVAC_Roof_Cap", size=(4.65, 5.65, 0.25), loc=(4.6, -0.2, 4.25), mat=mats['graphite'], parent=root_obj)

    # TOP 2X2 EXHAUST FAN ARRAY
    fan_positions = [
        (3.6, -1.6), (5.6, -1.6),
        (3.6, 1.2),  (5.6, 1.2)
    ]
    for f_idx, (fx, fy) in enumerate(fan_positions):
        # Circular Fan Housing Rim
        add_cylinder(collection, f"HVAC_Fan_Rim_{f_idx}", radius=0.72, height=0.3, loc=(fx, fy, 4.4), mat=mats['graphite'], parent=root_obj)
        # Inner Recessed Cavity
        add_cylinder(collection, f"HVAC_Fan_Cavity_{f_idx}", radius=0.62, height=0.1, loc=(fx, fy, 4.3), mat=mats['fan_black'], parent=root_obj)
        # Center Motor Hub with Emissive Light
        add_cylinder(collection, f"HVAC_Fan_Hub_{f_idx}", radius=0.20, height=0.15, loc=(fx, fy, 4.35), mat=mats['steel'], parent=root_obj)
        add_cylinder(collection, f"HVAC_Fan_Dot_{f_idx}", radius=0.08, height=0.05, loc=(fx, fy, 4.43), mat=mats['em_orange'], parent=root_obj)
        
        # 6 Fan Blades
        for b_idx in range(6):
            b_ang = math.radians(b_idx * 60)
            bx = fx + math.cos(b_ang) * 0.38
            by = fy + math.sin(b_ang) * 0.38
            add_box(collection, f"HVAC_Blade_{f_idx}_{b_idx}", size=(0.4, 0.12, 0.02), loc=(bx, by, 4.35), rot=(0, 0, b_ang + math.radians(20)), mat=mats['steel'], parent=root_obj)
            
        # Top Protective Grille Ring
        add_torus(collection, f"HVAC_Fan_Grille_{f_idx}", major_r=0.65, minor_r=0.025, loc=(fx, fy, 4.56), mat=mats['steel'], parent=root_obj)

    # SIDE RADIATOR VENTS / LOUVERS (3 Panels on Right Wall)
    for p_idx, py in enumerate([-1.8, -0.2, 1.4]):
        add_box(collection, f"HVAC_Louver_Frame_{p_idx}", size=(0.15, 1.2, 2.2), loc=(6.92, py, 2.5), mat=mats['graphite'], parent=root_obj)
        for l_idx in range(7):
            lz = 1.6 + (l_idx * 0.28)
            add_box(collection, f"HVAC_Louver_Slat_{p_idx}_{l_idx}", size=(0.18, 1.1, 0.04), loc=(6.94, py, lz), rot=(math.radians(30), 0, 0), mat=mats['steel'], parent=root_obj)

    # REAR VERTICAL INLINE FAN ARRAY (3 Fans on Back Wall)
    add_box(collection, "HVAC_Rear_Cowl", size=(3.2, 0.35, 1.6), loc=(4.6, 2.65, 2.6), mat=mats['graphite'], parent=root_obj)
    for r_idx, rx in enumerate([3.6, 4.6, 5.6]):
        add_cylinder(collection, f"HVAC_Rear_Fan_Rim_{r_idx}", radius=0.45, height=0.15, loc=(rx, 2.75, 2.6), rot=(math.radians(90), 0, 0), mat=mats['steel'], parent=root_obj)
        add_cylinder(collection, f"HVAC_Rear_Fan_Hub_{r_idx}", radius=0.12, height=0.10, loc=(rx, 2.78, 2.6), rot=(math.radians(90), 0, 0), mat=mats['em_orange'], parent=root_obj)

    # --------------------------------------------------------------------------
    # 5. AUTOMATED DOUBLE-BARREL DEFENSE TURRETS
    # --------------------------------------------------------------------------
    turret_configs = [
        ("Turret_Central_Roof", (-1.2, -1.4, 4.4)),
        ("Turret_HVAC_Shoulder", (4.6, 1.4, 4.4))
    ]
    for t_name, t_pos in turret_configs:
        # Rotating Base Cupola
        add_cylinder(collection, f"{t_name}_Base", radius=0.55, height=0.20, loc=t_pos, mat=mats['graphite'], parent=root_obj)
        
        # Armored Housing Head
        head_z = t_pos[2] + 0.25
        t_head = add_box(collection, f"{t_name}_Head", size=(0.7, 0.8, 0.45), loc=(t_pos[0], t_pos[1], head_z), mat=mats['graphite'], parent=root_obj)
        t_visor = add_box(collection, f"{t_name}_Visor", size=(0.72, 0.2, 0.12), loc=(t_pos[0], t_pos[1] - 0.25, head_z + 0.05), mat=mats['orange'], parent=root_obj)
        
        # Targeting Optic Eye
        add_cylinder(collection, f"{t_name}_Optic", radius=0.07, height=0.06, loc=(t_pos[0], t_pos[1] - 0.41, head_z + 0.08), rot=(math.radians(90), 0, 0), mat=mats['em_red'], parent=root_obj)

        # Double Gun Barrels
        for b_side in [-0.16, 0.16]:
            bx = t_pos[0] + b_side
            by = t_pos[1] - 0.75
            # Main Barrel Tube
            add_cylinder(collection, f"{t_name}_Barrel_{b_side}", radius=0.045, height=0.85, loc=(bx, by, head_z - 0.04), rot=(math.radians(90), 0, 0), mat=mats['steel'], parent=root_obj)
            # Stepped Muzzle Brake
            add_cylinder(collection, f"{t_name}_Muzzle_{b_side}", radius=0.06, height=0.18, loc=(bx, by - 0.35, head_z - 0.04), rot=(math.radians(90), 0, 0), mat=mats['graphite'], parent=root_obj)

    # --------------------------------------------------------------------------
    # 6. ROOF COMMS ARRAY & EMISSIVE WARNING BEACONS
    # --------------------------------------------------------------------------
    # Comms Mast Tower
    add_cylinder(collection, "Comms_Mast_Main", radius=0.05, height=2.4, loc=(0.8, 1.4, 5.4), mat=mats['steel'], parent=root_obj)
    add_box(collection, "Comms_Mast_Cross", size=(0.8, 0.06, 0.06), loc=(0.8, 1.4, 6.2), mat=mats['steel'], parent=root_obj)

    # Satellite Dish Antenna
    add_dome(collection, "Comms_Dish", radius=0.38, height_scale=0.35, loc=(0.8, 1.4, 5.9), rot=(math.radians(40), 0, math.radians(-30)), mat=mats['steel'], parent=root_obj)

    # Emissive Warning Beacons
    add_cylinder(collection, "Beacon_Mast_Top", radius=0.07, height=0.18, loc=(0.8, 1.4, 6.65), mat=mats['em_red'], parent=root_obj)
    add_cylinder(collection, "Beacon_Silo_1", radius=0.07, height=0.18, loc=(-3.7, -0.2, 5.9), mat=mats['em_white'], parent=root_obj)
    add_cylinder(collection, "Beacon_Silo_2", radius=0.07, height=0.18, loc=(-5.9, -0.2, 5.9), mat=mats['em_white'], parent=root_obj)

    print(f"Total objects created: {len(collection.objects)}")
    return collection, root_obj

# ==============================================================================
#  EXPORT GLB & STUDIO RENDER PNG PIPELINE
# ==============================================================================

def main():
    print("Starting Sci-Fi Terrestrial Outpost construction...")
    collection, root_obj = create_outpost()
    
    # --------------------------------------------------------------------------
    # EXPORT GLB FILE
    # --------------------------------------------------------------------------
    glb_path = r"E:\naves mmo\client\assets\estacion_outpost_refina.glb"
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    
    print(f"Exporting GLB file to: {glb_path}")
    
    # Select root & all outpost mesh objects for clean export
    bpy.ops.object.select_all(action='DESELECT')
    for ob in collection.objects:
        ob.select_set(True)
    bpy.context.view_layer.objects.active = root_obj
    
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False
    )
    print("GLB export completed successfully!")

    # --------------------------------------------------------------------------
    # LIGHTING & CAMERA SETUP FOR STUDIO PREVIEW RENDER
    # --------------------------------------------------------------------------
    world = bpy.data.worlds.new("Studio_World")
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.02, 0.03, 0.05, 1.0) # Slate Blueprint Dark Background
        bg_node.inputs['Strength'].default_value = 0.8
    bpy.context.scene.world = world

    # Key Sun Light (Warm directional sunlight)
    key_light_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_light_data.energy = 6.5
    key_light_data.color = (1.0, 0.95, 0.88)
    key_light_obj = bpy.data.objects.new(name="Sun_Key", object_data=key_light_data)
    key_light_obj.location = (20, -25, 30)
    key_light_obj.rotation_euler = (math.radians(48), math.radians(25), math.radians(-35))
    collection.objects.link(key_light_obj)

    # Cool Fill Light (Planetary atmosphere reflection)
    fill_light_data = bpy.data.lights.new(name="Sun_Fill_Cool", type='SUN')
    fill_light_data.energy = 2.8
    fill_light_data.color = (0.35, 0.65, 1.0)
    fill_light_obj = bpy.data.objects.new(name="Sun_Fill_Cool", object_data=fill_light_data)
    fill_light_obj.location = (-25, 20, 15)
    fill_light_obj.rotation_euler = (math.radians(-40), math.radians(-25), math.radians(125))
    collection.objects.link(fill_light_obj)

    # Rim Back Light (Silhouette & Bevel highlight)
    rim_light_data = bpy.data.lights.new(name="Sun_Rim", type='SUN')
    rim_light_data.energy = 4.0
    rim_light_data.color = (1.0, 0.85, 0.65)
    rim_light_obj = bpy.data.objects.new(name="Sun_Rim", object_data=rim_light_data)
    rim_light_obj.location = (-15, -25, 20)
    rim_light_obj.rotation_euler = (math.radians(60), math.radians(-40), math.radians(-110))
    collection.objects.link(rim_light_obj)

    # Camera with TRACK_TO Constraint
    target_obj = bpy.data.objects.new("Cam_Target", None)
    target_obj.location = (0, -0.2, 2.5)
    collection.objects.link(target_obj)

    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 42 # 42mm lens for hero 3/4 isometric perspective
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)
    cam_obj.location = (16.5, -19.5, 11.5) # 3/4 isometric hero angle
    collection.objects.link(cam_obj)

    track_constraint = cam_obj.constraints.new(type='TRACK_TO')
    track_constraint.target = target_obj
    track_constraint.track_axis = 'TRACK_NEGATIVE_Z'
    track_constraint.up_axis = 'UP_Y'

    scene = bpy.context.scene
    scene.camera = cam_obj

    # --------------------------------------------------------------------------
    # RENDER PREVIEW IMAGE PNG (CYCLES)
    # --------------------------------------------------------------------------
    preview_path = r"E:\naves mmo\blender\estacion_outpost_refina_preview.png"
    os.makedirs(os.path.dirname(preview_path), exist_ok=True)

    print("Configuring Cycles Render Engine...")
    scene.render.engine = 'CYCLES'
    scene.cycles.device = 'CPU'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.filepath = preview_path

    print(f"Rendering high-resolution preview PNG to: {preview_path}...")
    bpy.ops.render.render(write_still=True)
    print("Preview render saved successfully!")
    print("Pipeline execution complete.")

if __name__ == "__main__":
    main()
