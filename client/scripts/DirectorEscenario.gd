extends Node

# ============================================================
#  ESCENARIO DEL DIRECTOR: SOL, NUBES, TEMPORAL Y NOMBRES
#
#  Fase 3 del modo director. Solo en la pantalla del admin, y todo vuelve a
#  como estaba al salir del modo foto (restaura()).
#
#  EL SOL. La estrella es una luz fija (/root/Main/StarLight); el dia y la
#  noche salen de que los planetas giran. Para elegir la hora de un plano se
#  gira esa luz para que, en un punto de referencia del planeta, el sol quede
#  a la ALTURA y el RUMBO pedidos (AnimaticaCurva.hacia_sol). Los planetas
#  copian la direccion del sol a sus materiales al crearlos (terreno, nubes,
#  atmosfera, ciudades, arboles...): a esos se les aplica el mismo giro una
#  vez, guardando su valor de antes. Lo que se cree despues ya lee la luz
#  girada.
#
#  NUBES: la cobertura de los materiales de nubes. TEMPORAL: el episodio de
#  clima de las comarcas (AmbientePlaneta.clima_forzado: polvo, llovizna,
#  ventisca segun el bioma). NOMBRES: los rotulos de las naves y pilotos.
# ============================================================

const C := preload("res://scripts/AnimaticaCurva.gd")
const LINTERNA := preload("res://scripts/LinternaPiloto.gd")
const VIEWMODEL := preload("res://scripts/fps/ViewModel.gd")
const ESTACION := preload("res://scripts/EstacionAbandonada.gd")
const ARMA := preload("res://scripts/ArmaMano.gd")
const ARMA_SUPERFICIE := preload("res://scripts/ArmaSuperficie.gd")

var _main: Node = null
var _foto: Node = null

var _sol_antes = null             # Transform3D de la estrella antes de tocarla
var _mats_sol := {}               # ShaderMaterial -> {param: valor de antes}
var _mats_nubes := {}             # ShaderMaterial -> cobertura de antes
var _ambientes := {}              # AmbientePlaneta -> clima_forzado de antes
var _rotulos := {}                # Label3D -> visible de antes
var _firma := ""
var _linterna: SpotLight3D = null   # la linterna en la camara (escenario "linterna" > 0: una cueva)
# Primera persona (escenario "arma": el id de un arma): los brazos y el arma del juego en la camara.
var vm: Node3D = null
var _vm_cam: Camera3D = null
var _vm_antes := Vector3.ZERO
var _vm_hay_antes := false
# Escenario "presencia": un nodo a los pies de la camara que los cavadores sienten como alguien a pie.
var _presencia: Node3D = null
const DELANTE_PRESENCIA := 8.0
# Escenario "guardias": lo que pinta una base (ArmaSuperficie sin piloto), para el guion de un tiroteo.
var _guardias: Node = null


func setup(main: Node, foto: Node) -> void:
	_main = main
	_foto = foto


func _estrella() -> DirectionalLight3D:
	return get_node_or_null("/root/Main/StarLight") as DirectionalLight3D


func _planeta(ancla: String) -> Node3D:
	if not ancla.begins_with("planeta:") or _main == null or not ("active_ships" in _main):
		return null
	var pid := ancla.substr(8)
	if _main.active_ships.has(pid) and is_instance_valid(_main.active_ships[pid]):
		return _main.active_ships[pid] as Node3D
	return null


# Aplica el escenario de una animatica. Barato si no ha cambiado (se llama al
# entrar, al tocar el panel y al empezar a reproducir).
func aplica(esc: Dictionary, forzar: bool = false) -> void:
	var firma := JSON.stringify(esc)
	if firma == _firma and not forzar:
		return
	_firma = firma
	_aplica_sol(esc.get("sol", {}))
	_aplica_nubes(float(esc.get("nubes", -1.0)))
	_aplica_temporal(float(esc.get("temporal", -1.0)))
	_aplica_nombres(bool(esc.get("nombres", false)))
	_aplica_linterna(float(esc.get("linterna", 0.0)))
	_aplica_arma(str(esc.get("arma", "")))
	_aplica_presencia(bool(esc.get("presencia", false)))
	_aplica_guardias(bool(esc.get("guardias", false)))


func restaura() -> void:
	_aplica_guardias(false)
	_aplica_presencia(false)
	_aplica_linterna(0.0)
	_aplica_arma("")
	_aplica_sol({})
	_aplica_nubes(-1.0)
	_aplica_temporal(-1.0)
	_aplica_nombres(true)
	_firma = ""


# ------------------------------------------------------------
#  Linterna: la del piloto, en la camara (para rodar en una cueva)
# ------------------------------------------------------------

func _aplica_linterna(fuerza: float) -> void:
	if fuerza <= 0.0:
		if _linterna and is_instance_valid(_linterna):
			_linterna.queue_free()
		_linterna = null
		return
	if _linterna == null or not is_instance_valid(_linterna):
		_linterna = LINTERNA.crea_foco(1.0, true)
		_linterna.name = "LinternaDirector"
	# Mas lejos y mas abierta que la de mano: que se vea entero un bicho de 10 m a 20 m.
	_linterna.light_energy = LINTERNA.ENERGIA * fuerza
	_linterna.spot_range = 60.0
	_linterna.spot_angle = 42.0
	_sigue_camara()


# La linterna va con la camara que se este usando (cada fotograma: la del modo foto puede cambiar).
func _sigue_camara() -> void:
	if _linterna == null or not is_instance_valid(_linterna):
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if _linterna.get_parent() != cam:
		if _linterna.get_parent():
			_linterna.get_parent().remove_child(_linterna)
		cam.add_child(_linterna)
		# un poco abajo y a la derecha, como llevada en la mano: asi hay sombras
		_linterna.position = Vector3(0.35, -0.3, 0.0)
		_linterna.rotation = Vector3.ZERO


var _nombres_t := 0.0
var _ocultar_nombres := false


func _process(delta: float) -> void:
	_sigue_camara()
	_sigue_arma(delta)
	if _presencia and is_instance_valid(_presencia):
		var cam := get_viewport().get_camera_3d()
		if cam:
			var arriba: Vector3 = _foto.vertical_en(cam.global_position) if _foto and _foto.has_method("vertical_en") else Vector3.UP
			# unos metros por delante (en horizontal): lo que salga, que salga a la vista y no encima
			var fr := -cam.global_transform.basis.z
			fr = (fr - arriba * fr.dot(arriba)).normalized() if absf(fr.dot(arriba)) < 0.95 else Vector3.ZERO
			_presencia.global_position = cam.global_position - arriba * 1.66 + fr * DELANTE_PRESENCIA
	# Los rotulos que aparecen despues (los nombres de los corredores de una carrera, al salir):
	# tambien fuera, mientras el escenario los quiera ocultos.
	if _ocultar_nombres:
		_nombres_t -= delta
		if _nombres_t <= 0.0:
			_nombres_t = 0.5
			_aplica_nombres(false)


# ------------------------------------------------------------
#  Primera persona: brazos y arma (fps/ViewModel.gd, en su mundo aparte)
# ------------------------------------------------------------

func _aplica_arma(id: String) -> void:
	if id == "":
		if vm and is_instance_valid(vm):
			vm.libera()
			vm.queue_free()
		vm = null
		_vm_cam = null
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	if vm == null or not is_instance_valid(vm) or _vm_cam != cam:
		if vm and is_instance_valid(vm):
			vm.libera()
			vm.queue_free()
		vm = VIEWMODEL.new()
		vm.monta(cam, ESTACION.CAPA_VISUAL, null, ESTACION.CAPA, true)
		_vm_cam = cam
		_vm_hay_antes = false
	vm.muestra_arma(id)


## Cada fotograma: la velocidad de la camara (sin lo vertical del sitio) para el balanceo del paso.
func _sigue_arma(delta: float) -> void:
	if vm == null or not is_instance_valid(vm) or _vm_cam == null or not is_instance_valid(_vm_cam) or delta <= 0.0:
		return
	var p := _vm_cam.global_position
	if not _vm_hay_antes:
		_vm_antes = p
		_vm_hay_antes = true
	var v := (p - _vm_antes) / delta
	_vm_antes = p
	var arriba: Vector3 = _foto.vertical_en(p) if _foto and _foto.has_method("vertical_en") else Vector3.UP
	var vy: float = v.dot(arriba)
	var h: float = (v - arriba * vy).length()
	# Un salto de camara (un corte) no es un paso.
	if h > 40.0:
		h = 0.0
		vy = 0.0
	vm.movimiento(Vector3(h, vy, 0.0), true, h > 4.5)


func _aplica_guardias(si: bool) -> void:
	if not si:
		# solo el que creo el director (el del juego se queda)
		if _guardias and is_instance_valid(_guardias) and _guardias.get_parent() == self:
			_guardias.queue_free()
		_guardias = null
		return
	if _guardias == null or not is_instance_valid(_guardias):
		# Si ya hay uno del juego (el piloto bajo de la nave), ese.
		var ya := get_tree().root.find_child("ArmaSuperficie", true, false)
		if ya:
			_guardias = ya
			return
		_guardias = ARMA_SUPERFICIE.new()
		_guardias.sin_piloto = true
		add_child(_guardias)


func _aplica_presencia(si: bool) -> void:
	if not si:
		if _presencia and is_instance_valid(_presencia):
			_presencia.queue_free()
		_presencia = null
		return
	if _presencia == null or not is_instance_valid(_presencia):
		_presencia = Node3D.new()
		_presencia.name = "PresenciaDirector"
		_presencia.top_level = true
		_presencia.add_to_group("director_presencia")
		add_child(_presencia)


## Lo que pide el guion (DirectorModo._efecto).
func arma_efecto(que: String, dur: float) -> void:
	if vm == null or not is_instance_valid(vm):
		return
	match que:
		"arma_disparo":
			vm.dispara()
			# El rayo, desde la boca hasta donde da (o 150 m al frente): como el del juego,
			# que tambien avisa a los cavadores de que les disparan.
			var cam := get_viewport().get_camera_3d()
			if cam:
				var o: Vector3 = vm.boca_global()
				var fr := -cam.global_transform.basis.z
				var hasta := cam.global_position + fr * 150.0
				var q := PhysicsRayQueryParameters3D.create(cam.global_position + fr * 0.5, hasta)
				var r := cam.get_world_3d().direct_space_state.intersect_ray(q)
				if not r.is_empty():
					hasta = r["position"]
				var padre := cam.get_parent() as Node3D
				if padre:
					ARMA.rayo(padre, o, hasta, ARMA.COLOR.get(str(vm.arma), Color.ORANGE), not r.is_empty())
		"arma_fogonazo":
			# el disparo sin rayo (lo pinta el guion con s_mano_disparo, como en una base)
			vm.dispara()
		"arma_recarga":
			vm.recarga(dur)
		"arma_golpe":
			vm.golpe()
		"arma_apunta":
			vm.apuntando = true
		"arma_suelta":
			vm.apuntando = false


# ------------------------------------------------------------
#  Sol
# ------------------------------------------------------------

# La direccion HACIA el sol que pide el escenario, en el mundo, o Vector3.ZERO.
func hacia_sol_pedido(sol: Dictionary) -> Vector3:
	if not bool(sol.get("activo", false)):
		return Vector3.ZERO
	var p := _planeta(str(sol.get("ancla", "")))
	if p == null:
		return Vector3.ZERO
	var ref: Vector3 = Transform3D(p.global_basis.orthonormalized(), p.global_position) * C.v3(sol.get("ref", [0, 0, 0]))
	var arriba := ref - p.global_position
	if arriba.length() < 1.0:
		return Vector3.ZERO
	return C.hacia_sol(arriba, p.global_basis.y, float(sol.get("altura", 25.0)), float(sol.get("rumbo", 0.0)))


func _aplica_sol(sol: Dictionary) -> void:
	var est := _estrella()
	if est == null:
		return
	var dir := hacia_sol_pedido(sol)
	if dir == Vector3.ZERO:
		# Sin sol pedido: todo como estaba.
		if _sol_antes != null:
			est.global_transform = _sol_antes
			_sol_antes = null
			for m in _mats_sol:
				if is_instance_valid(m):
					for k in _mats_sol[m]:
						(m as ShaderMaterial).set_shader_parameter(k, _mats_sol[m][k])
			_mats_sol.clear()
		return
	if _sol_antes == null:
		_sol_antes = est.global_transform
	var antes: Basis = (_sol_antes as Transform3D).basis.orthonormalized()
	# La luz alumbra hacia -Z: el sol esta hacia +Z.
	var z := dir
	var x := Vector3.UP.cross(z)
	if x.length() < 1e-3:
		x = Vector3.RIGHT
	x = x.normalized()
	var nueva := Basis(x, z.cross(x).normalized(), z)
	est.global_transform = Transform3D(nueva, est.global_position)
	# El mismo giro, a todo material que copio la direccion del sol.
	var giro := nueva * antes.inverse()
	for m in _materiales_con_sol():
		if not _mats_sol.has(m):
			var guardado := {}
			for k in _params_sol(m):
				guardado[k] = m.get_shader_parameter(k)
			_mats_sol[m] = guardado
		for k in _mats_sol[m]:
			var v0 = _mats_sol[m][k]
			if v0 is Vector3:
				m.set_shader_parameter(k, giro * (v0 as Vector3))


static func _params_sol(m: ShaderMaterial) -> Array:
	var out: Array = []
	if m.shader == null:
		return out
	for u in m.shader.get_shader_uniform_list():
		var n := str(u.get("name", ""))
		if (n == "sun_direction" or n == "sun_dir") and m.get_shader_parameter(n) is Vector3:
			out.append(n)
	return out


func _materiales_con_sol() -> Array:
	var out: Array = []
	var vistos := {}
	for m in _materiales():
		if vistos.has(m):
			continue
		vistos[m] = true
		if not _params_sol(m).is_empty():
			out.append(m)
	return out


# Todos los ShaderMaterial que hay en las mallas del mundo.
func _materiales() -> Array:
	var out: Array = []
	var raiz: Node = get_tree().root
	for n in raiz.find_children("*", "GeometryInstance3D", true, false):
		var g := n as GeometryInstance3D
		if g.material_override is ShaderMaterial:
			out.append(g.material_override)
		if g is MeshInstance3D:
			var mi := g as MeshInstance3D
			for s in range(mi.get_surface_override_material_count()):
				var so := mi.get_surface_override_material(s)
				if so is ShaderMaterial:
					out.append(so)
			if mi.mesh != null:
				for s in range(mi.mesh.get_surface_count()):
					var sm := mi.mesh.surface_get_material(s)
					if sm is ShaderMaterial:
						out.append(sm)
		elif g is MultiMeshInstance3D:
			var mm := (g as MultiMeshInstance3D).multimesh
			if mm != null and mm.mesh != null:
				for s in range(mm.mesh.get_surface_count()):
					var sm2 := mm.mesh.surface_get_material(s)
					if sm2 is ShaderMaterial:
						out.append(sm2)
	return out


# ------------------------------------------------------------
#  Nubes, temporal y nombres
# ------------------------------------------------------------

func _aplica_nubes(cobertura: float) -> void:
	if cobertura < 0.0:
		for m in _mats_nubes:
			if is_instance_valid(m):
				(m as ShaderMaterial).set_shader_parameter("coverage", _mats_nubes[m])
		_mats_nubes.clear()
		return
	for m in _materiales():
		var sm := m as ShaderMaterial
		if sm.shader == null or not str(sm.shader.resource_path).contains("cloud"):
			continue
		if not (sm.get_shader_parameter("coverage") is float):
			continue
		if not _mats_nubes.has(sm):
			_mats_nubes[sm] = sm.get_shader_parameter("coverage")
		sm.set_shader_parameter("coverage", cobertura)


func _aplica_temporal(fuerza: float) -> void:
	if fuerza < 0.0:
		for a in _ambientes:
			if is_instance_valid(a):
				a.set("clima_forzado", _ambientes[a])
		_ambientes.clear()
		return
	for n in get_tree().root.find_children("AmbientePlaneta", "", true, false):
		if not ("clima_forzado" in n):
			continue
		if not _ambientes.has(n):
			_ambientes[n] = n.get("clima_forzado")
		n.set("clima_forzado", fuerza)


func _aplica_nombres(ver: bool) -> void:
	_ocultar_nombres = not ver
	if ver:
		for l in _rotulos:
			if is_instance_valid(l):
				(l as Label3D).visible = _rotulos[l]
		_rotulos.clear()
		return
	for n in get_tree().root.find_children("*", "Label3D", true, false):
		var l := n as Label3D
		if not l.visible:
			continue
		if not _rotulos.has(l):
			_rotulos[l] = true
		l.visible = false
