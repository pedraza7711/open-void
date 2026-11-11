import bpy
import bmesh
import math
from mathutils import Vector, Euler

# ==============================================================================
# SCI-FI TERRESTRIAL BASE ORTHOGRAPHIC #2 - GENERATOR SCRIPT
# ==============================================================================

def srgb_to_linear(color):
    """Convert an sRGB tuple (R, G, B, A) to Linear color space"""
    linear_color = []
    for i in range(3):
        c = color[i]
        c = c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4
        linear_color.append(c)
    linear_color.append(color[3] if len(color) > 3 else 1.0)
    return tuple(linear_color)

def init_scene():
    """Clean the scene and setup units"""
    bpy.ops.wm.read_factory_settings(use_empty=True)
    for obj in list(bpy.data.objects): bpy.data.objects.remove(obj, do_unlink=True)
    for mesh in list(bpy.data.meshes): bpy.data.meshes.remove(mesh, do_unlink=True)
    for mat in list(bpy.data.materials): bpy.data.materials.remove(mat, do_unlink=True)
    
    scene = bpy.context.scene
    scene.unit_settings.system = 'METRIC'
    scene.unit_settings.scale_length = 1.0
    
    coll = bpy.data.collections.new("SciFi_Terrestrial_Base_2")
    scene.collection.children.link(coll)
    return coll, scene

def add_bevel_weighted_normals(obj, width=0.04, segments=3):
    """Add standard AAA hard surface modifiers to object"""
    bevel = obj.modifiers.new(name="Bevel", type='BEVEL')
    bevel.width = width
    bevel.segments = segments
    bevel.limit_method = 'ANGLE'
    bevel.angle_limit = math.radians(30)
    bevel.harden_normals = True
    
    wn = obj.modifiers.new(name="WeightedNormal", type='WEIGHTED_NORMAL')
    wn.keep_sharp = True
    
    for poly in obj.data.polygons:
        poly.use_smooth = True

def create_pbr_material(name, base_color_srgb, metallic=0.0, roughness=0.5, 
                        emission_color_srgb=None, emission_strength=0.0):
    mat = bpy.data.materials.new(name)
    nodes = mat.node_tree.nodes
    bsdf = nodes.get("Principled BSDF")
    
    bsdf.inputs["Base Color"].default_value = srgb_to_linear(base_color_srgb)
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Roughness"].default_value = roughness
    
    if emission_color_srgb and emission_strength > 0:
        if "Emission Color" in bsdf.inputs:
            bsdf.inputs["Emission Color"].default_value = srgb_to_linear(emission_color_srgb)
        elif "Emission" in bsdf.inputs:
            bsdf.inputs["Emission"].default_value = srgb_to_linear(emission_color_srgb)
        if "Emission Strength" in bsdf.inputs:
            bsdf.inputs["Emission Strength"].default_value = emission_strength
            
    return mat

def create_hazard_material(name):
    mat = bpy.data.materials.new(name)
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    bsdf = nodes.get("Principled BSDF")
    
    bsdf.inputs["Metallic"].default_value = 0.1
    bsdf.inputs["Roughness"].default_value = 0.4
    
    tex_coord = nodes.new('ShaderNodeTexCoord')
    mapping = nodes.new('ShaderNodeMapping')
    mapping.inputs['Rotation'].default_value[2] = math.radians(45.0)
    mapping.inputs['Scale'].default_value[0] = 5.0
    mapping.inputs['Scale'].default_value[1] = 5.0
    mapping.inputs['Scale'].default_value[2] = 5.0
    links.new(tex_coord.outputs['Generated'], mapping.inputs['Vector'])
    
    wave = nodes.new('ShaderNodeTexWave')
    wave.wave_type = 'BANDS'
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    
    ramp = nodes.new('ShaderNodeValToRGB')
    ramp.color_ramp.interpolation = 'CONSTANT'
    c1 = srgb_to_linear((0.95, 0.75, 0.0, 1.0)) # Yellow #E6B800
    c2 = srgb_to_linear((0.05, 0.05, 0.05, 1.0)) # Dark #1A1A1A
    ramp.color_ramp.elements[0].position = 0.0
    ramp.color_ramp.elements[0].color = c1
    ramp.color_ramp.elements.new(0.5)
    ramp.color_ramp.elements[1].position = 0.5
    ramp.color_ramp.elements[1].color = c2
    links.new(wave.outputs['Color'], ramp.inputs['Fac'])
    
    links.new(ramp.outputs['Color'], bsdf.inputs['Base Color'])
    return mat

def make_box(name, size, loc, rot=(0,0,0), mat=None, coll=None):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    mesh = bpy.data.meshes.new(name+"_mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    coll.objects.link(obj)
    add_bevel_weighted_normals(obj)
    return obj

def make_cylinder(name, radius, depth, verts=32, loc=(0,0,0), rot=(0,0,0), mat=None, coll=None, r2=None):
    if r2 is None: r2 = radius
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=radius, radius2=r2, depth=depth)
    mesh = bpy.data.meshes.new(name+"_mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    obj.rotation_euler = rot
    if mat: obj.data.materials.append(mat)
    coll.objects.link(obj)
    add_bevel_weighted_normals(obj)
    return obj

def make_sphere(name, radius, loc, mat=None, coll=None):
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=4, radius=radius)
    mesh = bpy.data.meshes.new(name+"_mesh")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    obj.location = loc
    if mat: obj.data.materials.append(mat)
    coll.objects.link(obj)
    for poly in obj.data.polygons: poly.use_smooth = True
    return obj

def build_base(coll, mats):
    mat_orange = mats['orange']
    mat_metal = mats['metal']
    mat_dark = mats['dark']
    mat_glass = mats['glass']
    mat_core = mats['core']
    mat_cyan = mats['cyan']
    mat_hazard = mats['hazard']
    
    # 1. Base Platform & Hydraulic Support Stilts
    make_box("BasePlatform", (24, 16, 1.2), (0, 0, -1.2), mat=mat_dark, coll=coll)
    
    stilt_coords = [(-9, -6), (9, -6), (-9, 5), (9, 5), (-4, -10), (4, -10)]
    for i, (sx, sy) in enumerate(stilt_coords):
        make_box(f"Stilt_{i}", (1.2, 1.2, 8.0), (sx, sy, -5.2), mat=mat_dark, coll=coll)
        make_cylinder(f"StiltFoot_{i}", 1.2, 0.8, loc=(sx, sy, -9.2), mat=mat_metal, coll=coll)

    # 2. Main Octagonal Command Tower
    make_cylinder("CmdTowerL1", 5.2, 4.2, verts=8, loc=(0, -2, 2.3), rot=(0,0,math.radians(22.5)), mat=mat_orange, coll=coll)
    # Armored Window Band
    make_cylinder("CmdTowerGlas", 5.3, 1.3, verts=8, loc=(0, -2, 3.9), rot=(0,0,math.radians(22.5)), mat=mat_glass, coll=coll)
    # Window Mullions
    for i in range(8):
        a = i * (math.pi*2.0/8.0)
        make_box(f"CmdMullion_{i}", (0.3, 0.4, 1.6), (math.sin(a)*5.2, -2+math.cos(a)*5.2, 3.9), rot=(0,0,-a), mat=mat_dark, coll=coll)
    
    make_cylinder("CmdTowerRoof1", 5.2, 0.9, verts=8, loc=(0, -2, 5.0), rot=(0,0,math.radians(22.5)), mat=mat_orange, coll=coll, r2=4.2)
    make_cylinder("CmdTowerRoof2", 4.2, 1.0, verts=8, loc=(0, -2, 5.9), rot=(0,0,math.radians(22.5)), mat=mat_metal, coll=coll)
    
    # Upper Radome Dome & Antenna Mast
    make_sphere("RadomeSphere", 1.8, (0, -2, 7.1), mat=mat_metal, coll=coll)
    make_cylinder("AntennaMast", 0.12, 4.5, loc=(1.2, -1.5, 7.8), mat=mat_dark, coll=coll)
    make_cylinder("AntennaDish", 0.9, 0.15, loc=(1.5, -1.5, 9.4), rot=(0,math.radians(65),0), mat=mat_metal, coll=coll)
    make_box("AntennaLight", (0.25, 0.25, 0.25), (1.2, -1.5, 10.2), mat=mat_core, coll=coll)
    
    # 3. Habitable Side Wings
    make_box("Wing_Left", (6.5, 7.5, 3.8), (-7.5, -2, 1.9), mat=mat_orange, coll=coll)
    make_box("Wing_Right", (6.5, 7.5, 3.8), (7.5, -2, 1.9), mat=mat_orange, coll=coll)
    
    # Vents on Wings
    for i in range(4):
        make_box(f"WingVentL_{i}", (3.2, 0.7, 0.4), (-7.5, -4 + i*1.6, 3.9), mat=mat_dark, coll=coll)
        make_box(f"WingVentR_{i}", (3.2, 0.7, 0.4), (7.5, -4 + i*1.6, 3.9), mat=mat_dark, coll=coll)
        make_box(f"WingCyanL_{i}", (0.2, 1.4, 0.2), (-10.8, -4 + i*1.6, 1.9), mat=mat_cyan, coll=coll)
        make_box(f"WingCyanR_{i}", (0.2, 1.6, 0.2), (10.8, -4 + i*1.6, 1.9), mat=mat_cyan, coll=coll)

    # 4. Central Fuel/Water Tank with Clamps (Prominently Elevated behind Command Module)
    make_box("TankBase", (12, 4.5, 2.0), (0, 3.5, 5.0), mat=mat_dark, coll=coll)
    make_cylinder("FuelTank", 2.2, 11.0, loc=(0, 3.5, 6.1), rot=(0, math.radians(90), 0), mat=mat_metal, coll=coll)
    # Tank clamps
    make_cylinder("TankClamp_1", 2.3, 0.7, loc=(-3.5, 3.5, 6.1), rot=(0, math.radians(90), 0), mat=mat_orange, coll=coll)
    make_cylinder("TankClamp_2", 2.3, 0.7, loc=(3.5, 3.5, 6.1), rot=(0, math.radians(90), 0), mat=mat_orange, coll=coll)
    make_box("TankPipeH", (8, 0.5, 0.5), (0, 5.5, 6.1), mat=mat_dark, coll=coll)
    
    # 5. Cantilever Lower Hangar & Deployable Vehicle Ramp
    make_box("HangarCantilever", (9, 7.5, 3.5), (-1.5, -8.5, -0.5), mat=mat_dark, coll=coll)
    make_box("HangarDoorGap", (6.0, 0.3, 2.8), (-1.5, -12.3, -0.5), mat=mat_dark, coll=coll)
    make_box("HangarDoor", (5.2, 0.2, 2.5), (-1.5, -12.2, -0.5), mat=mat_metal, coll=coll)
    
    # Cyan LED Frame on Hangar Door
    make_box("HangarLED_L", (0.2, 0.3, 2.8), (-4.3, -12.4, -0.5), mat=mat_cyan, coll=coll)
    make_box("HangarLED_R", (0.2, 0.3, 2.8), (1.3, -12.4, -0.5), mat=mat_cyan, coll=coll)
    make_box("HangarLED_T", (5.8, 0.3, 0.2), (-1.5, -12.4, 0.9), mat=mat_cyan, coll=coll)
    
    # Deployable Vehicle Ramp with Procedural & Geometric Hazard Stripes
    make_box("VehicleRampBase", (5.0, 5.5, 0.3), (-1.5, -14.8, -1.8), rot=(math.radians(18), 0, 0), mat=mat_hazard, coll=coll)
    make_box("RampGuideL", (0.3, 5.5, 0.5), (-4.0, -14.8, -1.7), rot=(math.radians(18), 0, 0), mat=mat_dark, coll=coll)
    make_box("RampGuideR", (0.3, 5.5, 0.5), (1.0, -14.8, -1.7), rot=(math.radians(18), 0, 0), mat=mat_dark, coll=coll)
    
    # 3D Black Steel Hazard Stripe Bars across yellow ramp
    for s in range(5):
        sy = -12.8 - s * 0.85
        sz = -1.15 - s * 0.28
        make_box(f"HazardBar_{s}", (4.6, 0.4, 0.32), (-1.5, sy, sz), rot=(math.radians(18), 0, math.radians(25)), mat=mat_dark, coll=coll)

    # 6. Catwalks & Handrails with Cyan LED Trim
    make_box("Catwalk_F", (16, 1.6, 0.2), (0, -8.5, 1.4), mat=mat_metal, coll=coll)
    make_box("CatwalkLED_F", (16, 0.1, 0.1), (0, -9.3, 1.55), mat=mat_cyan, coll=coll)
    
    make_box("Catwalk_L", (1.6, 14.0, 0.2), (-10.5, 0, 1.4), mat=mat_metal, coll=coll)
    make_box("CatwalkLED_L", (0.1, 14.0, 0.1), (-11.3, 0, 1.55), mat=mat_cyan, coll=coll)
    
    make_box("Catwalk_R", (1.6, 14.0, 0.2), (10.5, 0, 1.4), mat=mat_metal, coll=coll)
    make_box("CatwalkLED_R", (0.1, 14.0, 0.1), (11.3, 0, 1.55), mat=mat_cyan, coll=coll)

    # 7. PROMINENT 2x2 GRID OF 4 INCANDESCENT ORANGE POWER CORES (#FF7700, Strength 35.0)
    # Positioned directly on the front-right bulkhead module facing camera view
    make_box("PowerCoreFrame", (5.2, 0.4, 4.8), (6.2, -5.6, 2.2), rot=(0, 0, math.radians(-15)), mat=mat_dark, coll=coll)
    
    core_coords_2x2 = [
        (4.8, -5.9, 3.4), (7.6, -5.9, 3.4),
        (4.8, -5.9, 1.0), (7.6, -5.9, 1.0)
    ]
    
    for i, pos in enumerate(core_coords_2x2):
        rot_v = (math.radians(90), 0, math.radians(-15))
        # Bezel Flange
        make_cylinder(f"PowerNozzleBezel_{i}", 1.25, 0.5, loc=pos, rot=rot_v, mat=mat_metal, coll=coll)
        # Inner Chamber
        make_cylinder(f"PowerNozzleChamber_{i}", 1.1, 0.6, loc=(pos[0], pos[1]-0.1, pos[2]), rot=rot_v, mat=mat_dark, coll=coll)
        # GLOWING ORANGE CORE DISK
        make_cylinder(f"PowerCore_{i}", 0.95, 0.7, loc=(pos[0], pos[1]-0.2, pos[2]), rot=rot_v, mat=mat_core, coll=coll)
        
        # Dedicated core lights emitting warm orange illumination
        pcl_data = bpy.data.lights.new(f"PowerCoreLight_{i}", type='POINT')
        pcl_data.energy = 1200.0
        pcl_data.color = srgb_to_linear((1.0, 0.467, 0.0, 1.0))[:3]
        pcl_obj = bpy.data.objects.new(f"PowerCoreLight_{i}", pcl_data)
        pcl_obj.location = Vector((pos[0], pos[1]-0.8, pos[2]))
        coll.objects.link(pcl_obj)

def setup_lighting(coll):
    # Main Key Light (Sun)
    kl_data = bpy.data.lights.new("Sun_Key", type='SUN')
    kl_data.energy = 4.5
    kl_data.angle = math.radians(10.0)
    kl_data.color = srgb_to_linear((1.0, 0.95, 0.8, 1.0))[:3]
    kl_obj = bpy.data.objects.new("Sun_Key", kl_data)
    kl_obj.rotation_euler = Euler((math.radians(45), math.radians(15), math.radians(40)))
    coll.objects.link(kl_obj)
    
    # Fill Light (Sun)
    fl_data = bpy.data.lights.new("Sun_Fill", type='SUN')
    fl_data.energy = 2.0
    fl_data.angle = math.radians(70.0)
    fl_data.color = srgb_to_linear((0.35, 0.55, 1.0, 1.0))[:3]
    fl_obj = bpy.data.objects.new("Sun_Fill", fl_data)
    fl_obj.rotation_euler = Euler((math.radians(30), math.radians(-50), math.radians(-140)))
    coll.objects.link(fl_obj)
    
    # Hangar & Ramp Fill Spot Light
    hl_data = bpy.data.lights.new("Hangar_Spot", type='SPOT')
    hl_data.energy = 2000.0
    hl_data.spot_size = math.radians(80.0)
    hl_data.color = srgb_to_linear((1.0, 0.75, 0.3, 1.0))[:3]
    hl_obj = bpy.data.objects.new("Hangar_Spot", hl_data)
    hl_obj.location = Vector((0.0, -9.0, -1.0))
    hl_obj.rotation_euler = Euler((math.radians(70), 0, 0))
    coll.objects.link(hl_obj)

def setup_camera(coll, scene):
    cam_data = bpy.data.cameras.new("Isometric_Camera")
    cam_data.lens = 19
    cam_obj = bpy.data.objects.new("Isometric_Camera", cam_data)
    
    # Exact required Camera coords: (18, -22, 14) pointing to (0, 0, 1.0)
    cam_pos = Vector((18.0, -22.0, 14.0))
    target = Vector((0.0, 0.0, 1.0))
    
    cam_obj.location = cam_pos
    direction = target - cam_pos
    cam_obj.rotation_euler = direction.to_track_quat('-Z', 'Y').to_euler()
    
    coll.objects.link(cam_obj)
    scene.camera = cam_obj
    return cam_obj

def setup_compositor(scene):
    group = bpy.data.node_groups.new('CompositorTree', type='CompositorNodeTree')
    scene.compositing_node_group = group
    nodes = group.nodes
    links = group.links
    
    rlayers = nodes.new('CompositorNodeRLayers')
    glare = nodes.new('CompositorNodeGlare')
    if 'Type' in glare.inputs:
        glare.inputs['Type'].default_value = 'Bloom'
    if 'Threshold' in glare.inputs:
        glare.inputs['Threshold'].default_value = 0.8
        
    n_out = nodes.new('NodeGroupOutput')
    group.interface.new_socket(name='Image', in_out='OUTPUT', socket_type='NodeSocketColor')
    
    links.new(rlayers.outputs['Image'], glare.inputs['Image'])
    links.new(glare.outputs['Image'], n_out.inputs['Image'])

def main():
    print("Initializing Asset 06 Base Terrestre de Investigación #2...")
    coll, scene = init_scene()
    
    print("Creating AAA Materials...")
    mats = {
        'orange': create_pbr_material("Mat_IndustrialOrange", (0.898, 0.420, 0.141, 1), metallic=0.2, roughness=0.35),
        'metal': create_pbr_material("Mat_SlateMetal", (0.24, 0.26, 0.29, 1), metallic=0.7, roughness=0.35),
        'dark': create_pbr_material("Mat_DarkSteel", (0.015, 0.015, 0.015, 1), metallic=0.85, roughness=0.4),
        'glass': create_pbr_material("Mat_ArmoredGlass", (0.110, 0.188, 0.251, 1), metallic=0.9, roughness=0.1),
        'core': create_pbr_material("Mat_OrangeCore", (0.0, 0.0, 0.0, 1), emission_color_srgb=(1.000, 0.467, 0.000, 1), emission_strength=35.0),
        'cyan': create_pbr_material("Mat_CyanLED", (0.0, 0.0, 0.0, 1), emission_color_srgb=(0.0, 0.941, 1.000, 1), emission_strength=8.0),
        'hazard': create_hazard_material("Mat_HazardStripe")
    }
    
    print("Building modular geometry...")
    build_base(coll, mats)
    setup_lighting(coll)
    setup_camera(coll, scene)
    
    print("Configuring rendering settings in EEVEE...")
    scene.render.engine = 'BLENDER_EEVEE'
    scene.render.resolution_x = 1920
    scene.render.resolution_y = 1080
    scene.render.resolution_percentage = 100
    scene.view_settings.view_transform = 'AgX'
    
    setup_compositor(scene)
    
    preview_png_path = r"E:\naves mmo\blender\scifi_terrestrial_base_2_preview.png"
    glb_export_path = r"E:\naves mmo\client\assets\scifi_terrestrial_base_2.glb"
    
    scene.render.filepath = preview_png_path
    scene.render.image_settings.file_format = 'PNG'
    
    print("Rendering Thumbnail...")
    bpy.ops.render.render(write_still=True)
    
    print("Exporting GLB...")
    bpy.ops.export_scene.gltf(
        filepath=glb_export_path,
        export_format='GLB',
        export_apply=True,
        export_materials='EXPORT',
        export_cameras=False,
        export_lights=False
    )
    
    print("Asset 06 Export & Render Sequence Complete.")

if __name__ == "__main__":
    main()
