extends Node3D

# ============================================================
#  LINTERNA DEL PILOTO A PIE (tecla L)
#
#  Para cuevas, pecios, la noche del planeta y los pasillos sin luz.
#  La comparten los dos controladores a pie, igual que VistaTercera:
#  PilotoAPie (hangar de ciudad, a escala del hangar) y
#  PilotFPSController (superficie, estaciones, interiores), cada uno con
#  su escala.
#
#  La luz sale SIEMPRE del pecho del personaje, no de la camara: en
#  tercera persona la camara va detras, y colgada de ella la linterna le
#  alumbraba la espalda al propio piloto. Apunta adonde mira la camara
#  (al punto que hay delante de ella), asi que en primera y en tercera se
#  ilumina lo mismo.
#
#  A pie la L no despega (MainManager.toggle_landing ya lo prohibia), asi
#  que se reutiliza: L es "luz" en los dos sentidos.
# ============================================================

const ALCANCE := 28.0        # metros de modelo
const APERTURA := 32.0       # grados del cono
const ENERGIA := 6.0
const COLOR := Color(1.0, 0.94, 0.82)   # blanco calido de LED
# Un halo pequeño alrededor del piloto: sin el, el cono iluminaba la
# pared del fondo y dejaba los propios pies y las manos a oscuras.
const HALO_ALCANCE := 3.5
const HALO_ENERGIA := 0.35

# Encendida o no se recuerda al cambiar de controlador (bajar de la nave,
# entrar al hangar): es la misma linterna.
static var encendida_global: bool = false

var _foco: SpotLight3D
var _halo: OmniLight3D
var _clic: AudioStreamPlayer
var _cuerpo: Node3D = null
var _camara: Camera3D = null
var _escala: float = 1.0
var _altura_ojo: Callable


# Donde va, en metros de modelo y en ejes del CUERPO (-Z es delante):
# un palmo a la derecha, por debajo del ojo y por delante del pecho. Desde
# el ojo mismo las sombras quedarian escondidas justo detras de cada
# objeto y todo se veria plano; y por delante del pecho, el propio cuerpo
# no tapa el haz ni se ilumina por detras.
const MONTURA := Vector3(0.18, -0.3, -0.3)
# Dentro de una cueva (CuevasPlaneta.bajo_techo) va casi al ojo: con el palmo de separación, el borde de
# cada túnel echaba en la pared de las salas una media luna de sombra negra (bajo tierra no hay más luz
# que la rellene) y se leía como un agujero.
const MONTURA_CUEVA := Vector3(0.06, -0.1, -0.3)
const CUEVAS := preload("res://scripts/CuevasPlaneta.gd")
# Distancia del punto al que apunta, delante de la camara.
const PUNTERIA := 15.0
# Altura del ojo del avatar de otro jugador, en metros de modelo (la de
# PilotFPSController.default_head_y).
const OJO_REMOTO := 1.75


func monta(cuerpo: Node3D, camara: Camera3D, escala: float, altura_ojo: Callable) -> void:
	_cuerpo = cuerpo
	_camara = camara
	_escala = escala
	_altura_ojo = altura_ojo
	name = "Linterna"
	# Se coloca a mano cada fotograma (_process): ni la camara, que en
	# tercera persona esta detras, ni el cuerpo, que no cabecea.
	top_level = true
	process_priority = 100
	cuerpo.add_child(self)

	_foco = crea_foco(escala, true)
	add_child(_foco)

	_halo = OmniLight3D.new()
	_halo.light_color = COLOR
	_halo.light_energy = HALO_ENERGIA
	_halo.omni_range = HALO_ALCANCE * escala
	_halo.shadow_enabled = false
	add_child(_halo)

	_clic = AudioStreamPlayer.new()
	_clic.stream = _genera_clic()
	_clic.volume_db = -14.0
	add_child(_clic)

	_aplica(encendida_global)


# El haz, solo. Lo usa tambien ShipController para la linterna de los
# DEMAS jugadores (footLuz), asi que la de fuera y la propia son la misma.
static func crea_foco(escala: float, sombras: bool) -> SpotLight3D:
	var foco := SpotLight3D.new()
	foco.name = "Linterna"
	foco.light_color = COLOR
	foco.light_energy = ENERGIA
	foco.spot_range = ALCANCE * escala
	foco.spot_angle = APERTURA
	foco.spot_angle_attenuation = 0.6
	foco.spot_attenuation = 0.9
	foco.shadow_enabled = sombras
	foco.light_specular = 0.6
	return foco


# Donde va la linterna de otro jugador, en ejes de su avatar (frente -Z) y
# ya escalada: la misma montura que la propia, con el ojo a la altura del
# modelo de pie. `cabeceo` (rad, + mira arriba) inclina el haz.
static func xf_remoto(escala: float, cabeceo: float) -> Transform3D:
	var pos := Vector3(MONTURA.x, OJO_REMOTO + MONTURA.y, MONTURA.z) * escala
	return Transform3D(Basis(Vector3.RIGHT, cabeceo), pos)


func _process(_delta: float) -> void:
	if not is_instance_valid(_cuerpo) or not is_instance_valid(_camara):
		return
	var xf := _cuerpo.global_transform
	var ojo: float = _altura_ojo.call()
	var m := MONTURA.lerp(MONTURA_CUEVA, CUEVAS.bajo_techo)
	var origen := xf * (Vector3(m.x, ojo / _escala + m.y, m.z) * _escala)
	var mira := _camara.global_position - _camara.global_basis.z * PUNTERIA * _escala
	var dir := mira - origen
	if dir.length_squared() < 0.0001:
		dir = -_camara.global_basis.z
	var arriba := xf.basis.y.normalized()
	if absf(dir.normalized().dot(arriba)) > 0.99:
		arriba = _camara.global_basis.y
	global_transform = Transform3D(Basis.looking_at(dir, arriba), origen)


func _unhandled_input(evento: InputEvent) -> void:
	if not (evento is InputEventKey and evento.pressed and not evento.echo):
		return
	if evento.keycode != KEY_L:
		return
	# Sentado en la cabina (HangarInterior._sientate) el cuerpo deja de
	# escuchar el teclado: la linterna tampoco, y la L vuelve a ser el tren.
	if is_instance_valid(_cuerpo) and not _cuerpo.is_processing_unhandled_input():
		return
	# Escribiendo en el chat la L es una letra, no un interruptor.
	var foco := get_viewport().gui_get_focus_owner()
	if foco is LineEdit or foco is TextEdit:
		return
	get_viewport().set_input_as_handled()
	alterna()


func alterna() -> void:
	encendida_global = not encendida_global
	_aplica(encendida_global)
	if _clic and DisplayServer.get_name() != "headless":
		_clic.play()


func encendida() -> bool:
	return encendida_global


func _aplica(si: bool) -> void:
	if _foco:
		_foco.visible = si
	if _halo:
		_halo.visible = si


# Un "clic" de interruptor sintetizado: dos golpes secos y cortos. Asi no
# hace falta un archivo de sonido nuevo en el proyecto.
func _genera_clic() -> AudioStreamWAV:
	var mezcla := 22050
	var n := int(mezcla * 0.05)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	for i in n:
		var t := float(i) / mezcla
		var v := 0.0
		for golpe in [0.0, 0.018]:
			var dt: float = t - golpe
			if dt >= 0.0:
				v += sin(dt * TAU * 2400.0) * exp(-dt * 900.0)
		var s := int(clampf(v * 0.8, -1.0, 1.0) * 32767.0)
		datos.encode_s16(i * 2, s)
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = mezcla
	wav.data = datos
	return wav
