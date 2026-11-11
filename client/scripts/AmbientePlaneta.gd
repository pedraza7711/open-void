extends Node3D

# ============================================================
#  AMBIENTE POR BIOMA
#
#  Niebla volumetrica y particulas cuyo color y cantidad salen del
#  BIOMA que hay debajo de la nave: blanco frio sobre la nieve, naranja
#  de arena sobre el desierto, azul humedo sobre el mar.
#
#  El bioma NO viaja por la red. Se calcula aqui con la misma funcion de
#  terreno que ya replica el cliente y con las mismas reglas de latitud
#  y altura que usa planet_biomes.gdshader, asi que el color del aire
#  coincide con el color del suelo sin que el servidor mande un byte
#  mas. Es la misma regla que la lluvia y el trafico: lo puramente
#  visual se deriva, no se replica.
#
#  Dos alcances, porque uno solo no llega:
#
#    - CERCA: un FogVolume anclado a la camara. Da la niebla que se
#      atraviesa. Solo sirve dentro de volumetric_fog_length del
#      entorno (260 u): mas alla el motor ni siquiera calcula los
#      froxeles, asi que una capa colgada a 900 u del suelo seria
#      invisible por muy densa que se pusiera.
#    - LEJOS: el color de CALIMA del shader de biomas, que lo aplica
#      ShipController con el tinte que da calima(). Eso si alcanza al
#      horizonte, y es lo que hace que un desierto se lea como caluroso
#      ya desde la aproximacion.
#
#  Lo que NO se toca es la niebla volumetrica del ENTORNO. Se probo
#  teñirla con el color del bioma y el resultado fue el cielo entero
#  marron sobre un desierto: esa niebla es isotropa, no sabe donde esta
#  el suelo, y a 900 u de altura se veia contra el espacio negro. Ademas
#  es la misma que usa el vacio, asi que habria que restaurarla al
#  despegar y cualquier camino que no pase por ahi la deja teñida para
#  todo el sistema estelar.
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const SPRITE := preload("res://scripts/SpriteSuave.gd")
const BX := preload("res://scripts/BiomasExtra.gd")

# Cuanto tarda el ambiente en cambiar al cruzar de un bioma a otro. Un
# corte seco al pasar de la nieve a la roca se ve como un fallo de
# dibujado; asi se lee como que el aire cambia.
const SUAVIZADO := 3.5

# Por encima de esta altura el aire ya no tiene color propio: se vuela
# por encima de la capa de polvo o de la ventisca.
const TECHO := 1400.0
# Y por debajo de esta esta a plena carga.
const SUELO := 260.0

# Las PARTICULAS tienen su propio techo, mucho mas bajo que el del
# color. La calima de un desierto se ve desde muy arriba; los granos de
# arena, no: a 900 u volaban copos y estrias contra el cielo, que es lo
# que delata que el efecto va pegado a la camara y no al suelo.
const TECHO_PARTICULAS := 320.0

# Radio del muestreo alrededor de la nave. El ambiente es de la COMARCA,
# no del pixel que hay bajo el morro: muestreando un solo punto, volar
# sobre un barranco entre dunas apagaba la calima naranja de golpe.
const MUESTREO := 520.0

const COPOS := 900
const GRANOS := 2200
const MOTAS := 700
const LUCIERNAGAS := 420
# Las luciernagas vuelan a ras de suelo: por encima de esta altura ya no
# se ven las de verdad, y las del emisor delatarian que van con la camara.
const TECHO_LUCIERNAGAS := 60.0
# Cuanto cuenta el bioma verde de siempre para las luciernagas (el pantano
# cuenta 1). Por debajo de 0,30 no sale ninguna.
const LUCIERNAGAS_VERDE := 0.45

# --- Clima de las comarcas ---
#
# Episodios por TIPO de comarca: tormenta de polvo en la sabana, llovizna y
# bruma en el pantano, ventisca en la aurora. Salen del reloj en ventanas
# de CLIMA_VENTANA segundos con una cuenta fija, asi que todos los que
# miran ven el mismo tiempo sin un mensaje de red (derivar, no replicar).
# En cada ventana, con probabilidad CLIMA_PROB hay episodio, que sube y
# baja suave dentro de ella. CLIMA_FORZADO (bancos) lo fija a mano.
const CLIMA_VENTANA := 600.0
const CLIMA_PROB := 0.40
const CLIMA_TIPOS := {"sabana": 0, "pantano": 1, "aurora": 2}
var clima_forzado: float = -1.0

# Paleta de cada bioma: color de la niebla cercana, densidad, y el tinte
# de largo alcance para la calima del planeta.
#
# Las densidades estan ajustadas contra la luz DEL JUEGO. Las luces de
# Main.tscn bajan su aportacion a la niebla volumetrica -la estrella a
# 0.5 y el contraluz a 0.3-, y ese parametro es aparte de light_energy:
# con los valores por defecto la niebla sale al doble de brillante. Las
# primeras cifras se ajustaron asi, en un banco que no copiaba ese
# parametro, y en la partida la niebla no se veia.
#
# Corregido aquello, el siguiente ajuste se paso de largo: a 50 u sobre
# la nieve la pantalla se volvia blanca y no se distinguia el terreno.
# Estas son la mitad de aquellas. La referencia es que a esa altura el
# relieve se siga leyendo: la niebla es ambiente, no un velo.
const PALETA := {
	"nieve":    {"niebla": Color(0.86, 0.92, 1.00), "densidad": 0.023, "calima": Color(0.74, 0.83, 0.96),
		"espeso": 1.6, "denso": Color(0.93, 0.95, 0.98)},
	"desierto": {"niebla": Color(1.00, 0.68, 0.34), "densidad": 0.022, "calima": Color(0.92, 0.63, 0.33),
		"espeso": 1.2, "denso": Color(1.00, 0.55, 0.20)},
	"agua":     {"niebla": Color(0.58, 0.76, 0.90), "densidad": 0.012, "calima": Color(0.42, 0.62, 0.86),
		"espeso": 0.3, "denso": Color(0.72, 0.84, 0.95)},
	"roca":     {"niebla": Color(0.60, 0.60, 0.64), "densidad": 0.008, "calima": Color(0.52, 0.56, 0.64),
		"espeso": 0.2, "denso": Color(0.68, 0.68, 0.72)},
	"verde":    {"niebla": Color(0.62, 0.72, 0.68), "densidad": 0.0065, "calima": Color(0.44, 0.58, 0.72)},
	# Comarcas de BiomasExtra.gd. "cielo" tiñe la concha de atmosfera;
	# "motas" es el color de lo que flota en el aire (polvo, esporas, polen).
	"sabana":   {"niebla": Color(0.86, 0.74, 0.52), "densidad": 0.016, "calima": Color(0.80, 0.70, 0.50),
		"espeso": 0.7, "denso": Color(0.95, 0.70, 0.38), "motas": Color(0.22, 0.17, 0.10, 0.75)},
	"pantano":  {"niebla": Color(0.40, 0.66, 0.52), "densidad": 0.030, "calima": Color(0.36, 0.62, 0.50),
		"espeso": 1.5, "denso": Color(0.40, 0.70, 0.36), "cielo": Color(0.30, 0.78, 0.58), "motas": Color(0.08, 0.13, 0.09, 0.8)},
	"pradera":  {"niebla": Color(0.62, 0.78, 0.80), "densidad": 0.007, "calima": Color(0.48, 0.66, 0.78),
		"espeso": 0.2, "denso": Color(0.72, 0.84, 0.88), "motas": Color(1.00, 0.88, 0.30, 0.85)},
	"setas":    {"niebla": Color(0.72, 0.58, 0.46), "densidad": 0.024, "calima": Color(0.66, 0.52, 0.40),
		"espeso": 1.0, "denso": Color(0.85, 0.52, 0.30), "cielo": Color(0.90, 0.58, 0.36), "motas": Color(1.00, 0.55, 0.18, 0.85)},
	"aurora":   {"niebla": Color(0.42, 0.82, 0.64), "densidad": 0.012, "calima": Color(0.30, 0.70, 0.55),
		"espeso": 1.6, "denso": Color(0.88, 0.96, 0.95), "cielo": Color(0.12, 0.95, 0.55)},
}

# Sustituciones para un mundo volcanico. Mismo bioma, otra sustancia:
# lo que alli hace de "mar" es lava, y lo que hace de "desierto" es
# ceniza caliente.
const PALETA_VOLCANICA := {
	# Lo que en un volcanico pinta el shader como "hielo" es ceniza gris
	# (ice_color del perfil volcanic): su aire no puede ser blanco.
	"nieve":    {"niebla": Color(0.62, 0.58, 0.58), "densidad": 0.015, "calima": Color(0.56, 0.50, 0.50),
		"espeso": 0.7, "denso": Color(0.74, 0.42, 0.34)},
	"agua":     {"niebla": Color(1.00, 0.38, 0.12), "densidad": 0.026, "calima": Color(0.86, 0.34, 0.14),
		"espeso": 1.3, "denso": Color(1.00, 0.26, 0.08)},
	"desierto": {"niebla": Color(0.82, 0.46, 0.26), "densidad": 0.025, "calima": Color(0.72, 0.42, 0.28),
		"espeso": 1.3, "denso": Color(0.90, 0.32, 0.14)},
	"roca":     {"niebla": Color(0.42, 0.36, 0.34), "densidad": 0.013, "calima": Color(0.40, 0.34, 0.32),
		"espeso": 0.9, "denso": Color(0.80, 0.30, 0.16)},
	"verde":    {"niebla": Color(0.52, 0.40, 0.34), "densidad": 0.013, "calima": Color(0.48, 0.38, 0.34),
		"espeso": 0.9, "denso": Color(0.82, 0.34, 0.18)},
}

var _niebla: FogVolume
var _mat_niebla: FogMaterial
var _nieve: GPUParticles3D
var _arena: GPUParticles3D
var _motas: GPUParticles3D
var _mat_motas: StandardMaterial3D
var _luciernagas: GPUParticles3D
# Hacia la estrella, en el mundo. Si se deja a cero se lee de
# /root/Main/StarLight (los bancos lo ponen a mano).
var dir_sol: Vector3 = Vector3.ZERO
# 1 de noche en el sitio, 0 de dia (suavizado).
var _noche: float = 0.0
# Intensidad del episodio en curso, ya por el peso de su comarca.
var _tormenta := 0.0
var _llovizna := 0.0
var _ventisca := 0.0

# Bruma de cada bioma: "espeso" dice cuanto se acorta la calima del TERRENO
# (y con ella la de rocas y vegetacion, que la copian: vegetacion_viento) y
# "denso" el color hacia el que va: blanco en la nieve, naranja en el
# desierto, rojo sobre la lava, verdoso en el pantano. Empezo siendo solo la
# helada de la nieve (10/10/2026). La caja de niebla volumetrica NO se
# espesa: mas densa sin emision oscurece lo que envuelve, y con emision se
# tiñe de oliva y vuelve fantasma la nave a 60 m (probado).
# SIN_BRUMA_BIOMA=1 lo apaga, para comparar.
const ESPESO_MAX := 1.6          # el de la nieve: calima 600 -> ~230 m
const BRUMA_CAPA := 1.0          # a espesor maximo, capa de calima x2
var _sin_bruma_bioma := OS.get_environment("SIN_BRUMA_BIOMA") == "1"

# Pesos suavizados del bioma. Suman ~1.
# Las claves de los biomas extra van siempre, aunque el planeta no los
# tenga: el suavizado recorre ESTE diccionario, y una clave que no este
# aqui no se alcanzaria nunca.
var _pesos: Dictionary = pesos_vacios()
var _objetivo: Dictionary = _pesos.duplicate()
var _fuerza: float = 0.0
var _fuerza_obj: float = 0.0
var _altitud: float = 0.0
var _cerca: float = 0.0
var _cerca_obj: float = 0.0
var _volcanico: bool = false
# Niebla y calima de un planeta GENERADO, derivadas de su paleta
# (deriva_paleta). Vacio en los planetas hechos a mano: PALETA tal cual.
var _paleta_planeta: Dictionary = {}

var _arriba: Vector3 = Vector3.UP
var _der: Vector3 = Vector3.RIGHT

func _ready() -> void:
	top_level = true
	_monta_niebla()
	_nieve = _capa_nieve()
	_arena = _capa_arena()
	_motas = _capa_motas()
	_luciernagas = _capa_luciernagas()
	visible = false


func _monta_niebla() -> void:
	_mat_niebla = FogMaterial.new()
	_mat_niebla.density = 0.0
	_mat_niebla.albedo = Color(0.8, 0.85, 0.9)
	# El borde se desvanece: una caja de niebla con canto duro se ve
	# como un cubo de humo suspendido en el aire.
	_mat_niebla.edge_fade = 0.5

	_niebla = FogVolume.new()
	_niebla.name = "NieblaBioma"
	_niebla.shape = RenderingServer.FOG_VOLUME_SHAPE_BOX
	# Poco mas que el alcance de la niebla volumetrica del entorno
	# (260 u). Hacerla mayor no añade un solo froxel y si coste.
	_niebla.size = Vector3(540.0, 320.0, 540.0)
	_niebla.material = _mat_niebla
	add_child(_niebla)


func _base_particulas(cantidad: int, caja: Vector3, vida: float) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = cantidad
	p.lifetime = vida
	p.preprocess = vida * 0.8
	# Locales al emisor: en espacio de mundo se atraviesa el volumen
	# volando y el efecto va y viene. Es el mismo fallo que ya se pago
	# con la lluvia.
	p.local_coords = true
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.emitting = false
	# Caja de visibilidad EXPLICITA: la de por defecto son unas pocas
	# unidades alrededor del origen y el sistema entero se descarta sin
	# dibujar una particula ni dar un error.
	p.visibility_aabb = AABB(Vector3(-90.0, -90.0, -90.0), Vector3(180.0, 180.0, 180.0))
	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	mat.emission_box_extents = caja
	p.process_material = mat
	add_child(p)
	return p


func _capa_nieve() -> GPUParticles3D:
	var p := _base_particulas(COPOS, Vector3(26.0, 12.0, 26.0), 7.0)
	var mat: ParticleProcessMaterial = p.process_material
	mat.direction = Vector3(0.0, -1.0, 0.0)
	mat.spread = 28.0
	mat.initial_velocity_min = 1.2
	mat.initial_velocity_max = 3.4
	# Gravedad casi nula: un copo no cae, flota. Con la de la lluvia
	# (-24) la nieve baja como granizo y parece una averia.
	mat.gravity = Vector3(0.0, -2.0, 0.0)
	mat.scale_min = 0.55
	mat.scale_max = 1.5
	# La turbulencia es lo que convierte una cortina de puntos que bajan
	# en una ventisca: sin ella todos los copos siguen la misma recta.
	mat.turbulence_enabled = true
	mat.turbulence_noise_strength = 1.8
	mat.turbulence_noise_scale = 2.4
	mat.turbulence_influence_min = 0.10
	mat.turbulence_influence_max = 0.32

	var quad := QuadMesh.new()
	quad.size = Vector2(0.17, 0.17)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# Sin textura de alfa el copo se dibuja como un RECUADRO blanco de
	# borde recto. Se vio en la primera tanda: nevaba a cuadraditos.
	qm.albedo_texture = SPRITE.punto()
	qm.albedo_color = Color(0.96, 0.98, 1.0, 0.62)
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	return p


func _capa_arena() -> GPUParticles3D:
	var p := _base_particulas(GRANOS, Vector3(34.0, 9.0, 34.0), 2.4)
	var mat: ParticleProcessMaterial = p.process_material
	# La arena no cae: la ARRASTRA el viento. Va casi horizontal, en el
	# +X del emisor, que es una direccion estable porque la base se
	# transporta en paralelo.
	mat.direction = Vector3(1.0, -0.12, 0.0)
	mat.spread = 14.0
	mat.initial_velocity_min = 20.0
	mat.initial_velocity_max = 38.0
	mat.gravity = Vector3(0.0, -1.4, 0.0)
	mat.scale_min = 0.6
	mat.scale_max = 1.6
	mat.turbulence_enabled = true
	mat.turbulence_noise_strength = 2.6
	mat.turbulence_noise_scale = 1.6
	mat.turbulence_influence_min = 0.10
	mat.turbulence_influence_max = 0.40

	# Estrias tumbadas, alineadas con la velocidad, igual que la lluvia
	# pero horizontales por serlo la velocidad.
	p.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Z_BILLBOARD_Y_TO_VELOCITY
	var quad := QuadMesh.new()
	# Cortas y finas. Con 1,5 de largo las estrias se leian como PAJAS
	# sueltas cruzando el encuadre, no como arena en suspension: lo que
	# hace que parezca arena es la cantidad, no el tamano de cada grano.
	quad.size = Vector2(0.022, 0.5)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.albedo_texture = SPRITE.estria()
	qm.albedo_color = Color(0.88, 0.70, 0.44, 0.22)
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	return p


# Motas que flotan: polvo en la sabana, esporas en el pantano y en el
# bosque de setas, polen en la pradera. Casi quietas -van a la deriva-,
# que es lo que las distingue de la arena que arrastra el viento.
func _capa_motas() -> GPUParticles3D:
	var p := _base_particulas(MOTAS, Vector3(30.0, 10.0, 30.0), 8.0)
	var mat: ParticleProcessMaterial = p.process_material
	mat.direction = Vector3(1.0, 0.2, 0.0)
	mat.spread = 180.0
	mat.initial_velocity_min = 0.2
	mat.initial_velocity_max = 0.9
	mat.gravity = Vector3(0.0, -0.05, 0.0)
	mat.scale_min = 0.5
	mat.scale_max = 1.4
	mat.turbulence_enabled = true
	mat.turbulence_noise_strength = 1.2
	mat.turbulence_noise_scale = 3.0
	mat.turbulence_influence_min = 0.05
	mat.turbulence_influence_max = 0.20
	var quad := QuadMesh.new()
	quad.size = Vector2(0.11, 0.11)
	_mat_motas = StandardMaterial3D.new()
	_mat_motas.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat_motas.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_mat_motas.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	_mat_motas.albedo_texture = SPRITE.punto()
	_mat_motas.albedo_color = Color(1.0, 1.0, 1.0, 0.8)
	_mat_motas.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_motas.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = _mat_motas
	p.draw_pass_1 = quad
	return p


# Luciernagas: puntos de luz que se encienden y se apagan mientras
# vagan a ras de suelo. El parpadeo sale de la rampa de color sobre la
# vida de cada una (varios pulsos), y la luz de la EMISION, no del albedo:
# asi pasan del umbral del resplandor del entorno y tienen halo.
func _capa_luciernagas() -> GPUParticles3D:
	var p := _base_particulas(LUCIERNAGAS, Vector3(18.0, 3.0, 18.0), 7.0)
	# En el MUNDO, al contrario que la nieve o el polvo: una luciernaga vive
	# en su sitio. Locales al emisor -que va pegado a la camara- se movian
	# con quien mira. El emisor sigue a la camara y va sembrando las nuevas
	# alrededor; las que se quedan atras se apagan al terminar su vida.
	p.local_coords = false
	var mat: ParticleProcessMaterial = p.process_material
	mat.direction = Vector3(1.0, 0.1, 0.0)
	mat.spread = 180.0
	mat.initial_velocity_min = 0.3
	mat.initial_velocity_max = 1.1
	mat.gravity = Vector3.ZERO
	mat.scale_min = 0.7
	mat.scale_max = 1.3
	mat.turbulence_enabled = true
	mat.turbulence_noise_strength = 2.0
	mat.turbulence_noise_scale = 2.2
	mat.turbulence_influence_min = 0.15
	mat.turbulence_influence_max = 0.35
	var rampa := Gradient.new()
	rampa.offsets = PackedFloat32Array([0.0, 0.10, 0.22, 0.34, 0.46, 0.60, 0.72, 0.86, 1.0])
	rampa.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.05),
		Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.9), Color(1, 1, 1, 0.1), Color(1, 1, 1, 0.0),
		Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.0)])
	var tex := GradientTexture1D.new()
	tex.gradient = rampa
	mat.color_ramp = tex
	var quad := QuadMesh.new()
	# Con 0,10 y energia 6 a pocos metros eran puntos de un pixel.
	quad.size = Vector2(0.18, 0.18)
	var qm := StandardMaterial3D.new()
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	qm.vertex_color_use_as_albedo = true
	qm.albedo_color = Color(0.0, 0.0, 0.0, 1.0)
	qm.albedo_texture = SPRITE.punto()
	qm.emission_enabled = true
	qm.emission = Color(0.80, 1.0, 0.35)
	qm.emission_energy_multiplier = 12.0
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad
	return p


# ------------------------------------------------------------
#  Clasificacion del bioma
# ------------------------------------------------------------

# Devuelve los pesos del bioma en la direccion `n`, con las MISMAS
# reglas que planet_biomes.gdshader: latitud para el clima, altura sobre
# el mar en unidades de mundo para el relieve.
#
# No incluye el ruido que el shader suma a esos umbrales para romper el
# borde. Aqui sobra: el ruido desdibuja la FRONTERA en el suelo, y lo
# que decide el color del aire es la comarca, que ya se promedia sobre
# medio kilometro.
#
# La altura se mide como en un planeta de 7000 (bioma_escala del shader):
# en uno mayor el relieve crece con el radio y los umbrales en metros
# dejaban casi todo el continente en la roca.
#
# `extra`: el planeta tiene las comarcas de BiomasExtra.gd. Ocupan la
# tierra baja (lo que seria verde o desierto) y, la aurora, tambien la
# nieve: su cielo verde manda en toda la comarca.
static func clasifica(n: Vector3, semilla: float, nivel_mar: float,
		radio: float, linea_nieve: float, extra: bool = false) -> Dictionary:
	var lat := absf(n.y)
	var elev: float = TERRENO.elevation(n, semilla, radio)
	var alt := (elev - nivel_mar) * (7000.0 * TERRENO.AMPLITUDE_RATIO)

	var agua := 1.0 - smoothstep(-2.0, 10.0, alt)

	# Cinturon arido a media latitud, como el de los desiertos reales.
	var arid := smoothstep(0.16, 0.38, lat) * (1.0 - smoothstep(0.40, 0.62, lat))
	arid = clampf(arid * 1.35, 0.0, 1.0)
	# La altura reseca hacia estepa: por encima de la linea de arbolado
	# ya no hay dunas que levantar.
	var desierto := arid * (1.0 - smoothstep(40.0, 120.0, alt))

	# La cota de nieve baja con la latitud: en el ecuador solo nieva en
	# las cumbres, cerca del polo nieva al nivel del mar.
	var cota := lerpf(210.0, -20.0, smoothstep(linea_nieve - 0.45, linea_nieve + 0.18, lat))
	var nieve := smoothstep(cota, cota + 45.0, alt)
	var roca := smoothstep(105.0, 165.0, alt)

	# Orden de prelacion: el agua tapa todo lo demas, la nieve tapa la
	# roca y el desierto.
	var seco := 1.0 - agua
	nieve *= seco
	roca *= seco * (1.0 - nieve)
	desierto *= seco * (1.0 - nieve)
	var verde := maxf(0.0, 1.0 - agua - nieve - roca - desierto)
	var r := pesos_vacios()
	r["nieve"] = nieve
	r["desierto"] = desierto
	r["agua"] = agua
	r["roca"] = roca
	r["verde"] = verde
	if not extra:
		return r
	var w: PackedFloat32Array = BX.pesos(n, semilla)
	var e := 0.0
	var en_nieve := 0.0
	var libre := verde + desierto
	for t in range(BX.NT):
		if w[t] <= 0.0:
			continue
		e += w[t]
		r[BX.CLAVES[t]] = w[t] * libre
		# Las que viven tambien en la nieve (la aurora, el hielo azul): su
		# aire manda en toda la comarca.
		if BX.def(t).get("nieve", false):
			r[BX.CLAVES[t]] = float(r[BX.CLAVES[t]]) + w[t] * nieve
			en_nieve += w[t]
	if e <= 0.0005:
		return r
	r["nieve"] = nieve * (1.0 - en_nieve)
	r["verde"] = verde * (1.0 - e)
	r["desierto"] = desierto * (1.0 - e)
	return r


# Todas las claves, a cero: los cinco biomas de siempre y cada comarca.
static func pesos_vacios() -> Dictionary:
	var r := {"nieve": 0.0, "desierto": 0.0, "agua": 0.0, "roca": 0.0, "verde": 1.0}
	for k in BX.CLAVES:
		r[k] = 0.0
	return r


# El aire de una comarca: el de PALETA para las cinco de siempre, el del
# catalogo para las demas.
static func aire_comarca(t: int) -> Dictionary:
	var clave: String = BX.CLAVES[t]
	if PALETA.has(clave):
		return PALETA[clave]
	return BX.def(t).get("aire", PALETA["verde"])


# Promedio de la comarca: el punto de la nave mas cuatro alrededor.
static func clasifica_comarca(n: Vector3, semilla: float, nivel_mar: float,
		radio: float, linea_nieve: float, extra: bool = false) -> Dictionary:
	var eje := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(n).normalized()
	var b := n.cross(t)
	var paso := MUESTREO / maxf(radio, 1.0)

	var suma := {}
	var dirs: Array[Vector3] = [n, (n + t * paso).normalized(), (n - t * paso).normalized(),
		(n + b * paso).normalized(), (n - b * paso).normalized()]
	# El punto bajo la nave pesa doble: es el que se esta mirando.
	var pesos: Array[float] = [2.0, 1.0, 1.0, 1.0, 1.0]
	var total := 0.0
	for i in dirs.size():
		var p: Dictionary = clasifica(dirs[i], semilla, nivel_mar, radio, linea_nieve, extra)
		for k in p:
			suma[k] = float(suma.get(k, 0.0)) + float(p[k]) * pesos[i]
		total += pesos[i]
	for k in suma:
		suma[k] = float(suma[k]) / total
	return suma


# ------------------------------------------------------------
#  Estado
# ------------------------------------------------------------

# pesos: salida de clasifica_comarca.  altitud: sobre el suelo.
# arriba: vertical local.  volcanico: cambia la sustancia, no el bioma.
func set_ambiente(pesos: Dictionary, altitud: float, arriba: Vector3,
		volcanico: bool, inmediato: bool = false) -> void:
	_objetivo = pesos
	_volcanico = volcanico
	_altitud = maxf(altitud, 0.0)
	_fuerza_obj = clampf((TECHO - altitud) / maxf(TECHO - SUELO, 1.0), 0.0, 1.0)
	_cerca_obj = clampf((TECHO_PARTICULAS - altitud) / TECHO_PARTICULAS, 0.0, 1.0)
	if arriba.length_squared() > 0.5:
		_arriba = arriba.normalized()
	if inmediato:
		_pesos = pesos.duplicate()
		_fuerza = _fuerza_obj
		_cerca = _cerca_obj
		# Y se tiran las particulas que quedasen vivas del estado
		# anterior. Apagar el emisor no las borra: siguen su vida entera
		# -siete segundos los copos- y, al ser locales al emisor, viajan
		# con la camara. En el banco de fotos eso ponia a nevar en mitad
		# del desierto.
		if _nieve:
			_nieve.restart()
		if _arena:
			_arena.restart()
		if _motas:
			_motas.restart()
		if _luciernagas:
			_luciernagas.restart()
		_noche = _noche_aqui()


func apaga() -> void:
	_fuerza_obj = 0.0


# Tinte de largo alcance del bioma dominante, para la calima del
# planeta. Lo consulta ShipController, que es quien tiene el material.
func calima() -> Color:
	var c := Color(0.0, 0.0, 0.0)
	var peso := 0.0
	for k in _pesos:
		var p := float(_pesos[k])
		if p <= 0.0:
			continue
		var pal: Dictionary = _paleta(str(k))
		c += Color(pal["calima"]) * p
		peso += p
	if peso <= 0.001:
		return Color(0.30, 0.52, 0.82)
	var r := c / peso
	var e_c := _tormenta + _llovizna + _ventisca
	if e_c > 0.001:
		var c_e := (Color(0.80, 0.60, 0.38) * _tormenta + Color(0.62, 0.70, 0.66) * _llovizna
			+ Color(0.92, 0.95, 0.97) * _ventisca) / e_c
		r = r.lerp(c_e, clampf(e_c, 0.0, 1.0) * 0.8)
	# El terreno reescala la calima al brillo de SU cielo (planet_biomes): lo
	# que llega es el tono y la saturacion, por eso los colores densos van
	# saturados y tiran fuerte (con 0,6 y colores suaves, la lava daba lavanda).
	return r.lerp(color_denso(), minf(espesor() * 1.4, 0.9))


# 0..1: cuanto se espesa aqui el aire con el bioma (1 = la nieve), por la
# fuerza del ambiente, que se apaga al subir.
func espesor() -> float:
	if _sin_bruma_bioma:
		return 0.0
	var e := 0.0
	for k in _pesos:
		var p := float(_pesos[k])
		if p > 0.0:
			e += p * float(_paleta(str(k)).get("espeso", 0.0))
	return clampf(e / ESPESO_MAX, 0.0, 1.0) * _fuerza


# Color de la bruma espesa: la media de los biomas pesada por su espesor
# (un poco de nieve no blanquea un desierto).
func color_denso() -> Color:
	var c := Color(0.0, 0.0, 0.0)
	var w := 0.0
	for k in _pesos:
		var p := float(_pesos[k])
		var pal: Dictionary = _paleta(str(k))
		if p <= 0.0 or not pal.has("denso"):
			continue
		var pw := p * float(pal.get("espeso", 0.0))
		c += Color(pal["denso"]) * pw
		w += pw
	if w <= 0.001:
		return Color(0.80, 0.86, 0.94)
	var r := c / w
	r.a = 1.0
	return r


# Tinte del cielo de las comarcas que lo piden (pantano, setas, aurora).
# Alfa = cuanto pesan: fuera de ellas, el cielo del planeta.
func cielo() -> Color:
	var c := Color(0.0, 0.0, 0.0, 0.0)
	var peso := 0.0
	for k in _pesos:
		var p := float(_pesos[k])
		var pal: Dictionary = _paleta(str(k))
		if p <= 0.0 or not pal.has("cielo"):
			continue
		c += Color(pal["cielo"]) * p
		peso += p
	if peso <= 0.001:
		return Color(0.0, 0.0, 0.0, 0.0)
	var r := c / peso
	r.a = clampf(peso, 0.0, 1.0)
	return r


# Cuanto pesa la comarca de aurora aqui. Para las cortinas del cielo
# (atmosphere.gdshader); la noche la decide el propio shader.
func aurora() -> float:
	return clampf(float(_pesos.get("aurora", 0.0)), 0.0, 1.0)


func noche() -> float:
	return _noche


# Distancia de la calima del TERRENO (haze_distance del shader de biomas).
# El terreno no recibe la niebla del motor (fog_disabled: lleva la suya),
# asi que un episodio que solo espesase el FogVolume teñia los arboles y
# dejaba el suelo limpio. Se acorta su calima con el episodio.
const BRUMA_BASE := 600.0

func bruma_distancia() -> float:
	return BRUMA_BASE / (1.0 + _tormenta * 5.0 + _llovizna * 1.8 + _ventisca * 6.0
		+ espesor() * ESPESO_MAX)


# Altura de la capa de calima (haze_scale_height): el episodio la engorda.
func bruma_altura() -> float:
	return 180.0 * (1.0 + _tormenta * 4.0 + _llovizna * 0.8 + _ventisca * 2.5
		+ espesor() * BRUMA_CAPA)


func tormenta() -> float:
	return _tormenta


func llovizna() -> float:
	return _llovizna


func ventisca() -> float:
	return _ventisca


# 0..1: cuanto episodio hay ahora para un tipo de comarca.
func _evento(tipo: String) -> float:
	if clima_forzado >= 0.0:
		return clima_forzado
	return evento_en(int(CLIMA_TIPOS.get(tipo, 0)), Time.get_unix_time_from_system())


static func evento_en(tipo: int, t_unix: float) -> float:
	var ventana := floorf(t_unix / Ajustes.f("clima_ventana_s", CLIMA_VENTANA))
	var h := fposmod(sin((ventana + float(tipo) * 37.0) * 12.9898) * 43758.5453, 1.0)
	if h > Ajustes.f("clima_prob", CLIMA_PROB):
		return 0.0
	var fase := fposmod(t_unix, Ajustes.f("clima_ventana_s", CLIMA_VENTANA)) / Ajustes.f("clima_ventana_s", CLIMA_VENTANA)
	# Sube y baja dentro de la ventana; meseta en el centro.
	var forma := clampf(sin(fase * PI) * 1.6, 0.0, 1.0)
	return forma * lerpf(0.6, 1.0, h / Ajustes.f("clima_prob", CLIMA_PROB))


# El clima EN UN SITIO, para el juego (no para la vista): los pesos de
# comarca de BiomasExtra, plegados a las tres de clima, por el episodio.
# Es la cuenta de server/clima.js (Clima.en); sin el terreno de clasifica,
# para que servidor y cliente digan lo mismo. tests/clima_paridad.js.
# {tormenta, llovizna, ventisca}; todo a 0 sin comarcas.
static func clima_en(n: Vector3, semilla: float, t_unix: float, extra: bool = true) -> Dictionary:
	var out := {"tormenta": 0.0, "llovizna": 0.0, "ventisca": 0.0}
	if not extra:
		return out
	var w: PackedFloat32Array = BX.pesos(n.normalized(), semilla)
	var d := {}
	for t in range(BX.NT):
		d[BX.CLAVES[t]] = float(w[t])
	var pc := BX.pliega(d)
	out["tormenta"] = float(pc.get("sabana", 0.0)) * evento_en(int(CLIMA_TIPOS["sabana"]), t_unix)
	out["llovizna"] = float(pc.get("pantano", 0.0)) * evento_en(int(CLIMA_TIPOS["pantano"]), t_unix)
	out["ventisca"] = float(pc.get("aurora", 0.0)) * evento_en(int(CLIMA_TIPOS["aurora"]), t_unix)
	return out


# Lo que les queda al radar del speeder y al escaner de salvamento con esa
# ventisca (1 = todo). Clima.mermaRadar en el servidor.
const VENTISCA_RADAR := 0.35

static func merma_radar(ventisca: float) -> float:
	return 1.0 - clampf(ventisca, 0.0, 1.0) * (1.0 - Ajustes.f("clima_ventisca_radar", VENTISCA_RADAR))


# Atajo: la merma del radar en la posicion `pos` (mundo) sobre `planeta`.
static func merma_radar_en(planeta: Node3D, pos: Vector3) -> float:
	if planeta == null or not is_instance_valid(planeta):
		return 1.0
	var extra: bool = bool(planeta.get("biomas_extra")) if planeta.get("biomas_extra") != null else false
	if not extra:
		return 1.0
	var semilla: float = float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var c := clima_en(pos - planeta.global_position, semilla, Time.get_unix_time_from_system(), true)
	return merma_radar(float(c["ventisca"]))


# Noche en el sitio: la vertical local contra la estrella. El mismo corte
# que el brillo de la flora (vegetacion_viento.gdshader).
func _noche_aqui() -> float:
	var s := dir_sol
	if s == Vector3.ZERO:
		var star := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
		if star == null:
			return 0.0
		s = star.global_transform.basis.z
	return 1.0 - smoothstep(-0.20, 0.08, _arriba.dot(s.normalized()))


func fuerza() -> float:
	return _fuerza


func pesos() -> Dictionary:
	return _pesos


# Que color del suelo pinta cada bioma de PALETA. Es lo que se compara
# entre la paleta del planeta y la de su tipo para mover el aire.
const SUELO_DE_BIOMA := {
	"verde": "lowland_color", "desierto": "desert_color", "roca": "rock_color",
	"nieve": "ice_color", "agua": "shallow_water_color",
}


# Niebla y calima para un planeta con paleta propia (ShipController.paleta()).
#
# No se inventan colores nuevos. La niebla hecha a mano de cada bioma guarda
# un desfase DISEÑADO con el color de su suelo (la del bosque es verde
# azulada sobre un suelo verde). Ese desfase se conserva: la niebla nueva es
# la cromaticidad del suelo nuevo mas el mismo desfase, con el brillo de la
# de serie. Encima, algo de lo que ha cambiado el cielo. Con la paleta de
# serie todo se anula y sale PALETA exacta.
#
# Dos intentos peores, medidos en tests/perfil_planeta.gd sobre Luuman V
# (bosque rosa-purpura):
#   - girar el TONO de la niebla lo que giro el del suelo: niebla amarilla.
#     El desfase de tono verde->verde azulado, aplicado a un rosa, cae en
#     el amarillo.
#   - SUMAR en RGB la diferencia del suelo: la niebla quedaba a 0,300 de su
#     bosque en cromaticidad, cuando la de serie esta a 0,193 del suyo. La
#     niebla es mas brillante que el suelo, y sumar la misma cantidad a un
#     color claro lo mueve menos.
#
# [peso del suelo, peso del cielo] de cada campo.
#
# La calima NO sigue al cielo, a proposito: en planet_biomes.gdshader no es
# un color sino un TINTE sobre el cielo del propio planeta, medido contra
# HAZE_NEUTRO ("sin tinte = el cielo tal cual"). El shader ya recibe el
# cielo de la receta; si la calima se moviera tambien con el, el cambio de
# cielo se aplicaria dos veces. Solo lleva lo que aporta su suelo.
#
# La niebla cercana (un FogVolume, color absoluto) si toma algo del cielo:
# es aire iluminado por el.
const DERIVA := {"niebla": [1.0, 0.25], "calima": [0.6, 0.0], "denso": [0.8, 0.0]}


static func _croma(c: Color) -> Vector3:
	var t := maxf(c.r + c.g + c.b, 0.001)
	return Vector3(c.r, c.g, c.b) / t


static func deriva_paleta(suelo: Dictionary, referencia: Dictionary, volcanico: bool,
		cielo: Color = Color(0.22, 0.55, 1.0), cielo_ref: Color = Color(0.22, 0.55, 1.0)) -> Dictionary:
	var out := {}
	var d_cielo := _croma(cielo) - _croma(cielo_ref)
	for bioma in SUELO_DE_BIOMA:
		var clave: String = SUELO_DE_BIOMA[bioma]
		if not suelo.has(clave) or not referencia.has(clave):
			continue
		# El "mar" de un volcanico es lava: su aire no sale del color del agua.
		if volcanico and bioma == "agua":
			continue
		var base: Dictionary = PALETA_VOLCANICA[bioma] if volcanico and PALETA_VOLCANICA.has(bioma) else PALETA[bioma]
		var d_suelo := _croma(suelo[clave]) - _croma(referencia[clave])
		var nuevo := base.duplicate()
		for campo in DERIVA:
			if not base.has(campo):
				continue
			var k: Array = DERIVA[campo]
			var c: Color = base[campo]
			var cr := _croma(c) + d_suelo * float(k[0]) + d_cielo * float(k[1])
			cr = Vector3(maxf(cr.x, 0.0), maxf(cr.y, 0.0), maxf(cr.z, 0.0))
			cr /= maxf(cr.x + cr.y + cr.z, 0.001)
			var rgb := cr * (c.r + c.g + c.b)
			# Sin pasarse de 1 en ningun canal: se baja entero, sin
			# cambiar la cromaticidad.
			var tope := maxf(rgb.x, maxf(rgb.y, rgb.z))
			if tope > 1.0:
				rgb /= tope
			nuevo[campo] = Color(rgb.x, rgb.y, rgb.z)
		out[bioma] = nuevo
	return out


# El aire de las comarcas, con el mismo giro de tono que su suelo
# (BiomasExtra.gira): la niebla del pantano de un exotico purpura no es verde.
static func gira_comarcas(out: Dictionary, semilla: float) -> void:
	if absf(BX.config(semilla).tono) < 0.0005:
		return
	for t in range(BX.NT):
		var base: Dictionary = aire_comarca(t)
		var nuevo := base.duplicate()
		for campo in ["niebla", "calima", "denso", "cielo", "motas"]:
			if base.has(campo):
				nuevo[campo] = BX.gira(base[campo], semilla, t)
		out[BX.CLAVES[t]] = nuevo


func set_paleta_planeta(p: Dictionary) -> void:
	_paleta_planeta = p


func _paleta(clave: String) -> Dictionary:
	if _paleta_planeta.has(clave):
		return _paleta_planeta[clave]
	if _volcanico and PALETA_VOLCANICA.has(clave):
		return PALETA_VOLCANICA[clave]
	if PALETA.has(clave):
		return PALETA[clave]
	return aire_comarca(BX.indice(clave))


func _process(delta: float) -> void:
	# Guarda por si _ready aun no ha corrido: en un banco que construye
	# el arbol a mano, _process puede llamarse antes de que el nodo haya
	# entrado en el arbol, y entonces las capas todavia no existen.
	if _nieve == null or _arena == null or _motas == null or _luciernagas == null:
		return
	var k := clampf(delta / SUAVIZADO, 0.0, 1.0)
	for c in _pesos:
		_pesos[c] = lerpf(float(_pesos[c]), float(_objetivo.get(c, 0.0)), k)
	_fuerza = move_toward(_fuerza, _fuerza_obj, delta / SUAVIZADO)
	_cerca = move_toward(_cerca, _cerca_obj, delta / SUAVIZADO)

	var activo := _fuerza > 0.01
	visible = activo
	if not activo:
		_nieve.emitting = false
		_arena.emitting = false
		_motas.emitting = false
		_luciernagas.emitting = false
		_mat_niebla.density = 0.0
		return

	var cam := get_viewport().get_camera_3d()
	if cam == null:
		visible = false
		return

	# Transporte paralelo de la base. Reconstruirla desde un eje fijo del
	# mundo la hace girar sola al desplazarse por el planeta, y con las
	# particulas locales al emisor ese giro arrastra el efecto entero.
	_der = _der - _arriba * _der.dot(_arriba)
	if _der.length_squared() < 0.0001:
		var eje := Vector3.RIGHT if absf(_arriba.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		_der = eje.cross(_arriba)
	_der = _der.normalized()
	var ade := _arriba.cross(_der)
	global_transform = Transform3D(Basis(_der, _arriba, ade), cam.global_position)

	# --- Niebla cercana ---
	var color := Color(0.0, 0.0, 0.0)
	var densidad := 0.0
	for c in _pesos:
		var p := float(_pesos[c])
		if p <= 0.0:
			continue
		var pal: Dictionary = _paleta(str(c))
		color += Color(pal["niebla"]) * p
		densidad += float(pal["densidad"]) * p
	# Clima de la comarca: espesa y tiñe la niebla. Las comarcas nuevas,
	# con el de la que heredan (BiomasExtra.pliega).
	var pc := BX.pliega(_pesos)
	_tormenta = float(pc["sabana"]) * _evento("sabana")
	_llovizna = float(pc["pantano"]) * _evento("pantano")
	_ventisca = float(pc["aurora"]) * _evento("aurora")
	densidad += _tormenta * 0.055 + _llovizna * 0.035 + _ventisca * 0.070
	var extra_c := _tormenta + _llovizna + _ventisca
	if extra_c > 0.001:
		var c_clima := (Color(0.80, 0.58, 0.36) * _tormenta + Color(0.55, 0.66, 0.60) * _llovizna
			+ Color(0.86, 0.92, 0.95) * _ventisca) / extra_c
		color = color.lerp(c_clima, clampf(extra_c, 0.0, 1.0) * 0.7)
	# Bruma del bioma: la niebla cercana, hacia su color denso (misma densidad).
	var esp_d := 0.0 if _fuerza <= 0.001 else espesor() / _fuerza
	color = color.lerp(color_denso(), esp_d * 0.5)
	_mat_niebla.albedo = color
	_mat_niebla.density = densidad * _fuerza
	var emite_clima := extra_c
	# Una pizca de emision propia. La niebla del entorno de este juego
	# esta poco iluminada a proposito -el vacio no tiene aire que
	# encender-, asi que una capa que dependa solo de las luces sale
	# gris. Poca: subiendola, la niebla brilla tambien en la cara
	# nocturna del planeta y se ve como un halo pegado a la camara.
	# Con episodio, bastante mas: una niebla densa que solo dependa de la luz
	# OSCURECE lo que envuelve (los baobabs salian siluetas negras en vez de
	# perderse en una calima dorada). El polvo, la bruma y la nieve en el
	# aire dispersan la luz: brillan.
	_mat_niebla.emission = color * (0.05 + 0.55 * clampf(emite_clima, 0.0, 1.0))

	# --- Particulas ---
	# Solo pesan donde el bioma manda de verdad. Cuatro copos sobre una
	# estepa no dicen "frio", dicen "hay basura en pantalla".
	# La aurora nieva como la nieve.
	var pn := clampf((float(pc["nieve"]) + float(pc["aurora"]) - 0.35) / 0.45, 0.0, 1.0) * _cerca
	# Ventisca: nieve a tope y empujada de lado; tormenta: arena a tope.
	pn = maxf(pn, _ventisca * _cerca)
	var m_n := _nieve.process_material as ParticleProcessMaterial
	m_n.gravity = Vector3(_ventisca * 14.0, -2.0, 0.0)
	var pa := clampf((float(pc["desierto"]) - 0.35) / 0.45, 0.0, 1.0) * _cerca
	pa = maxf(pa, _tormenta * _cerca)
	_nieve.emitting = pn > 0.02
	_arena.emitting = pa > 0.02
	# amount_ratio cambia la emision SIN reiniciar el sistema: tocar
	# `amount` vacia el buffer y el efecto parpadea.
	_nieve.amount_ratio = pn
	_arena.amount_ratio = pa
	# Motas: color medio de las comarcas que las tienen.
	var c_m := Color(0.0, 0.0, 0.0, 0.0)
	var w_m := 0.0
	for c in _pesos:
		var pal_m: Dictionary = _paleta(str(c))
		var p_m := float(_pesos[c])
		if p_m <= 0.0 or not pal_m.has("motas"):
			continue
		c_m += Color(pal_m["motas"]) * p_m
		w_m += p_m
	var pm := clampf((w_m - 0.30) / 0.45, 0.0, 1.0) * _cerca
	_motas.emitting = pm > 0.02
	_motas.amount_ratio = pm
	if w_m > 0.001:
		var c_mm: Color = c_m / w_m
		# Las motas son SIN SOMBREAR: de noche brillaban igual que a pleno sol,
		# bolas de luz que parecian luciernagas. El polvo y el polen se apagan;
		# las esporas de las setas, que son bioluminiscentes, no.
		var luz := float(_pesos["setas"])
		for t in range(5, BX.NT):
			if BX.def(t).get("luz_propia", false):
				luz += float(_pesos[BX.CLAVES[t]])
		var luz_propia := clampf(luz / w_m, 0.0, 1.0)
		c_mm.a *= lerpf(1.0, 0.12, _noche * (1.0 - luz_propia))
		_mat_motas.albedo_color = c_mm

	# Las cajas se adelantan en la direccion de la mirada: centradas en
	# la camara, media ventisca queda detras, donde no se ve.
	var mira := -cam.global_basis.z
	_nieve.position = Vector3(0.0, 9.0, 0.0) + to_local(cam.global_position + mira * 9.0)
	_arena.position = Vector3(0.0, 2.0, 0.0) + to_local(cam.global_position + mira * 12.0)
	_motas.position = Vector3(0.0, 3.0, 0.0) + to_local(cam.global_position + mira * 10.0)
	# Luciernagas: de noche, en el pantano y la pradera (y alguna entre las
	# setas), solo a ras de suelo. Y unas pocas en el verde de siempre: sin
	# ellas, en los planetas sin comarcas -la mayoria de los generados- la
	# noche no tenia nada vivo. Con todo el peso en verde salen a un tercio
	# de las del pantano.
	_noche = move_toward(_noche, _noche_aqui(), delta / SUAVIZADO)
	var w_l := float(_pesos["pantano"]) + float(_pesos["pradera"]) + float(_pesos["setas"]) * 0.5 \
		+ float(_pesos["verde"]) * LUCIERNAGAS_VERDE
	for t in range(5, BX.NT):
		w_l += float(_pesos[BX.CLAVES[t]]) * float(BX.def(t).get("luciernagas", 0.0))
	var bajo := clampf((TECHO_LUCIERNAGAS - _altitud) / TECHO_LUCIERNAGAS, 0.0, 1.0)
	var pl := clampf((w_l - 0.30) / 0.45, 0.0, 1.0) * _noche * bajo
	_luciernagas.emitting = pl > 0.02
	_luciernagas.amount_ratio = pl
	_luciernagas.position = Vector3(0.0, 0.5, 0.0) + to_local(cam.global_position + mira * 8.0)
	# La niebla es una CAPA PEGADA AL SUELO, no una burbuja alrededor de
	# la camara. Centrada en la camara, a 900 u de altura llenaba el
	# encuadre entero -cielo y espacio negro incluidos- de un velo del
	# color del bioma: sobre un desierto salia un cielo marron. Bajando
	# la caja con la altitud, al subir se deja debajo y a partir de unos
	# 400 u ni siquiera entra en el alcance de la niebla volumetrica del
	# entorno, que es justo el comportamiento que se quiere.
	var techo_capa: float = _niebla.size.y * 0.5 - 20.0
	_niebla.position = to_local(cam.global_position) 		+ Vector3(0.0, techo_capa - _altitud, 0.0)
