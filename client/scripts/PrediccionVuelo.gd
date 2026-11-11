extends RefCounted

# ============================================================
#  PREDICCION DE LA NAVE PROPIA
#
#  El servidor vuela a 10 Hz y su estado llega con 100-200 ms de retraso:
#  pintando solo eso, el morro responde al raton tarde y a saltos, y un
#  sistema de vuelo semirrealista pierde justo lo que lo hace bueno, el
#  tacto. Asi que la nave PROPIA se vuela aqui con la misma fisica
#  (IFCS.gd, copia exacta de server/ifcs.js), con los mandos del fotograma,
#  y se pinta eso.
#
#  EL SERVIDOR SIGUE MANDANDO. Cada estado suyo trae el numero del ultimo
#  paquete de mandos que uso (ifcs.seq). Se busca en el historial propio el
#  instante que mejor se corresponde -desde que se envio ese paquete hasta
#  un poco despues: el servidor lo aplica en su siguiente tick- y la
#  diferencia se suma al estado de ahora (y a todo el historial, para no
#  contarla dos veces). Como las dos copias calculan lo mismo, esa
#  diferencia es pequeña: solo sale de que el servidor recibe los mandos
#  con retraso y a 10 Hz.
#
#  LO QUE SE VE NO SALTA: la correccion va al estado de golpe, pero en
#  pantalla se reparte en unos 150 ms (un desfase que se va apagando).
#  Si la diferencia es grande -el servidor ha movido la nave por su cuenta:
#  contacto con el suelo, un posado, un choque- se adopta su estado tal cual.
# ============================================================

const IFCS := preload("res://scripts/IFCS.gd")
const TERRENO := preload("res://scripts/PlanetTerrain.gd")
const OLAS := preload("res://scripts/OlasMar.gd")
const AMBIENTE := preload("res://scripts/AmbientePlaneta.gd")

# El viento sobre la nave: como server/viento.js (aire_viento, aire_turbulencia).
const VIENTO_MULT := 1.0
const TURBULENCIA_MULT := 1.0

# Mismas cifras que server.js (entornoIFCS y el contacto con el suelo).
const GRAVEDAD_HASTA := 14000.0
const GRAVEDAD_DESVANECE := 4000.0
const AIRE_ESCALA := 1000.0
const ATMO_CEILING := 3200.0
const LANDING_CLEARANCE := 3.0
# Metros bajo la capa de nubes de un gaseoso hasta su fondo de presion: el
# suelo del servidor alli (server/gas.js, PROF_FONDO). Si no coinciden, la
# prediccion choca con un suelo que el servidor no tiene.
const GAS_PROF_FONDO := 1600.0

# El desfase visual de una correccion se apaga con un MUELLE criticamente
# amortiguado, no con un decaimiento exponencial: el exponencial cambia la
# velocidad que se ve de golpe en el instante de la correccion (un tiron); el
# muelle arranca desde velocidad cero. Frecuencia propia (rad/s): se apaga en
# unos 4/W segundos.
const MUELLE_W := 9.0
# Y con tope de aceleracion: una correccion de un metro (normal a 140 m/s si
# el reloj se desvia unos milisegundos) arrancaba con w^2 * 1,1 = 89 m/s2, y
# sumada a la de los propulsores a fondo se veia como un tiron (banco
# ifcs_juego_real). Con el tope, las correcciones grandes tardan un poco mas.
const MUELLE_ACEL_MAX := 35.0
# Por encima de esto no se corrige: se adopta el estado del servidor.
const SALTO_POS := 12.0
const SALTO_ANGULO := deg_to_rad(20.0)
# Ventana del historial donde buscar el instante que corresponde a un
# paquete: desde un poco ANTES de enviarlo (el servidor puede haber integrado
# la mayor parte de su tick con el paquete anterior) hasta un tick y algo
# despues.
const VENTANA_ANTES := 0.12
const VENTANA := 0.25
const HISTORIAL_S := 2.0

var activa: bool = false
var e: Dictionary = {}
var cfg: Dictionary = IFCS.config_nueva()
var perfil: Dictionary = IFCS.PERFIL_BASE.duplicate(true)
# El perfil sin daños: el de fabrica hasta que el servidor manda el suyo
# (s_ifcs_perfil, con lo que el admin haya cambiado en las tablas).
var perfil_base: Dictionary = IFCS.PERFIL_BASE.duplicate(true)
var t: Dictionary = {}

var _acum: float = 0.0
# El estado del paso anterior: lo que se pinta es la mezcla entre los dos
# ultimos pasos segun lo que ha avanzado el reloj (_acum / PASO). Pintando
# solo el ultimo, un fotograma que cae entre dos pasos deja la nave quieta y
# el siguiente la adelanta doble: a 170 m/s, un tartamudeo de 3 m.
var _prev: Dictionary = {}
# Los mandos del fotograma anterior: en un fotograma largo (un paron del
# juego) el servidor ha seguido aplicando el ultimo paquete recibido, y eso
# es lo que la prediccion tiene que volar en el hueco.
var _mandos_antes: Dictionary = {}
# Reloj real del ultimo avance. La prediccion avanza con el tiempo REAL, no
# con el delta del motor: Godot 4 suaviza el delta (delta_smoothing), y tras
# un paron el delta no suma lo que de verdad ha pasado; el servidor si
# integra tiempo real, y la prediccion se quedaba 60-70 ms atras (11 m a
# 170 m/s).
var _ultimo_reloj: float = -1.0
var _reloj: float = 0.0
# [{"t": segundos locales, "e": copia del estado}]
var _hist: Array = []
var _desfase_pos := Vector3.ZERO
var _desfase_vel := Vector3.ZERO
var _desfase_rot := Quaternion.IDENTITY

# Para los bancos y la avionica: la ultima correccion aplicada.
var ultima_correccion := 0.0
var saltos := 0


func reloj() -> float:
	return Time.get_ticks_usec() / 1e6


# Arranca desde un estado del servidor (al entrar en vuelo manual).
func arranca(s: Dictionary) -> void:
	e = _estado_de(s)
	_prev = e.duplicate()
	_hist.clear()
	_acum = 0.0
	_ultimo_reloj = -1.0
	_desfase_pos = Vector3.ZERO
	_desfase_vel = Vector3.ZERO
	_desfase_rot = Quaternion.IDENTITY
	activa = true


func para() -> void:
	activa = false
	_hist.clear()


static func _estado_de(s: Dictionary) -> Dictionary:
	var e := IFCS.estado_nuevo(float(s.get("x", 0.0)), float(s.get("y", 0.0)), float(s.get("z", 0.0)),
		float(s.get("headingX", 0.0)), float(s.get("headingY", 0.0)), float(s.get("headingZ", 1.0)),
		float(s.get("upX", 0.0)), float(s.get("upY", 1.0)), float(s.get("upZ", 0.0)))
	e["vx"] = float(s.get("vx", 0.0))
	e["vy"] = float(s.get("vy", 0.0))
	e["vz"] = float(s.get("vz", 0.0))
	var i: Dictionary = s.get("ifcs", {}) if s.get("ifcs") is Dictionary else {}
	e["wp"] = float(i.get("wp", 0.0))
	e["wy"] = float(i.get("wy", 0.0))
	e["wr"] = float(i.get("wr", 0.0))
	e["boost"] = float(i.get("boost", 1.0))
	e["estres"] = float(i.get("estres", 0.0))
	e["inconsciente"] = float(i.get("inconsciente", 0.0))
	e["cruceroVel"] = float(i.get("cruceroVel", 0.0))
	e["hielo"] = float(i.get("hielo", 0.0))
	_ortonormaliza(e)
	return e


static func _ortonormaliza(e: Dictionary) -> void:
	var f := Vector3(e["fx"], e["fy"], e["fz"])
	var u := Vector3(e["ux"], e["uy"], e["uz"])
	if f.length_squared() < 0.5:
		f = Vector3(0, 0, 1)
	f = f.normalized()
	if absf(f.dot(u.normalized() if u.length_squared() > 0.1 else Vector3.UP)) > 0.99 or u.length_squared() < 0.1:
		u = Vector3.UP if absf(f.y) < 0.9 else Vector3.RIGHT
	var r := f.cross(u).normalized()
	u = r.cross(f).normalized()
	e["fx"] = f.x; e["fy"] = f.y; e["fz"] = f.z
	e["ux"] = u.x; e["uy"] = u.y; e["uz"] = u.z


# La configuracion del IFCS es del servidor: se copia tal cual.
func adopta_config(i: Dictionary) -> void:
	for k in ["modo", "desacoplado", "gsafe", "crucero", "nivelar", "asistido"]:
		if i.has(k):
			cfg[k] = i[k]
	cfg["limitador"] = float(i.get("limitador", 0.0))
	# Los daños de los sistemas de a bordo, igual que el servidor (vuelo.js):
	# cada eje empuja y gira lo que le dejan, y sin unidad inercial se vuela
	# desacoplado aunque el boton diga otra cosa.
	danos = i["danos"] if i.get("danos") is Dictionary else {}
	perfil = IFCS.con_danos(perfil_base.duplicate(true), danos)
	# El frio y la humedad del sitio (el hielo del casco, ifcs.js): solo el
	# servidor sabe del clima y del planeta, y los manda con cada estado. Su
	# hielo se adopta tal cual: cambia despacio (un 1 % por segundo como
	# mucho) y asi las dos copias integran lo mismo.
	frio = float(i.get("frio", 0.0))
	humedad = float(i.get("humedad", 0.0))
	# El modo combate (torretas.js en el servidor): los propulsores de
	# maniobra a plena potencia. Lo decide el servidor; se predice con el.
	combate = bool(i.get("combate", false))
	if activa and i.has("hielo") and not e.is_empty():
		e["hielo"] = float(i["hielo"])


# Los daños de los sistemas (paraClienteIFCS.danos en el servidor); vacio, sana.
var danos: Dictionary = {}
var frio := 0.0
var humedad := 0.0
var combate := false


# La configuracion con la que se vuela de verdad: la del piloto, salvo que sin
# unidad inercial no hay vuelo acoplado (como cfgVuelo en server/juego/vuelo.js).
func _cfg_vuelo() -> Dictionary:
	if bool(danos.get("desacoplado", false)) and not bool(cfg.get("desacoplado", false)):
		var c := cfg.duplicate()
		c["desacoplado"] = true
		return c
	return cfg


# Gravedad, aire y carga, como entornoIFCS() en server.js.
func entorno(planeta: Node3D, carga: float) -> Dictionary:
	# Hasta 1,5: la sobrecarga (cargaIFCS en el servidor) tambien pesa.
	var env := {"gx": 0.0, "gy": 0.0, "gz": 0.0, "densidad": 0.0, "carga": clampf(carga, 0.0, 1.5), "alt": -1.0,
		"combate": 1.0 if combate else 0.0}
	if planeta == null or not is_instance_valid(planeta):
		return env
	var dx := float(e["px"]) - planeta.global_position.x
	var dy := float(e["py"]) - planeta.global_position.y
	var dz := float(e["pz"]) - planeta.global_position.z
	var r := sqrt(dx * dx + dy * dy + dz * dz)
	if r < 1.0:
		return env
	var R := float(planeta.get("planet_radius")) if "planet_radius" in planeta else 7000.0
	var suelo := _suelo(planeta, Vector3(dx / r, dy / r, dz / r), R)
	var alt := r - suelo
	if alt > Ajustes.f("gravedad_alcance", GRAVEDAD_HASTA):
		return env
	var fade := clampf((Ajustes.f("gravedad_alcance", GRAVEDAD_HASTA) - alt) / Ajustes.f("gravedad_desvanece", GRAVEDAD_DESVANECE), 0.0, 1.0)
	var g := IFCS.G0 * (R / r) * (R / r) * fade
	env["gx"] = -dx / r * g
	env["gy"] = -dy / r * g
	env["gz"] = -dz / r * g
	if alt < ATMO_CEILING:
		env["densidad"] = maxf(0.0, exp(-maxf(0.0, alt) / Ajustes.f("aire_escala", AIRE_ESCALA)) - exp(-ATMO_CEILING / Ajustes.f("aire_escala", AIRE_ESCALA)))
		var v := _viento(planeta, Vector3(dx / r, dy / r, dz / r), alt)
		env["vientoX"] = v[0]
		env["vientoY"] = v[1]
		env["vientoZ"] = v[2]
		env["rafaga"] = v[3]
		env["cx"] = planeta.global_position.x
		env["cy"] = planeta.global_position.y
		env["cz"] = planeta.global_position.z
		env["frio"] = frio
		env["humedad"] = humedad
	env["alt"] = maxf(0.0, alt)
	env["_alt"] = alt
	env["_suelo"] = suelo
	env["_cx"] = planeta.global_position.x
	env["_cy"] = planeta.global_position.y
	env["_cz"] = planeta.global_position.z
	return env


# El viento en el sitio: [x, y, z (m/s, mundo), rafaga (m/s)]. LA MISMA CUENTA
# que Viento.en() en server/viento.js, con el viento del oleaje (OlasMar) y la
# tormenta de la comarca (AmbientePlaneta.clima_en, que es Clima.en). Si se
# separan, la prediccion corrige contra el servidor a cada paquete.
var _tormenta := 0.0
var _tormenta_t := -10.0

func _viento(planeta: Node3D, n: Vector3, alt: float) -> Array:
	var semilla: float = float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0
	var gas: bool = planeta.has_method("es_gaseoso") and planeta.es_gaseoso()
	var t_unix := reloj_servidor()
	var U: float = OLAS.viento(semilla, t_unix)
	var w: Vector3 = OLAS.ejes(semilla)[0]
	var wx := float(w.x)
	var wy := float(w.y)
	var wz := float(w.z)
	var d := wx * n.x + wy * n.y + wz * n.z
	var tx := wx - n.x * d
	var ty := wy - n.y * d
	var tz := wz - n.z * d
	var tl := sqrt(tx * tx + ty * ty + tz * tz)
	if tl > 1e-6:
		tx /= tl; ty /= tl; tz /= tl
	else:
		tx = 0.0; ty = 0.0; tz = 0.0
	# La tormenta de la comarca, una vez por segundo (el clima cambia en minutos).
	var ahora := reloj()
	if ahora - _tormenta_t > 1.0:
		_tormenta_t = ahora
		_tormenta = 0.0
		var extra: bool = bool(planeta.get("biomas_extra")) if planeta.get("biomas_extra") != null else false
		if extra:
			var c: Dictionary = AMBIENTE.clima_en(n, semilla, t_unix, true)
			_tormenta = maxf(maxf(float(c["tormenta"]), float(c["ventisca"])), 0.5 * float(c["llovizna"]))
	var a := maxf(0.0, alt)
	var tor := clampf(_tormenta, 0.0, 1.0)
	var perfil_v := (0.55 + 0.45 * OLAS._smooth(0.0, 250.0, a)) * (1.0 + a / 2500.0)
	var fuerza := U * perfil_v * OLAS._smooth(0.0, 0.25, tl) * (1.6 if gas else 1.0) * (1.0 + 0.8 * tor) * Ajustes.f("aire_viento", VIENTO_MULT)
	var raf := Ajustes.f("aire_turbulencia", TURBULENCIA_MULT) * 1.6 * (0.35 + 0.65 * exp(-a / 350.0)) \
		* (0.5 + U / 16.0) * (1.0 + 1.6 * tor) * (1.5 if gas else 1.0)
	return [tx * fuerza, ty * fuerza, tz * fuerza, raf]


# Reloj del servidor (s): las rafagas son funcion de el.
func reloj_servidor() -> float:
	var red = Engine.get_main_loop().root.get_node_or_null("/root/NetworkManager") if Engine.get_main_loop() is SceneTree else null
	var desfase: float = float(red.get("reloj_servidor_ms")) if red != null and red.get("reloj_servidor_ms") != null else 0.0
	return (Time.get_unix_time_from_system() * 1000.0 + desfase) / 1000.0


# Radio del suelo en `dir`: como getGroundRadius() del servidor, la cubierta
# de una ciudad o de una vivienda si se esta encima, y si no el terreno. (La
# misma cuenta que PilotFPSController._suelo_bajo.)
static func _suelo(planeta: Node3D, dir: Vector3, R: float) -> float:
	var red = planeta.get_node_or_null("/root/NetworkManager")
	var pid := str(planeta.get("player_id")) if "player_id" in planeta else ""
	if red != null and pid != "":
		for c in red.get_cities_for_planet(pid):
			if not (c is Dictionary):
				continue
			var n := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 0.0)), float(c.get("nz", 0.0)))
			if n.length_squared() < 0.001:
				continue
			var radio_plat := float(c.get("platformRadius", c.get("padRadius", 360.0)))
			if dir.dot(n.normalized()) >= cos(radio_plat / maxf(R, 1.0)):
				return float(c.get("deckRadius", R))
		for pu in red.get_puestos_for_planet(pid):
			if pu is Dictionary:
				var r_pu: float = red.suelo_de_puesto(pu, dir)
				if r_pu > 0.0:
					return r_pu
		var casas: Array = red.get_allanados_for_planet(pid)
		if not casas.is_empty() and not (planeta.has_method("es_gaseoso") and planeta.es_gaseoso()):
			# Viviendas: terreno allanado (NetworkManager.nivela_casas).
			return red.nivela_casas(casas, dir, R, TERRENO.surface_radius(dir, R,
				float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0,
				float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0))
	# Un gigante gaseoso: fuera de sus refinerias se baja por las nubes hasta
	# el fondo de presion (getGroundRadius, server/gas.js radioFondo).
	if planeta.has_method("es_gaseoso") and planeta.es_gaseoso():
		return planeta.radio_gas(R) - GAS_PROF_FONDO
	return TERRENO.surface_radius(dir, R,
		float(planeta.get("terrain_seed")) if "terrain_seed" in planeta else 0.0,
		float(planeta.get("sea_level")) if "sea_level" in planeta else 0.0)


# Avanza `delta` segundos en pasos fijos con los mandos de ahora.
func avanza(delta: float, mandos: Dictionary, env: Dictionary) -> void:
	if not activa:
		return
	var ahora := reloj()
	if _ultimo_reloj > 0.0:
		delta = clampf(ahora - _ultimo_reloj, 0.0, 0.5)
	_ultimo_reloj = ahora
	_acum += delta
	var con_antes := 0
	if not _mandos_antes.is_empty() and delta > IFCS.PASO * 2.5:
		# Todo el hueco menos el ultimo paso, con lo que tenia el servidor.
		con_antes = int((delta - IFCS.PASO) / IFCS.PASO)
	# El reloj del servidor al final de cada paso (las rafagas, ifcs.js).
	var t_srv := reloj_servidor()
	while _acum >= IFCS.PASO:
		_acum -= IFCS.PASO
		env["t"] = t_srv - _acum
		_prev = e.duplicate()
		var m: Dictionary = _mandos_antes if con_antes > 0 else mandos
		con_antes -= 1
		IFCS.paso(e, m, _cfg_vuelo(), perfil, env, IFCS.PASO, t)
		_contacto_suelo(env)
		_hist.append({"t": ahora - _acum, "e": e.duplicate()})
	while _hist.size() > 0 and ahora - float(_hist[0]["t"]) > HISTORIAL_S:
		_hist.pop_front()
	_mandos_antes = mandos
	# El desfase visual se apaga solo (muelle, integracion semiimplicita).
	var w := MUELLE_W
	var acel := -w * w * _desfase_pos - 2.0 * w * _desfase_vel
	if acel.length() > MUELLE_ACEL_MAX:
		acel = acel.normalized() * MUELLE_ACEL_MAX
	_desfase_vel += acel * delta
	_desfase_pos += _desfase_vel * delta
	_desfase_rot = _desfase_rot.slerp(Quaternion.IDENTITY, 1.0 - exp(-delta * w * 0.7))


# El mismo suelo que el servidor: no se atraviesa, y contra el se pierde la
# velocidad hacia dentro.
func _contacto_suelo(env: Dictionary) -> void:
	if not env.has("_alt"):
		return
	var cx: float = env["_cx"]
	var cy: float = env["_cy"]
	var cz: float = env["_cz"]
	var dx := float(e["px"]) - cx
	var dy := float(e["py"]) - cy
	var dz := float(e["pz"]) - cz
	var r := sqrt(dx * dx + dy * dy + dz * dz)
	var minimo := float(env["_suelo"]) + LANDING_CLEARANCE
	if r >= minimo or r < 1.0:
		return
	var nx := dx / r
	var ny := dy / r
	var nz := dz / r
	e["px"] = cx + nx * minimo
	e["py"] = cy + ny * minimo
	e["pz"] = cz + nz * minimo
	var vr := float(e["vx"]) * nx + float(e["vy"]) * ny + float(e["vz"]) * nz
	if vr < 0.0:
		e["vx"] = float(e["vx"]) - nx * vr
		e["vy"] = float(e["vy"]) - ny * vr
		e["vz"] = float(e["vz"]) - nz * vr


static func _pos(e: Dictionary) -> Vector3:
	return Vector3(e["px"], e["py"], e["pz"])


static func _base(e: Dictionary) -> Basis:
	var f := Vector3(e["fx"], e["fy"], e["fz"])
	var u := Vector3(e["ux"], e["uy"], e["uz"])
	# La misma base que ShipController._aplica_actitud: X es el lado izquierdo.
	return Basis(u.cross(f).normalized(), u, f).orthonormalized()


# Un estado del servidor: se cuadra la prediccion con el.
#   s             el estado de la nave tal cual llega
#   t_envio       cuando se envio el paquete de mandos que el servidor dice
#                 haber usado (FlightControls.envios), o -1 si no se sabe
func corrige(s: Dictionary, t_envio: float) -> void:
	var i: Dictionary = s.get("ifcs", {}) if s.get("ifcs") is Dictionary else {}
	adopta_config(i)
	var srv := _estado_de(s)
	# El instante del historial mas parecido dentro de la ventana.
	var mejor := -1
	var mejor_d := INF
	if t_envio > 0.0:
		for n in range(_hist.size()):
			var tn := float(_hist[n]["t"])
			if tn < t_envio - VENTANA_ANTES or tn > t_envio + VENTANA:
				continue
			var d := _pos(_hist[n]["e"]).distance_squared_to(_pos(srv))
			if d < mejor_d:
				mejor_d = d
				mejor = n
	if mejor < 0:
		# Sin historial con que comparar (recien arrancada, o el paquete es
		# demasiado viejo): se compara con el estado de ahora.
		_aplica_error(srv, e, true)
		return
	# ENTRE pasos, no el paso mas cercano: a 170 m/s dos pasos distan 2,8 m,
	# y quedarse con el mas cercano era un error de hasta 1,4 m que se
	# "corregia" en cada paquete.
	_aplica_error(srv, _interpolado(mejor, _pos(srv)), false)


# El estado del historial en el punto del tramo [n-1, n] o [n, n+1] mas
# cercano a `p`, interpolado.
func _interpolado(n: int, p: Vector3) -> Dictionary:
	var mejor: Dictionary = _hist[n]["e"]
	var mejor_d := _pos(mejor).distance_squared_to(p)
	for par in [[n - 1, n], [n, n + 1]]:
		if par[0] < 0 or par[1] >= _hist.size():
			continue
		var a: Dictionary = _hist[par[0]]["e"]
		var b: Dictionary = _hist[par[1]]["e"]
		var ab := _pos(b) - _pos(a)
		var l2 := ab.length_squared()
		if l2 < 1e-10:
			continue
		var u := clampf((p - _pos(a)).dot(ab) / l2, 0.0, 1.0)
		var x := _mezcla(a, b, u)
		var d := _pos(x).distance_squared_to(p)
		if d < mejor_d:
			mejor_d = d
			mejor = x
	return mejor


static func _mezcla(a: Dictionary, b: Dictionary, u: float) -> Dictionary:
	var x := a.duplicate()
	for k in ["px", "py", "pz", "vx", "vy", "vz", "wp", "wy", "wr"]:
		x[k] = float(a[k]) + (float(b[k]) - float(a[k])) * u
	var q := Quaternion(_base(a)).slerp(Quaternion(_base(b)), u)
	var bq := Basis(q)
	x["fx"] = bq.z.x; x["fy"] = bq.z.y; x["fz"] = bq.z.z
	x["ux"] = bq.y.x; x["uy"] = bq.y.y; x["uz"] = bq.y.z
	return x


func _aplica_error(srv: Dictionary, ref: Dictionary, contra_actual: bool) -> void:
	var err_p := _pos(srv) - _pos(ref)
	var b_srv := _base(srv)
	var b_ref := _base(ref)
	var q_err := (Quaternion(b_srv) * Quaternion(b_ref).inverse()).normalized()
	var angulo := q_err.get_angle()
	ultima_correccion = err_p.length()
	if err_p.length() > SALTO_POS or angulo > SALTO_ANGULO:
		# El servidor la ha movido por su cuenta: se adopta su estado.
		saltos += 1
		var cfg_antes := cfg.duplicate()
		arranca_desde(srv)
		cfg = cfg_antes
		return
	var err_v := Vector3(float(srv["vx"]) - float(ref["vx"]), float(srv["vy"]) - float(ref["vy"]), float(srv["vz"]) - float(ref["vz"]))
	var err_w := Vector3(float(srv["wp"]) - float(ref["wp"]), float(srv["wy"]) - float(ref["wy"]), float(srv["wr"]) - float(ref["wr"]))
	# Lo que no se predice bien (reservas, estres) se toma del servidor.
	for k in ["boost", "estres", "inconsciente"]:
		e[k] = srv[k]
	if contra_actual:
		# Sin referencia en el tiempo, solo se corrige una parte: el estado
		# del servidor es de hace un rato.
		err_p *= 0.3
		err_v *= 0.3
		q_err = Quaternion.IDENTITY.slerp(q_err, 0.3)
	_corrige_estado(e, err_p, err_v, err_w, q_err)
	if not _prev.is_empty():
		_corrige_estado(_prev, err_p, err_v, err_w, q_err)
	for h in _hist:
		_corrige_estado(h["e"], err_p, err_v, err_w, q_err)
	# En pantalla no se nota: el desfase lo esconde y se va apagando.
	_desfase_pos -= err_p
	_desfase_rot = (q_err.inverse() * _desfase_rot).normalized()


static func _corrige_estado(x: Dictionary, dp: Vector3, dv: Vector3, dw: Vector3, dq: Quaternion) -> void:
	x["px"] = float(x["px"]) + dp.x
	x["py"] = float(x["py"]) + dp.y
	x["pz"] = float(x["pz"]) + dp.z
	x["vx"] = float(x["vx"]) + dv.x
	x["vy"] = float(x["vy"]) + dv.y
	x["vz"] = float(x["vz"]) + dv.z
	x["wp"] = float(x["wp"]) + dw.x
	x["wy"] = float(x["wy"]) + dw.y
	x["wr"] = float(x["wr"]) + dw.z
	if not dq.is_equal_approx(Quaternion.IDENTITY):
		var f := dq * Vector3(x["fx"], x["fy"], x["fz"])
		var u := dq * Vector3(x["ux"], x["uy"], x["uz"])
		x["fx"] = f.x; x["fy"] = f.y; x["fz"] = f.z
		x["ux"] = u.x; x["uy"] = u.y; x["uz"] = u.z
		_ortonormaliza(x)


func arranca_desde(srv: Dictionary) -> void:
	e = srv.duplicate()
	_prev = e.duplicate()
	_hist.clear()
	_desfase_pos = Vector3.ZERO
	_desfase_vel = Vector3.ZERO
	_desfase_rot = Quaternion.IDENTITY
	activa = true


# Cuanto se ha avanzado hacia el proximo paso (0..1).
func _alfa() -> float:
	return clampf(_acum / IFCS.PASO, 0.0, 1.0)


# Lo que se pinta: entre los dos ultimos pasos, con el desfase de la ultima
# correccion. En doble precision hasta el final: son coordenadas de decenas
# de miles de metros.
func posicion_render_d() -> Array:
	var a := _alfa()
	var pr: Dictionary = _prev if not _prev.is_empty() else e
	return [
		float(pr["px"]) + (float(e["px"]) - float(pr["px"])) * a + _desfase_pos.x,
		float(pr["py"]) + (float(e["py"]) - float(pr["py"])) * a + _desfase_pos.y,
		float(pr["pz"]) + (float(e["pz"]) - float(pr["pz"])) * a + _desfase_pos.z,
	]


func posicion_render() -> Vector3:
	var p := posicion_render_d()
	return Vector3(p[0], p[1], p[2])


func base_render() -> Basis:
	var pr: Dictionary = _prev if not _prev.is_empty() else e
	var q := Quaternion(_base(pr)).slerp(Quaternion(_base(e)), _alfa())
	return Basis(_desfase_rot * q)


# La velocidad entre los dos ultimos pasos, al ritmo de la posicion que se
# pinta, pero SIN el desfase de las correcciones: la de la fisica.
func velocidad_render() -> Vector3:
	var pr: Dictionary = _prev if not _prev.is_empty() else e
	return Vector3(pr["vx"], pr["vy"], pr["vz"]).lerp(Vector3(e["vx"], e["vy"], e["vz"]), _alfa())


func velocidad() -> Vector3:
	return Vector3(e["vx"], e["vy"], e["vz"])
