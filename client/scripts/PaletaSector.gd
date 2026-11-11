extends RefCounted

# ============================================================
#  PALETA DEL SECTOR: el color de la nebulosa de fondo sale de
#  los planetas del sistema.
#
#  Cada familia de planeta (server/receta_planeta.js) y cada
#  variante de gigante gaseoso tiene su paleta de nebulosa. El
#  planeta que mas pesa (radio; los gaseosos, mas) pone el tono
#  dominante; el siguiente de OTRA familia pone el acento. Asi un
#  sistema con un mundo volcanico se ve rojo y uno con un gigante
#  neptuniano, indigo, y al saltar se nota el cambio.
#
#  La forma (donde cae la nebulosa, su escala, los carriles de
#  polvo) sale de una semilla del propio sistema: dos sistemas
#  de la misma familia tampoco se ven iguales.
#
#  Lo usan SpaceEnvironment.gd (juego) y tests/cielo_sectores.gd.
# ============================================================

# frio: cuerpo de la nebulosa. realce: zonas brillantes. hondo: velos
# oscuros. acento: manchas de otro color. fondo: el vacio entre nubes.
# brillo: cuanto luce la nebulosa en ese sector.
const PALETAS := {
	"templado": {
		"frio": Color(0.06, 0.24, 0.60), "realce": Color(0.18, 0.62, 0.82),
		"hondo": Color(0.26, 0.13, 0.42), "acento": Color(0.52, 0.26, 0.12),
		"fondo": Color(0.004, 0.010, 0.026), "brillo": 1.0,
	},
	"helado": {
		"frio": Color(0.05, 0.36, 0.48), "realce": Color(0.55, 0.90, 0.96),
		"hondo": Color(0.08, 0.16, 0.40), "acento": Color(0.62, 0.44, 0.66),
		"fondo": Color(0.004, 0.016, 0.022), "brillo": 1.05,
	},
	"arido": {
		"frio": Color(0.52, 0.30, 0.10), "realce": Color(0.98, 0.72, 0.36),
		"hondo": Color(0.28, 0.11, 0.07), "acento": Color(0.30, 0.42, 0.58),
		"fondo": Color(0.018, 0.011, 0.006), "brillo": 0.95,
	},
	"canon": {
		"frio": Color(0.56, 0.20, 0.09), "realce": Color(0.98, 0.56, 0.28),
		"hondo": Color(0.30, 0.08, 0.16), "acento": Color(0.18, 0.44, 0.52),
		"fondo": Color(0.018, 0.008, 0.006), "brillo": 0.95,
	},
	"volcanico": {
		"frio": Color(0.55, 0.05, 0.04), "realce": Color(1.00, 0.40, 0.10),
		"hondo": Color(0.30, 0.03, 0.20), "acento": Color(0.96, 0.78, 0.38),
		"fondo": Color(0.020, 0.004, 0.006), "brillo": 1.05,
	},
	"exotico": {
		"frio": Color(0.34, 0.08, 0.55), "realce": Color(0.92, 0.36, 0.78),
		"hondo": Color(0.10, 0.05, 0.36), "acento": Color(0.14, 0.72, 0.46),
		"fondo": Color(0.010, 0.004, 0.020), "brillo": 1.05,
	},
	"gas_joviano": {
		"frio": Color(0.50, 0.28, 0.14), "realce": Color(1.00, 0.80, 0.54),
		"hondo": Color(0.34, 0.14, 0.12), "acento": Color(0.40, 0.30, 0.62),
		"fondo": Color(0.016, 0.010, 0.008), "brillo": 1.0,
	},
	"gas_neptuniano": {
		"frio": Color(0.10, 0.12, 0.62), "realce": Color(0.46, 0.56, 1.00),
		"hondo": Color(0.30, 0.10, 0.60), "acento": Color(0.18, 0.72, 0.80),
		"fondo": Color(0.006, 0.006, 0.030), "brillo": 1.1,
	},
	"gas_saturnino": {
		"frio": Color(0.48, 0.40, 0.16), "realce": Color(1.00, 0.92, 0.62),
		"hondo": Color(0.26, 0.18, 0.10), "acento": Color(0.56, 0.40, 0.72),
		"fondo": Color(0.014, 0.012, 0.006), "brillo": 0.95,
	},
	"gas_toxico": {
		"frio": Color(0.20, 0.42, 0.08), "realce": Color(0.80, 0.96, 0.30),
		"hondo": Color(0.08, 0.24, 0.18), "acento": Color(0.92, 0.60, 0.12),
		"fondo": Color(0.008, 0.014, 0.004), "brillo": 1.0,
	},
}

# Los planetas hechos a mano no traen perfil: su tipo de juego.
const POR_TIPO := {
	"terrestrial": "templado", "canyon": "canon", "volcanic": "volcanico", "gas": "gas_joviano",
}


# Clave de PALETAS de un planeta.
static func clave_de(tipo: String, perfil: Dictionary) -> String:
	var fam := str(perfil.get("familia", ""))
	if fam == "gaseoso" or (fam == "" and tipo == "gas"):
		var k := "gas_" + str(perfil.get("variante", "joviano"))
		return k if PALETAS.has(k) else "gas_joviano"
	if PALETAS.has(fam):
		return fam
	return POR_TIPO.get(tipo, "templado")


# planetas: [{tipo, perfil, radio, pos}]. Devuelve los parametros del
# shader nebula_sky (nombres de sus uniforms) y "bruma" para el cinturon.
static func calcula(planetas: Array) -> Dictionary:
	# Peso de cada familia: la suma de radios, los gaseosos al 150 %.
	var pesos := {}
	var firma := ""
	for pl in planetas:
		var k := clave_de(str(pl.get("tipo", "")), pl.get("perfil", {}) as Dictionary)
		var w := float(pl.get("radio", 7000.0)) * (1.5 if k.begins_with("gas_") else 1.0)
		pesos[k] = float(pesos.get(k, 0.0)) + w
		var p: Vector3 = pl.get("pos", Vector3.ZERO)
		firma += "%s%d,%d,%d;" % [k, roundi(p.x / 100.0), roundi(p.y / 100.0), roundi(p.z / 100.0)]
	var orden: Array = pesos.keys()
	orden.sort_custom(func(a, b): return pesos[a] > pesos[b])
	var dom: String = orden[0] if not orden.is_empty() else "templado"
	var sec: String = orden[1] if orden.size() > 1 else dom
	var D: Dictionary = PALETAS[dom]
	var S: Dictionary = PALETAS[sec]

	var rng := RandomNumberGenerator.new()
	rng.seed = absi(hash(firma)) + 1

	var acento: Color = D["acento"] if sec == dom else (S["realce"] as Color).lerp(S["frio"], 0.35)
	var hondo: Color = D["hondo"] if sec == dom else (D["hondo"] as Color).lerp(S["hondo"], 0.35)

	# Eje del "plano" donde se concentra la nebulosa: cada sistema el suyo.
	var eje := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
	if eje.length() < 0.1:
		eje = Vector3.UP
	return {
		"clave": dom,
		"secundaria": sec,
		"deep_space_color": D["fondo"],
		"nebula_cold": D["frio"],
		"nebula_cyan": D["realce"],
		"nebula_violet": hondo,
		"nebula_warm": acento,
		"nebula_intensity": float(D["brillo"]) * rng.randf_range(0.95, 1.2),
		"nebula_scale": rng.randf_range(1.15, 1.7),
		"nebula_offset": Vector3(rng.randf_range(0, 90), rng.randf_range(0, 90), rng.randf_range(0, 90)),
		"band_axis": eje.normalized(),
		"band_width": rng.randf_range(0.45, 0.85),
		"dust_lane_strength": rng.randf_range(0.6, 0.8),
		"haze_strength": rng.randf_range(0.8, 1.2),
		"bruma": (D["frio"] as Color).lerp(D["realce"], 0.3),
		# Niebla volumetrica del Environment: es la que hace el gran
		# resplandor al mirar hacia el sol. Mas clara que la nebulosa.
		"niebla": (D["realce"] as Color).lerp(D["frio"], 0.45).lerp(Color.WHITE, 0.25),
		"niebla_emision": (D["frio"] as Color) * 0.26,
	}


# Mismo calculo leyendo los nodos de planeta del juego (ShipController).
static func de_nodos(nodos: Array) -> Dictionary:
	var lista: Array = []
	for n in nodos:
		var perfil = n.get("perfil")
		lista.append({
			"tipo": str(n.get("planet_type")),
			"perfil": perfil if perfil is Dictionary else {},
			"radio": float(n.get("planet_radius")),
			"pos": (n as Node3D).global_position,
		})
	return calcula(lista)


# Vuelca la paleta en el material del cielo y, si se pasa, en la niebla
# volumetrica del Environment.
static func aplica(mat: ShaderMaterial, pal: Dictionary, env: Environment = null) -> void:
	if env and pal.has("niebla"):
		env.volumetric_fog_albedo = pal["niebla"]
		env.volumetric_fog_emission = pal["niebla_emision"]
	for k in ["deep_space_color", "nebula_cold", "nebula_cyan", "nebula_violet", "nebula_warm",
			"nebula_intensity", "nebula_scale", "nebula_offset", "band_axis", "band_width",
			"dust_lane_strength", "haze_strength"]:
		if pal.has(k):
			mat.set_shader_parameter(k, pal[k])
