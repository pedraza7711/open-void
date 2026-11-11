# KIT DE LAS CUEVAS: las piezas con que el servidor monta, de una semilla, cada cueva de un planeta:
# la BOCA en una ladera (peñasco con la entrada y un tramo de túnel que acaba en la oscuridad, donde
# se pasa al interior), los TRAMOS que encajan entre sí, una SALA de paso y la GUARIDA del tolmo
# (blender/tolmo.py) con el COFRE. Prefijo cu_ (cv_ es de la vivienda):
#   client/assets/cuevas/cu_<pieza>.glb  +  kit.json  (copia en server/cuevas_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_cuevas_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()      # o ns["construye_todo"](["cu_recto", ...]), ns["fotos"](), ns["montaje"]()
#   Sin ventana:
#     E:/BLENDER/blender.exe -b --python tools/blender_cuevas_kit.py -- [fotos] [montaje]
#
# COORDENADAS: se modela en ejes de Blender (Z arriba) y el glTF pasa a los de Godot: +Y de Blender
# es -Z de Godot. Metros.
#   - Tramos y salas: la ENTRADA es el portal en y=0 (suelo en z=0, centro en x=0) y se avanza hacia
#     +Y. Cada pieza declara sus SALIDAS (posición del portal y rumbo) en ejes de Godot.
#   - La boca: la entrada mira a +Y (en Godot, a -Z, como todas las piezas) y el túnel se mete
#     hacia -Y en la roca; la parte de abajo se entierra 3 m para asentarse en una ladera.
#
# EL PORTAL ES SIEMPRE EL MISMO: suelo plano de 4,3 m de ancho y bóveda de 4,5 m. El ruido de la
# roca se apaga en los 2 m junto a cada portal, así dos piezas cualesquiera casan sin costura.
#
# LA ROCA es la superficie de un campo de distancias (yermon_sdf.Campo): el aire es negativo. Las
# normales miran al aire. Un solo material "cu_roca" y el color va en el color de vértice "Col"
# (estratos, suelo polvoriento, chorreones húmedos); el cliente le pone un sombreador triplanar
# teñido según el bioma.
#
# ANCLAS (en ejes de Godot): luz [x,y,z,r,g,b,alcance], cofre [x,y,z,yaw], tolmo [x,y,z,yaw],
# piedra [x,y,z] (lo que el tolmo coge para lanzar), umbral [x,y,z] (donde la boca pasa al interior).

import bpy
import bmesh
import json
import math
import os
import random
import sys

import numpy as np
from mathutils import Vector, Matrix

RAIZ = r"E:\naves mmo"
sys.path.insert(0, os.path.join(RAIZ, "blender"))
import importlib
import yermon_sdf
importlib.reload(yermon_sdf)
from yermon_sdf import Campo

SALIDA = os.path.join(RAIZ, "client", "assets", "cuevas")
SERVIDOR = os.path.join(RAIZ, "server", "cuevas_kit.json")
FOTOS = os.path.join(RAIZ, "_fotos_cuevas")

PORTAL_ANCHO = 2.6      # semieje horizontal de la bóveda
PORTAL_ALTO = 2.9       # semieje vertical
PORTAL_ZC = 1.6         # altura del centro de la bóveda sobre el suelo
APAGA = 2.0             # metros junto al portal sin ruido

SALIDAS = {}
ANCLAS = {}
CAJAS = {}       # caja que ocupa cada pieza (para que el generador no las cruce): [x0,x1,y0,y1,z0,z1] Godot
CARAS = {}


def godot(x, y, z):
    """Blender -> Godot."""
    return [round(x, 3), round(z, 3), round(-y, 3)]


# ============================================================ ruido en numpy

def _hash3(ix, iy, iz, semilla):
    h = (ix * 73856093) ^ (iy * 19349663) ^ (iz * 83492791) ^ (semilla * 2654435761)
    h = (h ^ (h >> 13)) * 1274126177
    h = h ^ (h >> 16)
    return (h & 0xFFFF).astype(np.float32) / 65535.0 * 2.0 - 1.0


def ruido(P, escala, semilla):
    """Ruido de valor trilineal suave, en [-1, 1]."""
    Q = P / escala
    I = np.floor(Q).astype(np.int64)
    F = Q - I
    F = F * F * (3 - 2 * F)
    tot = 0.0
    for dx in (0, 1):
        for dy in (0, 1):
            for dz in (0, 1):
                w = (F[:, 0] if dx else 1 - F[:, 0]) * (F[:, 1] if dy else 1 - F[:, 1]) * (F[:, 2] if dz else 1 - F[:, 2])
                tot = tot + w * _hash3(I[:, 0] + dx, I[:, 1] + dy, I[:, 2] + dz, semilla)
    return tot


def fbm(P, escala, semilla, octavas=3):
    tot = 0.0
    a = 1.0
    norma = 0.0
    for o in range(octavas):
        tot = tot + a * ruido(P, escala, semilla + o * 101)
        norma += a
        a *= 0.5
        escala *= 0.5
    return tot / norma


# ============================================================ piezas del campo

def d_galeria(P, camino, ancho=PORTAL_ANCHO, alto=PORTAL_ALTO, zc=PORTAL_ZC, estrecho=None):
    """Distancia (aire negativo) a una galería que sigue `camino` [(x, y, suelo_z), ...]: sección de
    bóveda elíptica con el suelo plano a la cota del camino. `estrecho(t)` (t en [0,1] a lo largo)
    devuelve el factor de ancho y alto."""
    pts = [np.array(p, np.float32) for p in camino]
    largos = [float(np.linalg.norm((pts[i + 1] - pts[i])[:2])) for i in range(len(pts) - 1)]
    total = sum(largos)
    mejor = np.full(len(P), 1e3, np.float32)
    suelo = np.zeros(len(P), np.float32)
    acum = 0.0
    for i in range(len(pts) - 1):
        a, b = pts[i], pts[i + 1]
        ab = (b - a)[:2]
        L2 = float(ab @ ab)
        t = np.clip(((P[:, :2] - a[:2]) @ ab) / L2, 0, 1)
        cx = a[0] + t * ab[0]
        cy = a[1] + t * ab[1]
        cz = a[2] + t * (b[2] - a[2])
        dh = np.hypot(P[:, 0] - cx, P[:, 1] - cy)
        f = np.ones(len(P), np.float32)
        if estrecho is not None:
            f = estrecho((acum + t * largos[i]) / total)
        rx = ancho * f
        rz = alto * (0.55 + 0.45 * f)
        dz = P[:, 2] - (cz + zc * (0.6 + 0.4 * f))
        d = (np.sqrt((dh / rx) ** 2 + (dz / rz) ** 2) - 1.0) * np.minimum(rx, rz)
        d = np.maximum(d, cz - P[:, 2])           # suelo plano
        menor = d < mejor
        mejor = np.where(menor, d, mejor)
        suelo = np.where(menor, cz, suelo)
        acum += largos[i]
    return mejor, suelo


def smin(a, b, k):
    h = np.clip(0.5 + 0.5 * (b - a) / k, 0, 1)
    return b + (a - b) * h - k * h * (1 - h)


def smax(a, b, k):
    return -smin(-a, -b, k)


def d_elipse(P, c, r, rot_z=0.0):
    q = P - np.array(c, np.float32)
    if rot_z:
        ca, sa = math.cos(math.radians(rot_z)), math.sin(math.radians(rot_z))
        q = np.stack([q[:, 0] * ca + q[:, 1] * sa, -q[:, 0] * sa + q[:, 1] * ca, q[:, 2]], 1)
    r = np.array(r, np.float32)
    k0 = np.linalg.norm(q / r, axis=1)
    k1 = np.linalg.norm(q / (r * r), axis=1)
    fuera = k0 * (k0 - 1.0) / np.maximum(k1, 1e-6)
    return np.where(k0 < 1.0, (k0 - 1.0) * float(r.min()), fuera)


def d_columna(P, x, y, r0, r1, z0, z1):
    """Columna de roca (sólido positivo dentro): cono vertical."""
    t = np.clip((P[:, 2] - z0) / (z1 - z0), 0, 1)
    r = r0 + (r1 - r0) * t
    return np.hypot(P[:, 0] - x, P[:, 1] - y) - r


def amortigua_portales(P, portales):
    """Factor del ruido: 0 junto a cada portal (plano por un punto con su normal), 1 lejos."""
    f = np.ones(len(P), np.float32)
    for (o, n) in portales:
        d = np.abs((P - np.array(o, np.float32)) @ np.array(n, np.float32))
        f = np.minimum(f, np.clip(d / APAGA, 0, 1) ** 1.5)
    return f


def rugosa(c, amp, semilla, portales=(), escala=2.2, mas_suelo=0.35):
    """La roca no es lisa: fbm en la distancia (menos en el suelo, que hay que pisarlo)."""
    f = amortigua_portales(c.P, portales)
    n = fbm(c.P, escala, semilla, 3) * amp
    # crestas: el valor absoluto del ruido da aristas, como roca partida
    n = n + (np.abs(ruido(c.P, escala * 0.45, semilla + 7)) - 0.35) * amp * 0.5
    # estratos: repisas horizontales que se marcan en las paredes
    n = n + ((c.P[:, 2] * 0.9 + ruido(c.P, 4.0, semilla + 9) * 0.6) % 1.0 - 0.5) * amp * 0.22
    c.d = c.d + n * f


# ============================================================ malla y color

def _corta(ob, portales):
    """Corta la malla por el plano de cada portal (se modela con margen y se recorta aquí)."""
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for (o, n) in portales:
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=Vector(o), plane_no=Vector(n), clear_outer=True)
    bm.to_mesh(ob.data)
    bm.free()


def _relaja(ob, pasos=2):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for _ in range(pasos):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(ob.data)
    bm.free()


def _decima(ob, ratio):
    if ratio >= 1.0:
        return
    mod = ob.modifiers.new("dec", 'DECIMATE')
    mod.ratio = ratio
    with bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob], selected_editable_objects=[ob]):
        bpy.ops.object.modifier_apply(modifier=mod.name)


def _mat_roca():
    m = bpy.data.materials.get("cu_roca")
    if m:
        return m
    m = bpy.data.materials.new("cu_roca")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    col = nt.nodes.new("ShaderNodeVertexColor")
    col.layer_name = "Col"
    ruido_ = nt.nodes.new("ShaderNodeTexNoise")
    ruido_.inputs["Scale"].default_value = 0.6
    ruido_.inputs["Detail"].default_value = 10.0
    rampa = nt.nodes.new("ShaderNodeValToRGB")
    rampa.color_ramp.elements[0].position = 0.35
    rampa.color_ramp.elements[0].color = (0.6, 0.6, 0.6, 1)
    rampa.color_ramp.elements[1].position = 0.65
    rampa.color_ramp.elements[1].color = (1.1, 1.1, 1.1, 1)
    nt.links.new(ruido_.outputs["Fac"], rampa.inputs["Fac"])
    mez = nt.nodes.new("ShaderNodeMix")
    mez.data_type = 'RGBA'
    mez.blend_type = 'MULTIPLY'
    mez.inputs["Factor"].default_value = 1.0
    nt.links.new(col.outputs["Color"], mez.inputs[6])
    nt.links.new(rampa.outputs["Color"], mez.inputs[7])
    nt.links.new(mez.outputs[2], b.inputs["Base Color"])
    vor = nt.nodes.new("ShaderNodeTexVoronoi")
    vor.inputs["Scale"].default_value = 1.8
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.5
    nt.links.new(vor.outputs["Distance"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    b.inputs["Roughness"].default_value = 0.9
    m.use_backface_culling = True
    return m


ROCA_BASE = np.array((0.11, 0.1, 0.088), np.float32)     # lineal
ROCA_CLARA = np.array((0.21, 0.19, 0.165), np.float32)
ROCA_OSCURA = np.array((0.035, 0.032, 0.03), np.float32)
POLVO = np.array((0.14, 0.125, 0.105), np.float32)


def colorea(ob, semilla, suelo_z=None):
    """Color de vértice: estratos inclinados, suelo de polvo, chorreones oscuros en las paredes."""
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("co", co)
    co = co.reshape(-1, 3)
    nor = np.empty(n * 3, np.float32)
    me.vertices.foreach_get("normal", nor)
    nor = nor.reshape(-1, 3)
    estrato = np.sin(co[:, 2] * 2.3 + co[:, 0] * 0.25 + fbm(co, 3.0, semilla, 2) * 2.0) * 0.5 + 0.5
    c = ROCA_BASE[None, :] * (1 - estrato[:, None] * 0.45) + ROCA_CLARA[None, :] * (estrato[:, None] * 0.45)
    # chorreones: oscuros donde la pared es vertical, en franjas
    vertical = 1.0 - np.abs(nor[:, 2])
    chorro = np.clip(ruido(co * np.array((1.0, 1.0, 0.12), np.float32), 0.9, semilla + 3) * 1.6, 0, 1) * vertical
    c = c * (1 - chorro[:, None] * 0.55) + ROCA_OSCURA[None, :] * (chorro[:, None] * 0.55)
    # el suelo, de polvo (la normal mira arriba, es decir, al aire de encima)
    pisa = np.clip((nor[:, 2] - 0.55) / 0.35, 0, 1)
    c = c * (1 - pisa[:, None]) + POLVO[None, :] * pisa[:, None]
    # los huecos se oscurecen un poco (falsa oclusión por la curvatura del ruido fino)
    hueco = np.clip(fbm(co, 0.8, semilla + 11, 2) * 1.4, -1, 1) * 0.12
    c = np.clip(c * (1.0 + hueco[:, None]), 0, 1)
    col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    rgba = np.concatenate([c, np.ones((n, 1), np.float32)], 1)
    col.data.foreach_set("color", rgba.ravel())
    me.color_attributes.active_color = col
    me.materials.clear()
    me.materials.append(_mat_roca())


def malla_roca(nombre, c, portales, semilla, invertir=True, relaja=2, decima=1.0):
    ob = c.malla(nombre)
    from_big = len(ob.data.vertices)
    # quitar restos sueltos
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    vistos = set(); islas = []
    for v in bm.verts:
        if v in vistos:
            continue
        pila = [v]; isla = [v]; vistos.add(v)
        while pila:
            x = pila.pop()
            for e in x.link_edges:
                o = e.other_vert(x)
                if o not in vistos:
                    vistos.add(o); pila.append(o); isla.append(o)
        islas.append(isla)
    islas.sort(key=len)
    bmesh.ops.delete(bm, geom=[v for i in islas[:-1] for v in i], context='VERTS')
    if invertir:
        bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(ob.data)
    bm.free()
    _relaja(ob, relaja)
    _corta(ob, portales)
    _decima(ob, decima)
    # el corte y la decimación dejan caras de área nula: fuera (el glTF las da por malla inválida)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.dissolve_degenerate(bm, dist=0.002, edges=bm.edges)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.002)
    bm.to_mesh(ob.data)
    bm.free()
    ob.data.validate()
    for p in ob.data.polygons:
        p.use_smooth = False      # facetas: roca partida, el estilo low-poly del juego
    ob.data.update()
    colorea(ob, semilla)
    return ob


# ============================================================ tramos

MARGEN = 1.0   # se modela 1 m más allá de cada portal y se recorta


def _salida(nombre, x, y, z, rumbo):
    """rumbo: grados que gira el avance (positivo a la izquierda, como el yaw de Godot)."""
    SALIDAS.setdefault(nombre, []).append(godot(x, y, z) + [round(rumbo, 2)])


def _caja(nombre, x0, x1, y0, y1, z0, z1):
    a = godot(x0, y0, z0)
    b = godot(x1, y1, z1)
    CAJAS[nombre] = [min(a[0], b[0]), max(a[0], b[0]), min(a[1], b[1]), max(a[1], b[1]), min(a[2], b[2]), max(a[2], b[2])]


def _ancla(nombre, tipo, *vals):
    ANCLAS.setdefault(nombre, []).append([tipo] + [round(v, 3) if isinstance(v, float) else v for v in vals])


def _galeria_pieza(nombre, camino, semilla, estrecho=None, amp=0.55, lo=None, hi=None, h=0.26, rumbo=0.0):
    """Un tramo de galería entre la entrada (y=0, hacia +Y) y su salida (último punto del camino,
    con el rumbo dado). Junto a cada portal la galería va recta 2 m por su eje, para que el portal
    quede perpendicular y case con la pieza siguiente."""
    a = Vector(camino[0]); b = Vector(camino[-1])
    r = math.radians(rumbo)
    dir_fin = Vector((-math.sin(r), math.cos(r), 0.0))
    medio = [p for p in camino[1:-1] if (Vector(p) - a).length > 2.4 and (Vector(p) - b).length > 2.4]
    cam = ([(a.x, a.y - MARGEN, a.z), tuple(a), (a.x, a.y + 2.0, a.z)] + medio +
           [tuple(b - dir_fin * 2.0), tuple(b), tuple(b + dir_fin * MARGEN)])
    xs = [p[0] for p in cam]; ys = [p[1] for p in cam]; zs = [p[2] for p in cam]
    lo = lo or (min(xs) - 4.5, min(ys) - 0.5, min(zs) - 1.0)
    hi = hi or (max(xs) + 4.5, max(ys) + 0.5, max(zs) + 6.5)
    c = Campo(lo, hi, h)
    d, _ = d_galeria(c.P, cam, estrecho=estrecho)
    # rocalla caída junto a las paredes y estalactitas cortas, lejos de los portales
    rnd = random.Random(semilla + 50)
    tramo = cam[2:-2]
    largo = sum((Vector(tramo[i + 1]) - Vector(tramo[i])).length for i in range(len(tramo) - 1))
    for i in range(int(largo / 1.6)):
        t = rnd.uniform(0.0, 1.0)
        # punto del camino a la fracción t
        acum, objetivo = 0.0, t * largo
        for j in range(len(tramo) - 1):
            p0, p1 = Vector(tramo[j]), Vector(tramo[j + 1])
            L = (p1 - p0).length
            if acum + L >= objetivo or j == len(tramo) - 2:
                q = p0 + (p1 - p0) * min(1.0, (objetivo - acum) / max(L, 1e-6))
                dirr = (p1 - p0).normalized()
                break
            acum += L
        if (q - a).length < APAGA + 0.6 or (q - b).length < APAGA + 0.6:
            continue
        lado = Vector((dirr.y, -dirr.x, 0)) * rnd.choice((-1, 1))
        if rnd.random() < 0.65:
            r = rnd.uniform(0.25, 0.7)
            pc = q + lado * rnd.uniform(1.4, 2.0)
            d = smax(d, -d_elipse(c.P, (pc.x, pc.y, q.z + r * 0.15), (r * 1.3, r, r * 0.75), rot_z=rnd.uniform(0, 180)), 0.2)
        else:
            pc = q + lado * rnd.uniform(0.0, 1.2)
            techo = q.z + PORTAL_ZC + PORTAL_ALTO * 0.85
            d = smax(d, -d_columna(c.P, pc.x, pc.y, 0.04, rnd.uniform(0.15, 0.32), techo - rnd.uniform(0.5, 1.3), techo + 2), 0.15)
    c.d = d
    portales = [((a.x, a.y, a.z), (0, 1, 0)), (tuple(b), tuple(dir_fin))]
    rugosa(c, amp, semilla, portales)
    corta = [((a.x, a.y, a.z), (0, -1, 0)), (tuple(b), tuple(dir_fin))]
    ob = malla_roca(nombre, c, corta, semilla)
    _salida(nombre, b.x, b.y, b.z, rumbo)
    _caja(nombre, lo[0] + 1.5, hi[0] - 1.5, max(lo[1], 0.0), hi[1], lo[2], hi[2])
    return ob


def cu_recto():
    ob = _galeria_pieza("cu_recto", [(0, 0, 0), (0.4, 6, 0), (0, 12, 0)], 101)
    _ancla("cu_recto", "charco", *godot(0.6, 7.0, 0.02), 0.0)
    return ob


def _arco(angulo, radio, pasos=6, baja=0.0):
    """Camino en arco que gira `angulo` grados (positivo, a la izquierda)."""
    pts = []
    s = 1 if angulo > 0 else -1
    for i in range(pasos + 1):
        t = i / pasos
        a = math.radians(abs(angulo)) * t
        x = -s * radio * (1 - math.cos(a))
        y = radio * math.sin(a)
        pts.append((x, y, -baja * t))
    return pts


def cu_curva_i():
    return _galeria_pieza("cu_curva_i", _arco(45, 14), 102, rumbo=45.0)


def cu_curva_d():
    return _galeria_pieza("cu_curva_d", _arco(-45, 14), 103, rumbo=-45.0)


def cu_bajada():
    pts = [(0, 0, 0), (0, 2.5, 0)]
    for i in range(1, 6):
        t = i / 5
        pts.append((math.sin(t * math.pi) * 0.8, 2.5 + t * 10, -4.0 * (t * t * (3 - 2 * t))))
    pts.append((0, 14.5, -4.0))
    return _galeria_pieza("cu_bajada", pts, 104)


def cu_estrecho():
    def f(t):
        return 1.0 - 0.42 * np.sin(np.clip((t - 0.12) / 0.76, 0, 1) * math.pi) ** 2
    return _galeria_pieza("cu_estrecho", [(0, 0, 0), (0.3, 5, 0), (-0.3, 10, 0)], 105, estrecho=f, amp=0.45)


# ============================================================ salas

def d_caja(P, c, b, r=0.0):
    q = np.abs(P - np.array(c, np.float32)) - (np.array(b, np.float32) - r)
    return np.linalg.norm(np.maximum(q, 0), axis=1) + np.minimum(q.max(1), 0) - r


def _sala(nombre, semilla, L, W, H, salidas, columnas, h=0.33, amp=0.9, decima=0.55, extra=None, libres=(),
          despues=None):
    """Sala abovedada de L de largo (en Y), W de ancho y H de alto, con la entrada en y=0 y las
    `salidas` [(x, y, rumbo)] en sus paredes. Las bocas son galerías cortas que entran en la sala."""
    lo = (-W / 2 - 6, -MARGEN - 0.5, -1.5)
    hi = (W / 2 + 6, L + 6, H + 3)
    c = Campo(lo, hi, h)
    rnd = random.Random(semilla)
    # la bóveda: varios elipsoides solapados, achatados abajo por el suelo
    d = d_elipse(c.P, (0, L * 0.5, H * 0.32), (W * 0.5, L * 0.47, H * 0.75))
    for i in range(4):
        cx = rnd.uniform(-W * 0.22, W * 0.22)
        cy = rnd.uniform(L * 0.25, L * 0.75)
        d = smin(d, d_elipse(c.P, (cx, cy, H * 0.3), (W * rnd.uniform(0.25, 0.35), L * rnd.uniform(0.25, 0.35), H * 0.7),
                             rot_z=rnd.uniform(0, 180)), 3.0)
    # suelo: plano con un poco de ondulación (se pisa)
    ond = fbm(c.P * np.array((1, 1, 0), np.float32), 7.0, semilla + 5, 2) * 0.35
    d = np.maximum(d, (0.0 + ond) - c.P[:, 2])
    # bocas: la de entrada y las salidas, galerías que se meten 6 m en la sala
    portales = [((0, 0, 0), (0, -1, 0))]
    dg, _ = d_galeria(c.P, [(0, -MARGEN, 0), (0, 5.0, 0), (0, 8.0, 0)])
    d = smin(d, dg, 1.5)
    for (x, y, rumbo) in salidas:
        r = math.radians(rumbo)
        dx, dy = -math.sin(r), math.cos(r)
        dg, _ = d_galeria(c.P, [(x - dx * 7, y - dy * 7, 0), (x, y, 0), (x + dx * MARGEN, y + dy * MARGEN, 0)])
        d = smin(d, dg, 1.5)
        portales.append(((x, y, 0), (dx, dy, 0)))
        _salida(nombre, x, y, 0.0, rumbo)
    # columnas y bultos de roca que bajan del techo o suben del suelo (sólido = resta del aire)
    for (x, y, r0, r1, z0, z1) in columnas:
        d = smax(d, -d_columna(c.P, x, y, r0, r1, z0, z1), 1.2)
    # estalactitas del techo, estalagmitas y rocalla junto a las paredes
    escala = H / 10.0
    for i in range(int(L * W / 22)):
        u, v = rnd.uniform(-0.85, 0.85), rnd.uniform(-0.85, 0.85)
        q = u * u + v * v
        if q > 0.75:
            continue
        x, y = u * W / 2, L / 2 + v * L * 0.47
        techo = H * 0.32 + H * 0.75 * math.sqrt(1 - q) - 0.4
        largo = rnd.uniform(0.8, 3.2) * escala
        d = smax(d, -d_columna(c.P, x, y, 0.06, rnd.uniform(0.3, 0.8) * escala, techo - largo, techo + 3), 0.35)
    for i in range(int(L * W / 60)):
        a = rnd.uniform(0, math.tau)
        q = rnd.uniform(0.62, 0.9)
        x, y = math.cos(a) * q * W / 2, L / 2 + math.sin(a) * q * L * 0.47
        if y < 9 or any(math.hypot(x - sx, y - sy) < 6 for (sx, sy, _r) in salidas) or                 any(math.hypot(x - lx, y - ly) < lr for (lx, ly, lr) in libres):
            continue      # las bocas, despejadas
        if rnd.random() < 0.5:
            d = smax(d, -d_columna(c.P, x, y, rnd.uniform(0.5, 1.1) * escala, 0.08, -1, rnd.uniform(0.8, 2.6) * escala), 0.4)
        else:
            r = rnd.uniform(0.6, 1.7) * escala
            d = smax(d, -d_elipse(c.P, (x, y, r * 0.25), (r * 1.3, r, r * 0.8), rot_z=rnd.uniform(0, 180)), 0.4)
    if extra:
        d = extra(c, d)
    c.d = d
    cerca = [((0, 0, 0), (0, 1, 0))] + [((o[0], o[1], o[2]), (-n[0], -n[1], 0)) for (o, n) in portales[1:]]
    rugosa(c, amp, semilla, cerca, escala=3.5)
    if despues:
        c.d = despues(c, c.d)
    ob = malla_roca(nombre, c, portales, semilla, relaja=2, decima=decima)
    _caja(nombre, lo[0] + 4, hi[0] - 4, 0.0, hi[1] - 4, lo[2], hi[2])
    return ob


def cu_sala():
    nombre = "cu_sala"
    ob = _sala(nombre, 201, 24.0, 22.0, 10.0, [(0.0, 24.0, 0.0)],
               [(-5.5, 13.0, 1.2, 0.7, -1, 11),          # columna entera
                (6.0, 8.0, 1.8, 0.2, -1, 3.0),           # estalagmita gorda
                (3.5, 17.0, 0.3, 1.6, 6.5, 12)])         # colgajo del techo
    _ancla(nombre, "luz", *godot(0.0, 12.0, 3.5), 0.35, 0.85, 0.7, 14.0)
    for (x, y, k) in ((-2.5, 10.5, "hongos"), (7.0, 16.0, "cristales"), (4.0, 5.5, "rocalla"), (-7.5, 18.0, "charco")):
        _ancla(nombre, k, *godot(x, y, 0.0))
    return ob


def cu_sala_lado():
    """Sala con la salida a un lado (la cueva cambia de rumbo 90°)."""
    nombre = "cu_sala_lado"
    ob = _sala(nombre, 202, 20.0, 24.0, 9.0, [(12.0, 13.0, -90.0)],
               [(-4.0, 12.0, 1.4, 0.9, -1, 10), (4.0, 4.5, 1.3, 0.2, -1, 2.5)])
    _ancla(nombre, "luz", *godot(2.0, 11.0, 3.0), 0.35, 0.85, 0.7, 13.0)
    for (x, y, k) in ((3.0, 9.0, "hongos"), (-7.0, 15.0, "cristales"), (-2.0, 5.0, "rocalla")):
        _ancla(nombre, k, *godot(x, y, 0.0))
    return ob


GUARIDA_L = 40.0
GUARIDA_W = 36.0
GUARIDA_H = 20.0
COFRE_EN = (5.0, 25.5, 0.0, 195.0)      # x, y, z, yaw (grados; 180 = mira a la entrada)
TOLMO_EN = (-5.5, 28.0, 0.0, 165.0)


ESTRADO_ALTO = 0.75
CHARCA_EN = (-11.0, 9.0, 4.2)          # x, y, radio


def cu_guarida():
    nombre = "cu_guarida"

    def despues(c, d):
        P = c.P
        cx, cy = COFRE_EN[0], COFRE_EN[1]
        # el estrado: una laja de roca de 0,75 m con la cara de arriba plana (ahí va el cofre)
        losa = d_caja(P, (cx, cy, ESTRADO_ALTO / 2 - 0.5), (3.4, 2.6, ESTRADO_ALTO / 2 + 0.5), 0.35)
        losa = losa + fbm(P, 1.2, 77, 2) * 0.12 * np.clip((ESTRADO_ALTO - 0.05 - P[:, 2]) / 0.3, 0, 1)
        d = smax(d, -losa, 0.25)
        # dos peldaños de roca hacia la sala
        for (dx, dy, hh) in ((0.4, -3.6, 0.38), (-1.2, -3.3, 0.22)):
            d = smax(d, -d_caja(P, (cx + dx, cy + dy, hh / 2 - 0.3), (0.9, 0.7, hh / 2 + 0.3), 0.2), 0.15)
        # la hoya donde duerme el tolmo: suelo hundido medio metro y alisado
        tx, ty = TOLMO_EN[0], TOLMO_EN[1]
        d = smin(d, d_elipse(P, (tx, ty, -0.1), (6.5, 5.5, 0.55)), 0.8)
        # la charca: una cubeta (el agua es cu_charco_grande)
        hx, hy, hr = CHARCA_EN
        d = smin(d, d_elipse(P, (hx, hy, -0.15), (hr, hr * 0.8, 0.6)), 0.6)
        return d

    ob = _sala(nombre, 301, GUARIDA_L, GUARIDA_W, GUARIDA_H, [],
               [(-12.0, 12.0, 2.2, 1.4, -1, 22),        # columnas que sostienen la bóveda
                (12.5, 20.0, 2.6, 1.6, -1, 22),
                (-4.0, 34.0, 0.4, 2.6, 13, 23),          # colgajos del techo
                (9.0, 9.0, 0.3, 2.0, 14, 23),
                (-14.0, 28.0, 2.4, 0.3, -1, 4.0)],       # estalagmita
               h=0.45, amp=1.3, decima=0.5,
               libres=((COFRE_EN[0], COFRE_EN[1], 5.0), (TOLMO_EN[0], TOLMO_EN[1], 8.0),
                       (CHARCA_EN[0], CHARCA_EN[1], CHARCA_EN[2] + 1.5)),
               despues=despues)
    _ancla(nombre, "cofre", *godot(COFRE_EN[0], COFRE_EN[1], ESTRADO_ALTO), COFRE_EN[3])
    _ancla(nombre, "tolmo", *godot(TOLMO_EN[0], TOLMO_EN[1], -0.5), TOLMO_EN[3])
    _ancla(nombre, "nido", *godot(TOLMO_EN[0] + 0.5, TOLMO_EN[1] + 1.0, -0.6), TOLMO_EN[3])
    _ancla(nombre, "charca", *godot(CHARCA_EN[0], CHARCA_EN[1], -0.25), CHARCA_EN[2])
    for (x, y, k) in ((-15.0, 22.0, "cristales"), (15.0, 28.0, "cristales"), (9.5, 30.0, "hongos"),
                      (-8.0, 34.0, "hongos"), (-15.5, 10.0, "hongos"), (12.0, 7.0, "cristales"),
                      (2.5, 14.0, "rocalla"), (-9.0, 18.0, "rocalla"), (11.0, 18.0, "huesos")):
        _ancla(nombre, k, *godot(x, y, 0.0))
    for (x, y) in ((-12.0, 31.0), (13.0, 23.0), (-15.0, 16.0), (14.0, 12.0), (0.5, 21.0)):
        _ancla(nombre, "piedra", *godot(x, y, 0.0))
    _ancla(nombre, "luz", *godot(-12.0, 25.0, 2.0), 0.3, 0.9, 0.7, 22.0)
    _ancla(nombre, "luz", *godot(11.0, 31.0, 2.0), 0.45, 0.8, 1.0, 20.0)
    _ancla(nombre, "luz", *godot(0.0, 8.0, 4.0), 0.3, 0.85, 0.65, 16.0)
    return ob


# ============================================================ boca

def _boca(nombre, semilla, ancho, alto, fondo, giro):
    """Cantil de roca que asoma de la ladera con la entrada en su pared: la pared mira a +Y y se
    echa un poco atrás; por arriba y por los lados baja hasta perderse bajo el terreno, y por
    detrás se entierra (el terreno de la ladera lo tapa). El túnel entra recto, baja 2,5 m y dobla
    `giro` grados: al fondo ya no llega la luz de fuera y la roca se va a negro hasta el umbral."""
    D = fondo + 10.0
    lo = (-ancho / 2 - 4, -D - 2, -3.8)
    hi = (ancho / 2 + 4, 7.0, alto + 8)
    c = Campo(lo, hi, 0.3)
    P = c.P
    x, y, z = P[:, 0], P[:, 1], P[:, 2]
    zn = np.clip(z / alto, 0, 1)
    # la pared (y = 0 abajo, se echa atrás al subir) con su relieve de lajas verticales
    pared = y - (-zn * alto * 0.28 + fbm(P * np.array((0.6, 0.6, 0.25), np.float32), 3.0, semilla, 3) * 1.6)
    # los flancos: el cantil se estrecha al subir y se redondea
    flanco = np.abs(x) - ancho / 2 * (1.0 - zn * 0.35) - fbm(P, 4.0, semilla + 3, 2) * 1.5
    # la cresta: más alta en el centro y subiendo hacia atrás, como la ladera
    cresta = z - (alto * (1.0 - (x / (ancho / 2)) ** 2 * 0.45) - np.maximum(-y - fondo, 0) * 0.45
                  + fbm(P, 5.0, semilla + 5, 2) * 1.8)
    d = smax(smax(pared, flanco, 2.5), cresta, 2.5)
    d = smax(d, -D - y, 1.0)                      # por detrás, corta (enterrado)
    d = smax(d, -3.8 - z, 0.5)                    # por abajo, enterrado
    # visera: la roca de encima de la entrada sale un poco (la boca se lee de lejos por su sombra)
    d = smin(d, d_elipse(P, (0, 0.1, PORTAL_ALTO * 1.2 + 2.4), (ancho * 0.15, 1.3, 1.0)), 2.2)
    # derrubios al pie de la pared, a los lados de la entrada
    rnd = random.Random(semilla)
    for i in range(7):
        sx = rnd.choice((-1, 1))
        px = sx * rnd.uniform(4.0, ancho * 0.45)
        r = rnd.uniform(0.8, 2.2)
        d = smin(d, d_elipse(P, (px, rnd.uniform(0.5, 3.0), r * 0.2), (r * 1.3, r, r * 0.7), rot_z=rnd.uniform(0, 180)), 0.6)
    # el túnel
    r = math.radians(giro)
    dx, dy = -math.sin(r), math.cos(r)
    # el suelo del túnel va LLANO hasta el umbral: el terreno se rebaja justo bajo él (ancla
    # «rebaja», 0,4 m por debajo) y, si el túnel bajara, el terreno asomaría dentro
    y1 = -4.0
    fin = (dx * 4.0, y1 - dy * 4.5, 0.0)
    cam = [(0, 7.0, 0), (0, 0.0, 0), (0, y1, 0.0), (dx * 1.6, y1 - 2.2, 0.0), fin,
           (fin[0] + dx * 2.5, fin[1] - dy * 2.5, 0.0)]
    dg, _ = d_galeria(P, cam, ancho=PORTAL_ANCHO * 1.3, alto=PORTAL_ALTO * 1.2)
    dg = dg + fbm(P, 1.8, semilla + 9, 3) * 0.5
    c.d = smax(d, -dg, 0.5)
    rugosa(c, 0.6, semilla + 1, (), escala=1.6)
    ob = malla_roca(nombre, c, [], semilla, invertir=False, relaja=1, decima=0.5)
    # al fondo del túnel la roca se va a negro (la luz de fuera no llega)
    me = ob.data
    col = me.color_attributes["Col"]
    umbral = Vector(fin)
    for v in me.vertices:
        if v.co.y < 1.0 and v.co.z < 5.5 and abs(v.co.x) < ancho * 0.3:
            t = _suave(0.5, fin[1], v.co.y) * _suave(5.5, 3.0, v.co.z)
            cc = col.data[v.index].color
            k = 1.0 - 0.92 * t
            col.data[v.index].color = (cc[0] * k, cc[1] * k, cc[2] * k, 1.0)
    # velo negro en el umbral (el cliente pasa ahí al interior)
    bm = bmesh.new()
    perp = Vector((dy, dx, 0))          # perpendicular al rumbo del túnel al final, (dx, -dy)
    centro = Vector(fin) + Vector((0, 0, 2.2))
    a = PORTAL_ANCHO * 1.6
    hv = 3.6
    vs = [bm.verts.new(centro + perp * sx * a + Vector((0, 0, sz * hv))) for sx, sz in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    bm.faces.new(vs)
    mev = bpy.data.meshes.new(nombre + "_velo")
    bm.to_mesh(mev); bm.free()
    mev.materials.append(_mat("cu_negro", (0.0, 0.0, 0.0), 1.0))
    velo = bpy.data.objects.new(nombre + "_velo", mev)
    bpy.context.scene.collection.objects.link(velo)
    _ancla(nombre, "umbral", *godot(fin[0], fin[1], fin[2]))
    # el terreno hay que rebajarlo bajo el túnel (si no, la ladera asoma dentro): rectángulo
    # [x0, x1, z0, z1] en ejes de Godot y la cota a la que se baja
    xs = [p[0] for p in cam[1:]]
    ys = [p[1] for p in cam[1:]]
    a = godot(min(xs) - 4.5, max(ys) - 0.5, 0)
    b = godot(max(xs) + 4.5, min(ys) - 1.5, 0)
    _ancla(nombre, "rebaja", min(a[0], b[0]), max(a[0], b[0]), min(a[2], b[2]), max(a[2], b[2]), -0.4)
    _ancla(nombre, "luz", *godot(0.0, 2.0, 2.5), 0.25, 0.7, 0.55, 7.0)
    _ancla(nombre, "expedicion", *godot(7.5, 9.0, 0.0), 160.0)
    _ancla(nombre, "huesos", *godot(-2.5, 3.0, 0.0), 0.0)
    _ancla(nombre, "rocalla", *godot(3.5, 1.5, 0.0), 0.0)
    _caja(nombre, lo[0] + 2, hi[0] - 2, -D, hi[1] - 2, lo[2], hi[2])
    return ob, velo


def _suave(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def cu_boca_a():
    return _boca("cu_boca_a", 401, 26.0, 13.0, 12.0, 35.0)


def cu_boca_b():
    return _boca("cu_boca_b", 402, 32.0, 11.0, 12.0, -40.0)


# ============================================================ cofre y decorado

def _mat(nombre, color, rough=0.6, metal=0.0, emite=None, fuerza=0.0):
    m = bpy.data.materials.get(nombre)       # si ya existe, se le ponen los valores de ahora
    if m is None:
        m = bpy.data.materials.new(nombre)
        m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if emite:
        b.inputs["Emission Color"].default_value = (*emite, 1)
        b.inputs["Emission Strength"].default_value = fuerza
    return m


class Bm:
    """Cajas biseladas y tubos con su material, en un bmesh."""

    def __init__(self):
        self.bm = bmesh.new()
        self.mats = []

    def mi(self, m):
        if m not in self.mats:
            self.mats.append(m)
        return self.mats.index(m)

    def caja(self, c, s, m, bisel=0.03, giro=None):
        r = bmesh.ops.create_cube(self.bm, size=1.0)
        vs = r["verts"]
        bmesh.ops.scale(self.bm, vec=s, verts=vs)
        if giro is not None:
            bmesh.ops.rotate(self.bm, verts=vs, cent=(0, 0, 0), matrix=giro)
        bmesh.ops.translate(self.bm, vec=c, verts=vs)
        caras = list({f for v in vs for f in v.link_faces})
        for f in caras:
            f.material_index = self.mi(m)
        if bisel > 0:
            aristas = list({e for f in caras for e in f.edges})
            bmesh.ops.bevel(self.bm, geom=aristas, offset=bisel, segments=2, affect='EDGES', clamp_overlap=True)

    def cil(self, a, b, r, m, lados=10):
        a, b = Vector(a), Vector(b)
        d = b - a
        res = bmesh.ops.create_cone(self.bm, cap_ends=True, segments=lados, radius1=r, radius2=r, depth=d.length)
        rot = d.normalized().to_track_quat('Z', 'Y').to_matrix().to_4x4()
        bmesh.ops.transform(self.bm, matrix=Matrix.Translation((a + b) / 2) @ rot, verts=res["verts"])
        for v in res["verts"]:
            for f in v.link_faces:
                f.material_index = self.mi(m)

    def objeto(self, nombre, origen=(0, 0, 0)):
        bmesh.ops.translate(self.bm, vec=-Vector(origen), verts=self.bm.verts)
        me = bpy.data.meshes.new(nombre)
        self.bm.to_mesh(me)
        self.bm.free()
        for m in self.mats:
            me.materials.append(m)
        ob = bpy.data.objects.new(nombre, me)
        bpy.context.scene.collection.objects.link(ob)
        return ob


def _materiales_cofre():
    return {
        "chapa": _mat("cu_cofre_chapa", (0.06, 0.065, 0.07), 0.45, 0.85),
        "refuerzo": _mat("cu_cofre_refuerzo", (0.16, 0.15, 0.14), 0.4, 0.9),
        "franja": _mat("cu_cofre_franja", (0.55, 0.22, 0.03), 0.55, 0.2),
        "cierre": _mat("cu_cofre_cierre", (0.2, 0.9, 0.55), 0.3, 0.0, (0.15, 1.0, 0.5), 12.0),
        "junta": _mat("cu_cofre_junta", (0.1, 0.6, 0.35), 0.3, 0.0, (0.1, 1.0, 0.45), 3.0),
        "goma": _mat("cu_cofre_goma", (0.02, 0.02, 0.02), 0.9),
        "celda": _mat("cu_cofre_celda", (0.2, 0.7, 0.9), 0.2, 0.0, (0.2, 0.8, 1.0), 5.0),
    }


COFRE_L, COFRE_W, COFRE_H = 1.7, 0.95, 0.62     # cuerpo; la tapa añade 0,28


def cu_cofre():
    """Arcón blindado de una expedición perdida: cuerpo y tapa por separado (la tapa gira por la
    bisagra de atrás, que es su origen). Mira a +Y (en Godot, a -Z)."""
    M = _materiales_cofre()
    g = Bm()
    L, W, H = COFRE_L, COFRE_W, COFRE_H
    # cuerpo hueco: suelo, cuatro paredes y el forro de dentro
    e = 0.06
    g.caja((0, 0, 0.1), (L, W, 0.08), M["chapa"], 0.02)
    for sy in (-1, 1):
        g.caja((0, sy * (W / 2 - e / 2), H / 2 + 0.06), (L, e, H), M["chapa"], 0.02)
    for sx in (-1, 1):
        g.caja((sx * (L / 2 - e / 2), 0, H / 2 + 0.06), (e, W - 2 * e, H), M["chapa"], 0.02)
    g.caja((0, 0, 0.15), (L - 2 * e, W - 2 * e, 0.02), M["goma"], 0.0)
    g.caja((0, 0, 0.04), (L * 0.95, W * 0.9, 0.08), M["goma"], 0.02)             # patín
    # lo que guarda: tres celdas de energía, un módulo sellado y el hueco de otro
    for i, x in enumerate((-0.58, -0.38, -0.18)):
        g.cil((x, -0.05, 0.16), (x, -0.05, 0.56), 0.075, M["celda"], 10)
        g.cil((x, -0.05, 0.56), (x, -0.05, 0.6), 0.05, M["refuerzo"], 8)
    g.caja((0.38, 0.0, 0.33), (0.55, 0.5, 0.34), M["refuerzo"], 0.03)
    g.caja((0.38, 0.0, 0.505), (0.4, 0.3, 0.012), M["franja"], 0.0)
    g.caja((0.38, 0.26, 0.42), (0.12, 0.02, 0.06), M["cierre"], 0.0)
    for sx in (-1, 1):                                                          # esquinas reforzadas
        for sy in (-1, 1):
            g.caja((sx * (L / 2 - 0.06), sy * (W / 2 - 0.06), H / 2 + 0.06), (0.16, 0.16, H + 0.04), M["refuerzo"], 0.025)
    for y in (W / 2 + 0.005,):                                                  # franja de aviso
        g.caja((0, y, H * 0.42), (L * 0.78, 0.02, 0.11), M["franja"], 0.0)
    for sy in (-1, 1):                                                          # junta que brilla
        g.caja((0, sy * (W / 2 - 0.03), H + 0.065), (L - 0.04, 0.03, 0.02), M["junta"], 0.0)
    for sx in (-1, 1):
        g.caja((sx * (L / 2 - 0.03), 0, H + 0.065), (0.03, W - 0.04, 0.02), M["junta"], 0.0)
    g.caja((0, W / 2 + 0.03, H - 0.05), (0.34, 0.07, 0.22), M["refuerzo"], 0.02)   # cierre
    g.caja((0, W / 2 + 0.07, H - 0.05), (0.2, 0.02, 0.1), M["cierre"], 0.0)
    for sx in (-1, 1):                                                          # asas
        g.cil((sx * (L / 2 + 0.06), -0.2, H * 0.62), (sx * (L / 2 + 0.06), 0.2, H * 0.62), 0.03, M["refuerzo"], 8)
        for y in (-0.2, 0.2):
            g.cil((sx * (L / 2), y, H * 0.62), (sx * (L / 2 + 0.07), y, H * 0.62), 0.025, M["refuerzo"], 6)
    cuerpo = g.objeto("cu_cofre")
    # tapa: con el origen en la bisagra (detrás, arriba del cuerpo)
    t = Bm()
    z0 = H + 0.06
    t.caja((0, 0, z0 + 0.13), (L + 0.04, W + 0.04, 0.26), M["chapa"], 0.05)
    t.caja((0, 0, z0 + 0.27), (L * 0.6, W * 0.55, 0.05), M["refuerzo"], 0.02)
    for sx in (-1, 1):
        for sy in (-1, 1):
            t.caja((sx * (L / 2 - 0.05), sy * (W / 2 - 0.05), z0 + 0.13), (0.18, 0.18, 0.3), M["refuerzo"], 0.025)
    t.caja((0, W / 2 + 0.03, z0 + 0.05), (0.3, 0.06, 0.12), M["refuerzo"], 0.02)
    t.caja((0, 0, z0 + 0.3), (L * 0.45, 0.02, 0.012), M["franja"], 0.0)
    for x in (-L * 0.32, L * 0.32):                                             # bisagras
        t.cil((x - 0.1, -W / 2 - 0.02, z0), (x + 0.1, -W / 2 - 0.02, z0), 0.045, M["refuerzo"], 8)
    tapa = t.objeto("cu_cofre_tapa", origen=(0, -W / 2 - 0.02, z0))
    tapa.location = (0, -W / 2 - 0.02, z0)
    _ancla("cu_cofre", "tapa", *godot(0, -W / 2 - 0.02, z0))
    _ancla("cu_cofre", "luz", *godot(0, W / 2 + 0.3, H), 0.2, 1.0, 0.55, 4.0)
    return cuerpo, tapa


def _roca_suelta(g, c, s, m, semilla, n=14):
    rnd = random.Random(semilla)
    bm = bmesh.new()
    for _ in range(n):
        u = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if u.length < 0.3:
            continue
        u.normalize()
        u *= rnd.uniform(0.75, 1.0)
        bm.verts.new((u.x * s[0], u.y * s[1], max(u.z, -0.45) * s[2]))
    bmesh.ops.convex_hull(bm, input=list(bm.verts))
    for v in [v for v in bm.verts if not v.link_faces]:
        bm.verts.remove(v)
    me = bpy.data.meshes.new("tmp")
    bm.to_mesh(me); bm.free()
    me.transform(Matrix.Translation(c))
    g.bm.from_mesh(me)
    bpy.data.meshes.remove(me)
    for f in g.bm.faces:
        if f.material_index == 0 and not f.tag:
            f.material_index = g.mi(m)
            f.tag = True


def cu_piedras():
    """Montón de piedras que el tolmo coge para lanzar (cada una, de 0,8 a 1,4 m)."""
    g = Bm()
    m = _mat("cu_piedra", (0.14, 0.13, 0.115), 0.92)
    rnd = random.Random(501)
    for i in range(9):
        a = rnd.uniform(0, math.tau); d = rnd.uniform(0, 1.8)
        s = rnd.uniform(0.4, 0.7)
        _roca_suelta(g, (math.cos(a) * d, math.sin(a) * d, s * 0.5 + (0.5 if d < 0.8 and i > 5 else 0)),
                     (s * 1.2, s, s * 0.85), m, 5010 + i)
    return g.objeto("cu_piedras")


def cu_huesos():
    """Lo que queda de lo que se comió: costillares, un cráneo de yermón y un casco de piloto."""
    g = Bm()
    hueso = _mat("cu_hueso", (0.3, 0.27, 0.21), 0.7)
    casco = _mat("cu_casco_piloto", (0.5, 0.2, 0.05), 0.5, 0.3)
    rnd = random.Random(601)
    for k in range(2):
        cx, cy = rnd.uniform(-1.5, 1.5), rnd.uniform(-1.5, 1.5)
        giro = rnd.uniform(0, math.pi)
        for i in range(7):
            y = -1.2 + i * 0.4
            p0 = Vector((0, y, 0.1))
            for s in (-1, 1):
                arc = [Vector((s * 0.9 * math.sin(t * math.pi * 0.8), y, 0.1 + 1.1 * math.sin(t * math.pi * 0.5)))
                       for t in (0.0, 0.35, 0.7, 1.0)]
                for j in range(3):
                    a = Matrix.Rotation(giro, 3, 'Z') @ arc[j] + Vector((cx, cy, 0))
                    b = Matrix.Rotation(giro, 3, 'Z') @ arc[j + 1] + Vector((cx, cy, 0))
                    g.cil(a, b, 0.05 - j * 0.01, hueso, 6)
        a = Matrix.Rotation(giro, 3, 'Z') @ Vector((0, -1.5, 0.12)) + Vector((cx, cy, 0))
        b = Matrix.Rotation(giro, 3, 'Z') @ Vector((0, 1.6, 0.12)) + Vector((cx, cy, 0))
        g.cil(a, b, 0.09, hueso, 8)        # espinazo
    for i in range(14):                    # huesos sueltos
        a = Vector((rnd.uniform(-2.5, 2.5), rnd.uniform(-2.5, 2.5), 0.06))
        b = a + Vector((rnd.uniform(-0.8, 0.8), rnd.uniform(-0.8, 0.8), rnd.uniform(0, 0.1)))
        g.cil(a, b, rnd.uniform(0.04, 0.08), hueso, 6)
    g.caja((1.8, -1.6, 0.18), (0.38, 0.42, 0.34), casco, 0.12)
    return g.objeto("cu_huesos")


def cu_hongos():
    """Hongos que brillan: la única luz de la cueva (el cliente pone una luz en su ancla)."""
    g = Bm()
    pie = _mat("cu_hongo_pie", (0.3, 0.32, 0.28), 0.7)
    som = _mat("cu_hongo", (0.2, 0.7, 0.55), 0.4, 0.0, (0.25, 1.0, 0.7), 1.8)
    rnd = random.Random(701)
    for i in range(11):
        x, y = rnd.uniform(-1.2, 1.2), rnd.uniform(-1.2, 1.2)
        h = rnd.uniform(0.25, 0.9)
        r = h * rnd.uniform(0.35, 0.6)
        g.cil((x, y, 0), (x, y, h), r * 0.18, pie, 6)
        res = bmesh.ops.create_uvsphere(g.bm, u_segments=10, v_segments=5, radius=r)
        vs = [v for v in res["verts"]]
        for v in vs:
            v.co.z = max(v.co.z, -r * 0.1) * 0.45
            v.co += Vector((x, y, h))
        for v in vs:
            for f in v.link_faces:
                f.material_index = g.mi(som)
    _ancla("cu_hongos", "luz", 0.0, 0.6, 0.0, 0.3, 1.0, 0.7, 7.0)
    return g.objeto("cu_hongos")


def cu_cristales():
    """Racimo de cristales de cueva (luz fría)."""
    g = Bm()
    cri = _mat("cu_cristal", (0.2, 0.4, 0.9), 0.15, 0.0, (0.2, 0.42, 1.0), 0.5)
    rnd = random.Random(801)
    for i in range(9):
        d = Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 1)).normalized()
        L = rnd.uniform(0.5, 1.6)
        r = L * 0.12
        base = Vector((rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), 0))
        res = bmesh.ops.create_cone(g.bm, cap_ends=True, segments=6, radius1=r, radius2=r * 0.85, depth=L)
        rot = d.to_track_quat('Z', 'Y').to_matrix().to_4x4()
        bmesh.ops.transform(g.bm, matrix=Matrix.Translation(base + d * L / 2) @ rot, verts=res["verts"])
        res2 = bmesh.ops.create_cone(g.bm, cap_ends=True, segments=6, radius1=r * 0.85, radius2=0.0, depth=r * 2)
        bmesh.ops.transform(g.bm, matrix=Matrix.Translation(base + d * (L + r)) @ rot, verts=res2["verts"])
        for v in res["verts"] + res2["verts"]:
            for f in v.link_faces:
                f.material_index = g.mi(cri)
    _ancla("cu_cristales", "luz", 0.0, 1.0, 0.0, 0.35, 0.6, 1.0, 8.0)
    return g.objeto("cu_cristales")


def _charco(nombre, radio, semilla):
    """Agua quieta: un contorno blando a ras de suelo, negra y brillante."""
    rnd = random.Random(semilla)
    bm = bmesh.new()
    n = 28
    f1, f2 = rnd.uniform(0, 6.3), rnd.uniform(0, 6.3)
    vs = []
    for j in range(n):
        a = math.tau * j / n
        r = radio * (1 + 0.18 * math.sin(2 * a + f1) + 0.1 * math.sin(3 * a + f2))
        vs.append(bm.verts.new((math.cos(a) * r, math.sin(a) * r * 0.8, 0.0)))
    bm.faces.new(vs)
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me); bm.free()
    me.materials.append(_mat("cu_agua", (0.015, 0.022, 0.026), 0.04, 0.0))
    ob = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def cu_charco():
    return _charco("cu_charco", 1.3, 901)


def cu_charco_grande():
    """La charca de la guarida (radio 1: el cliente la escala al radio del ancla)."""
    return _charco("cu_charco_grande", 1.0, 902)


def cu_rocalla():
    """Derrubio de piedras pequeñas y lajas caídas del techo."""
    g = Bm()
    m = _mat("cu_piedra", (0.14, 0.13, 0.115), 0.92)
    rnd = random.Random(1001)
    for i in range(16):
        a = rnd.uniform(0, math.tau); d = rnd.uniform(0, 2.2) ** 1.2
        sz = rnd.uniform(0.12, 0.45) * (1.3 - d / 3.0)
        _roca_suelta(g, (math.cos(a) * d, math.sin(a) * d, sz * 0.3), (sz * 1.3, sz, sz * 0.6), m, 10010 + i, n=10)
    return g.objeto("cu_rocalla")


def cu_nido():
    """Donde duerme el tolmo: un lecho de piedra triturada, pieles de lo que cazó y huesos roídos."""
    g = Bm()
    piedra = _mat("cu_piedra", (0.14, 0.13, 0.115), 0.92)
    hueso = _mat("cu_hueso", (0.3, 0.27, 0.21), 0.7)
    piel = _mat("cu_piel_vieja", (0.16, 0.1, 0.06), 0.95)
    rnd = random.Random(1101)
    for i in range(26):                        # cerco de piedra triturada
        a = math.tau * i / 26 + rnd.uniform(-0.1, 0.1)
        r = rnd.uniform(4.2, 5.2)
        sz = rnd.uniform(0.3, 0.6)
        _roca_suelta(g, (math.cos(a) * r, math.sin(a) * r * 0.85, sz * 0.3), (sz * 1.4, sz, sz * 0.6), piedra, 11010 + i, n=10)
    grava = _mat("cu_grava", (0.19, 0.17, 0.15), 0.95)
    paja = _mat("cu_paja", (0.33, 0.27, 0.15), 0.9)
    for i in range(140):                       # lecho de piedra triturada (que no se vea el suelo liso)
        r = 4.3 * math.sqrt(rnd.random())
        a = rnd.uniform(0, math.tau)
        sz = rnd.uniform(0.08, 0.22)
        _roca_suelta(g, (math.cos(a) * r, math.sin(a) * r * 0.85, sz * 0.15), (sz * 1.3, sz, sz * 0.5), grava if i % 3 else piedra, 11100 + i, n=8)
    for i in range(7):                         # pieles tendidas: arrugadas, con el borde caído y roto
        cx, cy = rnd.uniform(-2.5, 2.5), rnd.uniform(-2.2, 2.2)
        res = bmesh.ops.create_grid(g.bm, x_segments=12, y_segments=9, size=1.0)
        vs = res["verts"]
        giro = rnd.uniform(0, math.tau)
        ex, ey = rnd.uniform(1.2, 2.0), rnd.uniform(0.8, 1.4)
        f1, f2 = rnd.uniform(2.5, 4.5), rnd.uniform(2.0, 4.0)
        for v in vs:
            u, w = v.co.x, v.co.y
            borde = max(abs(u), abs(w))
            x, y = u * ex * (1 + 0.12 * math.sin(w * 5 + i)), w * ey * (1 + 0.12 * math.cos(u * 4 + i))
            x, y = x * math.cos(giro) - y * math.sin(giro), x * math.sin(giro) + y * math.cos(giro)
            z = 0.16 + 0.11 * math.sin(u * f1 + i) * math.cos(w * f2) + 0.05 * math.sin(u * 11 + w * 7)
            z -= 0.14 * max(0.0, borde - 0.55) / 0.45      # el borde cae al suelo
            v.co = Vector((cx + x, cy + y, max(z, 0.02)))
        caras = list({f for v in vs for f in v.link_faces})
        # bordes deshilachados: fuera unas caras del contorno
        cont = [f for f in caras if any(len(e.link_faces) < 2 for e in f.edges)]
        bmesh.ops.delete(g.bm, geom=[f for f in cont if rnd.random() < 0.35], context="FACES")
        caras = [f for f in caras if f.is_valid]
        for f in caras:
            f.material_index = g.mi(piel)
        # grosor (con una lámina sin grosor de lado parecía cartón)
        ext = bmesh.ops.extrude_face_region(g.bm, geom=caras)
        nuevos = [e for e in ext["geom"] if isinstance(e, bmesh.types.BMVert)]
        bmesh.ops.translate(g.bm, vec=(0, 0, -0.05), verts=nuevos)
        bmesh.ops.recalc_face_normals(g.bm, faces=[f for f in g.bm.faces if f.material_index == g.mi(piel)])
    for i in range(34):                        # matas de hierba seca traída de fuera, entre las pieles
        r = rnd.uniform(1.0, 4.4)
        a = rnd.uniform(0, math.tau)
        base = Vector((math.cos(a) * r, math.sin(a) * r * 0.85, 0.02))
        for k in range(rnd.randint(4, 8)):
            d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(0.15, 0.5))).normalized()
            g.cil(base, base + d * rnd.uniform(0.3, 0.7), rnd.uniform(0.012, 0.025), paja, 4)
    for i in range(18):                        # huesos roídos
        a = Vector((rnd.uniform(-3.8, 3.8), rnd.uniform(-3.2, 3.2), 0.12))
        b = a + Vector((rnd.uniform(-1.1, 1.1), rnd.uniform(-1.1, 1.1), rnd.uniform(0, 0.15)))
        g.cil(a, b, rnd.uniform(0.05, 0.11), hueso, 6)
    return g.objeto("cu_nido")


def cu_expedicion():
    """Lo que dejó la expedición que guardaba el cofre: una tienda rasgada, cajas abiertas, un foco
    caído y una baliza que aún parpadea. Se pone delante de la boca: avisa de que dentro hay algo."""
    g = Bm()
    lona = _mat("cu_lona", (0.32, 0.16, 0.05), 0.95)
    lona_osc = _mat("cu_lona_osc", (0.12, 0.09, 0.05), 0.95)
    M = _materiales_cofre()
    baliza = _mat("cu_baliza", (1.0, 0.15, 0.05), 0.4, 0.0, (1.0, 0.1, 0.03), 8.0)
    metal = M["refuerzo"]
    rnd = random.Random(1201)
    # la tienda: dos faldones en A, uno caído
    g.cil((-1.6, 0, 0), (-1.6, 0, 1.9), 0.04, metal, 6)
    g.cil((1.6, 0, 0), (1.6, 0, 1.9), 0.04, metal, 6)
    g.cil((-1.6, 0, 1.9), (1.6, 0, 1.9), 0.035, metal, 6)
    g.caja((0, -0.72, 0.97), (3.3, 0.03, 2.36), lona, 0.0, giro=Matrix.Rotation(math.radians(-36), 3, 'X'))
    g.caja((0, 0.42, 1.38), (3.3, 0.03, 1.15), lona, 0.0, giro=Matrix.Rotation(math.radians(36), 3, 'X'))   # el otro faldón, rasgado
    for x in (-1.1, 0.0, 1.1):                                           # franjas de la lona
        g.caja((x, -0.74, 0.97), (0.12, 0.035, 2.36), lona_osc, 0.0, giro=Matrix.Rotation(math.radians(-36), 3, 'X'))
    g.caja((0.3, 1.1, 0.35), (3.0, 0.03, 1.9), lona_osc, 0.0, giro=Matrix.Rotation(math.radians(78), 3, 'X'))   # el faldón caído
    # cajas: una abierta, una volcada, dos apiladas
    for (x, y, z, rz, rx) in ((3.0, -0.6, 0.33, 12, 0), (3.6, 0.6, 0.33, -20, 0), (3.3, 0.0, 0.99, 5, 0), (-3.0, 1.2, 0.33, 40, 90)):
        R = Matrix.Rotation(math.radians(rz), 3, 'Z') @ Matrix.Rotation(math.radians(rx), 3, 'X')
        g.caja((x, y, z), (1.0, 0.65, 0.62), M["chapa"], 0.03, giro=R)
        g.caja(Vector((x, y, z)) + R @ Vector((0, 0.33, 0.05)), (0.8, 0.02, 0.1), M["franja"], 0.0, giro=R)
    # el foco caído y la baliza
    g.cil((-2.2, -1.5, 0.1), (-0.9, -1.9, 0.25), 0.05, metal, 6)
    g.caja((-0.8, -1.95, 0.27), (0.4, 0.3, 0.3), metal, 0.03)
    g.cil((-3.6, -0.8, 0), (-3.6, -0.8, 2.6), 0.035, metal, 6)
    g.caja((-3.6, -0.8, 2.7), (0.16, 0.16, 0.2), baliza, 0.02)
    for a in (0.0, 2.1, 4.2):
        g.cil((-3.6, -0.8, 2.0), (-3.6 + math.cos(a) * 0.9, -0.8 + math.sin(a) * 0.9, 0.0), 0.02, metal, 4)
    # hoguera fría
    for j in range(8):
        a = math.tau * j / 8
        _roca_suelta(g, (0.2 + math.cos(a) * 0.55, -2.8 + math.sin(a) * 0.55, 0.08), (0.18, 0.15, 0.12),
                     _mat("cu_piedra", (0.14, 0.13, 0.115), 0.92), 12010 + j, n=8)
    g.caja((0.2, -2.8, 0.03), (0.7, 0.7, 0.05), _mat("cu_ceniza", (0.05, 0.05, 0.05), 1.0), 0.02)
    _ancla("cu_expedicion", "baliza", *godot(-3.6, -0.8, 2.7))
    return g.objeto("cu_expedicion")


# ============================================================ lista, exportación, fotos

def _piezas():
    return [
        ("cu_boca_a", cu_boca_a), ("cu_boca_b", cu_boca_b),
        ("cu_recto", cu_recto), ("cu_curva_i", cu_curva_i), ("cu_curva_d", cu_curva_d),
        ("cu_bajada", cu_bajada), ("cu_estrecho", cu_estrecho),
        ("cu_sala", cu_sala), ("cu_sala_lado", cu_sala_lado), ("cu_guarida", cu_guarida),
        ("cu_cofre", cu_cofre), ("cu_piedras", cu_piedras), ("cu_huesos", cu_huesos),
        ("cu_hongos", cu_hongos), ("cu_cristales", cu_cristales),
        ("cu_charco", cu_charco), ("cu_charco_grande", cu_charco_grande), ("cu_rocalla", cu_rocalla),
        ("cu_nido", cu_nido), ("cu_expedicion", cu_expedicion),
    ]


def construye_todo(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("cu_") and (not solo or o.name in solo or o.name.rsplit("_", 1)[0] in solo):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("cu_") and me.users == 0:
            bpy.data.meshes.remove(me)
    for t in (SALIDAS, ANCLAS, CAJAS):
        for k in list(t):
            if not solo or k in solo:
                del t[k]
    obs = []
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        r = fn()
        for ob in (r if isinstance(r, tuple) else (r,)):
            obs.append(ob)
            CARAS[ob.name] = len(ob.data.polygons)
    return obs


def exporta(ob):
    os.makedirs(SALIDA, exist_ok=True)
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    ob.hide_set(False)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    ruta = os.path.join(SALIDA, ob.name + ".glb")
    loc = ob.location.copy()
    ob.location = (0, 0, 0)
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True, export_vertex_color='ACTIVE',
                              export_active_vertex_color_when_no_material=True)
    ob.location = loc
    return os.path.getsize(ruta) // 1024


def genera_todo():
    obs = construye_todo()
    res = [(ob.name, exporta(ob), len(ob.data.polygons)) for ob in obs]
    datos = {"salidas": SALIDAS, "anclas": ANCLAS, "cajas": CAJAS, "caras": CARAS,
             "portal": {"ancho": round(PORTAL_ANCHO * 2 * math.sqrt(1 - (PORTAL_ZC / PORTAL_ALTO) ** 2), 2),
                        "alto": PORTAL_ZC + PORTAL_ALTO}}
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=1)
    return res


# ------------------------------------------------------------ revisión: una cueva montada

def _de_godot(v):
    return Vector((v[0], -v[2], v[1]))


def _trozos_tolmo():
    return [o for o in bpy.data.objects if o.type == 'MESH' and
            o.name.split("_")[0] in ("tolmo", "colmillo", "diente", "garra") and not o.name.endswith("_alta")]


def montaje(orden=("cu_recto", "cu_curva_i", "cu_bajada", "cu_sala", "cu_estrecho", "cu_curva_d", "cu_recto", "cu_guarida")):
    """Encadena las piezas por sus salidas (como lo hará el servidor) y amuebla la guarida."""
    for o in list(bpy.data.objects):
        if o.name.startswith("mt_"):
            bpy.data.objects.remove(o, do_unlink=True)
    for nombre, _fn in _piezas():
        if nombre in bpy.data.objects:
            bpy.data.objects[nombre].hide_set(True)
            bpy.data.objects[nombre].hide_render = True
    T = Matrix.Identity(4)
    puestas = []
    for i, nombre in enumerate(orden):
        base = bpy.data.objects[nombre]
        ob = bpy.data.objects.new("mt_%02d_%s" % (i, nombre), base.data)
        bpy.context.scene.collection.objects.link(ob)
        ob.matrix_world = T
        puestas.append((nombre, T.copy()))
        if nombre in SALIDAS:
            sx = SALIDAS[nombre][0]
            T = T @ Matrix.Translation(_de_godot(sx)) @ Matrix.Rotation(math.radians(sx[3]), 4, 'Z')
        base.hide_set(True)
        base.hide_render = True
    # la guarida: cofre, tolmo, piedras, huesos y luces
    nombre, Tg = puestas[-1]
    for tipo, *v in ANCLAS.get(nombre, []):
        p = Tg @ _de_godot(v)
        if tipo == "cofre":
            for parte in ("cu_cofre", "cu_cofre_tapa"):
                src = bpy.data.objects[parte]
                ob = bpy.data.objects.new("mt_" + parte, src.data)
                bpy.context.scene.collection.objects.link(ob)
                yaw = Tg.to_euler().z + math.radians(v[3])
                ob.matrix_world = Matrix.Translation(p) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Translation(src.location)
                src.hide_set(True); src.hide_render = True
            for tipo2, *w in ANCLAS.get("cu_cofre", []):
                if tipo2 == "luz":
                    luz = bpy.data.lights.new("mt_luz_cofre", 'POINT')
                    luz.color = w[3:6]
                    luz.energy = 60.0
                    lo = bpy.data.objects.new("mt_luz_cofre", luz)
                    bpy.context.scene.collection.objects.link(lo)
                    lo.matrix_world = Matrix.Translation(p) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Translation(_de_godot(w[:3]))
        elif tipo == "piedra":
            src = bpy.data.objects["cu_piedras"]
            ob = bpy.data.objects.new("mt_piedras_%d" % len(puestas), src.data)
            bpy.context.scene.collection.objects.link(ob)
            ob.matrix_world = Matrix.Translation(p) @ Matrix.Rotation(random.uniform(0, 6.3), 4, 'Z')
            src.hide_set(True); src.hide_render = True
            puestas.append(("piedra", None))
        elif tipo == "tolmo":
            yaw = Tg.to_euler().z + math.radians(v[3])
            M = Matrix.Translation(p) @ Matrix.Rotation(yaw, 4, 'Z')
            for o in _trozos_tolmo():
                o.hide_set(False); o.hide_render = False
                o.matrix_world = M
    _amuebla(puestas)
    return [(n, [round(x, 1) for x in T.translation]) for n, T in puestas if T is not None]


ATREZO = {"hongos": "cu_hongos", "cristales": "cu_cristales", "rocalla": "cu_rocalla", "huesos": "cu_huesos",
          "nido": "cu_nido", "charco": "cu_charco", "charca": "cu_charco_grande", "expedicion": "cu_expedicion"}


def _luz(nombre, p, color, alcance, fuerza=2.5):
    luz = bpy.data.lights.new(nombre, 'POINT')
    luz.color = color
    luz.energy = fuerza * alcance ** 2
    luz.shadow_soft_size = 1.0
    lo = bpy.data.objects.new(nombre, luz)
    bpy.context.scene.collection.objects.link(lo)
    lo.location = p
    return lo


def _amuebla(puestas):
    """El atrezo de las anclas de cada pieza puesta (lo que hará el cliente) y sus luces."""
    for k, (nombre, Tp) in enumerate(puestas):
        if Tp is None:
            continue
        for j, (tipo, *v) in enumerate(ANCLAS.get(nombre, [])):
            p = Tp @ _de_godot(v[:3])
            if tipo == "luz":
                _luz("mt_luz_%d_%d" % (k, j), p, v[3:6], v[6])
            elif tipo in ATREZO:
                src = bpy.data.objects[ATREZO[tipo]]
                ob = bpy.data.objects.new("mt_%s_%d_%d" % (tipo, k, j), src.data)
                bpy.context.scene.collection.objects.link(ob)
                yaw = Tp.to_euler().z + math.radians(v[3] if len(v) > 3 and tipo != "charca" else (k * 47 + j * 113) % 360)
                esc = v[3] if tipo == "charca" else 1.0
                ob.matrix_world = Matrix.Translation(p) @ Matrix.Rotation(yaw, 4, 'Z') @ Matrix.Scale(esc, 4)
                src.hide_set(True); src.hide_render = True
                for tipo2, *w in ANCLAS.get(ATREZO[tipo], []):
                    if tipo2 == "luz":
                        _luz("mt_luz_%s_%d_%d" % (tipo, k, j), ob.matrix_world @ _de_godot(w[:3]), w[3:6], w[6], 1.6)
                    elif tipo2 == "baliza":
                        _luz("mt_baliza_%d_%d" % (k, j), ob.matrix_world @ _de_godot(w[:3]), (1.0, 0.15, 0.05), 6.0, 3.0)


def _estudio_cueva():
    sc = bpy.context.scene
    for motor in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = motor
            break
        except TypeError:
            pass
    sc.render.resolution_x, sc.render.resolution_y = 1280, 800
    w = sc.world or bpy.data.worlds.new("mundo")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.02, 0.022, 0.026, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 1.0
    for o in list(bpy.data.objects):
        if o.type == 'LIGHT' and not o.name.startswith("mt_"):
            o.hide_render = True
        if o.name in ("suelo", "piloto"):
            o.hide_render = True
    cam = bpy.data.objects.get("cam_cueva")
    if cam is None:
        cam = bpy.data.objects.new("cam_cueva", bpy.data.cameras.new("cam_cueva"))
        bpy.context.scene.collection.objects.link(cam)
    sc.camera = cam
    return cam


def _foto(cam, nombre, pos, mira, lente=24):
    os.makedirs(FOTOS, exist_ok=True)
    cam.data.lens = lente
    cam.data.clip_end = 2000
    cam.location = Vector(pos)
    cam.rotation_euler = (Vector(mira) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.render.filepath = os.path.join(FOTOS, nombre + ".png")
    bpy.ops.render.render(write_still=True)


def _sol(nombre, energia, hacia, sombra=True):
    luz = bpy.data.lights.get(nombre) or bpy.data.lights.new(nombre, 'SUN')
    luz.energy = energia
    luz.use_shadow = sombra
    ob = bpy.data.objects.get(nombre) or bpy.data.objects.new(nombre, luz)
    if ob.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(ob)
    ob.rotation_euler = Vector(hacia).to_track_quat('-Z', 'Y').to_euler()
    ob.hide_render = False
    return ob


def fotos_cueva(pos):
    """Fotos del interior montado (pos = lo que devuelve montaje()), con la linterna del piloto."""
    cam = _estudio_cueva()
    for n in ("mt_sol_arriba", "mt_sol_dia", "mt_ladera", "mt_piloto"):
        o = bpy.data.objects.get(n)
        if o:
            o.hide_render = True
    for o in bpy.data.objects:
        if o.name.startswith("mt_bc_") or o.name.startswith("cu_boca"):
            o.hide_render = True
    li = bpy.data.lights.get("mt_linterna") or bpy.data.lights.new("mt_linterna", 'SPOT')
    lo = bpy.data.objects.get("mt_linterna") or bpy.data.objects.new("mt_linterna", li)
    if lo.name not in bpy.context.scene.collection.objects:
        bpy.context.scene.collection.objects.link(lo)
    li.spot_size = math.radians(55); li.spot_blend = 0.6; li.color = (1.0, 0.93, 0.82)
    lo.parent = cam; lo.location = (0.25, -0.15, 0); lo.rotation_euler = (0, 0, 0)
    lo.hide_render = False
    d = dict(pos)
    gx, gy, gz = d["cu_guarida"]
    li.energy = 0
    _foto(cam, "m02_guarida", (gx + 3, gy + 5, gz + 2.5), (gx - 2, gy + 27, gz + 3), lente=18)
    _foto(cam, "m07_nido", (gx + 4, gy + 15, gz + 4.5), (gx - 5, gy + 28, gz + 1.5), lente=24)
    cof = bpy.data.objects["mt_cu_cofre"]
    p = cof.matrix_world.translation.copy()
    fr = cof.matrix_world.to_3x3() @ Vector((0, 1, 0))
    li.energy = 300
    _foto(cam, "m03_guarida_cofre", tuple(p + fr * 6.0 + Vector((2.0, 0, 1.5))), tuple(p + Vector((0, 0, 0.2))), lente=26)
    sx, sy, sz = [q for n, q in pos if n == "cu_sala"][0]
    li.energy = 500
    _foto(cam, "m04_sala", (sx + 1.2, sy + 1.2, sz + 1.7), (sx - 8, sy + 17, sz + 3), lente=18)
    ex, ey, ez = pos[0][1]
    li.energy = 900
    _foto(cam, "m05_tunel", (ex + 0.3, ey + 1.0, ez + 1.7), (ex - 1.5, ey + 12, ez + 1.1), lente=20)
    lo.hide_render = True


def fotos_boca():
    """Las bocas de día, en una ladera de 27° (la parte de atrás del peñasco queda enterrada)."""
    for o in bpy.data.objects:
        if o.name.startswith("mt_") or o.name.split("_")[0] in ("tolmo", "colmillo", "diente", "garra"):
            o.hide_render = True
    sc = bpy.context.scene
    w = sc.world
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.55, 0.7, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    _sol("mt_sol_dia", 3.5, (-0.4, -0.6, -0.65), sombra=True)
    # la ladera: llana delante de la boca y subiendo por detrás
    me = bpy.data.meshes.get("mt_ladera_me") or bpy.data.meshes.new("mt_ladera_me")
    me.clear_geometry()
    bm = bmesh.new()
    n = 120
    vs = {}
    for i in range(n + 1):
        for j in range(n + 1):
            x = -60 + 120 * i / n
            y = -45 + 75 * j / n
            z = max(0.0, (-y - 1.0)) * 0.52 + math.sin(x * 0.15) * 0.4 * max(0.0, -y) / 20.0
            for nb, ox in (("cu_boca_a", 0.0), ("cu_boca_b", 44.0)):
                for tipo, *v in ANCLAS.get(nb, []):
                    if tipo == "rebaja" and v[0] + ox <= x <= v[1] + ox and v[2] <= -y <= v[3]:
                        z = min(z, v[4])
            vs[i, j] = bm.verts.new((x, y, z))
    for i in range(n):
        for j in range(n):
            bm.faces.new((vs[i, j], vs[i + 1, j], vs[i + 1, j + 1], vs[i, j + 1]))
    bm.to_mesh(me); bm.free()
    me.materials.clear()
    me.materials.append(_mat("mt_tierra", (0.2, 0.17, 0.12), 0.95))
    la = bpy.data.objects.get("mt_ladera") or bpy.data.objects.new("mt_ladera", me)
    if la.name not in sc.collection.objects:
        sc.collection.objects.link(la)
    la.hide_render = False
    for nombre, x in (("cu_boca_a", 0.0), ("cu_boca_b", 44.0)):
        for nn in (nombre, nombre + "_velo"):
            ob = bpy.data.objects[nn]
            ob.hide_render = False
            ob.hide_set(False)
            ob.location = (x, 0, 0)
    for o in list(bpy.data.objects):
        if o.name.startswith("mt_bc_"):
            bpy.data.objects.remove(o, do_unlink=True)
    antes = set(bpy.data.objects.keys())
    _amuebla([("cu_boca_a", Matrix.Translation((0.0, 0, 0))), ("cu_boca_b", Matrix.Translation((44.0, 0, 0)))])
    for k in set(bpy.data.objects.keys()) - antes:
        bpy.data.objects[k].name = "mt_bc_" + k[3:]
    # piloto de escala
    me = bpy.data.meshes.get("mt_piloto_me")
    if me is None:
        me = bpy.data.meshes.new("mt_piloto_me")
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.25, radius2=0.22, depth=1.55)
        bmesh.ops.translate(bm, vec=(0, 0, 0.775), verts=bm.verts)
        r = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.13)
        bmesh.ops.translate(bm, vec=(0, 0, 1.68), verts=r["verts"])
        bm.to_mesh(me); bm.free()
        me.materials.append(_mat("mt_piloto", (0.5, 0.18, 0.04), 0.6))
    pi = bpy.data.objects.get("mt_piloto") or bpy.data.objects.new("mt_piloto", me)
    if pi.name not in sc.collection.objects:
        sc.collection.objects.link(pi)
    pi.location = (2.5, 6.0, 0)
    pi.hide_render = False
    cam = _estudio_cueva()
    for o in bpy.data.objects:
        if o.name in ("mt_sol_dia", "mt_ladera", "mt_piloto") or o.name.startswith("cu_boca") or o.name.startswith("mt_bc_"):
            o.hide_render = False
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.55, 0.7, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.9
    _foto(cam, "b01_bocas", (22, 62, 16), (22, -4, 5), lente=28)
    _foto(cam, "b02_boca_a", (12, 26, 4.5), (2, -1, 3.5), lente=30)
    _foto(cam, "b03_boca_b", (38, 20, 2.2), (44, -2, 3.5), lente=26)
    _foto(cam, "b04_dentro", (0.5, 3.0, 1.7), (0.0, -8.0, 0.8), lente=22)


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[CUEVAS] %-16s %5d KB  %6d caras" % (nombre, kb, caras))
