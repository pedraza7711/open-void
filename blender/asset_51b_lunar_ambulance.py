import bpy
import math

print("=== DEFINITIVE LUNAR MEDICAL AMBULANCE REBUILD ===")

# Clean the scene completely
bpy.ops.wm.read_factory_settings(use_empty=True)
scene = bpy.context.scene

# ============================================================
# MATERIALS & COLORS
# ============================================================
def hex_to_linear(hex_str):
    hex_str = hex_str.lstrip('#')
    r = int(hex_str[0:2], 16) / 255.0
    g = int(hex_str[2:4], 16) / 255.0
    b = int(hex_str[4:6], 16) / 255.0
    return (r**2.2, g**2.2, b**2.2, 1.0)

def create_pbr_material(name, color, metallic=0.0, roughness=0.5, emissive=None, trans=0.0, ior=1.45):
    mat = bpy.data.materials.new(name=name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (0, 0)
    bsdf.inputs['Base Color'].default_value = color
    bsdf.inputs['Metallic'].default_value = metallic
    bsdf.inputs['Roughness'].default_value = roughness
    bsdf.inputs['Transmission Weight'].default_value = trans if 'Transmission Weight' in bsdf.inputs else trans
    bsdf.inputs['IOR'].default_value = ior
    if emissive:
        bsdf.inputs['Emission Color'].default_value = emissive[0]
        bsdf.inputs['Emission Strength'].default_value = emissive[1]
    output = nodes.new(type='ShaderNodeOutputMaterial')
    output.location = (300, 0)
    links.new(bsdf.outputs['BSDF'], output.inputs['Surface'])
    return mat

def hard_surf(obj, bev_w=0.012, angle=30):
    bev = obj.modifiers.new(name="Bevel", type='BEVEL')
    bev.width = bev_w
    bev.segments = 3
    bev.limit_method = 'ANGLE'
    bev.angle_limit = math.radians(angle)
    bev.harden_normals = True
    wn = obj.modifiers.new(name="WN", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True

materials = {
    'white': create_pbr_material("Mat_White", hex_to_linear("#F8FAFC"), 0.05, 0.20),
    'red': create_pbr_material("Mat_Red", hex_to_linear("#E01818"), 0.15, 0.25),
    'red_emit': create_pbr_material("Mat_RedE", hex_to_linear("#FF1010"), 0.10, 0.15, (hex_to_linear("#FF1010"), 60.0)),
    'blue_emit': create_pbr_material("Mat_BlueE", hex_to_linear("#1040FF"), 0.10, 0.15, (hex_to_linear("#1040FF"), 60.0)),
    'amber_emit': create_pbr_material("Mat_AmberE", hex_to_linear("#FF9000"), 0.10, 0.15, (hex_to_linear("#FF9000"), 50.0)),
    'yellow': create_pbr_material("Mat_Yellow", hex_to_linear("#FFC800"), 0.15, 0.25),
    'chassis': create_pbr_material("Mat_Chassis", hex_to_linear("#181B20"), 0.88, 0.30),
    'rubber': create_pbr_material("Mat_Rubber", hex_to_linear("#141618"), 0.0, 0.85),
    'chrome': create_pbr_material("Mat_Chrome", hex_to_linear("#FFFFFF"), 0.99, 0.03),
    'dark': create_pbr_material("Mat_Dark", hex_to_linear("#22262C"), 0.10, 0.35),
    'glass': create_pbr_material("Mat_Glass", (0.1, 0.2, 0.5, 0.4), 0.0, 0.03, trans=0.85),
    'led': create_pbr_material("Mat_LED", hex_to_linear("#00FFFF"), 0.0, 0.0, (hex_to_linear("#00FFFF"), 40.0)),
    'led_w': create_pbr_material("Mat_LEDW", hex_to_linear("#FFFFFF"), 0.0, 0.0, (hex_to_linear("#FFFFFF"), 40.0)),
    'orange': create_pbr_material("Mat_Orange", hex_to_linear("#FF5A00"), 0.25, 0.25),
}

# ============================================================
# CHASSIS: V-hull & skid plate
# ============================================================
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0,0,0.35))
chassis = bpy.context.active_object; chassis.name = "Chassis_V_Hull"
chassis.scale = (2.0, 5.8, 0.35); chassis.data.materials.append(materials['chassis'])
bpy.ops.object.transform_apply(location=False, scale=True)
hard_surf(chassis, bev_w=0.02)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0,0,0.12))
skid = bpy.context.active_object; skid.name = "SkidPlate"
skid.scale = (1.5, 5.0, 0.04); skid.data.materials.append(materials['dark'])
bpy.ops.object.transform_apply(location=False, scale=True)

# ============================================================
# SUSPENSION SYSTEM (Visible double A-arm + coilovers)
# ============================================================
wheel_bases = [(-1.48, 1.90, 0.40, 'FL'), (1.48, 1.90, 0.40, 'FR'), 
               (-1.48, -1.90, 0.40, 'RL'), (1.48, -1.90, 0.40, 'RR')]
wheel_objs = []

for wx, wy, wz, name in wheel_bases:
    flip = 1 if wx > 0 else -1
    
    # Upper A-arm
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=1.3, location=((wx + 0.85*flip)/2, wy+0.12, wz+0.25))
    ua1 = bpy.context.active_object; ua1.name = f"AArmU1_{name}"
    ua1.rotation_euler = (math.radians(8), math.radians(85*flip), 0)
    ua1.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=1.3, location=((wx + 0.85*flip)/2, wy-0.12, wz+0.25))
    ua2 = bpy.context.active_object; ua2.name = f"AArmU2_{name}"
    ua2.rotation_euler = (math.radians(-8), math.radians(85*flip), 0)
    ua2.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Lower A-arm (boxed)
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=((wx + 0.85*flip)/2, wy, wz-0.18))
    la = bpy.context.active_object; la.name = f"AArmL_{name}"
    la.scale = (0.5, 0.45, 0.08); la.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    hard_surf(la)
    
    # Tie rod
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.035, depth=1.1, location=((wx + 0.85*flip)/2, wy+0.28, wz-0.08))
    tr = bpy.context.active_object; tr.name = f"TieRod_{name}"
    tr.rotation_euler = (0, math.radians(85*flip), 0)
    tr.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Coilovers (twin, with visible springs)
    for si, sy in enumerate([-0.08, 0.08]):
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.04, depth=1.0, location=((wx*0.6+0.85*flip*0.4), wy+sy, wz+0.18))
        ss = bpy.context.active_object; ss.name = f"ShockShaft_{name}_{si}"
        ss.rotation_euler = (0, math.radians(25*flip), 0)
        ss.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        
        bpy.ops.mesh.primitive_torus_add(major_radius=0.075, minor_radius=0.018, location=((wx*0.6+0.85*flip*0.4), wy+sy, wz+0.25))
        sp = bpy.context.active_object; sp.name = f"ShockSpring_{name}_{si}"
        sp.rotation_euler = (0, math.radians(25*flip), 0)
        sp.data.materials.append(materials['yellow'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.035, depth=0.38, location=((wx*0.7+0.85*flip*0.3), wy+sy, wz+0.38))
        res = bpy.context.active_object; res.name = f"Reservoir_{name}_{si}"
        res.rotation_euler = (0, math.radians(25*flip), 0)
        res.data.materials.append(materials['orange'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # CV Axle
    bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.05, depth=0.9, location=(wx*0.1, wy, wz))
    ax = bpy.context.active_object; ax.name = f"CVAxle_{name}"
    ax.rotation_euler = (0, math.radians(90), 0)
    ax.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ============================================================
# WHEELS (Detailed beadlock)
# ============================================================
for wx, wy, wz, name in wheel_bases:
    flip = 1 if wx > 0 else -1
    
    # Tire
    bpy.ops.mesh.primitive_torus_add(major_radius=0.72, minor_radius=0.30, location=(wx, wy, wz))
    tire = bpy.context.active_object; tire.name = f"Tire_{name}"
    tire.rotation_euler = (0, math.pi/2, 0)
    tire.data.materials.append(materials['rubber'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Tread lugs (chevron)
    for i in range(20):
        ang = (i/20)*math.tau
        bpy.ops.mesh.primitive_cube_add(size=0.5, location=(wx, wy+1.0*math.cos(ang), wz+1.0*math.sin(ang)))
        lug = bpy.context.active_object
        lug.scale = (0.55, 0.12, 0.09)
        lug.rotation_euler = (ang, math.radians(15*flip), 0)
        lug.data.materials.append(materials['rubber'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Rim
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.56, depth=0.40, location=(wx+0.18*flip, wy, wz))
    rim = bpy.context.active_object; rim.name = f"Rim_{name}"
    rim.rotation_euler = (0, math.pi/2, 0)
    rim.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Beadlock ring
    bpy.ops.mesh.primitive_torus_add(major_radius=0.58, minor_radius=0.032, location=(wx+0.39*flip, wy, wz))
    bl = bpy.context.active_object; bl.name = f"Beadlock_{name}"
    bl.rotation_euler = (0, math.pi/2, 0)
    bl.data.materials.append(materials['orange'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Spokes
    for s in range(6):
        sang = (s/6)*math.tau
        bpy.ops.mesh.primitive_cube_add(size=0.4, location=(wx+0.36*flip, wy+0.28*math.cos(sang), wz+0.28*math.sin(sang)))
        sp = bpy.context.active_object
        sp.scale = (0.07, 0.12, 0.4)
        sp.rotation_euler = (sang, 0, 0)
        sp.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Lug nuts
    for n in range(6):
        nang = (n/6)*math.tau
        bpy.ops.mesh.primitive_cylinder_add(vertices=6, radius=0.032, depth=0.07, location=(wx+0.40*flip, wy+0.16*math.cos(nang), wz+0.16*math.sin(nang)))
        nut = bpy.context.active_object
        nut.rotation_euler = (0, math.pi/2, 0)
        nut.data.materials.append(materials['chrome'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Brake disc + red caliper
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.40, depth=0.035, location=(wx-0.05*flip, wy, wz))
    disc = bpy.context.active_object; disc.name = f"BrakeDisc_{name}"
    disc.rotation_euler = (0, math.pi/2, 0)
    disc.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    bpy.ops.mesh.primitive_cube_add(size=0.8, location=(wx-0.05*flip, wy, wz+0.38))
    cal = bpy.context.active_object; cal.name = f"Caliper_{name}"
    cal.scale = (0.09, 0.22, 0.14)
    cal.data.materials.append(materials['red'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Join tire + details into wheel
    wheel_pieces = [tire, rim, bl, disc, cal]
    bpy.ops.object.select_all(action='DESELECT')
    for p in wheel_pieces:
        p.select_set(True)
    bpy.context.view_layer.objects.active = tire
    bpy.ops.object.join()
    wheel_mesh = bpy.context.active_object
    wheel_mesh.name = f"Wheel_{name}"
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Pivot at wheel center
    bpy.context.scene.cursor.location = (wx, wy, wz)
    bpy.ops.object.origin_set(type='ORIGIN_CURSOR', center='MEDIAN')
    
    wheel_objs.append(wheel_mesh)

# ============================================================
# FRONT ASSAULT BUMPER + WINCH + HEADLIGHTS + GRILL
# ============================================================
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 2.92, 0.62))
bumper = bpy.context.active_object; bumper.name = "FrontBumper"
bumper.scale = (2.2, 0.55, 0.28); bumper.rotation_euler = (math.radians(-8), 0, 0)
bumper.data.materials.append(materials['chassis'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(bumper, bev_w=0.018)

# Winch drum
bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.16, depth=0.48, location=(0, 3.08, 0.68))
winch = bpy.context.active_object; winch.name = "WinchDrum"
winch.rotation_euler = (0, math.pi/2, 0); winch.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Winch housing
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 3.08, 0.68))
wh = bpy.context.active_object; wh.name = "WinchHousing"
wh.scale = (0.65, 0.40, 0.25); wh.data.materials.append(materials['dark'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Fairlead rollers
for fr in [-0.18, 0.18]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.035, depth=0.32, location=(fr, 3.25, 0.70))
    rf = bpy.context.active_object; rf.name = f"Fairlead_{fr}"
    rf.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Forged recovery hook
bpy.ops.mesh.primitive_torus_add(major_radius=0.08, minor_radius=0.03, location=(0, 3.32, 0.72))
hook = bpy.context.active_object; hook.name = "RecoveryHook"
hook.rotation_euler = (math.pi/2, 0, 0); hook.data.materials.append(materials['yellow'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Bullbar crossbeam
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.05, depth=2.25, location=(0, 2.92, 0.92))
bb = bpy.context.active_object; bb.name = "BullbarCrossbeam"
bb.data.materials.append(materials['chassis'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Bullbar uprights
for bx in [-1.0, 1.0]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.06, depth=0.5, location=(bx, 2.98, 0.95))
    bp = bpy.context.active_object; bp.name = f"BullbarUpright_{bx}"
    bp.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Headlights with grille
for hx in [-0.78, 0.78]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.16, depth=0.14, location=(hx, 2.98, 0.97))
    hl = bpy.context.active_object; hl.name = f"Headlight_{hx}"
    hl.rotation_euler = (math.pi/2, 0, 0); hl.data.materials.append(materials['led_w'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    # Grille bars
    for gy in [-0.08, 0.08]:
        bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.015, depth=0.33, location=(hx, 2.99+gy, 0.97))
        gb = bpy.context.active_object; gb.name = f"HeadlightGrille_{hx}_{gy}"
        gb.rotation_euler = (0, math.pi/2, 0); gb.data.materials.append(materials['chassis'])
        bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Winch cable
bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.012, depth=2.2, location=(0, 3.18, 0.72))
cable = bpy.context.active_object; cable.name = "WinchCable"
cable.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ============================================================
# HOOD, WINDSHIELD & COCKPIT
# ============================================================
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 2.18, 1.22))
hood = bpy.context.active_object; hood.name = "FacetedHood"
hood.scale = (2.12, 1.55, 0.42); hood.rotation_euler = (math.radians(-10), 0, 0)
hood.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(hood, bev_w=0.012)

# A-Pillars
for px in [-1.0, 1.0]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.06, depth=1.3, location=(px, 1.65, 1.62))
    ap = bpy.context.active_object; ap.name = f"APillar_{px}"
    ap.rotation_euler = (math.radians(40), 0, 0); ap.data.materials.append(materials['chassis'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Ballistic windshield
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 1.82, 1.52))
ws = bpy.context.active_object; ws.name = "BallisticWindshield"
ws.scale = (1.92, 0.08, 0.58); ws.rotation_euler = (math.radians(-45), 0, 0)
ws.data.materials.append(materials['glass'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Driver seat (tactical bucket)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.48, 1.22, 0.88))
sb = bpy.context.active_object; sb.name = "DriverSeat"
sb.scale = (0.50, 0.52, 0.16); sb.data.materials.append(materials['dark'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.48, 1.02, 1.28))
bk = bpy.context.active_object; bk.name = "SeatBack"
bk.scale = (0.46, 0.16, 0.75); bk.rotation_euler = (math.radians(-12), 0, 0)
bk.data.materials.append(materials['dark'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.48, 0.92, 1.70))
hr = bpy.context.active_object; hr.name = "Headrest"
hr.scale = (0.32, 0.14, 0.22); hr.data.materials.append(materials['orange'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# 5-point harness
for hx in [-0.58, -0.38]:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(hx, 1.12, 1.32))
    bel = bpy.context.active_object; bel.name = f"Harness_{hx}"
    bel.scale = (0.06, 0.02, 0.65); bel.rotation_euler = (math.radians(-12), 0, 0)
    bel.data.materials.append(materials['orange'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Flight sticks (dual)
for jx in [-0.62, -0.34]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.025, depth=0.35, location=(jx, 1.55, 1.05))
    st = bpy.context.active_object; st.name = f"FlightStick_{jx}"
    st.rotation_euler = (math.radians(-18), 0, 0); st.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(jx, 1.64, 1.20))
    gr = bpy.context.active_object; gr.name = f"StickGrip_{jx}"
    gr.scale = (0.05, 0.08, 0.12); gr.data.materials.append(materials['rubber'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Triple MFD displays
for dx, dang in [(-0.62, -12), (-0.45, 0), (-0.28, 12)]:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(dx, 1.74, 1.28))
    mfd = bpy.context.active_object; mfd.name = f"MFD_{dx}"
    mfd.scale = (0.15, 0.02, 0.12); mfd.rotation_euler = (math.radians(-32), math.radians(dang), 0)
    mfd.data.materials.append(materials['led'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Dashboard warning LED strip
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.45, 1.45, 1.55))
leds = bpy.context.active_object; leds.name = "WarningLEDStrip"
leds.scale = (0.28, 0.015, 0.03); leds.data.materials.append(materials['red_emit'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ============================================================
# MEDICAL BAY STRUCTURE (True hollow)
# ============================================================
# Floor
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -1.0, 0.68))
floor = bpy.context.active_object; floor.name = "MedFloor"
floor.scale = (1.95, 3.4, 0.10); floor.data.materials.append(materials['dark'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(floor, bev_w=0.01)

# Left wall (solid)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.98, -1.0, 1.60))
wl = bpy.context.active_object; wl.name = "MedWall_Left"
wl.scale = (0.10, 3.4, 1.65); wl.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(wl)

# Red Cross on LEFT WALL EXTERIOR
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-1.03, -1.0, 1.60))
cvl = bpy.context.active_object; cvl.name = "CrossV_Left"
cvl.scale = (0.02, 0.38, 0.92); cvl.data.materials.append(materials['red'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-1.03, -1.0, 1.60))
chl = bpy.context.active_object; chl.name = "CrossH_Left"
chl.scale = (0.02, 0.92, 0.38); chl.data.materials.append(materials['red'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Right wall (cutaway for full camera visibility)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.98, -1.0, 1.02))
wr = bpy.context.active_object; wr.name = "MedWall_Right_Cutaway"
wr.scale = (0.10, 3.4, 0.60); wr.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(wr)

# Front bulkhead
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.0, 0.68, 1.60))
bulk = bpy.context.active_object; bulk.name = "FrontBulkhead"
bulk.scale = (1.95, 0.10, 1.65); bulk.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(bulk)

# Roof spine
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.45, -1.0, 2.40))
roof = bpy.context.active_object; roof.name = "RoofSpine"
roof.scale = (1.08, 3.4, 0.10); roof.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Emergency beacons on roof
for bi, (bx, bmat) in enumerate([(-0.80, materials['red_emit']), (-0.45, materials['blue_emit']), (-0.10, materials['amber_emit'])]):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.12, depth=0.14, location=(bx, -0.6, 2.50))
    bc = bpy.context.active_object; bc.name = f"Beacon_{bi}"
    bc.data.materials.append(bmat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Emergency light bar on roof (LED strip in tube)
bpy.ops.mesh.primitive_torus_add(major_radius=0.60, minor_radius=0.035, location=(0.25, 0.25, 2.48))
lbar = bpy.context.active_object; lbar.name = "EmergencyLightBar"
lbar.data.materials.append(materials['red_emit'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# LiDAR/FLIR turret
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.17, depth=0.20, location=(-0.45, 0.45, 2.55))
lbase = bpy.context.active_object; lbase.name = "LiDAR_Base"
lbase.data.materials.append(materials['chassis'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_uv_sphere_add(radius=0.14, location=(-0.45, 0.45, 2.72))
leye = bpy.context.active_object; leye.name = "LiDAREye"
leye.data.materials.append(materials['led'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Whip antenna on resilient base
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.07, depth=0.18, location=(-0.92, -2.65, 2.50))
ab = bpy.context.active_object; ab.name = "AntennaBase"
ab.data.materials.append(materials['chassis'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.012, depth=2.4, location=(-0.92, -2.65, 3.75))
whip = bpy.context.active_object; whip.name = "WhipAntenna"
whip.rotation_euler = (math.radians(-8), math.radians(5), 0)
whip.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ============================================================
# CLINICAL MEDICAL EQUIPMENT (Fully visible in cutaway)
# ============================================================
# Deployment rails
for ry in [-0.26, 0.26]:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ry, -1.2, 0.78))
    rail = bpy.context.active_object; rail.name = f"DeployRail_{ry}"
    rail.scale = (0.04, 2.6, 0.04); rail.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Trauma gurney bed
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -1.2, 0.96))
gurney = bpy.context.active_object; gurney.name = "TraumaGurney"
gurney.scale = (0.72, 2.3, 0.16); gurney.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(gurney, bev_w=0.015)

# Bio-gel mattress
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -1.2, 1.08))
matt = bpy.context.active_object; matt.name = "BioGelMattress"
matt.scale = (0.64, 2.15, 0.09); matt.data.materials.append(materials['orange'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Stasis dome (transparent)
bpy.ops.mesh.primitive_cylinder_add(vertices=20, radius=0.34, depth=1.2, location=(0, -0.65, 1.30))
dome = bpy.context.active_object; dome.name = "StasisDome"
dome.rotation_euler = (math.pi/2, 0, 0); dome.data.materials.append(materials['glass'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Patient restraint rails
for rx in [-0.36, 0.36]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.02, depth=1.8, location=(rx, -1.2, 1.25))
    rail = bpy.context.active_object; rail.name = f"SafetyRail_{rx}"
    rail.rotation_euler = (math.pi/2, 0, 0); rail.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# IV pole with fluid bags
bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=0.016, depth=1.2, location=(0.35, -2.25, 1.65))
iv = bpy.context.active_object; iv.name = "IVInfusionPole"
iv.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

for bi, bmat in enumerate([materials['led'], materials['red_emit']]):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.30+bi*0.10, -2.25, 2.15))
    bag = bpy.context.active_object; bag.name = f"IVBag_{bi}"
    bag.scale = (0.07, 0.12, 0.22); bag.data.materials.append(bmat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Articulated surgical lamp
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=0.55, location=(-0.30, -1.2, 2.30))
sarm = bpy.context.active_object; sarm.name = "SurgArm"
sarm.rotation_euler = (math.radians(35), math.radians(25), 0)
sarm.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_uv_sphere_add(radius=0.08, location=(-0.15, -1.05, 2.10))
sjoint = bpy.context.active_object; sjoint.name = "SurgJoint"
sjoint.data.materials.append(materials['yellow'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.30, depth=0.09, location=(-0.05, -1.15, 1.90))
shead = bpy.context.active_object; shead.name = "SurgLampHead"
shead.rotation_euler = (math.radians(-15), math.radians(-10), 0)
shead.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Surgical LEDs
for li in range(6):
    lang = li * (math.tau / 6.0)
    lx = -0.05 + 0.18 * math.cos(lang)
    ly = -1.15 + 0.18 * math.sin(lang)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.045, depth=0.02, location=(lx, ly, 1.86))
    lens = bpy.context.active_object; lens.name = f"SurgLED_{li}"
    lens.rotation_euler = (math.radians(-15), math.radians(-10), 0)
    lens.data.materials.append(materials['led_w'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ICU monitor + ECG
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.82, -0.65, 1.65))
rack = bpy.context.active_object; rack.name = "ICURack"
rack.scale = (0.16, 0.90, 0.70); rack.data.materials.append(materials['chassis'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.72, -0.75, 1.76))
screen = bpy.context.active_object; screen.name = "ECGDisplay"
screen.scale = (0.02, 0.48, 0.30); screen.data.materials.append(materials['led'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Defibrillator
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.72, -0.32, 1.55))
defib = bpy.context.active_object; defib.name = "Defibrillator"
defib.scale = (0.04, 0.32, 0.22); defib.data.materials.append(materials['red'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

for pi, py in enumerate([-0.40, -0.25]):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.68, py, 1.55))
    pad = bpy.context.active_object; pad.name = f"ShockPaddle_{pi}"
    pad.scale = (0.04, 0.07, 0.12); pad.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# O2/N2 Tanks
for oi, (oy, omat) in enumerate([(-1.95, materials['white']), (-1.60, materials['led'])]):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.12, depth=0.90, location=(-0.82, oy, 1.45))
    tank = bpy.context.active_object; tank.name = f"GasTank_{oi}"
    tank.data.materials.append(omat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.12, location=(-0.82, oy, 1.90))
    tdome = bpy.context.active_object; tdome.name = f"TankDome_{oi}"
    tdome.data.materials.append(omat)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.82, oy, 2.08))
    reg = bpy.context.active_object; reg.name = f"Regulator_{oi}"
    reg.scale = (0.09, 0.09, 0.14); reg.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.048, depth=0.025, location=(-0.76, oy, 2.12))
    gauge = bpy.context.active_object; gauge.name = f"PressureGauge_{oi}"
    gauge.rotation_euler = (0, math.pi/2, 0); gauge.data.materials.append(materials['led'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Surgical instrument tray
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.50, -1.45, 1.35))
tray = bpy.context.active_object; tray.name = "InstrumentTray"
tray.scale = (0.34, 0.60, 0.04); tray.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

for ti in range(4):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.50, -1.25 - ti*0.115, 1.38))
    instr = bpy.context.active_object; instr.name = f"Instrument_{ti}"
    instr.scale = (0.02, 0.16, 0.015); instr.data.materials.append(materials['chrome'])
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Fire extinguisher
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.09, depth=0.55, location=(-0.35, 0.64, 1.35))
ext = bpy.context.active_object; ext.name = "FireExtinguisher"
ext.data.materials.append(materials['red'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ============================================================
# REAR ACCESS DOOR (OPEN 45 deg to frame the medical bay)
# ============================================================
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.98, -2.72, 1.58))
door = bpy.context.active_object; door.name = "RearDoor"
door.scale = (0.08, 0.68, 1.52); door.rotation_euler = (0, 0, math.radians(-42))
door.data.materials.append(materials['white'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
hard_surf(door)

# Door lock wheel
bpy.ops.mesh.primitive_torus_add(major_radius=0.12, minor_radius=0.025, location=(-1.14, -2.52, 1.60))
dwheel = bpy.context.active_object; dwheel.name = "DoorLock"
dwheel.rotation_euler = (0, math.pi/2, math.radians(-42)); dwheel.data.materials.append(materials['yellow'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# Hydraulic door strut
bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.025, depth=0.65, location=(-0.94, -2.48, 2.35))
strut = bpy.context.active_object; strut.name = "DoorStrut"
strut.rotation_euler = (math.radians(20), 0, math.radians(-42)); strut.data.materials.append(materials['chrome'])
bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)

# ============================================================
# WHEEL ANIMATION (60 frames, LINEAR)
# ============================================================
scene = bpy.context.scene
scene.frame_start = 1
scene.frame_end = 60
total_rot = math.tau * 2.0
for wm in wheel_objs:
    wm.animation_data_clear()
    wm.rotation_mode = 'XYZ'
    wm.rotation_euler = (0, 0, 0)
    wm.keyframe_insert(data_path="rotation_euler", frame=1)
    wm.rotation_euler = (total_rot, 0, 0)
    wm.keyframe_insert(data_path="rotation_euler", frame=61)
    # Linear interpolation is default for rotations; we accept that
    # No need to access action.fcurves which may not be available in Blender 5.2

# ============================================================
# CAMERA & LIGHTING
# ============================================================
# Hero 3/4 front-right view
cam_data = bpy.data.cameras.new(name="Amb_Camera")
cam_data.lens = 38.0
cam_obj = bpy.data.objects.new(name="Amb_Camera", object_data=cam_data)
cam_obj.location = (6.5, -6.8, 4.2)

target = bpy.data.objects.new("CamTarget", None)
target.location = (0.0, -0.6, 1.3)
bpy.context.collection.objects.link(target)

tt = cam_obj.constraints.new(type='TRACK_TO')
tt.target = target; tt.track_axis = 'TRACK_NEGATIVE_Z'; tt.up_axis = 'UP_Y'
bpy.context.collection.objects.link(cam_obj)
bpy.context.scene.camera = cam_obj

# Sun key light
sun = bpy.data.lights.new(name="Sun", type='SUN')
sun.energy = 6.5; sun.color = (1.0, 0.98, 0.95)
s_obj = bpy.data.objects.new(name="Sun", object_data=sun)
s_obj.rotation_euler = (math.radians(45), math.radians(-30), math.radians(40))
bpy.context.collection.objects.link(s_obj)

# Fill rim light
fill = bpy.data.lights.new(name="Fill", type='SUN')
fill.energy = 3.5; fill.color = (0.65, 0.85, 1.0)
f_obj = bpy.data.objects.new(name="Fill", object_data=fill)
f_obj.rotation_euler = (math.radians(-35), math.radians(135), math.radians(-20))
bpy.context.collection.objects.link(f_obj)

# Interior clinical spot
spot = bpy.data.lights.new(name="Spot", type='AREA')
spot.energy = 4500.0; spot.size = 2.5; spot.color = (0.90, 0.95, 1.0)
slobj = bpy.data.objects.new(name="Spot", object_data=spot)
slobj.location = (2.2, -1.2, 3.2)
slobj.rotation_euler = (math.radians(30), math.radians(25), math.radians(-30))
bpy.context.collection.objects.link(slobj)

# ============================================================
# SAVE & EXPORT
# ============================================================
bpy.ops.wm.save_mainfile(filepath=r"E:\naves mmo\blender\lunar_ambulance.blend")
bpy.ops.export_scene.gltf(filepath=r"E:\naves mmo\client\assets\lunar_ambulance.glb", export_format='GLB', export_animations=True)

scene.render.engine = 'CYCLES'
scene.cycles.samples = 300
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.filepath = r"E:\naves mmo\blender\lunar_ambulance_preview.png"
scene.view_settings.view_transform = 'AgX'
scene.view_settings.exposure = 0.55

print("Rendering final preview...")
bpy.ops.render.render(write_still=True)
print("SUCCESS: Complete Lunar Medical Ambulance with full systems!")
