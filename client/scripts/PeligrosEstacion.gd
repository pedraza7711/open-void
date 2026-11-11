extends Node3D

# ============================================================
#  PELIGROS DE UNA ESTACION ABANDONADA: lo que se ve y se oye
#
#  Los coloca el servidor en el plano (desc.peligros, ver
#  server/estaciones.js) y los simula el (server/estacion_peligros.js):
#  cuando chasquea un arco, que mina pita, adonde mira cada torreta. Aqui
#  solo se dibuja lo que llega en s_estacion_estado.peligros y en
#  s_estacion_peligro (una mina que revienta, una torreta rota).
#
#  Cada peligro cuelga de la celda donde esta (EstacionAbandonada.nodo_celda):
#  se oculta con ella cuando queda lejos del piloto.
# ============================================================

# Las capas de EstacionAbandonada (no se precarga: ella precarga este).
const CAPA_VISUAL := 1 << 19
const CAPA_BLANCO := 64
# Los sonidos sintetizados de ArmaMano; cargado al usarlo y no precargado,
# que ArmaMano usa NetworkManager y este script se compila antes que el.
const RUTA_ARMA := "res://scripts/ArmaMano.gd"

var estacion: Node3D = null
var _p: Dictionary = {}          # id -> {tipo, nodo, dato, ...}
var _t := 0.0
var _arcos_activos := {}
var _minas_armadas := {}


func monta(p_estacion: Node3D, lista: Array, fuera: Array) -> void:
	estacion = p_estacion
	name = "Peligros"
	for h in lista:
		var id := str(h.get("id", ""))
		if fuera.has(id):
			continue
		var celda: Node3D = estacion.nodo_celda(int(h.get("celda", 0)))
		if celda == null:
			continue
		var raiz := Node3D.new()
		raiz.name = "Peligro_" + id
		celda.add_child(raiz)
		# Coordenadas de la estacion -> de su celda.
		raiz.position = Vector3(float(h.get("px", 0.0)), 0.0, float(h.get("pz", 0.0))) - celda.position
		var d := {"tipo": str(h.get("tipo", "")), "nodo": raiz, "dato": h}
		match d["tipo"]:
			"arco": _monta_arco(d)
			"radiacion": _monta_radiacion(d)
			"vacio": _monta_vacio(d)
			"torreta": _monta_torreta(d)
			"mina": _monta_mina(d)
		_p[id] = d


func cuantos() -> int:
	return _p.size()


func de_tipo(tipo: String) -> Array:
	var out: Array = []
	for id in _p:
		if _p[id]["tipo"] == tipo:
			out.append(id)
	return out


func nodo_de(id: String) -> Node3D:
	return _p[id]["nodo"] if _p.has(id) else null


# ------------------------------------------------------------
#  Materiales y piezas
# ------------------------------------------------------------

static func _brilla(col: Color, energia: float, alfa: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(col.r, col.g, col.b, alfa)
	m.emission_enabled = true
	m.emission = col
	m.emission_energy_multiplier = energia
	if alfa < 1.0:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


static func _mate(col: Color, metal: float = 0.6) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.metallic = metal
	m.roughness = 0.55
	return m


func _malla(padre: Node3D, malla: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = malla
	mi.material_override = mat
	mi.position = pos
	mi.layers = CAPA_VISUAL
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# Piezas pequeñas y brillantes: sin sombra aunque la estacion las encienda.
	mi.set_meta("sin_sombra", true)
	padre.add_child(mi)
	return mi


func _luz(padre: Node3D, col: Color, energia: float, rango: float, pos: Vector3) -> OmniLight3D:
	var l := OmniLight3D.new()
	l.light_color = col
	l.light_energy = energia
	l.omni_range = rango
	l.shadow_enabled = false
	l.layers = CAPA_VISUAL
	l.light_cull_mask = CAPA_VISUAL
	l.position = pos
	padre.add_child(l)
	return l


func _cartel(padre: Node3D, texto: String, col: Color, pos: Vector3, tam: int = 44) -> Label3D:
	var c := Label3D.new()
	c.text = texto
	c.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	c.font_size = tam
	c.pixel_size = 0.004
	c.outline_size = 8
	c.modulate = col
	c.position = pos
	c.layers = CAPA_VISUAL
	padre.add_child(c)
	return c


func _voz(padre: Node3D, id: String, volumen: float = 0.0) -> AudioStreamPlayer3D:
	var v := AudioStreamPlayer3D.new()
	v.stream = load(RUTA_ARMA).sonido(id)
	v.unit_size = 4.0
	v.volume_db = volumen
	padre.add_child(v)
	return v


# Un cuerpo para que los disparos del piloto se paren en el (el servidor
# decide si dio; esto es para que el rayo que se ve acabe donde debe). En
# CAPA_BLANCO: el piloto no choca con el, solo los rayos.
func _blanco(padre: Node3D, tam: Vector3, pos: Vector3) -> StaticBody3D:
	var b := StaticBody3D.new()
	b.collision_layer = CAPA_BLANCO
	b.collision_mask = 0
	var col := CollisionShape3D.new()
	var f := BoxShape3D.new()
	f.size = tam
	col.shape = f
	col.position = pos
	b.add_child(col)
	padre.add_child(b)
	return b


# ------------------------------------------------------------
#  Arco electrico: dos barras en las paredes del pasillo y un rayo
#  quebrado entre ellas cuando chasquea.
# ------------------------------------------------------------

func _monta_arco(d: Dictionary) -> void:
	var raiz: Node3D = d["nodo"]
	# eje 0: de pared a pared a lo largo de X.
	if int(d["dato"].get("eje", 0)) == 1:
		raiz.rotation.y = PI / 2.0
	var barra := BoxMesh.new()
	barra.size = Vector3(0.12, 2.6, 0.22)
	var metal := _mate(Color(0.25, 0.26, 0.3))
	var bobina := _brilla(Color(0.4, 0.7, 1.0), 2.0)
	for lado in [-1.0, 1.0]:
		_malla(raiz, barra, metal, Vector3(1.52 * lado, 1.4, 0.0))
		for k in 4:
			var anillo := TorusMesh.new()
			anillo.inner_radius = 0.06
			anillo.outer_radius = 0.11
			var a := _malla(raiz, anillo, bobina, Vector3(1.44 * lado, 0.55 + k * 0.6, 0.0))
			a.rotation.z = PI / 2.0
	# Una franja amarilla en el suelo: aqui no se para uno.
	var franja := BoxMesh.new()
	franja.size = Vector3(3.1, 0.01, 1.3)
	var mf := _mate(Color(0.55, 0.45, 0.05), 0.1)
	_malla(raiz, franja, mf, Vector3(0.0, 0.01, 0.0))
	var rayos := MeshInstance3D.new()
	rayos.mesh = ImmediateMesh.new()
	rayos.material_override = _brilla(Color(0.55, 0.8, 1.0), 9.0)
	rayos.layers = CAPA_VISUAL
	rayos.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raiz.add_child(rayos)
	d["rayos"] = rayos
	d["luz"] = _luz(raiz, Color(0.5, 0.75, 1.0), 0.0, 6.0, Vector3(0.0, 1.4, 0.0))
	d["voz"] = _voz(raiz, "arco", 2.0)
	d["hasta"] = 0.0


func _dibuja_arco(d: Dictionary, activo: bool) -> void:
	var im: ImmediateMesh = d["rayos"].mesh
	im.clear_surfaces()
	if not activo:
		d["luz"].light_energy = 0.0
		return
	# Tres descargas quebradas, distintas en cada fotograma.
	im.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var y0 := 0.6 + k * 0.6 + randf_range(-0.15, 0.15)
		var antes := Vector3(-1.44, y0, 0.0)
		var tramos := 9
		for i in range(1, tramos + 1):
			var f := float(i) / tramos
			var p := Vector3(lerpf(-1.44, 1.44, f), y0 + randf_range(-0.28, 0.28), randf_range(-0.12, 0.12))
			if i == tramos:
				p = Vector3(1.44, y0, 0.0)
			_tramo(im, antes, p, 0.035)
			antes = p
	im.surface_end()
	d["luz"].light_energy = randf_range(0.8, 2.0)


# Un segmento como dos cintas cruzadas: se ve de cualquier lado.
func _tramo(im: ImmediateMesh, a: Vector3, b: Vector3, g: float) -> void:
	for ej in [Vector3(0, g, 0), Vector3(0, 0, g)]:
		im.surface_add_vertex(a - ej)
		im.surface_add_vertex(b - ej)
		im.surface_add_vertex(b + ej)
		im.surface_add_vertex(a - ej)
		im.surface_add_vertex(b + ej)
		im.surface_add_vertex(a + ej)


# ------------------------------------------------------------
#  Radiacion: un nucleo que brilla verde, polvo que flota y el simbolo.
# ------------------------------------------------------------

func _monta_radiacion(d: Dictionary) -> void:
	var raiz: Node3D = d["nodo"]
	var burbuja := SphereMesh.new()
	burbuja.radius = 2.8
	burbuja.height = 3.2
	burbuja.radial_segments = 24
	burbuja.rings = 10
	d["burbuja"] = _malla(raiz, burbuja, _brilla(Color(0.35, 1.0, 0.25), 0.6, 0.05), Vector3(0.0, 0.2, 0.0))
	d["luz"] = _luz(raiz, Color(0.45, 1.0, 0.3), 1.6, 5.5, Vector3(0.0, 1.2, 0.0))
	var polvo := CPUParticles3D.new()
	polvo.amount = 70
	polvo.lifetime = 4.0
	polvo.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	polvo.emission_sphere_radius = 2.5
	polvo.direction = Vector3.UP
	polvo.spread = 180.0
	polvo.gravity = Vector3(0.0, 0.05, 0.0)
	polvo.initial_velocity_min = 0.02
	polvo.initial_velocity_max = 0.15
	var mota := SphereMesh.new()
	mota.radius = 0.02
	mota.height = 0.04
	mota.radial_segments = 4
	mota.rings = 2
	mota.material = _brilla(Color(0.5, 1.0, 0.35), 5.0)
	polvo.mesh = mota
	polvo.position.y = 1.2
	polvo.layers = CAPA_VISUAL
	raiz.add_child(polvo)
	# El trebol en el suelo y en el aire, para leerlo de lejos.
	var suelo := CylinderMesh.new()
	suelo.top_radius = 0.9
	suelo.bottom_radius = 0.9
	suelo.height = 0.01
	_malla(raiz, suelo, _brilla(Color(0.8, 0.75, 0.1), 1.2), Vector3(0.0, 0.015, 0.0))
	_cartel(raiz, "☢", Color(0.95, 0.9, 0.2), Vector3(0.0, 2.9, 0.0), 120)


# ------------------------------------------------------------
#  Sin presion: una luz roja de aviso que gira, escarcha en el aire y el
#  cartel. La luz de la sala se queda a medias.
# ------------------------------------------------------------

func _monta_vacio(d: Dictionary) -> void:
	var raiz: Node3D = d["nodo"]
	var baliza := CylinderMesh.new()
	baliza.top_radius = 0.14
	baliza.bottom_radius = 0.18
	baliza.height = 0.22
	_malla(raiz, baliza, _brilla(Color(1.0, 0.15, 0.1), 3.0), Vector3(0.0, 3.2, 0.0))
	var giro := Node3D.new()
	giro.position = Vector3(0.0, 3.1, 0.0)
	raiz.add_child(giro)
	var sp := SpotLight3D.new()
	sp.light_color = Color(1.0, 0.15, 0.1)
	sp.light_energy = 6.0
	sp.spot_range = 7.0
	sp.spot_angle = 30.0
	sp.shadow_enabled = false
	sp.layers = CAPA_VISUAL
	sp.light_cull_mask = CAPA_VISUAL
	sp.rotation = Vector3(-0.5, 0.0, 0.0)
	giro.add_child(sp)
	d["giro"] = giro
	var escarcha := CPUParticles3D.new()
	escarcha.amount = 90
	escarcha.lifetime = 5.0
	escarcha.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	escarcha.emission_box_extents = Vector3(3.6, 1.5, 3.6)
	escarcha.direction = Vector3(1.0, 0.2, 0.0)
	escarcha.spread = 60.0
	escarcha.gravity = Vector3.ZERO
	escarcha.initial_velocity_min = 0.1
	escarcha.initial_velocity_max = 0.4
	var cristal := QuadMesh.new()
	cristal.size = Vector2(0.03, 0.03)
	cristal.material = _brilla(Color(0.75, 0.9, 1.0), 1.5, 0.7)
	escarcha.mesh = cristal
	escarcha.position.y = 1.6
	escarcha.layers = CAPA_VISUAL
	raiz.add_child(escarcha)
	# Bajo el techo: a media altura lo tapa el mueble del centro de la sala.
	_cartel(raiz, "⚠ SIN PRESIÓN", Color(1.0, 0.35, 0.25), Vector3(0.0, 3.3, 0.0), 40)
	estacion.atenua_luz(int(d["dato"].get("celda", 0)), 0.35, Color(0.6, 0.75, 1.0))


# ------------------------------------------------------------
#  Torreta: cuelga del techo en una esquina y gira hacia quien ve.
# ------------------------------------------------------------

func _monta_torreta(d: Dictionary) -> void:
	var raiz: Node3D = d["nodo"]
	var alto := float(d["dato"].get("py", 3.3))
	var soporte := CylinderMesh.new()
	soporte.top_radius = 0.07
	soporte.bottom_radius = 0.07
	soporte.height = 0.5
	var metal := _mate(Color(0.3, 0.32, 0.35), 0.8)
	_malla(raiz, soporte, metal, Vector3(0.0, alto + 0.45, 0.0))
	var cabeza := Node3D.new()
	cabeza.position = Vector3(0.0, alto, 0.0)
	# Un poco mas grande que su caja de disparo: desde el suelo se lee mejor.
	cabeza.scale = Vector3.ONE * 1.3
	raiz.add_child(cabeza)
	var cuerpo := SphereMesh.new()
	cuerpo.radius = 0.3
	cuerpo.height = 0.5
	_malla(cabeza, cuerpo, metal, Vector3.ZERO)
	var canon := BoxMesh.new()
	canon.size = Vector3(0.08, 0.08, 0.55)
	# Mira hacia +Z de la cabeza, un poco hacia abajo.
	var c1 := _malla(cabeza, canon, _mate(Color(0.12, 0.12, 0.14), 0.9), Vector3(0.09, -0.05, 0.35))
	var c2 := _malla(cabeza, canon, _mate(Color(0.12, 0.12, 0.14), 0.9), Vector3(-0.09, -0.05, 0.35))
	c1.rotation.x = 0.35
	c2.rotation.x = 0.35
	var ojo_m := SphereMesh.new()
	ojo_m.radius = 0.07
	ojo_m.height = 0.14
	var ojo_mat := _brilla(Color(1.0, 0.1, 0.05), 2.0)
	_malla(cabeza, ojo_m, ojo_mat, Vector3(0.0, 0.08, 0.26))
	d["cabeza"] = cabeza
	d["ojo"] = ojo_mat
	d["luz"] = _luz(cabeza, Color(1.0, 0.15, 0.05), 0.4, 2.5, Vector3(0.0, 0.0, 0.4))
	d["rumbo"] = Vector3(0.0, 0.0, 1.0)
	d["ve"] = false
	d["blanco"] = _blanco(raiz, Vector3(0.8, 0.8, 0.8), Vector3(0.0, alto, 0.0))


# ------------------------------------------------------------
#  Mina: un disco en el suelo con una luz roja que parpadea; deprisa y
#  pitando cuando alguien la pisa.
# ------------------------------------------------------------

func _monta_mina(d: Dictionary) -> void:
	var raiz: Node3D = d["nodo"]
	var disco := CylinderMesh.new()
	disco.top_radius = 0.2
	disco.bottom_radius = 0.26
	disco.height = 0.08
	_malla(raiz, disco, _mate(Color(0.2, 0.21, 0.19), 0.7), Vector3(0.0, 0.04, 0.0))
	var piloto := SphereMesh.new()
	piloto.radius = 0.035
	piloto.height = 0.05
	var mat := _brilla(Color(1.0, 0.1, 0.05), 4.0)
	_malla(raiz, piloto, mat, Vector3(0.0, 0.09, 0.0))
	d["piloto"] = mat
	d["luz"] = _luz(raiz, Color(1.0, 0.1, 0.05), 0.0, 1.5, Vector3(0.0, 0.2, 0.0))
	d["voz"] = _voz(raiz, "mina_pita", -4.0)
	d["pitido"] = 0.0
	d["blanco"] = _blanco(raiz, Vector3(0.6, 0.3, 0.6), Vector3(0.0, 0.15, 0.0))


# ------------------------------------------------------------
#  Lo que manda el servidor
# ------------------------------------------------------------

func pon_estado(e: Dictionary) -> void:
	_arcos_activos = {}
	for id in e.get("arcos", []):
		_arcos_activos[str(id)] = true
	_minas_armadas = {}
	for id in e.get("minas", []):
		_minas_armadas[str(id)] = true
	for t in e.get("torretas", []):
		var d = _p.get(str(t.get("id", "")))
		if d == null:
			continue
		var r := Vector3(float(t.get("hx", 0.0)), 0.0, float(t.get("hz", 1.0)))
		if r.length_squared() > 0.01:
			d["rumbo"] = r.normalized()
		d["ve"] = bool(t.get("ve", false))


# Una mina que revienta: fogonazo, onda y estruendo. Devuelve donde (global)
# para que la sesion sacuda la camara si pilla cerca.
func revienta(id: String) -> Vector3:
	var d = _p.get(id)
	if d == null:
		return Vector3.INF
	var raiz: Node3D = d["nodo"]
	var donde := raiz.global_position
	var fx := Node3D.new()
	estacion.add_child(fx)
	fx.global_position = donde
	var luz := _luz(fx, Color(1.0, 0.6, 0.25), 12.0, 9.0, Vector3(0.0, 0.6, 0.0))
	var bola := SphereMesh.new()
	bola.radius = 0.5
	bola.height = 1.0
	var mat := _brilla(Color(1.0, 0.55, 0.2), 3.0, 0.5)
	var mi := _malla(fx, bola, mat, Vector3(0.0, 0.5, 0.0))
	var humo := CPUParticles3D.new()
	humo.one_shot = true
	humo.explosiveness = 1.0
	humo.amount = 40
	humo.lifetime = 1.6
	humo.direction = Vector3.UP
	humo.spread = 80.0
	humo.initial_velocity_min = 1.5
	humo.initial_velocity_max = 4.0
	humo.gravity = Vector3(0.0, -2.0, 0.0)
	var chispa := SphereMesh.new()
	chispa.radius = 0.04
	chispa.height = 0.08
	chispa.material = _brilla(Color(1.0, 0.7, 0.3), 8.0)
	humo.mesh = chispa
	humo.layers = CAPA_VISUAL
	humo.position.y = 0.3
	fx.add_child(humo)
	humo.emitting = true
	var voz := _voz(fx, "explosion", 6.0)
	voz.unit_size = 10.0
	voz.play()
	var t := fx.create_tween().set_parallel(true)
	t.tween_property(mi, "scale", Vector3.ONE * 5.0, 0.3)
	t.tween_property(mat, "albedo_color:a", 0.0, 0.3)
	t.tween_property(luz, "light_energy", 0.0, 0.6)
	t.chain().tween_interval(1.5)
	t.chain().tween_callback(fx.queue_free)
	raiz.queue_free()
	_p.erase(id)
	return donde


# Una torreta rota: se queda colgando, torcida, apagada y echando chispas.
func rota(id: String) -> void:
	var d = _p.get(id)
	if d == null:
		return
	var cabeza: Node3D = d["cabeza"]
	var t := cabeza.create_tween()
	t.tween_property(cabeza, "rotation", Vector3(0.9, cabeza.rotation.y, 0.5), 0.4)
	d["ojo"].emission_energy_multiplier = 0.0
	d["ojo"].albedo_color = Color(0.1, 0.05, 0.05)
	d["luz"].visible = false
	if d.get("blanco"):
		d["blanco"].queue_free()
	var chispas := CPUParticles3D.new()
	chispas.amount = 16
	chispas.lifetime = 0.8
	chispas.direction = Vector3.DOWN
	chispas.spread = 40.0
	chispas.initial_velocity_min = 0.5
	chispas.initial_velocity_max = 2.0
	var ch := SphereMesh.new()
	ch.radius = 0.015
	ch.height = 0.03
	ch.material = _brilla(Color(1.0, 0.75, 0.3), 8.0)
	chispas.mesh = ch
	chispas.layers = CAPA_VISUAL
	cabeza.add_child(chispas)
	var voz := _voz(cabeza, "explosion", -6.0)
	voz.play()
	_p.erase(id)


func _process(delta: float) -> void:
	_t += delta
	for id in _p:
		var d: Dictionary = _p[id]
		if not d["nodo"].is_visible_in_tree():
			continue
		match d["tipo"]:
			"arco":
				var activo: bool = _arcos_activos.has(id)
				_dibuja_arco(d, activo)
				if activo and not d["voz"].playing:
					d["voz"].play()
				elif not activo and d["voz"].playing:
					d["voz"].stop()
			"radiacion":
				d["luz"].light_energy = 1.3 + 0.5 * sin(_t * 2.1 + d["nodo"].position.x)
			"vacio":
				d["giro"].rotation.y += delta * 3.5
			"torreta":
				var cabeza: Node3D = d["cabeza"]
				var r: Vector3 = d["rumbo"]
				var quiero := atan2(r.x, r.z)
				cabeza.rotation.y = lerp_angle(cabeza.rotation.y, quiero, 1.0 - exp(-delta * 6.0))
				d["ojo"].emission_energy_multiplier = 7.0 if d["ve"] else 2.0
				d["luz"].light_energy = 1.2 if d["ve"] else 0.3
			"mina":
				var armada: bool = _minas_armadas.has(id)
				var ritmo := 9.0 if armada else 1.0
				var on := fmod(_t * ritmo, 1.0) < 0.35
				d["piloto"].emission_energy_multiplier = 7.0 if on else 0.4
				d["luz"].light_energy = (1.5 if armada else 0.5) if on else 0.0
				if armada:
					d["pitido"] = float(d["pitido"]) - delta
					if float(d["pitido"]) <= 0.0:
						d["pitido"] = 0.12
						d["voz"].play()
