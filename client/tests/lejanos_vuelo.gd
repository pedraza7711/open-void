extends SceneTree

# Arboles lejanos (ImpostoresArboles): ¿aparecen o desaparecen de golpe al
# volar? CON VENTANA: todo se decide en la GPU, y sin ventana no hay GPU.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --path "E:/naves mmo/client" \
#         --script tests/lejanos_vuelo.gd
#
# Solo se dibujan los impostores, en magenta plano sobre negro (depura 8, sin
# terreno), y cada fotograma se mide cuanta pantalla cubren: en total y en una
# reticula de 20x11 zonas (la imagen reducida a cajas). Volando seguido, la
# cobertura cambia poco a poco; un arbol que aparece de golpe, o un parche o una
# mascara que se cambian mal, es un salto. Se descuenta el avance normal: el
# fallo es un salto mucho mayor que la mediana de los saltos del mismo vuelo.
#
# Comprobado rompiendo a proposito (y restaurando): cambiar el parche sin
# esperar a que su mascara este dibujada, o quitar el suavizado del borde
# del anillo, tiene que dar MAL.

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const R := 7000.0
const SEED := 3.7
const SEA := 0.30
# El bosque que encuentra planet_shots (densidad 1,00).
const BOSQUE := Vector3(-0.597136, 0.139638, 0.789893)

var _casos := [
	{"nombre": "llano 80 m a 150 m/s", "alt": 80.0, "vel": 150.0, "dur": 14.0, "desde": 1600.0},
	{"nombre": "subiendo de 40 a 1300 m", "alt": 40.0, "vel": 110.0, "dur": 14.0, "sube": 90.0, "desde": 1200.0},
	{"nombre": "rasante 25 m a 60 m/s", "alt": 25.0, "vel": 60.0, "dur": 12.0, "desde": 900.0},
]
var fallos := 0
# Calibrados con el vuelo bueno y con las roturas (ver la cabecera).
const CAMBIO_MEDIANA := 0.5
const CAMBIO_PICO := 0.35
var _cam: Camera3D


func _initialize() -> void:
	OS.set_environment("NAVES_SERVIDOR", "ws://127.0.0.1:1")
	OS.set_environment("IMPOSTORES_DEPURA", "8")
	get_root().size = Vector2i(640, 360)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	_ejecuta.call_deferred()


# Cobertura de magenta por zonas: la imagen se reduce por cajas de 2x2
# (shrink_x2 promedia) hasta 160 de ancho; el rojo de cada caja es la
# fraccion cubierta.
func _cobertura() -> PackedFloat32Array:
	var img := get_root().get_texture().get_image()
	img.convert(Image.FORMAT_RGB8)
	while img.get_width() > 160:
		img.shrink_x2()
	var z := PackedFloat32Array()
	for y in range(img.get_height()):
		for x in range(img.get_width()):
			z.append(img.get_pixel(x, y).r)
	return z


func _ejecuta() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color.BLACK
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	var we := WorldEnvironment.new()
	we.environment = env
	get_root().add_child(we)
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
		_cam = Camera3D.new()
		_cam.far = 20000.0
		_cam.near = 0.5
		# Solo la capa 2: los impostores. Ni terreno ni arboles de verdad.
		_cam.cull_mask = 2
		mundo.add_child(_cam)

		# Ruta: de `desde` metros antes del bosque hacia el.
		var eje := Vector3.UP if absf(BOSQUE.y) < 0.9 else Vector3.RIGHT
		var tb := BOSQUE.cross(eje).normalized()
		var d0 := (BOSQUE * R - tb * float(caso.desde)).normalized()
		var rumbo := (BOSQUE - d0).normalized()
		rumbo = (rumbo - d0 * rumbo.dot(d0)).normalized()

		# A radio constante sobre lo mas alto de la ruta: siguiendo el relieve, la
		# camara cabeceaba de golpe en cada loma y toda la franja de arboles se
		# movia 45 px en un fotograma (medido): el banco media su propia camara.
		var r_base := 0.0
		for i in range(61):
			var ang_i := float(caso.vel) * float(caso.dur) * float(i) / 60.0 / R
			var dir_i := (d0 * cos(ang_i) + rumbo * sin(ang_i)).normalized()
			r_base = maxf(r_base, PatchTerrain.surface_radius(dir_i, R, SEED, SEA))
		var pos_en := func(t: float) -> Vector3:
			var ang := float(caso.vel) * t / R
			var dir := (d0 * cos(ang) + rumbo * sin(ang)).normalized()
			return dir * (r_base + float(caso.alt) + float(caso.get("sube", 0.0)) * t)

		# Preparar: parche, horneado y mascara en el punto de partida.
		var p0: Vector3 = pos_en.call(0.0)
		for _i in range(900):
			_coloca(p0, pos_en.call(0.2))
			surf.update_for_viewer(p0)
			_capa_impostores(surf)
			await process_frame
			var imp = surf.get("_impostores")
			if imp and imp.listo and imp._fuera_fin > 0.0:
				break
		for _i in range(120):
			_coloca(p0, pos_en.call(0.2))
			surf.update_for_viewer(p0)
			_capa_impostores(surf)
			await process_frame
		var imp = surf.get("_impostores")
		if imp == null or not imp.listo:
			print("MAL  %s: los impostores no llegaron a estar listos" % caso.nombre)
			fallos += 1
			mundo.queue_free()
			await process_frame
			continue

		var t0 := Time.get_ticks_msec()
		var prev := PackedFloat32Array()
		var saltos_g: Array[float] = []
		var saltos_z: Array[float] = []
		var peor_g := 0.0
		var peor_z := 0.0
		var t_peor_z := 0.0
		var cob_peor_z := 0.0
		var prev_img: Image = null
		var t_peor := 0.0
		var cobertura_max := 0.0
		var rehechos := 0
		var centro: Vector3 = surf._patch_center
		var fotogramas := 0
		while true:
			var t := float(Time.get_ticks_msec() - t0) / 1000.0
			if t > float(caso.dur):
				break
			var p: Vector3 = pos_en.call(t)
			_coloca(p, pos_en.call(t + 0.2))
			surf.update_for_viewer(p)
			_capa_impostores(surf)
			await process_frame
			await RenderingServer.frame_post_draw
			if surf._patch_center != centro:
				centro = surf._patch_center
				rehechos += 1
			var z := _cobertura()
			var total := 0.0
			for v in z:
				total += v
			total /= float(z.size())
			cobertura_max = maxf(cobertura_max, total)
			if prev.size() == z.size():
				var prev_total := 0.0
				for v in prev:
					prev_total += v
				prev_total /= float(prev.size())
				var dg := absf(total - prev_total)
				# Cuanto del dibujo cambia de un fotograma al siguiente, respecto de
				# lo que hay: avanzando se desplaza poco; si los arboles cambian de
				# sitio (aunque la cobertura total no varie), casi todo.
				var dif := 0.0
				var hay := 0.0
				for i in range(z.size()):
					dif += absf(z[i] - prev[i])
					hay += z[i]
				# Con casi nada en pantalla el cociente no significa nada: hace falta
				# al menos un 0,5 % cubierto.
				var dz := dif / hay if hay > 0.005 * float(z.size()) else 0.0
				saltos_g.append(dg)
				saltos_z.append(dz)
				if dg > peor_g:
					peor_g = dg
					t_peor = t
				if dz > peor_z:
					peor_z = dz
					t_peor_z = t
					cob_peor_z = total
					if OS.get_environment("LEJANOS_PICO") != "" and dz > 0.8:
						get_root().get_texture().get_image().save_png(OS.get_environment("LEJANOS_PICO") + "_b.png")
						prev_img.save_png(OS.get_environment("LEJANOS_PICO") + "_a.png")
			prev = z
			if OS.get_environment("LEJANOS_PICO") != "":
				prev_img = get_root().get_texture().get_image()
			fotogramas += 1
			if fotogramas == 200 and OS.get_environment("LEJANOS_FOTO") != "":
				get_root().get_texture().get_image().save_png(OS.get_environment("LEJANOS_FOTO"))
				print("   foto: caras=%d bloques=%d borde=%.0f cam=%s" % [imp.caras_activas, imp.bloques_usados, imp._fuera_fin, str(get_root().get_camera_3d())])
		saltos_g.sort()
		saltos_z.sort()
		var med_g: float = saltos_g[saltos_g.size() / 2] if saltos_g.size() > 0 else 0.0
		var med_z: float = saltos_z[saltos_z.size() / 2] if saltos_z.size() > 0 else 0.0
		# Un salto: la cobertura total cambia en un fotograma mas de 8 veces la
		# mediana del vuelo y mas de 0,4 puntos de pantalla.
		# Y que el dibujo no cambie de golpe: ni de forma sostenida (mediana) ni
		# en un fotograma suelto (pico frente a la mediana).
		var ok := cobertura_max > 0.01 and peor_g < maxf(med_g * 8.0, 0.004) \
			and med_z < CAMBIO_MEDIANA and peor_z < maxf(med_z * 3.0, CAMBIO_PICO)
		if not ok:
			fallos += 1
		print("%s  %s: %d fotogramas, %d parches rehechos, cobertura max %.1f %%, salto total peor %.2f %% (t=%.2f, mediana %.3f %%), dibujo cambiado peor %.0f %% (t=%.2f, con %.1f %% cubierto; mediana %.0f %%)" % [
			"OK " if ok else "MAL", caso.nombre, fotogramas, rehechos, cobertura_max * 100.0,
			peor_g * 100.0, t_peor, med_g * 100.0, peor_z * 100.0, t_peor_z, cob_peor_z * 100.0, med_z * 100.0])
		mundo.queue_free()
		await process_frame

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLO(S)" % fallos)
	quit(0 if fallos == 0 else 1)


func _coloca(p: Vector3, adelante: Vector3) -> void:
	# Mirando adelante y algo hacia abajo, con la vertical del sitio.
	var arriba := p.normalized()
	var mira := (adelante - p).normalized() - arriba * 0.25
	_cam.look_at_from_position(p, p + mira, arriba)


func _capa_impostores(surf: Node3D) -> void:
	var imp = surf.get("_impostores")
	if imp == null:
		return
	for n in imp.get_children():
		if n is MultiMeshInstance3D:
			(n as MultiMeshInstance3D).layers = 2
