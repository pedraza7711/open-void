extends Node3D
class_name CriaturaSilvestre

# ============================================================
#  CRIATURA SILVESTRE
#
#  Un bicho de bajo costo: cuerpo y cabeza de primitivas, cuatro patas
#  que se balancean con la distancia recorrida -no con el tiempo, para
#  que el paso no patine si el framerate varia-, deambulando cerca de
#  un punto ancla sobre la esfera del planeta.
#
#  Puramente decorativo, igual que las rocas y la vegetacion: no hay
#  colision, no interactua con el jugador, y cada cliente lo simula por
#  su cuenta. No hace falta que dos jugadores vean el mismo bicho en el
#  mismo sitio para que el planeta se sienta vivo.
#
#  La orientacion NO arrastra estado de un fotograma a otro -a
#  diferencia del piloto a pie, que si necesita transporte paralelo
#  porque su camara depende de un rumbo que el jugador gobierna con el
#  raton-. Aqui el frente sale, cada fotograma, de la propia geometria:
#  la componente tangencial del vector hacia el objetivo. Sin estado
#  que transportar, no hay deriva que corregir.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const VEL := 1.6              # unidades/seg caminando
const RADIO_DEAMBULO := 45.0  # unidades desde el ancla
const ALTO := 0.62            # separacion cuerpo-suelo
const PAUSA_MIN := 1.5
const PAUSA_MAX := 4.5
const ZANCADA := 2.6          # unidades por ciclo de pata
const AMPLITUD_PATA := 0.55   # radianes

var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0

var _ancla: Vector3 = Vector3.UP       # centro de deambulo, direccion unitaria
var _dir: Vector3 = Vector3.UP         # posicion actual, direccion unitaria
var _objetivo: Vector3 = Vector3.UP
var _caminando: bool = false
var _reloj_pausa: float = 0.0
var _dist_recorrida: float = 0.0
var _rng := RandomNumberGenerator.new()

var _cuerpo: MeshInstance3D
var _patas: Array[Node3D] = []
var _tinte := Color(0.42, 0.34, 0.22)


func _ready() -> void:
	_rng.randomize()
	_construir()
	_reloj_pausa = _rng.randf_range(PAUSA_MIN, PAUSA_MAX)


# Recoloca la criatura en un nuevo sitio -al aparecer o al re-anclarse
# porque el jugador se alejo demasiado del punto viejo.
func reanclar(nuevo_ancla: Vector3, p_radius: float, p_seed: float, p_sea: float,
		tinte: Color) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	sea_level = p_sea
	_ancla = nuevo_ancla.normalized()
	_dir = _ancla
	_objetivo = _ancla
	_caminando = false
	_reloj_pausa = _rng.randf_range(PAUSA_MIN, PAUSA_MAX)
	_tinte = tinte
	if _cuerpo:
		(_cuerpo.material_override as StandardMaterial3D).albedo_color = tinte
	_coloca_en_superficie()


func _construir() -> void:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = _tinte
	mat.roughness = 0.85

	_cuerpo = MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.28
	cm.height = 0.85
	_cuerpo.mesh = cm
	_cuerpo.rotation_degrees = Vector3(90, 0, 90)
	_cuerpo.position = Vector3(0, ALTO, 0)
	_cuerpo.material_override = mat
	add_child(_cuerpo)

	var cabeza := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.16
	sm.height = 0.32
	cabeza.mesh = sm
	cabeza.position = Vector3(0, ALTO + 0.06, 0.38)
	cabeza.material_override = mat
	add_child(cabeza)

	# Cuatro patas: cada una es un pivote a la altura de la cadera con un
	# cilindro colgando, asi que animar la pata es rotar el pivote.
	for x in [-0.22, 0.22]:
		for z in [-0.30, 0.30]:
			var pivote := Node3D.new()
			pivote.position = Vector3(x, ALTO, z)
			add_child(pivote)
			var pata := MeshInstance3D.new()
			var cyl := CylinderMesh.new()
			cyl.top_radius = 0.05
			cyl.bottom_radius = 0.04
			cyl.height = ALTO
			pata.mesh = cyl
			pata.position = Vector3(0, -ALTO * 0.5, 0)
			pata.material_override = mat
			pivote.add_child(pata)
			_patas.append(pivote)


func _physics_process(delta: float) -> void:
	if _caminando:
		var paso: float = (VEL * delta) / maxf(planet_radius, 1.0)
		var restante: float = _dir.angle_to(_objetivo)
		if restante <= paso:
			_dir = _objetivo
			_caminando = false
			_reloj_pausa = _rng.randf_range(PAUSA_MIN, PAUSA_MAX)
		else:
			_dir = _dir.slerp(_objetivo, paso / restante)
		_dist_recorrida += VEL * delta
	else:
		_reloj_pausa -= delta
		if _reloj_pausa <= 0.0:
			_elige_objetivo()

	_coloca_en_superficie()
	_anima_patas(delta)


func _elige_objetivo() -> void:
	# Punto al azar dentro del radio de deambulo, medido angularmente
	# desde el ancla -no desde la posicion actual-, para que el bicho no
	# se aleje sin limite en una caminata larga de pasos cortos.
	var eje := Vector3.UP if absf(_ancla.y) < 0.9 else Vector3.RIGHT
	var t := eje.cross(_ancla).normalized()
	var b := _ancla.cross(t)
	var ang := _rng.randf_range(0.0, RADIO_DEAMBULO) / maxf(planet_radius, 1.0)
	var giro := _rng.randf_range(0.0, TAU)
	var destino := (_ancla * cos(ang) + (t * cos(giro) + b * sin(giro)) * sin(ang)).normalized()
	_objetivo = destino
	_caminando = true


func _coloca_en_superficie() -> void:
	var r := PatchTerrain.surface_radius(_dir, planet_radius, terrain_seed, sea_level)
	var arriba := PatchTerrain.surface_normal(_dir, planet_radius, terrain_seed, sea_level)
	global_position = _dir * r

	# El frente es la componente tangencial de "hacia el objetivo": no
	# arrastra estado, asi que no hay deriva que corregir fotograma a
	# fotograma. Si esta quieto o ya llego, se mantiene la ultima base
	# calculada -no hace falta un frente cuando no hay hacia donde mirar.
	if _caminando:
		var hacia: Vector3 = _objetivo - _dir.dot(_objetivo) * _dir
		if hacia.length_squared() > 0.0001:
			var frente := (hacia - arriba * hacia.dot(arriba)).normalized()
			var derecha := frente.cross(arriba).normalized()
			global_basis = Basis(derecha, arriba, -frente)
			return
	# Sin objetivo activo, al menos mantener la vertical correcta.
	var arriba_actual := global_basis.y
	if arriba_actual.dot(arriba) < 0.999:
		var derecha2 := global_basis.x
		var frente2 := (derecha2.cross(arriba)).normalized() if derecha2.length_squared() > 0.0001 \
			else Vector3.RIGHT.cross(arriba).normalized()
		var derecha3 := arriba.cross(frente2).normalized()
		global_basis = Basis(derecha3, arriba, -frente2)


func _anima_patas(delta: float) -> void:
	var fase := (_dist_recorrida / ZANCADA) * TAU
	for i in range(_patas.size()):
		var signo := 1.0 if (i == 0 or i == 3) else -1.0
		var objetivo_ang: float = sin(fase) * AMPLITUD_PATA * signo if _caminando else 0.0
		_patas[i].rotation.x = lerpf(_patas[i].rotation.x, objetivo_ang, clampf(delta * 10.0, 0.0, 1.0))
