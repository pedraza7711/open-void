# Tercera tanda (parte 3 de 3): droides de trabajo, vida nocturna de
# cantina y exteriores de jardin. Se carga con exec() desde
# blender_decoracion.py y reutiliza materiales y ayudantes anteriores.

FIELTRO_AZUL = material("deco_fieltro_azul", (0.06, 0.20, 0.42), 1.0)
ROCA = material("deco_roca", (0.42, 0.40, 0.38), 1.0)
ROCA2 = material("deco_roca_clara", (0.55, 0.52, 0.47), 1.0)
HOJA = material("deco_hoja", (0.18, 0.42, 0.16), 0.9)
HOJA2 = material("deco_hoja_clara", (0.30, 0.55, 0.22), 0.9)
FLOR_ROSA = material("deco_flor_rosa", (0.90, 0.35, 0.55), 0.8)
FLOR_AMARILLA = material("deco_flor_amarilla", (0.95, 0.80, 0.20), 0.8)
CORTEZA = material("deco_corteza", (0.28, 0.20, 0.13), 1.0)
AGUA_LAGO = material("deco_agua_lago", (0.10, 0.36, 0.44), 0.1, 0.0, (0.05, 0.28, 0.36), 0.8, 0.70)
FOCO = material("deco_foco", (1.0, 0.96, 0.85), 0.3, 0.0, (1.0, 0.95, 0.80), 8.0)


def roca_facetada(p, cx, cy, r, mi, achat=0.7, giro=0.0, lados=7, anillos=4):
    """Roca de pocas caras: esfera baja y girada, con radios desiguales."""
    p.esfera(cx, cy, 0.0, r, mi, lados=lados, anillos=anillos, achat=achat)


# ============================== DROIDES ==============================

def droide_carga():
    p = Pieza([AMARILLO, METAL, NEGRO, ROJO, LUZ, METAL_CL, CASCO, AZUL_ACERO])
    for s in (-1, 1):
        p.caja(s * 0.50, 0.0, 0.0, 0.26, 1.30, 0.34, 2)
        for k in range(6):
            p.cil(s * 0.50, -0.52 + k * 0.21, 0.13, 0.13, 0.13, 0.26, 1, lados=10)
        for k in range(10):
            p.caja(s * 0.64, -0.56 + k * 0.125, 0.03, 0.03, 0.05, 0.28, 5)
    p.caja(0, 0, 0.30, 1.06, 1.14, 0.20, 1)
    p.caja(0, -0.10, 0.50, 0.96, 0.80, 0.44, 0)
    for k in range(6):
        p.caja_rot(-0.42 + k * 0.17, 0.302, 0.56, 0.09, 0.004, 0.30, 0.0, 3 if k % 2 else 2)
    p.caja(0, 0.30, 0.50, 0.96, 0.02, 0.06, 0)
    p.caja(0, -0.10, 0.94, 0.96, 0.80, 0.03, 1)
    p.caja(-0.34, 0.14, 0.94, 0.28, 0.24, 0.20, 6)                                    # cabina de sensores
    p.tubo((-0.34, 0.27, 1.04), (-0.34, 0.30, 1.04), 0.07, 0.07, 3, lados=12)
    p.tubo((-0.34, 0.30, 1.04), (-0.34, 0.305, 1.04), 0.04, 0.04, 4, lados=10)
    p.cil(0.30, -0.10, 0.97, 0.07, 0.05, 0.12, 3, lados=10)
    p.esfera(0.30, -0.10, 1.12, 0.07, 4, lados=8, anillos=5)
    for s in (-1, 1):                                                                # brazos de horquilla
        p.esfera(s * 0.52, 0.34, 0.66, 0.08, 1, lados=8, anillos=5)
        p.tubo((s * 0.52, 0.34, 0.66), (s * 0.52, 0.66, 0.50), 0.05, 0.045, 5, lados=8)
        p.caja(s * 0.52, 0.86, 0.44, 0.09, 0.62, 0.05, 1)
        p.caja(s * 0.52, 0.86, 0.49, 0.06, 0.60, 0.01, 3)
    p.caja(0.0, 0.88, 0.50, 0.70, 0.56, 0.36, 6)                                     # caja alzada
    p.caja(0.0, 0.88, 0.50, 0.74, 0.60, 0.03, 1)
    p.caja(0.0, 0.88, 0.86, 0.74, 0.60, 0.03, 1)
    p.caja(0.0, 1.181, 0.62, 0.30, 0.004, 0.10, 3)
    p.caja(-0.42, -0.62, 0.60, 0.10, 0.10, 0.30, 2)
    p.tubo((0, -0.52, 0.94), (0, -0.52, 1.16), 0.010, 0.010, 1, lados=4)
    p.tubo((0, -0.52, 1.16), (0.20, -0.52, 1.24), 0.010, 0.010, 1, lados=4)
    return p.objeto("deco_droide_carga")


def droide_reparador():
    p = Pieza([METAL, NARANJA, LUZ, NEGRO, CASCO, METAL_CL, ROJO, LUZ_CIAN])
    p.esfera(0, 0, 0.44, 0.30, 1, lados=14, anillos=8, achat=0.65)
    p.cil(0, 0, 0.30, 0.34, 0.34, 0.06, 2, lados=14)
    p.anillo(0, 0, 0.46, 0.30, 0.012, 0, seg=24, lados=5)
    for k in range(6):
        a = 2 * math.pi * k / 6 + 0.26
        x, y = math.cos(a), math.sin(a)
        cadena(p, [(x * 0.26, y * 0.26, 0.36), (x * 0.52, y * 0.52, 0.58), (x * 0.78, y * 0.78, 0.34), (x * 0.94, y * 0.94, 0.0)], 0.030, 0.016, 0, lados=6)
        p.esfera(x * 0.52, y * 0.52, 0.58, 0.035, 5, lados=6, anillos=4)
        p.cil(x * 0.94, y * 0.94, 0.0, 0.035, 0.03, 0.02, 3, lados=6)
    p.tubo((0.0, 0.28, 0.52), (0.0, 0.40, 0.52), 0.08, 0.07, 3, lados=12)
    p.tubo((0.0, 0.39, 0.52), (0.0, 0.42, 0.52), 0.05, 0.05, 7, lados=10)
    p.cil(0, 0, 0.62, 0.10, 0.07, 0.10, 3, lados=10)
    p.tubo((0.10, 0.0, 0.66), (0.10, 0.06, 0.94), 0.010, 0.010, 3, lados=4)
    p.esfera(0.10, 0.06, 0.96, 0.03, 6, lados=6, anillos=4)
    cadena(p, [(0.18, 0.18, 0.50), (0.30, 0.36, 0.70), (0.30, 0.56, 0.62), (0.26, 0.70, 0.40)], 0.035, 0.022, 5, lados=6)   # brazo soldador
    p.tubo((0.26, 0.70, 0.40), (0.26, 0.78, 0.30), 0.02, 0.012, 5, lados=6)
    p.esfera(0.26, 0.79, 0.29, 0.014, 6, lados=5, anillos=3)
    cadena(p, [(-0.18, 0.18, 0.50), (-0.30, 0.34, 0.66), (-0.34, 0.50, 0.56), (-0.30, 0.62, 0.36)], 0.035, 0.022, 5, lados=6)  # pinza
    p.caja(-0.30, 0.66, 0.30, 0.05, 0.10, 0.03, 1)
    p.caja(-0.34, 0.66, 0.30, 0.03, 0.10, 0.05, 1)
    p.caja(-0.42, -0.42, 0.0, 0.34, 0.24, 0.10, 4)                                       # bandeja de herramientas
    for k in range(4):
        p.caja(-0.52 + k * 0.07, -0.42, 0.10, 0.02, 0.16, 0.02, 5 if k % 2 else 6)
    p.caja(0.0, -0.30, 0.42, 0.30, 0.04, 0.16, 4)
    return p.objeto("deco_droide_reparador")


# ============================== CANTINA ==============================

def mesa_alta():
    p = Pieza([METAL, NEGRO, LUZ_CIAN, CERAMICA, AGUA, FUEGO, PANTALLA, CASCO])
    p.cil(0, 0, 0.0, 0.34, 0.30, 0.04, 0, lados=18)
    p.anillo(0, 0, 0.045, 0.30, 0.007, 2, seg=24, lados=4)
    p.cil(0, 0, 0.04, 0.05, 0.04, 1.02, 0, lados=10)
    p.cil(0, 0, 0.30, 0.10, 0.10, 0.04, 7, lados=10)
    p.anillo(0, 0, 0.32, 0.22, 0.014, 0, seg=22, lados=5)
    for k in range(4):
        a = math.pi / 2 * k
        p.tubo((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.32), (math.cos(a) * 0.22, math.sin(a) * 0.22, 0.32), 0.008, 0.008, 0, lados=4)
    p.cil(0, 0, 1.02, 0.40, 0.40, 0.05, 1, lados=24)
    p.cil(0, 0, 1.07, 0.38, 0.38, 0.012, 1, lados=24)
    p.anillo(0, 0, 1.08, 0.385, 0.010, 2, seg=28, lados=4)
    p.cil(0.14, 0.10, 1.082, 0.028, 0.034, 0.10, 3, lados=10)
    p.cil(0.14, 0.10, 1.09, 0.024, 0.024, 0.05, 4, lados=8)
    p.cil(-0.16, -0.06, 1.082, 0.030, 0.030, 0.11, 3, lados=10)
    p.cil(-0.16, -0.06, 1.09, 0.026, 0.026, 0.06, 5, lados=8)
    p.caja(0.0, 0.0, 1.082, 0.10, 0.07, 0.03, 6)
    p.caja(0.0, 0.0, 1.112, 0.08, 0.05, 0.004, 2)
    p.cil(-0.20, 0.20, 1.082, 0.05, 0.05, 0.012, 7, lados=10)
    return p.objeto("deco_mesa_alta")


def taburete_alto():
    p = Pieza([METAL, CUERO_ROJO, NEGRO, LUZ_CIAN, CASCO])
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        p.tubo((math.cos(a) * 0.12, math.sin(a) * 0.12, 0.74), (math.cos(a) * 0.26, math.sin(a) * 0.26, 0.0), 0.020, 0.016, 0)
        p.cil(math.cos(a) * 0.26, math.sin(a) * 0.26, 0.0, 0.03, 0.03, 0.02, 2, lados=8)
    p.anillo(0, 0, 0.30, 0.17, 0.014, 0, seg=20, lados=5)
    p.anillo(0, 0, 0.50, 0.15, 0.010, 0, seg=20, lados=4)
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        p.tubo((math.cos(a) * 0.17, math.sin(a) * 0.17, 0.30), (math.cos(a) * 0.15, math.sin(a) * 0.15, 0.50), 0.008, 0.008, 0, lados=4)
    p.cil(0, 0, 0.72, 0.16, 0.16, 0.04, 0, lados=16)
    p.cil(0, 0, 0.76, 0.19, 0.20, 0.10, 1, lados=18)
    p.esfera(0, 0, 0.86, 0.20, 1, lados=18, anillos=6, achat=0.25)
    p.anillo(0, 0, 0.83, 0.20, 0.006, 4, seg=24, lados=3)
    p.anillo(0, 0, 0.72, 0.19, 0.006, 3, seg=24, lados=3)
    return p.objeto("deco_taburete_alto")


def escenario():
    p = Pieza([MADERA_OSC, NEGRO, METAL, LED_AZUL, TELA_ROJA, FOCO, ORO_VIEJO, METAL_CL, MADERA])
    p.caja(0, 0, 0.0, 3.60, 2.40, 0.40, 0)
    for k in range(9):
        p.caja(-1.60 + k * 0.40, 1.21, 0.10, 0.34, 0.012, 0.20, 1)
    p.caja(0, 1.212, 0.34, 3.60, 0.010, 0.03, 3)
    p.caja(0, 1.212, 0.04, 3.60, 0.010, 0.03, 3)
    p.caja(0, 0, 0.40, 3.50, 2.30, 0.03, 8)
    for k in range(8):
        p.caja(0, -1.0 + k * 0.28, 0.43, 3.50, 0.008, 0.004, 1)
    for k in range(4):                                                               # escalones
        p.caja(1.40, 1.30 + k * 0.28, 0.0, 0.90, 0.28, 0.10 * (k + 1) + 0.06 * (3 - k), 0)
    for sx in (-1.70, 1.70):                                                          # cercha
        p.tubo((sx, -1.0, 0.43), (sx, -1.0, 3.00), 0.040, 0.040, 2)
    p.tubo((-1.70, -1.0, 3.00), (1.70, -1.0, 3.00), 0.040, 0.040, 2)
    p.tubo((-1.70, -1.0, 2.60), (1.70, -1.0, 2.60), 0.024, 0.024, 2, lados=6)
    for k in range(16):
        x0 = -1.70 + k * 0.2125
        p.tubo((x0, -1.0, 2.60), (x0 + 0.106, -1.0, 3.00), 0.014, 0.014, 2, lados=4)
        p.tubo((x0 + 0.106, -1.0, 3.00), (x0 + 0.2125, -1.0, 2.60), 0.014, 0.014, 2, lados=4)
    p.caja(0, -1.10, 0.43, 3.30, 0.06, 2.10, 1)                                        # telon de fondo
    for k in range(7):
        p.caja(-1.5 + k * 0.5, -1.06, 0.60, 0.04, 0.02, 1.80, 4)
    for s in (-1, 1):
        p.hexa([(s * 1.68, -0.9, 0.43), (s * 1.30, -0.9, 0.43), (s * 1.30, -0.9, 2.60), (s * 1.68, -0.9, 2.60),
                (s * 1.68, -0.78, 0.43), (s * 1.30, -0.78, 0.43), (s * 1.30, -0.78, 2.60), (s * 1.68, -0.78, 2.60)], 4)
        for k in range(5):
            p.tubo((s * (1.68 - k * 0.076), -0.78, 0.60), (s * (1.68 - k * 0.076), -0.78, 2.50), 0.006, 0.006, 6, lados=3)
        p.caja(s * 1.30, -0.30, 0.43, 0.50, 0.44, 0.90, 1)                            # altavoces
        p.tubo((s * 1.30, -0.079, 0.90), (s * 1.30, -0.075, 0.90), 0.16, 0.16, 2, lados=16)
        p.tubo((s * 1.30, -0.075, 0.90), (s * 1.30, -0.070, 0.90), 0.05, 0.05, 1, lados=10)
        p.tubo((s * 1.30, -0.079, 1.20), (s * 1.30, -0.075, 1.20), 0.08, 0.08, 2, lados=12)
    for x in (-1.2, -0.4, 0.4, 1.2):                                                   # focos colgados
        p.caja(x, -0.98, 2.80, 0.12, 0.12, 0.14, 1)
        p.tubo((x, -0.92, 2.80), (x + 0.02, -0.80, 2.70), 0.05, 0.06, 2, lados=8)
        p.tubo((x + 0.02, -0.80, 2.70), (x + 0.03, -0.77, 2.68), 0.05, 0.05, 5, lados=8)
    p.tubo((0.20, 0.30, 0.43), (0.20, 0.30, 1.50), 0.012, 0.012, 2, lados=6)
    p.cil(0.20, 0.30, 0.43, 0.10, 0.08, 0.02, 2, lados=10)
    p.tubo((0.20, 0.30, 1.50), (0.20, 0.36, 1.58), 0.012, 0.012, 2, lados=6)
    p.esfera(0.20, 0.38, 1.60, 0.03, 1, lados=8, anillos=5)
    p.caja(-0.90, 0.10, 0.43, 0.40, 0.40, 0.40, 1)                                     # bafle de monitor
    p.caja(-0.90, 0.30, 0.56, 0.30, 0.02, 0.20, 2)
    for k in range(8):
        p.cil(-1.5 + k * 0.42, 0.98, 0.43, 0.02, 0.02, 0.015, 3, lados=6)
    return p.objeto("deco_escenario")


def foco_escenario():
    p = Pieza([METAL, NEGRO, FOCO, METAL_CL, ROJO])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        p.tubo((math.cos(a) * 0.04, math.sin(a) * 0.04, 1.30), (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.0), 0.024, 0.018, 0)
        p.cil(math.cos(a) * 0.55, math.sin(a) * 0.55, 0.0, 0.04, 0.04, 0.03, 1, lados=8)
        p.tubo((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.70), (math.cos(a + 2.09) * 0.08, math.sin(a + 2.09) * 0.08, 0.70), 0.008, 0.008, 3, lados=4)
    p.cil(0, 0, 1.28, 0.06, 0.05, 0.16, 0, lados=12)
    p.tubo((0, 0, 1.40), (0, 0, 1.90), 0.030, 0.026, 3)
    p.cil(0, 0, 1.58, 0.038, 0.038, 0.05, 4, lados=8)
    p.tubo((-0.16, 0, 1.94), (0.16, 0, 1.94), 0.020, 0.020, 0)
    p.tubo((-0.16, 0.0, 1.94), (-0.16, 0.14, 1.90), 0.018, 0.018, 0, lados=6)
    p.tubo((0.16, 0.0, 1.94), (0.16, 0.14, 1.90), 0.018, 0.018, 0, lados=6)
    p.tubo((0, 0.06, 1.90), (0, 0.44, 1.90), 0.13, 0.19, 1, lados=16)
    p.tubo((0, 0.44, 1.90), (0, 0.47, 1.90), 0.20, 0.20, 3, lados=16)
    p.tubo((0, 0.47, 1.90), (0, 0.475, 1.90), 0.17, 0.17, 2, lados=16)
    for k in range(4):                                                                  # aletas de sombra
        a = math.pi / 2 * k
    p.caja(0, 0.50, 2.05, 0.30, 0.10, 0.008, 1)
    p.caja(0, 0.50, 1.74, 0.30, 0.10, 0.008, 1)
    p.caja(-0.16, 0.50, 1.90, 0.008, 0.10, 0.30, 1)
    p.caja(0.16, 0.50, 1.90, 0.008, 0.10, 0.30, 1)
    p.cil(0, -0.06, 1.98, 0.05, 0.05, 0.04, 3, lados=8)
    p.cil(0, -0.20, 1.86, 0.02, 0.02, 0.10, 4, lados=6)
    cadena(p, [(0, -0.10, 1.90), (0.10, -0.30, 1.30), (0.40, -0.40, 0.60), (0.55, -0.20, 0.02)], 0.008, 0.008, 1, lados=4)
    return p.objeto("deco_foco_escenario")


def narguile():
    p = Pieza([ORO_VIEJO, VIDRIO, METAL, TELA_ROJA, FUEGO, CERAMICA_AZUL, NEGRO, AGUA])
    p.cil(0, 0, 0.0, 0.20, 0.16, 0.06, 0, lados=16)
    p.esfera(0, 0, 0.34, 0.24, 1, lados=16, anillos=9, achat=1.10)
    p.esfera(0, 0, 0.30, 0.20, 7, lados=12, anillos=7, achat=0.85)
    p.anillo(0, 0, 0.34, 0.245, 0.010, 0, seg=24, lados=4)
    p.cil(0, 0, 0.58, 0.10, 0.06, 0.06, 0, lados=12)
    p.tubo((0, 0, 0.64), (0, 0, 1.16), 0.032, 0.026, 0)
    for z in (0.78, 0.96):
        p.esfera(0, 0, z, 0.05, 0, lados=8, anillos=5)
    p.cil(0, 0, 1.12, 0.14, 0.18, 0.06, 0, lados=16)
    p.cil(0, 0, 1.18, 0.10, 0.10, 0.10, 5, lados=12)
    p.cil(0, 0, 1.28, 0.10, 0.10, 0.012, 4, lados=12)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.cil(math.cos(a) * 0.05, math.sin(a) * 0.05, 1.29, 0.014, 0.014, 0.008, 4, lados=5)
    p.cil(0, 0, 1.06, 0.20, 0.20, 0.008, 0, lados=16)
    p.esfera(0.0, 0.0, 1.32, 0.05, 4, lados=6, anillos=4, achat=0.5)
    for (s, ang) in ((-1, 0.0), (1, 0.0)):                                            # mangueras
        cadena(p, [(s * 0.06, 0.10, 0.50), (s * 0.30, 0.22, 0.42), (s * 0.48, 0.50, 0.20), (s * 0.34, 0.86, 0.05)], 0.020, 0.020, 3, lados=6)
        p.tubo((s * 0.34, 0.86, 0.05), (s * 0.30, 0.98, 0.04), 0.020, 0.028, 0, lados=8)
        p.tubo((s * 0.30, 0.98, 0.04), (s * 0.29, 1.04, 0.04), 0.028, 0.020, 2, lados=8)
    p.cil(0, 0, 0.0, 0.42, 0.42, 0.014, 5, lados=20)
    p.anillo(0, 0, 0.02, 0.42, 0.010, 0, seg=24, lados=4)
    p.caja(-0.28, -0.20, 0.014, 0.12, 0.10, 0.03, 6)
    p.cil(0.24, -0.20, 0.014, 0.04, 0.03, 0.08, 1, lados=8)
    return p.objeto("deco_narguile")


def mesa_billar():
    p = Pieza([MADERA_OSC, FIELTRO_AZUL, CUERO, NEGRO, BLANCO, ROJO, AMARILLO, VERDE, ORO_VIEJO, MADERA])
    for sx in (-0.98, 0.98):
        for sy in (-0.48, 0.48):
            p.caja(sx, sy, 0.0, 0.16, 0.16, 0.10, 0)
            p.cil(sx, sy, 0.10, 0.10, 0.09, 0.68, 0, lados=10)
            p.caja(sx, sy, 0.78, 0.18, 0.18, 0.04, 0)
    p.caja(0, 0, 0.80, 2.50, 1.34, 0.14, 0)
    p.caja(0, 0, 0.94, 2.30, 1.14, 0.02, 1)
    for (x, y, sx, sy) in ((0, 0.62, 2.30, 0.10), (0, -0.62, 2.30, 0.10), (1.20, 0, 0.10, 1.34), (-1.20, 0, 0.10, 1.34)):
        p.caja(x, y, 0.94, sx + (0.10 if sy < 0.2 else 0), sy + (0.10 if sx < 0.2 else 0), 0.08, 0)
        p.caja(x * 0.94, y * 0.94, 0.94, sx * (0.94 if sy < 0.2 else 0.1), sy * (0.94 if sx < 0.2 else 0.1), 0.04, 2)
    for (x, y) in ((-1.14, -0.58), (1.14, -0.58), (-1.14, 0.58), (1.14, 0.58), (0.0, -0.64), (0.0, 0.64)):
        p.cil(x, y, 0.92, 0.075, 0.075, 0.04, 3, lados=12)
        p.anillo(x, y, 0.96, 0.08, 0.008, 8, seg=12, lados=3)
    for k in range(6):
        p.caja(-1.0 + k * 0.4, 0.665, 0.985, 0.05, 0.02, 0.005, 8)
        p.caja(-1.0 + k * 0.4, -0.665, 0.985, 0.05, 0.02, 0.005, 8)
    n = 0
    for fila in range(5):                                                                # bolas en triangulo
        for j in range(fila + 1):
            x = 0.45 + fila * 0.062
            y = (j - fila / 2) * 0.066
            p.esfera(x, y, 0.97, 0.028, 5 + (n % 3), lados=8, anillos=5)
            n += 1
    p.esfera(-0.55, 0.05, 0.97, 0.028, 4, lados=8, anillos=5)
    p.tubo((-0.30, -0.30, 0.98), (-1.10, -0.44, 0.98), 0.010, 0.006, 9, lados=5)          # taco sobre la mesa
    p.tubo((-1.10, -0.44, 0.98), (-1.30, -0.47, 0.98), 0.011, 0.011, 2, lados=5)
    p.cil(0.10, 0.30, 0.94, 0.015, 0.015, 0.02, 1, lados=6)
    return p.objeto("deco_mesa_billar")


# ============================== EXTERIORES ==============================

def arbol_grande():
    p = Pieza([CORTEZA, HOJA, HOJA2, MUSGO, ROCA])
    p.tubo((0, 0, 0.0), (0.05, 0.02, 1.60), 0.36, 0.22, 0, lados=12)
    p.tubo((0.05, 0.02, 1.60), (0.10, 0.0, 2.30), 0.22, 0.15, 0, lados=10)
    for k in range(7):
        a = 2 * math.pi * k / 7 + 0.3
        cadena(p, [(math.cos(a) * 0.20, math.sin(a) * 0.20, 0.50), (math.cos(a) * 0.46, math.sin(a) * 0.46, 0.14), (math.cos(a) * 0.76, math.sin(a) * 0.76, 0.0)], 0.10, 0.04, 0, lados=6)
    for k, (x, y, z, dx, dy, dz) in enumerate(((0.10, 0.0, 2.10, 1.10, 0.30, 3.10), (0.10, 0.0, 2.20, -1.00, -0.30, 3.20),
                                              (0.08, 0.0, 2.30, 0.20, 1.10, 3.30), (0.08, 0.0, 2.30, -0.10, -1.10, 3.20),
                                              (0.06, 0.0, 1.70, 0.90, -0.70, 2.60), (0.06, 0.0, 1.80, -0.80, 0.80, 2.70))):
        cadena(p, [(x, y, z), ((x + dx) / 2 + 0.05, (y + dy) / 2, (z + dz) / 2 - 0.10), (dx, dy, dz)], 0.11, 0.03, 0, lados=6)
    for (x, y, z, r, mi) in ((0.1, 0.0, 3.90, 1.30, 1), (1.30, 0.30, 3.40, 1.00, 2), (-1.20, -0.30, 3.50, 1.05, 1),
                             (0.20, 1.30, 3.60, 1.00, 2), (-0.10, -1.30, 3.50, 0.95, 1), (1.00, -0.90, 3.00, 0.80, 1),
                             (-0.90, 0.90, 3.10, 0.85, 2), (0.10, 0.10, 4.60, 0.90, 2), (0.9, 0.7, 4.10, 0.75, 1), (-0.8, -0.7, 4.10, 0.75, 2)):
        p.esfera(x, y, z, r, mi, lados=10, anillos=6, achat=0.78)
    for k in range(4):
        a = k * 1.7
        p.esfera(math.cos(a) * 0.9, math.sin(a) * 0.9, 0.12, 0.16 + 0.03 * (k % 2), 4, lados=6, anillos=4, achat=0.8)
    p.caja(0.30, 0.34, 0.0, 0.12, 0.10, 0.04, 3)
    return p.objeto("deco_arbol_grande")


def seto():
    p = Pieza([HOJA, HOJA2, CORTEZA, FLOR_ROSA, FLOR_AMARILLA, TIERRA, ROCA])
    p.caja(0, 0, 0.0, 2.20, 0.66, 0.20, 5)
    for k in range(5):
        p.caja(-0.90 + k * 0.45, 0.0, 0.10, 0.44, 0.70, 0.10, 6)
    x = -0.90
    for k in range(5):
        h = 0.80 + 0.10 * (k % 2)
        p.caja(x + k * 0.45, 0.0, 0.20, 0.44, 0.56, h, 0 if k % 2 else 1)
        p.esfera(x + k * 0.45, 0.0, 0.20 + h, 0.30, 1 - (k % 2), lados=10, anillos=5, achat=0.55)
    for k in range(18):
        a = k * 2.399963
        px, pz = -0.95 + (k * 0.11) % 1.9, 0.40 + (k * 0.27) % 0.7
        p.esfera(px, 0.29 if k % 2 else -0.29, pz, 0.028, 3 + (k % 2), lados=6, anillos=4)
    p.lamina((-1.0, 0.36, 0.20), (0, 0.2, 1.0), 0.06, 0.24, 0.01, 1, punta=0.2)
    p.lamina((1.0, 0.36, 0.20), (0, 0.2, 1.0), 0.06, 0.20, 0.01, 1, punta=0.2)
    return p.objeto("deco_seto")


def estanque():
    p = Pieza([ROCA, ROCA2, AGUA_LAGO, HOJA2, FLOR_ROSA, NARANJA, CORTEZA, HOJA, TIERRA])
    p.cil(0, 0, 0.0, 1.35, 1.35, 0.03, 8, lados=22)
    p.cil(0, 0, 0.03, 1.22, 1.22, 0.03, 2, lados=22)
    for k in range(16):
        a = 2 * math.pi * k / 16
        r = 1.28 + 0.06 * (k % 3)
        p.esfera(math.cos(a) * r, math.sin(a) * r * 0.78, 0.16, 0.20 + 0.05 * (k % 4), 0 if k % 2 else 1, lados=7, anillos=4, achat=0.75)
    for (x, y, r) in ((0.30, 0.10, 0.20), (-0.40, 0.30, 0.16), (0.60, -0.30, 0.18), (-0.20, -0.36, 0.15), (0.10, 0.50, 0.13)):
        p.cil(x, y, 0.062, r, r, 0.012, 3, lados=12)
        p.lamina((x, y, 0.074), (1, 0, 0), 0.03, r, 0.004, 2, punta=0.5)
    for (x, y) in ((0.30, 0.10), (-0.40, 0.30), (0.60, -0.30)):
        for j in range(6):
            a = 2 * math.pi * j / 6
            p.lamina((x, y, 0.078), (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.6), 0.04, 0.09, 0.008, 4, punta=0.2)
        p.esfera(x, y, 0.09, 0.02, 5 if False else 4, lados=6, anillos=4)
    for (x, y, giro) in ((-0.10, 0.10, 0.5), (0.20, -0.10, 2.4), (0.40, 0.36, 4.0)):
        p.esfera(x, y, 0.05, 0.06, 5, lados=8, anillos=5, achat=0.6)
        p.lamina((x - math.cos(giro) * 0.05, y - math.sin(giro) * 0.05, 0.05), (-math.cos(giro), -math.sin(giro), 0), 0.05, 0.06, 0.008, 5, punta=0.4)
    for k in range(10):
        a = 2 * math.pi * k / 10 + 0.2
        r = 1.0 + 0.06 * (k % 2)
        x, y = math.cos(a) * r, math.sin(a) * r * 0.78
        for j in range(3):
            p.lamina((x + j * 0.03, y, 0.10), (0.1 * j, 0, 1), 0.03, 0.55 + 0.10 * j, 0.008, 7, punta=0.1)
    p.cil(0.55, 0.30, 0.0, 0.05, 0.05, 0.14, 6, lados=6)
    return p.objeto("deco_estanque")


def rocas():
    p = Pieza([ROCA, ROCA2, MUSGO, HOJA, HOJA2, TIERRA])
    for (x, y, r, achat, mi) in ((0.0, 0.0, 0.78, 0.85, 0), (0.72, 0.30, 0.52, 0.80, 1), (-0.66, 0.34, 0.46, 0.90, 0),
                                 (0.30, -0.66, 0.42, 0.75, 1), (-0.30, -0.62, 0.36, 0.85, 0), (1.10, -0.20, 0.30, 0.80, 1)):
        p.esfera(x, y, 0.0, r, mi, lados=8, anillos=5, achat=achat)
        p.esfera(x + 0.06, y - 0.04, r * achat * 0.6, r * 0.62, 1 - mi if mi < 2 else 0, lados=6, anillos=4, achat=0.7)
    for (x, y, z, r) in ((0.10, 0.06, 0.66, 0.30), (0.74, 0.34, 0.42, 0.20), (-0.60, 0.30, 0.38, 0.18)):
        p.esfera(x, y, z, r, 2, lados=8, anillos=4, achat=0.30)
    for k in range(9):
        a = k * 1.3
        x, y = math.cos(a) * 0.92, math.sin(a) * 0.72
        for j in range(4):
            p.lamina((x + j * 0.02, y, 0.0), (0.2 * (j - 1.5), 0.1, 1.0), 0.03, 0.18 + 0.05 * j, 0.006, 3 + (j % 2), punta=0.1)
    p.cil(0, 0.0, 0.0, 1.60, 1.60, 0.004, 5, lados=18)
    return p.objeto("deco_rocas")


def valla():
    p = Pieza([MADERA, MADERA_OSC, HIERRO, MUSGO, CORTEZA])
    for x in (-1.20, 0.0, 1.20):
        p.caja(x, 0.0, 0.0, 0.12, 0.12, 1.05, 1)
        p.hexa([(x - 0.06, -0.06, 1.05), (x + 0.06, -0.06, 1.05), (x + 0.06, 0.06, 1.05), (x - 0.06, 0.06, 1.05),
                (x - 0.01, -0.01, 1.14), (x + 0.01, -0.01, 1.14), (x + 0.01, 0.01, 1.14), (x - 0.01, 0.01, 1.14)], 1)
    for z in (0.32, 0.72):
        p.caja(0, -0.05, z, 2.60, 0.05, 0.10, 4)
    for k in range(13):
        x = -1.14 + k * 0.19
        h = 0.86 + 0.05 * ((k * 3) % 3)
        p.caja(x, 0.03, 0.06, 0.13, 0.03, h, 0)
        p.hexa([(x - 0.065, 0.015, 0.06 + h), (x + 0.065, 0.015, 0.06 + h), (x + 0.065, 0.045, 0.06 + h), (x - 0.065, 0.045, 0.06 + h),
                (x, 0.015, 0.06 + h + 0.07), (x, 0.015, 0.06 + h + 0.07), (x, 0.045, 0.06 + h + 0.07), (x, 0.045, 0.06 + h + 0.07)], 0)
        for z in (0.32, 0.72):
            p.cil(x, 0.05, z + 0.05, 0.008, 0.008, 0.012, 2, lados=5)
    p.caja(0.60, 0.075, 0.20, 0.20, 0.006, 0.14, 3)
    p.caja(-0.90, 0.075, 0.06, 0.30, 0.006, 0.10, 3)
    p.caja(1.20, 0.09, 0.62, 0.05, 0.02, 0.14, 2)
    p.tubo((1.30, 0.06, 0.62), (1.30, 0.06, 0.62), 0.01, 0.01, 2)
    return p.objeto("deco_valla")


def cartel_casa():
    p = Pieza([MADERA, MADERA_OSC, HIERRO, ORO_VIEJO, PIEDRA, FLOR_ROSA, HOJA, LUZ])
    p.caja(0, 0, 0.0, 0.80, 0.80, 0.10, 4)
    for k in range(7):
        a = 2 * math.pi * k / 7
        p.esfera(math.cos(a) * 0.30, math.sin(a) * 0.30, 0.10, 0.10, 4, lados=6, anillos=4, achat=0.7)
    p.caja(0, 0, 0.10, 0.16, 0.16, 2.30, 1)
    p.caja(0, 0, 2.40, 0.22, 0.22, 0.06, 1)
    p.tubo((0, 0, 2.30), (0.90, 0, 2.30), 0.05, 0.05, 1, lados=8)
    for x in (0.26, 0.84):
        p.tubo((x, 0, 2.30), (x, 0, 1.98), 0.010, 0.010, 2, lados=4)
    p.caja(0.55, 0.0, 1.30, 0.86, 0.06, 0.70, 0)
    p.caja(0.55, 0.035, 1.34, 0.78, 0.012, 0.62, 1)
    p.caja(0.55, 0.045, 1.60, 0.62, 0.010, 0.10, 3)
    for k in range(6):
        p.caja(0.34 + k * 0.10, 0.052, 1.60, 0.05, 0.006, 0.08 - (k % 2) * 0.03, 1)
    p.caja(0.55, 0.045, 1.42, 0.50, 0.010, 0.05, 3)
    p.caja(0.55, 0.045, 1.34, 0.34, 0.010, 0.03, 3)
    p.esfera(0.55, 0.03, 1.30, 0.03, 3, lados=6, anillos=4)
    p.caja(-0.20, 0.0, 1.20, 0.28, 0.03, 0.03, 2)
    p.tubo((-0.08, 0.0, 2.14), (-0.30, 0.0, 2.30), 0.02, 0.02, 2, lados=5)
    p.cil(-0.34, 0.0, 2.30, 0.05, 0.05, 0.08, 2, lados=8)
    p.esfera(-0.34, 0.0, 2.34, 0.04, 7, lados=6, anillos=4)
    p.cil(0.04, 0.32, 0.10, 0.06, 0.05, 0.10, 4, lados=8)
    for j in range(4):
        p.lamina((0.04, 0.32, 0.20), (0.3 * (j - 1.5), 0.2, 1.0), 0.04, 0.16, 0.008, 6, punta=0.2)
    p.esfera(0.04, 0.34, 0.34, 0.03, 5, lados=6, anillos=4)
    return p.objeto("deco_cartel_casa")


def hamaca():
    p = Pieza([MADERA, TELA_ROJA, CREMA, HIERRO, MADERA_OSC, TELA_OCRE])
    for sx in (-1.50, 1.50):
        p.tubo((sx, -0.40, 0.0), (sx * 0.96, 0.0, 1.60), 0.040, 0.034, 0)
        p.tubo((sx, 0.40, 0.0), (sx * 0.96, 0.0, 1.60), 0.040, 0.034, 0)
        p.tubo((sx, -0.40, 0.0), (sx, 0.40, 0.0), 0.034, 0.034, 0)
        p.cil(sx * 0.96, 0.0, 1.56, 0.06, 0.06, 0.08, 3, lados=8)
    n = 16
    for k in range(n):
        t = (k + 0.5) / n
        x0, x1 = -1.30 + 2.60 * k / n, -1.30 + 2.60 * (k + 1) / n
        z = 1.42 - 0.72 * math.sin(math.pi * t)
        zn = 1.42 - 0.72 * math.sin(math.pi * (k + 1) / n)
        p.hexa([(x0, -0.45, z), (x1, -0.45, zn), (x1, 0.45, zn), (x0, 0.45, z),
                (x0, -0.45, z - 0.03), (x1, -0.45, zn - 0.03), (x1, 0.45, zn - 0.03), (x0, 0.45, z - 0.03)], 1 if k % 4 else 5)
        for y in (-0.45, 0.45):
            p.esfera((x0 + x1) / 2, y, z - 0.015, 0.02, 2, lados=5, anillos=3)
    for s in (-1, 1):
        for k in range(7):
            y = -0.42 + k * 0.14
            p.tubo((s * 1.30, y, 1.42), (s * 1.44, y * 0.1, 1.58), 0.005, 0.005, 2, lados=3)
    p.caja(-0.90, 0.0, 0.78, 0.60, 0.36, 0.14, 2)
    p.caja_rot(0.30, 0.0, 0.70, 1.20, 0.80, 0.04, 0.05, 5)
    p.caja(0.30, 0.0, 0.74, 1.20, 0.20, 0.03, 1)
    p.tubo((1.44, 0.0, 1.58), (1.48, 0.0, 1.50), 0.05, 0.05, 3, lados=8)
    return p.objeto("deco_hamaca")


def cuna():
    p = Pieza([MADERA_CL, MADERA, CREMA, TELA_AZUL_OSC, TELA2, ORO_VIEJO, TELA_OCRE, ROJO])
    for sx in (-0.50, 0.50):
        for sy in (-0.32, 0.32):
            p.caja(sx, sy, 0.0, 0.06, 0.06, 0.90 if sy > 0 else 0.90, 0)
            p.esfera(sx, sy, 0.93, 0.04, 0, lados=6, anillos=4)
    p.caja(0, 0, 0.22, 1.00, 0.60, 0.04, 1)
    for k in range(13):
        p.tubo((-0.46 + k * 0.077, 0.32, 0.26), (-0.46 + k * 0.077, 0.32, 0.86), 0.010, 0.010, 1, lados=5)
        p.tubo((-0.46 + k * 0.077, -0.32, 0.26), (-0.46 + k * 0.077, -0.32, 0.86), 0.010, 0.010, 1, lados=5)
    for k in range(7):
        for sx in (-0.50, 0.50):
            p.tubo((sx, -0.28 + k * 0.093, 0.26), (sx, -0.28 + k * 0.093, 0.86), 0.010, 0.010, 1, lados=5)
    for z in (0.26, 0.86):
        p.tubo((-0.50, 0.32, z), (0.50, 0.32, z), 0.014, 0.014, 0, lados=5)
        p.tubo((-0.50, -0.32, z), (0.50, -0.32, z), 0.014, 0.014, 0, lados=5)
        p.tubo((-0.50, -0.32, z), (-0.50, 0.32, z), 0.014, 0.014, 0, lados=5)
        p.tubo((0.50, -0.32, z), (0.50, 0.32, z), 0.014, 0.014, 0, lados=5)
    p.caja(0, 0, 0.26, 0.92, 0.54, 0.10, 2)
    p.caja(0, -0.06, 0.36, 0.90, 0.42, 0.03, 3)
    p.caja_rot(0.10, 0.0, 0.39, 0.60, 0.44, 0.012, 0.1, 6)
    p.caja(-0.36, 0.0, 0.36, 0.20, 0.30, 0.06, 4)
    p.tubo((-0.50, 0.0, 0.90), (-0.50, 0.0, 1.30), 0.014, 0.014, 5, lados=5)
    p.tubo((-0.50, 0.0, 1.30), (0.10, 0.0, 1.34), 0.012, 0.012, 5, lados=5)
    for k in range(4):
        x = -0.30 + k * 0.14
        p.tubo((x, 0.0, 1.34), (x, 0.0, 1.18 - 0.04 * (k % 2)), 0.003, 0.003, 5, lados=3)
        p.esfera(x, 0.0, 1.14 - 0.04 * (k % 2), 0.035, 2 + 5 * (k % 2), lados=8, anillos=5)
    p.caja(0.0, 0.335, 0.60, 0.30, 0.008, 0.10, 5)
    return p.objeto("deco_cuna")


CATALOGO.extend([
    ("droide_carga", droide_carga, "Droide de carga", "droides", "suelo", "ambos"),
    ("droide_reparador", droide_reparador, "Droide reparador", "droides", "suelo", "ambos"),
    ("mesa_alta", mesa_alta, "Mesa alta de cantina", "cantina", "suelo", "interior"),
    ("taburete_alto", taburete_alto, "Taburete alto", "cantina", "suelo", "interior"),
    ("escenario", escenario, "Escenario", "cantina", "suelo", "interior"),
    ("foco_escenario", foco_escenario, "Foco de escenario", "cantina", "suelo", "interior"),
    ("narguile", narguile, "Narguile", "cantina", "suelo", "interior"),
    ("mesa_billar", mesa_billar, "Mesa de billar", "juegos", "suelo", "interior"),
    ("arbol_grande", arbol_grande, "Árbol grande", "exterior", "suelo", "exterior"),
    ("seto", seto, "Seto florido", "exterior", "suelo", "exterior"),
    ("estanque", estanque, "Estanque", "exterior", "suelo", "exterior"),
    ("rocas", rocas, "Rocas", "exterior", "suelo", "exterior"),
    ("valla", valla, "Valla de madera", "exterior", "suelo", "exterior"),
    ("cartel_casa", cartel_casa, "Cartel de casa", "exterior", "suelo", "exterior"),
    ("hamaca", hamaca, "Hamaca", "exterior", "suelo", "exterior"),
    ("cuna", cuna, "Cuna", "dormitorio", "suelo", "interior"),
])
