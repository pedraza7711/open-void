extends Node3D

# ============================================================
#  ARBOLES LEJANOS: impostores colocados en la GPU
#
#  Los arboles de verdad (PlanetSurface, siembra cercana) llegan a unos
#  300 m: los decide la CPU uno a uno y cada uno tiene cientos de
#  triangulos. Mas alla, hasta ALCANCE, un cartel de dos triangulos con la
#  foto de su especie, y todo lo que la CPU decidia (donde, si hay bosque,
#  a que altura, que especie) lo decide arboles_impostor.gdshader en la GPU,
#  con la misma mascara de bosque que pinta el terreno. La CPU no hace nada
#  por arbol: solo pasa la malla del parche como textura cuando se rehace.
#
#  Piezas:
#    - _hornea: una foto de cada especie (color y normal) en un atlas, con
#      las mallas ya teñidas al color de bosque del planeta. Se hace una vez
#      por planeta en un SubViewport. Sin ventana no se dibuja nada y los
#      impostores quedan apagados.
#    - Tres MultiMeshInstance3D que comparten un MultiMesh sin datos: una
#      por cara del cubo que toque el anillo. Cada celda pertenece a una sola
#      cara, asi que cruzar una arista no cambia ningun arbol de sitio.
#    - El relevo con los arboles de verdad: el mismo tramo de fundido en el
#      que ellos se van (fade_ini - fade_fin de vegetacion_viento).
# ============================================================

const SHADER := preload("res://shaders/arboles_impostor.gdshader")
const SHADER_MASCARA := preload("res://shaders/arboles_mascara.gdshader")
const BX := preload("res://scripts/BiomasExtra.gd")
# Texels por lado de la mascara de bosque. A ras de suelo el parche mide ~2 km
# (2 m por texel); a 1200 m de altura, ~11 km (10 m): la mancha mas fina de
# la humedad es de 13 m.
const MASCARA := 1024
# Igual que PlanetSurface.ARBOL_RED: la misma densidad por metro cuadrado.
const CELDA := 6.0
# Distancia (a la camara) hasta la que llegan. Era 1800 hasta el 19/10/2026:
# desde 1200 m de altura casi no quedaba anillo y al subir no se veia un arbol.
const ALCANCE := 4000.0
# Pixeles de cada casilla del atlas.
const CASILLA := 128
const COLS := 8
# Celdas por lado de cada bloque (cada instancia del MultiMesh): ver el shader.
const BLOQUE := 4
# A partir de aqui (m), grupos de cuatro arboles en celdas de 12 m: la cuarta
# parte de vertices, que es lo que cuesta. A 800 m un arbol mide ~8 px.
const CORTE_NIVEL := 800.0
# Y a partir de aqui, nivel 3: los mismos grupos en celdas de 24 m, con el
# cartel mas grande (ver ANCHO_N3 en el shader). Otra vez la cuarta parte de
# vertices: el anillo de 2 a 4 km cuesta menos que el de 0,8 a 2.
const CORTE_NIVEL2 := 2000.0
# Lado de la celda de cada nivel, en celdas de CELDA.
const ESCALA_NIVEL := [0, 1, 2, 4]
const N_NODOS := 9
const GRUPOS_POR_TIPO := 3

# Caras del cubo: frente, u, v.
const CARAS := [
	[Vector3(1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, 1)],
	[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
	[Vector3(0, 1, 0), Vector3(0, 0, 1), Vector3(1, 0, 0)],
	[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
	[Vector3(0, 0, -1), Vector3(0, 1, 0), Vector3(1, 0, 0)],
]

# Lo que se copia del material del terreno cada fotograma: la bruma tiene
# que ser la suya, o los arboles lejanos salen como puntos oscuros.
const DEL_TERRENO := ["haze_color", "haze_distance", "haze_distance_high", "haze_ceiling",
	"haze_scale_height", "atmo_color", "sunset_color", "sun_direction",
	"cp_fisico", "cp_rayleigh", "cp_aerosoles", "cp_ozono"]

var listo := false          # atlas hecho y parche recibido
var _horneado := false
var _horneando := false
var _radio := 7000.0
var _delta := 0.0
var _lado := 0              # bloques por lado, como mucho
var _mat: ShaderMaterial
var _nodos: Array[MultiMeshInstance3D] = []
# Dos juegos (parche + mascara) que se alternan: el nuevo se prepara en el
# que no se usa y se cambia entero cuando su mascara ya esta dibujada. Con
# uno solo, durante un fotograma la mascara nueva se leia con el parche viejo.
var _tex_parche: Array = [null, null]
var _vp_mascara: Array[SubViewport] = []
var _mat_mascara: Array[ShaderMaterial] = []
var _pendiente := -1          # juego que se esta dibujando, o -1
var _pendiente_frame := 0
var _pendiente_base: Array = []
var _terreno: ShaderMaterial = null
var _tiene_parche := false
var _fuera_fin := 0.0
var _t_fuera := 0.0
# Fundido entre la mascara vieja y la nueva al cambiar de parche (s desde que
# empezo; < 0: ninguno en curso), y el corte entre niveles, movido sin saltos.
const MEZCLA_MASCARA_S := 0.4
var _t_mezcla := -1.0
var _corte := 0.0
var _corte2 := 0.0
# Lo que el banco quiere saber.
var caras_activas := 0
var bloques_usados := 0
var ms_horneado := 0.0


func configura(radio: float, semilla: float, r_mar: float, escala_bioma: float,
		flora: float, biomas_extra: bool, terreno: ShaderMaterial) -> void:
	_radio = radio
	_terreno = terreno
	# Paso de la reticula en la coordenada de cara: CELDA metros en el centro
	# de la cara (x = 4/pi * angulo).
	_delta = CELDA / (radio * PI * 0.25)
	# La celda mas estrecha mide 0,707 de la del centro (mitad de una arista).
	# Cada nivel llega como mucho hasta un poco mas alla de su corte (el
	# ultimo, hasta el alcance): el lado es el del nivel que mas bloques pida.
	var alcance := Ajustes.f("arboles_lejos", ALCANCE)
	var hasta := [0.0, minf(CORTE_NIVEL * 1.05, alcance), minf(CORTE_NIVEL2 * 1.05, alcance), alcance]
	_lado = 1
	for nivel in range(1, 4):
		var celdas := int(ceil(2.0 * (float(hasta[nivel]) + 30.0) / (CELDA * float(ESCALA_NIVEL[nivel]) * 0.62))) + 2 * BLOQUE
		_lado = maxi(_lado, int(ceil(float(celdas) / float(BLOQUE))))
	_mat = ShaderMaterial.new()
	_mat.shader = SHADER
	_mat.set_shader_parameter("delta", _delta)
	_mat.set_shader_parameter("planet_radius", radio)
	_mat.set_shader_parameter("r_mar", r_mar)
	for k in range(2):
		var mm_mat := ShaderMaterial.new()
		mm_mat.shader = SHADER_MASCARA
		mm_mat.set_shader_parameter("planet_radius", radio)
		mm_mat.set_shader_parameter("terrain_seed", semilla)
		mm_mat.set_shader_parameter("r_mar", r_mar)
		mm_mat.set_shader_parameter("escala_bioma", escala_bioma)
		mm_mat.set_shader_parameter("flora", flora)
		mm_mat.set_shader_parameter("biomas_extra", biomas_extra)
		BX.aplica(mm_mat, semilla)
		_arboles_comarca(mm_mat, semilla)
		var vp := SubViewport.new()
		vp.name = "MascaraBosque%d" % k
		vp.size = Vector2i(MASCARA, MASCARA)
		vp.disable_3d = true
		# El alfa lleva el tamaño de los arboles de comarca: que no se pierda.
		vp.transparent_bg = true
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		var rect := ColorRect.new()
		rect.size = Vector2(MASCARA, MASCARA)
		rect.material = mm_mat
		vp.add_child(rect)
		add_child(vp)
		_vp_mascara.append(vp)
		_mat_mascara.append(mm_mat)
	_mat.set_shader_parameter("fuera_ini", Ajustes.f("arboles_lejos", ALCANCE) * 0.8)
	_mat.set_shader_parameter("fuera_fin", Ajustes.f("arboles_lejos", ALCANCE))
	# Para saber en el log que alcance llego del servidor (Ajustes).
	print("  [ArbolesLejanos] alcance %d m" % int(Ajustes.f("arboles_lejos", ALCANCE)))
	if OS.get_environment("SIN_CUERPO_LEJOS") == "1":
		_mat.set_shader_parameter("cuerpo_lejos", 1.0)
	var dep := OS.get_environment("IMPOSTORES_DEPURA")
	if dep != "":
		_mat.set_shader_parameter("depura", int(dep))

	# Los nodos (N_NODOS), de uno en uno (crea_nodo): cada uno sube su bufer
	# (con 1800 m y dos niveles eran ~3 MB y seis juntos, ~18 ms en un fotograma).


# Los arboles de cada comarca del planeta, para la mascara (arboles_mascara:
# imp_bx...). Copia de PlanetSurface._bx_especie, solo de lo que de lejos es un
# arbol: setas, cactus, piruletas de hongo y arbustos no salen.
const _BX_TIPO := {"esp:fron": 1, "esp:pino": 2, "esp:otono": 3, "acacia": 1, "sauce": 1, "baobab": 1}
# Desplazamientos del ruido de las arboledas (los de _bx_especie).
const _OFF_ARBOLEDA := Vector3(4.0, 8.0, 6.0)


static func _arboles_comarca(mat: ShaderMaterial, semilla: float) -> void:
	var c = BX.config(semilla)
	var e := PackedVector4Array()
	var ruido := PackedVector4Array()
	var off := PackedVector3Array()
	var alt := PackedVector4Array()
	for h in range(6):
		var fila := [Vector4.ZERO, Vector4.ZERO, Vector3.ZERO, Vector4.ZERO]
		if h < c.huecos.size():
			fila = _arboles_de(int(c.huecos[h]))
		e.append(fila[0])
		ruido.append(fila[1])
		off.append(fila[2])
		alt.append(fila[3])
	mat.set_shader_parameter("imp_bx", e)
	mat.set_shader_parameter("imp_bx_ruido", ruido)
	mat.set_shader_parameter("imp_bx_off", off)
	mat.set_shader_parameter("imp_bx_alt", alt)


# [(densidad, arboleda, tamaño, tipo), (escala, desde, hasta, -), desplazamiento, (alt desde, hasta)]
static func _arboles_de(t: int) -> Array:
	var nada := [Vector4.ZERO, Vector4.ZERO, Vector3.ZERO, Vector4.ZERO]
	match t:
		BX.SABANA:
			# Baobabs (14-24 m) en las arboledas y acacias (6-9,5) sueltas.
			return [Vector4(0.02, 0.22, 1.4, 1), Vector4(90.0, 0.56, 0.72, 0), Vector3(2.0, 7.0, 1.0), Vector4.ZERO]
		BX.PANTANO:
			return [Vector4(0.20, 0.0, 1.15, 1), Vector4.ZERO, Vector3.ZERO, Vector4(30.0, 70.0, 0, 0)]
		BX.PRADERA:
			return [Vector4(0.02, 0.40, 1.0, 1), Vector4(70.0, 0.50, 0.70, 0), Vector3(9.0, 3.0, 5.0), Vector4.ZERO]
		BX.SETAS, BX.AURORA:
			return nada
	var dens := 0.0
	var arb := 0.0
	var tipo := 0
	var tam := 1.0
	var peso := -1.0
	for a in BX.def(t).get("arboles", []):
		var tp: int = _BX_TIPO.get(str(a[0]), 0)
		if tp == 0:
			continue
		dens += float(a[1])
		arb += float(a[5])
		# El tipo y el tamaño, los del que mas sale.
		var p := float(a[1]) + float(a[5]) * 0.5
		if p > peso:
			peso = p
			tipo = tp
			tam = (float(a[2]) + float(a[3])) * 0.5 / (12.0 if tp == 2 else 8.25)
	if tipo == 0:
		return nada
	return [Vector4(dens, arb, tam, tipo), Vector4(80.0, 0.52, 0.70, 0), _OFF_ARBOLEDA, Vector4.ZERO]


# Crea el siguiente de los N_NODOS nodos; true cuando ya estan todos. Mientras
# faltan, actualiza() usa los que haya.
func crea_nodo() -> bool:
	if _nodos.size() >= N_NODOS or _mat == null:
		return true
	# Transformadas identidad: MODEL_MATRIX es la del planeta. (Recien
	# creado el bufer viene a cero, y con una matriz nula no se dibuja nada.)
	var buf := _buffer_identidad(_lado * _lado)
	if _malla == null:
		_malla = _malla_bloque()
	var malla := _malla
	for k in [_nodos.size()]:
		# Uno por cara y nivel: cada uno dibuja solo SU rectangulo (visible_instance_count).
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = malla
		mm.instance_count = _lado * _lado
		mm.buffer = buf
		var mi := MultiMeshInstance3D.new()
		mi.name = "ArbolesLejanos%d" % k
		mi.multimesh = mm
		mi.material_override = _mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		# Todo se coloca en el shader: el motor no sabe donde acaba nada.
		mi.custom_aabb = AABB(Vector3.ONE * -_radio * 1.2, Vector3.ONE * _radio * 2.4)
		mi.visible = false
		add_child(mi)
		_nodos.append(mi)
	return _nodos.size() >= N_NODOS


# n transformadas identidad (12 floats cada una), duplicando el bloque con
# append_array: rellenarlo float a float en GDScript eran ~70 ms en el
# fotograma en que se creaban los impostores. Una vez por tamaño y sesion.
static var _identidades: Dictionary = {}
var _malla: ArrayMesh = null


static func _buffer_identidad(n: int) -> PackedFloat32Array:
	if _identidades.has(n):
		return _identidades[n]
	var buf := PackedFloat32Array([1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0])
	while buf.size() < n * 12:
		buf.append_array(buf.slice(0, mini(buf.size(), n * 12 - buf.size())))
	_identidades[n] = buf
	return buf


# 16 carteles de un bloque: x en [-0.5, 0.5], y en [0, 1], z = indice.
static func _malla_bloque() -> ArrayMesh:
	var v := PackedVector3Array()
	var idx := PackedInt32Array()
	for s in range(BLOQUE * BLOQUE):
		var b := v.size()
		v.append(Vector3(-0.5, 0.0, s))
		v.append(Vector3(0.5, 0.0, s))
		v.append(Vector3(-0.5, 1.0, s))
		v.append(Vector3(0.5, 1.0, s))
		idx.append_array([b, b + 2, b + 1, b + 1, b + 2, b + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = v
	arr[Mesh.ARRAY_INDEX] = idx
	var malla := ArrayMesh.new()
	malla.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return malla


# Ciudades y puestos: [direccion, radio en metros].
func set_vedas(lista: Array) -> void:
	if _mat == null:
		return
	var v := PackedVector4Array()
	for e in lista:
		if v.size() >= 24:
			break
		var d: Vector3 = e[0]
		v.append(Vector4(d.x, d.y, d.z, float(e[1])))
	var n := v.size()
	while v.size() < 24:
		v.append(Vector4.ZERO)
	for mm_mat in _mat_mascara:
		mm_mat.set_shader_parameter("vedas", v)
		mm_mat.set_shader_parameter("n_vedas", n)


## La pista de los circuitos de carreras (PlanetSurface.set_corredores): una
## polilinea de direcciones (xyz) con su semiancho (w); w < 0 corta la linea.
func set_corredor(poli: PackedVector4Array) -> void:
	if _mat == null:
		return
	var v := PackedVector4Array(poli)
	var n := mini(v.size(), 160)
	v.resize(160)
	for mm_mat in _mat_mascara:
		mm_mat.set_shader_parameter("corredor", v)
		mm_mat.set_shader_parameter("n_corredor", n)


# especies: [{"malla": ArrayMesh, "tipo": "pino"|"fron"|"otono"}]. Asincrono.
#
# El atlas lleva una casilla por especie y, detras, GRUPOS_POR_TIPO grupos de
# cuatro arboles por tipo para el nivel lejano (ver `nivel` en el shader).
func hornea(especies: Array) -> void:
	if _horneado or _horneando or especies.is_empty() or _mat == null:
		return
	_horneando = true
	var t0 := Time.get_ticks_usec()
	var n := mini(especies.size(), 40 - 3 * GRUPOS_POR_TIPO)
	# Casilla: [lado, [[malla, posicion, escala], ...]]. Unidades: la altura
	# de un arbol (las mallas miden 1 de alto, con el pie en el origen).
	var casillas: Array = []
	# Array y no PackedInt32Array: sacado del diccionario, un Packed* es una
	# COPIA y el append no llegaba (todas las listas salian vacias).
	var listas := {"pino": [], "fron": [], "otono": []}
	var anchos := PackedFloat32Array()
	for i in range(n):
		var malla: ArrayMesh = especies[i]["malla"]
		var caja := malla.get_aabb()
		# La casilla abarca el arbol entero: alto y ancho, con margen.
		var ancho := maxf(maxf(absf(caja.position.x), absf(caja.end.x)) * 2.0,
			maxf(absf(caja.position.z), absf(caja.end.z)) * 2.0)
		anchos.append(ancho)
		casillas.append([maxf(caja.end.y, ancho) * 1.04, [[malla, Vector3.ZERO, 1.0]]])
		var tipo: String = especies[i]["tipo"]
		if listas.has(tipo) and (listas[tipo] as Array).size() < 16:
			(listas[tipo] as Array).append(i)
	# Grupos: cuatro arboles de su tipo en fila, con algo de desorden. Siempre
	# los mismos (semilla fija): solo es una foto.
	var grupos := {"pino": [], "fron": [], "otono": []}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for tipo in ["pino", "fron", "otono"]:
		var l: Array = listas[tipo]
		if l.is_empty():
			continue
		for g in range(GRUPOS_POR_TIPO):
			var arboles: Array = []
			var extremo := 0.0
			for a in range(4):
				var e: int = l[rng.randi() % l.size()]
				var esc := rng.randf_range(0.8, 1.1)
				var x := (float(a) - 1.5) * 0.52 + rng.randf_range(-0.08, 0.08)
				arboles.append([especies[e]["malla"], Vector3(x, 0.0, rng.randf_range(-0.4, 0.4)), esc])
				extremo = maxf(extremo, absf(x) + anchos[e] * esc * 0.5)
			(grupos[tipo] as Array).append(casillas.size())
			casillas.append([maxf(extremo * 2.0, 1.1) * 1.04, arboles])

	var total := casillas.size()
	var filas := int(ceil(float(total) / float(COLS)))
	var lados := PackedFloat32Array()
	lados.resize(40)
	for i in range(total):
		lados[i] = casillas[i][0]
	var imagenes := []
	for pase in ["color", "normal"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(COLS * CASILLA, filas * CASILLA)
		vp.transparent_bg = true
		# Sin escalado 3D (16/10/2026): con FSR de serie (project.godot) el fondo
		# salia OPACO y los arboles lejanos se veian como recuadros.
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
		vp.scaling_3d_scale = 1.0
		vp.msaa_3d = Viewport.MSAA_DISABLED
		vp.screen_space_aa = Viewport.SCREEN_SPACE_AA_DISABLED
		vp.own_world_3d = true
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		var env := Environment.new()
		env.background_mode = Environment.BG_CLEAR_COLOR
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		var cam := Camera3D.new()
		cam.projection = Camera3D.PROJECTION_ORTHOGONAL
		cam.keep_aspect = Camera3D.KEEP_HEIGHT
		cam.size = float(filas)
		cam.near = 0.1
		cam.far = 40.0
		cam.environment = env
		cam.position = Vector3(COLS * 0.5, filas * 0.5, 20.0)
		vp.add_child(cam)
		var mat := ShaderMaterial.new()
		mat.shader = _shader_horneado(pase == "normal")
		# Arboles estilizados: las copas son tarjetas con mascara de hojas.
		if especies[0].has("hojas"):
			mat.set_shader_parameter("usa_hojas", true)
			mat.set_shader_parameter("hojas", especies[0]["hojas"])
		for i in range(total):
			var lado: float = casillas[i][0]
			var pie := Vector3(float(i % COLS) + 0.5, float(filas - 1 - i / COLS), 0.0)
			for arb in casillas[i][1]:
				var mi := MeshInstance3D.new()
				mi.mesh = arb[0]
				mi.material_override = mat
				mi.scale = Vector3.ONE * float(arb[2]) / lado
				mi.position = pie + (arb[1] as Vector3) / lado
				vp.add_child(mi)
		add_child(vp)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		var img: Image = vp.get_texture().get_image() if is_inside_tree() else null
		vp.queue_free()
		if img == null or img.is_empty():
			_horneando = false
			return
		# Convertir, arreglar bordes y mipmaps en un hilo: en el principal eran
		# ~50 ms por pasada (dos fotogramas largos al acercarse a un planeta).
		var tarea := WorkerThreadPool.add_task(_procesa_atlas.bind(img), false, "Atlas de impostores")
		while not WorkerThreadPool.is_task_completed(tarea):
			await get_tree().process_frame
		WorkerThreadPool.wait_for_task_completion(tarea)
		if not is_inside_tree():
			_horneando = false
			return
		imagenes.append(img)

	_mat.set_shader_parameter("atlas_color", ImageTexture.create_from_image(imagenes[0]))
	_mat.set_shader_parameter("atlas_normal", ImageTexture.create_from_image(imagenes[1]))
	_mat.set_shader_parameter("atlas_cols", COLS)
	_mat.set_shader_parameter("atlas_rows", filas)
	_mat.set_shader_parameter("esp_lado", lados)
	for tipo in listas:
		var l := PackedInt32Array(listas[tipo])
		_mat.set_shader_parameter("n_" + tipo, l.size())
		while l.size() < 16:
			l.append(0)
		_mat.set_shader_parameter("esp_" + tipo, l)
		var lg := PackedInt32Array(grupos[tipo])
		_mat.set_shader_parameter("n_grupo_" + tipo, lg.size())
		while lg.size() < 8:
			lg.append(0)
		_mat.set_shader_parameter("grupo_" + tipo, lg)
	atlas_color = imagenes[0]
	_horneado = true
	_horneando = false
	ms_horneado = float(Time.get_ticks_usec() - t0) / 1000.0
	listo = _horneado and _tiene_parche


static func _procesa_atlas(img: Image) -> void:
	img.convert(Image.FORMAT_RGBA8)
	# Sin esto las mipmaps mezclan el color con el negro transparente de
	# alrededor y de lejos los arboles salen con borde oscuro.
	img.fix_alpha_edges()
	img.generate_mipmaps()


# Para el banco: el atlas tal cual salio del horneado.
var atlas_color: Image = null


# El SubViewport escribe en sRGB: se le da el color pasado a lineal para que
# lo guardado sea exactamente el color de vertice (y la normal codificada).
static func _shader_horneado(normal: bool) -> Shader:
	var s := Shader.new()
	var salida := "normalize(NORMAL) * 0.5 + 0.5" if normal else "clamp(COLOR.rgb, 0.0, 1.0)"
	s.code = "shader_type spatial;\nrender_mode unshaded, cull_disabled;\n" \
		+ "vec3 lineal(vec3 c) { return mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c)); }\n" \
		+ "uniform bool usa_hojas = false;\nuniform sampler2D hojas : hint_default_white;\n" \
		+ "void fragment() {\n" \
		+ "if (usa_hojas && UV.x >= 0.0) { if (texture(hojas, UV).r < 0.5) { discard; }" \
		+ " if (!FRONT_FACING) { NORMAL = -NORMAL; } }\n" \
		+ "ALBEDO = lineal(" + salida + "); }\n"
	return s


# La malla del parche recien puesta (ver PlanetSurface._recoger_construccion):
# img es RGBAF con la normal en rgb y el radio en a.
func set_parche(img: Image, c: Vector3, t: Vector3, b: Vector3, half_angle: float,
		step: float, res: int, malla_k: float = 0.0) -> void:
	if _mat == null or img == null:
		return
	# El juego que NO esta en uso es el de la mascara vieja: si se estaba
	# fundiendo con ella, se acaba ya, antes de dibujar encima.
	if _t_mezcla >= 0.0:
		_t_mezcla = -1.0
		_mat.set_shader_parameter("mezcla_mascara", 1.0)
	# El juego que NO esta en uso (si habia uno a medio dibujar, se pisa).
	var k := 0
	if _tiene_parche and _mat.get_shader_parameter("parche") == _tex_parche[0]:
		k = 1
	var tex: ImageTexture = _tex_parche[k]
	if tex != null and tex.get_size() == Vector2(img.get_size()):
		tex.update(img)
	else:
		tex = ImageTexture.create_from_image(img)
		_tex_parche[k] = tex
	var mm_mat := _mat_mascara[k]
	mm_mat.set_shader_parameter("parche", tex)
	mm_mat.set_shader_parameter("parche_res", res)
	mm_mat.set_shader_parameter("parche_c", c)
	mm_mat.set_shader_parameter("parche_t", t)
	mm_mat.set_shader_parameter("parche_b", b)
	mm_mat.set_shader_parameter("parche_half", half_angle)
	mm_mat.set_shader_parameter("parche_step", step)
	# Rejilla densa en el centro (PlanetSurface.PARCHE_K): fija por planeta, vale para
	# la mascara nueva y la vieja.
	mm_mat.set_shader_parameter("parche_k", malla_k)
	_mat.set_shader_parameter("parche_k", malla_k)
	if _terreno:
		var sol = _terreno.get_shader_parameter("sun_direction")
		if sol != null:
			mm_mat.set_shader_parameter("sun_direction", sol)
	_vp_mascara[k].render_target_update_mode = SubViewport.UPDATE_ONCE
	_pendiente = k
	_pendiente_frame = Engine.get_frames_drawn()
	_pendiente_base = [c, t, b, half_angle, step, res]


# Pasa al juego recien dibujado (ver set_parche).
func _cambia_juego() -> void:
	if _pendiente < 0 or Engine.get_frames_drawn() < _pendiente_frame + 2:
		return
	var k := _pendiente
	_pendiente = -1
	if _tiene_parche:
		# La que estaba en uso pasa a ser la vieja, con su base, y se funde.
		_mat.set_shader_parameter("mascara_vieja", _mat.get_shader_parameter("mascara"))
		_mat.set_shader_parameter("vieja_c", _mat.get_shader_parameter("parche_c"))
		_mat.set_shader_parameter("vieja_t", _mat.get_shader_parameter("parche_t"))
		_mat.set_shader_parameter("vieja_b", _mat.get_shader_parameter("parche_b"))
		_mat.set_shader_parameter("vieja_half", _mat.get_shader_parameter("parche_half"))
		_mat.set_shader_parameter("vieja_step", _mat.get_shader_parameter("parche_step"))
		_mat.set_shader_parameter("mezcla_mascara", 0.0)
		_t_mezcla = 0.0
	_mat.set_shader_parameter("parche", _tex_parche[k])
	_mat.set_shader_parameter("mascara", _vp_mascara[k].get_texture())
	_mat.set_shader_parameter("parche_c", _pendiente_base[0])
	_mat.set_shader_parameter("parche_t", _pendiente_base[1])
	_mat.set_shader_parameter("parche_b", _pendiente_base[2])
	_mat.set_shader_parameter("parche_half", _pendiente_base[3])
	_mat.set_shader_parameter("parche_step", _pendiente_base[4])
	_mat.set_shader_parameter("parche_res", _pendiente_base[5])
	_tiene_parche = true
	listo = _horneado and _tiene_parche


# Factor de densidad de los arboles (el mismo que la siembra cercana:
# PlanetSurface.DENSIDAD_ARBOL), para que cerca y lejos sean los mismos.
func set_densidad(d: float) -> void:
	if _mat:
		_mat.set_shader_parameter("densidad_arboles", d)


func apaga() -> void:
	for mi in _nodos:
		mi.visible = false
	caras_activas = 0


# cam: camara en coordenadas del planeta. dentro_*: el tramo en que se van
# los arboles de verdad (0 si no hay). alcance_parche: hasta donde llega la
# malla del parche desde la camara. terreno: el material del terreno.
func actualiza(cam: Vector3, dentro_ini: float, dentro_fin: float, alcance_parche: float,
		terreno: ShaderMaterial, altura: float = 0.0, dentro_mezcla: float = 1.0) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var dt := clampf(t - _t_fuera, 0.0, 0.2)
	_t_fuera = t
	if _t_mezcla >= 0.0:
		_t_mezcla += dt
		var mz := clampf(_t_mezcla / MEZCLA_MASCARA_S, 0.0, 1.0)
		_mat.set_shader_parameter("mezcla_mascara", mz)
		if mz >= 1.0:
			_t_mezcla = -1.0
	_cambia_juego()
	if not listo or cam.length() < 1.0:
		apaga()
		return
	_mat.set_shader_parameter("cam_local", cam)
	_mat.set_shader_parameter("dentro_ini", dentro_ini)
	_mat.set_shader_parameter("dentro_fin", dentro_fin)
	_mat.set_shader_parameter("dentro_mezcla", dentro_mezcla)
	# El borde del anillo, sin saltos: el alcance del parche cambia de golpe
	# cada vez que se rehace.
	var objetivo := clampf(alcance_parche, 0.0, Ajustes.f("arboles_lejos", ALCANCE))
	_fuera_fin = objetivo if _fuera_fin <= 0.0 or objetivo < _fuera_fin \
		else move_toward(_fuera_fin, objetivo, 600.0 * dt)
	_mat.set_shader_parameter("fuera_fin", _fuera_fin)
	_mat.set_shader_parameter("fuera_ini", _fuera_fin * 0.8)
	if terreno:
		for p in DEL_TERRENO:
			var v = terreno.get_shader_parameter(p)
			if v != null:
				_mat.set_shader_parameter(p, v)

	# Caras del cubo que toca el anillo: la de la camara y, cerca de una
	# arista o de un vertice, sus vecinas. Cada una, solo con el rectangulo de
	# celdas que cae dentro del anillo y dentro de la cara.
	var dir := cam.normalized()
	# Relevo entre niveles: sin el segundo, el primero llega al borde; el
	# corte se MUEVE hacia CORTE_NIVEL o hacia el borde en vez de saltar (de
	# golpe, la franja 640-840 m pasaba de arboles sueltos a grupos).
	var corte_obj := CORTE_NIVEL if _fuera_fin > CORTE_NIVEL * 1.05 else _fuera_fin
	_corte = corte_obj if _corte <= 0.0 else move_toward(_corte, corte_obj, 150.0 * dt)
	var corte := _corte if _corte < _fuera_fin * 0.97 else 0.0
	_mat.set_shader_parameter("corte_nivel", corte)
	# Lo mismo entre el 2 y el 3 (algo mas deprisa que crece el borde, para
	# que no se quede atras mientras el anillo se abre).
	var corte2_obj := CORTE_NIVEL2 if _fuera_fin > CORTE_NIVEL2 * 1.05 else _fuera_fin
	_corte2 = corte2_obj if _corte2 <= 0.0 else move_toward(_corte2, corte2_obj, 250.0 * dt)
	var corte2 := _corte2 if corte > 0.0 and _corte2 < _fuera_fin * 0.97 else 0.0
	_mat.set_shader_parameter("corte_nivel2", corte2)
	var k := 0
	bloques_usados = 0
	# Altura sobre lo mas alto que pueda haber cerca (lomas de hasta ~150 m):
	# de ahi sale el radio horizontal de cada anillo.
	var alt2 := maxf(altura - 150.0, 0.0)
	alt2 *= alt2
	var niveles := [1]
	if corte > 0.0:
		niveles = [1, 2, 3] if corte2 > 0.0 else [1, 2]
	for nivel in niveles:
		var escala := float(ESCALA_NIVEL[nivel])
		var d_n: float = _delta * escala
		var lim_lo := int(floor(-1.0 / d_n))
		var lim_hi := int(floor(1.0 / d_n))
		# Hasta donde llega cada nivel (el ultimo, hasta el borde) y el hueco
		# que le deja al anterior.
		var hasta: float = _fuera_fin
		if nivel == 1 and corte > 0.0:
			hasta = corte
		elif nivel == 2 and corte2 > 0.0:
			hasta = corte2
		var radio_h := sqrt(maxf(hasta * hasta - alt2, 0.0))
		if radio_h <= 0.0:
			continue
		var radio_h_in := 0.0
		if nivel == 2:
			radio_h_in = sqrt(maxf(corte * corte * 0.64 - alt2, 0.0))
		elif nivel == 3:
			radio_h_in = sqrt(maxf(corte2 * corte2 * 0.64 - alt2, 0.0))
		for f in range(6):
			var cara: Array = CARAS[f]
			var df: float = dir.dot(cara[0])
			if df < 0.2 or k >= _nodos.size():
				continue
			var x: float = atan(dir.dot(cara[1]) / df) / (PI * 0.25)
			var y: float = atan(dir.dot(cara[2]) / df) / (PI * 0.25)
			var cx := int(floor(x / d_n))
			var cy := int(floor(y / d_n))
			var paso := _paso_celda(f, dir) * escala
			var nc := int(ceil((radio_h + 30.0) / paso))
			var x0 := maxi(cx - nc, lim_lo)
			var x1 := mini(cx + nc, lim_hi)
			var y0 := maxi(cy - nc, lim_lo)
			var y1 := mini(cy + nc, lim_hi)
			if x0 > x1 or y0 > y1:
				continue
			var bx := mini(int(ceil(float(x1 - x0 + 1) / float(BLOQUE))), _lado)
			var by := mini(int(ceil(float(y1 - y0 + 1) / float(BLOQUE))), _lado)
			var mi := _nodos[k]
			mi.set_instance_shader_parameter("cara_f", cara[0])
			mi.set_instance_shader_parameter("cara_u", cara[1])
			mi.set_instance_shader_parameter("cara_v", cara[2])
			mi.set_instance_shader_parameter("cara_id", f)
			mi.set_instance_shader_parameter("nivel", nivel)
			mi.set_instance_shader_parameter("celda_cam", Vector2i(cx, cy))
			mi.set_instance_shader_parameter("celda0", Vector2i(x0, y0))
			mi.set_instance_shader_parameter("ancho_bloques", bx)
			mi.set_instance_shader_parameter("paso_min", paso)
			mi.set_instance_shader_parameter("radio_h", radio_h)
			mi.set_instance_shader_parameter("radio_h_in", radio_h_in)
			mi.multimesh.visible_instance_count = bx * by
			mi.visible = true
			bloques_usados += bx * by
			k += 1
	caras_activas = k
	for j in range(k, _nodos.size()):
		_nodos[j].visible = false


# Lo que mide una celda (m) en la cara f alrededor de dir, en su direccion
# mas corta (la celda se estrecha hacia las aristas hasta 0,707).
func _paso_celda(f: int, dir: Vector3) -> float:
	var cara: Array = CARAS[f]
	var df: float = maxf(dir.dot(cara[0]), 0.05)
	var x: float = clampf(atan(dir.dot(cara[1]) / df) / (PI * 0.25), -1.0, 1.0)
	var y: float = clampf(atan(dir.dot(cara[2]) / df) / (PI * 0.25), -1.0, 1.0)
	var p0 := _dir_cara(cara, x, y)
	var px := _dir_cara(cara, x + _delta, y)
	var py := _dir_cara(cara, x, y + _delta)
	# Margen: a lo ancho del anillo (1,8 km) el paso cambia hasta un 10 %.
	return minf(p0.distance_to(px), p0.distance_to(py)) * _radio * 0.85


static func _dir_cara(cara: Array, x: float, y: float) -> Vector3:
	return ((cara[0] as Vector3) + (cara[1] as Vector3) * tan(x * PI * 0.25)
		+ (cara[2] as Vector3) * tan(y * PI * 0.25)).normalized()
