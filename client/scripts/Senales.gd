extends Node
## LAS SEÑALES DE LOS HITOS (23/10/2026): lo que invita a desviarse.
##
## Los hitos que monta HitosPlaneta.gd (server/hitos.js) emiten una señal (`f`: metal, termica, energia,
## socorro, mineral, bio, desconocida) que se capta hasta `al` metros. Aqui:
##   - EN EL RADAR (`en_radar`, como Salvamento.gd): los hitos aun sin registrar dentro de alcance, como
##     una mancha IMPRECISA (la posicion lleva un error que se encoge al acercarse) del color de su
##     firma. La pintan el radar de la HUD (AtmosphereRadar), la MFD (ShipController._contactos_radar)
##     y la pantalla del speeder.
##   - Al captar uno nuevo, lo cuenta la IA de la nave (c_hito_accion "detectado"; el servidor se ocupa
##     de que no hable de mas).
##   - [R] escaner (MainManager.activar_escaneo -> escaneo()): identifica el mas cercano (nombre, rumbo y
##     distancia; la mancha pasa a ser un punto con su icono).
##   - Al llegar, se REGISTRA solo (a pie, en speeder o con la nave posada a menos de REGISTRO_DESDE m) y,
##     a pie junto a la pieza principal, se RECOGE lo que haya (el servidor decide y reparte).
##   - Lo registrado va al Cuaderno de hitos (user://cuaderno_hitos.json: nombre, tipo, bitacora, sitio).

const FIRMA_COLOR := {
	"metal": Color(0.75, 0.82, 0.9), "termica": Color(1.0, 0.55, 0.25), "energia": Color(0.4, 0.85, 1.0),
	"socorro": Color(1.0, 0.25, 0.2), "mineral": Color(0.95, 0.8, 0.35), "bio": Color(0.5, 1.0, 0.5),
	"desconocida": Color(0.8, 0.5, 1.0),
}
const FIRMA_ICONO := {
	"metal": "⚙", "termica": "🔥", "energia": "⚡", "socorro": "🆘", "mineral": "◆", "bio": "☣", "desconocida": "✦",
}
const FIRMA_TEXTO := {
	"metal": "Eco metálico", "termica": "Fuente de calor", "energia": "Emisión de energía", "socorro": "Baliza de socorro",
	"mineral": "Anomalía mineral", "bio": "Firma biológica", "desconocida": "Señal desconocida",
}
const KIT_ICONO := {"hn": "🛸", "ha": "📡", "hc": "⛺", "hm": "⛏", "hx": "🗿", "hg": "🪨", "hv": "🪖", "hs": "🔬", "hf": "🏭", "rumor": "💬"}
const REGISTRO_DESDE := 110.0
const RECOGER_DESDE := 8.0
const RUTA_CUADERNO := "user://cuaderno_hitos.json"

var main: Node = null
var en_radar: Array = []
var identificados: Dictionary = {}
var _detectados: Dictionary = {}
var _pedido: Dictionary = {}       # "id:accion" -> ms de la ultima peticion
var _vacio_hasta: Dictionary = {}  # id -> ms (ya recogido: no se insiste)
var _t_detecta := 0.0
var cuaderno: Dictionary = {}


func _ready() -> void:
	add_to_group("senales")
	var red := get_node_or_null("/root/NetworkManager")
	if red and red.has_signal("hito_resultado"):
		red.hito_resultado.connect(_al_resultado)
	_lee_cuaderno()


func _yo() -> Dictionary:
	var nave: Node3D = main.local_ship_node if main != null else null
	if nave == null or not is_instance_valid(nave):
		return {}
	var sp := get_tree().get_first_node_in_group("speeder_montado") as Node3D
	if sp != null and is_instance_valid(sp):
		return {"pos": sp.global_position, "a_pie": true, "speeder": true, "nave": nave, "morro": sp.morro_mundo()}
	var pie = main.get("modo_a_pie")
	if (pie != null and pie.has_method("a_pie") and pie.a_pie()) or main.get("current_hangar_node") != null:
		var piloto := get_tree().get_first_node_in_group("piloto_a_pie") as Node3D
		if piloto != null and is_instance_valid(piloto):
			return {"pos": piloto.global_position, "a_pie": true, "nave": nave}
	return {"pos": nave.global_position, "a_pie": false, "nave": nave, "posada": bool(nave.get("is_landed"))}


func _hitos_cerca(pos: Vector3) -> Node:
	var mejor: Node = null
	var md := INF
	for n in main.active_ships.values():
		if not is_instance_valid(n) or str(n.get("entity_type")) != "planet":
			continue
		var h = n.get("planet_hitos")
		if h == null or not is_instance_valid(h):
			continue
		var d: float = n.global_position.distance_to(pos) - float(n.planet_radius)
		if d < md:
			md = d
			mejor = h
	return mejor if md < 12000.0 else null


## Donde esta el hito (centro, a ras de suelo) en coordenadas de mundo.
static func pos_de(hitos: Node3D, h: Dictionary) -> Vector3:
	var n := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0))).normalized()
	return hitos.to_global(n * float(h.get("r0", 0.0)))


## Donde la pieza principal (la primera del plano), en mundo.
static func nucleo_de(hitos: Node3D, h: Dictionary) -> Vector3:
	var n := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0))).normalized()
	var ex: Array = h.get("ex", [1, 0, 0])
	var ez: Array = h.get("ez", [0, 0, 1])
	var piezas: Array = (h.get("pl", {}) as Dictionary).get("piezas", [])
	var p: Dictionary = piezas[0] if not piezas.is_empty() else {}
	var loc := n * float(h.get("r0", 0.0)) + Vector3(float(ex[0]), float(ex[1]), float(ex[2])) * float(p.get("x", 0.0)) \
		+ Vector3(float(ez[0]), float(ez[1]), float(ez[2])) * float(p.get("z", 0.0))
	return hitos.to_global(loc)


func _process(delta: float) -> void:
	en_radar = []
	var yo := _yo()
	if yo.is_empty():
		return
	var hitos := _hitos_cerca(yo["pos"]) as Node3D
	if hitos == null:
		return
	var c: Vector3 = hitos.global_position
	var arriba: Vector3 = ((yo["pos"] as Vector3) - c).normalized()
	var nave: Node3D = yo["nave"]
	var morro: Vector3 = yo.get("morro", nave.global_transform.basis.z)
	morro = (morro - arriba * morro.dot(arriba))
	if morro.length_squared() < 0.000001:
		morro = (Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT).cross(arriba)
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	var r := float(hitos.planet_radius)
	var ahora := Time.get_ticks_msec()
	var merma := 1.0
	var amb = main.get("salvamento")
	if amb != null:
		merma = float(amb.get("merma"))
	var nuevo_cercano: Dictionary = {}
	var dmin := INF
	for id in hitos.conocidos():
		var h: Dictionary = hitos.conocidos()[id]
		var n := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0))).normalized()
		var arco: float = acos(clampf(n.dot(arriba), -1.0, 1.0)) * r
		var registrado := int(h.get("r", 0)) == 1
		# Llegar: registrar y recoger (el servidor decide).
		if arco < REGISTRO_DESDE + 60.0 and not registrado and (yo["a_pie"] or yo.get("posada", false)):
			_pide(hitos, id, "registrar", 2500)
		if registrado and yo["a_pie"] and not yo.get("speeder", false) and ahora > int(_vacio_hasta.get(id, 0)):
			if nucleo_de(hitos, h).distance_to(yo["pos"]) < RECOGER_DESDE + 4.0:
				_pide(hitos, id, "recoger", 4000)
		if registrado or arco > float(h.get("al", 6000.0)) * merma:
			continue
		# La mancha: el sitio de verdad mas un error que se encoge al acercarse (menos si ya se identifico).
		var err := clampf(arco * 0.16, 0.0, 900.0) * (0.25 if identificados.has(id) else 1.0)
		if arco < 400.0:
			err = 0.0
		var ang := float(hash(id) % 6283) / 1000.0
		var t := (Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).cross(n).normalized()
		var b := n.cross(t)
		var p := pos_de(hitos, h) + (hitos.global_basis * (t * cos(ang) + b * sin(ang))).normalized() * err
		var v := p - (yo["pos"] as Vector3)
		var vh := v - arriba * v.dot(arriba)
		en_radar.append({"x": vh.dot(derecha), "y": vh.dot(morro), "dist": arco, "tipo": "senal", "firma": str(h.get("f", "")),
			"id": id, "err": err, "pos": p, "identificado": identificados.has(id), "nombre": Idioma.traduce(str(h.get("nm", ""))), "kit": str(h.get("k", ""))})
		if not _detectados.has(id) and arco < dmin:
			dmin = arco
			nuevo_cercano = h
	# Una señal nueva: que lo cuente la IA (como mucho una cada 20 s; el servidor aun espacia mas).
	_t_detecta -= delta
	if not nuevo_cercano.is_empty() and _t_detecta <= 0.0:
		_t_detecta = 20.0
		var idn := str(nuevo_cercano.get("id", ""))
		_detectados[idn] = true
		_envia(hitos, idn, "detectado")


func _pide(hitos: Node, id: String, accion: String, cada_ms: int) -> void:
	var clave := id + ":" + accion
	var ahora := Time.get_ticks_msec()
	if ahora - int(_pedido.get(clave, -100000)) < cada_ms:
		return
	_pedido[clave] = ahora
	_envia(hitos, id, accion)


func _envia(hitos: Node, id: String, accion: String) -> void:
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.send_json({"type": "c_hito_accion", "planeta": hitos.planet_id, "id": id, "accion": accion})


## [R]: identifica la señal mas cercana sin identificar (o la mas cercana). "" si no hay ninguna.
func escaneo() -> String:
	var yo := _yo()
	if yo.is_empty() or en_radar.is_empty():
		return ""
	var hitos := _hitos_cerca(yo["pos"])
	var mejor: Dictionary = {}
	for s in en_radar:
		if mejor.is_empty() or (not s["identificado"] and (mejor["identificado"] or s["dist"] < mejor["dist"])) \
				or (s["identificado"] == mejor["identificado"] and s["dist"] < mejor["dist"]):
			mejor = s
	if mejor.is_empty():
		return ""
	var id := str(mejor["id"])
	if not identificados.has(id):
		identificados[id] = true
		if hitos:
			_envia(hitos, id, "identificado")
	var rumbo := _rumbo(Vector2(mejor["x"], mejor["y"]))
	return tr("%s %s: %s a %.1f km, %s") % [KIT_ICONO.get(mejor["kit"], "📡"), FIRMA_TEXTO.get(mejor["firma"], "Señal"),
		mejor["nombre"], float(mejor["dist"]) / 1000.0, rumbo]


static func _rumbo(v: Vector2) -> String:
	var a := rad_to_deg(atan2(v.x, v.y))
	if absf(a) < 22.5:
		return "de frente"
	if absf(a) > 157.5:
		return "a la espalda"
	var lado := "a la derecha" if a > 0.0 else "a la izquierda"
	return ("algo " if absf(a) < 67.5 else "") + lado + ("" if absf(a) < 112.5 else ", atrás")


func _al_resultado(data: Dictionary) -> void:
	var id := str(data.get("id", ""))
	var accion := str(data.get("accion", ""))
	var yo := _yo()
	var hitos: Node = _hitos_cerca(yo["pos"]) if not yo.is_empty() else null
	if accion == "registrar" and bool(data.get("ok", false)):
		if hitos:
			var h: Dictionary = hitos.conocidos().get(id, {})
			h["r"] = 1
			h["bit"] = data.get("bitacora", [])
			cuaderno[id] = {"nm": str(data.get("nombre", "")), "t": str(h.get("t", "")), "k": str(h.get("k", "")),
				"f": str(h.get("f", "")), "bit": data.get("bitacora", []), "primero": bool(data.get("primero", false)),
				"nx": h.get("nx", 0), "ny": h.get("ny", 0), "nz": h.get("nz", 0), "planeta": str(hitos.planet_id),
				"cuando": Time.get_datetime_string_from_system()}
			_guarda_cuaderno()
		var txt := tr("📖 %s registrado: +%d cr%s · Mayús+R: cuaderno") % [str(data.get("nombre", "")), int(data.get("pago", 0)),
			" (¡el primero del servidor!)" if bool(data.get("primero", false)) else ""]
		_avisa(txt)
		var bit: Array = data.get("bitacora", [])
		if not bit.is_empty():
			_avisa("📜 " + str(bit[0]))
	elif accion == "recoger":
		if bool(data.get("ok", false)):
			var partes: Array = []
			for b in data.get("botin", []):
				partes.append(tr("%d× %s") % [int(b.get("n", 1)), str(b.get("id", "")).replace("_", " ")])
			_avisa(tr("🎒 Recogido en %s: %s") % [str(data.get("nombre", "")), ", ".join(partes)])
			_vacio_hasta[id] = Time.get_ticks_msec() + 600000
		elif str(data.get("motivo", "")) == "vacio":
			_vacio_hasta[id] = Time.get_ticks_msec() + 600000
			_avisa("Aquí ya no queda nada que llevarse. Vuelve dentro de unos días.")


## Un rumor que cuenta un viajero (server/viajeros.js, fase 4): al cuaderno, con su zona aproximada
## (`radio` m alrededor de nx, ny, nz del planeta), en la familia "rumor".
func apunta_rumor(e: Dictionary) -> void:
	var r: Dictionary = e.get("rumor", {})
	if r.is_empty():
		return
	var id := "rumor_%d" % Time.get_unix_time_from_system()
	var nombres := {"guarida": "Guarida pirata", "pecio": "Pecio", "yacimiento": "Mineral", "ruina": "Ruinas", "cueva": "Cueva"}
	cuaderno[id] = {"nm": tr("%s (rumor)") % nombres.get(str(r.get("clase", "")), "Algo"), "t": "rumor_" + str(r.get("clase", "")),
		"k": "rumor", "f": "", "primero": false, "radio": float(r.get("radio", 3000)),
		"bit": [tr("«%s»") % str(e.get("texto", "")), tr("Contado por %s en un viaje. La zona es aproximada: búscalo con el escáner o el speeder.") % str(e.get("nombre", "un viajero"))],
		"nx": r.get("nx", 0), "ny": r.get("ny", 1), "nz": r.get("nz", 0), "planeta": str(r.get("planetaId", "")),
		"cuando": Time.get_datetime_string_from_system()}
	_guarda_cuaderno()


func _avisa(t: String) -> void:
	if main and main.has_method("avisa"):
		main.avisa(t)
	var noticias = main.get("noticias") if main else null
	if noticias and noticias.has_method("anuncia"):
		noticias.anuncia(t)


func _lee_cuaderno() -> void:
	if not FileAccess.file_exists(RUTA_CUADERNO):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(RUTA_CUADERNO))
	if d is Dictionary:
		cuaderno = d


func _guarda_cuaderno() -> void:
	var f := FileAccess.open(RUTA_CUADERNO, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(cuaderno))
		f.close()
