import bpy
import bmesh
import math
import mathutils
import os

def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    # Ensure collection exists
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def build_materials():
    materials = {}

    # 1. Industrial Orange Main Hull (#E66827)
    mat_orange = bpy.data.materials.new("Hull_Orange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (0.902, 0.408, 0.153, 1.0)
    bsdf.inputs["Roughness"].default_value = 0.35
    bsdf.inputs["Metallic"].default_value = 0.15
    # Add subtle procedural noise for PBR micro-surface
    tex_noise = nodes.new("ShaderNodeTexNoise")
    tex_noise.inputs["Scale"].default_value = 35.0
    tex_noise.inputs["Detail"].default_value = 5.0
    bump = nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.03
    mat_orange.node_tree.links.new(tex_noise.outputs["Factor"], bump.inputs["Height"])
    mat_orange.node_tree.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    materials["orange"] = mat_orange

    # 2. Dark Metallic Window & Trim (#353A42)
    mat_dark = bpy.data.materials.new("Hull_DarkWindow")
    mat_dark.use_nodes = True
    bsdf_d = mat_dark.node_tree.nodes.get("Principled BSDF")
    bsdf_d.inputs["Base Color"].default_value = (0.208, 0.227, 0.259, 1.0)
    bsdf_d.inputs["Roughness"].default_value = 0.20
    bsdf_d.inputs["Metallic"].default_value = 0.75
    materials["dark"] = mat_dark

    # 3. Steel Lattice Crane Material (#4A505A)
    mat_steel = bpy.data.materials.new("Steel_Lattice")
    mat_steel.use_nodes = True
    bsdf_s = mat_steel.node_tree.nodes.get("Principled BSDF")
    bsdf_s.inputs["Base Color"].default_value = (0.290, 0.314, 0.353, 1.0)
    bsdf_s.inputs["Roughness"].default_value = 0.40
    bsdf_s.inputs["Metallic"].default_value = 0.85
    materials["steel"] = mat_steel

    # 4. Glass Biodome Material (Clear Glass)
    mat_glass = bpy.data.materials.new("Glass_Dome")
    mat_glass.use_nodes = True
    bsdf_g = mat_glass.node_tree.nodes.get("Principled BSDF")
    bsdf_g.inputs["Base Color"].default_value = (0.92, 0.96, 1.0, 1.0)
    bsdf_g.inputs["Roughness"].default_value = 0.05
    bsdf_g.inputs["IOR"].default_value = 1.45
    bsdf_g.inputs["Transmission Weight"].default_value = 0.85
    bsdf_g.inputs["Alpha"].default_value = 0.35
    mat_glass.blend_method = 'BLEND' if hasattr(mat_glass, 'blend_method') else 'OPAQUE'
    materials["glass"] = mat_glass

    # 5. Biodome Vegetation Green (#4B8B44)
    mat_veg = bpy.data.materials.new("Biodome_Foliage")
    mat_veg.use_nodes = True
    bsdf_v = mat_veg.node_tree.nodes.get("Principled BSDF")
    bsdf_v.inputs["Base Color"].default_value = (0.294, 0.545, 0.267, 1.0)
    bsdf_v.inputs["Roughness"].default_value = 0.65
    bsdf_v.inputs["Metallic"].default_value = 0.0
    materials["vegetation"] = mat_veg

    # 6. Soil / Path Dirt (#3D2E1E)
    mat_soil = bpy.data.materials.new("Biodome_Soil")
    mat_soil.use_nodes = True
    bsdf_so = mat_soil.node_tree.nodes.get("Principled BSDF")
    bsdf_so.inputs["Base Color"].default_value = (0.239, 0.180, 0.118, 1.0)
    bsdf_so.inputs["Roughness"].default_value = 0.85
    materials["soil"] = mat_soil

    # 7. Procedural 45 deg Hazard Stripe (#F3B319 / #1E1E1E)
    mat_hazard = bpy.data.materials.new("Hazard_Stripes")
    mat_hazard.use_nodes = True
    t_h = mat_hazard.node_tree
    b_h = t_h.nodes.get("Principled BSDF")
    tc_h = t_h.nodes.new("ShaderNodeTexCoord")
    map_h = t_h.nodes.new("ShaderNodeMapping")
    map_h.inputs["Rotation"].default_value = (0, 0, math.radians(45.0))
    map_h.inputs["Scale"].default_value = (5.0, 5.0, 5.0)
    wave_h = t_h.nodes.new("ShaderNodeTexWave")
    wave_h.wave_type = 'BANDS'
    wave_h.bands_direction = 'X'
    wave_h.inputs["Scale"].default_value = 4.0
    cramp_h = t_h.nodes.new("ShaderNodeValToRGB")
    cramp_h.color_ramp.interpolation = 'CONSTANT'
    cramp_h.color_ramp.elements[0].position = 0.0
    cramp_h.color_ramp.elements[0].color = (0.953, 0.702, 0.098, 1.0) # Yellow #F3B319
    cramp_h.color_ramp.elements.new(0.5)
    cramp_h.color_ramp.elements[1].color = (0.118, 0.118, 0.118, 1.0) # Black #1E1E1E
    t_h.links.new(tc_h.outputs["Generated"], map_h.inputs["Vector"])
    t_h.links.new(map_h.outputs["Vector"], wave_h.inputs["Vector"])
    t_h.links.new(wave_h.outputs["Color"], cramp_h.inputs["Fac"])
    t_h.links.new(cramp_h.outputs["Color"], b_h.inputs["Base Color"])
    b_h.inputs["Roughness"].default_value = 0.4
    materials["hazard"] = mat_hazard

    # 8. Thruster Incandescent Glow (#FFBF35, Strength 12.0)
    mat_glow = bpy.data.materials.new("Thruster_Glow")
    mat_glow.use_nodes = True
    b_g = mat_glow.node_tree.nodes.get("Principled BSDF")
    b_g.inputs["Base Color"].default_value = (1.0, 0.749, 0.208, 1.0)
    b_g.inputs["Emission Color"].default_value = (1.0, 0.749, 0.208, 1.0)
    b_g.inputs["Emission Strength"].default_value = 15.0
    materials["glow"] = mat_glow

    # 9. Cyan Core Reactor Glow
    mat_core = bpy.data.materials.new("Reactor_Core_Glow")
    mat_core.use_nodes = True
    b_c = mat_core.node_tree.nodes.get("Principled BSDF")
    b_c.inputs["Base Color"].default_value = (0.2, 0.8, 1.0, 1.0)
    b_c.inputs["Emission Color"].default_value = (0.2, 0.8, 1.0, 1.0)
    b_c.inputs["Emission Strength"].default_value = 10.0
    materials["core_glow"] = mat_core

    # 10. Dock Signal Lights (Cyan / Green / White)
    mat_beacon = bpy.data.materials.new("Dock_Beacon")
    mat_beacon.use_nodes = True
    b_b = mat_beacon.node_tree.nodes.get("Principled BSDF")
    b_b.inputs["Base Color"].default_value = (0.2, 0.9, 0.95, 1.0)
    b_b.inputs["Emission Color"].default_value = (0.2, 0.9, 0.95, 1.0)
    b_b.inputs["Emission Strength"].default_value = 8.0
    materials["beacon"] = mat_beacon

    return materials

def apply_bevel_and_normals(obj, width=0.04, segments=3):
    if obj and obj.type == 'MESH':
        bev = obj.modifiers.new(name="Bevel", type='BEVEL')
        bev.width = width
        bev.segments = segments
        bev.limit_method = 'ANGLE'
        bev.angle_limit = math.radians(35.0)
        bev.use_clamp_overlap = True
        
        wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn.keep_sharp = True

def create_hexagonal_cylinder(name, radius, height, location, rotation=(0,0,0), material=None):
    bpy.ops.mesh.primitive_cylinder_add(
        vertices=6,
        radius=radius,
        depth=height,
        location=location,
        rotation=rotation
    )
    obj = bpy.context.active_object
    obj.name = name
    if material:
        obj.data.materials.append(material)
    return obj

def build_saucer_hull(mats):
    # --- Level 1: Lower Saucer Disc ---
    # Cylinder base with tapered rim
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=12.5, depth=2.6, location=(0,0,1.3))
    lower_hull = bpy.context.active_object
    lower_hull.name = "Saucer_Lower_Hull"
    lower_hull.data.materials.append(mats["orange"])

    # Bevel the top & bottom edges of lower hull via bmesh scaling rim
    bm = bmesh.new()
    bm.from_mesh(lower_hull.data)
    for v in bm.verts:
        if abs(v.co.z - 2.6) < 0.1:
            v.co.x *= 0.94
            v.co.y *= 0.94
        elif abs(v.co.z) < 0.1:
            v.co.x *= 0.88
            v.co.y *= 0.88
    bm.to_mesh(lower_hull.data)
    bm.free()

    # --- Underside Central Hub ---
    bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=7.5, depth=1.2, location=(0,0,-0.4))
    under_hub = bpy.context.active_object
    under_hub.name = "Saucer_Underside_Hub"
    under_hub.data.materials.append(mats["dark"])

    # --- Level 2: Upper Saucer Disc ---
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=8.8, depth=2.2, location=(0,0,3.7))
    upper_hull = bpy.context.active_object
    upper_hull.name = "Saucer_Upper_Hull"
    upper_hull.data.materials.append(mats["orange"])

    bm = bmesh.new()
    bm.from_mesh(upper_hull.data)
    for v in bm.verts:
        if v.co.z > 3.7:
            v.co.x *= 0.90
            v.co.y *= 0.90
    bm.to_mesh(upper_hull.data)
    bm.free()

    # --- Window Band Ring around Upper Saucer ---
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=8.95, depth=0.75, location=(0,0,3.65))
    win_band = bpy.context.active_object
    win_band.name = "Window_Band"
    win_band.data.materials.append(mats["dark"])

    # Window trim rings (top and bottom lip)
    bpy.ops.mesh.primitive_torus_add(major_radius=8.96, minor_radius=0.08, location=(0,0,4.05))
    trim1 = bpy.context.active_object
    trim1.data.materials.append(mats["dark"])

    bpy.ops.mesh.primitive_torus_add(major_radius=8.96, minor_radius=0.08, location=(0,0,3.25))
    trim2 = bpy.context.active_object
    trim2.data.materials.append(mats["dark"])

    # --- Central Reactor Dome ---
    bpy.ops.mesh.primitive_uv_sphere_add(segments=48, ring_count=24, radius=4.2, location=(0,0,4.8))
    dome = bpy.context.active_object
    dome.name = "Reactor_Dome"
    dome.scale = (1.0, 1.0, 0.55)
    dome.data.materials.append(mats["orange"])

    # Dome Top Glowing Core Cap
    bpy.ops.mesh.primitive_cylinder_add(vertices=36, radius=1.8, depth=0.4, location=(0,0,6.95))
    core_cap = bpy.context.active_object
    core_cap.name = "Reactor_Core_Cap"
    core_cap.data.materials.append(mats["core_glow"])

    # Radiator Fins radiating on Reactor Dome
    for i in range(12):
        angle = i * (2.0 * math.pi / 12.0)
        fx = math.cos(angle) * 3.2
        fy = math.sin(angle) * 3.2
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(fx, fy, 6.0))
        fin = bpy.context.active_object
        fin.scale = (0.12, 0.9, 0.45)
        fin.rotation_euler = (0, 0, angle + math.pi/2)
        fin.data.materials.append(mats["dark"])

    apply_bevel_and_normals(lower_hull, 0.05, 3)
    apply_bevel_and_normals(upper_hull, 0.04, 3)

def build_biodomes(mats):
    # 4 Biodomes in 4 quadrants
    coords = [
        (6.2, 6.2),
        (-6.2, 6.2),
        (-6.2, -6.2),
        (6.2, -6.2)
    ]

    for idx, (bx, by) in enumerate(coords):
        dome_z = -2.8

        # --- Glass Hemispherical Dome ---
        bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=2.3, location=(bx, by, dome_z))
        g_dome = bpy.context.active_object
        g_dome.name = f"Biodome_Glass_{idx+1}"
        # Flatten bottom half to make hemisphere pointing down
        bm = bmesh.new()
        bm.from_mesh(g_dome.data)
        for v in bm.verts:
            if v.co.z > dome_z:
                v.co.z = dome_z + (dome_z - v.co.z) * 0.1 # invert / flatten top attachment
        bm.to_mesh(g_dome.data)
        bm.free()
        g_dome.data.materials.append(mats["glass"])

        # --- Dome Steel Ring Frame ---
        bpy.ops.mesh.primitive_torus_add(major_radius=2.32, minor_radius=0.08, location=(bx, by, dome_z + 0.1))
        ring = bpy.context.active_object
        ring.data.materials.append(mats["steel"])

        # Vertical Frame Ribs (4 per dome)
        for r in range(4):
            r_angle = r * (math.pi / 4.0)
            bpy.ops.mesh.primitive_torus_add(major_radius=2.31, minor_radius=0.04, location=(bx, by, dome_z))
            rib = bpy.context.active_object
            rib.rotation_euler = (math.radians(90.0), 0, r_angle)
            rib.data.materials.append(mats["steel"])

        # --- Interior Soil Mound & Lush Foliage ---
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=2.0, depth=0.6, location=(bx, by, dome_z + 0.3))
        soil = bpy.context.active_object
        soil.data.materials.append(mats["soil"])

        # Green Canopy Trees / Bush Clusters
        for b in range(7):
            bg_angle = b * (2.0 * math.pi / 7.0)
            dist = 0.7 + (b % 3) * 0.4
            px = bx + math.cos(bg_angle) * dist
            py = by + math.sin(bg_angle) * dist
            pz = dome_z - 0.3 - (b % 2) * 0.2

            bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=0.55 + (b % 3)*0.15, location=(px, py, pz))
            foliage = bpy.context.active_object
            foliage.data.materials.append(mats["vegetation"])

        # --- Interior Warm Lighting ---
        light_data = bpy.data.lights.new(name=f"Biodome_Light_{idx+1}", type='POINT')
        light_data.energy = 45.0
        light_data.color = (1.0, 0.92, 0.78)
        light_data.shadow_soft_size = 0.5
        light_obj = bpy.data.objects.new(name=f"Biodome_Light_{idx+1}", object_data=light_data)
        light_obj.location = (bx, by, dome_z - 0.2)
        bpy.context.scene.collection.objects.link(light_obj)

        # --- Steel Suspension Trusses & Coolant Pipes ---
        # 3 strut arms linking dome frame to saucer underside hub
        for s in range(3):
            s_angle = s * (2.0 * math.pi / 3.0) + (idx * 0.5)
            sx = bx + math.cos(s_angle) * 1.8
            sy = by + math.sin(s_angle) * 1.8
            sz = dome_z + 0.2

            # Arm pointing toward center hull (0,0,-0.2)
            target = mathutils.Vector((0, 0, -0.2))
            start = mathutils.Vector((sx, sy, sz))
            vec = target - start
            length = vec.length
            mid = (start + target) * 0.5

            bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.09, depth=length, location=mid)
            strut = bpy.context.active_object
            strut.data.materials.append(mats["steel"])
            strut.rotation_euler = vec.to_track_quat('-Z', 'Y').to_euler()

def build_front_hazard_ramp(mats):
    # Front is along +Y direction
    # Docking pier platform from Y = 11.5 to Y = 18.5, Z = 1.0, Width = 6.4
    pier_loc = (0, 15.0, 1.0)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=pier_loc)
    pier = bpy.context.active_object
    pier.name = "Docking_Pier_Platform"
    pier.scale = (6.4, 7.0, 0.6)
    pier.data.materials.append(mats["dark"])
    apply_bevel_and_normals(pier, 0.04, 3)

    # Extendable folding ramp tongue extending further forward
    ramp_loc = (0, 19.5, 0.7)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=ramp_loc)
    ramp = bpy.context.active_object
    ramp.name = "Folding_Ramp_Tongue"
    ramp.scale = (5.2, 3.0, 0.35)
    ramp.rotation_euler = (math.radians(-8.0), 0, 0)
    ramp.data.materials.append(mats["orange"])
    apply_bevel_and_normals(ramp, 0.03, 3)

    # --- Docking Gate Arch with 45 deg Hazard Stripes ---
    # Framing arch at Y = 12.0
    # Left pillar
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-3.2, 12.2, 2.8))
    p_left = bpy.context.active_object
    p_left.scale = (0.7, 0.7, 3.0)
    p_left.data.materials.append(mats["hazard"])

    # Right pillar
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(3.2, 12.2, 2.8))
    p_right = bpy.context.active_object
    p_right.scale = (0.7, 0.7, 3.0)
    p_right.data.materials.append(mats["hazard"])

    # Arch crossbeam
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 12.2, 4.4))
    beam = bpy.context.active_object
    beam.scale = (7.1, 0.75, 0.7)
    beam.data.materials.append(mats["hazard"])

    # Docking signal beacon lights on arch corners
    for bx in [-3.2, 3.2]:
        bpy.ops.mesh.primitive_uv_sphere_add(radius=0.25, location=(bx, 12.6, 4.6))
        beacon = bpy.context.active_object
        beacon.data.materials.append(mats["beacon"])

        b_light = bpy.data.lights.new(name="Beacon_Light", type='POINT')
        b_light.energy = 25.0
        b_light.color = (0.2, 0.9, 1.0)
        b_obj = bpy.data.objects.new(name="Beacon_Light", object_data=b_light)
        b_obj.location = (bx, 12.6, 4.6)
        bpy.context.scene.collection.objects.link(b_obj)

def build_stern_engine_block(mats):
    # Stern is along -Y direction
    # Armored housing block from Y = -11.0 to Y = -16.0
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -13.5, 1.8))
    housing = bpy.context.active_object
    housing.name = "Stern_Engine_Housing"
    housing.scale = (8.0, 5.0, 3.2)
    housing.data.materials.append(mats["orange"])
    apply_bevel_and_normals(housing, 0.05, 3)

    # Armored Aft Face Plate
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -16.05, 1.8))
    plate = bpy.context.active_object
    plate.name = "Engine_Aft_Face"
    plate.scale = (7.6, 0.4, 3.0)
    plate.data.materials.append(mats["dark"])

    # --- 5 Hexagonal Engine Exhaust Nozzles ---
    # Nozzle layout on aft face (Y = -16.2):
    # 1 Large central nozzle + 4 smaller corner nozzles
    nozzles_data = [
        # (name, radius, height, location)
        ("Central_Hex_Thruster", 1.45, 1.2, (0, -16.5, 1.8)),
        ("TopLeft_Hex_Thruster", 0.85, 0.9, (-2.5, -16.4, 2.7)),
        ("TopRight_Hex_Thruster", 0.85, 0.9, (2.5, -16.4, 2.7)),
        ("BotLeft_Hex_Thruster", 0.85, 0.9, (-2.5, -16.4, 0.9)),
        ("BotRight_Hex_Thruster", 0.85, 0.9, (2.5, -16.4, 0.9)),
    ]

    for name, rad, dep, loc in nozzles_data:
        # Outer Metallic Hex Nozzle
        nozzle = create_hexagonal_cylinder(
            name=f"{name}_Outer",
            radius=rad,
            height=dep,
            location=loc,
            rotation=(math.radians(90.0), 0, 0),
            material=mats["dark"]
        )
        apply_bevel_and_normals(nozzle, 0.03, 3)

        # Inner Glowing Incandescent Core
        core = create_hexagonal_cylinder(
            name=f"{name}_InnerCore",
            radius=rad * 0.75,
            height=dep * 0.85,
            location=(loc[0], loc[1] + 0.1, loc[2]),
            rotation=(math.radians(90.0), 0, 0),
            material=mats["glow"]
        )

        # Point Light inside thruster nozzle pointing backward (-Y)
        p_data = bpy.data.lights.new(name=f"Thruster_Light_{name}", type='POINT')
        p_data.energy = 180.0 if "Central" in name else 80.0
        p_data.color = (1.0, 0.72, 0.20) # Warm yellow/amber (#FFBF35)
        p_data.shadow_soft_size = 0.4
        p_obj = bpy.data.objects.new(name=f"Thruster_Light_{name}", object_data=p_data)
        p_obj.location = (loc[0], loc[1] - 0.5, loc[2])
        bpy.context.scene.collection.objects.link(p_obj)

def build_lattice_crane(name, location, rotation_z, mats):
    # Crane assembly group
    # Base turntable mount
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.95, depth=0.6, location=location)
    base = bpy.context.active_object
    base.name = f"{name}_Base"
    base.data.materials.append(mats["steel"])

    # Lattice Jib Boom setup
    boom_len = 5.8
    # Main boom rotated outwards
    angle_rad = math.radians(rotation_z)
    dx = math.cos(angle_rad)
    dy = math.sin(angle_rad)

    start_pos = mathutils.Vector(location) + mathutils.Vector((0, 0, 0.4))
    end_pos = start_pos + mathutils.Vector((dx * boom_len, dy * boom_len, 2.2))
    mid_pos = (start_pos + end_pos) * 0.5

    vec = end_pos - start_pos
    length = vec.length

    # Main structural tubular chords (4 chords creating rectangular truss profile)
    for off_x, off_z in [(-0.22, -0.22), (0.22, -0.22), (-0.22, 0.22), (0.22, 0.22)]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.045, depth=length, location=mid_pos + mathutils.Vector((off_x, 0, off_z)))
        chord = bpy.context.active_object
        chord.data.materials.append(mats["steel"])
        chord.rotation_euler = vec.to_track_quat('-Z', 'Y').to_euler()

    # Diagonal Cross-bracing Members along boom
    num_bays = 6
    for i in range(num_bays):
        t1 = i / num_bays
        t2 = (i + 1) / num_bays
        p1 = start_pos.lerp(end_pos, t1)
        p2 = start_pos.lerp(end_pos, t2)

        # Cross brace 1
        b_vec = p2 - p1
        b_mid = (p1 + p2) * 0.5
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.03, depth=b_vec.length, location=b_mid)
        brace = bpy.context.active_object
        brace.data.materials.append(mats["steel"])
        brace.rotation_euler = b_vec.to_track_quat('-Z', 'Y').to_euler()

    # Winch drum & Pulley tip
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.35, depth=0.5, location=start_pos + mathutils.Vector((0,0,0.3)))
    winch = bpy.context.active_object
    winch.data.materials.append(mats["dark"])

    # Cable line hanging down from tip
    bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.018, depth=2.8, location=end_pos - mathutils.Vector((0, 0, 1.4)))
    cable = bpy.context.active_object
    cable.data.materials.append(mats["steel"])

    # Cargo Hook assembly
    bpy.ops.mesh.primitive_torus_add(major_radius=0.22, minor_radius=0.05, location=end_pos - mathutils.Vector((0, 0, 2.8)))
    hook = bpy.context.active_object
    hook.data.materials.append(mats["steel"])

def build_crane_trio(mats):
    # 3 Lattice Cranes distributed along perimeter rim of lower saucer
    # Radius ~ 12.0m, avoiding front dock (+Y, ~90 deg) and rear thruster (-Y, ~270 deg)
    # Positions: 35° (Starboard Bow), 180° (Portside Flank), 325° (Starboard Stern)
    cranes = [
        ("Lattice_Crane_1", (11.5 * math.cos(math.radians(35.0)), 11.5 * math.sin(math.radians(35.0)), 2.6), 35.0),
        ("Lattice_Crane_2", (11.5 * math.cos(math.radians(180.0)), 11.5 * math.sin(math.radians(180.0)), 2.6), 180.0),
        ("Lattice_Crane_3", (11.5 * math.cos(math.radians(325.0)), 11.5 * math.sin(math.radians(325.0)), 2.6), 325.0),
    ]

    for name, loc, rot_z in cranes:
        build_lattice_crane(name, loc, rot_z, mats)

def setup_lighting_and_world():
    scene = bpy.context.scene
    scene.use_nodes = True
    
    # Set world dark studio background color
    if scene.world is None:
        scene.world = bpy.data.worlds.new("Studio_World")
    scene.world.use_nodes = True
    bg_node = scene.world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs["Color"].default_value = (0.04, 0.05, 0.07, 1.0)
        bg_node.inputs["Strength"].default_value = 0.8

    # 1. Key Sun Light (Warm White)
    key_light_data = bpy.data.lights.new(name="Key_Sun", type='SUN')
    key_light_data.energy = 4.8
    key_light_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new(name="Key_Sun", object_data=key_light_data)
    key_obj.location = (20.0, -20.0, 30.0)
    key_obj.rotation_euler = (math.radians(45.0), math.radians(15.0), math.radians(-30.0))
    scene.collection.objects.link(key_obj)

    # 2. Fill Sun Light (Cool Sky Light)
    fill_light_data = bpy.data.lights.new(name="Fill_Sun", type='SUN')
    fill_light_data.energy = 2.2
    fill_light_data.color = (0.65, 0.80, 1.0)
    fill_obj = bpy.data.objects.new(name="Fill_Sun", object_data=fill_light_data)
    fill_obj.location = (-25.0, 20.0, 15.0)
    fill_obj.rotation_euler = (math.radians(60.0), math.radians(-30.0), math.radians(120.0))
    scene.collection.objects.link(fill_obj)

    # 3. Rim Sun Light (High Backlight Kick)
    rim_light_data = bpy.data.lights.new(name="Rim_Sun", type='SUN')
    rim_light_data.energy = 3.5
    rim_light_data.color = (1.0, 0.90, 0.80)
    rim_obj = bpy.data.objects.new(name="Rim_Sun", object_data=rim_light_data)
    rim_obj.location = (-15.0, 30.0, 25.0)
    rim_obj.rotation_euler = (math.radians(50.0), math.radians(40.0), math.radians(160.0))
    scene.collection.objects.link(rim_obj)

def setup_camera():
    # Camera 3/4 isometric positioning at (28.0, -34.0, 22.0) pointing to (0.0, 0.0, 3.0)
    cam_loc = mathutils.Vector((28.0, -34.0, 22.0))
    target_loc = mathutils.Vector((0.0, 0.0, 3.0))

    cam_data = bpy.data.cameras.new("Studio_Camera")
    cam_data.lens = 55.0
    cam_obj = bpy.data.objects.new("Studio_Camera", cam_data)
    cam_obj.location = cam_loc

    direction = target_loc - cam_loc
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()

    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

def configure_render(render_path):
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    
    # High-quality rendering settings
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.filepath = render_path
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

    scene.cycles.device = 'CPU'
    scene.cycles.samples = 64
    scene.cycles.use_denoising = True

def main():
    glb_output_path = r"E:\naves mmo\client\assets\cloud_city_character.glb"
    png_output_path = r"E:\naves mmo\blender\cloud_city_character_preview.png"

    os.makedirs(os.path.dirname(glb_output_path), exist_ok=True)
    os.makedirs(os.path.dirname(png_output_path), exist_ok=True)

    print("--- Resetting Scene ---")
    reset_scene()

    print("--- Building Materials ---")
    mats = build_materials()

    print("--- Modeling Saucer Hull ---")
    build_saucer_hull(mats)

    print("--- Modeling 4 Suspended Biodomes ---")
    build_biodomes(mats)

    print("--- Modeling Front Hazard Docking Ramp ---")
    build_front_hazard_ramp(mats)

    print("--- Modeling Stern Thruster Block ---")
    build_stern_engine_block(mats)

    print("--- Modeling 3 Perimeter Lattice Cranes ---")
    build_crane_trio(mats)

    print("--- Setting Up Studio Lighting ---")
    setup_lighting_and_world()

    print("--- Setting Up Camera ---")
    setup_camera()

    print("--- Exporting GLB ---")
    bpy.ops.export_scene.gltf(
        filepath=glb_output_path,
        export_format='GLB',
        export_apply=True,
        export_cameras=False,
        export_lights=False
    )
    print(f"Exported GLB successfully to {glb_output_path}")

    print("--- Rendering Studio Preview PNG ---")
    configure_render(png_output_path)
    bpy.ops.render.render(write_still=True)
    print(f"Rendered preview PNG successfully to {png_output_path}")

if __name__ == "__main__":
    main()
