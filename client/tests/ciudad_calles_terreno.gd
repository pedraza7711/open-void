extends SceneTree

# ¿Tapa el terreno las calles? Mide, tramo a tramo de calzada, cuanto sobresale el relieve por
# encima de la cara de arriba de la calzada (ciudad de Jita, la del volcado del servidor). Cada pieza
# (rampa entre dos nodos, o losa de cruce) con una rejilla de 13 x 9 puntos.
# ROMPE=1 aplana cada rampa a la cota de su extremo mas bajo: el banco tiene que fallar.
#
#     CIUDADES=<json> "E:/godot naves/Godot_v4.7.2-stable_win64.exe" --headless --path . \
#         --script tests/ciudad_calles_terreno.gd

const Ciudad = preload("res://scripts/PlanetCity.gd")
const R := 7000.0


func _process(_d: float) -> bool:
	var datos: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(OS.get_environment("CIUDADES")))[0]
	var semilla := float(OS.get_environment("SEMILLA")) if OS.get_environment("SEMILLA") != "" else 3.7
	var mar := float(OS.get_environment("MAR")) if OS.get_environment("MAR") != "" else 0.30
	var dir := Vector3(datos["nx"], datos["ny"], datos["nz"]).normalized()
	var seed_axis := Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT
	var der := seed_axis.cross(dir).normalized()
	var ade := dir.cross(der)
	var ctx := {"dir": dir, "der": der, "ade": ade, "cubierta": float(datos["deckRadius"]),
		"radio": R, "semilla": semilla, "mar": mar}
	var city_r := 900.0
	var plat_r := 170.0
	var manzana: float = Ciudad.new()._lado_manzana(city_r, plat_r)
	var libre: float = Ciudad._radio_libre(plat_r)
	var ancho_c: float = Ciudad.CALLE * (manzana / Ciudad.MANZANA)
	var rompe := OS.get_environment("ROMPE") == "1"
	var n := int(ceil(city_r / manzana))
	var total := 0
	var tapados := 0
	var peor := 0.0
	var suma := 0.0
	for eje in range(2):
		for k in range(-n, n + 1):
			var linea := float(k) * manzana + manzana * 0.5
			if absf(linea) >= city_r - 10.0:
				continue
			var media := sqrt(maxf(city_r * city_r - linea * linea, 1.0)) - 12.0
			for pieza: Array in Ciudad._piezas_calle(media, manzana, ancho_c):
				var u0: float = pieza[0]
				var u1: float = pieza[1]
				if not Ciudad._pieza_dibujada(eje, linea, u0, u1, city_r, libre, ctx):
					continue
				var y0: float = Ciudad._cota_calle(eje, linea, u0, manzana, ancho_c, ctx)
				var y1: float = Ciudad._cota_calle(eje, linea, u1, manzana, ancho_c, ctx)
				if rompe:
					# La calle de antes de las rampas mal hecha: plana a la cota del extremo MAS BAJO.
					y0 = minf(y0, y1)
					y1 = y0
				# Terreno contra la cara de arriba de la calzada (la rampa), a lo largo y a lo ancho de
				# TODA la calle, con una rejilla mas fina que la de PlanetCity (que mira 3 x 3).
				var sobre := -1e9
				for a in range(0, 13):
					var f := float(a) / 12.0
					var tope: float = y0 + (y1 - y0) * f + Ciudad.CALZADA_SOBRE
					for b in range(-4, 5):
						var w := linea + float(b) / 4.0 * ancho_c * 0.5
						var u := u0 + (u1 - u0) * f
						var xx := u if eje == 0 else w
						var zz := w if eje == 0 else u
						sobre = maxf(sobre, Ciudad._suelo(xx, zz, ctx) - tope)
				total += 1
				if sobre > 0.05:
					tapados += 1
					suma += sobre
					peor = maxf(peor, sobre)
	print("piezas de calle: %d   con el terreno por encima de la calzada: %d (%.0f%%)   peor: %.1f   media de los tapados: %.1f" % [
		total, tapados, 100.0 * tapados / maxf(total, 1), peor, suma / maxf(tapados, 1)])
	var ok := tapados * 50 <= total and peor < 1.5
	print("TODO CORRECTO" if ok else "LAS CALLES QUEDAN ENTERRADAS")
	quit(0 if ok else 1)
	return true
