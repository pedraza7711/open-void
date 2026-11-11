"""
============================================================
 PILOTO A PIE: MODELO DEL ASTRONAUTA (v2, mas detalle)
============================================================

Genera el avatar que ven OTROS jugadores cuando alguien camina fuera
de su nave (hangar de una ciudad). Antes de este modelo, el modo a pie
era estrictamente local (ver el encabezado de PilotoAPie.gd/ModoAPie.gd).

Mismo patron que blender/nave_nomad.py: el modelo se genera ENTERO por
codigo y se exporta a client/assets/piloto_astronauta.glb.

v2: la v1 usaba cilindros rectos de grosor constante para brazos y
piernas -se leian como tubos, no como extremidades- y un peto plano
mal encajado que se veia como un bloque flotando junto al pecho. Aqui
las extremidades son troncos de cono (mas anchos en el hombro/cadera,
mas finos en la muñeca/tobillo) y el torso es una sola progresion
limpia con una franja diagonal, no piezas sueltas que se solapan.

Ejecutar dentro de Blender y exportar:

    bpy.ops.export_scene.gltf(filepath=RUTA_GLB, export_format='GLB')
"""

import bpy
import math
from mathutils import Vector, Euler

RUTA_GLB = "E:/naves mmo/client/assets/piloto_astronauta.glb"


def limpiar_escena():
    for o in list(bpy.data.objects):
        bpy.data.objects.remove(o, do_unlink=True)


def mat(name, color, rough=0.55, metallic=0.2, emission=0.0):
    m = bpy.data.materials.get(name) or bpy.data.materials.new(name)
    m.use_nodes = True
    bsdf = m.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = (*color, 1.0)
    bsdf.inputs["Roughness"].default_value = rough
    bsdf.inputs["Metallic"].default_value = metallic
    if emission > 0.0:
        bsdf.inputs["Emission Color"].default_value = (*color, 1.0)
        bsdf.inputs["Emission Strength"].default_value = emission
    return m


# --- Paleta ---
TRAJE_BLANCO = (0.83, 0.81, 0.77)
TRAJE_CREMA = (0.90, 0.87, 0.80)
TRAJE_ROJO = (0.64, 0.21, 0.14)
TRAJE_ROJO_OSC = (0.44, 0.14, 0.09)
PANEL_TEAL = (0.09, 0.18, 0.21)
PANEL_TEAL_CLARO = (0.14, 0.27, 0.31)
GUANTE_NEGRO = (0.09, 0.085, 0.09)
CASCO_NEGRO = (0.045, 0.045, 0.05)
CASCO_VISOR = (0.02, 0.02, 0.025)
CASCO_ARO = (0.42, 0.43, 0.45)
MOCHILA_GRIS = (0.66, 0.67, 0.69)
MOCHILA_OSC = (0.14, 0.15, 0.17)
NARANJA = (0.95, 0.55, 0.15)
AMBAR = (1.0, 0.72, 0.20)
MANGUERA = (0.72, 0.44, 0.21)
ARMA_BLANCA = (0.86, 0.87, 0.89)
ARMA_OSCURA = (0.11, 0.11, 0.13)
PIEL = (0.72, 0.55, 0.44)

M_BLANCO = mat("PA_Blanco2", TRAJE_BLANCO, rough=0.5, metallic=0.05)
M_CREMA = mat("PA_Crema2", TRAJE_CREMA, rough=0.5, metallic=0.05)
M_ROJO = mat("PA_Rojo2", TRAJE_ROJO, rough=0.58, metallic=0.05)
M_ROJO_OSC = mat("PA_RojoOsc2", TRAJE_ROJO_OSC, rough=0.62, metallic=0.05)
M_TEAL = mat("PA_Teal2", PANEL_TEAL, rough=0.4, metallic=0.35)
M_TEAL_CLARO = mat("PA_TealClaro2", PANEL_TEAL_CLARO, rough=0.4, metallic=0.3)
M_GUANTE = mat("PA_Guante2", GUANTE_NEGRO, rough=0.65, metallic=0.15)
M_CASCO = mat("PA_Casco2", CASCO_NEGRO, rough=0.15, metallic=0.5)
M_CASCO_VISOR = mat("PA_CascoVisor2", CASCO_VISOR, rough=0.05, metallic=0.7)
M_CASCO_ARO = mat("PA_CascoAro2", CASCO_ARO, rough=0.35, metallic=0.7)
M_MOCHILA = mat("PA_Mochila2", MOCHILA_GRIS, rough=0.45, metallic=0.3)
M_MOCHILA_OSC = mat("PA_MochilaOsc2", MOCHILA_OSC, rough=0.45, metallic=0.25)
M_NARANJA = mat("PA_Naranja2", NARANJA, rough=0.35, metallic=0.1, emission=0.5)
M_AMBAR = mat("PA_Ambar2", AMBAR, rough=0.25, metallic=0.0, emission=4.0)
M_MANGUERA = mat("PA_Manguera2", MANGUERA, rough=0.85, metallic=0.0)
M_ARMA_B = mat("PA_ArmaBlanca2", ARMA_BLANCA, rough=0.3, metallic=0.55)
M_ARMA_N = mat("PA_ArmaOscura2", ARMA_OSCURA, rough=0.35, metallic=0.65)


def cubo(nombre, tam, loc, rot=(0, 0, 0), material=None, padre=None):
    bpy.ops.mesh.primitive_cube_add(size=1.0, location=loc)
    o = bpy.context.active_object
    o.name = nombre
    o.scale = tam
    o.rotation_euler = Euler([math.radians(a) for a in rot], 'XYZ')
    if material:
        o.data.materials.append(material)
    if padre:
        o.parent = padre
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return o


def cono(nombre, r1, r2, alto, loc, rot=(0, 0, 0), material=None, padre=None, verts=10):
    """Tronco de cono: r1 en el extremo +eje local, r2 en el -eje. El eje
    local del cono es Z antes de rotar, asi que rot=(90,0,0) lo deja
    vertical a lo largo de Y -la convencion de todo este archivo."""
    bpy.ops.mesh.primitive_cone_add(radius1=r1, radius2=r2, depth=alto,
                                     vertices=verts, location=loc)
    o = bpy.context.active_object
    o.name = nombre
    o.rotation_euler = Euler([math.radians(a) for a in rot], 'XYZ')
    if material:
        o.data.materials.append(material)
    if padre:
        o.parent = padre
    return o


def cil(nombre, radio, alto, loc, rot=(0, 0, 0), material=None, padre=None, verts=10):
    bpy.ops.mesh.primitive_cylinder_add(radius=radio, depth=alto, vertices=verts, location=loc)
    o = bpy.context.active_object
    o.name = nombre
    o.rotation_euler = Euler([math.radians(a) for a in rot], 'XYZ')
    if material:
        o.data.materials.append(material)
    if padre:
        o.parent = padre
    return o


def esfera(nombre, radio, loc, escala=(1, 1, 1), material=None, padre=None, segs=20):
    bpy.ops.mesh.primitive_uv_sphere_add(radius=radio, location=loc, segments=segs, ring_count=max(6, segs // 2))
    o = bpy.context.active_object
    o.name = nombre
    o.scale = escala
    if material:
        o.data.materials.append(material)
    if padre:
        o.parent = padre
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return o


def construir_piloto():
    limpiar_escena()
    root = bpy.data.objects.new("PilotoAstronauta", None)
    bpy.context.collection.objects.link(root)

    # Altura de modelo 1.8 (pies en Y=0), igual que PilotoAPie.ALTURA.

    # --- Cursor vertical: cada tramo empieza donde termina el anterior,
    # para que no queden huecos -el fallo real de la v1 y de la primera
    # pasada de esta v2 era un salto de 0.12 entre el muslo y la cadera.
    y = 0.0

    # Botas: suela, empeine, puntera, tobillo, canto y hebilla.
    y_bota = 0.20
    for lado in (-1.0, 1.0):
        x = 0.135 * lado
        cubo(f"BotaSuela_{lado}", (0.115, 0.035, 0.19), (x, 0.035, 0.02), material=M_GUANTE, padre=root)
        cubo(f"BotaEmpeine_{lado}", (0.105, 0.10, 0.15), (x, 0.12, 0.01), material=M_GUANTE, padre=root)
        cubo(f"BotaPunta_{lado}", (0.10, 0.06, 0.055), (x, 0.08, 0.145), material=M_GUANTE, padre=root)
        cubo(f"BotaTobillo_{lado}", (0.095, 0.055, 0.10), (x, y_bota, -0.01), material=M_ROJO_OSC, padre=root)
        cubo(f"BotaCuello_{lado}", (0.10, 0.02, 0.105), (x, y_bota + 0.03, -0.008), material=M_TEAL, padre=root)
        cubo(f"BotaCanto_{lado}", (0.112, 0.028, 0.06), (x, 0.145, 0.02), material=M_NARANJA, padre=root)
        cubo(f"BotaHebilla_{lado}", (0.035, 0.03, 0.018), (x, 0.205, 0.095), material=M_AMBAR, padre=root)
    y = y_bota + 0.02  # 0.22: donde arranca la pantorrilla

    # Piernas: la pantorrilla y el muslo son troncos de cono contiguos.
    alto_pantorrilla = 0.30
    alto_muslo = 0.32
    y_centro_pantorrilla = y + alto_pantorrilla / 2.0
    y_fin_pantorrilla = y + alto_pantorrilla
    y_centro_muslo = y_fin_pantorrilla + alto_muslo / 2.0
    y_fin_muslo = y_fin_pantorrilla + alto_muslo
    for lado in (-1.0, 1.0):
        x = 0.135 * lado
        cono(f"Pantorrilla_{lado}", 0.078, 0.060, alto_pantorrilla,
             (x, y_centro_pantorrilla, 0.0), rot=(90, 0, 0), material=M_ROJO_OSC, padre=root)
        cubo(f"RodilleraTeal_{lado}", (0.09, 0.04, 0.092), (x, y_fin_pantorrilla + 0.005, 0.03),
             material=M_TEAL, padre=root)
        cubo(f"RodilleraTeal2_{lado}", (0.085, 0.028, 0.09), (x, y_fin_pantorrilla + 0.05, 0.028),
             material=M_TEAL_CLARO, padre=root)
        cubo(f"RodilleraTeal3_{lado}", (0.088, 0.028, 0.091), (x, y_fin_pantorrilla + 0.09, 0.029),
             material=M_TEAL, padre=root)
        cono(f"Muslo_{lado}", 0.095, 0.088, alto_muslo,
             (x, y_centro_muslo, 0.0), rot=(90, 0, 0), material=M_ROJO, padre=root)
    y = y_fin_muslo  # donde arranca la cadera, pegada al muslo

    # Cadera / cinturon.
    alto_cadera = 0.14
    cubo("Cadera", (0.22, alto_cadera, 0.155), (0.0, y + alto_cadera / 2.0, 0.0),
         material=M_ROJO_OSC, padre=root)
    cubo("CaderaJunta", (0.222, 0.014, 0.157), (0.0, y - 0.005, 0.0), material=M_CASCO_VISOR, padre=root)
    y += alto_cadera
    cubo("Cinturon", (0.232, 0.045, 0.16), (0.0, y + 0.0225, 0.0), material=M_GUANTE, padre=root)
    cil("CinturonHebilla", 0.03, 0.05, (0.0, y + 0.0225, 0.105), rot=(90, 0, 0),
        material=M_CASCO_ARO, padre=root)
    # Las dos bolsas van al lado IZQUIERDO -el arma, la manguera y su
    # bolsa entera son del lado derecho; antes se apilaban ahi los tres
    # y el izquierdo se quedaba vacio-. Alturas distintas para que no
    # se toquen entre si.
    cubo("Bolsillo_1", (0.045, 0.06, 0.02), (-0.13, y + 0.035, 0.12), material=M_TEAL, padre=root)
    cubo("Bolsillo_2", (0.038, 0.05, 0.018), (-0.13, y - 0.045, 0.118), material=M_ROJO_OSC, padre=root)
    cubo("Bolsillo_2_Cierre", (0.02, 0.008, 0.006), (-0.13, y - 0.02, 0.13), material=M_AMBAR, padre=root)
    y += 0.045

    # Cintura, pegada al cinturon -la mas estrecha, para marcar contraste
    # con los hombros anchos y que la silueta se lea "en reloj de arena".
    alto_cintura = 0.115
    cubo("Cintura", (0.185, alto_cintura, 0.145), (0.0, y + alto_cintura / 2.0, 0.0),
         material=M_ROJO, padre=root)
    y += alto_cintura

    # Pecho, pegado a la cintura -bastante mas ancho, con junta marcada.
    alto_pecho = 0.30
    cubo("PechoJunta", (0.20, 0.014, 0.155), (0.0, y - 0.003, 0.0), material=M_CASCO_VISOR, padre=root)
    y_centro_pecho = y + alto_pecho / 2.0
    cubo("Pecho", (0.275, alto_pecho, 0.165), (0.0, y_centro_pecho, 0.005), material=M_BLANCO, padre=root)
    # Franja diagonal y el resto de piezas del peto: TODAS pegadas a la
    # cara frontal del pecho (z=0.0875), con solo unos milimetros de
    # relieve -antes sobresalian hasta 0.06 por delante y se veian como
    # bloques flotando en el aire con una sombra enorme.
    z_pecho_frente = 0.0875
    cubo("FranjaDiagonal", (0.045, alto_pecho * 0.85, 0.018), (0.07, y_centro_pecho - 0.005, z_pecho_frente + 0.011),
         rot=(0, 0, -30), material=M_ROJO_OSC, padre=root)
    cubo("FranjaDiagonalBorde", (0.052, alto_pecho * 0.87, 0.006), (0.07, y_centro_pecho - 0.005, z_pecho_frente + 0.023),
         rot=(0, 0, -30), material=M_CASCO_ARO, padre=root)
    cubo("PanelCremaLateral", (0.045, alto_pecho * 0.38, 0.011), (-0.13, y_centro_pecho + 0.03, z_pecho_frente + 0.011),
         material=M_CREMA, padre=root)
    cubo("IndicadorPecho_1", (0.02, 0.02, 0.008), (0.02, y + alto_pecho - 0.05, z_pecho_frente + 0.008),
         material=M_AMBAR, padre=root)
    cubo("IndicadorPecho_2", (0.015, 0.015, 0.007), (-0.13, y + 0.05, z_pecho_frente + 0.007),
         material=M_NARANJA, padre=root)
    for rx, ry in ((0.10, 0.19), (0.10, 0.09), (-0.05, 0.24)):
        cil(f"Remache_{rx}_{ry}", 0.008, 0.01, (rx, y_centro_pecho - alto_pecho / 2.0 + ry, z_pecho_frente + 0.005),
            rot=(90, 0, 0), material=M_CASCO_ARO, padre=root, verts=6)
    # Insignia redonda sobre el panel crema del pecho -dos anillos
    # concentricos, no un solo disco. SIN rotar: el cilindro nace con
    # el eje en Z, que aqui es "hacia delante", asi que la cara plana ya
    # mira a la camara -girarla 90 en X la habria dejado de canto, que
    # es el fallo que tenia antes y por el que no se veia nada redondo.
    y_insignia = y_centro_pecho + 0.03
    cil("InsigniaAro", 0.028, 0.008, (-0.13, y_insignia, z_pecho_frente + 0.015),
        material=M_CASCO_ARO, padre=root, verts=14)
    cil("InsigniaCentro", 0.018, 0.006, (-0.13, y_insignia, z_pecho_frente + 0.02),
        material=M_TEAL_CLARO, padre=root, verts=14)
    y += alto_pecho

    # Collar y hombreras redondeadas, pegados al pecho.
    y_hombro = y_centro_pecho + alto_pecho * 0.42  # a la altura donde nace el brazo
    cil("Collar", 0.13, 0.055, (0.0, y + 0.0275, 0.0), rot=(90, 0, 0), material=M_TEAL, padre=root)
    y += 0.05  # y = base del cuello
    y_cuello_base = y
    for lado in (-1.0, 1.0):
        x = 0.275 * lado
        esfera(f"Hombrera_{lado}", 0.105, (x, y_hombro, 0.0), escala=(0.95, 0.8, 1.0),
               material=M_TEAL, padre=root)
        esfera(f"HombreraBorde_{lado}", 0.065, (x, y_hombro - 0.035, 0.08), escala=(0.9, 0.6, 0.9),
               material=M_TEAL_CLARO, padre=root)

    # --- Brazos: cono ancho en el hombro, y un antebrazo en forma de
    # brazal -dos cajas escalonadas, no un cono liso- para que se lea
    # como una pieza de armadura y no como un tubo. ---
    for lado in (-1.0, 1.0):
        x = 0.335 * lado
        alto_brazo_alto = 0.30
        y_brazo_alto = y_hombro - alto_brazo_alto / 2.0
        cono(f"BrazoAlto_{lado}", 0.086, 0.064, alto_brazo_alto, (x, y_brazo_alto, 0.0),
             rot=(90, 0, 6 * lado), material=M_ROJO, padre=root)
        y_codo = y_hombro - alto_brazo_alto
        cubo(f"CodoAro_{lado}", (0.07, 0.03, 0.07), (x, y_codo, 0.02), material=M_TEAL, padre=root)
        # Brazal: caja ancha junto al codo, caja mas fina junto a la
        # muñeca -el escalon entre las dos es lo que vende "armadura".
        alto_brazal_a = 0.13
        y_brazal_a = y_codo - 0.02 - alto_brazal_a / 2.0
        cubo(f"BrazalAlto_{lado}", (0.058, alto_brazal_a, 0.062), (x, y_brazal_a, 0.03),
             rot=(0, 0, 3 * lado), material=M_CREMA, padre=root)
        y_fin_brazal_a = y_brazal_a - alto_brazal_a / 2.0
        alto_brazal_b = 0.13
        y_brazal_b = y_fin_brazal_a - alto_brazal_b / 2.0
        cubo(f"BrazalBajo_{lado}", (0.048, alto_brazal_b, 0.052), (x, y_brazal_b, 0.035),
             rot=(0, 0, 2 * lado), material=M_CREMA, padre=root)
        y_muñeca = y_brazal_b - alto_brazal_b / 2.0
        cubo(f"MuñecaAro_{lado}", (0.052, 0.022, 0.058), (x, y_muñeca, 0.065), material=M_AMBAR, padre=root)
        cubo(f"GuantePuño_{lado}", (0.065, 0.022, 0.075), (x, y_muñeca - 0.018, 0.07), material=M_GUANTE, padre=root)
        cubo(f"Guante_{lado}", (0.062, 0.10, 0.072), (x, y_muñeca - 0.062, 0.075), material=M_GUANTE, padre=root)
        cubo(f"GuantePulgar_{lado}", (0.022, 0.045, 0.03), (x + 0.055 * lado, y_muñeca - 0.045, 0.09),
             rot=(0, 0, 20 * lado), material=M_GUANTE, padre=root)

    # --- Mochila: cuerpo con bisel, dos ventilas oscuras marcadas,
    # tapa superior, y luz segmentada de tres barras -no una sola raya.
    # Centrada a la altura del pecho, sobre la espalda (Z negativo). ---
    # Vista de perfil (banco 5-min): quedaba un hueco de 0.065 flotando
    # entre la espalda y la mochila -z_mochila cierra ese hueco.
    y_mochila = y_centro_pecho + 0.02
    z_mochila = -0.14
    cubo("MochilaCuerpo", (0.205, 0.30, 0.105), (0.0, y_mochila, z_mochila), material=M_MOCHILA, padre=root)
    cubo("MochilaBiselSup", (0.19, 0.04, 0.10), (0.0, y_mochila + 0.17, z_mochila), material=M_MOCHILA_OSC, padre=root)
    cubo("MochilaBiselInf", (0.19, 0.04, 0.10), (0.0, y_mochila - 0.17, z_mochila), material=M_MOCHILA_OSC, padre=root)
    for lado in (-1.0, 1.0):
        x = 0.095 * lado
        cubo(f"MochilaVentila_{lado}", (0.062, 0.115, 0.014), (x, y_mochila + 0.03, z_mochila - 0.055),
             material=M_MOCHILA_OSC, padre=root)
        cubo(f"MochilaVentilaMarco_{lado}", (0.07, 0.13, 0.006), (x, y_mochila + 0.03, z_mochila - 0.048),
             material=M_CASCO_ARO, padre=root)
    for i in range(3):
        x = (i - 1) * 0.05
        cubo(f"MochilaLuz_{i}", (0.02, 0.018, 0.012), (x, y_mochila - 0.135, z_mochila - 0.055), material=M_AMBAR, padre=root)
    for lado in (-1.0, 1.0):
        x = 0.14 * lado
        cubo(f"MochilaCorrea_{lado}", (0.035, 0.30, 0.03), (x, y_mochila, -0.075), material=M_MOCHILA_OSC, padre=root)
        # Tramo visible por delante, sobre el hombro y bajando al pecho.
        cubo(f"CorreaHombro_{lado}", (0.03, 0.13, 0.025), (x * 0.85, y_hombro + 0.03, 0.06),
             rot=(28, 0, 0), material=M_MOCHILA_OSC, padre=root)
        cubo(f"CorreaPecho_{lado}", (0.028, 0.11, 0.02), (x * 0.7, y_hombro - 0.09, 0.10),
             rot=(6, 0, 0), material=M_MOCHILA_OSC, padre=root)

    # Manguera: arco de la mochila a la cadera, con radio decreciente.
    tramos_manguera = [
        (0.175, y_mochila + 0.06, -0.15, 0.020), (0.205, y_mochila - 0.07, -0.10, 0.018),
        (0.215, y_mochila - 0.21, -0.04, 0.016), (0.195, y_mochila - 0.32, 0.01, 0.014),
    ]
    for i, (mx, my, mz, mr) in enumerate(tramos_manguera):
        cil(f"Manguera_{i}", mr, 0.15, (mx, my, mz), rot=(58 + i * 9, 12, 22),
            material=M_MANGUERA, padre=root, verts=8)

    # --- Cuello y casco, arrancando justo donde termina el collar. ---
    y_cuello = y_cuello_base + 0.0275
    cil("Cuello", 0.09, 0.055, (0.0, y_cuello, 0.0), rot=(90, 0, 0), material=M_CASCO_ARO, padre=root)
    y_casco_aro = y_cuello_base + 0.055
    cil("CascoAro", 0.185, 0.04, (0.0, y_casco_aro, 0.0), rot=(90, 0, 0), material=M_CASCO_ARO, padre=root)
    y_casco = y_casco_aro + 0.18
    esfera("Casco", 0.185, (0.0, y_casco, 0.005), escala=(1.0, 1.02, 1.05), material=M_CASCO, padre=root)
    esfera("CascoVisor", 0.13, (0.0, y_casco - 0.04, 0.155), escala=(1.0, 0.8, 0.5),
           material=M_CASCO_VISOR, padre=root)
    esfera("CascoReflejo", 0.035, (0.06, y_casco + 0.05, 0.13), escala=(1.0, 0.6, 0.4),
           material=M_CASCO_ARO, padre=root)
    # Rejilla de ventilacion bajo el visor -tres ranuras finas-, para que
    # el casco no sea solo una bola lisa con un ovalo oscuro delante.
    for i in range(3):
        rz = 0.155 + i * 0.012
        cubo(f"CascoRejilla_{i}", (0.05, 0.006, 0.008), (0.0, y_casco - 0.135, rz),
             material=M_CASCO_ARO, padre=root)
    for lado in (-1.0, 1.0):
        x = 0.045 * lado
        cil(f"AntenaBase_{lado}", 0.012, 0.03, (x, y_casco + 0.145, -0.05), rot=(6 * lado, 0, 0),
            material=M_CASCO_ARO, padre=root, verts=6)
        cil(f"Antena_{lado}", 0.005, 0.15, (x, y_casco + 0.22, -0.06), rot=(6 * lado, 0, 0),
            material=M_CASCO_ARO, padre=root, verts=5)

    # --- Arma en la mano derecha (+X), junto al guante ---
    arma = bpy.data.objects.new("Arma", None)
    bpy.context.collection.objects.link(arma)
    arma.parent = root
    arma.location = Vector((0.335, y_muñeca - 0.075, 0.13))
    arma.rotation_euler = Euler((math.radians(68), 0, math.radians(-10)), 'XYZ')
    cubo("ArmaCuerpo", (0.032, 0.11, 0.05), (0, 0, 0), material=M_ARMA_B, padre=arma)
    cubo("ArmaCañonBase", (0.024, 0.05, 0.03), (0, 0.10, 0.005), material=M_ARMA_N, padre=arma)
    cil("ArmaCañon", 0.014, 0.10, (0, 0.16, 0.005), rot=(90, 0, 0), material=M_ARMA_N, padre=arma, verts=8)
    cubo("ArmaCulata", (0.03, 0.065, 0.055), (0, -0.095, -0.02), material=M_ARMA_N, padre=arma)
    cubo("ArmaGatillo", (0.012, 0.03, 0.035), (0, -0.03, -0.04), material=M_ARMA_N, padre=arma)
    cubo("ArmaMira", (0.008, 0.025, 0.018), (0, 0.03, 0.035), material=M_NARANJA, padre=arma)
    cil("ArmaIndicador", 0.012, 0.008, (0.017, -0.01, 0.02), rot=(0, 90, 0),
        material=M_AMBAR, padre=arma, verts=8)

    _achaflana_todo(root)
    return root


def _achaflana_todo(root) -> None:
    """Pasada de pulido final: un bisel pequeño en toda pieza solida
    -no las antenas ni los indicadores, que son demasiado finos para
    notarlo y solo añadirian caras inutiles-, para que las aristas
    capten la luz en vez de leerse como CG duro. Antes de esto cada
    pieza era un bloque perfecto sin un solo remate."""
    for o in list(bpy.data.objects):
        if o.type != 'MESH':
            continue
        if o.name.startswith(("Antena", "Remache", "Indicador")):
            continue
        dims = o.dimensions
        if min(dims.x, dims.y, dims.z) < 0.012:
            continue
        mod = o.modifiers.new("Bisel", 'BEVEL')
        mod.width = 0.006
        mod.segments = 2
        mod.limit_method = 'ANGLE'
        mod.angle_limit = math.radians(35)
        with bpy.context.temp_override(object=o):
            bpy.ops.object.modifier_apply(modifier=mod.name)


if __name__ == "__main__":
    construir_piloto()
    bpy.ops.export_scene.gltf(filepath=RUTA_GLB, export_format='GLB', use_selection=False)
    print("[piloto_astronauta] exportado a", RUTA_GLB)
