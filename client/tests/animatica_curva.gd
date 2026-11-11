extends SceneTree

# LAS CUENTAS DE LAS ANIMATICAS (AnimaticaCurva.gd)
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/animatica_curva.gd
#
# Que la camara pase por cada punto a su tiempo, que entre puntos no de
# saltos ni giros raros, que la orbita gire alrededor del objetivo
# mirandolo, que la animatica sepa en que plano esta cada instante, y que un
# archivo roto se limpie en vez de reventar.

const C := preload("res://scripts/AnimaticaCurva.gd")

var fallos := 0


func _comprueba(nombre: String, ok: bool, detalle: String = "") -> void:
	if not ok:
		fallos += 1
	print(("  OK   " if ok else "  MAL  ") + nombre + ("   " + detalle if detalle != "" else ""))


func _punto(t: float, pos: Vector3, yaw_deg: float, fov: float = 60.0) -> Dictionary:
	return C.punto_de(Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), pos), t, fov)


func _initialize() -> void:
	print("=== Plano de puntos ===")
	var plano := C.plano_nuevo("libre", "espacio", "")
	plano["puntos"] = [
		_punto(0.0, Vector3(0, 2, 0), 0.0, 60.0),
		_punto(2.0, Vector3(10, 3, -5), 90.0, 40.0),
		_punto(5.0, Vector3(20, 2, 0), 170.0, 70.0),
		_punto(6.0, Vector3(22, 8, 4), 200.0, 70.0),
	]
	var pasa := true
	for p in plano["puntos"]:
		var e := C.evalua(plano, float(p["t"]))
		if (e["xf"] as Transform3D).origin.distance_to(C.v3(p["pos"])) > 1e-3 or absf(float(e["fov"]) - float(p["fov"])) > 1e-3:
			pasa = false
	_comprueba("pasa por cada punto a su tiempo", pasa)
	_comprueba("dura hasta el ultimo punto", is_equal_approx(C.duracion(plano), 6.0))

	# Sin saltos: entre dos instantes muy proximos, poco movimiento y poco giro.
	var salto := 0.0
	var giro := 0.0
	var antes: Dictionary = C.evalua(plano, 0.0)
	var dt := 1.0 / 240.0
	var t := dt
	while t <= 6.0:
		var e := C.evalua(plano, t)
		salto = maxf(salto, (e["xf"] as Transform3D).origin.distance_to((antes["xf"] as Transform3D).origin))
		var qa := (antes["xf"] as Transform3D).basis.get_rotation_quaternion()
		var qb := (e["xf"] as Transform3D).basis.get_rotation_quaternion()
		giro = maxf(giro, qa.angle_to(qb))
		antes = e
		t += dt
	_comprueba("la camara no da saltos (< 0,5 m por fotograma a 240 fps)", salto < 0.5, "%.3f m" % salto)
	_comprueba("ni giros bruscos (< 3 grados por fotograma)", rad_to_deg(giro) < 3.0, "%.2f°" % rad_to_deg(giro))

	# Giro por el camino corto: de 170 a 200 grados son 30, no 330.
	var medio := C.evalua(plano, 5.5)
	var yaw := rad_to_deg((medio["xf"] as Transform3D).basis.get_euler().y)
	_comprueba("gira por el camino corto", absf(wrapf(yaw - 185.0, -180.0, 180.0)) < 10.0, "%.1f°" % yaw)

	# Antes del primero y despues del ultimo, quieta.
	_comprueba("antes de empezar, en el primer punto", (C.evalua(plano, -1.0)["xf"] as Transform3D).origin.is_equal_approx(Vector3(0, 2, 0)))
	_comprueba("al acabar, en el ultimo", (C.evalua(plano, 99.0)["xf"] as Transform3D).origin.is_equal_approx(Vector3(22, 8, 4)))

	# Suave: mismos extremos, arranca mas despacio.
	plano["suave"] = true
	var p_suave := (C.evalua(plano, 0.2)["xf"] as Transform3D).origin
	plano["suave"] = false
	var p_normal := (C.evalua(plano, 0.2)["xf"] as Transform3D).origin
	_comprueba("con suave arranca mas despacio", p_suave.distance_to(Vector3(0, 2, 0)) < p_normal.distance_to(Vector3(0, 2, 0)))

	print("")
	print("=== Orbita ===")
	var orb := C.plano_nuevo("orbita", "", "yo")
	orb["orbita"]["radio"] = 30.0
	orb["orbita"]["alto"] = 5.0
	orb["orbita"]["vueltas"] = 6.0
	var radio_ok := true
	var mira_ok := true
	for k in range(0, 40):
		var e := C.orbita(orb, k * 0.25)
		var xf: Transform3D = e["xf"]
		var plano_xz := Vector2(xf.origin.x, xf.origin.z).length()
		if absf(plano_xz - 30.0) > 1e-3 or absf(xf.origin.y - 5.0) > 1e-3:
			radio_ok = false
		var hacia := (Vector3(0, 1, 0) - xf.origin).normalized()
		if (-xf.basis.z).dot(hacia) < 0.999:
			mira_ok = false
	_comprueba("gira a radio y altura constantes", radio_ok)
	_comprueba("y siempre mira al objetivo", mira_ok)
	var a0 := C.orbita(orb, 0.0)["xf"] as Transform3D
	var a10 := C.orbita(orb, 10.0)["xf"] as Transform3D
	_comprueba("6 vueltas por minuto: en 10 s, una vuelta entera", a0.origin.distance_to(a10.origin) < 1e-2)

	print("")
	print("=== Animatica ===")
	var an := C.nueva("prueba")
	an["planos"] = [plano, orb]
	_comprueba("dura lo que suman sus planos", is_equal_approx(C.duracion_total(an), 6.0 + 8.0))
	var en := C.plano_en(an, 7.0)
	_comprueba("a los 7 s esta en el segundo plano, 1 s dentro", int(en["i"]) == 1 and is_equal_approx(float(en["t"]), 1.0), str(en))
	_comprueba("pasado el final, en el ultimo plano", int(C.plano_en(an, 999.0)["i"]) == 1)
	_comprueba("sin planos no hay plano", int(C.plano_en(C.nueva("x"), 1.0)["i"]) == -1)

	print("")
	print("=== Archivos rotos ===")
	var rota = {"nombre": "rota", "fps": 9999, "planos": [
		{"tipo": "libre", "puntos": [{"t": 3.0, "pos": [1, 2, 3], "rot": [0, 0, 0, 1]}, {"t": 1.0, "pos": [0, 0, 0], "rot": [0, 0, 0, 0]}, {"t": 2}, "basura"]},
		{"tipo": "inventado"}, 7, {"tipo": "orbita", "orbita": {"radio": 12, "vueltas": -2}}]}
	var limpia := C.sanea(rota)
	_comprueba("se queda con los planos validos", (limpia["planos"] as Array).size() == 2)
	_comprueba("descarta los puntos sin posicion o giro y los ordena", (limpia["planos"][0]["puntos"] as Array).size() == 2
		and float(limpia["planos"][0]["puntos"][0]["t"]) == 1.0)
	_comprueba("fps dentro de rango", int(limpia["fps"]) == 120)
	var e0 := C.evalua(limpia["planos"][0], 1.5)
	_comprueba("un giro nulo en el archivo no da NaN", not is_nan((e0["xf"] as Transform3D).basis.x.x))
	_comprueba("la orbita guarda sus numeros", is_equal_approx(float(limpia["planos"][1]["orbita"]["radio"]), 12.0))
	_comprueba("lo que no es un diccionario no revienta", (C.sanea("hola")["planos"] as Array).is_empty())

	print("")
	print("=== Tomas ===")
	var actor := {"nombre": "nave", "tipo": "nave", "anims": ["andar", "correr"], "muestras": []}
	for k in range(31):
		var tt := k / 30.0
		actor["muestras"].append(C.muestra(tt, Transform3D(Basis(Vector3.UP, tt), Vector3(tt * 30.0, 0, 0)), k < 25, 0 if k < 15 else 1, tt))
	var pz := C.pose_actor(actor, 0.5 + 1.0 / 60.0)
	_comprueba("entre dos muestras, a medio camino", absf((pz["xf"] as Transform3D).origin.x - (0.5 + 1.0 / 60.0) * 30.0) < 0.01,
		str((pz["xf"] as Transform3D).origin.x))
	_comprueba("y con el giro interpolado", absf((pz["xf"] as Transform3D).basis.get_euler().y - (0.5 + 1.0 / 60.0)) < 0.01)
	_comprueba("la animacion de esa muestra", str(pz["anim"]) == "correr" and absf(float(pz["anim_pos"]) - (0.5 + 1.0 / 60.0)) < 0.01, str(pz))
	_comprueba("lo que no se veia no se ve", not bool(C.pose_actor(actor, 0.9)["visible"]) and bool(C.pose_actor(actor, 0.2)["visible"]))
	_comprueba("pasada su toma se queda en la ultima pose", not C.pose_actor(actor, 1.5).is_empty()
		and (C.pose_actor(actor, 1.5)["xf"] as Transform3D).origin.is_equal_approx((C.pose_actor(actor, 1.0)["xf"] as Transform3D).origin))
	_comprueba("y antes, en la primera", (C.pose_actor(actor, -0.5)["xf"] as Transform3D).origin.is_equal_approx(Vector3.ZERO))
	_comprueba("sin muestras no esta", C.pose_actor({"muestras": []}, 0.0).is_empty())
	_comprueba("la toma dura hasta la ultima muestra", is_equal_approx(C.duracion_toma({"actores": {"a": actor}}), 1.0))
	var con_toma := {"nombre": "t", "planos": [], "tomas": [{"nombre": "uno", "ancla": "planeta:p1", "inicio": 2.0,
		"actores": {"a": actor, "b": {"muestras": "basura"}, "c": {"muestras": [[1, 2]]}}}, "basura"]}
	var limpia2 := C.sanea(con_toma)
	_comprueba("las tomas sobreviven al archivo, sin actores rotos", (limpia2["tomas"] as Array).size() == 1
		and (limpia2["tomas"][0]["actores"] as Dictionary).size() == 1 and float(limpia2["tomas"][0]["inicio"]) == 2.0)

	print("")
	print("=== Montaje ===")
	var pm := C.plano_nuevo("orbita", "", "yo")
	pm["duracion"] = 10.0
	pm["montaje"] = {"entra": 2.0, "sale": 1.0, "rotulos": [{"texto": "NAVES", "desde": 1.0, "hasta": 5.0, "pos": "centro", "tam": 80}],
		"voz": {"texto": "Hace mucho tiempo", "desde": 6.0, "dura": 2.0}}
	_comprueba("empieza en negro", is_equal_approx(float(C.montaje_de_plano(pm, 0.0)["negro"]), 1.0))
	_comprueba("a medio fundido de entrada, gris", is_equal_approx(float(C.montaje_de_plano(pm, 1.0)["negro"]), 0.5))
	_comprueba("en medio, sin negro", float(C.montaje_de_plano(pm, 5.0)["negro"]) == 0.0)
	_comprueba("acaba en negro", is_equal_approx(float(C.montaje_de_plano(pm, 10.0)["negro"]), 1.0))
	var r3: Array = C.montaje_de_plano(pm, 3.0)["rotulos"]
	_comprueba("el rotulo sale entre sus tiempos, entero", r3.size() == 1 and is_equal_approx(float(r3[0]["alfa"]), 1.0))
	_comprueba("y entra fundido", absf(float(C.montaje_de_plano(pm, 1.2)["rotulos"][0]["alfa"]) - 0.5) < 0.01)
	_comprueba("fuera de sus tiempos no sale", (C.montaje_de_plano(pm, 6.0)["rotulos"] as Array).is_empty())
	_comprueba("el subtitulo dura lo que la voz", str(C.montaje_de_plano(pm, 7.0)["subtitulo"]) != "" and str(C.montaje_de_plano(pm, 8.5)["subtitulo"]) == "")
	var an3 := C.nueva("m")
	an3["planos"] = [C.plano_nuevo("orbita", "", "yo"), pm]
	an3["planos"][0]["duracion"] = 4.0
	_comprueba("en la animatica, el montaje de cada plano a su hora", is_equal_approx(float(C.montaje_en(an3, 4.0)["negro"]), 1.0)
		and (C.montaje_en(an3, 7.0)["rotulos"] as Array).size() == 1)
	_comprueba("bandas 2.39 en 16:9: 12,8 % arriba y abajo", absf(C.banda(2.39, 16.0 / 9.0) - 0.128) < 0.001)
	_comprueba("sin bandas si la imagen ya es mas ancha", C.banda(1.85, 2.0) == 0.0)
	var up := Vector3(0, 1, 0)
	var s0 := C.hacia_sol(up, Vector3(0, 0, -1), 90.0, 0.0)
	var s1 := C.hacia_sol(up, Vector3(0, 0, -1), 0.0, 90.0)
	_comprueba("sol a 90 grados: en la vertical", s0.is_equal_approx(up))
	_comprueba("sol a 0 grados y rumbo 90: en el horizonte, al este", absf(s1.dot(up)) < 1e-6 and s1.is_equal_approx(Vector3(0, 0, -1).cross(up).normalized()))
	var esc_rota := C.sanea({"escenario": {"sol": {"activo": true, "altura": 999, "rumbo": -30, "ref": "x"}, "nubes": 5, "bandas": 2.39},
		"planos": [{"tipo": "libre", "montaje": {"entra": 99, "rotulos": [{"texto": ""}, {"texto": "hola", "pos": "raro"}], "voz": {"texto": ""}}}]})
	var es: Dictionary = esc_rota["escenario"]
	_comprueba("el escenario se limpia al cargar", float(es["sol"]["altura"]) == 90.0 and float(es["sol"]["rumbo"]) == 330.0
		and float(es["nubes"]) == 1.0 and (es["sol"]["ref"] as Array).size() == 3)
	var mo3: Dictionary = esc_rota["planos"][0]["montaje"]
	_comprueba("y el montaje tambien", float(mo3["entra"]) == 30.0 and (mo3["rotulos"] as Array).size() == 1
		and str(mo3["rotulos"][0]["pos"]) == "abajo" and (mo3["voz"] as Dictionary).is_empty())

	print("")
	print("TODO BIEN" if fallos == 0 else "%d FALLOS" % fallos)
	quit(1 if fallos else 0)
