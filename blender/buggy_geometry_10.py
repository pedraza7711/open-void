import bpy
import bmesh
import math
from mathutils import Vector

# =========================================================
# GEOMETRY PASS - Lunar Buggy -> 10/10 (modeling only, NO textures)
# Adds real mechanical hardware visible from the 3/4 rear hero cam:
#  - double wishbone suspension (upper/lower arms + coil spring strut)
#  - hub carriers with 6 lug nuts per wheel
#  - anti-roll bars + longitudinal chassis rails + crossmembers
#  - fenders over all 4 wheels
#  - roll cage over the cockpit (2 hoops + crossbrace)
#  - rear bay: grate floor + cargo tie-down straps over cases
#  - mission tool (shovel) stowed on the side + access ladder
#  - side mirrors with arms
#  - coax cable on the parabolic dish
# =========================================================

scene = bpy.context.scene
print('=== GEOMETRY PASS START ===')

def find_mat(*subs):
    for m in bpy.data.materials:
        ml = m.name.lower()
        if any(s.lower() in ml for s in subs):
            return m
    return None

WHITE = find_mat('body','titan','white') or find_mat('metal','alu')
DARK  = find_mat('dark','frame','chassis','strut','black')
CHROME= find_mat('chrom','silver')
ORANGE= find_mat('orange','tact','accent')
if WHITE is None:
    WHITE = bpy.data.materials.new('AAA_White')
    WHITE.use_nodes = True
    WHITE.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (0.82,0.83,0.86,1)
if DARK is None:
    DARK = bpy.data.materials.new('AAA_Dark')
    DARK.use_nodes = True
    DARK.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (0.07,0.07,0.08,1)
if CHROME is None:
    CHROME = bpy.data.materials.new('AAA_Chrome')
    CHROME.use_nodes = True
    CHROME.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (0.9,0.9,0.92,1)
    CHROME.node_tree.nodes['Principled BSDF'].inputs[6].default_value = 1.0
if ORANGE is None:
    ORANGE = bpy.data.materials.new('AAA_Orange')
    ORANGE.use_nodes = True
    ORANGE.node_tree.nodes['Principled BSDF'].inputs[0].default_value = (0.95,0.45,0.08,1)

# --- pick the body object (parent for everything static) ---
def is_scenery(o):
    n = o.name.lower()
    return any(k in n for k in ['wheel','ground','reg','rock','rock_','crate','lunar_rock'])

candidates = [o for o in bpy.data.objects if o.type == 'MESH' and not is_scenery(o)]
body = None
for kw in ['buggy','body','chassis','main','hull','frame']:
    for o in candidates:
        if kw in o.name.lower():
            body = o; break
    if body: break
if body is None and candidates:
    body = max(candidates, key=lambda o: len(o.data.vertices))
print('Body parent:', body.name if body else 'NONE')

wheels = {}
for w in ['Wheel_FL','Wheel_FR','Wheel_RL','Wheel_RR']:
    o = bpy.data.objects.get(w)
    if o: wheels[w] = o
if not wheels:
    for o in bpy.data.objects:
        if o.type == 'MESH' and 'Wheel' in o.name and o.name not in wheels.values():
            wheels[o.name] = o
print('Wheels found:', list(wheels.keys()))

def new_mesh(name, verts, faces, mat, smooth=True):
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    if mat: obj.data.materials.append(mat)
    if smooth: obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def cyl_between(name, p1, p2, r, mat):
    p1 = Vector(p1); p2 = Vector(p2)
    d = p2 - p1
    ln = d.length
    if ln < 1e-5: return None
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=10,
                          radius1=r, radius2=r, depth=ln)
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = (p1 + p2) * 0.5
    obj.rotation_euler = d.normalized().to_track_quat('Z','Y').to_euler()
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def torus_obj(name, center, major_r, minor_r, mat, rot=(0,0,0)):
    # manual torus construction (bmesh.ops.create_torus removed in Blender 5.x)
    US, VS = 28, 8
    verts, faces, rings = [], [], []
    for i in range(US):
        th = 2 * math.pi * i / US
        ring = []
        for j in range(VS):
            ph = 2 * math.pi * j / VS
            c = Vector(center[:3])
            v = c + Vector(
                (math.cos(th) * (major_r + minor_r * math.cos(ph)),
                 math.sin(th) * (major_r + minor_r * math.cos(ph)),
                 minor_r * math.sin(ph)))
            verts.append(v)
            ring.append(len(verts) - 1)
        rings.append(ring)
    for i in range(US):
        i2 = (i + 1) % US
        for j in range(VS):
            j2 = (j + 1) % VS
            faces.append((rings[i][j], rings[i2][j], rings[i2][j2], rings[i][j2]))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = center
    obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def cube_obj(name, loc, scale_vec, mat, rot=(0,0,0)):
    # bmesh direct API (stable across Blender 4.x/5.x)
    bm = bmesh.new()
    vs = [bm.verts.new(v) for v in [
        Vector((-0.5,-0.5,-0.5)), Vector((0.5,-0.5,-0.5)), Vector((0.5,0.5,-0.5)), Vector((-0.5,0.5,-0.5)),
        Vector((-0.5,-0.5,0.5)), Vector((0.5,-0.5,0.5)), Vector((0.5,0.5,0.5)), Vector((-0.5,0.5,0.5))]]
    for f in [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]:
        bm.faces.new([vs[i] for i in f])
    bm.normal_update()
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh); bm.free()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = loc
    obj.scale = scale_vec
    obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

def arc_torus_obj(name, center, major_r, minor_r, mat):
    # upper-arc torus in YZ plane (hole along X) for wheel fenders
    US, VS = 24, 8
    verts, faces, rings = [], [], []
    for i in range(US):
        th = math.radians(-15 + 210 * i / (US - 1))  # -15..195 deg = top 210 deg arc
        ring = []
        for j in range(VS):
            ph = 2 * math.pi * j / VS
            c = Vector(center[:3])
            v = c + Vector(
                (0.0,
                 math.cos(th) * (major_r + minor_r * math.cos(ph)),
                 math.sin(th) * (major_r + minor_r * math.cos(ph)) + minor_r * math.sin(ph)))
            verts.append(v)
            ring.append(len(verts) - 1)
        rings.append(ring)
    for i in range(US - 1):
        for j in range(VS):
            j2 = (j + 1) % VS
            faces.append((rings[i][j], rings[i + 1][j], rings[i + 1][j2], rings[i][j2]))
    mesh = bpy.data.meshes.new(name)
    mesh.from_pydata(verts, [], faces)
    mesh.update()
    obj = bpy.data.objects.new(name, mesh)
    scene.collection.objects.link(obj)
    obj.location = center
    if mat: obj.data.materials.append(mat)
    obj.data.shade_smooth()
    if body: obj.parent = body
    return obj

# ---- 1) wheels geometry data ----
wdata = {}
for name, w in wheels.items():
    dims = w.dimensions
    r = max(dims) / 2.0
    wdata[name] = (w.location, r)

xs = [wdata[k][0].x for k in wdata]
ys = [wdata[k][0].y for k in wdata]
xsign = {}
for k in wdata:
    xsign[k] = 1.0 if wdata[k][0].x >= 0 else -1.0

# forward direction: FL/FR vs RL/RR
fl = wdata.get('Wheel_FL', list(wdata.items())[0])[0]
rl = wdata.get('Wheel_RL', (fl, 0.5))[0] if 'Wheel_RL' in wdata else fl
fwd = (fl - rl).normalized() if (fl - rl).length > 1e-5 else Vector((0,1,0))
print('Forward:', fwd)

# ---- 2) suspension per wheel ----
for k,(loc, r) in wdata.items():
    sx = xsign[k]
    hub_out = Vector((loc.x * 1.02 + sx*0.02, loc.y, loc.z))
    # upper arm: chassis pivot -> outboard top
    up_p = Vector((loc.x * 0.34, loc.y - fwd.y * 0.06, loc.z + r * 0.55))
    up_o = Vector((loc.x * 0.97, loc.y, loc.z + r * 0.16))
    cyl_between('Susp_ArmUp_'+k, up_p, up_o, 0.034, DARK)
    # lower arm
    lo_p = Vector((loc.x * 0.34, loc.y + fwd.y * 0.10, loc.z - r * 0.55))
    lo_o = Vector((loc.x * 0.97, loc.y, loc.z - r * 0.30))
    cyl_between('Susp_ArmLo_'+k, lo_p, lo_o, 0.042, DARK)
    # strut: top mount high on chassis -> bottom of lower arm
    st_t = Vector((loc.x * 0.78, loc.y, loc.z + r * 0.75))
    st_b = Vector((loc.x * 0.93, loc.y, loc.z - r * 0.28))
    body_cyl = cyl_between('Susp_Strut_'+k, st_t, st_b, 0.048, DARK)
    # spring coils: 4 torus rings along the strut axis
    axis = (st_b - st_t).normalized()
    for i in range(5):
        t = 0.12 + i * 0.19
        c = st_t + axis * ((st_b - st_t).length * t)
        torus_obj('Susp_Coil_%s_%d' % (k, i), (c.x, c.y, c.z), 0.055, 0.013, DARK)
    # hub carrier
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12,
                          radius1=r*0.30, radius2=r*0.26, depth=r*0.16)
    mesh = bpy.data.meshes.new('Hub_'+k)
    bm.to_mesh(mesh); bm.free()
    hub = bpy.data.objects.new('Hub_'+k, mesh)
    scene.collection.objects.link(hub)
    hub.location = (loc.x + sx*r*0.92, loc.y, loc.z)
    hub.rotation_euler = (0, math.pi/2, 0) if abs(fl.y - rl.y) > 0 else (0,0,0)
    hub.rotation_euler = (0, math.pi/2.0*0, math.pi/2) if sx < 0 else (0, -math.pi/2, 0)
    if DARK: hub.data.materials.append(DARK)
    hub.data.shade_smooth()
    if body: hub.parent = body
    # 6 lug nuts
    for i in range(6):
        a = i * math.pi / 3.0
        lx = loc.x + sx*(r*0.92 - r*0.10)
        ly = loc.y + math.cos(a) * r * 0.16
        lz = loc.z + math.sin(a) * r * 0.16
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=6,
                              radius1=0.016, radius2=0.016, depth=0.05)
        mesh = bpy.data.meshes.new('Lug_%s_%d' % (k, i))
        bm.to_mesh(mesh); bm.free()
        lug = bpy.data.objects.new('Lug_%s_%d' % (k, i), mesh)
        scene.collection.objects.link(lug)
        lug.location = (lx, ly, lz)
        lug.rotation_euler = (math.pi/2, 0, 0) if sx > 0 else (-math.pi/2, 0, 0)
        if CHROME: lug.data.materials.append(CHROME)
        if body: lug.parent = body

print('Suspension + hubs built')

# ---- 3) anti-roll bars (per axle) + chassis rails ----
zl = min(wdata[k][0].z for k in wdata)
for axle in [('Wheel_FL','Wheel_FR'), ('Wheel_RL','Wheel_RR')]:
    a, b = axle
    if a in wdata and b in wdata:
        cyl_between('AntiRoll_'+a, (wdata[a][0].x, wdata[a][0].y, zl - 0.18),
                    (wdata[b][0].x, wdata[b][0].y, zl - 0.18), 0.03, DARK)

# longitudinal rails along each side
side_x = [min(wdata[k][0].x for k in wdata), max(wdata[k][0].x for k in wdata)]
front_y = max(wdata[k][0].y for k in wdata)
rear_y  = min(wdata[k][0].y for k in wdata)
for sx in side_x:
    cyl_between('ChassisRail_%d' % int(sx*100), (sx*0.45, front_y + 0.05, zl + 0.18),
                (sx*0.45, rear_y - 0.05, zl + 0.18), 0.035, DARK)
# crossmembers
cyl_between('Cross_F', (-0.6, front_y - 0.15, zl + 0.10), (0.6, front_y - 0.15, zl + 0.10), 0.03, DARK)
cyl_between('Cross_R', (-0.6, rear_y + 0.15, zl + 0.10), (0.6, rear_y + 0.15, zl + 0.10), 0.03, DARK)
print('Rails + crossmembers built')

# ---- 4) fenders over all wheels (half-torus arcs) ----
for k,(loc,r) in wdata.items():
    f = arc_torus_obj('Fender_'+k, (loc.x, loc.y, loc.z), r + 0.14, 0.055, WHITE)
print('Fenders built')

# ---- 5) roll cage over cockpit ----
mid_y = (front_y + rear_y) * 0.5
z_base = max(wdata[k][0].z for k in wdata) + 0.55
zcage = z_base + 0.75
for sx in [-0.55, 0.55]:
    cu = bpy.data.curves.new('CageCurve_%d' % int(sx*100), 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = 0.045
    cu.bevel_resolution = 4
    cu.fill_mode = 'FULL'
    sp = cu.splines.new('BEZIER')
    sp.bezier_points.add(3)
    pts = [Vector((sx*0.55+0.06*sx, rear_y + 0.35, z_base-0.15)),
           Vector((sx*0.62, mid_y + 0.1, zcage)),
           Vector((sx*0.55+0.06*sx, front_y - 0.30, z_base-0.15))]
    for i,p in enumerate(pts):
        sp.bezier_points[i].co = p
        sp.bezier_points[i].handle_left_type = 'AUTO'
        sp.bezier_points[i].handle_right_type = 'AUTO'
    cage = bpy.data.objects.new('RollCage_%d' % int(sx*100), cu)
    scene.collection.objects.link(cage)
    if CHROME: cage.data.materials.append(CHROME)
    if body: cage.parent = body
# crossbrace between hoops
cyl_between('CageCross', (-0.55, mid_y + 0.15, zcage+0.12), (0.55, mid_y + 0.15, zcage+0.12), 0.04, CHROME)
print('Roll cage built')

# ---- 6) rear bay: grate floor + cargo straps ----
grate_z = zl - 0.12
for i in range(9):
    gx = -0.8 + i * 0.2
    cyl_between('GrateBar_%d' % i, (gx, rear_y + 0.60, grate_z), (gx, rear_y - 0.25, grate_z), 0.01, DARK)
# straps over tactical cases
for o in bpy.data.objects:
    if o.type == 'MESH' and any(k in o.name.lower() for k in ['tactical','case','crate','box']):
        d = o.dimensions
        c = o.location
        if d.x < 0.05: continue
        for si in range(2):
            sy = c.y - d.y*0.20 + si*d.y*0.40
            cyl_between('Strap_%s_%d' % (o.name, si),
                        (c.x - d.x/2 - 0.03, sy, c.z + d.z/2 + 0.02),
                        (c.x + d.x/2 + 0.03, sy, c.z + d.z/2 + 0.02), 0.014, DARK)
            # latch buckle
            cube_obj('Buckle_%s_%d' % (o.name, si), (c.x, sy, c.z + d.z/2 + 0.02), (0.08,0.08,0.04), CHROME)
print('Grate + straps built')

# ---- 7) mission shovel stowed on the side + access ladder ----
side = 1.0 if abs(max(xs)) >= abs(min(xs)) else -1.0
lx = side * 1.05
cyl_between('ShovelHandle', (lx*0.9, rear_y + 0.15, zl + 0.35), (lx*1.1, rear_y + 0.05, zl + 0.75), 0.024, ORANGE)
sm = cube_obj('ShovelBladeMount', (lx*1.12, rear_y + 0.03, zl + 0.78), (0.06,0.06,0.06), DARK)
sb = cube_obj('ShovelBlade', (lx*1.13, rear_y + 0.02, zl + 0.62), (0.3, 0.3*0.08, 0.3*0.6), ORANGE, rot=(0, 0.5, 0))
# ladder: 2 rails + 2 rungs on the rear side
for rr in range(2):
    ry = rear_y - 0.15 - rr*0.22
    cyl_between('LadderR_%d' % rr, (side*0.98, ry, zl + 0.08), (side*0.98, ry, zl + 0.55), 0.018, DARK)
cyl_between('LadderRung1', (side*0.98, rear_y - 0.15, zl + 0.20), (side*0.98, rear_y - 0.37, zl + 0.20), 0.018, DARK)
print('Shovel + ladder built')

# ---- 8) side mirrors ----
for k in ['Wheel_FL','Wheel_FR']:
    if k not in wdata: continue
    loc, r = wdata[k]
    sx = xsign[k]
    base = Vector((loc.x*1.12 + sx*0.1, loc.y + fwd.y*0.25, loc.z + r*0.9))
    tip  = Vector((loc.x*1.35 + sx*0.18, loc.y + fwd.y*0.28, loc.z + r*1.05))
    cyl_between('MirrorArm_'+k, base, tip, 0.016, DARK)
    mr = cube_obj('Mirror_'+k, tip + Vector((0.04*sx,0,0)), (0.22, 0.22*0.12, 0.22*0.7), WHITE, rot=(0, 0.5, sx*0.35))
print('Mirrors built')

# ---- 9) coax cable on the dish ----
feed = None; mast = None
for o in bpy.data.objects:
    n = o.name.lower()
    if feed is None and any(k in n for k in ['feed','horn','lnb','dishfeed']): feed = o
    if mast is None and any(k in n for k in ['mast','pole','antenna','tripod']): mast = o
if feed is not None and mast is not None:
    cu = bpy.data.curves.new('CoaxCable', 'CURVE')
    cu.dimensions = '3D'
    cu.bevel_depth = 0.007
    cu.bevel_resolution = 4
    sp = cu.splines.new('BEZIER')
    sp.bezier_points.add(2)
    p0 = Vector(feed.location)
    p2 = Vector(mast.location) + Vector((0,0,-0.25))
    p1 = (p0 + p2) * 0.5 + Vector((0, -0.12, -0.15))
    pts = [p0, p1, p2]
    for i,p in enumerate(pts):
        sp.bezier_points[i].co = p
        sp.bezier_points[i].handle_left_type = 'AUTO'
        sp.bezier_points[i].handle_right_type = 'AUTO'
    coax = bpy.data.objects.new('CoaxCable', cu)
    scene.collection.objects.link(coax)
    if DARK: coax.data.materials.append(DARK)
    if body: coax.parent = body
    print('Coax added from', feed.name, 'to', mast.name)
else:
    print('Coax skipped (feed=%s mast=%s)' % (feed, mast))

print('Total objects now:', len(bpy.data.objects))
bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')
print('=== GEOMETRY PASS COMPLETE ===')