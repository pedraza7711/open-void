# ============================================================
#  NAVE "NOMAD" - carguero ligero
#
#  Se construye entera por codigo: asi se puede volver a generar,
#  ajustar proporciones sin remodelar a mano, y queda documentado
#  por que cada pieza esta donde esta.
#
#  Convenio:  +Y = morro (adelante)   +Z = arriba
#  Ojo con el costado: con el morro en +Y y el techo en +Z, la mano
#  derecha deja el ESTRIBOR en -X, no en +X. La nave es simetrica y da
#  igual hoy, pero el dia que lleve algo asimetrico -una escotilla, un
#  numero de bastidor- importa.
#  Escala: ~9,7 unidades de largo, las mismas del juego.
#
#  Ejecutar desde Blender:
#      exec(open(r"E:/naves mmo/blender/nave_nomad.py").read())
# ============================================================

import bpy, bmesh, math, random
from mathutils import Vector, Matrix

random.seed(20260908)

NOMBRE_COL = "Nave_Nomad"


# ------------------------------------------------------------
#  Utilidades
# ------------------------------------------------------------

def limpia_coleccion():
    """Borra la nave anterior. Ejecutar el script dos veces no debe
    dejar dos naves superpuestas."""
    esc = bpy.context.scene
    if NOMBRE_COL in bpy.data.collections:
        col = bpy.data.collections[NOMBRE_COL]
        for ob in list(col.objects):
            bpy.data.objects.remove(ob, do_unlink=True)
        bpy.data.collections.remove(col)
    col = bpy.data.collections.new(NOMBRE_COL)
    esc.collection.children.link(col)
    return col


def mat_pbr(nombre, color, metalico=0.0, rugosidad=0.5,
            emision=None, fuerza=0.0, transmision=0.0, ior=1.45):
    """Un Principled BSDF con nombre. Si ya existe se borra y se rehace,
    para no acumular copias .001 al regenerar."""
    if nombre in bpy.data.materials:
        bpy.data.materials.remove(bpy.data.materials[nombre])
    m = bpy.data.materials.new(nombre)
    m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (color[0], color[1], color[2], 1.0)
    b.inputs["Metallic"].default_value = metalico
    b.inputs["Roughness"].default_value = rugosidad
    if "IOR" in b.inputs:
        b.inputs["IOR"].default_value = ior
    if transmision > 0.0 and "Transmission Weight" in b.inputs:
        b.inputs["Transmission Weight"].default_value = transmision
        try:
            m.use_screen_refraction = True
        except AttributeError:
            pass
    if emision is not None:
        b.inputs["Emission Color"].default_value = (emision[0], emision[1], emision[2], 1.0)
        b.inputs["Emission Strength"].default_value = fuerza
    return m


def anade_desgaste(m, escala=9.0, rugosidad_base=0.36, fuerza_relieve=0.35,
                   mancha=0.14):
    """Ruido en la RUGOSIDAD y en el relieve, no en el color.

    Una chapa pintada real no tiene el mismo brillo en cada milimetro: el
    sol la deja mate por zonas y el manipulado la pule por otras. Un
    material de rugosidad constante es lo que da ese aspecto de juguete de
    plastico que tenia la primera pasada, y no se arregla con mas luces.

    El color se ensucia un poco tambien, pero MUY poco: manchar el color
    con ruido grande convierte la pintura en camuflaje."""
    nt = m.node_tree
    b = nt.nodes["Principled BSDF"]
    col_original = b.inputs["Base Color"].default_value[:]

    ruido = nt.nodes.new("ShaderNodeTexNoise")
    ruido.inputs["Scale"].default_value = escala
    ruido.inputs["Detail"].default_value = 10.0
    ruido.inputs["Roughness"].default_value = 0.62
    ruido.location = (-900, 200)

    rampa = nt.nodes.new("ShaderNodeValToRGB")
    rampa.color_ramp.elements[0].position = 0.32
    rampa.color_ramp.elements[1].position = 0.72
    rampa.location = (-700, 200)
    nt.links.new(ruido.outputs["Fac"], rampa.inputs["Fac"])

    mapa = nt.nodes.new("ShaderNodeMapRange")
    mapa.inputs["To Min"].default_value = max(0.04, rugosidad_base - 0.13)
    mapa.inputs["To Max"].default_value = min(1.0, rugosidad_base + 0.22)
    mapa.location = (-480, 200)
    nt.links.new(rampa.outputs["Color"], mapa.inputs["Value"])
    nt.links.new(mapa.outputs["Result"], b.inputs["Roughness"])

    # Relieve: chapa con ondulacion muy fina. Escala mucho mas alta que la
    # del brillo, o el bulto se ve como terreno.
    fino = nt.nodes.new("ShaderNodeTexNoise")
    fino.inputs["Scale"].default_value = escala * 8.0
    fino.inputs["Detail"].default_value = 6.0
    fino.location = (-900, -140)
    bump = nt.nodes.new("ShaderNodeBump")
    bump.inputs["Strength"].default_value = fuerza_relieve
    bump.inputs["Distance"].default_value = 0.006
    bump.location = (-480, -140)
    nt.links.new(fino.outputs["Fac"], bump.inputs["Height"])
    nt.links.new(bump.outputs["Normal"], b.inputs["Normal"])

    if mancha > 0.0:
        grande = nt.nodes.new("ShaderNodeTexNoise")
        grande.inputs["Scale"].default_value = 2.1
        grande.inputs["Detail"].default_value = 4.0
        grande.location = (-900, 520)
        mez = nt.nodes.new("ShaderNodeMix")
        mez.data_type = 'RGBA'
        mez.inputs["Factor"].default_value = mancha
        mez.location = (-480, 520)
        # El ruido entra como FACTOR, asi que `mancha` no es la mezcla sino
        # cuanto se oscurece el extremo sucio. Si el sucio fuese muy oscuro,
        # la pintura acabaria pareciendo camuflaje.
        k = 1.0 - mancha
        mez.inputs[6].default_value = col_original
        mez.inputs[7].default_value = (col_original[0] * k, col_original[1] * k,
                                       col_original[2] * k, 1.0)
        nt.links.new(grande.outputs["Fac"], mez.inputs["Factor"])
        nt.links.new(mez.outputs[2], b.inputs["Base Color"])
    return m


# Paleta unica: TODAS las mallas llevan las mismas ranuras en el mismo
# orden, asi un indice de material significa lo mismo en cualquier pieza
# y las caras se pueden pintar mientras se generan.
IDX_GRIS, IDX_ROJO, IDX_NEGRO, IDX_BLANCO = 0, 1, 2, 3
IDX_CRISTAL, IDX_BRILLO, IDX_ROJO_OSC, IDX_GRIS_OSC = 4, 5, 6, 7


def construye_paleta(desgaste=True):
    """Los ocho materiales de la nave, siempre en el mismo orden.

    Con `desgaste` en falso salen planos, sin los nodos de ruido. Hace
    falta para exportar: ese ruido vive en nodos de Blender y el glTF NO
    los lleva -solo texturas ya cocinadas-. Exportando con los nodos
    puestos, el exportador no sabe que color base poner y la nave entra
    al juego blanca. Se exporta el color liso, que ademas es exactamente
    lo que el juego representa hoy."""

    def gasta(m, escala, rug, relieve, mancha):
        return anade_desgaste(m, escala, rug, relieve, mancha) if desgaste else m

    cristal = mat_pbr("nomad_cristal", (0.05, 0.09, 0.13), 0.0, 0.06,
                      transmision=0.9 if desgaste else 0.0, ior=1.45)
    if not desgaste:
        # Sin refraccion en el juego: cristal oscuro semitransparente, que
        # es lo que Godot dibuja bien y barato.
        b = cristal.node_tree.nodes["Principled BSDF"]
        b.inputs["Base Color"].default_value = (0.05, 0.08, 0.12, 0.42)
        cristal.blend_method = 'BLEND'

    return [
        gasta(mat_pbr("nomad_gris", (0.34, 0.35, 0.375), 0.88, 0.38),
              7.0, 0.38, 0.14, 0.12),
        gasta(mat_pbr("nomad_rojo", (0.30, 0.033, 0.026), 0.55, 0.33),
              9.0, 0.33, 0.14, 0.16),
        mat_pbr("nomad_negro", (0.030, 0.032, 0.036), 0.90, 0.50),
        gasta(mat_pbr("nomad_blanco", (0.60, 0.595, 0.575), 0.50, 0.42),
              10.0, 0.42, 0.12, 0.10),
        cristal,
        mat_pbr("nomad_brillo", (0.05, 0.20, 0.35), 0.0, 0.30,
                emision=(0.22, 0.60, 1.0), fuerza=4.5),
        gasta(mat_pbr("nomad_rojo_osc", (0.145, 0.017, 0.014), 0.60, 0.44),
              12.0, 0.44, 0.14, 0.12),
        gasta(mat_pbr("nomad_gris_osc", (0.085, 0.088, 0.098), 0.90, 0.46),
              13.0, 0.46, 0.20, 0.12),
    ]


class Acum:
    """Acumulador de geometria. Muchas piezas pequenas en una sola malla:
    200 tornillos como 200 objetos hacen el archivo inmanejable, y ademas
    cada objeto cuesta una llamada de dibujo."""

    def __init__(self):
        self.v = []
        self.f = []
        self.m = []

    def anade(self, verts, faces, mat):
        off = len(self.v)
        self.v.extend(verts)
        for cara in faces:
            self.f.append(tuple(i + off for i in cara))
            self.m.append(mat)


def crea_objeto(col, paleta, nombre, ac):
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(ac.v, [], ac.f)
    me.validate(verbose=False)
    for mat in paleta:
        me.materials.append(mat)
    for cara, idx in zip(me.polygons, ac.m):
        cara.material_index = idx
    me.update()
    # Recalcular normales: las caras se generan de corrido y algunas quedan
    # del reves. Blender toma por frontal la de bobinado horario vista desde
    # fuera, y una caja invertida se ve como silueta negra maciza: el mismo
    # fallo que dieron los edificios de las ciudades del juego.
    bm = bmesh.new()
    bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(nombre, me)
    col.objects.link(ob)
    return ob


def bisel(ob, ancho=0.025, seg=2, angulo=40.0):
    """El bisel separa una caja de una pieza de maquinaria: el canto vivo
    no existe en metal real y no engancha ni una luz."""
    m = ob.modifiers.new("Bisel", 'BEVEL')
    m.width = ancho
    m.segments = seg
    m.limit_method = 'ANGLE'
    m.angle_limit = math.radians(angulo)
    return m


def suaviza(ob, angulo=35.0):
    for p in ob.data.polygons:
        p.use_smooth = True
    try:
        mod = ob.modifiers.new("Angulo", 'SMOOTH_BY_ANGLE')
        mod["Input_1"] = math.radians(angulo)
    except Exception:
        pass


# ---- primitivas como datos (verts, faces), no como objetos ----

def d_caja(centro, tam, rot=None):
    hx, hy, hz = tam[0] * 0.5, tam[1] * 0.5, tam[2] * 0.5
    p = [Vector(v) for v in [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, hy, -hz),
                             (-hx, hy, -hz), (-hx, -hy, hz), (hx, -hy, hz),
                             (hx, hy, hz), (-hx, hy, hz)]]
    if rot is not None:
        p = [rot @ v for v in p]
    c = Vector(centro)
    p = [tuple(v + c) for v in p]
    f = [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2),
         (2, 6, 7, 3), (3, 7, 4, 0)]
    return p, f


def d_cilindro(centro, radio, largo, seg=20, eje='Z', rot=None, radio2=None,
               tapa_a=True, tapa_b=True):
    r2 = radio if radio2 is None else radio2
    aro0, aro1 = [], []
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        aro0.append(Vector((radio * math.cos(a), radio * math.sin(a), -largo * 0.5)))
        aro1.append(Vector((r2 * math.cos(a), r2 * math.sin(a), largo * 0.5)))
    base = {'Z': None,
            'Y': Matrix.Rotation(math.radians(90), 4, 'X'),
            'X': Matrix.Rotation(math.radians(90), 4, 'Y')}[eje]
    pts = aro0 + aro1
    if base is not None:
        pts = [base @ v for v in pts]
    if rot is not None:
        pts = [rot @ v for v in pts]
    c = Vector(centro)
    pts = [tuple(v + c) for v in pts]
    f = []
    for i in range(seg):
        j = (i + 1) % seg
        f.append((i, j, seg + j, seg + i))
    if tapa_a:
        f.append(tuple(range(seg - 1, -1, -1)))
    if tapa_b:
        f.append(tuple(range(seg, 2 * seg)))
    return pts, f


def d_toro(centro, radio, grosor, seg=24, seg_g=8, eje='Z', rot=None):
    pts, f = [], []
    base = {'Z': None,
            'Y': Matrix.Rotation(math.radians(90), 4, 'X'),
            'X': Matrix.Rotation(math.radians(90), 4, 'Y')}[eje]
    for i in range(seg):
        a = 2.0 * math.pi * i / seg
        ca, sa = math.cos(a), math.sin(a)
        for j in range(seg_g):
            b = 2.0 * math.pi * j / seg_g
            rr = radio + grosor * math.cos(b)
            pts.append(Vector((rr * ca, rr * sa, grosor * math.sin(b))))
    if base is not None:
        pts = [base @ v for v in pts]
    if rot is not None:
        pts = [rot @ v for v in pts]
    c = Vector(centro)
    pts = [tuple(v + c) for v in pts]
    for i in range(seg):
        i2 = (i + 1) % seg
        for j in range(seg_g):
            j2 = (j + 1) % seg_g
            f.append((i * seg_g + j, i2 * seg_g + j, i2 * seg_g + j2, i * seg_g + j2))
    return pts, f


def rot_hacia(p0, p1):
    """Rotacion que lleva +Z a la direccion p0->p1. Sirve para colocar una
    pieza 'entre estos dos puntos' sin trigonometria a mano."""
    d = Vector(p1) - Vector(p0)
    return d.to_track_quat('Z', 'Y').to_matrix().to_4x4()


def barra(ac, p0, p1, ancho, alto, mat, margen=0.0):
    p0, p1 = Vector(p0), Vector(p1)
    largo = (p1 - p0).length + margen
    ac.anade(*d_caja((p0 + p1) * 0.5, (ancho, alto, largo), rot_hacia(p0, p1)), mat)


def tubo(ac, p0, p1, radio, mat, seg=12):
    p0, p1 = Vector(p0), Vector(p1)
    ac.anade(*d_cilindro((p0 + p1) * 0.5, radio, (p1 - p0).length, seg,
                         'Z', rot_hacia(p0, p1)), mat)


# ------------------------------------------------------------
#  Perfil y extrusion del casco
# ------------------------------------------------------------

def perfil(w, zt, zb, cx=0.30, cz=0.28):
    """Octogono: rectangulo con las cuatro esquinas achaflanadas. Un
    rectangulo puro da una caja de zapatos; el chaflan es lo que hace que
    el bisel posterior enganche la luz en el canto."""
    dx = w * cx
    dz = (zt - zb) * cz
    return [(w, zb + dz), (w, zt - dz), (w - dx, zt), (-w + dx, zt),
            (-w, zt - dz), (-w, zb + dz), (-w + dx, zb), (w - dx, zb)]


LATERAL = (0, 1, 4, 5)
SUPERIOR = (2, 3)
INFERIOR = (6, 7)


def extruye(ac, secciones, pinta, tapa_morro=True, tapa_cola=True,
            mat_morro=IDX_GRIS, mat_cola=IDX_NEGRO):
    anillos = [[(x, y, z) for (x, z) in pts] for (y, pts) in secciones]
    n = len(anillos[0])
    base = len(ac.v)
    for a in anillos:
        ac.v.extend(a)
    for i in range(len(anillos) - 1):
        r0, r1 = base + i * n, base + (i + 1) * n
        for j in range(n):
            k = (j + 1) % n
            ac.f.append((r0 + j, r0 + k, r1 + k, r1 + j))
            ac.m.append(pinta(i, j))
    if tapa_morro:
        ult = base + (len(anillos) - 1) * n
        ac.f.append(tuple(ult + j for j in range(n)))
        ac.m.append(mat_morro)
    if tapa_cola:
        ac.f.append(tuple(base + j for j in range(n)))
        ac.m.append(mat_cola)


# ------------------------------------------------------------
#  CASCO
#
#  Silueta de carguero: ancho, chato y con el morro bajo. La referencia
#  es un ladrillo aerodinamizado, no un caza; lo que le da caracter es
#  que la manga maxima esta MUY adelantada (y=+0.2 de 9,7 de largo).
# ------------------------------------------------------------

SECCIONES = [
    (-4.55, 1.50, 0.62, -0.46),
    (-4.00, 1.72, 0.78, -0.60),
    (-2.90, 2.06, 0.86, -0.70),
    (-1.40, 2.40, 0.90, -0.76),
    (0.20, 2.46, 0.88, -0.78),
    (1.60, 2.22, 0.80, -0.72),
    (3.00, 1.76, 0.66, -0.62),
    (3.90, 1.26, 0.52, -0.48),
    (4.60, 0.72, 0.34, -0.30),
    (5.10, 0.30, 0.16, -0.14),
]


def medidas(y):
    """(semimanga, techo, quilla) del casco a una Y dada, interpolando
    entre secciones. Todo lo que se pega encima -paneles, greebles,
    antenas- necesita saber donde esta la superficie; a ojo se acaba
    con piezas flotando o hundidas."""
    if y <= SECCIONES[0][0]:
        s = SECCIONES[0]
        return s[1], s[2], s[3]
    if y >= SECCIONES[-1][0]:
        s = SECCIONES[-1]
        return s[1], s[2], s[3]
    for a, b in zip(SECCIONES, SECCIONES[1:]):
        if a[0] <= y <= b[0]:
            t = (y - a[0]) / (b[0] - a[0])
            return (a[1] + (b[1] - a[1]) * t,
                    a[2] + (b[2] - a[2]) * t,
                    a[3] + (b[3] - a[3]) * t)
    return SECCIONES[-1][1], SECCIONES[-1][2], SECCIONES[-1][3]


# Aristas del octogono, por si hace falta nombrarlas: la 0 es el costado
# de estribor, la 4 el de babor, la 2 el lomo y la 6 la panza. Las impares
# son los chaflanes.
CARA_ESTRIBOR, CARA_LOMO, CARA_BABOR, CARA_PANZA = 0, 2, 4, 6


def punto_perfil(y, arista, t, cx=0.30, cz=0.28):
    """Punto EXACTO de la superficie del casco y su normal hacia fuera.

    Existe porque la primera version colocaba los remaches en x = +-w, o
    sea en la manga maxima, a una altura donde la chapa ya se ha metido
    hacia dentro por el chaflan: quedaban flotando al lado del fuselaje
    sin tocarlo. La seccion es un octogono, no un rectangulo, y la unica
    manera honesta de pegar algo encima es preguntarle al mismo perfil
    con el que se genero el casco."""
    w, zt, zb = medidas(y)
    pf = perfil(w, zt, zb, cx, cz)
    p0 = pf[arista % 8]
    p1 = pf[(arista + 1) % 8]
    px = p0[0] + (p1[0] - p0[0]) * t
    pz = p0[1] + (p1[1] - p0[1]) * t
    dx, dz = p1[0] - p0[0], p1[1] - p0[1]
    largo = math.hypot(dx, dz) or 1.0
    # El perfil se recorre en sentido antihorario en el plano (x, z), asi
    # que la normal exterior de una arista es (dz, -dx).
    n = Vector((dz / largo, 0.0, -dx / largo))
    return Vector((px, y, pz)), n


def pinta_casco(i, j):
    if j in INFERIOR:
        return IDX_NEGRO
    if j in SUPERIOR:
        return IDX_ROJO if 1 <= i <= 6 else IDX_GRIS
    if j in (1, 4):
        if i == 6:
            return IDX_BLANCO
        if 2 <= i <= 5:
            return IDX_ROJO
    return IDX_GRIS


def construye_casco(col, paleta):
    ac = Acum()
    secs = [(y, perfil(w, zt, zb)) for (y, w, zt, zb) in SECCIONES]
    extruye(ac, secs, pinta_casco)

    # Quilla: una viga corrida por debajo. Da fondo a la silueta de perfil,
    # que sin ella es una tabla.
    ac.anade(*d_caja((0.0, -0.6, -0.90), (1.9, 6.2, 0.34)), IDX_GRIS_OSC)
    ac.anade(*d_caja((0.0, -0.6, -1.03), (1.35, 5.6, 0.20)), IDX_NEGRO)

    # Bodega: dos portones largos, hundidos, con su junta central.
    for sx in (-1, 1):
        ac.anade(*d_caja((sx * 0.95, -0.4, -0.86), (0.78, 3.4, 0.12)), IDX_GRIS)
        ac.anade(*d_caja((sx * 0.95, -0.4, -0.93), (0.66, 3.2, 0.06)), IDX_NEGRO)

    ob = crea_objeto(col, paleta, "Casco", ac)
    bisel(ob, 0.035, 2, 35.0)
    return ob


# ------------------------------------------------------------
#  CABINA
#
#  Cristal aparte del marco: si el marco fuese del mismo objeto habria
#  que decidir por cara que material lleva, y el cristal necesita
#  refraccion, que es ajuste de material, no de cara.
# ------------------------------------------------------------

CABINA = [
    (1.45, 1.42, 1.16, 0.30),
    (2.30, 1.38, 1.14, 0.10),
    (3.15, 1.24, 0.98, 0.00),
    (3.95, 0.94, 0.70, 0.00),
    (4.45, 0.52, 0.40, 0.05),
]


def construye_cabina(col, paleta):
    ac = Acum()
    secs = [(y, perfil(w, zt, zb, 0.34, 0.30)) for (y, w, zt, zb) in CABINA]
    extruye(ac, secs, lambda i, j: IDX_CRISTAL,
            mat_morro=IDX_CRISTAL, mat_cola=IDX_CRISTAL)
    ob = crea_objeto(col, paleta, "Cristal", ac)
    bisel(ob, 0.02, 1, 40.0)

    # --- marco y montantes ---
    ac = Acum()
    puntos = [(y, perfil(w, zt, zb, 0.34, 0.30)) for (y, w, zt, zb) in CABINA]
    for k in (2, 3, 4, 5):  # techo y hombros del octogono
        for a, b in zip(puntos, puntos[1:]):
            p0 = (a[1][k][0], a[0], a[1][k][1])
            p1 = (b[1][k][0], b[0], b[1][k][1])
            barra(ac, p0, p1, 0.075, 0.075, IDX_GRIS_OSC, margen=0.04)
    # Costilla transversal a media cabina: es lo que hace que se lea como
    # un parabrisas de dos piezas y no como una burbuja.
    y = CABINA[2][0]
    w, zt, zb = CABINA[2][1], CABINA[2][2], CABINA[2][3]
    pf = perfil(w, zt, zb, 0.34, 0.30)
    for k in (2, 3, 4, 5, 0, 1):
        k2 = (k + 1) % 8
        barra(ac, (pf[k][0], y, pf[k][1]), (pf[k2][0], y, pf[k2][1]),
              0.07, 0.07, IDX_GRIS_OSC, margen=0.02)
    # Visera sobre el parabrisas: corta el reflejo del sol y da sombra
    # dura sobre el cristal, que es lo que lo hace parecer cristal.
    ac.anade(*d_caja((0.0, 1.55, 1.22), (2.55, 0.55, 0.14)), IDX_ROJO)
    ac.anade(*d_caja((0.0, 1.32, 1.10), (2.30, 0.26, 0.20)), IDX_GRIS_OSC)
    ob2 = crea_objeto(col, paleta, "Marco_Cabina", ac)
    bisel(ob2, 0.012, 2, 40.0)

    # --- interior: dos asientos y una consola ---
    ac = Acum()
    ac.anade(*d_caja((0.0, 2.7, 0.32), (2.2, 2.0, 0.10)), IDX_NEGRO)
    for sx in (-1, 1):
        ac.anade(*d_caja((sx * 0.55, 2.55, 0.52), (0.50, 0.50, 0.14)), IDX_GRIS_OSC)
        ac.anade(*d_caja((sx * 0.55, 2.32, 0.78), (0.50, 0.12, 0.60),
                         Matrix.Rotation(math.radians(-12), 4, 'X')), IDX_GRIS_OSC)
    ac.anade(*d_caja((0.0, 3.35, 0.55), (1.5, 0.55, 0.22),
                     Matrix.Rotation(math.radians(25), 4, 'X')), IDX_NEGRO)
    ac.anade(*d_caja((0.0, 3.34, 0.63), (1.2, 0.42, 0.02),
                     Matrix.Rotation(math.radians(25), 4, 'X')), IDX_BRILLO)
    ob3 = crea_objeto(col, paleta, "Cabina_Interior", ac)
    return [ob, ob2, ob3]


# ------------------------------------------------------------
#  TORRETA DORSAL
# ------------------------------------------------------------

def construye_torreta(col, paleta):
    ac = Acum()
    y0, z0 = 0.10, 0.80
    ac.anade(*d_cilindro((0, y0, z0 + 0.09), 1.16, 0.20, 32), IDX_GRIS)
    ac.anade(*d_toro((0, y0, z0 + 0.19), 1.10, 0.07, 40, 8), IDX_GRIS_OSC)
    # Cupula: esfera achatada hecha por aros, mas barata que una UV sphere
    # y con el numero de anillos que hace falta y no mas.
    aros = []
    for k in range(7):
        t = k / 6.0
        r = 0.98 * math.cos(t * math.pi * 0.5)
        h = 0.42 * math.sin(t * math.pi * 0.5)
        aros.append((r, z0 + 0.18 + h))
    seg = 32
    base = len(ac.v)
    for (r, z) in aros:
        for i in range(seg):
            a = 2 * math.pi * i / seg
            ac.v.append((r * math.cos(a), y0 + r * math.sin(a), z))
    for k in range(len(aros) - 1):
        r0, r1 = base + k * seg, base + (k + 1) * seg
        for i in range(seg):
            j = (i + 1) % seg
            ac.f.append((r0 + i, r0 + j, r1 + j, r1 + i))
            ac.m.append(IDX_ROJO if k < 4 else IDX_ROJO_OSC)
    ac.anade(*d_cilindro((0, y0, z0 + 0.60), 0.42, 0.10, 24), IDX_GRIS_OSC)
    # Tornilleria del anillo: 12 pernos. Detalle barato que da escala.
    for i in range(12):
        a = 2 * math.pi * i / 12
        ac.anade(*d_cilindro((1.05 * math.cos(a), y0 + 1.05 * math.sin(a), z0 + 0.20),
                             0.055, 0.08, 8), IDX_GRIS_OSC)
    ob = crea_objeto(col, paleta, "Torreta", ac)
    suaviza(ob, 40.0)
    return ob


# ------------------------------------------------------------
#  MOTORES
#
#  Cuatro gondolas sobre brazos articulados, como en la referencia: el
#  brazo tiene codo con charnela visible, de modo que se lee como algo
#  que gira para el aterrizaje y no como un puntal soldado.
# ------------------------------------------------------------

def construye_motor(ac, raiz, centro, radio, largo, alza):
    raiz, centro = Vector(raiz), Vector(centro)
    codo = raiz + (centro - raiz) * 0.52 + Vector((0, 0, alza))
    ancla = centro + (codo - centro).normalized() * (radio * 0.85)

    barra(ac, raiz, codo, 0.62, 0.46, IDX_GRIS, margen=0.34)
    barra(ac, codo, ancla, 0.46, 0.36, IDX_GRIS_OSC, margen=0.12)
    ac.anade(*d_cilindro(codo, 0.29, 0.74, 20, 'X'), IDX_GRIS_OSC)
    ac.anade(*d_cilindro(codo, 0.12, 0.82, 12, 'X'), IDX_NEGRO)
    ac.anade(*d_cilindro(codo, 0.20, 0.80, 16, 'X'), IDX_ROJO_OSC)
    # Pistones del brazo: dos tubos finos en paralelo al primer tramo.
    d = (codo - raiz).normalized()
    lat = d.cross(Vector((0, 0, 1))).normalized() * 0.20
    for s in (-1, 1):
        tubo(ac, raiz + lat * s + Vector((0, 0, 0.10)),
             codo + lat * s * 0.7, 0.055, IDX_GRIS_OSC, 10)

    cy = centro.y
    # Cuerpo
    ac.anade(*d_cilindro(centro, radio, largo, 28, 'Y'), IDX_GRIS)
    # Toma de aire delantera: labio, hueco negro y cono central.
    yf = cy + largo * 0.5
    ac.anade(*d_toro((centro.x, yf, centro.z), radio * 0.97, 0.07, 32, 8, 'Y'), IDX_GRIS_OSC)
    ac.anade(*d_cilindro((centro.x, yf - 0.16, centro.z), radio * 0.80, 0.30, 24, 'Y'), IDX_NEGRO)
    ac.anade(*d_cilindro((centro.x, yf - 0.24, centro.z), radio * 0.30, 0.34, 16, 'Y',
                         radio2=0.02), IDX_GRIS_OSC)
    # Bandas de pintura: rojo-blanco-rojo, como en la referencia.
    ac.anade(*d_cilindro((centro.x, cy + largo * 0.20, centro.z), radio * 1.04, 0.30, 28, 'Y'), IDX_ROJO)
    ac.anade(*d_cilindro((centro.x, cy + largo * 0.02, centro.z), radio * 1.05, 0.12, 28, 'Y'), IDX_BLANCO)
    ac.anade(*d_cilindro((centro.x, cy - largo * 0.16, centro.z), radio * 1.04, 0.26, 28, 'Y'), IDX_ROJO)
    # Tobera
    yb = cy - largo * 0.5
    ac.anade(*d_cilindro((centro.x, yb - 0.16, centro.z), radio * 1.0, 0.34, 28, 'Y',
                         radio2=radio * 0.74), IDX_GRIS_OSC)
    ac.anade(*d_cilindro((centro.x, yb - 0.14, centro.z), radio * 0.68, 0.44, 24, 'Y'), IDX_NEGRO)
    ac.anade(*d_cilindro((centro.x, yb - 0.20, centro.z), radio * 0.56, 0.34, 24, 'Y',
                         radio2=radio * 0.16), IDX_BRILLO)
    # Aletas y cajetines
    for ang in (0.0, math.pi):
        ux, uz = math.cos(ang), math.sin(ang)
        ac.anade(*d_caja((centro.x, cy - largo * 0.28, centro.z + radio * 1.05 * (1 if ang == 0 else -1)),
                         (0.10, 0.9, 0.34)), IDX_GRIS_OSC)
    ac.anade(*d_caja((centro.x, cy + 0.15, centro.z + radio * 0.98), (0.34, 0.62, 0.14)), IDX_GRIS_OSC)
    ac.anade(*d_caja((centro.x + radio * 0.9, cy - 0.35, centro.z + radio * 0.5),
                     (0.16, 0.5, 0.24)), IDX_NEGRO)


def construye_motores(col, paleta):
    ac = Acum()
    # Mas cerca del casco y mas bajos que en la primera pasada: colgados
    # lejos parecian dos globos atados con un alambre. La referencia los
    # tiene practicamente pegados al costado.
    for sx in (-1, 1):
        construye_motor(ac, (sx * 2.10, -1.00, 0.40), (sx * 3.05, -0.85, 1.02),
                        0.44, 2.20, 0.22)
        construye_motor(ac, (sx * 2.15, -2.30, -0.28), (sx * 3.20, -2.35, -0.92),
                        0.50, 2.50, -0.18)
    ob = crea_objeto(col, paleta, "Motores", ac)
    bisel(ob, 0.02, 2, 40.0)
    suaviza(ob, 32.0)
    return ob


# ------------------------------------------------------------
#  ESTRUCTURA LATERAL
# ------------------------------------------------------------

def construye_costados(col, paleta):
    ac = Acum()
    for sx in (-1, 1):
        # Cajon lateral donde nacen los brazos de los motores. Sin el, los
        # brazos parecen pegados al casco con cola.
        ac.anade(*d_caja((sx * 2.42, -0.55, 0.02), (0.60, 3.60, 0.86)), IDX_GRIS)
        ac.anade(*d_caja((sx * 2.74, -0.55, 0.02), (0.10, 3.20, 0.52)), IDX_ROJO)
        ac.anade(*d_caja((sx * 2.45, -1.05, 0.50), (0.66, 0.90, 0.22)), IDX_GRIS_OSC)
        ac.anade(*d_caja((sx * 2.45, -2.35, -0.32), (0.66, 0.80, 0.22)), IDX_GRIS_OSC)
        # Aleta corta de proa: rompe la lateral larga y da direccion.
        ac.anade(*d_caja((sx * 2.20, 1.90, -0.20), (0.90, 1.30, 0.16),
                         Matrix.Rotation(math.radians(14 * sx), 4, 'Y')), IDX_GRIS)
        # Radiadores: rejilla de laminas, uno por banda.
        for k in range(7):
            ac.anade(*d_caja((sx * 2.60, 0.60 - k * 0.19, 0.30), (0.24, 0.10, 0.30)),
                     IDX_NEGRO)
    ob = crea_objeto(col, paleta, "Costados", ac)
    bisel(ob, 0.03, 2, 40.0)
    return ob


# ------------------------------------------------------------
#  DETALLE FINO
#
#  Es lo que distingue "una nave" de "un boceto de nave": juntas de
#  panel, tornilleria, rejillas, antenas y propulsores de maniobra. Va
#  todo en una sola malla por coste.
# ------------------------------------------------------------

def zona_libre(x, y):
    """Ni encima de la cabina ni de la torreta: un greeble ahi se ve como
    un error, no como detalle."""
    if 1.25 <= y <= 4.60 and abs(x) <= 1.60:
        return False
    if math.hypot(x, y - 0.10) <= 1.35:
        return False
    return True


def construye_detalles(col, paleta):
    ac = Acum()

    # --- juntas de panel en el lomo ---
    for y in (-3.6, -2.6, -1.7, 1.05, 2.4, 3.4, 4.15):
        w, zt, zb = medidas(y)
        ac.anade(*d_caja((0.0, y, zt + 0.005), (w * 1.30, 0.045, 0.030)), IDX_GRIS_OSC)
    for x in (-1.55, 1.55):
        ac.anade(*d_caja((x, -2.6, medidas(-2.6)[1] + 0.005), (0.045, 3.4, 0.030)),
                 IDX_GRIS_OSC)

    # --- placas hundidas ---
    # Contrapeso a los greebles: si todo el detalle SOBRESALE, la nave se
    # cubre de pegotes. Lo que da sensacion de chapa montada es que parte
    # del detalle este RECORTADO hacia dentro.
    placas = [(-3.75, 1.05, 1.50), (-2.20, 1.30, 1.10), (2.05, 0.95, 0.95),
              (-1.10, 0.85, 0.70), (3.35, 0.55, 0.60)]
    for (y, ancho, largo) in placas:
        w, zt, zb = medidas(y)
        if not zona_libre(0.0, y):
            continue
        ac.anade(*d_caja((0.0, y, zt - 0.035), (ancho * 2.0, largo, 0.07)), IDX_GRIS_OSC)
        ac.anade(*d_caja((0.0, y, zt + 0.004), (ancho * 2.0 + 0.09, largo + 0.09, 0.028)),
                 IDX_GRIS)

    # --- greebles del lomo ---
    for _ in range(130):
        y = random.uniform(-4.2, 4.5)
        w, zt, zb = medidas(y)
        x = random.uniform(-w * 0.66, w * 0.66)
        if not zona_libre(x, y):
            continue
        sx_ = random.uniform(0.06, 0.34)
        sy_ = random.uniform(0.07, 0.48)
        sz_ = random.uniform(0.025, 0.12)
        mat = random.choice([IDX_GRIS_OSC, IDX_GRIS_OSC, IDX_NEGRO, IDX_GRIS, IDX_ROJO_OSC])
        ac.anade(*d_caja((x, y, zt + sz_ * 0.4), (sx_, sy_, sz_),
                         Matrix.Rotation(random.uniform(-0.05, 0.05), 4, 'Z')), mat)

    # --- greebles y tornillos en los costados ---
    # Todo por `punto_perfil`, y HUNDIDOS un poco: si la pieza se apoya
    # justo en la superficie, el bisel del casco deja una rendija de luz
    # por debajo y vuelve a parecer que flota.
    for arista in (CARA_ESTRIBOR, CARA_BABOR):
        for _ in range(26):
            y = random.uniform(-4.0, 3.2)
            p, n = punto_perfil(y, arista, random.uniform(0.18, 0.82))
            fondo = random.uniform(0.05, 0.13)
            ac.anade(*d_caja(p - n * (fondo * 0.35),
                             (fondo, random.uniform(0.12, 0.60),
                              random.uniform(0.06, 0.26))),
                     random.choice([IDX_GRIS_OSC, IDX_NEGRO]))
        for k in range(16):
            y = -3.9 + k * 0.46
            p, n = punto_perfil(y, arista, 0.74)
            ac.anade(*d_cilindro(p - n * 0.015, 0.035, 0.07, 8, 'X'), IDX_GRIS_OSC)
        # Remaches tambien en el chaflan del hombro, que es donde mas se
        # ven en un plano de tres cuartos.
        for k in range(12):
            y = -3.4 + k * 0.58
            hombro = 1 if arista == CARA_ESTRIBOR else 3
            p, n = punto_perfil(y, hombro, 0.5)
            ac.anade(*d_cilindro(p - n * 0.012, 0.030, 0.06, 8, 'Z',
                                 rot=n.to_track_quat('Z', 'Y').to_matrix().to_4x4()),
                     IDX_GRIS_OSC)

    # --- rejillas de escape traseras ---
    for sx in (-1, 1):
        for k in range(5):
            ac.anade(*d_caja((sx * 0.55, -4.58, 0.34 - k * 0.16), (0.72, 0.10, 0.09)),
                     IDX_NEGRO)
    # Propulsores principales del casco, pequenos: la nave no cuelga solo
    # de las gondolas.
    for sx in (-1, 1):
        ac.anade(*d_cilindro((sx * 0.95, -4.62, -0.16), 0.30, 0.30, 20, 'Y'), IDX_GRIS_OSC)
        ac.anade(*d_cilindro((sx * 0.95, -4.70, -0.16), 0.22, 0.20, 20, 'Y', radio2=0.06), IDX_BRILLO)

    # --- propulsores de maniobra: cuatro pares, en proa y popa ---
    for (x, y, z) in [(1.30, 3.55, 0.30), (-1.30, 3.55, 0.30),
                      (1.95, -3.30, 0.40), (-1.95, -3.30, 0.40)]:
        w, zt, zb = medidas(y)
        ac.anade(*d_caja((x, y, z), (0.30, 0.34, 0.26)), IDX_GRIS_OSC)
        ac.anade(*d_cilindro((x, y, z + 0.14), 0.09, 0.06, 12), IDX_NEGRO)

    # --- antenas, sensor y luces de navegacion ---
    tubo(ac, (0.55, -3.95, medidas(-3.95)[1]), (0.62, -4.25, 1.55), 0.035, IDX_GRIS_OSC, 8)
    tubo(ac, (-0.55, -3.95, medidas(-3.95)[1]), (-0.62, -4.25, 1.30), 0.030, IDX_GRIS_OSC, 8)
    ac.anade(*d_cilindro((0.0, 1.15, medidas(1.15)[2] - 0.10), 0.26, 0.22, 20), IDX_GRIS_OSC)
    ac.anade(*d_cilindro((0.0, 1.15, medidas(1.15)[2] - 0.22), 0.20, 0.06, 20), IDX_NEGRO)
    for (x, y, col_mat) in [(2.78, 0.9, IDX_ROJO), (-2.78, 0.9, IDX_BRILLO)]:
        ac.anade(*d_cilindro((x, y, 0.30), 0.075, 0.10, 10, 'X'), col_mat)

    # --- franjas de advertencia junto a las tomas de los motores ---
    for sx in (-1, 1):
        for k in range(6):
            ac.anade(*d_caja((sx * 2.15, 0.95 - k * 0.16, 0.44), (0.30, 0.08, 0.03)),
                     IDX_BLANCO if k % 2 == 0 else IDX_NEGRO)

    # --- modulo de servicio entre torreta y cabina ---
    # Ese tramo de lomo quedaba liso y rojo, y en un plano de tres cuartos
    # es justo el centro de la imagen.
    w, zt, zb = medidas(1.15)
    ac.anade(*d_caja((0.0, 1.15, zt + 0.11), (1.70, 0.62, 0.24)), IDX_GRIS)
    ac.anade(*d_caja((0.0, 1.15, zt + 0.24), (1.30, 0.44, 0.06)), IDX_GRIS_OSC)
    for k in range(6):
        ac.anade(*d_caja((-0.62 + k * 0.25, 0.90, zt + 0.13), (0.13, 0.10, 0.20)),
                 IDX_NEGRO)
    for sx in (-1, 1):
        tubo(ac, (sx * 0.80, 1.42, zt + 0.10), (sx * 1.05, -1.15, medidas(-1.15)[1] + 0.06),
             0.055, IDX_GRIS_OSC, 10)

    # --- escotilla de carga dorsal ---
    ac.anade(*d_caja((0.0, -2.05, medidas(-2.05)[1] - 0.03), (1.55, 1.15, 0.08)), IDX_GRIS_OSC)
    ac.anade(*d_caja((0.0, -2.05, medidas(-2.05)[1] + 0.015), (1.62, 1.22, 0.03)), IDX_ROJO_OSC)
    for sx in (-1, 1):
        ac.anade(*d_cilindro((sx * 0.62, -2.05, medidas(-2.05)[1] + 0.05), 0.10, 0.07, 12),
                 IDX_GRIS)

    # --- barbilla de proa: sensores y tren delantero ---
    ac.anade(*d_caja((0.0, 4.12, medidas(4.12)[2] - 0.05), (0.95, 0.80, 0.20)), IDX_GRIS_OSC)
    ac.anade(*d_caja((0.0, 4.05, medidas(4.05)[2] - 0.02), (0.62, 0.55, 0.14)), IDX_NEGRO)
    ac.anade(*d_caja((0.0, 1.80, medidas(1.80)[2] - 0.05), (1.05, 1.10, 0.14)), IDX_NEGRO)
    for sx in (-1, 1):
        ac.anade(*d_caja((sx * 0.95, 3.95, medidas(3.95)[2] + 0.06), (0.20, 0.34, 0.12)),
                 IDX_GRIS_OSC)

    # --- peldanos de acceso bajo la cabina ---
    for sx in (-1, 1):
        for k in range(4):
            y = 2.05 - k * 0.42
            arista = CARA_ESTRIBOR if sx > 0 else CARA_BABOR
            p, n = punto_perfil(y, arista, 0.24)
            ac.anade(*d_caja(p + n * 0.04, (0.12, 0.26, 0.05)), IDX_GRIS_OSC)

    ob = crea_objeto(col, paleta, "Detalles", ac)
    bisel(ob, 0.008, 1, 40.0)
    return ob


# ------------------------------------------------------------
#  TREN DE ATERRIZAJE RETRACTIL
#
#  Cada pata y cada compuerta es un OBJETO APARTE con el origen puesto
#  en su charnela, y la geometria se genera en coordenadas locales
#  alrededor de ese origen. Es la unica forma de que girar sea girar:
#  si la malla se construyera en coordenadas del mundo, el origen
#  quedaria en el centro de la nave y la pata describiria un arco
#  gigantesco al replegarse.
#
#  Se anima entre dos fotogramas, 1 = recogido y 24 = extendido. Asi el
#  movimiento viaja dentro del glTF y Godot solo tiene que pedir la
#  animacion por nombre; no hay que replicar la cinematica en GDScript.
# ------------------------------------------------------------

FOTO_RECOGIDO = 1
FOTO_EXTENDIDO = 24

# Cota del suelo con la nave posada, y longitud de una pata a escala 1
# desde la charnela hasta la banda de rodadura.
# Las compuertas terminan de abrirse ANTES de que la pata empiece a
# bajar. Moviendo las dos cosas a la vez, a mitad de recorrido la hoja de
# la compuerta barre exactamente el hueco por el que esta cayendo la
# rueda: chocaban. Un tren real tambien va secuenciado, y al reproducir
# la animacion al reves el orden se invierte solo -sube la pata, luego
# cierran las compuertas-, que es lo correcto.
FOTO_PUERTAS = (1, 9)
FOTO_PATAS = (9, FOTO_EXTENDIDO)

SUELO = -2.20
PATA_LARGO = 1.41


def escala_pata(z_charnela):
    return (z_charnela - SUELO) / PATA_LARGO


def _curvas(ob):
    """Curvas de animacion del objeto.

    Desde las acciones por capas (Blender 4.4+) `action.fcurves` ya no
    existe: las curvas cuelgan de la capa, la tira y el 'channelbag' de la
    ranura que ocupa este objeto. Se deja el camino viejo como respaldo
    para no atar el script a una version."""
    ad = ob.animation_data
    if not ad or not ad.action:
        return []
    acc = ad.action
    if hasattr(acc, "fcurves"):
        return list(acc.fcurves)
    salida = []
    for capa in acc.layers:
        for tira in capa.strips:
            bolsa = tira.channelbag(ad.action_slot)
            if bolsa:
                salida.extend(bolsa.fcurves)
    return salida


def _pieza_movil(col, paleta, nombre, ac, origen, rot_recogido, rot_extendido,
                 desde, hasta, ancho_bisel=0.01):
    ob = crea_objeto(col, paleta, nombre, ac)
    ob.location = Vector(origen)
    bisel(ob, ancho_bisel, 2, 40.0)
    # Sin esto las ruedas se ven poligonales: 24 lados en plano se
    # cuentan de uno en uno en un plano cercano.
    suaviza(ob, 30.0)
    # Fuera de [desde, hasta] la curva se queda plana en el valor de su
    # clave extrema, que es justo lo que se quiere: la pata sigue recogida
    # mientras las compuertas se abren.
    ob.rotation_euler = rot_recogido
    ob.keyframe_insert("rotation_euler", frame=desde)
    ob.rotation_euler = rot_extendido
    ob.keyframe_insert("rotation_euler", frame=hasta)
    for fc in _curvas(ob):
            for k in fc.keyframe_points:
                # Suave al entrar y al salir: un tren que arranca y para de
                # golpe se ve mecanicamente falso.
                k.interpolation = 'BEZIER'
                k.easing = 'EASE_IN_OUT'
    return ob


def _pata(ac, escala=1.0, con_luz=False, lado=1):
    """Geometria de una pata en local, colgando hacia -Z desde la charnela.

    `lado` dice hacia donde miran la riostra, la tijera y el foco. Importa:
    al plegarse girando sobre X, lo que sobresale hacia +Y acaba apuntando
    hacia ARRIBA si la pata se recoge hacia adelante, y hacia ABAJO si se
    recoge hacia atras. Con el lado equivocado, esos accesorios asoman por
    debajo del vientre y chocan contra la compuerta cerrada -medido: 35
    milesimas de sobresaliente en el tren de morro-."""
    e = escala
    ly = lado
    ac.anade(*d_caja((0, 0, 0.05 * e), (0.34 * e, 0.50 * e, 0.22 * e)), IDX_GRIS_OSC)
    ac.anade(*d_cilindro((0, 0, -0.30 * e), 0.150 * e, 0.66 * e, 20), IDX_GRIS)
    ac.anade(*d_cilindro((0, 0, -0.62 * e), 0.185 * e, 0.14 * e, 20), IDX_GRIS_OSC)
    # Vastago cromado: mas fino y mas pulido que el resto, como en un
    # amortiguador de verdad.
    ac.anade(*d_cilindro((0, 0, -0.88 * e), 0.105 * e, 0.52 * e, 20), IDX_BLANCO)
    # Tijera (torque link): dos brazos en angulo, el detalle que hace que
    # se lea como amortiguador y no como un palo.
    ac.anade(*d_caja((0, ly * 0.13 * e, -0.70 * e), (0.05 * e, 0.07 * e, 0.26 * e),
                     Matrix.Rotation(math.radians(22), 4, 'X')), IDX_GRIS_OSC)
    ac.anade(*d_caja((0, ly * 0.13 * e, -0.95 * e), (0.05 * e, 0.07 * e, 0.26 * e),
                     Matrix.Rotation(math.radians(-22), 4, 'X')), IDX_GRIS_OSC)
    # Riostra de arrastre hasta el anclaje.
    barra(ac, (0, ly * 0.34 * e, 0.03 * e), (0, ly * 0.09 * e, -0.55 * e),
          0.07 * e, 0.09 * e, IDX_GRIS_OSC)
    # Eje y ruedas gemelas.
    ac.anade(*d_cilindro((0, 0, -1.14 * e), 0.075 * e, 0.60 * e, 12, 'X'), IDX_GRIS_OSC)
    for sx in (-1, 1):
        ac.anade(*d_cilindro((sx * 0.17 * e, 0, -1.14 * e), 0.27 * e, 0.26 * e, 24, 'X'),
                 IDX_NEGRO)
        ac.anade(*d_cilindro((sx * 0.17 * e, 0, -1.14 * e), 0.135 * e, 0.28 * e, 20, 'X'),
                 IDX_GRIS)
        # Buje y disco de freno: lo que hace que una rueda no sea un dado.
        ac.anade(*d_cilindro((sx * 0.30 * e, 0, -1.14 * e), 0.075 * e, 0.06 * e, 12, 'X'),
                 IDX_GRIS_OSC)
    if con_luz:
        ac.anade(*d_caja((0, ly * 0.16 * e, -0.42 * e), (0.16 * e, 0.10 * e, 0.12 * e)),
                 IDX_GRIS_OSC)
        ac.anade(*d_cilindro((0, ly * 0.22 * e, -0.42 * e), 0.055 * e, 0.05 * e, 12, 'Y'),
                 IDX_BRILLO)


def _compuerta(ac, ancho, largo, hacia):
    """Compuerta con el eje en el borde: la chapa sale HACIA `hacia` desde
    el origen, que es la charnela."""
    ac.anade(*d_caja((hacia * ancho * 0.5, 0.0, 0.0), (ancho, largo, 0.07)), IDX_GRIS)
    ac.anade(*d_caja((hacia * ancho * 0.5, 0.0, 0.045), (ancho * 0.82, largo * 0.86, 0.04)),
             IDX_GRIS_OSC)
    for k in range(3):
        ac.anade(*d_caja((hacia * ancho * 0.5, -largo * 0.3 + k * largo * 0.3, 0.06),
                         (ancho * 0.7, 0.05, 0.03)), IDX_NEGRO)


# Bahias: (nombre, x de la charnela, y, z del vientre, semiancho, largo)
BAHIA_MORRO = (0.0, 3.15, 0.58, 1.00)
BAHIA_PRINCIPAL = (1.72, -1.55, 0.72, 1.70)


def construye_tren(col, paleta):
    obs = []
    r90 = math.radians(90)

    # --- pata de morro: se pliega hacia adelante ---
    x0, y0, semi, largo = BAHIA_MORRO
    zb = medidas(y0)[2]
    ac = Acum()
    _pata(ac, escala_pata(zb + 0.52), con_luz=True, lado=-1)
    obs.append(_pieza_movil(col, paleta, "Tren_Morro", ac, (0.0, y0, zb + 0.52),
                            (-r90, 0, 0), (0, 0, 0), *FOTO_PATAS))
    # El vientre sube hacia el morro, asi que una chapa plana montada en
    # horizontal sobresale por sus extremos. Se le da la misma pendiente
    # que tiene el casco ahi, medida sobre el propio perfil.
    pend = math.atan2(medidas(y0 + 0.5)[2] - medidas(y0 - 0.5)[2], 1.0)
    for sx in (-1, 1):
        ac = Acum()
        _compuerta(ac, semi * 0.95, largo, -sx)
        obs.append(_pieza_movil(col, paleta, "Compuerta_Morro_" + ("D" if sx > 0 else "I"),
                                ac, (sx * semi, y0, zb + 0.01),
                                (pend, 0, 0), (pend, math.radians(-95 * sx), 0),
                                *FOTO_PUERTAS))

    # --- patas principales: se pliegan hacia dentro ---
    xh, y0, _, largo = BAHIA_PRINCIPAL
    zb = medidas(y0)[2]
    for sx in (-1, 1):
        ac = Acum()
        _pata(ac, escala_pata(zb + 0.42))
        obs.append(_pieza_movil(col, paleta, "Tren_" + ("Der" if sx > 0 else "Izq"),
                                ac, (sx * xh, y0, zb + 0.42),
                                (r90, 0, 0), (0, 0, 0), *FOTO_PATAS))
        ac = Acum()
        _compuerta(ac, 0.95, largo, sx)
        obs.append(_pieza_movil(col, paleta,
                                "Compuerta_" + ("Der" if sx > 0 else "Izq"),
                                ac, (sx * 1.18, y0, zb - 0.01),
                                (0, 0, 0), (0, math.radians(98 * sx), 0),
                                *FOTO_PUERTAS))

    # --- huecos de las bahias, fijos ---
    # Sin ellos la compuerta abierta enseña casco pintado, y se ve que la
    # pata sale de una chapa maciza.
    ac = Acum()
    zb = medidas(BAHIA_MORRO[1])[2]
    ac.anade(*d_caja((0.0, BAHIA_MORRO[1], zb + 0.45),
                     (BAHIA_MORRO[2] * 2.0, BAHIA_MORRO[3], 0.90)), IDX_NEGRO)
    zb = medidas(BAHIA_PRINCIPAL[1])[2]
    for sx in (-1, 1):
        ac.anade(*d_caja((sx * 1.66, BAHIA_PRINCIPAL[1], zb + 0.38),
                         (1.15, BAHIA_PRINCIPAL[3], 0.76)), IDX_NEGRO)
    obs.append(crea_objeto(col, paleta, "Bahias", ac))

    bpy.context.scene.frame_start = FOTO_RECOGIDO
    bpy.context.scene.frame_end = FOTO_EXTENDIDO
    return obs


def texto(col, cuerpo, tam, loc, rot, mat, extrusion=0.006):
    cu = bpy.data.curves.new("txt_" + cuerpo, 'FONT')
    cu.body = cuerpo
    cu.size = tam
    cu.extrude = extrusion
    cu.align_x = 'CENTER'
    cu.align_y = 'CENTER'
    cu.materials.append(mat)
    ob = bpy.data.objects.new("Rotulo_" + cuerpo, cu)
    ob.location = loc
    ob.rotation_euler = rot
    col.objects.link(ob)
    return ob


def construye_rotulos(col, paleta):
    obs = []
    w, zt, zb = medidas(-2.9)
    obs.append(texto(col, "NOMAD", 0.60, (0.0, -2.60, zt + 0.02),
                     (0.0, 0.0, math.radians(90)), paleta[IDX_BLANCO]))
    obs.append(texto(col, "NOMAD", 0.34, (2.80, -0.40, 0.30),
                     (math.radians(90), 0.0, math.radians(90)), paleta[IDX_BLANCO]))
    obs.append(texto(col, "N-77", 0.22, (1.28, 3.05, medidas(3.05)[1] + 0.02),
                     (0.0, 0.0, math.radians(90)), paleta[IDX_BLANCO]))
    return obs


# ------------------------------------------------------------
#  ESCENA DE PRESENTACION
#
#  Aparte de la nave, en su propia coleccion: la nave se exporta sola y
#  las luces no viajan con ella.
# ------------------------------------------------------------

COL_ESCENA = "Escena_Nomad"


def apunta(ob, objetivo):
    d = Vector(objetivo) - ob.location
    ob.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler()


def construye_escena(camara=(14.5, 12.5, 5.6), mirando=(0.0, 0.20, 0.10), lente=58.0):
    esc = bpy.context.scene
    if COL_ESCENA in bpy.data.collections:
        c = bpy.data.collections[COL_ESCENA]
        for o in list(c.objects):
            bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.collections.remove(c)
    col = bpy.data.collections.new(COL_ESCENA)
    esc.collection.children.link(col)

    # Fondo: un plano grande e inclinado detras. El degradado que se ve en
    # la referencia no es una textura, es una pared lisa iluminada de lado.
    fondo = mat_pbr("nomad_fondo", (0.045, 0.046, 0.050), 0.0, 0.85)
    me = bpy.data.meshes.new("Fondo")
    me.from_pydata([(-90, -34, -30), (90, -34, -30), (90, -34, 60), (-90, -34, 60)],
                   [], [(0, 1, 2, 3)])
    me.update()
    me.materials.append(fondo)
    ob = bpy.data.objects.new("Fondo", me)
    col.objects.link(ob)
    suelo = bpy.data.meshes.new("Suelo")
    suelo.from_pydata([(-90, -34, -30), (90, -34, -30), (90, 70, -30), (-90, 70, -30)],
                      [], [(0, 1, 2, 3)])
    suelo.update()
    suelo.materials.append(fondo)
    ob2 = bpy.data.objects.new("Suelo", suelo)
    col.objects.link(ob2)

    def luz(nombre, tipo, loc, energia, tam, color=(1, 1, 1)):
        d = bpy.data.lights.new(nombre, tipo)
        d.energy = energia
        d.color = color
        if tipo == 'AREA':
            d.size = tam
        o = bpy.data.objects.new(nombre, d)
        o.location = loc
        col.objects.link(o)
        apunta(o, (0, 0, 0))
        return o

    luz("Principal", 'AREA', (9.0, 8.0, 7.5), 6000, 9.0, (1.0, 0.97, 0.92))
    luz("Relleno", 'AREA', (-10.0, 4.0, 1.5), 1600, 8.0, (0.62, 0.74, 1.0))
    luz("Contra", 'AREA', (-4.0, -12.0, 5.0), 5000, 6.0, (0.85, 0.90, 1.0))
    luz("Cenital", 'AREA', (0.0, 1.0, 12.0), 900, 14.0, (1.0, 1.0, 1.0))

    cam_d = bpy.data.cameras.new("Camara")
    cam_d.lens = lente
    cam = bpy.data.objects.new("Camara", cam_d)
    cam.location = Vector(camara)
    col.objects.link(cam)
    apunta(cam, mirando)
    esc.camera = cam

    esc.world.use_nodes = True
    esc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.013, 0.016, 1)
    esc.world.node_tree.nodes["Background"].inputs[1].default_value = 1.0

    esc.render.engine = 'BLENDER_EEVEE'
    esc.render.resolution_x = 1600
    esc.render.resolution_y = 900
    esc.render.film_transparent = False
    try:
        esc.eevee.taa_render_samples = 96
        esc.eevee.use_raytracing = True
    except AttributeError:
        pass
    try:
        esc.view_settings.view_transform = 'AgX'
        esc.view_settings.look = 'AgX - Medium High Contrast'
    except Exception:
        pass
    return cam


# ------------------------------------------------------------

def main(con_escena=True, desgaste=True):
    col = limpia_coleccion()
    paleta = construye_paleta(desgaste)
    piezas = []
    piezas.append(construye_casco(col, paleta))
    piezas.extend(construye_cabina(col, paleta))
    piezas.append(construye_torreta(col, paleta))
    piezas.append(construye_motores(col, paleta))
    piezas.append(construye_costados(col, paleta))
    piezas.append(construye_detalles(col, paleta))
    piezas.extend(construye_tren(col, paleta))
    piezas.extend(construye_rotulos(col, paleta))
    if con_escena:
        construye_escena()
    tris = sum(len(p.data.polygons) for p in piezas if p.type == 'MESH')
    print("[NOMAD] " + str(len(piezas)) + " piezas, " + str(tris) + " caras")
    return {"piezas": len(piezas), "caras": tris}


# ------------------------------------------------------------
#  EXPORTACION AL JUEGO
# ------------------------------------------------------------

def exporta_gltf(ruta):
    """Deja un .glb listo para Godot, con la animacion del tren dentro.

    Dos cosas que hay que resolver aqui y no en el juego:

    ORIENTACION. El glTF se escribe con Y arriba, asi que el exportador
    manda el +Y de Blender -el morro- al -Z de Godot. Pero en este juego
    el morro de la nave es +Z: se comprueba en Ship.tscn, donde la cabina
    esta en Z positivo y los motores en Z negativo. Por eso todo cuelga de
    un vacio girado 180 grados: la nave sale ya mirando adonde debe, y el
    juego no necesita compensar con una rotacion sospechosa que cualquiera
    borraria por accidente.

    MODIFICADORES. Los biseles y el suavizado por angulo son modificadores,
    y sin `export_apply` el glTF se lleva la malla SIN ellos: la nave
    entraria al juego con todos los cantos vivos.
    """
    main(con_escena=False, desgaste=False)
    col = bpy.data.collections[NOMBRE_COL]
    vista = bpy.context.view_layer

    # Cada regeneracion deja las acciones anteriores huerfanas en el
    # archivo, y el exportador las ve todas. Sin esta limpieza el .glb se
    # llena de animaciones muertas de ejecuciones pasadas.
    for acc in list(bpy.data.actions):
        if acc.users == 0:
            bpy.data.actions.remove(acc)

    # Los rotulos son curvas de texto y el glTF no las lleva: a malla.
    for ob in list(col.objects):
        if ob.type == 'FONT':
            vista.objects.active = ob
            ob.select_set(True)
            bpy.ops.object.convert(target='MESH')
            ob.select_set(False)

    ancla = bpy.data.objects.new("NOMAD", None)
    col.objects.link(ancla)
    ancla.rotation_euler = (0.0, 0.0, math.pi)
    for ob in list(col.objects):
        if ob is not ancla and ob.parent is None:
            ob.parent = ancla

    for ob in bpy.data.objects:
        ob.select_set(ob.name in col.objects)
    vista.objects.active = ancla

    bpy.ops.export_scene.gltf(
        filepath=ruta,
        export_format='GLB',
        use_selection=True,
        export_apply=True,
        export_materials='EXPORT',
        export_animations=True,
        export_animation_mode='SCENE',
        export_frame_range=True,
        export_bake_animation=True,
    )
    return ruta


if __name__ == "__main__":
    main()



