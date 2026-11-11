
import bpy

print("Cameras in scene:", [o.name for o in bpy.data.objects if o.type == 'CAMERA'])
cam = bpy.context.scene.camera
print("Active camera:", cam.name, "at location:", cam.location, "rotation:", cam.rotation_euler)

print("Lights in scene:")
for o in bpy.data.objects:
    if o.type == 'LIGHT':
        print(f"  Light {o.name}: type={o.data.type}, energy={o.data.energy}, loc={o.location}")

print("Total mesh objects:", len([o for o in bpy.data.objects if o.type == 'MESH']))
