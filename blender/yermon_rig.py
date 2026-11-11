# ============================================================
#  RIG DEL YERMÓN
#
#  Dos capas de huesos:
#   - de deformación (los únicos que llegan a Godot): columna, cuello,
#     cabeza con mandíbula, nariz, orejas, ojos y párpados; patas de
#     cuatro tramos con escápula; cola de seis; y huesos "secundarios"
#     sin piel que solo mueven el pelo (faldón, barba) o la masa (joroba,
#     panza), pensados para muelles en el juego.
#   - de control (solo en Blender): un control por pie, apoyado en el
#     suelo, que arrastra la pata por IK, y un polo por rodilla/codo.
#     Al exportar se hornea todo a los huesos de deformación.
#
#  Ejes: en todos los huesos la X local es lateral, así que doblar una
#  articulación (pata, columna, cuello, cola) es rotar en X.
# ============================================================

import bpy, math
import numpy as np
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

# el yermón mira a +Y: su izquierda es -X
LADOS = (("L", -1), ("R", 1))

# (nombre, cabeza, cola, padre, conectado, deforma, tipo de giro)
#   giro "h": hueso horizontal (Z local arriba); "v": vertical (Z local hacia delante)


def _huesos():
    H = []

    def h(n, a, b, padre=None, con=False, deforma=True, giro="h"):
        H.append((n, Vector(a), Vector(b), padre, con, deforma, giro))

    # raiz: solo el avance y el giro sobre el suelo (root motion en Godot)
    # centro: todo lo demás cuelga de él; vuelca el cuerpo sin mover el nodo
    h("raiz", (0, 0, 0), (0, 0.6, 0))
    h("centro", (0, 0, 0.01), (0, 0.5, 0.01), "raiz")
    h("cadera", (0, -1.0, 2.35), (0, -1.9, 2.45), "centro")
    h("columna_1", (0, -1.0, 2.35), (0, -0.2, 2.45), "cadera")
    h("columna_2", (0, -0.2, 2.45), (0, 0.6, 2.55), "columna_1", True)
    h("columna_3", (0, 0.6, 2.55), (0, 1.4, 2.6), "columna_2", True)
    h("cuello_1", (0, 1.4, 2.6), (0, 1.95, 2.62), "columna_3", True)
    h("cuello_2", (0, 1.95, 2.62), (0, 2.45, 2.52), "cuello_1", True)
    h("cabeza", (0, 2.45, 2.52), (0, 3.25, 2.25), "cuello_2", True)
    h("nariz", (0, 3.25, 2.18), (0, 3.52, 1.82), "cabeza")
    h("mandibula", (0, 2.72, 2.12), (0, 3.28, 1.84), "cabeza")
    h("joroba", (0, 0.75, 2.9), (0, 1.25, 3.2), "columna_3")
    h("panza", (0, -0.05, 1.85), (0, -0.05, 1.4), "columna_2", giro="v")
    h("barba", (0, 2.5, 1.95), (0, 2.58, 1.35), "cuello_2", giro="v")
    cola = [(0, -1.95, 2.5), (0, -2.25, 2.42), (0, -2.5, 2.3), (0, -2.68, 2.1),
            (0, -2.8, 1.85), (0, -2.87, 1.6), (0, -2.9, 1.38)]
    for i in range(6):
        h("cola_%d" % (i + 1), cola[i], cola[i + 1], "cadera" if i == 0 else "cola_%d" % i, i > 0)
    for lado, s in LADOS:
        X = lambda x: x * s
        h("oreja." + lado, (X(0.47), 2.58, 2.66), (X(0.62), 2.36, 2.6), "cabeza")
        h("ojo." + lado, (X(0.445), 2.98, 2.42), (X(0.445), 3.08, 2.42), "cabeza")
        h("parpado_sup." + lado, (X(0.445), 2.98, 2.42), (X(0.445), 3.08, 2.42), "cabeza")
        h("parpado_inf." + lado, (X(0.445), 2.98, 2.42), (X(0.445), 3.08, 2.42), "cabeza")
        # pata delantera: escápula, húmero, antebrazo, mano (hasta el suelo), dedos
        h("escapula." + lado, (X(0.5), 1.55, 2.75), (X(0.6), 1.25, 2.0), "columna_3", giro="v")
        h("humero." + lado, (X(0.6), 1.25, 2.0), (X(0.62), 0.94, 1.25), "escapula." + lado, True, giro="v")
        h("antebrazo." + lado, (X(0.62), 0.94, 1.25), (X(0.62), 1.25, 0.45), "humero." + lado, True, giro="v")
        h("mano." + lado, (X(0.62), 1.25, 0.45), (X(0.63), 1.3, 0.1), "antebrazo." + lado, True, giro="v")
        h("dedos_del." + lado, (X(0.63), 1.3, 0.1), (X(0.63), 1.58, 0.06), "mano." + lado, True)
        # pata trasera: muslo, tibia, pie, dedos
        h("muslo." + lado, (X(0.6), -1.4, 2.0), (X(0.62), -0.97, 1.2), "cadera", giro="v")
        h("tibia." + lado, (X(0.62), -0.97, 1.2), (X(0.63), -1.38, 0.45), "muslo." + lado, True, giro="v")
        h("pie." + lado, (X(0.63), -1.38, 0.45), (X(0.63), -1.32, 0.1), "tibia." + lado, True, giro="v")
        h("dedos_tra." + lado, (X(0.63), -1.32, 0.1), (X(0.63), -1.05, 0.06), "pie." + lado, True)
        # faldón: solo mueven el pelo largo de los flancos
        for parte, y, padre in (("del", 0.9, "columna_3"), ("med", 0.0, "columna_2"), ("tra", -0.9, "columna_1")):
            h("faldon_%s.%s" % (parte, lado), (X(0.88), y, 1.72), (X(0.98), y - 0.05, 1.0), padre, giro="v")
        # controles (no deforman)
        h("ctrl_mano." + lado, (X(0.62), 1.25, 0.45), (X(0.63), 1.3, 0.1), "centro", deforma=False, giro="v")
        h("ctrl_pie." + lado, (X(0.63), -1.38, 0.45), (X(0.63), -1.32, 0.1), "centro", deforma=False, giro="v")
        h("polo_codo." + lado, (X(0.66), 0.2, 1.25), (X(0.66), 0.2, 1.45), "centro", deforma=False)
        h("polo_rodilla." + lado, (X(0.66), -0.1, 1.2), (X(0.66), -0.1, 1.4), "centro", deforma=False)
    return H


# huesos que no deben llevarse piel en el pesado automático
SIN_PIEL = ("raiz", "centro", "joroba", "panza", "barba", "ojo.", "parpado", "faldon", "ctrl_", "polo_", "mandibula")


def crear_armadura(nombre="yermon_rig"):
    arm = bpy.data.armatures.new(nombre)
    ob = bpy.data.objects.new(nombre, arm)
    bpy.context.scene.collection.objects.link(ob)
    bpy.context.view_layer.objects.active = ob
    with bpy.context.temp_override(active_object=ob, object=ob, selected_objects=[ob]):
        bpy.ops.object.mode_set(mode='EDIT')
        eb = arm.edit_bones
        huesos = _huesos()
        sitio = {n: (a, b) for n, a, b, *_ in huesos}
        for n, a, b, padre, con, deforma, giro in huesos:
            if n.startswith("polo_"):
                lado = n.split(".")[1]
                sup, med = (("humero", "antebrazo") if "codo" in n else ("muslo", "tibia"))
                h0, j = sitio[sup + "." + lado]
                fin = sitio[med + "." + lado][1]
                fuera = (j - (h0 + fin) * 0.5).normalized()
                a = j + fuera * 1.2
                b = a + Vector((0, 0, 0.2))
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
    _restricciones(ob)
    return ob


def _restricciones(ob):
    pb = ob.pose.bones
    for lado, s in LADOS:
        for (medio, fin, ctrl, polo) in (("antebrazo", "mano", "ctrl_mano", "polo_codo"),
                                         ("tibia", "pie", "ctrl_pie", "polo_rodilla")):
            ik = pb["%s.%s" % (medio, lado)].constraints.new('IK')
            ik.name = "IK"
            ik.target = ob
            ik.subtarget = "%s.%s" % (ctrl, lado)
            ik.pole_target = ob
            ik.pole_subtarget = "%s.%s" % (polo, lado)
            ik.chain_count = 2
            ik.use_tail = True
            # el control vive en el tobillo: la IK busca su cabeza
            cr = pb["%s.%s" % (fin, lado)].constraints.new('COPY_ROTATION')
            cr.name = "rotacion_del_control"
            cr.target = ob
            cr.subtarget = "%s.%s" % (ctrl, lado)
    _ajustar_polos(ob)


def _ajustar_polos(ob):
    """Elige el ángulo de polo que deja la pata exactamente como en reposo."""
    pb = ob.pose.bones
    dl = bpy.context.view_layer
    for lado, _ in LADOS:
        for medio, sup in (("antebrazo", "humero"), ("tibia", "muslo")):
            hueso = pb["%s.%s" % (medio, lado)]
            ik = hueso.constraints["IK"]
            mejor = None
            candidatos = [g * 1.0 for g in range(-180, 180, 5)]
            for grados in candidatos + ["fino"]:
                if grados == "fino":
                    break
                ik.pole_angle = math.radians(grados)
                dl.update()
                err = sum(_desvio(pb[n]) for n in ("%s.%s" % (sup, lado), hueso.name))
                if mejor is None or err < mejor[0]:
                    mejor = (err, grados)
            base = mejor[1]
            for k in range(-50, 51):
                grados = base + k * 0.1
                ik.pole_angle = math.radians(grados)
                dl.update()
                err = sum(_desvio(pb[n]) for n in ("%s.%s" % (sup, lado), hueso.name))
                if err < mejor[0]:
                    mejor = (err, grados)
            ik.pole_angle = math.radians(mejor[1])
            dl.update()
            fallo = (rig_cola(hueso) - hueso.id_data.pose.bones[ik.subtarget].head).length
            print("polo %s.%s: %.1f° (desvío %.4f, punta a %.4f m del control)" % (medio, lado, mejor[1], mejor[0], fallo))
    dl.update()


def rig_cola(p):
    return p.tail


def _desvio(p):
    a = p.matrix.to_3x3().normalized()
    b = p.bone.matrix_local.to_3x3().normalized()
    return (a.to_quaternion().rotation_difference(b.to_quaternion())).angle


# ------------------------------------------------------------
#  PESOS
# ------------------------------------------------------------

def _ctx(objs, activo):
    return bpy.context.temp_override(object=activo, active_object=activo, selected_objects=objs,
                                     selected_editable_objects=objs)


def pesar_cuerpo(cuerpo, rig):
    arm = rig.data
    apagados = [b for b in arm.bones if b.use_deform and any(b.name.startswith(p) for p in SIN_PIEL)]
    for b in apagados:
        b.use_deform = False
    with _ctx([cuerpo, rig], rig):
        r = bpy.ops.object.parent_set(type='ARMATURE_AUTO')
    for b in apagados:
        b.use_deform = True
    print("pesos automáticos:", r, len(cuerpo.vertex_groups), "grupos")
    suavizar_pesos(cuerpo, pasadas=3)
    limitar_pesos(cuerpo)
    _masa_secundaria(cuerpo)


def _escribir_pesos(ob, W, nombres):
    for v in ob.data.vertices:
        for ge in list(v.groups):
            ob.vertex_groups[ge.group].remove([v.index])
    grupos = [_grupo(ob, n) for n in nombres]
    for gi, g in enumerate(grupos):
        col = W[:, gi]
        for vi in np.flatnonzero(col > 1e-4):
            g.add([int(vi)], float(col[vi]), 'REPLACE')


def suavizar_pesos(ob, pasadas=3, f=0.5):
    """Media con los vecinos: quita los escalones del pesado automático."""
    W, nombres = _pesos_de(ob)
    E = np.array([e.vertices for e in ob.data.edges], np.int64)
    grado = np.bincount(E.ravel(), minlength=len(W)).astype(np.float32)[:, None]
    for _ in range(pasadas):
        S = np.zeros_like(W)
        np.add.at(S, E[:, 0], W[E[:, 1]])
        np.add.at(S, E[:, 1], W[E[:, 0]])
        W = W * (1 - f) + f * S / np.maximum(grado, 1)
    _escribir_pesos(ob, W, nombres)


def limitar_pesos(ob, maximo=4):
    """Godot usa 4 huesos por vértice: se quedan los 4 mayores y suman 1."""
    W, nombres = _pesos_de(ob)
    if W.shape[1] > maximo:
        corte = -np.sort(-W, axis=1)[:, maximo - 1:maximo]
        W = np.where(W >= corte, W, 0)
    W = np.where(W < 0.01, 0, W)
    W /= np.maximum(W.sum(1, keepdims=True), 1e-6)
    _escribir_pesos(ob, W, nombres)


def _grupo(ob, nombre):
    return ob.vertex_groups.get(nombre) or ob.vertex_groups.new(name=nombre)


def _masa_secundaria(cuerpo):
    """Joroba y panza: una parte del peso pasa a su hueso de muelle, así el
    juego puede hacerlas temblar al trotar sin tocar la animación."""
    zonas = (("joroba", Vector((0, 0.9, 3.0)), 0.6, 0.55),
             ("panza", Vector((0, -0.05, 1.45)), 0.75, 0.5))
    for nombre, c, r, maximo in zonas:
        g = _grupo(cuerpo, nombre)
        for v in cuerpo.data.vertices:
            d = (v.co - c).length
            w = maximo * max(0.0, 1 - d / r) ** 1.5
            if w < 0.02:
                continue
            for ge in v.groups:
                ge.weight *= (1 - w)
            g.add([v.index], w, 'REPLACE')
    limitar_pesos(cuerpo)


def pesar_mandibula(jaw, rig):
    """Delante es toda de la mandíbula; atrás se funde con cabeza y cuello."""
    gm, gc, gn = _grupo(jaw, "mandibula"), _grupo(jaw, "cabeza"), _grupo(jaw, "cuello_2")
    for v in jaw.data.vertices:
        y = v.co.y
        m = min(max((y - 2.72) / 0.22, 0.0), 1.0)
        atras = min(max((2.75 - y) / 0.2, 0.0), 1.0)
        gm.add([v.index], m, 'REPLACE')
        gc.add([v.index], (1 - m) * (1 - atras), 'REPLACE')
        gn.add([v.index], (1 - m) * atras, 'REPLACE')
    jaw.parent = rig
    mod = jaw.modifiers.new("rig", 'ARMATURE')
    mod.object = rig
    limitar_pesos(jaw)


def rigido(ob, rig, hueso):
    ob.parent = rig
    g = _grupo(ob, hueso)
    g.add([v.index for v in ob.data.vertices], 1.0, 'REPLACE')
    m = ob.modifiers.new("rig", 'ARMATURE')
    m.object = rig


def _pesos_de(ob):
    """Matriz (n_vertices, n_grupos) con los pesos y la lista de nombres."""
    nombres = [g.name for g in ob.vertex_groups]
    W = np.zeros((len(ob.data.vertices), len(nombres)), np.float32)
    for v in ob.data.vertices:
        for ge in v.groups:
            W[v.index, ge.group] = ge.weight
    return W, nombres


def pesar_pelo(pelo, cuerpo, rig, puntos_por_tarjeta):
    """Cada tarjeta toma los pesos de la piel en su raíz (toda la tarjeta, para
    que no se estire); las largas del faldón y la barba pasan hacia la punta a
    su hueso de muelle."""
    me = cuerpo.data
    me.calc_loop_triangles()
    V = [v.co.copy() for v in me.vertices]
    T = [tuple(t.vertices) for t in me.loop_triangles]
    bvh = BVHTree.FromPolygons(V, T)
    W, nombres = _pesos_de(cuerpo)
    grupos = {n: _grupo(pelo, n) for n in nombres}
    for extra in ("faldon_del.L", "faldon_med.L", "faldon_tra.L",
                  "faldon_del.R", "faldon_med.R", "faldon_tra.R", "barba"):
        grupos[extra] = _grupo(pelo, extra)
    pv = pelo.data.vertices
    n_tarj = len(pv) // puntos_por_tarjeta
    for k in range(n_tarj):
        i0 = k * puntos_por_tarjeta
        raiz = (pv[i0].co + pv[i0 + 1].co) * 0.5
        punta = (pv[i0 + puntos_por_tarjeta - 2].co + pv[i0 + puntos_por_tarjeta - 1].co) * 0.5
        loc, _, tri, _ = bvh.find_nearest(raiz)
        a, b, c = (V[j] for j in T[tri])
        bary = _baricentricas(loc, a, b, c)
        w = sum(W[T[tri][j]] * bary[j] for j in range(3))
        largo = (punta - raiz).length
        muelle = None
        if largo > 0.45 and raiz.z < 2.15 and abs(raiz.y) < 1.7 and raiz.y < 1.8:
            parte = "del" if raiz.y > 0.45 else ("med" if raiz.y > -0.45 else "tra")
            muelle = "faldon_%s.%s" % (parte, "L" if raiz.x > 0 else "R")
        elif largo > 0.4 and raiz.y > 2.2 and raiz.z < 2.3:
            muelle = "barba"
        for j in range(puntos_por_tarjeta):
            t = (j // 2) / (puntos_por_tarjeta // 2 - 1)
            f = 0.85 * t if muelle else 0.0
            idx = i0 + j
            for gi in np.flatnonzero(w > 0.01):
                grupos[nombres[gi]].add([idx], float(w[gi]) * (1 - f), 'REPLACE')
            if muelle:
                grupos[muelle].add([idx], f, 'REPLACE')
    pelo.parent = rig
    m = pelo.modifiers.new("rig", 'ARMATURE')
    m.object = rig
    limitar_pesos(pelo)


def _baricentricas(p, a, b, c):
    v0, v1, v2 = b - a, c - a, p - a
    d00, d01, d11 = v0.dot(v0), v0.dot(v1), v1.dot(v1)
    d20, d21 = v2.dot(v0), v2.dot(v1)
    den = d00 * d11 - d01 * d01
    if abs(den) < 1e-12:
        return (1.0, 0.0, 0.0)
    v = (d11 * d20 - d01 * d21) / den
    w = (d00 * d21 - d01 * d20) / den
    return (1 - v - w, v, w)


# ------------------------------------------------------------
#  PÁRPADOS: casquetes que tapan el ojo al girar (la malla de la cara es
#  demasiado gruesa para cerrar el ojo con la propia piel)
# ------------------------------------------------------------

def parpados(rig, material):
    import bmesh
    obs = []
    for lado, s in LADOS:
        centro = Vector((0.445 * s, 2.98, 2.42))
        # el ojo mira de lado: los párpados giran sobre el eje delante-atrás (Y);
        # en reposo el superior deja la pupila al aire subiendo 55°, el inferior baja 70°
        for cual, abierto in (("sup", -55 * s), ("inf", 70 * s)):
            me = bpy.data.meshes.new("parpado_%s.%s" % (cual, lado))
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=12, radius=0.056)
            # medio casquete: arriba para el superior, abajo para el inferior
            quitar = [v for v in bm.verts if (v.co.z < -1e-4 if cual == "sup" else v.co.z > 1e-4)]
            bmesh.ops.delete(bm, geom=quitar, context='VERTS')
            # girado hacia atrás para que en reposo el ojo quede abierto
            rot = Matrix.Rotation(math.radians(abierto), 4, 'Y')
            bmesh.ops.transform(bm, matrix=rot, verts=bm.verts)
            bmesh.ops.translate(bm, vec=centro, verts=bm.verts)
            bm.to_mesh(me)
            bm.free()
            for p in me.polygons:
                p.use_smooth = True
            me.materials.append(material)
            ob = bpy.data.objects.new("yermon_" + me.name, me)
            bpy.context.scene.collection.objects.link(ob)
            rigido(ob, rig, "parpado_%s.%s" % (cual, lado))
            obs.append(ob)
    return obs


# ------------------------------------------------------------
#  BANCO DE POSES EXTREMAS
# ------------------------------------------------------------

def _rot(p, x=0.0, y=0.0, z=0.0):
    p.rotation_mode = 'XYZ'
    p.rotation_euler = (math.radians(x), math.radians(y), math.radians(z))


def parpadeo(pb, lado, s, cierre):
    """cierre 0 = abierto, 1 = cerrado (se juntan a 20° bajo el ecuador)."""
    _rot(pb["parpado_sup." + lado], y=75 * s * cierre)
    _rot(pb["parpado_inf." + lado], y=-50 * s * cierre)


def descanso(rig):
    for p in rig.pose.bones:
        p.location = (0, 0, 0)
        p.rotation_mode = 'XYZ'
        p.rotation_euler = (0, 0, 0)
        p.scale = (1, 1, 1)


def poses():
    """Cada pose: (nombre, función que la aplica). Ángulos en el marco local:
    X dobla (positivo = hacia abajo/delante según el hueso)."""
    def pastar(r):
        pb = r.pose.bones
        _rot(pb["cuello_1"], x=-28); _rot(pb["cuello_2"], x=-30); _rot(pb["cabeza"], x=-15)
        _rot(pb["mandibula"], x=-12)

    def mirar_lado(r):
        pb = r.pose.bones
        _rot(pb["cuello_1"], z=22); _rot(pb["cuello_2"], z=25); _rot(pb["cabeza"], z=20, y=-10)
        _rot(pb["oreja.L"], z=30)
        for lado, s in LADOS:
            parpadeo(pb, lado, s, 0.5)

    def bramido(r):
        pb = r.pose.bones
        _rot(pb["cuello_1"], x=15); _rot(pb["cuello_2"], x=18); _rot(pb["cabeza"], x=20)
        _rot(pb["mandibula"], x=-30); _rot(pb["nariz"], x=-15)
        _rot(pb["cola_1"], x=25); _rot(pb["cola_2"], x=20)

    def paso_largo(r):
        pb = r.pose.bones
        _mover_control(r, "ctrl_mano.L", (0, 0.75, 0.55), x=-35)
        _mover_control(r, "ctrl_pie.R", (0, -0.7, 0.25), x=30)
        _rot(pb["columna_1"], z=-4); _rot(pb["columna_3"], z=5)

    def encabritado(r):
        pb = r.pose.bones
        pb["cadera"].location = (0, 0, 0)
        _rot(pb["columna_1"], x=8); _rot(pb["columna_2"], x=8); _rot(pb["columna_3"], x=6)
        _mover_control(r, "ctrl_mano.L", (0, 0.35, 0.9), x=-60)
        _mover_control(r, "ctrl_mano.R", (0, 0.2, 0.6), x=-45)
        _rot(pb["cola_1"], x=-20); _rot(pb["cola_2"], x=-20); _rot(pb["cola_3"], x=-25)

    def tumbado(r):
        pb = r.pose.bones
        _mover_cuerpo(r, -1.1)
        for lado in ("L", "R"):
            _mover_control(r, "ctrl_mano." + lado, (0, 0.55, 0.0), x=-80)
            _mover_control(r, "ctrl_pie." + lado, (0, 0.6, 0.0), x=70)
        _rot(pb["cuello_1"], x=-12); _rot(pb["cabeza"], x=10)
        _rot(pb["cola_1"], x=10); _rot(pb["cola_2"], x=15)

    def torcido(r):
        pb = r.pose.bones
        for n in ("columna_1", "columna_2", "columna_3"):
            _rot(pb[n], z=12, y=6)
        _rot(pb["cuello_1"], z=15); _rot(pb["cola_1"], z=-30); _rot(pb["cola_2"], z=-30); _rot(pb["cola_3"], z=-25)

    def cara(r):
        pb = r.pose.bones
        for lado, s in LADOS:
            parpadeo(pb, lado, s, 1.0)
            _rot(pb["oreja." + lado], x=25)
        _rot(pb["mandibula"], x=-28)
        _rot(pb["nariz"], x=-12)
        _rot(pb["cabeza"], x=12)

    return [("cara", cara), ("pastar", pastar), ("mirar_lado", mirar_lado), ("bramido", bramido),
            ("paso_largo", paso_largo), ("encabritado", encabritado), ("tumbado", tumbado),
            ("torcido", torcido)]


def _mover_control(rig, nombre, delta_mundo, x=0.0):
    """Mueve un control en coordenadas del mundo y le da un giro de punta (X)."""
    p = rig.pose.bones[nombre]
    m = p.bone.matrix_local.to_3x3()
    p.location = m.inverted() @ Vector(delta_mundo)
    _rot(p, x=x)


def _mover_cuerpo(rig, dz):
    """Baja la cadera; columna y patas delanteras cuelgan de ella."""
    p = rig.pose.bones["cadera"]
    m = p.bone.matrix_local.to_3x3()
    p.location = m.inverted() @ Vector((0, 0, dz))
