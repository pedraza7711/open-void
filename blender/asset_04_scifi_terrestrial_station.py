import bpy
import math
import random
import os

# ==============================================================================
# 1. SCENE INITIALIZATION & CLEANUP
# ==============================================================================
def init_scene():
    # Remove existing objects, meshes, materials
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
        
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0

init_scene()

# Main Collection
main_coll = bpy.data.collections.new("SciFi_Terrestrial_Station")
bpy.context.scene.collection.children.link(main_coll)

# ==============================================================================
# 2. MATERIAL CREATION & SHADING AAA
# ==============================================================================
def create_pbr_mat(name, color=(0.8, 0.8, 0.8, 1.0), metallic=0.0, roughness=0.5,
                   emission_color=(0, 0, 0, 1.0), emission_strength=0.0, bump_strength=0.05):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_out.location = (300, 0)
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (0, 0)
    links.new(bsdf.outputs['BSDF'], node_out.inputs['Surface'])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = color
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = metallic
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = roughness
        
    if emission_strength > 0:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength
            
    if bump_strength > 0:
        tex_noise = nodes.new(type='ShaderNodeTexNoise')
        tex_noise.location = (-400, -150)
        tex_noise.inputs['Scale'].default_value = 50.0
        tex_noise.inputs['Detail'].default_value = 5.0
        
        bump = nodes.new(type='ShaderNodeBump')
        bump.location = (-200, -150)
        bump.inputs['Strength'].default_value = bump_strength
        
        links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
        
    return mat

def create_hazard_stripe_mat(name="Mat_HazardStripe"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_out.location = (400, 0)
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (150, 0)
    links.new(bsdf.outputs['BSDF'], node_out.inputs['Surface'])
    bsdf.inputs['Metallic'].default_value = 0.2
    bsdf.inputs['Roughness'].default_value = 0.4
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-600, 0)
    
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.location = (-420, 0)
    mapping.inputs['Rotation'].default_value[2] = math.radians(45.0)
    mapping.inputs['Scale'].default_value[0] = 6.0
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.location = (-250, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    
    val_to_rgb = nodes.new(type='ShaderNodeValToRGB')
    val_to_rgb.location = (-70, 0)
    val_to_rgb.color_ramp.interpolation = 'CONSTANT'
    val_to_rgb.color_ramp.elements[0].position = 0.0
    val_to_rgb.color_ramp.elements[0].color = (1.0, 0.6, 0.0, 1.0) # #FF9900 Hazard Yellow
    val_to_rgb.color_ramp.elements.new(0.5)
    val_to_rgb.color_ramp.elements[1].color = (0.1, 0.1, 0.1, 1.0) # #1A1A1A Dark
    links.new(wave.outputs['Color'], val_to_rgb.inputs['Fac'])
    
    links.new(val_to_rgb.outputs['Color'], bsdf.inputs['Base Color'])
    return mat

def create_gui_screen_mat(name="Mat_CyanGUI"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_out.location = (400, 0)
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (150, 0)
    links.new(bsdf.outputs['BSDF'], node_out.inputs['Surface'])
    
    # Dark cyan screen background
    bsdf.inputs['Base Color'].default_value = (0.0, 0.08, 0.12, 1.0)
    if 'Emission Color' in bsdf.inputs:
        bsdf.inputs['Emission Color'].default_value = (0.0, 0.898, 1.0, 1.0)
    elif 'Emission' in bsdf.inputs:
        bsdf.inputs['Emission'].default_value = (0.0, 0.898, 1.0, 1.0)
    bsdf.inputs['Emission Strength'].default_value = 8.0
    bsdf.inputs['Roughness'].default_value = 0.1
    return mat

# Instantiate Materials
mat_orange = create_pbr_mat("Mat_IndustrialOrange", color=(0.902, 0.361, 0.0, 1.0), metallic=0.15, roughness=0.35, bump_strength=0.08)
mat_graphite = create_pbr_mat("Mat_GraphiteSteel", color=(0.169, 0.176, 0.200, 1.0), metallic=0.85, roughness=0.25, bump_strength=0.06)
mat_dark_metal = create_pbr_mat("Mat_DarkMetal", color=(0.110, 0.114, 0.129, 1.0), metallic=0.90, roughness=0.30, bump_strength=0.07)
mat_carbide = create_pbr_mat("Mat_CarbideSteel", color=(0.290, 0.302, 0.333, 1.0), metallic=0.95, roughness=0.18, bump_strength=0.04)
mat_silver = create_pbr_mat("Mat_SilverMech", color=(0.502, 0.522, 0.565, 1.0), metallic=0.80, roughness=0.25, bump_strength=0.03)

# Emissive Materials
mat_cyan_refrig = create_pbr_mat("Mat_CyanRefrigerant", color=(0.0, 0.898, 1.0, 1.0), metallic=0.1, roughness=0.1,
                                 emission_color=(0.0, 0.898, 1.0, 1.0), emission_strength=8.0)
mat_cyan_crystal = create_pbr_mat("Mat_CyanCrystal", color=(0.0, 0.898, 1.0, 1.0), metallic=0.0, roughness=0.1,
                                  emission_color=(0.0, 0.898, 1.0, 1.0), emission_strength=12.0)
mat_purple_crystal = create_pbr_mat("Mat_PurpleCrystal", color=(0.690, 0.188, 1.0, 1.0), metallic=0.0, roughness=0.1,
                                    emission_color=(0.690, 0.188, 1.0, 1.0), emission_strength=12.0)

mat_hazard = create_hazard_stripe_mat("Mat_HazardStripe")
mat_gui = create_gui_screen_mat("Mat_CyanGUI")
mat_cave_rock = create_pbr_mat("Mat_CaveRock", color=(0.110, 0.102, 0.094, 1.0), metallic=0.05, roughness=0.90, bump_strength=0.25)


# ==============================================================================
# 3. MESH MESH GENERATORS & PRIMITIVES
# ==============================================================================
def create_mesh_obj(name, verts, faces, material=None, collection=main_coll):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    if material:
        obj.data.materials.append(material)
    collection.objects.link(obj)
    return obj

def create_box(name, center, size, material=None, collection=main_coll):
    cx, cy, cz = center
    sx, sy, sz = size[0]/2.0, size[1]/2.0, size[2]/2.0
    verts = [
        (cx - sx, cy - sy, cz - sz),
        (cx + sx, cy - sy, cz - sz),
        (cx + sx, cy + sy, cz - sz),
        (cx - sx, cy + sy, cz - sz),
        (cx - sx, cy - sy, cz + sz),
        (cx + sx, cy - sy, cz + sz),
        (cx + sx, cy + sy, cz + sz),
        (cx - sx, cy + sy, cz + sz),
    ]
    faces = [
        (0, 1, 2, 3), # bottom
        (4, 7, 6, 5), # top
        (0, 4, 5, 1), # front
        (1, 5, 6, 2), # right
        (2, 6, 7, 3), # back
        (3, 7, 4, 0), # left
    ]
    return create_mesh_obj(name, verts, faces, material=material, collection=collection)

def create_cylinder(name, center, radius, height, segments=16, axis='Z', material=None, collection=main_coll):
    cx, cy, cz = center
    verts = []
    half_h = height / 2.0
    
    # Bottom circle & top circle
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        cos_a = math.cos(angle) * radius
        sin_a = math.sin(angle) * radius
        if axis == 'Z':
            verts.append((cx + cos_a, cy + sin_a, cz - half_h))
            verts.append((cx + cos_a, cy + sin_a, cz + half_h))
        elif axis == 'Y':
            verts.append((cx + cos_a, cy - half_h, cz + sin_a))
            verts.append((cx + cos_a, cy + half_h, cz + sin_a))
        elif axis == 'X':
            verts.append((cx - half_h, cy + cos_a, cz + sin_a))
            verts.append((cx + half_h, cy + cos_a, cz + sin_a))
            
    faces = []
    # Side quads
    for i in range(segments):
        ni = (i + 1) % segments
        b1, t1 = i * 2, i * 2 + 1
        b2, t2 = ni * 2, ni * 2 + 1
        faces.append((b1, b2, t2, t1))
        
    # Caps
    bottom_cap = [i * 2 for i in range(segments-1, -1, -1)]
    top_cap = [i * 2 + 1 for i in range(segments)]
    faces.append(bottom_cap)
    faces.append(top_cap)
    
    return create_mesh_obj(name, verts, faces, material=material, collection=collection)

def create_frustum_cone(name, center, r1, r2, height, segments=16, axis='Z', material=None, collection=main_coll):
    cx, cy, cz = center
    verts = []
    half_h = height / 2.0
    
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        cos_a = math.cos(angle)
        sin_a = math.sin(angle)
        if axis == 'Z':
            verts.append((cx + cos_a * r1, cy + sin_a * r1, cz - half_h))
            verts.append((cx + cos_a * r2, cy + sin_a * r2, cz + half_h))
        elif axis == 'Y':
            verts.append((cx + cos_a * r1, cy - half_h, cz + sin_a * r1))
            verts.append((cx + cos_a * r2, cy + half_h, cz + sin_a * r2))
        elif axis == 'X':
            verts.append((cx - half_h, cy + cos_a * r1, cz + sin_a * r1))
            verts.append((cx + half_h, cy + cos_a * r2, cz + sin_a * r2))
            
    faces = []
    for i in range(segments):
        ni = (i + 1) % segments
        b1, t1 = i * 2, i * 2 + 1
        b2, t2 = ni * 2, ni * 2 + 1
        faces.append((b1, b2, t2, t1))
        
    if r1 > 0:
        faces.append([i * 2 for i in range(segments-1, -1, -1)])
    if r2 > 0:
        faces.append([i * 2 + 1 for i in range(segments)])
        
    return create_mesh_obj(name, verts, faces, material=material, collection=collection)

def create_octagonal_prism(name, center, radius, height, axis='Y', material=None, collection=main_coll):
    return create_cylinder(name, center, radius, height, segments=8, axis=axis, material=material, collection=collection)

def create_crystal(name, base_loc, scale=(0.3, 0.3, 1.2), rot_euler=(0,0,0), material=mat_cyan_crystal, collection=main_coll):
    # 6-sided faceted pointed crystal
    bx, by, bz = base_loc
    sx, sy, sz = scale
    verts = []
    segments = 6
    for i in range(segments):
        angle = 2.0 * math.pi * i / segments
        vx = math.cos(angle) * sx
        vy = math.sin(angle) * sy
        verts.append((bx + vx, by + vy, bz))
        verts.append((bx + vx * 0.85, by + vy * 0.85, bz + sz * 0.7))
        
    # Top point vertex
    verts.append((bx, by, bz + sz))
    top_idx = len(verts) - 1
    
    faces = []
    # Lower sides
    for i in range(segments):
        ni = (i + 1) % segments
        b1, t1 = i * 2, i * 2 + 1
        b2, t2 = ni * 2, ni * 2 + 1
        faces.append((b1, b2, t2, t1))
        
    # Pointed top faces
    for i in range(segments):
        ni = (i + 1) % segments
        t1 = i * 2 + 1
        t2 = ni * 2 + 1
        faces.append((t1, t2, top_idx))
        
    faces.append([i * 2 for i in range(segments-1, -1, -1)]) # base
    
    obj = create_mesh_obj(name, verts, faces, material=material, collection=collection)
    obj.rotation_euler = rot_euler
    return obj

def create_pyramid_tooth(name, center, size=(0.15, 0.15, 0.25), rot_euler=(0,0,0), material=mat_carbide, collection=main_coll):
    cx, cy, cz = center
    sx, sy, sz = size[0]/2.0, size[1]/2.0, size[2]
    verts = [
        (cx - sx, cy - sy, cz),
        (cx + sx, cy - sy, cz),
        (cx + sx, cy + sy, cz),
        (cx - sx, cy + sy, cz),
        (cx, cy, cz + sz)
    ]
    faces = [
        (0, 1, 2, 3), # base
        (0, 4, 1),
        (1, 4, 2),
        (2, 4, 3),
        (3, 4, 0)
    ]
    obj = create_mesh_obj(name, verts, faces, material=material, collection=collection)
    obj.rotation_euler = rot_euler
    return obj

# ==============================================================================
# 4. COMPONENT 1: CAVE GROUND BASE & GLOWING CRYSTALS
# ==============================================================================
def build_cave_base_and_crystals():
    # Rocky cave floor mesh (18m x 18m) with pit under vertical drill (x=0, y=-1.5)
    grid_res = 24
    size = 18.0
    step = size / (grid_res - 1)
    half_s = size / 2.0
    
    verts = []
    for r in range(grid_res):
        y = -half_s + r * step
        for c in range(grid_res):
            x = -half_s + c * step
            # Distance from drill basin (0, -1.5)
            dist_drill = math.sqrt((x - 0.0)**2 + (y - (-1.5))**2)
            z_dip = -0.6 * math.exp(-(dist_drill / 2.5)**2)
            
            # Procedural uneven rock terrain elevation
            z_rock = 0.25 * math.sin(x * 0.4) * math.cos(y * 0.4) + 0.15 * math.sin(x * 0.9 + y * 0.7)
            if abs(x) > 6.0 or abs(y) > 6.0:
                z_rock += (max(abs(x), abs(y)) - 6.0) * 0.25 # raised cavern walls
                
            z = -0.6 + z_rock + z_dip
            verts.append((x, y, z))
            
    faces = []
    for r in range(grid_res - 1):
        for c in range(grid_res - 1):
            v0 = r * grid_res + c
            v1 = v0 + 1
            v2 = (r + 1) * grid_res + c + 1
            v3 = (r + 1) * grid_res + c
            faces.append((v0, v1, v2, v3))
            
    cave_obj = create_mesh_obj("CaveGround", verts, faces, material=mat_cave_rock)
    
    # Scatter 16 rock boulders
    random.seed(42)
    for i in range(16):
        rx = random.uniform(-7.5, 7.5)
        ry = random.uniform(-7.5, 7.5)
        if math.sqrt(rx**2 + (ry+1.5)**2) < 2.0:
            continue # skip drill pit center
        rz = -0.4
        create_box(f"RockBoulder_{i}", (rx, ry, rz),
                   (random.uniform(0.6, 1.6), random.uniform(0.6, 1.6), random.uniform(0.4, 0.9)),
                   material=mat_cave_rock)

    # Glowing Crystal Clusters (Cyan & Purple)
    # Cyan clusters near drill pit and front
    cyan_cluster_locs = [
        (1.8, -1.2, -0.6), (-1.8, -1.8, -0.6), (0.8, -3.2, -0.65), (-1.2, -3.0, -0.65),
        (3.2, -2.5, -0.5), (-3.2, -1.0, -0.5), (2.2, 0.5, -0.55), (-2.0, 1.2, -0.55)
    ]
    for ci, cloc in enumerate(cyan_cluster_locs):
        num_c = random.randint(5, 8)
        for cj in range(num_c):
            ox = random.uniform(-0.35, 0.35)
            oy = random.uniform(-0.35, 0.35)
            c_scale = (random.uniform(0.08, 0.18), random.uniform(0.08, 0.18), random.uniform(0.6, 1.4))
            rot_e = (math.radians(random.uniform(-25, 25)), math.radians(random.uniform(-25, 25)), math.radians(random.uniform(0, 360)))
            create_crystal(f"Crystal_Cyan_{ci}_{cj}", (cloc[0]+ox, cloc[1]+oy, cloc[2]),
                           scale=c_scale, rot_euler=rot_e, material=mat_cyan_crystal)

    # Purple clusters around rear and side outcroppings
    purple_cluster_locs = [
        (3.8, 2.5, -0.4), (-3.8, 2.2, -0.4), (1.5, 4.5, -0.45), (-1.5, 4.8, -0.45),
        (4.2, -0.5, -0.4), (-4.2, -0.2, -0.4)
    ]
    for ci, cloc in enumerate(purple_cluster_locs):
        num_c = random.randint(5, 7)
        for cj in range(num_c):
            ox = random.uniform(-0.35, 0.35)
            oy = random.uniform(-0.35, 0.35)
            c_scale = (random.uniform(0.09, 0.20), random.uniform(0.09, 0.20), random.uniform(0.7, 1.5))
            rot_e = (math.radians(random.uniform(-20, 20)), math.radians(random.uniform(-20, 20)), math.radians(random.uniform(0, 360)))
            create_crystal(f"Crystal_Purple_{ci}_{cj}", (cloc[0]+ox, cloc[1]+oy, cloc[2]),
                           scale=c_scale, rot_euler=rot_e, material=mat_purple_crystal)

build_cave_base_and_crystals()

# ==============================================================================
# 5. COMPONENT 2: MAIN LATTICE CHASSIS & COOLANT PIPING
# ==============================================================================
def build_lattice_chassis():
    # 4 Main Vertical Graphite Steel Support Columns with ground anchor footings
    col_coords = [(-2.2, -3.5), (2.2, -3.5), (-2.2, 3.5), (2.2, 3.5)]
    for idx, (cx, cy) in enumerate(col_coords):
        # Vertical column
        create_box(f"ChassisCol_{idx}", (cx, cy, 1.6), (0.45, 0.45, 3.6), material=mat_graphite)
        # Foot pad
        create_box(f"ChassisFoot_{idx}", (cx, cy, -0.3), (0.85, 0.85, 0.3), material=mat_dark_metal)
        # Structural gusset plate
        create_box(f"GussetPlate_{idx}", (cx, cy, 0.2), (0.65, 0.65, 0.15), material=mat_dark_metal)

    # Perimeter Girders (Lower & Upper levels)
    for z in [0.4, 3.2]:
        # Longitudinal side girders (Y-axis)
        create_box(f"Girder_Long_L_{z}", (-2.2, 0.0, z), (0.35, 7.0, 0.35), material=mat_graphite)
        create_box(f"Girder_Long_R_{z}", (2.2, 0.0, z), (0.35, 7.0, 0.35), material=mat_graphite)
        # Transverse front & rear cross girders (X-axis)
        create_box(f"Girder_Cross_Front_{z}", (0.0, -3.5, z), (4.4, 0.35, 0.35), material=mat_hazard if z==3.2 else mat_graphite)
        create_box(f"Girder_Cross_Rear_{z}", (0.0, 3.5, z), (4.4, 0.35, 0.35), material=mat_graphite)
        create_box(f"Girder_Cross_Mid_{z}", (0.0, 0.0, z), (4.4, 0.35, 0.35), material=mat_graphite)

    # X-Bracing Truss Beams along left and right frame walls
    for side, x_pos in [("L", -2.2), ("R", 2.2)]:
        # 2 bays along Y (-3.5 to 0.0, 0.0 to 3.5)
        for bay, (y1, y2) in enumerate([(-3.5, 0.0), (0.0, 3.5)]):
            mid_y = (y1 + y2) / 2.0
            # Diagonal 1
            create_box(f"TrussDiag1_{side}_{bay}", (x_pos, mid_y, 1.8), (0.15, 3.6, 0.15), material=mat_graphite)
            # Diagonal 2
            create_box(f"TrussDiag2_{side}_{bay}", (x_pos, mid_y, 1.8), (0.15, 3.6, 0.15), material=mat_graphite)

    # Cyan Emissive Refrigerant Piping Network
    # Main longitudinal coolant lines running along top girders
    create_cylinder("RefrigPipe_Top_L", (-2.0, 0.0, 3.45), radius=0.08, height=7.2, axis='Y', material=mat_cyan_refrig)
    create_cylinder("RefrigPipe_Top_R", (2.0, 0.0, 3.45), radius=0.08, height=7.2, axis='Y', material=mat_cyan_refrig)
    # Manifold Glow Joints
    for y_m in [-3.5, -1.5, 0.0, 1.5, 3.5]:
        create_cylinder(f"PipeJoint_L_{y_m}", (-2.0, y_m, 3.45), radius=0.13, height=0.25, axis='Y', material=mat_silver)
        create_cylinder(f"PipeJoint_R_{y_m}", (2.0, y_m, 3.45), radius=0.13, height=0.25, axis='Y', material=mat_silver)
        
    # Vertical coolant feed risers
    create_cylinder("RefrigPipe_Vert_L", (-2.0, -3.5, 1.9), radius=0.07, height=2.8, axis='Z', material=mat_cyan_refrig)
    create_cylinder("RefrigPipe_Vert_R", (2.0, -3.5, 1.9), radius=0.07, height=2.8, axis='Z', material=mat_cyan_refrig)

build_lattice_chassis()

# ==============================================================================
# 6. COMPONENT 3: FRONT OCTAGONAL ENTRANCE MODULE & HATCH
# ==============================================================================
def build_octagonal_front_module():
    mod_center = (2.1, -2.6, 1.9)
    
    # Octagonal Main Entrance Hull (Industrial Orange #E65C00)
    hull = create_octagonal_prism("OctagonalEntranceHull", mod_center, radius=1.45, height=2.6, axis='Y', material=mat_orange)
    
    # Front Recessed Hatch Assembly
    hatch_center = (2.1, -3.92, 1.9)
    # Outer hatch frame collar
    create_octagonal_prism("HatchOuterFrame", hatch_center, radius=1.25, height=0.25, axis='Y', material=mat_dark_metal)
    # Recessed door plate
    create_cylinder("HatchDoorPlate", (2.1, -3.85, 1.9), radius=1.05, height=0.15, axis='Y', material=mat_graphite)
    # Circular viewport window
    create_cylinder("HatchViewport", (2.1, -3.95, 2.2), radius=0.3, height=0.08, axis='Y', material=mat_cyan_refrig)
    
    # 12 Radial Locking Bolt Heads on Hatch Rim
    for b in range(12):
        angle = 2.0 * math.pi * b / 12
        bx = 2.1 + math.cos(angle) * 0.95
        bz = 1.9 + math.sin(angle) * 0.95
        create_cylinder(f"HatchBolt_{b}", (bx, -3.94, bz), radius=0.045, height=0.08, axis='Y', material=mat_silver)
        
    # Mounted Cyan GUI Screen to the Right of the Hatch (#00E5FF)
    gui_center = (3.45, -3.5, 1.9)
    # Screen bevel frame
    create_box("GUIScreenFrame", gui_center, (0.12, 0.85, 0.65), material=mat_dark_metal)
    # Active Emissive GUI Display Surface
    create_box("GUIScreenDisplay", (3.52, -3.5, 1.9), (0.04, 0.75, 0.55), material=mat_gui)
    
    # Industrial Curved Hydraulic Conduits / Cables connecting module to main chassis frame
    conduit_paths = [
        ((1.0, -2.2, 2.8), (1.8, -2.4, 3.2)),
        ((1.0, -2.2, 1.0), (1.8, -2.4, 0.6)),
        ((3.2, -2.0, 2.6), (2.3, -1.0, 3.2)),
        ((3.2, -2.0, 1.2), (2.3, -1.0, 0.6))
    ]
    for idx, (p1, p2) in enumerate(conduit_paths):
        mid_p = ((p1[0]+p2[0])/2.0, (p1[1]+p2[1])/2.0, (p1[2]+p2[2])/2.0 + 0.3)
        create_cylinder(f"HydraulicConduit_{idx}_a", ((p1[0]+mid_p[0])/2.0, (p1[1]+mid_p[1])/2.0, (p1[2]+mid_p[2])/2.0),
                        radius=0.065, height=1.2, axis='X', material=mat_dark_metal)
        create_cylinder(f"HydraulicConduit_{idx}_b", ((mid_p[0]+p2[0])/2.0, (mid_p[1]+p2[1])/2.0, (mid_p[2]+p2[2])/2.0),
                        radius=0.065, height=1.2, axis='Z', material=mat_dark_metal)

    # Orange Warning Light on Module Roof
    create_cylinder("WarningLightBase", (2.1, -2.6, 3.4), radius=0.15, height=0.15, axis='Z', material=mat_dark_metal)
    create_cylinder("WarningLightGlass", (2.1, -2.6, 3.55), radius=0.11, height=0.18, axis='Z', material=mat_orange)

build_octagonal_front_module()

# ==============================================================================
# 7. COMPONENT 4: TWIN FRONT ROTARY DRILL HEADS & VERTICAL ANCHOR DRILL
# ==============================================================================
def build_drilling_mechanisms():
    # A. TWIN FRONT ROTARY DRILL HEADS (Left & Right)
    for side, x_pos in [("L", -1.8), ("R", 1.8)]:
        boom_y = -4.2
        drill_y = -6.2
        drill_z = 1.0
        
        # Heavy Hydraulic Articulated Boom Arm
        create_box(f"DrillBoomArm_{side}", (x_pos, boom_y, 1.2), (0.45, 1.8, 0.45), material=mat_graphite)
        create_cylinder(f"DrillPistonPneumatic_{side}", (x_pos * 0.7, boom_y - 0.2, 1.5), radius=0.09, height=1.6, axis='Y', material=mat_silver)
        
        # Drill Motor Casing & Rear Flange
        create_cylinder(f"DrillMotorCase_{side}", (x_pos, drill_y + 0.9, drill_z), radius=0.62, height=0.7, axis='Y', material=mat_dark_metal)
        create_cylinder(f"DrillCoolantRing_{side}", (x_pos, drill_y + 0.9, drill_z), radius=0.67, height=0.2, axis='Y', material=mat_cyan_refrig)
        
        # Stepped Conical Main Drill Head (#1C1D21 & #4A4D55)
        create_frustum_cone(f"DrillConeBase_{side}", (x_pos, drill_y + 0.35, drill_z), r1=0.60, r2=0.42, height=0.5, axis='Y', material=mat_dark_metal)
        create_frustum_cone(f"DrillConeMid_{side}", (x_pos, drill_y - 0.15, drill_z), r1=0.42, r2=0.22, height=0.5, axis='Y', material=mat_dark_metal)
        create_frustum_cone(f"DrillConeTip_{side}", (x_pos, drill_y - 0.55, drill_z), r1=0.22, r2=0.05, height=0.3, axis='Y', material=mat_carbide)
        create_frustum_cone(f"DrillPilotBit_{side}", (x_pos, drill_y - 0.80, drill_z), r1=0.05, r2=0.0, height=0.25, axis='Y', material=mat_carbide)

        # Concentric Carbide Teeth Rings (3 Tiers per drill head)
        # Ring 1 (Base - 12 teeth)
        for t in range(12):
            angle = 2.0 * math.pi * t / 12
            tx = x_pos + math.cos(angle) * 0.56
            tz = drill_z + math.sin(angle) * 0.56
            create_pyramid_tooth(f"Tooth_R1_{side}_{t}", (tx, drill_y + 0.35, tz), size=(0.10, 0.10, 0.18),
                                rot_euler=(math.radians(90), 0, angle), material=mat_carbide)
            
        # Ring 2 (Mid - 10 teeth)
        for t in range(10):
            angle = 2.0 * math.pi * t / 10
            tx = x_pos + math.cos(angle) * 0.38
            tz = drill_z + math.sin(angle) * 0.38
            create_pyramid_tooth(f"Tooth_R2_{side}_{t}", (tx, drill_y - 0.15, tz), size=(0.08, 0.08, 0.15),
                                rot_euler=(math.radians(90), 0, angle), material=mat_carbide)

        # Ring 3 (Near tip - 6 teeth)
        for t in range(6):
            angle = 2.0 * math.pi * t / 6
            tx = x_pos + math.cos(angle) * 0.19
            tz = drill_z + math.sin(angle) * 0.19
            create_pyramid_tooth(f"Tooth_R3_{side}_{t}", (tx, drill_y - 0.55, tz), size=(0.06, 0.06, 0.12),
                                rot_euler=(math.radians(90), 0, angle), material=mat_carbide)

    # B. VERTICAL LOWER ANCHOR DRILL BIT (Pointed down into rock pit)
    anchor_x, anchor_y = 0.0, -1.5
    # Central heavy shaft
    create_cylinder("AnchorDrillShaft", (anchor_x, anchor_y, -0.3), radius=0.32, height=2.4, axis='Z', material=mat_dark_metal)
    
    # Helical Auger Flighting (3 turns simulated via stacked angled disc rings)
    num_auger_turns = 12
    for aug in range(num_auger_turns):
        az = 0.6 - aug * 0.18
        a_angle = aug * math.radians(45.0)
        create_frustum_cone(f"AugerFlight_{aug}", (anchor_x, anchor_y, az), r1=0.72, r2=0.35, height=0.08, axis='Z', material=mat_carbide)
        # Edge carbide cutter tooth
        tx = anchor_x + math.cos(a_angle) * 0.70
        ty = anchor_y + math.sin(a_angle) * 0.70
        create_pyramid_tooth(f"AnchorTooth_{aug}", (tx, ty, az), size=(0.10, 0.10, 0.16), material=mat_carbide)

    # 4 Heavy Hydraulic Stabilization Outrigger Legs pinned into bedrock
    for idx, (ox, oy) in enumerate([(-1.4, -2.6), (1.4, -2.6), (-1.4, -0.4), (1.4, -0.4)]):
        create_cylinder(f"OutriggerLeg_{idx}", (ox, oy, -0.2), radius=0.14, height=1.4, axis='Z', material=mat_graphite)
        create_box(f"OutriggerFootPad_{idx}", (ox, oy, -0.85), (0.5, 0.5, 0.2), material=mat_hazard)

build_drilling_mechanisms()

# ==============================================================================
# 8. COMPONENT 5: SUPERIOR DRILLING RIG TOWER & REAR ENGINE NOZZLES
# ==============================================================================
def build_tower_and_rear_engine():
    # A. SUPERIOR DRILLING TOWER (Vertical Lattice Guide Tower)
    tower_x, tower_y = 0.0, 0.8
    tower_z_start, tower_z_end = 3.4, 8.2
    tower_h = tower_z_end - tower_z_start
    tower_mid_z = (tower_z_start + tower_z_end) / 2.0
    
    # 4 Main Vertical Tower Rail Posts
    for px, py in [(-0.6, 0.3), (0.6, 0.3), (-0.6, 1.3), (0.6, 1.3)]:
        create_box(f"TowerPost_{px}_{py}", (px, py, tower_mid_z), (0.12, 0.12, tower_h), material=mat_graphite)
        
    # Horizontal Lattice Rungs & Cross Ties
    for tz in [4.2, 5.2, 6.2, 7.2, 8.0]:
        create_box(f"TowerRung_Front_{tz}", (0.0, 0.3, tz), (1.2, 0.08, 0.08), material=mat_graphite)
        create_box(f"TowerRung_Rear_{tz}", (0.0, 1.3, tz), (1.2, 0.08, 0.08), material=mat_graphite)
        create_box(f"TowerRung_Left_{tz}", (-0.6, 0.8, tz), (0.08, 1.0, 0.08), material=mat_graphite)
        create_box(f"TowerRung_Right_{tz}", (0.6, 0.8, tz), (0.08, 1.0, 0.08), material=mat_graphite)
        
    # Top Motor Drive Unit & Pulley Winch Assembly
    create_box("TowerTopMotorBlock", (0.0, 0.8, 8.35), (1.5, 1.3, 0.5), material=mat_hazard)
    create_cylinder("TowerWinchDrum", (0.0, 0.8, 8.35), radius=0.35, height=0.9, axis='X', material=mat_dark_metal)
    create_cylinder("TowerPulleyWheel", (0.0, 0.8, 8.8), radius=0.28, height=0.1, axis='X', material=mat_silver)
    
    # Vertical Cable Spool
    create_cylinder("TowerSteelCable", (0.0, 0.8, 5.8), radius=0.03, height=5.0, axis='Z', material=mat_silver)

    # B. REAR SECTION & EXHAUST NOZZLES (POPA)
    rear_x, rear_y, rear_z = 0.0, 3.8, 2.0
    
    # Main Engine Core Box
    create_box("RearEngineCoreBox", (rear_x, rear_y, rear_z), (3.6, 2.2, 2.2), material=mat_graphite)
    # Cooling Radiator Vents
    create_box("EngineRadiatorL", (-1.85, rear_y, rear_z), (0.1, 1.6, 1.4), material=mat_dark_metal)
    create_box("EngineRadiatorR", (1.85, rear_y, rear_z), (0.1, 1.6, 1.4), material=mat_dark_metal)
    
    # 2 Heavy Rear Exhaust Thruster Nozzles with Yellow Hazard Accent Bands
    for side, nx in [("L", -1.3), ("R", 1.3)]:
        nozzle_y = 5.6
        # Main Nozzle Outer Bell (Dark Metal)
        create_frustum_cone(f"ThrusterNozzle_{side}", (nx, nozzle_y, rear_z), r1=0.50, r2=0.72, height=1.5, axis='Y', material=mat_dark_metal)
        # Yellow Hazard Accent Band around rim
        create_cylinder(f"ThrusterRimBand_{side}", (nx, nozzle_y + 0.65, rear_z), radius=0.74, height=0.18, axis='Y', material=mat_hazard)
        # Internal Emissive Heat Sink Grid
        create_cylinder(f"ThrusterInnerGlow_{side}", (nx, nozzle_y, rear_z), radius=0.45, height=1.3, axis='Y', material=mat_cyan_refrig)

build_tower_and_rear_engine()

# ==============================================================================
# 9. APPLY MODIFIERS: BEVEL MODIFIER (0.04m, 3 segments, Weighted Normal)
# ==============================================================================
def apply_modifiers_and_polish():
    for obj in main_coll.objects:
        if obj.type == 'MESH':
            # Skip terrain & crystals for bevel modifier
            if "Cave" in obj.name or "Crystal" in obj.name or "Rock" in obj.name:
                continue
            
            # Bevel modifier: width 0.04m, 3 segments
            bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
            bevel.width = 0.04
            bevel.segments = 3
            bevel.use_clamp_overlap = True
            if hasattr(bevel, 'harden_normals'):
                bevel.harden_normals = True
                
            # Weighted Normal modifier
            wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
            if hasattr(wn, 'keep_sharp'):
                wn.keep_sharp = True

apply_modifiers_and_polish()

# ==============================================================================
# 10. LIGHTING & STUDIO ENVIRONMENT
# ==============================================================================
def setup_lighting():
    # Key Light (Warm 3000W industrial spot)
    key_data = bpy.data.lights.new(name="KeyLightData", type='SPOT')
    key_data.energy = 3500.0
    key_data.spot_size = math.radians(65)
    key_data.color = (1.0, 0.92, 0.82)
    key_obj = bpy.data.objects.new("KeyLight", key_data)
    key_obj.location = (18.0, -18.0, 22.0)
    main_coll.objects.link(key_obj)
    
    # Track Key Light to station center
    track_key = key_obj.constraints.new(type='TRACK_TO')
    
    # Target Empty at (0, 0, 1.0)
    target = bpy.data.objects.new("TargetEmpty", None)
    target.location = (0.0, 0.0, 1.0)
    main_coll.objects.link(target)
    
    track_key.target = target
    track_key.track_axis = 'TRACK_NEGATIVE_Z'
    track_key.up_axis = 'UP_Y'

    # Rim Light (Cool Cyan 2500W spot)
    rim_data = bpy.data.lights.new(name="RimLightData", type='SPOT')
    rim_data.energy = 2500.0
    rim_data.spot_size = math.radians(60)
    rim_data.color = (0.2, 0.85, 1.0)
    rim_obj = bpy.data.objects.new("RimLight", rim_data)
    rim_obj.location = (-16.0, 16.0, 14.0)
    main_coll.objects.link(rim_obj)
    
    track_rim = rim_obj.constraints.new(type='TRACK_TO')
    track_rim.target = target
    track_rim.track_axis = 'TRACK_NEGATIVE_Z'
    track_rim.up_axis = 'UP_Y'

    # Fill Light (Soft neutral 1200W area light)
    fill_data = bpy.data.lights.new(name="FillLightData", type='AREA')
    fill_data.energy = 1200.0
    fill_data.size = 10.0
    fill_data.color = (0.8, 0.85, 0.9)
    fill_obj = bpy.data.objects.new("FillLight", fill_data)
    fill_obj.location = (-12.0, -18.0, 8.0)
    main_coll.objects.link(fill_obj)
    
    track_fill = fill_obj.constraints.new(type='TRACK_TO')
    track_fill.target = target
    track_fill.track_axis = 'TRACK_NEGATIVE_Z'
    track_fill.up_axis = 'UP_Y'

setup_lighting()

# ==============================================================================
# 11. CAMERA SETUP (3/4 ISOMETRIC VIEW)
# ==============================================================================
# Camera location (18.0, -22.0, 14.0) pointing to (0.0, 0.0, 1.0)
cam_data = bpy.data.cameras.new("StudioCamera")
cam_data.lens = 55.0 # Focal length for crisp isometric view
cam_obj = bpy.data.objects.new("Camera", cam_data)
cam_obj.location = (18.0, -22.0, 14.0)
main_coll.objects.link(cam_obj)

scene = bpy.context.scene
scene.camera = cam_obj

# Camera Track To constraint pointing at TargetEmpty (0, 0, 1.0)
cam_target = bpy.data.objects.get("TargetEmpty")
cam_track = cam_obj.constraints.new(type='TRACK_TO')
cam_track.target = cam_target
cam_track.track_axis = 'TRACK_NEGATIVE_Z'
cam_track.up_axis = 'UP_Y'

# ==============================================================================
# 12. RENDER SETTINGS & PREVIEW RENDER PNG
# ==============================================================================
render_png_path = r"E:\naves mmo\blender\scifi_terrestrial_station_preview.png"
os.makedirs(os.path.dirname(render_png_path), exist_ok=True)

scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 64
scene.cycles.use_denoising = True

scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.resolution_percentage = 100
scene.render.image_settings.file_format = 'PNG'
scene.render.image_settings.color_mode = 'RGBA'
scene.render.filepath = render_png_path

print("Rendering preview image to:", render_png_path)
bpy.ops.render.render(write_still=True)
print("Render preview complete!")

# ==============================================================================
# 13. GLB EXPORT
# ==============================================================================
export_glb_path = r"E:\naves mmo\client\assets\scifi_terrestrial_station.glb"
os.makedirs(os.path.dirname(export_glb_path), exist_ok=True)

print("Exporting GLB to:", export_glb_path)
bpy.ops.export_scene.gltf(
    filepath=export_glb_path,
    export_format='GLB',
    use_selection=False,
    export_apply=True
)
print("GLB export complete!")
