# Tanda "inspirada en Star Wars Galaxies", parte 3 de 3: exteriores,
# vehiculos de exhibicion y mobiliario tematico. Se carga con exec() desde
# blender_decoracion.py y usa los materiales y ayudantes de las partes 1 y 2.

LONA = material("deco_lona", (0.68, 0.60, 0.42), 1.0)
LONA2 = material("deco_lona_oscura", (0.48, 0.42, 0.28), 1.0)
OXIDO = material("deco_oxido", (0.45, 0.22, 0.10), 0.9, 0.4)
MUSGO = material("deco_musgo", (0.20, 0.36, 0.16), 1.0)
CERAMICA_AZUL = material("deco_ceramica_azul", (0.16, 0.30, 0.52), 0.3)
RUNA = material("deco_runa", (1.0, 0.18, 0.12), 0.4, 0.0, (1.0, 0.12, 0.08), 5.0)
CUERO_ROJO = material("deco_cuero_rojo", (0.45, 0.10, 0.10), 0.6)
GRIS_PIEDRA = material("deco_gris_piedra", (0.30, 0.30, 0.32), 0.95)


def dovela_xz(p, cx, cz, r0, r1, a1, a2, y0, grosor, mi):
    """Bloque de arco: trapecio entre dos radios y dos angulos, en el plano
    xz, con grosor a lo largo de y."""
    def pt(r, a, y):
        return (cx + math.cos(a) * r, y, cz + math.sin(a) * r)
    p.hexa([pt(r0, a1, y0), pt(r1, a1, y0), pt(r1, a2, y0), pt(r0, a2, y0),
            pt(r0, a1, y0 + grosor), pt(r1, a1, y0 + grosor), pt(r1, a2, y0 + grosor), pt(r0, a2, y0 + grosor)], mi)


def losa_inclinada(p, a, b, c, d, grosor, nx, nz, mi):
    """Panel plano por cuatro puntos, con grosor hacia la normal (nx, 0, nz)."""
    def off(pt, k):
        return (pt[0] + nx * k, pt[1], pt[2] + nz * k)
    p.hexa([off(a, -grosor / 2), off(b, -grosor / 2), off(c, -grosor / 2), off(d, -grosor / 2),
            off(a, grosor / 2), off(b, grosor / 2), off(c, grosor / 2), off(d, grosor / 2)], mi)


# ============================== EXTERIOR ==============================

def estandarte():
    p = Pieza([METAL, TELA_ROJA, ORO_VIEJO, TELA_OCRE, NEGRO, MADERA_OSC])
    for k in range(4):
        a = math.pi / 2 * k + 0.4
        p.tubo((0, 0, 0.10), (math.cos(a) * 0.46, math.sin(a) * 0.46, 0.0), 0.030, 0.024, 0)
        p.esfera(math.cos(a) * 0.46, math.sin(a) * 0.46, 0.02, 0.03, 0, lados=6, anillos=4)
    p.cil(0, 0, 0.0, 0.14, 0.10, 0.14, 0, lados=10)
    p.tubo((0, 0, 0.12), (0, 0, 2.90), 0.032, 0.026, 5, lados=10)
    for z in (0.5, 1.2, 2.0):
        p.cil(0, 0, z, 0.045, 0.045, 0.03, 2, lados=10)
    p.tubo((-0.62, 0, 2.62), (0.62, 0, 2.62), 0.020, 0.020, 2)
    for s in (-1, 1):
        p.esfera(s * 0.64, 0, 2.62, 0.045, 2, lados=8, anillos=5)
    p.esfera(0, 0, 2.94, 0.06, 2, lados=8, anillos=5)
    p.caja(0, 0.0, 1.30, 1.10, 0.02, 1.30, 1)
    p.hexa([(-0.55, -0.01, 1.30), (0.0, -0.01, 1.30), (0.0, -0.01, 0.95), (-0.55, -0.01, 1.05),
            (-0.55, 0.01, 1.30), (0.0, 0.01, 1.30), (0.0, 0.01, 0.95), (-0.55, 0.01, 1.05)], 1)
    p.hexa([(0.0, -0.01, 1.30), (0.55, -0.01, 1.30), (0.55, -0.01, 1.05), (0.0, -0.01, 0.95),
            (0.0, 0.01, 1.30), (0.55, 0.01, 1.30), (0.55, 0.01, 1.05), (0.0, 0.01, 0.95)], 1)
    p.caja(0, 0.014, 2.54, 1.10, 0.008, 0.06, 2)
    for x in (-0.53, 0.53):
        p.caja(x, 0.014, 1.30, 0.04, 0.008, 1.30, 2)
    p.anillo(0, 0.016, 1.92, 0.26, 0.012, 2, seg=28, plano="xz", lados=5)
    for k in range(8):
        rayo_xz(p, 0, 1.92, math.pi * k / 4, 0.06, 0.20, 0.08, 0.014, 0.008, 3)
    p.esfera(0, 0.02, 1.92, 0.05, 2, lados=8, anillos=5, achat=0.5)
    for k in range(5):
        x = -0.44 + k * 0.22
        p.tubo((x, 0.0, 1.0), (x, 0.0, 0.84), 0.012, 0.008, 2, lados=4)
    for s in (-1, 1):
        p.tubo((s * 0.56, 0.0, 2.60), (s * 0.56, 0.0, 2.44), 0.010, 0.010, 2, lados=4)
    return p.objeto("deco_estandarte")


def bonsai():
    p = Pieza([CERAMICA_AZUL, TIERRA, MADERA, VERDE, VERDE2, MUSGO, PIEDRA, ORO_VIEJO])
    p.caja(0, 0, 0.04, 0.60, 0.40, 0.14, 0)
    p.caja(0, 0, 0.16, 0.66, 0.46, 0.03, 7)
    for sx in (-0.24, 0.24):
        for sy in (-0.14, 0.14):
            p.caja(sx, sy, 0.0, 0.08, 0.08, 0.04, 0)
    p.caja(0, 0, 0.17, 0.54, 0.34, 0.03, 1)
    p.caja(0, 0, 0.19, 0.50, 0.30, 0.015, 5)
    for k in range(5):
        a = 2 * math.pi * k / 5
        p.tubo((math.cos(a) * 0.14, math.sin(a) * 0.10, 0.20), (math.cos(a) * 0.05, math.sin(a) * 0.04, 0.26), 0.030, 0.045, 2)
    cadena(p, [(0.0, 0.0, 0.24), (-0.06, 0.02, 0.44), (0.04, 0.04, 0.60), (0.12, 0.0, 0.76), (0.04, -0.03, 0.92)], 0.055, 0.020, 2, lados=8)
    cadena(p, [(-0.03, 0.02, 0.46), (-0.20, 0.04, 0.54), (-0.34, 0.02, 0.60)], 0.030, 0.012, 2, lados=6)
    cadena(p, [(0.09, 0.0, 0.70), (0.26, -0.04, 0.78), (0.40, -0.02, 0.76)], 0.028, 0.010, 2, lados=6)
    for (x, y, z, r, mi) in ((-0.34, 0.02, 0.66, 0.13, 3), (-0.22, 0.05, 0.62, 0.10, 4), (0.40, -0.02, 0.82, 0.14, 3),
                             (0.28, -0.05, 0.80, 0.10, 4), (0.02, -0.03, 0.98, 0.17, 3), (0.10, 0.02, 0.94, 0.11, 4),
                             (-0.06, 0.02, 0.90, 0.10, 4)):
        p.esfera(x, y, z, r, mi, lados=10, anillos=6, achat=0.55)
    p.esfera(0.20, 0.14, 0.24, 0.06, 6, lados=8, anillos=5, achat=0.7)
    return p.objeto("deco_bonsai")


def columna():
    p = Pieza([PIEDRA, GRIS_PIEDRA, RUNA, ORO_VIEJO])
    p.caja(0, 0, 0.0, 0.80, 0.80, 0.14, 1)
    p.caja(0, 0, 0.14, 0.66, 0.66, 0.10, 0)
    p.cil(0, 0, 0.24, 0.30, 0.26, 0.10, 0, lados=16)
    p.cil(0, 0, 0.34, 0.26, 0.22, 2.20, 0, lados=16)
    for k in range(16):
        a = 2 * math.pi * k / 16
        p.caja_rot(math.cos(a) * 0.235, math.sin(a) * 0.235, 0.38, 0.03, 0.03, 2.10, a, 1)
    for z in (0.55, 2.40):
        p.anillo(0, 0, z, 0.245, 0.018, 3, seg=24, lados=5)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.caja_rot(math.cos(a) * 0.222, math.sin(a) * 0.222, 1.30 + (k % 3) * 0.12, 0.05, 0.012, 0.09, a, 2)
    p.cil(0, 0, 2.54, 0.22, 0.32, 0.12, 0, lados=16)
    p.cil(0, 0, 2.66, 0.32, 0.36, 0.08, 1, lados=16)
    p.caja(0, 0, 2.74, 0.78, 0.78, 0.10, 0)
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        p.caja_rot(math.cos(a) * 0.30, math.sin(a) * 0.30, 2.84, 0.16, 0.16, 0.06, a, 1)
    return p.objeto("deco_columna")


def arco():
    p = Pieza([PIEDRA, GRIS_PIEDRA, ORO_VIEJO, MUSGO, NEGRO, LUZ])
    R = 1.10
    for s in (-1, 1):
        p.caja(s * 1.30, 0, 0.0, 0.50, 0.70, 0.20, 1)
        for k in range(6):
            p.caja(s * 1.30 + ((k % 2) * 2 - 1) * 0.02, 0, 0.20 + k * 0.32, 0.44, 0.60, 0.30, 0 if k % 2 else 1)
        p.caja(s * 1.30, 0, 2.12, 0.56, 0.74, 0.10, 2)
    n = 9
    for k in range(n):
        a1 = math.pi * k / n
        a2 = math.pi * (k + 1) / n
        dovela_xz(p, 0, 2.22, R + 0.02, R + 0.50, a1, a2 - 0.02, -0.30, 0.60, 0 if k % 2 else 1)
    dovela_xz(p, 0, 2.22, R + 0.02, R + 0.62, math.pi / 2 - 0.10, math.pi / 2 + 0.10, -0.34, 0.68, 2)
    p.caja(0, 0, 4.00, 0.26, 0.60, 0.10, 2)
    for s in (-1, 1):
        p.caja(s * 1.30, 0, 2.22, 0.62, 0.78, 0.06, 0)
        p.esfera(s * 1.30, 0, 2.38, 0.14, 2, lados=10, anillos=6)
        p.caja(s * 1.06, 0.34, 1.30, 0.06, 0.05, 0.30, 5)
    for k in range(7):
        p.esfera(-1.1 + k * 0.36, 0.30, 0.06 + (k % 2) * 0.02, 0.12, 3, lados=6, anillos=4, achat=0.5)
    return p.objeto("deco_arco")


def muro_bajo():
    p = Pieza([PIEDRA, GRIS_PIEDRA, MUSGO, ORO_VIEJO, NEGRO, LUZ])
    for fila in range(5):
        desp = 0.0 if fila % 2 == 0 else 0.18
        x = -1.20 + desp
        k = 0
        while x < 1.16:
            w = 0.36 + 0.08 * ((k + fila) % 3)
            w = min(w, 1.20 - x)
            if w < 0.10:
                break
            p.caja(x + w / 2, 0, fila * 0.17, w - 0.015, 0.50, 0.165, 0 if (k + fila) % 2 else 1)
            x += w
            k += 1
    p.caja(0, 0, 0.85, 2.50, 0.62, 0.09, 1)
    for k in range(7):
        p.caja(-1.0 + k * 0.33, 0.0, 0.94, 0.30, 0.58, 0.03, 0 if k % 2 else 1)
    for (x, z, w, h) in ((-0.9, 0.55, 0.30, 0.18), (0.5, 0.10, 0.40, 0.14), (0.95, 0.60, 0.22, 0.20), (-0.2, 0.80, 0.34, 0.08)):
        p.caja(x, 0.26, z, w, 0.02, h, 2)
    p.caja(-1.18, 0, 0.94, 0.14, 0.64, 0.30, 1)
    p.caja(1.18, 0, 0.94, 0.14, 0.64, 0.30, 1)
    p.esfera(-1.18, 0, 1.28, 0.10, 3, lados=8, anillos=5)
    p.esfera(1.18, 0, 1.28, 0.10, 3, lados=8, anillos=5)
    p.caja(0.0, 0.255, 0.50, 0.24, 0.012, 0.10, 3)
    return p.objeto("deco_muro_bajo")


def glorieta():
    p = Pieza([MADERA_OSC, MADERA, ORO_VIEJO, LONA, CEMENTO, METAL, LUZ, TELA_ROJA])
    R = 1.40
    p.cil(0, 0, 0.0, 1.75, 1.75, 0.16, 4, lados=6)
    p.cil(0, 0, 0.16, 1.62, 1.62, 0.03, 1, lados=6)
    for k in range(6):
        a = 2 * math.pi * k / 6 + math.pi / 6
        x, y = math.cos(a) * R, math.sin(a) * R
        p.cil(x, y, 0.19, 0.10, 0.08, 2.35, 0, lados=8)
        p.cil(x, y, 0.19, 0.13, 0.13, 0.10, 2, lados=8)
        p.cil(x, y, 2.44, 0.11, 0.11, 0.08, 2, lados=8)
        a2 = 2 * math.pi * (k + 1) / 6 + math.pi / 6
        x2, y2 = math.cos(a2) * R, math.sin(a2) * R
        p.tubo((x, y, 2.30), (x2, y2, 2.30), 0.055, 0.055, 1)
        p.tubo((x, y, 0.95), (x2, y2, 0.95), 0.030, 0.030, 1) if k % 3 != 0 else None
        p.tubo((x, y, 0.55), (x2, y2, 0.55), 0.022, 0.022, 1) if k % 3 != 0 else None
        for j in range(1, 6):
            t = j / 6
            if k % 3 != 0:
                p.tubo((x + (x2 - x) * t, y + (y2 - y) * t, 0.55), (x + (x2 - x) * t, y + (y2 - y) * t, 0.95), 0.014, 0.014, 0, lados=6)
        p.tubo((x, y, 2.44), (0, 0, 3.05), 0.045, 0.030, 1)
    p.cil(0, 0, 2.52, 1.75, 0.06, 0.62, 3, lados=6)
    p.cil(0, 0, 2.50, 1.78, 1.78, 0.05, 2, lados=6)
    for k in range(6):
        a = 2 * math.pi * k / 6 + math.pi / 6
        p.tubo((math.cos(a) * 1.72, math.sin(a) * 1.72, 2.55), (0, 0, 3.12), 0.014, 0.012, 2, lados=4)
    p.cil(0, 0, 3.10, 0.10, 0.06, 0.14, 2, lados=8)
    p.esfera(0, 0, 3.32, 0.09, 2, lados=8, anillos=5)
    p.tubo((0, 0, 3.40), (0, 0, 3.62), 0.012, 0.006, 5, lados=4)
    p.tubo((0, 0, 2.52), (0, 0, 2.10), 0.010, 0.010, 5, lados=4)
    p.esfera(0, 0, 2.02, 0.10, 6, lados=8, anillos=5)
    for k in range(3):                                                        # bancos
        a = 2 * math.pi * k / 3 + 0.5
        p.caja_rot(math.cos(a) * 1.05, math.sin(a) * 1.05, 0.19, 0.90, 0.30, 0.05, a + math.pi / 2, 1)
        p.caja_rot(math.cos(a) * 1.05, math.sin(a) * 1.05, 0.0 + 0.19, 0.06, 0.26, 0.30, a + math.pi / 2, 0)
    for k in range(6):
        a = 2 * math.pi * k / 6 + math.pi / 6
        p.esfera(math.cos(a) * R, math.sin(a) * R, 2.66, 0.05, 7, lados=6, anillos=4, achat=1.6)
    return p.objeto("deco_glorieta")


def tienda():
    p = Pieza([LONA, LONA2, MADERA_OSC, METAL, TELA_ROJA, TIERRA, LUZ, CUERO])
    Lz, Hz, W = 1.35, 1.75, 1.30
    nl = (-Hz, Lz)
    nn = math.hypot(*nl)
    nx_l, nz_l = nl[0] / nn, nl[1] / nn
    losa_inclinada(p, (-Lz, -W, 0), (0, -W, Hz), (0, W, Hz), (-Lz, W, 0), 0.03, nx_l, nz_l, 0)
    losa_inclinada(p, (0, -W, Hz), (Lz, -W, 0), (Lz, W, 0), (0, W, Hz), 0.03, -nx_l, nz_l, 1)
    p.hexa([(-Lz, -W, 0), (Lz, -W, 0), (Lz, -W + 0.02, 0), (-Lz, -W + 0.02, 0),
            (-Lz, -W, 0.06), (Lz, -W, 0.06), (Lz, -W + 0.02, 0.06), (-Lz, -W + 0.02, 0.06)], 1)
    p.hexa([(-Lz, -W, 0), (0, -W, Hz), (Lz, -W, 0), (Lz, -W, 0), (-Lz, -W - 0.03, 0), (0, -W - 0.03, Hz), (Lz, -W - 0.03, 0), (Lz, -W - 0.03, 0)], 0)
    for s in (-1, 1):                                                      # solapas de la puerta
        p.hexa([(s * 0.04, W, 0.02), (s * 0.55, W, 0.02), (s * 0.30, W, Hz - 0.20), (s * 0.03, W, Hz - 0.02),
                (s * 0.04, W + 0.035, 0.02), (s * 0.60, W + 0.035, 0.02), (s * 0.32, W + 0.035, Hz - 0.22), (s * 0.03, W + 0.035, Hz - 0.02)], 4)
        p.tubo((s * 0.50, W + 0.05, 0.10), (s * 0.30, W + 0.05, 0.10), 0.012, 0.012, 7, lados=4)
    p.tubo((0, -W - 0.1, Hz), (0, W + 0.1, Hz), 0.030, 0.030, 2)
    for s in (-1, 1):
        p.tubo((s * 0.06, W + 0.12, 0.0), (0, W + 0.12, Hz + 0.02), 0.028, 0.026, 2)
    p.cil(0, W + 0.1, Hz + 0.02, 0.045, 0.045, 0.06, 3, lados=8)
    for (sx, sy) in ((-1, -1), (-1, 1), (1, -1), (1, 1)):                  # vientos y estacas
        px, py = sx * (Lz + 0.55), sy * (W + 0.35)
        p.tubo((sx * Lz * 0.98, sy * W, 0.28), (px, py, 0.04), 0.008, 0.008, 7, lados=4)
        p.tubo((px, py, 0.14), (px + sx * 0.03, py, 0.0), 0.022, 0.012, 2, lados=6)
        p.cil(sx * Lz * 0.98, sy * W, 0.24, 0.02, 0.02, 0.05, 3, lados=6)
    p.caja(0, 0, 0.0, 2.30, 2.40, 0.02, 5)
    p.caja(-0.40, -0.30, 0.02, 0.70, 1.60, 0.10, 4)                          # petate
    p.tubo((-0.70, -1.05, 0.12), (-0.10, -1.05, 0.12), 0.09, 0.09, 4, lados=8)
    p.cil(0.60, 0.20, 0.02, 0.07, 0.07, 0.14, 3, lados=10)                   # farol
    p.cil(0.60, 0.20, 0.16, 0.05, 0.05, 0.10, 6, lados=8)
    p.caja(0.60, -0.50, 0.02, 0.40, 0.30, 0.22, 7)
    return p.objeto("deco_tienda")


def andamio():
    p = Pieza([METAL, MADERA, NARANJA, CASCO, NEGRO, AMARILLO, ROJO])
    for lvl in (0, 1, 2):
        z = lvl * 1.10
        for x in (-1.20, 0.0, 1.20):
            for y in (-0.40, 0.40):
                p.tubo((x, y, z), (x, y, z + 1.10), 0.028, 0.028, 0)
                p.cil(x, y, z + 1.04, 0.045, 0.045, 0.05, 3, lados=8)
        for y in (-0.40, 0.40):
            p.tubo((-1.20, y, z + 1.0), (1.20, y, z + 1.0), 0.022, 0.022, 0)
            p.tubo((-1.20, y, z + 0.50), (1.20, y, z + 0.50), 0.020, 0.020, 0) if lvl > 0 else None
        for x in (-1.20, 0.0, 1.20):
            p.tubo((x, -0.40, z + 1.0), (x, 0.40, z + 1.0), 0.020, 0.020, 0)
    for k, (a, b) in enumerate((((-1.20, -0.40, 0.0), (0.0, -0.40, 1.10)), ((0.0, -0.40, 1.10), (1.20, -0.40, 0.0)),
                                ((-1.20, -0.40, 1.10), (0.0, -0.40, 2.20)), ((0.0, -0.40, 2.20), (1.20, -0.40, 1.10)))):
        p.tubo(a, b, 0.016, 0.016, 3, lados=6)
    for z in (1.08, 2.18):
        for k in range(5):
            p.caja(-0.48 + k * 0.0, -0.40 + k * 0.20, z, 2.36, 0.19, 0.04, 1)
    for k in range(6):                                                        # escalera
        p.tubo((1.34, -0.30 + 0.0, 0.0), (1.34, -0.30, 3.20), 0.02, 0.02, 3, lados=6) if k == 0 else None
    p.tubo((1.40, -0.20, 0.0), (1.40, -0.20, 2.20), 0.022, 0.022, 0)
    p.tubo((1.40, 0.20, 0.0), (1.40, 0.20, 2.20), 0.022, 0.022, 0)
    for k in range(9):
        p.tubo((1.40, -0.20, 0.20 + k * 0.24), (1.40, 0.20, 0.20 + k * 0.24), 0.014, 0.014, 0, lados=6)
    p.caja(-0.80, 0.0, 1.12, 0.30, 0.30, 0.22, 2)
    p.tubo((-0.30, 0.10, 1.12), (-0.30, 0.10, 1.30), 0.008, 0.008, 3, lados=4)
    p.cil(0.4, 0.1, 2.22, 0.10, 0.09, 0.20, 5, lados=10)                      # cubo
    p.tubo((0.4, 0.1, 2.44), (0.62, 0.1, 2.44), 0.008, 0.008, 4, lados=4)
    p.caja(0.9, -0.1, 2.22, 0.24, 0.05, 0.03, 5)
    for k in range(6):                                                        # rayas de peligro
        p.caja(-1.10 + k * 0.44, -0.415, 0.90, 0.20, 0.006, 0.09, 5 if k % 2 else 4)
    return p.objeto("deco_andamio")


def colector_humedad():
    p = Pieza([CASCO, METAL, OXIDO, NEGRO, LUZ_CIAN, METAL_CL, AMARILLO, PANTALLA])
    p.cil(0, 0, 0.0, 0.42, 0.36, 0.18, 1, lados=14)
    p.cil(0, 0, 0.18, 0.30, 0.26, 0.10, 3, lados=14)
    p.cil(0, 0, 0.28, 0.22, 0.20, 2.60, 0, lados=16)
    for z in (0.60, 1.20, 1.80, 2.40):
        p.cil(0, 0, z, 0.25, 0.25, 0.05, 1, lados=16)
    for k in range(10):                                                        # aletas
        a = 2 * math.pi * k / 10
        for j in range(4):
            p.caja_rot(math.cos(a) * 0.34, math.sin(a) * 0.34, 0.50 + j * 0.60, 0.24, 0.018, 0.34, a, 5)
    for (x, z, w, h) in ((0.18, 0.9, 0.10, 0.30), (-0.20, 1.6, 0.12, 0.24), (0.10, 2.2, 0.10, 0.20)):
        p.caja_rot(x, 0.16, z, w, 0.02, h, 0.3, 2)                              # oxido
    p.cil(0, 0, 2.88, 0.24, 0.30, 0.10, 1, lados=16)
    p.cil(0, 0, 2.98, 0.30, 0.10, 0.20, 3, lados=16)
    for k in range(9):
        a = 2 * math.pi * k / 9
        p.lamina((math.cos(a) * 0.06, math.sin(a) * 0.06, 3.02), (math.cos(a) * 0.9, math.sin(a) * 0.9, 0.45), 0.09, 0.44, 0.012, 5, punta=0.3)
    p.tubo((0, 0, 3.02), (0, 0, 3.55), 0.014, 0.008, 1, lados=5)
    p.esfera(0, 0, 3.58, 0.03, 4, lados=6, anillos=4)
    p.caja(0.30, 0.12, 0.30, 0.20, 0.16, 0.34, 1)                                # caja de control
    p.caja(0.30, 0.205, 0.44, 0.13, 0.006, 0.08, 7)
    for k in range(3):
        p.cil(0.25 + k * 0.05, 0.21, 0.35, 0.010, 0.010, 0.008, 4 if k % 2 else 6, lados=6)
    p.tubo((0.30, 0.12, 0.60), (0.24, 0.10, 1.10), 0.010, 0.010, 3, lados=4)
    p.tubo((0.0, 0.26, 0.40), (0.0, 0.55, 0.06), 0.045, 0.045, 1)                # toma de agua
    p.cil(0.0, 0.55, 0.0, 0.16, 0.16, 0.06, 1, lados=10)
    p.cil(0.0, 0.55, 0.06, 0.12, 0.12, 0.02, 4, lados=10)
    return p.objeto("deco_colector_humedad")


def moto_flotante():
    p = Pieza([CASCO, METAL, NEGRO, LUZ_CIAN, ROJO, CUERO, VIDRIO, METAL_CL])
    secciones(p, [(-1.10, 0.14, 0.42, 0.62), (-0.60, 0.20, 0.36, 0.72), (0.0, 0.18, 0.36, 0.70),
                  (0.60, 0.13, 0.42, 0.66), (1.10, 0.06, 0.48, 0.60)], 0)
    secciones(p, [(0.60, 0.11, 0.62, 0.86), (0.90, 0.07, 0.62, 0.80), (1.12, 0.04, 0.60, 0.72)], 6)     # carenado
    p.caja(0, 0.02, 0.72, 0.30, 0.66, 0.08, 5)                                                          # asiento
    p.caja(0, -0.52, 0.72, 0.30, 0.16, 0.16, 5)
    p.tubo((0.0, 0.50, 0.82), (0.0, 0.62, 1.00), 0.022, 0.022, 1)
    p.tubo((-0.42, 0.62, 1.00), (0.42, 0.62, 1.00), 0.020, 0.020, 1)
    for s in (-1, 1):
        p.cil(s * 0.44, 0.62, 0.98, 0.030, 0.030, 0.10, 2, lados=8)
        p.caja(s * 0.20, 0.70, 0.84, 0.08, 0.06, 0.04, 3)
        sec_g = [(-0.98, 0.09, 0.36, 0.60), (-0.50, 0.13, 0.30, 0.70), (0.20, 0.13, 0.30, 0.72),
                 (0.80, 0.08, 0.38, 0.62), (1.05, 0.03, 0.44, 0.54)]
        for a_, b_ in zip(sec_g[:-1], sec_g[1:]):                                                        # gondolas
            cx_ = s * 0.60
            p.hexa([(cx_ - a_[1], a_[0], a_[2]), (cx_ + a_[1], a_[0], a_[2]), (cx_ + a_[1], a_[0], a_[3]), (cx_ - a_[1], a_[0], a_[3]),
                    (cx_ - b_[1], b_[0], b_[2]), (cx_ + b_[1], b_[0], b_[2]), (cx_ + b_[1], b_[0], b_[3]), (cx_ - b_[1], b_[0], b_[3])], 0)
        p.caja(s * 0.60, 0.10, 0.70, 0.16, 0.50, 0.04, 3)
        p.tubo((s * 0.20, 0.20, 0.55), (s * 0.60, 0.10, 0.56), 0.05, 0.04, 1)
        p.tubo((s * 0.20, -0.40, 0.55), (s * 0.60, -0.50, 0.56), 0.05, 0.04, 1)
        p.cil(s * 0.60, -0.90, 0.38, 0.14, 0.12, 0.34, 1, lados=12)
        p.caja(s * 0.60, -0.98, 0.42, 0.14, 0.02, 0.26, 3)
        p.anillo(s * 0.60, -0.92, 0.55, 0.15, 0.015, 3, seg=16, plano="xz", lados=4)
        p.cil(s * 0.60, 0.70, 0.40, 0.09, 0.07, 0.20, 1, lados=10)
        p.caja(s * 0.60, 0.79, 0.44, 0.10, 0.012, 0.10, 3)
    p.caja(0, -0.90, 0.60, 0.34, 0.10, 0.10, 1)
    p.caja(0, -1.16, 0.56, 0.26, 0.02, 0.10, 3)
    p.tubo((0, 0.20, 0.36), (0, 0.20, 0.10), 0.03, 0.03, 7, lados=6)
    p.tubo((0, -0.60, 0.36), (0, -0.60, 0.10), 0.03, 0.03, 7, lados=6)
    p.caja(0, 0.20, 0.06, 0.12, 0.30, 0.04, 7)
    p.caja(0, -0.60, 0.06, 0.12, 0.30, 0.04, 7)
    p.caja(0, 0.86, 0.66, 0.12, 0.05, 0.10, 6)
    for k in range(5):
        p.caja(0, -0.40 + k * 0.16, 0.705, 0.20, 0.02, 0.006, 4 if k % 2 else 3)
    return p.objeto("deco_moto_flotante")


def capsula_escape():
    p = Pieza([CASCO, METAL, NEGRO, AMARILLO, VIDRIO, OXIDO, LUZ, ROJO])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        p.tubo((math.cos(a) * 0.55, math.sin(a) * 0.55, 0.60), (math.cos(a) * 1.10, math.sin(a) * 1.10, 0.0), 0.060, 0.045, 1)
        p.cil(math.cos(a) * 1.10, math.sin(a) * 1.10, 0.0, 0.15, 0.15, 0.05, 2, lados=10)
        p.tubo((math.cos(a) * 0.9, math.sin(a) * 0.9, 0.30), (math.cos(a) * 0.7, math.sin(a) * 0.7, 0.45), 0.018, 0.018, 1, lados=5)
    p.esfera(0, 0, 1.05, 0.95, 0, lados=20, anillos=12, achat=0.95)
    p.anillo(0, 0, 1.05, 0.96, 0.03, 1, seg=36, plano="xy", lados=5)
    p.anillo(0, 0, 0.55, 0.78, 0.022, 1, seg=32, plano="xy", lados=5)
    p.anillo(0, 0, 1.55, 0.74, 0.022, 1, seg=32, plano="xy", lados=5)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.tubo((math.cos(a) * 0.30, math.sin(a) * 0.30, 1.98), (math.cos(a) * 0.96, math.sin(a) * 0.96, 1.05), 0.020, 0.020, 1)
    for k in range(8):
        a = 2 * math.pi * k / 8 + 0.2
        p.caja_rot(math.cos(a) * 0.93, math.sin(a) * 0.93, 0.78, 0.22, 0.05, 0.06, a + math.pi / 2, 3 if k % 2 else 2)
    p.cil(0, 0.90, 0.80, 0.30, 0.28, 0.06, 1, lados=16)                         # escotilla
    p.tubo((0, 0.94, 1.05), (0, 1.02, 1.05), 0.36, 0.34, 1, lados=16)
    p.tubo((0, 1.02, 1.05), (0, 1.04, 1.05), 0.30, 0.30, 3, lados=16)
    p.tubo((0, 1.04, 1.05), (0, 1.10, 1.05), 0.08, 0.08, 1, lados=8)
    for k in range(4):
        a = math.pi / 2 * k
        p.tubo((0, 1.08, 1.05), (math.cos(a) * 0.22, 1.09, 1.05 + math.sin(a) * 0.22), 0.012, 0.012, 1, lados=4)
    for s in (-1, 1):
        p.tubo((s * 0.50, 0.68, 1.30), (s * 0.50, 0.74, 1.30), 0.12, 0.12, 1, lados=12)
        p.tubo((s * 0.50, 0.74, 1.30), (s * 0.50, 0.76, 1.30), 0.085, 0.085, 4, lados=12)
    p.cil(0, 0, 1.95, 0.30, 0.18, 0.14, 1, lados=12)
    p.tubo((0, 0, 2.06), (0, 0, 2.55), 0.014, 0.008, 1, lados=5)
    p.esfera(0, 0, 2.57, 0.03, 7, lados=6, anillos=4)
    for k in range(5):
        p.caja_rot(-0.4 + k * 0.2, -0.90, 0.9 + (k % 2) * 0.2, 0.12, 0.02, 0.24, 0.0, 5)
    p.cil(0, -0.55, 0.20, 0.30, 0.30, 0.16, 2, lados=10)                          # tobera
    p.cil(0, -0.55, 0.20, 0.22, 0.22, 0.02, 5, lados=10)
    return p.objeto("deco_capsula_escape")


def nave_ligera():
    p = Pieza([CASCO, METAL, LUZ_CIAN, VIDRIO, OXIDO, NEGRO, ROJO, AMARILLO])
    caza_pieza(p, 1.10, 4.6, 0, 1, 2, 3, 1)
    S = 4.6
    for (x, y) in ((-0.55, 0.0), (0.55, 0.0), (0.0, 1.3), (0.0, -1.4)):                        # tren de aterrizaje
        p.tubo((x * 0.7, y * 0.7, 1.35), (x, y, 0.10), 0.060, 0.045, 1)
        p.tubo((x * 0.85, y * 0.85, 0.90), (x * 1.05, y * 1.05, 0.55), 0.03, 0.03, 1, lados=6)
        p.cil(x, y, 0.0, 0.26, 0.26, 0.10, 5, lados=12)
        p.cil(x, y, 0.10, 0.16, 0.16, 0.06, 1, lados=10)
    for s in (-1, 1):                                                                          # detalles de casco
        for k in range(5):
            p.caja(s * (0.6 + k * 0.32), 0.0 + (k % 2) * 0.1, 1.10 + 0.075 * S + 0.02, 0.24, 0.9, 0.012, 5 if k % 2 else 4)
        p.caja(s * 2.40, -0.9, 1.10 + 0.06 * S, 0.06, 0.5, 0.14, 6)
        p.caja(s * 2.05, 0.8, 1.10 + 0.02 * S, 0.30, 0.08, 0.05, 7)
        p.caja(s * 0.46, -1.86, 1.10 + 0.05 * S, 0.10, 0.10, 0.44, 5)
    p.esfera(0.0, 0.10, 1.10 + 0.16 * S + 0.05, 0.36, 3, lados=12, anillos=7, achat=0.75)
    p.tubo((0.0, 0.10, 1.10 + 0.16 * S + 0.02), (0.0, 0.10, 1.10 + 0.16 * S + 0.05), 0.40, 0.40, 1, lados=14)
    p.caja(0.0, 0.85, 1.10 + 0.09 * S, 0.30, 0.9, 0.05, 6)
    for k in range(6):
        p.caja(-0.22 + k * 0.088, 1.05, 1.10 + 0.093 * S + 0.03, 0.05, 0.5, 0.006, 7 if k % 2 else 5)
    p.tubo((0.0, 1.9, 1.10 + 0.07 * S), (0.0, 2.6, 1.10 + 0.06 * S), 0.03, 0.02, 1, lados=6)
    p.tubo((0.0, 2.2, 1.10 + 0.07 * S), (0.0, 2.2, 1.10 + 0.20 * S), 0.012, 0.010, 1, lados=4)
    p.caja(0.0, -2.20, 1.10 + 0.06 * S, 0.05, 0.6, 0.22, 6)
    return p.objeto("deco_nave_ligera")


# ============================== TEMATICO ==============================

def altar():
    p = Pieza([PIEDRA, GRIS_PIEDRA, RUNA, NEGRO, METAL, FUEGO, ORO_VIEJO])
    p.caja(0, 0, 0.0, 2.20, 1.60, 0.14, 1)
    p.caja(0, 0, 0.14, 1.90, 1.30, 0.14, 0)
    p.caja(0, 0, 0.28, 1.60, 1.00, 0.14, 1)
    p.caja(0, 0, 0.42, 1.24, 0.68, 0.46, 0)
    p.caja(0, 0, 0.88, 1.40, 0.82, 0.10, 3)
    p.caja(0, 0, 0.98, 1.20, 0.62, 0.02, 1)
    p.caja(0, 0.316, 0.55, 1.0, 0.012, 0.24, 3)
    for k in range(7):                                                              # runas en el frente
        p.caja(-0.42 + k * 0.14, 0.324, 0.62 + (k % 3) * 0.04, 0.04, 0.008, 0.10 - (k % 2) * 0.04, 2)
        p.caja(-0.42 + k * 0.14, 0.324, 0.58, 0.09, 0.008, 0.012, 2)
    for k in range(6):
        p.caja(-0.90 + k * 0.36, 0.702, 0.10, 0.12, 0.008, 0.02, 2)
    p.anillo(0, 0, 0.995, 0.24, 0.010, 2, seg=28, plano="xy", lados=4)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.tubo((math.cos(a) * 0.24, math.sin(a) * 0.24, 0.995), (math.cos((a + 2.5)) * 0.24, math.sin(a + 2.5) * 0.24, 0.995), 0.006, 0.006, 2, lados=4)
    p.esfera(0, 0, 1.24, 0.10, 2, lados=10, anillos=6)
    p.tubo((0, 0, 1.00), (0, 0, 1.14), 0.02, 0.02, 4)
    for s in (-1, 1):
        for t in (-1, 1):
            x, y = s * 0.95, t * 0.62
            p.caja(x, y, 0.14, 0.24, 0.24, 1.35, 1)
            p.caja(x, y, 1.49, 0.32, 0.32, 0.08, 0)
            p.cil(x, y, 1.57, 0.10, 0.14, 0.12, 4, lados=8)
            p.lamina((x, y, 1.66), (0, 0, 1), 0.10, 0.28, 0.02, 5, punta=0.1)
            p.lamina((x, y, 1.66), (0.02, 0, 1), 0.10, 0.20, 0.02, 5, punta=0.1)
            p.caja(x, y + (0.13 if t > 0 else -0.13) , 0.60, 0.05, 0.008, 0.30, 2)
    return p.objeto("deco_altar")


def monumento():
    p = Pieza([PIEDRA, GRIS_PIEDRA, ORO_VIEJO, FUEGO, NEGRO, VERDE, LUZ])
    p.caja(0, 0, 0.0, 2.00, 2.00, 0.12, 1)
    p.caja(0, 0, 0.12, 1.60, 1.60, 0.12, 0)
    p.caja(0, 0, 0.24, 1.20, 1.20, 0.14, 1)
    p.hexa([(-0.30, -0.30, 0.38), (0.30, -0.30, 0.38), (0.30, 0.30, 0.38), (-0.30, 0.30, 0.38),
            (-0.14, -0.14, 3.10), (0.14, -0.14, 3.10), (0.14, 0.14, 3.10), (-0.14, 0.14, 3.10)], 1)
    p.hexa([(-0.14, -0.14, 3.10), (0.14, -0.14, 3.10), (0.14, 0.14, 3.10), (-0.14, 0.14, 3.10),
            (0.0, 0.0, 3.50), (0.0, 0.0, 3.50), (0.0, 0.0, 3.50), (0.0, 0.0, 3.50)], 0)
    for z in (0.90, 1.70, 2.50):
        p.caja(0, 0, z, 0.60 - z * 0.10, 0.60 - z * 0.10, 0.04, 2)
    p.caja(0, 0.245, 0.95, 0.42, 0.012, 0.30, 2)
    for k in range(5):
        p.caja(0, 0.256, 1.10 - k * 0.055 + 0.04, 0.30 - (k % 2) * 0.06, 0.006, 0.014, 4)
    for s in (-1, 1):
        p.caja(s * 0.85, 0, 0.26, 0.20, 0.60, 0.50, 1)
        p.cil(s * 0.85, 0, 0.76, 0.16, 0.20, 0.10, 2, lados=10)
        p.cil(s * 0.85, 0, 0.86, 0.19, 0.19, 0.014, 3, lados=10)
        for k in range(5):
            a = k * 1.3
            p.lamina((s * 0.85 + math.cos(a) * 0.04, math.sin(a) * 0.04, 0.88), (math.cos(a) * 0.15, math.sin(a) * 0.15, 1.0), 0.08, 0.26 + 0.05 * (k % 2), 0.02, 3, punta=0.1)
    p.anillo(0, 0.20, 0.62, 0.14, 0.012, 5, seg=16, plano="xz", lados=4)
    for k in range(10):
        p.caja(-0.80 + k * 0.18, 0.86, 0.14, 0.05, 0.05, 0.05 + 0.04 * (k % 3), 5)
    return p.objeto("deco_monumento")


def reservado_cantina():
    p = Pieza([CUERO_ROJO, METAL, MADERA_OSC, NEGRO, VIDRIO, LUZ, ORO_VIEJO, CASCO])
    R = 1.35
    a0, a1 = math.radians(-20), math.radians(200)
    n = 11
    for k in range(n):
        a = a0 + (a1 - a0) * (k + 0.5) / n
        w = (a1 - a0) / n * R * 1.02
        cx, cy = math.cos(a) * R, math.sin(a) * R - 0.30
        p.caja_rot(cx, cy, 0.0, 0.05, w, 0.14, a, 1)
        p.caja_rot(cx * 0.97, cy * 0.97 + 0.0, 0.14, 0.62, w, 0.14, a, 0)                                # asiento
        p.caja_rot(math.cos(a) * (R + 0.36), math.sin(a) * (R + 0.36) - 0.30, 0.14, 0.14, w, 1.10, a, 0)      # respaldo alto
        p.caja_rot(math.cos(a) * (R + 0.36), math.sin(a) * (R + 0.36) - 0.30, 1.24, 0.16, w, 0.05, a, 6)
        if k % 2 == 0:
            p.cil(math.cos(a) * (R + 0.28), math.sin(a) * (R + 0.28) - 0.30, 0.62, 0.04, 0.04, 0.014, 6, lados=8)
    p.cil(0, -0.30, 0.0, 0.34, 0.30, 0.05, 1, lados=14)
    p.cil(0, -0.30, 0.05, 0.10, 0.08, 0.60, 1, lados=10)
    p.cil(0, -0.30, 0.64, 0.66, 0.66, 0.06, 2, lados=24)
    p.cil(0, -0.30, 0.70, 0.60, 0.60, 0.012, 3, lados=24)
    p.anillo(0, -0.30, 0.715, 0.62, 0.012, 6, seg=28, lados=4)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.cil(math.cos(a) * 0.26, math.sin(a) * 0.26 - 0.30, 0.71, 0.035, 0.030, 0.10, 4, lados=8)
    p.cil(0.0, -0.30, 0.71, 0.05, 0.05, 0.16, 7, lados=8)
    p.esfera(0.0, -0.30, 0.90, 0.07, 5, lados=8, anillos=5)
    p.caja(-0.25, -0.05, 0.71, 0.10, 0.06, 0.03, 7)
    p.caja(0, -1.78, 0.14, 0.04, 0.02, 0.02, 5)
    return p.objeto("deco_reservado_cantina")


def plataforma_meditacion():
    p = Pieza([PIEDRA, GRIS_PIEDRA, LUZ_CIAN, TELA, METAL, HUESO, NEGRO, HOLO])
    p.cil(0, 0, 0.0, 1.50, 1.46, 0.10, 1, lados=32)
    p.cil(0, 0, 0.10, 1.34, 1.30, 0.10, 0, lados=32)
    p.cil(0, 0, 0.20, 1.14, 1.10, 0.06, 1, lados=32)
    p.cil(0, 0, 0.26, 1.10, 1.10, 0.012, 6, lados=32)
    for r, m in ((1.04, 2), (0.80, 2), (0.56, 2), (0.32, 2)):
        p.anillo(0, 0, 0.275, r, 0.010, m, seg=40, lados=4)
    for k in range(16):
        a = 2 * math.pi * k / 16
        p.tubo((math.cos(a) * 0.32, math.sin(a) * 0.32, 0.275), (math.cos(a) * 1.04, math.sin(a) * 1.04, 0.275), 0.004, 0.004, 2, lados=4)
    for k in range(24):
        a = 2 * math.pi * k / 24
        p.caja_rot(math.cos(a) * 1.40, math.sin(a) * 1.40, 0.10, 0.10, 0.03, 0.05, a + math.pi / 2, 2 if k % 2 else 3)
    p.cil(0, 0, 0.26, 0.30, 0.26, 0.14, 3, lados=20)
    p.esfera(0, 0, 0.40, 0.25, 3, lados=14, anillos=7, achat=0.35)
    p.cil(0, 0, 0.30, 0.34, 0.34, 0.02, 4, lados=20)
    for k in range(4):
        a = math.pi / 2 * k + math.pi / 4
        x, y = math.cos(a) * 0.95, math.sin(a) * 0.95
        p.cil(x, y, 0.26, 0.07, 0.05, 0.10, 4, lados=8)
        p.cil(x, y, 0.36, 0.08, 0.08, 0.02, 4, lados=8)
        p.tubo((x, y, 0.38), (x, y, 0.52), 0.005, 0.003, 5, lados=4)
        cadena(p, [(x, y, 0.52), (x + 0.03, y, 0.68), (x - 0.02, y + 0.02, 0.82), (x + 0.03, y, 0.98)], 0.012, 0.030, 7, lados=4)
    p.cil(0.62, -0.20, 0.26, 0.09, 0.08, 0.10, 1, lados=12)                          # servicio de te
    for k in range(3):
        p.cil(0.80, -0.20 + k * 0.10, 0.26, 0.030, 0.026, 0.045, 5, lados=8)
    p.anillo(0, 0, 1.20, 0.52, 0.007, 7, seg=30, plano="xz", lados=3)
    p.esfera(0.52, 0, 1.20, 0.035, 7, lados=8, anillos=5)
    return p.objeto("deco_plataforma_meditacion")


def litera():
    p = Pieza([METAL, TELA, TELA2, MADERA, LUZ, NEGRO, ROJO, CASCO])
    for sx in (-0.50, 0.50):
        for sy in (-1.0, 1.0):
            p.tubo((sx, sy, 0.0), (sx, sy, 2.00), 0.036, 0.036, 0)
            p.esfera(sx, sy, 2.02, 0.04, 0, lados=8, anillos=5)
    for z in (0.30, 1.20):
        p.caja(0, 0, z, 1.06, 2.06, 0.06, 3)
        p.caja(0, 0.02, z + 0.06, 0.96, 1.90, 0.14, 2)
        p.caja(0, 0.30, z + 0.20, 0.98, 1.30, 0.04, 1)
        p.caja(0, 0.30, z + 0.20, 0.98, 0.12, 0.05, 6) if z > 1 else None
        p.caja(0, -0.78, z + 0.20, 0.60, 0.34, 0.10, 2)
        p.caja(0, -1.04, z + 0.06, 1.06, 0.06, 0.36, 3)
        p.caja(-0.53, 0.0, z + 0.06, 0.04, 1.70, 0.16, 3)
    p.caja(0.53, 0.0, 1.32, 0.04, 1.70, 0.20, 3)
    p.tubo((-0.30, 1.04, 0.2), (-0.30, 1.04, 1.30), 0.020, 0.020, 0)
    p.tubo((0.30, 1.04, 0.2), (0.30, 1.04, 1.30), 0.020, 0.020, 0)
    for k in range(5):
        p.tubo((-0.30, 1.04, 0.36 + k * 0.24), (0.30, 1.04, 0.36 + k * 0.24), 0.014, 0.014, 0, lados=6)
    p.caja(-0.53, -0.80, 0.90, 0.02, 0.44, 0.12, 4)                                # luz de lectura
    p.caja(-0.545, -0.80, 0.94, 0.006, 0.36, 0.04, 4)
    p.caja(0.53, -0.86, 0.60, 0.06, 0.30, 0.34, 7)                                 # estante
    p.caja(0.53, -0.86, 0.94, 0.08, 0.32, 0.03, 3)
    p.caja(0.56, -0.86, 0.70, 0.04, 0.24, 0.20, 5)
    for x in (-0.50, 0.50):
        p.tubo((x, -1.0, 1.10), (x, 1.0, 1.10), 0.014, 0.014, 0, lados=6)
    p.caja(0, 1.03, 1.78, 0.30, 0.02, 0.20, 5)
    return p.objeto("deco_litera")


CATALOGO.extend([
    ("estandarte", estandarte, "Estandarte de clan", "arte", "suelo", "ambos"),
    ("bonsai", bonsai, "Bonsái", "plantas", "suelo", "interior"),
    ("columna", columna, "Columna de piedra", "arquitectura", "suelo", "ambos"),
    ("arco", arco, "Arco de entrada", "arquitectura", "suelo", "exterior"),
    ("muro_bajo", muro_bajo, "Muro bajo de piedra", "arquitectura", "suelo", "exterior"),
    ("glorieta", glorieta, "Glorieta", "arquitectura", "suelo", "exterior"),
    ("tienda", tienda, "Tienda de campaña", "arquitectura", "suelo", "exterior"),
    ("andamio", andamio, "Andamio", "arquitectura", "suelo", "exterior"),
    ("colector_humedad", colector_humedad, "Colector de humedad", "taller", "suelo", "exterior"),
    ("moto_flotante", moto_flotante, "Moto flotante", "vehiculos", "suelo", "exterior"),
    ("capsula_escape", capsula_escape, "Cápsula de escape", "vehiculos", "suelo", "exterior"),
    ("nave_ligera", nave_ligera, "Nave ligera aterrizada", "vehiculos", "suelo", "exterior"),
    ("altar", altar, "Altar antiguo", "tematico", "suelo", "ambos"),
    ("monumento", monumento, "Monumento conmemorativo", "tematico", "suelo", "exterior"),
    ("reservado_cantina", reservado_cantina, "Reservado de cantina", "salon", "suelo", "interior"),
    ("plataforma_meditacion", plataforma_meditacion, "Plataforma de meditación", "tematico", "suelo", "ambos"),
    ("litera", litera, "Litera", "dormitorio", "suelo", "interior"),
])
