import bpy

bpy.ops.object.select_all(action='SELECT')
bpy.ops.object.delete()

bpy.ops.import_scene.gltf(filepath=r"E:\naves mmo\client\previews\base.glb")

print("=== MATERIALES DENTRO DE BASE.GLB ===")
for mat in bpy.data.materials:
    print(f"Material: {mat.name}")
    if mat.use_nodes:
        for node in mat.node_tree.nodes:
            print(f"   Node: {node.name} ({node.type})")
            if node.type == 'BSDF_PRINCIPLED':
                base_color = node.inputs['Base Color'].default_value
                metallic = node.inputs['Metallic'].default_value
                roughness = node.inputs['Roughness'].default_value
                print(f"      BaseColor: {base_color[:]}, Metallic: {metallic}, Roughness: {roughness}")
