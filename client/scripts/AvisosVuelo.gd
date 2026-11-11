extends Node

# ============================================================
#  AVISOS DE VUELO DE LA IA DE LA NAVE
#
#  El aviso de proximidad al terreno, con la voz de a bordo: proyecta la
#  trayectoria unos segundos y, si atraviesa el suelo, avisa «Terreno»; si
#  el choque es inminente, «Suba». Ademas: descenso demasiado rapido, vuelo
#  rasante sostenido (un comentario, no un aviso) y fuerzas G excesivas.
#
#  Las frases van GRABADAS en el cliente (assets/sonidos/ia_avisos, las
#  graba client/tools/graba_avisos_ia.js con F5): un aviso de terreno no
#  puede esperar los 15-20 s que tarda F5 en sintetizar. Se dicen por
#  IANave.aviso_local, con su subtitulo, respetando el nivel que el piloto
#  haya elegido para la IA.
#
#  Todo se calcula en el cliente con la misma funcion de terreno que la
#  colision del servidor: no hace falta un mensaje nuevo.
# ============================================================

const PREDICCION_GAS := preload("res://scripts/PrediccionVuelo.gd")
const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

# Segundos de trayectoria que se miran, y margen sobre el suelo.
const HORIZONTES := [1.0, 2.0, 3.0, 4.5, 6.0]
const MARGEN := 12.0
const CHOQUE_SUBA := 2.5
const CHOQUE_TERRENO := 6.0
# Por debajo de esta velocidad no se avisa de terreno: es una maniobra de
# aproximacion o de aterrizaje, no un vuelo hacia una ladera.
const VEL_MINIMA := 45.0
const DESCENSO_MAX := 25.0
const RASANTE_ALT := 30.0
const RASANTE_VEL := 120.0
const RASANTE_SEG := 6.0
const ESTRES_AVISO := 0.75
# El aire (IFCS en la atmosfera, 20/10/2026): perdida (aviso), turbulencia y
# viento cruzado (comentarios). Rachas (m/s) sostenidas TURB_SEG segundos;
# viento de costado (m/s) despacio y cerca del suelo, aproximandose.
const PERDIDA_AVISO := 0.5
const TURB_RACHA := 2.6
const TURB_SEG := 4.0
const VIENTO_LADO := 9.0
const VIENTO_ALT := 150.0
const VIENTO_VEL := 45.0
# Tiempo minimo entre dos avisos del mismo tipo.
# Hielo en el casco y averias que tuercen la nave (20/10/2026, ifcs.js):
# hielo (comentario), hielo fuerte (aviso), el hielo que se va, y el empuje
# torcido de un motor roto o un lado tocado, sostenido TORCIDO_SEG segundos.
const HIELO_AVISO := 0.25
const HIELO_FUERTE := 0.6
const TORCIDO_AVISO := 2.0
const TORCIDO_SEG := 1.5
const ESPERA := {"sube": 5.0, "terreno": 9.0, "descenso": 14.0, "rasante": 180.0, "fuerzas_g": 90.0,
	"perdida": 8.0, "turbulencia": 240.0, "viento": 120.0,
	"hielo": 240.0, "hielo_fuerte": 60.0, "hielo_fuera": 120.0, "empuje_torcido": 240.0, "ala_tocada": 240.0}

var _nave: Node3D = null
var _pos_ant := Vector3.ZERO
var _vel := Vector3.ZERO
var _siguiente: Dictionary = {}
var _t_rasante := 0.0
var _t_turb := 0.0
var _t_torcido := 0.0
var _hubo_hielo := false
var _reloj := 0.0
# Para los bancos: el ultimo aviso dado y el tiempo al choque calculado.
var ultimo := ""
var tiempo_choque := -1.0


func configura(nave: Node3D) -> void:
	_nave = nave


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave) or delta <= 0.0:
		return
	_reloj += delta
	var pos := _nave.global_position
	if _pos_ant == Vector3.ZERO:
		_pos_ant = pos
	var v_inst := (pos - _pos_ant) / delta
	_pos_ant = pos
	if v_inst.length() > 3000.0:
		v_inst = _vel
	_vel = _vel.lerp(v_inst, clampf(delta * 5.0, 0.0, 1.0))

	tiempo_choque = -1.0
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	if planeta == null or not bool(_nave.get("is_in_atmosphere")) or bool(_nave.get("is_landed")) \
			or bool(_nave.get("landing_mode")) or bool(_nave.get("is_on_foot")):
		_t_rasante = 0.0
		return
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	# En un gaseoso no hay terreno: el unico suelo es el fondo de presion.
	var gas_fondo := -1.0
	if planeta.has_method("es_gaseoso") and planeta.es_gaseoso():
		gas_fondo = planeta.radio_gas(float(planeta.get("planet_radius"))) - PREDICCION_GAS.GAS_PROF_FONDO
	var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	var c := planeta.global_position
	var arriba := (pos - c).normalized()
	var vel := _vel.length()
	var v_vert := _vel.dot(arriba)
	var alt := float(_nave.get("altitude")) if _nave.get("altitude") != null else 9999.0

	# --- Terreno por delante ---
	if vel > Ajustes.f("aviso_terreno_vel", VEL_MINIMA):
		for t in HORIZONTES:
			var p: Vector3 = pos + _vel * float(t)
			var rel := p - c
			var suelo := gas_fondo if gas_fondo > 0.0 else PatchTerrain.surface_radius(rel.normalized(), radio, semilla, mar)
			if rel.length() - suelo < MARGEN:
				tiempo_choque = float(t)
				break
	if tiempo_choque > 0.0 and tiempo_choque <= CHOQUE_SUBA:
		_avisa("sube", true)
	elif tiempo_choque > 0.0 and tiempo_choque <= Ajustes.f("aviso_terreno_s", CHOQUE_TERRENO):
		_avisa("terreno", true)
	elif v_vert < -Ajustes.f("aviso_descenso", DESCENSO_MAX) and alt < 200.0:
		_avisa("descenso", true)

	# --- Rasante sostenido: un comentario, no un aviso ---
	if alt < Ajustes.f("aviso_rasante_alt", RASANTE_ALT) and vel > Ajustes.f("aviso_rasante_vel", RASANTE_VEL) and tiempo_choque < 0.0:
		_t_rasante += delta
		if _t_rasante > Ajustes.f("aviso_rasante_s", RASANTE_SEG):
			_avisa("rasante", false)
			_t_rasante = 0.0
	else:
		_t_rasante = 0.0

	# --- Fuerzas G ---
	var ifcs = _nave.get("ifcs_estado")
	if ifcs is Dictionary and float((ifcs as Dictionary).get("estres", 0.0)) > Ajustes.f("aviso_estres", ESTRES_AVISO):
		_avisa("fuerzas_g", false)

	# --- El aire: perdida, turbulencia, viento cruzado ---
	var t := _telemetria()
	var v_aire := float(t.get("vAire", 0.0))
	# La perdida ya NO se dice en voz alta (23/10/2026): el usuario la oia cada 8 s mientras duraba
	# ("las alas no son decorativas"...). Queda el aviso de la HUD (PÉRDIDA · BAJA EL MORRO).
	if float(t.get("rafaga", 0.0)) > Ajustes.f("aviso_turbulencia", TURB_RACHA) and v_aire > 30.0:
		_t_turb += delta
		if _t_turb > TURB_SEG:
			_avisa("turbulencia", false)
			_t_turb = 0.0
	else:
		_t_turb = 0.0
	if absf(float(t.get("vientoLat", 0.0))) > Ajustes.f("aviso_viento_lado", VIENTO_LADO) and alt < VIENTO_ALT \
			and vel < VIENTO_VEL and vel > 3.0:
		_avisa("viento", false)

	# --- Hielo en el casco ---
	var hielo := float(t.get("hielo", 0.0))
	if hielo > Ajustes.f("aviso_hielo_fuerte", HIELO_FUERTE):
		_avisa("hielo_fuerte", true)
		_hubo_hielo = true
	elif hielo > Ajustes.f("aviso_hielo", HIELO_AVISO):
		_avisa("hielo", false)
		_hubo_hielo = true
	elif hielo < 0.03 and _hubo_hielo:
		_hubo_hielo = false
		_avisa("hielo_fuera", false)

	# --- Averias que tuercen la nave: motor roto o un lado tocado ---
	var gui := absf(float(t.get("avGui", 0.0)))
	var ala := absf(float(t.get("avAla", 0.0)))
	if maxf(gui, ala) > Ajustes.f("aviso_empuje_torcido", TORCIDO_AVISO):
		_t_torcido += delta
		if _t_torcido > TORCIDO_SEG:
			_avisa("empuje_torcido" if gui >= ala else "ala_tocada", false)
			_t_torcido = 0.0
	else:
		_t_torcido = 0.0


# La telemetria del IFCS: la de la prediccion si vuela (cada fotograma), si no
# la del servidor.
func _telemetria() -> Dictionary:
	var p = _nave.get("prediccion")
	if p != null and bool(p.get("activa")) and p.get("t") is Dictionary and not (p.get("t") as Dictionary).is_empty():
		return p.get("t")
	var i = _nave.get("ifcs_estado")
	return i if i is Dictionary else {}


func _avisa(clave: String, urgente: bool) -> void:
	if _reloj < float(_siguiente.get(clave, 0.0)):
		return
	var ia := get_tree().get_first_node_in_group("ia_nave")
	if ia == null or not ia.has_method("aviso_local"):
		return
	_siguiente[clave] = _reloj + float(ESPERA.get(clave, 10.0))
	# Avisar de terreno tapa el «suba» y al reves: no se dicen los dos seguidos.
	if clave == "sube":
		_siguiente["terreno"] = _reloj + 4.0
	elif clave == "terreno":
		_siguiente["sube"] = maxf(float(_siguiente.get("sube", 0.0)), _reloj + 1.5)
	ultimo = clave
	ia.aviso_local(clave, urgente)
