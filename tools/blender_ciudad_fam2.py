# Familias 3, 4 y 5: ADOBE (adobe y cupulas), GENERICA (industrial apilada, estilo Nar Shaddaa)
# y BASALTO (basalto gotico con lava, al modo de los templos sith de SWTOR).

import math

# ---------------------------------------------------------------- ADOBE
TA_A = (0.235, 0.165, 0.095, 0.26)
TA_A2 = (0.290, 0.205, 0.120, 0.20)
TA_D = (0.265, 0.190, 0.110, 0.0)
TA_V = (0.075, 0.05, 0.035, 0.0)          # vigas de madera
TA_AZ = (0.08, 0.20, 0.27, 0.15)          # azulejo azul
TA_TELA = (0.30, 0.09, 0.05, 0.05)
TA_LUZ = (1.0, 0.70, 0.30)


def ta_vigas(e, cx, cy, sx, sy, z, paso=4.0):
    n = int(sx / paso)
    for i in range(n):
        x = cx - sx / 2 + paso * (i + 0.5)
        e.viga((x, cy - sy / 2 - 1.8, z), (x, cy - sy / 2 + 0.3, z), 0.35, TA_V)
        e.viga((x, cy + sy / 2 + 1.8, z), (x, cy + sy / 2 - 0.3, z), 0.35, TA_V)
    m = int(sy / paso)
    for i in range(m):
        y = cy - sy / 2 + paso * (i + 0.5)
        e.viga((cx - sx / 2 - 1.8, y, z), (cx - sx / 2 + 0.3, y, z), 0.35, TA_V)
        e.viga((cx + sx / 2 + 1.8, y, z), (cx + sx / 2 - 0.3, y, z), 0.35, TA_V)


def ta_torre():
    e = Edif("torre_adobe", 34, 34)
    e.plinto(32, 32)
    z = 0.0
    for k, (s, h, off) in enumerate(((30, 36, 0), (25, 30, 1.5), (20, 26, -1.0), (14, 22, 1.0))):
        e.caja(off, 0, z, s, s, h, TA_A if k % 2 == 0 else TA_A2, lod=True)
        e.parapeto(off, 0, s + 1.2, s + 1.2, z + h, TA_A2, 1.6, 1.2)
        ta_vigas(e, off, 0, s, s, z + h - 3.0)
        e.caja(off, -s / 2 - 0.1, z + 2, 5, 0.4, 7, TA_V)                     # puertas y ventanas hondas
        z += h
    e.cil(-2, 2, z, 4.2, 4.2, 4, TA_A2, 10)
    e.cupula(-2, 2, z + 4, 4.6, 4.2, TA_D, 10, 3)
    e.antena(4, -3, z, 10, TA_V, 0.3, False)
    return e


def ta_minarete():
    e = Edif("minarete", 26, 26)
    e.plinto(24, 24)
    e.caja(0, 0, 0, 24, 24, 20, TA_A, lod=True)
    for sx in (-1, 1):
        e.cil(sx * 8, 7, 20, 3.4, 3.4, 3, TA_A2, 10)
        e.cupula(sx * 8, 7, 23, 3.8, 3.4, TA_D, 10, 3)
    e.cil(0, 0, 20, 9.5, 7.5, 80, TA_A, 12, lod=True)
    for z in (46, 72):
        e.cil(0, 0, z, 10.4, 10.4, 1.4, TA_A2, 12)
        for k in range(8):
            a = k * math.pi / 4
            e.cil(math.cos(a) * 9.8, math.sin(a) * 9.8, z + 1.4, 0.4, 0.4, 3, TA_V, 4)
    e.cil(0, 0, 100, 8.6, 8.6, 2.5, TA_A2, 12)
    e.cupula(0, 0, 102.5, 8.0, 9, TA_D, 12, 4)
    e.cono(0, 0, 111.5, 0.7, 12, TA_V, 5)
    e.caja(0, 0, 123.5, 1.2, 1.2, 1.2, baliza(TA_LUZ))
    return e


def ta_cupulas():
    e = Edif("bloque_cupulas", 44, 36)
    e.plinto(42, 34)
    e.caja(0, 0, 0, 40, 32, 42, TA_A, lod=True)
    e.banda(0, 0, 38, 40, 32, TA_AZ, 1.2, 0.35)
    ta_vigas(e, 0, 0, 40, 32, 34)
    e.parapeto(0, 0, 41, 33, 42, TA_A2, 1.6, 1.2)
    for (x, y, r) in ((-10, 4, 9.5), (9, 6, 7.5), (8, -8, 6.0)):
        e.cil(x, y, 42, r + 0.4, r + 0.4, 3.5, TA_A2, 14)
        e.cupula(x, y, 45.5, r, r * 0.9, TA_D, 14, 4)
        e.cono(x, y, 45.5 + r * 0.9, 0.6, 5, TA_V, 5)
    e.tanque(-14, -10, 42, 2.4, 3.0, TA_V)
    e.caja(-19.6, 0, 8, 0.5, 14, 10, TA_TELA)
    return e


def ta_palacio():
    e = Edif("palacio_hutt", 50, 50)
    e.plinto(48, 48)
    z = 0.0
    for k, (s, h) in enumerate(((46, 20), (36, 17), (26, 15))):
        e.caja(0, 0, z, s, s, h, TA_A if k % 2 == 0 else TA_A2, lod=True)
        e.parapeto(0, 0, s + 1, s + 1, z + h, TA_A2, 1.4, 1.1)
        ta_vigas(e, 0, 0, s, s, z + h - 2.5, 5.0)
        z += h
    e.cil(0, 0, z, 15, 15, 12, TA_A, 16, lod=True)
    e.cupula(0, 0, z + 12, 17, 18, TA_D, 16, 5)
    e.cono(0, 0, z + 30, 0.8, 12, TA_V, 5)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.cil(sx * 20, sy * 20, 20, 4.5, 4.5, 6, TA_A2, 10)
            e.cupula(sx * 20, sy * 20, 26, 5.0, 4.6, TA_D, 10, 3)
    e.plato(10, 10, z, 3.0, TA_V)
    e.plato(-9, 12, z, 2.4, TA_V)
    return e


def ta_vaporizadora():
    e = Edif("vaporizadora", 34, 34)
    e.plinto(32, 32)
    e.caja(0, 0, 0, 30, 30, 34, TA_A, lod=True)
    e.caja(0, 0, 34, 24, 24, 26, TA_A2, lod=True)
    e.parapeto(0, 0, 25, 25, 60, TA_A2, 1.4, 1.0)
    ta_vigas(e, 0, 0, 30, 30, 30)
    for i in range(-1, 2):
        for j in range(-1, 2):
            if i == 0 and j == 0:
                continue
            x, y = i * 7.5, j * 7.5
            e.cil(x, y, 60, 0.7, 0.55, 30, TA_V, 6)
            for z in (68, 76, 84):
                e.cil(x, y, z, 2.1, 2.1, 0.25, TA_V, 8)
            e.cono(x, y, 90, 0.9, 3, TA_V, 6)
    e.tanque(0, 0, 60, 3.2, 4.0, TA_A2)
    e.caja(0, 0, 70, 1.4, 1.4, 1.4, baliza(TA_LUZ))
    return e


def ta_escalonado():
    e = Edif("escalonado", 46, 46)
    e.plinto(44, 44)
    z = 0.0
    for k, s in enumerate((44, 38, 32, 26, 20)):
        e.caja(0, 0, z, s, s, 18, TA_A if k % 2 == 0 else TA_A2, lod=True)
        e.parapeto(0, 0, s + 0.6, s + 0.6, z + 18, TA_A2, 1.0, 0.9)
        z += 18
    for k in range(9):                                                      # escalera exterior
        e.caja(-16, -(22 + (9 - k) * 2.4 - 1.2), 0, 5, 2.4, (k + 1) * 2.0, TA_A2)
    e.cil(0, 0, z, 6, 5, 6, TA_A2, 10)
    e.cupula(0, 0, z + 6, 6.5, 6, TA_AZ, 10, 3)
    e.antena(8, 8, z, 14, TA_V, 0.3, True)
    e.caja(20, -20, 12, 0.5, 12, 5, TA_TELA)
    return e


def ta_casa_torre():
    e = Edif("casa_torre", 26, 26)
    e.plinto(24, 24)
    e.caja(0, 0, 0, 22, 22, 86, TA_A, lod=True)
    for z in (22, 46, 70):
        e.parapeto(0, 0, 23.2, 23.2, z, TA_A2, 1.0, 1.0)
        ta_vigas(e, 0, 0, 22, 22, z - 2.0, 4.4)
        e.hexa([(-4.5, -11.4, z - 6.5), (4.5, -11.4, z - 6.5), (4.5, -11.4, z - 6.5), (-4.5, -11.4, z - 6.5),
                (-4.5, -14.4, z - 8.5), (4.5, -14.4, z - 8.5), (4.5, -14.4, z - 8.5), (-4.5, -14.4, z - 8.5)], TA_TELA)
    e.cil(9, 9, 0, 5.4, 5.0, 96, TA_A2, 10, lod=True)
    e.cil(9, 9, 96, 6.4, 6.4, 1.6, TA_A, 10)
    e.cupula(9, 9, 97.6, 6.0, 6.5, TA_D, 10, 3)
    e.cono(9, 9, 104.1, 0.5, 8, TA_V, 5)
    e.tanque(-6, -4, 86, 2.6, 3.2, TA_V)
    return e


def ta_hito():
    e = Edif("hito", 50, 50)
    e.plinto(48, 48)
    e.caja(0, 0, 0, 46, 46, 40, TA_A, lod=True)
    e.banda(0, 0, 36, 46, 46, TA_AZ, 1.6, 0.4)
    ta_vigas(e, 0, 0, 46, 46, 32, 4.6)
    e.parapeto(0, 0, 47, 47, 40, TA_A2, 1.6, 1.2)
    e.caja(0, 0, 40, 30, 30, 90, TA_A2, lod=True)
    ta_vigas(e, 0, 0, 30, 30, 80, 4.2)
    ta_vigas(e, 0, 0, 30, 30, 120, 4.2)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.cil(sx * 14, sy * 14, 40, 4.6, 4.2, 96, TA_A, 10, lod=True)
            e.cil(sx * 14, sy * 14, 136, 5.4, 5.4, 1.4, TA_A2, 10)
            e.cupula(sx * 14, sy * 14, 137.4, 5.0, 5.4, TA_D, 10, 3)
    e.cil(0, 0, 130, 12, 12, 8, TA_A, 16)
    e.cupula(0, 0, 138, 13, 14, TA_D, 16, 5)
    e.cono(0, 0, 152, 0.9, 16, TA_V, 5)
    e.caja(0, 0, 168, 1.4, 1.4, 1.4, baliza(TA_LUZ))
    return e


ADOBE = [ta_torre, ta_minarete, ta_cupulas, ta_palacio, ta_vaporizadora, ta_escalonado, ta_casa_torre, ta_hito]

# ---------------------------------------------------------------- GENERICA
GE_CH = (0.130, 0.125, 0.115, 0.55)
GE_RU = (0.155, 0.090, 0.070, 0.45)
GE_GR = (0.100, 0.105, 0.112, 0.62)
GE_PI = (0.095, 0.095, 0.105, 0.0)
GE_CO = [(0.62 * 0.5, 0.16 * 0.5, 0.12 * 0.5, 0.05), (0.14 * 0.5, 0.28 * 0.5, 0.52 * 0.5, 0.05), (0.16 * 0.5, 0.42 * 0.5, 0.28 * 0.5, 0.05)]
GE_NE = [(0.16, 0.95, 1.00), (1.00, 0.22, 0.60), (1.00, 0.55, 0.10), (0.40, 1.00, 0.38), (0.58, 0.44, 1.00)]


def ge_apilado():
    e = Edif("apilado", 42, 42)
    e.plinto(40, 40)
    z = 0.0
    dims = ((38, 34, 26, 0, 0), (32, 38, 22, 3, -2), (36, 30, 24, -4, 3), (28, 32, 20, 2, 2), (22, 22, 18, -2, -1))
    for k, (sx, sy, h, ox, oy) in enumerate(dims):
        e.caja(ox, oy, z, sx, sy, h, (GE_CH, GE_RU, GE_GR, GE_CH, GE_RU)[k], lod=True)
        e.banda(ox, oy, z + h - 1.4, sx, sy, GE_PI, 1.0, 0.5)
        for i in range(3):
            e.caja(ox - sx / 2 + 5 + i * 8, oy - sy / 2 - 0.9, z + 3, 3.4, 1.8, 2.2, GE_PI)   # aires acondicionados
        z += h
    e.caja(-19.6, -6, 14, 0.9, 16, 6, neon(GE_NE[1]))
    e.caja(0, -18.4, 30, 14, 0.9, 5, neon(GE_NE[0]))
    e.antena(-4, 4, z, 22, GE_PI)
    e.plato(6, -4, z, 3.0, GE_PI)
    return e


def ge_industrial():
    e = Edif("industrial", 40, 40)
    e.plinto(38, 38)
    e.caja(0, 0, 0, 34, 34, 36, GE_RU, lod=True)
    e.caja(-2, 0, 36, 22, 26, 60, GE_CH, lod=True)
    for z in (20, 44, 70):
        e.banda(-2, 0, z, 22, 26, GE_PI, 0.9, 0.5)
    for k, x in enumerate((-8, 2, 10)):
        e.cil(x, 6, 96, 3.4, 3.0, 56, GE_PI, 10, lod=(k == 1))
        e.cil(x, 6, 152, 3.6, 3.6, 0.8, neon(GE_NE[2]), 10)
        e.caja(x, 6, 153, 1.4, 1.4, 1.4, baliza())
    for (x, y) in ((-14, -13), (14, -12), (14, 13)):
        e.tanque(x, y, 36, 5.2, 8, GE_CH)
    e.caja(0, -17.6, 12, 30, 0.6, 1.0, neon(GE_NE[2]))                       # pasarela y luces
    e.viga((-17, -17, 36), (-17, 17, 36), 0.4, GE_PI)
    e.viga((17, -17, 36), (17, 17, 36), 0.4, GE_PI)
    return e


def ge_colmena():
    e = Edif("colmena", 44, 44)
    e.plinto(42, 42)
    e.caja(0, 0, 0, 40, 40, 74, GE_GR, lod=True)
    e.losas(0, 0, 40, 40, 5, 74, 5.2, GE_PI, 1.5, 0.5)
    for f in (-1, 1):
        for i in range(-3, 4):
            e.caja(i * 5.6, f * 21.9, 6, 0.4, 0.4, 66, GE_PI)                # barandillas
            e.caja(f * 21.9, i * 5.6, 6, 0.4, 0.4, 66, GE_PI)
    e.parapeto(0, 0, 40, 40, 74, GE_PI, 1.4, 1.0)
    for (x, y) in ((-12, -10), (10, -12), (-10, 12), (12, 12)):
        e.tanque(x, y, 74, 3.4, 5, GE_CH)
    e.plato(0, 0, 74, 4.0, GE_PI)
    e.caja(0, -21.0, 40, 14, 0.8, 8, neon(GE_NE[3]))
    return e


def ge_antenas():
    e = Edif("antenas", 26, 26)
    e.plinto(24, 24)
    e.caja(0, 0, 0, 22, 22, 90, GE_CH, lod=True)
    e.banda(0, 0, 45, 22, 22, neon(GE_NE[0]), 1.0, 0.3)
    e.caja(0, 0, 90, 12, 12, 6, GE_PI)
    e.cil(0, 0, 96, 1.6, 1.0, 90, GE_PI, 6, lod=True)
    for z in (116, 136, 156):
        e.viga((-7, 0, z), (7, 0, z), 0.3, GE_PI)
        e.viga((0, -7, z + 3), (0, 7, z + 3), 0.3, GE_PI)
    for k in range(4):
        a = k * math.pi / 2 + 0.6
        e.plato(math.cos(a) * 7.5, math.sin(a) * 7.5, 96 + 12 * k, 2.8, GE_PI)
    for (x, y) in ((9, 9), (-9, -9)):
        e.antena(x, y, 90, 26, GE_PI)
    e.caja(0, 0, 186, 1.8, 1.8, 1.8, baliza())
    return e


def ge_silos():
    e = Edif("silos", 42, 42)
    e.plinto(40, 40)
    e.caja(0, 0, 0, 40, 40, 6, GE_PI, lod=True)
    for (x, y, r, h) in ((-10, -10, 9, 60), (10, -10, 9, 84), (-10, 10, 9, 72), (10, 10, 9, 50)):
        e.cil(x, y, 6, r, r, h, GE_CH, 14, lod=True)
        for k in range(1, int(h / 12)):
            e.cil(x, y, 6 + k * 12, r + 0.4, r + 0.4, 0.8, GE_PI, 14)
        e.cono(x, y, 6 + h, r, r * 0.35, GE_PI, 14)
        e.caja(x, y, 6 + h + r * 0.35, 1.2, 1.2, 1.2, baliza())
    e.caja(0, 0, 40, 22, 3, 2, GE_PI)
    e.caja(0, 0, 40, 3, 22, 2, GE_PI)
    e.caja(0, -20.3, 10, 22, 0.6, 1.2, neon(GE_NE[2]))
    return e


def ge_puente():
    e = Edif("puente", 44, 30)
    e.plinto(42, 28)
    e.caja(-12, 0, 0, 16, 16, 96, GE_GR, lod=True)
    e.caja(12, 0, 0, 16, 16, 82, GE_CH, lod=True)
    for (x, top) in ((-12, 96), (12, 82)):
        e.banda(x, 0, top - 2, 16, 16, GE_PI, 1.2, 0.5)
        e.antena(x, 0, top, 18, GE_PI)
    for z, c in ((40, 0), (64, 1)):
        e.caja(0, 0, z, 10, 6, 5, GE_PI, lod=True)
        e.caja(0, 0, z + 5, 10.4, 6.4, 0.8, neon(GE_NE[c]))
    e.caja(-20.6, 0, 20, 0.9, 5, 44, neon(GE_NE[1]))                          # cartel vertical enorme
    e.caja(20.6, 0, 30, 0.9, 5, 36, neon(GE_NE[4]))
    return e


def ge_almacen():
    e = Edif("almacen", 46, 38)
    e.plinto(44, 36)
    e.caja(0, 0, 0, 44, 34, 38, GE_RU, lod=True)
    e.banda(0, 0, 34, 44, 34, GE_PI, 1.0, 0.4)
    for k in range(4):
        e.caja(-16 + k * 10.6, -17.4, 0, 8, 0.6, 12, GE_PI)                  # portones
        e.caja(-16 + k * 10.6, -17.7, 12, 8.4, 0.3, 0.8, neon(GE_NE[2]))
    # contenedores apilados en la azotea
    for (x, y, z, c) in ((-12, 0, 38, 0), (-2, 0, 38, 1), (-7, 0, 44.5, 2), (10, -6, 38, 2), (10, 6, 38, 0)):
        e.caja(x, y, z, 9, 4.6, 6.4, GE_CO[c], lod=(z == 38))
    # grua pluma
    e.caja(18, 12, 38, 2, 2, 30, GE_PI)
    e.viga((18, 12, 66), (-4, 12, 66), 0.5, GE_PI)
    e.viga((18, 12, 66), (18, 12, 72), 0.4, GE_PI)
    e.caja(-4, 12, 60, 0.6, 0.6, 6, GE_PI)
    e.caja(18, 12, 72, 1.4, 1.4, 1.4, baliza())
    return e


def ge_hito():
    e = Edif("hito", 46, 46)
    e.plinto(44, 44)
    z = 0.0
    dims = ((42, 40, 30, 0, 0), (36, 36, 28, 3, 2), (40, 30, 26, -3, -2), (32, 34, 30, 2, 3), (26, 26, 34, 0, 0), (18, 18, 40, 0, 0))
    for k, (sx, sy, h, ox, oy) in enumerate(dims):
        e.caja(ox, oy, z, sx, sy, h, (GE_CH, GE_RU, GE_GR)[k % 3], lod=True)
        e.banda(ox, oy, z + h - 1.5, sx, sy, neon(GE_NE[k % 5]) if k % 2 else GE_PI, 1.2, 0.45)
        z += h
    e.caja(0, -22.6, 40, 1.6, 18, 60, neon(GE_NE[1]))                           # el gran cartel
    e.caja(22.6, 0, 60, 1.6, 22, 44, neon(GE_NE[0]))
    for (x, y) in ((6, 6), (-6, -5)):
        e.tanque(x, y, z, 3.4, 5, GE_CH)
    e.antena(0, 0, z, 46, GE_PI, 0.8)
    e.plato(8, -6, z, 3.6, GE_PI)
    return e


GENERICA = [ge_apilado, ge_industrial, ge_colmena, ge_antenas, ge_silos, ge_puente, ge_almacen, ge_hito]

# ---------------------------------------------------------------- BASALTO
MU_B = (0.050, 0.045, 0.050, 0.24)
MU_B2 = (0.085, 0.070, 0.065, 0.18)
MU_M = (0.060, 0.060, 0.070, 0.0)
MU_LV = (1.0, 0.30, 0.05)
MU_CR = (0.55, 0.15, 1.0)


def mu_aguja():
    e = Edif("aguja", 34, 34)
    e.plinto(32, 32)
    e.caja(0, 0, 0, 30, 30, 26, MU_B2, lod=True)
    e.tronco(0, 0, 26, 18, 18, 12, 12, 90, MU_B, lod=True)
    e.tronco(0, 0, 116, 12, 12, 6, 6, 40, MU_B2, lod=True)
    e.cono(0, 0, 156, 3.4, 52, MU_B, 6)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.contrafuerte(sx * 22, sy * 22, sx * 8, sy * 8, 0, 60, 4.0, MU_B2)
    for z in (36, 62, 90, 126):
        for f in (-1, 1):
            e.caja(0, f * (9.2 - z * 0.03), z, 1.2, 0.4, 14, neon(MU_LV))       # ranuras de lava
            e.caja(f * (9.2 - z * 0.03), 0, z + 4, 0.4, 1.2, 14, neon(MU_LV))
    e.caja(0, 0, 208, 1.6, 1.6, 1.6, baliza((1.0, 0.25, 0.1)))
    return e


def mu_ciudadela():
    e = Edif("ciudadela", 46, 46)
    e.plinto(44, 44)
    e.caja(0, 0, 0, 44, 44, 44, MU_B2, lod=True)
    e.banda(0, 0, 40, 44, 44, neon(MU_LV), 0.7, 0.3)
    e.parapeto(0, 0, 44, 44, 44, MU_B, 3.0, 2.0)
    e.caja(0, 0, 44, 24, 24, 34, MU_B, lod=True)
    e.parapeto(0, 0, 24, 24, 78, MU_B2, 2.4, 1.6)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.cil(sx * 20, sy * 20, 0, 6.5, 5.8, 66, MU_B, 8, lod=True)
            e.cil(sx * 20, sy * 20, 66, 7.4, 7.4, 3, MU_B2, 8)
            e.cil(sx * 20, sy * 20, 69, 7.0, 7.0, 0.6, neon(MU_LV), 8)
            e.cono(sx * 20, sy * 20, 69.6, 6.2, 12, MU_B, 8)
    e.caja(0, -22.2, 0, 10, 0.8, 17, MU_M)                                    # puerta de la fortaleza
    e.caja(0, -22.5, 16, 10.4, 0.5, 1.0, neon(MU_LV))
    e.antena(0, 0, 80, 26, MU_M, 0.6, True)
    return e


def mu_forja():
    e = Edif("forja", 40, 40)
    e.plinto(38, 38)
    e.caja(0, 0, 0, 36, 36, 36, MU_B2, lod=True)
    e.banda(0, 0, 32, 36, 36, neon(MU_LV), 0.7, 0.3)
    e.caja(0, 0, 36, 22, 26, 26, MU_B, lod=True)
    for k, (x, y, h) in enumerate(((-10, 8, 78), (0, 10, 92), (10, 6, 70))):
        e.cil(x, y, 36, 4.6, 3.8, h, MU_B, 10, lod=(k == 1))
        e.cil(x, y, 36 + h, 5.0, 5.0, 1.6, MU_B2, 10)
        e.cil(x, y, 37.6 + h, 4.0, 4.0, 0.5, neon(MU_LV), 10)
        for z in range(50, int(36 + h), 14):
            e.cil(x, y, z, 4.2, 4.2, 0.7, neon(MU_LV), 10)
    for (x0, y0, x1, y1) in ((-19, -6, -8, 6), (19, -6, 8, 6)):
        e.viga((x0, y0, 30), (x1, y1, 48), 0.9, MU_M)
    e.caja(0, -18.4, 0, 8, 0.8, 8, neon(MU_LV))                               # boca del horno
    e.caja(0, -18.5, 8, 10, 0.5, 1.2, MU_M)
    return e


def mu_obelisco():
    e = Edif("obelisco", 30, 30)
    e.plinto(28, 28)
    for k, s in enumerate((28, 22, 16)):
        e.caja(0, 0, k * 4, s, s, 4, MU_B2)
    e.tronco(0, 0, 12, 12, 12, 5, 5, 130, MU_B, lod=True)
    e.tronco(0, 0, 142, 5, 5, 0.1, 0.1, 22, MU_B)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.viga((sx * 5.6, sy * 5.6, 12), (sx * 2.2, sy * 2.2, 142), 0.35, neon(MU_LV))
    for z in (40, 80, 120):
        e.cil(0, 0, z, 11 - z * 0.05, 11 - z * 0.05, 0.8, neon(MU_LV), 4)
    e.cono(0, 0, 164, 1.2, 12, neon(MU_CR), 5)
    e.caja(0, 0, 176, 1.4, 1.4, 1.4, baliza((1.0, 0.2, 0.1)))
    return e


def mu_contrafuertes():
    e = Edif("contrafuertes", 46, 46)
    e.plinto(44, 44)
    e.caja(0, 0, 0, 34, 34, 68, MU_B, lod=True)
    e.banda(0, 0, 30, 34, 34, neon(MU_LV), 0.7, 0.3)
    e.banda(0, 0, 58, 34, 34, MU_B2, 3.0, 0.9)
    e.parapeto(0, 0, 36, 36, 68, MU_B2, 3.0, 2.0)
    for i in (-1, 0, 1):
        for f in (-1, 1):
            e.contrafuerte(i * 11, f * 24, i * 11, f * 17.5, 0, 52, 5.0, MU_B2)
            e.contrafuerte(f * 24, i * 11, f * 17.5, i * 11, 0, 52, 5.0, MU_B2)
    e.caja(0, 0, 68, 14, 14, 10, MU_M)
    e.cil(0, 0, 78, 6, 6, 1, neon(MU_LV), 8)
    e.antena(0, 0, 79, 18, MU_M, 0.5, True)
    return e


def mu_cristales():
    e = Edif("cristales", 40, 40)
    e.plinto(38, 38)
    e.caja(0, 0, 0, 34, 34, 22, MU_B2, lod=True)
    e.banda(0, 0, 18, 34, 34, neon(MU_CR), 0.7, 0.3)
    cs = ((0, 0, 92, 6.5), (7, 5, 64, 4.6), (-8, 4, 74, 5.0), (3, -9, 50, 4.2), (-5, -8, 58, 4.4),
          (11, -3, 40, 3.4), (-12, -3, 44, 3.6), (0, 10, 46, 3.8), (8, 12, 34, 3.0))
    for k, (x, y, h, r) in enumerate(cs):
        e.cono(x, y, 22, r, h, neon(MU_CR) if k % 3 else neon((0.9, 0.2, 0.3)), 5)
    e.cil(0, 0, 22, 8, 9, 6, MU_B, 6, lod=True)
    e.caja(0, 0, 122, 1.4, 1.4, 1.4, baliza((0.8, 0.3, 1.0)))
    return e


def mu_zigurat():
    e = Edif("zigurat", 46, 46)
    e.plinto(44, 44)
    z = 0.0
    for k, s in enumerate((44, 36, 28, 20, 12)):
        e.caja(0, 0, z, s, s, 14, MU_B if k % 2 == 0 else MU_B2, lod=True)
        e.banda(0, 0, z + 12.2, s, s, neon(MU_LV), 0.6, 0.2)
        z += 14
    for k in range(5):                                                       # gran escalinata frontal
        e.caja(0, -(22 + (5 - k) * 2.0 - 1.0), 0, 8, 2.0, (k + 1) * 2.8, MU_B2)
    e.cil(0, 0, z, 3.6, 3.6, 8, MU_B, 6)
    e.cil(0, 0, z + 8, 4.4, 4.4, 1.0, neon(MU_LV), 6)
    e.caja(0, 0, z + 9, 1.8, 1.8, 1.8, baliza((1.0, 0.25, 0.1)))
    return e


def mu_hito():
    e = Edif("hito", 46, 46)
    e.plinto(44, 44)
    e.caja(0, 0, 0, 42, 42, 50, MU_B2, lod=True)
    e.banda(0, 0, 44, 42, 42, neon(MU_LV), 0.8, 0.3)
    e.caja(0, 0, 50, 28, 28, 80, MU_B, lod=True)
    e.caja(0, 0, 130, 18, 18, 90, MU_B2, lod=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.contrafuerte(sx * 25, sy * 25, sx * 12, sy * 12, 0, 96, 5.0, MU_B2)
            e.contrafuerte(sx * 15, sy * 15, sx * 8, sy * 8, 40, 190, 3.2, MU_B)
    for z in (80, 120, 170):
        e.cil(0, 0, z, 17 - z * 0.03, 17 - z * 0.03, 1.4, neon(MU_LV), 8)
    for f in (-1, 1):
        e.caja(0, f * 14.2, 60, 1.4, 0.5, 60, neon(MU_LV))
        e.caja(f * 14.2, 0, 60, 0.5, 1.4, 60, neon(MU_LV))
    e.cono(0, 0, 220, 9, 90, MU_B, 6)
    e.cil(0, 0, 250, 6, 5.5, 1.2, neon(MU_LV), 6)
    e.caja(0, 0, 310, 1.8, 1.8, 1.8, baliza((1.0, 0.2, 0.1)))
    return e


BASALTO = [mu_aguja, mu_ciudadela, mu_forja, mu_obelisco, mu_contrafuertes, mu_cristales, mu_zigurat, mu_hito]
