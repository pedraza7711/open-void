import bpy
import math
import random
import os
from mathutils import Vector, Euler, Matrix

# ==========================================
# CONSTANTS & PATHS
# ==========================================
OUTPUT_GLB = r"E:\naves mmo\client\assets\scifi_asteroid_mining_fortress.glb"
OUTPUT_PNG = r"E:\naves mmo\blender\scifi_asteroid_mining_fortress_preview.png"

# Colors
HEX_ASTEROID_BROWN = (0.35, 0.27, 0.23, 1.0)      # #5A453A
HEX_ARMOR_GRAY     = (0.42, 0.45, 0.49, 1.0)      # #6B747D
HEX_ORANGE_IND     = (0.90, 0.42, 0.15, 1.0)      # #E66B27
HEX_GRAPHITE       = (0.20, 0.22, 0.24, 1.0)      # #32383E
HEX_HAZARD_YELLOW  = (0.90, 0.71, 0.13, 1.0)      # #E5B622
HEX_HAZARD_DARK    = (0.10, 0.10, 0.10, 1.0)      # #1A1A1A
HEX_EMISSIVE_FIRE  = (1.0, 0.33, 0.0, 1.0)       # #FF5500
HEX_EMISSIVE_BLUE  = (0.0, 0.9, 1.0, 1.0)        # #00E5FF
HEX_GLASS_TINT     = (0.7, 0.9, 1.0, 0.3)

# ==========================================
# INITIALIZATION & CLEANUP
# ==========================================
def clean_scene():
    bpy.ops.object.select_all(action='SELECT')
    bpy.ops.object.delete(confirm=False)
    for block in bpy.data.meshes:
        bpy.data.meshes.remove(block)
    for block in bpy.data.materials:
        bpy.data.materials.remove(block)
    for block in bpy.data.lights:
        bpy.data.lights.remove(block)
    for block in bpy.data.cameras:
        bpy.data.cameras.remove(block)

# ==========================================
# MATERIAL CREATION
# ==========================================
def create_materials():
    mats = {}
    
    # 1. Asteroid Rock Material (Brownish-Red PBR with Noise Bump)
    mat_rock = bpy.data.materials.new(name="Mat_Asteroid_Rock")
    mat_rock.use_nodes = True
    nodes = mat_rock.node_tree.nodes
    links = mat_rock.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    bsdf.inputs['Base Color'].default_value = HEX_ASTEROID_BROWN
    bsdf.inputs['Roughness'].default_value = 0.9
    bsdf.inputs['Metallic'].default_value = 0.05
    
    # Add procedural noise bump to asteroid rock
    node_noise = nodes.new(type='ShaderNodeTexNoise')
    node_noise.inputs['Scale'].default_value = 12.0
    node_noise.inputs['Detail'].default_value = 5.0
    
    node_bump = nodes.new(type='ShaderNodeBump')
    node_bump.inputs['Strength'].default_value = 0.4
    links.new(node_noise.outputs['Factor'], node_bump.inputs['Height'])
    links.new(node_bump.outputs['Normal'], bsdf.inputs['Normal'])
    mats['asteroid'] = mat_rock

    # 2. Armor Skirt Gray Material (#6B747D)
    mat_armor = bpy.data.materials.new(name="Mat_Armor_Skirt")
    mat_armor.use_nodes = True
    bsdf_armor = mat_armor.node_tree.nodes.get("Principled BSDF")
    bsdf_armor.inputs['Base Color'].default_value = HEX_ARMOR_GRAY
    bsdf_armor.inputs['Metallic'].default_value = 0.8
    bsdf_armor.inputs['Roughness'].default_value = 0.35
    mats['armor'] = mat_armor

    # 3. Industrial Orange Material (#E66B27)
    mat_orange = bpy.data.materials.new(name="Mat_Orange_Modules")
    mat_orange.use_nodes = True
    bsdf_orange = mat_orange.node_tree.nodes.get("Principled BSDF")
    bsdf_orange.inputs['Base Color'].default_value = HEX_ORANGE_IND
    bsdf_orange.inputs['Metallic'].default_value = 0.25
    bsdf_orange.inputs['Roughness'].default_value = 0.4
    mats['orange'] = mat_orange

    # 4. Graphite Chassis Material (#32383E)
    mat_graphite = bpy.data.materials.new(name="Mat_Graphite_Chassis")
    mat_graphite.use_nodes = True
    bsdf_graphite = mat_graphite.node_tree.nodes.get("Principled BSDF")
    bsdf_graphite.inputs['Base Color'].default_value = HEX_GRAPHITE
    bsdf_graphite.inputs['Metallic'].default_value = 0.85
    bsdf_graphite.inputs['Roughness'].default_value = 0.25
    mats['graphite'] = mat_graphite

    # 5. Emissive Fire Orange (#FF5500, Strength 15.0)
    mat_fire = bpy.data.materials.new(name="Mat_Emissive_Fire")
    mat_fire.use_nodes = True
    bsdf_fire = mat_fire.node_tree.nodes.get("Principled BSDF")
    bsdf_fire.inputs['Base Color'].default_value = HEX_EMISSIVE_FIRE
    bsdf_fire.inputs['Emission Color'].default_value = HEX_EMISSIVE_FIRE
    bsdf_fire.inputs['Emission Strength'].default_value = 15.0
    mats['emissive_fire'] = mat_fire

    # 6. Emissive Plasma Blue (#00E5FF, Strength 20.0)
    mat_blue = bpy.data.materials.new(name="Mat_Emissive_Plasma")
    mat_blue.use_nodes = True
    bsdf_blue = mat_blue.node_tree.nodes.get("Principled BSDF")
    bsdf_blue.inputs['Base Color'].default_value = HEX_EMISSIVE_BLUE
    bsdf_blue.inputs['Emission Color'].default_value = HEX_EMISSIVE_BLUE
    bsdf_blue.inputs['Emission Strength'].default_value = 20.0
    mats['emissive_blue'] = mat_blue

    # 7. Hazard Stripe Material (Yellow/Black)
    mat_hazard = bpy.data.materials.new(name="Mat_Hazard_Stripes")
    mat_hazard.use_nodes = True
    nodes_h = mat_hazard.node_tree.nodes
    links_h = mat_hazard.node_tree.links
    bsdf_h = nodes_h.get("Principled BSDF")
    
    node_texcoord = nodes_h.new(type='ShaderNodeTexCoord')
    node_linear = nodes_h.new(type='ShaderNodeMapping')
    node_linear.inputs['Rotation'].default_value[2] = math.radians(45.0)
    node_linear.inputs['Scale'].default_value[0] = 8.0
    
    node_stripe = nodes_h.new(type='ShaderNodeTexWave')
    node_stripe.wave_type = 'BANDS'
    node_stripe.bands_direction = 'X'
    node_stripe.inputs['Scale'].default_value = 10.0
    node_stripe.inputs['Distortion'].default_value = 0.0
    
    node_ramp = nodes_h.new(type='ShaderNodeValToRGB')
    node_ramp.color_ramp.interpolation = 'CONSTANT'
    node_ramp.color_ramp.elements[0].position = 0.5
    node_ramp.color_ramp.elements[0].color = HEX_HAZARD_DARK
    node_ramp.color_ramp.elements[1].position = 0.501
    node_ramp.color_ramp.elements[1].color = HEX_HAZARD_YELLOW
    
    links_h.new(node_texcoord.outputs['Generated'], node_linear.inputs['Vector'])
    links_h.new(node_linear.outputs['Vector'], node_stripe.inputs['Vector'])
    links_h.new(node_stripe.outputs['Color'], node_ramp.inputs['Factor'])
    links_h.new(node_ramp.outputs['Color'], bsdf_h.inputs['Base Color'])
    bsdf_h.inputs['Roughness'].default_value = 0.4
    bsdf_h.inputs['Metallic'].default_value = 0.1
    mats['hazard'] = mat_hazard

    # 8. Glass Observation Dome Material
    mat_glass = bpy.data.materials.new(name="Mat_Glass_Dome")
    mat_glass.use_nodes = True
    bsdf_glass = mat_glass.node_tree.nodes.get("Principled BSDF")
    bsdf_glass.inputs['Base Color'].default_value = (0.6, 0.85, 1.0, 1.0)
    bsdf_glass.inputs['Roughness'].default_value = 0.05
    bsdf_glass.inputs['Transmission Weight'].default_value = 0.9
    bsdf_glass.inputs['IOR'].default_value = 1.45
    mats['glass'] = mat_glass

    # 9. Steel Mechanical / Pipes Material
    mat_steel = bpy.data.materials.new(name="Mat_Dark_Steel")
    mat_steel.use_nodes = True
    bsdf_steel = mat_steel.node_tree.nodes.get("Principled BSDF")
    bsdf_steel.inputs['Base Color'].default_value = (0.28, 0.30, 0.33, 1.0)
    bsdf_steel.inputs['Metallic'].default_value = 0.9
    bsdf_steel.inputs['Roughness'].default_value = 0.3
    mats['steel'] = mat_steel

    return mats

# ==========================================
# HELPER GEOMETRY FUNCTIONS
# ==========================================
def add_bevel_and_normals(obj, width=0.04, segments=3):
    """Applies Bevel modifier and Weighted Normal to hard-surface objects."""
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = width
    bev.segments = segments
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(35.0)
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True
    
    # Enable smooth shading
    mesh = obj.data
    for p in mesh.polygons:
        p.use_smooth = True

def assign_material(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)

# ==========================================
# ASSET BUILDING
# ==========================================

def build_asteroid_base(mats):
    """Creates a rocky, irregular brown-red diorama base with craters & boulders."""
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=4, radius=6.5, location=(0, 0, -2.5))
    ast = bpy.context.active_object
    ast.name = "Asteroid_Base"
    ast.scale = (1.4, 1.2, 0.7)
    bpy.ops.object.transform_apply(scale=True)
    
    # Deform vertices using displacement and procedural distortion
    random.seed(42)
    mesh = ast.data
    for v in mesh.vertices:
        # Multi-frequency noise deformation
        x, y, z = v.co
        d1 = math.sin(x * 0.8) * math.cos(y * 0.7) * 0.8
        d2 = math.cos(z * 1.2 + x * 0.5) * 0.5
        d3 = (random.random() - 0.5) * 0.4
        
        # Flatten top slightly for base mounting
        if z > 1.0:
            v.co.z = 1.0 + (z - 1.0) * 0.3 + d3 * 0.5
        else:
            v.co += Vector((d1, d2, d3 * 0.8))
            
    mesh.update()
    
    # Add surface rock clusters / boulders around perimeter
    for i in range(16):
        angle = (i / 16.0) * 2 * math.pi
        dist = random.uniform(6.0, 7.8)
        rx = math.cos(angle) * dist
        ry = math.sin(angle) * dist
        rz = random.uniform(-2.5, -0.5)
        
        r_scale = random.uniform(0.4, 1.2)
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=r_scale, location=(rx, ry, rz))
        boulder = bpy.context.active_object
        boulder.name = f"Boulder_{i}"
        boulder.scale = (random.uniform(0.8, 1.3), random.uniform(0.8, 1.3), random.uniform(0.6, 1.1))
        assign_material(boulder, mats['asteroid'])
        
    assign_material(ast, mats['asteroid'])
    return ast

def build_armor_skirt(mats):
    """Creates the fortress armor skirt (faldón inferior) with inclined plates & rivets."""
    # Base octagonal/dodecagonal armor ring
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=6.8, depth=1.6, location=(0, 0, 0.4))
    skirt = bpy.context.active_object
    skirt.name = "Fortress_Armor_Skirt"
    
    # Taper skirt (bottom wider than top)
    mesh = skirt.data
    for v in mesh.vertices:
        if v.co.z < 0:
            v.co.x *= 1.15
            v.co.y *= 1.15
            v.co.z -= 0.3
        else:
            v.co.z += 0.2
            
    mesh.update()
    assign_material(skirt, mats['armor'])
    add_bevel_and_normals(skirt, width=0.05, segments=3)
    
    # Add individual overlapping armor plates with rivets along the skirt perimeter
    for i in range(12):
        angle = (i / 12.0) * 2 * math.pi
        px = math.cos(angle) * 7.1
        py = math.sin(angle) * 7.1
        pz = 0.3
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, pz))
        plate = bpy.context.active_object
        plate.name = f"Armor_Plate_{i}"
        plate.scale = (0.25, 1.7, 1.5)
        plate.rotation_euler = (math.radians(-15.0), 0, angle + math.pi/2)
        assign_material(plate, mats['armor'])
        add_bevel_and_normals(plate, width=0.03, segments=2)
        
        # Add rivets on plate corners
        for r_z in [-0.5, 0.5]:
            for r_y in [-0.6, 0.6]:
                rv_pos = Vector((px + math.cos(angle)*0.15, py + math.sin(angle)*0.15, pz + r_z))
                bpy.ops.mesh.primitive_uv_sphere_add(radius=0.06, location=rv_pos)
                rivet = bpy.context.active_object
                assign_material(rivet, mats['steel'])

def build_hydraulic_legs(mats):
    """Creates 6 hydraulic support legs anchoring the fortress to the rock base."""
    for i in range(6):
        angle = (i / 6.0) * 2 * math.pi + math.pi/6.0
        
        # Mount origin on skirt
        mx = math.cos(angle) * 6.5
        my = math.sin(angle) * 6.5
        mz = 0.0
        
        # Footpad anchor point on rock
        fx = math.cos(angle) * 7.8
        fy = math.sin(angle) * 7.8
        fz = -2.2
        
        # 1. Footpad (clamped to rock surface)
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.8, depth=0.3, location=(fx, fy, fz))
        foot = bpy.context.active_object
        foot.name = f"Hydraulic_Footpad_{i}"
        foot.rotation_euler = (math.radians(random.uniform(-10, 10)), math.radians(random.uniform(-10, 10)), angle)
        assign_material(foot, mats['graphite'])
        add_bevel_and_normals(foot, width=0.03)
        
        # Footpad spikes/bolts
        for b_i in range(4):
            ba = (b_i / 4.0) * 2 * math.pi
            bx = fx + math.cos(ba) * 0.5
            by = fy + math.sin(ba) * 0.5
            bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.1, depth=0.4, location=(bx, by, fz - 0.1))
            bolt = bpy.context.active_object
            assign_material(bolt, mats['steel'])
            
        # 2. Main Piston Housing Cylinder
        p1 = Vector((mx, my, mz))
        p2 = Vector((fx, fy, fz))
        mid = (p1 + p2) * 0.5
        dir_vec = p2 - p1
        length = dir_vec.length
        
        rot_quad = dir_vec.to_track_quat('Z', 'Y')
        rot_euler = rot_quad.to_euler()
        
        # Piston Outer Barrel
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.35, depth=length * 0.5, location=(p1 + dir_vec * 0.25))
        barrel = bpy.context.active_object
        barrel.rotation_euler = rot_euler
        assign_material(barrel, mats['graphite'])
        add_bevel_and_normals(barrel, width=0.03)
        
        # Piston Inner Rod (Chrome Steel)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.22, depth=length * 0.55, location=(p2 - dir_vec * 0.25))
        rod = bpy.context.active_object
        rod.rotation_euler = rot_euler
        assign_material(rod, mats['steel'])

def build_main_deck_and_catwalks(mats):
    """Creates the main graphite deck and perimeter catwalks with hazard stripes."""
    # Main Deck Platform
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=6.2, depth=0.6, location=(0, 0, 1.2))
    deck = bpy.context.active_object
    deck.name = "Main_Deck_Platform"
    assign_material(deck, mats['graphite'])
    add_bevel_and_normals(deck, width=0.04)
    
    # Perimeter Hazard Walkway Ring
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=6.5, depth=0.15, location=(0, 0, 1.55))
    walkway = bpy.context.active_object
    walkway.name = "Perimeter_Catwalk_Hazard"
    assign_material(walkway, mats['hazard'])
    
    # Perimeter Handrails (Series of posts and top rail)
    for i in range(18):
        angle = (i / 18.0) * 2 * math.pi
        rx = math.cos(angle) * 6.4
        ry = math.sin(angle) * 6.4
        
        # Post
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.04, depth=0.7, location=(rx, ry, 1.95))
        post = bpy.context.active_object
        assign_material(post, mats['steel'])
        
    # Top Railing Ring
    bpy.ops.mesh.primitive_torus_add(major_radius=6.4, minor_radius=0.03, location=(0, 0, 2.3))
    rail = bpy.context.active_object
    assign_material(rail, mats['steel'])
    
    # Structural Deck Beams & Vents
    for b in range(4):
        bx = (b - 1.5) * 2.8
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(bx, 0, 1.55))
        beam = bpy.context.active_object
        beam.scale = (0.4, 10.0, 0.1)
        assign_material(beam, mats['steel'])

def build_command_superstructure(mats):
    """Creates the central orange command module, bridge overhang, glass dome & antennas."""
    # 1. Main Base Command Hull (Industrial Orange)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 2.5))
    hub = bpy.context.active_object
    hub.name = "Command_Module_Hub"
    hub.scale = (4.5, 4.0, 1.8)
    bpy.ops.object.transform_apply(scale=True)
    assign_material(hub, mats['orange'])
    add_bevel_and_normals(hub, width=0.05, segments=3)
    
    # Upper Tier Deck
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 0, 3.8))
    tier2 = bpy.context.active_object
    tier2.name = "Command_Module_Tier2"
    tier2.scale = (3.2, 2.8, 1.0)
    bpy.ops.object.transform_apply(scale=True)
    assign_material(tier2, mats['graphite'])
    add_bevel_and_normals(tier2, width=0.04, segments=3)
    
    # Command Bridge Cantilever Forward Overhang
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 2.4, 3.6))
    bridge = bpy.context.active_object
    bridge.name = "Observation_Bridge_Overhang"
    bridge.scale = (2.2, 1.4, 0.8)
    bridge.rotation_euler = (math.radians(-10.0), 0, 0)
    bpy.ops.object.transform_apply(scale=True, rotation=True)
    assign_material(bridge, mats['orange'])
    add_bevel_and_normals(bridge, width=0.03)
    
    # Bridge Observation Strip (Emissive / Tinted Viewports)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 3.1, 3.6))
    win = bpy.context.active_object
    win.scale = (2.0, 0.1, 0.35)
    assign_material(win, mats['emissive_blue'])

    # 2. Central Glass Observation Dome (Cúpula Central Acristalada)
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, radius=1.3, location=(0, 0, 4.4))
    dome = bpy.context.active_object
    dome.name = "Observation_Glass_Dome"
    dome.scale = (1.0, 1.0, 0.75)
    bpy.ops.object.transform_apply(scale=True)
    assign_material(dome, mats['glass'])
    
    # Dome Rim / Retaining Ring
    bpy.ops.mesh.primitive_torus_add(major_radius=1.3, minor_radius=0.08, location=(0, 0, 4.35))
    dome_ring = bpy.context.active_object
    assign_material(dome_ring, mats['graphite'])
    
    # Interior Glowing Command Core under Dome
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.6, depth=0.6, location=(0, 0, 4.4))
    core = bpy.context.active_object
    assign_material(core, mats['emissive_fire'])
    
    # Point Light inside Core
    light_data = bpy.data.lights.new(name="Dome_Core_Light", type='POINT')
    light_data.color = (1.0, 0.5, 0.1)
    light_data.energy = 80.0
    light_obj = bpy.data.objects.new(name="Dome_Core_Light", object_data=light_data)
    bpy.context.collection.objects.link(light_obj)
    light_obj.location = (0, 0, 4.5)

    # 3. Communications Mast & Radar Arrays
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.08, depth=2.8, location=(-1.2, -1.0, 5.2))
    mast = bpy.context.active_object
    assign_material(mast, mats['steel'])
    
    # Antenna crossbars & sensor dish
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, radius=0.4, location=(-1.2, -1.0, 6.4))
    dish = bpy.context.active_object
    dish.scale = (1.0, 0.3, 1.0)
    dish.rotation_euler = (math.radians(35.0), math.radians(-20.0), 0)
    assign_material(dish, mats['graphite'])

def build_radiator_towers_2x3(mats):
    """Builds 6 Radiator Cooling Towers in a 2x3 Matrix with helical spiral coils & emissive chimneys."""
    # Matrix positions (2 columns X, 3 rows Y)
    x_offsets = [-3.2, 3.2]
    y_offsets = [-2.4, 0.0, 2.4]
    
    tower_count = 0
    for x in x_offsets:
        for y in y_offsets:
            tower_count += 1
            tz_base = 1.5
            height = 3.2
            radius = 0.55
            
            # 1. Base Mounting Collar
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=radius + 0.25, depth=0.5, location=(x, y, tz_base + 0.25))
            collar = bpy.context.active_object
            collar.name = f"Radiator_Collar_{tower_count}"
            assign_material(collar, mats['graphite'])
            add_bevel_and_normals(collar, width=0.03)
            
            # 2. Main Cylindrical Radiator Body with Heat Sink Ribs
            bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=radius, depth=height, location=(x, y, tz_base + height/2))
            tower = bpy.context.active_object
            tower.name = f"Radiator_Tower_{tower_count}"
            assign_material(tower, mats['steel'])
            add_bevel_and_normals(tower, width=0.02)
            
            # Heat Sink Horizontal Rib Rings (8 rings per tower)
            for r_i in range(8):
                rz = tz_base + 0.5 + r_i * 0.32
                bpy.ops.mesh.primitive_torus_add(major_radius=radius + 0.04, minor_radius=0.025, location=(x, y, rz))
                rib = bpy.context.active_object
                assign_material(rib, mats['graphite'])
            
            # 3. Helical Spiral Cooling Coils wrapped around tower cylinder
            # Create helix using torus steps or curve spiraling around tower
            coil_pts = []
            turns = 4.0
            steps = 48
            helix_radius = radius + 0.08
            
            for s in range(steps + 1):
                t = s / steps
                angle = t * turns * 2 * math.pi
                cz = tz_base + 0.4 + t * (height - 0.8)
                cx = x + math.cos(angle) * helix_radius
                cy = y + math.sin(angle) * helix_radius
                
                # Small sphere along helix path to form smooth coil chain/pipe
                bpy.ops.mesh.primitive_uv_sphere_add(radius=0.06, location=(cx, cy, cz))
                coil_node = bpy.context.active_object
                assign_material(coil_node, mats['orange'])
            
            # 4. Emissive Fiery Chimney Cap (Chimenea emisiva #FF5500, Strength 15.0)
            cz_top = tz_base + height + 0.2
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=radius + 0.05, depth=0.4, location=(x, y, cz_top))
            cap = bpy.context.active_object
            cap.name = f"Radiator_Chimney_Cap_{tower_count}"
            assign_material(cap, mats['graphite'])
            add_bevel_and_normals(cap, width=0.02)
            
            # Inner Emissive Flame Ring inside chimney
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=radius - 0.08, depth=0.25, location=(x, y, cz_top + 0.1))
            flame = bpy.context.active_object
            flame.name = f"Radiator_Emissive_Flame_{tower_count}"
            assign_material(flame, mats['emissive_fire'])
            
            # Point Light placed at chimney mouth to illuminate surrounding scene & ensure render glow
            light_data = bpy.data.lights.new(name=f"Radiator_Light_{tower_count}", type='POINT')
            light_data.color = (1.0, 0.33, 0.0)
            light_data.energy = 150.0
            light_data.shadow_soft_size = 0.3
            
            light_obj = bpy.data.objects.new(name=f"Radiator_Light_{tower_count}", object_data=light_data)
            bpy.context.collection.objects.link(light_obj)
            light_obj.location = (x, y, cz_top + 0.3)

def build_rear_plasma_thrusters(mats):
    """Builds 3 rear horizontal plasma thruster nozzles with glowing plasma energy."""
    # Located at stern / rear Y = -4.2
    y_pos = -4.2
    x_positions = [-1.8, 0.0, 1.8]
    
    for i, x in enumerate(x_positions):
        z_pos = 2.4
        
        # 1. Outer Nozzle Housing (Flared Cylinder)
        bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.85, depth=1.6, location=(x, y_pos, z_pos))
        nozzle = bpy.context.active_object
        nozzle.name = f"Plasma_Thruster_Nozzle_{i+1}"
        nozzle.rotation_euler = (math.radians(90.0), 0, 0)
        bpy.ops.object.transform_apply(rotation=True)
        assign_material(nozzle, mats['graphite'])
        add_bevel_and_normals(nozzle, width=0.04)
        
        # Flare rear rim
        mesh = nozzle.data
        for v in mesh.vertices:
            if v.co.y < y_pos:
                v.co.x *= 1.15
                v.co.z *= 1.15
        mesh.update()
        
        # Heavy mounting ring bracket
        bpy.ops.mesh.primitive_torus_add(major_radius=0.95, minor_radius=0.08, location=(x, y_pos + 0.4, z_pos))
        ring = bpy.context.active_object
        ring.rotation_euler = (math.radians(90.0), 0, 0)
        assign_material(ring, mats['steel'])

        # 2. Internal Emissive Plasma Core Cone (#00E5FF Emissive)
        bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.7, depth=1.2, location=(x, y_pos - 0.3, z_pos))
        plasma = bpy.context.active_object
        plasma.name = f"Thruster_Plasma_Core_{i+1}"
        plasma.rotation_euler = (math.radians(-90.0), 0, 0)
        assign_material(plasma, mats['emissive_blue'])
        
        # 3. Dedicated High-Intensity Point Light inside each nozzle for bright illumination
        light_data = bpy.data.lights.new(name=f"Thruster_Light_{i+1}", type='POINT')
        light_data.color = (0.0, 0.9, 1.0)
        light_data.energy = 250.0
        
        light_obj = bpy.data.objects.new(name=f"Thruster_Light_{i+1}", object_data=light_data)
        bpy.context.collection.objects.link(light_obj)
        light_obj.location = (x, y_pos - 0.6, z_pos)

# ==========================================
# SCENE LIGHTING & CAMERA SETUP
# ==========================================
def setup_camera_and_lighting():
    # Camera 3/4 isometric positioning at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
    cam_data = bpy.data.cameras.new("StudioCamera")
    cam_data.lens = 50.0
    cam_data.clip_start = 0.1
    cam_data.clip_end = 100.0
    
    cam_obj = bpy.data.objects.new("StudioCamera", cam_data)
    bpy.context.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj
    
    cam_pos = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    cam_obj.location = cam_pos
    
    # Calculate orientation vector pointing to target
    direction = target - cam_pos
    rot_quat = direction.to_track_quat('-Z', 'Y')
    cam_obj.rotation_euler = rot_quat.to_euler()

    # Studio Lights (3-Point Lighting)
    # Key Light (Sun light, warm white, angled)
    key_data = bpy.data.lights.new(name="Key_Sun", type='SUN')
    key_data.energy = 4.5
    key_data.color = (1.0, 0.95, 0.88)
    key_obj = bpy.data.objects.new(name="Key_Sun", object_data=key_data)
    key_obj.rotation_euler = (math.radians(45.0), math.radians(25.0), math.radians(-35.0))
    bpy.context.collection.objects.link(key_obj)

    # Fill Light (Soft cool blue)
    fill_data = bpy.data.lights.new(name="Fill_Sun", type='SUN')
    fill_data.energy = 2.0
    fill_data.color = (0.6, 0.75, 0.95)
    fill_obj = bpy.data.objects.new(name="Fill_Sun", object_data=fill_data)
    fill_obj.rotation_euler = (math.radians(30.0), math.radians(-50.0), math.radians(120.0))
    bpy.context.collection.objects.link(fill_obj)

    # Rim / Back Light (High intensity backlight to separate silhouette from dark space)
    rim_data = bpy.data.lights.new(name="Rim_Light", type='POINT')
    rim_data.energy = 400.0
    rim_data.color = (0.8, 0.9, 1.0)
    rim_obj = bpy.data.objects.new(name="Rim_Light", object_data=rim_data)
    rim_obj.location = (-12.0, 15.0, 10.0)
    bpy.context.collection.objects.link(rim_obj)

    # World Environment Setup (Dark Studio Space)
    world = bpy.context.scene.world
    if not world:
        world = bpy.data.worlds.new("SpaceWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.02, 0.025, 0.035, 1.0)
        bg_node.inputs['Strength'].default_value = 0.5

# ==========================================
# RENDER & EXPORT EXECUTOR
# ==========================================
def run_render_and_export():
    scene = bpy.context.scene
    
    # Configure Render Engine & Resolution
    scene.render.engine = 'CYCLES'
    
    if scene.render.engine == 'CYCLES':
        scene.cycles.samples = 64
        scene.cycles.use_denoising = True
        scene.cycles.device = 'CPU'  # CPU rendering for background stability
    else:
        # EEVEE setup
        if hasattr(scene, 'eevee'):
            scene.eevee.use_bloom = True
            scene.eevee.use_gtao = True
            scene.eevee.use_ssr = True
            
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.filepath = OUTPUT_PNG
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'
    
    print(f"Rendering preview image to {OUTPUT_PNG} using {scene.render.engine}...")
    bpy.ops.render.render(write_still=True)
    print("Render complete!")

    # Export to GLB format
    print(f"Exporting GLB asset to {OUTPUT_GLB}...")
    bpy.ops.export_scene.gltf(
        filepath=OUTPUT_GLB,
        export_format='GLB',
        export_apply=True,
        export_normals=True,
        export_materials='EXPORT',
        export_lights=True
    )
    print("GLB export complete!")

# ==========================================
# MAIN EXECUTION
# ==========================================
def main():
    print("Starting Asteroid Mining Fortress 3D Asset Generation...")
    clean_scene()
    mats = create_materials()
    
    print("Building Asteroid Diorama Base...")
    build_asteroid_base(mats)
    
    print("Building Armor Skirt Ramparts...")
    build_armor_skirt(mats)
    
    print("Building Hydraulic Anchoring Legs...")
    build_hydraulic_legs(mats)
    
    print("Building Main Deck & Catwalks...")
    build_main_deck_and_catwalks(mats)
    
    print("Building Central Command Superstructure & Dome...")
    build_command_superstructure(mats)
    
    print("Building 2x3 Radiator Towers with Helical Coils & Chimneys...")
    build_radiator_towers_2x3(mats)
    
    print("Building 3 Stern Plasma Thrusters...")
    build_rear_plasma_thrusters(mats)
    
    print("Setting up Camera & Lighting...")
    setup_camera_and_lighting()
    
    print("Executing Render & GLB Export...")
    run_render_and_export()
    print("Asteroid Mining Fortress Generation Finished Successfully!")

if __name__ == "__main__":
    main()
