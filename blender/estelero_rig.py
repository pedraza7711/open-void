# ============================================================
#  RIG DEL ESTELERO
#
#  Huesos de deformación (los que llegan a Godot):
#   - raiz (root motion) -> centro (alabeo y cabeceo dentro de la
#     animación) -> torso; cuello de tres, cabeza, mandíbula, ojos y
#     párpados; obispillo, cola y cola_ext (abre el abanico).
#   - alas: humero, antebrazo, mano y punta por el borde de ataque, más
#     "abanico", que separa las primarias de dentro (dedos al frenar) y
#     las mete bajo las secundarias al plegar.
#   - patas recogidas: tarso y dedos.
#   - de muelle (los mueve el juego o la simulación): cintas de la nuca
#     (3 por lado) y raquetas de la cola (4).
#
#  Ejes: X local lateral en todo. En las alas (horizontales hacia fuera):
#   rotar en X sube el ala (los dos lados igual), en Z la barre (adelante
#   = +Z*s, con s=+1 a la derecha) y en Y la tuerce (morro arriba = +Y*s).
# ============================================================

import bpy, math, json
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

from yermon_rig import (suavizar_pesos, limitar_pesos, _grupo, _pesos_de, _escribir_pesos,
                        rigido, _baricentricas, _rot, descanso, _ctx)

# mira a +Y: su izquierda es -X
LADOS = (("L", -1), ("R", 1))

OJO = Vector((0.066, 0.735, 0.185))
CINTA = [(0.018 + 0.004 * k, 0.66 - 0.075 * k, 0.235 + 0.07 * math.sin(k / 6 * 1.4)) for k in range(7)]
RAQUETA_0 = Vector((0.0, -0.38, 0.016))
RAQUETA_D = Vector((0.02, -1, 0)).normalized()


def _huesos(ala):
    """ala: dict con los puntos del borde de ataque derecho (hombro, codo,
    muñeca, mitad de la mano, punta) y la dirección de la primaria de dentro."""
    H = []

    def h(n, a, b, padre=None, con=False, deforma=True, giro="h"):
        H.append((n, Vector(a), Vector(b), padre, con, deforma, giro))

    h("raiz", (0, 0, 0), (0, 0.3, 0))
    h("centro", (0, 0, 0.001), (0, 0.25, 0.001), "raiz")
    h("torso", (0, -0.2, 0.0), (0, 0.28, 0.05), "centro")
    h("cuello_1", (0, 0.28, 0.05), (0, 0.4, 0.08), "torso", True)
    h("cuello_2", (0, 0.4, 0.08), (0, 0.52, 0.115), "cuello_1", True)
    h("cuello_3", (0, 0.52, 0.115), (0, 0.63, 0.15), "cuello_2", True)
    h("cabeza", (0, 0.63, 0.15), (0, 0.8, 0.165), "cuello_3", True)
    h("mandibula", (0, 0.77, 0.135), (0, 1.24, 0.04), "cabeza")
    h("obispillo", (0, -0.2, 0.0), (0, -0.38, 0.01), "torso")
    h("cola", (0, -0.38, 0.01), (0, -0.7, 0.01), "obispillo", True)
    r = [RAQUETA_0 + RAQUETA_D * 0.9 * k / 4 for k in range(5)]
    for k in range(4):
        h("raqueta_%d" % (k + 1), r[k], r[k + 1], "cola" if k == 0 else "raqueta_%d" % k, k > 0)
    for lado, s in LADOS:
        M = lambda p: Vector((p[0] * s, p[1], p[2]))
        h("ojo." + lado, M(OJO), M(OJO + Vector((0, 0.04, 0))), "cabeza")
        h("parpado_sup." + lado, M(OJO), M(OJO + Vector((0, 0.04, 0))), "cabeza")
        h("parpado_inf." + lado, M(OJO), M(OJO + Vector((0, 0.04, 0))), "cabeza")
        for k in range(3):
            h("cinta_%d.%s" % (k + 1, lado), M(CINTA[2 * k]), M(CINTA[2 * k + 2]), "cabeza" if k == 0 else
              "cinta_%d.%s" % (k, lado), k > 0)
        ang = math.radians(39)
        h("cola_ext." + lado, M((0.02, -0.36, 0.0)), M((0.02 + 0.32 * math.sin(ang), -0.36 - 0.32 * math.cos(ang), 0.0)),
          "obispillo")
        hom, codo, mun, med, pun = (M(p) for p in ala["borde"])
        h("humero." + lado, hom, codo, "torso")
        h("antebrazo." + lado, codo, mun, "humero." + lado, True)
        h("mano." + lado, mun, med, "antebrazo." + lado, True)
        h("punta." + lado, med, pun, "mano." + lado, True)
        h("abanico." + lado, mun, mun + M(ala["dir_abanico"]) * 0.42, "mano." + lado)
        h("tarso." + lado, M((0.06, -0.26, -0.1)), M((0.06, -0.72, -0.09)), "torso")
        h("dedos." + lado, M((0.06, -0.72, -0.09)), M((0.06, -0.84, -0.12)), "tarso." + lado, True)
    return H


# solo estos se reparten la piel del cuerpo en el pesado automático
CON_PIEL = ("torso", "cuello_1", "cuello_2", "cuello_3", "cabeza", "obispillo", "cola")


def crear_armadura(ala, nombre="estelero_rig"):
    arm = bpy.data.armatures.new(nombre)
    ob = bpy.data.objects.new(nombre, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    with bpy.context.temp_override(active_object=ob, object=ob, selected_objects=[ob]):
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm.edit_bones
        for n, a, b, padre, con, deforma, giro in _huesos(ala):
            e = eb.new(n)
            e.head, e.tail = a, b
            e.align_roll(Vector((0, 0, 1)) if giro == "h" else Vector((0, 1, 0)))
            e.use_deform = deforma
            if padre:
                e.parent = eb[padre]
                e.use_connect = con
        bpy.ops.object.mode_set(mode='OBJECT')
    arm.display_type = 'STICK'
    ob.show_in_front = True
    return ob


# ------------------------------------------------------------
#  PESOS
# ------------------------------------------------------------

def _poner_rig(ob, rig):
    ob.parent = rig
    m = ob.modifiers.new("rig", 'ARMATURE')
    m.object = rig


def pesar_cuerpo(cuerpo, rig):
    arm = rig.data
    apagados = [b for b in arm.bones if b.use_deform and b.name not in CON_PIEL]
    for b in apagados:
        b.use_deform = False
    with _ctx([cuerpo, rig], rig):
        r = bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    for b in apagados:
        b.use_deform = True
    print("pesos automáticos:", r, len(cuerpo.vertex_groups), "grupos")
    suavizar_pesos(cuerpo, pasadas=3)
    # el hombro acompaña un poco al húmero (más se rasgaría al batir)
    W, nombres = _pesos_de(cuerpo)
    P = np.array([v.co for v in cuerpo.data.vertices], np.float32)
    for lado, s in LADOS:
        hom = np.array((0.12 * s, 0.1, 0.05), np.float32)
        d = np.linalg.norm(P - hom, axis=1)
        w = 0.45 * np.clip(1 - d / 0.13, 0, 1) ** 1.5 * (P[:, 0] * s > 0)
        W *= (1 - w)[:, None]
        nombres.append("humero." + lado)
        W = np.column_stack([W, w])
    _escribir_pesos(cuerpo, W, nombres)
    limitar_pesos(cuerpo)


def _tramo_ala(s, s_codo, s_m, s_h):
    """Pesos (humero, antebrazo, mano, punta, torso) a lo largo del ala."""
    def paso(a, x, ancho=0.035):
        t = np.clip((x - (a - ancho)) / (2 * ancho), 0, 1)
        return t * t * (3 - 2 * t)
    s = np.asarray(s, np.float32)
    c1, c2, c3 = paso(s_codo, s), paso(s_m, s), paso(s_h, s)
    hum = 1 - c1
    ante = c1 * (1 - c2)
    mano = c2 * (1 - c3)
    pun = c3
    # la raíz del ala (y sus secundarias de dentro) se queda en parte con el cuerpo:
    # si siguieran del todo al húmero, al plegar se cruzarían sobre el lomo
    torso = np.clip(1 - s / 0.14, 0, 1) * 0.65
    W = np.stack([hum * (1 - torso), ante, mano, pun, torso], -1)
    return W / W.sum(-1, keepdims=True)


def _s_de(P, borde_pts, borde_s):
    """Fracción de envergadura del punto del borde más cercano (por |x|)."""
    Q = np.column_stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]])
    B = np.array(borde_pts, np.float32)
    d = ((Q[:, None, :] - B[None, :, :]) ** 2).sum(-1)
    return np.asarray(borde_s, np.float32)[np.argmin(d, axis=1)]


def _nombres_ala(lado):
    return ["humero." + lado, "antebrazo." + lado, "mano." + lado, "punta." + lado, "torso"]


def pesar_alas(alas, rig, ala):
    P = np.array([v.co for v in alas.data.vertices], np.float32)
    s = _s_de(P, ala["pts"], ala["s"])
    Wt = _tramo_ala(s, ala["s_codo"], ala["s_m"], ala["s_h"])
    nombres = _nombres_ala("L")[:4] + _nombres_ala("R")[:4] + ["torso"]
    W = np.zeros((len(P), 9), np.float32)
    der = P[:, 0] > 0
    W[~der, 0:4] = Wt[~der, 0:4]
    W[der, 4:8] = Wt[der, 0:4]
    W[:, 8] = Wt[:, 4]
    _escribir_pesos(alas, W, nombres)
    _poner_rig(alas, rig)
    limitar_pesos(alas)


def pesar_tarjetas(ob, rig, ala, cuerpo):
    """Cada pluma es rígida (no se estira): todos sus vértices llevan los
    mismos pesos, salvo las cintas y raquetas, que se reparten por su cadena."""
    reg = json.loads(ob["plumas"])
    V = np.array([v.co for v in ob.data.vertices], np.float32)
    nombres = []
    col = {}

    def idx(n):
        if n not in col:
            col[n] = len(nombres); nombres.append(n)
        return col[n]
    W = np.zeros((len(V), 64), np.float32)
    bvh = W_piel = None
    if any(r[2]["t"] == "cuerpo" for r in reg):
        me = cuerpo.data
        me.calc_loop_triangles()
        VC = [v.co.copy() for v in me.vertices]
        T = [tuple(t.vertices) for t in me.loop_triangles]
        bvh = BVHTree.FromPolygons(VC, T)
        W_piel, n_piel = _pesos_de(cuerpo)
    for base, cnt, tag in reg:
        t = tag["t"]
        lado = tag.get("lado", "R")
        filas = slice(base, base + cnt)
        raiz = Vector(((V[base] + V[base + 1]) * 0.5).tolist())
        if t == "cuerpo":
            loc, _, tri, _ = bvh.find_nearest(raiz)
            a, b, c = (VC[j] for j in T[tri])
            bary = _baricentricas(loc, a, b, c)
            w = sum(W_piel[T[tri][j]] * bary[j] for j in range(3))
            for gi in np.flatnonzero(w > 0.01):
                W[filas, idx(n_piel[gi])] = w[gi]
        elif t in ("sec", "prim", "ter"):
            sv = float(_s_de(np.array([raiz[:]], np.float32), ala["pts"], ala["s"])[0])
            wt = _tramo_ala(sv, ala["s_codo"], ala["s_m"], ala["s_h"])
            if t == "ter":
                wt = np.array([0.5, 0, 0, 0, 0.5], np.float32)
            nom = _nombres_ala(lado)
            if t == "prim":
                # las de dentro van con el abanico; las de fuera, con mano y punta
                f = tag["f"]
                ab = max(0.0, 1 - f / 0.6)
                wt = wt * (1 - ab)
                W[filas, idx("abanico." + lado)] = ab
            for j in range(5):
                if wt[j] > 0.01:
                    W[filas, idx(nom[j])] += wt[j]
        elif t == "cola":
            f = tag["k"] / 5
            W[filas, idx("cola")] = 1 - f
            W[filas, idx("cola_ext." + lado)] = f
        elif t in ("raq", "cinta"):
            cadena = (["raqueta_%d" % (k + 1) for k in range(4)] if t == "raq" else
                      ["cinta_%d.%s" % (k + 1, lado) for k in range(3)])
            pts = cnt // 2
            for k in range(pts):
                u = k / (pts - 1) * len(cadena)        # posición a lo largo de la cadena
                i = min(int(u), len(cadena) - 1)
                fr = u - i
                # mitad del tramo: todo de su hueso; cerca de la unión se funde
                j = i + 1 if fr > 0.5 and i + 1 < len(cadena) else (i - 1 if fr < 0.5 and i > 0 else i)
                mezcla = 0.5 - abs(fr - 0.5) if j != i else 0.0
                fl = slice(base + 2 * k, base + 2 * k + 2)
                W[fl, idx(cadena[i])] = 1 - mezcla
                if j != i:
                    W[fl, idx(cadena[j])] = mezcla
    W = W[:, :len(nombres)]
    _escribir_pesos(ob, W, nombres)
    _poner_rig(ob, rig)
    limitar_pesos(ob)


def pesar_patas(patas, rig):
    P = np.array([v.co for v in patas.data.vertices], np.float32)
    nombres = ["tarso.L", "dedos.L", "tarso.R", "dedos.R", "torso"]
    W = np.zeros((len(P), 5), np.float32)
    dedo = np.clip((-0.7 - P[:, 1]) / 0.04, 0, 1)
    arriba = np.clip((P[:, 1] + 0.3) / 0.06, 0, 1)
    der = P[:, 0] > 0
    for col0, m in ((0, ~der), (2, der)):
        W[m, col0] = (1 - dedo[m]) * (1 - arriba[m])
        W[m, col0 + 1] = dedo[m]
    W[:, 4] = arriba
    _escribir_pesos(patas, W, nombres)
    _poner_rig(patas, rig)
    limitar_pesos(patas)


# ------------------------------------------------------------
#  PÁRPADOS: casquetes que giran sobre el eje delante-atrás (el ojo mira de lado)
# ------------------------------------------------------------

def parpados(rig, material, color):
    import bmesh
    obs = []
    for lado, s in LADOS:
        centro = Vector((OJO.x * s, OJO.y, OJO.z))
        for cual, abierto in (("sup", -60 * s), ("inf", 70 * s)):
            me = bpy.data.meshes.new("parpado_%s.%s" % (cual, lado))
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=0.0215)
            quitar = [v for v in bm.verts if (v.co.z < -1e-4 if cual == "sup" else v.co.z > 1e-4)]
            bmesh.ops.delete(bm, geom=quitar, context='VERTS')
            bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.radians(abierto), 4, 'Y'), verts=bm.verts)
            bmesh.ops.translate(bm, vec=centro, verts=bm.verts)
            bm.to_mesh(me)
            bm.free()
            for p in me.polygons:
                p.use_smooth = True
            me.materials.append(material)
            col = me.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
            for d in col.data:
                d.color = (*color, 1.0)
            ob = bpy.data.objects.new("estelero_" + me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            rigido(ob, rig, "parpado_%s.%s" % (cual, lado))
            obs.append(ob)
    return obs


def parpadeo(pb, lado, s, cierre):
    """0 abierto, 1 cerrado."""
    _rot(pb["parpado_sup." + lado], y=78 * s * cierre)
    _rot(pb["parpado_inf." + lado], y=-52 * s * cierre)


# ------------------------------------------------------------
#  BANCO DE POSES
# ------------------------------------------------------------

def ala_pose(pb, lado, s, sube=0.0, barre=0.0, tuerce=0.0, codo=0.0, muneca=0.0, punta=0.0,
             abanico=0.0, sube_mano=0.0):
    """Ángulos en grados con el mismo sentido a los dos lados."""
    _rot(pb["humero." + lado], x=sube, z=barre * s, y=tuerce * s)
    _rot(pb["antebrazo." + lado], z=codo * s)
    _rot(pb["mano." + lado], z=muneca * s, x=sube_mano)
    _rot(pb["punta." + lado], z=punta * s, x=sube_mano * 0.5)
    _rot(pb["abanico." + lado], z=abanico * s)


def poses():
    def arriba(r):
        pb = r.pose.bones
        for lado, s in LADOS:
            ala_pose(pb, lado, s, sube=48, codo=-12, muneca=8, sube_mano=-14, tuerce=-8)
        _rot(pb["cola"], x=-6)

    def abajo(r):
        pb = r.pose.bones
        for lado, s in LADOS:
            ala_pose(pb, lado, s, sube=-38, barre=6, sube_mano=-10, tuerce=6, abanico=-4)
        _rot(pb["cuello_1"], x=4)

    def plegado(r):
        pb = r.pose.bones
        for lado, s in LADOS:
            ala_pose(pb, lado, s, sube=-8, barre=-50, codo=100, muneca=-118, punta=-40, abanico=-4, tuerce=-6)

    def frenar(r):
        # al ponerse a la par de la nave: alas adelante y ahuecadas, dedos
        # abiertos, cola en abanico y las patas bajan un poco
        pb = r.pose.bones
        _rot(pb["centro"], x=18)
        for lado, s in LADOS:
            ala_pose(pb, lado, s, sube=14, barre=22, tuerce=14, codo=-8, sube_mano=8, abanico=14, punta=-6)
            _rot(pb["cola_ext." + lado], z=22 * s)
            _rot(pb["tarso." + lado], x=-35)
        _rot(pb["cola"], x=-14)
        _rot(pb["cuello_1"], x=-10); _rot(pb["cabeza"], x=-8)

    def viraje(r):
        pb = r.pose.bones
        _rot(pb["centro"], y=35)
        # la cabeza se queda nivelada con el horizonte
        _rot(pb["cuello_2"], y=-15); _rot(pb["cuello_3"], y=-12); _rot(pb["cabeza"], y=-8)
        ala_pose(pb, "R", 1, sube=-6, barre=-6)
        ala_pose(pb, "L", -1, sube=10, barre=6, tuerce=4)
        _rot(pb["cola"], y=-18, z=-8)
        _rot(pb["raqueta_1"], z=10); _rot(pb["raqueta_2"], z=14); _rot(pb["raqueta_3"], z=16)

    def mirar_nave(r):
        # gira el cuello hacia la nave que lleva al lado (a su derecha)
        pb = r.pose.bones
        _rot(pb["cuello_1"], z=-14); _rot(pb["cuello_2"], z=-20); _rot(pb["cuello_3"], z=-22)
        _rot(pb["cabeza"], z=-14, y=12)
        for lado, s in LADOS:
            parpadeo(pb, lado, s, 0.35)
        for k in (1, 2, 3):
            _rot(pb["cinta_%d.L" % k], z=10 * k, x=-6 * k)
            _rot(pb["cinta_%d.R" % k], z=6 * k, x=-6 * k)

    def graznido(r):
        pb = r.pose.bones
        _rot(pb["cuello_1"], x=10); _rot(pb["cuello_2"], x=12); _rot(pb["cabeza"], x=14)
        _rot(pb["mandibula"], x=-22)
        for lado, s in LADOS:
            parpadeo(pb, lado, s, 1.0)

    def cola_viento(r):
        pb = r.pose.bones
        for lado, s in LADOS:
            _rot(pb["cola_ext." + lado], z=30 * s)
            for k in (1, 2, 3):
                _rot(pb["cinta_%d.%s" % (k, lado)], x=14 * (1 if k % 2 else -1), z=8 * s)
        for k, a in zip((1, 2, 3, 4), (12, -18, 22, -20)):
            _rot(pb["raqueta_%d" % k], x=a)

    return [("arriba", arriba), ("abajo", abajo), ("plegado", plegado), ("frenar", frenar),
            ("viraje", viraje), ("mirar_nave", mirar_nave), ("graznido", graznido),
            ("cola_viento", cola_viento)]
