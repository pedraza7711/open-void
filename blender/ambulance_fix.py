import bpy
import math

print('=== AMBULANCE MEDICAL BAY V10 PASS ===')

# Open doors, improve cross, remove ground reflection, heroic render angle
scene = bpy.context.scene

# Open the rear doors wide to expose the medical bay
for dside in [-1, 1]:
    door = bpy.data.objects.get(f"RearDoor_{dside}")
    glass = bpy.data.objects.get(f"DoorGlass_{dside}")
    if door and glass:
        # Currently closed at -14 deg inside. Open to ~135 degrees out.
        # Pivot point is assumed center, so we translate them out then rotate
        door.rotation_euler = (0, math.radians(135 * dside), 0)
        # Shift hinge pivot roughly towards chassis side
        door.location.x = dside * 0.95
        door.location.y = -3.20

        glass.rotation_euler = (0, math.radians(135 * dside), 0)
        glass.location.x = dside * 0.95
        glass.location.y = -3.22
        print(f'Door {dside} opened fully')

# Fix Red Cross definition 
for sside in [-1, 1]:
    cv = bpy.data.objects.get(f"CrossV_{sside}")
    ch = bpy.data.objects.get(f"CrossH_{sside}")
    if cv and ch:
        # scale down slightly and pull outwards so they don't z-fight inside the wall and look like a window
        cv.scale = (0.04, 0.40, 0.70)
        ch.scale = (0.04, 0.70, 0.40)
        cv.location.x = sside * 1.05
        ch.location.x = sside * 1.05

# Emphasize medical interior for the camera
for mx in [0.55, -0.55]:
    screen = bpy.data.objects.get(f"MonitorScreen_{mx}")
    if screen:
        # Boost screen emission brightness to illuminate the inside
        mat = screen.data.materials[0]
        if mat and mat.use_nodes:
            if 'Emission Strength' in mat.node_tree.nodes['Principled BSDF'].inputs:
                mat.node_tree.nodes['Principled BSDF'].inputs['Emission Strength'].default_value = 80.0

# Add a specific overhead LED surgery light over the gurney
if 'SurgLight' not in bpy.data.objects:
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.25, depth=0.04, location=(0, -1.9, 2.25))
    slight = bpy.context.active_object
    slight.name = "SurgLight"
    mat_w = bpy.data.materials.get("Mat_LEDWhite")
    if mat_w: slight.data.materials.append(mat_w)
    
    # Internal point light for the bay
    l_data = bpy.data.lights.new(name="Bay_Internal", type='POINT')
    l_data.color = (0.8, 0.95, 1.0)
    l_data.energy = 800.0
    l_data.shadow_soft_size = 0.5
    l_obj = bpy.data.objects.new(name="Bay_Internal", object_data=l_data)
    l_obj.location = (0, -1.9, 2.1)
    bpy.context.collection.objects.link(l_obj)

# Camera setup: Rear 3/4 low angle pointing directly into the open ambulance bay
cam = bpy.data.objects.get('Studio_Camera')
if cam:
    cam.location = (-4.8, -7.5, 2.2)  # Low, close, rear-left
    cam.data.lens = 32.0             # slight wide angle to show depth
    tgt = bpy.data.objects.get("CamTarget")
    if tgt:
        tgt.location = (0.0, -2.0, 1.3) # Target the stretcher inside

scene.render.engine = 'CYCLES'
scene.cycles.samples = 600
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.filepath = r"E:\naves mmo\blender\lunar_ambulance_preview.png"
bpy.ops.wm.save_mainfile(filepath=r"E:\naves mmo\blender\lunar_ambulance.blend")
bpy.ops.render.render(write_still=True)
print('=== COMPLETADO V10 ===')