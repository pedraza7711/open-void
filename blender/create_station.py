import bpy
import math
import os

def build_space_station():
    # ---------------------------------------------------------
    # 1. Clean Up Existing Scene
    # ---------------------------------------------------------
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

    collection = bpy.data.collections.new("SpaceStation_Refinery")
    bpy.context.scene.collection.children.link(collection)

    # ---------------------------------------------------------
    # 2. Material Helper & Palette
    # ---------------------------------------------------------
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

    mats = {
        'hull_dark': create_pbr_material('Mat_Hull_Dark', base_color=(0.14, 0.17, 0.22, 1.0), metallic=0.85, roughness=0.35),
        'hull_light': create_pbr_material('Mat_Hull_Light', base_color=(0.40, 0.44, 0.50, 1.0), metallic=0.80, roughness=0.30),
        'hull_amber': create_pbr_material('Mat_Hull_Amber', base_color=(0.90, 0.48, 0.05, 1.0), metallic=0.50, roughness=0.35),
        'silo_metal': create_pbr_material('Mat_Silo_Metal', base_color=(0.28, 0.32, 0.38, 1.0), metallic=0.90, roughness=0.25),
        'silo_cap': create_pbr_material('Mat_Silo_Cap', base_color=(0.12, 0.15, 0.18, 1.0), metallic=0.85, roughness=0.30),
        'truss_steel': create_pbr_material('Mat_Truss_Steel', base_color=(0.10, 0.12, 0.15, 1.0), metallic=0.90, roughness=0.35),
        'solar_panel': create_pbr_material('Mat_Solar_Panel', base_color=(0.02, 0.06, 0.25, 1.0), metallic=0.95, roughness=0.12),
        'solar_frame': create_pbr_material('Mat_Solar_Frame', base_color=(0.70, 0.72, 0.75, 1.0), metallic=0.90, roughness=0.18),
        'radiator': create_pbr_material('Mat_Radiator', base_color=(0.60, 0.48, 0.20, 1.0), metallic=0.85, roughness=0.25),
        'pipe_copper': create_pbr_material('Mat_Pipe_Copper', base_color=(0.75, 0.40, 0.15, 1.0), metallic=0.90, roughness=0.22),
        'glass_dock': create_pbr_material('Mat_Glass_Dock', base_color=(0.1, 0.3, 0.5, 1.0), metallic=0.90, roughness=0.08),
        
        # Emissive Beacons & Status Lights
        'em_red': create_pbr_material('Mat_Emissive_Red', base_color=(1.0, 0.02, 0.02, 1.0), emission_color=(1.0, 0.02, 0.02, 1.0), emission_strength=40.0),
        'em_green': create_pbr_material('Mat_Emissive_Green', base_color=(0.02, 1.0, 0.1, 1.0), emission_color=(0.02, 1.0, 0.1, 1.0), emission_strength=40.0),
        'em_cyan': create_pbr_material('Mat_Emissive_Cyan', base_color=(0.02, 0.8, 1.0, 1.0), emission_color=(0.02, 0.8, 1.0, 1.0), emission_strength=35.0),
        'em_orange': create_pbr_material('Mat_Emissive_Orange', base_color=(1.0, 0.40, 0.01, 1.0), emission_color=(1.0, 0.40, 0.01, 1.0), emission_strength=45.0),
        'em_white': create_pbr_material('Mat_Emissive_White', base_color=(1.0, 0.95, 0.85, 1.0), emission_color=(1.0, 0.95, 0.85, 1.0), emission_strength=30.0),
    }

    # ---------------------------------------------------------
    # 3. Geometry Helpers (No bpy.ops context dependency)
    # ---------------------------------------------------------
    def create_box(name, size=(1,1,1), loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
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

    def create_cylinder(name, radius=1.0, height=2.0, segments=16, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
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

    def create_cone(name, radius_bot=1.0, radius_top=0.0, height=2.0, segments=16, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
        verts = []
        half_h = height / 2.0
        for i in range(segments):
            angle = 2.0 * math.pi * i / segments
            verts.append((radius_bot * math.cos(angle), radius_bot * math.sin(angle), -half_h))
        
        if radius_top > 0:
            for i in range(segments):
                angle = 2.0 * math.pi * i / segments
                verts.append((radius_top * math.cos(angle), radius_top * math.sin(angle), half_h))
        else:
            verts.append((0, 0, half_h))

        faces = []
        if radius_top > 0:
            for i in range(segments):
                nxt = (i + 1) % segments
                faces.append((i, nxt, nxt + segments, i + segments))
            c_bot = len(verts)
            verts.append((0, 0, -half_h))
            c_top = len(verts)
            verts.append((0, 0, half_h))
            for i in range(segments):
                nxt = (i + 1) % segments
                faces.append((c_bot, nxt, i))
                faces.append((c_top, i + segments, nxt + segments))
        else:
            top_idx = segments
            c_bot = len(verts)
            verts.append((0, 0, -half_h))
            for i in range(segments):
                nxt = (i + 1) % segments
                faces.append((i, nxt, top_idx))
                faces.append((c_bot, nxt, i))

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

    def create_torus_ring(name, major_r=2.0, minor_r=0.2, maj_seg=16, min_seg=8, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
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

    def create_truss_girder(name, length=10.0, width=1.0, segments=5, loc=(0,0,0), rot=(0,0,0), mat=None, parent=None):
        root = create_box(name + "_anchor", size=(0.1,0.1,0.1), loc=loc, rot=rot, parent=parent)
        strut_r = width * 0.05
        seg_len = length / segments
        half_w = width / 2.0
        offsets = [(-half_w, -half_w), (half_w, -half_w), (half_w, half_w), (-half_w, half_w)]
        
        for ox, oy in offsets:
            create_cylinder(f"{name}_chord", radius=strut_r, height=length, segments=6, loc=(ox, oy, length/2.0), mat=mat, parent=root)
        
        for s in range(segments + 1):
            z = s * seg_len
            for i in range(4):
                x1, y1 = offsets[i]
                x2, y2 = offsets[(i+1)%4]
                cx, cy = (x1+x2)/2.0, (y1+y2)/2.0
                l_edge = math.hypot(x2-x1, y2-y1)
                ang = math.atan2(y2-y1, x2-x1)
                create_cylinder(f"{name}_ring", radius=strut_r*0.7, height=l_edge, segments=6, loc=(cx, cy, z), rot=(math.pi/2, 0, ang), mat=mat, parent=root)
        return root

    # ---------------------------------------------------------
    # 4. Construct Master Station Parts
    # ---------------------------------------------------------
    station_root = create_box("Station_Root", size=(0.1,0.1,0.1), loc=(0,0,0))

    # --- A. CENTRAL CORE & SUPERSTRUCTURE ---
    print("Building Central Core...")
    core_height = 42.0
    create_cylinder("Core_MainSpine", radius=3.6, height=core_height, segments=16, loc=(0,0,0), mat=mats['hull_dark'], parent=station_root)
    create_cylinder("Core_InnerSheath", radius=3.8, height=core_height*0.7, segments=16, loc=(0,0,0), mat=mats['hull_light'], parent=station_root)
    
    for z_off in [-16, -10, -4, 2, 8, 14]:
        create_torus_ring("Core_Ring", major_r=4.0, minor_r=0.35, maj_seg=16, min_seg=8, loc=(0,0,z_off), mat=mats['hull_amber'], parent=station_root)

    create_cylinder("Command_Hub_Base", radius=5.2, height=4.0, segments=16, loc=(0, 0, 12.0), mat=mats['hull_dark'], parent=station_root)
    create_cone("Command_Hub_Dome", radius_bot=5.2, radius_top=2.5, height=3.5, segments=16, loc=(0, 0, 15.75), mat=mats['hull_light'], parent=station_root)
    create_torus_ring("Command_Windows", major_r=4.8, minor_r=0.2, maj_seg=16, min_seg=8, loc=(0,0,13.5), mat=mats['glass_dock'], parent=station_root)
    create_torus_ring("Command_GlowRing", major_r=5.0, minor_r=0.15, maj_seg=16, min_seg=8, loc=(0,0,12.2), mat=mats['em_cyan'], parent=station_root)

    create_cylinder("Reactor_Module_Body", radius=6.2, height=10.0, segments=12, loc=(0, 0, -12.0), mat=mats['hull_dark'], parent=station_root)
    create_cylinder("Reactor_Armor_Grid", radius=6.6, height=7.0, segments=12, loc=(0, 0, -12.0), mat=mats['truss_steel'], parent=station_root)
    for a in range(6):
        ang = a * (math.pi / 3.0)
        rx, ry = 6.4 * math.cos(ang), 6.4 * math.sin(ang)
        create_box("Reactor_Vent", size=(0.8, 1.6, 6.0), loc=(rx, ry, -12.0), rot=(0, 0, ang), mat=mats['em_orange'], parent=station_root)

    create_truss_girder("Apex_Comms_Mast", length=14.0, width=1.4, segments=6, loc=(0, 0, 17.5), mat=mats['truss_steel'], parent=station_root)
    create_cone("Apex_Spike", radius_bot=0.7, radius_top=0.05, height=8.0, segments=8, loc=(0, 0, 35.5), mat=mats['silo_cap'], parent=station_root)
    create_cylinder("Apex_Beacon_Cyan", radius=0.25, height=0.6, segments=8, loc=(0, 0, 39.8), mat=mats['em_cyan'], parent=station_root)

    for i in range(3):
        d_ang = i * (2.0 * math.pi / 3.0) + 0.2
        dx, dy = 1.6 * math.cos(d_ang), 1.6 * math.sin(d_ang)
        dish_root = create_box(f"Dish_Mount_{i}", size=(0.2,0.2,0.2), loc=(dx, dy, 26.0), rot=(0, 0, d_ang), parent=station_root)
        create_cone(f"Dish_{i}", radius_bot=1.8, radius_top=0.2, height=0.6, segments=12, loc=(0.8, 0, 0), rot=(0, math.pi/3, 0), mat=mats['silo_metal'], parent=dish_root)
        create_cylinder(f"Dish_Feeder_{i}", radius=0.08, height=1.2, segments=6, loc=(1.2, 0, 0), rot=(0, math.pi/3, 0), mat=mats['em_white'], parent=dish_root)

    create_truss_girder("Nadir_Mast", length=10.0, width=1.2, segments=4, loc=(0, 0, -27.0), rot=(math.pi, 0, 0), mat=mats['truss_steel'], parent=station_root)
    create_cylinder("Nadir_Beacon_Red", radius=0.25, height=0.6, segments=8, loc=(0, 0, -27.5), mat=mats['em_red'], parent=station_root)

    # --- B. PROCESSING SILOS (REFINERY TANKS) ---
    print("Building Processing Silos...")
    silo_radius_dist = 13.5
    silo_angles = [math.pi/4, 3*math.pi/4, 5*math.pi/4, 7*math.pi/4]

    for idx, ang in enumerate(silo_angles):
        sx = silo_radius_dist * math.cos(ang)
        sy = silo_radius_dist * math.sin(ang)
        silo_root = create_box(f"Silo_Group_{idx}", size=(0.1,0.1,0.1), loc=(sx, sy, -6.0), parent=station_root)
        
        create_cylinder(f"Silo_Tank_{idx}", radius=2.5, height=16.0, segments=20, loc=(0,0,0), mat=mats['silo_metal'], parent=silo_root)
        create_cone(f"Silo_CapTop_{idx}", radius_bot=2.5, radius_top=1.0, height=2.2, segments=20, loc=(0,0,9.1), mat=mats['silo_cap'], parent=silo_root)
        create_cylinder(f"Silo_CapVent_{idx}", radius=1.0, height=0.8, segments=12, loc=(0,0,10.6), mat=mats['hull_amber'], parent=silo_root)
        create_cylinder(f"Silo_Beacon_{idx}", radius=0.3, height=0.6, segments=8, loc=(0,0,11.3), mat=mats['em_orange'], parent=silo_root)

        create_cone(f"Silo_Hopper_{idx}", radius_bot=2.5, radius_top=0.8, height=3.0, segments=20, loc=(0,0,-9.5), rot=(math.pi, 0, 0), mat=mats['silo_cap'], parent=silo_root)
        create_cylinder(f"Silo_SlagGlow_{idx}", radius=0.75, height=0.6, segments=12, loc=(0,0,-11.2), mat=mats['em_orange'], parent=silo_root)

        for z_ring in [-5.0, 0.0, 5.0]:
            create_torus_ring(f"Silo_Band_{idx}", major_r=2.65, minor_r=0.15, maj_seg=20, min_seg=8, loc=(0,0,z_ring), mat=mats['hull_amber'], parent=silo_root)

        gauge_x = 2.52 * math.cos(ang + math.pi)
        gauge_y = 2.52 * math.sin(ang + math.pi)
        create_box(f"Silo_Gauge_{idx}", size=(0.15, 0.3, 12.0), loc=(gauge_x*0.1, gauge_y*0.1, 0), mat=mats['em_cyan'], parent=silo_root)

        cx_mid, cy_mid = -sx * 0.5, -sy * 0.5
        dist_c = math.hypot(sx, sy)
        ang_c = math.atan2(-sy, -sx)
        create_box(f"Silo_Strut_Upper_{idx}", size=(dist_c*0.8, 0.8, 0.8), loc=(cx_mid, cy_mid, 5.0), rot=(0, 0, ang_c), mat=mats['truss_steel'], parent=silo_root)
        create_box(f"Silo_Strut_Lower_{idx}", size=(dist_c*0.8, 0.8, 0.8), loc=(cx_mid, cy_mid, -6.0), rot=(0, 0, ang_c), mat=mats['truss_steel'], parent=silo_root)

        pipe_x, pipe_y = -sx * 0.4, -sy * 0.4
        create_cylinder(f"Silo_Pipe_{idx}", radius=0.25, height=dist_c*0.85, segments=8, loc=(pipe_x, pipe_y, -1.0), rot=(math.pi/2, 0, ang_c + math.pi/2), mat=mats['pipe_copper'], parent=silo_root)

    # --- C. DOCKING ARMS & BAY HOUSING ---
    print("Building Docking Arms & Bays...")
    arm_length = 24.0
    arm_angles = [0.0, math.pi/2.0, math.pi, 3.0*math.pi/2.0]

    for i, a_ang in enumerate(arm_angles):
        arm_root = create_box(f"DockingArm_Group_{i}", size=(0.1,0.1,0.1), loc=(0,0,2.0), rot=(0, 0, a_ang), parent=station_root)
        
        create_box(f"Arm_Girder_A_{i}", size=(arm_length, 0.8, 1.2), loc=(arm_length/2.0, 1.4, 0), mat=mats['hull_dark'], parent=arm_root)
        create_box(f"Arm_Girder_B_{i}", size=(arm_length, 0.8, 1.2), loc=(arm_length/2.0, -1.4, 0), mat=mats['hull_dark'], parent=arm_root)
        
        for x_pos in [6.0, 12.0, 18.0]:
            create_box(f"Arm_CrossBrace_{i}", size=(0.6, 3.6, 0.6), loc=(x_pos, 0, 0), mat=mats['truss_steel'], parent=arm_root)
            create_cylinder(f"Arm_Hydraulic_{i}", radius=0.2, height=3.2, segments=8, loc=(x_pos, 0, 0.8), rot=(math.pi/2, 0, 0), mat=mats['pipe_copper'], parent=arm_root)

        tip_x = arm_length + 2.0
        dock_ring_root = create_box(f"DockRing_Tip_{i}", size=(0.1,0.1,0.1), loc=(tip_x, 0, 0), parent=arm_root)
        create_torus_ring(f"Dock_Ring_Outer_{i}", major_r=3.8, minor_r=0.45, maj_seg=16, min_seg=8, loc=(0,0,0), rot=(0, math.pi/2, 0), mat=mats['hull_amber'], parent=dock_ring_root)
        create_torus_ring(f"Dock_Ring_Inner_{i}", major_r=3.0, minor_r=0.25, maj_seg=16, min_seg=8, loc=(0,0,0), rot=(0, math.pi/2, 0), mat=mats['silo_metal'], parent=dock_ring_root)
        create_cylinder(f"Dock_Tunnel_{i}", radius=2.8, height=3.0, segments=16, loc=(-1.0, 0, 0), rot=(0, math.pi/2, 0), mat=mats['hull_dark'], parent=dock_ring_root)

        create_torus_ring(f"Dock_GlowRing_{i}", major_r=3.3, minor_r=0.1, maj_seg=16, min_seg=8, loc=(0.4, 0, 0), rot=(0, math.pi/2, 0), mat=mats['em_cyan'], parent=dock_ring_root)
        
        beacon_mat = mats['em_cyan']
        if i == 0:
            beacon_mat = mats['em_green']
        elif i == 2:
            beacon_mat = mats['em_red']
        
        create_cylinder(f"Arm_Tip_Beacon_Top_{i}", radius=0.2, height=0.5, segments=8, loc=(0.5, 0, 4.2), mat=beacon_mat, parent=dock_ring_root)
        create_cylinder(f"Arm_Tip_Beacon_Bot_{i}", radius=0.2, height=0.5, segments=8, loc=(0.5, 0, -4.2), mat=beacon_mat, parent=dock_ring_root)

        if i == 3:
            create_box("Hangar_Bay_Deck", size=(10.0, 8.0, 4.5), loc=(12.0, 0, -3.2), mat=mats['hull_dark'], parent=arm_root)
            create_box("Hangar_Bay_Interior", size=(9.6, 7.6, 4.0), loc=(12.0, 0, -3.2), mat=mats['em_white'], parent=arm_root)
            create_box("Hangar_Bay_Frame", size=(10.2, 8.4, 0.6), loc=(12.0, 0, -1.0), mat=mats['hull_amber'], parent=arm_root)

    # --- D. SOLAR PANELS & THERMAL RADIATOR ARRAYS ---
    print("Building Solar & Thermal Arrays...")
    solar_boom_length = 68.0
    solar_boom_z = 22.0
    create_truss_girder("Solar_Main_Boom", length=solar_boom_length, width=1.6, segments=20, loc=(-solar_boom_length/2.0, 0, solar_boom_z), rot=(0, math.pi/2, 0), mat=mats['truss_steel'], parent=station_root)

    for side in [-1, 1]:
        wing_x_start = side * 14.0
        wing_root = create_box(f"Solar_Wing_{side}", size=(0.1,0.1,0.1), loc=(wing_x_start, 0, solar_boom_z), parent=station_root)
        create_cylinder(f"Solar_Pivot_{side}", radius=1.2, height=2.4, segments=12, loc=(0,0,0), rot=(math.pi/2, 0, 0), mat=mats['hull_amber'], parent=wing_root)

        panel_count = 4
        panel_width = 5.2
        panel_length = 5.8
        for p in range(panel_count):
            px = side * (p * (panel_length + 0.4) + 3.2)
            create_box(f"Solar_Frame_{side}_{p}", size=(panel_length, 0.2, panel_width), loc=(px, 0, 0), mat=mats['solar_frame'], parent=wing_root)
            create_box(f"Solar_Cell_Front_{side}_{p}", size=(panel_length*0.96, 0.05, panel_width*0.94), loc=(px, 0.1, 0), mat=mats['solar_panel'], parent=wing_root)
            create_box(f"Solar_Cell_Back_{side}_{p}", size=(panel_length*0.96, 0.05, panel_width*0.94), loc=(px, -0.1, 0), mat=mats['solar_panel'], parent=wing_root)
            
            if p == panel_count - 1:
                tip_beacon_mat = mats['em_green'] if side > 0 else mats['em_red']
                create_cylinder(f"Solar_Tip_Beacon_{side}", radius=0.18, height=0.5, segments=8, loc=(px + side*(panel_length/2.0), 0, panel_width/2.0 + 0.3), mat=tip_beacon_mat, parent=wing_root)

    for r_side in [-1, 1]:
        rad_root = create_box(f"Radiator_Group_{r_side}", size=(0.1,0.1,0.1), loc=(0, r_side * 6.5, 10.0), parent=station_root)
        create_box(f"Radiator_Mount_{r_side}", size=(1.0, 3.0, 1.0), loc=(0, r_side * 1.5, 0), mat=mats['truss_steel'], parent=rad_root)
        create_box(f"Radiator_Panel_{r_side}", size=(0.3, 7.5, 14.0), loc=(0, r_side * 3.75, 0), mat=mats['radiator'], parent=rad_root)
        for hp in [-5.0, -2.5, 0.0, 2.5, 5.0]:
            create_cylinder(f"Heat_Pipe_{r_side}_{hp}", radius=0.12, height=7.2, segments=8, loc=(0, r_side * 3.75, hp), rot=(math.pi/2, 0, 0), mat=mats['em_orange'], parent=rad_root)

    # --- E. GREEBLE & FLOODLIGHT PASS ---
    print("Adding Greeble Micro-details & Floodlights...")
    spotlight_positions = [
        ( 8.0,  8.0, 10.0,  math.pi/4,  math.pi/4),
        (-8.0,  8.0, 10.0, -math.pi/4,  math.pi/4),
        ( 8.0, -8.0, 10.0,  math.pi/4, -math.pi/4),
        (-8.0, -8.0, 10.0, -math.pi/4, -math.pi/4),
    ]
    for sp_idx, (sx, sy, sz, rx, ry) in enumerate(spotlight_positions):
        spot_root = create_box(f"Spotlight_Housing_{sp_idx}", size=(0.8, 0.8, 1.2), loc=(sx, sy, sz), rot=(rx, ry, 0), mat=mats['hull_dark'], parent=station_root)
        create_cylinder(f"Spotlight_Lens_{sp_idx}", radius=0.35, height=0.2, segments=12, loc=(0, 0, -0.6), mat=mats['em_white'], parent=spot_root)

    print("Space Station Assembly Completed Successfully!")

    # ---------------------------------------------------------
    # 5. Scene Lighting & Environment Setup
    # ---------------------------------------------------------
    world = bpy.data.worlds.new("DeepSpaceWorld")
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.008, 0.012, 0.025, 1.0)
        bg_node.inputs['Strength'].default_value = 1.0
    bpy.context.scene.world = world

    # Key Sun Light (Directional main star light aimed at station center)
    key_light_data = bpy.data.lights.new(name="Sun_Key", type='SUN')
    key_light_data.energy = 8.0
    key_light_data.color = (1.0, 0.96, 0.90)
    key_light_obj = bpy.data.objects.new(name="Sun_Key", object_data=key_light_data)
    key_light_obj.location = (50, -50, 50)
    key_light_obj.rotation_euler = (math.radians(45), math.radians(30), math.radians(-45))
    collection.objects.link(key_light_obj)

    # Cool Cyan Fill Light (Nebula reflection)
    fill_light_data = bpy.data.lights.new(name="Sun_Fill_Cool", type='SUN')
    fill_light_data.energy = 3.5
    fill_light_data.color = (0.35, 0.70, 1.0)
    fill_light_obj = bpy.data.objects.new(name="Sun_Fill_Cool", object_data=fill_light_data)
    fill_light_obj.location = (-50, 50, -30)
    fill_light_obj.rotation_euler = (math.radians(-50), math.radians(-30), math.radians(135))
    collection.objects.link(fill_light_obj)

    # ---------------------------------------------------------
    # 6. Camera Setup with TRACK_TO Constraint
    # ---------------------------------------------------------
    # Create target empty object at station core center
    target_obj = bpy.data.objects.new("Cam_Target", None)
    target_obj.location = (0, 0, 2.0)
    collection.objects.link(target_obj)

    cam_data = bpy.data.cameras.new("Hero_Camera")
    cam_data.lens = 38 # 38mm wide field view
    cam_obj = bpy.data.objects.new("Hero_Camera", cam_data)
    
    # Position camera to frame the station hero angle (distance ~85m for full 70m span)
    cam_obj.location = (65.0, -75.0, 35.0)
    collection.objects.link(cam_obj)

    # Add TRACK_TO constraint to lock camera onto station center
    track_constraint = cam_obj.constraints.new(type='TRACK_TO')
    track_constraint.target = target_obj
    track_constraint.track_axis = 'TRACK_NEGATIVE_Z'
    track_constraint.up_axis = 'UP_Y'

    bpy.context.scene.camera = cam_obj

    # ---------------------------------------------------------
    # 7. Render Preview Image (CYCLES)
    # ---------------------------------------------------------
    print("Setting up Render Engine...")
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    scene.cycles.samples = 64
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = 'PNG'
    
    preview_path = r"E:\naves mmo\blender\estacion_refineria_preview.png"
    os.makedirs(os.path.dirname(preview_path), exist_ok=True)
    scene.render.filepath = preview_path
    
    print(f"Rendering Preview PNG to {preview_path}...")
    bpy.ops.render.render(write_still=True)
    print("Preview render saved successfully!")

    # ---------------------------------------------------------
    # 8. Export GLB File
    # ---------------------------------------------------------
    glb_path = r"E:\naves mmo\client\assets\estacion_refineria.glb"
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    
    print(f"Exporting GLB model to {glb_path}...")
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=False,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False
    )
    print("GLB export completed successfully!")

if __name__ == "__main__":
    build_space_station()
