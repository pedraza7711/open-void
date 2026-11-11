extends Node3D

# ============================================================
#  CAMARA DE ATERRIZAJE (la ventral)
#
#  Bajo la panza, mirando recto hacia abajo en el marco de la nave: el
#  centro de la imagen es lo que queda justo debajo. La pinta la pagina
#  CAMARA de la MFD del piloto (MFDLienzo._camara), con una reticula en
#  el centro, la deriva lateral y el punto donde tocara tierra si sigue
#  asi, para bajarla centrada en una plataforma o entre dos edificios.
#
#  Como la del pasaje (ViajerosCabina): solo pinta mientras alguien la
#  pide, y entonces a cada fotograma. Solo en la nave del jugador local.
#
#  La imagen va con el morro arriba y la derecha del piloto a la derecha:
#  al ir hacia delante el suelo baja por la imagen y al ir a la derecha se
#  va hacia la izquierda, como mirando por un agujero en el suelo. En el
#  marco del casco el morro es -Z (la cabina esta en z -14) y la derecha +X.
#
#  Y como un monitor viejo: la imagen pasa por shaders/tele_vieja.gdshader
#  (barrido, grano, temblor y algun tiron) en un segundo viewport.
# ============================================================

const CAMARA_MAX := Vector2i(640, 400)
const FOV := 62.0
# Hasta cuanto por delante se predice la toma (s): mas alla la deriva
# cambia antes de llegar y la marca solo distrae.
const PREDICE_MAX := 12.0
# Por debajo de esto bajando (m/s) no se predice: va casi en vuelo
# estacionario y la marca se iria al infinito.
const BAJA_MIN := 0.4
# EL FOCO VENTRAL: va con la camara y mira a donde ella. Se enciende
# mientras se ve la pagina CAMARA y la nave va por debajo de FOCO_ALTURA
# (mas arriba no llega al suelo y solo gasta), y se apaga y enciende con un
# fundido corto, como una lampara de verdad. Sin sombras: debajo solo esta
# el suelo y la camara mira desde el mismo sitio.
const FOCO_ALTURA := 200.0
const FOCO_ENERGIA := 9.0
const FOCO_ALCANCE := 240.0
const FOCO_ANGULO := 48.0
const FOCO_FUNDIDO := 4.0
const TELE_VIEJA := preload("res://shaders/tele_vieja.gdshader")

var _vp: SubViewport = null
# La imagen con el filtro de tele vieja: es la que se pinta.
var _tele: SubViewport = null
var _tele_lienzo: ColorRect = null
var _cam: Camera3D = null
var _remoto: RemoteTransform3D = null
var _pedida_ms := -100000
var activa := false
var _foco: SpotLight3D = null
# Sobre el suelo (m): la da la pagina CAMARA al pedir la imagen.
var _altura := INF

# Velocidad del punto de la camara, suavizada, en el marco de la nave:
# x a la derecha, y arriba, -z al morro (m/s).
var vel_local := Vector3.ZERO
var _pos_antes := Vector3.INF


# Se monta antes de entrar en el arbol (monta() ya coloca el objetivo).
func _init() -> void:
	name = "CamaraAterrizaje"
	_vp = SubViewport.new()
	_vp.name = "Imagen"
	_vp.size = Vector2i(480, 300)
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_vp)
	_cam = Camera3D.new()
	_cam.fov = FOV
	_cam.near = 0.1
	_cam.far = 5000.0
	_vp.add_child(_cam)
	_foco = SpotLight3D.new()
	_foco.name = "Foco"
	_foco.light_color = Color(1.0, 0.96, 0.88)
	_foco.light_energy = 0.0
	_foco.spot_range = FOCO_ALCANCE
	_foco.spot_angle = FOCO_ANGULO
	_foco.spot_attenuation = 0.6
	_foco.shadow_enabled = false
	_foco.visible = false
	_cam.add_child(_foco)
	_tele = SubViewport.new()
	_tele.name = "Tele"
	_tele.size = _vp.size
	_tele.disable_3d = true
	_tele.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_tele)
	_tele_lienzo = ColorRect.new()
	_tele_lienzo.size = Vector2(_vp.size)
	var mat := ShaderMaterial.new()
	mat.shader = TELE_VIEJA
	mat.set_shader_parameter("imagen", _vp.get_texture())
	_tele_lienzo.material = mat
	_tele.add_child(_tele_lienzo)
	_remoto = RemoteTransform3D.new()
	_remoto.name = "Objetivo"
	# El casco va escalado (MODELOS.escala_de): la camara no.
	_remoto.update_scale = false
	add_child(_remoto)


func _ready() -> void:
	add_to_group("camara_aterrizaje")
	_remoto.remote_path = _remoto.get_path_to(_cam)


# `modelo`: el casco. La camara va bajo su punto mas bajo, en el centro de
# la planta: por debajo de todo, nada del casco le tapa la vista.
func monta(modelo: Node3D) -> void:
	var caja := AABB()
	var hay := false
	# Todo en el marco del casco (sin pasar por el mundo: puede no estar
	# aun en el arbol).
	var a_local := (transform if get_parent() == modelo else Transform3D.IDENTITY).affine_inverse()
	for n in modelo.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.visible:
			continue
		var xf := mi.transform
		var p := mi.get_parent()
		while p != modelo and p is Node3D:
			xf = (p as Node3D).transform * xf
			p = p.get_parent()
		var c: AABB = (a_local * xf) * mi.get_aabb()
		caja = c if not hay else caja.merge(c)
		hay = true
	var centro := caja.get_center() if hay else Vector3.ZERO
	var abajo := caja.position.y - 0.05 if hay else -1.0
	# Mirando hacia -Y de la nave, con el morro (-Z) arriba en la imagen y
	# la derecha del piloto (+X) a la derecha.
	var b := Basis(Vector3(1.0, 0.0, 0.0), Vector3(0.0, 0.0, -1.0), Vector3(0.0, 1.0, 0.0))
	_remoto.transform = Transform3D(b, Vector3(centro.x, abajo, centro.z))


## La pide la pagina CAMARA cada vez que se dibuja (con el tamaño en que la pinta).
func pide(tam: Vector2, altura: float = INF) -> void:
	_pedida_ms = Time.get_ticks_msec()
	_altura = altura
	var k := minf(1.0, minf(CAMARA_MAX.x / maxf(tam.x, 1.0), CAMARA_MAX.y / maxf(tam.y, 1.0)))
	var quiero := Vector2i(clampi(int(tam.x * k), 160, CAMARA_MAX.x), clampi(int(tam.y * k), 100, CAMARA_MAX.y))
	if _vp.size != quiero:
		_vp.size = quiero
		_tele.size = quiero
		_tele_lienzo.size = Vector2(quiero)


func textura() -> Texture2D:
	return _tele.get_texture() if _tele != null else null


## Donde tocara tierra si sigue asi (0..1 en la imagen), o un vector fuera
## de rango si no baja o no hay altura. `altura`: sobre el suelo (m).
func punto_de_toma(altura: float) -> Vector2:
	var baja := -vel_local.y
	if not activa or altura <= 0.5 or baja < BAJA_MIN:
		return Vector2(-1.0, -1.0)
	var t := minf(altura / baja, PREDICE_MAX)
	# Deriva en el plano de la nave, ya en el mundo; el suelo, `altura` abajo.
	var nave := global_transform.basis.orthonormalized()
	var deriva := nave * Vector3(vel_local.x, 0.0, vel_local.z) * t
	var suelo := _remoto.global_position + deriva - nave.y * altura
	if _cam.is_position_behind(suelo):
		return Vector2(-1.0, -1.0)
	return _cam.unproject_position(suelo) / Vector2(_vp.size)


func _physics_process(delta: float) -> void:
	activa = Time.get_ticks_msec() - _pedida_ms < 600 and is_inside_tree()
	_pon_foco(delta)
	if not activa:
		_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_tele.render_target_update_mode = SubViewport.UPDATE_DISABLED
		_pos_antes = Vector3.INF
		return
	_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_tele.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	var p := _remoto.global_position
	if _pos_antes != Vector3.INF and delta > 0.0:
		var v := (p - _pos_antes) / delta
		# El origen del mundo se recoloca de golpe (origen flotante): un
		# salto absurdo no es velocidad.
		if v.length() < 3000.0:
			var nave := global_transform.basis.orthonormalized()
			vel_local = vel_local.lerp(nave.inverse() * v, 1.0 - exp(-5.0 * delta))
	_pos_antes = p


func _pon_foco(delta: float) -> void:
	var quiero := FOCO_ENERGIA if activa and _altura < FOCO_ALTURA else 0.0
	_foco.light_energy = move_toward(_foco.light_energy, quiero, FOCO_ENERGIA * FOCO_FUNDIDO * delta)
	_foco.visible = _foco.light_energy > 0.01


## Encendido ahora (para el rotulo de la pagina y los bancos).
func foco_encendido() -> bool:
	return _foco != null and _foco.visible
