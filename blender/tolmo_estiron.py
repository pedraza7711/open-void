# ============================================================
#  Medidor de deformación del tolmo: cuánto se estira o se aplasta cada arista
#  de la piel en una pose respecto al reposo, y qué huesos mandan donde peor
#  sale. Se usa sobre el tolmo ya montado (tolmo.py con "rig"):
#     ns = {}; exec(open(ruta).read(), ns); ns["medir"]("lanzar")
# ============================================================

import bpy, sys, os
import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import tolmo_rig
importlib.reload(tolmo_rig)


def _malla(ob):
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = ev.to_mesh()
    co = np.empty(len(me.vertices) * 3, np.float32)
    me.vertices.foreach_get("co", co)
    ev.to_mesh_clear()
    return co.reshape(-1, 3)


def medir(pose, zona=None, umbral=1.45):
    """Devuelve las zonas que más se estiran (ratio > umbral) o aplastan (< 1/umbral) en la pose:
    centro, número de aristas, peor ratio y los tres huesos que más pesan allí."""
    cu = bpy.data.objects["tolmo_cuerpo"]
    rig = bpy.data.objects["tolmo_rig"]
    E = np.array([e.vertices for e in cu.data.edges], np.int64)
    tolmo_rig.descanso(rig)
    bpy.context.view_layer.update()
    A = _malla(cu)
    dict(tolmo_rig.poses())[pose](rig)
    bpy.context.view_layer.update()
    B = _malla(cu)
    la = np.linalg.norm(A[E[:, 0]] - A[E[:, 1]], axis=1)
    lb = np.linalg.norm(B[E[:, 0]] - B[E[:, 1]], axis=1)
    r = lb / np.maximum(la, 1e-6)
    malo = (r > umbral) | (r < 1 / umbral)
    mid = (A[E[:, 0]] + A[E[:, 1]]) * 0.5
    if zona is not None:
        c, rad = np.array(zona[0], np.float32), zona[1]
        malo &= np.linalg.norm(mid - c, axis=1) < rad
    # agrupar por celdas de 0,6 m
    celdas = {}
    for i in np.flatnonzero(malo):
        k = tuple(np.floor(mid[i] / 0.6).astype(int))
        celdas.setdefault(k, []).append(i)
    nombres = [g.name for g in cu.vertex_groups]
    W = np.zeros((len(cu.data.vertices), len(nombres)), np.float32)
    for v in cu.data.vertices:
        for g in v.groups:
            W[v.index, g.group] = g.weight
    out = []
    for k, ids in sorted(celdas.items(), key=lambda kv: -len(kv[1]))[:12]:
        vs = np.unique(E[ids].ravel())
        w = W[vs].mean(0)
        top = [(nombres[j], round(float(w[j]), 2)) for j in np.argsort(-w)[:3]]
        peor = r[ids]
        out.append({"centro": [round(float(x), 1) for x in mid[ids].mean(0)], "aristas": len(ids),
                    "max": round(float(peor.max()), 2), "min": round(float(peor.min()), 2), "huesos": top})
    tolmo_rig.descanso(rig)
    bpy.context.view_layer.update()
    return {"pose": pose, "malas": int(malo.sum()), "zonas": out}


def peores(pose, zona, n=12):
    """Las n aristas que más cambian de largo en la zona, con los pesos de sus dos vértices."""
    cu = bpy.data.objects["tolmo_cuerpo"]
    rig = bpy.data.objects["tolmo_rig"]
    E = np.array([e.vertices for e in cu.data.edges], np.int64)
    tolmo_rig.descanso(rig)
    bpy.context.view_layer.update()
    A = _malla(cu)
    dict(tolmo_rig.poses())[pose](rig)
    bpy.context.view_layer.update()
    B = _malla(cu)
    la = np.linalg.norm(A[E[:, 0]] - A[E[:, 1]], axis=1)
    lb = np.linalg.norm(B[E[:, 0]] - B[E[:, 1]], axis=1)
    r = lb / np.maximum(la, 1e-6)
    mid = (A[E[:, 0]] + A[E[:, 1]]) * 0.5
    c, rad = np.array(zona[0], np.float32), zona[1]
    dentro = np.linalg.norm(mid - c, axis=1) < rad
    orden = np.argsort(-np.abs(np.log(np.maximum(r, 1e-6))) * dentro)[:n]
    nombres = [g.name for g in cu.vertex_groups]

    def pesos(i):
        v = cu.data.vertices[int(i)]
        return sorted([(nombres[g.group], round(g.weight, 2)) for g in v.groups], key=lambda t: -t[1])[:3]
    out = []
    for k in orden:
        a, b = E[k]
        out.append({"ratio": round(float(r[k]), 2), "largo": round(float(la[k]), 3),
                    "a": [round(float(x), 2) for x in A[a]], "pa": pesos(a),
                    "b": [round(float(x), 2) for x in A[b]], "pb": pesos(b)})
    tolmo_rig.descanso(rig)
    bpy.context.view_layer.update()
    return out


def volteadas(pose, zona=None):
    """Caras que en la pose miran al revés que su entorno (la piel se dobla sobre sí misma): la
    normal de la cara contra la media de las normales de sus vértices."""
    cu = bpy.data.objects["tolmo_cuerpo"]
    rig = bpy.data.objects["tolmo_rig"]
    F = np.array([list(p.vertices)[:3] for p in cu.data.polygons], np.int64)
    tolmo_rig.descanso(rig)
    bpy.context.view_layer.update()
    A, _ = tolmo_rig._evaluada(cu)
    dict(tolmo_rig.poses())[pose](rig)
    bpy.context.view_layer.update()
    B, NB = tolmo_rig._evaluada(cu)
    tolmo_rig.descanso(rig)
    bpy.context.view_layer.update()
    fn = np.cross(B[F[:, 1]] - B[F[:, 0]], B[F[:, 2]] - B[F[:, 0]])
    vn = NB[F].sum(1)
    mal = np.sum(fn * vn, axis=1) < 0
    c = A[F].mean(1)
    if zona is not None:
        mal &= np.linalg.norm(c - np.array(zona[0], np.float32), axis=1) < zona[1]
    return {"pose": pose, "volteadas": int(mal.sum()), "muestra": [[round(float(x), 2) for x in q] for q in c[mal][:8]]}
