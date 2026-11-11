# ============================================================
#  RIG DEL TOLMO
#
#  Mismo esquema que el del yermón (yermon_rig.py, del que se toman la IK con
#  polos ajustados y los pesos en numpy):
#   - de deformación: raíz (root motion), centro (vuelca el cuerpo), pelvis,
#     tres vértebras que lo yerguen para lanzar, cuello, cabeza, mandíbula,
#     saco de la garganta (muelle), ojos y párpados; brazos de escápula,
#     húmero, antebrazo, mano, dedos y pulgar (cogen la piedra); patas de
#     muslo, tibia, pie y dedos;
#   - de control: ctrl_mano y ctrl_pie con sus polos.
#  Los huesos de las patas se llaman como en el yermón para que valgan
#  yermon_rig._restricciones (IK + copia de giro del control) y el ajuste de
#  polos.
#
#  Ejes: X local lateral en todos, así que doblar es girar en X.
#  En los huesos horizontales o inclinados ("h", Z local arriba), X positivo
#  sube la punta: en la columna, erguirse.
# ============================================================

import bpy, bmesh, math, os, sys
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import yermon_rig as YR
importlib.reload(YR)

LADOS = YR.LADOS   # su izquierda es -X

CADERA = (1.45, -1.6, 3.95)
RODILLA = (1.75, -0.55, 2.3)
TOBILLO = (1.8, -1.55, 0.75)
HOMBRO = (2.25, 1.25, 7.0)
CODO = (3.25, 1.0, 4.35)        # los mismos que tolmo.py
MUNECA = (3.15, 2.35, 1.35)
NUDILLO = (3.15, 3.02, 0.6)


def _huesos(ojos):
    H = []

    def h(n, a, b, padre=None, con=False, deforma=True, giro="h"):
        H.append((n, Vector(a), Vector(b), padre, con, deforma, giro))

    h("raiz", (0, 0, 0), (0, 1.5, 0))
    h("centro", (0, 0, 0.01), (0, 1.2, 0.01), "raiz")
    h("cadera", (0, -1.5, 4.3), (0, -2.6, 4.45), "centro")
    h("columna_1", (0, -1.5, 4.3), (0, -0.5, 5.45), "cadera")
    h("columna_2", (0, -0.5, 5.45), (0, 0.45, 6.5), "columna_1", True)
    h("columna_3", (0, 0.45, 6.5), (0, 1.35, 7.15), "columna_2", True)
    h("cuello", (0, 1.35, 7.15), (0, 2.5, 6.8), "columna_3", True)
    h("cabeza", (0, 2.5, 6.8), (0, 4.5, 6.15), "cuello", True)
    h("mandibula", (0, 3.05, 5.95), (0, 4.4, 5.55), "cabeza")
    h("saco", (0, 3.05, 5.7), (0, 3.15, 4.85), "cuello", giro="v")
    for lado, s in LADOS:
        X = lambda p: (p[0] * s, p[1], p[2])
        o = ojos[lado]
        mira = Vector((0.55 * s, 0.85, 0.0)).normalized()
        h("ojo." + lado, o, o + mira * 0.15, "cabeza")
        h("parpado_sup." + lado, o, o + mira * 0.15, "cabeza")
        h("parpado_inf." + lado, o, o + mira * 0.15, "cabeza")
        # brazo: escápula sobre las costillas, húmero, antebrazo, mano de nudillos
        h("escapula." + lado, X((1.2, 0.3, 7.5)), X(HOMBRO), "columna_3")
        h("humero." + lado, X(HOMBRO), X(CODO), "escapula." + lado, True, giro="v")
        # auxiliar de la axila: copia la mitad del giro del húmero (pectoral y dorsal le acompañan)
        h("axila." + lado, X(HOMBRO), X((2.55, 1.15, 5.65)), "escapula." + lado, giro="v")
        h("antebrazo." + lado, X(CODO), X(MUNECA), "humero." + lado, True, giro="v")
        h("mano." + lado, X(MUNECA), X(NUDILLO), "antebrazo." + lado, True, giro="v")
        h("dedos_del." + lado, X(NUDILLO), X((3.15, 2.68, 0.2)), "mano." + lado, True, giro="v")
        h("pulgar." + lado, X((2.62, 2.42, 1.15)), X((2.45, 3.08, 0.42)), "mano." + lado, giro="v")
        # pata: muslo, tibia, pie, dedos
        h("muslo." + lado, X(CADERA), X(RODILLA), "cadera", giro="v")
        h("tibia." + lado, X(RODILLA), X(TOBILLO), "muslo." + lado, True, giro="v")
        h("pie." + lado, X(TOBILLO), X((1.82, -0.85, 0.28)), "tibia." + lado, True, giro="v")
        h("dedos_tra." + lado, X((1.82, -0.85, 0.28)), X((1.82, -0.05, 0.16)), "pie." + lado, True)
        # controles (no deforman): en la muñeca y en el tobillo, como en el yermón
        h("ctrl_mano." + lado, X(MUNECA), X(NUDILLO), "centro", deforma=False, giro="v")
        h("ctrl_pie." + lado, X(TOBILLO), X((1.82, -0.85, 0.28)), "centro", deforma=False, giro="v")
        h("polo_codo." + lado, (0, 0, 0), (0, 0, 0.3), "centro", deforma=False)
        h("polo_rodilla." + lado, (0, 0, 0), (0, 0, 0.3), "centro", deforma=False)
    return H


SIN_PIEL = ("raiz", "centro", "ojo.", "parpado", "ctrl_", "polo_", "mandibula", "saco", "axila")


def crear_armadura(ojos, nombre="tolmo_rig"):
    arm = bpy.data.armatures.new(nombre)
    ob = bpy.data.objects.new(nombre, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    with bpy.context.temp_override(active_object=ob, object=ob, selected_objects=[ob]):
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm.edit_bones
        huesos = _huesos(ojos)
        sitio = {n: (a, b) for n, a, b, *_ in huesos}
        for n, a, b, padre, con, deforma, giro in huesos:
            if n.startswith("polo_"):
                lado = n.split(".")[1]
                sup, med = (("humero", "antebrazo") if "codo" in n else ("muslo", "tibia"))
                h0, j = sitio[sup + "." + lado]
                fin = sitio[med + "." + lado][1]
                fuera = (j - (h0 + fin) * 0.5).normalized()
                a = j + fuera * 3.0
                b = a + Vector((0, 0, 0.3))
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
    YR._restricciones(ob)
    for lado, _ in LADOS:
        c = ob.pose.bones["axila." + lado].constraints.new('COPY_ROTATION')
        c.name = "medio_humero"
        c.target = ob
        c.subtarget = "humero." + lado
        c.owner_space = c.target_space = 'LOCAL'
        c.influence = 0.5
    return ob


# ------------------------------------------------------------
#  PESOS
# ------------------------------------------------------------

def pesar_cuerpo(cuerpo, rig):
    arm = rig.data
    apagados = [b for b in arm.bones if b.use_deform and any(b.name.startswith(p) for p in SIN_PIEL)]
    for b in apagados:
        b.use_deform = False
    with YR._ctx([cuerpo, rig], rig):
        r = bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    for b in apagados:
        b.use_deform = True
    print("pesos automáticos:", r, len(cuerpo.vertex_groups), "grupos")
    _corregir_brazos(cuerpo)
    YR.suavizar_pesos(cuerpo, pasadas=3)
    _suavizar_axilas(cuerpo)
    _cine_del_brazo(cuerpo)
    YR.suavizar_pesos(cuerpo, pasadas=1, f=0.35)     # sin escalones donde se ha recortado
    _cine_del_brazo(cuerpo)
    YR.limitar_pesos(cuerpo)
    _saco(cuerpo)


def _corregir_brazos(cuerpo):
    """El calor de los huesos reparte mal entre brazo y costado (están pegados): lo que queda
    muy por fuera del costado es del brazo, y la cabeza no se lleva nada del hombro."""
    for lado, _ in LADOS:
        YR._grupo(cuerpo, "axila." + lado)
    W, nombres = YR._pesos_de(cuerpo)
    idx = {n: i for i, n in enumerate(nombres)}
    co = np.array([v.co for v in cuerpo.data.vertices], np.float32)
    for lado, s in LADOS:
        brazo = [idx[n] for n in ("humero." + lado, "antebrazo." + lado, "mano." + lado) if n in idx]
        tronco = [idx[n] for n in ("columna_1", "columna_2", "columna_3", "cadera") if n in idx]
        if not brazo:
            continue
        fuera = np.clip((co[:, 0] * s - 2.0) / 0.4, 0, 1) * (co[:, 2] < 6.2) * (co[:, 1] > 0.45)
        suma_t = W[:, tronco].sum(1)
        W[:, tronco] *= (1 - fuera)[:, None]
        # lo quitado al tronco va al hueso de brazo que ya pesaba más
        mejor = np.array(brazo)[np.argmax(W[:, brazo], 1)]
        W[np.arange(len(W)), mejor] += suma_t * fuera
        # al revés: el costado y el pecho no son del húmero (al alzar el brazo hacían membrana)
        hum = idx.get("humero." + lado)
        if hum is not None:
            hombro = np.array((HOMBRO[0] * s, HOMBRO[1], HOMBRO[2]), np.float32)
            lejos = np.clip((np.linalg.norm(co - hombro, axis=1) - 1.3) / 0.5, 0, 1)   # el deltoides, no
            # hasta la garganta (y < 3,4): el brazo, por encima de 4,4 m, no pasa de x = 2
            dentro = (np.clip((1.95 - co[:, 0] * s) / 0.35, 0, 1) * np.clip((co[:, 2] - 3.4) / 0.4, 0, 1)
                      * np.clip((3.6 - co[:, 1]) / 0.4, 0, 1) * lejos)
            # en el pectoral se deja algo más al brazo (al echarlo atrás, si no, hace pliegue)
            pecho = np.clip((co[:, 1] - 1.2) / 0.3, 0, 1) * np.clip((2.1 - co[:, 1]) / 0.3, 0, 1) * (co[:, 2] < 6.3)
            quita = W[:, hum] * dentro * (0.95 - 0.45 * pecho)
            W[:, hum] -= quita
            destino = np.where(co[:, 2] > 6.0, idx["columna_3"], idx["columna_2"])
            destino = np.where((co[:, 1] > 2.3) & (co[:, 2] > 5.8), idx["cuello"], destino)
            # junto a la axila, buena parte va al auxiliar (que gira la mitad que el brazo)
            ax = idx["axila." + lado]
            cerca = np.clip(1 - np.linalg.norm(co - np.array((1.9 * s, 1.15, 6.1), np.float32), axis=1) / 1.6, 0, 1)
            cerca *= np.clip((2.3 - co[:, 1]) / 0.4, 0, 1)
            a_axila = quita * np.clip(cerca * 1.6, 0, 0.85)
            W[:, ax] += a_axila
            W[np.arange(len(W)), destino] += quita - a_axila
    # el deltoides entero va con el brazo: repartido entre escápula y húmero, al llevar el brazo atrás
    # media bola se quedaba y la otra media se iba, y el hombro se doblaba como una manguera
    for lado, s in LADOS:
        hum, esc = idx["humero." + lado], idx["escapula." + lado]
        hombro = np.array((HOMBRO[0] * s, HOMBRO[1], HOMBRO[2]), np.float32)
        delt = np.clip((1.25 - np.linalg.norm(co - hombro, axis=1)) / 0.45, 0, 1)
        delt *= np.clip((co[:, 0] * s - 1.5) / 0.4, 0, 1)
        parte = W[:, esc] * delt * 0.75
        W[:, esc] -= parte
        W[:, hum] += parte
    # la axila por zona: el auxiliar se queda con parte del tronco y del brazo alrededor del hombro
    tronco_todo = [idx[n] for n in ("columna_2", "columna_3", "cuello", "escapula.L", "escapula.R") if n in idx]
    for lado, s in LADOS:
        ax = idx["axila." + lado]
        hum = idx["humero." + lado]
        c = np.array((2.0 * s, 1.1, 6.0), np.float32)
        cerca = np.clip(1 - np.linalg.norm(co - c, axis=1) / 1.25, 0, 1) ** 1.5
        cerca *= np.clip((2.2 - co[:, 1]) / 0.4, 0, 1) * np.clip((co[:, 0] * s - 1.0) / 0.4, 0, 1)
        for g_ in tronco_todo + [hum]:
            parte = W[:, g_] * cerca * 0.45
            W[:, g_] -= parte
            W[:, ax] += parte
    # el pecho y la garganta de abajo son del tronco: el tronco va inclinado, la columna corre por la
    # espalda y el calor de los huesos daba el pecho al cuello y a la cabeza (al girarla, tiraba de él)
    falda = np.clip((6.3 - co[:, 2]) / 0.6, 0, 1) * np.clip((2.9 - co[:, 1]) / 0.4, 0, 1)
    for g_ in ("cabeza", "cuello"):
        if g_ in idx:
            parte = W[:, idx[g_]] * falda * (1.0 if g_ == "cabeza" else 0.8)
            W[:, idx[g_]] -= parte
            destino = np.where(co[:, 2] > 5.4, idx["columna_3"], idx["columna_2"])
            W[np.arange(len(W)), destino] += parte
    # bajo la mandíbula (la garganta y el saco) la piel es del cuello: con peso de la cabeza, al
    # girarla para mirar al blanco, se aplastaba hasta el 18 % y hacía un surco
    if "cabeza" in idx:
        garganta = (np.clip((5.75 - co[:, 2]) / 0.4, 0, 1) * np.clip((co[:, 1] - 2.2) / 0.3, 0, 1)
                    * np.clip((4.4 - co[:, 1]) / 0.3, 0, 1))
        parte = W[:, idx["cabeza"]] * garganta
        W[:, idx["cabeza"]] -= parte
        W[:, idx["cuello"]] += parte
    # el hocico, todo de la cabeza
    if "cabeza" in idx:
        cab = (co[:, 1] > 3.3) & (co[:, 2] > 5.75)
        W[cab] = 0
        W[cab, idx["cabeza"]] = 1
    YR._escribir_pesos(cuerpo, W, nombres)


def _cine_del_brazo(cuerpo, dentro=0.9, fuera=1.8):
    """Lo último, después de suavizar: el húmero no puede pesar más que lo que da la distancia al
    eje del brazo (1 dentro de su grosor, 0 medio metro más allá). Lo que sobra va al tronco.
    Así el pecho y el costado no se arrastran cuando el brazo gira (medido con tolmo_estiron.py)."""
    W, nombres = YR._pesos_de(cuerpo)
    idx = {n: i for i, n in enumerate(nombres)}
    co = np.array([v.co for v in cuerpo.data.vertices], np.float32)
    for lado, s in LADOS:
        hum = idx["humero." + lado]
        a = np.array((HOMBRO[0] * s, HOMBRO[1], HOMBRO[2]), np.float32)
        b = np.array((CODO[0] * s, CODO[1], CODO[2]), np.float32)
        ab = b - a
        t = np.clip(((co - a) @ ab) / float(ab @ ab), 0, 1)
        d = np.linalg.norm(co - (a + t[:, None] * ab), axis=1)
        tope = np.clip((fuera - d) / (fuera - dentro), 0, 1)
        tope = tope * tope * (3 - 2 * tope)      # rampa suave: el estirón se reparte en más piel
        zona = (np.clip(co[:, 0] * s / 0.6, 0, 1) * np.clip((co[:, 2] - 3.4) / 0.4, 0, 1)
                * np.clip((3.6 - co[:, 1]) / 0.4, 0, 1))
        sobra = np.maximum(W[:, hum] - tope, 0) * zona
        W[:, hum] -= sobra
        destino = np.where(co[:, 2] > 6.0, idx["columna_3"], idx["columna_2"])
        W[np.arange(len(W)), destino] += sobra
    YR._escribir_pesos(cuerpo, W, nombres)


def _suavizar_axilas(cuerpo, pasadas=14, f=0.5):
    """En la axila el paso del tronco al brazo es corto y, al alzar el brazo, se estira en una
    membrana: allí se suaviza mucho más, para repartir el estirón en más piel."""
    W, nombres = YR._pesos_de(cuerpo)
    co = np.array([v.co for v in cuerpo.data.vertices], np.float32)
    zona = np.zeros(len(co), np.float32)
    for _, s in LADOS:
        c = np.array((1.85 * s, 1.0, 6.0), np.float32)
        zona = np.maximum(zona, np.clip(1 - np.linalg.norm(co - c, axis=1) / 1.7, 0, 1))
    E = np.array([e.vertices for e in cuerpo.data.edges], np.int64)
    grado = np.bincount(E.ravel(), minlength=len(W)).astype(np.float32)[:, None]
    k = (zona * f)[:, None]
    for _ in range(pasadas):
        S = np.zeros_like(W)
        np.add.at(S, E[:, 0], W[E[:, 1]])
        np.add.at(S, E[:, 1], W[E[:, 0]])
        W = W * (1 - k) + k * S / np.maximum(grado, 1)
    YR._escribir_pesos(cuerpo, W, nombres)


def _saco(cuerpo):
    """El saco de la garganta: parte del peso a su muelle (tiembla al bramar y al andar)."""
    g = YR._grupo(cuerpo, "saco")
    c = Vector((0, 3.15, 5.3))
    for v in cuerpo.data.vertices:
        d = (v.co - c).length
        w = 0.75 * max(0.0, 1 - d / 0.95) ** 1.3
        if w < 0.02:
            continue
        for ge in v.groups:
            ge.weight *= (1 - w)
        g.add([v.index], w, 'REPLACE')
    YR.limitar_pesos(cuerpo)


def pesar_mandibula(jaw, rig):
    """Delante, toda de la mandíbula; detrás se funde con la cabeza y el cuello."""
    gm, gc, gn = YR._grupo(jaw, "mandibula"), YR._grupo(jaw, "cabeza"), YR._grupo(jaw, "cuello")
    for v in jaw.data.vertices:
        y = v.co.y
        m = min(max((y - 3.05) / 0.35, 0.0), 1.0)
        atras = min(max((3.1 - y) / 0.3, 0.0), 1.0)
        gm.add([v.index], m, 'REPLACE')
        gc.add([v.index], (1 - m) * (1 - atras), 'REPLACE')
        gn.add([v.index], (1 - m) * atras, 'REPLACE')
    _armadura(jaw, rig)
    YR.limitar_pesos(jaw)


def _armadura(ob, rig):
    ob.parent = rig
    m = ob.modifiers.new("rig", 'ARMATURE')
    m.object = rig


def rigido(ob, rig, hueso):
    YR.rigido(ob, rig, hueso)


def pesar_costra(cr, cuerpo):
    """Cada laja es rígida: todos sus vértices llevan los pesos de la piel en su base (como las
    tarjetas de pelo del yermón). Si no, al doblar el codo una laja se estiraría."""
    me = cuerpo.data
    me.calc_loop_triangles()
    V = [v.co.copy() for v in me.vertices]
    T = [tuple(t.vertices) for t in me.loop_triangles]
    bvh = BVHTree.FromPolygons(V, T)
    W, nombres = YR._pesos_de(cuerpo)
    grupos = {n: YR._grupo(cr, n) for n in nombres}
    laja = cr.data.attributes["laja"].data
    por_laja = {}
    for f in cr.data.polygons:
        por_laja.setdefault(laja[f.index].value, set()).update(f.vertices)
    for k, vs in por_laja.items():
        vs = list(vs)
        c = sum((cr.data.vertices[i].co for i in vs), Vector()) / len(vs)
        loc, _, tri, _ = bvh.find_nearest(c)
        a, b, cc = (V[j] for j in T[tri])
        bary = YR._baricentricas(loc, a, b, cc)
        w = sum(W[T[tri][j]] * bary[j] for j in range(3))
        for gi in np.flatnonzero(w > 0.01):
            grupos[nombres[gi]].add(vs, float(w[gi]), 'REPLACE')
    _armadura(cr, cuerpo.parent)
    YR.limitar_pesos(cr)


def pesar_duros(duros, rig):
    """Dientes de arriba con la cabeza; de abajo y colmillos con la mandíbula; garras con su dedo."""
    for o in duros:
        n = o.name
        if n.startswith("diente_s"):
            rigido(o, rig, "cabeza")
        elif n.startswith("diente_i") or n.startswith("colmillo"):
            rigido(o, rig, "mandibula")
        elif n.startswith("garra_mano"):
            lado = "L" if "_-1_" in n else "R"
            rigido(o, rig, "dedos_del." + lado)
        elif n.startswith("garra_pulgar"):
            rigido(o, rig, "pulgar." + ("L" if n.endswith("-1") else "R"))
        elif n.startswith("garra_pie"):
            rigido(o, rig, "dedos_tra." + ("L" if "_-1_" in n else "R"))


# ------------------------------------------------------------
#  PÁRPADOS: casquetes algo mayores que el ojo (el ojo es diminuto, 7,5 cm)
# ------------------------------------------------------------

RADIO_PARPADO = 0.088


def parpados(rig, material, ojos):
    obs = []
    for lado, s in LADOS:
        pb = rig.data.bones["parpado_sup." + lado]
        M = pb.matrix_local.copy()          # Y = mirada, X = eje del parpadeo, Z arriba
        for cual, abierto in (("sup", 55), ("inf", -65)):
            me = bpy.data.meshes.new("parpado_%s.%s" % (cual, lado))
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=10, radius=RADIO_PARPADO)
            quitar = [v for v in bm.verts if (v.co.z < -1e-4 if cual == "sup" else v.co.z > 1e-4)]
            bmesh.ops.delete(bm, geom=quitar, context='VERTS')
            # abierto: el casquete de arriba se va hacia atrás y arriba, el de abajo hacia abajo
            bmesh.ops.transform(bm, matrix=Matrix.Rotation(math.radians(abierto), 4, 'X'), verts=bm.verts)
            bmesh.ops.transform(bm, matrix=M, verts=bm.verts)
            bm.to_mesh(me)
            bm.free()
            for p in me.polygons:
                p.use_smooth = True
            me.materials.append(material)
            ob = bpy.data.objects.new("tolmo_" + me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            rigido(ob, rig, "parpado_%s.%s" % (cual, lado))
            obs.append(ob)
    return obs


def parpadeo(pb, lado, cierre):
    """0 abierto, 1 cerrado: se juntan algo por debajo del ecuador del ojo."""
    YR._rot(pb["parpado_sup." + lado], x=-62 * cierre)
    YR._rot(pb["parpado_inf." + lado], x=50 * cierre)


# ------------------------------------------------------------
#  BANCO DE POSES
# ------------------------------------------------------------

_rot = YR._rot
_mover_control = YR._mover_control


def descanso(rig):
    YR.descanso(rig)
    _correctoras(0.0)


def _correctoras(valor, nombre=None):
    """Enciende (o apaga) las formas correctoras del cuerpo."""
    cu = bpy.data.objects.get("tolmo_cuerpo")
    if cu is None or cu.data.shape_keys is None:
        return
    for kb in cu.data.shape_keys.key_blocks:
        if kb.name.startswith("corr_") and (nombre is None or kb.name == nombre):
            kb.value = valor


# ------------------------------------------------------------
#  FORMAS CORRECTORAS: lo que los pesos no pueden (el pectoral al cargar el
#  brazo). En la pose se relaja la piel de la zona para que cada arista vuelva
#  a su largo, y la diferencia se lleva al espacio de reposo como forma de la
#  malla. La animación la enciende con la pose; el glTF la lleva a Godot.
# ------------------------------------------------------------

def _evaluada(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    nor = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("normal", nor)
    ev.to_mesh_clear()
    return co.reshape(-1, 3), nor.reshape(-1, 3)


def _matrices_de_piel(cuerpo, rig):
    """Matriz 3x3 de piel de cada vértice (suma ponderada de las de sus huesos)."""
    W, nombres = YR._pesos_de(cuerpo)
    M = np.zeros((len(W), 3, 3), np.float32)
    for j, n in enumerate(nombres):
        if n not in rig.pose.bones:
            continue
        pbn = rig.pose.bones[n]
        Mj = np.array((pbn.matrix @ pbn.bone.matrix_local.inverted()).to_3x3(), np.float32)
        w = W[:, j]
        sel = w > 0
        M[sel] += w[sel, None, None] * Mj[None]
    return M


def _rotaciones(M):
    """Parte de giro de cada matriz de piel (descomposición polar por SVD)."""
    U, _, Vt = np.linalg.svd(M)
    R = U @ Vt
    malas = np.linalg.det(R) < 0
    U[malas, :, -1] *= -1
    return U @ Vt


def correctora(cuerpo, rig, aplicar, nombre, zonas, pasadas=160, rigidez=0.5, forma=0.5):
    """Crea la forma correctora `nombre` para la pose `aplicar` en las zonas [(centro, radio)].
    En cada pasada: (1) las aristas vuelven a su largo moviéndose por la superficie; (2) cada punto
    recupera su curvatura de reposo (su coordenada laplaciana girada con su hueso), que es lo que
    devuelve el bulto a un hombro que la piel lineal aplasta."""
    if cuerpo.data.shape_keys is None:
        cuerpo.shape_key_add(name="Basis", from_mix=False)
    vieja = cuerpo.data.shape_keys.key_blocks.get(nombre)
    if vieja:
        cuerpo.shape_key_remove(vieja)
    descanso(rig)
    bpy.context.view_layer.update()
    A, _ = _evaluada(cuerpo)
    aplicar(rig)
    _correctoras(0.0)
    bpy.context.view_layer.update()
    B, NB = _evaluada(cuerpo)
    E = np.array([e.vertices for e in cuerpo.data.edges], np.int64)
    L0 = np.linalg.norm(A[E[:, 0]] - A[E[:, 1]], axis=1)
    movil = np.zeros(len(A), np.float32)
    for centro, radio in zonas:
        d = np.linalg.norm(A - np.array(centro, np.float32), axis=1)
        movil = np.maximum(movil, np.clip((radio - d) / (radio * 0.35), 0, 1))   # se apaga hacia el borde
    P = B.copy()
    grado = np.bincount(E.ravel(), minlength=len(P)).astype(np.float32)[:, None]

    def media(X):
        S = np.zeros_like(X)
        np.add.at(S, E[:, 0], X[E[:, 1]])
        np.add.at(S, E[:, 1], X[E[:, 0]])
        return S / np.maximum(grado, 1)
    lap0 = A - media(A)                                      # la curvatura de reposo
    M0 = _matrices_de_piel(cuerpo, rig)
    lap = np.einsum("nij,nj->ni", _rotaciones(M0), lap0)      # girada con la piel de cada punto
    for _ in range(pasadas):
        v = P[E[:, 1]] - P[E[:, 0]]
        l = np.maximum(np.linalg.norm(v, axis=1), 1e-6)
        corr = (v * ((l - L0) / l)[:, None]) * 0.5 * rigidez
        D = np.zeros_like(P)
        np.add.at(D, E[:, 0], corr)
        np.add.at(D, E[:, 1], -corr)
        D /= np.maximum(grado, 1)
        # que no se hunda ni se infle: solo se mueve por la superficie
        D -= NB * np.sum(D * NB, axis=1, keepdims=True)
        P += D * movil[:, None]
        if forma > 0:
            P += ((media(P) + lap) - P) * (forma * movil)[:, None]
    # la corrección, suave: sin ella el pecho sale a vetas (cada vértice se movió por su lado)
    delta = P - B
    for _ in range(3):
        S = np.zeros_like(delta)
        np.add.at(S, E[:, 0], delta[E[:, 1]])
        np.add.at(S, E[:, 1], delta[E[:, 0]])
        delta = delta * 0.7 + 0.3 * S / np.maximum(grado, 1)
    delta *= movil[:, None]
    # de la pose al reposo: delta_reposo = M⁻¹ · delta_pose
    M = _matrices_de_piel(cuerpo, rig)
    sel = movil > 0
    inv = np.linalg.inv(M[sel] + np.eye(3, dtype=np.float32)[None] * 1e-6)
    dr = np.zeros_like(delta)
    dr[sel] = np.einsum("nij,nj->ni", inv, delta[sel])
    kb = cuerpo.shape_key_add(name=nombre, from_mix=False)
    base = np.empty(len(P) * 3, np.float32)
    cuerpo.data.shape_keys.key_blocks["Basis"].data.foreach_get("co", base)
    kb.data.foreach_set("co", (base.reshape(-1, 3) + dr).ravel())
    kb.value = 0.0
    descanso(rig)
    return float(np.abs(dr).max())


def girar_mundo(rig, hueso, eje, grados):
    """Gira un hueso posado alrededor de un eje del mundo, por su cabeza (sin pensar en sus ejes
    locales). Hay que llamarlo de padre a hijo, con la escena actualizada."""
    if not grados:
        return
    bpy.context.view_layer.update()      # sin esto lee la pose del fotograma anterior y el giro se acumula
    p = rig.pose.bones[hueso]
    h = p.head.copy()
    R = Matrix.Rotation(math.radians(grados), 4, eje)
    p.matrix = Matrix.Translation(h) @ R @ Matrix.Translation(-h) @ p.matrix
    bpy.context.view_layer.update()


def giro_hombro(rig, lado):
    """Grados que gira el húmero respecto a la escápula, frente al reposo."""
    pb = rig.pose.bones
    b = rig.data.bones
    rel = pb["escapula." + lado].matrix.to_3x3().inverted() @ pb["humero." + lado].matrix.to_3x3()
    rel0 = b["escapula." + lado].matrix_local.to_3x3().inverted() @ b["humero." + lado].matrix_local.to_3x3()
    return math.degrees((rel0.inverted() @ rel).to_quaternion().angle)


def elegir_polo(rig, lado, distancia=4.0, pasos=24, fuera_minimo=-0.2):
    """Prueba el polo del codo alrededor del eje hombro-muñeca y deja el que menos retuerce el
    hombro (con el codo sin meterse hacia el cuerpo). Un polo puesto a ojo daba 154° de giro."""
    pb = rig.pose.bones
    dl = bpy.context.view_layer
    dl.update()
    h = pb["humero." + lado].head.copy()
    m = pb["ctrl_mano." + lado].head.copy()
    eje = (m - h).normalized()
    u = eje.orthogonal().normalized()
    v = eje.cross(u)
    s = -1 if lado == "L" else 1
    mejor = None
    for k in range(pasos):
        a = math.tau * k / pasos
        dirp = u * math.cos(a) + v * math.sin(a)
        if dirp.x * s < fuera_minimo:
            continue
        poner_control(rig, "polo_codo." + lado, (h + m) * 0.5 + dirp * distancia)
        dl.update()
        g = giro_hombro(rig, lado)
        if mejor is None or g < mejor[0]:
            mejor = (g, dirp.copy())
    poner_control(rig, "polo_codo." + lado, (h + m) * 0.5 + mejor[1] * distancia)
    dl.update()
    return mejor[0]


def poner_control(rig, nombre, donde):
    """Lleva la cabeza de un control a un punto del espacio de la armadura."""
    p = rig.pose.bones[nombre]
    m = p.bone.matrix_local.to_3x3()
    p.location = m.inverted() @ (Vector(donde) - p.bone.head_local)


def poses():
    def cara(r):
        pb = r.pose.bones
        for lado, _ in LADOS:
            parpadeo(pb, lado, 1.0)
        _rot(pb["mandibula"], x=-24)
        _rot(pb["cabeza"], x=8)

    def bramido(r):
        pb = r.pose.bones
        _rot(pb["columna_3"], x=10); _rot(pb["cuello"], x=18); _rot(pb["cabeza"], x=22)
        _rot(pb["mandibula"], x=-38)
        pb["saco"].scale = (1.25, 1.1, 1.25)
        for lado, _ in LADOS:
            _rot(pb["escapula." + lado], x=-8)

    def erguido(r):
        """De pie sobre las patas, como cuando lanza: se le ve la talla entera."""
        pb = r.pose.bones
        _rot(pb["cadera"], x=14)
        _rot(pb["columna_1"], x=26); _rot(pb["columna_2"], x=20); _rot(pb["columna_3"], x=12)
        _rot(pb["cuello"], x=-26); _rot(pb["cabeza"], x=-14)
        for lado, s in LADOS:
            _mover_control(r, "ctrl_mano." + lado, (0.4 * s, -0.6, 3.6), x=-30)
            _rot(pb["dedos_del." + lado], x=-40)

    def lanzar(r):
        """Carga de un lanzamiento de lado (como un disco): la piedra atrás y abajo, a la altura de la
        cadera, el tronco torcido hasta enseñar el lomo al blanco, el peso en la pata de atrás y el
        brazo izquierdo apuntando. El hombro se extiende en vez de abrirse: con esa masa de deltoides,
        abrir el brazo por encima del hombro estira la piel hasta el cuello."""
        pb = r.pose.bones
        dl = bpy.context.view_layer
        for n, alza, tuerce, inclina in (("cadera", 8, -6, 0), ("columna_1", 12, -11, -4),
                                         ("columna_2", 8, -12, -5), ("columna_3", 4, -10, -4)):
            _rot(pb[n], x=alza)
            dl.update()
            girar_mundo(r, n, 'Z', tuerce)
            girar_mundo(r, n, 'Y', inclina)       # el hombro derecho baja hacia la piedra
        _rot(pb["cuello"], x=-14); dl.update()
        girar_mundo(r, "cuello", 'Z', 20)
        _rot(pb["cabeza"], x=-4); dl.update()
        girar_mundo(r, "cabeza", 'Z', 12)
        _rot(pb["mandibula"], x=-26)
        dl.update()
        # la escápula se va atrás con el brazo: menos giro entre los dos (el hombro no se aplasta)
        girar_mundo(r, "escapula.R", 'Z', -22)
        hombro_r = pb["humero.R"].head.copy()
        hombro_l = pb["humero.L"].head.copy()
        # la piedra atrás y abajo, con el codo algo doblado hacia fuera
        poner_control(r, "ctrl_mano.R", hombro_r + Vector((2.1, -3.5, -2.4)))
        _rot(pb["ctrl_mano.R"], x=-20, z=30)
        elegir_polo(r, "R")
        _rot(pb["dedos_del.R"], x=-55); _rot(pb["pulgar.R"], x=-35)
        # el brazo izquierdo cruza delante y apunta
        poner_control(r, "ctrl_mano.L", hombro_l + Vector((0.6, 4.4, -1.4)))
        _rot(pb["ctrl_mano.L"], x=-80)
        elegir_polo(r, "L")
        _rot(pb["dedos_del.L"], x=35)
        _mover_control(r, "ctrl_pie.L", (-0.8, 1.9, 0.0))
        _mover_control(r, "ctrl_pie.R", (0.6, -1.2, 0.0))
        _correctoras(1.0, "corr_lanzar")
        dl.update()

    def lanzar_alto(r):
        """Carga de un lanzamiento por encima del hombro, con la piedra en la mano derecha: el tronco
        se tuerce y se echa atrás, el peso va a la pata de atrás, el codo sale a la altura del
        hombro con la piedra detrás de la cabeza, y el brazo izquierdo apunta al blanco, que es
        donde mira la cabeza."""
        pb = r.pose.bones
        dl = bpy.context.view_layer
        # erguido, torcido a la derecha (hombro derecho atrás) y echado atrás
        for n, alza, tuerce, atras in (("cadera", 12, -6, 0), ("columna_1", 20, -9, 4),
                                       ("columna_2", 14, -10, 4), ("columna_3", 6, -9, 3)):
            _rot(pb[n], x=alza)
            dl.update()
            girar_mundo(r, n, 'Z', tuerce)
            girar_mundo(r, n, 'X', atras)
        # la cabeza vuelve a mirar al blanco
        _rot(pb["cuello"], x=-16); dl.update()
        girar_mundo(r, "cuello", 'Z', 18)
        _rot(pb["cabeza"], x=-6); dl.update()
        girar_mundo(r, "cabeza", 'Z', 10)
        _rot(pb["mandibula"], x=-24)
        _rot(pb["escapula.R"], x=22, z=-16)
        _rot(pb["escapula.L"], x=10)
        dl.update()
        hombro_r = pb["humero.R"].head.copy()
        hombro_l = pb["humero.L"].head.copy()
        # mano derecha detrás y por encima de la cabeza; el codo sale afuera y algo atrás
        # húmero casi horizontal hacia fuera y atrás, antebrazo hacia arriba (como un lanzador):
        # con el húmero por encima del hombro la axila hace membrana
        codo = hombro_r + Vector((2.1, -1.7, -0.15))
        poner_control(r, "ctrl_mano.R", codo + Vector((-0.7, -1.1, 3.0)))
        poner_control(r, "polo_codo.R", codo + Vector((2.5, -1.0, -0.5)))
        _rot(pb["ctrl_mano.R"], x=-150, z=20)
        _rot(pb["dedos_del.R"], x=-55); _rot(pb["pulgar.R"], x=-35)
        # brazo izquierdo hacia delante, al blanco, con la mano abierta
        poner_control(r, "ctrl_mano.L", hombro_l + Vector((-0.4, 4.6, -1.0)))
        _rot(pb["ctrl_mano.L"], x=-80)
        _rot(pb["dedos_del.L"], x=35)
        # pies: el izquierdo adelantado, el derecho atrás cargando el peso
        _mover_control(r, "ctrl_pie.L", (-0.5, 1.7, 0.0), x=-8)
        _mover_control(r, "ctrl_pie.R", (0.4, -0.9, 0.0), x=12)
        dl.update()

    def zarpazo(r):
        pb = r.pose.bones
        _rot(pb["columna_2"], z=12); _rot(pb["columna_3"], z=14, x=-4)
        _rot(pb["cuello"], z=-10)
        _mover_control(r, "ctrl_mano.L", (-1.6, 2.6, 2.8), x=-80)
        _rot(pb["dedos_del.L"], x=50)
        _rot(pb["mandibula"], x=-20)

    def paso_largo(r):
        pb = r.pose.bones
        _mover_control(r, "ctrl_mano.L", (0, 1.6, 0.9), x=-30)
        _mover_control(r, "ctrl_pie.R", (0, -1.4, 0.5), x=25)
        _rot(pb["columna_1"], z=-4); _rot(pb["columna_3"], z=5)

    def dormido(r):
        pb = r.pose.bones
        c = pb["centro"]
        c.location = c.bone.matrix_local.to_3x3().inverted() @ Vector((0, 0, -2.0))
        _rot(pb["columna_1"], x=-6); _rot(pb["columna_3"], x=-10)
        _rot(pb["cuello"], x=-20); _rot(pb["cabeza"], x=-12)
        for lado, s in LADOS:
            _mover_control(r, "ctrl_mano." + lado, (0.2 * s, 0.6, 2.0), x=-60)
            _mover_control(r, "ctrl_pie." + lado, (0.3 * s, 1.0, 2.0), x=40)
            parpadeo(pb, lado, 1.0)

    def torcido(r):
        pb = r.pose.bones
        for n in ("columna_1", "columna_2", "columna_3"):
            _rot(pb[n], z=12, y=6)
        _rot(pb["cuello"], z=18)
        _rot(pb["cabeza"], z=15, y=-10)

    return [("cara", cara), ("bramido", bramido), ("erguido", erguido), ("lanzar", lanzar), ("lanzar_alto", lanzar_alto),
            ("zarpazo", zarpazo), ("paso_largo", paso_largo), ("dormido", dormido), ("torcido", torcido)]


VISTAS = {
    "cara": ((4.5, 9.5, 6.6), (0, 3.7, 6.0)),
    "bramido": ((14, 12, 8), (0, 2.5, 6.0)),
    "erguido": ((22, 14, 6.5), (0, 0, 5.5)),
    "lanzar": ((26, 19, 8.5), (0, 0.0, 6.0)),
    "lanzar_alto": ((26, 19, 8.5), (0, 0.0, 7.0)),
    "zarpazo": ((-14, 20, 6), (-1, 2.5, 4)),
    "paso_largo": ((30, 2, 5), (0, 0.5, 4.2)),
    "dormido": ((18, 16, 7), (0, 0.5, 3)),
    "torcido": ((2, 4, 30), (0, 0.5, 4.5)),
}


def montar(cuerpo, jaw, boca, duros, ojos, fosas, costra, material_piel):
    """Arma todo lo que construye tolmo.py: armadura, pesos y párpados."""
    centros = {}
    for o in ojos:
        c = sum((v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
        centros["L" if c.x < 0 else "R"] = c
    rig = crear_armadura(centros)
    pesar_cuerpo(cuerpo, rig)
    pesar_mandibula(jaw, rig)
    rigido(boca, rig, "cabeza")
    pesar_duros(duros, rig)
    for o in ojos:
        c = sum((v.co for v in o.data.vertices), Vector()) / len(o.data.vertices)
        rigido(o, rig, "ojo." + ("L" if c.x < 0 else "R"))
    for o in fosas:
        rigido(o, rig, "cabeza")
    pesar_costra(costra, cuerpo)
    maxd = correctora(cuerpo, rig, dict(poses())["lanzar"], "corr_lanzar",
                      [((1.4, 1.6, 5.4), 2.0), ((1.9, 1.3, 7.3), 1.4)])     # pecho y trapecio
    print("correctora corr_lanzar: delta máximo %.2f m" % maxd)
    ps = parpados(rig, material_piel, centros)
    for o in ps:
        col = o.data.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
        for d in col.data:
            d.color = (0.09, 0.093, 0.1, 1.0)
    return rig
