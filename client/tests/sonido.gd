extends SceneTree

# El sonido no se puede comprobar con una captura, asi que se MIDE.
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/sonido.gd
#
# Desde el 25/9/2026 los propulsores y el ambiente son bucles grabados
# (ShipAudio.gd). Lo que puede salir mal sin que nadie se entere es la
# MEZCLA: que suene la grabacion equivocada en cada sitio. Se comprueba:
#   - las cinco grabaciones cargan y estan en bucle
#   - en el espacio: solo el propulsor de espacio, sin aire ni mar
#   - en atmosfera sobre tierra: propulsor de atmosfera y aire, sin mar
#   - rozando el oceano: propulsor de oceano y mar
#   - mas empuje suena mas fuerte y mas agudo

const AUDIO := preload("res://scripts/ShipAudio.gd")
var _audio
var _fallos := 0
var _hecho := false


func _comprueba(nombre: String, cond: bool, detalle := "") -> void:
	if cond:
		print("  OK   " + nombre)
	else:
		print("  MAL  " + nombre + ("   " + detalle if detalle != "" else ""))
		_fallos += 1


func _estado(vel: float, atmo: bool, alt: float, posado := false) -> Dictionary:
	return {"speed": vel, "isInAtmosphere": atmo, "altitude": alt, "isLanded": posado}


func _mide(estado: Dictionary, agua: float) -> Dictionary:
	_audio.actualiza(estado)
	_audio.pon_agua(agua)
	_audio.asienta()
	return _audio.mezcla()


func _initialize() -> void:
	_audio = AUDIO.new()
	get_root().add_child(_audio)


func _process(_d: float) -> bool:
	if _hecho:
		return false
	_hecho = true

	print("--- Grabaciones ---")
	for p in [_audio._thr_espacio, _audio._thr_atmosfera, _audio._thr_oceano,
			_audio._amb_atmosfera, _audio._amb_oceano]:
		var ok: bool = p.stream != null and bool(p.stream.get("loop")) and p.playing
		_comprueba("carga, en bucle y sonando: " + (p.stream.resource_path if p.stream else "?"), ok)

	print("--- Espacio ---")
	var m := _mide(_estado(150.0, false, 0.0), 0.0)
	_comprueba("suena el propulsor de espacio", m["thruster_espacio"] > 0.3, str(m))
	_comprueba("y ningun otro", m["thruster_atmosfera"] < 0.01 and m["thruster_oceano"] < 0.01, str(m))
	_comprueba("sin aire ni mar", m["ambiente_atmosfera"] < 0.01 and m["ambiente_oceano"] < 0.01, str(m))

	print("--- Atmosfera, sobre tierra ---")
	m = _mide(_estado(60.0, true, 200.0), 0.0)
	_comprueba("suena el propulsor de atmosfera", m["thruster_atmosfera"] > 0.2, str(m))
	_comprueba("y no el de espacio ni el de oceano",
		m["thruster_espacio"] < 0.01 and m["thruster_oceano"] < 0.01, str(m))
	_comprueba("se oye el aire", m["ambiente_atmosfera"] > 0.2, str(m))
	_comprueba("no se oye el mar", m["ambiente_oceano"] < 0.01, str(m))
	var posado := _mide(_estado(0.0, true, 0.0, true), 0.0)
	_comprueba("posado, el aire sigue oyendose", posado["ambiente_atmosfera"] > 0.1, str(posado))

	print("--- Rozando el oceano ---")
	m = _mide(_estado(60.0, true, 20.0), 1.0)
	_comprueba("suena el propulsor de oceano", m["thruster_oceano"] > 0.2, str(m))
	_comprueba("y no el de atmosfera ni el de espacio",
		m["thruster_atmosfera"] < 0.01 and m["thruster_espacio"] < 0.01, str(m))
	_comprueba("se oye el mar", m["ambiente_oceano"] > 0.5, str(m))
	var medio := _mide(_estado(60.0, true, 200.0), 0.5)
	_comprueba("a media altura, mitad y mitad",
		absf(medio["thruster_oceano"] - medio["thruster_atmosfera"]) < 0.01, str(medio))

	print("--- Empuje ---")
	var lento := _mide(_estado(5.0, false, 0.0), 0.0)
	var rapido := _mide(_estado(220.0, false, 0.0), 0.0)
	_comprueba("mas rapido suena mas fuerte",
		rapido["thruster_espacio"] > lento["thruster_espacio"] * 2.0, "%s / %s" % [lento, rapido])
	_comprueba("y mas agudo", rapido["tono"] > lento["tono"] + 0.2, "%s / %s" % [lento["tono"], rapido["tono"]])
	_comprueba("el volumen de los reproductores sigue a la mezcla",
		absf(db_to_linear(_audio._thr_espacio.volume_db) - rapido["thruster_espacio"]) < 0.01)

	print("")
	print("TODO CORRECTO" if _fallos == 0 else str(_fallos) + " FALLOS")
	quit(0 if _fallos == 0 else 1)
	return false
