extends SceneTree

# Fotos del hangar:
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" \
#         --path "E:/naves mmo/client" --script tests/hangar_fotos.gd
#
# Salen en user://hangar.
#
# Monta el hangar tal como lo monta la ciudad -enterrado bajo la
# cubierta, con el techo a ras- sobre una losa que hace de pista, y con
# la ILUMINACION de scenes/Main.tscn. La luz importa: el interior es un
# sitio cerrado y con una luz de prueba cualquiera se juzga otra cosa.
#
# Tomas:
#   10  el pozo desde el aire, con la plataforma arriba
#   11  el pozo desde el aire, con la plataforma abajo
#   12  a ras de pista, junto al brocal
#   20  dentro de la bahia, con la plataforma abajo
#   21  dentro de la bahia, mirando arriba a la abertura
#   30  la nave posada en la plataforma, a media bajada
#   40  desde los ojos del piloto, de pie en la bahia

const Hangar = preload("res://scripts/HangarCiudad.gd")
const Piloto = preload("res://scripts/PilotoAPie.gd")
const SALIDA := "user://hangar"

var _cam: Camera3D
var _hangar: Node3D
var _nave: Node3D
var _tomas: Array = []
var _piloto: CharacterBody3D = null
var _mundo: Node3D = null
var _idx := 0
var _espera := 0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(SALIDA)
	var vp := get_root()
	vp.size = Vector2i(1280, 800)

	var mundo := Node3D.new()
	vp.add_child(mundo)
	_mundo = mundo

	# --- Luces de Main.tscn, incluida su aportacion a la niebla ---
	var star := DirectionalLight3D.new()
	star.light_color = Color(1.0, 0.96, 0.89)
	star.light_energy = 2.6
	star.light_specular = 1.2
	star.light_volumetric_fog_energy = 0.5
	star.shadow_enabled = true
	star.shadow_bias = 0.04
	star.shadow_normal_bias = 1.5
	star.directional_shadow_max_distance = 400.0
	mundo.add_child(star)
	star.rotation_degrees = Vector3(-52.0, 24.0, 0.0)

	var fill := DirectionalLight3D.new()
	fill.light_color = Color(0.34, 0.40, 0.52)
	fill.light_energy = 0.30
	fill.light_specular = 0.3
	mundo.add_child(fill)
	fill.rotation_degrees = Vector3(45.0, 210.0, 0.0)

	var rim := DirectionalLight3D.new()
	rim.light_color = Color(0.48, 0.64, 0.86)
	rim.light_energy = 0.55
	rim.light_specular = 0.8
	mundo.add_child(rim)
	rim.rotation_degrees = Vector3(-20.0, 120.0, 0.0)

	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.34, 0.48, 0.72)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.22, 0.235, 0.27)
	e.ambient_light_energy = 0.24
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_normalized = true
	e.glow_intensity = 0.75
	e.glow_strength = 1.0
	e.glow_bloom = 0.05
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.glow_hdr_threshold = 0.95
	e.glow_hdr_scale = 2.0
	env.environment = e
	mundo.add_child(env)

	# --- La cubierta de la ciudad: una losa con el pozo abierto ---
	# No es decorado: sin ella no se puede juzgar si el techo del hangar
	# queda enrasado, que es justo lo que hay que mirar.
	var losa := MeshInstance3D.new()
	losa.mesh = _corona(Hangar.radio_pozo(), 200.0)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.30, 0.30, 0.32)
	losa.material_override = mat
	mundo.add_child(losa)

	_hangar = Hangar.new()
	mundo.add_child(_hangar)
	_hangar.monta()

	# Una nave a escala, para ver si cabe por el pozo y en la bahia.
	# La Freelancer MAX (desde el 25/9/2026, antes el NOMAD), a tamaño real.
	var nave_esc: PackedScene = load("res://assets/naves/freelancer_max.glb")
	if nave_esc:
		_nave = nave_esc.instantiate()
		mundo.add_child(_nave)
		var ap: AnimationPlayer = _nave.get_node_or_null("AnimationPlayer")
		if ap:
			ap.play("Tren_Desplegar")
			ap.seek(2.0, true)
		_nave.visible = false

	_cam = Camera3D.new()
	_cam.fov = 70.0
	_cam.near = 0.1
	_cam.far = 4000.0
	mundo.add_child(_cam)

	# nombre, posicion, mira, altura del ascensor (0 arriba, 1 abajo), nave
	#
	# Las camaras van EN FUNCION DE LA ESCALA del hangar. Escritas a pelo
	# se quedaron dentro de una pared en cuanto el hangar paso de 1 a 2,5,
	# y las fotos salian negras sin que nada estuviera roto.
	var k := Hangar.ESCALA
	_tomas = [
		["10_pozo_arriba", Vector3(0, 46, 44) * k, Vector3(0, 0, 0), 0.0, false],
		["11_pozo_abajo", Vector3(0, 46, 44) * k, Vector3(0, 0, 0), 1.0, false],
		["12_brocal", Vector3(16, 2.2, 16) * k, Vector3(0, -2, 0) * k, 0.0, false],
		["20_bahia", Vector3(11, -12.5, 12) * k, Vector3(0, -16, 0) * k, 1.0, false],
		["21_bahia_arriba", Vector3(6, -16.5, 7) * k, Vector3(0, -4, -1) * k, 1.0, false],
		["30_nave_bajando", Vector3(13, -2.0, 13) * k, Vector3(0, -7, 0) * k, 0.5, true],
		# La ultima va por la camara DEL PILOTO, no por la del banco.
		["40_a_pie", Vector3.ZERO, Vector3.ZERO, 1.0, false],
	]


func _corona(interior: float, exterior: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var lados := 64
	for k in range(lados):
		var a1 := TAU * float(k) / float(lados)
		var a2 := TAU * float(k + 1) / float(lados)
		var i1 := Vector3(cos(a1) * interior, 0.0, sin(a1) * interior)
		var i2 := Vector3(cos(a2) * interior, 0.0, sin(a2) * interior)
		var e1 := Vector3(cos(a1) * exterior, 0.0, sin(a1) * exterior)
		var e2 := Vector3(cos(a2) * exterior, 0.0, sin(a2) * exterior)
		for v in [i1, e1, e2, i1, e2, i2]:
			st.set_normal(Vector3.UP)
			st.add_vertex(v)
	return st.commit()


func _process(_d: float) -> bool:
	if _idx >= _tomas.size():
		print("LISTO ", ProjectSettings.globalize_path(SALIDA))
		quit(0)
		return true

	var t: Array = _tomas[_idx]
	var a_pie: bool = str(t[0]).begins_with("40")
	if _espera == 0:
		if a_pie:
			# El piloto no se crea hasta aqui: la colision del hangar se
			# hornea un fotograma despues de montarlo, y soltandolo antes
			# caia hasta encontrar un suelo que todavia no estaba puesto.
			if _piloto == null:
				_piloto = Piloto.new()
				_mundo.add_child(_piloto)
				_piloto.aparece(
					_hangar.global_position + Vector3(0.0, 3.0, 9.0) * Hangar.ESCALA,
					Vector3.UP, Vector3(0.0, 0.0, -1.0))
			# Los ojos del piloto: es la vista que va a tener el jugador,
			# y no se puede juzgar desde una camara puesta a mano.
			_piloto.camara.current = true
		else:
			_cam.current = true
			_cam.look_at_from_position(t[1], t[2], Vector3.UP)
		# El ascensor se coloca de golpe: el banco dispara a los pocos
		# fotogramas y con el recorrido normal -cinco segundos- saldria
		# siempre a medio camino.
		_hangar._pos = float(t[3])
		_hangar._aplica_elevador()
		if _nave:
			_nave.visible = bool(t[4])
			if bool(t[4]):
				# Se coloca COMO LA COLOCA EL JUEGO, no a mano: la nave
				# esta posada en la cubierta y baja `caida` por el eje del
				# hangar. Plantarla centrada por construccion -que era lo
				# que hacia esta linea- daba una foto perfecta con
				# cualquier codigo, incluido el que la deslizaba de lado.
				#
				# Y TORCIDA, que es como se queda de verdad: el servidor
				# no la nivela al posarse. Con la caida aplicada por el
				# arriba de la nave, estos doce grados la corrian 6,8
				# sobre una plataforma de 12,3 de radio.
				var eje: Vector3 = _hangar.global_transform.basis.y.normalized()
				# El origen del .glb esta en el pie del tren: posada, en la cubierta.
				var cubierta := Vector3.ZERO
				_nave.position = cubierta - eje * _hangar.caida()
				_nave.rotation = Vector3(0.0, PI, deg_to_rad(12.0))

	_espera += 1
	# La toma a pie necesita que la fisica pose al piloto en el suelo.
	if _espera < (70 if a_pie else 8):
		return false
	_espera = 0

	var img := get_root().get_texture().get_image()
	img.save_png("%s/%s.png" % [SALIDA, t[0]])
	print("[foto] %s   ascensor %.0f%%  caida %.1f" % [t[0], float(t[3]) * 100.0,
		_hangar.caida()])
	_idx += 1
	return false
