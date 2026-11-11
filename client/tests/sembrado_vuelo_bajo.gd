extends SceneTree

# Reportado jugando: "cuando voy volando cerca de la superficie los arboles,
# piedras y decoracion aparecen de repente".
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path "E:/naves mmo/client" \
#         --script tests/sembrado_vuelo_bajo.gd
#
# Vuela en linea recta a ras de un planeta verde (varias alturas y
# velocidades) con PlanetSurface de verdad, y en cada fotograma calcula
# para CADA instancia sembrada -rocas, matas, pinos, frondosos- la
# visibilidad que le da el shader (vegetacion_viento.gdshader: fundido por
# distancia y por edad), con los mismos uniformes que tiene el material en
# ese momento. Una instancia se identifica por su posicion.
#
# Fallos:
#   - SALTO: una instancia pasa de <0.05 a >0.5 de visibilidad de un
#     fotograma al siguiente (aparece de golpe);
#   - CORTE: una instancia visible (>0.5) deja de existir, o baja de 0.05,
#     de un fotograma al siguiente (desaparece de golpe).

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
# ShipController se carga en ejecucion (ver _ejecuta): con preload compila
# antes de que existan los autoload (NetworkManager) y el banco no arrancaba.

const R := 7000.0
const SEED := 3.7
const SEA := 0.30

var _casos := [
	{"nombre": "rasante 30 m a 60 m/s", "alt": 30.0, "vel": 60.0, "dur": 14.0},
	{"nombre": "bajo 80 m a 150 m/s", "alt": 80.0, "vel": 150.0, "dur": 12.0},
	{"nombre": "subiendo de 20 a 400 m", "alt": 20.0, "vel": 90.0, "dur": 14.0, "sube": 28.0},
]
var fallos := 0


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	# Con ventana: sin sincronia vertical, para que el intervalo entre
	# fotogramas mida el trabajo y no la espera al monitor.
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	_ejecuta.call_deferred()


# Un uniforme nunca asignado vuelve como null: vale su defecto del shader.
func _param(m: ShaderMaterial, nombre: String, defecto: float) -> float:
	var v = m.get_shader_parameter(nombre)
	return float(v) if v != null else defecto


# El banco replica en GDScript la visibilidad que calcula el shader. Para que
# romper el fundido del shader se note aqui, la duracion del fundido se lee
# del propio codigo del shader, y las lineas que se replican tienen que
# seguir estando tal cual: si alguien las cambia, el banco no mide lo que
# se dibuja y lo dice en vez de dar por bueno lo que ya no sabe calcular.
const SHADER_VEG := "res://shaders/vegetacion_viento.gdshader"
const FORMULA := [
	"float nac = INSTANCE_CUSTOM.x;",
	"float entra = nac <= 0.0 ? 1.0 : smoothstep(0.0, fundido_entrada, ahora - nac);",
	"float muere = INSTANCE_CUSTOM.y;",
	"float sale = muere <= 0.0 ? 1.0 : 1.0 - smoothstep(0.0, fundido_entrada, ahora - muere);",
	"v_vis = (1.0 - smoothstep(fade_ini, fade_fin, dist_inst)) * entra * sale;",
]
var _fundido_shader := -1.0


# "" si el shader sigue calculando la visibilidad como la replica el banco;
# si no, que linea falta.
func _lee_shader() -> String:
	var codigo := FileAccess.get_file_as_string(SHADER_VEG)
	var lineas := {}
	for l in codigo.split(char(10)):
		var s := l.strip_edges()
		lineas[s] = true
		if s.begins_with("uniform float fundido_entrada"):
			_fundido_shader = float(s.get_slice("=", 1).replace(";", "").strip_edges())
	for f in FORMULA:
		if not lineas.has(f):
			return "falta en el shader: " + f
	if _fundido_shader < 0.0:
		return "no encuentro el defecto de fundido_entrada en el shader"
	return ""


var _malla_vista: Mesh = null
var _mv_verts: PackedVector3Array
var _mv_normals: PackedVector3Array
var medidas_suelo := 0
# clase -> mayor numero de instancias visto en un fotograma
var por_clase := {}


# Radio del suelo QUE SE DIBUJA en la direccion `dir` (la malla del parche
# vigente en este fotograma), o -1 si cae fuera.
func _suelo(surf: Node3D, dir: Vector3) -> float:
	var malla: Mesh = surf._mesh_instance.mesh
	if malla == null:
		return -1.0
	if malla != _malla_vista:
		_malla_vista = malla
		var arr := malla.surface_get_arrays(0)
		_mv_verts = arr[Mesh.ARRAY_VERTEX]
		_mv_normals = arr[Mesh.ARRAY_NORMAL]
	var c: Vector3 = surf._patch_center
	var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(c).normalized()
	var b := c.cross(t)
	var half_angle: float = surf._patch_half_size / R
	var step := (half_angle * 2.0) / float(surf.RESOLUTION - 1)
	var m: Array = surf._muestra_parche(dir, _mv_verts, _mv_normals, c, t, b, half_angle, step, surf._parche_k)
	return -1.0 if m.is_empty() else float(m[0])


var info := {}
var info_prev := {}
# clave -> [clase, nacimiento, posicion]: para reconocer como el MISMO
# objeto uno que solo se reajusto unos milimetros y cayo en otra clave de
# redondeo (sin esto, un falso salto + corte).
var ident := {}
var ident_prev := {}


func _mismo_objeto(datos: Array, otros: Dictionary) -> bool:
	for k in otros:
		var o: Array = otros[k]
		if o[0] == datos[0] and absf(float(o[1]) - float(datos[1])) < 0.001 				and (o[2] as Vector3).distance_to(datos[2]) < 1.0:
			return true
	return false


func _estado(surf: Node3D, cam: Vector3) -> Dictionary:
	# posicion horizontal -> (visibilidad, desajuste con el suelo dibujado)
	var vis := {}
	# Las mismas clases que vuelca _recoger_sembrado: rocas, matas, pinos,
	# frondosos, la flora de las comarcas y las especies de la coleccion
	# low-poly (con ellas, pinos y frondosos se quedan vacios).
	#
	# Las instancias se leen de surf._actual, la copia que PlanetSurface
	# guarda de lo que vuelca a cada MultiMesh, y NO del MultiMesh: sin
	# ventana el RenderingServer es de pega, no guarda el buffer y
	# get_instance_transform devuelve la identidad para todas. Por eso este
	# banco veia "hasta 1 instancias": todas caian en la clave (0,0,0).
	for nombre in ["roca", "veg"] + surf._clases_arbol():
		var inst: MultiMeshInstance3D = surf._instancia_de(nombre)
		if inst == null or not inst.visible or not surf._actual.has(nombre):
			continue
		var actual: Dictionary = surf._actual[nombre]
		if inst.multimesh.instance_count != (actual["xf"] as Array).size():
			push_error("%s: el MultiMesh tiene %d instancias y _actual %d" % [nombre, inst.multimesh.instance_count, (actual["xf"] as Array).size()])
		var m := inst.material_override as ShaderMaterial
		var ahora: float = _param(m, "ahora", 0.0)
		var f0: float = _param(m, "fade_ini", 1.0e6)
		var f1: float = _param(m, "fade_fin", 2.0e6)
		var fundido: float = _param(m, "fundido_entrada", _fundido_shader)
		por_clase[nombre] = maxi(int(por_clase.get(nombre, 0)), (actual["xf"] as Array).size())
		for i in range((actual["xf"] as Array).size()):
			var xf: Transform3D = actual["xf"][i]
			var nac: float = actual["nac"][i]
			var muere: float = actual["muere"][i]
			var entra := 1.0 if nac <= 0.0 else smoothstep(0.0, fundido, ahora - nac)
			var sale := 1.0 if muere <= 0.0 else 1.0 - smoothstep(0.0, fundido, ahora - muere)
			var d := xf.origin.distance_to(cam)
			var v := (1.0 - smoothstep(f0, f1, d)) * entra * sale
			# Identidad por posicion HORIZONTAL (direccion sobre la esfera): la
			# altura puede ajustarse unos centimetros cuando el parche se
			# rehace, y eso no es aparecer ni desaparecer.
			var clave := Vector3i((xf.origin.normalized() * R * 2.0).round())
			var desajuste := 0.0
			if v > 0.3:
				var suelo := _suelo(surf, xf.origin.normalized())
				if suelo > 0.0:
					medidas_suelo += 1
					desajuste = absf(xf.origin.length() + surf._hundido(nombre) - suelo)
			vis[clave] = Vector2(v, desajuste)
			ident[clave] = [nombre, nac, xf.origin]
			info[clave] = "%s nac=%.2f muere=%.2f ahora=%.2f d=%.0f fade=%.0f-%.0f" % [nombre, nac, muere, ahora, d, f0, f1]
	return vis


func _ejecuta() -> void:
	var error_shader := _lee_shader()
	if error_shader != "":
		print("MAL  el banco ya no replica el shader (", error_shader, ")")
		quit(1)
		return
	print("fundido_entrada del shader: %.2f s" % _fundido_shader)
	for caso in _casos:
		var mundo := Node3D.new()
		get_root().add_child(mundo)
		var surf: Node3D = load("res://scripts/PlanetSurface.gd").new()
		surf.sea_level = SEA
		mundo.add_child(surf)
		surf.setup(R, SEED)
		var mat: ShaderMaterial = surf._material
		mat.set_shader_parameter("planet_radius", R)
		mat.set_shader_parameter("terrain_seed", SEED)
		mat.set_shader_parameter("sea_level", SEA)
		mat.set_shader_parameter("sun_direction", Vector3(0.302, -0.822, 0.483))
		var paleta: Dictionary = load("res://scripts/ShipController.gd").paleta_suelo("terrestrial")
		for k in paleta:
			mat.set_shader_parameter(k, paleta[k])
		mat.set_shader_parameter("apply_displacement", false)

		# Tierra firme con bosque (la misma zona que el banco de fotos).
		var d0 := Vector3(-0.2756, 0.4933, 0.8251).normalized()
		var eje := Vector3.UP if absf(d0.y) < 0.9 else Vector3.RIGHT
		var rumbo := d0.cross(eje).normalized()

		var t0 := Time.get_ticks_msec()
		var prev := {}
		var saltos := 0
		var cortes := 0
		var fotogramas := 0
		var max_inst := 0
		var peor_altura := 0.0
		# Lo que tarda el hilo principal en el trabajo de PlanetSurface de
		# cada fotograma (volcar lotes, reproyectar): ahi es donde un tiron
		# se notaria jugando.
		var peor_ms := 0.0
		# El fotograma ENTERO (intervalo real entre fotogramas): ahi entra
		# tambien lo que el volcado deja a la GPU. Y el radio de fundido
		# medio: hasta donde llegan los arboles de verdad.
		var peor_intervalo := 0.0
		var lentos := 0
		var suma_fade := 0.0
		var min_fade := 1.0e9
		medidas_suelo = 0
		por_clase = {}
		var ejemplos: Array[String] = []
		# Primero, dejar que el parche y el primer lote esten listos en el
		# punto de partida (en el juego se llega volando desde lejos).
		var pos0: Vector3 = d0 * (PatchTerrain.surface_radius(d0, R, SEED, SEA) + float(caso.alt))
		for _i in range(600):
			surf.update_for_viewer(pos0)
			await process_frame
			if surf._has_patch and surf._sembrado_task == -1 and surf._sem_centro != Vector3.ZERO:
				break
		for _i in range(60):
			surf.update_for_viewer(pos0)
			await process_frame
		t0 = Time.get_ticks_msec()
		surf.perfil = {}
		var u_prev := Time.get_ticks_usec()
		while true:
			var t := float(Time.get_ticks_msec() - t0) / 1000.0
			if t > float(caso.dur):
				break
			var ang := float(caso.vel) * t / R
			var dir := (d0 * cos(ang) + rumbo * sin(ang)).normalized()
			var alt := float(caso.alt) + float(caso.get("sube", 0.0)) * t
			var cam := dir * (PatchTerrain.surface_radius(dir, R, SEED, SEA) + alt)
			var u0 := Time.get_ticks_usec()
			surf.update_for_viewer(cam)
			peor_ms = maxf(peor_ms, float(Time.get_ticks_usec() - u0) / 1000.0)
			await process_frame
			var u_ahora := Time.get_ticks_usec()
			var intervalo := float(u_ahora - u_prev) / 1000.0
			u_prev = u_ahora
			if fotogramas > 0:
				peor_intervalo = maxf(peor_intervalo, intervalo)
				if intervalo > 20.0:
					lentos += 1
			suma_fade += surf._fade_fin
			min_fade = minf(min_fade, surf._fade_fin)
			var ahora := _estado(surf, cam)
			max_inst = maxi(max_inst, ahora.size())
			if fotogramas > 0:
				for k in ahora:
					var v: float = (ahora[k] as Vector2).x
					var antes: float = (prev[k] as Vector2).x if prev.has(k) else 0.0
					peor_altura = maxf(peor_altura, (ahora[k] as Vector2).y)
					if antes < 0.05 and v > 0.5 and not (not prev.has(k) and _mismo_objeto(ident[k], ident_prev)):
						saltos += 1
						if ejemplos.size() < 4:
							ejemplos.append("salto t=%.2f vis %.2f->%.2f | antes: %s | ahora: %s" % [t, antes, v, info_prev.get(k, "-"), info.get(k, "-")])
				for k in prev:
					var sigue: bool = ahora.has(k) and (ahora[k] as Vector2).x > 0.05
					if (prev[k] as Vector2).x > 0.5 and not sigue and not (not ahora.has(k) and _mismo_objeto(ident_prev[k], ident)):
						cortes += 1
						if ejemplos.size() < 4:
							ejemplos.append("corte t=%.2f vis %.2f | antes: %s | ahora: %s" % [t, (prev[k] as Vector2).x, info_prev.get(k, "-"), info.get(k, "-")])
			prev = ahora
			info_prev = info
			info = {}
			ident_prev = ident
			ident = {}
			fotogramas += 1
			# El banco gasta lo suyo en _estado: el intervalo se cuenta desde aqui.
			u_prev = Time.get_ticks_usec()

		# Algo visible flotando o enterrado mas de medio metro respecto del
		# suelo que se dibuja en ese fotograma tambien se nota.
		var ok := saltos == 0 and cortes == 0 and max_inst > 100 and medidas_suelo > 0 and peor_altura < 0.5 and peor_ms < 25.0
		if not ok:
			fallos += 1
		print("%s  %s: %d fotogramas, hasta %d instancias, %d saltos, %d cortes, peor desajuste con el suelo %.2f m (%d medidas), peor fotograma %.1f ms, siembra %.0f ms" % [
			"OK " if ok else "MAL", caso.nombre, fotogramas, max_inst, saltos, cortes, peor_altura, medidas_suelo, peor_ms, surf.arb_ms])
		print("      fotograma entero: peor %.1f ms, %d de mas de 20 ms | fundido medio %.0f m (min %.0f)" % [
			peor_intervalo, lentos, suma_fade / maxf(1.0, float(fotogramas)), min_fade])
		var partes := []
		for k in surf.perfil:
			if float(surf.perfil[k]) >= 0.5:
				partes.append("%s %.1f" % [k, surf.perfil[k]])
		print("      peor por parte (ms): ", ", ".join(partes))
		if OS.get_environment("POR_CLASE") == "1":
			print("      por clase: ", por_clase)
		for e in ejemplos:
			print("      ", e)
		mundo.queue_free()
		await process_frame

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)
