import bpy

scene = bpy.context.scene
print("Current render engine:", scene.render.engine)
for eng in ['CYCLES', 'BLENDER_EEVEE_NEXT', 'BLENDER_EEVEE', 'BLENDER_WORKBENCH']:
    try:
        scene.render.engine = eng
        print("Engine set to:", scene.render.engine)
    except Exception as e:
        print("Engine", eng, "failed:", e)
