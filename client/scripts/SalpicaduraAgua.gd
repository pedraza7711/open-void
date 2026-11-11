extends Node3D

# ============================================================
#  SALPICADURA DE AGUA
#
#  Volar rasante y rapido sobre el mar levanta agua. Dos mitades:
#
#    - Fuera: un chorro de espuma que sale del morro hacia atras y
#      hacia arriba. Es lo que se ve en vista de persecucion.
#    - Dentro: gotas sobre la cristalera de la cabina, que se secan
#      solas al subir o al frenar. Es lo que se ve en cabina.
#
#  El cristal NO se seca de golpe al salir del agua: la constante de
#  secado es mucho mas lenta que la de mojado, que es lo que hace que
#  un rasante deje rastro durante unos segundos.
#
#  Lo que se pega al cristal -gotas, escarcha, polvo, esporas y el
#  destello del sol (set_destello, desde RayosSol)- se pinta SOBRE la
#  cupula de la Freelancer (cristal_cabina.gdshader, material_overlay de
#  Freelancer_Cristales): se queda en el vidrio, los marcos y el tablero
#  lo tapan y se ve tambien desde fuera. La capa de pantalla de antes
#  (gotas_cabina.gdshader) queda solo para cuando no hay cristal: naves
#  sin cupula y los bancos que montan este nodo sin nave.
# ============================================================

const RUTA_SHADER := "res://shaders/gotas_cabina.gdshader"
const RUTA_SHADER_CRISTAL := "res://shaders/cristal_cabina.gdshader"
# La malla del .glb se comparte entre todas las Freelancer; la copia con
# las coordenadas de superficie se hace una vez.
static var _horneadas := {}
const SPRITE := preload("res://scripts/SpriteSuave.gd")

# Capa de las gotas. Por debajo de la de los filtros (-1) para que la
# lente las deforme tambien: el agua esta en el cristal, delante del
# ojo, no pegada al HUD.
const CAPA := -2

const CHORROS := 380
# El chorro de espuma pegado a la camara lo sustituye EstelaAgua.gd, que
# deja el agua levantada en el MUNDO (se queda atras, deja estela) y se
# ve igual desde la cabina. Aqui queda solo el cristal mojado.
const ESPUMA_CAMARA := false

# Se moja deprisa y se seca despacio.
const MOJA := 0.45
const SECA := 3.2

var _capa: CanvasLayer
var _rect: ColorRect
var _mat: ShaderMaterial
var _espuma: GPUParticles3D

var _mojado: float = 0.0
var _objetivo: float = 0.0
var _arriba: Vector3 = Vector3.UP
var _der: Vector3 = Vector3.RIGHT
# Solo se pintan gotas en el cristal si se esta MIRANDO por el cristal.
var _en_cabina: bool = false

# Lo que deja el bioma en el cristal (set_cristal): se acumula despacio y
# se va despacio, como el agua. La escarcha se funde al salir del frio;
# el polvo no se va solo, lo LAVA el agua (mojarse limpia el cristal).
var _escarcha := 0.0
var _polvo := 0.0
var _esporas := 0.0
var _obj_escarcha := 0.0
var _obj_polvo := 0.0
var _obj_esporas := 0.0
# Dentro de una nube el cristal tambien se moja (CruceNubes.gd).
var _nube := 0.0
# Desempañador: segundos de calor que quedan, lo que tarda en fundir la
# escarcha y lo que dura al pulsarlo.
const DURA_DESEMPANA := 30.0
const FUNDE_DESEMPANA := 3.0
var _t_desempana := 0.0

# La cupula de la nave propia y su material encima.
var _cristal: MeshInstance3D = null
var _mat_cristal: ShaderMaterial = null
var _t_busca := 0.0
var _destello := 0.0
var _dir_sol := Vector3.UP
# El HUD proyectado (HudCristal.gd): su textura y la base de la nave.
var _hud_tex: Texture2D = null
var _hud_base := Basis.IDENTITY
var _hud_campo := Vector3(80.0, 50.0, -8.0)
# Plasma de la reentrada sobre el cristal (set_plasma): sube de golpe y se
# apaga en un segundo y medio.
var _plasma := 0.0
var _obj_plasma := 0.0
# Calor del casco (set_calor): los marcos al rojo.
var _calor := 0.0


func _ready() -> void:
	top_level = true
	_monta_cristal()
	_monta_espuma()


func _monta_cristal() -> void:
	_mat = ShaderMaterial.new()
	_mat.shader = load(RUTA_SHADER)

	_capa = CanvasLayer.new()
	_capa.name = "GotasCristal"
	_capa.layer = CAPA
	add_child(_capa)

	_rect = ColorRect.new()
	_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	# Sin esto el rectangulo se come los clics de todo el juego.
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.material = _mat
	_capa.add_child(_rect)
	_rect.visible = false


func _monta_espuma() -> void:
	var p := GPUParticles3D.new()
	p.name = "Espuma"
	p.amount = CHORROS
	p.lifetime = 1.1
	p.preprocess = 0.4
	p.local_coords = true
	p.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	p.emitting = false
	# Caja de visibilidad explicita: la de por defecto descarta el
	# sistema entero sin dibujar nada ni dar un error.
	p.visibility_aabb = AABB(Vector3(-60.0, -60.0, -60.0), Vector3(120.0, 120.0, 120.0))

	var mat := ParticleProcessMaterial.new()
	mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	# Ancha y plana: el agua se levanta a lo largo de la estela, no de
	# un punto.
	mat.emission_box_extents = Vector3(9.0, 0.4, 7.0)
	# Sale hacia arriba y se abre. El emisor tiene su Y en la vertical
	# local, asi que basta con (0,1,0): poner ademas el vector de mundo
	# aplicaria la orientacion dos veces, que es el fallo que ya se pago
	# con la lluvia.
	mat.direction = Vector3(0.0, 1.0, 0.0)
	mat.spread = 32.0
	mat.initial_velocity_min = 7.0
	mat.initial_velocity_max = 19.0
	mat.gravity = Vector3(0.0, -18.0, 0.0)
	# Mucha variedad de tamano: gotas todas iguales se leen como
	# confeti, no como agua rota. Se vio en la segunda tanda.
	mat.scale_min = 0.25
	mat.scale_max = 3.0
	p.process_material = mat

	# Discos suaves, NO estrias. Se probaron estrias alineadas con la
	# velocidad y, con la apertura del chorro, cada gota apuntaba a un
	# lado: el resultado era un monton de palillos cruzados. La espuma
	# se lee por la nube, no por la forma de cada gota.
	var quad := QuadMesh.new()
	quad.size = Vector2(0.35, 0.35)
	var qm := StandardMaterial3D.new()
	qm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	qm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	qm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	# Sin textura de alfa la espuma sale como un monton de RECUADROS
	# blancos apilados. Se vio en la primera tanda y no admitia duda.
	qm.albedo_texture = SPRITE.punto()
	qm.albedo_color = Color(0.90, 0.95, 1.0, 0.14)
	qm.cull_mode = BaseMaterial3D.CULL_DISABLED
	qm.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	quad.material = qm
	p.draw_pass_1 = quad

	add_child(p)
	_espuma = p


# intensidad: 0 seco, 1 rasante a toda velocidad sobre el agua.
func set_salpicadura(intensidad: float, arriba: Vector3, en_cabina: bool,
		inmediato: bool = false) -> void:
	_objetivo = clampf(intensidad, 0.0, 1.0)
	_en_cabina = en_cabina
	if arriba.length_squared() > 0.5:
		_arriba = arriba.normalized()
	if inmediato:
		_mojado = _objetivo


# frio, polvo, esporas: 0..1, ya multiplicados por lo cerca del suelo que
# se este (los pone ShipController con los pesos de la comarca).
func set_cristal(frio: float, polvo: float, esporas: float) -> void:
	_obj_escarcha = clampf(frio, 0.0, 1.0)
	_obj_polvo = clampf(polvo, 0.0, 1.0)
	_obj_esporas = clampf(esporas, 0.0, 1.0)


# El destello del sol en el cristal (RayosSol.gd): 0..1 y hacia el sol.
func set_destello(d: float, al_sol: Vector3) -> void:
	_destello = clampf(d, 0.0, 1.0)
	if al_sol.length_squared() > 0.5:
		_dir_sol = al_sol.normalized()


# El HUD del cristal: textura en angulos respecto al morro (null, apagado),
# base derecha/arriba/morro y el campo (grados).
func set_hud(tex: Texture2D, base: Basis, centro_v: float, campo_h: float, campo_v: float) -> void:
	_hud_tex = tex
	_hud_base = base
	_hud_campo = Vector3(campo_h, campo_v, centro_v)


func set_plasma(f: float) -> void:
	_obj_plasma = clampf(f, 0.0, 1.0)


func set_calor(f: float) -> void:
	_calor = clampf(f, 0.0, 1.0)


# Hay cupula donde pintar: RayosSol deja de dibujar su destello en pantalla.
func tiene_cristal() -> bool:
	return _cristal != null and is_instance_valid(_cristal)


func set_nube(d: float) -> void:
	_nube = clampf(d, 0.0, 1.0)


# DESEMPAÑADOR (boton de la consola): calienta el cristal `segundos`. La
# escarcha se funde en FUNDE_DESEMPANA s y no vuelve a formarse mientras
# dura el calor; el piloto del boton se queda encendido.
func desempana(segundos: float = DURA_DESEMPANA) -> void:
	_t_desempana = maxf(_t_desempana, segundos)


func desempanando() -> bool:
	return _t_desempana > 0.0


func mojado() -> float:
	return _mojado


func _process(delta: float) -> void:
	_t_desempana = maxf(0.0, _t_desempana - delta)
	var obj := maxf(_objetivo, _nube * 0.75)
	var tau := Ajustes.f("cristal_moja", MOJA) if obj > _mojado else Ajustes.f("cristal_seca", SECA)
	_mojado = move_toward(_mojado, obj, delta / tau)

	# El estado -lo mojado que esta el cristal- se lleva siempre; el
	# dibujo solo si hay donde dibujar. Sin la guarda, un nodo cuyo
	# _ready aun no ha corrido revienta aqui.
	if _rect == null or _espuma == null or get_viewport() == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		_rect.visible = false
		_espuma.emitting = false
		return

	# --- Lo del bioma: se forma en ~20 s, se va en ~10 s; el polvo solo
	# sube (y lo baja el agua).
	if _t_desempana > 0.0:
		# Resistencia del cristal: funde la escarcha en pocos segundos y
		# mientras dura no deja que vuelva a formarse.
		_obj_escarcha = 0.0
		_escarcha = move_toward(_escarcha, 0.0, delta / FUNDE_DESEMPANA)
	else:
		_escarcha = move_toward(_escarcha, _obj_escarcha, delta / (20.0 if _obj_escarcha > _escarcha else 10.0))
	_esporas = move_toward(_esporas, _obj_esporas, delta / (12.0 if _obj_esporas > _esporas else 25.0))
	if _obj_polvo > _polvo:
		_polvo = move_toward(_polvo, _obj_polvo, delta / 18.0)
	_polvo = maxf(0.0, _polvo - _mojado * delta / 2.0)
	_esporas = maxf(0.0, _esporas - _mojado * delta / 2.0)

	# --- Cristalera ---
	var sucio := maxf(_escarcha, maxf(_polvo, _esporas))
	_busca_cristal(delta)
	if tiene_cristal():
		_rect.visible = false
		_actualiza_cristal(sucio)
	else:
		_rect.visible = _en_cabina and (_mojado > 0.01 or sucio > 0.01)
	if _rect.visible:
		_mat.set_shader_parameter("mojado", _mojado)
		_mat.set_shader_parameter("escarcha", _escarcha)
		_mat.set_shader_parameter("polvo", _polvo)
		_mat.set_shader_parameter("esporas", _esporas)
		_mat.set_shader_parameter("arrastre", 0.5 + _mojado * 1.2)

	# --- Espuma ---
	var hay := _objetivo > 0.02 and ESPUMA_CAMARA
	_espuma.emitting = hay
	_espuma.amount_ratio = maxf(_objetivo, 0.05)
	if not hay:
		return

	# Transporte paralelo de la base, igual que la lluvia: reconstruirla
	# desde un eje fijo del mundo la hace girar sola al desplazarse por
	# el planeta.
	_der = _der - _arriba * _der.dot(_arriba)
	if _der.length_squared() < 0.0001:
		var eje := Vector3.RIGHT if absf(_arriba.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
		_der = eje.cross(_arriba)
	_der = _der.normalized()
	var ade := _arriba.cross(_der)
	global_transform = Transform3D(Basis(_der, _arriba, ade), cam.global_position)

	# El agua se levanta DELANTE y DEBAJO: es donde el casco toca la
	# lamina. Centrado en la camara, el chorro sale de la nuca.
	var mira := -cam.global_basis.z
	_espuma.position = to_local(cam.global_position + mira * 14.0) + Vector3(0.0, -6.0, 0.0)


# --- La cupula ---

func _busca_cristal(delta: float) -> void:
	if tiene_cristal():
		return
	_cristal = null
	_t_busca -= delta
	if _t_busca > 0.0:
		return
	_t_busca = 1.0
	var nave := get_parent()
	if nave == null:
		return
	# En el banco el padre no es una nave: get() devuelve null.
	var es_freelancer = nave.get("es_freelancer")
	if not (es_freelancer is bool and es_freelancer):
		return
	var raiz = nave.get("nomad_root")
	if raiz == null or not is_instance_valid(raiz):
		return
	var mi := (raiz as Node).find_child("Freelancer_Cristales", true, false) as MeshInstance3D
	if mi == null or mi.mesh == null:
		return
	mi.mesh = _hornea(mi.mesh)
	if _mat_cristal == null:
		_mat_cristal = ShaderMaterial.new()
		_mat_cristal.shader = load(RUTA_SHADER_CRISTAL)
		# Despues de las nubes del planeta (render_priority 1, ShipController):
		# con la prioridad de serie se pintaban ENCIMA del cristal aunque
		# estuvieran a kilometros, y el HUD desaparecia donde habia cielo.
		# Por debajo de los velos de pantalla (agua, gas: 120).
		_mat_cristal.render_priority = 10
	mi.material_overlay = _mat_cristal
	_cristal = mi


func _actualiza_cristal(sucio: float) -> void:
	_plasma = maxf(_obj_plasma, move_toward(_plasma, 0.0, get_process_delta_time() / 1.5))
	var hay := _mojado > 0.01 or sucio > 0.01 or _destello > 0.01 or _hud_tex != null or _plasma > 0.01 or _calor > 0.01
	var quiero: Material = _mat_cristal if hay else null
	if _cristal.material_overlay != quiero:
		_cristal.material_overlay = quiero
	if not hay:
		return
	var m := _mat_cristal
	m.set_shader_parameter("mojado", _mojado)
	m.set_shader_parameter("escarcha", _escarcha)
	m.set_shader_parameter("polvo", _polvo)
	m.set_shader_parameter("esporas", _esporas)
	m.set_shader_parameter("arrastre", 0.5 + _mojado * 1.2)
	m.set_shader_parameter("destello", _destello)
	m.set_shader_parameter("plasma", _plasma)
	m.set_shader_parameter("calor", _calor)
	m.set_shader_parameter("hud_fuerza", 1.0 if _hud_tex != null else 0.0)
	if _hud_tex != null:
		m.set_shader_parameter("hud_tex", _hud_tex)
		m.set_shader_parameter("hud_der", _hud_base.x)
		m.set_shader_parameter("hud_arr", _hud_base.y)
		m.set_shader_parameter("hud_ade", _hud_base.z)
		m.set_shader_parameter("hud_campo", _hud_campo)
	# La luz del sitio: la que deja ver lo pegado al cristal, el sol que lo
	# atraviesa a contraluz y el color que se ve por las gotas donde la
	# textura de pantalla no trae el cielo (ver el shader).
	var nave := get_parent()
	var star := get_node_or_null("/root/Main/StarLight") as DirectionalLight3D
	var al_sol := star.global_transform.basis.z.normalized() if star else _dir_sol
	var arriba := _arriba
	var dentro: bool = nave != null and bool(nave.get("is_in_atmosphere"))
	var dia := 1.0
	if dentro:
		dia = clampf(arriba.dot(al_sol) * 4.0 + 0.3, 0.0, 1.0)
		var cielo := Color(0.03, 0.04, 0.07).lerp(Color(0.62, 0.74, 0.92), dia)
		# Al amanecer y al atardecer, mas calido.
		cielo = cielo.lerp(Color(0.95, 0.62, 0.40), dia * (1.0 - dia) * 1.6)
		m.set_shader_parameter("color_cielo", Vector4(cielo.r, cielo.g, cielo.b, 1.0))
	else:
		m.set_shader_parameter("color_cielo", Vector4(-1.0, 0.0, 0.0, 0.0))
	m.set_shader_parameter("luz", lerpf(0.07, 1.0, dia))
	m.set_shader_parameter("sol", dia if dentro else 1.0)
	m.set_shader_parameter("dir_sol", al_sol)
	m.set_shader_parameter("arriba", arriba)


# Copia de la malla de la cupula con coordenadas de superficie: UV =
# (arco desde el montante central, avance a lo largo de la nave) en metros
# y UV2.x = t, el parametro de la superelipse del generador (grados). UV2.y
# = 1 marca lo horneado: el cristal de la torreta, sin coordenadas, no se
# pinta.
#
# La cupula es un loft: anillos de vertices a avance constante, cada uno
# muestreado en t a pasos iguales de 3,75 grados (N=96) de 187,5 a -7,5
# (las caras con el centro entre -9 y 189, generar_freelancer_max.py).
static func _hornea(mesh: Mesh) -> Mesh:
	if mesh.has_meta("cristal_horneado"):
		return mesh
	if _horneadas.has(mesh):
		return _horneadas[mesh]
	var nueva := ArrayMesh.new()
	for i in mesh.get_surface_count():
		var a := mesh.surface_get_arrays(i)
		if i == 0:
			var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
			var uv := PackedVector2Array()
			uv.resize(v.size())
			var uv2 := PackedVector2Array()
			uv2.resize(v.size())
			var anillos := {}
			for k in v.size():
				var clave := roundi(-v[k].z * 200.0)
				if not anillos.has(clave):
					anillos[clave] = []
				anillos[clave].append(k)
			for clave in anillos:
				var idx: Array = anillos[clave]
				var ymin := INF
				var ymax := -INF
				for k in idx:
					ymin = minf(ymin, v[k].y)
					ymax = maxf(ymax, v[k].y)
				var cy := (ymin + ymax) * 0.5
				# De lado izquierdo a derecho pasando por arriba: el angulo
				# alrededor de un punto dentro del arco es monotono.
				idx.sort_custom(func(x, y): return atan2(v[x].x, v[x].y - cy) < atan2(v[y].x, v[y].y - cy))
				var unicos: Array[Vector3] = []
				for k in idx:
					if unicos.is_empty() or unicos[-1].distance_to(v[k]) > 0.0001:
						unicos.append(v[k])
				var n := unicos.size()
				var acum := PackedFloat32Array()
				acum.resize(n)
				for j in range(1, n):
					acum[j] = acum[j - 1] + unicos[j].distance_to(unicos[j - 1])
				var mitad := acum[n - 1] * 0.5
				# En los anillos de atras falta el vertice de arriba (t = 90):
				# alli el generador quito las caras pegadas al montante central y
				# quedan 52 en vez de 53. El hueco es el tramo mas largo, y a
				# partir de el los indices van uno por delante.
				var salto := n
				if n % 2 == 0:
					var largo := 0.0
					for j in range(1, n):
						var tramo := acum[j] - acum[j - 1]
						if tramo > largo:
							largo = tramo
							salto = j
				var paso := 3.75 if n >= 52 else 195.0 / maxf(float(n - 1), 1.0)
				for k in idx:
					var j := 0
					var mejor := INF
					for q in n:
						var dd := unicos[q].distance_squared_to(v[k])
						if dd < mejor:
							mejor = dd
							j = q
					uv[k] = Vector2(acum[j] - mitad, -v[k].z)
					uv2[k] = Vector2(187.5 - paso * float(j + (1 if j >= salto else 0)), 1.0)
			a[Mesh.ARRAY_TEX_UV] = uv
			a[Mesh.ARRAY_TEX_UV2] = uv2
		nueva.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		nueva.surface_set_material(i, mesh.surface_get_material(i))
		nueva.surface_set_name(i, mesh.surface_get_name(i))
	nueva.set_meta("cristal_horneado", true)
	_horneadas[mesh] = nueva
	return nueva
