# Mobiliario urbano y centros de plaza por estilo (farolas, bancos, arboles, puestos, fuentes,
# monumentos). Mismo formato que los edificios: color de vertice para el shader de la ciudad.
# Se ejecuta con exec desde blender_ciudad.py, DESPUES de las familias (usa sus colores).
#
# Categorias que espera PlanetCity.gd: farola, banco, arbol, centro, puesto. Origen: base del objeto
# a nivel de suelo; el "frente" (lado del banco donde uno se sienta) mira a -Y de Blender.

import math

VERDE = (0.045, 0.115, 0.05, 0.0)
VERDE2 = (0.06, 0.15, 0.06, 0.0)
TIERRA = (0.10, 0.07, 0.05, 0.0)
AGUA = (0.10, 0.45, 0.60)


def esfera(e, x, y, z, r, col, lados=8):
    """Esfera de dos cupulas (arriba y abajo)."""
    e.cupula(x, y, z, r, r * 0.95, col, lados, 3)
    e.cupula(x, y, z, r, -r * 0.95, col, lados, 3)


# ---------------------------------------------------------------- ADOBE
def p_ta_farola():
    e = Edif("farola", 3, 3)
    e.caja(0, 0, 0, 0.7, 0.7, 0.5, TA_A2)
    e.tubo((0, 0, 0.5), (0, 0, 7.2), 0.20, 0.13, TA_V, 6)
    e.viga((0, 0, 7.0), (1.3, 0, 7.4), 0.09, TA_V)
    e.viga((1.3, 0, 7.4), (1.3, 0, 6.9), 0.03, TA_V)
    e.caja(1.3, 0, 6.1, 0.5, 0.5, 0.8, neon(TA_LUZ))
    e.cono(1.3, 0, 6.9, 0.45, 0.4, TA_V, 4)
    return e


def p_ta_banco():
    e = Edif("banco", 3, 1.2)
    e.caja(0, 0, 0, 2.4, 0.8, 0.5, TA_A2)
    e.caja(0, 0.32, 0.5, 2.4, 0.16, 0.55, TA_A2)
    e.caja(0, 0, 0.5, 2.5, 0.85, 0.08, TA_A)
    return e


def p_ta_palma():
    e = Edif("palma", 6, 6)
    e.tubo((0, 0, 0), (0.7, 0.2, 7.2), 0.32, 0.17, (0.11, 0.075, 0.05, 0.0), 6)
    for k in range(8):
        a = 2 * math.pi * k / 8
        e.tubo((0.7, 0.2, 7.2), (0.7 + math.cos(a) * 3.2, 0.2 + math.sin(a) * 3.2, 6.0), 0.13, 0.02, VERDE2, 4)
    for k in range(3):
        e.caja(0.6 + 0.3 * k - 0.3, 0.2, 6.7 - 0.2, 0.28, 0.28, 0.28, (0.16, 0.10, 0.04, 0.0))
    return e


def p_ta_arbusto():
    e = Edif("arbusto", 4, 4)
    for k in range(6):
        a = 2 * math.pi * k / 6
        e.tubo((0, 0, 0), (math.cos(a) * 0.9, math.sin(a) * 0.9, 1.9 + 0.3 * (k % 2)), 0.09, 0.03, (0.12, 0.09, 0.05, 0.0), 4)
    for (x, y, z, r) in ((0, 0, 1.2, 0.9), (0.7, 0.4, 1.5, 0.6), (-0.6, -0.5, 1.3, 0.65)):
        esfera(e, x, y, z, r, (0.09, 0.13, 0.06, 0.0))
    return e


def p_ta_vaporizador():
    e = Edif("vaporizadores", 8, 8)
    e.cil(0, 0, 0, 2.2, 2.0, 0.7, TA_A2, 10)
    for (x, y, h) in ((0, 0, 11.0), (2.6, 0.8, 7.5), (-2.2, -1.2, 8.5)):
        e.cil(x, y, 0.7, 0.55, 0.45, 1.0, TA_V, 8)
        e.tubo((x, y, 1.2), (x, y, h), 0.22, 0.16, TA_V, 6)
        for z in (h * 0.35, h * 0.55, h * 0.75):
            e.cil(x, y, z, 1.25, 1.25, 0.08, TA_V, 10)
        e.cono(x, y, h, 0.4, 1.0, TA_V, 6)
    e.cil(0, 0, 11.8, 0.4, 0.4, 0.4, baliza(TA_LUZ), 6)
    return e


def p_ta_pozo():
    e = Edif("pozo", 10, 10)
    e.cil(0, 0, 0, 3.6, 3.4, 1.3, TA_A, 12)
    e.cil(0, 0, 1.25, 2.8, 2.8, 0.08, neon((0.10, 0.35, 0.50)), 12)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        e.viga((math.cos(a) * 3.3, math.sin(a) * 3.3, 1.3), (math.cos(a) * 3.3, math.sin(a) * 3.3, 4.4), 0.16, TA_V)
    e.cil(0, 0, 4.4, 4.6, 0.2, 1.5, TA_TELA, 8)
    e.caja(3.9, 0, 0, 0.8, 0.8, 0.9, TA_V)
    return e


def p_ta_puesto():
    e = Edif("puesto", 5, 4)
    e.caja(0, 0, 0.9, 3.0, 1.2, 0.12, TA_V)
    e.caja(0, 0, 0, 2.8, 1.0, 0.9, TA_A2)
    for (x, y) in ((-1.5, -1.2), (1.5, -1.2), (-1.5, 1.2), (1.5, 1.2)):
        e.viga((x, y, 0), (x, y, 2.7), 0.07, TA_V)
    e.hexa([(-1.9, 1.4, 2.9), (1.9, 1.4, 2.9), (1.9, 1.4, 2.9), (-1.9, 1.4, 2.9),
            (-1.9, -1.8, 2.2), (1.9, -1.8, 2.2), (1.9, -1.8, 2.25), (-1.9, -1.8, 2.25)], TA_TELA)
    for x in (-1.9, 1.9):
        e.cil(x, 1.9, 0, 0.32, 0.32, 0.8, TA_V, 8)
    e.caja(0, 0, 1.02, 0.5, 0.5, 0.4, neon(TA_LUZ))
    return e


TA_PROPS = [("farola", p_ta_farola), ("banco", p_ta_banco), ("arbol", p_ta_palma), ("arbol", p_ta_arbusto),
            ("centro", p_ta_vaporizador), ("centro", p_ta_pozo), ("puesto", p_ta_puesto)]


# ---------------------------------------------------------------- MARMOL
def p_na_farola():
    e = Edif("farola", 3, 3)
    e.cil(0, 0, 0, 0.42, 0.34, 0.6, NA_M, 8)
    e.tubo((0, 0, 0.6), (0, 0, 6.6), 0.16, 0.11, NA_O, 8)
    e.cil(0, 0, 6.4, 0.25, 0.25, 0.14, NA_O, 8)
    for s in (-1, 1):
        e.viga((0, 0, 6.5), (s * 0.9, 0, 6.9), 0.05, NA_O)
        e.caja(s * 0.9, 0, 6.9, 0.36, 0.36, 0.5, neon(NA_ON))
        e.cupula(s * 0.9, 0, 7.4, 0.3, 0.3, NA_O, 8, 2)
    return e


def p_na_banco():
    e = Edif("banco", 3, 1.2)
    e.caja(0, 0, 0.45, 2.3, 0.65, 0.12, NA_M)
    for s in (-1, 1):
        e.caja(s * 0.9, 0, 0, 0.35, 0.6, 0.45, NA_M2)
        e.caja(s * 1.1, 0.28, 0.45, 0.14, 0.14, 0.65, NA_M2)
    e.caja(0, 0.28, 0.85, 2.3, 0.12, 0.24, NA_M)
    return e


def p_na_topiario():
    e = Edif("topiario", 3, 3)
    e.caja(0, 0, 0, 1.4, 1.4, 0.6, NA_M)
    e.caja(0, 0, 0.6, 1.2, 1.2, 0.08, TIERRA)
    e.cil(0, 0, 0.68, 0.14, 0.12, 1.2, (0.11, 0.075, 0.05, 0.0), 6)
    esfera(e, 0, 0, 2.4, 1.1, VERDE)
    esfera(e, 0, 0, 3.7, 0.7, VERDE2)
    return e


def p_na_arbol():
    e = Edif("arbol", 8, 8)
    e.tubo((0, 0, 0), (0.2, 0, 4.2), 0.34, 0.2, (0.11, 0.075, 0.05, 0.0), 6)
    for (x, y, z, r) in ((0.2, 0, 5.4, 2.7), (1.6, 0.8, 4.6, 1.7), (-1.5, -0.6, 4.7, 1.8), (0.2, 1.5, 6.4, 1.6)):
        esfera(e, x, y, z, r, VERDE if (x + y) < 1 else VERDE2, 9)
    return e


def p_na_fuente():
    e = Edif("fuente", 18, 18)
    e.cil(0, 0, 0, 7.4, 7.4, 1.0, NA_M, 20)
    e.cil(0, 0, 0.9, 6.7, 6.7, 0.12, neon(AGUA), 20)
    e.cil(0, 0, 1.0, 1.4, 1.1, 2.6, NA_M2, 12)
    e.cil(0, 0, 3.6, 3.4, 3.2, 0.5, NA_M, 14)
    e.cil(0, 0, 4.0, 3.0, 3.0, 0.1, neon(AGUA), 14)
    e.cil(0, 0, 4.1, 0.5, 0.4, 1.6, NA_M, 8)
    e.cono(0, 0, 5.6, 0.5, 2.0, neon(AGUA), 6)
    for k in range(8):
        a = 2 * math.pi * k / 8
        e.cono(math.cos(a) * 6.4, math.sin(a) * 6.4, 1.0, 0.16, 1.5, neon(AGUA), 5)
        e.cil(math.cos(a) * 7.6, math.sin(a) * 7.6, 0, 0.3, 0.3, 1.5, NA_C, 6)
    return e


def p_na_templete():
    e = Edif("templete", 14, 14)
    e.cil(0, 0, 0, 6.0, 6.0, 0.4, NA_M, 16)
    e.cil(0, 0, 0.4, 5.4, 5.4, 0.4, NA_M2, 16)
    for k in range(8):
        a = 2 * math.pi * k / 8
        e.cil(math.cos(a) * 4.5, math.sin(a) * 4.5, 0.8, 0.42, 0.36, 5.2, NA_C, 8)
    e.cil(0, 0, 6.0, 5.2, 5.2, 0.5, NA_C, 16)
    e.cil(0, 0, 6.5, 5.3, 5.3, 0.12, neon(NA_ON), 16)
    e.cupula(0, 0, 6.6, 5.0, 3.4, NA_T, 16, 5)
    e.cono(0, 0, 10.0, 0.25, 2.2, NA_O, 5)
    e.cil(0, 0, 0.8, 1.1, 1.0, 1.4, NA_M, 8)          # pedestal y estatua
    e.cil(0, 0, 2.2, 0.42, 0.34, 2.0, NA_M2, 8)
    e.cupula(0, 0, 4.2, 0.34, 0.34, NA_M2, 8, 3)
    return e


def p_na_puesto():
    e = Edif("puesto", 5, 5)
    e.caja(0, 0, 0, 3.2, 3.2, 0.5, NA_M)
    for (x, y) in ((-1.4, -1.4), (1.4, -1.4), (-1.4, 1.4), (1.4, 1.4)):
        e.cil(x, y, 0.5, 0.16, 0.14, 2.6, NA_C, 8)
    e.tronco(0, 0, 3.1, 3.8, 3.8, 0.4, 0.4, 1.3, NA_T)
    e.cil(0, 0, 4.4, 0.2, 0.05, 0.7, NA_O, 6)
    e.caja(0, -1.3, 0.5, 2.4, 0.5, 0.9, NA_M2)
    e.caja(0, -1.3, 1.4, 2.4, 0.2, 0.06, neon(NA_ON))
    return e


NA_PROPS = [("farola", p_na_farola), ("banco", p_na_banco), ("arbol", p_na_topiario), ("arbol", p_na_arbol),
            ("centro", p_na_fuente), ("centro", p_na_templete), ("puesto", p_na_puesto)]


# ---------------------------------------------------------------- CRISTAL
def p_co_farola():
    e = Edif("farola", 3, 3)
    e.cil(0, 0, 0, 0.3, 0.2, 0.5, CO_HO, 8)
    e.tubo((0, 0, 0.5), (0, 0, 8.0), 0.15, 0.10, CO_MT, 8)
    e.viga((0, 0, 7.9), (1.6, 0, 8.3), 0.08, CO_MT)
    e.caja(1.6, 0, 8.1, 1.4, 0.24, 0.16, neon(CO_NE[0]))
    e.caja(0, 0, 3.0, 0.32, 0.32, 0.1, neon(CO_NE[0]))
    return e


def p_co_banco():
    e = Edif("banco", 3, 1.2)
    e.caja(0, 0, 0.42, 2.4, 0.7, 0.14, CO_HO)
    for s in (-1, 1):
        e.caja(s * 1.05, 0, 0, 0.3, 0.6, 0.42, CO_MT)
    e.caja(0, 0.3, 0.56, 2.4, 0.1, 0.5, CO_GL2)
    e.caja(0, 0, 0.3, 2.2, 0.5, 0.05, neon(CO_NE[1]))
    return e


def p_co_arbol():
    e = Edif("arbol_cristal", 3, 3)
    e.caja(0, 0, 0, 1.7, 1.7, 0.8, CO_GL2)
    e.caja(0, 0, 0.8, 1.5, 1.5, 0.06, TIERRA)
    e.cil(0, 0, 0.86, 0.12, 0.09, 2.0, (0.10, 0.09, 0.08, 0.0), 6)
    esfera(e, 0, 0, 3.1, 1.0, VERDE2)
    e.caja(0, -0.86, 0.3, 1.2, 0.03, 0.1, neon(CO_NE[2]))
    return e


def p_co_columna_verde():
    e = Edif("jardin_vertical", 3, 3)
    e.cil(0, 0, 0, 1.0, 1.0, 0.4, CO_HO, 12)
    e.cil(0, 0, 0.4, 0.85, 0.85, 4.6, VERDE2, 12)
    for z in (1.2, 2.6, 4.0):
        e.cil(0, 0, z, 1.0, 1.0, 0.1, neon(CO_NE[3]), 12)
    e.cupula(0, 0, 5.0, 0.85, 0.5, VERDE, 12, 2)
    return e


def p_co_holo():
    e = Edif("holo", 10, 10)
    e.cil(0, 0, 0, 3.2, 3.0, 0.8, CO_HO, 14)
    e.cil(0, 0, 0.8, 2.6, 2.6, 0.12, neon(CO_NE[0]), 14)
    e.cil(0, 0, 0.9, 0.7, 0.5, 0.9, CO_MT, 8)
    e.cil(0, 0, 1.8, 0.09, 0.09, 8.5, neon(CO_NE[1]), 6)
    for k, (r, z) in enumerate(((3.0, 3.0), (2.4, 4.6), (1.8, 6.2), (1.2, 7.8))):
        e.cil(0, 0, z, r, r, 0.14, neon(CO_NE[k % 3]), 18)
    e.caja(0, 0, 10.4, 0.6, 0.6, 0.6, baliza((0.3, 0.9, 1.0)))
    return e


def p_co_pilono():
    e = Edif("pilono", 8, 8)
    for k, s in enumerate((6, 4.6, 3.4)):
        e.caja(0, 0, k * 0.35, s, s, 0.35, CO_HO)
    e.tronco(0, 0, 1.05, 2.4, 2.4, 0.8, 0.8, 15, CO_GL, lod=False)
    for sx in (-1, 1):
        for sy in (-1, 1):
            e.viga((sx * 1.15, sy * 1.15, 1.05), (sx * 0.4, sy * 0.4, 16.05), 0.09, neon(CO_NE[0]))
    e.caja(0, 0, 16.5, 0.9, 0.9, 0.9, baliza((0.3, 0.9, 1.0)))
    return e


def p_co_quiosco():
    e = Edif("quiosco", 5, 4)
    e.caja(0, 0, 0, 3.2, 2.4, 0.2, CO_HO)
    e.caja(0, 0, 0.2, 3.0, 2.2, 2.4, CO_GL)
    e.caja(0, 0, 2.6, 3.8, 3.0, 0.16, CO_HO)
    e.caja(0, 0, 2.55, 3.9, 3.1, 0.05, neon(CO_NE[0]))
    e.caja(0, -1.15, 0.2, 2.4, 0.16, 1.0, CO_MT)
    return e


CO_PROPS = [("farola", p_co_farola), ("banco", p_co_banco), ("arbol", p_co_arbol), ("arbol", p_co_columna_verde),
            ("centro", p_co_holo), ("centro", p_co_pilono), ("puesto", p_co_quiosco)]


# ---------------------------------------------------------------- GENERICA
def p_ge_farola():
    e = Edif("farola", 3, 3)
    e.cil(0, 0, 0, 0.35, 0.3, 0.5, GE_PI, 8)
    e.tubo((0, 0, 0.5), (0, 0, 8.0), 0.16, 0.12, GE_CH, 6)
    e.viga((-1.0, 0, 7.9), (1.0, 0, 7.9), 0.07, GE_PI)
    for s in (-1, 1):
        e.caja(s * 1.0, 0, 7.4, 0.5, 0.5, 0.55, neon(GE_NE[2]))
    e.caja(0, -0.2, 4.6, 0.9, 0.08, 0.6, neon(GE_NE[3]))
    return e


def p_ge_banco():
    e = Edif("banco", 3, 1.2)
    e.caja(0, 0, 0.45, 2.3, 0.6, 0.1, (0.15, 0.10, 0.06, 0.0))
    e.caja(0, 0.26, 0.6, 2.3, 0.08, 0.5, (0.15, 0.10, 0.06, 0.0))
    for s in (-1, 1):
        e.caja(s * 1.0, 0, 0, 0.12, 0.6, 0.45, GE_PI)
        e.caja(s * 1.0, 0.26, 0.45, 0.12, 0.12, 0.65, GE_PI)
    return e


def p_ge_barril_planta():
    e = Edif("barril_planta", 3, 3)
    e.cil(0, 0, 0, 0.6, 0.6, 1.0, GE_RU, 10)
    e.cil(0, 0, 0.3, 0.63, 0.63, 0.06, GE_PI, 10)
    e.cil(0, 0, 0.7, 0.63, 0.63, 0.06, GE_PI, 10)
    esfera(e, 0, 0, 1.5, 0.9, VERDE, 8)
    return e


def p_ge_arbol():
    e = Edif("arbol", 6, 6)
    e.cil(0, 0, 0, 0.9, 0.9, 0.5, GE_PI, 8)
    e.tubo((0, 0, 0.5), (0.1, 0, 3.4), 0.2, 0.12, (0.10, 0.07, 0.05, 0.0), 6)
    for (x, y, z, r) in ((0, 0, 4.0, 1.6), (0.9, 0.5, 3.4, 1.0), (-0.9, -0.4, 3.5, 1.0)):
        esfera(e, x, y, z, r, VERDE2, 8)
    return e


def p_ge_columna_cartel():
    e = Edif("columna_cartel", 8, 8)
    e.cil(0, 0, 0, 2.2, 2.0, 1.0, GE_PI, 12)
    e.cil(0, 0, 1.0, 1.7, 1.7, 15.0, GE_CH, 12)
    for k, z in enumerate((4.0, 8.0, 12.0)):
        e.cil(0, 0, z, 2.3, 2.3, 1.5, neon(GE_NE[(k + 1) % 5]), 12)
    e.cil(0, 0, 16.0, 2.0, 2.0, 0.5, GE_PI, 12)
    e.antena(0, 0, 16.5, 5.0, GE_PI, 0.2, True)
    return e


def p_ge_cisterna():
    e = Edif("cisterna", 9, 9)
    for a in (0.8, 2.4, 3.9, 5.5):
        e.tubo((math.cos(a) * 3.6, math.sin(a) * 3.6, 0), (math.cos(a) * 2.6, math.sin(a) * 2.6, 6.0), 0.22, 0.2, GE_PI, 5)
    e.cil(0, 0, 6.0, 3.6, 3.6, 4.8, GE_RU, 14)
    e.cono(0, 0, 10.8, 3.7, 1.6, GE_CH, 14)
    e.cil(0, 0, 6.0, 3.7, 3.7, 0.25, GE_PI, 14)
    e.cil(0, 0, 9.2, 3.7, 3.7, 0.25, GE_PI, 14)
    e.viga((3.5, 0, 0), (3.5, 0, 10.4), 0.09, GE_PI)
    e.caja(0, 0, 12.4, 0.8, 0.8, 0.8, baliza())
    return e


def p_ge_puesto():
    e = Edif("puesto", 5, 4)
    e.caja(0, 0, 0.3, 2.8, 1.3, 1.0, GE_RU)
    for x in (-1.0, 1.0):
        e.cil(x, 0.5, 0, 0.3, 0.3, 0.3, GE_PI, 8)
    e.hexa([(-1.7, 0.8, 2.6), (1.7, 0.8, 2.6), (1.7, 0.8, 2.6), (-1.7, 0.8, 2.6),
            (-1.7, -1.5, 2.0), (1.7, -1.5, 2.0), (1.7, -1.5, 2.06), (-1.7, -1.5, 2.06)], (0.30, 0.09, 0.14, 0.0))
    for x in (-1.6, 1.6):
        e.viga((x, -1.4, 0.3), (x, -1.4, 2.0), 0.06, GE_PI)
    e.caja(0, -0.6, 2.4, 2.0, 0.08, 0.35, neon(GE_NE[1]))
    return e


GE_PROPS = [("farola", p_ge_farola), ("banco", p_ge_banco), ("arbol", p_ge_barril_planta), ("arbol", p_ge_arbol),
            ("centro", p_ge_columna_cartel), ("centro", p_ge_cisterna), ("puesto", p_ge_puesto)]


# ---------------------------------------------------------------- BASALTO
def p_mu_farola():
    e = Edif("farola", 3, 3)
    e.cil(0, 0, 0, 0.4, 0.3, 0.5, MU_B2, 6)
    e.tubo((0, 0, 0.5), (0, 0, 5.6), 0.2, 0.14, MU_M, 6)
    e.cil(0, 0, 5.6, 0.5, 0.75, 0.55, MU_M, 8)
    e.cono(0, 0, 6.15, 0.55, 1.5, neon(MU_LV), 6)
    e.cil(0, 0, 3.0, 0.24, 0.24, 0.1, neon(MU_LV), 6)
    return e


def p_mu_banco():
    e = Edif("banco", 3, 1.2)
    e.caja(0, 0, 0.42, 2.4, 0.75, 0.16, MU_B2)
    for s in (-1, 1):
        e.caja(s * 1.0, 0, 0, 0.4, 0.7, 0.42, MU_B)
    e.caja(0, 0.3, 0.58, 2.4, 0.12, 0.55, MU_B)
    e.caja(0, -0.38, 0.5, 1.8, 0.03, 0.05, neon(MU_LV))
    return e


def p_mu_cristales():
    e = Edif("cristales", 4, 4)
    for (x, y, h, r) in ((0, 0, 3.6, 0.8), (0.9, 0.5, 2.4, 0.55), (-0.8, 0.6, 2.9, 0.6), (0.2, -0.9, 1.8, 0.5), (-0.7, -0.7, 1.5, 0.4)):
        e.cono(x, y, 0, r, h, neon(MU_CR), 5)
    e.cil(0, 0, 0, 1.4, 1.2, 0.3, MU_B2, 7)
    return e


def p_mu_rocas():
    e = Edif("rocas", 5, 5)
    for (x, y, z, r, a) in ((0, 0, 0.4, 1.2, 0.7), (1.4, 0.5, 0.3, 0.8, 0.8), (-1.1, -0.8, 0.3, 0.9, 0.7), (0.3, -1.4, 0.2, 0.6, 0.8)):
        e.cupula(x, y, z * 0.5, r, r * a, MU_B2 if x > 0 else MU_B, 7, 3)
    e.caja(0.7, 0.2, 0.9, 0.08, 0.9, 0.7, neon(MU_LV))
    e.caja(-0.4, -0.3, 1.1, 0.7, 0.08, 0.06, neon(MU_LV))
    return e


def p_mu_fuente_lava():
    e = Edif("fuente_lava", 16, 16)
    e.cil(0, 0, 0, 6.6, 6.2, 1.3, MU_B, 14)
    e.cil(0, 0, 1.2, 5.6, 5.6, 0.12, neon(MU_LV), 14)
    e.cil(0, 0, 1.3, 1.4, 1.0, 3.4, MU_B2, 8)
    e.cil(0, 0, 4.7, 2.4, 2.0, 0.5, MU_B, 10)
    e.cil(0, 0, 5.15, 2.0, 2.0, 0.1, neon(MU_LV), 10)
    e.cono(0, 0, 5.2, 0.7, 3.0, neon(MU_LV), 6)
    for k in range(6):
        a = 2 * math.pi * k / 6
        e.cono(math.cos(a) * 7.4, math.sin(a) * 7.4, 0, 0.7, 4.0 + (k % 2) * 1.5, MU_B2, 5)
    return e


def p_mu_monolitos():
    e = Edif("monolitos", 10, 10)
    e.cil(0, 0, 0, 5.0, 5.0, 0.4, MU_B2, 8)
    e.cil(0, 0, 0.4, 4.2, 4.2, 0.4, MU_B, 8)
    for (x, y, h, s) in ((0, 0, 14.0, 2.6), (2.8, 1.4, 9.5, 1.9), (-2.6, 1.8, 8.0, 1.7), (0.4, -3.0, 6.5, 1.5)):
        e.tronco(x, y, 0.8, s, s, s * 0.25, s * 0.25, h, MU_B)
        e.viga((x, y - s / 2 - 0.02, 1.2), (x, y - s * 0.12, 0.8 + h - 0.6), 0.09, neon(MU_LV))
    e.caja(0, 0, 15.0, 0.9, 0.9, 0.9, baliza((1.0, 0.2, 0.1)))
    return e


def p_mu_puesto():
    e = Edif("puesto", 5, 4)
    e.caja(0, 0, 0, 3.0, 2.0, 1.2, MU_B2)
    e.caja(0, -1.02, 0.4, 1.6, 0.06, 0.4, neon(MU_LV))
    e.cil(-1.0, 0.4, 1.2, 0.35, 0.28, 2.2, MU_M, 8)
    e.cil(-1.0, 0.4, 3.4, 0.4, 0.4, 0.08, neon(MU_LV), 8)
    for k in range(4):
        e.caja(0.2 + k * 0.32, -1.03, 1.2, 0.16, 0.05, 0.2, (0.86, 0.66, 0.05, 0.0))
    e.caja(0.8, 0, 1.2, 0.8, 0.8, 0.14, MU_M)
    return e


MU_PROPS = [("farola", p_mu_farola), ("banco", p_mu_banco), ("arbol", p_mu_cristales), ("arbol", p_mu_rocas),
            ("centro", p_mu_fuente_lava), ("centro", p_mu_monolitos), ("puesto", p_mu_puesto)]

PROPS_CIUDAD = [("adobe", TA_PROPS), ("marmol", NA_PROPS), ("cristal", CO_PROPS), ("generica", GE_PROPS), ("basalto", MU_PROPS)]
