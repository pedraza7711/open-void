import bpy
import math

print('=== AMBULANCE MEDICAL BAY CUTAWAY / GURNEY DEPLOY PASS ===')
scene = bpy.context.scene

# 1. Slide the gurney/stretcher slightly out the back for full visibility
gurney = bpy.data.objects.get("GurneyBed")
mattress = bpy.data.objects.get("Mattress")
if gurney and mattress:
    gurney.location.y = -2.60
    mattress.location.y = -2.60
    print('Gurney slid out rear')

# Update gurney rails & legs
for rsx in [-0.35, 0.35]:
    rail = bpy.data.objects.get(f"BedRail_{rsx}")
    if rail: rail.location.y = -2.60

for gy in [-2.7, -1.1]:
    for gx in [-0.2, 0.2]:
        leg = bpy.data.objects.get(f"GurneyLeg_{gx}_{gy}")
        if leg: 
            # Reposition legs to match deployed stretcher
            leg.location.y = -2.60 + (gy + 1.9)

# 2. Add an IV Drip Pole attached to the gurney
if 'IVPole' not in bpy.data.objects:
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.015, depth=0.8, location=(0.28, -2.9, 1.8))
    pole = bpy.context.active_object; pole.name = "IVPole"
    mat_c = bpy.data.materials.get("Mat_Chrome")
    if mat_c: pole.data.materials.append(mat_c)

    # IV drip bag (translucent with red fluid)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.28, -2.9, 2.15))
    bag = bpy.context.active_object; bag.name = "IVBag"
    bag.scale = (0.08, 0.12, 0.18)
    mat_r = bpy.data.materials.get("Mat_RedEmissive")
    if mat_r: bag.data.materials.append(mat_r)

# 3. Pull oxygen tanks slightly towards the rear so they catch the camera
for ox in [-0.7, 0.7]:
    tank = bpy.data.objects.get(f"O2Tank_{ox}")
    valve = bpy.data.objects.get(f"O2Valve_{ox}")
    if tank: tank.location.y = -2.15
    if valve: valve.location.y = -2.15

# 4. Angled camera with direct line of sight down into the interior and stretcher
cam = bpy.data.objects.get('Studio_Camera')
if cam:
    cam.location = (-2.8, -6.8, 3.4)  # Elevated rear-left angle looking directly down onto gurney & monitors
    cam.data.lens = 38.0
    tgt = bpy.data.objects.get("CamTarget")
    if tgt:
        tgt.location = (0.0, -2.3, 1.4)

# 5. Render setup
scene.render.engine = 'CYCLES'
scene.cycles.samples = 512
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.filepath = r"E:\naves mmo\blender\lunar_ambulance_preview.png"
bpy.ops.wm.save_mainfile(filepath=r"E:\naves mmo\blender\lunar_ambulance.blend")
bpy.ops.render.render(write_still=True)
print('=== COMPLETADO GURNEY DEPLOY ===')