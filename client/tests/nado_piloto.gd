extends SceneTree

# NADAR (PilotFPSController.gd + OlasMar.gd)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/nado_piloto.gd
#
# Un planeta de mentira con el terreno y el mar de Jita Prime I, y el
# controlador del piloto de verdad:
#   - OlasMar da alturas de metros, que cambian con el tiempo, y cero en tierra;
#   - en mar hondo el piloto NADA: flota con los pies ALTURA_FLOTE bajo la
#     lamina (siguiendo la ola) y avanza a velocidad de nado, sin saltar;
#   - con poca agua camina por el FONDO, no por encima del agua;
#   - en tierra, como siempre.

const Pilot := preload("res://scripts/PilotFPSController.gd")
const Terreno := preload("res://scripts/PlanetTerrain.gd")
const Olas := preload("res://scripts/OlasMar.gd")

const R := 7000.0
const SEMILLA := 3.7
const MAR := 0.30

var fallos := 0


class Planeta extends Node3D:
	var planet_radius := 7000.0
	var terrain_seed := 3.7
	var sea_level := 0.30
	var planet_type := "terrestrial"
	var player_id := ""


func comprueba(n: String, c: bool, d: String = "") -> void:
	if not c:
		fallos += 1
	print("  ", "OK  " if c else "MAL ", " ", n, "   ", d)


func _initialize() -> void:
	_corre.call_deferred()


# Un punto con esa profundidad de agua (lamina - fondo, en m), aprox.
func _busca(prof_min: float, prof_max: float) -> Vector3:
	for i in 20000:
		var z := (i / 20000.0) * 2.0 - 1.0
		var t := i * 2.399963
		var s := sqrt(1.0 - z * z)
		var d := Vector3(s * cos(t), z, s * sin(t))
		if absf(d.y) > 0.7:
			continue   # cerca del polo el mar es banquisa: ahi no se nada
		var e := Terreno.elevation(d, SEMILLA)
		var prof := (MAR - e) * R * Terreno.AMPLITUDE_RATIO
		if prof >= prof_min and prof <= prof_max:
			return d
	return Vector3.ZERO


func _frames(n: int) -> void:
	for i in n:
		await physics_frame


func _corre() -> void:
	print("--- Las olas")
	var hondo := _busca(40.0, 80.0)
	var orilla := _busca(0.1, 0.6)
	var tierra := Vector3.ZERO
	for i in 5000:
		var d := Vector3(cos(i * 0.7), sin(i * 1.3), cos(i * 2.1)).normalized()
		if Terreno.elevation(d, SEMILLA) > MAR + 0.05:
			tierra = d
			break
	var h0 := Olas.altura(hondo, R, MAR, SEMILLA, 0.0, 100.0)
	var h1 := Olas.altura(hondo, R, MAR, SEMILLA, 0.0, 102.5)
	var maximo := 0.0
	for k in 40:
		maximo = maxf(maximo, absf(Olas.altura(hondo, R, MAR, SEMILLA, 0.0, 100.0 + k * 0.7)))
	comprueba("en mar abierto hay olas de metros", maximo > 0.5 and maximo < 14.0, "%.2f m" % maximo)
	comprueba("y se mueven con el tiempo", absf(h1 - h0) > 0.01, "%.2f -> %.2f" % [h0, h1])
	comprueba("en tierra no hay olas", Olas.altura(tierra, R, MAR, SEMILLA, 0.0, 100.0) == 0.0)
	comprueba("en la orilla casi no", absf(Olas.altura(orilla, R, MAR, SEMILLA, 0.0, 100.0)) < 0.2)

	var planeta := Planeta.new()
	get_root().add_child(planeta)
	var p := Pilot.new()
	get_root().add_child(p)
	p.set_planet_context(planeta)
	p.usar_mando = true

	print("--- Mar hondo: se nada")
	var r_mar := Terreno.surface_radius(hondo, R, SEMILLA, MAR)
	var lado := hondo.cross(Vector3.UP).normalized()
	p.setup_orientation(hondo, hondo * (r_mar + 2.0), hondo * (r_mar + 2.0) + lado)
	await _frames(90)
	comprueba("nadando", p.nadando)
	var lam := r_mar + Olas.altura(hondo.lerp(p.global_position.normalized(), 1.0), R, MAR, SEMILLA)
	var r := p.global_position.length()
	comprueba("los pies a la altura de flote bajo la ola", absf((lam - r) - Pilot.ALTURA_FLOTE) < 0.6,
		"%.2f m bajo la lamina" % (lam - r))
	comprueba("muy por encima del fondo", r - (R + Terreno.terrain_height(hondo, R, SEMILLA)) > 20.0)
	# Sube y baja con la ola.
	var rmin := INF
	var rmax := -INF
	for k in 240:
		await physics_frame
		rmin = minf(rmin, p.global_position.length())
		rmax = maxf(rmax, p.global_position.length())
	comprueba("y sube y baja con ella", rmax - rmin > 0.05, "%.2f m de vaiven" % (rmax - rmin))
	var antes := p.global_position
	p.mando = Vector2(0, -1)
	await _frames(180)
	p.mando = Vector2.ZERO
	var anda := (p.global_position - antes)
	anda = anda - p.global_position.normalized() * anda.dot(p.global_position.normalized())
	comprueba("avanza a velocidad de nado", anda.length() > 3.0 and anda.length() < 3.0 * Pilot.NADO_SPEED + 1.0,
		"%.1f m en 3 s" % anda.length())
	p.saltar_mando = true
	await _frames(20)
	comprueba("y no salta", absf(p.velocity.dot(p.global_position.normalized())) < 1.0)

	print("--- De pie sobre algo que flota (la rampa, el casco)")
	# Una losa fisica 1 m por encima de la ola mas alta: como la rampa de la
	# nave amarizada. Encima no se nada ni se cae: se esta de pie.
	var losa := StaticBody3D.new()
	var forma := CollisionShape3D.new()
	var caja := BoxShape3D.new()
	caja.size = Vector3(12, 0.5, 12)
	forma.shape = caja
	losa.add_child(forma)
	get_root().add_child(losa)
	var r_losa := r_mar + 13.0
	var ladol := hondo.cross(Vector3.UP).normalized()
	losa.global_transform = Transform3D(Basis(ladol, hondo, ladol.cross(hondo)), hondo * r_losa)
	p.setup_orientation(hondo, hondo * (r_losa + 0.4), hondo * (r_losa + 0.4) + ladol)
	await _frames(120)
	var r_pie := p.global_position.length()
	comprueba("se queda de pie encima", absf(r_pie - (r_losa + 0.25)) < 0.3 and not p.nadando, "%.2f m sobre la losa" % (r_pie - r_losa))
	comprueba("y cuenta como suelo", p._en_suelo)
	var antes_l := p.global_position
	p.mando = Vector2(0, -1)
	await _frames(60)
	p.mando = Vector2.ZERO
	comprueba("camina por ella", (p.global_position - antes_l).length() > 2.0, "%.1f m" % (p.global_position - antes_l).length())
	p.saltar_mando = true
	await _frames(6)
	comprueba("y puede saltar", p.velocity.dot(hondo) > 2.0, "%.1f m/s" % p.velocity.dot(hondo))
	await _frames(90)
	losa.queue_free()

	print("--- Poca agua: se camina por el fondo")
	var r_o := Terreno.surface_radius(orilla, R, SEMILLA, MAR)
	p.setup_orientation(orilla, orilla * (r_o + 1.0), orilla * (r_o + 1.0) + orilla.cross(Vector3.UP).normalized())
	await _frames(120)
	var fondo := R + Terreno.terrain_height(orilla, R, SEMILLA)
	var r2 := p.global_position.length()
	comprueba("no nada", not p.nadando)
	comprueba("pisa el fondo, bajo el agua", absf(r2 - fondo) < 0.3 and r2 < r_o, "%.2f m bajo la lamina" % (r_o - r2))

	print("--- Tierra: como siempre")
	var r_t := Terreno.surface_radius(tierra, R, SEMILLA, MAR)
	p.setup_orientation(tierra, tierra * (r_t + 1.0), tierra * (r_t + 1.0) + tierra.cross(Vector3.UP).normalized())
	await _frames(120)
	comprueba("no nada", not p.nadando)
	comprueba("pisa el suelo", absf(p.global_position.length() - r_t) < 0.3)

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
