extends Node

# ============================================================
#  LOS SISTEMAS DE A BORDO, A PIE (fase 3 del punto 21 del ROADMAP)
#
#  Las piezas y los cables de la Freelancer estan de verdad en el interior
#  (freelancer_sistemas.glb, que cuelga del modelo en NaveInterior.gd). Este
#  nodo vive con HangarInterior mientras el piloto esta a pie junto a su
#  nave y hace tres cosas:
#
#   - EL ESCANER [F8]: dentro, deja ver TODAS las piezas a traves de los
#     paneles (azul la que funciona, rojo la rota) y los cables rotos; lo
#     roto lleva ademas una etiqueta en su registro. Con el escaner puesto,
#     la pieza que se mira se ilumina y [E] da su ficha (o la repara, si esta
#     rota y se esta junto a su registro).
#   - EL REGISTRO: de pie junto al punto de acceso de una pieza rota (el
#     `acceso.punto` de su ficha), o junto a una linea cortada, [E] la
#     repara. El servidor comprueba el resto (a pie, posada, componentes
#     del taller) y la termina (server/sistemas_nave, c_sistema_repara).
#   - FUERA: las piezas de las gondolas, los pilones, el lomo y la panza se
#     reparan desde fuera, rodeando la nave posada, con el mismo escaner.
#   - DE VISITA en la nave de un compañero de escuadron: lo mismo sobre SU
#     estado (se pide con `nave`), con los componentes de quien repara.
#
#  Coordenadas: el plano viene en las del generador (X estribor, Y proa,
#  Z arriba). Del generador al .glb: (x, z, -y). Del .glb al marco donde se
#  trabaja, `_t`: dentro, NaveInterior.glb_a_interior(); fuera, el `a_nave`
#  de la clase sobre el pivote visual de la nave.
# ============================================================

const NAVE_INTERIOR := preload("res://scripts/NaveInterior.gd")
const CAPA_INTERIOR := 8

signal cambio

const TECLA_ESCANER := KEY_F8
# Cuanto hay que acercarse: en planta y en altura (los registros de techo y
# de suelo se alcanzan estirandose o agachandose).
const ALCANCE_REGISTRO := 1.4
const ALTO_REGISTRO := 2.6
const ALCANCE_LINEA := 1.2
# Fuera, el punto puede estar en el lomo o bajo la panza: se llega con la
# escalerilla del arcon, asi que cuenta la planta.
const ALCANCE_FUERA := 2.2
const ALTO_FUERA := 9.0
# Si se aleja mas que esto del sitio donde empezo, la reparacion se deja.
const ALEJA_CANCELA := 2.5

const HERRAMIENTA := {
	"escaner": "escáner", "soldador": "soldador de plasma", "empalmadora": "empalmadora de fibra",
	"kit_juntas": "kit de juntas", "llave": "llave de par",
}
const COMPONENTE := {
	"comp_placa": "placa", "comp_bobina": "bobina", "comp_inyector": "inyector",
	"comp_celda": "celda", "comp_filtro": "filtro",
}
const MOTIVO := {
	"no_a_pie": "Hay que estar a pie.",
	"en_vuelo": "Con la nave en vuelo no se abren los registros.",
	"lejos_de_la_nave": "Demasiado lejos de la nave.",
	"ya_reparando": "Ya hay una reparación en marcha.",
	"no_esta_rota": "Eso ya funciona.",
	"cancelada": "Reparación interrumpida.",
	"no_es_companero": "Solo se reparan las naves de tu escuadrón.",
	"se_fue": "Reparación interrumpida: has salido de la nave.",
}

var main: Node = null
var piloto: CharacterBody3D = null

var escaner := false
var _activo := false
var _fuera := false
var _marco: Node3D = null          # donde camina el piloto (fisica)
var _marco_vista: Node3D = null    # donde se dibuja (la copia que se ve)
var _t := Transform3D.IDENTITY     # del .glb al marco
var _mallas: Dictionary = {}       # "Pieza_x" / "Linea_n" -> MeshInstance3D de la vista
var _marcas: Node3D = null
var _mat_roto: StandardMaterial3D
var _mat_fuga: StandardMaterial3D
var _mat_ok: StandardMaterial3D
# Tocada pero entera (la que sale del taller al 80 %): ambar fijo, sin latir.
var _mat_gastada: StandardMaterial3D
var _mat_mira: StandardMaterial3D
# Con el escaner: la pieza bajo la mirada ({id, nombre, ...} o vacio).
var _mirada: Dictionary = {}
var _et_mirada: Label3D = null
var _resaltadas: Array[MeshInstance3D] = []
var _objetivo: Dictionary = {}     # {tipo, id, nombre, estado}
var _reparando: Dictionary = {}    # {trabajo, fin (s), donde}
var _aviso := ""
var _aviso_hasta := 0.0
var _pedido_plano := false
var _linea_antes := ""
var _t_busca := 0.0
# De visita: el id de la nave del compañero y su estado (el de la propia vive
# en MainManager). Se vuelve a pedir cada pocos segundos: sus cambios no llegan solos.
var _nave_ajena := ""
var _estado_ajeno: Dictionary = {}
var _t_pide := 0.0


func _ready() -> void:
	name = "SistemasNave"
	_mat_roto = _overlay(Color(1.0, 0.18, 0.12))
	_mat_fuga = _overlay(Color(1.0, 0.7, 0.1))
	_mat_ok = _overlay(Color(0.25, 0.75, 1.0))
	_mat_ok.albedo_color.a = 0.16
	_mat_gastada = _overlay(Color(1.0, 0.8, 0.35))
	_mat_gastada.albedo_color.a = 0.3
	_mat_mira = _overlay(Color(0.6, 1.0, 1.0))
	_mat_mira.albedo_color.a = 0.5
	_mat_mira.render_priority = 3
	NetworkManager.sistemas.connect(func(d: Dictionary):
		if _nave_ajena != "" and str(d.get("nave", "")) == _nave_ajena and d.get("estado") is Dictionary:
			_estado_ajeno = d["estado"]
		_refresca())
	NetworkManager.sistema_averia.connect(func(_d): _refresca())
	NetworkManager.sistema_reparando.connect(_al_reparando)
	NetworkManager.sistema_reparado.connect(_al_reparado)


func _overlay(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.no_depth_test = true
	m.albedo_color = Color(c.r, c.g, c.b, 0.45)
	m.render_priority = 2
	return m


# --- Donde se trabaja ---

## Dentro de la nave propia: `interior` es la copia fisica (NaveInterior),
## `vista` la que se ve; las dos con las coordenadas del interior.
func contexto_interior(interior: Node3D, vista: Node3D, clase: String, nave_ajena: String = "") -> void:
	_limpia()
	_nave_ajena = nave_ajena
	_estado_ajeno = {}
	if not NAVE_INTERIOR.es_integrado(clase) or interior == null:
		return
	_marco = interior
	_marco_vista = vista if vista != null else interior
	_t = NAVE_INTERIOR.glb_a_interior(clase)
	_fuera = false
	var s := _marco_vista.find_child("Sistemas", true, false)
	if s:
		for mi in s.find_children("*", "MeshInstance3D", true, false):
			_mallas[str(mi.name)] = mi
	_cajas_de_colision(interior)
	_empieza()


# Una caja por pieza en la copia fisica: el glb no se hornea (menudencias de
# mas para la fisica), pero contra el cuadro, las bombas o una bateria no se
# camina a traves. Las que quedan tras un registro o bajo el suelo no estorban.
func _cajas_de_colision(interior: Node3D) -> void:
	var s := interior.find_child("Sistemas", true, false)
	if s == null or s.has_meta("cajas"):
		return
	s.set_meta("cajas", true)
	var inv := interior.global_transform.affine_inverse()
	for mi in s.find_children("Pieza_*", "MeshInstance3D", true, false):
		var caja: AABB = (inv * (mi as MeshInstance3D).global_transform) * (mi as MeshInstance3D).get_aabb()
		var cuerpo := StaticBody3D.new()
		cuerpo.name = "Caja_" + str(mi.name)
		cuerpo.collision_layer = CAPA_INTERIOR
		cuerpo.collision_mask = 0
		var forma := CollisionShape3D.new()
		var b := BoxShape3D.new()
		b.size = caja.size
		forma.shape = b
		cuerpo.add_child(forma)
		cuerpo.position = caja.get_center()
		interior.add_child(cuerpo)


## Fuera, junto a la nave propia posada: el marco es su pivote visual.
func contexto_fuera(nave: Node3D) -> void:
	_limpia()
	_nave_ajena = ""
	if not is_instance_valid(nave):
		return
	var clase := str(nave.get("ship_model")) if nave.get("ship_model") != null else ""
	var pivote: Node3D = nave.get("visual_pivot")
	if not NAVE_INTERIOR.es_integrado(clase) or not is_instance_valid(pivote):
		return
	_marco = pivote
	_marco_vista = pivote
	_t = NAVE_INTERIOR.INTEGRADOS[clase]["a_nave"]
	_fuera = true
	_empieza()


func apaga() -> void:
	_limpia()


func _empieza() -> void:
	_activo = true
	_marcas = Node3D.new()
	_marcas.name = "MarcasSistemas"
	_marco_vista.add_child(_marcas)
	_pide_estado()
	_refresca()


func _pide_estado() -> void:
	var m := {"type": "c_sistemas_pide"}
	if _plano().is_empty() and not _pedido_plano:
		_pedido_plano = true
		m["plano"] = true
	if _nave_ajena != "":
		m["nave"] = _nave_ajena
	NetworkManager.send_json(m)


func _limpia() -> void:
	if not _reparando.is_empty():
		NetworkManager.send_json({"type": "c_sistema_repara_cancela"})
		_reparando = {}
	_quita_resaltado()
	if _marcas != null and is_instance_valid(_marcas):
		_marcas.queue_free()
	_marcas = null
	_mallas = {}
	_marco = null
	_marco_vista = null
	_activo = false
	_objetivo = {}
	_mirada = {}
	_et_mirada = null
	_aviso_hasta = 0.0


func _exit_tree() -> void:
	_limpia()


# --- Lo que dice el servidor ---

func _plano() -> Dictionary:
	return main.sistemas_plano if main != null else {}


func _estado() -> Dictionary:
	if _nave_ajena != "":
		return _estado_ajeno
	return main.sistemas_estado if main != null else {}


## Tocada pero rindiendo entera: la que deja el taller al 80 %. Se puede
## repasar a mano hasta el 100 %, pero no es una averia.
func _gastada(e: Dictionary) -> bool:
	return e.has("salud") and float(e.get("rend", 0.0)) >= 1.0


## Lo roto ahora: [{tipo, id, nombre, estado, punto (marco), linea_idx}]
func _rotos() -> Array:
	var out := []
	var plano := _plano()
	var est := _estado()
	if plano.is_empty() or est.is_empty():
		return out
	var piezas: Dictionary = est.get("piezas", {})
	for p in plano.get("piezas", []):
		var e: Dictionary = piezas.get(p["id"], {})
		if not e.has("salud"):
			continue
		var acc: Dictionary = p.get("acceso", {}) if p.get("acceso") is Dictionary else {}
		if not acc.has("punto"):
			continue
		var fuera_p := str(acc.get("desde", "")) == "exterior"
		if fuera_p != _fuera:
			continue
		out.append({"tipo": "pieza", "id": p["id"], "nombre": p["nombre"], "estado": "%d %%" % int(float(e["salud"]) * 100.0),
			"punto": _a_marco(acc["punto"]), "por": str(acc.get("por", "")), "gastada": _gastada(e)})
	var lineas: Dictionary = est.get("lineas", {})
	var todas: Array = plano.get("lineas", [])
	for i in todas.size():
		var l: Dictionary = todas[i]
		if not lineas.has(l["id"]):
			continue
		var pts: Array[Vector3] = []
		for q in l.get("recorrido", []):
			pts.append(_a_marco(q))
		out.append({"tipo": "linea", "id": l["id"], "nombre": _nombre_linea(l, plano), "estado": str(lineas[l["id"]]),
			"puntos": pts, "idx": i})
	return out


# Como nombreLinea() del servidor: el suyo, o "Red: origen → destino".
func _nombre_linea(l: Dictionary, plano: Dictionary) -> String:
	if l.has("nombre"):
		return str(l["nombre"])
	var nombres := {}
	for p in plano.get("piezas", []):
		nombres[p["id"]] = p["nombre"]
	var red: Dictionary = (plano.get("redes", {}) as Dictionary).get(str(l.get("red", "")), {})
	var a := str(l["a"]).split(".")[0]
	var b := str(l["b"]).split(".")[0]
	return tr("%s: %s → %s") % [str(red.get("nombre", l.get("red", ""))), str(nombres.get(a, a)), str(nombres.get(b, b))]


func _a_marco(g: Array) -> Vector3:
	return _t * Vector3(float(g[0]), float(g[2]), -float(g[1]))


func _refresca() -> void:
	if not _activo:
		return
	_muestra_comprado()
	_pinta_marcas()
	_busca_objetivo()


# El glb lleva las piezas y cables de todos los modulos y obras; se ve (y se
# choca con) solo lo que la nave tiene comprado (estado.modulos).
func _muestra_comprado() -> void:
	var plano := _plano()
	if plano.is_empty() or _mallas.is_empty():
		return
	var tiene: Array = _estado().get("modulos", [])
	for p in plano.get("piezas", []):
		if not p.has("requiereModulo"):
			continue
		var si := tiene.has(p["requiereModulo"])
		var mi: MeshInstance3D = _mallas.get("Pieza_" + str(p["id"]))
		if mi:
			mi.visible = si
		if is_instance_valid(_marco) and not _fuera:
			var caja := _marco.get_node_or_null("Caja_Pieza_" + str(p["id"])) as StaticBody3D
			if caja:
				caja.collision_layer = CAPA_INTERIOR if si else 0
	var lineas: Array = plano.get("lineas", [])
	for i in lineas.size():
		if not (lineas[i] as Dictionary).has("requiereModulo"):
			continue
		var ml: MeshInstance3D = _mallas.get("Linea_%d" % i)
		if ml:
			ml.visible = tiene.has(lineas[i]["requiereModulo"])


# --- El escaner ---

func _unhandled_input(event: InputEvent) -> void:
	if not _activo:
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == TECLA_ESCANER:
		escaner = not escaner
		_pinta_marcas()
		_avisa(tr("Escáner de circuitos %s") % ("encendido" if escaner else "apagado"), 2.0)
		get_viewport().set_input_as_handled()


func _pinta_marcas() -> void:
	_quita_resaltado()
	if _marcas == null or not is_instance_valid(_marcas):
		return
	for h in _marcas.get_children():
		h.queue_free()
	# Las marcas se acaban de borrar: la mirada se vuelve a buscar entera.
	_et_mirada = null
	_mirada = {}
	if not escaner:
		return
	# Todo lo que hay tras los paneles, en azul tenue: lo roto se repinta
	# en rojo justo debajo.
	for k in _mallas:
		if str(k).begins_with("Pieza_") and (_mallas[k] as MeshInstance3D).is_visible_in_tree():
			_resalta(_mallas[k], _mat_ok)
	for r in _rotos():
		var donde: Vector3
		if r["tipo"] == "pieza":
			donde = r["punto"]
			var mi: MeshInstance3D = _mallas.get("Pieza_" + str(r["id"]))
			if mi:
				_resalta(mi, _mat_gastada if r.get("gastada", false) else _mat_roto)
		else:
			var pts: Array[Vector3] = r["puntos"]
			donde = pts[pts.size() / 2] if not pts.is_empty() else Vector3.ZERO
			var ml: MeshInstance3D = _mallas.get("Linea_%d" % int(r["idx"]))
			if ml:
				_resalta(ml, _mat_fuga if r["estado"] == "fuga" else _mat_roto)
		var et := Label3D.new()
		et.text = ("◐ %s\n%s · gastada" if r.get("gastada", false) else "⚠ %s\n%s") % [r["nombre"], r["estado"]]
		et.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		et.no_depth_test = true
		et.fixed_size = true
		et.pixel_size = 0.0011
		et.font_size = 44
		et.outline_size = 12
		et.modulate = Color(1.0, 0.85, 0.45) if r.get("gastada", false) \
			else (Color(1.0, 0.75, 0.2) if r["estado"] == "fuga" else Color(1.0, 0.35, 0.3))
		et.position = donde
		_marcas.add_child(et)


func _resalta(mi: MeshInstance3D, m: Material) -> void:
	mi.material_overlay = m
	if not _resaltadas.has(mi):
		_resaltadas.append(mi)


func _quita_resaltado() -> void:
	for mi in _resaltadas:
		if is_instance_valid(mi):
			mi.material_overlay = null
	_resaltadas.clear()


# --- El registro mas cercano ---

func _process(delta: float) -> void:
	if not _activo or not is_instance_valid(piloto) or not is_instance_valid(_marco):
		return
	var a := 0.32 + 0.18 * sin(Time.get_ticks_msec() / 160.0)
	_mat_roto.albedo_color.a = a
	_mat_fuga.albedo_color.a = a
	if _nave_ajena != "":
		_t_pide -= delta
		if _t_pide <= 0.0:
			_t_pide = 3.0
			_pide_estado()
	_t_busca -= delta
	if _t_busca <= 0.0:
		_t_busca = 0.15
		_busca_objetivo()
		_busca_mirada()
	if not _reparando.is_empty():
		var p := _marco.to_local(piloto.global_position)
		if p.distance_to(_reparando["donde"]) > Ajustes.f("reparar_aleja", ALEJA_CANCELA):
			NetworkManager.send_json({"type": "c_sistema_repara_cancela"})
			_reparando = {}
			_avisa("Reparación interrumpida: se ha alejado del registro.", 3.0)
	var l := linea()
	if l != _linea_antes:
		_linea_antes = l
		cambio.emit()


func _busca_objetivo() -> void:
	if not _activo or not is_instance_valid(piloto) or not is_instance_valid(_marco):
		return
	var p := _marco.to_local(piloto.global_position)
	# El pecho, no los pies: los cables van a media altura o por el techo.
	var pecho := p + Vector3(0, 1.1, 0)
	var mejor := {}
	var mejor_d := INF
	var alcance := ALCANCE_FUERA if _fuera else ALCANCE_REGISTRO
	var alto := ALTO_FUERA if _fuera else ALTO_REGISTRO
	for r in _rotos():
		var d := INF
		if r["tipo"] == "pieza":
			var q: Vector3 = r["punto"]
			var plana := Vector2(q.x - p.x, q.z - p.z).length()
			if plana <= alcance and absf(q.y - p.y) <= alto:
				d = plana
		elif not _fuera:
			var pts: Array[Vector3] = r["puntos"]
			for i in range(pts.size() - 1):
				var c := Geometry3D.get_closest_point_to_segment(pecho, pts[i], pts[i + 1])
				d = minf(d, c.distance_to(pecho))
			if d > ALCANCE_LINEA:
				d = INF
		if d < mejor_d:
			mejor_d = d
			mejor = r
	var nuevo := {} if mejor.is_empty() else {"tipo": mejor["tipo"], "id": mejor["id"], "nombre": mejor["nombre"],
		"estado": mejor["estado"], "por": mejor.get("por", "")}
	_objetivo = nuevo


# --- Con el escaner: la pieza que se mira ---

const ALCANCE_MIRADA := 7.0

# El rayo del centro de la vista contra la caja de cada pieza visible (a
# traves de los paneles: el escaner no se para en la chapa).
func _busca_mirada() -> void:
	var nueva := {}
	var cam := get_viewport().get_camera_3d()
	if escaner and not _fuera and cam != null:
		var o := cam.global_position
		var fin := o - cam.global_transform.basis.z * ALCANCE_MIRADA
		var mejor_d := INF
		var mejor_id := ""
		for k in _mallas:
			if not str(k).begins_with("Pieza_"):
				continue
			var mi: MeshInstance3D = _mallas[k]
			if not is_instance_valid(mi) or not mi.is_visible_in_tree():
				continue
			var inv := mi.global_transform.affine_inverse()
			var hit = mi.get_aabb().intersects_segment(inv * o, inv * fin)
			if hit == null:
				continue
			var d := (mi.global_transform * (hit as Vector3)).distance_to(o)
			if d < mejor_d:
				mejor_d = d
				mejor_id = str(k).substr(6)
		if mejor_id != "":
			nueva = _ficha(mejor_id)
	if nueva.get("id", "") == _mirada.get("id", "") and nueva.get("estado", "") == _mirada.get("estado", ""):
		return
	var antes: MeshInstance3D = _mallas.get("Pieza_" + str(_mirada.get("id", "")))
	if antes and is_instance_valid(antes):
		var m_antes: Material = _mat_ok
		if bool(_mirada.get("rota", false)):
			m_antes = _mat_gastada if bool(_mirada.get("gastada", false)) else _mat_roto
		antes.material_overlay = m_antes if escaner else null
	_mirada = nueva
	if _et_mirada != null and is_instance_valid(_et_mirada):
		_et_mirada.queue_free()
	_et_mirada = null
	if nueva.is_empty():
		return
	var mi2: MeshInstance3D = _mallas.get("Pieza_" + str(nueva["id"]))
	if mi2:
		_resalta(mi2, _mat_mira)
		if _marcas != null and is_instance_valid(_marcas):
			var et := Label3D.new()
			et.text = tr("%s
%s · %s") % [nueva["nombre"], nueva["modelo"], nueva["estado"]]
			et.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			et.no_depth_test = true
			et.fixed_size = true
			et.pixel_size = 0.0009
			et.font_size = 40
			et.outline_size = 10
			et.render_priority = 4
			et.modulate = Color(1.0, 0.45, 0.4) if nueva["rota"] else Color(0.6, 0.95, 1.0)
			et.position = _marcas.to_local(mi2.global_transform * mi2.get_aabb().get_center()) + Vector3(0, 0.35, 0)
			_marcas.add_child(et)
			_et_mirada = et


# Lo que se cuenta de una pieza del plano: nombre, modelo, fabricante, estado.
func _ficha(id: String) -> Dictionary:
	var plano := _plano()
	var p: Dictionary = {}
	for q in plano.get("piezas", []):
		if str(q["id"]) == id:
			p = q
			break
	if p.is_empty():
		return {}
	var tipo: Dictionary = (plano.get("tipos", {}) as Dictionary).get(str(p.get("tipo", "")), {})
	var fab: Dictionary = (plano.get("fabricantes", {}) as Dictionary).get(str(tipo.get("fabricante", "")), {}) 		if (plano.get("fabricantes", {}) as Dictionary).get(str(tipo.get("fabricante", ""))) is Dictionary else {}
	var e: Dictionary = (_estado().get("piezas", {}) as Dictionary).get(id, {})
	var rota := e.has("salud")
	var acc: Dictionary = p.get("acceso", {}) if p.get("acceso") is Dictionary else {}
	return {"id": id, "nombre": str(p["nombre"]), "modelo": str(tipo.get("modelo", "")),
		"fabricante": str(fab.get("nombre", tipo.get("fabricante", ""))),
		"descripcion": str(tipo.get("descripcion", "")).get_slice(". ", 0).trim_suffix(".") + ".", "rota": rota,
		"gastada": _gastada(e),
		"estado": ("%d %%" % int(float(e["salud"]) * 100.0)) if rota else "OK",
		"por": str(acc.get("por", ""))}


# --- Lo que ve HangarInterior: el aviso y la [E] ---

func linea() -> String:
	if not _activo:
		return ""
	var ahora := Time.get_ticks_msec() / 1000.0
	if not _reparando.is_empty():
		var t: Dictionary = _reparando["trabajo"]
		return tr("🔧 Reparando %s con %s… %d s") % [t.get("nombre", ""), HERRAMIENTA.get(t.get("herramienta", ""), "herramienta"),
			maxi(0, int(ceil(float(_reparando["fin"]) - ahora)))]
	if ahora < _aviso_hasta:
		return _aviso
	if not _mirada.is_empty():
		if _mirada["rota"]:
			if str(_objetivo.get("id", "")) == _mirada["id"]:
				return tr("🔧 [E] Reparar %s · %s") % [_mirada["nombre"], _mirada["estado"]]
			if _mirada.get("gastada", false):
				return tr("◐ %s · %s · funciona, pero gastada · se repasa desde: %s") % [_mirada["nombre"], _mirada["estado"], _mirada["por"]]
			return tr("⚠ %s · %s · se repara desde: %s") % [_mirada["nombre"], _mirada["estado"], _mirada["por"]]
		return tr("📟 %s · %s · funciona · [E] ficha") % [_mirada["nombre"], _mirada["modelo"]]
	if not _objetivo.is_empty():
		var lugar := (" (" + str(_objetivo["por"]) + ")") if str(_objetivo.get("por", "")) != "" else ""
		return tr("🔧 [E] Reparar %s · %s%s") % [_objetivo["nombre"], _objetivo["estado"], lugar]
	return ""


## Cuando no hay nada mas que decir: cuantas averias hay y como verlas.
func resumen() -> String:
	if not _activo:
		return ""
	var n := 0
	for r in _rotos():
		if not r.get("gastada", false):
			n += 1
	if n == 0:
		return "📟 Escáner: sin averías · mire una pieza para ver su ficha · [F8] apagar" if escaner and not _fuera else ""
	if escaner:
		return tr("📟 Escáner: %d %s · acérquese a su registro · [F8] apagar") % [n, "avería" if n == 1 else "averías"]
	return tr("⚠ %d %s a bordo · [F8] escáner") % [n, "avería" if n == 1 else "averías"]


func interactua() -> bool:
	if not _activo or not _reparando.is_empty():
		return false
	# Con el escaner, manda lo que se mira: la ficha, o la reparacion si se
	# esta junto a su registro.
	if not _mirada.is_empty() and str(_objetivo.get("id", "")) != _mirada["id"]:
		if _mirada["rota"]:
			_avisa(tr("⚠ %s (%s): ábralo desde %s.") % [_mirada["nombre"], _mirada["estado"], _mirada["por"].to_lower()], 5.0)
		else:
			_avisa(tr("📟 %s · %s, de %s. %s") % [_mirada["nombre"], _mirada["modelo"], _mirada["fabricante"], _mirada["descripcion"]], 9.0)
		cambio.emit()
		return true
	if _objetivo.is_empty():
		return false
	var m := {"type": "c_sistema_repara"}
	m[str(_objetivo["tipo"])] = _objetivo["id"]
	if _nave_ajena != "":
		m["nave"] = _nave_ajena
	NetworkManager.send_json(m)
	return true


func _al_reparando(d: Dictionary) -> void:
	if not _activo:
		return
	if bool(d.get("ok", false)):
		var p := _marco.to_local(piloto.global_position) if is_instance_valid(piloto) and is_instance_valid(_marco) else Vector3.ZERO
		_reparando = {"trabajo": d.get("trabajo", {}), "fin": Time.get_ticks_msec() / 1000.0 + float(d.get("segundos", 0)), "donde": p}
		return
	_reparando = {}
	var motivo := str(d.get("motivo", ""))
	var txt := str(MOTIVO.get(motivo, "No se puede reparar."))
	if motivo == "faltan_componentes":
		var faltan: Dictionary = d.get("faltan", {}) if d.get("faltan") is Dictionary else {}
		var partes := []
		for c in faltan:
			partes.append("%d %s" % [int(faltan[c]), COMPONENTE.get(c, c)])
		txt = tr("Faltan componentes en el taller: ") + ", ".join(partes) + "."
	if motivo != "cancelada" or txt != "":
		_avisa("⚠ " + txt, 4.0)


func _al_reparado(d: Dictionary) -> void:
	var t: Dictionary = d.get("trabajo", {}) if d.get("trabajo") is Dictionary else {}
	if d.has("por"):
		# Un compañero ha reparado algo de la nave propia.
		_avisa(tr("✅ %s ha reparado %s") % [str(d["por"]), str(t.get("nombre", ""))], 4.0)
		_refresca()
		return
	_reparando = {}
	if _nave_ajena != "" and d.get("estado") is Dictionary:
		_estado_ajeno = d["estado"]
	_avisa(tr("✅ %s reparado") % str(t.get("nombre", "")), 4.0)
	_refresca()


func _avisa(txt: String, s: float) -> void:
	_aviso = txt
	_aviso_hasta = Time.get_ticks_msec() / 1000.0 + s
