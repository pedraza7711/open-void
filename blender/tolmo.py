# ============================================================
#  TOLMO — bestia de cueva que guarda el cofre y lanza piedras
#
#  Generador reproducible, en Blender sin ventana:
#     E:/BLENDER/blender.exe -b --python blender/tolmo.py -- [fotos]
#  o en el Blender abierto por el MCP:
#     TOLMO_ARGS = ["fotos"]; exec(open(ruta).read(), {"__file__": ruta, "TOLMO_ARGS": TOLMO_ARGS})
#
#  Diseño propio (nada de franquicias): mole de unos 10 m erguida, que
#  anda encorvada sobre los nudillos. Cada rasgo sale de vivir a oscuras:
#  - costra de roca en el lomo y los antebrazos: mineral de las goteras que
#    se le pega al dormir (y la camufla entre los derrubios); de ahí arranca
#    las piedras que lanza;
#  - piel gris pálida, sin sol; ojos diminutos bajo una visera de hueso y
#    fosas sensoras que ven el calor, con un brillo débil;
#  - tímpanos grandes en las sienes y un saco en la garganta: caza por eco
#    y su bramido retumba en la cueva;
#  - dos colmillos de sable que cuelgan del maxilar (rasca la roca y abre
#    las vetas), labios que tapan el resto;
#  - sin cola: en un túnel estorba. Antebrazos enormes para lanzar.
#
#  +Y es el frente (en glTF/Godot queda mirando a -Z), Z arriba, suelo z=0.
# ============================================================

import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Matrix, noise

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOTOS = os.path.join(RAIZ, "_fotos_tolmo")
_g = globals()
if _g.get("TOLMO_ARGS") is not None:
    ARGS = list(_g["TOLMO_ARGS"])
else:
    ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import importlib
import yermon_sdf
importlib.reload(yermon_sdf)
from yermon_sdf import Campo

random.seed(11)

# --- puntos clave del esqueleto (los usará también el rig) ---
CADERA = (1.45, -1.6, 3.95)
RODILLA = (1.75, -0.55, 2.3)
TOBILLO = (1.8, -1.55, 0.75)
HOMBRO = (2.25, 1.25, 7.0)
CODO = (3.25, 1.0, 4.35)      # el codo, abierto: un hueco de verdad entre brazo y costado
MUNECA = (3.15, 2.35, 1.35)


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
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


def _lado(p, s):
    return (p[0] * s, p[1], p[2])


# ------------------------------------------------------------
#  CUERPO
# ------------------------------------------------------------

def anatomia(c):
    # --- tronco inclinado hacia delante: grupa baja, hombros enormes ---
    c.elipse((0, -1.6, 4.25), (1.7, 1.45, 1.3), k=0)                    # pelvis
    c.elipse((0, -0.55, 4.7), (1.75, 1.6, 1.55), (-20, 0, 0), k=0.6)    # panza
    c.elipse((0, 0.55, 6.1), (2.05, 1.75, 2.15), (-40, 0, 0), k=0.7)    # tórax
    c.elipse((0, -0.5, 6.35), (1.8, 1.3, 1.5), (-30, 0, 0), k=0.6)      # espalda
    c.elipse((0, 0.75, 7.55), (2.35, 1.45, 1.15), (-22, 0, 0), k=0.7)   # morrillo de los hombros
    for s in (-1, 1):
        c.elipse((0.95 * s, 1.75, 5.85), (1.0, 0.7, 0.95), (-30, 0, 0), k=0.45)   # pectoral
        c.elipse((1.55 * s, 0.2, 5.3), (0.55, 1.2, 1.1), (-30, 0, 0), k=0.5)      # costado
    c.arrugas((0, -0.4, 4.4), 1.9, (0, 0.5, 0.86), 6.0, 0.035)         # pliegues de la panza
    c.arrugas((0, 2.2, 6.6), 1.3, (0, 0.85, -0.5), 9.0, 0.04)          # pliegues del cuello
    c.arrugas((0, 3.0, 5.2), 0.9, (0, 0.2, 1.0), 12.0, 0.025)          # papada del saco
    for s in (-1, 1):
        c.elipse((1.1 * s, 0.2, 7.7), (0.9, 1.4, 0.55), (-25, 0, -15 * s), k=0.5)  # trapecio
        c.elipse((1.0 * s, -1.9, 4.6), (0.85, 0.8, 0.9), k=0.45)               # glúteo
    # --- cuello corto y cabeza hundida entre los hombros ---
    c.cono((0, 1.5, 7.0), (0, 2.75, 6.55), 1.1, 0.92, k=0.5)
    c.elipse((0, 3.05, 6.5), (1.08, 1.1, 0.92), (-10, 0, 0), k=0.35)    # cráneo
    c.elipse((0, 3.58, 7.0), (1.18, 0.68, 0.36), (-18, 0, 0), k=0.22)   # visera de hueso
    for s in (-1, 1):  # ceño: la visera baja hacia el centro sobre los ojos
        c.elipse((0.5 * s, 3.92, 6.86), (0.5, 0.32, 0.17), (-20, -22 * s, 0), k=0.12)
    for s in (-1, 1):  # crestas que salen de la visera hacia la nuca
        c.cono((0.55 * s, 3.3, 7.25), (0.75 * s, 2.3, 7.15), 0.2, 0.08, k=0.15)
    c.cono((0, 3.45, 6.3), (0, 4.42, 6.12), 0.74, 0.46, k=0.3)          # morro que se afila hacia delante
    c.elipse((0, 4.3, 6.12), (0.55, 0.42, 0.42), (-18, 0, 0), k=0.2)     # hocico
    c.cono((0, 3.55, 6.92), (0, 4.62, 6.38), 0.3, 0.2, k=0.22)          # caballete de la nariz
    for s in (-1, 1):
        c.elipse((0.24 * s, 4.66, 6.36), (0.05, 0.13, 0.045), (-25, 0, 18 * s), k=0.02, resta=True)  # ollar en rendija
        c.cono((0.6 * s, 3.3, 6.2), (0.5 * s, 4.25, 6.0), 0.2, 0.12, k=0.18)        # pómulo hasta la comisura
    c.elipse((0, 4.12, 5.97), (0.68, 0.6, 0.17), (-6, 0, 0), k=0.15)    # labio superior, fino, monta sobre la mandíbula
    c.elipse((0, 3.95, 5.84), (0.8, 0.78, 0.07), (-4, 0, 0), k=0.04, resta=True)  # comisura: ahí asoman los dientes
    for s in (-1, 1):
        c.elipse((0.82 * s, 3.45, 6.0), (0.34, 0.55, 0.42), (-15, 0, 0), k=0.2)    # carrillo (masetero)
        c.elipse((0.92 * s, 2.8, 6.5), (0.12, 0.4, 0.42), k=0.05, resta=True)      # tímpano
        c.elipse((0.66 * s, 3.62, 6.62), (0.11, 0.11, 0.09), k=0.03, resta=True)   # cuenca del ojo
        # fosas sensoras: tres por lado bajo la visera, a lo largo del morro
        for i, (x, y, z) in enumerate(((0.42, 4.2, 6.55), (0.55, 4.0, 6.62), (0.3, 4.38, 6.42))):
            c.elipse((x * s, y, z), (0.075, 0.09, 0.07), k=0.025, resta=True)
    c.elipse((0, 3.15, 5.35), (0.78, 0.85, 0.6), k=0.35)                # saco de la garganta
    c.elipse((0, 3.8, 5.72), (0.62, 0.8, 0.13), (-8, 0, 0), k=0.06, resta=True)  # sitio de la mandíbula
    # --- brazos: hombro alto, antebrazo más grueso que el brazo ---
    for s in (-1, 1):
        h, co, m = _lado(HOMBRO, s), _lado(CODO, s), _lado(MUNECA, s)
        c.elipse(_lado((2.0, 1.15, 6.95), s), (1.05, 1.1, 1.0), k=0.5)            # deltoides
        # uniones duras: con uniones suaves el brazo se fundía con el costado y, al moverlo, esa
        # piel hacía membrana (medido con tolmo_estiron.py)
        c.cono(h, co, 0.95, 0.72, k=0.25)
        c.elipse(_lado((3.05, 1.15, 5.6), s), (0.75, 0.8, 1.1), (20, 0, 0), k=0.18)  # bíceps
        c.cono(co, m, 0.75, 0.58, k=0.18)
        c.elipse(_lado((3.25, 1.5, 3.3), s), (0.92, 0.9, 1.3), (-22, 0, 0), k=0.2)   # antebrazo
        c.elipse(_lado((3.55, 1.35, 3.6), s), (0.55, 0.6, 1.0), (-22, 0, -10), k=0.2)   # extensor (fuera)
        c.elipse(_lado((2.9, 1.75, 3.2), s), (0.5, 0.55, 0.95), (-22, 0, 10), k=0.2)    # flexor (dentro)
        c.elipse(_lado((3.3, 0.55, 5.4), s), (0.6, 0.6, 1.05), (15, 0, 0), k=0.2)       # tríceps
        c.arrugas(m, 0.7, (0, 0.4, 0.9), 11.0, 0.03)                                       # muñeca
        c.arrugas(co, 0.9, (0, 0.3, 0.95), 7.0, 0.03)
        # mano en nudillos: palma atrás, tres dedos doblados bajo ella
        c.elipse(_lado((3.15, 2.55, 0.92), s), (0.72, 0.55, 0.62), (-15, 0, 0), k=0.3)
        for dx in (-0.42, 0.0, 0.42):
            x = 3.15 + dx * 1.0
            c.cadena([_lado((x, 2.65, 1.05), s), _lado((x, 3.0, 0.62), s),
                      _lado((x, 2.95, 0.24), s), _lado((x, 2.62, 0.2), s)],
                     [0.25, 0.25, 0.22, 0.17], k=0.08)
            c.elipse(_lado((x, 3.07, 0.6), s), (0.22, 0.17, 0.2), k=0.06)     # nudillo
            c.elipse(_lado((x, 2.98, 0.22), s), (0.2, 0.17, 0.15), k=0.06)    # almohadilla
        # pulgar por dentro, hacia delante
        c.cadena([_lado((2.62, 2.4, 1.15), s), _lado((2.42, 2.85, 0.75), s), _lado((2.45, 3.1, 0.4), s)],
                 [0.24, 0.19, 0.15], k=0.1)
    # --- patas: muslo enorme, rodilla delante, pie ancho de tres dedos ---
    for s in (-1, 1):
        ca, ro, to = _lado(CADERA, s), _lado(RODILLA, s), _lado(TOBILLO, s)
        c.elipse(_lado((1.5, -1.25, 3.4), s), (1.05, 1.25, 1.2), (25, 0, 0), k=0.45)  # muslo
        c.cono(ca, ro, 1.0, 0.72, k=0.35)
        c.cono(ro, to, 0.72, 0.55, k=0.3)
        c.elipse(_lado((1.8, -1.2, 1.4), s), (0.6, 0.62, 0.75), (-30, 0, 0), k=0.3)  # pantorrilla
        c.elipse(_lado((1.82, -1.25, 0.32), s), (0.72, 0.9, 0.36), k=0.3)            # pie
        for dx in (-0.38, 0.0, 0.38):
            c.cadena([_lado((1.82 + dx, -0.8, 0.32), s), _lado((1.82 + dx * 1.2, -0.25, 0.22), s)],
                     [0.24, 0.2], k=0.1)
        c.arrugas(to, 0.8, (0, 0, 1), 9.0, 0.025)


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


def _ctx(ob):
    return bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob],
                                     selected_editable_objects=[ob])


def _campo(h):
    c = Campo((-4.3, -3.0, -0.3), (4.3, 5.3, 9.3), h)
    anatomia(c)
    return c


def cuerpo_malla(nombre, h_baja=0.15, h_alta=0.055):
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
    for o in (baja, alta):
        for p in o.data.polygons:
            p.use_smooth = True
    alta.hide_render = True
    alta.hide_set(True)
    print("cuerpo: alta", len(alta.data.polygons), "caras, baja", len(baja.data.polygons))
    return baja, alta


# ------------------------------------------------------------
#  MANDÍBULA, BOCA, COLMILLOS, UÑAS, OJOS
# ------------------------------------------------------------

def tubo(nombre, puntos, r0, r1, lados=10, n=24, aplast=0.0):
    """Tubo afilado por una curva Catmull-Rom (colmillos, garras)."""
    bm = bmesh.new()
    pts = [Vector(p) for p in puntos]
    muestras = []
    for i in range(n + 1):
        t = i / n * (len(pts) - 1)
        k = min(int(t), len(pts) - 2)
        u = t - k
        p0 = pts[max(k - 1, 0)]; p1 = pts[k]; p2 = pts[k + 1]; p3 = pts[min(k + 2, len(pts) - 1)]
        muestras.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u +
                               (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u))
    normal = Vector((1, 0, 0))
    aros = []
    for i, p in enumerate(muestras):
        t = i / n
        tg = (muestras[min(i + 1, n)] - muestras[max(i - 1, 0)]).normalized()
        normal = (normal - tg * normal.dot(tg)).normalized()
        bin_ = tg.cross(normal)
        r = r0 + (r1 - r0) * t ** 0.9
        aro = [bm.verts.new(p + (normal * math.cos(j / lados * math.tau) * (1 - aplast) +
                                 bin_ * math.sin(j / lados * math.tau)) * r) for j in range(lados)]
        aros.append(aro)
    for i in range(n):
        for j in range(lados):
            bm.faces.new((aros[i][j], aros[i][(j + 1) % lados], aros[i + 1][(j + 1) % lados], aros[i + 1][j]))
    punta = bm.verts.new(muestras[-1] + (muestras[-1] - muestras[-2]).normalized() * max(r1, 0.01) * 2)
    for j in range(lados):
        bm.faces.new((aros[-1][j], aros[-1][(j + 1) % lados], punta))
    bm.faces.new(list(reversed(aros[0])))
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    return enlazar(bpy.data.objects.new(nombre, me))


def mandibula_malla():
    c = Campo((-1.0, 2.6, 5.0), (1.0, 4.9, 6.1), 0.05)
    c.elipse((0, 3.75, 5.58), (0.62, 0.8, 0.25), (-6, 0, 0), k=0)       # rama, recogida bajo el labio
    c.elipse((0, 4.22, 5.58), (0.44, 0.3, 0.22), k=0.12)                # mentón
    for s in (-1, 1):
        c.elipse((0.62 * s, 3.95, 5.6), (0.2, 0.3, 0.2), k=0.1)          # alveolo del colmillo
    c.cono((0, 3.05, 5.75), (0, 3.55, 5.62), 0.38, 0.45, k=0.15)        # hacia la garganta
    c.elipse((0, 3.95, 5.78), (0.42, 0.62, 0.08), k=0.05, resta=True)   # hueco de la lengua
    jaw = c.malla("tolmo_mandibula")
    solo_isla_mayor(jaw)
    for p in jaw.data.polygons:
        p.use_smooth = True
    me = bpy.data.meshes.new("tolmo_boca")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=1.0)
    bmesh.ops.scale(bm, vec=(0.5, 0.75, 0.22), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 3.85, 5.8), verts=bm.verts)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    boca = enlazar(bpy.data.objects.new("tolmo_boca", me))
    return jaw, boca


def colmillos(cuerpo, jaw):
    """Hilera de dientes que asoma por la comisura (arriba hacia abajo y abajo hacia arriba,
    alternados, como una trampa) y dos colmillos de jabalí que salen de la mandíbula hacia
    arriba y afuera. Las raíces se pegan a la piel del labio: el morro cambia al retocarlo."""
    obs = []
    n = 9
    for s in (-1, 1):
        for i in range(n):
            a = math.radians(6 + i * 9.2) * s
            x = 0.7 * math.sin(a)
            y = 3.5 + 1.02 * math.cos(a)
            fuera = Vector((math.sin(a), math.cos(a) * 0.6, 0)).normalized()
            grande = 1.0 + 1.3 * math.exp(-((i - 2) / 0.9) ** 2)       # el canino, el tercero
            largo = 0.26 * grande * (1 - i / (n * 1.6))
            r = 0.062 * grande ** 0.7
            # de arriba
            ok, raiz, nor, _ = cuerpo.closest_point_on_mesh(Vector((x, y, 5.92)))
            raiz = raiz - nor * 0.02 + fuera * 0.02
            obs.append(tubo("diente_s_%d_%d" % (s, i), [raiz, raiz + Vector((0, 0, -largo * 0.55)) + fuera * 0.02,
                                                        raiz + Vector((0, 0, -largo)) + fuera * 0.01],
                            r, 0.008, lados=6, n=5))
            # de abajo, a medio paso
            a2 = math.radians(10.6 + i * 9.2) * s
            x2 = 0.68 * math.sin(a2)
            y2 = 3.5 + 0.98 * math.cos(a2)
            ok, raiz, nor, _ = jaw.closest_point_on_mesh(Vector((x2, y2, 5.78)))
            raiz = raiz - nor * 0.02 + fuera * 0.015
            l2 = largo * 0.8
            obs.append(tubo("diente_i_%d_%d" % (s, i), [raiz, raiz + Vector((0, 0, l2 * 0.55)) + fuera * 0.02,
                                                        raiz + Vector((0, 0, l2)) + fuera * 0.01],
                            r * 0.9, 0.008, lados=6, n=5))
        # colmillo de jabalí: sale del alveolo, sube por fuera del labio y se curva atrás
        obs.append(tubo("colmillo_%d" % s, [(0.62 * s, 3.98, 5.66), (0.8 * s, 4.15, 5.95), (0.97 * s, 4.2, 6.32),
                                             (1.02 * s, 4.02, 6.62), (0.96 * s, 3.85, 6.76)],
                        0.13, 0.025, n=30, aplast=0.2))
    return obs


def garras():
    obs = []
    for s in (-1, 1):
        for i, dx in enumerate((-0.42, 0.0, 0.42)):
            x = 3.15 + dx
            # uña de la mano: sale del dedo doblado hacia atrás y abajo
            obs.append(tubo("garra_mano_%d_%d" % (s, i), [(x * s, 2.7, 0.26), (x * s, 2.38, 0.2), (x * s, 2.18, 0.04)],
                            0.15, 0.02))
        obs.append(tubo("garra_pulgar_%d" % s, [(2.45 * s, 3.12, 0.4), (2.46 * s, 3.32, 0.25), (2.47 * s, 3.38, 0.05)],
                        0.1, 0.02))
        for dx in (-0.38, 0.0, 0.38):
            x = 1.82 + dx * 1.2
            obs.append(tubo("garra_pie_%d_%d" % (s, int(dx * 10)),
                            [(x * s, -0.12, 0.24), (x * s, 0.12, 0.17), (x * s, 0.25, 0.04)], 0.13, 0.03))
    return obs


def pegar_a_la_piel(ob, cuerpo, hondo):
    """Lleva una pieza pequeña a la superficie: el punto más cercano de la piel,
    hundida 'hondo' (las fosas y los ojos se colocan a ojo y el morro cambia)."""
    me = ob.data
    c = sum((v.co for v in me.vertices), Vector()) / len(me.vertices)
    ok, loc, nor, _ = cuerpo.closest_point_on_mesh(c)
    if ok:
        me.transform(Matrix.Translation(loc - nor * hondo - c))


def ojos_y_fosas():
    """Ojos diminutos y negros; en el fondo de cada fosa, un brillo débil."""
    ojos, fosas = [], []
    for s in (-1, 1):
        me = bpy.data.meshes.new("ojo_%d" % s)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.075)
        bmesh.ops.translate(bm, vec=(0.7 * s, 3.8, 6.6), verts=bm.verts)
        bm.to_mesh(me); bm.free()
        ojos.append(enlazar(bpy.data.objects.new("tolmo_ojo_%d" % s, me)))
        for i, (x, y, z) in enumerate(((0.42, 4.2, 6.55), (0.55, 4.0, 6.62), (0.3, 4.38, 6.42))):
            me = bpy.data.meshes.new("fosa_%d_%d" % (s, i))
            bm = bmesh.new()
            bmesh.ops.create_uvsphere(bm, u_segments=8, v_segments=6, radius=0.065)
            bmesh.ops.translate(bm, vec=(x * s * 0.97, y - 0.02, z - 0.01), verts=bm.verts)
            bm.to_mesh(me); bm.free()
            fosas.append(enlazar(bpy.data.objects.new("tolmo_fosa_%d_%d" % (s, i), me)))
    return ojos, fosas


# ------------------------------------------------------------
#  COSTRA DE ROCA: nódulos pegados a la piel
# ------------------------------------------------------------

def _zona_costra(p, n):
    """Tamaño medio del nódulo en este punto (0 = sin costra)."""
    x, y, z = p
    ax = abs(x)
    if (Vector((ax, y, z)) - Vector((0.92, 2.8, 6.5))).length < 1.25:
        return 0.0   # junto al tímpano no: le taparía el oído
    # lomo y morrillo: lo que mira arriba o atrás por encima de la cintura
    if z > 5.2 and y < 2.4 and (n.z > 0.25 or n.y < -0.35) and ax < 2.4:
        return 0.75 * (0.55 + 0.45 * _suave(5.2, 7.5, z))
    # grupa, más rala
    if z > 4.4 and y < -1.2 and n.z > 0.2 and ax < 1.6:
        return 0.32
    # cara externa del antebrazo
    if 2.0 < z < 4.3 and ax > 2.6 and (n.x * (1 if x > 0 else -1) > 0.35 or n.y < -0.4):
        return 0.3
    # nudillos
    if z < 1.25 and y > 2.3 and ax > 1.9:
        return 0.16
    return 0.0


def costra(cuerpo):
    me = cuerpo.data
    candidatos = []
    for v in me.vertices:
        r = _zona_costra(v.co, v.normal)
        if r > 0:
            candidatos.append((v.co.copy(), v.normal.copy(), r))
    random.shuffle(candidatos)
    aceptados = []
    for p, n, r in candidatos:
        r = r * random.uniform(0.55, 1.45)
        if all((p - q).length > (r + rq) * 0.6 for q, _, rq in aceptados):
            aceptados.append((p, n, r))
    # cresta del espinazo: lajas grandes de canto, de la nuca a la grupa (marcan la silueta)
    cresta = []
    for i in range(11):
        t = i / 10
        y = 1.9 - t * 3.7
        ok, loc, nor, _ = cuerpo.ray_cast(Vector((0, y, 12.0)), Vector((0, 0, -1)))
        if ok:
            cresta.append((loc, nor, 0.95 - 0.45 * abs(t - 0.3)))
    aceptados = [a for a in aceptados if all((a[0] - c[0]).length > (a[2] + c[2]) * 0.6 for c in cresta)]
    bm = bmesh.new()
    capa = bm.faces.layers.int.new("laja")
    tinte = []
    centros = []
    piezas = [(p, n, r, False) for (p, n, r) in aceptados] + [(p, n, r, True) for (p, n, r) in cresta]
    for k, (p, n, r, de_cresta) in enumerate(piezas):
        rnd = random.Random(900 + k)
        # laja facetada: envolvente convexa de puntos al azar (roca partida, no un canto rodado)
        pts = []
        for _ in range(rnd.randint(11, 18)):
            u = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
            if u.length < 0.3:
                continue
            u.normalize()
            pts.append(u * rnd.uniform(0.75, 1.0))
        # marco: Z por la normal; Y hacia la cola (las lajas se montan como tejas)
        haciaatras = Vector((0, -1, 0))
        b = (haciaatras - n * haciaatras.dot(n))
        b = b.normalized() if b.length > 1e-3 else n.orthogonal().normalized()
        t = b.cross(n)
        if de_cresta:
            dims = (r * 0.6, r * 1.1, r * 1.3)
            hunde = 0.35
        else:
            dims = (r * rnd.uniform(1.1, 1.45), r * rnd.uniform(1.15, 1.6), r * rnd.uniform(0.75, 1.15))
            hunde = 0.42
        inclina = Matrix.Rotation(math.radians(rnd.uniform(4, 16)), 3, Vector((1, 0, 0)))   # algo hacia atrás
        gira = Matrix.Rotation(math.radians(rnd.uniform(-25, 25)), 3, Vector((0, 0, 1)))
        R = Matrix((t, b, n)).transposed() @ gira @ inclina
        vs = [bm.verts.new(p + R @ Vector((q.x * dims[0], q.y * dims[1], max(q.z, -0.5) * dims[2])) - n * dims[2] * hunde)
              for q in pts]
        res = bmesh.ops.convex_hull(bm, input=vs)
        for v in vs:
            if not v.link_faces:
                bm.verts.remove(v)
        c = rnd.random()
        liquen = 0.14 if rnd.random() < 0.25 else 0.0
        tinte.append((0.7 + 0.55 * c, 0.7 + 0.55 * c + liquen, 0.7 + 0.45 * c))
        for f in res["geom"]:
            if isinstance(f, bmesh.types.BMFace):
                f[capa] = k
        centros.append(p)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    me2 = bpy.data.meshes.new("tolmo_costra")
    bm.to_mesh(me2)
    bm.free()
    for f in me2.polygons:
        f.use_smooth = False
    # cada laja con su tono (algunas con líquen): el material lo multiplica
    laja = me2.attributes["laja"].data
    col = me2.color_attributes.new("Roca", 'FLOAT_COLOR', 'CORNER')
    for f in me2.polygons:
        c = tinte[laja[f.index].value]
        for li in f.loop_indices:
            col.data[li].color = (*c, 1.0)
    ob = enlazar(bpy.data.objects.new("tolmo_costra", me2))
    print("costra:", len(aceptados), "nódulos,", len(me2.polygons), "caras")
    return ob


# ------------------------------------------------------------
#  MATERIALES DE REVISIÓN (colores en lineal)
# ------------------------------------------------------------

COLOR_PIEL = (0.12, 0.125, 0.13)
COLOR_VIENTRE = (0.2, 0.18, 0.165)
COLOR_SACO = (0.2, 0.135, 0.125)
COLOR_TIMPANO = (0.24, 0.16, 0.15)
COLOR_DEDOS = (0.07, 0.068, 0.07)


_rc = random.Random(31)
CICATRICES = []
for _s in (-1, 1):
    for _c in ((2.6, 1.3, 6.4), (3.2, 1.2, 3.8), (1.6, 0.4, 5.6)):
        _p = Vector((_c[0] * _s, _c[1], _c[2]))
        for _j in range(3):
            _o = Vector((_rc.uniform(-0.1, 0.1), _rc.uniform(-0.1, 0.1), _j * 0.18))
            _d = Vector((_rc.uniform(-0.2, 0.2), 0.55, -0.35)) * _rc.uniform(0.8, 1.2)
            CICATRICES.append((_p + _o, _p + _o + _d))


def zonas_de_piel(ob):
    me = ob.data
    col = me.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
    for v in me.vertices:
        x, y, z = v.co
        n = v.normal
        rgb = list(COLOR_PIEL)
        # vientre y cara interna de los brazos más claros (contrasombra)
        vientre = _suave(-0.1, -0.6, n.z) * _suave(1.6, 0.6, abs(x)) * _suave(3.5, 4.5, z)
        rgb = [rgb[i] * (1 - vientre) + COLOR_VIENTRE[i] * vientre for i in range(3)]
        saco = _suave(0.95, 0.55, (Vector((x, y, z)) - Vector((0, 3.25, 5.25))).length)
        rgb = [rgb[i] * (1 - saco) + COLOR_SACO[i] * saco for i in range(3)]
        timp = _suave(0.45, 0.3, (Vector((abs(x), y, z)) - Vector((0.92, 2.8, 6.5))).length)
        rgb = [rgb[i] * (1 - timp) + COLOR_TIMPANO[i] * timp for i in range(3)]
        dedos = _suave(1.2, 0.55, z)
        rgb = [rgb[i] * (1 - dedos) + COLOR_DEDOS[i] * dedos for i in range(3)]
        # el lomo, más oscuro (bajo la costra); manchas grandes y moteado fino
        dorso = _suave(0.0, 0.7, n.z) * _suave(4.8, 7.0, z)
        mancha = noise.noise(Vector((x, y, z)) * 0.7) * 0.32 + noise.noise(Vector((x, y, z)) * 3.1) * 0.12
        k = (1.0 - 0.42 * dorso) * (1.0 + mancha)
        # cicatrices: rayas claras de zarpazos viejos en hombros y antebrazos
        q = Vector((x, y, z))
        for (a0, a1) in CICATRICES:
            ab = a1 - a0
            t = max(0.0, min(1.0, (q - a0).dot(ab) / ab.length_squared))
            dd = (q - (a0 + ab * t)).length
            if dd < 0.07:
                k *= 1.0 + 0.55 * (1 - dd / 0.07) * math.sin(t * math.pi)
        rgb = [min(1.0, c * k) for c in rgb]
        col.data[v.index].color = (*rgb, 1.0)
    m = bpy.data.materials.new("piel")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Piel"
    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = 1.6
    ruido.inputs["Detail"].default_value = 9.0
    rampa = nt.nodes.new("ShaderNodeValToRGB")
    rampa.color_ramp.elements[0].position = 0.38
    rampa.color_ramp.elements[0].color = (0.55, 0.55, 0.6, 1)
    rampa.color_ramp.elements[1].position = 0.62
    rampa.color_ramp.elements[1].color = (1, 1, 1, 1)
    nt.links.new(ruido.outputs["Fac"], rampa.inputs["Fac"])
    mezcla = nt.nodes.new("ShaderNodeMix")
    mezcla.data_type = 'RGBA'
    mezcla.blend_type = 'MULTIPLY'
    mezcla.inputs["Factor"].default_value = 1.0
    nt.links.new(attr.outputs["Color"], mezcla.inputs[6])
    nt.links.new(rampa.outputs["Color"], mezcla.inputs[7])
    nt.links.new(mezcla.outputs[2], bsdf.inputs["Base Color"])
    # arrugas finas en relieve
    tex = nt.nodes.new("ShaderNodeTexVoronoi")
    tex.inputs["Scale"].default_value = 7.0
    tex.feature = 'DISTANCE_TO_EDGE'
    pliegue = nt.nodes.new("ShaderNodeTexNoise")
    pliegue.inputs["Scale"].default_value = 3.0
    pliegue.inputs["Detail"].default_value = 6.0
    pliegue.inputs["Distortion"].default_value = 1.5
    suma = nt.nodes.new("ShaderNodeMath")
    suma.operation = 'ADD'
    nt.links.new(tex.outputs["Distance"], suma.inputs[0])
    nt.links.new(pliegue.outputs["Fac"], suma.inputs[1])
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.55
    bump.inputs["Distance"].default_value = 0.05
    nt.links.new(suma.outputs[0], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.72
    me.materials.clear()
    me.materials.append(m)
    return m


def mat_roca():
    m = bpy.data.materials.new("costra")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = 2.5
    ruido.inputs["Detail"].default_value = 12.0
    rampa = nt.nodes.new("ShaderNodeValToRGB")
    rampa.color_ramp.elements[0].color = (0.035, 0.032, 0.03, 1)
    rampa.color_ramp.elements[1].position = 0.7
    rampa.color_ramp.elements[1].color = (0.16, 0.145, 0.125, 1)
    e = rampa.color_ramp.elements.new(0.82)
    e.color = (0.075, 0.085, 0.06, 1)   # líquen de cueva, a manchas
    e = rampa.color_ramp.elements.new(0.9)
    e.color = (0.14, 0.13, 0.115, 1)
    nt.links.new(ruido.outputs["Fac"], rampa.inputs["Fac"])
    tono = nt.nodes.new("ShaderNodeVertexColor")
    tono.layer_name = "Roca"
    mul = nt.nodes.new("ShaderNodeMix")
    mul.data_type = 'RGBA'
    mul.blend_type = 'MULTIPLY'
    mul.inputs["Factor"].default_value = 1.0
    nt.links.new(rampa.outputs["Color"], mul.inputs[6])
    nt.links.new(tono.outputs["Color"], mul.inputs[7])
    nt.links.new(mul.outputs[2], bsdf.inputs["Base Color"])
    tex = nt.nodes.new("ShaderNodeTexVoronoi")
    tex.inputs["Scale"].default_value = 6.0
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = 0.7
    nt.links.new(tex.outputs["Distance"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], bsdf.inputs["Normal"])
    bsdf.inputs["Roughness"].default_value = 0.92
    return m


def mat_simple(nombre, color, rough=0.5, emite=None, fuerza=0.0):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = color
    b.inputs["Roughness"].default_value = rough
    if emite:
        b.inputs["Emission Color"].default_value = emite
        b.inputs["Emission Strength"].default_value = fuerza
    return m


def mat_hueso():
    m = mat_simple("hueso", (0.42, 0.37, 0.28, 1), 0.45)
    return m


# ------------------------------------------------------------
#  ESTUDIO DE FOTOS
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
    w = bpy.data.worlds.new("mundo") if not sc.world else sc.world
    sc.world = w
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs["Color"].default_value = (0.32, 0.34, 0.38, 1)
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
    for nombre, energia, hacia in (("sol", 3.2, (-0.45, -0.55, -0.7)), ("relleno", 0.6, (0.6, 0.4, -0.3))):
        luz = bpy.data.lights.new(nombre, 'SUN')
        luz.energy = energia
        luz.angle = math.radians(6)
        ls = enlazar(bpy.data.objects.new(nombre, luz))
        ls.rotation_euler = Vector(hacia).to_track_quat('-Z', 'Y').to_euler()
    me = bpy.data.meshes.new("suelo")
    me.from_pydata([(-60, -60, 0), (60, -60, 0), (60, 60, 0), (-60, 60, 0)], [], [(0, 1, 2, 3)])
    suelo = enlazar(bpy.data.objects.new("suelo", me))
    suelo.data.materials.append(mat_simple("suelo", (0.25, 0.23, 0.2, 1), 0.95))
    # piloto de 1,8 m para la escala
    me = bpy.data.meshes.new("piloto")
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, segments=12, radius1=0.25, radius2=0.22, depth=1.55)
    bmesh.ops.translate(bm, vec=(0, 0, 0.775), verts=bm.verts)
    s = bmesh.ops.create_uvsphere(bm, u_segments=12, v_segments=8, radius=0.13)
    bmesh.ops.translate(bm, vec=(0, 0, 1.68), verts=s["verts"])
    bm.to_mesh(me); bm.free()
    pil = enlazar(bpy.data.objects.new("piloto", me))
    pil.location = (7.5, 2.0, 0)
    pil.data.materials.append(mat_simple("piloto", (0.5, 0.18, 0.04, 1), 0.6))
    cam = bpy.data.cameras.new("cam")
    cam.lens = 50
    co = enlazar(bpy.data.objects.new("cam", cam))
    sc.camera = co
    return co


def foto(cam, nombre, pos, mira=(0, 0.8, 4.5)):
    cam.location = Vector(pos)
    d = Vector(mira) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.render.filepath = os.path.join(FOTOS, nombre + ".png")
    bpy.ops.render.render(write_still=True)


# ------------------------------------------------------------

PIEZAS = {}


def piedra_en_la_mano(rig):
    """Para revisar el lanzamiento: un peñasco de 1,3 m entre la palma y el pulgar."""
    pb = rig.pose.bones
    mano, pulgar = pb["mano.R"], pb["pulgar.R"]
    agarre = (mano.tail + pulgar.tail) * 0.5 + (mano.tail - mano.head).normalized() * 0.15
    rnd = random.Random(5)
    bm = bmesh.new()
    for _ in range(18):
        u = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if u.length > 0.3:
            bm.verts.new(u.normalized() * rnd.uniform(0.55, 0.7))
    bmesh.ops.convex_hull(bm, input=list(bm.verts))
    me = bpy.data.meshes.new("piedra_lanzar")
    bm.to_mesh(me); bm.free()
    col = me.color_attributes.new("Roca", 'FLOAT_COLOR', 'CORNER')
    for d in col.data:
        d.color = (0.95, 0.95, 0.9, 1.0)
    me.materials.append(bpy.data.materials["costra"])
    ob = enlazar(bpy.data.objects.new("piedra_lanzar", me))
    ob.location = rig.matrix_world @ agarre
    return ob


def construir():
    limpiar()
    cuerpo, _alta = cuerpo_malla("tolmo_cuerpo")
    piel = zonas_de_piel(cuerpo)
    jaw, boca = mandibula_malla()
    jaw.data.materials.append(piel)
    col = jaw.data.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
    for v in jaw.data.vertices:
        f = _suave(5.7, 5.4, v.co.z)
        rgb = [COLOR_PIEL[i] * (1 - f) + COLOR_VIENTRE[i] * f for i in range(3)]
        if v.co.z > 5.72:
            rgb = [c * 0.55 for c in rgb]        # el borde del labio, oscuro
        col.data[v.index].color = (*rgb, 1.0)
    boca.data.materials.append(mat_simple("boca", (0.05, 0.01, 0.012, 1), 0.4))
    hueso = mat_hueso()
    duros = colmillos(cuerpo, jaw) + garras()
    for o in duros:
        o.data.materials.append(hueso)
    ojos, fosas = ojos_y_fosas()
    m_ojo = mat_simple("ojo", (0.01, 0.01, 0.012, 1), 0.05)
    m_fosa = mat_simple("fosa", (0.05, 0.12, 0.1, 1), 0.3, emite=(0.3, 0.9, 0.7, 1), fuerza=1.5)
    for o in ojos:
        o.data.materials.append(m_ojo)
    for o in fosas:
        o.data.materials.append(m_fosa)
        pegar_a_la_piel(o, cuerpo, 0.015)
    for o in ojos:
        pegar_a_la_piel(o, cuerpo, 0.035)
    cr = costra(cuerpo)
    cr.data.materials.append(mat_roca())
    PIEZAS.update(cuerpo=cuerpo, jaw=jaw, boca=boca, duros=duros, ojos=ojos, fosas=fosas, costra=cr, piel=piel)
    if "poses" in ARGS or "rig" in ARGS:
        import tolmo_rig
        importlib.reload(tolmo_rig)
        PIEZAS["rig"] = tolmo_rig.montar(cuerpo, jaw, boca, duros, ojos, fosas, cr, piel)
    caras = sum(len(o.data.polygons) for o in bpy.data.objects if o.type == 'MESH' and not o.hide_render)
    alto = max((cuerpo.matrix_world @ v.co).z for v in cuerpo.data.vertices)
    alto = max(alto, max(v.co.z for v in cr.data.vertices))
    print("caras totales:", caras, "alto:", round(alto, 2))
    return {"caras": caras, "alto": round(alto, 2), "cuerpo": len(cuerpo.data.polygons),
            "costra": len(cr.data.polygons)}


def main():
    info = construir()
    if "fotos" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        cam = estudio()
        solo = [a[5:].split(",") for a in ARGS if a.startswith("solo=")]
        solo = solo[0] if solo else None
        vistas = [
            ("01_tres_cuartos", (19, 22, 8.5), (0, 0.8, 4.4)),
            ("02_lado", (30, 0.8, 5.0), (0, 0.8, 4.4)),
            ("03_frente", (0.0, 30, 5.5), (0, 0.8, 4.4)),
            ("04_atras", (-14, -24, 10), (0, 0.0, 5.0)),
            ("05_cabeza", (5.5, 11.5, 7.0), (0, 3.6, 6.1)),
            ("06_manos", (8.5, 9.0, 2.2), (2.5, 2.5, 0.9)),
        ]
        for nombre, pos, mira in vistas:
            if solo and not any(nombre.startswith(s) for s in solo):
                continue
            foto(cam, nombre, pos, mira)
    if "poses" in ARGS:
        import tolmo_rig
        os.makedirs(FOTOS, exist_ok=True)
        cam = estudio()
        sc = bpy.context.scene
        sc.render.resolution_x, sc.render.resolution_y = 960, 640
        rig = PIEZAS["rig"]
        solo = [a[5:].split(",") for a in ARGS if a.startswith("solo=")]
        solo = solo[0] if solo else None
        for nombre, aplicar in tolmo_rig.poses():
            if solo and nombre not in solo:
                continue
            tolmo_rig.descanso(rig)
            aplicar(rig)
            bpy.context.view_layer.update()
            vista = tolmo_rig.VISTAS.get(nombre, ((19, 22, 8.5), (0, 0.8, 4.4)))
            piedra = None
            if nombre.startswith("lanzar"):
                piedra = piedra_en_la_mano(rig)
                for extra, pos, mira in (("_lado", (36, -2, 8.0), (0, 0, 7.0)), ("_frente", (4, 36, 8.0), (0, 0, 7.0)),
                                         ("_atras", (-21, -26, 10.0), (0, 0.5, 7.5))):
                    foto(cam, "pose_" + nombre + extra, pos, mira)
            foto(cam, "pose_" + nombre, *vista)
            if "pecho" in ARGS:
                # el pecho de cerca, de frente y desde el lado del brazo que lanza
                PIEZAS["costra"].hide_render = True
                foto(cam, "pecho_" + nombre, (7.5, 13.0, 5.6), (0.6, 1.4, 5.6))
                foto(cam, "pecho2_" + nombre, (-6.0, 13.0, 5.6), (0.6, 1.4, 5.6))
                hombro = rig.pose.bones["humero.R"].head
                foto(cam, "hombro_" + nombre, tuple(hombro + Vector((5.0, 7.5, 2.0))), tuple(hombro))
                foto(cam, "hombro2_" + nombre, tuple(hombro + Vector((7.0, -4.0, 2.5))), tuple(hombro))
                PIEZAS["costra"].hide_render = False
            # sin la costra: tapa los defectos de la piel
            PIEZAS["costra"].hide_render = True
            foto(cam, "piel_" + nombre, *vista)
            PIEZAS["costra"].hide_render = False
            if piedra is not None:
                bpy.data.objects.remove(piedra, do_unlink=True)
        if not solo or "parpadeo" in solo:
            tolmo_rig.descanso(rig)
            for k, c in ((0, 0.0), (50, 0.5), (100, 1.0)):
                for lado, _ in tolmo_rig.LADOS:
                    tolmo_rig.parpadeo(rig.pose.bones, lado, c)
                bpy.context.view_layer.update()
                ojo = PIEZAS["rig"].data.bones["ojo.R"].head_local
                foto(cam, "parpadeo_%d" % k, tuple(ojo + Vector((0.9, 1.9, 0.15))), tuple(ojo))
        tolmo_rig.descanso(rig)
    if bpy.app.background:
        bpy.ops.wm.save_as_mainfile(filepath=os.path.join(RAIZ, "blender", "tolmo.blend"))
    return info


resultado_tolmo = main()
