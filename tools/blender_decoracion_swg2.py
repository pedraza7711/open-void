# Tanda "inspirada en Star Wars Galaxies", parte 2 de 3: arte de pared,
# iluminacion y jardines. Se carga con exec() desde blender_decoracion.py
# y usa los materiales y ayudantes de blender_decoracion_swg1.py.

TELA_ROJA = material("deco_tela_roja", (0.52, 0.12, 0.10), 1.0)
TELA_OCRE = material("deco_tela_ocre", (0.72, 0.52, 0.22), 1.0)
TELA_AZUL_OSC = material("deco_tela_azul_oscura", (0.05, 0.07, 0.18), 1.0)
CACTUS = material("deco_cactus", (0.30, 0.48, 0.24), 0.9)
CACTUS2 = material("deco_cactus_claro", (0.42, 0.58, 0.32), 0.9)
BAMBU = material("deco_bambu", (0.62, 0.52, 0.26), 0.85)
SETA = material("deco_seta", (0.30, 1.0, 0.75), 0.4, 0.0, (0.15, 1.0, 0.70), 3.5)
BRASA = material("deco_brasa", (0.9, 0.25, 0.05), 0.6, 0.0, (1.0, 0.25, 0.04), 4.0)
CEMENTO = material("deco_cemento", (0.50, 0.49, 0.47), 0.95)
SOL = material("deco_sol", (1.0, 0.85, 0.4), 0.4, 0.0, (1.0, 0.75, 0.25), 3.0)


def rombo_xz(p, cx, cz, r, y, grosor, mi, rz=None):
    """Rombo en el plano de la pared (xz), con grosor a lo largo de y."""
    rz = r if rz is None else rz
    p.hexa([(cx - r, y, cz), (cx, y, cz - rz), (cx + r, y, cz), (cx, y, cz + rz),
            (cx - r, y + grosor, cz), (cx, y + grosor, cz - rz), (cx + r, y + grosor, cz), (cx, y + grosor, cz + rz)], mi)


def rayo_xz(p, cx, cz, ang, r0, r1, ancho, y, grosor, mi):
    """Rayo de estrella o pua en el plano de la pared."""
    dx, dz = math.cos(ang), math.sin(ang)
    nx, nz = -dz, dx
    b0 = (cx + dx * r0, cz + dz * r0)
    t0 = (cx + dx * r1, cz + dz * r1)
    def v(px, pz, yy, k):
        return (px + nx * k, yy, pz + nz * k)
    a = ancho / 2
    b = ancho * 0.08
    p.hexa([v(b0[0], b0[1], y, -a), v(b0[0], b0[1], y, a), v(t0[0], t0[1], y, b), v(t0[0], t0[1], y, -b),
            v(b0[0], b0[1], y + grosor, -a), v(b0[0], b0[1], y + grosor, a),
            v(t0[0], t0[1], y + grosor, b), v(t0[0], t0[1], y + grosor, -b)], mi)


# ============================== PARED ==============================

def tapiz_desierto():
    p = Pieza([TELA_ROJA, TELA_OCRE, ORO_VIEJO, MADERA_OSC, NEGRO, TELA_AZUL_OSC])
    p.tubo((-0.78, 0.05, 2.34), (0.78, 0.05, 2.34), 0.024, 0.024, 3)
    for s in (-1, 1):
        p.esfera(s * 0.80, 0.05, 2.34, 0.045, 2, lados=8, anillos=5)
        p.tubo((s * 0.62, 0.05, 2.34), (s * 0.62, 0.05, 2.30), 0.010, 0.010, 2, lados=4)
    p.caja(0, 0.03, 0.62, 1.30, 0.02, 1.68, 0)
    p.caja(0, 0.045, 0.66, 1.16, 0.008, 1.60, 5)
    for z in (0.72, 2.16):
        p.caja(0, 0.052, z, 1.16, 0.006, 0.07, 1)
    for x in (-0.52, 0.52):
        p.caja(x, 0.052, 0.72, 0.07, 0.006, 1.51, 1)
    rombo_xz(p, 0, 1.48, 0.42, 0.052, 0.008, 1, rz=0.60)
    rombo_xz(p, 0, 1.48, 0.32, 0.060, 0.006, 0, rz=0.48)
    rombo_xz(p, 0, 1.48, 0.20, 0.066, 0.006, 2, rz=0.30)
    rombo_xz(p, 0, 1.48, 0.09, 0.072, 0.006, 4, rz=0.14)
    for (x, z) in ((-0.34, 1.98), (0.34, 1.98), (-0.34, 0.98), (0.34, 0.98)):
        rombo_xz(p, x, z, 0.09, 0.052, 0.008, 2)
    for k in range(9):                                                        # flecos
        x = -0.55 + k * 0.1375
        p.tubo((x, 0.04, 0.62), (x, 0.04, 0.42), 0.011, 0.008, 1 if k % 2 else 2, lados=4)
    p.tubo((0.0, 0.04, 2.30), (0.0, 0.04, 2.22), 0.012, 0.012, 2, lados=4)
    return p.objeto("deco_tapiz_desierto")


def tapiz_estelar():
    p = Pieza([TELA_AZUL_OSC, ORO_VIEJO, LUZ, LUZ_CIAN, MADERA_OSC, TELA_OCRE])
    p.tubo((-1.02, 0.05, 2.02), (1.02, 0.05, 2.02), 0.022, 0.022, 4)
    for s in (-1, 1):
        p.esfera(s * 1.04, 0.05, 2.02, 0.04, 1, lados=8, anillos=5)
    p.caja(0, 0.03, 0.90, 1.90, 0.02, 1.10, 0)
    for x in (-0.94, 0.94):
        p.caja(x, 0.042, 0.90, 0.05, 0.008, 1.10, 1)
    for z in (0.90, 1.95):
        p.caja(0, 0.042, z, 1.90, 0.008, 0.05, 1)
    p.anillo(0, 0.048, 1.45, 0.42, 0.006, 1, seg=36, plano="xz", lados=3)
    p.anillo(0, 0.048, 1.45, 0.26, 0.005, 3, seg=28, plano="xz", lados=3)
    p.anillo(0, 0.048, 1.45, 0.60, 0.004, 3, seg=40, plano="xz", lados=3)
    pts = [(-0.70, 1.20), (-0.45, 1.62), (-0.10, 1.75), (0.30, 1.60), (0.62, 1.30), (0.40, 1.02), (0.0, 1.10)]
    for (a, b) in zip(pts[:-1], pts[1:]):
        p.tubo((a[0], 0.05, a[1]), (b[0], 0.05, b[1]), 0.004, 0.004, 3, lados=4)
    for (x, z) in pts:
        p.esfera(x, 0.052, z, 0.022, 2, lados=6, anillos=4)
    for k in range(34):
        a = k * 2.399963
        r = 0.2 + (k * 0.0263) % 0.72
        x, z = math.cos(a) * r * 1.2, 1.45 + math.sin(a) * r * 0.55
        if abs(x) < 0.86 and 0.98 < z < 1.92:
            p.caja(x, 0.049, z, 0.014, 0.008, 0.014, 2 if k % 3 else 3)
    p.esfera(-0.62, 0.055, 1.18, 0.07, 5, lados=8, anillos=5)
    p.anillo(-0.62, 0.055, 1.18, 0.11, 0.004, 5, seg=20, plano="xz", lados=3)
    return p.objeto("deco_tapiz_estelar")


def poster_nave():
    p = Pieza([METAL, NEGRO, CASCO, LUZ_CIAN, NARANJA, LUZ, ROJO, TELA_AZUL_OSC])
    p.caja(0, 0.02, 1.00, 0.92, 0.04, 1.26, 0)
    p.caja(0, 0.045, 1.05, 0.80, 0.01, 1.14, 7)
    for k in range(9):                                                        # cuadricula de fondo
        p.caja(-0.36 + k * 0.09, 0.052, 1.05, 0.003, 0.004, 1.14, 3)
    for k in range(8):
        p.caja(0, 0.052, 1.10 + k * 0.14, 0.80, 0.004, 0.003, 3)
    p.hexa([(-0.32, 0.055, 1.62), (0.30, 0.055, 1.66), (0.30, 0.055, 1.66), (-0.32, 0.055, 1.62),
            (-0.32, 0.062, 1.62), (0.30, 0.062, 1.66), (0.30, 0.062, 1.66), (-0.32, 0.062, 1.62)], 2)
    p.hexa([(-0.30, 0.056, 1.50), (0.06, 0.056, 1.58), (0.32, 0.056, 1.54), (0.02, 0.056, 1.44),
            (-0.30, 0.064, 1.50), (0.06, 0.064, 1.58), (0.32, 0.064, 1.54), (0.02, 0.064, 1.44)], 2)   # fuselaje
    p.hexa([(-0.10, 0.058, 1.48), (0.16, 0.058, 1.60), (0.02, 0.058, 1.86), (-0.20, 0.058, 1.78),
            (-0.10, 0.066, 1.48), (0.16, 0.066, 1.60), (0.02, 0.066, 1.86), (-0.20, 0.066, 1.78)], 2)   # ala
    p.caja(-0.34, 0.056, 1.47, 0.08, 0.008, 0.05, 4)
    for k in range(6):
        p.caja(-0.46 - k * 0.05, 0.056, 1.50 + (k % 2) * 0.01, 0.04, 0.006, 0.006, 4)
    p.esfera(0.20, 0.06, 1.51, 0.03, 3, lados=8, anillos=5)
    p.caja(0, 0.052, 0.62, 0.50, 0.006, 0.05, 5)
    p.caja(0, 0.052, 0.54, 0.34, 0.006, 0.03, 2)
    p.caja(-0.30, 0.052, 0.44, 0.12, 0.006, 0.03, 6)
    for x in (-0.44, 0.44):
        for z in (0.46, 1.54):
            p.cil(x, 0.04, z + 0.0, 0.012, 0.012, 0.03, 0, lados=6)
    return p.objeto("deco_poster_nave")


def cuadro_paisaje():
    p = Pieza([ORO_VIEJO, MADERA_OSC, TELA_AZUL_OSC, SOL, TELA_OCRE, TELA_ROJA, CEMENTO, NEGRO])
    p.caja(0, 0.03, 0.90, 1.50, 0.06, 1.04, 0)
    p.caja(0, 0.045, 0.98, 1.26, 0.02, 0.88, 1)
    p.caja(0, 0.058, 1.20, 1.20, 0.006, 0.60, 2)                              # cielo alto
    p.caja(0, 0.058, 1.10, 1.20, 0.006, 0.20, 5)                              # cielo bajo
    p.tubo((0.30, 0.06, 1.30), (0.30, 0.066, 1.30), 0.12, 0.12, 3, lados=20)  # sol
    p.tubo((0.30, 0.066, 1.30), (0.30, 0.068, 1.30), 0.16, 0.16, 3, lados=20)
    p.hexa([(-0.60, 0.06, 1.00), (-0.20, 0.06, 1.00), (-0.34, 0.06, 1.42), (-0.50, 0.06, 1.34),
            (-0.60, 0.066, 1.00), (-0.20, 0.066, 1.00), (-0.34, 0.066, 1.42), (-0.50, 0.066, 1.34)], 6)
    p.hexa([(-0.30, 0.061, 1.00), (0.20, 0.061, 1.00), (0.02, 0.061, 1.30), (-0.16, 0.061, 1.22),
            (-0.30, 0.067, 1.00), (0.20, 0.067, 1.00), (0.02, 0.067, 1.30), (-0.16, 0.067, 1.22)], 6)
    p.caja(0, 0.062, 1.02, 1.20, 0.008, 0.10, 4)                              # dunas
    p.hexa([(-0.60, 0.064, 0.98), (0.0, 0.064, 0.98), (-0.20, 0.064, 1.10), (-0.60, 0.064, 1.06),
            (-0.60, 0.070, 0.98), (0.0, 0.070, 0.98), (-0.20, 0.070, 1.10), (-0.60, 0.070, 1.06)], 5)
    p.hexa([(0.0, 0.066, 0.98), (0.60, 0.066, 0.98), (0.60, 0.066, 1.08), (0.24, 0.066, 1.12),
            (0.0, 0.072, 0.98), (0.60, 0.072, 0.98), (0.60, 0.072, 1.08), (0.24, 0.072, 1.12)], 4)
    p.caja(0.42, 0.07, 1.10, 0.03, 0.02, 0.10, 7)                             # figura solitaria
    p.esfera(0.42, 0.07, 1.22, 0.014, 7, lados=6, anillos=4)
    for (x, z) in ((-0.72, 1.36), (0.72, 1.36), (-0.72, 0.46), (0.72, 0.46)):
        rombo_xz(p, x, z, 0.06, 0.056, 0.014, 0)
    for z in (0.40, 1.40):
        p.caja(0, 0.058, z, 1.40, 0.02, 0.03, 0)
    return p.objeto("deco_cuadro_paisaje")


def espada_expuesta():
    p = Pieza([MADERA_OSC, METAL, METAL_CL, LUZ_CIAN, BLANCO, ORO_VIEJO, NEGRO])
    p.caja(0, 0.02, 1.30, 1.40, 0.04, 0.34, 0)
    p.caja(0, 0.042, 1.30, 1.34, 0.008, 0.28, 6)
    for x in (-0.50, 0.50):
        p.caja(x, 0.07, 1.34, 0.05, 0.06, 0.26, 1)
        p.tubo((x, 0.06, 1.42), (x, 0.10, 1.42), 0.026, 0.026, 5, lados=8)
    p.tubo((-0.36, 0.10, 1.47), (-0.06, 0.10, 1.47), 0.030, 0.030, 1)          # empunadura
    for k in range(6):
        p.tubo((-0.34 + k * 0.05, 0.10, 1.47), (-0.32 + k * 0.05, 0.10, 1.47), 0.034, 0.034, 6, lados=8)
    p.tubo((-0.38, 0.10, 1.47), (-0.34, 0.10, 1.47), 0.040, 0.040, 2, lados=8)
    p.caja(-0.045, 0.10, 1.47, 0.03, 0.05, 0.11, 5)
    p.tubo((-0.03, 0.10, 1.47), (0.05, 0.10, 1.47), 0.036, 0.024, 2, lados=8)    # emisor
    p.tubo((0.05, 0.10, 1.47), (0.52, 0.10, 1.47), 0.016, 0.014, 3, lados=8)     # hoja
    p.tubo((0.05, 0.10, 1.47), (0.52, 0.10, 1.47), 0.008, 0.007, 4, lados=6)
    p.esfera(0.52, 0.10, 1.47, 0.014, 3, lados=8, anillos=5)
    p.caja(0.0, 0.062, 1.18, 0.34, 0.010, 0.06, 5)
    p.caja(0.0, 0.070, 1.20, 0.26, 0.004, 0.012, 6)
    p.cil(-0.62, 0.05, 1.36, 0.02, 0.02, 0.012, 5, lados=8)
    return p.objeto("deco_espada_expuesta")


def escudo_emblema():
    p = Pieza([METAL, ORO_VIEJO, ROJO, NEGRO, CASCO, LUZ, MADERA_OSC])
    p.tubo((0, 0.0, 1.40), (0, 0.05, 1.40), 0.52, 0.52, 6, lados=32)          # tabla
    p.tubo((0, 0.05, 1.40), (0, 0.07, 1.40), 0.50, 0.50, 3, lados=32)
    p.anillo(0, 0.075, 1.40, 0.50, 0.020, 1, seg=36, plano="xz", lados=6)
    p.anillo(0, 0.075, 1.40, 0.34, 0.010, 4, seg=32, plano="xz", lados=4)
    p.tubo((0, 0.07, 1.40), (0, 0.09, 1.40), 0.32, 0.32, 2, lados=28)
    for k in range(8):
        rayo_xz(p, 0, 1.40, math.pi * k / 4 + 0.39, 0.10, 0.31, 0.12, 0.09, 0.012, 1)
    p.esfera(0, 0.10, 1.40, 0.10, 1, lados=12, anillos=7, achat=0.6)
    p.esfera(0, 0.12, 1.40, 0.04, 5, lados=8, anillos=5, achat=0.6)
    for k in range(12):
        a = 2 * math.pi * k / 12
        p.cil(math.cos(a) * 0.44, 0.08, 1.40 + math.sin(a) * 0.44, 0.018, 0.018, 0.02, 1, lados=8)
    for s in (-1, 1):
        p.caja(s * 0.30, 0.02, 0.86, 0.06, 0.04, 0.10, 0)
    return p.objeto("deco_escudo_emblema")


# ============================ ILUMINACION ============================

def brasero():
    p = Pieza([METAL, NEGRO, FUEGO, BRASA, ORO_VIEJO, PIEDRA])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        p.tubo((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.72), (math.cos(a) * 0.40, math.sin(a) * 0.40, 0.0), 0.030, 0.024, 0)
        p.cil(math.cos(a) * 0.40, math.sin(a) * 0.40, 0.0, 0.05, 0.05, 0.03, 1, lados=8)
    p.anillo(0, 0, 0.32, 0.30, 0.016, 0, seg=20)
    p.cil(0, 0, 0.66, 0.14, 0.34, 0.24, 1, lados=18)
    p.anillo(0, 0, 0.90, 0.34, 0.03, 4, seg=24, lados=6)
    p.cil(0, 0, 0.88, 0.32, 0.32, 0.01, 3, lados=18)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.caja_rot(math.cos(a) * 0.245, math.sin(a) * 0.245, 0.68, 0.08, 0.012, 0.18, a + math.pi / 2, 0)
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.2
        r = 0.05 + (k % 3) * 0.06
        p.lamina((math.cos(a) * r, math.sin(a) * r, 0.90), (math.cos(a) * 0.15, math.sin(a) * 0.15, 1.0),
                 0.12, 0.36 + 0.14 * (k % 3), 0.02, 2, punta=0.08)
    for k in range(7):
        a = k * 0.9
        p.esfera(math.cos(a) * 0.16, math.sin(a) * 0.16, 0.90, 0.035, 3, lados=6, anillos=4, achat=0.6)
    for k in range(3):
        p.tubo((math.cos(2 * math.pi * k / 3) * 0.30, math.sin(2 * math.pi * k / 3) * 0.30, 0.94),
               (0.0, 0.0, 1.30), 0.006, 0.006, 4, lados=4)
    return p.objeto("deco_brasero")


def antorcha():
    p = Pieza([BAMBU, MADERA_OSC, FUEGO, BRASA, METAL, TIERRA])
    p.cil(0, 0, 0.0, 0.05, 0.02, 0.24, 1, lados=8)
    p.tubo((0, 0, 0.20), (0, 0, 1.70), 0.036, 0.030, 0, lados=10)
    for k in range(8):
        p.cil(0, 0, 0.24 + k * 0.19, 0.042, 0.042, 0.018, 1, lados=10)
    for k in range(6):
        p.tubo((0.0, 0.0, 1.30 + k * 0.05), (0.0, 0.0, 1.32 + k * 0.05), 0.044, 0.044, 5, lados=8)
    p.cil(0, 0, 1.70, 0.05, 0.13, 0.13, 4, lados=12)
    p.cil(0, 0, 1.83, 0.13, 0.13, 0.02, 1, lados=12)
    p.cil(0, 0, 1.84, 0.11, 0.11, 0.02, 3, lados=12)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.lamina((math.cos(a) * 0.05, math.sin(a) * 0.05, 1.86), (math.cos(a) * 0.18, math.sin(a) * 0.18, 1.0),
                 0.09, 0.22 + 0.08 * (k % 2), 0.02, 2, punta=0.08)
    p.lamina((0, 0, 1.86), (0.05, 0.0, 1.0), 0.10, 0.44, 0.025, 2, punta=0.06)
    p.caja(0, 0, 0.04, 0.30, 0.30, 0.03, 5)
    return p.objeto("deco_antorcha")


def farola():
    p = Pieza([METAL, NEGRO, LUZ, CASCO, METAL_CL, PANTALLA])
    p.cil(0, 0, 0.0, 0.20, 0.16, 0.16, 0, lados=12)
    p.cil(0, 0, 0.16, 0.13, 0.13, 0.05, 1, lados=12)
    p.cil(0, 0, 0.21, 0.07, 0.045, 0.60, 0, lados=12)
    p.tubo((0, 0, 0.80), (0, 0, 3.30), 0.045, 0.030, 0, lados=10)
    for z in (0.62, 1.60, 2.60):
        p.cil(0, 0, z, 0.062, 0.062, 0.05, 4, lados=12)
    cadena(p, [(0, 0, 3.30), (0.05, 0, 3.52), (0.24, 0, 3.66), (0.52, 0, 3.66), (0.72, 0, 3.58)], 0.030, 0.022, 0, lados=8)
    p.caja(0.82, 0, 3.44, 0.44, 0.20, 0.06, 3)                                # carcasa
    p.caja(0.82, 0, 3.50, 0.40, 0.18, 0.10, 0)
    p.caja(0.82, 0, 3.40, 0.36, 0.16, 0.03, 2)                                # cristal
    p.caja(0.82, 0, 3.38, 0.34, 0.14, 0.02, 1)
    for k in range(5):
        p.caja(0.66 + k * 0.08, 0, 3.60, 0.05, 0.20, 0.012, 4)
    p.caja(0.06, 0.07, 2.20, 0.005, 0.20, 0.30, 5)
    p.hexa([(-0.10, -0.06, 3.32), (0.10, -0.06, 3.32), (0.10, 0.06, 3.32), (-0.10, 0.06, 3.32),
            (-0.14, -0.10, 3.48), (0.14, -0.10, 3.48), (0.14, 0.10, 3.48), (-0.14, 0.10, 3.48)], 3)
    p.tubo((0.0, 0.05, 0.80), (0.0, 0.05, 3.30), 0.008, 0.008, 1, lados=4)      # cable
    return p.objeto("deco_farola")


def lampara_taller():
    p = Pieza([METAL, NARANJA, LUZ, NEGRO, METAL_CL, ROJO])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.4
        p.tubo((math.cos(a) * 0.04, math.sin(a) * 0.04, 0.95), (math.cos(a) * 0.46, math.sin(a) * 0.46, 0.0), 0.022, 0.018, 1)
        p.cil(math.cos(a) * 0.46, math.sin(a) * 0.46, 0.0, 0.04, 0.04, 0.02, 3, lados=8)
        p.tubo((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.55), (math.cos(a + 2.09) * 0.05, math.sin(a + 2.09) * 0.05, 0.55), 0.008, 0.008, 4, lados=4)
    p.cil(0, 0, 0.90, 0.07, 0.07, 0.10, 1, lados=12)
    p.tubo((0, 0, 0.98), (0, 0, 1.75), 0.026, 0.020, 4)
    p.cil(0, 0, 1.40, 0.034, 0.034, 0.05, 5, lados=8)
    p.tubo((0, 0, 1.75), (0, 0.02, 1.95), 0.024, 0.024, 1)
    p.esfera(0, 0.02, 1.95, 0.05, 1, lados=8, anillos=5)
    p.cil(0.0, 0.10, 1.90, 0.07, 0.15, 0.22, 1, lados=14)                      # pantalla lampara
    p.cil(0.0, 0.10, 1.86, 0.06, 0.06, 0.05, 3, lados=10)
    p.esfera(0.0, 0.10, 1.90, 0.075, 2, lados=10, anillos=6)
    p.anillo(0.0, 0.10, 2.02, 0.15, 0.007, 0, seg=16, plano="xy", lados=4)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.tubo((math.cos(a) * 0.07, 0.10 + math.sin(a) * 0.07, 1.90), (math.cos(a) * 0.15, 0.10 + math.sin(a) * 0.15, 2.02), 0.004, 0.004, 0, lados=4)
    p.caja(0.0, 0.10, 2.10, 0.06, 0.04, 0.03, 3)
    for k in range(12):
        a = k * 0.8
        p.tubo((math.cos(a) * 0.20, math.sin(a) * 0.20 - 0.24, 0.02), (math.cos(a + 0.8) * 0.20, math.sin(a + 0.8) * 0.20 - 0.24, 0.02), 0.012, 0.012, 3, lados=4)
    p.caja(0.06, -0.40, 0.0, 0.10, 0.06, 0.06, 5)
    return p.objeto("deco_lampara_taller")


def orbe_luz():
    p = Pieza([METAL, ORO_VIEJO, LUZ, LUZ_CIAN, NEGRO])
    p.cil(0, 0, 0.0, 0.22, 0.18, 0.06, 0, lados=16)
    p.cil(0, 0, 0.06, 0.09, 0.06, 0.60, 1, lados=12)
    for k in range(4):
        a = math.pi / 2 * k + 0.3
        p.tubo((math.cos(a) * 0.03, math.sin(a) * 0.03, 0.66), (math.cos(a) * 0.20, math.sin(a) * 0.20, 0.95), 0.018, 0.012, 1)
        p.esfera(math.cos(a) * 0.20, math.sin(a) * 0.20, 0.95, 0.022, 1, lados=6, anillos=4)
    p.esfera(0, 0, 0.98, 0.20, 2, lados=18, anillos=11)
    p.anillo(0, 0, 0.98, 0.30, 0.008, 3, seg=32, plano="xz", lados=4)
    p.anillo(0, 0, 0.98, 0.34, 0.006, 3, seg=32, plano="yz", lados=4)
    p.anillo(0, 0, 0.98, 0.38, 0.005, 1, seg=36, plano="xy", lados=4)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.esfera(math.cos(a) * 0.38, math.sin(a) * 0.38, 0.98, 0.014, 3, lados=6, anillos=4)
    p.tubo((0, 0, 0.66), (0, 0, 0.70), 0.05, 0.05, 4)
    return p.objeto("deco_orbe_luz")


def hoguera():
    p = Pieza([PIEDRA, MADERA_OSC, FUEGO, BRASA, METAL, NEGRO, TIERRA])
    p.cil(0, 0, 0.0, 0.62, 0.60, 0.02, 6, lados=20)
    for k in range(12):
        a = 2 * math.pi * k / 12
        p.esfera(math.cos(a) * 0.52, math.sin(a) * 0.52, 0.10, 0.13 + 0.02 * (k % 3), 0, lados=8, anillos=5, achat=0.7)
    p.cil(0, 0, 0.02, 0.42, 0.42, 0.03, 5, lados=16)
    for k in range(7):
        a = 2 * math.pi * k / 7
        p.tubo((math.cos(a) * 0.36, math.sin(a) * 0.36, 0.04), (math.cos(a) * 0.05, math.sin(a) * 0.05, 0.50), 0.045, 0.030, 1, lados=6)
    for k in range(9):
        a = k * 0.7
        p.esfera(math.cos(a) * 0.18, math.sin(a) * 0.18, 0.06, 0.04, 3, lados=6, anillos=4, achat=0.6)
    for k in range(7):
        a = 2 * math.pi * k / 7 + 0.3
        p.lamina((math.cos(a) * 0.08, math.sin(a) * 0.08, 0.26), (math.cos(a) * 0.10, math.sin(a) * 0.10, 1.0),
                 0.14, 0.40 + 0.12 * (k % 3), 0.02, 2, punta=0.08)
    for s in (-1, 1):                                                       # asador con olla
        p.tubo((s * 0.58, 0, 0.0), (s * 0.58, 0, 0.90), 0.022, 0.018, 4)
        p.tubo((s * 0.58, 0, 0.90), (s * 0.66, 0, 0.94), 0.014, 0.014, 4, lados=4)
    p.tubo((-0.62, 0, 0.92), (0.62, 0, 0.92), 0.016, 0.016, 4)
    p.tubo((0.0, 0, 0.92), (0.0, 0, 0.70), 0.006, 0.006, 4, lados=4)
    p.cil(0, 0, 0.46, 0.15, 0.17, 0.22, 4, lados=14)
    p.anillo(0, 0, 0.68, 0.17, 0.010, 4, seg=16, lados=4)
    return p.objeto("deco_hoguera")


# ============================== JARDINES ==============================

def jardin_desierto():
    p = Pieza([PIEDRA, ARENA, CACTUS, CACTUS2, MADERA_OSC, PIEL2, VERDE2, TIERRA])
    p.caja(0, 0, 0.0, 2.40, 1.40, 0.28, 0)
    p.caja(0, 0, 0.20, 2.24, 1.24, 0.12, 1)
    for k in range(10):
        p.caja(-1.08 + k * 0.24, 0.66, 0.26, 0.20, 0.10, 0.06, 0)
        p.caja(-1.08 + k * 0.24, -0.66, 0.26, 0.20, 0.10, 0.06, 0)
    def cacto(x, y, h, brazos):
        p.cil(x, y, 0.28, 0.11, 0.09, h, 2, lados=10)
        p.esfera(x, y, 0.28 + h, 0.09, 2, lados=10, anillos=5, achat=0.8)
        for k in range(6):
            a = 2 * math.pi * k / 6
            p.caja_rot(x + math.cos(a) * 0.095, y + math.sin(a) * 0.095, 0.30, 0.008, 0.006, h - 0.04, a, 3)
        for (dz, s) in brazos:
            p.tubo((x + s * 0.08, y, 0.28 + h * dz), (x + s * 0.28, y, 0.28 + h * dz), 0.05, 0.045, 2)
            p.tubo((x + s * 0.28, y, 0.28 + h * dz), (x + s * 0.30, y, 0.28 + h * dz + 0.32), 0.045, 0.04, 2)
            p.esfera(x + s * 0.30, y, 0.28 + h * dz + 0.34, 0.04, 2, lados=8, anillos=5)
    cacto(-0.7, 0.05, 1.00, [(0.5, 1), (0.35, -1)])
    cacto(0.55, -0.2, 0.75, [(0.45, 1)])
    cacto(0.95, 0.30, 0.42, [])
    for (x, y, r) in ((-0.2, -0.3, 0.30), (0.1, 0.30, 0.26), (-1.0, -0.35, 0.22)):        # agaves
        for k in range(12):
            a = 2 * math.pi * k / 12
            p.lamina((x + math.cos(a) * 0.02, y + math.sin(a) * 0.02, 0.30), (math.cos(a) * 0.6, math.sin(a) * 0.6, 0.8), 0.08, r * 1.5, 0.018, 6, punta=0.1)
    for (x, y, r) in ((0.0, -0.05, 0.14), (-0.45, 0.4, 0.11), (0.80, -0.45, 0.13), (-0.9, 0.3, 0.09)):
        p.esfera(x, y, 0.30, r, 0, lados=8, anillos=5, achat=0.65)
    p.tubo((-0.30, -0.40, 0.31), (0.30, -0.35, 0.34), 0.05, 0.04, 4)
    for k in range(4):
        p.tubo((-0.30 + k * 0.15, -0.40 + k * 0.02, 0.32), (-0.24 + k * 0.15, -0.44, 0.40), 0.008, 0.005, 4, lados=4)
    return p.objeto("deco_jardin_desierto")


def jardin_exotico():
    p = Pieza([PIEDRA, TIERRA, VERDE, VERDE2, SETA, LUZ_CIAN, LUZ_VERDE, MADERA_OSC])
    p.caja(0, 0, 0.0, 2.40, 1.40, 0.28, 0)
    p.caja(0, 0, 0.20, 2.24, 1.24, 0.12, 1)
    p.caja(0, 0.71, 0.10, 2.0, 0.01, 0.05, 5)
    for (x, y, h, mi) in ((-0.8, 0.1, 1.50, 5), (-0.3, -0.3, 1.10, 6), (0.4, 0.25, 1.35, 5), (0.9, -0.15, 0.90, 6)):
        cadena(p, [(x, y, 0.30), (x + 0.06, y, 0.30 + h * 0.4), (x - 0.04, y + 0.04, 0.30 + h * 0.75), (x + 0.08, y, 0.30 + h)], 0.030, 0.014, 2, lados=6)
        p.esfera(x + 0.08, y, 0.32 + h, 0.10, mi, lados=10, anillos=6)
        for k in range(4):
            a = 2 * math.pi * k / 4 + x
            p.lamina((x + 0.06, y, 0.30 + h * 0.45), (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.35), 0.10, 0.34, 0.012, 3, punta=0.2)
    for (x, y, r) in ((-0.5, 0.42, 0.16), (0.1, -0.45, 0.20), (0.7, 0.40, 0.13), (-1.0, -0.4, 0.14), (0.3, 0.0, 0.11)):
        p.cil(x, y, 0.30, 0.03, 0.025, r * 1.4, 3, lados=8)
        p.esfera(x, y, 0.30 + r * 1.4, r, 4, lados=10, anillos=6, achat=0.55)
        p.anillo(x, y, 0.30 + r * 1.4 - 0.02, r * 0.9, 0.006, 3, seg=14, lados=3)
    for k in range(9):
        a = 2 * math.pi * k / 9 + 0.3
        p.lamina((math.cos(a) * 0.05 - 0.2, math.sin(a) * 0.05 - 0.1, 0.30), (math.cos(a) * 0.8, math.sin(a) * 0.8, 0.9), 0.20, 0.55, 0.012, 2 + (k % 2), punta=0.15)
    for k in range(12):
        a = k * 1.7
        p.esfera(math.cos(a) * 0.9 * (0.4 + (k % 4) * 0.2), math.sin(a) * 0.5, 0.34 + (k % 3) * 0.05, 0.022, 6, lados=6, anillos=4)
    p.tubo((-1.0, 0.0, 0.30), (-0.8, 0.1, 1.20), 0.010, 0.006, 3, lados=4)
    p.esfera(0.0, 0.05, 0.36, 0.06, 1, lados=8, anillos=5, achat=0.6)
    return p.objeto("deco_jardin_exotico")


def fuente():
    p = Pieza([PIEDRA, AGUA, CEMENTO, ORO_VIEJO, METAL_CL, NEGRO])
    p.cil(0, 0, 0.0, 1.30, 1.26, 0.30, 0, lados=16)
    p.cil(0, 0, 0.30, 1.30, 1.34, 0.06, 2, lados=16)
    p.cil(0, 0, 0.30, 1.16, 1.16, 0.022, 1, lados=16)
    for k in range(16):
        a = 2 * math.pi * k / 16
        p.caja_rot(math.cos(a) * 1.28, math.sin(a) * 1.28, 0.36, 0.10, 0.12, 0.10, a + math.pi / 2, 2)
    p.cil(0, 0, 0.32, 0.30, 0.22, 0.60, 0, lados=12)
    p.cil(0, 0, 0.90, 0.30, 0.20, 0.06, 2, lados=12)
    p.cil(0, 0, 0.96, 0.80, 0.40, 0.14, 2, lados=16)                                 # cuenco medio
    p.cil(0, 0, 1.10, 0.74, 0.74, 0.012, 1, lados=16)
    p.anillo(0, 0, 1.11, 0.79, 0.020, 3, seg=24, lados=5)
    p.cil(0, 0, 0.96, 0.14, 0.10, 0.44, 0, lados=10)
    p.cil(0, 0, 1.40, 0.44, 0.24, 0.10, 2, lados=14)                                # cuenco alto
    p.cil(0, 0, 1.48, 0.40, 0.40, 0.012, 1, lados=14)
    p.cil(0, 0, 1.40, 0.10, 0.08, 0.40, 0, lados=10)
    p.esfera(0, 0, 1.86, 0.10, 3, lados=10, anillos=6)
    p.tubo((0, 0, 1.86), (0, 0, 2.05), 0.025, 0.018, 4)
    for k in range(8):                                                              # chorros
        a = 2 * math.pi * k / 8
        cadena(p, [(math.cos(a) * 0.06, math.sin(a) * 0.06, 2.0), (math.cos(a) * 0.22, math.sin(a) * 0.22, 2.16),
                   (math.cos(a) * 0.42, math.sin(a) * 0.42, 1.98), (math.cos(a) * 0.52, math.sin(a) * 0.52, 1.50)], 0.012, 0.010, 1, lados=4)
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.4
        cadena(p, [(math.cos(a) * 0.40, math.sin(a) * 0.40, 1.50), (math.cos(a) * 0.62, math.sin(a) * 0.62, 1.50),
                   (math.cos(a) * 0.84, math.sin(a) * 0.84, 1.14)], 0.010, 0.010, 1, lados=4)
    for k in range(4):                                                              # peces surtidor
        a = math.pi / 2 * k
        p.esfera(math.cos(a) * 0.30, math.sin(a) * 0.30, 0.62, 0.07, 3, lados=8, anillos=5, achat=0.8)
        p.tubo((math.cos(a) * 0.36, math.sin(a) * 0.36, 0.62), (math.cos(a) * 0.62, math.sin(a) * 0.62, 0.50), 0.014, 0.014, 1, lados=4)
    return p.objeto("deco_fuente")


def palmera():
    p = Pieza([TIERRA, MADERA, VERDE, VERDE2, ARENA, PIEDRA, MADERA_OSC])
    p.cil(0, 0, 0.0, 0.52, 0.40, 0.14, 4, lados=16)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.esfera(math.cos(a) * 0.44, math.sin(a) * 0.44, 0.08, 0.09, 5, lados=6, anillos=4, achat=0.7)
    pts = [(0, 0, 0.12), (0.10, 0.02, 0.9), (0.24, 0.06, 1.7), (0.34, 0.04, 2.5), (0.30, 0.0, 3.2)]
    cadena(p, pts, 0.14, 0.085, 1, lados=10)
    for (x, y, z) in [(0.06, 0.01, 0.6), (0.12, 0.03, 1.0), (0.18, 0.04, 1.4), (0.24, 0.05, 1.8), (0.30, 0.05, 2.2), (0.33, 0.03, 2.6), (0.32, 0.01, 3.0)]:
        r = 0.135 - 0.012 * (z / 0.5) * 0.22
        p.cil(x, y, z, max(r, 0.09), max(r, 0.09), 0.035, 6, lados=10)
    top = (0.30, 0.0, 3.2)
    for k in range(11):
        a = 2 * math.pi * k / 11
        dx, dy = math.cos(a), math.sin(a)
        for j in range(3):
            base = (top[0] + dx * 0.05 * j, top[1] + dy * 0.05 * j, top[2] + 0.02 * j)
            cadena(p, [base, (base[0] + dx * 0.45, base[1] + dy * 0.45, base[2] + 0.28),
                       (base[0] + dx * 0.95, base[1] + dy * 0.95, base[2] + 0.12),
                       (base[0] + dx * 1.35, base[1] + dy * 1.35, base[2] - 0.35)], 0.020, 0.008, 3 if k % 2 else 2, lados=4) if j == 1 else None
        for t in range(7):
            s = t / 6
            bx, by, bz = top[0] + dx * (0.2 + s * 1.05), top[1] + dy * (0.2 + s * 1.05), top[2] + 0.30 - 0.5 * s * s
            for side in (-1, 1):
                p.lamina((bx, by, bz), (-dy * side * 0.7 + dx * 0.3, dx * side * 0.7 + dy * 0.3, -0.5), 0.05, 0.36 - 0.18 * s, 0.008, 2 if k % 2 else 3, punta=0.2)
    for k in range(5):
        a = 2 * math.pi * k / 5
        p.esfera(top[0] + math.cos(a) * 0.09, top[1] + math.sin(a) * 0.09, top[2] - 0.08, 0.08, 6, lados=8, anillos=5)
    return p.objeto("deco_palmera")


CATALOGO.extend([
    ("tapiz_desierto", tapiz_desierto, "Tapiz del desierto", "arte", "pared", "interior"),
    ("tapiz_estelar", tapiz_estelar, "Tapiz estelar", "arte", "pared", "interior"),
    ("poster_nave", poster_nave, "Póster de nave", "arte", "pared", "interior"),
    ("cuadro_paisaje", cuadro_paisaje, "Cuadro de paisaje", "arte", "pared", "interior"),
    ("espada_expuesta", espada_expuesta, "Espada de energía expuesta", "trofeos", "pared", "interior"),
    ("escudo_emblema", escudo_emblema, "Escudo de armas", "arte", "pared", "interior"),
    ("brasero", brasero, "Brasero", "iluminacion", "suelo", "ambos"),
    ("antorcha", antorcha, "Antorcha de bambú", "iluminacion", "suelo", "exterior"),
    ("farola", farola, "Farola", "iluminacion", "suelo", "exterior"),
    ("lampara_taller", lampara_taller, "Lámpara de taller", "iluminacion", "suelo", "ambos"),
    ("orbe_luz", orbe_luz, "Orbe de luz", "iluminacion", "suelo", "ambos"),
    ("hoguera", hoguera, "Hoguera con asador", "iluminacion", "suelo", "exterior"),
    ("jardin_desierto", jardin_desierto, "Jardín del desierto", "plantas", "suelo", "exterior"),
    ("jardin_exotico", jardin_exotico, "Jardín exótico", "plantas", "suelo", "ambos"),
    ("fuente", fuente, "Fuente de tres pisos", "plantas", "suelo", "exterior"),
    ("palmera", palmera, "Palmera", "plantas", "suelo", "ambos"),
])
