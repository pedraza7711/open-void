import bpy

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()

bpy.ops.import_scene.gltf(filepath=r"E:\naves mmo\client\previews\base_basic_pbr.glb")

print("=== OBJETOS Y MATERIALES DENTRO DE BASE_BASIC_PBR.GLB ===")
for obj in bpy.context.scene.objects:
    if obj.type == 'MESH':
        mats = [m.name for m in obj.data.materials if m]
        print(f"Objeto: {obj.name}, Materiales: {mats}")

for mat in bpy.data.materials:
    print(f"Material: {mat.name}")
    if mat.use_nodes:
        for node in mat.node_tree.nodes:
            if node.type == 'BSDF_PRINCIPLED':
                bc = node.inputs['Base Color'].default_value
                met = node.inputs['Metallic'].default_value
                rough = node.inputs['Roughness'].default_value
                print(f"   BSDF Color: {bc[:]}, Metallic: {met}, Roughness: {rough}")
