# ============================================================
#  RIG DEL CAVADOR DE DUNAS
#
#  Un hueso por segmento del tronco. La columna nace en el segmento 6
#  (el centro de masas): de ahí una cadena va hacia la cabeza y otra
#  hacia la cola, como en un rig de serpiente. Así alzar la cabeza o
#  menear la cola no arrastra el resto.
#
#   raiz -> centro -> seg_06 -> seg_05 ... seg_00 -> cabeza -> mandibula,
#                                                   ojos, párpados, snorkels
#                    seg_06 -> seg_07 ... seg_16 -> cola_1 -> cola_2 -> timon
#   aletas: seg_01, seg_03 y seg_05, un hueso por lado
#
#  Sin controles: las animaciones (fase 3) colocarán cada segmento por
#  un camino, segmento a segmento, sin IK.
#
#  Ejes: todos los huesos del eje llevan la Z local arriba, así que
#  doblar arriba/abajo es girar en X (positivo = la punta sube, en las
#  dos cadenas). El giro lateral cambia de signo según la cadena:
#  `doblar()` lo resuelve.
# ============================================================

import bpy, math
import numpy as np
from mathutils import Vector, Matrix

import cavador as C

LADOS = (("L", -1), ("R", 1))   # mira a +Y: su izquierda es -X
HUB = 6
N_SEG = len(C.SEG) - 1


def _j(s):
    return Vector((0, C.y_de(s), C.z_eje(s)))


def tramos():
    """Huesos del eje en orden de delante a atrás: (nombre, s0, s1)."""
    T = [("cabeza", 0.0, float(C.SEG[0]))]
    T += [("seg_%02d" % k, float(C.SEG[k]), float(C.SEG[k + 1])) for k in range(N_SEG)]
    T += [("cola_1", float(C.SEG[-1]), 0.965), ("cola_2", 0.965, 1.0)]
    return T


def _huesos():
    H = []

    def h(n, a, b, padre=None, con=False):
        H.append((n, Vector(a), Vector(b), padre, con))

    h("raiz", (0, 0, 0), (0, 0.6, 0))
    h("centro", (0, 0, 0.01), (0, 0.5, 0.01), "raiz")
    S = C.SEG
    # cadena hacia la cabeza: cada hueso apunta hacia delante
    for k in range(HUB, -1, -1):
        padre = "centro" if k == HUB else "seg_%02d" % (k + 1)
        h("seg_%02d" % k, _j(S[k + 1]), _j(S[k]), padre, k != HUB)
    h("cabeza", _j(S[0]), (0, 3.72, 0.3), "seg_00", True)
    h("mandibula", (0, 3.15, 0.14), (0, 3.52, 0.08), "cabeza")
    # cadena hacia la cola: apunta hacia atrás
    for k in range(HUB + 1, N_SEG):
        h("seg_%02d" % k, _j(S[k]), _j(S[k + 1]), "seg_%02d" % (k - 1), k != HUB + 1)
    h("cola_1", _j(S[-1]), _j(0.965), "seg_%02d" % (N_SEG - 1), True)
    h("cola_2", _j(0.965), _j(1.0), "cola_1", True)
    zt = C.z_eje(0.95)
    h("timon", (0, -3.12, zt + 0.02), (0, -3.42, zt + 0.32), "cola_2")
    for lado, s in LADOS:
        h("ojo." + lado, (0.425 * s, 3.18, 0.5), (0.425 * s, 3.26, 0.5), "cabeza")
        h("parpado_sup." + lado, (0.425 * s, 3.18, 0.5), (0.425 * s, 3.26, 0.5), "cabeza")
        h("parpado_inf." + lado, (0.425 * s, 3.18, 0.5), (0.425 * s, 3.26, 0.5), "cabeza")
        h("snorkel." + lado, C.SNORKEL_A(s), C.SNORKEL_B(s), "cabeza")
        for k in C.SEG_ALETAS:
            b = aleta_base(k, s)
            h("aleta_%d.%s" % (k, lado), b, b + Vector((0.42 * s, -0.2, -0.1)), "seg_%02d" % k)
    return H


def aleta_base(k, s):
    sm = 0.5 * (C.SEG[k] + C.SEG[k + 1])
    r = C.radio(sm)
    return Vector((C.ANCHO * r * 0.88 * s, C.y_de(sm), C.z_eje(sm) - 0.32 * r))


def crear_armadura(nombre="cavador_rig"):
    arm = bpy.data.armatures.new(nombre)
    ob = bpy.data.objects.new(nombre, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    with bpy.context.temp_override(active_object=ob, object=ob, selected_objects=[ob]):
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm.edit_bones
        for n, a, b, padre, con in _huesos():
            e = eb.new(n)
            e.head, e.tail = a, b
            e.align_roll(Vector((0, 0, 1)))
            e.use_deform = n not in ("raiz", "centro")
            if padre:
                e.parent = eb[padre]
                e.use_connect = con
        bpy.ops.object.mode_set(mode='OBJECT')
    arm.display_type = 'STICK'
    ob.show_in_front = True
    return ob


# ------------------------------------------------------------
#  PESOS: a lo largo del eje, sin pesado automático (un tubo se
#  pesa mejor con su coordenada s que con el calor de Blender)
# ------------------------------------------------------------

def pesos_eje(s, mezcla=0.32):
    """Para cada s, pesos (n, huesos del eje). Cada tramo es rígido en su
    centro y se funde con el vecino solo cerca de la junta."""
    T = tramos()
    a = np.array([t[1] for t in T]); b = np.array([t[2] for t in T])
    s = np.clip(np.asarray(s, np.float64), 0, 1)
    W = np.zeros((len(s), len(T)))
    i = np.clip(np.searchsorted(b, s), 0, len(T) - 1)
    W[np.arange(len(s)), i] = 1.0
    for j in range(len(T) - 1):           # junta entre j (delante) y j+1
        hw = mezcla * min(b[j] - a[j], b[j + 1] - a[j + 1])
        d = (s - b[j]) / hw
        cerca = np.abs(d) < 1
        t = np.clip((d + 1) / 2, 0, 1)
        t = t * t * (3 - 2 * t)
        W[cerca] = 0
        W[cerca, j] = 1 - t[cerca]
        W[cerca, j + 1] = t[cerca]
    return W, [t[0] for t in T]


def _escribir(ob, W, nombres):
    ob.vertex_groups.clear()
    for gi, n in enumerate(nombres):
        col = W[:, gi]
        idx = np.flatnonzero(col > 1e-4)
        if not len(idx):
            continue
        g = ob.vertex_groups.new(name=n)
        # agrupar por valor ahorra miles de llamadas en los tramos rígidos
        vals = np.round(col[idx], 4)
        for v in np.unique(vals):
            g.add(idx[vals == v].tolist(), float(v), 'REPLACE')


def _limitar(W, maximo=4):
    if W.shape[1] > maximo:
        corte = -np.sort(-W, axis=1)[:, maximo - 1:maximo]
        W = np.where(W >= corte, W, 0)
    W = np.where(W < 0.01, 0, W)
    return W / np.maximum(W.sum(1, keepdims=True), 1e-6)


def _enganchar(ob, rig):
    ob.parent = rig
    m = ob.modifiers.new("rig", 'ARMATURE')
    m.object = rig


def pesar_cuerpo(cuerpo, rig):
    P = C._co(cuerpo)
    W, nombres = pesos_eje(C.s_de(P[:, 1]))
    _escribir(cuerpo, _limitar(W), nombres)
    _enganchar(cuerpo, rig)


def rigido(ob, rig, hueso):
    ob.vertex_groups.clear()
    ob.vertex_groups.new(name=hueso).add(list(range(len(ob.data.vertices))), 1.0, 'REPLACE')
    _enganchar(ob, rig)


def pesar_peines(ob, rig):
    """Cada lámina toma entera los pesos de la piel en su raíz: rígida
    sobre la piel, así no se estira."""
    P = C._co(ob).reshape(-1, 8, 3)
    s = C.s_de(P[:, :4, 1].mean(1))
    W, nombres = pesos_eje(s)
    _escribir(ob, np.repeat(W, 8, axis=0), nombres)
    _enganchar(ob, rig)


def pesar_aletas(ob, rig):
    P = C._co(ob)
    T = tramos()
    nombres = [t[0] for t in T]
    extra = ["aleta_%d.%s" % (k, l) for k in C.SEG_ALETAS for l, _ in LADOS]
    W = np.zeros((len(P), len(nombres) + len(extra)))
    bases = [(k, l, s, aleta_base(k, s)) for k in C.SEG_ALETAS for l, s in LADOS]
    d = np.stack([np.hypot(P[:, 1] - b.y, (P[:, 0] - b.x) * 0.3) + 10 * (np.sign(P[:, 0]) != s)
                  for k, l, s, b in bases], 1)
    cual = d.argmin(1)
    for i, (k, l, s, b) in enumerate(bases):
        sel = cual == i
        fuera = C._suave(-0.03, 0.1, (np.abs(P[sel, 0]) - abs(b.x)))
        W[sel, len(nombres) + i] = fuera
        W[sel, nombres.index("seg_%02d" % k)] = 1 - fuera
    _escribir(ob, _limitar(W), nombres + extra)
    _enganchar(ob, rig)


def pesar_snorkels(ob, rig):
    P = C._co(ob)
    w = C._suave(0.83, 0.9, P[:, 2])
    izq = P[:, 0] < 0
    W = np.stack([1 - w, w * izq, w * ~izq], 1)
    _escribir(ob, W, ["cabeza", "snorkel.L", "snorkel.R"])
    _enganchar(ob, rig)


def pesar_timon(ob, rig):
    P = C._co(ob)
    w = C._suave(-3.05, -3.2, P[:, 1])
    _escribir(ob, np.stack([1 - w, w], 1), ["cola_2", "timon"])
    _enganchar(ob, rig)


def parpados(rig, material):
    """Casquetes algo mayores que el ojo. El ojo mira de lado: giran en Y."""
    import bmesh
    obs = []
    for lado, s in LADOS:
        centro = Vector((0.425 * s, 3.18, 0.5))
        for cual, abierto in (("sup", -55 * s), ("inf", 70 * s)):
            me = bpy.data.meshes.new("parpado_%s.%s" % (cual, lado))
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=10, radius=0.042)
            quitar = [v for v in bm.verts if (v.co.z < -1e-4 if cual == "sup" else v.co.z > 1e-4)]
            bmesh.ops.delete(bm, geom=quitar, context='VERTS')
            bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.radians(abierto), 4, 'Y'), verts=bm.verts)
            bmesh.ops.translate(bm, vec=centro, verts=bm.verts)
            bm.to_mesh(me)
            bm.free()
            for p in me.polygons:
                p.use_smooth = True
            me.materials.append(material)
            ob = bpy.data.objects.new("cavador_" + me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            # todo lo que usa el material de piel necesita su color "Col"
            C._colorear(ob, "Col", np.tile(np.array(C.COLOR_FLANCO) * 1.3, (len(me.vertices), 1)))
            rigido(ob, rig, "parpado_%s.%s" % (cual, lado))
            obs.append(ob)
    return obs


def montar(obs, rig):
    """obs: diccionario nombre -> objeto que devuelve cavador.main()."""
    for n, ob in obs.items():
        if n == "cavador_cuerpo":
            pesar_cuerpo(ob, rig)
        elif n.startswith("cavador_placa_"):
            rigido(ob, rig, "seg_" + n[-2:])
        elif n in ("cavador_pala", "cavador_boca", "cavador_flecos"):
            rigido(ob, rig, "cabeza")
        elif n.startswith("cavador_ojo_"):
            rigido(ob, rig, "ojo." + n[-1])
        elif n == "cavador_snorkels":
            pesar_snorkels(ob, rig)
        elif n == "cavador_aletas":
            pesar_aletas(ob, rig)
        elif n == "cavador_peines":
            pesar_peines(ob, rig)
        elif n == "cavador_mandibula":
            P = C._co(ob)
            m = C._suave(3.1, 3.24, P[:, 1])
            _escribir(ob, np.stack([1 - m, m], 1), ["cabeza", "mandibula"])
            _enganchar(ob, rig)
        elif n == "cavador_timon":
            pesar_timon(ob, rig)
    return parpados(rig, obs["cavador_cuerpo"].data.materials[0])


# ------------------------------------------------------------
#  BANCO DE POSES
# ------------------------------------------------------------

def _rot(p, x=0.0, y=0.0, z=0.0):
    p.rotation_mode = 'XYZ'
    p.rotation_euler = (math.radians(x), math.radians(y), math.radians(z))


def doblar(rig, nombre, arriba=0.0, izquierda=0.0, giro=0.0):
    """Arriba: la punta del hueso sube. Izquierda: la punta va hacia la
    izquierda del bicho (-X) en las dos cadenas. Giro: sobre el eje del hueso."""
    p = rig.pose.bones[nombre]
    hacia_atras = p.bone.vector.y < 0
    _rot(p, x=arriba, y=giro, z=-izquierda if hacia_atras else izquierda)


def delante(k0=0, k1=HUB):
    return ["seg_%02d" % k for k in range(k1, k0 - 1, -1)]


def detras(k0=HUB + 1):
    return ["seg_%02d" % k for k in range(k0, N_SEG)] + ["cola_1", "cola_2"]


def parpadeo(pb, lado, s, cierre):
    _rot(pb["parpado_sup." + lado], y=75 * s * cierre)
    _rot(pb["parpado_inf." + lado], y=-50 * s * cierre)


def aletas_a(rig, adelante, abajo=0.0):
    """Remada: adelante>0 lleva la pala hacia la cabeza; abajo>0 la baja."""
    for k in C.SEG_ALETAS:
        for lado, s in LADOS:
            # el hueso apunta hacia fuera: Z local arriba, X local = Y×Z
            _rot(rig.pose.bones["aleta_%d.%s" % (k, lado)], x=-abajo, z=adelante * s)


def descanso(rig):
    for p in rig.pose.bones:
        p.location = (0, 0, 0)
        p.rotation_mode = 'XYZ'
        p.rotation_euler = (0, 0, 0)
        p.scale = (1, 1, 1)


def poses():
    def nadar_s(r):
        # onda lateral de una longitud y media a lo largo del cuerpo
        for i, n in enumerate(delante()[::-1] + detras()):
            doblar(r, n, izquierda=13 * math.sin(i / 20 * math.tau * 1.4))
        aletas_a(r, -30)

    def enroscado(r):
        # curva cerrada: comprueba que las tejas no se abren por fuera
        # ni se cruzan por dentro
        for n in delante() + detras():
            doblar(r, n, izquierda=12)
        doblar(r, "cabeza", izquierda=12)

    def alzado(r):
        # saca la parte de delante en arco y mira abajo (como al salir)
        for n, a in zip(delante(0, HUB), (15, 18, 20, 15, 5, -15, -25)):
            doblar(r, n, arriba=a)
        doblar(r, "cabeza", arriba=-40)
        for lado, s in LADOS:
            _rot(r.pose.bones["snorkel." + lado], x=-20)
        aletas_a(r, 25, abajo=20)

    def lomo_arqueado(r):
        # el lomo hacia arriba: las placas de arriba se abren
        for n in delante():
            doblar(r, n, arriba=-6)
        for n in detras():
            doblar(r, n, arriba=-6)
        doblar(r, "cabeza", arriba=-8)

    def panza_arriba(r):
        # se retuerce sobre su eje (al revolcarse en la arena)
        for n in delante():
            doblar(r, n, giro=12)
        for n in detras():
            doblar(r, n, giro=-12)

    def zambullida(r):
        # morro abajo, snorkels plegados, aletas pegadas: se mete en la arena
        for n, a in zip(delante(0, HUB), (-4, -6, -8, -9, -9, -8, -6)):
            doblar(r, n, arriba=a)
        doblar(r, "cabeza", arriba=-10)
        for lado, s in LADOS:
            _rot(r.pose.bones["snorkel." + lado], x=-38)
        aletas_a(r, -40, abajo=-10)

    def cara(r):
        pb = r.pose.bones
        doblar(r, "cabeza", arriba=8)
        _rot(pb["mandibula"], x=-22)
        for lado, s in LADOS:
            parpadeo(pb, lado, s, 1.0)
            _rot(pb["snorkel." + lado], x=15, z=10 * s)

    def coletazo(r):
        for i, n in enumerate(detras()):
            doblar(r, n, izquierda=4 + i * 2.0)
        _rot(r.pose.bones["timon"], y=-25)

    return [("cara", cara), ("nadar_s", nadar_s), ("enroscado", enroscado), ("alzado", alzado),
            ("lomo_arqueado", lomo_arqueado), ("panza_arriba", panza_arriba),
            ("zambullida", zambullida), ("coletazo", coletazo)]


VISTAS = {
    "cara": ((1.3, 5.0, 0.3), (0.0, 3.3, 0.2)),
    "nadar_s": ((0.01, 0.0, 17.0), (0.0, 0.0, 0.0)),
    "enroscado": ((0.01, -0.5, 15.0), (-1.0, -0.5, 0.0)),
    "alzado": ((9.5, 5.0, 2.2), (0.0, 1.2, 1.2)),
    "lomo_arqueado": ((10.5, 1.0, 2.2), (0.0, 0.0, 0.6)),
    "panza_arriba": ((6.0, 7.5, 3.5), (0.0, 0.0, 0.5)),
    "zambullida": ((8.5, 6.0, 2.0), (0.0, 1.0, 0.3)),
    "coletazo": ((-5.5, -8.0, 4.5), (0.0, -1.5, 0.3)),
}
