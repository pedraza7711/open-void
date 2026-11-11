import bpy
import bmesh
import math
import os
from mathutils import Vector, Euler, Matrix

def reset_scene():
    """ Resets the Blender scene, removing default objects """
    bpy.ops.wm.read_factory_settings(use_empty=True)
    if "Collection" not in bpy.data.collections:
        coll = bpy.data.collections.new("Collection")
        bpy.context.scene.collection.children.link(coll)

def hex_to_linear(hex_str, strength=1.0):
    """ Converts hex color string to linear RGBA tuple """
    hex_str = hex_str.lstrip('#')
    r, g, b = [int(hex_str[i:i+2], 16) / 255.0 for i in (0, 2, 4)]
    def srgb_to_lin(c):
        return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
    return (srgb_to_lin(r)*strength, srgb_to_lin(g)*strength, srgb_to_lin(b)*strength, 1.0)

def apply_bevel_and_smooth(obj, width=0.04, segments=3):
    """ Applies smooth shading, Bevel modifier, and Weighted Normal for CAD AAA shading """
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    
    if hasattr(obj.data, "polygons"):
        for poly in obj.data.polygons:
            poly.use_smooth = True
            
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

def create_materials():
    """ Creates all AAA PBR and emissive materials for Sci-Fi Terrestrial Station Reference #3 """
    materials = {}
    
    # 1. Industrial Orange (#E65C00)
    mat_orange = bpy.data.materials.new(name="Mat_IndustrialOrange")
    mat_orange.use_nodes = True
    nodes = mat_orange.node_tree.nodes
    links = mat_orange.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    
    c_orange = hex_to_linear("#E65C00")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_orange
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.25
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.38
        
    tex_noise = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise.inputs:
        tex_noise.inputs['Scale'].default_value = 120.0
    if 'Detail' in tex_noise.inputs:
        tex_noise.inputs['Detail'].default_value = 4.0
        
    bump = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump.inputs:
        bump.inputs['Strength'].default_value = 0.05
    links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    materials['orange'] = mat_orange

    # 2. Graphite Chassis (#2C3E50)
    mat_graphite = bpy.data.materials.new(name="Mat_GraphiteChassis")
    mat_graphite.use_nodes = True
    nodes = mat_graphite.node_tree.nodes
    links = mat_graphite.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    
    c_graphite = hex_to_linear("#2C3E50")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_graphite
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.85
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.30
        
    tex_noise_g = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise_g.inputs:
        tex_noise_g.inputs['Scale'].default_value = 100.0
    bump_g = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump_g.inputs:
        bump_g.inputs['Strength'].default_value = 0.04
    links.new(tex_noise_g.outputs['Factor'], bump_g.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump_g.outputs['Normal'], bsdf.inputs['Normal'])
    materials['graphite'] = mat_graphite

    # 3. Hydraulic Steel (#8A95A5)
    mat_steel = bpy.data.materials.new(name="Mat_HydraulicSteel")
    mat_steel.use_nodes = True
    nodes = mat_steel.node_tree.nodes
    links = mat_steel.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    c_steel = hex_to_linear("#8A95A5")
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = c_steel
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.90
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.20
    materials['steel'] = mat_steel

    # 4. Mirror Chrome Piston
    mat_chrome = bpy.data.materials.new(name="Mat_ChromePiston")
    mat_chrome.use_nodes = True
    nodes = mat_chrome.node_tree.nodes
    links = mat_chrome.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = (0.95, 0.95, 0.98, 1.0)
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.98
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.08
    materials['chrome'] = mat_chrome

    # 5. Rocky Ground (#8C7C6B)
    mat_rock = bpy.data.materials.new(name="Mat_RockyGround")
    mat_rock.use_nodes = True
    nodes = mat_rock.node_tree.nodes
    links = mat_rock.node_tree.links
    nodes.clear()
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = hex_to_linear("#8C7C6B")
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.05
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.85
        
    tex_noise_r = nodes.new(type='ShaderNodeTexNoise')
    if 'Scale' in tex_noise_r.inputs:
        tex_noise_r.inputs['Scale'].default_value = 45.0
    if 'Detail' in tex_noise_r.inputs:
        tex_noise_r.inputs['Detail'].default_value = 8.0
    bump_r = nodes.new(type='ShaderNodeBump')
    if 'Strength' in bump_r.inputs:
        bump_r.inputs['Strength'].default_value = 0.25
    links.new(tex_noise_r.outputs['Factor'], bump_r.inputs['Height'])
    if 'Normal' in bsdf.inputs:
        links.new(bump_r.outputs['Normal'], bsdf.inputs['Normal'])
    materials['rock_ground'] = mat_rock

    # 6. Hazard Stripes Material (#F1C40F / #1A1A1A)
    mat_hazard = bpy.data.materials.new(name="Mat_HazardStripes")
    mat_hazard.use_nodes = True
    nodes = mat_hazard.node_tree.nodes
    links = mat_hazard.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    links.new(bsdf.outputs['BSDF'], out_node.inputs['Surface'])
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    mapping = nodes.new(type='ShaderNodeMapping')
    if 'Rotation' in mapping.inputs:
        mapping.inputs['Rotation'].default_value = (0, 0, math.radians(45.0))
    if 'Scale' in mapping.inputs:
        mapping.inputs['Scale'].default_value = (8.0, 8.0, 8.0)
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    
    tex_wave = nodes.new(type='ShaderNodeTexWave')
    tex_wave.wave_type = 'BANDS'
    if 'Scale' in tex_wave.inputs:
        tex_wave.inputs['Scale'].default_value = 6.0
    links.new(mapping.outputs['Vector'], tex_wave.inputs['Vector'])
    
    val_to_rgb = nodes.new(type='ShaderNodeValToRGB')
    val_to_rgb.color_ramp.interpolation = 'CONSTANT'
    val_to_rgb.color_ramp.elements[0].position = 0.5
    val_to_rgb.color_ramp.elements[0].color = hex_to_linear("#F1C40F") # Hazard Yellow
    val_to_rgb.color_ramp.elements[1].position = 0.5
    val_to_rgb.color_ramp.elements[1].color = hex_to_linear("#1A1A1A") # Hazard Dark Gray
    links.new(tex_wave.outputs['Color'], val_to_rgb.inputs['Facing'] if 'Facing' in val_to_rgb.inputs else val_to_rgb.inputs['Factor'])
    
    if 'Base Color' in bsdf.inputs:
        links.new(val_to_rgb.outputs['Color'], bsdf.inputs['Base Color'])
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = 0.20
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = 0.40
    materials['hazard'] = mat_hazard

    # 7. Amber Orange Emissive (#FF6600, Strength 10.0)
    mat_amber = bpy.data.materials.new(name="Mat_EmissiveAmber")
    mat_amber.use_nodes = True
    nodes = mat_amber.node_tree.nodes
    links = mat_amber.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    emission = nodes.new(type='ShaderNodeEmission')
    links.new(emission.outputs['Emission'], out_node.inputs['Surface'])
    
    c_amber = hex_to_linear("#FF6600")
    emission.inputs['Color'].default_value = c_amber
    emission.inputs['Strength'].default_value = 10.0
    materials['emissive_amber'] = mat_amber

    # 8. Cyan Control Emissive (#00E5FF, Strength 5.0)
    mat_cyan = bpy.data.materials.new(name="Mat_EmissiveCyan")
    mat_cyan.use_nodes = True
    nodes = mat_cyan.node_tree.nodes
    links = mat_cyan.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    emission = nodes.new(type='ShaderNodeEmission')
    links.new(emission.outputs['Emission'], out_node.inputs['Surface'])
    
    c_cyan = hex_to_linear("#00E5FF")
    emission.inputs['Color'].default_value = c_cyan
    emission.inputs['Strength'].default_value = 5.0
    materials['emissive_cyan'] = mat_cyan

    # 9. Safety Red Emissive (#FF2200, Strength 4.0)
    mat_red = bpy.data.materials.new(name="Mat_EmissiveRed")
    mat_red.use_nodes = True
    nodes = mat_red.node_tree.nodes
    links = mat_red.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    emission = nodes.new(type='ShaderNodeEmission')
    links.new(emission.outputs['Emission'], out_node.inputs['Surface'])
    emission.inputs['Color'].default_value = hex_to_linear("#FF2200")
    emission.inputs['Strength'].default_value = 4.0
    materials['emissive_red'] = mat_red

    # 10. Safety Green Emissive (#00FF44, Strength 4.0)
    mat_green = bpy.data.materials.new(name="Mat_EmissiveGreen")
    mat_green.use_nodes = True
    nodes = mat_green.node_tree.nodes
    links = mat_green.node_tree.links
    nodes.clear()
    
    out_node = nodes.new(type='ShaderNodeOutputMaterial')
    emission = nodes.new(type='ShaderNodeEmission')
    links.new(emission.outputs['Emission'], out_node.inputs['Surface'])
    emission.inputs['Color'].default_value = hex_to_linear("#00FF44")
    emission.inputs['Strength'].default_value = 4.0
    materials['emissive_green'] = mat_green

    return materials

def build_rocky_diorama_and_legs(materials):
    """ Builds ground diorama base and 4 hydraulic legs with pistons and anchor claws """
    # 1. Diorama Ground Base
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=9.5, depth=1.6, location=(0, 0, -1.2))
    ground = bpy.context.active_object
    ground.name = "Diorama_RockyGround"
    ground.scale[0] = 1.15
    ground.scale[1] = 1.05
    ground.data.materials.append(materials['rock_ground'])
    apply_bevel_and_smooth(ground, width=0.1, segments=3)

    # Sub-rocks on terrain for AAA environmental detail
    rock_coords = [
        (-6.5, -4.5, -0.4, 0.9, 0.7, 0.5),
        (7.0, -3.2, -0.4, 0.8, 1.1, 0.6),
        (-5.8, 6.2, -0.4, 1.2, 0.8, 0.5),
        (6.2, 5.8, -0.4, 0.7, 0.9, 0.4),
        (0.0, -7.8, -0.4, 1.0, 0.6, 0.5),
    ]
    for i, (rx, ry, rz, sx, sy, sz) in enumerate(rock_coords):
        bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=2, radius=1.0, location=(rx, ry, rz))
        rock = bpy.context.active_object
        rock.name = f"Ground_RockDetail_{i+1}"
        rock.scale = (sx, sy, sz)
        rock.rotation_euler = (math.radians(15*i), math.radians(25*i), math.radians(40*i))
        rock.data.materials.append(materials['rock_ground'])
        apply_bevel_and_smooth(rock, width=0.08, segments=2)

    # 2. 4 Hydraulic Legs (positioned around bunker corners)
    leg_positions = [
        (-4.2, -3.8, "Leg_FL"),
        (4.2, -3.8, "Leg_FR"),
        (-4.2, 3.8, "Leg_RL"),
        (4.2, 3.8, "Leg_RR"),
    ]
    
    for lx, ly, leg_name in leg_positions:
        # Garra de anclaje / Foot Pad
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=1.1, depth=0.35, location=(lx*1.25, ly*1.25, -0.45))
        foot = bpy.context.active_object
        foot.name = f"{leg_name}_FootPad"
        foot.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(foot, width=0.03, segments=2)
        
        # Foot anchor claws (3 claws per foot)
        for c in range(3):
            angle = c * (2.0 * math.pi / 3.0)
            cx = lx*1.25 + math.cos(angle) * 1.0
            cy = ly*1.25 + math.sin(angle) * 1.0
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(cx, cy, -0.4))
            claw = bpy.context.active_object
            claw.name = f"{leg_name}_Claw_{c+1}"
            claw.scale = (0.25, 0.6, 0.25)
            claw.rotation_euler = (0, 0, angle + math.pi/2)
            claw.data.materials.append(materials['graphite'])
            apply_bevel_and_smooth(claw, width=0.02, segments=2)

        # Outer Leg Sleeve (Hydraulic steel)
        dir_vec = Vector((lx*0.3, ly*0.3, 1.4)).normalized()
        rot_quat = Vector((0, 0, 1)).rotation_difference(dir_vec).to_euler()
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.45, depth=2.2, location=(lx*1.0, ly*1.0, 0.4))
        sleeve = bpy.context.active_object
        sleeve.name = f"{leg_name}_OuterSleeve"
        sleeve.rotation_euler = (rot_quat.x * 0.4, rot_quat.y * 0.4, rot_quat.z * 0.2)
        sleeve.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(sleeve, width=0.03, segments=2)
        
        # Piston Chrome Shaft inside
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.28, depth=2.0, location=(lx*1.12, ly*1.12, -0.05))
        piston = bpy.context.active_object
        piston.name = f"{leg_name}_ChromePiston"
        piston.rotation_euler = sleeve.rotation_euler
        piston.data.materials.append(materials['chrome'])
        apply_bevel_and_smooth(piston, width=0.02, segments=2)

        # Structural Leg Joint Mount on Bunker
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(lx*0.88, ly*0.88, 1.2))
        mount = bpy.context.active_object
        mount.name = f"{leg_name}_MountBracket"
        mount.scale = (0.7, 0.7, 0.8)
        mount.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(mount, width=0.04, segments=3)

def build_octagonal_bunker(materials):
    """ Builds massive octagonal bunker fuselage & graphite armor skeleton """
    # 1. Main Octagonal Bunker Hull
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=5.2, depth=3.8, location=(0, 0, 2.2))
    bunker = bpy.context.active_object
    bunker.name = "Bunker_MainOctagon"
    bunker.scale[0] = 1.05  # slightly oblong
    bunker.scale[1] = 1.15
    bunker.rotation_euler = (0, 0, math.radians(22.5)) # face flat to front
    bunker.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(bunker, width=0.05, segments=3)

    # 2. Lower Graphite Chassis Skirt (Base structural frame)
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=5.4, depth=1.0, location=(0, 0, 0.8))
    chassis = bpy.context.active_object
    chassis.name = "Bunker_GraphiteChassisBase"
    chassis.scale[0] = 1.06
    chassis.scale[1] = 1.16
    chassis.rotation_euler = (0, 0, math.radians(22.5))
    chassis.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(chassis, width=0.04, segments=3)

    # 3. Hazard Stripe Panels on Bunker Base Sides
    hazard_positions = [
        (-4.8, 0.0, math.radians(90)),
        (4.8, 0.0, math.radians(-90)),
        (0.0, -5.2, 0),
    ]
    for hx, hy, hrot in hazard_positions:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(hx, hy, 0.7))
        hpanel = bpy.context.active_object
        hpanel.name = "Bunker_HazardTrimPanel"
        hpanel.scale = (2.2, 0.15, 0.6)
        hpanel.rotation_euler = (0, 0, hrot)
        hpanel.data.materials.append(materials['hazard'])
        apply_bevel_and_smooth(hpanel, width=0.02, segments=2)

    # 4. Reinforced Corner Armor Pillars & Vents (Graphite)
    for i in range(8):
        angle = i * (2.0 * math.pi / 8.0) + math.radians(22.5)
        px = math.cos(angle) * 5.1 * 1.05
        py = math.sin(angle) * 5.1 * 1.15
        
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 2.3))
        pillar = bpy.context.active_object
        pillar.name = f"Bunker_ArmorPillar_{i+1}"
        pillar.scale = (0.55, 0.55, 3.4)
        pillar.rotation_euler = (0, 0, angle)
        pillar.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(pillar, width=0.03, segments=3)

    # 5. Side Armor Wall Plates with Greeble Insets
    side_plates = [
        (-4.9, 2.0, math.radians(70)),
        (4.9, 2.0, math.radians(-70)),
        (-4.9, -2.0, math.radians(110)),
        (4.9, -2.0, math.radians(-110)),
    ]
    for sx, sy, srot in side_plates:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, 2.4))
        plate = bpy.context.active_object
        plate.name = "Bunker_SideArmorPlate"
        plate.scale = (0.2, 2.6, 2.2)
        plate.rotation_euler = (0, 0, srot)
        plate.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(plate, width=0.03, segments=2)
        
        # Ventilator grilles on side plates
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx*1.02, sy*1.02, 2.4))
        vent = bpy.context.active_object
        vent.name = "Bunker_GreebleVent"
        vent.scale = (0.24, 1.8, 1.2)
        vent.rotation_euler = (0, 0, srot)
        vent.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(vent, width=0.02, segments=2)

def build_front_entrance_and_ramp(materials):
    """ Builds front airlock entrance door, grooved ramp, cyan control console, and status lights """
    front_y = -5.8

    # 1. Heavy Airlock Door Frame (Portón blindado marco naranja industrial)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, front_y, 2.1))
    frame = bpy.context.active_object
    frame.name = "Entrance_AirlockFrame"
    frame.scale = (3.2, 0.8, 2.6)
    frame.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(frame, width=0.04, segments=3)

    # Inner Recessed Airlock Door Panels
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.75, front_y - 0.1, 2.0))
    door_l = bpy.context.active_object
    door_l.name = "Entrance_DoorLeft"
    door_l.scale = (1.3, 0.3, 2.1)
    door_l.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(door_l, width=0.03, segments=2)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.75, front_y - 0.1, 2.0))
    door_r = bpy.context.active_object
    door_r.name = "Entrance_DoorRight"
    door_r.scale = (1.3, 0.3, 2.1)
    door_r.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(door_r, width=0.03, segments=2)

    # 2. Descending Grooved Metal Ramp (Rampa descendente acanalada)
    # Ramp runs from threshold at Y=-5.8 (Z=1.0) down to ground Y=-8.8 (Z=-0.4)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, front_y - 1.6, 0.35))
    ramp = bpy.context.active_object
    ramp.name = "Entrance_MetalRamp"
    ramp.scale = (2.4, 3.4, 0.2)
    ramp.rotation_euler = (math.radians(24.0), 0, 0)
    ramp.data.materials.append(materials['steel'])
    apply_bevel_and_smooth(ramp, width=0.03, segments=2)

    # Grooves / Corrugated Treads on Ramp
    for g in range(8):
        gy = front_y - 0.4 - (g * 0.38)
        gz = 0.9 - (g * 0.16)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, gy, gz))
        groove = bpy.context.active_object
        groove.name = f"Entrance_RampTread_{g+1}"
        groove.scale = (2.2, 0.08, 0.24)
        groove.rotation_euler = (math.radians(24.0), 0, 0)
        groove.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(groove, width=0.015, segments=2)

    # 3. Cyan Control Console (Consola de control cian #00E5FF)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.0, front_y - 0.4, 1.4))
    console_pedestal = bpy.context.active_object
    console_pedestal.name = "Entrance_ConsolePedestal"
    console_pedestal.scale = (0.5, 0.5, 1.2)
    console_pedestal.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(console_pedestal, width=0.02, segments=2)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(2.0, front_y - 0.55, 1.95))
    screen = bpy.context.active_object
    screen.name = "Entrance_CyanConsoleScreen"
    screen.scale = (0.65, 0.1, 0.45)
    screen.rotation_euler = (math.radians(-30.0), 0, 0)
    screen.data.materials.append(materials['emissive_cyan'])
    apply_bevel_and_smooth(screen, width=0.01, segments=2)

    # 4. Safety Status Indicators (LEDs status lights on door frame)
    led_configs = [
        (-1.7, front_y - 0.42, 3.1, materials['emissive_red']),
        (1.7, front_y - 0.42, 3.1, materials['emissive_green']),
        (-1.7, front_y - 0.42, 2.7, materials['emissive_cyan']),
        (1.7, front_y - 0.42, 2.7, materials['emissive_cyan']),
    ]
    for lx, ly, lz, mat in led_configs:
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.1, depth=0.15, location=(lx, ly, lz))
        led = bpy.context.active_object
        led.name = "Entrance_SafetyLED"
        led.rotation_euler = (math.radians(90), 0, 0)
        led.data.materials.append(mat)
        apply_bevel_and_smooth(led, width=0.01, segments=2)

def build_top_comms_module(materials):
    """ Builds top communications deck: 2 steerable satellite dishes, radar mast, 2 cylindrical tanks """
    roof_z = 4.1

    # Roof Platform Base Deck
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=4.2, depth=0.4, location=(0, 0, roof_z))
    roof = bpy.context.active_object
    roof.name = "Top_RoofDeck"
    roof.rotation_euler = (0, 0, math.radians(22.5))
    roof.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(roof, width=0.03, segments=2)

    # 1. Two Steerable Satellite Dish Antennas (Platos de antena parabólica orientables)
    dish_specs = [
        (-2.2, 1.2, roof_z + 1.2, math.radians(35.0), math.radians(-25.0), "Dish_Left"),
        (2.2, -1.0, roof_z + 1.4, math.radians(45.0), math.radians(30.0), "Dish_Right"),
    ]
    
    for dx, dy, dz, pitch, yaw, dish_name in dish_specs:
        # Dish Pedestal Mount
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.4, depth=0.8, location=(dx, dy, roof_z + 0.4))
        ped = bpy.context.active_object
        ped.name = f"{dish_name}_Pedestal"
        ped.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(ped, width=0.02, segments=2)

        # Gimbal Arm
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(dx, dy, dz - 0.2))
        gimbal = bpy.context.active_object
        gimbal.name = f"{dish_name}_Gimbal"
        gimbal.scale = (0.35, 0.35, 0.7)
        gimbal.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(gimbal, width=0.02, segments=2)

        # Parabolic Dish Reflector (Dome shape bowl)
        bpy.ops.mesh.primitive_uv_sphere_add(segments=24, ring_count=12, radius=1.6, location=(dx, dy, dz))
        dish = bpy.context.active_object
        dish.name = f"{dish_name}_Reflector"
        dish.scale[2] = 0.4  # Flatten into parabolic dish shape
        dish.rotation_euler = (pitch, 0, yaw)
        dish.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(dish, width=0.03, segments=2)

        # Dish Feed Horn and Feed Struts
        # Calculate feed tip position based on dish orientation
        rot_mat = Euler((pitch, 0, yaw)).to_matrix()
        feed_offset = rot_mat @ Vector((0, 0, 1.2))
        
        bpy.ops.mesh.primitive_cone_add(vertices=12, radius1=0.25, radius2=0.05, depth=0.6, location=(dx + feed_offset.x, dy + feed_offset.y, dz + feed_offset.z))
        feed = bpy.context.active_object
        feed.name = f"{dish_name}_FeedHorn"
        feed.rotation_euler = (pitch + math.pi, 0, yaw)
        feed.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(feed, width=0.015, segments=2)

        # Feed arm struts (3 tripod legs holding feed horn)
        for s in range(3):
            s_angle = s * (2.0 * math.pi / 3.0)
            strut_base = rot_mat @ Vector((math.cos(s_angle)*1.2, math.sin(s_angle)*1.2, 0.2))
            mid_p = (Vector((dx, dy, dz)) + strut_base + Vector((dx + feed_offset.x, dy + feed_offset.y, dz + feed_offset.z))) * 0.5
            bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.04, depth=1.3, location=mid_p)
            strut = bpy.context.active_object
            strut.name = f"{dish_name}_Strut_{s+1}"
            strut.rotation_euler = (pitch, 0, yaw + s_angle)
            strut.data.materials.append(materials['graphite'])

    # 2. Central Radar & Sensor Mast (Mástil de radares)
    mast_x, mast_y = 0.0, -0.4
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.35, depth=3.8, location=(mast_x, mast_y, roof_z + 1.9))
    mast = bpy.context.active_object
    mast.name = "Top_RadarMast"
    mast.data.materials.append(materials['steel'])
    apply_bevel_and_smooth(mast, width=0.02, segments=2)

    # Crossbar Rotating Radar Array
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mast_x, mast_y, roof_z + 3.2))
    radar_bar = bpy.context.active_object
    radar_bar.name = "Top_RadarArrayBar"
    radar_bar.scale = (2.6, 0.3, 0.4)
    radar_bar.rotation_euler = (0, 0, math.radians(35.0))
    radar_bar.data.materials.append(materials['orange'])
    apply_bevel_and_smooth(radar_bar, width=0.02, segments=2)

    # Radar Bar Emitters / Tips
    for side in [-1.2, 1.2]:
        rx = mast_x + math.cos(math.radians(35.0)) * side
        ry = mast_y + math.sin(math.radians(35.0)) * side
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.15, depth=0.5, location=(rx, ry, roof_z + 3.2))
        tip = bpy.context.active_object
        tip.name = "Top_RadarEmitter"
        tip.data.materials.append(materials['emissive_cyan'])
        apply_bevel_and_smooth(tip, width=0.01, segments=2)

    # 3. Two Top Cylindrical Fuel/Power Tanks (2 tanques/generadores cilíndricos superiores)
    tank_coords = [
        (-2.8, -2.4, roof_z + 0.85, math.radians(90), 0, "Tank_Left"),
        (2.8, 2.2, roof_z + 0.85, math.radians(90), math.radians(45), "Tank_Right"),
    ]
    for tx, ty, tz, trot_x, trot_z, tank_name in tank_coords:
        # Tank Body
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.75, depth=2.8, location=(tx, ty, tz))
        tank = bpy.context.active_object
        tank.name = f"{tank_name}_Body"
        tank.rotation_euler = (trot_x, 0, trot_z)
        tank.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(tank, width=0.03, segments=3)

        # Orange Reinforcement End Caps & Ribs
        for cap in [-1.3, 0.0, 1.3]:
            bpy.ops.mesh.primitive_torus_add(major_radius=0.77, minor_radius=0.06, location=(tx, ty, tz))
            ring = bpy.context.active_object
            ring.name = f"{tank_name}_Rib"
            ring.rotation_euler = (trot_x, 0, trot_z)
            ring.data.materials.append(materials['orange'])

        # Pipe Conduits connecting tanks to roof
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.1, depth=0.8, location=(tx, ty, tz - 0.5))
        pipe = bpy.context.active_object
        pipe.name = f"{tank_name}_Conduit"
        pipe.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(pipe, width=0.015, segments=2)

def build_aft_module(materials):
    """ Builds rear aft module block with 4 main thruster nozzles (2x2 matrix) and 2 upper double pods """
    aft_y = 5.6

    # 1. Main Aft Module Block (Popa structural housing block)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, aft_y, 2.2))
    aft_block = bpy.context.active_object
    aft_block.name = "Aft_MainBlock"
    aft_block.scale = (4.8, 2.4, 2.8)
    aft_block.data.materials.append(materials['graphite'])
    apply_bevel_and_smooth(aft_block, width=0.05, segments=3)

    # Outer Orange Side Armor Shrouds on Aft Block
    for side in [-2.5, 2.5]:
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, aft_y, 2.2))
        shroud = bpy.context.active_object
        shroud.name = "Aft_SideArmorShroud"
        shroud.scale = (0.5, 2.2, 2.6)
        shroud.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(shroud, width=0.04, segments=3)

    # 2. 4 Circular Engine Thruster Nozzles in 2x2 Matrix (4 Toberas de escape circulares principales en matriz 2x2)
    nozzle_positions = [
        (-1.3, aft_y + 1.2, 1.4, "Nozzle_BottomLeft"),
        (1.3, aft_y + 1.2, 1.4, "Nozzle_BottomRight"),
        (-1.3, aft_y + 1.2, 2.9, "Nozzle_TopLeft"),
        (1.3, aft_y + 1.2, 2.9, "Nozzle_TopRight"),
    ]
    
    for nx, ny, nz, nname in nozzle_positions:
        # Outer Metallic Nozzle Bell
        bpy.ops.mesh.primitive_cone_add(vertices=24, radius1=0.85, radius2=0.6, depth=1.2, location=(nx, ny, nz))
        nozzle = bpy.context.active_object
        nozzle.name = f"{nname}_OuterBell"
        nozzle.rotation_euler = (math.radians(-90.0), 0, 0)
        nozzle.data.materials.append(materials['steel'])
        apply_bevel_and_smooth(nozzle, width=0.03, segments=3)

        # Inner Ribbed Nozzle Ring
        bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.7, depth=0.2, location=(nx, ny + 0.5, nz))
        nring = bpy.context.active_object
        nring.name = f"{nname}_RibbedRing"
        nring.rotation_euler = (math.radians(90.0), 0, 0)
        nring.data.materials.append(materials['graphite'])
        apply_bevel_and_smooth(nring, width=0.015, segments=2)

        # Inner Emissive Amber Engine Core (#FF6600, Strength 10.0)
        bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.55, depth=0.3, location=(nx, ny + 0.2, nz))
        core = bpy.context.active_object
        core.name = f"{nname}_EmissiveCore"
        core.rotation_euler = (math.radians(90.0), 0, 0)
        core.data.materials.append(materials['emissive_amber'])
        apply_bevel_and_smooth(core, width=0.01, segments=2)

    # 3. 2 Double Pods on Top of Aft Module (2 pods dobles superiores con núcleos emisivos naranja ámbar #FF6600)
    pod_positions = [
        (-1.8, aft_y - 0.2, 4.1, "DoublePod_Left"),
        (1.8, aft_y - 0.2, 4.1, "DoublePod_Right"),
    ]
    
    for px, py, pz, pname in pod_positions:
        # Double Pod Main Housing (Orange armor casing)
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, pz))
        pod_house = bpy.context.active_object
        pod_house.name = f"{pname}_Housing"
        pod_house.scale = (1.4, 2.0, 0.9)
        pod_house.data.materials.append(materials['orange'])
        apply_bevel_and_smooth(pod_house, width=0.03, segments=3)

        # Heat Sink Fins on top of pod
        for fin in range(4):
            fy = py - 0.6 + (fin * 0.4)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, fy, pz + 0.5))
            hs_fin = bpy.context.active_object
            hs_fin.name = f"{pname}_HeatSinkFin_{fin+1}"
            hs_fin.scale = (1.2, 0.08, 0.25)
            hs_fin.data.materials.append(materials['graphite'])
            apply_bevel_and_smooth(hs_fin, width=0.01, segments=2)

        # Twin Emissive Cores per Pod (2 glowing amber cores per double pod)
        for twin in [-0.35, 0.35]:
            bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.22, depth=1.6, location=(px + twin, py, pz - 0.05))
            pcore = bpy.context.active_object
            pcore.name = f"{pname}_TwinAmberCore"
            pcore.rotation_euler = (math.radians(90.0), 0, 0)
            pcore.data.materials.append(materials['emissive_amber'])
            apply_bevel_and_smooth(pcore, width=0.015, segments=2)

def setup_studio_environment():
    """ Sets up studio camera, lighting, and background environment """
    # 1. Camera setup: Isometric 3/4 at (18.0, -22.0, 14.0) pointing to (0, 0, 1.0)
    cam_loc = Vector((18.0, -22.0, 14.0))
    target_loc = Vector((0.0, 0.0, 1.0))
    
    direction = target_loc - cam_loc
    rot_quat = direction.to_track_quat('-Z', 'Y')
    
    cam_data = bpy.data.cameras.new(name="StudioCameraData")
    cam_data.lens = 50.0 # 50mm lens
    cam_obj = bpy.data.objects.new(name="StudioCamera", object_data=cam_data)
    cam_obj.location = cam_loc
    cam_obj.rotation_euler = rot_quat.to_euler()
    
    bpy.context.scene.collection.objects.link(cam_obj)
    bpy.context.scene.camera = cam_obj

    # 2. Lighting Setup (Key Sun, Fill Area, Rim Spot/Area, Emissive Bloom helper)
    # Key Sun Light
    sun_data = bpy.data.lights.new(name="KeySunData", type='SUN')
    sun_data.energy = 4.5
    sun_data.color = (1.0, 0.96, 0.90) # Warm sunlight
    sun_obj = bpy.data.objects.new(name="KeySunLight", object_data=sun_data)
    sun_obj.location = (15.0, -15.0, 25.0)
    sun_obj.rotation_euler = (math.radians(45.0), math.radians(20.0), math.radians(-30.0))
    bpy.context.scene.collection.objects.link(sun_obj)

    # Fill Area Light
    fill_data = bpy.data.lights.new(name="FillAreaData", type='AREA')
    fill_data.energy = 250.0
    fill_data.size = 12.0
    fill_data.color = (0.75, 0.85, 1.0) # Cool fill sky tint
    fill_obj = bpy.data.objects.new(name="FillAreaLight", object_data=fill_data)
    fill_obj.location = (-18.0, -12.0, 12.0)
    fill_obj.rotation_euler = (math.radians(50.0), 0, math.radians(60.0))
    bpy.context.scene.collection.objects.link(fill_obj)

    # Rim Back Light
    rim_data = bpy.data.lights.new(name="RimBackData", type='AREA')
    rim_data.energy = 400.0
    rim_data.size = 8.0
    rim_data.color = (1.0, 0.7, 0.4) # Warm rim outline
    rim_obj = bpy.data.objects.new(name="RimBackLight", object_data=rim_data)
    rim_obj.location = (0.0, 22.0, 16.0)
    rim_obj.rotation_euler = (math.radians(-40.0), 0, 0)
    bpy.context.scene.collection.objects.link(rim_obj)

    # World Environment Background
    world = bpy.context.scene.world
    if world is None:
        world = bpy.data.worlds.new("StudioWorld")
        bpy.context.scene.world = world
    world.use_nodes = True
    bg_node = world.node_tree.nodes.get("Background")
    if bg_node:
        bg_node.inputs['Color'].default_value = (0.04, 0.05, 0.07, 1.0)
        bg_node.inputs['Strength'].default_value = 0.85

def setup_render_settings(output_png_path):
    """ Configures Cycles render engine for high quality 1920x1080 PNG preview """
    scene = bpy.context.scene
    scene.render.engine = 'CYCLES'
    if hasattr(scene, 'cycles'):
        scene.cycles.samples = 64
        scene.cycles.use_denoising = True
        scene.cycles.device = 'CPU'
        
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.render.filepath = output_png_path
    scene.render.image_settings.file_format = 'PNG'
    scene.render.image_settings.color_mode = 'RGBA'

def export_glb_file(glb_path):
    """ Exports all station mesh objects to production ready GLB file """
    bpy.ops.object.select_all(action='DESELECT')
    exclude_names = ["StudioCamera", "KeySunLight", "FillAreaLight", "RimBackLight"]
    for obj in bpy.context.scene.objects:
        if obj.name not in exclude_names:
            obj.select_set(True)
            
    os.makedirs(os.path.dirname(glb_path), exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=glb_path,
        export_format='GLB',
        use_selection=True,
        export_apply=True
    )
    print(f"GLB asset exported successfully to: {glb_path}")

def main():
    print("=== Starting Sci-Fi Terrestrial Station Comms Generation (Asset 13) ===")
    reset_scene()
    
    materials = create_materials()
    print("1. Materials created (Industrial Orange, Graphite Chassis, Hydraulic Steel, Hazard Stripes, Emissive Amber/Cyan).")
    
    build_rocky_diorama_and_legs(materials)
    print("2. Rocky ground diorama base & 4 hydraulic legs created.")
    
    build_octagonal_bunker(materials)
    print("3. Octagonal bunker main hull & graphite skeleton frame created.")
    
    build_front_entrance_and_ramp(materials)
    print("4. Front entrance airlock door, grooved ramp, cyan control console, and status LEDs created.")
    
    build_top_comms_module(materials)
    print("5. Top communications deck (2 dish antennas, radar mast, 2 cylindrical generators) created.")
    
    build_aft_module(materials)
    print("6. Aft module block (4 engine nozzles 2x2 + 2 upper double pods with amber emission) created.")

    setup_studio_environment()
    print("7. Studio environment, isometric camera (18, -22, 14) pointing to (0, 0, 1), and lighting configured.")

    preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_station_comms_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_terrestrial_station_comms.glb"

    setup_render_settings(preview_png_path)
    print("8. Rendering studio preview PNG (1920x1080)...")
    bpy.ops.render.render(write_still=True)
    print(f"Preview PNG rendered successfully to: {preview_png_path}")

    export_glb_file(glb_export_path)
    print("=== Asset 13 Generation & Export Complete! ===")

if __name__ == "__main__":
    main()
