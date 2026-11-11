# KIT DE LOS ASENTAMIENTOS DEL MAR: las piezas con que server/pueblos_mar.js monta, de una semilla, cada
# puesto de carga que flota en el mar abierto de un planeta. Mismo sistema que los otros biomas
# (tools/blender_pueblo_kit.py, _nieve_, _templado_ y _exotico_kit.py, de los que se reutilizan G,
# objeto_blando, _une_materiales, exporta, los modulos blancos y naranjas del pantano, la cantina y la
# tienda, la terminal, el almacen y el atrezzo), con prefijo pm_ y su propia carpeta:
#   client/assets/pueblo_mar/pm_<pieza>.glb  +  kit.json  (copia en server/pueblo_mar_kit.json)
#
#   Con Blender abierto y el MCP:
#     ns = {"SOLO_CONSTRUIR": True}; exec(open(r"E:\naves mmo\tools\blender_pueblo_mar_kit.py", encoding="utf-8").read(), ns)
#     ns["genera_todo"]()            # o ns["genera_solo"](["pm_hex_g", ...]) / ns["construye_todo"](["..."])
#
# COORDENADAS: las de los otros kits. Ejes de GODOT (x, y arriba, z), metros, el FRENTE de cada pieza
# mirando a -Z. El origen de las PLATAFORMAS, pasarelas y muelles es su CUBIERTA (y = 0); el agua queda
# CUBIERTA metros mas abajo (y = -CUBIERTA). El de los BARCOS es su linea de flotacion (el generador los
# baja a -CUBIERTA). Lo demas, en el centro de su huella a ras de la cubierta.
#
# EL ESTILO (diecisiete laminas del usuario, 17/10/2026): un mercado-puerto FLOTANTE de colores vivos,
# low-poly limpio. En medio, una plataforma REDONDA de aterrizaje (asfalto gris, anillo naranja, borde
# blanco con franja naranja y defensas). Alrededor, ISLAS HEXAGONALES en panal, unidas por PASARELAS de
# madera o de rejilla con barandillas naranjas; cada isla con su barrio: edificios blancos de esquinas
# redondas con cornisas y franjas NARANJAS, ventanas azules corridas, aparatos de aire en la azotea,
# placas solares y antenas; mercados de TENDERETES con toldos de colores (fruta, pescado, telas, tarros);
# muelles de contenedores con gruas de porticos amarillas y gruas de columna blancas y naranjas con un
# contenedor colgando; islotes de cesped con palmeras; barcas, lanchas, remolcadores y cargueros
# atracados; drones de reparto.
#
# ANCLAS: las de los otros kits (luz, baliza, luzbahia, terminal, mira, puestero, puerta, sala, abertura,
# vdentro, cable, humo).

import bpy
import json
import math
import os
import random
from mathutils import Vector

_E = {"SOLO_CONSTRUIR": True}
exec(open(r"E:\naves mmo\tools\blender_pueblo_exotico_kit.py", encoding="utf-8").read(), _E)
_T = _E["_T"]
_D = _E["_D"]
material = _D["material"]
G = _D["G"]
MT = _D["MT"]
UNIDOS = _D["UNIDOS"]
exporta = _D["exporta"]
digito = _D["digito"]
plato = _D["plato"]
caja_madera = _D["caja_madera"]
barril = _D["barril"]
rect_redondo = _T["rect_redondo"]
placa_solar = _T["placa_solar"]
_casco = _T["_casco"]

SALIDA = r"E:\naves mmo\client\assets\pueblo_mar"
SERVIDOR = r"E:\naves mmo\server\pueblo_mar_kit.json"
os.makedirs(SALIDA, exist_ok=True)
_D["SALIDA"] = SALIDA

PI = math.pi
CUBIERTA = 2.2          # de la cubierta al agua en calma (server/pueblos_mar.js CUBIERTA)

MT.update({
    # --- plataformas y edificios: blanco, naranja vivo, grises
    "casco_m": material("pm_casco_m", (0.84, 0.81, 0.75), 0.5),
    "casco_m_sombra": material("pm_casco_m_sombra", (0.70, 0.70, 0.68), 0.55),
    "naranja_m": material("pm_naranja_m", (0.95, 0.36, 0.04), 0.5),
    "naranja_m_osc": material("pm_naranja_m_osc", (0.66, 0.22, 0.03), 0.55),
    "gris_m": material("pm_gris_m", (0.55, 0.56, 0.58), 0.55),
    "gris_m_osc": material("pm_gris_m_osc", (0.24, 0.25, 0.27), 0.6),
    "negro_m": material("pm_negro_m", (0.07, 0.07, 0.08), 0.7),
    "sumergido": material("pm_sumergido", (0.30, 0.38, 0.38), 0.8),
    "cubierta_m": material("pm_cubierta_m", (0.29, 0.27, 0.25), 0.85),
    "cubierta_m_clara": material("pm_cubierta_m_clara", (0.38, 0.35, 0.32), 0.85),
    "linea_blanca": material("pm_linea_blanca", (0.88, 0.88, 0.86), 0.7),
    "marco_m": material("pm_marco_m", (0.42, 0.44, 0.47), 0.5),
    "vidrio_m": material("pm_vidrio_m", (0.30, 0.56, 0.74), 0.15),
    "vidrio_m_osc": material("pm_vidrio_m_osc", (0.16, 0.30, 0.42), 0.15),
    # --- madera de pasarelas y muelles
    "tabla_m": material("pm_tabla_m", (0.62, 0.42, 0.24), 0.85),
    "tabla_m_osc": material("pm_tabla_m_osc", (0.40, 0.26, 0.15), 0.9),
    "tabla_m_clara": material("pm_tabla_m_clara", (0.74, 0.54, 0.32), 0.85),
    "cuerda_m": material("pm_cuerda_m", (0.76, 0.64, 0.44), 1.0),
    # --- lonas y toldos (las laminas: colores saturados)
    "lona_m_roja": material("pm_lona_m_roja", (0.86, 0.17, 0.14), 0.9),
    "lona_m_azul": material("pm_lona_m_azul", (0.14, 0.40, 0.82), 0.9),
    "lona_m_verde": material("pm_lona_m_verde", (0.30, 0.70, 0.22), 0.9),
    "lona_m_amarilla": material("pm_lona_m_amarilla", (0.96, 0.76, 0.14), 0.9),
    "lona_m_morada": material("pm_lona_m_morada", (0.56, 0.24, 0.72), 0.9),
    "lona_m_rosa": material("pm_lona_m_rosa", (0.92, 0.34, 0.60), 0.9),
    "lona_m_turquesa": material("pm_lona_m_turquesa", (0.12, 0.66, 0.66), 0.9),
    "lona_m_blanca": material("pm_lona_m_blanca", (0.90, 0.89, 0.85), 0.9),
    "lona_m_naranja": material("pm_lona_m_naranja", (0.96, 0.50, 0.12), 0.9),
    # --- mercancia
    "fruta_roja": material("pm_fruta_roja", (0.82, 0.14, 0.10), 0.6),
    "fruta_naranja": material("pm_fruta_naranja", (0.96, 0.52, 0.10), 0.6),
    "fruta_amarilla": material("pm_fruta_amarilla", (0.95, 0.82, 0.18), 0.6),
    "fruta_verde": material("pm_fruta_verde", (0.40, 0.70, 0.18), 0.6),
    "fruta_morada": material("pm_fruta_morada", (0.42, 0.14, 0.48), 0.6),
    "hoja_m": material("pm_hoja_m", (0.22, 0.55, 0.18), 0.8),
    "pez": material("pm_pez", (0.46, 0.56, 0.66), 0.5),
    "pez_osc": material("pm_pez_osc", (0.26, 0.32, 0.42), 0.5),
    "hielo_m": material("pm_hielo_m", (0.82, 0.90, 0.94), 0.3),
    "tarro": material("pm_tarro", (0.70, 0.80, 0.82), 0.2),
    "corcho": material("pm_corcho", (0.66, 0.50, 0.32), 0.9),
    "especia_r": material("pm_especia_r", (0.72, 0.22, 0.10), 0.9),
    "especia_a": material("pm_especia_a", (0.86, 0.66, 0.16), 0.9),
    "especia_v": material("pm_especia_v", (0.40, 0.50, 0.22), 0.9),
    # --- puerto
    "amarillo_m": material("pm_amarillo_m", (0.96, 0.70, 0.08), 0.5),
    "amarillo_m_osc": material("pm_amarillo_m_osc", (0.66, 0.46, 0.05), 0.55),
    "cont_naranja": material("pm_cont_naranja", (0.92, 0.38, 0.06), 0.6),
    "cont_blanco": material("pm_cont_blanco", (0.84, 0.84, 0.82), 0.6),
    "cont_gris": material("pm_cont_gris", (0.52, 0.53, 0.55), 0.6),
    "cont_rojo": material("pm_cont_rojo", (0.64, 0.16, 0.12), 0.6),
    "cont_verde": material("pm_cont_verde", (0.40, 0.56, 0.36), 0.6),
    "casco_rojo": material("pm_casco_rojo", (0.58, 0.12, 0.10), 0.6),
    "casco_negro": material("pm_casco_negro", (0.16, 0.17, 0.19), 0.6),
    "goma_m": material("pm_goma_m", (0.05, 0.05, 0.05), 0.9),
    # --- jardin
    "cesped_m": material("pm_cesped_m", (0.34, 0.62, 0.20), 0.95),
    "cesped_m_osc": material("pm_cesped_m_osc", (0.24, 0.48, 0.16), 0.95),
    "arena_m": material("pm_arena_m", (0.86, 0.76, 0.54), 1.0),
    "flor_rosa": material("pm_flor_rosa", (0.94, 0.40, 0.66), 0.8),
    "flor_morada": material("pm_flor_morada", (0.60, 0.32, 0.86), 0.8),
    "flor_amarilla": material("pm_flor_amarilla", (0.98, 0.84, 0.24), 0.8),
    "roca_m": material("pm_roca_m", (0.52, 0.52, 0.50), 0.95),
    # --- lo que brilla (aparte)
    "luz_m": material("pm_luz_m", (1.0, 0.86, 0.60), 0.4, 0.0, (1.0, 0.78, 0.45), 4.0),
    "luz_naranja_m": material("pm_luz_naranja_m", (1.0, 0.62, 0.20), 0.4, 0.0, (1.0, 0.52, 0.12), 5.0),
    "luz_verde_m": material("pm_luz_verde_m", (0.40, 1.0, 0.45), 0.4, 0.0, (0.30, 1.0, 0.35), 4.0),
    "luz_roja_m": material("pm_luz_roja_m", (1.0, 0.25, 0.20), 0.4, 0.0, (1.0, 0.15, 0.10), 5.0),
    "neon_verde": material("pm_neon_verde", (0.45, 1.0, 0.55), 0.3, 0.0, (0.35, 1.0, 0.45), 2.6),
    "neon_morado": material("pm_neon_morado", (0.85, 0.45, 1.0), 0.3, 0.0, (0.75, 0.30, 1.0), 2.6),
    "neon_cian": material("pm_neon_cian", (0.45, 0.95, 1.0), 0.3, 0.0, (0.30, 0.90, 1.0), 2.6),
    "neon_rosa": material("pm_neon_rosa", (1.0, 0.50, 0.75), 0.3, 0.0, (1.0, 0.35, 0.65), 2.6),
    "pantalla_m": material("pm_pantalla_m", (0.20, 0.70, 0.95), 0.3, 0.0, (0.15, 0.60, 0.90), 2.2),
})

# Al color de vertice: (factor de albedo, suciedad). La suciedad del mar es SALITRE (se aclara abajo).
UNIDOS.update({
    "casco_m": (0.7, 0.25), "casco_m_sombra": (0.8, 0.25), "naranja_m": (0.78, 0.2), "naranja_m_osc": (0.85, 0.2),
    "gris_m": (0.8, 0.25), "gris_m_osc": (0.95, 0.2), "negro_m": (1.0, 0.1), "sumergido": (0.9, 0.0),
    "cubierta_m": (0.95, 0.3), "cubierta_m_clara": (0.9, 0.3), "linea_blanca": (0.74, 0.2), "marco_m": (0.9, 0.2),
    "vidrio_m": (0.85, 0.0), "vidrio_m_osc": (0.95, 0.0),
    "tabla_m": (0.85, 0.3), "tabla_m_osc": (0.9, 0.3), "tabla_m_clara": (0.8, 0.3), "cuerda_m": (0.85, 0.1),
    "lona_m_roja": (0.75, 0.05), "lona_m_azul": (0.75, 0.05), "lona_m_verde": (0.75, 0.05), "lona_m_amarilla": (0.72, 0.05),
    "lona_m_morada": (0.75, 0.05), "lona_m_rosa": (0.75, 0.05), "lona_m_turquesa": (0.75, 0.05), "lona_m_blanca": (0.72, 0.05), "lona_m_naranja": (0.75, 0.05),
    "fruta_roja": (0.85, 0.0), "fruta_naranja": (0.8, 0.0), "fruta_amarilla": (0.78, 0.0), "fruta_verde": (0.85, 0.0),
    "fruta_morada": (0.9, 0.0), "hoja_m": (0.85, 0.0), "pez": (0.85, 0.0), "pez_osc": (0.9, 0.0), "hielo_m": (0.74, 0.0),
    "tarro": (0.8, 0.0), "corcho": (0.85, 0.0), "especia_r": (0.85, 0.0), "especia_a": (0.8, 0.0), "especia_v": (0.85, 0.0),
    "amarillo_m": (0.78, 0.2), "amarillo_m_osc": (0.85, 0.2), "cont_naranja": (0.78, 0.3), "cont_blanco": (0.74, 0.3),
    "cont_gris": (0.8, 0.3), "cont_rojo": (0.85, 0.3), "cont_verde": (0.85, 0.3), "casco_rojo": (0.85, 0.2),
    "casco_negro": (1.0, 0.2), "goma_m": (1.0, 0.1),
    "cesped_m": (0.85, 0.0), "cesped_m_osc": (0.9, 0.0), "arena_m": (0.78, 0.0), "flor_rosa": (0.85, 0.0),
    "flor_morada": (0.85, 0.0), "flor_amarilla": (0.8, 0.0), "roca_m": (0.85, 0.2),
})
# Aristas blandas: los cascos blancos y naranjas de los edificios (las laminas los pintan redondeados).
_D["ADOBE"] = {"casco_m", "naranja_m", "casco_e", "casco_e_gris", "naranja_e"}
_D["MAT_UNIDO"] = material("pm_unido", (1.0, 1.0, 1.0), 0.8)

COLISIONES = _D["COLISIONES"]
ANCLAS = _D["ANCLAS"]
HUELLAS = _D["HUELLAS"]
ALTURAS = _D["ALTURAS"]
for _t in (COLISIONES, ANCLAS, HUELLAS, ALTURAS):
    _t.clear()

LONAS = ("lona_m_roja", "lona_m_azul", "lona_m_verde", "lona_m_amarilla", "lona_m_morada", "lona_m_rosa", "lona_m_turquesa")
FRUTAS = ("fruta_roja", "fruta_naranja", "fruta_amarilla", "fruta_verde", "fruta_morada")


# ============================================================ primitivas propias

def rot2(x, z, a):
    c, s = math.cos(a), math.sin(a)
    return x * c - z * s, x * s + z * c


def caja_rot(g, cx, cz, ang, w, d, y0, y1, k):
    """Caja de w (a lo largo) x d (de fondo) girada `ang` alrededor de y, con el centro en (cx, cz)."""
    pts = []
    for (lx, lz) in ((-w / 2, -d / 2), (w / 2, -d / 2), (w / 2, d / 2), (-w / 2, d / 2)):
        x, z = rot2(lx, lz, ang)
        pts.append((cx + x, cz + z))
    g.hexa([(x, y0, z) for (x, z) in pts] + [(x, y1, z) for (x, z) in pts], k)


def contorno(lados, R, giro=0.0):
    """Poligono regular (x, z): con 6 lados, un vertice en +X (las islas del panal)."""
    return [(math.cos(giro + 2 * PI * j / lados) * R, math.sin(giro + 2 * PI * j / lados) * R) for j in range(lados)]


def anillo(g, ext, inn, y0, y1, k):
    """Banda entre dos contornos con los mismos puntos (bordillos, rayas pintadas)."""
    n = len(ext)
    for j in range(n):
        j2 = (j + 1) % n
        q = [ext[j], ext[j2], inn[j2], inn[j]]
        g.hexa([(x, y0, z) for (x, z) in q] + [(x, y1, z) for (x, z) in q], k)


def escala(pts, f):
    return [(x * f, z * f) for (x, z) in pts]


def cuerpo_plataforma(g, lados, R, semilla, defensas=True, bolardos=True):
    """El casco de una plataforma flotante de `lados` lados (o redonda con muchos), radio R al vertice:
    costado blanco con la franja naranja, la banda gris y la linea de flotacion; bordillo blanco con la
    raya naranja por dentro; cubierta de asfalto gris; defensas naranjas cuadradas con su hueco oscuro
    y bolardos. La cubierta, a y = 0; el agua, a -CUBIERTA."""
    a = random.Random(semilla)
    cos_l = math.cos(PI / lados)
    ap = R * cos_l                  # apotema
    f = lambda d: (ap + d) / ap     # contorno desplazado d (fuera > 0)
    c0 = contorno(lados, R)
    # cuerpo
    g.poligono(escala(c0, f(-0.05)), -4.2, -0.2, "casco_m")
    g.poligono(escala(c0, f(0.02)), -4.2, -CUBIERTA - 0.15, "sumergido")
    g.poligono(escala(c0, f(0.03)), -CUBIERTA - 0.15, -CUBIERTA + 0.35, "gris_m_osc")
    g.poligono(escala(c0, f(0.01)), -CUBIERTA + 0.35, -1.2, "casco_m")
    g.poligono(escala(c0, f(0.04)), -1.2, -0.72, "naranja_m")
    g.poligono(escala(c0, f(0.0)), -0.72, -0.2, "casco_m")
    # bordillo y cubierta
    anillo(g, escala(c0, f(0.0)), escala(c0, f(-0.6)), -0.2, 0.16, "casco_m")
    anillo(g, escala(c0, f(-0.6)), escala(c0, f(-0.62)), -0.2, 0.06, "gris_m")
    g.poligono(escala(c0, f(-0.6)), -0.25, 0.0, "cubierta_m")
    anillo(g, escala(c0, f(-0.85)), escala(c0, f(-1.05)), 0.0, 0.012, "naranja_m")
    # costados: defensas y bolardos, tramo a tramo
    for j in range(lados):
        p0, p1 = c0[j], c0[(j + 1) % lados]
        L = math.hypot(p1[0] - p0[0], p1[1] - p0[1])
        ang = math.atan2(p1[1] - p0[1], p1[0] - p0[0])
        nx, nz = math.cos(ang - PI / 2), math.sin(ang - PI / 2)
        # (normal hacia fuera)
        mx, mz = (p0[0] + p1[0]) / 2, (p0[1] + p1[1]) / 2
        if nx * mx + nz * mz < 0:
            nx, nz = -nx, -nz
        if defensas and L > 3.0:
            nd = max(1, int(L / 4.5))
            for i in range(nd):
                t = (i + 0.5) / nd
                x, z = p0[0] + (p1[0] - p0[0]) * t, p0[1] + (p1[1] - p0[1]) * t
                caja_rot(g, x + nx * 0.14, z + nz * 0.14, ang, 1.0, 0.3, -1.95, -0.85, "naranja_m")
                caja_rot(g, x + nx * 0.3, z + nz * 0.3, ang, 0.62, 0.04, -1.72, -1.08, "gris_m_osc")
        if bolardos and L > 5.0:
            for t in (0.22, 0.78):
                x, z = p0[0] + (p1[0] - p0[0]) * t - nx * 0.95, p0[1] + (p1[1] - p0[1]) * t - nz * 0.95
                g.cil(x, 0.0, z, 0.2, 0.18, 0.45, "gris_m_osc", lados=8)
                g.cil(x, 0.45, z, 0.27, 0.27, 0.08, "gris_m_osc", lados=8)
    # un poco de vida en el canto: tapas de registro en la cubierta
    for _ in range(max(2, int(R / 5))):
        t = a.uniform(0, 2 * PI)
        rr = a.uniform(0.4, 0.75) * ap
        x, z = math.cos(t) * rr, math.sin(t) * rr
        caja_rot(g, x, z, a.uniform(0, PI), 0.9, 0.9, 0.0, 0.018, "gris_m")
    # colision del costado (el que nada choca con el casco; la cubierta la da el allanado)
    for k in range(3):
        an = k * PI / 3
        w, d = 2 * ap * 0.98, R * 0.98
        c, s = abs(math.cos(an)), abs(math.sin(an))
        g.solido(-(w * c + d * s) / 2 * 0.72, (w * c + d * s) / 2 * 0.72, -4.0, -0.3, -(w * s + d * c) / 2 * 0.72, (w * s + d * c) / 2 * 0.72)


# ============================================================ plataformas (todas las laminas)

R_CENTRAL = 31.0
HEX = {"pm_hex_g": 20.0, "pm_hex_m": 16.5, "pm_hex_p": 10.5}


def central():
    """La plataforma redonda del centro (laminas 7-17): casco de 56 lados, asfalto, la zona de toma
    clara con el ANILLO NARANJA grueso, el anillo blanco, arcos naranjas y la H; corro de focos
    calidos (balizas) en el borde de la zona de toma y la raya naranja discontinua del paseo."""
    g = G(3001)
    a = g.azar
    R = R_CENTRAL
    n = 56
    cuerpo_plataforma(g, n, R, 3001, bolardos=True)
    circ = lambda r, m=n: contorno(m, r)
    g.poligono(circ(18.2, 64), 0.0, 0.01, "cubierta_m_clara")
    anillo(g, circ(14.6, 64), circ(12.6, 64), 0.0, 0.022, "naranja_m")
    anillo(g, circ(17.9, 64), circ(17.45, 64), 0.0, 0.022, "linea_blanca")
    anillo(g, circ(4.2, 40), circ(3.75, 40), 0.0, 0.022, "linea_blanca")
    for q in range(4):
        t0 = q * PI / 2 + 0.25
        pts_e = [(math.cos(t0 + i * 0.09) * 16.6, math.sin(t0 + i * 0.09) * 16.6) for i in range(12)]
        pts_i = [(math.cos(t0 + i * 0.09) * 15.7, math.sin(t0 + i * 0.09) * 15.7) for i in range(12)]
        for i in range(11):
            qd = [pts_e[i], pts_e[i + 1], pts_i[i + 1], pts_i[i]]
            g.hexa([(x, 0.0, z) for (x, z) in qd] + [(x, 0.022, z) for (x, z) in qd], "naranja_m")
    g.poligono([(-1.7, -1.6), (-1.1, -1.6), (-1.1, 1.6), (-1.7, 1.6)], 0.0, 0.024, "naranja_m")
    g.poligono([(1.1, -1.6), (1.7, -1.6), (1.7, 1.6), (1.1, 1.6)], 0.0, 0.024, "naranja_m")
    g.poligono([(-1.1, -0.27), (1.1, -0.27), (1.1, 0.27), (-1.1, 0.27)], 0.0, 0.024, "naranja_m")
    # quemaduras de toberas
    for _ in range(7):
        t, rr = a.uniform(0, 2 * PI), a.uniform(5.0, 11.0)
        cx, cz = math.cos(t) * rr, math.sin(t) * rr
        m = a.randint(8, 11)
        g.poligono([(cx + math.cos(2 * PI * j / m) * a.uniform(0.8, 1.7), cz + math.sin(2 * PI * j / m) * a.uniform(0.8, 1.7)) for j in range(m)],
                   0.01, 0.014, "cubierta_m")
    # focos del borde de la zona de toma (balizas) y raya discontinua del paseo
    for j in range(24):
        t = 2 * PI * (j + 0.5) / 24
        x, z = math.cos(t) * 18.7, math.sin(t) * 18.7
        g.cil(x, 0.0, z, 0.22, 0.2, 0.08, "gris_m_osc", lados=8)
        g.cil(x, 0.08, z, 0.14, 0.11, 0.05, "luz_naranja_m", lados=8)
        if j % 2 == 0:
            g.ancla("baliza", x, 0.3, z)
    for j in range(60):
        t0, t1 = 2 * PI * j / 60, 2 * PI * (j + 0.5) / 60
        qd = [(math.cos(t0) * 29.2, math.sin(t0) * 29.2), (math.cos(t1) * 29.2, math.sin(t1) * 29.2),
              (math.cos(t1) * 28.95, math.sin(t1) * 28.95), (math.cos(t0) * 28.95, math.sin(t0) * 28.95)]
        g.hexa([(x, 0.0, z) for (x, z) in qd] + [(x, 0.014, z) for (x, z) in qd], "linea_blanca")
    return g.objeto("pm_central", (2 * R + 0.2, 2 * R + 0.2), 0.5, bisel=0.0)


def hexagono(nombre, R, semilla):
    """Isla hexagonal del panal (un vertice en +X): el casco de la plataforma con su raya naranja; las
    piezas de encima las pone el generador."""
    g = G(semilla)
    cuerpo_plataforma(g, 6, R, semilla)
    return g.objeto(nombre, (2 * R, 2 * R * math.cos(PI / 6)), 0.5, bisel=0.0)


def hex_jardin(nombre, R, semilla):
    """Islote ajardinado (laminas 15-17): la isla hexagonal con la cubierta de CESPED, un paseo de
    arena alrededor, rocas y matas de flores en el borde."""
    g = G(semilla)
    a = g.azar
    cuerpo_plataforma(g, 6, R, semilla, bolardos=False)
    ap = R * math.cos(PI / 6)
    c0 = contorno(6, R)
    f = lambda d: (ap + d) / ap
    g.poligono(escala(c0, f(-1.9)), 0.0, 0.05, "arena_m")
    g.poligono(escala(c0, f(-2.6)), 0.0, 0.16, "cesped_m")
    anillo(g, escala(c0, f(-2.6)), escala(c0, f(-2.8)), 0.0, 0.22, "casco_m")
    for _ in range(int(R * 1.6)):
        t = a.uniform(0, 2 * PI)
        rr = a.uniform(0.15, 0.8) * (ap - 3.0)
        x, z = math.cos(t) * rr, math.sin(t) * rr
        g.cil(x, 0.16, z, a.uniform(0.25, 0.6), a.uniform(0.15, 0.3), a.uniform(0.05, 0.12), "cesped_m_osc", lados=6)
    for _ in range(int(R * 0.9)):
        t = a.uniform(0, 2 * PI)
        rr = a.uniform(0.55, 0.85) * (ap - 3.0)
        x, z = math.cos(t) * rr, math.sin(t) * rr
        k = a.choice(("flor_rosa", "flor_morada", "flor_amarilla"))
        for _ in range(5):
            g.esfera(x + a.uniform(-0.4, 0.4), 0.3 + a.uniform(0, 0.12), z + a.uniform(-0.4, 0.4), a.uniform(0.1, 0.16), k, lados=5, anillos=3)
        g.esfera(x, 0.2, z, 0.38, "hoja_m", lados=6, anillos=3, achat=0.5)
    for _ in range(3):
        t = a.uniform(0, 2 * PI)
        x, z = math.cos(t) * (ap - 2.2), math.sin(t) * (ap - 2.2)
        g.esfera(x, 0.25, z, a.uniform(0.5, 0.8), "roca_m", lados=6, anillos=4, achat=0.7)
    return g.objeto(nombre, (2 * R, 2 * ap), 0.5, bisel=0.0)


def muelle(nombre, L, semilla):
    """Muelle de tablas para las barcas (laminas 7-12): sale del canto de una isla hacia -Z, sobre
    pilotes; largueros, bolardos, neumaticos de defensa, una escalerilla al agua en la punta y una
    farola. Arriba a y = 0; la raiz en z = +L/2."""
    g = G(semilla)
    a = g.azar
    W = 3.2
    for s in (-1, 1):
        g.caja(s * (W / 2 - 0.15) - 0.12, s * (W / 2 - 0.15) + 0.12, -0.5, -0.12, -L / 2, L / 2, "tabla_m_osc")
    z = -L / 2
    while z < L / 2 - 0.05:
        zb = min(z + a.uniform(0.28, 0.34), L / 2)
        g.caja(-W / 2, W / 2, -0.12 + a.uniform(-0.01, 0.0), 0.0, z + 0.02, zb - 0.02,
               a.choice(("tabla_m", "tabla_m", "tabla_m_clara", "tabla_m_osc")))
        z = zb
    g.solido(-W / 2, W / 2, -0.5, 0.0, -L / 2, L / 2)
    zz = -L / 2 + 0.3
    while zz < L / 2:
        for s in (-1, 1):
            g.cil(s * (W / 2 - 0.15), -CUBIERTA - 2.5, zz, 0.18, 0.16, CUBIERTA + 2.4, "tabla_m_osc", lados=7)
            g.cil(s * (W / 2 - 0.15), -CUBIERTA - 0.4, zz, 0.2, 0.2, 0.25, "sumergido", lados=7)
        zz += 2.6
    for s in (-1, 1):
        for zb in (-L / 2 + 1.0, 0.0, L / 2 - 1.5):
            g.cil(s * (W / 2 - 0.35), 0.0, zb, 0.16, 0.14, 0.42, "gris_m_osc", lados=8)
            g.cil(s * (W / 2 - 0.35), 0.42, zb, 0.22, 0.22, 0.06, "gris_m_osc", lados=8)
        for zb in (-L / 2 + 2.2, -0.9, L / 2 - 2.8):
            g.p.anillo(*g._v(s * (W / 2 + 0.12), -0.75, zb), 0.32, 0.12, g.i("goma_m"), seg=10, plano="yz")
    # escalerilla al agua en la punta
    for s in (-1, 1):
        g.tubo((s * 0.35, 0.9, -L / 2 - 0.1), (s * 0.35, -CUBIERTA - 0.6, -L / 2 - 0.2), 0.04, "gris_m", lados=5)
    for k in range(7):
        y = -k * 0.42
        g.tubo((-0.35, y, -L / 2 - 0.12 - k * 0.012), (0.35, y, -L / 2 - 0.12 - k * 0.012), 0.025, "gris_m", lados=4)
    # farola en la punta y un salvavidas
    g.cil(W / 2 - 0.3, 0.0, -L / 2 + 0.5, 0.07, 0.06, 3.0, "casco_m", lados=6)
    g.caja(W / 2 - 0.5, W / 2 - 0.1, 2.9, 3.15, -L / 2 + 0.3, -L / 2 + 0.7, "gris_m_osc")
    g.caja(W / 2 - 0.46, W / 2 - 0.14, 2.86, 2.9, -L / 2 + 0.34, -L / 2 + 0.66, "luz_m")
    g.ancla("luz", W / 2 - 0.3, 2.6, -L / 2 + 0.5, 1.0, 0.82, 0.55, 8.0)
    g.p.anillo(*g._v(-W / 2 + 0.25, 0.75, 0.6), 0.32, 0.08, g.i("naranja_m"), seg=12, plano="yz")
    g.caja(-W / 2 + 0.2, -W / 2 + 0.3, 0.0, 1.2, 0.55, 0.65, "tabla_m_osc")
    return g.objeto(nombre, (W + 0.6, L + 0.4), 3.2, bisel=0.0)


def pasarela(nombre, metal, semilla, L=2.0):
    """Tramo de pasarela de L m (2 o 6; a lo largo de z) entre islas, a ras de cubierta: de TABLAS sobre
    pilotes con barandilla de cuerda (laminas 7, 10, 12), o de REJILLA gris con barandillas naranjas
    (laminas 14 y 15). Los tramos se encadenan: un poste cada 2 m, el primero en z = +L/2."""
    g = G(semilla)
    a = g.azar
    W = 2.6
    npost = max(1, int(round(L / 2.0)))
    postes = [L / 2 - 0.15 - 2.0 * k for k in range(npost)]
    if metal:
        g.caja(-W / 2, W / 2, -0.35, -0.2, -L / 2, L / 2, "gris_m_osc")
        g.caja(-W / 2 + 0.05, W / 2 - 0.05, -0.2, 0.0, -L / 2, L / 2, "gris_m")
        for i in range(12):
            x = -W / 2 + 0.15 + i * (W - 0.3) / 11
            g.caja(x - 0.025, x + 0.025, -0.002, 0.004, -L / 2, L / 2, "gris_m_osc")
        for s in (-1, 1):
            g.caja(s * W / 2 - 0.08, s * W / 2 + 0.08, -0.55, 0.12, -L / 2, L / 2, "naranja_m")
            x = s * (W / 2 - 0.05)
            for zp in postes:
                g.caja(x - 0.05, x + 0.05, 0.0, 1.05, zp - 0.05, zp + 0.05, "casco_m")
            g.caja(x - 0.05, x + 0.05, 1.0, 1.08, -L / 2, L / 2, "naranja_m")
            g.caja(x - 0.03, x + 0.03, 0.55, 0.6, -L / 2, L / 2, "casco_m")
            g.solido(x - 0.06, x + 0.06, 0.0, 1.08, -L / 2, L / 2)
        # celosia de debajo y pilares cada 6 m
        for k in range(npost):
            z0 = L / 2 - 2.0 * k
            g.tubo((-W / 2 + 0.1, -0.4, z0), (W / 2 - 0.1, -0.4, z0 - 2.0), 0.04, "gris_m_osc", lados=4)
            g.tubo((W / 2 - 0.1, -0.4, z0), (-W / 2 + 0.1, -0.4, z0 - 2.0), 0.04, "gris_m_osc", lados=4)
            if k % 3 == 1:
                for s in (-1, 1):
                    g.cil(s * (W / 2 - 0.25), -CUBIERTA - 2.4, z0 - 1.0, 0.16, 0.16, CUBIERTA + 2.05, "gris_m_osc", lados=8)
    else:
        for s in (-1, 1):
            g.caja(s * (W / 2 - 0.15) - 0.1, s * (W / 2 - 0.15) + 0.1, -0.42, -0.1, -L / 2, L / 2, "tabla_m_osc")
        z = -L / 2
        while z < L / 2 - 0.05:
            zb = min(z + a.uniform(0.24, 0.3), L / 2)
            dx = a.uniform(-0.05, 0.05)
            g.caja(-W / 2 - 0.05 + dx, W / 2 + 0.05 + dx, -0.1 + a.uniform(-0.012, 0.0), 0.0, z + 0.02, zb - 0.02,
                   a.choice(("tabla_m", "tabla_m", "tabla_m_clara", "tabla_m_osc")))
            z = zb
        for s in (-1, 1):
            x = s * (W / 2 + 0.03)
            for zp in postes:
                g.cil(x, -CUBIERTA - 2.4, zp, 0.13, 0.11, CUBIERTA + 3.45, "tabla_m_osc", lados=6)
                g.cil(x, 1.0, zp, 0.15, 0.15, 0.06, "tabla_m_clara", lados=6)
                for (yc, cae, rr) in ((0.95, 0.16, 0.03), (0.5, 0.1, 0.025)):
                    pts = [(x, yc - math.sin(t / 6 * PI) * cae, zp - 2.0 * t / 6) for t in range(7)]
                    for i in range(6):
                        g.tubo(pts[i], pts[i + 1], rr, "cuerda_m", lados=4)
            g.solido(x - 0.06, x + 0.06, 0.0, 1.0, -L / 2, L / 2)
    g.solido(-W / 2, W / 2, -0.4, 0.0, -L / 2, L / 2)
    return g.objeto(nombre, (W + 0.3, L), 1.1, bisel=0.0)


def baranda(nombre, L):
    """Barandilla del borde de una isla (laminas 13-15): postes blancos, pasamanos NARANJA y dos
    largueros blancos; a lo largo de x, en z = 0."""
    g = G(3051)
    n = max(2, int(L / 1.3) + 1)
    for i in range(n):
        x = -L / 2 + 0.06 + i * (L - 0.12) / (n - 1)
        g.caja(x - 0.05, x + 0.05, 0.0, 1.05, -0.05, 0.05, "casco_m")
    g.caja(-L / 2, L / 2, 1.0, 1.1, -0.07, 0.07, "naranja_m")
    for y in (0.4, 0.7):
        g.caja(-L / 2, L / 2, y, y + 0.05, -0.03, 0.03, "casco_m")
    g.solido(-L / 2, L / 2, 0.0, 1.1, -0.08, 0.08)
    return g.objeto(nombre, (L, 0.3), 1.1, bisel=0.0)


# ============================================================ edificios (laminas 10-16)

def ventana_m(g, x, y, zw, w, h, k="vidrio_m"):
    """Ventana de edificio: marco gris, cristal azul hundido, montante y alfeizar blanco. Fachada en
    z = zw mirando a -Z."""
    g.caja(x - w / 2 - 0.09, x + w / 2 + 0.09, y - h / 2 - 0.09, y + h / 2 + 0.09, zw - 0.05, zw + 0.02, "marco_m")
    g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, zw - 0.07, zw - 0.05, k)
    if w > 1.3:
        n = int(w / 1.1)
        for i in range(1, n + 1):
            xx = x - w / 2 + i * w / (n + 1)
            g.caja(xx - 0.03, xx + 0.03, y - h / 2, y + h / 2, zw - 0.09, zw - 0.06, "marco_m")
    g.caja(x - w / 2 - 0.12, x + w / 2 + 0.12, y - h / 2 - 0.16, y - h / 2 - 0.09, zw - 0.14, zw, "casco_m")


def puerta_m(g, x, y0, zw, w=1.2, h=2.3, garaje=False):
    """Puerta con marco NARANJA: de hoja gris con ventanuco, o de garaje de lamas; luz encima."""
    g.caja(x - w / 2 - 0.18, x + w / 2 + 0.18, y0, y0 + h + 0.18, zw - 0.1, zw + 0.02, "naranja_m")
    g.caja(x - w / 2, x + w / 2, y0, y0 + h, zw - 0.12, zw - 0.09, "gris_m" if not garaje else "gris_m")
    if garaje:
        for j in range(int(h / 0.22)):
            y = y0 + 0.1 + j * 0.22
            g.caja(x - w / 2, x + w / 2, y, y + 0.05, zw - 0.14, zw - 0.12, "gris_m_osc")
    else:
        g.caja(x - w * 0.3, x + w * 0.3, y0 + h * 0.6, y0 + h * 0.85, zw - 0.135, zw - 0.12, "vidrio_m")
        g.caja(x + w / 2 - 0.2, x + w / 2 - 0.12, y0 + 1.0, y0 + 1.15, zw - 0.17, zw - 0.12, "gris_m_osc")
    g.caja(x - 0.35, x + 0.35, y0 + h + 0.3, y0 + h + 0.42, zw - 0.28, zw, "gris_m_osc")
    g.caja(x - 0.3, x + 0.3, y0 + h + 0.28, y0 + h + 0.3, zw - 0.26, zw - 0.02, "luz_m")
    g.ancla("luz", x, y0 + h + 0.1, zw - 0.8, 1.0, 0.82, 0.55, 6.0)


def toldo_rayas(g, x, y, zw, w, sale, k1, k2="lona_m_blanca", flecos=True):
    """Toldo de rayas sobre un escaparate: inclinado hacia fuera (-Z), con festones."""
    n = max(4, int(w / 0.5))
    for i in range(n):
        x0 = x - w / 2 + i * w / n
        x1 = x0 + w / n
        k = k1 if i % 2 == 0 else k2
        g.hexa([(x0, y, zw), (x1, y, zw), (x1, y - 0.55, zw - sale), (x0, y - 0.55, zw - sale),
                (x0, y + 0.05, zw), (x1, y + 0.05, zw), (x1, y - 0.5, zw - sale), (x0, y - 0.5, zw - sale)], k)
        if flecos:
            g.hexa([(x0, y - 0.55, zw - sale), (x1, y - 0.55, zw - sale), (x1, y - 0.55, zw - sale + 0.03), (x0, y - 0.55, zw - sale + 0.03),
                    (x0 + 0.05, y - 0.85, zw - sale - 0.01), (x1 - 0.05, y - 0.85, zw - sale - 0.01),
                    (x1 - 0.05, y - 0.85, zw - sale + 0.02), (x0 + 0.05, y - 0.85, zw - sale + 0.02)], k)
    for s in (-1, 1):
        g.tubo((x + s * w / 2, y, zw), (x + s * w / 2, y - 0.55, zw - sale), 0.025, "gris_m_osc", lados=4)


def aire(g, x, y, z, giro=0):
    """Aparato de aire de azotea: caja gris con rejillas y el VENTILADOR arriba (laminas 10-12)."""
    g.push(x, y, z, giro)
    g.caja(-0.65, 0.65, 0.0, 0.75, -0.5, 0.5, "gris_m")
    g.caja(-0.67, 0.67, 0.0, 0.08, -0.52, 0.52, "gris_m_osc")
    for j in range(4):
        yy = 0.18 + j * 0.13
        g.caja(-0.55, 0.55, yy, yy + 0.05, -0.53, -0.5, "gris_m_osc")
    g.cil(0.0, 0.75, 0.0, 0.42, 0.42, 0.04, "gris_m_osc", lados=14)
    g.cil(0.0, 0.79, 0.0, 0.4, 0.4, 0.01, "negro_m", lados=14)
    for k in range(3):
        t = k * 2 * PI / 3 + 0.4
        g.tubo((0.0, 0.81, 0.0), (math.cos(t) * 0.36, 0.81, math.sin(t) * 0.36), 0.05, "gris_m", lados=4)
    g.cil(0.0, 0.8, 0.0, 0.08, 0.08, 0.04, "gris_m", lados=8)
    g.pop()


def antena(g, x, y, z, h=3.0):
    g.cil(x, y, z, 0.06, 0.03, h, "gris_m", lados=5)
    g.caja(x - 0.4, x + 0.4, y + h * 0.6, y + h * 0.6 + 0.04, z - 0.02, z + 0.02, "gris_m")
    g.caja(x - 0.25, x + 0.25, y + h * 0.8, y + h * 0.8 + 0.04, z - 0.02, z + 0.02, "gris_m")
    g.cil(x, y + h, z, 0.07, 0.07, 0.1, "luz_roja_m", lados=6)


def rotulo(g, x, y, zw, w, h, k, a):
    """Cartel luminoso de tienda (laminas 7-12): panel oscuro con rayas de «letras» de neon."""
    g.caja(x - w / 2, x + w / 2, y - h / 2, y + h / 2, zw - 0.12, zw, "gris_m_osc")
    n = max(3, int(w / 0.3))
    for i in range(n):
        if a.random() < 0.22:
            continue
        xx = x - w / 2 + 0.15 + i * (w - 0.3) / n
        hh = h * a.uniform(0.3, 0.55)
        g.caja(xx, xx + (w - 0.3) / n * 0.7, y - hh / 2, y + hh / 2, zw - 0.14, zw - 0.12, k)


def bloque(g, x0, x1, z0, z1, y0, y1, r=0.5, k="casco_m"):
    """Volumen de esquinas redondas (en planta) entre y0 e y1."""
    L, W = x1 - x0, z1 - z0
    pts = rect_redondo((x0 + x1) / 2, (z0 + z1) / 2, L, W, r)
    g.poligono(pts, y0, y1, k)
    g.solido(x0, x1, y0, y1, z0, z1)


def cornisa(g, x0, x1, z0, z1, y, r=0.5, k="naranja_m", alto=0.42, sale=0.12):
    pts = rect_redondo((x0 + x1) / 2, (z0 + z1) / 2, x1 - x0 + 2 * sale, z1 - z0 + 2 * sale, r + sale)
    g.poligono(pts, y, y + alto, k)


def caras(x0, x1, z0, z1):
    """Las cuatro fachadas de una caja: (marco push (ox, oz, lado), ancho, z de la fachada) con el
    frente (-Z) primero."""
    cx, cz = (x0 + x1) / 2, (z0 + z1) / 2
    L, W = x1 - x0, z1 - z0
    return [((cx, cz, 0), L, -W / 2), ((cx, cz, 1), W, -L / 2), ((cx, cz, 2), L, -W / 2), ((cx, cz, 3), W, -L / 2)]


def ventanas_corridas(g, x0, x1, z0, z1, y, alto, a, saltar=(), solo=None, r=0.5):
    """Una hilera de ventanas azules por cada fachada de la caja (dejando sitio en `saltar`, x del frente)."""
    for idx, ((cx, cz, lado), ancho, zw) in enumerate(caras(x0, x1, z0, z1)):
        if solo is not None and idx not in solo:
            continue
        g.push(cx, 0.0, cz, lado)
        util = ancho - 2 * r - 0.6
        if util > 0.9:
            n = max(1, int(util / 2.2))
            paso = util / n
            for i in range(n):
                x = -util / 2 + (i + 0.5) * paso
                if idx == 0 and any(abs(x + cx - s) < 1.3 for s in saltar):
                    continue
                ventana_m(g, x, y, zw, paso - 0.5, alto)
        g.pop()


def azotea(g, x0, x1, z0, z1, y, a, que=("aire", "aire", "antena", "respiradero")):
    """Lo de encima de una azotea: pretil blanco con la cornisa naranja ya puesta, aparatos de aire,
    respiraderos, antena, a veces placas o parabolica."""
    L, W = x1 - x0, z1 - z0
    g.caja(x0 + 0.3, x1 - 0.3, y, y + 0.05, z0 + 0.3, z1 - 0.3, "cubierta_m_clara")
    usados = []
    for q in que:
        for _ in range(12):
            x = a.uniform(x0 + 1.0, x1 - 1.0)
            z = a.uniform(z0 + 1.0, z1 - 1.0)
            if all(abs(x - u[0]) > 1.6 or abs(z - u[1]) > 1.3 for u in usados):
                break
        usados.append((x, z))
        if q == "aire":
            aire(g, x, y, z, a.randint(0, 3))
        elif q == "antena":
            antena(g, x, y, z, a.uniform(2.2, 3.6))
        elif q == "respiradero":
            g.cil(x, y, z, 0.25, 0.25, 0.6, "gris_m", lados=8)
            g.cil(x, y + 0.6, z, 0.34, 0.12, 0.18, "gris_m_osc", lados=8)
            g.ancla("humo", x, y + 0.85, z)
        elif q == "placas":
            placa_solar(g, x, y, z, min(3.0, L - 2.4), 1.6, 0.35)
        elif q == "parabolica":
            g.cil(x, y, z, 0.07, 0.07, 0.7, "gris_m", lados=6)
            plato(g, (x, y + 1.0, z), (0.3, 0.6, -0.7), 0.7, 0.2, "casco_m", lados=14, anillos=3)
        elif q == "deposito":
            g.cil(x, y, z, 0.7, 0.7, 1.4, "casco_m", lados=12)
            g.cil(x, y + 1.4, z, 0.72, 0.2, 0.3, "naranja_m", lados=12)


def casa_a(nombre, semilla, L=8.0, W=6.4, pisos=2):
    """Edificio de dos plantas (laminas 10-12): caja blanca de esquinas redondas, zocalo oscuro, la
    franja NARANJA del forjado y la cornisa naranja, ventanas azules corridas, puerta con marquesina
    y aparatos de aire en la azotea; bajante y caja electrica en un costado."""
    g = G(semilla)
    a = g.azar
    hp = 3.3
    H = hp * pisos
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    bloque(g, x0, x1, z0, z1, 0.0, H + 0.5)
    g.poligono(rect_redondo(0, 0, L + 0.06, W + 0.06, 0.53), 0.0, 0.3, "gris_m_osc")
    for p in range(1, pisos):
        g.poligono(rect_redondo(0, 0, L + 0.08, W + 0.08, 0.54), hp * p - 0.12, hp * p + 0.12, "naranja_m")
    cornisa(g, x0, x1, z0, z1, H + 0.2)
    g.poligono(rect_redondo(0, 0, L - 0.4, W - 0.4, 0.3), H + 0.62, H + 0.66, "casco_m")
    px = -L / 2 + 1.8
    puerta_m(g, px, 0.0, z0)
    toldo_rayas(g, px, 2.95, z0, 2.0, 0.9, a.choice(LONAS))
    for p in range(pisos):
        ventanas_corridas(g, x0, x1, z0, z1, hp * p + 1.75, 1.05, a, saltar=(px,) if p == 0 else ())
    azotea(g, x0, x1, z0, z1, H + 0.5, a, ("aire", "aire", "antena", "respiradero"))
    # bajante y caja electrica en +X
    g.tubo((x1 + 0.12, H + 0.3, 1.0), (x1 + 0.12, 0.05, 1.0), 0.07, "gris_m", lados=6)
    g.caja(x1, x1 + 0.15, 1.0, 1.7, -1.0, -0.4, "gris_m")
    g.caja(x1 + 0.15, x1 + 0.16, 1.5, 1.6, -0.8, -0.6, "luz_verde_m")
    g.ancla("puerta", px, 0.0, z0 - 1.0, 0)
    g.ancla("cable", x0 + 0.4, H, z0)
    g.ancla("cable", x1 - 0.4, H, z0)
    return g.objeto(nombre, (L + 0.6, W + 2.0), H + 4.5, bisel=0.12)


def casa_b(nombre, semilla):
    """Edificio escalonado (laminas 11, 12, 15): planta baja ancha con escaparate y toldo de rayas, y
    una segunda planta en la mitad izquierda; la otra mitad es una TERRAZA con barandilla, mesa y
    sombrilla. Placas solares arriba."""
    g = G(semilla)
    a = g.azar
    L, W = 11.0, 6.6
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    H1 = 3.6
    bloque(g, x0, x1, z0, z1, 0.0, H1)
    g.poligono(rect_redondo(0, 0, L + 0.06, W + 0.06, 0.53), 0.0, 0.3, "gris_m_osc")
    cornisa(g, x0, x1, z0, z1, H1 - 0.35, alto=0.35)
    xm = 0.2
    bloque(g, x0 + 0.3, xm, z0 + 0.3, z1 - 0.3, H1, H1 + 3.2)
    cornisa(g, x0 + 0.3, xm, z0 + 0.3, z1 - 0.3, H1 + 3.0)
    # escaparate grande a la derecha y puerta a la izquierda
    g.caja(1.0, 4.6, 0.45, 2.7, z0 - 0.05, z0 + 0.02, "marco_m")
    g.caja(1.1, 4.5, 0.55, 2.6, z0 - 0.07, z0 - 0.05, "vidrio_m")
    for xx in (2.3, 3.4):
        g.caja(xx - 0.04, xx + 0.04, 0.55, 2.6, z0 - 0.1, z0 - 0.06, "marco_m")
    toldo_rayas(g, 2.8, 3.25, z0, 4.2, 1.2, a.choice(LONAS))
    rotulo(g, 2.8, 3.35 + 0.0, z0 - 0.05, 2.8, 0.0001, "neon_verde", a) if False else None
    puerta_m(g, -1.6, 0.0, z0)
    ventanas_corridas(g, x0 + 0.3, xm, z0 + 0.3, z1 - 0.3, H1 + 1.7, 1.0, a)
    ventanas_corridas(g, x0, x1, z0, z1, 1.7, 1.0, a, solo=(1, 2, 3))
    # terraza
    g.caja(xm, x1 - 0.3, H1, H1 + 0.06, z0 + 0.3, z1 - 0.3, "tabla_m")
    for (xa, xb, za, zb) in ((xm, x1 - 0.3, z0 + 0.25, z0 + 0.35), (xm, x1 - 0.3, z1 - 0.35, z1 - 0.25), (x1 - 0.35, x1 - 0.25, z0 + 0.3, z1 - 0.3)):
        g.caja(xa, xb, H1 + 0.95, H1 + 1.03, za, zb, "naranja_m")
        g.caja(xa, xb, H1 + 0.45, H1 + 0.5, za, zb, "casco_m")
    for xx in (xm + 0.2, (xm + x1) / 2, x1 - 0.4):
        for zz in (z0 + 0.3, z1 - 0.3):
            g.caja(xx - 0.04, xx + 0.04, H1, H1 + 1.0, zz - 0.04, zz + 0.04, "casco_m")
    mx = (xm + x1) / 2
    g.cil(mx, H1, 0.4, 0.5, 0.5, 0.04, "casco_m", lados=10)
    g.cil(mx, H1 + 0.04, 0.4, 0.05, 0.05, 0.72, "gris_m", lados=6)
    g.cil(mx, H1 + 0.74, 0.4, 0.55, 0.55, 0.04, "casco_m", lados=12)
    g.cil(mx, H1 + 0.04, 0.4, 0.04, 0.04, 2.2, "gris_m", lados=5)
    k = a.choice(LONAS)
    g.cil(mx, H1 + 2.0, 0.4, 1.4, 0.05, 0.45, k, lados=8)
    for s in (-1, 1):
        g.caja(mx + s * 0.9 - 0.2, mx + s * 0.9 + 0.2, H1 + 0.06, H1 + 0.46, 0.2, 0.6, "naranja_m")
    # placas solares en lo alto
    placa_solar(g, (x0 + xm) / 2, H1 + 3.2, 0.0, 3.6, 1.6, 0.35)
    aire(g, (x0 + xm) / 2 + 1.2, H1 + 3.2, z1 - 1.1, 1)
    antena(g, x0 + 0.9, H1 + 3.2, z1 - 0.9, 2.6)
    g.ancla("puerta", -1.6, 0.0, z0 - 1.0, 0)
    g.ancla("puestero", 2.8, 0.0, z0 - 0.6)
    g.ancla("cable", x0 + 0.4, H1 + 3.0, z0 + 0.3)
    g.ancla("cable", x1 - 0.4, H1, z0)
    return g.objeto(nombre, (L + 0.6, W + 2.6), H1 + 6.0, bisel=0.12)


def casa_c(nombre, semilla):
    """Modulo redondo con cupula naranja (laminas 9-12): tambor blanco con ojos de buey, franja naranja,
    cupula de gajos con una claraboya y una antena; la puerta con su porche."""
    g = G(semilla)
    a = g.azar
    R, H = 4.0, 3.8
    n = 24
    g.poligono(contorno(n, R), 0.0, H, "casco_m")
    g.poligono(contorno(n, R + 0.03), 0.0, 0.3, "gris_m_osc")
    g.poligono(contorno(n, R + 0.05), H - 1.0, H - 0.72, "naranja_m")
    g.solido(-R * 0.75, R * 0.75, 0.0, H, -R * 0.75, R * 0.75)
    # ojos de buey alrededor (dejando la puerta en -Z)
    for j in range(10):
        t = 2 * PI * j / 10 + PI / 10
        if abs(math.atan2(math.sin(t + PI / 2), math.cos(t + PI / 2))) < 0.45:
            continue
        x, z = math.cos(t) * R, math.sin(t) * R
        g.push(x, 0, z, 0)
        g.pop()
        # placa redonda girada hacia fuera
        pts = [(math.cos(2 * PI * i / 12) * 0.42, 1.9 + math.sin(2 * PI * i / 12) * 0.42) for i in range(12)]
        for (rr, yy, k) in ((0.0, 0.0, "marco_m"),):
            pass
        cx, cz = math.cos(t) * (R + 0.02), math.sin(t) * (R + 0.02)
        ang = t + PI / 2
        caja_rot(g, cx, cz, ang, 0.9, 0.08, 1.45, 2.35, "marco_m")
        cx, cz = math.cos(t) * (R + 0.07), math.sin(t) * (R + 0.07)
        caja_rot(g, cx, cz, ang, 0.66, 0.04, 1.58, 2.22, "vidrio_m")
    # cupula de gajos
    anillos = [(R + 0.1, H), (R * 0.93, H + 1.0), (R * 0.75, H + 1.9), (R * 0.48, H + 2.55), (R * 0.2, H + 2.85)]
    for i in range(len(anillos) - 1):
        (r0, y0), (r1, y1) = anillos[i], anillos[i + 1]
        for j in range(n):
            t0, t1 = 2 * PI * j / n, 2 * PI * (j + 1) / n
            k = "naranja_m" if (j // 3) % 2 == 0 else "casco_m"
            q = [(math.cos(t0) * r0, y0, math.sin(t0) * r0), (math.cos(t1) * r0, y0, math.sin(t1) * r0),
                 (math.cos(t1) * r1, y1, math.sin(t1) * r1), (math.cos(t0) * r1, y1, math.sin(t0) * r1)]
            qi = [(x * 0.97, y - 0.06, z * 0.97) for (x, y, z) in q]
            g.hexa(qi + q, k)
    g.cil(0.0, H + 2.85, 0.0, R * 0.22, R * 0.18, 0.25, "vidrio_m", lados=12)
    antena(g, 1.5, H + 1.9, 1.2, 2.4)
    # porche y puerta
    g.push(0, 0, -R + 0.15, 0)
    puerta_m(g, 0.0, 0.0, 0.0, w=1.2, h=2.3)
    g.caja(-1.3, 1.3, 2.9, 3.05, -1.5, 0.1, "casco_m")
    g.caja(-1.32, 1.32, 2.78, 2.9, -1.52, -1.4, "naranja_m")
    for s in (-1, 1):
        g.caja(s * 1.15 - 0.06, s * 1.15 + 0.06, 0.0, 2.9, -1.45, -1.33, "casco_m")
    g.pop()
    g.ancla("puerta", 0.0, 0.0, -R - 1.3, 0)
    g.ancla("cable", -R * 0.7, H - 0.3, -R * 0.7)
    g.ancla("cable", R * 0.7, H - 0.3, -R * 0.7)
    return g.objeto(nombre, (2 * R + 0.4, 2 * R + 1.8), H + 4.8, bisel=0.1)


def casa_d(nombre, semilla):
    """Tienda de escaparate (laminas 7-12): nave baja con el frente de cristal, toldo de rayas largo, el
    ROTULO de neon, cajas de genero fuera y aparatos en la azotea."""
    g = G(semilla)
    a = g.azar
    L, W, H = 12.0, 6.4, 4.2
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    bloque(g, x0, x1, z0, z1, 0.0, H)
    g.poligono(rect_redondo(0, 0, L + 0.06, W + 0.06, 0.53), 0.0, 0.3, "gris_m_osc")
    cornisa(g, x0, x1, z0, z1, H - 0.1, alto=0.5)
    g.caja(-L / 2 + 0.8, L / 2 - 2.6, 0.35, 2.9, z0 - 0.05, z0 + 0.02, "marco_m")
    g.caja(-L / 2 + 0.9, L / 2 - 2.7, 0.45, 2.8, z0 - 0.07, z0 - 0.05, "vidrio_m")
    n = 4
    for i in range(1, n):
        xx = -L / 2 + 0.9 + i * (L - 3.6) / n
        g.caja(xx - 0.05, xx + 0.05, 0.45, 2.8, z0 - 0.1, z0 - 0.06, "marco_m")
    puerta_m(g, L / 2 - 1.5, 0.0, z0)
    k = a.choice(LONAS)
    toldo_rayas(g, -1.0, 3.4, z0, L - 3.4, 1.4, k)
    rotulo(g, -1.0, 4.35, z0 - 0.02, 5.0, 0.6, a.choice(("neon_verde", "neon_morado", "neon_cian", "neon_rosa")), a)
    ventanas_corridas(g, x0, x1, z0, z1, 2.0, 1.0, a, solo=(1, 3))
    # genero fuera
    for i, xx in enumerate((-4.4, -2.6, -0.8)):
        g.caja(xx - 0.75, xx + 0.75, 0.0, 0.6, z0 - 1.25, z0 - 0.45, "tabla_m")
        for j in range(10):
            g.esfera(xx + a.uniform(-0.6, 0.6), 0.65, z0 - 0.85 + a.uniform(-0.3, 0.3), a.uniform(0.09, 0.12), FRUTAS[(i + semilla) % 5], lados=6, anillos=3)
    caja_madera(g, 1.6, z0 - 0.9, l=0.7, k="tabla_m_clara")
    caja_madera(g, 1.65, z0 - 0.9, y=0.7, l=0.6, giro=1, k="tabla_m_clara")
    azotea(g, x0, x1, z0, z1, H + 0.4, a, ("aire", "aire", "aire", "respiradero", "deposito"))
    g.ancla("puestero", -1.0, 0.0, z0 - 1.9)
    g.ancla("puerta", L / 2 - 1.5, 0.0, z0 - 1.0, 0)
    g.ancla("cable", x0 + 0.4, H, z0)
    g.ancla("cable", x1 - 0.4, H, z0)
    return g.objeto(nombre, (L + 0.6, W + 3.0), H + 2.5, bisel=0.12)


def torre(nombre, semilla):
    """Torre de control del puerto (laminas 10-12): vestibulo ancho, fuste de tres plantas con las
    franjas naranjas, la SALA DE CONTROL con el ventanal inclinado alrededor, y arriba el mastil de
    antenas con la luz roja y una parabolica."""
    g = G(semilla)
    a = g.azar
    bloque(g, -3.8, 3.8, -3.4, 3.4, 0.0, 3.6)
    g.poligono(rect_redondo(0, 0, 7.66, 6.86, 0.53), 0.0, 0.3, "gris_m_osc")
    cornisa(g, -3.8, 3.8, -3.4, 3.4, 3.3, alto=0.35)
    puerta_m(g, -1.2, 0.0, -3.4, w=1.6, h=2.5)
    ventanas_corridas(g, -3.8, 3.8, -3.4, 3.4, 1.8, 1.1, a, saltar=(-1.2,))
    y = 3.6
    for p in range(3):
        bloque(g, -2.5, 2.5, -2.5, 2.5, y, y + 3.0, r=0.4)
        g.poligono(rect_redondo(0, 0, 5.1, 5.1, 0.45), y + 2.75, y + 3.0, "naranja_m")
        ventanas_corridas(g, -2.5, 2.5, -2.5, 2.5, y + 1.6, 0.9, a, r=0.4)
        y += 3.0
    # sala de control: mas ancha, ventanal inclinado
    yc = y
    g.poligono(rect_redondo(0, 0, 7.0, 7.0, 0.6), yc, yc + 0.6, "casco_m")
    for lado in range(4):
        g.push(0, 0, 0, lado)
        g.hexa([(-3.3, yc + 0.6, -3.5), (3.3, yc + 0.6, -3.5), (3.3, yc + 0.6, -3.3), (-3.3, yc + 0.6, -3.3),
                (-3.5, yc + 2.6, -3.8), (3.5, yc + 2.6, -3.8), (3.5, yc + 2.6, -3.6), (-3.5, yc + 2.6, -3.6)], "vidrio_m_osc")
        for i in range(5):
            x = -3.3 + i * 6.6 / 4
            g.tubo((x, yc + 0.6, -3.5), (x * 1.06, yc + 2.6, -3.8), 0.06, "casco_m", lados=4)
        g.pop()
    g.poligono(rect_redondo(0, 0, 7.9, 7.9, 0.7), yc + 2.6, yc + 3.1, "naranja_m")
    g.poligono(rect_redondo(0, 0, 7.6, 7.6, 0.6), yc + 3.1, yc + 3.3, "casco_m")
    g.solido(-3.5, 3.5, yc, yc + 3.3, -3.5, 3.5)
    g.ancla("luz", 0.0, yc + 1.5, -4.2, 0.6, 0.85, 1.0, 9.0)
    top = yc + 3.3
    aire(g, 2.0, top, 2.0, 0)
    g.cil(-1.5, top, -1.0, 0.12, 0.08, 6.0, "gris_m", lados=6)
    for k in range(4):
        yy = top + 1.2 + k * 1.2
        g.caja(-2.2, -0.8, yy, yy + 0.05, -1.03, -0.97, "gris_m")
    g.cil(-1.5, top + 6.0, -1.0, 0.12, 0.12, 0.15, "luz_roja_m", lados=6)
    g.cil(1.5, top, -1.5, 0.08, 0.08, 0.9, "gris_m", lados=6)
    plato(g, (1.5, top + 1.3, -1.5), (0.4, 0.5, -0.7), 0.9, 0.25, "casco_m", lados=16, anillos=3)
    g.ancla("puerta", -1.2, 0.0, -4.4, 0)
    g.ancla("cable", -3.4, 3.2, -3.4)
    g.ancla("cable", 3.4, 3.2, -3.4)
    return g.objeto(nombre, (8.2, 8.2), top + 6.5, bisel=0.12)


def taller(nombre, semilla):
    """Taller-hangar (laminas 10, 12, 14): nave con el porton de lamas y su marco naranja, puerta de
    personal, ventanas altas, tuberias por fuera, un banco de trabajo y bidones."""
    g = G(semilla)
    a = g.azar
    L, W, H = 10.0, 7.4, 4.8
    x0, x1, z0, z1 = -L / 2, L / 2, -W / 2, W / 2
    bloque(g, x0, x1, z0, z1, 0.0, H)
    g.poligono(rect_redondo(0, 0, L + 0.06, W + 0.06, 0.53), 0.0, 0.3, "gris_m_osc")
    cornisa(g, x0, x1, z0, z1, H - 0.1, alto=0.45)
    puerta_m(g, -1.2, 0.0, z0, w=4.2, h=3.4, garaje=True)
    puerta_m(g, 3.2, 0.0, z0)
    for x in (-3.8, 1.8, 4.2):
        pass
    ventanas_corridas(g, x0, x1, z0, z1, 3.6, 0.7, a, solo=(1, 2, 3))
    g.tubo((x0 - 0.15, 0.3, z1 - 1.0), (x0 - 0.15, H - 0.4, z1 - 1.0), 0.14, "naranja_m", lados=8)
    g.tubo((x0 - 0.15, H - 0.4, z1 - 1.0), (x0 - 0.15, H - 0.4, z0 + 1.5), 0.14, "naranja_m", lados=8)
    g.tubo((x0 - 0.35, 0.3, z1 - 2.0), (x0 - 0.35, H - 0.9, z1 - 2.0), 0.1, "gris_m", lados=6)
    g.caja(3.9, 4.9, 0.0, 0.9, z0 - 1.2, z0 - 0.5, "gris_m_osc")
    g.caja(3.85, 4.95, 0.9, 0.98, z0 - 1.25, z0 - 0.45, "tabla_m")
    barril(g, -4.3, z0 - 0.8, h=1.0, r=0.36, k="naranja_m")
    barril(g, -3.6, z0 - 0.6, h=1.0, r=0.36, k="gris_m")
    azotea(g, x0, x1, z0, z1, H + 0.35, a, ("aire", "respiradero", "placas", "antena"))
    g.ancla("puerta", 3.2, 0.0, z0 - 1.0, 0)
    g.ancla("cable", x0 + 0.4, H, z0)
    g.ancla("cable", x1 - 0.4, H, z0)
    return g.objeto(nombre, (L + 1.0, W + 2.4), H + 3.0, bisel=0.12)


# ============================================================ el mercado (laminas 1, 7-12)

def fruta_caja(g, x, z, y, w, d, k, a, n=None):
    """Caja de tablas llena de fruta (o de lo que sea) colmada."""
    g.caja(x - w / 2, x + w / 2, y, y + 0.28, z - d / 2, z + d / 2, "tabla_m_clara")
    g.caja(x - w / 2 + 0.04, x + w / 2 - 0.04, y + 0.06, y + 0.29, z - d / 2 + 0.04, z + d / 2 - 0.04, "tabla_m_osc")
    for _ in range(n or int(w * d * 30)):
        g.esfera(x + a.uniform(-w / 2 + 0.1, w / 2 - 0.1), y + 0.3 + a.uniform(0, 0.08), z + a.uniform(-d / 2 + 0.1, d / 2 - 0.1),
                 a.uniform(0.07, 0.1), k, lados=6, anillos=3)


def pez(g, x, y, z, ang, L, k):
    """Pez low-poly tumbado (cuerpo de rombo y cola)."""
    c, s = math.cos(ang), math.sin(ang)
    P = lambda u, v, h: (x + u * c - v * s, y + h, z + u * s + v * c)
    g.hexa([P(-L * 0.35, -0.05, 0.0), P(L * 0.35, -0.05, 0.0), P(L * 0.35, 0.05, 0.0), P(-L * 0.35, 0.05, 0.0),
            P(-L * 0.3, -0.09, 0.09), P(L * 0.3, -0.09, 0.09), P(L * 0.3, 0.09, 0.09), P(-L * 0.3, 0.09, 0.09)], k)
    g.hexa([P(L * 0.33, -0.02, 0.02), P(L * 0.5, -0.12, 0.02), P(L * 0.5, 0.12, 0.02), P(L * 0.33, 0.02, 0.02),
            P(L * 0.33, -0.02, 0.06), P(L * 0.5, -0.12, 0.05), P(L * 0.5, 0.12, 0.05), P(L * 0.33, 0.02, 0.06)], "pez_osc")


def tenderete(nombre, genero, k1, k2, semilla):
    """Puesto de mercado de 3,4 x 2,2 (laminas 1, 7-12): mostrador de tablas con faldon, toldo de RAYAS
    de dos colores sobre cuatro postes, y el genero: FRUTA en cajas colmadas, PESCADO sobre hielo,
    TELAS dobladas y colgadas, o TARROS de especias. Cajas debajo, taburete y el puestero detras."""
    g = G(semilla)
    a = g.azar
    W, D = 3.2, 1.2
    g.caja(-W / 2, W / 2, 0.85, 0.93, -D / 2, D / 2, "tabla_m")
    for (x, z) in ((-W / 2 + 0.08, -D / 2 + 0.08), (W / 2 - 0.08, -D / 2 + 0.08), (-W / 2 + 0.08, D / 2 - 0.08), (W / 2 - 0.08, D / 2 - 0.08)):
        g.caja(x - 0.05, x + 0.05, 0.0, 0.85, z - 0.05, z + 0.05, "tabla_m_osc")
    g.caja(-W / 2 - 0.02, W / 2 + 0.02, 0.35, 0.92, -D / 2 - 0.03, -D / 2, k1)
    g.caja(-W / 2 + 0.05, W / 2 - 0.05, 0.3, 0.36, -D / 2 + 0.05, D / 2 - 0.05, "tabla_m_osc")
    g.solido(-W / 2, W / 2, 0.0, 0.95, -D / 2, D / 2)
    # postes y toldo a rayas, inclinado hacia delante
    for (x, z, h) in ((-W / 2 - 0.1, -0.95, 2.35), (W / 2 + 0.1, -0.95, 2.35), (-W / 2 - 0.1, 0.95, 2.75), (W / 2 + 0.1, 0.95, 2.75)):
        g.tubo((x, 0.0, z), (x, h, z), 0.045, "tabla_m_osc", lados=5)
    n = 8
    for i in range(n):
        x0 = -W / 2 - 0.25 + i * (W + 0.5) / n
        x1 = x0 + (W + 0.5) / n
        k = k1 if i % 2 == 0 else k2
        g.hexa([(x0, 2.75, 1.1), (x1, 2.75, 1.1), (x1, 2.3, -1.15), (x0, 2.3, -1.15),
                (x0, 2.8, 1.1), (x1, 2.8, 1.1), (x1, 2.35, -1.15), (x0, 2.35, -1.15)], k)
        g.hexa([(x0, 2.3, -1.15), (x1, 2.3, -1.15), (x1, 2.3, -1.12), (x0, 2.3, -1.12),
                (x0 + 0.04, 2.0, -1.17), (x1 - 0.04, 2.0, -1.17), (x1 - 0.04, 2.0, -1.14), (x0 + 0.04, 2.0, -1.14)], k)
    # genero
    if genero == "fruta":
        for j in range(4):
            x = -1.2 + j * 0.8
            g.hexa([(x - 0.36, 0.93, -0.5), (x + 0.36, 0.93, -0.5), (x + 0.36, 0.93, 0.45), (x - 0.36, 0.93, 0.45),
                    (x - 0.36, 1.0, -0.55), (x + 0.36, 1.0, -0.55), (x + 0.36, 1.2, 0.45), (x - 0.36, 1.2, 0.45)], "tabla_m_clara")
            k = FRUTAS[(j + semilla) % 5]
            for _ in range(22):
                u = a.uniform(-0.45, 0.4)
                g.esfera(x + a.uniform(-0.3, 0.3), 1.1 + (u + 0.5) * 0.2 + a.uniform(0, 0.06), u, a.uniform(0.07, 0.1), k, lados=6, anillos=3)
            if k in ("fruta_amarilla",):
                g.tubo((x - 0.2, 1.25, 0.0), (x + 0.2, 1.3, -0.1), 0.06, "fruta_amarilla", lados=5)
        fruta_caja(g, -2.1, -0.4, 0.0, 0.7, 0.55, FRUTAS[(semilla + 2) % 5], a)
        fruta_caja(g, -2.1, -0.4, 0.3, 0.7, 0.55, FRUTAS[(semilla + 3) % 5], a)
        fruta_caja(g, 2.1, -0.2, 0.0, 0.7, 0.55, FRUTAS[(semilla + 4) % 5], a)
        g.esfera(2.1, 0.55, 0.45, 0.35, "fruta_verde", lados=8, anillos=5, achat=0.8)
    elif genero == "pescado":
        g.caja(-1.45, 1.45, 0.93, 1.03, -0.5, 0.45, "hielo_m")
        for _ in range(16):
            pez(g, a.uniform(-1.2, 1.2), 1.03, a.uniform(-0.35, 0.3), a.uniform(-0.5, 0.5), a.uniform(0.45, 0.7), a.choice(("pez", "pez", "fruta_roja", "pez_osc")))
        g.caja(-2.4, -1.7, 0.0, 0.5, -0.6, 0.0, "casco_m")
        g.caja(-2.38, -1.72, 0.5, 0.52, -0.58, -0.02, "hielo_m")
        for _ in range(4):
            pez(g, a.uniform(-2.25, -1.85), 0.52, a.uniform(-0.45, -0.15), a.uniform(0, PI), 0.45, "pez")
        for x in (-0.9, 0.0, 0.9):
            g.tubo((x, 2.5, -0.85), (x, 1.9, -0.85), 0.01, "cuerda_m", lados=3)
            pez(g, x, 1.75, -0.85, PI / 2, 0.5, "pez_osc")
        g.cil(2.05, 0.0, -0.3, 0.3, 0.26, 0.6, "lona_m_azul", lados=10)
    elif genero == "telas":
        for j in range(5):
            for h in range(3):
                g.caja(-1.35 + j * 0.56, -0.9 + j * 0.56, 0.93 + h * 0.1, 1.03 + h * 0.1, -0.4, 0.3, a.choice(LONAS))
        for j, x in enumerate((-1.2, -0.4, 0.4, 1.2)):
            k = LONAS[(j + semilla) % len(LONAS)]
            g.caja(x - 0.3, x + 0.3, 1.25, 2.3, 0.88, 0.92, k)
            for b in range(4):
                g.caja(x - 0.3, x + 0.3, 1.35 + b * 0.25, 1.4 + b * 0.25, 0.86, 0.88, "lona_m_blanca" if b % 2 else LONAS[(j + 3) % len(LONAS)])
        g.cil(1.9, 0.0, -0.3, 0.25, 0.25, 1.2, a.choice(LONAS), lados=8)
    else:  # tarros de especias
        for j in range(3):
            for i in range(6):
                x = -1.3 + i * 0.52
                z = -0.35 + j * 0.35
                k = ("especia_r", "especia_a", "especia_v")[(i + j) % 3]
                g.cil(x, 0.93 + j * 0.06, z, 0.13, 0.13, 0.28, "tarro", lados=8)
                g.cil(x, 0.93 + j * 0.06 + 0.02, z, 0.11, 0.11, 0.22, k, lados=8)
                g.cil(x, 0.93 + j * 0.06 + 0.28, z, 0.1, 0.1, 0.06, "corcho", lados=8)
        for x in (-2.0, 2.0):
            g.cil(x, 0.0, -0.3, 0.3, 0.26, 0.55, "tabla_m_clara", lados=10)
            g.esfera(x, 0.55, -0.3, 0.27, ("especia_r", "especia_a")[x > 0], lados=8, anillos=4, achat=0.5)
    caja_madera(g, -0.6, 0.05, l=0.5, giro=1, k="tabla_m_clara")
    g.cil(0.2, 0.0, 1.15, 0.2, 0.18, 0.5, "tabla_m_osc", lados=8)
    g.ancla("puestero", 0.2, 0.0, 0.95)
    return g.objeto(nombre, (3.8, 2.6), 3.0, bisel=0.0)


def carpa(nombre, k, semilla):
    """Carpa plegable de 3 x 3 (laminas 7, 8): techo a cuatro aguas de un color con el faldon festoneado,
    patas grises y una mesa con genero debajo."""
    g = G(semilla)
    a = g.azar
    S = 1.55
    for (x, z) in ((-S, -S), (S, -S), (S, S), (-S, S)):
        g.cil(x, 0.0, z, 0.05, 0.05, 2.3, "gris_m", lados=6)
    g.hexa([(-S - 0.1, 2.3, -S - 0.1), (S + 0.1, 2.3, -S - 0.1), (S + 0.1, 2.3, S + 0.1), (-S - 0.1, 2.3, S + 0.1),
            (-0.05, 3.2, -0.05), (0.05, 3.2, -0.05), (0.05, 3.2, 0.05), (-0.05, 3.2, 0.05)], k)
    for lado in range(4):
        g.push(0, 0, 0, lado)
        for i in range(5):
            x0 = -S - 0.1 + i * (2 * S + 0.2) / 5
            x1 = x0 + (2 * S + 0.2) / 5
            g.hexa([(x0, 2.3, -S - 0.1), (x1, 2.3, -S - 0.1), (x1, 2.3, -S - 0.07), (x0, 2.3, -S - 0.07),
                    (x0 + 0.05, 2.0, -S - 0.11), (x1 - 0.05, 2.0, -S - 0.11), (x1 - 0.05, 2.0, -S - 0.08), (x0 + 0.05, 2.0, -S - 0.08)], k)
        g.pop()
    g.caja(-1.2, 1.2, 0.8, 0.86, -0.5, 0.5, "lona_m_blanca")
    g.caja(-1.15, 1.15, 0.0, 0.8, -0.45, 0.45, "gris_m_osc")
    g.solido(-1.2, 1.2, 0.0, 0.86, -0.5, 0.5)
    for j in range(3):
        fruta_caja(g, -0.75 + j * 0.75, 0.0, 0.86, 0.62, 0.7, FRUTAS[(semilla + j) % 5], a)
    caja_madera(g, 1.0, 1.0, l=0.5, k="tabla_m_clara")
    g.ancla("puestero", 0.0, 0.0, 0.85)
    return g.objeto(nombre, (3.4, 3.4), 3.25, bisel=0.0)


def terraza(nombre, semilla):
    """Mesa de terraza con sombrilla de rayas y cuatro sillas naranjas (laminas 13, 15)."""
    g = G(semilla)
    a = g.azar
    g.cil(0.0, 0.0, 0.0, 0.3, 0.3, 0.05, "gris_m_osc", lados=8)
    g.cil(0.0, 0.05, 0.0, 0.05, 0.05, 0.7, "gris_m", lados=6)
    g.cil(0.0, 0.75, 0.0, 0.6, 0.6, 0.04, "casco_m", lados=12)
    g.cil(0.0, 0.79, 0.0, 0.035, 0.035, 1.6, "gris_m", lados=5)
    k = a.choice(LONAS)
    n = 10
    for j in range(n):
        t0, t1 = 2 * PI * j / n, 2 * PI * (j + 1) / n
        kk = k if j % 2 == 0 else "lona_m_blanca"
        g.hexa([(math.cos(t0) * 1.5, 2.0, math.sin(t0) * 1.5), (math.cos(t1) * 1.5, 2.0, math.sin(t1) * 1.5), (0.02, 2.45, 0.0), (-0.02, 2.45, 0.0),
                (math.cos(t0) * 1.5, 2.04, math.sin(t0) * 1.5), (math.cos(t1) * 1.5, 2.04, math.sin(t1) * 1.5), (0.02, 2.49, 0.0), (-0.02, 2.49, 0.0)], kk)
    for q in range(4):
        t = q * PI / 2 + PI / 4
        x, z = math.cos(t) * 0.95, math.sin(t) * 0.95
        caja_rot(g, x, z, t, 0.45, 0.45, 0.42, 0.48, "naranja_m")
        cx, cz = math.cos(t) * 1.17, math.sin(t) * 1.17
        caja_rot(g, cx, cz, t + PI / 2, 0.45, 0.05, 0.48, 0.9, "naranja_m")
        for (u, v) in ((-0.18, -0.18), (0.18, -0.18), (0.18, 0.18), (-0.18, 0.18)):
            px, pz = rot2(u, v, t)
            g.cil(x + px, 0.0, z + pz, 0.025, 0.025, 0.42, "gris_m", lados=4)
    g.solido(-0.6, 0.6, 0.0, 0.8, -0.6, 0.6)
    return g.objeto(nombre, (2.6, 2.6), 2.5, bisel=0.0)


# ============================================================ el puerto (laminas 4, 8-12)

def contenedor_en(g, x, y, z, k, largo=6.0, eje="x"):
    """Contenedor corrugado (6 o 12 m) con su marco oscuro y las puertas en una testa."""
    W, H = 2.44, 2.6
    L = largo
    if eje == "x":
        X0, X1, Z0, Z1 = x - L / 2, x + L / 2, z - W / 2, z + W / 2
    else:
        X0, X1, Z0, Z1 = x - W / 2, x + W / 2, z - L / 2, z + L / 2
    g.caja(X0, X1, y + 0.02, y + H - 0.03, Z0, Z1, k)
    g.solido(X0, X1, y, y + H, Z0, Z1)
    n = int(L / 0.42)
    for i in range(n):
        t = (i + 0.5) / n
        if eje == "x":
            xx = X0 + 0.1 + t * (L - 0.2)
            for zz in (Z0 - 0.03, Z1 - 0.0):
                g.caja(xx - 0.05, xx + 0.05, y + 0.12, y + H - 0.12, zz, zz + 0.03, k)
        else:
            zz = Z0 + 0.1 + t * (L - 0.2)
            for xx in (X0 - 0.03, X1 - 0.0):
                g.caja(xx, xx + 0.03, y + 0.12, y + H - 0.12, zz - 0.05, zz + 0.05, k)
    g.caja(X0 - 0.03, X1 + 0.03, y + H - 0.12, y + H, Z0 - 0.03, Z1 + 0.03, "gris_m_osc")
    g.caja(X0 - 0.03, X1 + 0.03, y, y + 0.12, Z0 - 0.03, Z1 + 0.03, "gris_m_osc")
    if eje == "x":
        for s in (-1, 1):
            g.caja(X1, X1 + 0.03, y + 0.12, y + H - 0.12, z + s * 0.05, z + s * W / 2, k)
            for zz in (0.35, 0.85):
                g.caja(X1 + 0.03, X1 + 0.06, y + 0.2, y + H - 0.2, z + s * zz - 0.03, z + s * zz + 0.03, "gris_m")
    else:
        for s in (-1, 1):
            g.caja(x + s * 0.05, x + s * W / 2, y + 0.12, y + H - 0.12, Z0 - 0.03, Z0, k)


CONT = ("cont_naranja", "cont_blanco", "cont_gris", "cont_naranja", "cont_blanco", "cont_rojo", "cont_verde")


def pila(nombre, semilla, filas, cols, alto, largo=6.0):
    """Pila de contenedores (laminas 4, 10, 12): `filas` en z x `cols` en x x hasta `alto`, de colores
    revueltos y alturas desiguales."""
    g = G(semilla)
    a = g.azar
    W = 2.6
    for i in range(cols):
        for j in range(filas):
            h = a.randint(max(1, alto - 1), alto)
            for k in range(h):
                contenedor_en(g, (i - (cols - 1) / 2) * (largo + 0.3), k * 2.62, (j - (filas - 1) / 2) * W, a.choice(CONT), largo)
    return g.objeto(nombre, (cols * (largo + 0.3) + 0.4, filas * W + 0.4), alto * 2.62, bisel=0.0)


def contenedor_suelto(nombre, k, semilla):
    g = G(semilla)
    contenedor_en(g, 0.0, 0.0, 0.0, k, 6.0)
    return g.objeto(nombre, (6.4, 2.6), 2.6, bisel=0.0)


def grua_pluma(nombre, k_cont, semilla, giro=0.0):
    """Grua de columna (laminas 8, 9, 12): fuste blanco con anillos naranjas, la cabina giratoria, una
    PLUMA blanca y naranja en cajon con el tirante, el contrapeso, y un CONTENEDOR colgando del gancho
    sobre el agua (-Z)."""
    g = G(semilla)
    a = g.azar
    H = 13.0
    g.cil(0.0, 0.0, 0.0, 1.6, 1.6, 0.6, "gris_m_osc", lados=12, solido=True)
    g.cil(0.0, 0.6, 0.0, 0.85, 0.75, H - 0.6, "casco_m", lados=14, solido=True)
    for y in (2.0, 2.4, H - 2.0):
        g.cil(0.0, y, 0.0, 0.9, 0.88, 0.32, "naranja_m", lados=14)
    g.caja(-1.4, 1.4, H, H + 2.2, -1.2, 1.6, "casco_m")
    g.caja(-1.42, 1.42, H + 1.6, H + 2.2, -1.22, 1.62, "naranja_m")
    g.caja(-1.0, 0.6, H + 0.6, H + 1.5, -1.23, -1.2, "vidrio_m_osc")
    g.caja(-1.6, 1.6, H + 2.2, H + 2.4, -1.4, 1.8, "gris_m_osc")
    # contrapeso atras (+Z)
    g.caja(-1.1, 1.1, H + 0.4, H + 2.2, 1.6, 3.6, "naranja_m")
    # pluma: cajon que sube hacia -Z
    L = 15.0
    inc = 0.32
    cz, cy = -1.0, H + 1.8
    ez, ey = cz - L * math.cos(inc), cy + L * math.sin(inc)
    for (dy, k) in ((0.0, "casco_m"), (0.55, "naranja_m")):
        g.hexa([(-0.45, cy + dy - 0.35, cz), (0.45, cy + dy - 0.35, cz), (0.45, cy + dy - 0.35, ez), (-0.45, cy + dy - 0.35, ez),
                (-0.45, cy + dy + 0.2, cz), (0.45, cy + dy + 0.2, cz), (0.45, cy + dy + 0.2, ez), (-0.45, cy + dy + 0.2, ez)], k) if False else None
    # (el cajon, por tramos inclinados)
    n = 6
    for i in range(n):
        z0 = cz - L * math.cos(inc) * i / n
        z1 = cz - L * math.cos(inc) * (i + 1) / n
        y0 = cy + L * math.sin(inc) * i / n
        y1 = cy + L * math.sin(inc) * (i + 1) / n
        w = 0.55 - 0.15 * i / n
        k = "naranja_m" if i % 2 else "casco_m"
        g.hexa([(-w, y0 - 0.45, z0), (w, y0 - 0.45, z0), (w, y1 - 0.45, z1), (-w, y1 - 0.45, z1),
                (-w, y0 + 0.45, z0), (w, y0 + 0.45, z0), (w, y1 + 0.45, z1), (-w, y1 + 0.45, z1)], k)
    g.tubo((0.0, H + 2.4, 0.5), (0.0, H + 5.0, 0.2), 0.12, "gris_m", lados=6)
    g.tubo((0.0, H + 5.0, 0.2), (0.0, ey + 0.4, ez + 0.3), 0.04, "gris_m_osc", lados=4)
    g.tubo((0.0, H + 5.0, 0.2), (0.0, H + 2.3, 3.4), 0.04, "gris_m_osc", lados=4)
    g.cil(0.0, ey + 0.4, ez, 0.12, 0.12, 0.15, "luz_roja_m", lados=6)
    # cable, gancho y el contenedor colgando
    yc = 5.5
    for s in (-1, 1):
        g.tubo((s * 0.1, ey - 0.45, ez + 0.3), (s * 0.1, yc + 4.0, ez + 0.3), 0.02, "gris_m_osc", lados=3)
    g.caja(-0.4, 0.4, yc + 3.6, yc + 4.0, ez - 0.1, ez + 0.7, "amarillo_m")
    for (x, z) in ((-2.6, ez - 0.9), (2.6, ez - 0.9), (2.6, ez + 1.5), (-2.6, ez + 1.5)):
        g.tubo((0.0, yc + 3.6, ez + 0.3), (x, yc + 2.62, z), 0.015, "gris_m_osc", lados=3)
    contenedor_en(g, 0.0, yc, ez + 0.3, k_cont, 6.0)
    g.ancla("luz", 0.0, H + 0.5, -1.6, 1.0, 0.82, 0.55, 8.0)
    return g.objeto(nombre, (3.4, 3.4), ey + 1.0, bisel=0.0)


def grua_portico(nombre, semilla):
    """Grua de portico AMARILLA del muelle de contenedores (lamina 10): dos patas en A sobre carriles,
    la viga alta que sale sobre el agua por -Z, el carro con el spreader y un contenedor, la cabina y
    escaleras. Los carriles van en x = +-5."""
    g = G(semilla)
    a = g.azar
    H = 16.0
    for s in (-1, 1):
        x = s * 5.0
        for z in (-3.5, 3.5):
            g.caja(x - 0.6, x + 0.6, 0.0, 0.7, z - 0.9, z + 0.9, "amarillo_m_osc")
            for w in (-0.45, 0.45):
                g.cil(x + w, 0.15, z, 0.3, 0.3, 0.25, "gris_m_osc", lados=8) if False else None
        # patas en A
        for z in (-3.5, 3.5):
            g.tubo((x, 0.7, z), (x, H, z * 0.25), 0.35, "amarillo_m", lados=6)
        g.caja(x - 0.35, x + 0.35, 0.5, 0.95, -4.0, 4.0, "amarillo_m")
        g.caja(x - 0.3, x + 0.3, H * 0.45, H * 0.45 + 0.5, -2.2, 2.2, "amarillo_m")
        g.tubo((x, 0.95, -3.0), (x, H * 0.45, 1.8), 0.12, "amarillo_m_osc", lados=4)
        g.tubo((x, 0.95, 3.0), (x, H * 0.45, -1.8), 0.12, "amarillo_m_osc", lados=4)
        g.solido(x - 0.6, x + 0.6, 0.0, H, -4.0, 4.0)
    # viga y pluma sobre el agua
    for s in (-1, 1):
        g.caja(s * 5.0 - 0.45, s * 5.0 + 0.45, H, H + 1.2, -18.0, 7.0, "amarillo_m")
        for i in range(12):
            z0 = -18.0 + i * 25.0 / 12
            g.tubo((s * 5.0, H + 1.2, z0), (s * 5.0, H + 2.4, z0 + 25.0 / 24), 0.08, "amarillo_m_osc", lados=4)
            g.tubo((s * 5.0, H + 2.4, z0 + 25.0 / 24), (s * 5.0, H + 1.2, z0 + 25.0 / 12), 0.08, "amarillo_m_osc", lados=4)
        g.caja(s * 5.0 - 0.15, s * 5.0 + 0.15, H + 2.3, H + 2.5, -18.0, 7.0, "amarillo_m")
    for z in (-18.0, -9.0, 0.0, 7.0):
        g.caja(-5.4, 5.4, H + 0.3, H + 0.9, z - 0.3, z + 0.3, "amarillo_m")
    g.caja(-3.0, 3.0, H + 1.2, H + 3.6, 3.6, 7.0, "casco_m")
    g.caja(-3.02, 3.02, H + 3.2, H + 3.6, 3.58, 7.02, "naranja_m")
    # carro, cabina y spreader con contenedor
    zc = -8.0
    g.caja(-5.6, 5.6, H - 0.9, H, zc - 1.2, zc + 1.2, "gris_m_osc")
    g.caja(-1.2, 1.2, H - 2.6, H - 0.9, zc - 1.0, zc + 1.0, "casco_m")
    g.caja(-1.0, 1.0, H - 2.3, H - 1.2, zc - 1.02, zc - 1.0, "vidrio_m_osc")
    yc = 6.0
    for (x, z) in ((-2.5, zc - 0.8), (2.5, zc - 0.8), (2.5, zc + 0.8), (-2.5, zc + 0.8)):
        g.tubo((x * 0.4, H - 0.9, z), (x, yc + 3.0, z), 0.025, "gris_m_osc", lados=3)
    g.caja(-3.1, 3.1, yc + 2.62, yc + 3.0, zc - 1.25, zc + 1.25, "amarillo_m_osc")
    contenedor_en(g, 0.0, yc, zc, a.choice(CONT), 6.0)
    # escalera de subida
    for k in range(10):
        y = k * 1.5
        g.caja(5.8, 6.6, y + 1.3, y + 1.38, -1.5 + (k % 2) * 1.6, -0.4 + (k % 2) * 1.6, "gris_m")
    g.ancla("luz", 0.0, H - 1.0, zc, 1.0, 0.85, 0.6, 14.0)
    g.cil(-5.0, H + 2.5, -18.0, 0.12, 0.12, 0.15, "luz_roja_m", lados=6)
    g.cil(5.0, H + 2.5, -18.0, 0.12, 0.12, 0.15, "luz_roja_m", lados=6)
    return g.objeto(nombre, (12.4, 9.0), H + 3.8, bisel=0.0)


def grua_torre(nombre, semilla):
    """Grua torre AMARILLA de celosia (lamina 10): torre, cabina, flecha larga con el carro y el gancho
    con una carga de cajas, contraflecha con contrapeso."""
    g = G(semilla)
    a = g.azar
    H = 18.0
    g.caja(-1.6, 1.6, 0.0, 0.8, -1.6, 1.6, "gris_m_osc", solido=True)
    for (x, z) in ((-0.7, -0.7), (0.7, -0.7), (0.7, 0.7), (-0.7, 0.7)):
        g.caja(x - 0.09, x + 0.09, 0.8, H, z - 0.09, z + 0.09, "amarillo_m")
    for k in range(int((H - 0.8) / 1.4)):
        y = 0.8 + k * 1.4
        for lado in range(4):
            g.push(0, 0, 0, lado)
            g.tubo((-0.7, y, -0.7), (0.7, y + 1.4, -0.7), 0.045, "amarillo_m_osc", lados=4)
            g.pop()
    g.solido(-0.8, 0.8, 0.0, H, -0.8, 0.8)
    g.caja(-1.0, 1.0, H, H + 1.6, -1.0, 1.0, "amarillo_m")
    g.caja(-0.95, 0.4, H + 0.4, H + 1.4, -1.02, -1.0, "vidrio_m_osc")
    g.cil(0.0, H + 1.6, 0.0, 0.25, 0.1, 3.0, "amarillo_m", lados=6)
    for (x0, x1, yb) in ((-20.0, 0.0, H + 1.6), (0.0, 7.0, H + 1.6)):
        g.caja(x0, x1, yb, yb + 0.12, -0.5, 0.5, "amarillo_m")
        g.caja(x0, x1, yb + 1.2, yb + 1.3, -0.08, 0.08, "amarillo_m")
        n = int((x1 - x0) / 1.2)
        for i in range(n):
            xa = x0 + i * (x1 - x0) / n
            g.tubo((xa, yb + 0.1, -0.45), (xa + (x1 - x0) / n, yb + 1.2, 0.0), 0.04, "amarillo_m_osc", lados=3)
            g.tubo((xa, yb + 0.1, 0.45), (xa + (x1 - x0) / n, yb + 1.2, 0.0), 0.04, "amarillo_m_osc", lados=3)
    g.tubo((0.0, H + 4.6, 0.0), (-14.0, H + 2.9, 0.0), 0.03, "gris_m_osc", lados=3)
    g.tubo((0.0, H + 4.6, 0.0), (6.0, H + 2.9, 0.0), 0.03, "gris_m_osc", lados=3)
    g.caja(4.0, 6.8, H + 0.6, H + 1.7, -0.7, 0.7, "gris_m")
    xc = -13.0
    g.caja(xc - 0.4, xc + 0.4, H + 1.4, H + 1.6, -0.5, 0.5, "gris_m_osc")
    g.tubo((xc, H + 1.4, 0.0), (xc, 5.0, 0.0), 0.02, "gris_m_osc", lados=3)
    g.caja(xc - 0.25, xc + 0.25, 4.6, 5.0, -0.25, 0.25, "amarillo_m")
    caja_madera(g, xc, 0.0, y=3.4, l=1.1, k="tabla_m_clara")
    caja_madera(g, xc, 0.0, y=2.3, l=1.1, giro=1, k="tabla_m_clara")
    g.cil(-20.0, H + 1.72, 0.0, 0.1, 0.1, 0.12, "luz_roja_m", lados=6)
    return g.objeto(nombre, (3.4, 3.4), H + 5.0, bisel=0.0)


def carretilla(nombre, semilla):
    """Carretilla elevadora NARANJA (lamina 10): chasis, contrapeso, cabina de jaula, mastil con horquillas
    y un pale de cajas."""
    g = G(semilla)
    g.caja(-0.65, 0.65, 0.25, 1.0, -0.9, 1.0, "naranja_m")
    g.caja(-0.6, 0.6, 0.6, 1.3, 0.6, 1.2, "naranja_m_osc")
    for (x, z, r) in ((-0.62, -0.6, 0.32), (0.62, -0.6, 0.32), (-0.62, 0.7, 0.26), (0.62, 0.7, 0.26)):
        g.p.anillo(*g._v(x, r, z), r * 0.6, r * 0.42, g.i("goma_m"), seg=10, plano="yz")
    for (x, z) in ((-0.55, -0.4), (0.55, -0.4), (-0.55, 0.6), (0.55, 0.6)):
        g.caja(x - 0.04, x + 0.04, 1.0, 2.2, z - 0.04, z + 0.04, "gris_m_osc")
    g.caja(-0.6, 0.6, 2.2, 2.26, -0.45, 0.65, "gris_m_osc")
    g.caja(-0.3, 0.3, 1.0, 1.4, 0.1, 0.5, "negro_m")
    for s in (-1, 1):
        g.caja(s * 0.4 - 0.05, s * 0.4 + 0.05, 0.2, 2.6, -1.05, -0.95, "gris_m_osc")
        g.caja(s * 0.3 - 0.06, s * 0.3 + 0.06, 0.55, 0.6, -2.1, -1.0, "gris_m")
    g.caja(-0.5, 0.5, 0.6, 0.72, -2.1, -1.1, "tabla_m_clara")
    caja_madera(g, 0.0, -1.6, y=0.72, l=0.85, k="tabla_m_clara")
    g.cil(0.4, 2.26, 0.5, 0.07, 0.07, 0.1, "luz_naranja_m", lados=6)
    g.solido(-0.7, 0.7, 0.0, 2.2, -2.1, 1.2)
    return g.objeto(nombre, (1.6, 3.4), 2.7, bisel=0.0)


def cinta(nombre, semilla):
    """Cinta transportadora sobre caballetes (lamina 4): rodillos, bordes naranjas, cajas encima, y el
    pupitre de mando."""
    g = G(semilla)
    a = g.azar
    L = 9.0
    g.caja(-0.75, 0.75, 0.85, 0.95, -L / 2, L / 2, "gris_m_osc")
    for s in (-1, 1):
        g.caja(s * 0.75 - 0.06, s * 0.75 + 0.06, 0.8, 1.1, -L / 2, L / 2, "naranja_m")
    for i in range(int(L / 0.35)):
        z = -L / 2 + 0.2 + i * 0.35
        g.caja(-0.68, 0.68, 0.95, 0.99, z - 0.06, z + 0.06, "gris_m")
    for z in (-L / 2 + 0.4, 0.0, L / 2 - 0.4):
        for s in (-1, 1):
            g.caja(s * 0.65 - 0.05, s * 0.65 + 0.05, 0.0, 0.85, z - 0.05, z + 0.05, "gris_m_osc")
    for z in (-2.6, 0.4, 3.0):
        caja_madera(g, 0.0, z, y=0.99, l=0.9, giro=a.randint(0, 1), k="tabla_m_clara")
    g.caja(1.2, 1.8, 0.0, 1.1, -0.4, 0.4, "casco_m")
    g.hexa([(1.2, 1.1, -0.4), (1.8, 1.1, -0.4), (1.8, 1.1, 0.4), (1.2, 1.1, 0.4),
            (1.2, 1.3, -0.4), (1.7, 1.45, -0.4), (1.7, 1.45, 0.4), (1.2, 1.3, 0.4)], "gris_m")
    g.caja(1.25, 1.3, 1.15, 1.35, -0.3, 0.3, "pantalla_m")
    g.solido(-0.8, 1.8, 0.0, 1.1, -L / 2, L / 2)
    return g.objeto(nombre, (3.8, L), 1.5, bisel=0.0)


# ============================================================ barcos (laminas 7-14)

def casco_barco(g, L, W, Hs, Hb, k_sup, k_inf, k_borda, proa=0.3, popa=0.85):
    """Casco de barco a lo largo de z (proa a -Z): secciones de pantoque redondeado unidas, la obra
    muerta de un color (de 0 a Hs) y la viva de otro (de 0 a -Hb), regala arriba y cubierta plana."""
    n = 12
    secc = []
    for i in range(n + 1):
        t = i / n
        z = -L / 2 + L * t
        if t < proa:
            f = math.sin(t / proa * PI / 2) ** 0.8
        elif t > 1.0 - (1.0 - popa) * 0.6:
            f = 1.0 - (t - (1.0 - (1.0 - popa) * 0.6)) * 0.4
        else:
            f = 1.0
        w = W / 2 * max(f, 0.04)
        secc.append((z, w, f))
    def perfil(w, f):
        # (x, y) de babor a estribor, por abajo
        hb = Hb * (0.4 + 0.6 * f)
        return [(-w, Hs), (-w, 0.0), (-w * 0.9, -hb * 0.65), (-w * 0.5, -hb), (w * 0.5, -hb), (w * 0.9, -hb * 0.65), (w, 0.0), (w, Hs)]
    for i in range(n):
        (za, wa, fa), (zb, wb, fb) = secc[i], secc[i + 1]
        A, B = perfil(wa, fa), perfil(wb, fb)
        for j in range(len(A) - 1):
            k = k_sup if A[j][1] >= 0 and A[j + 1][1] >= 0 else k_inf
            p = g.p
            b = len(p.v)
            for (x, y, z) in ((A[j][0], A[j][1], za), (A[j + 1][0], A[j + 1][1], za), (B[j + 1][0], B[j + 1][1], zb), (B[j][0], B[j][1], zb)):
                p.v.append(g._v(x, y, z))
            p.f.append(([b, b + 1, b + 2, b + 3], g.i(k)))
        # cubierta
        p = g.p
        b = len(p.v)
        for (x, z) in ((-wa, za), (wa, za), (wb, zb), (-wb, zb)):
            p.v.append(g._v(x, Hs - 0.05, z))
        p.f.append(([b, b + 1, b + 2, b + 3], g.i("cubierta_m_clara")))
        for s in (-1, 1):
            g.tubo((s * wa, Hs, za), (s * wb, Hs, zb), 0.06, k_borda, lados=4)
    # espejo de popa
    zl, wl, fl = secc[-1]
    g.placa([(x, y) for (x, y) in perfil(wl, fl)], zl - 0.02, zl + 0.04, k_inf) if False else None
    p = g.p
    b = len(p.v)
    P = perfil(wl, fl)
    for (x, y) in P:
        p.v.append(g._v(x, y, zl))
    p.f.append((list(range(b, b + len(P))), g.i(k_sup)))
    g.solido(-W / 2, W / 2, -Hb, Hs, -L / 2, L / 2)


def lancha_cabina(nombre, semilla):
    """Lancha de cabina (laminas 7, 11, 13): casco blanco con franja naranja, cabina con techo NARANJA y
    ventanas azules, popa abierta con un asiento y el motor; defensas a los lados."""
    g = G(semilla)
    L, W = 7.2, 2.6
    casco_barco(g, L, W, 0.8, 0.7, "casco_m", "naranja_m", "casco_m")
    g.caja(-1.15, 1.15, 0.75, 0.9, -1.2, 2.6, "tabla_m_clara")
    g.caja(-0.95, 0.95, 0.8, 2.3, -1.4, 0.6, "casco_m")
    g.caja(-1.05, 1.05, 2.3, 2.5, -1.6, 0.9, "naranja_m")
    for s in (-1, 1):
        g.caja(s * 0.95 - 0.02, s * 0.95 + 0.02, 1.4, 2.1, -1.2, 0.4, "vidrio_m")
    g.hexa([(-0.85, 1.4, -1.42), (0.85, 1.4, -1.42), (0.85, 1.4, -1.38), (-0.85, 1.4, -1.38),
            (-0.8, 2.15, -1.25), (0.8, 2.15, -1.25), (0.8, 2.15, -1.21), (-0.8, 2.15, -1.21)], "vidrio_m")
    antena(g, 0.6, 2.5, 0.4, 1.0)
    g.caja(-0.8, 0.8, 0.9, 1.3, 1.6, 2.3, "naranja_m")
    g.caja(-0.3, 0.3, 0.3, 1.4, 3.6, 4.0, "gris_m_osc")
    for s in (-1, 1):
        for z in (-0.6, 0.8, 2.0):
            g.cil(s * 1.32, 0.15, z, 0.12, 0.12, 0.45, "lona_m_azul", lados=8)
    return g.objeto(nombre, (W + 0.6, L + 0.8), 2.8, bisel=0.0)


def remolcador(nombre, semilla):
    """Remolcador (laminas 7-12): casco ROJO y negro con la defensa de goma en la proa, superestructura
    blanca con la franja naranja, puente con ventanas, chimenea, mastil, neumaticos colgando."""
    g = G(semilla)
    L, W = 11.0, 4.2
    casco_barco(g, L, W, 1.2, 1.3, "casco_rojo", "casco_negro", "casco_m", proa=0.35)
    g.caja(-1.5, 1.5, 1.15, 3.2, -1.8, 2.4, "casco_m")
    g.caja(-1.52, 1.52, 2.0, 2.3, -1.82, 2.42, "naranja_m")
    g.caja(-1.25, 1.25, 3.2, 4.6, -1.6, 0.8, "casco_m")
    g.hexa([(-1.2, 3.4, -1.62), (1.2, 3.4, -1.62), (1.2, 3.4, -1.58), (-1.2, 3.4, -1.58),
            (-1.25, 4.3, -1.75), (1.25, 4.3, -1.75), (1.25, 4.3, -1.71), (-1.25, 4.3, -1.71)], "vidrio_m_osc")
    for s in (-1, 1):
        g.caja(s * 1.26 - 0.02, s * 1.26 + 0.02, 3.5, 4.2, -1.3, 0.5, "vidrio_m_osc")
        for z in (-0.8, 0.8):
            g.caja(s * 1.52 - 0.02, s * 1.52 + 0.02, 1.6, 2.0, z - 0.3, z + 0.3, "vidrio_m")
    g.caja(-1.4, 1.4, 4.6, 4.75, -1.8, 1.0, "naranja_m")
    g.cil(0.0, 3.2, 1.8, 0.45, 0.4, 2.4, "naranja_m", lados=10)
    g.cil(0.0, 5.6, 1.8, 0.46, 0.46, 0.3, "negro_m", lados=10)
    g.ancla("humo", 0.0, 6.0, 1.8)
    antena(g, 0.0, 4.75, -0.4, 2.2)
    g.cil(0.0, 1.15, 3.8, 0.35, 0.35, 0.8, "casco_m", lados=8)
    g.p.anillo(*g._v(0.0, 0.6, -L / 2 + 0.15), 0.5, 0.2, g.i("goma_m"), seg=10, plano="xy")
    for s in (-1, 1):
        for z in (-2.5, 0.0, 2.5):
            g.p.anillo(*g._v(s * (W / 2 + 0.1), 0.4, z), 0.3, 0.12, g.i("goma_m"), seg=10, plano="yz")
    return g.objeto(nombre, (W + 0.8, L + 0.6), 6.8, bisel=0.0)


def carguero(nombre, semilla):
    """Carguero de contenedores (laminas 4, 10, 12): casco largo rojo oscuro y negro, la cubierta
    cargada de CONTENEDORES de colores en bloques, el castillo de popa blanco con el puente y las alas,
    chimenea con franja naranja y mastiles."""
    g = G(semilla)
    a = g.azar
    L, W = 36.0, 8.0
    casco_barco(g, L, W, 2.4, 2.6, "casco_rojo", "casco_negro", "casco_m", proa=0.25, popa=0.92)
    for zb in (-11.5, -5.2, 1.1, 7.0):
        for j in range(3):
            h = a.randint(1, 3) if zb > -11 else a.randint(1, 2)
            for k in range(h):
                contenedor_en(g, (j - 1) * 2.55, 2.35 + k * 2.62, zb, a.choice(CONT), 6.0, eje="z")
    zs = 12.5
    g.caja(-3.6, 3.6, 2.35, 9.5, zs - 2.5, zs + 3.0, "casco_m")
    for y in (4.6, 6.8):
        g.caja(-3.62, 3.62, y, y + 0.9, zs - 2.52, zs - 2.48, "vidrio_m_osc")
    g.caja(-5.0, 5.0, 9.5, 11.5, zs - 2.8, zs + 0.8, "casco_m")
    g.caja(-5.02, 5.02, 10.0, 11.0, zs - 2.82, zs - 2.78, "vidrio_m_osc")
    g.caja(-5.1, 5.1, 11.5, 11.8, zs - 2.9, zs + 0.9, "naranja_m")
    g.cil(0.0, 9.5, zs + 2.0, 0.9, 0.9, 4.5, "casco_m", lados=10)
    g.cil(0.0, 12.5, zs + 2.0, 0.92, 0.92, 0.6, "naranja_m", lados=10)
    g.cil(0.0, 14.0, zs + 2.0, 0.92, 0.92, 0.25, "negro_m", lados=10)
    g.ancla("humo", 0.0, 14.5, zs + 2.0)
    antena(g, 0.0, 11.8, zs - 1.0, 4.0)
    g.cil(0.0, 2.35, -16.0, 0.12, 0.08, 6.0, "casco_m", lados=6)
    g.cil(0.0, 8.35, -16.0, 0.1, 0.1, 0.15, "luz_roja_m", lados=6)
    g.ancla("luz", 0.0, 10.0, zs - 3.5, 1.0, 0.85, 0.6, 10.0)
    return g.objeto(nombre, (W + 0.6, L + 0.6), 14.5, bisel=0.0)


def barca_m(nombre, semilla, k):
    g = G(semilla)
    _casco(g, 3.8, 1.45, 0.6, k, "tabla_m", "casco_m")
    for z in (-0.55, 0.55):
        g.caja(-0.6, 0.6, 0.34, 0.4, z - 0.15, z + 0.15, "tabla_m_clara")
    for s in (-1, 1):
        g.tubo((s * 0.2, 0.44, -1.2), (s * 0.55, 0.42, 1.35), 0.03, "tabla_m_clara", lados=4)
    g.solido(-0.7, 0.7, -0.1, 0.6, -1.9, 1.9)
    return g.objeto(nombre, (1.6, 4.0), 0.65, bisel=0.0)


def lancha_m(nombre, semilla):
    """Lancha abierta naranja y blanca (laminas 8, 11): consola con parabrisas, motor y defensas."""
    g = G(semilla)
    _casco(g, 5.2, 2.0, 0.85, "casco_m", "casco_m_sombra", "naranja_m")
    g.caja(-0.95, 0.95, 0.5, 0.56, -1.0, 2.4, "tabla_m_clara")
    g.caja(-0.45, 0.45, 0.56, 1.4, -0.2, 0.5, "naranja_m")
    g.hexa([(-0.45, 1.4, -0.2), (0.45, 1.4, -0.2), (0.45, 1.4, 0.0), (-0.45, 1.4, 0.0),
            (-0.4, 1.8, 0.05), (0.4, 1.8, 0.05), (0.4, 1.8, 0.1), (-0.4, 1.8, 0.1)], "vidrio_m")
    g.caja(-0.3, 0.3, 0.56, 1.0, 0.9, 1.4, "naranja_m")
    g.caja(-0.25, 0.25, 0.3, 1.25, 2.55, 2.85, "gris_m_osc")
    for s in (-1, 1):
        for z in (-0.8, 0.6):
            g.cil(s * 0.98, 0.35, z, 0.1, 0.1, 0.35, "lona_m_azul", lados=8)
    g.solido(-1.0, 1.0, -0.1, 1.8, -2.6, 2.8)
    return g.objeto(nombre, (2.2, 5.8), 1.9, bisel=0.0)


def dron(nombre, semilla):
    """Dron de reparto (laminas 2, 7, 8): cuerpo blanco y naranja, cuatro brazos con aros y helices, una
    caja colgando y luces."""
    g = G(semilla)
    g.caja(-0.45, 0.45, 0.0, 0.35, -0.6, 0.6, "casco_m")
    g.caja(-0.47, 0.47, 0.22, 0.35, -0.62, 0.62, "naranja_m")
    g.caja(-0.3, 0.3, 0.05, 0.25, -0.63, -0.61, "pantalla_m")
    for (x, z) in ((-1.0, -1.0), (1.0, -1.0), (1.0, 1.0), (-1.0, 1.0)):
        g.tubo((x * 0.4, 0.2, z * 0.5), (x, 0.25, z), 0.06, "gris_m", lados=5)
        g.p.anillo(*g._v(x, 0.3, z), 0.55, 0.05, g.i("naranja_m"), seg=14, plano="xy")
        g.cil(x, 0.2, z, 0.08, 0.08, 0.15, "gris_m_osc", lados=6)
        g.caja(x - 0.48, x + 0.48, 0.34, 0.36, z - 0.05, z + 0.05, "gris_m_osc")
        g.cil(x, 0.15, z, 0.05, 0.05, 0.05, "luz_verde_m" if z < 0 else "luz_roja_m", lados=5)
    g.tubo((0.0, 0.0, 0.0), (0.0, -0.5, 0.0), 0.015, "gris_m_osc", lados=3)
    caja_madera(g, 0.0, 0.0, y=-0.9, l=0.4, k="tabla_m_clara")
    return g.objeto(nombre, (2.8, 2.8), 0.8, bisel=0.0)


# ============================================================ atrezzo

def deposito_m(nombre, semilla):
    """Deposito de agua en alto (lamina 16): cuba blanca con franjas naranjas sobre cuatro patas grises
    arriostradas, escalera y barandilla arriba."""
    g = G(semilla)
    for (x, z) in ((-1.1, -1.1), (1.1, -1.1), (1.1, 1.1), (-1.1, 1.1)):
        g.caja(x - 0.1, x + 0.1, 0.0, 4.0, z - 0.1, z + 0.1, "gris_m", solido=True)
    for y in (1.3, 2.7):
        for lado in range(4):
            g.push(0, 0, 0, lado)
            g.tubo((-1.1, y, -1.1), (1.1, y + 1.2, -1.1), 0.04, "gris_m_osc", lados=4)
            g.pop()
    g.caja(-1.5, 1.5, 4.0, 4.15, -1.5, 1.5, "gris_m_osc")
    g.cil(0.0, 4.15, 0.0, 1.35, 1.35, 2.6, "casco_m", lados=16)
    for y in (4.6, 6.1):
        g.cil(0.0, y, 0.0, 1.37, 1.37, 0.25, "naranja_m", lados=16)
    g.cil(0.0, 6.75, 0.0, 1.4, 0.25, 0.5, "casco_m", lados=16)
    for k in range(16):
        t = 2 * PI * k / 16
        g.caja(math.cos(t) * 1.45 - 0.03, math.cos(t) * 1.45 + 0.03, 4.15, 5.0, math.sin(t) * 1.45 - 0.03, math.sin(t) * 1.45 + 0.03, "gris_m")
    for s in (-1, 1):
        g.tubo((s * 0.25, 0.0, -1.3), (s * 0.25, 4.1, -1.25), 0.03, "gris_m", lados=4)
    for j in range(10):
        g.tubo((-0.25, 0.4 * j + 0.3, -1.29), (0.25, 0.4 * j + 0.3, -1.29), 0.02, "gris_m", lados=3)
    g.tubo((1.0, 4.2, 0.6), (1.0, 0.0, 0.6), 0.08, "gris_m", lados=6)
    return g.objeto(nombre, (3.2, 3.2), 7.3, bisel=0.0)


def paneles_m(nombre, semilla):
    """Campo de placas solares (laminas 14-17): tres mesas inclinadas y la caja electrica."""
    g = G(semilla)
    for x in (-2.4, 0.0, 2.4):
        placa_solar(g, x, 0.3, 0.0, 2.2, 2.0, 0.42)
    g.caja(3.8, 4.3, 0.0, 1.0, -0.25, 0.25, "casco_m")
    g.caja(3.85, 4.25, 0.6, 0.8, -0.26, -0.25, "luz_verde_m")
    g.solido(-3.5, 3.5, 0.0, 1.5, -1.0, 1.0)
    return g.objeto(nombre, (8.8, 2.4), 1.6, bisel=0.0)


def parterre(nombre, semilla, L=3.0):
    """Jardinera blanca con borde naranja, matas redondas y flores (laminas 13, 15, 17)."""
    g = G(semilla)
    a = g.azar
    W = 1.2
    g.caja(-L / 2, L / 2, 0.0, 0.55, -W / 2, W / 2, "casco_m", solido=True)
    g.caja(-L / 2 - 0.03, L / 2 + 0.03, 0.45, 0.55, -W / 2 - 0.03, W / 2 + 0.03, "naranja_m")
    g.caja(-L / 2 + 0.1, L / 2 - 0.1, 0.5, 0.56, -W / 2 + 0.1, W / 2 - 0.1, "tierra_e")
    x = -L / 2 + 0.4
    while x < L / 2 - 0.3:
        g.esfera(x, 0.8, a.uniform(-0.15, 0.15), a.uniform(0.3, 0.42), a.choice(("hoja_m", "cesped_m_osc")), lados=7, anillos=4, achat=0.85)
        if a.random() < 0.7:
            k = a.choice(("flor_rosa", "flor_morada", "flor_amarilla"))
            for _ in range(4):
                g.esfera(x + a.uniform(-0.25, 0.25), 1.05 + a.uniform(0, 0.1), a.uniform(-0.3, 0.3), 0.08, k, lados=5, anillos=3)
        x += a.uniform(0.5, 0.7)
    return g.objeto(nombre, (L + 0.1, W + 0.1), 1.3, bisel=0.0)


def cesped(nombre, semilla):
    """Parche redondo de cesped con su bordillo blanco y un arbolito (lamina 17)."""
    g = G(semilla)
    a = g.azar
    R = 3.4
    g.poligono(contorno(20, R + 0.25), 0.0, 0.22, "casco_m")
    g.poligono(contorno(20, R), 0.0, 0.26, "cesped_m")
    for _ in range(8):
        t = a.uniform(0, 2 * PI)
        rr = a.uniform(1.0, R - 0.5)
        g.esfera(math.cos(t) * rr, 0.35, math.sin(t) * rr, a.uniform(0.25, 0.4), "cesped_m_osc", lados=6, anillos=3, achat=0.6)
    g.cil(0.0, 0.26, 0.0, 0.16, 0.1, 2.0, "tronco", lados=6, solido=True)
    for (x, y, z, r) in ((0.0, 2.6, 0.0, 1.0), (0.6, 2.2, 0.3, 0.7), (-0.5, 2.3, -0.3, 0.7)):
        g.esfera(x, y, z, r, a.choice(("hoja_m", "cesped_m_osc")), lados=7, anillos=5)
    return g.objeto(nombre, (2 * R + 0.6, 2 * R + 0.6), 3.6, bisel=0.0)


def bolardo_luz(nombre):
    """Bolardo blanco con el anillo de luz naranja (los caminos de las laminas 2 y 7)."""
    g = G(3081)
    g.cil(0.0, 0.0, 0.0, 0.14, 0.12, 0.6, "casco_m", lados=8, solido=True)
    g.cil(0.0, 0.42, 0.0, 0.13, 0.13, 0.08, "luz_naranja_m", lados=8)
    g.cil(0.0, 0.6, 0.0, 0.16, 0.05, 0.08, "naranja_m", lados=8)
    return g.objeto(nombre, (0.35, 0.35), 0.7, bisel=0.0)


def farola_m(nombre):
    """Farola blanca de dos brazos con faroles calidos (laminas 13-15)."""
    g = G(3082)
    g.caja(-0.2, 0.2, 0.0, 0.25, -0.2, 0.2, "gris_m_osc")
    g.cil(0.0, 0.25, 0.0, 0.09, 0.07, 4.0, "casco_m", lados=8, solido=True)
    g.caja(-0.06, 0.06, 1.0, 1.25, -0.11, 0.11, "naranja_m")
    for s in (-1, 1):
        g.caja(-0.04, 0.04, 3.95, 4.02, s * 0.05, s * 0.75, "casco_m") if s > 0 else g.caja(-0.04, 0.04, 3.95, 4.02, -0.75, -0.05, "casco_m")
        g.caja(-0.22, 0.22, 3.68, 3.9, s * 0.55 - 0.2, s * 0.55 + 0.2, "gris_m_osc")
        g.caja(-0.18, 0.18, 3.64, 3.68, s * 0.55 - 0.16, s * 0.55 + 0.16, "luz_m")
    g.ancla("luz", 0.0, 3.4, 0.0, 1.0, 0.82, 0.55, 10.0)
    return g.objeto(nombre, (0.5, 1.7), 4.1, bisel=0.0)


def salvavidas(nombre):
    """Poste con el aro salvavidas naranja y blanco."""
    g = G(3083)
    g.caja(-0.06, 0.06, 0.0, 1.5, -0.06, 0.06, "gris_m", solido=True)
    g.caja(-0.3, 0.3, 1.2, 1.25, -0.08, 0.08, "gris_m")
    for j in range(8):
        t0, t1 = 2 * PI * j / 8, 2 * PI * (j + 1) / 8
        g.tubo((math.cos(t0) * 0.32, 0.85 + math.sin(t0) * 0.32, -0.1), (math.cos(t1) * 0.32, 0.85 + math.sin(t1) * 0.32, -0.1),
               0.08, "naranja_m" if j % 2 else "casco_m", lados=6)
    return g.objeto(nombre, (0.8, 0.4), 1.5, bisel=0.0)


def adapta(fn, nuevo):
    return _E["adapta"](fn, nuevo)


# ============================================================ lista de piezas

def _piezas():
    E = _E
    T = _T
    out = [
        # plataformas, pasarelas, muelles, barandas
        ("pm_central", central),
        ("pm_hex_g", lambda: hexagono("pm_hex_g", HEX["pm_hex_g"], 3011)),
        ("pm_hex_m", lambda: hexagono("pm_hex_m", HEX["pm_hex_m"], 3012)),
        ("pm_hex_p", lambda: hexagono("pm_hex_p", HEX["pm_hex_p"], 3013)),
        ("pm_hex_jardin", lambda: hex_jardin("pm_hex_jardin", 12.0, 3014)),
        ("pm_muelle", lambda: muelle("pm_muelle", 12.0, 3021)),
        ("pm_muelle_corto", lambda: muelle("pm_muelle_corto", 7.0, 3022)),
        ("pm_pasarela", lambda: pasarela("pm_pasarela", False, 3031)),
        ("pm_pasarela_metal", lambda: pasarela("pm_pasarela_metal", True, 3032)),
        ("pm_pasarela_6", lambda: pasarela("pm_pasarela_6", False, 3033, 6.0)),
        ("pm_pasarela_metal_6", lambda: pasarela("pm_pasarela_metal_6", True, 3034, 6.0)),
        ("pm_baranda", lambda: baranda("pm_baranda", 4.0)),
        # una barandilla por cara de isla (el lado del hexagono menos los cantos)
        ("pm_baranda_g", lambda: baranda("pm_baranda_g", HEX["pm_hex_g"] - 1.6)),
        ("pm_baranda_m", lambda: baranda("pm_baranda_m", HEX["pm_hex_m"] - 1.6)),
        ("pm_baranda_p", lambda: baranda("pm_baranda_p", HEX["pm_hex_p"] - 1.6)),
        ("pm_baranda_j", lambda: baranda("pm_baranda_j", 12.0 - 1.6)),
        # edificios
        ("pm_casa_a", lambda: casa_a("pm_casa_a", 3101)),
        ("pm_casa_a3", lambda: casa_a("pm_casa_a3", 3102, L=9.0, W=7.0, pisos=3)),
        ("pm_casa_b", lambda: casa_b("pm_casa_b", 3103)),
        ("pm_casa_c", lambda: casa_c("pm_casa_c", 3104)),
        ("pm_casa_d", lambda: casa_d("pm_casa_d", 3105)),
        ("pm_torre", lambda: torre("pm_torre", 3106)),
        ("pm_taller", lambda: taller("pm_taller", 3107)),
        ("pm_modulo_a", lambda: E["modulo"]("pm_modulo_a", 7.0, 3111, puertas=(-1.2,))),
        ("pm_modulo_b", lambda: E["modulo"]("pm_modulo_b", 9.6, 3112, puertas=(1.6,), que=("respiradero", "equipo", "solar", "baliza"))),
        ("pm_modulo_cristal", lambda: E["modulo_cristal"]("pm_modulo_cristal", 3113)),
        ("pm_cantina", lambda: adapta(E["cantina"], "pm_cantina")),
        ("pm_tienda", lambda: adapta(E["tienda"], "pm_tienda")),
        ("pm_terminal", lambda: adapta(E["terminal"], "pm_terminal")),
        ("pm_almacen", lambda: adapta(E["almacen"], "pm_almacen")),
        ("pm_ranura", lambda: adapta(E["ranura"], "pm_ranura")),
        ("pm_bahia", lambda: adapta(E["bahia"], "pm_bahia")),
        # mercado
        ("pm_puesto_fruta_r", lambda: tenderete("pm_puesto_fruta_r", "fruta", "lona_m_roja", "lona_m_blanca", 3201)),
        ("pm_puesto_fruta_v", lambda: tenderete("pm_puesto_fruta_v", "fruta", "lona_m_verde", "lona_m_amarilla", 3202)),
        ("pm_puesto_fruta_a", lambda: tenderete("pm_puesto_fruta_a", "fruta", "lona_m_amarilla", "lona_m_blanca", 3203)),
        ("pm_puesto_pescado_a", lambda: tenderete("pm_puesto_pescado_a", "pescado", "lona_m_azul", "lona_m_blanca", 3204)),
        ("pm_puesto_pescado_t", lambda: tenderete("pm_puesto_pescado_t", "pescado", "lona_m_turquesa", "lona_m_blanca", 3205)),
        ("pm_puesto_telas", lambda: tenderete("pm_puesto_telas", "telas", "lona_m_morada", "lona_m_rosa", 3206)),
        ("pm_puesto_tarros", lambda: tenderete("pm_puesto_tarros", "tarros", "lona_m_naranja", "lona_m_blanca", 3207)),
        ("pm_puesto_fruta_m", lambda: tenderete("pm_puesto_fruta_m", "fruta", "lona_m_rosa", "lona_m_morada", 3208)),
        ("pm_carpa_roja", lambda: carpa("pm_carpa_roja", "lona_m_roja", 3211)),
        ("pm_carpa_azul", lambda: carpa("pm_carpa_azul", "lona_m_azul", 3212)),
        ("pm_carpa_verde", lambda: carpa("pm_carpa_verde", "lona_m_verde", 3213)),
        ("pm_carpa_amarilla", lambda: carpa("pm_carpa_amarilla", "lona_m_amarilla", 3214)),
        ("pm_carpa_morada", lambda: carpa("pm_carpa_morada", "lona_m_morada", 3215)),
        ("pm_terraza", lambda: terraza("pm_terraza", 3221)),
        # puerto
        ("pm_pila_a", lambda: pila("pm_pila_a", 3301, 2, 2, 3)),
        ("pm_pila_b", lambda: pila("pm_pila_b", 3302, 3, 1, 2)),
        ("pm_pila_c", lambda: pila("pm_pila_c", 3303, 3, 3, 3)),
        ("pm_contenedor_naranja", lambda: contenedor_suelto("pm_contenedor_naranja", "cont_naranja", 3311)),
        ("pm_contenedor_blanco", lambda: contenedor_suelto("pm_contenedor_blanco", "cont_blanco", 3312)),
        ("pm_contenedor_gris", lambda: contenedor_suelto("pm_contenedor_gris", "cont_gris", 3313)),
        ("pm_grua_pluma_a", lambda: grua_pluma("pm_grua_pluma_a", "cont_naranja", 3321)),
        ("pm_grua_pluma_b", lambda: grua_pluma("pm_grua_pluma_b", "cont_gris", 3322)),
        ("pm_grua_pluma_c", lambda: grua_pluma("pm_grua_pluma_c", "cont_rojo", 3323)),
        ("pm_grua_portico", lambda: grua_portico("pm_grua_portico", 3331)),
        ("pm_grua_torre", lambda: grua_torre("pm_grua_torre", 3332)),
        ("pm_carretilla", lambda: carretilla("pm_carretilla", 3341)),
        ("pm_cinta", lambda: cinta("pm_cinta", 3342)),
        ("pm_tanques", lambda: adapta(T["tanques"], "pm_tanques")),
        # barcos
        ("pm_barca_a", lambda: barca_m("pm_barca_a", 3401, "naranja_m")),
        ("pm_barca_b", lambda: barca_m("pm_barca_b", 3402, "lona_m_azul")),
        ("pm_lancha", lambda: lancha_m("pm_lancha", 3403)),
        ("pm_lancha_cabina", lambda: lancha_cabina("pm_lancha_cabina", 3404)),
        ("pm_remolcador", lambda: remolcador("pm_remolcador", 3405)),
        ("pm_carguero", lambda: carguero("pm_carguero", 3406)),
        ("pm_dron", lambda: dron("pm_dron", 3411)),
        # naturaleza y atrezzo
        ("pm_palmera_a", lambda: adapta(lambda: _D["p_palmera"]("pm_palmera_a", 3501, 7.5), "pm_palmera_a")),
        ("pm_palmera_b", lambda: adapta(lambda: _D["p_palmera"]("pm_palmera_b", 3502, 9.5), "pm_palmera_b")),
        ("pm_palmera_c", lambda: adapta(lambda: _D["p_palmera"]("pm_palmera_c", 3503, 6.0), "pm_palmera_c")),
        ("pm_parterre", lambda: parterre("pm_parterre", 3511)),
        ("pm_parterre_largo", lambda: parterre("pm_parterre_largo", 3512, 5.0)),
        ("pm_cesped", lambda: cesped("pm_cesped", 3513)),
        ("pm_deposito", lambda: deposito_m("pm_deposito", 3521)),
        ("pm_paneles", lambda: paneles_m("pm_paneles", 3522)),
        ("pm_parabolica", lambda: adapta(T["parabolica"], "pm_parabolica")),
        ("pm_generador", lambda: adapta(T["generador"], "pm_generador")),
        ("pm_farola", lambda: farola_m("pm_farola")),
        ("pm_baliza", lambda: bolardo_luz("pm_baliza")),
        ("pm_salvavidas", lambda: salvavidas("pm_salvavidas")),
        ("pm_banco", lambda: adapta(T["banco"], "pm_banco")),
        ("pm_cajas_a", lambda: adapta(lambda: _D["p_cajas"]("pm_cajas_a", 3601, 2), "pm_cajas_a")),
        ("pm_cajas_b", lambda: adapta(lambda: _D["p_cajas"]("pm_cajas_b", 3602, 4), "pm_cajas_b")),
        ("pm_barriles", lambda: adapta(lambda: _D["p_barriles"]("pm_barriles", 3603, 4), "pm_barriles")),
        ("pm_carro_cajas", lambda: E["carro"]("pm_carro_cajas", True)),
        ("pm_carro_vacio", lambda: E["carro"]("pm_carro_vacio", False)),
    ]
    for d in range(10):
        out.append(("pm_dig_%d" % d, (lambda d=d: adapta(lambda: E["pieza_digito"](d), "pm_dig_%d" % d))))
    return out


def construye_todo(solo=None):
    for o in list(bpy.data.objects):
        if o.name.startswith("pm_") or ((o.name.startswith("pe_") or o.name.startswith("pt_")) and solo is None):
            bpy.data.objects.remove(o, do_unlink=True)
    for me in list(bpy.data.meshes):
        if me.name.startswith("pm_") and me.users == 0:
            bpy.data.meshes.remove(me)
    obs = []
    for nombre, fn in _piezas():
        if solo and nombre not in solo:
            continue
        ob = fn()
        if ob.name != nombre:
            ob.name = nombre
        obs.append(ob)
    return obs


def _escribe(datos):
    for ruta in (os.path.join(SALIDA, "kit.json"), SERVIDOR):
        with open(ruta, "w", encoding="utf-8") as f:
            json.dump(datos, f, indent=0)


def genera_todo():
    obs = construye_todo()
    res = [(ob.name, exporta(ob, ob.name), len(ob.data.polygons)) for ob in obs]
    datos = {"piezas": COLISIONES, "anclas": ANCLAS, "huellas": HUELLAS, "alturas": ALTURAS}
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
        print("[MAR] %-26s %4d KB  %5d caras" % (nombre, kb, caras))
