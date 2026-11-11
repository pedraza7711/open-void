extends RefCounted

# ============================================================
#  IFCS -SISTEMA INTELIGENTE DE CONTROL DE VUELO-
#
#  COPIA EXACTA de server/ifcs.js: lee el comentario grande de alli para
#  saber que hace y por que (tambien el vuelo en el aire: sustentacion,
#  perdida, veleta, viento, rafagas y la ASISTENCIA). Esta copia existe para
#  PREDECIR la nave propia en el cliente -responder al mando en el mismo
#  fotograma, sin esperar los 100-200 ms que tarda el estado del servidor- y
#  el servidor sigue siendo quien manda: la prediccion se corrige hacia lo
#  que el dice (ver PrediccionVuelo.gd).
#
#  Cualquier cambio alli va aqui, en el mismo orden de operaciones, con
#  floats sueltos -Vector3 es de 32 bits y se separaria del servidor-. El
#  banco de paridad (server/tests/ifcs_paridad.js + tests/ifcs_paridad.gd)
#  compara trayectorias enteras.
#
#  El estado, los mandos y la configuracion son diccionarios con las MISMAS
#  claves que en JS.
# ============================================================

const G0 := 9.81
const GRAD := 180.0 / PI
const PASO := 1.0 / 60.0
const TAU := 0.30
const TAU_REAL := 0.90
const TAU_FRENO := 0.12
const RIGIDEZ_GIRO := 0.25
const ASISTIDO_TOPE := 0.80
const AERO_Q_DESDE := 0.15
const AERO_Q_HASTA := 0.60
const TURB_GIRO := 4.0
const NIVELA_ALFA := 3.0
const NIVELA_SENDA := 0.8
const MODOS := ["precision", "scm", "nav"]
const PROX_FRENADA := 0.6
const PROX_MINIMA := 1.5
const PROX_MARGEN := 2.0
# Los ultimos metros, despacio (ver PROX_ULTIMOS en ifcs.js).
const PROX_ULTIMOS := 0.2
const NIVELA_K := 2.5
const GIRO_MODO := {"precision": 0.45, "scm": 1.0, "nav": 0.6}
# Modo combate (torretas.js): factores de giro maximo, aceleracion de giro y
# blandura del control de giro.
const COMBATE_GIRO := 1.15
const COMBATE_ACEL := 1.6
const COMBATE_RIGIDEZ := 0.4
const TOL_POSITIVA := 5.0
const TOL_NEGATIVA := 2.5
const ESTRES_POR_G_POS := 0.07
const ESTRES_POR_G_NEG := 0.12
const RECUPERA := 0.20
const INCONSCIENTE_S := 3.5
# Averias que se notan en las manos, hielo en el casco y efecto suelo
# (20/10/2026): como AVERIA_*, HIELO_* y SUELO_* en ifcs.js.
const AVERIA_MOTOR_GIRO := 0.2
const AVERIA_ALA_ALABEO := 3.0
const AVERIA_COMPENSA := 0.6
# Masa a un lado (la gente en una ventanilla): ver ifcs.js AVERIA_CM_ALABEO.
const AVERIA_CM_ALABEO := 0.7
const HIELO_ACUMULA := 0.011
const HIELO_DERRITE := 0.02
const HIELO_FRIO_FUNDE := 0.25
const HIELO_SUBLIMA := 0.002
const HIELO_REENTRADA := 0.5
const HIELO_V_CALOR := 200.0
const HIELO_PESO := 0.25
const HIELO_SUST := 0.30
const HIELO_PERDIDA := 6.0
const HIELO_CD := 0.0004
const SUELO_SUST := 0.35
const SUELO_CDI := 0.6
const SUELO_COLCHON := 0.12

# La Cendal Laborer, una carguera de 38 m (ver PERFIL_BASE en ifcs.js).
const PERFIL_BASE := {
	"acel": {"adelante": 18.0, "atras": 10.0, "lateral": 8.0, "arriba": 18.0, "abajo": 9.0},
	"giro": {"cabeceo": 32.0, "guinada": 20.0, "alabeo": 60.0},
	"acelGiro": {"cabeceo": 55.0, "guinada": 35.0, "alabeo": 110.0},
	"vmax": {"precision": 25.0, "scm": 150.0, "nav": 330.0},
	"boost": 1.5,
	"boostDuracion": 8.0,
	"boostRecarga": 14.0,
	"gsafe": {"adelante": 7.0, "atras": 5.0, "lateral": 4.5, "arriba": 5.0, "abajo": 2.5},
	"pesoCarga": 0.4,
	"aero": {
		"vSust": 75.0, "alfaRef": 8.0, "alfaPerdida": 15.0, "anchoPerdida": 6.0, "plana": 0.6,
		"cd0": 0.0003, "cdi": 0.00008, "cdCanto": 0.006, "kLado": 0.0008,
		"kCabeceo": 2.0, "kGuinada": 1.5, "kDiedro": 0.6,
		"amortCabeceo": 1.5, "amortGuinada": 1.2, "amortAlabeo": 2.5,
		"caidaAla": 30.0, "envergadura": 28.0,
	},
}

# Rafagas: como RAF_* en ifcs.js.
const RAF_ONDAS := [260.0, 110.0, 47.0]
const RAF_AMP := [1.0, 0.75, 0.55]
const RAF_DERIVA := 5.0
const RAF_CRUDAS := [
	[0.62, 0.31, -0.72], [-0.18, 0.93, 0.33], [0.77, -0.41, 0.49],
	[-0.55, 0.12, 0.83], [0.29, -0.86, -0.42], [0.91, 0.37, 0.18],
	[0.08, 0.68, -0.73], [-0.81, -0.27, 0.52], [0.44, 0.59, 0.67],
	[0.71, -0.66, 0.24], [-0.35, -0.38, -0.86], [0.13, 0.97, -0.21],
	[-0.93, 0.21, -0.30], [0.52, 0.81, -0.26], [-0.24, -0.53, 0.81],
	[0.36, -0.14, -0.92], [-0.67, 0.72, 0.17], [0.87, 0.06, 0.49],
]
static var _raf_dirs: Array = _dirs_rafaga()
static var _raf_norma: float = 1.0 / sqrt((RAF_AMP[0] * RAF_AMP[0] + RAF_AMP[1] * RAF_AMP[1] + RAF_AMP[2] * RAF_AMP[2]) / 2.0)


static func _dirs_rafaga() -> Array:
	var r: Array = []
	for d in RAF_CRUDAS:
		var l: float = sqrt(float(d[0]) * float(d[0]) + float(d[1]) * float(d[1]) + float(d[2]) * float(d[2]))
		r.append([float(d[0]) / l, float(d[1]) / l, float(d[2]) / l])
	return r


static func perfil_de(parcial: Dictionary) -> Dictionary:
	var p: Dictionary = PERFIL_BASE.duplicate(true)
	for k in parcial:
		if p.has(k) and p[k] is Dictionary and parcial[k] is Dictionary:
			for k2 in parcial[k]:
				p[k][k2] = float(parcial[k][k2])
		else:
			p[k] = float(parcial[k])
	return p


# COPIA EXACTA de conDanos (server/ifcs.js): el perfil con los daños de los
# sistemas de a bordo. Sin daños (diccionario vacio) devuelve el mismo perfil.
static func con_danos(p: Dictionary, d: Dictionary) -> Dictionary:
	if d.is_empty():
		return p
	var q: Dictionary = p.duplicate(true)
	q["acel"]["adelante"] = float(q["acel"]["adelante"]) * _fd(d, "ade")
	q["acel"]["atras"] = float(q["acel"]["atras"]) * _fd(d, "atr")
	q["acel"]["lateral"] = float(q["acel"]["lateral"]) * _fd(d, "lat")
	q["acel"]["arriba"] = float(q["acel"]["arriba"]) * _fd(d, "arr")
	q["acel"]["abajo"] = float(q["acel"]["abajo"]) * _fd(d, "aba")
	q["giro"]["cabeceo"] = float(q["giro"]["cabeceo"]) * _fd(d, "cab")
	q["giro"]["guinada"] = float(q["giro"]["guinada"]) * _fd(d, "gui")
	q["giro"]["alabeo"] = float(q["giro"]["alabeo"]) * _fd(d, "ala")
	q["acelGiro"]["cabeceo"] = float(q["acelGiro"]["cabeceo"]) * _fd(d, "cab")
	q["acelGiro"]["guinada"] = float(q["acelGiro"]["guinada"]) * _fd(d, "gui")
	q["acelGiro"]["alabeo"] = float(q["acelGiro"]["alabeo"]) * _fd(d, "ala")
	var post := float(d.get("post", 1.0))
	q["boost"] = 1.0 + (float(q["boost"]) - 1.0) * (0.0 if post <= 0.0 else clampf(post, 0.01, 1.0))
	# Lo que tuerce la nave: centro de empuje de los motores y cada lado del casco.
	var mx := float(d.get("mx", 0.0))
	var a_b := clampf(float(d.get("alaB", 1.0)), 0.0, 1.0)
	var a_e := clampf(float(d.get("alaE", 1.0)), 0.0, 1.0)
	var cm := clampf(float(d.get("cm", 0.0)), -2.0, 2.0)
	if mx != 0.0 or a_b < 1.0 or a_e < 1.0 or cm != 0.0:
		q["averia"] = {"mx": mx, "alaB": a_b, "alaE": a_e, "cm": cm}
	return q


static func _fd(d: Dictionary, k: String) -> float:
	return clampf(float(d.get(k, 1.0)), 0.01, 1.0)


static func estado_nuevo(px: float, py: float, pz: float, fx: float, fy: float, fz: float, ux: float, uy: float, uz: float) -> Dictionary:
	return {
		"px": px, "py": py, "pz": pz, "vx": 0.0, "vy": 0.0, "vz": 0.0,
		"fx": fx, "fy": fy, "fz": fz, "ux": ux, "uy": uy, "uz": uz,
		"wp": 0.0, "wy": 0.0, "wr": 0.0,
		"boost": 1.0, "estres": 0.0, "inconsciente": 0.0,
		"cruceroVel": 0.0,
		"hielo": 0.0, "empA": 0.0,
	}


static func config_nueva() -> Dictionary:
	return {"modo": "scm", "desacoplado": false, "gsafe": true, "crucero": false, "nivelar": false, "asistido": false, "limitador": 0.0}


static func mandos_vacios() -> Dictionary:
	return {"cabeceo": 0.0, "guinada": 0.0, "alabeo": 0.0, "adelante": 0.0, "lateral": 0.0, "vertical": 0.0, "boost": false, "freno": false}


static func tope_velocidad(perfil: Dictionary, cfg: Dictionary) -> float:
	var vm: float = float(perfil["vmax"].get(cfg["modo"], perfil["vmax"]["scm"]))
	var lim := float(cfg["limitador"])
	return minf(vm, lim) if lim > 0.0 else vm


static func _clamp(v: float, a: float, b: float) -> float:
	return a if v < a else (b if v > b else v)


static func _suave(a: float, b: float, x: float) -> float:
	var t := _clamp((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


# Rodrigues, como _gira() en JS.
static func _gira(x: float, y: float, z: float, ax: float, ay: float, az: float, a: float) -> Array:
	var c := cos(a)
	var s := sin(a)
	var d := (ax * x + ay * y + az * z) * (1.0 - c)
	return [
		x * c + (ay * z - az * y) * s + ax * d,
		y * c + (az * x - ax * z) * s + ay * d,
		z * c + (ax * y - ay * x) * s + az * d,
	]


## Los seis canales de turbulencia (desviacion tipica 1): rafaga() en JS.
static func rafaga(x: float, y: float, z: float, t: float) -> Array:
	var out := [0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for c in 6:
		var s := 0.0
		for o in 3:
			var d: Array = _raf_dirs[c * 3 + o]
			var k: float = 2.0 * PI / float(RAF_ONDAS[o])
			s += float(RAF_AMP[o]) * sin(k * (float(d[0]) * x + float(d[1]) * y + float(d[2]) * z - RAF_DERIVA * t) + float(c * 3 + o) * 2.4)
		out[c] = s * _raf_norma
	return out


static func paso(e: Dictionary, m: Dictionary, cfg: Dictionary, p: Dictionary, env: Dictionary, h: float, t) -> void:
	var consciente: bool = float(e["inconsciente"]) <= 0.0
	var in_cab: float = float(m["cabeceo"]) if consciente else 0.0
	var in_gui: float = float(m["guinada"]) if consciente else 0.0
	var in_ala: float = float(m["alabeo"]) if consciente else 0.0
	var in_ade: float = float(m["adelante"]) if consciente else 0.0
	var in_lat: float = float(m["lateral"]) if consciente else 0.0
	var in_ver: float = float(m["vertical"]) if consciente else 0.0
	var boost_boton: bool = consciente and bool(m["boost"])
	var boost_pide: bool = boost_boton and float(e["boost"]) > 0.0
	var freno: bool = consciente and bool(m["freno"])
	var asistido: bool = bool(cfg.get("asistido", false))
	var hielo := _clamp(float(e.get("hielo", 0.0)), 0.0, 1.0)
	var masa := 1.0 + _clamp(float(env["carga"]), 0.0, 1.5) * float(p["pesoCarga"]) + hielo * Ajustes.f("hielo_peso", HIELO_PESO)
	var av: Dictionary = p["averia"] if p.get("averia") is Dictionary else {}

	var efx: float = e["fx"]
	var efy: float = e["fy"]
	var efz: float = e["fz"]
	var eux: float = e["ux"]
	var euy: float = e["uy"]
	var euz: float = e["uz"]
	var evx: float = e["vx"]
	var evy: float = e["vy"]
	var evz: float = e["vz"]

	# --- El aire: viento, rafagas y la velocidad respecto a el ---
	var ae: Dictionary = p["aero"]
	var v_sust := float(ae["vSust"])
	var alfa_ref := float(ae["alfaRef"])
	var alfa_perd_0 := float(ae["alfaPerdida"])
	var dens := float(env["densidad"])
	var rho := dens if dens > 0.0 else 0.0
	var alfa_perd := alfa_perd_0 - hielo * Ajustes.f("hielo_perdida", HIELO_PERDIDA)
	var env_alt := float(env.get("alt", -1.0))
	var ge := 0.0
	if rho > 0.0 and env_alt >= 0.0:
		var xs := 1.0 - _clamp(env_alt / (float(ae.get("envergadura", 28.0)) * 0.5), 0.0, 1.0)
		ge = xs * xs
	var wvx := 0.0
	var wvy := 0.0
	var wvz := 0.0
	var raf: Array = []
	var sg_raf := float(env.get("rafaga", 0.0)) if rho > 0.0 else 0.0
	if rho > 0.0:
		wvx = float(env.get("vientoX", 0.0))
		wvy = float(env.get("vientoY", 0.0))
		wvz = float(env.get("vientoZ", 0.0))
		if sg_raf > 0.0:
			raf = rafaga(float(e["px"]) - float(env.get("cx", 0.0)), float(e["py"]) - float(env.get("cy", 0.0)),
				float(e["pz"]) - float(env.get("cz", 0.0)), float(env.get("t", 0.0)))
			wvx += sg_raf * float(raf[0])
			wvy += sg_raf * float(raf[1])
			wvz += sg_raf * float(raf[2])
	var vax := evx - wvx
	var vay := evy - wvy
	var vaz := evz - wvz
	var va := sqrt(vax * vax + vay * vay + vaz * vaz)
	var r0x := efy * euz - efz * euy
	var r0y := efz * eux - efx * euz
	var r0z := efx * euy - efy * eux
	var aer_x := 0.0
	var aer_y := 0.0
	var aer_z := 0.0
	var m_p := 0.0
	var m_y := 0.0
	var m_r := 0.0
	var alfa := 0.0
	var beta := 0.0
	var perdida := 0.0
	var sust := 0.0
	var qn := 0.0
	var a_lift := 0.0
	if rho > 0.0 and va > 0.5:
		var vf := vax * efx + vay * efy + vaz * efz
		var vr := vax * r0x + vay * r0y + vaz * r0z
		var vu := vax * eux + vay * euy + vaz * euz
		var pl := sqrt(vf * vf + vu * vu)
		qn = rho * va * va / (v_sust * v_sust)
		var sin_b := vr / va
		beta = asin(_clamp(sin_b, -1.0, 1.0)) * GRAD
		var sin_a := 0.0
		var cos_a := 1.0
		if pl > 1e-6:
			sin_a = -vu / pl
			cos_a = vf / pl
			var a_rad := atan2(-vu, vf)
			alfa = a_rad * GRAD
			var abs_a := absf(alfa)
			var lin := alfa / alfa_ref
			var plana := float(ae["plana"]) * (alfa_perd_0 / alfa_ref) * sin(2.0 * a_rad)
			perdida = _suave(alfa_perd, alfa_perd + float(ae["anchoPerdida"]), abs_a)
			var L := lin * (1.0 - perdida) + plana * perdida
			L *= (1.0 - hielo * Ajustes.f("hielo_sustentacion", HIELO_SUST)) * (1.0 + ge * Ajustes.f("suelo_sustentacion", SUELO_SUST))
			if not av.is_empty():
				L *= (float(av.get("alaB", 1.0)) + float(av.get("alaE", 1.0))) * 0.5
			var a_l := G0 * rho * pl * pl / (v_sust * v_sust) * L / masa
			sust = a_l / G0
			a_lift = a_l
			var lx := (r0y * vaz - r0z * vay) / pl
			var ly := (r0z * vax - r0x * vaz) / pl
			var lz := (r0x * vay - r0y * vax) / pl
			aer_x += lx * a_l
			aer_y += ly * a_l
			aer_z += lz * a_l
			var fr := vf / va if vf > 0.0 else 0.0
			var cdt := float(ae["cd0"]) + hielo * Ajustes.f("hielo_resistencia", HIELO_CD) \
				+ float(ae["cdi"]) * L * L * (1.0 - ge * Ajustes.f("suelo_resistencia", SUELO_CDI)) + float(ae["cdCanto"]) * (1.0 - fr * fr)
			var kd := rho * cdt * va / masa
			aer_x -= kd * vax
			aer_y -= kd * vay
			aer_z -= kd * vaz
		var kl := rho * float(ae["kLado"]) * va * vr / masa
		aer_x -= kl * r0x
		aer_y -= kl * r0y
		aer_z -= kl * r0z
		var qa := minf(qn, 6.0)
		var a_trim := _clamp(alfa_ref * masa / maxf(qn, 0.05), 0.0, alfa_perd * 0.7) / GRAD
		m_p = -float(ae["kCabeceo"]) * qa * GRAD * (sin_a * cos(a_trim) - cos_a * sin(a_trim))
		m_y = float(ae["kGuinada"]) * qa * GRAD * sin_b
		# Diedro: derrapar a estribor alabea a babor (wr positivo).
		m_r = float(ae["kDiedro"]) * qa * GRAD * sin_b
		var dq := minf(rho * va / v_sust, 3.0)
		m_p -= float(ae["amortCabeceo"]) * dq * float(e["wp"])
		m_y -= float(ae["amortGuinada"]) * dq * float(e["wy"])
		m_r -= float(ae["amortAlabeo"]) * dq * float(e["wr"])
		if not raf.is_empty():
			var tg := sg_raf * Ajustes.f("aero_turb_giro", TURB_GIRO) * (0.15 + sqrt(qa))
			m_p += tg * float(raf[3])
			m_y += tg * float(raf[4]) * 0.6
			m_r += tg * float(raf[5]) + perdida * float(ae["caidaAla"]) * sqrt(qa) * float(raf[5])
	# Averias: empuje torcido y un lado que sustenta menos (ver ifcs.js).
	var m_av_y := 0.0
	var m_av_r := 0.0
	if not av.is_empty():
		m_av_y = -Ajustes.f("averia_motor_guinada", AVERIA_MOTOR_GIRO) * float(e.get("empA", 0.0)) * float(av.get("mx", 0.0))
		m_av_r = Ajustes.f("averia_ala_alabeo", AVERIA_ALA_ALABEO) * a_lift * (float(av.get("alaE", 1.0)) - float(av.get("alaB", 1.0)))
		if float(av.get("cm", 0.0)) != 0.0:
			m_av_r += Ajustes.f("averia_cm_alabeo", AVERIA_CM_ALABEO) * sqrt(float(env["gx"]) * float(env["gx"]) + float(env["gy"]) * float(env["gy"]) 				+ float(env["gz"]) * float(env["gz"])) * float(av.get("cm", 0.0))
		m_y += m_av_y
		m_r += m_av_r
	var aero_b := _suave(Ajustes.f("aero_q_desde", AERO_Q_DESDE), Ajustes.f("aero_q_hasta", AERO_Q_HASTA), qn) if rho > 0.0 else 0.0
	var b_real := 0.0 if asistido else aero_b

	# --- Giro ---
	# Modo combate (env.combate, ver paso() en ifcs.js).
	var cb := 1.0 if float(env.get("combate", 0.0)) > 0.0 else 0.0
	var gm: float = float(GIRO_MODO.get(cfg["modo"], 1.0)) * (1.0 + cb * (Ajustes.f("ifcs_combate_giro", COMBATE_GIRO) - 1.0))
	var ac := 1.0 + cb * (Ajustes.f("ifcs_combate_acel", COMBATE_ACEL) - 1.0)
	var D := PI / 180.0
	var giro: Dictionary = p["giro"]
	var acel_giro: Dictionary = p["acelGiro"]
	var obj_p := in_cab * float(giro["cabeceo"]) * gm
	var obj_y := in_gui * float(giro["guinada"]) * gm
	var obj_r := in_ala * float(giro["alabeo"]) * gm
	var egx := float(env["gx"])
	var egy := float(env["gy"])
	var egz := float(env["gz"])
	var gn := sqrt(egx * egx + egy * egy + egz * egz)
	if bool(cfg.get("nivelar", false)) and gn > 0.01:
		var tx := -egx / gn
		var ty := -egy / gn
		var tz := -egz / gn
		var sf := efx * tx + efy * ty + efz * tz
		var hx := efx - tx * sf
		var hy := efy - ty * sf
		var hz := efz - tz * sf
		var hl := sqrt(hx * hx + hy * hy + hz * hz)
		if hl < 0.05:
			var su := eux * tx + euy * ty + euz * tz
			hx = -(eux - tx * su); hy = -(euy - ty * su); hz = -(euz - tz * su)
			hl = sqrt(hx * hx + hy * hy + hz * hz)
			if hl == 0.0:
				hl = 1.0
		hx /= hl; hy /= hl; hz /= hl
		var wx0 := 0.5 * ((efy * hz - efz * hy) + (euy * tz - euz * ty))
		var wy0 := 0.5 * ((efz * hx - efx * hz) + (euz * tx - eux * tz))
		var wz0 := 0.5 * ((efx * hy - efy * hx) + (eux * ty - euy * tx))
		var K := Ajustes.f("ifcs_nivelar", NIVELA_K) * 180.0 / PI
		if in_cab == 0.0:
			obj_p = _clamp(K * (wx0 * r0x + wy0 * r0y + wz0 * r0z), -float(giro["cabeceo"]) * gm, float(giro["cabeceo"]) * gm)
			if b_real > 0.0:
				var vv0 := sqrt(evx * evx + evy * evy + evz * evz)
				var senda := asin(_clamp((evx * tx + evy * ty + evz * tz) / vv0, -1.0, 1.0)) * GRAD if vv0 > 0.5 else 0.0
				var a_trim_n := _clamp(alfa_ref * masa / maxf(qn, 0.05), 0.0, alfa_perd * 0.7)
				var a_pide := a_trim_n + _clamp(-Ajustes.f("ifcs_nivelar_senda", NIVELA_SENDA) * senda, -6.0, 6.0)
				var obj_s := _clamp(Ajustes.f("ifcs_nivelar_alfa", NIVELA_ALFA) * (a_pide - alfa), -float(giro["cabeceo"]) * gm, float(giro["cabeceo"]) * gm)
				obj_p = obj_p * (1.0 - b_real) + obj_s * b_real
		if in_ala == 0.0:
			obj_r = _clamp(-K * (wx0 * efx + wy0 * efy + wz0 * efz), -float(giro["alabeo"]) * gm, float(giro["alabeo"]) * gm)
		if in_gui == 0.0:
			obj_y = _clamp(-K * (wx0 * eux + wy0 * euy + wz0 * euz), -float(giro["guinada"]) * gm, float(giro["guinada"]) * gm)
	var rig := 0.0 if asistido else Ajustes.f("ifcs_rigidez_giro", RIGIDEZ_GIRO) * (Ajustes.f("ifcs_combate_rigidez", COMBATE_RIGIDEZ) if cb > 0.0 else 1.0)
	if asistido and not av.is_empty():
		var fuga := (1.0 - Ajustes.f("averia_asistido_compensa", AVERIA_COMPENSA)) * Ajustes.f("ifcs_rigidez_giro", RIGIDEZ_GIRO)
		obj_y += m_av_y * fuga
		obj_r += m_av_r * fuga
	e["wp"] = _eje_giro(float(e["wp"]), obj_p, m_p, float(acel_giro["cabeceo"]) * ac, h, rig)
	e["wy"] = _eje_giro(float(e["wy"]), obj_y, m_y, float(acel_giro["guinada"]) * ac, h, rig)
	e["wr"] = _eje_giro(float(e["wr"]), obj_r, m_r, float(acel_giro["alabeo"]) * ac, h, rig)
	var wp: float = e["wp"]
	var wy: float = e["wy"]
	var wr: float = e["wr"]

	var fx := efx
	var fy := efy
	var fz := efz
	var ux := eux
	var uy := euy
	var uz := euz
	if wr != 0.0:
		var r := _gira(ux, uy, uz, fx, fy, fz, -wr * D * h)
		ux = r[0]; uy = r[1]; uz = r[2]
	var rx := fy * uz - fz * uy
	var ry := fz * ux - fx * uz
	var rz := fx * uy - fy * ux
	if wp != 0.0:
		var a := wp * D * h
		var f2 := _gira(fx, fy, fz, rx, ry, rz, a)
		var u2 := _gira(ux, uy, uz, rx, ry, rz, a)
		fx = f2[0]; fy = f2[1]; fz = f2[2]
		ux = u2[0]; uy = u2[1]; uz = u2[2]
	if wy != 0.0:
		var f3 := _gira(fx, fy, fz, ux, uy, uz, -wy * D * h)
		fx = f3[0]; fy = f3[1]; fz = f3[2]
	var lf := sqrt(fx * fx + fy * fy + fz * fz)
	fx /= lf; fy /= lf; fz /= lf
	rx = fy * uz - fz * uy
	ry = fz * ux - fx * uz
	rz = fx * uy - fy * ux
	var lr := sqrt(rx * rx + ry * ry + rz * rz)
	rx /= lr; ry /= lr; rz /= lr
	ux = ry * fz - rz * fy
	uy = rz * fx - rx * fz
	uz = rx * fy - ry * fx
	e["fx"] = fx; e["fy"] = fy; e["fz"] = fz
	e["ux"] = ux; e["uy"] = uy; e["uz"] = uz

	var vx := evx
	var vy := evy
	var vz := evz
	var gx := egx
	var gy := egy
	var gz := egz
	var exx := gx + aer_x
	var exy := gy + aer_y
	var exz := gz + aer_z

	var acel: Dictionary = p["acel"]
	var mb := (float(p["boost"]) if boost_pide else 1.0) / masa
	var lim_ade := float(acel["adelante"]) * mb
	var lim_atr := float(acel["atras"]) * mb
	var lim_lat := float(acel["lateral"]) * mb
	var lim_arr := float(acel["arriba"]) * mb
	var lim_aba := float(acel["abajo"]) * mb
	if bool(cfg["gsafe"]):
		var gs: Dictionary = p["gsafe"]
		lim_ade = minf(lim_ade, float(gs["adelante"]) * G0)
		lim_atr = minf(lim_atr, float(gs["atras"]) * G0)
		lim_lat = minf(lim_lat, float(gs["lateral"]) * G0)
		lim_arr = minf(lim_arr, float(gs["arriba"]) * G0)
		lim_aba = minf(lim_aba, float(gs["abajo"]) * G0)

	var tope := tope_velocidad(p, cfg)
	if asistido and rho > 0.0:
		tope *= Ajustes.f("ifcs_asistido_tope", ASISTIDO_TOPE)
	var tau := Ajustes.f("ifcs_respuesta", TAU) if asistido else Ajustes.f("ifcs_respuesta_real", TAU_REAL)
	var qx: float
	var qy: float
	var qz: float
	if freno:
		qx = -vx / Ajustes.f("ifcs_respuesta_freno", TAU_FRENO) - exx
		qy = -vy / Ajustes.f("ifcs_respuesta_freno", TAU_FRENO) - exy
		qz = -vz / Ajustes.f("ifcs_respuesta_freno", TAU_FRENO) - exz
		e["cruceroVel"] = 0.0
	elif not bool(cfg["desacoplado"]):
		var d_ade: float
		if bool(cfg["crucero"]):
			e["cruceroVel"] = _clamp(float(e["cruceroVel"]) + in_ade * lim_ade * h, -tope * 0.5, tope)
			d_ade = e["cruceroVel"]
		else:
			d_ade = in_ade * tope
		# VERTICAL: con gravedad, por la vertical del sitio (ver ifcs.js).
		var gv := sqrt(gx * gx + gy * gy + gz * gz)
		var vux := ux
		var vuy := uy
		var vuz := uz
		if gv > 0.01:
			vux = -gx / gv
			vuy = -gy / gv
			vuz = -gz / gv
		var dx := fx * d_ade + rx * in_lat * tope + vux * in_ver * tope
		var dy := fy * d_ade + ry * in_lat * tope + vuy * in_ver * tope
		var dz := fz * d_ade + rz * in_lat * tope + vuz * in_ver * tope
		var ld := sqrt(dx * dx + dy * dy + dz * dz)
		if ld > tope:
			dx *= tope / ld; dy *= tope / ld; dz *= tope / ld
		var gg := sqrt(gx * gx + gy * gy + gz * gz)
		var alt := float(env.get("alt", -1.0))
		if alt >= 0.0 and gg > 0.01:
			var bx := gx / gg
			var by := gy / gg
			var bz := gz / gg
			var baja := dx * bx + dy * by + dz * bz
			var frenada := maxf(2.0, lim_arr - gg) * Ajustes.f("ifcs_prox_frenada", PROX_FRENADA)
			var v_baja := maxf(0.0, vx * bx + vy * by + vz * bz)
			var hueco := alt - Ajustes.f("ifcs_prox_margen", PROX_MARGEN) - v_baja * tau
			var max_baja := maxf(Ajustes.f("ifcs_prox_minima", PROX_MINIMA), sqrt(2.0 * frenada * maxf(0.0, hueco)))
			max_baja = minf(max_baja, maxf(Ajustes.f("ifcs_prox_minima", PROX_MINIMA),
				Ajustes.f("ifcs_prox_ultimos", PROX_ULTIMOS) * (alt - Ajustes.f("ifcs_prox_margen", PROX_MARGEN))))
			if baja > max_baja:
				dx -= bx * (baja - max_baja); dy -= by * (baja - max_baja); dz -= bz * (baja - max_baja)
		# La correccion se recorta ENTERA si algun propulsor no da; REALISTA
		# volando como avion deja lo lateral y lo vertical al casco, y no
		# adivina el aire (ver ifcs.js).
		var cx0 := (dx - vx) / tau
		var cy0 := (dy - vy) / tau
		var cz0 := (dz - vz) / tau
		var c_a := cx0 * fx + cy0 * fy + cz0 * fz
		var c_l := (cx0 * rx + cy0 * ry + cz0 * rz) * (1.0 - b_real)
		var c_v := (cx0 * ux + cy0 * uy + cz0 * uz) * (1.0 - b_real)
		var kx := exx if asistido else gx
		var ky := exy if asistido else gy
		var kz := exz if asistido else gz
		var g_a := -(exx * fx + exy * fy + exz * fz)
		var g_l := -(kx * rx + ky * ry + kz * rz) * (1.0 - b_real)
		var g_v := -(kx * ux + ky * uy + kz * uz) * (1.0 - b_real)
		var s := 1.0
		s = _cabe(s, c_a, g_a, lim_ade, lim_atr)
		s = _cabe(s, c_l, g_l, lim_lat, lim_lat)
		s = _cabe(s, c_v, g_v, lim_arr, lim_aba)
		var p_l := in_lat * lim_lat * b_real
		var p_v := (in_ver * lim_arr if in_ver >= 0.0 else in_ver * lim_aba) * b_real
		var q_a := c_a * s + g_a
		var q_l := c_l * s + g_l + p_l
		var q_v := c_v * s + g_v + p_v
		qx = fx * q_a + rx * q_l + ux * q_v
		qy = fy * q_a + ry * q_l + uy * q_v
		qz = fz * q_a + rz * q_l + uz * q_v
	else:
		var b_ade := in_ade * lim_ade if in_ade >= 0.0 else in_ade * lim_atr
		var b_lat := in_lat * lim_lat
		var b_ver := in_ver * lim_arr if in_ver >= 0.0 else in_ver * lim_aba
		qx = fx * b_ade + rx * b_lat + ux * b_ver - gx * (1.0 - b_real)
		qy = fy * b_ade + ry * b_lat + uy * b_ver - gy * (1.0 - b_real)
		qz = fz * b_ade + rz * b_lat + uz * b_ver - gz * (1.0 - b_real)

	var a_ade := qx * fx + qy * fy + qz * fz
	var a_lat := qx * rx + qy * ry + qz * rz
	var a_ver := qx * ux + qy * uy + qz * uz
	a_ade = _clamp(a_ade, -lim_atr, lim_ade)
	a_lat = _clamp(a_lat, -lim_lat, lim_lat)
	a_ver = _clamp(a_ver, -lim_aba, lim_arr)
	# El colchon de aire cerca del suelo (ver ifcs.js).
	var colchon := ge * Ajustes.f("suelo_colchon", SUELO_COLCHON) * maxf(0.0, a_ver)

	var ax := fx * a_ade + rx * a_lat + ux * (a_ver + colchon) + exx
	var ay := fy * a_ade + ry * a_lat + uy * (a_ver + colchon) + exy
	var az := fz * a_ade + rz * a_lat + uz * (a_ver + colchon) + exz
	vx += ax * h
	vy += ay * h
	vz += az * h
	e["vx"] = vx; e["vy"] = vy; e["vz"] = vz
	e["px"] = float(e["px"]) + vx * h
	e["py"] = float(e["py"]) + vy * h
	e["pz"] = float(e["pz"]) + vz * h
	e["empA"] = maxf(0.0, a_ade)

	# --- Hielo en el casco (ver ifcs.js) ---
	var d_h: float
	if rho > 0.0:
		var frio := _clamp(float(env.get("frio", 0.0)), 0.0, 1.0)
		var hum := _clamp(float(env.get("humedad", 0.0)), 0.0, 1.0)
		d_h = Ajustes.f("hielo_acumula", HIELO_ACUMULA) * frio * (0.3 + 0.7 * hum) * (0.4 + 0.6 * minf(1.0, va / 120.0)) * (1.0 - 0.5 * hielo) \
			- Ajustes.f("hielo_derrite", HIELO_DERRITE) * maxf(0.0, 1.0 - frio / HIELO_FRIO_FUNDE)
		var calor := (va - Ajustes.f("hielo_v_calor", HIELO_V_CALOR)) / 100.0
		if calor > 0.0:
			d_h -= Ajustes.f("hielo_reentrada", HIELO_REENTRADA) * sqrt(rho) * calor * calor
	else:
		d_h = -Ajustes.f("hielo_sublima", HIELO_SUBLIMA)
	e["hielo"] = _clamp(hielo + d_h * h, 0.0, 1.0)

	var empujando := absf(a_ade) + absf(a_lat) + absf(a_ver) > 1.0
	if boost_pide and empujando:
		e["boost"] = maxf(0.0, float(e["boost"]) - h / float(p["boostDuracion"]))
	elif not boost_boton:
		e["boost"] = minf(1.0, float(e["boost"]) + h / float(p["boostRecarga"]))

	var p_ade := (a_ade + aer_x * fx + aer_y * fy + aer_z * fz) / G0
	var p_lat := (a_lat + aer_x * rx + aer_y * ry + aer_z * rz) / G0
	var p_ver := (a_ver + colchon + aer_x * ux + aer_y * uy + aer_z * uz) / G0
	var estres: float = e["estres"]
	if p_ver > Ajustes.f("g_tolerancia_pos", TOL_POSITIVA):
		estres += (p_ver - Ajustes.f("g_tolerancia_pos", TOL_POSITIVA)) * Ajustes.f("g_estres_pos", ESTRES_POR_G_POS) * h
	elif p_ver < -Ajustes.f("g_tolerancia_neg", TOL_NEGATIVA):
		estres += (-Ajustes.f("g_tolerancia_neg", TOL_NEGATIVA) - p_ver) * Ajustes.f("g_estres_neg", ESTRES_POR_G_NEG) * h
	else:
		estres = maxf(0.0, estres - Ajustes.f("g_recuperacion", RECUPERA) * h)
	e["estres"] = estres
	if float(e["inconsciente"]) > 0.0:
		e["inconsciente"] = maxf(0.0, float(e["inconsciente"]) - h)
		if float(e["inconsciente"]) <= 0.0:
			e["estres"] = 0.6
	elif float(e["estres"]) >= 1.0:
		e["estres"] = 1.0
		e["inconsciente"] = Ajustes.f("g_inconsciente_s", INCONSCIENTE_S)

	if t != null:
		t["gAde"] = p_ade
		t["gLat"] = p_lat
		t["gVer"] = p_ver
		t["empAde"] = a_ade / (float(acel["adelante"]) / masa) if a_ade >= 0.0 else a_ade / (float(acel["atras"]) / masa)
		t["empLat"] = a_lat / (float(acel["lateral"]) / masa)
		t["empVer"] = a_ver / (float(acel["arriba"]) / masa) if a_ver >= 0.0 else a_ver / (float(acel["abajo"]) / masa)
		t["boosting"] = boost_pide and empujando
		t["tope"] = tope
		t["vAde"] = vx * fx + vy * fy + vz * fz
		t["vLat"] = vx * rx + vy * ry + vz * rz
		t["vVer"] = vx * ux + vy * uy + vz * uz
		t["alfa"] = alfa
		t["beta"] = beta
		t["perdida"] = perdida
		t["sust"] = sust
		t["aero"] = aero_b
		t["vAire"] = va
		t["rafaga"] = sg_raf
		t["vientoAde"] = wvx * fx + wvy * fy + wvz * fz
		t["vientoLat"] = wvx * rx + wvy * ry + wvz * rz
		t["vientoVer"] = wvx * ux + wvy * uy + wvz * uz
		t["hielo"] = e["hielo"]
		t["suelo"] = ge
		t["avGui"] = m_av_y
		t["avAla"] = m_av_r


# Un eje de giro (ver _ejeGiro en ifcs.js).
static func _eje_giro(w: float, obj: float, aero: float, amax: float, h: float, rig: float) -> float:
	var c := (obj - w) / rig if rig > 0.0 else (obj - w) / h - aero
	return w + (_clamp(c, -amax, amax) + aero) * h


static func avanza(e: Dictionary, m: Dictionary, cfg: Dictionary, p: Dictionary, env: Dictionary, dt: float, t) -> void:
	var resto := dt
	var t0 := float(env.get("t", 0.0))
	while resto > 1e-9:
		var h := minf(PASO, resto)
		paso(e, m, cfg, p, env, h, t)
		resto -= h
		env["t"] = t0 + (dt - resto)
	env["t"] = t0


# Cuanto de la correccion `c` cabe en un eje con la compensacion `g` puesta
# (ver _cabe en ifcs.js).
static func _cabe(s: float, c: float, g: float, hi: float, lo: float) -> float:
	var f := 1.0
	if c > 1e-9:
		f = (hi - g) / c
	elif c < -1e-9:
		f = (-lo - g) / c
	return maxf(0.0, minf(s, f))
