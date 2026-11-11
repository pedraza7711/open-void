import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

# =============================================================
# Asset 21 - Sci-Fi Station Character Reference
# Estacion Movil Modular de Pods
# =============================================================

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
def create_box(name, location, scale, rotation=(0,0,0), mat=None, collection=None, bevel=True):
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

def create_cylinder(name, location, radius, depth, vertices=32, rotation=(0,0,0), mat=None, collection=None, bevel=True):
    bpy.ops.mesh.primitive_cylinder_add(vertices=vertices, radius=radius, depth=depth, location=location)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    if bevel:
        apply_bevel_and_weighted_normals(obj, width=0.02)
    return obj

def create_sphere(name, location, radius, rotation=(0,0,0), scale=None, mat=None, collection=None):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=location, segments=40, ring_count=24)
    obj = bpy.context.active_object
    obj.name = name
    obj.rotation_euler = rotation
    if scale:
        obj.scale = scale
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    bpy.ops.object.shade_smooth()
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

def create_dome(name, location, radius, rotation=(0,0,0), mat=None, collection=None):
    """Hemisphere dome (upper half of a sphere)."""
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radius, location=location, segments=40, ring_count=24)
    obj = bpy.context.active_object
    obj.name = name
    # Clip to top hemisphere via bisect
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    geom = list(bm.verts) + list(bm.edges) + list(bm.faces)
    res = bmesh.ops.bisect_plane(bm, geom=geom, dist=0.0001,
        plane_co=(0, 0, 0), plane_no=(0, 0, 1), clear_inner=True)
    bm.to_mesh(me)
    bm.free()
    obj.location = location
    obj.rotation_euler = rotation
    if mat:
        obj.data.materials.append(mat)
    if collection and obj.name not in collection.objects:
        collection.objects.link(obj)
    bpy.ops.object.shade_smooth()
    return obj

# -------------------------------------------------------------
# MATERIALS
# -------------------------------------------------------------
def add_noise_and_wear(nodes, links, bsdf, base_color_hex, metallic=0.3, roughness=0.35):
    base_color = srgb_to_linear(base_color_hex)
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', base_color)
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', metallic)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', roughness)
    tex_noise = nodes.new('ShaderNodeTexNoise')
    tex_noise.location = (-400, -100)
    tex_noise.inputs['Scale'].default_value = 90.0
    tex_noise.inputs['Detail'].default_value = 5.0
    bump = nodes.new('ShaderNodeBump')
    bump.location = (-200, -100)
    bump.inputs['Strength'].default_value = 0.06
    bump.inputs['Distance'].default_value = 0.012
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])

def create_simple_pbr(name, hex_color, metallic=0.3, roughness=0.35):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    add_noise_and_wear(nodes, links, bsdf, hex_color, metallic, roughness)
    return mat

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
    wave.inputs['Scale'].default_value = 10.0
    color_ramp = nodes.new('ShaderNodeValToRGB')
    color_ramp.color_ramp.elements[0].position = 0.49
    color_ramp.color_ramp.elements[0].color = srgb_to_linear("#F5C523")  # Hazard yellow
    color_ramp.color_ramp.elements[1].position = 0.51
    color_ramp.color_ramp.elements[1].color = srgb_to_linear("#262A2E")  # Dark
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    links.new(wave.outputs['Color'], color_ramp.inputs['Fac'])
    links.new(color_ramp.outputs['Color'], bsdf.inputs['Base Color'])
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.2)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.4)
    return mat

def create_dome_glass_material(name="Mat_DomeGlass"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#C3D8E6"))
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.05)
    set_bsdf_input(bsdf, 'IOR', 'IOR', 1.45)
    set_bsdf_input(bsdf, 'Transmission Weight', 'Transmission', 0.9)
    set_bsdf_input(bsdf, 'Alpha', 'Alpha', 0.25)
    set_bsdf_input(bsdf, 'Emission Color', 'Emission', srgb_to_linear("#D6EAF5"))
    set_bsdf_input(bsdf, 'Emission Strength', 'Emission Strength', 0.4)
    return mat

def create_dark_window_material(name="Mat_DarkWindow"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    set_bsdf_input(bsdf, 'Base Color', 'Base Color', srgb_to_linear("#3A4249"))
    set_bsdf_input(bsdf, 'Metallic', 'Metallic', 0.6)
    set_bsdf_input(bsdf, 'Roughness', 'Roughness', 0.08)
    set_bsdf_input(bsdf, 'Specular IOR Level', 'Specular', 1.0)
    return mat

def create_emissive_material(name, hex_color, strength=10.0):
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
    mats['orange'] = create_simple_pbr("Mat_IndustrialOrange", "#E4783A", metallic=0.3, roughness=0.35)
    mats['orange_dark'] = create_simple_pbr("Mat_OrangeDark", "#B85E28", metallic=0.35, roughness=0.4)
    mats['charcoal'] = create_simple_pbr("Mat_Charcoal", "#3A4249", metallic=0.75, roughness=0.3)
    mats['charcoal_dark'] = create_simple_pbr("Mat_CharcoalDark", "#262A2E", metallic=0.8, roughness=0.25)
    mats['metal_grey'] = create_simple_pbr("Mat_MetalGrey", "#7A828A", metallic=0.85, roughness=0.3)
    mats['yellow'] = create_simple_pbr("Mat_YellowRing", "#F5C523", metallic=0.3, roughness=0.35)
    mats['pod_shell'] = create_simple_pbr("Mat_PodShell", "#C8CCD0", metallic=0.35, roughness=0.4)
    mats['hazard'] = create_hazard_stripe_material()
    mats['dome_glass'] = create_dome_glass_material()
    mats['dark_window'] = create_dark_window_material()
    mats['nozzle'] = create_emissive_material("Mat_NozzleGlow", "#FFE066", strength=10.0)
    mats['nozzle_core'] = create_emissive_material("Mat_NozzleCore", "#FFF3B0", strength=14.0)
    return mats

# =============================================================
# BUILD: CENTRAL SPINE CHASSIS
# =============================================================
def build_central_spine(mats, col):
    print("Building Central Spine Chassis...")

    # Main elongated horizontal prism (beveled corners) - orange industrial
    spine = create_box("Spine_Main", (0, 0, 1.6), (11.0, 2.2, 1.8),
        mat=mats['orange'], collection=col)

    # Lower structural belly (charcoal)
    belly = create_box("Spine_Belly", (0, 0, 0.55), (10.5, 2.0, 0.7),
        mat=mats['charcoal'], collection=col)

    # Top spine ridge / dorsal panels
    ridge = create_box("Spine_Ridge", (0, 0, 2.7), (9.5, 1.6, 0.35),
        mat=mats['charcoal_dark'], collection=col)

    # Side accent panels (dark charcoal)
    for sy in [-1.15, 1.15]:
        panel = create_box(f"Spine_SidePanel_{'L' if sy<0 else 'R'}", (0, sy, 1.6),
            (10.0, 0.12, 1.4), mat=mats['charcoal'], collection=col)

    # --- Octagonal faceted prow (front, +X) ---
    prow = create_cylinder("Prow_Octagon", (6.6, 0, 1.6), radius=1.7, depth=2.2,
        vertices=8, rotation=(0, math.radians(90), 0), mat=mats['orange'], collection=col)
    # Prow front cap ring (charcoal)
    prow_ring = create_cylinder("Prow_Ring", (7.75, 0, 1.6), radius=1.75, depth=0.4,
        vertices=8, rotation=(0, math.radians(90), 0), mat=mats['charcoal_dark'], collection=col)
    # Inclined dark viewport window on prow
    window = create_box("Prow_Window", (7.4, 0, 2.1), (0.15, 2.0, 0.9),
        rotation=(0, math.radians(-28), 0), mat=mats['dark_window'], collection=col)
    window_frame = create_box("Prow_WindowFrame", (7.28, 0, 2.12), (0.2, 2.2, 1.05),
        rotation=(0, math.radians(-28), 0), mat=mats['charcoal'], collection=col)

    # --- Central corridor with X-lattice trusses + parallel pipes ---
    # Corridor beam frame (charcoal top and bottom rails)
    for sz in [0.75, 2.45]:
        rail = create_box(f"Corridor_Rail_{sz}", (0, 0, sz), (9.0, 0.25, 0.18),
            mat=mats['charcoal_dark'], collection=col)
    # X lattice cross-braces along corridor
    n_bays = 6
    for i in range(n_bays):
        bx = -7.0 + i * (14.0 / n_bays) + (14.0 / n_bays) / 2
        for sign in [1, -1]:
            brace = create_box(f"Lattice_{i}_{'a' if sign>0 else 'b'}",
                (bx, 1.05, 1.6), (0.12, 0.12, 2.2),
                rotation=(0, math.radians(35 * sign), 0),
                mat=mats['metal_grey'], collection=col)
    # Parallel refrigeration/utility pipes along the corridor
    for py, pz in [(0.85, 0.55), (-0.85, 0.55), (0.85, 2.7), (-0.85, 2.7)]:
        pipe = create_cylinder(f"Pipe_{py}_{pz}", (0, py, pz), radius=0.1, depth=13.0,
            vertices=12, rotation=(0, math.radians(90), 0),
            mat=mats['metal_grey'], collection=col)

    # Hazard stripe band around mid-corridor
    hazard_band = create_box("Corridor_HazardBand", (0, 0, 1.6), (0.6, 2.35, 1.9),
        mat=mats['hazard'], collection=col)

    # Docking hardpoint blocks along the sides (for pods)
    for i, bx in enumerate([-5.0, 0.0, 5.0]):
        for sy in [-1.25, 1.25]:
            hp = create_box(f"Hardpoint_{i}_{'L' if sy<0 else 'R'}",
                (bx, sy, 1.6), (0.9, 0.5, 1.0),
                mat=mats['orange_dark'], collection=col)

    return spine

# =============================================================
# BUILD: SPHERICAL PODS
# =============================================================
def build_pod(mats, col, name, base_loc):
    """One spherical habitation pod with glass dome, yellow ring, side grille, legs."""
    px, py, pz = base_loc

    # Main spherical/ovoid body
    body = create_sphere(f"{name}_Body", (px, py, pz), radius=1.15,
        scale=(1.0, 1.0, 0.92), mat=mats['pod_shell'], collection=col)

    # Glass hemispherical dome on top
    dome = create_dome(f"{name}_Dome", (px, py, pz + 0.55), radius=0.92,
        mat=mats['dome_glass'], collection=col)

    # Yellow equatorial ring (torus)
    bpy.ops.mesh.primitive_torus_add(location=(px, py, pz),
        major_radius=1.16, minor_radius=0.13, major_segments=40, minor_segments=14)
    ring = bpy.context.active_object
    ring.name = f"{name}_EquatorRing"
    ring.data.materials.append(mats['yellow'])
    if ring.name not in col.objects:
        col.objects.link(ring)
    bpy.ops.object.shade_smooth()

    # Circular side grille (facing outward, +Y direction)
    grille_side = 1.0 if py >= 0 else -1.0
    grille = create_cylinder(f"{name}_Grille", (px, py + grille_side * 1.08, pz),
        radius=0.5, depth=0.12, vertices=24,
        rotation=(math.radians(90), 0, 0), mat=mats['charcoal_dark'], collection=col)
    # grille bars
    for b in range(3):
        bar = create_box(f"{name}_GrilleBar_{b}",
            (px, py + grille_side * 1.14, pz - 0.35 + b * 0.35),
            (0.55, 0.04, 0.05), mat=mats['metal_grey'], collection=col)

    # Hazard collar/neck under the pod (connection to spine)
    neck = create_cylinder(f"{name}_Neck", (px, py, pz - 1.0), radius=0.55, depth=0.7,
        vertices=16, mat=mats['hazard'], collection=col)
    # Orange reinforced ring at neck top
    neck_ring = create_cylinder(f"{name}_NeckRing", (px, py, pz - 0.6), radius=0.62, depth=0.2,
        vertices=24, mat=mats['orange'], collection=col)

    # --- Docking boom physically connecting the pod to the spine hardpoint ---
    inboard = -1.0 if py >= 0 else 1.0          # direction pointing back to the spine
    y_hardpoint = 1.45 * (1 if py >= 0 else -1)  # outer face of the spine hardpoint
    y_pod_edge = py + inboard * 1.05             # where the boom meets the pod shell
    boom_len = abs(y_pod_edge - y_hardpoint)
    boom_mid_y = (y_hardpoint + y_pod_edge) * 0.5
    # Main boom tube
    boom = create_cylinder(f"{name}_Boom", (px, boom_mid_y, pz),
        radius=0.26, depth=boom_len, vertices=16,
        rotation=(math.radians(90), 0, 0), mat=mats['orange'], collection=col)
    # Charcoal sleeve mid-boom
    sleeve = create_cylinder(f"{name}_BoomSleeve", (px, boom_mid_y, pz),
        radius=0.32, depth=boom_len * 0.3, vertices=16,
        rotation=(math.radians(90), 0, 0), mat=mats['charcoal_dark'], collection=col)
    # Hazard-striped collar where the boom meets the pod (pod neck hazard band)
    collar = create_cylinder(f"{name}_BoomCollar", (px, y_pod_edge - inboard * 0.12, pz),
        radius=0.34, depth=0.24, vertices=16,
        rotation=(math.radians(90), 0, 0), mat=mats['hazard'], collection=col)
    # Mounting flange at the spine end
    flange = create_cylinder(f"{name}_BoomFlange", (px, y_hardpoint + inboard * -0.08, pz),
        radius=0.4, depth=0.16, vertices=16,
        rotation=(math.radians(90), 0, 0), mat=mats['charcoal'], collection=col)

    # --- Articulated legs: 2 segments + striated disc foot ---
    leg_angles = [45, 135, 225, 315]
    for a in leg_angles:
        rad = math.radians(a)
        lx = px + 0.75 * math.cos(rad)
        ly = py + 0.75 * math.sin(rad)
        # Upper segment (angled outward, orange)
        seg1 = create_cylinder(f"{name}_LegU_{a}", (lx + 0.15*math.cos(rad), ly + 0.15*math.sin(rad), pz - 1.4),
            radius=0.12, depth=0.9, vertices=10,
            rotation=(math.radians(20)*math.sin(rad), math.radians(20)*math.cos(rad), 0),
            mat=mats['orange'], collection=col)
        # Knee joint
        knee = create_sphere(f"{name}_Knee_{a}", (lx + 0.35*math.cos(rad), ly + 0.35*math.sin(rad), pz - 1.85),
            radius=0.15, mat=mats['charcoal'], collection=col)
        # Lower segment (vertical, metal grey)
        foot_x = lx + 0.5 * math.cos(rad)
        foot_y = ly + 0.5 * math.sin(rad)
        seg2 = create_cylinder(f"{name}_LegL_{a}", (foot_x, foot_y, pz - 2.35),
            radius=0.1, depth=0.9, vertices=10, mat=mats['metal_grey'], collection=col)
        # Striated disc foot (suction pad)
        foot = create_cylinder(f"{name}_Foot_{a}", (foot_x, foot_y, pz - 2.85),
            radius=0.35, depth=0.15, vertices=24, mat=mats['charcoal_dark'], collection=col)
        foot_pad = create_cylinder(f"{name}_FootPad_{a}", (foot_x, foot_y, pz - 2.95),
            radius=0.28, depth=0.08, vertices=24, mat=mats['orange_dark'], collection=col)

def build_all_pods(mats, col):
    print("Building 6 Spherical Pods...")
    # 3 per side along the spine X; offset to Y sides. Pods sit lower/outboard.
    x_positions = [-4.6, 0.0, 4.6]
    y_offset = 3.9
    pod_z = 1.9
    idx = 1
    for x in x_positions:
        for sy in [-y_offset, y_offset]:
            build_pod(mats, col, f"Pod_{idx}", (x, sy, pod_z))
            idx += 1

# =============================================================
# BUILD: FRONT CRANE ARMS
# =============================================================
def build_crane_arms(mats, col):
    print("Building 2 Front Crane Arms...")
    for sy in [-1.0, 1.0]:
        side = 'L' if sy < 0 else 'R'
        base_x = 6.0
        base_y = sy * 1.3
        # Base pivot mount
        pivot = create_cylinder(f"Crane_{side}_Pivot", (base_x, base_y, 1.6),
            radius=0.35, depth=0.6, vertices=16, rotation=(math.radians(90), 0, 0),
            mat=mats['orange'], collection=col)
        # --- Segment 1: shoulder -> elbow (explicit endpoint math, no gaps) ---
        p_shoulder = Vector((base_x, base_y, 1.6))
        p_elbow = Vector((base_x + 2.3, base_y, 3.05))
        p_wrist = Vector((base_x + 4.6, base_y, 2.15))

        def link_box(nm, pa, pb, half_w, half_h, material):
            """Build a box spanning exactly from pa to pb."""
            d = pb - pa
            length = d.length
            mid = (pa + pb) * 0.5
            pitch = -math.atan2(d.z, math.sqrt(d.x * d.x + d.y * d.y))
            yaw = math.atan2(d.y, d.x)
            return create_box(nm, tuple(mid), (length * 0.5 + half_w * 0.5, half_w, half_h),
                rotation=(0, pitch, yaw), mat=material, collection=col)

        arm1 = link_box(f"Crane_{side}_Arm1", p_shoulder, p_elbow, 0.30, 0.35, mats['orange'])
        # Elbow joint exactly at the shared endpoint
        elbow = create_sphere(f"Crane_{side}_Elbow", tuple(p_elbow),
            radius=0.32, mat=mats['charcoal'], collection=col)
        # Telescopic second segment elbow -> wrist
        arm2 = link_box(f"Crane_{side}_Arm2", p_elbow, p_wrist, 0.22, 0.25, mats['metal_grey'])
        # Telescopic inner rod continuing past the wrist
        d2 = (p_wrist - p_elbow).normalized()
        p_tip = p_wrist + d2 * 0.7
        rod_mid = (p_wrist + p_tip) * 0.5
        rod_pitch = math.atan2(math.sqrt(d2.x**2 + d2.y**2), d2.z)
        rod_yaw = math.atan2(d2.y, d2.x)
        rod = create_cylinder(f"Crane_{side}_Rod", tuple(rod_mid),
            radius=0.11, depth=0.7, vertices=12,
            rotation=(0, rod_pitch, rod_yaw), mat=mats['charcoal_dark'], collection=col)
        # Wrist joint
        wrist = create_sphere(f"Crane_{side}_Wrist", tuple(p_wrist),
            radius=0.24, mat=mats['charcoal'], collection=col)
        # Docking/anchor disc at the very tip, facing along the arm
        disc = create_cylinder(f"Crane_{side}_Disc", tuple(p_tip),
            radius=0.55, depth=0.22, vertices=24,
            rotation=(0, rod_pitch, rod_yaw), mat=mats['orange'], collection=col)
        disc_ring = create_cylinder(f"Crane_{side}_DiscRing", tuple(p_tip + d2 * 0.16),
            radius=0.34, depth=0.16, vertices=24,
            rotation=(0, rod_pitch, rod_yaw), mat=mats['hazard'], collection=col)

# =============================================================
# BUILD: AFT ENGINE BLOCK WITH HEX NOZZLES
# =============================================================
def build_engine(mats, col):
    print("Building Aft Engine Block with 4 Hexagonal Nozzles...")
    # Faceted engine block (charcoal)
    block = create_cylinder("Engine_Block", (-7.3, 0, 1.6), radius=2.0, depth=2.0,
        vertices=8, rotation=(0, math.radians(90), 0), mat=mats['charcoal'], collection=col)
    # Orange trim ribbon
    trim = create_cylinder("Engine_Trim", (-6.5, 0, 1.6), radius=2.05, depth=0.35,
        vertices=8, rotation=(0, math.radians(90), 0), mat=mats['orange'], collection=col)
    # Rear mounting plate
    plate = create_cylinder("Engine_Plate", (-8.3, 0, 1.6), radius=1.9, depth=0.3,
        vertices=8, rotation=(0, math.radians(90), 0), mat=mats['charcoal_dark'], collection=col)

    # 4 hexagonal nozzles arranged in 2x2 on rear face
    nozzle_offsets = [(-0.85, 0.85), (0.85, 0.85), (-0.85, -0.85), (0.85, -0.85)]
    for i, (oy, oz) in enumerate(nozzle_offsets):
        ny = oy
        nz = 1.6 + oz
        # Hex housing
        housing = create_cylinder(f"Nozzle_Housing_{i}", (-8.5, ny, nz),
            radius=0.55, depth=0.7, vertices=6, rotation=(0, math.radians(90), 0),
            mat=mats['charcoal_dark'], collection=col)
        # Orange ribbon around housing
        ribbon = create_cylinder(f"Nozzle_Ribbon_{i}", (-8.35, ny, nz),
            radius=0.58, depth=0.18, vertices=6, rotation=(0, math.radians(90), 0),
            mat=mats['orange'], collection=col)
        # Emissive hexagonal nozzle (warm yellow)
        glow = create_cylinder(f"Nozzle_Glow_{i}", (-8.85, ny, nz),
            radius=0.42, depth=0.3, vertices=6, rotation=(0, math.radians(90), 0),
            mat=mats['nozzle'], collection=col, bevel=False)
        # Bright core
        core = create_cylinder(f"Nozzle_Core_{i}", (-8.95, ny, nz),
            radius=0.22, depth=0.2, vertices=6, rotation=(0, math.radians(90), 0),
            mat=mats['nozzle_core'], collection=col, bevel=False)
        # Exhaust plume extending aft so the glow reads in the silhouette
        plume = create_cone(f"Nozzle_Plume_{i}", (-9.75, ny, nz),
            radius1=0.38, radius2=0.1, depth=1.5, vertices=6,
            rotation=(0, math.radians(-90), 0), mat=mats['nozzle'], collection=col)
        # Real light spill from each nozzle onto the hull
        pl_data = bpy.data.lights.new(name=f"NozzleLight_{i}", type='POINT')
        pl_data.energy = 900.0
        pl_data.color = srgb_to_linear("#FFE066")[:3]
        pl_data.shadow_soft_size = 0.5
        pl_obj = bpy.data.objects.new(f"NozzleLight_{i}", pl_data)
        pl_obj.location = (-9.3, ny, nz)
        col.objects.link(pl_obj)

    # Curved refrigeration tubes over the engine
    for i, oy in enumerate([-1.1, 1.1]):
        for seg in range(3):
            sx = -6.0 - seg * 0.7
            sz = 3.0 - seg * 0.15
            tube = create_cylinder(f"CoolTube_{i}_{seg}", (sx, oy, sz),
                radius=0.09, depth=0.85, vertices=10,
                rotation=(0, math.radians(90 - seg * 20), 0),
                mat=mats['metal_grey'], collection=col)

# =============================================================
# LIGHTING, CAMERA, RENDER
# =============================================================
def setup_lighting(col):
    print("Setting up Studio Lighting...")
    key_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_data.energy = 4.0
    key_data.color = (1.0, 0.96, 0.9)
    key_obj = bpy.data.objects.new("Sun_Key", key_data)
    key_obj.rotation_euler = (math.radians(50), math.radians(15), math.radians(-35))
    col.objects.link(key_obj)

    fill_data = bpy.data.lights.new(name="Fill_Cyan", type='POINT')
    fill_data.energy = 2000.0
    fill_data.color = (0.5, 0.7, 1.0)
    fill_obj = bpy.data.objects.new("Fill_Cyan", fill_data)
    fill_obj.location = (-20.0, 18.0, 12.0)
    col.objects.link(fill_obj)

    rim_data = bpy.data.lights.new(name="Rim_Light", type='POINT')
    rim_data.energy = 4500.0
    rim_data.color = (1.0, 0.9, 0.8)
    rim_obj = bpy.data.objects.new("Rim_Light", rim_data)
    rim_obj.location = (-6.0, 20.0, 16.0)
    col.objects.link(rim_obj)

    # Aft/right kicker so the dark crane arms and engine read against the background
    kick_data = bpy.data.lights.new(name="Kicker_Aft", type='AREA')
    kick_data.energy = 3000.0
    kick_data.size = 8.0
    kick_data.color = (0.7, 0.85, 1.0)
    kick_obj = bpy.data.objects.new("Kicker_Aft", kick_data)
    kick_obj.location = (14.0, 8.0, 6.0)
    kdir = Vector((4.0, 0.0, 2.0)) - kick_obj.location
    kick_obj.rotation_euler = kdir.to_track_quat('-Z', 'Y').to_euler()
    col.objects.link(kick_obj)

    ground_data = bpy.data.lights.new(name="Ground_Bounce", type='POINT')
    ground_data.energy = 800.0
    ground_data.color = (0.6, 0.5, 0.4)
    ground_obj = bpy.data.objects.new("Ground_Bounce", ground_data)
    ground_obj.location = (0.0, -4.0, -1.5)
    col.objects.link(ground_obj)

def setup_camera(col):
    print("Setting up Camera...")
    cam_data = bpy.data.cameras.new(name="Camera_Iso")
    cam_obj = bpy.data.objects.new("Camera_Iso", cam_data)
    cam_obj.location = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    dir_vec = target - cam_obj.location
    rot_quat = dir_vec.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()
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
        bg.inputs['Color'].default_value = srgb_to_linear("#12161A")
        bg.inputs['Strength'].default_value = 0.4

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
    # NOTE: Blender 5.x replaced scene.node_tree with scene.compositing_node_group.
    # Wiring a bare NodeGroupInput->Glare->NodeGroupOutput there yields a fully
    # BLACK frame (the group gets no render-layer input), so the compositor glare
    # is only enabled on the legacy API. On 5.x we rely on the emissive nozzle
    # materials plus real point lights for the exhaust glow.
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
        print("Blender 5.x compositor API detected - skipping glare, using emissive + lights.")

# =============================================================
# MAIN
# =============================================================
def main():
    print("=== Starting Asset 21: Sci-Fi Station Character (Modular Pod Station) ===")
    col = clean_scene()
    mats = create_materials()

    build_central_spine(mats, col)
    build_all_pods(mats, col)
    build_crane_arms(mats, col)
    build_engine(mats, col)

    add_world_background()
    setup_lighting(col)
    setup_camera(col)
    configure_render()

    preview_path = r"E:\naves mmo\blender\scifi_station_character_preview.png"
    glb_path = r"E:\naves mmo\client\assets\scifi_station_character.glb"
    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)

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
    print("=== Asset 21 successfully created and exported! ===")

if __name__ == '__main__':
    main()
