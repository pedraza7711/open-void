import bpy
import math

print('=== AMBULANCE MEDICAL INTERIOR AAA GEOMETRY PASS ===')
scene = bpy.context.scene

def find_mat(*subs):
    for m in bpy.data.materials:
        ml = m.name.lower()
        if any(s.lower() in ml for s in subs):
            return m
    return None

MAT_WHITE = find_mat('white') or find_mat('body')
MAT_CHROME = find_mat('chrome') or find_mat('silver')
MAT_DARK = find_mat('chassis') or find_mat('dark')
MAT_RED = find_mat('red')
MAT_CYAN = find_mat('ledwhite') or find_mat('led_white')
MAT_AMBER = find_mat('amber')

# 1. Articulated Surgical Light Arm from Ceiling
bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.04, depth=0.35, location=(0.0, -1.8, 2.30))
arm_base = bpy.context.active_object; arm_base.name = "SurgArmBase"
arm_base.data.materials.append(MAT_CHROME)

bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.03, depth=0.65, location=(0.2, -1.9, 2.10))
arm_seg = bpy.context.active_object; arm_seg.name = "SurgArmSegment"
arm_seg.rotation_euler = (math.radians(25), math.radians(-35), 0)
arm_seg.data.materials.append(MAT_CHROME)

# Multi-lens surgical lamp head
bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.28, depth=0.08, location=(0.32, -2.05, 1.85))
lamp_head = bpy.context.active_object; lamp_head.name = "SurgLampHead"
lamp_head.rotation_euler = (math.radians(-40), math.radians(20), 0)
lamp_head.data.materials.append(MAT_WHITE)

# 4 LED lens spots on surgical lamp
for li in range(4):
    lang = li * (math.tau / 4.0)
    lx = 0.32 + 0.15 * math.cos(lang)
    ly = -2.05 + 0.15 * math.sin(lang)
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.05, depth=0.02, location=(lx, ly, 1.83))
    lens = bpy.context.active_object; lens.name = f"SurgLens_{li}"
    lens.rotation_euler = (math.radians(-40), math.radians(20), 0)
    lens.data.materials.append(MAT_CYAN)

# 2. Defibrillator unit with dual shock paddles on left wall
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.75, -1.55, 1.85))
defib = bpy.context.active_object; defib.name = "DefibrillatorUnit"
defib.scale = (0.18, 0.45, 0.35)
defib.data.materials.append(MAT_RED)

# Defib screen & ECG trace
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.65, -1.55, 1.88))
defib_screen = bpy.context.active_object; defib_screen.name = "DefibScreen"
defib_screen.scale = (0.02, 0.28, 0.20)
defib_screen.data.materials.append(MAT_CYAN)

# Dual shock paddles
for pi, py in enumerate([-1.65, -1.45]):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.62, py, 1.72))
    paddle = bpy.context.active_object; paddle.name = f"ShockPaddle_{pi}"
    paddle.scale = (0.06, 0.10, 0.12)
    paddle.data.materials.append(MAT_DARK)

    # Paddle chrome contact plates
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.58, py, 1.72))
    plate = bpy.context.active_object; plate.name = f"PaddlePlate_{pi}"
    plate.scale = (0.01, 0.08, 0.10)
    plate.data.materials.append(MAT_CHROME)

# 3. Mechanical Ventilator / Respirator Unit on right wall
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0.75, -1.55, 1.85))
vent = bpy.context.active_object; vent.name = "VentilatorUnit"
vent.scale = (0.18, 0.45, 0.35)
vent.data.materials.append(MAT_WHITE)

# Ventilator dual bellows cylinders
for bi, by in enumerate([-1.65, -1.45]):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.06, depth=0.25, location=(0.65, by, 1.85))
    bellows = bpy.context.active_object; bellows.name = f"Bellows_{bi}"
    bellows.data.materials.append(MAT_CYAN)

# Corrugated breathing tube to stretcher
bpy.ops.mesh.primitive_cylinder_add(vertices=10, radius=0.025, depth=0.95, location=(0.40, -1.90, 1.62))
tube = bpy.context.active_object; tube.name = "BreathingTube"
tube.rotation_euler = (math.radians(35), math.radians(45), 0)
tube.data.materials.append(MAT_CYAN)

# 4. Two detailed Vertical Oxygen Cylinders with Manometer Pressure Gauges
for oi, (ox, oy) in enumerate([(-0.78, -2.10), (0.78, -2.10)]):
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.11, depth=0.85, location=(ox, oy, 1.55))
    tank_v = bpy.context.active_object; tank_v.name = f"O2VertTank_{oi}"
    tank_v.data.materials.append(MAT_WHITE)

    # Tank dome top
    bpy.ops.mesh.primitive_uv_sphere_add(radius=0.11, location=(ox, oy, 1.975))
    tdome = bpy.context.active_object; tdome.name = f"O2Dome_{oi}"
    tdome.data.materials.append(MAT_WHITE)

    # Brass / Chrome pressure regulator block
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(ox, oy, 2.15))
    reg = bpy.context.active_object; reg.name = f"O2Regulator_{oi}"
    reg.scale = (0.08, 0.08, 0.12)
    reg.data.materials.append(MAT_CHROME)

    # Circular pressure gauge dial
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.045, depth=0.02, location=(ox + (0.06 if ox < 0 else -0.06), oy, 2.18))
    gauge = bpy.context.active_object; gauge.name = f"O2Gauge_{oi}"
    gauge.rotation_euler = (0, math.pi/2, 0)
    gauge.data.materials.append(MAT_CYAN)

# 5. Stainless steel surgical tray on articulated swivel table
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.35, -2.35, 1.65))
tray = bpy.context.active_object; tray.name = "SurgicalTray"
tray.scale = (0.28, 0.45, 0.03)
tray.data.materials.append(MAT_CHROME)

# Scalpels & surgical forceps on tray
for ii in range(3):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(-0.35, -2.25 - ii*0.08, 1.68))
    tool = bpy.context.active_object; tool.name = f"SurgTool_{ii}"
    tool.scale = (0.02, 0.14, 0.015)
    tool.data.materials.append(MAT_CHROME)

# 6. Adjust internal surgical floodlight: Crisp 5500K bright white light illuminating all instruments
light_obj = bpy.data.objects.get("Bay_Internal")
if light_obj:
    light_obj.data.energy = 2200.0
    light_obj.data.color = (0.92, 0.96, 1.0)
    light_obj.location = (0.0, -2.0, 2.1)

# 7. Hero Camera setup with perfect direct line of sight into the operating bay
cam = bpy.data.objects.get('Studio_Camera')
if cam:
    cam.location = (-2.5, -6.2, 3.2)
    cam.data.lens = 35.0
    tgt = bpy.data.objects.get("CamTarget")
    if tgt:
        tgt.location = (0.0, -2.1, 1.5)

scene.render.engine = 'CYCLES'
scene.cycles.samples = 600
scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.filepath = r"E:\naves mmo\blender\lunar_ambulance_preview.png"
bpy.ops.wm.save_mainfile(filepath=r"E:\naves mmo\blender\lunar_ambulance.blend")
bpy.ops.render.render(write_still=True)
print('=== COMPLETADO AAA MEDICAL INTERIOR ===')