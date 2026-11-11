import bpy
import math
import random

# =========================================================
# WEAR + FINAL PRESENTATION PASS - Lunar Buggy
# 1) Procedural grunge/wear on body & chassis materials
# 2) Wheel tracks in the regolith
# 3) Final camera: 3/4 rear close (proven 8/10 framing)
# =========================================================

def hex_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    return (int(hex_str[0:2],16)/255.0**0, 0, 0)  # unused placeholder

print('=== WEAR + FINAL PRESENTATION START ===')

# ---- 1) Add procedural grunge/wear to body titanium ----
mat_body = bpy.data.materials.get('Mat_BodyTitanium')
if mat_body and mat_body.node_tree:
    nodes = mat_body.node_tree.nodes
    links = mat_body.node_tree.links
    bsdf = next((n for n in nodes if n.type == 'BSDF_PRINCIPLED'), None)
    if bsdf:
        # grunge noise -> mix dark dust color into base color
        tex_coord = nodes.new('ShaderNodeTexCoord')
        grunge = nodes.new('ShaderNodeTexNoise')
        grunge.inputs['Scale'].default_value = 30.0
        grunge.inputs['Detail'].default_value = 10.0
        grunge.inputs['Roughness'].default_value = 0.7
        mix = nodes.new('ShaderNodeMix')
        mix.data_type = 'RGBA'
        mix.inputs['Factor'].default_value = 0.18
        mix.inputs['A'].default_value = (0.97, 0.98, 1.0, 1.0)
        mix.inputs['B'].default_value = (0.25, 0.26, 0.28, 1.0)  # lunar dust
        links.new(tex_coord.outputs['Object'], grunge.inputs['Vector'])
        links.new(grunge.outputs['Fac'], mix.inputs['Factor'])
        # wire mix -> base color (replace existing color link if any)
        for l in list(links):
            if l.to_socket == bsdf.inputs['Base Color']:
                links.remove(l)
        links.new(mix.outputs[2], bsdf.inputs['Base Color'])
        print('Body grunge added')

# ---- 2) Wheel tracks in regolith ----
ground = bpy.data.objects.get('LunarGround')
if ground and ground.type == 'MESH':
    # displace strips where wheels run (y from -2.3 to 2.3, x at +/-1.5)
    me = ground.data
    # add vertex group manually via python
    import numpy as np  # not available in background? fallback plain loop
    for v in me.vertices:
        x, y, z = v.co
        # two wheel tracks along Y
        for track_x in (-1.5, 1.5):
            if abs(x - track_x) < 0.85 and -2.3 < y < 2.3:
                depth = 0.12 * math.cos(abs(x - track_x) / 0.85 * math.pi / 2)
                v.co.z -= depth
    me.update()
    print('Wheel tracks carved')

# ---- 3) Final camera: 3/4 rear (proven framing) ----
scene = bpy.context.scene
cam = bpy.data.objects.get('Studio_Camera')
if cam is None:
    cam_data = bpy.data.cameras.new('Studio_Camera')
    cam = bpy.data.objects.new('Studio_Camera', cam_data)
    scene.collection.objects.link(cam)
cam.location = (-6.5, -6.0, 4.2)
cam.data.lens = 38
tgt = bpy.data.objects.get('CamTarget')
if tgt is None:
    tgt = bpy.data.objects.new('CamTarget', None)
    tgt.location = (0.0, 0.0, 0.9)
    scene.collection.objects.link(tgt)
tt = cam.constraints.get('Track To')
if tt is None:
    tt = cam.constraints.new(type='TRACK_TO')
tt.target = tgt; tt.track_axis = 'TRACK_NEGATIVE_Z'; tt.up_axis = 'UP_Y'
scene.camera = cam

# ---- 4) Render final with good exposure ----
scene.render.engine = 'CYCLES'
scene.cycles.samples = 400
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.view_settings.view_transform = 'AgX'
scene.view_settings.exposure = 0.75
scene.render.filepath = r'E:\naves mmo\blender\lunar_buggy_preview.png'
bpy.ops.render.render(write_still=True)

bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')
print('=== WEAR + FINAL PRESENTATION COMPLETE ===')