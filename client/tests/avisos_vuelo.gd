extends SceneTree

# AvisosVuelo con una nave de mentira sobre Rens VI. Cuatro casos, y en cada
# uno se mira QUE aviso pide a la IA (una IA de mentira que los anota):
#   picado      a 300 m, picando 25 grados a 150 m/s -> terreno y luego suba
#   nivelado    a 300 m, horizontal a 150 m/s        -> nada
#   descenso    a 150 m, bajando a 35 m/s             -> descenso
#   rasante     a 20 m sobre el MAR, horizontal, 8 s  -> rasante (sobre colinas
#               la recta cruza alguna loma y manda el aviso de terreno)
# Y uno de control: el picado con la nave POSADA no debe avisar de nada.
# 20/10/2026: nivelado con hielo en el casco (comentario y, con mucho, aviso),
# el hielo que se va, y un motor roto que tuerce la nave (la telemetria del
# IFCS va en el ifcs_estado de la nave de mentira).

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const SRC_PLANETA := """extends Node3D
var terrain_seed := 19.4
var sea_level := 0.35
var planet_radius := 21000.0
var planet_type := "terrestrial"
"""
const SRC_NAVE := """extends Node3D
var is_landed := false
var is_in_atmosphere := true
var landing_mode := false
var is_on_foot := false
var altitude := 0
var ifcs_estado := {}
var planeta: Node3D = null
func _busca_planeta() -> Node3D:
	return planeta
"""
const SRC_IA := """extends Node
var dichos: Array = []
func _ready() -> void:
	add_to_group("ia_nave")
func aviso_local(clave: String, urgente: bool = false) -> void:
	dichos.append(clave)
"""

const R := 21000.0
var _planeta: Node3D
var _nave: Node3D
var _ia: Node
var _avisos: Node
var _casos := []
var _i := 0
var _t := 0.0
var _dir := Vector3.ZERO
var _vel := Vector3.ZERO
var _fallos := 0
var _r0 := 0.0


func _nuevo(src: String) -> Object:
	var g := GDScript.new()
	g.source_code = src
	g.reload()
	return g.new()


func _initialize() -> void:
	_planeta = _nuevo(SRC_PLANETA)
	root.add_child(_planeta)
	_nave = _nuevo(SRC_NAVE)
	_nave.planeta = _planeta
	root.add_child(_nave)
	_ia = _nuevo(SRC_IA)
	root.add_child(_ia)
	_avisos = load("res://scripts/AvisosVuelo.gd").new()
	root.add_child(_avisos)
	_avisos.configura(_nave)
	# Lo mueve el banco con paso fijo: su propio _process lo pisaria.
	_avisos.set_process(false)
	# Tierra firme cualquiera, iluminada o no da igual.
	var n := Vector3(0.4207, 0.1186, 0.8994).normalized()
	var mar := Vector3(0.3957, 0.5735, 0.7173).normalized()
	_casos = [
		["picado", n, 300.0, -25.0, 150.0, 6.0, false, ["terreno", "sube"]],
		["nivelado", n, 300.0, 0.0, 150.0, 4.0, false, []],
		["descenso", n, 150.0, -90.0, 35.0, 2.0, false, ["descenso"]],
		["rasante", mar, 20.0, 0.0, 150.0, 8.0, false, ["rasante"]],
		["posada", n, 40.0, -25.0, 150.0, 3.0, true, []],
		["hielo", n, 300.0, 0.0, 150.0, 2.0, false, ["hielo"], {"hielo": 0.4}],
		["hielo_f", n, 300.0, 0.0, 150.0, 2.0, false, ["hielo_fuerte"], {"hielo": 0.75}],
		["deshielo", n, 300.0, 0.0, 150.0, 2.0, false, ["hielo_fuera"], {"hielo": 0.0}, true],
		["torcido", n, 300.0, 0.0, 150.0, 3.0, false, ["empuje_torcido"], {"avGui": 6.0}],
		["ala", n, 300.0, 0.0, 150.0, 3.0, false, ["ala_tocada"], {"avAla": -4.0}],
		["torcido_c", n, 300.0, 0.0, 150.0, 1.0, false, [], {"avGui": 6.0}],
	]


func _process(delta: float) -> bool:
	if _i >= _casos.size():
		print("TODO CORRECTO" if _fallos == 0 else "FALLOS: %d" % _fallos)
		return true
	# Aqui y no en _initialize: al entrar en el arbol Godot vuelve a encender
	# el _process de un nodo que lo define, y el aviso corria dos veces por
	# fotograma con dos relojes distintos (velocidad medida 109 en vez de 150).
	_avisos.set_process(false)
	var c: Array = _casos[_i]
	var n: Vector3 = c[1]
	var h: float = c[2]
	var ang: float = deg_to_rad(c[3])
	var v: float = c[4]
	if _t == 0.0:
		_ia.dichos.clear()
		_avisos._siguiente.clear()
		_avisos._pos_ant = Vector3.ZERO
		_avisos._vel = Vector3.ZERO
		var suelo := PatchTerrain.surface_radius(n, R, 19.4, 0.35)
		_nave.global_position = n * (suelo + h)
		_r0 = suelo + h
		var t := n.cross(Vector3.UP).normalized()
		# En horizontal, una direccion DESPEJADA: en Rens VI el relieve llega a
		# casi un kilometro y en cualquier rumbo hay una loma o la costa; ahi
		# avisar de terreno es lo correcto, no un fallo del aviso.
		if is_zero_approx(ang):
			t = _rumbo_libre(n, h, t)
		_dir = (t * cos(ang) + n * sin(ang)).normalized()
		_vel = _dir * v
		_nave.is_landed = c[6]
		_nave.ifcs_estado = c[8] if c.size() > 8 else {}
		_avisos._hubo_hielo = c.size() > 9 and bool(c[9])
		_avisos._t_torcido = 0.0
	# Paso fijo: el banco no tiene fotogramas de verdad.
	var dt := 1.0 / 60.0
	_t += dt
	# Se mueve con la velocidad del caso; la altitud la mide con el terreno.
	var p := _nave.global_position + _vel * dt
	var suelo_p := PatchTerrain.surface_radius(p.normalized(), R, 19.4, 0.35)
	# Sin atravesar el suelo: el banco mira avisos, no choques.
	if p.length() < suelo_p + 3.0:
		p = p.normalized() * (suelo_p + 3.0)
	# En horizontal, siguiendo la curva del planeta, como haria un piloto: una
	# recta tangente sube sola (34 m en 1200 m sobre 21 km de radio) y el
	# rasante dejaba de serlo a los cinco segundos.
	if is_zero_approx(ang):
		# A altitud constante sobre el centro (vuelo NIVELADO), no siguiendo el
		# relieve: siguiendolo, la nave bajaba a los valles y desde alli veia
		# lomas por delante, y avisar ahi es lo correcto.
		var nn := p.normalized()
		p = nn * _r0
		var tg := _vel - nn * _vel.dot(nn)
		_vel = tg.normalized() * v
	_nave.global_position = p
	_nave.altitude = int(p.length() - suelo_p)
	_avisos._process(dt)
	if _t >= float(c[5]):
		var esperados: Array = c[7]
		var dichos: Array = _ia.dichos
		var bien := true
		for e in esperados:
			if not dichos.has(e):
				bien = false
		if esperados.is_empty() and not dichos.is_empty():
			bien = false
		print("  %s %-9s dijo %s  (esperaba %s)" % ["OK  " if bien else "MAL ", c[0], str(dichos), str(esperados)])
		print("       alt=%d vel=%.0f choque=%.1f rasante_t=%.1f v_vert=%.1f" % [_nave.altitude, _avisos._vel.length(), _avisos.tiempo_choque, _avisos._t_rasante, _avisos._vel.dot(_nave.global_position.normalized())])
		if not bien:
			_fallos += 1
		_i += 1
		_t = 0.0
	return false


# Un rumbo en el que el suelo no sube por encima de h - 15 en 1500 m.
func _rumbo_libre(n: Vector3, h: float, t0: Vector3) -> Vector3:
	var base := PatchTerrain.surface_radius(n, R, 19.4, 0.35)
	var b := n.cross(t0)
	for k in range(36):
		var a := TAU * float(k) / 36.0
		var t := t0 * cos(a) + b * sin(a)
		var libre := true
		for d in range(1, 31):
			var m := (n + t * (float(d) * 50.0 / R)).normalized()
			if PatchTerrain.surface_radius(m, R, 19.4, 0.35) > base + h - 15.0:
				libre = false
				break
		if libre:
			return t
	print("  (sin rumbo despejado)")
	return t0

