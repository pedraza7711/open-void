import bpy

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()

bpy.ops.import_scene.gltf(filepath=r"E:\naves mmo\client\previews\base.glb")

print("=== OBJETOS DENTRO DE BASE.GLB ===")
for obj in bpy.context.scene.objects:
    print(f"Objeto: {obj.name}, Tipo: {obj.type}, Materiales: {[m.name for m in obj.data.materials] if obj.type == 'MESH' and obj.data else []}")
