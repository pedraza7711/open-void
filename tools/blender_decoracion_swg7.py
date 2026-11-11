# Cuarta tanda de piezas: OBJETOS PEQUENOS para poner sobre muebles -vajilla,
# escritorio, adornos, juegos, tecnologia de bolsillo, herramientas, plantas y
# luces de mesa-. Se carga con exec() desde blender_decoracion.py y reutiliza
# los materiales y ayudantes anteriores.
#
# Todas van sobre el suelo o sobre cualquier superficie (el servidor las
# apoya donde caiga su centro), asi que el origen es el centro de la huella a
# ras de la base y el frente mira a +Y, como en el resto. Medidas realistas en
# metros: un plato son 26 cm, un lapiz 17.

PAPEL = material("deco_papel", (0.90, 0.86, 0.72), 0.95)
PAPEL_VIEJO = material("deco_papel_viejo", (0.78, 0.68, 0.46), 1.0)
CERA = material("deco_cera", (0.94, 0.90, 0.78), 0.6)
MANZANA = material("deco_manzana", (0.70, 0.10, 0.08), 0.35)
LIMON = material("deco_limon", (0.90, 0.78, 0.12), 0.45)
NARANJA_FRUTA = material("deco_naranja_fruta", (0.90, 0.45, 0.08), 0.5)
PAN = material("deco_pan", (0.68, 0.42, 0.20), 0.9)
CAFE = material("deco_cafe", (0.16, 0.08, 0.04), 0.3)
TE = material("deco_te", (0.45, 0.22, 0.06), 0.25)
BOTELLA_VERDE = material("deco_botella_verde", (0.10, 0.30, 0.16), 0.15, 0.0, None, 0.0, 0.85)
LATON = material("deco_laton", (0.72, 0.55, 0.22), 0.35, 0.8)
PLATA = material("deco_plata", (0.72, 0.74, 0.78), 0.3, 0.9)
GOMA = material("deco_goma", (0.08, 0.08, 0.09), 0.9)
AZUL_LIBRO = material("deco_libro_azul", (0.10, 0.20, 0.42), 0.8)
ROJO_LIBRO = material("deco_libro_rojo", (0.52, 0.10, 0.10), 0.8)
VERDE_LIBRO = material("deco_libro_verde", (0.12, 0.34, 0.20), 0.8)
AMARILLO_LAPIZ = material("deco_lapiz", (0.92, 0.72, 0.08), 0.6)
GRAFITO = material("deco_grafito", (0.10, 0.10, 0.12), 0.6)
CRISTAL_BOLA = material("deco_cristal_bola", (0.55, 0.70, 0.95), 0.05, 0.0, (0.25, 0.40, 0.75), 0.8, 0.55)
PELOTA_ROJA = material("deco_pelota_roja", (0.80, 0.12, 0.10), 0.5)
PELOTA_BLANCA = material("deco_pelota_blanca", (0.92, 0.92, 0.90), 0.5)
PANTALLA_TABLETA = material("deco_pantalla_tableta", (0.05, 0.14, 0.24), 0.15, 0.0, (0.10, 0.40, 0.65), 1.2)
FLOR_ROJA = material("deco_flor_roja", (0.78, 0.12, 0.16), 0.8)


def torno(p, perfil, mi, lados=16):
    """Pieza de revolucion a partir de un perfil [(radio, altura), ...]."""
    for (r0, z0), (r1, z1) in zip(perfil, perfil[1:]):
        if z1 - z0 > 1e-5:
            p.cil(0, 0, z0, r0, r1, z1 - z0, mi, lados=lados)


def recipiente(p, r, h, mat_cuerpo, mat_borde, mat_interior, lados=18, base=None, hombro=None):
    """Vaso/taza abierto: paredes, labio y un fondo hundido que se lee hueco."""
    base = r * 0.8 if base is None else base
    p.cil(0, 0, 0.0, base, r, h - 0.012, mat_cuerpo, lados=lados)
    p.anillo(0, 0, h - 0.006, r * 0.98, 0.0055, mat_borde, seg=lados, lados=4)
    p.cil(0, 0, h - 0.020, r * 0.90, r * 0.90, 0.005, mat_interior, lados=lados)


# ============================== VAJILLA ==============================

def plato():
    p = Pieza([CERAMICA, CERAMICA_AZUL])
    p.cil(0, 0, 0.0, 0.070, 0.070, 0.004, 0, lados=24)
    p.cil(0, 0, 0.004, 0.105, 0.125, 0.014, 0, lados=24)
    p.anillo(0, 0, 0.018, 0.124, 0.004, 1, seg=24, lados=4)
    p.cil(0, 0, 0.005, 0.075, 0.075, 0.003, 0, lados=24)
    return p.objeto("deco_plato")


def cuenco():
    p = Pieza([CERAMICA, CERAMICA_AZUL, CAFE])
    torno(p, [(0.045, 0.0), (0.050, 0.010), (0.085, 0.045), (0.105, 0.075)], 0, 20)
    p.anillo(0, 0, 0.074, 0.104, 0.004, 1, seg=20, lados=4)
    p.cil(0, 0, 0.060, 0.09, 0.09, 0.003, 2, lados=20)
    return p.objeto("deco_cuenco")


def taza():
    p = Pieza([CERAMICA, CERAMICA_AZUL, CAFE])
    recipiente(p, 0.042, 0.090, 0, 1, 2, base=0.036)
    p.anillo(0.045, 0.0, 0.048, 0.024, 0.006, 0, seg=14, plano="xz", lados=5)
    return p.objeto("deco_taza")


def vaso():
    p = Pieza([VIDRIO, AGUA])
    p.cil(0, 0, 0.0, 0.028, 0.038, 0.115, 0, lados=16)
    p.cil(0, 0, 0.006, 0.030, 0.036, 0.075, 1, lados=16)
    p.anillo(0, 0, 0.114, 0.038, 0.003, 0, seg=16, lados=4)
    return p.objeto("deco_vaso")


def botella():
    p = Pieza([BOTELLA_VERDE, PAPEL, METAL_CL])
    torno(p, [(0.040, 0.0), (0.040, 0.16), (0.030, 0.19), (0.013, 0.235), (0.013, 0.30)], 0, 14)
    p.cil(0, 0, 0.30, 0.016, 0.016, 0.012, 2, lados=10)
    p.cil(0, 0, 0.055, 0.0405, 0.0405, 0.070, 1, lados=14)
    return p.objeto("deco_botella")


def copa():
    p = Pieza([CRISTAL_TALLADO, VINO])
    p.cil(0, 0, 0.0, 0.040, 0.040, 0.006, 0, lados=16)
    p.tubo((0, 0, 0.006), (0, 0, 0.085), 0.006, 0.006, 0, lados=8)
    torno(p, [(0.012, 0.085), (0.038, 0.115), (0.043, 0.155), (0.036, 0.175)], 0, 16)
    p.cil(0, 0, 0.100, 0.034, 0.038, 0.030, 1, lados=16)
    return p.objeto("deco_copa")


def jarra():
    p = Pieza([CERAMICA_AZUL, CERAMICA, AGUA])
    torno(p, [(0.055, 0.0), (0.070, 0.06), (0.062, 0.17), (0.052, 0.20)], 0, 18)
    p.anillo(0, 0, 0.199, 0.052, 0.005, 1, seg=18, lados=4)
    p.anillo(0.070, 0.0, 0.10, 0.045, 0.008, 0, seg=14, plano="xz", lados=5)
    p.cil(0, 0, 0.185, 0.045, 0.045, 0.004, 2, lados=16)
    return p.objeto("deco_jarra")


def tetera():
    p = Pieza([CERAMICA_AZUL, CERAMICA, PLATA])
    p.esfera(0, 0, 0.090, 0.090, 0, lados=16, anillos=8, achat=0.78)
    p.cil(0, 0, 0.0, 0.060, 0.070, 0.020, 0, lados=16)
    p.cil(0, 0, 0.155, 0.048, 0.030, 0.026, 1, lados=14)
    p.esfera(0, 0, 0.190, 0.014, 2, lados=8, anillos=5)
    p.tubo((0.07, 0, 0.06), (0.15, 0, 0.13), 0.020, 0.010, 0, lados=8)
    p.anillo(-0.085, 0, 0.100, 0.055, 0.008, 0, seg=14, plano="xz", lados=5)
    return p.objeto("deco_tetera")


def cubiertos():
    p = Pieza([PLATA, MADERA])
    # cuchillo, tenedor y cuchara en fila, mirando a +Y
    p.caja(-0.045, 0.02, 0.0, 0.016, 0.075, 0.003, 0)
    p.caja(-0.045, -0.06, 0.0, 0.014, 0.085, 0.006, 1)
    p.caja(0.0, -0.05, 0.0, 0.012, 0.100, 0.003, 0)
    for k in range(4):
        p.caja(-0.0075 + k * 0.005, 0.03, 0.0, 0.0025, 0.06, 0.003, 0)
    p.caja(0.0, 0.03, 0.0, 0.016, 0.014, 0.003, 0)
    p.cil(0.045, 0.05, 0.0, 0.020, 0.020, 0.003, 0, lados=10)
    p.caja(0.045, -0.06, 0.0, 0.010, 0.100, 0.003, 0)
    return p.objeto("deco_cubiertos")


def bandeja():
    p = Pieza([LATON, MADERA_CL])
    p.caja(0, 0, 0.0, 0.42, 0.28, 0.008, 1)
    for (x, y, sx, sy) in ((0, 0.135, 0.42, 0.012), (0, -0.135, 0.42, 0.012), (0.205, 0, 0.012, 0.28), (-0.205, 0, 0.012, 0.28)):
        p.caja(x, y, 0.008, sx, sy, 0.024, 0)
    p.caja(0.0, 0.146, 0.010, 0.10, 0.012, 0.014, 0)
    p.caja(0.0, -0.146, 0.010, 0.10, 0.012, 0.014, 0)
    return p.objeto("deco_bandeja")


def manzana():
    p = Pieza([MANZANA, MADERA, VERDE])
    p.esfera(0, 0, 0.036, 0.036, 0, lados=14, anillos=8, achat=0.92)
    p.tubo((0, 0, 0.066), (0.003, 0, 0.086), 0.002, 0.002, 1, lados=5)
    p.lamina((0.003, 0, 0.078), (1, 0.2, 0.3), 0.020, 0.030, 0.002, 2, punta=0.3)
    return p.objeto("deco_manzana")


def frutero():
    p = Pieza([CERAMICA_AZUL, MANZANA, LIMON, NARANJA_FRUTA, VERDE])
    torno(p, [(0.05, 0.0), (0.07, 0.012), (0.115, 0.055), (0.135, 0.075)], 0, 20)
    p.anillo(0, 0, 0.074, 0.134, 0.005, 0, seg=20, lados=4)
    for (x, y, z, r, mi) in ((-0.05, 0.03, 0.098, 0.036, 1), (0.05, 0.02, 0.098, 0.036, 3), (0.0, -0.05, 0.096, 0.030, 2),
                             (0.0, 0.05, 0.128, 0.034, 1), (-0.03, -0.01, 0.135, 0.032, 3)):
        p.esfera(x, y, z, r, mi, lados=10, anillos=6)
    p.caja_rot(0.06, -0.04, 0.128, 0.05, 0.016, 0.03, 0.6, 2)
    return p.objeto("deco_frutero")


def pan():
    p = Pieza([PAN, PAPEL_VIEJO])
    p.esfera(0, 0, 0.030, 0.090, 0, lados=14, anillos=7, achat=0.42)
    p.esfera(0, 0, 0.030, 0.062, 0, lados=12, anillos=6, achat=0.62)
    for k in range(3):
        p.caja_rot(-0.04 + k * 0.04, 0.0, 0.052, 0.006, 0.05, 0.004, 0.8, 1)
    return p.objeto("deco_pan")


def salero():
    p = Pieza([CRISTAL_TALLADO, PLATA])
    p.cil(0, 0, 0.0, 0.020, 0.018, 0.055, 0, lados=10)
    p.cil(0, 0, 0.055, 0.019, 0.017, 0.014, 1, lados=10)
    p.esfera(0, 0, 0.072, 0.017, 1, lados=10, anillos=5, achat=0.5)
    return p.objeto("deco_salero")


# ============================== ESCRITORIO ==============================

def lapiz():
    p = Pieza([AMARILLO_LAPIZ, MADERA_CL, GRAFITO, ROJO])
    p.tubo((-0.080, 0, 0.004), (0.070, 0, 0.004), 0.004, 0.004, 0, lados=6)
    p.tubo((0.070, 0, 0.004), (0.088, 0, 0.004), 0.004, 0.0015, 1, lados=6)
    p.tubo((0.088, 0, 0.004), (0.094, 0, 0.004), 0.0015, 0.0006, 2, lados=6)
    p.tubo((-0.092, 0, 0.004), (-0.080, 0, 0.004), 0.0042, 0.0042, 3, lados=6)
    return p.objeto("deco_lapiz")


def boligrafo():
    p = Pieza([AZUL_LIBRO, PLATA, NEGRO])
    p.tubo((-0.070, 0, 0.006), (0.050, 0, 0.006), 0.006, 0.005, 0, lados=8)
    p.tubo((0.050, 0, 0.006), (0.078, 0, 0.006), 0.005, 0.0015, 1, lados=8)
    p.tubo((-0.070, 0, 0.006), (-0.078, 0, 0.006), 0.006, 0.0035, 2, lados=8)
    p.caja(-0.040, 0.008, 0.008, 0.050, 0.0025, 0.008, 1)
    return p.objeto("deco_boligrafo")


def libro():
    p = Pieza([ROJO_LIBRO, PAPEL, DORADO])
    p.caja(0, 0, 0.0, 0.17, 0.24, 0.032, 1)
    p.caja(0, -0.004, 0.0, 0.172, 0.236, 0.0025, 0)
    p.caja(0, -0.004, 0.0295, 0.172, 0.236, 0.0025, 0)
    p.caja(-0.0835, 0.0, 0.0, 0.006, 0.24, 0.032, 0)
    p.caja(0.02, 0.05, 0.0325, 0.08, 0.05, 0.001, 2)
    p.caja(0.02, 0.05, 0.0325, 0.10, 0.004, 0.001, 2)
    return p.objeto("deco_libro")


def pila_libros():
    p = Pieza([ROJO_LIBRO, PAPEL, AZUL_LIBRO, VERDE_LIBRO, DORADO])
    z = 0.0
    for (sx, sy, sz, mi, giro) in ((0.19, 0.27, 0.040, 2, 0.05), (0.17, 0.24, 0.032, 0, -0.08), (0.15, 0.22, 0.026, 3, 0.10), (0.14, 0.20, 0.022, 0, -0.03)):
        p.caja_rot(0, 0, z, sx, sy, sz, giro, mi)
        p.caja_rot(0.004, 0, z + 0.003, sx - 0.010, sy - 0.006, sz - 0.006, giro, 1)
        z += sz
    p.caja_rot(0.0, 0.0, z, 0.10, 0.03, 0.002, 0.2, 4)
    return p.objeto("deco_pila_libros")


def cuaderno():
    p = Pieza([AZUL_LIBRO, PAPEL, PLATA])
    p.caja(0, 0, 0.0, 0.15, 0.21, 0.012, 1)
    p.caja(0, 0, 0.0, 0.155, 0.215, 0.002, 0)
    p.caja(0, 0, 0.010, 0.155, 0.215, 0.002, 0)
    for k in range(9):
        p.tubo((-0.074, -0.090 + k * 0.022, 0.006), (-0.074, -0.083 + k * 0.022, 0.006), 0.004, 0.004, 2, lados=5)
    p.caja(0.010, 0.02, 0.0125, 0.10, 0.14, 0.001, 1)
    return p.objeto("deco_cuaderno")


def pergamino():
    p = Pieza([PAPEL_VIEJO, MADERA, ROJO])
    p.tubo((-0.11, 0, 0.022), (0.11, 0, 0.022), 0.020, 0.020, 0, lados=12)
    p.caja(0.0, 0.0, 0.004, 0.20, 0.14, 0.0012, 0)
    p.tubo((-0.115, 0, 0.022), (-0.135, 0, 0.022), 0.008, 0.008, 1, lados=8)
    p.tubo((0.115, 0, 0.022), (0.135, 0, 0.022), 0.008, 0.008, 1, lados=8)
    p.tubo((-0.02, 0.0, 0.043), (0.02, 0.0, 0.043), 0.005, 0.005, 2, lados=6)
    p.esfera(0.0, 0.0, 0.040, 0.014, 2, lados=8, anillos=5, achat=0.4)
    return p.objeto("deco_pergamino")


def portalapices():
    p = Pieza([METAL, AMARILLO_LAPIZ, ROJO, AZUL_LIBRO, PLATA])
    p.cil(0, 0, 0.0, 0.042, 0.042, 0.095, 0, lados=14)
    for k in range(5):
        a = 2 * math.pi * k / 5
        x, y = math.cos(a) * 0.014, math.sin(a) * 0.014
        p.tubo((x, y, 0.06), (x * 2.2, y * 2.2, 0.170 + 0.008 * (k % 2)), 0.004, 0.004, (1, 2, 3, 1, 4)[k], lados=6)
    return p.objeto("deco_portalapices")


def tintero():
    p = Pieza([NEGRO, VIDRIO, PAPEL, METAL_CL])
    p.caja(0, 0, 0.0, 0.070, 0.070, 0.030, 1)
    p.cil(0, 0, 0.030, 0.026, 0.026, 0.004, 0, lados=12)
    p.tubo((0.0, 0.0, 0.034), (0.070, -0.010, 0.190), 0.003, 0.002, 2, lados=6)
    p.lamina((0.060, -0.008, 0.160), (0.05, -0.01, 0.6), 0.030, 0.100, 0.002, 2, punta=0.25)
    p.lamina((0.060, -0.008, 0.160), (0.05, -0.01, 0.6), 0.008, 0.120, 0.003, 3, punta=0.15)
    return p.objeto("deco_tintero")


def lupa():
    p = Pieza([LATON, VIDRIO, MADERA_OSC])
    p.anillo(0, 0, 0.012, 0.045, 0.004, 0, seg=20, plano="xz", lados=4)
    p.cil(0, 0, 0.012, 0.043, 0.043, 0.002, 1, lados=18)
    p.tubo((0, -0.045, 0.012), (0, -0.085, 0.012), 0.006, 0.010, 2, lados=8)
    p.tubo((0, -0.085, 0.012), (0, -0.140, 0.012), 0.012, 0.011, 2, lados=8)
    return p.objeto("deco_lupa")


def reloj_despertador():
    p = Pieza([LATON, BLANCO, NEGRO, ROJO])
    zc = 0.062
    p.tubo((0, -0.020, zc), (0, 0.020, zc), 0.054, 0.054, 0, lados=20)
    p.tubo((0, 0.020, zc), (0, 0.0215, zc), 0.049, 0.049, 1, lados=20)
    for k in range(12):
        a = 2 * math.pi * k / 12
        largo = 0.008 if k % 3 == 0 else 0.004
        p.caja_rot(math.sin(a) * 0.040, 0.0222, zc + math.cos(a) * 0.040 - largo / 2, 0.003, 0.001, largo, 0.0, 2)
    p.caja(0.006, 0.0225, zc, 0.004, 0.001, 0.034, 2)                # minutero
    p.caja(-0.007, 0.0225, zc - 0.002, 0.005, 0.001, 0.022, 3)      # segunda aguja
    p.esfera(0, 0.0228, zc, 0.004, 2, lados=6, anillos=4)
    for s in (-1, 1):
        p.esfera(s * 0.034, 0.0, zc + 0.052, 0.016, 0, lados=10, anillos=6, achat=0.6)
        p.tubo((s * 0.030, 0.0, zc - 0.040), (s * 0.046, 0.0, 0.0), 0.004, 0.005, 0, lados=6)
    p.tubo((0.0, 0.0, zc + 0.054), (0.0, 0.0, zc + 0.078), 0.003, 0.003, 0, lados=6)
    p.esfera(0.0, 0.0, zc + 0.082, 0.006, 0, lados=6, anillos=4)
    return p.objeto("deco_reloj_despertador")


def tableta():
    p = Pieza([METAL, PANTALLA_TABLETA, LED_AZUL])
    p.caja_rot(0, 0, 0.0, 0.20, 0.14, 0.008, 0.0, 0)
    p.caja_rot(0, 0, 0.0082, 0.184, 0.124, 0.001, 0.0, 1)
    p.caja(0, 0.045, 0.0092, 0.10, 0.006, 0.001, 2)
    p.caja(-0.02, 0.0, 0.0092, 0.06, 0.03, 0.001, 2)
    return p.objeto("deco_tableta")


# ============================== ADORNOS ==============================

def cenicero():
    p = Pieza([CRISTAL_TALLADO, GRIS_PIEDRA])
    p.cil(0, 0, 0.0, 0.060, 0.070, 0.022, 0, lados=16)
    p.cil(0, 0, 0.014, 0.050, 0.050, 0.0102, 1, lados=16)
    for a in (0.4, 2.5, 4.6):
        p.caja_rot(math.cos(a) * 0.066, math.sin(a) * 0.066, 0.016, 0.016, 0.014, 0.010, a, 1)
    return p.objeto("deco_cenicero")


def vela():
    p = Pieza([LATON, CERA, FUEGO, NEGRO])
    p.cil(0, 0, 0.0, 0.040, 0.045, 0.012, 0, lados=14)
    p.anillo(0, 0, 0.012, 0.040, 0.004, 0, seg=14, lados=4)
    p.cil(0, 0, 0.012, 0.024, 0.022, 0.110, 1, lados=12)
    p.tubo((0, 0, 0.122), (0, 0, 0.132), 0.0015, 0.0015, 3, lados=4)
    p.esfera(0, 0, 0.144, 0.011, 2, lados=8, anillos=5, achat=1.7)
    return p.objeto("deco_vela")


def candelabro_mesa():
    p = Pieza([LATON, CERA, FUEGO])
    p.cil(0, 0, 0.0, 0.060, 0.050, 0.012, 0, lados=14)
    p.tubo((0, 0, 0.012), (0, 0, 0.180), 0.012, 0.008, 0, lados=8)
    p.tubo((0, 0, 0.100), (-0.11, 0, 0.170), 0.008, 0.006, 0, lados=6)
    p.tubo((0, 0, 0.100), (0.11, 0, 0.170), 0.008, 0.006, 0, lados=6)
    for (x, z) in ((-0.11, 0.170), (0.0, 0.180), (0.11, 0.170)):
        p.cil(x, 0, z, 0.020, 0.016, 0.010, 0, lados=10)
        p.cil(x, 0, z + 0.010, 0.010, 0.010, 0.070, 1, lados=8)
        p.esfera(x, 0, z + 0.092, 0.008, 2, lados=6, anillos=4, achat=1.6)
    return p.objeto("deco_candelabro_mesa")


def jarron():
    p = Pieza([CERAMICA_AZUL, DORADO])
    torno(p, [(0.050, 0.0), (0.085, 0.07), (0.090, 0.15), (0.060, 0.24), (0.032, 0.29), (0.040, 0.32)], 0, 18)
    p.anillo(0, 0, 0.319, 0.040, 0.005, 1, seg=18, lados=4)
    p.anillo(0, 0, 0.13, 0.089, 0.004, 1, seg=18, lados=4)
    p.anillo(0, 0, 0.17, 0.086, 0.004, 1, seg=18, lados=4)
    return p.objeto("deco_jarron")


def florero():
    p = Pieza([VIDRIO, VERDE, FLOR_ROJA, FLOR_AMARILLA, AGUA])
    torno(p, [(0.035, 0.0), (0.050, 0.05), (0.040, 0.12), (0.045, 0.16)], 0, 14)
    p.cil(0, 0, 0.005, 0.040, 0.043, 0.100, 4, lados=14)
    flores = ((-0.05, 0.02, 0.32, 2), (0.05, -0.02, 0.36, 3), (0.0, 0.05, 0.30, 2), (0.02, -0.05, 0.28, 3), (-0.04, -0.04, 0.34, 3))
    for (x, y, z, mi) in flores:
        p.tubo((x * 0.2, y * 0.2, 0.10), (x, y, z), 0.003, 0.003, 1, lados=5)
        p.esfera(x, y, z + 0.012, 0.022, mi, lados=8, anillos=5, achat=0.7)
        p.esfera(x, y, z + 0.018, 0.008, 3 if mi == 2 else 2, lados=6, anillos=4)
    for a in (0.7, 2.4, 4.2):
        p.lamina((math.cos(a) * 0.01, math.sin(a) * 0.01, 0.14), (math.cos(a), math.sin(a), 0.6), 0.030, 0.10, 0.002, 1, punta=0.3)
    return p.objeto("deco_florero")


def estatuilla_ave():
    p = Pieza([CERAMICA, GRIS_PIEDRA, DORADO])
    p.caja(0, 0, 0.0, 0.070, 0.045, 0.012, 1)
    p.esfera(0, 0, 0.055, 0.036, 0, lados=12, anillos=7, achat=0.95)
    p.esfera(0, 0.030, 0.095, 0.018, 0, lados=10, anillos=6)
    p.tubo((0, 0.044, 0.096), (0, 0.062, 0.092), 0.007, 0.001, 2, lados=6)
    p.lamina((0, -0.028, 0.050), (0, -1, 0.35), 0.030, 0.062, 0.006, 0, punta=0.4)
    p.tubo((-0.010, 0.0, 0.020), (-0.010, 0.0, 0.012), 0.003, 0.003, 2, lados=5)
    p.tubo((0.010, 0.0, 0.020), (0.010, 0.0, 0.012), 0.003, 0.003, 2, lados=5)
    return p.objeto("deco_estatuilla_ave")


def calavera_pequena():
    p = Pieza([HUESO, NEGRO, HUESO_OSC])
    p.esfera(0, 0, 0.062, 0.046, 0, lados=12, anillos=7, achat=0.95)
    p.caja(0, 0.014, 0.014, 0.046, 0.040, 0.030, 0)
    p.esfera(-0.018, 0.037, 0.070, 0.011, 1, lados=8, anillos=5, achat=1.2)
    p.esfera(0.018, 0.037, 0.070, 0.011, 1, lados=8, anillos=5, achat=1.2)
    p.caja_rot(0.0, 0.047, 0.050, 0.008, 0.006, 0.012, 0.0, 1)
    for k in range(5):
        p.caja(-0.016 + k * 0.008, 0.030, 0.014, 0.005, 0.010, 0.014, 2)
    return p.objeto("deco_calavera_pequena")


def portarretratos():
    p = Pieza([MADERA_OSC, PAPEL, AZUL_LIBRO, VERDE])
    p.caja_rot(0, 0, 0.0, 0.15, 0.012, 0.19, 0.0, 0)
    p.caja(0, 0.0066, 0.014, 0.115, 0.002, 0.160, 1)
    p.caja(0, 0.008, 0.014, 0.115, 0.001, 0.090, 2)
    p.caja(0, 0.008, 0.014, 0.115, 0.001, 0.030, 3)
    p.esfera(0, 0.008, 0.110, 0.018, 1, lados=8, anillos=5)
    p.hexa([(-0.03, -0.006, 0.0), (0.03, -0.006, 0.0), (0.03, -0.075, 0.0), (-0.03, -0.075, 0.0),
            (-0.03, -0.004, 0.14), (0.03, -0.004, 0.14), (0.03, -0.010, 0.14), (-0.03, -0.010, 0.14)], 0)
    return p.objeto("deco_portarretratos")


def caja_joyas():
    p = Pieza([MADERA_OSC, ORO_VIEJO, TERCIOPELO, CRISTAL_BOLA])
    p.caja(0, 0, 0.0, 0.16, 0.11, 0.055, 0)
    p.caja(0, 0, 0.055, 0.164, 0.114, 0.012, 0)
    p.caja(0, 0.058, 0.030, 0.030, 0.004, 0.024, 1)
    for (x, z) in ((-0.076, 0.0), (0.076, 0.0)):
        p.caja(x, 0.0, 0.055, 0.008, 0.02, 0.014, 1)
    p.esfera(0, 0, 0.076, 0.010, 3, lados=8, anillos=5)
    p.caja(0, 0, 0.067, 0.14, 0.09, 0.001, 2)
    return p.objeto("deco_caja_joyas")


def bola_cristal():
    p = Pieza([DORADO, CRISTAL_BOLA, NEGRO])
    p.cil(0, 0, 0.0, 0.050, 0.040, 0.016, 0, lados=14)
    p.anillo(0, 0, 0.016, 0.042, 0.006, 0, seg=14, lados=4)
    p.esfera(0, 0, 0.083, 0.062, 1, lados=16, anillos=9)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.004), (math.cos(a) * 0.036, math.sin(a) * 0.036, 0.030), 0.006, 0.004, 0, lados=5)
    return p.objeto("deco_bola_cristal")


def globo_pequeno():
    p = Pieza([MADERA_OSC, AZUL_LIBRO, VERDE, DORADO])
    p.cil(0, 0, 0.0, 0.060, 0.050, 0.014, 0, lados=14)
    p.tubo((0, 0, 0.014), (0, 0, 0.055), 0.008, 0.008, 3, lados=6)
    p.esfera(0, 0, 0.115, 0.062, 1, lados=16, anillos=9)
    for (x, y, z, r) in ((0.030, 0.030, 0.150, 0.026), (-0.035, 0.010, 0.120, 0.030), (0.0, -0.045, 0.100, 0.024)):
        p.esfera(x, y, z, r, 2, lados=8, anillos=5, achat=0.6)
    p.anillo(0, 0, 0.115, 0.066, 0.004, 3, seg=20, plano="yz", lados=4)
    return p.objeto("deco_globo_pequeno")


def brujula():
    p = Pieza([LATON, VIDRIO, BLANCO, ROJO])
    p.cil(0, 0, 0.0, 0.048, 0.048, 0.016, 0, lados=20)
    p.cil(0, 0, 0.014, 0.042, 0.042, 0.003, 2, lados=20)
    p.cil(0, 0, 0.017, 0.042, 0.042, 0.002, 1, lados=20)
    p.lamina((0, 0, 0.0195), (0, 1, 0), 0.010, 0.036, 0.002, 3, punta=0.1)
    p.lamina((0, 0, 0.0195), (0, -1, 0), 0.010, 0.036, 0.002, 0, punta=0.1)
    p.tubo((0, 0.048, 0.010), (0, 0.062, 0.010), 0.006, 0.006, 0, lados=6)
    return p.objeto("deco_brujula")


def reloj_arena():
    p = Pieza([MADERA_OSC, VIDRIO, ARENA])
    for z in (0.0, 0.116):
        p.cil(0, 0, z, 0.042, 0.042, 0.010, 0, lados=12)
    for a in (0.3, 1.9, 3.5, 5.1):
        p.tubo((math.cos(a) * 0.034, math.sin(a) * 0.034, 0.010), (math.cos(a) * 0.034, math.sin(a) * 0.034, 0.116), 0.004, 0.004, 0, lados=5)
    p.cil(0, 0, 0.010, 0.036, 0.006, 0.052, 1, lados=12)
    p.cil(0, 0, 0.062, 0.006, 0.036, 0.054, 1, lados=12)
    p.cil(0, 0, 0.011, 0.028, 0.006, 0.026, 2, lados=12)
    p.cil(0, 0, 0.088, 0.004, 0.018, 0.020, 2, lados=12)
    return p.objeto("deco_reloj_arena")


# ============================== JUEGOS ==============================

def pelota():
    p = Pieza([PELOTA_ROJA, PELOTA_BLANCA])
    p.esfera(0, 0, 0.055, 0.055, 0, lados=16, anillos=9)
    p.anillo(0, 0, 0.055, 0.0555, 0.003, 1, seg=20, plano="xz", lados=4)
    p.anillo(0, 0, 0.055, 0.0555, 0.003, 1, seg=20, plano="yz", lados=4)
    return p.objeto("deco_pelota")


def pelota_playa():
    """Pelota de gajos de colores: seis husos que van de polo a polo."""
    p = Pieza([ROJO, BLANCO, AMARILLO, AZUL_LIBRO])
    R, cz, gajos, anillos, sub = 0.11, 0.11, 6, 9, 3
    lados = gajos * sub
    b = len(p.v)
    p.v.append((0, 0, cz + R))
    for i in range(1, anillos):
        fi = math.pi * i / anillos
        for k in range(lados):
            a = 2 * math.pi * k / lados
            p.v.append((math.sin(fi) * math.cos(a) * R, math.sin(fi) * math.sin(a) * R, cz + math.cos(fi) * R))
    p.v.append((0, 0, cz - R))
    n, s_ = b, len(p.v) - 1
    orden = (0, 1, 2, 3, 0, 1)
    for k in range(lados):
        k2 = (k + 1) % lados
        mi = orden[(k // sub) % 6]
        p.f.append(([n, b + 1 + k2, b + 1 + k], mi))
        for i in range(anillos - 2):
            r0 = b + 1 + i * lados
            r1 = r0 + lados
            p.f.append(([r0 + k, r0 + k2, r1 + k2, r1 + k], mi))
        ult = b + 1 + (anillos - 2) * lados
        p.f.append(([ult + k, ult + k2, s_], mi))
    p.cil(0, 0, cz + R - 0.002, 0.012, 0.012, 0.006, 1, lados=8)
    return p.objeto("deco_pelota_playa")


def dado():
    p = Pieza([BLANCO_MATE, NEGRO])
    p.caja_rot(0, 0, 0.0, 0.030, 0.030, 0.030, 0.4, 0)
    c, s = math.cos(0.4), math.sin(0.4)
    for (u, v) in ((0.0, 0.0),):
        p.esfera(u * c - v * s, u * s + v * c, 0.0302, 0.0035, 1, lados=6, anillos=4, achat=0.4)
    for (u, v) in ((-0.008, -0.008), (0.008, 0.008), (-0.008, 0.008), (0.008, -0.008)):
        p.esfera(0.0 + u * c - v * s, 0.0 + u * s + v * c, 0.0302, 0.0030, 1, lados=6, anillos=4, achat=0.4)
    return p.objeto("deco_dado")


def cartas():
    p = Pieza([BLANCO_MATE, ROJO, NEGRO])
    for k in range(5):
        p.caja_rot(k * 0.004, 0.0, k * 0.0012, 0.062, 0.090, 0.0012, 0.35 - k * 0.16, 0 if k % 2 else 0)
    p.caja_rot(0.016, 0.0, 0.0062, 0.030, 0.050, 0.0006, 0.12, 1)
    p.esfera(0.016, 0.0, 0.0072, 0.010, 1, lados=8, anillos=5, achat=0.2)
    return p.objeto("deco_cartas")


def tablero_ajedrez():
    p = Pieza([MADERA_OSC, MADERA_CL, MADERA, MARMOL])
    p.caja(0, 0, 0.0, 0.40, 0.40, 0.020, 0)
    for i in range(8):
        for j in range(8):
            if (i + j) % 2 == 0:
                p.caja(-0.175 + i * 0.05, -0.175 + j * 0.05, 0.020, 0.050, 0.050, 0.002, 1)
            else:
                p.caja(-0.175 + i * 0.05, -0.175 + j * 0.05, 0.020, 0.050, 0.050, 0.002, 2)
    return p.objeto("deco_tablero_ajedrez")


def peones_ajedrez():
    p = Pieza([MARMOL, NEGRO])
    for k, (x, y, mi) in enumerate(((-0.05, -0.02, 0), (0.0, 0.03, 1), (0.05, -0.02, 0))):
        p.cil(x, y, 0.0, 0.016, 0.014, 0.008, mi, lados=10)
        p.cil(x, y, 0.008, 0.011, 0.007, 0.030, mi, lados=10)
        p.cil(x, y, 0.038, 0.011, 0.011, 0.004, mi, lados=10)
        p.esfera(x, y, 0.052, 0.012, mi, lados=10, anillos=6)
    return p.objeto("deco_peones_ajedrez")


def peonza():
    p = Pieza([ROJO, AMARILLO, MADERA])
    p.tubo((0, 0, 0.0), (0, 0, 0.012), 0.001, 0.005, 2, lados=6)
    p.cil(0, 0, 0.012, 0.005, 0.034, 0.030, 0, lados=12)
    p.cil(0, 0, 0.042, 0.034, 0.034, 0.010, 1, lados=12)
    p.cil(0, 0, 0.052, 0.034, 0.010, 0.014, 0, lados=12)
    p.tubo((0, 0, 0.066), (0, 0, 0.088), 0.005, 0.004, 2, lados=6)
    return p.objeto("deco_peonza")


def cubo_puzzle():
    p = Pieza([NEGRO, ROJO, AZUL_LIBRO, VERDE, AMARILLO, BLANCO])
    p.caja_rot(0, 0, 0.0, 0.057, 0.057, 0.057, 0.5, 0)
    c, s = math.cos(0.5), math.sin(0.5)
    for i in range(3):
        for j in range(3):
            u, v = (i - 1) * 0.018, (j - 1) * 0.018
            p.caja_rot(u * c - v * s, u * s + v * c, 0.0570, 0.016, 0.016, 0.001, 0.5, (1, 2, 3, 4, 5, 1, 2, 3, 4)[i * 3 + j] )
    return p.objeto("deco_cubo_puzzle")


# ============================== TECNOLOGIA DE BOLSILLO ==============================

def comunicador():
    p = Pieza([GRIS_MODERNO, NEGRO, LUZ_VERDE, PANTALLA])
    p.caja(0, 0, 0.0, 0.052, 0.024, 0.120, 0)
    p.caja(0, 0.0125, 0.070, 0.038, 0.001, 0.034, 3)
    p.caja(0, 0.0125, 0.040, 0.030, 0.001, 0.022, 1)
    for k in range(3):
        p.caja(-0.010 + k * 0.010, 0.0130, 0.046, 0.006, 0.001, 0.006, 1)
    p.tubo((0.018, 0, 0.120), (0.018, 0, 0.190), 0.004, 0.0025, 1, lados=6)
    p.esfera(0.018, 0, 0.192, 0.005, 2, lados=6, anillos=4)
    p.caja(-0.012, 0.0126, 0.104, 0.010, 0.001, 0.003, 2)
    return p.objeto("deco_comunicador")


def holoproyector_mini():
    p = Pieza([GRIS_MODERNO, LED_AZUL, HOLO])
    p.cil(0, 0, 0.0, 0.055, 0.050, 0.018, 0, lados=16)
    p.anillo(0, 0, 0.018, 0.040, 0.003, 1, seg=16, lados=4)
    p.cil(0, 0, 0.019, 0.014, 0.014, 0.004, 1, lados=10)
    p.cil(0, 0, 0.023, 0.008, 0.070, 0.13, 2, lados=16)
    p.esfera(0, 0, 0.19, 0.030, 2, lados=10, anillos=6)
    return p.objeto("deco_holoproyector_mini")


def radio_pequena():
    p = Pieza([MADERA_OSC, DORADO, NEGRO, ROJO, LUZ_CIAN])
    p.caja(0, 0, 0.0, 0.26, 0.10, 0.15, 0)
    p.caja(-0.06, 0.052, 0.030, 0.100, 0.002, 0.090, 2)
    for k in range(6):
        p.caja(-0.06, 0.0525, 0.038 + k * 0.014, 0.090, 0.001, 0.003, 1)
    for x in (0.070, 0.105):
        p.cil(x, 0.052, 0.10, 0.014, 0.014, 0.006, 1, lados=10)
        p.tubo((x, 0.058, 0.10), (x, 0.058, 0.113), 0.002, 0.002, 3, lados=4)
    p.caja(0.088, 0.052, 0.050, 0.070, 0.002, 0.020, 4)
    p.tubo((0.10, 0, 0.15), (0.06, -0.02, 0.32), 0.003, 0.002, 1, lados=5)
    return p.objeto("deco_radio_pequena")


def auriculares():
    p = Pieza([GRIS_MODERNO, GOMA, LED_AZUL])
    p.anillo(0, 0, 0.055, 0.075, 0.006, 0, seg=20, plano="xz", lados=5)
    for s in (-1, 1):
        p.cil(s * 0.078, 0, 0.020, 0.036, 0.036, 0.024, 0, lados=12)
        p.anillo(s * 0.078, 0, 0.030, 0.036, 0.008, 1, seg=12, plano="yz", lados=4)
        p.caja(s * 0.091, 0, 0.026, 0.002, 0.012, 0.012, 2)
    return p.objeto("deco_auriculares")


def camara():
    p = Pieza([GRIS_MODERNO, NEGRO, VIDRIO, PLATA])
    p.caja(0, 0, 0.0, 0.13, 0.060, 0.080, 0)
    p.caja(0, 0, 0.080, 0.130, 0.060, 0.010, 3)
    p.caja(0.040, 0, 0.090, 0.040, 0.030, 0.016, 1)
    p.tubo((-0.010, 0.030, 0.042), (-0.010, 0.078, 0.042), 0.030, 0.026, 1, lados=14)
    p.tubo((-0.010, 0.078, 0.042), (-0.010, 0.082, 0.042), 0.020, 0.020, 2, lados=12)
    p.cil(-0.050, 0.030, 0.082, 0.008, 0.008, 0.010, 3, lados=8)
    p.caja(0.048, 0.033, 0.058, 0.020, 0.004, 0.012, 2)
    return p.objeto("deco_camara")


def nave_juguete():
    p = Pieza([CASCO, ROJO, LUZ_CIAN, METAL_CL])
    p.hexa([(-0.030, -0.070, 0.010), (0.030, -0.070, 0.010), (0.010, 0.090, 0.014), (-0.010, 0.090, 0.014),
            (-0.030, -0.070, 0.050), (0.030, -0.070, 0.050), (0.008, 0.090, 0.030), (-0.008, 0.090, 0.030)], 0)
    for s in (-1, 1):
        p.hexa([(s * 0.030, -0.040, 0.020), (s * 0.115, -0.075, 0.018), (s * 0.115, -0.045, 0.018), (s * 0.028, 0.030, 0.020),
                (s * 0.030, -0.040, 0.026), (s * 0.115, -0.075, 0.024), (s * 0.115, -0.045, 0.024), (s * 0.028, 0.030, 0.026)], 1)
        p.caja(s * 0.115, -0.060, 0.014, 0.006, 0.030, 0.014, 3)
        p.cil(s * 0.020, -0.075, 0.020, 0.010, 0.010, 0.014, 2, lados=8)
    p.caja(0, 0.020, 0.048, 0.030, 0.050, 0.016, 2)
    for x in (-0.03, 0.03):
        p.tubo((x, -0.04, 0.010), (x, -0.04, 0.0), 0.004, 0.004, 3, lados=5)
    p.tubo((0, 0.0, 0.010), (0, 0.0, 0.0), 0.004, 0.004, 3, lados=5)
    return p.objeto("deco_nave_juguete")


def robot_juguete():
    p = Pieza([AZUL_DROIDE, METAL_CL, ROJO, LUZ_CIAN])
    for s in (-1, 1):
        p.caja(s * 0.022, 0, 0.0, 0.026, 0.030, 0.045, 1)
        p.caja(s * 0.022, 0.006, 0.0, 0.030, 0.042, 0.010, 2)
        p.caja(s * 0.058, 0, 0.060, 0.016, 0.020, 0.052, 1)
        p.esfera(s * 0.058, 0, 0.114, 0.011, 2, lados=8, anillos=5)
    p.caja(0, 0, 0.045, 0.084, 0.052, 0.070, 0)
    p.caja(0, 0.027, 0.062, 0.040, 0.002, 0.030, 3)
    p.caja(0, 0, 0.115, 0.058, 0.050, 0.046, 1)
    for s in (-1, 1):
        p.esfera(s * 0.014, 0.026, 0.140, 0.008, 3, lados=6, anillos=4)
    p.caja(0, 0.026, 0.126, 0.024, 0.002, 0.004, 2)
    p.tubo((0, 0, 0.161), (0, 0, 0.190), 0.003, 0.003, 1, lados=5)
    p.esfera(0, 0, 0.194, 0.008, 2, lados=6, anillos=4)
    return p.objeto("deco_robot_juguete")


# ============================== HERRAMIENTAS ==============================

def llave_inglesa():
    p = Pieza([PLATA, GOMA])
    p.caja(0, 0, 0.0, 0.026, 0.19, 0.008, 0)
    p.caja(0, 0.080, 0.0, 0.026, 0.050, 0.008, 1)
    p.cil(0, 0.105, 0.0, 0.030, 0.030, 0.008, 0, lados=6)
    p.cil(0, 0.105, -0.0, 0.016, 0.016, 0.0085, 1, lados=8)
    p.cil(0, -0.098, 0.0, 0.026, 0.026, 0.008, 0, lados=6)
    p.cil(0, -0.098, -0.0, 0.014, 0.014, 0.0085, 1, lados=8)
    return p.objeto("deco_llave_inglesa")


def martillo():
    p = Pieza([MADERA, METAL, GOMA])
    p.tubo((0, -0.085, 0.011), (0, 0.075, 0.011), 0.011, 0.009, 0, lados=8)
    p.caja(0, 0.085, 0.0, 0.032, 0.024, 0.046, 1)
    p.caja(0, 0.105, 0.0, 0.026, 0.024, 0.046, 1)
    p.caja(0, 0.055, 0.0, 0.028, 0.025, 0.040, 1)
    p.tubo((0, -0.030, 0.011), (0, -0.085, 0.011), 0.012, 0.012, 2, lados=8)
    return p.objeto("deco_martillo")


def destornillador():
    p = Pieza([ROJO, PLATA, NEGRO])
    p.tubo((0, -0.070, 0.014), (0, 0.020, 0.014), 0.014, 0.012, 0, lados=10)
    p.tubo((0, -0.070, 0.014), (0, -0.082, 0.014), 0.014, 0.014, 2, lados=10)
    p.tubo((0, 0.020, 0.014), (0, 0.100, 0.014), 0.004, 0.003, 1, lados=6)
    p.caja(0, 0.104, 0.0125, 0.008, 0.012, 0.003, 1)
    return p.objeto("deco_destornillador")


# ============================== PLANTAS Y LUCES ==============================

def cactus_pequeno():
    p = Pieza([CERAMICA, TIERRA, CACTUS, CACTUS2, FLOR_ROSA])
    torno(p, [(0.038, 0.0), (0.055, 0.060)], 0, 14)
    p.anillo(0, 0, 0.060, 0.055, 0.004, 0, seg=14, lados=4)
    p.cil(0, 0, 0.054, 0.050, 0.050, 0.004, 1, lados=14)
    p.cil(0, 0, 0.058, 0.022, 0.020, 0.100, 2, lados=10)
    p.esfera(0, 0, 0.158, 0.020, 2, lados=10, anillos=6, achat=0.7)
    p.tubo((0.018, 0, 0.100), (0.050, 0, 0.100), 0.010, 0.010, 3, lados=8)
    p.tubo((0.050, 0, 0.100), (0.050, 0, 0.140), 0.010, 0.009, 3, lados=8)
    p.esfera(0.050, 0, 0.142, 0.009, 3, lados=8, anillos=5, achat=0.7)
    p.esfera(0.0, 0.0, 0.176, 0.009, 4, lados=8, anillos=5)
    return p.objeto("deco_cactus_pequeno")


def suculenta():
    p = Pieza([CERAMICA, TIERRA, VERDE, CACTUS2])
    torno(p, [(0.036, 0.0), (0.052, 0.050)], 0, 14)
    p.anillo(0, 0, 0.050, 0.052, 0.004, 0, seg=14, lados=4)
    p.cil(0, 0, 0.044, 0.048, 0.048, 0.004, 1, lados=14)
    for capa, (n, radio, alto, largo) in enumerate(((8, 0.030, 0.020, 0.050), (6, 0.018, 0.036, 0.042), (5, 0.008, 0.052, 0.034))):
        for k in range(n):
            a = 2 * math.pi * k / n + capa * 0.5
            p.lamina((math.cos(a) * 0.006, math.sin(a) * 0.006, 0.050 + capa * 0.016), (math.cos(a) * 0.7, math.sin(a) * 0.7, 0.7 - capa * 0.2), 0.030, largo, 0.005, 2 if capa % 2 == 0 else 3, punta=0.3)
    return p.objeto("deco_suculenta")


def maceta_pequena():
    p = Pieza([CERAMICA_AZUL, TIERRA, VERDE, VERDE2])
    torno(p, [(0.050, 0.0), (0.075, 0.100)], 0, 16)
    p.anillo(0, 0, 0.100, 0.075, 0.006, 0, seg=16, lados=4)
    p.cil(0, 0, 0.092, 0.070, 0.070, 0.004, 1, lados=16)
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.2
        p.lamina((math.cos(a) * 0.01, math.sin(a) * 0.01, 0.096), (math.cos(a) * 0.5, math.sin(a) * 0.5, 1.0), 0.045, 0.19 + 0.03 * (k % 3), 0.004, 2 + (k % 2), punta=0.2)
    return p.objeto("deco_maceta_pequena")


def lampara_mesa():
    p = Pieza([LATON, CREMA, LUZ, NEGRO])
    p.cil(0, 0, 0.0, 0.070, 0.055, 0.020, 0, lados=16)
    p.tubo((0, 0, 0.020), (0, 0, 0.240), 0.014, 0.008, 0, lados=10)
    p.esfera(0, 0, 0.130, 0.024, 0, lados=10, anillos=6)
    p.cil(0, 0, 0.240, 0.060, 0.130, 0.140, 1, lados=18)
    p.cil(0, 0, 0.244, 0.030, 0.030, 0.006, 2, lados=10)
    return p.objeto("deco_lampara_mesa")


def farolillo():
    p = Pieza([HIERRO, VIDRIO, FUEGO, CERA])
    p.cil(0, 0, 0.0, 0.050, 0.050, 0.010, 0, lados=8)
    p.cil(0, 0, 0.010, 0.046, 0.046, 0.110, 1, lados=8)
    for k in range(4):
        a = 2 * math.pi * k / 4 + math.pi / 4
        p.tubo((math.cos(a) * 0.046, math.sin(a) * 0.046, 0.010), (math.cos(a) * 0.046, math.sin(a) * 0.046, 0.120), 0.004, 0.004, 0, lados=5)
    p.cil(0, 0, 0.120, 0.056, 0.030, 0.026, 0, lados=8)
    p.anillo(0, 0, 0.160, 0.030, 0.004, 0, seg=12, plano="xz", lados=4)
    p.cil(0, 0, 0.012, 0.022, 0.020, 0.050, 3, lados=10)
    p.esfera(0, 0, 0.070, 0.012, 2, lados=8, anillos=5, achat=1.6)
    return p.objeto("deco_farolillo")


def linterna():
    p = Pieza([AMARILLO, NEGRO, LUZ, METAL_CL])
    p.tubo((0, -0.070, 0.028), (0, 0.040, 0.028), 0.024, 0.024, 0, lados=12)
    p.tubo((0, 0.040, 0.028), (0, 0.085, 0.028), 0.024, 0.040, 1, lados=12)
    p.tubo((0, 0.085, 0.028), (0, 0.088, 0.028), 0.036, 0.036, 2, lados=12)
    p.caja(0, -0.010, 0.050, 0.014, 0.028, 0.008, 1)
    p.tubo((0, -0.070, 0.028), (0, -0.078, 0.028), 0.020, 0.020, 3, lados=10)
    return p.objeto("deco_linterna")


CATALOGO.extend([
    # Vajilla y cocina
    ("plato", plato, "Plato", "vajilla", "suelo", "ambos"),
    ("cuenco", cuenco, "Cuenco", "vajilla", "suelo", "ambos"),
    ("taza", taza, "Taza", "vajilla", "suelo", "ambos"),
    ("vaso", vaso, "Vaso", "vajilla", "suelo", "ambos"),
    ("botella", botella, "Botella", "vajilla", "suelo", "ambos"),
    ("copa", copa, "Copa de vino", "vajilla", "suelo", "ambos"),
    ("jarra", jarra, "Jarra", "vajilla", "suelo", "ambos"),
    ("tetera", tetera, "Tetera", "vajilla", "suelo", "ambos"),
    ("cubiertos", cubiertos, "Cubiertos", "vajilla", "suelo", "ambos"),
    ("bandeja", bandeja, "Bandeja", "vajilla", "suelo", "ambos"),
    ("manzana", manzana, "Manzana", "vajilla", "suelo", "ambos"),
    ("frutero", frutero, "Frutero", "vajilla", "suelo", "ambos"),
    ("pan", pan, "Pan", "vajilla", "suelo", "ambos"),
    ("salero", salero, "Salero", "vajilla", "suelo", "ambos"),
    # Escritorio
    ("lapiz", lapiz, "Lápiz", "escritorio", "suelo", "ambos"),
    ("boligrafo", boligrafo, "Bolígrafo", "escritorio", "suelo", "ambos"),
    ("libro", libro, "Libro", "escritorio", "suelo", "ambos"),
    ("pila_libros", pila_libros, "Pila de libros", "escritorio", "suelo", "ambos"),
    ("cuaderno", cuaderno, "Cuaderno", "escritorio", "suelo", "ambos"),
    ("pergamino", pergamino, "Pergamino", "escritorio", "suelo", "ambos"),
    ("portalapices", portalapices, "Portalápices", "escritorio", "suelo", "ambos"),
    ("tintero", tintero, "Tintero con pluma", "escritorio", "suelo", "ambos"),
    ("lupa", lupa, "Lupa", "escritorio", "suelo", "ambos"),
    ("reloj_despertador", reloj_despertador, "Reloj despertador", "escritorio", "suelo", "ambos"),
    ("tableta", tableta, "Tableta", "escritorio", "suelo", "ambos"),
    # Adornos
    ("cenicero", cenicero, "Cenicero", "adornos_pequenos", "suelo", "ambos"),
    ("vela", vela, "Vela", "adornos_pequenos", "suelo", "ambos"),
    ("candelabro_mesa", candelabro_mesa, "Candelabro de mesa", "adornos_pequenos", "suelo", "ambos"),
    ("jarron", jarron, "Jarrón", "adornos_pequenos", "suelo", "ambos"),
    ("florero", florero, "Florero", "adornos_pequenos", "suelo", "ambos"),
    ("estatuilla_ave", estatuilla_ave, "Estatuilla de ave", "adornos_pequenos", "suelo", "ambos"),
    ("calavera_pequena", calavera_pequena, "Calavera pequeña", "adornos_pequenos", "suelo", "ambos"),
    ("portarretratos", portarretratos, "Portarretratos", "adornos_pequenos", "suelo", "ambos"),
    ("caja_joyas", caja_joyas, "Caja de joyas", "adornos_pequenos", "suelo", "ambos"),
    ("bola_cristal", bola_cristal, "Bola de cristal", "adornos_pequenos", "suelo", "ambos"),
    ("globo_pequeno", globo_pequeno, "Globo terráqueo", "adornos_pequenos", "suelo", "ambos"),
    ("brujula", brujula, "Brújula", "adornos_pequenos", "suelo", "ambos"),
    ("reloj_arena", reloj_arena, "Reloj de arena", "adornos_pequenos", "suelo", "ambos"),
    # Juegos
    ("pelota", pelota, "Pelota", "juegos_pequenos", "suelo", "ambos"),
    ("pelota_playa", pelota_playa, "Pelota de playa", "juegos_pequenos", "suelo", "ambos"),
    ("dado", dado, "Dado", "juegos_pequenos", "suelo", "ambos"),
    ("cartas", cartas, "Baraja de cartas", "juegos_pequenos", "suelo", "ambos"),
    ("tablero_ajedrez", tablero_ajedrez, "Tablero de ajedrez", "juegos_pequenos", "suelo", "ambos"),
    ("peones_ajedrez", peones_ajedrez, "Piezas de ajedrez", "juegos_pequenos", "suelo", "ambos"),
    ("peonza", peonza, "Peonza", "juegos_pequenos", "suelo", "ambos"),
    ("cubo_puzzle", cubo_puzzle, "Cubo de puzle", "juegos_pequenos", "suelo", "ambos"),
    # Tecnologia de bolsillo
    ("comunicador", comunicador, "Comunicador", "tecnologia_pequena", "suelo", "ambos"),
    ("holoproyector_mini", holoproyector_mini, "Holoproyector pequeño", "tecnologia_pequena", "suelo", "ambos"),
    ("radio_pequena", radio_pequena, "Radio de sobremesa", "tecnologia_pequena", "suelo", "ambos"),
    ("auriculares", auriculares, "Auriculares", "tecnologia_pequena", "suelo", "ambos"),
    ("camara", camara, "Cámara", "tecnologia_pequena", "suelo", "ambos"),
    ("nave_juguete", nave_juguete, "Nave de juguete", "tecnologia_pequena", "suelo", "ambos"),
    ("robot_juguete", robot_juguete, "Robot de juguete", "tecnologia_pequena", "suelo", "ambos"),
    # Herramientas
    ("llave_inglesa", llave_inglesa, "Llave inglesa", "herramientas_pequenas", "suelo", "ambos"),
    ("martillo", martillo, "Martillo", "herramientas_pequenas", "suelo", "ambos"),
    ("destornillador", destornillador, "Destornillador", "herramientas_pequenas", "suelo", "ambos"),
    # Plantas y luces
    ("cactus_pequeno", cactus_pequeno, "Cactus en maceta", "plantas", "suelo", "ambos"),
    ("suculenta", suculenta, "Suculenta", "plantas", "suelo", "ambos"),
    ("maceta_pequena", maceta_pequena, "Maceta pequeña", "plantas", "suelo", "ambos"),
    ("lampara_mesa", lampara_mesa, "Lámpara de mesa", "iluminacion", "suelo", "ambos"),
    ("farolillo", farolillo, "Farolillo", "iluminacion", "suelo", "ambos"),
    ("linterna", linterna, "Linterna", "iluminacion", "suelo", "ambos"),
])
