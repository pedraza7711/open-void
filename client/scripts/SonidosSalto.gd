extends RefCounted

# ============================================================
#  SONIDOS DEL SALTO (MotorSalto.gd)
#
#  Fabricados aqui, como el clic y la alarma de ShipAudio: nada que
#  importar. Se generan la primera vez y se guardan.
#    carga     el motor despierta: un zumbido que sube
#    listo     dos tonos limpios: ya se puede tirar
#    denegado  dos golpes graves: la palanca esta bloqueada
#    clac      la palanca llega al tope: golpe metalico
#    entrada   rugido que sube, un soplido cada vez mas rapido y el
#              estampido al final (dura lo que la entrada)
#    tunel     retumbo grave en bucle
#    salida    soplido que baja
# ============================================================

const HZ := 22050

static var _cache := {}


static func _wav(datos: PackedFloat32Array, bucle := false) -> AudioStreamWAV:
	var b := PackedByteArray()
	b.resize(datos.size() * 2)
	for i in datos.size():
		b.encode_s16(i * 2, int(clampf(datos[i], -1.0, 1.0) * 26000.0))
	var w := AudioStreamWAV.new()
	w.format = AudioStreamWAV.FORMAT_16_BITS
	w.mix_rate = HZ
	w.stereo = false
	w.data = b
	if bucle:
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = datos.size()
	return w


# Ruido filtrado (un polo): `corte` 0..1, mas bajo = mas grave.
class Ruido:
	var semilla := 1234567
	var y := 0.0
	func blanco() -> float:
		semilla = (semilla * 1103515245 + 12345) & 0x7fffffff
		return float(semilla % 20000) / 10000.0 - 1.0
	func paso(corte: float) -> float:
		y += (blanco() - y) * corte
		return y


static func carga() -> AudioStream:
	if _cache.has("carga"):
		return _cache["carga"]
	var dur := 1.8
	var n := int(HZ * dur)
	var d := PackedFloat32Array()
	d.resize(n)
	var fase := 0.0
	var r := Ruido.new()
	for i in n:
		var t := float(i) / HZ
		var k := t / dur
		var f := lerpf(70.0, 260.0, k * k)
		fase += TAU * f / HZ
		var env := smoothstep(0.0, 0.15, t) * (1.0 - smoothstep(0.8, 1.0, k))
		d[i] = (sin(fase) * 0.5 + sin(fase * 2.01) * 0.25 + r.paso(0.08) * 0.6) * env * 0.6
	_cache["carga"] = _wav(d)
	return _cache["carga"]


static func listo() -> AudioStream:
	if _cache.has("listo"):
		return _cache["listo"]
	var n := int(HZ * 0.5)
	var d := PackedFloat32Array()
	d.resize(n)
	for i in n:
		var t := float(i) / HZ
		var f := 880.0 if t < 0.18 else 1320.0
		var local := fmod(t, 0.18) if t < 0.36 else t - 0.18
		var env := clampf(local / 0.005, 0.0, 1.0) * exp(-local * 9.0)
		d[i] = (sin(TAU * f * t) * 0.6 + sin(TAU * f * 2.0 * t) * 0.15) * env * 0.55
	_cache["listo"] = _wav(d)
	return _cache["listo"]


static func denegado() -> AudioStream:
	if _cache.has("denegado"):
		return _cache["denegado"]
	var n := int(HZ * 0.42)
	var d := PackedFloat32Array()
	d.resize(n)
	for i in n:
		var t := float(i) / HZ
		var local := fmod(t, 0.2)
		var env := clampf(local / 0.004, 0.0, 1.0) * clampf((0.15 - local) / 0.01, 0.0, 1.0)
		var v := signf(sin(TAU * 140.0 * t)) * 0.3 + sin(TAU * 280.0 * t) * 0.3
		d[i] = v * env * 0.5
	_cache["denegado"] = _wav(d)
	return _cache["denegado"]


static func clac() -> AudioStream:
	if _cache.has("clac"):
		return _cache["clac"]
	var n := int(HZ * 0.35)
	var d := PackedFloat32Array()
	d.resize(n)
	var r := Ruido.new()
	for i in n:
		var t := float(i) / HZ
		var golpe := sin(TAU * 95.0 * t) * exp(-t * 22.0)
		var metal := (sin(TAU * 1730.0 * t) * 0.4 + sin(TAU * 2610.0 * t) * 0.25) * exp(-t * 35.0)
		var chasquido := r.paso(0.9) * exp(-t * 300.0)
		d[i] = (golpe * 0.8 + metal * 0.5 + chasquido * 0.6) * 0.8
	_cache["clac"] = _wav(d)
	return _cache["clac"]


static func entrada(dur: float) -> AudioStream:
	var clave := "entrada_%.2f" % dur
	if _cache.has(clave):
		return _cache[clave]
	var total := dur + 1.4
	var n := int(HZ * total)
	var d := PackedFloat32Array()
	d.resize(n)
	var r := Ruido.new()
	var r2 := Ruido.new()
	r2.semilla = 99991
	var fase := 0.0
	for i in n:
		var t := float(i) / HZ
		var k := clampf(t / dur, 0.0, 1.0)
		# El rugido sube de tono y de fuerza cada vez mas rapido.
		var f := lerpf(45.0, 210.0, pow(k, 2.6))
		fase += TAU * f / HZ
		var rugido := (sin(fase) * 0.55 + sin(fase * 1.5) * 0.25 + sin(fase * 3.0) * 0.1) * lerpf(0.25, 1.0, pow(k, 1.5))
		# El soplido: ruido cada vez mas agudo.
		var soplo := r.paso(lerpf(0.02, 0.5, pow(k, 2.0))) * pow(k, 1.8) * 1.4
		var v := (rugido + soplo) * (1.0 if t < dur else exp(-(t - dur) * 7.0))
		# El estampido al llegar arriba.
		if t >= dur:
			var s := t - dur
			v += (sin(TAU * 55.0 * s) * 1.1 * exp(-s * 5.0) + r2.paso(0.6) * exp(-s * 12.0) * 0.9)
		d[i] = v * 0.55
	_cache[clave] = _wav(d)
	return _cache[clave]


static func tunel() -> AudioStream:
	if _cache.has("tunel"):
		return _cache["tunel"]
	# Un bucle de 4 s; el ruido grave se cierra con un fundido cruzado.
	var dur := 4.0
	var n := int(HZ * dur)
	var d := PackedFloat32Array()
	d.resize(n)
	var r := Ruido.new()
	var cola := PackedFloat32Array()
	var solape := int(HZ * 0.4)
	cola.resize(solape)
	for i in n + solape:
		var t := float(i) / HZ
		var v := r.paso(0.035) * 1.8 + sin(TAU * 38.0 * t) * 0.18 * (0.7 + 0.3 * sin(TAU * 0.5 * t))
		if i < n:
			d[i] = v * 0.5
		else:
			cola[i - n] = v * 0.5
	for i in solape:
		var k := float(i) / solape
		d[i] = d[i] * k + cola[i] * (1.0 - k)
	_cache["tunel"] = _wav(d, true)
	return _cache["tunel"]


static func salida() -> AudioStream:
	if _cache.has("salida"):
		return _cache["salida"]
	var dur := 1.3
	var n := int(HZ * dur)
	var d := PackedFloat32Array()
	d.resize(n)
	var r := Ruido.new()
	for i in n:
		var t := float(i) / HZ
		var k := t / dur
		var soplo := r.paso(lerpf(0.45, 0.02, k)) * (1.0 - k) * 1.4
		var golpe := sin(TAU * 60.0 * t) * exp(-t * 6.0) * 0.6
		d[i] = (soplo + golpe) * 0.5
	_cache["salida"] = _wav(d)
	return _cache["salida"]
