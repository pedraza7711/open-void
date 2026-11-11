# Decoracion PARA NAVES: ASIENTOS DE PASAJE (viajeros, docs/pasajeros_fase2.md).
#
# Banco de dos plazas, butaca y butaca acolchada para la bodega y la zona de
# tripulacion de la Cendal Laborer. Estilo de la nave: armazon de acero gris
# atornillado al suelo por dos patines, tapiceria de lona o cuero, cinturon
# de tres puntos y reposabrazos. Se carga con exec() desde
# blender_decoracion.py, como los nave1..6.
#
# Cada pieza lleva un 7.o campo en CATALOGO con lo que el servidor y el
# cliente necesitan de las plazas, en ejes de GODOT (y arriba, frente a -z,
# metros desde el centro de la huella al nivel del suelo):
#   clase   banco | butaca | acolchada (viajeros.js: sensibilidad y tarifa)
#   plazas  [[x, y, z]]: la articulacion de la cadera del que se sienta
#   manos   [[[x, y, z] izq, [x, y, z] der]] por plaza: donde se agarra
#           (lo alto de los reposabrazos); PoseSentada.gd
#   precio  a mano (por volumen, el banco saldria mas caro que la butaca)
#
# Medidas: el cojin acaba a 0,43-0,44 del suelo y la cadera queda 0,13 por
# encima (como en el asiento del piloto, PilotoSentado.CADERA), y 0,14 por
# delante del respaldo (con 0,11 la espalda se metia en el: arbitro_pose_sentada). En Blender el frente es +Y: la z de Godot es -y.

PS_ACERO = material("dnave_ps_acero", (0.22, 0.23, 0.25), 0.45, 0.8)
PS_ACERO_OSC = material("dnave_ps_acero_osc", (0.07, 0.075, 0.08), 0.5, 0.7)
PS_LONA = material("dnave_ps_lona", (0.035, 0.05, 0.075), 0.95)
PS_LONA_CL = material("dnave_ps_lona_clara", (0.09, 0.10, 0.11), 0.9)
PS_CUERO = material("dnave_ps_cuero", (0.10, 0.028, 0.012), 0.45)
PS_CUERO_OSC = material("dnave_ps_cuero_osc", (0.03, 0.01, 0.005), 0.6)
PS_CINTA = material("dnave_ps_cinta", (0.45, 0.22, 0.03), 0.8)
PS_HEBILLA = material("dnave_ps_hebilla", (0.55, 0.55, 0.57), 0.3, 1.0)
PS_LUZ = material("dnave_ps_luz", (0.3, 1.0, 0.45), 0.4, 0.0, (0.20, 1.0, 0.35), 3.0)
PS_AVISO = material("dnave_ps_aviso", (0.62, 0.42, 0.03), 0.6, 0.1)


def ps_patines(p, ancho, fondo, acero, osc):
    """Dos patines de anclaje al suelo con sus tornillos, a lo largo (y)."""
    for s in (-1, 1):
        x = s * (ancho / 2 - 0.06)
        p.caja(x, 0, 0.0, 0.07, fondo - 0.04, 0.035, osc)
        for y in (-fondo / 2 + 0.07, fondo / 2 - 0.07):
            p.cil(x, y, 0.035, 0.012, 0.012, 0.01, acero, lados=6)


def ps_cojin(p, x0, x1, y0, y1, z0, z1, tela, ribete):
    """Cojin de asiento: bloque con el canto delantero redondeado (un escalon)."""
    p.caja((x0 + x1) / 2, (y0 + y1) / 2 - 0.015, z0, x1 - x0, y1 - y0 - 0.03, z1 - z0, tela)
    p.caja((x0 + x1) / 2, y1 - 0.02, z0 + 0.008, x1 - x0 - 0.01, 0.04, z1 - z0 - 0.016, ribete)


def ps_respaldo(p, x0, x1, yb, grosor, z0, z1, caida, mi):
    """Respaldo echado hacia atras: abajo su cara delantera en `yb`, arriba
    retrasada `caida` metros."""
    yt = yb - caida
    p.hexa([(x0, yb - grosor, z0), (x1, yb - grosor, z0), (x1, yb, z0), (x0, yb, z0),
            (x0, yt - grosor, z1), (x1, yt - grosor, z1), (x1, yt, z1), (x0, yt, z1)], mi)


def ps_cinturon(p, x, yb, z0, z1, caida, cinta, hebilla, lado=1):
    """Cinturon de tres puntos: banda en diagonal sobre el respaldo y la hebilla al lado del cojin."""
    xa, xb = x + lado * 0.16, x - lado * 0.12
    za = z1 - 0.06
    ya = yb - caida * (za - z0) / (z1 - z0) + 0.012
    p.tubo((xa, ya, za), (xb, yb + 0.015, z0 + 0.14), 0.016, 0.016, cinta, lados=4)
    p.caja(xb - lado * 0.06, yb + 0.06, z0 + 0.01, 0.03, 0.05, 0.03, hebilla)


def ps_reposabrazos(p, x, y0, y1, z, acero, tapiz):
    """Reposabrazos sobre un pie: barra de acero y almohadilla."""
    p.caja(x, (y0 + y1) / 2, z - 0.035, 0.06, y1 - y0, 0.03, acero)
    p.caja(x, (y0 + y1) / 2 - 0.01, z - 0.005, 0.07, y1 - y0 - 0.04, 0.03, tapiz)
    p.caja(x, y0 + 0.06, 0.035, 0.04, 0.04, z - 0.07, acero)


def ps_banco_pasaje():
    p = Pieza([PS_ACERO, PS_ACERO_OSC, PS_LONA, PS_LONA_CL, PS_CINTA, PS_HEBILLA, PS_AVISO])
    A, F = 1.20, 0.62
    ps_patines(p, A, F, 0, 1)
    # Bastidor: travesaños bajo el cojin y patas.
    p.caja(0, 0.0, 0.30, A - 0.08, F - 0.10, 0.04, 0)
    for s in (-1, 1):
        for y in (-0.20, 0.22):
            p.caja(s * (A / 2 - 0.06), y, 0.035, 0.05, 0.05, 0.27, 0)
    p.caja(0, 0.22, 0.10, A - 0.16, 0.03, 0.03, 1)
    # Dos cojines y el respaldo corrido, echado 12 cm.
    for s in (-1, 1):
        ps_cojin(p, s * 0.3 - 0.27, s * 0.3 + 0.27, -0.12, 0.29, 0.34, 0.43, 2, 3)
    ps_respaldo(p, -A / 2 + 0.04, A / 2 - 0.04, -0.10, 0.07, 0.34, 1.05, 0.13, 0)
    for s in (-1, 1):
        ps_respaldo(p, s * 0.3 - 0.26, s * 0.3 + 0.26, -0.09, 0.05, 0.47, 1.0, 0.115, 2)
        ps_cinturon(p, s * 0.3, -0.09, 0.47, 1.0, 0.115, 4, 5, lado=s)
    # Reposabrazos en los extremos y uno corto en medio.
    for x in (-A / 2 + 0.035, A / 2 - 0.035, 0.0):
        ps_reposabrazos(p, x, -0.12, 0.24, 0.63, 0, 3)
    p.caja(0, 0.30, 0.30, 0.20, 0.006, 0.04, 6)   # franja de aviso del bastidor
    return p.objeto("deco_ps_banco_pasaje")


def ps_butaca():
    p = Pieza([PS_ACERO, PS_ACERO_OSC, PS_LONA, PS_LONA_CL, PS_CINTA, PS_HEBILLA, PS_LUZ])
    A, F = 0.70, 0.75
    ps_patines(p, A, F, 0, 1)
    # Pedestal central y bandeja bajo el cojin.
    p.caja(0, 0.0, 0.035, 0.16, 0.22, 0.27, 0)
    p.caja(0, 0.0, 0.30, A - 0.10, F - 0.20, 0.04, 0)
    ps_cojin(p, -0.25, 0.25, -0.13, 0.32, 0.34, 0.43, 2, 3)
    ps_respaldo(p, -0.27, 0.27, -0.10, 0.06, 0.34, 1.12, 0.17, 0)
    ps_respaldo(p, -0.25, 0.25, -0.09, 0.05, 0.47, 1.0, 0.145, 2)
    # Reposacabezas.
    ps_respaldo(p, -0.13, 0.13, -0.235, 0.05, 1.0, 1.12, 0.02, 3)
    ps_cinturon(p, 0, -0.09, 0.47, 1.0, 0.145, 4, 5)
    for s in (-1, 1):
        ps_reposabrazos(p, s * 0.31, -0.15, 0.27, 0.64, 0, 3)
    p.cil(0.31, 0.26, 0.64, 0.008, 0.008, 0.004, 6, lados=8)   # luz de "abrochado"
    return p.objeto("deco_ps_butaca")


def ps_butaca_acolchada():
    p = Pieza([PS_ACERO, PS_ACERO_OSC, PS_CUERO, PS_CUERO_OSC, PS_CINTA, PS_HEBILLA, PS_LUZ])
    A, F = 0.76, 0.82
    ps_patines(p, A, F, 1, 1)
    p.caja(0, 0.0, 0.035, 0.18, 0.26, 0.26, 1)
    p.caja(0, 0.0, 0.29, A - 0.08, F - 0.20, 0.04, 1)
    # Cojin grueso con capitoné (dos cojines apilados) y respaldo con orejas.
    ps_cojin(p, -0.27, 0.27, -0.14, 0.34, 0.33, 0.40, 2, 3)
    ps_cojin(p, -0.25, 0.25, -0.12, 0.33, 0.40, 0.44, 2, 3)
    ps_respaldo(p, -0.29, 0.29, -0.10, 0.08, 0.33, 1.18, 0.19, 1)
    ps_respaldo(p, -0.26, 0.26, -0.09, 0.07, 0.47, 1.06, 0.15, 2)
    for k in range(4):
        z = 0.58 + k * 0.13
        ps_respaldo(p, -0.24, 0.24, -0.09 - 0.15 * (z - 0.47) / 0.59 + 0.002, 0.006, z, z + 0.008, 0.0, 3)
    for s in (-1, 1):
        ps_respaldo(p, s * 0.27 - 0.03, s * 0.27 + 0.03, -0.20, 0.09, 0.86, 1.14, 0.03, 2)   # orejas
    ps_respaldo(p, -0.15, 0.15, -0.24, 0.06, 1.02, 1.16, 0.02, 2)
    ps_cinturon(p, 0, -0.09, 0.47, 1.06, 0.15, 4, 5)
    for s in (-1, 1):
        ps_reposabrazos(p, s * 0.33, -0.16, 0.30, 0.65, 1, 2)
        p.caja(s * 0.33, 0.28, 0.66, 0.06, 0.03, 0.01, 6 if s > 0 else 1)
    return p.objeto("deco_ps_butaca_acolchada")


# Godot: (x, y, z) = (x_blender, z_blender, -y_blender).
CATALOGO += [
    ("ps_banco_pasaje", ps_banco_pasaje, "Banco de pasaje", "nave_pasaje", "suelo", "nave",
     {"clase": "banco", "precio": 300,
      "plazas": [[-0.3, 0.56, -0.05], [0.3, 0.56, -0.05]],
      "manos": [[[-0.565, 0.645, -0.08], [-0.035, 0.645, -0.08]],
                [[0.035, 0.645, -0.08], [0.565, 0.645, -0.08]]]}),
    ("ps_butaca", ps_butaca, "Butaca de pasaje", "nave_pasaje", "suelo", "nave",
     {"clase": "butaca", "precio": 450,
      "plazas": [[0.0, 0.56, -0.05]],
      "manos": [[[-0.31, 0.655, -0.10], [0.31, 0.655, -0.10]]]}),
    ("ps_butaca_acolchada", ps_butaca_acolchada, "Butaca acolchada", "nave_pasaje", "suelo", "nave",
     {"clase": "acolchada", "precio": 1200,
      "plazas": [[0.0, 0.57, -0.05]],
      "manos": [[[-0.33, 0.665, -0.10], [0.33, 0.665, -0.10]]]}),
]
