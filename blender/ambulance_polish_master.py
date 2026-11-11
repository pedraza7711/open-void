import bpy
import math

print("=== AMBULANCE AAA POLISH & MECHANICAL FIDELITY PASS ===")
scene = bpy.context.scene

# 1. SHADE SMOOTH & SUBDIVISION ON ALL MECHANICAL OBJECTS
for obj in bpy.data.objects:
    if obj.type == 'MESH':
        name = obj.name.lower()
        # Smooth all organic/cylindrical/torus shapes
        if any(k in name for k in ['wheel', 'tire', 'shock', 'coil', 'tube', 'dome', 'cylinder', 'shackle', 'winch', 'light', 'lens', 'roll', 'pipe', 'ant', 'beacon', 'stick', 'shaft']):
            for poly in obj.data.polygons:
                poly.use_smooth = True
            if hasattr(obj.data, "use_auto_smooth"):
                obj.data.use_auto_smooth = True
                obj.data.auto_smooth_angle = math.radians(35)
                
        # Ensure Bevel & Weighted Normal on hard surface bodies
        if any(k in name for k in ['hull', 'bumper', 'hood', 'wall', 'floor', 'rack', 'box', 'tray', 'pod', 'fender', 'skid']):
            if "Bevel" not in obj.modifiers:
                bev = obj.modifiers.new(name="Bevel", type='BEVEL')
                bev.width = 0.02
                bev.segments = 3
                bev.limit_method = 'ANGLE'
                bev.angle_limit = math.radians(30.0)
                bev.harden_normals = True
            if "WeightedNormal" not in obj.modifiers:
                wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
                wn.keep_sharp = True

# 2. ENLARGE AND EMPHASIZE KEY MECHANICAL DETAILS
# Front Winch
w_spool = bpy.data.objects.get("WinchSpool")
if w_spool:
    w_spool.scale = (0.55, 0.55, 0.55)
    w_spool.location = (0.0, 3.12, 0.72)

w_hook = bpy.data.objects.get("WinchHook")
if w_hook:
    w_hook.scale = (1.4, 1.4, 1.4)
    w_hook.location = (0.0, 3.32, 0.72)

# Headlights
for hname in ["Headlight_-0.78", "Headlight_0.78"]:
    hl = bpy.data.objects.get(hname)
    if hl:
        hl.scale = (1.25, 1.25, 1.25)

# Heavy Front Bullbar / Brush Guard on Front Bumper
mat_chassis = bpy.data.materials.get("Mat_Chassis")
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.045, depth=2.1, location=(0.0, 3.05, 1.05))
bullbar = bpy.context.active_object; bullbar.name = "BullbarTop"
bullbar.rotation_euler = (0, math.pi/2, 0)
if mat_chassis: bullbar.data.materials.append(mat_chassis)
for poly in bullbar.data.polygons: poly.use_smooth = True

for bx in [-0.85, 0.85]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.045, depth=0.55, location=(bx, 2.98, 0.85))
    bpost = bpy.context.active_object; bpost.name = f"BullbarPost_{bx}"
    bpost.rotation_euler = (math.radians(-25), 0, 0)
    if mat_chassis: bpost.data.materials.append(mat_chassis)
    for poly in bpost.data.polygons: poly.use_smooth = True

# 3. HIGH FIDELITY CAMERA POSITION (DRAMATIC HERO 3/4 CLOSE-UP)
cam_obj = bpy.data.objects.get("Hero_Camera")
if cam_obj:
    cam_obj.data.lens = 38.0
    cam_obj.location = (4.8, 3.4, 2.4) # Closer, lower, more heroic and dynamic

target_obj = bpy.data.objects.get("CamTarget")
if target_obj:
    target_obj.location = (0.0, 0.6, 0.95)

# 4. LIGHTING POLISH: High contrast studio with rim highlight
sun_key = bpy.data.lights.get("Sun_Key")
if sun_key:
    sun_key.energy = 9.0
    sun_key.color = (1.0, 0.98, 0.95)

sun_rim = bpy.data.lights.get("Sun_Rim")
if sun_rim:
    sun_rim.energy = 5.0
    sun_rim.color = (0.65, 0.85, 1.0)

surg_light = bpy.data.lights.get("Surg_Bay_Light")
if surg_light:
    surg_light.energy = 7500.0
    surg_light.size = 2.2

# 5. RENDER AT 600 SAMPLES WITH AGX
scene.render.engine = 'CYCLES'
scene.cycles.samples = 600
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.filepath = r"E:\naves mmo\blender\lunar_ambulance_preview.png"
scene.view_settings.view_transform = 'AgX'
scene.view_settings.exposure = 0.55

bpy.ops.wm.save_mainfile(filepath=r"E:\naves mmo\blender\lunar_ambulance.blend")
print("Saved blend, rendering...")
bpy.ops.render.render(write_still=True)
print("SUCCESS: Polish Render Finished!")
