import bpy
import math
import os
import mathutils

# ============================================================
# ASSET 12: ORBITAL OUTPOST OF COMBAT (ORBITAL OUTPOST REFERENCE)
# - Central octagonal core with armor plaques, emissive windows
#   and graphite reinforcement rings
# - 4 cardinal cross arms (octagonal section) + nav lights
# - 8 gatling combat turrets (2 per arm, 360 deg gimbal)
# - Drone launch bays (recessed, sliding doors, launch racks)
# - 4 solar panel wings in X arrangement
# ============================================================

def hex_to_rgba(hex_str, alpha=1.0):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    def to_linear(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (to_linear(r), to_linear(g), to_linear(b), alpha)

def add_industrial_micro_noise(mat, bsdf, edge_wear=True, wear_color=None):
    """Industrial PBR micro-noise on roughness + edge wear via Pointiness."""
    nt = mat.node_tree
    nodes = nt.nodes
    links = nt.links

    tex_coord = nodes.new("ShaderNodeTexCoord")
    mapping = nodes.new("ShaderNodeMapping")
    mapping.inputs["Scale"].default_value = (7.0, 7.0, 7.0)

    noise = nodes.new("ShaderNodeTexNoise")
    noise.inputs["Scale"].default_value = 14.0
    noise.inputs["Detail"].default_value = 8.0
    noise.inputs["Roughness"].default_value = 0.62

    noise2 = nodes.new("ShaderNodeTexNoise")
    noise2.inputs["Scale"].default_value = 90.0
    noise2.inputs["Detail"].default_value = 6.0

    ramp = nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].position = 0.30
    ramp.color_ramp.elements[0].color = (0.30, 0.30, 0.30, 1.0)
    ramp.color_ramp.elements[1].position = 0.75
    ramp.color_ramp.elements[1].color = (0.70, 0.70, 0.70, 1.0)

    mix_rough = nodes.new("ShaderNodeMix")
    mix_rough.data_type = 'FLOAT'
    mix_rough.inputs["Factor"].default_value = 0.35

    links.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])
    links.new(mapping.outputs["Vector"], noise.inputs["Vector"])
    links.new(mapping.outputs["Vector"], noise2.inputs["Vector"])
    links.new(noise.outputs["Fac"], ramp.inputs["Fac"])
    mix_fine = nodes.new("ShaderNodeMath")
    mix_fine.operation = 'MULTIPLY'
    mix_fine.inputs[1].default_value = 0.22
    links.new(noise2.outputs["Fac"], mix_fine.inputs[0])
    adder = nodes.new("ShaderNodeMath")
    adder.operation = 'ADD'
    links.new(ramp.outputs["Color"], adder.inputs[0])
    links.new(mix_fine.outputs["Value"], adder.inputs[1])
    links.new(adder.outputs["Value"], mix_rough.inputs[2])  # A
    base_rough = bsdf.inputs["Roughness"].default_value
    mult = nodes.new("ShaderNodeMath")
    mult.operation = 'MULTIPLY'
    mult.inputs[1].default_value = base_rough * 1.8
    links.new(mix_rough.outputs[0], mult.inputs[0])
    links.new(mult.outputs["Value"], bsdf.inputs["Roughness"])

    if edge_wear and wear_color is not None:
        geo = nodes.new("ShaderNodeNewGeometry")
        wear_ramp = nodes.new("ShaderNodeValToRGB")
        wear_ramp.color_ramp.elements[0].position = 0.52
        wear_ramp.color_ramp.elements[0].color = (0.0, 0.0, 0.0, 1.0)
        wear_ramp.color_ramp.elements[1].position = 0.62
        wear_ramp.color_ramp.elements[1].color = (1.0, 1.0, 1.0, 1.0)
        wear_mix = nodes.new("ShaderNodeMix")
        wear_mix.data_type = 'RGBA'
        wear_mix.blend_type = 'MIX'
        wear_mix.inputs["Factor"].default_value = 0.0
        links.new(geo.outputs["Pointiness"], wear_ramp.inputs["Fac"])
        links.new(wear_ramp.outputs["Color"], wear_mix.inputs["Factor"])
        if bsdf.inputs["Base Color"].links:
            src = bsdf.inputs["Base Color"].links[0].from_socket
        else:
            rgbn = nodes.new("ShaderNodeRGB")
            rgbn.outputs[0].default_value = bsdf.inputs["Base Color"].default_value
            src = rgbn.outputs[0]
            links.new(src, bsdf.inputs["Base Color"])
        links.new(src, wear_mix.inputs[6])  # A
        wear_rgb = nodes.new("ShaderNodeRGB")
        wear_rgb.outputs[0].default_value = wear_color
        links.new(wear_rgb.outputs[0], wear_mix.inputs[7])  # B
        links.new(wear_mix.outputs[2], bsdf.inputs["Base Color"])

def setup_materials():
    materials = {}

    # 1. Industrial Orange (#E56017)
    m = bpy.data.materials.new("Mat_Orange_Amber")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("E56017")
    b.inputs["Metallic"].default_value = 0.20
    b.inputs["Roughness"].default_value = 0.38
    add_industrial_micro_noise(m, b, edge_wear=True, wear_color=hex_to_rgba("3A3F46"))
    materials["orange"] = m

    # 2. Graphite Chassis (#2B2E34)
    m = bpy.data.materials.new("Mat_Graphite")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("2B2E34")
    b.inputs["Metallic"].default_value = 0.82
    b.inputs["Roughness"].default_value = 0.52
    add_industrial_micro_noise(m, b, edge_wear=True, wear_color=hex_to_rgba("555B63"))
    materials["graphite"] = m

    # 3. Steel Frame / Conduits (#484C54)
    m = bpy.data.materials.new("Mat_Steel")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("484C54")
    b.inputs["Metallic"].default_value = 0.92
    b.inputs["Roughness"].default_value = 0.36
    add_industrial_micro_noise(m, b, edge_wear=True, wear_color=hex_to_rgba("6E757E"))
    materials["steel"] = m

    # 4. Solar Panel Marine (#1E2530)
    m = bpy.data.materials.new("Mat_Solar_Marine")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("1E2530")
    b.inputs["Metallic"].default_value = 0.45
    b.inputs["Roughness"].default_value = 0.25
    add_industrial_micro_noise(m, b, edge_wear=False)
    materials["solar"] = m

    # 5. Hazard Stripes (#F5A623 / Black), procedural 45 deg
    m = bpy.data.materials.new("Mat_Hazard")
    m.use_nodes = True
    nodes_h = m.node_tree.nodes
    links_h = m.node_tree.links
    b = nodes_h.get("Principled BSDF")
    tex_coord = nodes_h.new("ShaderNodeTexCoord")
    mapping = nodes_h.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value[2] = math.radians(45.0)
    mapping.inputs["Scale"].default_value[0] = 9.0
    wave = nodes_h.new("ShaderNodeTexWave")
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if "Distortion" in wave.inputs:
        wave.inputs["Distortion"].default_value = 0.0
    cr = nodes_h.new("ShaderNodeValToRGB")
    cr.color_ramp.interpolation = 'CONSTANT'
    cr.color_ramp.elements[0].position = 0.5
    cr.color_ramp.elements[0].color = hex_to_rgba("17181A")
    cr.color_ramp.elements[1].position = 0.5
    cr.color_ramp.elements[1].color = hex_to_rgba("F5A623")
    links_h.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])
    links_h.new(mapping.outputs["Vector"], wave.inputs["Vector"])
    links_h.new(wave.outputs["Color"], cr.inputs["Factor"])
    links_h.new(cr.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.42
    materials["hazard"] = m

    # 6. Window Emissive Warm Yellow
    m = bpy.data.materials.new("Mat_Window_Emissive")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    em = hex_to_rgba("FFD24A")
    b.inputs["Base Color"].default_value = hex_to_rgba("2A2410")
    b.inputs["Roughness"].default_value = 0.15
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = em
    if "Emission Strength" in b.inputs:
        b.inputs["Emission Strength"].default_value = 5.5
    materials["window"] = m

    # 7. Gunmetal Barrels
    m = bpy.data.materials.new("Mat_Gunmetal")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("31353C")
    b.inputs["Metallic"].default_value = 0.95
    b.inputs["Roughness"].default_value = 0.30
    add_industrial_micro_noise(m, b, edge_wear=True, wear_color=hex_to_rgba("5A6169"))
    materials["gunmetal"] = m

    # 8. Nav Light Red Emissive
    m = bpy.data.materials.new("Mat_Nav_Red")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    em = hex_to_rgba("FF3226")
    b.inputs["Base Color"].default_value = hex_to_rgba("250604")
    b.inputs["Roughness"].default_value = 0.10
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = em
    if "Emission Strength" in b.inputs:
        b.inputs["Emission Strength"].default_value = 9.0
    materials["nav_red"] = m

    # 9. Nav Light Green Emissive
    m = bpy.data.materials.new("Mat_Nav_Green")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    em = hex_to_rgba("2CFF64")
    b.inputs["Base Color"].default_value = hex_to_rgba("04250D")
    b.inputs["Roughness"].default_value = 0.10
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = em
    if "Emission Strength" in b.inputs:
        b.inputs["Emission Strength"].default_value = 9.0
    materials["nav_green"] = m

    return materials

def assign_material(obj, mat):
    if len(obj.data.materials) == 0:
        obj.data.materials.append(mat)
    else:
        obj.data.materials[0] = mat

def apply_bevel_and_normals(obj, width=0.04, segments=3):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(30.0)
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def add_smooth(obj):
    for poly in obj.data.polygons:
        poly.use_smooth = True

def new_box(name, loc, scale, mat, bevel=0.04, seg=3, rot=(0, 0, 0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc, rotation=rot)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    bpy.ops.object.transform_apply(scale=True)
    add_smooth(o)
    assign_material(o, mat)
    apply_bevel_and_normals(o, width=bevel, segments=seg)
    return o

def new_cyl(name, loc, radius, depth, mat, verts=32, rot=(0, 0, 0), bevel=0.02, seg=2):
    bpy.ops.mesh.primitive_cylinder_add(radius=radius, depth=depth, vertices=verts, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.rotation_euler = rot
    add_smooth(o)
    assign_material(o, mat)
    apply_bevel_and_normals(o, width=bevel, segments=seg)
    return o

# ----------------------------------------------------
# COMPONENTS
# ----------------------------------------------------

def create_gatling_turret(name, loc, mats, facing_angle_z=0.0, scale=1.0):
    """Combat turret on 360 gimbal: base, gimbal ring, rotating box platform,
    housing and gatling multi-cannon (6 barrels around a core)."""
    s = scale
    # Fixed pedestal
    new_cyl(f"{name}_Pedestal", (loc[0], loc[1], loc[2]), 0.50 * s, 0.30 * s, mats["graphite"],
            verts=24, rot=(0, 0, 0), bevel=0.02, seg=2)
    # 360 gimbal ring (rotating mount)
    new_cyl(f"{name}_Gimbal", (loc[0], loc[1], loc[2] + 0.20 * s), 0.42 * s, 0.16 * s, mats["steel"],
            verts=32, rot=(0, 0, 0), bevel=0.015, seg=2)
    # Hazard ring on gimbal
    new_cyl(f"{name}_HazardRing", (loc[0], loc[1], loc[2] + 0.30 * s), 0.46 * s, 0.08 * s, mats["hazard"],
            verts=32, rot=(0, 0, 0), bevel=0.012, seg=2)
    # Rotating box platform
    zh = loc[2] + 0.48 * s
    new_box(f"{name}_Platform", (loc[0], loc[1], zh), (1.10 * s, 1.30 * s, 0.24 * s), mats["orange"],
            bevel=0.04 * s, seg=3, rot=(0, 0, facing_angle_z))
    # Turret housing
    fz = zh + 0.36 * s
    new_box(f"{name}_Housing", (loc[0], loc[1], fz), (0.95 * s, 1.25 * s, 0.48 * s), mats["orange"],
            bevel=0.05 * s, seg=3, rot=(0, 0, facing_angle_z))
    # Mantlet front plate
    fwd = mathutils.Vector((math.cos(facing_angle_z), math.sin(facing_angle_z), 0.0))
    fy = (loc[0] + fwd.x * 0.70 * s, loc[1] + fwd.y * 0.70 * s, fz)
    new_box(f"{name}_Mantlet", fy, (0.80 * s, 0.32 * s, 0.42 * s), mats["graphite"],
            bevel=0.03 * s, seg=2, rot=(0, 0, facing_angle_z))
    # Gatling multi-cannon: core + 6 barrels in circle
    bz = fz
    core_len = 1.9 * s
    cx = loc[0] + fwd.x * (0.85 * s + core_len / 2.0)
    cy = loc[1] + fwd.y * (0.85 * s + core_len / 2.0)
    # Core shaft
    new_cyl(f"{name}_CoreShaft", (cx, cy, bz), 0.14 * s, core_len, mats["gunmetal"],
            verts=16, rot=(0, math.pi / 2, 0), bevel=0.01, seg=1)
    # Rotate barrel cluster: use a parent group trick - place each barrel
    # using rotated offsets in the facing plane.
    perp = mathutils.Vector((-fwd.y, fwd.x, 0.0))
    for i in range(6):
        a = i * math.pi / 3.0
        off_r = 0.17 * s
        ox = math.cos(a) * fwd.x * off_r + math.sin(a) * perp.x * off_r
        oy = math.cos(a) * fwd.y * off_r + math.sin(a) * perp.y * off_r
        new_cyl(f"{name}_GatBarrel_{i}", (cx + ox, cy + oy, bz), 0.055 * s, core_len * 1.04,
                mats["gunmetal"], verts=10, rot=(0, math.pi / 2, 0), bevel=0.008, seg=1)
    # Muzzle ring
    mx = cx + fwd.x * (core_len / 2.0 + 0.06 * s)
    my = cy + fwd.y * (core_len / 2.0 + 0.06 * s)
    new_cyl(f"{name}_MuzzleRing", (mx, my, bz), 0.28 * s, 0.16 * s, mats["steel"],
            verts=20, rot=(math.pi / 2, 0, 0), bevel=0.012, seg=2)
    # Ammo drum on rear
    rx = loc[0] - fwd.x * 0.62 * s
    ry = loc[1] - fwd.y * 0.62 * s
    new_cyl(f"{name}_AmmoDrum", (rx, ry, fz), 0.24 * s, 0.34 * s, mats["graphite"],
            verts=20, rot=(0, math.pi / 2, 0), bevel=0.02, seg=2)
    # Small sensor on top
    sx = loc[0] + fwd.x * 0.30 * s
    sy = loc[1] + fwd.y * 0.30 * s
    bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=10,
                                         radius=0.13 * s, location=(sx, sy, fz + 0.34 * s))
    dome = bpy.context.active_object
    dome.name = f"{name}_Sensor"
    add_smooth(dome)
    assign_material(dome, mats["graphite"])
    apply_bevel_and_normals(dome, width=0.02, segments=2)

def create_drone_bay(name, loc, mats, length_axis='x', length=2.2, scale=1.0):
    """Recessed drone launch bay on an arm: recessed cavity, sliding doors
    (partially open) and internal launch racks."""
    s = scale
    if length_axis == 'x':
        cavity_s = (length, 1.05 * s, 0.78 * s)
        door_s = (0.55 * s, 0.06 * s, 0.70 * s)
        door_off = 0.42 * s
        rack_s = (length * 0.80, 0.85 * s, 0.06 * s)
        rack_off = 0.30 * s
    else:  # 'y'
        cavity_s = (1.05 * s, length, 0.78 * s)
        door_s = (0.06 * s, 0.55 * s, 0.70 * s)
        door_s = (0.55 * s, 0.06 * s, 0.70 * s)  # doors slide along arm axis
        door_off = 0.42 * s
        rack_s = (0.85 * s, length * 0.80, 0.06 * s)
        rack_off = 0.30 * s
    # Dark recessed cavity
    new_box(f"{name}_Cavity", loc, cavity_s, mats["graphite"], bevel=0.02, seg=2)
    # Internal launch racks (3 slats visible inside)
    for i in range(3):
        zo = (i - 1) * 0.22 * s
        new_box(f"{name}_Rack_{i}", (loc[0], loc[1], loc[2] + zo), rack_s, mats["steel"],
                bevel=0.012, seg=1)
    # Sliding doors, partially open, slightly above cavity surface
    dz = cavity_s[2] / 2.0 + 0.02
    if length_axis == 'x':
        new_box(f"{name}_Door_A", (loc[0] + door_off, loc[1], loc[2] + dz), door_s, mats["orange"],
                bevel=0.02, seg=2)
        new_box(f"{name}_Door_B", (loc[0] - door_off, loc[1], loc[2] + dz), door_s, mats["orange"],
                bevel=0.02, seg=2)
        # Hazard edge strip on each door
        new_box(f"{name}_Hazard_A", (loc[0] + door_off - 0.28 * s, loc[1], loc[2] + dz + 0.035 * s),
                (0.10 * s, 0.07 * s, 0.03 * s), mats["hazard"], bevel=0.008, seg=1)
        new_box(f"{name}_Hazard_B", (loc[0] - door_off + 0.28 * s, loc[1], loc[2] + dz + 0.035 * s),
                (0.10 * s, 0.07 * s, 0.03 * s), mats["hazard"], bevel=0.008, seg=1)
    else:
        new_box(f"{name}_Door_A", (loc[0], loc[1] + door_off, loc[2] + dz), door_s, mats["orange"],
                bevel=0.02, seg=2)
        new_box(f"{name}_Door_B", (loc[0], loc[1] - door_off, loc[2] + dz), door_s, mats["orange"],
                bevel=0.02, seg=2)
        new_box(f"{name}_Hazard_A", (loc[0], loc[1] + door_off - 0.28 * s, loc[2] + dz + 0.035 * s),
                (0.07 * s, 0.10 * s, 0.03 * s), mats["hazard"], bevel=0.012, seg=1)
        new_box(f"{name}_Hazard_B", (loc[0], loc[1] - door_off + 0.28 * s, loc[2] + dz + 0.035 * s),
                (0.07 * s, 0.10 * s, 0.03 * s), mats["hazard"], bevel=0.012, seg=1)

def create_solar_wing(name, loc, mats, angle_z):
    """X-disposition photovoltaic wing: structural frame + marine solar cells."""
    pw, ph = 5.4, 1.9
    # Support boom from arm to wing
    boom_len = 1.4
    boom_dir = mathutils.Vector((math.cos(angle_z), math.sin(angle_z), 0.0))
    boom_loc = (loc[0] + boom_dir.x * boom_len / 2.0, loc[1] + boom_dir.y * boom_len / 2.0, loc[2])
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=boom_loc, rotation=(0, 0, angle_z))
    boom = bpy.context.active_object
    boom.name = f"{name}_Boom"
    boom.scale = (boom_len + 0.4, 0.18, 0.18)
    bpy.ops.object.transform_apply(scale=True)
    add_smooth(boom)
    assign_material(boom, mats["steel"])
    apply_bevel_and_normals(boom, width=0.02, segments=2)
    # Wing center
    wx = loc[0] + boom_dir.x * (boom_len + pw / 2.0)
    wy = loc[1] + boom_dir.y * (boom_len + pw / 2.0)
    # Frame (orange border)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, loc[2]), rotation=(0, 0, angle_z))
    frame = bpy.context.active_object
    frame.name = f"{name}_Frame"
    frame.scale = (pw, ph, 0.10)
    bpy.ops.object.transform_apply(scale=True)
    add_smooth(frame)
    assign_material(frame, mats["orange"])
    apply_bevel_and_normals(frame, width=0.03, segments=2)
    # Solar cell core (marine)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, loc[2]), rotation=(0, 0, angle_z))
    core = bpy.context.active_object
    core.name = f"{name}_Cells"
    core.scale = (pw * 0.94, ph * 0.88, 0.12)
    bpy.ops.object.transform_apply(scale=True)
    add_smooth(core)
    assign_material(core, mats["solar"])
    apply_bevel_and_normals(core, width=0.02, segments=2)
    # Frame ribs across the cells
    n_ribs = 7
    for i in range(n_ribs):
        t = (i / (n_ribs - 1.0) - 0.5) * pw * 0.88
        dx = math.cos(angle_z) * t
        dy = math.sin(angle_z) * t
        bpy.ops.mesh.primitive_cube_add(size=1.0,
                                        location=(wx + dx, wy + dy, loc[2] - 0.06),
                                        rotation=(0, 0, angle_z))
        rib = bpy.context.active_object
        rib.name = f"{name}_Rib_{i}"
        rib.scale = (0.07, ph * 0.86, 0.06)
        bpy.ops.object.transform_apply(scale=True)
        add_smooth(rib)
        assign_material(rib, mats["steel"])
        apply_bevel_and_normals(rib, width=0.01, segments=1)
    # Spine conduit along the wing
    bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=pw * 0.98, vertices=12,
                                        location=(wx, wy, loc[2] + 0.10),
                                        rotation=(0, math.pi / 2, angle_z))
    conduit = bpy.context.active_object
    conduit.name = f"{name}_Conduit"
    add_smooth(conduit)
    assign_material(conduit, mats["steel"])
    apply_bevel_and_normals(conduit, width=0.015, segments=1)

def build_outpost():
    mats = setup_materials()

    # Clean scene of default objects
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)

    # ------------------------------------------------
    # 1. CENTRAL OCTAGONAL CORE (Z axis)
    # ------------------------------------------------
    core_r = 2.1
    core_h = 6.0
    core_z = 0.0
    new_cyl("Core_Octagon", (0, 0, core_z), core_r, core_h, mats["orange"], verts=8,
            rot=(0, 0, math.radians(22.5)), bevel=0.05, seg=3)
    # Inner octagonal shaft (slightly smaller, graphite, protrudes top/bottom)
    new_cyl("Core_Shaft", (0, 0, core_z), 1.15, core_h + 1.2, mats["graphite"], verts=8,
            rot=(0, 0, math.radians(22.5)), bevel=0.03, seg=2)
    # Graphite reinforcement rings (top, middle, bottom)
    for i, rz in enumerate([-2.6, -1.3, 1.3, 2.6]):
        new_cyl(f"Core_ReinforceRing_{i}", (0, 0, rz), core_r + 0.14, 0.30, mats["graphite"],
                verts=8, rot=(0, 0, math.radians(22.5)), bevel=0.03, seg=2)
    # Hazard trim rings above and below the core
    for i, rz in enumerate([-3.15, 3.15]):
        new_cyl(f"Core_HazardRing_{i}", (0, 0, rz), core_r + 0.05, 0.22, mats["hazard"],
                verts=8, rot=(0, 0, math.radians(22.5)), bevel=0.02, seg=2)

    # Armor plaques: 4 vertical orange plaques on alternating octagon faces
    for i in range(4):
        a = math.radians(45 * i + 22.5)
        px, py = (core_r + 0.06) * math.cos(a), (core_r + 0.06) * math.sin(a)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, core_z),
                                        rotation=(math.pi / 2, 0, a))
        plq = bpy.context.active_object
        plq.name = f"Core_ArmorPlaque_{i}"
        plq.scale = (0.12, 3.6, 1.5)
        bpy.ops.object.transform_apply(scale=True)
        add_smooth(plq)
        assign_material(plq, mats["graphite"])
        apply_bevel_and_normals(plq, width=0.03, segments=2)

    # Emissive window strips (4 bands around core, two heights)
    for band, wz in enumerate([-0.4, 0.9]):
        for i in range(4):
            a = math.radians(45 * i + 22.5)
            px, py = (core_r + 0.10) * math.cos(a), (core_r + 0.10) * math.sin(a)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, wz),
                                            rotation=(math.pi / 2, 0, a))
            win = bpy.context.active_object
            win.name = f"Core_Window_{band}_{i}"
            win.scale = (0.06, 1.5, 0.16)
            bpy.ops.object.transform_apply(scale=True)
            add_smooth(win)
            assign_material(win, mats["window"])

    # Top cap: command disc + hazard ring
    new_cyl("Core_TopCap", (0, 0, core_h / 2 + 0.15), 2.4, 0.30, mats["graphite"], verts=8,
            rot=(0, 0, math.radians(22.5)), bevel=0.03, seg=2)
    new_cyl("Core_TopDisc", (0, 0, core_h / 2 + 0.40), 1.5, 0.34, mats["orange"], verts=24,
            rot=(0, 0, 0), bevel=0.03, seg=2)
    # Bottom cap
    new_cyl("Core_BottomCap", (0, 0, -core_h / 2 - 0.15), 2.4, 0.30, mats["graphite"], verts=8,
            rot=(0, 0, math.radians(22.5)), bevel=0.03, seg=2)
    new_cyl("Core_BottomDisc", (0, 0, -core_h / 2 - 0.40), 1.5, 0.34, mats["orange"], verts=24,
            rot=(0, 0, 0), bevel=0.03, seg=2)

    # Antenna mast on top + beacon
    new_cyl("Core_Mast", (0, 0, core_h / 2 + 1.30), 0.06, 1.6, mats["steel"], verts=10)
    for ai, ah in enumerate([core_h / 2 + 0.85, core_h / 2 + 1.15]):
        new_cyl(f"Core_Mast_Whip_{ai}", (0.22, 0, ah), 0.025, 0.7, mats["steel"], verts=8,
                rot=(0, math.radians(26), 0))
        new_cyl(f"Core_Mast_Whip_{ai}_R", (-0.22, 0, ah), 0.025, 0.7, mats["steel"], verts=8,
                rot=(0, math.radians(-26), 0))
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.10,
                                         location=(0, 0, core_h / 2 + 2.12))
    beacon = bpy.context.active_object
    beacon.name = "Core_Beacon"
    add_smooth(beacon)
    assign_material(beacon, mats["nav_red"])

    # Sensor dome on top disc
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=0.45,
                                         location=(0, 0, core_h / 2 + 0.62))
    dome = bpy.context.active_object
    dome.name = "Core_SensorDome"
    add_smooth(dome)
    assign_material(dome, mats["graphite"])
    apply_bevel_and_normals(dome, width=0.03, segments=2)

    # Reactor glow ring at the bottom
    new_cyl("Core_ReactorGlow", (0, 0, -core_h / 2 - 0.62), 0.9, 0.10, mats["window"], verts=24)

    # ------------------------------------------------
    # 2. FOUR CARDINAL CROSS ARMS (octagonal section)
    # ------------------------------------------------
    arm_len = 9.0        # from core edge outward
    arm_r = 0.85
    arm_y0 = core_r - 0.6           # start inside the core for solid join
    arm_c = arm_y0 + arm_len / 2.0  # arm center distance
    for i, angle in enumerate([0, 90, 180, 270]):
        a = math.radians(angle)
        ax, ay = math.cos(a), math.sin(a)
        cx, cy = ax * arm_c, ay * arm_c
        # Main octagonal arm tube
        new_cyl(f"Arm_{i}_OctTube", (cx, cy, 0), arm_r, arm_len, mats["orange"], verts=8,
                rot=(math.pi / 2, 0, a + math.radians(22.5)), bevel=0.04, seg=3)
        # Intermediate structural reinforcements (collar rings along the arm)
        for j in range(3):
            t = arm_y0 + (j + 1) * arm_len / 4.0
            new_cyl(f"Arm_{i}_Reinforce_{j}", (ax * t, ay * t, 0), arm_r + 0.10, 0.26, mats["graphite"],
                    verts=8, rot=(math.pi / 2, 0, a + math.radians(22.5)), bevel=0.025, seg=2)
        # Core-side collar (graphite root)
        new_cyl(f"Arm_{i}_RootCollar", (ax * (arm_y0 + 0.2), ay * (arm_y0 + 0.2), 0),
                arm_r + 0.30, 0.55, mats["graphite"], verts=8,
                rot=(math.pi / 2, 0, a + math.radians(22.5)), bevel=0.03, seg=2)
        # End cap + nav light
        ex, ey = ax * (arm_y0 + arm_len), ay * (arm_y0 + arm_len)
        new_cyl(f"Arm_{i}_EndCap", (ex, ey, 0), arm_r - 0.05, 0.35, mats["graphite"], verts=8,
                rot=(math.pi / 2, 0, a + math.radians(22.5)), bevel=0.025, seg=2)
        nav_mat = mats["nav_green"] if angle in (0, 180) else mats["nav_red"]
        bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.14,
                                             location=(ex + ax * 0.18, ey + ay * 0.18, 0))
        nav = bpy.context.active_object
        nav.name = f"Arm_{i}_NavLight"
        add_smooth(nav)
        assign_material(nav, nav_mat)
        # Hazard stripe band near the end
        hx = ex - ax * 0.45
        hy = ey - ay * 0.45
        new_cyl(f"Arm_{i}_HazardBand", (hx, hy, 0), arm_r + 0.06, 0.30, mats["hazard"], verts=8,
                rot=(math.pi / 2, 0, a + math.radians(22.5)), bevel=0.015, seg=1)
        # Top utility conduit along the arm
        new_cyl(f"Arm_{i}_Conduit", (cx, cy, arm_r + 0.10), 0.07, arm_len * 0.86, mats["steel"],
                verts=10, rot=(math.pi / 2, 0, a), bevel=0.01, seg=1)

    # ------------------------------------------------
    # 3. EIGHT GATLING COMBAT TURRETS (2 per arm)
    # ------------------------------------------------
    turret_offsets = [3.6, 6.6]
    for i, angle in enumerate([0, 90, 180, 270]):
        a = math.radians(angle)
        ax, ay = math.cos(a), math.sin(a)
        for ti, t in enumerate(turret_offsets):
            facing = a + math.pi / 2.0  # turrets face tangentially
            create_gatling_turret(f"Turret_Arm{i}_{ti}", (ax * t, ay * t, arm_r + 0.30), mats,
                                  facing_angle_z=facing, scale=1.0)

    # ------------------------------------------------
    # 4. DRONE LAUNCH BAYS (one per arm, recessed on the side)
    # ------------------------------------------------
    for i, angle in enumerate([0, 90, 180, 270]):
        a = math.radians(angle)
        ax, ay = math.cos(a), math.sin(a)
        t = 2.2
        bx, by = ax * t, ay * t
        if angle in (0, 180):
            create_drone_bay(f"DroneBay_Arm{i}", (bx, by, -arm_r - 0.12), mats,
                             length_axis='x', length=2.4)
        else:
            create_drone_bay(f"DroneBay_Arm{i}", (bx, by, -arm_r - 0.12), mats,
                             length_axis='y', length=2.4)
        # Bay hazard frame strip above the cavity
        new_box(f"DroneBay_Arm{i}_TopTrim", (bx, by, -arm_r + 0.10), (2.2, 1.05, 0.06), mats["hazard"], bevel=0.01, seg=1)

    # ------------------------------------------------
    # 5. SOLAR PANEL WINGS IN X (4 wings at 45 deg diagonals)
    # ------------------------------------------------
    for i, angle in enumerate([45, 135, 225, 315]):
        a = math.radians(angle)
        sx, sy = math.cos(a) * (arm_c - 0.5), math.sin(a) * (arm_c - 0.5)
        create_solar_wing(f"SolarWing_{i}", (sx, sy, 2.6), mats, a)

    # ------------------------------------------------
    # LIGHTING & ENVIRONMENT
    # ------------------------------------------------
    world = bpy.data.worlds.new("Studio_World")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.04, 0.05, 0.07, 1.0)
    bg.inputs["Strength"].default_value = 0.8
    bpy.context.scene.world = world

    key_data = bpy.data.lights.new(name="Key_Light", type='SUN')
    key_data.energy = 4.5
    key_data.color = (1.0, 0.94, 0.86)
    key_obj = bpy.data.objects.new(name="Key_Light", object_data=key_data)
    bpy.context.collection.objects.link(key_obj)
    key_obj.location = (18.0, -22.0, 20.0)
    key_obj.rotation_euler = (math.radians(45.0), math.radians(15.0), math.radians(-35.0))

    fill_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_data.energy = 350.0
    fill_data.size = 12.0
    fill_data.color = (0.75, 0.88, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    bpy.context.collection.objects.link(fill_obj)
    fill_obj.location = (-15.0, -15.0, 10.0)
    fill_obj.rotation_euler = (math.radians(60.0), 0, math.radians(45.0))

    rim_data = bpy.data.lights.new(name="Rim_Light", type='SPOT')
    rim_data.energy = 900.0
    rim_data.color = (0.4, 0.85, 1.0)
    rim_data.spot_size = math.radians(75.0)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    bpy.context.collection.objects.link(rim_obj)
    rim_obj.location = (0.0, 22.0, 12.0)
    rim_obj.rotation_euler = (math.radians(-40.0), 0, math.radians(180.0))

    # ------------------------------------------------
    # CAMERA: 3/4 isometric (18, -22, 14) -> (0, 0, 1)
    # ------------------------------------------------
    cam_data = bpy.data.cameras.new(name="Camera")
    cam_data.lens = 36.0
    cam_obj = bpy.data.objects.new(name="Camera", object_data=cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    cam_obj.location = (18.0, -22.0, 14.0)
    target_loc = mathutils.Vector((0.0, 0.0, 1.0))
    direction = target_loc - cam_obj.location
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    # ------------------------------------------------
    # RENDER SETTINGS
    # ------------------------------------------------
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    if hasattr(scene.view_settings, "view_transform"):
        scene.view_settings.view_transform = 'AgX'
        try:
            scene.view_settings.look = 'AgX - Medium High Contrast'
        except Exception:
            pass

    # Save Blend
    blend_path = r"E:\naves mmo\blender\asset_12_orbital_outpost.blend"
    os.makedirs(os.path.dirname(blend_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"Saved Blend file to {blend_path}")

    # Export GLB
    glb_path = r"E:\naves mmo\client\assets\orbital_outpost.glb"
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT'
    )
    print(f"Exported GLB to {glb_path}")

    # Render preview PNG
    png_path = r"E:\naves mmo\blender\orbital_outpost_preview.png"
    scene.render.filepath = png_path
    bpy.ops.render.render(write_still=True)
    print(f"Rendered Preview PNG to {png_path}")

if __name__ == "__main__":
    build_outpost()
