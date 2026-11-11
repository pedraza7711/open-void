# EL FPS: las cuatro armas de mano y las animaciones en primera persona, sobre el esqueleto del
# PERSONAJE (el mismo de todos los atuendos). Godot (client/scripts/fps/ViewModel.gd) viste ese
# esqueleto con la ropa que lleve el piloto -solo los triangulos de hombros, brazos y manos- y le
# pone estas animaciones: las mangas, los guantes y la piel son siempre los del atuendo.
#
#     E:/BLENDER/blender.exe -b --python "E:/naves mmo/tools/blender_fps.py"
#   o con Blender abierto y el MCP:  exec(open(r"E:\naves mmo\tools\blender_fps.py", encoding="utf-8").read())
#   (con SOLO_CONSTRUIR=True monta la escena "FPS" y no exporta).
#
# SALE, por cuerpo (masculino y femenino: los brazos miden distinto y el IK se hornea para cada uno):
# client/assets/fps/fps_<cuerpo>.glb (el esqueleto, una malla de manos para que Godot cree el
# Skeleton3D, las armas colgadas del hueso RightHand y las animaciones "<arma>_<accion>") y
# client/assets/fps/fps_<cuerpo>.json (donde estan los ojos y, por arma, la mira, la boca y los
# tiempos de la recarga).
#
# COMO SE HACE CADA ANIMACION. La pose de cada mano sobre el arma no se inventa: sale de las
# animaciones "Apuntar_Pistola" y "Apuntar_Rifle" del propio personaje. De ellas se mide el PUÑO
# (el eje que forman los dedos al cerrar y su centro) y con el se define el marco de cada arma: la
# empuñadura pasa por el centro del puño, el cañon va hacia donde apuntaria el indice y la culata se
# inclina 15 grados atras. Las armas se modelan en ese marco, asi que la mano siempre las agarra.
# Luego un objeto vacio FPS_Arma se anima delante de la camara (los ojos) y los brazos lo siguen
# con IK; la mano derecha va pegada al arma, la izquierda a su agarre (o al cargador al recargar).
# Al final se hornea la pose de los huesos en una accion por animacion.
#
# EJES (Blender): el personaje mira a -Y, con +Z arriba; su derecha es -X. En el marco de un arma:
# +Y hacia la boca, +Z arriba, origen en el centro de la empuñadura.

import bpy
import bmesh
import json
import math
import os
from mathutils import Vector, Matrix, Quaternion, Euler

_ruta_base = r"E:\naves mmo\tools\blender_decoracion.py"
_texto = open(_ruta_base, encoding="utf-8").read()
_corte = _texto.index("# id, funcion, nombre, categoria")
_espacio = {}
exec(_texto[:_corte], _espacio)
material = _espacio["material"]
Pieza = _espacio["Pieza"]

SALIDA = r"E:\naves mmo\client\assets\fps"
CUERPOS = {"masculino": r"E:\naves mmo\client\personaje\exportados\Personaje_Masculino.glb",
           "femenino": r"E:\naves mmo\client\personaje\exportados\Personaje_Femenino.glb"}
os.makedirs(SALIDA, exist_ok=True)
FPS = 30
ESCENA = "FPS"

MT = {
    "osc": material("fps_arma_osc", (0.045, 0.047, 0.05), 0.5, 0.4),
    "gris": material("fps_arma_gris", (0.24, 0.25, 0.26), 0.35, 0.85),
    "claro": material("fps_arma_clara", (0.55, 0.56, 0.57), 0.3, 0.9),
    "polimero": material("fps_arma_polimero", (0.085, 0.085, 0.09), 0.78, 0.0),
    "goma": material("fps_goma", (0.03, 0.03, 0.03), 0.9),
    "acento": material("fps_acento", (0.85, 0.40, 0.07), 0.55, 0.2),
    "oro": material("fps_oro", (0.80, 0.63, 0.22), 0.32, 0.9),
    "oro_mate": material("fps_oro_mate", (0.62, 0.49, 0.18), 0.55, 0.7),
    "cristal": material("fps_cristal", (0.02, 0.04, 0.06), 0.03, 0.2),
    "lente": material("fps_lente", (0.2, 0.5, 0.6), 0.02, 0.0, (0.05, 0.25, 0.3), 0.6),
    "luz": material("fps_luz", (0.3, 0.9, 1.0), 0.3, 0.0, (0.2, 0.85, 1.0), 4.0),
    "luna": material("fps_luna", (1.0, 0.75, 0.35), 0.3, 0.0, (1.0, 0.62, 0.22), 6.0),
    "e_naranja": material("fps_energia_naranja", (1.0, 0.6, 0.25), 0.3, 0.0, (1.0, 0.5, 0.15), 6.0),
    "e_cian": material("fps_energia_cian", (0.5, 0.9, 1.0), 0.3, 0.0, (0.35, 0.85, 1.0), 6.0),
    "e_violeta": material("fps_energia_violeta", (0.8, 0.5, 1.0), 0.3, 0.0, (0.7, 0.4, 1.0), 6.0),
    "rojo": material("fps_rojo", (1.0, 0.1, 0.05), 0.3, 0.0, (1.0, 0.08, 0.03), 5.0),
}
NMT = list(MT.keys())


# ============================================================ geometria en un marco
class Malla(Pieza):
    """Pieza que dibuja en un marco cualquiera (self.M): cajas giradas, cuñas, tubos."""

    def __init__(self):
        super().__init__([MT[k] for k in NMT])
        self.M = Matrix.Identity(4)

    def mi(self, k):
        return NMT.index(k)

    def P(self, x, y, z):
        q = self.M @ Vector((x, y, z))
        return (q.x, q.y, q.z)

    def caja(self, x0, x1, y0, y1, z0, z1, k):
        self.cuña(x0, x1, y0, y1, z0, z1, k)

    def cuña(self, x0, x1, y0, y1, z0, z1, k, arriba=(0, 0, 0, 0), abajo=(0, 0, 0, 0)):
        """Caja con la cara de arriba (y la de abajo) metidas hacia dentro: (x0, x1, y0, y1)."""
        a, b, c, d = arriba
        e, f, g, h = abajo
        pts = [self.P(x0 + e, y0 + g, z0), self.P(x1 - f, y0 + g, z0), self.P(x1 - f, y1 - h, z0), self.P(x0 + e, y1 - h, z0),
               self.P(x0 + a, y0 + c, z1), self.P(x1 - b, y0 + c, z1), self.P(x1 - b, y1 - d, z1), self.P(x0 + a, y1 - d, z1)]
        self.hexa(pts, self.mi(k))

    def tubo_(self, p0, p1, r0, r1, k, lados=14):
        self.tubo(self.P(*p0), self.P(*p1), r0, r1, self.mi(k), lados=lados)

    def anillo_(self, p0, p1, r_ext, r_int, k, lados=16):
        """Un aro (tubo hueco corto) entre p0 y p1."""
        self.tubo_(p0, p1, r_ext, r_ext, k, lados)

    def disco(self, c, eje, r, k, lados=16, grosor=0.0015):
        c = Vector(c)
        e = Vector(eje).normalized()
        self.tubo_(tuple(c - e * grosor / 2), tuple(c + e * grosor / 2), r, r, k, lados)

    def objeto(self, nombre, bisel=0.0012):
        me = bpy.data.meshes.new(nombre)
        me.from_pydata(self.v, [], [f[0] for f in self.f])
        for m in self.mats:
            me.materials.append(m)
        for p, (_, mi) in zip(me.polygons, self.f):
            p.material_index = mi
        bm = bmesh.new()
        bm.from_mesh(me)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bm.edges.ensure_lookup_table()
        vivas = [e for e in bm.edges if len(e.link_faces) == 2 and e.calc_face_angle(0.0) > 0.87]
        if vivas and bisel > 0:
            try:
                bmesh.ops.bevel(bm, geom=vivas, offset=bisel, offset_type='OFFSET', segments=2,
                                affect='EDGES', clamp_overlap=True)
            except Exception:
                pass
        bm.to_mesh(me)
        bm.free()
        for p in me.polygons:
            p.use_smooth = True
        try:
            me.set_sharp_from_angle(angle=math.radians(35))
        except Exception:
            pass
        ob = bpy.data.objects.new(nombre, me)
        ESC[0].collection.objects.link(ob)
        return ob


ESC = [None]   # la escena de trabajo
INCLINA = math.radians(15)   # lo que se inclina atras la empuñadura


def empuñadura(g, alto, ancho, fondo, k, k_goma="goma", y0=0.0, inclina=INCLINA):
    """La empuñadura: inclinada `inclina` hacia atras, centrada en el puño (origen)."""
    M0 = g.M
    g.M = M0 @ Matrix.Translation(Vector((0, y0, 0))) @ Matrix.Rotation(-inclina, 4, 'X')
    g.cuña(-ancho / 2, ancho / 2, -fondo / 2, fondo / 2, -alto * 0.58, alto * 0.42, k, abajo=(0.001, 0.001, 0.002, 0.002))
    # Cachas de goma a los lados
    g.caja(-ancho / 2 - 0.0012, -ancho / 2 + 0.001, -fondo * 0.42, fondo * 0.38, -alto * 0.5, alto * 0.25, k_goma)
    g.caja(ancho / 2 - 0.001, ancho / 2 + 0.0012, -fondo * 0.42, fondo * 0.38, -alto * 0.5, alto * 0.25, k_goma)
    for i in range(5):
        z = -alto * 0.45 + i * alto * 0.15
        g.caja(-ancho / 2 - 0.0018, ancho / 2 + 0.0018, -fondo * 0.15, fondo * 0.1, z, z + 0.004, k_goma)
    g.M = M0


def guardamonte(g, y0, y1, z_alto, z_bajo, r=0.0022, k="osc"):
    """El arco del guardamonte, de la empuñadura hacia delante."""
    g.tubo_((0, y0, z_bajo), (0, y1 - 0.006, z_bajo), r, r, k, 8)
    g.tubo_((0, y1 - 0.006, z_bajo), (0, y1, z_bajo + 0.008), r, r, k, 8)
    g.tubo_((0, y1, z_bajo + 0.008), (0, y1, z_alto), r, r, k, 8)


# ============================================================ las armas
# Cada constructor devuelve {nodo: objeto} en el marco del arma; "cuerpo" es el padre de los demas.

def pistola_ligera():
    pz = {}
    g = Malla()
    empuñadura(g, 0.105, 0.027, 0.040, "polimero")
    g.cuña(-0.0135, 0.0135, -0.050, 0.110, 0.030, 0.056, "osc", arriba=(0.001, 0.001, 0, 0))       # armazon
    g.caja(-0.010, 0.010, 0.070, 0.112, 0.020, 0.030, "osc")                                        # carril
    for i in range(3):
        g.caja(-0.0105, 0.0105, 0.078 + i * 0.011, 0.084 + i * 0.011, 0.017, 0.021, "gris")
    guardamonte(g, 0.016, 0.062, 0.030, 0.006)
    g.caja(-0.0138, -0.0128, 0.0, 0.026, 0.040, 0.045, "acento")                                    # palanca
    pz["cuerpo"] = g.objeto("pistola_ligera")
    # Corredera
    g = Malla()
    g.cuña(-0.0155, 0.0155, -0.058, 0.150, 0.056, 0.090, "gris", arriba=(0.004, 0.004, 0.004, 0.006))
    for i in range(7):
        y = -0.052 + i * 0.006
        g.caja(-0.0158, 0.0158, y, y + 0.0028, 0.062, 0.084, "osc")                                 # estrias
    g.caja(-0.0158, -0.0150, 0.020, 0.120, 0.066, 0.072, "e_naranja")                              # ventana de energia
    g.caja(0.0150, 0.0158, 0.020, 0.120, 0.066, 0.072, "e_naranja")
    g.caja(-0.007, -0.003, -0.056, -0.046, 0.090, 0.098, "osc")                                     # alza
    g.caja(0.003, 0.007, -0.056, -0.046, 0.090, 0.098, "osc")
    g.caja(-0.0018, 0.0018, 0.128, 0.136, 0.090, 0.097, "osc")                                      # punto de mira
    g.disco((0, 0.1305, 0.0965), (0, 1, 0), 0.0012, "luz", lados=8)
    g.tubo_((0, 0.150, 0.072), (0, 0.170, 0.072), 0.0105, 0.0095, "osc", 16)                         # emisor
    g.anillo_((0, 0.160, 0.072), (0, 0.164, 0.072), 0.011, 0.008, "acento", 16)
    g.disco((0, 0.1705, 0.072), (0, 1, 0), 0.006, "e_naranja", lados=16)
    pz["corredera"] = g.objeto("pistola_ligera_corredera")
    # Celula (entra por abajo de la empuñadura)
    g = Malla()
    g.M = Matrix.Rotation(-INCLINA, 4, 'X')
    g.cuña(-0.011, 0.011, -0.017, 0.017, -0.075, -0.040, "osc", abajo=(0.001, 0.001, 0.001, 0.001))
    g.caja(-0.0115, 0.0115, -0.012, 0.012, -0.070, -0.058, "e_naranja")
    g.caja(-0.0125, 0.0125, -0.018, 0.018, -0.079, -0.074, "acento")
    pz["cargador"] = g.objeto("pistola_ligera_cargador")
    g = Malla()
    g.cuña(-0.003, 0.003, 0.028, 0.036, 0.012, 0.031, "gris")
    pz["gatillo"] = g.objeto("pistola_ligera_gatillo")
    return pz


def blaster():
    pz = {}
    g = Malla()
    empuñadura(g, 0.112, 0.031, 0.045, "polimero")
    g.cuña(-0.017, 0.017, -0.060, 0.120, 0.028, 0.060, "osc", arriba=(0.002, 0.002, 0, 0))
    guardamonte(g, 0.018, 0.068, 0.028, 0.004, r=0.0028)
    # Bobina: el cilindro de arriba con aros cian
    g.tubo_((0, -0.040, 0.092), (0, 0.170, 0.092), 0.019, 0.017, "gris", 18)
    for i in range(6):
        y = -0.010 + i * 0.026
        g.anillo_((0, y, 0.092), (0, y + 0.008, 0.092), 0.0205, 0.017, "osc", 18)
        g.anillo_((0, y + 0.010, 0.092), (0, y + 0.013, 0.092), 0.0198, 0.017, "e_cian", 18)
    g.cuña(-0.019, 0.019, -0.065, 0.135, 0.058, 0.080, "gris", arriba=(0.003, 0.003, 0, 0.01))
    for s in (-1, 1):
        for i in range(4):
            y = 0.02 + i * 0.022
            g.caja(s * 0.0195 - 0.001, s * 0.0195 + 0.001, y, y + 0.012, 0.062, 0.076, "osc")      # rejillas
    g.tubo_((0, 0.170, 0.092), (0, 0.205, 0.092), 0.014, 0.012, "osc", 16)
    g.disco((0, 0.2055, 0.092), (0, 1, 0), 0.008, "e_cian", lados=16)
    g.caja(-0.003, 0.003, -0.070, -0.058, 0.111, 0.120, "osc")                                       # alza
    g.caja(-0.002, 0.002, 0.150, 0.158, 0.110, 0.118, "osc")
    g.disco((0, 0.1505, 0.1155), (0, 1, 0), 0.0013, "e_cian", lados=8)
    pz["cuerpo"] = g.objeto("blaster")
    g = Malla()
    # Celula de arriba-atras (se cambia por encima)
    g.cuña(-0.013, 0.013, -0.098, -0.060, 0.062, 0.100, "osc", arriba=(0.002, 0.002, 0.003, 0.003))
    g.caja(-0.0135, 0.0135, -0.093, -0.066, 0.072, 0.092, "e_cian")
    pz["cargador"] = g.objeto("blaster_cargador")
    g = Malla()
    g.cuña(-0.0032, 0.0032, 0.030, 0.039, 0.010, 0.029, "gris")
    pz["gatillo"] = g.objeto("blaster_gatillo")
    g = Malla()
    g.caja(-0.021, -0.017, 0.040, 0.070, 0.046, 0.054, "acento")                                    # palanca de carga
    pz["corredera"] = g.objeto("blaster_corredera")
    return pz


def rifle_pulsos():
    pz = {}
    g = Malla()
    empuñadura(g, 0.105, 0.028, 0.040, "polimero")
    # Cajon de mecanismos
    g.cuña(-0.022, 0.022, -0.100, 0.290, 0.028, 0.098, "osc", arriba=(0.004, 0.004, 0.0, 0.02))
    g.cuña(-0.023, 0.023, -0.060, 0.240, 0.060, 0.090, "gris", arriba=(0.003, 0.003, 0.0, 0.0))
    for s in (-1, 1):
        g.caja(s * 0.0232 - 0.001, s * 0.0232 + 0.001, 0.120, 0.230, 0.066, 0.072, "e_violeta")
        g.caja(s * 0.0232 - 0.001, s * 0.0232 + 0.001, 0.0, 0.10, 0.040, 0.054, "polimero")
    guardamonte(g, 0.016, 0.066, 0.028, 0.004, r=0.0026)
    # Riel y visor holografico
    g.caja(-0.010, 0.010, -0.040, 0.250, 0.098, 0.104, "gris")
    for i in range(14):
        y = -0.035 + i * 0.02
        g.caja(-0.011, 0.011, y, y + 0.008, 0.104, 0.108, "osc")
    g.cuña(-0.014, 0.014, 0.040, 0.120, 0.104, 0.116, "osc")
    for s in (-1, 1):
        g.caja(s * 0.016 - 0.0025, s * 0.016 + 0.0025, 0.098, 0.106, 0.116, 0.160, "osc")
    g.caja(-0.0185, 0.0185, 0.098, 0.106, 0.156, 0.162, "osc")
    g.caja(-0.0135, 0.0135, 0.1015, 0.1025, 0.118, 0.156, "lente")
    g.disco((0, 0.1012, 0.138), (0, 1, 0), 0.0018, "rojo", lados=8)
    # Guardamanos y cañon
    g.cuña(-0.020, 0.020, 0.290, 0.470, 0.030, 0.090, "polimero", arriba=(0.003, 0.003, 0, 0.004), abajo=(0.003, 0.003, 0, 0))
    for i in range(6):
        y = 0.30 + i * 0.026
        for s in (-1, 1):
            g.caja(s * 0.0205 - 0.001, s * 0.0205 + 0.001, y, y + 0.014, 0.050, 0.070, "osc")
    g.tubo_((0, 0.47, 0.066), (0, 0.535, 0.066), 0.012, 0.011, "osc", 16)
    g.anillo_((0, 0.505, 0.066), (0, 0.512, 0.066), 0.0135, 0.011, "e_violeta", 16)
    g.tubo_((0, 0.535, 0.066), (0, 0.560, 0.066), 0.0145, 0.0145, "gris", 8)
    g.disco((0, 0.5605, 0.066), (0, 1, 0), 0.007, "e_violeta", lados=16)
    # Empuñadura delantera (para la izquierda)
    M0 = g.M
    g.M = Matrix.Translation(Vector((0, 0.165, 0.0))) @ Matrix.Rotation(INCLINA * 0.6, 4, 'X')
    g.cuña(-0.0125, 0.0125, -0.017, 0.017, -0.075, 0.034, "polimero", abajo=(0.001, 0.001, 0.002, 0.002))
    g.caja(-0.0135, 0.0135, -0.018, 0.018, -0.083, -0.075, "osc")
    g.M = M0
    # Culata
    g.cuña(-0.019, 0.019, -0.330, -0.100, 0.020, 0.088, "polimero", arriba=(0.002, 0.002, 0.03, 0.0))
    g.caja(-0.020, 0.020, -0.345, -0.325, 0.000, 0.090, "goma")
    g.caja(-0.0195, 0.0195, -0.300, -0.140, 0.040, 0.060, "osc")
    pz["cuerpo"] = g.objeto("rifle_pulsos")
    g = Malla()
    g.M = Matrix.Translation(Vector((0, 0.082, 0.03))) @ Matrix.Rotation(-math.radians(8), 4, 'X')
    g.cuña(-0.012, 0.012, -0.020, 0.020, -0.10, 0.0, "osc", abajo=(0.001, 0.001, 0.002, 0.002))
    g.caja(-0.0125, 0.0125, -0.014, 0.014, -0.085, -0.025, "e_violeta")
    pz["cargador"] = g.objeto("rifle_pulsos_cargador")
    g = Malla()
    g.cuña(-0.003, 0.003, 0.028, 0.036, 0.010, 0.030, "gris")
    pz["gatillo"] = g.objeto("rifle_pulsos_gatillo")
    g = Malla()
    g.caja(0.0232, 0.0285, 0.150, 0.172, 0.074, 0.082, "acento")                                    # palanca de carga
    pz["corredera"] = g.objeto("rifle_pulsos_corredera")
    return pz


def rifle_precision():
    """El «Moonsight» de la lamina: cuerpo dorado, culata y empuñaduras negras, visor sobre el
    cajon, y cinco luces de fases lunares en el costado."""
    pz = {}
    g = Malla()
    empuñadura(g, 0.108, 0.029, 0.042, "polimero")
    # Cajon: base negra y tapa dorada
    g.cuña(-0.022, 0.022, -0.110, 0.330, 0.025, 0.070, "osc", arriba=(0.002, 0.002, 0, 0))
    g.cuña(-0.0235, 0.0235, -0.100, 0.320, 0.068, 0.108, "oro", arriba=(0.006, 0.006, 0.01, 0.01))
    for s in (-1, 1):
        # Ventana negra con las fases lunares
        x = s * 0.0236
        g.caja(x - 0.0008, x + 0.0008, 0.050, 0.205, 0.072, 0.098, "osc")
        for i, r in enumerate((0.0075, 0.0085, 0.0095, 0.0085, 0.0075)):
            y = 0.065 + i * 0.031
            g.disco((x + s * 0.0006, y, 0.085), (1, 0, 0), r, "luna", lados=18)
            if i in (0, 1):
                g.disco((x + s * 0.0012, y + r * 0.45, 0.085), (1, 0, 0), r * 0.85, "osc", lados=18)    # creciente
            if i in (3, 4):
                g.disco((x + s * 0.0012, y - r * 0.45, 0.085), (1, 0, 0), r * 0.85, "osc", lados=18)    # menguante
    guardamonte(g, 0.016, 0.070, 0.026, 0.002, r=0.0028)
    # Zona de giro (el aro negro entre cajon y cañon de la lamina)
    for i in range(4):
        y = 0.330 + i * 0.008
        g.tubo_((0, y, 0.066), (0, y + 0.005, 0.066), 0.026, 0.026, "osc", 18)
    # Cañon: dorado con funda negra debajo, y el modulo de camara delante
    g.cuña(-0.021, 0.021, 0.362, 0.600, 0.050, 0.094, "oro", arriba=(0.005, 0.005, 0, 0.01))
    g.cuña(-0.020, 0.020, 0.362, 0.590, 0.020, 0.052, "osc", abajo=(0.002, 0.002, 0, 0.01))
    for i in range(5):
        y = 0.39 + i * 0.04
        g.caja(-0.0213, 0.0213, y, y + 0.012, 0.080, 0.086, "osc")
    g.tubo_((0, 0.600, 0.072), (0, 0.680, 0.072), 0.0125, 0.0115, "osc", 18)
    g.tubo_((0, 0.668, 0.072), (0, 0.690, 0.072), 0.0155, 0.0155, "oro_mate", 8)
    g.cuña(-0.017, 0.017, 0.520, 0.585, -0.010, 0.022, "osc", arriba=(0.002, 0.002, 0.004, 0.0))   # camara
    g.disco((0, 0.5855, 0.006), (0, 1, 0), 0.008, "lente", lados=16)
    g.disco((0, 0.586, 0.006), (0, 1, 0), 0.004, "cristal", lados=12)
    # Visor (la mira va conectada a la camara: Godot pinta su imagen en la lente)
    for y in (0.035, 0.175):
        g.caja(-0.008, 0.008, y - 0.009, y + 0.009, 0.108, 0.128, "osc")
    g.tubo_((0, -0.030, 0.140), (0, 0.240, 0.140), 0.0185, 0.0185, "osc", 20)
    g.tubo_((0, -0.040, 0.140), (0, -0.030, 0.140), 0.0215, 0.0215, "oro", 20)
    g.tubo_((0, 0.240, 0.140), (0, 0.262, 0.140), 0.019, 0.0235, "oro", 20)
    g.tubo_((0, 0.085, 0.140), (0, 0.115, 0.140), 0.0205, 0.0205, "oro_mate", 20)
    g.tubo_((0, 0.100, 0.140), (0, 0.100, 0.164), 0.0075, 0.0075, "oro_mate", 12)                  # torreta
    g.disco((0, -0.0405, 0.140), (0, 1, 0), 0.0165, "lente", lados=20)
    g.disco((0, 0.2625, 0.140), (0, 1, 0), 0.0205, "lente", lados=20)
    # Empuñadura delantera con sus dos botones
    M0 = g.M
    g.M = Matrix.Translation(Vector((0, 0.155, 0.0))) @ Matrix.Rotation(-INCLINA * 0.8, 4, 'X')
    g.cuña(-0.0135, 0.0135, -0.022, 0.022, -0.078, 0.028, "polimero", abajo=(0.001, 0.001, 0.003, 0.003))
    g.disco((-0.0137, 0.0, -0.005), (1, 0, 0), 0.005, "osc", lados=12)
    g.disco((0.0, -0.0225, -0.018), (0, 1, 0), 0.005, "osc", lados=12)
    g.M = M0
    # Culata esqueletica con la parte de arriba dorada y la cantonera
    g.cuña(-0.017, 0.017, -0.330, -0.105, 0.072, 0.100, "oro", arriba=(0.003, 0.003, 0.01, 0.0))
    g.cuña(-0.016, 0.016, -0.300, -0.140, 0.010, 0.030, "osc")
    g.tubo_((0, -0.300, 0.020), (0, -0.300, 0.075), 0.008, 0.008, "osc", 10)
    g.tubo_((0, -0.140, 0.020), (0, -0.115, 0.072), 0.008, 0.008, "osc", 10)
    g.cuña(-0.019, 0.019, -0.350, -0.325, -0.010, 0.104, "goma")
    g.caja(-0.0175, 0.0175, -0.326, -0.300, 0.026, 0.072, "polimero")                             # carrillera
    pz["cuerpo"] = g.objeto("rifle_precision")
    g = Malla()
    g.M = Matrix.Translation(Vector((0, -0.075, 0.030)))
    g.cuña(-0.0135, 0.0135, -0.022, 0.022, -0.065, 0.0, "osc", abajo=(0.001, 0.001, 0.002, 0.002))
    g.caja(-0.014, 0.014, -0.016, 0.016, -0.052, -0.012, "luna")
    pz["cargador"] = g.objeto("rifle_precision_cargador")
    g = Malla()
    g.cuña(-0.003, 0.003, 0.028, 0.036, 0.008, 0.028, "gris")
    pz["gatillo"] = g.objeto("rifle_precision_gatillo")
    g = Malla()
    # Cerrojo: la manivela del lado derecho (se acciona tras cada tiro)
    g.tubo_((0.023, 0.000, 0.088), (0.046, -0.006, 0.072), 0.004, 0.004, "oro_mate", 10)
    g.esfera(*g.P(0.048, -0.007, 0.070), 0.0075, g.mi("osc"), lados=12, anillos=6)
    pz["corredera"] = g.objeto("rifle_precision_corredera")
    return pz


# Lo que se apunta de cada arma (marco del arma): la mira (por donde se mira al apuntar), la boca, el
# agarre de la izquierda (posicion y giro del puño izquierdo), la pose de cadera delante de los ojos
# (desplazamiento desde los ojos, giro en grados) y los tiempos de la recarga (en segundos).
ARMAS = {
    "pistola_ligera": {"fn": pistola_ligera, "clase": "pistola",
        "mira": (0.0, -0.051, 0.096), "boca": (0.0, 0.172, 0.072), "zoom": 1.25,
        "izq": None, "cadera": ((-0.085, -0.45, -0.150), (0.0, -6.0, 4.0)),
        "recarga": {"duracion": 1.4, "suelta": 0.30, "nuevo": 0.70, "entra": 0.95}},
    "blaster": {"fn": blaster, "clase": "pistola",
        "mira": (0.0, -0.064, 0.118), "boca": (0.0, 0.207, 0.092), "zoom": 1.25,
        "izq": None, "cadera": ((-0.090, -0.44, -0.160), (0.0, -6.0, 4.0)),
        "recarga": {"duracion": 1.8, "suelta": 0.35, "nuevo": 0.95, "entra": 1.30}},
    "rifle_pulsos": {"fn": rifle_pulsos, "clase": "rifle",
        "mira": (0.0, 0.080, 0.138), "boca": (0.0, 0.562, 0.066), "zoom": 1.5,
        "izq": ((0.0, 0.165, 0.0), INCLINA * 0.6), "cadera": ((-0.080, -0.26, -0.165), (0.0, -4.0, 3.0)),
        "recarga": {"duracion": 2.2, "suelta": 0.45, "nuevo": 1.15, "entra": 1.55}},
    "rifle_precision": {"fn": rifle_precision, "clase": "rifle",
        "mira": (0.0, -0.090, 0.140), "boca": (0.0, 0.692, 0.072), "zoom": 4.0,
        "izq": ((0.0, 0.155, 0.0), -INCLINA * 0.8), "cadera": ((-0.075, -0.26, -0.160), (0.0, -4.0, 3.0)),
        "recarga": {"duracion": 3.0, "suelta": 0.55, "nuevo": 1.55, "entra": 2.10}},
}


# ============================================================ el personaje y su rig
OJOS = Vector((0.0, -0.1361, 1.7107))


def escena():
    if bpy.context.window:
        sc = bpy.data.scenes.get(ESCENA) or bpy.data.scenes.new(ESCENA)
        bpy.context.window.scene = sc
    else:
        sc = bpy.context.scene
    ESC[0] = sc
    # Nada de una construccion anterior (otro cuerpo): ni sus acciones ni sus mallas
    for a in list(bpy.data.actions):
        a.use_fake_user = False
        bpy.data.actions.remove(a)
    for o in list(sc.objects):
        bpy.data.objects.remove(o, do_unlink=True)
    sc.render.fps = FPS
    return sc


def importa_personaje(ruta):
    antes = set(bpy.data.objects.keys())
    acc_antes = set(bpy.data.actions.keys())
    bpy.ops.import_scene.gltf(filepath=ruta)
    nuevos = [o for o in bpy.data.objects if o.name not in antes]
    esq = [o for o in nuevos if o.type == 'ARMATURE'][0]
    mallas = [o for o in nuevos if o.type == 'MESH']
    acciones = {a.name.split(".")[0]: a for a in bpy.data.actions if a.name not in acc_antes}
    return esq, mallas, acciones


def medidas(esq, acciones, sc):
    """De Apuntar_Pistola y Apuntar_Rifle: los dedos de cada mano y el puño de cada una."""
    out = {}
    for clave, accion in (("pistola", "Apuntar_Pistola"), ("rifle", "Apuntar_Rifle")):
        esq.animation_data.action = acciones[accion]
        sc.frame_set(30)
        bpy.context.view_layer.update()
        dedos = {pb.name: pb.rotation_quaternion.copy() for pb in esq.pose.bones
                 if any(k in pb.name for k in ("Index", "Middle", "Ring", "Little", "Thumb"))}
        puños = {}
        for s, S in (("R", "Right"), ("L", "Left")):
            Hi = esq.pose.bones[S + "Hand"].matrix.inverted()
            p = {f: [Hi @ esq.pose.bones[S + f + k].head for k in ("Proximal", "Intermediate", "Distal")]
                 for f in ("Index", "Middle", "Ring", "Little")}
            eje = (p["Index"][1] - p["Little"][1]).normalized()
            centro = sum([p[f][0] for f in p] + [p[f][2] for f in p], Vector()) / 8
            puños[s] = (eje, centro)
        out[clave] = {"dedos": dedos, "puño": puños}
    esq.animation_data.action = None
    for pb in esq.pose.bones:
        pb.location = (0, 0, 0)
        pb.rotation_quaternion = (1, 0, 0, 0)
        pb.scale = (1, 1, 1)
    return out


def marco_puño(eje, centro):
    """El marco del arma en el espacio de la mano: empuñadura por el centro del puño, cañon hacia
    donde apuntaria el indice, culata inclinada INCLINA."""
    g = Vector(eje).normalized()
    Y = Vector((0, 1, 0))
    yb = (Y - g * g.dot(Y)).normalized()
    Yw = (yb * math.cos(INCLINA) + g * math.sin(INCLINA)).normalized()
    Zw = (g - Yw * g.dot(Yw)).normalized()
    Xw = Yw.cross(Zw).normalized()
    M = Matrix((Xw, Yw, Zw)).transposed().to_4x4()
    M.translation = Vector(centro)
    return M


def vacio(sc, nombre, padre=None, tam=0.03):
    o = bpy.data.objects.new(nombre, None)
    sc.collection.objects.link(o)
    o.empty_display_size = tam
    if padre:
        o.parent = padre
        o.matrix_parent_inverse = Matrix.Identity(4)
    o.rotation_mode = 'QUATERNION'
    return o


def monta_rig(sc, esq):
    rig = {"arma": vacio(sc, "FPS_Arma", tam=0.05)}
    rig["ik_R"] = vacio(sc, "FPS_IK_R", rig["arma"])
    rig["ik_L"] = vacio(sc, "FPS_IK_L", rig["arma"])
    for s, sx in (("R", -1), ("L", 1)):
        p = vacio(sc, "FPS_Polo_" + s)
        p.location = OJOS + Vector((sx * 0.6, 0.25, -0.75))
        rig["polo_" + s] = p
    for s, cad, mano, ang in (("R", "RightLowerArm", "RightHand", 0.0), ("L", "LeftLowerArm", "LeftHand", -180.0)):
        pb = esq.pose.bones[cad]
        c = pb.constraints.new('IK')
        c.name = "FPS_IK"
        c.target = rig["ik_" + s]
        c.pole_target = rig["polo_" + s]
        c.pole_angle = math.radians(ang)
        # La izquierda mete tambien la clavicula: el hombro se adelanta para llegar al guardamanos.
        c.chain_count = 2 if s == "R" else 3
        cr = esq.pose.bones[mano].constraints.new('COPY_ROTATION')
        cr.name = "FPS_ROT"
        cr.target = rig["ik_" + s]
    return rig


# ============================================================ animacion
def suave(t):
    return t * t * (3 - 2 * t)


def matriz_arma(pos, giro_grados):
    gx, gy, gz = (math.radians(a) for a in giro_grados)
    return (Matrix.Translation(OJOS + Vector(pos)) @ Matrix.Rotation(math.pi, 4, 'Z')
            @ Euler((gx, gy, gz), 'XYZ').to_matrix().to_4x4())


def clave(ob, M, f):
    ob.matrix_basis = M if ob.parent is None else ob.matrix_basis
    ob.keyframe_insert("location", frame=f)
    ob.keyframe_insert("rotation_quaternion", frame=f)


def clave_local(ob, M, f):
    loc, rot, _ = M.decompose()
    ob.location = loc
    ob.rotation_quaternion = rot
    ob.keyframe_insert("location", frame=f)
    ob.keyframe_insert("rotation_quaternion", frame=f)


def clave_arma(rig, pos, giro, f):
    loc, rot, _ = matriz_arma(pos, giro).decompose()
    a = rig["arma"]
    a.location = loc
    a.rotation_quaternion = rot
    a.keyframe_insert("location", frame=f)
    a.keyframe_insert("rotation_quaternion", frame=f)


def mezcla(a, b, t):
    return tuple(x + (y - x) * t for x, y in zip(a, b))


def guion(nombre, datos, TL_agarre, TL_cargador):
    """Las claves de cada animacion de un arma: [(frame, pos, giro, mano_izq)], mano_izq una matriz
    en el marco del arma. Devuelve {accion: (claves, bucle)}."""
    p0, r0 = datos["cadera"]
    pistola = datos["clase"] == "pistola"
    out = {}
    # Reposo: respiracion lenta (3 s)
    cl = []
    for i in range(5):
        t = i / 4
        s = math.sin(t * 2 * math.pi)
        cl.append((round(t * 90), mezcla(p0, p0, 0)[:2] + (p0[2] + 0.004 * s,), (r0[0] + 0.6 * s, r0[1], r0[2] + 0.4 * s), TL_agarre))
    out["reposo"] = (cl, True)
    # Sacar: sube desde abajo y a la derecha, girada
    abajo = (p0[0] - 0.06, p0[1] + 0.12, p0[2] - 0.32)
    out["sacar"] = ([(0, abajo, (r0[0] - 40, r0[1] + 30, r0[2] - 25), TL_agarre),
                     (9, (p0[0], p0[1], p0[2] + 0.012), (r0[0] + 4, r0[1] - 3, r0[2]), TL_agarre),
                     (15, p0, r0, TL_agarre)], False)
    out["guardar"] = ([(0, p0, r0, TL_agarre), (12, abajo, (r0[0] - 40, r0[1] + 30, r0[2] - 25), TL_agarre)], False)
    # Disparo: patada atras y arriba, y vuelta
    if datos.get("fn") is rifle_precision:
        out["disparo"] = ([(0, p0, r0, TL_agarre),
                           (2, (p0[0], p0[1] + 0.045, p0[2] + 0.012), (r0[0] + 9, r0[1] + 2, r0[2] - 2), TL_agarre),
                           (9, (p0[0], p0[1] + 0.01, p0[2]), (r0[0] + 2, r0[1], r0[2]), TL_agarre),
                           # el cerrojo: la mano derecha baja un poco el arma y la gira
                           (16, (p0[0] + 0.01, p0[1], p0[2] - 0.01), (r0[0] - 2, r0[1] + 12, r0[2]), TL_agarre),
                           (24, (p0[0] + 0.01, p0[1] + 0.01, p0[2] - 0.01), (r0[0] - 2, r0[1] + 14, r0[2]), TL_agarre),
                           (34, p0, r0, TL_agarre)], False)
    else:
        k = 1.0 if pistola else 0.55
        fin = 8 if pistola else 5
        out["disparo"] = ([(0, p0, r0, TL_agarre),
                           (1, (p0[0], p0[1] + 0.03 * k, p0[2] + 0.008 * k), (r0[0] + 7 * k, r0[1] + 1, r0[2]), TL_agarre),
                           (fin, p0, r0, TL_agarre)], False)
    # Recarga: el arma se gira hacia la derecha y arriba; la izquierda va a por el cargador nuevo
    rc = datos["recarga"]
    F = lambda s: round(s * FPS)
    girada = ((p0[0] + 0.03, p0[1] + 0.03, p0[2] + 0.05), (r0[0] + 10, r0[1] - 35, r0[2] + 15))
    cinturon = Matrix.Translation(Vector((0.10, -0.20, -0.30))) @ TL_cargador
    out["recarga"] = ([(0, p0, r0, TL_agarre),
                       (F(rc["suelta"]) - 4, girada[0], girada[1], TL_cargador),
                       (F(rc["suelta"]), girada[0], girada[1], TL_cargador),
                       ((F(rc["suelta"]) + F(rc["nuevo"])) // 2, girada[0], girada[1], cinturon),
                       (F(rc["nuevo"]), girada[0], girada[1], Matrix.Translation(Vector((0, -0.02, -0.05))) @ TL_cargador),
                       (F(rc["entra"]), (girada[0][0], girada[0][1], girada[0][2] + 0.008), girada[1], TL_cargador),
                       (F(rc["entra"]) + 3, girada[0], girada[1], TL_cargador),
                       (F(rc["duracion"]), p0, r0, TL_agarre)], False)
    # Correr: baja y se ladea, con vaiven (0,66 s el ciclo)
    pc = (p0[0] + 0.04, p0[1] + 0.10, p0[2] - 0.08)
    rcor = (r0[0] - 22, r0[1] - 30, r0[2] + 18)
    cl = []
    for i in range(5):
        t = i / 4
        s = math.sin(t * 2 * math.pi)
        cl.append((round(t * 20), (pc[0] + 0.02 * s, pc[1], pc[2] + 0.015 * abs(s)), (rcor[0] + 3 * s, rcor[1], rcor[2] + 4 * s), TL_agarre))
    out["correr"] = (cl, True)
    # Golpe: culatazo/empujon adelante
    out["golpe"] = ([(0, p0, r0, TL_agarre),
                     (4, (p0[0] + 0.03, p0[1] + 0.05, p0[2] + 0.02), (r0[0] - 8, r0[1] - 25, r0[2] + 10), TL_agarre),
                     (7, (p0[0] - 0.02, p0[1] - 0.16, p0[2] + 0.03), (r0[0] - 5, r0[1] + 15, r0[2] - 10), TL_agarre),
                     (16, p0, r0, TL_agarre)], False)
    return out


def alinea(esq, nombre, dir_mundo):
    """Gira un hueso para que su eje Y apunte a dir_mundo."""
    pb = esq.pose.bones[nombre]
    bpy.context.view_layer.update()
    Mw = esq.matrix_world @ pb.matrix
    y_act = (Mw.to_3x3() @ Vector((0, 1, 0))).normalized()
    q = y_act.rotation_difference(dir_mundo.normalized())
    nueva = Matrix.Translation(Mw.translation) @ (q.to_matrix().to_4x4() @ Matrix(Mw.to_3x3()).to_4x4())
    pb.matrix = esq.matrix_world.inverted() @ nueva
    bpy.context.view_layer.update()


def dedos_de(esq, med, datos, rig):
    """Los dedos de un arma: los de Apuntar; la izquierda de las pistolas, en espejo de la derecha;
    y los pulgares tumbados a lo largo del arma."""
    base = med[datos["clase"]]["dedos"]
    for n, q in base.items():
        esq.pose.bones[n].rotation_quaternion = q
    if datos["clase"] == "pistola":
        for n, q in base.items():
            if n.startswith("Right"):
                esq.pose.bones[n.replace("Right", "Left")].rotation_quaternion = Quaternion((q.w, q.x, -q.y, -q.z))
    bpy.context.view_layer.update()
    W = rig["arma"].matrix_world.to_3x3()
    fwd = W @ Vector((0, 1, 0)); up = W @ Vector((0, 0, 1)); izq = W @ Vector((-1, 0, 0))
    alinea(esq, "RightThumbProximal", fwd + izq * 0.35 + up * 0.15)
    alinea(esq, "RightThumbDistal", fwd)
    if datos["clase"] == "pistola":
        alinea(esq, "LeftThumbProximal", fwd + up * 0.25)
        alinea(esq, "LeftThumbDistal", fwd + up * 0.1)
    else:
        # En el guardamanos, por su costado izquierdo y hacia delante (no por encima del cajon)
        alinea(esq, "LeftThumbProximal", fwd - izq * 0.0 + izq * 0.45 - up * 0.1)
        alinea(esq, "LeftThumbDistal", fwd + izq * 0.15)
    return {pb.name: pb.rotation_quaternion.copy() for pb in esq.pose.bones
            if any(k in pb.name for k in ("Index", "Middle", "Ring", "Little", "Thumb"))}


def hornea(esq, sc, nombre, f0, f1):
    """La pose de los huesos, fotograma a fotograma y con el IK resuelto, en una accion nueva
    (nla.bake con claves visuales: el IK y las copias de giro quedan escritos en cada hueso)."""
    if not esq.animation_data:
        esq.animation_data_create()
    esq.animation_data.action = None
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    esq.select_set(True)
    bpy.context.view_layer.objects.active = esq
    with bpy.context.temp_override(active_object=esq, object=esq, selected_objects=[esq], selected_editable_objects=[esq]):
        bpy.ops.object.mode_set(mode='POSE')
        bpy.ops.pose.select_all(action='SELECT')
        bpy.ops.nla.bake(frame_start=f0, frame_end=f1, only_selected=False, visual_keying=True,
                         clear_constraints=False, clear_parents=False, use_current_action=False, bake_types={'POSE'})
        bpy.ops.object.mode_set(mode='OBJECT')
    acc = esq.animation_data.action
    acc.name = nombre
    acc.use_fake_user = True
    esq.animation_data.action = None
    return acc


def anima_arma(sc, esq, rig, med, id_arma, datos, piezas):
    """Todas las animaciones de un arma, horneadas en acciones "<arma>_<accion>"."""
    eje, centro = med[datos["clase"]]["puño"]["R"]
    MR = marco_puño(eje, centro)                         # arma en la mano derecha
    TR = MR.inverted()                                    # mano derecha en el arma
    ejeL, centroL = med["rifle"]["puño"]["L"]
    ML = marco_puño(ejeL, centroL)
    if datos["izq"]:
        pos, giro = datos["izq"]
        TL_agarre = Matrix.Translation(Vector(pos)) @ Matrix.Rotation(giro, 4, 'X') @ ML.inverted()
    else:
        # Pistola: la izquierda abraza la derecha por debajo y a su izquierda
        TL_agarre = Matrix.Translation(Vector((-0.035, 0.012, -0.03))) @ ML.inverted()
    # El cargador, para la izquierda al recargar: donde esta la pieza "cargador"
    car = piezas.get("cargador")
    if car is not None:
        cc = sum((Vector(v.co) for v in car.data.vertices), Vector()) / len(car.data.vertices)
    else:
        cc = Vector((0, 0, -0.06))
    TL_cargador = Matrix.Translation(cc + Vector((-0.03, 0.0, -0.035))) @ ML.inverted()
    # Mano derecha fija al arma
    rig["ik_R"].matrix_basis = TR
    # Pose de cadera para medir los dedos con el arma en su sitio
    p0, r0 = datos["cadera"]
    rig["arma"].matrix_world = matriz_arma(p0, r0)
    rig["ik_L"].matrix_basis = TL_agarre
    bpy.context.view_layer.update()
    dedos = dedos_de(esq, med, datos, rig)
    acciones = {}
    for accion, (claves, bucle) in guion(id_arma, datos, TL_agarre, TL_cargador).items():
        for ob in (rig["arma"], rig["ik_L"]):
            if ob.animation_data:
                ob.animation_data.action = None
        for (f, pos, giro, TL) in claves:
            clave_arma(rig, pos, giro, f)
            clave_local(rig["ik_L"], TL, f)
        for n, q in dedos.items():
            esq.pose.bones[n].rotation_quaternion = q
        f1 = max(c[0] for c in claves)
        acciones[accion] = hornea(esq, sc, "%s_%s" % (id_arma, accion), 0, f1)
    return MR, acciones


# ============================================================ todo
def construye(cuerpo="masculino", exportar=True):
    global OJOS
    sc = escena()
    esq, mallas, acc_personaje = importa_personaje(CUERPOS[cuerpo])
    # Los ojos de ESTE cuerpo (la camara): entre los dos huesos de los ojos, en reposo
    OJOS = (esq.matrix_world @ esq.data.bones["LeftEye"].head_local
            + esq.matrix_world @ esq.data.bones["RightEye"].head_local) / 2
    med = medidas(esq, acc_personaje, sc)
    for o in mallas:
        if not o.name.startswith(("Cuerpo_Masculino_Manos", "Cuerpo_Femenino_Manos")):
            o.hide_render = True
            o.hide_set(True)
    rig = monta_rig(sc, esq)
    datos_json = {"cuerpo": cuerpo, "ojos": list(OJOS), "armas": {}}
    armas_obs = []
    for id_arma, datos in ARMAS.items():
        piezas = datos["fn"]()
        MR, acciones = anima_arma(sc, esq, rig, med, id_arma, datos, piezas)
        # El arma, colgada del hueso RightHand con el marco del puño
        cuerpo_ob = piezas["cuerpo"]
        for n, ob in piezas.items():
            if n != "cuerpo":
                ob.name = "%s_%s" % (id_arma, n)
                ob.parent = cuerpo_ob
                ob.matrix_parent_inverse = Matrix.Identity(4)
        cuerpo_ob.name = "arma_" + id_arma
        cuerpo_ob.parent = esq
        cuerpo_ob.parent_type = 'BONE'
        cuerpo_ob.parent_bone = "RightHand"
        bpy.context.view_layer.update()
        # parent BONE cuelga de la COLA del hueso: se compensa con la matriz del hueso en reposo
        pb = esq.pose.bones["RightHand"]
        cola = Matrix.Translation(Vector((0, esq.data.bones["RightHand"].length, 0)))
        cuerpo_ob.matrix_parent_inverse = cola.inverted()
        cuerpo_ob.matrix_basis = MR
        armas_obs.append(cuerpo_ob)
        datos_json["armas"][id_arma] = {
            "mira": list(datos["mira"]), "boca": list(datos["boca"]), "zoom": datos["zoom"],
            "recarga": datos["recarga"], "clase": datos["clase"],
            "animaciones": {k: [round(a.frame_range[0]), round(a.frame_range[1])] for k, a in acciones.items()},
        }
    if exportar:
        exporta(sc, esq, mallas, armas_obs, cuerpo)
        with open(os.path.join(SALIDA, "fps_%s.json" % cuerpo), "w", encoding="utf-8") as f:
            json.dump(datos_json, f, indent=1)
    return esq, rig, armas_obs


def exporta(sc, esq, mallas, armas_obs, cuerpo):
    # Fuera las restricciones (la pose ya va horneada) y todas las acciones en pistas NLA
    for pb in esq.pose.bones:
        for c in list(pb.constraints):
            if c.name.startswith("FPS_"):
                pb.constraints.remove(c)
    for o in bpy.data.objects:
        try:
            o.select_set(False)
        except RuntimeError:
            pass
    esq.select_set(True)
    manos = [o for o in mallas if "Manos" in o.name]
    for o in manos:
        o.hide_set(False)
        o.select_set(True)
    for a in armas_obs:
        a.select_set(True)
        for h in a.children:
            h.select_set(True)
    bpy.context.view_layer.objects.active = esq
    # Solo las acciones del FPS: las del personaje (Idle, Correr...) ya van en su propio .glb
    for a in list(bpy.data.actions):
        if not any(a.name.startswith(k + "_") for k in ARMAS):
            a.use_fake_user = False
            bpy.data.actions.remove(a)
    if esq.animation_data:
        esq.animation_data.action = None
    ruta = os.path.join(SALIDA, "fps_%s.glb" % cuerpo)
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True, use_active_scene=True, export_apply=True,
                              export_yup=True, export_animations=True, export_animation_mode='ACTIONS',
                              export_force_sampling=True, export_frame_range=False, export_def_bones=False,
                              export_anim_single_armature=True, export_reset_pose_bones=True)
    return ruta


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for c in CUERPOS:
        construye(c, exportar=True)
