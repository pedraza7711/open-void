# ============================================================
#  Crea las animaciones del estelero sobre blender/estelero.blend, las pasa
#  por el árbitro y, si se pide, saca hojas y vídeos de revisión.
#
#     E:/BLENDER/blender.exe -b blender/estelero.blend --python blender/estelero_animar.py
#         -- [solo=batir,planear] [hojas] [videos]
#
#  Árbitro de vuelo (un ave no pisa, así que mide otras cosas):
#   - ala dentro del cuerpo: vértices del ala y de las remeras que en reposo
#     están fuera de la piel y en la pose se meten más de 2 cm;
#   - alas cruzadas: un vértice de un ala que pasa al otro lado del lomo;
#   - saltos: un hueso (sin contar los muelles) que gira más de 20° de un
#     fotograma al siguiente, también entre el último y el primero de un ciclo.
# ============================================================

import bpy, os, sys, math, subprocess, json
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import yermon_anim as A
import estelero_anim as E
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

A.MUELLES = E.MUELLES          # Toma.muelles() simula estos
E.REPOSO.update({b.name: b.matrix_local.to_3x3().to_quaternion() for b in bpy.data.objects["estelero_rig"].data.bones})

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "_fotos_estelero", "videos")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SOLO = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("solo=")), None)

rig = bpy.data.objects["estelero_rig"]
CUERPO = bpy.data.objects["estelero_cuerpo"]
PRUEBA = [bpy.data.objects[n] for n in ("estelero_alas", "estelero_remeras")]


def mallas(encendidas):
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for m in o.modifiers:
                m.show_viewport = encendidas


def _evaluada(ob):
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = ev.to_mesh()
    P = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", P)
    P = P.reshape(-1, 3)
    tris = None
    if ob is CUERPO:
        me.calc_loop_triangles()
        tris = [tuple(t.vertices) for t in me.loop_triangles]
    ev.to_mesh_clear()
    return P, tris


def _dentro(bvh, P, holgura):
    """Profundidad dentro de la piel de cada punto (0 si está fuera)."""
    prof = np.zeros(len(P), np.float32)
    for i, p in enumerate(P):
        loc, nrm, _, d = bvh.find_nearest(Vector(p.tolist()))
        if loc is not None and (Vector(p.tolist()) - loc).dot(nrm) < 0:
            prof[i] = d
    return prof


class Arbitro:
    def __init__(self):
        rig.animation_data_create()
        rig.animation_data.action = None
        for pb in rig.pose.bones:
            pb.rotation_mode = 'QUATERNION'
            pb.rotation_quaternion = (1, 0, 0, 0)
            pb.location = (0, 0, 0)
        bpy.context.view_layer.update()
        P, tris = _evaluada(CUERPO)
        bvh = BVHTree.FromPolygons([Vector(p.tolist()) for p in P], tris)
        self.muestra = {}
        for ob in PRUEBA:
            Q, _ = _evaluada(ob)
            # el hombro se solapa con la piel por fuerza: se mira del hombro afuera
            idx = np.arange(0, len(Q), 3)
            idx = idx[np.abs(Q[idx, 0]) > 0.3]
            # las terciarias tapan el lomo y se solapan con las del otro lado, como en las aves
            if "plumas" in ob:
                ter = np.zeros(len(Q), bool)
                for base, cnt, tag in json.loads(ob["plumas"]):
                    if tag["t"] == "ter":
                        ter[base:base + cnt] = True
                idx = idx[~ter[idx]]
            fuera = _dentro(bvh, Q[idx], 0) < 1e-4
            self.muestra[ob.name] = (idx[fuera], np.sign(Q[idx[fuera], 0]))

    def juzgar(self, act, cada=2):
        rig.animation_data.action = act
        sc = bpy.context.scene
        n = int(act.frame_range[1])
        peor_dentro, peor_cruce = 0.0, 0.0
        for f in range(0, n + 1, cada):
            sc.frame_set(f)
            P, tris = _evaluada(CUERPO)
            bvh = BVHTree.FromPolygons([Vector(p.tolist()) for p in P], tris)
            for ob in PRUEBA:
                idx, lado = self.muestra[ob.name]
                Q, _ = _evaluada(ob)
                Q = Q[idx]
                peor_dentro = max(peor_dentro, float(_dentro(bvh, Q, 0).max(initial=0)))
                cruza = np.where(np.abs(lado) > 0, -Q[:, 0] * lado, -1)
                peor_cruce = max(peor_cruce, float(cruza.max(initial=0)))
        # saltos de un fotograma a otro
        peor_salto, donde = 0.0, ""
        muelles = set(E.MUELLES)
        vals = {}
        for f in range(n + 1):
            sc.frame_set(f)
            for pb in rig.pose.bones:
                # los párpados parpadean de golpe, como debe ser
                if pb.bone.use_deform and pb.name not in muelles and not pb.name.startswith("parpado"):
                    vals.setdefault(pb.name, []).append(pb.matrix.to_quaternion())
        for nombre, qs in vals.items():
            pares = list(zip(qs[:-1], qs[1:]))
            if act.get("ciclo"):
                pares.append((qs[-1], qs[0]))
            for a, b in pares:
                ang = math.degrees(a.rotation_difference(b).angle)
                ang = min(ang, 360 - ang)
                if ang > peor_salto:
                    peor_salto, donde = ang, nombre
        return peor_dentro, peor_cruce, peor_salto, donde


def crear():
    mallas(False)
    tomas = []
    for nombre, (seg, ciclo, pose_de) in E.acciones().items():
        if SOLO and nombre not in SOLO:
            continue
        toma = A.Toma(rig, nombre, seg, ciclo).grabar(pose_de, alcance=False).muelles()
        # q y -q son el mismo giro, pero entre claves el signo no puede saltar
        # (Godot interpola los componentes y daría una vuelta entera)
        for serie in toma.rot.values():
            for i in range(1, len(serie)):
                if serie[i].dot(serie[i - 1]) < 0:
                    serie[i] = -serie[i]
        tomas.append((nombre, toma.n, toma.accion()))
    mallas(True)
    arb = Arbitro()
    print("\nÁRBITRO DE VUELO")
    informe = []
    for nombre, n, act in tomas:
        dentro, cruce, salto, donde = arb.juzgar(act)
        aviso = "  <-- ALA DENTRO DEL CUERPO" if dentro > 0.02 else ""
        aviso += "  <-- ALAS CRUZADAS" if cruce > 0.01 else ""
        aviso += "  <-- SALTO" if salto > 20 else ""
        print("  %-13s %4d fot.  ala en el cuerpo: %.3f m  cruce: %.3f m  giro máx/fot: %4.1f° (%s)%s"
              % (nombre, n, dentro, cruce, salto, donde, aviso))
        informe.append(nombre)
    return informe


def _camara(cam, f, total, nombre):
    """Cámara que da media vuelta despacio alrededor del ave."""
    a = math.radians(30 + 120 * f / max(total - 1, 1))
    r, alto = 6.5, 1.3
    if nombre.startswith("a_la_par"):
        a = math.radians(-60 + 40 * f / max(total - 1, 1)) if nombre.endswith("der") else math.radians(240 - 40 * f / max(total - 1, 1))
    mira = Vector((0, 0.1, 0.05))
    cam.location = mira + Vector((math.cos(a) * r, math.sin(a) * r, alto))
    cam.rotation_euler = (mira - cam.location).to_track_quat('-Z', 'Y').to_euler()


def render(nombres, hojas_solo=False):
    sc = bpy.context.scene
    cam = sc.camera
    cam.data.lens = 50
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
        total = (2 * n if n < 45 else n) if ciclo else n + 1
        carpeta = os.path.join(SALIDA, nombre)
        os.makedirs(carpeta, exist_ok=True)
        cuadros = [round(i * (total - 1) / 7) for i in range(8)] if hojas_solo else range(total)
        for f in cuadros:
            sc.frame_set(f % n if ciclo else f)
            _camara(cam, f, total, nombre)
            sc.render.filepath = os.path.join(carpeta, "%04d.png" % f)
            bpy.ops.render.render(write_still=True)
        hoja = [os.path.join(carpeta, "%04d.png" % round(i * (total - 1) / 7)) for i in range(8)]
        subprocess.run(["python", os.path.join(RAIZ, "tools", "hoja_fotos.py"),
                        os.path.join(SALIDA, "hoja_%s.jpg" % nombre), "4"] + hoja)
        if not hojas_solo:
            subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(A.FPS), "-i",
                            os.path.join(carpeta, "%04d.png"), "-vf", "format=yuv420p", "-c:v", "libx264",
                            "-crf", "23", os.path.join(SALIDA, nombre + ".mp4")])
            print("vídeo:", nombre)


informe = crear()
bpy.ops.wm.save_mainfile()
if "hojas" in ARGS or "videos" in ARGS:
    render(informe, hojas_solo="videos" not in ARGS)
