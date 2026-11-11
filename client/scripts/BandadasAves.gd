extends Node3D

# ============================================================
#  BANDADAS QUE SE ESPANTAN
#
#  Volando bajo y rapido sobre la sabana, el pantano o la pradera, de dia,
#  aparecen bandadas POSADAS en el suelo por delante de la nave; cuando la
#  nave se acerca, levantan el vuelo todas a la vez, huyendo hacia los lados
#  y hacia arriba, y se alejan. Lo que da escala y velocidad a una pasada
#  rasante es justo eso: que algo vivo reaccione a ella.
#
#  Cada comarca su ave: garzas blancas en el pantano, aves oscuras medianas
#  en la sabana, pajarillos pardos en la pradera y el bosque. Una bandada es
#  un MultiMesh; el aleteo lo hace el shader (ave.gdshader) y aqui solo se
#  mueven las posiciones. Solo visual: nadie mas la ve igual, y no importa.
#
#  LA MONTA TAMBIEN EL SPEEDER (Speeder.gd), con su propio perfil
#  (`perfil_speeder()`): a ras de suelo y a 200 km/h las de la nave casi no
#  salian (pedian 108 km/h y aparecian a 200 m), y en speeder es justo
#  cuando mas lucen. El speeder da lo mismo que la nave (planeta, altura,
#  velocidad, morro) y su propia comarca (`pesos_comarca()`): el ambiente
#  de la nave es el del sitio donde esta posada.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")

const MAX_BANDADAS := 3
const ALT_MAX := 90.0
const VEL_MIN := 30.0
const ESPANTA := 120.0
const VIDA_VUELO := 22.0

# Tipo de ave por comarca: [tamaño, color, cuantas, velocidad de crucero]
const TIPOS := {
	"pantano": [1.3, Color(0.93, 0.94, 0.92), 18, 11.0],
	"sabana": [1.2, Color(0.16, 0.13, 0.11), 26, 14.0],
	"pradera": [0.45, Color(0.38, 0.30, 0.22), 34, 12.0],
	"verde": [0.45, Color(0.30, 0.26, 0.20), 30, 12.0],
}

var _nave: Node3D = null
var _malla: ArrayMesh
var _mat: ShaderMaterial
# Cada bandada: {mm, aves: [[pos, vel, fase, frec]], estado, t, tipo}
var _bandadas: Array = []
var _t_busca := 0.0
var espantadas := 0
var nacidas := 0

# El perfil: la nave usa estos; el speeder, perfil_speeder().
var max_bandadas := MAX_BANDADAS
var alt_max := ALT_MAX
var vel_min := VEL_MIN
var espanta := ESPANTA
var cada := 1.5
var delante_min := 150.0
var delante_max := 230.0
var a_los_lados := 50.0
# Cuanto tiene que pesar un bioma con aves para que salgan.
var umbral_bioma := 0.35
# Se espantan tambien a esta distancia en SEGUNDOS de llegada (0: solo
# `espanta`): asi levantan el vuelo por delante, a la vista, y no al lado.
var espanta_segundos := 0.0
var escala_aves := 1.0
var mas_aves := 1.0
# Despegue (m/s hacia fuera y hacia arriba) y parte de la bandada que
# enseña el vientre claro: sobre hierba parda, un pajaro pardo no se ve;
# el destello claro de la bandada al arrancar, si.
var despegue := Vector2(4.0, 8.0)
var claras := 0.0
# Cuanto se siguen pintando las que ya volaron, y a que distancia de la
# camara se retiran (0: sin limite). En speeder quedan atras enseguida y
# ocupaban el hueco de las siguientes.
var vida_vuelo := VIDA_VUELO
var retira_lejos := 0.0
const VIENTRE := Color(0.86, 0.84, 0.78)


func perfil_speeder() -> void:
	max_bandadas = 5
	alt_max = 25.0
	vel_min = 10.0
	espanta = 30.0
	espanta_segundos = 2.2
	cada = 0.6
	delante_min = 140.0
	delante_max = 220.0
	a_los_lados = 10.0
	umbral_bioma = 0.15
	# A 200 km/h un pajarillo de 45 cm no se lee: algo mayores y mas.
	escala_aves = 2.0
	mas_aves = 1.3
	despegue = Vector2(7.0, 12.0)
	claras = 0.5
	vida_vuelo = 8.0
	retira_lejos = 250.0


func _ready() -> void:
	top_level = true
	_malla = _malla_ave()
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://shaders/ave.gdshader")


func configura(nave: Node3D) -> void:
	_nave = nave


# Cuerpo fusiforme y dos alas triangulares. Mide 1 de envergadura.
static func _malla_ave() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tri := func(a: Vector3, b: Vector3, c: Vector3, ua: float, ub: float, uc: float) -> void:
		for par in [[a, ua], [b, ub], [c, uc]]:
			st.set_normal(Vector3.UP)
			st.set_color(Color(1, 1, 1))
			st.set_uv(Vector2(par[1], 0.0))
			st.add_vertex(par[0])
	# Alas (morro en +Z).
	tri.call(Vector3(0.0, 0.0, 0.10), Vector3(0.5, 0.0, -0.05), Vector3(0.0, 0.0, -0.12), 0.0, 1.0, 0.0)
	tri.call(Vector3(0.0, 0.0, 0.10), Vector3(0.0, 0.0, -0.12), Vector3(-0.5, 0.0, -0.05), 0.0, 0.0, 1.0)
	# Cuerpo: un rombo vertical, cabeza y cola.
	tri.call(Vector3(0.0, 0.0, 0.28), Vector3(0.0, 0.05, 0.0), Vector3(0.0, 0.0, -0.30), 0.0, 0.0, 0.0)
	tri.call(Vector3(0.0, 0.0, 0.28), Vector3(0.0, -0.05, 0.0), Vector3(0.0, 0.0, -0.30), 0.0, 0.0, 0.0)
	return st.commit()


func _process(delta: float) -> void:
	if _nave == null or not is_instance_valid(_nave) or delta <= 0.0:
		return
	var planeta: Node3D = _nave._busca_planeta() if _nave.has_method("_busca_planeta") else null
	if planeta == null:
		return
	_t_busca -= delta
	if _t_busca <= 0.0:
		_t_busca = cada
		_quiza_nueva(planeta)
	_mueve(planeta, delta)


func _quiza_nueva(planeta: Node3D) -> void:
	if _bandadas.size() >= max_bandadas or not bool(_nave.get("is_in_atmosphere")) or bool(_nave.get("is_landed")):
		return
	var alt := float(_nave.get("altitude")) if _nave.get("altitude") != null else 9999.0
	var vel := float(_nave.get("current_speed")) if _nave.get("current_speed") != null else 0.0
	if alt > alt_max or vel < vel_min:
		return
	var amb = _nave.get("ambiente")
	if amb == null or (amb.has_method("noche") and amb.noche() > 0.5):
		return
	var pesos: Dictionary = _nave.pesos_comarca() if _nave.has_method("pesos_comarca") else amb.pesos()
	var tipo := ""
	var mejor := umbral_bioma
	for k in TIPOS:
		if float(pesos.get(k, 0.0)) > mejor:
			mejor = float(pesos.get(k, 0.0))
			tipo = k
	if tipo == "":
		return
	# Por delante, a un lado o al otro de la trayectoria.
	var c := planeta.global_position
	var pos := _nave.global_position
	var arriba := (pos - c).normalized()
	var morro: Vector3 = _nave.morro_mundo() if _nave.has_method("morro_mundo") else _nave.global_basis.z
	var adelante := morro - arriba * morro.dot(arriba)
	if adelante.length_squared() < 0.01:
		return
	adelante = adelante.normalized()
	var lado := arriba.cross(adelante)
	var centro := pos + adelante * randf_range(delante_min, delante_max) + lado * randf_range(-a_los_lados, a_los_lados)
	var semilla := float(planeta.get("terrain_seed") if planeta.get("terrain_seed") != null else 0.0)
	var mar := float(planeta.get("sea_level") if planeta.get("sea_level") != null else 0.0)
	var radio := float(planeta.get("planet_radius") if planeta.get("planet_radius") != null else 7000.0)
	var datos: Array = TIPOS[tipo]
	var cuantas: int = int(round(float(datos[2]) * mas_aves))
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	mm.mesh = _malla
	mm.instance_count = cuantas
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = _mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.top_level = true
	mi.extra_cull_margin = 2000.0
	add_child(mi)
	var aves: Array = []
	for i in range(cuantas):
		var off := (lado * randf_range(-14.0, 14.0) + adelante * randf_range(-14.0, 14.0))
		var n := (centro + off - c).normalized()
		var p := c + n * (PatchTerrain.surface_radius(n, radio, semilla, mar) + 0.15)
		aves.append([p, Vector3.ZERO, randf() * TAU, randf_range(13.0, 17.0), randf_range(0.85, 1.15),
			randf() < claras])
	nacidas += 1
	_bandadas.append({"mm": mm, "mi": mi, "aves": aves, "estado": "posada", "t": 0.0,
		"tipo": tipo, "centro": centro})


func _mueve(planeta: Node3D, delta: float) -> void:
	var c := planeta.global_position
	var nave_pos := _nave.global_position
	var cam := get_viewport().get_camera_3d()
	var quedan: Array = []
	var vel := float(_nave.get("current_speed")) if _nave.get("current_speed") != null else 0.0
	var alcance := maxf(espanta, vel * espanta_segundos)
	for b in _bandadas:
		var datos: Array = TIPOS[b["tipo"]]
		var tam: float = float(datos[0]) * escala_aves
		var crucero: float = datos[3]
		var mm: MultiMesh = b["mm"]
		var aves: Array = b["aves"]
		if b["estado"] == "posada" and (b["centro"] as Vector3).distance_to(nave_pos) < alcance:
			b["estado"] = "vuela"
			espantadas += 1
			# Todas a la vez, huyendo de la nave hacia los lados y arriba.
			for a in aves:
				var p: Vector3 = a[0]
				var arriba := (p - c).normalized()
				var huye := p - nave_pos
				huye = (huye - arriba * huye.dot(arriba)).normalized()
				a[1] = huye * randf_range(despegue.x, despegue.y) + arriba * randf_range(despegue.x, despegue.y)
		if b["estado"] == "vuela":
			b["t"] = float(b["t"]) + delta
		var lejos := cam != null and (b["centro"] as Vector3).distance_to(cam.global_position) > 900.0
		var atras: bool = retira_lejos > 0.0 and b["estado"] == "vuela" and cam != null 			and (b["aves"][0][0] as Vector3).distance_to(cam.global_position) > retira_lejos
		if float(b["t"]) > vida_vuelo or atras or (lejos and b["estado"] == "posada"):
			(b["mi"] as Node).queue_free()
			continue
		quedan.append(b)
		for i in range(aves.size()):
			var a: Array = aves[i]
			var p: Vector3 = a[0]
			var arriba := (p - c).normalized()
			var amp := 0.0
			var frec: float = a[3]
			if b["estado"] == "vuela":
				var v: Vector3 = a[1]
				# Acelera hasta la velocidad de crucero y sube hasta unos 30 m;
				# un poco de vaiven propio para que no vuelen en bloque.
				var hor := v - arriba * v.dot(arriba)
				if hor.length() < crucero:
					v += hor.normalized() * 6.0 * delta
				var sube := 0.0 if float(b["t"]) > 4.0 else 3.0
				v += arriba * (sube - v.dot(arriba)) * delta * 0.8
				v += arriba.cross(hor.normalized()) * sin(float(b["t"]) * 1.3 + float(a[2])) * 1.5 * delta
				a[1] = v
				p += v * delta
				a[0] = p
				# Aleteo fuerte al despegar, luego aleteo y planeo.
				amp = 0.9 if float(b["t"]) < 2.5 else (0.6 if sin(float(b["t"]) * 0.7 + float(a[2])) > -0.3 else 0.05)
				frec = frec if float(b["t"]) < 2.5 else frec * 0.6
			var fwd: Vector3 = a[1] if b["estado"] == "vuela" else (arriba.cross(Vector3.RIGHT) if absf(arriba.x) < 0.9 else arriba.cross(Vector3.FORWARD))
			fwd = (fwd - arriba * fwd.dot(arriba))
			if fwd.length_squared() < 0.0001:
				fwd = arriba.cross(Vector3.RIGHT)
			fwd = fwd.normalized()
			var x := arriba.cross(fwd).normalized()
			var s: float = tam * float(a[4])
			mm.set_instance_transform(i, Transform3D(Basis(x * s, arriba * s, fwd * s), p))
			var color: Color = datos[1]
			if a.size() > 5 and a[5]:
				color = VIENTRE
			mm.set_instance_color(i, color)
			mm.set_instance_custom_data(i, Color(float(a[2]), amp, frec, 0.0))
	_bandadas = quedan
