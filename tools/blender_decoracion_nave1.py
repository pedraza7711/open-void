# Decoracion PARA NAVES, parte 1 de 3: puente, camarote y pasillo.
#
# Piezas pequenas pensadas para el interior del crucero -pasillo de 2,4 m,
# techo a 3,0-: caben en una litera, una repisa o un rincon del pasillo. El
# espiritu es el de las naves habitadas de los juegos de la galaxia lejana
# (SWG, TOR): un carguero con historia, con bitacora, casco de piloto,
# baraja de apuestas y un droide apagado en un rincon. Diseno propio y
# nombres genericos: nada de marcas ni nombres protegidos.
#
# Se carga con exec() desde blender_decoracion.py, en su mismo espacio de
# nombres (Pieza, material, math, Vector) y AÑADE sus entradas a CATALOGO con
# ambito "nave": no se pueden poner en una casa, y en la nave solo van estas.
#
# EJES, los de siempre: origen en el centro de la huella, frente a +Y, Z
# arriba. En la nave se coloca apuntando, asi que no hay alturas fijas:
#   - "suelo": la base (z=0) se apoya donde se apunta -suelo, litera, mesa-.
#   - "pared": el fondo en y=0, contra el muro, y la pieza entre z=0 y su
#     alto; el juego la centra en la altura a la que se apunta.
#   - "techo": la cara de arriba (z = alto) toca el techo y cuelga hacia abajo.
#
# Paleta: la del propio interior del crucero (crema, bronce, textil calido)
# con los acentos de siempre de esas naves: gris naval, rojo de aviso, ambar
# de las pantallas y el azul de los hologramas.

NV_CREMA = material("dnave_crema", (0.74, 0.70, 0.62), 0.75)
NV_BRONCE = material("dnave_bronce", (0.52, 0.40, 0.24), 0.35, 0.9)
NV_BRONCE_OSC = material("dnave_bronce_osc", (0.30, 0.23, 0.14), 0.45, 0.9)
NV_GRIS = material("dnave_gris", (0.34, 0.35, 0.37), 0.5, 0.6)
NV_GRIS_CL = material("dnave_gris_claro", (0.58, 0.59, 0.60), 0.45, 0.5)
NV_GRIS_OSC = material("dnave_gris_osc", (0.12, 0.12, 0.13), 0.55, 0.5)
NV_NEGRO = material("dnave_negro", (0.03, 0.03, 0.035), 0.6)
NV_BLANCO = material("dnave_blanco", (0.82, 0.81, 0.77), 0.5, 0.05)
NV_ROJO = material("dnave_rojo", (0.55, 0.10, 0.08), 0.6, 0.1)
NV_AZUL = material("dnave_azul", (0.16, 0.26, 0.44), 0.55, 0.2)
NV_VERDE_MIL = material("dnave_verde_mil", (0.28, 0.32, 0.20), 0.8)
NV_NARANJA = material("dnave_naranja", (0.82, 0.40, 0.10), 0.55, 0.1)
NV_AMARILLO = material("dnave_amarillo", (0.86, 0.66, 0.12), 0.55, 0.1)
NV_CUERO = material("dnave_cuero", (0.36, 0.20, 0.11), 0.7)
NV_CUERO_OSC = material("dnave_cuero_osc", (0.18, 0.10, 0.06), 0.75)
NV_TELA = material("dnave_tela_arena", (0.62, 0.54, 0.40), 0.95)
NV_TELA_GRANATE = material("dnave_tela_granate", (0.40, 0.10, 0.10), 0.95)
NV_TELA_AZUL = material("dnave_tela_azul", (0.14, 0.20, 0.32), 0.95)
NV_MADERA = material("dnave_madera", (0.30, 0.18, 0.10), 0.8)
NV_PAPEL = material("dnave_papel", (0.86, 0.80, 0.64), 0.95)
NV_ORO = material("dnave_oro", (0.78, 0.60, 0.22), 0.3, 1.0)
NV_CRISTAL = material("dnave_cristal", (0.60, 0.72, 0.80), 0.05, 0.0, None, 0.0, 0.35)
NV_HOLO = material("dnave_holo", (0.30, 0.80, 1.00), 0.3, 0.0, (0.20, 0.75, 1.00), 3.2, 0.6)
NV_HOLO_ROJO = material("dnave_holo_rojo", (1.0, 0.35, 0.25), 0.3, 0.0, (1.0, 0.22, 0.15), 3.0, 0.6)
NV_LUZ_AMBAR = material("dnave_luz_ambar", (1.0, 0.72, 0.30), 0.4, 0.0, (1.0, 0.62, 0.18), 5.0)
NV_LUZ_ROJA = material("dnave_luz_roja", (1.0, 0.2, 0.15), 0.4, 0.0, (1.0, 0.10, 0.06), 5.0)
NV_LUZ_VERDE = material("dnave_luz_verde", (0.3, 1.0, 0.45), 0.4, 0.0, (0.20, 1.0, 0.35), 4.0)
NV_LUZ_BLANCA = material("dnave_luz_blanca", (1.0, 0.96, 0.88), 0.4, 0.0, (1.0, 0.92, 0.80), 5.0)
NV_PANT_AMBAR = material("dnave_pantalla_ambar", (0.30, 0.18, 0.05), 0.2, 0.0, (1.0, 0.55, 0.12), 2.6)
NV_PANT_AZUL = material("dnave_pantalla_azul", (0.05, 0.16, 0.26), 0.2, 0.0, (0.15, 0.60, 0.95), 2.6)
NV_PANT_VERDE = material("dnave_pantalla_verde", (0.04, 0.20, 0.08), 0.2, 0.0, (0.25, 0.95, 0.40), 2.4)


def nv_torno(p, perfil, mi, lados=16):
    """Pieza de revolucion a partir de un perfil [(radio, altura), ...]."""
    for (r0, z0), (r1, z1) in zip(perfil, perfil[1:]):
        if z1 - z0 > 1e-5:
            p.cil(0, 0, z0, r0, r1, z1 - z0, mi, lados=lados)


def nv_pantalla(p, cx, cy, z0, ancho, alto, marco, cara, inclina=0.0):
    """Pantalla con marco, de cara a +Y, inclinada hacia atras `inclina` m."""
    y0, y1 = cy, cy + 0.025
    p.hexa([(cx - ancho / 2, y0, z0), (cx + ancho / 2, y0, z0), (cx + ancho / 2, y1, z0), (cx - ancho / 2, y1, z0),
            (cx - ancho / 2, y0 - inclina, z0 + alto), (cx + ancho / 2, y0 - inclina, z0 + alto),
            (cx + ancho / 2, y1 - inclina, z0 + alto), (cx - ancho / 2, y1 - inclina, z0 + alto)], marco)
    m = 0.018
    p.hexa([(cx - ancho / 2 + m, y1, z0 + m), (cx + ancho / 2 - m, y1, z0 + m),
            (cx + ancho / 2 - m, y1 + 0.004, z0 + m), (cx - ancho / 2 + m, y1 + 0.004, z0 + m),
            (cx - ancho / 2 + m, y1 - inclina, z0 + alto - m), (cx + ancho / 2 - m, y1 - inclina, z0 + alto - m),
            (cx + ancho / 2 - m, y1 + 0.004 - inclina, z0 + alto - m), (cx - ancho / 2 + m, y1 + 0.004 - inclina, z0 + alto - m)], cara)


def nv_botones(p, cx, cy, z, n, paso, mats, tam=0.018):
    for k in range(n):
        p.caja(cx + (k - (n - 1) / 2) * paso, cy, z, tam, tam, 0.008, mats[k % len(mats)])


# ================================ PUENTE ================================

def nv_consola_navegacion():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_PANT_AMBAR, NV_LUZ_ROJA, NV_LUZ_VERDE, NV_BRONCE])
    p.hexa([(-0.30, -0.18, 0.0), (0.30, -0.18, 0.0), (0.30, 0.18, 0.0), (-0.30, 0.18, 0.0),
            (-0.30, -0.18, 0.16), (0.30, -0.18, 0.16), (0.30, 0.10, 0.08), (-0.30, 0.10, 0.08)], 0)
    p.caja(0, 0.14, 0.0, 0.60, 0.08, 0.08, 1)
    nv_pantalla(p, 0, -0.16, 0.16, 0.44, 0.22, 1, 2, inclina=0.06)
    nv_botones(p, -0.12, 0.02, 0.115, 6, 0.04, [3, 4, 4, 5])
    nv_botones(p, 0.14, 0.06, 0.10, 4, 0.04, [5, 3])
    p.tubo((0.22, 0.0, 0.12), (0.22, 0.02, 0.24), 0.012, 0.010, 1)
    p.esfera(0.22, 0.02, 0.25, 0.022, 3, lados=8, anillos=5)
    return p.objeto("deco_nv_consola_navegacion")


def nv_mapa_estelar():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_HOLO, NV_LUZ_AMBAR])
    p.cil(0, 0, 0.0, 0.20, 0.17, 0.08, 0, lados=20)
    p.cil(0, 0, 0.08, 0.15, 0.15, 0.02, 1, lados=20)
    p.cil(0, 0, 0.10, 0.08, 0.08, 0.004, 3, lados=16)
    p.esfera(0, 0, 0.32, 0.18, 2, lados=16, anillos=9, achat=0.35)
    p.anillo(0, 0, 0.32, 0.20, 0.004, 2, seg=28, lados=4)
    p.anillo(0, 0, 0.32, 0.12, 0.003, 2, seg=24, lados=4)
    for (x, y, z) in ((0.06, 0.04, 0.35), (-0.09, 0.07, 0.31), (0.11, -0.08, 0.33), (-0.04, -0.12, 0.30)):
        p.esfera(x, y, z, 0.012, 3, lados=6, anillos=4)
    return p.objeto("deco_nv_mapa_estelar")


def nv_sextante():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_MADERA, NV_CRISTAL])
    p.caja(0, 0, 0.0, 0.26, 0.20, 0.03, 2)
    p.tubo((0, 0, 0.03), (0, 0, 0.12), 0.012, 0.012, 1)
    for k in range(9):
        a1 = math.pi * (0.15 + 0.7 * k / 9)
        a2 = math.pi * (0.15 + 0.7 * (k + 1) / 9)
        p.tubo((math.cos(a1) * 0.12, 0, 0.12 + math.sin(a1) * 0.12),
               (math.cos(a2) * 0.12, 0, 0.12 + math.sin(a2) * 0.12), 0.006, 0.006, 0, lados=5)
    p.tubo((0, 0, 0.12), (-0.08, 0, 0.225), 0.005, 0.005, 0, lados=5)
    p.tubo((0, 0, 0.12), (0.10, 0, 0.19), 0.005, 0.005, 0, lados=5)
    p.tubo((-0.02, -0.02, 0.20), (-0.02, 0.06, 0.20), 0.014, 0.014, 1, lados=8)
    p.cil(0.05, 0.0, 0.17, 0.02, 0.02, 0.004, 3, lados=10)
    return p.objeto("deco_nv_sextante")


def nv_transceptor():
    p = Pieza([NV_VERDE_MIL, NV_GRIS_OSC, NV_PANT_VERDE, NV_BRONCE, NV_LUZ_ROJA])
    p.caja(0, 0, 0.0, 0.32, 0.20, 0.14, 0)
    p.caja(0, 0.101, 0.02, 0.28, 0.004, 0.10, 1)
    p.caja(-0.07, 0.104, 0.07, 0.10, 0.004, 0.04, 2)
    for x in (0.04, 0.09):
        p.tubo((x, 0.10, 0.06), (x, 0.13, 0.06), 0.014, 0.014, 3, lados=10)
    p.caja(0.12, 0.104, 0.035, 0.012, 0.004, 0.012, 4)
    p.tubo((0.12, -0.06, 0.14), (0.14, -0.08, 0.42), 0.004, 0.003, 1, lados=5)
    p.tubo((-0.14, 0.0, 0.14), (-0.14, 0.0, 0.18), 0.03, 0.03, 1, lados=8)
    p.anillo(-0.14, 0.0, 0.18, 0.03, 0.004, 1, seg=10, lados=4)
    return p.objeto("deco_nv_transceptor")


def nv_pantalla_tactica():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_PANT_AZUL, NV_HOLO_ROJO, NV_HOLO])
    p.caja(0, 0, 0.0, 0.46, 0.34, 0.05, 0)
    p.caja(0, 0, 0.05, 0.42, 0.30, 0.01, 2)
    p.caja(0, 0, 0.05, 0.46, 0.34, 0.012, 1)
    for (x, y) in ((0.08, 0.05), (-0.10, -0.06)):
        p.caja_rot(x, y, 0.07, 0.03, 0.05, 0.02, 0.6, 3)
    p.caja_rot(-0.04, 0.09, 0.07, 0.03, 0.05, 0.02, 2.1, 4)
    return p.objeto("deco_nv_pantalla_tactica")


def nv_palanca_repuesto():
    p = Pieza([NV_GRIS_OSC, NV_GRIS_CL, NV_CUERO_OSC, NV_LUZ_ROJA, NV_AMARILLO])
    p.cil(0, 0, 0.0, 0.09, 0.09, 0.03, 0, lados=16)
    p.cil(0, 0, 0.03, 0.05, 0.04, 0.03, 1, lados=12)
    p.tubo((0, 0, 0.06), (0, 0.02, 0.18), 0.014, 0.014, 1)
    p.tubo((0, 0.02, 0.18), (0, 0.035, 0.30), 0.026, 0.022, 2, lados=10)
    p.caja(0, 0.045, 0.28, 0.02, 0.02, 0.016, 3)
    p.caja(0.018, 0.02, 0.30, 0.012, 0.012, 0.01, 4)
    return p.objeto("deco_nv_palanca_repuesto")


def nv_casco_piloto():
    p = Pieza([NV_BLANCO, NV_NARANJA, NV_NEGRO, NV_GRIS_OSC, NV_ROJO])
    p.cil(0, 0, 0.0, 0.08, 0.10, 0.06, 3, lados=14)
    p.tubo((0, 0, 0.06), (0, 0, 0.14), 0.02, 0.02, 3)
    p.esfera(0, 0, 0.28, 0.15, 0, lados=18, anillos=10, achat=1.0)
    # Visera: un casquete oscuro que sigue la curva del casco por delante.
    for k in range(6):
        a0 = -0.55 + k * 0.22
        a1 = a0 + 0.22
        p.hexa([(math.sin(a0) * 0.152, math.cos(a0) * 0.152, 0.22), (math.sin(a1) * 0.152, math.cos(a1) * 0.152, 0.22),
                (math.sin(a1) * 0.140, math.cos(a1) * 0.140, 0.22), (math.sin(a0) * 0.140, math.cos(a0) * 0.140, 0.22),
                (math.sin(a0) * 0.150, math.cos(a0) * 0.150, 0.31), (math.sin(a1) * 0.150, math.cos(a1) * 0.150, 0.31),
                (math.sin(a1) * 0.138, math.cos(a1) * 0.138, 0.31), (math.sin(a0) * 0.138, math.cos(a0) * 0.138, 0.31)], 2)
    # Franja de escuadron por encima, de la frente a la nuca.
    for k in range(10):
        a0 = -0.15 + k * 0.33
        a1 = a0 + 0.33
        p.tubo((0, math.cos(a0) * 0.151, 0.28 + math.sin(a0) * 0.151), (0, math.cos(a1) * 0.151, 0.28 + math.sin(a1) * 0.151), 0.018, 0.018, 1, lados=6)
    for s in (-1, 1):
        p.tubo((s * 0.145, 0.0, 0.26), (s * 0.162, 0.0, 0.26), 0.05, 0.05, 1, lados=12)
        p.caja(s * 0.10, 0.06, 0.16, 0.03, 0.04, 0.05, 3)
    p.caja(0, 0.12, 0.16, 0.06, 0.04, 0.04, 3)
    p.caja(-0.07, 0.10, 0.34, 0.04, 0.02, 0.02, 4)
    return p.objeto("deco_nv_casco_piloto")


def nv_bitacora():
    p = Pieza([NV_CUERO, NV_PAPEL, NV_BRONCE, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.24, 0.32, 0.012, 0)
    p.caja(0.005, 0, 0.012, 0.22, 0.30, 0.020, 1)
    p.caja(0, 0, 0.032, 0.24, 0.32, 0.008, 0)
    p.caja(0.121, 0, 0.0, 0.004, 0.32, 0.04, 0)
    p.caja(-0.02, 0.05, 0.040, 0.06, 0.06, 0.003, 2)
    p.tubo((-0.08, -0.22, 0.008), (0.08, -0.26, 0.008), 0.004, 0.004, 3, lados=6)
    return p.objeto("deco_nv_bitacora")


def nv_cartas_navegacion():
    p = Pieza([NV_BRONCE_OSC, NV_PAPEL, NV_TELA, NV_TELA_GRANATE])
    p.cil(0, 0, 0.0, 0.11, 0.13, 0.36, 0, lados=16)
    p.cil(0, 0, 0.36, 0.13, 0.13, 0.02, 0, lados=16)
    for k, (x, y, h) in enumerate(((0.04, 0.03, 0.62), (-0.05, 0.02, 0.56), (0.0, -0.06, 0.66), (-0.02, 0.06, 0.52), (0.07, -0.05, 0.50))):
        p.cil(x, y, 0.05, 0.022, 0.022, h - 0.05, 1, lados=10)
        p.cil(x, y, h - 0.10, 0.024, 0.024, 0.012, 2 + k % 2, lados=10)
    return p.objeto("deco_nv_cartas_navegacion")


def nv_girobrujula():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_CRISTAL, NV_LUZ_AMBAR, NV_GRIS_OSC])
    p.cil(0, 0, 0.0, 0.10, 0.08, 0.04, 1, lados=16)
    p.tubo((0, 0, 0.04), (0, 0, 0.08), 0.012, 0.012, 1)
    p.anillo(0, 0, 0.17, 0.10, 0.006, 0, seg=24, plano="xz", lados=4)
    p.anillo(0, 0, 0.17, 0.085, 0.005, 0, seg=24, plano="yz", lados=4)
    p.anillo(0, 0, 0.17, 0.07, 0.005, 0, seg=22, plano="xy", lados=4)
    p.esfera(0, 0, 0.17, 0.035, 3, lados=10, anillos=6)
    p.esfera(0, 0, 0.17, 0.11, 2, lados=16, anillos=9)
    return p.objeto("deco_nv_girobrujula")


def nv_reloj_sistemas():
    p = Pieza([NV_BRONCE, NV_NEGRO, NV_PANT_AMBAR, NV_PANT_AZUL, NV_BRONCE_OSC])
    p.caja(0, 0.02, 0.0, 0.62, 0.04, 0.20, 4)
    for k in range(3):
        x = (k - 1) * 0.20
        p.tubo((x, 0.04, 0.10), (x, 0.06, 0.10), 0.075, 0.075, 0, lados=18)
        p.tubo((x, 0.06, 0.10), (x, 0.062, 0.10), 0.065, 0.065, 1, lados=18)
        p.tubo((x, 0.062, 0.10), (x + 0.03 * (k - 1), 0.064, 0.15), 0.004, 0.004, 2 + k % 2, lados=4)
        p.tubo((x, 0.062, 0.10), (x + 0.04, 0.064, 0.08), 0.003, 0.003, 2, lados=4)
    return p.objeto("deco_nv_reloj_sistemas")


# =============================== CAMAROTE ===============================

def nv_baul_viaje():
    p = Pieza([NV_VERDE_MIL, NV_BRONCE_OSC, NV_GRIS_OSC, NV_BLANCO])
    p.caja(0, 0, 0.0, 0.80, 0.42, 0.34, 0)
    p.caja(0, 0, 0.34, 0.82, 0.44, 0.08, 0)
    for x in (-0.36, 0.36):
        p.caja(x, 0, 0.0, 0.04, 0.45, 0.43, 1)
    for x in (-0.18, 0.18):
        p.caja(x, 0.222, 0.30, 0.06, 0.012, 0.08, 1)
    p.tubo((-0.43, -0.05, 0.24), (-0.43, 0.05, 0.24), 0.012, 0.012, 2)
    p.tubo((0.43, -0.05, 0.24), (0.43, 0.05, 0.24), 0.012, 0.012, 2)
    p.caja(0.05, 0.222, 0.12, 0.30, 0.004, 0.08, 3)
    return p.objeto("deco_nv_baul_viaje")


def nv_manta_doblada():
    p = Pieza([NV_TELA_GRANATE, NV_TELA, NV_TELA_AZUL])
    for k, mi in enumerate((0, 1, 0, 2)):
        p.caja(0, 0, k * 0.035, 0.46 - k * 0.01, 0.34 - k * 0.005, 0.035, mi)
    p.caja(0, 0.0, 0.14, 0.44, 0.06, 0.005, 1)
    return p.objeto("deco_nv_manta_doblada")


def nv_petate():
    p = Pieza([NV_VERDE_MIL, NV_CUERO_OSC, NV_BRONCE_OSC])
    p.tubo((-0.36, 0, 0.17), (0.36, 0, 0.17), 0.17, 0.17, 0, lados=14)
    for x in (-0.36, 0.36):
        p.esfera(x, 0, 0.17, 0.17, 0, lados=14, anillos=7, achat=1.0)
    for x in (-0.18, 0.18):
        p.anillo(x, 0, 0.17, 0.175, 0.012, 1, seg=16, plano="yz", lados=4)
    p.tubo((-0.18, 0, 0.345), (0.18, 0, 0.345), 0.012, 0.012, 1)
    p.caja(0.40, 0, 0.30, 0.05, 0.04, 0.03, 2)
    return p.objeto("deco_nv_petate")


def nv_botas_vuelo():
    p = Pieza([NV_CUERO_OSC, NV_NEGRO, NV_BRONCE])
    for x in (-0.07, 0.07):
        p.caja(x, 0.04, 0.0, 0.10, 0.28, 0.03, 1)
        p.caja(x, 0.08, 0.03, 0.09, 0.16, 0.06, 0)
        p.cil(x, -0.04, 0.03, 0.055, 0.058, 0.30, 0, lados=12)
        p.caja(x, -0.04, 0.24, 0.11, 0.012, 0.02, 2)
    return p.objeto("deco_nv_botas_vuelo")


def nv_chaqueta_colgada():
    p = Pieza([NV_BRONCE_OSC, NV_CUERO, NV_CUERO_OSC, NV_TELA, NV_BRONCE])
    p.caja(0, 0.02, 0.86, 0.10, 0.04, 0.04, 0)
    p.tubo((0, 0.04, 0.88), (0, 0.08, 0.86), 0.008, 0.008, 0)
    p.hexa([(-0.24, 0.04, 0.10), (0.24, 0.04, 0.10), (0.24, 0.14, 0.10), (-0.24, 0.14, 0.10),
            (-0.20, 0.04, 0.80), (0.20, 0.04, 0.80), (0.20, 0.14, 0.80), (-0.20, 0.14, 0.80)], 1)
    for s in (-1, 1):
        p.tubo((s * 0.20, 0.09, 0.78), (s * 0.26, 0.09, 0.12), 0.05, 0.045, 1, lados=10)
    p.hexa([(-0.10, 0.141, 0.60), (0.10, 0.141, 0.60), (0.10, 0.15, 0.60), (-0.10, 0.15, 0.60),
            (-0.14, 0.141, 0.80), (0.14, 0.141, 0.80), (0.14, 0.15, 0.80), (-0.14, 0.15, 0.80)], 3)
    p.caja(0, 0.145, 0.10, 0.02, 0.01, 0.50, 2)
    for z in (0.28, 0.42, 0.56):
        p.esfera(0.02, 0.15, z, 0.010, 4, lados=6, anillos=4)
    return p.objeto("deco_nv_chaqueta_colgada")


def nv_holofoto():
    p = Pieza([NV_BRONCE, NV_GRIS_OSC, NV_HOLO])
    p.cil(0, 0, 0.0, 0.06, 0.06, 0.02, 1, lados=14)
    p.caja(0, 0, 0.02, 0.10, 0.04, 0.012, 0)
    p.caja(0, 0, 0.032, 0.14, 0.008, 0.18, 2)
    p.esfera(0, 0.004, 0.10, 0.03, 2, lados=8, anillos=5)
    p.caja(0, 0.004, 0.035, 0.06, 0.004, 0.05, 2)
    return p.objeto("deco_nv_holofoto")


def nv_despertador():
    p = Pieza([NV_GRIS, NV_NEGRO, NV_PANT_AMBAR, NV_LUZ_ROJA])
    p.hexa([(-0.08, -0.04, 0.0), (0.08, -0.04, 0.0), (0.08, 0.04, 0.0), (-0.08, 0.04, 0.0),
            (-0.07, -0.03, 0.08), (0.07, -0.03, 0.08), (0.07, 0.02, 0.07), (-0.07, 0.02, 0.07)], 0)
    p.hexa([(-0.06, 0.041, 0.012), (0.06, 0.041, 0.012), (0.06, 0.045, 0.012), (-0.06, 0.045, 0.012),
            (-0.055, 0.026, 0.062), (0.055, 0.026, 0.062), (0.055, 0.030, 0.062), (-0.055, 0.030, 0.062)], 2)
    p.caja(0.05, -0.01, 0.078, 0.02, 0.02, 0.008, 3)
    return p.objeto("deco_nv_despertador")


def nv_lampara_litera():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_LUZ_AMBAR])
    p.caja(0, 0.01, 0.0, 0.08, 0.02, 0.12, 1)
    p.tubo((0, 0.02, 0.06), (0, 0.14, 0.12), 0.008, 0.008, 0)
    p.tubo((0, 0.14, 0.12), (0, 0.20, 0.10), 0.008, 0.008, 0)
    p.cil(0, 0.21, 0.04, 0.05, 0.03, 0.06, 0, lados=12)
    p.cil(0, 0.21, 0.035, 0.044, 0.044, 0.006, 2, lados=12)
    return p.objeto("deco_nv_lampara_litera")


def nv_caja_recuerdos():
    p = Pieza([NV_MADERA, NV_BRONCE, NV_PAPEL, NV_TELA_GRANATE])
    p.caja(0, 0, 0.0, 0.30, 0.20, 0.12, 0)
    p.hexa([(-0.15, -0.10, 0.12), (0.15, -0.10, 0.12), (0.15, 0.10, 0.12), (-0.15, 0.10, 0.12),
            (-0.15, -0.10, 0.15), (0.15, -0.10, 0.15), (0.15, 0.10, 0.17), (-0.15, 0.10, 0.17)], 0)
    for x in (-0.15, 0.15):
        p.caja(x, 0, 0.0, 0.01, 0.21, 0.13, 1)
    p.caja(0, 0.102, 0.08, 0.04, 0.008, 0.04, 1)
    p.caja_rot(0.06, -0.14, 0.0, 0.10, 0.07, 0.003, 0.4, 2)
    p.caja(0.20, 0.03, 0.0, 0.03, 0.10, 0.008, 3)
    return p.objeto("deco_nv_caja_recuerdos")


def nv_diario():
    p = Pieza([NV_TELA_AZUL, NV_PAPEL, NV_ORO, NV_TELA_GRANATE])
    p.caja(0, 0, 0.0, 0.16, 0.22, 0.008, 0)
    p.caja(0.004, 0, 0.008, 0.15, 0.21, 0.028, 1)
    p.caja(0, 0, 0.036, 0.16, 0.22, 0.008, 0)
    p.caja(-0.079, 0, 0.0, 0.006, 0.22, 0.044, 0)
    p.caja(0, 0.02, 0.044, 0.05, 0.05, 0.002, 2)
    p.caja(0.03, -0.12, 0.02, 0.012, 0.04, 0.003, 3)
    return p.objeto("deco_nv_diario")


def nv_baraja_apuestas():
    p = Pieza([NV_TELA_GRANATE, NV_BLANCO, NV_ORO, NV_HOLO, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.40, 0.28, 0.006, 0)
    p.caja(-0.10, 0.02, 0.006, 0.06, 0.09, 0.03, 1)
    for k in range(5):
        p.caja_rot(0.02 + k * 0.035, -0.04 + k * 0.004, 0.006 + k * 0.001, 0.06, 0.09, 0.0015, -0.3 + k * 0.15, 1 + (k == 2) * 2)
    for (x, y, n) in ((0.12, 0.08, 4), (0.15, 0.10, 3), (-0.14, -0.09, 5)):
        for k in range(n):
            p.cil(x, y, 0.006 + k * 0.006, 0.018, 0.018, 0.006, 2 if k % 2 else 4, lados=12)
    return p.objeto("deco_nv_baraja_apuestas")


def nv_dados():
    p = Pieza([NV_BLANCO, NV_ROJO, NV_NEGRO, NV_CUERO])
    p.cil(0, 0, 0.0, 0.05, 0.045, 0.10, 3, lados=14)
    p.anillo(0, 0, 0.10, 0.048, 0.004, 3, seg=14, lados=4)
    for (x, y, r, mi) in ((0.10, 0.02, 0.3, 0), (0.14, -0.04, 1.1, 1)):
        p.caja_rot(x, y, 0.0, 0.03, 0.03, 0.03, r, mi)
        p.caja_rot(x, y, 0.029, 0.008, 0.008, 0.002, r, 2)
    return p.objeto("deco_nv_dados")


def nv_holotablero():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_HOLO, NV_HOLO_ROJO, NV_CREMA])
    p.cil(0, 0, 0.0, 0.26, 0.24, 0.06, 0, lados=24)
    p.cil(0, 0, 0.06, 0.25, 0.25, 0.012, 4, lados=24)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.caja_rot(math.cos(a) * 0.16, math.sin(a) * 0.16, 0.072, 0.14, 0.003, 0.002, a, 1)
    p.anillo(0, 0, 0.074, 0.08, 0.004, 1, seg=16, lados=4)
    for k, (a, r) in enumerate(((0.3, 0.14), (1.4, 0.20), (2.6, 0.12), (3.7, 0.18), (4.9, 0.15))):
        x, y = math.cos(a) * r, math.sin(a) * r
        p.cil(x, y, 0.074, 0.016, 0.010, 0.05, 2 + k % 2, lados=8)
        p.esfera(x, y, 0.135, 0.018, 2 + k % 2, lados=8, anillos=5)
    return p.objeto("deco_nv_holotablero")


def nv_peluche():
    p = Pieza([NV_TELA, NV_CUERO_OSC, NV_NEGRO, NV_TELA_GRANATE])
    p.esfera(0, 0, 0.09, 0.09, 0, lados=12, anillos=7, achat=0.9)
    p.esfera(0, 0.02, 0.22, 0.07, 0, lados=12, anillos=7)
    for s in (-1, 1):
        p.lamina((s * 0.04, 0.02, 0.26), (s * 0.8, 0, 1), 0.05, 0.10, 0.012, 0, punta=0.3)
        p.esfera(s * 0.03, 0.08, 0.24, 0.012, 2, lados=6, anillos=4)
        p.esfera(s * 0.08, 0.04, 0.03, 0.03, 1, lados=8, anillos=5)
        p.tubo((s * 0.07, 0.03, 0.14), (s * 0.10, 0.07, 0.07), 0.025, 0.022, 0)
    p.esfera(0, 0.085, 0.20, 0.018, 1, lados=6, anillos=4)
    p.anillo(0, 0.0, 0.16, 0.06, 0.008, 3, seg=14, lados=4)
    return p.objeto("deco_nv_peluche")


def nv_cojin_meditacion():
    p = Pieza([NV_TELA_GRANATE, NV_ORO, NV_TELA])
    p.cil(0, 0, 0.0, 0.24, 0.26, 0.06, 0, lados=20)
    p.cil(0, 0, 0.06, 0.26, 0.22, 0.06, 0, lados=20)
    p.anillo(0, 0, 0.06, 0.262, 0.008, 1, seg=24, lados=4)
    p.cil(0, 0, 0.118, 0.06, 0.06, 0.006, 1, lados=12)
    return p.objeto("deco_nv_cojin_meditacion")


def nv_incensario():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_LUZ_AMBAR, NV_GRIS_CL])
    nv_torno(p, [(0.05, 0.0), (0.06, 0.02), (0.035, 0.04), (0.07, 0.07), (0.08, 0.11), (0.06, 0.13)], 0, 16)
    p.cil(0, 0, 0.125, 0.055, 0.055, 0.004, 2, lados=14)
    p.cil(0, 0, 0.13, 0.065, 0.03, 0.06, 1, lados=14)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.tubo((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.15), (math.cos(a) * 0.025, math.sin(a) * 0.025, 0.19), 0.004, 0.004, 0, lados=4)
    p.esfera(0, 0, 0.20, 0.014, 0, lados=8, anillos=5)
    p.tubo((0, 0, 0.21), (0.01, 0.0, 0.34), 0.004, 0.012, 3, lados=6)
    return p.objeto("deco_nv_incensario")


def nv_taquilla_pequena():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_AMARILLO, NV_LUZ_VERDE, NV_BLANCO])
    p.caja(0, 0, 0.0, 0.46, 0.40, 0.92, 0)
    p.caja(0, 0.201, 0.04, 0.42, 0.006, 0.84, 1)
    for z in (0.70, 0.73, 0.76):
        p.caja(0, 0.205, z, 0.30, 0.004, 0.012, 0)
    p.caja(0.16, 0.207, 0.44, 0.03, 0.01, 0.10, 2)
    p.caja(0.16, 0.209, 0.56, 0.012, 0.004, 0.012, 3)
    p.caja(-0.06, 0.206, 0.18, 0.18, 0.004, 0.08, 4)
    return p.objeto("deco_nv_taquilla_pequena")


# =============================== PASILLO ===============================

def nv_extintor():
    p = Pieza([NV_ROJO, NV_GRIS_OSC, NV_GRIS_CL, NV_BLANCO])
    p.caja(0, 0.015, 0.05, 0.16, 0.03, 0.46, 1)
    p.caja(0, 0.06, 0.12, 0.16, 0.06, 0.03, 1)
    p.cil(0, 0.10, 0.06, 0.06, 0.06, 0.36, 0, lados=14)
    p.esfera(0, 0.10, 0.42, 0.06, 0, lados=14, anillos=6, achat=0.5)
    p.cil(0, 0.10, 0.44, 0.02, 0.02, 0.05, 2, lados=8)
    p.caja(0.02, 0.10, 0.48, 0.07, 0.02, 0.012, 1)
    p.tubo((-0.02, 0.10, 0.47), (-0.07, 0.14, 0.30), 0.008, 0.008, 1, lados=6)
    p.caja(0, 0.161, 0.20, 0.08, 0.004, 0.10, 3)
    return p.objeto("deco_nv_extintor")


def nv_botiquin_pared():
    p = Pieza([NV_BLANCO, NV_ROJO, NV_GRIS_OSC, NV_LUZ_VERDE])
    p.caja(0, 0.06, 0.0, 0.40, 0.12, 0.30, 0)
    p.caja(0, 0.121, 0.02, 0.36, 0.004, 0.26, 0)
    p.caja(0, 0.124, 0.10, 0.12, 0.004, 0.04, 1)
    p.caja(0, 0.124, 0.06, 0.04, 0.004, 0.12, 1)
    p.caja(0.15, 0.125, 0.13, 0.02, 0.008, 0.06, 2)
    p.caja(-0.15, 0.124, 0.25, 0.015, 0.004, 0.015, 3)
    return p.objeto("deco_nv_botiquin_pared")


def nv_panel_acceso():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_LUZ_ROJA, NV_LUZ_VERDE, NV_AMARILLO, NV_NEGRO])
    p.caja(0, 0.02, 0.0, 0.50, 0.04, 0.60, 0)
    p.caja(0, 0.041, 0.04, 0.46, 0.004, 0.52, 1)
    for k in range(4):
        p.caja(-0.12 + k * 0.08, 0.045, 0.46, 0.04, 0.008, 0.04, 2 + (k % 2))
    for k in range(6):
        p.tubo((-0.18 + k * 0.07, 0.045, 0.10), (-0.18 + k * 0.07, 0.045, 0.36), 0.010, 0.010, 4 if k % 3 == 0 else 5, lados=6)
    for (x, z) in ((-0.23, 0.02), (0.23, 0.02), (-0.23, 0.58), (0.23, 0.58)):
        p.cil(x, 0.04, z, 0.012, 0.012, 0.004, 5, lados=6)
    return p.objeto("deco_nv_panel_acceso")


def nv_cartel_seguridad():
    p = Pieza([NV_AMARILLO, NV_NEGRO, NV_BLANCO])
    p.caja(0, 0.005, 0.0, 0.46, 0.01, 0.30, 0)
    for k in range(7):
        p.caja_rot(-0.20 + k * 0.066, 0.011, 0.26, 0.022, 0.002, 0.07, 0.0, 1)
    p.hexa([(-0.06, 0.011, 0.06), (0.06, 0.011, 0.06), (0.06, 0.013, 0.06), (-0.06, 0.013, 0.06),
            (-0.002, 0.011, 0.20), (0.002, 0.011, 0.20), (0.002, 0.013, 0.20), (-0.002, 0.013, 0.20)], 1)
    p.caja(0.14, 0.011, 0.08, 0.10, 0.002, 0.10, 2)
    return p.objeto("deco_nv_cartel_seguridad")


def nv_caja_herramientas():
    p = Pieza([NV_ROJO, NV_GRIS_OSC, NV_GRIS_CL, NV_AMARILLO])
    p.caja(0, 0, 0.0, 0.46, 0.22, 0.20, 0)
    p.caja(0, 0, 0.20, 0.44, 0.20, 0.04, 0)
    p.tubo((-0.14, 0, 0.30), (0.14, 0, 0.30), 0.012, 0.012, 1)
    for x in (-0.14, 0.14):
        p.tubo((x, 0, 0.24), (x, 0, 0.30), 0.010, 0.010, 1)
    p.caja(0, 0.111, 0.14, 0.40, 0.004, 0.012, 1)
    p.tubo((0.10, 0.04, 0.24), (0.28, 0.08, 0.26), 0.008, 0.008, 2)
    p.caja(0.30, 0.085, 0.24, 0.05, 0.03, 0.03, 3)
    return p.objeto("deco_nv_caja_herramientas")


def nv_cable_enrollado():
    p = Pieza([NV_NEGRO, NV_NARANJA, NV_GRIS_CL])
    for k in range(5):
        p.anillo(0, 0, 0.012 + k * 0.022, 0.16 - k * 0.004, 0.011, 0 if k % 2 else 1, seg=22, lados=5)
    p.tubo((0.16, 0, 0.02), (0.34, 0.06, 0.012), 0.011, 0.011, 1, lados=5)
    p.caja(0.36, 0.07, 0.0, 0.05, 0.03, 0.025, 2)
    return p.objeto("deco_nv_cable_enrollado")


def nv_bidon_refrigerante():
    p = Pieza([NV_AZUL, NV_GRIS_OSC, NV_BLANCO, NV_LUZ_VERDE])
    p.cil(0, 0, 0.0, 0.14, 0.14, 0.46, 0, lados=18)
    for z in (0.08, 0.38):
        p.anillo(0, 0, z, 0.142, 0.008, 1, seg=18, lados=4)
    p.cil(0.06, 0, 0.46, 0.03, 0.03, 0.03, 1, lados=10)
    p.caja(0, 0.135, 0.18, 0.12, 0.012, 0.12, 2)
    p.caja(0, 0.142, 0.22, 0.03, 0.004, 0.03, 3)
    return p.objeto("deco_nv_bidon_refrigerante")


def nv_celula_energia():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_LUZ_AMBAR, NV_AMARILLO])
    p.cil(0, 0, 0.0, 0.07, 0.07, 0.03, 1, lados=12)
    p.cil(0, 0, 0.03, 0.06, 0.06, 0.20, 0, lados=12)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        p.caja_rot(math.cos(a) * 0.058, math.sin(a) * 0.058, 0.05, 0.012, 0.02, 0.16, a, 2)
    p.cil(0, 0, 0.23, 0.07, 0.07, 0.03, 1, lados=12)
    p.cil(0, 0, 0.26, 0.025, 0.025, 0.02, 3, lados=8)
    return p.objeto("deco_nv_celula_energia")


def nv_generador_portatil():
    p = Pieza([NV_AMARILLO, NV_GRIS_OSC, NV_NEGRO, NV_LUZ_VERDE, NV_GRIS_CL])
    p.caja(0, 0, 0.0, 0.52, 0.34, 0.06, 1)
    p.caja(0, 0, 0.06, 0.48, 0.30, 0.30, 0)
    for k in range(6):
        p.caja(-0.20 + k * 0.08, 0.151, 0.10, 0.04, 0.004, 0.20, 2)
    p.caja(0.18, 0.152, 0.30, 0.04, 0.004, 0.03, 3)
    for x in (-0.24, 0.24):
        p.tubo((x, -0.12, 0.36), (x, 0.12, 0.36), 0.014, 0.014, 4)
        p.tubo((x, -0.12, 0.06), (x, -0.12, 0.36), 0.014, 0.014, 4)
        p.tubo((x, 0.12, 0.06), (x, 0.12, 0.36), 0.014, 0.014, 4)
    p.cil(-0.12, -0.05, 0.36, 0.04, 0.04, 0.04, 1, lados=10)
    return p.objeto("deco_nv_generador_portatil")


def nv_ventilador():
    p = Pieza([NV_GRIS_OSC, NV_GRIS_CL, NV_CREMA])
    p.cil(0, 0, 0.0, 0.12, 0.13, 0.03, 0, lados=16)
    p.tubo((0, 0, 0.03), (0, 0, 0.30), 0.012, 0.012, 1)
    p.tubo((0, -0.02, 0.36), (0, 0.06, 0.36), 0.06, 0.06, 0, lados=14)
    p.anillo(0, 0.06, 0.36, 0.17, 0.006, 1, seg=24, plano="xz", lados=4)
    p.anillo(0, 0.02, 0.36, 0.17, 0.006, 1, seg=24, plano="xz", lados=4)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.3
        p.lamina((0, 0.04, 0.36), (math.cos(a), 0, math.sin(a)), 0.08, 0.15, 0.006, 2, punta=0.8)
    return p.objeto("deco_nv_ventilador")


def nv_tramo_tuberia():
    p = Pieza([NV_BRONCE_OSC, NV_BRONCE, NV_GRIS_OSC, NV_LUZ_ROJA])
    p.tubo((-0.40, 0, 0.08), (0.20, 0, 0.08), 0.07, 0.07, 0, lados=14)
    p.tubo((0.20, 0, 0.08), (0.32, 0, 0.20), 0.07, 0.07, 0, lados=14)
    for x in (-0.36, 0.0, 0.16):
        p.tubo((x - 0.02, 0, 0.08), (x + 0.02, 0, 0.08), 0.085, 0.085, 1, lados=14)
    p.cil(-0.10, 0.0, 0.14, 0.02, 0.02, 0.08, 2, lados=8)
    p.cil(-0.10, 0.0, 0.22, 0.05, 0.05, 0.015, 3, lados=12)
    for x in (-0.30, 0.10):
        p.caja(x, 0, 0.0, 0.06, 0.16, 0.02, 2)
    return p.objeto("deco_nv_tramo_tuberia")


def nv_baliza_emergencia():
    p = Pieza([NV_GRIS_OSC, NV_AMARILLO, NV_LUZ_ROJA, NV_CRISTAL])
    p.cil(0, 0, 0.0, 0.07, 0.07, 0.04, 0, lados=12)
    p.cil(0, 0, 0.04, 0.05, 0.05, 0.02, 1, lados=12)
    p.cil(0, 0, 0.06, 0.04, 0.04, 0.08, 2, lados=12)
    p.cil(0, 0, 0.06, 0.048, 0.042, 0.10, 3, lados=12)
    p.esfera(0, 0, 0.16, 0.042, 3, lados=12, anillos=5, achat=0.5)
    return p.objeto("deco_nv_baliza_emergencia")


def nv_senal_suelo():
    p = Pieza([NV_AMARILLO, NV_NEGRO, NV_LUZ_AMBAR])
    for s in (-1, 1):
        p.hexa([(-0.22, s * 0.01, 0.0), (0.22, s * 0.01, 0.0), (0.22, s * 0.14, 0.0), (-0.22, s * 0.14, 0.0),
                (-0.20, s * 0.01, 0.52), (0.20, s * 0.01, 0.52), (0.20, s * 0.03, 0.52), (-0.20, s * 0.03, 0.52)], 0)

    # Triangulo de aviso sobre la cara inclinada de delante (y de 0.14 en el
    # suelo a 0.03 arriba): hay que seguirla, o queda dentro del caballete.
    def cara(z, d=0.004):
        return 0.14 - 0.11 * z / 0.52 + d
    p.hexa([(-0.11, cara(0.14), 0.14), (0.11, cara(0.14), 0.14), (0.11, cara(0.14, 0.008), 0.14), (-0.11, cara(0.14, 0.008), 0.14),
            (-0.004, cara(0.38), 0.38), (0.004, cara(0.38), 0.38), (0.004, cara(0.38, 0.008), 0.38), (-0.004, cara(0.38, 0.008), 0.38)], 1)
    p.cil(0, 0.0, 0.52, 0.025, 0.025, 0.03, 2, lados=10)
    return p.objeto("deco_nv_senal_suelo")


def nv_placa_nombre_nave():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_ORO])
    p.caja(0, 0.01, 0.0, 0.70, 0.02, 0.16, 1)
    p.caja(0, 0.021, 0.015, 0.66, 0.006, 0.13, 0)
    for k in range(9):
        p.caja(-0.24 + k * 0.06, 0.026, 0.05, 0.035, 0.004, 0.06, 2)
    for x in (-0.31, 0.31):
        p.cil(x, 0.02, 0.07, 0.012, 0.012, 0.02, 2, lados=8)
    return p.objeto("deco_nv_placa_nombre_nave")


# id, funcion, nombre, categoria, montaje, ambito
CATALOGO += [
    ("nv_consola_navegacion", nv_consola_navegacion, "Consola de navegación de sobremesa", "nave_puente", "suelo", "nave"),
    ("nv_mapa_estelar", nv_mapa_estelar, "Proyector de mapa estelar", "nave_puente", "suelo", "nave"),
    ("nv_sextante", nv_sextante, "Sextante estelar de latón", "nave_puente", "suelo", "nave"),
    ("nv_transceptor", nv_transceptor, "Transceptor de subespacio", "nave_puente", "suelo", "nave"),
    ("nv_pantalla_tactica", nv_pantalla_tactica, "Pantalla táctica de mesa", "nave_puente", "suelo", "nave"),
    ("nv_palanca_repuesto", nv_palanca_repuesto, "Palanca de vuelo de repuesto", "nave_puente", "suelo", "nave"),
    ("nv_casco_piloto", nv_casco_piloto, "Casco de piloto en soporte", "nave_puente", "suelo", "nave"),
    ("nv_bitacora", nv_bitacora, "Bitácora de vuelo", "nave_puente", "suelo", "nave"),
    ("nv_cartas_navegacion", nv_cartas_navegacion, "Cartas de navegación enrolladas", "nave_puente", "suelo", "nave"),
    ("nv_girobrujula", nv_girobrujula, "Girobrújula de latón", "nave_puente", "suelo", "nave"),
    ("nv_reloj_sistemas", nv_reloj_sistemas, "Reloj de tres sistemas", "nave_puente", "pared", "nave"),
    ("nv_baul_viaje", nv_baul_viaje, "Baúl de viaje", "nave_camarote", "suelo", "nave"),
    ("nv_manta_doblada", nv_manta_doblada, "Mantas dobladas", "nave_camarote", "suelo", "nave"),
    ("nv_petate", nv_petate, "Petate de tripulante", "nave_camarote", "suelo", "nave"),
    ("nv_botas_vuelo", nv_botas_vuelo, "Botas de vuelo", "nave_camarote", "suelo", "nave"),
    ("nv_chaqueta_colgada", nv_chaqueta_colgada, "Chaqueta de contrabandista colgada", "nave_camarote", "pared", "nave"),
    ("nv_holofoto", nv_holofoto, "Holofoto de recuerdo", "nave_camarote", "suelo", "nave"),
    ("nv_despertador", nv_despertador, "Despertador de cabina", "nave_camarote", "suelo", "nave"),
    ("nv_lampara_litera", nv_lampara_litera, "Lámpara de lectura de litera", "nave_camarote", "pared", "nave"),
    ("nv_caja_recuerdos", nv_caja_recuerdos, "Caja de recuerdos", "nave_camarote", "suelo", "nave"),
    ("nv_diario", nv_diario, "Diario personal", "nave_camarote", "suelo", "nave"),
    ("nv_baraja_apuestas", nv_baraja_apuestas, "Mesa de cartas de apuestas", "nave_camarote", "suelo", "nave"),
    ("nv_dados", nv_dados, "Cubilete y dados", "nave_camarote", "suelo", "nave"),
    ("nv_holotablero", nv_holotablero, "Holotablero de estrategia", "nave_camarote", "suelo", "nave"),
    ("nv_peluche", nv_peluche, "Peluche de criatura", "nave_camarote", "suelo", "nave"),
    ("nv_cojin_meditacion", nv_cojin_meditacion, "Cojín de meditación", "nave_camarote", "suelo", "nave"),
    ("nv_incensario", nv_incensario, "Incensario de templo", "nave_camarote", "suelo", "nave"),
    ("nv_taquilla_pequena", nv_taquilla_pequena, "Taquilla de tripulante", "nave_camarote", "suelo", "nave"),
    ("nv_extintor", nv_extintor, "Extintor de a bordo", "nave_pasillo", "pared", "nave"),
    ("nv_botiquin_pared", nv_botiquin_pared, "Botiquín de pared", "nave_pasillo", "pared", "nave"),
    ("nv_panel_acceso", nv_panel_acceso, "Panel de acceso abierto", "nave_pasillo", "pared", "nave"),
    ("nv_cartel_seguridad", nv_cartel_seguridad, "Cartel de seguridad", "nave_pasillo", "pared", "nave"),
    ("nv_caja_herramientas", nv_caja_herramientas, "Caja de herramientas", "nave_pasillo", "suelo", "nave"),
    ("nv_cable_enrollado", nv_cable_enrollado, "Cable de energía enrollado", "nave_pasillo", "suelo", "nave"),
    ("nv_bidon_refrigerante", nv_bidon_refrigerante, "Bidón de refrigerante", "nave_pasillo", "suelo", "nave"),
    ("nv_celula_energia", nv_celula_energia, "Célula de energía", "nave_pasillo", "suelo", "nave"),
    ("nv_generador_portatil", nv_generador_portatil, "Generador portátil", "nave_pasillo", "suelo", "nave"),
    ("nv_ventilador", nv_ventilador, "Ventilador de cubierta", "nave_pasillo", "suelo", "nave"),
    ("nv_tramo_tuberia", nv_tramo_tuberia, "Tramo de tubería desmontado", "nave_pasillo", "suelo", "nave"),
    ("nv_baliza_emergencia", nv_baliza_emergencia, "Baliza de emergencia", "nave_pasillo", "suelo", "nave"),
    ("nv_senal_suelo", nv_senal_suelo, "Señal plegable de aviso", "nave_pasillo", "suelo", "nave"),
    ("nv_placa_nombre_nave", nv_placa_nombre_nave, "Placa con el nombre de la nave", "nave_pasillo", "pared", "nave"),
]
