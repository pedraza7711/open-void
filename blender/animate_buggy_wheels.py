import bpy
import math

def animate_buggy_wheels(blend_path):
    print(f"Opening blend file: {blend_path}")
    bpy.ops.wm.open_mainfile(filepath=blend_path)
    
    wheel_centers = {
        'FL': (-1.50, 1.85, 0.40),
        'FR': (1.50, 1.85, 0.40),
        'RL': (-1.50, -1.85, 0.40),
        'RR': (1.50, -1.85, 0.40)
    }
    
    # 1. Classify objects into wheels or body
    wheel_objects = {'FL': [], 'FR': [], 'RL': [], 'RR': []}
    
    for obj in bpy.data.objects:
        if obj.type != 'MESH':
            continue
        
        # Check distance to each wheel center
        for w_name, center in wheel_centers.items():
            dist_xy = math.sqrt((obj.location.x - center[0])**2 + (obj.location.y - center[1])**2)
            # If object is within radius 1.2m of wheel center and not chassis/hood/blade
            if dist_xy < 1.1 and obj.name not in ['SkidPlate', 'FrontHood', 'BulldozerBlade']:
                wheel_objects[w_name].append(obj)
                break

    print("Found wheel objects:")
    for w_name, objs in wheel_objects.items():
        print(f"  {w_name}: {len(objs)} objects")

    # 2. Create 4 Empty Controllers & Parent Wheel Meshes
    wheel_empties = {}
    for w_name, center in wheel_centers.items():
        empty_name = f"WheelControl_{w_name}"
        if empty_name in bpy.data.objects:
            empty_obj = bpy.data.objects[empty_name]
        else:
            empty_obj = bpy.data.objects.new(empty_name, None)
            empty_obj.empty_display_type = 'CIRCLE'
            empty_obj.empty_display_size = 1.0
            bpy.context.collection.objects.link(empty_obj)
        
        empty_obj.location = center
        wheel_empties[w_name] = empty_obj
        
        # Parent meshes to empty without shifting positions
        for m_obj in wheel_objects[w_name]:
            # Keep transform
            matrix_world = m_obj.matrix_world.copy()
            m_obj.parent = empty_obj
            m_obj.matrix_world = matrix_world

    # 3. Animate the Wheel Empties (Forward Spin Animation)
    scene = bpy.context.scene
    scene.frame_start = 1
    scene.frame_end = 60
    
    # Spin 2 full forward rotations (4*pi rad) over 60 frames
    total_rot = math.tau * 2.0
    
    for w_name, empty_obj in wheel_empties.items():
        empty_obj.animation_data_clear()
        empty_obj.rotation_mode = 'XYZ'
        
        # Keyframe 1
        empty_obj.rotation_euler = (0, 0, 0)
        empty_obj.keyframe_insert(data_path="rotation_euler", frame=1)
        
        # Keyframe 61 (loops back seamlessly at frame 60)
        empty_obj.rotation_euler = (-total_rot, 0, 0)
        empty_obj.keyframe_insert(data_path="rotation_euler", frame=61)
        
        # Set linear interpolation for seamless constant speed spinning (Blender 5.2 compatible)
        if empty_obj.animation_data and empty_obj.animation_data.action:
            action = empty_obj.animation_data.action
            if hasattr(action, 'layers'):
                for layer in action.layers:
                    for strip in layer.strips:
                        for cb in strip.channelbags:
                            for fc in cb.fcurves:
                                for kf in fc.keyframe_points:
                                    kf.interpolation = 'LINEAR'
            elif hasattr(action, 'fcurves'):
                for fc in action.fcurves:
                    for kf in fc.keyframe_points:
                        kf.interpolation = 'LINEAR'

    print("Wheel spin animation applied successfully!")

    # 4. Save updated blend file
    bpy.ops.wm.save_mainfile(filepath=blend_path)
    print(f"Saved animated blend to: {blend_path}")

    # 5. Export animated GLB
    glb_out = r"E:\naves mmo\client\assets\lunar_buggy.glb"
    bpy.ops.export_scene.gltf(filepath=glb_out, export_format='GLB', export_animations=True)
    print(f"Exported animated GLB to: {glb_out}")

if __name__ == "__main__":
    blend_file = r"E:\naves mmo\blender\buggyCHR.blend"
    animate_buggy_wheels(blend_file)
