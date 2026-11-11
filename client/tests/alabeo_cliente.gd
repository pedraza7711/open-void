extends SceneTree

# ALABEO DIBUJADO CONTRA EL HORIZONTE
#
# Se mide lo que ve el piloto: el angulo entre el "arriba" de la nave y la
# vertical del sitio donde esta, alrededor del eje del morro. Es la misma
# definicion que usa el servidor para su rotZ, asi que las dos cifras
# tienen que coincidir.
#
# NO se lee rotation_degrees.z del pivote. Ese numero es un angulo local
# respecto al padre guiñado, y solo casa con el alabeo real cuando la
# vertical del planeta coincide con el eje Y del mundo, o sea en el polo.
# Justo por creerselo se colo el fallo que este banco persigue.

const RADIO := 7000.0

var _nave: Node3D
var _planeta: Node3D
var _paso := 0
var _rotz := 0.0
var _auto := false
var _rumbo := 30.0
# Punto sobre el ECUADOR del planeta: alli la vertical local es
# perpendicular al eje Y del mundo, que es el caso que rompia.
var _pos := Vector3.ZERO


class PlanetaFalso extends Node3D:
	var entity_type := "planet"


class MainFalso extends Node:
	var active_ships := {}


# Alabeo tal y como se ve: 0 = alas a nivel con el horizonte local.
func _alabeo_visto() -> float:
	var base: Basis = (_nave.get_node("VisualPivot") as Node3D).global_transform.basis
	var arriba := base.y.normalized()
	var morro := base.z.normalized()
	var vertical := Vector3.UP
	if _pos.length_squared() > 1.0:
		vertical = (_nave.global_position - _planeta.global_position).normalized()
	var plano := (vertical - morro * vertical.dot(morro)).normalized()
	var derecha := morro.cross(plano).normalized()
	return rad_to_deg(atan2(arriba.dot(derecha), arriba.dot(plano)))


# Vector arriba tal y como lo construye el servidor: la vertical del
# sitio, perpendicularizada al morro y girada el alabeo pedido.
func _arriba_servidor() -> Vector3:
	var g := deg_to_rad(_rumbo)
	var morro := Vector3(sin(g), 0.0, cos(g)).normalized()
	var vertical := Vector3.UP
	if _pos.length_squared() > 1.0:
		vertical = _pos.normalized()
	var plano := (vertical - morro * vertical.dot(morro)).normalized()
	return plano.rotated(morro, deg_to_rad(_rotz)).normalized()


func _manda() -> void:
	var a := _arriba_servidor()
	_nave.update_server_state({
		"x": _pos.x, "y": _pos.y, "z": _pos.z,
		"rotY": _rumbo, "rotX": 0.0, "rotZ": _rotz,
		"upX": a.x, "upY": a.y, "upZ": a.z,
		# Velocidad CERO a proposito en las fases de actitud. Con gas, la
		# nave baja un poco el morro por gusto (4 grados como mucho), y
		# ese giro sobre el eje transversal mueve el alabeo APARENTE
		# cuando el morro no va tangente al horizonte local: en un caso
		# con el morro 30 grados alto metia 1.6 grados de diferencia. Lo
		# que aqui se mide es la actitud, no el adorno.
		"speed": (80.0 if _auto else 0.0),
		"entityType": "ship", "manualFlight": not _auto,
		"altitude": 300, "isInAtmosphere": true,
	})


func _informa(etiqueta: String) -> void:
	var z := _alabeo_visto()
	var e := z - _rotz
	print("%-34s servidor %6.1f  ->  dibujado %7.2f   error %6.2f  %s"
		% [etiqueta, _rotz, z, e, "OK" if absf(e) < 1.0 else "MAL"])


func _process(d: float) -> bool:
	if _paso == 0:
		var mundo := Node3D.new()
		mundo.name = "Mundo"
		get_root().add_child(mundo)
		var main := MainFalso.new()
		main.name = "Main"
		get_root().add_child(main)
		_planeta = PlanetaFalso.new()
		mundo.add_child(_planeta)
		_planeta.global_position = Vector3.ZERO
		main.active_ships["planeta"] = _planeta
		_nave = load("res://scenes/Ship.tscn").instantiate()
		mundo.add_child(_nave)
		_nave.setup("p", "P", true)
		_paso = 1
		return false

	_manda()
	_paso += 1

	# --- A) Lejos de todo: la vertical de referencia es el eje Y ---
	if _paso == 200:
		_informa("en el espacio, a nivel")
		_rotz = 25.0
	if _paso == 400:
		_informa("en el espacio, 25 grados")
		_rotz = -110.0
	if _paso == 550:
		_informa("en el espacio, casi invertida")
		_rotz = 0.0
		# --- B) Sobre el ECUADOR, que es donde estaba el fallo ---
		_pos = Vector3(RADIO + 300.0, 0.0, 0.0)
	if _paso == 750:
		_informa("sobre el ecuador, a nivel")
		_rotz = -40.0
	if _paso == 950:
		_informa("sobre el ecuador, -40 grados")
		_rotz = 0.0
		# --- C) Latitud intermedia ---
		var n := Vector3(0.6, 0.5, 0.62).normalized()
		_pos = n * (RADIO + 300.0)
		_rumbo = -75.0
	if _paso == 1150:
		_informa("a media latitud, a nivel")
		_auto = true
		_rotz = 0.0
	if _paso > 1150 and _paso < 4000:
		# En automatico la nave debe inclinarse SOLA al virar: esa
		# animacion local sigue haciendo falta para las demas naves.
		#
		# El giro va por TIEMPO, no por fotograma. Atado al fotograma, sin
		# ventana los pasos son de microsegundos y 2.5 grados en cada uno
		# son miles de grados por segundo: el guiñado no alcanza, el error
		# de rumbo da la vuelta entera y el signo de la inclinacion se
		# invierte sin parar. El banco medía su propio disparate.
		_rumbo += 55.0 * d
	if _paso == 4000:
		var z4 := _alabeo_visto()
		print("%-34s alabeo dibujado %7.2f   %s"
			% ["en automatico, virando", z4,
			   "OK, se inclina" if absf(z4) > 3.0 else "MAL, no se inclina"])
		return true
	return false
