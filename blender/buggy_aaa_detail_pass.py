import bpy
import math

# =========================================================
# AAA DETAIL PASS - Lunar Buggy (loads existing buggyCHR.blend)
# Adds micro-mechanical detail on top of the existing model
# =========================================================

def hex_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (r**2.2, g**2.2, b**2.2, 1.0)

def make_emis_mat(name, color_hex, strength):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.inputs['Base Color'].default_value = hex_to_linear(color_hex)
    bsdf.inputs['Roughness'].default_value = 0.4
    bsdf.inputs['Emission Color'].default_value = hex_to_linear(color_hex)
    bsdf.inputs['Emission Strength'].default_value = strength
    out = nodes.new(type='ShaderNodeOutputMaterial')
    links.new(bsdf.outputs['BSDF'], out.inputs['Surface'])
    return mat

def add_cube(name, loc, scale, mat, rot=(0,0,0)):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.scale = scale
    o.rotation_euler = rot
    o.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o

def add_cyl(name, loc, radius, depth, mat, rot=(0,0,0), verts=16):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.rotation_euler = rot
    o.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o

def add_torus(name, loc, major, minor, mat, rot=(0,0,0)):
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, location=loc)
    o = bpy.context.active_object
    o.name = name
    o.rotation_euler = rot
    o.data.materials.append(mat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return o

print('=== AAA DETAIL PASS START ===')

# ---- Materials: grab existing + create new emissive green/red ----
mat_chassis = bpy.data.materials.get('Mat_ChassisTitanium')
mat_body    = bpy.data.materials.get('Mat_BodyTitanium')
mat_chrome  = bpy.data.materials.get('Mat_Chrome')
mat_seat    = bpy.data.materials.get('Mat_SeatOrange')
mat_amber   = bpy.data.materials.get('Mat_LEDAmber')
mat_cyan    = bpy.data.materials.get('Mat_LEDWhite')
if mat_chassis is None: mat_chassis = mat_body
if mat_chrome is None: mat_chrome = mat_body
if mat_seat is None: mat_seat = mat_amber

mat_pcb_green = make_emis_mat('Mat_PCBGreen', '#33FF66', 18.0)
mat_heat_red  = make_emis_mat('Mat_HeatRed', '#FF4400', 22.0)

# =========================================================
# A. REAR BRAKE BAR: segment into 5 individual LED cells
# =========================================================
for i in range(7):
    sx = -0.9 + i * 0.3
    add_cube(f'BrakeCellSep_{i}', (sx, -2.62, 0.92), (0.028, 0.07, 0.09), mat_chassis)

# =========================================================
# B. HEX EXHAUSTS: inner glowing core + dark throat
# =========================================================
for ex in [-1.32, 1.32]:
    add_cyl(f'ExhThroat_{ex}', (ex, -2.42, 1.26), 0.095, 0.10, mat_chassis, rot=(math.radians(10),0,0), verts=6)
    add_cyl(f'ExhGlow_{ex}', (ex, -2.46, 1.25), 0.065, 0.05, mat_heat_red, rot=(math.radians(10),0,0), verts=6)

# =========================================================
# C. TACTICAL CASES: hinges, latches, corner rivets
# =========================================================
for cx in [-1.20, 1.20]:
    # hinge pin at back edge of each case
    add_cyl(f'CaseHinge_{cx}', (cx, -2.40, 1.05), 0.022, 0.14, mat_chrome, rot=(math.radians(90),0,0), verts=10)
    # front latch bolt (orange)
    add_cube(f'CaseLatch_{cx}', (cx, -2.66, 1.32), (0.05, 0.06, 0.07), mat_seat)
    # 4 corner rivets
    for ry in [-2.42, -2.68]:
        for rx in [-0.06, 0.06]:
            add_cyl(f'CaseRivet_{cx}_{rx}_{ry}', (cx+rx, ry, 1.10), 0.016, 0.03, mat_chrome, verts=8)

# =========================================================
# D. REAR BAY INTERNALS: PCB boards, wiring, fan blades
# =========================================================
# Two emissive PCB control boards inside the bay
for bx in [-0.62, 0.62]:
    add_cube(f'BayPCB_{bx}', (bx, -2.42, 1.42), (0.34, 0.06, 0.025), mat_pcb_green, rot=(math.radians(8),0,0))
    for li in range(4):
        lxx = bx - 0.12 + li * 0.08
        add_cube(f'BayLED_{bx}_{li}', (lxx, -2.44, 1.455), (0.015, 0.025, 0.02), mat_pcb_green)

# Fan blades (5 per existing fan housing)
for fx in [-0.62, 0.62]:
    for bl in range(5):
        ang = (bl / 5.0) * math.tau
        bx, bz = 0.10 * math.cos(ang), 0.10 * math.sin(ang)
        add_cube(f'FanBlade_{fx}_{bl}', (fx + 0.03, -1.95 + bx, 1.34 + bz),
                 (0.018, 0.10, 0.035), mat_seat, rot=(math.radians(90), 0, -ang))

# Braided control cables crossing the bay
for yi in [-0.25, 0.05]:
    add_cyl(f'BayCableA_{yi}', (0.0, -2.25 + yi, 1.44), 0.014, 1.3, mat_seat, rot=(0, math.radians(90), 0), verts=8)
    add_cyl(f'BayCableB_{yi}', (0.0, -2.25 + yi, 1.52), 0.010, 1.1, mat_chrome, rot=(0, math.radians(90), 0), verts=8)

# =========================================================
# E. ANTENNA: power cable from yoke, extra base rivets
# =========================================================
# Droop cable from yoke area down to the deck
pts = [(0.42, -2.22, 1.88), (0.42, -2.45, 1.72), (0.55, -2.60, 1.58)]
for i in range(len(pts)-1):
    p1, p2 = pts[i], pts[i+1]
    dx, dy, dz = p2[0]-p1[0], p2[1]-p1[1], p2[2]-p1[2]
    dist = math.sqrt(dx*dx+dy*dy+dz*dz)
    mx, my, mz = (p1[0]+p2[0])/2, (p1[1]+p2[1])/2, (p1[2]+p2[2])/2
    pitch = math.atan2(dz, math.sqrt(dx*dx+dy*dy))
    yaw = math.atan2(dy, dx)
    add_cyl(f'AntCable_{i}', (mx, my, mz), 0.013, dist, mat_chassis,
            rot=(math.pi/2 - pitch, 0, yaw + math.pi/2), verts=8)

# 4 extra rivets on the turntable base plate
for ra in range(4):
    ang = (ra / 4.0) * math.tau + math.radians(45)
    rx = 0.55 + 0.20 * math.cos(ang)
    ry = -2.1 + 0.20 * math.sin(ang)
    add_cyl(f'AntBaseRivet_{ra}', (rx, ry, 1.63), 0.02, 0.06, mat_chrome, verts=6)

# =========================================================
# F. FRONT NOSE: armor panel rivets + hood vents
# =========================================================
# Perimeter rivets on the frontal armor wedge
for ry in [2.62, 2.98]:
    for rx in [-0.55, 0.0, 0.55]:
        add_cyl(f'NoseRivet_{rx}_{ry}', (rx, ry, 0.74), 0.016, 0.035, mat_chrome, verts=8)

# Twin hood heat vents at the sides of the power bulge
for vx in [-0.78, 0.78]:
    for vk in range(6):
        vy = 1.55 + vk * 0.12
        add_cube(f'HoodVent_{vx}_{vk}', (vx, vy, 1.06), (0.06, 0.055, 0.02), mat_chassis,
                 rot=(math.radians(-20), 0, math.radians(15 * (1 if vx < 0 else -1))))

# =========================================================
# G. Frame: extra cross-braces on the roll cage
# =========================================================
for yb in [-0.4, 0.9]:
    add_cyl(f'CageXBrace_{yb}', (0.0, yb, 1.86), 0.05, 2.2, mat_chassis, rot=(0, math.radians(90), 0), verts=10)

print('=== AAA DETAIL PASS COMPLETE ===')

# Save the blend with the added detail
bpy.ops.wm.save_mainfile(filepath=r'E:\naves mmo\blender\buggyCHR.blend')

# Render official preview with high samples
scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 200
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.view_settings.view_transform = 'AgX'
scene.view_settings.exposure = 0.55
scene.render.filepath = r'E:\naves mmo\blender\lunar_buggy_preview.png'
bpy.ops.render.render(write_still=True)
print('=== PREVIEW RENDERED ===')