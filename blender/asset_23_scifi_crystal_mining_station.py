import bpy
import bmesh
import math
import os
import random
from mathutils import Vector, Euler, Matrix

# =============================================================
# Asset 23 - Sci-Fi Station Reference Sheet #23
# ESTACION MINERA ESPACIAL DE CRISTALES
# Blender 5.2.1 LTS  (NO scene.node_tree -> sin compositor)
# Bloom = materiales emisivos + point lights por foco
# =============================================================

random.seed(2323)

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
                    mat=None, collection=None, bevel=True, bevel_width=0.03, scale=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth,
                                        location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if scale:
        obj.scale = scale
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


def create_sphere(name, location, radius, mat=None, collection=None, segments=24, rings=12,
                  scale=None):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=segments, ring_count=rings,
                                         radius=radius, location=location)
    obj = bpy.context.active_object
    obj.name = name
    if scale:
        obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    bpy.ops.object.shade_smooth()
    return obj


def create_torus(name, location, major_r, minor_r, rotation=(0, 0, 0), mat=None, collection=None):
    bpy.ops.mesh.primitive_torus_add(location=location, major_radius=major_r,
                                     minor_radius=minor_r, major_segments=28, minor_segments=10)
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


def create_crystal(name, location, radius, height_top, height_bot, sides=6,
                   irregularity=0.30, rotation=(0, 0, 0), mat=None, collection=None):
    """Cristal octaedrico/bipiramidal irregular construido con bmesh.

    Anillo ecuatorial de `sides` vertices con jitter radial + apice superior
    alargado y apice inferior corto -> lectura de cristal mineral natural.
    """
    mesh = bpy.data.meshes.new(name)
    obj = bpy.data.objects.new(name, mesh)
    (collection or bpy.context.scene.collection).objects.link(obj)

    bm = bmesh.new()
    ring = []
    for i in range(sides):
        ang = (2.0 * math.pi * i) / sides
        r = radius * (1.0 + random.uniform(-irregularity, irregularity))
        z = radius * random.uniform(-0.18, 0.18)
        ring.append(bm.verts.new((math.cos(ang) * r, math.sin(ang) * r, z)))

    apex_top = bm.verts.new((radius * random.uniform(-0.22, 0.22),
                             radius * random.uniform(-0.22, 0.22),
                             height_top))
    apex_bot = bm.verts.new((radius * random.uniform(-0.15, 0.15),
                             radius * random.uniform(-0.15, 0.15),
                             -height_bot))
    bm.verts.ensure_lookup_table()
    for i in range(sides):
        a = ring[i]
        b = ring[(i + 1) % sides]
        bm.faces.new((a, b, apex_top))
        bm.faces.new((b, a, apex_bot))

    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(mesh)
    bm.free()

    obj.location = location
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    return obj


def create_hex_prism(name, location, radius, depth, rotation=(0, 0, 0), mat=None,
                     collection=None, bevel=True, scale=None):
    """Prisma hexagonal (cuerpo cilindrico-hexagonal del fuselaje)."""
    return create_cylinder(name, location, radius, depth, vertices=6, rotation=rotation,
                           mat=mat, collection=collection, bevel=bevel, scale=scale)


def link_between(name, p0, p1, radius, mat, collection, vertices=14, bevel=True):
    """Cilindro que conecta dos puntos (segmentos del brazo robotico)."""
    v0 = Vector(p0)
    v1 = Vector(p1)
    d = v1 - v0
    length = d.length
    mid = (v0 + v1) * 0.5
    rot = d.to_track_quat('Z', 'Y').to_euler()
    return create_cylinder(name, tuple(mid), radius, length, vertices=vertices,
                           rotation=(rot.x, rot.y, rot.z), mat=mat, collection=collection,
                           bevel=bevel)


# -------------------------------------------------------------
# MATERIALS
# -------------------------------------------------------------
def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35,
                       wear_hex="#B9BDC2", wear_amount=0.55, noise_scale=90.0,
                       bump_strength=0.06):
    """Industrial micro-noise PBR + edge wear driven by geometry pointiness."""
    base_color = srgb_to_linear(base_color_hex)

    geom = nodes.new('ShaderNodeNewGeometry')
    geom.location = (-1000, 200)
    wear_ramp = nodes.new('ShaderNodeValToRGB')
    wear_ramp.location = (-800, 200)
    wear_ramp.color_ramp.elements[0].position = 0.52
    wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
    wear_ramp.color_ramp.elements[1].position = 0.62
    wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)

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
    add_noise_and_wear(nodes, links, bsdf, hex_color, metallic, roughness,
                       wear_amount=wear_amount)
    return mat


def create_hazard_stripe_material(name="Mat_Hazard_Stripes", color_a="#FFD700",
                                  color_b="#1A1A1A", scale=9.0):
    """Franjas de advertencia diagonales a 45 grados (#FFD700 / #1A1A1A)."""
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
    wave.inputs['Scale'].default_value = scale

    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.location = (-280, 0)
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear(color_a)
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear(color_b)
    color_ramp.color_ramp.interpolation = 'CONSTANT'

    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.25)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.42)

    bump_noise = nodes.new('ShaderNodeTexNoise')
    bump_noise.location = (-400, -300)
    bump_noise.inputs['Scale'].default_value = 110.0
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -300)
    bump.inputs['Strength'].default_value = 0.05
    links.new(bump_noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def create_crystal_material(name="Mat_EnergyCrystal", hex_color="#00D9FF", strength=12.0):
    """Cristal energetico cian: emision intensa + refraccion/transmision."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()

    output = nodes.new('ShaderNodeOutputMaterial')
    output.location = (600, 0)

    # Capa refractiva (vidrio cian) mezclada con emision fuerte
    glass = nodes.new('ShaderNodeBsdfGlass')
    glass.location = (0, -200)
    glass.inputs['Color'].default_value = srgb_to_linear("#1FE6FF")
    glass.inputs['Roughness'].default_value = 0.06
    glass.inputs['IOR'].default_value = 1.62

    emission = nodes.new('ShaderNodeEmission')
    emission.location = (0, 120)
    emission.inputs['Color'].default_value = srgb_to_linear(hex_color)
    emission.inputs['Strength'].default_value = strength

    # Vetas internas: el ruido modula la intensidad para que no sea plano
    noise = nodes.new('ShaderNodeTexNoise')
    noise.location = (-600, 320)
    noise.inputs['Scale'].default_value = 6.5
    noise.inputs['Detail'].default_value = 6.0
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.location = (-380, 320)
    ramp.color_ramp.elements[0].position = 0.32
    ramp.color_ramp.elements[0].color = (0.45, 0.45, 0.45, 1.0)
    ramp.color_ramp.elements[1].position = 0.70
    ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
    strength_mul = nodes.new('ShaderNodeMath')
    strength_mul.operation = 'MULTIPLY'
    strength_mul.location = (-180, 320)
    strength_mul.inputs[1].default_value = strength
    links.new(noise.outputs['Fac'], ramp.inputs['Fac'])
    links.new(ramp.outputs['Color'], strength_mul.inputs[0])
    links.new(strength_mul.outputs['Value'], emission.inputs['Strength'])

    # Fresnel: bordes mas emisivos, centro mas refractivo
    fresnel = nodes.new('ShaderNodeFresnel')
    fresnel.location = (-180, -40)
    fresnel.inputs['IOR'].default_value = 1.45

    mix = nodes.new('ShaderNodeMixShader')
    mix.location = (330, 0)
    links.new(fresnel.outputs['Fac'], mix.inputs['Fac'])
    links.new(glass.outputs['BSDF'], mix.inputs[1])
    links.new(emission.outputs['Emission'], mix.inputs[2])
    links.new(mix.outputs['Shader'], output.inputs['Surface'])

    mat.use_backface_culling = False
    try:
        mat.blend_method = 'BLEND'
    except Exception:
        pass
    return mat


def create_emission_material(name, hex_color, strength=6.0):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear(hex_color))
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear(hex_color))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', strength)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.25)
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.0)
    return mat


def create_glass_material(name="Mat_CockpitGlass"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#0A2430"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.6)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.08)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#00D9FF"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 0.9)
    return mat


def create_grille_material(name="Mat_Grille", hex_color="#1A1A1A"):
    """Patron de rejilla para toberas / ventilacion."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")

    tex_coord = nodes.new('ShaderNodeTexCoord')
    tex_coord.location = (-900, 0)
    mapping = nodes.new('ShaderNodeMapping')
    mapping.location = (-720, 0)
    mapping.inputs['Scale'].default_value = Vector((14.0, 14.0, 14.0))
    checker = nodes.new('ShaderNodeTexChecker')
    checker.location = (-520, 0)
    checker.inputs['Color1'].default_value = srgb_to_linear(hex_color)
    checker.inputs['Color2'].default_value = srgb_to_linear("#41464B")
    checker.inputs['Scale'].default_value = 12.0
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], checker.inputs['Vector'])
    links.new(checker.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.75)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.55)

    bump = nodes.new('ShaderNodeBump')
    bump.location = (-250, -250)
    bump.inputs['Strength'].default_value = 0.35
    bump.inputs['Distance'].default_value = 0.02
    links.new(checker.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def create_panel_material(name="Mat_TechPanel", hex_color="#3A3A3A"):
    """Paneles grises con lineas de panel (brick) para detalle industrial."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")

    tex_coord = nodes.new('ShaderNodeTexCoord')
    tex_coord.location = (-1000, 0)
    mapping = nodes.new('ShaderNodeMapping')
    mapping.location = (-820, 0)
    mapping.inputs['Scale'].default_value = Vector((4.0, 4.0, 4.0))

    brick = nodes.new('ShaderNodeTexBrick')
    brick.location = (-620, 0)
    brick.inputs['Color1'].default_value = srgb_to_linear(hex_color)
    brick.inputs['Color2'].default_value = srgb_to_linear("#4A4A4A")
    brick.inputs['Mortar'].default_value = srgb_to_linear("#151515")
    brick.inputs['Scale'].default_value = 2.0
    brick.inputs['Mortar Size'].default_value = 0.02
    brick.inputs['Brick Width'].default_value = 0.6
    brick.inputs['Row Height'].default_value = 0.35

    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], brick.inputs['Vector'])
    links.new(brick.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.62)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.44)

    bump = nodes.new('ShaderNodeBump')
    bump.location = (-250, -250)
    bump.inputs['Strength'].default_value = 0.22
    bump.inputs['Distance'].default_value = 0.014
    links.new(brick.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    return mat


def create_materials():
    print("Creating AAA PBR materials...")
    return {
        'orange':        create_simple_pbr("Mat_Orange_Hull", "#FF8C00", 0.42, 0.38, 0.55),
        'orange_dark':   create_simple_pbr("Mat_Orange_Dark", "#C96A00", 0.48, 0.42, 0.60),
        'orange_bright': create_simple_pbr("Mat_Orange_Bright", "#FFA632", 0.35, 0.33, 0.45),
        'panel':         create_panel_material("Mat_GreyPanel", "#3A3A3A"),
        'panel_flat':    create_simple_pbr("Mat_GreyPanel_Flat", "#3A3A3A", 0.65, 0.45, 0.50),
        'metal_grey':    create_simple_pbr("Mat_MetalGrey", "#6A6E72", 0.85, 0.34, 0.65),
        'metal_light':   create_simple_pbr("Mat_MetalLight", "#9AA0A6", 0.90, 0.28, 0.70),
        'thruster':      create_simple_pbr("Mat_ThrusterBody", "#4A4A4A", 0.80, 0.40, 0.60),
        'nozzle_dark':   create_simple_pbr("Mat_NozzleDark", "#141414", 0.70, 0.55, 0.35),
        'hazard':        create_hazard_stripe_material("Mat_Hazard", "#FFD700", "#1A1A1A", 9.0),
        'hazard_fine':   create_hazard_stripe_material("Mat_Hazard_Fine", "#FFD700", "#1A1A1A", 16.0),
        'crystal':       create_crystal_material("Mat_EnergyCrystal", "#00D9FF", 12.0),
        'crystal_soft':  create_crystal_material("Mat_EnergyCrystal_Soft", "#00D9FF", 7.0),
        'led_cyan':      create_emission_material("Mat_LED_Cyan", "#00D9FF", 9.0),
        'led_amber':     create_emission_material("Mat_LED_Amber", "#FFB020", 7.0),
        'thruster_glow': create_emission_material("Mat_ThrusterGlow", "#37C8FF", 14.0),
        'glass':         create_glass_material("Mat_CockpitGlass"),
        'grille':        create_grille_material("Mat_Grille", "#1A1A1A"),
    }


# =============================================================
# BUILD: CUERPO CENTRAL CILINDRICO-HEXAGONAL
# =============================================================
def build_central_body(mats, col):
    """Fuselaje alargado hexagonal naranja con paneles grises intercalados.

    Eje longitudinal = X. Proa en +X, seccion de cristales en -X.
    """
    print("Building Central Hexagonal Fuselage...")

    ROT_X = (0, math.radians(90), 0)  # cilindro tumbado a lo largo de X

    # --- Espina principal hexagonal ---
    create_hex_prism("Hull_Main", (0.0, 0.0, 1.0), radius=2.30, depth=13.0,
                     rotation=ROT_X, mat=mats['orange'], collection=col)

    # Chaflan / seccion hexagonal secundaria un poco mas ancha (cintura)
    create_hex_prism("Hull_Waist", (-0.4, 0.0, 1.0), radius=2.52, depth=3.0,
                     rotation=ROT_X, mat=mats['orange_dark'], collection=col)

    # --- Anillos de panel gris intercalados a lo largo del fuselaje ---
    for i, px in enumerate([-4.6, -2.0, 1.4, 4.2]):
        create_hex_prism(f"Hull_PanelRing_{i}", (px, 0.0, 1.0), radius=2.38, depth=0.85,
                         rotation=ROT_X, mat=mats['panel'], collection=col)

    # --- Franjas hazard diagonales en juntas clave ---
    for i, px in enumerate([-3.3, 2.8]):
        create_hex_prism(f"Hull_HazardBand_{i}", (px, 0.0, 1.0), radius=2.42, depth=0.55,
                         rotation=ROT_X, mat=mats['hazard'], collection=col)

    # --- Quilla inferior (viga estructural) ---
    create_box("Hull_Keel", (-0.2, 0.0, -1.05), (12.4, 1.9, 0.7),
               mat=mats['panel_flat'], collection=col)
    create_box("Hull_Keel_Trim", (-0.2, 0.0, -1.42), (11.6, 1.35, 0.28),
               mat=mats['orange_dark'], collection=col)

    # --- Lomo superior: carena dorsal con conductos ---
    create_box("Hull_Spine", (-0.6, 0.0, 3.05), (10.8, 1.7, 0.85),
               mat=mats['orange'], collection=col)
    create_box("Hull_Spine_Panel", (-0.6, 0.0, 3.52), (9.4, 1.15, 0.22),
               mat=mats['panel_flat'], collection=col)
    for i, px in enumerate([-4.2, -1.0, 2.4]):
        create_box(f"Hull_Spine_Rib_{i}", (px, 0.0, 3.45), (0.42, 2.05, 0.5),
                   mat=mats['metal_grey'], collection=col)

    # Conductos gemelos que recorren el lomo hacia la seccion de cristales
    for i, sy in enumerate([-0.95, 0.95]):
        create_cylinder(f"Hull_DorsalPipe_{i}", (-1.4, sy, 3.15), radius=0.20, depth=10.2,
                        vertices=12, rotation=ROT_X, mat=mats['metal_light'], collection=col)

    # --- Placas de blindaje laterales (paneles grises) ---
    for i, sy in enumerate([-1, 1]):
        for j, px in enumerate([-3.6, -0.6, 2.4]):
            create_box(f"Hull_ArmorPlate_{i}_{j}", (px, sy * 2.12, 1.15),
                       (2.0, 0.30, 1.9), mat=mats['panel'], collection=col)
            # Refuerzos naranjas sobre el blindaje
            create_box(f"Hull_ArmorTrim_{i}_{j}", (px, sy * 2.30, 1.15),
                       (2.16, 0.14, 0.55), mat=mats['orange_bright'], collection=col)

    # --- Tuberia industrial en la quilla ---
    for i, sy in enumerate([-0.7, 0.7]):
        create_cylinder(f"Hull_KeelPipe_{i}", (-0.4, sy, -1.28), radius=0.17, depth=11.0,
                        vertices=10, rotation=ROT_X, mat=mats['metal_grey'], collection=col)


# =============================================================
# BUILD: CABINA FRONTAL POLIGONAL (COCKPIT)
# =============================================================
def build_cockpit(mats, col):
    print("Building Front Polygonal Cockpit...")

    # Cuello de transicion del fuselaje a la cabina
    create_hex_prism("Cockpit_Neck", (6.9, 0.0, 1.0), radius=2.18, depth=1.4,
                     rotation=(0, math.radians(90), 0), mat=mats['panel'], collection=col)

    # Cuerpo poligonal de la cabina, elevado sobre el chasis
    cab = create_box("Cockpit_Body", (8.5, 0.0, 1.55), (2.9, 3.5, 2.5),
                     mat=mats['orange'], collection=col)
    # Morro biselado inclinado
    create_box("Cockpit_Nose", (10.15, 0.0, 1.30), (1.5, 3.0, 1.8),
               rotation=(0, math.radians(-14), 0), mat=mats['orange'], collection=col)
    create_box("Cockpit_NoseCap", (11.0, 0.0, 1.05), (0.5, 2.4, 1.3),
               mat=mats['panel_flat'], collection=col)

    # Parabrisas poligonal inclinado (vidrio cian)
    create_box("Cockpit_Windshield", (9.85, 0.0, 2.22), (1.55, 2.62, 1.35),
               rotation=(0, math.radians(-32), 0), mat=mats['glass'], collection=col)
    # Ventanas laterales
    for i, sy in enumerate([-1, 1]):
        create_box(f"Cockpit_SideWindow_{i}", (8.7, sy * 1.80, 1.95),
                   (1.85, 0.22, 0.95), rotation=(0, math.radians(-6), 0),
                   mat=mats['glass'], collection=col)

    # Marco / montantes del parabrisas
    create_box("Cockpit_Frame_Top", (9.55, 0.0, 2.92), (1.9, 3.05, 0.28),
               rotation=(0, math.radians(-30), 0), mat=mats['panel_flat'], collection=col)
    for i, sy in enumerate([-1, 1]):
        create_box(f"Cockpit_Pillar_{i}", (9.85, sy * 1.42, 2.22), (1.7, 0.20, 1.45),
                   rotation=(0, math.radians(-32), 0), mat=mats['orange_dark'], collection=col)

    # Techo con luces de trabajo
    create_box("Cockpit_Roof", (8.5, 0.0, 2.95), (2.7, 3.25, 0.35),
               mat=mats['panel'], collection=col)
    for i, sy in enumerate([-1.05, 1.05]):
        create_box(f"Cockpit_Floodlight_{i}", (9.55, sy, 3.22), (0.55, 0.5, 0.34),
                   mat=mats['metal_grey'], collection=col)
        create_box(f"Cockpit_FloodLens_{i}", (9.86, sy, 3.20), (0.10, 0.40, 0.26),
                   mat=mats['led_amber'], collection=col, bevel=False)
        add_point_light(col, f"Cockpit_FloodLight_{i}", (10.6, sy, 3.15),
                        "#FFC24A", 260.0, size=0.28)

    # Franja hazard bajo la cabina
    create_box("Cockpit_HazardStrip", (8.5, 0.0, 0.28), (2.95, 3.58, 0.34),
               mat=mats['hazard_fine'], collection=col)

    # --- Panel de control frontal con LEDs cian ---
    create_box("Cockpit_CtrlPanel", (11.12, 0.0, 1.62), (0.34, 2.15, 0.85),
               mat=mats['panel_flat'], collection=col)
    for r in range(2):
        for c in range(5):
            create_box(f"Cockpit_LED_{r}_{c}",
                       (11.30, -0.80 + c * 0.40, 1.42 + r * 0.34),
                       (0.10, 0.22, 0.15),
                       mat=(mats['led_cyan'] if (r + c) % 3 != 0 else mats['led_amber']),
                       collection=col, bevel=False)
    add_point_light(col, "Cockpit_PanelGlow", (11.9, 0.0, 1.6), "#00D9FF", 200.0, size=0.5)

    # Barras antivuelco / asideros
    for i, sy in enumerate([-1, 1]):
        create_cylinder(f"Cockpit_Rail_{i}", (8.9, sy * 1.82, 3.25), radius=0.09, depth=2.6,
                        vertices=8, rotation=(0, math.radians(90), 0),
                        mat=mats['metal_light'], collection=col)


# =============================================================
# BUILD: MODULOS LATERALES CILINDRICOS
# =============================================================
def build_lateral_modules(mats, col):
    """Cilindros acoplados a los lados en naranja con franjas hazard
    amarillas y paneles grises intercalados."""
    print("Building Lateral Cylindrical Modules...")

    ROT_X = (0, math.radians(90), 0)

    for i, sy in enumerate([-1, 1]):
        y = sy * 3.75
        tag = "L" if sy < 0 else "R"

        # Pilones de anclaje al fuselaje
        for j, px in enumerate([-2.6, 1.6]):
            create_box(f"LatMod_{tag}_Pylon_{j}", (px, sy * 2.65, 1.05),
                       (1.25, 1.5, 0.9), mat=mats['metal_grey'], collection=col)

        # Cuerpo cilindrico principal
        create_cylinder(f"LatMod_{tag}_Body", (-0.6, y, 1.0), radius=1.32, depth=9.6,
                        vertices=24, rotation=ROT_X, mat=mats['orange'], collection=col)

        # Paneles grises intercalados
        for j, px in enumerate([-3.7, -0.7, 2.4]):
            create_cylinder(f"LatMod_{tag}_Panel_{j}", (px, y, 1.0), radius=1.38,
                            depth=0.95, vertices=24, rotation=ROT_X,
                            mat=mats['panel'], collection=col)

        # Franjas de advertencia amarillas
        for j, px in enumerate([-2.3, 1.0, 3.6]):
            create_cylinder(f"LatMod_{tag}_Hazard_{j}", (px, y, 1.0), radius=1.40,
                            depth=0.50, vertices=24, rotation=ROT_X,
                            mat=mats['hazard'], collection=col)

        # Tapas / domos de los extremos
        create_cylinder(f"LatMod_{tag}_CapF", (4.35, y, 1.0), radius=1.24, depth=0.5,
                        vertices=24, rotation=ROT_X, mat=mats['orange_dark'], collection=col)
        create_sphere(f"LatMod_{tag}_NoseDome", (4.75, y, 1.0), 1.20,
                      mat=mats['orange_bright'], collection=col, scale=(0.55, 1.0, 1.0))
        create_cylinder(f"LatMod_{tag}_CapR", (-5.5, y, 1.0), radius=1.26, depth=0.65,
                        vertices=24, rotation=ROT_X, mat=mats['panel_flat'], collection=col)

        # Tuberia externa longitudinal + valvulas
        create_cylinder(f"LatMod_{tag}_Pipe", (-0.6, y + sy * 1.30, 1.72), radius=0.16,
                        depth=8.6, vertices=10, rotation=ROT_X,
                        mat=mats['metal_light'], collection=col)
        for j, px in enumerate([-3.0, 0.4, 3.0]):
            create_cylinder(f"LatMod_{tag}_Valve_{j}", (px, y + sy * 1.30, 1.72),
                            radius=0.30, depth=0.34, vertices=12,
                            rotation=(math.radians(90), 0, 0),
                            mat=mats['metal_grey'], collection=col)

        # LEDs de estado cian en el flanco exterior
        for j in range(4):
            create_box(f"LatMod_{tag}_LED_{j}", (-3.4 + j * 2.1, y + sy * 1.32, 0.35),
                       (0.55, 0.10, 0.16), mat=mats['led_cyan'], collection=col, bevel=False)
        add_point_light(col, f"LatMod_{tag}_LEDGlow", (0.0, y + sy * 2.0, 0.4),
                        "#00D9FF", 180.0, size=0.8)

        # Costillas de refuerzo
        for j, px in enumerate([-4.6, -1.9, 0.9, 3.4]):
            create_torus(f"LatMod_{tag}_Rib_{j}", (px, y, 1.0), 1.36, 0.09,
                         rotation=(0, math.radians(90), 0),
                         mat=mats['metal_grey'], collection=col)


# =============================================================
# BUILD: RACIMO DE CRISTALES ENERGETICOS CIAN
# =============================================================
def build_crystal_cluster(mats, col):
    """Racimos de cristales octaedricos irregulares en la seccion trasera."""
    print("Building Cyan Energy Crystal Cluster...")

    ROT_X = (0, math.radians(90), 0)

    # --- Bastidor / cuna de contencion de la seccion trasera ---
    create_hex_prism("CrystalBay_Hub", (-7.2, 0.0, 1.15), radius=2.55, depth=2.4,
                     rotation=ROT_X, mat=mats['panel'], collection=col)
    create_hex_prism("CrystalBay_Collar", (-6.2, 0.0, 1.1), radius=2.62, depth=0.6,
                     rotation=ROT_X, mat=mats['hazard'], collection=col)
    create_box("CrystalBay_Cradle", (-8.6, 0.0, 0.25), (3.4, 5.4, 1.1),
               mat=mats['panel_flat'], collection=col)
    create_box("CrystalBay_Cradle_Trim", (-8.6, 0.0, 0.88), (3.1, 5.0, 0.25),
               mat=mats['orange_dark'], collection=col)

    # Brazos de contencion que abrazan el racimo
    for i, sy in enumerate([-1, 1]):
        create_box(f"CrystalBay_Arm_{i}", (-8.4, sy * 2.75, 2.2), (2.7, 0.45, 0.65),
                   rotation=(math.radians(sy * -22), 0, 0),
                   mat=mats['metal_grey'], collection=col)
        create_box(f"CrystalBay_ArmTip_{i}", (-9.5, sy * 2.05, 3.35), (0.7, 0.42, 0.6),
                   mat=mats['orange'], collection=col)

    # --- Racimo principal de cristales ---
    # (x, y, z, radio, alto_sup, alto_inf, tilt_deg, yaw_deg, mat_key)
    crystals = [
        (-9.0,  0.00, 2.20, 0.95, 3.90, 0.90,   4,   0,  'crystal'),
        (-8.1, -1.45, 1.95, 0.70, 2.95, 0.75,  22,  35,  'crystal'),
        (-8.1,  1.45, 1.95, 0.72, 3.05, 0.75, -22, -35,  'crystal'),
        (-10.0, -1.05, 1.80, 0.62, 2.55, 0.70,  28, 110,  'crystal_soft'),
        (-10.0,  1.05, 1.80, 0.64, 2.70, 0.70, -28, -110, 'crystal'),
        (-9.4,  -2.30, 1.25, 0.50, 1.95, 0.55,  38,  70,  'crystal_soft'),
        (-9.4,   2.30, 1.25, 0.52, 2.05, 0.55, -38, -70,  'crystal'),
        (-7.6,   0.00, 3.30, 0.55, 2.20, 0.60, -12,  20,  'crystal_soft'),
        (-10.7,  0.00, 1.35, 0.58, 2.30, 0.60,  16, 150,  'crystal'),
        (-8.8,  -0.80, 3.55, 0.42, 1.60, 0.45,  30,  55,  'crystal_soft'),
        (-8.8,   0.80, 3.55, 0.44, 1.70, 0.45, -30, -55,  'crystal'),
    ]
    for i, (cx, cy, cz, r, ht, hb, tilt, yaw, mkey) in enumerate(crystals):
        create_crystal(f"Crystal_{i}", (cx, cy, cz), r, ht, hb,
                       sides=6, irregularity=0.32,
                       rotation=(math.radians(tilt), math.radians(yaw * 0.25),
                                 math.radians(yaw)),
                       mat=mats[mkey], collection=col)
        # Base de anclaje metalica de cada cristal
        create_cylinder(f"Crystal_Socket_{i}", (cx, cy, cz - hb * 0.82), radius=r * 1.22,
                        depth=0.36, vertices=6, mat=mats['metal_grey'], collection=col)

    # --- Luces reales por foco de cristal (bloom sin compositor) ---
    add_point_light(col, "Crystal_CoreLight", (-9.0, 0.0, 3.0), "#00D9FF", 2600.0, size=1.2)
    add_point_light(col, "Crystal_Light_L", (-8.6, -1.9, 2.4), "#00D9FF", 1100.0, size=0.9)
    add_point_light(col, "Crystal_Light_R", (-8.6, 1.9, 2.4), "#00D9FF", 1100.0, size=0.9)
    add_point_light(col, "Crystal_Light_Back", (-10.6, 0.0, 2.2), "#19E6FF", 900.0, size=0.8)
    add_point_light(col, "Crystal_Bounce", (-8.8, 0.0, 0.2), "#00A8CC", 700.0, size=1.5)

    # --- Anillo contenedor emisivo bajo el racimo ---
    create_torus("CrystalBay_EnergyRing", (-8.9, 0.0, 0.95), 2.35, 0.13,
                 rotation=(0, 0, 0), mat=mats['led_cyan'], collection=col)

    # Conductos de energia hacia el fuselaje
    for i, sy in enumerate([-1.1, 1.1]):
        create_cylinder(f"CrystalBay_Conduit_{i}", (-6.6, sy, 2.05), radius=0.22, depth=3.2,
                        vertices=12, rotation=ROT_X, mat=mats['metal_light'], collection=col)
        create_cylinder(f"CrystalBay_ConduitGlow_{i}", (-6.6, sy, 2.05), radius=0.24,
                        depth=0.9, vertices=12, rotation=ROT_X,
                        mat=mats['led_cyan'], collection=col, bevel=False)


# =============================================================
# BUILD: BRAZO ROBOTICO MINERO (3 SEGMENTOS + GRIPPER)
# =============================================================
def build_robotic_arm(mats, col):
    """Brazo articulado de 3 segmentos con pinza terminal y
    articulaciones redondeadas."""
    print("Building Robotic Mining Arm...")

    # --- Base giratoria montada en el costado/quilla de estribor ---
    base = Vector((3.2, -4.15, 0.10))
    create_box("Arm_Mount", (base.x, base.y + 0.55, base.z - 0.2), (2.1, 1.5, 1.0),
               mat=mats['panel_flat'], collection=col)
    create_cylinder("Arm_Turret", (base.x, base.y, base.z + 0.45), radius=1.05, depth=1.1,
                    vertices=20, mat=mats['orange'], collection=col)
    create_cylinder("Arm_TurretHazard", (base.x, base.y, base.z + 0.98), radius=1.09,
                    depth=0.28, vertices=20, mat=mats['hazard_fine'], collection=col)
    create_sphere("Arm_Joint0", (base.x, base.y, base.z + 1.25), 0.78,
                  mat=mats['metal_light'], collection=col)

    # --- Cadena cinematica de 3 segmentos ---
    j0 = Vector((base.x, base.y, base.z + 1.25))
    j1 = j0 + Vector((-0.55, -2.30, 2.55))    # codo (segmento 1: brazo superior)
    j2 = j1 + Vector((2.85, -2.05, 0.35))     # muneca (segmento 2: antebrazo)
    j3 = j2 + Vector((1.55, -0.85, -1.70))    # base del gripper (segmento 3)

    seg_specs = [
        ("Arm_Seg1", j0, j1, 0.52, mats['orange']),
        ("Arm_Seg2", j1, j2, 0.44, mats['orange']),
        ("Arm_Seg3", j2, j3, 0.34, mats['metal_grey']),
    ]
    for name, p0, p1, rad, mat in seg_specs:
        link_between(name, p0, p1, rad, mat, col, vertices=16)
        # Carcasa gris + franja hazard sobre cada segmento
        mid = (Vector(p0) + Vector(p1)) * 0.5
        d = Vector(p1) - Vector(p0)
        rot = d.to_track_quat('Z', 'Y').to_euler()
        create_cylinder(f"{name}_Sleeve", tuple(mid), rad * 1.14, d.length * 0.30,
                        vertices=16, rotation=(rot.x, rot.y, rot.z),
                        mat=mats['panel'], collection=col)
        create_cylinder(f"{name}_Hazard", tuple(mid + d.normalized() * (d.length * 0.30)),
                        rad * 1.16, 0.26, vertices=16, rotation=(rot.x, rot.y, rot.z),
                        mat=mats['hazard_fine'], collection=col)
        # Piston hidraulico paralelo
        off = Vector((0.0, 0.0, rad * 1.5))
        link_between(f"{name}_Piston", tuple(Vector(p0) + off), tuple(Vector(p1) + off),
                     rad * 0.26, mats['metal_light'], col, vertices=10, bevel=False)

    # Articulaciones redondeadas
    for i, (jp, jr) in enumerate([(j1, 0.62), (j2, 0.52), (j3, 0.40)]):
        create_sphere(f"Arm_Joint{i+1}", tuple(jp), jr,
                      mat=mats['metal_light'], collection=col)
        create_torus(f"Arm_JointRing{i+1}", tuple(jp), jr * 1.12, 0.07,
                     rotation=(math.radians(90), 0, 0),
                     mat=mats['orange_dark'], collection=col)

    # --- Cabezal / gripper terminal ---
    wrist_dir = (j3 - j2).normalized()
    head = j3 + wrist_dir * 0.55
    hrot = wrist_dir.to_track_quat('Z', 'Y').to_euler()

    create_cylinder("Gripper_Housing", tuple(head), 0.52, 0.90, vertices=16,
                    rotation=(hrot.x, hrot.y, hrot.z), mat=mats['orange'], collection=col)
    create_cylinder("Gripper_Collar", tuple(head + wrist_dir * 0.50), 0.55, 0.24,
                    vertices=16, rotation=(hrot.x, hrot.y, hrot.z),
                    mat=mats['hazard_fine'], collection=col)

    # Lampara de trabajo del cabezal
    create_cylinder("Gripper_Lamp", tuple(head - wrist_dir * 0.40), 0.26, 0.16, vertices=12,
                    rotation=(hrot.x, hrot.y, hrot.z), mat=mats['led_cyan'],
                    collection=col, bevel=False)
    add_point_light(col, "Gripper_LampLight", tuple(head + wrist_dir * 1.8),
                    "#00D9FF", 420.0, size=0.35)

    # Tres dedos de la pinza abiertos hacia fuera
    up = Vector((0, 0, 1))
    side = wrist_dir.cross(up)
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    perp = wrist_dir.cross(side).normalized()

    tip_base = head + wrist_dir * 0.62
    for f in range(3):
        ang = math.radians(f * 120.0 + 30.0)
        radial = (side * math.cos(ang) + perp * math.sin(ang))
        knuckle = tip_base + radial * 0.42 + wrist_dir * 0.20
        claw_mid = knuckle + radial * 0.42 + wrist_dir * 0.72
        claw_tip = claw_mid - radial * 0.22 + wrist_dir * 0.78

        create_sphere(f"Gripper_Knuckle_{f}", tuple(knuckle), 0.20,
                      mat=mats['metal_light'], collection=col)
        link_between(f"Gripper_Finger_{f}", tuple(knuckle), tuple(claw_mid), 0.15,
                     mats['metal_grey'], col, vertices=10)
        link_between(f"Gripper_Claw_{f}", tuple(claw_mid), tuple(claw_tip), 0.11,
                     mats['nozzle_dark'], col, vertices=8)

    # Manguera hidraulica desde el fuselaje a la base del brazo
    for i, dz in enumerate([0.0, 0.35]):
        create_cylinder(f"Arm_Hose_{i}", (2.2, -3.45, 0.55 + dz), radius=0.11, depth=2.2,
                        vertices=8, rotation=(math.radians(56), 0, math.radians(20)),
                        mat=mats['nozzle_dark'], collection=col, bevel=False)


# =============================================================
# BUILD: PROPULSORES TRASEROS Y LATERALES
# =============================================================
def build_thrusters(mats, col):
    """6 motores cilindricos grises (#4A4A4A) con toberas oscuras."""
    print("Building Rear and Lateral Thrusters...")

    ROT_X = (0, math.radians(90), 0)

    # (nombre, posicion del cuerpo, radio, largo)
    engines = [
        ("EngMainL", (-5.4, -1.30, 2.55), 0.92, 2.2),
        ("EngMainR", (-5.4,  1.30, 2.55), 0.92, 2.2),
        ("EngLowL",  (-5.2, -2.55, -0.45), 0.74, 1.9),
        ("EngLowR",  (-5.2,  2.55, -0.45), 0.74, 1.9),
        ("EngSideL", (-5.9, -3.75, 1.00), 0.86, 2.0),
        ("EngSideR", (-5.9,  3.75, 1.00), 0.86, 2.0),
    ]

    for name, loc, r, ln in engines:
        x, y, z = loc
        # Cuerpo del motor
        create_cylinder(f"{name}_Body", (x, y, z), radius=r, depth=ln, vertices=20,
                        rotation=ROT_X, mat=mats['thruster'], collection=col)
        # Collar naranja de montaje (lado proa)
        create_cylinder(f"{name}_Collar", (x + ln * 0.48, y, z), radius=r * 1.08,
                        depth=0.34, vertices=20, rotation=ROT_X,
                        mat=mats['orange'], collection=col)
        # Banda hazard
        create_cylinder(f"{name}_Hazard", (x + ln * 0.18, y, z), radius=r * 1.06,
                        depth=0.28, vertices=20, rotation=ROT_X,
                        mat=mats['hazard_fine'], collection=col)
        # Rejilla de refrigeracion
        create_cylinder(f"{name}_Grille", (x - ln * 0.10, y, z), radius=r * 1.04,
                        depth=ln * 0.35, vertices=20, rotation=ROT_X,
                        mat=mats['grille'], collection=col)
        # Tobera oscura acampanada
        create_cone(f"{name}_Nozzle", (x - ln * 0.62 - 0.28, y, z),
                    radius1=r * 1.20, radius2=r * 0.66, depth=0.95, vertices=20,
                    rotation=(0, math.radians(-90), 0),
                    mat=mats['nozzle_dark'], collection=col)
        # Nucleo emisivo + luz real (bloom sin compositor)
        create_cylinder(f"{name}_Glow", (x - ln * 0.62 - 0.62, y, z), radius=r * 0.62,
                        depth=0.18, vertices=20, rotation=ROT_X,
                        mat=mats['thruster_glow'], collection=col, bevel=False)
        add_point_light(col, f"{name}_Light", (x - ln * 0.62 - 1.25, y, z),
                        "#37C8FF", 950.0, size=0.45)
        # Pilon de anclaje
        create_box(f"{name}_Pylon", (x + ln * 0.55, y * 0.55, z * 0.6 + 0.4),
                   (1.0, abs(y) * 0.9 + 0.5, 0.45), mat=mats['metal_grey'], collection=col)

    # --- Placa de popa / mamparo del bloque motor ---
    create_hex_prism("Stern_Bulkhead", (-6.35, 0.0, 1.05), radius=2.48, depth=0.55,
                     rotation=ROT_X, mat=mats['panel'], collection=col)
    create_hex_prism("Stern_HazardRing", (-6.62, 0.0, 1.05), radius=2.52, depth=0.30,
                     rotation=ROT_X, mat=mats['hazard'], collection=col)

    # Radiadores del bloque motor
    for i, sy in enumerate([-1, 1]):
        create_box(f"Radiator_{i}", (-5.0, sy * 3.05, 3.15), (2.2, 0.18, 1.5),
                   rotation=(math.radians(sy * 18), 0, 0),
                   mat=mats['metal_light'], collection=col)
        for j in range(5):
            create_box(f"Radiator_Fin_{i}_{j}", (-5.9 + j * 0.45, sy * 3.05, 3.15),
                       (0.08, 0.26, 1.56), rotation=(math.radians(sy * 18), 0, 0),
                       mat=mats['metal_grey'], collection=col, bevel=False)


# =============================================================
# BUILD: DETALLES - FRANJAS HAZARD, LEDS, GREEBLES
# =============================================================
def build_details(mats, col):
    print("Building Hazard Stripes, LED Panels and Greebles...")

    # --- Panel de control frontal secundario con LEDs cian (flancos) ---
    for i, sy in enumerate([-1, 1]):
        create_box(f"SidePanel_{i}", (5.2, sy * 2.30, 1.85), (1.5, 0.16, 0.9),
                   mat=mats['panel_flat'], collection=col)
        for j in range(4):
            create_box(f"SidePanel_LED_{i}_{j}", (4.70 + j * 0.34, sy * 2.42, 1.85),
                       (0.18, 0.10, 0.50),
                       mat=(mats['led_cyan'] if j % 2 == 0 else mats['led_amber']),
                       collection=col, bevel=False)
        add_point_light(col, f"SidePanel_Glow_{i}", (5.2, sy * 3.0, 1.9),
                        "#00D9FF", 140.0, size=0.5)

    # --- Franjas hazard diagonales en la quilla y el lomo ---
    create_box("Hazard_KeelStripe", (3.4, 0.0, -1.48), (2.4, 1.45, 0.22),
               mat=mats['hazard'], collection=col, bevel=False)
    create_box("Hazard_SpineStripe", (-3.8, 0.0, 3.56), (1.5, 1.25, 0.18),
               mat=mats['hazard'], collection=col, bevel=False)

    # --- Luces de navegacion en las esquinas ---
    nav = [
        ("NavFL", (10.6, -2.25, 2.4), "#00D9FF", 'led_cyan'),
        ("NavFR", (10.6,  2.25, 2.4), "#00D9FF", 'led_cyan'),
        ("NavRL", (-6.6, -4.30, 2.1), "#FFB020", 'led_amber'),
        ("NavRR", (-6.6,  4.30, 2.1), "#FFB020", 'led_amber'),
    ]
    for name, loc, hexc, mkey in nav:
        create_sphere(f"{name}_Lens", loc, 0.22, mat=mats[mkey], collection=col,
                      segments=12, rings=8)
        add_point_light(col, f"{name}_Light", loc, hexc, 120.0, size=0.25)

    # --- Greebles industriales sobre el casco ---
    greeble_spots = [
        (1.0, -2.30, 2.55), (-2.2, 2.30, 2.55), (4.0, 2.35, 0.15),
        (-1.4, -2.35, 0.05), (2.6, 0.0, 3.62), (-4.8, 0.0, -1.55),
    ]
    for i, (gx, gy, gz) in enumerate(greeble_spots):
        create_box(f"Greeble_{i}", (gx, gy, gz),
                   (random.uniform(0.35, 0.8), random.uniform(0.3, 0.6),
                    random.uniform(0.2, 0.45)),
                   mat=mats['metal_grey'], collection=col)
        create_box(f"Greeble_Cap_{i}", (gx, gy, gz + 0.28),
                   (0.22, 0.22, 0.12), mat=mats['orange_bright'],
                   collection=col, bevel=False)

    # --- Antenas / sensores ---
    create_cylinder("Antenna_Mast", (6.0, 0.0, 4.15), radius=0.07, depth=2.1,
                    vertices=8, mat=mats['metal_light'], collection=col, bevel=False)
    create_sphere("Antenna_Tip", (6.0, 0.0, 5.25), 0.16, mat=mats['led_cyan'],
                  collection=col, segments=10, rings=6)
    add_point_light(col, "Antenna_Light", (6.0, 0.0, 5.3), "#00D9FF", 90.0, size=0.2)

    create_box("Sensor_Dish_Mount", (-2.0, 0.0, 3.75), (0.4, 0.4, 0.5),
               mat=mats['metal_grey'], collection=col)
    create_cone("Sensor_Dish", (-2.0, 0.0, 4.35), radius1=0.85, radius2=0.12, depth=0.7,
                vertices=20, rotation=(math.radians(28), 0, 0),
                mat=mats['metal_light'], collection=col)

    # --- Escalerilla / asideros de mantenimiento ---
    for i in range(5):
        create_cylinder(f"Ladder_Rung_{i}", (6.6, -2.45, 0.1 + i * 0.42), radius=0.05,
                        depth=0.5, vertices=6, rotation=(math.radians(90), 0, 0),
                        mat=mats['metal_light'], collection=col, bevel=False)

    # --- Contenedores de carga de mineral en la quilla ---
    for i, px in enumerate([-1.6, 0.9]):
        create_box(f"OreCrate_{i}", (px, 0.0, -1.85), (1.5, 2.1, 0.85),
                   mat=mats['orange_dark'], collection=col)
        create_box(f"OreCrate_Band_{i}", (px, 0.0, -1.85), (1.56, 2.16, 0.22),
                   mat=mats['hazard_fine'], collection=col, bevel=False)
        # Mineral cristalino asomando
        create_crystal(f"OreCrate_Ore_{i}", (px, 0.0, -1.3), 0.42, 0.85, 0.30,
                       sides=6, irregularity=0.4, mat=mats['crystal_soft'], collection=col)


# =============================================================
# LIGHTING, CAMERA, RENDER
# =============================================================
def setup_lighting(col):
    print("Setting up Studio Lighting...")
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 4.2
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.rotation_euler = (math.radians(54), math.radians(8), math.radians(-42))
    col.objects.link(key_obj)

    fill_data = bpy.data.lights.new(name="Fill_Cyan", type='AREA')
    fill_data.energy = 9000.0
    fill_data.size = 18.0
    fill_data.color = (0.50, 0.72, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cyan", fill_data)
    fill_obj.location = (22.0, -18.0, 10.0)
    fdir = Vector((2.0, 0.0, 1.5)) - fill_obj.location
    fill_obj.rotation_euler = fdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(fill_obj)

    rim_data = bpy.data.lights.new(name="Rim_Light", type='AREA')
    rim_data.energy = 14000.0
    rim_data.size = 14.0
    rim_data.color = (1.0, 0.86, 0.72)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (-14.0, 20.0, 16.0)
    rdir = Vector((-2.0, 0.0, 2.0)) - rim_obj.location
    rim_obj.rotation_euler = rdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(rim_obj)

    kick_data = bpy.data.lights.new(name="Kicker_Front", type='AREA')
    kick_data.energy = 7000.0
    kick_data.size = 12.0
    kick_data.color = (0.96, 0.93, 0.9)
    kick_obj = bpy.data.objects.new("Kicker_Front", kick_data)
    kick_obj.location = (16.0, -16.0, 6.0)
    kdir = Vector((4.0, 0.0, 1.5)) - kick_obj.location
    kick_obj.rotation_euler = kdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(kick_obj)

    add_point_light(col, "Ground_Bounce", (2.0, -4.0, -6.0), "#4A5A6A", 4000.0, size=4.0)


def setup_camera(col):
    print("Setting up Camera...")
    cam_data = bpy.data.cameras.new(name="Camera_Iso")
    cam_obj = bpy.data.objects.new("Camera_Iso", cam_data)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    cam_obj.rotation_euler = dir_vec.to_track_quat('-Z', 'Y').to_euler()
    cam_data.lens = 42
    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def add_world_background():
    world = bpy.data.worlds.new("StudioWorld") if not bpy.data.worlds else bpy.data.worlds[0]
    bpy.context.scene.world = world
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    if bg:
        bg.inputs['Color'].default_value = srgb_to_linear("#101821")
        bg.inputs['Strength'].default_value = 0.60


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
    try:
        cycles.transmission_bounces = 12
        cycles.transparent_max_bounces = 16
        cycles.max_bounces = 12
    except Exception:
        pass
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
    print("=== Starting Asset 23: Sci-Fi Crystal Mining Station ===")
    col = clean_scene()
    mats = create_materials()

    build_central_body(mats, col)
    build_cockpit(mats, col)
    build_lateral_modules(mats, col)
    build_crystal_cluster(mats, col)
    build_robotic_arm(mats, col)
    build_thrusters(mats, col)
    build_details(mats, col)

    add_world_background()
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    preview_path = r"E:\naves mmo\blender\scifi_crystal_mining_station_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_crystal_mining_station.glb"
    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

    mesh_count = len([o for o in bpy.data.objects if o.type == 'MESH'])
    light_count = len([o for o in bpy.data.objects if o.type == 'LIGHT'])
    print(f"Mesh objects in scene: {mesh_count}")
    print(f"Light objects in scene: {light_count}")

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
    print("=== Asset 23 successfully created and exported! ===")


if __name__ == '__main__':
    main()
