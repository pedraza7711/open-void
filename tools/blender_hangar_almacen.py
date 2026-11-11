# El suelo del hangar con el hueco de la plataforma, el pozo del almacen bajo la bahia y las hojas de la
# compuerta. Se ejecuta con exec despues de blender_metro.py (usa G, MT, exporta_metro, bpy).
#
# Espacio: el del MODELO del hangar (x, y arriba, z; suelo de la bahia en y=0; la plataforma mide 12,2 de
# lado y sube y baja por el centro). Cuando la plataforma baja, cruza el hueco y se hunde 14 en el pozo.

H = 6.4            # semiancho del hueco (la plataforma mide 6,1)
FONDO = -14.9      # fondo del pozo


def suelo_hangar():
    g = G(["hormigon2", "metal", "metal_cl", "amarillo", "negro", "luz", "cian", "hormigon", "ambar"])
    S = 15.6
    # suelo de la bahia con el hueco (sustituye a Suelo_Bahia)
    g.caja(-S, -H, -0.5, 0.0, -S, S, "hormigon2")
    g.caja(H, S, -0.5, 0.0, -S, S, "hormigon2")
    g.caja(-H, H, -0.5, 0.0, -S, -H, "hormigon2")
    g.caja(-H, H, -0.5, 0.0, H, S, "hormigon2")
    # borde del hueco: angulo de acero con franja de peligro
    for s in (-1, 1):
        g.caja(-H - 0.4, H + 0.4, 0.0, 0.05, s * H, s * (H + 0.4), "metal")
        g.caja(s * H, s * (H + 0.4), 0.0, 0.05, -H, H, "metal")
        n = 16
        for k in range(n):
            x0 = -H + (2 * H) * k / n
            if k % 2 == 0:
                g.caja(x0, x0 + (2 * H) / n, 0.05, 0.06, s * (H + 0.12), s * (H + 0.28), "amarillo")
                g.caja(s * (H + 0.12), s * (H + 0.28), 0.05, 0.06, x0, x0 + (2 * H) / n, "amarillo")
    # pozo: paredes, fondo, guias, pistones y luces
    e = 0.35
    g.caja(-H - e, -H, FONDO, 0.0, -H - e, H + e, "hormigon")
    g.caja(H, H + e, FONDO, 0.0, -H - e, H + e, "hormigon")
    g.caja(-H, H, FONDO, 0.0, -H - e, -H, "hormigon")
    g.caja(-H, H, FONDO, 0.0, H, H + e, "hormigon")
    g.caja(-H - e, H + e, FONDO - 0.6, FONDO, -H - e, H + e, "hormigon2")
    for sx in (-1, 1):
        for sz in (-1, 1):
            x, z = sx * (H - 0.3), sz * (H - 0.3)
            g.caja(x - 0.25, x + 0.25, FONDO, 0.0, z - 0.25, z + 0.25, "metal")              # guias de la plataforma
            g.caja(x - 0.03, x + 0.03, FONDO + 0.5, -0.5, z - 0.28 * sz, z - 0.3 * sz, "cian")
            g.cil(sx * 4.0, FONDO, sz * 4.0, 0.7, 0.55, 8.0, "metal_cl", 10)                 # pistones
            g.cil(sx * 4.0, FONDO + 8.0, sz * 4.0, 0.5, 0.5, 5.0, "metal", 10)
    for y in (-3.5, -7.0, -10.5):                                                             # costillas del pozo
        g.caja(-H, H, y - 0.1, y + 0.1, -H + 0.02, -H + 0.25, "metal")
        g.caja(-H, H, y - 0.1, y + 0.1, H - 0.25, H - 0.02, "metal")
        g.caja(-H + 0.02, -H + 0.25, y - 0.1, y + 0.1, -H, H, "metal")
        g.caja(H - 0.25, H - 0.02, y - 0.1, y + 0.1, -H, H, "metal")
        for s in (-1, 1):
            g.caja(-2.0, 2.0, y - 0.05, y + 0.05, s * (H - 0.02), s * (H - 0.06), "ambar")
    g.caja(-4.0, 4.0, FONDO, FONDO + 0.05, -4.0, 4.0, "amarillo")                             # marca del fondo
    g.caja(-3.9, 3.9, FONDO + 0.05, FONDO + 0.06, -3.9, 3.9, "hormigon2")
    return g.objeto("hangar_suelo")


def compuerta():
    """Una hoja (la mitad +x del hueco). Origen en el centro del hueco; la otra hoja es esta girada 180."""
    g = G(["metal", "metal_cl", "amarillo", "negro", "cian", "hormigon2"])
    L = H + 0.15
    g.caja(0.03, L, 0.0, 0.16, -L, L, "metal")                                                # placa
    g.caja(0.03, L, 0.16, 0.19, -L + 0.3, L - 0.3, "hormigon2")                               # cubierta
    for k in range(12):                                                                       # franjas de peligro en el canto
        z0 = -L + 0.4 + k * (2 * L - 0.8) / 12
        if k % 2 == 0:
            g.caja(0.03, 0.55, 0.19, 0.2, z0, z0 + (2 * L - 0.8) / 12, "amarillo")
    g.caja(0.02, 0.06, 0.0, 0.2, -L, L, "metal_cl")                                           # borde de cierre
    for s in (-1, 1):
        g.caja(0.6, L - 0.2, 0.19, 0.2, s * (L - 0.25), s * (L - 0.15), "cian")               # luces guia
    for x in (2.0, 4.0, 6.0):
        g.caja(x - 0.06, x + 0.06, 0.19, 0.24, -L + 0.3, L - 0.3, "metal_cl")                 # nervios
    return g.objeto("hangar_compuerta")


def genera_almacen():
    for k in [o for o in bpy.data.objects if o.name.startswith("hangar_")]:
        bpy.data.objects.remove(k, do_unlink=True)
    res = []
    for i, (n, fn) in enumerate((("hangar_suelo", suelo_hangar), ("hangar_compuerta", compuerta))):
        ob = fn()
        ob.name = n
        res.append((n, exporta_metro(ob, n)))
        ob.location = (i * 40.0, 60.0, 0.0)
    return res
