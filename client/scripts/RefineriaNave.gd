extends Node

# ============================================================
#  LA REFINERIA DE A BORDO: la maquina de la bodega
#
#  La monta Bodega.gd si la clase de nave la tiene (bodegas.json,
#  carga.refineria). Como todo el interior, en dos copias:
#   - la VISIBLE (`vista`): el cuerpo, la tolva con su conducto de cristal,
#     la compuerta corredera, la bandeja de rodillos, la pantalla, la
#     palanca, el boton rojo de purga, la luz de estado, el visor del horno,
#     las particulas y el sonido;
#   - la FISICA (`interior`): una caja de colision en la capa del interior
#     con la meta "refineria", para no atravesarla y para que CargaAPie sepa
#     que se la esta mirando, y dos mas pequeñas delante para la palanca y
#     el boton de purga (meta "refineria_control").
#
#  Lo que hace la maquina lo decide el servidor (server/refineria.js): aqui
#  solo se pinta NetworkManager.refineria_estado() y, cuando sale una caja,
#  Bodega.gd llama a `saca()` para que se vea salir por la compuerta.
#
#  EL PROCESO, A LA VISTA:
#   - al refinar, el mineral cae por el tramo de cristal del conducto a la
#     tolva (del color de cada mineral), con ruido de grava;
#   - TRITURADO (primer tramo de cada caja): golpes de prensa, los pistones
#     suben y bajan, la maquina tiembla, sale polvo por la tolva y, cerca,
#     tiembla tambien la camara;
#   - FUNDIDO: el visor pasa de naranja a blanco, saltan chispas y el aire
#     tiembla por el calor encima de la tolva;
#   - COLADO: chorro de vapor al abrirse la compuerta; la caja sale AL ROJO
#     y se enfria en la bandeja (el servidor no deja cogerla hasta entonces);
#   - si la caja hecha espera mucho, la maquina se recalienta: luz roja,
#     alarma, humo; el boton rojo la PURGA con una nube de vapor.
#
#  Coordenadas del interior. La maquina mira a +x (a proa): su compuerta
#  da a la bandeja, y la bandeja al pasillo de estiba de estribor.
# ============================================================

const CAPA_INTERIOR := 8
const SUELO := 0.08
const ALTO := 2.15
const SONIDO_ABRE := "res://assets/sonido/airlock_gate_open_#2-1790463114828.mp3"
const SONIDO_CIERRA := "res://assets/sonido/airlock_gate_close_#4-1790463222288.mp3"
const SEGUNDOS_SALIDA := 1.6
const MEZCLA := 22050.0
# Un golpe de prensa cada tanto mientras tritura.
const PERIODO_GOLPE := 0.8
# Tramos de cada caja (fraccion de su tiempo): triturado y fundido; el resto, colado.
const FIN_TRITURADO := 0.45
const FIN_FUNDIDO := 0.9
# Hasta donde se nota el temblor de la prensa en la camara.
const ALCANCE_TEMBLOR := 4.5
const COLORES_MINERAL := {
	"Feldespato": Color(0.78, 0.55, 0.28),
	"Corindón": Color(0.48, 0.52, 0.58),
	"Piroxeno": Color(0.58, 0.40, 0.74),
	"Agua Pesada": Color(0.62, 0.84, 0.98),
	"Salmuera": Color(0.92, 0.8, 0.86),
	"Cristal Abisal": Color(0.36, 0.78, 0.66),
	"Clatrato de Gas": Color(0.86, 0.56, 0.4),
}
const SHADER_CALOR := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D pantalla : hint_screen_texture, filter_linear_mipmap;
uniform float fuerza = 0.0;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
}
void fragment() {
	float borde = smoothstep(0.0, 0.3, UV.x) * smoothstep(1.0, 0.7, UV.x) * smoothstep(0.0, 0.6, UV.y) * smoothstep(1.0, 0.85, UV.y);
	vec2 d = vec2(sin(UV.y * 26.0 - TIME * 7.0 + UV.x * 6.0), cos(UV.y * 21.0 - TIME * 5.5)) * 0.006 * fuerza * borde;
	ALBEDO = texture(pantalla, SCREEN_UV + d).rgb;
	ALPHA = clamp(borde * fuerza * 4.0, 0.0, 1.0);
}
"""

var interior: Node3D = null
var vista: Node3D = null
var def: Dictionary = {}

var _raiz: Node3D
var _cuerpo: StaticBody3D
var _controles: Array = []      # los StaticBody3D de la palanca y la purga
var _compuerta: Node3D
var _rodillos: Array = []
var _pistones: Array = []       # [nodo, y de reposo]
var _pantalla: Label3D
var _lampara: MeshInstance3D
var _mat_lampara: StandardMaterial3D
var _luz: OmniLight3D
var _mat_horno: StandardMaterial3D
var _luz_horno: OmniLight3D
var _luz_visor: OmniLight3D
var _luz_cristal: OmniLight3D
var _palanca: Node3D
var _boton_purga: MeshInstance3D
var _mat_purga: StandardMaterial3D
var _polvo: CPUParticles3D
var _chispas: CPUParticles3D
var _vapor_boca: CPUParticles3D
var _vapor_purga: CPUParticles3D
var _humo: CPUParticles3D
var _calima: MeshInstance3D
var _mat_calima: ShaderMaterial
var _audio_abre: AudioStreamPlayer3D
var _audio_cierra: AudioStreamPlayer3D
var _zumbido: AudioStreamPlayer3D
var _gen: AudioStreamGeneratorPlayback = null

# La tolva y el conducto (para el mineral que cae).
var _boca_tolva := Vector3.ZERO
var _piedras: Array = []        # {nodo, v, fin}
var _por_caer: Array = []       # colores pendientes de soltar
var _soltar_cada := 0.05
var _soltar_t := 0.0

var _t := 0.0
var _abierta := 0.0          # 0 cerrada, 1 abierta
var _abrir_hasta := -1.0     # hasta cuando se queda abierta
var _rodando := 0.0          # los rodillos giran mientras sale una caja
var _palanca_ang := 0.35
var _palanca_forzada := -1.0 # hasta cuando se queda abajo tras tirar de ella
var _purga_hundida := 0.0
var _fase_golpe := 0.0
var _golpe_v := 0.0          # envolvente del golpe visible (0..1)
var _sacude := false
var _caliente_vista: Node3D = null
var _caliente_luz: OmniLight3D = null
var _caliente_vapor: CPUParticles3D = null
var _caliente_mats: Array = []

# Lo que suena, mezclado en un solo generador (no hay grabaciones de una
# refineria): lo pone _process y lo lee _rellena_audio.
var _a_motor := 0.0
var _a_triturar := 0.0
var _a_fundir := 0.0
var _a_grava := 0.0
var _a_siseo := 0.0
var _a_alarma := 0.0
var _a_golpe := 9.0          # segundos desde el ultimo golpe (en muestras)
var _a_clunk := 9.0
var _a_fase := 0.0
var _a_t := 0.0
var _a_lp := 0.0
var _a_lp2 := 0.0
var _a_crk := 0.0
var _silencio := 0.0
var _purga_max := 0.0

# Las medidas, de bodegas.json.
var _x0 := 0.9
var _x1 := 2.5
var _z0 := 0.85
var _z1 := 3.5
var _boca := Vector2(2.5, 2.15)
var _bandeja := [2.5, 3.66, 1.55, 2.75]


## Copia solo para mirar: la de la bodega del modelo EXTERIOR de la nave, la
## que se ve por la rampa desde fuera. Sin colision, y quieta (sin sonido)
## mientras no se ve -al entrar, el casco se oculta y manda la copia de dentro-.
var solo_vista := false
## En la nave de otro jugador: su estado no lo tenemos, se ve apagada.
var ajena := false
## Lo que tarda en asentarse la de otro jugador (fundidos de luz y calor):
## despues ya no se procesa.
const AJENA_ASENTADA_S := 3.0


func setup(p_interior: Node3D, p_vista: Node3D, p_def: Dictionary) -> void:
	interior = p_interior
	vista = p_vista if p_vista != null else p_interior
	def = p_def


func _ready() -> void:
	name = "RefineriaNave"
	var m: Array = def.get("maquina", [0.9, 2.5, 0.85, 3.5])
	_x0 = float(m[0]); _x1 = float(m[1]); _z0 = float(m[2]); _z1 = float(m[3])
	var b: Array = def.get("boca", [_x1, (_z0 + _z1) * 0.5])
	_boca = Vector2(float(b[0]), float(b[1]))
	_bandeja = def.get("bandeja", _bandeja)
	_raiz = Node3D.new()
	_raiz.name = "Refineria"
	vista.add_child(_raiz)
	_construye()
	_particulas()
	if not solo_vista:
		_fisica()
	_sonido()
	NetworkManager.refineria_cambio.connect(_al_cambio)


func _exit_tree() -> void:
	if NetworkManager.refineria_cambio.is_connected(_al_cambio):
		NetworkManager.refineria_cambio.disconnect(_al_cambio)
	_para_temblor()
	_enfria_del_todo()
	for n in [_raiz, _cuerpo] + _controles:
		if n != null and is_instance_valid(n):
			n.queue_free()


# ------------------------------------------------------------ construccion

func _mat(c: Color, metal := 0.6, rugosidad := 0.45) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rugosidad
	return m


func _brillo(c: Color, energia: float) -> StandardMaterial3D:
	var m := _mat(c, 0.0, 0.3)
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = energia
	return m


func _caja(padre: Node3D, desde: Vector3, hasta: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = (hasta - desde).abs()
	mi.mesh = bm
	mi.material_override = mat
	mi.position = (desde + hasta) * 0.5
	padre.add_child(mi)
	return mi


func _cilindro(padre: Node3D, radio: float, alto: float, pos: Vector3, mat: Material, lados := 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = radio
	cm.bottom_radius = radio
	cm.height = alto
	cm.radial_segments = lados
	mi.mesh = cm
	mi.material_override = mat
	mi.position = pos
	padre.add_child(mi)
	return mi


func _rotulo(texto: String, tam: int, pixel: float, pos: Vector3, rot_y: float, col: Color) -> Label3D:
	var l := Label3D.new()
	l.text = texto
	l.font_size = tam
	l.pixel_size = pixel
	l.outline_size = 0
	l.modulate = col
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.position = pos
	l.rotation.y = rot_y
	_raiz.add_child(l)
	return l


# Franjas amarillas y negras en diagonal, como las de cualquier maquina que aplasta.
func _franjas() -> StandardMaterial3D:
	var img := Image.create(64, 64, false, Image.FORMAT_RGB8)
	for y in 64:
		for x in 64:
			var negra := int(floor((x + y) / 16.0)) % 2 == 0
			img.set_pixel(x, y, Color(0.05, 0.05, 0.05) if negra else Color(0.92, 0.66, 0.08))
	var m := _mat(Color.WHITE, 0.2, 0.6)
	m.albedo_texture = ImageTexture.create_from_image(img)
	m.uv1_triplanar = true
	m.uv1_scale = Vector3(2.5, 2.5, 2.5)
	return m


func _construye() -> void:
	var gris := _mat(Color(0.33, 0.35, 0.38), 0.65, 0.42)
	var oscuro := _mat(Color(0.07, 0.075, 0.085), 0.6, 0.5)
	var amarillo := _mat(Color(0.92, 0.66, 0.08), 0.25, 0.45)
	var naranja := _mat(Color(0.78, 0.33, 0.07), 0.35, 0.5)
	var franjas := _franjas()
	var y0 := SUELO
	# Zocalo con franjas y cuerpo.
	_caja(_raiz, Vector3(_x0, y0, _z0), Vector3(_x1, y0 + 0.16, _z1), franjas)
	_caja(_raiz, Vector3(_x0 + 0.04, y0 + 0.16, _z0 + 0.04), Vector3(_x1 - 0.04, y0 + ALTO, _z1 - 0.04), gris)
	# Costillas verticales en el frente y en el lado del pasillo.
	for z in [_z0 + 0.06, _z1 - 0.06]:
		_caja(_raiz, Vector3(_x1 - 0.07, y0 + 0.16, z - 0.05), Vector3(_x1 + 0.01, y0 + ALTO, z + 0.05), oscuro)
	for x in [_x0 + 0.1, (_x0 + _x1) * 0.5, _x1 - 0.1]:
		_caja(_raiz, Vector3(x - 0.05, y0 + 0.16, _z0 - 0.01), Vector3(x + 0.05, y0 + ALTO, _z0 + 0.07), oscuro)
	# Remate de arriba.
	_caja(_raiz, Vector3(_x0, y0 + ALTO, _z0), Vector3(_x1, y0 + ALTO + 0.08, _z1), oscuro)
	# Tolva: el mineral en bruto entra por arriba desde la bodega de mineral.
	var tolva := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.radial_segments = 4
	cm.rings = 1
	cm.top_radius = 0.75
	cm.bottom_radius = 0.38
	cm.height = 0.6
	tolva.mesh = cm
	tolva.material_override = naranja
	tolva.rotation.y = PI / 4.0
	tolva.position = Vector3((_x0 + _x1) * 0.5, y0 + ALTO + 0.38, _z0 + (_z1 - _z0) * 0.62)
	_raiz.add_child(tolva)
	_boca_tolva = tolva.position
	# Conducto de la tolva hacia el techo de la bodega: el primer metro es de
	# cristal, con luz dentro, para ver bajar el mineral.
	var cristal := StandardMaterial3D.new()
	cristal.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	cristal.albedo_color = Color(0.7, 0.85, 0.95, 0.16)
	cristal.metallic = 0.1
	cristal.roughness = 0.05
	cristal.cull_mode = BaseMaterial3D.CULL_DISABLED
	_cilindro(_raiz, 0.2, 1.3, tolva.position + Vector3(0.0, 0.95, 0.0), cristal, 20)
	_cilindro(_raiz, 0.2, 1.1, tolva.position + Vector3(0.0, 2.15, 0.0), gris)
	for dy in [0.3, 1.6, 2.2, 2.7]:
		_cilindro(_raiz, 0.24, 0.06, tolva.position + Vector3(0.0, dy, 0.0), oscuro)
	# Cuatro varillas que sujetan el cristal.
	for k in 4:
		var a := PI / 4.0 + k * PI / 2.0
		_cilindro(_raiz, 0.012, 1.3, tolva.position + Vector3(cos(a) * 0.215, 0.95, sin(a) * 0.215), oscuro, 6)
	_luz_cristal = OmniLight3D.new()
	_luz_cristal.light_color = Color(1.0, 0.85, 0.6)
	_luz_cristal.light_energy = 0.0
	_luz_cristal.omni_range = 1.1
	_luz_cristal.position = tolva.position + Vector3(0.0, 1.0, 0.0)
	_raiz.add_child(_luz_cristal)
	# Pistones de la prensa en el lado del pasillo: suben y bajan al triturar.
	for x in [_x0 + 0.42, _x1 - 0.42]:
		var funda := _cilindro(_raiz, 0.085, 0.5, Vector3(x, y0 + 1.6, _z0 - 0.06), oscuro, 12)
		funda.name = "FundaPiston"
		var p := _cilindro(_raiz, 0.06, 1.2, Vector3(x, y0 + 1.15, _z0 - 0.06), _mat(Color(0.8, 0.82, 0.85), 0.9, 0.2), 12)
		_pistones.append([p, p.position.y])

	# Boca: marco amarillo, hueco negro y la compuerta corredera delante.
	var bz0 := _boca.y - 0.62
	var bz1 := _boca.y + 0.62
	var by1 := y0 + 1.1
	_caja(_raiz, Vector3(_x1 - 0.02, y0 + 0.02, bz0 - 0.1), Vector3(_x1 + 0.03, by1 + 0.1, bz0), amarillo)
	_caja(_raiz, Vector3(_x1 - 0.02, y0 + 0.02, bz1), Vector3(_x1 + 0.03, by1 + 0.1, bz1 + 0.1), amarillo)
	_caja(_raiz, Vector3(_x1 - 0.02, by1, bz0 - 0.1), Vector3(_x1 + 0.03, by1 + 0.1, bz1 + 0.1), amarillo)
	_caja(_raiz, Vector3(_x1 - 0.015, y0 + 0.02, bz0), Vector3(_x1 + 0.005, by1, bz1), _mat(Color(0.01, 0.01, 0.012), 0.0, 1.0))
	_compuerta = Node3D.new()
	_compuerta.name = "Compuerta"
	_raiz.add_child(_compuerta)
	var hoja := _caja(_compuerta, Vector3(_x1 + 0.03, y0 + 0.02, bz0 + 0.01), Vector3(_x1 + 0.07, by1, bz1 - 0.01), gris)
	hoja.name = "Hoja"
	for k in 5:
		var y := y0 + 0.12 + k * 0.2
		_caja(_compuerta, Vector3(_x1 + 0.07, y, bz0 + 0.05), Vector3(_x1 + 0.085, y + 0.03, bz1 - 0.05), oscuro)
	# Guias de la compuerta, hasta donde sube.
	for z in [bz0 - 0.03, bz1 + 0.03]:
		_caja(_raiz, Vector3(_x1 + 0.03, y0 + 0.02, z - 0.025), Vector3(_x1 + 0.09, y0 + 2.1, z + 0.025), oscuro)
	# Dentro, el resplandor del horno: se ve cuando la compuerta sube.
	_luz_horno = OmniLight3D.new()
	_luz_horno.light_color = Color(1.0, 0.45, 0.12)
	_luz_horno.omni_range = 2.2
	_luz_horno.light_energy = 0.0
	_luz_horno.position = Vector3(_x1 + 0.35, y0 + 0.6, _boca.y)
	_raiz.add_child(_luz_horno)

	# Visor del horno en el frente, a la otra banda de la boca.
	_mat_horno = _brillo(Color(1.0, 0.42, 0.08), 0.4)
	var vz := _z0 + 0.25
	_caja(_raiz, Vector3(_x1 - 0.01, y0 + 1.35, vz), Vector3(_x1 + 0.02, y0 + 1.5, vz + 0.36), oscuro)
	_caja(_raiz, Vector3(_x1 + 0.0, y0 + 1.38, vz + 0.03), Vector3(_x1 + 0.025, y0 + 1.47, vz + 0.33), _mat_horno)
	_luz_visor = OmniLight3D.new()
	_luz_visor.light_color = Color(1.0, 0.5, 0.15)
	_luz_visor.light_energy = 0.0
	_luz_visor.omni_range = 1.4
	_luz_visor.position = Vector3(_x1 + 0.2, y0 + 1.43, vz + 0.18)
	_raiz.add_child(_luz_visor)

	# Panel de control con pantalla, a la derecha de la boca.
	var pz := clampf(bz1 + 0.42, bz1 + 0.2, _z1 - 0.2)
	_caja(_raiz, Vector3(_x1 - 0.01, y0 + 1.2, pz - 0.3), Vector3(_x1 + 0.06, y0 + 1.75, pz + 0.3), oscuro)
	_caja(_raiz, Vector3(_x1 + 0.06, y0 + 1.27, pz - 0.25), Vector3(_x1 + 0.065, y0 + 1.68, pz + 0.25), _brillo(Color(0.02, 0.12, 0.08), 0.6))
	_pantalla = _rotulo("", 28, 0.0021, Vector3(_x1 + 0.07, y0 + 1.475, pz), PI / 2.0, Color(0.4, 1.0, 0.55))
	# El boton rojo de purga, con su aro de aviso, debajo de la pantalla.
	_caja(_raiz, Vector3(_x1 - 0.01, y0 + 0.9, pz - 0.13), Vector3(_x1 + 0.04, y0 + 1.16, pz + 0.13), franjas)
	_mat_purga = _brillo(Color(0.85, 0.08, 0.05), 0.5)
	_boton_purga = _cilindro(_raiz, 0.065, 0.06, Vector3(_x1 + 0.07, y0 + 1.03, pz), _mat_purga, 20)
	_boton_purga.rotation.z = -PI / 2.0
	var eje_purga := _cilindro(_raiz, 0.03, 0.05, Vector3(_x1 + 0.045, y0 + 1.03, pz), oscuro, 10)
	eje_purga.rotation.z = -PI / 2.0
	_rotulo("PURGA", 28, 0.0018, Vector3(_x1 + 0.045, y0 + 0.93, pz), PI / 2.0, Color(1.0, 0.85, 0.3))
	# La palanca de arranque, bajo el visor del horno.
	var lz := _z0 + 0.4
	_caja(_raiz, Vector3(_x1 - 0.01, y0 + 0.72, lz - 0.1), Vector3(_x1 + 0.05, y0 + 1.18, lz + 0.1), oscuro)
	_caja(_raiz, Vector3(_x1 + 0.05, y0 + 0.78, lz - 0.025), Vector3(_x1 + 0.055, y0 + 1.12, lz + 0.025), amarillo)
	_palanca = Node3D.new()
	_palanca.name = "Palanca"
	_palanca.position = Vector3(_x1 + 0.08, y0 + 0.95, lz)
	_raiz.add_child(_palanca)
	var eje_palanca := _cilindro(_palanca, 0.035, 0.08, Vector3.ZERO, oscuro, 12)
	eje_palanca.rotation.x = PI / 2.0
	_caja(_palanca, Vector3(-0.018, 0.0, -0.018), Vector3(0.018, 0.36, 0.018), _mat(Color(0.75, 0.77, 0.8), 0.9, 0.25))
	var pomo := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.045
	sm.height = 0.09
	pomo.mesh = sm
	pomo.material_override = _mat(Color(0.75, 0.12, 0.06), 0.2, 0.4)
	pomo.position = Vector3(0.0, 0.38, 0.0)
	_palanca.add_child(pomo)
	_palanca.rotation.z = _palanca_ang
	_rotulo("ARRANQUE", 28, 0.0016, Vector3(_x1 + 0.06, y0 + 0.66, lz), PI / 2.0, Color(1.0, 0.85, 0.3))
	# Rotulo en el costado del pasillo, encima de los pistones: es lo que se
	# ve al entrar por la rampa.
	var rotulo := _rotulo("⚙ REFINERÍA", 64, 0.004, Vector3((_x0 + _x1) * 0.5, y0 + 1.98, _z0 - 0.02), PI, Color(0.95, 0.7, 0.15))
	rotulo.outline_size = 8
	# Luz de trabajo sobre la bandeja: la bodega es oscura y la caja tiene
	# que verse salir.
	var foco := SpotLight3D.new()
	foco.light_color = Color(1.0, 0.92, 0.8)
	foco.light_energy = 2.2
	foco.spot_range = 4.5
	foco.spot_angle = 50.0
	foco.position = Vector3(_x1 + 0.45, y0 + 2.6, _boca.y)
	foco.rotation = Vector3(-PI / 2.0, 0.0, 0.0)
	_raiz.add_child(foco)
	var relleno := OmniLight3D.new()
	relleno.light_color = Color(0.85, 0.9, 1.0)
	relleno.light_energy = 0.7
	relleno.omni_range = 4.0
	relleno.position = Vector3(_x1 + 1.6, y0 + 2.2, (_z0 + _z1) * 0.5 - 0.6)
	_raiz.add_child(relleno)
	# La lampara del foco, colgada de un brazo.
	_caja(_raiz, Vector3(_x1 + 0.3, y0 + 2.62, _boca.y - 0.18), Vector3(_x1 + 0.6, y0 + 2.7, _boca.y + 0.18), oscuro)
	_caja(_raiz, Vector3(_x1 + 0.33, y0 + 2.6, _boca.y - 0.15), Vector3(_x1 + 0.57, y0 + 2.62, _boca.y + 0.15), _brillo(Color(1.0, 0.95, 0.85), 3.0))
	_caja(_raiz, Vector3(_x1 - 0.02, y0 + 2.66, _boca.y - 0.03), Vector3(_x1 + 0.3, y0 + 2.7, _boca.y + 0.03), oscuro)

	# Lampara de estado arriba, en la esquina del pasillo, y su luz.
	_mat_lampara = _brillo(Color(0.2, 1.0, 0.35), 2.0)
	_lampara = MeshInstance3D.new()
	var lm := SphereMesh.new()
	lm.radius = 0.07
	lm.height = 0.14
	_lampara.mesh = lm
	_lampara.material_override = _mat_lampara
	_lampara.position = Vector3(_x1 - 0.08, y0 + ALTO + 0.15, _z0 + 0.1)
	_raiz.add_child(_lampara)
	_luz = OmniLight3D.new()
	_luz.omni_range = 2.5
	_luz.light_energy = 0.6
	_luz.position = _lampara.position + Vector3(0.15, 0.0, -0.1)
	_raiz.add_child(_luz)

	# La bandeja de rodillos.
	var bx0 := float(_bandeja[0])
	var bx1 := float(_bandeja[1])
	var tz0 := float(_bandeja[2])
	var tz1 := float(_bandeja[3])
	_caja(_raiz, Vector3(bx0, 0.0, tz0 - 0.06), Vector3(bx1, y0 + 0.06, tz0), amarillo)
	_caja(_raiz, Vector3(bx0, 0.0, tz1), Vector3(bx1, y0 + 0.06, tz1 + 0.06), amarillo)
	_caja(_raiz, Vector3(bx1, 0.0, tz0 - 0.06), Vector3(bx1 + 0.06, y0 + 0.16, tz1 + 0.06), franjas)
	_caja(_raiz, Vector3(bx0, 0.0, tz0), Vector3(bx1, 0.01, tz1), oscuro)
	var rm := CylinderMesh.new()
	rm.top_radius = 0.035
	rm.bottom_radius = 0.035
	rm.height = tz1 - tz0 - 0.02
	rm.radial_segments = 12
	var cromo := _mat(Color(0.75, 0.77, 0.8), 0.9, 0.25)
	var x := bx0 + 0.07
	while x < bx1 - 0.03:
		var r := MeshInstance3D.new()
		r.mesh = rm
		r.material_override = cromo
		r.position = Vector3(x, y0 - 0.035, (tz0 + tz1) * 0.5)
		r.rotation.x = PI / 2.0
		_raiz.add_child(r)
		_rodillos.append(r)
		x += 0.11

	# El aire que tiembla sobre la tolva mientras funde.
	_mat_calima = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER_CALOR
	_mat_calima.shader = sh
	_mat_calima.set_shader_parameter("fuerza", 0.0)
	_calima = MeshInstance3D.new()
	_calima.name = "Calima"
	var qm := QuadMesh.new()
	qm.size = Vector2(1.3, 1.4)
	_calima.mesh = qm
	_calima.material_override = _mat_calima
	_calima.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_calima.position = _boca_tolva + Vector3(0.0, 0.9, 0.0)
	_calima.visible = false
	_raiz.add_child(_calima)


# Una mancha redonda de bordes suaves: el vapor, el polvo y el humo son
# nubes, no cuadrados.
static var _textura_bola: GradientTexture2D = null

static func _bola() -> GradientTexture2D:
	if _textura_bola == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		g.add_point(0.45, Color(1, 1, 1, 0.55))
		_textura_bola = GradientTexture2D.new()
		_textura_bola.gradient = g
		_textura_bola.fill = GradientTexture2D.FILL_RADIAL
		_textura_bola.fill_from = Vector2(0.5, 0.5)
		_textura_bola.fill_to = Vector2(1.0, 0.5)
		_textura_bola.width = 64
		_textura_bola.height = 64
	return _textura_bola


# Particulas: un material sin sombras con color por vertice.
func _mat_particula(c: Color, emite := 0.0, alfa := true) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = _bola()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if emite > 0.0 else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	m.vertex_color_use_as_albedo = true
	m.albedo_color = c
	if not alfa:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.roughness = 1.0
	if emite > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emite
	return m


func _emisor(nombre: String, pos: Vector3, cantidad: int, vida: float, tam: float, mat: Material) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.name = nombre
	p.position = pos
	p.amount = cantidad
	p.lifetime = vida
	p.emitting = false
	p.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(tam, tam)
	q.material = mat
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_raiz.add_child(p)
	return p


func _desvanece(p: CPUParticles3D, c: Color) -> void:
	var g := Gradient.new()
	g.set_color(0, c)
	g.set_color(1, Color(c.r, c.g, c.b, 0.0))
	p.color_ramp = g


func _particulas() -> void:
	var y0 := SUELO
	# Polvo de la trituracion, por la boca de la tolva.
	_polvo = _emisor("Polvo", _boca_tolva + Vector3(0.0, 0.32, 0.0), 40, 1.6, 0.22, _mat_particula(Color(0.62, 0.58, 0.52, 0.55)))
	_polvo.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_polvo.emission_sphere_radius = 0.45
	_polvo.direction = Vector3.UP
	_polvo.spread = 60.0
	_polvo.gravity = Vector3(0.0, -0.15, 0.0)
	_polvo.initial_velocity_min = 0.15
	_polvo.initial_velocity_max = 0.45
	_polvo.scale_amount_min = 0.6
	_polvo.scale_amount_max = 1.8
	_desvanece(_polvo, Color(0.62, 0.58, 0.52, 0.5))
	# Chispas del fundido: saltan de la tolva y caen.
	_chispas = _emisor("Chispas", _boca_tolva + Vector3(0.0, 0.25, 0.0), 30, 0.9, 0.03, _mat_particula(Color(1.0, 0.65, 0.2), 6.0, false))
	_chispas.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_chispas.emission_sphere_radius = 0.3
	_chispas.direction = Vector3.UP
	_chispas.spread = 70.0
	_chispas.gravity = Vector3(0.0, -6.0, 0.0)
	_chispas.initial_velocity_min = 1.2
	_chispas.initial_velocity_max = 2.6
	_chispas.scale_amount_min = 0.5
	_chispas.scale_amount_max = 1.2
	# Vapor al abrirse la compuerta: un golpe hacia la bandeja.
	_vapor_boca = _emisor("VaporBoca", Vector3(_x1 + 0.1, y0 + 0.9, _boca.y), 36, 1.8, 0.35, _mat_particula(Color(0.92, 0.94, 0.96, 0.35)))
	_vapor_boca.one_shot = true
	_vapor_boca.explosiveness = 0.85
	_vapor_boca.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vapor_boca.emission_box_extents = Vector3(0.05, 0.25, 0.5)
	_vapor_boca.direction = Vector3(1.0, 0.6, 0.0)
	_vapor_boca.spread = 25.0
	_vapor_boca.gravity = Vector3(0.0, 0.5, 0.0)
	_vapor_boca.initial_velocity_min = 0.8
	_vapor_boca.initial_velocity_max = 1.8
	_vapor_boca.damping_min = 0.8
	_vapor_boca.damping_max = 1.4
	_vapor_boca.scale_amount_min = 0.8
	_vapor_boca.scale_amount_max = 2.6
	_desvanece(_vapor_boca, Color(0.92, 0.94, 0.96, 0.3))
	# La purga: vapor a chorro por las dos esquinas de arriba.
	_vapor_purga = _emisor("VaporPurga", Vector3((_x0 + _x1) * 0.5, y0 + ALTO + 0.12, (_z0 + _z1) * 0.5), 70, 2.2, 0.4,
		_mat_particula(Color(0.95, 0.96, 0.98, 0.55)))
	_vapor_purga.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_vapor_purga.emission_box_extents = Vector3((_x1 - _x0) * 0.45, 0.05, (_z1 - _z0) * 0.45)
	_vapor_purga.direction = Vector3.UP
	_vapor_purga.spread = 35.0
	_vapor_purga.gravity = Vector3(0.0, 0.3, 0.0)
	_vapor_purga.initial_velocity_min = 1.0
	_vapor_purga.initial_velocity_max = 2.4
	_vapor_purga.damping_min = 0.6
	_vapor_purga.damping_max = 1.2
	_vapor_purga.scale_amount_min = 1.0
	_vapor_purga.scale_amount_max = 3.0
	_desvanece(_vapor_purga, Color(0.95, 0.96, 0.98, 0.5))
	# Humo oscuro cuando se recalienta.
	_humo = _emisor("Humo", _boca_tolva + Vector3(0.0, 0.3, 0.0), 30, 2.6, 0.35, _mat_particula(Color(0.18, 0.17, 0.16, 0.55)))
	_humo.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	_humo.emission_sphere_radius = 0.35
	_humo.direction = Vector3.UP
	_humo.spread = 20.0
	_humo.gravity = Vector3(0.0, 0.35, 0.0)
	_humo.initial_velocity_min = 0.2
	_humo.initial_velocity_max = 0.5
	_humo.scale_amount_min = 1.0
	_humo.scale_amount_max = 2.6
	_desvanece(_humo, Color(0.18, 0.17, 0.16, 0.5))


func _caja_fisica(desde: Vector3, hasta: Vector3, control: String) -> StaticBody3D:
	var c := StaticBody3D.new()
	c.name = "Refineria_" + (control if control != "" else "Fisica")
	c.collision_layer = CAPA_INTERIOR
	c.collision_mask = 0
	c.set_meta("refineria", true)
	if control != "":
		c.set_meta("refineria_control", control)
	var cs := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = (hasta - desde).abs()
	cs.shape = box
	cs.position = (desde + hasta) * 0.5
	c.add_child(cs)
	interior.add_child(c)
	return c


func _fisica() -> void:
	_cuerpo = _caja_fisica(Vector3(_x0, SUELO, _z0), Vector3(_x1 + 0.1, SUELO + ALTO + 0.1, _z1), "")
	_cuerpo.name = "RefineriaFisica"
	# Los mandos sobresalen de la caja grande: el rayo de la mirada los toca antes.
	var bz1 := _boca.y + 0.62
	var pz := clampf(bz1 + 0.42, bz1 + 0.2, _z1 - 0.2)
	var lz := _z0 + 0.4
	_controles.append(_caja_fisica(Vector3(_x1 + 0.1, SUELO + 0.6, lz - 0.14), Vector3(_x1 + 0.3, SUELO + 1.4, lz + 0.14), "palanca"))
	_controles.append(_caja_fisica(Vector3(_x1 + 0.1, SUELO + 0.9, pz - 0.13), Vector3(_x1 + 0.22, SUELO + 1.16, pz + 0.13), "purga"))


# ------------------------------------------------------------ sonido

func _sonido() -> void:
	_audio_abre = _altavoz(SONIDO_ABRE, -10.0)
	_audio_cierra = _altavoz(SONIDO_CIERRA, -12.0)
	_zumbido = AudioStreamPlayer3D.new()
	_zumbido.name = "Zumbido"
	var g := AudioStreamGenerator.new()
	g.mix_rate = MEZCLA
	g.buffer_length = 0.12
	_zumbido.stream = g
	_zumbido.volume_db = -10.0
	_zumbido.unit_size = 3.0
	_zumbido.max_distance = 22.0
	_zumbido.position = Vector3((_x0 + _x1) * 0.5, SUELO + 1.0, (_z0 + _z1) * 0.5)
	_raiz.add_child(_zumbido)


func _altavoz(ruta: String, db: float) -> AudioStreamPlayer3D:
	var a := AudioStreamPlayer3D.new()
	if ResourceLoader.exists(ruta):
		a.stream = load(ruta)
	a.volume_db = db
	a.unit_size = 3.0
	a.max_distance = 25.0
	a.position = Vector3(_x1 + 0.2, SUELO + 0.8, _boca.y)
	_raiz.add_child(a)
	return a


# Todo lo que suena, en un solo generador: rumor del motor, golpes de la
# prensa, rugido del horno, grava al caer, siseo de vapor, la alarma de
# recalentado y el golpe seco de la palanca.
func _rellena_audio() -> void:
	if _gen == null:
		return
	var n := _gen.get_frames_available()
	var paso := 1.0 / MEZCLA
	for i in n:
		_a_t += paso
		_a_fase += paso
		_a_golpe += paso
		_a_clunk += paso
		var ruido := randf() * 2.0 - 1.0
		_a_lp += (ruido - _a_lp) * 0.04
		_a_lp2 += (_a_lp - _a_lp2) * 0.08
		var v := 0.0
		if _a_motor > 0.0:
			v += _a_motor * (0.2 * sin(TAU * 52.0 * _a_fase) + 0.1 * sin(TAU * 104.0 * _a_fase + 0.6) + 0.05 * ruido)
		if _a_triturar > 0.0 and _a_golpe < 0.6:
			var env := exp(-_a_golpe * 9.0)
			var cruje := exp(-_a_golpe * 26.0)
			v += _a_triturar * (env * 0.6 * sin(TAU * 38.0 * _a_golpe) + cruje * 0.45 * ruido)
		if _a_fundir > 0.0:
			v += _a_fundir * (1.6 * _a_lp2 + 0.25 * _a_lp * (0.6 + 0.4 * sin(TAU * 0.7 * _a_t)))
		if _a_grava > 0.0:
			if randf() < 0.004 * _a_grava:
				_a_crk = randf_range(0.35, 0.9)
			v += _a_grava * _a_crk * ruido
		_a_crk *= 0.992
		if _a_siseo > 0.0:
			v += _a_siseo * 0.35 * (ruido - _a_lp)
		if _a_alarma > 0.0 and fmod(_a_t, 1.0) < 0.28:
			v += _a_alarma * 0.14 * signf(sin(TAU * 880.0 * _a_t))
		if _a_clunk < 0.4:
			var e2 := exp(-_a_clunk * 22.0)
			v += e2 * (0.6 * sin(TAU * 72.0 * _a_clunk) + 0.35 * ruido)
		v = clampf(v, -1.0, 1.0)
		_gen.push_frame(Vector2(v, v) * 0.7)


# ------------------------------------------------------------ lo que dice el servidor

func _al_cambio(info: Dictionary) -> void:
	if ajena:
		return
	if bool(info.get("ok", false)):
		var entra: Dictionary = info.get("entra", {})
		var colores: Array = []
		for m in entra:
			var u := int(entra[m])
			for k in mini(40, maxi(4, u / 2)):
				colores.append(COLORES_MINERAL.get(m, Color(0.6, 0.55, 0.5)))
		if colores.is_empty() and int(info.get("hechas", 0)) > 0:
			for k in 12:
				colores.append(Color(0.6, 0.55, 0.5))
		colores.shuffle()
		colores = colores.slice(0, 48)
		echa_mineral(colores)
	elif info.has("ok") and not bool(info.get("ok", false)):
		# No habia que refinar: la palanca vuelve arriba.
		_palanca_forzada = minf(_palanca_forzada, _t + 0.25)
	if bool(info.get("purga", false)):
		_purga_hundida = 0.35
	elif info.has("purga"):
		_purga_hundida = 0.35


# El mineral que entra cae por el tramo de cristal a la tolva.
func echa_mineral(colores: Array) -> void:
	_por_caer.append_array(colores)
	_soltar_cada = clampf(3.0 / maxf(1.0, float(_por_caer.size())), 0.04, 0.15)


func _suelta_piedra(c: Color) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	var r := randf_range(0.04, 0.075)
	sm.radius = r
	sm.height = r * randf_range(1.2, 1.9)
	sm.radial_segments = 5
	sm.rings = 3
	mi.mesh = sm
	var mat := _mat(c * randf_range(0.8, 1.15), 0.15, 0.85)
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var a := randf() * TAU
	var d := randf() * 0.11
	mi.position = _boca_tolva + Vector3(cos(a) * d, 1.8 + randf() * 0.3, sin(a) * d)
	mi.rotation = Vector3(randf() * TAU, randf() * TAU, randf() * TAU)
	_raiz.add_child(mi)
	_piedras.append({"nodo": mi, "v": -randf_range(0.3, 1.0), "giro": Vector3(randf(), randf(), randf()) * 6.0})


func _mueve_piedras(delta: float) -> void:
	if not _por_caer.is_empty():
		_soltar_t -= delta
		while _soltar_t <= 0.0 and not _por_caer.is_empty():
			_suelta_piedra(_por_caer.pop_front())
			_soltar_t += _soltar_cada
	var fondo := _boca_tolva.y - 0.1
	var siguen: Array = []
	for p in _piedras:
		var n: MeshInstance3D = p["nodo"]
		if not is_instance_valid(n):
			continue
		# Cae por un conducto, rozando: no pasa de velocidad de tobogan.
		p["v"] = maxf(float(p["v"]) - 9.8 * delta, -2.2)
		n.position.y += float(p["v"]) * delta
		n.rotation += (p["giro"] as Vector3) * delta
		if n.position.y < fondo:
			n.queue_free()
			# Cada piedra que llega levanta un poco de polvo y suena.
			_a_grava = minf(1.0, _a_grava + 0.25)
			continue
		siguen.append(p)
	_piedras = siguen


# ------------------------------------------------------------ mandos (CargaAPie)

# La [E] sobre la palanca o la maquina: se ve bajar al momento, sin esperar
# al servidor; si no habia nada que refinar, vuelve a subir.
func tira_palanca() -> void:
	_palanca_forzada = _t + 1.2
	_a_clunk = 0.0
	_asegura_audio()


func pulsa_purga() -> void:
	_purga_hundida = 0.35
	_a_clunk = 0.0
	_asegura_audio()


# ¿Que mando es este collider? "palanca", "purga" o "" (la maquina).
static func control_de(col: Object) -> String:
	if col is Node and (col as Node).has_meta("refineria_control"):
		return str((col as Node).get_meta("refineria_control"))
	return ""


# ------------------------------------------------------------ cada fotograma

func _fase_de(st: Dictionary) -> String:
	var cola := int(st.get("cola", 0))
	if bool(st.get("recalentada", false)):
		return "recalentada"
	if float(st.get("purgaS", 0.0)) > 0.0:
		return "purga"
	if cola <= 0:
		return "parada"
	if bool(st.get("esperando", false)):
		return "esperando"
	var total := maxf(0.1, float(st.get("total", 12.0)))
	var p := 1.0 - float(st.get("restante", 0.0)) / total
	if p < FIN_TRITURADO:
		return "triturando"
	if p < FIN_FUNDIDO:
		return "fundiendo"
	return "colando"


# La fase para los demas (pantalla de carga, rotulos), en palabras.
static func nombre_fase(fase: String) -> String:
	return {"triturando": "Triturando", "fundiendo": "Fundiendo", "colando": "Colando",
		"esperando": "Bandeja llena", "recalentada": "Recalentada", "purga": "Purgando",
		"parada": "Parada"}.get(fase, fase)


func _barra(p: float, ancho := 10) -> String:
	var n := clampi(int(round(p * ancho)), 0, ancho)
	return "[" + "=".repeat(n) + "-".repeat(ancho - n) + "]"


func _process(delta: float) -> void:
	if solo_vista and not _raiz.is_visible_in_tree():
		if _zumbido.playing:
			_zumbido.stop()
			_gen = null
		_para_temblor()
		return
	_t += delta
	# La de otro jugador se ve apagada siempre (su estado no lo tenemos): en
	# cuanto se han asentado los fundidos no queda nada que mover, y con
	# muchas naves alrededor eran ~0,07 ms por nave y fotograma
	# (tests/arbitro_rendimiento_cliente.gd).
	if ajena and _t > AJENA_ASENTADA_S:
		set_process(false)
		return
	var st: Dictionary = {} if ajena else NetworkManager.refineria_estado()
	var cola := int(st.get("cola", 0))
	var bandeja := bool(st.get("bandeja", false))
	var fase := _fase_de(st)
	var total := maxf(0.1, float(st.get("total", 12.0)))
	var progreso := clampf(1.0 - float(st.get("restante", 0.0)) / total, 0.0, 1.0)
	var espera := float(st.get("esperaS", 0.0)) / maxf(1.0, float(st.get("recalentarS", 60.0)))
	var caliente := float(st.get("caliente", 0.0))
	var en_marcha := fase in ["triturando", "fundiendo", "colando"]

	_pinta_pantalla(st, fase, progreso, espera, caliente)
	_pinta_lampara(fase, bandeja, cola, espera)

	# Golpes de prensa (solo triturando): pistones, temblor y sonido.
	var tritura := fase == "triturando"
	if tritura:
		_fase_golpe += delta
		if _fase_golpe >= PERIODO_GOLPE:
			_fase_golpe -= PERIODO_GOLPE
			_a_golpe = 0.0
	_golpe_v = exp(-_fase_golpe * 7.0) if tritura else move_toward(_golpe_v, 0.0, delta * 3.0)
	for par in _pistones:
		var pn: Node3D = par[0]
		pn.position.y = float(par[1]) - 0.1 * _golpe_v
	_raiz.position = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)) * 0.004 * _golpe_v if tritura else Vector3.ZERO
	_polvo.emitting = tritura or _a_grava > 0.2
	_temblor(tritura)

	# El horno: el visor pasa de naranja a blanco al fundir; rojo oscuro si se recalienta.
	var visor := Color(1.0, 0.42, 0.08)
	var calor := 0.25
	match fase:
		"triturando":
			calor = 0.6
		"fundiendo":
			var k := clampf((progreso - FIN_TRITURADO) / (FIN_FUNDIDO - FIN_TRITURADO), 0.0, 1.0)
			visor = Color(1.0, 0.42, 0.08).lerp(Color(1.0, 0.93, 0.75), k)
			calor = 1.0 + 1.2 * k + 0.25 * sin(_t * 13.0)
		"colando":
			visor = Color(1.0, 0.95, 0.85)
			calor = 2.4
		"esperando":
			visor = Color(1.0, 0.42, 0.08).lerp(Color(1.0, 0.15, 0.05), clampf(espera, 0.0, 1.0))
			calor = 0.9 + 1.2 * espera + 0.3 * sin(_t * (4.0 + 8.0 * espera))
		"recalentada":
			visor = Color(1.0, 0.1, 0.04)
			calor = 2.0 + 0.8 * sin(_t * 9.0)
		"purga":
			visor = Color(1.0, 0.42, 0.08)
			calor = 0.5
	_mat_horno.emission = visor
	_mat_horno.albedo_color = visor
	_mat_horno.emission_energy_multiplier = lerpf(_mat_horno.emission_energy_multiplier, calor * 2.2, clampf(delta * 6.0, 0.0, 1.0))
	_luz_visor.light_color = visor
	_luz_visor.light_energy = lerpf(_luz_visor.light_energy, calor * 0.45, clampf(delta * 6.0, 0.0, 1.0))
	_chispas.emitting = fase == "fundiendo" or fase == "colando" or (fase == "esperando" and espera > 0.6)
	var calima := 0.0
	if fase == "fundiendo" or fase == "colando":
		calima = 1.0
	elif fase == "esperando":
		calima = clampf(espera, 0.0, 1.0)
	elif fase == "recalentada":
		calima = 1.3
	var f := lerpf(float(_mat_calima.get_shader_parameter("fuerza")), calima, clampf(delta * 2.0, 0.0, 1.0))
	_mat_calima.set_shader_parameter("fuerza", f)
	_calima.visible = f > 0.02
	_humo.emitting = fase == "recalentada" or (fase == "esperando" and espera > 0.75)
	_vapor_purga.emitting = fase == "purga"
	_luz_cristal.light_energy = lerpf(_luz_cristal.light_energy, 1.2 if (not _piedras.is_empty() or not _por_caer.is_empty() or en_marcha) else 0.15, clampf(delta * 4.0, 0.0, 1.0))

	# La palanca: abajo con la maquina en marcha (o recien tirada).
	var abajo := cola > 0 or _t < _palanca_forzada
	var objetivo := -1.25 if abajo else 0.35
	_palanca_ang = move_toward(_palanca_ang, objetivo, delta * 6.0)
	_palanca.rotation.z = _palanca_ang
	# El boton de purga: se hunde al pulsarlo y parpadea si hace falta.
	_purga_hundida = maxf(0.0, _purga_hundida - delta)
	_boton_purga.position.x = _x1 + 0.07 - (0.025 if _purga_hundida > 0.0 else 0.0)
	_mat_purga.emission_energy_multiplier = (3.5 if fmod(_t, 0.5) < 0.25 else 0.6) if fase == "recalentada" else 0.5

	# Compuerta
	var quiere := 1.0 if _t < _abrir_hasta else 0.0
	var antes := _abierta
	_abierta = move_toward(_abierta, quiere, delta / 0.45)
	if antes <= 0.0 and _abierta > 0.0:
		if _audio_abre.stream != null:
			_audio_abre.play()
		_vapor_boca.restart()
		_vapor_boca.emitting = true
		_a_siseo = maxf(_a_siseo, 0.9)
	elif antes >= 1.0 and _abierta < 1.0 and _audio_cierra.stream != null:
		_audio_cierra.play()
	_compuerta.position.y = 0.98 * _ease(_abierta)
	_luz_horno.light_energy = 1.6 * _abierta

	# Rodillos
	if _rodando > 0.0:
		_rodando -= delta
		for r in _rodillos:
			(r as Node3D).rotate_object_local(Vector3.UP, -delta * 14.0)

	_mueve_piedras(delta)
	_caja_al_rojo(caliente, float(st.get("enfriadoS", 8.0)))

	# Sonido
	_a_motor = 1.0 if (en_marcha or fase == "esperando" or fase == "recalentada") else 0.0
	_a_triturar = 1.0 if tritura else 0.0
	_a_fundir = move_toward(_a_fundir, 1.0 if (fase == "fundiendo" or fase == "colando") else (0.5 if fase == "recalentada" else 0.0), delta * 1.5)
	_a_grava = maxf(0.0, _a_grava - delta * 1.2)
	var siseo_objetivo := 0.0
	if fase == "purga":
		siseo_objetivo = 1.0
	elif caliente > 0.0:
		siseo_objetivo = 0.35 * clampf(caliente / maxf(1.0, float(st.get("enfriadoS", 8.0))), 0.0, 1.0)
	_a_siseo = move_toward(_a_siseo, siseo_objetivo, delta * 0.8)
	_a_alarma = 1.0 if fase == "recalentada" else (0.5 if fase == "esperando" and espera > 0.75 else 0.0)
	var suena := _a_motor > 0.0 or _a_fundir > 0.01 or _a_grava > 0.0 or _a_siseo > 0.01 or _a_alarma > 0.0 \
		or _a_clunk < 0.4 or not _piedras.is_empty()
	if suena:
		_silencio = 0.0
		_asegura_audio()
		_rellena_audio()
	elif _zumbido.playing:
		_silencio += delta
		_rellena_audio()
		if _silencio > 0.6:
			_zumbido.stop()
			_gen = null


func _asegura_audio() -> void:
	if not _zumbido.playing:
		_zumbido.play()
		_gen = _zumbido.get_stream_playback() as AudioStreamGeneratorPlayback


func _pinta_pantalla(st: Dictionary, fase: String, progreso: float, espera: float, caliente: float) -> void:
	var cola := int(st.get("cola", 0))
	var t := ""
	match fase:
		"triturando", "fundiendo", "colando":
			t = tr("%s\n%s\n%d en cola · %d s") % [nombre_fase(fase).to_upper(), _barra(progreso), cola,
				int(ceil(float(st.get("restante", 0.0))))]
		"esperando":
			t = tr("BANDEJA LLENA\nretira la caja\nTEMP %s") % _barra(clampf(espera, 0.0, 1.0), 8)
			if espera > 0.6:
				t = tr("TEMPERATURA ALTA\nretira la caja\nTEMP %s") % _barra(clampf(espera, 0.0, 1.0), 8)
		"recalentada":
			t = "RECALENTADA\npulsa PURGA\n(botón rojo)" if fmod(_t, 1.0) < 0.7 else "RECALENTADA\n\n"
		"purga":
			var ps := float(st.get("purgaS", 0.0))
			_purga_max = maxf(_purga_max, ps)
			t = tr("PURGANDO\n%s\n%d s") % [_barra(1.0 - ps / maxf(0.1, _purga_max)), int(ceil(ps))]
		_:
			if caliente > 0.0:
				t = tr("CAJA AL ROJO\nenfriando\n%d s") % int(ceil(caliente))
			elif bool(st.get("bandeja", false)):
				t = "CAJA LISTA\nen la bandeja"
			else:
				var bruto := 0
				var hold: Dictionary = {}
				var mi = get_node_or_null("/root/Main")
				if mi != null and mi.get("ultimo_cargo_hold") is Dictionary:
					hold = mi.get("ultimo_cargo_hold")
				for v in hold.values():
					bruto += int(v)
				t = tr("LISTA\npalanca: refinar") + (tr("\n%d u en bruto") % bruto if bruto > 0 else "")
	if fase in ["triturando", "fundiendo", "colando"] and caliente > 0.0:
		t += tr("\ncaja al rojo %d s") % int(ceil(caliente))
	if fase != "purga":
		_purga_max = 0.0
	_pantalla.text = t
	_pantalla.modulate = Color(1.0, 0.35, 0.25) if fase == "recalentada" else (Color(1.0, 0.75, 0.3) if fase == "esperando" and espera > 0.6 else Color(0.4, 1.0, 0.55))


# Lampara: verde parada, ambar refinando, ambar parpadeando con caja en la
# bandeja, roja deprisa si se recalienta, blanca al purgar.
func _pinta_lampara(fase: String, bandeja: bool, cola: int, espera: float) -> void:
	var c := Color(0.2, 1.0, 0.35)
	var e := 2.0
	match fase:
		"recalentada":
			c = Color(1.0, 0.12, 0.08)
			e = 4.0 if fmod(_t, 0.3) < 0.15 else 0.3
		"purga":
			c = Color(0.85, 0.95, 1.0)
			e = 3.0
		"esperando":
			c = Color(1.0, 0.62, 0.1).lerp(Color(1.0, 0.2, 0.08), clampf(espera, 0.0, 1.0))
			var periodo := lerpf(0.8, 0.3, clampf(espera, 0.0, 1.0))
			e = 3.0 if fmod(_t, periodo) < periodo * 0.5 else 0.3
		"triturando", "fundiendo", "colando":
			c = Color(1.0, 0.55, 0.1)
			e = 2.5
		_:
			if bandeja and cola == 0:
				c = Color(1.0, 0.62, 0.1)
				e = 3.0 if fmod(_t, 0.8) < 0.4 else 0.3
	_mat_lampara.emission = c
	_mat_lampara.albedo_color = c
	_mat_lampara.emission_energy_multiplier = e
	_luz.light_color = c
	_luz.light_energy = 0.25 * e


# Cerca de la prensa, cada golpe se nota en la camara.
func _temblor(tritura: bool) -> void:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam == null or not tritura or _golpe_v < 0.03:
		_para_temblor()
		return
	var centro := _raiz.to_global(Vector3((_x0 + _x1) * 0.5, SUELO + 1.0, (_z0 + _z1) * 0.5))
	var d := cam.global_position.distance_to(centro)
	if d > ALCANCE_TEMBLOR:
		_para_temblor()
		return
	var a := 0.012 * _golpe_v * (1.0 - d / ALCANCE_TEMBLOR)
	cam.h_offset = randf_range(-a, a)
	cam.v_offset = randf_range(-a, a)
	_sacude = true


func _para_temblor() -> void:
	if not _sacude:
		return
	_sacude = false
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam != null:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


# ------------------------------------------------------------ la caja al rojo

# La caja de la bandeja, mientras el servidor la tenga caliente: brillo rojo
# encima de su material, una luz en el suelo y vapor, apagandose.
func _caja_al_rojo(caliente: float, enfriado: float) -> void:
	var vis := _vista_en_bandeja()
	if vis != _caliente_vista:
		_enfria_del_todo()
		if vis != null and caliente > 0.0:
			_calienta(vis)
	if _caliente_vista == null:
		return
	var k := clampf(caliente / maxf(0.5, enfriado), 0.0, 1.0)
	if k <= 0.0:
		_enfria_del_todo()
		return
	var c := Color(1.0, 0.18, 0.02).lerp(Color(1.0, 0.55, 0.15), k)
	for m in _caliente_mats:
		var mat := m as StandardMaterial3D
		mat.albedo_color = Color(c.r, c.g, c.b, 1.0) * (0.15 + 0.85 * k * k)
	if is_instance_valid(_caliente_luz):
		_caliente_luz.light_energy = 1.6 * k
		_caliente_luz.light_color = c
	if is_instance_valid(_caliente_vapor):
		_caliente_vapor.emitting = k > 0.08


func _vista_en_bandeja() -> Node3D:
	var bod := get_parent()
	if bod == null or not ("_cajas" in bod):
		return null
	var cajas: Dictionary = bod.get("_cajas")
	for c in NetworkManager.cajas_en_mi_bodega():
		if str((c.get("ubicacion", {}) as Dictionary).get("zona", "")) == "salida_refineria":
			var e = cajas.get(str(c.get("id", "")), null)
			if e is Dictionary and is_instance_valid(e.get("vista")):
				return e["vista"] as Node3D
	return null


func _calienta(vis: Node3D) -> void:
	_caliente_vista = vis
	_caliente_mats = []
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat.albedo_color = Color(1.0, 0.35, 0.05)
	_caliente_mats.append(mat)
	for g in vis.find_children("*", "MeshInstance3D", true, false):
		(g as MeshInstance3D).material_overlay = mat
	if vis is MeshInstance3D:
		(vis as MeshInstance3D).material_overlay = mat
	_caliente_luz = OmniLight3D.new()
	_caliente_luz.name = "AlRojo"
	_caliente_luz.omni_range = 1.6
	_caliente_luz.light_color = Color(1.0, 0.35, 0.05)
	_caliente_luz.position = Vector3(0.0, 0.5, 0.0)
	vis.add_child(_caliente_luz)
	_caliente_vapor = CPUParticles3D.new()
	_caliente_vapor.name = "VaporCaja"
	_caliente_vapor.amount = 10
	_caliente_vapor.lifetime = 1.6
	_caliente_vapor.local_coords = false
	var q := QuadMesh.new()
	q.size = Vector2(0.3, 0.3)
	q.material = _mat_particula(Color(0.92, 0.93, 0.95, 0.25))
	_caliente_vapor.mesh = q
	_caliente_vapor.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_caliente_vapor.emission_box_extents = Vector3(0.3, 0.02, 0.3)
	_caliente_vapor.position = Vector3(0.0, 0.62, 0.0)
	_caliente_vapor.direction = Vector3.UP
	_caliente_vapor.spread = 15.0
	_caliente_vapor.gravity = Vector3(0.0, 0.4, 0.0)
	_caliente_vapor.initial_velocity_min = 0.2
	_caliente_vapor.initial_velocity_max = 0.5
	_caliente_vapor.scale_amount_min = 0.8
	_caliente_vapor.scale_amount_max = 2.0
	_desvanece(_caliente_vapor, Color(0.92, 0.93, 0.95, 0.2))
	_caliente_vapor.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_caliente_vapor.emitting = true
	vis.add_child(_caliente_vapor)


func _enfria_del_todo() -> void:
	if _caliente_vista != null and is_instance_valid(_caliente_vista):
		for g in _caliente_vista.find_children("*", "MeshInstance3D", true, false):
			if (g as MeshInstance3D).material_overlay in _caliente_mats:
				(g as MeshInstance3D).material_overlay = null
		if _caliente_vista is MeshInstance3D:
			(_caliente_vista as MeshInstance3D).material_overlay = null
	for n in [_caliente_luz, _caliente_vapor]:
		if n != null and is_instance_valid(n):
			n.queue_free()
	_caliente_vista = null
	_caliente_luz = null
	_caliente_vapor = null
	_caliente_mats = []


# ¿Esta al rojo la caja de la bandeja? (para los bancos)
func caja_al_rojo() -> bool:
	return _caliente_vista != null and is_instance_valid(_caliente_vista) and not _caliente_mats.is_empty()


# Lo que se ve ahora, para los bancos: piedras en el aire, polvo, chispas...
func estado_visible() -> Dictionary:
	return {
		"piedras": _piedras.size() + _por_caer.size(),
		"polvo": _polvo.emitting, "chispas": _chispas.emitting, "calima": _calima.visible,
		"humo": _humo.emitting, "vapor_purga": _vapor_purga.emitting,
		"palanca_abajo": _palanca_ang < -0.6, "al_rojo": caja_al_rojo(),
		"sonando": _zumbido.playing, "fase": _fase_de(NetworkManager.refineria_estado()),
	}


static func _ease(v: float) -> float:
	return v * v * (3.0 - 2.0 * v)


# ------------------------------------------------------------ salida de una caja

# Donde empieza la caja: dentro de la maquina, a la altura de la boca.
func inicio_salida(destino: Transform3D) -> Transform3D:
	var t := destino
	t.origin.x = _x0 + (_x1 - _x0) * 0.35
	return t


# La caja `nodo` (copia visible) sale por la compuerta hasta `destino`. Devuelve
# cuanto dura, para que Bodega.gd no la mueva mientras tanto.
func saca(nodo: Node3D, destino: Transform3D) -> float:
	_abrir_hasta = _t + SEGUNDOS_SALIDA + 0.9
	_rodando = SEGUNDOS_SALIDA + 0.6
	nodo.transform = inicio_salida(destino)
	var tw := nodo.create_tween()
	tw.tween_interval(0.5)
	tw.tween_property(nodo, "transform", destino, SEGUNDOS_SALIDA).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	return 0.5 + SEGUNDOS_SALIDA
