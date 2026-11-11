# Tercera tanda (parte 2 de 3): almacenaje, mobiliario rustico de oficio y
# recompensas de veterano al estilo SWG (estatuas, hologramas, droides,
# dispensador y colector averiado). Se carga con exec() desde
# blender_decoracion.py y reutiliza materiales y ayudantes anteriores.

AZUL_ACERO = material("deco_azul_acero", (0.22, 0.30, 0.40), 0.5, 0.7)
VERDE_MILITAR = material("deco_verde_militar", (0.25, 0.30, 0.20), 0.7, 0.3)
LADRILLO = material("deco_ladrillo", (0.50, 0.24, 0.18), 0.95)
NUBE = material("deco_nube", (0.72, 0.76, 0.82), 1.0)
LLUVIA = material("deco_lluvia", (0.55, 0.75, 1.0), 0.2, 0.0, (0.35, 0.65, 1.0), 2.0, 0.6)


# ============================ ALMACENAJE ============================

def mecedora():
    p = Pieza([MADERA, MADERA_OSC, TELA_ROJA, CREMA])
    for s in (-1, 1):
        pts = [(s * 0.27, -0.55 + 1.10 * (k / 10), 0.05 + 0.10 * ((k / 10 - 0.5) * 2) ** 2) for k in range(11)]
        cadena(p, pts, 0.024, 0.024, 1, lados=6)
        for y in (-0.36, 0.34):
            p.tubo((s * 0.27, y, 0.08), (s * 0.24, y * 0.8, 0.44), 0.024, 0.020, 0, lados=6)
        p.tubo((s * 0.24, 0.30, 0.44), (s * 0.24, 0.30, 0.66), 0.020, 0.020, 0, lados=6)
        p.tubo((s * 0.24, 0.30, 0.66), (s * 0.24, -0.14, 0.68), 0.024, 0.024, 1, lados=6)
        p.tubo((s * 0.22, -0.30, 0.44), (s * 0.20, -0.36, 1.14), 0.026, 0.022, 0, lados=6)
        p.esfera(s * 0.20, -0.36, 1.16, 0.03, 1, lados=6, anillos=4)
    for k in range(6):
        p.caja(0, -0.26 + k * 0.10, 0.44, 0.50, 0.085, 0.03, 0)
    p.caja(0, 0.0, 0.47, 0.44, 0.44, 0.07, 2)
    for k in range(6):
        p.caja(-0.15 + k * 0.06, -0.35, 0.56, 0.035, 0.03, 0.58, 0)
    p.caja(0, -0.35, 1.10, 0.46, 0.04, 0.05, 1)
    p.caja(0, -0.35, 0.56, 0.46, 0.04, 0.04, 1)
    p.caja(0, -0.33, 0.62, 0.40, 0.05, 0.40, 3)
    return p.objeto("deco_mecedora")


def barril():
    p = Pieza([MADERA, HIERRO, MADERA_OSC, METAL_CL, FUEGO])
    p.cil(0, 0, 0.0, 0.26, 0.31, 0.22, 0, lados=18)
    p.cil(0, 0, 0.22, 0.31, 0.34, 0.24, 0, lados=18)
    p.cil(0, 0, 0.46, 0.34, 0.34, 0.16, 0, lados=18)
    p.cil(0, 0, 0.62, 0.34, 0.31, 0.24, 0, lados=18)
    p.cil(0, 0, 0.86, 0.31, 0.26, 0.22, 0, lados=18)
    for (z, r) in ((0.06, 0.28), (0.26, 0.335), (0.54, 0.345), (0.82, 0.335), (1.00, 0.28)):
        p.anillo(0, 0, z, r, 0.018, 1, seg=24, lados=5)
    for k in range(18):
        a = 2 * math.pi * k / 18
        p.caja_rot(math.cos(a) * 0.33, math.sin(a) * 0.33, 0.30, 0.006, 0.022, 0.50, a, 2)
    p.cil(0, 0, 1.08, 0.26, 0.26, 0.02, 2, lados=18)
    p.anillo(0, 0, 1.10, 0.25, 0.012, 1, seg=20, lados=4)
    p.tubo((0.0, 0.33, 0.30), (0.0, 0.44, 0.30), 0.024, 0.02, 3, lados=6)
    p.tubo((0.0, 0.44, 0.30), (0.0, 0.44, 0.22), 0.02, 0.02, 3, lados=6)
    p.caja(0, 0.43, 0.38, 0.05, 0.03, 0.06, 4)
    return p.objeto("deco_barril")


def estufa():
    p = Pieza([HIERRO, FUEGO, METAL, MADERA, CERAMICA, LADRILLO, NEGRO])
    for sx in (-0.26, 0.26):
        for sy in (-0.20, 0.20):
            p.tubo((sx, sy, 0.0), (sx * 0.9, sy * 0.9, 0.22), 0.022, 0.030, 0)
            p.cil(sx, sy, 0.0, 0.04, 0.04, 0.02, 0, lados=8)
    p.caja(0, 0, 0.22, 0.64, 0.50, 0.56, 0)
    p.caja(0, 0, 0.78, 0.70, 0.56, 0.04, 6)
    p.caja(0, 0.255, 0.30, 0.34, 0.03, 0.34, 0)
    p.caja(0, 0.272, 0.36, 0.22, 0.010, 0.20, 1)
    for k in range(4):
        p.caja(0, 0.279, 0.38 + k * 0.05, 0.22, 0.004, 0.012, 6)
    p.tubo((0.21, 0.28, 0.42), (0.21, 0.34, 0.42), 0.014, 0.014, 2, lados=6)
    p.caja(0, 0.255, 0.68, 0.30, 0.02, 0.05, 6)                                     # regulador
    p.tubo((-0.10, 0.28, 0.70), (0.10, 0.28, 0.70), 0.012, 0.012, 2)
    p.cil(0.0, -0.10, 0.82, 0.10, 0.09, 0.10, 0, lados=12)                          # collar
    p.tubo((0, -0.10, 0.90), (0, -0.10, 1.90), 0.075, 0.075, 0, lados=12)
    for z in (1.20, 1.60):
        p.cil(0, -0.10, z, 0.09, 0.09, 0.04, 2, lados=12)
    p.tubo((0, -0.10, 1.90), (0.30, -0.10, 2.05), 0.075, 0.075, 0, lados=12)
    p.tubo((0.30, -0.10, 2.05), (0.70, -0.10, 2.05), 0.075, 0.075, 0, lados=12)
    p.cil(0.62, -0.10, 2.10, 0.09, 0.09, 0.05, 2, lados=12)
    p.cil(-0.20, 0.0, 0.82, 0.10, 0.08, 0.14, 2, lados=12)                          # tetera
    p.tubo((-0.12, 0.0, 0.92), (-0.04, 0.0, 0.86), 0.012, 0.010, 2, lados=5)
    p.tubo((-0.30, 0.0, 0.94), (-0.10, 0.0, 0.94), 0.010, 0.010, 2, lados=5)
    for k in range(6):
        p.tubo((0.52, -0.16 + (k % 3) * 0.14, 0.24 + (k // 3) * 0.16), (0.52, -0.16 + (k % 3) * 0.14 + 0.02, 0.24 + (k // 3) * 0.16), 0.055, 0.055, 3, lados=8)
    p.caja(0.52, 0.0, 0.16, 0.16, 0.50, 0.03, 3)
    p.caja(0.52, 0.0, 0.16, 0.16, 0.50, 0.03, 3)
    for sy in (-0.24, 0.24):
        p.caja(0.52, sy, 0.16, 0.05, 0.03, 0.38, 3)
    p.caja(-0.44, -0.10, 0.0, 0.20, 0.50, 0.03, 5)
    return p.objeto("deco_estufa")


def telar():
    p = Pieza([MADERA, MADERA_OSC, CREMA, TELA_ROJA, TELA_OCRE, TELA_AZUL_OSC, HIERRO])
    for sx in (-0.72, 0.72):
        for sy in (-0.40, 0.40):
            p.caja(sx, sy, 0.0, 0.08, 0.08, 1.60, 1)
        p.caja(sx, 0, 0.14, 0.06, 0.90, 0.06, 0)
        p.caja(sx, 0, 1.52, 0.10, 0.90, 0.08, 0)
    p.tubo((-0.72, -0.40, 1.30), (0.72, -0.40, 1.30), 0.030, 0.030, 0)
    p.tubo((-0.72, 0.40, 0.60), (0.72, 0.40, 0.60), 0.034, 0.034, 0)
    p.tubo((-0.72, -0.40, 0.44), (0.72, -0.40, 0.44), 0.020, 0.020, 0, lados=6)
    for k in range(29):                                                              # urdimbre
        x = -0.68 + k * 0.0472
        p.tubo((x, -0.40, 0.66), (x, -0.40, 1.28), 0.004, 0.004, 2, lados=3)
        p.tubo((x, 0.40, 0.64), (x, 0.40, 0.62), 0.004, 0.004, 2, lados=3)
    for k in range(29):
        x = -0.68 + k * 0.0472
        p.tubo((x, -0.40, 0.66), (x, 0.40, 0.62), 0.003, 0.003, 2, lados=3)
    for (z, w, mi) in ((0.62, 0.05, 3), (0.68, 0.04, 4), (0.73, 0.06, 5), (0.80, 0.03, 3), (0.84, 0.06, 4), (0.90, 0.05, 3)):
        p.caja(0, -0.40, z, 1.36, 0.012, w, mi)
    p.caja(0, -0.40, 0.66, 1.36, 0.008, 0.02, 4)
    for x in (-0.55, -0.20, 0.20, 0.55):
        p.caja(x, -0.395, 0.95, 0.10, 0.006, 0.10, 3 + (int(x * 10) % 2))
    p.caja(0, -0.28, 0.30, 0.70, 0.14, 0.06, 1)                                       # peine (batan)
    for k in range(13):
        p.caja(-0.30 + k * 0.05, -0.28, 0.36, 0.006, 0.02, 0.36, 6)
    p.caja(0, 0.10, 0.44, 0.60, 0.44, 0.04, 0)                                        # banco
    for sx in (-0.26, 0.26):
        for sy in (-0.08, 0.28):
            p.caja(sx, sy, 0.0, 0.05, 0.05, 0.44, 1)
    p.caja(0, 0.52, 0.10, 0.40, 0.12, 0.05, 1)                                        # pedales
    p.caja(0, 0.56, 0.05, 0.16, 0.10, 0.03, 0)
    p.tubo((-0.15, 0.48, 0.2), (0.15, 0.44, 0.60), 0.012, 0.012, 6, lados=4)
    p.tubo((0.30, -0.08, 0.98), (0.50, -0.10, 0.99), 0.016, 0.010, 0, lados=5)      # lanzadera
    return p.objeto("deco_telar")


def taquilla():
    p = Pieza([AZUL_ACERO, METAL, METAL_CL, NEGRO, AMARILLO, ROJO])
    for sx in (-0.52, 0.52):
        for sy in (-0.20, 0.20):
            p.caja(sx, sy, 0.0, 0.06, 0.06, 0.06, 1)
    p.caja(0, 0, 0.06, 1.20, 0.46, 1.84, 0)
    for k in range(3):
        x = -0.40 + k * 0.40
        p.caja(x, 0.232, 0.10, 0.36, 0.012, 1.76, 0)
        p.caja(x, 0.240, 0.10, 0.34, 0.006, 1.74, 1)
        for j in range(7):
            p.caja(x, 0.246, 1.56 + j * 0.036, 0.20, 0.006, 0.012, 3)
        p.caja(x + 0.12, 0.250, 0.95, 0.03, 0.03, 0.14, 2)
        p.caja(x, 0.246, 1.30, 0.12, 0.006, 0.05, 4)
        p.caja(x, 0.250, 1.30, 0.08, 0.004, 0.02, 2)
        p.cil(x - 0.10, 0.246, 0.50, 0.02, 0.02, 0.01, 5, lados=8)
    p.caja(0, 0.0, 1.90, 1.24, 0.50, 0.03, 1)
    p.caja(0.40, 0.235, 0.20, 0.30, 0.006, 0.20, 5)
    return p.objeto("deco_taquilla")


def caja_fuerte():
    p = Pieza([HIERRO, METAL_CL, NEGRO, LED_AZUL, ROJO, METAL, ORO_VIEJO])
    for sx in (-0.28, 0.28):
        for sy in (-0.22, 0.22):
            p.caja(sx, sy, 0.0, 0.08, 0.08, 0.06, 1)
    p.caja(0, 0, 0.06, 0.70, 0.60, 0.86, 0)
    p.caja(0, 0.30, 0.10, 0.60, 0.05, 0.78, 5)
    p.caja(0, 0.325, 0.14, 0.52, 0.008, 0.70, 0)
    for (x, z) in ((-0.26, 0.20), (0.26, 0.20), (-0.26, 0.74), (0.26, 0.74)):
        p.cil(x, 0.33, z, 0.020, 0.020, 0.01, 1, lados=8)
    p.tubo((0.0, 0.33, 0.50), (0.0, 0.34, 0.50), 0.16, 0.16, 1, lados=24)              # dial
    p.tubo((0.0, 0.34, 0.50), (0.0, 0.352, 0.50), 0.13, 0.13, 2, lados=24)
    p.tubo((0.0, 0.352, 0.50), (0.0, 0.358, 0.50), 0.10, 0.10, 6, lados=24)
    for k in range(20):
        a = 2 * math.pi * k / 20
    p.tubo((0.0, 0.358, 0.50), (0.0, 0.372, 0.50), 0.014, 0.014, 1, lados=8)
    p.esfera(0.0, 0.376, 0.50, 0.02, 1, lados=6, anillos=4)
    p.caja(0.0, 0.335, 0.72, 0.16, 0.012, 0.10, 2)                                       # teclado
    p.caja(0.0, 0.343, 0.76, 0.12, 0.004, 0.04, 3)
    for r in range(2):
        for c in range(3):
            p.caja(-0.04 + c * 0.04, 0.343, 0.71 + r * 0.02 - 0.01, 0.024, 0.004, 0.014, 1)
    p.tubo((0.20, 0.34, 0.36), (0.20, 0.42, 0.36), 0.02, 0.02, 1, lados=6)               # palanca
    p.tubo((0.20, 0.42, 0.36), (0.20, 0.42, 0.24), 0.018, 0.018, 1, lados=6)
    for z in (0.24, 0.78):
        p.cil(-0.34, 0.30, z, 0.03, 0.03, 0.08, 0, lados=8)
    p.caja(0, -0.31, 0.10, 0.50, 0.02, 0.60, 2)
    return p.objeto("deco_caja_fuerte")


def arcon():
    p = Pieza([VERDE_MILITAR, HIERRO, AMARILLO, METAL_CL, NEGRO, CREMA])
    p.caja(0, 0, 0.0, 0.96, 0.52, 0.42, 0)
    p.caja(0, 0, 0.42, 0.98, 0.54, 0.10, 0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            p.caja(sx * 0.47, sy * 0.25, 0.0, 0.06, 0.06, 0.52, 1)
            p.cil(sx * 0.47, sy * 0.25, 0.52, 0.03, 0.03, 0.01, 3, lados=8)
    for x in (-0.30, 0.30):
        p.caja(x, 0.0, 0.0, 0.05, 0.55, 0.52, 1)
        p.caja(x, 0.0, 0.52, 0.05, 0.56, 0.02, 1)
    for x in (-0.40, 0.0, 0.40):
        p.caja(x, -0.27, 0.34, 0.05, 0.03, 0.20, 3)
    p.caja(0, 0.272, 0.28, 0.12, 0.02, 0.24, 3)
    p.caja(0, 0.284, 0.34, 0.06, 0.008, 0.08, 4)
    for s in (-1, 1):
        p.tubo((s * 0.48, -0.10, 0.26), (s * 0.56, -0.10, 0.26), 0.014, 0.014, 1, lados=6)
        p.tubo((s * 0.56, -0.10, 0.26), (s * 0.56, 0.10, 0.26), 0.014, 0.014, 1, lados=6)
        p.tubo((s * 0.56, 0.10, 0.26), (s * 0.48, 0.10, 0.26), 0.014, 0.014, 1, lados=6)
    p.caja(-0.26, 0.272, 0.32, 0.28, 0.006, 0.10, 2)
    for k in range(4):
        p.caja(-0.34 + k * 0.05, 0.276, 0.34, 0.03, 0.004, 0.06, 4)
    p.caja(0.30, 0.272, 0.14, 0.24, 0.006, 0.06, 5)
    p.caja(0, 0, 0.53, 0.70, 0.40, 0.02, 1)
    return p.objeto("deco_arcon")


def estante_industrial():
    p = Pieza([AZUL_ACERO, MADERA, NARANJA, CASCO, HIERRO, AMARILLO, VERDE_MILITAR, CREMA])
    for sx in (-0.68, 0.68):
        for sy in (-0.24, 0.24):
            p.caja(sx, sy, 0.0, 0.05, 0.05, 2.00, 0)
            for k in range(20):
                p.caja(sx, sy + (0.026 if sy > 0 else -0.026), 0.08 + k * 0.096, 0.02, 0.004, 0.02, 4)
    for z in (0.10, 0.62, 1.14, 1.66):
        p.caja(0, 0, z, 1.36, 0.50, 0.03, 1)
        p.caja(0, 0.245, z - 0.02, 1.36, 0.012, 0.04, 0)
        p.caja(0, -0.245, z - 0.02, 1.36, 0.012, 0.04, 0)
    p.caja(0, 0, 2.0, 1.40, 0.54, 0.03, 0)
    for (x, z, w, d, h, mi) in ((-0.45, 0.13, 0.36, 0.34, 0.26, 2), (0.05, 0.13, 0.30, 0.34, 0.20, 3), (0.48, 0.13, 0.28, 0.30, 0.34, 6),
                                (-0.40, 0.65, 0.40, 0.36, 0.30, 3), (0.30, 0.65, 0.44, 0.30, 0.22, 2),
                                (-0.30, 1.17, 0.50, 0.40, 0.30, 6), (0.40, 1.17, 0.30, 0.30, 0.34, 3),
                                (-0.45, 1.69, 0.30, 0.30, 0.26, 2), (0.10, 1.69, 0.26, 0.30, 0.20, 5)):
        p.caja(x, 0.0, z, w, d, h, mi)
        p.caja(x, d / 2 + 0.002, z + h * 0.5, w * 0.5, 0.004, 0.05, 7)
    p.cil(0.50, 0.0, 1.69, 0.10, 0.10, 0.28, 4, lados=10)
    for k in range(3):
        p.tubo((0.30 + k * 0.06, 0.0, 0.65 + 0.22), (0.30 + k * 0.06, 0.0, 0.65 + 0.42), 0.012, 0.012, 4, lados=4)
    p.caja(0.05, 0.0, 1.17, 0.14, 0.14, 0.18, 5)
    return p.objeto("deco_estante_industrial")


def archivador():
    p = Pieza([AZUL_ACERO, METAL_CL, NEGRO, CREMA, ROJO, PANTALLA, HIERRO])
    p.caja(0, 0, 0.0, 0.46, 0.62, 1.32, 0)
    for k in range(4):
        z = 0.06 + k * 0.31
        p.caja(0, 0.312, z, 0.42, 0.012, 0.28, 0)
        p.caja(0, 0.322, z + 0.12, 0.16, 0.024, 0.030, 1)
        p.caja(0, 0.322, z + 0.19, 0.20, 0.006, 0.060, 3)
        p.caja(0, 0.326, z + 0.20, 0.16, 0.003, 0.014, 2)
        p.caja(-0.15, 0.322, z + 0.20, 0.03, 0.006, 0.03, 4 if k == 0 else 1)
    p.caja(0.17, 0.322, 1.20, 0.05, 0.010, 0.05, 1)
    p.caja(0, 0, 1.32, 0.50, 0.66, 0.03, 1)
    p.caja(0, 0.0, 1.35, 0.30, 0.22, 0.03, 3)                                          # papeles arriba
    p.caja_rot(0.02, 0.04, 1.38, 0.28, 0.20, 0.03, 0.2, 3)
    p.cil(-0.14, 0.18, 1.35, 0.04, 0.04, 0.09, 2, lados=10)
    p.caja(0.12, -0.10, 1.35, 0.14, 0.10, 0.12, 5)
    p.caja(0.12, -0.05, 1.42, 0.10, 0.004, 0.06, 5)
    for sx in (-0.19, 0.19):
        for sy in (-0.26, 0.26):
            p.cil(sx, sy, 0.0, 0.025, 0.025, 0.02, 6, lados=6)
    return p.objeto("deco_archivador")


# ===================== RECOMPENSAS DE VETERANO =====================

def estatua_heroe():
    p = Pieza([PIEDRA, METAL_CL, ORO_VIEJO, GRIS_PIEDRA, LUZ_CIAN, TELA_ROJA])
    p.caja(0, 0, 0.0, 1.30, 1.30, 0.14, 3)
    p.caja(0, 0, 0.14, 1.06, 1.06, 0.14, 0)
    p.caja(0, 0, 0.28, 0.80, 0.80, 0.50, 3)
    p.caja(0, 0.405, 0.42, 0.44, 0.010, 0.20, 2)
    for k in range(5):
        p.caja(0, 0.412, 0.50 - k * 0.03 + 0.02, 0.30 - (k % 2) * 0.06, 0.004, 0.012, 3)
    for s in (-1, 1):                                                                # botas y piernas
        p.caja(s * 0.14, 0.05, 0.78, 0.18, 0.34, 0.14, 1)
        p.tubo((s * 0.14, 0, 0.92), (s * 0.15, 0, 1.40), 0.10, 0.085, 1, lados=8)
        p.esfera(s * 0.15, 0, 1.42, 0.09, 1, lados=8, anillos=5)
        p.tubo((s * 0.15, 0, 1.44), (s * 0.15, 0, 1.78), 0.09, 0.10, 1, lados=8)
    p.caja(0, 0, 1.78, 0.42, 0.26, 0.16, 1)
    p.hexa([(-0.21, -0.12, 1.94), (0.21, -0.12, 1.94), (0.21, 0.12, 1.94), (-0.21, 0.12, 1.94),
            (-0.34, -0.14, 2.42), (0.34, -0.14, 2.42), (0.34, 0.14, 2.42), (-0.34, 0.14, 2.42)], 1)
    p.caja(0, 0.14, 2.10, 0.20, 0.012, 0.20, 2)
    rombo_xz(p, 0, 2.20, 0.06, 0.148, 0.008, 4, rz=0.08)
    for s in (-1, 1):
        p.esfera(s * 0.38, 0, 2.38, 0.14, 1, lados=10, anillos=6)
    p.tubo((0.38, 0, 2.36), (0.56, 0.10, 2.02), 0.07, 0.06, 1, lados=8)                 # brazo con lanza
    p.tubo((0.56, 0.10, 2.02), (0.60, 0.26, 2.04), 0.06, 0.055, 1, lados=8)
    p.esfera(0.60, 0.28, 2.04, 0.06, 1, lados=8, anillos=5)
    p.tubo((0.60, 0.28, 0.80), (0.60, 0.28, 3.30), 0.020, 0.018, 2, lados=6)
    p.lamina((0.60, 0.28, 3.28), (0, 0, 1), 0.08, 0.22, 0.02, 2, punta=0.05)
    p.tubo((-0.38, 0, 2.36), (-0.52, 0.06, 2.00), 0.07, 0.06, 1, lados=8)               # brazo con escudo
    p.tubo((-0.52, 0.06, 2.00), (-0.48, 0.24, 1.96), 0.06, 0.055, 1, lados=8)
    p.tubo((-0.48, 0.30, 1.98), (-0.48, 0.34, 1.98), 0.34, 0.34, 3, lados=6)
    p.tubo((-0.48, 0.34, 1.98), (-0.48, 0.36, 1.98), 0.28, 0.28, 1, lados=6)
    p.esfera(-0.48, 0.37, 1.98, 0.07, 2, lados=8, anillos=5, achat=0.6)
    p.tubo((0, 0, 2.42), (0, 0, 2.50), 0.09, 0.08, 1, lados=8)
    p.esfera(0, 0.0, 2.68, 0.19, 1, lados=12, anillos=7, achat=1.10)
    p.caja(0, 0.14, 2.66, 0.26, 0.05, 0.05, 4)
    p.lamina((0, -0.02, 2.86), (0, -0.4, 1.0), 0.06, 0.22, 0.03, 5, punta=0.3)
    p.hexa([(-0.30, -0.13, 2.40), (0.30, -0.13, 2.40), (0.24, -0.20, 1.10), (-0.24, -0.20, 1.10),
            (-0.30, -0.16, 2.40), (0.30, -0.16, 2.40), (0.24, -0.23, 1.10), (-0.24, -0.23, 1.10)], 5)
    return p.objeto("deco_estatua_heroe")


def estatuilla_casco():
    p = Pieza([PIEDRA, METAL_CL, NEGRO, ORO_VIEJO, LUZ_CIAN, GRIS_PIEDRA])
    p.caja(0, 0, 0.0, 0.42, 0.42, 0.08, 5)
    p.caja(0, 0, 0.08, 0.32, 0.32, 0.40, 0)
    p.caja(0, 0, 0.48, 0.40, 0.40, 0.05, 5)
    p.caja(0, 0.162, 0.20, 0.20, 0.008, 0.10, 3)
    p.caja(0, 0.168, 0.24, 0.14, 0.004, 0.014, 2)
    p.esfera(0, 0, 0.78, 0.24, 1, lados=16, anillos=9, achat=1.05)
    p.caja(0, 0.16, 0.66, 0.34, 0.10, 0.09, 2)
    p.caja(0, 0.19, 0.685, 0.28, 0.02, 0.03, 4)
    p.caja(0, 0.0, 0.53, 0.26, 0.24, 0.10, 1)
    p.lamina((0, 0.0, 0.98), (0, -0.2, 1.0), 0.07, 0.20, 0.03, 3, punta=0.2)
    for s in (-1, 1):
        p.cil(s * 0.245, 0.0, 0.72, 0.04, 0.04, 0.10, 3, lados=8)
        p.caja(s * 0.20, 0.10, 0.60, 0.05, 0.12, 0.12, 1)
    p.anillo(0, 0, 0.66, 0.245, 0.008, 3, seg=24, lados=4)
    return p.objeto("deco_estatuilla_casco")


def fuente_pared():
    p = Pieza([PIEDRA, AGUA, ORO_VIEJO, GRIS_PIEDRA, VERDE, CERAMICA_AZUL, MUSGO])
    p.caja(0, 0.06, 0.60, 1.30, 0.12, 1.70, 3)
    p.caja(0, 0.125, 0.70, 1.10, 0.02, 1.50, 5)
    for i in range(5):
        for j in range(7):
            p.caja(-0.44 + i * 0.22, 0.14, 0.76 + j * 0.20, 0.19, 0.008, 0.17, 5 if (i + j) % 2 else 3)
    p.caja(0, 0.10, 2.30, 1.40, 0.16, 0.10, 0)
    for k in range(9):
        p.esfera(-0.60 + k * 0.15, 0.20, 2.42, 0.03, 2, lados=6, anillos=4)
    rombo_xz(p, 0, 1.90, 0.24, 0.14, 0.05, 0, rz=0.30)                                   # mascaron
    p.esfera(0, 0.20, 1.92, 0.19, 0, lados=12, anillos=7, achat=1.05)
    for s in (-1, 1):
        p.esfera(s * 0.08, 0.36, 1.98, 0.035, 3, lados=6, anillos=4)
        p.lamina((s * 0.14, 0.28, 1.86), (s * 0.5, 0.2, 0.5), 0.04, 0.10, 0.02, 0, punta=0.3)
    p.caja(0, 0.36, 1.82, 0.14, 0.05, 0.05, 2)
    p.tubo((0, 0.36, 1.80), (0, 0.44, 1.78), 0.03, 0.03, 2, lados=6)
    cadena(p, [(0, 0.44, 1.78), (0, 0.52, 1.72), (0, 0.60, 1.50), (0, 0.62, 1.20)], 0.024, 0.02, 1, lados=6)
    p.tubo((0, 0.62, 1.20), (0, 0.62, 0.86), 0.012, 0.012, 1, lados=4)
    p.esfera(0, 0.42, 1.05, 0.34, 0, lados=14, anillos=8, achat=0.45)
    p.esfera(0, 0.42, 1.05, 0.30, 1, lados=12, anillos=7, achat=0.30)
    p.cil(0, 0.47, 0.62, 0.38, 0.46, 0.22, 3, lados=16)
    p.cil(0, 0.47, 0.84, 0.46, 0.46, 0.05, 0, lados=16)
    p.cil(0, 0.47, 0.885, 0.42, 0.42, 0.012, 1, lados=16)
    p.anillo(0, 0.47, 0.90, 0.44, 0.016, 2, seg=24, lados=5)
    for (x, y) in ((-0.42, 0.43), (0.40, 0.49), (0.20, 0.75)):
        p.esfera(x, y, 0.92, 0.07, 6, lados=8, anillos=5, achat=0.6)
    p.lamina((-0.30, 0.55, 0.90), (0, 0, 1), 0.10, 0.34, 0.012, 4, punta=0.2)
    p.lamina((-0.24, 0.55, 0.90), (0.3, 0, 1), 0.10, 0.28, 0.012, 4, punta=0.2)
    p.lamina((0.32, 0.55, 0.90), (0, 0.1, 1), 0.10, 0.30, 0.012, 4, punta=0.2)
    return p.objeto("deco_fuente_pared")


def dispensador_cantina():
    p = Pieza([MADERA_OSC, METAL_CL, LUZ, AGUA, ORO_VIEJO, NEGRO, CERAMICA, FUEGO])
    p.caja(0, 0, 0.0, 0.90, 0.56, 0.86, 0)
    for x in (-0.30, 0.0, 0.30):
        p.caja(x, 0.282, 0.10, 0.26, 0.012, 0.66, 0)
        p.caja(x, 0.290, 0.16, 0.20, 0.006, 0.54, 5)
        p.caja(x, 0.296, 0.60, 0.05, 0.010, 0.10, 4)
    p.caja(0, 0, 0.86, 0.96, 0.62, 0.04, 1)
    p.caja(0, 0.22, 0.90, 0.60, 0.16, 0.014, 1)                                          # rejilla
    for k in range(9):
        p.caja(-0.28 + k * 0.07, 0.22, 0.914, 0.012, 0.15, 0.004, 5)
    p.cil(0, -0.10, 0.90, 0.20, 0.20, 0.10, 1, lados=14)
    p.tubo((0, -0.10, 1.00), (0, -0.10, 1.52), 0.10, 0.10, 1, lados=12)
    for z in (1.10, 1.44):
        p.cil(0, -0.10, z, 0.11, 0.11, 0.03, 4, lados=12)
    p.cil(0, -0.10, 1.52, 0.11, 0.14, 0.06, 4, lados=12)
    for k, x in enumerate((-0.24, -0.08, 0.08, 0.24)):                                   # grifos
        p.tubo((x * 0.4, -0.10, 1.34), (x, 0.12, 1.34), 0.024, 0.020, 1, lados=6)
        p.tubo((x, 0.12, 1.34), (x, 0.18, 1.28), 0.020, 0.018, 1, lados=6)
        p.tubo((x, 0.14, 1.36), (x, 0.14, 1.48), 0.014, 0.014, 4, lados=5)
        p.esfera(x, 0.14, 1.50, 0.036, 2 + 5 * (k % 2), lados=8, anillos=5)
    p.caja(0, 0.06, 1.60, 0.60, 0.12, 0.16, 5)                                            # letrero
    p.caja(0, 0.125, 1.63, 0.50, 0.010, 0.10, 2)
    for k in range(6):
        p.caja(-0.22 + k * 0.088, 0.132, 1.66, 0.04, 0.004, 0.04, 4)
    for k in range(3):                                                                    # vasos
        p.cil(-0.26 + k * 0.05, 0.22, 0.914, 0.026, 0.034, 0.09, 6 if False else 3, lados=8)
    p.cil(0.30, 0.20, 0.914, 0.05, 0.05, 0.04, 6, lados=10)
    for k in range(3):
        p.tubo((0.34, -0.10, 0.86), (0.60, -0.20, 0.30 - k * 0.05 + 0.10), 0.012, 0.012, 2, lados=4)
    p.cil(0.62, -0.20, 0.0, 0.16, 0.14, 0.34, 1, lados=12)                                # barril
    p.anillo(0.62, -0.20, 0.10, 0.15, 0.010, 5, seg=16, lados=4)
    p.anillo(0.62, -0.20, 0.26, 0.15, 0.010, 5, seg=16, lados=4)
    return p.objeto("deco_dispensador_cantina")


def colector_averiado():
    p = Pieza([CASCO, METAL, OXIDO, NEGRO, LUZ_CIAN, METAL_CL, NUBE, LLUVIA, AMARILLO, FUEGO])
    p.cil(0, 0, 0.0, 0.42, 0.36, 0.14, 1, lados=14)
    p.cil(0, 0, 0.14, 0.30, 0.26, 0.10, 3, lados=14)
    p.cil(0, 0, 0.24, 0.22, 0.20, 2.40, 0, lados=16)
    for z in (0.60, 1.20, 1.80, 2.30):
        p.cil(0, 0, z, 0.25, 0.25, 0.05, 1, lados=16)
    for k in range(10):
        a = 2 * math.pi * k / 10
        for j in range(4):
            p.caja_rot(math.cos(a) * 0.34, math.sin(a) * 0.34, 0.46 + j * 0.56, 0.24, 0.018, 0.34, a + 0.1 * (k % 3), 5)
    for (x, z, w, h) in ((0.18, 0.9, 0.10, 0.30), (-0.20, 1.6, 0.12, 0.24), (0.10, 2.0, 0.10, 0.20)):
        p.caja_rot(x, 0.16, z, w, 0.02, h, 0.3, 2)
    p.cil(0, 0, 2.64, 0.24, 0.30, 0.10, 1, lados=16)
    for k in range(9):
        a = 2 * math.pi * k / 9
        p.lamina((math.cos(a) * 0.06, math.sin(a) * 0.06, 2.78), (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.35 + 0.1 * (k % 3)), 0.09, 0.44, 0.012, 5, punta=0.3)
    p.caja(0.30, 0.12, 0.30, 0.20, 0.16, 0.34, 1)
    p.caja(0.30, 0.205, 0.44, 0.13, 0.006, 0.08, 3)
    p.tubo((0.30, 0.12, 0.60), (0.40, 0.30, 0.90), 0.010, 0.010, 9, lados=4)            # cable suelto y chispas
    for (x, y, z) in ((0.42, 0.32, 0.92), (0.38, 0.28, 0.98), (0.45, 0.30, 0.88)):
        p.esfera(x, y, z, 0.014, 9, lados=5, anillos=3)
    p.esfera(0.0, 0.0, 3.55, 0.36, 6, lados=12, anillos=7, achat=0.55)                   # nube local
    for (x, y, z, r) in ((0.30, 0.10, 3.50, 0.28), (-0.30, -0.05, 3.55, 0.26), (0.05, 0.28, 3.60, 0.24), (-0.12, -0.28, 3.50, 0.22)):
        p.esfera(x, y, z, r, 6, lados=10, anillos=6, achat=0.6)
    for k in range(34):                                                                   # lluvia
        a = k * 2.399963
        r = 0.20 + (k * 0.041) % 0.62
        x, y = math.cos(a) * r, math.sin(a) * r
        top = 3.28 - (k % 4) * 0.05
        p.tubo((x, y, top), (x, y, top - 0.34 - 0.08 * (k % 3)), 0.006, 0.004, 7, lados=3)
    p.cil(0, 0, 0.0, 0.85, 0.85, 0.012, 7, lados=18)                                      # charco
    for k in range(6):
        p.anillo(0.4 * math.cos(k * 1.5), 0.4 * math.sin(k * 1.5), 0.014, 0.05 + 0.02 * (k % 3), 0.004, 4, seg=12, lados=3)
    return p.objeto("deco_colector_averiado")


def holo_criatura():
    p = Pieza([METAL, LUZ_CIAN, HOLO, CASCO, HOLO_AMBAR])
    p.cil(0, 0, 0.0, 0.62, 0.58, 0.07, 0)
    p.cil(0, 0, 0.07, 0.50, 0.48, 0.012, 1)
    p.cil(0, 0, 0.082, 0.24, 0.24, 0.02, 3)
    p.anillo(0, 0, 0.10, 0.44, 0.008, 1, seg=32, lados=4)
    for k in range(10):
        a = 2 * math.pi * k / 10
        p.caja(math.cos(a) * 0.55, math.sin(a) * 0.55, 0.0, 0.06, 0.04, 0.09, 3)
    z0 = 0.28
    secciones(p, [(-0.62, 0.20, z0 + 0.40, z0 + 0.98), (-0.20, 0.30, z0 + 0.34, z0 + 1.06),
                  (0.26, 0.28, z0 + 0.34, z0 + 1.02), (0.56, 0.20, z0 + 0.42, z0 + 0.94)], 2)
    for (x, y) in ((-0.20, -0.42), (0.20, -0.42), (-0.20, 0.34), (0.20, 0.34)):
        p.tubo((x, y, z0 + 0.45), (x * 1.05, y + 0.02, z0 + 0.04), 0.10, 0.075, 2, lados=8)
        p.caja(x * 1.05, y + 0.06, z0, 0.14, 0.24, 0.05, 2)
    cadena(p, [(0, 0.50, z0 + 0.90), (0, 0.66, z0 + 1.10), (0, 0.80, z0 + 1.16)], 0.15, 0.12, 2, lados=8)
    p.esfera(0, 0.90, z0 + 1.12, 0.16, 2, lados=10, anillos=6, achat=0.95)
    p.caja(0, 1.04, z0 + 1.04, 0.14, 0.14, 0.10, 2)
    for s in (-1, 1):
        p.lamina((s * 0.10, 0.88, z0 + 1.24), (s * 0.4, -0.1, 1.0), 0.07, 0.16, 0.02, 2, punta=0.2)
        p.esfera(s * 0.09, 1.02, z0 + 1.16, 0.022, 4, lados=6, anillos=4)
    cadena(p, [(0, -0.60, z0 + 0.86), (0, -0.82, z0 + 0.70), (0, -0.96, z0 + 0.40)], 0.09, 0.05, 2, lados=8)
    for k in range(18):                                                                   # mechones de pelo
        y = -0.55 + k * 0.10
        p.lamina((0.0, y, z0 + 1.02 - 0.04 * abs(k - 9) / 9), (0, 0.1, 1.0), 0.06, 0.10, 0.012, 2, punta=0.1)
    for k in range(5):
        p.anillo(0, 0, 0.30 + k * 0.28, 0.66, 0.003, 1, seg=32, lados=3)
    p.caja(0.66, 0.0, 0.70, 0.12, 0.012, 0.18, 4)
    return p.objeto("deco_holo_criatura")


def holo_comandante():
    p = Pieza([METAL, LUZ_CIAN, HOLO, CASCO, HOLO_AMBAR, HOLO_ROJO])
    p.cil(0, 0, 0.0, 0.44, 0.40, 0.07, 0)
    p.cil(0, 0, 0.07, 0.34, 0.32, 0.012, 1)
    p.cil(0, 0, 0.082, 0.16, 0.16, 0.02, 3)
    p.anillo(0, 0, 0.10, 0.36, 0.008, 1, seg=28, lados=4)
    z = 0.40
    p.hexa([(-0.22, -0.10, z), (0.22, -0.10, z), (0.18, 0.10, z), (-0.18, 0.10, z),
            (-0.34, -0.12, z + 0.44), (0.34, -0.12, z + 0.44), (0.30, 0.12, z + 0.44), (-0.30, 0.12, z + 0.44)], 2)
    p.hexa([(-0.06, 0.11, z + 0.02), (0.06, 0.11, z + 0.02), (0.06, 0.11, z + 0.42), (-0.06, 0.11, z + 0.42),
            (-0.06, 0.13, z + 0.02), (0.06, 0.13, z + 0.02), (0.06, 0.13, z + 0.42), (-0.06, 0.13, z + 0.42)], 4)
    for k in range(3):
        p.caja(-0.20, 0.13, z + 0.26 + k * 0.05, 0.10, 0.02, 0.02, 5 if k == 0 else 4)
    for s in (-1, 1):
        p.esfera(s * 0.34, 0, z + 0.42, 0.07, 2, lados=8, anillos=5)
        p.caja(s * 0.34, 0.02, z + 0.40, 0.09, 0.10, 0.03, 4)
    p.tubo((0, 0, z + 0.44), (0, 0, z + 0.54), 0.08, 0.07, 2, lados=8)
    p.esfera(0, 0.01, z + 0.68, 0.14, 2, lados=12, anillos=7, achat=1.10)
    p.hexa([(-0.15, -0.14, z + 0.72), (0.15, -0.14, z + 0.72), (0.18, 0.18, z + 0.72), (-0.18, 0.18, z + 0.72),
            (-0.13, -0.12, z + 0.80), (0.13, -0.12, z + 0.80), (0.16, 0.16, z + 0.80), (-0.16, 0.16, z + 0.80)], 2)   # gorra
    p.hexa([(-0.16, 0.16, z + 0.72), (0.16, 0.16, z + 0.72), (0.16, 0.28, z + 0.70), (-0.16, 0.28, z + 0.70),
            (-0.16, 0.16, z + 0.74), (0.16, 0.16, z + 0.74), (0.16, 0.28, z + 0.72), (-0.16, 0.28, z + 0.72)], 2)
    p.cil(0, 0.02, z + 0.80, 0.14, 0.13, 0.05, 2, lados=14)
    p.caja(0, 0.19, z + 0.79, 0.05, 0.01, 0.05, 4)
    p.caja(0.0, 0.10, z + 0.63, 0.05, 0.03, 0.02, 2)
    for k in range(7):
        p.anillo(0, 0, 0.16 + k * 0.17, 0.30, 0.003, 1, seg=28, lados=3)
    p.caja(0.44, 0.0, 0.80, 0.10, 0.012, 0.20, 4)
    p.caja(0.44, 0.0, 1.06, 0.08, 0.012, 0.03, 2)
    return p.objeto("deco_holo_comandante")


def droide_medico():
    p = Pieza([BLANCO, METAL, LUZ_CIAN, ROJO, NEGRO, METAL_CL, VERDE_MILITAR, PANTALLA])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        p.tubo((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.90), (math.cos(a) * 0.36, math.sin(a) * 0.36, 0.0), 0.030, 0.024, 1)
        p.caja(math.cos(a) * 0.36, math.sin(a) * 0.36, 0.0, 0.14, 0.14, 0.03, 4)
    p.esfera(0, 0, 1.12, 0.34, 0, lados=16, anillos=9, achat=1.10)
    p.anillo(0, 0, 1.12, 0.345, 0.014, 1, seg=28, lados=5)
    p.cil(0, 0, 0.72, 0.16, 0.10, 0.16, 5, lados=12)
    p.tubo((0, 0.28, 1.20), (0, 0.42, 1.20), 0.12, 0.10, 4, lados=14)                    # ojo
    p.tubo((0, 0.41, 1.20), (0, 0.44, 1.20), 0.08, 0.08, 2, lados=14)
    p.tubo((0, 0.44, 1.20), (0, 0.445, 1.20), 0.03, 0.03, 3, lados=10)
    p.caja(0, 0.335, 0.96, 0.22, 0.010, 0.10, 7)
    p.caja(0, 0.343, 0.99, 0.16, 0.004, 0.04, 2)
    p.caja(0, 0.335, 1.42, 0.12, 0.012, 0.03, 3)
    p.caja(0.0, 0.342, 1.04, 0.10, 0.008, 0.028, 3)
    p.caja(0.0, 0.342, 1.04, 0.028, 0.008, 0.10, 3)
    for k, (s, tipo) in enumerate(((-1, "jeringa"), (1, "escaner"))):                    # cuatro brazos
        for (dz, dy) in ((0.10, 0.0), (-0.14, 0.05)):
            x0 = s * 0.32
            p.esfera(x0, dy, 1.16 + dz, 0.06, 1, lados=8, anillos=5)
            p.tubo((x0, dy, 1.16 + dz), (s * 0.52, dy + 0.14, 1.06 + dz), 0.035, 0.028, 5, lados=8)
            p.esfera(s * 0.52, dy + 0.14, 1.06 + dz, 0.035, 1, lados=8, anillos=5)
            p.tubo((s * 0.52, dy + 0.14, 1.06 + dz), (s * 0.54, dy + 0.34, 1.00 + dz), 0.028, 0.022, 5, lados=8)
        if tipo == "jeringa":
            p.tubo((-0.54, 0.34, 1.10), (-0.54, 0.54, 1.10), 0.030, 0.030, 2, lados=8)
            p.tubo((-0.54, 0.54, 1.10), (-0.54, 0.62, 1.10), 0.006, 0.004, 1, lados=4)
            p.caja(-0.54, 0.30, 1.10, 0.07, 0.03, 0.01, 1)
            p.tubo((-0.54, 0.42, 0.86), (-0.54, 0.58, 0.86), 0.020, 0.030, 3, lados=6)
            p.tubo((-0.54, 0.58, 0.86), (-0.54, 0.62, 0.86), 0.035, 0.035, 1, lados=8)
        else:
            p.caja(0.54, 0.44, 1.06, 0.14, 0.04, 0.10, 1)
            p.caja(0.54, 0.462, 1.08, 0.10, 0.006, 0.06, 7)
            p.tubo((0.54, 0.34, 0.90), (0.54, 0.52, 0.86), 0.018, 0.018, 1, lados=6)
            p.caja(0.54, 0.56, 0.80, 0.12, 0.05, 0.10, 6)
            p.caja(0.54, 0.586, 0.83, 0.03, 0.006, 0.05, 3)
    p.caja(0, 0, 0.0, 0.10, 0.10, 0.03, 4)
    return p.objeto("deco_droide_medico")


CATALOGO.extend([
    ("mecedora", mecedora, "Mecedora", "rustico", "suelo", "ambos"),
    ("barril", barril, "Barril", "almacenaje", "suelo", "ambos"),
    ("estufa", estufa, "Estufa de leña", "rustico", "suelo", "interior"),
    ("telar", telar, "Telar", "rustico", "suelo", "interior"),
    ("taquilla", taquilla, "Taquillas", "almacenaje", "suelo", "interior"),
    ("caja_fuerte", caja_fuerte, "Caja fuerte", "almacenaje", "suelo", "interior"),
    ("arcon", arcon, "Arcón militar", "almacenaje", "suelo", "ambos"),
    ("estante_industrial", estante_industrial, "Estantería industrial", "almacenaje", "suelo", "interior"),
    ("archivador", archivador, "Archivador", "almacenaje", "suelo", "interior"),
    ("estatua_heroe", estatua_heroe, "Estatua de héroe", "veterano", "suelo", "ambos"),
    ("estatuilla_casco", estatuilla_casco, "Estatuilla de casco", "veterano", "suelo", "interior"),
    ("fuente_pared", fuente_pared, "Fuente de pared", "veterano", "pared", "interior"),
    ("dispensador_cantina", dispensador_cantina, "Dispensador de cantina", "veterano", "suelo", "interior"),
    ("colector_averiado", colector_averiado, "Colector averiado", "veterano", "suelo", "interior"),
    ("holo_criatura", holo_criatura, "Holograma de criatura", "hologramas", "suelo", "interior"),
    ("holo_comandante", holo_comandante, "Holograma de comandante", "hologramas", "suelo", "interior"),
    ("droide_medico", droide_medico, "Droide médico", "droides", "suelo", "ambos"),
])
