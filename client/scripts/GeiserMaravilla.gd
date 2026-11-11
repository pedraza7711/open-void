extends Node3D
## EL VAPOR Y LA ERUPCION DEL GEISER GIGANTE (25/10/2026)
##
## Lo monta MaravillasPlaneta debajo del modelo del geiser (en sus ejes y a su escala): el vapor que sale
## siempre de las bocas (las de la ficha de Blender, `vapores`) y, cada pocos minutos, la erupcion: un
## chorro de agua de ~150 m que vuelve a caer, la columna de vapor que sube, se abre y se la lleva el
## viento, y la cortina de agua que salpica junto a la boca.
##
## LA ERUPCION ES LA MISMA PARA TODOS: el ciclo (periodo, duracion y fase en segundos) lo da el servidor
## (server/maravillas.js, `ciclo`) y aqui se mira contra su reloj (NetworkManager.reloj_servidor_ms).
## Dos pilotos que miren el mismo geiser lo ven brotar a la vez.
##
## Tambien hace el humo del VOLCAN (monta_volcan): la columna de varios cientos de metros que se ve desde
## muy lejos y el vapor de las coladas; sin erupcion (no hay ciclo).
##
## Todo son particulas en la GPU con coordenadas locales (el planeta gira y se mueve: con coordenadas
## del mundo el vapor se quedaria atras) y un solo material (maravilla_vapor.gdshader), que va con los
## demas de la maravilla para la bruma del terreno.

const SUBE := 4.0           # s que tarda la erupcion en arrancar del todo
const BAJA := 12.0          # s de la cola en que se va apagando
const RESACA := 70.0        # s despues de la erupcion en que las bocas humean mas
const VISTA_VAPOR := 7000.0     # m: mas lejos no se dibuja el vapor de las bocas
const VISTA_ERUPCION := 60000.0 # m: la columna se ve desde muy lejos (sirve para orientarse)
const G := 9.8

var datos: Dictionary = {}
var material: ShaderMaterial = null
var activa := false
var fuerza := 0.0                  # 0..1 de la erupcion ahora mismo (bancos)

var _quietos: Array = []           # [GPUParticles3D, amount_ratio de base]
var _chorro: GPUParticles3D = null
var _columna: GPUParticles3D = null
var _cortina: GPUParticles3D = null
var _t := 0.0

static var _ruido: Texture2D = null
## Bancos: si es >= 0, el ciclo empieza en ese instante (s, reloj del sistema) y no en el del servidor.
var forzar_desde := -1.0


## El ruido del vapor (una vez para todos los geiseres).
static func ruido() -> Texture2D:
	if _ruido:
		return _ruido
	var fn := FastNoiseLite.new()
	fn.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	fn.frequency = 0.02
	fn.fractal_type = FastNoiseLite.FRACTAL_FBM
	fn.fractal_octaves = 5
	var t := NoiseTexture2D.new()
	t.width = 256
	t.height = 256
	t.seamless = true
	t.generate_mipmaps = true
	t.noise = fn
	_ruido = t
	return t


func monta(m: Dictionary, mat: ShaderMaterial) -> void:
	datos = m
	material = mat
	var viento := _v3(m.get("viento", [0.82, 0.0, -0.57])).normalized()
	_bocas(m, viento)
	_monta_erupcion(m, viento)


## El volcan: la columna de humo (m.humo = base x,y,z, radio, alto, densidad) y el vapor de las coladas.
func monta_volcan(m: Dictionary, mat: ShaderMaterial) -> void:
	datos = m
	material = mat
	var viento := _v3(m.get("viento", [0.82, 0.0, -0.57])).normalized()
	_bocas(m, viento)
	var h: Array = m.get("humo", [])
	if h.size() < 6:
		return
	var base := Vector3(float(h[0]), float(h[1]), float(h[2]))
	var radio := float(h[3])
	var alto := float(h[4])
	var vida := 50.0
	var pm := _proceso()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pm.emission_sphere_radius = radio * 0.5
	pm.direction = Vector3.UP
	pm.spread = 8.0
	# Sube rapido al salir y se frena (rozamiento): asi llega a `alto` y se queda alli abriendose.
	pm.initial_velocity_min = alto / vida * 2.6
	pm.initial_velocity_max = alto / vida * 3.4
	pm.damping_min = alto / vida * 0.05
	pm.damping_max = alto / vida * 0.08
	pm.gravity = Vector3.UP * 0.15 + viento * alto / 900.0
	pm.scale_min = radio * 1.8
	pm.scale_max = radio * 2.6
	pm.scale_curve = _curva([[0.0, 0.4], [0.3, 1.2], [1.0, 3.2]])
	pm.color_ramp = _rampa(0.55, Color(0.34, 0.32, 0.31), 0.04, 0.5)
	var gp := _sistema("Humo", 150, vida, pm, 95000.0, alto * 1.6)
	gp.position = base
	gp.preprocess = vida
	gp.emitting = true
	_columna = gp


func _bocas(m: Dictionary, viento: Vector3) -> void:
	for v in m.get("vapores", []):
		if not (v is Array) or (v as Array).size() < 7:
			continue
		var c := Vector3(float(v[0]), float(v[1]), float(v[2]))
		var rx := float(v[3])
		var ry := float(v[4])
		var rz := float(v[5])
		var d := float(v[6])
		var r := maxf(rx, rz)
		var pm := _proceso()
		pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
		pm.emission_box_extents = Vector3(rx * 0.55, ry * 0.25, rz * 0.55)
		pm.direction = Vector3.UP
		pm.spread = 20.0
		pm.initial_velocity_min = 1.0
		pm.initial_velocity_max = 2.4
		pm.gravity = viento * 0.6 + Vector3.UP * 0.25
		pm.damping_min = 0.1
		pm.damping_max = 0.3
		pm.scale_min = r * 0.55
		pm.scale_max = r * 0.95
		pm.scale_curve = _curva([[0.0, 0.45], [0.5, 1.0], [1.0, 1.6]])
		pm.color_ramp = _rampa(clampf(d * 3.5, 0.12, 0.5), Color(0.95, 0.96, 0.98))
		var gp := _sistema("Vapor", clampi(int(r * 1.6), 10, 36), 9.0, pm, VISTA_VAPOR)
		gp.position = c - Vector3(0, ry * 0.4, 0)
		gp.preprocess = 9.0
		gp.emitting = true
		_quietos.append([gp, 0.65])


func _monta_erupcion(m: Dictionary, viento: Vector3) -> void:
	var boca := _v3(m.get("boca", [0, 0, 0]))
	var alto := float(m.get("chorro", 150.0))
	var v0 := sqrt(2.0 * G * alto) * 1.08      # lo justo (con el rozamiento) para subir `alto`
	# El chorro: agua pulverizada, densa y blanca, que sube rapido y vuelve a caer.
	var pc := _proceso()
	pc.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pc.emission_sphere_radius = 1.6
	pc.direction = Vector3.UP
	pc.spread = 3.5
	pc.initial_velocity_min = v0 * 0.88
	pc.initial_velocity_max = v0
	pc.gravity = Vector3(0, -G, 0) + viento * 1.2
	pc.damping_min = 0.5
	pc.damping_max = 1.0
	pc.scale_min = 6.0
	pc.scale_max = 9.0
	pc.scale_curve = _curva([[0.0, 0.5], [0.4, 1.3], [1.0, 2.4]])
	pc.color_ramp = _rampa(0.95, Color(0.86, 0.89, 0.94), 0.04, 0.6)
	_chorro = _sistema("Chorro", 170, v0 / G * 1.7, pc, VISTA_ERUPCION)
	_chorro.position = boca
	# La columna de vapor: sube mas despacio, se abre y la tuerce el viento.
	var pv := _proceso()
	pv.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	pv.emission_sphere_radius = 5.0
	pv.direction = Vector3.UP
	pv.spread = 7.0
	pv.initial_velocity_min = v0 * 0.3
	pv.initial_velocity_max = v0 * 0.42
	pv.gravity = Vector3.UP * 0.4 + viento * 1.4
	pv.damping_min = 1.6
	pv.damping_max = 2.4
	pv.scale_min = 14.0
	pv.scale_max = 20.0
	pv.scale_curve = _curva([[0.0, 0.6], [0.3, 1.5], [1.0, 3.6]])
	pv.color_ramp = _rampa(0.65, Color(0.9, 0.92, 0.95), 0.06, 0.5)
	_columna = _sistema("Columna", 80, 22.0, pv, VISTA_ERUPCION)
	_columna.position = boca + Vector3(0, 4.0, 0)
	# La cortina que cae y salpica alrededor de la boca.
	var pk := _proceso()
	pk.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	pk.emission_ring_axis = Vector3.UP
	pk.emission_ring_radius = alto * 0.06
	pk.emission_ring_inner_radius = alto * 0.02
	pk.emission_ring_height = 2.0
	pk.direction = Vector3.UP
	pk.spread = 50.0
	pk.initial_velocity_min = 3.0
	pk.initial_velocity_max = 8.0
	pk.gravity = Vector3(0, -2.5, 0) + viento * 0.8
	pk.scale_min = 9.0
	pk.scale_max = 18.0
	pk.scale_curve = _curva([[0.0, 0.5], [1.0, 1.8]])
	pk.color_ramp = _rampa(0.45, Color(0.94, 0.96, 0.98))
	_cortina = _sistema("Cortina", 40, 6.0, pk, VISTA_ERUPCION * 0.5)
	_cortina.position = boca + Vector3(0, 3.0, 0)
	# Si se monta en plena erupcion, que no empiece de cero (el chorro ya arriba).
	var e := estado()
	if e["activa"]:
		_chorro.preprocess = minf(float(e["lleva"]), _chorro.lifetime)
		_columna.preprocess = minf(float(e["lleva"]), _columna.lifetime)
	_aplica(e)


func _v3(a) -> Vector3:
	if a is Array and (a as Array).size() >= 3:
		return Vector3(float(a[0]), float(a[1]), float(a[2]))
	return Vector3.ZERO


func _proceso() -> ParticleProcessMaterial:
	var pm := ParticleProcessMaterial.new()
	pm.angle_min = -180.0
	pm.angle_max = 180.0
	pm.angular_velocity_min = -6.0
	pm.angular_velocity_max = 6.0
	return pm


func _curva(puntos: Array) -> CurveTexture:
	var c := Curve.new()
	c.max_value = 5.0
	for p in puntos:
		c.add_point(Vector2(float(p[0]), float(p[1])))
	var t := CurveTexture.new()
	t.curve = c
	return t


## Opacidad a lo largo de la vida: entra en `entra`, se mantiene y se apaga desde `sale`.
func _rampa(a: float, col: Color, entra := 0.15, sale := 0.55) -> GradientTexture1D:
	var g := Gradient.new()
	g.set_color(0, Color(col.r, col.g, col.b, 0.0))
	g.set_color(1, Color(col.r, col.g, col.b, 0.0))
	g.add_point(entra, Color(col.r, col.g, col.b, a))
	g.add_point(sale, Color(col.r, col.g, col.b, a * 0.7))
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


func _sistema(nombre: String, cantidad: int, vida: float, pm: ParticleProcessMaterial, vista: float, alto_caja := -1.0) -> GPUParticles3D:
	var gp := GPUParticles3D.new()
	gp.name = nombre
	gp.amount = cantidad
	gp.lifetime = vida
	gp.local_coords = true
	gp.process_material = pm
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	gp.draw_pass_1 = q
	gp.material_override = material
	gp.draw_order = GPUParticles3D.DRAW_ORDER_VIEW_DEPTH
	gp.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var h := alto_caja if alto_caja > 0.0 else float(datos.get("chorro", 150.0)) * 1.4
	gp.visibility_aabb = AABB(Vector3(-h, -20.0, -h), Vector3(2.0 * h, h + 40.0, 2.0 * h))
	gp.visibility_range_end = vista
	gp.visibility_range_end_margin = vista * 0.1
	gp.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF
	gp.emitting = false
	add_child(gp)
	return gp


## Donde va el ciclo ahora (reloj del servidor): {activa, lleva (s desde que empezo), desde (s desde
## que acabo la ultima), fuerza 0..1}.
func estado() -> Dictionary:
	var ciclo: Dictionary = datos.get("ciclo", {})
	var periodo := maxf(float(ciclo.get("periodo", 360.0)), 1.0)
	var dura := float(ciclo.get("dura", 60.0))
	var red: Node = get_tree().root.get_node_or_null("NetworkManager") if is_inside_tree() else null
	var ahora := Time.get_unix_time_from_system() + (float(red.get("reloj_servidor_ms")) if red else 0.0) / 1000.0
	var t := fposmod(ahora + float(ciclo.get("fase", 0.0)), periodo)
	if forzar_desde >= 0.0:
		t = fposmod(Time.get_unix_time_from_system() - forzar_desde, periodo)
	var act := t < dura
	var f := 0.0
	if act:
		f = smoothstep(0.0, SUBE, t) * (1.0 - smoothstep(dura - BAJA, dura, t))
	return {"activa": act, "lleva": t, "desde": t - dura if not act else 0.0, "fuerza": f, "falta": periodo - t if not act else 0.0}


func _process(delta: float) -> void:
	if not datos.has("ciclo"):
		return
	_t -= delta
	if _t > 0.0:
		return
	_t = 0.25
	_aplica(estado())


func _aplica(e: Dictionary) -> void:
	activa = e["activa"]
	fuerza = e["fuerza"]
	for s in [_chorro, _columna, _cortina]:
		if s == null:
			continue
		(s as GPUParticles3D).emitting = activa and fuerza > 0.02
		(s as GPUParticles3D).amount_ratio = clampf(fuerza, 0.05, 1.0)
	# Las bocas humean mas en la erupcion y un rato despues.
	var resaca := 1.0 if activa else 1.0 - smoothstep(0.0, RESACA, float(e["desde"]))
	for q in _quietos:
		var gp: GPUParticles3D = q[0]
		gp.emitting = true
		gp.amount_ratio = clampf(float(q[1]) + (1.0 - float(q[1])) * resaca, 0.0, 1.0)
