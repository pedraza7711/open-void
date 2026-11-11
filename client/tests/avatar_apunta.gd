extends SceneTree

# EL CUERPO EMPUÑA EL ARMA APUNTANDO (AvatarPersonaje.gd, PoseArma)
#
#     godot --path client --script tests/avatar_apunta.gd          (FOTOS=<dir> para fotos)
#
# Sin el juego: un cuerpo con pistola y otro con rifle, apuntando a varios
# puntos (al frente, arriba, abajo, a un lado), quietos y andando en
# diagonal y de lado. El cañon tiene que mirar a la mira (o al frente si no
# hay mira) y el retroceso tiene que mover la boca y volver.

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")

var _fallos := 0
var _dir := ""


func _initialize() -> void:
	_dir = OS.get_environment("FOTOS")
	if _dir != "":
		DirAccess.make_dir_recursive_absolute(_dir)
	_corre.call_deferred()


func _comprueba(nombre: String, ok: bool, detalle := "") -> void:
	if not ok:
		_fallos += 1
	print("  %s  %s   %s" % ["OK " if ok else "MAL", nombre, detalle])


func _fotogramas(n: int) -> void:
	for i in range(n):
		await process_frame


func _desvio(av: Node3D) -> float:
	var nodo: Node3D = av.nodo_arma()
	var boca: Vector3 = av.boca_global()
	var dir := -nodo.global_basis.z.normalized()
	var quiero: Vector3 = ((av.mira as Vector3) - boca).normalized() if av.mira is Vector3 else -av.global_basis.z
	return rad_to_deg(dir.angle_to(quiero))


func _corre() -> void:
	var raiz := Node3D.new()
	get_root().add_child(raiz)
	var luz := DirectionalLight3D.new()
	luz.rotation = Vector3(-0.8, 0.6, 0.0)
	raiz.add_child(luz)
	var amb := WorldEnvironment.new()
	amb.environment = Environment.new()
	amb.environment.background_mode = Environment.BG_COLOR
	amb.environment.background_color = Color(0.55, 0.6, 0.68)
	amb.environment.ambient_light_color = Color(0.7, 0.7, 0.75)
	amb.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	raiz.add_child(amb)
	var cam := Camera3D.new()
	raiz.add_child(cam)
	cam.position = Vector3(4.2, 1.5, -0.9)
	cam.look_at(Vector3(0, 1.2, -1.3))
	cam.make_current()

	for arma in ["Pistola", "Rifle"]:
		var av = AVATAR.new()
		raiz.add_child(av)
		await _fotogramas(2)
		av.equipo.equipar_arma(arma)
		av.mira = null
		await _fotogramas(40)
		_comprueba("%s: sin mira, al frente" % arma, _desvio(av) < 3.0, "%.1f°" % _desvio(av))
		if _dir != "":
			get_root().get_texture().get_image().save_png(_dir.path_join("%s_frente.png" % arma))
		for c in [["arriba", Vector3(0, 9, -20)], ["abajo", Vector3(0, -3, -12)], ["a la derecha", Vector3(8, 1.4, -20)]]:
			av.mira = c[1]
			await _fotogramas(20)
			_comprueba("%s: apunta %s" % [arma, c[0]], _desvio(av) < 3.0, "%.1f°" % _desvio(av))
			if _dir != "":
				get_root().get_texture().get_image().save_png(_dir.path_join("%s_%s.png" % [arma, c[0].replace(" ", "_")]))
		av.mira = Vector3(0, 1.4, -20)
		for m in [["en diagonal", Vector3(1.2, 0, -1.2)], ["de lado", Vector3(1.5, 0, 0)], ["hacia atras", Vector3(0, 0, 1.4)],
				["corriendo en diagonal", Vector3(3.0, 0, -3.0)]]:
			for i in 40:
				av.mueve(m[1], true, false, 1.0 / 60.0)
				await process_frame
			_comprueba("%s: apunta andando %s (%s)" % [arma, m[0], av.animador.current_animation], _desvio(av) < 3.0,
				"%.1f°" % _desvio(av))
		av.mueve(Vector3.ZERO, true, false, 1.0 / 60.0)
		await _fotogramas(30)
		var antes: Vector3 = av.boca_global()
		av.accion("Disparar_" + arma)
		await _fotogramas(4)
		var golpe: float = (av.boca_global() as Vector3).distance_to(antes)
		await _fotogramas(40)
		var vuelve: float = (av.boca_global() as Vector3).distance_to(antes)
		_comprueba("%s: el disparo da un golpe y vuelve" % arma, golpe > 0.01 and vuelve < 0.01,
			"%.3f m, luego %.3f m" % [golpe, vuelve])
		av.equipo.equipar_arma("")
		await _fotogramas(30)
		_comprueba("%s: al guardarla, suelta la pose" % arma, av._pose_arma.peso < 0.01)
		av.queue_free()
		await _fotogramas(2)
	print("TODO CORRECTO" if _fallos == 0 else "%d FALLOS" % _fallos)
	quit(0 if _fallos == 0 else 1)
