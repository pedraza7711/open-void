extends Node

# ============================================================
#  LUZ DEL SITIO
#
#  La escena tiene una iluminacion pensada para el ESPACIO: la estrella,
#  mas dos luces direccionales azuladas de relleno y de contorno que dan
#  volumen a las naves contra el negro. Posado en un planeta esas dos
#  luces seguian ahi, llegando desde direcciones fijas que nada tienen que
#  ver con el cielo del sitio: las laderas en sombra salian AZULES, y a
#  contraluz el paisaje era una lamina marino en vez de capas de siluetas
#  calidas. Tampoco habia hora: la estrella tenia el mismo color blanco al
#  mediodia que rozando el horizonte, y en la cara nocturna seguia
#  alumbrando desde "debajo del suelo" todo lo que no fuera terreno.
#
#  Aqui se reparte la luz segun DONDE esta la camara:
#
#    - Cerca de la superficie (peso `cerca`, 1 a ras de suelo, 0 por
#      encima de la atmosfera) las luces de relleno y contorno se apagan
#      casi del todo y la luz ambiente toma el color del cielo del sitio.
#    - La estrella se tiñe con la altura del sol sobre el horizonte LOCAL:
#      blanca arriba, dorada rozando el horizonte, y se apaga al ponerse.
#
#  En el espacio (`cerca` = 0) todo vuelve EXACTAMENTE a los valores
#  originales, que se leen al configurar: la iluminacion de las naves en
#  el vacio no cambia en nada.
#
#  La cuenta del color del cielo es la version GDScript de
#  shaders/cielo_planeta.gdshaderinc (cp_dia, cp_dorado y los colores de
#  cenit/horizonte). Si se cambia una, cambiar la otra.
# ============================================================

const SC := preload("res://scripts/ShipController.gd")
# Bajo techo (una cueva): CuevasPlaneta.bajo_techo, de 0 a 1.
const CUEVAS := preload("res://scripts/CuevasPlaneta.gd")

# Por debajo de esto, a plena carga; por encima de TECHO, nada. La concha
# de atmosfera llega a ~950 sobre el radio base; las nubes, a ~500.
const SUELO := 500.0
const TECHO := 2200.0

# Cuanto queda de las luces de relleno/contorno a ras de suelo.
const RESTO_RELLENO := 0.12
# Color de la estrella rozando el horizonte.
const SOL_DORADO := Color(1.0, 0.72, 0.50)
# Luz ambiente a ras de suelo (energia del Environment), de dia.
# Alta a proposito: con 0.55 una ladera en sombra salia casi negra, siete
# veces mas oscura que la de al lado al sol, y con 1.0 todavia seis (el
# color de cielo que multiplica ronda 0.45 de luminancia, contra 2.6 de la
# estrella). Al aire libre el cielo entero alumbra la sombra: sol y cielo
# andan en 3-4 a 1.
const AMBIENTE_DIA := 1.6
const AMBIENTE_NOCHE := 0.10
# Bajo techo (una cueva): un ambiente gris frío propio, para que el túnel no quede negro del todo sin
# linterna (los hongos y los cristales alumbran aparte).
const AMBIENTE_CUEVA := 1.1
const COLOR_CUEVA := Color(0.42, 0.46, 0.55)
# Niebla del Environment a ras de suelo, para todo lo que NO es terreno
# (naves, edificios): el terreno lleva su propia bruma con altura y color de
# cielo, y la desactiva (fog_disabled). OJO: a las rocas y la vegetacion
# sembradas esta niebla NO les llegaba (con ella x100 una roca a 30 m seguia
# nitida); ahora llevan la bruma del terreno en su shader
# (vegetacion_viento.gdshader, con_bruma).
# 04/11/2026: de 600 a 2400 m (ajuste niebla_suelo_distancia). Con 600, sin la niebla volumetrica
# (F9), los edificios de una ciudad a 300-800 m salian blancos: la niebla los tapaba casi enteros, y
# oscurecer sus colores no cambiaba nada. Banco: tests/ciudad_cabina_real.gd.
const NIEBLA_DISTANCIA := 2400.0
# La de haze_scale_height en planet_biomes.gdshader.
const ESCALA_ALTURA := 180.0
# Cuanto de la luz ambiente es rebote calido del suelo y no cielo azul.
const REBOTE_SUELO := 0.45
# La niebla volumetrica de siempre, a contraluz, hacia un halo enorme
# alrededor del sol visto desde el suelo.
const RESTO_VOLUMETRICA := 0.5

var estrella: DirectionalLight3D
var relleno: DirectionalLight3D
var contorno: DirectionalLight3D
var entorno: Environment

# Valores originales (los del espacio).
var _e_color: Color
var _e_energia: float
var _e_volum: float
var _r_energia: float
var _c_energia: float
var _c_volum: float
var _amb_color: Color
var _amb_energia: float
var _amb_cielo: float
var _niebla_on: bool
var _niebla_dens: float
var _niebla_color: Color
var _niebla_energia: float
var _niebla_sol: float
var _niebla_cielo: float
var _niebla_modo: int
var _reflejo_fuente: int
var _configurado := false

# En el juego se busca solo la camara y el planeta; los bancos llaman a
# actualiza() a mano.
var automatico := true
var _main: Node = null
var _planeta: Node3D = null
var _busca_en := 0.0

# Ultimos valores calculados, para los bancos de prueba.
var cerca := 0.0
var sol_alto := 1.0

# Bruma del bioma bajo la camara (AmbientePlaneta.espesor / color_denso, lo
# pone ShipController): la niebla de lo que no es terreno se espesa y toma
# el color del bioma igual que la calima del terreno -blanca en la nieve,
# naranja en el desierto, roja sobre la lava-, o las naves lejanas quedan
# nitidas sobre un suelo ya fundido con el cielo.
var espesor := 0.0
var color_denso := Color(0.93, 0.95, 0.98)
const BRUMA_NIEBLA := 1.6
const BRUMA_LUZ := 1.0


func configura(p_estrella: DirectionalLight3D, p_relleno: DirectionalLight3D,
		p_contorno: DirectionalLight3D, p_entorno: Environment) -> void:
	estrella = p_estrella
	relleno = p_relleno
	contorno = p_contorno
	entorno = p_entorno
	if estrella:
		_e_color = estrella.light_color
		_e_energia = estrella.light_energy
		_e_volum = estrella.light_volumetric_fog_energy
	if relleno:
		_r_energia = relleno.light_energy
	if contorno:
		_c_energia = contorno.light_energy
		_c_volum = contorno.light_volumetric_fog_energy
	if entorno:
		_amb_color = entorno.ambient_light_color
		_amb_energia = entorno.ambient_light_energy
		_amb_cielo = entorno.ambient_light_sky_contribution
		_niebla_on = entorno.fog_enabled
		_niebla_dens = entorno.fog_density
		_niebla_color = entorno.fog_light_color
		_niebla_energia = entorno.fog_light_energy
		_niebla_sol = entorno.fog_sun_scatter
		_niebla_cielo = entorno.fog_sky_affect
		_niebla_modo = entorno.fog_mode
		_reflejo_fuente = entorno.reflected_light_source
	_configurado = true


func _ready() -> void:
	if not automatico or _configurado:
		return
	_main = get_parent()
	var we := _main.get_node_or_null("WorldEnvironment") as WorldEnvironment
	configura(
		_main.get_node_or_null("StarLight") as DirectionalLight3D,
		_main.get_node_or_null("FillLight") as DirectionalLight3D,
		_main.get_node_or_null("RimLight") as DirectionalLight3D,
		we.environment if we else null)


func _process(delta: float) -> void:
	if not automatico or not _configurado:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	_busca_en -= delta
	if _busca_en <= 0.0 or not is_instance_valid(_planeta):
		_busca_en = 0.5
		_planeta = _planeta_cercano(cam.global_position)
	if not is_instance_valid(_planeta):
		actualiza(cam.global_position, Vector3.ZERO, -1.0, "")
		return
	var radio: float = float(_planeta.get("planet_radius")) if _planeta.get("planet_radius") != null else 7000.0
	var mar: float = float(_planeta.get("sea_level")) if _planeta.get("sea_level") != null else 0.3
	# El cielo del propio planeta: el de su perfil si es generado.
	var cielo_p: Array = _planeta.cielo() if _planeta.has_method("cielo") else []
	actualiza(cam.global_position, _planeta.global_position, radio, str(_planeta.get("planet_type")), mar, cielo_p)


func _planeta_cercano(desde: Vector3) -> Node3D:
	if _main == null or not ("active_ships" in _main):
		return null
	var mejor: Node3D = null
	var mejor_d := INF
	for n in _main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var d: float = (n as Node3D).global_position.distance_to(desde)
		if d < mejor_d:
			mejor_d = d
			mejor = n
	return mejor


# radio < 0: no hay planeta -> iluminacion del espacio tal cual.
# cielo: [dia, atardecer] del planeta. Vacio: el de su tipo.
func actualiza(cam_pos: Vector3, centro: Vector3, radio: float, tipo: String, mar: float = 0.3,
		cielo_p: Array = []) -> void:
	if not _configurado:
		return
	var sobre_mar := 0.0
	cerca = 0.0
	sol_alto = 1.0
	var arriba := Vector3.UP
	var to_sun := Vector3.UP
	if estrella:
		# La luz direccional alumbra hacia -Z: el sol esta hacia +Z.
		to_sun = estrella.global_transform.basis.z.normalized()
	if radio > 0.0:
		var rel := cam_pos - centro
		var alt := rel.length() - radio
		cerca = 1.0 - smoothstep(SUELO, TECHO, alt)
		# Altura sobre el nivel del mar, como la bruma del terreno
		# (PT_MIN_HEIGHT + mar * amplitud, ver planet_terrain.gdshaderinc).
		sobre_mar = maxf(rel.length() - (radio + 18.0 + mar * radio * 0.045), 0.0)
		arriba = rel.normalized()
		sol_alto = arriba.dot(to_sun)

	var dia := smoothstep(-0.22, 0.12, sol_alto)
	var dorado := smoothstep(-0.14, 0.02, sol_alto) * (1.0 - smoothstep(0.04, 0.38, sol_alto))
	# El sol se pone: detras del horizonte local ya no alumbra nada (antes
	# seguia iluminando naves y edificios desde debajo del suelo).
	var sol_visible := smoothstep(-0.10, 0.03, sol_alto)
	# Bajo techo (una cueva, CuevasPlaneta.gd): ni sol ni cielo, la luz de la noche y lo que alumbre
	# dentro (la linterna, los hongos, los cristales). `bajo_techo` va de 0 a 1 y lo pone quien cubre.
	dia *= 1.0 - CUEVAS.bajo_techo
	sol_visible *= 1.0 - CUEVAS.bajo_techo

	if estrella:
		var tinte := _e_color.lerp(SOL_DORADO, dorado)
		estrella.light_color = _e_color.lerp(tinte, cerca)
		estrella.light_energy = lerpf(_e_energia, _e_energia * sol_visible, cerca)
		estrella.light_volumetric_fog_energy = lerpf(_e_volum, _e_volum * sol_visible * RESTO_VOLUMETRICA, cerca)
	var resto := lerpf(1.0, RESTO_RELLENO, cerca)
	if relleno:
		relleno.light_energy = _r_energia * resto
	if contorno:
		contorno.light_energy = _c_energia * resto
		contorno.light_volumetric_fog_energy = _c_volum * resto

	if entorno:
		# Luz del cielo: la media entre cenit y horizonte de cp_cielo.
		var cielo: Array = cielo_p if cielo_p.size() == 2 else SC.colores_cielo(tipo if tipo != "" else "terrestrial")
		var atmo: Color = cielo[0]
		var cenit := atmo * 0.62
		var horiz := atmo.lerp(Color.WHITE, 0.58) * 0.95
		var cenit_d := (atmo * 0.42).lerp(Color(0.42, 0.40, 0.55), 0.35)
		var horiz_d := Color(0.80, 0.62, 0.60).lerp(cielo[1].lerp(Color(1.0, 0.80, 0.62), 0.45), 0.5) * 0.95
		var dia_c := cenit.lerp(horiz, 0.5).lerp(cenit_d.lerp(horiz_d, 0.5), dorado)
		var noche := Color(0.05, 0.07, 0.12)
		# El cielo solo, como luz ambiente, pintaba de azul saturado todo lo
		# que estaba a la sombra -las rocas vistas a contraluz salian
		# azules-. Al aire libre la sombra recibe tambien la luz que rebota
		# en el suelo, calida: se mezcla un rebote del color de la tierra con
		# la misma luminancia.
		var lum := dia_c.get_luminance()
		var rebote := Color(0.62, 0.54, 0.42) * (lum / 0.54)
		dia_c = dia_c.lerp(rebote, REBOTE_SUELO)
		var amb := noche.lerp(dia_c, dia)
		amb.a = 1.0
		entorno.ambient_light_color = _amb_color.lerp(amb, cerca)
		entorno.ambient_light_energy = lerpf(_amb_energia, lerpf(Ajustes.f("luz_ambiente_noche", AMBIENTE_NOCHE), Ajustes.f("luz_ambiente_dia", AMBIENTE_DIA), dia), cerca)
		# El cielo de fondo del Environment es la NEBULOSA del espacio: a ras
		# de suelo no debe teñir la luz ambiente.
		entorno.ambient_light_sky_contribution = lerpf(_amb_cielo, 0.0, cerca)
		var techo := CUEVAS.bajo_techo * cerca
		if techo > 0.0:
			entorno.ambient_light_color = entorno.ambient_light_color.lerp(COLOR_CUEVA, techo)
			entorno.ambient_light_energy = lerpf(entorno.ambient_light_energy, Ajustes.f("luz_ambiente_cueva", AMBIENTE_CUEVA), techo)

		# Reflejos: el cielo de fondo del Environment es la NEBULOSA del
		# espacio. A ras de suelo el agua (y todo lo brillante) reflejaba el
		# espacio en vez del cielo del planeta; el agua ya pinta su propio
		# reflejo del cielo (planet_biomes.gdshader, cp_cielo).
		entorno.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED 			if cerca > 0.5 else _reflejo_fuente

		# Niebla por distancia para lo que no es terreno, del color del
		# horizonte (el mismo hacia el que tiende la bruma del terreno).
		if cerca > 0.01:
			var horizonte := noche.lerp(horiz.lerp(horiz_d, dorado), dia)
			horizonte = horizonte.lerp(noche.lerp(color_denso, dia), espesor * 0.6)
			horizonte.a = 1.0
			entorno.fog_enabled = true
			entorno.fog_mode = Environment.FOG_MODE_EXPONENTIAL
			# Con la MISMA caida con la altura que la bruma del terreno
			# (haze_scale_height): con densidad fija, a 60 m de altura los
			# arboles de una ladera salian bastante mas palidos que el suelo
			# que pisan, y el bosque se veia gris azulado.
			# La bruma del bioma engorda tambien la capa, como la calima del terreno
			# (AmbientePlaneta.bruma_altura).
			entorno.fog_density = cerca * (1.0 + espesor * BRUMA_NIEBLA) \
				* exp(-sobre_mar / (ESCALA_ALTURA * (1.0 + espesor))) \
				/ maxf(Ajustes.f("niebla_suelo_distancia", NIEBLA_DISTANCIA), 1.0)
			entorno.fog_light_color = horizonte
			# El suelo al sol sale mucho mas brillante que este color con
			# energia 1: sin subirla, la niebla tiñe lo lejano de gris, no de
			# blanco. Por el brillo del color: un polvo rojo no se enciende.
			entorno.fog_light_energy = 1.0 + espesor * BRUMA_LUZ * dia 				* clampf(color_denso.get_luminance() / 0.9, 0.0, 1.0)
			entorno.fog_sun_scatter = 0.08 * dia
			# El fondo del Environment es la nebulosa: la niebla no la toca
			# (el cielo lo dibuja la concha de atmosfera, sin niebla).
			entorno.fog_sky_affect = 0.0
		else:
			entorno.fog_enabled = _niebla_on
			entorno.fog_mode = _niebla_modo
			entorno.fog_density = _niebla_dens
			entorno.fog_light_color = _niebla_color
			entorno.fog_light_energy = _niebla_energia
			entorno.fog_sun_scatter = _niebla_sol
			entorno.fog_sky_affect = _niebla_cielo


# Deja todo como estaba (al salir del arbol, o desde un banco).
func restaura() -> void:
	if not _configurado:
		return
	actualiza(Vector3.ZERO, Vector3.ZERO, -1.0, "")


func _exit_tree() -> void:
	restaura()
