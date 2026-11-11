# Escenarios del subte: las dos salas por las que pasa el tren (acuifero y reactor), la galeria
# comercial y el droide vendedor. Se ejecuta con exec despues de blender_metro.py (usa G, MT, Vector...).

import math


# ------------------------------------------------------------ sala del acuifero
def sala_acuifero():
    """30 de largo (x -15..15). Cavernon con un lago debajo; el tren cruza por un viaducto. Fondo con
    luces de una ciudad excavada en la pared."""
    g = G(["roca", "roca2", "hormigon", "hormigon2", "metal", "metal_cl", "agua", "luz", "ambar", "cian",
           "amarillo", "roca", "teal", "negro"])
    X = 15.0
    # suelo del cavernon y agua
    g.caja(-X, X, -16.0, -14.0, -24.0, 24.0, "roca")
    g.caja(-X, X, -9.06, -9.0, -22.0, 22.0, "agua")
    for s in (-1, 1):
        # paredes de roca escalonadas y arcos de piedra
        g.caja(-X, X, -16.0, 20.0, s * 24.0, s * 26.0, "roca")
        for k in range(5):
            xc = -12.0 + k * 6.0
            g.caja(xc - 2.2, xc + 2.2, -9.0, 0.5, s * 22.0, s * 24.0, "roca2")             # nichos
            g.caja(xc - 1.8, xc + 1.8, -8.0, -1.5, s * 21.98, s * 22.0, "ambar" if k % 2 else "cian")   # ventanas encendidas
            g.caja(xc - 2.2, xc + 2.2, 0.5, 3.0, s * 21.0, s * 24.0, "roca")
    g.caja(-X, X, 20.0, 22.0, -26.0, 26.0, "roca")                                          # techo
    # viaducto: tablero, pretiles y pilares
    g.caja(-X, X, -1.75, -1.1, -4.8, 4.8, "hormigon")
    g.caja(-X, X, -1.1, -0.05, -4.8, -4.6, "hormigon2")
    g.caja(-X, X, -1.1, -0.05, 4.6, 4.8, "hormigon2")
    for x in (-13.0, -7.0, -1.0, 5.0, 11.0):
        for z in (-3.6, 3.6):
            g.cil(x, -9.0, z, 0.9, 0.7, 7.3, "hormigon", 10)
        g.caja(x - 0.5, x + 0.5, -2.6, -1.75, -4.8, 4.8, "hormigon2")
    # las vias del viaducto
    g.caja(-X, X, -1.1, -0.92, -1.5, 1.5, "roca")
    for s in (-1, 1):
        g.caja(-X, X, -0.92, -0.76, s * 0.72 - 0.05, s * 0.72 + 0.05, "metal_cl")
    x = -X + 0.4
    while x < X:
        g.caja(x - 0.12, x + 0.12, -0.92, -0.86, -1.05, 1.05, "hormigon2")
        x += 0.8
    # farolas del viaducto
    for x in (-12.0, -4.0, 4.0, 12.0):
        for s in (-1, 1):
            g.tubo((x, -1.1, s * 4.7), (x, 3.2, s * 4.7), 0.05, 0.05, "metal", 6)
            g.caja(x - 0.3, x + 0.3, 3.2, 3.3, s * 4.7 - 0.3, s * 4.7 + 0.3, "luz")
    # columnas naturales
    for (x, z, r) in ((-9.0, -12.0, 2.4), (6.0, -15.0, 2.9), (-3.0, 13.0, 2.2), (10.0, 11.0, 2.6), (-12.0, 16.0, 3.0), (2.0, -19.0, 2.0)):
        g.cil(x, -16.0, z, r * 1.3, r, 36.0, "roca2", 9)
    # estalactitas y luces colgantes
    for k in range(18):
        x = -13.0 + (k * 1.61) % 26.0
        z = -20.0 + (k * 7.3) % 40.0
        g.cil(x, 14.0 - (k % 4) * 1.5, z, 0.9 + (k % 3) * 0.3, 0.0, 6.0 + (k % 4), "roca", 6)
    for x in (-10.0, 0.0, 10.0):
        for z in (-9.0, 9.0):
            g.tubo((x, 20.0, z), (x, 12.0, z), 0.03, 0.03, "metal", 5)
            g.esfera(x, 11.6, z, 0.6, "cian", 8, 5)
    return g.objeto("metro_sala_acuifero")


# ------------------------------------------------------------ sala del reactor
def sala_reactor():
    """30 de largo. Pozo con el nucleo de un reactor brillando bajo el puente de las vias, tuberias y
    pasarelas alrededor, y una grua puente sobre todo."""
    g = G(["hormigon2", "hormigon", "metal", "metal_cl", "nucleo", "ambar", "cian", "rojo", "amarillo", "luz",
           "negro", "roca", "teal", "naranja"])
    X = 15.0
    CZ = -8.0                                                                                # el nucleo va a un lado: las vias pasan junto a el, no a traves
    g.caja(-X, X, -32.0, -30.0, -18.0, 18.0, "hormigon2")                                   # fondo del pozo
    for s in (-1, 1):
        g.caja(-X, X, -30.0, 18.0, s * 18.0, s * 19.0, "hormigon")                          # paredes
        for k in range(6):
            xc = -12.5 + k * 5.0
            g.caja(xc - 0.4, xc + 0.4, -30.0, 18.0, s * 17.7, s * 18.0, "metal")           # costillas
    g.caja(-X, X, 18.0, 19.0, -19.0, 19.0, "hormigon2")                                     # techo
    # nucleo del reactor: columna brillante con anillos
    g.cil(0.0, -30.0, CZ, 5.2, 4.6, 36.0, "nucleo", 16)
    for k, y in enumerate((-26.0, -20.0, -14.0, -8.0, -2.0)):
        g.cil(0.0, y, CZ, 6.4, 6.4, 0.6, "metal", 16)
        g.cil(0.0, y + 0.6, CZ, 6.5, 6.5, 0.12, "cian" if k % 2 else "ambar", 16)
    g.cil(0.0, 6.0, CZ, 6.0, 5.0, 1.0, "metal", 16)
    for k in range(8):                                                                       # barras de control
        a = 2 * math.pi * k / 8
        if CZ + math.sin(a) * 7.5 > -3.0:                                                    # la que caeria sobre las vias: el tren la atravesaba
            continue
        g.tubo((math.cos(a) * 7.5, -30.0, CZ + math.sin(a) * 7.5), (math.cos(a) * 7.5, 8.0, CZ + math.sin(a) * 7.5), 0.25, 0.25, "metal_cl", 6)
        g.esfera(math.cos(a) * 7.5, 8.2, CZ + math.sin(a) * 7.5, 0.4, "rojo" if k % 2 else "ambar", 6, 4)
    # puente de las vias
    g.caja(-X, X, -1.75, -1.1, -4.8, 4.8, "hormigon")
    g.caja(-X, X, -1.1, -0.92, -1.5, 1.5, "roca")
    for s in (-1, 1):
        g.caja(-X, X, -0.92, -0.76, s * 0.72 - 0.05, s * 0.72 + 0.05, "metal_cl")
        g.caja(-X, X, -1.1, -0.05, s * 4.6, s * 4.8, "metal")
        for k in range(11):
            g.caja(-14.0 + k * 2.8, -13.9 + k * 2.8, -0.05, 1.0, s * 4.6, s * 4.8, "amarillo")   # barandilla
    x = -X + 0.4
    while x < X:
        g.caja(x - 0.12, x + 0.12, -0.92, -0.86, -1.05, 1.05, "hormigon2")
        x += 0.8
    for x in (-10.0, 0.0, 10.0):                                                              # vigas bajo el puente
        g.caja(x - 0.4, x + 0.4, -6.0, -1.75, -4.8, 4.8, "metal")
    # pasarelas circulares y tuberias
    for y in (-12.0, -22.0):
        g.cil(0.0, y, CZ, 10.0, 10.0, 0.3, "metal", 20)
    for z in (-11.0, 11.0):
        g.tubo((-X, 6.0, z), (X, 6.0, z), 0.8, 0.8, "naranja", 10)
        g.tubo((-X, -8.0, z), (X, -8.0, z), 0.6, 0.6, "metal_cl", 10)
        for x in (-10.0, 0.0, 10.0):
            g.caja(x - 0.5, x + 0.5, 5.2, 6.8, z - 0.9, z + 0.9, "metal")
    # grua puente
    g.caja(-X, X, 14.0, 14.6, -1.0, 1.0, "amarillo")
    g.caja(-1.5, 1.5, 12.0, 14.0, -3.0, 3.0, "metal")
    g.tubo((0.0, 12.0, 0.0), (0.0, 8.5, 0.0), 0.04, 0.04, "metal_cl", 5)
    g.caja(-0.4, 0.4, 8.0, 8.5, -0.4, 0.4, "rojo")
    # luces de aviso
    for x in (-12.0, -4.0, 4.0, 12.0):
        g.caja(x - 0.3, x + 0.3, 16.0, 16.3, -17.9, -17.5, "ambar")
        g.caja(x - 0.3, x + 0.3, 16.0, 16.3, 17.5, 17.9, "ambar")
    return g.objeto("metro_sala_reactor")


# ------------------------------------------------------------ galeria comercial
# Los locales: centro de cada fachada (x de las del fondo, z de las laterales)
# y el hueco de su puerta. Los mismos numeros estan en GaleriaTiendas.gd y en
# las colisiones de CiudadMetro.gd.
CENTROS_Z = [-20.0, -12.0, -4.0, 4.0, 12.0, 20.0]
CENTROS_X = [15.0, 23.0, 31.0]
PUERTA_A = 1.6
PUERTA_H = 3.4


def galeria():
    """Galeria de 52 x 28 (x -26..26, z 9..37), techo a 11. Se pega a la estacion 'b' por su lado +z.
    Tiendas en tres paredes, plaza central con fuente, columnas y seis puestos de vendedor."""
    g = G(["hormigon", "hormigon2", "metal", "metal_cl", "luz", "cian", "ambar", "rojo", "verde", "cristal",
           "agua", "madera", "planta", "negro", "toldo1", "toldo2", "toldo3", "blanco", "amarillo", "teal"])
    X, Z0, Z1, H = 26.0, 9.0, 37.0, 11.0
    g.caja(-X, X, -0.6, 0.0, Z0, Z1, "hormigon2")
    for i in range(-6, 6):                                                                    # baldosas alternas
        for j in range(0, 7):
            if (i + j) % 2 == 0:
                g.caja(i * 4.0 + 0.05, i * 4.0 + 3.95, 0.0, 0.03, Z0 + 0.5 + j * 4.0, Z0 + 4.4 + j * 4.0, "hormigon")
    g.caja(-X, X, H, H + 0.6, Z0, Z1 + 0.6, "hormigon2")
    for x in (-18.0, -6.0, 6.0, 18.0):                                                        # claraboyas y vigas
        g.caja(x - 2.5, x + 2.5, H - 0.08, H, Z0 + 1.0, Z1 - 1.0, "luz")
        g.caja(x - 0.4, x + 0.4, H - 0.6, H - 0.08, Z0, Z1, "metal")
    # Las paredes con el hueco de la puerta de cada local (PUERTA_A de medio
    # ancho, PUERTA_H de alto): por ahi se entra a las tiendas, cuyo interior
    # lo levanta el juego (client/scripts/GaleriaTiendas.gd).
    def pared_con_huecos(a0, a1, huecos, caja_de):
        cortes = sorted(huecos)
        ant = a0
        for c in cortes:
            if c - PUERTA_A > ant:
                caja_de(ant, c - PUERTA_A, 0.0, H)
            caja_de(c - PUERTA_A, c + PUERTA_A, PUERTA_H, H)
            ant = c + PUERTA_A
        if a1 > ant:
            caja_de(ant, a1, 0.0, H)
    for s in (-1, 1):
        pared_con_huecos(Z0, Z1 + 0.6, CENTROS_X,
                         lambda a, b, y0, y1, s=s: g.caja(s * X, s * (X + 0.6), y0, y1, a, b, "hormigon"))
    pared_con_huecos(-X, X, CENTROS_Z,
                     lambda a, b, y0, y1: g.caja(a, b, y0, y1, Z1, Z1 + 0.6, "hormigon"))
    # tiendas: fondo (6), laterales (3 + 3)
    toldos = ["toldo1", "toldo2", "toldo3"]
    carteles = ["ambar", "cian", "rojo", "verde"]

    def tienda_z(cx, z, cara, k):
        """Tienda en pared perpendicular a z (cara=-1 mira hacia -z)."""
        zc = z - 0.05 * cara
        # Marco alrededor de la puerta y de los dos escaparates.
        for (a, b) in ((cx - 3.2, cx - 2.8), (cx + 2.8, cx + 3.2), (cx - PUERTA_A - 0.2, cx - PUERTA_A),
                       (cx + PUERTA_A, cx + PUERTA_A + 0.2)):
            g.caja(a, b, 0.0, 4.2, zc - 0.1 * cara, zc + 0.05 * cara, "metal")
        g.caja(cx - 3.2, cx + 3.2, PUERTA_H, 4.2, zc - 0.1 * cara, zc + 0.05 * cara, "metal")
        for (a, b) in ((cx - 2.8, cx - PUERTA_A - 0.2), (cx + PUERTA_A + 0.2, cx + 2.8)):
            g.caja(a, b, 0.2, PUERTA_H, zc - 0.02 * cara, zc + 0.0 * cara, "cristal")        # escaparates
            g.caja(a, b, 0.0, 0.2, zc - 0.1 * cara, zc + 0.05 * cara, "metal")
        g.caja(cx - 3.3, cx + 3.3, 4.4, 5.6, zc - 0.02 * cara, zc + 0.15 * cara + 0.0, "negro")
        g.caja(cx - 3.1, cx + 3.1, 4.5, 5.5, zc - 0.03 * cara, zc - 0.02 * cara, carteles[k % 4])
        g.hexa([(cx - 3.3, 3.9, zc), (cx + 3.3, 3.9, zc), (cx + 3.3, 3.9, zc), (cx - 3.3, 3.9, zc),
                (cx - 3.3, 3.2, zc - 1.6 * cara), (cx + 3.3, 3.2, zc - 1.6 * cara), (cx + 3.3, 3.25, zc - 1.6 * cara), (cx - 3.3, 3.25, zc - 1.6 * cara)], toldos[k % 3])

    for k in range(6):
        tienda_z(CENTROS_Z[k], Z1, 1, k)

    def tienda_x(cz, x, cara, k):
        """Tienda en una pared lateral; cara=+1 si la galeria queda hacia +x (pared izquierda)."""
        o = cara
        xc = x + 0.05 * o
        for (a, b) in ((cz - 3.2, cz - 2.8), (cz + 2.8, cz + 3.2), (cz - PUERTA_A - 0.2, cz - PUERTA_A),
                       (cz + PUERTA_A, cz + PUERTA_A + 0.2)):
            g.caja(xc - 0.05 * o, xc + 0.1 * o, 0.0, 4.2, a, b, "metal")
        g.caja(xc - 0.05 * o, xc + 0.1 * o, PUERTA_H, 4.2, cz - 3.2, cz + 3.2, "metal")
        for (a, b) in ((cz - 2.8, cz - PUERTA_A - 0.2), (cz + PUERTA_A + 0.2, cz + 2.8)):
            g.caja(xc + 0.0 * o, xc + 0.02 * o, 0.2, PUERTA_H, a, b, "cristal")
            g.caja(xc - 0.05 * o, xc + 0.1 * o, 0.0, 0.2, a, b, "metal")
        g.caja(xc - 0.05 * o, xc + 0.15 * o, 4.4, 5.6, cz - 3.3, cz + 3.3, "negro")
        g.caja(xc + 0.15 * o, xc + 0.17 * o, 4.5, 5.5, cz - 3.1, cz + 3.1, carteles[(k + 2) % 4])
        g.hexa([(xc, 3.9, cz - 3.3), (xc, 3.9, cz + 3.3), (xc, 3.9, cz + 3.3), (xc, 3.9, cz - 3.3),
                (xc + 1.6 * o, 3.2, cz - 3.3), (xc + 1.6 * o, 3.2, cz + 3.3), (xc + 1.6 * o, 3.25, cz + 3.3), (xc + 1.6 * o, 3.25, cz - 3.3)], toldos[(k + 1) % 3])

    for k in range(3):
        tienda_x(CENTROS_X[k], -X, 1, k)
        tienda_x(CENTROS_X[k], X, -1, k + 1)
    # columnas
    for x in (-20.0, -10.0, 10.0, 20.0):
        for z in (14.0, 30.0):
            g.cil(x, 0.0, z, 0.55, 0.5, H, "hormigon", 12)
            g.cil(x, 3.0, z, 0.6, 0.6, 0.15, "cian", 12)
    # plaza central: fuente
    cz = 23.0
    g.cil(0.0, 0.0, cz, 4.4, 4.4, 0.7, "hormigon", 20)
    g.cil(0.0, 0.6, cz, 4.0, 4.0, 0.08, "agua", 20)
    g.cil(0.0, 0.0, cz, 1.1, 0.9, 2.2, "hormigon2", 12)
    g.cil(0.0, 2.1, cz, 2.0, 1.8, 0.35, "hormigon", 14)
    g.cil(0.0, 2.4, cz, 1.8, 1.8, 0.06, "agua", 14)
    g.cil(0.0, 2.4, cz, 0.2, 0.05, 2.2, "cian", 6)
    for k in range(8):
        a = 2 * math.pi * k / 8
        g.caja(math.cos(a) * 5.4 - 0.9, math.cos(a) * 5.4 + 0.9, 0.0, 0.45, cz + math.sin(a) * 5.4 - 0.3, cz + math.sin(a) * 5.4 + 0.3, "madera")
    # jardineras
    for x in (-14.0, 14.0):
        g.caja(x - 2.0, x + 2.0, 0.0, 0.6, cz - 1.0, cz + 1.0, "hormigon2")
        g.caja(x - 1.9, x + 1.9, 0.6, 0.66, cz - 0.9, cz + 0.9, "madera")
        g.esfera(x, 1.7, cz, 1.2, "planta", 8, 5)
        g.cil(x, 0.66, cz, 0.15, 0.12, 1.0, "madera", 6)
    # puestos de vendedor (6): mostrador, techo, pilares y cartel; los dos primeros son mas grandes
    puestos = [(-12.0, 14.5, 0), (12.0, 14.5, 1), (-14.0, 31.5, 2), (14.0, 31.5, 3), (-6.0, 19.0, 0), (6.0, 19.0, 1)]
    for (px, pz, k) in puestos:
        g.caja(px - 1.8, px + 1.8, 0.0, 1.15, pz - 0.6, pz + 0.6, "metal")                   # mostrador
        g.caja(px - 1.85, px + 1.85, 1.15, 1.25, pz - 0.65, pz + 0.65, "madera")
        g.caja(px - 1.7, px + 1.7, 0.2, 1.1, pz - 0.62, pz - 0.6, carteles[k % 4])
        for sx in (-1, 1):
            for sz in (-1, 1):
                g.tubo((px + sx * 1.7, 0.0, pz + sz * 1.6), (px + sx * 1.7, 3.4, pz + sz * 1.6), 0.06, 0.06, "metal_cl", 6)
        g.caja(px - 2.1, px + 2.1, 3.4, 3.55, pz - 1.9, pz + 1.9, toldos[k % 3])
        g.caja(px - 1.8, px + 1.8, 3.5, 3.56, pz - 1.85, pz - 1.75, carteles[k % 4])
        g.caja(px - 1.6, px + 1.6, 3.62, 4.1, pz - 0.02, pz + 0.02, "cian" if k % 2 == 0 else "ambar")   # rotulo del puesto
        g.caja(px - 0.7, px + 0.7, 0.0, 0.5, pz + 0.7, pz + 1.3, "metal")                    # caja/almacen tras el mostrador
    return g.objeto("metro_galeria")


# ------------------------------------------------------------ droide vendedor
def droide():
    g = G(["metal", "metal_cl", "ambar", "cian", "negro", "blanco", "teal"])
    g.cil(0.0, 0.0, 0.0, 0.32, 0.32, 0.18, "metal", 12)                                       # base
    g.cil(0.0, 0.18, 0.0, 0.30, 0.22, 0.85, "blanco", 12)                                     # torso
    g.cil(0.0, 0.45, 0.0, 0.305, 0.305, 0.08, "teal", 12)
    g.cil(0.0, 1.03, 0.0, 0.14, 0.12, 0.12, "metal", 8)                                       # cuello
    g.esfera(0.0, 1.32, 0.0, 0.24, "blanco", 12, 7)                                            # cabeza
    g.caja(-0.05, 0.19, 1.3, 1.4, -0.16, 0.16, "negro")                                        # visor
    g.caja(0.17, 0.19, 1.32, 1.38, -0.11, -0.03, "ambar")
    g.caja(0.17, 0.19, 1.32, 1.38, 0.03, 0.11, "ambar")
    for s in (-1, 1):                                                                          # brazos
        g.tubo((0.0, 0.95, s * 0.30), (0.25, 0.7, s * 0.42), 0.06, 0.05, "metal_cl", 6)
        g.tubo((0.25, 0.7, s * 0.42), (0.45, 0.85, s * 0.36), 0.05, 0.04, "metal_cl", 6)
        g.esfera(0.47, 0.86, s * 0.36, 0.06, "cian", 6, 4)
    g.tubo((0.0, 1.5, 0.0), (0.0, 1.85, 0.0), 0.012, 0.012, "metal_cl", 5)                    # antena
    g.esfera(0.0, 1.88, 0.0, 0.035, "ambar", 6, 4)
    return g.objeto("metro_droide")


# ------------------------------------------------------------ viaducto comun a las salas
def _viaducto(g, X=15.0, pilares=True, suelo=-16.0):
    g.caja(-X, X, -1.75, -1.1, -4.8, 4.8, "hormigon")
    g.caja(-X, X, -1.1, -0.05, -4.8, -4.6, "hormigon2")
    g.caja(-X, X, -1.1, -0.05, 4.6, 4.8, "hormigon2")
    if pilares:
        for x in (-13.0, -7.0, -1.0, 5.0, 11.0):
            for z in (-3.6, 3.6):
                g.cil(x, suelo, z, 0.9, 0.7, -1.75 - suelo, "hormigon", 10)
            g.caja(x - 0.5, x + 0.5, -2.6, -1.75, -4.8, 4.8, "hormigon2")
    g.caja(-X, X, -1.1, -0.92, -1.5, 1.5, "roca")
    for s in (-1, 1):
        g.caja(-X, X, -0.92, -0.76, s * 0.72 - 0.05, s * 0.72 + 0.05, "metal_cl")
    x = -X + 0.4
    while x < X:
        g.caja(x - 0.12, x + 0.12, -0.92, -0.86, -1.05, 1.05, "hormigon2")
        x += 0.8
    for x in (-12.0, -4.0, 4.0, 12.0):
        for s in (-1, 1):
            g.tubo((x, -1.1, s * 4.7), (x, 3.2, s * 4.7), 0.05, 0.05, "metal", 6)
            g.caja(x - 0.3, x + 0.3, 3.2, 3.3, s * 4.7 - 0.3, s * 4.7 + 0.3, "luz")


# ------------------------------------------------------------ sala de los cristales (mina)
def sala_cristales():
    """30 de largo. Mina de cristales: cavernon con racimos gigantes que brillan (violeta y cian),
    andamios y farolillos ambar. El tren cruza por un viaducto."""
    g = G(["roca", "roca2", "hormigon", "hormigon2", "metal", "metal_cl", "luz", "ambar", "cian",
           "amarillo", "cristales", "cristales2", "madera"])
    X = 15.0
    g.caja(-X, X, -16.0, -14.0, -24.0, 24.0, "roca")
    for s in (-1, 1):
        g.caja(-X, X, -16.0, 20.0, s * 24.0, s * 26.0, "roca")
    g.caja(-X, X, 20.0, 22.0, -26.0, 26.0, "roca")
    _viaducto(g, X)
    # racimos de cristales: suelo, paredes y techo (colgantes)
    for k in range(34):
        x = -13.5 + (k * 2.37) % 27.0
        z = -21.0 + (k * 5.9) % 42.0
        if abs(z) < 6.0:
            z += 9.0 if z >= 0 else -9.0
        mat = "cristales" if k % 3 else "cristales2"
        h = 5.0 + (k * 1.7) % 10.0
        r = 0.9 + (k % 4) * 0.45
        g.cil(x, -16.0, z, r, 0.0, h, mat, 5)
        g.cil(x + r * 0.9, -16.0, z + r * 0.4, r * 0.6, 0.0, h * 0.6, mat, 5)
    for k in range(16):
        x = -13.0 + (k * 3.1) % 26.0
        z = -20.0 + (k * 7.7) % 40.0
        mat = "cristales2" if k % 2 else "cristales"
        h = 3.0 + (k % 5) * 1.2
        g.cil(x, 20.0 - h, z, 0.0, 0.8 + (k % 3) * 0.3, h, mat, 5)
    for s in (-1, 1):
        for k in range(4):
            z = s * 23.6
            g.cil(-11.0 + k * 7.5, -10.0, z, 1.2, 0.0, 9.0, "cristales" if k % 2 else "cristales2", 5)
    # andamios y pasarelas de mineros
    for x in (-8.0, 6.0):
        for z in (-14.0, 14.0):
            for dx in (-2.0, 2.0):
                g.tubo((x + dx, -16.0, z - 2.0), (x + dx, -4.0, z - 2.0), 0.12, 0.12, "madera", 5)
                g.tubo((x + dx, -16.0, z + 2.0), (x + dx, -4.0, z + 2.0), 0.12, 0.12, "madera", 5)
            g.caja(x - 2.3, x + 2.3, -4.1, -3.9, z - 2.3, z + 2.3, "madera")
            g.caja(x - 0.3, x + 0.3, -3.9, -3.6, z - 0.3, z + 0.3, "ambar")
    for x in (-10.0, 0.0, 10.0):
        for z in (-12.0, 12.0):
            g.tubo((x, 20.0, z), (x, 13.0, z), 0.03, 0.03, "metal", 5)
            g.esfera(x, 12.6, z, 0.5, "ambar", 8, 5)
    return g.objeto("metro_sala_cristales")


# ------------------------------------------------------------ sala de la ciudad excavada
def sala_ciudad():
    """30 de largo. Un cavernon gigante con viviendas apiladas en las dos paredes, ventanas encendidas,
    puentes colgantes y un cielo de paneles de luz. El tren cruza por en medio."""
    g = G(["roca", "roca2", "hormigon", "hormigon2", "metal", "metal_cl", "luz", "ambar", "cian", "amarillo",
           "rojo", "verde", "negro", "toldo1", "toldo2", "toldo3"])
    X = 15.0
    g.caja(-X, X, -20.0, -18.0, -30.0, 30.0, "roca")
    for s in (-1, 1):
        g.caja(-X, X, -20.0, 26.0, s * 30.0, s * 32.0, "roca")
    g.caja(-X, X, 26.0, 28.0, -32.0, 32.0, "roca")
    for x in (-10.0, 0.0, 10.0):                                                             # cielo artificial
        for z in (-16.0, 0.0, 16.0):
            g.caja(x - 3.0, x + 3.0, 25.6, 26.0, z - 4.0, z + 4.0, "luz")
    _viaducto(g, X, pilares=False)
    for x in (-13.0, -1.0, 11.0):                                                            # pilares hasta el fondo
        g.cil(x, -20.0, 0.0, 1.6, 1.2, 18.0, "hormigon", 10)
    toldos = ["toldo1", "toldo2", "toldo3"]
    for s in (-1, 1):
        for fila in range(6):
            y = -17.0 + fila * 6.0
            for col in range(5):
                x = -12.0 + col * 6.0
                g.caja(x - 2.3, x + 2.3, y, y + 4.2, s * 27.0, s * 30.0, "hormigon2")                 # vivienda
                g.caja(x - 1.5, x + 1.5, y + 1.4, y + 3.2, s * 27.0 - s * 0.08, s * 27.0,
                       "luz" if (fila * 5 + col) % 3 else "ambar")                                      # ventana encendida
                g.caja(x - 2.3, x + 2.3, y, y + 0.25, s * 26.0, s * 27.0, "metal")                      # balcon
                g.caja(x - 2.0, x + 2.0, y + 3.6, y + 3.75, s * 26.0, s * 27.0, toldos[(fila + col) % 3])
    # puentes colgantes entre las dos paredes. Cruzan por ENCIMA del tren (su techo llega a 3,85 sobre
    # el anden): uno a y=2 lo atravesaba con tablero y barandas.
    for y, x in ((8.0, -6.0), (5.2, 7.0), (14.0, 0.0)):
        g.caja(x - 1.0, x + 1.0, y, y + 0.2, -26.0, 26.0, "metal")
        for z in range(-24, 25, 4):
            g.caja(x - 1.0, x - 0.9, y + 0.2, y + 1.0, z - 0.05, z + 0.05, "metal_cl")
            g.caja(x + 0.9, x + 1.0, y + 0.2, y + 1.0, z - 0.05, z + 0.05, "metal_cl")
        g.caja(x - 1.0, x - 0.95, y + 1.0, y + 1.06, -26.0, 26.0, "metal_cl")
        g.caja(x + 0.95, x + 1.0, y + 1.0, y + 1.06, -26.0, 26.0, "metal_cl")
    # luces lejanas en el fondo del cavernon (la ciudad de abajo)
    for k in range(60):
        x = -14.0 + (k * 1.9) % 28.0
        z = -26.0 + (k * 4.3) % 52.0
        g.caja(x - 0.3, x + 0.3, -19.8, -19.2, z - 0.3, z + 0.3, "ambar" if k % 3 else "cian")
    return g.objeto("metro_sala_ciudad")


def genera_escenarios():
    return [("metro_sala_acuifero", sala_acuifero), ("metro_sala_reactor", sala_reactor),
            ("metro_sala_cristales", sala_cristales), ("metro_sala_ciudad", sala_ciudad),
            ("metro_galeria", galeria), ("metro_droide", droide)]
