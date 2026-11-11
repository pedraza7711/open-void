# Segunda tanda del catalogo de decoracion: 30 piezas.
#
# No se ejecuta sola: la carga blender_decoracion.py con exec() en su mismo
# espacio de nombres, asi que usa Pieza, material() y los materiales que
# ese archivo ya define, y al final AÑADE sus entradas a CATALOGO.

AGUA = material("deco_agua", (0.20, 0.55, 0.85), 0.2, 0.0, (0.10, 0.45, 0.90), 1.6, 0.55)
FUEGO = material("deco_fuego", (1.0, 0.5, 0.1), 0.5, 0.0, (1.0, 0.45, 0.08), 3.2)
CERAMICA = material("deco_ceramica", (0.92, 0.93, 0.94), 0.25, 0.05)
PIEDRA = material("deco_piedra", (0.36, 0.36, 0.38), 0.95)
VIDRIO = material("deco_vidrio", (0.55, 0.75, 0.85), 0.1, 0.2, (0.2, 0.4, 0.5), 0.5, 0.30)
# Sin reflejos en el motor, un metal puro sale negro: se finge con un tono
# claro y algo de luz propia.
ESPEJO = material("deco_espejo", (0.70, 0.80, 0.90), 0.08, 0.0, (0.35, 0.45, 0.55), 0.6)
NEGRO = material("deco_negro", (0.03, 0.03, 0.04), 0.6, 0.3)
ARENA = material("deco_arena", (0.72, 0.62, 0.42), 1.0)


# ============================== BAÑO ==============================

def banera():
    p = Pieza([CERAMICA, AGUA, METAL_CL, METAL])
    L, W, H, t = 1.7, 0.8, 0.55, 0.09
    for sx in (-0.75, 0.75):
        for sy in (-0.30, 0.30):
            p.cil(sx, sy, 0.0, 0.04, 0.05, 0.10, 2)
    p.caja(0, 0, 0.10, L, W, 0.06, 0)
    p.caja(0, W / 2 - t / 2, 0.10, L, t, H - 0.10, 0)
    p.caja(0, -(W / 2 - t / 2), 0.10, L, t, H - 0.10, 0)
    for sx in (-1, 1):
        p.caja(sx * (L / 2 - t / 2), 0, 0.10, t, W - 2 * t, H - 0.10, 0)
    p.caja(0, 0, 0.16, L - 2 * t, W - 2 * t, 0.26, 1)
    p.tubo((-0.78, 0, H), (-0.78, 0, H + 0.24), 0.02, 0.02, 2)
    p.tubo((-0.78, 0, H + 0.24), (-0.58, 0, H + 0.24), 0.018, 0.018, 2)
    p.caja(-0.66, 0.0, H, 0.05, 0.05, 0.04, 2)
    return p.objeto("deco_banera")


def ducha():
    p = Pieza([CERAMICA, METAL_CL, VIDRIO, METAL, AGUA])
    p.caja(0, 0, 0.0, 1.0, 1.0, 0.06, 0)
    p.cil(0, 0.1, 0.06, 0.06, 0.06, 0.006, 3)
    p.caja(0, -0.47, 0.06, 1.0, 0.06, 2.14, 0)
    p.caja(-0.49, 0.0, 0.06, 0.03, 0.92, 1.95, 2)
    p.caja(0.20, 0.49, 0.06, 0.55, 0.03, 1.95, 2)
    for (x, y) in ((-0.49, 0.49), (-0.49, -0.42), (0.47, 0.49)):
        p.tubo((x, y, 0.06), (x, y, 2.02), 0.018, 0.018, 1)
    p.tubo((-0.49, 0.49, 2.02), (-0.49, -0.42, 2.02), 0.015, 0.015, 1)
    p.tubo((0, -0.42, 1.25), (0, -0.42, 2.05), 0.016, 0.016, 1)
    p.tubo((0, -0.42, 2.05), (0, -0.10, 2.05), 0.016, 0.016, 1)
    p.cil(0, -0.10, 2.03, 0.05, 0.16, 0.04, 1)
    p.caja(0.30, -0.43, 1.10, 0.10, 0.05, 0.10, 1)
    p.caja(0.30, -0.43, 1.30, 0.10, 0.05, 0.10, 1)
    return p.objeto("deco_ducha")


def inodoro():
    p = Pieza([CERAMICA, METAL_CL, NEGRO])
    p.cil(0, 0.08, 0.0, 0.10, 0.16, 0.30, 0)
    p.esfera(0, 0.14, 0.36, 0.20, 0, achat=0.55)
    p.cil(0, 0.10, 0.42, 0.20, 0.20, 0.03, 0)
    p.cil(0, 0.12, 0.45, 0.13, 0.13, 0.006, 2)
    p.caja(0, -0.20, 0.26, 0.42, 0.18, 0.42, 0)
    p.caja(0, -0.20, 0.68, 0.44, 0.20, 0.03, 0)
    p.cil(0.0, -0.20, 0.71, 0.03, 0.03, 0.015, 1)
    p.caja(0, -0.05, 0.45, 0.36, 0.10, 0.02, 0)
    return p.objeto("deco_inodoro")


def lavabo():
    p = Pieza([CERAMICA, METAL_CL, NEGRO])
    p.cil(0, 0, 0.0, 0.09, 0.11, 0.72, 0)
    p.caja(0, 0, 0.72, 0.56, 0.44, 0.14, 0)
    p.caja(0, 0.0, 0.858, 0.44, 0.32, 0.006, 2)
    p.caja(0, -0.21, 0.72, 0.56, 0.04, 0.34, 0)
    p.tubo((0, -0.14, 0.86), (0, -0.14, 1.00), 0.018, 0.018, 1)
    p.tubo((0, -0.14, 1.00), (0, -0.04, 1.00), 0.016, 0.016, 1)
    p.caja(-0.10, -0.14, 0.86, 0.04, 0.04, 0.06, 1)
    p.caja(0.10, -0.14, 0.86, 0.04, 0.04, 0.06, 1)
    return p.objeto("deco_lavabo")


def espejo():
    p = Pieza([METAL, ESPEJO, METAL_CL, DORADO])
    p.caja(0, 0, 0.20, 0.72, 0.05, 1.68, 0)
    p.caja(0, 0.028, 0.26, 0.62, 0.008, 1.56, 1)
    p.caja(0, 0.03, 1.86, 0.74, 0.03, 0.03, 3)
    p.caja(0, 0.03, 0.19, 0.74, 0.03, 0.03, 3)
    for sx in (-1, 1):
        p.tubo((sx * 0.30, -0.02, 0.45), (sx * 0.34, -0.55, 0.0), 0.015, 0.015, 2)
        p.tubo((sx * 0.30, -0.02, 0.45), (sx * 0.30, 0.02, 0.20), 0.02, 0.02, 2)
    return p.objeto("deco_espejo")


# =========================== DORMITORIO ===========================

def comoda():
    p = Pieza([MADERA, MADERA_CL, METAL, DORADO])
    for sx in (-0.55, 0.55):
        for sy in (-0.20, 0.20):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.14), 0.025, 0.035, 2)
    p.caja(0, 0, 0.14, 1.20, 0.50, 0.62, 0)
    p.caja(0, 0, 0.76, 1.28, 0.55, 0.04, 1)
    for fila in (0, 1):
        for col in (-0.40, 0.0, 0.40):
            p.caja(col, 0.255, 0.18 + fila * 0.29, 0.38, 0.012, 0.25, 1)
            p.caja(col, 0.27, 0.29 + fila * 0.29, 0.12, 0.016, 0.02, 3)
    return p.objeto("deco_comoda")


def baul():
    p = Pieza([MADERA, METAL, DORADO])
    p.caja(0, 0, 0.0, 0.90, 0.50, 0.32, 0)
    p.caja(0, 0, 0.32, 0.92, 0.52, 0.09, 0)
    p.caja(0, 0, 0.41, 0.86, 0.46, 0.06, 0)
    for sx in (-0.30, 0.30):
        p.caja(sx, 0, 0.0, 0.07, 0.53, 0.32, 1)
        p.caja(sx, 0, 0.32, 0.07, 0.55, 0.09, 1)
        p.caja(sx, 0, 0.41, 0.07, 0.49, 0.06, 1)
    p.caja(0, 0.27, 0.27, 0.10, 0.02, 0.14, 2)
    for sx in (-0.44, 0.44):
        for sy in (-0.24, 0.24):
            p.caja(sx, sy, 0.0, 0.05, 0.05, 0.06, 1)
    return p.objeto("deco_baul")


def perchero():
    p = Pieza([MADERA, METAL, TELA, ROJO])
    p.cil(0, 0, 0.0, 0.28, 0.24, 0.05, 0)
    p.tubo((0, 0, 0.05), (0, 0, 1.78), 0.026, 0.020, 0)
    for k in range(6):
        a = 2 * math.pi * k / 6
        z = 1.52 + 0.12 * (k % 2)
        p.tubo((0, 0, z), (math.cos(a) * 0.20, math.sin(a) * 0.20, z + 0.06), 0.012, 0.012, 1)
    p.caja(0.20, 0, 1.00, 0.10, 0.34, 0.60, 2)                      # abrigo
    p.cil(-0.20, 0, 1.66, 0.10, 0.10, 0.08, 3)                      # sombrero
    p.cil(-0.20, 0, 1.64, 0.16, 0.16, 0.02, 3)
    return p.objeto("deco_perchero")


# ============================== SALON ==============================

def sillon():
    p = Pieza([TELA, METAL, TELA2, LUZ_CIAN])
    for sx in (-0.38, 0.38):
        for sy in (-0.38, 0.38):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.13), 0.025, 0.035, 1)
    p.caja(0, 0, 0.11, 0.98, 0.92, 0.16, 1)
    p.caja(0, 0.04, 0.27, 0.66, 0.78, 0.17, 0)
    p.caja(0, -0.33, 0.42, 0.66, 0.20, 0.46, 0)
    for sx in (-0.41, 0.41):
        p.caja(sx, 0, 0.11, 0.16, 0.92, 0.55, 2)
        p.caja(sx, 0, 0.66, 0.20, 0.92, 0.07, 2)
    p.caja(0, -0.44, 0.27, 0.98, 0.06, 0.68, 2)
    p.caja(0, 0, 0.105, 0.7, 0.7, 0.01, 3)
    return p.objeto("deco_sillon")


def mesa_centro():
    p = Pieza([MADERA_CL, METAL, VIDRIO, LUZ])
    p.caja(0, 0, 0.38, 1.10, 0.60, 0.04, 0)
    p.caja(0, 0, 0.421, 0.90, 0.40, 0.008, 2)
    p.caja(0, 0, 0.12, 1.0, 0.5, 0.03, 0)
    for sx in (-0.50, 0.50):
        for sy in (-0.25, 0.25):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.38), 0.022, 0.03, 1)
    p.caja(0, 0.30, 0.40, 1.0, 0.01, 0.01, 3)
    p.caja(-0.30, 0.0, 0.15, 0.26, 0.20, 0.05, 1)
    return p.objeto("deco_mesa_centro")


def puf():
    p = Pieza([TELA, CUERO])
    p.cil(0, 0, 0.0, 0.26, 0.30, 0.34, 0)
    p.esfera(0, 0, 0.34, 0.29, 0, achat=0.25)
    p.cil(0, 0, 0.0, 0.27, 0.27, 0.03, 1)
    p.cil(0, 0, 0.19, 0.29, 0.29, 0.015, 1)
    return p.objeto("deco_puf")


def chimenea():
    p = Pieza([PIEDRA, NEGRO, FUEGO, METAL, MADERA])
    p.caja(0, 0, 0, 1.60, 0.50, 1.25, 0)
    p.caja(0, 0.235, 0.10, 0.90, 0.06, 0.72, 1)
    p.caja(0, 0.22, 0.10, 0.80, 0.06, 0.03, 2)
    p.tubo((-0.36, 0.22, 0.16), (0.36, 0.22, 0.18), 0.05, 0.05, 4)
    p.tubo((-0.30, 0.20, 0.24), (0.30, 0.24, 0.24), 0.045, 0.045, 4)
    for k in range(7):
        x = -0.32 + k * 0.107
        s = (k % 3) - 1
        p.lamina((x, 0.23, 0.20), (0, 0.15 * s, 1.0), 0.10, 0.30 + 0.10 * (k % 2), 0.02, 2, punta=0.1)
    p.caja(0, 0.04, 1.25, 1.80, 0.60, 0.06, 4)
    p.caja(0, -0.05, 1.31, 0.9, 0.35, 1.0, 0)
    p.caja(0, 0.03, 1.31, 1.0, 0.05, 0.10, 3)
    return p.objeto("deco_chimenea")


def gramola():
    p = Pieza([METAL, LUZ, LUZ_CIAN, CASCO, ROJO, NEGRO])
    p.caja(0, 0, 0.0, 0.80, 0.56, 0.12, 0)
    p.caja(0, 0, 0.12, 0.74, 0.50, 1.05, 4)
    p.hexa([(-0.37, -0.25, 1.17), (0.37, -0.25, 1.17), (0.37, 0.25, 1.17), (-0.37, 0.25, 1.17),
            (-0.26, -0.15, 1.45), (0.26, -0.15, 1.45), (0.26, 0.15, 1.45), (-0.26, 0.15, 1.45)], 4)
    p.caja(0, 0.256, 0.62, 0.52, 0.01, 0.36, 2)
    p.caja(0, 0.262, 0.62, 0.46, 0.006, 0.30, 5)
    for k in range(6):
        p.caja(-0.20 + k * 0.08, 0.264, 0.62, 0.015, 0.004, 0.30, 2)
    p.caja(0, 0.256, 0.20, 0.52, 0.01, 0.26, 5)
    for k in range(5):
        p.caja(0, 0.262, 0.24 + k * 0.05, 0.46, 0.005, 0.012, 3)
    for sx in (-0.32, 0.32):
        p.caja(sx, 0.258, 0.35, 0.03, 0.01, 0.75, 1)
    for k in range(4):
        p.caja(-0.15 + k * 0.10, 0.26, 1.05, 0.06, 0.012, 0.05, 1 if k % 2 else 2)
    p.caja(0.28, 0.258, 0.98, 0.06, 0.01, 0.02, 5)
    return p.objeto("deco_gramola")


def sintetizador():
    p = Pieza([NEGRO, BLANCO, METAL, PANTALLA, LUZ, ROJO])
    for sy in (-0.12, 0.12):
        p.tubo((-0.55, sy, 0.0), (0.55, sy, 0.75), 0.016, 0.016, 2)
        p.tubo((0.55, sy, 0.0), (-0.55, sy, 0.75), 0.016, 0.016, 2)
    p.tubo((-0.55, -0.12, 0.10), (-0.55, 0.12, 0.10), 0.012, 0.012, 2)
    p.tubo((0.55, -0.12, 0.10), (0.55, 0.12, 0.10), 0.012, 0.012, 2)
    p.caja(0, 0, 0.75, 1.22, 0.44, 0.08, 0)
    for i in range(22):
        p.caja(-0.525 + i * 0.05, 0.11, 0.83, 0.046, 0.19, 0.02, 1)
    for i in range(21):
        if i % 7 in (0, 1, 3, 4, 5):
            p.caja(-0.50 + i * 0.05, 0.06, 0.85, 0.028, 0.11, 0.02, 0)
    p.caja(0, -0.10, 0.83, 1.22, 0.22, 0.05, 0)
    p.caja(-0.35, -0.10, 0.881, 0.24, 0.12, 0.006, 3)
    for k in range(6):
        p.cil(0.05 + k * 0.10, -0.10, 0.88, 0.02, 0.02, 0.02, 2)
    p.caja(0.55, -0.10, 0.881, 0.05, 0.05, 0.006, 5)
    p.caja(0.55, -0.02, 0.881, 0.05, 0.02, 0.006, 4)
    return p.objeto("deco_sintetizador")


def acuario():
    p = Pieza([MADERA, METAL, AGUA, ARENA, NARANJA, VERDE, LUZ, PIEDRA])
    p.caja(0, 0, 0, 1.40, 0.52, 0.70, 0)
    p.caja(0, 0, 0.70, 1.44, 0.54, 0.03, 1)
    p.caja(0, 0, 0.73, 1.32, 0.44, 0.55, 2)
    p.caja(0, 0, 0.73, 1.32, 0.44, 0.05, 3)
    for sx in (-0.68, 0.68):
        for sy in (-0.23, 0.23):
            p.caja(sx, sy, 0.73, 0.04, 0.04, 0.58, 1)
    p.caja(0, 0, 1.30, 1.44, 0.54, 0.04, 1)
    p.caja(0, 0, 1.29, 1.2, 0.3, 0.01, 6)
    for (x, y, z) in ((-0.3, 0.0, 1.05), (0.2, 0.06, 0.92), (0.42, -0.06, 1.12), (-0.05, -0.08, 0.86)):
        p.esfera(x, y, z, 0.055, 4, lados=8, anillos=5, achat=0.6)
        p.lamina((x - 0.05, y, z), (-1, 0, 0.3), 0.05, 0.06, 0.01, 4, punta=0.5)
    for (x, y) in ((-0.5, -0.1), (-0.42, 0.05), (0.5, 0.1), (0.35, -0.12), (0.0, 0.14)):
        p.lamina((x, y, 0.78), (0, 0, 1), 0.05, 0.30 + 0.05 * (int(x * 10) % 3), 0.01, 5, punta=0.2)
    p.esfera(-0.1, 0.10, 0.80, 0.07, 7, lados=8, anillos=5, achat=0.7)
    p.esfera(0.6, -0.10, 0.79, 0.06, 7, lados=8, anillos=5, achat=0.7)
    return p.objeto("deco_acuario")


def vitrina():
    p = Pieza([METAL, MADERA, VIDRIO, LUZ, DORADO, CASCO])
    p.caja(0, 0, 0.0, 1.0, 0.42, 0.60, 1)
    for sx in (-0.48, 0.48):
        for sy in (-0.19, 0.19):
            p.caja(sx, sy, 0.60, 0.04, 0.04, 1.30, 0)
    p.caja(0, 0, 1.90, 1.0, 0.42, 0.05, 1)
    for z in (0.90, 1.25, 1.60):
        p.caja(0, 0, z, 0.94, 0.36, 0.02, 2)
    p.caja(0, -0.19, 0.62, 0.94, 0.02, 1.28, 2)
    p.caja(0, 0.19, 1.87, 0.9, 0.01, 0.02, 3)
    for k, x in enumerate((-0.28, 0.0, 0.28)):
        p.cil(x, 0, 0.92, 0.05, 0.03, 0.05, 4)
        p.cil(x, 0, 0.97, 0.03, 0.06, 0.10, 4)
    p.esfera(-0.25, 0, 1.36, 0.10, 5)
    p.caja(0.15, 0, 1.27, 0.25, 0.18, 0.14, 5)
    p.cil(-0.2, 0, 1.62, 0.06, 0.06, 0.16, 4)
    p.esfera(0.2, 0, 1.72, 0.08, 4)
    return p.objeto("deco_vitrina")


def pedestal():
    p = Pieza([PIEDRA, DORADO, LUZ_CIAN])
    p.caja(0, 0, 0, 0.50, 0.50, 0.10, 0)
    p.caja(0, 0, 0.10, 0.34, 0.34, 0.90, 0)
    p.caja(0, 0, 1.00, 0.46, 0.46, 0.08, 0)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_pedestal")


def estatua():
    p = Pieza([PIEDRA, METAL_CL, LUZ_CIAN])
    p.caja(0, 0, 0, 0.70, 0.70, 0.20, 0)
    for sx in (-0.10, 0.10):
        p.caja(sx, 0, 0.20, 0.14, 0.18, 0.70, 1)
        p.caja(sx, 0.05, 0.20, 0.15, 0.26, 0.10, 1)
    p.caja(0, 0, 0.90, 0.44, 0.26, 0.56, 1)
    p.caja(0, -0.18, 0.95, 0.32, 0.12, 0.44, 0)
    p.tubo((0.24, 0, 1.36), (0.44, 0.12, 1.78), 0.06, 0.05, 1)
    p.tubo((-0.24, 0, 1.36), (-0.30, 0.10, 0.95), 0.06, 0.05, 1)
    p.esfera(0, 0, 1.64, 0.17, 1)
    p.caja(0, 0.13, 1.62, 0.22, 0.06, 0.09, 2)
    return p.objeto("deco_estatua")


def reloj():
    p = Pieza([MADERA, DORADO, CASCO, NEGRO, LUZ])
    p.caja(0, 0, 0, 0.50, 0.32, 0.15, 0)
    p.caja(0, 0, 0.15, 0.38, 0.26, 1.35, 0)
    p.caja(0, 0.132, 0.35, 0.26, 0.006, 0.78, 3)
    p.tubo((0, 0.12, 1.06), (0, 0.12, 0.50), 0.008, 0.008, 1)
    p.tubo((0, 0.12, 0.44), (0, 0.128, 0.44), 0.06, 0.06, 1)
    p.caja(0, 0, 1.50, 0.46, 0.30, 0.42, 0)
    p.caja(0, 0, 1.92, 0.34, 0.24, 0.07, 0)
    p.tubo((0, 0.15, 1.70), (0, 0.165, 1.70), 0.15, 0.15, 2)
    p.caja(0, 0.172, 1.70, 0.012, 0.004, 0.11, 3)
    p.caja(0.035, 0.172, 1.70, 0.07, 0.004, 0.012, 3)
    for k in range(12):
        a = 2 * math.pi * k / 12
        p.caja(math.cos(a) * 0.125, 0.170, 1.70 + math.sin(a) * 0.125, 0.014, 0.004, 0.014, 4)
    return p.objeto("deco_reloj")


def globo():
    p = Pieza([METAL, LUZ_CIAN, DORADO, CASCO, NEGRO])
    p.cil(0, 0, 0.0, 0.30, 0.24, 0.10, 0)
    p.cil(0, 0, 0.10, 0.06, 0.05, 0.60, 0)
    p.esfera(0, 0, 1.25, 0.40, 4, lados=16, anillos=10)
    for k in range(48):
        z = 1 - 2 * (k + 0.5) / 48
        r = math.sqrt(1 - z * z)
        a = k * 2.399963
        p.caja(math.cos(a) * r * 0.405, math.sin(a) * r * 0.405, 1.25 + z * 0.405, 0.03, 0.03, 0.03, 1)
    for k in range(32):
        a1, a2 = 2 * math.pi * k / 32, 2 * math.pi * (k + 1) / 32
        p.tubo((math.cos(a1) * 0.48, 0, 1.25 + math.sin(a1) * 0.48),
               (math.cos(a2) * 0.48, 0, 1.25 + math.sin(a2) * 0.48), 0.012, 0.012, 2, lados=4)
        p.tubo((math.cos(a1) * 0.46, math.sin(a1) * 0.46, 1.25),
               (math.cos(a2) * 0.46, math.sin(a2) * 0.46, 1.25), 0.008, 0.008, 2, lados=4)
    p.esfera(0, 0, 1.76, 0.03, 2, lados=8, anillos=5)
    return p.objeto("deco_globo")


# ========================= COCINA Y COMEDOR =========================

def cocina():
    p = Pieza([BLANCO, METAL, NEGRO, LUZ_CIAN, CASCO, FUEGO, METAL_CL])
    for sx in (-0.34, 0.34):
        for sy in (-0.27, 0.27):
            p.caja(sx, sy, 0.0, 0.06, 0.06, 0.05, 1)
    p.caja(0, 0, 0.05, 0.80, 0.65, 0.85, 0)
    p.caja(0, 0, 0.90, 0.80, 0.65, 0.03, 2)
    for sx in (-0.20, 0.20):
        for sy in (-0.12, 0.14):
            p.cil(sx, sy, 0.93, 0.10, 0.10, 0.012, 1)
            p.cil(sx, sy, 0.942, 0.055, 0.055, 0.005, 5)
    p.caja(0, 0.33, 0.10, 0.68, 0.02, 0.56, 4)
    p.caja(0, 0.342, 0.20, 0.48, 0.006, 0.32, 2)
    p.tubo((-0.28, 0.375, 0.62), (0.28, 0.375, 0.62), 0.014, 0.014, 6)
    for k in range(5):
        p.tubo((-0.28 + k * 0.14, 0.33, 0.75), (-0.28 + k * 0.14, 0.36, 0.75), 0.02, 0.02, 6)
    p.caja(0.28, 0.333, 0.68, 0.10, 0.006, 0.04, 3)
    p.caja(0, -0.31, 0.93, 0.80, 0.04, 0.24, 0)
    return p.objeto("deco_cocina")


def encimera():
    p = Pieza([BLANCO, METAL, PIEDRA, METAL_CL, NEGRO, MADERA_CL])
    p.caja(0, 0, 0.0, 1.54, 0.55, 0.08, 4)
    p.caja(0, 0, 0.08, 1.60, 0.62, 0.80, 0)
    p.caja(0, 0.01, 0.88, 1.66, 0.68, 0.04, 2)
    p.caja(-0.30, 0.02, 0.918, 0.50, 0.40, 0.006, 4)
    p.tubo((-0.30, -0.22, 0.92), (-0.30, -0.22, 1.10), 0.018, 0.018, 3)
    p.tubo((-0.30, -0.22, 1.10), (-0.30, -0.10, 1.10), 0.016, 0.016, 3)
    p.caja(-0.40, 0.316, 0.14, 0.70, 0.012, 0.72, 5)
    p.caja(-0.08, 0.32, 0.40, 0.02, 0.02, 0.24, 3)
    for k in range(3):
        p.caja(0.40, 0.316, 0.14 + k * 0.24, 0.70, 0.012, 0.22, 5)
        p.caja(0.40, 0.328, 0.22 + k * 0.24, 0.20, 0.016, 0.02, 3)
    p.caja(0.4, 0.0, 0.92, 0.28, 0.22, 0.02, 5)
    return p.objeto("deco_encimera")


def barra_bar():
    p = Pieza([MADERA, METAL, LUZ, CUERO, VIDRIO, ROJO, VERDE, AMARILLO, MADERA_CL])
    p.caja(0, 0, 0.0, 2.00, 0.55, 1.00, 0)
    for x in (-0.75, -0.25, 0.25, 0.75):
        p.caja(x, 0.28, 0.12, 0.44, 0.012, 0.72, 3)
    p.caja(0, 0.05, 1.00, 2.10, 0.75, 0.05, 8)
    p.caja(0, 0.42, 0.995, 2.0, 0.012, 0.008, 2)
    p.tubo((-0.95, 0.42, 0.22), (0.95, 0.42, 0.22), 0.02, 0.02, 1)
    for x in (-0.95, 0.95):
        p.tubo((x, 0.42, 0.22), (x, 0.30, 0.22), 0.02, 0.02, 1)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_barra")


def dispensador():
    p = Pieza([CASCO, NEGRO, PANTALLA, ROJO, AMARILLO, VERDE, LUZ, METAL_CL])
    p.caja(0, 0, 0.0, 0.75, 0.60, 1.85, 0)
    p.caja(-0.08, 0.301, 0.55, 0.50, 0.006, 1.15, 1)
    cols = (3, 4, 5, 2)
    for r in range(5):
        for c in range(4):
            p.caja(-0.20 + c * 0.09, 0.285, 0.60 + r * 0.22, 0.07, 0.05, 0.16, cols[(r + c) % 4])
        p.caja(-0.08, 0.288, 0.575 + r * 0.22, 0.46, 0.012, 0.012, 7)
    p.caja(0.28, 0.301, 0.55, 0.13, 0.006, 1.15, 0)
    p.caja(0.28, 0.305, 1.40, 0.10, 0.004, 0.12, 2)
    for r in range(3):
        for c in range(2):
            p.caja(0.25 + c * 0.05, 0.305, 1.10 + r * 0.06, 0.035, 0.006, 0.035, 7)
    p.caja(0.28, 0.305, 0.85, 0.06, 0.004, 0.02, 1)
    p.caja(0, 0.305, 0.10, 0.50, 0.005, 0.24, 1)
    p.caja(0, 0.301, 1.78, 0.60, 0.006, 0.05, 6)
    return p.objeto("deco_dispensador")


def banco_asiento():
    p = Pieza([MADERA, METAL, MADERA_CL])
    for k in range(4):
        p.caja(0, -0.14 + k * 0.095, 0.44, 1.50, 0.085, 0.035, 2)
    for sx in (-0.65, 0.65):
        for sy in (-0.15, 0.15):
            p.tubo((sx, sy, 0.0), (sx, sy, 0.44), 0.02, 0.025, 1)
        p.tubo((sx, -0.15, 0.15), (sx, 0.15, 0.15), 0.015, 0.015, 1)
    p.caja(0, -0.17, 0.62, 1.5, 0.03, 0.07, 2)
    p.caja(0, -0.17, 0.72, 1.5, 0.03, 0.07, 2)
    for sx in (-0.65, 0.65):
        p.tubo((sx, -0.16, 0.44), (sx, -0.17, 0.82), 0.02, 0.02, 1)
    return p.objeto("deco_banco_asiento")


# ========================= TECNOLOGIA / TALLER =========================

def rack():
    p = Pieza([NEGRO, METAL, LUZ_VERDE, LUZ_CIAN, LUZ, METAL_CL])
    for sx in (-0.28, 0.28):
        for sy in (-0.42, 0.42):
            p.caja(sx, sy, 0.0, 0.04, 0.04, 2.0, 1)
    p.caja(0, 0, 0.03, 0.55, 0.84, 1.94, 0)
    for i in range(10):
        z = 0.10 + i * 0.18
        p.caja(0, 0.43, z, 0.50, 0.015, 0.15, 1)
        p.caja(-0.18, 0.44, z + 0.06, 0.03, 0.005, 0.03, 2 + (i % 3))
        p.caja(-0.10, 0.44, z + 0.06, 0.03, 0.005, 0.03, 2 + ((i + 1) % 3))
        p.caja(0.08, 0.44, z + 0.05, 0.26, 0.004, 0.05, 5)
    p.cil(0, 0, 2.0, 0.20, 0.20, 0.03, 1)
    for sx in (-0.30, 0.30):
        p.tubo((sx, -0.42, 1.9), (sx + 0.05 * (1 if sx > 0 else -1), -0.50, 0.2), 0.02, 0.02, 0)
    return p.objeto("deco_rack")


def impresora3d():
    p = Pieza([METAL, CASCO, NARANJA, LUZ_CIAN, NEGRO, VIDRIO])
    p.caja(0, 0, 0, 0.70, 0.70, 0.20, 0)
    for sx in (-0.33, 0.33):
        for sy in (-0.33, 0.33):
            p.caja(sx, sy, 0.20, 0.04, 0.04, 0.65, 0)
    p.caja(0, 0, 0.85, 0.70, 0.70, 0.04, 1)
    p.caja(0, 0, 0.30, 0.50, 0.50, 0.02, 4)
    p.caja(0, 0, 0.60, 0.62, 0.04, 0.04, 1)
    p.caja(0.10, 0, 0.50, 0.12, 0.12, 0.12, 1)
    p.cil(0.10, 0, 0.44, 0.025, 0.005, 0.06, 2)
    p.cil(0.0, 0.02, 0.32, 0.10, 0.07, 0.16, 2)
    p.tubo((-0.42, 0, 0.75), (-0.32, 0, 0.75), 0.12, 0.12, 2)
    p.caja(0, 0.352, 0.50, 0.6, 0.006, 0.02, 3)
    p.caja(0.24, 0.362, 0.08, 0.16, 0.006, 0.09, 3)
    p.caja(-0.20, 0.362, 0.10, 0.14, 0.006, 0.06, 1)
    return p.objeto("deco_impresora")


def generador():
    p = Pieza([METAL, CASCO, LUZ_CIAN, AMARILLO, NEGRO, METAL_CL, ROJO])
    p.caja(0, 0, 0, 0.95, 0.95, 0.12, 0)
    for k in range(9):
        p.caja(-0.40 + k * 0.10, 0.476, 0.03, 0.10, 0.006, 0.07, 3 if k % 2 == 0 else 4)
    p.cil(0, 0, 0.12, 0.36, 0.32, 0.90, 1)
    for z in (0.30, 0.55, 0.80):
        p.cil(0, 0, z, 0.37, 0.37, 0.035, 2)
    p.esfera(0, 0, 1.02, 0.32, 1, achat=0.45)
    p.tubo((0.32, 0, 0.5), (0.45, 0.30, 0.5), 0.04, 0.04, 5)
    p.tubo((-0.32, 0, 0.6), (-0.45, -0.25, 0.6), 0.04, 0.04, 5)
    p.tubo((-0.45, -0.25, 0.6), (-0.45, -0.25, 0.12), 0.04, 0.04, 5)
    p.tubo((0.45, 0.30, 0.5), (0.45, 0.45, 0.5), 0.02, 0.02, 6)
    p.tubo((0.35, 0.45, 0.5), (0.55, 0.45, 0.5), 0.02, 0.02, 6)
    p.tubo((0.18, 0.325, 0.70), (0.18, 0.345, 0.70), 0.05, 0.05, 2)
    p.tubo((-0.18, 0.325, 0.70), (-0.18, 0.345, 0.70), 0.05, 0.05, 3)
    return p.objeto("deco_generador")


def armeria():
    p = Pieza([METAL, NEGRO, CASCO, LUZ, MADERA, NARANJA, LUZ_CIAN])
    p.caja(0, -0.13, 0.0, 1.40, 0.05, 1.90, 0)
    for sx in (-0.70, 0.70):
        p.caja(sx, 0, 0.0, 0.05, 0.30, 1.90, 0)
    for z in (0.0, 0.90, 1.86):
        p.caja(0, 0, z, 1.40, 0.30, 0.04, 0)
    for k in range(4):
        x = -0.50 + k * 0.33
        p.caja(x, -0.08, 0.95, 0.06, 0.09, 0.28, 4)
        p.caja(x, -0.08, 1.23, 0.06, 0.09, 0.38, 1)
        p.caja(x, -0.08, 1.61, 0.03, 0.03, 0.24, 0)
        p.caja(x, -0.04, 1.40, 0.02, 0.012, 0.04, 6)
        p.caja(x, -0.10, 1.66, 0.05, 0.05, 0.04, 1)
    for k in range(3):
        x = -0.40 + k * 0.40
        p.caja(x, -0.05, 0.55, 0.04, 0.10, 0.12, 1)
        p.caja(x, -0.05, 0.63, 0.04, 0.16, 0.06, 1)
    p.caja(-0.45, 0.0, 0.04, 0.32, 0.22, 0.20, 5)
    p.caja(0.05, 0.0, 0.04, 0.32, 0.22, 0.20, 5)
    p.caja(0.50, 0.0, 0.04, 0.26, 0.22, 0.16, 2)
    p.caja(0, 0.14, 1.83, 1.3, 0.01, 0.02, 3)
    return p.objeto("deco_armeria")


def cinta():
    p = Pieza([NEGRO, METAL, CASCO, PANTALLA, LUZ_CIAN, ROJO])
    p.caja(0, 0, 0.10, 0.75, 1.70, 0.14, 0)
    p.caja(0, 0.05, 0.245, 0.62, 1.50, 0.012, 1)
    for sx in (-0.375, 0.375):
        p.caja(sx, 0, 0.10, 0.04, 1.70, 0.16, 1)
        p.caja(sx, 0, 0.16, 0.012, 1.6, 0.012, 4)
    for sx in (-0.30, 0.30):
        p.cil(sx, 0.78, 0.0, 0.04, 0.04, 0.10, 1)
        p.cil(sx, -0.78, 0.0, 0.04, 0.04, 0.10, 1)
        p.tubo((sx, -0.80, 0.24), (sx, -0.84, 1.10), 0.025, 0.025, 1)
        p.tubo((sx, -0.84, 1.00), (sx, -0.30, 0.90), 0.018, 0.018, 1)
    p.caja(0, -0.84, 1.00, 0.72, 0.16, 0.24, 2)
    p.caja(0, -0.755, 1.06, 0.52, 0.006, 0.12, 3)
    p.caja(0.28, -0.755, 1.04, 0.05, 0.006, 0.04, 5)
    p.caja(-0.28, -0.755, 1.04, 0.05, 0.006, 0.04, 4)
    return p.objeto("deco_cinta")


CATALOGO.extend([
    ("banera", banera, "Bañera", "bano"),
    ("ducha", ducha, "Ducha", "bano"),
    ("inodoro", inodoro, "Inodoro", "bano"),
    ("lavabo", lavabo, "Lavabo", "bano"),
    ("espejo", espejo, "Espejo de pie", "bano"),
    ("comoda", comoda, "Cómoda", "dormitorio"),
    ("baul", baul, "Baúl", "almacenaje"),
    ("perchero", perchero, "Perchero", "dormitorio"),
    ("sillon", sillon, "Sillón", "salon"),
    ("mesa_centro", mesa_centro, "Mesa de centro", "salon"),
    ("puf", puf, "Puf", "salon"),
    ("chimenea", chimenea, "Chimenea", "salon"),
    ("gramola", gramola, "Gramola", "adornos"),
    ("sintetizador", sintetizador, "Sintetizador", "adornos"),
    ("acuario", acuario, "Acuario", "adornos"),
    ("vitrina", vitrina, "Vitrina", "adornos"),
    ("pedestal", pedestal, "Pedestal", "adornos"),
    ("estatua", estatua, "Estatua de astronauta", "adornos"),
    ("reloj", reloj, "Reloj de pie", "adornos"),
    ("globo", globo, "Globo estelar", "tecnologia"),
    ("cocina", cocina, "Cocina", "cocina"),
    ("encimera", encimera, "Encimera con fregadero", "cocina"),
    ("barra", barra_bar, "Barra de bar", "cocina"),
    ("dispensador", dispensador, "Dispensador", "cocina"),
    ("banco_asiento", banco_asiento, "Banco de asiento", "salon"),
    ("rack", rack, "Rack de servidores", "tecnologia"),
    ("impresora", impresora3d, "Impresora 3D", "taller"),
    ("generador", generador, "Generador", "taller"),
    ("armeria", armeria, "Armería", "taller"),
    ("cinta", cinta, "Cinta de correr", "gimnasio"),
])
