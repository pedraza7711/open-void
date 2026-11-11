extends Node3D

# ============================================================
#  LOS GUARDIAS DE FUERA DE UNA BASE DEL DESIERTO (y lo que dejan)
#
#  Cuelga del holder de la base (BaseDesierto.nodo_de): todo lo que manda
#  el servidor (server/juego/bases.js, base_ia.js) viene en el marco local de
#  la base, que es justo el de ese nodo, asi que aqui las posiciones se
#  ponen tal cual. Lo monta ArmaSuperficie al entrar en la zona de la base.
#
#    - pon_guardias(lista)  s_base_estado, 10 Hz: un AvatarPersonaje por
#      guardia (como pon_enemigos de EstacionAbandonada), suavizado entre
#      poses, agachado cuando se cubre, con el arma de su faccion y un cartel
#      con su vida cuando esta herido. El francotirador que apunta deja ver
#      el destello de su mira.
#    - cae(id)              s_base_cae: se queda tumbado un rato.
#    - pon_bolsas(lista)    s_base_bolsas: petates en el suelo para recoger.
#    - pon_alarma(si)       s_base_alarma: balizas rojas que giran en lo alto
#      y la sirena, hasta que se calma.
# ============================================================

const AVATAR := preload("res://scripts/AvatarPersonaje.gd")
const ARMA := preload("res://scripts/ArmaMano.gd")

var plano: Dictionary = {}
var _guardias: Dictionary = {}   # id -> {nodo, objetivo, rumbo, arma, cartel, cae, agacha, destello, tipo}
var _bolsas: Dictionary = {}     # id -> {nodo, dato}
var _balizas: Array = []         # [{pivote, luz}]
var _sirena: AudioStreamPlayer3D = null
var alarma := false


func _ready() -> void:
	name = "GuardiasBase"


# ------------------------------------------------------------
#  Guardias
# ------------------------------------------------------------

func pon_guardias(lista: Array) -> void:
	var vistos := {}
	for j in lista:
		if not (j is Dictionary):
			continue
		var id := str(j.get("id", ""))
		vistos[id] = true
		var pos := Vector3(float(j.get("x", 0.0)), float(j.get("y", 0.0)), float(j.get("z", 0.0)))
		var rumbo := Vector3(float(j.get("hx", 0.0)), 0.0, float(j.get("hz", 1.0)))
		var a = _guardias.get(id)
		if a == null:
			var av = AVATAR.new()
			add_child(av)
			av.position = pos
			av.viste(str(j.get("atuendo", "Soldado_Imperial")))
			var cartel := Label3D.new()
			cartel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			cartel.pixel_size = 0.003
			cartel.font_size = 36
			cartel.position.y = 2.2
			cartel.modulate = Color(1.0, 0.45, 0.35)
			av.add_child(cartel)
			a = {"nodo": av, "objetivo": pos, "rumbo": rumbo, "arma": "", "cartel": cartel, "cae": false,
				"agacha": false, "destello": null, "tipo": str(j.get("tipo", "")), "nombre": str(j.get("nombre", "Guardia")),
				"t": 0.0}
			_guardias[id] = a
		if a["cae"]:
			continue
		a["objetivo"] = pos
		a["agacha"] = int(j.get("agacha", 0)) == 1
		if rumbo.length_squared() > 0.01:
			a["rumbo"] = rumbo.normalized()
		var arma := str(j.get("arma", ""))
		if arma != a["arma"] and a["nodo"].get("equipo") != null:
			a["nodo"].equipo.equipar_arma(arma)
			a["arma"] = arma
		var salud := float(j.get("salud", 1.0))
		var maximo := maxf(float(j.get("max", 1.0)), 1.0)
		var barras := int(ceil(salud / maximo * 8.0))
		a["cartel"].text = "" if salud >= maximo else tr("%s\n%s%s") % [a["nombre"], "▮".repeat(barras), "▯".repeat(8 - barras)]
		# El francotirador apuntando: el destello de su mira, que se ve de lejos.
		var apunta: bool = a["tipo"] == "francotirador" and str(j.get("estado", "")) == "ataque"
		if apunta and a["destello"] == null:
			a["destello"] = _destello()
			a["nodo"].add_child(a["destello"])
			a["destello"].position = Vector3(0.12, 1.62, -0.35)
		elif not apunta and a["destello"] != null:
			a["destello"].queue_free()
			a["destello"] = null
	for id in _guardias.keys():
		if not vistos.has(id) and not _guardias[id]["cae"]:
			_guardias[id]["nodo"].queue_free()
			_guardias.erase(id)


func cae(id: String) -> void:
	var a = _guardias.get(id)
	if a == null or a["cae"]:
		return
	a["cae"] = true
	a["cartel"].text = ""
	if a["destello"] != null:
		a["destello"].queue_free()
		a["destello"] = null
	# Cae una vez y se queda en el suelo (sin repetir la caida).
	a["nodo"].fija("Morir", false)
	var t := create_tween()
	t.tween_interval(20.0)
	t.tween_callback(func():
		if _guardias.has(id):
			_guardias[id]["nodo"].queue_free()
			_guardias.erase(id))


func dispara(id: String) -> void:
	var a = _guardias.get(id)
	if a == null or a["cae"]:
		return
	a["nodo"].accion("Disparar_Rifle" if a["arma"] == "Rifle" else "Disparar_Pistola")


func avatar_de(id: String) -> Node3D:
	var a = _guardias.get(id)
	return a["nodo"] if a != null and not a["cae"] else null

## Lo que grita (s_npc_grito): un bocadillo sobre la cabeza que se apaga solo.
func grita(id: String, texto: String) -> void:
	var av := avatar_de(id)
	if av == null or texto == "":
		return
	var viejo := av.get_node_or_null("Grito")
	if viejo:
		viejo.free()
	var l := Label3D.new()
	l.name = "Grito"
	l.text = texto
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.pixel_size = 0.0028
	l.font_size = 40
	l.outline_size = 10
	l.modulate = Color(1.0, 0.93, 0.7)
	l.position.y = 2.45
	av.add_child(l)
	var t := l.create_tween()
	t.tween_interval(1.6)
	t.tween_property(l, "modulate:a", 0.0, 0.5)
	t.tween_callback(l.queue_free)



func vivos() -> int:
	var n := 0
	for id in _guardias:
		if not _guardias[id]["cae"]:
			n += 1
	return n


static func _destello() -> Sprite3D:
	var s := Sprite3D.new()
	var g := Gradient.new()
	g.set_color(0, Color(1, 1, 1, 1))
	g.set_color(1, Color(1, 1, 1, 0))
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	s.texture = t
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.modulate = Color(1.0, 0.95, 0.8)
	s.pixel_size = 0.004
	s.shaded = false
	s.no_depth_test = false
	s.fixed_size = true
	s.pixel_size = 0.0006
	return s


# ------------------------------------------------------------
#  Bolsas
# ------------------------------------------------------------

func pon_bolsas(lista: Array) -> void:
	var vistas := {}
	for b in lista:
		if not (b is Dictionary):
			continue
		var id := str(b.get("id", ""))
		vistas[id] = true
		if _bolsas.has(id):
			_bolsas[id]["dato"] = b
			continue
		var raiz := Node3D.new()
		raiz.position = Vector3(float(b.get("px", 0.0)), float(b.get("py", 0.0)), float(b.get("pz", 0.0)))
		add_child(raiz)
		var m := MeshInstance3D.new()
		var esf := SphereMesh.new()
		esf.radius = 0.35
		esf.height = 0.4
		m.mesh = esf
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.4, 0.3, 0.16)
		mat.roughness = 0.9
		m.material_override = mat
		m.position.y = 0.18
		raiz.add_child(m)
		var cartel := Label3D.new()
		cartel.text = tr("Mochila de ") + str(b.get("dueno", "?"))
		cartel.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		cartel.font_size = 40
		cartel.pixel_size = 0.0025
		cartel.modulate = Color(1.0, 0.75, 0.4)
		cartel.position.y = 0.8
		raiz.add_child(cartel)
		_bolsas[id] = {"nodo": raiz, "dato": b}
	for id in _bolsas.keys():
		if not vistas.has(id):
			_bolsas[id]["nodo"].queue_free()
			_bolsas.erase(id)


## La bolsa que se mira (desde y mira en global), o "".
func bolsa_apuntada(desde: Vector3, mira: Vector3, alcance: float) -> String:
	var mejor := ""
	var mejor_d := 0.0
	for id in _bolsas:
		var centro: Vector3 = (_bolsas[id]["nodo"] as Node3D).global_position + global_transform.basis.y * 0.2
		var hacia := centro - desde
		if hacia.length() > alcance:
			continue
		var alinea := hacia.normalized().dot(mira)
		if alinea > 0.8 and alinea > mejor_d:
			mejor = id
			mejor_d = alinea
	return mejor


func dueno_bolsa(id: String) -> String:
	return str(_bolsas[id]["dato"].get("dueno", "?")) if _bolsas.has(id) else ""


# ------------------------------------------------------------
#  Alarma: balizas que giran y sirena
# ------------------------------------------------------------

func pon_alarma(si: bool) -> void:
	if si == alarma:
		return
	alarma = si
	if si:
		_monta_balizas()
		if _sirena == null:
			_sirena = AudioStreamPlayer3D.new()
			_sirena.stream = sirena()
			_sirena.unit_size = 60.0
			_sirena.max_distance = 1600.0
			_sirena.volume_db = 2.0
			add_child(_sirena)
			_sirena.position = Vector3(0, 12, 0)
		_sirena.play()
	else:
		if _sirena:
			_sirena.stop()
	for b in _balizas:
		(b["pivote"] as Node3D).visible = si


func _monta_balizas() -> void:
	if not _balizas.is_empty():
		return
	# En lo alto: las luces del plano mas altas, como mucho seis y separadas.
	var cand: Array = []
	for l in plano.get("luces", []):
		if l is Array and l.size() >= 3 and float(l[1]) > 4.0:
			cand.append(Vector3(float(l[0]), float(l[1]), float(l[2])))
	if cand.is_empty():
		for g in plano.get("guardias", []):
			if g is Dictionary and str(g.get("tipo", "")) != "patrulla":
				cand.append(Vector3(float(g.get("x", 0)), float(g.get("y", 0)) + 3.0, float(g.get("z", 0))))
	cand.sort_custom(func(a, b): return a.y > b.y)
	var puestas: Array = []
	for p in cand:
		if puestas.size() >= 6:
			break
		var lejos := true
		for q in puestas:
			if (q as Vector3).distance_to(p) < 25.0:
				lejos = false
		if lejos:
			puestas.append(p)
	for p in puestas:
		var pivote := Node3D.new()
		add_child(pivote)
		pivote.position = p + Vector3(0, 0.6, 0)
		var bombilla := MeshInstance3D.new()
		var cil := CylinderMesh.new()
		cil.top_radius = 0.22
		cil.bottom_radius = 0.28
		cil.height = 0.4
		bombilla.mesh = cil
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(1.0, 0.1, 0.05)
		mat.emission_enabled = true
		mat.emission = Color(1.0, 0.12, 0.05)
		mat.emission_energy_multiplier = 6.0
		bombilla.material_override = mat
		pivote.add_child(bombilla)
		var giro := Node3D.new()
		pivote.add_child(giro)
		for s in [0.0, PI]:
			var luz := SpotLight3D.new()
			luz.light_color = Color(1.0, 0.15, 0.08)
			luz.light_energy = 14.0
			luz.spot_range = 70.0
			luz.spot_angle = 18.0
			luz.rotation = Vector3(-0.12, s, 0.0)
			luz.distance_fade_enabled = true
			luz.distance_fade_begin = 700.0
			luz.distance_fade_length = 200.0
			giro.add_child(luz)
		_balizas.append({"pivote": pivote, "giro": giro})


static var _sirena_wav: AudioStreamWAV = null

## La sirena: dos tonos que suben y bajan, en bucle.
static func sirena() -> AudioStreamWAV:
	if _sirena_wav:
		return _sirena_wav
	var fs := 22050
	var dur := 2.4
	var n := int(fs * dur)
	var datos := PackedByteArray()
	datos.resize(n * 2)
	var fase := 0.0
	for i in n:
		var t := float(i) / fs
		var f := lerpf(520.0, 880.0, 0.5 - 0.5 * cos(t / dur * TAU))
		fase += TAU * f / fs
		var v := sin(fase) * 0.45 + sin(fase * 2.0) * 0.12 + (0.18 if sin(fase) > 0.0 else -0.18)
		datos.encode_s16(i * 2, int(clampf(v, -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = fs
	w.data = datos
	w.loop_mode = AudioStreamWAV.LOOP_FORWARD
	w.loop_end = n
	_sirena_wav = w
	return w


# ------------------------------------------------------------
#  Cada fotograma
# ------------------------------------------------------------

func _process(delta: float) -> void:
	for id in _guardias:
		var a: Dictionary = _guardias[id]
		if a["cae"]:
			continue
		var av: Node3D = a["nodo"]
		var antes := av.position
		av.position = antes.lerp(a["objetivo"], 1.0 - exp(-delta * 10.0))
		var r: Vector3 = a["rumbo"]
		var quiero := Basis.looking_at(r, Vector3.UP)
		av.basis = av.basis.slerp(quiero, 1.0 - exp(-delta * 8.0)).orthonormalized()
		if delta > 0.0 and av.has_method("mueve"):
			var v := av.basis.inverse() * ((av.position - antes) / delta)
			v.y = 0.0
			av.mueve(v, true, bool(a["agacha"]), delta)
		if a["destello"] != null:
			# Parpadea: el sol en la lente.
			(a["destello"] as Sprite3D).modulate.a = 0.55 + 0.45 * sin(Time.get_ticks_msec() * 0.011)
	if alarma:
		for b in _balizas:
			(b["giro"] as Node3D).rotate_y(delta * 5.5)
