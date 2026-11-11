import bpy

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()

bpy.ops.import_scene.gltf(filepath=r"E:\naves mmo\client\previews\base.glb")

print("=== OBJETO GLB REVISIÓN ===")
for obj in bpy.context.scene.objects:
    print(f"Objeto: {obj.name}, Tipo: {obj.type}, Dimensiones: {obj.dimensions}")
