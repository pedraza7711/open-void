import bpy
import math

# =========================================================
# SMOOTH QA PASS - Lunar Buggy
# 1) Shade smooth + Catmull-Clark subdivision lvl1 on all large meshes
#    (kills the low-poly faceted look; render-only, GLB stays clean)
# 2) Sink wheels slightly into regolith for grounded feel
# 3) Strong rim light to separate silhouette
# 4) Render BOTH 3/4-front and 3/4-rear hero shots
# =========================================================

print('=== SMOOTH QA PASS START ===')

scene = bpy.context.scene

# ---- 1) Shade smooth everywhere ----
smooth_count = 0
for o in bpy.data.objects:
    if o.type == 'MESH':
        o.data.shade_smooth()
        smooth_count += 1
print('Shade smooth applied to', smooth_count, 'meshes')

# ---- 2) Catmull-Clark subdivision lvl1 on mid/large meshes ----
subdiv_names = ['Skid', 'FrontHood', 'Nose', 'Hood', 'Bumper', 'SkidPlate', 'Wheel',
                'Radiator', 'Rear', 'TacticalCase', 'Case', 'Dish', 'Bay', 'Diffuser',
                'LunarGround', 'Bull', 'Winch', 'Seat', 'Glass', 'Rim', 'Tire', 'Lug']
subdiv_count = 0
for o in bpy.data.objects:
    if o.type != 'MESH':
        continue
    name = o.name
    skip = any(s in name for s in ['Rivet', 'Bolt', 'Nut', 'Strut', 'Cable', 'Blade',
                                    'FanBlade', 'LED', 'Led', 'Screw', 'Hinge', 'Latch',
                                    'Vent', 'Fin', 'Ring', 'DRing', 'Beacon', 'Sensor',
                                    'Conduit', 'Hose', 'Brace', 'Torus'])
    if skip:
        continue
    if any(s in name for s in subdiv_names):
        md = o.modifiers.new(name='SmoothSubdiv', type='SUBSURF')
        md.levels = 1
        md.render_levels = 1
        md.subdivision_type = 'CATMULL_CLARK'
        subdiv_count += 1
print('Subdivision lvl1 applied to', subdiv_count, 'meshes')

# ---- 3) Sink wheels slightly into ground (z -0.09) ----
for o in bpy.data.objects:
    if o.name.startswith('Wheel_'):
        o.location.z -= 0.09
print('Wheels sunk 9cm into regolith')

# ---- 4) Rim light behind vehicle ----
if bpy.data.objects.get('Rim_Light') is None:
    rim = bpy.data.lights.new(name='Rim_Light', type='AREA')
    rim.energy = 4000.0
    rim.size = 12.0
    rim.color = (0.7, 0.85, 1.0)
    rim_obj = bpy.data.objects.new('Rim_Light', rim)
    rim_obj.location = (6.0, -8.0, 3.5)
    rim_obj.rotation_euler = (math.radians(10), 0, math.radians(-30))
    scene.collection.objects.link(rim_obj)

# ---- 5) Two hero renders ----
scene.render.engine = 'CYCLES'
scene.cycles.samples = 400
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.view_settings.view_transform = 'AgX'
scene.view_settings.exposure = 0.8

tgt = bpy.data.objects.get('FinalTarget')
if tgt is None:
    tgt = bpy.data.objects.new('FinalTarget', None); tgt.location = (0, 0, 0.9)
    scene.collection.objects.link(tgt)

def configure_cam(cam, loc, lens):
    cam.location = loc
    cam.data.lens = lens
    tt = cam.constraints.get('Track To')
    if tt is None:
        tt = cam.constraints.new(type='TRACK_TO')
    tt.target = tgt; tt.track_axis = 'TRACK_NEGATIVE_Z'; tt.up_axis = 'UP_Y'

# --- Shot A: 3/4 FRONT (shows the faceted nose, NACA, LEDs, skid plate) ---
cam_a = bpy.data.objects.get('Studio_Camera')
if cam_a is None:
    cd = bpy.data.cameras.new('Studio_Camera'); cam_a = bpy.data.objects.new('Studio_Camera', cd)
    scene.collection.objects.link(cam_a)
configure_cam(cam_a, (7.0, 10.5, 4.0), 40)
scene.camera = cam_a
scene.render.filepath = r'E:\naves mmo\blender\buggy_hero_front.png'
bpy.ops.render.render(write_still=True)
print('Hero FRONT saved')

# --- Shot B: 3/4 REAR (shows the technical bay, dish, diffuser) ---
cam_b = bpy.data.objects.get('CamHeroRear')
if cam_b is None:
    cd2 = bpy.data.cameras.new('CamHeroRear'); cam_b = bpy.data.objects.new('CamHeroRear', cd2)
    scene.collection.objects.link(cam_b)
configure_cam(cam_b, (-6.5, -8.5, 4.5), 40)
scene.camera = cam_b
scene.render.filepath = r'E:\naves mmo\blender\buggy_hero_rear.png'
bpy.ops.render.render(write_still=True)
print('Hero REAR saved')

# official preview = front
scene.camera = cam_a
scene.render.filepath = r'E:\naves mmo\blender\lunar_buggy_preview.png'
bpy.ops.render.render(write_still=True)
print('Official preview saved')

# GLB export WITHOUT subdivision (clean low-poly for game)
for o in bpy.data.objects:
    for md in list(o.modifiers):
        if md.name == 'SmoothSubdiv':
            o.modifiers.remove(md)
bpy.ops.export_scene.gltf(filepath=r'E:\naves mmo\client\assets\lunar_buggy.glb', export_format='GLB', export_animations=True)

# restore subdivision for the saved blend (source of truth keeps it)
for o in bpy.data.objects:
    if o.type == 'MESH' and any(s in o.name for s in ['Skid', 'FrontHood', 'Nose', 'Bumper', 'Radiator', 'TacticalCase', 'Dish', 'Diffuser', 'Wheel']):
        if 'SmoothSubdiv' not in o.modifiers:
            md = o.modifiers.new(name='SmoothSubdiv', type='SUBSURF')
            md.levels = 1; md.render_levels = 1

bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')
print('=== SMOOTH QA PASS COMPLETE ===')