# ============================================================
#  Crea las animaciones del cavador sobre blender/cavador.blend, las pasa
#  por el árbitro y, si se pide, saca hojas y vídeos de revisión.
#
#     E:/BLENDER/blender.exe -b blender/cavador.blend --python blender/cavador_animar.py
#         -- [solo=nadar,salir] [hojas] [videos]
#
#  Árbitro de un cuerpo sin patas (no pisa ni vuela; mide otras cosas):
#   - suelo, según la acción:
#       enterrado:  el eje no puede salir de la arena;
#       superficie: la piel y las aletas no pasan 5 cm bajo el suelo;
#       brecha:     el eje cruza la arena SOLO por los agujeros previstos,
#                   y cada agujero no se mueve (es el "pie que no patina");
#   - codo: ninguna junta del eje dobla más de 24° (las placas se abrirían);
#   - cuerpo cruzado: dos tramos del eje no se acercan más que sus grosores;
#   - saltos: ningún hueso gira más de 20° de un fotograma al siguiente,
#     también entre el último y el primero de un ciclo.
# ============================================================

import bpy, os, sys, math, subprocess, json
import numpy as np
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import yermon_anim as A
import cavador as C
import cavador_rig as CR
import cavador_anim as K
from mathutils import Vector

A.MUELLES = K.MUELLES
RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SALIDA = os.path.join(RAIZ, "_fotos_cavador", "videos")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SOLO = next((a.split("=", 1)[1].split(",") for a in ARGS if a.startswith("solo=")), None)

rig = bpy.data.objects["cavador_rig"]
CUERPO = bpy.data.objects["cavador_cuerpo"]
ALETAS = bpy.data.objects["cavador_aletas"]
bpy.context.scene.render.fps = K.FPS


def mallas(encendidas):
    for o in bpy.data.objects:
        if o.type == 'MESH':
            for m in o.modifiers:
                m.show_viewport = encendidas


# ------------------------------------------------------------
#  GRABAR
# ------------------------------------------------------------

def grabar(nombre, seg, ciclo, fn):
    E = K.Esqueleto(rig)
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
    toma = A.Toma(rig, nombre, seg, ciclo)
    for f in range(toma.n + 1):
        r = fn(f / K.FPS)
        cam, a, raiz_y, extra, capas = r[:5]
        M = E.sobre(cam, a, vientre=len(r) > 5 and r[5])
        for c in capas:
            E.doblar(M, *c)
        for n, (q, loc) in E.locales(M, raiz_y, extra).items():
            toma.rot.setdefault(n, []).append(q)
            toma.loc.setdefault(n, []).append(loc)
    toma.muelles()
    # q y -q son el mismo giro, pero entre claves el signo no puede saltar
    for serie in toma.rot.values():
        for i in range(1, len(serie)):
            if serie[i].dot(serie[i - 1]) < 0:
                serie[i] = -serie[i]
    return toma


# ------------------------------------------------------------
#  ÁRBITRO
# ------------------------------------------------------------

def _juntas():
    """Puntos del eje de delante a atrás: (hueso, 'head'|'tail', s de reposo)."""
    vistos = {}
    for n in K.EJE:
        b = rig.data.bones[n]
        for cual, p in (("head", b.head_local), ("tail", b.tail_local)):
            clave = round(p.y, 3)
            if clave not in vistos:
                vistos[clave] = (n, cual, C.s_de(p.y))
    return [vistos[k] for k in sorted(vistos, reverse=True)]


JUNTAS = _juntas()
# la junta del cuello: la cabeza es una pieza rígida de 0,94 m (casi tres
# segmentos), así que la misma curva le da casi el triple de ángulo
CUELLO = [i for i, (n, c, _) in enumerate(JUNTAS) if n == "cabeza" and c == "head"][0]
TOPE_CODO, TOPE_CUELLO = 24.0, 35.0


def _eje_en_pose():
    pbs = rig.pose.bones
    return np.array([list(getattr(pbs[n], cual)) for n, cual, _ in JUNTAS])


def _mas_bajo(ob):
    ev = ob.evaluated_get(bpy.context.evaluated_depsgraph_get())
    me = ev.to_mesh()
    P = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", P)
    ev.to_mesh_clear()
    return float(P.reshape(-1, 3)[:, 2].min())


def juzgar(act):
    rig.animation_data_create()
    rig.animation_data.action = act
    sc = bpy.context.scene
    n = int(act.frame_range[1])
    suelo = act["suelo"]
    radios = np.array([C.ANCHO * C.radio(s) for _, _, s in JUNTAS])
    excluir = set(K.MUELLES) | {"raiz", "centro"}
    cruces, peor_suelo, peor_codo, peor_cruce, donde_codo = [], 0.0, 0.0, 9.0, ""
    peor_cuello = 0.0
    quats = {}
    for f in range(n + 1):
        sc.frame_set(f)
        J = _eje_en_pose()
        seg = np.diff(J, axis=0)
        seg /= np.linalg.norm(seg, axis=1, keepdims=True)
        cos = np.clip((seg[:-1] * seg[1:]).sum(1), -1, 1)
        ang = np.degrees(np.arccos(cos))
        peor_cuello = max(peor_cuello, float(ang[CUELLO - 1]))
        ang[CUELLO - 1] = 0
        if ang.max() > peor_codo:
            peor_codo = float(ang.max())
            k = int(ang.argmax()) + 1
            donde_codo = "%s.%s f%d" % (JUNTAS[k][0], JUNTAS[k][1], f)
        D = np.linalg.norm(J[:, None] - J[None], axis=2)
        i, j = np.triu_indices(len(J), 5)
        peor_cruce = min(peor_cruce, float((D[i, j] / (radios[i] + radios[j])).min()))
        if suelo == "enterrado":
            peor_suelo = max(peor_suelo, float(J[:, 2].max()) + 0.2)
        elif suelo == "superficie" and f % 2 == 0:
            peor_suelo = max(peor_suelo, -0.05 - min(_mas_bajo(CUERPO), _mas_bajo(ALETAS)))
        elif suelo == "brecha":
            z = J[:, 2]
            for k in np.flatnonzero((z[:-1] < 0) != (z[1:] < 0)):
                t = z[k] / (z[k] - z[k + 1])
                cruces.append(J[k] + (J[k + 1] - J[k]) * t)
        for pb in rig.pose.bones:
            if pb.bone.use_deform and pb.name not in excluir and not pb.name.startswith("parpado"):
                quats.setdefault(pb.name, []).append(pb.matrix.to_quaternion())
    avisos = []
    if suelo == "brecha":
        hoyos = [np.array(h) for h in json.loads(act["agujeros"])]
        por_hoyo = [[] for _ in hoyos]
        fuera = 0.0
        for c in cruces:
            d = [abs(c[1] - h[1]) + abs(c[0] - h[0]) for h in hoyos]
            k = int(np.argmin(d))
            if d[k] > 0.7:
                fuera = max(fuera, d[k])
            else:
                por_hoyo[k].append(c[1])
        mueve = max([max(v) - min(v) for v in por_hoyo if v] or [0.0])
        peor_suelo = max(fuera, mueve - 0.3)
        texto_suelo = "fuera de agujero %.2f m, agujero se mueve %.2f m" % (fuera, mueve)
        if fuera > 0:
            avisos.append("CRUZA LA ARENA FUERA DE LOS AGUJEROS")
        if mueve > 0.3:
            avisos.append("EL AGUJERO SE MUEVE")
    elif suelo == "enterrado":
        texto_suelo = "eje sobre la arena: %.2f m" % max(peor_suelo, 0)
        if peor_suelo > 0:
            avisos.append("SE SALE DE LA ARENA")
    else:
        texto_suelo = "piel bajo el suelo: %.3f m de más" % max(peor_suelo, 0)
        if peor_suelo > 0:
            avisos.append("PIEL BAJO EL SUELO")
    peor_salto, donde = 0.0, ""
    for nombre, qs in quats.items():
        pares = list(zip(qs[:-1], qs[1:]))
        if act.get("ciclo"):
            pares.append((qs[-1], qs[0]))
        for a, b in pares:
            ang = math.degrees(a.rotation_difference(b).angle)
            ang = min(ang, 360 - ang)
            if ang > peor_salto:
                peor_salto, donde = ang, nombre
    if peor_codo > TOPE_CODO:
        avisos.append("CODO")
    if peor_cuello > TOPE_CUELLO:
        avisos.append("CUELLO")
    if peor_cruce < 1.0:
        avisos.append("CUERPO CRUZADO")
    if peor_salto > 20:
        avisos.append("SALTO")
    print("  %-13s %4d fot.  %s  codo máx %4.1f° (%s)  cuello %4.1f°  holgura %.2f  giro máx/fot %4.1f° (%s)%s"
          % (act.name, n, texto_suelo, peor_codo, donde_codo, peor_cuello, peor_cruce, peor_salto, donde,
             ("  <-- " + ", ".join(avisos)) if avisos else ""))
    return avisos


def crear():
    mallas(False)
    hechas = []
    for nombre, (seg, ciclo, suelo, fn, meta) in K.acciones().items():
        if SOLO and nombre not in SOLO:
            continue
        act = grabar(nombre, seg, ciclo, fn).accion()
        act["suelo"] = suelo
        if suelo == "brecha":
            act["agujeros"] = json.dumps(K.agujeros())
        for k, v in meta.items():
            act[k] = v
        hechas.append(act)
    mallas(True)
    print("\nÁRBITRO DEL CAVADOR")
    malas = {act.name: juzgar(act) for act in hechas}
    return [a.name for a in hechas], malas


# ------------------------------------------------------------
#  HOJAS Y VÍDEOS
# ------------------------------------------------------------

def arena(hoyos):
    """Suelo con un cerco de arena removida alrededor de cada agujero."""
    n, lado = 160, 44.0
    xs = np.linspace(-lado / 2, lado / 2, n)
    X, Y = np.meshgrid(xs, xs + 6, indexing='ij')
    H = 0.02 * np.sin(X * 0.9 + Y * 0.4)
    for hx, hy in hoyos:
        d = np.hypot(X - hx, (Y - hy) * 0.8)
        H += 0.3 * np.exp(-((d - 1.05) / 0.4) ** 2) - 0.35 * np.exp(-(d / 0.75) ** 2)
    V = np.stack([X.ravel(), Y.ravel(), H.ravel()], 1)
    idx = np.arange(n * n).reshape(n, n)
    F = np.stack([idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()], 1)
    me = bpy.data.meshes.new("arena")
    me.from_pydata(V.tolist(), [], F.tolist())
    ob = bpy.data.objects.new("arena", me)
    bpy.context.scene.collection.objects.link(ob)
    for p in me.polygons:
        p.use_smooth = True
    me.materials.append(C.mat_arena())
    return ob


VISTA = {   # (desde, hacia, sigue a la raíz)
    "nadar": ((6.5, 7.5, 4.2), (0, 0.2, -0.4), False),
    "nadar_rapido": ((6.5, 7.5, 4.2), (0, 0.2, -0.4), False),
    "acechar": ((5.0, 7.0, 2.6), (0, 1.2, -0.2), False),
    "reptar": ((7.0, 3.0, 7.5), (0, 0.8, 0.3), True),
    "salir": ((9.5, 3.5, 2.4), (0, 6.0, 0.9), False),
    "alzado": ((8.5, 4.0, 2.4), (0, 6.6, 1.1), False),
    "golpe": ((9.5, 4.5, 2.4), (0, 7.6, 1.0), False),
    "respingo": ((8.5, 4.0, 2.4), (0, 6.6, 1.1), False),
    "zambullirse": ((15.0, 3.0, 4.0), (0, 8.2, 0.6), False),
}


def render(nombres, videos):
    sc = bpy.context.scene
    cam = C.estudio(suelo=False)
    sc.render.resolution_x, sc.render.resolution_y = 800, 520
    try:
        sc.eevee.taa_render_samples = 16
    except AttributeError:
        pass
    suelo = arena(K.agujeros())
    for nombre in nombres:
        act = bpy.data.actions[nombre]
        rig.animation_data.action = act
        n = int(act.frame_range[1])
        ciclo = bool(act.get("ciclo"))
        total = (2 * n if n < 45 else n) if ciclo else n + 1
        desde, hacia, sigue = VISTA[nombre]
        # enterrado: también sin arena ("rayos X"), si no no se ve el cuerpo
        pasadas = [("", False)] + ([("_rayos", True)] if act["suelo"] == "enterrado" else [])
        for sufijo, sin_arena in pasadas:
            suelo.hide_render = sin_arena
            carpeta = os.path.join(SALIDA, nombre + sufijo)
            os.makedirs(carpeta, exist_ok=True)
            hoja = [round(i * (total - 1) / 7) for i in range(8)]
            cuadros = range(total) if videos else hoja
            for f in cuadros:
                sc.frame_set(f % n if ciclo else f)
                dy = rig.pose.bones["raiz"].location.y if sigue else 0.0
                cam.location = Vector(desde) + Vector((0, dy, 0))
                cam.rotation_euler = (Vector(hacia) + Vector((0, dy, 0)) - cam.location).to_track_quat('-Z', 'Y').to_euler()
                sc.render.filepath = os.path.join(carpeta, "%04d.png" % f)
                bpy.ops.render.render(write_still=True)
            subprocess.run(["python", os.path.join(RAIZ, "tools", "hoja_fotos.py"),
                            os.path.join(SALIDA, "hoja_%s%s.jpg" % (nombre, sufijo)), "4"] +
                           [os.path.join(carpeta, "%04d.png" % f) for f in hoja])
            if videos:
                subprocess.run(["ffmpeg", "-y", "-loglevel", "error", "-framerate", str(K.FPS), "-i",
                                os.path.join(carpeta, "%04d.png"), "-vf", "format=yuv420p", "-c:v", "libx264",
                                "-crf", "23", os.path.join(SALIDA, nombre + sufijo + ".mp4")])
                print("vídeo:", nombre + sufijo)
    suelo.hide_render = False


nombres, malas = crear()
bpy.ops.wm.save_mainfile()
if "hojas" in ARGS or "videos" in ARGS:
    render(nombres, "videos" in ARGS)
