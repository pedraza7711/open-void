import bpy
import math

def create_mesh_object(name, verts, faces, uvs=None, material=None, collection=None):
    mesh = bpy.data.meshes.new(name + "_mesh")
    obj = bpy.data.objects.new(name, mesh)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    if material:
        obj.data.materials.append(material)
    target_coll = collection or bpy.context.scene.collection
    target_coll.objects.link(obj)
    return obj

def create_box(name, center, size, material=None, collection=None):
    cx, cy, cz = center
    sx, sy, sz = size[0]/2.0, size[1]/2.0, size[2]/2.0
    verts = [
        (cx - sx, cy - sy, cz - sz),
        (cx + sx, cy - sy, cz - sz),
        (cx + sx, cy + sy, cz - sz),
        (cx - sx, cy + sy, cz - sz),
        (cx - sx, cy - sy, cz + sz),
        (cx + sx, cy - sy, cz + sz),
        (cx + sx, cy + sy, cz + sz),
        (cx - sx, cy + sy, cz + sz),
    ]
    faces = [
        (0, 1, 2, 3), # bottom
        (4, 7, 6, 5), # top
        (0, 4, 5, 1), # front
        (1, 5, 6, 2), # right
        (2, 6, 7, 3), # back
        (3, 7, 4, 0), # left
    ]
    return create_mesh_object(name, verts, faces, material=material, collection=collection)

# Clear existing
for obj in list(bpy.data.objects):
    bpy.data.objects.remove(obj, do_unlink=True)

test_box = create_box("TestBox", (0,0,0), (2,2,2))
print("Test box created successfully:", test_box.name)
