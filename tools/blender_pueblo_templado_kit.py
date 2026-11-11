# KIT DE LOS PUEBLOS TEMPLADOS: las piezas con que server/pueblos_templado.js monta, de una semilla, cada
# puesto de carga de los planetas templados. Mismo sistema que el desierto y la nieve
# (tools/blender_pueblo_kit.py y blender_pueblo_nieve_kit.py, de los que se reutilizan G, objeto_blando,
# _une_materiales, exporta, el rover, las rocas facetadas y los detalles sueltos), con prefijo pt_ y su
# propia carpeta:
#   client/assets/pueblo_templado/pt_<pieza>.glb  +  kit.json  (copia en server/pueblo_templado_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_templado_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()            # o ns["genera_solo"](["pt_cabana_a", ...]) / ns["construye_todo"](["..."])
#
# COORDENADAS: las de los otros kits. Ejes de GODOT (x, y arriba, z), metros, origen en el centro de la
# huella a ras de suelo y el FRENTE de cada pieza mirando a -Z. El generador gira en cualquier angulo
# (como la nieve): las cajas solidas se giran en el cliente con la pieza.
#
# EL ESTILO (tres laminas del usuario, 16/10/2026). Low-poly de colores suaves, tres maneras de pueblo
# que el generador elige segun el SITIO:
#   - BOSQUE (lamina 1): CABAÑAS MODULARES de tablas de madera con un MARCO BLANCO redondeado en las
#     testas, placas solares en el tejado, porche de tablas con escalones y farol, alrededor de una
#     plataforma redonda con luces verdes y azules; pinos, abedules y rocas.
#   - COSTA (lamina 2): casas de paredes encaladas con tejado de PAJA o de TEJA ROJA, algunas sobre
#     pilotes, EMBARCADEROS de madera con barcas y una plataforma sobre pilotes en el agua.
#   - LADERA (lamina 3): casas de PIEDRA GRIS escalonadas en la pendiente con INVERNADEROS de cristal,
#     terrazas con barandilla de madera, escaleras de mano, placas solares, y plataformas de aterrizaje
#     cuadradas sobre pilotes de CELOSIA metalica.
#
# ANCLAS: las de los otros kits (luz, baliza, luzbahia, terminal, mira, puestero, puerta, sala, abertura,
# vdentro, cable, humo).

import bpy
import json
import math
import os
import random
from mathutils import Vector

_N = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_nieve_kit.py", encoding="utf-8").read(), _N)
_D = _N["_D"]
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
digito = _D["digito"]
digito_pared = _D["digito_pared"]
plato = _D["plato"]
rect_redondo = _N["rect_redondo"]
perfil_capsula = _N["perfil_capsula"]
peñasco = _N["peñasco"]
rover = _N["rover"]
caja_tec = _N["caja_tec"]
muro_huecos = _N["muro_huecos"]
caja_madera = _D["caja_madera"]
barril = _D["barril"]
escalera_mano = _D["escalera_mano"]

SALIDA = r"E:\naves mmo\client\assets\pueblo_templado"
SERVIDOR = r"E:\naves mmo\server\pueblo_templado_kit.json"
os.makedirs(SALIDA, exist_ok=True)
_D["SALIDA"] = SALIDA

MT.update({
    # --- madera de las cabañas y del pueblo
    "tabla": material("pt_tabla", (0.46, 0.27, 0.14), 0.85),
    "tabla_osc": material("pt_tabla_osc", (0.30, 0.17, 0.09), 0.9),
    "tabla_clara": material("pt_tabla_clara", (0.62, 0.44, 0.27), 0.85),
    "tabla_gris": material("pt_tabla_gris", (0.46, 0.43, 0.39), 0.9),
    "marco": material("pt_marco", (0.86, 0.86, 0.84), 0.5),
    "marco_gris": material("pt_marco_gris", (0.62, 0.64, 0.66), 0.55),
    "cubierta": material("pt_cubierta", (0.22, 0.23, 0.25), 0.8),
    "zocalo_t": material("pt_zocalo_t", (0.40, 0.40, 0.39), 0.95),
    # --- costa: cal, paja, teja
    "cal": material("pt_cal", (0.88, 0.86, 0.80), 0.95),
    "cal_sombra": material("pt_cal_sombra", (0.72, 0.70, 0.64), 0.95),
    "paja": material("pt_paja", (0.74, 0.60, 0.33), 1.0),
    "paja_osc": material("pt_paja_osc", (0.55, 0.42, 0.22), 1.0),
    "teja": material("pt_teja", (0.62, 0.21, 0.14), 0.9),
    "teja_osc": material("pt_teja_osc", (0.45, 0.14, 0.10), 0.9),
    "postigo_azul": material("pt_postigo_azul", (0.20, 0.40, 0.55), 0.8),
    "postigo_verde": material("pt_postigo_verde", (0.25, 0.45, 0.32), 0.8),
    # --- ladera: piedra gris
    "piedra_g": material("pt_piedra_g", (0.45, 0.44, 0.42), 0.95),
    "piedra_g_osc": material("pt_piedra_g_osc", (0.33, 0.33, 0.32), 0.95),
    "piedra_g_clara": material("pt_piedra_g_clara", (0.55, 0.54, 0.51), 0.95),
    "perfil_osc": material("pt_perfil_osc", (0.16, 0.17, 0.18), 0.5, 0.5),
    # --- naturaleza
    "cesped": material("pt_cesped", (0.30, 0.47, 0.17), 0.95),
    "musgo": material("pt_musgo", (0.30, 0.44, 0.17), 0.95),
    "tierra": material("pt_tierra", (0.42, 0.31, 0.20), 1.0),
    "pino_t": material("pt_pino_t", (0.11, 0.25, 0.15), 0.9),
    "pino_t_claro": material("pt_pino_t_claro", (0.17, 0.34, 0.19), 0.9),
    "copa": material("pt_copa", (0.31, 0.50, 0.19), 0.9),
    "copa_clara": material("pt_copa_clara", (0.47, 0.62, 0.23), 0.9),
    "copa_osc": material("pt_copa_osc", (0.20, 0.36, 0.14), 0.9),
    "abedul": material("pt_abedul", (0.86, 0.85, 0.80), 0.9),
    "abedul_mancha": material("pt_abedul_mancha", (0.13, 0.12, 0.11), 0.9),
    "tronco_t": material("pt_tronco_t", (0.36, 0.23, 0.14), 0.95),
    "roca_t": material("pt_roca_t", (0.47, 0.46, 0.45), 0.95),
    "roca_t_osc": material("pt_roca_t_osc", (0.33, 0.33, 0.33), 0.95),
    # --- pista
    "asfalto": material("pt_asfalto", (0.13, 0.14, 0.15), 0.85),
    "asfalto_borde": material("pt_asfalto_borde", (0.36, 0.36, 0.36), 0.85),
    # --- barro de las ruedas (el rover de la nieve lleva "nieve" en los bajos)
    "nieve": material("pt_nieve", (0.30, 0.24, 0.17), 0.95),
    # --- lo que brilla o se transparenta (su propio material)
    "ventana_t": material("pt_ventana_t", (0.95, 0.66, 0.36), 0.4, 0.0, (1.0, 0.62, 0.30), 1.3),
    "luz_verde_t": material("pt_luz_verde_t", (0.35, 1.0, 0.45), 0.4, 0.0, (0.3, 1.0, 0.4), 5.0),
    "luz_azul_t": material("pt_luz_azul_t", (0.35, 0.55, 1.0), 0.4, 0.0, (0.3, 0.5, 1.0), 5.0),
    "cristal_inv": material("pt_cristal_inv", (0.56, 0.74, 0.78), 0.05, 0.0, (0.35, 0.45, 0.38), 0.2, 0.55),
    "agua_t": material("pt_agua_t", (0.20, 0.45, 0.50), 0.05, 0.0, None, 0.0, 0.7),
})

# Al color de vertice (factor de albedo, suciedad): como en el desierto, nada por encima de ~0,7.
UNIDOS.update({
    "tabla": (0.95, 0.3), "tabla_osc": (1.0, 0.25), "tabla_clara": (0.9, 0.3), "tabla_gris": (0.9, 0.3),
    "marco": (0.74, 0.3), "marco_gris": (0.8, 0.3), "cubierta": (1.0, 0.2), "zocalo_t": (0.85, 0.5),
    "cal": (0.74, 0.45), "cal_sombra": (0.8, 0.4), "paja": (0.8, 0.2), "paja_osc": (0.85, 0.2),
    "teja": (0.8, 0.3), "teja_osc": (0.85, 0.3), "postigo_azul": (0.85, 0.3), "postigo_verde": (0.85, 0.3),
    "piedra_g": (0.8, 0.45), "piedra_g_osc": (0.85, 0.45), "piedra_g_clara": (0.78, 0.45), "perfil_osc": (1.0, 0.2),
    "cesped": (0.9, 0.2), "musgo": (0.9, 0.2), "tierra": (0.9, 0.3), "pino_t": (1.0, 0.05),
    "pino_t_claro": (1.0, 0.05), "copa": (0.95, 0.05), "copa_clara": (0.9, 0.05), "copa_osc": (1.0, 0.05),
    "abedul": (0.78, 0.15), "abedul_mancha": (1.0, 0.1), "tronco_t": (0.95, 0.2),
    "roca_t": (0.85, 0.35), "roca_t_osc": (0.9, 0.3), "asfalto": (1.0, 0.2), "asfalto_borde": (0.9, 0.35),
    "nieve": (1.0, 0.4),
})
# Aristas blandas: la cal y el marco blanco de las cabañas; la piedra va viva (sillares).
_D["ADOBE"] = {"cal", "cal_sombra", "marco", "marco_gris", "paja"}
_D["MAT_UNIDO"] = material("pt_unido", (1.0, 1.0, 1.0), 0.85)
MAT_EXTERIOR = _D["MAT_UNIDO"]

COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
for _t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
    _t.clear()

PI = math.pi


def rq(x, z, lado):
    for _ in range(lado % 4):
        x, z = -z, x
    return x, z


# ============================================================ primitivas de este kit

def anillo_perfil(g, ext, inn, x0, x1, k):
    """Marco de contorno: entre dos contornos (z, y) con el mismo numero de puntos (fuera y dentro),
    extruido de x0 a x1. El marco blanco redondeado de las testas de las cabañas."""
    n = len(ext)
    for j in range(n):
        j2 = (j + 1) % n
        (za, ya), (zb, yb) = ext[j], ext[j2]
        (zc, yc), (zd, yd) = inn[j], inn[j2]
        g.hexa([(x0, ya, za), (x0, yb, zb), (x0, yd, zd), (x0, yc, zc),
                (x1, ya, za), (x1, yb, zb), (x1, yd, zd), (x1, yc, zc)], k)


def tablas_pared(g, x0, x1, y0, y1, zw, k="tabla", k_junta="tabla_osc", paso=0.26, sale=0.04, azar=None):
    """Pared de tablas horizontales en el plano z = zw mirando a -Z: el fondo oscuro y una tabla por
    hilada, cada una un pelo distinta de saliente y de tono (como las laminas)."""
    g.caja(x0, x1, y0, y1, zw, zw + 0.06, k_junta)
    y = y0
    a = azar or g.azar
    while y < y1 - 0.02:
        yt = min(y + paso - 0.03, y1)
        kk = k if a.random() > 0.18 else "tabla_clara"
        g.caja(x0, x1, y, yt, zw - sale - a.uniform(0.0, 0.012), zw, kk)
        y += paso


def ventana_t(g, x, y, zw, w=1.1, h=0.85, k="ventana_t", marco="marco", alfeizar=True, cruz=False):
    """Ventana cuadrada de esquinas un poco redondas: marco blanco saliente, cristal encendido hundido,
    alfeizar. Fachada en z = zw mirando a -Z."""
    g.placa(rect_redondo(x, y, w + 0.22, h + 0.22, 0.1), zw + 0.02, zw - 0.07, marco)
    g.placa(rect_redondo(x, y, w, h, 0.05), zw - 0.03, zw - 0.045, k)
    if cruz:
        g.caja(x - 0.025, x + 0.025, y - h / 2, y + h / 2, zw - 0.075, zw - 0.045, marco)
        g.caja(x - w / 2, x + w / 2, y - 0.025, y + 0.025, zw - 0.075, zw - 0.045, marco)
    if alfeizar:
        g.caja(x - w / 2 - 0.15, x + w / 2 + 0.15, y - h / 2 - 0.16, y - h / 2 - 0.08, zw - 0.18, zw, marco)


def puerta_t(g, x, zw, w=0.95, h=2.05, k_hoja="marco_gris", ventanuco=True):
    """Puerta de cabaña: marco blanco, hoja gris clara con su ventanuco encendido y tirador."""
    g.caja(x - w / 2 - 0.1, x + w / 2 + 0.1, 0.0, h + 0.1, zw - 0.07, zw + 0.02, "marco")
    g.caja(x - w / 2, x + w / 2, 0.02, h, zw - 0.04, zw - 0.02, k_hoja)
    if ventanuco:
        g.placa(rect_redondo(x, h - 0.45, w * 0.45, 0.42, 0.06), zw - 0.045, zw - 0.055, "ventana_t")
    g.caja(x + w / 2 - 0.16, x + w / 2 - 0.1, 0.95, 1.12, zw - 0.09, zw - 0.04, "metal")


def farol_t(g, x, y, zw, k="ventana_t"):
    """Aplique sobre una puerta: soporte oscuro y pantalla encendida."""
    g.caja(x - 0.05, x + 0.05, y - 0.05, y + 0.12, zw - 0.18, zw, "perfil_osc")
    g.caja(x - 0.16, x + 0.16, y - 0.1, y - 0.04, zw - 0.32, zw - 0.12, k)
    g.caja(x - 0.18, x + 0.18, y - 0.04, y + 0.0, zw - 0.34, zw - 0.1, "perfil_osc")


def placa_solar(g, x, y, z, w, d, inclina=0.35, lado=0):
    """Placa solar inclinada sobre un bastidor: marco gris, celdas azul oscuro en rejilla y patas."""
    g.push(x, y, z, lado)
    h = math.sin(inclina) * d
    dz = math.cos(inclina) * d
    p0 = (-w / 2, 0.25, -dz / 2)
    g.hexa([(-w / 2, 0.25, -dz / 2), (w / 2, 0.25, -dz / 2), (w / 2, 0.25 + h, dz / 2), (-w / 2, 0.25 + h, dz / 2),
            (-w / 2, 0.30, -dz / 2), (w / 2, 0.30, -dz / 2), (w / 2, 0.30 + h, dz / 2), (-w / 2, 0.30 + h, dz / 2)], "gris_tec")
    nx, nz = max(1, int(w / 0.55)), max(1, int(d / 0.5))
    for i in range(nx):
        for j in range(nz):
            xa = -w / 2 + 0.04 + i * (w - 0.08) / nx
            xb = xa + (w - 0.08) / nx - 0.035
            ta, tb = j / nz, (j + 1) / nz - 0.035 / d
            za, zb = -dz / 2 + 0.04 + ta * (dz - 0.08), -dz / 2 + 0.04 + tb * (dz - 0.08)
            ya, yb = 0.30 + h * (za + dz / 2) / dz, 0.30 + h * (zb + dz / 2) / dz
            g.hexa([(xa, ya, za), (xb, ya, za), (xb, yb, zb), (xa, yb, zb),
                    (xa, ya + 0.015, za), (xb, ya + 0.015, za), (xb, yb + 0.015, zb), (xa, yb + 0.015, zb)], "panel_solar")
    for s in (-1, 1):
        g.caja(s * (w / 2 - 0.1) - 0.03, s * (w / 2 - 0.1) + 0.03, 0.0, 0.27, -dz / 2 + 0.05, -dz / 2 + 0.11, "metal")
        g.caja(s * (w / 2 - 0.1) - 0.03, s * (w / 2 - 0.1) + 0.03, 0.0, 0.27 + h, dz / 2 - 0.11, dz / 2 - 0.05, "metal")
    g.pop()


def escalones(g, x, z0, ancho, alto, n, k="tabla", hacia=-1):
    """Escalones de tablas que bajan de una tarima (altura `alto`) hacia -Z (hacia=-1) desde z0."""
    paso = alto / (n + 1)
    huella = 0.3
    for i in range(n):
        y = alto - paso * (i + 1)
        za = z0 + hacia * huella * i
        zb = z0 + hacia * huella * (i + 1)
        g.caja(x - ancho / 2, x + ancho / 2, y - 0.06, y, min(za, zb), max(za, zb), k)
        g.caja(x - ancho / 2, x + ancho / 2, 0.0, y - 0.06, min(za, zb) + 0.05, max(za, zb) - 0.05, "tabla_osc")


def barandilla(g, x0, x1, y, z, alto=0.9, k="tabla", eje="x", paso=0.12):
    """Barandilla de madera: pasamanos, larguero bajo y balaustres, a lo largo de x (o de z)."""
    L = abs(x1 - x0)
    n = max(2, int(L / 1.2) + 1)
    def bx(a0, a1, b0, b1, c0, c1, k):
        if eje == "x":
            g.caja(a0, a1, b0, b1, c0, c1, k)
        else:
            g.caja(c0, c1, b0, b1, a0, a1, k)
    xa, xb = min(x0, x1), max(x0, x1)
    bx(xa, xb, y + alto - 0.06, y + alto, z - 0.05, z + 0.05, k)
    bx(xa, xb, y + 0.18, y + 0.24, z - 0.03, z + 0.03, k)
    for i in range(n):
        t = xa + (xb - xa) * i / (n - 1)
        bx(t - 0.05, t + 0.05, y, y + alto, z - 0.05, z + 0.05, "tabla_osc")
    t = xa + paso
    while t < xb - paso / 2:
        bx(t - 0.015, t + 0.015, y + 0.24, y + alto - 0.06, z - 0.015, z + 0.015, k)
        t += paso


def faceta_copa(g, cx, cy, cz, r, semilla, k, k2=None, achat=0.85, sub=1):
    """Copa de arbol low-poly: un icosaedro facetado (peñasco) con dos tonos segun la cara."""
    peñasco(g, cx, cy, cz, r, r * achat, r, semilla, k_lado=k, k_techo=(k2 or k), k_bajo=k, sub=sub, techo_desde=0.35)


# ============================================================ cabañas modulares (lamina 1)

CAB_W = 4.2      # fondo (z)
CAB_H = 3.2      # alto de pared
CAB_SUELO = 0.45  # el suelo de la cabaña, sobre tacos


def cabana(nombre, L, semilla, puertas=(0.0,), ventanas=None, solar=4, porche="frente", anexo=False):
    """Cabaña modular de la lamina 1: caja de tablas sobre tacos de hormigon, con el MARCO BLANCO de
    esquinas redondas abrazando las dos testas, ventanas encendidas con marco blanco, puerta con
    ventanuco y farol, porche de tablas con escalones, placas solares inclinadas en el tejado plano,
    canalon, bajante y un poste con el numero."""
    g = G(semilla)
    a = g.azar
    W, H, y0 = CAB_W, CAB_H, CAB_SUELO
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    yt = y0 + H
    # tacos y faldon oscuro
    for xx in (x0 + 0.5, 0.0, x1 - 0.5) if L > 7 else (x0 + 0.5, x1 - 0.5):
        for zz in (z0 + 0.45, z1 - 0.45):
            g.caja(xx - 0.25, xx + 0.25, 0.0, y0, zz - 0.25, zz + 0.25, "zocalo_t")
    g.caja(x0 + 0.15, x1 - 0.15, 0.05, y0, z0 + 0.12, z1 - 0.12, "tabla_osc")
    # cuerpo
    g.caja(x0 + 0.2, x1 - 0.2, y0, yt, z0 + 0.06, z1 - 0.06, "tabla_osc", solido=False)
    g.solido(x0, x1, 0.0, yt + 0.3, z0, z1)
    # fachada de tablas (delante y detras)
    huecos = []
    for px in puertas:
        huecos.append((px - 0.6, px + 0.6))
    for (zz, lado) in ((z0, 0), (z1, 2)):
        g.push(0, 0, 0, lado)
        tablas_pared(g, x0 + 0.25, x1 - 0.25, y0, yt, -W / 2 + 0.06, azar=random.Random(semilla + lado))
        g.pop()
    # testas: tablas tambien (dentro del marco)
    for lado in (1, 3):
        g.push(0, 0, 0, lado)
        tablas_pared(g, -W / 2 + 0.2, W / 2 - 0.2, y0, yt, -L / 2 + 0.2, paso=0.24, azar=random.Random(semilla + 7 + lado))
        g.pop()
    # el marco blanco redondeado en las dos testas: contorno (z, y)
    rr = 0.75
    ext = rect_redondo(0.0, y0 + H / 2, W + 0.42, H + 0.5, rr, n=4)
    inn = rect_redondo(0.0, y0 + H / 2, W - 0.12, H - 0.08, rr - 0.3, n=4)
    for (xa, xb) in ((x0 - 0.12, x0 + 0.45), (x1 - 0.45, x1 + 0.12)):
        anillo_perfil(g, ext, inn, xa, xb, "marco")
    # techo: cubierta plana con un pelo de pendiente atras, alero y canalon
    g.caja(x0 + 0.3, x1 - 0.3, yt, yt + 0.18, z0 - 0.05, z1 + 0.05, "cubierta")
    g.caja(x0 + 0.3, x1 - 0.3, yt + 0.18, yt + 0.24, z0 - 0.08, z0 + 0.04, "marco_gris")
    g.caja(x0 + 0.4, x1 - 0.4, yt - 0.02, yt + 0.08, z1 + 0.05, z1 + 0.2, "metal")
    g.cil(x1 - 0.65, 0.1, z1 + 0.14, 0.05, 0.05, yt, "metal", lados=6)
    # ventanas encendidas: delante entre puertas, detras corridas, y una por testa
    if ventanas is None:
        ventanas = []
        x = x0 + 1.2
        while x < x1 - 0.9:
            if all(abs(x - px) > 1.4 for px in puertas):
                ventanas.append(x)
            x += 1.9
    for vx in ventanas:
        ventana_t(g, vx, y0 + 1.55, z0, 1.1, 0.8)
    g.push(0, 0, 0, 2)
    for vx in [x0 + 1.6 + i * 2.6 for i in range(int((L - 2.4) / 2.6) + 1)]:
        ventana_t(g, -vx, y0 + 1.6, -W / 2, 1.3, 0.75)
    g.pop()
    g.push(0, 0, 0, 1)
    ventana_t(g, 0.0, y0 + 1.6, -L / 2 + 0.15, 1.0, 0.7)
    g.pop()
    # puertas (desde el suelo de la cabaña), farol y porche
    for px in puertas:
        g.push(0, y0, 0, 0)
        puerta_t(g, px, z0 - 0.02)
        farol_t(g, px, 2.45, z0 - 0.02)
        g.pop()
        g.ancla("luz", px, y0 + 2.3, z0 - 0.6, 1.0, 0.75, 0.45, 6.0)
    if porche:
        px = puertas[0]
        pw = 2.6 if not anexo else min(L - 1.0, 5.0)
        pcx = px if not anexo else 0.0
        g.caja(pcx - pw / 2, pcx + pw / 2, y0 - 0.12, y0 - 0.02, z0 - 1.5, z0, "tabla")
        for k in range(int(pw / 0.2)):
            xx = pcx - pw / 2 + 0.1 + k * 0.2
            g.caja(xx - 0.008, xx + 0.008, y0 - 0.025, y0 - 0.015, z0 - 1.5, z0, "tabla_osc")
        for s in (-1, 1):
            g.caja(pcx + s * pw / 2 - 0.08, pcx + s * pw / 2 + 0.08, 0.0, y0 - 0.12, z0 - 1.45, z0 - 1.3, "tabla_osc")
        g.solido(pcx - pw / 2, pcx + pw / 2, 0.0, y0 - 0.02, z0 - 1.5, z0)
        escalones(g, px, z0 - 1.5, 1.2, y0, 2)
        if anexo:
            barandilla(g, pcx - pw / 2, px - 0.7, y0 - 0.02, z0 - 1.45)
            barandilla(g, px + 0.7, pcx + pw / 2, y0 - 0.02, z0 - 1.45)
    # placas solares en el tejado (en fila, inclinadas hacia -Z)
    if solar:
        ancho = min(L - 1.6, solar * 1.05)
        placa_solar(g, a.uniform(-0.3, 0.3), yt + 0.18, 0.3, ancho, 1.6, 0.42)
    # poste con el numero junto al porche
    xx = x0 - 0.2 if a.random() < 0.5 else x1 + 0.2
    g.cil(xx, 0.0, z0 - 0.9, 0.05, 0.05, 1.1, "tabla_osc", lados=6)
    g.caja(xx - 0.2, xx + 0.2, 0.85, 1.15, z0 - 0.95, z0 - 0.88, "marco")
    g.ancla("cable", x0 + 0.5, yt + 0.1, z0 - 0.1)
    g.ancla("cable", x1 - 0.5, yt + 0.1, z0 - 0.1)
    return g.objeto(nombre, (L + 0.6, W + (1.9 if porche else 0.6)), yt + 1.3, bisel=0.06)


# ============================================================ plataforma redonda (lamina 1)

PAD_R = 18.0
PAD_BORDE = 1.6


def pista():
    """Plataforma redonda de la lamina 1: losa de asfalto oscuro con el escalon claro de hormigon, el
    anillo AMARILLO de toma, una cruz blanca de marcas, juntas y manchas, y luces empotradas alternas
    VERDES y AZULES en el borde (anclas `baliza`). La cara de arriba a 0,12 m."""
    g = G(907)
    a = g.azar
    R = PAD_R
    n = 56
    circ = lambda r: [(math.cos(2 * PI * j / n) * r, math.sin(2 * PI * j / n) * r) for j in range(n)]
    g.poligono(circ(R + 0.05), -0.3, 0.12, "asfalto")
    for j in range(n):
        t0, t1 = 2 * PI * j / n, 2 * PI * (j + 1) / n
        c0, s0, c1, s1 = math.cos(t0), math.sin(t0), math.cos(t1), math.sin(t1)
        r0, r1, r2 = R + 0.05, R + PAD_BORDE, R + PAD_BORDE + 0.7
        g.hexa([(c0 * r0, -0.3, s0 * r0), (c1 * r0, -0.3, s1 * r0), (c1 * r1, -0.3, s1 * r1), (c0 * r1, -0.3, s0 * r1),
                (c0 * r0, 0.24, s0 * r0), (c1 * r0, 0.24, s1 * r0), (c1 * r1, 0.24, s1 * r1), (c0 * r1, 0.24, s0 * r1)], "asfalto_borde")
        g.hexa([(c0 * r1, -0.3, s0 * r1), (c1 * r1, -0.3, s1 * r1), (c1 * r2, -0.3, s1 * r2), (c0 * r2, -0.3, s0 * r2),
                (c0 * r1, 0.24, s0 * r1), (c1 * r1, 0.24, s1 * r1), (c1 * r2, -0.02, s1 * r2), (c0 * r2, -0.02, s0 * r2)], "zocalo_t")

    def corona(R0, R1, y, k, n=56, paso=1.0):
        for j in range(n):
            t0 = 2 * PI * j / n
            t1 = t0 + 2 * PI / n * paso
            g.poligono([(math.cos(t0) * R0, math.sin(t0) * R0), (math.cos(t1) * R0, math.sin(t1) * R0),
                        (math.cos(t1) * R1, math.sin(t1) * R1), (math.cos(t0) * R1, math.sin(t0) * R1)], y, y + 0.012, k)

    corona(15.6, 16.3, 0.12, "pintura", n=64)
    corona(16.8, 17.0, 0.12, "pintura_blanca", n=48, paso=0.55)
    corona(6.2, 6.5, 0.12, "pintura_blanca", n=40)
    # cruz de marcas blancas (cuatro brazos con raya discontinua) y una T de toma amarilla
    for lado in range(4):
        g.push(0, 0, 0, lado)
        g.poligono([(-0.35, -6.6), (0.35, -6.6), (0.35, -14.8), (-0.35, -14.8)], 0.12, 0.132, "pintura_blanca")
        for k in range(4):
            z = -7.4 - k * 2.0
            g.poligono([(-1.5, z), (-0.6, z), (-0.6, z - 0.9), (-1.5, z - 0.9)], 0.12, 0.132, "pintura_blanca")
            g.poligono([(0.6, z), (1.5, z), (1.5, z - 0.9), (0.6, z - 0.9)], 0.12, 0.132, "pintura_blanca")
        g.pop()
    g.poligono([(-2.6, -0.4), (2.6, -0.4), (2.6, 0.4), (-2.6, 0.4)], 0.12, 0.134, "pintura")
    g.poligono([(-0.4, -2.6), (0.4, -2.6), (0.4, 2.6), (-0.4, 2.6)], 0.12, 0.134, "pintura")
    # juntas de la losa y manchas de quemado (oscuras, sueltas)
    for r in (9.5, 13.0):
        corona(r - 0.025, r + 0.025, 0.12, "goma", n=48)
    for _ in range(9):
        t, rr = a.uniform(0, 2 * PI), a.uniform(3.0, 13.0)
        cx, cz = math.cos(t) * rr, math.sin(t) * rr
        m = a.randint(8, 11)
        pts = [(cx + math.cos(2 * PI * j / m) * a.uniform(0.9, 1.8), cz + math.sin(2 * PI * j / m) * a.uniform(0.9, 1.8)) for j in range(m)]
        g.poligono(pts, 0.12, 0.124, "goma")
    # luces empotradas en el escalon, verdes y azules alternas
    for j in range(28):
        t = 2 * PI * (j + 0.5) / 28
        x, z = math.cos(t) * (R + 0.8), math.sin(t) * (R + 0.8)
        g.cil(x, 0.22, z, 0.22, 0.2, 0.06, "goma", lados=8)
        g.cil(x, 0.26, z, 0.14, 0.12, 0.05, "luz_verde_t" if j % 2 else "luz_azul_t", lados=8)
        if j % 2 == 0:
            g.ancla("baliza", x, 0.4, z)
    return g.objeto("pt_pista", (2 * (R + PAD_BORDE + 0.8), 2 * (R + PAD_BORDE + 0.8)), 0.25, bisel=0.0)


# ============================================================ muelle de ranuras, bahias, numeros

def ranura():
    """Hueco del muelle: tarima de tablas con el cuadro amarillo pintado y un pale encima (cara de
    arriba a 0,14, donde el juego apoya las cajas)."""
    g = G(913)
    g.caja(-1.0, 1.0, 0.0, 0.03, -1.0, 1.0, "tabla_gris")
    for (x0, x1, z0, z1) in ((-1.0, 1.0, -1.0, -0.88), (-1.0, 1.0, 0.88, 1.0), (-1.0, -0.88, -0.88, 0.88), (0.88, 1.0, -0.88, 0.88)):
        g.caja(x0, x1, 0.03, 0.04, z0, z1, "pintura")
    for x in (-0.55, 0.0, 0.55):
        g.caja(x - 0.06, x + 0.06, 0.03, 0.1, -0.6, 0.6, "tabla_osc")
    for k in range(5):
        z = -0.6 + 0.12 + k * 0.24
        g.caja(-0.6, 0.6, 0.1, 0.14, z - 0.1, z + 0.1, "tabla_clara")
    return g.objeto("pt_ranura", (2.0, 2.0), 0.14, bisel=0.0)


def bahia():
    """Bahia de entrega: rectangulo pintado con franja de peligro, flecha y el poste de madera con la
    luz de estado (ancla `luzbahia`)."""
    g = G(914)
    W, D = 4.0, 4.6
    t = 0.14
    for (x0, x1, z0, z1) in ((-W / 2, W / 2, D / 2 - t, D / 2), (-W / 2, -W / 2 + t, -D / 2, D / 2), (W / 2 - t, W / 2, -D / 2, D / 2)):
        g.caja(x0, x1, 0.0, 0.012, z0, z1, "pintura")
    for k in range(8):
        x = -W / 2 + 0.2 + k * 0.45
        g.poligono([(x, -D / 2), (x + 0.22, -D / 2), (x + 0.5, -D / 2 + 0.35), (x + 0.28, -D / 2 + 0.35)], 0.0, 0.012, "pintura")
    g.poligono([(-0.25, -0.8), (-0.25, 0.3), (-0.6, 0.3), (0.0, 1.1), (0.6, 0.3), (0.25, 0.3), (0.25, -0.8)], 0.0, 0.013, "pintura_blanca")
    x, z = W / 2 + 0.25, -D / 2 + 0.3
    g.caja(x - 0.2, x + 0.2, 0.0, 0.15, z - 0.2, z + 0.2, "zocalo_t")
    g.caja(x - 0.08, x + 0.08, 0.15, 2.4, z - 0.08, z + 0.08, "tabla", solido=True)
    g.caja(x - 0.18, x + 0.18, 2.3, 2.75, z - 0.18, z + 0.18, "marco")
    g.caja(x - 0.22, x + 0.22, 2.75, 2.85, z - 0.22, z + 0.22, "cubierta")
    g.ancla("luzbahia", x, 2.52, z)
    g.caja(x - 0.13, x + 0.13, 1.1, 1.45, z - 0.21, z - 0.08, "perfil_osc")
    g.caja(x - 0.1, x + 0.1, 1.15, 1.4, z - 0.22, z - 0.21, "pantalla")
    return g.objeto("pt_bahia", (W + 0.8, D), 2.85, bisel=0.0)


def pieza_digito(d):
    g = G(d)
    digito(g, d, 0.0, 0.0, 1.0, "pintura_blanca", 0.01)
    return g.objeto("pt_dig_%d" % d, (0.6, 1.0), 0.03, bisel=0.0)


# ============================================================ la terminal de contratos

def terminal():
    """Terminal de contratos: kiosco de tablas con el marco blanco redondeado, consola inclinada con la
    pantalla (mira a -Z), tejadillo con una placa solar, farol, y un mastil con el cartel holografico
    verde visible por las dos caras."""
    g = G(921)
    g.caja(-1.3, 1.3, 0.0, 0.12, -0.8, 0.7, "tabla_gris")
    g.caja(-1.0, 1.0, 0.12, 1.05, -0.42, 0.42, "tabla")
    g.solido(-1.0, 1.0, 0.0, 1.05, -0.42, 0.42)
    g.push(0, 0, 0, 0)
    tablas_pared(g, -0.95, 0.95, 0.15, 1.0, -0.42, paso=0.2)
    g.pop()
    ext = rect_redondo(0.0, 0.6, 1.0, 1.2, 0.3, n=3)
    inn = rect_redondo(0.0, 0.6, 0.74, 0.96, 0.18, n=3)
    for (xa, xb) in ((-1.1, -0.92), (0.92, 1.1)):
        anillo_perfil(g, ext, inn, xa, xb, "marco")
    g.hexa([(-0.7, 1.05, -0.32), (0.7, 1.05, -0.32), (0.7, 1.05, 0.32), (-0.7, 1.05, 0.32),
            (-0.7, 1.4, 0.0), (0.7, 1.4, 0.0), (0.7, 1.62, 0.32), (-0.7, 1.62, 0.32)], "marco_gris")
    g.hexa([(-0.6, 1.1, -0.28), (0.6, 1.1, -0.28), (0.6, 1.1, -0.255), (-0.6, 1.1, -0.255),
            (-0.6, 1.39, -0.03), (0.6, 1.39, -0.03), (0.6, 1.39, -0.005), (-0.6, 1.39, -0.005)], "pantalla")
    g.caja(-0.5, 0.2, 1.05, 1.09, -0.52, -0.34, "gris_tec")
    g.caja(0.3, 0.6, 1.05, 1.12, -0.52, -0.36, "luz_verde_t")
    # tejadillo sobre dos postes, con la placa solar
    for s in (-1, 1):
        g.caja(s * 1.05 - 0.07, s * 1.05 + 0.07, 1.05, 2.75, 0.3, 0.44, "tabla_osc")
    g.hexa([(-1.4, 2.72, 0.6), (1.4, 2.72, 0.6), (1.4, 2.5, -1.05), (-1.4, 2.5, -1.05),
            (-1.4, 2.84, 0.6), (1.4, 2.84, 0.6), (1.4, 2.62, -1.05), (-1.4, 2.62, -1.05)], "cubierta")
    g.caja(-1.4, 1.4, 2.38, 2.52, -1.08, -1.0, "marco")
    placa_solar(g, 0.0, 2.68, -0.2, 2.2, 1.2, 0.18)
    farol_t(g, 0.0, 2.4, -0.95)
    # mastil y cartel holografico verde, por las dos caras
    g.cil(0.0, 0.0, 0.8, 0.09, 0.07, 4.7, "tabla_osc", lados=8, solido=True)
    g.push(0.0, 4.1, 0.68, 0)
    for zz in ((-0.05, 0.05), (0.1, 0.16)):
        for (x0, x1, y0, y1) in ((-0.55, 0.55, 0.45, 0.55), (-0.55, 0.55, -0.55, -0.45), (-0.55, -0.45, -0.45, 0.45), (0.45, 0.55, -0.45, 0.45)):
            g.caja(x0, x1, y0, y1, zz[0], zz[1], "holo_verde")
        g.caja(-0.2, 0.2, -0.2, 0.2, zz[0] + 0.02, zz[1] - 0.02, "holo_verde")
    g.caja(-0.62, 0.62, -0.62, 0.62, 0.06, 0.1, "perfil_osc")
    g.pop()
    g.cil(0.0, 4.7, 0.8, 0.12, 0.1, 0.08, "luz_roja", lados=6)
    g.ancla("luz", 0.0, 2.2, -0.9, 0.5, 1.0, 0.6, 6.0)
    g.ancla("terminal", 0.0, 0.0, -1.0)
    g.ancla("mira", 0.0, 1.35, -0.1)
    return g.objeto("pt_terminal", (2.8, 1.9), 4.8, bisel=0.05)


# ============================================================ el almacen de recepcion

def almacen():
    """Almacen de recepcion: granero grande de tablas con el marco blanco redondeado en las testas (como
    las cabañas), tejado a dos aguas de chapa gris con placas solares, cuatro portones numerados
    delante (las bahias) con su luz, marquesina, cartel encendido y una puerta de personal."""
    g = G(931)
    a = g.azar
    W, D, H = 22.0, 10.0, 5.6
    x0, x1, z0, z1 = -W / 2, W / 2, -D / 2, D / 2
    g.caja(x0, x1, 0.0, 0.35, z0, z1, "zocalo_t")
    g.caja(x0 + 0.2, x1 - 0.2, 0.35, H, z0 + 0.1, z1 - 0.1, "tabla_osc")
    g.solido(x0, x1, 0.0, H + 2.2, z0, z1)
    for (lado, L2, W2) in ((0, W, D), (2, W, D)):
        g.push(0, 0, 0, lado)
        tablas_pared(g, -L2 / 2 + 0.3, L2 / 2 - 0.3, 0.35, H, -W2 / 2 + 0.1, paso=0.3, azar=random.Random(931 + lado))
        g.pop()
    for lado in (1, 3):
        g.push(0, 0, 0, lado)
        tablas_pared(g, -D / 2 + 0.3, D / 2 - 0.3, 0.35, H, -W / 2 + 0.2, paso=0.3, azar=random.Random(940 + lado))
        # frontón de tablas bajo el caballete
        g.hexa([(-D / 2 + 0.3, H, -W / 2 + 0.22), (D / 2 - 0.3, H, -W / 2 + 0.22), (D / 2 - 0.3, H, -W / 2 + 0.3), (-D / 2 + 0.3, H, -W / 2 + 0.3),
                (-0.05, H + 2.0, -W / 2 + 0.22), (0.05, H + 2.0, -W / 2 + 0.22), (0.05, H + 2.0, -W / 2 + 0.3), (-0.05, H + 2.0, -W / 2 + 0.3)], "tabla")
        g.pop()
    # marco blanco en las testas, siguiendo el perfil de la casa (pared + tejado)
    perf_e = [(-D / 2 - 0.25, 0.0), (D / 2 + 0.25, 0.0), (D / 2 + 0.25, H + 0.1), (0.0, H + 2.45), (-D / 2 - 0.25, H + 0.1)]
    perf_i = [(-D / 2 + 0.15, 0.3), (D / 2 - 0.15, 0.3), (D / 2 - 0.15, H - 0.05), (0.0, H + 1.95), (-D / 2 + 0.15, H - 0.05)]
    for (xa, xb) in ((x0 - 0.15, x0 + 0.4), (x1 - 0.4, x1 + 0.15)):
        anillo_perfil(g, perf_e, perf_i, xa, xb, "marco")
    # tejado a dos aguas de chapa con ondas, y placas solares en el faldon delantero
    for s in (-1, 1):
        zA, zB = s * (D / 2 + 0.5), 0.0
        yA, yB = H - 0.2, H + 2.2
        g.hexa([(x0 - 0.3, yA, zA), (x1 + 0.3, yA, zA), (x1 + 0.3, yB, zB), (x0 - 0.3, yB, zB),
                (x0 - 0.3, yA + 0.15, zA), (x1 + 0.3, yA + 0.15, zA), (x1 + 0.3, yB + 0.15, zB), (x0 - 0.3, yB + 0.15, zB)], "cubierta")
        for k in range(22):
            xx = x0 + 0.2 + k * (W - 0.4) / 21
            g.hexa([(xx - 0.05, yA + 0.15, zA), (xx + 0.05, yA + 0.15, zA), (xx + 0.05, yB + 0.15, zB), (xx - 0.05, yB + 0.15, zB),
                    (xx - 0.05, yA + 0.2, zA), (xx + 0.05, yA + 0.2, zA), (xx + 0.05, yB + 0.2, zB), (xx - 0.05, yB + 0.2, zB)], "gris_tec")
    g.caja(x0 - 0.3, x1 + 0.3, H + 2.25, H + 2.4, -0.18, 0.18, "marco_gris")
    incl = math.atan2(2.2, D / 2 + 0.5)
    for xx in (-7.0, -2.4, 2.4, 7.0):
        g.push(xx, H + 1.1, -2.6, 0)
        placa_solar(g, 0.0, 0.0, 0.0, 4.0, 2.4, incl - 0.05)
        g.pop()
    zw = z0
    # portones
    for k in range(4):
        x = (k - 1.5) * 4.6
        for (xa, xb, ya, yb) in ((x - 1.85, x - 1.65, 0.0, 3.6), (x + 1.65, x + 1.85, 0.0, 3.6), (x - 1.85, x + 1.85, 3.45, 3.65)):
            g.caja(xa, xb, ya, yb, zw - 0.14, zw + 0.2, "marco")
        g.caja(x - 1.65, x + 1.65, 0.0, 3.45, zw - 0.08, zw - 0.05, "gris_tec")
        for j in range(15):
            y = 0.15 + j * 0.22
            g.caja(x - 1.65, x + 1.65, y, y + 0.06, zw - 0.11, zw - 0.08, "marco_gris")
        digito_pared(g, k + 1, x, 4.15, zw + 0.02, 0.45)
        g.caja(x - 0.35, x + 0.35, 3.85, 3.95, zw - 0.45, zw, "perfil_osc")
        g.caja(x - 0.3, x + 0.3, 3.83, 3.85, zw - 0.42, zw - 0.03, "ventana_t")
        g.ancla("luz", x, 3.6, zw - 0.8, 1.0, 0.78, 0.5, 7.0)
    # marquesina corrida sobre los portones
    g.hexa([(x0 + 0.6, 4.55, zw), (x1 - 0.6, 4.55, zw), (x1 - 0.6, 4.3, zw - 2.0), (x0 + 0.6, 4.3, zw - 2.0),
            (x0 + 0.6, 4.68, zw), (x1 - 0.6, 4.68, zw), (x1 - 0.6, 4.43, zw - 2.0), (x0 + 0.6, 4.43, zw - 2.0)], "cubierta")
    g.caja(x0 + 0.6, x1 - 0.6, 4.2, 4.33, zw - 2.05, zw - 1.95, "marco")
    for k in range(6):
        xx = x0 + 1.0 + k * (W - 2.0) / 5
        g.tubo((xx, 4.5, zw), (xx, 5.3, zw + 0.5), 0.05, "perfil_osc", lados=5)
    # puerta de personal y cartel en la testa de -X
    g.push(x0, 0, 0, 3)
    g.caja(-1.6, 1.6, 3.9, 4.8, -0.45, -0.15, "marco")
    g.caja(-1.5, 1.5, 4.0, 4.7, -0.47, -0.45, "tabla_osc")
    for k in range(3):
        g.caja(-1.2 + k * 0.9, -0.7 + k * 0.9, 4.15, 4.55, -0.48, -0.47, "ventana_t")
    puerta_t(g, 0.0, -0.4)
    farol_t(g, 0.0, 2.45, -0.4)
    g.pop()
    g.ancla("puerta", x0 - 0.9, 0.0, 0.0, 3)
    # bidones y un banco de trabajo junto a la testa de +X
    for (xx, zz) in ((x1 + 0.6, z0 + 1.0), (x1 + 0.6, z0 + 1.8)):
        g.cil(xx, 0.0, zz, 0.32, 0.32, 0.95, a.choice(("naranja_tec", "lona_azul")), lados=10)
    return g.objeto("pt_almacen", (W + 1.2, D + 1.2), H + 2.5, bisel=0.06)


# ============================================================ costa (lamina 2)

def sillares(g, x0, x1, y0, y1, zw, semilla, k="cal_sombra", n=6, r=0.25):
    """Manchas de revoque gastado sobre una pared encalada (z = zw, mira a -Z)."""
    a = random.Random(semilla)
    for _ in range(n):
        cx, cy = a.uniform(x0 + 0.4, x1 - 0.4), a.uniform(y0 + 0.3, y1 - 0.3)
        m = a.randint(7, 9)
        rr = r * a.uniform(0.6, 1.4)
        pts = [(cx + math.cos(2 * PI * j / m) * rr * a.uniform(0.8, 1.3), cy + math.sin(2 * PI * j / m) * rr * 0.6 * a.uniform(0.8, 1.2)) for j in range(m)]
        g.placa(pts, zw + 0.01, zw - 0.006, k)


def ventana_postigos(g, x, y, zw, w=0.8, h=0.95, k_postigo="postigo_azul"):
    """Ventana de casa encalada: hueco encendido con marco de madera, postigos abiertos y alfeizar."""
    g.caja(x - w / 2 - 0.08, x + w / 2 + 0.08, y - h / 2 - 0.08, y + h / 2 + 0.08, zw - 0.05, zw + 0.02, "tabla_osc")
    g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, zw - 0.06, zw - 0.045, "ventana_t")
    g.caja(x - 0.025, x + 0.025, y - h / 2, y + h / 2, zw - 0.08, zw - 0.05, "tabla_osc")
    for s in (-1, 1):
        xa = x + s * (w / 2 + 0.1)
        g.caja(min(xa, xa + s * w / 2), max(xa, xa + s * w / 2), y - h / 2, y + h / 2, zw - 0.09, zw - 0.05, k_postigo)
        for j in range(4):
            yy = y - h / 2 + 0.12 + j * (h - 0.24) / 3
            g.caja(min(xa, xa + s * w / 2) + 0.04, max(xa, xa + s * w / 2) - 0.04, yy - 0.015, yy + 0.015, zw - 0.1, zw - 0.09, "tabla_osc")
    g.caja(x - w / 2 - 0.15, x + w / 2 + 0.15, y - h / 2 - 0.16, y - h / 2 - 0.06, zw - 0.16, zw, "piedra_g_clara")


def tejado_paja(g, x0, x1, z0, z1, y, alto, sale=0.55, semilla=1):
    """Tejado de paja a cuatro aguas: un tronco de piramide gordo con alero, el caballete y flecos
    (tiras colgando del alero)."""
    a = random.Random(semilla)
    X0, X1, Z0, Z1 = x0 - sale, x1 + sale, z0 - sale, z1 + sale
    cx = (x0 + x1) / 2
    dx = max((X1 - X0) / 2 - (Z1 - Z0) / 2, 0.2)
    g.hexa([(X0, y - 0.25, Z0), (X1, y - 0.25, Z0), (X1, y - 0.25, Z1), (X0, y - 0.25, Z1),
            (cx - dx, y + alto, (Z0 + Z1) / 2 - 0.15), (cx + dx, y + alto, (Z0 + Z1) / 2 - 0.15),
            (cx + dx, y + alto, (Z0 + Z1) / 2 + 0.15), (cx - dx, y + alto, (Z0 + Z1) / 2 + 0.15)], "paja")
    # capa de abajo mas oscura (el grueso del alero)
    g.caja(X0 + 0.05, X1 - 0.05, y - 0.4, y - 0.22, Z0 + 0.05, Z1 - 0.05, "paja_osc")
    # caballete atado
    g.caja(cx - dx - 0.15, cx + dx + 0.15, y + alto - 0.05, y + alto + 0.18, (Z0 + Z1) / 2 - 0.22, (Z0 + Z1) / 2 + 0.22, "paja_osc")
    # flecos en el alero (delante y detras)
    for zz, s in ((Z0, -1), (Z1, 1)):
        x = X0 + 0.1
        while x < X1 - 0.1:
            l = a.uniform(0.12, 0.3)
            g.caja(x, x + 0.18, y - 0.4 - l, y - 0.35, zz - s * 0.02 - 0.04, zz - s * 0.02 + 0.04, "paja_osc")
            x += a.uniform(0.25, 0.4)


def tejado_teja(g, x0, x1, z0, z1, y, alto, sale=0.4, semilla=1):
    """Tejado de teja roja a dos aguas (caballete en x), con hiladas de teja, aleros y los hastiales."""
    X0, X1 = x0 - sale, x1 + sale
    zc = (z0 + z1) / 2
    for (zA, zB) in ((z0 - sale, zc), (z1 + sale, zc)):
        yA, yB = y - 0.1, y + alto
        g.hexa([(X0, yA, zA), (X1, yA, zA), (X1, yB, zB), (X0, yB, zB),
                (X0, yA + 0.14, zA), (X1, yA + 0.14, zA), (X1, yB + 0.14, zB), (X0, yB + 0.14, zB)], "teja")
        # hiladas: escalones oscuros cada 0,35
        n = int(abs(zB - zA) / 0.35)
        for k in range(1, n):
            t = k / n
            zz, yy = zA + (zB - zA) * t, yA + (yB - yA) * t
            g.caja(X0 + 0.02, X1 - 0.02, yy + 0.12, yy + 0.19, min(zz, zz + 0.12 * (1 if zB > zA else -1)), max(zz, zz + 0.12 * (1 if zB > zA else -1)), "teja_osc")
    g.caja(X0, X1, y + alto + 0.05, y + alto + 0.28, zc - 0.18, zc + 0.18, "teja_osc")
    # hastiales encalados
    for xx in (x0, x1):
        g.hexa([(xx - 0.08, y, z0), (xx + 0.08, y, z0), (xx + 0.08, y, z1), (xx - 0.08, y, z1),
                (xx - 0.08, y + alto - 0.05, zc - 0.05), (xx + 0.08, y + alto - 0.05, zc - 0.05),
                (xx + 0.08, y + alto - 0.05, zc + 0.05), (xx - 0.08, y + alto - 0.05, zc + 0.05)], "cal")


def casa_costa(nombre, L, W, techo, semilla, pilotes=False, porche=False):
    """Casa encalada de la lamina 2: paredes blancas de aristas blandas sobre un zocalo de piedra, puerta
    de madera, ventanas con postigos de color, manchas de revoque, tejado de PAJA (cuatro aguas) o de
    TEJA ROJA (dos aguas, con chimenea). Sobre PILOTES: la casa en alto con una terraza de tablas y su
    escalera. Con PORCHE: tejadillo de paja sobre postes delante de la puerta."""
    g = G(semilla)
    a = g.azar
    y0 = 1.5 if pilotes else 0.3
    H = 2.9
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    if pilotes:
        for xx in (x0 + 0.3, 0.0, x1 - 0.3):
            for zz in (z0 - 1.1, z0 + 0.3, z1 - 0.3):
                g.cil(xx, -1.2, zz, 0.14, 0.12, y0 + 1.2, "tabla_osc", lados=6)
        g.caja(x0 - 0.2, x1 + 0.2, y0 - 0.2, y0, z0 - 1.6, z1 + 0.2, "tabla")
        for k in range(int((L + 0.4) / 0.25)):
            xx = x0 - 0.2 + 0.12 + k * 0.25
            g.caja(xx - 0.01, xx + 0.01, y0 - 0.005, y0 + 0.002, z0 - 1.6, z0, "tabla_osc")
        barandilla(g, x0 - 0.15, x1 + 0.15, y0, z0 - 1.55)
        g.solido(x0 - 0.2, x1 + 0.2, 0.0, y0, z0 - 1.6, z1 + 0.2)
        # escalera al costado
        g.push(x1 + 0.2, 0, z0 - 0.8, 1)
        escalones(g, 0.0, 0.0, 1.0, y0, 5, hacia=-1)
        g.pop()
    else:
        g.caja(x0 - 0.1, x1 + 0.1, 0.0, y0, z0 - 0.1, z1 + 0.1, "piedra_g")
    g.caja(x0, x1, y0, y0 + H, z0, z1, "cal", solido=True)
    sillares(g, x0, x1, y0, y0 + H, z0, semilla, n=5)
    g.push(0, 0, 0, 2)
    sillares(g, -x1, -x0, y0, y0 + H, -W / 2, semilla + 1, n=4)
    g.pop()
    # puerta y ventanas
    px = a.choice((-0.6, 0.0, 0.6)) if L > 4.5 else 0.0
    g.caja(px - 0.6, px + 0.6, y0, y0 + 2.15, z0 - 0.06, z0 + 0.02, "tabla_osc")
    g.caja(px - 0.5, px + 0.5, y0 + 0.02, y0 + 2.05, z0 - 0.04, z0 - 0.01, "tabla")
    for k in range(4):
        xx = px - 0.5 + 0.125 + k * 0.25
        g.caja(xx - 0.01, xx + 0.01, y0 + 0.05, y0 + 2.0, z0 - 0.05, z0 - 0.04, "tabla_osc")
    g.caja(px + 0.32, px + 0.38, y0 + 0.95, y0 + 1.1, z0 - 0.08, z0 - 0.04, "metal")
    g.ancla("puerta", px, y0, z0 - 0.5, 0)
    k_post = a.choice(("postigo_azul", "postigo_verde"))
    for vx in (x0 + 1.0, x1 - 1.0):
        if abs(vx - px) > 1.3:
            ventana_postigos(g, vx, y0 + 1.5, z0, 0.75, 0.9, k_post)
    g.push(0, 0, 0, 2)
    ventana_postigos(g, 0.0, y0 + 1.5, -W / 2, 0.75, 0.9, k_post)
    g.pop()
    g.push(0, 0, 0, 1)
    ventana_postigos(g, 0.0, y0 + 1.5, -L / 2, 0.6, 0.75, k_post)
    g.pop()
    g.ancla("luz", px, y0 + 2.3, z0 - 0.6, 1.0, 0.75, 0.45, 5.0)
    # farol junto a la puerta
    farol_t(g, px + 0.85, y0 + 2.2, z0)
    # tejado
    if techo == "paja":
        tejado_paja(g, x0, x1, z0, z1, y0 + H, 2.0 if W > 4 else 1.7, semilla=semilla)
        alto = y0 + H + 2.2
    else:
        tejado_teja(g, x0, x1, z0, z1, y0 + H, 1.6)
        cxh = x1 - 1.0
        g.caja(cxh - 0.3, cxh + 0.3, y0 + H + 0.5, y0 + H + 2.3, 0.5, 1.1, "cal")
        g.caja(cxh - 0.36, cxh + 0.36, y0 + H + 2.3, y0 + H + 2.42, 0.44, 1.16, "teja_osc")
        g.ancla("humo", cxh, y0 + H + 2.5, 0.8)
        alto = y0 + H + 2.4
    if porche and not pilotes:
        for s in (-1, 1):
            g.caja(px + s * 1.3 - 0.08, px + s * 1.3 + 0.08, 0.0, 2.6, z0 - 1.8, z0 - 1.64, "tabla_osc")
        g.hexa([(px - 1.7, 2.5, z0 - 2.1), (px + 1.7, 2.5, z0 - 2.1), (px + 1.7, y0 + H - 0.1, z0), (px - 1.7, y0 + H - 0.1, z0),
                (px - 1.7, 2.7, z0 - 2.1), (px + 1.7, 2.7, z0 - 2.1), (px + 1.7, y0 + H + 0.1, z0), (px - 1.7, y0 + H + 0.1, z0)], "paja")
        g.caja(px - 1.5, px + 1.5, 0.0, 0.12, z0 - 1.9, z0, "tabla")
    # cosas al pie: una tinaja o unas cajas, un banco
    if not pilotes:
        caja_madera(g, x1 + 0.5, z0 + 0.5, l=0.7, giro=1, k="tabla_clara")
        g.caja(x0 + 0.3, x0 + 1.5, 0.42, 0.5, z0 - 0.55, z0 - 0.2, "tabla")
        for xx in (x0 + 0.4, x0 + 1.4):
            g.caja(xx - 0.05, xx + 0.05, 0.0, 0.42, z0 - 0.5, z0 - 0.25, "tabla_osc")
    g.ancla("cable", x0 + 0.2, y0 + H - 0.1, z0 - 0.1)
    g.ancla("cable", x1 - 0.2, y0 + H - 0.1, z0 - 0.1)
    fondo = W + (1.8 if pilotes else (2.2 if porche else 1.2))
    return g.objeto(nombre, (L + (2.0 if pilotes else 1.4), fondo), alto, bisel=0.12)


def muelle(nombre, fin=False, semilla=1):
    """Tramo de embarcadero (3 m en z, 2,2 de ancho): tablas cruzadas sobre dos largueros, pilotes que
    bajan 4 m (hasta el fondo), alguna cuerda. El FIN lleva noray, farol en un poste, escalerilla y un
    neumatico de defensa. La cara de arriba a 0,5 m."""
    g = G(semilla)
    a = g.azar
    L, W, y = 3.0, 2.2, 0.5
    for s in (-1, 1):
        g.caja(s * W / 2 - 0.16, s * W / 2 - 0.02, y - 0.3, y - 0.08, -L / 2, L / 2, "tabla_osc")
    z = -L / 2 + 0.06
    while z < L / 2 - 0.05:
        k = "tabla" if a.random() > 0.2 else a.choice(("tabla_clara", "tabla_gris"))
        g.caja(-W / 2 - a.uniform(0.0, 0.06), W / 2 + a.uniform(0.0, 0.06), y - 0.08, y, z, z + 0.2, k)
        z += 0.23
    g.solido(-W / 2, W / 2, -0.5, y, -L / 2, L / 2)
    for s in (-1, 1):
        for zz in (-L / 2 + 0.15, L / 2 - 0.15):
            g.cil(s * (W / 2 + 0.05), -4.0, zz, 0.13, 0.12, 4.0 + y + 0.15, "tabla_osc", lados=7)
    if fin:
        for s in (-1, 1):
            g.cil(s * 0.85, y, L / 2 - 0.3, 0.12, 0.1, 0.35, "perfil_osc", lados=8, solido=True)
            g.cil(s * 0.85, y + 0.35, L / 2 - 0.3, 0.16, 0.16, 0.06, "perfil_osc", lados=8)
        g.cil(-W / 2 - 0.05, y, 0.0, 0.07, 0.07, 2.6, "tabla_osc", lados=6, solido=True)
        g.caja(-W / 2 - 0.05, -W / 2 + 0.45, 2.5 + y, 2.56 + y, -0.04, 0.04, "tabla_osc")
        g.caja(-W / 2 + 0.25, -W / 2 + 0.45, 2.18 + y, 2.48 + y, -0.1, 0.1, "perfil_osc")
        g.caja(-W / 2 + 0.27, -W / 2 + 0.43, 2.2 + y, 2.42 + y, -0.08, 0.08, "ventana_t")
        g.ancla("luz", -W / 2 + 0.35, y + 2.2, 0.0, 1.0, 0.75, 0.45, 6.0)
        # escalerilla al agua y neumatico
        for s in (-1, 1):
            g.caja(W / 2 + 0.05, W / 2 + 0.1, -1.5, y + 0.6, L / 2 - 0.9 + s * 0.25 - 0.03, L / 2 - 0.9 + s * 0.25 + 0.03, "metal")
        for k in range(6):
            g.caja(W / 2 + 0.05, W / 2 + 0.1, -1.3 + k * 0.32, -1.26 + k * 0.32, L / 2 - 1.15, L / 2 - 0.65, "metal")
        g.tubo((W / 2 + 0.12, y - 0.35, -0.6), (W / 2 + 0.12, y - 0.35, -0.1), 0.25, "goma", lados=10)
    else:
        if a.random() < 0.5:
            g.tubo((W / 2 + 0.12, y - 0.35, -0.3), (W / 2 + 0.12, y - 0.35, 0.2), 0.25, "goma", lados=10)
    return g.objeto(nombre, (W + 0.4, L), y + (2.6 if fin else 0.4), bisel=0.0)


def _casco(g, L, W, alto, k_fuera, k_dentro, k_borda, popa_plana=True):
    """Casco de barca: anillos de seccion en U (de proa a popa) unidos, con la regala encima."""
    anillos = []
    n = 9
    for i in range(n):
        t = i / (n - 1)
        z = -L / 2 + L * t
        # ancho: punta en proa (-Z), ancho maximo hacia la popa
        f = math.sin(min(1.0, t * 1.25) * PI / 2) if popa_plana else math.sin(t * PI)
        w = max(0.04, W / 2 * f)
        h0 = 0.05 + 0.35 * (1 - t) ** 3
        anillos.append((z, [(-w, alto), (-w * 0.92, alto * 0.45), (-w * 0.55, h0 + 0.02), (0.0, h0), (w * 0.55, h0 + 0.02), (w * 0.92, alto * 0.45), (w, alto)]))
    p = g.p
    for i in range(n - 1):
        (za, A), (zb, B) = anillos[i], anillos[i + 1]
        for j in range(len(A) - 1):
            q = [(A[j][0], A[j][1], za), (B[j][0], B[j][1], zb), (B[j + 1][0], B[j + 1][1], zb), (A[j + 1][0], A[j + 1][1], za)]
            b = len(p.v)
            for (x, y, z) in q:
                p.v.append(g._v(x, y, z))
            p.f.append(([b, b + 1, b + 2, b + 3], g.i(k_fuera)))
            # cara de dentro, un pelo hacia el centro y otro color
            b2 = len(p.v)
            for (x, y, z) in q[::-1]:
                p.v.append(g._v(x * 0.94, y + 0.04, z))
            p.f.append(([b2, b2 + 1, b2 + 2, b2 + 3], g.i(k_dentro)))
        g.tubo((A[0][0], alto, za), (B[0][0], alto, zb), 0.05, k_borda, lados=5)
        g.tubo((A[-1][0], alto, za), (B[-1][0], alto, zb), 0.05, k_borda, lados=5)
    # espejo de popa
    zl, U = anillos[-1]
    g.placa([(x, y) for (x, y) in U] + [(0.0, alto)], zl - 0.02, zl + 0.06, k_fuera)


def barca(nombre, semilla, k_casco="postigo_azul"):
    """Barca de remos de la lamina 2: casco de tablas pintado por fuera y en su madera por dentro,
    bancadas, remos cruzados y un cabo."""
    g = G(semilla)
    _casco(g, 3.6, 1.35, 0.55, k_casco, "tabla", "tabla_clara")
    for z in (-0.5, 0.5):
        g.caja(-0.55, 0.55, 0.32, 0.38, z - 0.15, z + 0.15, "tabla_clara")
    for s in (-1, 1):
        g.tubo((s * 0.2, 0.42, -1.2), (s * 0.55, 0.4, 1.3), 0.03, "tabla_clara", lados=4)
        g.caja(s * 0.55 - 0.05, s * 0.55 + 0.05, 0.38, 0.41, 1.2, 1.55, "tabla_clara")
    g.solido(-0.65, 0.65, -0.1, 0.6, -1.8, 1.8)
    return g.objeto(nombre, (1.5, 3.8), 0.6, bisel=0.0)


def lancha(nombre, semilla):
    """Lancha naranja de la lamina 2: casco blanco con franja naranja, consola con parabrisas, motor
    fuera borda, defensas y una nevera."""
    g = G(semilla)
    _casco(g, 5.2, 2.0, 0.85, "marco", "marco_gris", "naranja_tec")
    g.caja(-0.95, 0.95, 0.5, 0.56, -1.0, 2.4, "tabla_clara")
    g.caja(-0.45, 0.45, 0.56, 1.4, -0.2, 0.5, "naranja_tec")
    g.hexa([(-0.45, 1.4, -0.2), (0.45, 1.4, -0.2), (0.45, 1.4, 0.0), (-0.45, 1.4, 0.0),
            (-0.4, 1.8, 0.05), (0.4, 1.8, 0.05), (0.4, 1.8, 0.1), (-0.4, 1.8, 0.1)], "cristal_cabina")
    g.cil(0.0, 1.4, 0.3, 0.15, 0.15, 0.04, "perfil_osc", lados=10)
    g.caja(-0.3, 0.3, 0.56, 1.0, 0.9, 1.4, "lona_azul")
    g.caja(-0.25, 0.25, 0.3, 1.25, 2.55, 2.85, "perfil_osc")
    g.caja(-0.08, 0.08, -0.3, 0.3, 2.62, 2.78, "perfil_osc")
    for s in (-1, 1):
        for z in (-0.8, 0.6):
            g.cil(s * 0.98, 0.35, z, 0.1, 0.1, 0.35, "lona_azul", lados=8)
    g.solido(-1.0, 1.0, -0.1, 1.8, -2.6, 2.8)
    return g.objeto(nombre, (2.2, 5.8), 1.9, bisel=0.0)


# ============================================================ ladera (lamina 3)

def muro_piedra(g, x0, x1, y0, y1, zw, semilla):
    """Cara de piedra gris (z = zw, mira a -Z): fondo oscuro de mortero y sillares rectangulares de tres
    tonos en hiladas a matajunta, cada uno un pelo saliente."""
    a = random.Random(semilla)
    g.caja(x0, x1, y0, y1, zw - 0.01, zw + 0.05, "piedra_g_osc")
    y = y0 + 0.02
    fila = 0
    while y < y1 - 0.05:
        h = min(a.uniform(0.48, 0.66), y1 - y - 0.02)
        x = x0 + 0.02 + (0.0 if fila % 2 == 0 else -a.uniform(0.2, 0.5))
        while x < x1 - 0.05:
            w = a.uniform(0.9, 1.7)
            xa, xb = max(x, x0 + 0.02), min(x + w - 0.035, x1 - 0.02)
            if xb - xa > 0.12:
                k = a.choice(("piedra_g", "piedra_g", "piedra_g", "piedra_g_clara", "piedra_g_osc"))
                g.caja(xa, xb, y, y + h - 0.035, zw - 0.04 - a.uniform(0.0, 0.03), zw, k)
            x += w
        y += h
        fila += 1


def bloque_piedra(g, x0, x1, z0, z1, y0, y1, semilla, caras=(0, 1, 2, 3)):
    """Bloque de piedra con sillares en las caras dadas (0 delante -Z, 1 -X, 2 detras, 3 +X)."""
    g.caja(x0 + 0.04, x1 - 0.04, y0, y1, z0 + 0.04, z1 - 0.04, "piedra_g_osc", solido=True)
    for lado in caras:
        if lado == 0:
            g.push(0, 0, 0, 0)
            muro_piedra(g, x0, x1, y0, y1, z0, semilla)
        elif lado == 2:
            g.push(0, 0, 0, 2)
            muro_piedra(g, -x1, -x0, y0, y1, -z1, semilla + 2)
        elif lado == 1:
            g.push(0, 0, 0, 1)
            muro_piedra(g, z0, z1, y0, y1, x0, semilla + 1)
        else:
            g.push(0, 0, 0, 3)
            muro_piedra(g, -z1, -z0, y0, y1, -x1, semilla + 3)
        g.pop()
    # albardilla de remate
    g.caja(x0 - 0.06, x1 + 0.06, y1, y1 + 0.14, z0 - 0.06, z1 + 0.06, "piedra_g_clara")


def ventana_piedra(g, x, y, zw, w=0.7, h=0.8):
    """Ventana pequeña de piedra: hueco encendido, marco oscuro y dintel de piedra clara."""
    g.caja(x - w / 2 - 0.07, x + w / 2 + 0.07, y - h / 2 - 0.07, y + h / 2 + 0.07, zw - 0.09, zw - 0.02, "perfil_osc")
    g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, zw - 0.1, zw - 0.09, "ventana_t")
    g.caja(x - w / 2 - 0.15, x + w / 2 + 0.15, y + h / 2 + 0.07, y + h / 2 + 0.2, zw - 0.12, zw - 0.02, "piedra_g_clara")
    g.caja(x - w / 2 - 0.12, x + w / 2 + 0.12, y - h / 2 - 0.15, y - h / 2 - 0.07, zw - 0.15, zw - 0.02, "piedra_g_clara")


def invernadero(g, x0, x1, z0, z1, y, alto, alto_atras, semilla):
    """Invernadero de cristal de la lamina 3: perfiles oscuros, cristal claro (transparente) en
    faldon inclinado hacia -Z, las testas tambien de cristal, y plantas en jardineras dentro."""
    a = random.Random(semilla)
    # jardineras y plantas
    for zz in (z0 + 0.6, z1 - 0.6):
        g.caja(x0 + 0.3, x1 - 0.3, y, y + 0.45, zz - 0.3, zz + 0.3, "tabla")
        x = x0 + 0.5
        while x < x1 - 0.5:
            faceta_copa(g, x, y + 0.65, zz, a.uniform(0.25, 0.4), a.randint(0, 9999), "copa", "copa_clara", achat=0.8, sub=0)
            x += a.uniform(0.45, 0.7)
    g.caja(x0 + 0.5, x1 - 0.5, y + 0.8, y + 0.83, (z0 + z1) / 2 - 0.02, (z0 + z1) / 2 + 0.02, "metal")
    # perfiles: montantes delante y detras, cumbrera, y el faldon
    n = max(2, int((x1 - x0) / 1.2))
    for i in range(n + 1):
        x = x0 + (x1 - x0) * i / n
        g.caja(x - 0.05, x + 0.05, y, y + alto, z0 - 0.05, z0 + 0.05, "perfil_osc")
        g.caja(x - 0.05, x + 0.05, y, y + alto_atras, z1 - 0.05, z1 + 0.05, "perfil_osc")
        g.tubo((x, y + alto, z0), (x, y + alto_atras, z1), 0.05, "perfil_osc", lados=4)
    for (yy, zz) in ((y + alto, z0), (y + alto_atras, z1), (y + 0.05, z0), (y + 1.0, z0)):
        g.caja(x0 - 0.05, x1 + 0.05, yy - 0.05, yy + 0.05, zz - 0.06, zz + 0.06, "perfil_osc")
    # cristales
    g.caja(x0, x1, y + 0.05, y + alto, z0 - 0.01, z0 + 0.01, "cristal_inv")
    g.hexa([(x0, y + alto, z0), (x1, y + alto, z0), (x1, y + alto + 0.02, z0), (x0, y + alto + 0.02, z0),
            (x0, y + alto_atras, z1), (x1, y + alto_atras, z1), (x1, y + alto_atras + 0.02, z1), (x0, y + alto_atras + 0.02, z1)], "cristal_inv")
    for xx in (x0, x1):
        g.hexa([(xx - 0.01, y, z0), (xx + 0.01, y, z0), (xx + 0.01, y, z1), (xx - 0.01, y, z1),
                (xx - 0.01, y + alto, z0), (xx + 0.01, y + alto, z0), (xx + 0.01, y + alto_atras, z1), (xx - 0.01, y + alto_atras, z1)], "cristal_inv")
    g.solido(x0, x1, y, y + max(alto, alto_atras), z0, z1)


def casa_piedra(nombre, semilla, niveles=2, ancho=8.0, fondo=6.0, verde=True):
    """Casa de piedra escalonada de la lamina 3: bloques de sillares grises que retroceden al subir
    (cada uno deja una TERRAZA con barandilla de madera delante), INVERNADERO de cristal arriba o en
    la terraza, placas solares, escalera de mano, ventanas pequeñas encendidas, puerta de madera, un
    deposito cilindrico y cajas. El de abajo va hundido en la ladera (el zocalo lo pone el generador)."""
    g = G(semilla)
    a = g.azar
    W, D = ancho, fondo
    y = 0.0
    zf = -D / 2
    alto_n = 2.9
    retro = 2.6
    for nv in range(niveles):
        x0, x1 = -W / 2 + nv * a.uniform(0.0, 0.8), W / 2 - nv * a.uniform(0.0, 0.8)
        z0 = -D / 2 + nv * retro
        z1 = D / 2
        bloque_piedra(g, x0, x1, z0, z1, y, y + alto_n, semilla + nv * 11)
        # ventanas y puerta en la cara delantera
        if nv == 0:
            px = a.uniform(x0 + 1.2, x1 - 1.2)
            g.caja(px - 0.55, px + 0.55, y, y + 2.1, z0 - 0.1, z0 + 0.02, "tabla_osc")
            g.caja(px - 0.47, px + 0.47, y + 0.02, y + 2.0, z0 - 0.12, z0 - 0.1, "tabla")
            g.caja(px + 0.25, px + 0.32, y + 0.95, y + 1.1, z0 - 0.16, z0 - 0.12, "metal")
            g.caja(px - 0.7, px + 0.7, y + 2.1, y + 2.25, z0 - 0.2, z0, "piedra_g_clara")
            g.ancla("puerta", px, y, z0 - 0.5, 0)
            farol_t(g, px + 0.8, y + 2.0, z0 - 0.05)
            g.ancla("luz", px, y + 2.2, z0 - 0.7, 1.0, 0.75, 0.45, 5.0)
            libres = [x for x in (x0 + 0.9, x0 + 2.4, x1 - 2.4, x1 - 0.9) if abs(x - px) > 1.2]
        else:
            libres = [x for x in (x0 + 1.0, (x0 + x1) / 2, x1 - 1.0)]
        for vx in libres[:3]:
            ventana_piedra(g, vx, y + 1.6, z0 - 0.04, 0.7, 0.75)
        # ventanas en los costados
        g.push(0, 0, 0, 1)
        ventana_piedra(g, (z0 + z1) / 2, y + 1.6, x0 - 0.04, 0.6, 0.7)
        g.pop()
        top = y + alto_n + 0.14
        if nv < niveles - 1:
            # terraza delante del siguiente nivel, con barandilla y tarima
            g.caja(x0 + 0.1, x1 - 0.1, top - 0.02, top + 0.06, z0 + 0.1, z0 + retro, "tabla")
            barandilla(g, x0 + 0.1, x1 - 0.1, top, z0 + 0.05)
            barandilla(g, z0 + 0.1, z0 + retro, top, x0 + 0.05, eje="z")
            # escalera de mano al nivel de arriba
            escalera_mano(g, x1 - 0.6, z0 + retro - 0.3, top, top + alto_n, 0.5, 0.0)
            if a.random() < 0.6:
                caja_madera(g, x0 + 0.8, z0 + 0.7, y=top + 0.06, l=0.7, giro=1, k="tabla_clara")
        y += alto_n + 0.14
    # arriba: invernadero o terraza con placas
    zt0 = -D / 2 + (niveles - 1) * retro
    if verde:
        invernadero(g, -W / 2 + 0.6, W / 2 - 0.9, zt0 + 0.3, D / 2 - 0.3, y, 1.8, 2.9, semilla + 77)
        placa_solar(g, W / 2 - 0.5, y, D / 2 - 0.9, 1.0, 1.3, 0.4, lado=0)
        alto = y + 3.0
    else:
        g.caja(-W / 2 + 0.2, W / 2 - 0.2, y - 0.02, y + 0.05, zt0 + 0.2, D / 2 - 0.2, "tabla")
        barandilla(g, -W / 2 + 0.2, W / 2 - 0.2, y, zt0 + 0.15)
        placa_solar(g, -1.2, y, 0.8, 2.2, 1.4, 0.45)
        placa_solar(g, 1.4, y, 0.8, 2.2, 1.4, 0.45)
        alto = y + 1.4
    # deposito cilindrico al costado y una antena
    g.cil(W / 2 + 0.7, 0.0, D / 2 - 1.0, 0.65, 0.65, 2.1, "marco_gris", lados=12, solido=True)
    g.cil(W / 2 + 0.7, 2.1, D / 2 - 1.0, 0.68, 0.3, 0.3, "marco_gris", lados=12)
    for yy in (0.5, 1.5):
        g.cil(W / 2 + 0.7, yy, D / 2 - 1.0, 0.67, 0.67, 0.06, "perfil_osc", lados=12)
    g.cil(-W / 2 + 0.6, y, D / 2 - 0.5, 0.03, 0.02, 2.2, "metal", lados=4)
    g.ancla("cable", -W / 2 + 0.3, 2.6, -D / 2 - 0.1)
    return g.objeto(nombre, (W + 1.8, D + 0.6), alto, bisel=0.0)


def plataforma_celosia(nombre="pt_plataforma", lado=12.0, semilla=1):
    """Plataforma de aterrizaje cuadrada de la lamina 3: losa oscura con borde amarillo y franjas,
    vigas de CELOSIA metalica alrededor y pilotes de celosia que bajan 7 m (sobre el agua o la ladera),
    una escalera de bajada y luces en las esquinas. La cara de arriba a 0,6 m."""
    g = G(semilla)
    a = g.azar
    S = lado / 2
    y = 0.6
    g.caja(-S, S, y - 0.2, y, -S, S, "asfalto", solido=True)
    # borde amarillo y franjas, una H blanca
    for (x0, x1, z0, z1) in ((-S + 0.3, S - 0.3, -S + 0.3, -S + 0.5), (-S + 0.3, S - 0.3, S - 0.5, S - 0.3),
                             (-S + 0.3, -S + 0.5, -S + 0.3, S - 0.3), (S - 0.5, S - 0.3, -S + 0.3, S - 0.3)):
        g.caja(x0, x1, y, y + 0.012, z0, z1, "pintura")
    g.caja(-1.6, -1.2, y, y + 0.013, -2.2, 2.2, "pintura_blanca")
    g.caja(1.2, 1.6, y, y + 0.013, -2.2, 2.2, "pintura_blanca")
    g.caja(-1.2, 1.2, y, y + 0.013, -0.2, 0.2, "pintura_blanca")
    # vigas de celosia en los cuatro lados
    for lado_ in range(4):
        g.push(0, 0, 0, lado_)
        z = -S - 0.15
        g.caja(-S, S, y - 0.2, y - 0.1, z - 0.1, z + 0.1, "perfil_osc")
        g.caja(-S, S, y - 1.3, y - 1.2, z - 0.1, z + 0.1, "perfil_osc")
        n = int(lado / 1.0)
        for i in range(n):
            xa = -S + i * lado / n
            xb = xa + lado / n
            g.tubo((xa, y - 1.25, z), (xb, y - 0.15, z), 0.035, "perfil_osc", lados=4)
            g.tubo((xa, y - 1.25, z), (xa, y - 0.15, z), 0.035, "perfil_osc", lados=4)
        g.pop()
    # pilotes de celosia (cuatro, de 0,6 de lado) que bajan 7 m
    for (sx, sz) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        cx, cz = sx * (S - 0.5), sz * (S - 0.5)
        for (dx, dz) in ((-0.3, -0.3), (0.3, -0.3), (0.3, 0.3), (-0.3, 0.3)):
            g.caja(cx + dx - 0.05, cx + dx + 0.05, -7.0, y - 1.3, cz + dz - 0.05, cz + dz + 0.05, "perfil_osc")
        for k in range(7):
            y0 = -7.0 + k * 1.0
            g.tubo((cx - 0.3, y0, cz - 0.3), (cx + 0.3, y0 + 1.0, cz - 0.3), 0.025, "perfil_osc", lados=4)
            g.tubo((cx - 0.3, y0 + 1.0, cz + 0.3), (cx + 0.3, y0, cz + 0.3), 0.025, "perfil_osc", lados=4)
            g.tubo((cx - 0.3, y0, cz - 0.3), (cx - 0.3, y0 + 1.0, cz + 0.3), 0.025, "perfil_osc", lados=4)
            g.tubo((cx + 0.3, y0 + 1.0, cz - 0.3), (cx + 0.3, y0, cz + 0.3), 0.025, "perfil_osc", lados=4)
        g.cil(sx * (S - 0.2), y, sz * (S - 0.2), 0.1, 0.08, 0.12, "luz_verde_t", lados=6)
        g.ancla("baliza", sx * (S - 0.2), y + 0.2, sz * (S - 0.2))
    # escalera de bajada en un costado
    g.push(S + 0.6, 0, 0, 3)
    for i in range(6):
        yy = y - 0.1 - i * 0.22
        g.caja(-0.5, 0.5, yy - 0.04, yy, -0.3 - i * 0.28, -0.02 - i * 0.28, "perfil_osc")
    g.pop()
    return g.objeto(nombre, (lado + 1.6, lado + 0.4), y + 0.3, bisel=0.0)


# ============================================================ naturaleza

def pino(nombre, semilla, alto, capas, ancho=1.0):
    """Pino low-poly de la lamina 1: tronco pardo y conos facetados apilados (de 7 lados, cada uno un
    pelo girado), oscuros y con el de arriba mas claro."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, -0.3, 0.0, 0.28 * ancho, 0.16 * ancho, alto * 0.35, "tronco_t", lados=6, solido=True)
    y = alto * 0.18
    paso = (alto - y) / (capas + 0.6)
    for k in range(capas):
        r = (1.0 - k / (capas + 0.5)) * alto * 0.24 * ancho * a.uniform(0.92, 1.08)
        h = paso * 1.9
        g.push(a.uniform(-0.06, 0.06), 0, a.uniform(-0.06, 0.06), a.randint(0, 3))
        g.cil(0.0, y, 0.0, r, r * 0.08, h, "pino_t" if k < capas - 1 else "pino_t_claro", lados=7)
        # faldon: un anillo mas bajo y ancho que da el borde dentado
        g.cil(0.0, y - 0.05, 0.0, r * 1.02, r * 0.75, h * 0.28, "pino_t_claro" if k % 2 else "pino_t", lados=7)
        g.pop()
        y += paso
    return g.objeto(nombre, (alto * 0.5 * ancho, alto * 0.5 * ancho), alto, bisel=0.0)


def abedul(nombre, semilla, alto):
    """Abedul de la lamina 1: tronco blanco con manchas negras, dos o tres ramas y la copa en bolas
    facetadas de verde claro."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, -0.2, 0.0, 0.16, 0.1, alto * 0.75, "abedul", lados=7, solido=True)
    for k in range(9):
        y = a.uniform(0.4, alto * 0.7)
        t = a.uniform(0, 2 * PI)
        g.push(0, 0, 0, 0)
        g.caja(math.cos(t) * 0.13 - 0.06, math.cos(t) * 0.13 + 0.06, y, y + a.uniform(0.04, 0.09), math.sin(t) * 0.13 - 0.04, math.sin(t) * 0.13 + 0.04, "abedul_mancha")
        g.pop()
    copas = []
    for k in range(a.randint(4, 6)):
        t = a.uniform(0, 2 * PI)
        d = a.uniform(0.4, 1.2)
        y = alto * a.uniform(0.6, 0.9)
        r = a.uniform(1.1, 1.6)
        copas.append((math.cos(t) * d, y, math.sin(t) * d, r))
    for (x, y, z, r) in copas:
        g.tubo((0.0, y - 1.2, 0.0), (x * 0.8, y - 0.2, z * 0.8), 0.05, "abedul", lados=4)
        faceta_copa(g, x, y, z, r, a.randint(0, 9999), "copa", "copa_clara", achat=0.85, sub=0)
    faceta_copa(g, 0.0, alto * 0.95, 0.0, 1.2, a.randint(0, 9999), "copa", "copa_clara", achat=0.9, sub=0)
    return g.objeto(nombre, (2.6, 2.6), alto + 0.8, bisel=0.0)


def frondoso(nombre, semilla, alto):
    """Arbol de copa redonda facetada (laminas 1 y 3): tronco con dos ramas y tres bolas grandes."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, -0.2, 0.0, 0.3, 0.18, alto * 0.55, "tronco_t", lados=7, solido=True)
    for s in (-1, 1):
        g.tubo((0.0, alto * 0.45, 0.0), (s * 0.8, alto * 0.7, a.uniform(-0.3, 0.3)), 0.12, "tronco_t", lados=5)
    for k in range(3):
        t = 2 * PI * k / 3 + a.uniform(-0.3, 0.3)
        faceta_copa(g, math.cos(t) * 0.8, alto * a.uniform(0.7, 0.82), math.sin(t) * 0.8, alto * a.uniform(0.2, 0.26),
                    a.randint(0, 9999), "copa_osc", "copa", achat=0.85, sub=1)
    faceta_copa(g, 0.0, alto * 0.88, 0.0, alto * 0.24, a.randint(0, 9999), "copa", "copa_clara", achat=0.9, sub=1)
    return g.objeto(nombre, (alto * 0.6, alto * 0.6), alto * 1.12, bisel=0.0)


def roca(nombre, semilla, sx, sy, sz):
    """Roca gris facetada con musgo encima (lamina 1)."""
    g = G(semilla)
    peñasco(g, 0.0, 0.0, 0.0, sx / 2, sy, sz / 2, semilla, k_lado="roca_t", k_techo="musgo", k_bajo="roca_t_osc",
            sub=1, techo_desde=0.6)
    g.solido(-sx * 0.4, sx * 0.4, 0.0, sy * 0.9, -sz * 0.4, sz * 0.4)
    return g.objeto(nombre, (sx, sz), sy, bisel=0.0)


# ============================================================ atrezzo

def lena():
    """Leñera: troncos apilados bajo un tejadillo de tablas, tocon con el hacha clavada."""
    g = G(961)
    a = g.azar
    for s in (-1, 1):
        g.caja(s * 1.2 - 0.06, s * 1.2 + 0.06, 0.0, 1.7, 0.35, 0.47, "tabla_osc")
        g.caja(s * 1.2 - 0.06, s * 1.2 + 0.06, 0.0, 1.4, -0.47, -0.35, "tabla_osc")
    g.hexa([(-1.4, 1.35, -0.7), (1.4, 1.35, -0.7), (1.4, 1.75, 0.6), (-1.4, 1.75, 0.6),
            (-1.4, 1.45, -0.7), (1.4, 1.45, -0.7), (1.4, 1.85, 0.6), (-1.4, 1.85, 0.6)], "tabla_gris")
    for fila in range(5):
        y = 0.13 + fila * 0.24
        x = -1.05 + (0.12 if fila % 2 else 0.0)
        while x < 1.05:
            g.tubo((x, y, -0.4), (x, y, 0.4), a.uniform(0.1, 0.13), "tronco_t", lados=6)
            g.cil(x, y - 0.11, -0.41, 0.09, 0.09, 0.0, "tabla_clara", lados=6)
            x += 0.25
    g.solido(-1.25, 1.25, 0.0, 1.8, -0.5, 0.5)
    g.cil(1.8, 0.0, -0.4, 0.3, 0.28, 0.5, "tronco_t", lados=8, solido=True)
    g.tubo((1.8, 0.5, -0.4), (1.95, 1.05, -0.55), 0.03, "tabla_clara", lados=4)
    g.caja(1.72, 1.86, 0.48, 0.62, -0.42, -0.36, "metal")
    return g.objeto("pt_lena", (3.8, 1.4), 1.9, bisel=0.0)


def banco():
    g = G(962)
    g.caja(-0.9, 0.9, 0.42, 0.5, -0.2, 0.2, "tabla")
    g.caja(-0.9, 0.9, 0.55, 0.85, 0.16, 0.22, "tabla")
    for x in (-0.75, 0.75):
        g.caja(x - 0.05, x + 0.05, 0.0, 0.85, -0.18, 0.2, "tabla_osc")
    g.solido(-0.9, 0.9, 0.0, 0.85, -0.22, 0.22)
    return g.objeto("pt_banco", (1.9, 0.6), 0.9, bisel=0.0)


def huerto():
    """Bancales de madera con hileras de hortalizas facetadas, una cerca baja y una regadera."""
    g = G(963)
    a = g.azar
    for zz in (-1.3, 0.0, 1.3):
        g.caja(-2.4, 2.4, 0.0, 0.35, zz - 0.45, zz + 0.45, "tabla")
        g.caja(-2.32, 2.32, 0.35, 0.38, zz - 0.38, zz + 0.38, "tierra")
        x = -2.1
        kk = a.choice(("copa", "copa_clara", "copa_osc"))
        while x < 2.15:
            faceta_copa(g, x, 0.52, zz, a.uniform(0.17, 0.26), a.randint(0, 9999), kk, "copa_clara", achat=0.8, sub=0)
            x += a.uniform(0.38, 0.5)
    for (x0, x1, z0, z1) in ((-2.8, 2.8, -2.0, -1.95), (-2.8, 2.8, 1.95, 2.0), (-2.8, -2.75, -2.0, 2.0)):
        g.caja(x0, x1, 0.45, 0.5, z0, z1, "tabla_clara")
        g.caja(x0, x1, 0.2, 0.25, z0, z1, "tabla_clara")
    for x in (-2.8, -1.4, 0.0, 1.4, 2.8):
        for z in (-1.98, 1.98):
            g.caja(x - 0.04, x + 0.04, 0.0, 0.6, z - 0.04, z + 0.04, "tabla_osc")
    g.cil(2.9, 0.0, 0.0, 0.18, 0.15, 0.32, "postigo_verde", lados=8)
    g.solido(-2.4, 2.4, 0.0, 0.4, -1.75, 1.75)
    return g.objeto("pt_huerto", (5.8, 4.2), 0.8, bisel=0.0)


def farola():
    """Farola de poste de madera con brazo y farol (ancla luz)."""
    g = G(964)
    g.caja(-0.18, 0.18, 0.0, 0.25, -0.18, 0.18, "zocalo_t")
    g.cil(0.0, 0.25, 0.0, 0.09, 0.07, 3.6, "tabla_osc", lados=6, solido=True)
    g.caja(-0.04, 0.04, 3.55, 3.62, -0.7, 0.05, "tabla_osc")
    g.caja(-0.18, 0.18, 3.1, 3.5, -0.88, -0.52, "perfil_osc")
    g.caja(-0.15, 0.15, 3.15, 3.45, -0.85, -0.55, "ventana_t")
    g.hexa([(-0.24, 3.5, -0.94), (0.24, 3.5, -0.94), (0.24, 3.5, -0.46), (-0.24, 3.5, -0.46),
            (-0.05, 3.7, -0.75), (0.05, 3.7, -0.75), (0.05, 3.7, -0.65), (-0.05, 3.7, -0.65)], "perfil_osc")
    g.ancla("luz", 0.0, 3.0, -0.7, 1.0, 0.78, 0.5, 9.0)
    return g.objeto("pt_farola", (0.5, 1.2), 3.75, bisel=0.0)


def baliza():
    """Baliza baja de camino: bolardo oscuro con un anillo encendido verde o azul (ancla luz)."""
    g = G(965)
    g.cil(0.0, 0.0, 0.0, 0.14, 0.12, 0.55, "perfil_osc", lados=8, solido=True)
    g.cil(0.0, 0.42, 0.0, 0.13, 0.13, 0.08, "luz_verde_t", lados=8)
    g.cil(0.0, 0.55, 0.0, 0.16, 0.05, 0.08, "perfil_osc", lados=8)
    return g.objeto("pt_baliza", (0.35, 0.35), 0.65, bisel=0.0)


def paneles():
    """Campo de placas solares en el suelo: tres mesas inclinadas sobre patas y una caja electrica."""
    g = G(966)
    for x in (-2.3, 0.0, 2.3):
        placa_solar(g, x, 0.4, 0.0, 2.1, 1.8, 0.45)
    g.caja(3.7, 4.1, 0.0, 0.9, -0.2, 0.2, "marco_gris")
    g.caja(3.75, 4.05, 0.5, 0.75, -0.21, -0.2, "luz_verde_t")
    g.solido(-3.4, 3.4, 0.0, 1.5, -0.9, 0.9)
    return g.objeto("pt_paneles", (8.4, 2.0), 1.7, bisel=0.0)


def deposito():
    """Deposito de agua de madera en alto: cuba de duelas con cinchos sobre cuatro patas y su escalera."""
    g = G(967)
    for (x, z) in ((-0.9, -0.9), (0.9, -0.9), (0.9, 0.9), (-0.9, 0.9)):
        g.caja(x - 0.1, x + 0.1, 0.0, 3.0, z - 0.1, z + 0.1, "tabla_osc", solido=True)
    for y in (1.0, 2.0):
        for lado in range(4):
            g.push(0, 0, 0, lado)
            g.tubo((-0.9, y, -0.9), (0.9, y + 0.8, -0.9), 0.04, "tabla_osc", lados=4)
            g.pop()
    g.caja(-1.2, 1.2, 3.0, 3.15, -1.2, 1.2, "tabla")
    g.cil(0.0, 3.15, 0.0, 1.15, 1.15, 2.2, "tabla", lados=14)
    for k in range(14):
        t = 2 * PI * k / 14
        g.caja(math.cos(t) * 1.15 - 0.03, math.cos(t) * 1.15 + 0.03, 3.15, 5.35, math.sin(t) * 1.15 - 0.03, math.sin(t) * 1.15 + 0.03, "tabla_osc")
    for y in (3.5, 4.5, 5.2):
        g.cil(0.0, y, 0.0, 1.18, 1.18, 0.08, "perfil_osc", lados=14)
    g.cil(0.0, 5.35, 0.0, 1.25, 0.2, 0.6, "cubierta", lados=14)
    escalera_mano(g, 0.0, -1.3, 0.0, 3.2, 0.45, 0.0)
    return g.objeto("pt_deposito", (2.6, 2.8), 6.0, bisel=0.0)


def generador():
    g = G(968)
    g.caja(-0.95, 0.95, 0.0, 0.15, -0.6, 0.6, "perfil_osc")
    g.caja(-0.9, 0.9, 0.15, 1.2, -0.55, 0.55, "postigo_verde", solido=True)
    for k in range(6):
        x = -0.75 + k * 0.3
        g.caja(x - 0.08, x + 0.08, 0.35, 0.95, -0.57, -0.55, "perfil_osc")
    g.caja(0.5, 0.8, 0.8, 1.0, -0.58, -0.56, "luz_verde_t")
    g.cil(0.6, 1.2, 0.3, 0.07, 0.07, 0.5, "metal", lados=6)
    g.ancla("humo", 0.6, 1.75, 0.3)
    return g.objeto("pt_generador", (2.0, 1.3), 1.8, bisel=0.0)


def contenedor(nombre, semilla, k):
    """Contenedor de carga corrugado con puertas y cierres."""
    g = G(semilla)
    L, W, H = 6.0, 2.4, 2.5
    g.caja(-L / 2, L / 2, 0.0, H, -W / 2, W / 2, k, solido=True)
    for i in range(24):
        x = -L / 2 + 0.15 + i * (L - 0.3) / 23
        for zz in (-W / 2 - 0.04, W / 2):
            g.caja(x - 0.05, x + 0.05, 0.1, H - 0.1, zz, zz + 0.04, k)
    g.caja(-L / 2 - 0.05, L / 2 + 0.05, H - 0.1, H, -W / 2 - 0.05, W / 2 + 0.05, "perfil_osc")
    g.caja(-L / 2 - 0.05, L / 2 + 0.05, 0.0, 0.1, -W / 2 - 0.05, W / 2 + 0.05, "perfil_osc")
    for s in (-1, 1):
        g.caja(L / 2, L / 2 + 0.04, 0.1, H - 0.1, s * 0.03, s * W / 2, k)
        for zz in (0.3, 0.8):
            g.caja(L / 2 + 0.04, L / 2 + 0.07, 0.2, H - 0.2, s * zz - 0.03, s * zz + 0.03, "metal")
    return g.objeto(nombre, (L + 0.2, W + 0.2), H, bisel=0.0)


def grua():
    """Grua de carga: torre de celosia, pluma con contrapeso y gancho, cabina naranja."""
    g = G(969)
    H = 9.0
    for (x, z) in ((-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)):
        g.caja(x - 0.06, x + 0.06, 0.0, H, z - 0.06, z + 0.06, "naranja_tec")
    for k in range(9):
        y = k * 1.0
        for lado in range(4):
            g.push(0, 0, 0, lado)
            g.tubo((-0.5, y, -0.5), (0.5, y + 1.0, -0.5), 0.035, "naranja_tec", lados=4)
            g.pop()
    g.caja(-1.0, 1.0, 0.0, 0.3, -1.0, 1.0, "zocalo_t", solido=True)
    g.solido(-0.55, 0.55, 0.0, H, -0.55, 0.55)
    g.caja(-0.4, 0.6, H, H + 1.0, -0.6, 0.6, "naranja_tec")
    g.caja(-0.38, 0.58, H + 0.4, H + 0.85, -0.61, -0.6, "cristal_cabina")
    g.caja(-3.0, 9.0, H + 1.0, H + 1.5, -0.3, 0.3, "naranja_tec")
    for i in range(12):
        x = -3.0 + i * 1.0
        g.tubo((x, H + 1.0, 0.0), (x + 1.0, H + 1.5, 0.0), 0.03, "perfil_osc", lados=4)
    g.caja(-3.2, -1.8, H + 0.3, H + 1.0, -0.5, 0.5, "zocalo_t")
    g.tubo((8.5, H + 1.0, 0.0), (8.5, H - 3.5, 0.0), 0.015, "perfil_osc", lados=3)
    g.caja(8.3, 8.7, H - 3.8, H - 3.5, -0.15, 0.15, "pintura")
    g.cil(0.1, H + 1.5, 0.0, 0.08, 0.08, 0.15, "luz_roja", lados=6)
    return g.objeto("pt_grua", (2.4, 2.4), H + 1.8, bisel=0.0)


def parabolica():
    """Parabolica grande de investigacion sobre un pedestal de hormigon."""
    g = G(970)
    g.caja(-1.2, 1.2, 0.0, 0.6, -1.2, 1.2, "zocalo_t", solido=True)
    g.cil(0.0, 0.6, 0.0, 0.45, 0.35, 2.4, "marco_gris", lados=10, solido=True)
    g.caja(-0.6, 0.6, 2.8, 3.4, -0.5, 0.5, "marco_gris")
    plato(g, (0.0, 4.6, -0.6), (0.0, 0.6, -0.8), 2.4, 0.6, "marco", lados=20, anillos=5)
    g.tubo((0.0, 3.6, -0.5), (0.0, 5.0, -2.1), 0.05, "perfil_osc", lados=5)
    g.cil(0.0, 4.95, -2.15, 0.1, 0.1, 0.25, "perfil_osc", lados=6)
    g.cil(0.0, 5.2, -2.15, 0.06, 0.06, 0.08, "luz_roja", lados=6)
    return g.objeto("pt_parabolica", (5.0, 5.0), 7.2, bisel=0.0)


def torre_radio():
    """Torre de radio de celosia de 14 m con tirantes, antenas y luces rojas."""
    g = G(971)
    H = 14.0
    for k in range(14):
        y = k * 1.0
        r0 = 0.6 - 0.025 * k
        r1 = 0.6 - 0.025 * (k + 1)
        for lado in range(3):
            t0 = 2 * PI * lado / 3
            t1 = 2 * PI * (lado + 1) / 3
            g.tubo((math.cos(t0) * r0, y, math.sin(t0) * r0), (math.cos(t0) * r1, y + 1.0, math.sin(t0) * r1), 0.05, "marco", lados=4)
            g.tubo((math.cos(t0) * r0, y, math.sin(t0) * r0), (math.cos(t1) * r1, y + 1.0, math.sin(t1) * r1), 0.025, "pintura" if k % 2 else "marco", lados=3)
    g.caja(-0.8, 0.8, 0.0, 0.3, -0.8, 0.8, "zocalo_t", solido=True)
    g.solido(-0.6, 0.6, 0.0, H, -0.6, 0.6)
    g.cil(0.0, H, 0.0, 0.04, 0.03, 2.5, "metal", lados=4)
    for y in (H * 0.5, H, H + 2.4):
        g.cil(0.0, y, 0.0, 0.1, 0.1, 0.15, "luz_roja", lados=6)
    plato(g, (0.35, 9.0, -0.2), (0.6, 0.1, -0.6), 0.5, 0.15, "marco", lados=12, anillos=3)
    return g.objeto("pt_torre_radio", (1.6, 1.6), H + 2.6, bisel=0.0)


def molino():
    """Aerogenerador pequeño: mastil blanco, gondola y tres palas."""
    g = G(972)
    g.caja(-0.5, 0.5, 0.0, 0.3, -0.5, 0.5, "zocalo_t", solido=True)
    g.cil(0.0, 0.3, 0.0, 0.18, 0.1, 7.2, "marco", lados=8, solido=True)
    g.caja(-0.2, 0.2, 7.3, 7.7, -0.3, 0.6, "marco")
    g.cil(0.0, 7.5, -0.35, 0.14, 0.14, 0.01, "marco_gris", lados=8)
    for k in range(3):
        t = 2 * PI * k / 3 + 0.3
        g.tubo((0.0, 7.5, -0.4), (math.cos(t) * 2.4, 7.5 + math.sin(t) * 2.4, -0.45), 0.09, "marco", lados=4, r1=0.03)
    return g.objeto("pt_molino", (1.2, 1.2), 10.0, bisel=0.0)


def tanques():
    """Tres tanques horizontales de combustible sobre cunas, con escalerilla y tuberia."""
    g = G(973)
    for k, z in enumerate((-2.2, 0.0, 2.2)):
        for x in (-1.8, 1.8):
            g.caja(x - 0.2, x + 0.2, 0.0, 0.7, z - 0.8, z + 0.8, "zocalo_t")
        g.tubo((-2.8, 1.5, z), (2.8, 1.5, z), 0.9, "marco" if k != 1 else "marco_gris", lados=12)
        for x in (-2.85, 2.85):
            g.esfera(x, 1.5, z, 0.9, "marco" if k != 1 else "marco_gris", lados=12, anillos=4, achat=0.35)
        for x in (-1.0, 1.0):
            g.tubo((x, 1.5, z - 0.92), (x, 1.5, z + 0.92), 0.03, "perfil_osc", lados=4)
        g.caja(-0.6, 0.6, 1.2, 1.5, z - 0.92, z - 0.9, "pintura")
    g.tubo((-2.8, 0.4, -3.2), (-2.8, 0.4, 3.2), 0.1, "postigo_verde", lados=6)
    g.solido(-3.6, 3.6, 0.0, 2.4, -3.1, 3.1)
    return g.objeto("pt_tanques", (7.4, 6.6), 2.5, bisel=0.0)


def mastil():
    """Mastil con bandera de la colonia y una placa solar."""
    g = G(974)
    g.caja(-0.4, 0.4, 0.0, 0.3, -0.4, 0.4, "zocalo_t", solido=True)
    g.cil(0.0, 0.3, 0.0, 0.08, 0.05, 8.0, "marco", lados=8, solido=True)
    g.cil(0.0, 8.3, 0.0, 0.1, 0.1, 0.1, "pintura", lados=6)
    g.caja(0.06, 2.2, 6.6, 7.9, -0.02, 0.02, "postigo_verde")
    g.caja(0.06, 2.2, 7.1, 7.4, -0.03, 0.03, "marco")
    return g.objeto("pt_mastil", (1.0, 1.0), 8.4, bisel=0.0)


def carro(nombre, carga):
    """Carro de carga flotante (el que pasea la vida entre el muelle y el almacen): plataforma de
    tablas con barandilla, faldon de luz verde debajo y la carga atada."""
    g = G(981 if carga else 982)
    g.caja(-0.9, 0.9, 0.35, 0.5, -1.5, 1.5, "marco")
    g.caja(-0.95, 0.95, 0.5, 0.56, -1.55, 1.55, "tabla")
    g.caja(-0.6, 0.6, 0.3, 0.35, -1.2, 1.2, "luz_verde_t")
    for s in (-1, 1):
        g.caja(s * 0.9 - 0.04, s * 0.9 + 0.04, 0.56, 0.95, -1.5, 1.5, "tabla_osc")
    g.caja(-0.7, 0.7, 0.56, 1.1, -1.55, -1.35, "marco_gris")
    g.caja(-0.4, 0.4, 0.8, 1.0, -1.56, -1.55, "ventana_t")
    if carga:
        caja_madera(g, 0.0, -0.4, y=0.56, l=1.0, giro=0, k="tabla_clara")
        caja_madera(g, -0.15, 0.75, y=0.56, l=0.8, giro=1, k="tabla_clara")
        barril(g, 0.4, 0.8, y=0.56, h=0.8, r=0.3, k="postigo_azul")
    return g.objeto(nombre, (1.9, 3.4), 1.8, bisel=0.0)


def vehiculo_rover():
    g = G(983)
    rover(g, 0.0, 0.0, 0)
    return g.objeto("pt_rover", (2.6, 3.4), 3.2, bisel=0.0)


def adapta(fn, nuevo):
    """Una pieza del kit del desierto (que se exporta con su nombre pb_) con nombre pt_."""
    ob = fn()
    viejo = ob.name
    ob.name = nuevo
    ob.data.name = nuevo
    for t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
        if viejo in t:
            t[nuevo] = t.pop(viejo)
    return ob


# ============================================================ cantina y tienda (se visitan por dentro)
# Cabañas grandes huecas: muros de tablas con grueso, el marco blanco en las testas, huecos abiertos de
# verdad en la fachada (-Z). Anclas para server/interiores.js y LocalPueblo.gd: sala, abertura, puerta,
# vdentro, puestero, luz.

def tablas_huecos(g, x0, x1, y0, y1, zw, huecos, semilla, paso=0.26):
    """Tablas horizontales en la fachada z = zw (mira a -Z) sin tapar los huecos [(xa, xb, ya, yb)]."""
    a = random.Random(semilla)
    y = y0
    while y < y1 - 0.02:
        yt = min(y + paso - 0.03, y1)
        cortes = [x0]
        for (xa, xb, ya, yb) in sorted(huecos):
            if ya < yt and yb > y:
                cortes += [xa - 0.02, xb + 0.02]
        cortes.append(x1)
        for j in range(0, len(cortes) - 1, 2):
            xa, xb = cortes[j], cortes[j + 1]
            if xb - xa > 0.05:
                kk = "tabla" if a.random() > 0.18 else "tabla_clara"
                g.caja(xa, xb, y, yt, zw - 0.04 - a.uniform(0.0, 0.012), zw, kk)
        y += paso


def cascara_cabana(g, L, W, Hw, e, huecos, semilla, solar=True):
    """El casco hueco de un local: muros de tablas (fachada con huecos), testas con el marco blanco,
    techo plano con alero, falso techo, zocalo. Deja las anclas sala y abertura. Devuelve (X0, X1, Z0,
    Z1, H) de la sala."""
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    muro_huecos(g, x0, x1, z0, z0 + e, 0.0, Hw, huecos, "tabla_osc")
    g.caja(x0, x1, 0.0, Hw, z1 - e, z1, "tabla_osc", solido=True)
    g.caja(x0, x0 + e, 0.0, Hw, z0, z1, "tabla_osc", solido=True)
    g.caja(x1 - e, x1, 0.0, Hw, z0, z1, "tabla_osc", solido=True)
    tablas_huecos(g, x0 + 0.3, x1 - 0.3, 0.1, Hw, z0, huecos, semilla)
    g.push(0, 0, 0, 2)
    tablas_pared(g, -x1 + 0.3, -x0 - 0.3, 0.1, Hw, -W / 2, azar=random.Random(semilla + 2))
    g.pop()
    for lado in (1, 3):
        g.push(0, 0, 0, lado)
        tablas_pared(g, -W / 2 + 0.25, W / 2 - 0.25, 0.1, Hw, -L / 2, paso=0.24, azar=random.Random(semilla + lado))
        g.pop()
    rr = 0.9
    ext = rect_redondo(0.0, Hw / 2, W + 0.5, Hw + 0.6, rr, n=4)
    inn = rect_redondo(0.0, Hw / 2, W - 0.1, Hw - 0.1, rr - 0.35, n=4)
    for (xa, xb) in ((x0 - 0.15, x0 + 0.5), (x1 - 0.5, x1 + 0.15)):
        anillo_perfil(g, ext, inn, xa, xb, "marco")
    # techo plano, alero delantero, canalon
    g.caja(x0 + 0.35, x1 - 0.35, Hw, Hw + 0.3, z0 - 0.1, z1 + 0.05, "cubierta", solido=True)
    g.caja(x0 + 0.35, x1 - 0.35, Hw + 0.3, Hw + 0.36, z0 - 0.14, z0, "marco_gris")
    g.caja(x0 + 0.5, x1 - 0.5, Hw - 0.05, Hw + 0.05, z1 + 0.05, z1 + 0.22, "metal")
    # falso techo de la sala
    X0, X1, Z0, Z1 = x0 + e, x1 - e, z0 + e, z1 - e
    H = Hw - 0.05
    g.caja(X0, X1, H - 0.05, H, Z0, Z1, "tabla_clara")
    g.caja(x0 - 0.05, x1 + 0.05, 0.0, 0.3, z0 - 0.08, z0 + 0.05, "zocalo_t")
    if solar:
        placa_solar(g, -L / 4, Hw + 0.3, 0.5, L / 2 - 1.0, 1.8, 0.42)
        placa_solar(g, L / 4, Hw + 0.3, 0.5, L / 2 - 1.0, 1.8, 0.42)
    g.ancla("sala", X0, 0.0, Z0)
    g.ancla("sala", X1, H - 0.05, Z1)
    for (xa, xb, ya, yb) in huecos:
        g.ancla("abertura", xa, ya, Z0, xb, yb)
    return X0, X1, Z0, Z1, H


def ventana_local(g, x, y0, y1, zw, w, e):
    """Ventana encendida de la fachada de un local (con su ancla vdentro para el interior)."""
    cy, h = (y0 + y1) / 2, y1 - y0
    ventana_t(g, x, cy, zw, w, h, cruz=True)
    g.ancla("vdentro", x, y0, zw + e, w, y1)
    g.ancla("luz", x, cy, zw - 0.9, 1.0, 0.72, 0.42, 6.0)


CANT = dict(L=14.0, W=9.0, Hw=3.6, e=0.3)
TIEN = dict(L=9.0, W=7.0, Hw=3.3, e=0.3)


def cantina():
    """«La cantina» del pueblo: cabaña grande con la puerta doble abierta, porche de tablas con
    pergola y guirnalda, cartel con una jarra encendida, ventanas con cruceta, barriles, bancos y una
    pizarra con el menu."""
    g = G(801)
    a = g.azar
    c = CANT
    L, W, Hw, e = c["L"], c["W"], c["Hw"], c["e"]
    huecos = [(-1.2, 1.2, 0.0, 2.6)]
    cascara_cabana(g, L, W, Hw, e, huecos, 801)
    zw = -W / 2
    # puerta: marco blanco y umbral
    g.caja(-1.45, 1.45, 2.6, 2.9, zw - 0.12, zw + 0.02, "marco")
    for s in (-1, 1):
        g.caja(min(s * 1.2, s * 1.45), max(s * 1.2, s * 1.45), 0.0, 2.9, zw - 0.12, zw + 0.02, "marco")
    g.caja(-1.3, 1.3, 0.0, 0.08, zw - 0.6, zw + e, "tabla_gris")
    g.ancla("puerta", 0.0, 0.0, zw - 0.6, 0)
    # porche: tarima y pergola de vigas
    g.caja(-5.5, 5.5, 0.0, 0.12, zw - 3.0, zw, "tabla")
    for k in range(int(11.0 / 0.22)):
        xx = -5.5 + 0.11 + k * 0.22
        g.caja(xx - 0.008, xx + 0.008, 0.115, 0.125, zw - 3.0, zw, "tabla_osc")
    for xx in (-5.3, -1.8, 1.8, 5.3):
        g.caja(xx - 0.1, xx + 0.1, 0.12, 3.1, zw - 2.9, zw - 2.7, "tabla_osc", solido=True)
    g.caja(-5.6, 5.6, 3.0, 3.22, zw - 2.92, zw - 2.68, "tabla_osc")
    for k in range(12):
        xx = -5.4 + k * 0.98
        g.caja(xx - 0.06, xx + 0.06, 3.22, 3.36, zw - 3.1, zw + 0.1, "tabla")
    # guirnalda de bombillas bajo la pergola
    for k in range(18):
        t = k / 17
        xx = -5.3 + 10.6 * t
        yy = 2.9 - math.sin(t * PI) * 0.35
        g.esfera(xx, yy, zw - 2.75, 0.07, "ventana_t", lados=5, anillos=3)
    g.ancla("luz", 0.0, 2.6, zw - 1.6, 1.0, 0.72, 0.4, 10.0)
    # cartel con una jarra, sobre la puerta
    g.push(0.0, 0.0, zw - 0.05, 0)
    g.caja(-1.8, 1.8, 3.65, 4.6, -0.15, 0.05, "tabla_osc")
    g.caja(-1.7, 1.7, 3.72, 4.53, -0.17, -0.15, "marco")
    g.caja(-0.3, 0.2, 3.85, 4.4, -0.19, -0.17, "ventana_t")
    g.caja(-0.25, 0.15, 4.3, 4.45, -0.2, -0.19, "marco")
    g.caja(0.2, 0.42, 3.95, 4.03, -0.19, -0.17, "ventana_t")
    g.caja(0.2, 0.42, 4.22, 4.3, -0.19, -0.17, "ventana_t")
    g.caja(0.36, 0.44, 3.95, 4.3, -0.19, -0.17, "ventana_t")
    g.pop()
    for x in (-4.6, 4.6):
        ventana_local(g, x, 1.1, 2.4, zw, 1.6, e)
    # barriles, bancos y pizarra
    for (x, z) in ((-6.3, zw - 0.6), (-6.4, zw - 1.4), (6.3, zw - 0.8)):
        barril(g, x, z, h=1.0, r=0.36, k="tabla_clara")
    for xx in (-3.6, 3.0):
        g.caja(xx, xx + 1.5, 0.52, 0.6, zw - 2.2, zw - 1.8, "tabla")
        for x2 in (xx + 0.1, xx + 1.4):
            g.caja(x2 - 0.05, x2 + 0.05, 0.12, 0.52, zw - 2.15, zw - 1.85, "tabla_osc")
    g.caja(2.0, 2.9, 0.12, 1.55, zw - 1.0, zw - 0.9, "tabla_osc")
    g.caja(2.08, 2.82, 0.75, 1.48, zw - 1.02, zw - 1.0, "cubierta")
    g.ancla("cable", -5.5, 3.3, zw - 2.8)
    g.ancla("cable", 5.5, 3.3, zw - 2.8)
    return g.objeto("pt_cantina", (L + 0.6, W + 3.4), Hw + 1.6, bisel=0.06)


def tienda():
    """Tienda del chatarrero: cabaña con el mostrador abierto bajo un toldo, la puerta al costado,
    genero sobre el mostrador, cajas y bidones, y un cartel holografico azul."""
    g = G(811)
    c = TIEN
    L, W, Hw, e = c["L"], c["W"], c["Hw"], c["e"]
    huecos = [(-2.8, 1.2, 1.05, 2.5), (2.1, 3.1, 0.0, 2.2)]
    cascara_cabana(g, L, W, Hw, e, huecos, 811)
    zw = -W / 2
    # mostrador
    g.caja(-2.9, 1.3, 0.9, 1.05, zw - 0.45, zw + 0.8, "tabla_clara")
    g.caja(-2.8, 1.2, 0.0, 0.9, zw - 0.25, zw + 0.7, "tabla")
    g.solido(-2.9, 1.3, 0.0, 1.05, -W / 2 - 0.45, -W / 2 + 0.8)
    for (x0, x1, y0, y1) in ((-3.0, 1.4, 2.5, 2.7), (-3.0, -2.8, 1.05, 2.5), (1.2, 1.4, 1.05, 2.5)):
        g.caja(x0, x1, y0, y1, zw - 0.12, zw + 0.02, "marco")
    g.caja(-2.5, -1.9, 1.05, 1.4, zw - 0.35, zw - 0.05, "marco_gris")
    g.caja(-2.45, -1.95, 1.4, 1.43, zw - 0.3, zw - 0.1, "holo_azul")
    g.cil(-1.3, 1.05, zw - 0.2, 0.14, 0.14, 0.4, "metal", lados=10)
    g.caja(-0.8, 0.0, 1.05, 1.25, zw - 0.4, zw - 0.1, "verde_mil")
    g.cil(0.6, 1.05, zw - 0.25, 0.16, 0.16, 0.2, "naranja_tec", lados=10)
    # toldo de lona a rayas
    for k in range(10):
        x0 = -3.3 + k * 0.5
        g.hexa([(x0, 2.75, zw - 1.8), (x0 + 0.5, 2.75, zw - 1.8), (x0 + 0.5, 3.1, zw), (x0, 3.1, zw),
                (x0, 2.82, zw - 1.8), (x0 + 0.5, 2.82, zw - 1.8), (x0 + 0.5, 3.17, zw), (x0, 3.17, zw)], "lona_verde" if k % 2 else "lona_crema")
    for x in (-3.1, 1.5):
        g.tubo((x, 2.78, zw - 1.75), (x, 2.0, zw), 0.04, "perfil_osc", lados=4)
    g.ancla("puestero", -0.8, 0.0, zw + 1.15)
    g.ancla("luz", -0.8, 2.3, zw - 1.2, 0.5, 0.8, 1.0, 6.0)
    # puerta lateral
    g.caja(1.95, 3.25, 2.2, 2.45, zw - 0.1, zw + 0.02, "marco")
    for x in (1.95, 3.1):
        g.caja(x, x + 0.15, 0.0, 2.45, zw - 0.1, zw + 0.02, "marco")
    g.caja(2.0, 3.2, 0.0, 0.08, zw - 0.5, zw + e, "tabla_gris")
    g.ancla("puerta", 2.6, 0.0, zw - 0.6, 0)
    farol_t(g, 2.6, 2.75, zw - 0.02)
    # cartel holo azul sobre el tejado
    g.push(2.6, Hw + 0.3, 0.0, 0)
    g.cil(0.0, 0.0, 0.0, 0.05, 0.05, 1.0, "perfil_osc", lados=5)
    for (x0, x1, y0, y1) in ((-0.55, 0.55, 1.6, 1.68), (-0.55, 0.55, 1.0, 1.08), (-0.55, -0.47, 1.08, 1.6), (0.47, 0.55, 1.08, 1.6)):
        g.caja(x0, x1, y0, y1, -0.04, 0.04, "holo_azul")
    g.caja(-0.2, 0.2, 1.2, 1.45, -0.03, 0.03, "holo_azul")
    g.pop()
    for (x, z) in ((3.8, zw - 0.6), (3.9, zw - 1.3)):
        caja_madera(g, x, z, l=0.8, giro=0, k="tabla_clara")
    g.cil(-3.9, 0.0, zw - 0.8, 0.3, 0.3, 0.9, "postigo_azul", lados=10)
    return g.objeto("pt_tienda", (L + 0.6, W + 2.0), Hw + 1.8, bisel=0.06)


# ============================================================ lista de piezas

def _piezas():
    out = [
        ("pt_cabana_a", lambda: cabana("pt_cabana_a", 6.6, 501, puertas=(-0.9,), solar=3)),
        ("pt_cabana_b", lambda: cabana("pt_cabana_b", 8.6, 502, puertas=(1.4,), solar=4)),
        ("pt_cabana_c", lambda: cabana("pt_cabana_c", 10.6, 503, puertas=(-2.2,), solar=5, anexo=True)),
        ("pt_casa_paja_a", lambda: casa_costa("pt_casa_paja_a", 5.0, 4.2, "paja", 521)),
        ("pt_casa_paja_b", lambda: casa_costa("pt_casa_paja_b", 6.4, 4.6, "paja", 522, porche=True)),
        ("pt_casa_teja_a", lambda: casa_costa("pt_casa_teja_a", 5.6, 4.4, "teja", 523)),
        ("pt_casa_teja_b", lambda: casa_costa("pt_casa_teja_b", 7.2, 4.8, "teja", 524, porche=True)),
        ("pt_palafito", lambda: casa_costa("pt_palafito", 5.0, 4.0, "paja", 525, pilotes=True)),
        ("pt_muelle", lambda: muelle("pt_muelle", False, 531)), ("pt_muelle_fin", lambda: muelle("pt_muelle_fin", True, 532)),
        ("pt_barca_a", lambda: barca("pt_barca_a", 533, "postigo_azul")), ("pt_barca_b", lambda: barca("pt_barca_b", 534, "teja")),
        ("pt_lancha", lambda: lancha("pt_lancha", 535)),
        ("pt_piedra_a", lambda: casa_piedra("pt_piedra_a", 541, 2, 8.0, 6.2, True)),
        ("pt_piedra_b", lambda: casa_piedra("pt_piedra_b", 542, 1, 6.5, 5.0, True)),
        ("pt_piedra_c", lambda: casa_piedra("pt_piedra_c", 543, 3, 9.0, 8.4, True)),
        ("pt_piedra_d", lambda: casa_piedra("pt_piedra_d", 544, 2, 7.0, 6.0, False)),
        ("pt_plataforma", lambda: plataforma_celosia("pt_plataforma", 12.0, 551)),
        ("pt_pista", pista), ("pt_ranura", ranura), ("pt_bahia", bahia),
        ("pt_terminal", terminal), ("pt_almacen", almacen),
        ("pt_cantina", cantina), ("pt_tienda", tienda),
        # naturaleza
        ("pt_pino_a", lambda: pino("pt_pino_a", 601, 9.0, 4)), ("pt_pino_b", lambda: pino("pt_pino_b", 602, 12.0, 5, 0.9)),
        ("pt_pino_c", lambda: pino("pt_pino_c", 603, 6.5, 3, 1.1)), ("pt_pino_d", lambda: pino("pt_pino_d", 604, 15.0, 6, 0.85)),
        ("pt_abedul_a", lambda: abedul("pt_abedul_a", 611, 8.5)), ("pt_abedul_b", lambda: abedul("pt_abedul_b", 612, 11.0)),
        ("pt_frondoso_a", lambda: frondoso("pt_frondoso_a", 621, 7.0)), ("pt_frondoso_b", lambda: frondoso("pt_frondoso_b", 622, 9.5)),
        ("pt_palmera_a", lambda: adapta(lambda: _D["p_palmera"]("pt_palmera_a", 631, 7.5), "pt_palmera_a")),
        ("pt_palmera_b", lambda: adapta(lambda: _D["p_palmera"]("pt_palmera_b", 632, 9.5), "pt_palmera_b")),
        ("pt_arbusto_a", lambda: adapta(lambda: _D["p_arbusto"]("pt_arbusto_a", 641), "pt_arbusto_a")),
        ("pt_arbusto_b", lambda: adapta(lambda: _D["p_arbusto"]("pt_arbusto_b", 642), "pt_arbusto_b")),
        ("pt_roca_a", lambda: roca("pt_roca_a", 651, 3.0, 1.6, 2.4)), ("pt_roca_b", lambda: roca("pt_roca_b", 652, 5.0, 2.6, 4.0)),
        ("pt_roca_c", lambda: roca("pt_roca_c", 653, 1.6, 0.9, 1.3)), ("pt_roca_d", lambda: roca("pt_roca_d", 654, 8.0, 4.0, 6.0)),
        # atrezzo
        ("pt_cajas_a", lambda: adapta(lambda: _D["p_cajas"]("pt_cajas_a", 751, 2), "pt_cajas_a")),
        ("pt_cajas_b", lambda: adapta(lambda: _D["p_cajas"]("pt_cajas_b", 752, 4), "pt_cajas_b")),
        ("pt_barriles", lambda: adapta(lambda: _D["p_barriles"]("pt_barriles", 753, 4), "pt_barriles")),
        ("pt_lena", lena), ("pt_banco", banco), ("pt_huerto", huerto), ("pt_farola", farola), ("pt_baliza", baliza),
        ("pt_paneles", paneles), ("pt_deposito", deposito), ("pt_generador", generador),
        ("pt_contenedor_a", lambda: contenedor("pt_contenedor_a", 761, "postigo_azul")),
        ("pt_contenedor_b", lambda: contenedor("pt_contenedor_b", 762, "teja")),
        ("pt_grua", grua), ("pt_parabolica", parabolica), ("pt_torre_radio", torre_radio), ("pt_molino", molino),
        ("pt_tanques", tanques), ("pt_mastil", mastil),
        ("pt_carro_cajas", lambda: carro("pt_carro_cajas", True)), ("pt_carro_vacio", lambda: carro("pt_carro_vacio", False)),
        ("pt_rover", vehiculo_rover),
    ]
    for d in range(10):
        out.append(("pt_dig_%d" % d, (lambda d=d: pieza_digito(d))))
    return out


def construye_todo(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("pt_"):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("pt_") and me.users == 0:
            bpy.data.meshes.remove(me)
    obs = []
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        obs.append(fn())
    return obs


def _escribe(datos):
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_todo():
    obs = construye_todo()
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    datos = {"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS}
    # lo del kit de interior (pti_, blender_pueblo_interior_templado_kit.py) se queda
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
        for clave in ("piezas", "anclas", "huellas", "alturas"):
            datos[clave].update({k: v for k, v in viejo.get(clave, {}).items() if k.startswith("pti_")})
        if "interior" in viejo:
            datos["interior"] = viejo["interior"]
    except Exception:
        pass
    _escribe(datos)
    return res


def genera_solo(nombres):
    """Regenera solo esas piezas y las mezcla en el kit.json que ya hay."""
    obs = construye_todo(nombres)
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    try:
        with open(SERVIDOR, encoding="utf-8") as f:
            viejo = json.load(f)
    except Exception:
        viejo = {}
    for clave, nueva in (("piezas", COLISIONES), ("anclas", ANCLAS), ("huellas", HUELLAS), ("alturas", ALTURAS)):
        viejo.setdefault(clave, {}).update({k: v for k, v in nueva.items() if k in nombres})
    _escribe(viejo)
    return res


if __name__ == "__main__" and not globals().get("SOLO_CONSTRUIR"):
    for nombre, kb, caras in genera_todo():
        print("[TEMPLADO] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
