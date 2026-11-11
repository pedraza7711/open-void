extends SceneTree

# EL MODO DIRECTOR DE VERDAD (DirectorModo.gd sobre ModoFoto.gd)
#
#     DIRECTOR=1 "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/director_modo.gd
#
# Monta un planeta y una nave de mentira, entra en el modo foto, marca puntos
# como lo haria un admin y reproduce a pasos fijos (como el render a
# fotogramas fijos), comprobando donde queda la camara:
#   - un plano libre pasa por sus puntos, y va pegado al planeta aunque gire;
#   - uno de seguir viaja con la nave aunque se mueva;
#   - una orbita gira alrededor de la nave mirandola;
#   - la animatica entera encadena los planos, guardar y cargar no pierde nada;
#   - sin ser admin no hay director;
#   - TOMAS: fuera del modo foto, Ctrl+Mayus+R graba a la nave mientras se mueve;
#     al ensayar, una copia (sin colision, sin camara, sin scripts) repite la toma
#     aunque la nave de verdad este en otro sitio, y la original se esconde; un
#     plano puede seguir a la copia; se graba una segunda toma con la primera
#     repitiendose; un actor que ya no existe no rompe nada.

const C := preload("res://scripts/AnimaticaCurva.gd")

var fallos := 0


class MainFalso extends Node3D:
	var active_ships := {}
	var local_ship_node: Node3D = null


class Entidad extends Node3D:
	var entity_type := "ship"
	var player_id := ""


class NaveConPivote extends Entidad:
	var visual_pivot: Node3D = null


class AmbienteFalso extends Node:
	var clima_forzado := -1.0


func _comprueba(nombre: String, ok: bool, detalle: String = "") -> void:
	if not ok:
		fallos += 1
	print(("  OK   " if ok else "  MAL  ") + nombre + ("   " + detalle if detalle != "" else ""))


var _hecho := false


func _process(_d: float) -> bool:
	# La prueba espera a veces (la voz): termina ella misma con quit().
	if not _hecho:
		_hecho = true
		_prueba()
	return false


func _prueba() -> void:
	var main := MainFalso.new()
	main.name = "Main"
	root.add_child(main)
	var planeta := Entidad.new()
	planeta.entity_type = "planet"
	planeta.player_id = "p1"
	main.add_child(planeta)
	planeta.global_position = Vector3(0, -5000, 0)
	main.active_ships["p1"] = planeta
	var nave := Entidad.new()
	nave.player_id = "n1"
	main.add_child(nave)
	nave.global_position = Vector3(30, 10, -40)
	main.active_ships["n1"] = nave
	main.local_ship_node = nave

	var cam_juego := Camera3D.new()
	main.add_child(cam_juego)
	cam_juego.global_position = Vector3(0, 20, 50)
	cam_juego.make_current()

	var foto: CanvasLayer = load("res://scripts/ModoFoto.gd").new()
	foto.setup(main, null)
	main.add_child(foto)
	var dir: Node = load("res://scripts/DirectorModo.gd").new()
	dir.setup(main, foto)
	foto.add_child(dir)
	_comprueba("hay director para un admin", dir.es_admin())

	foto._entra()
	var cam: Camera3D = foto.camara()
	_comprueba("el modo foto tiene su camara", cam != null and cam.current)

	print("")
	print("=== Plano libre, pegado al planeta ===")
	dir.nuevo_plano("libre")
	var p0: Dictionary = dir.plano_actual()
	_comprueba("el plano libre se ancla al planeta cercano", str(p0["ancla"]) == "planeta:p1", str(p0["ancla"]))
	var sitios := [Transform3D(Basis.IDENTITY, Vector3(0, 20, 50)),
		Transform3D(Basis(Vector3.UP, 0.8), Vector3(40, 25, 20)),
		Transform3D(Basis(Vector3.UP, 1.6), Vector3(60, 15, -30))]
	for xf in sitios:
		foto.pon_camara(xf, 60.0, {})
		dir.marca_punto()
	_comprueba("tres puntos a 0, 3 y 6 s", (p0["puntos"] as Array).size() == 3 and is_equal_approx(float(p0["puntos"][2]["t"]), 6.0))
	# Reproducir a pasos fijos de 1/60 s y mirar al llegar a cada punto.
	dir.paso_fijo = 1.0 / 60.0
	dir.reproduce_plano()
	_comprueba("al reproducir, el director lleva la camara", dir.pilotando())
	var fotogramas := 0
	var en_puntos := true
	while dir.pilotando() and fotogramas < 2000:
		dir._process(0.0)
		fotogramas += 1
		if fotogramas == 180 and cam.global_position.distance_to(sitios[1].origin) > 0.05:
			en_puntos = false
	_comprueba("pasa por el punto de los 3 s", en_puntos)
	_comprueba("dura lo que dice: 6 s = 360 fotogramas", absi(fotogramas - 360) <= 1, str(fotogramas))
	_comprueba("acaba en el ultimo punto", cam.global_position.distance_to(sitios[2].origin) < 0.01)
	_comprueba("al acabar, devuelve el mando", not dir.pilotando())

	# El planeta gira: el plano gira con el.
	planeta.rotate_y(0.5)
	dir.reproduce_plano()
	for k in range(360):
		dir._process(0.0)
	# Donde estaba el ultimo punto respecto al planeta sin girar, girado con el.
	var esperado: Vector3 = Transform3D(planeta.global_basis, planeta.global_position) * (Transform3D(Basis.IDENTITY, Vector3(0, -5000, 0)).affine_inverse() * sitios[2].origin)
	_comprueba("si el planeta gira, el plano gira con el", cam.global_position.distance_to(esperado) < 0.05, "%.3f m" % cam.global_position.distance_to(esperado))
	planeta.rotation = Vector3.ZERO

	print("")
	print("=== Seguir a la nave ===")
	dir._refresca_objetivos()
	dir.nuevo_plano("seguir")
	var p1: Dictionary = dir.plano_actual()
	_comprueba("el plano de seguir va con la nave (yo)", str(p1["objetivo"]) == "yo")
	foto.pon_camara(Transform3D(Basis.IDENTITY, nave.global_position + Vector3(0, 3, 12)), 70.0, {})
	dir.marca_punto()
	foto.pon_camara(Transform3D(Basis.IDENTITY, nave.global_position + Vector3(5, 3, 12)), 70.0, {})
	dir.marca_punto()
	dir.reproduce_plano()
	var desfase_max := 0.0
	for k in range(180):
		nave.global_position += Vector3(2.0, 0, 0)    # 120 m/s hacia +x
		dir._process(0.0)
		var rel := cam.global_position - nave.global_position
		var t := (k + 1) / 60.0
		var xf_p: Transform3D = C.evalua(p1, t)["xf"]
		var quiero: Vector3 = (dir.marco(p1) as Transform3D).basis * xf_p.origin
		desfase_max = maxf(desfase_max, rel.distance_to(quiero))
	_comprueba("la camara viaja con la nave aunque se mueva", desfase_max < 0.01, "%.4f m" % desfase_max)
	dir.para()

	print("")
	print("=== Orbita ===")
	# La orbita usa la vertical del planeta (no la del mundo): se mide en su marco.
	var p_tmp := C.plano_nuevo("orbita", "", "yo")
	var m0: Transform3D = dir.marco(p_tmp)
	foto.pon_camara(Transform3D(Basis.IDENTITY, m0 * Vector3(0, 6, 25)), 55.0, {})
	dir.nuevo_plano("orbita")
	var p2: Dictionary = dir.plano_actual()
	_comprueba("la orbita toma el radio de donde esta la camara", absf(float(p2["orbita"]["radio"]) - 25.0) < 0.01, str(p2["orbita"]["radio"]))
	dir.reproduce_plano()
	var radio_ok := true
	var mira_ok := true
	for k in range(300):
		dir._process(0.0)
		var rel: Vector3 = (dir.marco(p2) as Transform3D).affine_inverse() * cam.global_position
		if absf(Vector2(rel.x, rel.z).length() - 25.0) > 0.05 or absf(rel.y - 6.0) > 0.05:
			radio_ok = false
		var hacia := (nave.global_position + Vector3(0, 1, 0) - cam.global_position).normalized()
		if (-cam.global_basis.z).dot(hacia) < 0.999:
			mira_ok = false
	_comprueba("gira alrededor de la nave a su radio y altura, con la vertical del planeta", radio_ok)
	_comprueba("mirandola todo el rato", mira_ok)
	dir.para()

	print("")
	print("=== Animatica entera y archivo ===")
	var total := C.duracion_total(dir.animatica)
	dir.reproduce_todo()
	var n := 0
	while dir.pilotando() and n < 10000:
		dir._process(0.0)
		n += 1
	_comprueba("la animatica entera dura lo que suman sus planos", absi(n - int(round(total * 60.0))) <= 1, "%d fotogramas, %.2f s" % [n, total])
	dir._nombre.text = "Banco Director Ñ!"
	var nombre: String = dir.guarda()
	_comprueba("el nombre del archivo queda limpio", nombre == "banco_director_", nombre)
	var antes := JSON.stringify(dir.animatica)
	dir.animatica = C.nueva("otra")
	_comprueba("se vuelve a cargar igual", dir.carga(nombre) and JSON.stringify(dir.animatica) == antes)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.CARPETA + "/" + nombre + ".json"))

	print("")
	print("=== Teclas ===")
	var ev := InputEventKey.new()
	ev.pressed = true
	ev.keycode = KEY_F
	var n_pts: int = (dir.plano_actual()["puntos"] as Array).size()
	dir.plano_i = 0
	n_pts = (dir.plano_actual()["puntos"] as Array).size()
	_comprueba("[F] marca un punto", dir.atiende(ev) and (dir.plano_actual()["puntos"] as Array).size() == n_pts + 1)
	ev.keycode = KEY_G
	_comprueba("[G] reproduce", dir.atiende(ev) and dir.pilotando())
	ev.keycode = KEY_ESCAPE
	_comprueba("[Esc] para", dir.atiende(ev) and not dir.pilotando())
	ev.keycode = KEY_W
	_comprueba("las teclas de mover siguen siendo del modo foto", not dir.atiende(ev))

	# Un piloto que no es admin: ni teclas del director ni camara sin atar.
	OS.set_environment("DIRECTOR", "0")
	ev.keycode = KEY_F
	_comprueba("sin ser admin, [F] no es del director", not dir.atiende(ev) and not dir.sin_limite())
	OS.set_environment("DIRECTOR", "1")

	foto._sale()
	_comprueba("al salir del modo foto, la camara de juego vuelve", cam_juego.current)

	print("")
	print("=== Tomas de actores ===")
	# La nave: algo que se ve, un cuerpo que choca, una camara y una animacion.
	var malla := MeshInstance3D.new()
	malla.name = "Casco"
	malla.mesh = BoxMesh.new()
	nave.add_child(malla)
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = 3
	var forma := CollisionShape3D.new()
	forma.shape = BoxShape3D.new()
	cuerpo.add_child(forma)
	nave.add_child(cuerpo)
	var cam_nave := Camera3D.new()
	nave.add_child(cam_nave)
	var ap := AnimationPlayer.new()
	ap.name = "AnimationPlayer"
	var lib := AnimationLibrary.new()
	var anim := Animation.new()
	anim.length = 2.0
	var pista := anim.add_track(Animation.TYPE_VALUE)
	anim.track_set_path(pista, NodePath("Casco:position"))
	anim.track_insert_key(pista, 0.0, Vector3.ZERO)
	anim.track_insert_key(pista, 2.0, Vector3(0, 4, 0))
	lib.add_animation("tren", anim)
	ap.add_animation_library("", lib)
	nave.add_child(ap)
	ap.play("tren")

	dir.animatica = C.nueva("con_tomas")
	dir.plano_i = -1
	var ctrl_r := InputEventKey.new()
	ctrl_r.pressed = true
	ctrl_r.keycode = KEY_R
	ctrl_r.ctrl_pressed = true
	ctrl_r.shift_pressed = true
	_comprueba("Ctrl+Mayús+R empieza a grabar (fuera del modo foto)", dir.atiende_fuera(ctrl_r) and dir.tomas.grabando())
	var centro := Vector3(0, 30, 0)
	var donde := {}
	for k in range(180):
		var tt := (k + 1) / 60.0
		nave.global_position = centro + Vector3(cos(tt) * 50.0, 0, sin(tt) * 50.0)
		nave.global_basis = Basis(Vector3.UP, -tt)
		ap.advance(1.0 / 60.0)
		dir.tomas._process(1.0 / 60.0)
		donde[k] = nave.global_position
	_comprueba("Ctrl+Mayús+R la para", dir.atiende_fuera(ctrl_r) and not dir.tomas.grabando())
	var tm: Array = dir.animatica["tomas"]
	_comprueba("queda una toma con la nave", tm.size() == 1 and (tm[0]["actores"] as Dictionary).has("yo_nave"), str(tm.size()))
	var ac: Dictionary = tm[0]["actores"]["yo_nave"] if tm.size() == 1 else {}
	_comprueba("unas 30 muestras por segundo durante 3 s", absi((ac.get("muestras", []) as Array).size() - 91) <= 2, str((ac.get("muestras", []) as Array).size()))
	_comprueba("la primera, en el segundo 0", (ac.get("muestras", []) as Array).size() > 0 and float(ac["muestras"][0][0]) == 0.0)
	_comprueba("anclada al planeta y con su animacion", str(tm[0]["ancla"]) == "planeta:p1" and (ac["anims"] as Array).has("tren"))
	_comprueba("y se ha guardado sola", FileAccess.file_exists(dir.CARPETA + "/" + str(dir.animatica["nombre"]) + ".json"))

	# La nave de verdad se va lejos: la copia tiene que repetir la toma, no seguirla.
	nave.global_position = Vector3(5000, 30, 5000)
	foto._entra()
	# Cada vez que se entra, el modo foto estrena camara.
	cam = foto.camara()
	dir.pon_escena(1.5)
	var copia: Node3D = dir.tomas.copia_de(0, "yo_nave")
	var en_toma: Vector3 = donde[89]
	_comprueba("la copia esta donde estaba la nave a los 1,5 s", copia != null and copia.global_position.distance_to(en_toma) < 0.2,
		"%.3f m" % (copia.global_position.distance_to(en_toma) if copia else -1.0))
	_comprueba("y la original se esconde", not nave.visible)
	var limpia := copia != null and copia.find_children("*", "Camera3D", true, false).is_empty() \
		and copia.process_mode == Node.PROCESS_MODE_DISABLED
	for b in (copia.find_children("*", "CollisionObject3D", true, false) if copia else []):
		if (b as CollisionObject3D).collision_layer != 0:
			limpia = false
	_comprueba("la copia no choca, no tiene camara ni hace nada sola", limpia)
	var casco := copia.get_node_or_null("Casco") as Node3D if copia else null
	_comprueba("la animacion de la copia va al mismo instante", casco != null and absf(casco.position.y - 4.0 * 1.5 / 2.0) < 0.15,
		str(casco.position if casco else "sin casco"))

	# Un plano que sigue a la copia: la camara va con la toma, no con la nave de verdad.
	dir._refresca_objetivos()
	var idx := -1
	for i in range(dir._objetivo.item_count):
		if str(dir._objetivo.get_item_metadata(i)) == "toma:0:yo_nave":
			idx = i
	_comprueba("la copia sale entre los objetivos", idx >= 0)
	dir._objetivo.select(maxi(idx, 0))
	dir.pon_escena(0.0)
	dir.nuevo_plano("seguir")
	var ps: Dictionary = dir.plano_actual()
	var m_c: Transform3D = dir.marco(ps)
	foto.pon_camara(Transform3D(Basis.IDENTITY, m_c * Vector3(0, 5, 20)), 60.0, {})
	dir.marca_punto()
	foto.pon_camara(Transform3D(Basis.IDENTITY, m_c * Vector3(0, 5, 20)), 60.0, {})
	dir.pon_escena(3.0)
	m_c = dir.marco(ps)
	foto.pon_camara(Transform3D(Basis.IDENTITY, m_c * Vector3(0, 5, 20)), 60.0, {})
	dir.marca_punto()
	_comprueba("el segundo punto toma el instante de la escena (3 s)", absf(float(ps["puntos"][1]["t"]) - 3.0) < 0.01, str(ps["puntos"][1]["t"]))
	dir.reproduce_plano()
	var desvio := 0.0
	for k in range(170):
		dir._process(0.0)
		var rel: Vector3 = copia.global_transform.affine_inverse() * cam.global_position
		desvio = maxf(desvio, rel.distance_to(Vector3(0, 5, 20)))
	_comprueba("la camara acompaña a la copia por la toma", desvio < 0.05, "%.3f m" % desvio)
	dir.para()

	# Por capas: grabar otra toma con la primera repitiendose.
	foto._sale()
	_comprueba("al salir, la original vuelve y no quedan copias", nave.visible and not is_instance_valid(copia) or (is_instance_valid(copia) and copia.is_queued_for_deletion()))
	dir.atiende_fuera(ctrl_r)
	for k in range(30):
		nave.global_position = Vector3(100 + k, 30, 0)
		dir.tomas._process(1.0 / 60.0)
	var copia1: Node3D = dir.tomas.copia_de(0, "yo_nave")
	_comprueba("mientras se graba, la toma anterior se repite y la nave se ve", copia1 != null and copia1.visible and nave.visible)
	dir.atiende_fuera(ctrl_r)
	_comprueba("y queda una segunda toma", (dir.animatica["tomas"] as Array).size() == 2)

	# Un actor que ya no existe.
	(dir.animatica["tomas"][0]["actores"] as Dictionary)["fantasma"] = {"nombre": "Ido", "muestras": ac["muestras"], "anims": []}
	foto._entra()
	dir.pon_escena(1.0)
	_comprueba("un actor que ya no esta no rompe nada", dir.tomas.copia_de(0, "fantasma") == null)
	foto._sale()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.CARPETA + "/" + str(dir.animatica["nombre"]) + ".json"))

	print("")
	print("=== Actitud de la nave (VisualPivot) ===")
	# Como la de verdad: la raiz solo lleva el rumbo y el cabeceo y el alabeo van en el
	# VisualPivot. En el render la copia sale de una nave que esta a otra cosa (25/10: salia
	# de morro): la actitud tiene que ser la grabada.
	var nv := NaveConPivote.new()
	nv.player_id = "n2"
	main.add_child(nv)
	var piv := Node3D.new()
	piv.name = "VisualPivot"
	nv.add_child(piv)
	nv.visual_pivot = piv
	main.local_ship_node = nv
	nave.visible = true
	dir.animatica = C.nueva("actitud")
	dir.atiende_fuera(ctrl_r)
	var grabada := {}
	for k in range(60):
		var tt := (k + 1) / 60.0
		nv.global_position = Vector3(tt * 40.0, 200.0, 0.0)
		nv.global_basis = Basis(Vector3.UP, 0.6)
		piv.basis = Basis(Vector3.RIGHT, deg_to_rad(15.0 + 20.0 * tt)) * Basis(Vector3.BACK, deg_to_rad(-25.0))
		dir.tomas._process(1.0 / 60.0)
		grabada[k] = piv.global_basis
	dir.atiende_fuera(ctrl_r)
	var ms_v: Array = dir.animatica["tomas"][0]["actores"]["yo_nave"]["muestras"]
	_comprueba("la toma guarda la actitud del VisualPivot", ms_v[0].size() == 15, str(ms_v[0].size()))
	# La nave de verdad, ahora de morro: la copia no debe heredarlo.
	piv.basis = Basis(Vector3.RIGHT, deg_to_rad(-80.0))
	foto._entra()
	dir.pon_escena(29.0 / 60.0)
	var cv: Node3D = dir.tomas.copia_de(0, "yo_nave")
	var piv_c := cv.get_node_or_null("VisualPivot") as Node3D if cv else null
	var err_a := 180.0
	if piv_c:
		err_a = rad_to_deg(Quaternion(piv_c.global_basis.orthonormalized()).angle_to(Quaternion((grabada[28] as Basis).orthonormalized())))
	_comprueba("la copia lleva la actitud grabada, no la de la nave de ahora", err_a < 1.5, "%.2f grados" % err_a)
	# Una toma de antes del arreglo (sin actitud): nivelada con la vertical del planeta.
	for s in ms_v:
		s.resize(11)
	dir.pon_escena(29.0 / 60.0)
	var radial := (cv.global_position - planeta.global_position).normalized() if cv else Vector3.ZERO
	var err_v := rad_to_deg(piv_c.global_basis.y.normalized().angle_to(radial)) if piv_c else 180.0
	var err_r := rad_to_deg(piv_c.global_basis.z.slide(radial).normalized().angle_to(cv.global_basis.z.slide(radial).normalized())) if piv_c else 180.0
	_comprueba("una toma vieja sale nivelada y con su rumbo", err_v < 0.5 and err_r < 0.5, "%.2f / %.2f grados" % [err_v, err_r])
	foto._sale()
	main.local_ship_node = nave
	nv.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.CARPETA + "/actitud.json"))

	print("")
	print("=== Escenario y montaje ===")
	var sol := DirectionalLight3D.new()
	sol.name = "StarLight"
	main.add_child(sol)
	sol.global_basis = Basis.looking_at(Vector3(0.3, -0.8, 0.5).normalized(), Vector3.UP)
	var sol_antes := sol.global_transform
	var sh := Shader.new()
	sh.code = "shader_type spatial;\nuniform vec3 sun_direction;\nvoid fragment() { ALBEDO = sun_direction; }"
	var mat_sol := ShaderMaterial.new()
	mat_sol.shader = sh
	mat_sol.set_shader_parameter("sun_direction", -sol.global_basis.z)
	var malla_sol := MeshInstance3D.new()
	malla_sol.mesh = BoxMesh.new()
	malla_sol.material_override = mat_sol
	planeta.add_child(malla_sol)
	var nubes_mat := ShaderMaterial.new()
	nubes_mat.shader = load("res://shaders/planet_clouds_vol.gdshader") if ResourceLoader.exists("res://shaders/planet_clouds_vol.gdshader") else null
	if nubes_mat.shader:
		nubes_mat.set_shader_parameter("coverage", 0.55)
	var malla_nubes := MeshInstance3D.new()
	malla_nubes.mesh = SphereMesh.new()
	malla_nubes.material_override = nubes_mat
	planeta.add_child(malla_nubes)
	var amb := AmbienteFalso.new()
	amb.name = "AmbientePlaneta"
	planeta.add_child(amb)
	var rotulo_nave := Label3D.new()
	rotulo_nave.text = "PilotoCarga"
	nave.add_child(rotulo_nave)

	dir.animatica = C.nueva("escenario")
	foto._entra()
	cam = foto.camara()
	# La hora se mide en un punto del suelo del planeta.
	foto.pon_camara(Transform3D(Basis.IDENTITY, planeta.global_position + Vector3(0, 5000, 0)), 60.0, {})
	dir._ui["sol"].button_pressed = true
	dir._ui["altura"].value = 30.0
	dir._ui["rumbo"].value = 90.0
	var arriba_ref := Vector3.UP
	var al_sol := sol.global_basis.z.normalized()
	_comprueba("el sol queda a 30 grados sobre el horizonte del sitio", absf(rad_to_deg(asin(al_sol.dot(arriba_ref))) - 30.0) < 0.5,
		"%.2f°" % rad_to_deg(asin(al_sol.dot(arriba_ref))))
	var dir_mat: Vector3 = mat_sol.get_shader_parameter("sun_direction")
	_comprueba("los materiales que copiaron el sol giran con el", dir_mat.is_equal_approx(-sol.global_basis.z), str(dir_mat))
	dir._ui["altura"].value = 5.0
	dir_mat = mat_sol.get_shader_parameter("sun_direction")
	_comprueba("y al cambiar la hora no se acumula el giro", dir_mat.is_equal_approx(-sol.global_basis.z))
	dir._ui["nubes"].select(1)
	dir._ui["nubes"].item_selected.emit(1)
	if nubes_mat.shader:
		_comprueba("despejado: las nubes a cero", float(nubes_mat.get_shader_parameter("coverage")) == 0.0)
	dir._ui["temporal"].select(3)
	dir._ui["temporal"].item_selected.emit(3)
	_comprueba("temporal fuerte en las comarcas", amb.clima_forzado == 1.0)
	_comprueba("los nombres se esconden", not rotulo_nave.visible)
	dir._ui["bandas"].select(3)
	dir._ui["bandas"].item_selected.emit(3)
	_comprueba("bandas de cine 2,39", dir.montaje._banda_arriba.visible and dir.montaje._banda_abajo.visible)
	_comprueba("la capa de montaje cubre la pantalla", dir.montaje.size.x > 100.0 and dir.montaje._negro.size.x > 100.0
		and dir.montaje._banda_arriba.size.y > 10.0, "%s / banda %s" % [dir.montaje.size, dir.montaje._banda_arriba.size])

	# Un plano con fundido de entrada, un rotulo y una voz sin F5.
	dir.nuevo_plano("orbita")
	var po: Dictionary = dir.plano_actual()
	po["objetivo"] = "yo"
	po["duracion"] = 4.0
	po["montaje"]["entra"] = 1.0
	po["montaje"]["sale"] = 1.0
	po["montaje"]["rotulos"] = [{"texto": "NAVES", "desde": 1.0, "hasta": 3.0, "pos": "centro", "tam": 80}]
	var voz_ok := [null]
	dir.genera_voz("Una prueba sin servidor", "radio_locutor", 0.5, func(ok, motivo): voz_ok[0] = [ok, motivo])
	var espera_v := 0
	while voz_ok[0] == null and espera_v < 100:
		await create_timer(0.1).timeout
		espera_v += 1
	_comprueba("la voz se genera, o sin F5 avisa sin romper nada", voz_ok[0] != null and (bool(voz_ok[0][0]) or str(voz_ok[0][1]) != ""), str(voz_ok[0]))
	dir.paso_fijo = 1.0 / 60.0
	dir.reproduce_plano()
	for k in range(30):
		dir._process(0.0)
	_comprueba("a medio fundido de entrada, la imagen a medio negro", dir.montaje._negro.visible and absf(dir.montaje._negro.color.a - 0.5) < 0.05,
		str(dir.montaje._negro.color.a))
	for k in range(90):
		dir._process(0.0)
	var rot_visible := false
	for l in dir.montaje._rotulos:
		if (l as Label).visible and (l as Label).text == "NAVES":
			rot_visible = true
	_comprueba("a los 2 s se ve el rotulo", rot_visible)
	# El subtitulo dura lo que la voz (con el F5 apagado, lo que se tarda en leerlo).
	var vz: Dictionary = po["montaje"]["voz"]
	var vdur: float = float(vz["dura"]) if float(vz.get("dura", 0.0)) > 0.0 else maxf(1.5, str(vz["texto"]).length() / 14.0)
	var t_ahora := 2.0
	_comprueba("el subtitulo sale mientras dura la voz (%.1f s)" % vdur, dir.montaje._sub.visible == (t_ahora <= 0.5 + vdur)
		and (not dir.montaje._sub.visible or dir.montaje._sub.text == "Una prueba sin servidor"))
	for k in range(int((0.5 + vdur - t_ahora) * 60.0) + 10):
		dir._process(0.0)
	_comprueba("y luego se quita", not dir.montaje._sub.visible)
	dir.para()
	_comprueba("al parar se quita el montaje", not dir.montaje._negro.visible)

	# Guardar y cargar conserva escenario y montaje.
	dir._nombre.text = "banco_escenario"
	dir.guarda()
	var antes_txt := JSON.stringify(dir.animatica)
	dir.carga("banco_escenario")
	_comprueba("escenario y montaje se guardan y se cargan", JSON.stringify(dir.animatica) == antes_txt)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(dir.CARPETA + "/banco_escenario.json"))

	foto._sale()
	_comprueba("al salir, el sol vuelve a su sitio", sol.global_transform.is_equal_approx(sol_antes))
	_comprueba("y los materiales tambien", (mat_sol.get_shader_parameter("sun_direction") as Vector3).is_equal_approx(-sol_antes.basis.z))
	if nubes_mat.shader:
		_comprueba("las nubes vuelven", is_equal_approx(float(nubes_mat.get_shader_parameter("coverage")), 0.55))
	_comprueba("el temporal vuelve", amb.clima_forzado == -1.0)
	_comprueba("los nombres vuelven", rotulo_nave.visible)
	_comprueba("las bandas se quitan", not dir.montaje._banda_arriba.visible)

	print("")
	print("=== Render ===")
	var R := load("res://scripts/DirectorRender.gd")
	var args: Array = R.argumentos(["--path", "E:/juego", "--script", "tests/x.gd", "--remote-debug", "tcp://127.0.0.1:6007",
		"--position", "10,10", "--resolution=800x600", "--verbose"], 60, "1920x1080", "corto", "ws://127.0.0.1:8080")
	_comprueba("al render le llega el proyecto", args.slice(0, 2) == ["--path", "E:/juego"], str(args))
	_comprueba("pero no el script del banco ni lo del editor", not args.has("--script") and not args.has("tests/x.gd")
		and not args.has("--remote-debug") and not args.has("tcp://127.0.0.1:6007") and not args.has("--position") and not args.has("--resolution=800x600"))
	_comprueba("y si el paso fijo y el rodaje (resolucion y fps)", args[args.find("--fixed-fps") + 1] == "60" and not args.has("--write-movie")
		and args.has("--rodaje=corto") and args.find("--") < args.find("--rodaje=corto")
		and args.has("--rodaje_res=1920x1080") and args.has("--rodaje_fps=60"))
	_comprueba("lo demas se conserva", args.has("--verbose"))
	# En la beta, el lanzador pasa -- --servidor=... --assets=...: el rodaje necesita los assets.
	var beta: Array = R.argumentos([], 60, "1920x1080", "corto", "ws://1.2.3.4:8080",
		["--servidor=ws://1.2.3.4:8080", "--assets=C:/beta/assets.pck", "--rodaje=viejo"])
	_comprueba("en la beta le llegan los assets", beta.has("--assets=C:/beta/assets.pck") and beta.find("--") < beta.find("--assets=C:/beta/assets.pck"), str(beta))
	_comprueba("y un solo servidor y un solo rodaje", beta.count("--servidor=ws://1.2.3.4:8080") == 1 and not beta.has("--rodaje=viejo"))

	print("")
	print("TODO BIEN" if fallos == 0 else "%d FALLOS" % fallos)
	quit(1 if fallos else 0)
