import bpy
import math
import os
import random

# Ensure output directories exist
os.makedirs(r"E:\naves mmo\blender", exist_ok=True)
os.makedirs(r"E:\naves mmo\client\assets", exist_ok=True)

# ---------------------------------------------------------
# Clean Scene
# ---------------------------------------------------------
bpy.ops.wm.read_factory_settings(use_empty=True)

scene = bpy.context.scene
scene.unit_settings.system = 'METRIC'
scene.unit_settings.scale_length = 1.0

# Collections
col_station = bpy.data.collections.new("Station")
col_terrain = bpy.data.collections.new("Terrain")
col_lights = bpy.data.collections.new("Lights_Camera")

scene.collection.children.link(col_station)
scene.collection.children.link(col_terrain)
scene.collection.children.link(col_lights)


# ---------------------------------------------------------
# Material Helpers (AAA Sci-Fi PBR Specs)
# ---------------------------------------------------------
def create_material(name, color=(0.8, 0.8, 0.8, 1.0), metallic=0.0, roughness=0.5, 
                    emission=(0, 0, 0, 1), emission_strength=0.0, transmission=0.0, 
                    subsurface=0.0):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    
    if bsdf:
        bsdf.inputs["Base Color"].default_value = color
        bsdf.inputs["Metallic"].default_value = metallic
        bsdf.inputs["Roughness"].default_value = roughness
        
        if "Transmission Weight" in bsdf.inputs:
            bsdf.inputs["Transmission Weight"].default_value = transmission
        if "Subsurface Weight" in bsdf.inputs:
            bsdf.inputs["Subsurface Weight"].default_value = subsurface
            
        if emission_strength > 0:
            bsdf.inputs["Emission Color"].default_value = emission
            bsdf.inputs["Emission Strength"].default_value = emission_strength
            
    return mat

# PBR Materials according to specs
# 1. Industrial Safety Orange (#D85A27 -> vibrant orange)
mat_orange = create_material("MAT_Industrial_Orange", color=(0.88, 0.32, 0.12, 1.0), metallic=0.1, roughness=0.3)

# 2. Dark Slate Steel (#263238)
mat_dark_steel = create_material("MAT_Dark_Steel", color=(0.12, 0.18, 0.22, 1.0), metallic=0.85, roughness=0.32)

# 3. Hazard Yellow (#FDD835) & Hazard Black (#111111)
mat_hazard_yellow = create_material("MAT_Hazard_Yellow", color=(0.99, 0.85, 0.21, 1.0), metallic=0.0, roughness=0.3)
mat_hazard_black = create_material("MAT_Hazard_Black", color=(0.06, 0.06, 0.06, 1.0), metallic=0.2, roughness=0.4)

# 4. Chrome Pistons (#E0E0E0 mirror chrome)
mat_chrome = create_material("MAT_Chrome_Pistons", color=(0.90, 0.90, 0.92, 1.0), metallic=0.98, roughness=0.04)

# 5. Helical Conical Drill Bit Alloy (Tungsten Steel)
mat_drill_alloy = create_material("MAT_Drill_Alloy", color=(0.08, 0.10, 0.12, 1.0), metallic=0.92, roughness=0.18)

# 6. 2x2 Thruster Emissive Glow (#FFB300 -> strength 35.0)
mat_thruster = create_material("MAT_Thruster_Emissive", color=(1.0, 0.70, 0.0, 1.0), emission=(1.0, 0.70, 0.0, 1.0), emission_strength=35.0)

# 7. Solar Panels (Deep Navy Solar Cells with metallic frame)
mat_solar = create_material("MAT_Solar_Panel", color=(0.02, 0.05, 0.16, 1.0), metallic=0.8, roughness=0.15)

# 8. Glacier Ice (#E0F7FA -> Translucent Icy Blue)
mat_ice = create_material("MAT_Glacier_Ice", color=(0.55, 0.88, 0.95, 1.0), transmission=0.88, roughness=0.08, subsurface=0.2)

# 9. Arctic Snow Field
mat_snow = create_material("MAT_Snow", color=(0.92, 0.95, 0.98, 1.0), roughness=0.7, subsurface=0.1)

# 10. Observation Window Amber Glow
mat_window = create_material("MAT_Window_Amber", color=(1.0, 0.60, 0.10, 1.0), emission=(1.0, 0.60, 0.10, 1.0), emission_strength=15.0)


# ---------------------------------------------------------
# Helper Functions for Geometry & Modifiers
# ---------------------------------------------------------
def apply_material(obj, mat):
    if obj.data.materials:
        obj.data.materials[0] = mat
    else:
        obj.data.materials.append(mat)

def setup_object(obj, mat, bevel_width=0.04, collection=col_station):
    apply_material(obj, mat)
    
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    obj.select_set(False)
    
    if bevel_width > 0:
        mod = obj.modifiers.new(name="Bevel", type='BEVEL')
        mod.width = bevel_width
        mod.segments = 3
        mod.limit_method = 'ANGLE'
        mod.angle_limit = math.radians(30)
        
        wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
        wn.keep_sharp = True
        
    if collection != bpy.context.scene.collection:
        if obj.name in bpy.context.scene.collection.objects:
            bpy.context.scene.collection.objects.unlink(obj)
        if obj.name not in collection.objects:
            collection.objects.link(obj)
    return obj

def create_octagonal_prism(name, radius, height, location, mat, bevel_width=0.04, collection=col_station):
    bpy.ops.mesh.primitive_cylinder_add(vertices=8, radius=radius, depth=height, location=location)
    obj = bpy.context.active_object
    obj.name = name
    return setup_object(obj, mat, bevel_width=bevel_width, collection=collection)


# ---------------------------------------------------------
# 1. Central Octagonal Bunker Hub (Núcleo Central Octogonal)
# ---------------------------------------------------------
# Main bunker body
hub_body = create_octagonal_prism("Hub_Main_Body", radius=4.2, height=3.6, location=(0, 0, 1.8), mat=mat_orange)

# Lower bevel base rim
hub_base = create_octagonal_prism("Hub_Base_Rim", radius=4.6, height=0.7, location=(0, 0, 0.35), mat=mat_dark_steel)

# Roof tiered cap & ribbed covering (cubierta acanalada)
roof_tier1 = create_octagonal_prism("Hub_Roof_Tier1", radius=3.8, height=0.8, location=(0, 0, 4.0), mat=mat_dark_steel)
roof_tier2 = create_octagonal_prism("Hub_Roof_Tier2", radius=2.9, height=0.5, location=(0, 0, 4.65), mat=mat_orange)

# Roof Corrugated Ribs (Cubierta Acanalada)
for i in range(16):
    angle = (i / 16.0) * math.pi * 2
    rx = math.cos(angle) * 1.6
    ry = math.sin(angle) * 1.6
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(rx, ry, 4.95))
    rib = bpy.context.active_object
    rib.name = f"Roof_Rib_{i}"
    rib.scale = (0.12, 2.8, 0.14)
    rib.rotation_euler = (0, 0, angle)
    setup_object(rib, mat_dark_steel, bevel_width=0.01)

# Top Vent Shroud & Dish
bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.7, depth=0.45, location=(0, 0, 5.2))
top_vent = bpy.context.active_object
setup_object(top_vent, mat_dark_steel, bevel_width=0.02)

bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.08, depth=1.6, location=(1.4, 1.4, 5.6))
antenna = bpy.context.active_object
setup_object(antenna, mat_dark_steel, bevel_width=0.0)

bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=0.55, radius2=0.0, depth=0.25, location=(1.4, 1.4, 6.4))
dish = bpy.context.active_object
dish.rotation_euler = (math.radians(-35), math.radians(25), 0)
setup_object(dish, mat_orange, bevel_width=0.02)

# Airlock Bay on Front (-Y side) (Portón de Esclusa Blindado + Marco Hazard)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -4.2, 1.5))
airlock_housing = bpy.context.active_object
airlock_housing.name = "Airlock_Housing"
airlock_housing.scale = (2.8, 0.8, 2.4)
setup_object(airlock_housing, mat_dark_steel, bevel_width=0.03)

# Hazard Stripe Frame (Alternating Yellow & Black Slats)
h_frame = bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -4.6, 1.5))
h_frame = bpy.context.active_object
h_frame.scale = (3.0, 0.15, 2.6)
setup_object(h_frame, mat_dark_steel, bevel_width=0.02)

for s in range(10):
    sx = -1.3 + s * 0.29
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, -4.68, 1.5))
    stripe = bpy.context.active_object
    stripe.name = f"Hazard_Stripe_{s}"
    stripe.scale = (0.12, 0.05, 2.5)
    stripe.rotation_euler = (0, math.radians(45), 0)
    mat_s = mat_hazard_yellow if (s % 2 == 0) else mat_hazard_black
    setup_object(stripe, mat_s, bevel_width=0.01)

# Airlock Doors
for side in [-0.7, 0.7]:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, -4.4, 1.5))
    door = bpy.context.active_object
    door.scale = (1.2, 0.25, 2.0)
    setup_object(door, mat_dark_steel, bevel_width=0.02)

# Ramp
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, -5.5, 0.4))
ramp = bpy.context.active_object
ramp.scale = (2.4, 1.8, 0.35)
ramp.rotation_euler = (math.radians(-12), 0, 0)
setup_object(ramp, mat_dark_steel, bevel_width=0.03)

# Glowing Window Strip
for i in range(8):
    if i == 4:
        continue
    angle = (i / 8.0) * math.pi * 2
    wx = math.cos(angle) * 4.1
    wy = math.sin(angle) * 4.1
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, 2.8))
    win = bpy.context.active_object
    win.scale = (1.3, 0.15, 0.4)
    win.rotation_euler = (0, 0, angle + math.pi/2)
    setup_object(win, mat_window, bevel_width=0.01)


# ---------------------------------------------------------
# 2. 4 Perimeter Octagonal Towers (en X Layout)
# ---------------------------------------------------------
tower_coords = [
    (8.5, 8.5),
    (8.5, -8.5),
    (-8.5, 8.5),
    (-8.5, -8.5)
]

for idx, (tx, ty) in enumerate(tower_coords):
    tower = create_octagonal_prism(f"Tower_{idx}_Main", radius=1.9, height=9.0, location=(tx, ty, 4.5), mat=mat_dark_steel)
    t_base = create_octagonal_prism(f"Tower_{idx}_Base", radius=2.4, height=1.2, location=(tx, ty, 0.6), mat=mat_dark_steel)
    
    for i in range(4):
        p_angle = (i / 4.0) * math.pi * 2 + math.pi/4
        px = tx + math.cos(p_angle) * 1.85
        py = ty + math.sin(p_angle) * 1.85
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(px, py, 4.8))
        panel = bpy.context.active_object
        panel.scale = (1.0, 0.12, 4.5)
        panel.rotation_euler = (0, 0, p_angle + math.pi/2)
        setup_object(panel, mat_orange, bevel_width=0.02)

    t_cap = create_octagonal_prism(f"Tower_{idx}_Cap", radius=1.7, height=0.7, location=(tx, ty, 9.35), mat=mat_orange)
    
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.3, depth=0.5, location=(tx, ty, 9.95))
    beacon = bpy.context.active_object
    setup_object(beacon, mat_window, bevel_width=0.01)

    for l_angle in [0, math.pi/2, math.pi, 3*math.pi/2]:
        lx = tx + math.cos(l_angle) * 2.6
        ly = ty + math.sin(l_angle) * 2.6
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=((tx+lx)/2, (ty+ly)/2, 0.7))
        leg = bpy.context.active_object
        leg.scale = (0.4, 1.4, 0.9)
        leg.rotation_euler = (0, 0, l_angle)
        setup_object(leg, mat_dark_steel, bevel_width=0.03)


# ---------------------------------------------------------
# 3. Lattice Steel Bridges (Puentes Celosía de Acero #263238 + Conductos)
# ---------------------------------------------------------
for idx, (tx, ty) in enumerate(tower_coords):
    dist = math.sqrt(tx*tx + ty*ty)
    angle = math.atan2(ty, tx)
    
    mid_x = tx * 0.52
    mid_y = ty * 0.52
    span_len = dist - 4.8
    
    # Floor grating
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mid_x, mid_y, 2.4))
    bridge = bpy.context.active_object
    bridge.name = f"Bridge_{idx}_Floor"
    bridge.scale = (1.5, span_len, 0.28)
    bridge.rotation_euler = (0, 0, angle - math.pi/2)
    setup_object(bridge, mat_dark_steel, bevel_width=0.02)

    # Steel Lattice Side Trusses (Cross Bracing)
    for side in [-0.7, 0.7]:
        perp_x = -math.sin(angle) * side
        perp_y = math.cos(angle) * side
        
        # Top Railing
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mid_x + perp_x, mid_y + perp_y, 3.2))
        rail = bpy.context.active_object
        rail.scale = (0.1, span_len, 0.12)
        rail.rotation_euler = (0, 0, angle - math.pi/2)
        setup_object(rail, mat_dark_steel, bevel_width=0.01)

        # Diagonal Lattice Struts
        for strut in range(5):
            s_fac = (strut / 4.0) - 0.5
            sx = mid_x + perp_x + math.cos(angle) * (s_fac * span_len * 0.8)
            sy = mid_y + perp_y + math.sin(angle) * (s_fac * span_len * 0.8)
            bpy.ops.mesh.primitive_cube_add(size=1.0, location=(sx, sy, 2.8))
            truss = bpy.context.active_object
            truss.scale = (0.08, 1.2, 0.08)
            truss.rotation_euler = (math.radians(35), 0, angle)
            setup_object(truss, mat_dark_steel, bevel_width=0.01)

    # 3 Sagging Utility Conduits
    for c_off in [-0.45, 0.0, 0.45]:
        perp_x = -math.sin(angle) * c_off
        perp_y = math.cos(angle) * c_off
        
        bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.14, depth=span_len * 1.05, location=(mid_x + perp_x, mid_y + perp_y, 1.85))
        pipe = bpy.context.active_object
        pipe.rotation_euler = (math.pi/2, 0, angle + math.pi/2)
        setup_object(pipe, mat_dark_steel, bevel_width=0.0)


# ---------------------------------------------------------
# 4. Articulated Hydraulic Boom Arms & Helical Conical Drills
# (Brazo Hidráulico y Broca Cónica Penetrando Hielo)
# ---------------------------------------------------------
# Placed extending prominently from the front of the station frame toward ice blocks
drill_configs = [
    {"pos": (3.4, -4.5), "angle": math.radians(-50), "target": (7.5, -9.5, -0.2)},
    {"pos": (-3.4, -4.5), "angle": math.radians(-130), "target": (-7.5, -9.5, -0.2)}
]

for idx, dcfg in enumerate(drill_configs):
    sx, sy = dcfg["pos"]
    ang = dcfg["angle"]
    tx, ty, tz = dcfg["target"]
    
    # Heavy Swivel Mount Assembly
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.0, depth=1.0, location=(sx, sy, 1.4))
    swivel = bpy.context.active_object
    setup_object(swivel, mat_dark_steel, bevel_width=0.04)

    # Primary Boom Section (Dark Steel Box Beam)
    mx = (sx + tx) * 0.48
    my = (sy + ty) * 0.48
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(mx, my, 1.3))
    boom1 = bpy.context.active_object
    boom1.name = f"Drill_Boom_{idx}"
    boom1.scale = (0.9, 4.2, 0.9)
    boom1.rotation_euler = (math.radians(25), math.radians(-10), ang)
    setup_object(boom1, mat_dark_steel, bevel_width=0.04)

    # Bright Chromed Hydraulic Piston Rods
    px = (sx + tx) * 0.75
    py = (sy + ty) * 0.75
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.28, depth=3.8, location=(px, py, 0.8))
    piston = bpy.context.active_object
    piston.name = f"Drill_Piston_{idx}"
    piston.rotation_euler = (math.radians(40), math.radians(-10), ang)
    setup_object(piston, mat_chrome, bevel_width=0.0)

    # Drill Rotary Housing
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=1.0, depth=1.8, location=(tx, ty, 0.8))
    d_head = bpy.context.active_object
    d_head.name = f"Drill_Housing_{idx}"
    d_head.rotation_euler = (math.radians(50), 0, ang)
    setup_object(d_head, mat_dark_steel, bevel_width=0.04)

    # Helical Conical Drill Bit (Broca Conica Helicoidal)
    bpy.ops.mesh.primitive_cone_add(vertices=16, radius1=1.0, radius2=0.08, depth=3.2, location=(tx + math.cos(ang)*1.1, ty + math.sin(ang)*1.1, -0.4))
    drill_bit = bpy.context.active_object
    drill_bit.name = f"Drill_Bit_{idx}"
    drill_bit.rotation_euler = (math.radians(120), 0, ang)
    setup_object(drill_bit, mat_drill_alloy, bevel_width=0.03)

    # Helical Cutting Ridges / Flutes
    for f in range(7):
        bpy.ops.mesh.primitive_torus_add(major_radius=0.72 - f*0.09, minor_radius=0.07, location=(tx + math.cos(ang)*(0.4 + f*0.32), ty + math.sin(ang)*(0.4 + f*0.32), 0.2 - f*0.25))
        flute = bpy.context.active_object
        flute.rotation_euler = (math.radians(50), 0, ang)
        setup_object(flute, mat_drill_alloy, bevel_width=0.0)


# ---------------------------------------------------------
# 5. Rear Power Module & 4 Exhaust Thrusters in 2x2 Matrix + Solar Panels
# (Módulo de Popa y 4 Escapes 2x2 + 4 Paneles Solares)
# ---------------------------------------------------------
# Reactor Block attached to rear of hub (+Y side)
bpy.ops.mesh.primitive_cube_add(size=1.0, location=(0, 5.0, 2.4))
pwr_module = bpy.context.active_object
pwr_module.name = "Power_Module_Housing"
pwr_module.scale = (5.2, 3.8, 3.4)
setup_object(pwr_module, mat_dark_steel, bevel_width=0.04)

# Side Orange Armor Plates
for side in [-2.62, 2.62]:
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, 5.0, 2.4))
    p_side = bpy.context.active_object
    p_side.scale = (0.12, 3.2, 2.8)
    setup_object(p_side, mat_orange, bevel_width=0.02)

# Cooling Radiator Fins
for side in [-2.7, 2.7]:
    for fin_idx in range(6):
        fy = 4.0 + fin_idx * 0.44
        bpy.ops.mesh.primitive_cube_add(size=1.0, location=(side, fy, 2.4))
        fin = bpy.context.active_object
        fin.scale = (0.2, 0.1, 2.6)
        setup_object(fin, mat_dark_steel, bevel_width=0.0)

# 4 Circular Exhaust Thruster Nozzles in 2x2 Matrix (#FFB300, Strength 35.0)
# Angled slightly towards upper rear perspective for maximum render visibility
thruster_matrix = [
    (-1.4, 6.8, 1.5),
    (1.4, 6.8, 1.5),
    (-1.4, 6.8, 3.3),
    (1.4, 6.8, 3.3)
]

for idx, (ex, ey, ez) in enumerate(thruster_matrix):
    # Outer Steel Nozzle Shroud
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.8, depth=0.9, location=(ex, ey, ez))
    nozzle = bpy.context.active_object
    nozzle.name = f"Thruster_Nozzle_{idx}"
    nozzle.rotation_euler = (math.radians(70), 0, 0)
    setup_object(nozzle, mat_dark_steel, bevel_width=0.03)

    # Inner Glowing Core (Strength 35.0)
    bpy.ops.mesh.primitive_cylinder_add(vertices=24, radius=0.6, depth=0.4, location=(ex, ey - 0.25, ez))
    core = bpy.context.active_object
    core.name = f"Thruster_Emissive_Core_{idx}"
    core.rotation_euler = (math.radians(70), 0, 0)
    setup_object(core, mat_thruster, bevel_width=0.0)

# Twin Vertical Exhaust Stacks
for cx in [-1.2, 1.2]:
    bpy.ops.mesh.primitive_cylinder_add(vertices=16, radius=0.4, depth=2.0, location=(cx, 5.2, 4.9))
    chimney = bpy.context.active_object
    setup_object(chimney, mat_dark_steel, bevel_width=0.02)

# 4 Deployable Solar Panels
solar_wing_configs = [
    {"pos": (-4.0, 3.8, 3.6), "rot": (math.radians(25), math.radians(-35), math.radians(-25))},
    {"pos": (-4.0, 6.2, 3.6), "rot": (math.radians(-25), math.radians(-35), math.radians(25))},
    {"pos": (4.0, 3.8, 3.6), "rot": (math.radians(25), math.radians(35), math.radians(25))},
    {"pos": (4.0, 6.2, 3.6), "rot": (math.radians(-25), math.radians(35), math.radians(-25))},
]

for idx, sw in enumerate(solar_wing_configs):
    wx, wy, wz = sw["pos"]
    rx, ry, rz = sw["rot"]
    
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=0.14, depth=1.5, location=(wx*0.75, wy, wz))
    s_arm = bpy.context.active_object
    s_arm.rotation_euler = (0, math.pi/2, 0)
    setup_object(s_arm, mat_dark_steel, bevel_width=0.0)

    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(wx, wy, wz))
    panel = bpy.context.active_object
    panel.name = f"Solar_Panel_Wing_{idx}"
    panel.scale = (2.6, 1.6, 0.10)
    panel.rotation_euler = (rx, ry, rz)
    setup_object(panel, mat_solar, bevel_width=0.01)


# ---------------------------------------------------------
# 6. Arctic Terrain & Procedural Icicles
# ---------------------------------------------------------
# Terrain Base Mesh
bpy.ops.mesh.primitive_grid_add(x_subdivisions=50, y_subdivisions=50, size=38.0, location=(0, 0, -0.2))
terrain = bpy.context.active_object
terrain.name = "Glacier_Terrain"
setup_object(terrain, mat_snow, bevel_width=0.0, collection=col_terrain)

mesh = terrain.data
random.seed(99)
for v in mesh.vertices:
    dip = -1.2 if (v.co.y < -4.5 and abs(v.co.x) > 3.0) else 0.0
    v.co.z += (math.sin(v.co.x * 0.3) * math.cos(v.co.y * 0.3) * 0.5) + random.uniform(-0.12, 0.12) + dip

# Translucent Glacier Ice Crags/Blocks
glacier_blocks = [
    (8.0, -10.5, 0.2, 5.0, 4.2, 2.8),
    (-8.0, -10.5, 0.2, 5.2, 4.4, 2.9),
    (13.0, 9.0, 0.6, 4.5, 5.0, 3.2),
    (-13.0, 9.0, 0.6, 4.6, 4.6, 3.0),
    (0.0, -14.0, -0.2, 8.0, 4.0, 2.0)
]

for idx, (bx, by, bz, sx, sy, sz) in enumerate(glacier_blocks):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=(bx, by, bz))
    block = bpy.context.active_object
    block.name = f"Glacier_Block_{idx}"
    block.scale = (sx, sy, sz)
    block.rotation_euler = (math.radians(random.uniform(-8, 8)), math.radians(random.uniform(-8, 8)), math.radians(random.uniform(0, 90)))
    setup_object(block, mat_ice, bevel_width=0.14, collection=col_terrain)

# Procedural Icicles (Estalactitas de Hielo Translucidas)
icicle_positions = []
for i in range(24):
    ang = (i / 24.0) * math.pi * 2
    icicle_positions.append((math.cos(ang) * 4.3, math.sin(ang) * 4.3, 3.5))

for (tx, ty) in tower_coords:
    for step in range(6):
        t_fac = 0.18 + step * 0.14
        icicle_positions.append((tx * t_fac + 0.65, ty * t_fac, 2.25))
        icicle_positions.append((tx * t_fac - 0.65, ty * t_fac, 2.25))

for idx, (ix, iy, iz) in enumerate(icicle_positions):
    h = random.uniform(0.6, 1.5)
    r = random.uniform(0.06, 0.14)
    bpy.ops.mesh.primitive_cone_add(vertices=10, radius1=r, radius2=0.005, depth=h, location=(ix, iy, iz - h/2))
    icicle = bpy.context.active_object
    icicle.name = f"Icicle_{idx}"
    icicle.rotation_euler = (math.pi, 0, random.uniform(0, math.pi*2))
    setup_object(icicle, mat_ice, bevel_width=0.0, collection=col_terrain)


# ---------------------------------------------------------
# 7. Studio Lighting, Camera 3/4 Isometric & World Setup
# ---------------------------------------------------------
cam_data = bpy.data.cameras.new(name="Camera_34_Isometric")
cam_data.lens = 52 # 52mm focal length for clean 3/4 isometric perspective
cam_obj = bpy.data.objects.new("Camera_34_Isometric", cam_data)
col_lights.objects.link(cam_obj)
scene.camera = cam_obj

# Camera at specs (18.0, -22.0, 14.0) looking at (0, 0, 1.0)
cam_obj.location = (18.0, -22.0, 14.0)

target_empty = bpy.data.objects.new("Cam_Target", None)
target_empty.location = (0, 0, 1.0)
col_lights.objects.link(target_empty)

track_mod = cam_obj.constraints.new(type='TRACK_TO')
track_mod.target = target_empty
track_mod.track_axis = 'TRACK_NEGATIVE_Z'
track_mod.up_axis = 'UP_Y'

# Studio Lights
sun_data = bpy.data.lights.new(name="Sun_Main", type='SUN')
sun_data.energy = 5.5
sun_data.color = (1.0, 0.95, 0.88)
sun_obj = bpy.data.objects.new("Sun_Main", sun_data)
sun_obj.location = (20, -20, 25)
sun_obj.rotation_euler = (math.radians(45), math.radians(25), math.radians(-35))
col_lights.objects.link(sun_obj)

fill_data = bpy.data.lights.new(name="Sun_Arctic_Fill", type='SUN')
fill_data.energy = 2.8
fill_data.color = (0.65, 0.85, 1.0)
fill_obj = bpy.data.objects.new("Sun_Arctic_Fill", fill_data)
fill_obj.location = (-20, 20, 20)
fill_obj.rotation_euler = (math.radians(30), math.radians(-45), math.radians(120))
col_lights.objects.link(fill_obj)

rim_data = bpy.data.lights.new(name="Sun_Rim", type='SUN')
rim_data.energy = 4.0
rim_data.color = (0.80, 0.92, 1.0)
rim_obj = bpy.data.objects.new("Sun_Rim", rim_data)
rim_obj.location = (0, 30, 15)
rim_obj.rotation_euler = (math.radians(-40), math.radians(10), math.radians(180))
col_lights.objects.link(rim_obj)

# World Sky Background
world = bpy.data.worlds.new("Arctic_World")
world.use_nodes = True
nodes_w = world.node_tree.nodes
nodes_w.clear()

node_bg = nodes_w.new('ShaderNodeBackground')
node_bg.inputs['Color'].default_value = (0.75, 0.88, 0.95, 1.0)
node_bg.inputs['Strength'].default_value = 1.2

node_w_out = nodes_w.new('ShaderNodeOutputWorld')
world.node_tree.links.new(node_bg.outputs['Background'], node_w_out.inputs['Surface'])
scene.world = world


# ---------------------------------------------------------
# 8. Cycles Render Engine Setup
# ---------------------------------------------------------
scene.render.engine = 'CYCLES'
scene.cycles.device = 'CPU'
scene.cycles.samples = 128
scene.cycles.use_denoising = True

scene.render.resolution_x = 1920
scene.render.resolution_y = 1080
scene.render.resolution_percentage = 100


# ---------------------------------------------------------
# 9. Render Studio Preview & GLB Export
# ---------------------------------------------------------
preview_path = r"E:\naves mmo\blender\scifi_arctic_mining_base_preview.png"
scene.render.filepath = preview_path
print(f"Rendering studio preview image to {preview_path}...")
bpy.ops.render.render(write_still=True)
print("Preview render completed successfully.")

glb_path = r"E:\naves mmo\client\assets\scifi_arctic_mining_base.glb"
print(f"Exporting GLB model to {glb_path}...")
bpy.ops.export_scene.gltf(
    filepath=glb_path,
    export_format='GLB',
    export_apply=True,
    export_materials='EXPORT',
    export_attributes=True
)
print("GLB export completed successfully.")
