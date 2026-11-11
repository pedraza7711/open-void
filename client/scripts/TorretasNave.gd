class_name TorretasNave
extends Node

# ============================================================
#  LAS TORRETAS DE LA LABORER, EN EL CASCO
#
#  Dos torretas (dorsal y ventral) que maneja la IA de a bordo en el
#  servidor (server/torretas.js). Aqui solo se dibujan: el glb sale de
#  naves/torretas/generar_torreta.py (Torreta_Base fija, Torreta_Giro que
#  gira, Torreta_Canones que cabecea, Boca_I/Boca_D en las puntas).
#
#  Hacia donde mira cada una llega en el s_world_state de cada nave
#  (`tor`: seis numeros, r/u/f de la dorsal y de la ventral, en ejes de la
#  nave), asi que las de los demas tambien se mueven. Entre fotos se
#  suaviza. La ventral se recoge en la panza posada o aterrizando: posada
#  hay 90 cm hasta el suelo.
#
#  Coordenadas: cuelgan del glb de la nave (FreelancerMesh), que tiene sus
#  propios ejes: x estribor, y arriba, -z proa. Un vector (r, u, f) de la
#  nave del servidor es (r, u, -f) aqui.
# ============================================================

const MODELO := "res://assets/naves/torreta_laborer.glb"
# Donde va cada una en el glb de la nave (Blender (x, y, z) -> glb (x, z, -y)).
# COPIA de MONTAJES en server/torretas.js (alli con la bajada de 3 m restada).
const MONTAJES := {
	"dorsal": {"pos": Vector3(0.0, 8.1, -3.6), "boca_abajo": false},
	"ventral": {"pos": Vector3(0.0, 0.95, 6.0), "boca_abajo": true},
}
const ORDEN := ["dorsal", "ventral"]
# Tamaño: el glb sale a 1 (2,3 m de anillo); en una nave de 38 m se queda corta.
const ESCALA := 1.3
# Cuanto se mete la ventral en la panza al recogerse (m) y a que ritmo. No
# mas: el suelo de la bodega esta 0,5 m por encima de la panza (SUELO_Z del
# generador) y la torreta asomaria dentro.
const RECOGE := 0.45
const RECOGE_VEL := 0.6
# Suavizado del giro entre fotos del servidor (1/s).
const SUAVE := 14.0

var _raiz: Node3D = null
var _t: Dictionary = {}          # id -> {raiz, giro, canones, bocas, objetivo: Vector3, actual: Vector3, recogida}
var _recoger := false
var _alterna := 0


## Monta las dos torretas en el glb de la nave. Devuelve si pudo.
func monta(glb_nave: Node3D) -> bool:
	if glb_nave == null or not ResourceLoader.exists(MODELO):
		return false
	var escena := load(MODELO) as PackedScene
	if escena == null:
		return false
	_raiz = glb_nave
	for id in ORDEN:
		var m: Dictionary = MONTAJES[id]
		var inst := escena.instantiate() as Node3D
		inst.name = "Torreta_" + str(id).capitalize()
		var b := Basis()
		if bool(m["boca_abajo"]):
			# Boca abajo girando sobre el eje de proa: arriba pasa a abajo y
			# estribor a babor.
			b = Basis(Vector3(0, 0, 1), PI)
		inst.transform = Transform3D(b.scaled(Vector3.ONE * ESCALA), m["pos"])
		glb_nave.add_child(inst)
		# El zocalo asienta la dorsal en el lomo, que cae en curva; la ventral
		# va a ras de la panza (y dentro asomaria al suelo de la bodega).
		var zocalo := inst.find_child("Torreta_Zocalo", true, false) as Node3D
		if zocalo != null and bool(m["boca_abajo"]):
			zocalo.visible = false
		var giro := inst.find_child("Torreta_Giro", true, false) as Node3D
		var canones := inst.find_child("Torreta_Canones", true, false) as Node3D
		var bocas: Array = []
		for n in ["Boca_I", "Boca_D"]:
			var bo := inst.find_child(n, true, false) as Node3D
			if bo != null:
				bocas.append(bo)
		_t[id] = {"raiz": inst, "giro": giro, "canones": canones, "bocas": bocas,
			"base_pos": m["pos"], "objetivo": Vector3(0, 0, -1), "actual": Vector3(0, 0, -1), "recogida": 0.0}
	return true


## Los datos de la nave en cada foto del servidor.
func actualiza(datos: Dictionary) -> void:
	_recoger = bool(datos.get("isLanded", false)) or bool(datos.get("landingMode", false))
	var tor = datos.get("tor", null)
	if not (tor is Array) or (tor as Array).size() < 6:
		return
	for i in ORDEN.size():
		var id: String = ORDEN[i]
		if not _t.has(id):
			continue
		var r := float(tor[i * 3])
		var u := float(tor[i * 3 + 1])
		var f := float(tor[i * 3 + 2])
		var v := Vector3(r, u, -f)
		if v.length() > 0.1:
			_t[id]["objetivo"] = v.normalized()


func _process(delta: float) -> void:
	for id in _t:
		var t: Dictionary = _t[id]
		var raiz: Node3D = t["raiz"]
		if not is_instance_valid(raiz):
			continue
		# Recogerse (solo la ventral): se mete en la panza, con los cañones a proa.
		if id == "ventral":
			var rec := move_toward(float(t["recogida"]), 1.0 if _recoger else 0.0, RECOGE_VEL * delta)
			t["recogida"] = rec
			# Hacia dentro del casco es +y del glb (la torreta va boca abajo).
			raiz.position = Vector3(t["base_pos"]) + Vector3(0, RECOGE * rec, 0)
			if rec > 0.0:
				t["objetivo"] = Vector3(0, 0, -1)
		# Interpolacion normalizada, no slerp: slerp construye un eje que, con
		# este Godot de doble precision, sale de largo 1,001 y suelta un error
		# por fotograma (se vio jugando: miles). Para suavizar entre fotos del
		# servidor (decimas de segundo, pocos grados) da lo mismo.
		var act: Vector3 = (t["actual"] as Vector3).normalized()
		var obj: Vector3 = (t["objetivo"] as Vector3).normalized()
		var k := clampf(SUAVE * delta, 0.0, 1.0)
		var mezcla := act.lerp(obj, k)
		act = mezcla.normalized() if mezcla.length() > 0.05 else obj
		t["actual"] = act
		# A los ejes de la propia torreta (la ventral va girada).
		var l: Vector3 = (raiz.transform.basis.orthonormalized().inverse() * act).normalized()
		var giro: Node3D = t["giro"]
		var canones: Node3D = t["canones"]
		if giro != null:
			giro.rotation = Vector3(0.0, atan2(-l.x, -l.z), 0.0)
		if canones != null:
			canones.rotation = Vector3(asin(clampf(l.y, -1.0, 1.0)), 0.0, 0.0)


## Donde sale un tiro de esa torreta: la punta de un cañon, uno y otro por turnos.
func boca(id: String) -> Vector3:
	if not _t.has(id):
		return Vector3.ZERO
	var bocas: Array = _t[id]["bocas"]
	if bocas.is_empty():
		return (_t[id]["raiz"] as Node3D).global_position
	_alterna += 1
	return (bocas[_alterna % bocas.size()] as Node3D).global_position


## Las torretas de una nave (o null).
static func de(nave: Node) -> TorretasNave:
	if nave == null or not is_instance_valid(nave):
		return null
	return nave.get_node_or_null("TorretasNave") as TorretasNave
