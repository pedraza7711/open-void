import bpy
import math

# =========================================================
# PRESENTATION PASS - Lunar Buggy
# 1) Scale up micro hardware so it reads on camera
# 2) Add lunar regolith ground + scattered rocks (scale context)
# 3) Boost emissive materials for readability
# =========================================================

def hex_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (r**2.2, g**2.2, b**2.2, 1.0)

def upscale(name_sub, factor):
    count = 0
    for o in bpy.data.objects:
        if name_sub in o.name and o.type == 'MESH':
            o.scale = tuple(s * factor for s in o.scale)
            count += 1
    return count

print('=== PRESENTATION PASS START ===')

# ---- 1) Upscale micro-hardware for readability ----
print('Rivets upscaled:', upscale('Rivet', 2.5), 'objects')
print('Latches upscaled:', upscale('Latch', 2.2), 'objects')
print('Hinges upscaled:', upscale('Hinge', 2.2), 'objects')
print('BrakeCellSep upscaled:', upscale('BrakeCellSep', 1.6), 'objects')
print('PCB upscaled:', upscale('BayPCB', 1.5), 'objects')
print('BayLED upscaled:', upscale('BayLED', 1.8), 'objects')
print('ExhThroat upscaled:', upscale('ExhThroat', 1.5), 'objects')
print('ExhGlow upscaled:', upscale('ExhGlow', 1.5), 'objects')
print('HoodVent upscaled:', upscale('HoodVent', 1.5), 'objects')

# ---- 2) Lunar ground plane (regolith) ----
if bpy.data.objects.get('LunarGround') is None:
    # displace ground for craters
    bpy.ops.mesh.primitive_grid_add(size=60.0, x_subdivisions=120, y_subdivisions=120, location=(0, 0, -0.02))
    ground = bpy.context.active_object
    ground.name = 'LunarGround'
    ground.rotation_euler = (math.radians(90), 0, 0)

    # regolith material with bump noise
    mat = bpy.data.materials.new('Mat_LunarRegolith')
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = hex_to_linear('#9A8F82')
    bsdf.inputs['Roughness'].default_value = 1.0
    tex_coord = nodes.new('ShaderNodeTexCoord')
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 12.0
    noise.inputs['Detail'].default_value = 8.0
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.6
    bump.inputs['Distance'].default_value = 0.35
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    # color variation via mix
    mix = nodes.new('ShaderNodeMix')
    mix.data_type = 'RGBA'
    mix.inputs['Factor'].default_value = 0.35
    mix.inputs['A'].default_value = hex_to_linear('#9A8F82')
    mix.inputs['B'].default_value = hex_to_linear('#6E665C')
    links.new(noise.outputs['Fac'], mix.inputs['Factor'])
    links.new(mix.outputs[2], bsdf.inputs['Base Color'])
    out = nodes.new('ShaderNodeOutputMaterial')
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    ground.data.materials.append(mat)

    # crater: displace center slightly
    for v in ground.data.vertices:
        x, y, z = v.co
        dist = math.sqrt(x*x + y*y)
        if dist < 14.0:
            v.co.z -= 0.35 * math.exp(-dist*dist / 60.0)

    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    print('Lunar ground created')

# ---- 3) Scatter rocks around the buggy for scale context ----
rock_mat = bpy.data.materials.get('Mat_Rock')
if rock_mat is None:
    rock_mat = bpy.data.materials.new('Mat_Rock')
    rock_mat.use_nodes = True
    nodes = rock_mat.node_tree.nodes
    links = rock_mat.node_tree.links
    nodes.clear()
    bsdf = nodes.new('ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = hex_to_linear('#55504A')
    bsdf.inputs['Roughness'].default_value = 0.85
    tex_coord = nodes.new('ShaderNodeTexCoord')
    noise = nodes.new('ShaderNodeTexNoise')
    noise.inputs['Scale'].default_value = 8.0
    bump = nodes.new('ShaderNodeBump')
    bump.inputs['Strength'].default_value = 0.8
    links.new(tex_coord.outputs['Object'], noise.inputs['Vector'])
    links.new(noise.outputs['Fac'], bump.inputs['Height'])
    links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
    out = nodes.new('ShaderNodeOutputMaterial')
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    rock_mat = rock_mat  # keep

import random
random.seed(42)
rock_count = 0
for i in range(14):
    ang = random.uniform(0, 2*math.pi)
    rad = random.uniform(7.0, 18.0)
    rx = rad * math.cos(ang)
    ry = rad * math.sin(ang)
    rz = 0.18 * random.uniform(0.25, 1.0)
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=1, radius=rz, location=(rx, ry, 0.1))
    rock = bpy.context.active_object
    rock.name = f'LunarRock_{i}'
    rock.scale = (random.uniform(0.6, 1.6), random.uniform(0.6, 1.6), random.uniform(0.5, 1.3))
    rock.rotation_euler = (random.uniform(0, 3.14), random.uniform(0, 3.14), random.uniform(0, 3.14))
    rock.data.materials.append(rock_mat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    rock_count += 1
print('Rocks scattered:', rock_count)

# ---- 4) Boost emissive materials ----
for mat_name in ['Mat_LEDAmber', 'Mat_LEDWhite', 'Mat_PCBGreen', 'Mat_HeatRed']:
    m = bpy.data.materials.get(mat_name)
    if m and m.node_tree:
        bsdf = next((n for n in m.node_tree.nodes if n.type == 'BSDF_PRINCIPLED'), None)
        if bsdf and 'Emission Strength' in bsdf.inputs:
            cur = bsdf.inputs['Emission Strength'].default_value
            bsdf.inputs['Emission Strength'].default_value = cur * 2.0
            print(f'Boosted {mat_name}: {cur} -> {cur*2.0}')

bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')

# ---- 5) Render official presentation shot ----
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 300
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.view_settings.view_transform = 'AgX'
scene.view_settings.exposure = 0.7

# Move camera: hero 3/4 wide shot with the lunar ground visible
cam = bpy.data.objects.get('Studio_Camera')
cam.location = (9.5, 13.5, 6.8)
cam.data.lens = 34
tgt = bpy.data.objects.get('CamTarget')
if tgt is None:
    tgt = bpy.data.objects.new('CamTarget', None); tgt.location = (0, 0.5, 0.9); scene.collection.objects.link(tgt)
tt = cam.constraints.get('Track To')
if tt is None:
    tt = cam.constraints.new(type='TRACK_TO')
tt.target = tgt; tt.track_axis = 'TRACK_NEGATIVE_Z'; tt.up_axis = 'UP_Y'
scene.camera = cam

scene.render.filepath = r'E:\naves mmo\blender\lunar_buggy_preview.png'
bpy.ops.render.render(write_still=True)
print('=== PRESENTATION PASS COMPLETE ===')