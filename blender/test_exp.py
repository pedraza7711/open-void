
import bpy
print('gltf in export_scene:', hasattr(bpy.ops.export_scene, 'gltf'))
print('glb_export in wm:', hasattr(bpy.ops.wm, 'glb_export'))
