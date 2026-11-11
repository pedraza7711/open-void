import bpy
import math
import os
import mathutils

# ============================================================
# ASSET 11: TACTICAL ORBITAL DEFENSE STATION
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
    """Adds industrial PBR micro-noise to roughness + edge wear via Pointiness."""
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

    # Fine scratch/grime overlay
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
    # Combine coarse ramp with fine micro detail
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
        links.new(bsdf.inputs["Base Color"].links[0].from_socket if bsdf.inputs["Base Color"].links else bsdf.outputs["BSDF"], wear_mix.inputs[6]) if False else None
        # Base color input to wear mix
        if bsdf.inputs["Base Color"].links:
            src = bsdf.inputs["Base Color"].links[0].from_socket
        else:
            # feed constant color through a RGB node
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

    # 1. Industrial Amber Orange (#E56017)
    m = bpy.data.materials.new("Mat_Orange_Amber")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("E56017")
    b.inputs["Metallic"].default_value = 0.20
    b.inputs["Roughness"].default_value = 0.38
    add_industrial_micro_noise(m, b, edge_wear=True, wear_color=hex_to_rgba("3A3F46"))
    materials["orange"] = m

    # 2. Graphite Chassis (#2B2E33)
    m = bpy.data.materials.new("Mat_Graphite")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("2B2E33")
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

    # 4. Radiator Grille Dark (#1A1C1F)
    m = bpy.data.materials.new("Mat_Radiator_Dark")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("1A1C1F")
    b.inputs["Metallic"].default_value = 0.65
    b.inputs["Roughness"].default_value = 0.62
    add_industrial_micro_noise(m, b, edge_wear=False)
    materials["radiator"] = m

    # 5. Hazard Stripes (#F5A623 / Black), procedural 45 degrees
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

    # 6. Bridge Window Emissive Yellow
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

    # 7. Optical Lens Emissive (cool cyan sensor glow)
    m = bpy.data.materials.new("Mat_Lens_Emissive")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    em = hex_to_rgba("39C4FF")
    b.inputs["Base Color"].default_value = hex_to_rgba("041520")
    b.inputs["Roughness"].default_value = 0.10
    if "Emission Color" in b.inputs:
        b.inputs["Emission Color"].default_value = em
    if "Emission Strength" in b.inputs:
        b.inputs["Emission Strength"].default_value = 7.0
    materials["lens"] = m

    # 8. Gunmetal Barrels
    m = bpy.data.materials.new("Mat_Gunmetal")
    m.use_nodes = True
    b = m.node_tree.nodes.get("Principled BSDF")
    b.inputs["Base Color"].default_value = hex_to_rgba("31353C")
    b.inputs["Metallic"].default_value = 0.95
    b.inputs["Roughness"].default_value = 0.30
    add_industrial_micro_noise(m, b, edge_wear=True, wear_color=hex_to_rgba("5A6169"))
    materials["gunmetal"] = m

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

def new_box(name, loc, scale, mat, bevel=0.04, seg=3):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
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

def create_dual_cannon_turret(name, loc, mats, facing_neg_y=True, scale=1.0):
    """Heavy dual-cannon turret: cylindrical rotating base + housing + 2 barrels."""
    s = scale
    # Base cylinder (rotating mount)
    new_cyl(f"{name}_Base", (loc[0], loc[1], loc[2]), 0.62 * s, 0.42 * s, mats["graphite"],
            verts=32, rot=(0, 0, 0), bevel=0.02, seg=2)
    # Hazard ring on base
    new_cyl(f"{name}_Base_Ring", (loc[0], loc[1], loc[2] + 0.23 * s), 0.64 * s, 0.10 * s, mats["hazard"],
            verts=32, rot=(0, 0, 0), bevel=0.015, seg=2)
    # Turret housing (rounded box)
    zh = loc[2] + 0.52 * s
    new_box(f"{name}_Housing", (loc[0], loc[1], zh), (1.30 * s, 1.55 * s, 0.62 * s), mats["orange"],
            bevel=0.05 * s, seg=3)
    # Mantlet front plate
    fy = loc[1] + (-0.80 * s if facing_neg_y else 0.80 * s)
    new_box(f"{name}_Mantlet", (loc[0], fy, zh), (1.05 * s, 0.30 * s, 0.48 * s), mats["graphite"],
            bevel=0.03 * s, seg=2)
    # Twin barrels
    barrel_len = 2.6 * s
    bdir = -1.0 if facing_neg_y else 1.0
    by_center = fy + bdir * (barrel_len / 2.0 + 0.10 * s)
    for i, off in enumerate([-0.28 * s, 0.28 * s]):
        new_cyl(f"{name}_Barrel_{i}", (loc[0] + off, by_center, zh), 0.115 * s, barrel_len,
                mats["gunmetal"], verts=20, rot=(math.pi / 2, 0, 0), bevel=0.012, seg=2)
        # Muzzle brake
        new_cyl(f"{name}_Muzzle_{i}", (loc[0] + off, by_center + bdir * (barrel_len / 2.0 + 0.09 * s), zh),
                0.155 * s, 0.30 * s, mats["steel"], verts=20, rot=(math.pi / 2, 0, 0), bevel=0.012, seg=2)
    # Rear recoil cylinders
    for i, off in enumerate([-0.22 * s, 0.22 * s]):
        new_cyl(f"{name}_Recoil_{i}", (loc[0] + off, loc[1] - bdir * 0.62 * s, zh), 0.09 * s, 0.55 * s,
                mats["steel"], verts=14, rot=(math.pi / 2, 0, 0), bevel=0.01, seg=1)

def create_pds_turret(name, loc, mats, facing_neg_y=True):
    """Small Point-Defense System turret: dome base + single rapid barrel."""
    new_cyl(f"{name}_Base", (loc[0], loc[1], loc[2]), 0.34, 0.22, mats["graphite"], verts=24, rot=(0, 0, 0))
    # Dome head
    bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=0.30, location=(loc[0], loc[1], loc[2] + 0.24))
    dome = bpy.context.active_object
    dome.name = f"{name}_Dome"
    add_smooth(dome)
    assign_material(dome, mats["orange"])
    apply_bevel_and_normals(dome, width=0.02, segments=2)
    bdir = -1.0 if facing_neg_y else 1.0
    new_cyl(f"{name}_Barrel", (loc[0], loc[1] + bdir * 0.55, loc[2] + 0.30), 0.055, 1.0,
            mats["gunmetal"], verts=14, rot=(math.pi / 2, 0, 0))

def create_radiator_panel(name, loc, mats, angle_z):
    """Square thermal radiator panel in X-disposition around aft, with internal cooling grilles."""
    pw, ph = 3.6, 2.6
    # Panel frame (orange border)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    frame = bpy.context.active_object
    frame.name = name
    frame.scale = (pw, 0.08, ph)
    frame.rotation_euler = (0, 0, angle_z)
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    add_smooth(frame)
    assign_material(frame, mats["orange"])
    apply_bevel_and_normals(frame, width=0.04, segments=3)
    # Dark radiator core face
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    core = bpy.context.active_object
    core.name = f"{name}_Core"
    core.scale = (pw * 0.90, 0.10, ph * 0.86)
    core.rotation_euler = (0, 0, angle_z)
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    add_smooth(core)
    assign_material(core, mats["radiator"])
    apply_bevel_and_normals(core, width=0.02, segments=2)
    # Internal cooling grille slats (bright steel strips across the dark core)
    n_slats = 9
    for i in range(n_slats):
        t = (i / (n_slats - 1.0) - 0.5) * ph * 0.74
        dx = math.cos(angle_z) * t
        dy = math.sin(angle_z) * t
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(loc[0] + dx, loc[1] + dy, loc[2]))
        slat = bpy.context.active_object
        slat.name = f"{name}_Slat_{i}"
        slat.scale = (pw * 0.88, 0.14, 0.07)
        slat.rotation_euler = (0, 0, angle_z)
        bpy.ops.object.transform_apply(rotation=True, scale=True)
        add_smooth(slat)
        assign_material(slat, mats["steel"])
        apply_bevel_and_normals(slat, width=0.012, segments=2)
    # Support arm from hull to panel
    arm_dir = mathutils.Vector((math.cos(angle_z), math.sin(angle_z), 0.0))
    arm_len = 0.9
    arm_loc = (loc[0] - arm_dir.x * (pw / 2.0 + arm_len / 2.0 - 0.1),
               loc[1] - arm_dir.y * (pw / 2.0 + arm_len / 2.0 - 0.1), loc[2])
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=arm_loc)
    arm = bpy.context.active_object
    arm.name = f"{name}_Arm"
    arm.scale = (arm_len + 0.4, 0.22, 0.22)
    arm.rotation_euler = (0, 0, angle_z)
    bpy.ops.object.transform_apply(rotation=True, scale=True)
    add_smooth(arm)
    assign_material(arm, mats["steel"])
    apply_bevel_and_normals(arm, width=0.02, segments=2)

def build_station():
    mats = setup_materials()

    # Clean scene of default objects
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)

    # ------------------------------------------------
    # 1. CENTRAL LATTICE CHASSIS (reticular core, Y axis, bow = -Y)
    # ------------------------------------------------
    chassis_len = 9.0
    chassis_y0 = -4.5   # start (bow side)
    chassis_y1 = 4.5    # end (aft side)
    cw, ch = 2.4, 2.0   # cross-section width / height
    mid_y = (chassis_y0 + chassis_y1) / 2.0

    corners = [(-cw/2, ch/2), (cw/2, ch/2), (-cw/2, -ch/2), (cw/2, -ch/2)]
    for idx, (cx, cz) in enumerate(corners):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.16, depth=chassis_len, vertices=16,
                                            location=(cx, mid_y, cz))
        beam = bpy.context.active_object
        beam.name = f"Chassis_MainBeam_{idx}"
        beam.rotation_euler = (math.pi / 2, 0, 0)
        add_smooth(beam)
        assign_material(beam, mats["steel"])
        apply_bevel_and_normals(beam, width=0.02, segments=2)

    # X-bracing bays along chassis (top/bottom/sides)
    num_bays = 6
    bay_len = chassis_len / num_bays
    for i in range(num_bays):
        ya = chassis_y0 + i * bay_len
        yb = ya + bay_len
        ym = (ya + yb) / 2.0
        diag = math.sqrt(cw * cw + bay_len * bay_len)
        ang = math.atan2(cw, bay_len)
        for z_pos in [ch/2, -ch/2]:
            for sgn in [1, -1]:
                bpy.ops.mesh.primitive_cylinder_add(radius=0.055, depth=diag, vertices=10)
                d = bpy.context.active_object
                d.name = f"Chassis_Brace_{i}_{z_pos}_{sgn}"
                d.location = (0, ym, z_pos)
                d.rotation_euler = (0, math.pi / 2 - sgn * ang, math.pi / 2)
                add_smooth(d)
                assign_material(d, mats["steel"])
        # Vertical braces on the sides
        diag_v = math.sqrt(ch * ch + bay_len * bay_len)
        ang_v = math.atan2(ch, bay_len)
        for x_pos in [cw/2, -cw/2]:
            for sgn in [1, -1]:
                bpy.ops.mesh.primitive_cylinder_add(radius=0.055, depth=diag_v, vertices=10)
                d = bpy.context.active_object
                d.name = f"Chassis_VBrace_{i}_{x_pos}_{sgn}"
                d.location = (x_pos, ym, 0)
                d.rotation_euler = (sgn * ang_v + (0 if sgn > 0 else 0), 0, 0)
                d.rotation_euler = (0, 0, 0)
                d.rotation_euler = (math.pi / 2 - sgn * ang_v, 0, 0)
                add_smooth(d)
                assign_material(d, mats["steel"])

    # Central spine + steel conduits running through the truss
    new_cyl("Chassis_Spine", (0, mid_y, 0), 0.42, chassis_len, mats["graphite"],
            verts=24, rot=(math.pi / 2, 0, 0), bevel=0.03, seg=2)
    for i, off in enumerate([-0.95, 0.95]):
        new_cyl(f"Chassis_Conduit_{i}", (off, mid_y, 0.55), 0.11, chassis_len * 0.96, mats["steel"],
                verts=14, rot=(math.pi / 2, 0, 0))
        new_cyl(f"Chassis_Conduit_Low_{i}", (off, mid_y, -0.55), 0.11, chassis_len * 0.96, mats["steel"],
                verts=14, rot=(math.pi / 2, 0, 0))
    # Flange rings along spine
    for i in range(4):
        fy = chassis_y0 + (i + 1) * chassis_len / 5.0
        new_cyl(f"Chassis_Flange_{i}", (0, fy, 0), 0.55, 0.14, mats["steel"], verts=24, rot=(math.pi / 2, 0, 0))

    # ------------------------------------------------
    # 2. AFT OCTAGONAL REINFORCED STERN BLOCK (popa octogonal)
    # ------------------------------------------------
    aft_y = 5.6
    bpy.ops.mesh.primitive_cylinder_add(radius=2.5, depth=2.6, vertices=8, location=(0, aft_y, 0))
    aft = bpy.context.active_object
    aft.name = "Aft_Octagonal_Block"
    aft.rotation_euler = (math.pi / 2, 0, math.radians(22.5))
    add_smooth(aft)
    assign_material(aft, mats["orange"])
    apply_bevel_and_normals(aft, width=0.05, segments=3)

    # Aft end cap plate (graphite) + hazard trim
    new_cyl("Aft_Cap", (0, aft_y + 1.35, 0), 2.35, 0.30, mats["graphite"], verts=8,
            rot=(math.pi / 2, 0, math.radians(22.5)))
    new_cyl("Aft_Hazard_Trim", (0, aft_y + 1.16, 0), 2.55, 0.22, mats["hazard"], verts=8,
            rot=(math.pi / 2, 0, math.radians(22.5)))
    # Aft connection collar to chassis
    new_cyl("Aft_Collar", (0, aft_y - 1.3, 0), 1.55, 0.5, mats["graphite"], verts=32,
            rot=(math.pi / 2, 0, 0), bevel=0.03, seg=2)
    # Engine / reactor nozzles on aft cap (4 in octagon layout)
    for i in range(4):
        a = math.radians(45 + i * 90)
        nx, nz = 1.15 * math.cos(a), 1.15 * math.sin(a)
        new_cyl(f"Aft_Nozzle_{i}", (nx, aft_y + 1.55, nz), 0.42, 0.6, mats["gunmetal"], verts=24,
                rot=(math.pi / 2, 0, 0), bevel=0.03, seg=2)
        new_cyl(f"Aft_Nozzle_Glow_{i}", (nx, aft_y + 1.80, nz), 0.30, 0.10, mats["lens"], verts=24,
                rot=(math.pi / 2, 0, 0))

    # ------------------------------------------------
    # 3. AFT "X" RADIATORS (4 panels, 45-degree X disposition)
    # ------------------------------------------------
    rad_y = 5.0
    for i, angle in enumerate([45, 135, 225, 315]):
        a = math.radians(angle)
        px = math.cos(a) * 3.4
        py = math.sin(a) * 3.4
        create_radiator_panel(f"Radiator_{i}", (px, py, rad_y - 4.0 + 0.0), mats, a)

    # ------------------------------------------------
    # 4. BOW HEAD UNIT with 2x2 OPTICS ARRAY
    # ------------------------------------------------
    bow_y = -6.2
    # Reinforced bow wedge
    new_box("Bow_Core", (0, bow_y, 0), (2.3, 3.2, 2.3), mats["orange"], bevel=0.05, seg=3)
    # Bow sensor face plate
    new_box("Bow_Face", (0, bow_y - 1.65, 0), (2.0, 0.35, 2.0), mats["graphite"], bevel=0.03, seg=2)
    # Hazard trim ring where bow meets chassis
    new_cyl("Bow_Hazard_Ring", (0, bow_y + 1.75, 0), 1.65, 0.30, mats["hazard"], verts=32,
            rot=(math.pi / 2, 0, 0), bevel=0.02, seg=2)

    # 4 frontal optics in 2x2 matrix
    for ix, ox in enumerate([-0.55, 0.55]):
        for iz, oz in enumerate([-0.55, 0.55]):
            idx = ix * 2 + iz
            # Optical housing barrel pointing forward (-Y)
            new_cyl(f"Optic_Barrel_{idx}", (ox, bow_y - 1.95, oz), 0.34, 0.7, mats["gunmetal"], verts=24,
                    rot=(math.pi / 2, 0, 0), bevel=0.02, seg=2)
            # Lens emissive disc
            new_cyl(f"Optic_Lens_{idx}", (ox, bow_y - 2.32, oz), 0.24, 0.08, mats["lens"], verts=24,
                    rot=(math.pi / 2, 0, 0))
            # Housing collar
            new_cyl(f"Optic_Collar_{idx}", (ox, bow_y - 1.72, oz), 0.42, 0.16, mats["steel"], verts=24,
                    rot=(math.pi / 2, 0, 0))

    # ------------------------------------------------
    # 5. HEAVY BATTERY: 6 DUAL-CANNON TURRETS
    #    2 on bow (dorsal + ventral) + 4 on lateral sponsons
    # ------------------------------------------------
    # Bow turrets
    create_dual_cannon_turret("Turret_Bow_Dorsal", (0, bow_y + 0.6, 1.35), mats, facing_neg_y=True, scale=0.9)
    create_dual_cannon_turret("Turret_Bow_Ventral", (0, bow_y + 0.6, -1.35), mats, facing_neg_y=True, scale=0.9)

    # Lateral sponsons (2 per side): attach plates + turrets
    sponson_ys = [-2.0, 1.2]
    for si, sy in enumerate(sponson_ys):
        for side, sx in enumerate([-1, 1]):
            # Sponson platform arm
            new_box(f"Sponson_Arm_{si}_{side}", (sx * 1.75, sy, 0), (1.7, 1.7, 0.55), mats["graphite"],
                    bevel=0.04, seg=3)
            # Sponson deck plate
            new_box(f"Sponson_Deck_{si}_{side}", (sx * 2.35, sy, 0.30), (1.5, 1.9, 0.35), mats["orange"],
                    bevel=0.04, seg=3)
            # Hazard edge strip on sponson
            new_box(f"Sponson_Hazard_{si}_{side}", (sx * 2.35, sy, 0.52), (1.5, 1.9, 0.09), mats["hazard"],
                    bevel=0.015, seg=2)
            create_dual_cannon_turret(f"Turret_Sponson_{si}_{side}", (sx * 2.35, sy, 0.75), mats,
                                      facing_neg_y=True, scale=1.0)

    # ------------------------------------------------
    # 6. DORSAL PDS SECONDARY TURRETS (x2)
    # ------------------------------------------------
    create_pds_turret("PDS_Dorsal_A", (0.9, 3.0, 1.05), mats, facing_neg_y=True)
    create_pds_turret("PDS_Dorsal_B", (0.0, 1.2, 1.12), mats, facing_neg_y=True)
    # Spine deck connecting PDS mounts
    new_box("Dorsal_Spine_Deck", (0, 2.1, 0.95), (1.4, 2.8, 0.22), mats["graphite"], bevel=0.03, seg=2)

    # ------------------------------------------------
    # 7. COMMAND TOWER + RADOME + ANTENNA MAST
    # ------------------------------------------------
    tw_y = 3.4
    # Tower base / pedestal
    new_box("Tower_Base", (0, tw_y, 1.35), (1.9, 2.2, 0.9), mats["graphite"], bevel=0.04, seg=3)
    # Tower main body
    new_box("Tower_Body", (0, tw_y, 2.2), (1.5, 1.8, 1.15), mats["orange"], bevel=0.04, seg=3)
    # Bridge slab with windows
    new_box("Tower_Bridge", (0, tw_y - 0.25, 2.95), (1.7, 1.5, 0.55), mats["graphite"], bevel=0.04, seg=3)
    # Emissive yellow window strips (front + sides)
    for wi, (wx, wy, wsc) in enumerate([
        (0.0, -0.78, (1.35, 0.06, 0.30)),
        (-0.72, -0.35, (0.06, 0.5, 0.30)),
        (0.72, -0.35, (0.06, 0.5, 0.30)),
    ]):
        new_box(f"Bridge_Window_{wi}", (wx, tw_y + wy, 2.22), wsc, mats["window"], bevel=0.01, seg=1)
    # Radome sphere on top of tower
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=0.85, location=(0, tw_y, 3.35))
    radome = bpy.context.active_object
    radome.name = "Radome"
    add_smooth(radome)
    assign_material(radome, mats["graphite"])
    apply_bevel_and_normals(radome, width=0.03, segments=3)
    # Radome base collar
    new_cyl("Radome_Collar", (0, tw_y, 2.86), 0.45, 0.25, mats["steel"], verts=24, rot=(0, 0, 0))
    # Antenna mast on radome
    new_cyl("Antenna_Mast", (0, tw_y, 4.55), 0.055, 1.9, mats["steel"], verts=12, rot=(0, 0, 0))
    for ai, ah in enumerate([4.35, 4.65]):
        new_cyl(f"Antenna_Whip_{ai}", (0.28, tw_y, ah), 0.03, 0.85, mats["steel"], verts=8,
                rot=(0, math.radians(28), 0))
        new_cyl(f"Antenna_Whip_{ai}_R", (-0.28, tw_y, ah), 0.03, 0.85, mats["steel"], verts=8,
                rot=(0, math.radians(-28), 0))
    # Antenna tip beacon
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=0.09, location=(0, tw_y, 5.52))
    beacon = bpy.context.active_object
    beacon.name = "Antenna_Beacon"
    add_smooth(beacon)
    assign_material(beacon, mats["lens"])

    # Dorsal conduit from chassis up to tower
    new_cyl("Tower_Conduit", (0.6, tw_y, 1.0), 0.10, 1.4, mats["steel"], verts=12, rot=(0, 0, 0))
    new_cyl("Tower_Conduit_2", (-0.6, tw_y, 1.4), 0.10, 1.0, mats["steel"], verts=12, rot=(0, 0, 0))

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
    fill_data.energy = 300.0
    fill_data.size = 10.0
    fill_data.color = (0.75, 0.88, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_data)
    bpy.context.collection.objects.link(fill_obj)
    fill_obj.location = (-15.0, -15.0, 10.0)
    fill_obj.rotation_euler = (math.radians(60.0), 0, math.radians(45.0))

    rim_data = bpy.data.lights.new(name="Rim_Light", type='SPOT')
    rim_data.energy = 800.0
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
    cam_data.lens = 65.0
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
    blend_path = r"E:\naves mmo\blender\asset_11_tactical_orbital_defense.blend"
    os.makedirs(os.path.dirname(blend_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"Saved Blend file to {blend_path}")

    # Export GLB
    glb_path = r"E:\naves mmo\client\assets\tactical_orbital_defense.glb"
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
    png_path = r"E:\naves mmo\blender\tactical_orbital_defense_preview.png"
    scene.render.filepath = png_path
    bpy.ops.render.render(write_still=True)
    print(f"Rendered Preview PNG to {png_path}")

if __name__ == "__main__":
    build_station()
