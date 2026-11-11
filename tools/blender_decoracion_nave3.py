# Decoracion PARA NAVES, parte 3 de 3: droides, enfermeria, trofeos y
# armeria, plantas, luces y piezas de techo. Mismas reglas que
# blender_decoracion_nave1.py.

NV_BACTA = material("dnave_bacta", (0.25, 0.85, 0.55), 0.1, 0.0, (0.10, 0.55, 0.30), 1.2, 0.6)
NV_SABLE_AZUL = material("dnave_sable_azul", (0.55, 0.85, 1.0), 0.2, 0.0, (0.25, 0.60, 1.0), 9.0)
NV_SABLE_VERDE = material("dnave_sable_verde", (0.6, 1.0, 0.6), 0.2, 0.0, (0.25, 1.0, 0.30), 9.0)
NV_CRISTAL_ENERGIA = material("dnave_cristal_energia", (0.70, 0.40, 1.0), 0.1, 0.0, (0.55, 0.25, 1.0), 4.0, 0.8)
NV_PLANTA = material("dnave_planta", (0.20, 0.45, 0.22), 0.8)
NV_PLANTA_OSC = material("dnave_planta_osc", (0.10, 0.28, 0.14), 0.85)
NV_PLANTA_AZUL = material("dnave_planta_azul", (0.18, 0.40, 0.50), 0.7)
NV_TIERRA = material("dnave_tierra", (0.20, 0.13, 0.08), 1.0)
NV_HONGO = material("dnave_hongo", (0.40, 0.90, 0.85), 0.3, 0.0, (0.15, 0.80, 0.75), 3.0)
NV_CACTUS = material("dnave_cactus", (0.38, 0.52, 0.30), 0.85)
NV_FLOR = material("dnave_flor", (0.85, 0.25, 0.45), 0.7)
NV_HUESO = material("dnave_hueso", (0.86, 0.81, 0.68), 0.85)
NV_BLANCO_ARMADURA = material("dnave_blanco_armadura", (0.90, 0.90, 0.88), 0.35, 0.1)
NV_VISOR = material("dnave_visor", (0.02, 0.02, 0.03), 0.1, 0.4)
NV_AZUL_DROIDE = material("dnave_azul_droide", (0.12, 0.24, 0.58), 0.4, 0.4)
NV_OJO_ROJO = material("dnave_ojo_rojo", (1.0, 0.1, 0.1), 0.3, 0.0, (1.0, 0.05, 0.05), 6.0)
NV_OJO_AMBAR = material("dnave_ojo_ambar", (1.0, 0.7, 0.2), 0.3, 0.0, (1.0, 0.6, 0.1), 5.0)


# ================================ DROIDES ================================

def nv_droide_astromecanico():
    p = Pieza([NV_BLANCO, NV_AZUL_DROIDE, NV_GRIS_CL, NV_NEGRO, NV_OJO_ROJO, NV_HOLO, NV_GRIS_OSC])
    p.cil(0, 0, 0.18, 0.15, 0.15, 0.40, 0, lados=18)
    for z in (0.26, 0.40, 0.50):
        p.anillo(0, 0, z, 0.152, 0.008, 1, seg=18, lados=4)
    p.caja(0, 0.14, 0.30, 0.10, 0.03, 0.14, 1)
    p.esfera(0, 0, 0.58, 0.15, 2, lados=18, anillos=9, achat=0.75)
    p.caja(0, 0.12, 0.64, 0.05, 0.05, 0.05, 3)
    p.esfera(0, 0.14, 0.66, 0.018, 4, lados=6, anillos=4)
    p.caja(0.07, 0.12, 0.60, 0.03, 0.04, 0.03, 5)
    for s in (-1, 1):
        p.caja(s * 0.18, 0, 0.18, 0.05, 0.10, 0.44, 0)
        p.caja(s * 0.18, 0, 0.0, 0.08, 0.18, 0.08, 6)
        p.cil(s * 0.18, 0, 0.56, 0.05, 0.05, 0.04, 1, lados=10)
    p.caja(0, 0, 0.06, 0.10, 0.12, 0.12, 6)
    return p.objeto("deco_nv_droide_astromecanico")


def nv_droide_raton():
    p = Pieza([NV_NEGRO, NV_GRIS, NV_OJO_ROJO, NV_GRIS_OSC])
    p.hexa([(-0.10, -0.14, 0.03), (0.10, -0.14, 0.03), (0.10, 0.12, 0.03), (-0.10, 0.12, 0.03),
            (-0.08, -0.12, 0.12), (0.08, -0.12, 0.12), (0.06, 0.14, 0.08), (-0.06, 0.14, 0.08)], 0)
    p.caja(0, 0, 0.0, 0.18, 0.24, 0.03, 3)
    for s in (-1, 1):
        for y in (-0.08, 0.08):
            p.tubo((s * 0.09, y, 0.025), (s * 0.11, y, 0.025), 0.025, 0.025, 1, lados=10)
    p.caja(0, -0.02, 0.12, 0.10, 0.12, 0.02, 1)
    p.caja(0.04, 0.12, 0.085, 0.02, 0.02, 0.012, 2)
    return p.objeto("deco_nv_droide_raton")


def nv_droide_limpieza():
    p = Pieza([NV_AMARILLO, NV_GRIS_OSC, NV_NEGRO, NV_LUZ_VERDE])
    p.cil(0, 0, 0.02, 0.20, 0.20, 0.08, 0, lados=20)
    p.cil(0, 0, 0.0, 0.18, 0.18, 0.02, 1, lados=20)
    p.esfera(0, 0, 0.10, 0.12, 0, lados=16, anillos=7, achat=0.5)
    p.caja(0, 0.19, 0.03, 0.18, 0.04, 0.04, 2)
    p.caja(0, 0.08, 0.15, 0.03, 0.03, 0.02, 3)
    p.tubo((0, -0.08, 0.14), (0, -0.10, 0.26), 0.006, 0.004, 1, lados=5)
    return p.objeto("deco_nv_droide_limpieza")


def nv_droide_sonda():
    p = Pieza([NV_GRIS_OSC, NV_GRIS, NV_OJO_ROJO, NV_NEGRO])
    p.cil(0, 0, 0.0, 0.16, 0.18, 0.04, 3, lados=12)
    p.esfera(0, 0, 0.34, 0.14, 0, lados=16, anillos=8)
    for k in range(5):
        a = 2 * math.pi * k / 5
        p.esfera(math.cos(a) * 0.13, math.sin(a) * 0.13, 0.32, 0.02, 2, lados=6, anillos=4)
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.2
        p.tubo((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.22), (math.cos(a) * 0.15, math.sin(a) * 0.15, 0.04), 0.010, 0.006, 1, lados=5)
    p.tubo((0, 0, 0.48), (0.02, 0, 0.64), 0.006, 0.004, 1, lados=5)
    p.tubo((0.04, 0, 0.46), (0.08, 0, 0.58), 0.005, 0.003, 1, lados=5)
    return p.objeto("deco_nv_droide_sonda")


def nv_cabeza_droide_protocolo():
    p = Pieza([NV_ORO, NV_BRONCE_OSC, NV_OJO_AMBAR, NV_MADERA])
    p.cil(0, 0, 0.0, 0.10, 0.10, 0.06, 3, lados=6)
    p.tubo((0, 0, 0.06), (0, 0, 0.12), 0.03, 0.03, 1)
    p.esfera(0, 0, 0.22, 0.10, 0, lados=16, anillos=8, achat=1.15)
    for s in (-1, 1):
        p.esfera(s * 0.035, 0.08, 0.24, 0.022, 2, lados=8, anillos=5)
        p.tubo((s * 0.10, 0, 0.22), (s * 0.115, 0, 0.22), 0.03, 0.03, 1, lados=10)
    p.caja(0, 0.09, 0.17, 0.03, 0.02, 0.012, 1)
    return p.objeto("deco_nv_cabeza_droide_protocolo")


def nv_brazo_droide():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_BRONCE, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.40, 0.14, 0.03, 3)
    p.tubo((-0.18, 0, 0.06), (0.02, 0.02, 0.06), 0.03, 0.028, 0)
    p.esfera(0.02, 0.02, 0.06, 0.035, 1, lados=8, anillos=5)
    p.tubo((0.02, 0.02, 0.06), (0.16, -0.02, 0.06), 0.024, 0.022, 0)
    for k in range(3):
        a = -0.6 + k * 0.6
        p.tubo((0.16, -0.02, 0.06), (0.22 + math.cos(a) * 0.02, -0.02 + math.sin(a) * 0.05, 0.05), 0.008, 0.006, 2, lados=5)
    for k in range(4):
        p.tubo((-0.16, 0, 0.06), (-0.10 + k * 0.05, 0.03, 0.035), 0.004, 0.004, 1, lados=4)
    return p.objeto("deco_nv_brazo_droide")


def nv_droide_medico_mini():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_LUZ_VERDE, NV_GRIS_CL, NV_ROJO])
    p.cil(0, 0, 0.0, 0.10, 0.12, 0.04, 1, lados=14)
    p.cil(0, 0, 0.04, 0.07, 0.07, 0.28, 0, lados=14)
    p.esfera(0, 0, 0.36, 0.08, 0, lados=12, anillos=7, achat=0.9)
    p.caja(0, 0.06, 0.37, 0.10, 0.03, 0.03, 2)
    for s in (-1, 1):
        p.tubo((s * 0.07, 0, 0.26), (s * 0.16, 0.06, 0.18), 0.010, 0.008, 3, lados=6)
        p.tubo((s * 0.16, 0.06, 0.18), (s * 0.18, 0.10, 0.22), 0.006, 0.004, 3, lados=5)
    p.caja(0, 0.068, 0.16, 0.05, 0.004, 0.012, 4)
    p.caja(0, 0.068, 0.145, 0.012, 0.004, 0.04, 4)
    return p.objeto("deco_nv_droide_medico_mini")


# =============================== ENFERMERIA ===============================

def nv_tanque_curacion():
    p = Pieza([NV_GRIS, NV_BACTA, NV_CRISTAL, NV_GRIS_OSC, NV_LUZ_VERDE])
    p.cil(0, 0, 0.0, 0.16, 0.16, 0.08, 0, lados=18)
    p.cil(0, 0, 0.08, 0.12, 0.12, 0.44, 1, lados=18)
    p.cil(0, 0, 0.08, 0.13, 0.13, 0.46, 2, lados=18)
    p.cil(0, 0, 0.54, 0.16, 0.14, 0.06, 0, lados=18)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.4
        p.tubo((math.cos(a) * 0.14, math.sin(a) * 0.14, 0.08), (math.cos(a) * 0.14, math.sin(a) * 0.14, 0.54), 0.008, 0.008, 3)
    p.caja(0, 0.155, 0.02, 0.06, 0.01, 0.03, 4)
    for (x, y, z) in ((0.03, 0.02, 0.22), (-0.04, -0.03, 0.34), (0.01, 0.05, 0.44)):
        p.esfera(x, y, z, 0.012, 2, lados=6, anillos=4)
    return p.objeto("deco_nv_tanque_curacion")


def nv_maletin_medico():
    p = Pieza([NV_BLANCO, NV_ROJO, NV_GRIS_OSC])
    p.caja(0, 0, 0.0, 0.38, 0.14, 0.26, 0)
    p.caja(0, 0, 0.26, 0.36, 0.12, 0.02, 0)
    p.tubo((-0.07, 0, 0.30), (0.07, 0, 0.30), 0.012, 0.012, 2)
    for x in (-0.07, 0.07):
        p.tubo((x, 0, 0.28), (x, 0, 0.30), 0.01, 0.01, 2)
    p.caja(0, 0.071, 0.10, 0.10, 0.004, 0.03, 1)
    p.caja(0, 0.071, 0.07, 0.03, 0.004, 0.09, 1)
    return p.objeto("deco_nv_maletin_medico")


def nv_bandeja_estimulantes():
    p = Pieza([NV_GRIS_CL, NV_CRISTAL, NV_BACTA, NV_LIQ_AZUL, NV_ROJO])
    p.caja(0, 0, 0.0, 0.30, 0.18, 0.02, 0)
    for k in range(5):
        x = -0.11 + k * 0.055
        p.tubo((x, -0.04, 0.03), (x, 0.06, 0.03), 0.012, 0.012, 1, lados=8)
        p.tubo((x, -0.03, 0.03), (x, 0.03, 0.03), 0.010, 0.010, 2 if k % 2 else 3, lados=8)
        p.tubo((x, 0.06, 0.03), (x, 0.08, 0.03), 0.004, 0.001, 0, lados=5)
        p.tubo((x, -0.06, 0.03), (x, -0.04, 0.03), 0.013, 0.013, 4, lados=8)
    return p.objeto("deco_nv_bandeja_estimulantes")


def nv_escaner_medico():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_PANT_VERDE, NV_LUZ_AMBAR])
    p.caja(0, 0, 0.0, 0.28, 0.22, 0.04, 1)
    p.tubo((0, -0.06, 0.04), (0, -0.06, 0.30), 0.02, 0.02, 0)
    p.tubo((0, -0.06, 0.30), (0, 0.10, 0.34), 0.016, 0.016, 0)
    p.cil(0, 0.12, 0.26, 0.06, 0.08, 0.08, 0, lados=16)
    p.cil(0, 0.12, 0.255, 0.06, 0.06, 0.006, 3, lados=16)
    nv_pantalla(p, 0, -0.03, 0.04, 0.18, 0.12, 1, 2, inclina=0.03)
    return p.objeto("deco_nv_escaner_medico")


def nv_frascos_medicina():
    p = Pieza([NV_CRISTAL, NV_BACTA, NV_LIQ_AMBAR, NV_BLANCO, NV_LIQ_AZUL])
    for k, (x, y, r, h, mi) in enumerate(((0.0, 0.0, 0.035, 0.14, 1), (0.07, 0.03, 0.028, 0.11, 2),
                                          (-0.07, 0.02, 0.03, 0.09, 4), (0.03, -0.06, 0.022, 0.07, 1))):
        p.cil(x, y, 0.0, r, r, h, 0, lados=12)
        p.cil(x, y, 0.004, r - 0.004, r - 0.004, h * 0.7, mi, lados=12)
        p.cil(x, y, h, r * 0.8, r * 0.8, 0.02, 3, lados=12)
    return p.objeto("deco_nv_frascos_medicina")


# ============================ TROFEOS Y ARMERIA ============================

def nv_sable_vitrina():
    p = Pieza([NV_MADERA, NV_CRISTAL, NV_GRIS_CL, NV_NEGRO, NV_SABLE_AZUL, NV_BRONCE])
    p.caja(0, 0, 0.0, 0.90, 0.24, 0.08, 0)
    p.caja(0, 0, 0.08, 0.86, 0.20, 0.16, 1)
    p.caja(0, 0, 0.24, 0.90, 0.24, 0.02, 0)
    p.tubo((-0.34, 0, 0.13), (-0.10, 0, 0.13), 0.018, 0.018, 2, lados=10)
    for x in (-0.30, -0.24, -0.18):
        p.tubo((x, 0, 0.13), (x + 0.01, 0, 0.13), 0.021, 0.021, 3, lados=10)
    p.tubo((-0.10, 0, 0.13), (-0.09, 0, 0.13), 0.024, 0.024, 5, lados=10)
    p.tubo((-0.09, 0, 0.13), (0.38, 0, 0.13), 0.012, 0.010, 4, lados=8)
    p.caja(0, 0.121, 0.03, 0.16, 0.004, 0.03, 5)
    return p.objeto("deco_nv_sable_vitrina")


def nv_blaster_soporte():
    p = Pieza([NV_MADERA, NV_NEGRO, NV_GRIS, NV_BRONCE, NV_LUZ_ROJA])
    p.caja(0, 0, 0.0, 0.34, 0.18, 0.04, 0)
    for x in (-0.10, 0.08):
        p.caja(x, 0, 0.04, 0.02, 0.10, 0.08, 3)
    p.tubo((-0.16, 0, 0.13), (0.14, 0, 0.13), 0.022, 0.022, 1, lados=10)
    p.tubo((0.14, 0, 0.13), (0.20, 0, 0.13), 0.012, 0.014, 2, lados=8)
    p.caja(-0.12, 0, 0.06, 0.05, 0.035, 0.07, 1)
    p.caja(-0.02, 0, 0.16, 0.08, 0.02, 0.03, 2)
    p.caja(0.02, 0.012, 0.115, 0.03, 0.004, 0.01, 4)
    return p.objeto("deco_nv_blaster_soporte")


def nv_rifle_bastidor():
    p = Pieza([NV_BRONCE_OSC, NV_NEGRO, NV_GRIS, NV_MADERA, NV_BRONCE])
    p.caja(0, 0.02, 0.0, 1.00, 0.04, 0.34, 0)
    for x in (-0.30, 0.30):
        p.caja(x, 0.07, 0.12, 0.04, 0.10, 0.03, 4)
    p.tubo((-0.46, 0.10, 0.18), (0.44, 0.10, 0.18), 0.022, 0.022, 1, lados=10)
    p.tubo((0.44, 0.10, 0.18), (0.48, 0.10, 0.18), 0.012, 0.012, 2)
    p.caja(-0.38, 0.10, 0.10, 0.16, 0.035, 0.08, 3)
    p.tubo((-0.10, 0.10, 0.22), (0.14, 0.10, 0.22), 0.020, 0.020, 2, lados=10)
    p.caja(-0.16, 0.10, 0.10, 0.04, 0.03, 0.08, 1)
    return p.objeto("deco_nv_rifle_bastidor")


def nv_casco_cazador():
    p = Pieza([NV_VERDE_MIL, NV_VISOR, NV_ROJO, NV_BRONCE_OSC, NV_MADERA, NV_GRIS])
    p.cil(0, 0, 0.0, 0.10, 0.12, 0.06, 4, lados=6)
    p.tubo((0, 0, 0.06), (0, 0, 0.14), 0.02, 0.02, 3)
    p.cil(0, 0, 0.14, 0.12, 0.13, 0.22, 0, lados=16)
    p.esfera(0, 0, 0.36, 0.13, 0, lados=16, anillos=8, achat=0.55)
    p.hexa([(-0.10, 0.10, 0.28), (0.10, 0.10, 0.28), (0.10, 0.14, 0.28), (-0.10, 0.14, 0.28),
            (-0.10, 0.10, 0.32), (0.10, 0.10, 0.32), (0.10, 0.14, 0.32), (-0.10, 0.14, 0.32)], 1)
    p.hexa([(-0.025, 0.10, 0.18), (0.025, 0.10, 0.18), (0.025, 0.14, 0.18), (-0.025, 0.14, 0.18),
            (-0.025, 0.10, 0.28), (0.025, 0.10, 0.28), (0.025, 0.14, 0.28), (-0.025, 0.14, 0.28)], 1)
    p.tubo((0.12, 0.02, 0.30), (0.16, 0.02, 0.46), 0.006, 0.006, 5, lados=5)
    p.caja(-0.06, 0.04, 0.40, 0.08, 0.10, 0.02, 2)
    return p.objeto("deco_nv_casco_cazador")


def nv_busto_armadura():
    p = Pieza([NV_BLANCO_ARMADURA, NV_NEGRO, NV_GRIS_OSC, NV_VISOR])
    p.cil(0, 0, 0.0, 0.18, 0.20, 0.06, 2, lados=12)
    p.tubo((0, 0, 0.06), (0, 0, 0.40), 0.03, 0.03, 2)
    p.hexa([(-0.24, -0.10, 0.40), (0.24, -0.10, 0.40), (0.24, 0.12, 0.40), (-0.24, 0.12, 0.40),
            (-0.26, -0.10, 0.70), (0.26, -0.10, 0.70), (0.26, 0.10, 0.70), (-0.26, 0.10, 0.70)], 0)
    p.caja(0, 0.0, 0.42, 0.30, 0.20, 0.10, 1)
    for s in (-1, 1):
        p.esfera(s * 0.28, 0, 0.66, 0.08, 0, lados=12, anillos=6, achat=0.7)
    p.tubo((0, 0, 0.70), (0, 0, 0.76), 0.06, 0.06, 1)
    p.esfera(0, 0, 0.86, 0.12, 0, lados=16, anillos=8, achat=1.1)
    p.hexa([(-0.08, 0.08, 0.84), (0.08, 0.08, 0.84), (0.06, 0.12, 0.84), (-0.06, 0.12, 0.84),
            (-0.09, 0.08, 0.90), (0.09, 0.08, 0.90), (0.07, 0.115, 0.90), (-0.07, 0.115, 0.90)], 3)
    p.caja(0, 0.10, 0.76, 0.06, 0.04, 0.06, 1)
    return p.objeto("deco_nv_busto_armadura")


def nv_cristal_energia():
    p = Pieza([NV_PIEDRA, NV_CRISTAL_ENERGIA, NV_BRONCE])
    p.esfera(0, 0, 0.04, 0.10, 0, lados=10, anillos=6, achat=0.5)
    for (x, y, a, b, h) in ((0.0, 0.0, 0.0, 0.0, 0.22), (0.04, 0.02, 0.35, 0.2, 0.14), (-0.03, 0.03, -0.3, 0.4, 0.12),
                            (0.01, -0.04, 0.1, -0.4, 0.10)):
        p.tubo((x, y, 0.04), (x + math.sin(a) * h, y + math.sin(b) * h * 0.5, 0.04 + h), 0.022, 0.004, 1, lados=6)
    p.anillo(0, 0, 0.03, 0.10, 0.006, 2, seg=16, lados=4)
    return p.objeto("deco_nv_cristal_energia")


def nv_artefacto_antiguo():
    # Un cubo de luz enjaulado en bronce, apoyado de punta sobre su peana.
    p = Pieza([NV_BRONCE_OSC, NV_ORO, NV_HOLO, NV_PIEDRA])
    p.cil(0, 0, 0.0, 0.08, 0.09, 0.04, 3, lados=8)
    p.cil(0, 0, 0.04, 0.03, 0.03, 0.02, 0, lados=8)
    L = 0.11
    c = Vector((0, 0, 0.06 + L * math.sqrt(3) / 2))
    eje = Vector((1, 1, 1)).normalized()
    giro = eje.rotation_difference(Vector((0, 0, 1)))
    vs = {}
    for i in (-1, 1):
        for j in (-1, 1):
            for k in (-1, 1):
                v = Vector((i, j, k)) * (L / 2)
                v.rotate(giro)
                vs[(i, j, k)] = c + v
    for (a0, v0) in vs.items():
        for eje_i in range(3):
            if a0[eje_i] < 0:
                a1 = list(a0); a1[eje_i] = 1
                v1 = vs[tuple(a1)]
                p.tubo(tuple(v0), tuple(v1), 0.008, 0.008, 1, lados=6)
    for v in vs.values():
        p.esfera(v.x, v.y, v.z, 0.012, 1, lados=6, anillos=4)
    p.esfera(c.x, c.y, c.z, L * 0.62, 2, lados=12, anillos=7)
    return p.objeto("deco_nv_artefacto_antiguo")


def nv_mascara_ritual():
    p = Pieza([NV_MADERA, NV_HUESO, NV_ROJO, NV_NEGRO])
    p.hexa([(-0.14, 0.0, 0.04), (0.14, 0.0, 0.04), (0.12, 0.05, 0.04), (-0.12, 0.05, 0.04),
            (-0.16, 0.0, 0.40), (0.16, 0.0, 0.40), (0.14, 0.06, 0.40), (-0.14, 0.06, 0.40)], 0)
    p.hexa([(-0.06, 0.0, 0.0), (0.06, 0.0, 0.0), (0.05, 0.04, 0.0), (-0.05, 0.04, 0.0),
            (-0.14, 0.0, 0.06), (0.14, 0.0, 0.06), (0.12, 0.05, 0.06), (-0.12, 0.05, 0.06)], 0)
    for s in (-1, 1):
        p.caja(s * 0.06, 0.061, 0.26, 0.06, 0.004, 0.035, 3)
        p.lamina((s * 0.14, 0.02, 0.36), (s * 1.0, 0, 1.2), 0.04, 0.16, 0.02, 1, punta=0.1)
        p.caja(s * 0.07, 0.062, 0.16, 0.012, 0.004, 0.08, 2)
    p.caja(0, 0.062, 0.11, 0.10, 0.004, 0.02, 3)
    return p.objeto("deco_nv_mascara_ritual")


def nv_cuerno_trofeo():
    p = Pieza([NV_MADERA, NV_HUESO, NV_BRONCE])
    p.caja(0, 0.015, 0.0, 0.40, 0.03, 0.22, 0)
    pts = [(-0.04, 0.03, 0.11), (-0.12, 0.10, 0.14), (-0.20, 0.14, 0.22), (-0.22, 0.14, 0.32), (-0.18, 0.12, 0.40)]
    for s in (-1, 1):
        for i in range(len(pts) - 1):
            a, b = pts[i], pts[i + 1]
            r0 = 0.035 * (1 - i / 4.5)
            r1 = 0.035 * (1 - (i + 1) / 4.5)
            p.tubo((s * -a[0], a[1], a[2]), (s * -b[0], b[1], b[2]), r0, max(r1, 0.004), 1, lados=8)
    p.caja(0, 0.035, 0.06, 0.10, 0.006, 0.03, 2)
    return p.objeto("deco_nv_cuerno_trofeo")


def nv_medalla_vitrina():
    p = Pieza([NV_MADERA, NV_TELA_AZUL, NV_ORO, NV_CRISTAL, NV_TELA_GRANATE])
    p.caja(0, 0.02, 0.0, 0.26, 0.04, 0.32, 0)
    p.caja(0, 0.041, 0.02, 0.22, 0.004, 0.28, 1)
    p.caja(0, 0.045, 0.16, 0.05, 0.004, 0.10, 4)
    p.tubo((0, 0.046, 0.12), (0, 0.052, 0.12), 0.035, 0.035, 2, lados=12)
    p.caja(0, 0.045, 0.04, 0.10, 0.004, 0.02, 2)
    p.caja(0, 0.06, 0.02, 0.22, 0.004, 0.28, 3)
    return p.objeto("deco_nv_medalla_vitrina")


def nv_bandera_faccion():
    p = Pieza([NV_BRONCE, NV_TELA_GRANATE, NV_ORO, NV_NEGRO])
    p.tubo((-0.34, 0.06, 0.92), (0.34, 0.06, 0.92), 0.012, 0.012, 0)
    for x in (-0.36, 0.36):
        p.esfera(x, 0.06, 0.92, 0.02, 0, lados=8, anillos=5)
        p.tubo((x * 0.9, 0.0, 0.92), (x * 0.9, 0.06, 0.92), 0.008, 0.008, 0)
    p.hexa([(-0.30, 0.055, 0.12), (0.30, 0.055, 0.12), (0.30, 0.065, 0.12), (-0.30, 0.065, 0.12),
            (-0.30, 0.055, 0.90), (0.30, 0.055, 0.90), (0.30, 0.065, 0.90), (-0.30, 0.065, 0.90)], 1)
    p.hexa([(-0.30, 0.055, 0.12), (0.0, 0.055, 0.0), (0.0, 0.065, 0.0), (-0.30, 0.065, 0.12),
            (-0.30, 0.055, 0.13), (0.30, 0.055, 0.12), (0.30, 0.065, 0.12), (-0.30, 0.065, 0.13)], 1)
    p.tubo((0, 0.067, 0.52), (0, 0.069, 0.52), 0.12, 0.12, 2, lados=20)
    p.tubo((0, 0.069, 0.52), (0, 0.071, 0.52), 0.09, 0.09, 1, lados=20)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.caja_rot(math.cos(a) * 0.05, 0.072, 0.52 + math.sin(a) * 0.05, 0.012, 0.002, 0.012, 0.0, 3)
    return p.objeto("deco_nv_bandera_faccion")


def nv_maqueta_caza():
    p = Pieza([NV_GRIS_OSC, NV_BLANCO, NV_ROJO, NV_GRIS_CL, NV_LUZ_ROJA, NV_CRISTAL])
    p.cil(0, 0, 0.0, 0.10, 0.12, 0.04, 0, lados=12)
    p.tubo((0, 0, 0.04), (0, -0.02, 0.22), 0.01, 0.01, 0)
    S = 1.0
    p.hexa([(-0.03, -0.20, 0.21), (0.03, -0.20, 0.21), (0.03, 0.12, 0.23), (-0.03, 0.12, 0.23),
            (-0.03, -0.20, 0.27), (0.03, -0.20, 0.27), (0.01, 0.20, 0.245), (-0.01, 0.20, 0.245)], 1)
    p.caja(0, 0.0, 0.265, 0.035, 0.07, 0.025, 5)
    for sx in (-1, 1):
        for sz in (-1, 1):
            p.hexa([(sx * 0.03, -0.18, 0.24), (sx * 0.30, -0.16, 0.24 + sz * 0.10), (sx * 0.30, -0.08, 0.24 + sz * 0.10), (sx * 0.03, -0.02, 0.24),
                    (sx * 0.03, -0.18, 0.248), (sx * 0.30, -0.16, 0.248 + sz * 0.10), (sx * 0.30, -0.08, 0.248 + sz * 0.10), (sx * 0.03, -0.02, 0.248)], 1)
            p.tubo((sx * 0.30, -0.18, 0.244 + sz * 0.10), (sx * 0.30, 0.10, 0.244 + sz * 0.10), 0.006, 0.004, 3, lados=5)
            p.tubo((sx * 0.06, -0.20, 0.24 + sz * 0.025), (sx * 0.06, -0.08, 0.24 + sz * 0.025), 0.02, 0.02, 3, lados=8)
            p.cil(sx * 0.06, -0.205, 0.24 + sz * 0.025 - 0.001, 0.016, 0.016, 0.002, 4, lados=8)
        p.caja(sx * 0.16, -0.12, 0.25, 0.10, 0.04, 0.004, 2)
    return p.objeto("deco_nv_maqueta_caza")


def nv_maqueta_carguero():
    p = Pieza([NV_GRIS_OSC, NV_CREMA, NV_GRIS_CL, NV_LUZ_AMBAR, NV_ROJO])
    p.cil(0, 0, 0.0, 0.12, 0.14, 0.04, 0, lados=12)
    p.tubo((0, 0, 0.04), (0, 0, 0.18), 0.012, 0.012, 0)
    p.cil(0, 0, 0.18, 0.24, 0.24, 0.05, 1, lados=24)
    p.cil(0, 0, 0.23, 0.22, 0.16, 0.03, 2, lados=24)
    for s in (-1, 1):
        p.caja(s * 0.06, 0.28, 0.18, 0.08, 0.16, 0.05, 1)
    p.tubo((0.22, 0.02, 0.21), (0.32, 0.12, 0.21), 0.04, 0.035, 1, lados=10)
    p.cil(0.02, -0.02, 0.26, 0.05, 0.05, 0.02, 2, lados=12)
    p.tubo((0.04, -0.02, 0.28), (0.12, -0.06, 0.29), 0.006, 0.006, 2, lados=5)
    p.caja(0, -0.235, 0.19, 0.30, 0.02, 0.025, 3)
    for k in range(3):
        a = 0.5 + k * 1.3
        p.caja_rot(math.cos(a) * 0.13, math.sin(a) * 0.13, 0.231, 0.07, 0.03, 0.004, a, 4)
    return p.objeto("deco_nv_maqueta_carguero")


def nv_poster_carreras():
    p = Pieza([NV_NEGRO, NV_NARANJA, NV_AMARILLO, NV_GRIS_CL, NV_PAPEL, NV_ROJO])
    p.caja(0, 0.005, 0.0, 0.52, 0.01, 0.76, 0)
    p.caja(0, 0.011, 0.36, 0.48, 0.002, 0.36, 1)
    p.caja(0, 0.012, 0.36, 0.48, 0.002, 0.10, 2)
    p.hexa([(-0.18, 0.013, 0.40), (0.14, 0.013, 0.44), (0.14, 0.015, 0.44), (-0.18, 0.015, 0.40),
            (-0.18, 0.013, 0.46), (0.14, 0.013, 0.50), (0.14, 0.015, 0.50), (-0.18, 0.015, 0.46)], 3)
    p.caja(0.18, 0.014, 0.47, 0.06, 0.002, 0.05, 5)
    for k in range(5):
        p.caja(-0.18 + k * 0.09, 0.012, 0.64, 0.06, 0.002, 0.07, 4)
    p.caja(0, 0.012, 0.08, 0.40, 0.002, 0.05, 4)
    p.caja(0, 0.012, 0.16, 0.30, 0.002, 0.03, 2)
    return p.objeto("deco_nv_poster_carreras")


def nv_mapa_galaxia():
    p = Pieza([NV_BRONCE, NV_NEGRO, NV_HOLO, NV_LUZ_AMBAR, NV_HOLO_ROJO])
    p.caja(0, 0.015, 0.0, 0.90, 0.03, 0.56, 0)
    p.caja(0, 0.031, 0.03, 0.84, 0.004, 0.50, 1)
    for k in range(40):
        t = k * 0.35
        r = 0.02 + k * 0.0055
        x, z = math.cos(t) * r * 1.5, 0.28 + math.sin(t) * r
        p.caja(x, 0.035, z, 0.012, 0.002, 0.012, 2 if k % 3 else 3)
    for (x, z) in ((0.25, 0.38), (-0.30, 0.16), (0.10, 0.12)):
        p.caja(x, 0.036, z, 0.02, 0.002, 0.02, 4)
    return p.objeto("deco_nv_mapa_galaxia")


# ================================ PLANTAS ================================

def nv_planta_bulbo():
    p = Pieza([NV_GRIS, NV_TIERRA, NV_PLANTA, NV_PLANTA_AZUL, NV_FLOR])
    p.cil(0, 0, 0.0, 0.10, 0.13, 0.16, 0, lados=14)
    p.cil(0, 0, 0.15, 0.12, 0.12, 0.004, 1, lados=14)
    p.esfera(0, 0, 0.20, 0.07, 3, lados=12, anillos=7, achat=1.1)
    for k in range(7):
        a = 2 * math.pi * k / 7
        p.lamina((math.cos(a) * 0.04, math.sin(a) * 0.04, 0.18), (math.cos(a), math.sin(a), 1.4), 0.05, 0.22, 0.008, 2, punta=0.15)
    p.tubo((0, 0, 0.26), (0.02, 0, 0.42), 0.006, 0.004, 2, lados=5)
    p.esfera(0.02, 0, 0.43, 0.025, 4, lados=8, anillos=5)
    return p.objeto("deco_nv_planta_bulbo")


def nv_cactus_desertico():
    p = Pieza([NV_PIEDRA, NV_TIERRA, NV_CACTUS, NV_FLOR])
    p.cil(0, 0, 0.0, 0.11, 0.12, 0.12, 0, lados=10)
    p.cil(0, 0, 0.11, 0.105, 0.105, 0.005, 1, lados=10)
    p.cil(0, 0, 0.11, 0.05, 0.045, 0.34, 2, lados=10)
    p.esfera(0, 0, 0.45, 0.045, 2, lados=10, anillos=5)
    for s in (-1, 1):
        p.tubo((s * 0.04, 0, 0.24 + s * 0.04), (s * 0.12, 0, 0.26 + s * 0.04), 0.025, 0.025, 2, lados=8)
        p.tubo((s * 0.12, 0, 0.26 + s * 0.04), (s * 0.12, 0, 0.36 + s * 0.04), 0.025, 0.022, 2, lados=8)
        p.esfera(s * 0.12, 0, 0.36 + s * 0.04, 0.022, 2, lados=8, anillos=4)
    p.esfera(0, 0, 0.49, 0.02, 3, lados=8, anillos=4)
    return p.objeto("deco_nv_cactus_desertico")


def nv_hongos_luminosos():
    p = Pieza([NV_PIEDRA, NV_TIERRA, NV_HUESO, NV_HONGO])
    p.cil(0, 0, 0.0, 0.14, 0.12, 0.06, 0, lados=12)
    p.cil(0, 0, 0.055, 0.12, 0.12, 0.006, 1, lados=12)
    for (x, y, h, r) in ((0.0, 0.0, 0.18, 0.06), (0.06, 0.04, 0.12, 0.04), (-0.06, 0.03, 0.10, 0.035), (0.02, -0.07, 0.08, 0.03)):
        p.cil(x, y, 0.06, 0.012, 0.010, h, 2, lados=8)
        p.esfera(x, y, 0.06 + h, r, 3, lados=10, anillos=5, achat=0.45)
    return p.objeto("deco_nv_hongos_luminosos")


def nv_bonsai():
    p = Pieza([NV_BRONCE_OSC, NV_TIERRA, NV_MADERA, NV_PLANTA_OSC, NV_PLANTA, NV_PIEDRA])
    p.caja(0, 0, 0.0, 0.34, 0.22, 0.07, 0)
    p.caja(0, 0, 0.065, 0.30, 0.18, 0.006, 1)
    p.esfera(0.09, 0.04, 0.07, 0.03, 5, lados=8, anillos=4, achat=0.6)
    p.tubo((-0.02, 0, 0.07), (0.02, 0, 0.18), 0.03, 0.02, 2, lados=8)
    p.tubo((0.02, 0, 0.18), (-0.08, 0.01, 0.28), 0.02, 0.012, 2, lados=7)
    p.tubo((0.02, 0, 0.18), (0.10, -0.02, 0.26), 0.016, 0.010, 2, lados=7)
    for (x, y, z, r, mi) in ((-0.10, 0.01, 0.30, 0.07, 3), (0.11, -0.02, 0.28, 0.06, 4), (0.0, 0.0, 0.33, 0.06, 3)):
        p.esfera(x, y, z, r, mi, lados=10, anillos=5, achat=0.55)
    return p.objeto("deco_nv_bonsai")


def nv_terrario():
    p = Pieza([NV_BRONCE, NV_CRISTAL, NV_TIERRA, NV_PLANTA, NV_PIEDRA, NV_HONGO])
    p.caja(0, 0, 0.0, 0.40, 0.24, 0.03, 0)
    p.caja(0, 0, 0.03, 0.38, 0.22, 0.26, 1)
    p.caja(0, 0, 0.29, 0.40, 0.24, 0.02, 0)
    p.caja(0, 0, 0.03, 0.36, 0.20, 0.05, 2)
    for (x, y) in ((-0.10, 0.03), (0.06, -0.04), (0.12, 0.05)):
        for k in range(4):
            a = 2 * math.pi * k / 4 + x
            p.lamina((x, y, 0.08), (math.cos(a), math.sin(a), 1.6), 0.03, 0.12, 0.006, 3, punta=0.2)
    p.esfera(0.0, 0.05, 0.08, 0.04, 4, lados=8, anillos=4, achat=0.6)
    p.esfera(-0.04, -0.05, 0.09, 0.015, 5, lados=8, anillos=4)
    return p.objeto("deco_nv_terrario")


def nv_bandeja_hidroponica():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_PLANTA, NV_LUZ_BLANCA, NV_LIQ_AZUL, NV_PLANTA_OSC])
    p.caja(0, 0, 0.0, 0.60, 0.26, 0.10, 0)
    p.caja(0, 0, 0.09, 0.56, 0.22, 0.004, 4)
    for k in range(5):
        x = -0.22 + k * 0.11
        for j in range(4):
            a = 2 * math.pi * j / 4 + k
            p.lamina((x, 0, 0.10), (math.cos(a), math.sin(a), 1.5), 0.035, 0.12, 0.006, 2 if k % 2 else 5, punta=0.3)
    for x in (-0.28, 0.28):
        p.tubo((x, -0.10, 0.10), (x, -0.10, 0.40), 0.008, 0.008, 1)
    p.caja(0, -0.10, 0.40, 0.60, 0.05, 0.02, 1)
    p.caja(0, -0.10, 0.395, 0.56, 0.03, 0.006, 3)
    return p.objeto("deco_nv_bandeja_hidroponica")


# ============================ LUCES Y TECHO ============================

def nv_farol_nave():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_CRISTAL, NV_LUZ_AMBAR])
    p.cil(0, 0, 0.0, 0.07, 0.08, 0.03, 1, lados=8)
    p.cil(0, 0, 0.03, 0.05, 0.05, 0.16, 2, lados=8)
    p.cil(0, 0, 0.05, 0.022, 0.022, 0.11, 3, lados=8)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.39
        p.tubo((math.cos(a) * 0.055, math.sin(a) * 0.055, 0.03), (math.cos(a) * 0.055, math.sin(a) * 0.055, 0.19), 0.006, 0.006, 0, lados=5)
    p.cil(0, 0, 0.19, 0.07, 0.03, 0.04, 1, lados=8)
    p.anillo(0, 0, 0.25, 0.025, 0.006, 0, seg=10, plano="xz", lados=4)
    return p.objeto("deco_nv_farol_nave")


def nv_tira_luz():
    p = Pieza([NV_BRONCE_OSC, NV_LUZ_AMBAR, NV_CRISTAL])
    p.caja(0, 0.02, 0.0, 1.00, 0.04, 0.06, 0)
    p.caja(0, 0.041, 0.015, 0.94, 0.006, 0.03, 1)
    p.caja(0, 0.048, 0.01, 0.96, 0.004, 0.04, 2)
    return p.objeto("deco_nv_tira_luz")


def nv_aplique_pared():
    p = Pieza([NV_BRONCE, NV_LUZ_BLANCA, NV_BRONCE_OSC])
    p.caja(0, 0.01, 0.0, 0.12, 0.02, 0.22, 2)
    p.hexa([(-0.10, 0.02, 0.04), (0.10, 0.02, 0.04), (0.08, 0.12, 0.08), (-0.08, 0.12, 0.08),
            (-0.10, 0.02, 0.18), (0.10, 0.02, 0.18), (0.08, 0.12, 0.14), (-0.08, 0.12, 0.14)], 0)
    p.caja(0, 0.121, 0.085, 0.14, 0.006, 0.05, 1)
    return p.objeto("deco_nv_aplique_pared")


def nv_lampara_colgante():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_LUZ_AMBAR, NV_CRISTAL])
    p.cil(0, 0, 0.76, 0.08, 0.08, 0.04, 1, lados=12)
    p.tubo((0, 0, 0.76), (0, 0, 0.30), 0.006, 0.006, 1, lados=5)
    p.cil(0, 0, 0.14, 0.18, 0.06, 0.16, 0, lados=16)
    p.cil(0, 0, 0.12, 0.17, 0.17, 0.02, 3, lados=16)
    p.esfera(0, 0, 0.14, 0.05, 2, lados=10, anillos=6)
    return p.objeto("deco_nv_lampara_colgante")


def nv_cables_techo():
    p = Pieza([NV_GRIS_OSC, NV_NEGRO, NV_NARANJA, NV_BRONCE_OSC])
    p.caja(0, 0, 0.56, 0.60, 0.16, 0.04, 3)
    for k, (x, caida, mi) in enumerate(((-0.24, 0.40, 1), (-0.10, 0.25, 2), (0.06, 0.48, 1), (0.20, 0.30, 0))):
        pts = []
        for j in range(7):
            t = j / 6
            xx = x + (0.30 if k % 2 == 0 else -0.22) * t
            z = 0.56 - caida * math.sin(math.pi * t)
            pts.append((xx, 0.02 * (k - 1.5), z))
        for a, b in zip(pts, pts[1:]):
            p.tubo(a, b, 0.012, 0.012, mi, lados=6)
    return p.objeto("deco_nv_cables_techo")


def nv_orbe_luz():
    p = Pieza([NV_BRONCE_OSC, NV_LUZ_BLANCA, NV_CRISTAL, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.08, 0.09, 0.03, 0, lados=14)
    p.esfera(0, 0, 0.12, 0.07, 1, lados=14, anillos=8)
    p.esfera(0, 0, 0.12, 0.09, 2, lados=14, anillos=8)
    p.anillo(0, 0, 0.12, 0.095, 0.006, 3, seg=20, plano="xz", lados=4)
    return p.objeto("deco_nv_orbe_luz")


def nv_velas_ritual():
    p = Pieza([NV_BRONCE, NV_HUESO, NV_LUZ_AMBAR, NV_BRONCE_OSC])
    p.cil(0, 0, 0.0, 0.14, 0.12, 0.02, 3, lados=16)
    for (x, y, h) in ((0.0, 0.0, 0.18), (0.07, 0.04, 0.12), (-0.07, 0.03, 0.14), (0.02, -0.08, 0.09), (-0.05, -0.06, 0.07)):
        p.cil(x, y, 0.02, 0.022, 0.022, h, 1, lados=10)
        p.esfera(x, y, 0.02 + h + 0.014, 0.010, 2, lados=6, anillos=4, achat=1.6)
    p.anillo(0, 0, 0.02, 0.13, 0.006, 0, seg=18, lados=4)
    return p.objeto("deco_nv_velas_ritual")


def nv_carillon():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_CRISTAL_ENERGIA, NV_HOLO])
    p.cil(0, 0, 0.60, 0.05, 0.05, 0.03, 1, lados=10)
    p.tubo((0, 0, 0.60), (0, 0, 0.46), 0.004, 0.004, 1, lados=4)
    p.anillo(0, 0, 0.46, 0.10, 0.006, 0, seg=16, lados=4)
    for k in range(6):
        a = 2 * math.pi * k / 6
        x, y = math.cos(a) * 0.10, math.sin(a) * 0.10
        l = 0.12 + (k % 3) * 0.06
        p.tubo((x, y, 0.46), (x, y, 0.46 - l), 0.002, 0.002, 1, lados=4)
        p.tubo((x, y, 0.46 - l), (x, y, 0.46 - l - 0.08), 0.012, 0.004, 2 + k % 2, lados=6)
    return p.objeto("deco_nv_carillon")


def nv_rejilla_ventilacion():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_LUZ_AMBAR])
    p.caja(0, 0, 0.04, 0.56, 0.56, 0.02, 0)
    for k in range(9):
        p.caja_rot(-0.22 + k * 0.055, 0, 0.0, 0.01, 0.48, 0.04, 0.0, 1)
    p.caja(0, 0, 0.0, 0.56, 0.02, 0.04, 0)
    p.caja(0.24, 0.24, 0.0, 0.02, 0.02, 0.008, 2)
    return p.objeto("deco_nv_rejilla_ventilacion")


CATALOGO += [
    ("nv_droide_astromecanico", nv_droide_astromecanico, "Droide astromecánico", "nave_droides", "suelo", "nave"),
    ("nv_droide_raton", nv_droide_raton, "Droide ratón", "nave_droides", "suelo", "nave"),
    ("nv_droide_limpieza", nv_droide_limpieza, "Droide de limpieza", "nave_droides", "suelo", "nave"),
    ("nv_droide_sonda", nv_droide_sonda, "Droide sonda desactivado", "nave_droides", "suelo", "nave"),
    ("nv_cabeza_droide_protocolo", nv_cabeza_droide_protocolo, "Cabeza de droide de protocolo", "nave_droides", "suelo", "nave"),
    ("nv_brazo_droide", nv_brazo_droide, "Brazo de droide de repuesto", "nave_droides", "suelo", "nave"),
    ("nv_droide_medico_mini", nv_droide_medico_mini, "Droide médico de bolsillo", "nave_droides", "suelo", "nave"),
    ("nv_tanque_curacion", nv_tanque_curacion, "Tanque de curación portátil", "nave_enfermeria", "suelo", "nave"),
    ("nv_maletin_medico", nv_maletin_medico, "Maletín médico", "nave_enfermeria", "suelo", "nave"),
    ("nv_bandeja_estimulantes", nv_bandeja_estimulantes, "Bandeja de estimulantes", "nave_enfermeria", "suelo", "nave"),
    ("nv_escaner_medico", nv_escaner_medico, "Escáner médico", "nave_enfermeria", "suelo", "nave"),
    ("nv_frascos_medicina", nv_frascos_medicina, "Frascos de medicina", "nave_enfermeria", "suelo", "nave"),
    ("nv_sable_vitrina", nv_sable_vitrina, "Espada de energía en vitrina", "nave_trofeos", "suelo", "nave"),
    ("nv_blaster_soporte", nv_blaster_soporte, "Pistola de rayos en soporte", "nave_trofeos", "suelo", "nave"),
    ("nv_rifle_bastidor", nv_rifle_bastidor, "Rifle en bastidor de pared", "nave_trofeos", "pared", "nave"),
    ("nv_casco_cazador", nv_casco_cazador, "Casco de cazarrecompensas", "nave_trofeos", "suelo", "nave"),
    ("nv_busto_armadura", nv_busto_armadura, "Busto con armadura", "nave_trofeos", "suelo", "nave"),
    ("nv_cristal_energia", nv_cristal_energia, "Cristal de energía antiguo", "nave_trofeos", "suelo", "nave"),
    ("nv_artefacto_antiguo", nv_artefacto_antiguo, "Artefacto de sabiduría antigua", "nave_trofeos", "suelo", "nave"),
    ("nv_mascara_ritual", nv_mascara_ritual, "Máscara ritual", "nave_trofeos", "pared", "nave"),
    ("nv_cuerno_trofeo", nv_cuerno_trofeo, "Cuernos de bestia en placa", "nave_trofeos", "pared", "nave"),
    ("nv_medalla_vitrina", nv_medalla_vitrina, "Medalla al valor enmarcada", "nave_trofeos", "pared", "nave"),
    ("nv_bandera_faccion", nv_bandera_faccion, "Estandarte de facción", "nave_trofeos", "pared", "nave"),
    ("nv_maqueta_caza", nv_maqueta_caza, "Maqueta de caza estelar", "nave_trofeos", "suelo", "nave"),
    ("nv_maqueta_carguero", nv_maqueta_carguero, "Maqueta de carguero ligero", "nave_trofeos", "suelo", "nave"),
    ("nv_poster_carreras", nv_poster_carreras, "Póster de carreras de vainas", "nave_trofeos", "pared", "nave"),
    ("nv_mapa_galaxia", nv_mapa_galaxia, "Mapa de la galaxia", "nave_trofeos", "pared", "nave"),
    ("nv_planta_bulbo", nv_planta_bulbo, "Planta de bulbo", "nave_plantas", "suelo", "nave"),
    ("nv_cactus_desertico", nv_cactus_desertico, "Cactus del desierto", "nave_plantas", "suelo", "nave"),
    ("nv_hongos_luminosos", nv_hongos_luminosos, "Hongos luminosos", "nave_plantas", "suelo", "nave"),
    ("nv_bonsai", nv_bonsai, "Bonsái estelar", "nave_plantas", "suelo", "nave"),
    ("nv_terrario", nv_terrario, "Terrario", "nave_plantas", "suelo", "nave"),
    ("nv_bandeja_hidroponica", nv_bandeja_hidroponica, "Bandeja hidropónica", "nave_plantas", "suelo", "nave"),
    ("nv_farol_nave", nv_farol_nave, "Farol de a bordo", "nave_luces", "suelo", "nave"),
    ("nv_tira_luz", nv_tira_luz, "Tira de luz", "nave_luces", "pared", "nave"),
    ("nv_aplique_pared", nv_aplique_pared, "Aplique de pared", "nave_luces", "pared", "nave"),
    ("nv_lampara_colgante", nv_lampara_colgante, "Lámpara colgante", "nave_luces", "techo", "nave"),
    ("nv_cables_techo", nv_cables_techo, "Cables colgando del techo", "nave_luces", "techo", "nave"),
    ("nv_orbe_luz", nv_orbe_luz, "Orbe de luz", "nave_luces", "suelo", "nave"),
    ("nv_velas_ritual", nv_velas_ritual, "Velas rituales", "nave_luces", "suelo", "nave"),
    ("nv_carillon", nv_carillon, "Carillón de cristales", "nave_luces", "techo", "nave"),
    ("nv_rejilla_ventilacion", nv_rejilla_ventilacion, "Rejilla de ventilación", "nave_luces", "techo", "nave"),
]
