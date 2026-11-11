extends RefCounted

# ============================================================
#  CATALOGO DE COMARCAS
#
#  Una entrada por comarca, en el orden de su indice (BiomasExtra.CLAVES):
#  las cinco primeras son las de siempre y conservan su codigo propio en
#  PlanetSurface (flora) y SonidoAmbiente (lechos); las demas se pintan,
#  se airean, se siembran y suenan SOLO con lo que dice aqui.
#
#  Que comarcas lleva cada planeta lo decide el servidor
#  (server/receta_planeta.js, COMARCAS): un id que no este aqui no sale.
#
#  Campos (colores en sRGB, como la paleta del planeta):
#    suelo     [A, B]: el suelo va de A a B con las manchas del terreno
#    manchas   [lo, hi]: tramo de la mancha que pasa de A a B
#    modo      "suave" (smoothstep), "lineal", "dunas" (ondas largas, como
#              la aurora) o "bandas" (franjas por altura, como un cañon)
#    charcas   [color, cantidad]: agua quieta en lo llano; la cantidad (0..1)
#              decide cuanto suelo cubren (0,85, las del pantano)
#    sin_playa sin franja de arena: el suelo llega hasta el agua
#    tapa_nieve el suelo de la comarca sustituye a la nieve (hielo azul...)
#    nieve     la comarca tambien ocupa el terreno nevado (el aire, la
#              flora y los pasos la ven ahi, como la aurora)
#    polar     la que va en los centros de latitud alta
#    brillo    color que emite en las manchas (bioluminiscencia, cristales)
#    lava      vetas de lava, 0..1
#    sin_giro  no sigue el giro de tono del planeta (las propias del exotico)
#    aire      niebla, densidad, calima, espeso, denso, cielo?, motas? (ver
#              AmbientePlaneta.PALETA)
#    como      bioma de siempre o comarca vieja cuyo COMPORTAMIENTO hereda:
#              lecho de sonido y sonidos sueltos, pasos, clima (tormenta,
#              llovizna, ventisca), particulas y lo que deja en el cristal
#    luz_propia las motas brillan de noche
#    luciernagas cuanto cuenta para las luciernagas (0..1)
#    pasto     [color, alto] del pasto, o nada si no hay pasto
#    matas     [[clase, prob, alto_min, alto_max]]: junco, girasol, flor
#    arboles   [[clase, dens, alto_min, alto_max, ancho_k, arboleda]]
#              clase: una de BX_ARBOLES (baobab, acacia, sauce, seta, cactus,
#              piruleta) o "esp:<tipo>" (pino, fron, otono, arbusto: una
#              especie estilizada de ese tipo). dens: probabilidad por celda
#              fuera de arboleda; arboleda: la que se suma en las arboledas.
#    tinte     color que multiplica la flora (nieve en las copas...)
#    rocas     [densidad, color]: rocas aunque no sea nieve (las de siempre
#              solo salen en la nieve, por rendimiento)
# ============================================================

const C := [
	# --- Las cinco de siempre (su flora y sus sonidos tienen codigo propio) ---
	{"id": "sabana", "suelo": [Color(0.70, 0.54, 0.24), Color(0.54, 0.37, 0.20)], "manchas": [0.56, 0.70],
		"modo": "suave", "como": "sabana", "propia": true},
	{"id": "pantano", "suelo": [Color(0.20, 0.27, 0.13), Color(0.12, 0.19, 0.10)], "manchas": [0.0, 1.0],
		"modo": "lineal", "charcas": [Color(0.10, 0.19, 0.16), 0.85], "sin_playa": true,
		"como": "pantano", "propia": true},
	{"id": "pradera", "suelo": [Color(0.20, 0.45, 0.12), Color(0.30, 0.56, 0.16)], "manchas": [0.0, 1.0],
		"modo": "lineal", "como": "pradera", "propia": true},
	{"id": "setas", "suelo": [Color(0.36, 0.38, 0.15), Color(0.62, 0.55, 0.16)], "manchas": [0.50, 0.68],
		"modo": "suave", "como": "setas", "propia": true},
	{"id": "aurora", "suelo": [Color(0.66, 0.76, 0.76), Color(0.90, 0.93, 0.94)], "manchas": [0.0, 1.0],
		"modo": "dunas", "nieve": true, "polar": true, "como": "aurora", "propia": true},

	# --- Templado ---
	{"id": "otono", "suelo": [Color(0.32, 0.24, 0.12), Color(0.46, 0.28, 0.11)], "manchas": [0.45, 0.70],
		"modo": "suave", "como": "pradera", "luciernagas": 0.3,
		"aire": {"niebla": Color(0.80, 0.66, 0.50), "densidad": 0.012, "calima": Color(0.72, 0.62, 0.50),
			"espeso": 0.5, "denso": Color(0.86, 0.62, 0.40), "motas": Color(0.78, 0.36, 0.10, 0.85)},
		"pasto": [Color(0.58, 0.42, 0.18), 0.8],
		"arboles": [["esp:otono", 0.03, 8.0, 14.0, 0.9, 0.45], ["esp:fron", 0.01, 7.0, 12.0, 0.9, 0.05]]},
	{"id": "taiga", "suelo": [Color(0.16, 0.22, 0.12), Color(0.24, 0.26, 0.16)], "manchas": [0.0, 1.0],
		"modo": "lineal", "como": "verde",
		"aire": {"niebla": Color(0.50, 0.60, 0.58), "densidad": 0.006, "calima": Color(0.46, 0.58, 0.66),
			"espeso": 0.3, "denso": Color(0.62, 0.70, 0.72)},
		"pasto": [Color(0.20, 0.28, 0.14), 0.6],
		"arboles": [["esp:pino", 0.35, 12.0, 22.0, 0.55, 0.5]]},

	# --- Arido ---
	{"id": "oasis", "suelo": [Color(0.30, 0.44, 0.16), Color(0.50, 0.50, 0.24)], "manchas": [0.40, 0.66],
		"modo": "suave", "charcas": [Color(0.10, 0.42, 0.40), 0.45], "como": "pradera", "luciernagas": 0.6,
		"aire": {"niebla": Color(0.70, 0.76, 0.62), "densidad": 0.010, "calima": Color(0.62, 0.70, 0.60),
			"espeso": 0.3, "denso": Color(0.80, 0.82, 0.66)},
		"pasto": [Color(0.30, 0.46, 0.16), 1.0], "matas": [["junco", 0.18, 1.3, 2.2]],
		"arboles": [["acacia", 0.04, 6.0, 9.0, 1.3, 0.25], ["sauce", 0.02, 7.0, 10.0, 0.9, 0.0]]},
	{"id": "salar", "suelo": [Color(0.86, 0.84, 0.80), Color(0.96, 0.95, 0.92)], "manchas": [0.52, 0.60],
		"modo": "suave", "como": "desierto",
		"aire": {"niebla": Color(0.92, 0.90, 0.86), "densidad": 0.008, "calima": Color(0.86, 0.86, 0.84),
			"espeso": 0.4, "denso": Color(0.96, 0.95, 0.92)}},
	{"id": "dunas_rojas", "suelo": [Color(0.60, 0.25, 0.12), Color(0.82, 0.42, 0.18)], "manchas": [0.0, 1.0],
		"modo": "dunas", "como": "desierto",
		"aire": {"niebla": Color(1.00, 0.60, 0.36), "densidad": 0.020, "calima": Color(0.92, 0.52, 0.30),
			"espeso": 1.2, "denso": Color(1.00, 0.46, 0.20)},
		"arboles": [["cactus", 0.006, 3.0, 6.0, 0.9, 0.0]], "tinte": Color(0.42, 0.50, 0.30)},
	{"id": "pedregal", "suelo": [Color(0.46, 0.40, 0.32), Color(0.34, 0.31, 0.28)], "manchas": [0.45, 0.60],
		"modo": "suave", "como": "roca",
		"aire": {"niebla": Color(0.72, 0.66, 0.58), "densidad": 0.010, "calima": Color(0.66, 0.62, 0.56),
			"espeso": 0.4, "denso": Color(0.78, 0.70, 0.58)},
		"arboles": [["esp:arbusto", 0.03, 1.4, 2.6, 1.0, 0.0]],
		"rocas": [0.35, Color(0.36, 0.32, 0.27)]},

	# --- Helado ---
	{"id": "tundra", "suelo": [Color(0.36, 0.36, 0.22), Color(0.48, 0.40, 0.26)], "manchas": [0.0, 1.0],
		"modo": "lineal", "charcas": [Color(0.16, 0.24, 0.26), 0.4], "como": "pradera",
		"aire": {"niebla": Color(0.66, 0.72, 0.74), "densidad": 0.012, "calima": Color(0.56, 0.64, 0.72),
			"espeso": 0.6, "denso": Color(0.80, 0.84, 0.86)},
		"pasto": [Color(0.46, 0.42, 0.26), 0.55],
		"arboles": [["esp:arbusto", 0.04, 1.0, 2.0, 1.1, 0.0]]},
	{"id": "hielo_azul", "suelo": [Color(0.26, 0.48, 0.70), Color(0.48, 0.68, 0.84)], "manchas": [0.0, 1.0],
		"modo": "lineal", "tapa_nieve": true, "nieve": true, "polar": true, "como": "nieve",
		"aire": {"niebla": Color(0.60, 0.76, 0.90), "densidad": 0.006, "calima": Color(0.52, 0.70, 0.88),
			"espeso": 0.4, "denso": Color(0.72, 0.84, 0.96)}},
	{"id": "geiseres", "suelo": [Color(0.86, 0.80, 0.62), Color(0.68, 0.60, 0.42)], "manchas": [0.50, 0.62],
		"modo": "suave", "charcas": [Color(0.20, 0.62, 0.66), 0.6], "sin_playa": true, "tapa_nieve": true,
		"nieve": true, "como": "roca",
		"aire": {"niebla": Color(0.82, 0.86, 0.88), "densidad": 0.030, "calima": Color(0.74, 0.80, 0.84),
			"espeso": 1.4, "denso": Color(0.92, 0.94, 0.96), "motas": Color(0.95, 0.97, 1.00, 0.55)}},
	{"id": "bosque_nevado", "suelo": [Color(0.84, 0.88, 0.92), Color(0.74, 0.80, 0.86)], "manchas": [0.0, 1.0],
		"modo": "lineal", "nieve": true, "como": "nieve",
		"aire": {"niebla": Color(0.74, 0.80, 0.84), "densidad": 0.016, "calima": Color(0.62, 0.72, 0.82),
			"espeso": 1.0, "denso": Color(0.88, 0.92, 0.95)},
		"arboles": [["esp:pino", 0.12, 10.0, 18.0, 0.55, 0.5]], "tinte": Color(0.88, 0.95, 1.08)},

	# --- Volcanico ---
	{"id": "ceniza", "suelo": [Color(0.42, 0.41, 0.40), Color(0.58, 0.57, 0.55)], "manchas": [0.40, 0.70],
		"modo": "suave", "como": "roca",
		"aire": {"niebla": Color(0.58, 0.56, 0.55), "densidad": 0.028, "calima": Color(0.52, 0.50, 0.50),
			"espeso": 1.4, "denso": Color(0.62, 0.58, 0.56), "motas": Color(0.50, 0.50, 0.50, 0.75)}},
	{"id": "azufre", "suelo": [Color(0.76, 0.68, 0.20), Color(0.92, 0.84, 0.36)], "manchas": [0.50, 0.66],
		"modo": "suave", "charcas": [Color(0.46, 0.60, 0.18), 0.5], "como": "roca",
		"aire": {"niebla": Color(0.86, 0.84, 0.46), "densidad": 0.026, "calima": Color(0.80, 0.78, 0.40),
			"espeso": 1.2, "denso": Color(0.92, 0.86, 0.36), "cielo": Color(0.80, 0.80, 0.30),
			"motas": Color(0.95, 0.88, 0.30, 0.7)}},
	{"id": "lava", "suelo": [Color(0.10, 0.09, 0.09), Color(0.18, 0.14, 0.12)], "manchas": [0.0, 1.0],
		"modo": "lineal", "lava": 0.9, "como": "roca",
		"aire": {"niebla": Color(0.70, 0.36, 0.20), "densidad": 0.020, "calima": Color(0.80, 0.38, 0.18),
			"espeso": 1.0, "denso": Color(1.00, 0.40, 0.15), "motas": Color(1.00, 0.45, 0.12, 0.8)},
		"luz_propia": true},
	{"id": "basalto", "suelo": [Color(0.15, 0.16, 0.18), Color(0.21, 0.22, 0.24)], "manchas": [0.45, 0.60],
		"modo": "suave", "como": "roca",
		"aire": {"niebla": Color(0.50, 0.50, 0.54), "densidad": 0.010, "calima": Color(0.46, 0.48, 0.54),
			"espeso": 0.4, "denso": Color(0.56, 0.56, 0.60)},
		"rocas": [0.30, Color(0.24, 0.25, 0.28)]},

	# --- Cañon ---
	{"id": "bandas", "suelo": [Color(0.70, 0.40, 0.24), Color(0.88, 0.72, 0.52)], "manchas": [0.0, 1.0],
		"modo": "bandas", "como": "desierto",
		"aire": {"niebla": Color(0.92, 0.70, 0.50), "densidad": 0.012, "calima": Color(0.86, 0.66, 0.48),
			"espeso": 0.6, "denso": Color(0.96, 0.66, 0.40)}},
	{"id": "canon_verde", "suelo": [Color(0.34, 0.40, 0.18), Color(0.50, 0.46, 0.24)], "manchas": [0.45, 0.65],
		"modo": "suave", "como": "sabana",
		"aire": {"niebla": Color(0.76, 0.74, 0.58), "densidad": 0.010, "calima": Color(0.68, 0.68, 0.56),
			"espeso": 0.4, "denso": Color(0.82, 0.76, 0.56)},
		"pasto": [Color(0.40, 0.44, 0.20), 1.0],
		"arboles": [["acacia", 0.03, 5.0, 8.0, 1.3, 0.2]]},

	# --- Exotico ---
	{"id": "cristales", "suelo": [Color(0.30, 0.22, 0.42), Color(0.50, 0.38, 0.64)], "manchas": [0.55, 0.65],
		"modo": "suave", "brillo": Color(0.40, 0.25, 0.95), "sin_giro": true, "como": "roca",
		"luz_propia": true,
		"aire": {"niebla": Color(0.62, 0.54, 0.80), "densidad": 0.016, "calima": Color(0.56, 0.50, 0.80),
			"espeso": 0.6, "denso": Color(0.66, 0.52, 0.96), "cielo": Color(0.55, 0.40, 0.95),
			"motas": Color(0.70, 0.55, 1.00, 0.8)},
		"rocas": [0.25, Color(0.62, 0.46, 0.95)]},
	{"id": "luminosa", "suelo": [Color(0.10, 0.18, 0.16), Color(0.16, 0.27, 0.21)], "manchas": [0.0, 1.0],
		"modo": "lineal", "brillo": Color(0.10, 0.80, 0.70), "sin_giro": true, "como": "pantano",
		"luz_propia": true, "luciernagas": 1.0,
		"aire": {"niebla": Color(0.40, 0.62, 0.60), "densidad": 0.026, "calima": Color(0.36, 0.58, 0.58),
			"espeso": 1.2, "denso": Color(0.30, 0.70, 0.62), "cielo": Color(0.20, 0.70, 0.65),
			"motas": Color(0.30, 1.00, 0.85, 0.85)},
		"pasto": [Color(0.14, 0.30, 0.24), 0.9],
		"arboles": [["esp:fron", 0.04, 9.0, 16.0, 0.9, 0.5]], "tinte": Color(0.70, 1.05, 1.00)},
]
