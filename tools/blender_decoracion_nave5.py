# Decoracion PARA NAVES, segunda serie, parte 2 de 3 (tanda 5): mas cocina,
# tecnologia, droides y enfermeria. Mismas reglas que blender_decoracion_nave1.py.

NV_QUESO = material("dnave_queso", (0.92, 0.74, 0.30), 0.7)
NV_QUESO_AZUL = material("dnave_queso_azul", (0.70, 0.78, 0.85), 0.7)
NV_PAN_ALIEN = material("dnave_pan_alien", (0.62, 0.38, 0.52), 0.9)
NV_ESPUMA = material("dnave_espuma", (0.95, 0.92, 0.80), 0.8)
NV_ACEITUNA = material("dnave_conserva_verde", (0.40, 0.55, 0.20), 0.4, 0.0, None, 0.0, 0.85)
NV_CONSERVA_ROJA = material("dnave_conserva_roja", (0.70, 0.18, 0.12), 0.4, 0.0, None, 0.0, 0.85)
NV_PLACA = material("dnave_placa_circuito", (0.08, 0.35, 0.18), 0.5)
NV_CAMPO = material("dnave_campo_fuerza", (0.45, 0.75, 1.0), 0.1, 0.0, (0.25, 0.55, 1.0), 2.5, 0.35)
NV_ESTRELLAS = material("dnave_estrellas", (1.0, 0.95, 0.8), 0.3, 0.0, (1.0, 0.9, 0.7), 6.0)


def nv_platos(p, cx, cy, z0, n, r, mi, mi_borde):
    for k in range(n):
        p.cil(cx, cy, z0 + k * 0.014, r * 0.7, r, 0.012, mi, lados=18)
        p.anillo(cx, cy, z0 + k * 0.014 + 0.012, r - 0.004, 0.003, mi_borde, seg=18, lados=4)


# ================================ COCINA ================================

def nv_samovar():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_NEGRO, NV_LUZ_AMBAR])
    for k in range(4):
        a = math.pi * k / 2 + 0.4
        p.tubo((math.cos(a) * 0.07, math.sin(a) * 0.07, 0.06), (math.cos(a) * 0.11, math.sin(a) * 0.11, 0.0), 0.012, 0.012, 1, lados=6)
    nv_torno(p, [(0.08, 0.05), (0.13, 0.10), (0.14, 0.26), (0.10, 0.34), (0.05, 0.37), (0.06, 0.40)], 0, 18)
    p.cil(0, 0, 0.40, 0.05, 0.03, 0.05, 1, lados=12)
    p.cil(0, 0, 0.45, 0.06, 0.06, 0.012, 0, lados=12)
    p.tubo((0.13, 0, 0.12), (0.19, 0, 0.12), 0.012, 0.010, 1, lados=8)
    p.tubo((0.19, 0, 0.12), (0.19, 0, 0.09), 0.010, 0.006, 1, lados=8)
    for s in (-1, 1):
        p.tubo((s * 0.13, 0, 0.28), (s * 0.18, 0, 0.26), 0.008, 0.008, 2, lados=6)
    p.cil(0, 0.13, 0.08, 0.02, 0.02, 0.004, 3, lados=10)
    return p.objeto("deco_nv_samovar")


def nv_tabla_quesos():
    p = Pieza([NV_MADERA, NV_QUESO, NV_QUESO_AZUL, NV_FRUTA_1, NV_GRIS_CL])
    p.caja(0, 0, 0.0, 0.40, 0.26, 0.02, 0)
    p.tubo((0.20, 0, 0.01), (0.28, 0, 0.01), 0.015, 0.015, 0, lados=8)
    p.hexa([(-0.14, -0.08, 0.02), (0.0, -0.08, 0.02), (0.0, -0.08, 0.02), (-0.14, 0.04, 0.02),
            (-0.14, -0.08, 0.08), (0.0, -0.08, 0.08), (0.0, -0.08, 0.08), (-0.14, 0.04, 0.08)], 1)
    p.cil(0.08, 0.04, 0.02, 0.06, 0.06, 0.05, 2, lados=16)
    for k in range(5):
        p.esfera(-0.02 + k * 0.025, 0.08 - (k % 2) * 0.02, 0.035, 0.014, 3, lados=6, anillos=4)
    p.tubo((0.10, -0.08, 0.025), (0.17, -0.10, 0.025), 0.004, 0.004, 4, lados=4)
    return p.objeto("deco_nv_tabla_quesos")


def nv_panes_alien():
    p = Pieza([NV_TELA, NV_PAN_ALIEN, NV_RACION, NV_MADERA])
    nv_torno(p, [(0.14, 0.0), (0.18, 0.05), (0.20, 0.08)], 3, 16)
    for (x, y, a, l) in ((-0.05, 0.02, 0.3, 0.14), (0.06, -0.03, -0.4, 0.12), (0.0, 0.07, 1.4, 0.10)):
        c, s = math.cos(a), math.sin(a)
        p.tubo((x - c * l / 2, y - s * l / 2, 0.07), (x + c * l / 2, y + s * l / 2, 0.07), 0.035, 0.035, 1 if a > 0 else 2, lados=10)
        for sg in (-1, 1):
            p.esfera(x + sg * c * l / 2, y + sg * s * l / 2, 0.07, 0.035, 1 if a > 0 else 2, lados=10, anillos=5)
    p.caja(0, 0, 0.0, 0.30, 0.30, 0.004, 0)
    return p.objeto("deco_nv_panes_alien")


def nv_barril_cerveza():
    p = Pieza([NV_MADERA, NV_BRONCE_OSC, NV_BRONCE, NV_GRIS_OSC])
    for x in (-0.16, 0.16):
        p.caja(x, 0, 0.0, 0.05, 0.30, 0.08, 3)
    p.tubo((-0.22, 0, 0.22), (0.22, 0, 0.22), 0.16, 0.16, 0, lados=16)
    for x in (-0.22, 0.22):
        p.tubo((x, 0, 0.22), (x + (0.005 if x > 0 else -0.005), 0, 0.22), 0.14, 0.14, 0, lados=16)
    for x in (-0.15, 0.0, 0.15):
        p.anillo(x, 0, 0.22, 0.17 if x == 0.0 else 0.165, 0.008, 1, seg=16, plano="yz", lados=4)
    p.tubo((0.225, 0, 0.18), (0.29, 0, 0.18), 0.012, 0.012, 2, lados=8)
    p.tubo((0.29, 0, 0.18), (0.29, 0, 0.14), 0.010, 0.010, 2, lados=8)
    p.tubo((0.27, 0, 0.19), (0.27, 0, 0.26), 0.008, 0.012, 3, lados=6)
    return p.objeto("deco_nv_barril_cerveza")


def nv_frutero_colgante():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_FRUTA_1, NV_FRUTA_2, NV_FRUTA_3])
    p.cil(0, 0, 0.58, 0.04, 0.04, 0.02, 1, lados=10)
    p.tubo((0, 0, 0.58), (0, 0, 0.48), 0.004, 0.004, 0, lados=4)
    for (z, r, n) in ((0.12, 0.15, 3), (0.34, 0.11, 2)):
        nv_torno(p, [(r * 0.2, z), (r * 0.8, z + 0.03), (r, z + 0.06)], 0, 14)
        p.anillo(0, 0, z + 0.06, r, 0.004, 0, seg=14, lados=4)
        for k in range(3):
            a = 2 * math.pi * k / 3
            p.tubo((math.cos(a) * r, math.sin(a) * r, z + 0.06), (0, 0, 0.48), 0.003, 0.003, 1, lados=4)
        for k in range(n + 2):
            a = 2 * math.pi * k / (n + 2)
            p.esfera(math.cos(a) * r * 0.45, math.sin(a) * r * 0.45, z + 0.07, 0.035, 2 + k % 3, lados=8, anillos=5)
    return p.objeto("deco_nv_frutero_colgante")


def nv_sarten():
    p = Pieza([NV_GRIS_OSC, NV_NEGRO, NV_CALDO, NV_FRUTA_2])
    p.cil(0, 0, 0.0, 0.11, 0.13, 0.05, 0, lados=18)
    p.cil(0, 0, 0.006, 0.105, 0.105, 0.004, 2, lados=18)
    p.tubo((0.13, 0, 0.04), (0.34, 0, 0.06), 0.012, 0.014, 1, lados=8)
    for (x, y) in ((0.03, 0.03), (-0.04, -0.02)):
        p.esfera(x, y, 0.012, 0.03, 3, lados=8, anillos=4, achat=0.3)
    return p.objeto("deco_nv_sarten")


def nv_cuchillos_iman():
    p = Pieza([NV_MADERA, NV_GRIS_CL, NV_NEGRO, NV_GRIS_OSC])
    p.caja(0, 0.02, 0.20, 0.50, 0.04, 0.05, 0)
    for k in range(5):
        x = -0.18 + k * 0.09
        l = 0.14 + (k % 3) * 0.03
        p.caja(x, 0.045, 0.20 - l + 0.02, 0.03 + (k % 2) * 0.01, 0.004, l, 1)
        p.caja(x, 0.045, 0.22, 0.02, 0.018, 0.10, 2)
    return p.objeto("deco_nv_cuchillos_iman")


def nv_tarros_conserva():
    p = Pieza([NV_CRISTAL, NV_ACEITUNA, NV_CONSERVA_ROJA, NV_LIQ_AMBAR, NV_BRONCE])
    for k, (x, y, r, h) in enumerate(((-0.08, 0.0, 0.045, 0.14), (0.02, 0.03, 0.05, 0.11), (0.10, -0.02, 0.04, 0.16), (0.0, -0.08, 0.035, 0.09))):
        nv_torno_en(p, x, y, [(r, 0.0), (r, h), (r * 0.8, h + 0.01)], 0, 12)
        nv_torno_en(p, x, y, [(r - 0.004, 0.004), (r - 0.004, h * 0.8)], 1 + k % 3, 12)
        p.cil(x, y, h + 0.01, r * 0.85, r * 0.85, 0.02, 4, lados=12)
    return p.objeto("deco_nv_tarros_conserva")


def nv_platos_apilados():
    p = Pieza([NV_BLANCO, NV_AZUL, NV_GRIS_CL])
    nv_platos(p, -0.08, 0.0, 0.0, 6, 0.12, 0, 1)
    nv_platos(p, 0.14, 0.06, 0.0, 3, 0.09, 0, 1)
    for k in range(3):
        p.cil(0.14, -0.10, k * 0.05, 0.035, 0.045, 0.05, 2, lados=12)
    return p.objeto("deco_nv_platos_apilados")


def nv_coctelera():
    p = Pieza([NV_GRIS_CL, NV_CRISTAL, NV_LIQ_AZUL, NV_LIQ_AMBAR, NV_FRUTA_3, NV_BRONCE])
    p.caja(0, 0, 0.0, 0.34, 0.20, 0.01, 5)
    nv_torno_en(p, -0.09, 0.0, [(0.035, 0.01), (0.04, 0.12), (0.045, 0.16), (0.03, 0.20), (0.012, 0.22)], 0, 14)
    for (x, mi) in ((0.02, 2), (0.11, 3)):
        nv_torno_en(p, x, 0.02, [(0.018, 0.01), (0.004, 0.06), (0.004, 0.08), (0.04, 0.12)], 1, 12)
        nv_torno_en(p, x, 0.02, [(0.004, 0.08), (0.034, 0.115)], mi, 12)
    p.esfera(0.13, 0.04, 0.125, 0.014, 4, lados=6, anillos=4)
    return p.objeto("deco_nv_coctelera")


# =============================== TECNOLOGIA ===============================

def nv_holomonitor_pared():
    p = Pieza([NV_GRIS_OSC, NV_PANT_AZUL, NV_HOLO, NV_LUZ_AMBAR, NV_NEGRO])
    p.caja(0, 0.02, 0.0, 0.80, 0.04, 0.48, 0)
    p.caja(0, 0.041, 0.03, 0.74, 0.004, 0.42, 1)
    for k in range(8):
        h = 0.05 + (k * 37 % 11) * 0.02
        p.caja(-0.28 + k * 0.05, 0.045, 0.06, 0.03, 0.002, h, 2)
    for k in range(12):
        t = k / 11
        p.caja(0.08 + t * 0.26, 0.045, 0.30 + math.sin(t * 6) * 0.05, 0.02, 0.002, 0.006, 3)
    p.caja(0, 0.06, -0.03, 0.10, 0.04, 0.03, 4)
    return p.objeto("deco_nv_holomonitor_pared")


def nv_consola_diagnostico():
    p = Pieza([NV_AMARILLO, NV_GRIS_OSC, NV_PANT_VERDE, NV_NEGRO, NV_NARANJA])
    p.hexa([(-0.20, -0.14, 0.0), (0.20, -0.14, 0.0), (0.20, 0.14, 0.0), (-0.20, 0.14, 0.0),
            (-0.18, -0.12, 0.26), (0.18, -0.12, 0.26), (0.18, 0.02, 0.26), (-0.18, 0.02, 0.26)], 0)
    # La cara de delante va de y=0.14 abajo a y=0.02 arriba: la pantalla la sigue.
    nv_pantalla(p, 0, 0.101, 0.08, 0.26, 0.14, 1, 2, inclina=0.065)
    p.tubo((0.20, 0.0, 0.08), (0.34, 0.10, 0.02), 0.01, 0.01, 3, lados=6)
    p.tubo((0.34, 0.10, 0.02), (0.40, 0.12, 0.02), 0.02, 0.016, 4, lados=8)
    p.tubo((-0.20, 0.0, 0.08), (-0.34, 0.08, 0.01), 0.008, 0.008, 3, lados=6)
    for k in range(4):
        p.caja(-0.09 + k * 0.06, 0.13, 0.02, 0.03, 0.02, 0.025, 4 if k % 2 else 1)
    return p.objeto("deco_nv_consola_diagnostico")


def nv_repetidor_senal():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_LUZ_ROJA, NV_BLANCO])
    p.caja(0, 0, 0.0, 0.24, 0.18, 0.30, 0)
    p.caja(0, 0.091, 0.04, 0.20, 0.004, 0.22, 1)
    for k in range(4):
        p.caja(0, 0.095, 0.08 + k * 0.05, 0.14, 0.004, 0.012, 3)
    for x in (-0.08, 0.08):
        p.tubo((x, 0, 0.30), (x * 1.5, 0, 0.62), 0.006, 0.004, 1, lados=5)
        p.esfera(x * 1.5, 0, 0.625, 0.01, 2, lados=6, anillos=4)
    return p.objeto("deco_nv_repetidor_senal")


def nv_placas_circuito():
    p = Pieza([NV_GRIS_OSC, NV_PLACA, NV_ORO, NV_NEGRO, NV_LUZ_VERDE])
    p.caja(0, 0, 0.0, 0.34, 0.18, 0.03, 0)
    for k in range(5):
        x = -0.12 + k * 0.06
        p.caja(x, 0, 0.03, 0.012, 0.16, 0.16, 1)
        p.caja(x, 0, 0.19, 0.014, 0.16, 0.01, 2)
        p.caja(x + 0.008, -0.03, 0.08, 0.004, 0.05, 0.04, 3)
        p.caja(x + 0.008, 0.04, 0.12, 0.004, 0.02, 0.02, 4)
    return p.objeto("deco_nv_placas_circuito")


def nv_proyector_estrellas():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_ESTRELLAS, NV_NEGRO])
    p.cil(0, 0, 0.0, 0.09, 0.10, 0.04, 0, lados=14)
    p.tubo((0, 0, 0.04), (0, 0, 0.14), 0.02, 0.02, 1)
    p.esfera(0, 0, 0.24, 0.11, 3, lados=16, anillos=9)
    for k in range(26):
        a = k * 2.4
        z = -0.9 + (k / 25) * 1.8
        r = math.sqrt(max(0.0, 1 - z * z))
        p.esfera(math.cos(a) * r * 0.11, math.sin(a) * r * 0.11, 0.24 + z * 0.11, 0.008, 2, lados=5, anillos=3)
    p.anillo(0, 0, 0.24, 0.115, 0.006, 1, seg=20, lados=4)
    return p.objeto("deco_nv_proyector_estrellas")


def nv_escaner_carga():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_HOLO_ROJO, NV_PANT_AMBAR])
    for x in (-0.24, 0.24):
        p.caja(x, 0, 0.0, 0.06, 0.12, 0.60, 0)
    p.caja(0, 0, 0.56, 0.54, 0.12, 0.06, 0)
    p.caja(0, 0, 0.0, 0.54, 0.16, 0.03, 1)
    p.caja(0, 0, 0.30, 0.42, 0.004, 0.004, 2)
    p.caja(0, 0.0, 0.03, 0.42, 0.004, 0.53, 2)
    nv_pantalla(p, 0.24, 0.06, 0.40, 0.05, 0.08, 1, 3)
    return p.objeto("deco_nv_escaner_carga")


def nv_cargador_droide():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_LUZ_VERDE, NV_AMARILLO, NV_NEGRO])
    p.cil(0, 0.05, 0.0, 0.24, 0.24, 0.03, 1, lados=20)
    p.cil(0, 0.05, 0.03, 0.20, 0.20, 0.004, 3, lados=20)
    p.caja(0, -0.22, 0.0, 0.30, 0.08, 0.62, 0)
    p.caja(0, -0.179, 0.10, 0.20, 0.004, 0.40, 1)
    for k in range(5):
        p.caja(0, -0.175, 0.14 + k * 0.07, 0.12, 0.004, 0.04, 2 if k < 3 else 1)
    p.tubo((0.10, -0.18, 0.50), (0.12, -0.05, 0.40), 0.012, 0.012, 4, lados=6)
    return p.objeto("deco_nv_cargador_droide")


def nv_emisor_campo():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_CAMPO, NV_LUZ_AMBAR])
    for x in (-0.30, 0.30):
        p.cil(x, 0, 0.0, 0.06, 0.05, 0.08, 0, lados=10)
        p.cil(x, 0, 0.08, 0.025, 0.025, 0.40, 1, lados=10)
        p.esfera(x, 0, 0.50, 0.035, 3, lados=10, anillos=5)
    p.caja(0, 0, 0.08, 0.56, 0.006, 0.40, 2)
    return p.objeto("deco_nv_emisor_campo")


def nv_amplificador_sensor():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_HOLO, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.14, 0.14, 0.04, 1, lados=16)
    p.cil(0, 0, 0.04, 0.10, 0.06, 0.20, 0, lados=16)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.lamina((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.22), (math.cos(a), math.sin(a), 0.6), 0.04, 0.14, 0.006, 3, punta=0.5)
    p.esfera(0, 0, 0.26, 0.04, 2, lados=10, anillos=6)
    return p.objeto("deco_nv_amplificador_sensor")


def nv_radio_antigua():
    p = Pieza([NV_MADERA, NV_TELA, NV_BRONCE, NV_PANT_AMBAR, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.34, 0.16, 0.20, 0)
    for k in range(10):
        a0 = math.pi * k / 10
        a1 = math.pi * (k + 1) / 10
        p.hexa([(math.cos(a0) * 0.17, -0.08, 0.20 + math.sin(a0) * 0.10), (math.cos(a1) * 0.17, -0.08, 0.20 + math.sin(a1) * 0.10),
                (math.cos(a1) * 0.17, 0.08, 0.20 + math.sin(a1) * 0.10), (math.cos(a0) * 0.17, 0.08, 0.20 + math.sin(a0) * 0.10),
                (0, -0.08, 0.20), (0, -0.08, 0.20), (0, 0.08, 0.20), (0, 0.08, 0.20)], 0)
    p.caja(-0.05, 0.081, 0.06, 0.16, 0.004, 0.16, 1)
    p.caja(0.11, 0.081, 0.14, 0.08, 0.004, 0.03, 3)
    for z in (0.05, 0.09):
        p.tubo((0.11, 0.08, z), (0.11, 0.10, z), 0.016, 0.016, 2, lados=10)
    return p.objeto("deco_nv_radio_antigua")


# ================================ DROIDES ================================

def nv_droide_mensajero():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_OJO_AMBAR, NV_AZUL_DROIDE])
    p.cil(0, 0, 0.0, 0.08, 0.10, 0.02, 1, lados=12)
    p.esfera(0, 0, 0.14, 0.11, 0, lados=16, anillos=9)
    p.anillo(0, 0, 0.14, 0.112, 0.008, 3, seg=18, lados=4)
    p.esfera(0, 0.09, 0.17, 0.028, 2, lados=8, anillos=5)
    for s in (-1, 1):
        p.tubo((s * 0.10, 0, 0.14), (s * 0.16, 0, 0.14), 0.02, 0.012, 1, lados=8)
    p.tubo((0, -0.02, 0.24), (0, -0.04, 0.32), 0.004, 0.003, 1, lados=4)
    return p.objeto("deco_nv_droide_mensajero")


def nv_droide_camarero():
    p = Pieza([NV_BLANCO, NV_ORO, NV_GRIS_OSC, NV_OJO_AMBAR, NV_CRISTAL, NV_LIQ_AZUL])
    p.cil(0, 0, 0.0, 0.14, 0.16, 0.06, 2, lados=16)
    p.cil(0, 0, 0.06, 0.10, 0.09, 0.44, 0, lados=16)
    p.anillo(0, 0, 0.30, 0.1, 0.008, 1, seg=16, lados=4)
    p.esfera(0, 0, 0.56, 0.08, 0, lados=14, anillos=7, achat=0.8)
    p.caja(0, 0.07, 0.56, 0.08, 0.02, 0.02, 3)
    for s in (-1, 1):
        p.tubo((s * 0.09, 0, 0.44), (s * 0.14, 0.12, 0.40), 0.012, 0.010, 2, lados=6)
    p.cil(0, 0.16, 0.40, 0.14, 0.14, 0.01, 1, lados=18)
    for (x, mi) in ((-0.05, 4), (0.05, 5)):
        p.cil(x, 0.17, 0.41, 0.025, 0.03, 0.08, 4, lados=10)
        p.cil(x, 0.17, 0.415, 0.02, 0.022, 0.05, mi, lados=10)
    return p.objeto("deco_nv_droide_camarero")


def nv_droide_reparacion():
    p = Pieza([NV_NARANJA, NV_GRIS_OSC, NV_GRIS_CL, NV_OJO_AMBAR, NV_NEGRO])
    p.caja(0, 0, 0.05, 0.30, 0.22, 0.20, 0)
    for s in (-1, 1):
        p.tubo((s * 0.16, -0.06, 0.05), (s * 0.18, -0.06, 0.05), 0.05, 0.05, 4, lados=10)
        p.tubo((s * 0.16, 0.06, 0.05), (s * 0.18, 0.06, 0.05), 0.05, 0.05, 4, lados=10)
    p.cil(0, 0, 0.25, 0.07, 0.06, 0.08, 1, lados=12)
    p.caja(0, 0.02, 0.33, 0.14, 0.10, 0.08, 2)
    p.caja(0, 0.071, 0.35, 0.10, 0.004, 0.03, 3)
    for s in (-1, 1):
        p.tubo((s * 0.12, 0.08, 0.20), (s * 0.18, 0.20, 0.28), 0.014, 0.012, 2, lados=6)
        p.tubo((s * 0.18, 0.20, 0.28), (s * 0.16, 0.30, 0.20), 0.012, 0.010, 2, lados=6)
        p.tubo((s * 0.16, 0.30, 0.20), (s * 0.16, 0.34, 0.18), 0.006, 0.003, 1, lados=5)
    return p.objeto("deco_nv_droide_reparacion")


def nv_droide_seguridad():
    p = Pieza([NV_NEGRO, NV_GRIS_OSC, NV_OJO_ROJO, NV_GRIS])
    p.cil(0, 0, 0.0, 0.10, 0.12, 0.03, 1, lados=10)
    p.tubo((0, 0, 0.03), (0, 0, 0.14), 0.01, 0.01, 3, lados=6)
    p.esfera(0, 0, 0.26, 0.12, 0, lados=16, anillos=8)
    p.anillo(0, 0, 0.26, 0.125, 0.012, 1, seg=20, lados=5)
    for k in range(3):
        a = -0.4 + k * 0.4
        p.esfera(math.sin(a) * 0.12, math.cos(a) * 0.12, 0.27, 0.018, 2, lados=6, anillos=4)
    for k in range(3):
        a = 2 * math.pi * k / 3 + math.pi / 2
        p.lamina((math.cos(a) * 0.1, math.sin(a) * 0.1, 0.30), (math.cos(a), math.sin(a), 0.8), 0.04, 0.10, 0.008, 3, punta=0.3)
    return p.objeto("deco_nv_droide_seguridad")


def nv_piernas_droide():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_BRONCE, NV_MADERA])
    p.caja(0, 0, 0.0, 0.40, 0.24, 0.03, 3)
    for s in (-1, 1):
        x = s * 0.09
        p.caja(x, 0.02, 0.03, 0.08, 0.16, 0.04, 1)
        p.tubo((x, 0.0, 0.07), (x, -0.02, 0.30), 0.028, 0.03, 0, lados=10)
        p.esfera(x, -0.02, 0.31, 0.035, 2, lados=10, anillos=5)
        p.tubo((x, -0.02, 0.31), (x, 0.0, 0.56), 0.035, 0.03, 0, lados=10)
        p.tubo((x - s * 0.01, 0.0, 0.08), (x - s * 0.01, -0.03, 0.28), 0.004, 0.004, 1, lados=4)
    p.caja(0, 0.0, 0.56, 0.26, 0.10, 0.06, 1)
    return p.objeto("deco_nv_piernas_droide")


def nv_cupula_astromecanico():
    p = Pieza([NV_MADERA, NV_GRIS_CL, NV_AZUL_DROIDE, NV_OJO_ROJO, NV_NEGRO, NV_HOLO])
    p.cil(0, 0, 0.0, 0.12, 0.13, 0.05, 0, lados=16)
    p.cil(0, 0, 0.05, 0.13, 0.13, 0.03, 4, lados=18)
    p.esfera(0, 0, 0.08, 0.15, 1, lados=18, anillos=9, achat=0.75)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        p.caja_rot(math.cos(a) * 0.105, math.sin(a) * 0.105, 0.14, 0.05, 0.03, 0.04, a + math.pi / 2, 2)
    p.caja(0, 0.12, 0.14, 0.05, 0.04, 0.05, 4)
    p.esfera(0, 0.135, 0.16, 0.018, 3, lados=6, anillos=4)
    p.caja(0.06, 0.11, 0.12, 0.03, 0.03, 0.02, 5)
    return p.objeto("deco_nv_cupula_astromecanico")


# =============================== ENFERMERIA ===============================

def nv_monitor_constantes():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_NEGRO, NV_LUZ_VERDE, NV_LUZ_ROJA])
    for k in range(4):
        a = math.pi * k / 2 + 0.4
        p.tubo((0, 0, 0.06), (math.cos(a) * 0.20, math.sin(a) * 0.20, 0.03), 0.012, 0.012, 1, lados=6)
        p.esfera(math.cos(a) * 0.20, math.sin(a) * 0.20, 0.025, 0.025, 2, lados=6, anillos=4)
    p.tubo((0, 0, 0.06), (0, 0, 1.10), 0.014, 0.014, 1, lados=8)
    p.caja(0, 0.02, 1.02, 0.30, 0.08, 0.22, 0)
    p.caja(0, 0.061, 1.04, 0.26, 0.004, 0.18, 2)
    for k in range(16):
        t = k / 15
        spike = 0.06 if k in (6, 7) else (-0.03 if k == 8 else 0.0)
        p.caja(-0.12 + t * 0.24, 0.064, 1.12 + spike, 0.014, 0.002, 0.006, 3)
    p.caja(0.10, 0.064, 1.06, 0.03, 0.002, 0.02, 4)
    return p.objeto("deco_nv_monitor_constantes")


def nv_kit_suturas():
    p = Pieza([NV_GRIS_CL, NV_TELA_AZUL, NV_BLANCO, NV_GRIS_OSC])
    p.caja(0, 0, 0.0, 0.34, 0.22, 0.03, 0)
    p.caja(0, 0, 0.03, 0.32, 0.20, 0.004, 1)
    for k in range(5):
        p.caja(-0.10 + k * 0.045, 0.02, 0.034, 0.008, 0.14, 0.006, 3)
    p.cil(0.10, -0.05, 0.034, 0.03, 0.03, 0.02, 2, lados=10)
    p.caja(0.10, 0.05, 0.034, 0.08, 0.06, 0.015, 2)
    return p.objeto("deco_nv_kit_suturas")


def nv_nevera_medicinas():
    # Una CAJA HUECA con puerta de cristal: maciza, tapaba los frascos.
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_CRISTAL, NV_BACTA, NV_LIQ_AZUL, NV_ROJO])
    p.caja(0, -0.16, 0.0, 0.40, 0.04, 0.56, 0)
    for x in (-0.18, 0.18):
        p.caja(x, 0.0, 0.0, 0.04, 0.36, 0.56, 0)
    p.caja(0, 0.0, 0.0, 0.40, 0.36, 0.04, 0)
    p.caja(0, 0.0, 0.52, 0.40, 0.36, 0.04, 0)
    for fila in range(3):
        z = 0.04 + fila * 0.16
        p.caja(0, 0.0, z, 0.32, 0.30, 0.008, 1)
        for k in range(5):
            p.cil(-0.12 + k * 0.06, 0.02, z + 0.008, 0.018, 0.018, 0.09, 3 if (k + fila) % 2 else 4, lados=8)
    p.caja(0, 0.178, 0.04, 0.32, 0.006, 0.48, 2)
    p.caja(0.15, 0.19, 0.20, 0.02, 0.02, 0.16, 1)
    p.caja(-0.10, 0.182, 0.535, 0.06, 0.004, 0.02, 5)
    return p.objeto("deco_nv_nevera_medicinas")


def nv_bombona_oxigeno():
    p = Pieza([NV_VERDE_MIL, NV_BLANCO, NV_GRIS_OSC, NV_CRISTAL, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.12, 0.12, 0.03, 2, lados=12)
    p.cil(0, 0, 0.03, 0.07, 0.07, 0.56, 1, lados=14)
    p.esfera(0, 0, 0.59, 0.07, 1, lados=14, anillos=5, achat=0.6)
    p.cil(0, 0, 0.62, 0.02, 0.02, 0.06, 4, lados=8)
    p.cil(0, 0, 0.68, 0.035, 0.035, 0.03, 2, lados=10)
    p.tubo((0.02, 0, 0.68), (0.14, 0.06, 0.52), 0.007, 0.007, 3, lados=6)
    p.tubo((0.14, 0.06, 0.52), (0.14, 0.10, 0.40), 0.007, 0.007, 3, lados=6)
    p.esfera(0.14, 0.12, 0.38, 0.04, 3, lados=10, anillos=5, achat=0.7)
    return p.objeto("deco_nv_bombona_oxigeno")


def nv_esqueleto_alien():
    p = Pieza([NV_HUESO, NV_MADERA, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.12, 0.13, 0.03, 1, lados=8)
    p.tubo((0, -0.04, 0.03), (0, -0.04, 0.70), 0.006, 0.006, 2, lados=5)
    for k in range(9):
        z = 0.28 + k * 0.035
        p.esfera(0, 0, z, 0.018, 0, lados=6, anillos=4)
        if 3 <= k <= 7:
            for s in (-1, 1):
                p.tubo((0, 0, z), (s * 0.07, 0.04, z - 0.03), 0.006, 0.005, 0, lados=5)
                p.tubo((s * 0.07, 0.04, z - 0.03), (s * 0.02, 0.07, z - 0.06), 0.005, 0.004, 0, lados=5)
    p.esfera(0, 0.02, 0.66, 0.06, 0, lados=10, anillos=6, achat=1.3)
    for s in (-1, 1):
        p.tubo((0, 0, 0.26), (s * 0.05, 0, 0.14), 0.008, 0.008, 0, lados=5)
        p.tubo((s * 0.05, 0, 0.14), (s * 0.05, 0.02, 0.04), 0.007, 0.007, 0, lados=5)
        p.tubo((0, 0, 0.56), (s * 0.12, 0.02, 0.42), 0.006, 0.006, 0, lados=5)
        p.tubo((s * 0.12, 0.02, 0.42), (s * 0.14, 0.06, 0.30), 0.005, 0.005, 0, lados=5)
    return p.objeto("deco_nv_esqueleto_alien")


CATALOGO += [
    ("nv_samovar", nv_samovar, "Samovar de a bordo", "nave_cocina", "suelo", "nave"),
    ("nv_tabla_quesos", nv_tabla_quesos, "Tabla de quesos", "nave_cocina", "suelo", "nave"),
    ("nv_panes_alien", nv_panes_alien, "Panes de otro mundo", "nave_cocina", "suelo", "nave"),
    ("nv_barril_cerveza", nv_barril_cerveza, "Barril de cerveza con grifo", "nave_cocina", "suelo", "nave"),
    ("nv_frutero_colgante", nv_frutero_colgante, "Frutero colgante", "nave_cocina", "techo", "nave"),
    ("nv_sarten", nv_sarten, "Sartén con fritura", "nave_cocina", "suelo", "nave"),
    ("nv_cuchillos_iman", nv_cuchillos_iman, "Cuchillos en barra imantada", "nave_cocina", "pared", "nave"),
    ("nv_tarros_conserva", nv_tarros_conserva, "Tarros de conserva", "nave_cocina", "suelo", "nave"),
    ("nv_platos_apilados", nv_platos_apilados, "Platos y cuencos apilados", "nave_cocina", "suelo", "nave"),
    ("nv_coctelera", nv_coctelera, "Coctelera y copas", "nave_cocina", "suelo", "nave"),
    ("nv_holomonitor_pared", nv_holomonitor_pared, "Monitor de pared con datos", "nave_tecnologia", "pared", "nave"),
    ("nv_consola_diagnostico", nv_consola_diagnostico, "Consola de diagnóstico", "nave_tecnologia", "suelo", "nave"),
    ("nv_repetidor_senal", nv_repetidor_senal, "Repetidor de señal", "nave_tecnologia", "suelo", "nave"),
    ("nv_placas_circuito", nv_placas_circuito, "Placas de circuito en soporte", "nave_tecnologia", "suelo", "nave"),
    ("nv_proyector_estrellas", nv_proyector_estrellas, "Proyector de estrellas", "nave_tecnologia", "suelo", "nave"),
    ("nv_escaner_carga", nv_escaner_carga, "Arco escáner de carga", "nave_tecnologia", "suelo", "nave"),
    ("nv_cargador_droide", nv_cargador_droide, "Estación de carga de droides", "nave_tecnologia", "suelo", "nave"),
    ("nv_emisor_campo", nv_emisor_campo, "Emisor de campo de fuerza", "nave_tecnologia", "suelo", "nave"),
    ("nv_amplificador_sensor", nv_amplificador_sensor, "Amplificador de sensores", "nave_tecnologia", "suelo", "nave"),
    ("nv_radio_antigua", nv_radio_antigua, "Radio antigua", "nave_tecnologia", "suelo", "nave"),
    ("nv_droide_mensajero", nv_droide_mensajero, "Droide mensajero", "nave_droides", "suelo", "nave"),
    ("nv_droide_camarero", nv_droide_camarero, "Droide camarero", "nave_droides", "suelo", "nave"),
    ("nv_droide_reparacion", nv_droide_reparacion, "Droide de reparaciones", "nave_droides", "suelo", "nave"),
    ("nv_droide_seguridad", nv_droide_seguridad, "Droide de vigilancia", "nave_droides", "suelo", "nave"),
    ("nv_piernas_droide", nv_piernas_droide, "Piernas de droide de repuesto", "nave_droides", "suelo", "nave"),
    ("nv_cupula_astromecanico", nv_cupula_astromecanico, "Cúpula de astromecánico", "nave_droides", "suelo", "nave"),
    ("nv_monitor_constantes", nv_monitor_constantes, "Monitor de constantes vitales", "nave_enfermeria", "suelo", "nave"),
    ("nv_kit_suturas", nv_kit_suturas, "Kit de suturas", "nave_enfermeria", "suelo", "nave"),
    ("nv_nevera_medicinas", nv_nevera_medicinas, "Nevera de medicinas", "nave_enfermeria", "suelo", "nave"),
    ("nv_bombona_oxigeno", nv_bombona_oxigeno, "Bombona de oxígeno con mascarilla", "nave_enfermeria", "suelo", "nave"),
    ("nv_esqueleto_alien", nv_esqueleto_alien, "Esqueleto anatómico alienígena", "nave_enfermeria", "suelo", "nave"),
]
