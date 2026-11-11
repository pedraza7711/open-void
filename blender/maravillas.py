# MARAVILLAS POR PLANETA (24/10/2026): las formaciones unicas que se ven desde muy lejos.
#
# Cada tipo es una funcion de su SEMILLA: la misma semilla da siempre la misma forma, y semillas
# distintas dan formas distintas (no un modelo con variaciones de color). Aqui se hace la version
# ALTA (cientos de miles de caras) para aprobarla con fotos; el horneado al juego (normales y
# oclusion en atlas, LOD, impostor) va despues, sobre esta misma alta.
#
#   "E:/BLENDER/blender.exe" -b --factory-startup --python blender/maravillas.py -- \
#       --tipo arco --semilla 3 --salida <dir> [--vistas] [--giro 72] [--res 1280x720] [--blend]
#
# Tipos: arco (desierto y cañon), cristales (exotico, comarca de cristales), cascada (descartada),
# arbol (templado), geiser (helado), volcan (volcanico).
# Vistas: lejos, media, suelo (con la Laborer al lado para la escala) y atardecer/noche.

import bpy
import bmesh
import math
import os
import random
import sys
from mathutils import Vector, Matrix, noise

NAVE = r"E:\naves mmo\client\assets\naves\freelancer_max.glb"


# ------------------------------------------------------------ utilidades

def args():
    a = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    o = {"tipo": "arco", "semilla": 1, "salida": os.path.abspath("maravillas_salida"), "vistas": False,
         "giro": 0, "res": (1280, 720), "blend": False, "muestras": 64, "exposicion": -0.6, "solo": ""}
    i = 0
    while i < len(a):
        k = a[i]
        if k == "--tipo":
            o["tipo"] = a[i + 1]; i += 1
        elif k == "--semilla":
            o["semilla"] = int(a[i + 1]); i += 1
        elif k == "--salida":
            o["salida"] = a[i + 1]; i += 1
        elif k == "--vistas":
            o["vistas"] = True
        elif k == "--giro":
            o["giro"] = int(a[i + 1]); i += 1
        elif k == "--res":
            w, h = a[i + 1].lower().split("x"); o["res"] = (int(w), int(h)); i += 1
        elif k == "--exposicion":
            o["exposicion"] = float(a[i + 1]); i += 1
        elif k == "--solo":
            o["solo"] = a[i + 1]; i += 1
        elif k == "--blend":
            o["blend"] = True
        i += 1
    return o


def limpia():
    for ob in list(bpy.data.objects):
        bpy.data.objects.remove(ob, do_unlink=True)
    for me in list(bpy.data.meshes):
        bpy.data.meshes.remove(me)


def objeto(nombre, me):
    ob = bpy.data.objects.new(nombre, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def aplica_mod(ob, mod):
    """Aplica un modificador sin operadores (en -b no hay contexto de vista)."""
    dg = bpy.context.evaluated_depsgraph_get()
    ev = ob.evaluated_get(dg)
    me = bpy.data.meshes.new_from_object(ev)
    viejo = ob.data
    ob.modifiers.remove(mod)
    ob.data = me
    if viejo.users == 0:
        bpy.data.meshes.remove(viejo)


def remesh(ob, voxel, suave=0):
    m = ob.modifiers.new("vox", "REMESH")
    m.mode = "VOXEL"
    m.voxel_size = voxel
    m.adaptivity = 0.0
    aplica_mod(ob, m)
    if suave:
        s = ob.modifiers.new("suave", "SMOOTH")
        s.factor = 0.6
        s.iterations = suave
        aplica_mod(ob, s)


def booleana(ob, otro, op="DIFFERENCE"):
    m = ob.modifiers.new("bool", "BOOLEAN")
    m.operation = op
    m.object = otro
    m.solver = "MANIFOLD" if "MANIFOLD" in [e.identifier for e in m.bl_rna.properties["solver"].enum_items] else "EXACT"
    aplica_mod(ob, m)


_ESFERA = {}


def _esfera(seg, anillos):
    """Vertices y caras de la esfera unidad (una vez por resolucion)."""
    k = (seg, anillos)
    if k not in _ESFERA:
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=anillos, radius=1.0)
        vs = [tuple(v.co) for v in bm.verts]
        bm.verts.index_update()
        fs = [tuple(v.index for v in f.verts) for f in bm.faces]
        bm.free()
        _ESFERA[k] = (vs, fs)
    return _ESFERA[k]


def elipsoides(lista, nombre, seg=24, anillos=14):
    """Una malla con un elipsoide por elemento: (centro, radios Vector3, giro Matrix 3x3). Se monta de
    una vez (from_pydata): añadirlos de uno en uno al bmesh se volvia cuadratico con miles."""
    import numpy as np
    vs0, fs0 = _esfera(seg, anillos)
    V0 = np.array(vs0, dtype=np.float64)
    F0 = np.array(fs0, dtype=np.int64) if len(set(len(f) for f in fs0)) == 1 else None
    verts = []
    caras = []
    nv = len(vs0)
    for k, (c, r, R) in enumerate(lista):
        M = np.array(R) @ np.diag((r.x, r.y, r.z))
        verts.append(V0 @ M.T + np.array(c))
        off = k * nv
        caras.extend(tuple(i + off for i in f) for f in fs0)
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(np.concatenate(verts).tolist() if verts else [], [], caras)
    me.update()
    return objeto(nombre, me)


def marco_tangente(t):
    """Giro que lleva el eje X a la tangente `t` (con Z lo mas vertical posible)."""
    x = t.normalized()
    z = Vector((0, 0, 1))
    if abs(x.dot(z)) > 0.95:
        z = Vector((0, 1, 0))
    y = z.cross(x).normalized()
    z = x.cross(y).normalized()
    return Matrix((x, y, z)).transposed()


def smooth(a, b, x):
    t = min(1.0, max(0.0, (x - a) / (b - a)))
    return t * t * (3 - 2 * t)


def fbm(p, oct=4):
    return noise.fractal(p, 1.0, 2.0, oct, noise_basis="PERLIN_ORIGINAL")


def pon_color(me, cols):
    at = me.color_attributes.get("Col") or me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    plano = [c for col in cols for c in (col[0], col[1], col[2], 1.0)]
    at.data.foreach_set("color", plano)


def suaviza_sombreado(me):
    for p in me.polygons:
        p.use_smooth = True


# ------------------------------------------------------------ roca: estratos, fracturas y erosion

PALETAS_ARENISCA = [
    # rojo intenso
    [(0.50, 0.17, 0.07), (0.58, 0.22, 0.09), (0.66, 0.30, 0.13), (0.45, 0.15, 0.07), (0.72, 0.40, 0.20)],
    # naranja con bandas crema
    [(0.62, 0.30, 0.12), (0.70, 0.38, 0.17), (0.80, 0.62, 0.42), (0.56, 0.25, 0.10), (0.66, 0.34, 0.15)],
    # ocre y salmon
    [(0.66, 0.40, 0.20), (0.72, 0.46, 0.25), (0.62, 0.32, 0.18), (0.78, 0.56, 0.36), (0.55, 0.28, 0.15)],
]


def deforma(ob, rnd, amp, escala):
    """Deformacion grande (ruido con torsion del dominio) para que la forma no sea un tubo."""
    me = ob.data
    off = Vector((rnd.uniform(-900, 900), rnd.uniform(-900, 900), rnd.uniform(-900, 900)))
    for v in me.vertices:
        q = (v.co + off) / escala
        w = Vector((fbm(q + Vector((3.1, 0, 0)), 2), fbm(q + Vector((0, 7.7, 0)), 2), fbm(q + Vector((0, 0, 1.3)), 2)))
        v.co += w * amp
    me.update()


def esculpe_roca(ob, rnd, escala, banda=6.0, cornisa=0.6, paleta=None, base_z=0.0, bloque=14.0, oscuro=None, polvo=None):
    """Arenisca de verdad: fracturas en bloques planos (cada celda de Voronoi se adelanta o se
    retrasa un poco: aristas rectas donde se cortan), estratos de grosor variable con alguna
    cornisa en las bandas duras, erosion en dos escalas, barniz del desierto que chorrea por las
    paredes y la cima clareada. Mueve cada vertice por su normal y le da color."""
    me = ob.data
    n = len(me.vertices)
    co = [0.0] * (3 * n)
    nr = [0.0] * (3 * n)
    me.vertices.foreach_get("co", co)
    me.vertex_normals.foreach_get("vector", nr)
    paleta = paleta or PALETAS_ARENISCA[rnd.randrange(len(PALETAS_ARENISCA))]
    off = Vector((rnd.uniform(-500, 500), rnd.uniform(-500, 500), rnd.uniform(-500, 500)))
    hb = [rnd.random() for _ in range(256)]
    nuevo = [0.0] * (3 * n)
    cols = []
    for i in range(n):
        p = Vector((co[3 * i], co[3 * i + 1], co[3 * i + 2]))
        nv = Vector((nr[3 * i], nr[3 * i + 1], nr[3 * i + 2]))
        q = p + off
        lh = math.hypot(nv.x, nv.y)
        # Estratos de grosor variable: la cota se tuerce con ruido antes de cortar en bandas.
        zt = (p.z - base_z) + fbm(q / (escala * 0.8), 2) * banda * 1.6 + fbm(q / 9.0, 2) * banda * 0.25
        b = zt / banda
        fr = b - math.floor(b)
        idx = int(math.floor(b)) % 256
        dura = hb[idx] > 0.62               # solo algunas bandas dejan cornisa
        hueco = (smooth(0.7, 0.97, fr) * cornisa * lh) if dura else 0.0
        # Fracturas: celdas grandes estiradas en vertical (diaclasas), cada una a su profundidad.
        qv = Vector((q.x / bloque, q.y / bloque, q.z / (bloque * 2.6)))
        qv += Vector((fbm(q / 40.0, 2), fbm(q / 40.0 + Vector((5, 5, 5)), 2), 0)) * 0.35
        d, pts = noise.voronoi(qv, distance_metric="DISTANCE", exponent=2.5)
        c0 = pts[0]
        h = (math.sin(c0.x * 12.9898 + c0.y * 78.233 + c0.z * 37.719) * 43758.5453) % 1.0
        losa = (h - 0.5) * bloque * 0.26 * (0.3 + 0.7 * lh)
        junta = (1.0 - smooth(0.0, 0.03, d[1] - d[0])) * 0.5 * lh
        # Erosion: formas grandes y grano.
        ero = fbm(q / (escala * 0.3), 4) * escala * 0.03 + fbm(q / 2.8, 3) * 0.35
        mueve = ero + losa - hueco - junta
        p2 = p + nv * mueve
        nuevo[3 * i:3 * i + 3] = (p2.x, p2.y, p2.z)
        # Color
        # El color de la banda se funde con el de la siguiente (sin rayas de regla).
        c = Vector(paleta[idx % len(paleta)]).lerp(Vector(paleta[(idx + 1) % len(paleta)]), smooth(0.55, 1.0, fr))
        c = c * (0.86 + 0.28 * (fbm(q / 3.0, 2) * 0.5 + 0.5)) * (0.93 + 0.14 * h)
        c = c * (1.0 - 0.25 * smooth(0.0, max(cornisa, 0.01), hueco) - 0.3 * min(1.0, junta))
        # Barniz del desierto: chorreones oscuros en las paredes, que bajan de las cornisas.
        chorro = fbm(Vector((q.x / 4.0, q.y / 4.0, q.z / 60.0)), 3) * 0.5 + 0.5
        barniz = smooth(0.58, 0.8, chorro) * smooth(0.55, 0.9, lh)
        c = c.lerp(Vector(oscuro or (0.12, 0.06, 0.04)), barniz * 0.75)
        # La cima, lavada por el sol.
        cima = smooth(0.6, 0.92, nv.z)
        c = c.lerp(c * 1.12 + Vector((0.02, 0.015, 0.01)), cima * 0.4)
        # Polvo del suelo al pie (asienta la roca: sin el, parece posada encima).
        if polvo:
            c = c.lerp(Vector(polvo), (1.0 - smooth(0.0, 3.5, p.z + fbm(q / 3.0, 2) * 1.2)) * 0.8)
        cols.append((min(c.x, 1), min(c.y, 1), min(c.z, 1)))
    me.vertices.foreach_set("co", nuevo)
    me.update()
    pon_color(me, cols)
    suaviza_sombreado(me)
    cavidad(me)


def cavidad(me, fuerza=1.0, claro=0.12):
    """Oclusion por curvatura: lo concavo (grietas, huecos bajo las cornisas) se oscurece y las
    aristas salientes se aclaran un poco. Sobre el color "Col" ya puesto (numpy, rapido)."""
    import numpy as np
    n = len(me.vertices)
    co = np.empty(n * 3, dtype=np.float64)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    nr = np.empty(n * 3, dtype=np.float64)
    me.vertex_normals.foreach_get("vector", nr)
    nr = nr.reshape(n, 3)
    ed = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    a, b = ed[:, 0], ed[:, 1]
    d = co[b] - co[a]
    L = np.linalg.norm(d, axis=1) + 1e-9
    ka = np.einsum("ij,ij->i", nr[a], d) / L
    kb = np.einsum("ij,ij->i", nr[b], -d) / L
    acc = np.zeros(n)
    cnt = np.zeros(n)
    np.add.at(acc, a, ka)
    np.add.at(acc, b, kb)
    np.add.at(cnt, a, 1)
    np.add.at(cnt, b, 1)
    k = acc / np.maximum(cnt, 1)
    # Dos pasadas de desenfoque por los vecinos: la oclusion no es de un vertice.
    for _ in range(2):
        acc[:] = 0
        np.add.at(acc, a, k[b])
        np.add.at(acc, b, k[a])
        k = 0.5 * k + 0.5 * acc / np.maximum(cnt, 1)
    at = me.color_attributes["Col"]
    col = np.empty(n * 4, dtype=np.float64)
    at.data.foreach_get("color", col)
    col = col.reshape(n, 4)
    oscuro = np.clip(k * 4.0 * fuerza, 0.0, 0.55)
    claro_v = np.clip(-k * 3.0, 0.0, 1.0) * claro
    col[:, :3] *= (1.0 - oscuro)[:, None]
    col[:, :3] += claro_v[:, None] * (1.0 - col[:, :3])
    at.data.foreach_set("color", col.ravel())


def bloque_caido(lista, c, r, rnd):
    R = (Matrix.Rotation(rnd.uniform(0, math.tau), 3, "Z") @ Matrix.Rotation(rnd.uniform(-0.6, 0.6), 3, "X")
         @ Matrix.Rotation(rnd.uniform(-0.6, 0.6), 3, "Y"))
    lista.append((c, Vector((r * rnd.uniform(0.8, 1.4), r * rnd.uniform(0.7, 1.2), r * rnd.uniform(0.45, 0.8))), R))


# ------------------------------------------------------------ ARCO

def arco(semilla):
    """Arco de roca gigante sobre su aleta de arenisca. Tres maneras segun la semilla:
       0  arco esbelto y alto, exento, con contrafuertes;
       1  arco largo y bajo de vano enorme (como los arcos paisaje), dintel fino;
       2  ventana abierta en una aleta: el muro de roca sigue a los dos lados."""
    rnd = random.Random(semilla * 7919 + 11)
    estilo = semilla % 3
    if estilo == 0:
        vano = rnd.uniform(140, 190)
        alto = vano * rnd.uniform(0.9, 1.1)
        g_pie, g_cima, fondo = vano * 0.16, vano * 0.085, vano * 0.13
    elif estilo == 1:
        vano = rnd.uniform(260, 340)
        alto = vano * rnd.uniform(0.33, 0.42)
        g_pie, g_cima, fondo = vano * 0.12, vano * 0.04, vano * 0.07
    else:
        vano = rnd.uniform(100, 140)
        alto = vano * rnd.uniform(0.65, 0.85)
        g_pie, g_cima, fondo = vano * 0.22, vano * 0.18, vano * 0.18
    asim = rnd.uniform(-0.15, 0.15)
    q = rnd.uniform(0.5, 0.75)
    deriva = rnd.uniform(-0.1, 0.1) * vano
    piezas = []
    pasos = 110
    prev = None
    for k in range(pasos + 1):
        t = k / pasos
        th = math.pi * (1.0 - t)
        x = math.cos(th) * vano * 0.5
        z = (math.sin(th) ** q) * alto * (1.0 + asim * (t - 0.5) * 2.0)
        y = math.sin(math.pi * t) * deriva
        p = Vector((x, y, z))
        if prev is None:
            prev = p
            continue
        tg = p - prev
        L = tg.length
        mitad = 1.0 - abs(t - 0.5) * 2.0
        # El grosor baja deprisa desde los pies (contrafuertes) y varia a lo largo.
        perfil = smooth(0.0, 0.55, mitad)
        grosor = g_pie + (g_cima - g_pie) * perfil
        grosor *= 1.0 + fbm(Vector((t * 7.0, semilla * 1.7, 0)), 2) * 0.35
        prof = fondo * (1.25 - 0.45 * perfil) * (1.0 + fbm(Vector((t * 5.0, 0, semilla)), 2) * 0.35)
        piezas.append(((p + prev) * 0.5, Vector((L * 1.8, prof * 0.5, grosor * 0.5)), marco_tangente(tg)))
        prev = p
    # Contrafuertes: bloques que ensanchan cada pie hacia fuera y hacia los lados.
    for s in (-1, 1):
        cx = s * vano * 0.5
        for j in range(7):
            f = j / 6
            piezas.append((Vector((cx + s * g_pie * (0.2 + 0.7 * f), rnd.uniform(-fondo * 0.3, fondo * 0.3), g_pie * (0.9 - 0.6 * f))),
                           Vector((g_pie * (0.8 + 0.3 * f), fondo * (0.75 + 0.35 * f), g_pie * (0.9 - 0.25 * f))),
                           Matrix.Rotation(rnd.uniform(-0.3, 0.3), 3, "Z")))
    if estilo == 2:
        # La aleta: un muro largo de roca del que se abre la ventana.
        largo = vano * 2.4
        for j in range(16):
            f = j / 15
            x = -largo / 2 + largo * f
            h = alto * 1.1 * (0.55 + 0.45 * fbm(Vector((f * 3.0, semilla, 2.0)), 2)) * (1.0 - smooth(0.62, 1.0, abs(x) / (largo / 2)) * 0.8)
            piezas.append((Vector((x, rnd.uniform(-fondo * 0.15, fondo * 0.15), h * 0.35)),
                           Vector((largo / 11, fondo * 0.6, max(h, alto * 0.1) * 0.7)),
                           Matrix.Rotation(rnd.uniform(-0.15, 0.15), 3, "Z")))
    else:
        largo = vano
        # Taludes de derrubios al pie de cada pata (no una losa continua entre ellas).
        for s_ in (-1, 1):
            for j in range(6):
                ang = rnd.uniform(0, math.tau)
                d = rnd.uniform(0.3, 1.4) * g_pie
                piezas.append((Vector((s_ * vano * 0.5 + math.cos(ang) * d, math.sin(ang) * d * 0.8, -g_pie * 0.15)),
                               Vector((g_pie * rnd.uniform(1.0, 1.6), g_pie * rnd.uniform(0.9, 1.4), g_pie * rnd.uniform(0.35, 0.55))),
                               Matrix.Rotation(rnd.uniform(0, 6.3), 3, "Z")))
    ob = elipsoides(piezas, "Arco")
    if estilo == 2:
        # El hueco de la ventana se le resta a la aleta (y al arco).
        hueco_me = bpy.data.meshes.new("Hueco")
        bm = bmesh.new()
        bmesh.ops.create_cone(bm, cap_ends=True, segments=80, radius1=1.0, radius2=1.0, depth=fondo * 6,
                              matrix=Matrix.Rotation(math.pi / 2, 4, "X"))
        for v in bm.verts:
            v.co.x *= vano * 0.5 - g_pie * 0.6
            v.co.z *= alto - g_cima * 0.95
            if v.co.z < 0:
                v.co.z *= 0.05
            v.co.z += alto * 0.06
        bm.to_mesh(hueco_me)
        bm.free()
        oh = objeto("Hueco", hueco_me)
        booleana(ob, oh)
        bpy.data.objects.remove(oh, do_unlink=True)
    voxel = max(0.5, vano / 380.0)
    remesh(ob, voxel * 1.6, suave=6)
    deforma(ob, rnd, amp=vano * 0.035, escala=vano * 0.35)
    remesh(ob, voxel, suave=2)
    esculpe_roca(ob, rnd, escala=vano * 0.25, banda=rnd.uniform(3.5, 7.0), cornisa=rnd.uniform(0.6, 1.3),
                 base_z=-vano * 0.1, bloque=rnd.uniform(10.0, 18.0), polvo=(0.52, 0.32, 0.18))
    # Bloques caidos al pie.
    caidos = []
    for _ in range(rnd.randint(18, 30)):
        s = rnd.choice((-1, 1))
        c = Vector((s * vano * 0.5 + rnd.uniform(-g_pie * 3, g_pie * 3), rnd.uniform(-fondo * 2.5, fondo * 2.5), 0.0))
        r = rnd.uniform(1.5, g_pie * 0.3)
        c.z = r * 0.15
        bloque_caido(caidos, c, r, rnd)
    oc = elipsoides(caidos, "Caidos", seg=14, anillos=8)
    remesh(oc, 0.3, suave=2)
    esculpe_roca(oc, random.Random(semilla + 5), escala=6.0, banda=1.5, cornisa=0.15, bloque=2.5, polvo=(0.52, 0.32, 0.18))
    return [ob, oc], {"ancho": max(vano + g_pie * 2, largo * 0.7), "alto": alto + g_cima, "fondo": fondo,
                      "centro": Vector((0, 0, alto * 0.45)), "suelo": "arena", "pie": Vector((vano * 0.5 + g_pie * 3.5, 0, 0))}


# ------------------------------------------------------------ CRISTALES

COLORES_CRISTAL = [(0.50, 0.20, 0.95), (0.15, 0.80, 0.95), (1.0, 0.50, 0.12), (0.25, 0.95, 0.45), (0.95, 0.22, 0.50)]


# Los niveles de detalle del juego (maravillas_juego.py): los prismas mas cortos que esto se quitan
# DESPUES de hacerlos, asi el azar sigue la misma secuencia y lo que queda esta en su sitio.
LARGO_MIN = [0.0]


def prisma(bm, base, eje, largo, radio, lados, rnd, punta=0.22, girado=0.0, rota=False):
    """Prisma de cristal facetado: cuerpo con caras un poco desiguales, un anillo intermedio
    (las caras no son perfectamente rectas) y punta piramidal; o punta ROTA (corte oblicuo)."""
    antes = set(bm.verts)
    _prisma(bm, base, eje, largo, radio, lados, rnd, punta, girado, rota)
    if largo < LARGO_MIN[0]:
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v not in antes], context="VERTS")


def _prisma(bm, base, eje, largo, radio, lados, rnd, punta, girado, rota):
    eje = eje.normalized()
    a = Vector((0, 0, 1)) if abs(eje.z) < 0.9 else Vector((1, 0, 0))
    u = eje.cross(a).normalized()
    v = eje.cross(u).normalized()
    radios = [radio * rnd.uniform(0.75, 1.2) for _ in range(lados)]
    l_cuerpo = largo * (1.0 - punta)
    anillos = []
    for f, ens in ((0.0, 1.06), (0.45, rnd.uniform(0.96, 1.04)), (1.0, rnd.uniform(0.82, 0.95))):
        anillo = []
        for k in range(lados):
            ang = girado + math.tau * k / lados
            d = (u * math.cos(ang) + v * math.sin(ang))
            anillo.append(bm.verts.new(base + eje * l_cuerpo * f + d * radios[k] * ens))
        anillos.append(anillo)
    for j in range(2):
        for k in range(lados):
            k2 = (k + 1) % lados
            bm.faces.new((anillos[j][k], anillos[j][k2], anillos[j + 1][k2], anillos[j + 1][k]))
    if rota:
        # Corte oblicuo: un plano inclinado cierra el prisma un poco por encima del cuerpo.
        n_corte = (eje + u * rnd.uniform(-0.6, 0.6) + v * rnd.uniform(-0.6, 0.6)).normalized()
        tapa = []
        for k in range(lados):
            p = anillos[2][k].co
            alt = -((p - (base + eje * l_cuerpo)).dot(n_corte)) / max(0.2, eje.dot(n_corte))
            tapa.append(bm.verts.new(p + eje * max(0.0, alt + largo * punta * 0.3)))
        for k in range(lados):
            k2 = (k + 1) % lados
            bm.faces.new((anillos[2][k], anillos[2][k2], tapa[k2], tapa[k]))
        bm.faces.new(tapa)
    else:
        tope = bm.verts.new(base + eje * largo + u * radio * rnd.uniform(-0.12, 0.12) + v * radio * rnd.uniform(-0.12, 0.12))
        for k in range(lados):
            k2 = (k + 1) % lados
            bm.faces.new((anillos[2][k], anillos[2][k2], tope))
    bm.faces.new(list(reversed(anillos[0])))


def racimo(bm, centro, largo, rnd, abierto=0.6, n=None, radio_rel=0.09, mayores=1):
    """Una o varias espigas mayores y su corona de espigas menores abiertas hacia fuera."""
    lados = rnd.choice((6, 6, 6, 5, 8))
    for m in range(mayores):
        ang = rnd.uniform(0, math.tau)
        incl = 0.0 if m == 0 else rnd.uniform(0.25, 0.6)
        eje = Vector((math.cos(ang) * math.sin(incl) + rnd.uniform(-0.1, 0.1), math.sin(ang) * math.sin(incl) + rnd.uniform(-0.1, 0.1), math.cos(incl)))
        l = largo * (1.0 if m == 0 else rnd.uniform(0.45, 0.8))
        desp = Vector((math.cos(ang), math.sin(ang), 0)) * largo * radio_rel * (0 if m == 0 else rnd.uniform(1.0, 2.2))
        prisma(bm, centro + desp - Vector((0, 0, l * 0.06)), eje, l, l * radio_rel * rnd.uniform(0.85, 1.15), lados, rnd,
               punta=rnd.uniform(0.14, 0.26), girado=rnd.uniform(0, 1), rota=(m > 0 and rnd.random() < 0.3))
    for _ in range(n if n is not None else rnd.randint(7, 14)):
        ang = rnd.uniform(0, math.tau)
        incl = rnd.uniform(0.25, abierto * 1.4)
        e = Vector((math.cos(ang) * math.sin(incl), math.sin(ang) * math.sin(incl), math.cos(incl)))
        l = largo * rnd.uniform(0.15, 0.55)
        b = centro + Vector((math.cos(ang), math.sin(ang), 0)) * largo * radio_rel * rnd.uniform(0.6, 2.6) - Vector((0, 0, l * 0.08))
        prisma(bm, b, e, l, l * radio_rel * rnd.uniform(0.9, 1.5), rnd.choice((6, 6, 5)), rnd, punta=rnd.uniform(0.16, 0.3),
               girado=rnd.uniform(0, 1), rota=rnd.random() < 0.2)


def cristales(semilla, bisel=True, solo_cristal=False):
    """Geoda gigante: un afloramiento de roca oscura y fracturada del que salen en abanico varias
    espigas mayores (la central de 90-190 m) y decenas de menores; alrededor, racimos cada vez mas
    pequeños y cientos de esquirlas sueltas por el suelo."""
    rnd = random.Random(semilla * 104729 + 3)
    color = COLORES_CRISTAL[semilla % len(COLORES_CRISTAL)]
    L = rnd.uniform(95, 185)
    bm = bmesh.new()
    racimo(bm, Vector((0, 0, L * 0.04)), L, rnd, abierto=rnd.uniform(0.55, 0.85), n=rnd.randint(22, 34),
           radio_rel=0.085, mayores=rnd.randint(3, 5))
    # Racimos satelite sobre el afloramiento y el campo.
    radio_campo = L * rnd.uniform(1.6, 2.4)
    for _ in range(rnd.randint(8, 12)):
        ang = rnd.uniform(0, math.tau)
        d = rnd.uniform(L * 0.25, L * 0.6)
        racimo(bm, Vector((math.cos(ang) * d, math.sin(ang) * d, L * 0.03)), L * rnd.uniform(0.18, 0.4), rnd,
               abierto=0.8, n=rnd.randint(4, 9), mayores=rnd.randint(1, 2))
    for _ in range(rnd.randint(40, 60)):
        ang = rnd.uniform(0, math.tau)
        d = L * 0.55 + (radio_campo - L * 0.55) * (rnd.random() ** 1.3)
        c = Vector((math.cos(ang) * d, math.sin(ang) * d, 0))
        l = L * rnd.uniform(0.03, 0.2) * (1.25 - d / radio_campo)
        racimo(bm, c, max(2.5, l), rnd, abierto=rnd.uniform(0.6, 0.95), n=rnd.randint(2, 6))
    # Esquirlas sueltas: tumbadas o clavadas.
    for _ in range(rnd.randint(260, 360)):
        ang = rnd.uniform(0, math.tau)
        d = L * 0.4 + radio_campo * 1.1 * (rnd.random() ** 0.8)
        c = Vector((math.cos(ang) * d, math.sin(ang) * d, -0.2))
        e = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.1, 0.9)))
        l = rnd.uniform(0.6, 3.5)
        prisma(bm, c, e, l, l * 0.14, 6, rnd, punta=0.3, girado=rnd.uniform(0, 1), rota=rnd.random() < 0.5)
    me = bpy.data.meshes.new("Cristales")
    bm.to_mesh(me)
    bm.free()
    oc = objeto("Cristales", me)
    if bisel:
        bev = oc.modifiers.new("bisel", "BEVEL")
        bev.width = 0.12
        bev.segments = 2 if bisel is True else int(bisel)
        bev.limit_method = "ANGLE"
        bev.angle_limit = math.radians(25)
        aplica_mod(oc, bev)
    # "Cara": un valor al azar por faceta (cada cara su tono y su brillo).
    rc = random.Random(semilla + 77)
    cara = oc.data.attributes.new("Cara", "FLOAT", "FACE")
    cara.data.foreach_set("value", [rc.random() for _ in range(len(oc.data.polygons))])
    # "Col": rojo = altura relativa (brillo hacia la punta), verde = azar por vertice (vetas).
    pon_color(oc.data, [(max(0.0, v.co.z) / L, (math.sin(v.co.x * 0.37 + v.co.y * 0.21) * 0.5 + 0.5), 0) for v in oc.data.vertices])
    if solo_cristal:
        return [oc], {"alto": L, "color": color, "radio_campo": radio_campo}
    # El afloramiento: roca oscura fracturada, ancho y no muy alto, con bloques alrededor.
    piezas = []
    for _ in range(26):
        ang = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, L * 0.55) ** 1.0
        piezas.append((Vector((math.cos(ang) * d, math.sin(ang) * d, -L * 0.03)),
                       Vector((L * rnd.uniform(0.16, 0.3), L * rnd.uniform(0.16, 0.3), L * rnd.uniform(0.06, 0.16))),
                       Matrix.Rotation(rnd.uniform(0, 6.3), 3, "Z")))
    om = elipsoides(piezas, "Afloramiento")
    remesh(om, max(0.5, L / 240), suave=3)
    deforma(om, rnd, amp=L * 0.03, escala=L * 0.3)
    remesh(om, max(0.45, L / 300), suave=1)
    esculpe_roca(om, rnd, escala=L * 0.2, banda=3.0, cornisa=0.4, bloque=6.0,
                 paleta=[(0.09, 0.08, 0.10), (0.12, 0.10, 0.13), (0.07, 0.07, 0.08), (0.15, 0.12, 0.15)],
                 oscuro=(0.03, 0.03, 0.04), polvo=(0.10, 0.09, 0.12))
    sueltas = []
    for _ in range(rnd.randint(24, 40)):
        ang = rnd.uniform(0, math.tau)
        d = L * 0.6 + radio_campo * 1.4 * (rnd.random() ** 0.9)
        r = rnd.uniform(2.0, L * 0.07)
        bloque_caido(sueltas, Vector((math.cos(ang) * d, math.sin(ang) * d, r * 0.1)), r, rnd)
    ob_s = elipsoides(sueltas, "Bloques", seg=14, anillos=8)
    remesh(ob_s, 0.35, suave=2)
    esculpe_roca(ob_s, random.Random(semilla + 9), escala=6.0, banda=1.6, cornisa=0.2, bloque=2.5,
                 paleta=[(0.09, 0.08, 0.10), (0.12, 0.10, 0.13), (0.07, 0.07, 0.08)], oscuro=(0.03, 0.03, 0.04),
                 polvo=(0.10, 0.09, 0.12))
    return [oc, om, ob_s], {"ancho": radio_campo * 0.9, "alto": L, "fondo": radio_campo * 0.9, "centro": Vector((0, 0, L * 0.38)),
                      "suelo": "exotico", "color": color, "pie": Vector((L * 1.0, -L * 0.45, 0))}


# ------------------------------------------------------------ CASCADA

PALETA_GRANITO = [(0.27, 0.26, 0.24), (0.33, 0.32, 0.29), (0.22, 0.21, 0.20), (0.38, 0.36, 0.32), (0.30, 0.28, 0.25)]
MUSGO = (0.10, 0.17, 0.05)
HIERBA = (0.16, 0.24, 0.07)


def relieve_solido(nombre, h, x0, x1, y0, y1, paso, fondo=-12.0):
    """Un solido a partir de un campo de alturas h(x, y): la rejilla de arriba y su copia en `fondo`,
    cosidas por el borde. Luego se remallea por voxeles (los saltos verticales quedan pared)."""
    nx = int((x1 - x0) / paso) + 1
    ny = int((y1 - y0) / paso) + 1
    bm = bmesh.new()
    arriba = []
    abajo = []
    for j in range(ny):
        fa, fb = [], []
        y = y0 + j * paso
        for i in range(nx):
            x = x0 + i * paso
            fa.append(bm.verts.new((x, y, max(h(x, y), fondo + 0.5))))
            fb.append(bm.verts.new((x, y, fondo)))
        arriba.append(fa)
        abajo.append(fb)
    for j in range(ny - 1):
        for i in range(nx - 1):
            bm.faces.new((arriba[j][i], arriba[j][i + 1], arriba[j + 1][i + 1], arriba[j + 1][i]))
            bm.faces.new((abajo[j][i], abajo[j + 1][i], abajo[j + 1][i + 1], abajo[j][i + 1]))
    borde = [(0, i) for i in range(nx - 1)] + [(j, nx - 1) for j in range(ny - 1)] + \
        [(ny - 1, i) for i in range(nx - 1, 0, -1)] + [(j, 0) for j in range(ny - 1, 0, -1)]
    for k in range(len(borde)):
        a = borde[k]
        b = borde[(k + 1) % len(borde)]
        bm.faces.new((arriba[a[0]][a[1]], abajo[a[0]][a[1]], abajo[b[0]][b[1]], arriba[b[0]][b[1]]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    return objeto(nombre, me)


def musgo_y_humedad(me, saltos, rnd, cima=None):
    """Sobre el color de la roca: musgo y hierba en lo que mira arriba (mas en las repisas), y la roca
    mojada y oscura junto a cada salto de agua (con algo de verdin en el borde de lo mojado)."""
    import numpy as np
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    nr = np.empty(n * 3)
    me.vertex_normals.foreach_get("vector", nr)
    nr = nr.reshape(n, 3)
    at = me.color_attributes["Col"]
    col = np.empty(n * 4)
    at.data.foreach_get("color", col)
    col = col.reshape(n, 4)
    off = Vector((rnd.uniform(-500, 500), rnd.uniform(-500, 500), 0))
    ruido = np.array([fbm((Vector(c) + off) / 9.0, 3) for c in co])
    ruido2 = np.array([fbm((Vector(c) + off) / 40.0, 2) for c in co])
    # Normal de la forma grande: la de cada vertice promediada con sus vecinos muchas veces.
    ed = np.empty(len(me.edges) * 2, dtype=np.int64)
    me.edges.foreach_get("vertices", ed)
    ed = ed.reshape(-1, 2)
    nz = nr[:, 2].copy()
    cnt = np.zeros(n)
    np.add.at(cnt, ed[:, 0], 1)
    np.add.at(cnt, ed[:, 1], 1)
    for _ in range(12):
        acc = np.zeros(n)
        np.add.at(acc, ed[:, 0], nz[ed[:, 1]])
        np.add.at(acc, ed[:, 1], nz[ed[:, 0]])
        nz = 0.4 * nz + 0.6 * acc / np.maximum(cnt, 1)
    arriba = np.clip((nz - 0.5) / 0.3, 0.0, 1.0)
    verde = np.clip(arriba * (0.75 + 0.6 * ruido) + 0.25 * ruido2, 0.0, 1.0)
    if cima:
        # El mismo verde que el paisaje de alrededor (sin costura de color con la rejilla).
        tono = np.array([cima(c[0], c[1], c[2]) for c in co])
        verde = np.clip(arriba * 1.15, 0.0, 1.0)
        col[:, :3] = col[:, :3] * (1.0 - verde[:, None]) + tono * verde[:, None]
    else:
        tono = np.where((ruido2 > 0.1)[:, None], np.array(HIERBA), np.array(MUSGO))
        col[:, :3] = col[:, :3] * (1.0 - verde[:, None]) + tono * (0.75 + 0.5 * (ruido[:, None] * 0.5 + 0.5)) * verde[:, None]
    # Mojado: cerca de la cortina (en x) y por debajo del labio.
    for (xs, ys, z0, ancho) in saltos:
        d = np.sqrt(((co[:, 0] - xs) / (ancho * 1.6)) ** 2 + ((co[:, 1] - ys) / (ancho * 2.5)) ** 2)
        moja = np.clip(1.0 - d, 0.0, 1.0) * (co[:, 2] < z0 + 2.0)
        col[:, :3] *= (1.0 - 0.55 * moja)[:, None]
        borde = np.clip(1.0 - np.abs(d - 0.9) / 0.25, 0.0, 1.0) * (co[:, 2] < z0)
        col[:, :3] = col[:, :3] * (1.0 - 0.5 * borde[:, None]) + np.array((0.06, 0.12, 0.04)) * 0.5 * borde[:, None]
    at.data.foreach_set("color", col.ravel())


def cortina(nombre, lab, z_fin, ancho, rnd, capas=4, empuje=4.0, abre=0.6):
    """La cortina de agua: cintas que salen del labio con algo de velocidad y caen en parabola, se abren
    un poco al bajar y ondulan. UV: u a lo ancho, v a lo largo (el juego la hara correr)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    caida = max(lab.z - z_fin, 1.0)
    ny = max(24, int(caida / 3.0))
    nx = max(6, int(ancho / 2.5))
    for c in range(capas):
        sem = Vector((rnd.uniform(-99, 99), rnd.uniform(-99, 99), c * 7.0))
        filas = []
        for j in range(ny + 1):
            t = j / ny
            z = lab.z - caida * t
            caido = lab.z - z
            vy = empuje * (0.8 + 0.25 * c)
            y = lab.y - vy * math.sqrt(2.0 * caido / 9.8) - c * 0.9
            w = ancho * (1.0 + abre * t) * (1.0 - 0.12 * c)
            fila = []
            for i in range(nx + 1):
                u = i / nx
                x = lab.x + (u - 0.5) * w
                ond = fbm(Vector((x * 0.08, z * 0.03, 0)) + sem, 2)
                fila.append(bm.verts.new((x + ond * 1.5 * t, y + ond * 2.0 * (0.3 + t), z)))
            filas.append(fila)
        for j in range(ny):
            for i in range(nx):
                f = bm.faces.new((filas[j][i], filas[j][i + 1], filas[j + 1][i + 1], filas[j + 1][i]))
                for lp, (a, b) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                    lp[uv].uv = (a / nx, b / ny * caida / 40.0 + c * 0.37)
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    ob = objeto(nombre, me)
    suaviza_sombreado(me)
    at = me.attributes.new("caida", "FLOAT", "POINT")
    at.data.foreach_set("value", [max(0.0, min(1.0, (lab.z - v.co.z) / caida)) for v in me.vertices])
    return ob


def lamina(nombre, contorno, z):
    """Una lamina de agua plana con ese contorno (lista de (x, y))."""
    bm = bmesh.new()
    vs = [bm.verts.new((x, y, z)) for x, y in contorno]
    f = bm.faces.new(vs)
    bmesh.ops.triangulate(bm, faces=[f])
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    return objeto(nombre, me)


def circulo(cx, cy, r, n=48, rnd=None, irregular=0.12):
    out = []
    for k in range(n):
        a = math.tau * k / n
        f = 1.0 + (fbm(Vector((math.cos(a) * 2.0, math.sin(a) * 2.0, cx * 0.01)), 2) * irregular if rnd else 0.0)
        out.append((cx + math.cos(a) * r * f, cy + math.sin(a) * r * f))
    return out


ARBOLES = r"E:\naves mmo\client\assets\vegetacion\arboles_estilizados.glb"
_ESPECIES = {}


def especies(prefijos):
    """Las especies del juego cuyo nombre empieza por alguno de `prefijos` (sin sus sombras)."""
    if not _ESPECIES:
        antes = set(bpy.data.objects)
        bpy.ops.import_scene.gltf(filepath=ARBOLES)
        for o in [o for o in bpy.data.objects if o not in antes]:
            if o.type == "MESH" and o.name.startswith("estil_") and not o.name.endswith("_sombra"):
                o.location = (0, 0, -5000)
                o.hide_render = True
                _ESPECIES[o.name] = o
            else:
                bpy.data.objects.remove(o, do_unlink=True)
    return [o for n, o in sorted(_ESPECIES.items()) if any(n.startswith(p) for p in prefijos)]


def siembra(puntos, rnd, arboles, arbustos, evita=("Lago", "Canal", "Poza", "Cortina", "Rocio", "Nave", "Rio")):
    """Un arbol (o arbusto) en cada punto (x, y, alto), posado con un rayo desde arriba sobre lo que
    haya (roca o suelo), nunca en una pared ni en el agua. Copias enlazadas: la malla es la misma."""
    dg = bpy.context.evaluated_depsgraph_get()
    sc = bpy.context.scene
    puestos = []
    for (x, y, alto) in puntos:
        ok, loc, nor, _i, ob, _m = sc.ray_cast(dg, Vector((x, y, 2000.0)), Vector((0, 0, -1)))
        if not ok or ob is None or any(ob.name.startswith(e) for e in evita) or nor.z < 0.82:
            continue
        lista = arbustos if alto < 4.0 else arboles
        src = lista[rnd.randrange(len(lista))]
        o = src.copy()
        o.hide_render = False
        sc.collection.objects.link(o)
        k = alto / max(src.dimensions.z, 0.01)
        o.scale = (k, k, k)
        o.rotation_euler = (0, 0, rnd.uniform(0, math.tau))
        o.location = loc - Vector((0, 0, 0.3))
        puestos.append((round(loc.x, 1), round(loc.y, 1), round(loc.z, 1), round(alto, 1), src.name))
    return puestos


def cortina_borde(nombre, pts, dirs, z_fin, rnd, capas=4, empuje=4.0, abre=0.04):
    """La cortina a lo largo de un BORDE (la herradura o un labio recto): de cada punto del labio sale
    el agua hacia `dirs` (horizontal) y cae en parabola hasta z_fin. UV: u a lo largo del borde, v a lo
    largo de la caida; atributo "caida" (0 labio, 1 abajo)."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    z0 = pts[0].z
    caida = max(z0 - z_fin, 1.0)
    ny = max(24, int(caida / 3.0))
    nx = len(pts) - 1
    largo = sum((pts[i + 1] - pts[i]).length for i in range(nx))
    cum = [0.0]
    for i in range(nx):
        cum.append(cum[-1] + (pts[i + 1] - pts[i]).length)
    vals = []
    for c in range(capas):
        sem = Vector((rnd.uniform(-99, 99), rnd.uniform(-99, 99), c * 7.0))
        filas = []
        for j in range(ny + 1):
            t = j / ny
            z = z0 - caida * t
            sale = empuje * (0.8 + 0.25 * c) * math.sqrt(2.0 * (z0 - z) / 9.8) + c * 0.9
            fila = []
            for i in range(nx + 1):
                p, d = pts[i], dirs[i]
                ond = fbm(Vector((cum[i] * 0.05, z * 0.03, 0)) + sem, 2)
                lado = Vector((-d.y, d.x, 0)) * (cum[i] - largo * 0.5) * abre * t
                q = p + d * (sale + ond * 2.5 * (0.3 + t)) + lado
                fila.append(bm.verts.new((q.x, q.y, z)))
                vals.append(t)
            filas.append(fila)
        for j in range(ny):
            for i in range(nx):
                f = bm.faces.new((filas[j][i], filas[j][i + 1], filas[j + 1][i + 1], filas[j + 1][i]))
                for lp, (a, b) in zip(f.loops, ((i, j), (i + 1, j), (i + 1, j + 1), (i, j + 1))):
                    lp[uv].uv = (cum[a] / max(largo, 1.0), b / ny * caida / 40.0 + c * 0.37)
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    ob = objeto(nombre, me)
    suaviza_sombreado(me)
    at = me.attributes.new("caida", "FLOAT", "POINT")
    at.data.foreach_set("value", vals)
    return ob


def cinta_rio(nombre, centro, ancho, z_de, paso=8.0):
    """La lamina de un rio: una cinta por su eje (lista de (x, y)) con su ancho y la cota del agua en
    cada punto. UV: u de orilla a orilla, v a lo largo (en metros / 40): el juego la hara correr."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    izq, der, vs = [], [], []
    acum = 0.0
    for i, (x, y) in enumerate(centro):
        if i:
            acum += math.hypot(x - centro[i - 1][0], y - centro[i - 1][1])
        a = centro[max(0, i - 1)]
        b = centro[min(len(centro) - 1, i + 1)]
        tx, ty = b[0] - a[0], b[1] - a[1]
        l = math.hypot(tx, ty) or 1.0
        nx, ny = -ty / l, tx / l
        w = ancho(x, y) * 0.5
        z = z_de(x, y)
        izq.append(bm.verts.new((x + nx * w, y + ny * w, z)))
        der.append(bm.verts.new((x - nx * w, y - ny * w, z)))
        vs.append(acum)
    for i in range(len(centro) - 1):
        f = bm.faces.new((izq[i], der[i], der[i + 1], izq[i + 1]))
        for lp, (u, v) in zip(f.loops, ((0, vs[i]), (1, vs[i]), (1, vs[i + 1]), (0, vs[i + 1]))):
            lp[uv].uv = (u, v / 40.0)
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    return objeto(nombre, me)


def paisaje(nombre, h, x0, x1, y0, y1, paso, hueco=None, color=None):
    """El terreno de alrededor (una rejilla de alturas, sin remallar) con su color por vertice.
    `hueco(x, y)`: True donde va el nucleo remallado (ahi no se ponen caras)."""
    nx = int((x1 - x0) / paso) + 1
    ny = int((y1 - y0) / paso) + 1
    bm = bmesh.new()
    vs = []
    for j in range(ny):
        y = y0 + j * paso
        fila = []
        for i in range(nx):
            x = x0 + i * paso
            fila.append(bm.verts.new((x, y, h(x, y))))
        vs.append(fila)
    for j in range(ny - 1):
        for i in range(nx - 1):
            cx, cy = x0 + (i + 0.5) * paso, y0 + (j + 0.5) * paso
            if hueco and hueco(cx, cy):
                continue
            bm.faces.new((vs[j][i], vs[j][i + 1], vs[j + 1][i + 1], vs[j + 1][i]))
    sueltos = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=sueltos, context="VERTS")
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    ob = objeto(nombre, me)
    suaviza_sombreado(me)
    if color:
        me.update()
        cols = color(me)
        pon_color(me, cols)
    return ob


def cascada(semilla):
    """Un rio de montaña de buen caudal salta por el borde de una meseta. Lo que se ve es un PAISAJE:
    la llanura de abajo, el escalon (cantil donde cae el agua; ladera que se funde con el terreno lejos
    de el), la meseta con montañas nevadas detras, el valle por el que baja el rio con sus afluentes,
    el salto, la poza y el rio que sigue llanura abajo. El NUCLEO (el cantil y su entorno) va remallado
    y esculpido; el resto es una rejilla de alturas (en el juego, el terreno del planeta).
    Tres maneras segun la semilla:
       0  herradura: el rio se abre y cae por todo el borde de un anfiteatro;
       1  escalonada: cae a una repisa y de alli, por un segundo labio, a la llanura;
       2  dividida: un labio ancho y recto partido por islotes de roca con arboles."""
    rnd = random.Random(semilla * 31337 + 7)
    estilo = semilla % 3
    H = rnd.uniform(120, 175)
    W = rnd.uniform(75, 110)                      # ancho del rio aguas arriba
    off = Vector((rnd.uniform(-300, 300), rnd.uniform(-300, 300), 0))
    lab_x = 0.0
    if estilo == 2:
        Ra = rnd.uniform(220, 300)                 # arco muy abierto: labio casi recto
        yc = -Ra * 0.82
    else:
        Ra = rnd.uniform(70, 105)
        yc = Ra * 0.3
    H2 = H * rnd.uniform(0.42, 0.55)               # la repisa de la escalonada
    y_atras_ = yc + Ra
    y2 = yc - Ra * 1.15                            # su labio (recto, delante)
    islas = [lab_x - Ra * 0.36, lab_x + Ra * 0.3] if estilo == 2 else []

    def nf(x, y, z, esc, oct=2):
        return fbm(Vector((x / esc, y / esc, z)) + off, oct)

    # --- El borde del escalon y el rio ---
    def borde(x):
        dx = x - lab_x
        b = nf(x, 1.0, 1.0, 420.0, 3) * 70.0 + nf(x, 2.0, 2.0, 60.0) * 8.0
        if abs(dx) < Ra:
            arco = yc + math.sqrt(Ra * Ra - dx * dx)
            b = arco + (b - arco) * smooth(Ra * 0.75, Ra, abs(dx))
        for xi in islas:
            b -= 30.0 * (1.0 - smooth(9.0, 24.0, abs(x - xi)))
        return b

    y_atras = yc + Ra                               # el fondo de la herradura
    def rio_x(y):
        return lab_x + 150.0 * nf(y, 3.0, 3.0, 650.0) * smooth(0.0, 300.0, y - y_atras)

    ancho_borde = 2.0 * Ra * (0.92 if estilo != 2 else 0.62)

    def rio_w(y):
        return W + (ancho_borde - W) * (1.0 - smooth(y_atras + 10.0, y_atras + 180.0, y))

    y_poza = yc - Ra * 0.15 if estilo != 2 else y_atras_ - 45.0
    y_poza2 = y2 - 45.0

    def abajo_x(y):
        y0 = y_poza2 if estilo == 1 else y_poza
        return lab_x + 170.0 * nf(y, 4.0, 4.0, 600.0) * smooth(0.0, 260.0, y0 - y)

    trib = [(rnd.uniform(-650, -380), rnd.uniform(650, 900)), (rnd.uniform(380, 650), rnd.uniform(800, 1100))]

    def trib_x(k, y):
        xs, ys = trib[k]
        f = (y - ys) / 900.0
        return rio_x(ys) + (xs - rio_x(ys)) * max(0.0, min(1.0, f)) + 40.0 * nf(y, 5.0 + k, 1.0, 200.0)

    # --- El relieve ---
    def h_base(x, y):
        dx = x - lab_x
        bajo = nf(x, y, 6.0, 380.0, 3) * 10.0 + nf(x, y, 7.0, 70.0) * 1.5 - smooth(-200.0, -1600.0, y) * 25.0
        alto = H + nf(x, y, 8.0, 300.0, 3) * 12.0 + max(0.0, y - 250.0) * 0.035
        # Montañas detras, con el valle del rio y de sus afluentes abierto.
        valle = smooth(W * 0.6, W * 0.6 + 420.0, abs(x - rio_x(y)))
        for k in range(2):
            if y > trib[k][1] - 60.0:
                valle = min(valle, smooth(20.0, 260.0, abs(x - trib_x(k, y))))
        cresta = 1.0 - abs(nf(x, y, 9.0, 760.0, 4)) * 1.25
        monte = smooth(650.0, 1500.0, y) * max(0.0, cresta) ** 1.25 * 420.0 * valle
        monte += smooth(600.0, 1500.0, y) * (nf(x, y, 10.0, 260.0, 3) * 0.5 + 0.5) * 110.0 * valle
        alto += monte
        # Lejos de la caida el escalon se tumba en ladera (se funde con el terreno).
        L = 2.5 + 160.0 * smooth(Ra + 50.0, Ra + 300.0, abs(dx)) + 120.0 * smooth(Ra + 300.0, 1100.0, abs(dx))
        b = borde(x) + nf(x, 3.0, 13.0, 140.0) * 40.0 * smooth(Ra + 40.0, Ra + 300.0, abs(dx))
        t = smooth(b - L * 0.15, b + L, y)
        z = bajo * (1.0 - t) + alto * t
        # En la ladera: barrancos y lomos (que no sea una rampa lisa).
        lad = t * (1.0 - t) * 4.0 * smooth(Ra + 40.0, Ra + 250.0, abs(dx))
        if lad > 0.01:
            z += (abs(nf(x, y, 14.0, 70.0, 3)) - 0.25) * 28.0 * lad
        if estilo == 1 and abs(dx) < Ra * 1.25 and y < b + 2.0:
            # La repisa: de su labio (y2) al fondo de la herradura.
            b2 = y2 + nf(x, 1.0, 11.0, 50.0) * 6.0
            t2 = smooth(b2, b2 + 2.5, y) * (1.0 - smooth(Ra * 1.0, Ra * 1.25, abs(dx)))
            z = max(z, bajo * (1.0 - t2) + H2 * t2)
        # Talud de derrubios al pie del cantil (no delante del salto).
        if y < b and abs(dx) < 900:
            alto_t = H * 0.12 * smooth(Ra * 0.9, Ra * 1.6, abs(dx)) * (1.0 - smooth(Ra + 60.0, Ra + 260.0, abs(dx)))
            if alto_t > 0.5:
                largo_t = alto_t * 2.3
                resto = max(0.0, 1.0 - (b - y) / largo_t)
                if resto > 0.0:
                    z = max(z, bajo + alto_t * resto ** 1.4 + nf(x, y, 12.0, 9.0) * 1.2 * resto)
        # Los islotes de la dividida, algo mas altos que la meseta.
        for xi in islas:
            if y > borde(xi) - 5.0 and y < y_atras + 80.0:
                z += 7.0 * (1.0 - smooth(10.0, 26.0, abs(x - xi))) * (1.0 - smooth(y_atras + 20.0, y_atras + 80.0, y))
        return z

    def cauce(x, y):
        """Lo que se hunde el lecho de los rios en (x, y)."""
        d = 0.0
        if y > y_atras - 30.0:
            w = rio_w(y)
            k = 1.0 - smooth(w * 0.42, w * 0.62, abs(x - rio_x(y)))
            if islas and y < y_atras + 90.0:
                for xi in islas:
                    k *= smooth(10.0, 22.0, abs(x - xi))
            d = max(d, 4.0 * k)
            for kk in range(2):
                if y > trib[kk][1] - 80.0:
                    d = max(d, 2.5 * (1.0 - smooth(5.0, 10.0, abs(x - trib_x(kk, y)))))
        yp = y_poza2 if estilo == 1 else y_poza
        if y < yp + 10.0:
            d = max(d, 3.0 * (1.0 - smooth(W * 0.35, W * 0.5, abs(x - abajo_x(y)))))
        rp = Ra * 0.72 if estilo != 2 else ancho_borde * 0.32
        d = max(d, 6.0 * (1.0 - smooth(rp * 0.75, rp * 1.05, math.hypot(x - lab_x, (y - y_poza) * (1.0 if estilo != 2 else 2.2)))))
        if estilo == 1:
            d = max(d, 4.0 * (1.0 - smooth(Ra * 0.35, Ra * 0.55, math.hypot(x - lab_x, (y - (y2 + yc + Ra) * 0.5) * 0.8))))
            d = max(d, 5.0 * (1.0 - smooth(W * 0.4, W * 0.6, math.hypot(x - lab_x, (y - y_poza2) * 1.3))))
        return d

    def h(x, y):
        return h_base(x, y) - cauce(x, y)

    def verde_paisaje(x, y, z):
        r1 = nf(x, y, 20.0, 40.0)
        r2 = nf(x, y, 21.0, 160.0)
        c = Vector(HIERBA).lerp(Vector(MUSGO), smooth(-0.2, 0.4, r2)) * (0.85 + 0.35 * (r1 * 0.5 + 0.5))
        return (c.x, c.y, c.z)

    # --- El nucleo: el cantil y su entorno, remallado y esculpido ---
    nx0, nx1 = lab_x - Ra - 380.0, lab_x + Ra + 380.0
    ny0, ny1 = min(yc - Ra - 150.0, y2 - 160.0), y_atras + 260.0
    # Fondo hondo: la llanura baja mas de 12 m hacia delante (con -12 quedaban agujeros en el borde).
    ob = relieve_solido("Escarpe", h, nx0, nx1, ny0, ny1, 2.0, fondo=-70.0)
    remesh(ob, 2.6, suave=3)
    deforma(ob, rnd, amp=4.0, escala=70.0)
    remesh(ob, 1.5, suave=1)
    esculpe_roca(ob, rnd, escala=60.0, banda=rnd.uniform(10.0, 18.0), cornisa=rnd.uniform(0.5, 1.0), base_z=0.0,
                 bloque=rnd.uniform(14.0, 20.0), paleta=PALETA_GRANITO, oscuro=(0.21, 0.14, 0.08), polvo=(0.18, 0.2, 0.1))
    # El borde del nucleo vuelve a la cota del paisaje (sin costura con la rejilla de fuera).
    me = ob.data
    margen = 45.0
    co = [0.0] * (3 * len(me.vertices))
    me.vertices.foreach_get("co", co)
    for i in range(len(me.vertices)):
        x, y, z = co[3 * i], co[3 * i + 1], co[3 * i + 2]
        dentro = min(x - nx0, nx1 - x, y - ny0, ny1 - y)
        if dentro < margen and z > -68.0:
            w = smooth(0.0, margen, dentro)
            co[3 * i + 2] = h(x, y) * (1.0 - w) + z * w
    me.vertices.foreach_set("co", co)
    me.update()

    # --- Los saltos de agua y las laminas ---
    saltos, aguas, nieblas, pozas = [], [], [], []
    zl = H - 1.5
    if estilo in (0, 1):
        fin = H2 - 1.0 if estilo == 1 else 0.3
        a0 = math.asin(max(-1.0, min(1.0, (ancho_borde * 0.5) / Ra)))
        pts, dirs = [], []
        for k in range(49):
            a = math.pi * 0.5 - a0 + 2.0 * a0 * k / 48
            p = Vector((lab_x + math.cos(a) * Ra, yc + math.sin(a) * Ra, zl))
            pts.append(p - Vector((math.cos(a), math.sin(a), 0)) * 1.0)
            dirs.append(Vector((-math.cos(a), -math.sin(a), 0)))
        aguas.append(cortina_borde("Cortina", pts, dirs, fin, rnd, empuje=rnd.uniform(3.5, 6.0)))
        saltos.append((lab_x, y_atras, H, ancho_borde))
        for k in range(5):
            a = math.pi * 0.5 - a0 * 0.8 + 1.6 * a0 * k / 4
            nieblas.append((lab_x + math.cos(a) * Ra * 0.7, yc + math.sin(a) * Ra * 0.7, fin, 40.0, min(34.0, (H - fin) * 0.22)))
    if estilo == 1:
        pts = [Vector((lab_x + (k / 20 - 0.5) * W * 1.15, y2 + nf(lab_x + (k / 20 - 0.5) * W * 1.15, 1.0, 11.0, 50.0) * 6.0 + 1.0, H2 - 1.6)) for k in range(21)]
        aguas.append(cortina_borde("Cortina", pts, [Vector((0, -1, 0))] * len(pts), 0.3, rnd, empuje=rnd.uniform(3.0, 5.0)))
        saltos.append((lab_x, y2, H2, W * 1.15))
        nieblas.append((lab_x, y2 - 18.0, 0.3, W * 0.6, min(26.0, H2 * 0.25)))
    if estilo == 2:
        xs = sorted([lab_x - ancho_borde * 0.5] + [xi for xi in islas] + [lab_x + ancho_borde * 0.5])
        for k in range(len(xs) - 1):
            a, b = xs[k] + (12.0 if k else 0.0), xs[k + 1] - (12.0 if k + 1 < len(xs) - 1 else 0.0)
            if b - a < 10.0:
                continue
            pts = [Vector((a + (b - a) * t / 16, borde(a + (b - a) * t / 16) + 1.0, zl)) for t in range(17)]
            aguas.append(cortina_borde("Cortina", pts, [Vector((0, -1, 0))] * len(pts), 0.3, rnd, empuje=rnd.uniform(3.5, 6.0)))
            saltos.append(((a + b) * 0.5, borde((a + b) * 0.5), H, b - a))
            nieblas.append(((a + b) * 0.5, borde((a + b) * 0.5) - 22.0, 0.3, min(45.0, (b - a) * 0.6), min(32.0, H * 0.22)))
    musgo_y_humedad(ob.data, saltos, rnd, cima=verde_paisaje)
    cavidad(ob.data)
    # Rio arriba (desde las montañas), con sus afluentes; la poza; rio abajo.
    paso = 10.0
    ys = [y_atras + 1.0 + k * paso for k in range(int((1750.0 - y_atras) / paso))]
    z_rio = lambda x, y: h_base(rio_x(y), y) - 1.2 if y > y_atras + 40.0 else zl
    aguas.append(cinta_rio("Rio", [(rio_x(y), y) for y in ys], lambda x, y: rio_w(y) * 0.92, z_rio))
    for k in range(2):
        yk = [trib[k][1] - 40.0 + j * paso for j in range(int((1750.0 - trib[k][1]) / paso))]
        aguas.append(cinta_rio("Rio", [(trib_x(k, y), y) for y in yk], lambda x, y: 9.0, lambda x, y: h_base(x, y) - 1.0))
    if estilo == 2:
        aguas.append(lamina("Poza", [(lab_x + math.cos(a) * ancho_borde * 0.34, y_poza + math.sin(a) * ancho_borde * 0.16)
                                     for a in [math.tau * k / 48 for k in range(48)]], h_base(lab_x, y_poza) - 1.2))
    else:
        aguas.append(lamina("Poza", circulo(lab_x, y_poza, Ra * 0.72, rnd=rnd), h_base(lab_x, y_poza) - 1.2))
    if estilo == 1:
        aguas.append(lamina("Poza", circulo(lab_x, (y2 + yc + Ra) * 0.5, Ra * 0.42, rnd=rnd), H2 - 1.0))
        aguas.append(lamina("Poza", circulo(lab_x, y_poza2, W * 0.5, rnd=rnd), h_base(lab_x, y_poza2) - 1.0))
    yp = y_poza2 if estilo == 1 else y_poza
    ya = [yp - k * paso for k in range(int((yp + 1750.0) / paso))]
    aguas.append(cinta_rio("Rio", [(abajo_x(y), y) for y in ya], lambda x, y: W * 0.85,
                           lambda x, y: h_base(abajo_x(y), y) - 1.0))
    # Bloques en el pie y en la poza.
    bloques = []
    rp = Ra * 0.72 if estilo != 2 else ancho_borde * 0.34
    for k in range(60):
        a = rnd.uniform(math.pi * 1.05, math.pi * 1.95)
        d = rp * rnd.uniform(0.95, 1.12)
        r = rnd.uniform(2.0, 7.0)
        bloque_caido(bloques, Vector((lab_x + math.cos(a) * d, y_poza + math.sin(a) * d * (1.0 if estilo != 2 else 0.47), h(lab_x + math.cos(a) * d, y_poza) + r * 0.1)), r, rnd)
    for _ in range(80):
        x = rnd.uniform(nx0 + 60, nx1 - 60)
        y = borde(x) - rnd.uniform(3, 40)
        if abs(x - lab_x) < rp * 1.2:
            continue
        bloque_caido(bloques, Vector((x, y, h(x, y) + 0.3)), rnd.uniform(1.5, 8.0), rnd)
    obb = elipsoides(bloques, "Bloques", seg=14, anillos=8)
    remesh(obb, 0.4, suave=2)
    esculpe_roca(obb, random.Random(semilla + 3), escala=8.0, banda=2.5, cornisa=0.2, bloque=3.0, paleta=PALETA_GRANITO,
                 oscuro=(0.08, 0.08, 0.07), polvo=(0.14, 0.16, 0.08))
    musgo_y_humedad(obb.data, saltos, rnd)

    # --- El paisaje de alrededor (en el juego: el terreno del planeta) ---
    hueco = lambda x, y: (nx0 + 12.0 < x < nx1 - 12.0) and (ny0 + 12.0 < y < ny1 - 12.0)

    def colores(me):
        import numpy as np
        n = len(me.vertices)
        co = np.empty(n * 3)
        me.vertices.foreach_get("co", co)
        co = co.reshape(n, 3)
        nr = np.empty(n * 3)
        me.vertex_normals.foreach_get("vector", nr)
        nr = nr.reshape(n, 3)
        out = []
        for i in range(n):
            x, y, z = co[i]
            r1 = nf(x, y, 20.0, 40.0)
            r2 = nf(x, y, 21.0, 160.0)
            hier = Vector(verde_paisaje(x, y, z))
            roca = Vector(PALETA_GRANITO[int((r1 * 0.5 + 0.5) * 4.99) % 5]) * (0.9 + 0.2 * r2)
            c = hier.lerp(roca, smooth(0.72, 0.5, nr[i][2] + r1 * 0.08))
            nieve = smooth(H + 250.0, H + 330.0, z + r2 * 50.0) * smooth(0.3, 0.55, nr[i][2])
            c = c.lerp(Vector((0.82, 0.85, 0.9)), nieve)
            # Grava en las orillas de los rios.
            if y > y_atras and abs(x - rio_x(y)) < rio_w(y) * 0.5 + 10.0:
                c = c.lerp(Vector((0.30, 0.28, 0.24)), 0.6)
            out.append((c.x, c.y, c.z))
        return out

    ob_p = paisaje("Paisaje", h, -1900.0, 1900.0, -1800.0, 2300.0, 6.0, hueco=hueco, color=colores)
    # Bajo el nucleo la rejilla queda medio metro por debajo (en la franja que comparten).
    me = ob_p.data
    co = [0.0] * (3 * len(me.vertices))
    me.vertices.foreach_get("co", co)
    for i in range(len(me.vertices)):
        x, y = co[3 * i], co[3 * i + 1]
        if nx0 - 2 < x < nx1 + 2 and ny0 - 2 < y < ny1 + 2:
            co[3 * i + 2] -= 0.5
    me.vertices.foreach_set("co", co)
    me.update()

    # Arboleda: riberas, meseta, llanura y las laderas por debajo de la nieve.
    arb = []
    A_ = 2 * Ra + 260.0
    yp4 = y_poza2 if estilo == 1 else y_poza
    rp4 = W * 0.5 if estilo == 1 else rp
    camaras = [(A_ * 0.18, -max(A_, H) * 0.62), (lab_x + rp4 * 1.25, yp4 - rp4 * 1.7)]
    for _ in range(9000):
        x = rnd.uniform(-1500, 1500)
        y = rnd.uniform(-1300, 1800)
        if any(math.hypot(x - cx, y - cy) < 70.0 for cx, cy in camaras):
            continue
        if y > y_atras and abs(x - rio_x(y)) < rio_w(y) * 0.5 + 6.0:
            continue
        if math.hypot(x - lab_x, y - y_poza) < rp * 1.9:
            continue
        cerca_rio = (y > y_atras and abs(x - rio_x(y)) < rio_w(y) * 0.5 + 90.0) or (y < yp and abs(x - abajo_x(y)) < W * 0.5 + 80.0)
        bosque = nf(x, y, 30.0, 260.0, 3)
        if not cerca_rio and bosque < 0.08 and rnd.random() > 0.05:
            continue
        alto = rnd.uniform(9.0, 19.0) if rnd.random() > 0.2 else rnd.uniform(1.6, 3.2)
        arb.append((x, y, alto))
    centro = Vector((lab_x, y_atras - Ra * 0.6, H * 0.4))
    return [ob, obb, ob_p], {"arboleda": arb, "nieblas": nieblas, "ancho": 2 * Ra + 260.0, "alto": H,
                             "fondo": ny1 - ny0, "centro": centro, "suelo": None, "aguas": aguas,
                             "pozas": [(lab_x, y_poza2 if estilo == 1 else y_poza, W * 0.5 if estilo == 1 else rp, 0.3)],
                             "saltos": saltos, "h": h,
                             "nucleo": (nx0, nx1, ny0, ny1), "pie": Vector((Ra + 140, y_poza - 160, 0)),
                             # Para el juego (maravillas_juego.py): donde entra y sale el rio del nucleo.
                             "rio_arriba": (rio_x(ny1), ny1), "rio_abajo": (abajo_x(ny0), ny0), "W": W, "H": H,
                             "lab": (lab_x, y_atras), "estilo": estilo}


# ------------------------------------------------------------ ARBOL COLOSAL

HOJAS_TEX = r"E:\naves mmo\client\assets\vegetacion\hojas_estilizadas.png"
PALETA_CORTEZA = [(0.19, 0.145, 0.105), (0.24, 0.185, 0.14), (0.16, 0.125, 0.095), (0.29, 0.235, 0.18), (0.21, 0.175, 0.145)]


def rama_curva(origen, direc, largo, r0, r1, rnd, curva=0.12, tropismo=0.0, gira=0.0, pasos=None, ensancha=0.0):
    """Una rama como lista de (punto, radio): avanza torciendose con un ruido suave (no aleatorio a
    saltos), con tropismo vertical y, si `gira`, enroscandose alrededor de su eje inicial."""
    n = pasos or max(6, int(largo / 2.2))
    d = direc.normalized()
    p = origen.copy()
    sem = Vector((rnd.uniform(-500, 500), rnd.uniform(-500, 500), rnd.uniform(-500, 500)))
    pts = []
    for k in range(n + 1):
        t = k / n
        r = r0 + (r1 - r0) * (t ** 0.8)
        if ensancha:
            # El pie de los gigantes: se abre mucho en los ultimos metros (como una campana).
            r += r0 * ensancha * math.exp(-t * 11.0)
        pts.append((p.copy(), r))
        q = sem + Vector((t * 2.5, 0, 0))
        w = Vector((fbm(q, 2), fbm(q + Vector((17, 0, 0)), 2), fbm(q + Vector((0, 31, 0)), 2)))
        if gira:
            w += Vector((math.cos(t * gira), math.sin(t * gira), 0)) * 0.5
        d = (d + w * curva + Vector((0, 0, tropismo))).normalized()
        p = p + d * (largo / n)
    return pts


def girar_lejos(d, angulo, azimut):
    """Una direccion a `angulo` de `d`, girada `azimut` alrededor de ella."""
    a = Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((1, 0, 0))
    u = d.cross(a).normalized()
    v = d.cross(u).normalized()
    return (d * math.cos(angulo) + (u * math.cos(azimut) + v * math.sin(azimut)) * math.sin(angulo)).normalized()


def radio_en(pts, t):
    i = min(len(pts) - 1, int(t * (len(pts) - 1)))
    return pts[i]


def tubos(ramas, nombre, lados=7):
    """Las ramas finas como tubos (sin remallar): un anillo por punto."""
    bm = bmesh.new()
    for pts in ramas:
        anillos = []
        for k, (p, r) in enumerate(pts):
            a = pts[max(0, k - 1)][0]
            b = pts[min(len(pts) - 1, k + 1)][0]
            d = (b - a).normalized() if (b - a).length > 1e-6 else Vector((0, 0, 1))
            ax = Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((1, 0, 0))
            u = d.cross(ax).normalized()
            v = d.cross(u).normalized()
            anillos.append([bm.verts.new(p + (u * math.cos(math.tau * j / lados) + v * math.sin(math.tau * j / lados)) * r)
                            for j in range(lados)])
        for k in range(len(anillos) - 1):
            for j in range(lados):
                j2 = (j + 1) % lados
                bm.faces.new((anillos[k][j], anillos[k][j2], anillos[k + 1][j2], anillos[k + 1][j]))
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    ob = objeto(nombre, me)
    suaviza_sombreado(me)
    return ob


def corteza(ob, esqueleto, rnd, musgo=0.6):
    """Corteza de verdad: grietas a lo largo de cada rama (en coordenadas de la rama: alrededor y a lo
    largo, buscando el punto del esqueleto mas cercano), nudos y bultos, color por bandas de la paleta
    con lo hondo de las grietas oscuro, y musgo en lo que mira arriba y al pie."""
    from mathutils import kdtree
    import numpy as np
    me = ob.data
    n = len(me.vertices)
    co = np.empty(n * 3)
    me.vertices.foreach_get("co", co)
    co = co.reshape(n, 3)
    nr = np.empty(n * 3)
    me.vertex_normals.foreach_get("vector", nr)
    nr = nr.reshape(n, 3)
    # El esqueleto: punto, direccion, marco, radio y largo recorrido.
    puntos = []
    for pts in esqueleto:
        s = 0.0
        for k, (p, r) in enumerate(pts):
            if k:
                s += (p - pts[k - 1][0]).length
            a = pts[max(0, k - 1)][0]
            b = pts[min(len(pts) - 1, k + 1)][0]
            d = (b - a).normalized() if (b - a).length > 1e-6 else Vector((0, 0, 1))
            ax = Vector((0, 0, 1)) if abs(d.z) < 0.95 else Vector((1, 0, 0))
            u = d.cross(ax).normalized()
            puntos.append((p, d, u, d.cross(u).normalized(), r, s))
    kd = kdtree.KDTree(len(puntos))
    for i, e in enumerate(puntos):
        kd.insert(e[0], i)
    kd.balance()
    off = Vector((rnd.uniform(-500, 500), rnd.uniform(-500, 500), rnd.uniform(-500, 500)))
    nuevo = co.copy()
    cols = []
    for i in range(n):
        P = Vector(co[i])
        _c, j, _dist = kd.find(P)
        c, d, u, v, r, s = puntos[j]
        q = P - c
        along = s + q.dot(d)
        ang = math.atan2(q.dot(v), q.dot(u))
        # Grietas: crestas de ruido estiradas a lo largo (anchura de unos palmos alrededor).
        g = Vector((ang * max(r, 1.0) * 0.32, along * 0.035, j * 0.0))
        f = 1.0 - abs(noise.noise(g + off))
        f2 = 1.0 - abs(noise.noise(g * 2.3 + off * 1.7))
        grieta = (1.0 - f) ** 2 * 0.7 + (1.0 - f2) ** 2 * 0.3
        hondo = min(0.6, r * 0.07) * grieta
        bulto = fbm((P + off) / 7.0, 3) * min(0.5, r * 0.05) + fbm((P + off) / 2.0, 2) * 0.08
        nv = Vector(nr[i])
        nuevo[i] = co[i] + nr[i] * (bulto - hondo)
        k = int((fbm((P + off) / 9.0, 2) * 0.5 + 0.5) * 4.99) % 5
        col = Vector(PALETA_CORTEZA[k]).lerp(Vector(PALETA_CORTEZA[(k + 1) % 5]), 0.5 + 0.5 * fbm((P + off) / 3.0, 2))
        col = col * (1.0 - 0.55 * grieta) * (0.92 + 0.16 * f)
        # Liquen claro en manchas y musgo en lo que mira arriba y en el pie.
        liquen = smooth(0.45, 0.62, fbm((P + off) / 1.6, 3) * 0.5 + 0.5) * (1.0 - grieta)
        col = col.lerp(Vector((0.42, 0.44, 0.36)), liquen * 0.35)
        verde = smooth(0.25, 0.8, nv.z) * musgo + (1.0 - smooth(0.0, 6.0, P.z)) * 0.7
        verde *= smooth(-0.2, 0.3, fbm((P + off) / 5.0, 2))
        col = col.lerp(Vector((0.09, 0.16, 0.04)) * (0.8 + 0.4 * f), min(1.0, verde))
        cols.append((col.x, col.y, col.z))
    me.vertices.foreach_set("co", nuevo.ravel())
    me.update()
    pon_color(me, cols)
    suaviza_sombreado(me)
    cavidad(me, fuerza=1.2)


def copa(racimos, rnd, nombre="Hojas", color=(0.16, 0.32, 0.07), densidad=1.0, escala=1.0):
    """La copa: racimos de tarjetas con la mascara de hojas del juego, cada una con la normal del
    racimo (esferica: la copa se ilumina como un volumen, como los arboles estilizados del juego) y el
    color con algo de variacion por racimo; mas oscuro por dentro."""
    bm = bmesh.new()
    uv = bm.loops.layers.uv.new("UVMap")
    col = bm.loops.layers.float_color.new("Col")
    normales = []
    base = Vector(color)
    for (c, tam, sombra) in racimos:
        tinte = base * rnd.uniform(0.8, 1.2)
        tinte = Vector((tinte.x * rnd.uniform(0.9, 1.1), tinte.y, tinte.z * rnd.uniform(0.85, 1.15)))
        for _ in range(max(2, int((10 + tam * 1.1) * densidad))):
            dd = Vector((rnd.gauss(0, 1), rnd.gauss(0, 1), rnd.gauss(0, 0.8))).normalized()
            p = c + dd * tam * 0.5 * (rnd.random() ** 0.5)
            lado = tam * rnd.uniform(0.32, 0.5) * escala
            nrm = girar_lejos(Vector((0, 0, 1)), rnd.uniform(0, 1.2), rnd.uniform(0, math.tau))
            ax = Vector((1, 0, 0)) if abs(nrm.x) < 0.9 else Vector((0, 1, 0))
            a = nrm.cross(ax).normalized()
            b = nrm.cross(a).normalized()
            gir = rnd.uniform(0, math.tau)
            a, b = a * math.cos(gir) + b * math.sin(gir), b * math.cos(gir) - a * math.sin(gir)
            vs = [bm.verts.new(p + (a * sx + b * sy) * lado * 0.5) for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
            f = bm.faces.new(vs)
            oscuro = 1.0 - 0.45 * sombra * (1.0 - (p - c).length / max(tam * 0.5, 0.1))
            for lp, (u_, v_) in zip(f.loops, ((0, 0), (1, 0), (1, 1), (0, 1))):
                lp[uv].uv = (u_, v_)
                cc = tinte * oscuro
                lp[col] = (cc.x, cc.y, cc.z, 1.0)
            for vv in vs:
                normales.append(((vv.co - c).normalized() * 0.75 + nrm * 0.25).normalized())
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    ob = objeto(nombre, me)
    # Normales a medida (la del racimo) por esquina: los vertices de cada tarjeta, en orden.
    lnor = []
    for poly in me.polygons:
        for li in poly.loop_indices:
            lnor.append(normales[me.loops[li].vertex_index])
    try:
        me.normals_split_custom_set(lnor)
    except Exception as e:
        print("[MARAVILLA] normales:", e)
    return ob


def arbol(semilla):
    """Arbol colosal de 110-150 m con raices que forman arcos. Tres maneras segun la semilla:
       0  ceiba: tronco recto con contrafuertes de tabla y la copa en parasol;
       1  higuera banyan: ramas casi horizontales que echan raices columna hasta el suelo, y lianas;
       2  antiguo: tronco retorcido y enorme, raices que arquean como puentes, ramas muertas."""
    rnd = random.Random(semilla * 6151 + 29)
    estilo = semilla % 3
    H = rnd.uniform(115, 150)
    gruesas, finas, racimos = [], [], []
    esqueleto = []

    def guarda(pts):
        if pts[0][1] >= 0.9:
            gruesas.append(pts)
        else:
            finas.append(pts)
        esqueleto.append(pts)

    # Tronco
    if estilo == 0:
        alto_t, r0, r1, curva, gira = H * 0.7, H * 0.085, H * 0.038, 0.05, 0.0
    elif estilo == 1:
        alto_t, r0, r1, curva, gira = H * 0.5, H * 0.1, H * 0.07, 0.06, 0.0
    else:
        alto_t, r0, r1, curva, gira = H * 0.48, H * 0.1, H * 0.055, 0.14, 4.0
    lean = Vector((rnd.uniform(-0.08, 0.08), rnd.uniform(-0.08, 0.08), 1.0))
    tronco = rama_curva(Vector((0, 0, -4.0)), lean, alto_t + 4.0, r0, r1, rnd, curva=curva, tropismo=0.03, gira=gira,
                        ensancha=0.55 if estilo != 2 else 0.32, pasos=int((alto_t + 4.0) / 1.5))
    guarda(tronco)
    # Ramas, recursivas.
    ang = {0: (0.95, 1.35), 1: (1.05, 1.35), 2: (0.6, 1.2)}[estilo]
    cuantas0 = {0: (5, 7), 1: (7, 9), 2: (5, 7)}[estilo]
    desde0 = {0: 0.72, 1: 0.55, 2: 0.5}[estilo]
    largo0 = {0: (0.3, 0.42), 1: (0.42, 0.55), 2: (0.38, 0.52)}[estilo]
    trop = {0: 0.05, 1: 0.012, 2: 0.03}[estilo]
    muertas = estilo == 2

    def brota(padre, nivel, largo_p):
        if nivel == 0:
            n_hijos = rnd.randint(*cuantas0)
            t0 = desde0
        else:
            n_hijos = {1: rnd.randint(3, 5), 2: rnd.randint(3, 4), 3: rnd.randint(2, 4)}[nivel]
            t0 = 0.35
        az0 = rnd.uniform(0, math.tau)
        for h in range(n_hijos):
            t = t0 + (1.0 - t0) * (h + rnd.uniform(0.2, 0.8)) / n_hijos
            p, r = radio_en(padre, t)
            k = min(len(padre) - 2, int(t * (len(padre) - 1)))
            d = (padre[k + 1][0] - padre[k][0]).normalized()
            a = rnd.uniform(*ang) if nivel == 0 else rnd.uniform(0.5, 1.0)
            dd = girar_lejos(d, a, az0 + h * 2.39996 + rnd.uniform(-0.3, 0.3))
            largo = (H * rnd.uniform(*largo0)) if nivel == 0 else largo_p * rnd.uniform(0.45, 0.62)
            rr0 = r * rnd.uniform(0.6, 0.75)
            seca = muertas and nivel == 1 and rnd.random() < 0.1
            if seca:
                largo *= 0.45
            pts = rama_curva(p, dd, largo, rr0, rr0 * (0.12 if seca else 0.32), rnd, curva=0.16, tropismo=trop * (1.6 if nivel else 1.0))
            guarda(pts)
            if nivel < 3 and pts[-1][1] > 0.12:
                if not seca:
                    brota(pts, nivel + 1, largo)
            elif not seca:
                # Racimos de hojas a lo largo del ultimo tramo.
                for kk in range(len(pts) // 3, len(pts)):
                    racimos.append((pts[kk][0] + Vector((0, 0, 2.0)), rnd.uniform(14.0, 22.0), 1.0))
            if nivel >= 2 and not seca:
                racimos.append((pts[-1][0], rnd.uniform(16.0, 26.0), 1.0))
                for kk in range(len(pts) // 2, len(pts), 2):
                    racimos.append((pts[kk][0] + Vector((0, 0, 3.0)), rnd.uniform(14.0, 22.0), 1.0))
    brota(tronco, 0, alto_t)
    # Raices de superficie (todas las maneras): serpentean por el suelo alrededor del pie.
    for k in range(rnd.randint(7, 11)):
        a = math.tau * k / 9 + rnd.uniform(-0.3, 0.3)
        d = Vector((math.cos(a), math.sin(a), -0.08))
        pts = rama_curva(Vector((math.cos(a) * r0 * 0.6, math.sin(a) * r0 * 0.6, 1.5)), d, rnd.uniform(25, 60),
                         r0 * 0.32, 0.4, rnd, curva=0.18, tropismo=-0.02)
        pts = [(Vector((p.x, p.y, min(p.z, 1.0 + r * 0.2))), r) for p, r in pts]
        guarda(pts)
    # Raices en arco: puentes del tronco al suelo bajo los que se puede pasar.
    n_arcos = {0: 2, 1: 3, 2: rnd.randint(4, 6)}[estilo]
    for k in range(n_arcos):
        a = rnd.uniform(0, math.tau)
        out = Vector((math.cos(a), math.sin(a), 0))
        hs = rnd.uniform(9, 17) if estilo == 2 else rnd.uniform(6, 11)
        L = rnd.uniform(28, 46) if estilo == 2 else rnd.uniform(20, 30)
        S = out * r0 * 0.8 + Vector((0, 0, hs))
        C = out * (r0 + L * 0.5) + Vector((0, 0, hs + rnd.uniform(3, 8)))
        E = out * (r0 + L) + Vector((0, 0, -3.0))
        pts = []
        for j in range(25):
            t = j / 24
            p = S * (1 - t) ** 2 + C * 2 * t * (1 - t) + E * t * t
            p += Vector((-out.y, out.x, 0)) * math.sin(t * math.pi) * rnd.uniform(-4, 4)
            pts.append((p, (r0 * 0.3 if estilo == 2 else r0 * 0.22) * (1.0 - 0.45 * t) + 0.6))
        guarda(pts)
    # Contrafuertes de tabla (la ceiba; algo en el antiguo).
    tablas = []
    if estilo in (0, 2):
        for k in range(rnd.randint(5, 7) if estilo == 0 else 3):
            a = math.tau * k / 6 + rnd.uniform(-0.25, 0.25)
            out = Vector((math.cos(a), math.sin(a), 0))
            L = rnd.uniform(28, 44)
            Hb = rnd.uniform(26, 38)
            gro = rnd.uniform(1.4, 2.4)
            for j in range(16):
                u = j / 15
                h = Hb * (1 - u) ** 1.6 + 1.5
                c = out * (r0 * 0.6 + L * u) + Vector((0, 0, h * 0.5 - 1.0))
                c += Vector((-out.y, out.x, 0)) * math.sin(u * 3.0) * 2.0
                tablas.append((c, Vector((L / 15 * 0.9, gro, h * 0.55)), marco_tangente(out)))
    # Raices columna y lianas (el banyan): de las ramas bajas al suelo.
    if estilo == 1:
        for pts in [g for g in gruesas if g is not tronco]:
            for kk in range(2, len(pts), 3):
                p, r = pts[kk]
                if p.z < 14 or rnd.random() > 0.45:
                    continue
                q = Vector((p.x + rnd.uniform(-1, 1), p.y + rnd.uniform(-1, 1), -2.0))
                rr = max(1.0, min(3.0, r * rnd.uniform(0.45, 0.7)))
                col = [(p.lerp(q, j / 12) + Vector((fbm(Vector((j * 0.3, kk, 0)), 2) * 1.2, 0, 0)), rr * (1.0 + 0.25 * (j / 12))) for j in range(13)]
                guarda(col)
    if estilo in (1, 2):
        for _ in range(rnd.randint(25, 45)):
            pts = gruesas[rnd.randrange(len(gruesas))]
            p, r = pts[rnd.randrange(len(pts))]
            if p.z < 20:
                continue
            cae = rnd.uniform(8, min(40, p.z - 4))
            lia = []
            for j in range(15):
                t = j / 14
                lia.append((p + Vector((math.sin(t * 2.0) * 2.0, math.cos(t * 1.3), -cae * t + math.sin(t * math.pi) * 2.0)), 0.18))
            finas.append(lia)
    # Mallas: lo grueso se une por voxeles y se esculpe; lo fino va en tubos.
    piezas = []
    for pts in gruesas:
        for k in range(len(pts) - 1):
            a, ra = pts[k]
            b, rb = pts[k + 1]
            L = (b - a).length
            if L < 1e-4:
                continue
            nseg = max(1, int(L / max(0.6, min(ra, rb) * 0.8)))
            for j in range(nseg):
                t = (j + 0.5) / nseg
                c = a.lerp(b, t)
                r = ra + (rb - ra) * t
                piezas.append((c, Vector((L / nseg * 0.85 + r * 0.35, r, r)), marco_tangente(b - a)))
    import time as _t
    t0 = _t.time()
    ob = elipsoides(piezas + tablas, "Tronco", seg=16, anillos=10)
    print("[MARAVILLA] arbol: %d elipsoides, %d racimos (%.0fs)" % (len(piezas) + len(tablas), len(racimos), _t.time() - t0))
    remesh(ob, 0.6, suave=3)
    remesh(ob, 0.35, suave=1)
    print("[MARAVILLA] arbol: remallado %d caras (%.0fs)" % (len(ob.data.polygons), _t.time() - t0))
    corteza(ob, esqueleto, rnd, musgo=0.75 if estilo == 1 else 0.6)
    print("[MARAVILLA] arbol: corteza (%.0fs)" % (_t.time() - t0))
    obf = tubos(finas, "Ramas")
    pon_color(obf.data, [(PALETA_CORTEZA[0][0] * 1.1, PALETA_CORTEZA[0][1] * 1.1, PALETA_CORTEZA[0][2] * 1.1)] * len(obf.data.vertices))
    racimos = [rc for rc in racimos if rc[0].z > H * 0.34]
    hojas = copa(racimos, rnd)
    ancho = 0.0
    for (c, tam, s) in racimos:
        ancho = max(ancho, math.hypot(c.x, c.y) + tam * 0.5)
    return [ob, obf, hojas], {"ancho": ancho * 2.0, "alto": H, "fondo": ancho * 2.0, "centro": Vector((0, 0, H * 0.5)),
                              "suelo": "pradera", "pie": Vector((ancho * 0.9, -ancho * 0.6, 0)), "r_tronco": r0,
                              "racimos": racimos}


# ------------------------------------------------------------ GEISER GIGANTE

NIEVE = (0.80, 0.85, 0.92)
SINTER = [(0.60, 0.59, 0.55), (0.70, 0.68, 0.63), (0.53, 0.52, 0.49), (0.76, 0.74, 0.68)]
# Tapetes de bacterias segun la temperatura del agua que corre: casi blanco junto a la boca (demasiado
# caliente para nada vivo), amarillo, naranja, oxido y pardo cuanto mas se enfria.
TAPETE = [(0.86, 0.82, 0.62), (0.84, 0.64, 0.16), (0.78, 0.38, 0.07), (0.50, 0.20, 0.06), (0.28, 0.16, 0.08)]
HIELO = [(0.08, 0.27, 0.48), (0.26, 0.52, 0.73), (0.55, 0.74, 0.87)]
# El agua por hondura, de lo somero a lo hondo (la poza prismatica: los anillos de color).
RAMPAS_AGUA = {
    "prisma": [(0.80, 0.34, 0.06), (0.86, 0.62, 0.12), (0.42, 0.60, 0.24), (0.08, 0.50, 0.55), (0.02, 0.26, 0.60), (0.01, 0.08, 0.34)],
    "terraza": [(0.40, 0.74, 0.76), (0.14, 0.56, 0.68), (0.04, 0.38, 0.60), (0.02, 0.18, 0.44)],
    "honda": [(0.30, 0.66, 0.70), (0.04, 0.38, 0.60), (0.01, 0.12, 0.38)],
    "tapete": [(0.74, 0.44, 0.10), (0.56, 0.36, 0.12), (0.30, 0.34, 0.24)],
}
VIENTO = Vector((0.82, 0.57, 0.0))


def _rampa(cols, t):
    t = min(max(t, 0.0), 1.0) * (len(cols) - 1)
    i = min(int(t), len(cols) - 2)
    return Vector(cols[i]).lerp(Vector(cols[i + 1]), t - i)


def _op(nt, o, a=None, b=None, v=None, v0=None, clamp=False):
    n = nt.nodes.new("ShaderNodeMath")
    n.operation = o
    n.use_clamp = clamp
    if a is not None:
        nt.links.new(a, n.inputs[0])
    if v0 is not None:
        n.inputs[0].default_value = v0
    if b is not None:
        nt.links.new(b, n.inputs[1])
    if v is not None:
        n.inputs[1].default_value = v
    return n.outputs[0]


def _cono(x, y, c, alto, radio, crater, p=1.6):
    """Cono con su crater y su labio; muy bajo fuera del radio (para tomar el maximo)."""
    r = math.hypot(x - c[0], y - c[1])
    if r >= radio:
        return -1e9
    if r >= crater:
        return alto * (1.0 - (r - crater) / (radio - crater)) ** p + crater * 0.25 * smooth(crater * 1.8, crater, r)
    return alto + crater * 0.25 - crater * 1.1 * (1.0 - (r / crater) ** 2)


def _terraza(f, ruido, paso, labio, seco=0.0, alt=None):
    """Escalones de sinter sobre una ladera de altura f: cada escalon tiene el piso casi llano, que sube
    un poco hacia dentro, y un labio en el borde de fuera que embalsa el agua. Lo seco (por donde ya no
    corre el agua) tiene el piso relleno por encima del labio. alt(k) da la cota de cada escalon (para
    que no midan todos lo mismo). Devuelve (z, k, fr)."""
    g = f / paso + ruido
    k = math.floor(g)
    fr = g - k
    a0, a1 = (alt(k), alt(k + 1)) if alt else (paso * k, paso * (k + 1))
    # El labio ancho (un cuarto del escalon): estrecho, el remallado y el juego lo borraban y el agua
    # asomaba por encima.
    return a0 + 0.3 * fr * (a1 - a0) + seco * labio * 1.4 + labio * smooth(0.3, 0.08, fr), k, fr


def agua_por_niveles(nombre, nivel, h, x0, x1, y0, y1, paso=1.0, retira=True):
    """Laminas de agua donde nivel(x, y) da (altura, rampa, hondura de la rampa): una celda por cada
    cuadro cuyas cuatro esquinas comparten nivel y con el suelo por debajo en alguna (la orilla la
    corta el propio suelo). El color de cada vertice sale de su hondura (nivel - suelo). Junto a un
    cambio de nivel (el labio de cada escalon) la lamina se retira una celda: en el juego el labio, mas
    simplificado, quedaba por debajo y el agua asomaba como una losa sobre el escalon."""
    nx = int((x1 - x0) / paso) + 1
    ny = int((y1 - y0) / paso) + 1
    niv = [[nivel(x0 + i * paso, y0 + j * paso) for i in range(nx)] for j in range(ny)]
    hs = [[h(x0 + i * paso, y0 + j * paso) if niv[j][i] else 0.0 for i in range(nx)] for j in range(ny)]
    idx = {}
    verts, cols, caras = [], [], []

    def v(i, j, a):
        k = (i, j, a)
        if k not in idx:
            idx[k] = len(verts)
            verts.append((x0 + i * paso, y0 + j * paso, a[0]))
            d = max(0.0, a[0] - hs[j][i])
            cols.append(_rampa(RAMPAS_AGUA[a[1]], (d / a[2]) ** 0.45))
        return idx[k]
    for j in range(ny - 1):
        for i in range(nx - 1):
            a = niv[j][i]
            if not a or niv[j][i + 1] != a or niv[j + 1][i + 1] != a or niv[j + 1][i] != a:
                continue
            if retira and any(niv[jj][ii] != a for jj in range(max(0, j - 1), min(ny, j + 3))
                              for ii in range(max(0, i - 1), min(nx, i + 3))):
                continue
            if min(hs[j][i], hs[j][i + 1], hs[j + 1][i + 1], hs[j + 1][i]) >= a[0]:
                continue
            caras.append((v(i, j, a), v(i + 1, j, a), v(i + 1, j + 1, a), v(i, j + 1, a)))
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(verts, [], caras)
    me.update()
    pon_color(me, cols)
    return objeto(nombre, me)


def vapor(nombre, centro, radios, densidad, rnd, color=(0.93, 0.95, 0.97), escala=1.8):
    """Una bocanada de vapor: un volumen elipsoidal, mas denso en el centro y deshilachado por un ruido
    (cada una con su desfase, para que no se repita el dibujo)."""
    vs, fs = _esfera(20, 10)
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(vs, [], fs)
    me.update()
    ob = objeto(nombre, me)
    ob.location = centro
    ob.scale = radios
    m = bpy.data.materials.new(nombre)
    _nodos(m)
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (color[0], color[1], color[2], 1)
    vol.inputs["Anisotropy"].default_value = 0.35
    tc = nt.nodes.new("ShaderNodeTexCoord")
    gr = nt.nodes.new("ShaderNodeTexGradient")
    gr.gradient_type = "SPHERICAL"
    nt.links.new(tc.outputs["Object"], gr.inputs["Vector"])
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Location"].default_value = (rnd.uniform(-50, 50), rnd.uniform(-50, 50), rnd.uniform(-50, 50))
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = escala
    tx.inputs["Detail"].default_value = 10.0
    tx.inputs["Roughness"].default_value = 0.62
    tx.inputs["Distortion"].default_value = 0.9
    nt.links.new(mp.outputs["Vector"], tx.inputs["Vector"])
    nube = _op(nt, "MULTIPLY", _op(nt, "SUBTRACT", tx.outputs["Fac"], v=0.32), v=2.6, clamp=True)
    den = _op(nt, "MULTIPLY", _op(nt, "MULTIPLY", _op(nt, "POWER", gr.outputs["Fac"], v=0.8), nube), v=densidad)
    nt.links.new(den, vol.inputs["Density"])
    vol.inputs["Emission Color"].default_value = (color[0] * 0.86, color[1] * 0.88, color[2] * 0.92, 1)
    nt.links.new(_op(nt, "MULTIPLY", den, v=1.5), vol.inputs["Emission Strength"])
    nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])
    me.materials.append(m)
    return ob


def chorro(boca, alto, rnd):
    """La erupcion: el nucleo de agua pulverizada (denso y blanco), la columna de vapor hecha de muchas
    bocanadas que se abren al subir y se tuercen con el viento, el penacho que se deshilacha arriba y
    la cortina de agua que cae alrededor de la boca."""
    w = VIENTO.normalized()
    obs = []
    n = 12
    for k in range(n):
        t = (k + 0.5) / n
        z = boca.z + alto * 0.8 * t
        r = 2.5 + 4.5 * t
        d = w * alto * 0.03 * t * t
        obs.append(vapor("Nucleo%d" % k, Vector((boca.x + d.x, boca.y + d.y, z)), Vector((r, r, alto * 0.8 / n * 1.6)),
                         1.6 - 0.9 * t, rnd, escala=2.4))
    for k in range(22):
        t = (k + rnd.random()) / 22
        z = boca.z + alto * (0.08 + 0.9 * t)
        r = (5.0 + 11.0 * t) * rnd.uniform(0.75, 1.2)
        d = w * alto * 0.1 * t * t
        lado = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * r * 0.45
        obs.append(vapor("Columna%d" % k, Vector((boca.x + d.x + lado.x, boca.y + d.y + lado.y, z)),
                         Vector((r, r * rnd.uniform(0.85, 1.1), r * rnd.uniform(0.9, 1.3))), 0.36 - 0.3 * t, rnd, escala=3.0))
    # Arriba el vapor se deshilacha y se lo lleva el viento: jirones alargados y tenues, no un hongo.
    for k in range(16):
        f = rnd.random()
        d = w * alto * (0.05 + 0.55 * f)
        r = alto * rnd.uniform(0.05, 0.09) * (1.0 + 0.8 * f)
        obs.append(vapor("Jiron%d" % k, Vector((boca.x + d.x + rnd.uniform(-8, 8), boca.y + d.y + rnd.uniform(-8, 8),
                                                 boca.z + alto * (0.8 + 0.2 * f) + rnd.uniform(-10, 6))),
                         Vector((r * 2.2, r * 1.1, r * 0.6)), 0.05 * (1.0 - 0.7 * f), rnd, escala=3.2))
    for k in range(5):
        a = rnd.uniform(0, math.tau)
        d = rnd.uniform(0, alto * 0.06)
        obs.append(vapor("Cae%d" % k, Vector((boca.x + math.cos(a) * d, boca.y + math.sin(a) * d, boca.z + rnd.uniform(4, 12))),
                         Vector((alto * 0.1, alto * 0.1, rnd.uniform(8, 14))), 0.18, rnd, escala=2.6))
    return obs


def pinta_geiser(ob, colorea, rnd, goteo=0.5, alza=0.0):
    """Detalle y color de la alta: el goteo (chorreones verticales en las paredes: el sinter y el hielo
    crecen por donde escurre el agua), el grano, el color de cada punto (colorea(p, n, goteo) ->
    (rgb, brillo)) y "Brillo" (lo mojado o el hielo liso)."""
    me = ob.data
    n = len(me.vertices)
    co = [0.0] * (3 * n)
    nr = [0.0] * (3 * n)
    me.vertices.foreach_get("co", co)
    me.vertex_normals.foreach_get("vector", nr)
    off = Vector((rnd.uniform(-500, 500), rnd.uniform(-500, 500), rnd.uniform(-500, 500)))
    nuevo = [0.0] * (3 * n)
    cols = []
    brillos = []
    for i in range(n):
        p = Vector((co[3 * i], co[3 * i + 1], co[3 * i + 2]))
        nv = Vector((nr[3 * i], nr[3 * i + 1], nr[3 * i + 2]))
        q = p + off
        gote = fbm(Vector((q.x / 1.4, q.y / 1.4, q.z / 9.0)), 3)
        # Cortinas finas de goteo y rebabas horizontales (cada capa que se depositó) en las paredes.
        fino = fbm(Vector((q.x / 0.5, q.y / 0.5, q.z / 3.0)), 2) * 0.35 + math.sin(q.z * 4.1 + gote * 3.0) * 0.12
        pared = smooth(0.25, 0.8, 1.0 - abs(nv.z))
        mueve = (gote + fino) * goteo * pared + fbm(q / 0.9, 2) * 0.06
        p2 = p + nv * mueve
        nuevo[3 * i:3 * i + 3] = (p2.x, p2.y, p2.z)
        c, b = colorea(p + Vector((0, 0, alza)), nv, gote)
        cols.append((min(c.x, 1.0), min(c.y, 1.0), min(c.z, 1.0)))
        brillos.append(max(0.0, min(1.0, b)))
    me.vertices.foreach_set("co", nuevo)
    me.update()
    pon_color(me, cols)
    at = me.attributes.new("Brillo", "FLOAT", "POINT")
    at.data.foreach_set("value", brillos)
    suaviza_sombreado(me)
    cavidad(me, fuerza=0.6, claro=0.08)


def geiser(semilla):
    """Geiser gigante de los planetas helados. Tres maneras segun la semilla:
       0  cono de hielo: el agua que salpica se congela en un volcan de hielo de 45-70 m con su crater
          (una poza caliente en el fondo), carcavas, chimeneas de vapor helado y conos menores; alrededor,
          una lamina de hielo liso donde se helo el agua que corria;
       1  terrazas de sinter: un abanico de escalones con pozas turquesa que baja desde la poza caliente
          de la cima (el chorro sale de ella), con tapetes naranjas y pardos por donde corre el agua;
       2  poza prismatica: una poza enorme de anillos de color (azul hondo en el centro, verde, amarillo
          y naranja en la orilla) con sus regueros de colores y, a un lado, el cono de sinter del surtidor."""
    rnd = random.Random(semilla * 6151 + 29)
    estilo = semilla % 3
    s = [rnd.uniform(-300, 300) for _ in range(8)]
    w = VIENTO.normalized()
    vapores = []
    if estilo == 0:
        Hc = rnd.uniform(48, 68)
        R = Hc * rnd.uniform(1.7, 2.0)
        rc = Hc * rnd.uniform(0.13, 0.17)
        N = rnd.randint(9, 14)
        conos = []
        for _ in range(rnd.randint(3, 5)):
            a, d = rnd.uniform(0, math.tau), R * rnd.uniform(0.55, 1.05)
            hh = Hc * rnd.uniform(0.12, 0.26)
            conos.append(((math.cos(a) * d, math.sin(a) * d), hh, hh * rnd.uniform(1.7, 2.3), hh * 0.12))
        torres = []
        for _ in range(rnd.randint(2, 4)):
            a, d = rnd.uniform(0, math.tau), rnd.uniform(rc * 1.8, R * 0.4)
            torres.append((math.cos(a) * d, math.sin(a) * d, rnd.uniform(10.0, 20.0), rnd.uniform(4.5, 7.5)))

        def radio_de(th):
            return R * (1.0 + 0.16 * fbm(Vector((math.cos(th) * 1.4, math.sin(th) * 1.4, s[2])), 2))

        def lamina_de(th):
            return R * (1.18 + 0.16 * fbm(Vector((math.cos(th) * 2.2, math.sin(th) * 2.2, s[6])), 2))

        def cono_base(x, y):
            wx = x + fbm(Vector((x / 80.0, y / 80.0, s[0])), 3) * R * 0.1
            wy = y + fbm(Vector((x / 80.0, y / 80.0, s[1])), 3) * R * 0.1
            r = math.hypot(wx, wy)
            th = math.atan2(wy, wx)
            Rr = radio_de(th)
            t = r / Rr
            z = 0.0
            if t < 1.0:
                if r >= rc:
                    z = Hc * (1.0 - t) ** 1.7 + rc * 0.3 * smooth(rc * 1.7, rc, r)
                    cr = 1.0 - abs(math.sin(N * 0.5 * th + fbm(Vector((wx / 45.0, wy / 45.0, s[3])), 2) * 2.5))
                    lad = smooth(0.12, 0.35, t) * (1.0 - smooth(0.75, 1.0, t))
                    z += Hc * 0.13 * (cr ** 0.6 - 0.55) * lad
                    z += fbm(Vector((wx / 16.0, wy / 16.0, s[7])), 3) * Hc * 0.035 * lad
                    # Repisas de salpicaduras heladas: escalones con su labio de carambanos.
                    zq = _terraza(z, fbm(Vector((wx / 20.0, wy / 20.0, s[5])), 2) * 0.8, 2.6, 0.6)[0]
                    z += (zq - z) * 0.75 * smooth(0.3, 0.55, t) * (1.0 - smooth(0.88, 1.0, t))
                else:
                    z = Hc * (1.0 - rc / Rr) ** 1.7 + rc * 0.3 - rc * 1.15 * (1.0 - (r / rc) ** 2)
            return z, r, th

        def h(x, y):
            z, r, th = cono_base(x, y)
            rl = math.hypot(x, y)
            z = max(z, 0.9 * smooth(lamina_de(math.atan2(y, x)), lamina_de(math.atan2(y, x)) - 7.0, rl))
            for c, hh, rr, cr in conos:
                z = max(z, _cono(x, y, c, hh, rr, cr, 1.5))
            for tx, ty, hh, rr in torres:
                d = math.hypot(x - tx, y - ty)
                if d < rr * 1.3:
                    # Chimenea de hielo: se estrecha al subir, abultada y con su boca.
                    rr_ = rr * (1.0 + 0.28 * fbm(Vector(((x - tx) / rr, (y - ty) / rr, s[4] + tx)), 2))
                    if d < rr_:
                        z0 = Hc * max(0.0, 1.0 - math.hypot(tx, ty) / R) ** 1.7
                        zt = z0 + hh * (1.0 - (d / rr_) ** 1.4) ** 0.6 + fbm(Vector((x / 2.2, y / 2.2, tx)), 2) * 1.6
                        zt -= 3.0 * smooth(rr * 0.3, rr * 0.15, d)
                        z = max(z, zt)
            return z
        z_suelo_crater = Hc * (1.0 - rc / R) ** 1.7 + rc * 0.3 - rc * 1.15
        nivel_crater = z_suelo_crater + rc * 0.4

        def nivel(x, y):
            if math.hypot(x, y) < rc * 0.95:
                return (nivel_crater, "honda", rc * 0.4)
            return None

        def colorea(p, nv, gote):
            r = math.hypot(p.x, p.y)
            th = math.atan2(p.y, p.x)
            t = r / R
            ru = fbm(Vector((th * 14.0, r / 45.0, s[4])), 3) * 0.7 + fbm(p / 5.0, 2) * 0.3
            c = _rampa(HIELO, 0.45 + 0.5 * ru + 0.25 * (nv.z - 0.5))
            pared = smooth(0.35, 0.8, 1.0 - nv.z)
            c = c.lerp(Vector(HIELO[0]), pared * smooth(-0.1, 0.4, gote) * 0.75)
            # Manchas minerales que bajan del crater (el agua trae sales y azufre).
            mancha = smooth(0.12, 0.45, fbm(Vector((math.cos(th) * 7.0, math.sin(th) * 7.0, r / 25.0 + s[5])), 2)) * smooth(0.8, 0.1, t)
            c = c.lerp(Vector((0.66, 0.57, 0.42)), mancha * 0.6)
            calor = smooth(rc * 2.6, rc * 1.1, r)
            for tx, ty, hh, rr in torres:
                calor = max(calor, smooth(rr * 2.2, rr * 0.6, math.hypot(p.x - tx, p.y - ty)))
            if r < rc * 1.05 and p.z < nivel_crater + 3.0:
                c = c.lerp(Vector((0.36, 0.30, 0.20)), 0.7)
            nieve = smooth(0.8, 0.96, nv.z) * smooth(0.0, 0.3, fbm(p / 14.0 + Vector((0, s[6], 0)), 2)) * (1.0 - calor)
            brillo = 0.8
            # La lamina de hielo liso: oscura, casi espejo.
            if r > radio_de(th) * 0.92 and p.z < 1.3 and nv.z > 0.8:
                hl = smooth(lamina_de(th), lamina_de(th) - 4.0, r)
                c = c.lerp(Vector((0.26, 0.42, 0.55)) * (0.85 + 0.3 * ru), hl)
                nieve *= 1.0 - hl
                # Nieve barrida por el viento sobre el hielo: regueros largos, no manchas.
                nieve = max(nieve, smooth(0.05, 0.45, fbm(Vector((p.x / 28.0, p.y / 6.0, 3.0)), 3)) * hl * 0.75)
                brillo = 0.8 + 0.2 * hl
            if r > lamina_de(th) - 1.0:
                nieve = 1.0
            return c.lerp(Vector(NIEVE), nieve), brillo * (1.0 - nieve)
        extension = R * 1.75
        voxel, rejilla = 0.65, 1.0
        boca = Vector((0, 0, z_suelo_crater))
        cam_suelo = None
        for k in range(4):
            d = w * k * 6.0
            vapores.append((Vector((d.x, d.y, Hc + 4.0 + k * 9.0)), Vector((rc * (1.0 + 0.45 * k),) * 2 + (6.0 + k * 2.0,)),
                            0.13 - 0.025 * k))
        for tx, ty, hh, rr in torres:
            z0 = Hc * max(0.0, 1.0 - math.hypot(tx, ty) / R) ** 1.7 + hh
            vapores.append((Vector((tx + w.x * 3, ty + w.y * 3, z0 + 5.0)), Vector((rr * 1.1, rr * 1.1, 6.0)), 0.09))
        ancho, alto = R * 2.0, Hc
    elif estilo == 1:
        Hm = rnd.uniform(26, 36)
        R = Hm * rnd.uniform(3.6, 4.3)
        af = math.radians(-90.0 + rnd.uniform(-35, 35))
        cu, su = math.cos(af), math.sin(af)
        paso = rnd.uniform(2.0, 2.8)
        labio = rnd.uniform(0.55, 0.75)
        rtop = rnd.uniform(11.0, 15.0)
        fase = rnd.uniform(0, 6.3)

        def alt(k):
            # Escalones de 0,3 a 1,7 veces el paso (sube siempre).
            return paso * (k + 0.45 * math.sin(k * 1.7 + fase))

        def rtop_de(th):
            return rtop * (1.0 + 0.25 * fbm(Vector((math.cos(th) * 1.6, math.sin(th) * 1.6, s[3])), 2))
        # El abanico son varias lenguas que bajan de la boca, cada una con su largo y su anchura.
        lenguas = [(af, R, R * 0.55)]
        for _ in range(rnd.randint(3, 4)):
            L = R * rnd.uniform(0.5, 0.9)
            lenguas.append((af + rnd.uniform(-1.3, 1.3), L, L * rnd.uniform(0.35, 0.6)))

        def ladera(x, y):
            u, v = x * cu + y * su, -x * su + y * cu
            th = math.atan2(v, u)
            lob = 1.0 + 0.14 * fbm(Vector((math.cos(th) * 2.5, math.sin(th) * 2.5, s[0])), 2)
            mejor = 0.0
            for a, L, W in lenguas:
                ul, vl = x * math.cos(a) + y * math.sin(a), -x * math.sin(a) + y * math.cos(a)
                mejor = max(mejor, 1.0 - math.hypot(ul / (L if ul > 0 else L * 0.42), vl / W) / lob)
            return Hm * max(0.0, mejor) ** 1.2, th
        # La cima: una explanada al nivel del escalon que rodea la poza (la ladera cae deprisa junto a
        # la boca y, sin esto, la poza quedaba sobre un tambor).
        k_cima = min(math.floor(ladera(math.cos(a) * rtop * 1.6, math.sin(a) * rtop * 1.6)[0] / paso - 0.9)
                     for a in [math.tau * i / 24 for i in range(24)])
        k0 = k_cima + 1
        Ztop = alt(k_cima) + 0.3 * (alt(k0) - alt(k_cima))

        def datos(x, y):
            f, th = ladera(x, y)
            r = math.hypot(x, y)
            act = smooth(-0.12, 0.18, fbm(Vector((math.cos(th) * 2.6, math.sin(th) * 2.6, s[4] + r / 140.0)), 2))
            act = max(act, smooth(rtop * 2.5, rtop, r))
            rt = rtop_de(math.atan2(y, x))
            if r < rt:
                anillo = smooth(rt - 3.5, rt - 1.2, r) * smooth(rt + 0.3, rt - 1.2, r)
                z = Ztop + labio * 1.3 * anillo
                if r < rtop * 0.65:
                    z -= 7.0 * (1.0 - (r / (rtop * 0.65)) ** 2) ** 0.8
                return z, k0, 0.5, 1.0, f, r
            ruido = fbm(Vector((x / 45.0, y / 45.0, s[1])), 3) * 1.4 + fbm(Vector((x / 10.0, y / 10.0, s[2])), 2) * 0.45
            z, k, fr = _terraza(f, ruido, paso, labio, 1.0 - act, alt)
            if k >= k0:
                k, fr = k0 - 1, 0.999
                z = Ztop + (1.0 - act) * labio * 1.4
            return max(z, 0.0) * smooth(0.0, 1.2, f), k, fr, act, f, r

        def h(x, y):
            return datos(x, y)[0]

        def nivel(x, y):
            z, k, fr, act, f, r = datos(x, y)
            if r < rtop_de(math.atan2(y, x)) - 1.0:
                return (Ztop + labio * 0.8, "honda", 7.0)
            if f > 0.6 and k >= 0:
                # Algo por debajo del labio: en el juego el labio simplificado queda mas bajo.
                return (alt(k) + labio * 0.35, "terraza", 1.2)
            return None

        def colorea(p, nv, gote):
            z, k, fr, act, f, r = datos(p.x, p.y)
            T = max(0.0, 1.0 - r / (R * 0.85))
            ru = fbm(p / 4.0 + Vector((s[5], 0, 0)), 2)
            seco = _rampa(SINTER, ru * 0.5 + 0.5)
            vivo = _rampa(TAPETE, (1.0 - T) ** 0.9 + 0.12 * ru)
            pared = smooth(0.3, 0.75, 1.0 - nv.z)
            vivo = vivo.lerp(_rampa(TAPETE, min(1.0, (1.0 - T) ** 0.9 + 0.25)), pared * smooth(-0.1, 0.3, gote))
            c = seco.lerp(vivo, act * (0.6 + 0.4 * pared))
            c = c * (0.88 + 0.24 * (gote * 0.5 + 0.5) * pared + 0.12 * (1.0 - pared))
            nieve = (1.0 - act) * smooth(0.55, 0.85, nv.z) * smooth(0.65, 0.25, T) * smooth(-0.25, 0.15, fbm(p / 9.0, 2))
            nieve = max(nieve, smooth(1.5, 0.1, f))
            return c.lerp(Vector(NIEVE), nieve), act * 0.75 * (1.0 - nieve)
        extension = R * 1.15
        voxel, rejilla = 0.5, 0.8
        boca = Vector((0, 0, Ztop - 5.5))
        cam_suelo = (Vector((math.cos(af) * R * 0.85 + math.sin(af) * 22.0, math.sin(af) * R * 0.85 - math.cos(af) * 22.0, 1.8)),
                     Vector((0, 0, Ztop * 0.7)))
        for k in range(3):
            d = w * k * 5.0
            vapores.append((Vector((d.x, d.y, Ztop + 4.0 + k * 8.0)), Vector((rtop * (0.8 + 0.3 * k),) * 2 + (5.0 + k * 2.0,)),
                            0.10 - 0.02 * k))
        for _ in range(6):
            a, d = af + rnd.uniform(-0.8, 0.8), R * rnd.uniform(0.2, 0.7)
            x, y = math.cos(a) * d, math.sin(a) * d
            if datos(x, y)[3] < 0.5:
                continue
            vapores.append((Vector((x, y, h(x, y) + 3.0)), Vector((rnd.uniform(12, 20), rnd.uniform(12, 20), 3.5)), 0.035))
        ancho, alto = R * 1.6, Hm
    else:
        Rp = rnd.uniform(46, 62)
        Ra = Rp * rnd.uniform(2.1, 2.5)
        orilla = rnd.uniform(3.0, 4.2)
        Dp = rnd.uniform(18, 26)
        paso = rnd.uniform(0.8, 1.05)
        labio = rnd.uniform(0.3, 0.42)
        Hco = rnd.uniform(17, 24)
        Rco = Hco * rnd.uniform(1.35, 1.6)
        crat = rnd.uniform(1.6, 2.3)
        ac = math.radians(90.0 + rnd.uniform(-45, 45))
        dc = Rp + Rco * 0.8 + 8.0
        cc = (math.cos(ac) * dc, math.sin(ac) * dc)

        def rp_de(th):
            return Rp * (1.0 + 0.08 * fbm(Vector((math.cos(th) * 1.5, math.sin(th) * 1.5, s[2])), 2))

        def base(x, y):
            r = math.hypot(x, y)
            th = math.atan2(y, x)
            rp = rp_de(th)
            ra = Ra * (1.0 + 0.15 * fbm(Vector((math.cos(th) * 2.0, math.sin(th) * 2.0, s[3])), 2))
            act = smooth(-0.1, 0.2, fbm(Vector((math.cos(th) * 3.2, math.sin(th) * 3.2, s[4] + r / 90.0)), 2))
            if r < rp:
                u = r / rp
                z = orilla - 0.35 - 0.45 * smooth(0.96, 0.84, u) - Dp * smooth(0.78, 0.1, u) ** 1.4
                return z, None, 0.0, act, r, rp, ra, orilla
            fa = orilla * max(0.0, 1.0 - (r - rp) / (ra - rp)) ** 1.3
            z, k, fr = _terraza(fa, fbm(Vector((x / 16.0, y / 16.0, s[1])), 3) * 0.8, paso, labio, 1.0 - act)
            z = max(z * smooth(0.0, 1.6, fa), orilla + 0.1 - max(0.0, r - rp - 1.5) * 0.45, 0.0)
            return z, k, fr, act, r, rp, ra, fa
        ojos = []
        n_ojos = rnd.randint(3, 5)
        for _ in range(60):
            if len(ojos) >= n_ojos:
                break
            a, d = rnd.uniform(0, math.tau), rnd.uniform(Rp * 1.25, Ra * 0.8)
            x, y = math.cos(a) * d, math.sin(a) * d
            ro = rnd.uniform(3.5, 8.0)
            if math.hypot(x - cc[0], y - cc[1]) < Rco + ro + 6.0 or any(math.hypot(x - o[0], y - o[1]) < o[2] + ro + 8.0 for o in ojos):
                continue
            ojos.append((x, y, ro, base(x, y)[0]))

        def datos(x, y):
            b = list(base(x, y))
            ojo = 0.0
            for ox, oy, ro, oz in ojos:
                d = math.hypot(x - ox, y - oy)
                if d < ro:
                    b[0] = oz - 0.25 - 3.5 * (1.0 - (d / ro) ** 2) ** 0.7
                    ojo = 1.0
                elif d < ro + 2.5:
                    b[0] = max(b[0], oz + 0.05 + 0.12 * smooth(ro + 2.5, ro, d))
                    ojo = max(ojo, smooth(ro + 6.0, ro, d))
                elif d < ro + 6.0:
                    ojo = max(ojo, smooth(ro + 6.0, ro, d))
            wx = x + fbm(Vector((x / 12.0, y / 12.0, s[5])), 2) * 4.5
            wy = y + fbm(Vector((x / 12.0, y / 12.0, s[6])), 2) * 4.5
            zc = _cono(wx, wy, cc, Hco, Rco, crat, 1.25)
            if zc > 0.0:
                # Sinter a borbotones: bultos y repisas (el cono crece por capas de lo que salpica).
                m = smooth(0.0, 3.0, zc)
                zc += (fbm(Vector((x / 3.5, y / 3.5, s[7])), 3) * 1.8 + fbm(Vector((x / 9.0, y / 9.0, zc / 4.0)), 2) * 2.0) * m
            cono = zc > b[0]
            b[0] = max(b[0], zc)
            return b + [ojo, cono]

        def h(x, y):
            return datos(x, y)[0]

        def nivel(x, y):
            r = math.hypot(x, y)
            if r < rp_de(math.atan2(y, x)) + 1.2:
                return (orilla - 0.3, "prisma", Dp)
            for ox, oy, ro, oz in ojos:
                if math.hypot(x - ox, y - oy) < ro + 0.8:
                    return (oz - 0.2, "honda", 3.5)
            # (Las pocitas del manto no: en el juego salian losas amarillas escalonadas; su color ya va en
            # el suelo horneado.)
            return None

        def colorea(p, nv, gote):
            z, k, fr, act, r, rp, ra, fa, ojo, cono = datos(p.x, p.y)
            ru = fbm(p / 4.0 + Vector((s[7], 0, 0)), 2)
            seco = _rampa(SINTER, ru * 0.5 + 0.5)
            if r < rp:
                return _rampa(RAMPAS_AGUA["prisma"], (max(0.0, orilla - 0.3 - p.z) / Dp) ** 0.45) * 0.8, 0.6
            T = max(0.0, 1.0 - (r - rp) / (ra - rp))
            vivo = _rampa(TAPETE, 0.15 + (1.0 - T) * 0.8 + 0.1 * ru)
            c = seco.lerp(vivo, act * smooth(0.0, 0.3, T))
            c = c.lerp(_rampa(TAPETE, 0.2 + 0.3 * ru), ojo * 0.8)
            if cono:
                dc_ = math.hypot(p.x - cc[0], p.y - cc[1])
                pared = smooth(0.3, 0.75, 1.0 - nv.z)
                c = seco.lerp(Vector((0.62, 0.56, 0.46)), 0.6) * (0.75 + 0.4 * (gote * 0.5 + 0.5))
                c = c.lerp(Vector((0.86, 0.84, 0.78)), smooth(crat * 3.5, crat, dc_))
                c = c.lerp(_rampa(TAPETE, 0.45 + 0.3 * ru), pared * smooth(0.1, 0.4, gote) * 0.5)
            nieve = (1.0 - act) * smooth(0.5, 0.85, nv.z) * smooth(0.35, 0.05, T) * smooth(-0.25, 0.15, fbm(p / 9.0, 2))
            if cono:
                nieve *= 0.15
            else:
                nieve = max(nieve, smooth(0.2, 0.0, T) * (1.0 - ojo) * smooth(-0.3, 0.2, fbm(p / 7.0, 2) + 0.4 - T * 2.0))
            mojado = act * smooth(0.0, 0.3, T) + ojo * 0.5
            return c.lerp(Vector(NIEVE), nieve), mojado * 0.8 * (1.0 - nieve)
        extension = Ra * 1.25
        voxel, rejilla = 0.5, 0.8
        boca = Vector((cc[0], cc[1], Hco + crat * 0.25 - crat * 1.1))
        # A ras de suelo: en la orilla de enfrente, mirando la poza y el cono detras.
        a_c = ac - 1.75
        cam_suelo = (Vector((math.cos(a_c) * (Rp + 5.0), math.sin(a_c) * (Rp + 5.0), 2.2)), Vector((cc[0], cc[1], Hco * 0.4)))
        for k in range(6):
            a, d = rnd.uniform(0, math.tau), rnd.uniform(0, Rp * 0.6)
            vapores.append((Vector((math.cos(a) * d + w.x * k * 4, math.sin(a) * d + w.y * k * 4, orilla + 4.0 + k * 2.5)),
                            Vector((rnd.uniform(20, 30), rnd.uniform(20, 30), rnd.uniform(5, 8))), 0.045))
        for k in range(2):
            d = w * k * 4.0
            vapores.append((Vector((cc[0] + d.x, cc[1] + d.y, Hco + 3.0 + k * 6.0)), Vector((4.0 + 2 * k, 4.0 + 2 * k, 4.0 + k)), 0.12))
        for ox, oy, ro, oz in ojos:
            vapores.append((Vector((ox, oy, oz + 2.5)), Vector((ro * 1.2, ro * 1.2, 3.0)), 0.06))
        ancho, alto = Ra * 2.0, Hco
    X = extension
    BAJA = 0.8

    def hf(x, y):
        # Todo baja 0,8 m (lo llano queda bajo el suelo de la escena) y en el borde de la rejilla se
        # hunde mas (sin escalon).
        return h(x, y) - BAJA - 1.5 * smooth(X * 0.86, X, max(abs(x), abs(y)))
    fondo = -5.0
    ob = relieve_solido("Geiser", hf, -X, X, -X, X, rejilla, fondo=fondo)
    print("[MARAVILLA] geiser: relieve %d vertices" % len(ob.data.vertices))
    remesh(ob, voxel, suave=2)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < fondo + 1.2], context="VERTS")
    bm.to_mesh(ob.data)
    bm.free()
    print("[MARAVILLA] geiser: remallado %d caras" % len(ob.data.polygons))
    pinta_geiser(ob, colorea, rnd, goteo=0.55 if estilo == 0 else 0.8, alza=BAJA)
    aguas = [agua_por_niveles("Poza", nivel, h, -X * 0.9, X * 0.9, -X * 0.9, X * 0.9, 1.0)]
    aguas[0].location.z = -BAJA
    boca.z -= BAJA
    vapores = [(c - Vector((0, 0, BAJA)), r_, d_) for c, r_, d_ in vapores]
    print("[MARAVILLA] geiser: agua %d caras" % len(aguas[0].data.polygons))
    nave_p = None
    for k in range(24):
        a = math.radians(-42.0 + k * 15.0)
        q = Vector((math.cos(a) * ancho * 0.6, math.sin(a) * ancho * 0.6, 0.0))
        if hf(q.x, q.y) < 1.2 and abs(hf(q.x + 8, q.y) - hf(q.x - 8, q.y)) < 1.0:
            nave_p = q
            break
    nave_p = nave_p or Vector((ancho * 0.7, -ancho * 0.6, 0.0))
    nave_p.z = hf(nave_p.x, nave_p.y) + 0.5
    # Rocas oscuras que asoman de la nieve alrededor (escala y contraste), fuera de la maravilla y lejos
    # de la nave y de las camaras.
    libres = [nave_p] + ([cam_suelo[0]] if cam_suelo else [])
    r0 = X * 0.92
    r1 = max(245.0, r0 + 40.0)
    piezas = []
    for _ in range(400):
        if len(piezas) >= 70:
            break
        a, d = rnd.uniform(0, math.tau), r0 + (r1 - r0) * rnd.random() ** 1.4
        c = Vector((math.cos(a) * d, math.sin(a) * d, 0.0))
        if any((c.xy - q.xy).length < 30.0 for q in libres) or hf(c.x, c.y) > -0.2:
            continue
        rr = rnd.uniform(1.2, 3.0) if rnd.random() < 0.8 else rnd.uniform(4.0, 8.0)
        c.z = -0.5 - rr * 0.25
        bloque_caido(piezas, c, rr, rnd)
    rocas = elipsoides(piezas, "Rocas", seg=14, anillos=8)
    remesh(rocas, 0.3, suave=2)
    esculpe_roca(rocas, random.Random(semilla + 31), escala=5.0, banda=1.2, cornisa=0.15, bloque=2.0,
                 paleta=[(0.09, 0.085, 0.08), (0.13, 0.12, 0.11), (0.07, 0.07, 0.07), (0.16, 0.14, 0.12)],
                 oscuro=(0.03, 0.03, 0.03))
    me = rocas.data
    col = me.color_attributes["Col"]
    for v in me.vertices:
        nz = me.vertex_normals[v.index].vector.z
        k = smooth(0.55, 0.85, nz + fbm(v.co / 1.5, 2) * 0.3)
        c0 = col.data[v.index].color
        col.data[v.index].color = tuple(c0[j] * (1 - k) + NIEVE[j] * k for j in range(3)) + (1.0,)
    return [ob], {"ancho": ancho, "fondo": ancho, "alto": alto, "centro": Vector((0, 0, alto * 0.4)), "suelo": "nieve",
                  "pie": nave_p, "nave": nave_p, "hf": hf, "aguas": aguas, "vapores": vapores, "boca": boca,
                  "chorro": rnd.uniform(135, 165), "hielo": estilo == 0, "cam_z": ancho * (0.2 if estilo == 0 else 0.3),
                  "lejos": 2.6, "cam_suelo": cam_suelo, "rocas": rocas, "nivel": nivel, "h": h, "X": X, "BAJA": BAJA}


def mat_geiser(hielo):
    """El sinter o el hielo del geiser: el color por vertice, y "Brillo" (lo mojado o el hielo liso)
    baja la rugosidad; el hielo deja pasar algo de luz por dentro (subsuperficie azulada)."""
    m = mat_roca()
    m.name = "Hielo" if hielo else "Sinter"
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "Brillo"
    mr = nt.nodes.new("ShaderNodeMapRange")
    mr.inputs["To Min"].default_value = 0.88
    mr.inputs["To Max"].default_value = 0.08 if hielo else 0.22
    nt.links.new(at.outputs["Fac"], mr.inputs["Value"])
    nt.links.new(mr.outputs["Result"], b.inputs["Roughness"])
    for n in nt.nodes:
        if n.type == "BUMP":
            n.inputs["Strength"].default_value = 0.15 if hielo else 0.3
    if hielo:
        for k, v in (("Subsurface Radius", (0.35, 0.65, 1.0)), ("Subsurface Scale", 1.5)):
            try:
                b.inputs[k].default_value = v
            except Exception:
                pass
        nt.links.new(_op(nt, "MULTIPLY", at.outputs["Fac"], v=0.6), b.inputs["Subsurface Weight"])
        nt.links.new(at.outputs["Fac"], b.inputs["Coat Weight"])
    return m


def mat_poza():
    """El agua caliente de las pozas: el color por vertice (sale de la hondura: los anillos), casi espejo,
    y algo de luz propia para que el color se lea bajo el reflejo del cielo."""
    m = bpy.data.materials.new("Poza")
    _nodos(m)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], b.inputs["Base Color"])
    nt.links.new(vc.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.15
    b.inputs["Roughness"].default_value = 0.04
    b.inputs["IOR"].default_value = 1.33
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 0.5
    tx.inputs["Detail"].default_value = 6.0
    bu = nt.nodes.new("ShaderNodeBump")
    bu.inputs["Strength"].default_value = 0.04
    nt.links.new(tx.outputs["Fac"], bu.inputs["Height"])
    nt.links.new(bu.outputs["Normal"], b.inputs["Normal"])
    return m


# ------------------------------------------------------------ VOLCAN ACTIVO
#
# Un volcan que se posa (como el geiser y el arco, no un paisaje): de 1 a 2,5 km de ancho. Tan grande que
# el relieve se calcula entero con numpy en una rejilla (ruido de Perlin propio, vectorizado): punto a
# punto con mathutils eran millones de llamadas.

import numpy as np

CENIZA = np.array([0.25, 0.20, 0.16])
ESCORIA = np.array([0.15, 0.11, 0.09])
OXIDO = np.array([0.30, 0.13, 0.07])
AZUFRE = np.array([0.66, 0.56, 0.20])
BASALTO = np.array([0.045, 0.042, 0.040])
HUMO = (0.24, 0.22, 0.21)


def _hash01(ix, iy, sem):
    h = ix.astype(np.uint64) * np.uint64(374761393) + iy.astype(np.uint64) * np.uint64(668265263) + np.uint64((sem * 1442695041) & 0xffffffff)
    h = (h ^ (h >> np.uint64(13))) * np.uint64(1274126177)
    h = h ^ (h >> np.uint64(16))
    return (h & np.uint64(0xffffff)).astype(np.float64) / float(0xffffff)


def perlin2(x, y, sem):
    """Ruido de Perlin 2D sobre arrays (aprox. -0,7..0,7)."""
    x0 = np.floor(x)
    y0 = np.floor(y)
    fx = x - x0
    fy = y - y0
    ix = x0.astype(np.int64)
    iy = y0.astype(np.int64)

    def g(ox, oy):
        a = _hash01(ix + ox, iy + oy, sem) * math.tau
        return np.cos(a) * (fx - ox) + np.sin(a) * (fy - oy)
    u = fx * fx * fx * (fx * (fx * 6 - 15) + 10)
    v = fy * fy * fy * (fy * (fy * 6 - 15) + 10)
    a = g(0, 0) * (1 - u) + g(1, 0) * u
    b = g(0, 1) * (1 - u) + g(1, 1) * u
    return a * (1 - v) + b * v


def fbm2(x, y, sem, oct=4, gan=0.5):
    s = np.zeros_like(x)
    a, f, n = 1.0, 1.0, 0.0
    for k in range(oct):
        s += a * perlin2(x * f, y * f, sem + k * 101)
        n += a
        a *= gan
        f *= 2.0
    return s / n * 1.5


def suave_np(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def malla_rejilla(nombre, X, Y, Z):
    """Una malla de cuadros a partir de una rejilla de alturas (arrays 2D)."""
    ny, nx = Z.shape
    verts = np.stack([X.ravel(), Y.ravel(), Z.ravel()], 1)
    i = (np.arange(ny - 1)[:, None] * nx + np.arange(nx - 1)[None, :]).ravel()
    quads = np.stack([i, i + 1, i + nx + 1, i + nx], -1)
    me = bpy.data.meshes.new(nombre)
    me.vertices.add(len(verts))
    me.vertices.foreach_set("co", verts.ravel())
    me.loops.add(quads.size)
    me.loops.foreach_set("vertex_index", quads.ravel())
    me.polygons.add(len(quads))
    me.polygons.foreach_set("loop_start", np.arange(0, quads.size, 4))
    me.polygons.foreach_set("loop_total", np.full(len(quads), 4))
    me.update(calc_edges=True)
    return objeto(nombre, me)


def _muestra(A, x, y, x0, paso):
    """Valor bilineal de la rejilla A en (x, y)."""
    ny, nx = A.shape
    fx = min(max((x - x0) / paso, 0.0), nx - 1.001)
    fy = min(max((y - x0) / paso, 0.0), ny - 1.001)
    i, j = int(fx), int(fy)
    u, v = fx - i, fy - j
    return (A[j, i] * (1 - u) + A[j, i + 1] * u) * (1 - v) + (A[j + 1, i] * (1 - u) + A[j + 1, i + 1] * u) * v


def cauce(Zb, x0, paso, inicio, rumbo, largo, rnd, serpentea=0.35):
    """El camino de una colada: baja por la mayor pendiente de Zb desde `inicio`, empujada hacia `rumbo`
    y serpenteando. Lista de (x, y)."""
    gy, gx = np.gradient(Zb, paso)
    p = Vector(inicio)
    d0 = Vector(rumbo).normalized()
    out = [p.copy()]
    hecho = 0.0
    fase = rnd.uniform(0, 100)
    paso_c = paso * 2.0
    while hecho < largo:
        g = Vector((-_muestra(gx, p.x, p.y, x0, paso), -_muestra(gy, p.x, p.y, x0, paso)))
        d = d0 * 0.8 + (g.normalized() if g.length > 1e-4 else d0) * 1.0
        ang = math.sin(hecho / 90.0 + fase) * serpentea + math.sin(hecho / 31.0 + fase * 1.7) * serpentea * 0.4
        d = Matrix.Rotation(ang, 2) @ d.normalized()
        p = p + d * paso_c
        out.append(p.copy())
        hecho += paso_c
    return out


def estampa_colada(Z, F, CAL, X0, paso, puntos, ancho, grosor, Zb, caliente=0.0, lobulo=1.6, sem=0):
    """Pone una colada sobre Z: a lo largo del cauce, una lengua de `grosor` m con sus diques en los
    bordes, que se ensancha y engorda en el frente (el lobulo). F guarda donde hay colada (0..1) y CAL lo
    caliente que esta (la activa: el cauce del centro y el frente)."""
    ny, nx = Z.shape
    n = len(puntos)
    for k, p in enumerate(puntos):
        t = k / max(1, n - 1)
        # La anchura va y viene (estrechamientos, ensanches) y crece hacia el frente.
        varia = 0.75 + 0.5 * (math.sin(k * 0.23 + sem) * 0.5 + 0.5) * (math.sin(k * 0.071 + sem * 1.3) * 0.5 + 0.5) * 1.6
        w = ancho * varia * (0.7 + 0.6 * t + (lobulo - 1.0) * suave_np(0.8, 1.0, np.array(t)).item())
        th = grosor * (0.7 + 0.5 * t) * (1.0 + 0.6 * suave_np(0.85, 1.0, np.array(t)).item())
        i0 = int((p.x - w - X0) / paso)
        i1 = int((p.x + w - X0) / paso) + 2
        j0 = int((p.y - w - X0) / paso)
        j1 = int((p.y + w - X0) / paso) + 2
        i0, j0 = max(i0, 0), max(j0, 0)
        i1, j1 = min(i1, nx), min(j1, ny)
        if i0 >= i1 or j0 >= j1:
            continue
        xs = X0 + np.arange(i0, i1) * paso
        ys = X0 + np.arange(j0, j1) * paso
        XX, YY = np.meshgrid(xs, ys)
        # Borde irregular: el ruido mueve la orilla (lenguas y entrantes), no un tubo de compas.
        d = np.sqrt((XX - p.x) ** 2 + (YY - p.y) ** 2) / w + perlin2(XX / 22.0, YY / 22.0, sem + 50) * 0.45
        dentro = d < 1.0
        perfil = np.sqrt(np.clip(1.0 - d ** 4, 0.0, 1.0)) + 0.3 * np.exp(-((d - 0.82) / 0.09) ** 2)
        zc = Zb[j0:j1, i0:i1] + th * perfil
        sub = Z[j0:j1, i0:i1]
        Z[j0:j1, i0:i1] = np.where(dentro, np.maximum(sub, zc), sub)
        F[j0:j1, i0:i1] = np.maximum(F[j0:j1, i0:i1], np.where(dentro, perfil.clip(0, 1), 0.0))
        if caliente > 0.0:
            canal = np.clip(1.0 - d / 0.3, 0.0, 1.0) * 0.55
            frente = suave_np(0.7, 1.0, np.array(t)).item()
            CAL[j0:j1, i0:i1] = np.maximum(CAL[j0:j1, i0:i1], np.where(dentro, caliente * np.maximum(canal * 0.8, frente * (1.0 - d)), 0.0))


def columna_humo(base, radio, alto, rnd, densidad=0.035, deriva=0.35, n=20):
    """Columna de humo: bocanadas de tamaño y sitio distintos que se abren al subir y se tuercen con el
    viento (alineadas y del mismo tamaño parecian un embudo liso)."""
    w = VIENTO.normalized()
    out = []
    for k in range(n):
        t = (k + rnd.random() * 0.8) / n
        r = radio * (0.45 + 1.7 * t) * rnd.uniform(0.75, 1.25)
        d = w * alto * deriva * t ** 1.6
        lado = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), 0)) * r * 0.35
        out.append((Vector((base.x + d.x + lado.x, base.y + d.y + lado.y, base.z + alto * t)),
                    Vector((r * rnd.uniform(0.9, 1.2), r * rnd.uniform(0.9, 1.2), r * rnd.uniform(0.6, 0.9))),
                    densidad * (1.0 - 0.55 * t) * rnd.uniform(0.8, 1.2)))
    return out


def volcan(semilla):
    """Volcan activo de los planetas volcanicos. Tres maneras segun la semilla:
       0  estratovolcan: cono empinado de 450-650 m con barrancos, crater con un lago de lava en el fondo,
          azufre en el borde y coladas negras por un flanco (una, viva: grietas al rojo y el frente);
       1  escudo con caldera: ancho y bajo, con una gran caldera de paredes escalonadas y un lago de lava;
          coladas viejas por todas partes y una fisura viva que baja por el flanco;
       2  cono de ceniza: un cono de escoria rojiza con el crater roto por un lado, del que sale un campo
          de lava en abanico (negro, con grietas al rojo y el frente vivo)."""
    rnd = random.Random(semilla * 9973 + 41)
    estilo = semilla % 3
    sem = semilla * 7 + 3
    w = VIENTO.normalized()
    if estilo == 0:
        R = rnd.uniform(1000, 1200)
        H = R * rnd.uniform(0.44, 0.54)
        E = R * 1.3
    elif estilo == 1:
        R = rnd.uniform(1100, 1300)
        H = rnd.uniform(220, 300)
        E = R * 1.25
    else:
        R = rnd.uniform(420, 520)
        H = R * rnd.uniform(0.42, 0.5)
        E = R * 3.0
    N = 700
    paso = 2 * E / (N - 1)
    xs = -E + np.arange(N) * paso
    X, Y = np.meshgrid(xs, xs)
    # Dominio torcido: ni el cono ni la caldera son circulos de compas.
    WX = X + fbm2(X / 700.0, Y / 700.0, sem, 3) * R * 0.07
    WY = Y + fbm2(X / 700.0 + 9.1, Y / 700.0, sem + 1, 3) * R * 0.07
    r = np.sqrt(WX ** 2 + WY ** 2)
    th = np.arctan2(WY, WX)
    lob = 1.0 + 0.09 * fbm2(np.cos(th) * 1.5, np.sin(th) * 1.5, sem + 2, 2)
    t = r / (R * lob)
    # Barrancos: ruido acanalado en coordenadas polares (estrias que bajan del crater).
    Nb = rnd.randint(22, 34)
    acan = 1.0 - np.abs(perlin2(th * Nb / math.tau * 3.0, np.log(r + 30.0) * 2.2, sem + 3)) * 1.6
    acan = np.clip(acan, 0.0, 1.0) ** 2.0
    grano = fbm2(X / 60.0, Y / 60.0, sem + 4, 4)
    lago = None
    humo = []
    vapores = []
    lava_luz = []
    if estilo == 0:
        rc = H * rnd.uniform(0.26, 0.32)
        prof = rc * rnd.uniform(0.5, 0.65)
        Zc = H * np.clip(1.0 - t, 0.0, 1.0) ** 1.75
        z_borde = H * (1.0 - rc / R) ** 1.75
        rr = r / rc
        crater = z_borde + rc * 0.08 * suave_np(1.5, 1.0, rr) - prof * np.clip(1.0 - rr ** 2, 0.0, 1.0) ** 0.6
        Zb = np.where(rr < 1.0, crater, Zc + rc * 0.08 * suave_np(1.5, 1.0, rr))
        lad = suave_np(0.12, 0.3, t) * (1.0 - suave_np(0.8, 1.05, t))
        # Los barrancos no por igual en todo el contorno (hay sectores lisos).
        sector = suave_np(-0.3, 0.3, fbm2(np.cos(th) * 2.0, np.sin(th) * 2.0, sem + 11, 2))
        Zb = Zb - H * 0.045 * acan * lad * (0.35 + 0.65 * sector) + grano * H * 0.012 * (0.3 + lad) * suave_np(1.15, 0.95, t)
        z_lago = z_borde - prof * 0.82
        lago = (0.0, 0.0, rc * 0.42, z_lago)
        boca = Vector((0, 0, z_lago))
        humo = columna_humo(Vector((0, 0, z_borde + 20)), rc * 0.8, rnd.uniform(800, 1000), rnd, 0.04)
        lava_luz.append((Vector((0, 0, z_lago + 10)), rc * 1.6))
    elif estilo == 1:
        rk = R * rnd.uniform(0.3, 0.38)
        prof = rnd.uniform(110, 150)
        Zc = H * np.clip(1.0 - t ** 2.2, 0.0, 1.0) ** 0.9 * (1.0 - suave_np(0.85, 1.08, t) * 0.3)
        z_borde = H * (1.0 - (rk / R) ** 2.2) ** 0.9
        rr = r / rk
        # Paredes escalonadas (bancos de cada hundimiento) y el fondo llano.
        banco = np.floor(suave_np(1.0, 0.82, rr) * 4.0 + fbm2(X / 90.0, Y / 90.0, sem + 5, 2) * 0.6) / 4.0
        pared = suave_np(1.0, 0.78, rr)
        Zb = Zc - prof * np.clip(np.maximum(banco, pared * 0.3) * 0.7 + pared * 0.3, 0.0, 1.0)
        Zb = Zb - H * 0.025 * acan * suave_np(0.4, 0.6, t) + grano * 4.0 * suave_np(1.15, 0.95, t)
        z_lago = z_borde - prof + 8.0
        lago = (0.0, 0.0, rk * 0.7, z_lago)
        boca = Vector((0, 0, z_lago))
        humo = columna_humo(Vector((0, 0, z_lago + 40)), rk * 0.3, rnd.uniform(500, 700), rnd, 0.025, deriva=0.6)
        lava_luz.append((Vector((0, 0, z_lago + 15)), rk * 1.2))
    else:
        rc = R * rnd.uniform(0.28, 0.33)
        ab = math.radians(rnd.uniform(-130, -50))       # hacia donde esta roto el crater (y sale la colada)
        Zc = H * np.clip(1.0 - t, 0.0, 1.0) ** 1.25
        z_borde = H * (1.0 - rc / R) ** 1.25
        rr = r / rc
        crater = z_borde - rc * 0.55 * np.clip(1.0 - rr ** 2, 0.0, 1.0) ** 0.7
        Zb = np.where(rr < 1.0, crater, Zc)
        # La brecha: el borde del crater falta hacia `ab` (una herradura).
        dang = np.abs(np.angle(np.exp(1j * (th - ab))))
        brecha = suave_np(0.55, 0.15, dang) * suave_np(0.4, 1.2, rr) * (1.0 - suave_np(1.0, 2.2, t))
        Zb = Zb - brecha * np.maximum(Zb - z_borde * 0.35, 0.0) * 0.85
        Zb = Zb + grano * H * 0.01 * suave_np(1.15, 0.95, t)
        boca = Vector((math.cos(ab) * rc * 0.4, math.sin(ab) * rc * 0.4, z_borde * 0.4))
        humo = columna_humo(Vector((0, 0, z_borde + 10)), rc * 0.5, rnd.uniform(350, 450), rnd, 0.035, n=14)
    Z = Zb.copy()
    F = np.zeros_like(Z)
    CAL = np.zeros_like(Z)
    # Coladas
    if estilo == 0:
        lado = rnd.uniform(0, math.tau)
        for k in range(rnd.randint(4, 6)):
            a = lado + rnd.uniform(-1.4, 1.4)
            viva = k == 0
            ini = (math.cos(a) * rc * 1.05, math.sin(a) * rc * 1.05)
            pts = cauce(Zb, -E, paso, ini, (math.cos(a), math.sin(a)), R * rnd.uniform(0.6, 1.15), rnd)
            estampa_colada(Z, F, CAL, -E, paso, pts, rnd.uniform(28, 55), rnd.uniform(5, 10), Zb, 1.0 if viva else 0.0, sem=rnd.randint(0, 9999))
            if viva:
                lava_luz.append((Vector((pts[-1].x, pts[-1].y, _muestra(Z, pts[-1].x, pts[-1].y, -E, paso) + 15)), 160.0))
    elif estilo == 1:
        a0 = rnd.uniform(0, math.tau)
        for k in range(rnd.randint(5, 7)):
            a = a0 + rnd.uniform(-1.8, 1.8)
            ini = (math.cos(a) * rk * rnd.uniform(1.1, 1.6), math.sin(a) * rk * rnd.uniform(1.1, 1.6))
            pts = cauce(Zb, -E, paso, ini, (math.cos(a), math.sin(a)), R * rnd.uniform(0.25, 0.9), rnd, 0.45)
            estampa_colada(Z, F, CAL, -E, paso, pts, rnd.uniform(35, 80), rnd.uniform(3, 7), Zb, 0.0, sem=rnd.randint(0, 9999))
        a = rnd.uniform(0, math.tau)
        ini = (math.cos(a) * rk * 1.25, math.sin(a) * rk * 1.25)
        pts = cauce(Zb, -E, paso, ini, (math.cos(a), math.sin(a)), R * 0.85, rnd, 0.15)
        estampa_colada(Z, F, CAL, -E, paso, pts, 30.0, 4.0, Zb, 1.0, lobulo=2.2, sem=rnd.randint(0, 9999))
        lava_luz.append((Vector((pts[-1].x, pts[-1].y, _muestra(Z, pts[-1].x, pts[-1].y, -E, paso) + 15)), 180.0))
    else:
        for k in range(rnd.randint(7, 10)):
            a = ab + rnd.uniform(-0.5, 0.5)
            ini = (math.cos(ab) * rc * 0.9, math.sin(ab) * rc * 0.9)
            pts = cauce(Zb, -E, paso, ini, (math.cos(a), math.sin(a)), R * rnd.uniform(1.6, 2.6), rnd, 0.45)
            estampa_colada(Z, F, CAL, -E, paso, pts, rnd.uniform(60, 110), rnd.uniform(6, 11), Zb, 0.9 if k < 3 else 0.0, lobulo=1.9, sem=rnd.randint(0, 9999))
            if k < 3:
                lava_luz.append((Vector((pts[-1].x, pts[-1].y, _muestra(Z, pts[-1].x, pts[-1].y, -E, paso) + 15)), 170.0))
        for k in range(4):
            q = cauce(Zb, -E, paso, (math.cos(ab) * rc, math.sin(ab) * rc), (math.cos(ab), math.sin(ab)), R * 1.8, rnd, 0.4)
            p = q[int(len(q) * rnd.uniform(0.3, 0.9))]
            vapores.append((Vector((p.x, p.y, _muestra(Z, p.x, p.y, -E, paso) + 10)), Vector((55, 55, 12)), 0.015))
    # Rugosidad de la lava (malpais): bultos y crestas de presion dentro de las coladas.
    rug = fbm2(X / 9.0, Y / 9.0, sem + 6, 3) * 1.6 + np.abs(perlin2(X / 26.0, Y / 26.0, sem + 7)) * 2.5
    Z = Z + rug * F
    # En el borde de la rejilla, bajo el suelo de la escena.
    Z = Z - 1.5 * suave_np(E * 0.88, E, np.maximum(np.abs(X), np.abs(Y))) - 0.8
    # Color por vertice
    gy, gx = np.gradient(Z, paso)
    nz = 1.0 / np.sqrt(1.0 + gx ** 2 + gy ** 2)
    alto = np.clip(Z / max(H, 1.0), 0.0, 1.0)
    ruido_c = fbm2(X / 40.0, Y / 40.0, sem + 8, 3)
    C = CENIZA[None, None, :] * (1.0 - alto[..., None]) + ESCORIA[None, None, :] * alto[..., None]
    C = C * (0.85 + 0.3 * (ruido_c[..., None] * 0.5 + 0.5))
    # Bandas de oxido cerca de la cima y en la escoria del cono de ceniza.
    ox = suave_np(0.1, 0.5, fbm2(X / 120.0, Y / 120.0, sem + 9, 2)) * (suave_np(0.45, 0.8, alto) if estilo != 2 else suave_np(0.05, 0.3, alto))
    C = C * (1 - ox[..., None] * 0.7) + OXIDO[None, None, :] * ox[..., None] * 0.7
    # Barrancos mas oscuros, y la ceniza clara que se queda en lo llano de abajo.
    C = C * (1.0 - 0.35 * (acan * suave_np(0.1, 0.5, alto))[..., None])
    C = C * (1.0 + 0.25 * (suave_np(0.85, 0.98, nz) * (1.0 - alto))[..., None])
    # Azufre en el borde del crater (y alrededor de las bocas del cono).
    if estilo != 1:
        cerca_c = suave_np(1.6, 1.0, r / (rc if estilo == 0 else rc)) * suave_np(0.6, 0.95, r / rc)
    else:
        cerca_c = suave_np(1.25, 1.0, r / rk) * suave_np(0.8, 0.98, r / rk)
    az = cerca_c * suave_np(0.1, 0.4, fbm2(X / 25.0, Y / 25.0, sem + 10, 3))
    C = C * (1 - az[..., None]) + AZUFRE[None, None, :] * az[..., None] * (0.8 + 0.4 * (ruido_c[..., None] * 0.5 + 0.5))
    # Coladas: basalto negro (la viva, un poco mas parda en el frente).
    fl = np.clip(F * 1.4, 0.0, 1.0)
    C = C * (1 - fl[..., None]) + BASALTO[None, None, :] * fl[..., None] * (0.8 + 0.5 * (rug[..., None] / 4.0 + 0.5))
    C = np.clip(C, 0.0, 1.0)
    ob = malla_rejilla("Volcan", X, Y, Z)
    me = ob.data
    at = me.color_attributes.new("Col", "FLOAT_COLOR", "POINT")
    at.data.foreach_set("color", np.concatenate([C.reshape(-1, 3), np.ones((C.size // 3, 1))], 1).ravel())
    la = me.attributes.new("Lava", "FLOAT", "POINT")
    la.data.foreach_set("value", np.clip(CAL, 0.0, 1.0).ravel())
    suaviza_sombreado(me)
    cavidad(me, fuerza=0.5, claro=0.06)
    obs = [ob]
    if lago:
        lx, ly, lr, lz = lago
        lo = lamina("Lago", circulo(lx, ly, lr, n=96, rnd=rnd, irregular=0.18), lz - 0.8)
        obs.append(lo)
    print("[MARAVILLA] volcan: %d caras" % len(me.polygons))

    def hf(x, y):
        return _muestra(Z, x, y, -E, paso)
    ancho = (R if estilo != 2 else R * 1.7) * 2.0
    a_n = math.radians(-40.0)
    dn = R * 1.12 if estilo != 2 else R * 1.25
    nave_p = Vector((math.cos(a_n) * dn, math.sin(a_n) * dn, 0.0))
    for k in range(24):
        q = Vector((math.cos(a_n + k * 0.26) * dn, math.sin(a_n + k * 0.26) * dn, 0.0))
        if _muestra(F, q.x, q.y, -E, paso) < 0.05 and abs(hf(q.x + 8, q.y) - hf(q.x - 8, q.y)) < 2.0:
            nave_p = q
            break
    nave_p.z = max(hf(nave_p.x, nave_p.y), -0.5) + 0.5
    if estilo == 2:
        # Al borde del campo de lava, de lado, mirando al cono por encima de la colada.
        a_c = ab + 0.75
        cam_suelo = (Vector((math.cos(a_c) * R * 1.9, math.sin(a_c) * R * 1.9, 5.0)), Vector((0, 0, H * 0.5)))
    else:
        a_c = a_n - 0.35
        cam_suelo = (Vector((math.cos(a_c) * R * 1.3, math.sin(a_c) * R * 1.3, 2.5)), Vector((0, 0, H * 0.55)))
    return obs, {"ancho": ancho, "fondo": ancho, "alto": H, "centro": Vector((0, 0, H * 0.35)), "suelo": "ceniza",
                 "pie": nave_p, "nave": nave_p, "hf": hf, "humo": humo, "vapores": vapores, "luces_lava": lava_luz,
                 "boca": boca, "cam_z": ancho * 0.14, "lejos": 1.9, "giro": 1.0, "llano": E * 0.95, "estilo": estilo,
                 "cam_suelo": cam_suelo}


def mat_volcan(fuerza):
    """La roca del volcan: el color por vertice y, donde la lava esta viva (atributo "Lava"), grietas al
    rojo (Voronoi: los bordes de las placas de costra) y lo fundido del todo en el cauce y el frente."""
    m = mat_roca()
    m.name = "Volcan"
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    at = nt.nodes.new("ShaderNodeAttribute")
    at.attribute_name = "Lava"
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.feature = "DISTANCE_TO_EDGE"
    vo.inputs["Scale"].default_value = 0.12
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    grieta = _op(nt, "SUBTRACT", None, _op(nt, "MULTIPLY", vo.outputs["Distance"], v=10.0, clamp=True), v0=1.0)
    fundido = _op(nt, "MULTIPLY", _op(nt, "SUBTRACT", at.outputs["Fac"], v=0.8), v=5.0, clamp=True)
    brillo = _op(nt, "MULTIPLY", _op(nt, "MAXIMUM", _op(nt, "MULTIPLY", grieta, at.outputs["Fac"]), fundido), v=fuerza)
    b.inputs["Emission Color"].default_value = (1.0, 0.33, 0.05, 1)
    nt.links.new(brillo, b.inputs["Emission Strength"])
    return m


def mat_lago_lava(fuerza):
    """El lago de lava: placas de costra oscura que flotan y grietas al rojo entre ellas."""
    m = bpy.data.materials.new("LagoLava")
    _nodos(m)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tc = nt.nodes.new("ShaderNodeTexCoord")
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.feature = "DISTANCE_TO_EDGE"
    vo.inputs["Scale"].default_value = 0.05
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 0.02
    nt.links.new(tc.outputs["Object"], tx.inputs["Vector"])
    grieta = _op(nt, "SUBTRACT", None, _op(nt, "MULTIPLY", vo.outputs["Distance"], v=6.0, clamp=True), v0=1.0)
    vivo = _op(nt, "ADD", _op(nt, "MULTIPLY", grieta, v=1.0), _op(nt, "MULTIPLY", tx.outputs["Fac"], v=0.35))
    b.inputs["Base Color"].default_value = (0.03, 0.025, 0.02, 1)
    b.inputs["Roughness"].default_value = 0.7
    b.inputs["Emission Color"].default_value = (1.0, 0.36, 0.06, 1)
    nt.links.new(_op(nt, "MULTIPLY", vivo, v=fuerza), b.inputs["Emission Strength"])
    return m


# ------------------------------------------------------------ materiales

def _nodos(idb):
    try:
        idb.use_nodes = True
    except Exception:
        pass


def mat_roca():
    m = bpy.data.materials.new("Roca")
    _nodos(m)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    a = nt.nodes.new("ShaderNodeVertexColor")
    a.layer_name = "Col"
    nt.links.new(a.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.9
    # Grano fino de la piedra (bump), que no esta en la malla.
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 0.9
    tx.inputs["Detail"].default_value = 10.0
    bu = nt.nodes.new("ShaderNodeBump")
    bu.inputs["Strength"].default_value = 0.35
    bu.inputs["Distance"].default_value = 0.3
    nt.links.new(tx.outputs["Fac"], bu.inputs["Height"])
    nt.links.new(bu.outputs["Normal"], b.inputs["Normal"])
    return m


def mat_cristal(color, noche):
    """Cristal con cuerpo: refraccion por trazado de rayos, color mas saturado en el nucleo
    (los bordes, por Fresnel, mas claros), bandas de crecimiento por dentro y un brillo propio
    que sube hacia la punta; de noche ese brillo manda."""
    m = bpy.data.materials.new("Cristal")
    _nodos(m)
    for k, v in (("surface_render_method", "DITHERED"), ("use_raytrace_refraction", True)):
        try:
            setattr(m, k, v)
        except Exception:
            pass
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    c = Vector(color)
    # Saturado y algo oscuro: el color lo da sobre todo lo que se ve a traves.
    sat = Vector((c.x ** 1.6, c.y ** 1.6, c.z ** 1.6))
    b.inputs["Base Color"].default_value = (sat.x, sat.y, sat.z, 1)
    b.inputs["Roughness"].default_value = 0.04
    b.inputs["Transmission Weight"].default_value = 0.85
    b.inputs["IOR"].default_value = 1.6
    b.inputs["Coat Weight"].default_value = 1.0
    b.inputs["Coat Roughness"].default_value = 0.02
    at = nt.nodes.new("ShaderNodeVertexColor")
    at.layer_name = "Col"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(at.outputs["Color"], sep.inputs["Color"])
    # Bandas de crecimiento: ruido estirado en vertical que aclara capas dentro del cristal.
    tc = nt.nodes.new("ShaderNodeTexCoord")
    mp = nt.nodes.new("ShaderNodeMapping")
    mp.inputs["Scale"].default_value = (0.015, 0.015, 0.09)
    nt.links.new(tc.outputs["Object"], mp.inputs["Vector"])
    bandas = nt.nodes.new("ShaderNodeTexNoise")
    bandas.inputs["Scale"].default_value = 3.0
    bandas.inputs["Detail"].default_value = 4.0
    nt.links.new(mp.outputs["Vector"], bandas.inputs["Vector"])
    rb = nt.nodes.new("ShaderNodeValToRGB")
    rb.color_ramp.elements[0].position = 0.42
    rb.color_ramp.elements[1].position = 0.78
    nt.links.new(bandas.outputs["Fac"], rb.inputs["Fac"])
    # Fresnel: el nucleo (de frente) mas intenso, el borde mas claro.
    lw = nt.nodes.new("ShaderNodeLayerWeight")
    lw.inputs["Blend"].default_value = 0.35
    # Emision = color * (0.25 + punta * 0.9 + bandas * 0.5) * (1 - borde * 0.6) * fuerza
    def op(o, a=None, b_=None, v=None):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = o
        if a is not None:
            nt.links.new(a, n.inputs[0])
        if b_ is not None:
            nt.links.new(b_, n.inputs[1])
        if v is not None:
            n.inputs[1].default_value = v
        return n.outputs[0]
    fa = nt.nodes.new("ShaderNodeAttribute")
    fa.attribute_name = "Cara"
    var = op("ADD", op("MULTIPLY", fa.outputs["Fac"], v=0.7), v=0.6)       # 0,6 a 1,3 por faceta
    tinte = nt.nodes.new("ShaderNodeMix")
    tinte.data_type = "RGBA"
    tinte.inputs["A"].default_value = (sat.x, sat.y, sat.z, 1)
    tinte.inputs["B"].default_value = (min(1, c.x * 1.1 + 0.1), min(1, c.y * 1.1 + 0.1), min(1, c.z * 1.1 + 0.1), 1)
    nt.links.new(fa.outputs["Fac"], tinte.inputs["Factor"])
    nt.links.new(tinte.outputs["Result"], b.inputs["Base Color"])
    punta = op("MULTIPLY", sep.outputs["Red"], v=0.9)
    ban = op("MULTIPLY", rb.outputs["Color"], v=0.3)
    base = op("ADD", op("ADD", punta, ban), v=0.25)
    de_frente = op("SUBTRACT", None, lw.outputs["Facing"])
    de_frente.node.inputs[0].default_value = 1.0
    centro = op("MULTIPLY", op("ADD", op("MULTIPLY", de_frente, v=0.6), v=0.4), base)
    fuerza = op("MULTIPLY", op("MULTIPLY", centro, var), v=2.2 if noche else 0.3)
    b.inputs["Emission Color"].default_value = (c.x, c.y, c.z, 1)
    nt.links.new(fuerza, b.inputs["Emission Strength"])
    return m



def mat_agua():
    """Agua quieta (lago, canal, pozas): oscura y verdosa en lo hondo, reflejo del cielo, algo de onda."""
    m = bpy.data.materials.new("Agua")
    _nodos(m)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.015, 0.045, 0.05, 1)
    b.inputs["Roughness"].default_value = 0.03
    b.inputs["IOR"].default_value = 1.33
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 0.35
    tx.inputs["Detail"].default_value = 6.0
    bu = nt.nodes.new("ShaderNodeBump")
    bu.inputs["Strength"].default_value = 0.08
    nt.links.new(tx.outputs["Fac"], bu.inputs["Height"])
    nt.links.new(bu.outputs["Normal"], b.inputs["Normal"])
    return m


def mat_rio():
    """Rio de montaña: agua verdosa oscura con hebras de espuma a lo largo de la corriente (UV v)."""
    m = mat_agua()
    m.name = "Rio"
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "UVMap"
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uvn.outputs["UV"], sep.inputs["Vector"])
    comb = nt.nodes.new("ShaderNodeCombineXYZ")
    mu = nt.nodes.new("ShaderNodeMath")
    mu.operation = "MULTIPLY"
    mu.inputs[1].default_value = 9.0
    nt.links.new(sep.outputs["X"], mu.inputs[0])
    nt.links.new(mu.outputs[0], comb.inputs["X"])
    mv = nt.nodes.new("ShaderNodeMath")
    mv.operation = "MULTIPLY"
    mv.inputs[1].default_value = 1.5
    nt.links.new(sep.outputs["Y"], mv.inputs[0])
    nt.links.new(mv.outputs[0], comb.inputs["Y"])
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 3.0
    tx.inputs["Detail"].default_value = 6.0
    nt.links.new(comb.outputs["Vector"], tx.inputs["Vector"])
    rp = nt.nodes.new("ShaderNodeValToRGB")
    rp.color_ramp.elements[0].position = 0.62
    rp.color_ramp.elements[0].color = (0.015, 0.045, 0.05, 1)
    rp.color_ramp.elements[1].position = 0.8
    rp.color_ramp.elements[1].color = (0.55, 0.62, 0.62, 1)
    nt.links.new(tx.outputs["Fac"], rp.inputs["Fac"])
    nt.links.new(rp.outputs["Color"], b.inputs["Base Color"])
    return m


def mat_hojas():
    """Las hojas: la mascara del juego (hojas_estilizadas.png, en rojo) como transparencia, el color
    del racimo (atributo "Col") y algo de luz que pasa a traves (las copas a contraluz)."""
    m = bpy.data.materials.new("Hojas")
    _nodos(m)
    for k, v in (("surface_render_method", "DITHERED"), ("use_backface_culling", False)):
        try:
            setattr(m, k, v)
        except Exception:
            pass
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tx = nt.nodes.new("ShaderNodeTexImage")
    tx.image = bpy.data.images.load(HOJAS_TEX, check_existing=True)
    tx.image.colorspace_settings.name = "Non-Color"
    sep = nt.nodes.new("ShaderNodeSeparateColor")
    nt.links.new(tx.outputs["Color"], sep.inputs["Color"])
    nt.links.new(sep.outputs["Red"], b.inputs["Alpha"])
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    nt.links.new(vc.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.6
    for k, v in (("Subsurface Weight", 0.25), ("Subsurface Radius", (0.2, 0.4, 0.1))):
        try:
            b.inputs[k].default_value = v
        except Exception:
            pass
    nt.links.new(vc.outputs["Color"], b.inputs["Emission Color"])
    b.inputs["Emission Strength"].default_value = 0.06
    return m


def mat_cortina():
    """La cortina del salto: hebras blancas a lo largo (ruido estirado por la UV), transparente entre
    hebras y en los bordes, algo de luz propia en la espuma."""
    m = bpy.data.materials.new("Cortina")
    _nodos(m)
    for k, v in (("surface_render_method", "DITHERED"), ("use_backface_culling", False)):
        try:
            setattr(m, k, v)
        except Exception:
            pass
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.80, 0.86, 0.88, 1)
    b.inputs["Roughness"].default_value = 0.35
    b.inputs["Emission Color"].default_value = (0.70, 0.78, 0.82, 1)
    b.inputs["Emission Strength"].default_value = 0.12
    uvn = nt.nodes.new("ShaderNodeUVMap")
    uvn.uv_map = "UVMap"
    sep = nt.nodes.new("ShaderNodeSeparateXYZ")
    nt.links.new(uvn.outputs["UV"], sep.inputs["Vector"])
    comb = nt.nodes.new("ShaderNodeCombineXYZ")

    def op(o, a=None, b_=None, v=None, v0=None):
        n = nt.nodes.new("ShaderNodeMath")
        n.operation = o
        if a is not None:
            nt.links.new(a, n.inputs[0])
        if v0 is not None:
            n.inputs[0].default_value = v0
        if b_ is not None:
            nt.links.new(b_, n.inputs[1])
        if v is not None:
            n.inputs[1].default_value = v
        return n.outputs[0]
    nt.links.new(op("MULTIPLY", sep.outputs["X"], v=22.0), comb.inputs["X"])
    nt.links.new(op("MULTIPLY", sep.outputs["Y"], v=1.2), comb.inputs["Y"])
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 2.5
    tx.inputs["Detail"].default_value = 8.0
    tx.inputs["Roughness"].default_value = 0.62
    nt.links.new(comb.outputs["Vector"], tx.inputs["Vector"])
    rp = nt.nodes.new("ShaderNodeValToRGB")
    rp.color_ramp.elements[0].position = 0.38
    rp.color_ramp.elements[1].position = 0.62
    nt.links.new(tx.outputs["Fac"], rp.inputs["Fac"])
    # Bordes: |u - 0.5| -> se desvanece en el 15 % de cada lado.
    borde = op("ABSOLUTE", op("SUBTRACT", sep.outputs["X"], v=0.5))
    fade = op("SUBTRACT", None, op("MULTIPLY", op("MAXIMUM", op("SUBTRACT", borde, v=0.35), v=0.0), v=6.6), v0=1.0)
    # Mechones: un ruido ancho a lo largo que abre huecos entre chorros.
    comb2 = nt.nodes.new("ShaderNodeCombineXYZ")
    nt.links.new(op("MULTIPLY", sep.outputs["X"], v=4.0), comb2.inputs["X"])
    nt.links.new(op("MULTIPLY", sep.outputs["Y"], v=0.25), comb2.inputs["Y"])
    tx2 = nt.nodes.new("ShaderNodeTexNoise")
    tx2.inputs["Scale"].default_value = 1.6
    nt.links.new(comb2.outputs["Vector"], tx2.inputs["Vector"])
    mech = op("MINIMUM", op("MULTIPLY", op("MAXIMUM", op("SUBTRACT", tx2.outputs["Fac"], v=0.3), v=0.0), v=3.0), v=1.0)
    alfa = op("MULTIPLY", op("MULTIPLY", op("ADD", op("MULTIPLY", rp.outputs["Color"], v=0.8), v=0.2), fade), mech)
    # En el labio el agua aun es lisa: verdosa y mas transparente; al caer se rompe en espuma blanca.
    ca = nt.nodes.new("ShaderNodeAttribute")
    ca.attribute_name = "caida"
    lisa = op("SUBTRACT", None, op("MINIMUM", op("MULTIPLY", ca.outputs["Fac"], v=5.0), v=1.0), v0=1.0)
    mezcla = nt.nodes.new("ShaderNodeMix")
    mezcla.data_type = "RGBA"
    mezcla.inputs["A"].default_value = (0.82, 0.88, 0.90, 1)
    mezcla.inputs["B"].default_value = (0.10, 0.22, 0.22, 1)
    nt.links.new(lisa, mezcla.inputs["Factor"])
    nt.links.new(mezcla.outputs["Result"], b.inputs["Base Color"])
    alfa = op("MULTIPLY", alfa, op("SUBTRACT", None, op("MULTIPLY", lisa, v=0.45), v0=1.0))
    nt.links.new(alfa, b.inputs["Alpha"])
    return m


def bruma_poza(cx, cy, r, z, alto):
    """Rocio al pie del salto: un volumen blanco y tenue."""
    me = bpy.data.meshes.new("Rocio")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=24, v_segments=12, radius=1.0)
    bm.to_mesh(me)
    bm.free()
    ob = objeto("Rocio", me)
    # Esfera unidad con la posicion y el tamaño en el objeto: las coordenadas de objeto del degradado
    # van de -1 a 1 (con el tamaño metido en la malla, el degradado era nulo salvo en el origen).
    ob.location = (cx, cy, z + alto * 0.35)
    ob.scale = (r * 1.3, r * 1.1, alto)
    m = bpy.data.materials.new("Rocio")
    _nodos(m)
    nt = m.node_tree
    for n in list(nt.nodes):
        if n.type != "OUTPUT_MATERIAL":
            nt.nodes.remove(n)
    out = [n for n in nt.nodes if n.type == "OUTPUT_MATERIAL"][0]
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (0.92, 0.95, 0.97, 1)
    # Mas denso abajo y en el centro (gradiente esferico por un ruido).
    tc = nt.nodes.new("ShaderNodeTexCoord")
    gr = nt.nodes.new("ShaderNodeTexGradient")
    gr.gradient_type = "SPHERICAL"
    nt.links.new(tc.outputs["Object"], gr.inputs["Vector"])
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 2.2
    tx.inputs["Detail"].default_value = 6.0
    tx.inputs["Distortion"].default_value = 0.8
    nt.links.new(tc.outputs["Object"], tx.inputs["Vector"])
    mu = nt.nodes.new("ShaderNodeMath")
    mu.operation = "MULTIPLY"
    nt.links.new(gr.outputs["Fac"], mu.inputs[0])
    nt.links.new(tx.outputs["Fac"], mu.inputs[1])
    mu2 = nt.nodes.new("ShaderNodeMath")
    mu2.operation = "MULTIPLY"
    mu2.inputs[1].default_value = 0.16
    nt.links.new(mu.outputs[0], mu2.inputs[0])
    nt.links.new(mu2.outputs[0], vol.inputs["Density"])
    nt.links.new(vol.outputs["Volume"], out.inputs["Volume"])
    me.materials.append(m)
    return ob


def mat_suelo(tipo):
    m = bpy.data.materials.new("Suelo")
    _nodos(m)
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    tx = nt.nodes.new("ShaderNodeTexNoise")
    tx.inputs["Scale"].default_value = 0.006
    tx.inputs["Detail"].default_value = 8.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    if tipo == "arena":
        ramp.color_ramp.elements[0].color = (0.50, 0.26, 0.13, 1)
        ramp.color_ramp.elements[1].color = (0.66, 0.40, 0.22, 1)
    elif tipo == "pradera":
        ramp.color_ramp.elements[0].color = (0.05, 0.09, 0.025, 1)
        ramp.color_ramp.elements[1].color = (0.15, 0.21, 0.06, 1)
        el = ramp.color_ramp.elements.new(0.6)
        el.color = (0.11, 0.13, 0.05, 1)
        tx.inputs["Scale"].default_value = 0.02
    elif tipo == "ceniza":
        ramp.color_ramp.elements[0].color = (0.14, 0.115, 0.095, 1)
        ramp.color_ramp.elements[1].color = (0.25, 0.20, 0.16, 1)
        tx.inputs["Scale"].default_value = 0.01
    elif tipo == "nieve":
        ramp.color_ramp.elements[0].color = (0.60, 0.66, 0.76, 1)
        ramp.color_ramp.elements[1].color = (0.84, 0.88, 0.94, 1)
        tx.inputs["Scale"].default_value = 0.012
    else:
        ramp.color_ramp.elements[0].color = (0.035, 0.04, 0.05, 1)
        ramp.color_ramp.elements[1].color = (0.17, 0.12, 0.20, 1)
        el = ramp.color_ramp.elements.new(0.55)
        el.color = (0.06, 0.10, 0.11, 1)
        tx.inputs["Scale"].default_value = 0.03
        tx.inputs["Distortion"].default_value = 1.5
    nt.links.new(tx.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], b.inputs["Base Color"])
    b.inputs["Roughness"].default_value = 0.95
    # Ondas de arena: rayas finas torcidas por ruido (y algo de grano).
    t2 = nt.nodes.new("ShaderNodeTexWave")
    t2.inputs["Scale"].default_value = 260.0
    t2.inputs["Distortion"].default_value = 6.0
    t2.inputs["Detail"].default_value = 3.0
    bu = nt.nodes.new("ShaderNodeBump")
    bu.inputs["Strength"].default_value = 0.25 if tipo == "arena" else (0.03 if tipo == "pradera" else 0.08)
    nt.links.new(t2.outputs["Fac"], bu.inputs["Height"])
    nt.links.new(bu.outputs["Normal"], b.inputs["Normal"])
    return m


def grietas_suelo(m, color, fuerza):
    """Grietas finas en el suelo que brillan con el color de los cristales (de noche, mucho)."""
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    vo = nt.nodes.new("ShaderNodeTexVoronoi")
    vo.feature = "DISTANCE_TO_EDGE"
    vo.inputs["Scale"].default_value = 0.08
    tc = nt.nodes.new("ShaderNodeTexCoord")
    nt.links.new(tc.outputs["Object"], vo.inputs["Vector"])
    r = nt.nodes.new("ShaderNodeValToRGB")
    r.color_ramp.elements[0].position = 0.0
    r.color_ramp.elements[0].color = (1, 1, 1, 1)
    r.color_ramp.elements[1].position = 0.04
    r.color_ramp.elements[1].color = (0, 0, 0, 1)
    nt.links.new(vo.outputs["Distance"], r.inputs["Fac"])
    b.inputs["Emission Color"].default_value = (color[0], color[1], color[2], 1)
    mu = nt.nodes.new("ShaderNodeMath")
    mu.operation = "MULTIPLY"
    mu.inputs[1].default_value = fuerza
    nt.links.new(r.outputs["Color"], mu.inputs[0])
    nt.links.new(mu.outputs[0], b.inputs["Emission Strength"])


def suelo(tipo, medio=4000.0, n=220, rnd=None, llano=250.0):
    rnd = rnd or random.Random(1)
    me = bpy.data.meshes.new("Suelo")
    bm = bmesh.new()
    bmesh.ops.create_grid(bm, x_segments=n, y_segments=n, size=medio)
    off = Vector((rnd.uniform(-99, 99), rnd.uniform(-99, 99), 0))
    for v in bm.verts:
        p = v.co + off
        d = Vector((v.co.x, v.co.y)).length
        # Dunas suaves lejos; llano cerca del centro (alli va la maravilla).
        v.co.z = (fbm(p / 900.0, 3) * 45.0 + fbm(p / 160.0, 3) * 6.0) * smooth(llano, llano + 1150.0, d) - 0.5
    bm.to_mesh(me)
    bm.free()
    ob = objeto("Suelo", me)
    suaviza_sombreado(me)
    me.materials.append(mat_suelo(tipo))
    return ob


# ------------------------------------------------------------ escena, luz y camaras

EXPOSICION = [-0.6]
# Trazado de rayos y muestras de EEVEE: el arbol los baja (miles de hojas semitransparentes: con
# trazado y 64 muestras, las vistas de cerca tardaban de 7 a 18 minutos).
TRAZADO = [True]
MUESTRAS = [64]
VOL_FIN = [6000.0]      # hasta donde dibuja EEVEE los volumenes (el humo del volcan, a varios km)


def luz(noche, sol_alto=24.0, sol_rumbo=210.0):
    sc = bpy.context.scene
    sc.view_settings.exposure = EXPOSICION[0]
    sc.render.engine = "BLENDER_EEVEE"
    ee = sc.eevee
    # Los volumenes (el rocio de la cascada) se dibujan solo hasta volumetric_end: 100 m por defecto.
    for k, v in (("use_raytracing", TRAZADO[0]), ("taa_render_samples", MUESTRAS[0]), ("use_shadows", True), ("use_fast_gi", True),
                 ("volumetric_start", 1.0), ("volumetric_end", VOL_FIN[0]), ("volumetric_tile_size", "4"),
                 ("volumetric_samples", 96)):
        if hasattr(ee, k):
            setattr(ee, k, v)
    try:
        sc.view_settings.view_transform = "AgX"
        sc.view_settings.look = "AgX - Medium High Contrast" if not noche else "None"
    except Exception as e:
        print("[MARAVILLA] look:", e)
    w = bpy.data.worlds.new("Mundo")
    _nodos(w)
    sc.world = w
    nt = w.node_tree
    bg = nt.nodes["Background"]
    sol = bpy.data.lights.new("Sol", "SUN")
    sol.angle = math.radians(0.6)
    ob = bpy.data.objects.new("Sol", sol)
    sc.collection.objects.link(ob)
    alt, rum = math.radians(sol_alto), math.radians(sol_rumbo)
    d = Vector((math.cos(alt) * math.cos(rum), math.cos(alt) * math.sin(rum), math.sin(alt)))
    ob.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
    if noche:
        sol.energy = 0.25
        sol.color = (0.55, 0.65, 1.0)
        bg.inputs["Color"].default_value = (0.004, 0.006, 0.014, 1)
        bg.inputs["Strength"].default_value = 1.0
    else:
        sol.energy = 3.6
        sol.color = (1.0, 0.93, 0.82)
        sky = nt.nodes.new("ShaderNodeTexSky")
        sky.sky_type = "MULTIPLE_SCATTERING" if "MULTIPLE_SCATTERING" in [e.identifier for e in sky.bl_rna.properties["sky_type"].enum_items] else "PREETHAM"
        try:
            sky.sun_direction = d
        except Exception:
            pass
        for k, v in (("sun_elevation", alt), ("sun_rotation", rum), ("sun_disc", False)):
            if hasattr(sky, k):
                setattr(sky, k, v)
        nt.links.new(sky.outputs["Color"], bg.inputs["Color"])
        bg.inputs["Strength"].default_value = 0.16
    # (Sin niebla en el mundo: en EEVEE el volumen del mundo es infinito y lo apagaba todo.)


def nave(pos, rumbo):
    if not os.path.exists(NAVE):
        return None
    antes = set(bpy.data.objects)
    bpy.ops.import_scene.gltf(filepath=NAVE)
    nuevos = [o for o in bpy.data.objects if o not in antes]
    raiz = bpy.data.objects.new("Nave", None)
    bpy.context.scene.collection.objects.link(raiz)
    for o in nuevos:
        if o.parent is None:
            o.parent = raiz
    raiz.location = pos
    raiz.rotation_euler = (0, 0, rumbo)
    return raiz


def camara(nombre, pos, mira, lente=35.0):
    cd = bpy.data.cameras.new(nombre)
    cd.lens = lente
    cd.clip_start = 0.5
    cd.clip_end = 60000.0
    ob = bpy.data.objects.new(nombre, cd)
    bpy.context.scene.collection.objects.link(ob)
    ob.location = pos
    ob.rotation_euler = (mira - pos).to_track_quat("-Z", "Y").to_euler()
    return ob


def render(cam, ruta, res):
    sc = bpy.context.scene
    sc.camera = cam
    sc.render.resolution_x, sc.render.resolution_y = res
    sc.render.resolution_percentage = 100
    sc.render.image_settings.file_format = "PNG"
    sc.render.filepath = ruta
    bpy.ops.render.render(write_still=True)


# ------------------------------------------------------------ principal

def vista_suelo(info, base, res):
    """A ras de suelo, de frente (lado -Y, por donde se ve el hueco) y con la nave a un lado."""
    c = info["centro"]
    A, H = info["ancho"], info["alto"]
    pc = Vector((A * 0.18, -max(A, H) * 0.62, 1.8))
    mira = Vector((c.x, c.y, H * 0.5))
    if info.get("cam_suelo"):
        pc, mira = info["cam_suelo"][0].copy(), info["cam_suelo"][1]
    pc.z += max((info.get("h") or info.get("hf") or (lambda x, y: 0.0))(pc.x, pc.y), -0.5)
    render(camara("Suelo", pc, mira, 22), base + "_3_suelo.png", res)


def gira(o, info, base):
    """Vuelta completa alrededor (fotogramas para el video)."""
    c = info["centro"]
    A, H = info["ancho"], info["alto"]
    n = o["giro"]
    r = max(A, H) * info.get("giro", 1.7)
    cam = camara("Giro", Vector((r, 0, H * 0.4)), c, 35)
    zc = info.get("cam_z", H * 0.35)
    os.makedirs(base + "_giro", exist_ok=True)
    for k in range(n):
        a = math.tau * k / n
        p = Vector((math.cos(a) * r, math.sin(a) * r, zc + math.sin(a * 2) * H * 0.08))
        if "h" in info:
            # Sobre un paisaje: la camara va por encima del relieve (detras esta la meseta).
            p = Vector((c.x + math.cos(a) * r * 1.4, c.y + math.sin(a) * r * 1.4, 0.0))
            p.z = max(info["h"](p.x, p.y) + H * 0.6, H * 0.9)
        cam.location = p
        cam.rotation_euler = (c - p).to_track_quat("-Z", "Y").to_euler()
        render(cam, os.path.join(base + "_giro", "f%04d.png" % k), (960, 540))


def main():
    o = args()
    EXPOSICION[0] = o["exposicion"]
    os.makedirs(o["salida"], exist_ok=True)
    limpia()
    tipo, sem = o["tipo"], o["semilla"]
    noche = False
    if tipo == "arco":
        obs, info = arco(sem)
        mr = mat_roca()
        for ob in obs:
            ob.data.materials.clear()
            ob.data.materials.append(mr)
            # La resta booleana deja caras con el indice del material del cortador.
            ob.data.polygons.foreach_set("material_index", [0] * len(ob.data.polygons))
    elif tipo == "cristales":
        obs, info = cristales(sem)
        obs[0].data.materials.append(mat_cristal(info["color"], False))
        mr = mat_roca()
        for ob in obs[1:]:
            ob.data.materials.append(mr)
    elif tipo == "cascada":
        obs, info = cascada(sem)
        mr = mat_roca()
        for ob in obs:
            ob.data.materials.clear()
            ob.data.materials.append(mr)
        ma, mc, mrio = mat_agua(), mat_cortina(), mat_rio()
        for ag in info["aguas"]:
            ag.data.materials.append(mc if ag.name.startswith("Cortina") else (mrio if ag.name.startswith("Rio") else ma))
        for (x, y, z, r, alto) in info["nieblas"]:
            bruma_poza(x, y, r, z, alto)
    elif tipo == "arbol":
        TRAZADO[0] = False
        MUESTRAS[0] = 24
        obs, info = arbol(sem)
        mr = mat_roca()
        for ob in obs[:2]:
            ob.data.materials.append(mr)
        obs[2].data.materials.append(mat_hojas())
    elif tipo == "volcan":
        VOL_FIN[0] = 16000.0
        obs, info = volcan(sem)
        obs[0].data.materials.append(mat_volcan(1.5))
        for o2 in obs[1:]:
            o2.data.materials.append(mat_lago_lava(3.0))
        rv = random.Random(sem + 3)
        for k, (cv, rv_, dv) in enumerate(info["humo"]):
            vapor("Humo%d" % k, cv, rv_, dv, rv, color=HUMO, escala=3.4)
        for k, (cv, rv_, dv) in enumerate(info["vapores"]):
            vapor("Vapor%d" % k, cv, rv_, dv, rv)
    elif tipo == "geiser":
        obs, info = geiser(sem)
        obs[0].data.materials.append(mat_geiser(info["hielo"]))
        mp = mat_poza()
        for ag in info["aguas"]:
            ag.data.materials.append(mp)
        info["rocas"].data.materials.append(mat_roca())
        rv = random.Random(sem + 3)
        for k, (cv, rv_, dv) in enumerate(info["vapores"]):
            vapor("Vapor%d" % k, cv, rv_, dv, rv)
    else:
        raise SystemExit("tipo desconocido: " + tipo)
    caras = sum(len(ob.data.polygons) for ob in obs)
    print("[MARAVILLA] %s semilla %d: %d caras, ancho %.0f m, alto %.0f m" % (tipo, sem, caras, info["ancho"], info["alto"]))
    if info["suelo"]:
        ll = info.get("llano", 250.0)
        suelo(info["suelo"], medio=max(4000.0, ll * 25.0), n=320 if ll > 500 else 220, rnd=random.Random(sem),
              llano=ll if ll < 500 else ll * 3.0)
    if tipo == "arbol":
        rb = random.Random(sem + 21)
        pts = []
        A2 = info["ancho"] * 0.5
        for _ in range(5000):
            a = rb.uniform(0, math.tau)
            d = A2 * 0.55 + (950.0 - A2 * 0.55) * (rb.random() ** 0.7)
            x, y = math.cos(a) * d, math.sin(a) * d
            if fbm(Vector((x * 0.004, y * 0.004, 7.0)), 3) < -0.05 and rb.random() > 0.15:
                continue
            Am, rt = info["ancho"], info["r_tronco"]
            if any(math.hypot(x - cx, y - cy) < 45.0 for cx, cy in ((Am * 0.18, -max(Am, info["alto"]) * 0.62), (rt * 3.2, -rt * 2.6))):
                continue
            pts.append((x, y, rb.uniform(9.0, 18.0) if rb.random() > 0.2 else rb.uniform(1.6, 3.2)))
        n = siembra(pts, rb, especies(("estil_fron_", "estil_pino_")), especies(("estil_arbusto_",)),
                    evita=("Tronco", "Ramas", "Hojas", "Nave"))
        print("[MARAVILLA] bosque:", len(n))
    if info.get("arboleda"):
        info["arboles"] = siembra(info["arboleda"], random.Random(sem + 11),
                                  especies(("estil_fron_", "estil_pino_")), especies(("estil_arbusto_",)))
        print("[MARAVILLA] arboles:", len(info["arboles"]))
    pie = info["pie"]
    hz = info.get("h", lambda x, y: 0.0)
    pn = Vector((info["ancho"] * 0.42, -max(info["ancho"], info["alto"]) * 0.38, 0.0)) if "h" not in info else info["pie"].copy()
    pn.z = hz(pn.x, pn.y) + 0.5
    if "nave" in info:
        pn = info["nave"]
    nave(pn, math.radians(35))
    if o["blend"]:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(o["salida"], "%s_%d.blend" % (tipo, sem)))
    c = info["centro"]
    A, H = info["ancho"], info["alto"]
    base = os.path.join(o["salida"], "%s_%d" % (tipo, sem))
    if o["solo"] == "suelo":
        luz(False)
        vista_suelo(info, base, o["res"])
    elif o["solo"] == "arriba":
        luz(False)
        render(camara("Arriba", Vector((c.x, c.y - 1.0, max(A, H) * (6.0 if "h" in info else 1.6))), Vector((c.x, c.y, 0)), 35), base + "_arriba.png", o["res"])
    elif o["solo"]:
        luz(False)
        media = max(A, H) * 1.5
        render(camara("Media", Vector((-media * 0.55, -media * 0.85, H * 0.35)), c, 35), base + "_prueba.png", o["res"])
    if o["vistas"]:
        if tipo == "cascada":
            luz(False, sol_alto=30.0, sol_rumbo=248.0)
        elif tipo == "volcan":
            luz(False, sol_alto=38.0, sol_rumbo=215.0)
        else:
            luz(False)
        lejos = max(A, H) * info.get("lejos", 4.2)
        if tipo == "cascada":
            # Desde la llanura y en alto, mirando valle arriba: el rio baja de las montañas y salta.
            render(camara("Lejos", Vector((lejos * 0.35, -lejos * 0.75, lejos * 0.28)), c + Vector((0, 500, 80)), 40),
                   base + "_1_lejos.png", o["res"])
        else:
            render(camara("Lejos", Vector((lejos * 0.8, -lejos * 0.6, lejos * 0.22)), c, 50), base + "_1_lejos.png", o["res"])
        media = max(A, H) * 1.5
        render(camara("Media", Vector((-media * 0.55, -media * 0.85, info.get("cam_z", H * 0.35))), c, 35), base + "_2_media.png", o["res"])
        # A ras de suelo junto a la nave: la escala.
        vista_suelo(info, base, o["res"])
        if o["giro"] > 0:
            gira(o, info, base)
        # Cuarta: la luz que mas le favorece (atardecer rasante; noche los cristales).
        for ob in list(bpy.data.objects):
            if ob.type == "LIGHT":
                bpy.data.objects.remove(ob, do_unlink=True)
        if tipo == "cristales":
            luz(True)
            for ob in obs[:1]:
                ob.data.materials.clear()
                ob.data.materials.append(mat_cristal(info["color"], True))
            # La luz de los cristales tiñe la roca y el suelo de alrededor.
            col = info["color"]
            for k in range(6):
                ang = math.tau * k / 6
                ld = bpy.data.lights.new("Brillo%d" % k, "POINT")
                ld.color = col
                ld.energy = 1.4e6 * (H / 120.0) ** 2
                ld.shadow_soft_size = H * 0.15
                lo = bpy.data.objects.new("Brillo%d" % k, ld)
                bpy.context.scene.collection.objects.link(lo)
                # Por fuera de los cristales y bajas: tiñen la roca y el suelo, no queman las caras.
                lo.location = Vector((math.cos(ang) * H * 0.75, math.sin(ang) * H * 0.75, H * 0.06))
            render(camara("Noche", Vector((media * 0.7, -media * 0.6, H * 0.25)), c, 32), base + "_4_noche.png", o["res"])
        elif tipo == "volcan":
            # De noche: la lava viva enciende el humo y el suelo de alrededor.
            luz(True)
            obs[0].data.materials.clear()
            obs[0].data.materials.append(mat_volcan(14.0))
            for o2 in obs[1:]:
                o2.data.materials.clear()
                o2.data.materials.append(mat_lago_lava(18.0))
            for k, (pl, alc) in enumerate(info["luces_lava"]):
                ld = bpy.data.lights.new("Lava%d" % k, "POINT")
                ld.color = (1.0, 0.42, 0.12)
                ld.energy = 2.5e6 * (alc / 200.0) ** 2
                ld.shadow_soft_size = alc * 0.2
                lo = bpy.data.objects.new("Lava%d" % k, ld)
                bpy.context.scene.collection.objects.link(lo)
                lo.location = pl
            # Mas alta: que se vea dentro del crater o de la caldera.
            render(camara("Noche", Vector((media * 0.6, -media * 0.5, info.get("cam_z", H * 0.35) * 2.2)), c, 32), base + "_4_noche.png", o["res"])
        elif tipo == "geiser":
            # En erupcion, con el sol bajo de lado (el vapor se enciende).
            luz(False, sol_alto=14.0, sol_rumbo=205.0)
            ee = bpy.context.scene.eevee
            for k, v in (("volumetric_tile_size", "2"), ("use_volumetric_shadows", True), ("volumetric_shadow_samples", 32)):
                if hasattr(ee, k):
                    setattr(ee, k, v)
            b = info["boca"]
            ch = info["chorro"]
            chorro(b, ch, random.Random(sem + 8))
            dist = ch * 2.1
            pc = Vector((b.x - dist * 0.45, b.y - dist * 0.89, 0.0))
            pc.z = info["hf"](pc.x, pc.y) + 14.0
            render(camara("Erupcion", pc, Vector((b.x, b.y, b.z + ch * 0.45)), 26), base + "_4_erupcion.png", o["res"])
        elif tipo == "arbol":
            # Junto al pie, mirando arriba hacia la copa (sol alto, luz entre las hojas).
            luz(False, sol_alto=55.0, sol_rumbo=200.0)
            rt = info["r_tronco"]
            pc = Vector((rt * 3.2, -rt * 2.6, 1.8))
            bpy.context.scene.eevee.taa_render_samples = 12
            render(camara("Copa", pc, Vector((0, 0, H * 0.62)), 16), base + "_4_copa.png", o["res"])
        elif tipo == "cascada":
            # Junto a la poza de abajo, mirando el salto hacia arriba (con el sol de media tarde).
            luz(False, sol_alto=18.0, sol_rumbo=230.0)
            cx, cy, rp, zf = info["pozas"][-1]
            sx, sy, sz, sw = info["saltos"][0]
            pc = Vector((cx + rp * 1.25, cy - rp * 1.7, 4.0))
            pc.z += info.get("h", lambda x, y: 0.0)(pc.x, pc.y)
            render(camara("Poza", pc, Vector((sx, sy, sz * 0.55)), 18), base + "_4_poza.png", o["res"])
        else:
            luz(False, sol_alto=6.0, sol_rumbo=165.0)
            render(camara("Tarde", Vector((media * 0.9, media * 0.55, H * 0.2)), c, 32), base + "_4_atardecer.png", o["res"])
    elif o["giro"] > 0:
        luz(False)
        gira(o, info, base)
    print("[MARAVILLA] hecho:", base)


if os.environ.get("MARAVILLAS_MODULO") != "1":
    main()
