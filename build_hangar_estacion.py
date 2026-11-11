"""
build_hangar_estacion.py
------------------------
Bahia de aterrizaje de la estacion espacial, con plataforma elevadora.
Pensado para instanciarse como escena aparte del mundo de juego.

Uso:
    blender --background --python build_hangar_estacion.py

Salidas:
    client/assets/hangar_estacion.glb
    client/previews/hangar_estacion_preview.png

La plataforma NO lleva animacion horneada: se exporta como nodo independiente
(Plataforma_Elevador) con dos empties que marcan el recorrido. El movimiento se
hace en Godot.

Unidades: 1 unidad de Blender = 1 metro = 1 unidad de Godot.
"""
import bpy, bmesh, math, os
from mathutils import Vector

ASSETS   = r"E:\naves mmo\client\assets"
PREVIEWS = r"E:\naves mmo\client\previews"
EXPORT   = os.path.join(ASSETS, "hangar_estacion.glb")
PREVIEW  = os.path.join(PREVIEWS, "hangar_estacion_preview.png")

# ---- cotas principales (metros) ---------------------------------------
SALA        = 15.0    # semiancho interior de la sala
ALTO        = 18.0    # altura interior
Z_CUBIERTA  = 8.0     # cara superior de la cubierta de aterrizaje
R_HUECO     = 6.9     # radio del hueco de la cubierta
R_PLAT      = 6.6     # circunradio de la plataforma octogonal
H_PLAT      = 0.75    # canto de la plataforma
Z_PLAT_BAJA = 0.15    # base de la plataforma, enrasada con la pasarela
Z_PLAT_ALTA = Z_CUBIERTA - H_PLAT   # base de la plataforma, enrasada arriba
Z_PASARELA  = 0.90    # cara superior de las pasarelas del nivel inferior
R_PASARELA  = 6.80    # hueco octogonal de las pasarelas (holgura 20 cm)

# =======================================================================
# utilidades
# =======================================================================
def limpiar():
    for col in (bpy.data.objects, bpy.data.meshes, bpy.data.materials,
                bpy.data.cameras, bpy.data.lights, bpy.data.collections):
        for x in list(col):
            try: col.remove(x)
            except Exception: pass

def coleccion(nombre, padre=None):
    c = bpy.data.collections.new(nombre)
    (padre or bpy.context.scene.collection).children.link(c)
    return c

def mat(nombre, color, rough=0.65, metal=0.0, emis=None, alpha=1.0):
    m = bpy.data.materials.get(nombre)
    if m: return m
    m = bpy.data.materials.new(nombre); m.use_nodes = True
    b = m.node_tree.nodes["Principled BSDF"]
    b.inputs["Base Color"].default_value = (*color, 1.0)
    b.inputs["Roughness"].default_value = rough
    b.inputs["Metallic"].default_value = metal
    if "Alpha" in b.inputs: b.inputs["Alpha"].default_value = alpha
    if alpha < 1.0:
        if hasattr(m, "surface_render_method"):
            m.surface_render_method = 'BLENDED'
        if hasattr(m, "blend_method"):
            try: m.blend_method = 'BLEND'
            except Exception: pass
        m.use_backface_culling = False
    if emis:
        b.inputs["Emission Color"].default_value = (*emis[0], 1.0)
        b.inputs["Emission Strength"].default_value = emis[1]
    return m

def _malla(nombre, vs, fs, material, suave_desde=None):
    me = bpy.data.meshes.new(nombre)
    me.from_pydata(vs, [], fs); me.update()
    bm = bmesh.new(); bm.from_mesh(me)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces); bm.to_mesh(me); bm.free()
    me.materials.append(material)
    if suave_desde is not None:
        for p in me.polygons[:suave_desde]: p.use_smooth = True
    return me

CUBO_V = [(-.5,-.5,-.5),(.5,-.5,-.5),(.5,.5,-.5),(-.5,.5,-.5),
          (-.5,-.5,.5),(.5,-.5,.5),(.5,.5,.5),(-.5,.5,.5)]
CUBO_F = [(0,1,2,3),(4,7,6,5),(0,4,5,1),(1,5,6,2),(2,6,7,3),(3,7,4,0)]

def caja(nombre, x0, x1, y0, y1, z0, z1, material, coll, rot_z=0.0):
    sx, sy, sz = x1-x0, y1-y0, z1-z0
    me = _malla(nombre, [(v[0]*sx, v[1]*sy, v[2]*sz) for v in CUBO_V], CUBO_F, material)
    o = bpy.data.objects.new(nombre, me)
    o.location = ((x0+x1)/2, (y0+y1)/2, (z0+z1)/2)
    o.rotation_euler = (0, 0, rot_z)
    coll.objects.link(o); return o

def poligono(n, r, giro=0.0):
    return [(r*math.cos(giro + 2*math.pi*i/n), r*math.sin(giro + 2*math.pi*i/n)) for i in range(n)]

def prisma(nombre, pts, z0, z1, material, coll, suave=False):
    n = len(pts)
    vs = [(p[0], p[1], z0) for p in pts] + [(p[0], p[1], z1) for p in pts]
    fs = [(i, (i+1) % n, n+(i+1) % n, n+i) for i in range(n)]
    fs.append(tuple(range(n-1, -1, -1))); fs.append(tuple(range(n, 2*n)))
    me = _malla(nombre, vs, fs, material, suave_desde=(n if suave else None))
    o = bpy.data.objects.new(nombre, me); coll.objects.link(o); return o

def cilindro(nombre, x, y, z0, z1, r, material, coll, seg=20):
    return prisma(nombre, [(x+p[0], y+p[1]) for p in poligono(seg, r)], z0, z1, material, coll, suave=True)

def anillo(nombre, x, y, z0, z1, r_int, r_ext, material, coll, seg=32):
    vs, fs = [], []
    for i in range(seg):
        a = 2*math.pi*i/seg
        ca, sa = math.cos(a), math.sin(a)
        vs += [(x+r_int*ca, y+r_int*sa, z0), (x+r_ext*ca, y+r_ext*sa, z0),
               (x+r_int*ca, y+r_int*sa, z1), (x+r_ext*ca, y+r_ext*sa, z1)]
    for i in range(seg):
        a, b = 4*i, 4*((i+1) % seg)
        fs += [(a, b, b+1, a+1), (a+2, a+3, b+3, b+2),
               (a, a+2, b+2, b), (a+1, b+1, b+3, a+3)]
    me = _malla(nombre, vs, fs, material)
    o = bpy.data.objects.new(nombre, me); coll.objects.link(o); return o

def cortar(obj, cutter):
    m = obj.modifiers.new(f"Corte_{cutter.name}", 'BOOLEAN')
    m.operation, m.object = 'DIFFERENCE', cutter
    if hasattr(m, "solver"): m.solver = 'EXACT'
    cutter.display_type, cutter.hide_render = 'WIRE', True

def vacio(nombre, pos, coll, tam=0.6):
    o = bpy.data.objects.new(nombre, None)
    o.empty_display_size, o.empty_display_type = tam, 'PLAIN_AXES'
    o.location = pos; coll.objects.link(o); return o

# =======================================================================
limpiar()
escena = bpy.context.scene
escena.unit_settings.system = 'METRIC'

C_EST  = coleccion("Estructura")
C_PLAT = coleccion("Plataforma")
C_EQ   = coleccion("Equipamiento")
C_COL  = coleccion("Colisiones")
C_MRK  = coleccion("Marcadores")
C_AUX  = coleccion("Auxiliar")

MAT = {
 "casco":    mat("Mat_Casco",      (0.400, 0.415, 0.445), 0.70),
 "oscuro":   mat("Mat_CascoOsc",   (0.105, 0.118, 0.150), 0.62),
 "metal":    mat("Mat_Metal",      (0.330, 0.345, 0.375), 0.42, 0.85),
 "rejilla":  mat("Mat_Rejilla",    (0.150, 0.160, 0.180), 0.78),
 "amarillo": mat("Mat_Amarillo",   (0.780, 0.560, 0.045), 0.55),
 "naranja":  mat("Mat_Naranja",    (0.620, 0.230, 0.070), 0.55),
 "tuberia":  mat("Mat_Tuberia",    (0.420, 0.190, 0.110), 0.60, 0.35),
 "cian":     mat("Mat_LuzCian",    (0.20,0.75,0.95), 0.30, emis=((0.15,0.80,1.00), 14.0)),
 "blanca":   mat("Mat_LuzBlanca",  (0.95,0.97,1.00), 0.30, emis=((0.90,0.95,1.00), 9.0)),
 "roja":     mat("Mat_LuzRoja",    (0.90,0.10,0.08), 0.30, emis=((1.00,0.10,0.05), 8.0)),
 "verde":    mat("Mat_LuzVerde",   (0.20,0.90,0.30), 0.30, emis=((0.15,1.00,0.30), 6.0)),
 "pantalla": mat("Mat_Pantalla",   (0.03,0.10,0.06), 0.25, emis=((0.10,0.85,0.25), 3.0)),
 "campo":    mat("Mat_CampoFuerza",(0.35,0.80,0.95), 0.10, emis=((0.25,0.75,1.00), 1.6), alpha=0.16),
 "cristal":  mat("Mat_Cristal",   (0.42,0.55,0.62), 0.05, 0.0, alpha=0.13),
 "interior": mat("Mat_LuzInterior",(1.00,0.94,0.82), 0.30, emis=((1.00,0.92,0.78), 16.0)),
 "moqueta":  mat("Mat_Moqueta",   (0.245, 0.255, 0.280), 0.88),
}

# =======================================================================
# 1. CASCO DE LA SALA
# =======================================================================
S, G = SALA, 0.60                      # semiancho interior, grosor de muro
caja("Suelo_Bahia", -S-G, S+G, -S-G, S+G, -0.50, 0.0, MAT["casco"], C_EST)

techo = caja("Techo_Bahia", -S-G, S+G, -S-G, S+G, ALTO, ALTO+0.6, MAT["casco"], C_EST)
cort_techo = cilindro("Cort_Techo", 0, 0, ALTO-0.2, ALTO+0.8, R_HUECO, MAT["casco"], C_AUX, 32)
cortar(techo, cort_techo)

for nom, x0, x1, y0, y1 in (("N", -S-G, S+G,  S, S+G), ("S", -S-G, S+G, -S-G, -S),
                            ("E",  S, S+G, -S, S),     ("O", -S-G, -S, -S, S)):
    caja(f"Muro_{nom}", x0, x1, y0, y1, 0.0, ALTO, MAT["casco"], C_EST)

# nervios verticales y franjas horizontales
for i in range(-5, 6):
    d = i * 2.9
    if abs(d) > S - 1.2: continue
    caja(f"Nervio_N_{i}", d-0.35, d+0.35,  S-0.42,  S, 0.0, ALTO, MAT["oscuro"], C_EST)
    caja(f"Nervio_S_{i}", d-0.35, d+0.35, -S, -S+0.42, 0.0, ALTO, MAT["oscuro"], C_EST)
    caja(f"Nervio_E_{i}",  S-0.42,  S, d-0.35, d+0.35, 0.0, ALTO, MAT["oscuro"], C_EST)
    caja(f"Nervio_O_{i}", -S, -S+0.42, d-0.35, d+0.35, 0.0, ALTO, MAT["oscuro"], C_EST)
for z in (3.6, 11.4, 15.2):
    caja(f"Franja_N_{z}", -S, S,  S-0.30,  S, z, z+0.30, MAT["oscuro"], C_EST)
    caja(f"Franja_S_{z}", -S, S, -S, -S+0.30, z, z+0.30, MAT["oscuro"], C_EST)
    caja(f"Franja_E_{z}",  S-0.30,  S, -S, S, z, z+0.30, MAT["oscuro"], C_EST)
    caja(f"Franja_O_{z}", -S, -S+0.30, -S, S, z, z+0.30, MAT["oscuro"], C_EST)

# tiras de luz en los muros
for i in (-4, -2, 0, 2, 4):
    d = i * 2.9
    for nom, x0, x1, y0, y1 in (("N", d-1.15, d+1.15, S-0.46, S-0.30),
                                ("S", d-1.15, d+1.15, -S+0.30, -S+0.46),
                                ("E", S-0.46, S-0.30, d-1.15, d+1.15),
                                ("O", -S+0.30, -S+0.46, d-1.15, d+1.15)):
        caja(f"Luz_{nom}_{i}", x0, x1, y0, y1, 12.2, 12.55, MAT["blanca"], C_EST)

# =======================================================================
# 2. CUBIERTA DE ATERRIZAJE (nivel superior, con hueco central)
# =======================================================================
cub = caja("Cubierta_Superior", -S, S, -S, S, Z_CUBIERTA-0.60, Z_CUBIERTA, MAT["casco"], C_EST)
cort_cub = cilindro("Cort_Cubierta", 0, 0, Z_CUBIERTA-1.2, Z_CUBIERTA+0.4, R_HUECO, MAT["casco"], C_AUX, 32)
cortar(cub, cort_cub)

anillo("Cubierta_Borde", 0, 0, Z_CUBIERTA-0.72, Z_CUBIERTA+0.10, R_HUECO, R_HUECO+0.45, MAT["oscuro"], C_EST, 32)
anillo("Cubierta_Luz",   0, 0, Z_CUBIERTA+0.10, Z_CUBIERTA+0.16, R_HUECO+0.06, R_HUECO+0.40, MAT["cian"], C_EST, 32)

# baranda amarilla perimetral del hueco
R_BAR = R_HUECO + 0.85
for i in range(20):
    a = 2*math.pi*i/20
    x, y = R_BAR*math.cos(a), R_BAR*math.sin(a)
    caja(f"Poste_Cub_{i}", x-0.07, x+0.07, y-0.07, y+0.07, Z_CUBIERTA, Z_CUBIERTA+1.05, MAT["amarillo"], C_EST)
anillo("Baranda_Cub", 0, 0, Z_CUBIERTA+1.02, Z_CUBIERTA+1.14, R_BAR-0.07, R_BAR+0.07, MAT["amarillo"], C_EST, 40)

# =======================================================================
# 3. PASARELAS DEL NIVEL INFERIOR
# =======================================================================
pas = caja("Pasarelas", -S, S, -S, S, Z_PASARELA-0.35, Z_PASARELA, MAT["rejilla"], C_EST)
cort_pas = prisma("Cort_Pasarelas", poligono(8, R_PASARELA, math.pi/8), Z_PASARELA-0.9, Z_PASARELA+0.4,
                  MAT["casco"], C_AUX)
cortar(pas, cort_pas)

oct_bar = poligono(8, R_PASARELA + 0.30, math.pi/8)
for i, (x, y) in enumerate(oct_bar):
    caja(f"Poste_Pas_{i}", x-0.08, x+0.08, y-0.08, y+0.08, Z_PASARELA, Z_PASARELA+1.05, MAT["amarillo"], C_EST)
for i in range(8):
    x0, y0 = oct_bar[i]; x1, y1 = oct_bar[(i+1) % 8]
    cx, cy = (x0+x1)/2, (y0+y1)/2
    largo = math.hypot(x1-x0, y1-y0)
    ang = math.atan2(y1-y0, x1-x0)
    b = caja(f"Baranda_Pas_{i}", -largo/2, largo/2, -0.06, 0.06,
             Z_PASARELA+0.98, Z_PASARELA+1.10, MAT["amarillo"], C_EST, rot_z=ang)
    b.location = (cx, cy, Z_PASARELA+1.04)

# =======================================================================
# 4. PLATAFORMA ELEVADORA  (nodo movil, origen en su base)
# =======================================================================
plat = vacio("Plataforma_Elevador", (0.0, 0.0, Z_PLAT_BAJA), C_PLAT, 1.2)
OCT = poligono(8, R_PLAT, math.pi/8)

piezas = []
piezas.append(prisma("Plat_Cuerpo", OCT, 0.0, H_PLAT-0.10, MAT["oscuro"], C_PLAT))
piezas.append(prisma("Plat_Tapa",   poligono(8, R_PLAT-0.05, math.pi/8), H_PLAT-0.10, H_PLAT, MAT["casco"], C_PLAT))
piezas.append(prisma("Plat_Centro", poligono(8, 3.9, math.pi/8), H_PLAT, H_PLAT+0.03, MAT["rejilla"], C_PLAT))

# franjas de peligro alternadas alrededor del panel central
for i in range(48):
    a = 2*math.pi*i/48
    x, y = 5.30*math.cos(a), 5.30*math.sin(a)
    m = MAT["amarillo"] if i % 2 == 0 else MAT["oscuro"]
    b = caja(f"Plat_Franja_{i}", -0.29, 0.29, -0.78, 0.78, H_PLAT, H_PLAT+0.025, m, C_PLAT,
             rot_z=a - math.pi/2)
    b.location = (x, y, H_PLAT+0.012)
    piezas.append(b)

# balizas en los vertices del octogono
for i, (x, y) in enumerate(poligono(8, R_PLAT-0.55, math.pi/8)):
    m = MAT["roja"] if i % 2 == 0 else MAT["blanca"]
    piezas.append(caja(f"Plat_Baliza_{i}", x-0.28, x+0.28, y-0.28, y+0.28, H_PLAT, H_PLAT+0.10, m, C_PLAT))
anillo_luz = anillo("Plat_Luz_Borde", 0, 0, 0.16, 0.34, R_PLAT-0.62, R_PLAT-0.44, MAT["cian"], C_PLAT, 32)
piezas.append(anillo_luz)

col_plat = prisma("Plataforma-colonly", poligono(8, R_PLAT, math.pi/8), 0.0, H_PLAT, MAT["oscuro"], C_COL)
piezas.append(col_plat)

for p in piezas:
    p.parent = plat
    p.location = (p.location.x, p.location.y, p.location.z)   # coords locales = las de autor

# piston telescopico: origen en el suelo, se escala en Y (altura) desde Godot
piston = cilindro("Piston_Elevador", 0, 0, 0.0, 1.0, 1.15, MAT["metal"], C_PLAT, 16)
piston.location = (0, 0, 0)
cilindro("Piston_Base", 0, 0, 0.0, 0.55, 1.75, MAT["oscuro"], C_EST, 16)

# =======================================================================
# 5. EQUIPAMIENTO: brazos robot, consolas, tuberias
# =======================================================================
def brazo_robot(nombre, x, y, giro, pose=(0.55, -1.05, 0.75)):
    raiz = vacio(f"{nombre}", (x, y, Z_PASARELA), C_EQ, 0.4)
    raiz.rotation_euler = (0, 0, giro)
    partes = []
    partes.append(cilindro(f"{nombre}_Base", 0, 0, 0.0, 0.45, 0.78, MAT["oscuro"], C_EQ, 16))
    partes.append(caja(f"{nombre}_Torreta", -0.56, 0.56, -0.50, 0.50, 0.45, 1.18, MAT["naranja"], C_EQ))
    hombro = vacio(f"{nombre}_Hombro", (0, 0, 1.18), C_EQ, 0.2)
    hombro.rotation_euler = (0, pose[0], 0)
    b1 = caja(f"{nombre}_Brazo", -0.27, 0.27, -0.32, 0.32, -0.12, 2.20, MAT["naranja"], C_EQ)
    b1.parent = hombro; b1.location = (0, 0, 1.04)
    codo = vacio(f"{nombre}_Codo", (0, 0, 2.10), C_EQ, 0.2)
    codo.parent = hombro; codo.rotation_euler = (0, pose[1], 0)
    b2 = caja(f"{nombre}_Antebrazo", -0.22, 0.22, -0.25, 0.25, -0.09, 1.78, MAT["casco"], C_EQ)
    b2.parent = codo; b2.location = (0, 0, 0.845)
    mun = vacio(f"{nombre}_Muneca", (0, 0, 1.70), C_EQ, 0.15)
    mun.parent = codo; mun.rotation_euler = (0, pose[2], 0)
    for s in (1, -1):
        p = caja(f"{nombre}_Pinza_{s}", s*0.11, s*0.22, -0.15, 0.15, 0.0, 0.56, MAT["metal"], C_EQ)
        p.parent = mun; p.location = (0, 0, 0.28)
    hombro.parent = raiz; hombro.location = (0, 0, 1.18)
    for p in partes:
        p.parent = raiz
    return raiz

for i, (ang, pose) in enumerate((( math.pi*0.25, (0.80, -1.20, 0.70)),
                                 ( math.pi*0.75, (0.62, -0.95, 0.50)),
                                 (-math.pi*0.75, (0.92, -1.40, 0.85)),
                                 (-math.pi*0.25, (0.70, -1.05, 0.60)))):
    R = R_PASARELA + 4.1
    brazo_robot(f"Brazo_{i+1:02d}", R*math.cos(ang), R*math.sin(ang), ang + math.pi)

def consola(nombre, x, y, giro):
    raiz = vacio(nombre, (x, y, Z_PASARELA), C_EQ, 0.3)
    raiz.rotation_euler = (0, 0, giro)
    hijos = [
        caja(f"{nombre}_Cuerpo",  -0.75, 0.75, -0.45, 0.45, 0.0, 0.95, MAT["casco"], C_EQ),
        caja(f"{nombre}_Panel",   -0.75, 0.75, -0.45, 0.10, 0.95, 1.62, MAT["casco"], C_EQ),
        caja(f"{nombre}_Pantalla",-0.62, 0.62, -0.47, -0.40, 1.06, 1.52, MAT["pantalla"], C_EQ),
        caja(f"{nombre}_Teclado", -0.60, 0.60, -0.42, 0.02, 0.95, 1.00, MAT["oscuro"], C_EQ),
    ]
    for j, (dx, m) in enumerate(((-0.30, MAT["verde"]), (0.0, MAT["roja"]), (0.30, MAT["blanca"]))):
        hijos.append(caja(f"{nombre}_Boton_{j}", dx-0.09, dx+0.09, -0.20, -0.06, 1.00, 1.03, m, C_EQ))
    for h in hijos: h.parent = raiz
    return raiz

for i, (ang) in enumerate((0.12, 1.05, 2.10, 3.05, 4.15, 5.15)):
    R = S - 1.6
    consola(f"Consola_{i+1:02d}", R*math.cos(ang), R*math.sin(ang), ang + math.pi/2)

for i, z in enumerate((13.6, 14.4)):
    c = cilindro(f"Tuberia_E_{i}", 0, 0, -S+1.0, S-1.0, 0.24, MAT["tuberia"], C_EQ, 12)
    c.rotation_euler = (math.pi/2, 0, 0); c.location = (S-1.05, 0, z)
    c2 = cilindro(f"Tuberia_O_{i}", 0, 0, -S+1.0, S-1.0, 0.24, MAT["tuberia"], C_EQ, 12)
    c2.rotation_euler = (math.pi/2, 0, 0); c2.location = (-S+1.05, 0, z)

for i, (x, y) in enumerate(((-11.5, 11.0), (-9.6, 11.2), (11.8, -10.4))):
    caja(f"Caja_{i}", x-0.85, x+0.85, y-0.85, y+0.85, Z_PASARELA, Z_PASARELA+1.4, MAT["oscuro"], C_EQ)

# campo de fuerza del techo
cilindro("CampoFuerza", 0, 0, ALTO-2.6, ALTO+0.2, R_HUECO-0.05, MAT["campo"], C_EST, 32)

# --- pasarela intermedia perimetral (nivel 2)
Z_MEZ, W_MEZ = 4.30, 2.60
for nom, x0, x1, y0, y1 in (("N", -S, S, S-W_MEZ, S), ("S", -S, S, -S, -S+W_MEZ),
                            ("E", S-W_MEZ, S, -S+W_MEZ, S-W_MEZ),
                            ("O", -S, -S+W_MEZ, -S+W_MEZ, S-W_MEZ)):
    caja(f"Mezanina_{nom}", x0, x1, y0, y1, Z_MEZ-0.30, Z_MEZ, MAT["rejilla"], C_EST)
    caja(f"Mezanina{nom}-colonly", x0, x1, y0, y1, Z_MEZ-0.30, Z_MEZ, MAT["oscuro"], C_COL)
OFI_N, OFI_S = 8.90, 5.20      # semianchos ocupados por las oficinas
for i in range(-4, 5):
    d = i*3.4
    if abs(d) > OFI_N:
        caja(f"PosteMez_N_{i}", d-0.07, d+0.07, S-W_MEZ-0.07, S-W_MEZ+0.07, Z_MEZ, Z_MEZ+1.05,
             MAT["amarillo"], C_EST)
    if abs(d) > OFI_S:
        caja(f"PosteMez_S_{i}", d-0.07, d+0.07, -S+W_MEZ-0.07, -S+W_MEZ+0.07, Z_MEZ, Z_MEZ+1.05,
             MAT["amarillo"], C_EST)
    for nom, x, y in (("E", S-W_MEZ, d), ("O", -S+W_MEZ, d)):
        caja(f"PosteMez_{nom}_{i}", x-0.07, x+0.07, y-0.07, y+0.07, Z_MEZ, Z_MEZ+1.05,
             MAT["amarillo"], C_EST)
for lado, lim in (("N", OFI_N), ("S", OFI_S)):
    yb = (S-W_MEZ) if lado == "N" else (-S+W_MEZ)
    for k, (x0, x1) in enumerate(((-S, -lim), (lim, S))):
        caja(f"BarandaMez_{lado}_{k}", x0, x1, yb-0.06, yb+0.06,
             Z_MEZ+0.98, Z_MEZ+1.10, MAT["amarillo"], C_EST)
for nom, x0, x1, y0, y1 in (("E", S-W_MEZ-0.06, S-W_MEZ+0.06, -S, S),
                            ("O", -S+W_MEZ-0.06, -S+W_MEZ+0.06, -S, S)):
    caja(f"BarandaMez_{nom}", x0, x1, y0, y1, Z_MEZ+0.98, Z_MEZ+1.10, MAT["amarillo"], C_EST)
for nom, x0, x1, y0, y1 in (("N", -S, S, S-0.44, S-0.28), ("S", -S, S, -S+0.28, -S+0.44),
                            ("E", S-0.44, S-0.28, -S, S), ("O", -S+0.28, -S+0.44, -S, S)):
    caja(f"LuzBase_{nom}", x0, x1, y0, y1, Z_MEZ-0.30, Z_MEZ-0.16, MAT["cian"], C_EST)

# --- puerta de acceso al hangar (muro sur) y detalles de ambiente
caja("Puerta_Marco",  -2.60, 2.60, -S-0.05, -S+0.35, Z_PASARELA, Z_PASARELA+4.30, MAT["oscuro"], C_EST)
caja("Puerta_Hoja_I", -2.10, -0.06, -S+0.30, -S+0.46, Z_PASARELA, Z_PASARELA+3.85, MAT["metal"], C_EST)
caja("Puerta_Hoja_D",  0.06, 2.10, -S+0.30, -S+0.46, Z_PASARELA, Z_PASARELA+3.85, MAT["metal"], C_EST)
caja("Puerta_Luz",    -2.60, 2.60, -S+0.30, -S+0.42, Z_PASARELA+4.30, Z_PASARELA+4.42, MAT["cian"], C_EST)
for i, dx in enumerate((-3.15, 3.15)):
    caja(f"Puerta_Baliza_{i}", dx-0.16, dx+0.16, -S+0.30, -S+0.44,
         Z_PASARELA+3.4, Z_PASARELA+3.72, MAT["roja"], C_EST)

# franjas de peligro en el suelo delante de la puerta
for i in range(9):
    x = -2.4 + i*0.6
    caja(f"Suelo_Franja_{i}", x, x+0.34, -S+0.5, -S+2.1, Z_PASARELA, Z_PASARELA+0.02,
         MAT["amarillo"], C_EST)

# columnas estructurales en las esquinas
for sx in (-1, 1):
    for sy in (-1, 1):
        caja(f"Columna_{sx}_{sy}", sx*12.2-0.55, sx*12.2+0.55, sy*12.2-0.55, sy*12.2+0.55,
             0.0, Z_CUBIERTA-0.60, MAT["oscuro"], C_EST)

# bidones y contenedores repartidos por el nivel inferior
for i, (x, y, r) in enumerate(((-12.4, 6.2, 0.0), (-11.6, 4.4, 0.0), (12.1, 7.4, 0.6),
                               (10.6, -12.2, 0.3), (-12.8, -9.0, 0.0))):
    cilindro(f"Bidon_{i}", x, y, Z_PASARELA, Z_PASARELA+1.15, 0.55, MAT["tuberia"], C_EQ, 12)
for i, (x, y) in enumerate(((-13.0, 1.0), (13.2, 2.6), (-6.0, 13.3), (5.2, 13.4))):
    caja(f"Contenedor_{i}", x-1.35, x+1.35, y-0.95, y+0.95, Z_PASARELA, Z_PASARELA+1.10,
         MAT["metal"], C_EQ)
    caja(f"Contenedor_Tapa_{i}", x-1.40, x+1.40, y-1.00, y+1.00, Z_PASARELA+1.10,
         Z_PASARELA+1.22, MAT["oscuro"], C_EQ)

# =======================================================================
# 5b. OFICINAS ACRISTALADAS (vuelan sobre la bahia desde la mezanina)
# =======================================================================
def bloque_oficinas(nombre, ancho, y_frente, y_fondo, z0, z1, invertido=False):
    """Caja acristalada asomada a la bahia. y_frente es la cara de cristal."""
    sg = -1.0 if invertido else 1.0
    yf, yb = sg*y_frente, sg*y_fondo
    a = ancho/2
    lo, hi = (min(yf, yb), max(yf, yb))
    caja(f"{nombre}_Suelo",  -a-0.25, a+0.25, lo, hi, z0-0.30, z0, MAT["oscuro"], C_EST)
    caja(f"{nombre}_Moqueta",-a, a, lo+0.12, hi, z0, z0+0.04, MAT["moqueta"], C_EST)
    caja(f"{nombre}_Techo",  -a-0.25, a+0.25, lo, hi, z1, z1+0.30, MAT["oscuro"], C_EST)
    for sx in (-1, 1):
        caja(f"{nombre}_Lateral_{sx}", sx*a, sx*(a+0.25), lo, hi, z0, z1, MAT["casco"], C_EST)
    # antepecho, cristal y montantes
    caja(f"{nombre}_Antepecho", -a, a, yf-sg*0.14, yf, z0, z0+0.48, MAT["casco"], C_EST)
    caja(f"{nombre}_Cristal",   -a, a, yf-sg*0.07, yf, z0+0.48, z1-0.16, MAT["cristal"], C_EST)
    caja(f"{nombre}_Dintel",    -a, a, yf-sg*0.16, yf, z1-0.16, z1, MAT["casco"], C_EST)
    n_mont = max(2, int(ancho // 2.1))
    for i in range(n_mont + 1):
        x = -a + i*(ancho/n_mont)
        caja(f"{nombre}_Montante_{i}", x-0.09, x+0.09, yf-sg*0.17, yf, z0+0.48, z1-0.16,
             MAT["casco"], C_EST)
    # interior visible: luminaria corrida, escritorios y sillas
    caja(f"{nombre}_Luminaria", -a+0.6, a-0.6, (lo+hi)/2-0.30, (lo+hi)/2+0.30, z1-0.28, z1-0.16,
         MAT["interior"], C_EST)
    for i in range(3):
        x = -a + (i+0.5)*(ancho/3)
        m0, m1 = sorted((yf + sg*0.75, yf + sg*1.45))
        caja(f"{nombre}_Mesa_{i}", x-0.95, x+0.95, m0, m1, z0+0.70, z0+0.78, MAT["casco"], C_EST)
        p0, p1 = sorted((yf + sg*1.38, yf + sg*1.44))
        caja(f"{nombre}_Monitor_{i}", x-0.55, x+0.55, p0, p1, z0+0.78, z0+1.28,
             MAT["pantalla"], C_EST)
        c0, c1 = sorted((yf + sg*1.70, yf + sg*2.20))
        caja(f"{nombre}_Silla_{i}", x-0.28, x+0.28, c0, c1, z0+0.04, z0+1.05, MAT["oscuro"], C_EST)
    caja(f"{nombre}-colonly", -a-0.25, a+0.25, lo, hi, z0-0.30, z1, MAT["oscuro"], C_COL)

bloque_oficinas("Oficinas_N", 17.0, 11.0, S, Z_MEZ, Z_CUBIERTA-0.62)
bloque_oficinas("Oficinas_S",  9.6, 11.6, S, Z_MEZ, Z_CUBIERTA-0.62, invertido=True)
OFICINAS_LUZ = [("Oficinas_N", 0.0, 13.2), ("Oficinas_S", 0.0, -13.4)]

# =======================================================================
# 6. COLISIONES SIMPLES  (sufijo -colonly: Godot crea StaticBody y borra la malla)
# =======================================================================
caja("Suelo-colonly", -S, S, -S, S, -0.30, 0.0, MAT["oscuro"], C_COL)
for nom, x0, x1, y0, y1 in (("N", -S-G, S+G, S, S+G), ("S", -S-G, S+G, -S-G, -S),
                            ("E", S, S+G, -S, S), ("O", -S-G, -S, -S, S)):
    caja(f"Muro{nom}-colonly", x0, x1, y0, y1, 0.0, ALTO, MAT["oscuro"], C_COL)
# cubierta superior: cuatro losas que rodean el hueco
H = R_HUECO
for nom, x0, x1, y0, y1 in (("N", -S, S, H, S), ("S", -S, S, -S, -H),
                            ("E", H, S, -H, H), ("O", -S, -H, -H, H)):
    caja(f"Cubierta{nom}-colonly", x0, x1, y0, y1, Z_CUBIERTA-0.60, Z_CUBIERTA, MAT["oscuro"], C_COL)
P = R_PASARELA
for nom, x0, x1, y0, y1 in (("N", -S, S, P, S), ("S", -S, S, -S, -P),
                            ("E", P, S, -P, P), ("O", -S, -P, -P, P)):
    caja(f"Pasarela{nom}-colonly", x0, x1, y0, y1, Z_PASARELA-0.35, Z_PASARELA, MAT["oscuro"], C_COL)

# =======================================================================
# 7. MARCADORES para Godot
# =======================================================================
vacio("M_Plat_Abajo",    (0.0, 0.0, Z_PLAT_BAJA), C_MRK, 1.0)
vacio("M_Plat_Arriba",   (0.0, 0.0, Z_PLAT_ALTA), C_MRK, 1.0)
vacio("M_Dock_Nave",     (0.0, 0.0, Z_CUBIERTA + 0.1), C_MRK, 1.5)
vacio("M_Spawn_Jugador", (0.0, -11.0, Z_PASARELA), C_MRK, 0.8)
vacio("M_Salida",        (0.0, -S + 0.7, Z_PASARELA), C_MRK, 0.8)
vacio("M_Camara_Cine",   (-13.5, -14.5, 12.5), C_MRK, 0.8)

print("[HANGAR] geometria construida:", len(bpy.data.objects), "objetos")

# =======================================================================
# 8. LUCES Y CAMARA (solo para la previsualizacion; no se exportan)
# =======================================================================
def luz(nombre, tipo, pos, energia, color=(1,1,1), tam=4.0, rot=(0,0,0)):
    d = bpy.data.lights.new(nombre, type=tipo)
    d.energy, d.color = energia, color
    if tipo == 'AREA': d.size = tam
    o = bpy.data.objects.new(nombre, d); o.location = pos; o.rotation_euler = rot
    C_AUX.objects.link(o); return o

mundo = bpy.data.worlds.new("Mundo"); mundo.use_nodes = True
mundo.node_tree.nodes["Background"].inputs[0].default_value = (0.012, 0.016, 0.026, 1)
mundo.node_tree.nodes["Background"].inputs[1].default_value = 1.0
escena.world = mundo

luz("Key",    'AREA', (0.0, 0.0, ALTO - 3.0), 7000.0, (0.75, 0.90, 1.00), 12.0)
luz("Relleno",'AREA', (-11.0, -11.0, 11.0), 2600.0, (0.85, 0.90, 1.00), 8.0, (math.radians(58), 0, math.radians(-45)))
luz("Pit",    'AREA', (0.0, 0.0, 7.0), 4200.0, (0.80, 0.88, 1.00), 11.0)
for _n, _x, _y in OFICINAS_LUZ:
    luz(f"LuzOfi_{_n}", 'AREA', (_x, _y, Z_CUBIERTA-1.10), 5200.0, (1.00, 0.93, 0.80), 5.0)

cd = bpy.data.cameras.new("Cam_Preview"); cd.lens = 20
cam = bpy.data.objects.new("Cam_Preview", cd)
cam.location = (0.0, -12.6, 3.2)
d = Vector((0.0, 1.0, 4.6)) - cam.location
cam.rotation_euler = d.to_track_quat('-Z', 'Y').to_euler('XYZ')
C_AUX.objects.link(cam)
escena.camera = cam

escena.render.engine = 'BLENDER_EEVEE'
if hasattr(escena.eevee, "taa_render_samples"): escena.eevee.taa_render_samples = 96
if hasattr(escena.eevee, "use_raytracing"): escena.eevee.use_raytracing = True
escena.render.resolution_x, escena.render.resolution_y = 1600, 1000
escena.view_settings.view_transform = 'AgX'
escena.view_settings.exposure = 0.4

# =======================================================================
# 9. EXPORTACION
# =======================================================================
def exportar():
    os.makedirs(ASSETS, exist_ok=True)
    bpy.ops.export_scene.gltf(
        filepath=EXPORT,
        export_format='GLB',
        use_renderable=True,      # deja fuera los cortadores booleanos
        export_apply=True,        # aplica modificadores: sin esto los booleanos se pierden
        export_cameras=False,
        export_lights=False,
        export_yup=True,
        export_materials='EXPORT',
        export_extras=True,
    )
    print(f"[HANGAR] exportado -> {EXPORT}")

def previsualizar():
    os.makedirs(PREVIEWS, exist_ok=True)
    escena.render.filepath = PREVIEW
    bpy.ops.render.render(write_still=True)
    print(f"[HANGAR] preview -> {PREVIEW}")

if __name__ == "__main__":
    if bpy.app.background:
        previsualizar()
        exportar()
