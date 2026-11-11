# Interior transitable del "crucero" (server/naves.js). Se ejecuta DESPUES de blender_metro.py
# (usa G, MT, material, bpy) -mismo patron que blender_hangar_almacen.py.
#
# COORDENADAS: ejes de Godot (x, y arriba, z), metros "de persona" (altura de techo 3.0, igual
# que la alcoba del ascensor del subte). El origen esta en el UMBRAL de la escotilla: la puerta
# mira a -x (fuera de la nave), el interior se extiende hacia +x. Esta convencion la conoce el
# codigo del juego (HangarInterior.gd) para saber donde plantar al piloto al entrar.
#
#   vestibulo   x: 0.0  a 3.0   (esclusa de entrada)
#   pasillo     x: 3.0  a 10.0  (con las literas a un lado)
#   sala comun  x: 10.0 a 16.0  (mas ancha: sofa, mesa y ventanal)
#   cabina      x: 16.0 a 20.4  (mas estrecha, ventana al frente)
#
# Ancho del pasillo: 2.4. Ancho de la sala comun y la cabina: 6.0 y 3.6. Alto: 3.0 por todas partes.
#
# ============================================================================
#  DOS MALLAS, NO UNA: "nave_crucero_interior" y "nave_crucero_interior_deco"
# ============================================================================
#
# El juego hornea la colision del .glb con create_trimesh_collision(), malla por
# malla, y SALTA las que llevan "deco" en el nombre (ver NaveInterior.gd).
#
# El reparto no es por gusto sino por lo que tiene que parar al jugador:
#   - casco: suelo, paredes, techo y los muebles grandes -el sofa, la mesa, las
#     literas, las consolas-. Contra eso hay que chocar.
#   - deco: molduras, marcos de los vanos, tuberias, tiras de luz, pantallas,
#     cojines, la alfombra. Nada de eso deberia frenar a nadie.
#
# Y hay una razon mas fuerte que el rendimiento: el interior se planta en la
# posicion REAL de la nave, que puede estar a decenas de miles de unidades del
# origen, y ahi la fisica trabaja con una resolucion de milimetros. Hornear una
# moldura de dos centimetros no es un detalle caro, es fabricar un tope
# invisible en mitad del pasillo. Lo que no tiene que parar al jugador, mejor
# que el motor ni lo sepa.
#
# ============================================================================
#  EL PISO NO SE TOCA
# ============================================================================
#
# El suelo es un plano UNICO y continuo de proa a popa. El juego se apoya en eso:
# NaveInterior._suelo_solido() lo detecta y le pone debajo una losa analitica,
# que es lo que impide colarse por las costuras cuando la nave esta lejos del
# origen. Un escalon o un desnivel aqui reabre ese agujero.

import math

ALTO = 3.0
ANCHO_PASILLO = 2.4
SUELO = 0.08          # espesor de la plancha del suelo; se camina sobre 0.08


# ---------------------------------------------------------------- materiales
# La paleta vieja era de hormigon gris y asiento azul: leia a bunker, no a nave
# habitada. Las referencias del encargo son todas calidas -crema, hueso, bronce,
# textil- con la luz haciendo el contraste en vez del color. Es tambien lo que
# mejor le sienta a este motor: sin GI en tiempo real, los grises quedan planos
# y sucios, mientras que un crema claro recoge la luz de los OmniLight que pone
# NaveInterior y se ve volumetrico.
def _amplia_paleta():
    nuevos = {
        # Los paneles de pared, en dos tonos: el claro es la cara y el oscuro
        # el hueco entre paneles. Ese par es lo que da el relieve acolchado de
        # las referencias sin modelar cada panel con bisel.
        "crema": ("nv_crema", (0.74, 0.70, 0.62), 0.75, 0.0, None, 0.0),
        "crema_osc": ("nv_crema_osc", (0.42, 0.39, 0.33), 0.85, 0.0, None, 0.0),
        # Tono intermedio para el ZOCALO ALTO (la franja bajo la moldura del
        # hombro). Con la pared entera del mismo crema, las salas anchas se
        # comian las sombras y todo quedaba lechoso: el ojo no tenia ninguna
        # linea horizontal donde apoyarse. Partir la pared en dos tonos a la
        # altura de la moldura es el truco mas barato que hay para eso, y esta
        # en las cuatro referencias de interior.
        "dado": ("nv_dado", (0.55, 0.51, 0.45), 0.8, 0.0, None, 0.0),
        # Bronce para molduras, marcos y tuberia vista.
        "bronce": ("nv_bronce", (0.52, 0.40, 0.24), 0.35, 0.9, None, 0.0),
        "bronce_osc": ("nv_bronce_osc", (0.30, 0.23, 0.14), 0.45, 0.9, None, 0.0),
        # Textil: el acolchado de los asientos y los cojines.
        "acolchado": ("nv_acolchado", (0.78, 0.73, 0.62), 0.95, 0.0, None, 0.0),
        "cojin": ("nv_cojin", (0.60, 0.62, 0.60), 0.95, 0.0, None, 0.0),
        "alfombra": ("nv_alfombra", (0.70, 0.64, 0.50), 1.0, 0.0, None, 0.0),
        # El suelo va MAS OSCURO que las paredes, como en las referencias: es lo
        # que hace que el pasillo se lea como un sitio por el que se anda y no
        # como el interior de un huevo.
        "piso": ("nv_piso", (0.26, 0.27, 0.28), 0.55, 0.3, None, 0.0),
        "piso_junta": ("nv_piso_junta", (0.16, 0.17, 0.18), 0.7, 0.2, None, 0.0),
        # Luz calida, no blanca: el neon cian de antes peleaba con todo lo demas.
        "luz_calida": ("nv_luz_calida", (1.0, 0.93, 0.80), 0.3, 0.0, (1.0, 0.90, 0.74), 3.0),
        "luz_suave": ("nv_luz_suave", (1.0, 0.88, 0.72), 0.3, 0.0, (1.0, 0.82, 0.62), 1.6),
    }
    for k, v in nuevos.items():
        if k not in MT:
            MT[k] = material(*v)


_amplia_paleta()

# Las claves que puede usar cualquier pieza. Se pasan enteras a las dos mallas
# para no tener que ir contando cual usa cual.
CLAVES = ["crema", "crema_osc", "bronce", "bronce_osc", "acolchado", "cojin", "alfombra",
          "piso", "piso_junta", "dado", "luz_calida", "luz_suave", "metal", "metal_cl", "negro",
          "cristal", "cian", "ambar", "rojo", "verde", "amarillo", "madera", "planta"]


# ------------------------------------------------------------------ ayudantes
def _columna_esquina(d, x, z, alto, radio=0.14, k="bronce_osc"):
    """Remate DECORATIVO de esquina -bronce, mismo lenguaje que jambas y
    molduras- en cada esquina concava (los tres umbrales entre salas, y las
    jambas de la puerta del aseo). Solo `d`, nunca `e`: SIN colision.

    Se probo como refuerzo de colision (horneado, y despues como cilindros
    analiticos en NaveInterior.gd) contra los saltos al cruzar umbrales, y
    medido en banco (interior_caminata_realista.gd) EMPEORABA: una fila de
    cilindros a lo largo de una pared es una tabla de lavar, cada hueco
    entre dos es otra esquina concava. La causa de verdad era la distancia
    al origen del mundo, no la forma de la esquina: con el interior
    plantado cerca del origen (ver ORIGEN_INTERIOR en HangarInterior.gd) la
    malla horneada de siempre camina perfecta sin ningun refuerzo."""
    d.cil(x, 0.0, z, radio, radio, alto, k, lados=16)


def _piso(e, d, x0, x1, a):
    """Plancha de suelo continua, con juntas marcadas.

    Las juntas son DECORACION y van hundidas dos milimetros: una junta en
    relieve seria un bordillo en el que tropezar cada metro y medio."""
    e.caja(x0, x1, 0.0, SUELO, -a, a, "piso")
    x = math.ceil(x0 / 1.5) * 1.5
    while x < x1 - 0.05:
        d.caja(x - 0.025, x + 0.025, SUELO - 0.002, SUELO, -a, a, "piso_junta")
        x += 1.5
    for s in (-1, 1):
        d.caja(x0, x1, SUELO - 0.002, SUELO, s * (a - 0.35), s * (a - 0.32), "piso_junta")


def _muro(e, x_ini, x_fin, s, a, alto, ventanas):
    """Un tramo de pared con los huecos de sus ventanas recortados.

    Se parte en columnas: pared entera donde no hay ventana, y antepecho +
    dintel donde si la hay. `G.caja` solo sabe dibujar cajas, asi que la unica
    forma de tener un hueco es no dibujarlo."""
    if x_fin - x_ini < 1e-6:
        return
    dentro = sorted([v for v in ventanas if v["x1"] > x_ini and v["x0"] < x_fin],
                    key=lambda v: v["x0"])
    corte = x_ini
    for v in dentro:
        vx0, vx1 = max(v["x0"], x_ini), min(v["x1"], x_fin)
        e.caja(corte, vx0, 0.0, alto, s * a, s * (a + 0.08), "crema")      # jamba
        e.caja(vx0, vx1, 0.0, v["y0"], s * a, s * (a + 0.08), "crema")     # antepecho
        e.caja(vx0, vx1, v["y1"], alto, s * a, s * (a + 0.08), "crema")    # dintel
        corte = vx1
    e.caja(corte, x_fin, 0.0, alto, s * a, s * (a + 0.08), "crema")


def _paredes(e, d, x0, x1, a, alto=ALTO, alcobas=(), ventanas=()):
    """Paredes y techo de un tramo, al gusto de las referencias.

    Tres cosas hacen el look, y las tres son baratas:
      1. un CHAFLAN entre pared y techo, en vez de una esquina de 90 grados;
      2. los paneles de pared HUNDIDOS respecto a los montantes, con un tono mas
         oscuro en el hueco;
      3. el techo en dos niveles, con el nivel de arriba retranqueado y la tira
         de luz metida ahi dentro, no pegada al plano.

    `ventanas` son HUECOS DE VERDAD en la pared, cada uno un dict:
        {"lado": -1|1, "x0":, "x1":, "y0":, "y1":}
    No es un detalle menor: hasta ahora las ventanas eran un cristal pegado por
    fuera de una pared maciza, asi que no daban a ningun sitio -se veian desde
    fuera y desde dentro no se veia nada-. El muro se parte alrededor del hueco
    y `_ventana()` lo rellena con el cristal y su marco.

    `alcobas` son huecos abiertos en la pared, cada uno un dict:
        {"lado": -1|1, "x0":, "x1":, "prof":, "puerta": ancho o None}
    Sin esto una alcoba es un bloque macizo DETRAS de la pared -invisible y sin
    servir para nada-, que es como quedaron las literas al primer intento. Con
    `puerta` la pared no desaparece: queda un vano centrado con jambas y dintel,
    que es lo que hace de un hueco un CUARTO y no un nicho.
    """
    c = 0.32                      # tamaño del chaflan
    e.caja(x0, x1, alto, alto + 0.1, -a, a, "crema")                         # techo
    for s in (-1, 1):
        mias = sorted([h for h in alcobas if h["lado"] == s], key=lambda h: h["x0"])
        # Tramos de pared que SIGUEN existiendo, entre alcoba y alcoba.
        suyas = [v for v in ventanas if v["lado"] == s]
        corte = x0
        for h in mias:
            _muro(e, corte, h["x0"], s, a, alto, suyas)
            corte = h["x1"]
        _muro(e, corte, x1, s, a, alto, suyas)

        for h in mias:
            p = h["prof"]
            # `abierta`: un PASO, no una alcoba -sin fondo, da a otra sala
            # (la bodega). Conserva suelo, techo y costados.
            if not h.get("abierta"):
                e.caja(h["x0"], h["x1"], 0.0, alto, s * (a + p), s * (a + p + 0.08), "crema")   # fondo
            e.caja(h["x0"], h["x1"], 0.0, SUELO, s * a, s * (a + p), "piso")                # suelo
            e.caja(h["x0"], h["x1"], alto, alto + 0.1, s * a, s * (a + p), "crema")         # techo
            for (b0, b1) in ((h["x0"] - 0.08, h["x0"]), (h["x1"], h["x1"] + 0.08)):
                e.caja(b0, b1, 0.0, alto, s * a, s * (a + p), "crema")                      # costados
            if h.get("puerta"):
                # Mampara con vano: dos jambas y un dintel en el plano de la pared.
                cx = (h["x0"] + h["x1"]) * 0.5
                w = h["puerta"] * 0.5
                e.caja(h["x0"], cx - w, 0.0, alto, s * a, s * (a + 0.08), "crema")
                e.caja(cx + w, h["x1"], 0.0, alto, s * a, s * (a + 0.08), "crema")
                e.caja(cx - w, cx + w, 2.15, alto, s * a, s * (a + 0.08), "crema")
                _portal_lateral(d, cx, w, 2.15, s * (a + 0.04))

        # Chaflan: una tira en angulo cerrando la esquina pared-techo.
        d.hexa([(x0, alto - c, s * a), (x1, alto - c, s * a),
                (x1, alto, s * (a - c)), (x0, alto, s * (a - c)),
                (x0, alto - c + 0.07, s * (a - 0.07)), (x1, alto - c + 0.07, s * (a - 0.07)),
                (x1, alto - 0.07, s * (a - c + 0.07)), (x0, alto - 0.07, s * (a - c + 0.07))],
               "crema")
        # APERTURAS de este lado: los tramos de pared que de verdad estan
        # abiertos. Para una alcoba sin puerta es su ancho entero; para un
        # cuarto con puerta, solo el vano. Todo lo que se dibuje encima
        # -paneles, moldura, asidero- tiene que respetarlas, o se tapa por
        # delante lo que se acaba de abrir: es exactamente lo que le paso al
        # vano del aseo, que quedaba atravesable pero pintado de pared.
        aperturas = []
        for h in mias:
            if h.get("puerta"):
                cxh = (h["x0"] + h["x1"]) * 0.5
                aperturas.append((cxh - h["puerta"] * 0.5, cxh + h["puerta"] * 0.5))
            else:
                aperturas.append((h["x0"], h["x1"]))
        # Una ventana tambien es una apertura: el panelado y la moldura del
        # hombro la cruzarian por delante (el ventanal de la sala va de 1.05 a
        # 2.25 y la moldura esta a 1.28, justo en medio).
        for v in suyas:
            aperturas.append((v["x0"], v["x1"]))
        aperturas.sort()

        # Paneles hundidos entre montantes, de 1.5 en 1.5.
        x = math.ceil((x0 + 0.2) / 1.5) * 1.5
        while x < x1 - 0.5:
            if not any(x + 0.6 > p0 and x - 0.6 < p1 for (p0, p1) in aperturas):
                d.caja(x - 0.6, x + 0.6, 1.40, alto - c - 0.12, s * (a - 0.03), s * a, "crema_osc")
                d.caja(x - 0.6, x + 0.6, 1.40, 1.43, s * (a - 0.045), s * a, "bronce_osc")
                d.caja(x - 0.6, x + 0.6, alto - c - 0.15, alto - c - 0.12, s * (a - 0.045), s * a, "bronce_osc")
            x += 1.5
        # Moldura de bronce a la altura del hombro: es la linea que recorre
        # todas las referencias y la que le da escala humana al tubo. Se parte
        # en cada alcoba abierta, para enmarcarla en vez de cruzarla.
        tramos = []
        corte = x0
        for (p0, p1) in aperturas:
            tramos.append((corte, p0))
            corte = p1
        tramos.append((corte, x1))
        for (m0, m1) in tramos:
            # Zocalo alto: de la moldura para abajo, un tono mas oscuro. Se
            # dibuja sobre los MISMOS tramos que la moldura, asi que respeta
            # las aperturas sin tener que repetir el calculo.
            d.caja(m0, m1, 0.14, 1.28, s * (a - 0.02), s * a, "dado")
            d.caja(m0, m1, 1.28, 1.34, s * (a - 0.05), s * a, "bronce")
            d.caja(m0, m1, 0.0, 0.14, s * (a - 0.06), s * a, "bronce_osc")   # rodapie
        for h in mias:
            if h.get("puerta"):
                continue
            for b in (h["x0"], h["x1"]):
                d.caja(b - 0.05, b + 0.05, 0.0, alto - c, s * (a - 0.07), s * a, "bronce")
            d.caja(h["x0"], h["x1"], alto - c - 0.10, alto - c, s * (a - 0.07), s * a, "bronce")
    # Techo retranqueado con la tira de luz dentro del hueco.
    d.caja(x0 + 0.25, x1 - 0.25, alto - 0.14, alto - 0.10, -(a - c - 0.05), a - c - 0.05, "crema_osc")
    d.caja(x0 + 0.35, x1 - 0.35, alto - 0.13, alto - 0.115, -0.16, 0.16, "luz_calida")


def _portal_lateral(d, cx, semiancho, alto_vano, z):
    """Marco ovalado de un vano abierto en una pared LATERAL (z constante).

    Es el mismo lenguaje que `_portal` pero girado: en las referencias la puerta
    del baño tambien es un ovalo, no un rectangulo."""
    pasos = 22
    cy = alto_vano * 0.5
    for i in range(pasos):
        pts = []
        for j in (i, i + 1):
            t = 2.0 * math.pi * j / pasos
            cs, sn = math.cos(t), math.sin(t)
            fx = math.copysign(abs(cs) ** 0.5, cs)
            fy = math.copysign(abs(sn) ** 0.5, sn)
            pts.append((cx + semiancho * fx, cy + alto_vano * 0.5 * fy,
                        cx + (semiancho + 0.12) * fx, cy + (alto_vano * 0.5 + 0.12) * fy))
        (ax, ay, AX, AY), (bx, by, BX, BY) = pts
        d.hexa([(ax, ay, z - 0.09), (ax, ay, z + 0.09), (bx, by, z + 0.09), (bx, by, z - 0.09),
                (AX, AY, z - 0.09), (AX, AY, z + 0.09), (BX, BY, z + 0.09), (BX, BY, z - 0.09)],
               "bronce")


def _portal(d, x, a_int, alto_int, k="bronce", grosor=0.14, vuelo=0.10):
    """Marco OVALADO de un vano, hecho de barras cortas siguiendo el contorno.

    Los vanos redondeados son la firma de estos interiores -en las referencias
    no hay ni un marco rectangular-, y es lo que mas los separa de una caja. Va
    en la malla de decoracion: sobresale diez centimetros y hornearlo seria
    poner un tope invisible justo en el sitio por el que hay que pasar."""
    pasos = 28
    cy = alto_int * 0.5          # centro del vano, en altura

    def contorno(i, extra):
        """Punto i del contorno, opcionalmente engordado `extra` hacia afuera."""
        t = 2.0 * math.pi * i / pasos
        cs, sn = math.cos(t), math.sin(t)
        # Superelipse (n=4): recta en el centro de cada lado y redonda en las
        # esquinas. Un circulo puro dejaria el vano estrecho a la altura de los
        # hombros; un rectangulo no se parece a ninguna de las referencias.
        fz = math.copysign(abs(cs) ** 0.5, cs)
        fy = math.copysign(abs(sn) ** 0.5, sn)
        return (cy + (alto_int * 0.5 + extra) * fy, (a_int + extra) * fz)

    for i in range(pasos):
        y0, z0 = contorno(i, 0.0)
        y1, z1 = contorno(i + 1, 0.0)
        Y0, Z0 = contorno(i, grosor)
        Y1, Z1 = contorno(i + 1, grosor)
        d.hexa([(x - vuelo, y0, z0), (x + vuelo, y0, z0), (x + vuelo, y1, z1), (x - vuelo, y1, z1),
                (x - vuelo, Y0, Z0), (x + vuelo, Y0, Z0), (x + vuelo, Y1, Z1), (x - vuelo, Y1, Z1)], k)


def _ventana(e, d, v, a, parteluces=0, repisa=False):
    """Rellena un hueco de ventana: cristal, derrame, marco escalonado y repisa.

    `v` es el mismo dict que se le pasa a `_paredes` en `ventanas`, asi que el
    hueco y lo que lo rellena no pueden descuadrarse. `a` es la media anchura
    del tramo.

    El marco va ESCALONADO (dos retranqueos) y no como una pletina plana: en
    las referencias el grosor del marco es lo que da la sensacion de casco, y
    un rectangulo de 3 cm se lee como una pegatina. El cristal va en el casco
    -si no se atravesaria la ventana andando- y todo lo demas en decoracion."""
    s = v["lado"]
    x0, x1, y0, y1 = v["x0"], v["x1"], v["y0"], v["y1"]
    zi = s * a                 # cara interior de la pared
    ze = s * (a + 0.08)        # cara exterior

    # Cristal, en el plano exterior del hueco.
    e.caja(x0, x1, y0, y1, ze, ze - s * 0.025, "cristal")
    # Derrame: las cuatro caras del grosor del muro, ahora visibles.
    d.caja(x0, x1, y0, y0 + 0.02, zi, ze, "crema_osc")
    d.caja(x0, x1, y1 - 0.02, y1, zi, ze, "crema_osc")
    d.caja(x0, x0 + 0.02, y0, y1, zi, ze, "crema_osc")
    d.caja(x1 - 0.02, x1, y0, y1, zi, ze, "crema_osc")

    # Marco en dos escalones hacia el interior.
    for (paso, ancho, mat) in ((0.06, 0.20, "bronce"), (0.13, 0.11, "bronce_osc")):
        z_a, z_b = zi - s * paso, zi - s * (paso - 0.055)
        d.caja(x0 - ancho, x1 + ancho, y1, y1 + ancho, z_a, z_b, mat)
        d.caja(x0 - ancho, x1 + ancho, y0 - ancho, y0, z_a, z_b, mat)
        d.caja(x0 - ancho, x0, y0 - ancho, y1 + ancho, z_a, z_b, mat)
        d.caja(x1, x1 + ancho, y0 - ancho, y1 + ancho, z_a, z_b, mat)

    # Parteluces: divide el hueco en paños, como el ventanal de la referencia 1.
    for k in range(1, parteluces + 1):
        cx = x0 + (x1 - x0) * k / (parteluces + 1)
        d.caja(cx - 0.045, cx + 0.045, y0, y1, zi - s * 0.09, ze, "bronce")

    # Remaches en las esquinas, como el ojo de buey de la referencia 2.
    for cx in (x0 - 0.10, x1 + 0.10):
        for cy in (y0 - 0.10, y1 + 0.10):
            d.cil(cx, cy - 0.035, zi - s * 0.16, 0.038, 0.038, 0.07, "bronce_osc", lados=8)

    if repisa:
        # Repisa bajo la ventana: es lo que invita a apoyarse a mirar fuera, y
        # donde caben las tazas y los trastos que hacen que parezca habitado.
        d.caja(x0 - 0.22, x1 + 0.22, y0 - 0.26, y0 - 0.20, zi - s * 0.30, zi + s * 0.02, "crema")
        d.caja(x0 - 0.22, x1 + 0.22, y0 - 0.29, y0 - 0.26, zi - s * 0.30, zi + s * 0.02, "bronce_osc")
        for cx in (x0 + 0.3, (x0 + x1) * 0.5, x1 - 0.3):
            d.caja(cx - 0.05, cx + 0.05, y0 - 0.50, y0 - 0.29, zi - s * 0.22, zi - s * 0.12, "bronce")


def _aseo(e, d, h, a):
    """El aseo de a bordo (referencia 2: ducha, inodoro, lavabo y ojo de buey).

    Va dentro de la alcoba que abre `_paredes`, o sea en el hueco que queda
    entre la pared del pasillo (z = a) y el fondo (z = a + prof). Se modela en
    coordenadas absolutas para poder mover la alcoba sin recolocar nada a mano.
    """
    z0 = a                  # plano de la mampara, hacia el pasillo
    z1 = a + h["prof"]      # fondo
    x0, x1 = h["x0"], h["x1"]

    # Ducha en una esquina, con su plato hundido y la mampara curva.
    e.caja(x0 + 0.06, x0 + 0.86, 0.0, SUELO + 0.02, z1 - 0.86, z1 - 0.06, "metal_cl")
    d.caja(x0 + 0.10, x0 + 0.82, SUELO + 0.02, SUELO + 0.03, z1 - 0.82, z1 - 0.10, "bronce_osc")
    e.caja(x0 + 0.86, x0 + 0.92, 0.0, 2.05, z1 - 0.86, z1 - 0.06, "cristal")
    e.caja(x0 + 0.06, x0 + 0.92, 0.0, 2.05, z1 - 0.92, z1 - 0.86, "cristal")
    d.caja(x0 + 0.84, x0 + 0.94, 0.0, 2.05, z1 - 0.94, z1 - 0.04, "bronce")     # perfil
    d.caja(x0 + 0.06, x0 + 0.94, 2.03, 2.09, z1 - 0.94, z1 - 0.04, "bronce")
    d.tubo((x0 + 0.20, 1.95, z1 - 0.20), (x0 + 0.20, 1.72, z1 - 0.20), 0.028, 0.028, "bronce", lados=8)
    d.cil(x0 + 0.20, 1.60, z1 - 0.20, 0.075, 0.075, 0.10, "bronce", lados=10)   # alcachofa
    d.caja(x0 + 0.12, x0 + 0.28, 1.05, 1.35, z1 - 0.16, z1 - 0.08, "bronce")    # grifo

    # Inodoro contra el fondo, a la derecha de la ducha.
    cx = x0 + 1.15
    e.caja(cx - 0.20, cx + 0.20, 0.0, 0.40, z1 - 0.58, z1 - 0.16, "crema")
    d.caja(cx - 0.24, cx + 0.24, 0.38, 0.44, z1 - 0.62, z1 - 0.12, "crema")
    e.caja(cx - 0.17, cx + 0.17, 0.44, 0.78, z1 - 0.26, z1 - 0.08, "crema")     # cisterna
    d.caja(cx - 0.06, cx + 0.06, 0.66, 0.72, z1 - 0.28, z1 - 0.26, "bronce")

    # Ojo de buey REDONDO sobre el inodoro, la firma de la referencia. Va en el
    # fondo y no en el costado: es la unica pared del aseo que da al exterior.
    d.cil(cx, 1.55, z1 - 0.02, 0.29, 0.29, 0.06, "bronce", lados=18)
    d.cil(cx, 1.55, z1 - 0.04, 0.22, 0.22, 0.04, "negro", lados=18)
    for k in range(8):
        ang = 2.0 * math.pi * k / 8
        d.cil(cx + 0.255 * math.cos(ang), 1.55 + 0.255 * math.sin(ang), z1 - 0.055,
              0.022, 0.022, 0.05, "bronce_osc", lados=6)

    # Lavabo en la pared LATERAL (x1), no en el fondo: en el fondo se pisaba
    # con el inodoro y el ojo de buey, y en 2 x 1,7 metros no caben los tres.
    e.caja(x1 - 0.58, x1 - 0.04, 0.0, 0.86, z0 + 0.35, z0 + 1.05, "crema")
    d.caja(x1 - 0.62, x1 - 0.02, 0.86, 0.92, z0 + 0.31, z0 + 1.09, "crema_osc")
    d.caja(x1 - 0.50, x1 - 0.14, 0.88, 0.91, z0 + 0.46, z0 + 0.94, "metal_cl")  # seno
    d.tubo((x1 - 0.14, 0.92, z0 + 0.70), (x1 - 0.14, 1.16, z0 + 0.70), 0.022, 0.022, "bronce", lados=8)
    d.tubo((x1 - 0.14, 1.16, z0 + 0.70), (x1 - 0.30, 1.12, z0 + 0.70), 0.022, 0.022, "bronce", lados=8)
    d.caja(x1 - 0.05, x1 - 0.03, 1.28, 1.92, z0 + 0.36, z0 + 1.04, "metal_cl")  # espejo
    d.caja(x1 - 0.045, x1 - 0.035, 1.24, 1.96, z0 + 0.32, z0 + 1.08, "bronce")
    d.caja(x1 - 0.06, x1 - 0.02, 2.02, 2.06, z0 + 0.40, z0 + 1.00, "luz_suave") # luz del espejo

    # Panel de indicadores junto a la puerta y luz de techo.
    d.caja(x1 - 0.30, x1 - 0.08, 1.45, 1.80, z0 + 0.02, z0 + 0.05, "bronce_osc")
    for k in range(3):
        d.caja(x1 - 0.26, x1 - 0.12, 1.50 + k * 0.10, 1.56 + k * 0.10, z0 + 0.05, z0 + 0.06,
               ("verde" if k == 0 else "ambar" if k == 1 else "rojo"))
    d.caja(x0 + 0.3, x1 - 0.3, ALTO - 0.13, ALTO - 0.115, z0 + 0.35, z1 - 0.35, "luz_calida")
    # Suelo del aseo: plancha propia, con su junta, para que se lea otro cuarto.
    d.caja(x0 + 0.06, x1 - 0.06, SUELO - 0.002, SUELO, z0 + 0.06, z1 - 0.06, "piso_junta")


# ------------------------------------------------------------------- tramos
def vestibulo(e, d):
    """La esclusa de entrada. Puerta (hueco) en x=0 mirando a -x; pasa al pasillo en x=3."""
    a = ANCHO_PASILLO / 2.0 + 0.4
    _piso(e, d, 0.0, 3.0, a)
    _paredes(e, d, 0.0, 3.0, a)
    # Marco de la escotilla: el portal mas grueso de la nave, se ve desde fuera.
    _portal(d, 0.0, a - 0.05, ALTO - 0.15, "bronce", grosor=0.22, vuelo=0.16)
    d.caja(-0.02, 0.02, ALTO - 0.55, ALTO - 0.45, -a + 0.25, a - 0.25, "luz_suave")
    # Franjas de peligro en el umbral: lo unico que se conserva tal cual del
    # modelo viejo, porque dice "aqui se acaba la nave" mejor que ningun cartel.
    for k in range(6):
        z0 = -a + k * (2 * a) / 6
        if k % 2 == 0:
            d.caja(0.1, 0.6, SUELO, SUELO + 0.004, z0, z0 + (2 * a) / 6, "amarillo")
    # HOJA DE LA ESCOTILLA, abierta contra la pared. Es lo que convierte el
    # vano en una esclusa: sin hoja, la entrada de la nave es un agujero con
    # moldura. Va abierta y pegada al mamparo para no estorbar el paso.
    hz = a - 0.06
    hy0, hy1 = 0.10, ALTO - 0.30
    d.caja(0.16, 0.30, hy0, hy1, hz - 1.12, hz, "crema")
    # Canto de la hoja: un marco de bronce por todo el perimetro. Sin el, la
    # hoja se lee como una tabla apoyada y no como una pieza de casco de 14 cm.
    d.caja(0.14, 0.32, hy0, hy0 + 0.06, hz - 1.14, hz + 0.02, "bronce")
    d.caja(0.14, 0.32, hy1 - 0.06, hy1, hz - 1.14, hz + 0.02, "bronce")
    d.caja(0.14, 0.32, hy0, hy1, hz - 1.14, hz - 1.08, "bronce")
    d.caja(0.14, 0.32, hy0, hy1, hz - 0.04, hz + 0.02, "bronce")
    # Nervios de refuerzo en la cara interior, como en una puerta estanca.
    for yy in (0.75, 1.45, 2.15):
        d.caja(0.30, 0.34, yy, yy + 0.07, hz - 1.06, hz - 0.08, "bronce_osc")
    d.caja(0.30, 0.34, hy0 + 0.10, hy1 - 0.10, hz - 0.62, hz - 0.54, "bronce_osc")
    # Ojo de buey en la propia hoja (referencia 2: la puerta lleva el suyo).
    d.cil(0.23, 1.72, hz - 0.58, 0.20, 0.20, 0.20, "bronce", lados=16)
    d.cil(0.23, 1.72, hz - 0.58, 0.145, 0.145, 0.21, "negro", lados=16)
    for k in range(6):
        ang = 2.0 * math.pi * k / 6
        d.cil(0.23 + 0.175 * math.cos(ang), 1.72 + 0.175 * math.sin(ang), hz - 0.69,
              0.018, 0.018, 0.04, "bronce_osc", lados=6)
    d.caja(0.13, 0.16, 0.14, ALTO - 0.34, hz - 1.08, hz - 0.04, "bronce_osc")   # junta de presion
    for k in range(4):                                                          # trincas
        yy = 0.40 + k * 0.62
        d.caja(0.10, 0.36, yy, yy + 0.09, hz - 1.16, hz - 1.06, "bronce")
        d.cil(0.23, yy - 0.04, hz - 1.11, 0.045, 0.045, 0.18, "bronce_osc", lados=8)
    d.tubo((0.31, 1.05, hz - 0.30), (0.31, 1.45, hz - 0.30), 0.03, 0.03, "bronce", lados=8)  # manilla

    # Panel de control junto a la puerta, empotrado en el hueco de un panel.
    d.caja(1.0, 1.62, 0.95, 1.55, -a + 0.02, -a + 0.09, "bronce_osc")
    d.caja(1.06, 1.56, 1.01, 1.49, -a + 0.09, -a + 0.10, "cian")
    d.caja(1.06, 1.56, 1.36, 1.44, -a + 0.10, -a + 0.11, "luz_suave")
    # Manometros junto al panel: en las referencias la pared de una esclusa
    # siempre tiene esferas y palancas, no solo pantallas.
    for k, yy in enumerate((1.50, 1.18, 0.86)):
        d.cil(0.66, yy, -a + 0.05, 0.085, 0.085, 0.05, "bronce", lados=14)
        d.cil(0.66, yy, -a + 0.09, 0.066, 0.066, 0.02, "negro", lados=14)
        d.caja(0.63, 0.69, yy + 0.01, yy + 0.06, -a + 0.10, -a + 0.11,
               "verde" if k == 0 else "ambar")
    d.caja(0.55, 0.78, 0.60, 0.70, -a + 0.03, -a + 0.07, "bronce_osc")
    d.tubo((0.665, 0.65, -a + 0.07), (0.665, 0.52, -a + 0.20), 0.022, 0.022, "bronce", lados=8)  # palanca

    # Armarios de equipo a un lado (referencia: las taquillas del camarote).
    for i in range(3):
        y0 = 0.16 + i * 0.86
        e.caja(1.9, 2.75, y0, y0 + 0.80, a - 0.55, a, "crema")
        d.caja(1.92, 2.73, y0 + 0.02, y0 + 0.78, a - 0.57, a - 0.55, "crema_osc")
        d.caja(2.26, 2.40, y0 + 0.30, y0 + 0.48, a - 0.60, a - 0.57, "bronce")
        d.caja(1.94, 2.24, y0 + 0.62, y0 + 0.70, a - 0.585, a - 0.57, "bronce_osc")  # etiqueta
    # Traje colgado en el hueco entre taquillas y mamparo: utileria que dice
    # que aqui alguien se cambia antes de salir.
    d.caja(1.28, 1.72, 1.05, 2.05, a - 0.34, a - 0.10, "acolchado")
    d.caja(1.30, 1.70, 2.05, 2.16, a - 0.30, a - 0.14, "bronce_osc")
    d.tubo((1.15, 2.18, a - 0.22), (1.85, 2.18, a - 0.22), 0.022, 0.022, "bronce", lados=8)
    d.caja(1.34, 1.66, 0.86, 1.05, a - 0.30, a - 0.14, "crema_osc")

    # Banco acolchado enfrente, con luz rasante debajo y botas.
    e.caja(1.7, 2.75, 0.42, 0.50, -(a - 0.52), -a, "acolchado")
    e.caja(1.75, 2.70, 0.0, 0.42, -(a - 0.48), -(a - 0.08), "crema")
    d.caja(1.7, 2.75, 0.50, 0.56, -(a - 0.50), -(a - 0.06), "acolchado")
    d.caja(1.78, 2.67, 0.40, 0.42, -(a - 0.46), -(a - 0.10), "luz_suave")
    for (bx, bz) in ((1.86, 0.10), (2.06, 0.10)):
        d.caja(bx, bx + 0.16, SUELO, SUELO + 0.11, -(a - 0.44 + bz), -(a - 0.26 + bz), "bronce_osc")
        d.caja(bx, bx + 0.16, SUELO + 0.11, SUELO + 0.30, -(a - 0.40 + bz), -(a - 0.28 + bz), "bronce_osc")

    # Armarios altos sobre el banco: en una nave no se desaprovecha el techo.
    e.caja(1.7, 2.80, 1.95, 2.55, -(a - 0.52), -a, "crema")
    d.caja(1.72, 2.78, 1.97, 2.53, -(a - 0.545), -(a - 0.52), "crema_osc")
    for bx in (1.95, 2.50):
        d.caja(bx - 0.12, bx + 0.12, 2.16, 2.26, -(a - 0.57), -(a - 0.545), "bronce")
    d.caja(1.72, 2.78, 1.88, 1.94, -(a - 0.50), -(a - 0.06), "luz_suave")

    # Rejilla en el umbral: es donde se pisa al entrar con las botas sucias.
    d.caja(0.72, 1.32, SUELO, SUELO + 0.012, -a + 0.22, a - 0.22, "bronce_osc")
    for k in range(9):
        zz = -a + 0.28 + k * 0.30
        d.caja(0.75, 1.29, SUELO + 0.012, SUELO + 0.02, zz, zz + 0.19, "bronce")
    # Puerta hacia el pasillo, mas estrecho: sin esto queda un escalon de 0.4
    # en cada pared justo en x=3, que bloquea el paso. Tabique fino -ver el
    # comentario grande junto a GROSOR_PASO en sala_comun()-, no un tunel.
    GROSOR_PASO = 0.10
    for s in (-1, 1):
        e.caja(3.0 - GROSOR_PASO, 3.0, 0.0, ALTO, s * ANCHO_PASILLO / 2.0, s * a, "crema")
        _columna_esquina(d, 3.0, s * ANCHO_PASILLO / 2.0, ALTO)
    _portal(d, 3.0 - GROSOR_PASO * 0.5, ANCHO_PASILLO / 2.0, ALTO - 0.2)


def pasillo(e, d):
    a = ANCHO_PASILLO / 2.0
    _piso(e, d, 3.0, 10.0, a)
    # Dos alcobas enfrentadas: las literas abiertas a un lado y el aseo cerrado
    # al otro. El aseo lleva `puerta`, asi que conserva su mampara con un vano
    # ovalado -es un cuarto, no un nicho-.
    ASEO = {"lado": 1, "x0": 3.5, "x1": 5.5, "prof": 1.7, "puerta": 0.95}
    OJO = {"lado": 1, "x0": 6.2, "x1": 7.0, "y0": 1.45, "y1": 2.05}
    # El paso a la BODEGA (bodegas.json: carga.pasoInterno), al fondo del
    # pasillo por el lado de las literas.
    PASO_BODEGA = {"lado": -1, "x0": 8.4, "x1": 9.6, "prof": 1.1, "abierta": True}
    _paredes(e, d, 3.0, 10.0, a,
             alcobas=({"lado": -1, "x0": 5.6, "x1": 7.6, "prof": 0.9}, ASEO, PASO_BODEGA),
             ventanas=(OJO,))
    _aseo(e, d, ASEO, a)
    _ventana(e, d, OJO, a)
    # Jambas del vano del aseo: la MISMA esquina concava que los umbrales
    # entre salas -aca giradita 90 grados, la pared termina de golpe en una
    # jamba en vez de en un cambio de ancho-, y es la que se atasca incluso
    # en el origen (ver _columna_esquina).
    _cx_aseo = (ASEO["x0"] + ASEO["x1"]) * 0.5
    _w_aseo = ASEO["puerta"] * 0.5
    _columna_esquina(d, _cx_aseo - _w_aseo, a, ALTO)
    _columna_esquina(d, _cx_aseo + _w_aseo, a, ALTO)
    # Alfombra de pasillo: en las referencias es lo que quita el aire de tubo
    # industrial y dice que aqui vive alguien.
    d.caja(3.3, 9.7, SUELO, SUELO + 0.012, -0.62, 0.62, "alfombra")
    # Nervios estructurales cada 1.5: solo un ARCO pegado al techo -NUNCA toda
    # la seccion: una caja de pared a pared y de suelo a techo cierra el pasillo
    # por completo y no se puede caminar por el (ya paso una vez).
    x = 4.0
    while x < 9.6:
        d.caja(x - 0.06, x + 0.06, ALTO - 0.45, ALTO, -a - 0.02, a + 0.02, "bronce_osc")
        x += 1.5
    # Tuberia vista a lo largo del techo, a un lado: puro lenguaje de nave.
    for (yy, k) in ((ALTO - 0.22, "bronce"), (ALTO - 0.34, "bronce_osc")):
        d.tubo((3.1, yy, a - 0.14), (9.9, yy, a - 0.14), 0.045, 0.045, k, lados=8)
    d.tubo((3.1, ALTO - 0.28, -(a - 0.12)), (9.9, ALTO - 0.28, -(a - 0.12)), 0.06, 0.06, "bronce_osc", lados=8)
    # Rejillas de ventilacion en el techo: en las referencias el techo nunca
    # esta liso, y son lo que mas barato lo rompe.
    for x in (4.3, 7.0, 9.1):
        d.caja(x - 0.32, x + 0.32, ALTO - 0.045, ALTO - 0.01, -0.40, 0.40, "bronce_osc")
        for k in range(7):
            zz = -0.34 + k * 0.10
            d.caja(x - 0.28, x + 0.28, ALTO - 0.05, ALTO - 0.045, zz, zz + 0.055, "negro")
    # Asidero continuo a la altura de la mano, en el lado sin alcobas.
    # Partido en el vano del aseo (x 4.025..4.975): un asidero que cruza una
    # puerta se lee como una barrera.
    d.tubo((3.4, 1.05, a - 0.10), (3.95, 1.05, a - 0.10), 0.028, 0.028, "bronce", lados=8)
    d.tubo((5.05, 1.05, a - 0.10), (9.6, 1.05, a - 0.10), 0.028, 0.028, "bronce", lados=8)
    for x in (3.6, 5.4, 7.2, 9.4):
        d.caja(x - 0.03, x + 0.03, 1.05, 1.05, a - 0.10, a - 0.02, "bronce")
        d.cil(x, 0.99, a - 0.06, 0.035, 0.035, 0.12, "bronce", lados=8)
    # Extintor y panel de emergencia: utileria que da escala y dice "nave".
    d.cil(8.6, 0.42, -(a - 0.14), 0.075, 0.075, 0.46, "rojo", lados=12)
    d.cil(8.6, 0.88, -(a - 0.14), 0.045, 0.045, 0.10, "bronce_osc", lados=10)
    d.caja(8.42, 8.78, 0.30, 0.34, -(a - 0.02), -(a - 0.20), "bronce_osc")
    d.caja(9.0, 9.45, 1.42, 1.86, -(a - 0.01), -(a - 0.04), "bronce_osc")
    d.caja(9.05, 9.40, 1.47, 1.81, -(a - 0.015), -(a - 0.02), "ambar")

    # LITERAS, empotradas en la pared -z (referencia del camarote). Van en el
    # casco: una litera por la que se atraviesa no es una litera.
    x0, x1 = 5.6, 7.6   # la alcoba la abre `_paredes` con `hueco`
    for i, (y0, y1) in enumerate(((0.42, 0.62), (1.52, 1.72))):
        e.caja(x0 + 0.08, x1 - 0.08, y0, y1, -(a + 0.82), -(a - 0.02), "acolchado")
        d.caja(x0 + 0.08, x1 - 0.08, y1, y1 + 0.10, -(a + 0.78), -(a - 0.06), "acolchado")
        d.caja(x0 + 0.14, x0 + 0.62, y1 + 0.02, y1 + 0.18, -(a + 0.70), -(a - 0.14), "cojin")
        d.caja(x0 + 0.04, x1 - 0.04, y0 - 0.10, y0, -(a + 0.84), -(a - 0.02), "bronce_osc")
        # Lamparita de lectura en el fondo de cada litera.
        d.caja(x1 - 0.42, x1 - 0.22, y1 + 0.26, y1 + 0.32, -(a + 0.80), -(a + 0.72), "luz_suave")
        # Manta doblada a los pies: una cama hecha con una sola almohada se
        # lee a "modelo de mueble", no a "aqui duerme alguien". Base ancha
        # -casi todo el fondo del colchon- con un pliegue mas chico encima,
        # en vez de escalones que desde el pasillo se leen como una
        # escalerilla de mueble.
        mx0, mx1 = x1 - 0.62, x1 - 0.16
        d.caja(mx0, mx1, y1 + 0.02, y1 + 0.11, -(a + 0.76), -(a - 0.08), "cojin")
        d.caja(mx0 + 0.05, mx1 - 0.12, y1 + 0.11, y1 + 0.18, -(a + 0.64), -(a - 0.22), "cojin")
        # Cortinilla de privacidad: una barra corrida por delante del hueco y
        # la tela recogida a un lado -en las referencias de camarote nunca es
        # un cubiculo del todo abierto-. Solo en la litera de abajo, que es
        # la que de verdad da a la vista desde el pasillo.
        if i == 0:
            d.tubo((x0 + 0.02, y1 + 0.14, -(a - 0.04)), (x1 - 0.02, y1 + 0.14, -(a - 0.04)),
                   0.014, 0.014, "bronce", lados=8)
            for k in range(5):
                cx = x0 + 0.10 + k * 0.06
                d.caja(cx, cx + 0.03, y0 - 0.06, y1 + 0.12, -(a - 0.05), -(a - 0.03), "acolchado")
    # Escalerilla para la litera de arriba.
    for i in range(4):
        d.caja(x1 - 0.30, x1 - 0.10, 0.45 + i * 0.30, 0.50 + i * 0.30, -(a - 0.02), -(a - 0.10), "bronce")
    # Cubby personal al pie de las literas: una caja de tela con la tapa
    # entreabierta, donde vive lo que no cabe en la litera. Trastos sueltos
    # sobre un mueble es la diferencia entre un decorado y un camarote.
    d.caja(x0 + 0.10, x0 + 0.62, 0.0, 0.30, -(a + 0.30), -(a - 0.10), "acolchado")
    d.caja(x0 + 0.12, x0 + 0.60, 0.28, 0.34, -(a + 0.28), -(a - 0.14), "acolchado")
    d.caja(x0 + 0.20, x0 + 0.52, 0.30, 0.38, -(a + 0.24), -(a - 0.18), "crema")
    # Ganchos con ropa colgada en el costado libre de la alcoba.
    d.tubo((x0 - 0.02, 1.95, -(a - 0.18)), (x0 - 0.02, 1.95, -(a - 0.62)), 0.016, 0.016, "bronce", lados=8)
    d.caja(x0 - 0.15, x0 - 0.01, 1.42, 1.90, -(a - 0.52), -(a - 0.22), "acolchado")
    d.caja(x0 - 0.15, x0 - 0.03, 1.90, 1.94, -(a - 0.44), -(a - 0.30), "bronce_osc")   # percha


def sala_comun(e, d):
    """Sala comun ensanchada: sofa acolchado, mesa baja, ventanal y taquillas."""
    a = 3.0
    _piso(e, d, 10.0, 16.0, a)
    VENTANAL = {"lado": 1, "x0": 11.5, "x1": 14.5, "y0": 1.05, "y1": 2.25}
    _paredes(e, d, 10.0, 16.0, a, ventanas=(VENTANAL,))
    # Embudos de entrada y salida (el pasillo es de 2.4 y la sala de 6.0).
    # Puertas ENTRE salas: un tabique fino (GROSOR_PASO, el mismo orden de
    # magnitud que cualquier otra pared de la nave), no un tunel de 60 cm.
    #
    # La primera version llenaba TODO el hueco entre el ancho del pasillo y
    # el de la sala con un bloque solido de x 10.0 a 10.6 (o 15.4 a 16.0):
    # medio metro de pared solo para absorber el salto de ancho. Al lado de
    # la mampara del aseo -8 cm, con su vano ovalado igual de grande- se veia
    # como cruzar un bunker. El salto de ancho no necesita ese espesor: una
    # plancha fina puede unir un ancho con otro igual que una mas gruesa,
    # solo que sin fingir ser un tunel.
    GROSOR_PASO = 0.10
    for s in (-1, 1):
        e.caja(10.0, 10.0 + GROSOR_PASO, 0.0, ALTO, s * ANCHO_PASILLO / 2.0, s * a, "crema")
        e.caja(16.0 - GROSOR_PASO, 16.0, 0.0, ALTO, s * ANCHO_PASILLO / 2.0, s * a, "crema")
        _columna_esquina(d, 10.0, s * ANCHO_PASILLO / 2.0, ALTO)
        _columna_esquina(d, 16.0, s * ANCHO_PASILLO / 2.0, ALTO)
    _portal(d, 10.0 + GROSOR_PASO * 0.5, ANCHO_PASILLO / 2.0, ALTO - 0.2)
    _portal(d, 16.0 - GROSOR_PASO * 0.5, ANCHO_PASILLO / 2.0, ALTO - 0.2)
    d.caja(11.0, 15.0, SUELO, SUELO + 0.012, -1.9, 1.9, "alfombra")

    # SOFA en L contra la pared -z, el corazon de la referencia principal.
    # Asiento y respaldo van en el casco; los cojines sueltos, en decoracion.
    sx0, sx1 = 11.2, 14.6
    e.caja(sx0, sx1, 0.36, 0.52, -(a - 0.92), -(a - 0.06), "acolchado")       # asiento
    e.caja(sx0, sx1, 0.0, 0.36, -(a - 0.86), -(a - 0.10), "crema")            # base
    e.caja(sx0, sx1, 0.52, 1.10, -(a - 0.24), -(a - 0.06), "acolchado")       # respaldo
    e.caja(sx1, sx1 + 0.9, 0.36, 0.52, -(a - 0.92), -(a - 0.06), "acolchado")  # el brazo de la L
    e.caja(sx1, sx1 + 0.9, 0.0, 0.36, -(a - 0.86), -(a - 0.10), "crema")
    # El brazo de la L no tenia respaldo y se leia como una repisa. Lo lleva en
    # su costado (+x), que es el que da a la pared de popa.
    e.caja(sx1 + 0.72, sx1 + 0.90, 0.52, 1.10, -(a - 0.92), -(a - 0.06), "acolchado")
    d.caja(sx1 + 0.70, sx1 + 0.92, 1.10, 1.17, -(a - 0.94), -(a - 0.04), "acolchado")
    # Manta doblada sobre el brazo: una sola pieza de tela suelta y el sofa
    # deja de parecer de catalogo.
    d.caja(sx1 + 0.06, sx1 + 0.52, 0.52, 0.60, -(a - 0.80), -(a - 0.14), "cojin")
    d.caja(sx1 + 0.10, sx1 + 0.48, 0.60, 0.66, -(a - 0.76), -(a - 0.18), "cojin")
    # Lampara de pie en el rincon, junto al brazo.
    d.cil(sx1 + 1.12, SUELO, -(a - 0.34), 0.14, 0.12, 0.03, "bronce_osc", lados=12)
    d.tubo((sx1 + 1.12, SUELO, -(a - 0.34)), (sx1 + 1.12, 1.46, -(a - 0.34)), 0.022, 0.022, "bronce", lados=8)
    d.cil(sx1 + 1.12, 1.46, -(a - 0.34), 0.14, 0.20, 0.26, "crema", lados=14)
    d.cil(sx1 + 1.12, 1.44, -(a - 0.34), 0.11, 0.11, 0.04, "luz_suave", lados=12)
    for i in range(4):                                                        # almohadones del asiento
        x = sx0 + 0.1 + i * 0.85
        d.caja(x, x + 0.78, 0.52, 0.60, -(a - 0.88), -(a - 0.26), "acolchado")
    for x in (11.6, 12.9, 14.0):                                              # cojines de adorno
        d.caja(x, x + 0.46, 0.58, 0.96, -(a - 0.40), -(a - 0.22), "cojin")
    d.caja(sx0 - 0.04, sx1 + 0.94, 0.30, 0.38, -(a - 0.94), -(a - 0.04), "bronce_osc")

    # Mesa baja delante del sofa.
    e.caja(12.1, 13.9, 0.40, 0.46, -1.95, -1.05, "madera")
    e.caja(12.4, 13.6, 0.0, 0.40, -1.80, -1.20, "bronce_osc")
    d.caja(12.6, 13.4, 0.46, 0.49, -1.70, -1.30, "luz_suave")                 # tablero luminoso

    # VENTANAL en la pared +z, el foco de luz de la sala. Tres paños, marco
    # escalonado y repisa para apoyarse a mirar fuera.
    _ventana(e, d, VENTANAL, a, parteluces=2, repisa=True)
    # Trastos en la repisa: es lo que separa un modelo de un sitio habitado.
    d.cil(11.95, 0.79, a - 0.16, 0.045, 0.05, 0.11, "crema", lados=10)        # taza
    d.tubo((12.02, 0.85, a - 0.16), (12.08, 0.83, a - 0.16), 0.012, 0.012, "crema", lados=6)
    d.caja(12.6, 12.92, 0.79, 0.83, a - 0.22, a - 0.10, "madera")             # libro tumbado
    d.caja(12.62, 12.90, 0.83, 0.86, a - 0.21, a - 0.11, "crema")
    d.cil(13.9, 0.79, a - 0.17, 0.085, 0.075, 0.14, "bronce_osc", lados=10)   # maceta
    d.esfera(13.9, 0.98, a - 0.17, 0.13, "planta", lados=8, anillos=5, achat=0.8)
    # Pantallas al lado del ventanal (referencia: los monitores del salon).
    d.caja(14.8, 15.3, 1.40, 1.92, a - 0.04, a - 0.01, "negro")
    d.caja(14.84, 15.26, 1.44, 1.88, a - 0.05, a - 0.04, "cian")
    d.caja(10.7, 11.2, 1.40, 1.92, a - 0.04, a - 0.01, "negro")
    d.caja(10.74, 11.16, 1.44, 1.88, a - 0.05, a - 0.04, "ambar")

    # Taquillas de carga contra la pared +z, hacia popa.
    #
    # El casco de estas taquillas y del rincon de cocina llega HASTA LA PARED
    # (a, no a - 0.04): un hueco de 4 cm entre dos solidos separados parece
    # inofensivo a la vista pero es mas estrecho que el radio de la capsula,
    # y ahi el jugador puede quedar prensado -is_on_floor() parpadeando,
    # move_and_slide() reventando cada fotograma- en vez de simplemente
    # rebotar (medido en banco: interior_caida_diag.gd se colgaba en el caso
    # lejos+inclinado, atascado en la esquina de la cocina, x=11.03). A ras
    # de pared no hay hueco que colar: la moldura y los paneles decorativos
    # -que si se quedan a a-0.04- son los que dan el reves visible.
    for i in range(3):
        y0 = 0.14 + i * 0.84
        e.caja(14.9, 15.9, y0, y0 + 0.78, a - 0.62, a, "crema")
        d.caja(14.92, 15.88, y0 + 0.02, y0 + 0.76, a - 0.64, a - 0.62, "crema_osc")
        d.caja(15.30, 15.50, y0 + 0.28, y0 + 0.46, a - 0.67, a - 0.64, "bronce")
    # Rincon de cocina (referencia 4): encimera, fregadero y armario alto.
    e.caja(10.6, 12.0, 0.0, 0.88, -(a - 0.62), -a, "crema")
    d.caja(10.6, 12.0, 0.88, 0.94, -(a - 0.66), -(a - 0.02), "bronce_osc")
    d.caja(11.0, 11.6, 0.90, 0.93, -(a - 0.50), -(a - 0.18), "metal_cl")
    e.caja(10.6, 12.0, 1.70, 2.40, -(a - 0.46), -a, "crema")
    d.caja(10.65, 11.95, 1.74, 2.36, -(a - 0.50), -(a - 0.46), "crema_osc")
    d.caja(10.7, 12.0, 1.60, 1.68, -(a - 0.46), -(a - 0.10), "luz_suave")     # luz bajo el armario
    # Estantes abiertos sobre la encimera, con trastos: es lo que dice que
    # alguien cocina aqui, y lo que la referencia 4 tiene sobre el fregadero.
    for i, y0 in enumerate((1.02, 1.36)):
        d.caja(10.65, 11.95, y0, y0 + 0.045, -(a - 0.52), -(a - 0.06), "crema")
        d.caja(10.65, 11.95, y0 - 0.03, y0, -(a - 0.52), -(a - 0.50), "bronce_osc")
        for k in range(4):
            xx = 10.74 + k * 0.30
            alt = 0.14 + 0.05 * ((k + i) % 3)
            d.cil(xx + 0.09, y0 + 0.045, -(a - 0.30), 0.065, 0.06, alt,
                  "bronce_osc" if (k + i) % 2 else "crema_osc", lados=10)
    # Taburetes en el pico de la encimera: dos sitios donde sentarse a comer
    # sin ocupar el sofa.
    for zz in (-(a - 0.98), -(a - 1.50)):
        e.cil(11.55, SUELO, zz, 0.19, 0.17, 0.62, "crema", lados=12)
        d.cil(11.55, 0.70, zz, 0.21, 0.21, 0.05, "acolchado", lados=12)
        d.cil(11.55, 0.16, zz, 0.21, 0.21, 0.025, "bronce", lados=12)

    # Armarios altos sobre las taquillas de popa, con su luz de cortesia.
    e.caja(14.9, 15.9, 1.85, 2.45, a - 0.50, a, "crema")
    d.caja(14.92, 15.88, 1.87, 2.43, a - 0.525, a - 0.50, "crema_osc")
    for xx in (15.15, 15.65):
        d.caja(xx - 0.12, xx + 0.12, 2.06, 2.16, a - 0.55, a - 0.525, "bronce")
    d.caja(14.92, 15.88, 1.78, 1.84, a - 0.48, a - 0.06, "luz_suave")

    # PLAFON REDONDO sobre la mesa (referencia 4): el techo de la sala era un
    # plano liso con una tira, y el circulo es lo que le da centro a la estancia.
    d.cil(13.0, ALTO - 0.16, -1.5, 0.62, 0.62, 0.16, "crema", lados=24)
    d.cil(13.0, ALTO - 0.20, -1.5, 0.54, 0.54, 0.05, "crema_osc", lados=24)
    d.cil(13.0, ALTO - 0.235, -1.5, 0.47, 0.47, 0.04, "luz_calida", lados=24)
    d.cil(13.0, ALTO - 0.175, -1.5, 0.64, 0.64, 0.02, "bronce", lados=24)

    # Baliza de reunion en el techo.
    d.caja(12.7, 13.3, ALTO - 0.17, ALTO - 0.13, -0.3, 0.3, "ambar")


def cabina(e, d):
    """Cabina de mando. Ventanal envolvente al frente (+x), con marco grueso."""
    a = 1.8
    x0, x1 = 16.0, 20.4
    _piso(e, d, x0, x1, a)
    e.caja(x0, x1, ALTO, ALTO + 0.1, -a, a, "crema")
    for s in (-1, 1):
        e.caja(x0, x0 + 0.6, 0.0, ALTO, s * ANCHO_PASILLO / 2.0, s * a, "crema")   # embudo
        e.caja(x0 + 0.6, x1, 0.0, ALTO, s * a, s * (a + 0.08), "crema")
        d.caja(x0 + 0.6, x1, 1.28, 1.34, s * (a - 0.05), s * a, "bronce")
        d.caja(x0 + 0.6, x1, 0.0, 0.14, s * (a - 0.06), s * a, "bronce_osc")
    d.caja(x0 + 0.7, x1 - 0.5, ALTO - 0.14, ALTO - 0.10, -1.4, 1.4, "crema_osc")
    d.caja(x0 + 0.8, x1 - 0.6, ALTO - 0.13, ALTO - 0.115, -0.18, 0.18, "luz_calida")

    # ------------------------------------------------------------- ventanal
    # Cristal en el casco -si no, se saldria por la proa andando- y todo el
    # marco en decoracion. El perfil va ESCALONADO y con parteluces: el grosor
    # del marco es lo que hace que se lea como el morro de una nave y no como
    # un cristal apoyado.
    y_bajo, y_alto = 0.95, ALTO - 0.25
    e.caja(x1, x1 + 0.04, y_bajo, y_alto, -a + 0.30, a - 0.30, "cristal")
    e.caja(x1 - 0.32, x1 + 0.04, 1.70, ALTO - 0.20, -a + 0.06, -a + 0.30, "cristal")
    e.caja(x1 - 0.32, x1 + 0.04, 1.70, ALTO - 0.20, a - 0.30, a - 0.06, "cristal")
    for (paso, grueso, mat) in ((0.02, 0.10, "bronce"), (0.11, 0.055, "bronce_osc")):
        d.caja(x1 - paso - 0.055, x1 - paso, y_bajo - grueso, y_bajo, -a + 0.22, a - 0.22, mat)
        d.caja(x1 - paso - 0.055, x1 - paso, y_alto, y_alto + grueso, -a + 0.22, a - 0.22, mat)
    for zz in (-a + 0.30, -0.66, 0.0, 0.66, a - 0.30):
        d.caja(x1 - 0.10, x1 + 0.06, y_bajo, y_alto, zz - 0.045, zz + 0.045, "bronce")
    # Montantes en diagonal hacia los paños laterales: son los que dan la
    # sensacion de cabina envolvente en vez de escaparate plano.
    for s in (-1, 1):
        d.caja(x1 - 0.34, x1 + 0.06, 1.66, 1.76, s * (a - 0.32), s * (a - 0.04), "bronce")
        d.caja(x1 - 0.34, x1 - 0.26, 1.70, ALTO - 0.18, s * (a - 0.32), s * (a - 0.04), "bronce")
    # Visera sobre el cristal, con su luz rasante: evita que el marco superior
    # quede como una linea muerta y alumbra el salpicadero.
    d.caja(x1 - 0.42, x1 - 0.06, y_alto + 0.10, y_alto + 0.20, -a + 0.20, a - 0.20, "crema")
    d.caja(x1 - 0.40, x1 - 0.10, y_alto + 0.07, y_alto + 0.10, -a + 0.24, a - 0.24, "luz_suave")

    # ----------------------------------------------- panel superior de mando
    # Colgado del techo sobre el piloto. En cualquier cabina real es la mitad
    # de los interruptores, y es lo que mas dice "aqui se pilota".
    # Plano y pegado al techo, no un bloque colgando: con 52 cm de canto tapaba
    # medio ventanal desde la altura de los ojos, que es justo lo contrario de
    # lo que hace un panel superior. Y los interruptores van en su CARA DE
    # ABAJO -es la unica que se ve-, con la tira de luz por fuera del bloque:
    # metida dentro no alumbraba nada y el panel salia negro.
    px0, px1 = x1 - 1.90, x1 - 0.60
    py = ALTO - 0.30
    e.caja(px0, px1, py, ALTO - 0.10, -0.52, 0.52, "crema")
    d.caja(px0 - 0.03, px1 + 0.03, py - 0.035, py, -0.56, 0.56, "bronce_osc")
    for i in range(3):
        zz = -0.32 + i * 0.32
        for k in range(5):
            xx = px0 + 0.14 + k * 0.23
            d.caja(xx, xx + 0.075, py - 0.05, py - 0.035, zz - 0.055, zz + 0.055,
                   "ambar" if (i + k) % 3 else "verde")
    d.caja(px0 + 0.10, px1 - 0.10, py - 0.05, py - 0.038, -0.46, -0.40, "luz_suave")
    d.caja(px0 + 0.10, px1 - 0.10, py - 0.05, py - 0.038, 0.40, 0.46, "luz_suave")

    # ------------------------------------------------------ consola y puesto
    # Salpicadero en dos planos: el bajo con las pantallas y un remate
    # inclinado hacia el piloto con los mandos.
    e.caja(x1 - 1.15, x1 - 0.32, 0.72, 1.02, -0.95, 0.95, "crema")
    # Remate SOLO en el perimetro. Cubriendo toda la tapa, el salpicadero se
    # veia como una losa negra y se comia las pantallas.
    for (b0, b1, c0, c1) in ((x1 - 1.16, x1 - 1.11, -0.97, 0.97), (x1 - 0.36, x1 - 0.31, -0.97, 0.97),
                             (x1 - 1.16, x1 - 0.31, -0.97, -0.92), (x1 - 1.16, x1 - 0.31, 0.92, 0.97)):
        d.caja(b0, b1, 1.02, 1.06, c0, c1, "bronce_osc")
    # Pantallas EN LA TAPA, no dentro de la caja: a 0.79 quedaban enterradas
    # bajo los 1.02 del tablero y no se veia ninguna.
    for zz in (-0.60, 0.0, 0.60):
        d.caja(x1 - 1.09, x1 - 0.40, 1.02, 1.035, zz - 0.26, zz + 0.26, "negro")
        d.caja(x1 - 1.07, x1 - 0.42, 1.035, 1.045, zz - 0.24, zz + 0.24, "cian")
    # Hileras de pulsadores en el borde, hacia el piloto.
    for k in range(9):
        xx = -0.88 + k * 0.22
        d.caja(x1 - 1.30, x1 - 1.22, 0.99, 1.03, xx, xx + 0.13,
               "rojo" if k == 4 else "ambar" if k % 2 else "verde")
    # Dos palancas de empuje: lo unico de la cabina que se sale del plano.
    for zz in (-0.20, 0.20):
        d.caja(x1 - 1.44, x1 - 1.30, 0.98, 1.04, zz - 0.06, zz + 0.06, "bronce_osc")
        d.tubo((x1 - 1.37, 1.02, zz), (x1 - 1.30, 1.26, zz), 0.022, 0.022, "bronce", lados=8)
        d.esfera(x1 - 1.29, 1.29, zz, 0.045, "bronce_osc", lados=8, anillos=5)
    # Asiento del piloto, con reposacabezas y reposabrazos.
    e.caja(x1 - 1.70, x1 - 1.15, 0.42, 0.52, -0.38, 0.38, "acolchado")
    e.caja(x1 - 1.66, x1 - 1.19, 0.0, 0.42, -0.32, 0.32, "bronce_osc")
    # El respaldo llega a la altura de los omoplatos y no a la de los ojos: a
    # 1.46 tapaba el salpicadero entero visto desde la puerta.
    e.caja(x1 - 1.86, x1 - 1.70, 0.52, 1.18, -0.30, 0.30, "acolchado")
    d.caja(x1 - 1.88, x1 - 1.70, 1.24, 1.46, -0.19, 0.19, "acolchado")       # reposacabezas
    d.caja(x1 - 1.90, x1 - 1.68, 1.18, 1.24, -0.21, 0.21, "bronce_osc")
    for s in (-1, 1):
        d.caja(x1 - 1.76, x1 - 1.30, 0.74, 0.80, s * 0.30, s * 0.40, "acolchado")
        d.caja(x1 - 1.74, x1 - 1.62, 0.52, 0.74, s * 0.32, s * 0.38, "bronce_osc")
    d.caja(x1 - 1.72, x1 - 1.14, 0.38, 0.42, -0.30, 0.30, "bronce_osc")      # guia del asiento

    # Rejilla en el suelo delante del salpicadero: es donde de verdad pisa el
    # piloto, y un suelo liso ahi delata que todo es una caja.
    d.caja(x1 - 1.30, x1 - 0.40, SUELO, SUELO + 0.012, -0.85, 0.85, "bronce_osc")
    for k in range(11):
        zz = -0.80 + k * 0.15
        d.caja(x1 - 1.27, x1 - 0.43, SUELO + 0.012, SUELO + 0.02, zz, zz + 0.085, "bronce")

    # Dos puestos de copiloto/sensores a los lados.
    for s in (-1, 1):
        e.caja(x0 + 1.0, x0 + 1.55, 0.42, 0.52, s * (a - 0.58), s * (a - 0.14), "acolchado")
        e.caja(x0 + 1.05, x0 + 1.50, 0.0, 0.42, s * (a - 0.54), s * (a - 0.18), "bronce_osc")
        e.caja(x0 + 0.68, x0 + 1.12, 0.72, 1.08, s * (a - 0.52), s * (a - 0.16), "crema")
        d.caja(x0 + 0.70, x0 + 1.10, 0.78, 1.04, s * (a - 0.545), s * (a - 0.52), "ambar")
        d.caja(x0 + 0.66, x0 + 1.14, 1.08, 1.12, s * (a - 0.54), s * (a - 0.14), "bronce_osc")
        # Panel de instrumentos en la pared, sobre cada puesto.
        d.caja(x0 + 0.70, x0 + 1.60, 1.35, 1.95, s * (a - 0.05), s * (a - 0.02), "bronce_osc")
        for k in range(3):
            d.caja(x0 + 0.78 + k * 0.28, x0 + 1.00 + k * 0.28, 1.45, 1.85,
                   s * (a - 0.06), s * (a - 0.05), "cian" if k != 1 else "ambar")
    d.caja(x0 + 0.30, x0 + 0.50, ALTO - 0.20, ALTO - 0.10, -0.15, 0.15, "rojo")


# ------------------------------------------------------------------ bodega
# La distribucion de la bodega NO se decide aqui: sale de server/bodegas.json,
# con lo que valida el servidor (zonas de carga, porton). La sala se construye
# alrededor de esos numeros. La usan tambien los interiores del explorador y
# del carguero (tools/blender_bodegas.py).
import json as _json
BODEGAS = _json.load(open(r"E:\naves mmo\server\bodegas.json", encoding="utf-8"))["clases"]


def _quita_tramo(tramos, a, b):
    nuevos = []
    for (t0, t1) in tramos:
        if b <= t0 or a >= t1:
            nuevos.append((t0, t1))
        else:
            if a > t0:
                nuevos.append((t0, a))
            if b < t1:
                nuevos.append((b, t1))
    return nuevos


def sala_de_carga(e, d, x0, x1, z0, z1, alto, porton=None, huecos=(), franja=True, pared_k="metal"):
    """Una sala de carga industrial: planchas de suelo, franja de estiba en el
    perimetro, paredes de chapa con nervios, vigas en el techo y tiras de luz.

    `huecos`: vanos en las paredes, cada uno (lado, a, b, alto_vano) con lado en
    'x0', 'x1', 'z0', 'z1' y [a, b] el tramo abierto a lo largo de esa pared.
    `porton`: el porton de carga (bodegas.json), cerrado: hoja de lamas con marco
    de peligro y su panel. Se sale por el con [E] (HangarInterior.gd)."""
    e.caja(x0, x1, 0.0, SUELO, z0, z1, "piso")
    x = x0 + 1.2
    while x < x1 - 0.1:
        d.caja(x - 0.02, x + 0.02, SUELO - 0.002, SUELO, z0, z1, "piso_junta")
        x += 1.2
    z = z0 + 1.2
    while z < z1 - 0.1:
        d.caja(x0, x1, SUELO - 0.002, SUELO, z - 0.02, z + 0.02, "piso_junta")
        z += 1.2
    if franja:
        # Franja amarilla a 25 cm de las paredes: marca donde se estiba.
        for (a0, a1, b0, b1) in ((x0 + 0.25, x1 - 0.25, z0 + 0.25, z0 + 0.33),
                                 (x0 + 0.25, x1 - 0.25, z1 - 0.33, z1 - 0.25),
                                 (x0 + 0.25, x0 + 0.33, z0 + 0.25, z1 - 0.25),
                                 (x1 - 0.33, x1 - 0.25, z0 + 0.25, z1 - 0.25)):
            d.caja(a0, a1, SUELO, SUELO + 0.003, b0, b1, "amarillo")
    g = 0.08
    for lado in ('x0', 'x1', 'z0', 'z1'):
        mios = [h for h in huecos if h[0] == lado]
        if lado in ('z0', 'z1'):
            zz = z0 if lado == 'z0' else z1
            s = -1 if lado == 'z0' else 1
            tramos = [(x0 - g, x1 + g)]
            for (_l, a, b, h) in mios:
                tramos = _quita_tramo(tramos, a, b)
                e.caja(a, b, h, alto, zz, zz + s * g, pared_k)                       # dintel
            if porton and abs(porton["z"] - zz) < 0.01:
                a, b, h = porton["x0"], porton["x1"], porton["alto"]
                tramos = _quita_tramo(tramos, a, b)
                e.caja(a, b, h, alto, zz, zz + s * g, pared_k)
                # La hoja, cerrada: lamas horizontales y marco de peligro.
                e.caja(a, b, 0.0, h, zz + s * 0.02, zz + s * (g + 0.04), "metal_cl")
                for k in range(int(h / 0.3)):
                    d.caja(a + 0.05, b - 0.05, 0.12 + k * 0.3, 0.16 + k * 0.3, zz - s * 0.005, zz, "metal")
                for k in range(int((b - a) / 0.25) + 1):
                    xx = a + k * 0.25
                    d.caja(xx, min(xx + 0.125, b), h, h + 0.12, zz - s * 0.01, zz,
                           "amarillo" if k % 2 == 0 else "negro")
                for xx in (a - 0.12, b):
                    d.caja(xx, xx + 0.12, 0.0, h + 0.12, zz - s * 0.01, zz, "amarillo")
                # Panel de mando y luces de estado.
                d.caja(b + 0.25, b + 0.65, 1.1, 1.6, zz - s * 0.04, zz, "negro")
                d.caja(b + 0.30, b + 0.60, 1.3, 1.52, zz - s * 0.05, zz - s * 0.04, "verde")
                d.caja(b + 0.30, b + 0.60, 1.15, 1.25, zz - s * 0.05, zz - s * 0.04, "ambar")
                d.caja((a + b) / 2 - 0.3, (a + b) / 2 + 0.3, h + 0.2, h + 0.32, zz - s * 0.03, zz, "ambar")
            for (t0, t1) in tramos:
                e.caja(t0, t1, 0.0, alto, zz, zz + s * g, pared_k)
                xx = math.ceil(t0 / 1.5) * 1.5
                while xx < t1 - 0.1:
                    d.caja(xx - 0.06, xx + 0.06, 0.1, alto - 0.1, zz - s * 0.06, zz, "metal_cl")
                    xx += 1.5
        else:
            xx = x0 if lado == 'x0' else x1
            s = -1 if lado == 'x0' else 1
            tramos = [(z0, z1)]
            for (_l, a, b, h) in mios:
                tramos = _quita_tramo(tramos, a, b)
                e.caja(xx, xx + s * g, h, alto, a, b, pared_k)
            for (t0, t1) in tramos:
                e.caja(xx, xx + s * g, 0.0, alto, t0, t1, pared_k)
                zz = math.ceil(t0 / 1.5) * 1.5
                while zz < t1 - 0.1:
                    d.caja(xx - s * 0.06, xx, 0.1, alto - 0.1, zz - 0.06, zz + 0.06, "metal_cl")
                    zz += 1.5
    e.caja(x0 - g, x1 + g, alto, alto + 0.1, z0 - g, z1 + g, pared_k)                 # techo
    x = x0 + 1.0
    while x < x1 - 0.5:
        d.caja(x - 0.1, x + 0.1, alto - 0.25, alto, z0, z1, "metal_cl")                  # vigas
        x += 2.0
    for zz in ((z0 + z1) * 0.5 - (z1 - z0) * 0.25, (z0 + z1) * 0.5 + (z1 - z0) * 0.25):
        d.caja(x0 + 0.4, x1 - 0.4, alto - 0.06, alto - 0.04, zz - 0.12, zz + 0.12, "luz_calida")


def bodega_crucero(e, d):
    c = BODEGAS["crucero"]["carga"]
    x0, x1, z0, z1 = 3.0, 10.0, -7.6, -2.3
    paso = c["pasoInterno"]
    sala_de_carga(e, d, x0, x1, z0, z1, ALTO, porton=c["porton"],
                  huecos=(('z1', paso[0], paso[1], 2.3),))
    # Placa ambar sobre el paso: "aqui empieza la bodega".
    d.caja(paso[0] + 0.1, paso[1] - 0.1, 2.45, 2.6, z1 - 0.09, z1 - 0.08, "ambar")


# ------------------------------------------------------------------ montaje
def genera_interior_crucero():
    import os
    for k in [o for o in bpy.data.objects if o.name.startswith("nave_crucero_")]:
        bpy.data.objects.remove(k, do_unlink=True)

    e = G(CLAVES)     # casco: lleva colision
    d = G(CLAVES)     # decoracion: solo se ve
    for fn in (vestibulo, pasillo, sala_comun, cabina, bodega_crucero):
        fn(e, d)
    casco = e.objeto("nave_crucero_interior")
    deco = d.objeto("nave_crucero_interior_deco")

    SALIDA_NAVES = r"E:\naves mmo\client\assets\naves"
    os.makedirs(SALIDA_NAVES, exist_ok=True)
    ruta = os.path.join(SALIDA_NAVES, "crucero_interior.glb")
    for o in bpy.context.view_layer.objects:
        o.select_set(False)
    casco.select_set(True)
    deco.select_set(True)
    bpy.context.view_layer.objects.active = casco
    bpy.ops.export_scene.gltf(filepath=ruta, export_format='GLB', use_selection=True,
                              export_apply=True, export_yup=True)
    def _tris(ob):
        return sum(len(p.vertices) - 2 for p in ob.data.polygons)
    return {"ruta": ruta, "kb": os.path.getsize(ruta) // 1024,
            "triangulos_casco": _tris(casco), "triangulos_deco": _tris(deco)}
