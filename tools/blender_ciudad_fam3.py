# Edificios extra (2 por familia) y paletas de planta baja. Se ejecuta con exec desde
# blender_ciudad.py despues de las familias 1 y 2 y de los props.

import math

# ---------------------------------------------------------------- CRISTAL
def co_jardines():
    e = Edif("jardines", 42, 42)
    e.plinto(40, 40)
    z = 0.0
    for k, (s, h) in enumerate(((38, 34), (34, 30), (30, 30), (26, 28), (20, 26))):
        e.caja(0, 0, z, s, s, h, CO_GL if k % 2 == 0 else CO_GL2, lod=True)
        z += h
        e.caja(0, 0, z, s + 6, s + 6, 1.0, CO_HO)                              # terraza que asoma
        e.caja(0, 0, z + 1.0, s + 5, s + 5, 0.5, CO_VERDE)
        for i in range(-2, 3):
            e.cil(i * s / 5.5, s / 2 + 2.2, z + 1.5, 1.1, 0.9, 2.2, CO_VERDE, 6)
            e.cil(i * s / 5.5, -s / 2 - 2.2, z + 1.5, 1.1, 0.9, 2.2, CO_VERDE, 6)
        e.banda(0, 0, z - 1.6, s + 6, s + 6, neon(CO_NE[3]), 0.5, 0.0)
    e.antena(0, 0, z, 30, CO_MT)
    return e


def co_mercado():
    e = Edif("mercado", 48, 40)
    e.plinto(46, 38)
    e.caja(0, 0, 0, 46, 36, 16, CO_HO, lod=True)
    for i in range(-4, 5):
        e.caja(i * 5.0, -18.3, 2, 3.0, 0.4, 7, neon(CO_NE[(i + 4) % 5]))
    e.cupula(0, 0, 16, 20, 12, CO_GL2, 20, 5)
    for k in range(10):
        a = 2 * math.pi * k / 10
        e.viga((math.cos(a) * 1.5, math.sin(a) * 1.5, 27.5), (math.cos(a) * 19.5, math.sin(a) * 19.5, 16.5), 0.3, CO_MT)
    e.cil(0, 0, 27, 1.4, 1.4, 6, CO_MT, 8)
    e.cil(0, 0, 33, 3.6, 3.6, 0.6, neon(CO_NE[0]), 12)
    e.antena(0, 0, 33.6, 18, CO_MT, 0.4, True)
    e.caja(-15, 6, 16, 8, 8, 30, CO_GL, lod=True)
    return e


# ---------------------------------------------------------------- MARMOL
def na_cascada():
    e = Edif("cascada", 34, 30)
    e.plinto(32, 28)
    e.caja(0, 0, 0, 30, 26, 60, NA_M, lod=True)
    e.caja(0, 0, 60, 24, 22, 60, NA_M2, lod=True)
    e.caja(0, 0, 120, 18, 18, 36, NA_M, lod=True)
    for z in (60, 120):
        e.banda(0, 0, z - 2, 30 if z == 60 else 24, 26 if z == 60 else 22, NA_C, 2.4, 0.9)
    for (x, z0, h) in ((-6, 30, 90), (0, 40, 80), (6, 30, 90)):                  # cascada de agua por la fachada
        e.caja(x, -13.3, z0, 2.6, 0.3, h, neon(AGUA))
    e.cil(0, -16, 0, 6.0, 6.0, 1.0, NA_M, 14)
    e.cil(0, -16, 0.9, 5.5, 5.5, 0.12, neon(AGUA), 14)
    e.cil(0, 0, 156, 6.5, 6.5, 4, NA_M, 12)
    e.cupula(0, 0, 160, 7.4, 9, NA_T, 12, 4)
    e.antena(0, 0, 169, 12, NA_O, 0.3, True)
    return e


def na_arco():
    e = Edif("arco_triunfal", 46, 26)
    e.plinto(44, 24)
    for sx in (-1, 1):
        e.caja(sx * 15, 0, 0, 12, 20, 96, NA_M, lod=True)
        e.banda(sx * 15, 0, 60, 12, 20, NA_C, 2.2, 0.7)
        e.cil(sx * 15, 0, 96, 5.6, 5.6, 6, NA_M2, 10)
        e.cupula(sx * 15, 0, 102, 6.4, 8, NA_T, 10, 4)
        e.antena(sx * 15, 0, 110, 10, NA_O, 0.25, True)
    e.caja(0, 0, 70, 20, 18, 20, NA_M2, lod=True)                              # dintel
    arco = 8
    for k in range(arco):
        a = math.pi * k / arco
        b = math.pi * (k + 1) / arco
        pts = [(math.cos(a) * 8, -9.4, 70 + math.sin(a) * 8), (math.cos(b) * 8, -9.4, 70 + math.sin(b) * 8),
               (math.cos(b) * 8, 9.4, 70 + math.sin(b) * 8), (math.cos(a) * 8, 9.4, 70 + math.sin(a) * 8)]
        e.poly(pts, (0.03, 0.03, 0.035, 0.0), (0, 0, 70 + 4))
    e.banda(0, 0, 88, 20, 18, NA_C, 2.0, 0.8)
    e.banda(0, 0, 90, 20, 18, neon(NA_ON), 0.5, 0.9)
    e.cupula(0, 0, 90, 8, 7, NA_T, 12, 4)
    return e


# ---------------------------------------------------------------- ADOBE
def ta_taberna():
    e = Edif("taberna", 50, 40)
    e.plinto(48, 38)
    e.caja(0, 0, 0, 46, 36, 24, TA_A, lod=True)
    e.caja(-6, 4, 24, 30, 24, 16, TA_A2, lod=True)
    ta_vigas(e, 0, 0, 46, 36, 20, 4.6)
    e.parapeto(0, 0, 47, 37, 24, TA_A2, 1.4, 1.1)
    e.cil(-6, 4, 40, 12, 12, 3, TA_A2, 16)
    e.cupula(-6, 4, 43, 12.5, 11, TA_D, 16, 5)
    for (x, y, r) in ((14, -8, 4.5), (16, 10, 3.5)):
        e.cil(x, y, 24, r + 0.3, r + 0.3, 2, TA_A2, 10)
        e.cupula(x, y, 26, r, r * 0.9, TA_D, 10, 3)
    e.plato(-16, -10, 24, 3.0, TA_V)
    for k in range(5):
        e.hexa([(-20 + k * 8, -18.3, 5.5), (-14 + k * 8, -18.3, 5.5), (-14 + k * 8, -18.3, 5.5), (-20 + k * 8, -18.3, 5.5),
                (-20 + k * 8, -22.0, 3.8), (-14 + k * 8, -22.0, 3.8), (-14 + k * 8, -22.0, 3.85), (-20 + k * 8, -22.0, 3.85)],
               TA_TELA if k % 2 == 0 else (0.5 * 0.86, 0.5 * 0.80, 0.5 * 0.66, 0.05))
    return e


def ta_tres_torres():
    e = Edif("tres_torres", 46, 30)
    e.plinto(44, 28)
    e.caja(0, 0, 0, 44, 26, 18, TA_A, lod=True)
    for k, (x, h, s) in enumerate(((-14, 96, 12), (0, 122, 13), (14, 84, 11))):
        e.caja(x, 0, 18, s, s, h, TA_A if k % 2 == 0 else TA_A2, lod=True)
        ta_vigas(e, x, 0, s, s, 18 + h * 0.45, 4.0)
        e.parapeto(x, 0, s + 1, s + 1, 18 + h, TA_A2, 1.2, 1.0)
        e.cil(x, 0, 18 + h + 1.2, s * 0.32, s * 0.32, 3, TA_A2, 8)
        e.cupula(x, 0, 18 + h + 4.2, s * 0.36, s * 0.3, TA_D, 8, 3)
    e.caja(-7, 0, 66, 4, 5, 3.4, TA_A2)                                        # pasarelas entre torres
    e.caja(7, 0, 54, 4, 5, 3.4, TA_A2)
    e.antena(0, 0, 148, 16, TA_V, 0.3, True)
    return e


# ---------------------------------------------------------------- GENERICA
def ge_publicidad():
    e = Edif("publicidad", 30, 30)
    e.plinto(28, 28)
    e.caja(0, 0, 0, 26, 26, 70, GE_GR, lod=True)
    e.caja(0, 0, 70, 20, 20, 60, GE_CH, lod=True)
    e.losas(0, 0, 26, 26, 6, 70, 5.4, GE_PI, 1.3, 0.45)
    e.caja(0, -11.6, 96, 22, 0.8, 26, neon(GE_NE[1]))                          # el cartel gigante
    e.caja(0, 11.6, 96, 22, 0.8, 26, neon(GE_NE[0]))
    e.banda(0, 0, 94, 22, 22, neon(GE_NE[2]), 1.0, 0.6)
    e.antena(0, 0, 130, 34, GE_PI, 0.6)
    e.plato(6, 6, 130, 3.2, GE_PI)
    return e


def ge_fabrica():
    e = Edif("fabrica", 50, 40)
    e.plinto(48, 38)
    e.caja(0, 0, 0, 46, 36, 28, GE_RU, lod=True)
    e.banda(0, 0, 25, 46, 36, GE_PI, 1.0, 0.4)
    for k in range(4):
        x0 = -19 + k * 10
        e.hexa([(x0, -16, 28), (x0 + 10, -16, 28), (x0 + 10, 16, 28), (x0, 16, 28),
                (x0, -16, 36), (x0 + 0.1, -16, 36), (x0 + 0.1, 16, 36), (x0, 16, 36)], GE_CH)
        e.caja(x0 + 0.05, 0, 30, 0.2, 30, 5.5, (0.10, 0.20, 0.25, 0.6))
    for k, (x, y, h) in enumerate(((-16, 10, 62), (-8, 12, 74), (0, 10, 56))):
        e.cil(x, y, 28, 3.0, 2.6, h - 28, GE_PI, 10, lod=(k == 1))
        e.cil(x, y, h, 3.2, 3.2, 0.7, neon(GE_NE[2]), 10)
        e.caja(x, y, h + 0.7, 1.3, 1.3, 1.3, baliza())
    for (x, y) in ((16, 10), (20, -6)):
        e.tanque(x, y, 28, 4.2, 6, GE_CH)
    e.caja(0, -18.4, 6, 30, 0.6, 1.0, neon(GE_NE[2]))
    return e


# ---------------------------------------------------------------- BASALTO
def mu_catedral():
    e = Edif("catedral", 50, 34)
    e.plinto(48, 32)
    e.caja(0, 0, 0, 46, 22, 44, MU_B2, lod=True)
    e.banda(0, 0, 38, 46, 22, neon(MU_LV), 0.7, 0.3)
    for k in range(5):
        x = -18 + k * 9
        e.contrafuerte(x, -17, x, -11.5, 0, 34, 3.4, MU_B)
        e.contrafuerte(x, 17, x, 11.5, 0, 34, 3.4, MU_B)
    for sx in (-1, 1):
        e.caja(sx * 20, 0, 0, 10, 12, 96, MU_B, lod=True)
        e.tronco(sx * 20, 0, 96, 10, 12, 4, 4, 30, MU_B2)
        e.cono(sx * 20, 0, 126, 2.2, 44, MU_B, 5)
        for z in (30, 58, 84):
            e.caja(sx * 20, -6.2, z, 1.0, 0.3, 10, neon(MU_LV))
    e.tronco(0, 0, 44, 22, 12, 4, 4, 20, MU_B, lod=True)
    e.caja(0, -11.2, 0, 8, 0.6, 16, MU_M)
    e.cil(0, -11.6, 14, 4.0, 4.0, 0.5, neon(MU_LV), 10)
    return e


def mu_cuernos():
    e = Edif("cuernos", 40, 40)
    e.plinto(38, 38)
    e.caja(0, 0, 0, 34, 34, 40, MU_B2, lod=True)
    e.banda(0, 0, 36, 34, 34, neon(MU_LV), 0.7, 0.3)
    for sx in (-1, 1):
        prev = (sx * 12, 0, 40)
        for k in range(1, 9):
            t = k / 8
            p = (sx * (12 + 8 * math.sin(t * math.pi * 0.85)), 0, 40 + 120 * t - 20 * t * t)
            e.tubo(prev, p, 6.0 * (1 - (k - 1) / 9) + 0.6, 6.0 * (1 - k / 9) + 0.6, MU_B, 6)
            prev = p
        e.cono(prev[0], 0, prev[2], 1.2, 10, neon(MU_LV), 5)
    e.caja(0, 0, 40, 10, 10, 30, MU_B, lod=True)
    e.cil(0, 0, 70, 5, 5, 1.0, neon(MU_LV), 8)
    e.antena(0, 0, 71, 24, MU_M, 0.5, True)
    return e


CRISTAL += [co_jardines, co_mercado]
MARMOL += [na_cascada, na_arco]
ADOBE += [ta_taberna, ta_tres_torres]
GENERICA += [ge_publicidad, ge_fabrica]
BASALTO += [mu_catedral, mu_cuernos]

# Paletas de la planta baja por familia.
PB_PAL = {
    "adobe": dict(toldos=[TA_TELA, (0.42, 0.36, 0.26, 0.05)], letreros=[(1.0, 0.6, 0.2), (0.3, 0.7, 0.9)], vitrina=(0.5, 0.36, 0.16)),
    "marmol": dict(toldos=[NA_T, NA_O], letreros=[NA_ON, (0.6, 0.9, 0.7)], vitrina=(0.6, 0.5, 0.3)),
    "cristal": dict(toldos=[(0.09, 0.10, 0.12, 0.0), (0.12, 0.14, 0.18, 0.0)], letreros=[CO_NE[0], CO_NE[1], CO_NE[2]], vitrina=(0.2, 0.5, 0.6)),
    "generica": dict(toldos=[(0.35, 0.09, 0.14, 0.0), (0.12, 0.28, 0.30, 0.0)], letreros=GE_NE, vitrina=(0.5, 0.3, 0.1)),
    "basalto": dict(toldos=[(0.06, 0.06, 0.07, 0.0), (0.43, 0.33, 0.03, 0.0)], letreros=[MU_LV, (1.0, 0.5, 0.1)], vitrina=(0.6, 0.15, 0.03)),
}
