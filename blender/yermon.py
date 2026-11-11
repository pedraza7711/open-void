# ============================================================
#  YERMÓN — criatura de manada, del tamaño de un elefante
#
#  Generador reproducible:
#     E:/BLENDER/blender.exe -b --python blender/yermon.py -- [fotos]
#
#  Diseño propio (nada de franquicias): mole lanuda de 3,3 m a la cruz,
#  joroba de grasa sobre los hombros (reserva para el frío y la sequía),
#  hocico abultado tipo saiga (filtra el polvo y templa el aire helado),
#  orejas pequeñas y plegadas, dos cuernos mayores que barren hacia atrás
#  y suben en la punta más dos cuernecillos de frente, cola corta con
#  borla y pies anchos de tres uñas.
#
#  +Y es el frente (en glTF/Godot queda mirando a -Z), Z arriba, suelo z=0.
# ============================================================

import bpy, bmesh, math, os, sys, random
from mathutils import Vector, Quaternion, Matrix, noise

RAIZ = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOTOS = os.path.join(RAIZ, "_fotos_yermon")
ARGS = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []

random.seed(7)


def limpiar():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    for coleccion in (bpy.data.meshes, bpy.data.metaballs, bpy.data.materials,
                      bpy.data.cameras, bpy.data.lights, bpy.data.images, bpy.data.curves):
        for d in list(coleccion):
            coleccion.remove(d)


def enlazar(ob):
    bpy.context.scene.collection.objects.link(ob)
    return ob


# ------------------------------------------------------------
#  CUERPO: campo de distancias (yermon_sdf) -> superficie ->
#  remallado en quads uniformes para que deforme bien con el rig
# ------------------------------------------------------------

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from yermon_sdf import Campo
import yermon_pelo
import yermon_rig


def anatomia(c):
    # --- tronco: cruz alta con joroba, lomo que baja, panza colgona ---
    c.elipse((0, 0.2, 2.25), (0.98, 1.7, 0.9), k=0)
    c.elipse((0, 1.25, 2.3), (0.88, 0.8, 0.98), k=0.35)              # pecho
    c.elipse((0, 0.85, 2.95), (0.6, 0.95, 0.5), (14, 0, 0), k=0.45)  # joroba
    c.elipse((0, -0.05, 1.88), (0.86, 1.35, 0.5), k=0.4)            # panza
    c.elipse((0, -1.3, 2.25), (0.9, 0.9, 0.78), k=0.4)               # grupa
    c.elipse((0, 1.75, 1.9), (0.62, 0.5, 0.62), k=0.3)               # papada del pecho
    # --- cuello corto y cabeza grande ---
    c.cono((0, 1.7, 2.62), (0, 2.35, 2.5), 0.62, 0.5, k=0.25)
    c.elipse((0, 2.45, 2.0), (0.34, 0.4, 0.34), k=0.22)                 # papada de la garganta
    c.elipse((0, 2.72, 2.5), (0.52, 0.5, 0.5), (-10, 0, 0), k=0.16)     # cráneo
    for s in (-1, 1):
        c.elipse((0.38 * s, 3.0, 2.58), (0.13, 0.16, 0.11), k=0.06)    # arco de la ceja
        c.elipse((0.4 * s, 2.92, 2.25), (0.17, 0.3, 0.2), k=0.1)       # mejilla
        # orejas pequeñas y plegadas hacia atrás (poca superficie: pierden poco calor)
        c.elipse((0.55 * s, 2.55, 2.62), (0.07, 0.2, 0.13), (0, -35 * s, 25 * s), k=0.06)
    c.elipse((0, 3.1, 2.35), (0.36, 0.42, 0.32), (-30, 0, 0), k=0.12)   # caña del morro
    c.elipse((0, 3.38, 2.12), (0.33, 0.27, 0.31), (-38, 0, 0), k=0.08)    # nariz abultada
    c.elipse((0, 3.48, 1.9), (0.27, 0.18, 0.22), (-60, 0, 0), k=0.07)   # punta caída
    for s in (-1, 1):  # orificios nasales, hacia delante y abajo
        c.elipse((0.11 * s, 3.57, 1.8), (0.055, 0.075, 0.09), (-40, 0, 0), k=0.02, resta=True)
    # la mandíbula va aparte (mandibula_malla): el labio superior cierra la cara
    c.elipse((0, 3.2, 1.98), (0.25, 0.28, 0.08), (-10, 0, 0), k=0.06)    # paladar / labio superior
    for s in (-1, 1):
        c.elipse((0.45 * s, 2.98, 2.42), (0.05, 0.07, 0.05), k=0.02, resta=True)  # cuenca del ojo
    # --- patas delanteras: columnas con codo atrás ---
    for s in (-1, 1):
        x = 0.6 * s
        c.elipse((x * 0.95, 1.25, 2.05), (0.4, 0.55, 0.65), k=0.25)  # paletilla
        c.cadena([(x, 1.25, 2.0), (x * 1.03, 1.12, 1.25), (x * 1.04, 1.25, 0.45), (x * 1.05, 1.3, 0.12)],
                 [0.44, 0.34, 0.28, 0.3], k=0.15)
        c.elipse((x * 1.05, 1.34, 0.13), (0.33, 0.35, 0.13), k=0.1)  # pie ancho
        c.arrugas((x, 1.22, 0.7), 0.5, (0, 0, 1), 48, 0.006)
    # --- patas traseras: muslo grande, rodilla baja hacia delante ---
    for s in (-1, 1):
        x = 0.6 * s
        c.elipse((x * 0.92, -1.35, 1.95), (0.45, 0.62, 0.7), k=0.25)  # muslo
        c.cadena([(x, -1.4, 2.0), (x * 1.03, -1.1, 1.2), (x * 1.04, -1.38, 0.45), (x * 1.05, -1.34, 0.12)],
                 [0.46, 0.34, 0.27, 0.29], k=0.15)
        c.elipse((x * 1.05, -1.3, 0.13), (0.31, 0.33, 0.13), k=0.1)
        c.arrugas((x, -1.35, 0.7), 0.5, (0, 0, 1), 48, 0.006)
    # --- cola corta, gruesa en la raíz ---
    c.cadena([(0, -2.0, 2.5), (0, -2.45, 2.35), (0, -2.75, 1.95), (0, -2.88, 1.5)],
             [0.3, 0.2, 0.13, 0.09], k=0.15)
    c.arrugas((0, 2.0, 2.5), 0.7, (0, 0.6, 0.8), 30, 0.008)  # pliegues del cuello


def solo_isla_mayor(ob):
    """Quita burbujas sueltas que deja el campo: QuadriFlow exige una sola pieza limpia."""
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
    print("islas quitadas:", [len(i) for i in islas[:-1] if len(i) > 50])
    bmesh.ops.delete(bm, geom=[v for i in islas[:-1] for v in i], context='VERTS')
    bm.to_mesh(ob.data)
    bm.free()


def _ctx(ob):
    return bpy.context.temp_override(object=ob, active_object=ob, selected_objects=[ob],
                                     selected_editable_objects=[ob])


def _campo(h):
    c = Campo((-1.6, -3.3, -0.2), (1.6, 4.0, 3.8), h)
    anatomia(c)
    return c


def cuerpo_malla(nombre, h_baja=0.07, h_alta=0.022):
    """Devuelve (baja, alta). Las dos salen del mismo campo: la baja, en quads
    casi del mismo tamaño, es la que se anima; la alta solo sirve para hornear
    el detalle fino (nariz, pliegues, uñas) en el mapa de normales."""
    alta = _campo(h_alta).malla(nombre + "_alta")
    solo_isla_mayor(alta)
    baja = _campo(h_baja).malla(nombre)
    solo_isla_mayor(baja)
    # relajar la rejilla (surface nets deja escalones) y devolverla a la alta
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
        bpy.ops.object.shade_smooth()
    with _ctx(alta):
        bpy.ops.object.shade_smooth()
    alta.hide_render = True
    alta.hide_set(True)
    print("cuerpo: alta", len(alta.data.polygons), "caras, baja", len(baja.data.polygons))
    return baja, alta


# ------------------------------------------------------------
#  CUERNOS: tubo a lo largo de una curva, con anillos de crecimiento
# ------------------------------------------------------------

def cuerno(nombre, puntos, r0, r1, anillos=18, lados=14):
    bm = bmesh.new()
    pts = [Vector(p) for p in puntos]
    # Catmull-Rom para una curva suave
    muestras = []
    n = 60
    for i in range(n + 1):
        t = i / n * (len(pts) - 1)
        k = min(int(t), len(pts) - 2)
        u = t - k
        p0 = pts[max(k - 1, 0)]; p1 = pts[k]; p2 = pts[k + 1]; p3 = pts[min(k + 2, len(pts) - 1)]
        muestras.append(0.5 * ((2 * p1) + (-p0 + p2) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u +
                               (-p0 + 3 * p1 - 3 * p2 + p3) * u * u * u))
    normal = Vector((0, 0, 1))
    aros = []
    for i, p in enumerate(muestras):
        t = i / n
        tg = (muestras[min(i + 1, n)] - muestras[max(i - 1, 0)]).normalized()
        normal = (normal - tg * normal.dot(tg)).normalized()
        bin_ = tg.cross(normal)
        r = r0 + (r1 - r0) * t ** 0.8
        r *= 1.0 + 0.11 * max(0.0, math.sin(t * anillos * math.pi * 2)) ** 3 * (1 - t) ** 0.7  # rebordes
        aro = []
        for j in range(lados):
            a = j / lados * math.tau
            aplast = 1.0 - 0.18 * (1 - t)  # sección algo ovalada en la base
            aro.append(bm.verts.new(p + (normal * math.cos(a) * aplast + bin_ * math.sin(a)) * r))
        aros.append(aro)
    for i in range(n):
        for j in range(lados):
            bm.faces.new((aros[i][j], aros[i][(j + 1) % lados], aros[i + 1][(j + 1) % lados], aros[i + 1][j]))
    punta = bm.verts.new(muestras[-1] + (muestras[-1] - muestras[-2]).normalized() * r1 * 2)
    for j in range(lados):
        bm.faces.new((aros[-1][j], aros[-1][(j + 1) % lados], punta))
    bm.faces.new(list(reversed(aros[0])))
    me = bpy.data.meshes.new(nombre)
    bm.to_mesh(me)
    bm.free()
    for p in me.polygons:
        p.use_smooth = True
    return enlazar(bpy.data.objects.new(nombre, me))


def mandibula_malla(mat_piel):
    """Mandíbula inferior como pieza propia, más fina que el cuerpo, para que
    la boca abra de verdad; la unión con el cuello queda bajo la barba.
    Dentro de la cabeza, una cavidad oscura que se ve al abrir."""
    c = Campo((-0.5, 2.45, 1.45), (0.5, 3.55, 2.2), 0.026)
    c.elipse((0, 3.05, 1.86), (0.26, 0.36, 0.12), (-8, 0, 0), k=0)        # rama de la mandíbula
    c.elipse((0, 3.3, 1.84), (0.21, 0.13, 0.09), k=0.06)                  # mentón y labio
    c.cono((0, 2.65, 1.98), (0, 2.95, 1.9), 0.17, 0.2, k=0.08)            # hacia la garganta
    c.elipse((0, 3.12, 1.96), (0.17, 0.3, 0.04), k=0.03, resta=True)      # hueco de la lengua
    jaw = c.malla("yermon_mandibula")
    solo_isla_mayor(jaw)
    for p in jaw.data.polygons:
        p.use_smooth = True
    jaw.data.materials.append(mat_piel)
    col = jaw.data.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
    for v in jaw.data.vertices:
        f = _suave(3.05, 3.25, v.co.y)
        rgb = [COLOR_BAJO_PELO[i] * (1 - f) + COLOR_PIEL[i] * f for i in range(3)]
        col.data[v.index].color = (*rgb, 1.0)
    # cavidad: un elipsoide oscuro con las normales hacia dentro
    me = bpy.data.meshes.new("yermon_boca")
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=20, v_segments=12, radius=1.0)
    bmesh.ops.scale(bm, vec=(0.2, 0.3, 0.09), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 3.08, 1.93), verts=bm.verts)
    bmesh.ops.reverse_faces(bm, faces=bm.faces)
    bm.to_mesh(me); bm.free()
    me.materials.append(mat_simple("boca", (0.035, 0.008, 0.008, 1), 0.4))
    boca = enlazar(bpy.data.objects.new("yermon_boca", me))
    return jaw, boca


def casco():
    """Placa de queratina sobre la frente, de la que nacen los cuernos."""
    c = Campo((-0.8, 2.3, 2.5), (0.8, 3.3, 3.3), 0.018)
    c.elipse((0, 2.8, 2.9), (0.5, 0.3, 0.13), (-12, 0, 0), k=0)
    for s in (-1, 1):
        c.elipse((0.42 * s, 2.78, 2.86), (0.18, 0.22, 0.15), (0, 20 * s, 0), k=0.1)
    c.elipse((0, 2.84, 3.02), (0.04, 0.3, 0.05), (-12, 0, 0), k=0.06, resta=True)  # surco central
    c.arrugas((0, 2.8, 2.9), 0.6, (0, 1, 0.2), 70, 0.004)
    ob = c.malla("yermon_casco")
    for p in ob.data.polygons:
        p.use_smooth = True
    return ob


def cuernos():
    obs = [casco()]
    for s in (-1, 1):
        # bajan por los lados de la cara y suben en gancho hacia delante
        obs.append(cuerno("cuerno_%d" % s, [
            (0.42 * s, 2.78, 2.9), (0.72 * s, 2.74, 2.8), (0.9 * s, 2.8, 2.45),
            (0.88 * s, 2.98, 2.12), (0.82 * s, 3.25, 2.05), (0.8 * s, 3.45, 2.3)], 0.2, 0.03, anillos=14))
    return obs


# ------------------------------------------------------------
#  MATERIALES DE REVISIÓN (los del juego se hornean después)
# ------------------------------------------------------------

def mat_pelaje(nombre, color):
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexNoise")
    tex.inputs["Scale"].default_value = 3.0
    tex.inputs["Detail"].default_value = 6.0
    ramp = nt.nodes.new("ShaderNodeValToRGB")
    ramp.color_ramp.elements[0].color = [c * 0.7 for c in color[:3]] + [1]
    ramp.color_ramp.elements[1].color = [min(1, c * 1.2) for c in color[:3]] + [1]
    nt.links.new(tex.outputs["Fac"], ramp.inputs["Fac"])
    nt.links.new(ramp.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    return m


def mat_cuerno():
    """Queratina: oscura en la base, clara y gastada en la punta (por la UV de
    longitud que deja cuerno()) y con vetas a lo largo."""
    m = bpy.data.materials.new("cuerno")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = 6.0
    ruido.inputs["Detail"].default_value = 10.0
    ruido.inputs["Distortion"].default_value = 0.6
    rampa = nt.nodes.new("ShaderNodeValToRGB")
    rampa.color_ramp.elements[0].color = (0.04, 0.028, 0.017, 1)
    rampa.color_ramp.elements[1].color = (0.24, 0.18, 0.11, 1)
    nt.links.new(ruido.outputs["Fac"], rampa.inputs["Fac"])
    nt.links.new(rampa.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.62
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
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.6
    w.node_tree.nodes["Background"].inputs["Strength"].default_value = 0.55
    for nombre, energia, hacia in (("sol", 3.2, (-0.45, -0.55, -0.7)), ("relleno", 0.6, (0.6, 0.4, -0.3))):
        luz = bpy.data.lights.new(nombre, 'SUN')
        luz.energy = energia
        luz.angle = math.radians(6)
        ls = enlazar(bpy.data.objects.new(nombre, luz))
        ls.rotation_euler = Vector(hacia).to_track_quat('-Z', 'Y').to_euler()
    me = bpy.data.meshes.new("suelo")
    me.from_pydata([(-30, -30, 0), (30, -30, 0), (30, 30, 0), (-30, 30, 0)], [], [(0, 1, 2, 3)])
    suelo = enlazar(bpy.data.objects.new("suelo", me))
    suelo.data.materials.append(mat_simple("suelo", (0.25, 0.23, 0.2, 1), 0.95))
    cam = bpy.data.cameras.new("cam")
    cam.lens = 50
    co = enlazar(bpy.data.objects.new("cam", cam))
    sc.camera = co
    return co


def foto(cam, nombre, pos, mira=(0, 0.3, 1.7)):
    cam.location = Vector(pos)
    d = Vector(mira) - cam.location
    cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()
    bpy.context.scene.render.filepath = os.path.join(FOTOS, nombre + ".png")
    bpy.ops.render.render(write_still=True)


COLOR_PELO = (0.16, 0.1, 0.055, 1)
TEXTURAS = os.path.join(RAIZ, "client", "assets", "fauna", "yermon")


def bajo_el_casco(P):
    """El casco tapa la frente: ahí no nace pelo (asomaría atravesándolo)."""
    import numpy as np
    return (P[:, 2] > 2.7) & (P[:, 1] > 2.45) & (P[:, 1] < 3.15) & (np.abs(P[:, 0]) < 0.62)


def _suave(a, b, x):
    t = min(max((x - a) / (b - a), 0.0), 1.0)
    return t * t * (3 - 2 * t)


# colores en lineal (lo que ve el render; en sRGB salen bastante más claros)
COLOR_BAJO_PELO = (0.045, 0.03, 0.018)
COLOR_PIEL = (0.03, 0.024, 0.02)
COLOR_UNAS = (0.018, 0.016, 0.014)


def zonas_de_piel(ob):
    """Color de vértice "Piel": bajo el pelo, hocico desnudo y uñas, con
    transiciones suaves (un material por zona dejaba bordes en escalera)."""
    me = ob.data
    col = me.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
    for v in me.vertices:
        c = v.co
        nariz = max(_suave(3.24, 3.38, c.y), _suave(2.95, 3.1, c.y) * _suave(2.02, 1.9, c.z))
        una = _suave(0.2, 0.1, c.z)
        rgb = [COLOR_BAJO_PELO[i] * (1 - nariz) + COLOR_PIEL[i] * nariz for i in range(3)]
        rgb = [rgb[i] * (1 - una) + COLOR_UNAS[i] * una for i in range(3)]
        col.data[v.index].color = (*rgb, 1.0)
    m = bpy.data.materials.new("piel")
    m.use_nodes = True
    nt = m.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Piel"
    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = 18.0
    ruido.inputs["Detail"].default_value = 8.0
    mezcla = nt.nodes.new("ShaderNodeMix")
    mezcla.data_type = 'RGBA'
    mezcla.blend_type = 'MULTIPLY'
    mezcla.inputs["Factor"].default_value = 0.6
    nt.links.new(attr.outputs["Color"], mezcla.inputs[6])
    nt.links.new(ruido.outputs["Color"], mezcla.inputs[7])
    nt.links.new(mezcla.outputs[2], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.85
    me.materials.clear()
    me.materials.append(m)


def ojos(mat):
    obs = []
    for s in (-1, 1):
        me = bpy.data.meshes.new("ojo_%d" % s)
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=16, v_segments=10, radius=0.05)
        bm.to_mesh(me); bm.free()
        for p in me.polygons:
            p.use_smooth = True
        ob = enlazar(bpy.data.objects.new("yermon_ojo_%d" % s, me))
        ob.location = (0.445 * s, 2.98, 2.42)
        me.materials.append(mat)
        obs.append(ob)
    return obs


VISTAS_PIEL = {
    "cara": ((-1.6, 3.9, 2.55), (-0.44, 2.98, 2.42)),
    "pastar": ((5.5, 6.0, 1.6), (0, 1.8, 1.4)),
    "paso_largo": ((5.5, 0.2, 1.2), (0, 0.0, 1.0)),
    "encabritado": ((5.5, 1.5, 1.6), (0, 1.0, 1.2)),
    "tumbado": ((6.0, 3.0, 2.2), (0, 0.0, 0.8)),
}

VISTAS_POSE = {
    "cara": ((1.9, 4.7, 1.85), (0.1, 3.15, 1.95)),
    "mirar_lado": ((3.5, 9.5, 3.2), (0, 2.0, 2.0)),
    "bramido": ((9.5, 5.5, 2.6), (0, 1.5, 2.2)),
    "paso_largo": ((12.5, 1.0, 2.0), (0, 0.0, 1.5)),
    "encabritado": ((12.5, 1.5, 2.4), (0, 0.3, 1.8)),
    "torcido": ((0.5, 3.0, 13.0), (0, 0.0, 1.8)),
}


def main():
    limpiar()
    cuerpo, cuerpo_alta = cuerpo_malla("yermon_cuerpo")
    mc = mat_cuerno()
    zonas_de_piel(cuerpo)
    duros = cuernos()
    for o in duros:
        o.data.materials.append(mc)
    print("caras cuerpo:", len(cuerpo.data.polygons))
    globos = ojos(mat_simple("ojo", (0.03, 0.02, 0.015, 1), 0.08))
    jaw, boca = mandibula_malla(cuerpo.data.materials[0])
    os.makedirs(TEXTURAS, exist_ok=True)
    mechones = yermon_pelo.textura_mechones(os.path.join(TEXTURAS, "yermon_mechones.png"))
    pelo = yermon_pelo.tarjetas(cuerpo, excluir=bajo_el_casco)
    pelo.data.materials.append(yermon_pelo.material_pelo("pelo", mechones, COLOR_PELO))

    # --- rig y pesos ---
    rig = yermon_rig.crear_armadura()
    yermon_rig.pesar_cuerpo(cuerpo, rig)
    for o in duros:
        yermon_rig.rigido(o, rig, "cabeza")
    for o in globos:
        o.location = (0, 0, 0)  # el ojo pasa a colgar del rig; se reubica abajo
    for o, lado in zip(globos, ("L", "R")):
        o.data.transform(Matrix.Translation((0.445 * (-1 if lado == "L" else 1), 2.98, 2.42)))
        yermon_rig.rigido(o, rig, "ojo." + lado)
    for o in yermon_rig.parpados(rig, cuerpo.data.materials[0]):
        col = o.data.color_attributes.new("Piel", 'FLOAT_COLOR', 'POINT')
        for d in col.data:
            d.color = (*COLOR_BAJO_PELO, 1.0)
    yermon_rig.rigido(boca, rig, "cabeza")
    yermon_rig.pesar_mandibula(jaw, rig)
    yermon_pelo_puntos = (yermon_pelo.TRAMOS + 1) * 2
    yermon_rig.pesar_pelo(pelo, cuerpo, rig, yermon_pelo_puntos)
    if "fotos" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        cam = estudio()
        foto(cam, "01_tres_cuartos", (8.5, 9.5, 3.4))
        foto(cam, "02_lado", (13, 0.3, 2.2))
        foto(cam, "03_frente", (0.0, 13, 2.4))
        foto(cam, "04_atras", (-6, -10, 3.5))
        foto(cam, "05_cabeza", (2.6, 6.2, 2.7), (0, 3.0, 2.2))
    if "poses" in ARGS:
        os.makedirs(FOTOS, exist_ok=True)
        cam = estudio()
        bpy.context.scene.render.resolution_x, bpy.context.scene.render.resolution_y = 960, 640
        for nombre, aplicar in yermon_rig.poses():
            yermon_rig.descanso(rig)
            aplicar(rig)
            bpy.context.view_layer.update()
            vista = VISTAS_POSE.get(nombre, ((8.5, 9.5, 3.4), (0, 0.3, 1.7)))
            foto(cam, "pose_" + nombre, *vista)
            # la misma pose sin pelo: el pelo tapa los defectos de la piel
            pelo.hide_render = True
            foto(cam, "piel_" + nombre, *VISTAS_PIEL.get(nombre, vista))
            pelo.hide_render = False
        yermon_rig.descanso(rig)
    bpy.ops.wm.save_as_mainfile(filepath=os.path.join(RAIZ, "blender", "yermon.blend"))


main()
