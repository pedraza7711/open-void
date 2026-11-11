# ============================================================
#  ANIMACIONES DEL YERMÓN
#
#  Todo se calcula, no se dibuja a mano, pero con la misma lógica que un
#  animador:
#   - Motor de pasos: cada pie tiene su fase; en apoyo se queda clavado en
#     el mundo (cero patinaje por construcción) y en vuelo hace un arco con
#     el pie doblado. La huella siguiente se predice con la trayectoria de
#     la raíz, así que vale igual para andar recto que para girar en el sitio.
#   - El cuerpo responde a los pies: la cadera y la cruz suben y bajan con
#     la carga de cada pata, se ladean hacia la que apoya y caen del lado de
#     la que vuela; el cuello compensa para que la cabeza no rebote.
#   - Lo secundario (cola, orejas, faldón, barba, joroba, panza) no se anima:
#     se simula con muelles sobre el movimiento ya hecho, y en los ciclos se
#     simulan varias vueltas para que el final enlace con el principio.
#
#  Ejes de giro "de mundo" (ver girar()): x positivo levanta lo que apunta
#  hacia delante y adelanta lo que apunta hacia abajo; z positivo gira hacia
#  la izquierda del animal (-X); y positivo inclina el lomo hacia la derecha.
# ============================================================

import bpy, math
from mathutils import Vector, Quaternion, Euler, Matrix

FPS = 30
LADOS = (("L", -1), ("R", 1))
TOBILLO = {  # cabeza del control en reposo (tobillo / muñeca)
    "ctrl_mano.L": Vector((-0.62, 1.25, 0.45)), "ctrl_mano.R": Vector((0.62, 1.25, 0.45)),
    "ctrl_pie.L": Vector((-0.63, -1.38, 0.45)), "ctrl_pie.R": Vector((0.63, -1.38, 0.45)),
}
PUNTA = Vector((0, 0.3, -0.45))   # de tobillo a la punta de la suela
TALON = Vector((0, -0.26, -0.45))


def _s(x):
    x = min(max(x, 0.0), 1.0)
    return x * x * (3 - 2 * x)


def _ventana(x, a, b, c, d):
    """0 antes de a, sube hasta b, 1 hasta c, baja hasta d."""
    return _s((x - a) / max(b - a, 1e-6)) * (1 - _s((x - c) / max(d - c, 1e-6)))


def Q(x=0.0, y=0.0, z=0.0):
    return Euler((math.radians(x), math.radians(y), math.radians(z)), 'XYZ').to_quaternion()


# ------------------------------------------------------------
#  POSE: lo que vale cada hueso en un instante (en ejes de mundo)
# ------------------------------------------------------------

class Pose(dict):
    def gira(self, hueso, x=0.0, y=0.0, z=0.0):
        q = Q(x, y, z)
        self[hueso] = (self[hueso][0] @ q if hueso in self else q, self.get(hueso, (None, None))[1])
        return self

    def mueve(self, hueso, v):
        q, loc = self.get(hueso, (Quaternion(), None))
        self[hueso] = (q, (loc or Vector()) + Vector(v))
        return self


def aplicar(rig, pose):
    for pb in rig.pose.bones:
        pb.rotation_mode = 'QUATERNION'
        rq = pb.bone.matrix_local.to_3x3().to_quaternion()
        q, loc = pose.get(pb.name, (None, None))
        pb.rotation_quaternion = rq.inverted() @ q @ rq if q is not None else Quaternion()
        pb.location = (rq.inverted() @ loc) if loc is not None else Vector()
        pb.scale = (1, 1, 1)


# ------------------------------------------------------------
#  MOTOR DE PASOS
# ------------------------------------------------------------

class Marcha:
    """Parámetros de un aire (paso, ambladura, galope).
    fases: desfase de cada pie en el ciclo (0 = apoya al empezar)."""

    def __init__(self, T, apoyo, fases, alto, doblez, bota=1.0, cuerpo=None):
        self.T, self.apoyo, self.fases = T, apoyo, fases
        self.alto, self.doblez = alto, doblez     # altura del arco y giro del pie en vuelo
        self.bota = bota                          # 1 = bóveda (andar), -1 = rebote (correr)
        self.c = dict(bote=0.06, vaiven=0.05, cadera_ladeo=3.0, cruz_ladeo=2.5,
                      cabeceo=2.0, cola=8.0, arqueo=0.0, agacha=0.0, avance=0.0)
        self.c.update(cuerpo or {})


def raiz_recta(v):
    return lambda t: (Vector((0, v * t, 0)), 0.0)


def raiz_giro(grados_por_seg):
    return lambda t: (Vector(), math.radians(grados_por_seg * t))


def _a_mundo(raiz, t, p_local):
    pos, yaw = raiz(t)
    return pos + Matrix.Rotation(yaw, 3, 'Z') @ p_local, yaw


def _a_raiz(raiz, t, p_mundo, yaw_mundo):
    pos, yaw = raiz(t)
    return Matrix.Rotation(-yaw, 3, 'Z') @ (p_mundo - pos), yaw_mundo - yaw


def estado_pie(m, raiz, ctrl, t):
    """Devuelve (tobillo en espacio de raíz, yaw, cabeceo del pie, apoyo 0..1, vuelo 0..1)."""
    T, d = m.T, m.apoyo
    trasero = "pie" in ctrl
    fase = (t / T + m.fases[ctrl]) % 1.0
    reposo = TOBILLO[ctrl] + Vector((0, m.c["avance"] * (1 if not trasero else 0.6), 0))

    def huella(t_toque):
        # el pie se planta donde estará bajo el cuerpo a mitad de su apoyo
        return _a_mundo(raiz, t_toque + d * T * 0.5, reposo)

    despegue = 0.22  # último tramo del apoyo: el talón se levanta y el pie rueda sobre la punta
    giro_desp = -22.0 if trasero else -18.0
    if fase < d:
        u = fase / d
        p, yaw = huella(t - fase * T)
        th = giro_desp * _s((u - (1 - despegue)) / despegue)
        tob = _rodar(p, yaw, th)
        apoyo, vuelo = math.sin(math.pi * u), 0.0
    else:
        s = (fase - d) / (1 - d)
        p0, yaw0 = huella(t - fase * T)
        p1, yaw1 = huella(t + (1 - fase) * T)
        a0 = _rodar(p0, yaw0, giro_desp)
        # el pie se dobla del todo al principio del vuelo y llega plano
        th = giro_desp + (m.doblez - giro_desp) * _s(s / 0.35)
        th *= 1 - _s((s - 0.55) / 0.33)
        k = _s(s)
        yaw = yaw0 + (yaw1 - yaw0) * k
        base = a0.lerp(p1, k)
        arco = m.alto * math.sin(math.pi * min(s * 1.08, 1.0)) ** 0.85
        tob = base + Vector((0, 0, arco)) + _holgura(th, yaw)
        p = None
        apoyo, vuelo = 0.0, math.sin(math.pi * s)
    loc, yaw_l = _a_raiz(raiz, t, tob, yaw)
    return loc, yaw_l, th, apoyo, vuelo, fase


def _rodar(tob_plano, yaw, th):
    """Tobillo con el pie girado th grados sobre la punta (si th<0)."""
    if th == 0:
        return tob_plano.copy()
    R = Matrix.Rotation(yaw, 3, 'Z') @ Matrix.Rotation(math.radians(th), 3, 'X')
    punta = tob_plano + Matrix.Rotation(yaw, 3, 'Z') @ PUNTA
    return punta - R @ PUNTA


def _holgura(th, yaw):
    """Si el pie doblado bajaría la punta o el talón por debajo del tobillo
    plano, sube el tobillo lo justo para que la suela no roce."""
    R = Matrix.Rotation(math.radians(th), 3, 'X')
    bajo = min((R @ PUNTA).z, (R @ TALON).z)
    return Vector((0, 0, max(0.0, -0.45 - bajo)))


def pose_marcha(m, raiz, t):
    P = Pose()
    pos, yaw = raiz(t)
    P["raiz"] = (Q(z=math.degrees(yaw)), pos.copy())
    est = {}
    for ctrl in TOBILLO:
        loc, yaw_l, th, apoyo, vuelo, fase = estado_pie(m, raiz, ctrl, t)
        est[ctrl] = (apoyo, vuelo, fase)
        P[ctrl] = (Q(z=math.degrees(yaw_l)) @ Q(x=th), loc - TOBILLO[ctrl])
        # los dedos se quedan planos mientras el pie rueda sobre la punta
        P["dedos_%s.%s" % ("tra" if "pie" in ctrl else "del", ctrl[-1])] = (Q(x=-th * 0.8), None)
        if "mano" in ctrl:
            # la escápula resbala sobre las costillas siguiendo a la mano: sin
            # ella la pata delantera, casi recta, no llega a los extremos del paso
            adelanto = loc.y - TOBILLO[ctrl].y
            P.gira("escapula." + ctrl[-1], x=22.0 * adelanto / 0.9)
    c = m.c

    def carga(a, b):
        return est[a][0] + est[b][0]

    hL, hR = "ctrl_pie.L", "ctrl_pie.R"
    fL, fR = "ctrl_mano.L", "ctrl_mano.R"
    # bóveda (andar): el cuerpo sube sobre la pata que apoya; rebote (correr): baja
    sube_cad = m.bota * c["bote"] * (carga(hL, hR) - 1.0)
    sube_cruz = m.bota * c["bote"] * (carga(fL, fR) - 1.0)
    apoyos = [(est[k][0], TOBILLO[k].x) for k in TOBILLO]
    total = sum(a for a, _ in apoyos) or 1.0
    vaiven = c["vaiven"] * sum(a * x for a, x in apoyos) / total / 0.62
    ladeo_cad = c["cadera_ladeo"] * (est[hR][1] - est[hL][1])
    ladeo_cruz = c["cruz_ladeo"] * (est[fR][1] - est[fL][1])
    # la cadera adelanta el lado de la pata trasera que avanza
    guiño = 3.0 * (est[hL][1] - est[hR][1]) * (1 if m.bota > 0 else 0.5)
    P.mueve("cadera", (vaiven, 0, sube_cad - c["agacha"]))
    P.gira("cadera", y=ladeo_cad, z=guiño)
    # la columna lleva la cruz a su altura y deshace el ladeo de la cadera
    caida = math.degrees(math.atan2(sube_cruz - sube_cad, 2.4)) / 3.0
    arqueo = c["arqueo"] * math.sin(2 * math.pi * (t / m.T) + 0.4)
    for n in ("columna_1", "columna_2", "columna_3"):
        P.gira(n, x=caida + arqueo, y=(ladeo_cruz - ladeo_cad) / 3.0, z=-guiño / 3.0)
    # cabeceo: la cabeza baja un poco cuando cargan las manos, con retraso
    t_atras = t - 0.1 * m.T
    nod = sum(estado_pie(m, raiz, k, t_atras)[3] for k in (fL, fR)) - 1.0
    cab = c["cabeceo"] * nod
    P.gira("cuello_1", x=-caida * 1.5 - cab * 0.5, y=-ladeo_cruz * 0.6)
    P.gira("cuello_2", x=-caida * 1.2 - cab * 0.3)
    P.gira("cabeza", x=-caida * 0.5 + cab * 0.4 - arqueo * 1.5)
    # la cola acompaña el balanceo de la cadera (el muelle le da el látigo)
    P.gira("cola_1", x=4 - c["cola"] * 0.2, z=c["cola"] * math.sin(2 * math.pi * t / m.T))
    return P


# aires de marcha: secuencia lateral como los elefantes (TI, DI, TD, DD)
def marchas():
    paso = Marcha(T=45 / FPS, apoyo=0.68, alto=0.2, doblez=-55,
                  fases={"ctrl_pie.L": 0.0, "ctrl_mano.L": 0.75, "ctrl_pie.R": 0.5, "ctrl_mano.R": 0.25})
    ambla = Marcha(T=33 / FPS, apoyo=0.52, alto=0.3, doblez=-70,
                   fases={"ctrl_pie.L": 0.0, "ctrl_mano.L": 0.8, "ctrl_pie.R": 0.5, "ctrl_mano.R": 0.3},
                   cuerpo=dict(bote=0.06, vaiven=0.07, cadera_ladeo=4.0, cruz_ladeo=3.5, cabeceo=3.5, cola=12))
    # galope pesado transversal: las traseras casi juntas, luego las manos
    galope = Marcha(T=21 / FPS, apoyo=0.36, alto=0.45, doblez=-85, bota=-1,
                    fases={"ctrl_pie.L": 0.0, "ctrl_pie.R": 0.9, "ctrl_mano.L": 0.55, "ctrl_mano.R": 0.45},
                    cuerpo=dict(bote=0.09, vaiven=0.03, cadera_ladeo=3.0, cruz_ladeo=3.0, cabeceo=6.0,
                                cola=6, arqueo=4.0, agacha=0.08, avance=0.12))
    giro = Marcha(T=48 / FPS, apoyo=0.7, alto=0.16, doblez=-45,
                  fases={"ctrl_pie.L": 0.0, "ctrl_mano.L": 0.75, "ctrl_pie.R": 0.5, "ctrl_mano.R": 0.25},
                  cuerpo=dict(bote=0.02, vaiven=0.04, cabeceo=1.0, cola=10))
    return paso, ambla, galope, giro


# ------------------------------------------------------------
#  GRABAR: pose por fotograma -> valores locales -> muelles -> acción
# ------------------------------------------------------------

# (rigidez, amortiguación, desvío máximo en grados). Los de la cola van
# de duro a blando hacia la punta para que la onda viaje y dé el látigo.
MUELLES = {
    "joroba": (260, 16, 8), "panza": (170, 11, 10), "barba": (70, 7, 35),
    "oreja.L": (150, 9, 30), "oreja.R": (150, 9, 30),
    "cola_1": (160, 13, 25), "cola_2": (130, 11, 30), "cola_3": (105, 9, 35),
    "cola_4": (85, 8, 40), "cola_5": (70, 7, 45), "cola_6": (60, 6, 50),
}
for _p in ("del", "med", "tra"):
    for _l, _ in LADOS:
        MUELLES["faldon_%s.%s" % (_p, _l)] = (55, 6, 30)


class Toma:
    def __init__(self, rig, nombre, segundos, ciclo):
        self.rig, self.nombre, self.ciclo = rig, nombre, ciclo
        self.n = int(round(segundos * FPS))
        self.rot = {}   # hueso -> [Quaternion local] por fotograma
        self.loc = {}

    def grabar(self, pose_de, alcance=True, suelo=None):
        """suelo: la malla del cuerpo, para las acciones que lo tocan."""
        pbs = self.rig.pose.bones
        for f in range(self.n + 1):
            aplicar(self.rig, pose_de(f / FPS))
            if alcance:
                self.bajar_si_no_alcanza()
            if suelo is not None:
                self.apoyar_en_el_suelo(suelo)
            for pb in pbs:
                self.rot.setdefault(pb.name, []).append(pb.rotation_quaternion.copy())
                self.loc.setdefault(pb.name, []).append(pb.location.copy())
        return self

    def apoyar_en_el_suelo(self, cuerpo, aplasta=0.05):
        """Al echarse o caer, la piel no puede pasar del suelo más de lo que se
        aplasta la panza: si pasa, sube el hueso centro lo justo. Depende solo de
        la pose, así que la corrección es continua y no tiembla."""
        arm = [m for m in cuerpo.modifiers if m.type == 'ARMATURE']
        for m in arm:
            m.show_viewport = True
        for _ in range(3):
            dl = bpy.context.view_layer
            dl.update()
            ev = cuerpo.evaluated_get(bpy.context.evaluated_depsgraph_get())
            me = ev.to_mesh()
            mw = ev.matrix_world
            bajo = min((mw @ v.co).z for v in me.vertices)
            ev.to_mesh_clear()
            if bajo >= -aplasta - 0.002:
                break
            self.rig.pose.bones["centro"].location.z += (-aplasta - bajo)
        for m in arm:
            m.show_viewport = False

    def bajar_si_no_alcanza(self, holgura=0.965):
        """Si un tobillo queda más lejos de lo que la pata puede estirarse,
        baja la cadera (traseras) o inclina el lomo (delanteras) lo justo.
        Es continuo en el tiempo porque solo depende de dónde están los pies."""
        pbs, dl = self.rig.pose.bones, bpy.context.view_layer
        for _ in range(4):
            dl.update()
            peor = {"tra": 0.0, "del": 0.0}
            for lado, _s2 in LADOS:
                for tipo, a, b, ctrl in (("tra", "muslo", "tibia", "ctrl_pie"),
                                         ("del", "humero", "antebrazo", "ctrl_mano")):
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
                pbs["cadera"].location.z -= peor["tra"]
            if peor["del"] > 0:
                c1 = pbs["columna_1"]
                c1.rotation_quaternion = c1.rotation_quaternion @ Quaternion((1, 0, 0), -peor["del"] / 2.5)

    def _poner(self, f):
        for pb in self.rig.pose.bones:
            pb.rotation_quaternion = self.rot[pb.name][f]
            pb.location = self.loc[pb.name][f]

    def muelles(self, vueltas=3):
        """Simula lo secundario sobre lo ya grabado. En un ciclo da varias
        vueltas seguidas y se queda con la última (así enlaza); en una toma
        suelta arranca en reposo con medio segundo de margen."""
        rig, dl = self.rig, bpy.context.view_layer
        pbs = rig.pose.bones
        sim = [n for n in MUELLES if n in pbs]
        nivel = {}
        for n in sim:
            k, p = 0, pbs[n].parent
            while p is not None:
                if p.name in MUELLES:
                    k += 1
                p = p.parent
            nivel[n] = k
        niveles = sorted(set(nivel.values()))
        estado = {}
        dt = 1.0 / FPS
        sub = 4
        orden = list(range(self.n)) * vueltas if self.ciclo else [0] * 15 + list(range(self.n + 1))
        salida = {n: [None] * (self.n + 1) for n in sim}
        for paso, f in enumerate(orden):
            self._poner(f)
            dl.update()
            for nv in niveles:
                for n in (x for x in sim if nivel[x] == nv):
                    pb = pbs[n]
                    cab = pb.head.copy()
                    largo = pb.length
                    dir0 = (pb.tail - cab).normalized()
                    meta = cab + dir0 * largo
                    if n not in estado:
                        estado[n] = [meta.copy(), Vector()]
                    p, v = estado[n]
                    k, c, maximo = MUELLES[n]
                    for _ in range(sub):
                        a = (meta - p) * k - v * c
                        v = v + a * (dt / sub)
                        p = p + v * (dt / sub)
                    d = (p - cab).normalized()
                    ang = dir0.angle(d, 0.0)
                    lim = math.radians(maximo)
                    if ang > lim:
                        eje = dir0.cross(d).normalized()
                        d = Matrix.Rotation(lim, 3, eje) @ dir0
                    p = cab + d * largo
                    estado[n] = [p, v]
                    delta = dir0.rotation_difference(d)
                    qm = pb.matrix.to_quaternion()
                    q = self.rot[n][f] @ (qm.inverted() @ delta @ qm)
                    pb.rotation_quaternion = q
                    salida[n][f] = q
                dl.update()
        for n in sim:
            for f in range(self.n + 1):
                if salida[n][f] is not None:
                    self.rot[n][f] = salida[n][f]
            if self.ciclo:
                self.rot[n][self.n] = self.rot[n][0].copy()
        return self

    def accion(self):
        rig = self.rig
        act = bpy.data.actions.get(self.nombre)
        if act:
            bpy.data.actions.remove(act)
        act = bpy.data.actions.new(self.nombre)
        act.use_fake_user = True
        rig.animation_data_create()
        rig.animation_data.action = act
        for pb in rig.pose.bones:
            grupo = pb.name
            for camino, serie, ancho in (("rotation_quaternion", self.rot[pb.name], 4),
                                          ("location", self.loc[pb.name], 3)):
                # canales quietos: un solo punto (Godot no necesita 60 claves iguales)
                quieto = all((serie[i] - serie[0]).length < 1e-5 if ancho == 3 else
                             serie[i].rotation_difference(serie[0]).angle < 1e-5 for i in range(len(serie)))
                for i in range(ancho):
                    fc = act.fcurve_ensure_for_datablock(rig, 'pose.bones["%s"].%s' % (pb.name, camino),
                                                         index=i, group_name=grupo)
                    marcos = [0] if quieto else range(self.n + 1)
                    fc.keyframe_points.add(len(marcos))
                    datos = []
                    for f in marcos:
                        datos += [f, serie[f][i]]
                    fc.keyframe_points.foreach_set("co", datos)
                    for kp in fc.keyframe_points:
                        kp.interpolation = 'LINEAR'
                    fc.update()
        act.frame_range = (0, self.n)
        act["ciclo"] = 1 if self.ciclo else 0
        return act


def arbitro(rig, act):
    """Recorre la acción y mide: cuánto le falta a cada pata para llegar a su
    control (si la IK no alcanza, el pie patina) y si algo de la suela se mete
    en el suelo."""
    rig.animation_data.action = act
    sc = bpy.context.scene
    pbs = rig.pose.bones
    peor_alcance, peor_suelo = 0.0, 0.0
    f0, f1 = (int(x) for x in act.frame_range)
    for f in range(f0, f1 + 1):
        sc.frame_set(f)
        for ctrl, pie in (("ctrl_mano.L", "mano.L"), ("ctrl_mano.R", "mano.R"),
                          ("ctrl_pie.L", "pie.L"), ("ctrl_pie.R", "pie.R")):
            falta = (pbs[pie].head - pbs[ctrl].head).length
            peor_alcance = max(peor_alcance, falta)
            peor_suelo = min(peor_suelo, pbs[pie].tail.z - 0.1)
    return peor_alcance, peor_suelo
