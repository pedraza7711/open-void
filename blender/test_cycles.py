import bpy

scene = bpy.context.scene
scene.render.engine = 'CYCLES'
scene.cycles.samples = 32
scene.cycles.device = 'CPU'
print("Cycles setup complete. Samples:", scene.cycles.samples)
