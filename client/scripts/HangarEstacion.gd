extends Node3D
## Bahia de aterrizaje de la estacion espacial.
##
## Al posarse una nave sobre la plataforma y quedarse quieta, la plataforma
## desciende al nivel de mantenimiento llevandose la nave. Al despegar, vuelve
## a subir.
##
## Modelo: res://assets/hangar_estacion.glb  (generado por build_hangar_estacion.py)
## Nodos que espera dentro del glTF:
##   Plataforma_Elevador  Node3D      -> lo que sube y baja (origen en su base)
##   Piston_Elevador      MeshInstance3D -> se escala en Y para acompanarla
##   Plataforma           StaticBody3D  -> colision, se convierte en AnimatableBody3D

signal plataforma_llego(arriba: bool)
signal nave_posada(nave: Node3D)
signal nave_despego(nave: Node3D)

const Z_ABAJO := 0.15      # cota de la base con la plataforma en el foso
const Z_ARRIBA := 7.25     # cota de la base enrasada con la cubierta

@export_group("Deteccion")
## Grupo al que deben pertenecer las naves para que la plataforma reaccione.
@export var grupo_naves: StringName = &"naves"
## Radio horizontal util de la plataforma. Fuera de el no cuenta como posada.
@export var radio_util: float = 6.0
## Margen vertical sobre la superficie dentro del que se considera posada.
@export var margen_vertical: float = 2.5
## Cuanto debe permanecer quieta la nave antes de que la plataforma baje.
@export var retardo_bajada: float = 1.5
## Desplazamiento maximo por segundo para considerar que esta quieta.
@export var umbral_reposo: float = 0.35

@export_group("Movimiento")
@export var duracion: float = 5.0
## Si esta activo, la plataforma vuelve a subir sola cuando la nave se va.
@export var sube_al_despegar: bool = true
## Empieza arriba (lista para recibir) o abajo.
@export var empieza_arriba: bool = true

var _plataforma: Node3D
var _piston: Node3D
var _cuerpo: AnimatableBody3D
var _tween: Tween
var _arriba := true
var _moviendo := false
var _pendiente := 0        # 0 nada, 1 subir, -1 bajar

var _nave: Node3D = null           # nave actualmente posada
var _pos_previa := Vector3.ZERO
var _quieta_desde := 0.0
var _z_anterior := 0.0


func _ready() -> void:
	_plataforma = _buscar("Plataforma_Elevador")
	_piston = _buscar("Piston_Elevador")
	if _plataforma == null:
		push_error("HangarEstacion: no encuentro 'Plataforma_Elevador' en el modelo.")
		set_process(false)
		return
	_preparar_cuerpo()
	_arriba = empieza_arriba
	_colocar(Z_ARRIBA if _arriba else Z_ABAJO)
	_z_anterior = _plataforma.position.y


## Busca un nodo por nombre en todo el arbol colgado de este.
func _buscar(nombre: String, desde: Node = null) -> Node3D:
	var raiz := desde if desde != null else self
	for hijo in raiz.get_children():
		if hijo.name == nombre and hijo is Node3D:
			return hijo
		var encontrado := _buscar(nombre, hijo)
		if encontrado != null:
			return encontrado
	return null


## El importador de glTF crea un StaticBody3D por el sufijo -colonly. Un cuerpo
## estatico no arrastra lo que tiene encima, asi que lo sustituimos por un
## AnimatableBody3D, que si lo hace.
func _preparar_cuerpo() -> void:
	var viejo: StaticBody3D = null
	for hijo in _plataforma.get_children():
		if hijo is StaticBody3D:
			viejo = hijo
			break
	if viejo == null:
		push_warning("HangarEstacion: la plataforma no trae colision; el jugador la atravesara.")
		return
	_cuerpo = AnimatableBody3D.new()
	_cuerpo.name = "PlataformaCuerpo"
	_cuerpo.sync_to_physics = true
	_cuerpo.transform = viejo.transform
	_plataforma.add_child(_cuerpo)
	for forma in viejo.get_children():
		viejo.remove_child(forma)
		_cuerpo.add_child(forma)
	viejo.queue_free()


func _colocar(z: float) -> void:
	_plataforma.position.y = z
	if _piston != null:
		_piston.scale.y = max(z, 0.01)


func _process(delta: float) -> void:
	_vigilar_nave(delta)
	_arrastrar_nave()


## Detecta por proximidad y reposo, no por colision: las naves del proyecto son
## Node3D y un Area3D no las veria.
func _vigilar_nave(delta: float) -> void:
	var candidata := _nave_sobre_plataforma()

	if candidata == null:
		if _nave != null:
			var se_fue := _nave
			_nave = null
			_quieta_desde = 0.0
			nave_despego.emit(se_fue)
			if sube_al_despegar:
				subir()   # _mover_a ya ignora la orden si sobra o la encola
		return

	if candidata != _nave:
		_nave = candidata
		_pos_previa = candidata.global_position
		_quieta_desde = 0.0
		nave_posada.emit(candidata)
		return

	var recorrido := candidata.global_position.distance_to(_pos_previa)
	_pos_previa = candidata.global_position
	if recorrido / max(delta, 0.0001) <= umbral_reposo:
		_quieta_desde += delta
		if _quieta_desde >= retardo_bajada and _arriba and not _moviendo:
			bajar()
	else:
		_quieta_desde = 0.0


func _nave_sobre_plataforma() -> Node3D:
	var superficie := _plataforma.global_position.y + 0.78   # canto de la plataforma
	for n in get_tree().get_nodes_in_group(grupo_naves):
		if not (n is Node3D):
			continue
		var nave := n as Node3D
		var local := to_local(nave.global_position)
		var alto := nave.global_position.y - superficie
		if Vector2(local.x, local.z).length() <= radio_util and alto >= -0.5 and alto <= margen_vertical:
			return nave
	return null


## La nave no es un cuerpo fisico, asi que no viaja sola: le aplicamos el mismo
## desplazamiento vertical que a la plataforma.
func _arrastrar_nave() -> void:
	var z := _plataforma.position.y
	var salto := z - _z_anterior
	_z_anterior = z
	if _nave != null and not is_zero_approx(salto):
		_nave.global_position.y += salto


func bajar() -> void:
	_mover_a(Z_ABAJO, false)


func subir() -> void:
	_mover_a(Z_ARRIBA, true)


func alternar() -> void:
	if _arriba: bajar()
	else: subir()


func _mover_a(destino: float, arriba: bool) -> void:
	# Si ya se esta moviendo, la peticion queda encolada: descartarla en
	# silencio dejaba la plataforma abajo cuando la nave despegaba antes de
	# que terminase la bajada.
	if _moviendo:
		_pendiente = 1 if arriba else -1
		return
	if is_equal_approx(_plataforma.position.y, destino):
		_arriba = arriba
		return
	_moviendo = true
	if _tween != null and _tween.is_valid():
		_tween.kill()
	var recorrido: float = absf(destino - _plataforma.position.y)
	var seg: float = duracion * (recorrido / absf(Z_ARRIBA - Z_ABAJO))
	_tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	_tween.tween_property(_plataforma, "position:y", destino, seg)
	if _piston != null:
		_tween.parallel().tween_property(_piston, "scale:y", max(destino, 0.01), seg)
	await _tween.finished
	_arriba = arriba
	_moviendo = false
	plataforma_llego.emit(arriba)
	if _pendiente != 0:
		var quiere_arriba := _pendiente == 1
		_pendiente = 0
		if quiere_arriba != arriba:
			_mover_a(Z_ARRIBA if quiere_arriba else Z_ABAJO, quiere_arriba)
