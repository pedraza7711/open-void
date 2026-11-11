# ============================================================
#  ANIMACIONES DEL TOLMO: motor de pasos de nudillos, grabador y árbitro
#
#  Se toma del yermón (yermon_anim.py) la Pose en ejes de mundo, la Marcha,
#  la Toma (muelles y escritura de la acción) y el modo de predecir la huella
#  con la trayectoria de la raíz (el pie apoyado no patina por construcción).
#  Lo propio del tolmo:
#   - anda sobre los nudillos: la mano apoya en los nudillos y, al despegar,
#     rueda sobre ellos (la muñeca sube y adelanta); el pie rueda sobre los dedos;
#   - la suela de cada mano y cada pie se mide en la malla de reposo, no se pone a ojo;
#   - el grabador lee los huesos como quedan (matrix_basis), porque las acciones
#     mezclan la Pose, giros en ejes de mundo y la IK con el polo elegido;
#   - la forma correctora del pecho (corr_lanzar) se graba en la misma acción.
# ============================================================

import bpy, math, os, sys, importlib
import numpy as np
from mathutils import Vector, Quaternion, Matrix, Euler

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import yermon_anim as YA
import tolmo_rig as TR
importlib.reload(YA)
importlib.reload(TR)

FPS = YA.FPS
LADOS = TR.LADOS
Q, Pose, _s, _ventana = YA.Q, YA.Pose, YA._s, YA._ventana
raiz_recta, raiz_giro, Marcha = YA.raiz_recta, YA.raiz_giro, YA.Marcha
CTRL = ("ctrl_pie.L", "ctrl_mano.L", "ctrl_pie.R", "ctrl_mano.R")
YA.MUELLES["saco"] = (230, 24, 12)          # el saco de la garganta tiembla al andar y al bramar

TOBILLO = {}      # cabeza del control en reposo (muñeca / tobillo)
PUNTA = {}        # de la cabeza del control al borde delantero de la suela
TALON = {}
SUELA = {}        # altura de la suela bajo la cabeza del control (negativa)


def preparar(rig, cuerpo):
    """Mide en la malla de reposo dónde apoyan las manos y los pies."""
    co = np.array([v.co for v in cuerpo.data.vertices], np.float32)
    for c in CTRL:
        h = rig.data.bones[c].head_local.copy()
        TOBILLO[c] = h
        mano = "mano" in c
        cerca = (np.abs(co[:, 0] - h.x) < 0.9) & (co[:, 1] > h.y - (0.6 if mano else 0.9)) & \
                (co[:, 1] < h.y + (1.2 if mano else 1.8)) & (co[:, 2] < 0.25)
        bajos = co[cerca]
        z0 = float(bajos[:, 2].min())
        SUELA[c] = z0 - h.z
        planta = bajos[bajos[:, 2] < z0 + 0.12]
        PUNTA[c] = Vector((0, float(planta[:, 1].max()) - h.y, SUELA[c]))
        TALON[c] = Vector((0, float(planta[:, 1].min()) - h.y, SUELA[c]))
    return {c: (round(SUELA[c], 3), round(PUNTA[c].y, 2), round(TALON[c].y, 2)) for c in CTRL}


# ------------------------------------------------------------
#  MOTOR DE PASOS
# ------------------------------------------------------------

def _a_mundo(raiz, t, p_local):
    pos, yaw = raiz(t)
    return pos + Matrix.Rotation(yaw, 3, 'Z') @ p_local, yaw


def _a_raiz(raiz, t, p_mundo, yaw_mundo):
    pos, yaw = raiz(t)
    return Matrix.Rotation(-yaw, 3, 'Z') @ (p_mundo - pos), yaw_mundo - yaw


def _rodar(ctrl, tob_plano, yaw, th):
    """Tobillo con el pie (o la mano) girado th grados sobre su punta."""
    if th == 0:
        return tob_plano.copy()
    R = Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(math.radians(th), 3, 'X')
    punta = tob_plano + Matrix.Rotation(yaw, 3, 'Z') @ PUNTA[ctrl]
    return punta - R @ PUNTA[ctrl]


def _holgura(ctrl, th):
    R = Matrix.Rotation(math.radians(th), 3, 'X')
    bajo = min((R @ PUNTA[ctrl]).z, (R @ TALON[ctrl]).z)
    return Vector((0, 0, max(0.0, SUELA[ctrl] - bajo)))


def estado_pie(m, raiz, ctrl, t):
    T, d = m.T, m.apoyo
    mano = "mano" in ctrl
    fase = (t / T + m.fases[ctrl]) % 1.0
    reposo = TOBILLO[ctrl] + Vector((0, m.c["avance"] * (1.0 if mano else 0.6), 0))

    def huella(t_toque):
        return _a_mundo(raiz, t_toque + d * T * 0.5, reposo)

    despegue = 0.25
    giro_desp = -28.0 if mano else -22.0       # la mano rueda sobre los nudillos
    if fase < d:
        u = fase / d
        p, yaw = huella(t - fase * T)
        th = giro_desp * _s((u - (1 - despegue)) / despegue)
        tob = _rodar(ctrl, p, yaw, th)
        apoyo, vuelo = math.sin(math.pi * u), 0.0
    else:
        s = (fase - d) / (1 - d)
        p0, yaw0 = huella(t - fase * T)
        p1, yaw1 = huella(t + (1 - fase) * T)
        a0 = _rodar(ctrl, p0, yaw0, giro_desp)
        th = giro_desp + (m.doblez - giro_desp) * _s(s / 0.35)
        th *= 1 - _s((s - 0.55) / 0.33)
        k = _s(s)
        yaw = yaw0 + (yaw1 - yaw0) * k
        base = a0.lerp(p1, k)
        alto = m.alto * (1.25 if mano else 1.0)
        arco = alto * math.sin(math.pi * min(s * 1.08, 1.0)) ** 0.85
        tob = base + Vector((0, 0, arco)) + _holgura(ctrl, th)
        apoyo, vuelo = 0.0, math.sin(math.pi * s)
    loc, yaw_l = _a_raiz(raiz, t, tob, yaw)
    return loc, yaw_l, th, apoyo, vuelo, fase


def pose_marcha(m, raiz, t):
    P = Pose()
    pos, yaw = raiz(t)
    P["raiz"] = (Q(z=math.degrees(yaw)), pos.copy())
    est = {}
    for ctrl in CTRL:
        loc, yaw_l, th, apoyo, vuelo, fase = estado_pie(m, raiz, ctrl, t)
        est[ctrl] = (apoyo, vuelo, fase)
        P[ctrl] = (Q(z=math.degrees(yaw_l)) @ Q(x=th), loc - TOBILLO[ctrl])
        lado = ctrl[-1]
        if "pie" in ctrl:
            P["dedos_tra." + lado] = (Q(x=-th * 0.8), None)
        else:
            # la escápula resbala sobre las costillas con la mano (sin ella el brazo, casi
            # recto, no llega a los extremos del paso)
            adelanto = loc.y - TOBILLO[ctrl].y
            s = 1 if lado == "R" else -1
            P.gira("escapula." + lado, z=s * 9.0 * adelanto / 1.5)
    c = m.c

    def carga(a, b):
        return est[a][0] + est[b][0]

    hL, hR, fL, fR = "ctrl_pie.L", "ctrl_pie.R", "ctrl_mano.L", "ctrl_mano.R"
    sube_cad = m.bota * c["bote"] * (carga(hL, hR) - 1.0)
    sube_cruz = m.bota * c["bote"] * (carga(fL, fR) - 1.0)
    apoyos = [(est[k][0], TOBILLO[k].x) for k in CTRL]
    total = sum(a for a, _ in apoyos) or 1.0
    vaiven = c["vaiven"] * sum(a * x for a, x in apoyos) / total / 2.5
    ladeo_cad = c["cadera_ladeo"] * (est[hR][1] - est[hL][1])
    ladeo_cruz = c["cruz_ladeo"] * (est[fR][1] - est[fL][1])
    guino = 3.0 * (est[hL][1] - est[hR][1]) * (1 if m.bota > 0 else 0.5)
    P.mueve("cadera", (vaiven, 0, sube_cad - c["agacha"]))
    P.gira("cadera", y=ladeo_cad, z=guino)
    caida = math.degrees(math.atan2(sube_cruz - sube_cad, 3.6)) / 3.0
    arqueo = c["arqueo"] * math.sin(2 * math.pi * (t / m.T) + 0.4)
    # los hombros se mecen con las manos: es lo que más se lee de lejos en una bestia así
    meneo = c.get("meneo", 4.0) * (est[fR][1] - est[fL][1])
    for n in ("columna_1", "columna_2", "columna_3"):
        P.gira(n, x=caida + arqueo, y=(ladeo_cruz - ladeo_cad) / 3.0, z=-guino / 3.0 + meneo / 3.0)
    t_atras = t - 0.12 * m.T
    nod = sum(estado_pie(m, raiz, k, t_atras)[3] for k in (fL, fR)) - 1.0
    cab = c["cabeceo"] * nod
    P.gira("cuello", x=-caida * 2.0 - cab * 0.6, y=-ladeo_cruz * 0.6, z=-meneo * 0.7)
    P.gira("cabeza", x=-caida * 0.8 + cab * 0.5 - arqueo * 1.5, z=-meneo * 0.3)
    return P


def marchas():
    # paso: secuencia lateral como los grandes simios (TI, DI, TD, DD), con mucho peso: el cuerpo
    # se mece de una mano a otra y los hombros ruedan
    paso = Marcha(T=56 / FPS, apoyo=0.68, alto=0.6, doblez=-45,
                  fases={"ctrl_pie.L": 0.0, "ctrl_mano.L": 0.75, "ctrl_pie.R": 0.5, "ctrl_mano.R": 0.25},
                  cuerpo=dict(bote=0.22, vaiven=0.38, cadera_ladeo=5.0, cruz_ladeo=7.0, cabeceo=5.0,
                              meneo=11.0))
    # carga: medio galope con fase en el aire, lomo que se encoge y se estira, cabeza baja
    carga = Marcha(T=24 / FPS, apoyo=0.36, alto=1.05, doblez=-58, bota=-1,
                   fases={"ctrl_pie.L": 0.0, "ctrl_pie.R": 0.1, "ctrl_mano.L": 0.52, "ctrl_mano.R": 0.62},
                   cuerpo=dict(bote=0.4, vaiven=0.08, cadera_ladeo=4.0, cruz_ladeo=6.0, cabeceo=9.0,
                               arqueo=12.0, agacha=0.45, avance=0.7, meneo=5.0))
    giro = Marcha(T=66 / FPS, apoyo=0.72, alto=0.4, doblez=-35,
                  fases={"ctrl_pie.L": 0.0, "ctrl_mano.L": 0.75, "ctrl_pie.R": 0.5, "ctrl_mano.R": 0.25},
                  cuerpo=dict(bote=0.1, vaiven=0.2, cabeceo=2.5, meneo=6.0))
    return paso, carga, giro


# ------------------------------------------------------------
#  GRABAR
# ------------------------------------------------------------

def bajar_si_no_alcanza(rig, holgura=0.965):
    """Si un control queda más lejos de lo que estira su pata, baja la cadera (patas) o inclina
    el tronco (brazos) lo justo. Solo depende de la pose: no tiembla."""
    pbs, dl = rig.pose.bones, bpy.context.view_layer
    for _ in range(4):
        dl.update()
        peor = {"tra": 0.0, "del": 0.0}
        for lado, _ in LADOS:
            for tipo, a, b, ctrl in (("tra", "muslo", "tibia", "ctrl_pie"), ("del", "humero", "antebrazo", "ctrl_mano")):
                raiz = pbs["%s.%s" % (a, lado)].head
                largo = pbs["%s.%s" % (a, lado)].length + pbs["%s.%s" % (b, lado)].length
                meta = pbs["%s.%s" % (ctrl, lado)].head
                d = meta - raiz
                tope = largo * holgura
                if d.length > tope:
                    horiz = max(tope * tope - d.x * d.x - d.y * d.y, 0.0)
                    peor[tipo] = max(peor[tipo], (raiz.z - meta.z) - math.sqrt(horiz) + 0.003)
        if peor["tra"] <= 0 and peor["del"] <= 0:
            return
        if peor["tra"] > 0:
            c = pbs["cadera"]
            c.matrix = Matrix.Translation((0, 0, -peor["tra"])) @ c.matrix
        if peor["del"] > 0:
            TR.girar_mundo(rig, "columna_1", 'X', -math.degrees(peor["del"] / 3.0))


def _clave_corr(cuerpo):
    k = cuerpo.data.shape_keys
    return k.key_blocks.get("corr_lanzar") if k else None


class Grabacion:
    """Graba una acción: cada fotograma, la función de pose deja el rig como debe estar; aquí
    se lee como queda, se simulan los muelles y se escribe la acción (huesos y correctora)."""

    def __init__(self, rig, cuerpo, nombre, segundos, ciclo):
        self.rig, self.cuerpo, self.nombre, self.ciclo = rig, cuerpo, nombre, ciclo
        self.n = int(round(segundos * FPS))
        self.toma = YA.Toma(rig, nombre, segundos, ciclo)
        self.corr = []

    def grabar(self, pose_de, alcance=True, suelo=False):
        rig, dl = self.rig, bpy.context.view_layer
        soltar_acciones(rig, self.cuerpo)
        kb = _clave_corr(self.cuerpo)
        for f in range(self.n + 1):
            TR.descanso(rig)
            for pb in rig.pose.bones:
                pb.rotation_mode = 'QUATERNION'
            pose_de(rig, f / FPS)
            dl.update()
            if alcance:
                bajar_si_no_alcanza(rig)
            if suelo:
                apoyar_en_el_suelo(rig, self.cuerpo)
            dl.update()
            for pb in rig.pose.bones:
                m = pb.matrix_basis
                self.toma.rot.setdefault(pb.name, []).append(m.to_quaternion())
                self.toma.loc.setdefault(pb.name, []).append(m.translation.copy())
            self.corr.append(kb.value if kb else 0.0)
        # los cuaterniones, sin cambios de signo (Godot interpola componentes)
        for n, serie in self.toma.rot.items():
            for i in range(1, len(serie)):
                if serie[i].dot(serie[i - 1]) < 0:
                    serie[i] = -serie[i]
        return self

    def accion(self):
        for pb in self.rig.pose.bones:
            pb.rotation_mode = 'QUATERNION'
        # los muelles, sin el avance de la raíz: si no, el saco se queda atrás todo el paso y salta
        # al otro tope cuando la raíz vuelve al principio del ciclo
        rot_raiz, loc_raiz = self.toma.rot["raiz"], self.toma.loc["raiz"]
        self.toma.rot["raiz"] = [Quaternion() for _ in rot_raiz]
        self.toma.loc["raiz"] = [Vector() for _ in loc_raiz]
        self.toma.muelles()
        self.toma.rot["raiz"], self.toma.loc["raiz"] = rot_raiz, loc_raiz
        act = self.toma.accion()
        kb = _clave_corr(self.cuerpo)
        if kb is not None and max(self.corr) > 1e-3:
            llave = self.cuerpo.data.shape_keys
            llave.animation_data_create()
            llave.animation_data.action = act          # Blender 5: antes de crear la curva
            fc = act.fcurve_ensure_for_datablock(llave, 'key_blocks["corr_lanzar"].value')
            fc.keyframe_points.add(self.n + 1)
            datos = []
            for f in range(self.n + 1):
                datos += [f, self.corr[f]]
            fc.keyframe_points.foreach_set("co", datos)
            fc.update()
        return act


def apoyar_en_el_suelo(rig, cuerpo, aplasta=0.08):
    """La piel no pasa del suelo más de lo que se aplasta: si pasa, sube el centro lo justo."""
    for _ in range(3):
        dl = bpy.context.view_layer
        dl.update()
        ev = cuerpo.evaluated_get(bpy.context.evaluated_depsgraph_get())
        me = ev.to_mesh()
        co = np.empty(len(me.vertices) * 3, np.float32)
        me.vertices.foreach_get("co", co)
        ev.to_mesh_clear()
        bajo = float(co.reshape(-1, 3)[:, 2].min())
        if bajo >= -aplasta - 0.002:
            break
        c = rig.pose.bones["centro"]
        c.matrix = Matrix.Translation((0, 0, -aplasta - bajo)) @ c.matrix


# ------------------------------------------------------------
#  ÁRBITRO
# ------------------------------------------------------------

DEFORMA_SALTO = 20.0     # grados por fotograma, como en el estelero y el cavador


def arbitro(rig, cuerpo, act, en_el_suelo=False, cada=2):
    """Mide en la acción ya escrita:
      - alcance: cuánto le falta a cada mano y pie para llegar a su control (si no llega, patina);
      - suelo: lo más hondo que baja la piel (en las de pie, solo cuenta lo de manos y pies);
      - patinaje: cuánto se mueve en el mundo la suela mientras apoya (marchas);
      - saltos: el mayor giro de un hueso de deformación entre dos fotogramas;
      - hombro: el mayor giro del húmero respecto a la escápula (más de ~120° aplasta el hombro)."""
    cuaterniones(rig)
    rig.animation_data.action = act
    llave = cuerpo.data.shape_keys
    if llave and llave.animation_data:
        llave.animation_data.action = act if any("key_blocks" in fc.data_path for fc in _curvas(act)) else None
    sc = bpy.context.scene
    pbs = rig.pose.bones
    f0, f1 = (int(x) for x in act.frame_range)
    peor_alc, peor_suelo, peor_salto, peor_hombro = 0.0, 0.0, 0.0, 0.0
    salto_de = ""
    hondo_en = ""
    previo = None
    defo = [pb for pb in pbs if pb.bone.use_deform and not pb.name.startswith(("parpado", "raiz", "centro"))]
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        for ctrl, hueso in (("ctrl_mano.L", "mano.L"), ("ctrl_mano.R", "mano.R"),
                            ("ctrl_pie.L", "pie.L"), ("ctrl_pie.R", "pie.R")):
            peor_alc = max(peor_alc, (pbs[hueso].head - pbs[ctrl].head).length)
        for lado, _ in LADOS:
            peor_hombro = max(peor_hombro, TR.giro_hombro(rig, lado))
        actual = {pb.name: pb.matrix.to_quaternion() for pb in defo}
        if previo:
            for n, q in actual.items():
                a = math.degrees(q.rotation_difference(previo[n]).angle)
                a = min(a, 360.0 - a)          # q y -q son el mismo giro
                if a > peor_salto:
                    peor_salto, salto_de = a, "%s (f%d)" % (n, f)
        previo = actual
        if (f - f0) % cada == 0:
            ev = cuerpo.evaluated_get(bpy.context.evaluated_depsgraph_get())
            me = ev.to_mesh()
            co = np.empty(len(me.vertices) * 3, np.float32)
            me.vertices.foreach_get("co", co)
            ev.to_mesh_clear()
            co = co.reshape(-1, 3)
            raiz = rig.matrix_world @ pbs["raiz"].matrix
            # al suelo del mundo (la raíz va por el suelo)
            i = int(np.argmin(co[:, 2]))
            if float(co[i, 2]) < peor_suelo:
                peor_suelo = float(co[i, 2])
                hondo_en = "f%d (%.1f, %.1f, %.1f)" % (f, co[i, 0], co[i, 1], co[i, 2])
    return {"alcance": round(peor_alc, 3), "suelo": round(peor_suelo, 3), "salto": round(peor_salto, 1),
            "salto_de": salto_de, "hombro": round(peor_hombro, 1), "hondo_en": hondo_en}


def soltar_acciones(rig, cuerpo):
    """Sin acción asignada: si no, cada actualización de la escena vuelve a poner encima la pose
    de la acción anterior (el reposo arrastraba los 3,4 m de raíz del final de andar)."""
    if rig.animation_data:
        rig.animation_data.action = None
    llave = cuerpo.data.shape_keys
    if llave and llave.animation_data:
        llave.animation_data.action = None


def cuaterniones(rig):
    """Todos los huesos en cuaterniones y sin restos de Euler: las acciones se escriben en
    cuaterniones y, con un hueso en modo Euler, Blender ignora sus curvas al reproducirla."""
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        pb.rotation_euler = (0, 0, 0)


def _curvas(act):
    for capa in act.layers:
        for tira in capa.strips:
            for cb in tira.channelbags:
                for fc in cb.fcurves:
                    yield fc
