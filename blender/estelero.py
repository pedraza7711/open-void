# ============================================================
#  ESTELERO — ave grande que vuela a la par de las naves
#
#  Generador reproducible:
#     E:/BLENDER/blender.exe -b --python blender/estelero.py -- [fotos]
#
#  Diseño propio: planeador de 4,6 m de envergadura que vive de las
#  corrientes. Se arrima a las naves que vuelan bajo para montarse en el
#  rebufo de su estela y ahorrar fuerzas (como los delfines en la proa de
#  un barco), y por eso tiene:
#    - alas largas y estrechas de albatros (planea horas sin batir),
#      con las primarias negras y separadas en la punta;
#    - pico largo de pescador, naranja con la punta oscura;
#    - antifaz oscuro que corta el reflejo del sol y del metal;
#    - dos cintas de pluma en la nuca y dos plumas de raqueta en la cola,
#      color óxido, que ondean en el viento: su propia "estela";
#    - patas recogidas hacia atrás bajo la cola, como las grullas.
#
#  +Y es el frente (en glTF/Godot queda mirando a -Z), Z arriba.
#  El ave está centrada en el origen (centro de masas), con las alas
#  extendidas en reposo.
# ============================================================

import bpy, bmesh, math, os, sys, json
import numpy as np
from mathutils import Vector

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOTOS = os.path.join(RAIZ, "_fotos_estelero")
TEXTURAS = os.path.join(RAIZ, "client", "assets", "fauna", "estelero")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from yermon_sdf import Campo
from yermon_pelo import _muestras
import estelero_rig


def limpiar():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coleccion in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras,
                      bpy.data.lights, bpy.data.images, bpy.data.curves):
        for d in list(coleccion):
            coleccion.remove(d)


def enlazar(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _suave(a, b, x):
    t = np.clip((np.asarray(x, np.float32) - a) / (b - a), 0, 1)
    return t * t * (3 - 2 * t)


def _n(v):
    v = np.asarray(v, np.float32)
    return v / max(float(np.linalg.norm(v)), 1e-8)


# ------------------------------------------------------------
#  COLORES (en lineal: en el render salen bastante más claros)
# ------------------------------------------------------------
CREMA = np.array((0.58, 0.44, 0.27), np.float32)     # panza, cuello y cabeza
LOMO = np.array((0.2, 0.13, 0.075), np.float32)      # dorso pardo grisáceo
ANTIFAZ = np.array((0.035, 0.03, 0.028), np.float32)
ALA_ARRIBA = np.array((0.27, 0.19, 0.11), np.float32)
ALA_ABAJO = np.array((0.55, 0.43, 0.28), np.float32)
PUNTA_ALA = np.array((0.035, 0.034, 0.038), np.float32)
OXIDO = np.array((0.42, 0.11, 0.03), np.float32)     # cintas y raquetas
PICO_BASE = np.array((0.55, 0.17, 0.03), np.float32)
PICO_PUNTA = np.array((0.05, 0.03, 0.02), np.float32)
PATA = np.array((0.16, 0.12, 0.10), np.float32)

OJO = np.array((0.066, 0.735, 0.185), np.float32)    # centro del ojo derecho (x>0)


# ------------------------------------------------------------
#  CUERPO: campo de distancias
# ------------------------------------------------------------

def anatomia(c):
    c.elipse((0, 0.0, 0.0), (0.17, 0.36, 0.17), k=0)                 # tronco
    c.elipse((0, 0.17, -0.03), (0.16, 0.2, 0.17), k=0.1)             # pecho y quilla
    c.elipse((0, 0.08, 0.06), (0.2, 0.2, 0.1), k=0.08)               # hombros (raíz de las alas)
    c.cono((0, -0.2, 0.0), (0, -0.45, 0.02), 0.14, 0.05, k=0.08)     # obispillo hacia la cola
    c.cono((0, 0.28, 0.04), (0, 0.62, 0.14), 0.1, 0.06, k=0.08)      # cuello
    c.elipse((0, 0.71, 0.165), (0.075, 0.11, 0.08), k=0.05)          # cráneo
    c.elipse((0, 0.77, 0.19), (0.05, 0.06, 0.05), k=0.03)            # frente alta
    c.elipse((0, 0.79, 0.14), (0.045, 0.06, 0.04), k=0.03)           # base del pico
    for s in (-1, 1):
        c.elipse((OJO[0] * s, OJO[1], OJO[2]), (0.028, 0.028, 0.028), k=0.01, resta=True)


def cuerpo_malla():
    c = Campo((-0.32, -0.62, -0.3), (0.32, 0.92, 0.36), 0.016)
    anatomia(c)
    ob = c.malla("estelero_cuerpo")
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    for _ in range(3):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(ob.data)
    bm.free()
    for p in ob.data.polygons:
        p.use_smooth = True
    print("cuerpo:", len(ob.data.polygons), "caras")
    return ob


def color_plumaje(P, N):
    """Color por zona: dorso pardo, panza y cuello crema, antifaz negro
    del pico a la nuca pasando por el ojo."""
    P = np.atleast_2d(P); N = np.atleast_2d(N)
    abajo = _suave(0.15, -0.35, N[:, 2])
    cuello = _suave(0.3, 0.5, P[:, 1])
    claro = np.clip(abajo + cuello, 0, 1)
    col = LOMO[None] * (1 - claro[:, None]) + CREMA[None] * claro[:, None]
    # antifaz: banda alrededor de la línea pico -> ojo -> nuca
    a = np.array((0.045, 0.81, 0.165), np.float32); b = np.array((0.07, 0.6, 0.2), np.float32)
    q = np.column_stack([np.abs(P[:, 0]), P[:, 1], P[:, 2]])
    t = np.clip(((q - a) @ (b - a)) / float((b - a) @ (b - a)), 0, 1)
    d = np.linalg.norm(q - (a + t[:, None] * (b - a)), axis=1)
    mascara = _suave(0.03, 0.018, d) * _suave(0.02, 0.04, np.abs(P[:, 0]))
    col = col * (1 - mascara[:, None]) + ANTIFAZ[None] * mascara[:, None]
    return col


def piel_colores(ob):
    me = ob.data
    P = np.array([v.co for v in me.vertices], np.float32)
    N = np.array([v.normal for v in me.vertices], np.float32)
    C = color_plumaje(P, N) * 0.7     # bajo las plumas, algo más oscuro
    col = me.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
    col.data.foreach_set("color", np.column_stack([C, np.ones(len(C))]).astype(np.float32).ravel())


# ------------------------------------------------------------
#  TIRAS: constructor de plumas en tarjeta (cuerpo, alas, cola, cintas)
# ------------------------------------------------------------

COLUMNAS = 4      # atlas: 0 contorno, 1 remera, 2 cinta de raqueta, 3 plumón


class Tiras:
    def __init__(self):
        self.V, self.N, self.UV, self.C, self.F = [], [], [], [], []
        self.reg = []      # (primer vértice, nº de vértices, etiqueta) por pluma: lo usa el rig

    def pluma(self, camino, anchos, normal, columna, colores, tag=None):
        """camino: puntos de la raíz a la punta; normal: una o una por punto;
        colores: uno o uno por punto. v=1 en la raíz y 0 en la punta."""
        n = len(camino)
        normales = normal if np.ndim(normal) == 2 else [normal] * n
        colores = colores if np.ndim(colores) == 2 else [colores] * n
        u0 = columna / COLUMNAS + 0.004
        u1 = (columna + 1) / COLUMNAS - 0.004
        base = len(self.V)
        self.reg.append([base, 2 * n, tag or {"t": "?"}])
        for k in range(n):
            tg = _n(camino[min(k + 1, n - 1)] - camino[max(k - 1, 0)])
            lado = np.cross(tg, normales[k])
            if np.linalg.norm(lado) < 1e-5:
                lado = np.cross(tg, np.array((0, 0, 1), np.float32))
            lado = _n(lado) * anchos[k] * 0.5
            self.V += [camino[k] - lado, camino[k] + lado]
            self.N += [normales[k], normales[k]]
            v = 1 - k / (n - 1)
            self.UV += [(u0, v), (u1, v)]
            self.C += [colores[k], colores[k]]
            if k > 0:
                self.F.append((base + 2 * k - 2, base + 2 * k - 1, base + 2 * k + 1, base + 2 * k))

    def espejo(self):
        """Duplica todo con x -> -x (el ala y la cola se hacen de un lado)."""
        m = len(self.V)
        self.V += [np.array((-v[0], v[1], v[2]), np.float32) for v in self.V[:m]]
        self.N += [np.array((-v[0], v[1], v[2]), np.float32) for v in self.N[:m]]
        self.UV += self.UV[:m]
        self.C += self.C[:m]
        self.F += [tuple(i + m for i in reversed(f)) for f in self.F]
        self.reg += [[b + m, c, dict(tag, lado="L")] for b, c, tag in self.reg]

    def objeto(self, nombre):
        me = bpy.data.meshes.new(nombre)
        me.from_pydata([tuple(map(float, v)) for v in self.V], [], self.F)
        uv = me.uv_layers.new(name="UVMap")
        lazos = np.zeros(len(me.loops), np.int64)
        me.loops.foreach_get("vertex_index", lazos)
        UV = np.array(self.UV, np.float32)
        uv.data.foreach_set("uv", UV[lazos].ravel())
        for p in me.polygons:
            p.use_smooth = True
        me.normals_split_custom_set_from_vertices([tuple(map(float, _n(v))) for v in self.N])
        col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
        C = np.array(self.C, np.float32)
        col.data.foreach_set("color", np.column_stack([C, np.ones(len(C))]).astype(np.float32).ravel())
        ob = enlazar(bpy.data.objects.new(nombre, me))
        ob["plumas"] = json.dumps(self.reg)
        return ob


def plumas_cuerpo(cuerpo, n=2600, semilla=5, nombre="estelero_plumas", ensancha=1.0):
    """Plumas de contorno tendidas hacia atrás sobre la piel, como tejas.
    ensancha: con menos plumas (versiones lejanas), cada una más larga y ancha para tapar igual."""
    rng = np.random.default_rng(semilla)
    P, N, _ = _muestras(cuerpo, n * 6, rng)
    y = P[:, 1]
    L = np.where(y > 0.6, 0.035, np.where(y > 0.3, 0.06, 0.1)).astype(np.float32)
    L = np.where(y < -0.25, 0.12, L)
    ojo = np.minimum(np.linalg.norm(P - OJO, axis=1),
                     np.linalg.norm(P - OJO * np.array((-1, 1, 1), np.float32), axis=1))
    vale = (y < 0.845) & (ojo > 0.036)
    peso = np.where(vale, (0.035 / L) ** 2, 0)
    idx = np.flatnonzero(rng.random(len(P)) < peso / peso.max())[:n]
    P, N, L = P[idx], N[idx], L[idx] * ensancha
    COL = color_plumaje(P, N)
    t = Tiras()
    atras = np.array((0, -1, 0.05), np.float32)
    for i in range(len(P)):
        p, nr, l = P[i], N[i], float(L[i]) * rng.uniform(0.85, 1.15)
        g = atras - nr * float(atras @ nr)
        if np.linalg.norm(g) < 0.2:          # piel que mira atrás (obispillo)
            g = np.array((0, 0, -1), np.float32) - nr * float(-nr[2])
        g = _n(_n(g) + rng.normal(0, 0.1, 3).astype(np.float32))
        d = _n(g + nr * 0.12)                 # se levanta un pelín de la piel
        raiz = p - nr * 0.006
        camino = [raiz, raiz + d * l * 0.5 + nr * 0.004, raiz + d * l + nr * 0.002]
        tono = COL[i] * rng.uniform(0.85, 1.12)
        t.pluma(camino, [0.7 * l, 0.85 * l, 0.75 * l], nr, 0, tono, {"t": "cuerpo"})
    print("plumas del cuerpo:", len(P))
    return t.objeto(nombre)


# ------------------------------------------------------------
#  ALAS: perfil alar continuo + remeras sueltas en tarjeta
# ------------------------------------------------------------

# borde de ataque del ala derecha: hombro, codo, muñeca, punta
BORDE = [np.array(p, np.float32) for p in
         ((0.12, 0.1, 0.05), (0.62, 0.02, 0.08), (1.18, 0.09, 0.11), (1.85, -0.1, 0.14))]


def _catmull(pts, n):
    out = []
    for i in range(n + 1):
        tt = i / n * (len(pts) - 1)
        k = min(int(tt), len(pts) - 2)
        u = tt - k
        p0 = pts[max(k - 1, 0)]; p1 = pts[k]; p2 = pts[k + 1]; p3 = pts[min(k + 2, len(pts) - 1)]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u +
                          (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u))
    return out


def borde_ataque(n=48):
    """Puntos del borde, su fracción de arco s y el marco (envergadura, cuerda, arriba)."""
    pts = _catmull(BORDE, n)
    largo = np.cumsum([0] + [float(np.linalg.norm(pts[i + 1] - pts[i])) for i in range(n)])
    s = largo / largo[-1]
    marcos = []
    for i in range(n + 1):
        tg = _n(pts[min(i + 1, n)] - pts[max(i - 1, 0)])
        cu = _n(np.cross(tg, (0, 0, 1)))       # hacia atrás
        ar = _n(np.cross(cu, tg))
        marcos.append((tg, cu, ar))
    # la muñeca es el tercer punto de control: s del punto más cercano
    s_muneca = float(s[int(np.argmin([np.linalg.norm(p - BORDE[2]) for p in pts]))])
    return pts, s, marcos, s_muneca


def cuerda(s, s_m):
    if s <= s_m:
        return 0.46 - 0.1 * s / s_m                      # brazo
    f = (s - s_m) / (1 - s_m)
    return 0.36 * (1 - f) ** 0.9 + 0.04                  # mano: lo demás son primarias


def perfil(t, grosor):
    """NACA de 4 cifras con curvatura: (z del extradós, z del intradós)."""
    yt = 5 * grosor * (0.2969 * math.sqrt(t) - 0.126 * t - 0.3516 * t ** 2 + 0.2843 * t ** 3 - 0.1015 * t ** 4)
    m, p = 0.06, 0.35
    yc = m / p ** 2 * (2 * p * t - t * t) if t < p else m / (1 - p) ** 2 * (1 - 2 * p + 2 * p * t - t * t)
    return yc + yt, yc - yt


def color_ala(s, arriba):
    punta = float(_suave(0.62, 0.8, s))
    base = ALA_ARRIBA if arriba else ALA_ABAJO
    return base * (1 - punta) + PUNTA_ALA * punta


def ala_perfil():
    pts, s, marcos, s_m = borde_ataque()
    T = [((1 - math.cos(math.pi * i / 12)) / 2) for i in range(13)]   # más puntos en el borde
    V, UV, C, F = [], [], [], []
    filas = []
    for i, (p, (tg, cu, ar)) in enumerate(zip(pts, marcos)):
        c = cuerda(float(s[i]), s_m)
        g = 0.1 - 0.04 * float(s[i])
        fila = []
        # vuelta cerrada: extradós del borde de salida al de ataque, intradós de vuelta
        for arriba, rango in ((True, T[::-1]), (False, T[1:-1])):
            for t in rango:
                zu, zl = perfil(t, g)
                z = zu if arriba else zl
                fila.append(len(V))
                V.append(p + cu * t * c + ar * z * c)
                UV.append((float(s[i]) * 2.0, t if arriba else 1.0 + t))
                C.append(color_ala(float(s[i]), arriba))
        filas.append(fila)
    m = len(filas[0])
    for i in range(len(filas) - 1):
        for j in range(m):
            a, b = filas[i][j], filas[i][(j + 1) % m]
            c2, d = filas[i + 1][(j + 1) % m], filas[i + 1][j]
            F.append((a, d, c2, b))
    # espejo para el ala izquierda
    n = len(V)
    V += [np.array((-v[0], v[1], v[2]), np.float32) for v in V[:n]]
    UV += UV[:n]; C += C[:n]
    F += [tuple(i + n for i in reversed(f)) for f in F]
    me = bpy.data.meshes.new("estelero_alas")
    me.from_pydata([tuple(map(float, v)) for v in V], [], F)
    me.validate()
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    uv = me.uv_layers.new(name="UVMap")
    lazos = np.zeros(len(me.loops), np.int64)
    me.loops.foreach_get("vertex_index", lazos)
    uv.data.foreach_set("uv", np.array(UV, np.float32)[lazos].ravel())
    col = me.color_attributes.new("Col", 'FLOAT_COLOR', 'POINT')
    Cn = np.array(C, np.float32)
    col.data.foreach_set("color", np.column_stack([Cn, np.ones(len(Cn))]).astype(np.float32).ravel())
    for p in me.polygons:
        p.use_smooth = True
    return enlazar(bpy.data.objects.new("estelero_alas", me))


def _curva_pluma(raiz, d, ar, largo, curva, n=4):
    """Pluma que se dobla hacia `ar` según avanza (las remeras se arquean)."""
    return [raiz + d * largo * (k / n) + ar * curva * largo * (k / n) ** 2 for k in range(n + 1)]


def remeras():
    pts, s, marcos, s_m = borde_ataque()
    t = Tiras()
    rng = np.random.default_rng(3)

    def en(sv):
        i = int(np.argmin(np.abs(s - sv)))
        return pts[i], marcos[i]

    # secundarias: del hombro a la muñeca; nacen dentro del perfil y asoman
    # por detrás haciendo el borde de salida aserrado
    for k in range(18):
        sv = 0.03 + (s_m - 0.04) * k / 17
        p, (tg, cu, ar) = en(sv)
        c = cuerda(sv, s_m)
        zu, zl = perfil(0.55, 0.1)
        raiz = p + cu * 0.5 * c + ar * (zu + zl) * 0.5 * c
        d = _n(cu + tg * 0.12)
        largo = 0.5 * c + 0.13
        col = [color_ala(sv, True) * (1 - 0.35 * f) for f in np.linspace(0, 1, 5)]
        t.pluma(_curva_pluma(raiz, d, ar, largo, -0.04), [0.09] * 4 + [0.075], ar, 1, col, {"t": "sec"})
    # primarias: abanico en la mano; las de fuera hacen la punta y se separan
    for k in range(10):
        f = k / 9
        sv = s_m + 0.03 + (0.9 - s_m - 0.03) * f
        p, (tg, cu, ar) = en(sv)
        c = cuerda(sv, s_m)
        raiz = p + cu * 0.3 * c + ar * 0.012
        ang = math.radians(28 + 54 * f)
        d = _n(tg * math.sin(ang) + cu * math.cos(ang))
        largo = 0.46 + 0.2 * math.sin(f * math.pi * 0.8) - 0.04 * f
        col = [color_ala(min(sv + 0.15 * g, 1.0), True) for g in np.linspace(0, 1, 5)]
        ancho = 0.11 - 0.02 * f
        t.pluma(_curva_pluma(raiz + ar * 0.004 * k, d, ar, largo, 0.08 + 0.05 * f),
                [ancho, ancho, ancho * 0.95, ancho * 0.8, ancho * 0.5], ar, 1, col, {"t": "prim", "f": f})
    # terciarias y escapulares: tapan la unión del ala con el lomo
    for k in range(7):
        x = 0.06 + 0.05 * k
        raiz = np.array((x, 0.12 - 0.02 * k, 0.13 - 0.008 * k), np.float32)
        d = _n(np.array((0.15, -1, -0.12), np.float32))
        col = LOMO * rng.uniform(0.9, 1.1)
        t.pluma(_curva_pluma(raiz, d, np.array((0, 0, 1), np.float32), 0.26 + 0.02 * k, -0.08),
                [0.1, 0.11, 0.1, 0.08, 0.05], np.array((0.05, 0, 1), np.float32), 0, col, {"t": "ter"})
    t.espejo()
    return t.objeto("estelero_remeras")


def cola_y_cintas():
    t = Tiras()
    arriba = np.array((0, 0, 1), np.float32)
    # abanico de la cola (6 por lado), las de fuera algo más bajas
    for k in range(6):
        ang = math.radians(4 + 7 * k)
        d = _n(np.array((math.sin(ang), -math.cos(ang), 0.02), np.float32))
        raiz = np.array((0.012 + 0.008 * k, -0.36, 0.01 - 0.003 * k), np.float32)
        largo = 0.34 - 0.012 * k
        col = [LOMO * (1 - 0.3 * g) for g in np.linspace(0, 1, 5)]
        t.pluma(_curva_pluma(raiz, d, arriba, largo, 0.03), [0.07, 0.08, 0.085, 0.08, 0.06], arriba, 1, col, {"t": "cola", "k": k})
    # raquetas: dos plumas largas en el centro, de punta ensanchada
    raiz = np.array((0.008, -0.38, 0.016), np.float32)
    d = _n(np.array((0.02, -1, 0.0), np.float32))
    camino = [raiz + d * 0.9 * (k / 7) + arriba * 0.03 * math.sin(k / 7 * math.pi) for k in range(8)]
    col = [CREMA * (1 - g) + OXIDO * g for g in _suave(0.4, 0.85, np.linspace(0, 1, 8))]
    t.pluma(camino, [0.03] * 5 + [0.06, 0.07, 0.05], arriba, 2, col, {"t": "raq"})
    # cintas de la nuca: de canto, para que se vean de lado
    lado = np.array((1, 0, 0), np.float32)
    raiz = np.array((0.018, 0.66, 0.235), np.float32)
    camino = [raiz + np.array((0.004 * k, -0.075 * k, 0.07 * math.sin(k / 6 * 1.4)), np.float32) for k in range(7)]
    col = [CREMA * (1 - g) + OXIDO * g for g in _suave(0.1, 0.7, np.linspace(0, 1, 7))]
    t.pluma(camino, [0.03, 0.035, 0.035, 0.032, 0.03, 0.04, 0.035], lado, 2, col, {"t": "cinta"})
    t.espejo()
    return t.objeto("estelero_cola")


# ------------------------------------------------------------
#  PICO, OJOS Y PATAS
# ------------------------------------------------------------

def _colorear(ob, capa, fn):
    me = ob.data
    P = np.array([v.co for v in me.vertices], np.float32)
    C = fn(P)
    col = me.color_attributes.new(capa, 'FLOAT_COLOR', 'POINT')
    col.data.foreach_set("color", np.column_stack([C, np.ones(len(C))]).astype(np.float32).ravel())
    for p in me.polygons:
        p.use_smooth = True


def color_pico(P):
    f = _suave(1.08, 1.26, P[:, 1])[:, None]
    return PICO_BASE[None] * (1 - f) + PICO_PUNTA[None] * f


# comisura: sigue el eje del pico y al final baja (la punta en gancho es toda de arriba)
COMISURA_Y = [0.77, 1.05, 1.2, 1.25]
COMISURA_Z = [0.138, 0.104, 0.064, 0.025]
BOCA = np.array((0.12, 0.03, 0.03), np.float32)


def pico():
    """Dos piezas: la mandíbula de abajo se abre sola (graznido, pesca)."""
    # Un solo pico (las cadenas dejaban bultos) cortado en dos por la comisura:
    # cada mitad cierra contra ese plano, así que juntas parecen una pieza y la
    # de abajo puede abrirse. Estrecho de lado, como los picos de verdad.
    def mitad(nombre, arriba):
        c = Campo((-0.06, 0.72, -0.02), (0.06, 1.33, 0.22), 0.004)
        x = c.P[:, 0].copy()
        c.P[:, 0] = x * 1.3
        c.cono((0, 0.77, 0.15), (0, 1.05, 0.112), 0.042, 0.021, k=0)
        c.cono((0, 1.05, 0.112), (0, 1.24, 0.06), 0.021, 0.006, k=0.008)
        c.cono((0, 1.24, 0.06), (0, 1.27, 0.042), 0.006, 0.0045, k=0.004)     # punta que cae en gancho
        c.P[:, 0] = x
        y, z = c.P[:, 1], c.P[:, 2]
        comisura = np.interp(y, COMISURA_Y, COMISURA_Z)
        corte = (comisura - z) if arriba else (z - comisura)
        c.d = np.maximum(c.d, corte.astype(np.float32))
        return c.malla(nombre)
    a = mitad("estelero_pico", True)
    b = mitad("estelero_mandibula", False)
    def color(P):
        # la cara plana del corte es el interior de la boca: se ve al abrirla
        dentro = np.abs(P[:, 2] - np.interp(P[:, 1], COMISURA_Y, COMISURA_Z)) < 0.0025
        C = color_pico(P)
        C[dentro] = BOCA
        return C
    for o in (a, b):
        _colorear(o, "Piel", color)
    return a, b


def patas():
    c = Campo((-0.14, -0.95, -0.22), (0.14, -0.15, 0.02), 0.006)
    for s in (-1, 1):
        x = 0.06 * s
        c.cadena([(x, -0.26, -0.1), (x * 1.08, -0.5, -0.11), (x, -0.72, -0.09)], [0.024, 0.012, 0.011], k=0.02)
        tobillo = np.array((x, -0.72, -0.09))
        for dx in (-0.025, 0.0, 0.025):
            m = tobillo + (dx * s * 0.6, -0.06, -0.012)
            pu = tobillo + (dx * s, -0.12, -0.03)
            c.cadena([tuple(tobillo), tuple(m), tuple(pu)], [0.009, 0.006, 0.003], k=0.01)
    ob = c.malla("estelero_patas")
    _colorear(ob, "Piel", lambda P: np.repeat(PATA[None], len(P), 0))
    return ob


def ojos(mat):
    obs = []
    for s in (-1, 1):
        me = bpy.data.meshes.new("estelero_ojo")
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.019)
        bmesh.ops.translate(bm, vec=(float(OJO[0]) * s, float(OJO[1]), float(OJO[2])), verts=bm.verts)
        bm.to_mesh(me); bm.free()
        for p in me.polygons:
            p.use_smooth = True
        me.materials.append(mat)
        obs.append(enlazar(bpy.data.objects.new("estelero_ojo_%s" % ("L" if s < 0 else "R"), me)))
    return obs


# ------------------------------------------------------------
#  TEXTURAS (gris; el color sale del color de vértice)
# ------------------------------------------------------------

def _guardar(ruta, img):
    alto, ancho = img.shape[:2]
    im = bpy.data.images.new(os.path.basename(ruta), ancho, alto, alpha=True)
    im.pixels.foreach_set(img.astype(np.float32).ravel())
    im.filepath_raw = ruta
    im.file_format = 'PNG'
    im.save()
    return im


def textura_plumas(ruta, ancho=1024, alto=1024):
    """Atlas de 4 columnas. Fila 0 del array = punta (v=0), como las tarjetas."""
    col = ancho // COLUMNAS
    img = np.zeros((alto, ancho, 4), np.float32)
    v = (np.arange(alto, dtype=np.float32) + 0.5)[:, None] / alto     # 0 punta, 1 raíz
    a = 1 - v                                                          # 0 raíz, 1 punta
    x = (np.arange(col, dtype=np.float32) + 0.5)[None, :] / col * 2 - 1  # -1..1 a lo ancho
    rng = np.random.default_rng(2)
    for c in range(COLUMNAS):
        if c == 0:     # contorno: redondeada, base estrecha y plumosa
            w = 0.95 * np.sqrt(np.clip(1 - ((a - 0.5) / 0.5) ** 2, 0, 1)) * (0.55 + 0.45 * a)
            dentro = np.abs(x) < w
            barbas = 0.88 + 0.12 * np.sin(a * 90 + np.abs(x) * 40)
            borde = _suave(0.0, 0.18, w - np.abs(x))
            alfa = dentro * borde * _suave(0.0, 0.12, a)
            gris = barbas * (0.75 + 0.25 * a) * (1 - 0.25 * (np.abs(x) < 0.04))
        elif c == 1:   # remera: vexilo externo estrecho, interno ancho, raquis claro
            fin = np.sqrt(np.clip(1 - ((a - 0.0) / 1.0) ** 6, 0, 1))
            w = np.where(x < 0, 0.38, 0.92) * fin
            alfa = (np.abs(x) < w) * _suave(0.0, 0.08, w - np.abs(x)) * _suave(0.0, 0.03, a)
            barbas = 0.85 + 0.15 * np.sin(a * 160 + np.abs(x) * 25)
            gris = barbas * (0.8 + 0.2 * np.abs(x)) * (1 - 0.2 * _suave(0.6, 1.0, np.abs(x) / np.maximum(w, 1e-3)))
            gris = np.where(np.abs(x) < 0.035, 1.25, gris)
        elif c == 2:   # cinta de raqueta: astil fino con pala al final
            pala = _suave(0.62, 0.78, a) * np.sqrt(np.clip(1 - ((a - 0.85) / 0.15) ** 2, 0, 1))
            w = 0.18 + 0.75 * pala
            alfa = (np.abs(x) < w) * _suave(0.0, 0.06, w - np.abs(x))
            gris = (0.85 + 0.15 * np.sin(a * 220 + np.abs(x) * 30)) * (1 - 0.3 * (np.abs(x) < 0.05))
        else:          # plumón: filamentos sueltos
            alfa = np.zeros((alto, col), np.float32); gris = np.ones((alto, col), np.float32) * 0.9
            for _ in range(60):
                x0 = rng.normal(0, 0.15)
                xs = x0 + (rng.random() - 0.5) * 1.4 * a[:, 0]
                xi = np.clip(((xs + 1) / 2 * col).astype(int), 0, col - 1)
                alfa[np.arange(alto), xi] = np.maximum(alfa[np.arange(alto), xi], 1 - a[:, 0] ** 3)
        img[:, c * col:(c + 1) * col, 0] = np.clip(gris, 0, 1.3) / 1.3 * 1.15
        img[:, c * col:(c + 1) * col, 1] = img[:, c * col:(c + 1) * col, 0]
        img[:, c * col:(c + 1) * col, 2] = img[:, c * col:(c + 1) * col, 0]
        img[:, c * col:(c + 1) * col, 3] = np.clip(alfa, 0, 1)
    img[..., :3] = np.clip(img[..., :3], 0, 1)
    return _guardar(ruta, img)


def textura_ala(ruta, n=1024):
    """Cobijas en filas de escamas (pequeñas en el borde de ataque, largas
    hacia atrás) con un barrado suave. u = envergadura (x2), v: 0-1 extradós,
    1-2 intradós (la imagen se repite: el intradós usa la misma)."""
    u = (np.arange(n, dtype=np.float32) + 0.5)[None, :] / n
    t = (np.arange(n, dtype=np.float32) + 0.5)[:, None] / n         # 0 borde de ataque, 1 salida
    gris = np.ones((n, n), np.float32) * 0.9
    filas = [(0.0, 0.18, 0.025), (0.18, 0.36, 0.035), (0.36, 0.56, 0.05), (0.56, 1.01, 0.07)]
    for i, (t0, t1, cw) in enumerate(filas):
        desfase = 0.5 * (i % 2)
        cu = np.mod(u / cw + desfase, 1.0) - 0.5
        filo = t1 - (t1 - t0) * 0.35 * (cu * 2) ** 2                     # punta redonda de cada pluma
        en_fila = (t >= t0 - 0.02) & (t < filo + 0.02)
        rel = np.clip((t - t0) / np.maximum(filo - t0, 1e-3), 0, 1)
        tono = (0.78 + 0.22 * rel) * (1 - 0.35 * _suave(0.012, 0.0, np.abs(t - filo)))
        tono = tono * (1 - 0.12 * (np.abs(cu) < 0.04))                    # raquis
        gris = np.where(en_fila & (t < filo), tono, gris)
    gris = gris * (0.9 + 0.1 * np.sin(u * 300 + np.sin(t * 40) * 3))     # barrado suave
    img = np.ones((n, n, 4), np.float32)
    img[..., 0] = img[..., 1] = img[..., 2] = np.clip(gris, 0, 1)
    return _guardar(ruta, img)


# ------------------------------------------------------------
#  MATERIALES DE REVISIÓN
# ------------------------------------------------------------

def mat_color(nombre, capa, rough=0.6, imagen=None, alfa=False, brillo=0.0):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = capa
    salida = vc.outputs["Color"]
    if imagen is not None:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = imagen
        mul = nt.nodes.new("ShaderNodeMix")
        mul.data_type = 'RGBA'
        mul.blend_type = 'MULTIPLY'
        mul.inputs["Factor"].default_value = 1.0
        nt.links.new(tex.outputs["Color"], mul.inputs[6])
        nt.links.new(salida, mul.inputs[7])
        salida = mul.outputs[2]
        if alfa:
            nt.links.new(tex.outputs["Alpha"], bsdf.inputs["Alpha"])
    nt.links.new(salida, bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = rough
    if brillo:
        bsdf.inputs["Coat Weight"].default_value = brillo
    if alfa:
        m.use_backface_culling = False
        try:
            m.surface_render_method = 'DITHERED'
        except Exception:
            m.blend_method = 'HASHED'
    return m


def mat_simple(nombre, color, rough=0.5):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    return m


# ------------------------------------------------------------
#  ESTUDIO DE FOTOS (cielo, sin suelo: es un ave en vuelo)
# ------------------------------------------------------------

def estudio():
    sc = bpy.context.scene
    for motor in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = motor
            break
        except TypeError:
            pass
    sc.render.resolution_x, sc.render.resolution_y = 1280, 860
    w = sc.world or bpy.data.worlds.new("mundo")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.4, 0.47, 0.58, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.45
    for nombre, energia, hacia in (("sol", 3.4, (-0.45, -0.55, -0.7)), ("relleno", 0.7, (0.6, 0.4, 0.5))):
        luz = bpy.data.lights.new(nombre, 'SUN')
        luz.energy = energia
        luz.angle = math.radians(6)
        ls = enlazar(bpy.data.objects.new(nombre, luz))
        ls.rotation_euler = Vector(hacia).to_track_quat('-Z', 'Y').to_euler()
    cam = bpy.data.cameras.new("cam")
    cam.lens = 50
    co = enlazar(bpy.data.objects.new("cam", cam))
    sc.camera = co
    return co


def foto(cam, nombre, pos, mira=(0, 0.05, 0.05), lente=50):
    cam.data.lens = lente
    cam.location = Vector(pos)
    d = Vector(mira) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.render.filepath = os.path.join(FOTOS, nombre + ".png")
    bpy.ops.render.render(write_still=True)


def info_ala():
    """Lo que el rig necesita del ala derecha: borde de ataque, fracciones de
    codo, muñeca y mitad de la mano, y la dirección de la primaria de dentro."""
    pts, s, marcos, s_m = borde_ataque()
    i_codo = int(np.argmin([np.linalg.norm(p - BORDE[1]) for p in pts]))
    s_h = (s_m + 1) / 2
    i_h = int(np.argmin(np.abs(s - s_h)))
    i_ab = int(np.argmin(np.abs(s - (s_m + 0.03))))
    tg, cu, _ = marcos[i_ab]
    ang = math.radians(28)
    return {"pts": pts, "s": s, "s_m": s_m, "s_codo": float(s[i_codo]), "s_h": float(s[i_h]),
            "borde": [BORDE[0], BORDE[1], BORDE[2], pts[i_h], BORDE[3]],
            "dir_abanico": _n(tg * math.sin(ang) + cu * math.cos(ang))}


VISTAS_POSE = {
    "arriba": ((4.0, 5.5, 1.6), (0, 0.05, 0.3)),
    "abajo": ((4.0, 5.5, 1.6), (0, 0.05, -0.1)),
    "plegado": ((2.8, 3.2, 1.6), (0, 0.05, 0.05)),
    "frenar": ((4.5, 4.0, 0.2), (0, 0.05, 0.05)),
    "viraje": ((0.3, 7.5, 0.6), (0, 0.05, 0.05)),
    "mirar_nave": ((2.2, 2.6, 0.5), (0, 0.5, 0.15)),
    "graznido": ((1.3, 1.6, 0.6), (0, 0.85, 0.32)),
    "cola_viento": ((2.4, -2.4, 1.6), (0, -0.6, 0.0)),
}


def main():
    limpiar()
    os.makedirs(TEXTURAS, exist_ok=True)
    atlas = textura_plumas(os.path.join(TEXTURAS, "estelero_plumas.png"))
    tex_ala = textura_ala(os.path.join(TEXTURAS, "estelero_ala.png"))
    m_plumas = mat_color("plumas", "Col", 0.75, atlas, alfa=True)
    m_ala = mat_color("ala", "Col", 0.7, tex_ala)
    m_piel = mat_color("piel", "Piel", 0.8)
    m_pico = mat_color("pico", "Piel", 0.35, brillo=0.3)

    cuerpo = cuerpo_malla()
    piel_colores(cuerpo)
    cuerpo.data.materials.append(m_piel)
    plumas_cuerpo(cuerpo).data.materials.append(m_plumas)
    ala_perfil().data.materials.append(m_ala)
    remeras().data.materials.append(m_plumas)
    cola_y_cintas().data.materials.append(m_plumas)
    for o in pico():
        o.data.materials.append(m_pico)
    patas().data.materials.append(m_pico)
    globos = ojos(mat_simple("ojo", (0.12, 0.045, 0.006, 1), 0.05))

    # --- rig y pesos ---
    ala = info_ala()
    rig = estelero_rig.crear_armadura(ala)
    estelero_rig.pesar_cuerpo(cuerpo, rig)
    estelero_rig.pesar_alas(bpy.data.objects["estelero_alas"], rig, ala)
    for n in ("estelero_plumas", "estelero_remeras", "estelero_cola"):
        estelero_rig.pesar_tarjetas(bpy.data.objects[n], rig, ala, cuerpo)
    estelero_rig.rigido(bpy.data.objects["estelero_pico"], rig, "cabeza")
    estelero_rig.rigido(bpy.data.objects["estelero_mandibula"], rig, "mandibula")
    estelero_rig.pesar_patas(bpy.data.objects["estelero_patas"], rig)
    for o, lado in zip(globos, ("L", "R")):
        estelero_rig.rigido(o, rig, "ojo." + lado)
    estelero_rig.parpados(rig, m_piel, tuple(float(c) * 0.7 for c in ANTIFAZ))

    cam = estudio()     # siempre: los vídeos de estelero_animar usan esta cámara y luces
    if "fotos" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        foto(cam, "01_tres_cuartos", (4.6, 5.6, 2.6))
        foto(cam, "02_lado", (7.5, 0.3, 0.4))
        foto(cam, "03_frente", (0.0, 9.0, 0.9))
        foto(cam, "04_arriba", (0.6, -2.0, 7.5))
        foto(cam, "05_abajo", (2.5, 3.5, -5.0))
        foto(cam, "06_cabeza", (0.85, 1.75, 0.4), (0, 0.9, 0.12))
        # como se vería desde la cabina, a 10 m por el costado (lente de ~70°)
        foto(cam, "07_cabina_10m", (9.5, -3.0, 1.5), (0, 0.4, 0), lente=24)
        # a 7 m, algo por delante y por encima de la cabina: así se le ven las alas
        foto(cam, "08_cabina_7m", (4.5, -5.0, -2.2), (0, 0.4, 0), lente=24)
    if "poses" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        cam = bpy.context.scene.camera or estudio()
        sc = bpy.context.scene
        sc.render.resolution_x, sc.render.resolution_y = 960, 640
        plumas = bpy.data.objects["estelero_plumas"]
        for nombre, aplicar in estelero_rig.poses():
            estelero_rig.descanso(rig)
            aplicar(rig)
            bpy.context.view_layer.update()
            vista = VISTAS_POSE.get(nombre, ((4.0, 5.5, 1.6), (0, 0.05, 0.05)))
            foto(cam, "pose_" + nombre, *vista)
            # sin las plumas del cuerpo: se ven los defectos de la piel
            plumas.hide_render = True
            foto(cam, "piel_" + nombre, *vista)
            plumas.hide_render = False
        estelero_rig.descanso(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(RAIZ, "blender", "estelero.blend"))


if __name__ == "__main__":
    main()
