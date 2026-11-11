extends Node

# ============================================================
#  PASILLO DE APROXIMACION, PAPI Y LUCES DEL POZO
#
#  Lo que la torre (TorreControl.estado) enciende en el MUNDO para bajar
#  hasta la plataforma sin ninguna flecha en pantalla:
#
#    - PASILLO: aros de luz en el aire. Bajan en rampa (PENDIENTE grados)
#      desde ENTRADA metros hasta la PUERTA, sobre el pozo a ALTO_PUERTA, y
#      desde ahi una columna de aros mas pequeños hasta la cubierta: la
#      Freelancer baja en vertical. Un pulso los recorre hacia la ciudad.
#      Solo con autorizacion.
#    - PAPI: cuatro luces en fila, flotando bajo el ultimo aro de la rampa.
#      Dos blancas y dos rojas, en senda; mas blancas, alto; mas rojas,
#      bajo (luz_senal.gdshader). Con autorizacion. En el suelo, junto al
#      pozo, las torres lo tapaban desde casi toda la senda.
#    - BORDE DEL POZO: un anillo de luces alrededor de la boca del hangar.
#      Verdes que giran, autorizado; ambar que parpadean, en espera; rojas
#      y quietas, sin autorizacion. Se ven en todo el espacio de la torre.
#
#  La PUERTA esta por encima de la torre mas alta que puede tener una
#  ciudad (PlanetCity.TOPE_ALTURA, 560 m): asi la rampa no puede cruzar un
#  edificio venga por donde venga, y lo unico que se baja entre torres es
#  la columna, que cae sobre la losa despejada de la plataforma.
#
#  Todo cuelga del nodo de la ciudad (PlanetCity._add_city): +Y hacia
#  fuera del planeta y el origen en el centro de la cubierta. Asi el
#  pasillo se piensa en plano y gira con el planeta sin hacer nada.
#
#  `guia(pos)` devuelve donde esta un punto respecto a la senda; lo usan
#  el HUD del cristal y los tonos de alineacion.
# ============================================================

const HANGAR := preload("res://scripts/HangarCiudad.gd")
const PENDIENTE := 15.0
const ENTRADA := 3600.0
const ALTO_PUERTA := 600.0
const SEP_AROS := 230.0
const RADIO_ARO := 42.0
const RADIO_ARO_COLUMNA := 30.0
const AROS_COLUMNA := 7
const LUCES_POZO := 24
const COLOR_AUTORIZADO := Color(0.30, 1.0, 0.70)
const COLOR_ESPERA := Color(1.0, 0.62, 0.12)
const COLOR_PROHIBIDO := Color(1.0, 0.12, 0.06)

var _torre: Node = null
var _ciudad_id := ""
var _holder: Node3D = null
var _raiz: Node3D = null
var _aros: Node3D = null
var _papi: Node3D = null
var _pozo: Array[MeshInstance3D] = []
var _mat_luz: ShaderMaterial
var _mat_aro: ShaderMaterial
var _modo := ""
# Hacia donde queda la entrada del pasillo, en el plano de la ciudad.
var _az := Vector3(0, 0, 1)


func _ready() -> void:
	name = "PasilloAproximacion"
	add_to_group("pasillo")
	_mat_luz = ShaderMaterial.new()
	_mat_luz.shader = load("res://shaders/luz_senal.gdshader")
	_mat_aro = ShaderMaterial.new()
	_mat_aro.shader = load("res://shaders/anillo_pasillo.gdshader")


func _process(_delta: float) -> void:
	if _torre == null or not is_instance_valid(_torre):
		_torre = get_tree().get_first_node_in_group("torre")
	var e: Dictionary = _torre.estado if _torre else {}
	var id := str(e.get("ciudadId", "")) if bool(e.get("enZona", false)) else ""
	if id != _ciudad_id or (_raiz != null and not is_instance_valid(_raiz)):
		_monta(id)
	if _raiz == null:
		return
	var modo := "autorizado" if bool(e.get("autorizado", false)) else ("espera" if bool(e.get("espera", false)) else "prohibido")
	if _nave_posada():
		modo = "posada"
	if modo != _modo:
		_aplica_modo(modo)
	# El PAPI mira desde la puerta de la senda.
	var b := _holder.global_transform.basis
	_mat_luz.set_shader_parameter("mira", _holder.global_transform * puerta_local())
	_mat_luz.set_shader_parameter("arriba", b.y.normalized())
	_mat_luz.set_shader_parameter("hacia_entrada", (b * _az).normalized())


func _nave_posada() -> bool:
	var main := get_node_or_null("/root/Main")
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null:
		return false
	var n = main.active_ships.get(red.local_player_id)
	return n != null and is_instance_valid(n) and bool(n.is_landed)


# ---------------------------------------------------------------- montar

## El nodo de la ciudad con ese id (PlanetCity le pone la meta "ciudad_id").
func _busca_ciudad(id: String) -> Node3D:
	for n in get_tree().root.find_children("Ciudad_*", "Node3D", true, false):
		if str(n.get_meta("ciudad_id", "")) == id:
			return n as Node3D
	return null


func _monta(id: String) -> void:
	if _raiz != null and is_instance_valid(_raiz):
		_raiz.queue_free()
	_raiz = null
	_holder = null
	_pozo.clear()
	_modo = ""
	_ciudad_id = id
	if id == "":
		return
	_holder = _busca_ciudad(id)
	if _holder == null:
		# La ciudad aun no esta montada: se vuelve a probar.
		_ciudad_id = ""
		return
	monta_en(_holder)


## Monta el pasillo en un nodo de ciudad. Publico para los bancos.
func monta_en(holder: Node3D) -> void:
	_holder = holder
	_raiz = Node3D.new()
	_raiz.name = "Pasillo"
	holder.add_child(_raiz)

	# Los aros de la rampa: perpendiculares a la senda.
	_aros = Node3D.new()
	_raiz.add_child(_aros)
	var largo := ENTRADA / cos(deg_to_rad(PENDIENTE))
	var n := int(largo / SEP_AROS)
	var dir := (puerta_local() - entrada_local()).normalized()
	for i in n + 1:
		var t := float(i) / float(n)
		var p := entrada_local().lerp(puerta_local(), t)
		_aros.add_child(_aro(p, dir, RADIO_ARO, t * 0.8))
	# La columna: aros horizontales que bajan hasta la cubierta.
	for k in AROS_COLUMNA:
		var y := lerpf(ALTO_PUERTA - 70.0, 40.0, float(k) / float(AROS_COLUMNA - 1))
		_aros.add_child(_aro(Vector3(0, y, 0), Vector3.DOWN, RADIO_ARO_COLUMNA, 0.82 + 0.18 * float(k) / float(AROS_COLUMNA - 1)))

	# PAPI: cuatro luces en fila bajo el ultimo aro de la rampa.
	_papi = Node3D.new()
	_raiz.add_child(_papi)
	var r_pozo := maxf(HANGAR.radio_pozo(), 20.0)
	var lado := Vector3.UP.cross(_az).normalized()
	for k in 4:
		var pos := puerta_local() + _az * 30.0 + lado * (float(k) - 1.5) * 12.0 - Vector3(0, RADIO_ARO + 14.0, 0)
		var luz := _luz(pos, Color.WHITE)
		luz.set_instance_shader_parameter("papi", 1.0)
		# De izquierda a derecha, umbral creciente: en senda, dos blancas.
		luz.set_instance_shader_parameter("umbral", PENDIENTE + (float(k) - 1.5) * 1.2)
		_papi.add_child(luz)

	# Borde del pozo.
	for k in LUCES_POZO:
		var a := TAU * float(k) / float(LUCES_POZO)
		var luz := _luz(Vector3(cos(a), 0, sin(a)) * (r_pozo + 4.0) + Vector3(0, 0.8, 0), COLOR_PROHIBIDO)
		luz.set_instance_shader_parameter("desfase", float(k) / float(LUCES_POZO))
		_raiz.add_child(luz)
		_pozo.append(luz)


func _aro(pos: Vector3, eje: Vector3, radio: float, fase: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var toro := TorusMesh.new()
	toro.inner_radius = radio - 1.1
	toro.outer_radius = radio + 1.1
	toro.rings = 48
	toro.ring_segments = 6
	mi.mesh = toro
	mi.material_override = _mat_aro
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# El toro tiene su eje en Y: se gira para que mire por la senda.
	var y := eje.normalized()
	var x := y.cross(Vector3.FORWARD if absf(y.dot(Vector3.FORWARD)) < 0.9 else Vector3.RIGHT).normalized()
	mi.transform = Transform3D(Basis(x, y, x.cross(y)), pos)
	mi.set_instance_shader_parameter("fase", fase)
	mi.extra_cull_margin = radio
	return mi


func _luz(pos: Vector3, c: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mi.mesh = q
	mi.material_override = _mat_luz
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = pos
	# El tamaño lo decide el shader (angular): la caja de la malla no vale.
	mi.extra_cull_margin = 200.0
	mi.set_instance_shader_parameter("color", c)
	return mi


func _aplica_modo(modo: String) -> void:
	_modo = modo
	var autorizado := modo == "autorizado"
	_aros.visible = autorizado
	_papi.visible = autorizado
	for k in _pozo.size():
		var luz := _pozo[k]
		luz.visible = modo != "posada"
		match modo:
			"autorizado":
				luz.set_instance_shader_parameter("color", Color(COLOR_AUTORIZADO, 3.0))
				# Giran: cada luz se apaga un instante, en corro.
				luz.set_instance_shader_parameter("parpadeo", 0.8)
			"espera":
				luz.set_instance_shader_parameter("color", Color(COLOR_ESPERA, 3.0))
				luz.set_instance_shader_parameter("parpadeo", 1.2)
				luz.set_instance_shader_parameter("desfase", 0.0)
			_:
				luz.set_instance_shader_parameter("color", Color(COLOR_PROHIBIDO, 2.2))
				luz.set_instance_shader_parameter("parpadeo", 0.0)
	if modo == "autorizado":
		for k in _pozo.size():
			_pozo[k].set_instance_shader_parameter("desfase", float(k) / float(_pozo.size()))


# ---------------------------------------------------------------- geometria

func entrada_local() -> Vector3:
	return _az * ENTRADA + Vector3(0, ALTO_PUERTA + ENTRADA * tan(deg_to_rad(PENDIENTE)), 0)


func puerta_local() -> Vector3:
	return Vector3(0, ALTO_PUERTA, 0)


## Hay pasillo encendido (autorizado y montado).
func activo() -> bool:
	return _raiz != null and is_instance_valid(_raiz) and _modo == "autorizado"


## Donde esta `pos` (mundo) respecto a la senda:
##   tramo      "rampa" o "columna"
##   lateral    metros a la derecha (+) o izquierda (-) de la senda
##   vertical   metros por encima (+) o por debajo (-)
##   distancia  metros hasta la puerta (rampa) o hasta la cubierta (columna)
##   angulo     grados de elevacion vistos desde la puerta (rampa)
##   puerta, entrada, arriba: en el mundo, para el HUD
## Vacio si no hay pasillo.
func guia(pos: Vector3) -> Dictionary:
	if not activo():
		return {}
	var inv := _holder.global_transform.affine_inverse()
	var p := inv * pos
	var horiz := Vector2(p.x, p.z)
	# Sobre el pozo, a cualquier altura: lo que toca es bajar en vertical.
	var dentro_columna := horiz.length() < RADIO_ARO * 2.5
	var lado := Vector3.UP.cross(_az).normalized()
	var r := {
		"puerta": _holder.global_transform * puerta_local(),
		"entrada": _holder.global_transform * entrada_local(),
		"arriba": _holder.global_transform.basis.y.normalized(),
	}
	if dentro_columna:
		r["tramo"] = "columna"
		r["lateral"] = horiz.length()
		r["vertical"] = 0.0
		r["distancia"] = p.y
		r["angulo"] = 90.0
		return r
	var a_lo_largo := p.dot(_az)
	var alto_senda := ALTO_PUERTA + maxf(a_lo_largo, 0.0) * tan(deg_to_rad(PENDIENTE))
	r["tramo"] = "rampa"
	# A la derecha de quien vuela hacia la ciudad (mirando a -_az).
	r["lateral"] = p.dot(lado)
	r["vertical"] = p.y - alto_senda
	r["distancia"] = (p - puerta_local()).length()
	var v := p - puerta_local()
	r["angulo"] = rad_to_deg(atan2(v.y, maxf(Vector2(v.x, v.z).length(), 0.001)))
	return r
