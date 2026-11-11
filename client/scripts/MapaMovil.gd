extends Node

# ============================================================
#  MAPA MOVIL (para la pagina MAPA de las pantallas, MFDLienzo)
#
#  Un mapa de relieve alrededor de la nave, con el norte del planeta (su
#  eje +Y) arriba en la textura; la pantalla lo gira para volar con el
#  rumbo arriba. Se calcula con la MISMA funcion de relieve que la
#  colision (PlanetTerrain.elevation), asi que lo que se ve es lo que hay.
#
#  EL RELIEVE CUESTA: GDScript, unas cuantas octavas por muestra. La
#  textura (LADO x LADO) se rellena por filas, unas pocas por fotograma, y
#  se rehace solo cuando la nave se ha alejado del centro o cambia el
#  alcance. Mientras tanto se sigue enseñando la anterior, desplazada.
#
#  Lo que pinta la pantalla encima (ciudades, pasillo, ruta, destino,
#  estela prevista) lo da `capas()` ya en metros del plano local.
# ============================================================

const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const LADO := 96
const FILAS_POR_FOTOGRAMA := 4
const ALCANCES := [3000.0, 6000.0, 12000.0, 24000.0]
# Hasta donde lanzan misiles las bases del desierto (server/antiaereo.js
# RADIO_FUEGO; en planta, por debajo de su TECHO).
const ZONA_FUEGO := 3200.0

var zoom := 1
var textura: ImageTexture = null
# El marco con el que se hizo la textura: centro (direccion), norte, este,
# radio y alcance. Para colocarla respecto a la nave.
var marco_textura: Dictionary = {}

var _img: Image
var _alturas := PackedFloat32Array()
var _fila := -1
var _marco_obra: Dictionary = {}
var _planeta: Node3D = null


func _ready() -> void:
	name = "MapaMovil"
	add_to_group("mapa_movil")
	_img = Image.create(LADO, LADO, false, Image.FORMAT_RGB8)
	_alturas.resize(LADO * LADO)


func alcance() -> float:
	return ALCANCES[clampi(zoom, 0, ALCANCES.size() - 1)]


func acerca(paso: int) -> void:
	zoom = clampi(zoom + paso, 0, ALCANCES.size() - 1)
	_fila = -1
	marco_textura = {}


func _nave_local() -> Node3D:
	var main := get_node_or_null("/root/Main")
	var red := get_node_or_null("/root/NetworkManager")
	if main == null or red == null:
		return null
	var n = main.active_ships.get(red.local_player_id)
	return n if n != null and is_instance_valid(n) else null


## Marco local en un punto: arriba (radial), norte y este.
func _marco_en(pos: Vector3, planeta: Node3D) -> Dictionary:
	var arriba := (pos - planeta.global_position).normalized()
	var eje := planeta.global_transform.basis.y.normalized()
	var norte := eje - arriba * eje.dot(arriba)
	if norte.length_squared() < 0.0001:
		norte = planeta.global_transform.basis.z - arriba * planeta.global_transform.basis.z.dot(arriba)
	norte = norte.normalized()
	var este := norte.cross(arriba).normalized()
	var r := float(planeta.get("planet_radius")) if planeta.get("planet_radius") != null else 7000.0
	return {"centro": arriba, "norte": norte, "este": este, "radio": r, "alcance": alcance(),
		"origen": planeta.global_position}


func _process(_delta: float) -> void:
	# Montado en el speeder, el mapa es el de su pantalla (PantallaSpeeder):
	# se centra en el, no en la nave posada.
	var nave := get_tree().get_first_node_in_group("speeder_montado") as Node3D
	if nave == null or not is_instance_valid(nave):
		nave = _nave_local()
		if nave == null or not nave.has_method("_busca_planeta"):
			return
		var avionica_viva: bool = nave.has_method("_avionica_viva") and nave._avionica_viva()
		if not avionica_viva:
			return
	var pl: Node3D = nave._busca_planeta()
	if pl == null:
		return
	if pl != _planeta:
		_planeta = pl
		_fila = -1
		marco_textura = {}
	# ¿Hace falta otra? Cuando la nave se ha ido mas de un cuarto del alcance.
	if _fila < 0:
		var m := _marco_en(nave.global_position, pl)
		var lejos := true
		if not marco_textura.is_empty():
			var c0: Vector3 = marco_textura["centro"]
			lejos = c0.angle_to(m["centro"]) * float(m["radio"]) > alcance() * 0.25
		if lejos:
			_marco_obra = m
			_fila = 0
	if _fila >= 0:
		_rellena_filas()


func _rellena_filas() -> void:
	var m := _marco_obra
	var semilla := float(_planeta.get("terrain_seed")) if _planeta.get("terrain_seed") != null else 0.0
	var mar := float(_planeta.get("sea_level")) if _planeta.get("sea_level") != null else 0.0
	var c: Vector3 = m["centro"]
	var n: Vector3 = m["norte"]
	var e: Vector3 = m["este"]
	var r: float = m["radio"]
	var a: float = m["alcance"]
	for _k in FILAS_POR_FOTOGRAMA:
		if _fila >= LADO:
			break
		var y := (0.5 - (float(_fila) + 0.5) / LADO) * 2.0 * a
		for x_i in LADO:
			var x := ((float(x_i) + 0.5) / LADO - 0.5) * 2.0 * a
			var d := (c + e * (x / r) + n * (y / r)).normalized()
			_alturas[_fila * LADO + x_i] = TERRENO.elevation(d, semilla, r) - mar
		_fila += 1
	if _fila >= LADO:
		_pinta(r)
		marco_textura = m
		_fila = -1


## Colores hipsometricos con sombreado desde el noroeste.
func _pinta(r: float) -> void:
	var escala := TERRENO.amplitud(r)
	var paso_m := alcance() * 2.0 / LADO
	for y in LADO:
		for x in LADO:
			var h := _alturas[y * LADO + x]
			var col: Color
			if h < 0.0:
				col = Color(0.03, 0.10, 0.20).lerp(Color(0.06, 0.22, 0.36), clampf(1.0 + h * 8.0, 0.0, 1.0))
			else:
				var t := clampf(h * 2.2, 0.0, 1.0)
				if t < 0.35:
					col = Color(0.10, 0.24, 0.12).lerp(Color(0.30, 0.32, 0.14), t / 0.35)
				elif t < 0.75:
					col = Color(0.30, 0.32, 0.14).lerp(Color(0.36, 0.24, 0.14), (t - 0.35) / 0.4)
				else:
					col = Color(0.36, 0.24, 0.14).lerp(Color(0.70, 0.70, 0.72), (t - 0.75) / 0.25)
				var hx := _alturas[y * LADO + mini(x + 1, LADO - 1)] - _alturas[y * LADO + maxi(x - 1, 0)]
				var hy := _alturas[mini(y + 1, LADO - 1) * LADO + x] - _alturas[maxi(y - 1, 0) * LADO + x]
				var pendiente := (hx - hy) * escala / (paso_m * 2.0)
				col = col * clampf(1.0 - pendiente * 1.6, 0.45, 1.5)
			_img.set_pixel(x, y, col)
	if textura == null:
		textura = ImageTexture.create_from_image(_img)
	else:
		textura.update(_img)


## Un punto del mundo en metros del plano de la NAVE: (este, norte).
func a_plano(pos: Vector3, nave_pos: Vector3) -> Vector2:
	if _planeta == null:
		return Vector2.INF
	var m := _marco_en(nave_pos, _planeta)
	var d := (pos - _planeta.global_position).normalized()
	var r: float = m["radio"]
	if d.dot(m["centro"]) < 0.0:
		return Vector2.INF
	return Vector2(d.dot(m["este"]), d.dot(m["norte"])) * r


## Rumbo de la nave (grados desde el norte, hacia el este).
func rumbo(nave: Node3D) -> float:
	if _planeta == null:
		return 0.0
	var m := _marco_en(nave.global_position, _planeta)
	var piv := nave.get_node_or_null("VisualPivot") as Node3D
	var f: Vector3 = piv.global_transform.basis.z if piv else nave.global_transform.basis.z
	# El speeder lleva el morro aparte (su modelo mira a -Z).
	if not piv and nave.has_method("morro_mundo"):
		f = nave.morro_mundo()
	var arriba: Vector3 = m["centro"]
	f = f - arriba * f.dot(arriba)
	if f.length_squared() < 0.0001:
		return 0.0
	return fposmod(rad_to_deg(atan2(f.dot(m["este"]), f.dot(m["norte"]))), 360.0)


## Todo lo que la pantalla pinta encima del relieve, en metros del plano de
## la nave: ciudades, bases (con su zona de misiles), pueblos y puestos (los del
## mar marcados), destino, pasillo y estela prevista.
func capas(nave: Node3D) -> Dictionary:
	var out := {"ciudades": [], "bases": [], "puestos": [], "destino": {}, "pasillo": [], "estela": [], "textura_ofs": Vector2.ZERO}
	if _planeta == null or nave == null:
		return out
	var p := nave.global_position
	# Donde queda el centro de la textura respecto a la nave.
	if not marco_textura.is_empty():
		var c0: Vector3 = marco_textura["centro"]
		out["textura_ofs"] = a_plano(_planeta.global_position + c0 * float(marco_textura["radio"]), p)
	var red := get_node_or_null("/root/NetworkManager")
	var pid := str(_planeta.get("player_id")) if _planeta.get("player_id") != null else ""
	if red and pid != "":
		for c in red.get_cities_for_planet(pid):
			if c is Dictionary:
				var n := Vector3(float(c.get("nx", 0)), float(c.get("ny", 1)), float(c.get("nz", 0))).normalized()
				var q := a_plano(_planeta.global_position + n * float(c.get("deckRadius", 7000.0)), p)
				if q != Vector2.INF:
					out["ciudades"].append({"nombre": str(c.get("name", "")), "p": q,
						"radio": float(c.get("cityRadius", 900.0))})
		for b in red.get_bases_for_planet(pid):
			if b is Dictionary:
				var nb := Vector3(float(b.get("nx", 0)), float(b.get("ny", 1)), float(b.get("nz", 0))).normalized()
				var qb := a_plano(_planeta.global_position + nb * float(b.get("deckRadius", 7000.0)), p)
				if qb != Vector2.INF:
					out["bases"].append({"nombre": str(b.get("nombre", "Base")), "p": qb, "radio": Ajustes.f("antiaereo_fuego", ZONA_FUEGO)})
		# Pueblos, puestos de carga y asentamientos del mar (server/puestos.js)
		for pu in red.get_puestos_for_planet(pid):
			if pu is Dictionary:
				var np := Vector3(float(pu.get("nx", 0)), float(pu.get("ny", 1)), float(pu.get("nz", 0))).normalized()
				var qp := a_plano(_planeta.global_position + np * maxf(float(pu.get("deckRadius", 0.0)), 1.0), p)
				if qp != Vector2.INF:
					var pl = pu.get("plano")
					var rp := float(pl.get("radio", 0.0)) if pl is Dictionary else 0.0
					out["puestos"].append({"nombre": str(pu.get("nombre", "")), "p": qp,
						"radio": maxf(rp, float(pu.get("plataformaRadio", 40.0))),
						"mar": str(pu.get("estilo", "")) == "mar" or pu.has("allanados")})
	var pasillo := get_tree().get_first_node_in_group("pasillo")
	var g: Dictionary = pasillo.guia(p) if pasillo and pasillo.has_method("guia") else {}
	if not g.is_empty():
		out["pasillo"] = [a_plano(g["entrada"], p), a_plano(g["puerta"], p)]
	var dest := destino(p)
	if not dest.is_empty():
		var q2 := a_plano(dest["pos"], p)
		if q2 != Vector2.INF:
			out["destino"] = {"nombre": dest["nombre"], "p": q2, "dist": p.distance_to(dest["pos"])}
	return out


## El destino de la navegacion, por orden: la puerta del pasillo, la ruta
## marcada en DESTINOS, el puesto del contrato. {pos, nombre} o vacio.
func destino(desde: Vector3) -> Dictionary:
	var pasillo := get_tree().get_first_node_in_group("pasillo")
	var g: Dictionary = pasillo.guia(desde) if pasillo and pasillo.has_method("guia") else {}
	if not g.is_empty():
		return {"pos": g["puerta"], "nombre": "PUERTA"}
	var main := get_node_or_null("/root/Main")
	if main != null and main.get("ruta_pos") != null and main.ruta_pos != Vector3.INF:
		return {"pos": main.ruta_pos, "nombre": str(main.ruta_nombre)}
	var seg := get_tree().get_first_node_in_group("seguimiento_contrato")
	var d: Dictionary = seg.destino_actual() if seg and seg.has_method("destino_actual") else {}
	if d.has("pos"):
		return {"pos": d["pos"], "nombre": str(d.get("nombre", "CONTRATO"))}
	return {}
