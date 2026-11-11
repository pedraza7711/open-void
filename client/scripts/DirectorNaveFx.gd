extends Node3D

# ============================================================
#  LO QUE DEJA UNA NAVE COPIADA DEL MODO DIRECTOR
#
#  Las copias de las tomas (DirectorTomas.clona) no llevan scripts: no levantan agua ni polvo
#  ni dejan vortices. Este nodo va con una copia (le sigue el transform cada fotograma) y hace
#  de nave para los efectos del juego, los mismos que lleva la nave de otro jugador
#  (ShipController._actualiza_efectos_remotos):
#
#    - EstelaAgua: cola de rocio, velo, rebufo, estela en V y cono de vapor;
#    - ReaccionesSuelo (solo polvo): el polvo que levanta a ras de suelo;
#    - VorticesAla: las estelas de condensacion de las puntas de ala.
#
#  Les da lo que preguntan a una nave: _busca_planeta(), is_in_atmosphere, is_landed, altitude,
#  morro_mundo() y pivote_visual() (la VisualPivot de la copia, para medir las alas).
# ============================================================

const ESTELA_AGUA := preload("res://scripts/EstelaAgua.gd")
const REACCIONES_SUELO := preload("res://scripts/ReaccionesSuelo.gd")
const VORTICES_ALA := preload("res://scripts/VorticesAla.gd")

var copia: Node3D = null
var is_in_atmosphere := false
var is_landed := false
var altitude := 9999.0
var town_city_id := ""
var landed_city_id := ""
var _planeta: Node3D = null
var _t_busca := 0.0


func configura(p_copia: Node3D) -> void:
	copia = p_copia
	name = "Fx_" + str(p_copia.name)
	top_level = true


func _ready() -> void:
	var estela := ESTELA_AGUA.new()
	estela.name = "EstelaAgua"
	add_child(estela)
	estela.configura(self)
	var polvo := REACCIONES_SUELO.new()
	polvo.name = "Polvo"
	polvo.solo_polvo = true
	add_child(polvo)
	polvo.configura(self, null)
	var vortices := VORTICES_ALA.new()
	vortices.name = "Vortices"
	add_child(vortices)
	vortices.configura(self)


func _process(delta: float) -> void:
	if copia == null or not is_instance_valid(copia):
		queue_free()
		return
	global_transform = copia.global_transform
	_t_busca -= delta
	if _t_busca <= 0.0 or not is_instance_valid(_planeta):
		_t_busca = 1.0
		_planeta = _busca_planeta()
	# Fuera de su toma (escondida) no deja nada.
	var r := 0.0
	if _planeta and is_instance_valid(_planeta):
		r = float(_planeta.get("planet_radius")) if _planeta.get("planet_radius") != null else 0.0
	var d := global_position.distance_to(_planeta.global_position) if _planeta and is_instance_valid(_planeta) else INF
	altitude = d - r
	is_in_atmosphere = copia.is_visible_in_tree() and r > 0.0 and altitude < r * 0.25


func _busca_planeta() -> Node3D:
	if _planeta and is_instance_valid(_planeta) and _t_busca > 0.0:
		return _planeta
	var main := get_tree().root.get_node_or_null("Main")
	if main == null or not ("active_ships" in main):
		return null
	var mejor: Node3D = null
	var md := INF
	for n in main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var dd := (n as Node3D).global_position.distance_to(global_position) - float(n.get("planet_radius"))
		if dd < md:
			md = dd
			mejor = n
	return mejor


func morro_mundo() -> Vector3:
	var pv := pivote_visual()
	return pv.global_basis.z.normalized() if pv else global_basis.z.normalized()


func pivote_visual() -> Node3D:
	return copia.get_node_or_null("VisualPivot") as Node3D if copia and is_instance_valid(copia) else null
