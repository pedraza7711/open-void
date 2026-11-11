# Tercera tanda (parte 1 de 3): mobiliario en tres estilos -elegante,
# moderno y rustico-, los que distinguia la categoria "muebles" de SWG.
# Se carga con exec() desde blender_decoracion.py y reutiliza los
# materiales y ayudantes de las tandas anteriores.

VINO = material("deco_vino", (0.38, 0.07, 0.14), 0.85)
TERCIOPELO = material("deco_terciopelo", (0.10, 0.20, 0.34), 0.95)
MARMOL = material("deco_marmol", (0.88, 0.88, 0.86), 0.22)
CREMA = material("deco_crema", (0.86, 0.80, 0.68), 0.9)
GRIS_MODERNO = material("deco_gris_moderno", (0.32, 0.34, 0.37), 0.7)
BLANCO_MATE = material("deco_blanco_mate", (0.90, 0.90, 0.88), 0.85)
LED_BLANCO = material("deco_led_blanco", (1.0, 0.95, 0.85), 0.4, 0.0, (1.0, 0.92, 0.75), 4.0)
LED_AZUL = material("deco_led_azul", (0.4, 0.6, 1.0), 0.4, 0.0, (0.25, 0.5, 1.0), 4.0)
PAJA = material("deco_paja", (0.78, 0.66, 0.36), 1.0)
HIERRO = material("deco_hierro", (0.10, 0.10, 0.11), 0.6, 0.6)
CRISTAL_TALLADO = material("deco_cristal_tallado", (0.85, 0.92, 1.0), 0.05, 0.0, (0.6, 0.8, 1.0), 1.2, 0.5)


def patas_curvas(p, x, y, alto, mi, r=0.03, sx=1, sy=1, vuelo=0.05):
    """Pata de mueble con perfil de S: la de los muebles de estilo elegante."""
    cadena(p, [(x + sx * vuelo, y + sy * vuelo, 0.0), (x + sx * vuelo * 0.2, y + sy * vuelo * 0.2, alto * 0.30),
               (x, y, alto * 0.62), (x, y, alto)], r * 0.7, r, mi, lados=8)
    p.esfera(x + sx * vuelo, y + sy * vuelo, 0.02, r * 0.9, mi, lados=8, anillos=5, achat=0.6)


def botones_capitone(p, x0, x1, y0, y1, z, nx, ny, mi, r=0.012):
    for i in range(nx):
        for j in range(ny):
            p.esfera(x0 + (x1 - x0) * (i + 0.5) / nx, y0 + (y1 - y0) * (j + 0.5) / ny, z, r, mi, lados=6, anillos=4)


# ============================== ELEGANTE ==============================

def divan():
    p = Pieza([MADERA_OSC, VINO, ORO_VIEJO, CREMA])
    for sx in (-0.82, 0.82):
        for sy in (-0.30, 0.30):
            patas_curvas(p, sx, sy, 0.22, 0, r=0.035, sx=1 if sx > 0 else -1, sy=1 if sy > 0 else -1)
    p.caja(0, 0, 0.22, 1.90, 0.82, 0.10, 0)
    p.caja(0, 0, 0.32, 1.86, 0.78, 0.14, 1)
    p.caja(0, 0, 0.46, 1.80, 0.74, 0.03, 3)
    p.caja(0, 0.0, 0.49, 1.76, 0.70, 0.08, 1)
    botones_capitone(p, -0.84, 0.84, -0.30, 0.30, 0.575, 9, 3, 2)
    p.caja(-0.90, 0.0, 0.46, 0.12, 0.80, 0.42, 0)               # cabecera con marco
    p.caja(-0.90, 0.0, 0.50, 0.08, 0.66, 0.34, 1)
    p.caja(0, -0.40, 0.46, 1.90, 0.10, 0.20, 0)                  # respaldo bajo
    p.caja(0, -0.39, 0.50, 1.80, 0.06, 0.14, 1)
    for s in (-1, 1):
        p.esfera(-0.90, s * 0.40, 0.90, 0.04, 2, lados=8, anillos=5)
    p.tubo((0.10, 0.20, 0.60), (0.56, 0.20, 0.60), 0.10, 0.10, 3, lados=10)   # cojin cilindrico
    p.tubo((0.10, 0.20, 0.60), (0.06, 0.20, 0.60), 0.115, 0.115, 2, lados=10)
    p.tubo((0.56, 0.20, 0.60), (0.60, 0.20, 0.60), 0.115, 0.115, 2, lados=10)
    for k in range(9):
        p.tubo((-0.84 + k * 0.21, 0.365, 0.34), (-0.84 + k * 0.21, 0.365, 0.28), 0.01, 0.006, 2, lados=4)
    p.caja(0, 0.385, 0.34, 1.80, 0.014, 0.02, 2)
    return p.objeto("deco_divan")


def aparador():
    p = Pieza([MADERA_OSC, MARMOL, ORO_VIEJO, MADERA, VIDRIO, CREMA, NEGRO])
    for sx in (-0.70, 0.70):
        for sy in (-0.15, 0.15):
            patas_curvas(p, sx, sy, 0.20, 0, r=0.032, sx=1 if sx > 0 else -1, sy=1 if sy > 0 else -1)
    p.caja(0, 0, 0.20, 1.60, 0.46, 0.66, 0)
    p.caja(0, 0, 0.86, 1.68, 0.50, 0.04, 1)
    for x in (-0.53, 0.0, 0.53):
        p.caja(x, 0.232, 0.26, 0.48, 0.014, 0.54, 3)
        p.caja(x, 0.242, 0.32, 0.36, 0.008, 0.42, 0)
        p.caja(x, 0.250, 0.44, 0.10, 0.014, 0.018, 2)
        rombo_xz(p, x, 0.53, 0.07, 0.246, 0.006, 2, rz=0.11)
    p.caja(0, 0.232, 0.22, 1.56, 0.014, 0.04, 2)
    p.caja(0, 0.232, 0.80, 1.56, 0.014, 0.05, 2)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_aparador")


def espejo_dorado():
    p = Pieza([ORO_VIEJO, ESPEJO, MADERA_OSC, CREMA])
    p.tubo((0, 0.0, 1.55), (0, 0.04, 1.55), 0.66, 0.66, 2, lados=32)
    p.tubo((0, 0.04, 1.55), (0, 0.055, 1.55), 0.58, 0.58, 1, lados=32)
    p.anillo(0, 0.06, 1.55, 0.60, 0.05, 0, seg=36, plano="xz", lados=6)
    p.anillo(0, 0.07, 1.55, 0.66, 0.018, 0, seg=36, plano="xz", lados=5)
    for k in range(20):                                              # hojas talladas
        a = 2 * math.pi * k / 20
        rayo_xz(p, 0, 1.55, a, 0.60, 0.74, 0.05, 0.075, 0.02, 0)
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        p.esfera(math.cos(a) * 0.64, 0.085, 1.55 + math.sin(a) * 0.64, 0.05, 0, lados=8, anillos=5)
    rombo_xz(p, 0, 2.30, 0.10, 0.05, 0.03, 0, rz=0.18)                # corona
    p.esfera(0, 0.08, 2.26, 0.045, 0, lados=8, anillos=5)
    for s in (-1, 1):
        cadena(p, [(s * 0.06, 0.06, 2.24), (s * 0.20, 0.07, 2.22), (s * 0.34, 0.07, 2.12), (s * 0.44, 0.07, 2.02)], 0.02, 0.008, 0, lados=5)
    for k in range(3):
        p.esfera(0, 0.06, 0.86 - k * 0.05, 0.03 - k * 0.006, 0, lados=6, anillos=4)
    return p.objeto("deco_espejo_dorado")


def candelabro():
    p = Pieza([ORO_VIEJO, CREMA, FUEGO, MADERA_OSC])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.4
        cadena(p, [(math.cos(a) * 0.05, math.sin(a) * 0.05, 0.16), (math.cos(a) * 0.20, math.sin(a) * 0.20, 0.10), (math.cos(a) * 0.28, math.sin(a) * 0.28, 0.0)], 0.03, 0.022, 0, lados=6)
        p.esfera(math.cos(a) * 0.28, math.sin(a) * 0.28, 0.02, 0.03, 0, lados=6, anillos=4)
    p.cil(0, 0, 0.10, 0.10, 0.06, 0.10, 0)
    p.tubo((0, 0, 0.20), (0, 0, 1.55), 0.022, 0.016, 0)
    for z in (0.50, 0.95, 1.30):
        p.esfera(0, 0, z, 0.045, 0, lados=8, anillos=5)
        p.cil(0, 0, z + 0.04, 0.035, 0.03, 0.02, 0)
    for k in range(5):
        a = math.pi * (k / 4) - math.pi / 2
        x = math.sin(a) * 0.42
        cadena(p, [(0, 0, 1.30), (x * 0.4, 0, 1.20), (x * 0.9, 0, 1.30 + abs(x) * 0.35), (x, 0, 1.46 + abs(x) * 0.30)], 0.018, 0.012, 0, lados=6)
        p.cil(x, 0, 1.44 + abs(x) * 0.30, 0.03, 0.045, 0.04, 0)
        p.cil(x, 0, 1.48 + abs(x) * 0.30, 0.020, 0.020, 0.16, 1)
        p.lamina((x, 0, 1.64 + abs(x) * 0.30), (0, 0, 1), 0.03, 0.07, 0.012, 2, punta=0.1)
    return p.objeto("deco_candelabro")


def arana():
    # Pieza de TECHO: la cota z=3,0 es el techo de la casa; el modelo
    # cuelga hacia abajo desde ahi.
    p = Pieza([ORO_VIEJO, LED_BLANCO, CRISTAL_TALLADO, METAL])
    p.cil(0, 0, 2.94, 0.16, 0.16, 0.06, 0, lados=12)
    p.tubo((0, 0, 2.94), (0, 0, 2.52), 0.016, 0.016, 3, lados=5)
    for k in range(6):
        p.esfera(0, 0, 2.90 - k * 0.07, 0.020, 3, lados=6, anillos=4, achat=1.4)
    p.esfera(0, 0, 2.40, 0.12, 0, lados=10, anillos=6)
    p.cil(0, 0, 2.20, 0.06, 0.09, 0.20, 0, lados=10)
    p.esfera(0, 0, 2.14, 0.05, 0, lados=8, anillos=5)
    for (R, z, n, lo) in ((0.62, 2.32, 8, 0.0), (0.42, 2.20, 6, 0.3), (0.22, 2.10, 4, 0.0)):
        p.anillo(0, 0, z, R, 0.014, 0, seg=32, lados=5)
        for k in range(n):
            a = 2 * math.pi * k / n + lo
            cadena(p, [(0, 0, 2.40), (math.cos(a) * R * 0.5, math.sin(a) * R * 0.5, 2.44), (math.cos(a) * R, math.sin(a) * R, z)], 0.014, 0.010, 0, lados=5)
            x, y = math.cos(a) * R, math.sin(a) * R
            p.cil(x, y, z, 0.03, 0.04, 0.03, 0)
            p.cil(x, y, z + 0.03, 0.018, 0.018, 0.10, 1)
            p.esfera(x, y, z + 0.16, 0.026, 1, lados=6, anillos=4, achat=1.3)
    for (R, z, n) in ((0.62, 2.32, 24), (0.42, 2.20, 16), (0.22, 2.10, 10)):        # colgantes de cristal
        for k in range(n):
            a = 2 * math.pi * k / n + 0.1
            x, y = math.cos(a) * R, math.sin(a) * R
            p.tubo((x, y, z), (x, y, z - 0.10 - 0.05 * (k % 3)), 0.003, 0.003, 3, lados=3)
            p.esfera(x, y, z - 0.13 - 0.05 * (k % 3), 0.020, 2, lados=6, anillos=4, achat=1.5)
    return p.objeto("deco_arana")


def silla_elegante():
    p = Pieza([MADERA_OSC, TERCIOPELO, ORO_VIEJO, CREMA])
    for sx in (-0.20, 0.20):
        patas_curvas(p, sx, 0.19, 0.46, 0, r=0.028, sx=1 if sx > 0 else -1, sy=1)
        p.tubo((sx, -0.21, 0.0), (sx, -0.22, 0.50), 0.022, 0.030, 0, lados=8)
    p.caja(0, 0, 0.44, 0.50, 0.48, 0.05, 0)
    p.caja(0, 0.01, 0.49, 0.46, 0.44, 0.09, 1)
    for x in (-0.19, 0.19):
        p.tubo((x, -0.22, 0.50), (x, -0.24, 1.10), 0.028, 0.026, 0, lados=8)
        p.esfera(x, -0.24, 1.14, 0.035, 2, lados=8, anillos=5)
    p.caja(0, -0.235, 0.62, 0.42, 0.045, 0.36, 1)
    p.caja(0, -0.24, 1.04, 0.44, 0.06, 0.07, 0)
    for k in range(3):
        p.caja(-0.08 + k * 0.08, -0.27, 0.66, 0.03, 0.012, 0.36, 0)
    p.caja(0, 0.235, 0.46, 0.50, 0.014, 0.03, 2)
    for x in (-0.20, -0.10, 0.0, 0.10, 0.20):
        p.esfera(x, 0.245, 0.52, 0.012, 2, lados=6, anillos=4)
    return p.objeto("deco_silla_elegante")


def mesa_comedor():
    p = Pieza([MADERA_OSC, MARMOL, ORO_VIEJO, BLANCO, CREMA, FUEGO, METAL_CL, VINO])
    for sx in (-0.85, 0.85):
        p.caja(sx, 0, 0.0, 0.10, 0.80, 0.10, 0)
        p.cil(sx, 0, 0.10, 0.12, 0.09, 0.62, 0, lados=10)
        p.esfera(sx, 0, 0.42, 0.13, 0, lados=8, anillos=5)
        for s in (-1, 1):
            cadena(p, [(sx, 0, 0.70), (sx, s * 0.16, 0.74), (sx, s * 0.32, 0.78)], 0.05, 0.03, 0, lados=6)
    p.tubo((-0.85, 0, 0.20), (0.85, 0, 0.20), 0.030, 0.030, 0, lados=8)
    p.caja(0, 0, 0.72, 2.40, 1.10, 0.07, 0)
    p.caja(0, 0, 0.79, 2.34, 1.04, 0.02, 1)
    p.caja(0, 0, 0.815, 2.30, 0.36, 0.006, 7)                       # camino de mesa
    p.caja(0, 0, 0.815, 2.32, 0.02, 0.008, 2)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_mesa_comedor")


# ============================== MODERNO ==============================

def sofa_modular():
    p = Pieza([GRIS_MODERNO, BLANCO_MATE, METAL, LED_BLANCO, TERCIOPELO, NEGRO])
    for (x, y) in ((-1.20, -0.45), (-1.20, 0.60), (0.55, -0.45), (1.20, -0.45), (1.20, 0.60), (-0.30, 0.90), (0.55, 1.60), (1.20, 1.60)):
        p.tubo((x, y, 0.0), (x, y, 0.14), 0.020, 0.030, 2, lados=6)
    p.caja(-0.35, 0.05, 0.14, 2.60, 1.00, 0.16, 0)                                   # brazo largo
    p.caja(0.88, 0.60, 0.14, 0.94, 2.00, 0.16, 0)                                    # chaise
    p.caja(-0.35, 0.05, 0.13, 2.30, 0.70, 0.01, 3)
    for x in (-1.15, -0.32, 0.51):
        p.caja(x, 0.04, 0.30, 0.80, 0.86, 0.18, 1)
    for k in range(3):
        p.caja(0.88, 0.05 + k * 0.62 + 0.20, 0.30, 0.86, 0.60, 0.18, 1)
    for x in (-1.15, -0.32, 0.51):
        p.caja(x, -0.40, 0.44, 0.80, 0.22, 0.48, 0)
    p.caja(1.32, 0.60, 0.30, 0.16, 2.00, 0.56, 0)
    p.caja(-1.64, 0.05, 0.30, 0.16, 1.00, 0.56, 0)
    p.caja(0.88, 1.58, 0.44, 0.94, 0.16, 0.32, 0)
    p.caja_rot(-1.15, 0.30, 0.48, 0.44, 0.10, 0.44, 0.35, 4)                          # cojines
    p.caja_rot(-0.60, 0.30, 0.48, 0.44, 0.10, 0.44, -0.20, 5)
    p.caja_rot(0.88, 1.25, 0.48, 0.44, 0.10, 0.40, 0.7, 4)
    p.caja(1.32, 0.60, 0.86, 0.20, 1.98, 0.02, 3)
    return p.objeto("deco_sofa_modular")


def mesa_consola():
    p = Pieza([BLANCO_MATE, GRIS_MODERNO, METAL, LED_AZUL, NEGRO, CASCO])
    for sx in (-0.80, 0.80):
        p.tubo((sx, -0.14, 0.0), (sx * 0.96, -0.10, 0.60), 0.020, 0.020, 2)
        p.tubo((sx, 0.14, 0.0), (sx * 0.96, 0.10, 0.60), 0.020, 0.020, 2)
    p.caja(0, 0, 0.60, 1.80, 0.42, 0.16, 0)
    for x in (-0.60, -0.20, 0.20, 0.60):
        p.caja(x, 0.212, 0.62, 0.38, 0.012, 0.12, 1)
        p.caja(x, 0.222, 0.68, 0.10, 0.010, 0.012, 2)
    p.caja(0, 0, 0.76, 1.86, 0.46, 0.03, 1)
    p.caja(0, 0.20, 0.585, 1.70, 0.008, 0.012, 3)
    p.caja(0, 0.20, 0.79, 1.80, 0.008, 0.010, 3)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_mesa_consola")


def lampara_arco():
    p = Pieza([MARMOL, METAL, LED_BLANCO, NEGRO, METAL_CL])
    p.caja(0, 0, 0.0, 0.46, 0.34, 0.22, 0)
    p.caja(0, 0, 0.22, 0.30, 0.22, 0.04, 3)
    cadena(p, [(0, 0, 0.26), (0.02, 0, 1.30), (0.24, 0, 2.00), (0.80, 0, 2.42), (1.40, 0, 2.30), (1.78, 0, 2.02)], 0.026, 0.018, 1, lados=8)
    for (x, z) in ((0.02, 1.30), (0.24, 2.00), (0.80, 2.42), (1.40, 2.30)):
        p.esfera(x, 0, z, 0.03, 4, lados=8, anillos=5)
    p.esfera(1.80, 0, 1.92, 0.34, 1, lados=16, anillos=9, achat=0.55)
    p.esfera(1.80, 0, 1.86, 0.30, 2, lados=14, anillos=8, achat=0.55)
    p.cil(1.80, 0, 1.70, 0.28, 0.28, 0.006, 2, lados=16)
    p.cil(1.80, 0, 2.06, 0.10, 0.04, 0.05, 3, lados=10)
    p.tubo((1.78, 0, 2.02), (1.80, 0, 2.06), 0.02, 0.02, 4)
    return p.objeto("deco_lampara_arco")


def estantes_flotantes():
    p = Pieza([BLANCO_MATE, GRIS_MODERNO, LED_BLANCO, VERDE, MADERA_CL, NEGRO, TERCIOPELO] + LIBRO)
    for (x, z, largo) in ((-0.55, 1.05, 1.10), (0.35, 1.55, 1.30), (-0.20, 2.05, 0.90)):
        p.caja(x, 0.11, z, largo, 0.22, 0.035, 0)
        p.caja(x, 0.02, z - 0.02, largo * 0.8, 0.04, 0.02, 1)
        p.caja(x, 0.16, z - 0.004, largo - 0.06, 0.006, 0.006, 2)
    xs = -1.05
    for k in range(9):
        w = 0.028 + 0.008 * (k % 3)
        h = 0.20 + 0.04 * ((k * 5) % 4)
        p.caja(xs + w / 2, 0.11, 1.085, w, 0.16, h, 7 + (k % 6))
        xs += w + 0.004
    p.cil(0.05, 0.11, 1.085, 0.06, 0.05, 0.10, 4)
    p.esfera(0.05, 0.11, 1.22, 0.06, 3, lados=8, anillos=5)
    p.caja(0.60, 0.11, 1.585, 0.24, 0.14, 0.18, 4)
    p.caja(0.28, 0.11, 1.585, 0.20, 0.14, 0.26, 5)
    p.cil(0.05, 0.11, 1.585, 0.05, 0.04, 0.08, 1)
    p.caja(-0.20, 0.11, 2.085, 0.30, 0.12, 0.12, 6)
    p.tubo((-0.02, 0.11, 2.085), (-0.02, 0.11, 2.30), 0.006, 0.006, 4, lados=4)
    p.esfera(-0.02, 0.11, 2.32, 0.04, 2, lados=6, anillos=4)
    return p.objeto("deco_estantes_flotantes")


def silla_capullo():
    p = Pieza([BLANCO_MATE, TERCIOPELO, METAL, LED_AZUL, GRIS_MODERNO])
    p.cil(0, 0, 0.0, 0.34, 0.32, 0.03, 2, lados=20)
    p.cil(0, 0, 0.03, 0.06, 0.05, 0.36, 2, lados=10)
    p.anillo(0, 0, 0.012, 0.32, 0.008, 3, seg=24, lados=4)
    p.cil(0, 0, 0.39, 0.26, 0.28, 0.05, 2, lados=16)
    p.cil(0, 0, 0.44, 0.34, 0.34, 0.10, 1, lados=20)                                 # asiento
    n = 15
    for k in range(n):                                                               # respaldo envolvente
        a = math.radians(160) + math.radians(220) * (k + 0.5) / n
        w = math.radians(220) / n * 0.50 * 1.05
        cx, cy = math.cos(a) * 0.36, math.sin(a) * 0.36
        p.caja_rot(cx, cy, 0.42, 0.06, w, 0.95 + 0.20 * math.sin((k / (n - 1)) * math.pi), a, 0)
        p.caja_rot(cx * 0.93, cy * 0.93, 0.50, 0.03, w, 0.70 + 0.16 * math.sin((k / (n - 1)) * math.pi), a, 1)
    p.cil(0, 0, 0.545, 0.30, 0.30, 0.03, 4, lados=20)
    return p.objeto("deco_silla_capullo")


def cama_moderna():
    p = Pieza([GRIS_MODERNO, BLANCO_MATE, TERCIOPELO, LED_BLANCO, NEGRO, TELA2, METAL])
    p.caja(0, 0, 0.0, 1.70, 2.20, 0.10, 4)
    p.caja(0, 0, 0.145, 1.90, 2.30, 0.03, 3)
    p.caja(0, 0, 0.10, 1.80, 2.26, 0.20, 0)
    p.caja(0, 0.02, 0.30, 1.70, 2.10, 0.22, 1)
    p.caja(0, 0.40, 0.52, 1.72, 1.34, 0.045, 2)
    for k in range(6):
        p.caja(0, -0.10 + k * 0.22, 0.565, 1.72, 0.03, 0.006, 5)
    p.caja(0, -0.34, 0.52, 1.72, 0.10, 0.05, 5)
    for x in (-0.44, 0.44):
        p.caja(x, -0.80, 0.52, 0.66, 0.36, 0.14, 1)
        p.caja(x, -0.80, 0.62, 0.60, 0.30, 0.04, 5)
    p.caja_rot(0.0, -0.60, 0.52, 0.50, 0.14, 0.30, 0.0, 2)
    p.caja(0, -1.16, 0.10, 1.90, 0.08, 1.30, 0)                                     # cabecero
    p.caja(0, -1.115, 0.40, 1.60, 0.010, 0.80, 3)
    p.caja(0, -1.115, 0.40, 1.50, 0.012, 0.03, 4)
    for s in (-1, 1):
        p.caja(s * 1.06, -0.70, 0.36, 0.34, 0.44, 0.06, 0)                           # mesitas volantes
        p.caja(s * 1.06, -0.70, 0.30, 0.30, 0.40, 0.006, 3)
        p.caja(s * 1.06, -0.48, 0.32, 0.30, 0.012, 0.09, 4)
        p.cil(s * 1.06, -0.78, 0.42, 0.05, 0.05, 0.02, 6)
        p.cil(s * 1.06, -0.78, 0.44, 0.02, 0.05, 0.12, 3)
    return p.objeto("deco_cama_moderna")


def escritorio_esquina():
    p = Pieza([BLANCO_MATE, NEGRO, METAL, PANTALLA, GRIS_MODERNO, LED_AZUL, MADERA_CL])
    p.caja(0, 0, 0.72, 1.60, 0.70, 0.04, 6)
    p.caja(0.45, 0.65, 0.72, 0.70, 0.60, 0.04, 6)
    p.caja(0, 0, 0.715, 1.60, 0.70, 0.005, 5)
    for (x, y) in ((-0.78, -0.30), (-0.78, 0.30), (0.78, -0.30), (0.10, 0.94), (0.78, 0.94)):
        p.tubo((x, y, 0.0), (x, y, 0.72), 0.020, 0.020, 2)
    p.caja(-0.55, 0.0, 0.0, 0.40, 0.60, 0.68, 0)
    for k in range(3):
        p.caja(-0.55, 0.305, 0.06 + k * 0.21, 0.36, 0.010, 0.18, 4)
        p.caja(-0.55, 0.312, 0.14 + k * 0.21, 0.12, 0.010, 0.012, 2)
    p.tubo((0.45, 0.30, 0.10), (0.45, 0.30, 0.68), 0.010, 0.010, 2, lados=4)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_escritorio_esquina")


# ============================== RUSTICO ==============================

def mesa_rustica():
    p = Pieza([MADERA, MADERA_OSC, HIERRO, CERAMICA, FUEGO, CREMA, VERDE])
    for k in range(5):
        p.caja(0, -0.34 + k * 0.17, 0.72, 2.00, 0.165, 0.07, 0 if k % 2 else 1)
    for x in (-0.60, 0.60):
        p.caja(x, 0, 0.66, 0.10, 0.90, 0.06, 1)
    for sx in (-0.80, 0.80):
        for s in (-1, 1):
            p.caja(sx, s * 0.34, 0.0, 0.10, 0.10, 0.72, 1)
            p.caja(sx, s * 0.34, 0.0, 0.12, 0.12, 0.05, 2)
        p.caja(sx, 0, 0.20, 0.06, 0.72, 0.08, 0)
    p.tubo((-0.80, -0.34, 0.24), (0.80, 0.34, 0.60), 0.02, 0.02, 2, lados=6)
    p.tubo((-0.80, 0.34, 0.24), (0.80, -0.34, 0.60), 0.02, 0.02, 2, lados=6)
    for (x, y) in ((-0.40, 0.10), (0.55, -0.20)):
        p.cil(x, y, 0.795, 0.020, 0.020, 0.004, 2)
    # (sin adornos incrustados: lo que se ponga encima lo pone el jugador)
    return p.objeto("deco_mesa_rustica")


def alacena():
    p = Pieza([MADERA, MADERA_OSC, VIDRIO, HIERRO, CERAMICA, CERAMICA_AZUL, CREMA])
    for sx in (-0.52, 0.52):
        for sy in (-0.20, 0.20):
            p.caja(sx, sy, 0.0, 0.10, 0.10, 0.10, 1)
    p.caja(0, 0, 0.10, 1.20, 0.50, 0.90, 0)
    p.caja(0, 0, 1.00, 1.28, 0.54, 0.05, 1)
    for x in (-0.30, 0.30):
        p.caja(x, 0.252, 0.14, 0.54, 0.014, 0.80, 1)
        p.caja(x, 0.262, 0.20, 0.42, 0.008, 0.68, 0)
        p.tubo((x - 0.19, 0.27, 0.20), (x + 0.19, 0.27, 0.80), 0.008, 0.008, 3, lados=4)
        p.tubo((x - 0.19, 0.27, 0.80), (x + 0.19, 0.27, 0.20), 0.008, 0.008, 3, lados=4)
    for x in (-0.06, 0.06):
        p.cil(x, 0.29, 0.56, 0.02, 0.02, 0.02, 3, lados=8)
    p.caja(0, -0.10, 1.05, 1.16, 0.30, 0.90, 0)
    p.caja(0, 0.06, 1.05, 1.16, 0.06, 0.90, 1)
    for x in (-0.28, 0.28):
        p.caja(x, 0.08, 1.10, 0.52, 0.02, 0.80, 2)
        p.caja(x, 0.096, 1.10, 0.56, 0.012, 0.03, 1)
    p.caja(0, 0.096, 1.10, 0.03, 0.012, 0.84, 1)
    p.caja(0, 0.096, 1.50, 1.20, 0.012, 0.03, 1)
    for z in (1.34, 1.70):
        p.caja(0, 0.0, z, 1.10, 0.28, 0.02, 0)
    for k in range(5):
        p.tubo((-0.42 + k * 0.21, 0.0, 1.35), (-0.42 + k * 0.21, 0.02, 1.35), 0.09, 0.09, 4 if k % 2 else 5, lados=14)
        p.tubo((-0.42 + k * 0.21, 0.01, 1.35), (-0.42 + k * 0.21, 0.024, 1.35), 0.05, 0.05, 6, lados=12)
    for k in range(4):
        p.cil(-0.34 + k * 0.22, 0.0, 1.72, 0.04, 0.05, 0.08, 5 if k % 2 else 4, lados=10)
    p.caja(0, -0.10, 1.95, 1.24, 0.34, 0.06, 1)
    p.caja(0, -0.10, 2.01, 1.30, 0.38, 0.03, 0)
    return p.objeto("deco_alacena")


def cama_rustica():
    p = Pieza([MADERA, MADERA_OSC, PAJA, PIEL, PIEL2, TELA_ROJA, CREMA])
    for sx in (-0.60, 0.60):
        for sy in (-1.10, 1.10):
            p.caja(sx, sy, 0.0, 0.14, 0.14, 0.95 if sy < 0 else 0.60, 1)
            p.esfera(sx, sy, 0.98 if sy < 0 else 0.63, 0.09, 1, lados=8, anillos=5)
    for sy in (-1.10, 1.10):
        p.tubo((-0.60, sy, 0.30), (0.60, sy, 0.30), 0.06, 0.06, 0)
    for sx in (-0.60, 0.60):
        p.tubo((sx, -1.10, 0.30), (sx, 1.10, 0.30), 0.06, 0.06, 0)
    for k in range(9):
        p.tubo((-0.60, -0.95 + k * 0.24, 0.34), (0.60, -0.95 + k * 0.24, 0.34), 0.03, 0.03, 1, lados=6)
    p.caja(0, 0, 0.36, 1.12, 2.10, 0.16, 2)
    for k in range(14):
        a = k * 1.7
        p.tubo((math.cos(a) * 0.5, math.sin(a) * 0.9, 0.52), (math.cos(a) * 0.5 + 0.15, math.sin(a) * 0.9 + 0.05, 0.53), 0.008, 0.005, 2, lados=3)
    p.caja(0, 0.10, 0.52, 1.14, 1.50, 0.05, 5)
    p.caja(0, 0.80, 0.545, 1.16, 0.34, 0.05, 6)
    p.caja_rot(0.10, -0.10, 0.575, 0.90, 1.20, 0.03, 0.10, 3)
    p.caja(0, -0.86, 0.52, 0.80, 0.36, 0.12, 6)
    p.caja(0, -0.86, 0.60, 0.74, 0.30, 0.05, 6)
    p.caja(0, -1.10, 0.62, 1.34, 0.10, 0.30, 1)
    for k in range(6):
        p.caja(-0.50 + k * 0.20, -1.10, 0.66, 0.12, 0.11, 0.24, 0)
    return p.objeto("deco_cama_rustica")


CATALOGO.extend([
    ("divan", divan, "Diván elegante", "elegante", "suelo", "interior"),
    ("aparador", aparador, "Aparador de mármol", "elegante", "suelo", "interior"),
    ("espejo_dorado", espejo_dorado, "Espejo de marco dorado", "elegante", "pared", "interior"),
    ("candelabro", candelabro, "Candelabro de pie", "elegante", "suelo", "interior"),
    ("arana", arana, "Lámpara de araña", "elegante", "techo", "interior"),
    ("silla_elegante", silla_elegante, "Silla tapizada", "elegante", "suelo", "interior"),
    ("mesa_comedor", mesa_comedor, "Mesa de comedor", "elegante", "suelo", "interior"),
    ("sofa_modular", sofa_modular, "Sofá modular", "moderno", "suelo", "interior"),
    ("mesa_consola", mesa_consola, "Consola moderna", "moderno", "suelo", "interior"),
    ("lampara_arco", lampara_arco, "Lámpara de arco", "moderno", "suelo", "interior"),
    ("estantes_flotantes", estantes_flotantes, "Estantes flotantes", "moderno", "pared", "interior"),
    ("silla_capullo", silla_capullo, "Silla capullo", "moderno", "suelo", "interior"),
    ("cama_moderna", cama_moderna, "Cama moderna", "moderno", "suelo", "interior"),
    ("escritorio_esquina", escritorio_esquina, "Escritorio en esquina", "moderno", "suelo", "interior"),
    ("mesa_rustica", mesa_rustica, "Mesa rústica", "rustico", "suelo", "ambos"),
    ("alacena", alacena, "Alacena rústica", "rustico", "suelo", "interior"),
    ("cama_rustica", cama_rustica, "Cama rústica", "rustico", "suelo", "interior"),
])
