
import bpy
print("gltf in export_scene:", hasattr(bpy.ops.export_scene, "gltf"))
print("gltf in wm:", hasattr(bpy.ops.wm, "gltf_export"))
for op in dir(bpy.ops.export_scene):
    if "gltf" in op or "glb" in op:
        print("export_scene op:", op)
for op in dir(bpy.ops.wm):
    if "gltf" in op or "glb" in op:
        print("wm op:", op)
