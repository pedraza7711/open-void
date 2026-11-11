extends SceneTree

# Replica en CPU (doble precision) de la cobertura de nubes, para
# distinguir un salto de la funcion de un salto de float32.

func hash13(p3: Vector3) -> float:
	p3 = Vector3(fmod(p3.x * 0.1031, 1.0), fmod(p3.y * 0.1031, 1.0), fmod(p3.z * 0.1031, 1.0))
	p3 = Vector3(p3.x - floor(p3.x), p3.y - floor(p3.y), p3.z - floor(p3.z))
	var d := p3.dot(Vector3(p3.z, p3.y, p3.x) + Vector3(31.32, 31.32, 31.32))
	p3 += Vector3(d, d, d)
	var v := (p3.x + p3.y) * p3.z
	return v - floor(v)

func vnoise(x: Vector3) -> float:
	var i := Vector3(floor(x.x), floor(x.y), floor(x.z))
	var f := x - i
	f = Vector3(f.x * f.x * (3.0 - 2.0 * f.x), f.y * f.y * (3.0 - 2.0 * f.y), f.z * f.z * (3.0 - 2.0 * f.z))
	var c000 := hash13(i)
	var c100 := hash13(i + Vector3(1, 0, 0))
	var c010 := hash13(i + Vector3(0, 1, 0))
	var c110 := hash13(i + Vector3(1, 1, 0))
	var c001 := hash13(i + Vector3(0, 0, 1))
	var c101 := hash13(i + Vector3(1, 0, 1))
	var c011 := hash13(i + Vector3(0, 1, 1))
	var c111 := hash13(i + Vector3(1, 1, 1))
	return lerpf(
		lerpf(lerpf(c000, c100, f.x), lerpf(c010, c110, f.x), f.y),
		lerpf(lerpf(c001, c101, f.x), lerpf(c011, c111, f.x), f.y), f.z)

func fbm(p: Vector3, octaves: int) -> float:
	var v := 0.0
	var a := 0.5
	for i in range(octaves):
		v += a * vnoise(p)
		p = p * 2.03 + Vector3(31.7, 13.1, 57.3)
		a *= 0.5
	return v

func cobertura(n: Vector3, seed_offset: float) -> float:
	var p := n * 3.4 + Vector3(seed_offset, seed_offset, seed_offset)
	var q := Vector3(fbm(p, 3), fbm(p + Vector3(4.1, 1.7, 9.2), 3), fbm(p + Vector3(7.3, 2.9, 3.1), 3))
	return fbm(p + q * 2.6, 5)

func _initialize() -> void:
	# Arco que cruza la zona del salto: se recorre en pasos muy finos y
	# se busca la mayor diferencia entre muestras contiguas.
	var a := Vector3(-0.60, 0.30, 0.74).normalized()
	var b := Vector3(-0.20, 0.55, 0.81).normalized()
	var N := 4000
	var prev := 0.0
	var worst := 0.0
	var worst_t := 0.0
	for i in range(N + 1):
		var t := float(i) / float(N)
		var d := a.slerp(b, t)
		var f := cobertura(d, 8.51)
		if i > 0:
			var jump: float = absf(f - prev)
			if jump > worst:
				worst = jump
				worst_t = t
		prev = f
	print("paso angular = %.5f rad" % (a.angle_to(b) / float(N)))
	print("mayor salto entre muestras contiguas = %.6f  en t=%.4f" % [worst, worst_t])
	quit()
