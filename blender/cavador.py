# ============================================================
#  CAVADOR DE DUNAS — gusano acorazado que nada bajo la arena
#
#  Generador reproducible:
#     E:/BLENDER/blender.exe -b --python blender/cavador.py -- [fotos] [asoma] [solo=nombre,...]
#
#  Diseño propio (nada de franquicias): 7,2 m de largo y 1,3 m de ancho,
#  vive en los áridos y los cañones, en grupos de 2 a 5 sobre los cristales
#  enterrados. Cada rasgo sale de nadar en arena:
#    - cabeza en PALA: un escudo ancho y plano con filo delantero que corta
#      la arena como una reja de arado (no hay boca redonda delante);
#    - boca VENTRAL en hendidura transversal, bajo la pala, con una criba de
#      flecos que suelta la arena y se queda con lo que come;
#    - dos SNORKELS detrás de la pala: respira con el cuerpo enterrado;
#    - ojos diminutos hundidos bajo la ceja del escudo (casi no ve);
#    - PEINES sensores en los flancos: sienten las vibraciones (por eso
#      acude al speeder o a la nave que se posa);
#    - tres pares de ALETAS-PALA que reman en la arena y se pliegan al cuerpo;
#    - lomo de PLACAS imbricadas como tejas (resbala hacia delante, nunca
#      hacia atrás) con quilla dentada: es lo único que asoma al nadar;
#    - cola con TIMÓN vertical.
#
#  +Y es el frente (en glTF/Godot queda mirando a -Z), Z arriba, suelo z=0.
# ============================================================

import bpy, bmesh, math, os, sys, random
import numpy as np
from mathutils import Vector

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOTOS = os.path.join(RAIZ, "_fotos_cavador")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
SOLO = next((a[5:].split(",") for a in ARGS if a.startswith("solo=")), None)

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from yermon_sdf import Campo

random.seed(11)
RNG = np.random.default_rng(11)

# ------------------------------------------------------------
#  EJE DEL CUERPO: s=0 punta de la pala, s=1 punta de la cola
# ------------------------------------------------------------

LARGO = 7.2
Y_CABEZA = 3.6
ANCHO, ALTO = 1.15, 0.9  # sección elíptica: algo aplastado, como todo lo que nada en arena
_S = [0.0, 0.05, 0.10, 0.16, 0.30, 0.50, 0.66, 0.80, 0.90, 1.0]
_R = [0.16, 0.33, 0.40, 0.47, 0.58, 0.55, 0.46, 0.33, 0.21, 0.08]
# segmentos del tronco: cada uno lleva una placa y, más adelante, un hueso
SEG = np.linspace(0.13, 0.93, 18)


def radio(s):
    return float(np.interp(s, _S, _R))


def y_de(s):
    return Y_CABEZA - LARGO * s


def s_de(y):
    return (Y_CABEZA - y) / LARGO


def z_eje(s):
    """El vientre apoya en el suelo: el eje sube y baja con el radio."""
    return ALTO * radio(s) + 0.03


def limpiar():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coleccion in (bpy.data.meshes, bpy.data.materials, bpy.data.cameras, bpy.data.lights,
                      bpy.data.images, bpy.data.curves):
        for d in list(coleccion):
            coleccion.remove(d)


def enlazar(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


def _suave(a, b, x):
    t = np.clip((x - a) / (b - a), 0.0, 1.0)
    return t * t * (3 - 2 * t)


def _ctx(ob):
    return bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob],
                                     selected_editable_objects=[ob])


def suavizar(ob):
    for p in ob.data.polygons:
        p.use_smooth = True


def malla_np(nombre, V, F):
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(np.asarray(V).tolist(), [], np.asarray(F).tolist())
    me.validate()
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    return enlazar(bpy.data.objects.new(nombre, me))


def solo_isla_mayor(ob):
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
    bm.to_mesh(ob.data)
    bm.free()


# ------------------------------------------------------------
#  CUERPO BLANDO (campo de distancias)
# ------------------------------------------------------------

def anatomia(c):
    # --- tronco: un anillo elíptico por segmento; la unión suave deja la
    #     cintura entre segmentos ---
    for a, b in zip(SEG[:-1], SEG[1:]):
        sm = 0.5 * (a + b)
        r = radio(sm)
        c.elipse((0, y_de(sm), z_eje(sm)), (ANCHO * r, (b - a) * LARGO * 0.62, ALTO * r), k=0.1)
    # --- cola: se afila hasta el timón ---
    for s in np.linspace(0.93, 0.99, 4):
        r = radio(s)
        c.elipse((0, y_de(s), z_eje(s)), (ANCHO * r, 0.16, ALTO * r), k=0.08)
    # --- cuello y cabeza baja en pala ---
    c.elipse((0, y_de(0.13), z_eje(0.13)), (ANCHO * 0.43, 0.3, ALTO * 0.43), k=0.15)
    c.elipse((0, 3.02, 0.42), (0.5, 0.55, 0.3), (-8, 0, 0), k=0.15)        # cráneo
    c.elipse((0, 3.42, 0.28), (0.44, 0.34, 0.14), (-20, 0, 0), k=0.12)     # hocico en cuña
    c.elipse((0, 3.12, 0.2), (0.42, 0.42, 0.16), k=0.12)                   # barbilla y garganta
    for s in (-1, 1):
        c.elipse((0.4 * s, 3.05, 0.36), (0.12, 0.3, 0.16), k=0.08)        # carrillos
    # boca ventral: el labio de abajo es pieza propia (mandibula_malla);
    # aquí se vacía su sitio bajo la barbilla
    c.elipse((0, 3.36, 0.06), (0.36, 0.22, 0.11), k=0.04, resta=True)
    for s in (-1, 1):
        c.elipse((0.43 * s, 3.18, 0.5), (0.05, 0.06, 0.045), k=0.02, resta=True)  # cuenca del ojo


def _campo(h):
    c = Campo((-0.85, -3.65, -0.15), (0.85, 3.95, 1.25), h)
    anatomia(c)
    return c


def cuerpo_malla(nombre, h_baja=0.05, h_alta=0.018):
    alta = _campo(h_alta).malla(nombre + "_alta")
    solo_isla_mayor(alta)
    baja = _campo(h_baja).malla(nombre)
    solo_isla_mayor(baja)
    bm = bmesh.new()
    bm.from_mesh(baja.data)
    for _ in range(4):
        bmesh.ops.smooth_vert(bm, verts=bm.verts, factor=0.5, use_axis_x=True, use_axis_y=True, use_axis_z=True)
    bm.to_mesh(baja.data)
    bm.free()
    sw = baja.modifiers.new("ajuste", 'SHRINKWRAP')
    sw.target = alta
    sw.wrap_method = 'NEAREST_SURFACEPOINT'
    with _ctx(baja):
        bpy.ops.object.modifier_apply(modifier=sw.name)
    suavizar(baja)
    suavizar(alta)
    alta.hide_render = True
    alta.hide_set(True)
    print("cuerpo: alta", len(alta.data.polygons), "caras, baja", len(baja.data.polygons))
    return baja, alta


# ------------------------------------------------------------
#  PLACAS DEL LOMO: tejas imbricadas, una por segmento
# ------------------------------------------------------------

def placa(k, nt=8, nf=29):
    """Concha elíptica sobre el segmento k. Delante se mete bajo la anterior;
    detrás se abre y la quilla acaba en diente. Devuelve (V, F, t, phi)."""
    s0, s1 = SEG[k], SEG[k + 1]
    yf = y_de(s0) + 0.08
    yr = y_de(s1) - 0.1
    A = math.radians(106)
    fase = k * 0.7
    V = []; T = []; PHI = []
    for capa, grueso in ((0, 0.0), (1, 0.04)):
        for i in range(nt):
            t = i / (nt - 1)
            for j in range(nf):
                phi = -A + 2 * A * j / (nf - 1)
                # borde trasero festoneado y algo más largo en el lomo
                diente = math.exp(-(phi / 0.09) ** 2)
                y = yf + (yr - yf) * t - 0.05 * t ** 3 * math.cos(phi * 1.4) \
                    - 0.025 * t ** 4 * (0.5 + 0.5 * math.cos(phi * 7 + fase)) - 0.13 * diente * t ** 5
                s = s_de(y)
                r = radio(s)
                quilla = (0.12 * math.exp(-(phi / 0.16) ** 2) + 0.14 * diente) * (0.15 + 0.85 * t ** 1.5)
                costilla = 0.06 * math.exp(-((abs(phi) - 0.95) / 0.09) ** 2) * t ** 1.3
                f = 1.06 + 0.09 * t ** 1.6 + costilla
                rr = r * f - grueso * (1 - 0.5 * (abs(phi) / A) ** 4)
                x = ANCHO * rr * math.sin(phi)
                z = z_eje(s) + ALTO * rr * math.cos(phi) + quilla * r * (1 if capa == 0 else 0.4)
                V.append((x, y, z)); T.append(t); PHI.append(phi)
    F = []
    o = nt * nf
    for i in range(nt - 1):
        for j in range(nf - 1):
            a = i * nf + j
            F.append((a, a + 1, a + nf + 1, a + nf))
            F.append((o + a, o + a + nf, o + a + nf + 1, o + a + 1))
    # bordes: delante, detrás y los dos lados
    for j in range(nf - 1):
        for i in (0, nt - 1):
            a = i * nf + j
            F.append((a, o + a, o + a + 1, a + 1))
    for i in range(nt - 1):
        for j in (0, nf - 1):
            a = i * nf + j
            F.append((a, a + nf, o + a + nf, o + a))
    return V, F, T, PHI


def placas(mat):
    obs = []
    for k in range(len(SEG) - 1):
        V, F, T, PHI = placa(k)
        ob = malla_np("cavador_placa_%02d" % k, V, F)
        suavizar(ob)
        T = np.array(T); PHI = np.abs(np.array(PHI))
        P = np.array(V)
        ruido = np.array([0.5 + 0.5 * math.sin(p[0] * 9 + p[1] * 5 + k) * math.cos(p[1] * 13 - p[0] * 4)
                          for p in P])
        # ocre con banda oscura en el borde de atrás, quilla gastada clara,
        # flancos más oscuros y una mancha irregular cada dos placas
        base = np.array(COLOR_PLACA) * (0.82 + 0.3 * ruido[:, None]) * (0.92 + 0.16 * RNG.random())
        banda = _suave(0.72, 0.95, T)[:, None]
        col = base * (1 - banda) + np.array(COLOR_BORDE) * banda
        flanco = _suave(1.1, 1.75, PHI)[:, None]
        col = col * (1 - 0.55 * flanco)
        if k % 2 == 0:
            mancha = (_suave(0.25, 0.4, T) * _suave(0.75, 0.6, T) * _suave(0.3, 0.55, PHI)
                      * _suave(1.3, 1.0, PHI))[:, None] * (ruido[:, None] > 0.45)
            col = col * (1 - 0.5 * mancha)
        quilla = (_suave(0.2, 0.05, PHI) * _suave(0.3, 1.0, T))[:, None]
        col = col * (1 - quilla) + np.array(COLOR_QUILLA) * quilla
        _colorear(ob, "Col", col)
        ob.data.materials.append(mat)
        obs.append(ob)
    return obs


# ------------------------------------------------------------
#  PALA (escudo de la cabeza), SNORKELS, ALETAS, PEINES, TIMÓN
# ------------------------------------------------------------

PALA_Y = (2.62, 3.84)


def _pala_ancho(t):
    if t < 0.45:
        return 0.47 + 0.09 * math.sin(t / 0.45 * math.pi / 2)
    return max(0.56 * math.sqrt(max(0.0, 1 - ((t - 0.45) / 0.55) ** 2)), 0.015)


def _pala_z(t):
    return 0.92 - 0.24 * t - 0.42 * t ** 2.5


def pala(mat, nu=44, nv=35):
    """Escudo de la cabeza en cuña: ancho como una pala, baja hacia un filo
    delantero delgado y se curva sobre los carrillos. Detrás monta sobre la
    primera placa (las tejas solapan de delante hacia atrás)."""
    V = []
    for capa in (0, 1):
        for i in range(nu):
            t = i / (nu - 1)
            y = PALA_Y[0] + (PALA_Y[1] - PALA_Y[0]) * t
            # filo festoneado: dientes romos que rompen la arena apelmazada
            w = _pala_ancho(t) * (1 - 0.045 * (0.5 + 0.5 * math.cos(t * math.tau * 10)) * _suave(0.45, 0.65, t))
            for j in range(nv):
                v = -1 + 2 * j / (nv - 1)
                x = w * v
                z = _pala_z(t) - (0.24 + 0.1 * t) * v ** 2 * (w / 0.56)
                z += 0.035 * math.exp(-(x / 0.05) ** 2) * (1 - 0.7 * t)                         # cresta
                z += 0.04 * math.exp(-((abs(x) - 0.34) / 0.1) ** 2 - ((y - 3.17) / 0.15) ** 2)  # cejas
                z += 0.004 * math.sin(t * 64) * t * (1 - abs(v))                               # crecimiento
                if capa:
                    z -= 0.05 * math.sqrt(max(0.0, 1 - v * v)) * (1 - t ** 3) + 0.008
                V.append((x, y, z))
    F = []
    o = nu * nv
    for i in range(nu - 1):
        for j in range(nv - 1):
            a = i * nv + j
            F.append((a, a + 1, a + nv + 1, a + nv))
            F.append((o + a, o + a + nv, o + a + nv + 1, o + a + 1))
    for j in range(nv - 1):
        for i in (0, nu - 1):
            a = i * nv + j
            F.append((a, o + a, o + a + 1, a + 1))
    for i in range(nu - 1):
        for j in (0, nv - 1):
            a = i * nv + j
            F.append((a, a + nv, o + a + nv, o + a))
    ob = malla_np("cavador_pala", V, F)
    suavizar(ob)
    P = _co(ob)
    t = np.clip((P[:, 1] - PALA_Y[0]) / (PALA_Y[1] - PALA_Y[0]), 0, 1)
    ruido = 0.5 + 0.5 * np.sin(P[:, 0] * 23 + 2) * np.cos(P[:, 1] * 17)
    col = np.array(COLOR_PALA) * (0.75 + 0.45 * ruido[:, None])
    w = np.array([_pala_ancho(x) for x in t])
    borde = np.clip(_suave(0.85, 1.0, np.abs(P[:, 0]) / w) + _suave(0.9, 1.0, t), 0, 1)[:, None]
    col = col * (1 - 0.6 * borde) + np.array(COLOR_QUILLA) * 0.6 * borde
    # dibujo propio: dos lágrimas oscuras que bajan de la cresta hacia las cejas
    lag = np.exp(-((np.abs(P[:, 0]) - 0.12 - 0.3 * t) / 0.05) ** 2) * _suave(0.05, 0.25, t) * _suave(0.62, 0.42, t)
    col = col * (1 - 0.7 * lag[:, None])
    _colorear(ob, "Col", col)
    ob.data.materials.append(mat)
    return ob


def SNORKEL_A(s):
    return (0.15 * s, 2.8, 0.82)


def SNORKEL_B(s):
    return (0.19 * s, 2.58, 1.05)


def snorkels(mat):
    c = Campo((-0.45, 2.2, 0.55), (0.45, 2.95, 1.25), 0.012)
    for s in (-1, 1):
        a = SNORKEL_A(s); b = SNORKEL_B(s)
        c.cono(a, b, 0.075, 0.058, k=0)
        c.elipse(b, (0.072, 0.072, 0.03), (45, 0, 0), k=0.02)              # labio del tubo
        c.cono((0.185 * s, 2.62, 1.0), (0.195 * s, 2.54, 1.1), 0.036, 0.036, k=0.01, resta=True)
        for t in (0.35, 0.65):                                             # anillos
            p = [a[i] + (b[i] - a[i]) * t for i in range(3)]
            c.elipse(p, (0.08, 0.06, 0.018), (45, 0, 0), k=0.02)
    ob = c.malla("cavador_snorkels")
    suavizar(ob)
    P = _co(ob)
    dentro = _suave(1.0, 1.06, P[:, 2])[:, None] * _suave(0.05, 0.035, _dist_eje_tubo(P))[:, None]
    col = np.array(COLOR_PALA) * (1 - dentro) + np.array((0.02, 0.012, 0.01)) * dentro
    _colorear(ob, "Col", col)
    ob.data.materials.append(mat)
    return ob


def _dist_eje_tubo(P):
    s = np.sign(P[:, 0])
    a = np.stack([0.15 * s, np.full(len(P), 2.8), np.full(len(P), 0.82)], 1)
    b = np.stack([0.19 * s, np.full(len(P), 2.58), np.full(len(P), 1.05)], 1)
    ba = b - a
    t = np.clip(((P - a) * ba).sum(1) / (ba * ba).sum(1), 0, 1.3)
    return np.linalg.norm(P - (a + ba * t[:, None]), axis=1)


SEG_ALETAS = (1, 3, 5)


def aletas(mat):
    """Tres pares de palas laterales, hacia atrás y algo caídas."""
    c = Campo((-1.35, 0.1, 0.0), (1.35, 3.0, 0.75), 0.016)
    for k in SEG_ALETAS:
        sm = 0.5 * (SEG[k] + SEG[k + 1])
        r = radio(sm)
        y = y_de(sm); z = z_eje(sm) - 0.32 * r
        for s in (-1, 1):
            base = (ANCHO * r * 0.88 * s, y, z)
            c.elipse((base[0] + 0.24 * s, y - 0.12, z - 0.07), (0.3, 0.17, 0.024),
                     (0, -16 * s, -32 * s), k=0.02)
            c.cono(base, (base[0] + 0.16 * s, y - 0.05, z - 0.04), 0.08, 0.04, k=0.05)  # muñón
            for d in (-1, 0, 1):                                           # radios de la pala
                c.cono((base[0] + 0.12 * s, y - 0.05 + d * 0.05, z - 0.04),
                       (base[0] + 0.48 * s, y - 0.2 + d * 0.11, z - 0.12), 0.016, 0.006, k=0.015)
    ob = c.malla("cavador_aletas")
    suavizar(ob)
    P = _co(ob)
    borde = _suave(0.35, 0.6, np.abs(np.abs(P[:, 0]) - 0.55))[:, None]
    col = np.array(COLOR_FLANCO) * (1 - borde) + np.array(COLOR_VIENTRE) * borde
    _colorear(ob, "Col", col)
    ob.data.materials.append(mat)
    return ob


def peines(mat):
    """Filas de láminas sensoras bajo el borde de las placas: notan la
    vibración de la arena. Puntas claras."""
    V = []; F = []; C = []
    for s in np.arange(0.16, 0.66, 0.017):
        r = radio(s); y = y_de(s); zc = z_eje(s)
        for lado in (-1, 1):
            phi = math.radians(122) * lado
            raiz = np.array((ANCHO * r * 0.97 * math.sin(phi), y, zc + ALTO * r * 0.97 * math.cos(phi)))
            fuera = np.array((math.sin(phi), 0, math.cos(phi) * 0.6)); fuera /= np.linalg.norm(fuera)
            atras = np.array((0, -1.0, 0))
            largo = 0.07 + 0.02 * math.sin(s * 90)
            punta = raiz + fuera * largo + atras * 0.07
            ancho = np.array((0, 0.013, 0)); alto = np.cross(fuera, atras) * 0.004
            b = len(V)
            for p, w in ((raiz, 1.0), (punta, 0.25)):
                for sx, sy in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
                    V.append(p + ancho * sx * w + alto * sy)
                    C.append(COLOR_FLANCO if p is raiz else COLOR_QUILLA)
            F += [(b + 0, b + 1, b + 5, b + 4), (b + 1, b + 2, b + 6, b + 5), (b + 2, b + 3, b + 7, b + 6),
                  (b + 3, b + 0, b + 4, b + 7), (b + 3, b + 2, b + 1, b + 0), (b + 4, b + 5, b + 6, b + 7)]
    ob = malla_np("cavador_peines", V, F)
    _colorear(ob, "Col", np.array(C))
    ob.data.materials.append(mat)
    return ob


def timon(mat):
    c = Campo((-0.2, -3.9, -0.05), (0.2, -2.6, 0.75), 0.012)
    s = 0.97
    zc = z_eje(s)
    c.elipse((0, -3.42, zc + 0.12), (0.022, 0.42, 0.26), (-12, 0, 0), k=0)
    c.elipse((0, -3.3, zc - 0.02), (0.02, 0.32, 0.12), (8, 0, 0), k=0.05)
    for i in range(5):  # varillas que lo arman
        c.cono((0, -3.05, zc + 0.02), (0, -3.25 - i * 0.1, zc + 0.36 - i * 0.09), 0.02, 0.008, k=0.012)
    ob = c.malla("cavador_timon")
    suavizar(ob)
    P = _co(ob)
    borde = _suave(-3.3, -3.75, P[:, 1])[:, None]
    col = np.array(COLOR_PLACA) * (1 - borde) + np.array(COLOR_BORDE) * borde
    _colorear(ob, "Col", col)
    ob.data.materials.append(mat)
    return ob


def mandibula_malla(mat):
    """Labio de abajo como pieza propia, más fina que el cuerpo: así la boca
    abre de verdad (pesando la piel solo salía una muesca). Bajo él, la
    cavidad oscura de ojos_y_boca."""
    c = Campo((-0.5, 2.95, -0.06), (0.5, 3.7, 0.3), 0.016)
    c.elipse((0, 3.34, 0.085), (0.34, 0.2, 0.075), k=0)
    c.cono((0, 3.12, 0.13), (0, 3.3, 0.1), 0.2, 0.26, k=0.08)          # se mete bajo la garganta
    c.elipse((0, 3.36, 0.15), (0.27, 0.15, 0.035), k=0.03, resta=True)  # hueco de la lengua
    ob = c.malla("cavador_mandibula")
    solo_isla_mayor(ob)
    suavizar(ob)
    P = _co(ob)
    labio = _suave(0.11, 0.15, P[:, 2])[:, None]
    col = np.array(COLOR_VIENTRE) * 0.8 * (1 - labio) + np.array((0.05, 0.02, 0.015)) * labio
    _colorear(ob, "Col", col)
    ob.data.materials.append(mat)
    return ob


def ojos_y_boca():
    obs = []
    mat_ojo = mat_simple("ojo", (0.05, 0.022, 0.004, 1), 0.06)
    for s in (-1, 1):
        me = bpy.data.meshes.new("ojo")
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=9, radius=0.034)
        bmesh.ops.translate(bm, vec=(0.425 * s, 3.18, 0.5), verts=bm.verts)
        bm.to_mesh(me); bm.free()
        me.materials.append(mat_ojo)
        ob = enlazar(bpy.data.objects.new("cavador_ojo_%s" % ("L" if s < 0 else "R"), me))
        suavizar(ob)
        obs.append(ob)
    # cavidad oscura tras la hendidura de la boca
    me = bpy.data.meshes.new("boca")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=10, radius=1.0)
    bmesh.ops.scale(bm, vec=(0.28, 0.12, 0.06), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 3.33, 0.17), verts=bm.verts)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    me.materials.append(mat_simple("boca", (0.03, 0.008, 0.006, 1), 0.4))
    obs.append(enlazar(bpy.data.objects.new("cavador_boca", me)))
    # criba de flecos a lo largo del labio
    V = []; F = []
    for i in range(23):
        x = -0.26 + 0.52 * i / 22
        raiz = np.array((x, 3.44 - 0.12 * (x / 0.26) ** 2, 0.135))
        punta = raiz + np.array((0, 0.015, -0.075 + 0.02 * (x / 0.26) ** 2))
        b = len(V)
        for p, w in ((raiz, 0.008), (punta, 0.002)):
            for dx, dy in ((-w, -w), (w, -w), (w, w), (-w, w)):
                V.append(p + np.array((dx, dy, 0)))
        F += [(b + 0, b + 1, b + 5, b + 4), (b + 1, b + 2, b + 6, b + 5), (b + 2, b + 3, b + 7, b + 6),
              (b + 3, b + 0, b + 4, b + 7), (b + 4, b + 5, b + 6, b + 7)]
    flecos = malla_np("cavador_flecos", V, F)
    flecos.data.materials.append(mat_simple("flecos", (0.33, 0.25, 0.17, 1), 0.7))
    obs.append(flecos)
    return obs


# ------------------------------------------------------------
#  COLOR (en lineal) Y MATERIALES DE REVISIÓN
# ------------------------------------------------------------

COLOR_PLACA = (0.2, 0.11, 0.045)     # ocre tostado
COLOR_BORDE = (0.035, 0.02, 0.011)   # borde trasero casi negro
COLOR_QUILLA = (0.5, 0.39, 0.25)     # gastado por la arena
COLOR_PALA = (0.13, 0.075, 0.035)
COLOR_FLANCO = (0.055, 0.033, 0.02)
COLOR_VIENTRE = (0.3, 0.2, 0.13)


def _co(ob):
    P = np.empty(len(ob.data.vertices) * 3, np.float32)
    ob.data.vertices.foreach_get("co", P)
    return P.reshape(-1, 3)


def _colorear(ob, capa, col):
    col = np.asarray(col, np.float32)
    rgba = np.concatenate([col, np.ones((len(col), 1), np.float32)], 1)
    a = ob.data.color_attributes.new(capa, 'FLOAT_COLOR', 'POINT')
    a.data.foreach_set("color", rgba.ravel())


def piel_colores(ob):
    """Vientre claro con bandas por segmento, flancos oscuros, piel de la
    cabeza algo más clara bajo la pala."""
    P = _co(ob)
    s = s_de(P[:, 1])
    r = np.interp(s, _S, _R)
    zc = ALTO * r + 0.03
    alto = (P[:, 2] - zc) / (ALTO * r)                       # -1 vientre, +1 lomo
    vientre = _suave(-0.35, -0.75, alto)[:, None]
    seg = np.interp(s, SEG, np.arange(len(SEG)))
    banda = (0.5 + 0.5 * np.cos(seg * math.tau))[:, None] ** 4
    col = np.array(COLOR_FLANCO) * (1 - vientre) + np.array(COLOR_VIENTRE) * vientre * (1 - 0.25 * banda)
    cabeza = _suave(2.7, 3.0, P[:, 1])[:, None]
    col = col * (1 - 0.5 * cabeza) + np.array((0.2, 0.14, 0.1)) * 0.5 * cabeza
    _colorear(ob, "Col", col)


def mat_color(nombre, rough=0.6, brillo=0.0, escala=40.0, rugo=0.35):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    vc = nt.nodes.new("ShaderNodeVertexColor")
    vc.layer_name = "Col"
    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = escala
    ruido.inputs["Detail"].default_value = 8.0
    mezcla = nt.nodes.new("ShaderNodeMix")
    mezcla.data_type = 'RGBA'
    mezcla.blend_type = 'MULTIPLY'
    mezcla.inputs["Factor"].default_value = rugo
    nt.links.new(vc.outputs["Color"], mezcla.inputs[6])
    nt.links.new(ruido.outputs["Color"], mezcla.inputs[7])
    nt.links.new(mezcla.outputs[2], bsdf.inputs["Base Color"])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.25
    nt.links.new(ruido.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = rough
    if brillo:
        bsdf.inputs["Coat Weight"].default_value = brillo
        bsdf.inputs["Coat Roughness"].default_value = 0.45
    return m


def mat_simple(nombre, color, rough=0.5):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    return m


# ------------------------------------------------------------
#  ESTUDIO DE FOTOS
# ------------------------------------------------------------

def estudio(suelo=True):
    sc = bpy.context.scene
    for motor in ("BLENDER_EEVEE_NEXT", "BLENDER_EEVEE"):
        try:
            sc.render.engine = motor
            break
        except TypeError:
            pass
    try:
        sc.eevee.taa_render_samples = 48
    except Exception:
        pass
    sc.render.resolution_x, sc.render.resolution_y = 1280, 860
    w = sc.world or bpy.data.worlds.new("mundo")
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.45, 0.52, 0.62, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.5
    try:
        sc.eevee.volumetric_end = 60
        sc.eevee.volumetric_tile_size = '4'
    except Exception:
        pass
    for nombre, energia, hacia, color in (("sol", 4.5, (-0.55, -0.45, -0.45), (1.0, 0.88, 0.74)),
                                          ("relleno", 0.6, (0.6, 0.4, -0.3), (0.75, 0.85, 1.0))):
        luz = bpy.data.lights.new(nombre, 'SUN')
        luz.energy = energia
        luz.color = color
        luz.angle = math.radians(5)
        ls = enlazar(bpy.data.objects.new(nombre, luz))
        ls.rotation_euler = Vector(hacia).to_track_quat('-Z', 'Y').to_euler()
    if suelo:
        me = bpy.data.meshes.new("suelo")
        me.from_pydata([(-300, -300, 0), (300, -300, 0), (300, 300, 0), (-300, 300, 0)], [], [(0, 1, 2, 3)])
        so = enlazar(bpy.data.objects.new("suelo", me))
        so.data.materials.append(mat_arena())
    cam = bpy.data.cameras.new("cam")
    cam.lens = 50
    cam.clip_end = 300
    co = enlazar(bpy.data.objects.new("cam", cam))
    sc.camera = co
    return co


def mat_arena():
    m = bpy.data.materials.new("arena")
    m.use_nodes = True
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (0.48, 0.32, 0.17, 1)
    b.inputs["Roughness"].default_value = 0.95
    ola = nt.nodes.new("ShaderNodeTexWave")          # rizos del viento
    ola.inputs["Scale"].default_value = 0.6
    ola.inputs["Distortion"].default_value = 6.0
    ola.inputs["Detail"].default_value = 3.0
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.6
    nt.links.new(ola.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])
    return m


def foto(cam, nombre, pos, mira=(0, 0.0, 0.5), lente=50):
    if SOLO and nombre not in SOLO:
        return
    cam.data.lens = lente
    cam.location = Vector(pos)
    d = Vector(mira) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.render.filepath = os.path.join(FOTOS, nombre + ".png")
    bpy.ops.render.render(write_still=True)


def persona():
    """Maniquí de 1,8 m para la escala."""
    me = bpy.data.meshes.new("persona")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=16, radius1=0.2, radius2=0.22, depth=1.5)
    bmesh.ops.translate(bm, vec=(0, 0, 0.75), verts=bm.verts)
    cab = bmesh.ops.create_uvsphere(bm, u_segments=14, v_segments=9, radius=0.13)
    bmesh.ops.translate(bm, vec=(0, 0, 1.66), verts=cab["verts"])
    bm.to_mesh(me); bm.free()
    me.materials.append(mat_simple("persona", (0.12, 0.13, 0.15, 1), 0.6))
    ob = enlazar(bpy.data.objects.new("persona", me))
    suavizar(ob)
    return ob


# ------------------------------------------------------------
#  ASOMANDO SOBRE LA ARENA: se curva el bicho por un camino y se
#  levanta la arena alrededor (solo para las fotos; no se guarda)
# ------------------------------------------------------------

def _camino(puntos, n=500):
    P = [np.array(p, float) for p in puntos]
    P = [P[0] * 2 - P[1]] + P + [P[-1] * 2 - P[-2]]
    sal = []
    for k in range(1, len(P) - 2):
        p0, p1, p2, p3 = P[k - 1], P[k], P[k + 1], P[k + 2]
        for u in np.linspace(0, 1, n // (len(P) - 3), endpoint=False):
            sal.append(0.5 * (2 * p1 + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u +
                              (-p0 + 3 * p1 - 3 * p2 + p3) * u ** 3))
    sal.append(P[-2])
    sal = np.array(sal)
    largo = np.concatenate([[0], np.cumsum(np.linalg.norm(np.diff(sal, axis=0), axis=1))])
    return sal, largo


def curvar(obs, puntos):
    """Lleva el eje recto (y de la cabeza hacia la cola) por el camino
    (lista de puntos de la cabeza hacia atrás). Cada vértice conserva su
    desplazamiento respecto al eje en el marco local."""
    sal, largo = _camino(puntos)
    for ob in obs:
        P = _co(ob)
        u = Y_CABEZA - P[:, 1]
        pos = np.stack([np.interp(u, largo, sal[:, i]) for i in range(3)], 1)
        tg = -np.gradient(sal, axis=0)
        tg /= np.linalg.norm(tg, axis=1, keepdims=True)
        delante = np.stack([np.interp(u, largo, tg[:, i]) for i in range(3)], 1)
        delante /= np.linalg.norm(delante, axis=1, keepdims=True)
        arriba = np.array((0, 0, 1.0)) - delante * delante[:, 2:3]
        arriba /= np.linalg.norm(arriba, axis=1, keepdims=True)
        lado = np.cross(delante, arriba)
        # en la punta de la cabeza (u<0) el eje sigue recto hacia delante
        pos = pos + delante * np.minimum(u, 0)[:, None] * -1
        zs = ALTO * np.interp(np.clip(u / LARGO, 0, 1), _S, _R) + 0.03
        Q = pos + lado * P[:, 0:1] + arriba * (P[:, 2:3] - zs[:, None])
        ob.data.vertices.foreach_set("co", Q.astype(np.float32).ravel())
        ob.data.update()
    return sal


def dunas(sal, profundidad_borde, rastro=None, crater=None, n=260, lado=36.0):
    """Arena con ondulaciones; levanta un cordón a los lados por donde el
    cuerpo pasa cerca de la superficie, un surco por donde ya pasó y un
    cráter donde sale del todo."""
    xs = np.linspace(-lado / 2, lado / 2, n)
    X, Y = np.meshgrid(xs, xs, indexing='ij')
    H = 0.25 * np.sin(X * 0.21 + Y * 0.07) + 0.12 * np.sin(Y * 0.33 - X * 0.11)
    H -= 0.25 * np.sin(0.07) + 0.12 * np.sin(0)  # el origen queda a z~0
    G = np.stack([X.ravel(), Y.ravel()], 1)
    extra = np.zeros(len(G))
    # cordón: muestras del cuerpo a poca profundidad
    cerca = sal[(sal[:, 2] > -profundidad_borde) & (sal[:, 2] < 0.4)]
    for p in cerca[::4]:
        d = np.hypot(G[:, 0] - p[0], G[:, 1] - p[1])
        prof = max(0.0, -p[2])
        a = 0.16 * math.exp(-((prof - 0.35) / 0.4) ** 2)
        extra = np.maximum(extra, a * np.exp(-((d - 0.85) / 0.4) ** 2))
    if rastro is not None:
        rs, _ = _camino(rastro, 200)
        surco = np.zeros(len(G)); cordon = np.zeros(len(G))
        for i, p in enumerate(rs[::2]):
            f = 1 - i / len(rs[::2])  # el surco se borra con la distancia
            d = np.hypot(G[:, 0] - p[0], G[:, 1] - p[1])
            surco = np.maximum(surco, 0.1 * f * np.exp(-(d / 0.5) ** 2))
            cordon = np.maximum(cordon, 0.09 * f * np.exp(-((d - 0.75) / 0.3) ** 2))
        extra += cordon - surco
    if crater is not None:
        cx, cy, rc = crater
        d = np.hypot(G[:, 0] - cx, G[:, 1] - cy)
        extra += 0.38 * np.exp(-((d - rc) / 0.5) ** 2) - 0.3 * np.exp(-(d / (rc * 0.7)) ** 2)
    H = H.ravel() + extra
    V = np.stack([G[:, 0], G[:, 1], H], 1)
    idx = np.arange(n * n).reshape(n, n)
    F = np.stack([idx[:-1, :-1].ravel(), idx[1:, :-1].ravel(), idx[1:, 1:].ravel(), idx[:-1, 1:].ravel()], 1)
    me = bpy.data.meshes.new("dunas")
    me.from_pydata(V.tolist(), [], F.tolist())
    ob = enlazar(bpy.data.objects.new("dunas", me))
    suavizar(ob)
    ob.data.materials.append(mat_arena())
    return ob


def mat_polvo(densidad):
    m = bpy.data.materials.new("polvo")
    m.use_nodes = True
    nt = m.node_tree
    nt.nodes.remove(nt.nodes["Principled BSDF"])
    vol = nt.nodes.new("ShaderNodeVolumePrincipled")
    vol.inputs["Color"].default_value = (0.55, 0.4, 0.25, 1)
    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = 1.8
    ruido.inputs["Detail"].default_value = 4.0
    rampa = nt.nodes.new("ShaderNodeMapRange")
    rampa.inputs["From Min"].default_value = 0.3
    rampa.inputs["From Max"].default_value = 0.7
    rampa.inputs["To Max"].default_value = densidad
    # se desvanece hacia el borde del elipsoide
    coords = nt.nodes.new("ShaderNodeTexCoord")
    largo = nt.nodes.new("ShaderNodeVectorMath")
    largo.operation = 'LENGTH'
    borde = nt.nodes.new("ShaderNodeMapRange")
    borde.inputs["From Min"].default_value = 1.0
    borde.inputs["From Max"].default_value = 0.4
    mul = nt.nodes.new("ShaderNodeMath")
    mul.operation = 'MULTIPLY'
    nt.links.new(ruido.outputs["Fac"], rampa.inputs["Value"])
    nt.links.new(coords.outputs["Object"], largo.inputs[0])
    nt.links.new(largo.outputs["Value"], borde.inputs["Value"])
    nt.links.new(rampa.outputs["Result"], mul.inputs[0])
    nt.links.new(borde.outputs["Result"], mul.inputs[1])
    nt.links.new(mul.outputs["Value"], vol.inputs["Density"])
    nt.links.new(vol.outputs["Volume"], nt.nodes["Material Output"].inputs["Volume"])
    return m


def polvo(nubes, granos=(), densidad=1.2):
    """Nubes de polvo (volumen) y granos sueltos que saltan."""
    mp = mat_polvo(densidad)
    for c, r, giro in nubes:
        me = bpy.data.meshes.new("nube")
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=1.0)
        bm.to_mesh(me); bm.free()
        me.materials.append(mp)
        ob = enlazar(bpy.data.objects.new("nube", me))
        ob.location = c; ob.scale = r; ob.rotation_euler = [math.radians(g) for g in giro]
    ma = mat_simple("grano", (0.42, 0.29, 0.16, 1), 0.9)
    for centro, rad, cuantos in granos:
        V = []; F = []
        for _ in range(cuantos):
            p = np.array(centro) + RNG.normal(0, 1, 3) * np.array(rad)
            if p[2] < 0.02:
                p[2] = 0.02 + RNG.random() * 0.1
            e = 0.006 + 0.012 * RNG.random()
            b = len(V)
            for dx, dy, dz in ((e, 0, 0), (-e, 0, 0), (0, e, 0), (0, -e, 0), (0, 0, e), (0, 0, -e)):
                V.append(p + (dx, dy, dz))
            F += [(b + 0, b + 2, b + 4), (b + 2, b + 1, b + 4), (b + 1, b + 3, b + 4), (b + 3, b + 0, b + 4),
                  (b + 2, b + 0, b + 5), (b + 1, b + 2, b + 5), (b + 3, b + 1, b + 5), (b + 0, b + 3, b + 5)]
        ob = malla_np("granos", V, F)
        ob.data.materials.append(ma)


def escena_asoma(cuerpo_obs, cual):
    """Dos escenas: 'lomo' (nadando, solo asoma el lomo y deja surco y polvo)
    y 'sale' (saca medio cuerpo en arco)."""
    for o in list(bpy.data.objects):
        if o.name in ("suelo",) or o.name.startswith(("dunas", "nube", "granos")):
            bpy.data.objects.remove(o, do_unlink=True)
    sc = bpy.context.scene
    if cual == "lomo":
        puntos = [(0.4, 4.2, -0.5), (0.1, 2.0, -0.3), (-0.5, -0.5, -0.24), (-0.3, -3.0, -0.26),
                  (0.6, -5.5, -0.4)]
        sal = curvar(cuerpo_obs, puntos)
        dunas(sal, 0.6, rastro=[(0.6, -5.0, 0), (1.4, -8.0, 0), (1.0, -12.0, 0), (-0.5, -16.0, 0)])
        polvo([((0.9, -6.5, 0.5), (0.9, 2.2, 0.55), (0, 0, 8)),
               ((0.4, 4.6, 0.35), (0.9, 0.7, 0.4), (0, 0, 0)),
               ((-0.4, 0.5, 0.45), (0.8, 2.5, 0.35), (0, 0, -6))],
              granos=[((0.4, 4.7, 0.25), (0.5, 0.35, 0.15), 400), ((0.9, -6.0, 0.4), (0.7, 1.5, 0.3), 500)],
              densidad=2.5)
        return sal
    else:
        puntos = [(0.0, 2.6, 1.1), (0.0, 1.9, 2.15), (0.0, 0.8, 2.1), (0.0, 0.0, 0.6),
                  (0.0, -0.5, -0.9), (0.0, -1.5, -2.4), (0.0, -3.0, -3.4)]
        sal = curvar(cuerpo_obs, puntos)
        dunas(sal, 0.4, crater=(0.0, -0.05, 1.05))
        polvo([((0.0, 0.0, 0.5), (1.6, 1.4, 0.7), (0, 0, 0)),
               ((0.0, 1.6, 2.4), (0.6, 0.6, 0.5), (0, 0, 0))],
              granos=[((0.0, 0.3, 1.2), (0.7, 0.6, 0.9), 700), ((0.0, 1.8, 1.4), (0.4, 0.5, 1.0), 300)],
              densidad=2.0)
        return sal


# ------------------------------------------------------------

def main():
    limpiar()
    cuerpo, cuerpo_alta = cuerpo_malla("cavador_cuerpo")
    piel_colores(cuerpo)
    m_piel = mat_color("piel", rough=0.75, escala=60, rugo=0.3)
    m_placa = mat_color("placa", rough=0.55, brillo=0.08, escala=30, rugo=0.4)
    cuerpo.data.materials.append(m_piel)
    obs = [cuerpo]
    obs += placas(m_placa)
    obs.append(pala(m_placa))
    obs.append(snorkels(m_placa))
    obs.append(aletas(m_piel))
    obs.append(peines(m_piel))
    obs.append(timon(m_placa))
    obs.append(mandibula_malla(m_piel))
    obs += ojos_y_boca()
    caras = sum(len(o.data.polygons) for o in obs)
    print("caras en total:", caras)
    import cavador_rig
    rig = cavador_rig.crear_armadura()
    obs += cavador_rig.montar({o.name: o for o in obs}, rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(RAIZ, "blender", "cavador.blend"))
    if "fotos" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        cam = estudio()
        foto(cam, "01_tres_cuartos", (7.5, 9.0, 3.6), (0, 0.4, 0.4))
        p = persona(); p.location = (1.6, -1.0, 0)
        foto(cam, "02_lado", (16, 0.2, 1.6), (0, 0.2, 0.6), lente=45)
        bpy.data.objects.remove(p, do_unlink=True)
        foto(cam, "03_frente", (0.0, 11, 1.1), (0, 0, 0.45))
        foto(cam, "04_arriba", (0.01, 0.2, 18), (0, 0.2, 0), lente=40)
        foto(cam, "05_cabeza", (1.9, 5.6, 1.35), (0, 3.15, 0.5))
        foto(cam, "06_cabeza_abajo", (1.0, 5.0, 0.12), (0, 3.25, 0.25))
        foto(cam, "07_atras", (-4.5, -9.5, 2.6), (0, -1.0, 0.4))
    if "poses" in ARGS:
        banco_poses(rig, obs)
    if "asoma" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        if "fotos" not in ARGS:
            cam = estudio(suelo=False)
        else:
            cam = bpy.context.scene.camera
        respaldo = {o.name: _co(o).copy() for o in obs}
        escena_asoma(obs, "lomo")
        foto(cam, "08_asoma_lomo", (5.5, 7.0, 2.6), (0, -0.5, 0.0))
        foto(cam, "09_asoma_lomo_bajo", (2.2, 5.0, 0.65), (0, -0.5, 0.15), lente=35)
        for o in obs:
            o.data.vertices.foreach_set("co", respaldo[o.name].ravel()); o.data.update()
        escena_asoma(obs, "sale")
        foto(cam, "10_sale_medio_cuerpo", (6.5, 7.5, 1.8), (0, 0.6, 1.3))
        foto(cam, "11_sale_lado", (10.0, 1.0, 1.4), (0, 0.4, 1.0))


def banco_poses(rig, obs):
    """Cada pose dos veces: entera (pose_*) y sin placas ni pala (piel_*),
    que tapan los defectos de la piel."""
    import cavador_rig as CR
    os.makedirs(FOTOS, exist_ok=True)
    cam = bpy.context.scene.camera or estudio()
    sc = bpy.context.scene
    sc.render.resolution_x, sc.render.resolution_y = 960, 640
    duras = [o for o in obs if o.name.startswith(("cavador_placa", "cavador_pala"))]
    for nombre, aplicar in CR.poses():
        CR.descanso(rig)
        aplicar(rig)
        bpy.context.view_layer.update()
        pos, mira = CR.VISTAS[nombre]
        foto(cam, "pose_" + nombre, pos, mira)
        for o in duras:
            o.hide_render = True
        foto(cam, "piel_" + nombre, pos, mira)
        for o in duras:
            o.hide_render = False
    # parpadeo: el ojo derecho de cerca, abierto, a medias y cerrado; sin
    # la pala, que lo tapa casi entero (a propósito: casi no ve)
    sc.render.resolution_x, sc.render.resolution_y = 640, 480
    bpy.data.objects["cavador_pala"].hide_render = True
    for cierre in (0.0, 0.5, 1.0):
        CR.descanso(rig)
        for lado, s in CR.LADOS:
            CR.parpadeo(rig.pose.bones, lado, s, cierre)
        bpy.context.view_layer.update()
        foto(cam, "parpadeo_%d" % round(cierre * 100), (0.95, 3.3, 0.52), (0.43, 3.18, 0.5), lente=70)
    bpy.data.objects["cavador_pala"].hide_render = False
    CR.descanso(rig)
    sc.render.resolution_x, sc.render.resolution_y = 1280, 860


if __name__ == "__main__":
    main()
