import bpy
import math

def create_pbr_material(name, color=(0.8, 0.8, 0.8, 1.0), metallic=0.0, roughness=0.5,
                        emission_color=(0, 0, 0, 1.0), emission_strength=0.0, bump_strength=0.05):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_out.location = (300, 0)
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (0, 0)
    links.new(bsdf.outputs['BSDF'], node_out.inputs['Surface'])
    
    if 'Base Color' in bsdf.inputs:
        bsdf.inputs['Base Color'].default_value = color
    if 'Metallic' in bsdf.inputs:
        bsdf.inputs['Metallic'].default_value = metallic
    if 'Roughness' in bsdf.inputs:
        bsdf.inputs['Roughness'].default_value = roughness
        
    if emission_strength > 0:
        if 'Emission Color' in bsdf.inputs:
            bsdf.inputs['Emission Color'].default_value = emission_color
        elif 'Emission' in bsdf.inputs:
            bsdf.inputs['Emission'].default_value = emission_color
        if 'Emission Strength' in bsdf.inputs:
            bsdf.inputs['Emission Strength'].default_value = emission_strength
            
    if bump_strength > 0:
        tex_noise = nodes.new(type='ShaderNodeTexNoise')
        tex_noise.location = (-400, -150)
        tex_noise.inputs['Scale'].default_value = 40.0
        tex_noise.inputs['Detail'].default_value = 4.0
        
        bump = nodes.new(type='ShaderNodeBump')
        bump.location = (-200, -150)
        bump.inputs['Strength'].default_value = bump_strength
        
        links.new(tex_noise.outputs['Factor'], bump.inputs['Height'])
        links.new(bump.outputs['Normal'], bsdf.inputs['Normal'])
        
    return mat

def create_hazard_stripe_material(name="Mat_HazardStripe"):
    mat = bpy.data.materials.new(name=name)
    mat.use_nodes = True
    nodes = mat.node_tree.nodes
    links = mat.node_tree.links
    nodes.clear()
    
    node_out = nodes.new(type='ShaderNodeOutputMaterial')
    node_out.location = (400, 0)
    
    bsdf = nodes.new(type='ShaderNodeBsdfPrincipled')
    bsdf.location = (150, 0)
    links.new(bsdf.outputs['BSDF'], node_out.inputs['Surface'])
    bsdf.inputs['Metallic'].default_value = 0.2
    bsdf.inputs['Roughness'].default_value = 0.4
    
    tex_coord = nodes.new(type='ShaderNodeTexCoord')
    tex_coord.location = (-600, 0)
    
    mapping = nodes.new(type='ShaderNodeMapping')
    mapping.location = (-420, 0)
    mapping.inputs['Rotation'].default_value[2] = math.radians(45.0)
    mapping.inputs['Scale'].default_value[0] = 8.0
    links.new(tex_coord.outputs['Object'], mapping.inputs['Vector'])
    
    wave = nodes.new(type='ShaderNodeTexWave')
    wave.location = (-250, 0)
    wave.wave_type = 'BANDS'
    wave.bands_direction = 'X'
    links.new(mapping.outputs['Vector'], wave.inputs['Vector'])
    
    val_to_rgb = nodes.new(type='ShaderNodeValToRGB')
    val_to_rgb.location = (-70, 0)
    val_to_rgb.color_ramp.interpolation = 'CONSTANT'
    val_to_rgb.color_ramp.elements[0].position = 0.0
    val_to_rgb.color_ramp.elements[0].color = (1.0, 0.6, 0.0, 1.0)
    val_to_rgb.color_ramp.elements.new(0.5)
    val_to_rgb.color_ramp.elements[1].color = (0.1, 0.1, 0.1, 1.0)
    links.new(wave.outputs['Color'], val_to_rgb.inputs['Fac'])
    
    links.new(val_to_rgb.outputs['Color'], bsdf.inputs['Base Color'])
    return mat

m1 = create_pbr_material("TestPBR", color=(0.9, 0.36, 0.0, 1.0), metallic=0.15, roughness=0.35, bump_strength=0.08)
m2 = create_hazard_stripe_material("TestHazard")
print("Materials created successfully:", m1.name, m2.name)
