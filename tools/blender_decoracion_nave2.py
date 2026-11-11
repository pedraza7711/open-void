# Decoracion PARA NAVES, parte 2 de 3: bodega, cocina y cantina, tecnologia.
# Mismas reglas que blender_decoracion_nave1.py (se carga despues y usa sus
# materiales y ayudantes).

NV_PIEDRA = material("dnave_piedra", (0.36, 0.33, 0.30), 0.95)
NV_MINERAL = material("dnave_mineral", (0.20, 0.55, 0.62), 0.25, 0.3, (0.05, 0.30, 0.35), 0.8)
NV_LINGOTE = material("dnave_lingote", (0.62, 0.64, 0.68), 0.3, 1.0)
NV_LIQ_AZUL = material("dnave_licor_azul", (0.15, 0.45, 0.85), 0.1, 0.0, (0.05, 0.25, 0.60), 0.8, 0.7)
NV_LIQ_AMBAR = material("dnave_licor_ambar", (0.75, 0.40, 0.08), 0.1, 0.0, None, 0.0, 0.75)
NV_FRUTA_1 = material("dnave_fruta_morada", (0.38, 0.12, 0.42), 0.5)
NV_FRUTA_2 = material("dnave_fruta_naranja", (0.92, 0.50, 0.12), 0.5)
NV_FRUTA_3 = material("dnave_fruta_verde", (0.45, 0.70, 0.20), 0.5)
NV_RACION = material("dnave_racion", (0.66, 0.52, 0.30), 0.9)
NV_CALDO = material("dnave_caldo", (0.45, 0.25, 0.10), 0.3)
NV_HIELO = material("dnave_hielo", (0.70, 0.85, 1.0), 0.1, 0.0, (0.40, 0.70, 1.0), 1.5, 0.55)
NV_RED = material("dnave_red", (0.30, 0.28, 0.20), 1.0)
NV_ESPECIA = material("dnave_especia", (0.75, 0.30, 0.10), 1.0, 0.0, (0.40, 0.10, 0.02), 0.6)


def nv_caja_carga(p, cx, cy, z0, s, mi_cuerpo, mi_borde, mi_marca):
    p.caja(cx, cy, z0, s, s, s, mi_cuerpo)
    for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        p.caja(cx + dx * (s / 2 - 0.02), cy + dy * (s / 2 - 0.02), z0, 0.045, 0.045, s, mi_borde)
    p.caja(cx, cy + s / 2 + 0.001, z0 + s * 0.35, s * 0.5, 0.004, s * 0.3, mi_marca)


# ================================ BODEGA ================================

def nv_caja_carga_pequena():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_AMARILLO])
    nv_caja_carga(p, 0, 0, 0.0, 0.46, 0, 1, 2)
    return p.objeto("deco_nv_caja_carga_pequena")


def nv_cajas_apiladas():
    p = Pieza([NV_VERDE_MIL, NV_GRIS_OSC, NV_BLANCO, NV_NARANJA])
    nv_caja_carga(p, 0, 0, 0.0, 0.56, 0, 1, 2)
    p.caja_rot(0.02, 0.0, 0.56, 0.40, 0.40, 0.36, 0.25, 3)
    p.caja_rot(0.02, 0.0, 0.92, 0.42, 0.42, 0.03, 0.25, 1)
    return p.objeto("deco_nv_cajas_apiladas")


def nv_contenedor_estanco():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_LUZ_VERDE, NV_AZUL])
    p.tubo((-0.34, 0, 0.18), (0.34, 0, 0.18), 0.17, 0.17, 0, lados=18)
    for x in (-0.34, 0.34):
        p.tubo((x, 0, 0.18), (x + (0.03 if x > 0 else -0.03), 0, 0.18), 0.15, 0.15, 1, lados=18)
    for x in (-0.18, 0.18):
        p.anillo(x, 0, 0.18, 0.175, 0.012, 1, seg=18, plano="yz", lados=4)
        p.caja(x, 0, 0.0, 0.06, 0.30, 0.04, 1)
    p.caja(0, 0.172, 0.20, 0.12, 0.004, 0.06, 3)
    p.caja(0.06, 0.174, 0.22, 0.012, 0.004, 0.012, 2)
    return p.objeto("deco_nv_contenedor_estanco")


def nv_barril_combustible():
    p = Pieza([NV_ROJO, NV_GRIS_OSC, NV_AMARILLO, NV_NEGRO])
    p.cil(0, 0, 0.0, 0.22, 0.22, 0.78, 0, lados=20)
    for z in (0.02, 0.26, 0.52, 0.76):
        p.anillo(0, 0, z, 0.222, 0.010, 1, seg=20, lados=4)
    p.cil(0.10, 0, 0.78, 0.035, 0.035, 0.02, 1, lados=10)
    p.caja(0, 0.215, 0.34, 0.16, 0.016, 0.14, 2)
    p.caja(0, 0.224, 0.38, 0.05, 0.004, 0.05, 3)
    return p.objeto("deco_nv_barril_combustible")


def nv_bulto_red():
    p = Pieza([NV_TELA, NV_RED, NV_CUERO_OSC])
    p.esfera(0, 0, 0.22, 0.30, 0, lados=14, anillos=8, achat=0.72)
    p.esfera(0.10, 0.08, 0.36, 0.14, 0, lados=10, anillos=6)
    for k in range(5):
        a = math.pi * k / 5
        p.anillo(0, 0, 0.22, 0.305, 0.008, 1, seg=20, plano="xz" if k % 2 else "yz", lados=4)
    p.anillo(0, 0, 0.16, 0.30, 0.008, 1, seg=20, lados=4)
    p.tubo((0, 0, 0.44), (0, 0, 0.56), 0.012, 0.008, 2, lados=6)
    return p.objeto("deco_nv_bulto_red")


def nv_saco_raciones():
    p = Pieza([NV_TELA, NV_CUERO_OSC, NV_RACION, NV_NEGRO])
    nv_torno(p, [(0.16, 0.0), (0.20, 0.08), (0.21, 0.26), (0.16, 0.40), (0.07, 0.46), (0.05, 0.50)], 0, 14)
    p.anillo(0, 0, 0.46, 0.065, 0.012, 1, seg=12, lados=4)
    p.cil(0, 0, 0.50, 0.08, 0.10, 0.04, 0, lados=12)
    p.caja(0, 0.20, 0.18, 0.14, 0.012, 0.10, 3)
    for (x, y) in ((0.26, 0.04), (0.28, -0.06)):
        p.caja(x, y, 0.0, 0.10, 0.06, 0.03, 2)
    return p.objeto("deco_nv_saco_raciones")


def nv_lingotes():
    p = Pieza([NV_MADERA, NV_LINGOTE, NV_ORO])
    p.caja(0, 0, 0.0, 0.50, 0.36, 0.06, 0)
    for fila in range(3):
        for k in range(4 - fila):
            x = (k - (3 - fila) / 2) * 0.11
            mi = 2 if (fila == 2) else 1
            p.hexa([(x - 0.05, -0.14, 0.06 + fila * 0.05), (x + 0.05, -0.14, 0.06 + fila * 0.05),
                    (x + 0.05, 0.14, 0.06 + fila * 0.05), (x - 0.05, 0.14, 0.06 + fila * 0.05),
                    (x - 0.04, -0.13, 0.11 + fila * 0.05), (x + 0.04, -0.13, 0.11 + fila * 0.05),
                    (x + 0.04, 0.13, 0.11 + fila * 0.05), (x - 0.04, 0.13, 0.11 + fila * 0.05)], mi)
    return p.objeto("deco_nv_lingotes")


def nv_muestra_mineral():
    p = Pieza([NV_BRONCE_OSC, NV_CRISTAL, NV_MINERAL, NV_PIEDRA, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.12, 0.12, 0.05, 0, lados=16)
    p.cil(0, 0, 0.05, 0.11, 0.11, 0.24, 1, lados=16)
    p.cil(0, 0, 0.29, 0.12, 0.10, 0.03, 0, lados=16)
    p.esfera(0, 0, 0.10, 0.07, 3, lados=8, anillos=5, achat=0.7)
    for (x, y, a) in ((0.0, 0.0, 0.0), (0.03, 0.02, 0.4), (-0.03, -0.01, -0.5)):
        p.tubo((x, y, 0.10), (x + math.sin(a) * 0.03, y, 0.22), 0.018, 0.004, 2, lados=6)
    p.caja(0, 0.12, 0.012, 0.08, 0.006, 0.025, 4)
    return p.objeto("deco_nv_muestra_mineral")


def nv_caja_especias():
    p = Pieza([NV_MADERA, NV_BRONCE_OSC, NV_ESPECIA, NV_TELA])
    p.caja(0, 0, 0.0, 0.40, 0.28, 0.16, 0)
    p.caja(0, 0, 0.16, 0.40, 0.28, 0.01, 1)
    p.caja_rot(0.06, -0.20, 0.17, 0.40, 0.28, 0.02, 0.35, 0)
    for (x, y) in ((-0.10, -0.05), (0.08, 0.05), (-0.06, 0.07)):
        p.esfera(x, y, 0.17, 0.07, 2, lados=10, anillos=5, achat=0.4)
    p.caja(0.12, -0.06, 0.16, 0.10, 0.08, 0.04, 3)
    return p.objeto("deco_nv_caja_especias")


def nv_maletin_blindado():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_LUZ_ROJA, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.48, 0.34, 0.10, 0)
    p.caja(0, 0, 0.10, 0.48, 0.34, 0.012, 1)
    for x in (-0.12, 0.12):
        p.caja(x, 0.172, 0.06, 0.04, 0.008, 0.04, 1)
        p.caja(x, 0.176, 0.07, 0.012, 0.004, 0.012, 2)
    p.tubo((-0.06, 0.19, 0.06), (0.06, 0.19, 0.06), 0.010, 0.010, 3)
    for x in (-0.06, 0.06):
        p.tubo((x, 0.17, 0.06), (x, 0.19, 0.06), 0.008, 0.008, 3)
    return p.objeto("deco_nv_maletin_blindado")


def nv_caja_municion():
    p = Pieza([NV_VERDE_MIL, NV_GRIS_OSC, NV_AMARILLO, NV_BRONCE])
    p.caja(0, 0, 0.0, 0.34, 0.18, 0.20, 0)
    p.caja(0, 0, 0.20, 0.35, 0.19, 0.03, 0)
    p.tubo((-0.08, 0, 0.25), (0.08, 0, 0.25), 0.010, 0.010, 1)
    p.caja(0, 0.091, 0.08, 0.20, 0.004, 0.06, 2)
    for k in range(4):
        p.cil(0.23 + (k % 2) * 0.04, -0.03 + (k // 2) * 0.05, 0.0, 0.012, 0.012, 0.06, 3, lados=8)
    return p.objeto("deco_nv_caja_municion")


def nv_contenedor_criogenico():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_HIELO, NV_LUZ_VERDE, NV_AZUL])
    p.cil(0, 0, 0.0, 0.14, 0.14, 0.06, 1, lados=16)
    p.cil(0, 0, 0.06, 0.12, 0.12, 0.36, 0, lados=16)
    p.caja(0, 0.115, 0.12, 0.10, 0.02, 0.24, 2)
    p.cil(0, 0, 0.42, 0.14, 0.12, 0.05, 1, lados=16)
    p.cil(0, 0, 0.47, 0.05, 0.05, 0.03, 4, lados=10)
    p.caja(0.08, 0.10, 0.36, 0.02, 0.01, 0.02, 3)
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        p.caja_rot(math.cos(a) * 0.13, math.sin(a) * 0.13, 0.08, 0.02, 0.012, 0.32, a, 1)
    return p.objeto("deco_nv_contenedor_criogenico")


def nv_caja_suministros():
    p = Pieza([NV_CREMA, NV_BRONCE_OSC, NV_ROJO, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.60, 0.40, 0.30, 0)
    p.caja(0, 0, 0.30, 0.62, 0.42, 0.02, 1)
    for x in (-0.30, 0.30):
        p.caja(x, 0, 0.10, 0.02, 0.12, 0.04, 1)
    p.caja(-0.12, 0.201, 0.10, 0.20, 0.004, 0.10, 2)
    for k in range(4):
        p.caja(0.08 + k * 0.04, 0.201, 0.14, 0.02, 0.004, 0.06, 3)
    return p.objeto("deco_nv_caja_suministros")


# ============================ COCINA Y CANTINA ============================

def nv_dispensador_bebidas():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_LIQ_AZUL, NV_LIQ_AMBAR, NV_LUZ_AMBAR, NV_CRISTAL])
    p.caja(0, 0, 0.0, 0.40, 0.28, 0.06, 1)
    p.caja(0, -0.08, 0.06, 0.40, 0.12, 0.44, 0)
    for k, mi in enumerate((2, 3, 2)):
        x = (k - 1) * 0.12
        p.cil(x, -0.06, 0.30, 0.045, 0.045, 0.18, mi, lados=12)
        p.cil(x, -0.06, 0.30, 0.05, 0.05, 0.18, 5, lados=12)
        p.tubo((x, 0.0, 0.26), (x, 0.03, 0.22), 0.008, 0.006, 1, lados=6)
    p.caja(0, 0.01, 0.46, 0.36, 0.02, 0.03, 4)
    p.caja(0, 0.06, 0.06, 0.36, 0.14, 0.01, 1)
    return p.objeto("deco_nv_dispensador_bebidas")


def nv_cafetera():
    p = Pieza([NV_BRONCE, NV_NEGRO, NV_CALDO, NV_LUZ_ROJA, NV_CRISTAL])
    p.caja(0, 0, 0.0, 0.22, 0.20, 0.03, 1)
    p.caja(0, -0.06, 0.03, 0.18, 0.08, 0.30, 0)
    p.cil(0, -0.06, 0.33, 0.07, 0.05, 0.05, 0, lados=12)
    p.tubo((0, -0.02, 0.24), (0, 0.04, 0.22), 0.02, 0.014, 1, lados=8)
    p.cil(0, 0.04, 0.03, 0.05, 0.055, 0.12, 4, lados=12)
    p.cil(0, 0.04, 0.035, 0.045, 0.045, 0.07, 2, lados=12)
    p.caja(0.06, -0.019, 0.28, 0.015, 0.004, 0.015, 3)
    return p.objeto("deco_nv_cafetera")


def nv_bandeja_raciones():
    p = Pieza([NV_GRIS_CL, NV_RACION, NV_FRUTA_3, NV_CALDO, NV_FRUTA_2])
    p.caja(0, 0, 0.0, 0.40, 0.28, 0.012, 0)
    for (x, y, sx, sy) in ((-0.10, 0.06, 0.16, 0.12), (0.10, 0.06, 0.16, 0.12), (-0.10, -0.07, 0.16, 0.10), (0.10, -0.07, 0.16, 0.10)):
        p.caja(x, y, 0.012, sx, sy, 0.024, 0)
    p.caja(-0.10, 0.06, 0.030, 0.13, 0.09, 0.010, 1)
    p.esfera(0.08, 0.06, 0.036, 0.03, 2, lados=8, anillos=5)
    p.esfera(0.13, 0.05, 0.036, 0.025, 4, lados=8, anillos=5)
    p.caja(-0.10, -0.07, 0.030, 0.13, 0.07, 0.006, 3)
    p.caja(0.10, -0.07, 0.030, 0.12, 0.06, 0.02, 1)
    return p.objeto("deco_nv_bandeja_raciones")


def nv_botella_licor():
    p = Pieza([NV_LIQ_AZUL, NV_CRISTAL, NV_BRONCE, NV_PAPEL])
    nv_torno(p, [(0.045, 0.0), (0.05, 0.02), (0.05, 0.16), (0.03, 0.21), (0.014, 0.24), (0.014, 0.30)], 1, 14)
    nv_torno(p, [(0.040, 0.005), (0.045, 0.02), (0.045, 0.14), (0.028, 0.18)], 0, 14)
    p.cil(0, 0, 0.30, 0.016, 0.016, 0.02, 2, lados=10)
    p.cil(0, 0, 0.07, 0.052, 0.052, 0.06, 3, lados=14)
    return p.objeto("deco_nv_botella_licor")


def nv_juego_copas():
    p = Pieza([NV_BRONCE_OSC, NV_CRISTAL, NV_LIQ_AMBAR, NV_LIQ_AZUL])
    p.cil(0, 0, 0.0, 0.18, 0.18, 0.012, 0, lados=20)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.3
        x, y = math.cos(a) * 0.10, math.sin(a) * 0.10
        p.cil(x, y, 0.012, 0.025, 0.02, 0.006, 1, lados=10)
        p.tubo((x, y, 0.018), (x, y, 0.07), 0.005, 0.005, 1, lados=6)
        p.cil(x, y, 0.07, 0.012, 0.035, 0.06, 1, lados=12)
        p.cil(x, y, 0.08, 0.018, 0.028, 0.03, 2 + k % 2, lados=12)
    return p.objeto("deco_nv_juego_copas")


def nv_jarra_metal():
    p = Pieza([NV_GRIS_CL, NV_BRONCE, NV_CALDO])
    nv_torno(p, [(0.06, 0.0), (0.07, 0.02), (0.075, 0.12), (0.06, 0.18), (0.065, 0.20)], 0, 16)
    p.cil(0, 0, 0.17, 0.055, 0.055, 0.004, 2, lados=14)
    p.tubo((0.06, 0, 0.16), (0.11, 0, 0.14), 0.008, 0.008, 1)
    p.tubo((0.11, 0, 0.14), (0.11, 0, 0.05), 0.008, 0.008, 1)
    p.tubo((0.11, 0, 0.05), (0.07, 0, 0.04), 0.008, 0.008, 1)
    p.anillo(0, 0, 0.06, 0.072, 0.005, 1, seg=16, lados=4)
    return p.objeto("deco_nv_jarra_metal")


def nv_cesta_frutas():
    p = Pieza([NV_MADERA, NV_FRUTA_1, NV_FRUTA_2, NV_FRUTA_3, NV_BRONCE])
    nv_torno(p, [(0.10, 0.0), (0.14, 0.04), (0.18, 0.09)], 0, 16)
    p.anillo(0, 0, 0.09, 0.18, 0.008, 4, seg=18, lados=4)
    for (x, y, z, r, mi) in ((0.0, 0.0, 0.10, 0.06, 1), (0.08, 0.04, 0.09, 0.05, 2), (-0.07, 0.05, 0.09, 0.05, 3),
                             (0.05, -0.08, 0.09, 0.045, 3), (-0.06, -0.06, 0.10, 0.05, 2), (0.02, 0.02, 0.16, 0.045, 1)):
        p.esfera(x, y, z, r, mi, lados=10, anillos=6, achat=0.9 if mi != 1 else 1.3)
    return p.objeto("deco_nv_cesta_frutas")


def nv_olla_caldo():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_CALDO, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.14, 0.15, 0.20, 0, lados=18)
    p.cil(0, 0, 0.16, 0.14, 0.14, 0.004, 2, lados=18)
    p.anillo(0, 0, 0.20, 0.15, 0.008, 1, seg=18, lados=4)
    for s in (-1, 1):
        p.tubo((s * 0.15, 0, 0.16), (s * 0.20, 0, 0.16), 0.012, 0.012, 1)
    p.tubo((0.02, 0.03, 0.17), (0.10, 0.12, 0.36), 0.008, 0.008, 3)
    p.esfera(0.02, 0.03, 0.17, 0.03, 3, lados=8, anillos=4, achat=0.4)
    return p.objeto("deco_nv_olla_caldo")


def nv_calentador_raciones():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_LUZ_AMBAR, NV_PANT_VERDE, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.46, 0.34, 0.28, 0)
    p.caja(-0.06, 0.171, 0.04, 0.30, 0.004, 0.20, 1)
    p.caja(-0.06, 0.173, 0.06, 0.26, 0.004, 0.16, 2)
    p.caja(0.17, 0.172, 0.20, 0.08, 0.004, 0.04, 3)
    for z in (0.08, 0.13):
        p.cil(0.17, 0.17, z, 0.015, 0.015, 0.012, 4, lados=8)
    return p.objeto("deco_nv_calentador_raciones")


def nv_dispensador_agua():
    p = Pieza([NV_CREMA, NV_GRIS_OSC, NV_CRISTAL, NV_LIQ_AZUL, NV_LUZ_BLANCA])
    p.caja(0, 0, 0.0, 0.30, 0.30, 0.86, 0)
    p.caja(0, 0.151, 0.40, 0.20, 0.004, 0.16, 1)
    p.tubo((0, 0.13, 0.52), (0, 0.17, 0.50), 0.01, 0.01, 1, lados=6)
    p.cil(0, 0, 0.86, 0.13, 0.13, 0.36, 2, lados=16)
    p.cil(0, 0, 0.87, 0.12, 0.12, 0.30, 3, lados=16)
    p.caja(0.10, 0.151, 0.70, 0.02, 0.004, 0.02, 4)
    return p.objeto("deco_nv_dispensador_agua")


def nv_especiero():
    p = Pieza([NV_MADERA, NV_CRISTAL, NV_ESPECIA, NV_FRUTA_3, NV_RACION, NV_BRONCE])
    p.caja(0, -0.04, 0.0, 0.36, 0.04, 0.22, 0)
    p.caja(0, 0.0, 0.0, 0.36, 0.10, 0.01, 0)
    p.caja(0, 0.0, 0.11, 0.36, 0.10, 0.01, 0)
    for fila in range(2):
        for k in range(4):
            x = -0.12 + k * 0.08
            z = 0.01 + fila * 0.11
            p.cil(x, 0.01, z, 0.022, 0.022, 0.07, 1, lados=10)
            p.cil(x, 0.01, z, 0.020, 0.020, 0.05, 2 + (k + fila) % 3, lados=10)
            p.cil(x, 0.01, z + 0.07, 0.023, 0.023, 0.015, 5, lados=10)
    return p.objeto("deco_nv_especiero")


def nv_hervidor_te():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_CRISTAL])
    nv_torno(p, [(0.06, 0.0), (0.09, 0.03), (0.10, 0.08), (0.08, 0.14), (0.04, 0.16), (0.02, 0.18)], 0, 16)
    p.esfera(0, 0, 0.19, 0.02, 1, lados=8, anillos=5)
    p.tubo((0.08, 0, 0.06), (0.16, 0, 0.14), 0.016, 0.008, 0, lados=8)
    p.tubo((-0.07, 0, 0.14), (-0.13, 0, 0.12), 0.008, 0.008, 1)
    p.tubo((-0.13, 0, 0.12), (-0.10, 0, 0.04), 0.008, 0.008, 1)
    for k in range(2):
        a = 1.2 + k * 0.7
        x, y = math.cos(a) * 0.18, math.sin(a) * 0.18
        p.cil(x, y, 0.0, 0.028, 0.034, 0.05, 2, lados=10)
    return p.objeto("deco_nv_hervidor_te")


# =============================== TECNOLOGIA ===============================

def nv_holoproyector():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_HOLO, NV_LUZ_AMBAR])
    p.cil(0, 0, 0.0, 0.10, 0.12, 0.05, 0, lados=16)
    p.cil(0, 0, 0.05, 0.05, 0.05, 0.02, 1, lados=12)
    p.cil(0, 0, 0.07, 0.03, 0.12, 0.26, 2, lados=16)
    p.esfera(0, 0, 0.26, 0.06, 2, lados=10, anillos=6)
    p.caja(0, 0, 0.18, 0.02, 0.02, 0.10, 2)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.caja(math.cos(a) * 0.09, math.sin(a) * 0.09, 0.045, 0.012, 0.012, 0.006, 3)
    return p.objeto("deco_nv_holoproyector")


def nv_terminal_portatil():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_PANT_AZUL, NV_LUZ_VERDE])
    p.caja(0, 0.04, 0.0, 0.36, 0.22, 0.02, 0)
    for k in range(4):
        for j in range(8):
            p.caja(-0.14 + j * 0.04, 0.0 + k * 0.035, 0.02, 0.03, 0.028, 0.006, 1)
    nv_pantalla(p, 0, -0.07, 0.02, 0.36, 0.22, 0, 2, inclina=0.08)
    p.caja(0.15, 0.13, 0.02, 0.012, 0.012, 0.006, 3)
    return p.objeto("deco_nv_terminal_portatil")


def nv_datapad():
    p = Pieza([NV_GRIS_OSC, NV_PANT_AMBAR, NV_BRONCE])
    p.caja(0, 0.0, 0.0, 0.08, 0.06, 0.02, 2)
    p.hexa([(-0.07, -0.01, 0.02), (0.07, -0.01, 0.02), (0.07, 0.01, 0.02), (-0.07, 0.01, 0.02),
            (-0.07, -0.05, 0.20), (0.07, -0.05, 0.20), (0.07, -0.03, 0.20), (-0.07, -0.03, 0.20)], 0)
    p.hexa([(-0.06, 0.011, 0.035), (0.06, 0.011, 0.035), (0.06, 0.014, 0.035), (-0.06, 0.014, 0.035),
            (-0.06, -0.028, 0.19), (0.06, -0.028, 0.19), (0.06, -0.025, 0.19), (-0.06, -0.025, 0.19)], 1)
    return p.objeto("deco_nv_datapad")


def nv_cristal_datos():
    p = Pieza([NV_BRONCE_OSC, NV_HOLO, NV_CRISTAL, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.07, 0.08, 0.03, 0, lados=6)
    p.cil(0, 0, 0.03, 0.04, 0.04, 0.02, 3, lados=6)
    p.tubo((0, 0, 0.05), (0, 0, 0.20), 0.022, 0.022, 1, lados=6)
    p.tubo((0, 0, 0.20), (0, 0, 0.24), 0.022, 0.002, 1, lados=6)
    p.tubo((0, 0, 0.04), (0, 0, 0.23), 0.034, 0.034, 2, lados=6)
    return p.objeto("deco_nv_cristal_datos")


def nv_escaner_mano():
    p = Pieza([NV_GRIS_CL, NV_NEGRO, NV_PANT_VERDE, NV_LUZ_ROJA])
    p.caja(0, 0, 0.0, 0.08, 0.20, 0.035, 0)
    p.caja(0, 0.03, 0.035, 0.06, 0.07, 0.004, 2)
    p.caja(0, -0.06, 0.035, 0.05, 0.05, 0.008, 1)
    p.tubo((0, 0.10, 0.018), (0, 0.14, 0.018), 0.016, 0.022, 1, lados=10)
    p.cil(0, -0.08, 0.043, 0.006, 0.006, 0.004, 3, lados=6)
    return p.objeto("deco_nv_escaner_mano")


def nv_antena_comunicaciones():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_BLANCO, NV_LUZ_ROJA])
    p.cil(0, 0, 0.0, 0.10, 0.10, 0.04, 1, lados=14)
    p.tubo((0, 0, 0.04), (0, 0, 0.30), 0.014, 0.014, 0)
    p.tubo((0, 0, 0.30), (0, 0.04, 0.36), 0.012, 0.012, 0)
    nv_torno_plato = [(0.01, 0.0), (0.08, 0.02), (0.14, 0.06), (0.15, 0.07)]
    for (r0, z0), (r1, z1) in zip(nv_torno_plato, nv_torno_plato[1:]):
        p.tubo((0, 0.04 + z0, 0.36), (0, 0.04 + z1, 0.36), r0, r1, 2, lados=18)
    p.tubo((0, 0.06, 0.36), (0, 0.16, 0.36), 0.004, 0.004, 1, lados=5)
    p.esfera(0, 0.17, 0.36, 0.010, 3, lados=6, anillos=4)
    return p.objeto("deco_nv_antena_comunicaciones")


def nv_servidor_datos():
    p = Pieza([NV_GRIS_OSC, NV_NEGRO, NV_LUZ_VERDE, NV_LUZ_AMBAR, NV_GRIS])
    p.caja(0, 0, 0.0, 0.46, 0.40, 0.70, 0)
    for k in range(6):
        z = 0.06 + k * 0.105
        p.caja(0, 0.201, z, 0.40, 0.006, 0.08, 1)
        for j in range(4):
            p.caja(-0.16 + j * 0.03, 0.205, z + 0.03, 0.012, 0.004, 0.012, 2 if (j + k) % 3 else 3)
        p.caja(0.12, 0.205, z + 0.02, 0.10, 0.004, 0.04, 4)
    return p.objeto("deco_nv_servidor_datos")


def nv_soldador():
    p = Pieza([NV_AMARILLO, NV_GRIS_OSC, NV_NEGRO, NV_LUZ_AMBAR, NV_GRIS_CL])
    p.caja(0, 0, 0.0, 0.26, 0.18, 0.18, 0)
    p.caja(0, 0.091, 0.04, 0.20, 0.004, 0.10, 1)
    p.cil(-0.06, 0.09, 0.08, 0.025, 0.025, 0.012, 3, lados=10)
    p.tubo((0.12, 0.0, 0.10), (0.22, 0.10, 0.02), 0.010, 0.010, 2)
    p.tubo((0.22, 0.10, 0.02), (0.34, 0.12, 0.02), 0.018, 0.012, 4, lados=8)
    p.tubo((0.34, 0.12, 0.02), (0.38, 0.12, 0.02), 0.005, 0.002, 1, lados=6)
    p.tubo((-0.10, 0, 0.18), (0.10, 0, 0.18), 0.010, 0.010, 1)
    return p.objeto("deco_nv_soldador")


def nv_pieza_hiperimpulsor():
    p = Pieza([NV_GRIS, NV_BRONCE, NV_GRIS_OSC, NV_HOLO, NV_NARANJA])
    p.tubo((-0.30, 0, 0.16), (0.30, 0, 0.16), 0.14, 0.14, 0, lados=16)
    for x in (-0.24, -0.12, 0.0, 0.12, 0.24):
        p.tubo((x - 0.015, 0, 0.16), (x + 0.015, 0, 0.16), 0.16, 0.16, 1, lados=16)
    p.tubo((0.30, 0, 0.16), (0.36, 0, 0.16), 0.10, 0.06, 2, lados=14)
    p.tubo((-0.36, 0, 0.16), (-0.30, 0, 0.16), 0.06, 0.10, 2, lados=14)
    p.caja(0, 0.13, 0.20, 0.18, 0.03, 0.06, 3)
    for x in (-0.20, 0.20):
        p.caja(x, 0, 0.0, 0.08, 0.26, 0.04, 2)
    p.caja(0.08, -0.14, 0.24, 0.10, 0.012, 0.04, 4)
    return p.objeto("deco_nv_pieza_hiperimpulsor")


def nv_bobina_reactor():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_HOLO, NV_GRIS_CL])
    p.cil(0, 0, 0.0, 0.14, 0.14, 0.05, 0, lados=16)
    p.cil(0, 0, 0.05, 0.04, 0.04, 0.34, 2, lados=10)
    for k in range(10):
        p.anillo(0, 0, 0.07 + k * 0.03, 0.07, 0.009, 1, seg=16, lados=4)
    p.cil(0, 0, 0.39, 0.12, 0.10, 0.04, 0, lados=16)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((math.cos(a) * 0.11, math.sin(a) * 0.11, 0.05), (math.cos(a) * 0.09, math.sin(a) * 0.09, 0.39), 0.010, 0.010, 3)
    return p.objeto("deco_nv_bobina_reactor")


def nv_condensador():
    p = Pieza([NV_AZUL, NV_GRIS_OSC, NV_BLANCO, NV_LUZ_AMBAR])
    for k in range(3):
        x = (k - 1) * 0.10
        p.cil(x, 0, 0.0, 0.045, 0.045, 0.28, 0, lados=14)
        p.cil(x, 0, 0.28, 0.035, 0.035, 0.02, 1, lados=12)
        p.caja(x, 0.044, 0.10, 0.03, 0.004, 0.10, 2)
    p.caja(0, 0, 0.0, 0.34, 0.12, 0.03, 1)
    p.tubo((-0.10, 0, 0.30), (0.10, 0, 0.30), 0.008, 0.008, 3, lados=6)
    return p.objeto("deco_nv_condensador")


def nv_brazo_mecanico():
    p = Pieza([NV_NARANJA, NV_GRIS_OSC, NV_GRIS_CL, NV_NEGRO])
    p.cil(0, 0, 0.0, 0.12, 0.12, 0.04, 1, lados=14)
    p.cil(0, 0, 0.04, 0.06, 0.06, 0.08, 0, lados=12)
    p.tubo((0, 0, 0.12), (0.08, 0.04, 0.38), 0.03, 0.03, 0)
    p.esfera(0.08, 0.04, 0.38, 0.04, 1, lados=10, anillos=5)
    p.tubo((0.08, 0.04, 0.38), (0.24, 0.10, 0.30), 0.025, 0.022, 0)
    p.esfera(0.24, 0.10, 0.30, 0.03, 1, lados=8, anillos=5)
    p.tubo((0.24, 0.10, 0.30), (0.28, 0.14, 0.24), 0.012, 0.010, 2)
    for s in (-1, 1):
        p.tubo((0.28, 0.14, 0.24), (0.30 + s * 0.02, 0.18, 0.20), 0.006, 0.004, 3, lados=5)
    return p.objeto("deco_nv_brazo_mecanico")


CATALOGO += [
    ("nv_caja_carga_pequena", nv_caja_carga_pequena, "Caja de carga pequeña", "nave_bodega", "suelo", "nave"),
    ("nv_cajas_apiladas", nv_cajas_apiladas, "Cajas de carga apiladas", "nave_bodega", "suelo", "nave"),
    ("nv_contenedor_estanco", nv_contenedor_estanco, "Contenedor estanco", "nave_bodega", "suelo", "nave"),
    ("nv_barril_combustible", nv_barril_combustible, "Barril de combustible", "nave_bodega", "suelo", "nave"),
    ("nv_bulto_red", nv_bulto_red, "Bulto en red de carga", "nave_bodega", "suelo", "nave"),
    ("nv_saco_raciones", nv_saco_raciones, "Saco de raciones", "nave_bodega", "suelo", "nave"),
    ("nv_lingotes", nv_lingotes, "Palé de lingotes", "nave_bodega", "suelo", "nave"),
    ("nv_muestra_mineral", nv_muestra_mineral, "Muestra de mineral en vitrina", "nave_bodega", "suelo", "nave"),
    ("nv_caja_especias", nv_caja_especias, "Caja de especias de contrabando", "nave_bodega", "suelo", "nave"),
    ("nv_maletin_blindado", nv_maletin_blindado, "Maletín blindado", "nave_bodega", "suelo", "nave"),
    ("nv_caja_municion", nv_caja_municion, "Caja de munición", "nave_bodega", "suelo", "nave"),
    ("nv_contenedor_criogenico", nv_contenedor_criogenico, "Contenedor criogénico", "nave_bodega", "suelo", "nave"),
    ("nv_caja_suministros", nv_caja_suministros, "Caja de suministros", "nave_bodega", "suelo", "nave"),
    ("nv_dispensador_bebidas", nv_dispensador_bebidas, "Dispensador de bebidas", "nave_cocina", "suelo", "nave"),
    ("nv_cafetera", nv_cafetera, "Cafetera de a bordo", "nave_cocina", "suelo", "nave"),
    ("nv_bandeja_raciones", nv_bandeja_raciones, "Bandeja de raciones", "nave_cocina", "suelo", "nave"),
    ("nv_botella_licor", nv_botella_licor, "Botella de licor azul", "nave_cocina", "suelo", "nave"),
    ("nv_juego_copas", nv_juego_copas, "Juego de copas", "nave_cocina", "suelo", "nave"),
    ("nv_jarra_metal", nv_jarra_metal, "Jarra de metal", "nave_cocina", "suelo", "nave"),
    ("nv_cesta_frutas", nv_cesta_frutas, "Cesta de frutas exóticas", "nave_cocina", "suelo", "nave"),
    ("nv_olla_caldo", nv_olla_caldo, "Olla de caldo", "nave_cocina", "suelo", "nave"),
    ("nv_calentador_raciones", nv_calentador_raciones, "Calentador de raciones", "nave_cocina", "suelo", "nave"),
    ("nv_dispensador_agua", nv_dispensador_agua, "Dispensador de agua", "nave_cocina", "suelo", "nave"),
    ("nv_especiero", nv_especiero, "Especiero de galera", "nave_cocina", "suelo", "nave"),
    ("nv_hervidor_te", nv_hervidor_te, "Hervidor de té y tazas", "nave_cocina", "suelo", "nave"),
    ("nv_holoproyector", nv_holoproyector, "Holoproyector de mensajes", "nave_tecnologia", "suelo", "nave"),
    ("nv_terminal_portatil", nv_terminal_portatil, "Terminal portátil", "nave_tecnologia", "suelo", "nave"),
    ("nv_datapad", nv_datapad, "Datapad en atril", "nave_tecnologia", "suelo", "nave"),
    ("nv_cristal_datos", nv_cristal_datos, "Cristal de datos", "nave_tecnologia", "suelo", "nave"),
    ("nv_escaner_mano", nv_escaner_mano, "Escáner de mano", "nave_tecnologia", "suelo", "nave"),
    ("nv_antena_comunicaciones", nv_antena_comunicaciones, "Antena de comunicaciones", "nave_tecnologia", "suelo", "nave"),
    ("nv_servidor_datos", nv_servidor_datos, "Bastidor de datos", "nave_tecnologia", "suelo", "nave"),
    ("nv_soldador", nv_soldador, "Equipo de soldadura", "nave_tecnologia", "suelo", "nave"),
    ("nv_pieza_hiperimpulsor", nv_pieza_hiperimpulsor, "Pieza de hiperimpulsor", "nave_tecnologia", "suelo", "nave"),
    ("nv_bobina_reactor", nv_bobina_reactor, "Bobina de reactor", "nave_tecnologia", "suelo", "nave"),
    ("nv_condensador", nv_condensador, "Banco de condensadores", "nave_tecnologia", "suelo", "nave"),
    ("nv_brazo_mecanico", nv_brazo_mecanico, "Brazo mecánico de taller", "nave_tecnologia", "suelo", "nave"),
]
