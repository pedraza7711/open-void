extends RefCounted

# ============================================================
#  ANIMATICAS: LAS CUENTAS DE UN PLANO
#
#  Una animatica (DirectorModo.gd) es una lista de PLANOS que se ruedan uno
#  detras de otro, con corte seco entre ellos. Cada plano es un movimiento de
#  camara. Aqui solo estan las cuentas -puras, sin escena-, para poder
#  probarlas en un banco (tests/animatica_curva.gd) y para que el render a
#  fotogramas fijos de exactamente lo mismo que la vista previa.
#
#  TIPOS DE PLANO
#    libre    la camara pasa por los PUNTOS que se marcaron, a sus tiempos.
#    seguir   igual, pero los puntos van en el marco del OBJETIVO (una nave o
#             un piloto): la camara viaja con el, como montada o como un dron
#             que lo acompaña.
#             Sin puntos, es una camara de persecucion que se elige con
#             numeros (distancia, altura, angulo alrededor, mira, zum).
#    orbita   la camara gira alrededor del objetivo mirandolo: radio, altura,
#             vueltas por minuto y duracion.
#
#  UN PUNTO: t (segundos desde el inicio del plano), pos [x,y,z] y rot
#  [x,y,z,w] en el marco del ancla (el planeta, el espacio o el objetivo),
#  fov en grados, y el desenfoque: foco y prof (metros), intensidad (0..1) y
#  dof (bool, desenfocar el fondo).
#
#  ENTRE PUNTOS: la posicion, el giro y los numeros siguen curvas cubicas que
#  pasan por cada punto a su tiempo (Catmull-Rom con tiempos no uniformes), asi
#  que la camara no frena en seco en cada punto. Con `suave`, el plano entero
#  arranca y acaba despacio.
# ============================================================

#  TOMAS (fase 2): lo que hicieron los ACTORES -naves, pilotos- mientras un admin
#  jugaba, para repetirlo identico en cada ensayo y en el render. Una toma:
#    {nombre, ancla, inicio, actores: {id: {nombre, tipo, anims: [nombres], muestras}}}
#  `inicio`: segundo de la animatica en que empieza. Cada muestra, en el marco del
#  ancla (el planeta en que se grabo):
#    [t, x, y, z, qx, qy, qz, qw, visible (0/1), animacion (indice en anims o -1), pos. de la animacion,
#     y en las naves (desde el 25/10) vx, vy, vz, vw: el giro de su VisualPivot respecto a la raiz]

#  ESCENARIO Y MONTAJE (fase 3)
#    an.escenario = {sol: {activo, altura, rumbo, ancla, ref:[x,y,z]}, nubes (-1 o 0..1),
#                    temporal (-1 o 0..1), nombres (bool), bandas (0, 1.85, 2.0, 2.39)}
#    plano.montaje = {entra (s de fundido desde negro), sale (s de fundido a negro),
#                     rotulos: [{texto, desde, hasta, pos, tam}],
#                     voz: {texto, voz, desde, dura, archivo}}

const NUMEROS := ["fov", "foco", "prof", "intensidad"]
const POSICIONES := ["abajo", "centro", "arriba", "abajo_izq"]
# Los efectos que puede llevar el guion de una animatica (DirectorModo._efecto).
const EFECTOS := ["hiper_entrada", "hiper_tunel", "hiper_salida", "hiper_para",
	"arma_disparo", "arma_fogonazo", "arma_recarga", "arma_golpe", "arma_apunta", "arma_suelta",
	"misil", "laser", "explosion"]
const FUNDIDO_ROTULO := 0.4
const DE_SERIE := {"fov": 70.0, "foco": 20.0, "prof": 15.0, "intensidad": 0.12}


static func v3(a) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2])) if a is Array and a.size() >= 3 else Vector3.ZERO


static func q(a) -> Quaternion:
	if a is Array and a.size() >= 4:
		var r := Quaternion(float(a[0]), float(a[1]), float(a[2]), float(a[3]))
		return r.normalized() if r.length_squared() > 1e-12 else Quaternion.IDENTITY
	return Quaternion.IDENTITY


static func punto_de(xf: Transform3D, t: float, fov: float, dof: Dictionary = {}) -> Dictionary:
	var r := xf.basis.orthonormalized().get_rotation_quaternion()
	return {"t": t, "pos": [xf.origin.x, xf.origin.y, xf.origin.z], "rot": [r.x, r.y, r.z, r.w], "fov": fov,
		"foco": float(dof.get("foco", DE_SERIE["foco"])), "prof": float(dof.get("prof", DE_SERIE["prof"])),
		"intensidad": float(dof.get("intensidad", DE_SERIE["intensidad"])), "dof": bool(dof.get("dof", false))}


# Lo que dura un plano: hasta su ultimo punto (un plano de un solo punto, el
# tiempo que diga `duracion`), o la duracion de la orbita.
static func duracion(plano: Dictionary) -> float:
	if str(plano.get("tipo", "libre")) == "orbita":
		return maxf(float(plano.get("duracion", 6.0)), 0.1)
	var pts: Array = plano.get("puntos", [])
	if pts.size() < 2:
		return maxf(float(plano.get("duracion", 3.0)), 0.1)
	return maxf(float(pts[pts.size() - 1]["t"]), 0.1)


static func duracion_total(an: Dictionary) -> float:
	var s := 0.0
	for p in an.get("planos", []):
		s += duracion(p)
	return s


# En que plano cae el instante t de la animatica entera: {i, t} o {i: -1}.
static func plano_en(an: Dictionary, t: float) -> Dictionary:
	var planos: Array = an.get("planos", [])
	var acum := 0.0
	for i in range(planos.size()):
		var d := duracion(planos[i])
		if t < acum + d or i == planos.size() - 1:
			return {"i": i, "t": clampf(t - acum, 0.0, d)}
		acum += d
	return {"i": -1, "t": 0.0}


# Suavizado de entrada y salida del plano entero: mismo recorrido, misma
# duracion, pero arranca y llega despacio.
static func tiempo_suave(t: float, dur: float) -> float:
	if dur <= 0.0:
		return t
	var u := clampf(t / dur, 0.0, 1.0)
	return dur * (u * u * (3.0 - 2.0 * u))


# El estado de la camara en el instante t de un plano de puntos, en el marco
# del ancla: {xf, fov, foco, prof, intensidad, dof}.
static func evalua(plano: Dictionary, t: float) -> Dictionary:
	var pts: Array = plano.get("puntos", [])
	if pts.is_empty():
		return {}
	if bool(plano.get("suave", false)):
		t = tiempo_suave(t, duracion(plano))
	if pts.size() == 1 or t <= float(pts[0]["t"]):
		return _estado(pts[0])
	var n := pts.size()
	if t >= float(pts[n - 1]["t"]):
		return _estado(pts[n - 1])
	var k := 0
	while k < n - 2 and t >= float(pts[k + 1]["t"]):
		k += 1
	var a: Dictionary = pts[k]
	var b: Dictionary = pts[k + 1]
	# Los vecinos de fuera del tramo; en los extremos, se refleja el tramo.
	var pre: Dictionary = pts[k - 1] if k > 0 else a
	var post: Dictionary = pts[k + 2] if k + 2 < n else b
	var ta := float(a["t"])
	var tb := float(b["t"])
	var w := (t - ta) / maxf(tb - ta, 1e-6)
	# Tiempos relativos al inicio del tramo, como los pide cubic_interpolate_in_time.
	var t_b := tb - ta
	var t_pre := (float(pre["t"]) - ta) if k > 0 else -t_b
	var t_post := (float(post["t"]) - ta) if k + 2 < n else 2.0 * t_b
	var pa := v3(a["pos"])
	var pb := v3(b["pos"])
	var ppre := v3(pre["pos"]) if k > 0 else pa - (pb - pa)
	var ppost := v3(post["pos"]) if k + 2 < n else pb + (pb - pa)
	var pos := pa.cubic_interpolate_in_time(pb, ppre, ppost, w, t_b, t_pre, t_post)
	var qa := q(a["rot"])
	var qb := q(b["rot"])
	# Siempre por el camino corto.
	if qa.dot(qb) < 0.0:
		qb = -qb
	var qpre := q(pre["rot"]) if k > 0 else qa
	var qpost := q(post["rot"]) if k + 2 < n else qb
	if qpre.dot(qa) < 0.0:
		qpre = -qpre
	if qpost.dot(qb) < 0.0:
		qpost = -qpost
	var rot := qa.spherical_cubic_interpolate_in_time(qb, qpre, qpost, w, t_b, t_pre, t_post).normalized()
	var out := {"xf": Transform3D(Basis(rot), pos), "dof": bool(a.get("dof", false)) if w < 0.5 else bool(b.get("dof", false))}
	for c in NUMEROS:
		var va := float(a.get(c, DE_SERIE[c]))
		var vb := float(b.get(c, DE_SERIE[c]))
		var vpre := float(pre.get(c, va)) if k > 0 else va - (vb - va)
		var vpost := float(post.get(c, vb)) if k + 2 < n else vb + (vb - va)
		out[c] = cubic_interpolate_in_time(va, vb, vpre, vpost, w, t_b, t_pre, t_post)
	out["fov"] = clampf(float(out["fov"]), 5.0, 140.0)
	out["intensidad"] = clampf(float(out["intensidad"]), 0.0, 1.0)
	return out


static func _estado(p: Dictionary) -> Dictionary:
	var out := {"xf": Transform3D(Basis(q(p["rot"])), v3(p["pos"])), "dof": bool(p.get("dof", false))}
	for c in NUMEROS:
		out[c] = float(p.get(c, DE_SERIE[c]))
	return out


# Orbita alrededor del objetivo, en el marco del objetivo (su "arriba" es +Y):
# {xf, fov, ...}. `angulo0` en grados; `vueltas` por minuto (negativo: al reves).
static func orbita(plano: Dictionary, t: float) -> Dictionary:
	var o: Dictionary = plano.get("orbita", {})
	var radio := maxf(float(o.get("radio", 25.0)), 0.5)
	var alto := float(o.get("alto", 6.0))
	var mira_alto := float(o.get("mira_alto", 1.0))
	var ang := deg_to_rad(float(o.get("angulo0", 0.0))) + TAU * float(o.get("vueltas", 3.0)) * t / 60.0
	var pos := Vector3(sin(ang) * radio, alto, cos(ang) * radio)
	var xf := Transform3D(Basis.IDENTITY, pos).looking_at(Vector3(0, mira_alto, 0), Vector3.UP)
	var out := {"xf": xf, "dof": bool(o.get("dof", false))}
	for c in NUMEROS:
		out[c] = float(o.get(c, DE_SERIE[c]))
	return out


# Un plano «seguir» sin puntos: la camara de persecucion, en el marco del objetivo (su +Z
# es el morro). Se elige en el panel: a cuantos metros, a que altura, y por que lado
# (angulo alrededor de la nave: 0 detras, 90 a su derecha, 180 delante, -90 a su
# izquierda), a donde mira (altura y metros por delante del morro) y el campo de vision.
# `nivelado`: el horizonte recto aunque la nave se incline (si no, la camara va montada
# en la nave y se inclina con ella). Con puntos marcados ([F]) mandan los puntos.
const SEGUIR_DE_SERIE := {"distancia": 38.0, "alto": 9.0, "angulo": 0.0, "mira_alto": 2.0, "mira_delante": 12.0,
	"fov": 62.0, "nivelado": true}
const SEGUIR_LIMITES := {"distancia": [1.0, 2000.0], "alto": [-500.0, 2000.0], "angulo": [-360.0, 360.0],
	"mira_alto": [-200.0, 500.0], "mira_delante": [-500.0, 2000.0], "fov": [5.0, 140.0]}


static func seguir_de(plano: Dictionary) -> Dictionary:
	var o := SEGUIR_DE_SERIE.duplicate()
	if plano.get("seguir") is Dictionary:
		o.merge(plano["seguir"], true)
	return o


# Donde va la camara (en el marco del objetivo) para una distancia, altura y angulo.
static func sitio_seguir(o: Dictionary) -> Vector3:
	var a := deg_to_rad(float(o["angulo"]))
	var d := float(o["distancia"])
	return Vector3(-sin(a) * d, float(o["alto"]), -cos(a) * d)


# Lo contrario: la distancia, altura y angulo de un sitio (para tomarlos de la camara).
static func seguir_desde(local: Vector3) -> Dictionary:
	return {"distancia": maxf(Vector2(local.x, local.z).length(), 1.0), "alto": local.y,
		"angulo": rad_to_deg(atan2(-local.x, -local.z))}


static func persecucion(plano: Dictionary = {}) -> Dictionary:
	var o := seguir_de(plano)
	var pos := sitio_seguir(o)
	var mira := Vector3(0.0, float(o["mira_alto"]), float(o["mira_delante"]))
	var xf := Transform3D(Basis.IDENTITY, pos)
	if pos.distance_to(mira) > 0.01:
		var arriba := Vector3.UP if absf((mira - pos).normalized().dot(Vector3.UP)) < 0.999 else Vector3.BACK
		xf = xf.looking_at(mira, arriba)
	var out := {"xf": xf, "dof": false}
	for c in NUMEROS:
		out[c] = float(DE_SERIE[c])
	out["fov"] = float(o["fov"])
	return out


static func evalua_plano(plano: Dictionary, t: float) -> Dictionary:
	if str(plano.get("tipo", "libre")) == "orbita":
		return orbita(plano, t)
	if str(plano.get("tipo", "")) == "seguir" and (plano.get("puntos", []) as Array).is_empty():
		return persecucion(plano)
	return evalua(plano, t)


# Una animatica recien empezada.
static func nueva(nombre: String) -> Dictionary:
	return {"version": 1, "nombre": nombre, "fps": 60, "planos": [], "tomas": [], "escenario": escenario_nuevo()}


static func escenario_nuevo() -> Dictionary:
	return {"sol": {"activo": false, "altura": 25.0, "rumbo": 120.0, "ancla": "espacio", "ref": [0.0, 0.0, 0.0]},
		"nubes": -1.0, "temporal": -1.0, "nombres": false, "bandas": 0.0}


static func montaje_nuevo() -> Dictionary:
	return {"entra": 0.0, "sale": 0.0, "rotulos": [], "voz": {}}


# Lo que se ve encima de la imagen en el instante t de la animatica entera:
# {negro (0..1), rotulos: [{texto, pos, tam, alfa}], subtitulo (texto o "")}.
static func montaje_en(an: Dictionary, t: float) -> Dictionary:
	var out := {"negro": 0.0, "rotulos": [], "subtitulo": ""}
	var en := plano_en(an, t)
	if int(en["i"]) < 0:
		return out
	var plano: Dictionary = an["planos"][int(en["i"])]
	return montaje_de_plano(plano, float(en["t"]))


static func montaje_de_plano(plano: Dictionary, tl: float) -> Dictionary:
	var out := {"negro": 0.0, "rotulos": [], "subtitulo": ""}
	var m: Dictionary = plano.get("montaje", {})
	if m.is_empty():
		return out
	var dur := duracion(plano)
	var entra := float(m.get("entra", 0.0))
	var sale := float(m.get("sale", 0.0))
	# "cartela": el plano entero en negro (un rotulo sobre negro, al final de una escena)
	var negro := 1.0 if bool(m.get("cartela", false)) else 0.0
	if entra > 0.0 and tl < entra:
		negro = maxf(negro, 1.0 - tl / entra)
	if sale > 0.0 and tl > dur - sale:
		negro = maxf(negro, clampf((tl - (dur - sale)) / sale, 0.0, 1.0))
	out["negro"] = negro
	for r in m.get("rotulos", []):
		var d := float(r.get("desde", 0.0))
		var h := float(r.get("hasta", dur))
		if tl < d or tl > h:
			continue
		var a := minf(1.0, minf((tl - d) / FUNDIDO_ROTULO, (h - tl) / FUNDIDO_ROTULO))
		(out["rotulos"] as Array).append({"texto": str(r.get("texto", "")), "pos": str(r.get("pos", "abajo")),
			"tam": int(r.get("tam", 42)), "alfa": clampf(a, 0.0, 1.0)})
	var voz: Dictionary = m.get("voz", {})
	if not voz.is_empty() and str(voz.get("texto", "")) != "":
		var vd := float(voz.get("desde", 0.0))
		var vdur := float(voz.get("dura", 0.0))
		if vdur <= 0.0:
			# Sin audio todavia: lo que tardaria en leerse (unas 14 letras por segundo).
			vdur = maxf(1.5, str(voz["texto"]).length() / 14.0)
		if tl >= vd and tl <= vd + vdur:
			out["subtitulo"] = str(voz["texto"])
	return out


# Alto de cada banda de cine (en fraccion del alto de la imagen) para una relacion
# de aspecto `ratio` en una imagen de `aspecto` (ancho/alto). 0 si no hace falta.
static func banda(ratio: float, aspecto: float) -> float:
	if ratio <= 0.0 or aspecto <= 0.0 or ratio <= aspecto:
		return 0.0
	return (1.0 - aspecto / ratio) * 0.5


# Direccion HACIA el sol en un punto de un planeta: altura sobre el horizonte y
# rumbo desde el norte (el eje del planeta proyectado), en grados.
static func hacia_sol(arriba: Vector3, eje_planeta: Vector3, altura: float, rumbo: float) -> Vector3:
	var up := arriba.normalized()
	var norte := eje_planeta - up * eje_planeta.dot(up)
	if norte.length() < 1e-3:
		norte = up.cross(Vector3.RIGHT if absf(up.x) < 0.9 else Vector3.FORWARD)
	norte = norte.normalized()
	var este := norte.cross(up).normalized()
	var a := deg_to_rad(altura)
	var r := deg_to_rad(rumbo)
	return (cos(a) * (cos(r) * norte + sin(r) * este) + sin(a) * up).normalized()


# ------------------------------------------------------------
#  Tomas
# ------------------------------------------------------------

# Donde esta un actor en el instante t de su toma (t desde el inicio de la toma), en el
# marco del ancla: {xf, visible, anim, anim_pos}, o {} si no tiene muestras. Antes de la
# primera muestra esta en la primera y despues de la ultima se queda en la ultima: en un
# plano mas largo que la toma, la nave no se esfuma de golpe.
static func pose_actor(actor: Dictionary, t: float) -> Dictionary:
	var m: Array = actor.get("muestras", [])
	if m.is_empty():
		return {}
	t = clampf(t, float(m[0][0]), float(m[m.size() - 1][0]))
	# Busqueda binaria de la ultima muestra con tiempo <= t.
	var lo := 0
	var hi := m.size() - 1
	while lo < hi:
		var mid := (lo + hi + 1) / 2
		if float(m[mid][0]) <= t:
			lo = mid
		else:
			hi = mid - 1
	var a: Array = m[lo]
	var b: Array = m[mini(lo + 1, m.size() - 1)]
	var ta := float(a[0])
	var tb := float(b[0])
	var w := clampf((t - ta) / (tb - ta), 0.0, 1.0) if tb > ta else 0.0
	var pa := Vector3(float(a[1]), float(a[2]), float(a[3]))
	var pb := Vector3(float(b[1]), float(b[2]), float(b[3]))
	var qa := q([a[4], a[5], a[6], a[7]])
	var qb := q([b[4], b[5], b[6], b[7]])
	if qa.dot(qb) < 0.0:
		qb = -qb
	var anims: Array = actor.get("anims", [])
	var ai := int(a[9]) if a.size() > 9 else -1
	var anim := str(anims[ai]) if ai >= 0 and ai < anims.size() else ""
	# La animacion sigue corriendo entre muestras: su posicion avanza con el tiempo.
	var apos := (float(a[10]) + (t - ta)) if a.size() > 10 else 0.0
	var pose := {"xf": Transform3D(Basis(qa.slerp(qb, w)), pa.lerp(pb, w)), "visible": int(a[8]) != 0 if a.size() > 8 else true,
		"anim": anim, "anim_pos": apos}
	# La actitud de la nave (su VisualPivot, respecto a la raiz, que solo lleva el rumbo).
	if a.size() > 14:
		var va := q([a[11], a[12], a[13], a[14]])
		var vb := q([b[11], b[12], b[13], b[14]]) if b.size() > 14 else va
		if va.dot(vb) < 0.0:
			vb = -vb
		pose["vp"] = Basis(va.slerp(vb, w))
	return pose


static func duracion_toma(toma: Dictionary) -> float:
	var fin := 0.0
	for id in toma.get("actores", {}):
		var m: Array = toma["actores"][id].get("muestras", [])
		if not m.is_empty():
			fin = maxf(fin, float(m[m.size() - 1][0]))
	return fin


# Una muestra para guardar, redondeada (mm y diezmilesimas: el archivo no crece de mas).
# vp: el giro del VisualPivot de una nave respecto a su raiz (cabeceo y alabeo; la raiz
# solo lleva el rumbo), o null si el actor no tiene.
static func muestra(t: float, xf: Transform3D, visible: bool, anim_i: int, anim_pos: float, vp = null) -> Array:
	var r := xf.basis.orthonormalized().get_rotation_quaternion()
	var k := func(v: float, n: float) -> float: return roundf(v * n) / n
	var m := [k.call(t, 1000.0), k.call(xf.origin.x, 1000.0), k.call(xf.origin.y, 1000.0), k.call(xf.origin.z, 1000.0),
		k.call(r.x, 10000.0), k.call(r.y, 10000.0), k.call(r.z, 10000.0), k.call(r.w, 10000.0),
		1 if visible else 0, anim_i, k.call(anim_pos, 1000.0)]
	if vp is Quaternion:
		m += [k.call(vp.x, 10000.0), k.call(vp.y, 10000.0), k.call(vp.z, 10000.0), k.call(vp.w, 10000.0)]
	return m


static func plano_nuevo(tipo: String, ancla: String, objetivo: String) -> Dictionary:
	var p := {"tipo": tipo, "ancla": ancla, "objetivo": objetivo, "suave": false, "puntos": [], "duracion": 3.0,
		"montaje": montaje_nuevo()}
	if tipo == "orbita":
		p["orbita"] = {"radio": 25.0, "alto": 6.0, "mira_alto": 1.0, "vueltas": 3.0, "angulo0": 0.0, "fov": 55.0}
		p["duracion"] = 8.0
	if tipo == "seguir":
		p["seguir"] = SEGUIR_DE_SERIE.duplicate()
	return p


# Limpia lo leido de un archivo: lo que no cuadra se descarta en vez de reventar.
static func sanea(d) -> Dictionary:
	var an := nueva(str(d.get("nombre", "sin_nombre")) if d is Dictionary else "sin_nombre")
	if not (d is Dictionary):
		return an
	an["fps"] = clampi(int(d.get("fps", 60)), 12, 120)
	var esc = d.get("escenario", {})
	if esc is Dictionary:
		var e: Dictionary = an["escenario"]
		if esc.get("sol") is Dictionary:
			var s: Dictionary = esc["sol"]
			e["sol"] = {"activo": bool(s.get("activo", false)), "altura": clampf(float(s.get("altura", 25.0)), -90.0, 90.0),
				"rumbo": fposmod(float(s.get("rumbo", 0.0)), 360.0), "ancla": str(s.get("ancla", "espacio")),
				"ref": s["ref"] if s.get("ref") is Array and (s["ref"] as Array).size() == 3 else [0.0, 0.0, 0.0]}
		e["nubes"] = clampf(float(esc.get("nubes", -1.0)), -1.0, 1.0)
		e["temporal"] = clampf(float(esc.get("temporal", -1.0)), -1.0, 1.0)
		e["nombres"] = bool(esc.get("nombres", false))
		e["bandas"] = clampf(float(esc.get("bandas", 0.0)), 0.0, 4.0)
		if float(esc.get("reloj", 0.0)) > 0.0:
			e["reloj"] = float(esc["reloj"])
		if bool(esc.get("presencia", false)):
			e["presencia"] = true
		if bool(esc.get("guardias", false)):
			e["guardias"] = true
		if str(esc.get("arma", "")) != "":
			e["arma"] = str(esc["arma"])
		if float(esc.get("linterna", 0.0)) > 0.0:
			e["linterna"] = clampf(float(esc["linterna"]), 0.0, 4.0)
	for p in d.get("planos", []):
		if not (p is Dictionary):
			continue
		var tipo := str(p.get("tipo", "libre"))
		if not tipo in ["libre", "seguir", "orbita"]:
			continue
		var pl := plano_nuevo(tipo, str(p.get("ancla", "")), str(p.get("objetivo", "")))
		pl["suave"] = bool(p.get("suave", false))
		pl["duracion"] = clampf(float(p.get("duracion", pl["duracion"])), 0.1, 600.0)
		if p.get("orbita") is Dictionary and tipo == "orbita":
			for k in (pl["orbita"] as Dictionary).keys():
				if (p["orbita"] as Dictionary).has(k):
					pl["orbita"][k] = float(p["orbita"][k])
			if (p["orbita"] as Dictionary).has("dof"):
				pl["orbita"]["dof"] = bool(p["orbita"]["dof"])
		if p.get("seguir") is Dictionary and tipo == "seguir":
			for k in SEGUIR_LIMITES:
				if (p["seguir"] as Dictionary).has(k):
					pl["seguir"][k] = clampf(float(p["seguir"][k]), SEGUIR_LIMITES[k][0], SEGUIR_LIMITES[k][1])
			pl["seguir"]["nivelado"] = bool(p["seguir"].get("nivelado", true))
		var pts: Array = []
		for pt in p.get("puntos", []):
			if pt is Dictionary and pt.get("pos") is Array and pt.get("rot") is Array:
				pts.append(pt)
		pts.sort_custom(func(x, y): return float(x.get("t", 0.0)) < float(y.get("t", 0.0)))
		pl["puntos"] = pts
		if p.get("montaje") is Dictionary:
			var mo: Dictionary = p["montaje"]
			var mm := montaje_nuevo()
			mm["entra"] = clampf(float(mo.get("entra", 0.0)), 0.0, 30.0)
			mm["sale"] = clampf(float(mo.get("sale", 0.0)), 0.0, 30.0)
			if bool(mo.get("cartela", false)):
				mm["cartela"] = true
			for r in mo.get("rotulos", []):
				if r is Dictionary and str(r.get("texto", "")) != "":
					var pos := str(r.get("pos", "abajo"))
					(mm["rotulos"] as Array).append({"texto": str(r["texto"]).substr(0, 300),
						"desde": maxf(float(r.get("desde", 0.0)), 0.0), "hasta": maxf(float(r.get("hasta", 3.0)), 0.0),
						"pos": pos if pos in POSICIONES else "abajo", "tam": clampi(int(r.get("tam", 42)), 10, 200)})
			if mo.get("voz") is Dictionary and str(mo["voz"].get("texto", "")) != "":
				var v: Dictionary = mo["voz"]
				mm["voz"] = {"texto": str(v["texto"]).substr(0, 600), "voz": str(v.get("voz", "radio_locutor")),
					"desde": maxf(float(v.get("desde", 0.0)), 0.0), "dura": maxf(float(v.get("dura", 0.0)), 0.0),
					"archivo": str(v.get("archivo", ""))}
			pl["montaje"] = mm
		(an["planos"] as Array).append(pl)
	for tm in d.get("tomas", []):
		if not (tm is Dictionary) or not (tm.get("actores") is Dictionary):
			continue
		var toma := {"nombre": str(tm.get("nombre", "toma")), "ancla": str(tm.get("ancla", "espacio")),
			"inicio": clampf(float(tm.get("inicio", 0.0)), 0.0, 3600.0), "actores": {}}
		for id in tm["actores"]:
			var ac = tm["actores"][id]
			if not (ac is Dictionary) or not (ac.get("muestras") is Array):
				continue
			var ms: Array = []
			for s in ac["muestras"]:
				if s is Array and s.size() >= 8:
					ms.append(s)
			if ms.is_empty():
				continue
			ms.sort_custom(func(x, y): return float(x[0]) < float(y[0]))
			toma["actores"][str(id)] = {"nombre": str(ac.get("nombre", id)), "tipo": str(ac.get("tipo", "nave")),
				"anims": (ac.get("anims", []) as Array).map(func(x): return str(x)) if ac.get("anims") is Array else [],
				"muestras": ms}
			if str(ac.get("fuente", "")) != "":
				toma["actores"][str(id)]["fuente"] = str(ac["fuente"])
		(an["tomas"] as Array).append(toma)
	# El guion: mensajes del servidor fingidos a su segundo (el tolmo de una cueva, sus piedras...),
	# que el director emite como señales de NetworkManager al reproducir (DirectorModo._guion).
	var gu: Array = []
	for g in d.get("guion", []):
		if g is Dictionary and str(g.get("senal", "")) != "" and g.get("d") is Dictionary:
			gu.append({"t": maxf(float(g.get("t", 0.0)), 0.0), "senal": str(g["senal"]), "d": g["d"]})
		elif g is Dictionary and str(g.get("efecto", "")) in EFECTOS:
			# o un efecto del director: el hiperespacio (entrada, tunel, salida, para)
			var ge := {"t": maxf(float(g.get("t", 0.0)), 0.0), "efecto": str(g["efecto"]), "dur": clampf(float(g.get("dur", 1.5)), 0.2, 10.0)}
			# los de combate llevan sus datos (ancla, ruta del misil, origen del laser...)
			if g.get("d") is Dictionary:
				ge["d"] = g["d"]
			gu.append(ge)
	gu.sort_custom(func(x, y): return float(x["t"]) < float(y["t"]))
	if not gu.is_empty():
		an["guion"] = gu
	return an
