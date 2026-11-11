extends SceneTree

# Lógica de la bandada de esteleros sin ventana (EsteleroBandada.gd):
#     godot --headless --path client --script tests/esteleros_logica.gd
# Una nave falsa vuela recta a 50 m/s y 120 m sobre un planeta. Comprueba que sale una bandada,
# que todas las aves se ponen a la par a 10-50 m de la cabina (la primera a menos de 17), por delante y por encima, que se
# quedan a la par, y que al acelerar a 95 m/s se despiden y se quitan. También las condiciones.

const RADIO := 70000.0


class Planeta extends Node3D:
	var planet_type := "terrestrial"


class Nave extends Node3D:
	var planeta: Node3D
	var vel := Vector3(0, 0, 50)
	var temblor := 0.0          # °: la turbulencia también menea el morro y la velocidad
	var altitude := 120
	var is_in_atmosphere := true
	var is_landed := false
	var planet_type := "terrestrial"
	var ambiente = null

	func _busca_planeta() -> Node3D:
		return planeta

	func velocidad_cabina() -> Vector3:
		# como en el juego, no es lo que avanza en el mundo (viento): un 15 % menos
		return vel * 0.85 + Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * temblor * 0.25

	func morro_mundo() -> Vector3:
		return Vector3(randf_range(-1, 1) * deg_to_rad(temblor), randf_range(-1, 1) * deg_to_rad(temblor), 1).normalized()


var fallos := 0


# sin ventana el AnimationPlayer no avanza solo: las tomas sueltas no acabarían nunca
func _anima(b: Node, dt: float) -> void:
	for a in b.aves:
		if is_instance_valid(a["nodo"]):
			(a["nodo"].ap as AnimationPlayer).advance(dt)


func ok(cond: bool, texto: String) -> void:
	print(("OK    " if cond else "FALLO ") + texto)
	if not cond:
		fallos += 1


func _initialize() -> void:
	_corre.call_deferred()


func _corre() -> void:
	OS.set_environment("ESTELERO_YA", "1")
	var planeta := Planeta.new()
	root.add_child(planeta)
	planeta.global_position = Vector3(0, -RADIO, 0)
	var nave := Nave.new()
	nave.planeta = planeta
	root.add_child(nave)
	nave.global_position = Vector3(0, 120, 0)
	var cam := Camera3D.new()
	nave.add_child(cam)
	cam.position = Vector3(0, 2, 6)
	cam.current = true
	var b: Node3D = load("res://scripts/EsteleroBandada.gd").new()
	root.add_child(b)
	b.configura(nave)

	# condiciones
	ok(b.condiciones(120, 50, true, false, 0.0, "terrestrial"), "acompañan a 120 m y 180 km/h")
	ok(not b.condiciones(120, 85, true, false, 0.0, "terrestrial"), "a 306 km/h no pueden")
	ok(not b.condiciones(1500, 50, true, false, 0.0, "terrestrial"), "a 1500 m de altura no")
	ok(not b.condiciones(120, 50, true, true, 0.0, "terrestrial"), "posada no")
	ok(not b.condiciones(120, 50, true, false, 0.9, "terrestrial"), "de noche no")
	ok(not b.condiciones(120, 50, true, false, 0.0, "volcanic"), "en un volcánico no")

	var dt := 1.0 / 30.0
	var t := 0.0
	var t_par := -1.0
	var peor_cerca := INF
	var peor_lejos := 0.0
	var delante_ok := true
	var muestras := 0
	var anims := {}
	# turbulencia exagerada: en cada fotograma la nave da un bote de hasta 0,5 m, la cámara tiembla y
	# el morro cabecea 2° (sin el ancla suavizada las aves copiaban todo: 122 m/s²; sin temblor, 1);
	# los esteleros vuelan por su cuenta y no deben copiar el meneo
	var meneo := 0.0 if OS.get_environment("SIN_TEMBLOR") == "1" else 1.0
	nave.temblor = 2.0 * meneo
	var bote := Vector3.ZERO
	var hist := {}
	var peor_sacudida := 0.0
	while t < 60.0:
		nave.global_position -= bote
		bote = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.5 * meneo
		nave.global_position += nave.vel * dt + bote
		cam.position = Vector3(0, 2, 6) + Vector3(randf_range(-1, 1), randf_range(-1, 1), 0) * 0.15 * meneo
		b._process(dt)
		_anima(b, dt)
		t += dt
		if b.estado == "a_la_par" and t_par < 0.0:
			t_par = t
		if b.estado == "a_la_par" and t - t_par > 2.0:
			for a in b.estado_aves():
				var rel: Vector3 = a["pos"] - (nave.global_position - bote + Vector3(0, 2, 6))     # la cabina sin el bote
				peor_cerca = minf(peor_cerca, rel.length())
				peor_lejos = maxf(peor_lejos, rel.length())
				if rel.z < 5.0 or rel.y < 1.0:
					delante_ok = false
				anims[a["anim"]] = true
				muestras += 1
			# sacudida: aceleración de un fotograma a otro en el mundo (segunda diferencia)
			for a in b.aves:
				var h: Array = hist.get(a["k"], [])
				h.append((a["nodo"] as Node3D).global_position)
				if h.size() > 3:
					h.pop_front()
				hist[a["k"]] = h
				if h.size() == 3:
					var sac: float = (h[2] - 2.0 * h[1] + h[0]).length() / (dt * dt)
					peor_sacudida = maxf(peor_sacudida, sac)
		if b.estado == "a_la_par" and t - t_par > 12.0:
			break
	ok(b.bandadas == 1, "sale una bandada (%d)" % b.bandadas)
	ok(t_par > 0.0 and t_par < 40.0, "se ponen a la par en %.1f s" % t_par)
	ok(muestras > 0 and peor_cerca > 10.0 and peor_cerca < 17.0 and peor_lejos < 50.0,
		"a la par entre %.1f y %.1f m de la cabina" % [peor_cerca, peor_lejos])
	ok(delante_ok, "siempre por delante y por encima de la cabina")
	ok(peor_sacudida < 12.0, "vuelan suave aunque la nave tiemble: aceleración máx %.1f m/s²" % peor_sacudida)
	nave.temblor = 0.0
	nave.global_position -= bote
	cam.position = Vector3(0, 2, 6)
	ok(anims.has("a_la_par_izq") or anims.has("a_la_par_der"), "miran a la nave: %s" % str(anims.keys()))

	# acelerón: el más cercano se lleva el rebufo; luego se van
	var hubo_rebufo := false
	var peor_z_acel := INF
	var t0 := t
	while t - t0 < 40.0:
		var v := minf(95.0, 50.0 + (t - t0) * 11.0)
		nave.vel = Vector3(0, 0, v)
		nave.global_position += nave.vel * dt
		b._process(dt)
		_anima(b, dt)
		t += dt
		if b.estado == "a_la_par":
			for a in b.estado_aves():
				var rz: float = (a["pos"] - cam.global_position).z
				if rz < peor_z_acel: peor_z_acel = rz
		for a in b.estado_aves():
			if a["anim"] == "rebufo":
				hubo_rebufo = true
		if b.estado == "nada":
			break
	print("  acelerando, el más atrasado a %.1f m por delante de la cabina" % peor_z_acel)
	ok(peor_z_acel > 6.0, "al acelerar se quedan algo atrás pero por delante (%.1f m)" % peor_z_acel)
	ok(hubo_rebufo, "el acelerón le pega el rebufo a uno")
	ok(b.estado == "nada" and b.aves.is_empty(), "al pasar de 250 km/h se despiden y se quitan (%.1f s)" % (t - t0))
	print("FALLOS: %d" % fallos)
	quit(1 if fallos > 0 else 0)
