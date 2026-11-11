import bpy
import math
import os
import mathutils

def hex_to_rgba(hex_str, alpha=1.0):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    
    def to_linear(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    
    return (to_linear(r), to_linear(g), to_linear(b), alpha)

def setup_materials():
    materials = {}
    
    # 1. Industrial Orange (#D8581C)
    mat_orange = bpy.data.materials.new("Mat_Orange")
    mat_orange.use_nodes = True
    bsdf_o = mat_orange.node_tree.nodes.get("Principled BSDF")
    bsdf_o.inputs["Base Color"].default_value = hex_to_rgba("D8581C")
    bsdf_o.inputs["Metallic"].default_value = 0.15
    bsdf_o.inputs["Roughness"].default_value = 0.35
    materials["orange"] = mat_orange

    # 2. Graphite Chassis (#2B2E34)
    mat_graphite = bpy.data.materials.new("Mat_Graphite")
    mat_graphite.use_nodes = True
    bsdf_g = mat_graphite.node_tree.nodes.get("Principled BSDF")
    bsdf_g.inputs["Base Color"].default_value = hex_to_rgba("2B2E34")
    bsdf_g.inputs["Metallic"].default_value = 0.80
    bsdf_g.inputs["Roughness"].default_value = 0.55
    materials["graphite"] = mat_graphite

    # 3. Steel Frame (#484C54)
    mat_steel = bpy.data.materials.new("Mat_Steel")
    mat_steel.use_nodes = True
    bsdf_s = mat_steel.node_tree.nodes.get("Principled BSDF")
    bsdf_s.inputs["Base Color"].default_value = hex_to_rgba("484C54")
    bsdf_s.inputs["Metallic"].default_value = 0.90
    bsdf_s.inputs["Roughness"].default_value = 0.38
    materials["steel"] = mat_steel

    # 4. Hazard Stripes (#F3B219 / Black)
    mat_hazard = bpy.data.materials.new("Mat_Hazard")
    mat_hazard.use_nodes = True
    nodes_h = mat_hazard.node_tree.nodes
    links_h = mat_hazard.node_tree.links
    bsdf_h = nodes_h.get("Principled BSDF")
    
    # Procedural 45-degree yellow/black hazard stripes
    tex_coord = nodes_h.new("ShaderNodeTexCoord")
    mapping = nodes_h.new("ShaderNodeMapping")
    mapping.inputs["Rotation"].default_value[2] = math.radians(45.0)
    mapping.inputs["Scale"].default_value[0] = 8.0
    
    wave = nodes_h.new("ShaderNodeTexWave")
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    if "Distortion" in wave.inputs:
        wave.inputs["Distortion"].default_value = 0.0
    
    color_ramp = nodes_h.new("ShaderNodeValToRGB")
    color_ramp.color_ramp.interpolation = 'CONSTANT'
    color_ramp.color_ramp.elements[0].position = 0.5
    color_ramp.color_ramp.elements[0].color = hex_to_rgba("1A1A1A")
    color_ramp.color_ramp.elements[1].position = 0.5
    color_ramp.color_ramp.elements[1].color = hex_to_rgba("F3B219")
    
    links_h.new(tex_coord.outputs["Object"], mapping.inputs["Vector"])
    links_h.new(mapping.outputs["Vector"], wave.inputs["Vector"])
    links_h.new(wave.outputs["Color"], color_ramp.inputs["Factor"])
    links_h.new(color_ramp.outputs["Color"], bsdf_h.inputs["Base Color"])
    bsdf_h.inputs["Roughness"].default_value = 0.40
    materials["hazard"] = mat_hazard

    # 5. Glass Mirador (#3A5A6D)
    mat_glass = bpy.data.materials.new("Mat_Glass")
    mat_glass.use_nodes = True
    bsdf_gl = mat_glass.node_tree.nodes.get("Principled BSDF")
    bsdf_gl.inputs["Base Color"].default_value = hex_to_rgba("3A5A6D")
    bsdf_gl.inputs["Metallic"].default_value = 0.1
    bsdf_gl.inputs["Roughness"].default_value = 0.05
    if "Transmission Weight" in bsdf_gl.inputs:
        bsdf_gl.inputs["Transmission Weight"].default_value = 0.7
    if "Emission Color" in bsdf_gl.inputs:
        bsdf_gl.inputs["Emission Color"].default_value = hex_to_rgba("1A4A6D")
    if "Emission Strength" in bsdf_gl.inputs:
        bsdf_gl.inputs["Emission Strength"].default_value = 1.5
    materials["glass"] = mat_glass

    # 6. Thruster Emissive (#FFA000)
    mat_emissive = bpy.data.materials.new("Mat_Thruster_Emissive")
    mat_emissive.use_nodes = True
    bsdf_e = mat_emissive.node_tree.nodes.get("Principled BSDF")
    em_color = hex_to_rgba("FFA000")
    bsdf_e.inputs["Base Color"].default_value = em_color
    if "Emission Color" in bsdf_e.inputs:
        bsdf_e.inputs["Emission Color"].default_value = em_color
    if "Emission Strength" in bsdf_e.inputs:
        bsdf_e.inputs["Emission Strength"].default_value = 6.0
    materials["emissive"] = mat_emissive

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

# ----------------------------------------------------
# GEOMETRY CREATION HELPERS
# ----------------------------------------------------

def create_sphere_module(name, loc, radius, mats):
    """Creates a habitat sphere module with recessed graphite equatorial belt and hatches."""
    # Main outer sphere
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=32, radius=radius, location=loc)
    sphere = bpy.context.active_object
    sphere.name = name
    add_smooth(sphere)
    assign_material(sphere, mats["orange"])
    apply_bevel_and_normals(sphere, width=0.03, segments=3)
    
    # Equatorial Belt Ring
    bpy.ops.mesh.primitive_cylinder_add(radius=radius * 1.01, depth=radius * 0.22, vertices=48, location=loc)
    belt = bpy.context.active_object
    belt.name = f"{name}_Equatorial_Belt"
    add_smooth(belt)
    assign_material(belt, mats["graphite"])
    apply_bevel_and_normals(belt, width=0.02, segments=2)
    
    # Circular Maintenance Hatches on outer faces of the belt
    angles = [0, math.pi/2, math.pi, 3*math.pi/2]
    for idx, angle in enumerate(angles):
        hx = loc[0] + (radius * 1.015) * math.cos(angle)
        hy = loc[1] + (radius * 1.015) * math.sin(angle)
        hz = loc[2]
        
        bpy.ops.mesh.primitive_cylinder_add(radius=radius * 0.12, depth=0.1, vertices=24, location=(hx, hy, hz))
        hatch_frame = bpy.context.active_object
        hatch_frame.name = f"{name}_Hatch_Frame_{idx}"
        hatch_frame.rotation_euler = (0, math.pi/2, angle)
        add_smooth(hatch_frame)
        assign_material(hatch_frame, mats["steel"])
        
        # Hatch door inner core
        bpy.ops.mesh.primitive_cylinder_add(radius=radius * 0.09, depth=0.12, vertices=24, location=(hx, hy, hz))
        hatch_door = bpy.context.active_object
        hatch_door.name = f"{name}_Hatch_Door_{idx}"
        hatch_door.rotation_euler = (0, math.pi/2, angle)
        add_smooth(hatch_door)
        assign_material(hatch_door, mats["graphite"])

    return sphere

def create_ventral_repulsor_pod(name, loc, size, mats):
    """Creates an anti-gravity repulsor pod attached ventrally."""
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    pod = bpy.context.active_object
    pod.name = name
    pod.scale = (size[0], size[1], size[2])
    bpy.ops.object.transform_apply(scale=True)
    add_smooth(pod)
    assign_material(pod, mats["graphite"])
    apply_bevel_and_normals(pod, width=0.03, segments=3)

    # Orange skid plate accent
    skid_loc = (loc[0], loc[1], loc[2] - size[2]*0.35)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=skid_loc)
    skid = bpy.context.active_object
    skid.name = f"{name}_Skid"
    skid.scale = (size[0]*0.85, size[1]*0.9, size[2]*0.3)
    bpy.ops.object.transform_apply(scale=True)
    add_smooth(skid)
    assign_material(skid, mats["orange"])
    apply_bevel_and_normals(skid, width=0.02, segments=2)

    # Ventral thruster/repulsor emitter grid
    emit_loc = (loc[0], loc[1], loc[2] - size[2]*0.52)
    bpy.ops.mesh.primitive_cylinder_add(radius=min(size[0], size[1])*0.35, depth=0.06, vertices=24, location=emit_loc)
    emit = bpy.context.active_object
    emit.name = f"{name}_Emitter"
    add_smooth(emit)
    assign_material(emit, mats["emissive"])

def build_lattice_bridge(start_y, end_y, width, height, center_z, mats):
    """Creates the structural Steel X-truss lattice bridge with upper and lower walkways."""
    # Main longitudinal tubes (4 parallel corner beams)
    corners = [
        (-width/2, center_z + height/2),
        (width/2, center_z + height/2),
        (-width/2, center_z - height/2),
        (width/2, center_z - height/2)
    ]
    
    length = end_y - start_y
    mid_y = (start_y + end_y) / 2.0
    
    for idx, (cx, cz) in enumerate(corners):
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=length, vertices=16, location=(cx, mid_y, cz))
        beam = bpy.context.active_object
        beam.name = f"Lattice_MainBeam_{idx}"
        beam.rotation_euler = (math.pi/2, 0, 0)
        add_smooth(beam)
        assign_material(beam, mats["steel"])
        apply_bevel_and_normals(beam, width=0.015, segments=2)
        
    # Structural X-Bracing panels along the length
    num_bays = int(length / 2.0)
    bay_len = length / max(num_bays, 1)
    
    for i in range(num_bays):
        y1 = start_y + i * bay_len
        y2 = y1 + bay_len
        ymid = (y1 + y2) / 2.0
        
        # Top & Bottom X-braces
        for z_pos in [center_z + height/2, center_z - height/2]:
            # Diagonal 1
            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=math.sqrt(width**2 + bay_len**2), vertices=12)
            d1 = bpy.context.active_object
            d1.name = f"XBrace_TB_1_{i}"
            d1.location = (0, ymid, z_pos)
            ang = math.atan2(width, bay_len)
            d1.rotation_euler = (0, math.pi/2 - ang, math.pi/2)
            add_smooth(d1)
            assign_material(d1, mats["steel"])
            
            # Diagonal 2
            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=math.sqrt(width**2 + bay_len**2), vertices=12)
            d2 = bpy.context.active_object
            d2.name = f"XBrace_TB_2_{i}"
            d2.location = (0, ymid, z_pos)
            d2.rotation_euler = (0, -(math.pi/2 - ang), math.pi/2)
            add_smooth(d2)
            assign_material(d2, mats["steel"])

        # Side X-braces (Port & Starboard)
        for x_pos in [-width/2, width/2]:
            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=math.sqrt(height**2 + bay_len**2), vertices=12)
            sd1 = bpy.context.active_object
            sd1.name = f"XBrace_Side_1_{i}"
            sd1.location = (x_pos, ymid, center_z)
            ang_s = math.atan2(height, bay_len)
            sd1.rotation_euler = (ang_s, 0, 0)
            add_smooth(sd1)
            assign_material(sd1, mats["steel"])

            bpy.ops.mesh.primitive_cylinder_add(radius=0.06, depth=math.sqrt(height**2 + bay_len**2), vertices=12)
            sd2 = bpy.context.active_object
            sd2.name = f"XBrace_Side_2_{i}"
            sd2.location = (x_pos, ymid, center_z)
            sd2.rotation_euler = (-ang_s, 0, 0)
            add_smooth(sd2)
            assign_material(sd2, mats["steel"])

    # Walkway & Safety Handrails
    for walk_z, name_suffix in [(center_z + height/2 + 0.05, "Upper"), (center_z - height/2 + 0.05, "Lower")]:
        # Walkway Floor Plate
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, mid_y, walk_z))
        floor = bpy.context.active_object
        floor.name = f"Walkway_Floor_{name_suffix}"
        floor.scale = (width * 0.9, length, 0.08)
        bpy.ops.object.transform_apply(scale=True)
        add_smooth(floor)
        assign_material(floor, mats["steel"])
        apply_bevel_and_normals(floor, width=0.02, segments=2)

        # Safety Handrails (Vertical posts + horizontal guardrails)
        rail_num_posts = int(length / 1.5)
        rail_post_step = length / max(rail_num_posts, 1)
        
        for side_x in [-width*0.42, width*0.42]:
            # Continuous Top & Mid Guardrails
            for r_h in [0.85, 0.45]:
                bpy.ops.mesh.primitive_cylinder_add(radius=0.035, depth=length, vertices=12, location=(side_x, mid_y, walk_z + r_h))
                grail = bpy.context.active_object
                grail.name = f"GuardRail_{name_suffix}_{side_x}_{r_h}"
                grail.rotation_euler = (math.pi/2, 0, 0)
                add_smooth(grail)
                assign_material(grail, mats["steel"])
            
            # Vertical Posts
            for p in range(rail_num_posts + 1):
                py = start_y + p * rail_post_step
                bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=0.9, vertices=12, location=(side_x, py, walk_z + 0.45))
                post = bpy.context.active_object
                post.name = f"RailPost_{name_suffix}_{p}"
                add_smooth(post)
                assign_material(post, mats["steel"])

# ----------------------------------------------------
# MAIN BUILD SCENE FUNCTION
# ----------------------------------------------------

def build_colony():
    # Clear existing mesh objects
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(use_global=False)
    
    for block in bpy.data.meshes:
        bpy.data.meshes.remove(block)
    for block in bpy.data.materials:
        bpy.data.materials.remove(block)
    for block in bpy.data.lights:
        bpy.data.lights.remove(block)
    for block in bpy.data.cameras:
        bpy.data.cameras.remove(block)

    mats = setup_materials()

    # 1. MAIN FRONTAL SPHERE
    main_loc = (0.0, -5.8, 0.5)
    main_radius = 3.2
    main_sphere = create_sphere_module("Main_Frontal_Sphere", main_loc, main_radius, mats)

    # Front Circular Mirador Window (facing -Y)
    mirador_loc = (0.0, main_loc[1] - main_radius * 0.98, main_loc[2])
    
    # Outer Hazard Collar Ring
    bpy.ops.mesh.primitive_cylinder_add(radius=1.35, depth=0.35, vertices=48, location=mirador_loc)
    h_ring = bpy.context.active_object
    h_ring.name = "Mirador_Hazard_Ring"
    h_ring.rotation_euler = (math.pi/2, 0, 0)
    add_smooth(h_ring)
    assign_material(h_ring, mats["hazard"])
    apply_bevel_and_normals(h_ring, width=0.04, segments=3)

    # Middle Graphite Ring
    bpy.ops.mesh.primitive_cylinder_add(radius=1.1, depth=0.42, vertices=48, location=mirador_loc)
    g_ring = bpy.context.active_object
    g_ring.name = "Mirador_Graphite_Ring"
    g_ring.rotation_euler = (math.pi/2, 0, 0)
    add_smooth(g_ring)
    assign_material(g_ring, mats["graphite"])

    # Inner Glass Pane
    bpy.ops.mesh.primitive_cylinder_add(radius=0.88, depth=0.45, vertices=48, location=mirador_loc)
    glass_pane = bpy.context.active_object
    glass_pane.name = "Mirador_Glass_Pane"
    glass_pane.rotation_euler = (math.pi/2, 0, 0)
    add_smooth(glass_pane)
    assign_material(glass_pane, mats["glass"])

    # Sensor Hardpoint Probes under Mirador
    for px in [-0.65, 0.65]:
        probe_loc = (px, mirador_loc[1] - 0.2, mirador_loc[2] - 0.7)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=0.9, vertices=16, location=probe_loc)
        probe = bpy.context.active_object
        probe.name = f"Sensor_Probe_{px}"
        probe.rotation_euler = (math.pi/2, 0, 0)
        add_smooth(probe)
        assign_material(probe, mats["steel"])

    # Top Antenna Array on Main Sphere
    antenna_base_loc = (0.0, main_loc[1], main_loc[2] + main_radius * 0.98)
    bpy.ops.mesh.primitive_cylinder_add(radius=0.6, depth=0.25, vertices=8, location=antenna_base_loc)
    ant_base = bpy.context.active_object
    ant_base.name = "Antenna_Base"
    add_smooth(ant_base)
    assign_material(ant_base, mats["graphite"])

    # Central primary antenna mast
    bpy.ops.mesh.primitive_cylinder_add(radius=0.08, depth=2.4, vertices=16, location=(0.0, main_loc[1], antenna_base_loc[2] + 1.2))
    ant_main = bpy.context.active_object
    ant_main.name = "Antenna_Main_Mast"
    add_smooth(ant_main)
    assign_material(ant_main, mats["steel"])

    # Dish Collector Ring on Mast
    bpy.ops.mesh.primitive_torus_add(major_radius=0.4, minor_radius=0.03, location=(0.0, main_loc[1], antenna_base_loc[2] + 1.6))
    ant_dish = bpy.context.active_object
    ant_dish.name = "Antenna_Dish_Ring"
    add_smooth(ant_dish)
    assign_material(ant_dish, mats["steel"])

    # Flanking Antenna Mast 2 & 3
    for ax, ay, ah in [(-0.4, main_loc[1] + 0.2, 1.8), (0.4, main_loc[1] + 0.2, 1.6)]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.04, depth=ah, vertices=12, location=(ax, ay, antenna_base_loc[2] + ah/2))
        ant_sub = bpy.context.active_object
        ant_sub.name = f"Antenna_Sub_{ax}"
        add_smooth(ant_sub)
        assign_material(ant_sub, mats["steel"])

    # Ventral Repulsor Pods under Main Sphere
    create_ventral_repulsor_pod("Repulsor_Main_L", (-1.5, main_loc[1], main_loc[2] - main_radius*0.95), (1.1, 1.8, 0.7), mats)
    create_ventral_repulsor_pod("Repulsor_Main_R", (1.5, main_loc[1], main_loc[2] - main_radius*0.95), (1.1, 1.8, 0.7), mats)

    # 2. CENTRAL OCTAGONAL HUB
    hub_loc = (0.0, 0.0, 0.5)
    bpy.ops.mesh.primitive_cylinder_add(radius=1.8, depth=2.4, vertices=8, location=hub_loc)
    hub = bpy.context.active_object
    hub.name = "Central_Octagonal_Hub"
    add_smooth(hub)
    assign_material(hub, mats["graphite"])
    apply_bevel_and_normals(hub, width=0.04, segments=3)

    # Hub Top Access Hatch
    bpy.ops.mesh.primitive_cylinder_add(radius=0.7, depth=0.15, vertices=16, location=(0.0, 0.0, hub_loc[2] + 1.25))
    hub_hatch = bpy.context.active_object
    hub_hatch.name = "Hub_Top_Hatch"
    add_smooth(hub_hatch)
    assign_material(hub_hatch, mats["steel"])

    # 3. LATTICE BRIDGE
    build_lattice_bridge(start_y=-5.5, end_y=6.2, width=2.4, height=2.2, center_z=0.5, mats=mats)

    # 4. SECONDARY OUTRIGGER SPHERES (4 Habitats)
    sec_radius = 2.2
    sec_positions = [
        ("Port_Front", -5.4, -2.8, 0.5),
        ("Starboard_Front", 5.4, -2.8, 0.5),
        ("Port_Aft", -5.0, 3.8, 0.5),
        ("Starboard_Aft", 5.0, 3.8, 0.5),
    ]

    for name, sx, sy, sz in sec_positions:
        sec_loc = (sx, sy, sz)
        sec_sphere = create_sphere_module(f"Secondary_Sphere_{name}", sec_loc, sec_radius, mats)
        
        # Heavy Structural Connecting Corridors to Central Hub/Spine
        corridor_mid = (sx * 0.5, sy * 0.5, sz)
        corr_len = math.sqrt((sx*0.8)**2 + (sy*0.8)**2)
        corr_angle = math.atan2(sy, sx)
        
        bpy.ops.mesh.primitive_cylinder_add(radius=0.55, depth=corr_len, vertices=24, location=corridor_mid)
        corr = bpy.context.active_object
        corr.name = f"Corridor_{name}"
        corr.rotation_euler = (0, math.pi/2, corr_angle)
        add_smooth(corr)
        assign_material(corr, mats["steel"])
        apply_bevel_and_normals(corr, width=0.02, segments=2)

        # Flange rings on corridor
        for frac in [0.25, 0.75]:
            flange_loc = (sx * frac, sy * frac, sz)
            bpy.ops.mesh.primitive_cylinder_add(radius=0.68, depth=0.12, vertices=24, location=flange_loc)
            flange = bpy.context.active_object
            flange.name = f"Corridor_Flange_{name}_{frac}"
            flange.rotation_euler = (0, math.pi/2, corr_angle)
            add_smooth(flange)
            assign_material(flange, mats["graphite"])

        # Repulsor pod under each secondary sphere
        create_ventral_repulsor_pod(f"Repulsor_{name}", (sx, sy, sz - sec_radius*0.95), (0.9, 1.4, 0.55), mats)

    # 5. AFT PROPULSION & POWER PLANT
    aft_loc = (0.0, 6.6, 0.5)
    
    # Octagonal Bulkhead Plate
    bpy.ops.mesh.primitive_cylinder_add(radius=2.6, depth=0.6, vertices=8, location=aft_loc)
    aft_plate = bpy.context.active_object
    aft_plate.name = "Aft_Octagonal_Bulkhead"
    aft_plate.rotation_euler = (math.pi/2, 0, 0)
    add_smooth(aft_plate)
    assign_material(aft_plate, mats["graphite"])
    apply_bevel_and_normals(aft_plate, width=0.05, segments=3)

    # Hazard stripe trim ring around Aft Bulkhead
    bpy.ops.mesh.primitive_cylinder_add(radius=2.72, depth=0.25, vertices=8, location=aft_loc)
    aft_trim = bpy.context.active_object
    aft_trim.name = "Aft_Hazard_Trim"
    aft_trim.rotation_euler = (math.pi/2, 0, 0)
    add_smooth(aft_trim)
    assign_material(aft_trim, mats["hazard"])

    # 4 Main Thrusters in Diamond / Square Array
    thruster_coords = [
        ("TL", -1.5, 7.3, 1.7),
        ("TR", 1.5, 7.3, 1.7),
        ("BL", -1.5, 7.3, -0.7),
        ("BR", 1.5, 7.3, -0.7),
    ]

    for tname, tx, ty, tz in thruster_coords:
        # Flared Outer Nozzle Housing
        bpy.ops.mesh.primitive_cone_add(radius1=0.7, radius2=0.5, depth=1.3, vertices=32, location=(tx, ty, tz))
        nozzle = bpy.context.active_object
        nozzle.name = f"Thruster_Nozzle_{tname}"
        nozzle.rotation_euler = (math.pi/2, 0, 0)
        add_smooth(nozzle)
        assign_material(nozzle, mats["graphite"])
        apply_bevel_and_normals(nozzle, width=0.03, segments=3)

        # Metallic Rim Collar
        bpy.ops.mesh.primitive_cylinder_add(radius=0.72, depth=0.15, vertices=32, location=(tx, ty + 0.65, tz))
        rim = bpy.context.active_object
        rim.name = f"Thruster_Rim_{tname}"
        rim.rotation_euler = (math.pi/2, 0, 0)
        add_smooth(rim)
        assign_material(rim, mats["steel"])

        # Inner Emissive Glow Core (Disc & Cone)
        bpy.ops.mesh.primitive_cylinder_add(radius=0.55, depth=0.1, vertices=32, location=(tx, ty + 0.6, tz))
        core_disc = bpy.context.active_object
        core_disc.name = f"Thruster_Disc_{tname}"
        core_disc.rotation_euler = (math.pi/2, 0, 0)
        add_smooth(core_disc)
        assign_material(core_disc, mats["emissive"])

        # Glowing Plasma Plume Cone extending aft (+Y)
        bpy.ops.mesh.primitive_cone_add(radius1=0.52, radius2=0.05, depth=2.2, vertices=32, location=(tx, ty + 1.6, tz))
        plume = bpy.context.active_object
        plume.name = f"Thruster_Plume_{tname}"
        plume.rotation_euler = (-math.pi/2, 0, 0)
        add_smooth(plume)
        assign_material(plume, mats["emissive"])

    # 1 Central Ventral Thruster (Vectoring)
    ventral_thruster_loc = (0.0, 7.1, -1.8)
    bpy.ops.mesh.primitive_cone_add(radius1=0.8, radius2=0.55, depth=1.4, vertices=32, location=ventral_thruster_loc)
    v_nozzle = bpy.context.active_object
    v_nozzle.name = "Thruster_Ventral_Main"
    v_nozzle.rotation_euler = (math.pi/2 + math.radians(15.0), 0, 0)
    add_smooth(v_nozzle)
    assign_material(v_nozzle, mats["graphite"])
    apply_bevel_and_normals(v_nozzle, width=0.03, segments=3)

    # Ventral Emissive Disc & Plume Cone
    bpy.ops.mesh.primitive_cylinder_add(radius=0.65, depth=0.1, vertices=32, location=(0.0, 7.6, -1.85))
    v_disc = bpy.context.active_object
    v_disc.name = "Thruster_Ventral_Disc"
    v_disc.rotation_euler = (math.pi/2 + math.radians(15.0), 0, 0)
    add_smooth(v_disc)
    assign_material(v_disc, mats["emissive"])

    bpy.ops.mesh.primitive_cone_add(radius1=0.6, radius2=0.05, depth=2.4, vertices=32, location=(0.0, 8.6, -2.1))
    v_plume = bpy.context.active_object
    v_plume.name = "Thruster_Ventral_Plume"
    v_plume.rotation_euler = (-math.pi/2 + math.radians(15.0), 0, 0)
    add_smooth(v_plume)
    assign_material(v_plume, mats["emissive"])

    # Heavy Fuel Conduit / Hydraulic Lines
    for side in [-1, 1]:
        bpy.ops.mesh.primitive_cylinder_add(radius=0.12, depth=3.2, vertices=16, location=(side * 1.8, 5.2, 1.4))
        conduit = bpy.context.active_object
        conduit.name = f"Fuel_Conduit_{side}"
        conduit.rotation_euler = (math.radians(35.0), math.radians(side * 20.0), 0)
        add_smooth(conduit)
        assign_material(conduit, mats["steel"])

    # ----------------------------------------------------
    # LIGHTING & ENVIRONMENT
    # ----------------------------------------------------
    
    # World Background Color
    world = bpy.data.worlds.new("Studio_World")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = (0.04, 0.05, 0.07, 1.0)
    bg.inputs["Strength"].default_value = 0.8
    bpy.context.scene.world = world

    # Key Light (Warm Key)
    key_light_data = bpy.data.lights.new(name="Key_Light", type='SUN')
    key_light_data.energy = 4.5
    key_light_data.color = (1.0, 0.94, 0.86)
    key_light_obj = bpy.data.objects.new(name="Key_Light", object_data=key_light_data)
    bpy.context.collection.objects.link(key_light_obj)
    key_light_obj.location = (18.0, -22.0, 20.0)
    key_light_obj.rotation_euler = (math.radians(45.0), math.radians(15.0), math.radians(-35.0))

    # Fill Light (Cool Soft Fill)
    fill_light_data = bpy.data.lights.new(name="Fill_Light", type='AREA')
    fill_light_data.energy = 300.0
    fill_light_data.size = 10.0
    fill_light_data.color = (0.75, 0.88, 1.0)
    fill_light_obj = bpy.data.objects.new(name="Fill_Light", object_data=fill_light_data)
    bpy.context.collection.objects.link(fill_light_obj)
    fill_light_obj.location = (-15.0, -15.0, 10.0)
    fill_light_obj.rotation_euler = (math.radians(60.0), 0, math.radians(45.0))

    # Rim Light (Cyan/Blue Thruster Highlight Rim)
    rim_light_data = bpy.data.lights.new(name="Rim_Light", type='SPOT')
    rim_light_data.energy = 800.0
    rim_light_data.color = (0.4, 0.85, 1.0)
    rim_light_data.spot_size = math.radians(75.0)
    rim_light_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_light_data)
    bpy.context.collection.objects.link(rim_light_obj)
    rim_light_obj.location = (0.0, 22.0, 12.0)
    rim_light_obj.rotation_euler = (math.radians(-40.0), 0, math.radians(180.0))

    # ----------------------------------------------------
    # CAMERA SETUP
    # Camera 3/4 isometric position at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
    # ----------------------------------------------------
    cam_data = bpy.data.cameras.new(name="Camera")
    cam_data.lens = 65.0
    cam_obj = bpy.data.objects.new(name="Camera", object_data=cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    cam_obj.location = (18.0, -22.0, 14.0)
    
    # Point camera at target (0, 0, 1.0)
    target_loc = mathutils.Vector((0.0, 0.0, 1.0))
    direction = target_loc - cam_obj.location
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    # ----------------------------------------------------
    # RENDER SETTINGS & EXPORT
    # ----------------------------------------------------
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 128
    scene.cycles.use_denoising = True
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'AgX'
    scene.view_settings.look = 'AgX - Medium High Contrast'

    # Save Blend file
    blend_path = r"E:\naves mmo\blender\asset_10_modular_floating_colony.blend"
    os.makedirs(os.path.dirname(blend_path), exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=blend_path)
    print(f"Saved Blend file to {blend_path}")

    # Export GLB file
    glb_path = r"E:\naves mmo\client\assets\modular_floating_colony.glb"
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

    # Render Preview PNG
    png_path = r"E:\naves mmo\blender\modular_floating_colony_preview.png"
    scene.render.filepath = png_path
    bpy.ops.render.render(write_still=True)
    print(f"Rendered Preview PNG to {png_path}")

if __name__ == "__main__":
    build_colony()
