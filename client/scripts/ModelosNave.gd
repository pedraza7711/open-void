extends RefCounted

# ============================================================
#  TABLA DE MODELOS DE NAVE
#
#  UN sitio donde se decide con que se dibuja cada tipo de nave. El
#  servidor no manda mallas ni colores: manda una cadena -`modelo`- y esta
#  tabla la traduce.
#
#  Existe por una razon concreta: hoy hay uno o dos cascos y todas las
#  naves usan el generado por procedimientos. Cuando haya mallas de verdad
#  -un minero con brazos de perforacion, un carguero con contenedores- no
#  puede hacer falta tocar la faena de los NPC ni el servidor para
#  ponerlas. Se añade la ruta del .glb a la fila que corresponde y ya.
#
#  Mientras `mallas` este vacio, la nave se dibuja con el casco generado y
#  con los colores de la fila, que es lo que hoy distingue de un vistazo a
#  un minero de un pirata. Ese es el estado normal de la tabla, no un
#  apaño: un color es informacion tanto como una malla.
#
#  Lo que NO va aqui: nada que afecte a las reglas. Un modelo no puede
#  cambiar la bodega, la velocidad ni el alcance -eso lo dice el servidor
#  en server/npc_flota.js. Si un dia una fila de esta tabla decide cuanto
#  carga una nave, esta tabla se ha convertido en el juego y hay que
#  deshacerlo.
# ============================================================

# Cada fila:
#
#   mallas   — rutas .glb a probar, en orden. Vacio = casco generado.
#   escala   — tamaño del casco, 1.0 el de una nave de jugador.
#   casco    — color base.
#   contraluz— el borde iluminado, que es lo que de verdad se ve de lejos.
#   acento   — luces y detalles.
#   nombre   — para los bancos y para depurar.
const MODELOS := {
	# La flota civil de los eventos del mundo.
	"minero_ligero": {
		"mallas": [],
		"escala": 0.9,
		# Amarillo de maquinaria: se lee como industrial y no se confunde
		# con el rojo de los piratas ni con el azul del jugador.
		"casco": Color(0.30, 0.26, 0.12),
		"contraluz": Color(0.95, 0.78, 0.25),
		"acento": Color(1.0, 0.85, 0.30),
		"nombre": "Minero ligero",
	},
	# Los bandos armados. El color aqui no es decoracion: es lo unico que
	# le dice al piloto si lo que se acerca le va a disparar.
	"pirata": {
		"mallas": [],
		"escala": 1.0,
		"casco": Color(0.28, 0.245, 0.23),
		"contraluz": Color(0.85, 0.40, 0.30),
		"acento": Color(0.95, 0.35, 0.20),
		"nombre": "Nave pirata",
	},
	"guardia": {
		"mallas": [],
		"escala": 1.15,
		"casco": Color(0.20, 0.235, 0.27),
		"contraluz": Color(0.35, 0.80, 1.0),
		"acento": Color(0.55, 0.90, 1.0),
		"nombre": "Nave de la guardia",
	},
	# Lo que queda de una nave reventada. Hoy se dibuja como un asteroide
	# -mecanicamente ES uno: se le apunta con el laser y se le saca carga-
	# asi que esta fila solo espera a que haya malla de chatarra.
	"restos": {
		"mallas": [],
		"escala": 0.7,
		"casco": Color(0.22, 0.20, 0.19),
		"contraluz": Color(0.85, 0.55, 0.25),
		"acento": Color(1.0, 0.65, 0.25),
		"nombre": "Restos",
	},
	"carguero_pesado": {
		"mallas": [],
		# Mas grande: un carguero tiene que parecer un carguero antes de
		# que se lea su nombre.
		"escala": 1.45,
		"casco": Color(0.22, 0.24, 0.28),
		"contraluz": Color(0.55, 0.75, 0.90),
		"acento": Color(0.70, 0.85, 1.0),
		"nombre": "Carguero pesado",
	},
	# La primera nave grande comprable (server/naves.js: la clave es la
	# misma que `shipModel`, para no llevar dos tablas de ids). Sin .glb
	# todavia -eso es trabajo de Blender aparte-: mientras tanto se lee de
	# un vistazo por ser mucho mas grande que el explorador y por su color,
	# igual que ya distingue a un carguero de un minero.
	"crucero": {
		"mallas": [],
		# 2.6x el explorador: tiene que notarse en el hangar y desde el
		# radar, no solo al mirar la ficha de la nave.
		"escala": 2.6,
		"casco": Color(0.20, 0.22, 0.26),
		"contraluz": Color(0.45, 0.65, 0.95),
		"acento": Color(0.60, 0.80, 1.0),
		"nombre": "Crucero ligero",
	},
	# El carguero comprable (server/naves.js). Sin .glb exterior todavia: el
	# casco generado a lo grande, en el amarillo sucio de la maquinaria de
	# carga, para que desde el radar ya se lea "esto lleva mercancia".
	"carguero": {
		"mallas": [],
		"escala": 3.6,
		"casco": Color(0.30, 0.27, 0.16),
		"contraluz": Color(0.95, 0.72, 0.30),
		"acento": Color(1.0, 0.80, 0.35),
		"nombre": "Carguero Atlas",
	},
}


# La fila de un modelo, o vacia si no lo conocemos.
#
# Devolver vacio y no fallar es deliberado: si el servidor manda un modelo
# que este cliente no conoce -porque va una version por detras- la nave se
# dibuja como cualquier otra en vez de no dibujarse.
static func de(modelo: String) -> Dictionary:
	if modelo == "" or not MODELOS.has(modelo):
		return {}
	return MODELOS[modelo]


# La primera de una lista de rutas que exista de verdad en el proyecto.
#
# Suelta y no metida dentro de malla_de() para poder probarla: lo que puede
# fallar de todo esto es justamente que se pida una malla que no esta, y
# con la lista escondida en la tabla no hay forma de comprobarlo.
static func primera_existente(rutas: Array) -> String:
	for ruta in rutas:
		if FileAccess.file_exists(str(ruta)):
			return str(ruta)
	return ""


# La malla de un modelo, o "" si no tiene -que es el caso de hoy: no hay
# .glb de minero ni de carguero, y se dibujan con el casco generado.
static func malla_de(modelo: String) -> String:
	return primera_existente(de(modelo).get("mallas", []))


static func escala_de(modelo: String) -> float:
	return float(de(modelo).get("escala", 1.0))
