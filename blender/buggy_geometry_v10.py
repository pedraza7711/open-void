import bpy
import bmesh
import math
from mathutils import Vector

# =========================================================
# GEOMETRY V10 FINAL - Lunar Buggy -> 10/10 (modeling ONLY)
# Addresses auditor findings: invisible fenders, black coils,
# invisible straps/grate, low utilitarian clutter.
# Adds: bigger fenders + struts, CHROME coils/struts, thick
# chrome grate, ORANGE straps, fire extinguisher, O2 tanks,
# spare wheel, mast braces, toolbox+latch, whip antenna,
# full-height ladder, bay hose, deck bolts.
# =========================================================

scene = bpy.context.scene
print('=== GEOMETRY V10 FINAL PASS ===')

def find_mat(*subs):
    for m in bpy.data.materials:
        ml = m.name.lower()
        if any(s.lower() in ml for s in subs):
            return m
    return None

WHITE = find_mat('body','titan','white') or find_mat('metal','alu')
DARK  = find_mat('dark','frame','chassis','strut','black')
CHROME= find_mat('chrom','silver','metal')
ORANGE= find_mat('orange','tact','accent')
RED   = find_mat('red','brake') or ORANGE
if WHITE is None:
    WHITE = bpy.data.materials.new('AAA_White'); WHITE.use_nodes=True
    WHITE.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.82,0.83,0.86,1)
if DARK is None:
    DARK = bpy.data.materials.new('AAA_Dark'); DARK.use_nodes=True
    DARK.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.07,0.07,0.08,1)
if CHROME is None:
    CHROME = bpy.data.materials.new('AAA_Chrome'); CHROME.use_nodes=True
    CHROME.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.9,0.9,0.92,1)
    CHROME.node_tree.nodes['Principled BSDF'].inputs[6].default_value=1.0
if ORANGE is None:
    ORANGE = bpy.data.materials.new('AAA_Orange'); ORANGE.use_nodes=True
    ORANGE.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.95,0.45,0.08,1)
if RED is None:
    RED = bpy.data.materials.new('AAA_Red'); RED.use_nodes=True
    RED.node_tree.nodes['Principled BSDF'].inputs[0].default_value=(0.85,0.12,0.08,1)

def delete_objects_with_prefix(*prefixes):
    n = 0
    for o in list(bpy.data.objects):
        if any(o.name.startswith(p) for p in prefixes):
            bpy.data.objects.remove(o, do_unlink=True)
            n += 1
    print('Removed', n, 'prefixed objects')
    return n

def cyl_between(name, p1, p2, r, mat):
    p1 = Vector(p1); p2 = Vector(p2)
    d = p2 - p1; ln = d.length
    if ln < 1e-5: return None
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=10,
                          radius1=r, radius2=r, depth=ln)
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new(name, mesh); scene.collection.objects.link(obj)
    obj.location = (p1 + p2) * 0.5
    obj.rotation_euler = d.normalized().to_track_quat('Z','Y').to_euler()
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def torus_obj(name, center, major_r, minor_r, mat, rot=(0,0,0)):
    US, VS = 26, 8
    verts, faces, rings = [], [], []
    c = Vector(center[:3])
    for i in range(US):
        th = 2 * math.pi * i / US
        ring = []
        for j in range(VS):
            ph = 2 * math.pi * j / VS
            v = c + Vector((math.cos(th) * (major_r + minor_r*math.cos(ph)),
                            math.sin(th) * (major_r + minor_r*math.cos(ph)),
                            minor_r * math.sin(ph)))
            verts.append(v); ring.append(len(verts)-1)
        rings.append(ring)
    for i in range(US):
        i2 = (i+1) % US
        for j in range(VS):
            j2 = (j+1) % VS
            faces.append((rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2]))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces); mesh.update()
    obj = bpy.data.objects.new(name, mesh); scene.collection.objects.link(obj)
    obj.location = center; obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def arc_torus_obj(name, center, major_r, minor_r, mat):
    US, VS = 22, 8
    verts, faces, rings = [], [], []
    c = Vector(center[:3])
    for i in range(US):
        th = math.radians(-20 + 220 * i / (US - 1))
        ring = []
        for j in range(VS):
            ph = 2 * math.pi * j / VS
            v = c + Vector((0.0,
                            math.cos(th) * (major_r + minor_r*math.cos(ph)),
                            math.sin(th) * (major_r + minor_r*math.cos(ph)) + minor_r*math.sin(ph)))
            verts.append(v); ring.append(len(verts)-1)
        rings.append(ring)
    for i in range(US - 1):
        for j in range(VS):
            j2 = (j+1) % VS
            faces.append((rings[i][j], rings[i+1][j], rings[i+1][j2], rings[i][j2]))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces); mesh.update()
    obj = bpy.data.objects.new(name, mesh); scene.collection.objects.link(obj)
    obj.location = center
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def cube_obj(name, loc, scale_vec, mat, rot=(0,0,0)):
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in [
        Vector((-0.5,-0.5,-0.5)), Vector((0.5,-0.5,-0.5)), Vector((0.5,0.5,-0.5)), Vector((-0.5,0.5,-0.5)),
        Vector((-0.5,-0.5,0.5)), Vector((0.5,-0.5,0.5)), Vector((0.5,0.5,0.5)), Vector((-0.5,0.5,0.5))]]
    for f in [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        bm.faces.new([vs[i] for i in f])
    bm.normal_update()
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new(name, mesh); scene.collection.objects.link(obj)
    obj.location = loc; obj.scale = scale_vec; obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def cyl_obj(name, loc, r, h, mat, rot=(0,0,0)):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=14,
                          radius1=r, radius2=r, depth=h)
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new(name, mesh); scene.collection.objects.link(obj)
    obj.location = loc; obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def sphere_obj(name, loc, r, mat):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=r)
    mesh = bpy.data.meshes.new(name); bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new(name, mesh); scene.collection.objects.link(obj)
    obj.location = loc
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

# ---- anchors ----
body = None
for o in bpy.data.objects:
    if o.name == 'NoseArmorMain':
        body = o; break
if body is None:
    cands = [o for o in bpy.data.objects if o.type == 'MESH']
    body = max(cands, key=lambda o: len(o.data.vertices))
print('Body:', body.name)

wheels = {}
for w in ['Wheel_FL','Wheel_FR','Wheel_RL','Wheel_RR']:
    o = bpy.data.objects.get(w)
    if o: wheels[w] = o
wdata = {n: (w.location, max(w.dimensions)/2.0) for n, w in wheels.items()}
zl = min(wdata[k][0].z for k in wdata)
front_y = max(wdata[k][0].y for k in wdata)
rear_y = min(wdata[k][0].y for k in wdata)
side = 1.0 if abs(max(w[0].x for w in wdata.values())) >= abs(min(w[0].x for w in wdata.values())) else -1.0
antix = -side  # opposite side of the shovel
print('side=%s antix=%s zl=%.2f rear_y=%.2f' % (side, antix, zl, rear_y))

# ---- 1) fenders: bigger, with struts ----
delete_objects_with_prefix('Fender_', 'FenderStrut')
for k, (loc, r) in wdata.items():
    arc_torus_obj('Fender_'+k, (loc.x, loc.y, loc.z + r*0.10), r + 0.17, 0.06, WHITE)
    cyl_between('FenderStrutA_'+k, (loc.x*0.55, loc.y - 0.05, loc.z + r*0.28),
                (loc.x*0.98, loc.y, loc.z + r*0.95), 0.022, DARK)
    cyl_between('FenderStrutB_'+k, (loc.x*0.55, loc.y - 0.05, loc.z + r*0.28),
                (loc.x*0.98, loc.y, loc.z + r*0.60), 0.022, DARK)
print('Fenders + struts rebuilt')

# ---- 2) suspension coils/struts -> CHROME, bigger ----
delete_objects_with_prefix('Susp_Coil_', 'Susp_Strut_')
for k, (loc, r) in wdata.items():
    st_t = Vector((loc.x*0.78, loc.y, loc.z + r*0.75))
    st_b = Vector((loc.x*0.93, loc.y, loc.z - r*0.28))
    cyl_between('Susp_Strut_'+k, st_t, st_b, 0.05, CHROME)
    axis = (st_b - st_t).normalized(); L = (st_b - st_t).length
    for i in range(5):
        t = 0.12 + i * 0.19
        c = st_t + axis * (L * t)
        torus_obj('Susp_Coil_%s_%d' % (k, i), (c.x, c.y, c.z), 0.07, 0.016, CHROME)
print('Coils/struts chrome + enlarged')

# ---- 3) grate bars -> thicker chrome ----
delete_objects_with_prefix('GrateBar_')
grate_z = zl - 0.10
for i in range(9):
    gx = -0.8 + i * 0.2
    cyl_between('GrateBar_%d' % i, (gx, rear_y + 0.60, grate_z), (gx, rear_y - 0.25, grate_z), 0.022, CHROME)
print('Grate rebuilt thick chrome')

# ---- 4) straps -> ORANGE over cases ----
delete_objects_with_prefix('Strap_', 'Buckle_')
for o in bpy.data.objects:
    if o.type == 'MESH' and any(k in o.name.lower() for k in ['tactical','case','crate','box']) and o.dimensions.x > 0.05:
        d = o.dimensions; c = o.location
        for si in range(2):
            sy = c.y - d.y*0.20 + si*d.y*0.40
            cyl_between('Strap_%s_%d' % (o.name, si),
                        (c.x - d.x/2 - 0.03, sy, c.z + d.z/2 + 0.02),
                        (c.x + d.x/2 + 0.03, sy, c.z + d.z/2 + 0.02), 0.022, ORANGE)
            cube_obj('Buckle_%s_%d' % (o.name, si), (c.x, sy, c.z + d.z/2 + 0.02), (0.09,0.09,0.045), CHROME)
print('Straps rebuilt orange')

# ---- 5) fire extinguisher (opposite side of shovel) ----
ex_x = antix * 1.05
cyl_obj('Extinguisher', (ex_x, rear_y + 0.35, zl + 0.42), 0.05, 0.30, RED, rot=(0, math.pi/2, 0))
torus_obj('ExtClampA', (ex_x, rear_y + 0.35, zl + 0.52), 0.062, 0.009, CHROME, rot=(0, math.pi/2, 0))
torus_obj('ExtClampB', (ex_x, rear_y + 0.35, zl + 0.33), 0.062, 0.009, CHROME, rot=(0, math.pi/2, 0))
print('Extinguisher mounted')

# ---- 6) O2 tanks (2) with clamps ----
for i in range(2):
    ty = rear_y + 0.10 - i * 0.10
    cyl_obj('O2Tank_%d' % i, (ex_x, ty, zl + 0.55), 0.055, 0.38, WHITE if i == 0 else ORANGE)
    torus_obj('O2Clamp_%d' % i, (ex_x, ty, zl + 0.66), 0.062, 0.009, DARK)
    torus_obj('O2Clamp2_%d' % i, (ex_x, ty, zl + 0.44), 0.062, 0.009, DARK)
print('O2 tanks mounted')

# ---- 7) spare wheel on rear ----
torus_obj('SpareWheel', (antix*0.30, rear_y + 0.02, zl + 0.70), 0.24, 0.075, DARK, rot=(math.pi/2, 0, 0))
cyl_between('SpareMount1', (antix*0.30, rear_y + 0.08, zl + 0.42), (antix*0.30, rear_y + 0.02, zl + 0.62), 0.03, DARK)
cyl_between('SpareMount2', (antix*0.30, rear_y + 0.08, zl + 0.42), (antix*0.48, rear_y + 0.00, zl + 0.70), 0.02, DARK)
print('Spare wheel mounted')

# ---- 8) mast braces ----
mast = None
for o in bpy.data.objects:
    n = o.name.lower()
    if o.type == 'MESH' and o.location.y < 0:
        if any(k in n for k in ['mast','beacon','baliza','whip']) and o.dimensions.z > 0.3:
            mast = o; break
if mast is None:
    cands = [o for o in bpy.data.objects if o.type == 'MESH' and o.location.y < -0.5 and o.dimensions.z > 0.4]
    if cands: mast = max(cands, key=lambda o: o.location.z + o.dimensions.z/2)
if mast:
    m = mast.location
    cyl_between('MastBrace1', (m.x - 0.25, m.y - 0.1, zl + 0.15), (m.x, m.y, m.z - 0.2), 0.018, DARK)
    cyl_between('MastBrace2', (m.x + 0.25, m.y - 0.1, zl + 0.15), (m.x, m.y, m.z - 0.2), 0.018, DARK)
    print('Mast braces to', mast.name)
else:
    print('No mast found for braces')

# ---- 9) toolbox with latch on rear deck ----
deck_z = zl + 0.50
cube_obj('Toolbox', (antix*0.55, rear_y + 0.45, deck_z), (0.18, 0.12, 0.10), WHITE)
cube_obj('ToolboxLatch', (antix*0.55, rear_y + 0.45, deck_z + 0.05), (0.05, 0.05, 0.02), ORANGE)
# handle on toolbox
cyl_between('ToolboxHandle', (antix*0.55, rear_y + 0.39, deck_z + 0.10), (antix*0.55, rear_y + 0.51, deck_z + 0.10), 0.012, CHROME)
print('Toolbox mounted')

# ---- 10) whip antenna with red tip ----
cyl_obj('WhipAntenna', (antix*0.80, front_y - 0.35, zl + 0.30), 0.006, 0.55, DARK)
sphere_obj('WhipTip', (antix*0.80, front_y - 0.35, zl + 0.85), 0.02, ORANGE)
print('Whip antenna mounted')

# ---- 11) ladder full-height ----
delete_objects_with_prefix('Ladder')
for rr in range(2):
    ry = rear_y - 0.12 - rr * 0.25
    cyl_between('LadderR_%d' % rr, (antix*0.95, ry, zl + 0.05), (antix*0.95, ry, zl + 0.50), 0.02, DARK)
for j in range(3):
    zz = zl + 0.12 + j * 0.16
    cyl_between('LadderRung%d' % j, (antix*0.95, rear_y - 0.12, zz), (antix*0.95, rear_y - 0.37, zz), 0.02, CHROME)
print('Ladder full height')

# ---- 12) bay hose (orange bezier) ----
cu = bpy.data.curves.new('BayHose', 'CURVE')
cu.dimensions = '3D'; cu.bevel_depth = 0.012; cu.bevel_resolution = 4
sp = cu.splines.new('BEZIER'); sp.bezier_points.add(2)
p0 = Vector((antix*0.30, rear_y + 0.10, zl + 0.30))
p2 = Vector((antix*0.60, rear_y + 0.40, zl + 0.52))
p1 = (p0 + p2) * 0.5 + Vector((0.0, 0.10, -0.10))
for i, p in enumerate([p0, p1, p2]):
    sp.bezier_points[i].co = p
    sp.bezier_points[i].handle_left_type = 'AUTO'
    sp.bezier_points[i].handle_right_type = 'AUTO'
hose = bpy.data.objects.new('BayHose', cu); scene.collection.objects.link(hose)
if ORANGE: hose.data.materials.append(ORANGE)
if body: hose.parent = body
print('Bay hose added')

# ---- 13) deck bolts (chrome hex) ----
for (bx, by) in [(-0.6, rear_y+0.5), (0.6, rear_y+0.5), (-0.6, rear_y-0.1), (0.6, rear_y-0.1)]:
    cube_obj('DeckBolt', (bx, by, zl + 0.04), (0.045, 0.045, 0.025), CHROME)
print('Deck bolts added')

print('Total objects now:', len(bpy.data.objects))
bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')
print('=== GEOMETRY V10 FINAL PASS COMPLETE ===')