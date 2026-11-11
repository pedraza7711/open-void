# Tanda "inspirada en Star Wars Galaxies", parte 1 de 3: hologramas, droides,
# trofeos y mesas de juego.
#
# Investigado el sistema de decoracion de SWG (muebles, arte decorativo con
# hologramas, plantas, miniaturas, posters y trofeos; tapices, fuentes,
# jardines, braseros, banderas, droides apagados, naves y vehiculos de
# exhibicion, craneos, acuarios, chimeneas y mesas de juego), estas piezas
# recrean el ESPIRITU de cada categoria con diseno propio y nombres
# genericos: nada de marcas ni nombres protegidos.
#
# Se carga con exec() desde blender_decoracion.py, en su mismo espacio de
# nombres: usa Pieza, material() y los materiales que ya existen, y AÑADE
# sus entradas a CATALOGO. Convencion de ejes de siempre: origen en el
# centro de la huella, frente a +Y. Las piezas "pared" tienen su fondo en
# y=0 y sobresalen hacia +Y, a la altura a la que se cuelgan.

HOLO = material("deco_holo", (0.30, 0.80, 1.00), 0.3, 0.0, (0.20, 0.75, 1.00), 3.2, 0.62)
HOLO_AMBAR = material("deco_holo_ambar", (1.0, 0.7, 0.2), 0.3, 0.0, (1.0, 0.62, 0.15), 3.0, 0.62)
HOLO_ROJO = material("deco_holo_rojo", (1.0, 0.3, 0.25), 0.3, 0.0, (1.0, 0.2, 0.15), 3.0, 0.62)
HUESO = material("deco_hueso", (0.86, 0.81, 0.68), 0.85)
HUESO_OSC = material("deco_hueso_oscuro", (0.62, 0.55, 0.42), 0.9)
PIEL = material("deco_piel", (0.46, 0.34, 0.22), 1.0)
PIEL2 = material("deco_piel_clara", (0.66, 0.54, 0.38), 1.0)
MADERA_OSC = material("deco_madera_oscura", (0.20, 0.12, 0.07), 0.85)
FIELTRO = material("deco_fieltro", (0.08, 0.34, 0.20), 1.0)
AZUL_DROIDE = material("deco_azul_droide", (0.10, 0.22, 0.55), 0.4, 0.4)
OJO_ROJO = material("deco_ojo_rojo", (1.0, 0.1, 0.1), 0.3, 0.0, (1.0, 0.05, 0.05), 6.0)
OJO_AMBAR = material("deco_ojo_ambar", (1.0, 0.7, 0.2), 0.3, 0.0, (1.0, 0.6, 0.1), 5.0)
ORO_VIEJO = material("deco_oro_viejo", (0.72, 0.55, 0.20), 0.35, 1.0)


def puntos_arco(cx, cy, cz, R, a0, a1, n, plano="xz"):
    """Puntos sobre un arco de circunferencia, en el plano dado."""
    pts = []
    for k in range(n + 1):
        a = a0 + (a1 - a0) * k / n
        if plano == "xz":
            pts.append((cx + math.cos(a) * R, cy, cz + math.sin(a) * R))
        elif plano == "yz":
            pts.append((cx, cy + math.cos(a) * R, cz + math.sin(a) * R))
        else:
            pts.append((cx + math.cos(a) * R, cy + math.sin(a) * R, cz))
    return pts


def cadena(p, pts, r0, r1, mi, lados=6):
    """Tubos encadenados con radio decreciente: cuernos, costillas, colmillos."""
    n = len(pts) - 1
    for i in range(n):
        ra = r0 + (r1 - r0) * i / n
        rb = r0 + (r1 - r0) * (i + 1) / n
        p.tubo(pts[i], pts[i + 1], ra, rb, mi, lados)


def secciones(p, sec, mi):
    """Solido por secciones transversales (y, semiancho, z_bajo, z_alto):
    fuselajes, hocicos, cascos."""
    for a, b in zip(sec[:-1], sec[1:]):
        p.hexa([(-a[1], a[0], a[2]), (a[1], a[0], a[2]), (a[1], a[0], a[3]), (-a[1], a[0], a[3]),
                (-b[1], b[0], b[2]), (b[1], b[0], b[2]), (b[1], b[0], b[3]), (-b[1], b[0], b[3])], mi)


def caza_pieza(p, z0, S, m_cuerpo, m_ala, m_luz, m_cabina, m_detalle=None):
    """Caza ligero de morro a +Y: fuselaje, alas en flecha, cabina, deriva y
    dos toberas. Se reutiliza en el holograma, la maqueta y la nave grande."""
    m_detalle = m_detalle if m_detalle is not None else m_ala

    def q(x, y, z):
        return (x * S, y * S, z0 + z * S)

    sec = [(-0.34, 0.09, 0.02, 0.12), (-0.12, 0.14, 0.00, 0.16), (0.16, 0.11, 0.01, 0.14),
           (0.36, 0.05, 0.03, 0.09), (0.48, 0.015, 0.04, 0.07)]
    for a, b in zip(sec[:-1], sec[1:]):
        p.hexa([q(-a[1], a[0], a[2]), q(a[1], a[0], a[2]), q(a[1], a[0], a[3]), q(-a[1], a[0], a[3]),
                q(-b[1], b[0], b[2]), q(b[1], b[0], b[2]), q(b[1], b[0], b[3]), q(-b[1], b[0], b[3])], m_cuerpo)
    for s in (-1, 1):
        p.hexa([q(s * 0.12, -0.26, 0.055), q(s * 0.52, -0.40, 0.055), q(s * 0.52, -0.26, 0.055), q(s * 0.12, 0.10, 0.055),
                q(s * 0.12, -0.26, 0.085), q(s * 0.52, -0.40, 0.085), q(s * 0.52, -0.26, 0.085), q(s * 0.12, 0.10, 0.085)], m_ala)
        p.hexa([q(s * 0.52, -0.42, 0.04), q(s * 0.55, -0.42, 0.04), q(s * 0.55, -0.20, 0.04), q(s * 0.52, -0.20, 0.04),
                q(s * 0.52, -0.42, 0.10), q(s * 0.55, -0.42, 0.10), q(s * 0.55, -0.20, 0.10), q(s * 0.52, -0.20, 0.10)], m_detalle)
        p.caja(s * 0.53 * S, 0.14 * S, z0 + 0.06 * S, 0.018 * S, 0.30 * S, 0.018 * S, m_detalle)   # canon
        p.caja(s * 0.10 * S, -0.40 * S, z0 + 0.03 * S, 0.09 * S, 0.14 * S, 0.11 * S, m_detalle)    # tobera
        p.caja(s * 0.10 * S, -0.475 * S, z0 + 0.045 * S, 0.07 * S, 0.02 * S, 0.08 * S, m_luz)
    p.hexa([q(-0.006, -0.32, 0.14), q(0.006, -0.32, 0.14), q(0.006, -0.20, 0.14), q(-0.006, -0.20, 0.14),
            q(-0.006, -0.36, 0.30), q(0.006, -0.36, 0.30), q(0.006, -0.30, 0.30), q(-0.006, -0.30, 0.30)], m_ala)
    p.esfera(0, 0.02 * S, z0 + 0.16 * S, 0.07 * S, m_cabina, lados=10, anillos=6, achat=0.75)


# ============================ HOLOGRAMAS ============================

def holo_nave():
    p = Pieza([METAL, LUZ_CIAN, HOLO, CASCO, HOLO_AMBAR])
    p.cil(0, 0, 0.0, 0.46, 0.42, 0.07, 0)
    p.cil(0, 0, 0.07, 0.36, 0.34, 0.012, 1)
    p.cil(0, 0, 0.082, 0.20, 0.20, 0.02, 3)
    p.anillo(0, 0, 0.09, 0.28, 0.008, 1, seg=28, lados=4)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.caja(math.cos(a) * 0.39, math.sin(a) * 0.39, 0.0, 0.05, 0.03, 0.09, 3)
    for sx, sy in ((-0.2, -0.2), (0.2, -0.2), (-0.2, 0.2), (0.2, 0.2)):     # haces de proyeccion
        p.tubo((sx * 0.6, sy * 0.6, 0.09), (sx * 1.3, sy * 1.3, 0.75), 0.004, 0.004, 2, lados=4)
    caza_pieza(p, 0.62, 0.9, 2, 2, 4, 4)
    for k in range(5):                                                     # lineas de barrido
        p.anillo(0, 0, 0.40 + k * 0.10, 0.30, 0.003, 2, seg=28, lados=3)
    p.caja(0.34, 0.0, 0.70, 0.10, 0.012, 0.16, 4)                           # datos flotantes
    p.caja(0.34, 0.0, 0.90, 0.08, 0.012, 0.03, 2)
    return p.objeto("deco_holo_nave")


def holo_planeta():
    p = Pieza([METAL, LUZ_CIAN, HOLO, CASCO, HOLO_AMBAR, VERDE, ORO_VIEJO])
    p.cil(0, 0, 0.0, 0.34, 0.30, 0.06, 0)
    p.cil(0, 0, 0.06, 0.20, 0.14, 0.34, 3)
    p.cil(0, 0, 0.40, 0.26, 0.26, 0.025, 0)
    p.cil(0, 0, 0.425, 0.20, 0.20, 0.008, 1)
    for k in range(6):
        a = 2 * math.pi * k / 6
        p.caja(math.cos(a) * 0.28, math.sin(a) * 0.28, 0.06, 0.04, 0.04, 0.32, 3)
    p.esfera(0, 0, 1.00, 0.30, 2, lados=18, anillos=11)
    for (lat, lon, r) in ((0.5, 0.0, 0.10), (-0.3, 1.6, 0.13), (0.1, 3.1, 0.09), (-0.6, 4.4, 0.10), (0.7, 5.2, 0.08)):
        p.esfera(math.cos(lat) * math.cos(lon) * 0.29, math.cos(lat) * math.sin(lon) * 0.29,
                 1.00 + math.sin(lat) * 0.29, r, 5, lados=8, anillos=5, achat=0.4)
    p.anillo(0, 0, 1.00, 0.46, 0.010, 6, seg=40, plano="xy")
    p.anillo(0, 0, 1.00, 0.52, 0.006, 1, seg=40, plano="xz")
    p.anillo(0, 0, 1.00, 0.52, 0.006, 1, seg=40, plano="yz")
    p.esfera(0.46, 0, 1.00, 0.045, 4, lados=8, anillos=5)
    p.esfera(-0.30, 0.38, 1.00, 0.030, 4, lados=8, anillos=5)
    for k in range(10):
        p.caja(-0.14 + k * 0.03, 0.30, 0.055, 0.02, 0.006, 0.02 + 0.02 * (k % 4), 1)
    return p.objeto("deco_holo_planeta")


def holo_persona():
    p = Pieza([METAL, LUZ_CIAN, HOLO, CASCO, HOLO_AMBAR])
    p.cil(0, 0, 0.0, 0.42, 0.38, 0.06, 0)
    p.cil(0, 0, 0.06, 0.30, 0.30, 0.012, 1)
    p.cil(0, 0, 0.072, 0.16, 0.16, 0.02, 3)
    p.anillo(0, 0, 0.09, 0.34, 0.008, 1, seg=28, lados=4)
    z = 0.20
    for sx in (-0.08, 0.08):
        p.tubo((sx, 0, z), (sx, 0.01, z + 0.42), 0.038, 0.032, 2)
        p.caja(sx, 0.03, z - 0.01, 0.075, 0.16, 0.05, 2)
        p.tubo((sx, 0.01, z + 0.42), (sx, 0.0, z + 0.86), 0.034, 0.045, 2)
    p.caja(0, 0, z + 0.84, 0.30, 0.17, 0.10, 2)
    p.hexa([(-0.15, -0.085, z + 0.94), (0.15, -0.085, z + 0.94), (0.19, 0.09, z + 0.94), (-0.19, 0.09, z + 0.94),
            (-0.10, -0.06, z + 1.30), (0.10, -0.06, z + 1.30), (0.16, 0.07, z + 1.30), (-0.16, 0.07, z + 1.30)], 2)
    for s in (-1, 1):
        p.esfera(s * 0.20, 0, z + 1.26, 0.06, 2, lados=8, anillos=5)
        p.tubo((s * 0.21, 0, z + 1.22), (s * 0.27, 0.08, z + 0.98), 0.032, 0.026, 2)
        p.tubo((s * 0.27, 0.08, z + 0.98), (s * 0.24, 0.24, z + 0.94), 0.026, 0.022, 2)
        p.esfera(s * 0.24, 0.26, z + 0.93, 0.03, 2, lados=6, anillos=4)
    p.tubo((0, 0, z + 1.30), (0, 0, z + 1.38), 0.05, 0.045, 2)
    p.esfera(0, 0.01, z + 1.50, 0.11, 2, lados=12, anillos=7, achat=1.15)
    for k in range(9):
        p.anillo(0, 0, 0.16 + k * 0.22, 0.36, 0.003, 1, seg=32, lados=3)
    p.caja(0.42, 0.0, 0.80, 0.12, 0.012, 0.24, 4)
    p.caja(0.42, 0.0, 1.10, 0.10, 0.012, 0.03, 2)
    return p.objeto("deco_holo_persona")


def diorama_ciudad():
    p = Pieza([METAL, CASCO, NEGRO, LUZ, LUZ_CIAN, METAL_CL, VIDRIO, ORO_VIEJO])
    p.caja(0, 0, 0.0, 1.30, 1.30, 0.10, 0)
    p.caja(0, 0, 0.10, 1.22, 1.22, 0.55, 1)
    p.caja(0, 0.62, 0.20, 0.5, 0.012, 0.16, 7)
    p.caja(0, 0, 0.65, 1.24, 1.24, 0.04, 2)
    for k in range(6):                                               # calles
        p.caja(-0.5 + k * 0.2, 0, 0.69, 0.06, 1.2, 0.006, 2)
        p.caja(0, -0.5 + k * 0.2, 0.69, 1.2, 0.06, 0.006, 2)
    n = 0
    for i in range(5):
        for j in range(5):
            x, y = -0.40 + i * 0.20, -0.40 + j * 0.20
            if (i, j) == (2, 2):
                continue
            h = 0.10 + 0.05 * ((i * 7 + j * 11) % 9)
            if (i + j) % 4 == 0:
                h += 0.22
            w = 0.11 + 0.01 * ((i + j) % 3)
            p.caja(x, y, 0.69, w, w, h, 1 if (i + j) % 2 else 5)
            p.caja(x, y, 0.69 + h, w * 0.7, w * 0.7, 0.03, 5)
            p.caja(x, y + w / 2 + 0.002, 0.72, w * 0.7, 0.004, h - 0.06, 3 if n % 3 else 4)
            if h > 0.35:
                p.tubo((x, y, 0.69 + h + 0.03), (x, y, 0.69 + h + 0.16), 0.004, 0.003, 5, lados=4)
                p.esfera(x, y, 0.69 + h + 0.17, 0.008, 3, lados=6, anillos=4)
            n += 1
    p.cil(0, 0, 0.69, 0.10, 0.10, 0.02, 5)                            # plataforma central
    p.cil(0, 0, 0.71, 0.075, 0.075, 0.005, 4)
    p.anillo(0, 0, 0.98, 0.42, 0.006, 4, seg=32, plano="xy", lados=4)  # monocarril
    for k in range(4):
        a = math.pi / 2 * k + 0.4
        p.tubo((math.cos(a) * 0.42, math.sin(a) * 0.42, 0.98), (math.cos(a) * 0.42, math.sin(a) * 0.42, 0.72), 0.006, 0.006, 5, lados=4)
    p.caja(0, 0.62, 0.05, 0.3, 0.012, 0.04, 4)
    return p.objeto("deco_diorama_ciudad")


# ============================== DROIDES ==============================

def droide_utilitario():
    # Droide de mantenimiento sobre orugas: silueta propia (torso cuadrado,
    # cabeza cilindrica con visor, dos brazos de herramienta), a proposito
    # nada parecido a ningun personaje conocido.
    p = Pieza([AMARILLO, METAL, NEGRO, LUZ_CIAN, METAL_CL, ROJO, CASCO, NARANJA])
    for s in (-1, 1):
        p.caja(s * 0.30, 0.0, 0.0, 0.14, 0.62, 0.20, 2)                              # orugas
        for k in range(5):
            p.cil(s * 0.30, -0.24 + k * 0.12, 0.08, 0.075, 0.075, 0.15, 1, lados=10)
        p.caja(s * 0.30, 0.0, 0.20, 0.16, 0.66, 0.03, 1)
        for k in range(9):
            p.caja(s * 0.375, -0.28 + k * 0.07, 0.03, 0.02, 0.03, 0.14, 4)            # tacos
    p.caja(0, 0, 0.14, 0.50, 0.50, 0.12, 1)                                          # chasis
    p.caja(0, 0, 0.26, 0.46, 0.44, 0.50, 0)                                          # torso
    for k in range(4):
        p.caja(0, 0.222, 0.30 + k * 0.10, 0.36, 0.008, 0.02, 2)                      # rejillas
    p.caja(0.12, 0.224, 0.62, 0.10, 0.006, 0.07, 3)                                   # pantalla de estado
    p.caja(-0.12, 0.224, 0.64, 0.08, 0.006, 0.03, 5)
    for k in range(6):                                                                # franja de peligro
        p.caja_rot(-0.20 + k * 0.08, 0.223, 0.29, 0.05, 0.006, 0.05, 0.0, 2 if k % 2 else 0)
    p.cil(0, 0, 0.76, 0.16, 0.13, 0.06, 1, lados=14)
    p.cil(0, 0, 0.82, 0.19, 0.19, 0.22, 6, lados=16)                                  # cabeza
    p.cil(0, 0, 1.04, 0.19, 0.15, 0.04, 1, lados=16)
    p.caja(0, 0.185, 0.90, 0.26, 0.02, 0.07, 2)                                       # visor
    p.caja(0, 0.196, 0.915, 0.22, 0.006, 0.04, 3)
    p.tubo((0.10, 0.0, 1.06), (0.10, 0.0, 1.24), 0.008, 0.005, 4, lados=4)
    p.caja(0.10, 0.0, 1.24, 0.05, 0.05, 0.02, 5)
    for s in (-1, 1):                                                                 # brazos
        p.esfera(s * 0.28, 0.0, 0.62, 0.07, 1, lados=10, anillos=6)
        p.tubo((s * 0.28, 0.0, 0.62), (s * 0.36, 0.14, 0.44), 0.045, 0.04, 4)
        p.esfera(s * 0.36, 0.14, 0.44, 0.045, 1, lados=8, anillos=5)
        p.tubo((s * 0.36, 0.14, 0.44), (s * 0.36, 0.34, 0.40), 0.035, 0.03, 4)
    p.caja(-0.36, 0.40, 0.36, 0.05, 0.10, 0.03, 4)                                    # pinza
    p.caja(-0.36, 0.40, 0.42, 0.05, 0.10, 0.03, 4)
    p.caja(-0.36, 0.34, 0.36, 0.06, 0.04, 0.09, 1)
    p.tubo((0.36, 0.34, 0.40), (0.36, 0.48, 0.40), 0.018, 0.010, 1, lados=6)          # soplete
    p.esfera(0.36, 0.49, 0.40, 0.014, 7, lados=6, anillos=4)
    p.caja(0, -0.26, 0.30, 0.34, 0.06, 0.40, 1)                                       # mochila de bateria
    p.caja(0, -0.295, 0.42, 0.20, 0.01, 0.06, 3)
    return p.objeto("deco_droide_utilitario")


def droide_mayordomo():
    p = Pieza([material("deco_droide_plata",(0.70,0.74,0.80),0.3,0.9), METAL, LUZ_CIAN, NEGRO, METAL_CL])
    for s in (-1, 1):
        p.caja(s * 0.10, 0.04, 0.0, 0.11, 0.24, 0.06, 1)
        p.tubo((s * 0.10, 0.0, 0.06), (s * 0.10, 0.0, 0.46), 0.045, 0.040, 0)
        p.esfera(s * 0.10, 0.0, 0.48, 0.05, 1, lados=8, anillos=5)
        p.tubo((s * 0.10, 0.0, 0.50), (s * 0.10, 0.0, 0.92), 0.045, 0.052, 0)
        for k in range(3):
            p.cil(s * 0.10, 0, 0.14 + k * 0.10, 0.048, 0.048, 0.012, 1, lados=10)
    p.esfera(0, 0, 0.96, 0.15, 0, lados=10, anillos=6, achat=0.7)                  # pelvis
    p.caja(0, 0, 0.98, 0.26, 0.16, 0.10, 1)
    p.hexa([(-0.13, -0.08, 1.06), (0.13, -0.08, 1.06), (0.13, 0.08, 1.06), (-0.13, 0.08, 1.06),
            (-0.20, -0.10, 1.46), (0.20, -0.10, 1.46), (0.20, 0.10, 1.46), (-0.20, 0.10, 1.46)], 0)
    p.caja(0, 0.085, 1.16, 0.18, 0.012, 0.22, 4)
    for k in range(3):
        p.caja(0, 0.092, 1.20 + k * 0.06, 0.12, 0.006, 0.02, 1)
    for s in (-1, 1):
        p.esfera(s * 0.24, 0, 1.42, 0.075, 1, lados=10, anillos=6)
        p.tubo((s * 0.25, 0, 1.40), (s * 0.29, 0.02, 1.10), 0.042, 0.036, 0)
        p.esfera(s * 0.29, 0.02, 1.08, 0.04, 1, lados=8, anillos=5)
        p.tubo((s * 0.29, 0.02, 1.06), (s * 0.30, 0.10, 0.80), 0.036, 0.030, 0)
        p.caja(s * 0.30, 0.12, 0.72, 0.07, 0.11, 0.10, 1)
        for f in range(3):
            p.tubo((s * (0.28 + f * 0.02), 0.16, 0.74), (s * (0.28 + f * 0.02), 0.22, 0.70), 0.008, 0.006, 4, lados=4)
    p.tubo((0, 0, 1.46), (0, 0, 1.56), 0.06, 0.05, 1)
    p.hexa([(-0.10, -0.09, 1.56), (0.10, -0.09, 1.56), (0.09, 0.08, 1.56), (-0.09, 0.08, 1.56),
            (-0.12, -0.11, 1.80), (0.12, -0.11, 1.80), (0.11, 0.10, 1.80), (-0.11, 0.10, 1.80)], 0)
    p.caja(0, 0.10, 1.66, 0.19, 0.02, 0.07, 3)
    p.caja(0, 0.112, 1.675, 0.17, 0.006, 0.04, 2)
    for s in (-1, 1):
        p.caja(s * 0.115, 0.0, 1.62, 0.014, 0.10, 0.12, 1)
    p.caja(0, 0.104, 1.58, 0.10, 0.012, 0.02, 3)
    p.tubo((0.05, -0.05, 1.80), (0.05, -0.05, 1.92), 0.006, 0.004, 1, lados=4)
    return p.objeto("deco_droide_mayordomo")


def droide_centinela():
    p = Pieza([METAL_CL, METAL, NEGRO, OJO_ROJO, ROJO, CASCO, LUZ_CIAN])
    p.anillo(0, 0, 0.06, 0.30, 0.03, 1, seg=20, lados=6)
    for k in range(3):
        a = 2 * math.pi * k / 3 + 0.5
        p.tubo((math.cos(a) * 0.10, math.sin(a) * 0.10, 0.36), (math.cos(a) * 0.30, math.sin(a) * 0.30, 0.04), 0.030, 0.024, 1)
        p.cil(math.cos(a) * 0.30, math.sin(a) * 0.30, 0.0, 0.05, 0.05, 0.04, 2)
    p.esfera(0, 0, 0.62, 0.30, 0, lados=20, anillos=12)
    p.anillo(0, 0, 0.62, 0.305, 0.014, 1, seg=32, plano="xy")
    p.anillo(0, 0, 0.62, 0.305, 0.010, 1, seg=32, plano="xz")
    p.anillo(0, 0, 0.62, 0.305, 0.010, 1, seg=32, plano="yz")
    p.tubo((0, 0.24, 0.62), (0, 0.36, 0.62), 0.09, 0.075, 2)                        # ojo
    p.tubo((0, 0.35, 0.62), (0, 0.375, 0.62), 0.062, 0.062, 3)
    p.tubo((0, 0.36, 0.62), (0, 0.365, 0.62), 0.03, 0.03, 4)
    for s in (-1, 1):
        p.tubo((s * 0.22, 0.10, 0.72), (s * 0.34, 0.20, 0.70), 0.028, 0.02, 1)        # brazos armados
        p.tubo((s * 0.34, 0.20, 0.70), (s * 0.35, 0.36, 0.70), 0.018, 0.014, 2)
        p.tubo((s * 0.30, 0.0, 0.92), (s * 0.34, -0.10, 1.12), 0.006, 0.004, 4, lados=4)
    p.tubo((0, -0.10, 0.90), (0, -0.18, 1.10), 0.008, 0.005, 4, lados=4)
    p.cil(0, 0, 0.90, 0.10, 0.06, 0.05, 5)
    p.caja(0, -0.28, 0.55, 0.14, 0.04, 0.14, 2)
    p.caja(0, -0.30, 0.60, 0.08, 0.01, 0.03, 6)
    for k in range(4):
        a = 2 * math.pi * k / 4 + 0.78
        p.caja_rot(math.cos(a) * 0.29, math.sin(a) * 0.29, 0.50, 0.10, 0.02, 0.09, a - math.pi / 2, 5)
    return p.objeto("deco_droide_centinela")


def tanque_regenerador():
    p = Pieza([METAL, CASCO, VIDRIO, AGUA, NEGRO, PANTALLA, LUZ_CIAN, AMARILLO, HOLO])
    p.cil(0, 0, 0.0, 0.62, 0.58, 0.16, 0)
    for k in range(12):
        a = 2 * math.pi * k / 12
        p.caja_rot(math.cos(a) * 0.60, math.sin(a) * 0.60, 0.02, 0.10, 0.02, 0.10, a + math.pi / 2, 7 if k % 2 else 4)
    p.cil(0, 0, 0.16, 0.54, 0.52, 0.10, 1)
    p.anillo(0, 0, 0.26, 0.52, 0.02, 0, seg=24, lados=6)
    p.cil(0, 0, 0.26, 0.50, 0.50, 0.012, 3)
    for k in range(10):                                                            # montantes de cristal
        a = 2 * math.pi * k / 10
        p.caja_rot(math.cos(a) * 0.45, math.sin(a) * 0.45, 0.27, 0.16, 0.025, 1.68, a + math.pi / 2, 2)
        p.tubo((math.cos(a) * 0.485, math.sin(a) * 0.485, 0.27), (math.cos(a) * 0.485, math.sin(a) * 0.485, 1.95), 0.015, 0.015, 0, lados=6)
    p.cil(0, 0, 1.95, 0.54, 0.54, 0.09, 1)
    p.cil(0, 0, 2.04, 0.44, 0.34, 0.10, 0)
    p.cil(0, 0, 0.29, 0.45, 0.45, 1.64, 3, lados=20)                              # fluido (asoma entre montantes)
    p.caja(0, 0, 0.30, 0.20, 0.10, 0.04, 4)                                        # figura suspendida
    p.esfera(0, 0, 1.55, 0.11, 4, lados=10, anillos=6, achat=1.15)
    p.hexa([(-0.12, -0.05, 1.05), (0.12, -0.05, 1.05), (0.12, 0.05, 1.05), (-0.12, 0.05, 1.05),
            (-0.15, -0.06, 1.42), (0.15, -0.06, 1.42), (0.15, 0.06, 1.42), (-0.15, 0.06, 1.42)], 4)
    for s in (-1, 1):
        p.tubo((s * 0.15, 0, 1.40), (s * 0.24, 0.02, 1.10), 0.04, 0.03, 4)
        p.tubo((s * 0.08, 0, 1.05), (s * 0.10, 0.02, 0.55), 0.05, 0.04, 4)
    p.tubo((0, 0, 1.66), (0, 0, 2.0), 0.02, 0.02, 6, lados=5)                       # cables
    for k in range(14):
        a = k * 1.9
        p.esfera(math.cos(a) * 0.30, math.sin(a) * 0.30, 0.50 + (k * 0.11) % 1.3, 0.018, 6, lados=6, anillos=4)
    p.tubo((0.45, 0, 2.02), (0.74, 0.0, 1.55), 0.035, 0.035, 0)
    p.tubo((0.74, 0, 1.55), (0.74, 0.0, 0.22), 0.035, 0.035, 0)
    p.caja(0.0, 0.62, 0.05, 0.50, 0.03, 0.16, 5)
    p.caja(0.0, 0.632, 0.09, 0.44, 0.006, 0.08, 5)
    for k in range(3):
        p.cil(-0.15 + k * 0.15, 0.632, 0.03, 0.02, 0.02, 0.01, 6 if k % 2 == 0 else 7, lados=8)
    return p.objeto("deco_tanque_regenerador")


def terminal_datos():
    p = Pieza([METAL, CASCO, PANTALLA, LUZ_CIAN, NEGRO, HOLO, ROJO, METAL_CL])
    p.caja(0, 0, 0.0, 0.56, 0.42, 0.10, 0)
    p.hexa([(-0.24, -0.16, 0.10), (0.24, -0.16, 0.10), (0.24, 0.16, 0.10), (-0.24, 0.16, 0.10),
            (-0.20, -0.14, 1.05), (0.20, -0.14, 1.05), (0.20, 0.10, 1.05), (-0.20, 0.10, 1.05)], 1)
    p.caja(0, 0.155, 0.16, 0.36, 0.01, 0.22, 4)                                     # rejilla
    for k in range(7):
        p.caja(0, 0.162, 0.18 + k * 0.03, 0.30, 0.006, 0.012, 7)
    p.hexa([(-0.22, 0.06, 1.05), (0.22, 0.06, 1.05), (0.22, 0.16, 1.05), (-0.22, 0.16, 1.05),
            (-0.22, -0.06, 1.42), (0.22, -0.06, 1.42), (0.22, 0.03, 1.42), (-0.22, 0.03, 1.42)], 0)
    p.hexa([(-0.19, 0.07, 1.08), (0.19, 0.07, 1.08), (0.19, 0.15, 1.08), (-0.19, 0.15, 1.08),
            (-0.19, -0.05, 1.39), (0.19, -0.05, 1.39), (0.19, 0.02, 1.39), (-0.19, 0.02, 1.39)], 2)
    for k in range(5):
        p.caja(-0.12, 0.10 - k * 0.0135, 1.20 + k * 0.05, 0.14 - (k % 2) * 0.04, 0.004, 0.012, 3)
    for r in range(3):
        for c in range(4):
            p.caja(-0.09 + c * 0.06, 0.13, 0.92 + r * 0.035 + 0.04, 0.04, 0.03, 0.012, 3 if (r + c) % 3 else 6)
    p.caja(0.15, 0.12, 0.98, 0.07, 0.03, 0.012, 4)                                  # ranura de tarjeta
    p.tubo((0.16, -0.05, 1.40), (0.16, -0.05, 1.62), 0.008, 0.005, 0, lados=4)       # antena
    p.esfera(0.16, -0.05, 1.63, 0.014, 6, lados=6, anillos=4)
    p.cil(-0.12, -0.02, 1.42, 0.045, 0.045, 0.02, 3)                                # emisor
    for k in range(4):
        p.caja(-0.12, -0.02, 1.48 + k * 0.05, 0.10 - k * 0.015, 0.006, 0.012, 5)
    p.caja(0.23, 0, 0.30, 0.02, 0.20, 0.42, 4)
    return p.objeto("deco_terminal_datos")


def mesa_mapa():
    p = Pieza([METAL, CASCO, NEGRO, LUZ_CIAN, HOLO, HOLO_AMBAR, HOLO_ROJO, PANTALLA])
    for sx in (-0.85, 0.85):
        p.caja(sx, 0, 0.0, 0.20, 0.90, 0.10, 0)
        p.tubo((sx, -0.30, 0.10), (sx, -0.30, 0.78), 0.06, 0.05, 0)
        p.tubo((sx, 0.30, 0.10), (sx, 0.30, 0.78), 0.06, 0.05, 0)
    p.caja(0, 0, 0.32, 1.70, 0.12, 0.08, 0)
    p.caja(0, 0, 0.78, 2.30, 1.50, 0.10, 1)
    p.caja(0, 0, 0.88, 2.10, 1.30, 0.03, 0)
    p.caja(0, 0, 0.91, 1.94, 1.14, 0.012, 2)
    for k in range(9):
        p.caja(-0.90 + k * 0.225, 0, 0.922, 0.008, 1.10, 0.004, 3)
    for k in range(5):
        p.caja(0, -0.44 + k * 0.22, 0.922, 1.90, 0.008, 0.004, 3)
    for (x, y, s) in ((-0.5, 0.1, 0.30), (0.1, -0.15, 0.40), (0.55, 0.2, 0.26), (-0.1, 0.30, 0.20)):
        s *= 0.6
        p.hexa([(x - s, y - s, 0.93), (x + s, y - s, 0.93), (x + s, y + s, 0.93), (x - s, y + s, 0.93),
                (x - s * 0.3, y - s * 0.3, 0.93 + s * 1.0), (x + s * 0.3, y - s * 0.3, 0.93 + s * 1.0),
                (x + s * 0.3, y + s * 0.3, 0.93 + s * 1.0), (x - s * 0.3, y + s * 0.3, 0.93 + s * 1.0)], 4)
    for (x, y, mi) in ((-0.75, -0.30, 5), (0.80, -0.20, 6), (0.30, 0.38, 5)):
        p.cil(x, y, 0.93, 0.03, 0.005, 0.10, mi, lados=6)
        p.anillo(x, y, 0.94, 0.08, 0.004, mi, seg=16, lados=4)
    p.tubo((-0.75, -0.30, 1.03), (-0.5, 0.1, 1.03), 0.003, 0.003, 5, lados=4)
    p.tubo((-0.5, 0.1, 1.03), (0.1, -0.15, 1.03), 0.003, 0.003, 5, lados=4)
    for k in range(8):
        p.caja(-0.8 + k * 0.10, 0.62, 0.885, 0.05, 0.03, 0.02, 3 if k % 2 else 7)
    p.caja(1.02, 0.0, 0.885, 0.04, 0.40, 0.02, 7)
    return p.objeto("deco_mesa_mapa")


# ============================== TROFEOS ==============================

def craneo_bestia():
    p = Pieza([HUESO, HUESO_OSC, NEGRO, MADERA_OSC, METAL])
    p.cil(0, 0, 0.0, 0.34, 0.30, 0.06, 3)
    p.caja(0, -0.10, 0.06, 0.16, 0.16, 0.56, 3)
    p.caja(0, 0.06, 0.60, 0.30, 0.50, 0.06, 3)
    sec = [(-0.42, 0.20, 0.72, 1.12), (-0.18, 0.26, 0.70, 1.16), (0.10, 0.16, 0.70, 1.02),
           (0.40, 0.10, 0.70, 0.90), (0.62, 0.075, 0.70, 0.83)]
    secciones(p, sec, 0)
    secciones(p, [(-0.30, 0.16, 0.58, 0.72), (0.05, 0.12, 0.58, 0.72), (0.34, 0.07, 0.60, 0.72)], 1)   # mandibula
    for s in (-1, 1):
        p.caja(s * 0.17, 0.02, 0.86, 0.13, 0.22, 0.20, 2)                                               # orbitas
        p.esfera(s * 0.11, 0.06, 0.95, 0.045, 1, lados=8, anillos=5)
        cadena(p, [(s * 0.20, -0.30, 1.08), (s * 0.44, -0.34, 1.20), (s * 0.66, -0.20, 1.44),
                   (s * 0.68, 0.05, 1.62), (s * 0.56, 0.28, 1.70)], 0.070, 0.010, 0, lados=8)         # cuernos
        cadena(p, [(s * 0.12, -0.30, 1.10), (s * 0.20, -0.36, 1.30), (s * 0.24, -0.30, 1.48)], 0.045, 0.010, 1, lados=6)
        p.caja(s * 0.06, 0.62, 0.78, 0.03, 0.03, 0.03, 2)                                              # narinas
        for k in range(8):                                                                             # dientes
            y = -0.12 + k * 0.09
            w = 0.16 - 0.011 * k
            p.lamina((s * w * 0.9, y, 0.72), (0, 0, -1), 0.028, 0.06 + 0.012 * (k % 3), 0.02, 0, punta=0.1)
            p.lamina((s * w * 0.8, y + 0.04, 0.70), (0, 0, 1), 0.024, 0.05, 0.02, 0, punta=0.1)
    p.caja(0, 0.0, 1.10, 0.05, 0.60, 0.04, 1)                                                          # cresta
    for k in range(5):
        p.caja(0, -0.34 + k * 0.05, 1.10 + 0.04 + (4 - k) * 0.01, 0.07, 0.03, 0.03, 1)
    p.caja(0, 0.08, 0.06, 0.20, 0.03, 0.05, 4)
    return p.objeto("deco_craneo_bestia")


def cabeza_montada():
    p = Pieza([MADERA_OSC, PIEL, PIEL2, OJO_AMBAR, HUESO, NEGRO, ORO_VIEJO])
    p.tubo((0, 0.0, 1.55), (0, 0.06, 1.55), 0.42, 0.42, 0, lados=24)
    p.tubo((0, 0.06, 1.55), (0, 0.09, 1.55), 0.38, 0.36, 6, lados=24)
    p.tubo((0, 0.09, 1.55), (0, 0.12, 1.55), 0.36, 0.36, 0, lados=24)
    p.tubo((0, 0.12, 1.50), (0, 0.42, 1.52), 0.24, 0.17, 1, lados=12)                         # cuello
    p.esfera(0, 0.50, 1.58, 0.20, 1, lados=12, anillos=7, achat=0.95)
    secciones_h = [(0.50, 0.10, 1.42, 1.66), (0.66, 0.10, 1.40, 1.58), (0.84, 0.075, 1.40, 1.52)]
    secciones(p, secciones_h, 2)
    p.esfera(0, 0.86, 1.47, 0.06, 5, lados=8, anillos=5, achat=0.7)                           # hocico
    for s in (-1, 1):
        p.esfera(s * 0.13, 0.66, 1.66, 0.045, 3, lados=8, anillos=5)
        p.esfera(s * 0.13, 0.69, 1.66, 0.020, 5, lados=6, anillos=4)
        p.lamina((s * 0.16, 0.48, 1.72), (s * 0.7, -0.1, 0.55), 0.10, 0.28, 0.03, 1, punta=0.35)
        cadena(p, [(s * 0.12, 0.50, 1.76), (s * 0.28, 0.46, 1.90), (s * 0.34, 0.48, 2.10), (s * 0.26, 0.56, 2.26)], 0.040, 0.008, 4, lados=6)
    p.tubo((-0.26, 0.10, 1.18), (0.26, 0.10, 1.18), 0.03, 0.03, 6, lados=6)
    p.caja(0, 0.125, 1.05, 0.22, 0.012, 0.07, 6)
    return p.objeto("deco_cabeza_montada")


def colmillos():
    p = Pieza([MADERA_OSC, HUESO, ORO_VIEJO, NEGRO])
    p.caja(0, 0.03, 1.50, 1.10, 0.06, 0.42, 0)
    p.caja(0, 0.065, 1.50, 1.04, 0.012, 0.36, 3)
    p.caja(0, 0.075, 1.40, 0.44, 0.010, 0.09, 2)
    for s in (-1, 1):
        cadena(p, [(s * 0.28, 0.10, 1.62), (s * 0.44, 0.18, 1.56), (s * 0.58, 0.32, 1.60),
                   (s * 0.62, 0.50, 1.72), (s * 0.52, 0.64, 1.90), (s * 0.34, 0.66, 2.02)], 0.062, 0.008, 1, lados=8)
        p.tubo((s * 0.24, 0.05, 1.64), (s * 0.34, 0.12, 1.64), 0.075, 0.07, 2, lados=8)
        p.tubo((s * 0.46, 0.20, 1.56), (s * 0.50, 0.24, 1.56), 0.058, 0.058, 2, lados=8)
        for k in range(4):
            p.tubo((s * (0.30 + k * 0.10), 0.10 + k * 0.03, 1.60), (s * (0.30 + k * 0.10), 0.13 + k * 0.03, 1.60), 0.014, 0.010, 2, lados=6)
    for sx in (-0.48, 0.48):
        for sz in (1.34, 1.66):
            p.cil(sx, 0.07, sz - 0.01, 0.014, 0.014, 0.01, 2, lados=8)
    return p.objeto("deco_colmillos")


def esqueleto_reptil():
    p = Pieza([HUESO, HUESO_OSC, MADERA_OSC, METAL, NEGRO, ORO_VIEJO])
    p.caja(0, 0, 0.0, 3.80, 1.30, 0.10, 2)
    p.caja(0, 0, 0.10, 3.60, 1.10, 0.04, 3)
    p.caja(1.30, 0.62, 0.14, 0.50, 0.02, 0.10, 5)
    n = 24
    for k in range(n):                                                         # columna vertebral
        x = -1.7 + k * 0.145
        z = 1.05 + 0.14 * math.sin(k / n * math.pi) - 0.16 * (k / n) ** 2
        sz = 0.13 - 0.0035 * k
        p.caja(x, 0, z, 0.115, 0.10, sz, 0)
        p.lamina((x, 0, z + sz), (0, 0, 1), 0.05, 0.10 - 0.002 * k, 0.02, 1, punta=0.4)     # apofisis
    for k in range(9):                                                         # costillas
        x = -0.8 + k * 0.15
        h = 0.62 - 0.04 * abs(k - 3)
        for s in (-1, 1):
            pts = [(x, s * 0.05, 1.08), (x, s * 0.26, 1.02), (x, s * 0.36, 0.82), (x, s * 0.30, 0.62), (x + 0.03, s * 0.16, 0.50 + (0.62 - h) * 0.5)]
            cadena(p, pts, 0.028, 0.012, 0, lados=6)
    for sx in (0.45, -0.55):                                                   # patas
        for s in (-1, 1):
            cadena(p, [(sx, s * 0.10, 1.00), (sx + 0.06, s * 0.22, 0.72), (sx - 0.02, s * 0.24, 0.44), (sx + 0.10, s * 0.26, 0.15)], 0.05, 0.02, 0, lados=6)
            for f in range(3):
                p.lamina((sx + 0.10, s * (0.26 + (f - 1) * 0.05), 0.15), (0.6, s * 0.3 * (f - 1), -0.25), 0.03, 0.14, 0.02, 1, punta=0.2)
    sec = [(1.72, 0.09, 1.10, 1.28), (2.00, 0.13, 1.06, 1.30)]
    for a, b in zip(sec[:-1], sec[1:]):
        p.hexa([(a[0], -a[1], a[2]), (a[0], a[1], a[2]), (a[0], a[1], a[3]), (a[0], -a[1], a[3]),
                (b[0], -b[1], b[2]), (b[0], b[1], b[2]), (b[0], b[1], b[3]), (b[0], -b[1], b[3])], 0)
    p.hexa([(1.98, -0.11, 1.10), (2.00, 0.11, 1.10), (2.00, 0.11, 1.30), (1.98, -0.11, 1.30),
            (2.62, -0.05, 1.12), (2.62, 0.05, 1.12), (2.62, 0.05, 1.26), (2.62, -0.05, 1.26)], 0)     # craneo
    p.hexa([(1.98, -0.10, 1.00), (1.98, 0.10, 1.00), (2.62, 0.05, 1.04), (2.62, -0.05, 1.04),
            (1.98, -0.10, 1.10), (1.98, 0.10, 1.10), (2.62, 0.05, 1.12), (2.62, -0.05, 1.12)], 1)     # mandibula
    for s in (-1, 1):
        p.esfera(2.18, s * 0.11, 1.22, 0.04, 4, lados=8, anillos=5)
        for k in range(9):
            p.lamina((2.12 + k * 0.055, s * 0.05, 1.12), (0, 0, -1), 0.02, 0.05, 0.015, 0, punta=0.1)
    return p.objeto("deco_esqueleto_reptil")


def placa_trofeo():
    p = Pieza([MADERA_OSC, HUESO, ORO_VIEJO, NEGRO, HUESO_OSC, PIEL])
    p.caja(0, 0.02, 1.40, 0.70, 0.04, 0.52, 0)
    p.caja(0, 0.045, 1.40, 0.64, 0.012, 0.46, 5)
    p.caja(0, 0.058, 1.18, 0.30, 0.010, 0.07, 2)
    for k in range(3):
        cadena(p, [(-0.14 + k * 0.14, 0.09, 1.72 - k % 2 * 0.02), (-0.13 + k * 0.14, 0.15, 1.54),
                   (-0.10 + k * 0.14, 0.26, 1.42), (-0.08 + k * 0.14, 0.36, 1.32)], 0.038, 0.006, 1, lados=6)
        p.esfera(-0.14 + k * 0.14, 0.085, 1.70, 0.05, 4, lados=8, anillos=5, achat=0.6)
    p.tubo((-0.30, 0.06, 1.42), (0.30, 0.06, 1.42), 0.014, 0.014, 2, lados=6)
    for sx in (-0.30, 0.30):
        for sz in (1.20, 1.60):
            p.cil(sx, 0.045, sz, 0.014, 0.014, 0.014, 2, lados=8)
    return p.objeto("deco_placa_trofeo")


# =========================== MESAS DE JUEGO ===========================

def mesa_juego_holo():
    p = Pieza([METAL, CASCO, NEGRO, LUZ_CIAN, HOLO, HOLO_AMBAR, HOLO_ROJO, CUERO])
    p.cil(0, 0, 0.0, 0.42, 0.36, 0.06, 0)
    p.cil(0, 0, 0.06, 0.20, 0.16, 0.66, 1)
    for k in range(4):
        a = math.pi / 2 * k + 0.78
        p.tubo((math.cos(a) * 0.10, math.sin(a) * 0.10, 0.62), (math.cos(a) * 0.46, math.sin(a) * 0.46, 0.74), 0.04, 0.03, 0)
    p.cil(0, 0, 0.72, 0.84, 0.84, 0.08, 1, lados=32)
    p.cil(0, 0, 0.78, 0.78, 0.78, 0.03, 7, lados=32)
    p.cil(0, 0, 0.81, 0.62, 0.62, 0.006, 2, lados=32)
    p.anillo(0, 0, 0.816, 0.60, 0.010, 3, seg=36, lados=4)
    p.anillo(0, 0, 0.816, 0.42, 0.007, 3, seg=32, lados=4)
    p.anillo(0, 0, 0.816, 0.24, 0.007, 3, seg=28, lados=4)
    for k in range(12):
        a = 2 * math.pi * k / 12
        p.tubo((math.cos(a) * 0.24, math.sin(a) * 0.24, 0.816), (math.cos(a) * 0.60, math.sin(a) * 0.60, 0.816), 0.004, 0.004, 3, lados=4)
    for k in range(6):                                                   # fichas holograficas
        a = 2 * math.pi * k / 6 + 0.3
        r = 0.34 if k % 2 else 0.50
        mi = 4 if k % 3 == 0 else (5 if k % 3 == 1 else 6)
        x, y = math.cos(a) * r, math.sin(a) * r
        p.cil(x, y, 0.82, 0.05, 0.045, 0.012, 3, lados=10)
        p.tubo((x, y, 0.83), (x, y, 0.95), 0.012, 0.012, mi, lados=5)
        p.esfera(x, y, 0.99, 0.04, mi, lados=8, anillos=5)
        p.hexa([(x - 0.05, y - 0.02, 0.85), (x + 0.05, y - 0.02, 0.85), (x + 0.05, y + 0.02, 0.85), (x - 0.05, y + 0.02, 0.85),
                (x - 0.03, y - 0.02, 0.95), (x + 0.03, y - 0.02, 0.95), (x + 0.03, y + 0.02, 0.95), (x - 0.03, y + 0.02, 0.95)], mi)
    p.esfera(0, 0, 0.92, 0.07, 4, lados=10, anillos=6)
    for k in range(8):
        a = 2 * math.pi * k / 8
        p.caja(math.cos(a) * 0.80, math.sin(a) * 0.80, 0.72, 0.05, 0.03, 0.03, 3)
    return p.objeto("deco_mesa_juego_holo")


def mesa_cartas():
    p = Pieza([MADERA_OSC, FIELTRO, ORO_VIEJO, BLANCO, ROJO, AZUL_DROIDE, NEGRO, CUERO, METAL])
    p.cil(0, 0, 0.0, 0.36, 0.30, 0.05, 8)
    p.cil(0, 0, 0.05, 0.14, 0.10, 0.66, 0)
    for k in range(3):
        a = 2 * math.pi * k / 3
        p.tubo((math.cos(a) * 0.10, math.sin(a) * 0.10, 0.60), (math.cos(a) * 0.44, math.sin(a) * 0.44, 0.74), 0.035, 0.03, 0)
    p.cil(0, 0, 0.71, 0.76, 0.76, 0.09, 0, lados=28)
    p.cil(0, 0, 0.80, 0.70, 0.70, 0.012, 1, lados=28)
    p.anillo(0, 0, 0.813, 0.71, 0.014, 2, seg=32, lados=5)
    p.anillo(0, 0, 0.806, 0.50, 0.005, 2, seg=28, lados=4)
    for k in range(5):                                                   # abanico de cartas
        a = -0.5 + k * 0.25
        p.caja_rot(-0.10 + math.sin(a) * 0.10, -0.30 + math.cos(a) * 0.02, 0.815 + k * 0.003, 0.11, 0.16, 0.003, a, 3)
        p.caja_rot(-0.10 + math.sin(a) * 0.10, -0.30 + math.cos(a) * 0.02, 0.8185 + k * 0.003, 0.05, 0.07, 0.002, a, 4 if k % 2 else 5)
    for (x, y, mi) in ((0.30, 0.10, 4), (0.36, 0.16, 5), (-0.30, 0.28, 6), (0.10, 0.34, 2)):     # fichas
        for h in range(6):
            p.cil(x, y, 0.812 + h * 0.008, 0.028, 0.028, 0.008, mi if h % 2 else 3, lados=10)
    p.caja_rot(0.0, 0.06, 0.813, 0.09, 0.13, 0.003, 0.4, 3)
    for k in range(4):                                                   # cuatro sillas
        a = math.pi / 2 * k + math.pi / 4
        cx, cy = math.cos(a) * 1.18, math.sin(a) * 1.18
        p.cil(cx, cy, 0.42, 0.20, 0.20, 0.06, 7, lados=14)
        p.cil(cx, cy, 0.48, 0.17, 0.17, 0.03, 7, lados=14)
        for j in range(3):
            b = 2 * math.pi * j / 3 + a
            p.tubo((cx + math.cos(b) * 0.06, cy + math.sin(b) * 0.06, 0.42), (cx + math.cos(b) * 0.20, cy + math.sin(b) * 0.20, 0.0), 0.022, 0.018, 8)
        p.caja_rot(cx + math.cos(a) * 0.19, cy + math.sin(a) * 0.19, 0.50, 0.34, 0.05, 0.28, a + math.pi / 2, 7)
        p.tubo((cx + math.cos(a) * 0.19, cy + math.sin(a) * 0.19, 0.42), (cx + math.cos(a) * 0.19, cy + math.sin(a) * 0.19, 0.55), 0.02, 0.02, 8)
    return p.objeto("deco_mesa_cartas")


CATALOGO.extend([
    ("holo_nave", holo_nave, "Holograma de nave", "hologramas", "suelo", "interior"),
    ("holo_planeta", holo_planeta, "Holograma de planeta", "hologramas", "suelo", "interior"),
    ("holo_persona", holo_persona, "Holograma de persona", "hologramas", "suelo", "interior"),
    ("diorama_ciudad", diorama_ciudad, "Diorama de ciudad", "miniaturas", "suelo", "interior"),
    ("droide_utilitario", droide_utilitario, "Droide utilitario", "droides", "suelo", "ambos"),
    ("droide_mayordomo", droide_mayordomo, "Droide mayordomo", "droides", "suelo", "ambos"),
    ("droide_centinela", droide_centinela, "Droide centinela", "droides", "suelo", "ambos"),
    ("tanque_regenerador", tanque_regenerador, "Tanque regenerador", "tecnologia", "suelo", "interior"),
    ("terminal_datos", terminal_datos, "Terminal de datos", "tecnologia", "suelo", "interior"),
    ("mesa_mapa", mesa_mapa, "Mesa de mapa estelar", "tecnologia", "suelo", "interior"),
    ("craneo_bestia", craneo_bestia, "Cráneo de bestia", "trofeos", "suelo", "ambos"),
    ("cabeza_montada", cabeza_montada, "Cabeza de bestia montada", "trofeos", "pared", "interior"),
    ("colmillos", colmillos, "Colmillos en placa", "trofeos", "pared", "interior"),
    ("esqueleto_reptil", esqueleto_reptil, "Esqueleto de reptil gigante", "trofeos", "suelo", "ambos"),
    ("placa_trofeo", placa_trofeo, "Placa de garras", "trofeos", "pared", "interior"),
    ("mesa_juego_holo", mesa_juego_holo, "Mesa de juego holográfico", "juegos", "suelo", "interior"),
    ("mesa_cartas", mesa_cartas, "Mesa de cartas", "juegos", "suelo", "interior"),
])
