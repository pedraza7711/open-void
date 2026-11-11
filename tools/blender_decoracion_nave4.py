# Decoracion PARA NAVES, segunda serie, parte 1 de 3 (tanda 4): mas puente,
# camarote, pasillo y bodega. Mismas reglas que blender_decoracion_nave1.py
# (se carga despues de las tres primeras y usa sus materiales y ayudantes).

NV_ESPEJO = material("dnave_espejo", (0.80, 0.85, 0.90), 0.02, 1.0)
NV_ARENA = material("dnave_arena_reloj", (0.85, 0.70, 0.40), 0.9)
NV_PERLA = material("dnave_perla", (0.92, 0.88, 0.82), 0.25, 0.1)
NV_ROSA = material("dnave_perfume_rosa", (0.85, 0.35, 0.55), 0.1, 0.0, None, 0.0, 0.7)
NV_VERDE_BOT = material("dnave_perfume_verde", (0.25, 0.70, 0.45), 0.1, 0.0, None, 0.0, 0.7)
NV_SALIDA = material("dnave_luz_salida", (0.3, 1.0, 0.4), 0.3, 0.0, (0.15, 1.0, 0.30), 4.0)
NV_GRANO = material("dnave_grano", (0.72, 0.58, 0.32), 1.0)
NV_AGUA = material("dnave_agua", (0.30, 0.55, 0.85), 0.05, 0.0, None, 0.0, 0.55)


def nv_torno_en(p, cx, cy, perfil, mi, lados=16):
    """Como nv_torno, pero con el eje en (cx, cy)."""
    for (r0, z0), (r1, z1) in zip(perfil, perfil[1:]):
        if z1 - z0 > 1e-5:
            p.cil(cx, cy, z0, r0, r1, z1 - z0, mi, lados=lados)


# ================================ PUENTE ================================

def nv_consola_comunicaciones():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_PANT_VERDE, NV_LUZ_AMBAR, NV_LUZ_ROJA, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.50, 0.30, 0.10, 0)
    # Atril inclinado en la mitad de atras; la pantalla va sobre su cara.
    p.hexa([(-0.25, -0.15, 0.10), (0.25, -0.15, 0.10), (0.25, 0.0, 0.10), (-0.25, 0.0, 0.10),
            (-0.25, -0.15, 0.30), (0.25, -0.15, 0.30), (0.25, -0.08, 0.30), (-0.25, -0.08, 0.30)], 0)
    nv_pantalla(p, -0.06, 0.001, 0.115, 0.30, 0.16, 1, 2, inclina=0.07)
    p.caja(0.18, -0.03, 0.18, 0.08, 0.004, 0.06, 1)
    for k in range(2):
        p.cil(0.16 + k * 0.04, -0.02, 0.20, 0.012, 0.012, 0.004, 3 + k, lados=8)
    for k in range(3):
        p.tubo((0.12 + k * 0.05, 0.05, 0.10), (0.12 + k * 0.05, 0.08, 0.13), 0.006, 0.006, 5, lados=6)
    nv_botones(p, -0.08, 0.08, 0.10, 6, 0.045, [3, 4, 3, 1])
    p.tubo((0.20, -0.12, 0.30), (0.22, -0.14, 0.48), 0.005, 0.004, 1, lados=5)
    return p.objeto("deco_nv_consola_comunicaciones")


def nv_holo_rumbo():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_HOLO, NV_HOLO_ROJO])
    p.cil(0, 0, 0.0, 0.10, 0.11, 0.05, 0, lados=14)
    p.cil(0, 0, 0.05, 0.06, 0.06, 0.01, 1, lados=12)
    p.anillo(0, 0, 0.24, 0.12, 0.004, 2, seg=24, lados=4)
    p.anillo(0, 0, 0.24, 0.12, 0.003, 2, seg=24, plano="xz", lados=4)
    p.hexa([(-0.015, -0.10, 0.23), (0.015, -0.10, 0.23), (0.015, 0.06, 0.23), (-0.015, 0.06, 0.23),
            (-0.015, -0.10, 0.25), (0.015, -0.10, 0.25), (0.015, 0.06, 0.25), (-0.015, 0.06, 0.25)], 3)
    p.hexa([(-0.05, 0.06, 0.225), (0.05, 0.06, 0.225), (0.002, 0.13, 0.225), (-0.002, 0.13, 0.225),
            (-0.05, 0.06, 0.255), (0.05, 0.06, 0.255), (0.002, 0.13, 0.255), (-0.002, 0.13, 0.255)], 3)
    return p.objeto("deco_nv_holo_rumbo")


def nv_telescopio():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC, NV_MADERA, NV_CRISTAL, NV_NEGRO])
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.3
        p.tubo((0, 0, 0.62), (math.cos(a) * 0.26, math.sin(a) * 0.26, 0.0), 0.014, 0.012, 2, lados=6)
    p.cil(0, 0, 0.60, 0.04, 0.04, 0.05, 1, lados=10)
    p.tubo((-0.02, -0.34, 0.60), (0.02, 0.30, 0.82), 0.045, 0.06, 0, lados=14)
    p.tubo((0.02, 0.30, 0.82), (0.025, 0.34, 0.835), 0.065, 0.065, 1, lados=14)
    p.tubo((0.025, 0.338, 0.834), (0.026, 0.342, 0.836), 0.055, 0.055, 3, lados=14)
    p.tubo((-0.02, -0.34, 0.60), (-0.025, -0.40, 0.58), 0.02, 0.015, 4, lados=8)
    p.tubo((0.0, 0.0, 0.70), (0.0, 0.0, 0.66), 0.03, 0.03, 1, lados=8)
    return p.objeto("deco_nv_telescopio")


def nv_globo_planetario():
    p = Pieza([NV_BRONCE, NV_MADERA, NV_AZUL, NV_VERDE_MIL, NV_BLANCO])
    p.cil(0, 0, 0.0, 0.10, 0.12, 0.03, 1, lados=16)
    p.tubo((0, 0, 0.03), (0, 0, 0.10), 0.015, 0.015, 0)
    for k in range(12):
        a0 = -1.9 + k * 0.32
        a1 = a0 + 0.32
        p.tubo((math.cos(a0) * 0.16, 0, 0.26 + math.sin(a0) * 0.16), (math.cos(a1) * 0.16, 0, 0.26 + math.sin(a1) * 0.16), 0.006, 0.006, 0, lados=5)
    p.esfera(0, 0, 0.26, 0.14, 2, lados=18, anillos=10)
    for (x, y, z, r) in ((0.06, 0.10, 0.30, 0.06), (-0.09, 0.05, 0.22, 0.05), (0.02, -0.11, 0.24, 0.05)):
        p.esfera(x, y, z, r, 3, lados=8, anillos=5, achat=0.5)
    p.esfera(0, 0, 0.395, 0.035, 4, lados=10, anillos=4, achat=0.4)
    return p.objeto("deco_nv_globo_planetario")


def nv_computadora_navegacion():
    p = Pieza([NV_GRIS_CL, NV_GRIS_OSC, NV_PANT_AMBAR, NV_LUZ_VERDE, NV_LUZ_AMBAR])
    p.caja(0, 0, 0.0, 0.40, 0.30, 0.22, 0)
    p.caja(0, 0.151, 0.02, 0.36, 0.004, 0.18, 1)
    for k in range(10):
        p.caja(-0.15 + (k % 5) * 0.075, 0.155, 0.04 + (k // 5) * 0.06, 0.05, 0.004, 0.035, 2 if k % 3 else 1)
    p.caja(0.12, 0.155, 0.17, 0.10, 0.004, 0.03, 3)
    for x in (-0.12, -0.06, 0.0):
        p.cil(x, 0.155, 0.17, 0.012, 0.012, 0.012, 4, lados=8)
    p.caja(0, 0, 0.22, 0.30, 0.20, 0.02, 1)
    return p.objeto("deco_nv_computadora_navegacion")


def nv_panel_interruptores():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_BLANCO, NV_LUZ_ROJA, NV_LUZ_VERDE, NV_AMARILLO])
    p.caja(0, 0.02, 0.0, 0.46, 0.04, 0.34, 0)
    p.caja(0, 0.041, 0.02, 0.42, 0.004, 0.30, 1)
    for fila in range(3):
        for k in range(6):
            x = -0.17 + k * 0.068
            z = 0.06 + fila * 0.10
            p.caja(x, 0.045, z, 0.03, 0.008, 0.05, 2)
            p.tubo((x, 0.048, z + 0.025), (x, 0.075, z + 0.035 + (0.01 if (k + fila) % 2 else -0.02)), 0.004, 0.004, 5, lados=5)
            p.caja(x, 0.046, z + 0.058, 0.01, 0.004, 0.01, 3 if (k + fila) % 3 == 0 else 4)
    return p.objeto("deco_nv_panel_interruptores")


def nv_auriculares():
    p = Pieza([NV_GRIS_OSC, NV_NEGRO, NV_BRONCE, NV_CUERO_OSC, NV_LUZ_AMBAR])
    p.cil(0, 0, 0.0, 0.07, 0.08, 0.02, 0, lados=12)
    p.tubo((0, 0, 0.02), (0, 0, 0.22), 0.01, 0.01, 2)
    for k in range(10):
        a0 = math.pi * k / 10
        a1 = math.pi * (k + 1) / 10
        p.tubo((math.cos(a0) * 0.09, 0, 0.16 + math.sin(a0) * 0.09), (math.cos(a1) * 0.09, 0, 0.16 + math.sin(a1) * 0.09), 0.010, 0.010, 1, lados=6)
    for s in (-1, 1):
        p.tubo((s * 0.08, 0, 0.13), (s * 0.11, 0, 0.13), 0.04, 0.04, 3, lados=12)
        p.tubo((s * 0.11, 0, 0.13), (s * 0.115, 0, 0.13), 0.03, 0.03, 0, lados=12)
    p.tubo((-0.10, 0.02, 0.12), (-0.05, 0.08, 0.10), 0.005, 0.004, 1, lados=5)
    p.cil(-0.05, 0.08, 0.098, 0.008, 0.008, 0.01, 4, lados=6)
    return p.objeto("deco_nv_auriculares")


def nv_carta_estelar_mesa():
    p = Pieza([NV_PAPEL, NV_AZUL, NV_BRONCE, NV_NEGRO, NV_ROJO])
    p.caja(0, 0, 0.0, 0.70, 0.46, 0.004, 0)
    p.caja(0, 0, 0.004, 0.62, 0.38, 0.001, 1)
    for k in range(18):
        x = -0.26 + (k * 0.137) % 0.52
        y = -0.16 + (k * 0.071) % 0.32
        p.cil(x, y, 0.005, 0.006, 0.006, 0.002, 2, lados=6)
    p.tubo((-0.20, -0.10, 0.006), (0.05, 0.08, 0.006), 0.002, 0.002, 4, lados=4)
    p.tubo((0.05, 0.08, 0.006), (0.22, -0.05, 0.006), 0.002, 0.002, 4, lados=4)
    for (x, y) in ((-0.33, -0.21), (0.33, 0.21)):
        p.cil(x, y, 0.004, 0.025, 0.025, 0.03, 2, lados=10)
    p.tubo((0.10, -0.18, 0.012), (0.28, -0.14, 0.012), 0.005, 0.005, 3, lados=6)
    return p.objeto("deco_nv_carta_estelar_mesa")


# =============================== CAMAROTE ===============================

def nv_espejo_pared():
    p = Pieza([NV_BRONCE, NV_ESPEJO, NV_BRONCE_OSC])
    for k in range(16):
        a0 = 2 * math.pi * k / 16
        a1 = 2 * math.pi * (k + 1) / 16
        p.tubo((math.cos(a0) * 0.22, 0.02, 0.30 + math.sin(a0) * 0.30), (math.cos(a1) * 0.22, 0.02, 0.30 + math.sin(a1) * 0.30), 0.018, 0.018, 0, lados=6)
    p.hexa([(-0.21, 0.006, 0.02), (0.21, 0.006, 0.02), (0.21, 0.012, 0.02), (-0.21, 0.012, 0.02),
            (-0.21, 0.006, 0.58), (0.21, 0.006, 0.58), (0.21, 0.012, 0.58), (-0.21, 0.012, 0.58)], 1)
    p.caja(0, 0.005, 0.0, 0.10, 0.01, 0.02, 2)
    return p.objeto("deco_nv_espejo_pared")


def nv_perchero():
    p = Pieza([NV_BRONCE_OSC, NV_BRONCE, NV_CUERO, NV_TELA_GRANATE, NV_TELA])
    for k in range(4):
        a = math.pi * k / 2 + 0.4
        p.tubo((0, 0, 0.10), (math.cos(a) * 0.22, math.sin(a) * 0.22, 0.0), 0.014, 0.012, 0, lados=6)
    p.tubo((0, 0, 0.0), (0, 0, 1.55), 0.018, 0.016, 0, lados=8)
    for k in range(4):
        a = math.pi * k / 2
        p.tubo((0, 0, 1.45), (math.cos(a) * 0.12, math.sin(a) * 0.12, 1.52), 0.008, 0.008, 1, lados=5)
    p.esfera(0, 0, 1.57, 0.03, 1, lados=8, anillos=5)
    p.hexa([(0.06, -0.08, 0.95), (0.22, -0.08, 0.95), (0.22, 0.08, 0.95), (0.06, 0.08, 0.95),
            (0.08, -0.06, 1.46), (0.14, -0.06, 1.46), (0.14, 0.06, 1.46), (0.08, 0.06, 1.46)], 2)
    p.tubo((-0.08, 0.0, 1.46), (-0.14, 0.02, 1.00), 0.035, 0.05, 3, lados=8)
    p.esfera(-0.10, -0.10, 1.40, 0.07, 4, lados=10, anillos=5, achat=0.45)
    return p.objeto("deco_nv_perchero")


def nv_neceser():
    p = Pieza([NV_CUERO, NV_BRONCE, NV_BLANCO, NV_VERDE_BOT])
    p.tubo((-0.13, 0, 0.07), (0.13, 0, 0.07), 0.07, 0.07, 0, lados=12)
    p.tubo((-0.13, 0, 0.07), (-0.135, 0, 0.07), 0.06, 0.06, 0, lados=12)
    p.tubo((-0.10, 0, 0.14), (0.10, 0, 0.14), 0.006, 0.006, 1, lados=5)
    p.cil(0.18, 0.04, 0.0, 0.022, 0.022, 0.12, 2, lados=10)
    p.cil(0.18, 0.04, 0.12, 0.012, 0.012, 0.02, 1, lados=8)
    p.cil(0.20, -0.05, 0.0, 0.018, 0.018, 0.08, 3, lados=10)
    return p.objeto("deco_nv_neceser")


def nv_zapatillas():
    p = Pieza([NV_TELA_AZUL, NV_TELA, NV_BLANCO])
    for x, a in ((-0.07, 0.1), (0.08, -0.15)):
        c, s = math.cos(a), math.sin(a)
        p.caja_rot(x, 0, 0.0, 0.09, 0.26, 0.02, a, 2)
        p.caja_rot(x - s * 0.04, c * 0.04, 0.02, 0.085, 0.16, 0.04, a, 0)
        p.caja_rot(x + s * 0.08, -c * 0.08, 0.02, 0.08, 0.06, 0.015, a, 1)
    return p.objeto("deco_nv_zapatillas")


def nv_datalibros_apilados():
    p = Pieza([NV_TELA_GRANATE, NV_TELA_AZUL, NV_CUERO, NV_PAPEL, NV_ORO, NV_VERDE_MIL])
    z = 0.0
    for k, (sx, sy, h, g, mi) in enumerate(((0.26, 0.18, 0.04, 0.0, 0), (0.24, 0.17, 0.035, 0.12, 1), (0.22, 0.16, 0.05, -0.08, 2),
                                            (0.25, 0.18, 0.03, 0.2, 5), (0.20, 0.15, 0.045, -0.15, 1))):
        p.caja_rot(0, 0, z, sx, sy, h, g, mi)
        p.caja_rot(0.004, 0, z + 0.004, sx - 0.01, sy - 0.01, h - 0.008, g, 3)
        p.caja_rot(0, 0, z + h * 0.4, sx + 0.002, 0.03, h * 0.2, g, 4)
        z += h
    return p.objeto("deco_nv_datalibros_apilados")


def nv_estante_pared():
    p = Pieza([NV_BRONCE_OSC, NV_MADERA, NV_LIQ_AZUL, NV_CRISTAL, NV_HOLO, NV_TELA_GRANATE])
    p.caja(0, 0.12, 0.0, 0.70, 0.24, 0.03, 1)
    for x in (-0.28, 0.28):
        p.hexa([(x - 0.01, 0.0, 0.03), (x + 0.01, 0.0, 0.03), (x + 0.01, 0.20, 0.03), (x - 0.01, 0.20, 0.03),
                (x - 0.01, 0.0, 0.03), (x + 0.01, 0.0, 0.03), (x + 0.01, 0.0, -0.14), (x - 0.01, 0.0, -0.14)], 0)
    p.caja(0, 0.005, -0.14, 0.60, 0.01, 0.17, 0)
    p.cil(-0.22, 0.12, 0.03, 0.03, 0.03, 0.16, 2, lados=10)
    p.cil(-0.22, 0.12, 0.03, 0.035, 0.035, 0.17, 3, lados=10)
    p.cil(-0.12, 0.12, 0.03, 0.04, 0.04, 0.02, 0, lados=10)
    p.esfera(-0.12, 0.12, 0.09, 0.04, 4, lados=10, anillos=6)
    for k in range(5):
        p.caja(0.06 + k * 0.035, 0.12, 0.03, 0.03, 0.16, 0.14 + (k % 2) * 0.03, 5 if k % 2 else 1)
    return p.objeto("deco_nv_estante_pared")


def nv_reloj_arena():
    p = Pieza([NV_MADERA, NV_CRISTAL, NV_ARENA, NV_BRONCE])
    for z in (0.0, 0.26):
        p.cil(0, 0, z, 0.08, 0.08, 0.025, 0, lados=6)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((math.cos(a) * 0.065, math.sin(a) * 0.065, 0.025), (math.cos(a) * 0.065, math.sin(a) * 0.065, 0.26), 0.008, 0.008, 3, lados=6)
    nv_torno(p, [(0.05, 0.025), (0.055, 0.07), (0.01, 0.1425), (0.055, 0.215), (0.05, 0.26)], 1, 14)
    nv_torno(p, [(0.045, 0.025), (0.045, 0.06), (0.02, 0.09)], 2, 12)
    p.cil(0, 0, 0.16, 0.001, 0.03, 0.03, 2, lados=10)
    return p.objeto("deco_nv_reloj_arena")


def nv_joyero():
    p = Pieza([NV_MADERA, NV_ORO, NV_TELA_GRANATE, NV_PERLA, NV_CRISTAL_ENERGIA])
    p.caja(0, 0, 0.0, 0.22, 0.15, 0.08, 0)
    p.caja(0, 0, 0.075, 0.20, 0.13, 0.008, 2)
    p.hexa([(-0.11, -0.075, 0.08), (0.11, -0.075, 0.08), (0.11, -0.065, 0.08), (-0.11, -0.065, 0.08),
            (-0.11, -0.12, 0.22), (0.11, -0.12, 0.22), (0.11, -0.11, 0.22), (-0.11, -0.11, 0.22)], 0)
    p.caja(0, 0.076, 0.03, 0.03, 0.004, 0.02, 1)
    for k in range(7):
        a = 2 * math.pi * k / 7
        p.esfera(math.cos(a) * 0.05, math.sin(a) * 0.035, 0.09, 0.009, 3, lados=6, anillos=4)
    p.tubo((0.07, 0.02, 0.09), (0.07, 0.02, 0.10), 0.015, 0.015, 4, lados=6)
    return p.objeto("deco_nv_joyero")


def nv_perfumes():
    p = Pieza([NV_ROSA, NV_VERDE_BOT, NV_ORO, NV_CRISTAL, NV_BRONCE])
    p.caja(0, 0, 0.0, 0.26, 0.14, 0.01, 4)
    for (x, y, r, h, mi) in ((-0.08, 0.0, 0.03, 0.10, 0), (0.0, 0.02, 0.025, 0.13, 1), (0.08, -0.01, 0.035, 0.08, 0)):
        nv_torno_en(p, x, y, [(r, 0.01), (r * 1.1, 0.01 + h * 0.5), (r * 0.5, 0.01 + h), (r * 0.3, 0.01 + h + 0.01)], mi, 12)
        p.esfera(x, y, 0.01 + h + 0.025, 0.018, 2, lados=8, anillos=5)
    return p.objeto("deco_nv_perfumes")


def nv_retrato_pintado():
    p = Pieza([NV_ORO, NV_MADERA, NV_TELA_AZUL, NV_CUERO, NV_PAPEL, NV_TELA_GRANATE])
    p.caja(0, 0.025, 0.0, 0.46, 0.05, 0.58, 0)
    p.caja(0, 0.052, 0.04, 0.38, 0.004, 0.50, 2)
    p.hexa([(-0.12, 0.056, 0.04), (0.12, 0.056, 0.04), (0.12, 0.06, 0.04), (-0.12, 0.06, 0.04),
            (-0.10, 0.056, 0.30), (0.10, 0.056, 0.30), (0.10, 0.06, 0.30), (-0.10, 0.06, 0.30)], 5)
    p.tubo((0, 0.058, 0.36), (0, 0.062, 0.36), 0.075, 0.075, 3, lados=14)
    p.tubo((0, 0.062, 0.36), (0, 0.064, 0.36), 0.06, 0.06, 4, lados=14)
    p.caja(0, 0.066, 0.36, 0.05, 0.002, 0.01, 1)
    return p.objeto("deco_nv_retrato_pintado")


def nv_taburete_plegable():
    p = Pieza([NV_GRIS, NV_TELA_GRANATE, NV_GRIS_OSC])
    for s in (-1, 1):
        p.tubo((s * 0.16, -0.14, 0.0), (s * 0.16, 0.14, 0.42), 0.012, 0.012, 0, lados=6)
        p.tubo((s * 0.16, 0.14, 0.0), (s * 0.16, -0.14, 0.42), 0.012, 0.012, 0, lados=6)
    p.tubo((-0.17, 0, 0.21), (0.17, 0, 0.21), 0.008, 0.008, 2, lados=5)
    p.caja(0, 0, 0.42, 0.34, 0.28, 0.025, 1)
    return p.objeto("deco_nv_taburete_plegable")


# =============================== PASILLO ===============================

def nv_pasamanos():
    p = Pieza([NV_BRONCE, NV_BRONCE_OSC])
    p.tubo((-0.50, 0.08, 0.10), (0.50, 0.08, 0.10), 0.02, 0.02, 0, lados=10)
    for x in (-0.42, 0.0, 0.42):
        p.tubo((x, 0.0, 0.10), (x, 0.08, 0.10), 0.012, 0.012, 1, lados=8)
        p.caja(x, 0.005, 0.10, 0.06, 0.01, 0.08, 1)
    return p.objeto("deco_nv_pasamanos")


def nv_senal_salida():
    p = Pieza([NV_GRIS_OSC, NV_SALIDA, NV_BLANCO])
    p.caja(0, 0.025, 0.0, 0.40, 0.05, 0.16, 0)
    p.caja(0, 0.051, 0.02, 0.36, 0.004, 0.12, 1)
    p.hexa([(0.08, 0.056, 0.05), (0.14, 0.056, 0.08), (0.14, 0.058, 0.08), (0.08, 0.058, 0.05),
            (0.08, 0.056, 0.11), (0.14, 0.056, 0.08), (0.14, 0.058, 0.08), (0.08, 0.058, 0.11)], 2)
    for k in range(4):
        p.caja(-0.12 + k * 0.05, 0.056, 0.05, 0.035, 0.002, 0.06, 2)
    return p.objeto("deco_nv_senal_salida")


def nv_numero_cubierta():
    p = Pieza([NV_AMARILLO, NV_NEGRO, NV_GRIS_OSC])
    p.caja(0, 0.01, 0.0, 0.34, 0.02, 0.22, 2)
    p.caja(0, 0.021, 0.015, 0.31, 0.004, 0.19, 0)
    for x in (-0.07, 0.07):
        p.caja(x, 0.025, 0.05, 0.02, 0.004, 0.12, 1)
        p.caja(x, 0.025, 0.05, 0.08, 0.004, 0.02, 1)
        p.caja(x, 0.025, 0.15, 0.08, 0.004, 0.02, 1)
    p.caja(0.10, 0.025, 0.05, 0.02, 0.004, 0.12, 1)
    return p.objeto("deco_nv_numero_cubierta")


def nv_caja_fusibles():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_AMARILLO, NV_NEGRO, NV_LUZ_ROJA])
    p.caja(0, 0.06, 0.0, 0.30, 0.12, 0.40, 0)
    p.caja(0.02, 0.121, 0.02, 0.24, 0.006, 0.36, 1)
    p.caja(0.02, 0.125, 0.28, 0.10, 0.004, 0.06, 2)
    p.hexa([(0.0, 0.126, 0.30), (0.02, 0.126, 0.33), (0.02, 0.128, 0.33), (0.0, 0.128, 0.30),
            (0.03, 0.126, 0.31), (0.05, 0.126, 0.33), (0.05, 0.128, 0.33), (0.03, 0.128, 0.31)], 3)
    p.caja(-0.12, 0.13, 0.18, 0.02, 0.02, 0.06, 1)
    p.caja(0.11, 0.126, 0.05, 0.015, 0.004, 0.015, 4)
    p.tubo((0.0, 0.06, 0.0), (0.0, 0.06, -0.20), 0.02, 0.02, 1, lados=8)
    return p.objeto("deco_nv_caja_fusibles")


def nv_manometro():
    p = Pieza([NV_BRONCE, NV_BLANCO, NV_NEGRO, NV_ROJO, NV_CRISTAL])
    p.tubo((0, 0.0, 0.14), (0, 0.06, 0.14), 0.012, 0.012, 0, lados=8)
    p.tubo((-0.14, 0.03, 0.0), (-0.14, 0.03, 0.28), 0.02, 0.02, 0, lados=10)
    p.tubo((-0.14, 0.03, 0.14), (0.0, 0.03, 0.14), 0.014, 0.014, 0, lados=8)
    p.tubo((0, 0.06, 0.14), (0, 0.09, 0.14), 0.08, 0.08, 0, lados=20)
    p.tubo((0, 0.09, 0.14), (0, 0.092, 0.14), 0.07, 0.07, 1, lados=20)
    for k in range(9):
        a = math.radians(-225 + k * 33.75)
        p.caja(math.cos(a) * 0.058, 0.094, 0.14 + math.sin(a) * 0.058, 0.004, 0.002, 0.004, 2)
    p.tubo((0, 0.095, 0.14), (0.04, 0.095, 0.17), 0.003, 0.002, 3, lados=4)
    p.tubo((0, 0.093, 0.14), (0, 0.1, 0.14), 0.072, 0.072, 4, lados=20)
    return p.objeto("deco_nv_manometro")


def nv_valvula_rueda():
    p = Pieza([NV_ROJO, NV_BRONCE_OSC, NV_GRIS_OSC])
    p.tubo((-0.25, 0.05, 0.0), (-0.25, 0.05, 0.40), 0.035, 0.035, 2, lados=12)
    p.cil(-0.25, 0.05, 0.18, 0.05, 0.05, 0.05, 1, lados=12)
    p.tubo((-0.25, 0.05, 0.20), (-0.10, 0.05, 0.20), 0.02, 0.02, 1, lados=8)
    p.tubo((-0.10, 0.05, 0.20), (-0.10, 0.12, 0.20), 0.015, 0.015, 1, lados=8)
    p.anillo(-0.10, 0.12, 0.20, 0.09, 0.010, 0, seg=20, plano="xz", lados=5)
    for k in range(4):
        a = math.pi * k / 2 + 0.4
        p.tubo((-0.10, 0.12, 0.20), (-0.10 + math.cos(a) * 0.09, 0.12, 0.20 + math.sin(a) * 0.09), 0.007, 0.007, 0, lados=5)
    return p.objeto("deco_nv_valvula_rueda")


def nv_cono_aviso():
    p = Pieza([NV_NARANJA, NV_BLANCO, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.30, 0.30, 0.03, 2)
    p.cil(0, 0, 0.03, 0.11, 0.02, 0.44, 0, lados=16)
    p.cil(0, 0, 0.16, 0.078, 0.064, 0.06, 1, lados=16)
    p.cil(0, 0, 0.30, 0.046, 0.034, 0.05, 1, lados=16)
    return p.objeto("deco_nv_cono_aviso")


def nv_fregona_cubo():
    p = Pieza([NV_AMARILLO, NV_GRIS_OSC, NV_AGUA, NV_MADERA, NV_TELA])
    p.cil(0, 0, 0.0, 0.13, 0.15, 0.24, 0, lados=16)
    p.cil(0, 0, 0.18, 0.13, 0.13, 0.004, 2, lados=16)
    p.anillo(0, 0, 0.24, 0.15, 0.008, 1, seg=16, lados=4)
    for k in range(8):
        a0 = math.pi * k / 8
        a1 = math.pi * (k + 1) / 8
        p.tubo((math.cos(a0) * 0.15, 0, 0.24 + math.sin(a0) * 0.10), (math.cos(a1) * 0.15, 0, 0.24 + math.sin(a1) * 0.10), 0.005, 0.005, 1, lados=4)
    p.tubo((0.03, 0.02, 0.12), (0.12, 0.10, 1.10), 0.014, 0.014, 3, lados=8)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.tubo((0.03, 0.02, 0.14), (0.03 + math.cos(a) * 0.07, 0.02 + math.sin(a) * 0.07, 0.19), 0.012, 0.010, 4, lados=5)
    return p.objeto("deco_nv_fregona_cubo")


def nv_carrito_herramientas():
    p = Pieza([NV_ROJO, NV_GRIS_OSC, NV_GRIS_CL, NV_NEGRO, NV_AMARILLO])
    p.caja(0, 0, 0.10, 0.60, 0.40, 0.60, 0)
    for k in range(4):
        z = 0.14 + k * 0.14
        p.caja(0, 0.201, z, 0.54, 0.006, 0.11, 0)
        p.tubo((-0.15, 0.21, z + 0.08), (0.15, 0.21, z + 0.08), 0.008, 0.008, 2, lados=6)
    p.caja(0, 0, 0.70, 0.62, 0.42, 0.02, 1)
    for (x, y) in ((-0.26, -0.16), (0.26, -0.16), (-0.26, 0.16), (0.26, 0.16)):
        p.tubo((x, y, 0.05), (x, y + 0.001, 0.05), 0.05, 0.05, 3, lados=10)
        p.tubo((x - 0.02, y, 0.05), (x + 0.02, y, 0.05), 0.05, 0.05, 3, lados=10)
    p.tubo((-0.18, 0.05, 0.72), (0.04, 0.05, 0.74), 0.012, 0.012, 2, lados=6)
    p.caja(0.18, -0.05, 0.72, 0.10, 0.06, 0.05, 4)
    return p.objeto("deco_nv_carrito_herramientas")


def nv_escalerilla():
    p = Pieza([NV_GRIS_CL, NV_NEGRO, NV_AMARILLO])
    for s in (-1, 1):
        p.tubo((s * 0.20, -0.18, 0.0), (s * 0.20, 0.0, 0.70), 0.015, 0.015, 0, lados=6)
        p.tubo((s * 0.20, 0.22, 0.0), (s * 0.20, 0.02, 0.68), 0.015, 0.015, 0, lados=6)
    for k in range(3):
        t = (k + 1) / 4
        p.caja(0, -0.18 + 0.18 * t, 0.70 * t - 0.02, 0.40, 0.10, 0.025, 1)
    p.caja(0, 0.0, 0.70, 0.42, 0.14, 0.03, 2)
    return p.objeto("deco_nv_escalerilla")


# ================================ BODEGA ================================

def nv_caja_alargada():
    p = Pieza([NV_VERDE_MIL, NV_GRIS_OSC, NV_AMARILLO, NV_BLANCO])
    p.caja(0, 0, 0.0, 1.00, 0.34, 0.30, 0)
    for x in (-0.46, -0.16, 0.16, 0.46):
        p.caja(x, 0, 0.0, 0.05, 0.36, 0.32, 1)
    p.caja(0.30, 0.171, 0.10, 0.18, 0.004, 0.10, 2)
    p.caja(-0.30, 0.171, 0.12, 0.14, 0.004, 0.05, 3)
    return p.objeto("deco_nv_caja_alargada")


def nv_sacos_grano():
    p = Pieza([NV_TELA, NV_GRANO, NV_CUERO_OSC])
    for (x, y, z, a) in ((-0.18, 0.0, 0.0, 0.1), (0.18, 0.02, 0.0, -0.1), (0.0, 0.0, 0.22, 0.05)):
        c, s = math.cos(a), math.sin(a)
        p.esfera(x, y, z + 0.12, 0.2, 0, lados=12, anillos=7, achat=0.6)
        p.caja_rot(x + c * 0.18, y - s * 0.18, z + 0.10, 0.08, 0.10, 0.06, a, 2)
    p.esfera(0.26, 0.12, 0.30, 0.03, 1, lados=6, anillos=4, achat=0.5)
    return p.objeto("deco_nv_sacos_grano")


def nv_bombonas_gas():
    p = Pieza([NV_GRIS_OSC, NV_AZUL, NV_NARANJA, NV_BRONCE])
    p.caja(0, 0, 0.0, 0.52, 0.24, 0.04, 0)
    for k, x in enumerate((-0.16, 0.0, 0.16)):
        p.cil(x, 0, 0.04, 0.075, 0.075, 0.62, 1 if k != 1 else 2, lados=14)
        p.esfera(x, 0, 0.66, 0.075, 1 if k != 1 else 2, lados=14, anillos=5, achat=0.6)
        p.cil(x, 0, 0.70, 0.02, 0.02, 0.05, 3, lados=8)
    p.tubo((-0.26, 0, 0.45), (0.26, 0, 0.45), 0.01, 0.01, 0, lados=6)
    for x in (-0.26, 0.26):
        p.tubo((x, 0, 0.04), (x, 0, 0.50), 0.014, 0.014, 0, lados=6)
    return p.objeto("deco_nv_bombonas_gas")


def nv_contenedor_muestras():
    p = Pieza([NV_BLANCO, NV_GRIS_OSC, NV_CRISTAL, NV_BACTA, NV_MINERAL, NV_LUZ_VERDE])
    p.caja(0, 0, 0.0, 0.44, 0.30, 0.10, 1)
    p.caja(0, 0, 0.10, 0.44, 0.30, 0.14, 0)
    for k in range(6):
        x = -0.15 + (k % 3) * 0.15
        y = -0.07 + (k // 3) * 0.14
        p.cil(x, y, 0.24, 0.03, 0.03, 0.12, 2, lados=10)
        p.cil(x, y, 0.245, 0.025, 0.025, 0.08, 3 if k % 2 else 4, lados=10)
        p.cil(x, y, 0.36, 0.032, 0.032, 0.015, 1, lados=10)
    p.caja(0.18, 0.151, 0.16, 0.02, 0.004, 0.02, 5)
    return p.objeto("deco_nv_contenedor_muestras")


def nv_caja_sellada():
    p = Pieza([NV_GRIS_OSC, NV_BRONCE, NV_HOLO_ROJO, NV_NEGRO])
    p.caja(0, 0, 0.0, 0.50, 0.50, 0.40, 0)
    for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        p.caja(dx * 0.23, dy * 0.23, 0.0, 0.06, 0.06, 0.40, 1)
    p.caja(0, 0.252, 0.12, 0.16, 0.004, 0.16, 3)
    p.caja(0, 0.26, 0.10, 0.20, 0.004, 0.20, 2)
    p.caja(0, 0, 0.40, 0.46, 0.46, 0.02, 3)
    return p.objeto("deco_nv_caja_sellada")


def nv_bobina_cable():
    p = Pieza([NV_MADERA, NV_NEGRO, NV_NARANJA])
    for x in (-0.14, 0.14):
        p.tubo((x - 0.015, 0, 0.26), (x + 0.015, 0, 0.26), 0.26, 0.26, 0, lados=18)
    p.tubo((-0.13, 0, 0.26), (0.13, 0, 0.26), 0.20, 0.20, 1, lados=18)
    for k in range(4):
        p.anillo(-0.09 + k * 0.06, 0, 0.26, 0.205, 0.012, 2 if k % 2 else 1, seg=18, plano="yz", lados=4)
    p.tubo((0.0, 0.20, 0.12), (0.10, 0.32, 0.0), 0.012, 0.012, 1, lados=6)
    return p.objeto("deco_nv_bobina_cable")


def nv_jaula_carga():
    p = Pieza([NV_GRIS, NV_GRIS_OSC, NV_NARANJA, NV_AMARILLO])
    p.caja(0, 0, 0.0, 0.60, 0.60, 0.04, 1)
    for (dx, dy) in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        p.tubo((dx * 0.28, dy * 0.28, 0.04), (dx * 0.28, dy * 0.28, 0.66), 0.014, 0.014, 0, lados=6)
    for z in (0.35, 0.66):
        for (a, b) in (((-0.28, -0.28), (0.28, -0.28)), ((0.28, -0.28), (0.28, 0.28)), ((0.28, 0.28), (-0.28, 0.28)), ((-0.28, 0.28), (-0.28, -0.28))):
            p.tubo((a[0], a[1], z), (b[0], b[1], z), 0.008, 0.008, 0, lados=5)
    for k in range(5):
        x = -0.20 + k * 0.10
        for y in (-0.28, 0.28):
            p.tubo((x, y, 0.04), (x, y, 0.66), 0.004, 0.004, 0, lados=4)
    p.caja(0.02, 0.0, 0.04, 0.36, 0.30, 0.28, 2)
    p.caja(0.02, 0.151, 0.14, 0.16, 0.004, 0.08, 3)
    return p.objeto("deco_nv_jaula_carga")


def nv_carretilla():
    p = Pieza([NV_AMARILLO, NV_NEGRO, NV_GRIS_OSC, NV_GRIS])
    p.caja(0, 0.10, 0.0, 0.40, 0.18, 0.02, 2)
    for s in (-1, 1):
        p.tubo((s * 0.18, 0.02, 0.02), (s * 0.18, -0.08, 1.05), 0.015, 0.015, 0, lados=6)
        p.tubo((s * 0.20, -0.02, 0.10), (s * 0.24, -0.02, 0.10), 0.09, 0.09, 1, lados=12)
    for z in (0.35, 0.65):
        p.tubo((-0.18, 0.02 - z * 0.095, z), (0.18, 0.02 - z * 0.095, z), 0.010, 0.010, 0, lados=5)
    p.tubo((-0.18, -0.08, 1.05), (0.18, -0.08, 1.05), 0.016, 0.016, 3, lados=6)
    p.caja(0, 0.12, 0.02, 0.34, 0.26, 0.30, 3)
    return p.objeto("deco_nv_carretilla")


def nv_pale_cajas():
    p = Pieza([NV_MADERA, NV_CREMA, NV_NARANJA, NV_GRIS_OSC])
    for x in (-0.28, 0.0, 0.28):
        p.caja(x, 0, 0.0, 0.08, 0.70, 0.08, 0)
    for y in (-0.30, -0.10, 0.10, 0.30):
        p.caja(0, y, 0.08, 0.70, 0.12, 0.02, 0)
    for k in range(6):
        x = -0.17 + (k % 3) * 0.17
        y = -0.15 + (k // 3) * 0.30
        p.caja(x, y, 0.10, 0.16, 0.28, 0.18, 1 if k % 2 else 2)
    for k in range(2):
        p.caja(-0.08 + k * 0.17, 0.0, 0.28, 0.16, 0.28, 0.16, 1)
    p.caja(0, 0, 0.44, 0.02, 0.72, 0.004, 3)
    return p.objeto("deco_nv_pale_cajas")


def nv_bidones_agua():
    p = Pieza([NV_AGUA, NV_BLANCO, NV_AZUL])
    for (x, y) in ((-0.13, 0.0), (0.13, 0.0), (0.0, 0.2)):
        p.caja(x, y, 0.0, 0.22, 0.18, 0.34, 0)
        p.cil(x, y, 0.34, 0.03, 0.03, 0.04, 1, lados=10)
        p.caja(x + 0.06, y, 0.34, 0.04, 0.03, 0.03, 2)
    return p.objeto("deco_nv_bidones_agua")


CATALOGO += [
    ("nv_consola_comunicaciones", nv_consola_comunicaciones, "Consola de comunicaciones", "nave_puente", "suelo", "nave"),
    ("nv_holo_rumbo", nv_holo_rumbo, "Holograma de rumbo", "nave_puente", "suelo", "nave"),
    ("nv_telescopio", nv_telescopio, "Telescopio de latón", "nave_puente", "suelo", "nave"),
    ("nv_globo_planetario", nv_globo_planetario, "Globo planetario", "nave_puente", "suelo", "nave"),
    ("nv_computadora_navegacion", nv_computadora_navegacion, "Computadora de astronavegación", "nave_puente", "suelo", "nave"),
    ("nv_panel_interruptores", nv_panel_interruptores, "Panel de interruptores", "nave_puente", "pared", "nave"),
    ("nv_auriculares", nv_auriculares, "Auriculares de comunicación", "nave_puente", "suelo", "nave"),
    ("nv_carta_estelar_mesa", nv_carta_estelar_mesa, "Carta estelar extendida", "nave_puente", "suelo", "nave"),
    ("nv_espejo_pared", nv_espejo_pared, "Espejo ovalado", "nave_camarote", "pared", "nave"),
    ("nv_perchero", nv_perchero, "Perchero con ropa", "nave_camarote", "suelo", "nave"),
    ("nv_neceser", nv_neceser, "Neceser de viaje", "nave_camarote", "suelo", "nave"),
    ("nv_zapatillas", nv_zapatillas, "Zapatillas de a bordo", "nave_camarote", "suelo", "nave"),
    ("nv_datalibros_apilados", nv_datalibros_apilados, "Libros apilados", "nave_camarote", "suelo", "nave"),
    ("nv_estante_pared", nv_estante_pared, "Estante de pared con recuerdos", "nave_camarote", "pared", "nave"),
    ("nv_reloj_arena", nv_reloj_arena, "Reloj de arena", "nave_camarote", "suelo", "nave"),
    ("nv_joyero", nv_joyero, "Joyero", "nave_camarote", "suelo", "nave"),
    ("nv_perfumes", nv_perfumes, "Frascos de perfume", "nave_camarote", "suelo", "nave"),
    ("nv_retrato_pintado", nv_retrato_pintado, "Retrato pintado", "nave_camarote", "pared", "nave"),
    ("nv_taburete_plegable", nv_taburete_plegable, "Taburete plegable", "nave_camarote", "suelo", "nave"),
    ("nv_pasamanos", nv_pasamanos, "Pasamanos", "nave_pasillo", "pared", "nave"),
    ("nv_senal_salida", nv_senal_salida, "Señal de salida luminosa", "nave_pasillo", "pared", "nave"),
    ("nv_numero_cubierta", nv_numero_cubierta, "Número de cubierta", "nave_pasillo", "pared", "nave"),
    ("nv_caja_fusibles", nv_caja_fusibles, "Caja de fusibles", "nave_pasillo", "pared", "nave"),
    ("nv_manometro", nv_manometro, "Manómetro de presión", "nave_pasillo", "pared", "nave"),
    ("nv_valvula_rueda", nv_valvula_rueda, "Válvula de rueda", "nave_pasillo", "pared", "nave"),
    ("nv_cono_aviso", nv_cono_aviso, "Cono de aviso", "nave_pasillo", "suelo", "nave"),
    ("nv_fregona_cubo", nv_fregona_cubo, "Fregona y cubo", "nave_pasillo", "suelo", "nave"),
    ("nv_carrito_herramientas", nv_carrito_herramientas, "Carrito de herramientas", "nave_pasillo", "suelo", "nave"),
    ("nv_escalerilla", nv_escalerilla, "Escalerilla de mantenimiento", "nave_pasillo", "suelo", "nave"),
    ("nv_caja_alargada", nv_caja_alargada, "Caja de carga alargada", "nave_bodega", "suelo", "nave"),
    ("nv_sacos_grano", nv_sacos_grano, "Sacos de grano", "nave_bodega", "suelo", "nave"),
    ("nv_bombonas_gas", nv_bombonas_gas, "Bombonas de gas", "nave_bodega", "suelo", "nave"),
    ("nv_contenedor_muestras", nv_contenedor_muestras, "Contenedor de muestras", "nave_bodega", "suelo", "nave"),
    ("nv_caja_sellada", nv_caja_sellada, "Caja con sello holográfico", "nave_bodega", "suelo", "nave"),
    ("nv_bobina_cable", nv_bobina_cable, "Bobina de cable", "nave_bodega", "suelo", "nave"),
    ("nv_jaula_carga", nv_jaula_carga, "Jaula de carga", "nave_bodega", "suelo", "nave"),
    ("nv_carretilla", nv_carretilla, "Carretilla de carga", "nave_bodega", "suelo", "nave"),
    ("nv_pale_cajas", nv_pale_cajas, "Palé de cajas", "nave_bodega", "suelo", "nave"),
    ("nv_bidones_agua", nv_bidones_agua, "Bidones de agua", "nave_bodega", "suelo", "nave"),
]
