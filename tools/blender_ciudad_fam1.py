# Familias 1 y 2: CRISTAL (moderna, cristal y neon; toma de Coruscant/Cristal de SWTOR)
# y MARMOL (marmol, columnas y cupulas verdes, como Theed). Se ejecuta con exec desde
# blender_ciudad.py (usa Edif, neon, baliza, EST de blender_ciudad_base.py).

import math

# ---------------------------------------------------------------- CRISTAL
CO_GL = (0.095, 0.115, 0.150, 0.70)        # torre de cristal
CO_GL2 = (0.125, 0.145, 0.185, 0.55)
CO_HO = (0.165, 0.170, 0.185, 0.32)        # hormigon
CO_MT = (0.20, 0.21, 0.235, 0.0)
CO_VERDE = (0.045, 0.11, 0.05, 0.10)
CO_NE = [(0.16, 0.95, 1.00), (0.58, 0.44, 1.00), (1.00, 0.22, 0.60), (0.40, 1.00, 0.38), (1.00, 0.55, 0.10)]


def co_escalonada():
    e = Edif("escalonada", 40, 40)
    e.plinto(38, 38)
    z = 0.0
    for k, (s, h) in enumerate(((36, 60), (29, 46), (22, 38), (14, 30))):
        e.caja(0, 0, z, s, s, h, CO_GL if k % 2 == 0 else CO_GL2, lod=True)
        e.banda(0, 0, z + h - 2.0, s, s, neon(CO_NE[k % 3]), 1.2, 0.35)
        e.parapeto(0, 0, s, s, z + h, CO_HO, 1.6, 1.0)
        for x in (-s / 2 + 1, s / 2 - 1):
            for y in (-s / 2 + 1, s / 2 - 1):
                e.caja(x, y, z, 1.6, 1.6, h, CO_HO)              # pilares de esquina
        z += h
    e.antena(0, 0, z, 34, CO_MT)
    e.cil(0, 0, z + 20, 2.4, 2.4, 0.8, neon(CO_NE[0]), 10)
    return e


def co_gemelas():
    e = Edif("gemelas", 44, 40)
    e.plinto(42, 38)
    e.caja(0, 0, 0, 42, 36, 18, CO_HO, lod=True)
    e.banda(0, 0, 15, 42, 36, neon(CO_NE[2]), 1.2, 0.3)
    for sx, h in ((-11, 115), (11, 96)):
        e.caja(sx, 0, 18, 15, 15, h, CO_GL, lod=True)
        for k in range(1, 6):
            e.banda(sx, 0, 18 + k * h / 6, 15, 15, CO_HO, 0.7, 0.3)
        e.banda(sx, 0, 18 + h - 2, 15, 15, neon(CO_NE[0]), 1.2, 0.35)
        e.caja(sx, 0, 18 + h, 8, 8, 8, CO_GL2)
        e.antena(sx, 0, 18 + h + 8, 24, CO_MT)
    # pasarela cubierta entre las dos torres
    e.caja(0, 0, 76, 9, 6, 5, CO_GL2, lod=True)
    e.caja(0, 0, 81, 9.6, 6.6, 0.8, neon(CO_NE[1]))
    e.caja(0, 0, 70, 9.6, 6.6, 0.8, CO_HO)
    return e


def co_aletas():
    e = Edif("aletas", 42, 30)
    e.plinto(40, 28)
    e.caja(0, 0, 0, 38, 24, 92, CO_GL2, lod=True)
    for i in range(10):
        x = -18 + i * 4.0
        e.caja(x, -12.6, 0, 0.9, 1.5, 92, CO_HO)
        e.caja(x, 12.6, 0, 0.9, 1.5, 92, CO_HO)
    e.caja(0, -13.2, 40, 30, 0.6, 0.9, neon(CO_NE[0]))
    e.caja(0, 13.2, 62, 30, 0.6, 0.9, neon(CO_NE[0]))
    e.parapeto(0, 0, 38, 24, 92, CO_HO, 1.4, 0.8)
    for (x, y, sx, sy) in ((-10, 0, 10, 14), (9, -2, 12, 8)):     # jardin en la azotea
        e.caja(x, y, 92, sx, sy, 1.0, CO_VERDE)
        e.cil(x, y, 93, 2.6, 2.0, 3.0, CO_VERDE, 8)
    e.plato(12, 6, 92, 3.0, CO_MT)
    return e


def co_aguja():
    e = Edif("aguja", 30, 30)
    e.plinto(28, 28)
    e.caja(0, 0, 0, 24, 24, 50, CO_HO, lod=True)
    e.banda(0, 0, 47, 24, 24, neon(CO_NE[0]), 1.2, 0.3)
    e.tronco(0, 0, 50, 11, 11, 8, 8, 100, CO_GL, lod=True)
    for z in (70, 105, 135):
        e.cil(0, 0, z, 8.5, 8.5, 1.0, CO_MT, 12)
    e.cil(0, 0, 138, 15, 15, 1.4, neon(CO_NE[1]), 16)                  # aro de observacion
    e.cil(0, 0, 139.4, 13, 12, 5.0, CO_GL2, 16, lod=True)
    e.cil(0, 0, 144.4, 14, 14, 1.0, CO_HO, 16)
    e.tronco(0, 0, 150, 8, 8, 4, 4, 30, CO_GL)
    e.antena(0, 0, 180, 42, CO_MT, 0.7)
    return e


def co_cilindro():
    e = Edif("cilindro", 34, 34)
    e.plinto(32, 32)
    e.cil(0, 0, 0, 15, 15, 120, CO_GL, 16, lod=True)
    for k in range(1, 10):
        e.cil(0, 0, k * 12, 16.4, 16.4, 0.9, CO_HO, 16)
    e.cil(0, 0, 60, 16.6, 16.6, 1.0, neon(CO_NE[3]), 16)
    e.cil(0, 0, 120, 19, 19, 1.5, CO_HO, 16)
    e.cil(0, 0, 121.5, 19.2, 19.2, 0.5, neon(CO_NE[0]), 16)              # helipuerto
    e.cil(0, 0, 122, 7, 7, 8, CO_GL2, 12)
    e.caja(0, 0, 130, 4, 4, 1.5, baliza())
    e.antena(0, 0, 130, 16, CO_MT, 0.4, False)
    return e


def co_podio():
    e = Edif("podio", 44, 44)
    e.plinto(42, 42)
    e.caja(0, 0, 0, 42, 42, 14, CO_HO, lod=True)
    for x in (-15, 0, 15):
        e.caja(x, -21.4, 2, 9, 0.5, 7, neon(CO_NE[(int(x) // 15) % 5]))
    e.caja(0, -21.6, 9, 40, 0.5, 1.0, neon(CO_NE[4]))
    e.caja(4, 4, 14, 24, 24, 80, CO_GL, lod=True)
    e.banda(4, 4, 60, 24, 24, neon(CO_NE[1]), 1.2, 0.35)
    e.banda(4, 4, 92, 24, 24, neon(CO_NE[1]), 1.2, 0.35)
    e.caja(-14, -12, 14, 12, 12, 40, CO_GL2, lod=True)
    e.plato(-14, -12, 54, 3.4, CO_MT)
    e.antena(4, 4, 94, 22, CO_MT)
    e.caja(-20.5, 0, 24, 0.8, 22, 10, neon(CO_NE[0]))                     # cartel vertical
    return e


def co_helipuerto():
    e = Edif("helipuerto", 42, 36)
    e.plinto(36, 34)
    e.caja(-4, 0, 0, 26, 26, 92, CO_GL, lod=True)
    e.caja(12, 6, 0, 16, 14, 52, CO_GL2, lod=True)
    for z in (30, 60):
        e.banda(-4, 0, z, 26, 26, CO_HO, 0.8, 0.3)
    e.banda(-4, 0, 88, 26, 26, neon(CO_NE[2]), 1.2, 0.35)
    # plataforma de aterrizaje en voladizo sobre la esquina
    e.caja(16, -8, 90, 22, 22, 1.8, CO_HO)
    e.caja(16, -8, 91.8, 23, 23, 0.4, neon(CO_NE[4]))
    e.cil(16, -8, 92.2, 8, 8, 0.2, CO_MT, 16)
    for (x, y) in ((8, -16), (24, 0), (8, 0), (24, -16)):
        e.viga((x, y, 78), (x, y, 90), 0.5, CO_MT)
    e.antena(-4, 4, 92, 28, CO_MT)
    return e


def co_hito():
    e = Edif("hito", 46, 46)
    e.plinto(44, 44)
    z = 0.0
    for k, (s, h) in enumerate(((42, 70), (34, 66), (26, 56), (18, 46))):
        e.caja(0, 0, z, s, s, h, CO_GL if k % 2 == 0 else CO_GL2, lod=True)
        e.banda(0, 0, z + h - 2, s, s, neon(CO_NE[(k + 1) % 5]), 1.5, 0.4)
        e.banda(0, 0, z + h * 0.5, s, s, CO_HO, 0.8, 0.3)
        z += h
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.caja(sx * 20, sy * 20, 0, 3.5, 3.5, 70, CO_HO)
    e.cil(0, 0, z, 7, 5, 16, CO_GL2, 12)
    e.cil(0, 0, z + 16, 9, 9, 1.4, neon(CO_NE[0]), 12)
    e.antena(0, 0, z + 17, 60, CO_MT, 0.9)
    return e


CRISTAL = [co_escalonada, co_gemelas, co_aletas, co_aguja, co_cilindro, co_podio, co_helipuerto, co_hito]

# ---------------------------------------------------------------- MARMOL
NA_M = (0.285, 0.275, 0.245, 0.40)         # marmol con ventanas
NA_M2 = (0.235, 0.230, 0.205, 0.30)
NA_C = (0.30, 0.29, 0.26, 0.05)            # columnas y cornisas
NA_T = (0.035, 0.185, 0.165, 0.0)          # teja verde
NA_T2 = (0.025, 0.12, 0.11, 0.0)
NA_O = (0.30, 0.22, 0.06, 0.0)             # oro mate
NA_ON = (1.0, 0.78, 0.28)                  # oro encendido
NA_V = (0.05, 0.13, 0.05, 0.08)


def na_columnata(e, cx, cy, sx, y, z0, h, n, r=1.1):
    for i in range(n):
        x = cx - sx / 2 + sx * (i + 0.5) / n
        e.cil(x, y, z0, r * 1.25, r * 1.25, 1.0, NA_C, 8)
        e.cil(x, y, z0 + 1.0, r, r * 0.85, h - 2.0, NA_C, 10)
        e.cil(x, y, z0 + h - 1.0, r * 1.3, r * 1.3, 1.0, NA_C, 8)


def na_torre_cupula():
    e = Edif("torre_cupula", 34, 34)
    e.plinto(32, 32)
    e.caja(0, 0, 0, 30, 30, 56, NA_M, lod=True)
    na_columnata(e, 0, 0, 28, -15.6, 0, 13, 6)
    e.caja(0, -15.2, 13, 30, 1.6, 1.2, NA_C)
    e.banda(0, 0, 52, 30, 30, NA_C, 2.5, 0.8)
    e.banda(0, 0, 54.5, 30, 30, neon(NA_ON), 0.6, 0.9)
    e.caja(0, 0, 56, 24, 24, 38, NA_M2, lod=True)
    e.banda(0, 0, 91, 24, 24, NA_C, 3.0, 0.8)
    e.cil(0, 0, 94, 9.5, 9.5, 9, NA_M, 14)
    e.cupula(0, 0, 103, 10.5, 10, NA_T, 14, 4)
    e.antena(0, 0, 113, 12, NA_O, 0.4, False)
    e.cupula(0, 0, 124, 1.1, 1.6, neon(NA_ON), 8, 2)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.cil(sx * 11, sy * 11, 94, 1.8, 1.8, 6, NA_C, 8)
            e.cupula(sx * 11, sy * 11, 100, 2.0, 3.0, NA_T, 8, 3)
    return e


def na_campanario():
    e = Edif("campanario", 22, 22)
    e.plinto(20, 20)
    e.caja(0, 0, 0, 16, 16, 104, NA_M, lod=True)
    for z in (30, 60, 88):
        e.banda(0, 0, z, 16, 16, NA_C, 2.0, 0.7)
    e.banda(0, 0, 60, 16, 16, neon(NA_ON), 0.5, 0.75)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.caja(sx * 7.6, sy * 7.6, 0, 1.6, 1.6, 100, NA_C)
    e.caja(0, 0, 104, 18, 18, 2.5, NA_C)
    e.cil(0, 0, 106.5, 7.5, 7.5, 12, NA_M2, 12)
    for k in range(6):
        a = k * math.pi / 3
        e.cil(math.cos(a) * 7.0, math.sin(a) * 7.0, 106.5, 0.8, 0.8, 11, NA_C, 6)
    e.cupula(0, 0, 118.5, 9.0, 13, NA_T, 14, 5)
    e.cono(0, 0, 131.5, 2.2, 22, NA_T2, 8)
    e.cil(0, 0, 153, 0.35, 0.35, 8, NA_O, 5)
    e.caja(0, 0, 161, 1.2, 1.2, 1.2, baliza((1.0, 0.8, 0.4)))
    return e


def na_palacio():
    e = Edif("palacio", 50, 40)
    e.plinto(48, 38)
    e.caja(0, 0, 0, 46, 34, 24, NA_M, lod=True)
    e.caja(0, -19, 0, 30, 4, 3, NA_C)                                       # escalinata
    na_columnata(e, 0, -17.5, 30, -17.5, 3, 18, 10, 1.2)
    e.caja(0, -17.5, 21, 34, 5, 2.5, NA_C)
    e.banda(0, 0, 24, 46, 34, NA_C, 2.2, 0.9)
    e.banda(0, 0, 25.5, 46, 34, neon(NA_ON), 0.5, 1.0)
    e.cil(0, 0, 26, 12.5, 12.5, 9, NA_M2, 16, lod=True)
    e.cupula(0, 0, 35, 14, 15, NA_T, 16, 5)
    e.cono(0, 0, 50, 1.6, 8, NA_O, 6)
    for sx in (-1, 1):
        e.cil(sx * 17.5, 4, 26, 6.5, 6.5, 5, NA_M2, 12)
        e.cupula(sx * 17.5, 4, 31, 7.0, 8, NA_T, 12, 4)
        e.cil(sx * 17.5, -8, 26, 3.0, 3.0, 4, NA_M2, 10)
        e.cupula(sx * 17.5, -8, 30, 3.4, 4, NA_T, 10, 3)
    return e


def na_arcos():
    e = Edif("arcos", 40, 40)
    e.plinto(38, 38)
    z = 0.0
    for k, (s, h) in enumerate(((34, 40), (28, 34), (22, 30))):
        e.caja(0, 0, z, s, s, h, NA_M if k % 2 == 0 else NA_M2, lod=True)
        e.banda(0, 0, z + h - 2.5, s, s, NA_C, 2.5, 0.8)
        for f in (-1, 1):                                                 # arcos hundidos
            for i in range(-1, 2):
                e.caja(i * s / 3.6, f * (s / 2 + 0.05), z + 4, 4.2, 0.3, 12, (0.03, 0.03, 0.035, 0.0))
                e.cupula(i * s / 3.6, f * (s / 2 + 0.05), z + 16, 2.1, 2.0, (0.03, 0.03, 0.035, 0.0), 8, 2)
        e.banda(0, 0, z + h, s, s, neon(NA_ON), 0.5, 0.95)
        z += h
    e.tronco(0, 0, z, 26, 26, 6, 6, 24, NA_T, lod=True)
    e.tronco(0, 0, z, 27, 27, 25, 25, 1.4, NA_T2)
    e.cil(0, 0, z + 24, 3.5, 3.5, 3, NA_O, 8)
    e.antena(0, 0, z + 27, 14, NA_O, 0.3, True)
    return e


def na_rotonda():
    e = Edif("rotonda", 38, 38)
    e.plinto(36, 36)
    e.cil(0, 0, 0, 16, 16, 66, NA_M, 20, lod=True)
    for k in range(14):
        a = 2 * math.pi * k / 14
        e.cil(math.cos(a) * 18.2, math.sin(a) * 18.2, 0, 1.1, 1.0, 62, NA_C, 8)
    e.cil(0, 0, 62, 19.5, 19.5, 3.5, NA_C, 20)
    e.cil(0, 0, 65.5, 19.7, 19.7, 0.6, neon(NA_ON), 20)
    e.cil(0, 0, 66, 12.5, 12.0, 38, NA_M2, 16, lod=True)
    e.cil(0, 0, 104, 14.5, 14.5, 2.5, NA_C, 16)
    e.cupula(0, 0, 106.5, 13, 15, NA_T, 16, 5)
    e.cil(0, 0, 121.5, 1.5, 1.2, 8, NA_O, 6)
    e.cupula(0, 0, 129.5, 1.5, 2.2, neon(NA_ON), 8, 2)
    return e


def na_gemelas():
    e = Edif("gemelas", 42, 30)
    e.plinto(40, 28)
    e.caja(0, 0, 0, 40, 26, 16, NA_M, lod=True)
    na_columnata(e, 0, -13.6, 34, -13.6, 0, 14, 8)
    for sx in (-1, 1):
        e.caja(sx * 12, 0, 16, 13, 13, 86, NA_M2, lod=True)
        e.banda(sx * 12, 0, 64, 13, 13, NA_C, 2.0, 0.6)
        e.banda(sx * 12, 0, 100, 13, 13, NA_C, 2.4, 0.7)
        e.cil(sx * 12, 0, 102.4, 5.6, 5.6, 6, NA_M, 10)
        e.cupula(sx * 12, 0, 108.4, 6.4, 8, NA_T, 12, 4)
        e.antena(sx * 12, 0, 116.4, 10, NA_O, 0.3, True)
    e.caja(0, 0, 66, 12, 9, 6, NA_M, lod=True)                            # arco que une las torres
    e.cupula(0, -4.6, 72, 4.8, 4.0, NA_T, 10, 3)
    e.caja(0, 0, 64.5, 12.4, 9.4, 1.2, neon(NA_ON))
    return e


def na_terrazas():
    e = Edif("terrazas", 44, 44)
    e.plinto(42, 42)
    z = 0.0
    for k, s in enumerate((42, 35, 28, 21)):
        h = 26.0
        e.caja(0, 0, z, s, s, h, NA_M if k % 2 == 0 else NA_M2, lod=True)
        e.banda(0, 0, z + h - 1.5, s, s, NA_C, 1.5, 0.6)
        z += h
        ext_ = s + 1.2
        e.caja(0, 0, z, ext_, ext_, 0.6, NA_V)                              # jardin en la terraza
        for i in range(-3, 4):
            e.cil(i * s / 7.5, -s / 2 + 1.0, z + 0.6, 0.55, 0.5, 3.0, NA_C, 6)
            e.cil(i * s / 7.5, s / 2 - 1.0, z + 0.6, 0.55, 0.5, 3.0, NA_C, 6)
        for (x, y, r) in ((s * 0.28, s * 0.28, 2.4), (-s * 0.28, s * 0.22, 1.9), (s * 0.05, -s * 0.3, 2.1)):
            e.cupula(x, y, z + 0.6, r, r * 1.1, NA_V, 8, 3)
    e.cil(0, 0, z + 0.6, 6.5, 6.5, 8, NA_M, 12)
    e.cupula(0, 0, z + 8.6, 7.4, 9, NA_T, 12, 4)
    e.antena(0, 0, z + 17, 10, NA_O, 0.3, True)
    return e


def na_hito():
    e = Edif("hito", 50, 50)
    e.plinto(48, 48)
    e.caja(0, 0, 0, 46, 46, 34, NA_M, lod=True)
    na_columnata(e, 0, -23.6, 40, -23.6, 0, 20, 10, 1.4)
    e.banda(0, 0, 32, 46, 46, NA_C, 2.5, 0.9)
    e.caja(0, 0, 34, 22, 22, 170, NA_M2, lod=True)
    for z in (70, 110, 150, 190):
        e.banda(0, 0, z, 22, 22, NA_C, 2.4, 0.9)
    e.banda(0, 0, 110, 22, 22, neon(NA_ON), 0.6, 1.0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            x, y = sx * 17, sy * 17
            e.caja(x, y, 34, 8, 8, 90, NA_M, lod=True)
            e.banda(x, y, 120, 8, 8, NA_C, 2.0, 0.6)
            e.cil(x, y, 124, 3.6, 3.6, 4, NA_M2, 10)
            e.cupula(x, y, 128, 4.2, 6, NA_T, 10, 3)
            e.antena(x, y, 134, 8, NA_O, 0.25, False)
    e.cil(0, 0, 204, 9, 9, 8, NA_M, 14)
    e.cupula(0, 0, 212, 10, 12, NA_T, 14, 5)
    e.cono(0, 0, 224, 1.6, 30, NA_O, 6)
    e.caja(0, 0, 254, 1.6, 1.6, 1.6, baliza((1.0, 0.8, 0.4)))
    return e


MARMOL = [na_torre_cupula, na_campanario, na_palacio, na_arcos, na_rotonda, na_gemelas, na_terrazas, na_hito]
