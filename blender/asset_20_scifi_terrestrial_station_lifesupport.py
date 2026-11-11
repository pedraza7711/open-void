import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

# =============================================================
# Asset 20 – Sci-Fi Terrestrial Station: Life Support & Hydroponics
# Estación Terrestre Modular de Soporte Vital e Hidroponía
# =============================================================

# -------------------------------------------------------------
# COLOR CONVERSION & UTILITIES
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
def create_box(name, location, scale, rotation=(0,0,0), mat=None, collection=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.scale = scale
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0,0,0), mat=None, collection=None):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_sphere(name, location, radius, rotation=(0,0,0), mat=None, collection=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=location, segments=32, ring_count=16)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

def create_cone(name, location, radius1, radius2, depth, vertices=32, rotation=(0,0,0), mat=None, collection=None):
    bpy.ops.mesh.primitive_cone_add(vertices=vertices, radius1=radius1, radius2=radius2, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    return obj

# -------------------------------------------------------------
# MATERIAL CREATION
# -------------------------------------------------------------
def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35):
    base_color = srgb_to_linear(base_color_hex)
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', base_color)
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', metallic)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', roughness)
    # Micro-noise industrial PBR
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    tex_noise.inputs['Scale'].default_value = 80.0
    tex_noise.inputs['Detail'].default_value = 4.0
    # Bump for edge wear
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.05
    bump.inputs['Distance'].default_value = 0.015
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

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
    mapping.inputs['Scale'].default_value = Vector((8.0, 8.0, 8.0))
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    wave.inputs['Scale'].default_value = 8.0
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#FFB700")  # Industrial Yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#1A1A1A")  # Dark
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.2)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.4)
    return mat

def create_crystal_dome_material(name="Mat_CrystalDome"):
    """Translucent glass dome for the laboratory crown."""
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
    # Pale ice-blue tinted glass
    glass_col = srgb_to_linear("#B0E0FF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', glass_col)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.05)
    set_bsdf_input(bsdf, 'IOR', 'IOR', 1.45)
    set_bsdf_input(bsdf, 'Transmission Weight', 'Transmission', 0.92)
    set_bsdf_input(bsdf, 'Alpha', 'Alpha', 0.15)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#E0F5FF"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 0.5)
    return mat

def create_solar_mirror_material(name="Mat_SolarMirror"):
    """Reflective solar mirror/panel material."""
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#C8D8E8"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.98)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.05)
    set_bsdf_input(bsdf, 'Specular IOR Level', 'Specular', 1.0)
    return mat

def create_emissive_fluid_material(name, hex_color, strength=5.0):
    """Emissive fluid/crystal material for containment tanks."""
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
    col = srgb_to_linear(hex_color)
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', col)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', col)
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', strength)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.1)
    return mat

def create_containment_glass_material(name="Mat_ContainmentGlass"):
    """Transparent glass for containment tanks showing fluid inside."""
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
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#D0E8F0"))
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.02)
    set_bsdf_input(bsdf, 'IOR', 'IOR', 1.52)
    set_bsdf_input(bsdf, 'Transmission Weight', 'Transmission', 0.95)
    set_bsdf_input(bsdf, 'Alpha', 'Alpha', 0.12)
    return mat

def create_materials():
    mats = {}

    # 1. Industrial Orange (#D95D24)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#D95D24", metallic=0.25, roughness=0.35)
    mats['orange'] = mat_orange

    # 2. Dark Graphite Frame (#1A1A1A)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#1A1A1A", metallic=0.8, roughness=0.25)
    mats['graphite'] = mat_graphite

    # 3. Hazard Stripes (#FFB700 / #1A1A1A)
    mats['hazard'] = create_hazard_stripe_material()

    # 4. Crystal Dome Glass
    mats['dome_glass'] = create_crystal_dome_material()

    # 5. Solar Mirror Panels
    mats['solar_mirror'] = create_solar_mirror_material()

    # 6. Cyan Emissive Fluid (#00E5FF, Strength 5.0)
    mats['cyan_fluid'] = create_emissive_fluid_material("Mat_CyanFluid", "#00E5FF", 5.0)

    # 7. Purple Emissive Crystal (#8A2BE2, Strength 5.0)
    mats['purple_crystal'] = create_emissive_fluid_material("Mat_PurpleCrystal", "#8A2BE2", 5.0)

    # 8. Containment Glass
    mats['containment_glass'] = create_containment_glass_material()

    # 9. Cyan Optics Emissive (#00E5FF, Strength 8.0)
    mats['optics_cyan'] = create_emissive_fluid_material("Mat_CyanOptics", "#00E5FF", 8.0)

    # 10. Chrome Steel (#C0C8D0)
    mat_chrome = bpy.data.materials.new(name="Mat_ChromeSteel")
    mat_chrome.use_nodes = True
    nodes = mat_chrome.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#C0C8D0"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.95)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.12)
    mats['chrome'] = mat_chrome

    # 11. Rocky Terrain (#3A3226)
    mat_rock = bpy.data.materials.new(name="Mat_RockyTerrain")
    mat_rock.use_nodes = True
    nodes = mat_rock.node_tree.nodes
    links = mat_rock.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#3A3226", metallic=0.05, roughness=0.85)
    mats['rock'] = mat_rock

    # 12. Light Gray Panels (#B0B5BA)
    mat_panel = bpy.data.materials.new(name="Mat_LightPanel")
    mat_panel.use_nodes = True
    nodes = mat_panel.node_tree.nodes
    links = mat_panel.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, base_color_hex="#B0B5BA", metallic=0.3, roughness=0.45)
    mats['panel'] = mat_panel

    # 13. Green Interior Glow (Hydroponics) (#44FF44, subtle)
    mats['hydro_green'] = create_emissive_fluid_material("Mat_HydroGreen", "#44FF44", 3.0)

    # 14. Digital Screen Emissive (#00CCFF)
    mats['screen'] = create_emissive_fluid_material("Mat_DigitalScreen", "#00CCFF", 6.0)

    return mats


# =============================================================
# MODELING FUNCTIONS
# =============================================================

def build_octagonal_core(mats, col):
    """1. Núcleo Central Octogonal – Orange industrial bunker."""
    print("Building Octagonal Core Bunker...")

    # Main octagonal body (radius ~5.5m, height 4.5m)
    core = create_cylinder("OctCore_Main", (0, 0, 2.8), radius=5.5, depth=4.5, vertices=8, mat=mats['orange'], collection=col)
    apply_bevel_and_weighted_normals(core, width=0.05, segments=3)

    # Upper deck rim plate
    rim = create_cylinder("OctCore_UpperRim", (0, 0, 5.15), radius=5.7, depth=0.35, vertices=8, mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(rim, width=0.04, segments=3)

    # Lower skirt taper
    skirt = create_cone("OctCore_Skirt", (0, 0, 0.4), radius1=4.6, radius2=5.5, depth=1.2, vertices=8, mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(skirt, width=0.04, segments=3)

    # Foundation slab
    slab = create_cylinder("OctCore_Foundation", (0, 0, -0.15), radius=6.0, depth=0.3, vertices=8, mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(slab, width=0.04, segments=3)

    # 8 corner structural columns on the octagonal vertices
    for i in range(8):
        angle = i * (math.pi / 4.0) + (math.pi / 8.0)
        px = 5.4 * math.cos(angle)
        py = 5.4 * math.sin(angle)
        pillar = create_box(f"Core_Pillar_{i+1}", (px, py, 2.8), (0.5, 0.5, 4.8), rotation=(0, 0, angle), mat=mats['graphite'], collection=col)
        apply_bevel_and_weighted_normals(pillar, width=0.03, segments=3)

    # 8 side armor inset panels
    for i in range(8):
        angle = i * (math.pi / 4.0)
        px = 5.2 * math.cos(angle)
        py = 5.2 * math.sin(angle)
        panel = create_box(f"Wall_Panel_{i+1}", (px, py, 2.8), (3.6, 0.25, 3.2), rotation=(0, 0, angle + math.pi/2), mat=mats['orange'], collection=col)
        apply_bevel_and_weighted_normals(panel, width=0.03, segments=3)

        # Vent louvers on alternating sides
        if i % 2 == 0:
            for v in range(3):
                vz = 2.0 + v * 0.8
                vent = create_box(f"Vent_{i+1}_{v}", (px * 0.97, py * 0.97, vz), (2.2, 0.3, 0.12),
                    rotation=(math.radians(12), 0, angle + math.pi/2), mat=mats['graphite'], collection=col)

    # Interior floor deck visible through dome later
    floor_deck = create_cylinder("Core_FloorDeck", (0, 0, 4.95), radius=4.8, depth=0.08, vertices=8, mat=mats['panel'], collection=col)


def build_crystal_dome_and_mirrors(mats, col):
    """2. Domo de Cristal con Corona Radial de 8 Paneles Espejos/Solares (Flor de Espejos)."""
    print("Building Crystal Dome and Mirror Petal Crown...")

    # Crystal dome hemisphere (truncated sphere)
    dome = create_sphere("CrystalDome", (0, 0, 6.2), radius=3.8, mat=mats['dome_glass'], collection=col)
    dome.scale = (1.0, 1.0, 0.65)  # Flatten slightly for dome shape

    # Dome structural ring at base
    dome_ring = create_cylinder("Dome_BaseRing", (0, 0, 5.35), radius=4.0, depth=0.25, vertices=32, mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(dome_ring, width=0.03, segments=3)

    # Interior golden core mechanism
    core_mech = create_cylinder("Dome_CoreMech", (0, 0, 6.0), radius=0.6, depth=1.2, vertices=16, mat=mats['chrome'], collection=col)

    # Hydroponics green glow inside dome
    hydro_core = create_cylinder("Hydro_Interior", (0, 0, 5.8), radius=2.5, depth=1.5, vertices=8, mat=mats['hydro_green'], collection=col)

    # 8 Solar/Mirror Petals arranged radially (Flor de Espejos)
    for i in range(8):
        angle = i * (math.pi / 4.0)
        # Panel pivots from dome rim, tilts outward at ~50°
        px = 5.8 * math.cos(angle)
        py = 5.8 * math.sin(angle)
        pz = 6.0

        # Each petal: trapezoidal mirror panel (approximated as box)
        # Tilted outward from center
        radial_tilt = math.radians(55)  # Tilt outward

        # Panel frame
        frame = create_box(f"MirrorPetal_Frame_{i+1}", (px, py, pz),
            (3.2, 0.12, 2.2),
            rotation=(radial_tilt * math.cos(angle + math.pi/2),
                     radial_tilt * math.sin(angle + math.pi/2),
                     angle + math.pi/2),
            mat=mats['graphite'], collection=col)
        apply_bevel_and_weighted_normals(frame, width=0.02, segments=3)

        # Mirror surface (slightly inset)
        mirror = create_box(f"MirrorPetal_Surface_{i+1}", (px * 1.02, py * 1.02, pz + 0.05),
            (2.8, 0.06, 1.9),
            rotation=(radial_tilt * math.cos(angle + math.pi/2),
                     radial_tilt * math.sin(angle + math.pi/2),
                     angle + math.pi/2),
            mat=mats['solar_mirror'], collection=col)

        # Hinge/arm connecting petal to dome ring
        arm_x = 4.2 * math.cos(angle)
        arm_y = 4.2 * math.sin(angle)
        arm = create_box(f"MirrorPetal_Arm_{i+1}", (arm_x, arm_y, 5.6),
            (0.2, 0.2, 1.5), rotation=(0, 0, angle), mat=mats['graphite'], collection=col)


def build_entrance_vault(mats, col):
    """3. Entrada Vault Frontal con Marco Hazard."""
    print("Building Vault Entrance with Hazard Frame...")

    # Entrance tunnel extending from front face (Y+ direction)
    tunnel = create_box("Entrance_Tunnel", (0, 6.5, 2.0), (3.0, 2.5, 3.2), mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(tunnel, width=0.04, segments=3)

    # Orange casing around tunnel
    tunnel_casing = create_box("Entrance_Casing", (0, 6.5, 2.0), (3.4, 2.7, 3.5), mat=mats['orange'], collection=col)
    apply_bevel_and_weighted_normals(tunnel_casing, width=0.04, segments=3)

    # Hazard stripe frame around the door opening
    # Top hazard bar
    haz_top = create_box("Entrance_HazardTop", (0, 7.85, 3.45), (3.2, 0.2, 0.4), mat=mats['hazard'], collection=col)
    # Left hazard bar
    haz_left = create_box("Entrance_HazardLeft", (-1.45, 7.85, 2.0), (0.4, 0.2, 3.0), mat=mats['hazard'], collection=col)
    # Right hazard bar
    haz_right = create_box("Entrance_HazardRight", (1.45, 7.85, 2.0), (0.4, 0.2, 3.0), mat=mats['hazard'], collection=col)
    # Bottom hazard sill
    haz_bottom = create_box("Entrance_HazardBottom", (0, 7.85, 0.35), (3.2, 0.2, 0.35), mat=mats['hazard'], collection=col)

    # Airlock door (recessed dark)
    door = create_box("Entrance_AirlockDoor", (0, 7.9, 2.0), (2.2, 0.08, 2.6), mat=mats['graphite'], collection=col)

    # Door arch header
    arch = create_cylinder("Entrance_Arch", (0, 7.85, 3.5), radius=1.3, depth=0.2, vertices=16,
        rotation=(math.radians(90), 0, 0), mat=mats['orange'], collection=col)

    # Side light strips (cyan)
    for sx in [-1.6, 1.6]:
        light_strip = create_box(f"Entrance_Light_{'L' if sx < 0 else 'R'}", (sx, 7.85, 2.0),
            (0.08, 0.08, 2.4), mat=mats['optics_cyan'], collection=col)

    # Front approach ramp
    ramp = create_box("Entrance_Ramp", (0, 8.5, 0.15), (2.8, 1.5, 0.3), rotation=(math.radians(-5), 0, 0), mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(ramp, width=0.03, segments=3)


def build_rear_containment_module(mats, col):
    """4. Módulo Posterior con 2 Tanques de Contención Cian."""
    print("Building Rear Containment Module with 2 Tanks...")

    # Rear module body (box extending from back face)
    rear_body = create_box("Rear_Module_Body", (0, -6.5, 2.5), (5.0, 3.5, 4.0), mat=mats['orange'], collection=col)
    apply_bevel_and_weighted_normals(rear_body, width=0.04, segments=3)

    # Rear module armor cladding
    rear_clad = create_box("Rear_Module_Clad", (0, -6.5, 2.5), (5.3, 3.7, 4.2), mat=mats['graphite'], collection=col)
    apply_bevel_and_weighted_normals(rear_clad, width=0.04, segments=3)

    # 2 Vertical Containment Tanks
    for idx, tx in enumerate([-1.5, 1.5]):
        tank_name = f"ContainmentTank_{idx+1}"

        # Outer glass cylinder
        glass_cyl = create_cylinder(f"{tank_name}_Glass", (tx, -7.5, 3.0), radius=0.7, depth=3.5, vertices=24,
            mat=mats['containment_glass'], collection=col)
        apply_bevel_and_weighted_normals(glass_cyl, width=0.02, segments=3)

        # Inner fluid column (cyan emissive)
        fluid = create_cylinder(f"{tank_name}_CyanFluid", (tx, -7.5, 2.8), radius=0.55, depth=2.5, vertices=16,
            mat=mats['cyan_fluid'], collection=col)

        # Purple crystal shards inside tank
        for ci in range(3):
            cz = 2.0 + ci * 0.8
            c_angle = ci * math.radians(120)
            cx_off = 0.15 * math.cos(c_angle)
            cy_off = 0.15 * math.sin(c_angle)
            shard = create_cone(f"{tank_name}_Crystal_{ci+1}",
                (tx + cx_off, -7.5 + cy_off, cz),
                radius1=0.06, radius2=0.0, depth=0.5, vertices=6,
                rotation=(math.radians(15 * ci), math.radians(10), c_angle),
                mat=mats['purple_crystal'], collection=col)

        # Tank cap (top)
        cap_top = create_cylinder(f"{tank_name}_CapTop", (tx, -7.5, 4.85), radius=0.8, depth=0.2, vertices=24,
            mat=mats['graphite'], collection=col)
        apply_bevel_and_weighted_normals(cap_top, width=0.02, segments=3)

        # Tank base ring
        cap_bot = create_cylinder(f"{tank_name}_CapBot", (tx, -7.5, 1.25), radius=0.8, depth=0.2, vertices=24,
            mat=mats['graphite'], collection=col)
        apply_bevel_and_weighted_normals(cap_bot, width=0.02, segments=3)

        # Pipe connections (small tubes from tank to module)
        pipe = create_cylinder(f"{tank_name}_Pipe", (tx, -6.2, 2.8), radius=0.1, depth=2.2, vertices=12,
            rotation=(math.radians(90), 0, 0), mat=mats['chrome'], collection=col)

    # Radiator grille on rear module back face
    for gy in range(5):
        gz = 1.5 + gy * 0.6
        grille = create_box(f"Rear_Grille_{gy+1}", (0, -8.35, gz), (4.0, 0.08, 0.15), mat=mats['graphite'], collection=col)

    # Digital terminal screen
    screen = create_box("Rear_DigitalTerminal", (0, -8.35, 3.8), (1.2, 0.06, 0.8), mat=mats['screen'], collection=col)

    # Terminal housing frame
    screen_frame = create_box("Rear_TerminalFrame", (0, -8.38, 3.8), (1.4, 0.08, 1.0), mat=mats['graphite'], collection=col)


def build_exoskeleton_trusses(mats, col):
    """5. Exoesqueleto de Cerchas en A (A-Frame Trusses) fixing base to ground."""
    print("Building A-Frame Exoskeleton Trusses...")

    # 8 A-frame truss structures around the octagonal base
    for i in range(8):
        angle = i * (math.pi / 4.0) + (math.pi / 8.0)  # On octagonal vertices

        # Ground foot position (wider than bunker)
        foot_r = 8.5
        fx = foot_r * math.cos(angle)
        fy = foot_r * math.sin(angle)

        # Top anchor on bunker wall
        top_r = 5.4
        tx_pos = top_r * math.cos(angle)
        ty_pos = top_r * math.sin(angle)
        tz = 4.5

        # A-Frame consists of 2 diagonal legs meeting at top

        # Left leg of A
        leg_l_foot = Vector((fx - 0.8 * math.sin(angle), fy + 0.8 * math.cos(angle), 0.0))
        leg_l_top = Vector((tx_pos, ty_pos, tz))
        leg_l_dir = leg_l_top - leg_l_foot
        leg_l_len = leg_l_dir.length
        leg_l_mid = (leg_l_foot + leg_l_top) / 2
        leg_l_rot = leg_l_dir.to_track_quat('Z', 'Y').to_euler()

        truss_l = create_box(f"ATruss_{i+1}_LegL", leg_l_mid, (0.25, 0.25, leg_l_len),
            rotation=leg_l_rot, mat=mats['orange'], collection=col)
        apply_bevel_and_weighted_normals(truss_l, width=0.02, segments=3)

        # Right leg of A
        leg_r_foot = Vector((fx + 0.8 * math.sin(angle), fy - 0.8 * math.cos(angle), 0.0))
        leg_r_top = Vector((tx_pos, ty_pos, tz))
        leg_r_dir = leg_r_top - leg_r_foot
        leg_r_len = leg_r_dir.length
        leg_r_mid = (leg_r_foot + leg_r_top) / 2
        leg_r_rot = leg_r_dir.to_track_quat('Z', 'Y').to_euler()

        truss_r = create_box(f"ATruss_{i+1}_LegR", leg_r_mid, (0.25, 0.25, leg_r_len),
            rotation=leg_r_rot, mat=mats['orange'], collection=col)
        apply_bevel_and_weighted_normals(truss_r, width=0.02, segments=3)

        # Cross brace (horizontal bar at mid-height)
        mid_z = tz * 0.4
        cross_l = Vector((fx - 0.4 * math.sin(angle), fy + 0.4 * math.cos(angle), mid_z))
        cross_r = Vector((fx + 0.4 * math.sin(angle), fy - 0.4 * math.cos(angle), mid_z))
        cross_dir = cross_r - cross_l
        cross_len = cross_dir.length
        cross_mid = (cross_l + cross_r) / 2
        cross_rot = cross_dir.to_track_quat('Z', 'Y').to_euler()

        crossbar = create_box(f"ATruss_{i+1}_Cross", cross_mid, (0.15, 0.15, cross_len),
            rotation=cross_rot, mat=mats['graphite'], collection=col)
        apply_bevel_and_weighted_normals(crossbar, width=0.015, segments=3)

        # Footpad
        footpad = create_box(f"ATruss_{i+1}_Foot", (fx, fy, 0.1), (1.6, 1.0, 0.2),
            rotation=(0, 0, angle), mat=mats['graphite'], collection=col)
        apply_bevel_and_weighted_normals(footpad, width=0.03, segments=3)


def build_alien_crystals(mats, col):
    """6. Racimos de Cristales Hexagonales Cian emergiendo del terreno rocoso."""
    print("Building Alien Crystal Clusters...")

    # Crystal cluster positions around the base
    cluster_positions = [
        (-8.5, 3.5, 0.0),
        (8.5, 3.5, 0.0),
        (-7.0, -5.5, 0.0),
        (7.0, -5.5, 0.0),
        (-4.0, 9.0, 0.0),
        (4.0, 9.0, 0.0),
    ]

    for ci, (cx, cy, cz) in enumerate(cluster_positions):
        # Rocky base mound
        rock = create_cone(f"CrystalRock_{ci+1}", (cx, cy, cz + 0.3), radius1=1.4, radius2=0.8, depth=0.6,
            vertices=8, mat=mats['rock'], collection=col)
        apply_bevel_and_weighted_normals(rock, width=0.03, segments=3)

        # 3-5 hexagonal crystal shards per cluster
        num_crystals = 3 + (ci % 3)
        for j in range(num_crystals):
            c_angle = j * (2 * math.pi / num_crystals) + ci * 0.5
            c_rad = 0.3 + j * 0.15
            c_x = cx + c_rad * math.cos(c_angle)
            c_y = cy + c_rad * math.sin(c_angle)
            c_height = 1.0 + j * 0.5 + (ci % 2) * 0.4
            c_radius = 0.12 + j * 0.04
            c_tilt_x = math.radians(8 * (j - 1))
            c_tilt_y = math.radians(6 * (j - 2))

            crystal = create_cone(f"Crystal_{ci+1}_{j+1}",
                (c_x, c_y, cz + c_height * 0.5 + 0.3),
                radius1=c_radius, radius2=0.0, depth=c_height,
                vertices=6,
                rotation=(c_tilt_x, c_tilt_y, c_angle),
                mat=mats['cyan_fluid'] if j % 2 == 0 else mats['purple_crystal'],
                collection=col)


def build_terrain_platform(mats, col):
    """7. Rocky terrain platform base."""
    print("Building Rocky Terrain Platform...")

    # Large flat rocky terrain disc
    terrain = create_cylinder("Terrain_Base", (0, 0, -0.3), radius=14.0, depth=0.4, vertices=32, mat=mats['rock'], collection=col)
    apply_bevel_and_weighted_normals(terrain, width=0.05, segments=3)

    # Secondary terrain ring (slightly irregular)
    terrain2 = create_cylinder("Terrain_Outer", (0, 0, -0.45), radius=16.0, depth=0.3, vertices=24, mat=mats['rock'], collection=col)

    # Some rocky outcrops
    for i in range(6):
        angle = i * (math.pi / 3.0) + math.radians(15)
        rx = 12.0 * math.cos(angle)
        ry = 12.0 * math.sin(angle)
        rock_out = create_cone(f"RockOutcrop_{i+1}", (rx, ry, 0.0), radius1=0.8, radius2=0.3, depth=0.7,
            vertices=6, rotation=(math.radians(10*i), math.radians(5), angle), mat=mats['rock'], collection=col)


def build_additional_details(mats, col):
    """8. Additional industrial details: pipes, conduits, antenna, lights."""
    print("Building Additional Details...")

    # Roof-mounted comm antenna
    antenna_base = create_cylinder("Antenna_Base", (0, 0, 7.5), radius=0.3, depth=0.3, vertices=8, mat=mats['graphite'], collection=col)
    antenna_mast = create_cylinder("Antenna_Mast", (0, 0, 9.0), radius=0.08, depth=3.0, vertices=8, mat=mats['chrome'], collection=col)
    antenna_dish = create_cone("Antenna_Dish", (0, 0, 10.6), radius1=0.6, radius2=0.0, depth=0.4, vertices=16,
        rotation=(0, 0, 0), mat=mats['chrome'], collection=col)
    antenna_light = create_sphere("Antenna_Light", (0, 0, 10.9), radius=0.1, mat=mats['optics_cyan'], collection=col)

    # Exterior conduit pipes running along the bunker sides
    for i in range(4):
        angle = i * (math.pi / 2.0) + math.radians(22.5)
        px = 5.6 * math.cos(angle)
        py = 5.6 * math.sin(angle)
        pipe = create_cylinder(f"ExtPipe_{i+1}", (px, py, 2.5), radius=0.1, depth=4.0, vertices=12,
            mat=mats['chrome'], collection=col)
        # Pipe brackets
        for b in range(3):
            bz = 1.5 + b * 1.2
            bracket = create_box(f"PipeBracket_{i+1}_{b}", (px * 1.02, py * 1.02, bz),
                (0.3, 0.3, 0.15), rotation=(0, 0, angle), mat=mats['graphite'], collection=col)

    # Side-mounted floodlights (4 units, cyan)
    for i in range(4):
        angle = i * (math.pi / 2.0)
        lx = 6.0 * math.cos(angle)
        ly = 6.0 * math.sin(angle)
        light_housing = create_box(f"Floodlight_{i+1}", (lx, ly, 4.5), (0.5, 0.5, 0.4),
            rotation=(0, 0, angle), mat=mats['graphite'], collection=col)
        light_lens = create_cylinder(f"FloodlightLens_{i+1}", (lx * 1.05, ly * 1.05, 4.5),
            radius=0.18, depth=0.1, vertices=16,
            rotation=(0, math.radians(90), angle), mat=mats['optics_cyan'], collection=col)

    # Control panel / interface windows on front face
    for wi in range(3):
        wx = -1.2 + wi * 1.2
        window = create_box(f"FrontWindow_{wi+1}", (wx, 5.55, 3.2), (0.8, 0.08, 0.6), mat=mats['screen'], collection=col)
        window_frame = create_box(f"FrontWindowFrame_{wi+1}", (wx, 5.58, 3.2), (0.9, 0.06, 0.7), mat=mats['graphite'], collection=col)

    # Pressure relief vents (hazard striped) on 2 sides
    for sx in [-5.6, 5.6]:
        vent = create_box(f"PressureVent_{'L' if sx < 0 else 'R'}", (sx, 0, 4.2), (0.15, 1.2, 0.6),
            mat=mats['hazard'], collection=col)


# =============================================================
# LIGHTING, CAMERA, RENDER
# =============================================================

def setup_lighting(col):
    """Studio lighting: key, fill, rim, ground bounce."""
    print("Setting up Studio Lighting...")

    # 1. Sun Key Light
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 4.0
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.rotation_euler = (math.radians(50), math.radians(20), math.radians(-30))
    col.objects.link(key_obj)

    # 2. Cyan Fill Point Light
    fill_data = bpy.data.lights.new(name="Fill_Cyan", type='POINT')
    fill_data.energy = 1500.0
    fill_data.color = (0.0, 0.8, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cyan", fill_data)
    fill_obj.location = (-18.0, 15.0, 12.0)
    col.objects.link(fill_obj)

    # 3. Rim Light (back highlight)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='POINT')
    rim_data.energy = 2500.0
    rim_data.color = (0.85, 0.9, 1.0)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (0.0, 22.0, 18.0)
    col.objects.link(rim_obj)

    # 4. Ground Bounce
    ground_data = bpy.data.lights.new(name="Ground_Bounce", type='POINT')
    ground_data.energy = 600.0
    ground_data.color = (0.3, 0.6, 0.5)
    ground_obj = bpy.data.objects.new("Ground_Bounce", ground_data)
    ground_obj.location = (0.0, 0.0, 0.5)
    col.objects.link(ground_obj)


def setup_camera(col):
    """3/4 Isometric camera at (18.0, -22.0, 14.0) pointing at (0, 0, 1.0)."""
    print("Setting up Camera...")

    cam_data = bpy.data.cameras.new(name="Camera_Iso")
    cam_obj = bpy.data.objects.new("Camera_Iso", cam_data)
    cam_obj.location = Vector((18.0, -22.0, 14.0))

    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    cam_data.lens = 45
    col.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    return cam_obj


def configure_render():
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    cycles = scene.cycles
    cycles.samples = 128
    cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'


# =============================================================
# MAIN
# =============================================================

def main():
    print("=== Starting Asset 20: Sci-Fi Terrestrial Station Life Support & Hydroponics ===")

    col = clean_scene()
    mats = create_materials()

    # Build all components
    build_octagonal_core(mats, col)
    build_crystal_dome_and_mirrors(mats, col)
    build_entrance_vault(mats, col)
    build_rear_containment_module(mats, col)
    build_exoskeleton_trusses(mats, col)
    build_alien_crystals(mats, col)
    build_terrain_platform(mats, col)
    build_additional_details(mats, col)

    setup_lighting(col)
    setup_camera(col)
    configure_render()

    # Output paths
    preview_path = r"E:\naves mmo\blender\scifi_terrestrial_station_lifesupport_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_terrestrial_station_lifesupport.glb"

    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

    # 1. Render Preview PNG
    bpy.context.scene.render.filepath = preview_path
    print(f"Rendering studio preview to: {preview_path}")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    # 2. Export GLB
    print(f"Exporting GLB to: {glb_path}")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_apply=True
    )
    print("GLB export complete!")

    print("=== Asset 20 successfully created and exported! ===")


if __name__ == '__main__':
    main()
