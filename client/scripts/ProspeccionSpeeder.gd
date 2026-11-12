extends Node3D
# ============================================================
#  PROSPECCION CON EL SPEEDER (lo que se ve y se hace a ras de suelo)
#
#  La parte del cliente de server/prospeccion.js. Vive con GarajeSpeeder
#  (mientras se esta a pie junto a la nave en un planeta):
#
#    CRISTALES — los afloramientos de cada yacimiento cercano: racimos de
#        cristal del color del mineral, con su brillo. Pasando al lado
#        montado en el speeder se recogen (se le pide al servidor, que mira
#        la distancia de verdad) y van a la parrilla.
#    SONDEO — dentro de la zona de un yacimiento sin sondear, montado y casi
#        parado, la sonda se clava en SONDEO_S segundos (la HUD lo cuenta) y
#        el servidor paga el informe y deja la baliza (DetectorYacimientos
#        la pinta).
#    AVISOS — lo que va pasando: lo recogido, la parrilla llena, el informe,
#        la descarga en la bodega.
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")

const VER := 450.0              # m: cristales que se pintan
const RECOGER := 7.0            # m: algo menos que el servidor (9), por el retraso
const SONDEO_S := 2.5
const SONDEO_VEL := 7.0         # m/s: algo menos que el servidor (9)
const COLOR_MINERAL := {
	"Feldespato": Color(1.0, 0.62, 0.25), "Corindón": Color(0.7, 0.78, 0.95), "Piroxeno": Color(0.78, 0.45, 1.0),
	"Agua Pesada": Color(0.45, 0.85, 1.0), "Salmuera": Color(1.0, 0.85, 0.9), "Cristal Abisal": Color(0.35, 1.0, 0.8),
	"Clatrato de Gas": Color(1.0, 0.55, 0.4),
}

var garaje: Node = null
## Progreso del sondeo en curso (0..1), o -1 si no se esta sondeando.
var progreso_sondeo := -1.0
## Cristales pintados ahora mismo (bancos de prueba).
var pintados := 0

var _cristales := {}            # "dep:i" -> {nodo, pos, mineral}
var _pedido := {}               # "dep:i" -> ms del ultimo intento
var _sondeo_t := 0.0
var _sondeo_pedido := {}        # dep -> ms
var _mats := {}
var _mallas: Array = []


func _ready() -> void:
	name = "ProspeccionSpeeder"
	top_level = true
	_mallas = _mallas_cristal()
	var red := get_node_or_null("/root/NetworkManager")
	if red:
		red.prospeccion.connect(_al_resultado)
		red.send_prospeccion_estado()


func _main() -> Node:
	return garaje.hangar.main_manager if garaje and garaje.hangar else null


## Una linea con el lote: nombre, atributos, dias y reservas.
static func texto_lote(l: Dictionary, descubridor: bool = false) -> String:
	var a: Dictionary = l.get("attr", {})
	var txt := Idioma.t("🧪 Lote «%s» de %s — Pureza %d · Dureza %d · Conductividad %d · Energía %d · Estabilidad %d") % [
		str(l.get("nombre", "")), str(l.get("clase", "")), int(a.get("pur", 0)), int(a.get("dur", 0)),
		int(a.get("con", 0)), int(a.get("ene", 0)), int(a.get("est", 0))]
	if float(l.get("diasRestantes", -1)) >= 0.0:
		txt += Idioma.t(". Dura %s días más, quedan %d u") % [str(l.get("diasRestantes", 0)), int(l.get("quedan", 0))]
	if str(l.get("excepcional", "")) != "":
		txt += ". ¡EXCEPCIONAL!"
	if descubridor:
		txt += ". Lleva tu nombre como descubridor."
	elif str(l.get("descubridor", "")) != "":
		txt += Idioma.t(". Lo descubrió %s.") % str(l.get("descubridor", ""))
	return txt


func _avisa(texto: String) -> void:
	var m := _main()
	if m and m.has_method("avisa"):
		m.avisa(texto)


# Tres prismas de cinco caras de alturas distintas: un racimo de cristal.
static func _mallas_cristal() -> Array:
	var out := []
	for alto in [1.6, 1.1, 0.8]:
		var c := CylinderMesh.new()
		c.radial_segments = 5
		c.rings = 1
		c.top_radius = 0.02
		c.bottom_radius = 0.22 * alto
		c.height = alto
		out.append(c)
	return out


func _mat(mineral: String) -> StandardMaterial3D:
	if not _mats.has(mineral):
		var c: Color = COLOR_MINERAL.get(mineral, Color(0.6, 1.0, 0.8))
		var m := StandardMaterial3D.new()
		m.albedo_color = c.darkened(0.35)
		m.metallic = 0.3
		m.roughness = 0.15
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 2.0
		_mats[mineral] = m
	return _mats[mineral]


func _nuevo_cristal(mineral: String, pos: Vector3, arriba: Vector3, semilla: int) -> Node3D:
	var raiz := Node3D.new()
	raiz.top_level = true
	add_child(raiz)
	var x := arriba.cross(Vector3.RIGHT if absf(arriba.x) < 0.9 else Vector3.FORWARD).normalized()
	var b := Basis(x, arriba, x.cross(arriba)).rotated(arriba, float(semilla % 97) * 0.7)
	# Algo mayores que un cristal de verdad: hay que verlos a 150 km/h.
	raiz.global_transform = Transform3D(b.scaled(Vector3.ONE * 1.6), pos)
	var mat := _mat(mineral)
	var sitios := [Vector3(0, 0, 0), Vector3(0.45, 0, 0.2), Vector3(-0.35, 0, 0.35), Vector3(0.1, 0, -0.45)]
	for k in sitios.size():
		var mi := MeshInstance3D.new()
		mi.mesh = _mallas[k % _mallas.size()]
		mi.material_override = mat
		var inclina := Basis(Vector3.RIGHT, 0.25 * sin(k * 2.1 + semilla)) * Basis(Vector3.FORWARD, 0.3 * cos(k * 1.7 + semilla))
		mi.transform = Transform3D(inclina, sitios[k] + inclina * Vector3(0, (mi.mesh as CylinderMesh).height * 0.45, 0))
		raiz.add_child(mi)
	var luz := OmniLight3D.new()
	luz.light_color = COLOR_MINERAL.get(mineral, Color(0.6, 1.0, 0.8))
	luz.light_energy = 1.6
	luz.omni_range = 7.0
	luz.position = Vector3(0, 0.9, 0)
	raiz.add_child(luz)
	return raiz


func _destello(pos: Vector3, mineral: String) -> void:
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.amount = 24
	p.lifetime = 0.8
	p.explosiveness = 1.0
	p.local_coords = false
	var q := BoxMesh.new()
	q.size = Vector3.ONE * 0.12
	q.material = _mat(mineral)
	p.mesh = q
	p.direction = Vector3.UP
	p.spread = 60.0
	p.initial_velocity_min = 3.0
	p.initial_velocity_max = 7.0
	p.gravity = Vector3.ZERO
	p.damping_min = 4.0
	p.damping_max = 6.0
	add_child(p)
	p.global_position = pos + Vector3.UP * 0.5
	p.emitting = true
	get_tree().create_timer(1.2).timeout.connect(p.queue_free)


func _process(delta: float) -> void:
	pintados = 0
	if garaje == null:
		return
	var red := get_node_or_null("/root/NetworkManager")
	var piloto: Node3D = garaje._piloto()
	if red == null or piloto == null:
		_limpia({})
		return
	var planeta = piloto.get("planet_node")
	if not (planeta is Node3D) or not is_instance_valid(planeta):
		_limpia({})
		return
	var sp: Node3D = garaje.speeder if is_instance_valid(garaje.speeder) else null
	var montado: bool = sp != null and bool(sp.montado)
	var ref: Vector3 = sp.global_position if montado else piloto.global_position
	var c: Vector3 = planeta.global_position
	var r := float(planeta.planet_radius)
	var sem := float(planeta.get("terrain_seed"))
	var mar := float(planeta.get("sea_level"))
	var ahora := Time.get_ticks_msec()
	var quiero := {}
	for dep in red.get_deposits_for_planet(str(planeta.player_id)):
		if not (dep is Dictionary):
			continue
		var did := str(dep.get("id", ""))
		var mineral := str(dep.get("oreType", ""))
		for a in dep.get("afloramientos", []):
			var n := Vector3(float(a["nx"]), float(a["ny"]), float(a["nz"])).normalized()
			var clave := "%s:%d" % [did, int(a["i"])]
			var guardado: Dictionary = _cristales.get(clave, {})
			var pos: Vector3 = guardado.get("pos", Vector3.INF)
			if pos == Vector3.INF:
				# Lejos sin calcular el suelo: el arco basta para descartar.
				if acos(clampf(n.dot((ref - c).normalized()), -1.0, 1.0)) * r > VER:
					continue
				pos = c + n * TERRENO.surface_radius(n, r, sem, mar)
			if pos.distance_to(ref) > VER:
				continue
			quiero[clave] = true
			if guardado.is_empty():
				guardado = {"nodo": _nuevo_cristal(mineral, pos, n, int(a["i"]) * 31 + did.length()), "pos": pos,
					"mineral": mineral}
				_cristales[clave] = guardado
			pintados += 1
			if montado and sp.global_position.distance_to(pos) < (Ajustes.f("prosp_alcance", RECOGER / 0.7777778) * 0.7777778) \
					and ahora - int(_pedido.get(clave, -10000)) > 1000:
				_pedido[clave] = ahora
				red.send_afloramiento(did, int(a["i"]))
	_limpia(quiero, ref)
	_sondeo(delta, red, sp, montado)


# Quita los que ya no estan (recogidos: con su destello, si se ve).
func _limpia(quiero: Dictionary, ref: Vector3 = Vector3.INF) -> void:
	for clave in _cristales.keys():
		if quiero.has(clave):
			continue
		var g: Dictionary = _cristales[clave]
		if ref != Vector3.INF and _pedido.has(clave) and (g["pos"] as Vector3).distance_to(ref) < 25.0:
			_destello(g["pos"], str(g["mineral"]))
		(g["nodo"] as Node).queue_free()
		_cristales.erase(clave)


func _sondeo(delta: float, red: Node, sp: Node3D, montado: bool) -> void:
	var m := _main()
	var detector = m.get("detector_yacimientos") if m else null
	var dentro: Dictionary = detector.dentro if detector != null and montado else {}
	var did := str(dentro.get("id", ""))
	if did == "" or bool(dentro.get("marino", false)) or (red.sondeos as Dictionary).has(did):
		_sondeo_t = 0.0
		progreso_sondeo = -1.0
		return
	if absf(float(sp.rapidez)) < (Ajustes.f("prosp_vel_sondeo", SONDEO_VEL / 0.7777778) * 0.7777778):
		_sondeo_t += delta
	else:
		_sondeo_t = maxf(0.0, _sondeo_t - delta * 2.0)
	progreso_sondeo = clampf(_sondeo_t / SONDEO_S, 0.0, 1.0)
	var ahora := Time.get_ticks_msec()
	if progreso_sondeo >= 1.0 and ahora - int(_sondeo_pedido.get(did, -10000)) > 2000:
		_sondeo_pedido[did] = ahora
		red.send_sondeo(did)


## Lo que se añade a la linea de la HUD montado: la parrilla y el sondeo.
func linea() -> String:
	var red := get_node_or_null("/root/NetworkManager")
	var t := ""
	if red:
		t = tr("💎 %d/%d") % [int(red.speeder_carga_total), int(red.speeder_carga_max)]
	if progreso_sondeo >= 0.0:
		var n := int(round(progreso_sondeo * 10.0))
		t += tr("   ·   📡 Sondeando [%s%s]") % ["■".repeat(n), "□".repeat(10 - n)]
	return t


## Para el escaner [R] del speeder: los cristales cercanos.
func escaneo() -> String:
	var g := garaje
	if g == null or not is_instance_valid(g.speeder):
		return ""
	var ref: Vector3 = g.speeder.global_position
	var n := 0
	var mejor := INF
	for clave in _cristales:
		n += 1
		mejor = minf(mejor, (_cristales[clave]["pos"] as Vector3).distance_to(ref))
	if n == 0:
		return ""
	return tr("💎 %d afloramientos cerca; el más próximo, a %d m") % [n, int(mejor)]


func _al_resultado(d: Dictionary) -> void:
	var accion := str(d.get("accion", ""))
	var ok := bool(d.get("ok", false))
	match accion:
		"recoge":
			if ok:
				_avisa(tr("💎 +%d %s a la parrilla (%d/%d)") % [int(d.get("n", 0)), str(d.get("mineral", "")),
					int(d.get("cargaTotal", 0)), int(d.get("cargaMax", 40))])
			elif str(d.get("motivo", "")) == "lleno":
				_avisa("💎 La parrilla del speeder está llena: vuelve a la nave y guárdalo [J] para descargar.")
		"sondeo":
			if ok and bool(d.get("nuevo", false)):
				_avisa(tr("📡 Sondeo de %s: quedan %d u de %s, riqueza ×%s. Informe vendido: +%d créditos. Baliza plantada.") % [
					str(d.get("name", "")), int(d.get("restante", 0)), str(d.get("ore", "")), str(d.get("richness", "")),
					int(d.get("pago", 0))])
			# El informe del LOTE (server/lotes.js): sus cinco atributos y cuanto le queda.
			if ok and d.get("lote") is Dictionary:
				var t_lote := texto_lote(d["lote"], bool(d.get("descubridor", false)))
				_avisa(t_lote)
				# Y al registro, para poder leerlo despues con calma.
				var m := _main()
				if m and m.has_method("anota"):
					m.anota(t_lote, Color(0.6, 0.9, 1.0))
		"descarga":
			if ok:
				var partes: Array = []
				for k in (d.get("movido", {}) as Dictionary):
					partes.append("%d %s" % [int(d["movido"][k]), k])
				if partes.is_empty():
					_avisa("📦 La bodega está llena: el mineral sigue en la parrilla del speeder.")
				else:
					var txt := tr("📦 Descargado en la bodega: ") + ", ".join(partes)
					if int(d.get("queda", 0)) > 0:
						txt += tr(" (no cabía todo: quedan %d en la parrilla)") % int(d.get("queda", 0))
					_avisa(txt)
