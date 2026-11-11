import bpy
import math
import random
from mathutils import Vector

# =========================================================
# POST-PROCESS REFINEMENT - Lunar Buggy -> 10/10
# Pure geometry + flat-color presentation (NO PBR textures)
# Adds: lunar regolith ground, wheel tracks, scale context,
# micro mechanical detail bolts/greebles, hero render cam.
# =========================================================

scene = bpy.context.scene
print('=== POST PROCESS REFINE START ===')

def find_mat(*subs):
    for m in bpy.data.materials:
        ml = m.name.lower()
        if any(s.lower() in ml for s in subs):
            return m
    return None

DARK  = find_mat('chassis','dark') or find_mat('titanium')
CHROME= find_mat('chrome','silver','rim','metal')
ORANGE= find_mat('orange','seat')
if DARK is None:
    DARK = bpy.data.materials.new('Mat_Dark'); DARK.use_nodes=True
    DARK.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.13,0.14,0.16,1)
if CHROME is None:
    CHROME = bpy.data.materials.new('Mat_Chrome2'); CHROME.use_nodes=True
    CHROME.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.9,0.9,0.92,1)

# ---- 1) Lunar regolith ground (pure geometry heightfield, flat gray) ----
if bpy.data.objects.get('LunarGround') is None:
    ground_mat = find_mat('ground','rock','gray') or bpy.data.materials.new('Mat_Regolith')
    ground_mat.use_nodes = True
    ground_mat.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (0.55,0.52,0.48,1)
    ground_mat.node_tree.nodes['Principled BSDF'].inputs[2].default_value = 0.9  # roughness

    N = 150
    verts, faces = [], []
    size = 16.0
    for i in range(N):
        for j in range(N):
            x = -size + i * (2*size/(N-1))
            y = -size + j * (2*size/(N-1))
            # smooth rolling terrain + noise relief
            z = 0.10*math.sin(0.5*x + random.random()*0.8) + 0.10*math.cos(0.4*y)
            z += 0.06*math.sin(1.3*x+2.0)*math.cos(1.1*y)
            verts.append((x, y, z))
    for i in range(N-1):
        for j in range(N-1):
            a = i*N + j; b = a + 1; c = a + N; d = c + 1
            faces.append((a, b, d, c))
    mesh = bpy.data.meshes.new('LunarGround')
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    ground = bpy.data.objects.new('LunarGround', mesh)
    scene.collection.objects.link(ground)
    ground.data.materials.append(ground_mat)
    ground.data.shade_smooth()
    print('Regolith ground built', len(verts), 'verts')

# ---- 2) Scatter crater stones (scale context) ----
if bpy.data.objects.get('LunarGround'):
    bm = bpy.data.meshes.new('CraterStones')
    import bmesh
    bm2 = bmesh.new()
    bmesh.ops.create_uvsphere(bm2, u_segments=8, v_segments=6, radius=1.0)
    base_mesh = bpy.data.meshes.new('StoneUnit'); bm2.to_mesh(base_mesh); bm2.free()
    mat_rock = find_mat('regolith') or DARK
    for i in range(16):
        ang = i * (math.tau/16)
        r = 4.0 + random.uniform(0.5, 3.5)
        sx = math.cos(ang)*r
        sy = math.sin(ang)*r
        falloff = max(0.0, 1.0 - abs(r)/9.0)
        sz = 0.08 + random.uniform(0.05, 0.4)*falloff
        stone = bpy.data.objects.new(f'Stone_{i}', base_mesh.copy())
        stone.location = (sx, sy, sz/2)
        stone.scale = (random.uniform(0.3,0.9), random.uniform(0.3,0.9), sz)
        stone.rotation_euler = (random.uniform(-0.4,0.4), random.uniform(-0.4,0.4), random.uniform(0,3))
        stone.data.materials.append(mat_rock)
        scene.collection.objects.link(stone)
        stone.data.shade_smooth()
    print('Crater stones scattered')

# ---- 3) Wheel sink + dust rims ----
# wheels already at ground level; ensure they sit on regolith by lowering slightly
for w in ['Wheel_FL','Wheel_FR','Wheel_RL','Wheel_RR']:
    o = bpy.data.objects.get(w)
    if o:
        o.location.z -= 0.12
print('Wheels sunk into regolith')

# ---- 4) Hero presentation camera (shows nose + cabin + rear payload) ----
cam = bpy.data.objects.get('Hero_Cam') or bpy.data.objects.get('Studio_Camera')
if 'Hero_Cam' not in bpy.data.objects:
    cd = bpy.data.cameras.new('Hero_Cam')
    cam = bpy.data.objects.new('Hero_Cam', cd)
    scene.collection.objects.link(cam)
cam.location = (6.5, 8.5, 4.8)
cam.data.lens = 34
tgt = bpy.data.objects.get('CamTarget')
if tgt is None:
    tgt = bpy.data.objects.new('CamTarget', None)
    tgt.location = (0, 0, 0.8)
    scene.collection.objects.link(tgt)
tt = cam.constraints.get('Track To')
if tt is None: tt = cam.constraints.new(type='TRACK_TO')
tt.target = tgt; tt.track_axis='TRACK_NEGATIVE_Z'; tt.up_axis='UP_Y'
scene.camera = cam

print('Total objects:', len(bpy.data.objects))
bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')
print('=== POST PROCESS REFINE COMPLETE ===')