# Trastos de azotea PROPIOS (10/11/2026; antes salian del addon CyberScape Pro, copia en
# _copias/azoteas_cyberscape_2026-11-10): condensadoras, climatizadores, casetas de escalera,
# enfriadoras, depositos, placas solares, extractores, lucernarios, torres de refrigeracion,
# antenas de celosia, latiguillos y parabolicas, todo hecho aqui con primitivas. Se exportan como
# client/assets/ciudad/azotea_<id>.glb con COLOR DE VERTICE para el shader de la ciudad (gris de
# estructura, alfa 0; la punta de los mastiles lleva baliza roja, alfa 1). Mismos ids y medidas
# parecidas a los de antes (caja01..11, mastil01..06), asi PlanetCity no cambia.
#
# Ademas busca en cada edificio modelado (<estilo>_<id>.glb) los HUECOS planos de su cubierta
# lanzando rayos desde arriba: asi PlanetCity.gd sabe donde cabe un trasto sin que flote ni se
# clave en una cupula. Todo va a azotea.json:
#   {"piezas": [{"id", "cat": "caja"|"mastil", "r", "h", "tris"}],
#    "huecos": {"<estilo>_<id>": [[x, y, z, r, cima], ...]}}   (coordenadas de Blender, Z arriba)
# r = radio libre del hueco; cima = 1 si esta en la cubierta mas alta del edificio.
#
# Se ejecuta sin interfaz:
#   E:/BLENDER/blender.exe -b --python tools/blender_ciudad_azotea.py
# Rehacer despues de regenerar los edificios con blender_ciudad.py (los huecos dependen de ellos).
# PREVIA=<png>: hoja con todas las piezas.

import bpy, bmesh, json, os, math, random
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

SALIDA = r"E:\naves mmo\client\assets\ciudad"
# Grises de estructura con un punto de color: la azotea no debe competir con la fachada.
GRISES = [(0.20, 0.20, 0.21), (0.16, 0.165, 0.17), (0.24, 0.23, 0.215), (0.13, 0.14, 0.15),
          (0.22, 0.215, 0.20), (0.18, 0.17, 0.16)]
BALIZA = (0.95, 0.20, 0.15, 1.0)
# Clase de cada cara: estructura, oscuro (rejillas, ventiladores, huecos), claro (paneles,
# tapas) y baliza.
ESTR, OSCURO, CLARO, LUZ = 0, 1, 2, 3


# ---------------------------------------------------------------- piezas
def limpia_escena():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


class Pieza:
    def __init__(s):
        s.bm = bmesh.new()
        s.k = s.bm.faces.layers.int.new("k")

    def marca(s, vs, k):
        for f in {f for v in vs for f in v.link_faces}:
            f[s.k] = k

    def caja(s, x, y, z, sx, sy, sz, k=ESTR, giro=0.0):
        """Caja con la base centrada en (x, y, z)."""
        vs = bmesh.ops.create_cube(s.bm, size=1.0)["verts"]
        bmesh.ops.scale(s.bm, vec=(sx, sy, sz), verts=vs)
        bmesh.ops.translate(s.bm, vec=(0, 0, sz / 2), verts=vs)
        if giro:
            bmesh.ops.rotate(s.bm, verts=vs, cent=(0, 0, 0), matrix=Matrix.Rotation(giro, 3, 'Z'))
        bmesh.ops.translate(s.bm, vec=(x, y, z), verts=vs)
        s.marca(vs, k)

    def cil(s, x, y, z, r1, h, lados=10, r2=None, k=ESTR):
        vs = bmesh.ops.create_cone(s.bm, cap_ends=True, segments=lados, radius1=r1,
                                   radius2=r1 if r2 is None else r2, depth=h)["verts"]
        bmesh.ops.translate(s.bm, vec=(x, y, z + h / 2), verts=vs)
        s.marca(vs, k)
        return vs

    def placa(s, c, sx, sy, inclina, giro=0.0, k=CLARO):
        """Placa fina (panel solar, cristal) inclinada sobre X y girada sobre Z."""
        vs = bmesh.ops.create_cube(s.bm, size=1.0)["verts"]
        bmesh.ops.scale(s.bm, vec=(sx, sy, 0.05), verts=vs)
        bmesh.ops.rotate(s.bm, verts=vs, cent=(0, 0, 0), matrix=Matrix.Rotation(inclina, 3, 'X'))
        if giro:
            bmesh.ops.rotate(s.bm, verts=vs, cent=(0, 0, 0), matrix=Matrix.Rotation(giro, 3, 'Z'))
        bmesh.ops.translate(s.bm, vec=Vector(c), verts=vs)
        s.marca(vs, k)

    def barra(s, p0, p1, g, k=ESTR, lados=4):
        """Barra de grosor g entre dos puntos (celosias, patas, tirantes, tubos)."""
        p0, p1 = Vector(p0), Vector(p1)
        d = p1 - p0
        vs = bmesh.ops.create_cone(s.bm, cap_ends=True, segments=lados, radius1=g / 2, radius2=g / 2,
                                   depth=d.length)["verts"]
        rot = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix()
        bmesh.ops.rotate(s.bm, verts=vs, cent=(0, 0, 0), matrix=rot)
        bmesh.ops.translate(s.bm, vec=(p0 + p1) / 2, verts=vs)
        s.marca(vs, k)

    def disco(s, x, y, z, r, h=0.06, lados=12, k=OSCURO):
        return s.cil(x, y, z, r, h, lados, k=k)

    def parabolica(s, c, eje, r, k=CLARO):
        """Plato (cono muy abierto) mirando hacia eje, con el brazo del foco."""
        eje = Vector(eje).normalized()
        vs = bmesh.ops.create_cone(s.bm, cap_ends=True, segments=12, radius1=r, radius2=r * 0.25,
                                   depth=r * 0.35)["verts"]
        rot = Vector((0, 0, 1)).rotation_difference(eje).to_matrix()
        bmesh.ops.rotate(s.bm, verts=vs, cent=(0, 0, 0), matrix=rot)
        bmesh.ops.translate(s.bm, vec=Vector(c), verts=vs)
        s.marca(vs, k)
        s.barra(Vector(c), Vector(c) + eje * r * 0.9, r * 0.06, OSCURO)

    def baliza(s, x, y, z, r=0.14):
        s.cil(x, y, z, r, r * 1.6, 8, r2=r * 0.6, k=LUZ)


def rejillas(p, x, y, z, largo, alto, n, lado):
    """Lamas oscuras en la cara +Y o -Y (lado), repartidas a lo largo de X."""
    for i in range(n):
        xi = x - largo / 2 + largo * (i + 0.5) / n
        p.caja(xi, y + lado * 0.02, z + alto * 0.15, largo / n * 0.45, 0.06, alto * 0.7, OSCURO)


def ventiladores(p, x, y, z, filas, cols, paso, r):
    for i in range(filas):
        for j in range(cols):
            cx = x + (j - (cols - 1) / 2) * paso
            cy = y + (i - (filas - 1) / 2) * paso
            # Boca oscura del ventilador y su rejilla (una barra).
            p.cil(cx, cy, z, r, 0.14, 8, k=OSCURO)
            p.caja(cx, cy, z + 0.14, r * 1.8, 0.06, 0.05)


def patines(p, largo, ancho, alto=0.15):
    for s in (-1, 1):
        p.caja(0, s * ancho * 0.38, 0, largo * 1.04, 0.14, alto, OSCURO)


def caja01(p):  # condensadora de tres ventiladores
    patines(p, 4.4, 2.0)
    p.caja(0, 0, 0.15, 4.4, 2.0, 1.15)
    rejillas(p, 0, 1.0, 0.15, 4.2, 1.15, 9, 1)
    rejillas(p, 0, -1.0, 0.15, 4.2, 1.15, 9, -1)
    ventiladores(p, 0, 0, 1.3, 1, 3, 1.4, 0.6)


def caja02(p):  # climatizador con conducto que baja a la cubierta
    patines(p, 3.0, 2.4)
    p.caja(-0.3, 0, 0.15, 3.0, 2.4, 1.5)
    p.caja(-0.3, 0, 1.65, 2.6, 2.0, 0.12, CLARO)
    rejillas(p, -0.3, 1.2, 0.15, 2.8, 1.5, 10, 1)
    p.caja(1.55, 0, 0.5, 0.7, 1.1, 0.9)
    p.caja(1.85, 0, 0.0, 0.5, 0.9, 0.55, OSCURO)


def caja03(p):  # caseta de la escalera
    p.caja(0, 0, 0, 2.0, 1.8, 2.25)
    p.caja(0, 0, 2.25, 2.2, 2.0, 0.16, CLARO)
    p.caja(0, -0.91, 0, 0.9, 0.06, 1.95, OSCURO)
    p.caja(0.6, 0.91, 1.2, 0.5, 0.06, 0.4, OSCURO)


def caja04(p):  # enfriadora grande con tuberias
    patines(p, 7.4, 3.2)
    p.caja(0, 0, 0.15, 7.4, 3.2, 1.7)
    rejillas(p, 0, 1.6, 0.15, 7.2, 1.7, 12, 1)
    rejillas(p, 0, -1.6, 0.15, 7.2, 1.7, 12, -1)
    ventiladores(p, 0, 0, 1.85, 2, 4, 1.6, 0.66)
    for s in (-1, 1):
        p.barra((-3.95, s * 0.6, 0.65), (-3.95, s * 0.6, 0.0), 0.3, OSCURO, 8)
        p.barra((-3.95, s * 0.6, 0.65), (-3.6, s * 0.6, 0.65), 0.3, OSCURO, 8)


def caja05(p):  # termo vertical en su bancada
    for sx in (-0.6, 0.6):
        for sy in (-0.6, 0.6):
            p.barra((sx, sy, 0), (sx * 0.8, sy * 0.8, 0.5), 0.1)
    p.cil(0, 0, 0.5, 0.92, 2.1, 12)
    p.cil(0, 0, 2.6, 0.92, 0.2, 12, r2=0.5, k=CLARO)
    p.barra((0.9, 0, 1.2), (1.25, 0, 1.2), 0.14, OSCURO, 6)
    p.barra((1.25, 0, 1.2), (1.25, 0, 0.0), 0.14, OSCURO, 6)


def caja06(p):  # campo de placas solares
    for i in range(4):
        for j in range(2):
            x, y = -3.3 + i * 2.2, -1.3 + j * 2.6
            for dx in (-0.75, 0.75):
                p.barra((x + dx, y + 0.55, 0), (x + dx, y + 0.55, 1.35), 0.08)
                p.barra((x + dx, y - 0.55, 0), (x + dx, y - 0.55, 0.55), 0.08)
            p.placa((x, y, 0.95), 2.0, 1.4, math.radians(32))


def caja07(p):  # extractores de seta
    for x, y, h, r in ((0, 0, 2.0, 0.32), (0.65, 0.35, 1.4, 0.24), (-0.55, 0.45, 1.1, 0.2)):
        p.cil(x, y, 0, r, h, 8)
        p.cil(x, y, h, r * 1.9, 0.12, 10, k=CLARO)
        p.cil(x, y, h + 0.12, r * 1.9, 0.14, 10, r2=r * 0.4)


def caja08(p):  # lucernario a dos aguas
    p.caja(0, 0, 0, 2.6, 1.8, 0.5)
    for s in (-1, 1):
        p.placa((0, s * 0.45, 0.82), 2.5, 1.12, math.radians(-s * 36), k=OSCURO)
    p.caja(0, 0, 1.12, 2.6, 0.12, 0.1)


def caja09(p):  # torre de refrigeracion pequena
    p.cil(0, 0, 0, 1.05, 1.6, 12, r2=0.82)
    p.cil(0, 0, 1.6, 0.82, 0.6, 12, r2=0.95, k=CLARO)
    p.disco(0, 0, 2.2, 0.85)
    for i in range(6):
        a = 2 * math.pi * i / 6
        p.caja(math.cos(a) * 0.98, math.sin(a) * 0.98, 0.2, 0.08, 0.08, 0.9, OSCURO, giro=a)


def caja10(p):  # deposito de agua sobre patas
    for i in range(4):
        a = math.pi / 4 + i * math.pi / 2
        p.barra((math.cos(a) * 1.2, math.sin(a) * 1.2, 0), (math.cos(a) * 0.9, math.sin(a) * 0.9, 1.6), 0.14)
    p.caja(0, 0, 1.5, 2.0, 2.0, 0.12, OSCURO)
    p.cil(0, 0, 1.62, 1.05, 1.9, 14)
    p.cil(0, 0, 3.52, 1.08, 0.55, 14, r2=0.1, k=CLARO)
    p.barra((1.1, 0, 0.0), (1.1, 0, 3.4), 0.06, OSCURO)


def caja11(p):  # sala de maquinas del ascensor con su climatizador
    p.caja(0, 0, 0, 5.2, 3.4, 4.6)
    p.caja(0, 0, 4.6, 5.4, 3.6, 0.2, CLARO)
    rejillas(p, 0, 1.7, 1.6, 4.6, 2.2, 12, 1)
    p.caja(-1.6, -1.71, 0, 1.0, 0.06, 2.1, OSCURO)
    p.caja(0.8, 0, 4.8, 2.6, 1.8, 1.0)
    ventiladores(p, 0.8, 0, 5.8, 1, 2, 1.1, 0.42)
    p.barra((2.4, -1.2, 4.8), (2.4, -1.2, 6.3), 0.25, OSCURO, 8)


def celosia(p, h, ancho, lados, tramos, g=0.08):
    """Torre de celosia que se estrecha hacia arriba."""
    pts = []
    for t in range(tramos + 1):
        z = h * t / tramos
        a_t = ancho * (1.0 - 0.55 * t / tramos)
        pts.append([(math.cos(2 * math.pi * i / lados) * a_t, math.sin(2 * math.pi * i / lados) * a_t, z)
                    for i in range(lados)])
    for t in range(tramos):
        for i in range(lados):
            j = (i + 1) % lados
            p.barra(pts[t][i], pts[t + 1][i], g)
            p.barra(pts[t][i], pts[t + 1][j], g * 0.6, lados=3)
            p.barra(pts[t + 1][i], pts[t + 1][j], g * 0.6, lados=3)


def mastil01(p):  # celosia triangular
    p.caja(0, 0, 0, 1.5, 1.5, 0.2, OSCURO)
    celosia(p, 6.8, 0.7, 3, 6)
    p.barra((0, 0, 6.8), (0, 0, 7.05), 0.06)
    p.baliza(0, 0, 7.0)


def mastil02(p):  # celosia cuadrada con platos
    p.caja(0, 0, 0, 1.6, 1.6, 0.2, OSCURO)
    celosia(p, 7.6, 0.72, 4, 5)
    p.parabolica((0.6, 0, 5.6), (1, 0, 0.15), 0.45)
    p.parabolica((-0.5, 0.3, 4.2), (-1, 0.6, 0.1), 0.38)
    p.barra((0, 0, 7.6), (0, 0, 7.95), 0.06)
    p.baliza(0, 0, 7.9)


def mastil03(p):  # mastil con brazos de antenas de panel
    p.cil(0, 0, 0, 0.5, 0.3, 8, k=OSCURO)
    p.cil(0, 0, 0.3, 0.16, 6.1, 8, r2=0.11)
    for z in (4.6, 5.8):
        p.barra((-2.1, 0, z), (2.1, 0, z), 0.1)
        p.barra((0, -2.1, z), (0, 2.1, z), 0.1)
        for x, y in ((2.1, 0), (-2.1, 0), (0, 2.1), (0, -2.1)):
            p.caja(x, y, z - 0.6, 0.32 if y == 0 else 0.12, 0.12 if y == 0 else 0.32, 1.2, CLARO)
    p.baliza(0, 0, 6.4)


def mastil04(p):  # latiguillo alto
    p.cil(0, 0, 0, 0.3, 0.25, 8, k=OSCURO)
    p.cil(0, 0, 0.25, 0.09, 10.2, 6, r2=0.025)
    for z in (2.5, 5.0, 7.5):
        p.cil(0, 0, z, 0.16, 0.12, 6, k=CLARO)
    p.baliza(0, 0, 10.45, 0.09)


def mastil05(p):  # poste corto de baliza
    p.cil(0, 0, 0, 0.19, 0.12, 6, k=OSCURO)
    p.cil(0, 0, 0.12, 0.06, 4.0, 6)
    p.baliza(0, 0, 4.1, 0.1)


def mastil06(p):  # gran parabolica en tripode
    for i in range(3):
        a = 2 * math.pi * i / 3
        p.barra((math.cos(a) * 1.4, math.sin(a) * 1.4, 0), (0, 0, 5.4), 0.14)
    p.cil(0, 0, 0, 0.22, 6.4, 8)
    p.parabolica((0, 0.25, 6.6), (0, 1, 0.45), 1.55)
    p.barra((0, 0, 6.4), (0, 0, 8.1), 0.05)
    p.baliza(0, 0, 8.05, 0.1)


PIEZAS = [caja01, caja02, caja03, caja04, caja05, caja06, caja07, caja08, caja09, caja10, caja11,
          mastil01, mastil02, mastil03, mastil04, mastil05, mastil06]


def pinta(ob, ks, gris):
    """Color por cara segun su clase (ks, en el mismo orden que las caras del bmesh)."""
    me = ob.data
    attr = me.color_attributes.new("Col", 'FLOAT_COLOR', 'CORNER')
    for poly, k in zip(me.polygons, ks):
        if k == LUZ:
            col = BALIZA
        else:
            v = 0.88 + 0.24 * random.random()
            if k == OSCURO:
                v *= 0.45
            elif k == CLARO:
                v *= 1.45
            col = (gris[0] * v, gris[1] * v, gris[2] * v, 0.0)
        for li in poly.loop_indices:
            attr.data[li].color = col
    me.color_attributes.active_color = attr


def exporta_piezas():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    random.seed(7)
    piezas, obs = [], []
    for fn in PIEZAS:
        pid = fn.__name__
        cat = "caja" if pid.startswith("caja") else "mastil"
        p = Pieza()
        fn(p)
        ks = [f[p.k] for f in p.bm.faces]
        me = bpy.data.meshes.new(pid)
        p.bm.to_mesh(me)
        p.bm.free()
        ob = bpy.data.objects.new(pid, me)
        bpy.context.scene.collection.objects.link(ob)
        pinta(ob, ks, random.choice(GRISES))
        tr = sum(len(q.vertices) - 2 for q in me.polygons)
        for o in bpy.context.view_layer.objects:
            o.select_set(False)
        ob.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.export_scene.gltf(filepath=os.path.join(SALIDA, "azotea_%s.glb" % pid), export_format='GLB',
                                  use_selection=True, export_apply=True, export_yup=True,
                                  export_materials='NONE', export_vertex_color='ACTIVE')
        r = max(math.hypot(v.co.x, v.co.y) for v in me.vertices)
        h = max(v.co.z for v in me.vertices)
        piezas.append({"id": pid, "cat": cat, "r": round(r, 2), "h": round(h, 2), "tris": tr})
        obs.append(ob)
        print("PIEZA", pid, cat, "r %.1f h %.1f tris %d" % (r, h, tr))
    if os.environ.get("PREVIA"):
        previa(obs, os.environ["PREVIA"])
    return piezas


def previa(obs, ruta):
    sc = bpy.context.scene
    mat = bpy.data.materials.new("previa")
    mat.use_nodes = True
    nt = mat.node_tree
    at = nt.nodes.new('ShaderNodeAttribute')
    at.attribute_name = "Col"
    nt.links.new(at.outputs["Color"], nt.nodes["Principled BSDF"].inputs["Base Color"])
    x = 0.0
    for o in obs:
        o.data.materials.append(mat)
        r = max(o.dimensions.x, o.dimensions.y)
        o.location = (x + r / 2, 0, 0)
        x += r + 1.5
    sol = bpy.data.objects.new("sol", bpy.data.lights.new("sol", 'SUN'))
    sc.collection.objects.link(sol)
    sol.data.energy = 4.0
    sol.rotation_euler = (math.radians(50), 0, math.radians(-30))
    cam = bpy.data.objects.new("cam", bpy.data.cameras.new("cam"))
    sc.collection.objects.link(cam)
    cam.data.type = 'ORTHO'
    cam.data.ortho_scale = x + 2
    cam.rotation_euler = (math.radians(72), 0, 0)
    cam.location = (x / 2, -80, 4 + 80 * math.tan(math.radians(18)))
    sc.camera = cam
    sc.render.resolution_x = 2400
    sc.render.resolution_y = 520
    w = bpy.data.worlds.new("cielo")
    w.use_nodes = True
    w.node_tree.nodes["Background"].inputs[0].default_value = (0.55, 0.62, 0.7, 1.0)
    sc.world = w
    sc.render.filepath = ruta
    bpy.ops.render.render(write_still=True)
    for o in obs:
        o.data.materials.clear()
        o.location = (0, 0, 0)


# ---------------------------------------------------------------- huecos
PASO = 2.0
RADIOS = (7.0, 5.0, 3.5, 2.2)
MAX_HUECOS = 14
Z_MIN = 9.0          # por debajo es planta baja: toldos y marquesinas, no azotea
# Cubiertas que tienen que quedar despejadas (la pista del helipuerto).
SIN_TRASTOS = {"cristal_helipuerto"}


def huecos_de(ruta):
    limpia_escena()
    for m in list(bpy.data.meshes):
        bpy.data.meshes.remove(m)
    bpy.ops.import_scene.gltf(filepath=ruta)
    obs = [o for o in bpy.context.scene.objects if o.type == 'MESH']
    bm = bmesh.new()
    # Alfa (luz propia) de cada cara, en el mismo orden en que entran al bmesh: el neon (>= 0.88) y
    # las balizas son rotulos y discos luminosos, no cubierta donde poner maquinas.
    alfas = []
    for o in obs:
        ca = o.data.color_attributes[0] if len(o.data.color_attributes) else None
        for p in o.data.polygons:
            a = 0.0
            if ca is not None:
                if ca.domain == 'CORNER':
                    a = sum(ca.data[li].color[3] for li in p.loop_indices) / len(p.loop_indices)
                else:
                    a = sum(ca.data[vi].color[3] for vi in p.vertices) / len(p.vertices)
            alfas.append(a)
        t = bmesh.new(); t.from_mesh(o.data); t.transform(o.matrix_world)
        tmp = bpy.data.meshes.new("t"); t.to_mesh(tmp); t.free()
        bm.from_mesh(tmp); bpy.data.meshes.remove(tmp)
    bvh = BVHTree.FromBMesh(bm)
    xs = [v.co.x for v in bm.verts]; ys = [v.co.y for v in bm.verts]; zs = [v.co.z for v in bm.verts]
    techo = max(zs) + 20.0
    bm.free()

    def cota(x, y):
        hit = bvh.ray_cast(Vector((x, y, techo)), Vector((0, 0, -1)))
        if hit[0] is None or hit[1].z < 0.99 or alfas[hit[2]] >= 0.88:
            return None
        return hit[0].z

    cand = []
    x = min(xs) + PASO * 0.5
    while x < max(xs):
        y = min(ys) + PASO * 0.5
        while y < max(ys):
            z = cota(x, y)
            if z is not None and z > Z_MIN:
                for r in RADIOS:
                    ok = True
                    for k in range(12):
                        a = 2 * math.pi * k / 12
                        zk = cota(x + math.cos(a) * r, y + math.sin(a) * r)
                        if zk is None or abs(zk - z) > 0.12:
                            ok = False; break
                    if ok:
                        cand.append((x, y, z, r)); break
            y += PASO
        x += PASO
    if not cand:
        return []
    zmax = max(c[2] for c in cand)
    # Primero los huecos grandes, y que no se pisen.
    random.seed(len(cand))
    random.shuffle(cand)
    cand.sort(key=lambda c: -c[3])
    elegidos = []
    for c in cand:
        if all(math.hypot(c[0] - e[0], c[1] - e[1]) > c[3] + e[3] + 1.0 or abs(c[2] - e[2]) > 3.0 for e in elegidos):
            elegidos.append(c)
            if len(elegidos) >= MAX_HUECOS:
                break
    return [[round(c[0], 2), round(c[1], 2), round(c[2], 2), c[3], 1 if c[2] > zmax - 1.0 else 0] for c in elegidos]


def busca_huecos():
    cat = json.load(open(os.path.join(SALIDA, "edificios.json"), encoding="utf-8"))
    out = {}
    for fam, lista in cat.items():
        for a in lista:
            clave = "%s_%s" % (fam, a["id"])
            ruta = os.path.join(SALIDA, clave + ".glb")
            if clave in SIN_TRASTOS:
                out[clave] = []
            elif os.path.exists(ruta):
                out[clave] = huecos_de(ruta)
                print("HUECOS", clave, len(out[clave]))
    return out


piezas = exporta_piezas()
huecos = busca_huecos()
with open(os.path.join(SALIDA, "azotea.json"), "w", encoding="utf-8") as fh:
    json.dump({"piezas": piezas, "huecos": huecos}, fh)
print("LISTO", len(piezas), "piezas,", sum(len(v) for v in huecos.values()), "huecos")
