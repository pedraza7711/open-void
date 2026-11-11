# ============================================================
#  Crea las animaciones del yermón sobre blender/yermon.blend, las pasa
#  por el árbitro y, si se pide, saca vídeos de revisión.
#
#     E:/BLENDER/blender.exe -b blender/yermon.blend --python blender/yermon_animar.py -- [solo=caminar,trotar] [videos]
# ============================================================

import bpy, os, sys, math, subprocess, importlib
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import yermon_anim as A
import yermon_acciones as AC
from mathutils import Vector, Matrix

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
VIDEOS = os.path.join(RAIZ, "_fotos_yermon", "videos")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SOLO = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("solo=")), None)

rig = bpy.data.objects["yermon_rig"]


def mallas(encendidas):
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for m in o.modifiers:
                m.show_viewport = encendidas


def catalogo():
    """nombre -> (segundos, ciclo, función de pose)."""
    paso, ambla, galope, giro = A.marchas()
    C = {}

    def marcha(nombre, m, raiz):
        C[nombre] = (m.T, True, lambda t, m=m, raiz=raiz: A.pose_marcha(m, raiz, t))

    marcha("caminar", paso, A.raiz_recta(1.4))
    marcha("trotar", ambla, A.raiz_recta(3.0))
    marcha("galope", galope, A.raiz_recta(6.5))
    marcha("girar_izq", giro, A.raiz_giro(30.0 / giro.T))
    marcha("girar_der", giro, A.raiz_giro(-30.0 / giro.T))
    C.update(AC.acciones())
    return C


def crear():
    mallas(False)
    informe = []
    for nombre, (seg, ciclo, pose_de) in catalogo().items():
        if SOLO and nombre not in SOLO:
            continue
        suelo = bpy.data.objects["yermon_cuerpo"] if nombre in EN_EL_SUELO else None
        toma = A.Toma(rig, nombre, seg, ciclo).grabar(pose_de, suelo=suelo).muelles()
        act = toma.accion()
        alcance, suelo = A.arbitro(rig, act)
        informe.append((nombre, toma.n, alcance, suelo))
    mallas(True)
    print("\nÁRBITRO DE ANIMACIONES")
    for nombre, n, alcance, suelo in informe:
        aviso = "  <-- PATINA" if alcance > 0.01 else ""
        aviso += "  <-- SE HUNDE" if suelo < -0.02 else ""
        cuerpo = ""
        if nombre in EN_EL_SUELO:
            hundido = cuerpo_bajo_suelo(nombre)
            cuerpo = "  piel bajo el suelo: %.3f m" % hundido
            aviso += "  <-- CUERPO HUNDIDO" if hundido > 0.12 else ""
        print("  %-14s %4d fot.  pata sin llegar: %.3f m  suela bajo el suelo: %.3f m%s%s"
              % (nombre, n, alcance, -suelo, cuerpo, aviso))
    return informe


EN_EL_SUELO = ("tumbarse", "tumbado", "levantarse", "muerte")


def cuerpo_bajo_suelo(nombre):
    """Lo más hondo que llega la piel (no el pelo, que se aplasta), cada 4
    fotogramas. Un poco es normal: panza y pecho se aplastan contra el suelo."""
    act = bpy.data.actions[nombre]
    rig.animation_data.action = act
    cuerpo = bpy.data.objects["yermon_cuerpo"]
    sc = bpy.context.scene
    peor = 0.0
    for f in range(0, int(act.frame_range[1]) + 1, 4):
        sc.frame_set(f)
        ev = cuerpo.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = ev.to_mesh()
        mw = ev.matrix_world
        peor = max(peor, -min((mw @ v.co).z for v in me.vertices))
        ev.to_mesh_clear()
    return peor


def videos(nombres):
    sc = bpy.context.scene
    os.makedirs(VIDEOS, exist_ok=True)
    cam = sc.camera
    sc.render.resolution_x, sc.render.resolution_y = 800, 520
    try:
        sc.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    for nombre in nombres:
        act = bpy.data.actions[nombre]
        rig.animation_data.action = act
        n = int(act.frame_range[1])
        ciclo = bool(act.get("ciclo"))
        # el desplazamiento de la raíz en una vuelta, para encadenar dos
        sc.frame_set(n)
        vuelta_m = rig.pose.bones["raiz"].matrix.copy()
        carpeta = os.path.join(VIDEOS, nombre)
        os.makedirs(carpeta, exist_ok=True)
        # las marchas, dos vueltas para ver que enlazan; los reposos largos, una
        total = (2 * n if n < 60 else n) if ciclo else n + 1
        for f in range(total):
            k, v = (f % n, f // n) if ciclo else (f, 0)
            rig.matrix_world = vuelta_m if v else Matrix()
            sc.frame_set(k)
            centro = rig.matrix_world @ rig.pose.bones["raiz"].head + Vector((0, 0.3, 1.6))
            cam.location = centro + Vector((9.5, 6.0, 1.6))
            cam.rotation_euler = (centro - cam.location).to_track_quat('-Z', 'Y').to_euler()
            sc.render.filepath = os.path.join(carpeta, "%04d.png" % f)
            bpy.ops.render.render(write_still=True)
        rig.matrix_world = Matrix()
        salida = os.path.join(VIDEOS, nombre + ".mp4")
        subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(A.FPS), "-i",
                        os.path.join(carpeta, "%04d.png"), "-vf", "format=yuv420p", "-c:v", "libx264",
                        "-crf", "23", salida])
        print("vídeo:", salida)


informe = crear()
bpy.ops.wm.save_mainfile()
if "videos" in ARGS:
    videos([i[0] for i in informe])
