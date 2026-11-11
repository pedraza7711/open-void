# Decoracion PARA NAVES, segunda serie, parte 3 de 3 (tanda 6): mas trofeos,
# plantas y luces, y dos categorias nuevas: ocio (musica, juegos, gimnasio)
# y mascotas. Mismas reglas que blender_decoracion_nave1.py.

NV_PIEDRA_OSC = material("dnave_piedra_osc", (0.20, 0.19, 0.18), 0.9)
NV_FOSIL = material("dnave_fosil", (0.62, 0.52, 0.38), 0.95)
NV_LAVA = material("dnave_lava", (1.0, 0.45, 0.10), 0.3, 0.0, (1.0, 0.35, 0.05), 4.0)
NV_NEON_ROSA = material("dnave_neon_rosa", (1.0, 0.3, 0.7), 0.3, 0.0, (1.0, 0.2, 0.6), 6.0)
NV_NEON_CIAN = material("dnave_neon_cian", (0.3, 1.0, 1.0), 0.3, 0.0, (0.2, 0.9, 1.0), 6.0)
NV_PELAJE = material("dnave_pelaje", (0.55, 0.42, 0.30), 1.0)
NV_PELAJE_CL = material("dnave_pelaje_claro", (0.85, 0.78, 0.66), 1.0)
NV_PEZ = material("dnave_pez", (1.0, 0.55, 0.15), 0.4, 0.0, (0.4, 0.15, 0.0), 0.8)
NV_CARNIVORA = material("dnave_carnivora", (0.55, 0.12, 0.20), 0.6)
NV_CRISTAL_VERDE = material("dnave_cristal_verde", (0.40, 1.0, 0.70), 0.1, 0.0, (0.2, 0.8, 0.5), 2.5, 0.75)
NV_MUSGO = material("dnave_musgo", (0.25, 0.42, 0.15), 1.0)


# ============================ TROFEOS Y ARMERIA ============================

def nv_estatua_guerrero():
    p = Pieza([NV_PIEDRA, NV_PIEDRA_OSC, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.14, 0.16, 0.08, 1, lados=8)
    for s in (-1, 1):
        p.tubo((s * 0.04, 0, 0.08), (s * 0.05, 0.01, 0.30), 0.03, 0.025, 0, lados=8)
    p.hexa([(-0.08, -0.05, 0.30), (0.08, -0.05, 0.30), (0.08, 0.05, 0.30), (-0.08, 0.05, 0.30),
            (-0.11, -0.05, 0.52), (0.11, -0.05, 0.52), (0.11, 0.05, 0.52), (-0.11, 0.05, 0.52)], 0)
    p.esfera(0, 0, 0.58, 0.05, 0, lados=10, anillos=6, achat=1.1)
    p.tubo((-0.10, 0, 0.50), (-0.14, 0.06, 0.34), 0.022, 0.018, 0, lados=6)
    p.tubo((0.10, 0, 0.50), (0.14, 0.06, 0.40), 0.022, 0.018, 0, lados=6)
    p.tubo((0.14, 0.07, 0.10), (0.14, 0.07, 0.72), 0.008, 0.008, 2, lados=6)
    p.hexa([(0.13, 0.065, 0.72), (0.15, 0.065, 0.72), (0.15, 0.075, 0.72), (0.13, 0.075, 0.72),
            (0.139, 0.068, 0.80), (0.141, 0.068, 0.80), (0.141, 0.072, 0.80), (0.139, 0.072, 0.80)], 2)
    return p.objeto("deco_nv_estatua_guerrero")


def nv_huevo_fosil():
    p = Pieza([NV_MADERA, NV_FOSIL, NV_PIEDRA_OSC, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.10, 0.11, 0.04, 0, lados=10)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((math.cos(a) * 0.05, math.sin(a) * 0.05, 0.04), (math.cos(a) * 0.07, math.sin(a) * 0.07, 0.12), 0.006, 0.006, 3, lados=5)
    p.esfera(0, 0, 0.20, 0.09, 1, lados=14, anillos=8, achat=1.35)
    for k in range(5):
        a = 2 * math.pi * k / 5 + 0.3
        p.lamina((math.cos(a) * 0.075, math.sin(a) * 0.075, 0.14), (math.cos(a) * 0.2, math.sin(a) * 0.2, 1), 0.015, 0.14, 0.004, 2, punta=0.5)
    return p.objeto("deco_nv_huevo_fosil")


def nv_craneo_bestia():
    p = Pieza([NV_MADERA, NV_HUESO, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.40, 0.28, 0.04, 0)
    p.esfera(0, -0.02, 0.14, 0.11, 1, lados=14, anillos=8, achat=0.85)
    p.hexa([(-0.07, 0.04, 0.06), (0.07, 0.04, 0.06), (0.04, 0.24, 0.05), (-0.04, 0.24, 0.05),
            (-0.07, 0.04, 0.16), (0.07, 0.04, 0.16), (0.03, 0.24, 0.09), (-0.03, 0.24, 0.09)], 1)
    for s in (-1, 1):
        p.esfera(s * 0.05, 0.07, 0.16, 0.025, 2, lados=6, anillos=4)
        p.tubo((s * 0.08, -0.02, 0.20), (s * 0.20, 0.02, 0.28), 0.03, 0.02, 1, lados=8)
        p.tubo((s * 0.20, 0.02, 0.28), (s * 0.24, 0.10, 0.36), 0.02, 0.004, 1, lados=8)
        p.tubo((s * 0.03, 0.22, 0.06), (s * 0.03, 0.23, 0.02), 0.008, 0.002, 1, lados=5)
    return p.objeto("deco_nv_craneo_bestia")


def nv_baston_ceremonial():
    p = Pieza([NV_MADERA, NV_BRONCE, NV_ORO, NV_CRISTAL_ENERGIA, NV_TELA_GRANATE])
    p.caja(0, 0, 0.0, 0.26, 0.16, 0.04, 0)
    p.tubo((0, 0, 0.04), (0, 0, 1.30), 0.018, 0.014, 0, lados=8)
    for z in (0.40, 0.80):
        p.anillo(0, 0, z, 0.02, 0.006, 2, seg=10, lados=4)
    p.tubo((0, 0, 1.30), (0, 0, 1.36), 0.03, 0.02, 1, lados=8)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((0, 0, 1.34), (math.cos(a) * 0.05, math.sin(a) * 0.05, 1.44), 0.006, 0.004, 1, lados=5)
    p.esfera(0, 0, 1.42, 0.035, 3, lados=10, anillos=6)
    p.lamina((0.02, 0, 1.18), (0.3, 0.1, -1), 0.05, 0.22, 0.004, 4, punta=0.6)
    return p.objeto("deco_nv_baston_ceremonial")


def nv_granada_vitrina():
    p = Pieza([NV_MADERA, NV_CRISTAL, NV_GRIS_OSC, NV_LUZ_ROJA, NV_TELA_GRANATE])
    p.caja(0, 0, 0.0, 0.20, 0.20, 0.04, 0)
    p.caja(0, 0, 0.04, 0.18, 0.18, 0.004, 4)
    p.esfera(0, 0, 0.09, 0.045, 2, lados=12, anillos=7)
    p.anillo(0, 0, 0.09, 0.047, 0.005, 2, seg=14, lados=4)
    p.cil(0, 0, 0.13, 0.012, 0.012, 0.02, 2, lados=8)
    p.caja(0.02, 0.0, 0.10, 0.01, 0.01, 0.006, 3)
    p.caja(0, 0, 0.04, 0.18, 0.18, 0.18, 1)
    p.caja(0, 0, 0.22, 0.20, 0.20, 0.02, 0)
    return p.objeto("deco_nv_granada_vitrina")


def nv_cartel_recompensa():
    p = Pieza([NV_PAPEL, NV_NEGRO, NV_ROJO, NV_CUERO, NV_BRONCE])
    p.caja(0, 0.003, 0.0, 0.36, 0.006, 0.50, 0)
    p.caja(0, 0.007, 0.40, 0.30, 0.002, 0.06, 1)
    p.caja(0, 0.007, 0.14, 0.18, 0.002, 0.22, 3)
    p.tubo((0, 0.008, 0.25), (0, 0.009, 0.25), 0.05, 0.05, 1, lados=12)
    for k in range(3):
        p.caja(0, 0.007, 0.05 + k * 0.025, 0.26 - k * 0.05, 0.002, 0.012, 1)
    p.caja(0.12, 0.008, 0.08, 0.08, 0.002, 0.08, 2)
    for (x, z) in ((-0.16, 0.48), (0.16, 0.48)):
        p.cil(x, 0.006, z, 0.008, 0.008, 0.006, 4, lados=6)
    return p.objeto("deco_nv_cartel_recompensa")


def nv_copa_carreras():
    p = Pieza([NV_ORO, NV_MADERA, NV_BRONCE_OSC])
    p.caja(0, 0, 0.0, 0.18, 0.18, 0.06, 1)
    p.caja(0, 0.091, 0.015, 0.10, 0.004, 0.03, 2)
    nv_torno(p, [(0.05, 0.06), (0.02, 0.10), (0.015, 0.16), (0.03, 0.18), (0.08, 0.26), (0.09, 0.32)], 0, 16)
    for s in (-1, 1):
        for k in range(6):
            a0 = math.pi * (-0.4 + k * 0.16)
            a1 = a0 + math.pi * 0.16
            p.tubo((s * (0.09 + math.cos(a0) * 0.04), 0, 0.26 + math.sin(a0) * 0.04),
                   (s * (0.09 + math.cos(a1) * 0.04), 0, 0.26 + math.sin(a1) * 0.04), 0.007, 0.007, 0, lados=5)
    return p.objeto("deco_nv_copa_carreras")


def nv_maqueta_estacion():
    p = Pieza([NV_GRIS_OSC, NV_BLANCO, NV_GRIS_CL, NV_LUZ_AMBAR, NV_HOLO])
    p.cil(0, 0, 0.0, 0.12, 0.14, 0.04, 0, lados=12)
    p.tubo((0, 0, 0.04), (0, 0, 0.24), 0.010, 0.010, 0)
    p.anillo(0, 0, 0.30, 0.20, 0.022, 1, seg=24, lados=6)
    for k in range(4):
        a = math.pi * k / 2
        p.tubo((0, 0, 0.30), (math.cos(a) * 0.20, math.sin(a) * 0.20, 0.30), 0.008, 0.008, 2, lados=5)
    p.cil(0, 0, 0.24, 0.05, 0.05, 0.14, 1, lados=12)
    p.cil(0, 0, 0.38, 0.02, 0.02, 0.08, 2, lados=8)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.caja_rot(math.cos(a) * 0.20, math.sin(a) * 0.20, 0.285, 0.03, 0.02, 0.01, a, 3)
    p.esfera(0, 0, 0.47, 0.015, 4, lados=6, anillos=4)
    return p.objeto("deco_nv_maqueta_estacion")


def nv_escudo_tribal():
    p = Pieza([NV_CUERO, NV_MADERA, NV_HUESO, NV_ROJO, NV_TELA])
    for k in range(18):
        a0 = 2 * math.pi * k / 18
        a1 = 2 * math.pi * (k + 1) / 18
        p.hexa([(0, 0.01, 0.25), (math.cos(a0) * 0.22, 0.01, 0.25 + math.sin(a0) * 0.25), (math.cos(a1) * 0.22, 0.01, 0.25 + math.sin(a1) * 0.25), (0, 0.01, 0.25),
                (0, 0.05, 0.25), (math.cos(a0) * 0.22, 0.03, 0.25 + math.sin(a0) * 0.25), (math.cos(a1) * 0.22, 0.03, 0.25 + math.sin(a1) * 0.25), (0, 0.05, 0.25)], 0)
    for k in range(18):
        a0 = 2 * math.pi * k / 18
        a1 = 2 * math.pi * (k + 1) / 18
        p.tubo((math.cos(a0) * 0.22, 0.03, 0.25 + math.sin(a0) * 0.25), (math.cos(a1) * 0.22, 0.03, 0.25 + math.sin(a1) * 0.25), 0.012, 0.012, 1, lados=5)
    p.tubo((0, 0.05, 0.25), (0, 0.08, 0.25), 0.04, 0.02, 2, lados=10)
    for s in (-1, 1):
        p.lamina((s * 0.06, 0.055, 0.25), (s, 0, 0.6), 0.03, 0.12, 0.004, 3, punta=0.2)
        p.tubo((s * 0.20, 0.03, 0.10), (s * 0.24, 0.05, -0.02), 0.004, 0.004, 4, lados=4)
    return p.objeto("deco_nv_escudo_tribal")


def nv_vibrocuchillo():
    p = Pieza([NV_MADERA, NV_GRIS_CL, NV_NEGRO, NV_HOLO, NV_TELA_GRANATE])
    p.caja(0, 0, 0.0, 0.40, 0.14, 0.04, 0)
    p.caja(0, 0, 0.04, 0.38, 0.12, 0.004, 4)
    p.tubo((-0.16, 0, 0.06), (-0.05, 0, 0.06), 0.012, 0.012, 2, lados=8)
    p.caja(-0.045, 0, 0.06 - 0.015, 0.01, 0.06, 0.03, 1)
    p.hexa([(-0.04, -0.012, 0.055), (0.18, -0.004, 0.058), (0.18, 0.004, 0.058), (-0.04, 0.012, 0.055),
            (-0.04, -0.012, 0.065), (0.18, -0.004, 0.062), (0.18, 0.004, 0.062), (-0.04, 0.012, 0.065)], 1)
    p.caja(0.06, 0, 0.066, 0.16, 0.003, 0.002, 3)
    return p.objeto("deco_nv_vibrocuchillo")


# ================================ PLANTAS ================================

def nv_helecho_colgante():
    p = Pieza([NV_BRONCE_OSC, NV_TIERRA, NV_PLANTA, NV_PLANTA_OSC, NV_MADERA])
    p.cil(0, 0, 0.66, 0.03, 0.03, 0.02, 0, lados=8)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((0, 0, 0.66), (math.cos(a) * 0.12, math.sin(a) * 0.12, 0.34), 0.003, 0.003, 0, lados=4)
    nv_torno(p, [(0.06, 0.24), (0.11, 0.28), (0.13, 0.34)], 4, 14)
    p.cil(0, 0, 0.32, 0.12, 0.12, 0.006, 1, lados=14)
    for k in range(10):
        a = 2 * math.pi * k / 10
        p.lamina((math.cos(a) * 0.06, math.sin(a) * 0.06, 0.33), (math.cos(a), math.sin(a), -0.9 if k % 2 else -0.4), 0.06, 0.26, 0.006, 2 + k % 2, punta=0.3)
    return p.objeto("deco_nv_helecho_colgante")


def nv_planta_carnivora():
    p = Pieza([NV_GRIS, NV_TIERRA, NV_PLANTA, NV_CARNIVORA, NV_HUESO])
    p.cil(0, 0, 0.0, 0.08, 0.10, 0.12, 0, lados=12)
    p.cil(0, 0, 0.115, 0.09, 0.09, 0.005, 1, lados=12)
    for k, (a, h) in enumerate(((0.3, 0.30), (2.4, 0.24), (4.3, 0.34))):
        x, y = math.cos(a) * 0.05, math.sin(a) * 0.05
        p.tubo((x * 0.3, y * 0.3, 0.12), (x, y, 0.12 + h), 0.008, 0.006, 2, lados=6)
        for s in (-1, 1):
            p.lamina((x, y, 0.12 + h), (math.cos(a) + s * 0.3, math.sin(a), s * 0.6 + 0.2), 0.06, 0.07, 0.008, 3, punta=0.6)
        for j in range(4):
            p.tubo((x, y, 0.12 + h + 0.02), (x + math.cos(a + j) * 0.03, y + math.sin(a + j) * 0.03, 0.12 + h + 0.05), 0.002, 0.001, 4, lados=4)
    for k in range(4):
        a = 2 * math.pi * k / 4
        p.lamina((0, 0, 0.12), (math.cos(a), math.sin(a), 0.3), 0.04, 0.10, 0.005, 2, punta=0.2)
    return p.objeto("deco_nv_planta_carnivora")


def nv_arbolito_cristal():
    p = Pieza([NV_PIEDRA_OSC, NV_BRONCE, NV_CRISTAL_VERDE, NV_CRISTAL_ENERGIA])
    p.esfera(0, 0, 0.03, 0.12, 0, lados=10, anillos=6, achat=0.4)
    p.tubo((0, 0, 0.04), (0.01, 0, 0.26), 0.02, 0.012, 1, lados=6)
    for k, (a, l, z) in enumerate(((0.2, 0.14, 0.16), (2.3, 0.12, 0.20), (4.2, 0.13, 0.24), (1.2, 0.10, 0.26))):
        p.tubo((0.01, 0, z), (math.cos(a) * l, math.sin(a) * l, z + 0.08), 0.008, 0.005, 1, lados=5)
        p.tubo((math.cos(a) * l, math.sin(a) * l, z + 0.08), (math.cos(a) * l, math.sin(a) * l, z + 0.16), 0.02, 0.002, 2 + k % 2, lados=6)
    p.tubo((0.01, 0, 0.26), (0.01, 0, 0.40), 0.025, 0.002, 2, lados=6)
    return p.objeto("deco_nv_arbolito_cristal")


def nv_bandeja_musgo():
    p = Pieza([NV_MADERA, NV_MUSGO, NV_PIEDRA, NV_PIEDRA_OSC, NV_HONGO])
    p.caja(0, 0, 0.0, 0.40, 0.26, 0.05, 0)
    p.caja(0, 0, 0.05, 0.36, 0.22, 0.004, 1)
    for (x, y, r, mi) in ((-0.10, 0.03, 0.05, 2), (0.08, -0.05, 0.04, 3), (0.12, 0.06, 0.03, 2)):
        p.esfera(x, y, 0.05, r, mi, lados=8, anillos=5, achat=0.7)
    for (x, y) in ((-0.02, -0.06), (0.03, 0.07), (-0.14, -0.07)):
        p.esfera(x, y, 0.055, 0.035, 1, lados=8, anillos=4, achat=0.5)
    for (x, y) in ((0.0, 0.0), (0.02, 0.02)):
        p.cil(x, y, 0.05, 0.004, 0.004, 0.03, 2, lados=5)
        p.esfera(x, y, 0.082, 0.012, 4, lados=6, anillos=4, achat=0.5)
    return p.objeto("deco_nv_bandeja_musgo")


def nv_flores_maceta():
    p = Pieza([NV_CREMA, NV_TIERRA, NV_PLANTA, NV_FLOR, NV_AMARILLO, NV_TELA_AZUL])
    nv_torno(p, [(0.07, 0.0), (0.09, 0.12), (0.10, 0.14)], 0, 14)
    p.cil(0, 0, 0.13, 0.09, 0.09, 0.005, 1, lados=14)
    for k in range(7):
        a = 2 * math.pi * k / 7 + k * 0.3
        r = 0.03 + (k % 3) * 0.015
        h = 0.26 + (k % 4) * 0.04
        x, y = math.cos(a) * r, math.sin(a) * r
        p.tubo((x * 0.5, y * 0.5, 0.13), (x * 1.6, y * 1.6, h), 0.004, 0.004, 2, lados=4)
        p.esfera(x * 1.6, y * 1.6, h, 0.025, 3 + k % 3, lados=8, anillos=4, achat=0.6)
        p.esfera(x * 1.6, y * 1.6, h + 0.012, 0.009, 4, lados=6, anillos=3)
    return p.objeto("deco_nv_flores_maceta")


def nv_enredadera_pared():
    p = Pieza([NV_BRONCE_OSC, NV_PLANTA, NV_PLANTA_OSC, NV_FLOR])
    p.caja(0, 0.01, 0.0, 0.60, 0.02, 0.02, 0)
    p.caja(0, 0.01, 0.70, 0.60, 0.02, 0.02, 0)
    for x in (-0.29, 0.29):
        p.caja(x, 0.01, 0.0, 0.02, 0.02, 0.72, 0)
    prev = (-0.25, 0.04, 0.05)
    for k in range(1, 12):
        t = k / 11
        pt = (-0.25 + t * 0.5 + math.sin(k * 1.3) * 0.08, 0.04, 0.05 + t * 0.62)
        p.tubo(prev, pt, 0.008, 0.007, 2, lados=5)
        for s in (-1, 1):
            p.lamina(pt, (s, 0.4, 0.4), 0.05, 0.08, 0.004, 1 + (k % 2), punta=0.3)
        if k % 4 == 0:
            p.esfera(pt[0], 0.07, pt[2], 0.02, 3, lados=6, anillos=4)
        prev = pt
    return p.objeto("deco_nv_enredadera_pared")


# ================================= LUCES =================================

def nv_foco_suelo():
    p = Pieza([NV_GRIS_OSC, NV_NEGRO, NV_LUZ_BLANCA, NV_GRIS])
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((0, 0, 0.30), (math.cos(a) * 0.18, math.sin(a) * 0.18, 0.0), 0.010, 0.010, 0, lados=6)
    p.tubo((0, 0, 0.30), (0, 0, 0.36), 0.012, 0.012, 3, lados=6)
    p.tubo((0, -0.08, 0.40), (0, 0.10, 0.46), 0.07, 0.09, 1, lados=14)
    p.tubo((0, 0.10, 0.46), (0, 0.105, 0.462), 0.08, 0.08, 2, lados=14)
    for s in (-1, 1):
        p.tubo((s * 0.09, 0, 0.36), (s * 0.09, 0, 0.44), 0.006, 0.006, 3, lados=5)
    p.tubo((-0.09, 0, 0.36), (0.09, 0, 0.36), 0.006, 0.006, 3, lados=5)
    return p.objeto("deco_nv_foco_suelo")


def nv_lampara_lava():
    p = Pieza([NV_BRONCE, NV_CRISTAL, NV_LAVA, NV_LIQ_AZUL])
    nv_torno(p, [(0.07, 0.0), (0.05, 0.08), (0.06, 0.10)], 0, 14)
    nv_torno(p, [(0.055, 0.10), (0.045, 0.30), (0.03, 0.34)], 1, 14)
    nv_torno(p, [(0.05, 0.105), (0.04, 0.29)], 3, 14)
    for (z, r) in ((0.14, 0.022), (0.22, 0.016), (0.27, 0.012), (0.18, 0.012)):
        p.esfera(0.01 * math.sin(z * 50), 0.01 * math.cos(z * 50), z, r, 2, lados=8, anillos=5, achat=1.2)
    nv_torno(p, [(0.03, 0.34), (0.035, 0.37)], 0, 12)
    return p.objeto("deco_nv_lampara_lava")


def nv_guirnalda_techo():
    p = Pieza([NV_NEGRO, NV_LUZ_AMBAR, NV_NEON_CIAN, NV_NEON_ROSA])
    for x in (-0.50, 0.50):
        p.cil(x, 0, 0.30, 0.02, 0.02, 0.02, 0, lados=6)
    prev = None
    for k in range(21):
        t = k / 20
        pt = (-0.50 + t, 0, 0.30 - math.sin(math.pi * t) * 0.26)
        if prev:
            p.tubo(prev, pt, 0.003, 0.003, 0, lados=4)
        if 0 < k < 20:
            p.esfera(pt[0], pt[1], pt[2] - 0.02, 0.014, 1 + k % 3, lados=6, anillos=4, achat=1.3)
        prev = pt
    return p.objeto("deco_nv_guirnalda_techo")


def nv_neon_pared():
    p = Pieza([NV_NEGRO, NV_NEON_ROSA, NV_NEON_CIAN, NV_GRIS_OSC])
    p.caja(0, 0.01, 0.0, 0.62, 0.02, 0.32, 3)
    # Una copa de coctel y una estrella: el letrero de cantina de siempre.
    pts = [(-0.24, 0.26), (-0.10, 0.26), (-0.17, 0.16), (-0.24, 0.26)]
    for a, b in zip(pts, pts[1:]):
        p.tubo((a[0], 0.04, a[1]), (b[0], 0.04, b[1]), 0.008, 0.008, 1, lados=5)
    p.tubo((-0.17, 0.04, 0.16), (-0.17, 0.04, 0.06), 0.008, 0.008, 1, lados=5)
    p.tubo((-0.21, 0.04, 0.06), (-0.13, 0.04, 0.06), 0.008, 0.008, 1, lados=5)
    est = []
    for k in range(11):
        a = math.pi / 2 + 2 * math.pi * k / 10
        r = 0.11 if k % 2 == 0 else 0.045
        est.append((0.12 + math.cos(a) * r, 0.16 + math.sin(a) * r))
    for a, b in zip(est, est[1:]):
        p.tubo((a[0], 0.04, a[1]), (b[0], 0.04, b[1]), 0.008, 0.008, 2, lados=5)
    return p.objeto("deco_nv_neon_pared")


def nv_candelabro_mesa():
    p = Pieza([NV_BRONCE, NV_HUESO, NV_LUZ_AMBAR])
    p.cil(0, 0, 0.0, 0.07, 0.05, 0.03, 0, lados=12)
    p.tubo((0, 0, 0.03), (0, 0, 0.18), 0.012, 0.012, 0, lados=8)
    for s in (-1, 0, 1):
        x = s * 0.10
        if s != 0:
            for k in range(6):
                a0 = math.pi * k / 6
                a1 = math.pi * (k + 1) / 6
                p.tubo((s * (0.05 - math.cos(a0) * 0.05), 0, 0.14 - math.sin(a0) * 0.04), (s * (0.05 - math.cos(a1) * 0.05), 0, 0.14 - math.sin(a1) * 0.04), 0.006, 0.006, 0, lados=5)
        z0 = 0.18 if s == 0 else 0.14
        p.cil(x, 0, z0, 0.02, 0.02, 0.01, 0, lados=8)
        p.cil(x, 0, z0 + 0.01, 0.012, 0.012, 0.10, 1, lados=8)
        p.esfera(x, 0, z0 + 0.125, 0.008, 2, lados=6, anillos=4, achat=1.6)
    return p.objeto("deco_nv_candelabro_mesa")


# ================================== OCIO ==================================

def nv_laud_estelar():
    p = Pieza([NV_MADERA, NV_BRONCE, NV_NEGRO, NV_CUERO])
    p.caja(0, 0, 0.0, 0.26, 0.16, 0.03, 3)
    p.tubo((0, -0.04, 0.03), (0, -0.04, 0.22), 0.008, 0.008, 1, lados=5)
    # Caja de resonancia de pie, de cara a +Y: dos discos, el grande abajo.
    p.tubo((0, -0.05, 0.28), (0, 0.03, 0.28), 0.13, 0.12, 0, lados=18)
    p.tubo((0, -0.04, 0.42), (0, 0.025, 0.42), 0.09, 0.08, 0, lados=16)
    p.tubo((0, 0.03, 0.28), (0, 0.035, 0.28), 0.035, 0.035, 2, lados=12)
    p.caja(0, 0.035, 0.20, 0.08, 0.012, 0.015, 2)
    p.tubo((0, -0.01, 0.50), (0, -0.01, 0.92), 0.022, 0.016, 0, lados=8)
    p.caja(0, -0.02, 0.92, 0.06, 0.03, 0.10, 2)
    for k in range(4):
        x = -0.012 + k * 0.008
        p.tubo((x, 0.04, 0.21), (x, 0.01, 0.92), 0.0015, 0.0015, 1, lados=3)
    return p.objeto("deco_nv_laud_estelar")


def nv_tambor():
    p = Pieza([NV_MADERA, NV_CUERO, NV_TELA_GRANATE, NV_BRONCE])
    nv_torno(p, [(0.12, 0.0), (0.09, 0.14), (0.14, 0.36)], 0, 16)
    p.cil(0, 0, 0.36, 0.145, 0.145, 0.01, 1, lados=16)
    p.anillo(0, 0, 0.36, 0.145, 0.008, 3, seg=16, lados=4)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.tubo((math.cos(a) * 0.145, math.sin(a) * 0.145, 0.36), (math.cos(a + 0.4) * 0.10, math.sin(a + 0.4) * 0.10, 0.10), 0.003, 0.003, 2, lados=4)
    return p.objeto("deco_nv_tambor")


def nv_flauta_soporte():
    p = Pieza([NV_MADERA, NV_HUESO, NV_BRONCE, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.40, 0.10, 0.03, 0)
    for x in (-0.14, 0.14):
        p.caja(x, 0, 0.03, 0.02, 0.06, 0.06, 0)
    p.tubo((-0.19, 0, 0.09), (0.19, 0, 0.09), 0.012, 0.010, 1, lados=10)
    for k in range(6):
        p.cil(-0.10 + k * 0.04, 0, 0.098, 0.004, 0.004, 0.004, 3, lados=6)
    for x in (-0.19, 0.19):
        p.tubo((x - 0.005, 0, 0.09), (x + 0.005, 0, 0.09), 0.014, 0.014, 2, lados=10)
    return p.objeto("deco_nv_flauta_soporte")


def nv_diana():
    p = Pieza([NV_NEGRO, NV_ROJO, NV_BLANCO, NV_VERDE_MIL, NV_BRONCE, NV_AMARILLO])
    for (r, mi, y) in ((0.22, 0, 0.02), (0.18, 1, 0.042), (0.14, 2, 0.044), (0.10, 3, 0.046), (0.06, 1, 0.048), (0.025, 5, 0.05)):
        p.tubo((0, 0.0, 0.23), (0, y, 0.23), r, r, mi, lados=24)
    for (x, z) in ((0.03, 0.26), (-0.05, 0.20), (0.08, 0.17)):
        p.tubo((x, 0.05, z), (x + 0.01, 0.13, z + 0.02), 0.003, 0.004, 4, lados=4)
        p.lamina((x + 0.01, 0.12, z + 0.02), (0.1, 1, 0.2), 0.03, 0.03, 0.002, 5, punta=0.8)
    return p.objeto("deco_nv_diana")


def nv_recreativa():
    p = Pieza([NV_GRIS_OSC, NV_NEON_ROSA, NV_PANT_AZUL, NV_NEGRO, NV_LUZ_ROJA, NV_NEON_CIAN])
    p.caja(0, 0, 0.0, 0.46, 0.46, 0.70, 0)
    p.hexa([(-0.23, -0.23, 0.70), (0.23, -0.23, 0.70), (0.23, 0.23, 0.70), (-0.23, 0.23, 0.70),
            (-0.23, -0.23, 1.30), (0.23, -0.23, 1.30), (0.23, 0.00, 1.30), (-0.23, 0.00, 1.30)], 0)
    # La cara de delante de la parte alta baja de y=0.23 (z 0.70) a y=0 (z 1.30).
    nv_pantalla(p, 0, 0.192, 0.80, 0.38, 0.30, 3, 2, inclina=0.115)
    p.hexa([(-0.22, 0.20, 0.70), (0.22, 0.20, 0.70), (0.22, 0.34, 0.68), (-0.22, 0.34, 0.68),
            (-0.22, 0.20, 0.74), (0.22, 0.20, 0.74), (0.22, 0.34, 0.71), (-0.22, 0.34, 0.71)], 3)
    p.tubo((-0.08, 0.27, 0.72), (-0.08, 0.27, 0.80), 0.008, 0.008, 3, lados=5)
    p.esfera(-0.08, 0.27, 0.81, 0.018, 4, lados=8, anillos=5)
    for k in range(3):
        p.cil(0.04 + k * 0.05, 0.27, 0.72, 0.016, 0.016, 0.012, 4 if k == 0 else 5, lados=8)
    p.caja(0, 0.0, 1.20, 0.46, 0.004, 0.08, 1)
    p.caja(0, 0.232, 0.10, 0.36, 0.004, 0.03, 5)
    return p.objeto("deco_nv_recreativa")


def nv_pesas():
    p = Pieza([NV_GRIS_OSC, NV_NEGRO, NV_GRIS_CL])
    p.caja(0, 0, 0.0, 0.46, 0.22, 0.04, 1)
    for (y, r) in ((-0.05, 0.05), (0.06, 0.06)):
        p.tubo((-0.18, y, 0.04 + r), (0.18, y, 0.04 + r), 0.012, 0.012, 2, lados=8)
        for x in (-0.17, -0.12, 0.12, 0.17):
            p.tubo((x - 0.02, y, 0.04 + r), (x + 0.02, y, 0.04 + r), r, r, 0, lados=12)
    return p.objeto("deco_nv_pesas")


def nv_balon():
    p = Pieza([NV_NARANJA, NV_NEGRO, NV_BRONCE])
    p.cil(0, 0, 0.0, 0.07, 0.07, 0.02, 2, lados=10)
    p.esfera(0, 0, 0.13, 0.12, 0, lados=16, anillos=9)
    p.anillo(0, 0, 0.13, 0.121, 0.004, 1, seg=20, lados=4)
    p.anillo(0, 0, 0.13, 0.121, 0.004, 1, seg=20, plano="xz", lados=4)
    p.anillo(0, 0, 0.13, 0.121, 0.004, 1, seg=20, plano="yz", lados=4)
    return p.objeto("deco_nv_balon")


def nv_altavoz():
    p = Pieza([NV_MADERA, NV_NEGRO, NV_GRIS_OSC, NV_LUZ_AMBAR])
    p.caja(0, 0, 0.0, 0.30, 0.26, 0.56, 0)
    p.caja(0, 0.131, 0.02, 0.26, 0.004, 0.52, 1)
    for (z, r) in ((0.16, 0.10), (0.40, 0.06)):
        p.tubo((0, 0.13, z), (0, 0.15, z), r, r * 0.6, 2, lados=16)
        p.tubo((0, 0.15, z), (0, 0.155, z), r * 0.25, r * 0.25, 1, lados=12)
    p.caja(0.10, 0.133, 0.52, 0.02, 0.004, 0.012, 3)
    return p.objeto("deco_nv_altavoz")


# ================================ MASCOTAS ================================

def nv_jaula_ave():
    p = Pieza([NV_BRONCE, NV_PELAJE, NV_NARANJA, NV_NEGRO, NV_MADERA])
    p.cil(0, 0, 0.0, 0.16, 0.16, 0.03, 4, lados=16)
    for k in range(14):
        a = 2 * math.pi * k / 14
        p.tubo((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.03), (math.cos(a) * 0.15, math.sin(a) * 0.15, 0.36), 0.003, 0.003, 0, lados=4)
        p.tubo((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.36), (0, 0, 0.50), 0.003, 0.003, 0, lados=4)
    p.anillo(0, 0, 0.36, 0.15, 0.005, 0, seg=16, lados=4)
    p.anillo(0, 0, 0.51, 0.03, 0.005, 0, seg=10, plano="xz", lados=4)
    p.tubo((-0.12, 0, 0.18), (0.12, 0, 0.18), 0.005, 0.005, 4, lados=5)
    p.esfera(0.0, 0.0, 0.22, 0.04, 1, lados=10, anillos=6, achat=1.2)
    p.esfera(0.0, 0.03, 0.27, 0.025, 1, lados=8, anillos=5)
    p.tubo((0.0, 0.05, 0.27), (0.0, 0.08, 0.26), 0.008, 0.001, 2, lados=5)
    p.esfera(0.012, 0.045, 0.28, 0.005, 3, lados=5, anillos=3)
    p.lamina((0, -0.03, 0.2), (0, -1, -0.8), 0.04, 0.08, 0.004, 1, punta=0.4)
    return p.objeto("deco_nv_jaula_ave")


def nv_pecera():
    p = Pieza([NV_GRIS_OSC, NV_CRISTAL, NV_AGUA, NV_PEZ, NV_PLANTA, NV_PIEDRA, NV_LUZ_BLANCA])
    p.caja(0, 0, 0.0, 0.50, 0.26, 0.04, 0)
    p.caja(0, 0, 0.04, 0.48, 0.24, 0.26, 1)
    p.caja(0, 0, 0.045, 0.46, 0.22, 0.22, 2)
    p.caja(0, 0, 0.30, 0.50, 0.26, 0.03, 0)
    p.caja(0, 0.12, 0.295, 0.40, 0.01, 0.006, 6)
    for (x, y, z, a) in ((-0.08, 0.02, 0.16, 0.2), (0.10, -0.04, 0.20, 2.8), (0.02, 0.05, 0.11, 1.0)):
        p.esfera(x, y, z, 0.02, 3, lados=8, anillos=5, achat=0.7)
        p.lamina((x - math.cos(a) * 0.02, y - math.sin(a) * 0.02, z), (-math.cos(a), -math.sin(a), 0), 0.03, 0.025, 0.003, 3, punta=1.4)
    for (x, y) in ((-0.18, -0.06), (0.16, 0.05)):
        for k in range(3):
            p.lamina((x, y, 0.05), (0.2 * k - 0.2, 0.1, 1), 0.02, 0.12 + k * 0.03, 0.003, 4, punta=0.3)
    p.esfera(0.05, -0.05, 0.05, 0.035, 5, lados=8, anillos=4, achat=0.6)
    return p.objeto("deco_nv_pecera")


def nv_cesta_mascota():
    p = Pieza([NV_MADERA, NV_TELA_GRANATE, NV_TELA, NV_PELAJE_CL])
    nv_torno(p, [(0.24, 0.0), (0.27, 0.08), (0.28, 0.14)], 0, 20)
    p.anillo(0, 0, 0.14, 0.27, 0.025, 1, seg=20, lados=6)
    p.cil(0, 0, 0.03, 0.23, 0.23, 0.05, 2, lados=20)
    p.esfera(0.08, 0.05, 0.10, 0.05, 3, lados=10, anillos=5, achat=0.5)
    return p.objeto("deco_nv_cesta_mascota")


def nv_comederos():
    p = Pieza([NV_GRIS_CL, NV_ROJO, NV_AGUA, NV_RACION, NV_GRIS_OSC])
    p.caja(0, 0, 0.0, 0.40, 0.20, 0.015, 4)
    for (x, mi, rel) in ((-0.09, 1, 2), (0.09, 0, 3)):
        nv_torno_en(p, x, 0, [(0.05, 0.015), (0.07, 0.07)], mi, 16)
        p.cil(x, 0, 0.05, 0.06, 0.06, 0.006, rel, lados=16)
    for k in range(5):
        p.esfera(0.08 + (k % 3) * 0.015 - 0.015, -0.01 + (k // 3) * 0.02, 0.058, 0.012, 3, lados=6, anillos=4)
    return p.objeto("deco_nv_comederos")


def nv_mascota_dormida():
    p = Pieza([NV_PELAJE, NV_PELAJE_CL, NV_NEGRO, NV_CARNIVORA])
    p.esfera(0, 0, 0.09, 0.16, 0, lados=16, anillos=8, achat=0.55)
    p.esfera(0.14, 0.06, 0.08, 0.075, 0, lados=12, anillos=7, achat=0.85)
    p.esfera(0.19, 0.10, 0.06, 0.035, 1, lados=8, anillos=5)
    p.esfera(0.215, 0.12, 0.065, 0.01, 2, lados=6, anillos=4)
    for s in (-1, 1):
        p.lamina((0.14 + s * 0.03, 0.03, 0.14), (s * 0.4 - 0.4, -0.3, 1), 0.04, 0.10, 0.01, 0, punta=0.2)
    pts = [(-0.14, 0.0, 0.05), (-0.18, 0.10, 0.03), (-0.08, 0.18, 0.03), (0.04, 0.16, 0.03)]
    for a, b in zip(pts, pts[1:]):
        p.tubo(a, b, 0.03, 0.025, 1, lados=8)
    p.esfera(0.02, -0.12, 0.03, 0.04, 1, lados=8, anillos=4, achat=0.5)
    return p.objeto("deco_nv_mascota_dormida")


CATALOGO += [
    ("nv_estatua_guerrero", nv_estatua_guerrero, "Estatuilla de guerrero", "nave_trofeos", "suelo", "nave"),
    ("nv_huevo_fosil", nv_huevo_fosil, "Huevo fósil de criatura", "nave_trofeos", "suelo", "nave"),
    ("nv_craneo_bestia", nv_craneo_bestia, "Cráneo de bestia", "nave_trofeos", "suelo", "nave"),
    ("nv_baston_ceremonial", nv_baston_ceremonial, "Bastón ceremonial", "nave_trofeos", "suelo", "nave"),
    ("nv_granada_vitrina", nv_granada_vitrina, "Granada desactivada en vitrina", "nave_trofeos", "suelo", "nave"),
    ("nv_cartel_recompensa", nv_cartel_recompensa, "Cartel de «Se busca»", "nave_trofeos", "pared", "nave"),
    ("nv_copa_carreras", nv_copa_carreras, "Copa de carreras", "nave_trofeos", "suelo", "nave"),
    ("nv_maqueta_estacion", nv_maqueta_estacion, "Maqueta de estación orbital", "nave_trofeos", "suelo", "nave"),
    ("nv_escudo_tribal", nv_escudo_tribal, "Escudo tribal", "nave_trofeos", "pared", "nave"),
    ("nv_vibrocuchillo", nv_vibrocuchillo, "Vibrocuchillo en estuche", "nave_trofeos", "suelo", "nave"),
    ("nv_helecho_colgante", nv_helecho_colgante, "Helecho colgante", "nave_plantas", "techo", "nave"),
    ("nv_planta_carnivora", nv_planta_carnivora, "Planta carnívora", "nave_plantas", "suelo", "nave"),
    ("nv_arbolito_cristal", nv_arbolito_cristal, "Arbolito de cristal", "nave_plantas", "suelo", "nave"),
    ("nv_bandeja_musgo", nv_bandeja_musgo, "Bandeja de musgo y piedras", "nave_plantas", "suelo", "nave"),
    ("nv_flores_maceta", nv_flores_maceta, "Flores en maceta", "nave_plantas", "suelo", "nave"),
    ("nv_enredadera_pared", nv_enredadera_pared, "Enredadera en espaldera", "nave_plantas", "pared", "nave"),
    ("nv_foco_suelo", nv_foco_suelo, "Foco de trípode", "nave_luces", "suelo", "nave"),
    ("nv_lampara_lava", nv_lampara_lava, "Lámpara de lava", "nave_luces", "suelo", "nave"),
    ("nv_guirnalda_techo", nv_guirnalda_techo, "Guirnalda de luces", "nave_luces", "techo", "nave"),
    ("nv_neon_pared", nv_neon_pared, "Letrero de neón de cantina", "nave_luces", "pared", "nave"),
    ("nv_candelabro_mesa", nv_candelabro_mesa, "Candelabro de mesa", "nave_luces", "suelo", "nave"),
    ("nv_laud_estelar", nv_laud_estelar, "Laúd en soporte", "nave_ocio", "suelo", "nave"),
    ("nv_tambor", nv_tambor, "Tambor de mano", "nave_ocio", "suelo", "nave"),
    ("nv_flauta_soporte", nv_flauta_soporte, "Flauta en soporte", "nave_ocio", "suelo", "nave"),
    ("nv_diana", nv_diana, "Diana con dardos", "nave_ocio", "pared", "nave"),
    ("nv_recreativa", nv_recreativa, "Máquina recreativa", "nave_ocio", "suelo", "nave"),
    ("nv_pesas", nv_pesas, "Pesas", "nave_ocio", "suelo", "nave"),
    ("nv_balon", nv_balon, "Balón en soporte", "nave_ocio", "suelo", "nave"),
    ("nv_altavoz", nv_altavoz, "Altavoz", "nave_ocio", "suelo", "nave"),
    ("nv_jaula_ave", nv_jaula_ave, "Jaula con ave", "nave_mascotas", "suelo", "nave"),
    ("nv_pecera", nv_pecera, "Pecera", "nave_mascotas", "suelo", "nave"),
    ("nv_cesta_mascota", nv_cesta_mascota, "Cesta para mascota", "nave_mascotas", "suelo", "nave"),
    ("nv_comederos", nv_comederos, "Comederos", "nave_mascotas", "suelo", "nave"),
    ("nv_mascota_dormida", nv_mascota_dormida, "Mascota dormida", "nave_mascotas", "suelo", "nave"),
]
