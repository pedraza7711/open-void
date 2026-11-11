extends Node3D

# ============================================================
#  FAUNA SILVESTRE DEL PLANETA
#
#  Mantiene un puñado de criaturas cerca de quien mira, reanclando la
#  que quede demasiado lejos en vez de crear y destruir nodos todo el
#  rato. Igual que las rocas y la vegetacion, es solo para lo que se ve
#  de cerca: por encima de cierta altitud no aporta nada y se apaga.
# ============================================================

const Criatura = preload("res://scripts/CriaturaSilvestre.gd")
const Ambiente = preload("res://scripts/AmbientePlaneta.gd")
const Terreno = preload("res://scripts/PlanetTerrain.gd")

const N_CRIATURAS := 7
const RADIO_APARICION_MIN := 90.0
const RADIO_APARICION_MAX := 260.0
const RADIO_REANCLAJE := 340.0
const ACTIVE_ALTITUDE := 400.0
const INTERVALO_CHEQUEO := 0.6

var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0
var linea_nieve: float = 0.70
var planet_owner: Node = null

var _color_llano := Color(0.42, 0.34, 0.22)
var _criaturas: Array = []
var _reloj: float = 0.0
var _activa: bool = false
var _rng := RandomNumberGenerator.new()


func setup(p_radius: float, p_seed: float) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	for i in range(N_CRIATURAS):
		var c := Criatura.new()
		c.visible = false
		add_child(c)
		_criaturas.append(c)


func update_for_viewer(viewer_local: Vector3, delta: float) -> void:
	var dist := viewer_local.length()
	if dist < 0.001:
		return
	var dir := viewer_local / dist
	var floor_radius: float = Terreno.surface_radius(dir, planet_radius, terrain_seed, sea_level)
	var altitude: float = dist - floor_radius

	if altitude > ACTIVE_ALTITUDE:
		if _activa:
			for c in _criaturas:
				c.visible = false
			_activa = false
		return

	if not _activa:
		_activa = true
		for c in _criaturas:
			c.visible = true

	_reloj -= delta
	if _reloj > 0.0:
		return
	_reloj = INTERVALO_CHEQUEO

	for c in _criaturas:
		if c.global_position.distance_to(dir * floor_radius) > RADIO_REANCLAJE:
			_reancla(c, dir)


# Busca un punto de tierra, sin agua ni ciudad cerca, dentro de una
# corona alrededor de quien mira. Si en unos intentos no encuentra sitio
# -por ejemplo, un mundo casi todo oceano-, deja la criatura donde
# estaba: reintentara en el proximo chequeo.
func _reancla(c, centro: Vector3) -> void:
	var eje := Vector3.UP if absf(centro.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(centro).normalized()
	var b := centro.cross(t)
	for intento in range(6):
		var radio := _rng.randf_range(RADIO_APARICION_MIN, RADIO_APARICION_MAX)
		var ang := radio / maxf(planet_radius, 1.0)
		var giro := _rng.randf_range(0.0, TAU)
		var dir := (centro * cos(ang) + (t * cos(giro) + b * sin(giro)) * sin(ang)).normalized()
		var bioma: Dictionary = Ambiente.clasifica(dir, terrain_seed, sea_level, planet_radius, linea_nieve)
		if float(bioma["agua"]) > 0.4 or float(bioma["verde"]) < 0.35:
			continue
		c.reanclar(dir, planet_radius, terrain_seed, sea_level, _color_llano)
		return