extends Node

# ============================================================
#  ATRAVESAR NUBES
#
#  Cuanta nube hay donde esta la CAMARA, con la misma cuenta que dibuja las
#  nubes (cloud_field.gdshaderinc: cobertura por senos y la textura de
#  forma de CloudNoise, muestreada aqui en la CPU). Con eso:
#    - el cristal de la cabina se moja (SalpicaduraAgua.set_nube),
#    - la nave se zarandea (VibracionCabina lee `en_nube` de la nave),
#    - y suena el viento fuerte (SonidoAmbiente).
#
#  Solo visual. La nube que se ve y la que moja son la misma porque es la
#  misma funcion; el viento de la capa usa el reloj del motor, como el TIME
#  del shader (puede desfasar unas decimas, que no se notan dentro de una
#  nube).
# ============================================================

const CloudNoise = preload("res://scripts/CloudNoise.gd")

var _nave: Node3D = null
var _imgs: Array = []
var _lado := 0
var dentro := 0.0


func configura(nave: Node3D) -> void:
	_nave = nave


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave):
		return
	var cam := get_viewport().get_camera_3d()
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	var d := 0.0
	if cam != null and planeta != null and bool(_nave.get("is_in_atmosphere")) and planeta.has_method("nubes_base"):
		d = densidad(cam.global_position - planeta.global_position, planeta)
	var obj := smoothstep(0.04, 0.30, d)
	dentro = move_toward(dentro, obj, delta * 2.5)
	_nave.set("en_nube", dentro)
	var salpica = _nave.get("salpicadura")
	if salpica and salpica.has_method("set_nube"):
		salpica.set_nube(dentro)


# Copia de cf_density (sin erosion) con los parametros del planeta.
func densidad(rel: Vector3, planeta: Node) -> float:
	var abajo: float = planeta.nubes_base()
	var arriba: float = planeta.nubes_techo()
	var r := rel.length()
	var h := (r - abajo) / maxf(arriba - abajo, 1.0)
	if h < 0.0 or h > 1.0:
		return 0.0
	var tipo := str(planeta.get("planet_type"))
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0) * 2.3
	# La MISMA cobertura que la capa que dibuja las nubes (ShipController.nubes()).
	var base_cob: float = float(planeta.nubes()["cobertura"]) if planeta.has_method("nubes") 		else (0.40 if tipo == "volcanic" else 0.55)
	var cob := cobertura(rel / r, semilla, base_cob)
	if cob <= 0.01:
		return 0.0
	var t := float(Time.get_ticks_msec()) / 1000.0
	var viento := Vector3(t * 5.0, 0.0, t * 5.0 * 0.6)
	# Tiempo local (cf_tiempo): sistemas de 8-30 km y la cima de la nube.
	var wa := _muestra((Vector3(rel.y, rel.z, rel.x) + viento * 0.3) / 27000.0)
	var wb := _muestra((Vector3(rel.z, rel.x, rel.y) * 0.83 + viento * 0.6) / 9300.0)
	var w := smoothstep(0.30, 0.70, wa * 0.62 + wb * 0.38)
	cob = clampf(cob + (w - 0.5) * 0.9, 0.0, 1.0)
	if cob <= 0.01:
		return 0.0
	var cima := lerpf(0.55, 1.0, w)
	var grad := smoothstep(0.0, 0.14, h) * (1.0 - smoothstep(cima * 0.5, cima, h))
	var escala := 1500.0
	var base := _muestra((rel + viento) / escala)
	var base2 := _muestra((Vector3(rel.z, rel.x, rel.y) * 0.41 + viento * 0.5) / (escala * 0.37))
	base = base * 0.68 + base2 * 0.32
	return clampf((base - (1.0 - cob)) / maxf(cob, 0.001), 0.0, 1.0) * grad


static func cobertura(n: Vector3, semilla: float, coverage: float) -> float:
	var q := n * 3.1 + Vector3.ONE * semilla
	q += Vector3(
		sin(q.y * 1.7 + 2.1) * cos(q.z * 1.3),
		sin(q.z * 1.9 + 4.3) * cos(q.x * 1.1),
		sin(q.x * 2.3 + 1.7) * cos(q.y * 1.5)) * 0.7
	var f := sin(q.x * 1.4) * cos(q.z * 1.2) + 0.5 * sin(q.z * 2.7 + q.y * 2.1) * cos(q.x * 2.3)
	f = clampf(f / 1.5 * 0.5 + 0.5, 0.0, 1.0)
	var banda := 0.80 + 0.20 * sin(n.y * 5.4 + 1.1)
	return clampf(f * banda * 1.25 + (coverage - 0.5) * 1.4, 0.0, 1.0)


# Muestra trilineal con repeticion de la textura de forma (coordenadas en
# repeticiones, como el sampler3D con repeat_enable).
func _muestra(p: Vector3) -> float:
	if _imgs.is_empty():
		_imgs = CloudNoise.shape_images()
		_lado = _imgs.size()
		if _lado == 0:
			return 0.0
	var f := Vector3(fposmod(p.x, 1.0), fposmod(p.y, 1.0), fposmod(p.z, 1.0)) * float(_lado) - Vector3.ONE * 0.5
	var i0 := Vector3i(floori(f.x), floori(f.y), floori(f.z))
	var w := f - Vector3(i0)
	var acc := 0.0
	for dz in range(2):
		for dy in range(2):
			for dx in range(2):
				var x := posmod(i0.x + dx, _lado)
				var y := posmod(i0.y + dy, _lado)
				var z := posmod(i0.z + dz, _lado)
				var v: float = (_imgs[z] as Image).get_pixel(x, y).r
				acc += v * (w.x if dx == 1 else 1.0 - w.x) * (w.y if dy == 1 else 1.0 - w.y) \
					* (w.z if dz == 1 else 1.0 - w.z)
	return acc
