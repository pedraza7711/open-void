# Banco rápido sobre estelero.blend: aplica una pose y la fotografía desde
# varias vistas.  E:/BLENDER/blender.exe -b blender/estelero.blend --python
#     blender/estelero_mirar.py -- pose=plegado [vistas=arriba,lado,frente]
import bpy, os, sys, math
from mathutils import Vector

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib, estelero_rig
importlib.reload(estelero_rig)

ARGS = dict(a.split("=", 1) for a in (sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []) if "=" in a)
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "_fotos_estelero", "mirar")
VISTAS = {
    "arriba": ((0.3, -0.6, 6.0), (0, -0.1, 0)),
    "lado": ((5.5, 0.0, 0.3), (0, -0.05, 0)),
    "frente": ((0.0, 6.5, 0.6), (0, 0, 0)),
    "abajo": ((0.3, 0.4, -6.0), (0, -0.1, 0)),
    "tres": ((4.0, 5.5, 1.6), (0, 0.05, 0.05)),
    "atras": ((2.5, -5.0, 1.8), (0, -0.2, 0)),
}

rig = bpy.data.objects["estelero_rig"]
estelero_rig.descanso(rig)
dict(estelero_rig.poses())[ARGS.get("pose", "plegado")](rig)
bpy.context.view_layer.update()
cam = bpy.context.scene.camera
sc = bpy.context.scene
sc.render.resolution_x, sc.render.resolution_y = 800, 560
os.makedirs(SALIDA, exist_ok=True)
for v in ARGS.get("vistas", "arriba,lado,frente,tres").split(","):
    pos, mira = VISTAS[v]
    cam.location = Vector(pos)
    cam.rotation_euler = (Vector(mira) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = os.path.join(SALIDA, "%s_%s.png" % (ARGS.get("pose", "plegado"), v))
    bpy.ops.render.render(write_still=True)
