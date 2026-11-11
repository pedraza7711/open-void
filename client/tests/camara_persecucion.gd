extends SceneTree

# Camara de persecucion: seguimiento en el marco de la nave y mirada hacia
# la trayectoria (CameraOrbit.gd, SEGUIMIENTO / RETRASO_* / MIRA_TRAYECTORIA*).
#
#   godot --headless --path client --script tests/camara_persecucion.gd
#   SIN_CAMARA_NUEVA=1 ...   -> la persecucion de antes (debe FALLAR)
#
# Casos, todos sin planeta y con la nave como un Node3D movido a mano a
# paso fijo (un banco sin ventana no tiene fotogramas de 16 ms):
#   A. crucero a 20 y a 200 m/s: la distancia tiene que ser la misma
#   B. el mismo viraje a 30 y a 144 fps: el brazo tiene que acabar igual
#   C. acelerar a fondo 2 s: se aleja algo, pero con tope, y vuelve
#   D. derrape de 25 grados a la derecha: la mirada gira hacia el rumbo
#      (y con cam_mira_trayectoria = 0 no gira: el ajuste hace algo)
#   E. marcha atras: ni gira ni da NaN

const CAM := preload("res://scripts/CameraOrbit.gd")

var _mundo: Node3D
var _fallos := 0


func _comprueba(ok: bool, texto: String) -> void:
	print(("  ok    " if ok else "  MAL   ") + texto)
	if not ok:
		_fallos += 1


# Monta una nave y su camara nuevas. Devuelve [nave, camara].
func _par() -> Array:
	var nave := Node3D.new()
	_mundo.add_child(nave)
	var cam = CAM.new()
	_mundo.add_child(cam)
	cam.set_process(false)
	cam.set_process_unhandled_input(false)
	cam.target_node = nave
	cam.chase_enabled = true
	cam.update_camera_transform(0.0)
	return [nave, cam]


func _quita(par: Array) -> void:
	par[1].free()
	par[0].free()


# Vuela: cada paso mueve la nave con su velocidad y gira su rumbo.
# vel_local va en la base de la nave (z = morro, x = izquierda).
func _vuela(par: Array, dt: float, segundos: float, vel_local: Vector3,
		giro_s: float = 0.0, acel: float = 0.0) -> Vector3:
	var nave: Node3D = par[0]
	var cam = par[1]
	var v := vel_local
	var pasos := int(round(segundos / dt))
	for i in pasos:
		v += Vector3(0, 0, acel * dt)
		if giro_s != 0.0:
			nave.global_transform.basis = Basis(Vector3.UP, giro_s * dt) * nave.global_transform.basis
		nave.global_position += nave.global_transform.basis * v * dt
		cam.update_camera_transform(dt)
	return v


func _distancia(par: Array) -> float:
	return (par[1].global_position - par[0].global_position).length()


# Angulo (grados) de la mirada respecto al morro, en el plano horizontal.
# Positivo = hacia la DERECHA de la pantalla (morro.cross(arriba)).
func _giro_mirada(par: Array) -> float:
	var morro: Vector3 = par[0].global_transform.basis.z
	var vista: Vector3 = -par[1].global_transform.basis.z
	vista = (vista - Vector3.UP * vista.dot(Vector3.UP)).normalized()
	var der := morro.cross(Vector3.UP).normalized()
	return rad_to_deg(atan2(vista.dot(der), vista.dot(morro)))


func _initialize() -> void:
	_mundo = Node3D.new()
	get_root().add_child(_mundo)
	var vieja := OS.get_environment("SIN_CAMARA_NUEVA") == "1"
	print("camara de persecucion (%s)" % ("la de ANTES" if vieja else "la nueva"))


var _hecho := false

func _process(_d: float) -> bool:
	if _hecho:
		return true
	_hecho = true

	# --- A. La distancia no depende de la velocidad ---
	var p := _par()
	var d0 := _distancia(p)
	_vuela(p, 1.0 / 60.0, 6.0, Vector3(0, 0, 20))
	var d20 := _distancia(p)
	_quita(p)
	p = _par()
	_vuela(p, 1.0 / 60.0, 6.0, Vector3(0, 0, 200))
	var d200 := _distancia(p)
	_quita(p)
	print("A. distancia parado %.2f  a 20 m/s %.2f  a 200 m/s %.2f" % [d0, d20, d200])
	_comprueba(absf(d200 - d20) < 0.5, "misma distancia a 20 y a 200 m/s (dif %.2f m)" % absf(d200 - d20))

	# --- B. Independiente de los fotogramas ---
	var brazos := []
	for fps in [30.0, 144.0]:
		p = _par()
		_vuela(p, 1.0 / fps, 1.5, Vector3(0, 0, 50), deg_to_rad(40.0))
		brazos.append(p[0].global_transform.basis.inverse() * (p[1].global_position - p[0].global_position))
		_quita(p)
	var dif_fps: float = (brazos[0] - brazos[1]).length()
	print("B. brazo tras virar: 30 fps %s  144 fps %s" % [brazos[0], brazos[1]])
	# Un filtro de primer orden con el objetivo moviendose dentro del paso
	# deja ~v*dt/2 de diferencia (0,3 m a 36 m); la de antes da 1,5.
	_comprueba(dif_fps < 0.5, "el mismo viraje a 30 y a 144 fps (dif %.2f m)" % dif_fps)

	# --- C. Acelerar aleja, con tope, y vuelve ---
	p = _par()
	var base := _distancia(p)
	var v := _vuela(p, 1.0 / 60.0, 2.0, Vector3.ZERO, 0.0, 120.0)
	var lejos := _distancia(p)
	_vuela(p, 1.0 / 60.0, 3.0, v)
	var vuelta := _distancia(p)
	_quita(p)
	var frac := lejos / base - 1.0
	print("C. acelerando: %.2f -> %.2f m (+%.0f %%), en crucero vuelve a %.2f" % [base, lejos, frac * 100.0, vuelta])
	_comprueba(frac > 0.04 and frac < 0.15, "acelerar aleja entre un 4 y un 15 %% (%.1f %%)" % (frac * 100.0))
	_comprueba(absf(vuelta - base) < 0.5, "en crucero vuelve a su distancia (dif %.2f m)" % absf(vuelta - base))

	# --- D. Derrape: la mirada va hacia el rumbo ---
	# x local es la IZQUIERDA de la nave: derrape a la derecha = -x.
	var a := deg_to_rad(25.0)
	var derrape := Vector3(-sin(a), 0, cos(a)) * 80.0
	p = _par()
	_vuela(p, 1.0 / 60.0, 4.0, derrape)
	var g := _giro_mirada(p)
	_quita(p)
	print("D. derrape de 25 grados a la derecha: la mirada gira %+.1f grados" % g)
	_comprueba(g > 10.0 and g < 20.5, "la mirada sigue al rumbo (10-20 grados a la derecha)")
	Ajustes.valores["cam_mira_trayectoria"] = 0.0
	p = _par()
	_vuela(p, 1.0 / 60.0, 4.0, derrape)
	var g0 := _giro_mirada(p)
	_quita(p)
	Ajustes.valores.erase("cam_mira_trayectoria")
	print("   con cam_mira_trayectoria = 0: %+.1f grados" % g0)
	_comprueba(absf(g0) < 1.0, "con el ajuste a 0 mira al morro")

	# --- E. Marcha atras ---
	p = _par()
	_vuela(p, 1.0 / 60.0, 3.0, Vector3(0, 0, -30))
	var ge := _giro_mirada(p)
	var pos_ok: bool = p[1].global_position.is_finite()
	_quita(p)
	print("E. marcha atras: la mirada gira %+.1f grados" % ge)
	_comprueba(pos_ok and absf(ge) < 1.0, "marcha atras: ni gira ni da NaN")

	print("")
	print("TODO CORRECTO" if _fallos == 0 else "FALLOS: %d" % _fallos)
	quit(0 if _fallos == 0 else 1)
	return true
