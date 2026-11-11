import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler, Matrix

# =============================================================
# Asset 22 - Sci-Fi Base Character Reference #2
# Base de Acantilado con Paneles Solares
# Blender 5.2.1 LTS  (NO scene.node_tree -> sin compositor)
# =============================================================

random.seed(2202)

# -------------------------------------------------------------
# COLOR & UTILITIES
# -------------------------------------------------------------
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
    """AAA spec: Bevel 0.04m / 3 segments + Weighted Normal."""
    if not obj or obj.type != 'MESH':
        return
    try:
        bevel_mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        bevel_mod.width = width
        bevel_mod.segments = segments
        bevel_mod.limit_method = 'ANGLE'
        bevel_mod.angle_limit = math.radians(30)
        bevel_mod.harden_normals = True
        wn_mod = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn_mod.keep_sharp = True
    except Exception as e:
        print(f"Warning: Could not apply modifiers to {obj.name}: {e}")

def set_bsdf_input(bsdf, name_primary, name_fallback, value):
    if name_primary in bsdf.inputs:
        bsdf.inputs[name_primary].default_value = value
    elif name_fallback in bsdf.inputs:
        bsdf.inputs[name_fallback].default_value = value

# -------------------------------------------------------------
# PRIMITIVE HELPERS
# -------------------------------------------------------------
def create_box(name, location, scale, rotation=(0, 0, 0), mat=None, collection=None, bevel=True):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj)
    return obj

def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0, 0, 0),
                    mat=None, collection=None, bevel=True, bevel_width=0.03):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=bevel_width)
    return obj

def create_cone(name, location, radius1, radius2, depth, vertices=32, rotation=(0, 0, 0),
                mat=None, collection=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2,
                                    depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_torus(name, location, major_r, minor_r, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_torus_add(location=location, major_radius=major_r,
                                     minor_radius=minor_r, major_segments=32, minor_segments=12)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    bpy.ops.object.shade_smooth()
    return obj

def add_point_light(col, name, location, color_hex, energy, size=0.4):
    ld = bpy.data.lights.new(name=name, type='POINT')
    ld.energy = energy
    ld.color = srgb_to_linear(color_hex)[:3]
    ld.shadow_soft_size = size
    lo = bpy.data.objects.new(name, ld)
    lo.location = location
    col.objects.link(lo)
    return lo

# -------------------------------------------------------------
# MATERIALS
# -------------------------------------------------------------
def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35,
                       wear_hex="#B9BDC2", wear_amount=0.55, noise_scale=90.0, bump_strength=0.06):
    """Industrial micro-noise PBR + edge wear driven by geometry pointiness."""
    base_color = srgb_to_linear(base_color_hex)

    # --- Edge wear: pointiness -> ramp -> mix toward bare metal on convex edges ---
    geom = nodes.new('ShaderNodeNewGeometry')
    geom.location = (-1000, 200)
    wear_ramp = nodes.new('ShaderNodeValToRGB')
    wear_ramp.location = (-800, 200)
    wear_ramp.color_ramp.elements[0].position = 0.52
    wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    wear_ramp.color_ramp.elements[1].position = 0.62
    wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)

    # Break up the wear with a noise mask so it is not a perfect outline
    wear_noise = nodes.new('ShaderNodeTexNoise')
    wear_noise.location = (-1000, -20)
    wear_noise.inputs['Scale'].default_value = 22.0
    wear_noise.inputs['Detail'].default_value = 4.0

    wear_mul = nodes.new('ShaderNodeMath')
    wear_mul.operation = 'MULTIPLY'
    wear_mul.location = (-600, 150)
    wear_mul.inputs[1].default_value = wear_amount

    wear_mix_fac = nodes.new('ShaderNodeMath')
    wear_mix_fac.operation = 'MULTIPLY'
    wear_mix_fac.location = (-440, 150)

    mix_color = nodes.new('ShaderNodeMixRGB')
    mix_color.location = (-250, 250)
    mix_color.inputs['Color1'].default_value = base_color
    mix_color.inputs['Color2'].default_value = srgb_to_linear(wear_hex)

    links.new(geom.outputs['Pointiness'], wear_ramp.inputs['Fac'])
    links.new(wear_ramp.outputs['Color'], wear_mul.inputs[0])
    links.new(wear_mul.outputs['Value'], wear_mix_fac.inputs[0])
    links.new(wear_noise.outputs['Fac'], wear_mix_fac.inputs[1])
    links.new(wear_mix_fac.outputs['Value'], mix_color.inputs['Fac'])
    links.new(mix_color.outputs['Color'], bsdf.inputs['Base Color'])

    set_bsdf_input(bsdf, 'Metallic', 'Metallic', metallic)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', roughness)

    # --- Industrial micro-noise bump ---
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -200)
    tex_noise.inputs['Scale'].default_value = noise_scale
    tex_noise.inputs['Detail'].default_value = 5.0
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -200)
    bump.inputs['Strength'].default_value = bump_strength
    bump.inputs['Distance'].default_value = 0.012
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

def create_simple_pbr(name, hex_color, metallic=0.3, roughness=0.35, wear_amount=0.55):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, hex_color, metallic, roughness, wear_amount=wear_amount)
    return mat

def create_rock_material(name="Mat_CliffRock"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.0)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.85)

    noise = nodes.new('ShaderNodeTexNoise')
    noise.location = (-800, 100)
    noise.inputs['Scale'].default_value = 3.5
    noise.inputs['Detail'].default_value = 8.0
    noise.inputs['Roughness'].default_value = 0.65

    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.location = (-550, 100)
    ramp.color_ramp.elements[0].position = 0.35
    ramp.color_ramp.elements[0].color = srgb_to_linear("#3E3A35")
    ramp.color_ramp.elements[1].position = 0.68
    ramp.color_ramp.elements[1].color = srgb_to_linear("#6E6558")
    links.new(noise.outputs['Fac'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])

    detail = nodes.new('ShaderNodeTexNoise')
    detail.location = (-550, -200)
    detail.inputs['Scale'].default_value = 30.0
    detail.inputs['Detail'].default_value = 8.0
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-250, -200)
    bump.inputs['Strength'].default_value = 0.45
    bump.inputs['Distance'].default_value = 0.15
    links.new(detail.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat

def create_hazard_stripe_material(name="Mat_Hazard_Stripes"):
    """Franjas de seguridad amarillo/negro a 45 grados (#FFB800 / #1A1A1A)."""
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
    tex_coord.location = (-900, 0)
    mapping = nodes.new('ShaderNodeMapping')
    mapping.location = (-700, 0)
    mapping.inputs['Rotation'].default_value[2] = math.radians(45)
    mapping.inputs['Scale'].default_value = Vector((10.0, 10.0, 10.0))

    wave = nodes.new('ShaderNodeTexWave')
    wave.location = (-500, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 9.0

    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.location = (-280, 0)
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#FFB800")
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#1A1A1A")
    color_ramp.color_ramp.interpolation = 'CONSTANT'

    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.25)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.42)
    return mat

def create_solar_panel_material(name="Mat_SolarPanel"):
    """Panel fotovoltaico azul #1E4E8C con rejilla de celdas."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")

    tex_coord = nodes.new('ShaderNodeTexCoord')
    tex_coord.location = (-1000, 0)
    mapping = nodes.new('ShaderNodeMapping')
    mapping.location = (-820, 0)
    mapping.inputs['Scale'].default_value = Vector((6.0, 6.0, 6.0))

    brick = nodes.new('ShaderNodeTexBrick')
    brick.location = (-620, 0)
    brick.inputs['Color1'].default_value = srgb_to_linear("#1E4E8C")
    brick.inputs['Color2'].default_value = srgb_to_linear("#2A5FA6")
    brick.inputs['Mortar'].default_value = srgb_to_linear("#0B1A2E")
    brick.inputs['Scale'].default_value = 3.0
    brick.inputs['Mortar Size'].default_value = 0.035
    brick.inputs['Bias'].default_value = 0.0
    brick.inputs['Brick Width'].default_value = 0.5
    brick.inputs['Row Height'].default_value = 0.25

    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], brick.inputs['Vector'])
    links.new(brick.outputs['Color'], bsdf.inputs['Base Color'])

    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.55)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.16)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#10335E"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 0.35)

    bump = nodes.new('ShaderNodeBump')
    bump.location = (-250, -250)
    bump.inputs['Strength'].default_value = 0.25
    bump.inputs['Distance'].default_value = 0.01
    links.new(brick.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat

def create_grille_material(name="Mat_Grille", hex_color="#1A1A1A"):
    """Patron de rejilla para escapes / ventilacion."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")

    tex_coord = nodes.new('ShaderNodeTexCoord')
    tex_coord.location = (-900, 0)
    mapping = nodes.new('ShaderNodeMapping')
    mapping.location = (-720, 0)
    mapping.inputs['Scale'].default_value = Vector((22.0, 22.0, 22.0))
    wave = nodes.new('ShaderNodeTexWave')
    wave.location = (-520, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'Z'
    wave.inputs['Scale'].default_value = 18.0
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.location = (-300, 0)
    ramp.color_ramp.interpolation = 'CONSTANT'
    ramp.color_ramp.elements[0].position = 0.45
    ramp.color_ramp.elements[0].color = srgb_to_linear(hex_color)
    ramp.color_ramp.elements[1].position = 0.55
    ramp.color_ramp.elements[1].color = srgb_to_linear("#585F66")

    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.9)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.35)

    bump = nodes.new('ShaderNodeBump')
    bump.location = (-120, -250)
    bump.inputs['Strength'].default_value = 0.6
    bump.inputs['Distance'].default_value = 0.02
    links.new(wave.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat

def create_emissive_material(name, hex_color, strength=8.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    output = nodes.new('ShaderNodeOutputMaterial')
    emission = nodes.new('ShaderNodeEmission')
    output.location = (400, 0)
    emission.location = (0, 0)
    emission.inputs['Color'].default_value = srgb_to_linear(hex_color)
    emission.inputs['Strength'].default_value = strength
    links.new(emission.outputs['Emission'], output.inputs['Surface'])
    return mat

def create_materials():
    mats = {}
    # Nucleo naranja industrial
    mats['orange'] = create_simple_pbr("Mat_IndustrialOrange", "#FF6600", metallic=0.30, roughness=0.36)
    mats['orange_dark'] = create_simple_pbr("Mat_OrangeDark", "#C24E00", metallic=0.35, roughness=0.42)
    mats['orange_panel'] = create_simple_pbr("Mat_OrangePanel", "#E85D04", metallic=0.28, roughness=0.33)
    # Chasis gris oscuro
    mats['chassis'] = create_simple_pbr("Mat_ChassisDarkGrey", "#333333", metallic=0.80, roughness=0.30)
    mats['chassis_dark'] = create_simple_pbr("Mat_ChassisBlack", "#1F1F1F", metallic=0.85, roughness=0.26)
    mats['metal_grey'] = create_simple_pbr("Mat_MetalGrey", "#7A828A", metallic=0.90, roughness=0.28)
    mats['metal_light'] = create_simple_pbr("Mat_MetalLight", "#A8AEB4", metallic=0.88, roughness=0.24)
    mats['rivet'] = create_simple_pbr("Mat_Rivet", "#8B9299", metallic=0.95, roughness=0.22, wear_amount=0.8)
    mats['rock'] = create_rock_material()
    mats['hazard'] = create_hazard_stripe_material()
    mats['solar'] = create_solar_panel_material()
    mats['grille'] = create_grille_material("Mat_Grille")
    mats['grille_orange'] = create_grille_material("Mat_GrilleOrange", "#C24E00")
    # Ventanas de luz interna calida emisiva (#FF8844, Strength 8.0)
    mats['window'] = create_emissive_material("Mat_WindowWarm", "#FF8844", strength=8.0)
    mats['window_hot'] = create_emissive_material("Mat_WindowHot", "#FFB07A", strength=10.0)
    mats['thruster_glow'] = create_emissive_material("Mat_ThrusterGlow", "#FF7A2A", strength=9.0)
    mats['beacon'] = create_emissive_material("Mat_Beacon", "#FFD166", strength=12.0)
    mats['cyan_panel'] = create_emissive_material("Mat_CyanPanel", "#5FD3F3", strength=5.0)
    return mats

# =============================================================
# BUILD: CLIFF (acantilado rocoso)
# =============================================================
def build_cliff(mats, col):
    print("Building Cliff...")
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-12.5, 1.0, 0.0))
    cliff = bpy.context.active_object
    cliff.name = "Cliff_Rock"
    cliff.scale = (10.0, 26.0, 34.0)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)

    # Subdivide + random displacement for craggy rock silhouette
    me = cliff.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=9, use_grid_fill=True)
    bmesh.ops.subdivide_edges(bm, edges=bm.edges[:], cuts=1, use_grid_fill=True)
    for v in bm.verts:
        # Displace strongly on the exposed (+X) face, gently elsewhere
        exposure = max(0.0, (v.co.x + 2.0) / 7.0)
        amp = 0.5 + 1.9 * exposure
        n = v.normal
        v.co += n * random.uniform(-amp, amp)
        v.co.x += random.uniform(-0.35, 0.35)
        v.co.z += random.uniform(-0.30, 0.30)
        # Broad ledge shaping so the base has a shelf to sit on
        v.co.x += math.sin(v.co.z * 0.35) * 1.4 + math.cos(v.co.y * 0.22) * 0.9
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    bm.to_mesh(me)
    bm.free()

    cliff.data.materials.append(mats['rock'])
    if cliff.name not in col.objects:
        col.objects.link(cliff)

    # Scattered boulders on the ledge for grounding
    for i in range(9):
        bx = -6.2 + random.uniform(-1.6, 1.2)
        by = random.uniform(-9.0, 10.0)
        bz = random.uniform(-6.5, 6.0)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2,
                                              radius=random.uniform(0.5, 1.5),
                                              location=(bx, by, bz))
        rock = bpy.context.active_object
        rock.name = f"Boulder_{i}"
        rock.scale = (random.uniform(0.7, 1.3), random.uniform(0.7, 1.3), random.uniform(0.5, 1.0))
        rock.rotation_euler = (random.uniform(0, 3.14), random.uniform(0, 3.14), random.uniform(0, 3.14))
        rock.data.materials.append(mats['rock'])
        if rock.name not in col.objects:
            col.objects.link(rock)
    return cliff

# =============================================================
# BUILD: ANCHOR ARMS + LATTICE (montaje asimetrico en acantilado)
# =============================================================
def build_cliff_mount(mats, col):
    print("Building Cliff Anchor Arms + Lattice...")

    anchors = [
        ((-6.4, -4.2, 4.6), (-2.6, -3.2, 3.0)),
        ((-6.6, 3.6, 5.2), (-2.8, 2.6, 3.4)),
        ((-6.2, -1.0, -2.2), (-2.4, -0.6, 0.2)),
        ((-6.8, 5.6, -1.2), (-3.0, 4.0, 0.8)),
    ]

    for i, (cliff_pt, base_pt) in enumerate(anchors):
        cp = Vector(cliff_pt)
        bp = Vector(base_pt)
        direction = bp - cp
        length = direction.length
        mid = (cp + bp) * 0.5
        rot = direction.to_track_quat('Z', 'Y').to_euler()

        # Main articulated strut
        create_cylinder(f"AnchorStrut_{i}", mid, radius=0.26, depth=length, vertices=12,
                        rotation=rot, mat=mats['metal_grey'], collection=col)
        # Hydraulic sleeve over the strut
        create_cylinder(f"AnchorSleeve_{i}", cp + direction * 0.36, radius=0.36,
                        depth=length * 0.34, vertices=12, rotation=rot,
                        mat=mats['chassis'], collection=col)
        # Piton driven into the rock
        create_cylinder(f"AnchorPiton_{i}", cp - direction.normalized() * 0.5,
                        radius=0.55, depth=1.5, vertices=10, rotation=rot,
                        mat=mats['chassis_dark'], collection=col)
        # Anchor plate against the cliff face
        create_box(f"AnchorPlate_{i}", tuple(cp), (0.35, 1.5, 1.5),
                   mat=mats['orange_dark'], collection=col)
        # Articulated joint ball at the base end
        create_cylinder(f"AnchorJoint_{i}", tuple(bp), radius=0.42, depth=0.7, vertices=10,
                        rotation=rot, mat=mats['orange'], collection=col)
        # Hazard collar near the joint
        create_cylinder(f"AnchorHazard_{i}", bp - direction.normalized() * 0.85,
                        radius=0.32, depth=0.34, vertices=12, rotation=rot,
                        mat=mats['hazard'], collection=col)

    # --- Lattice truss structure under the deck toward the cliff ---
    for i in range(5):
        lx = -5.6 + i * 0.95
        # Horizontal chords
        create_box(f"Truss_Chord_A_{i}", (lx, -2.0, 0.4), (0.9, 0.16, 0.16),
                   mat=mats['metal_grey'], collection=col, bevel=False)
        create_box(f"Truss_Chord_B_{i}", (lx, 3.2, 0.4), (0.9, 0.16, 0.16),
                   mat=mats['metal_grey'], collection=col, bevel=False)
        # Diagonal braces (celosia)
        create_box(f"Truss_Diag_A_{i}", (lx, -2.0, -0.9), (0.14, 0.14, 2.6),
                   rotation=(0, math.radians(38 * (1 if i % 2 == 0 else -1)), 0),
                   mat=mats['metal_light'], collection=col, bevel=False)
        create_box(f"Truss_Diag_B_{i}", (lx, 3.2, -0.9), (0.14, 0.14, 2.6),
                   rotation=(0, math.radians(-38 * (1 if i % 2 == 0 else -1)), 0),
                   mat=mats['metal_light'], collection=col, bevel=False)
        # Vertical posts
        create_box(f"Truss_Post_{i}", (lx, 0.6, -0.6), (0.13, 5.0, 0.13),
                   mat=mats['chassis'], collection=col, bevel=False)

    # Heavy cantilever beams carrying the deck out from the cliff
    for by in [-3.4, 0.4, 4.2]:
        create_box(f"Cantilever_{by}", (-3.6, by, 0.55), (7.0, 0.55, 0.75),
                   mat=mats['chassis'], collection=col)

# =============================================================
# BUILD: CENTRAL HEX/OCTAGONAL CORE
# =============================================================
def build_core(mats, col):
    print("Building Central Hex/Octagonal Core...")

    # Main deck platform (chasis gris oscuro)
    create_box("Deck_Main", (0.6, 0.4, 0.9), (13.0, 12.0, 0.7),
               mat=mats['chassis'], collection=col)
    create_box("Deck_Underplate", (0.6, 0.4, 0.42), (12.2, 11.2, 0.35),
               mat=mats['chassis_dark'], collection=col)

    # Hazard edge strips on the deck perimeter (pasarelas)
    create_box("Deck_HazardEdge_Front", (0.6, -5.5, 1.32), (12.6, 0.9, 0.12),
               mat=mats['hazard'], collection=col)
    create_box("Deck_HazardEdge_Right", (6.9, 0.4, 1.32), (0.9, 11.6, 0.12),
               mat=mats['hazard'], collection=col)
    create_box("Deck_HazardEdge_Back", (0.6, 6.2, 1.32), (12.6, 0.9, 0.12),
               mat=mats['hazard'], collection=col)

    # Railings along the walkway
    for i in range(11):
        rx = -5.2 + i * 1.15
        create_cylinder(f"Rail_Post_F_{i}", (rx, -5.8, 1.75), radius=0.055, depth=0.85,
                        vertices=8, mat=mats['metal_light'], collection=col, bevel=False)
    create_cylinder("Rail_Top_F", (0.6, -5.8, 2.15), radius=0.07, depth=12.0, vertices=10,
                    rotation=(0, math.radians(90), 0), mat=mats['metal_light'],
                    collection=col, bevel=False)

    # --- Octagonal main core module (naranja industrial) ---
    core = create_cylinder("Core_Octagon", (0.0, 0.0, 3.4), radius=4.3, depth=4.2,
                           vertices=8, mat=mats['orange'], collection=col, bevel_width=0.06)

    # Chassis collar rings above/below the core
    create_cylinder("Core_CollarLower", (0.0, 0.0, 1.5), radius=4.55, depth=0.55,
                    vertices=8, mat=mats['chassis'], collection=col)
    create_cylinder("Core_CollarUpper", (0.0, 0.0, 5.45), radius=4.5, depth=0.5,
                    vertices=8, mat=mats['chassis'], collection=col)

    # Hexagonal upper deck on top of the core
    create_cylinder("Core_HexTop", (0.0, 0.0, 6.2), radius=3.4, depth=1.1,
                    vertices=6, mat=mats['orange_panel'], collection=col)
    create_cylinder("Core_HexCap", (0.0, 0.0, 6.95), radius=2.6, depth=0.45,
                    vertices=6, mat=mats['chassis'], collection=col)

    # Modular panel plates + rivets around the octagon faces
    for i in range(8):
        ang = math.radians(22.5 + i * 45.0)
        px = math.cos(ang) * 4.28
        py = math.sin(ang) * 4.28
        # Recessed modular panel
        create_box(f"Core_Panel_{i}", (px, py, 3.4), (0.12, 2.6, 2.4),
                   rotation=(0, 0, ang), mat=mats['orange_panel'] if i % 2 == 0 else mats['orange_dark'],
                   collection=col)
        # Panel frame trim
        create_box(f"Core_PanelTrim_{i}", (px * 0.995, py * 0.995, 4.75),
                   (0.14, 2.9, 0.22), rotation=(0, 0, ang),
                   mat=mats['chassis'], collection=col)
        # Rivets (remaches) along the panel border
        for j in range(5):
            rz = 2.35 + j * 0.53
            for side in (-1, 1):
                ox = -math.sin(ang) * 1.32 * side
                oy = math.cos(ang) * 1.32 * side
                create_cylinder(f"Core_Rivet_{i}_{j}_{side}",
                                (px + ox, py + oy, rz), radius=0.075, depth=0.16,
                                vertices=8, rotation=(0, math.radians(90), ang),
                                mat=mats['rivet'], collection=col, bevel=False)

    # Hazard band at 45 deg around the core waist
    create_cylinder("Core_HazardBand", (0.0, 0.0, 2.05), radius=4.38, depth=0.42,
                    vertices=8, mat=mats['hazard'], collection=col)

    # Antenna mast + beacon on top
    create_cylinder("Mast", (0.0, 0.0, 8.6), radius=0.16, depth=3.2, vertices=10,
                    mat=mats['metal_light'], collection=col)
    create_cylinder("Mast_Dish_Base", (0.0, 0.0, 10.3), radius=0.5, depth=0.3, vertices=12,
                    mat=mats['chassis'], collection=col)
    create_cone("Mast_Dish", (0.0, 0.0, 10.9), radius1=1.25, radius2=0.15, depth=0.9,
                vertices=24, mat=mats['metal_light'], collection=col)
    beacon = create_cylinder("Mast_Beacon", (0.0, 0.0, 10.3), radius=0.22, depth=0.36,
                             vertices=10, mat=mats['beacon'], collection=col, bevel=False)
    add_point_light(col, "BeaconLight", (0.0, 0.0, 10.4), "#FFD166", 700.0, size=0.3)

    return core

# =============================================================
# BUILD: HABITAT / LAB MODULES + WINDOWS
# =============================================================
def build_habitat_modules(mats, col):
    print("Building Habitat/Lab Modules with emissive windows...")

    modules = [
        # (name, location, scale, rotation_z, window_face)
        ("HabA", (7.2, -2.6, 3.3), (4.4, 4.0, 3.4), 0.0),
        ("HabB", (5.6, 5.2, 3.0), (3.6, 3.6, 3.0), math.radians(18)),
        ("LabC", (-1.2, -6.6, 3.0), (4.0, 3.2, 3.0), math.radians(-8)),
    ]

    for name, loc, scale, rz in modules:
        create_box(f"{name}_Body", loc, scale, rotation=(0, 0, rz),
                   mat=mats['orange'], collection=col)
        # Dark chassis base plate under the module
        create_box(f"{name}_BasePlate", (loc[0], loc[1], loc[2] - scale[2] * 0.5 - 0.15),
                   (scale[0] * 0.95, scale[1] * 0.95, 0.35), rotation=(0, 0, rz),
                   mat=mats['chassis'], collection=col)
        # Roof cap
        create_box(f"{name}_Roof", (loc[0], loc[1], loc[2] + scale[2] * 0.5 + 0.18),
                   (scale[0] * 0.88, scale[1] * 0.88, 0.4), rotation=(0, 0, rz),
                   mat=mats['chassis_dark'], collection=col)
        # Corner ribs
        for sx in (-1, 1):
            for sy in (-1, 1):
                cx = loc[0] + math.cos(rz) * (sx * scale[0] * 0.5) - math.sin(rz) * (sy * scale[1] * 0.5)
                cy = loc[1] + math.sin(rz) * (sx * scale[0] * 0.5) + math.cos(rz) * (sy * scale[1] * 0.5)
                create_box(f"{name}_Rib_{sx}_{sy}", (cx, cy, loc[2]),
                           (0.3, 0.3, scale[2] * 1.02), rotation=(0, 0, rz),
                           mat=mats['chassis'], collection=col)

        # --- Rectangular emissive windows on the -Y (camera facing) side ---
        front_y = loc[1] - math.cos(rz) * (scale[1] * 0.5 + 0.02)
        front_x = loc[0] + math.sin(rz) * (scale[1] * 0.5 + 0.02)
        for wi in range(3):
            off = (wi - 1) * (scale[0] * 0.28)
            wx = front_x + math.cos(rz) * off
            wy = front_y + math.sin(rz) * off
            wz = loc[2] + 0.45
            create_box(f"{name}_WinFrame_{wi}", (wx, wy, wz),
                       (scale[0] * 0.20, 0.22, 1.05), rotation=(0, 0, rz),
                       mat=mats['chassis_dark'], collection=col)
            create_box(f"{name}_Window_{wi}",
                       (wx - math.sin(rz) * 0.10, wy - math.cos(rz) * 0.10, wz),
                       (scale[0] * 0.165, 0.1, 0.82), rotation=(0, 0, rz),
                       mat=mats['window'], collection=col, bevel=False)
            add_point_light(col, f"{name}_WinLight_{wi}",
                            (wx - math.sin(rz) * 0.5, wy - math.cos(rz) * 0.5, wz),
                            "#FF8844", 260.0, size=0.35)

        # --- Side windows on the +X side ---
        side_x = loc[0] + math.cos(rz) * (scale[0] * 0.5 + 0.02)
        side_y = loc[1] + math.sin(rz) * (scale[0] * 0.5 + 0.02)
        for wi in range(2):
            off = (wi - 0.5) * (scale[1] * 0.42)
            wx = side_x - math.sin(rz) * off
            wy = side_y + math.cos(rz) * off
            wz = loc[2] + 0.4
            create_box(f"{name}_SideWinFrame_{wi}", (wx, wy, wz),
                       (0.22, scale[1] * 0.26, 0.95), rotation=(0, 0, rz),
                       mat=mats['chassis_dark'], collection=col)
            create_box(f"{name}_SideWindow_{wi}",
                       (wx + math.cos(rz) * 0.10, wy + math.sin(rz) * 0.10, wz),
                       (0.1, scale[1] * 0.22, 0.74), rotation=(0, 0, rz),
                       mat=mats['window'], collection=col, bevel=False)
            add_point_light(col, f"{name}_SideWinLight_{wi}",
                            (wx + math.cos(rz) * 0.5, wy + math.sin(rz) * 0.5, wz),
                            "#FF8844", 200.0, size=0.35)

        # Hazard stripe band on the module base
        create_box(f"{name}_HazardBand", (loc[0], loc[1], loc[2] - scale[2] * 0.5 + 0.28),
                   (scale[0] * 1.005, scale[1] * 1.005, 0.34), rotation=(0, 0, rz),
                   mat=mats['hazard'], collection=col)

    # --- Connector corridors between modules and core ---
    connectors = [
        ("Corr_Core_HabA", (4.4, -1.4, 3.3), (4.0, 1.5, 1.5), math.radians(-16)),
        ("Corr_Core_HabB", (3.5, 3.4, 3.0), (3.4, 1.4, 1.4), math.radians(40)),
        ("Corr_Core_LabC", (-0.9, -3.8, 3.0), (1.5, 3.2, 1.5), 0.0),
    ]
    for name, loc, scale, rz in connectors:
        create_box(name, loc, scale, rotation=(0, 0, rz),
                   mat=mats['metal_grey'], collection=col)
        create_box(f"{name}_Ring", loc, (scale[0] * 0.28, scale[1] * 1.06, scale[2] * 1.06),
                   rotation=(0, 0, rz), mat=mats['orange_dark'], collection=col)

    # --- Docking chamber (camara de acoplamiento) ---
    create_cylinder("Dock_Chamber", (10.0, 3.6, 3.6), radius=2.0, depth=3.4, vertices=12,
                    mat=mats['metal_light'], collection=col)
    create_cylinder("Dock_Collar", (10.0, 3.6, 5.45), radius=2.15, depth=0.5, vertices=12,
                    mat=mats['chassis'], collection=col)
    create_torus("Dock_Ring", (10.0, 3.6, 1.95), major_r=2.05, minor_r=0.2,
                 mat=mats['hazard'], collection=col)
    # Docking port tunnel facing +X
    create_cylinder("Dock_Port", (12.3, 3.6, 3.6), radius=1.15, depth=1.6, vertices=16,
                    rotation=(0, math.radians(90), 0), mat=mats['orange'], collection=col)
    create_cylinder("Dock_PortInner", (13.05, 3.6, 3.6), radius=0.85, depth=0.3, vertices=16,
                    rotation=(0, math.radians(90), 0), mat=mats['window'],
                    collection=col, bevel=False)
    add_point_light(col, "DockLight", (13.4, 3.6, 3.6), "#FF8844", 500.0, size=0.4)
    # Docking guide lights
    for i in range(4):
        a = math.radians(45 + i * 90)
        create_cylinder(f"Dock_Guide_{i}", (12.35, 3.6 + math.cos(a) * 1.5, 3.6 + math.sin(a) * 1.5),
                        radius=0.12, depth=0.2, vertices=8, rotation=(0, math.radians(90), 0),
                        mat=mats['cyan_panel'], collection=col, bevel=False)
    # Connector from dock to HabA
    create_box("Corr_HabA_Dock", (9.3, 0.9, 3.4), (1.4, 3.4, 1.4),
               rotation=(0, 0, math.radians(12)), mat=mats['metal_grey'], collection=col)

# =============================================================
# BUILD: STORAGE TANKS (modulos cilindricos superiores)
# =============================================================
def build_tanks(mats, col):
    print("Building Upper Storage Tanks...")
    tanks = [
        ("Tank_A", (-1.6, 1.9, 8.4), 1.15, 3.0),
        ("Tank_B", (1.6, 1.9, 8.4), 1.15, 3.0),
        ("Tank_C", (0.0, -1.5, 8.1), 1.0, 2.5),
    ]
    for name, loc, r, d in tanks:
        create_cylinder(name, loc, radius=r, depth=d, vertices=24,
                        mat=mats['metal_light'], collection=col)
        # Caps
        for sz in (-1, 1):
            create_cylinder(f"{name}_Cap_{sz}", (loc[0], loc[1], loc[2] + sz * d * 0.5),
                            radius=r * 1.06, depth=0.22, vertices=24,
                            mat=mats['chassis'], collection=col)
        # Reinforcement rings
        for k in (-0.28, 0.0, 0.28):
            create_cylinder(f"{name}_Ring_{k}", (loc[0], loc[1], loc[2] + d * k),
                            radius=r * 1.04, depth=0.16, vertices=24,
                            mat=mats['orange'], collection=col)
        # Hazard band
        create_cylinder(f"{name}_Hazard", (loc[0], loc[1], loc[2] - d * 0.42),
                        radius=r * 1.05, depth=0.3, vertices=24,
                        mat=mats['hazard'], collection=col)
        # Feed pipe down to the core
        create_cylinder(f"{name}_Pipe", (loc[0] * 0.7, loc[1] * 0.7, loc[2] - d * 0.5 - 0.55),
                        radius=0.13, depth=1.3, vertices=10,
                        mat=mats['metal_grey'], collection=col)
        # Valve wheel on top
        create_torus(f"{name}_Valve", (loc[0], loc[1], loc[2] + d * 0.5 + 0.28),
                     major_r=0.3, minor_r=0.07, mat=mats['orange_dark'], collection=col)

    # Cradle frame holding the tanks on the hex top
    create_box("Tank_Cradle", (0.0, 1.0, 6.75), (5.4, 4.6, 0.45),
               mat=mats['chassis'], collection=col)
    for sx in (-2.6, 2.6):
        create_box(f"Tank_CradleRib_{sx}", (sx, 1.0, 7.6), (0.3, 4.4, 1.9),
                   mat=mats['chassis_dark'], collection=col)

# =============================================================
# BUILD: SOLAR PANEL ARRAYS
# =============================================================
def build_solar_arrays(mats, col):
    print("Building Blue Solar Panel Arrays...")

    arrays = [
        # (name, mast_base, mast_height, panel_offset, tilt_deg, yaw_deg, panel_scale)
        ("SolarA", (-3.8, -4.6, 1.3), 4.0, (0.0, -2.6, 1.6), 38.0, -14.0, (6.4, 4.4)),
        ("SolarB", (4.6, 7.4, 1.3), 3.4, (0.0, 2.4, 1.4), 34.0, 16.0, (5.6, 3.8)),
        ("SolarC", (-4.6, 5.0, 1.3), 5.0, (-0.4, 1.8, 1.8), 42.0, 30.0, (4.6, 3.2)),
    ]

    for name, base, mast_h, poff, tilt, yaw, (pw, ph) in arrays:
        bx, by, bz = base
        # Turret base (orientable)
        create_cylinder(f"{name}_TurretBase", (bx, by, bz + 0.3), radius=0.75, depth=0.6,
                        vertices=16, mat=mats['chassis'], collection=col)
        create_cylinder(f"{name}_TurretRing", (bx, by, bz + 0.68), radius=0.8, depth=0.2,
                        vertices=16, mat=mats['hazard'], collection=col)
        # Mast
        create_cylinder(f"{name}_Mast", (bx, by, bz + 0.6 + mast_h * 0.5), radius=0.24,
                        depth=mast_h, vertices=12, mat=mats['metal_grey'], collection=col)
        # Articulated elbow
        top = Vector((bx, by, bz + 0.6 + mast_h))
        create_cylinder(f"{name}_Elbow", tuple(top), radius=0.34, depth=0.6, vertices=12,
                        rotation=(math.radians(90), 0, 0), mat=mats['orange'], collection=col)

        # Support arm reaching to the panel center
        panel_center = top + Vector(poff)
        arm_vec = panel_center - top
        arm_len = arm_vec.length
        arm_rot = arm_vec.to_track_quat('Z', 'Y').to_euler()
        create_cylinder(f"{name}_Arm", tuple((top + panel_center) * 0.5), radius=0.16,
                        depth=arm_len, vertices=10, rotation=arm_rot,
                        mat=mats['metal_light'], collection=col)

        prot = (math.radians(tilt), 0.0, math.radians(yaw))

        # Panel backing frame
        create_box(f"{name}_Frame", tuple(panel_center), (pw, ph, 0.12),
                   rotation=prot, mat=mats['chassis'], collection=col)
        # Photovoltaic surface (azul #1E4E8C)
        cz = math.cos(math.radians(tilt))
        create_box(f"{name}_Panel", (panel_center.x, panel_center.y - math.sin(math.radians(tilt)) * 0.09,
                                     panel_center.z + cz * 0.09),
                   (pw * 0.96, ph * 0.96, 0.05), rotation=prot,
                   mat=mats['solar'], collection=col, bevel=False)
        # Cell divider ribs across the array
        for i in range(3):
            u = (i - 1) * (pw * 0.30)
            ox = math.cos(math.radians(yaw)) * u
            oy = math.sin(math.radians(yaw)) * u
            create_box(f"{name}_Rib_{i}",
                       (panel_center.x + ox,
                        panel_center.y + oy - math.sin(math.radians(tilt)) * 0.12,
                        panel_center.z + cz * 0.12),
                       (0.08, ph * 0.94, 0.06), rotation=prot,
                       mat=mats['metal_light'], collection=col, bevel=False)
        # Edge trim in orange
        create_box(f"{name}_Trim", tuple(panel_center), (pw * 1.03, ph * 1.03, 0.06),
                   rotation=prot, mat=mats['orange_dark'], collection=col, bevel=False)

# =============================================================
# BUILD: THRUSTERS + VERTICAL EXHAUSTS
# =============================================================
def build_thrusters(mats, col):
    print("Building Lateral Thrusters and Vertical Exhausts...")

    # --- Lateral thrusters (naranja con rejillas) ---
    laterals = [
        ("ThrL", (-2.2, -8.2, 2.6), (0, 0, 0)),
        ("ThrR", (8.0, 8.4, 2.6), (0, 0, math.radians(35))),
        ("ThrF", (11.6, -3.0, 2.4), (0, 0, math.radians(-72))),
    ]
    for name, loc, rot in laterals:
        rz = rot[2]
        # Housing pointing -Y (local) 
        create_cylinder(f"{name}_Housing", loc, radius=1.15, depth=2.6, vertices=16,
                        rotation=(math.radians(90), 0, rz), mat=mats['orange'], collection=col)
        # Dark chassis collar
        create_cylinder(f"{name}_Collar",
                        (loc[0] + math.sin(rz) * 0.5, loc[1] - math.cos(rz) * 0.5, loc[2]),
                        radius=1.22, depth=0.45, vertices=16,
                        rotation=(math.radians(90), 0, rz), mat=mats['chassis'], collection=col)
        # Ventilation grille band
        create_cylinder(f"{name}_Grille",
                        (loc[0] + math.sin(rz) * -0.7, loc[1] + math.cos(rz) * 0.7, loc[2]),
                        radius=1.2, depth=0.85, vertices=16,
                        rotation=(math.radians(90), 0, rz), mat=mats['grille_orange'], collection=col)
        # Hazard ring
        create_cylinder(f"{name}_Hazard",
                        (loc[0] + math.sin(rz) * 0.95, loc[1] - math.cos(rz) * 0.95, loc[2]),
                        radius=1.18, depth=0.3, vertices=16,
                        rotation=(math.radians(90), 0, rz), mat=mats['hazard'], collection=col)
        # Nozzle bell
        nx = loc[0] + math.sin(rz) * 1.55
        ny = loc[1] - math.cos(rz) * 1.55
        create_cone(f"{name}_Bell", (nx, ny, loc[2]), radius1=0.72, radius2=1.05, depth=0.9,
                    vertices=16, rotation=(math.radians(-90), 0, rz),
                    mat=mats['chassis_dark'], collection=col)
        # Emissive core
        create_cylinder(f"{name}_Glow",
                        (loc[0] + math.sin(rz) * 1.9, loc[1] - math.cos(rz) * 1.9, loc[2]),
                        radius=0.68, depth=0.22, vertices=16,
                        rotation=(math.radians(90), 0, rz), mat=mats['thruster_glow'],
                        collection=col, bevel=False)
        add_point_light(col, f"{name}_Light",
                        (loc[0] + math.sin(rz) * 2.4, loc[1] - math.cos(rz) * 2.4, loc[2]),
                        "#FF7A2A", 900.0, size=0.5)
        # Mounting pylon back to the deck
        create_box(f"{name}_Pylon",
                   (loc[0] - math.sin(rz) * 1.4, loc[1] + math.cos(rz) * 1.4, loc[2] - 0.5),
                   (1.0, 1.2, 1.6), rotation=(0, 0, rz), mat=mats['chassis'], collection=col)

    # --- Vertical exhaust stacks with grid pattern ---
    stacks = [
        ("ExhA", (-4.4, -1.2, 0.0), 1.0, 5.6),
        ("ExhB", (-3.2, 2.4, 0.0), 0.85, 4.6),
        ("ExhC", (3.4, -4.4, 0.0), 0.78, 4.0),
    ]
    for name, loc, r, h in stacks:
        base_z = 1.3
        create_cylinder(f"{name}_Stack", (loc[0], loc[1], base_z + h * 0.5), radius=r,
                        depth=h, vertices=12, mat=mats['chassis'], collection=col)
        # Grid-pattern vent section
        create_cylinder(f"{name}_Grid", (loc[0], loc[1], base_z + h * 0.62), radius=r * 1.05,
                        depth=h * 0.4, vertices=12, mat=mats['grille'], collection=col)
        # Orange top ring
        create_cylinder(f"{name}_TopRing", (loc[0], loc[1], base_z + h - 0.15), radius=r * 1.12,
                        depth=0.4, vertices=12, mat=mats['orange'], collection=col)
        # Exhaust opening
        create_cylinder(f"{name}_Mouth", (loc[0], loc[1], base_z + h + 0.12), radius=r * 0.82,
                        depth=0.2, vertices=12, mat=mats['chassis_dark'],
                        collection=col, bevel=False)
        # Hazard band at the base
        create_cylinder(f"{name}_Hazard", (loc[0], loc[1], base_z + 0.45), radius=r * 1.08,
                        depth=0.5, vertices=12, mat=mats['hazard'], collection=col)
        # Support brackets
        for a in range(3):
            ang = math.radians(a * 120)
            create_box(f"{name}_Bracket_{a}",
                       (loc[0] + math.cos(ang) * r * 1.1, loc[1] + math.sin(ang) * r * 1.1,
                        base_z + h * 0.3),
                       (0.16, 0.16, h * 0.5), rotation=(0, 0, ang),
                       mat=mats['metal_grey'], collection=col, bevel=False)

    # --- Utility pipes running along the deck ---
    for i, py in enumerate([-3.0, -2.5]):
        create_cylinder(f"DeckPipe_{i}", (2.0, py, 1.55), radius=0.16, depth=10.0,
                        vertices=10, rotation=(0, math.radians(90), 0),
                        mat=mats['metal_grey'], collection=col)

# =============================================================
# LIGHTING, CAMERA, RENDER
# =============================================================
def setup_lighting(col):
    print("Setting up Studio Lighting...")
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 4.5
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.rotation_euler = (math.radians(52), math.radians(10), math.radians(-40))
    col.objects.link(key_obj)

    fill_data = bpy.data.lights.new(name="Fill_Cyan", type='AREA')
    fill_data.energy = 9000.0
    fill_data.size = 16.0
    fill_data.color = (0.52, 0.70, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cyan", fill_data)
    fill_obj.location = (24.0, -16.0, 10.0)
    fdir = Vector((2.0, 0.0, 3.0)) - fill_obj.location
    fill_obj.rotation_euler = fdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(fill_obj)

    rim_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_data.energy = 12000.0
    rim_data.size = 12.0
    rim_data.color = (1.0, 0.88, 0.75)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (-6.0, 22.0, 18.0)
    rdir = Vector((0.0, 0.0, 4.0)) - rim_obj.location
    rim_obj.rotation_euler = rdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(rim_obj)

    # Front kicker so the orange core reads against the dark cliff
    kick_data = bpy.data.lights.new(name="Kicker_Front", type='AREA')
    kick_data.energy = 6000.0
    kick_data.size = 10.0
    kick_data.color = (0.95, 0.92, 0.9)
    kick_obj = bpy.data.objects.new("Kicker_Front", kick_data)
    kick_obj.location = (10.0, -20.0, 8.0)
    kdir = Vector((0.0, 0.0, 3.0)) - kick_obj.location
    kick_obj.rotation_euler = kdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(kick_obj)

    add_point_light(col, "Ground_Bounce", (4.0, -6.0, -3.0), "#8A6A4A", 3000.0, size=3.0)

def setup_camera(col):
    print("Setting up Camera...")
    cam_data = bpy.data.cameras.new(name="Camera_Iso")
    cam_obj = bpy.data.objects.new("Camera_Iso", cam_data)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    cam_obj.rotation_euler = dir_vec.to_track_quat('-Z', 'Y').to_euler()
    cam_data.lens = 40
    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj

def add_world_background():
    world = bpy.data.worlds.new("StudioWorld") if not bpy.data.worlds else bpy.data.worlds[0]
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs['Color'].default_value = srgb_to_linear("#141A20")
        bg.inputs['Strength'].default_value = 0.55

def configure_render():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    try:
        scene.cycles.device = 'GPU'
    except Exception:
        pass
    cycles = scene.cycles
    cycles.samples = 128
    cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    scene.render.film_transparent = False
    # NOTE: Blender 5.x removed scene.node_tree (compositor moved to
    # scene.compositing_node_group). Wiring a bare NodeGroupInput->Glare there
    # produces a fully BLACK frame, so bloom comes from emissive materials +
    # real point lights instead. Legacy builds still get the glare node.
    if getattr(scene, "node_tree", None) is not None:
        try:
            scene.use_nodes = True
            nt = scene.node_tree
            nt.nodes.clear()
            rl = nt.nodes.new('CompositorNodeRLayers')
            glare = nt.nodes.new('CompositorNodeGlare')
            try:
                opts = [i.identifier for i in glare.bl_rna.properties['glare_type'].enum_items]
                glare.glare_type = 'BLOOM' if 'BLOOM' in opts else 'FOG_GLOW'
                glare.quality = 'HIGH'
                glare.threshold = 1.0
            except Exception:
                pass
            comp = nt.nodes.new('CompositorNodeComposite')
            rl.location = (-300, 0); glare.location = (0, 0); comp.location = (300, 0)
            nt.links.new(rl.outputs['Image'], glare.inputs['Image'])
            nt.links.new(glare.outputs['Image'], comp.inputs['Image'])
            print("Compositor glare/bloom enabled (legacy API).")
        except Exception as e:
            print(f"Could not wire glare nodes: {e}")
    else:
        print("Blender 5.x compositor API detected - using emissive materials + point lights.")

# =============================================================
# MAIN
# =============================================================
def main():
    print("=== Starting Asset 22: Sci-Fi Cliff Base ===")
    col = clean_scene()
    mats = create_materials()

    build_cliff(mats, col)
    build_cliff_mount(mats, col)
    build_core(mats, col)
    build_habitat_modules(mats, col)
    build_tanks(mats, col)
    build_solar_arrays(mats, col)
    build_thrusters(mats, col)

    add_world_background()
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    preview_path = r"E:\naves mmo\blender\scifi_cliff_base_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_cliff_base.glb"
    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

    mesh_count = len([o for o in bpy.data.objects if o.type == 'MESH'])
    print(f"Mesh objects in scene: {mesh_count}")

    bpy.context.scene.render.filepath = preview_path
    print(f"Rendering studio preview to: {preview_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_apply=True
    )
    print("GLB export complete!")
    print("=== Asset 22 successfully created and exported! ===")

if __name__ == '__main__':
    main()
