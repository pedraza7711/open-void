extends SceneTree

# LA BASE DE LA ACTITUD TIENE QUE SER UNA ROTACION
#
#     "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless \
#         --path "E:/naves mmo/client" --script tests/actitud_base.gd
#
# `_aplica_actitud` arma la base de la nave a mano -lado, arriba, morro- y
# se la pasa a Quaternion() para interpolarla. Godot exige que esa base sea
# una rotacion EXACTA: determinante 1 con una tolerancia de 1e-5 y ejes
# perpendiculares. Con los vectores que llegan del servidor redondeados a
# cuatro decimales y tres o cuatro giros encima, el error se pasa de ahi en
# ciertas orientaciones y el motor suelta un error POR FOTOGRAMA:
#
#     Basis [...] must be normalized in order to be casted to a Quaternion
#
# No se ve nada raro en pantalla -Godot usa la base igualmente- pero llena
# el registro y tapa los errores que si importan.
#
# Aqui se repite la misma construccion barriendo orientaciones y se mide lo
# lejos que se queda del ideal. No se puede "cazar" el error del motor
# desde GDScript, asi que se comprueba lo que el motor comprueba.

# La tolerancia de Godot (UNIT_EPSILON en compilacion de 32 bits).
const TOLERANCIA := 0.00001

var fallos := 0
var _peor_det := 0.0
var _peor_perp := 0.0
var _peor_caso := ""


func comprueba(nombre: String, cond: bool, detalle: String = "") -> void:
	if cond:
		print("  OK   ", nombre, "   ", detalle)
	else:
		fallos += 1
		print("  MAL  ", nombre, "   ", detalle)


# Exactamente lo que hace ShipController._aplica_actitud, sin la nave.
func base_de(guinada_g: float, cabeceo_g: float, alabeo_g: float,
		cabeceo_cosmetico: float, desde_servidor: bool) -> Basis:
	var cabeceo := deg_to_rad(cabeceo_g)
	var guinada := deg_to_rad(guinada_g)
	var cp := cos(cabeceo)
	var morro := Vector3(sin(guinada) * cp, sin(cabeceo), cos(guinada) * cp).normalized()

	var arriba: Vector3
	if desde_servidor:
		# Como llega del servidor: redondeado a cuatro decimales, que es
		# de donde sale casi todo el error.
		var v := Vector3.UP.rotated(morro, deg_to_rad(alabeo_g))
		arriba = Vector3(snappedf(v.x, 0.0001), snappedf(v.y, 0.0001),
			snappedf(v.z, 0.0001))
	else:
		arriba = Vector3.UP.rotated(morro, deg_to_rad(alabeo_g))

	var plano := arriba - morro * arriba.dot(morro)
	if plano.length_squared() < 0.000001:
		plano = Vector3.UP - morro * Vector3.UP.dot(morro)
	if plano.length_squared() < 0.000001:
		plano = Vector3.RIGHT - morro * Vector3.RIGHT.dot(morro)
	arriba = plano.normalized()

	if absf(cabeceo_cosmetico) > 0.001:
		var eje := morro.cross(arriba).normalized()
		var a := deg_to_rad(-cabeceo_cosmetico)
		morro = morro.rotated(eje, a).normalized()
		arriba = arriba.rotated(eje, a).normalized()

	return Basis(arriba.cross(morro).normalized(), arriba, morro)


# La base tal cual la arma ShipController cuando "arriba" y el morro estan a
# `grados` uno del otro: una nave subiendo o bajando en vertical.
func base_casi_paralela(grados: float, semilla: int = 0) -> Basis:
	var r := RandomNumberGenerator.new()
	r.seed = semilla
	var morro := Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0),
		r.randf_range(-1.0, 1.0))
	if morro.length_squared() < 0.01:
		morro = Vector3(0.3, 0.9, 0.31)
	morro = morro.normalized()
	var otro := Vector3(r.randf_range(-1.0, 1.0), r.randf_range(-1.0, 1.0),
		r.randf_range(-1.0, 1.0))
	if absf(otro.normalized().dot(morro)) > 0.98:
		otro = Vector3(1.0, 0.2, -0.4)
	var eje := morro.cross(otro).normalized()
	var arriba := morro.rotated(eje, deg_to_rad(grados))
	# Como llega del servidor, redondeado a cuatro decimales.
	arriba = Vector3(snappedf(arriba.x, 0.0001), snappedf(arriba.y, 0.0001),
		snappedf(arriba.z, 0.0001))

	var plano := arriba - morro * arriba.dot(morro)
	if plano.length_squared() < 0.000001:
		plano = Vector3.UP - morro * Vector3.UP.dot(morro)
	if plano.length_squared() < 0.000001:
		plano = Vector3.RIGHT - morro * Vector3.RIGHT.dot(morro)
	arriba = plano.normalized()
	return Basis(arriba.cross(morro).normalized(), arriba, morro)


func mide(b: Basis, caso: String) -> void:
	var det: float = absf(b.determinant() - 1.0)
	var perp: float = maxf(maxf(absf(b.x.dot(b.y)), absf(b.x.dot(b.z))),
		absf(b.y.dot(b.z)))
	if det > _peor_det:
		_peor_det = det
		_peor_caso = caso
	_peor_perp = maxf(_peor_perp, perp)


func _initialize() -> void:
	print("--- Barrido de orientaciones ---")
	var casos := 0
	for g in range(0, 360, 7):
		for c in range(-85, 86, 11):
			for a in range(-180, 181, 23):
				for pc in [0.0, 2.5, -3.0]:
					var caso := "guiñada %d cabeceo %d alabeo %d cosm %.1f" % [g, c, a, pc]
					mide(base_de(float(g), float(c), float(a), pc, true), caso)
					casos += 1
	print("       ", casos, " orientaciones probadas")
	print("       peor determinante: 1 %+.8f  (%s)" % [_peor_det, _peor_caso])
	print("       peor perpendicularidad: %.8f" % _peor_perp)

	comprueba("la base que se arma es una rotacion para Godot",
		_peor_det <= TOLERANCIA,
		"error %.8f, tolerancia %.8f" % [_peor_det, TOLERANCIA])

	# EL CASO QUE DE VERDAD FALLA, y que el barrido de arriba no toca.
	#
	# Cuando la nave sube o baja EN VERTICAL sobre un planeta, su morro y la
	# vertical del sitio apuntan casi a lo mismo. La perpendicular de
	# "arriba" sale entonces de restar dos vectores casi iguales, que es la
	# operacion peor condicionada que hay: lo que queda es corto y casi todo
	# error, y una sola pasada de Gram-Schmidt no lo arregla.
	#
	# Salio con la flota civil, que baja en vertical a descargar sobre la
	# plataforma: el motor empezo a soltar un error POR FOTOGRAMA -"must be
	# normalized in order to be casted to a Quaternion"- con un producto
	# arriba·morro de 1.8e-5, justo por encima del 1e-5 que tolera Godot.
	print("")
	print("--- Subiendo y bajando en vertical ---")
	# Un solo morro no vale: lo mal condicionada que salga la resta depende
	# de los vectores concretos, y hay que dar con los malos. Con doscientas
	# direcciones por angulo sale siempre alguno.
	var peor_vertical := 0.0
	var peor_angulo := 0.0
	for grados in [30.0, 10.0, 3.0, 1.0, 0.3, 0.1, 0.03]:
		var peor_aqui := 0.0
		for s in range(200):
			var bv := base_casi_paralela(float(grados), s)
			var e: float = maxf(absf(bv.determinant() - 1.0),
				absf(bv.y.dot(bv.z)))
			peor_aqui = maxf(peor_aqui, e)
		print("       %6.2f grados -> peor error %.9f" % [grados, peor_aqui])
		if peor_aqui > peor_vertical:
			peor_vertical = peor_aqui
			peor_angulo = float(grados)
	# OJO al sentido de esta: lo que se comprueba es que el problema SIGUE
	# EXISTIENDO en la construccion cruda. Si algun dia deja de pasar,
	# bienvenido sea, pero hay que enterarse: significa que el remedio de
	# abajo ya no hace falta, o -mucho mas probable- que este banco dejo de
	# reproducir el caso y esta dando un aprobado vacio.
	comprueba("el problema es real: la base cruda se sale de tolerancia",
		peor_vertical > TOLERANCIA,
		"error %.8f con %.2f grados entre arriba y morro (tolerancia %.8f)"
		% [peor_vertical, peor_angulo, TOLERANCIA])

	# Y lo que de verdad se pide: que pase por Quaternion sin queja. La
	# unica forma segura es ortonormalizar antes, que es lo que dice el
	# propio motor en el mensaje de error.
	print("")
	print("--- Ortonormalizar lo arregla ---")
	var peor := 0.0
	for g in range(0, 360, 13):
		for c in range(-85, 86, 17):
			var b := base_de(float(g), float(c), 47.0, 2.5, true).orthonormalized()
			peor = maxf(peor, absf(b.determinant() - 1.0))
	for grados in [3.0, 1.0, 0.3, 0.1]:
		for s in range(200):
			var b2 := base_casi_paralela(float(grados), s).orthonormalized()
			peor = maxf(peor, maxf(absf(b2.determinant() - 1.0),
				absf(b2.y.dot(b2.z))))
	comprueba("ortonormalizada siempre lo es, tambien en vertical",
		peor <= TOLERANCIA, "peor error %.10f" % peor)

	# Y que no cambie la nave de sitio: ortonormalizar tiene que ser un
	# retoque, no una orientacion distinta.
	print("")
	print("--- Y no mueve la nave ---")
	var peor_giro := 0.0
	for g in range(0, 360, 13):
		var b := base_de(float(g), 34.0, 47.0, 2.5, true)
		var o := b.orthonormalized()
		peor_giro = maxf(peor_giro, rad_to_deg(b.z.angle_to(o.z)))
	comprueba("el morro apunta a lo mismo", peor_giro < 0.05,
		"%.5f grados de diferencia" % peor_giro)

	# Y EL CABLE. Lo de arriba prueba que ortonormalizar arregla el numero;
	# esto prueba que ShipController lo hace de verdad. Sin esta linea el
	# banco puede estar en verde con el juego soltando un error por
	# fotograma, que es exactamente la situacion que lo motivo.
	print("")
	print("--- El cable con la nave ---")
	var texto := FileAccess.get_file_as_string("res://scripts/ShipController.gd")
	comprueba("ShipController ortonormaliza antes de hacer el cuaternion",
		texto.contains("Quaternion(objetivo.orthonormalized())"))

	print("")
	print("TODO CORRECTO" if fallos == 0 else "%d FALLOS" % fallos)
	quit(0 if fallos == 0 else 1)
