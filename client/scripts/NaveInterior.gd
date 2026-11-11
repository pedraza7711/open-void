class_name NaveInterior
extends Node3D

# ============================================================
#  INTERIOR TRANSITABLE DE UNA NAVE (fase 1: solo ANCLADA/aterrizada)
#
#  A diferencia del subte (CiudadMetro.gd), esta escena se instancia en
#  la posicion Y ORIENTACION REALES de la nave -no en una burbuja lejana-,
#  a pedido explicito: con la burbuja la ventana y el hueco de la
#  escotilla mostraban siempre lo mismo sin importar donde habia
#  aterrizado la nave de verdad ("se siente instanciado"). HangarInterior
#  calcula la posicion real (ver _monta_interior(), reusa el mismo punto
#  que ya usa el cartel/anillo de la escotilla).
#
#  El costo aceptado a proposito: la malla (~20 m de proa a popa) puede
#  asomar por el terreno o un edificio real si no hay espacio de sobra
#  alrededor -no hay modelo exterior propio todavia que reserve ese
#  hueco-. Sigue siendo local y sin colision fisica para nadie mas: solo
#  quien entra ve/pisa esta malla.
#
#  La malla la modela Blender (tools/blender_nave_<clase>_interior.py),
#  siempre con el mismo convenio: origen en el UMBRAL de la escotilla,
#  la puerta mira a -x, el interior se extiende hacia +x.
#
#  Colision: la malla NO esta bajo ningun nodo escalado -esta escena
#  vive a escala 1.0, la de un CharacterBody3D humano normal-, asi que
#  el problema de mallas concavas bajo una base zurda (ver HangarCiudad.gd)
#  no se da aqui: create_trimesh_collision() de Godot basta.
# ============================================================

const RUTA_GLB := "res://assets/naves/%s_interior.glb"
const ANIMACIONES_NAVE := preload("res://scripts/AnimacionesNave.gd")

# NAVES CON EL INTERIOR DENTRO DE SU PROPIO MODELO.
#
# Las de arriba traen el interior en un .glb aparte, hecho a medida con el
# convenio de este archivo. La Freelancer MAX (25/9/2026, la del
# explorador) lo trae DENTRO del modelo exterior, a tamaño real: cabina,
# pasillo, literas, cocina y bodega, con la rampa de popa como entrada.
# En vez de exportar otro archivo se usa el mismo, colocado para que
# cumpla el convenio: el umbral de la rampa en el origen, la popa hacia -x
# y el morro hacia +x. Todo lo de abajo esta en coordenadas del .glb
# (morro en -Z, arriba +Y, tren apoyado en y=0).
#
#   umbral     lo alto de la rampa, 8 cm bajo el suelo de la bodega
#   a_nave     del .glb al pivote visual de la nave del juego (ver
#              ShipController.monta_freelancer: medio giro y 3 abajo)
#   pie_rampa  donde se pisa para entrar desde fuera (la rampa bajada
#              llega al suelo en z=23,4)
#   sin_colision  piezas que no se hornean: el casco por fuera, los
#              cristales, la rampa (fuera del umbral) y todo lo que se
#              mueve -una colision horneada no sigue a la animacion-
#   compartimentos  lo que se abre con [E]: animacion, donde hay que
#              estar (a ras de suelo) y como se llama
const INTEGRADOS := {
	"scout": {
		"modelo": "res://assets/naves/freelancer_max.glb",
		# Los sistemas de a bordo (punto 21 del ROADMAP): piezas, cables, piso
		# tecnico de las bahias y soportes, en las coordenadas del .glb de la
		# nave (naves/sistemas/generar_piezas.py --interior). Sin colision:
		# casi todo queda tras los registros, y lo que asoma (el cuadro) lleva
		# su caja en SistemasNave.gd.
		"sistemas": "res://assets/naves/freelancer_sistemas.glb",
		"umbral": Vector3(0.0, 1.37, 17.3),
		"a_nave": Transform3D(Basis(Vector3(-1, 0, 0), Vector3(0, 1, 0), Vector3(0, 0, -1)), Vector3(0, -3, 0)),
		"pie_rampa": Vector3(0.0, 0.1, 25.0),
		"sin_colision": ["Freelancer_Exterior", "Freelancer_Cristales", "Freelancer_Rampa", "Piston_",
			"Tren_", "Taquilla_", "Cajon_"],
		# Puertas que se abren al cargar (coords del .glb). La de la cabina
		# esta modelada CERRADA: el mamparo (material de `pared_material`) es
		# una caja maciza de 4,5 x 4,1 sin hueco, con la hoja (una placa de
		# `hoja_material`) pegada encima. Sin abrirla, la cabina no se pisa.
		# Se quita la hoja, se quitan las dos caras grandes del mamparo y se
		# ponen en su lugar una pared con el hueco, sus jambas, dintel y
		# umbral. El marco amarillo, que ya rodea el hueco, se queda.
		"puertas": [
			{"malla": "Freelancer_Interior", "pared_material": "FL_Int_Claro", "hoja_material": "FL_Int_Panel",
				"pared": AABB(Vector3(-2.26, 1.54, -9.3), Vector3(4.52, 4.12, 0.2)),
				"hueco": Rect2(-0.62, 2.38, 1.24, 2.14), "corredera": true},
		],
		# Tapas del casco EXTERIOR que cruzan el pasillo por dentro: los
		# extremos de las piezas del cuello (planos z=-5,2 y z=-8,6). Desde
		# fuera quedan ocultas; desde el pasillo lo taparian todo de naranja.
		"tapas": [
			{"malla": "Freelancer_Exterior", "caja": AABB(Vector3(-2.5, 1.4, -9.0), Vector3(5.0, 4.5, 5.0)),
				"planos_z": [-5.2, -8.6]},
		],
		# Huecos del modelo que se ven desde dentro. El marco amarillo de la
		# puerta del mamparo de la bodega (superelipse de 1,3 x 1,45 de
		# semiejes, centro a 2,8) llega a 4,25 y el dintel empieza en 4,7:
		# por la franja de en medio y las esquinas redondeadas se veia la
		# zona de tripulacion. Placa en el plano del mamparo, con el agujero
		# de la forma del marco un poco por dentro de su borde (queda oculto
		# en el grosor del marco). Coordenadas del .glb (x, y; plano z).
		"rellenos": [
			{"material": "FL_Int_Claro", "plano_z": 3.6, "rect": Rect2(-1.32, 1.45, 2.64, 3.27),
				"centro": Vector2(0.0, 2.8), "semiejes": Vector2(1.24, 1.39), "n": 5.0},
		],
		# LA COLISION PARA CAMINAR, SIN MENUDENCIAS. Hornear la malla del
		# interior tal cual eran 38.000 triangulos, muchos diminutos justo
		# donde se pisa (argollas, letras y marcas del suelo, luces,
		# pantallas): caminando, cada paso de fisica se llevaba 15 ms
		# -tirones de 35 ms, medido en el juego real, ver
		# tests/rendimiento_interior.gd-. Fuera: estos materiales enteros, y
		# de los demas los triangulos de menos de `area_min` m2 (biseles),
		# salvo los del suelo, que se quedan todos.
		"colision": {"malla": "Freelancer_Interior",
			"sin": ["FL_Metal", "FL_Cromo", "FL_Int_Blanco", "FL_Int_Rojo", "FL_Rayas", "FL_Int_Luz",
				"FL_Int_Luz_Calida", "FL_Luz", "FL_Luz_Roja", "FL_Luz_Verde", "FL_Luz_Azul", "FL_Luz_Ambar",
				"FL_Pantalla", "FL_Pantalla_Ambar", "FL_Pantalla_Verde", "FL_Int_Tela", "FL_Int_Cojin",
				"FL_Int_Naranja", "FL_Amarillo"],
			"enteros": ["FL_Int_Suelo"],
			"area_min": 0.004},
		# La bodega viene con contenedores SCU de adorno, fundidos en la malla
		# del interior (generar_freelancer_max.py, "contenedores SCU apilados"):
		# ocho pequeños a babor y dos grandes a estribor. Se quitan por
		# material dentro de su caja (coords del .glb), sin tocar el suelo,
		# las paredes ni las anillas, que son de otros materiales o estan fuera.
		"vaciar": [
			{"malla": "Freelancer_Interior",
				"materiales": ["FL_Int_Panel", "FL_Gris", "FL_Int_Claro", "FL_Amarillo"],
				"cajas": [AABB(Vector3(-3.15, 1.40, 5.35), Vector3(2.6, 2.6, 4.1)),
					AABB(Vector3(1.12, 1.40, 5.2), Vector3(1.36, 1.4, 5.6))]},
		],
		# Rampas invisibles, en coordenadas DEL INTERIOR: [desde, hasta, ancho].
		# Del piso de la tripulacion (0,08) al del pasillo (0,80) el modelo
		# sube de golpe, 0,72 en 0,2 m: para una capsula es una pared. La
		# rampa lo salva a unos 30 grados, por el centro del paso.
		"rampas": [
			# Termina 5 cm POR ENCIMA del canto del piso alto (0,79 en x=21,45):
			# un canto que asoma aunque sea un par de centimetros frena la capsula.
			[Vector3(20.1, 0.08, 0.0), Vector3(21.45, 0.84, 0.0), 2.2],
			# Y el umbral de la puerta de la cabina: 0,25 de golpe (0,80 -> 1,05).
			[Vector3(25.4, 0.80, 0.0), Vector3(26.35, 1.09, 0.0), 1.1],
		],
		# El asiento del piloto (el unico, en el centro de la cabina),
		# en coordenadas DEL INTERIOR: `donde` es donde se pone uno delante
		# para sentarse con [E] y `ojo` donde quedan los ojos ya sentado (el
		# OJO_FREELANCER de ShipController, pasado al interior).
		"asiento": {"donde": Vector3(30.1, 1.05, 0.0), "ojo": Vector3(31.05, 2.53, 0.0)},
		"compartimentos": [
			{"anim": "Taquilla_Capitan_Abrir", "donde": Vector3(-0.7, 2.25, -10.7), "nombre": "la taquilla del capitán"},
			{"anim": "Taquilla_Copiloto_Abrir", "donde": Vector3(0.6, 2.25, -10.7), "nombre": "la taquilla del copiloto"},
			{"anim": "Cajon_Capitan_Abrir", "donde": Vector3(-1.2, 2.25, -14.0), "nombre": "el cajón del capitán"},
			{"anim": "Cajon_Copiloto_Abrir", "donde": Vector3(1.1, 2.25, -14.0), "nombre": "el cajón del copiloto"},
		],
	},
}
# El asiento del piloto de la clase (ver "asiento" en INTEGRADOS), o vacio.
static func asiento(clase: String) -> Dictionary:
	if not INTEGRADOS.has(clase):
		return {}
	return INTEGRADOS[clase].get("asiento", {})

# A que distancia (en planta) del asiento se ofrece sentarse.
const ALCANCE_ASIENTO := 0.9
# A que distancia (en planta) de un compartimento se ofrece abrirlo.
const ALCANCE_COMPARTIMENTO := 1.3


static func es_integrado(clase: String) -> bool:
	return INTEGRADOS.has(clase) and ResourceLoader.exists(str(INTEGRADOS[clase]["modelo"]))


# Del .glb al interior: el umbral al origen, el morro (-Z del .glb) a +x.
static func glb_a_interior(clase: String) -> Transform3D:
	var u: Vector3 = INTEGRADOS[clase]["umbral"]
	return Transform3D(Basis(Vector3(0, 0, 1), Vector3(0, 1, 0), Vector3(-1, 0, 0)), Vector3(u.z, -u.y, -u.x))


# Para HangarInterior, en coordenadas del pivote visual de la nave del
# juego: donde queda el umbral (el origen del interior), hacia donde mira
# su +x y donde esta el pie de la rampa.
static func umbral_en_nave(clase: String) -> Vector3:
	return (INTEGRADOS[clase]["a_nave"] as Transform3D) * (INTEGRADOS[clase]["umbral"] as Vector3)


static func adelante_en_nave(clase: String) -> Vector3:
	return (INTEGRADOS[clase]["a_nave"] as Transform3D).basis * Vector3(0, 0, -1)


# El interior entero respecto al pivote visual: origen en el umbral, +x al
# morro y la vertical de la nave. Es el mismo marco que monta HangarInterior
# para la copia visible (t_real), y en el que viajan las poses a pie por
# dentro (c_foot_pose con `int`, y las de los pasajeros): con el, cualquiera
# pinta a quien camina dentro, este donde este la nave y vuele o no.
static func marco_en_nave(clase: String) -> Transform3D:
	if not INTEGRADOS.has(clase):
		return Transform3D.IDENTITY
	var eje_x := adelante_en_nave(clase).normalized()
	var eje_y := Vector3.UP
	eje_x = (eje_x - eje_y * eje_x.dot(eje_y)).normalized()
	return Transform3D(Basis(eje_x, eje_y, eje_x.cross(eje_y).normalized()), umbral_en_nave(clase))


static func pie_rampa_en_nave(clase: String) -> Vector3:
	return (INTEGRADOS[clase]["a_nave"] as Transform3D) * (INTEGRADOS[clase]["pie_rampa"] as Vector3)


# Los compartimentos de una clase, con su sitio ya en coordenadas del interior.
static func compartimentos(clase: String) -> Array:
	if not INTEGRADOS.has(clase):
		return []
	var t := glb_a_interior(clase)
	var salida := []
	for c in INTEGRADOS[clase]["compartimentos"]:
		var d: Dictionary = (c as Dictionary).duplicate()
		d["donde"] = t * (c["donde"] as Vector3)
		salida.append(d)
	return salida

# Capa de fisica PROPIA para la colision horneada del interior -mismo
# patron que PilotoAPie.gd/HangarCiudad.gd usan para el subte
# (CAPA_HANGAR)-: sin esto, el piso quedaba en la capa 1 de siempre, la
# MISMA que el terreno real del planeta. Con el interior en su posicion
# real (a pedido explicito, ver el comentario de arriba), esa colision
# queda pegada o metida en la del terreno de verdad, y el personaje se
# encajaba entre las dos -move_and_slide() no podia resolver el
# movimiento, quedaba trabado sin poder caminar, aunque no se cayera-.
const CAPA_INTERIOR := 8

# Las tiras de neon del modelo (material "luz"/"cian"/"ambar") son solo
# superficie emisiva: sin GI en tiempo real no iluminan nada a su alrededor,
# asi que sin esto el interior queda casi negro (solo ambiente + su propio
# brillo). Posiciones tomadas de las tiras de techo de
# tools/blender_nave_crucero_interior.py -una por tramo recto largo-.
const _LUCES_POR_CLASE := {
	"crucero": [
		Vector3(1.5, 2.7, 0.0),
		Vector3(5.0, 2.7, 0.0),
		Vector3(8.0, 2.7, 0.0),
		Vector3(13.0, 2.6, 0.0),
		Vector3(17.2, 2.7, 0.0),   # atras del cristal de proa: pegada al vidrio, encandila
		# Los dos cuartos que se abren del pasillo tienen su propia luz: son
		# alcobas metidas en la pared, asi que ninguna de las luces del pasillo
		# les llega y sin esto quedan a oscuras aunque esten modeladas.
		Vector3(4.5, 2.45, 2.0),   # aseo
		Vector3(6.6, 2.30, -1.7),  # literas
		# La bodega (tools/blender_bodegas.py), fuera del pasillo: sin luz
		# propia se estiba a oscuras.
		Vector3(4.8, 2.6, -4.9),
		Vector3(8.2, 2.6, -4.9),
		Vector3(9.0, 2.4, -1.9),   # paso del pasillo a la bodega
	],
	# La Freelancer MAX (ver INTEGRADOS). Coordenadas del interior:
	# x = 17,3 - z del .glb, y = y del .glb - 1,37, z = x del .glb.
	"scout": [
		Vector3(3.0, 5.4, 0.0),    # bodega, techo a 6,4
		Vector3(7.0, 5.4, 0.0),
		Vector3(11.0, 5.4, 0.0),
		Vector3(15.5, 2.8, 0.0),   # literas, cocina y mesa
		Vector3(19.5, 2.8, 0.0),
		Vector3(24.0, 3.1, 0.0),   # pasillo del cuello
		Vector3(28.5, 3.2, 0.0),   # cabina
	],
	"carguero": [
		Vector3(1.5, 2.7, 0.0),
		Vector3(5.0, 2.7, 0.0),
		Vector3(4.5, 2.45, 2.0),   # aseo
		Vector3(5.0, 2.30, -1.7),  # literas
		Vector3(9.5, 4.5, -1.8),
		Vector3(9.5, 4.5, 1.8),
		Vector3(14.0, 4.5, -1.8),
		Vector3(14.0, 4.5, 1.8),
		Vector3(18.5, 4.5, -1.8),
		Vector3(18.5, 4.5, 1.8),
		Vector3(23.0, 2.6, -2.4),  # camara frigorifica
		Vector3(23.0, 2.6, 2.4),   # contencion
		Vector3(23.0, 2.7, 0.0),
		Vector3(27.2, 2.7, 0.0),   # cabina
	],
}

# Donde aparece el piloto al entrar, y hacia donde mira: un paso dentro
# del umbral, mirando al interior (+x).
const SPAWN_LOCAL := Vector3(1.2, 0.05, 0.0)
const MIRA_LOCAL := Vector3(4.0, 0.05, 0.0)
# Y el punto de salida: justo en el umbral, mirando hacia fuera (-x).
const SALIDA_LOCAL := Vector3(0.3, 0.05, 0.0)
const MIRA_FUERA_LOCAL := Vector3(-3.0, 0.05, 0.0)

signal cerca_de_salida_cambio(cerca: bool)

var _salida_area: Area3D = null
var _pilot_ref: CharacterBody3D = null


# `existe_interior` comprueba si hay glb para esa clase SIN montar nada -lo
# usa HangarInterior para decidir si vale la pena ofrecer "Entrar".
static func existe_interior(clase: String) -> bool:
	return clase != "" and (es_integrado(clase) or FileAccess.file_exists(RUTA_GLB % clase))


static func _escena_glb(clase: String) -> Node3D:
	if not existe_interior(clase):
		return null
	if es_integrado(clase):
		return _escena_integrada(clase)
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var ruta := ProjectSettings.globalize_path(RUTA_GLB % clase)
	if doc.append_from_file(ruta, state) != OK:
		return null
	return doc.generate_scene(state) as Node3D


# Las escenas del interior se quedan cargadas: load() solo reutiliza un
# recurso mientras alguien lo tenga, y al salir de la nave nadie lo tenia,
# asi que cada [H] volvia a leer el .glb de los sistemas del disco (~50 ms
# por copia, con la imagen congelada).
static var _empaquetadas := {}

static func _empaquetada(ruta: String) -> PackedScene:
	if not _empaquetadas.has(ruta):
		_empaquetadas[ruta] = load(ruta) as PackedScene
	return _empaquetadas[ruta]


# El modelo entero colocado segun el convenio (ver INTEGRADOS), sin sus
# cajas de colision de vuelo, y con las piezas que no se hornean marcadas.
static func _escena_integrada(clase: String) -> Node3D:
	var escena := _empaquetada(str(INTEGRADOS[clase]["modelo"])).instantiate() as Node3D
	PinturaNave.aplica(escena)
	if escena == null:
		return null
	for cuerpo in escena.find_children("*", "StaticBody3D", true, false):
		cuerpo.get_parent().remove_child(cuerpo)
		cuerpo.free()
	# Antes que las puertas: vacia_bodega guarda su resultado para todas las
	# copias, y tiene que partir de la malla del .glb tal cual (la misma que
	# monta ShipController), no de una ya retocada.
	vacia_bodega(escena, clase)
	var filtro: Dictionary = INTEGRADOS[clase].get("colision", {})
	if not filtro.is_empty():
		var mc := escena.find_child(str(filtro["malla"]), true, false)
		if mc:
			mc.set_meta(META_COLISION, filtro)
	for pu in INTEGRADOS[clase].get("puertas", []):
		_abre_puerta(escena, pu)
	rellena(escena, clase)
	for t in INTEGRADOS[clase].get("tapas", []):
		var mt := escena.find_child(str(t["malla"]), true, false) as MeshInstance3D
		if mt:
			mt.mesh = _sin_triangulos(mt.mesh, "", t["caja"], t["planos_z"])
	var ruta_sis := str(INTEGRADOS[clase].get("sistemas", ""))
	if ruta_sis != "" and ResourceLoader.exists(ruta_sis):
		var sis := _empaquetada(ruta_sis).instantiate() as Node3D
		sis.name = "Sistemas"
		escena.add_child(sis)
		for m in sis.find_children("*", "MeshInstance3D", true, false):
			m.set_meta(MARCA_DECO, true)
	var fuera: Array = INTEGRADOS[clase]["sin_colision"]
	for m in escena.find_children("*", "MeshInstance3D", true, false):
		for prefijo in fuera:
			if str(m.name).begins_with(str(prefijo)):
				m.set_meta(MARCA_DECO, true)
	escena.transform = glb_a_interior(clase)
	var raiz := Node3D.new()
	raiz.add_child(escena)
	raiz.set_meta("integrado", clase)
	_pon_peldanos(raiz, escena, clase)
	return raiz


# Abre una puerta modelada cerrada (ver "puertas" en INTEGRADOS).
static func _abre_puerta(escena: Node3D, pu: Dictionary) -> void:
	var mi := escena.find_child(str(pu["malla"]), true, false) as MeshInstance3D
	if mi == null:
		return
	var pared: AABB = pu["pared"]
	var hueco: Rect2 = pu["hueco"]
	var z0 := pared.position.z
	var z1 := pared.end.z
	# La hoja: todo lo de su material dentro del hueco, un poco holgado.
	var caja_hoja := AABB(Vector3(hueco.position.x - 0.02, hueco.position.y - 0.08, z0 - 0.04),
		Vector3(hueco.size.x + 0.04, hueco.size.y + 0.16, (z1 - z0) + 0.08))
	var malla := _sin_triangulos(mi.mesh, str(pu["hoja_material"]), caja_hoja)
	# Las caras grandes del mamparo: las que estan enteras en su plano z0 o z1.
	var caja_caras := pared.grow(0.01)
	malla = _sin_triangulos(malla, str(pu["pared_material"]), caja_caras, [z0, z1])
	mi.mesh = malla

	var material: Material = null
	for s in malla.get_surface_count():
		var m := malla.surface_get_material(s)
		if m and m.resource_name == str(pu["pared_material"]):
			material = m
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var x0 := pared.position.x
	var x1 := pared.end.x
	var y0 := pared.position.y
	var y1 := pared.end.y
	var hx0 := hueco.position.x
	var hx1 := hueco.end.x
	var hy0 := hueco.position.y
	var hy1 := hueco.end.y
	# Las dos caras, cada una con cuatro rectangulos alrededor del hueco.
	for cara in [[z1, Vector3(0, 0, 1)], [z0, Vector3(0, 0, -1)]]:
		var z: float = cara[0]
		for r in [[x0, hx0, y0, y1], [hx1, x1, y0, y1], [hx0, hx1, y0, hy0], [hx0, hx1, hy1, y1]]:
			_quad(st, Vector3(r[0], r[2], z), Vector3(r[1], r[2], z), Vector3(r[1], r[3], z),
				Vector3(r[0], r[3], z), cara[1])
	# Jambas, dintel y umbral: el grosor del mamparo dentro del hueco.
	_quad(st, Vector3(hx0, hy0, z0), Vector3(hx0, hy0, z1), Vector3(hx0, hy1, z1), Vector3(hx0, hy1, z0), Vector3(1, 0, 0))
	_quad(st, Vector3(hx1, hy0, z1), Vector3(hx1, hy0, z0), Vector3(hx1, hy1, z0), Vector3(hx1, hy1, z1), Vector3(-1, 0, 0))
	_quad(st, Vector3(hx0, hy1, z0), Vector3(hx0, hy1, z1), Vector3(hx1, hy1, z1), Vector3(hx1, hy1, z0), Vector3(0, -1, 0))
	_quad(st, Vector3(hx0, hy0, z1), Vector3(hx0, hy0, z0), Vector3(hx1, hy0, z0), Vector3(hx1, hy0, z1), Vector3(0, 1, 0))
	var nueva := MeshInstance3D.new()
	nueva.name = str(pu["malla"]) + "_Puerta"
	nueva.mesh = st.commit()
	# Dos caras: no hay que acertar el sentido de giro de cada triangulo.
	if material is BaseMaterial3D:
		var doble := (material as BaseMaterial3D).duplicate() as BaseMaterial3D
		doble.cull_mode = BaseMaterial3D.CULL_DISABLED
		material = doble
	elif material != null and PinturaNave.material(material.resource_name, true) != null:
		material = PinturaNave.material(material.resource_name, true)
	nueva.material_override = material
	mi.get_parent().add_child(nueva)
	nueva.transform = mi.transform

	# La hoja, ahora corredera: se mete dentro del grosor del mamparo (entre
	# sus dos caras) hacia +x. La mueve mueve_puertas(); de fabrica, cerrada.
	if bool(pu.get("corredera", false)):
		var hoja_mat: Material = null
		for s in malla.get_surface_count():
			var m := malla.surface_get_material(s)
			if m and m.resource_name == str(pu["hoja_material"]):
				hoja_mat = m
		var caja := BoxMesh.new()
		caja.size = Vector3(hueco.size.x, hueco.size.y, (z1 - z0) * 0.4)
		var hoja := MeshInstance3D.new()
		hoja.name = str(pu["malla"]) + "_Hoja"
		hoja.mesh = caja
		hoja.material_override = hoja_mat
		var cerrada := mi.transform * Vector3(hueco.get_center().x, hueco.get_center().y, (z0 + z1) * 0.5)
		hoja.transform = Transform3D(mi.transform.basis, cerrada)
		hoja.set_meta(MARCA_DECO, true)
		hoja.set_meta(META_CORREDERA, {"cerrada": cerrada,
			"abierta": cerrada + mi.transform.basis.x * (hueco.size.x + 0.04)})
		mi.get_parent().add_child(hoja)


# Tapa los "rellenos" de INTEGRADOS: un rectangulo con un agujero
# superelíptico, las dos caras. Cada punto del agujero se une con el del
# rectangulo en la misma direccion desde el centro.
static func rellena(escena: Node3D, clase: String) -> void:
	if not INTEGRADOS.has(clase):
		return
	var interior := escena.find_child("Freelancer_Interior", true, false) as MeshInstance3D
	for r in INTEGRADOS[clase].get("rellenos", []):
		var material: Material = null
		if interior:
			for s in interior.mesh.get_surface_count():
				var m := interior.mesh.surface_get_material(s)
				if m and m.resource_name == str(r["material"]):
					material = m
		var rect: Rect2 = r["rect"]
		var c: Vector2 = r["centro"]
		var se: Vector2 = r["semiejes"]
		var n := float(r["n"])
		var z := float(r["plano_z"])
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var N := 96
		var dentro := []
		var fuera := []
		for i in N:
			var t := TAU * i / N
			var co := cos(t)
			var sn := sin(t)
			var p := c + Vector2(se.x * signf(co) * pow(absf(co), 2.0 / n), se.y * signf(sn) * pow(absf(sn), 2.0 / n))
			p.y = maxf(p.y, rect.position.y)
			# Del centro hacia fuera en esa direccion, hasta el borde del rectangulo.
			var d := Vector2(co, sn)
			var k := INF
			if absf(d.x) > 1e-6:
				k = minf(k, ((rect.end.x if d.x > 0 else rect.position.x) - c.x) / d.x)
			if absf(d.y) > 1e-6:
				k = minf(k, ((rect.end.y if d.y > 0 else rect.position.y) - c.y) / d.y)
			dentro.append(p)
			fuera.append(c + d * k)
		for i in N:
			var j := (i + 1) % N
			var a := Vector3(dentro[i].x, dentro[i].y, z)
			var b := Vector3(fuera[i].x, fuera[i].y, z)
			var e := Vector3(fuera[j].x, fuera[j].y, z)
			var f := Vector3(dentro[j].x, dentro[j].y, z)
			_quad(st, a, b, e, f, Vector3(0, 0, 1))
		var mi := MeshInstance3D.new()
		mi.name = "Relleno_" + str(r["material"])
		mi.mesh = st.commit()
		if material is BaseMaterial3D:
			var doble := (material as BaseMaterial3D).duplicate() as BaseMaterial3D
			doble.cull_mode = BaseMaterial3D.CULL_DISABLED
			material = doble
		elif material != null and PinturaNave.material(material.resource_name, true) != null:
			material = PinturaNave.material(material.resource_name, true)
		mi.material_override = material
		if interior:
			interior.get_parent().add_child(mi)
			mi.transform = interior.transform
		else:
			escena.add_child(mi)


# Escalones que se VEN sobre cada rampa invisible (ver "rampas"): el
# modelo sube de golpe y la capsula lo pasa por la rampa, pero a la vista
# era un escalon de 0,72 que se subia andando. Solo decorado (no se
# hornean): lo que se pisa sigue siendo la rampa, que va por la linea de
# las narices de los peldaños. Coordenadas del interior.
const ALTO_PELDANO := 0.19

static func _pon_peldanos(raiz: Node3D, escena: Node3D, clase: String) -> void:
	var interior := escena.find_child("Freelancer_Interior", true, false) as MeshInstance3D
	var suelo: Material = null
	var borde: Material = null
	if interior:
		for s in interior.mesh.get_surface_count():
			var m := interior.mesh.surface_get_material(s)
			if m and m.resource_name == "FL_Int_Suelo":
				suelo = m
			elif m and m.resource_name == "FL_Amarillo":
				borde = m
	for r in INTEGRADOS[clase].get("rampas", []):
		var desde: Vector3 = r[0]
		var hasta: Vector3 = r[1]
		var ancho := float(r[2])
		# La rampa acaba unos centimetros por encima del piso de arriba.
		var arriba := hasta.y - 0.04
		var subida := arriba - desde.y
		var n := maxi(2, roundi(subida / ALTO_PELDANO))
		var fondo := (hasta.x - desde.x) / n
		for i in range(1, n):
			var y := desde.y + subida * i / n
			var x0 := desde.x + fondo * (i - 0.5)
			var caja := BoxMesh.new()
			caja.size = Vector3(hasta.x - x0, y - desde.y, ancho)
			var pel := MeshInstance3D.new()
			pel.name = "Peldano_%d" % i
			pel.mesh = caja
			pel.material_override = suelo
			pel.position = Vector3((x0 + hasta.x) * 0.5, (desde.y + y) * 0.5, desde.z)
			pel.set_meta(MARCA_DECO, true)
			raiz.add_child(pel)
			# Nariz amarilla, como las franjas de aviso del resto de la nave.
			var tira := BoxMesh.new()
			tira.size = Vector3(0.05, 0.012, ancho)
			var nariz := MeshInstance3D.new()
			nariz.name = "Peldano_%d_Nariz" % i
			nariz.mesh = tira
			nariz.material_override = borde
			nariz.position = Vector3(x0 + 0.03, y + 0.004, desde.z)
			nariz.set_meta(MARCA_DECO, true)
			raiz.add_child(nariz)


# PUERTAS CORREDERAS (las de "puertas" con "corredera"): se abren solas
# cuando el piloto se acerca y se cierran al alejarse. En las dos copias:
# en la que se ve, y en la fisica, donde la hoja lleva su caja de colision
# (pon_colision_correderas) para que cerrada no se atraviese. A 3 m se abre
# en 0,35 s: ni esprintando (7 m/s) se llega antes de que este abierta.
const META_CORREDERA := "corredera"
const ALCANCE_CORREDERA := 3.0
const TIEMPO_CORREDERA := 0.35

# En la copia fisica: una caja de colision en cada hoja, hija de ella (se
# mueve con la hoja).
static func pon_colision_correderas(raiz: Node) -> void:
	for hoja in puertas_correderas(raiz):
		var caja := BoxShape3D.new()
		caja.size = ((hoja as MeshInstance3D).mesh as BoxMesh).size
		var col := CollisionShape3D.new()
		col.shape = caja
		var cuerpo := StaticBody3D.new()
		cuerpo.name = "ColisionHoja"
		cuerpo.collision_layer = CAPA_INTERIOR
		cuerpo.collision_mask = 0
		cuerpo.add_child(col)
		hoja.add_child(cuerpo)


static func puertas_correderas(raiz: Node) -> Array:
	var out: Array = []
	if raiz == null:
		return out
	for n in raiz.find_children("*", "MeshInstance3D", true, false):
		if n.has_meta(META_CORREDERA):
			n.set_meta("abre", 0.0)
			out.append(n)
	return out


# `p`: el piloto en coordenadas del interior (las de `raiz`). `abierta`: -1
# se abre sola al acercarse (de visita en una nave ajena); 0 o 1, la manda
# el boton de la puerta (la nave propia, ver CabinaFreelancer.gd).
static func mueve_puertas(puertas: Array, raiz: Node3D, p: Vector3, delta: float, abierta: int = -1) -> void:
	for hoja in puertas:
		if not is_instance_valid(hoja):
			continue
		var d: Dictionary = hoja.get_meta(META_CORREDERA)
		var centro := raiz.to_local((hoja.get_parent() as Node3D).to_global(d["cerrada"]))
		var quiere := 1.0 if Vector2(p.x - centro.x, p.z - centro.z).length() < ALCANCE_CORREDERA 			and absf(p.y - centro.y) < 2.5 else 0.0
		if abierta >= 0:
			quiere = float(abierta)
		var t: float = move_toward(float(hoja.get_meta("abre", 0.0)), quiere, delta / TIEMPO_CORREDERA)
		hoja.set_meta("abre", t)
		var suave := t * t * (3.0 - 2.0 * t)
		hoja.position = (d["cerrada"] as Vector3).lerp(d["abierta"], suave)


static func _quad(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, n: Vector3) -> void:
	for v in [a, b, c, a, c, d]:
		st.set_normal(n)
		st.set_uv(Vector2(v.x, v.y))
		st.add_vertex(v)


# Quita del modelo lo que ocupa la bodega de adorno (ver "vaciar" en
# INTEGRADOS): la carga de verdad son las cajas del servidor. Se usa en las
# dos copias del interior y en la nave que vuela (ShipController), para que
# por la rampa abierta se vea la misma bodega que se pisa. La malla vaciada
# se calcula una vez y se comparte: hay que llamarla sobre la malla del .glb
# sin retocar (ver _escena_integrada).
static var _vaciadas := {}

static func vacia_bodega(escena: Node3D, clase: String) -> void:
	if not INTEGRADOS.has(clase):
		return
	for v in INTEGRADOS[clase].get("vaciar", []):
		var mv := escena.find_child(str(v["malla"]), true, false) as MeshInstance3D
		if mv == null:
			continue
		var clave := "%s/%s" % [clase, v["malla"]]
		if not _vaciadas.has(clave):
			_vaciadas[clave] = _sin_piezas(mv.mesh, v["materiales"], v["cajas"])
		mv.mesh = _vaciadas[clave]


# Copia de `malla` sin los triangulos de esos materiales cuyo centro cae en
# alguna de las `cajas` (coordenadas de la malla).
static func _sin_piezas(malla: Mesh, materiales: Array, cajas: Array) -> Mesh:
	var nueva := ArrayMesh.new()
	for s in malla.get_surface_count():
		var mat := malla.surface_get_material(s)
		var arr := malla.surface_get_arrays(s)
		if mat != null and materiales.has(mat.resource_name) and arr[Mesh.ARRAY_INDEX] != null:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var quedan := PackedInt32Array()
			for i in range(0, idx.size(), 3):
				var centro := (v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0
				var quita := false
				for c in cajas:
					if (c as AABB).has_point(centro):
						quita = true
						break
				if not quita:
					quedan.append(idx[i])
					quedan.append(idx[i + 1])
					quedan.append(idx[i + 2])
			arr[Mesh.ARRAY_INDEX] = quedan
		nueva.add_surface_from_arrays(malla.surface_get_primitive_type(s), arr)
		nueva.surface_set_material(nueva.get_surface_count() - 1, mat)
		nueva.surface_set_name(nueva.get_surface_count() - 1, malla.surface_get_name(s) if malla is ArrayMesh else "")
	return nueva


# Una copia de `malla` sin los triangulos del material `material` cuyo centro
# cae dentro de `caja` ("" = de cualquier material). Con `planos_z`, solo los que ademas estan enteros en
# uno de esos planos (sus tres vertices a menos de 1 cm). Las demas
# superficies, tal cual.
#
# El resultado se guarda: cada [H] desde los mandos monta dos copias del
# interior y recortar las mallas en GDScript costaba ~100 ms por copia, con
# la imagen congelada. La entrada es siempre la misma malla (la del .glb o
# la ya recortada, tambien guardada), asi que la clave por instancia vale.
static var _recortadas := {}

static func _sin_triangulos(malla: Mesh, material: String, caja: AABB, planos_z: Array = []) -> Mesh:
	var clave := "%d|%s|%s|%s" % [malla.get_instance_id(), material, caja, planos_z]
	if not _recortadas.has(clave):
		# Con la malla de entrada dentro: mientras viva, su id no se reutiliza.
		_recortadas[clave] = [malla, _sin_triangulos_calcula(malla, material, caja, planos_z)]
	return _recortadas[clave][1]


static func _sin_triangulos_calcula(malla: Mesh, material: String, caja: AABB, planos_z: Array) -> Mesh:
	var nueva := ArrayMesh.new()
	for s in malla.get_surface_count():
		var mat := malla.surface_get_material(s)
		var arr := malla.surface_get_arrays(s)
		if (material == "" or (mat != null and mat.resource_name == material)) and arr[Mesh.ARRAY_INDEX] != null:
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			var quedan := PackedInt32Array()
			for i in range(0, idx.size(), 3):
				var centro := (v[idx[i]] + v[idx[i + 1]] + v[idx[i + 2]]) / 3.0
				var quita := caja.has_point(centro)
				if quita and not planos_z.is_empty():
					quita = false
					for pz in planos_z:
						if absf(v[idx[i]].z - pz) < 0.01 and absf(v[idx[i + 1]].z - pz) < 0.01 								and absf(v[idx[i + 2]].z - pz) < 0.01:
							quita = true
				if not quita:
					quedan.append(idx[i])
					quedan.append(idx[i + 1])
					quedan.append(idx[i + 2])
			arr[Mesh.ARRAY_INDEX] = quedan
		nueva.add_surface_from_arrays(malla.surface_get_primitive_type(s), arr)
		nueva.surface_set_material(nueva.get_surface_count() - 1, mat)
		nueva.surface_set_name(nueva.get_surface_count() - 1, malla.surface_get_name(s) if malla is ArrayMesh else "")
	return nueva


# Ya en el arbol: un reproductor por animacion y la nave como esta posada
# -tren fuera y rampa abajo, que es lo que se ve por la popa-. Devuelve
# los reproductores (nombre -> AnimationPlayer), vacio si no es integrada.
static func _pose_posada(raiz: Node3D) -> Dictionary:
	if raiz == null or not raiz.has_meta("integrado"):
		return {}
	var ap: AnimationPlayer = null
	for a in raiz.find_children("*", "AnimationPlayer", true, false):
		ap = a as AnimationPlayer
		break
	var anims := ANIMACIONES_NAVE.separa(ap)
	ANIMACIONES_NAVE.pon(anims.get("Tren_Desplegar"), "Tren_Desplegar", true, true)
	ANIMACIONES_NAVE.pon(anims.get("Rampa_Abrir"), "Rampa_Abrir", true, true)
	return anims


func carga(clase: String, pilot: CharacterBody3D) -> bool:
	var visual := _escena_glb(clase)
	if visual == null:
		return false
	_pilot_ref = pilot
	visual.name = "Malla"
	add_child(visual)
	_hornea_colision(visual)
	_suelo_solido(visual, clase)
	_pon_rampas(clase)
	pon_colision_correderas(visual)
	# Aislado en su propia capa (ver CAPA_INTERIOR arriba): mientras se
	# esta adentro no se choca contra nada del mundo real.
	pilot.collision_mask = CAPA_INTERIOR
	_luces = _agrega_luces(self, clase)

	# Puerta de salida: una esfera pequeña justo en el umbral.
	_salida_area = Area3D.new()
	var col := CollisionShape3D.new()
	var esf := SphereShape3D.new()
	esf.radius = 1.4
	col.shape = esf
	_salida_area.add_child(col)
	_salida_area.position = SALIDA_LOCAL
	add_child(_salida_area)
	_salida_area.body_entered.connect(func(b): if b == _pilot_ref: cerca_de_salida_cambio.emit(true))
	_salida_area.body_exited.connect(func(b): if b == _pilot_ref: cerca_de_salida_cambio.emit(false))
	return true


var _luces: Array[OmniLight3D] = []


static func _agrega_luces(destino: Node3D, clase: String) -> Array[OmniLight3D]:
	var hechas: Array[OmniLight3D] = []
	for pos in _LUCES_POR_CLASE.get(clase, []):
		var luz := OmniLight3D.new()
		luz.position = pos
		luz.light_color = Color(1.0, 0.96, 0.88)
		luz.light_energy = 2.2
		luz.omni_range = 6.0
		luz.omni_attenuation = 1.4
		if clase == "scout" and pos.y > 4.0:
			# El techo de la bodega de la Freelancer esta a 6,4: con 6 de
			# alcance la luz no llegaba al suelo y se estibaba a oscuras.
			luz.omni_range = 8.5
			luz.light_energy = 2.6
		destino.add_child(luz)
		hechas.append(luz)
	return hechas


# LO QUE SE SIMULA Y LO QUE SE VE, EN DOS SITIOS DISTINTOS.
#
# La fisica de este interior vive cerca del origen del mundo (ver
# ORIGEN_INTERIOR en HangarInterior.gd): ahi la malla horneada tiene
# precision de sobra y caminar es perfecto. Pero MIRAR desde ahi es mirar
# el vacio: por la ventana se veia el planeta lejano, como si la nave
# flotara en el espacio, aunque estuviera posada a pocos metros del suelo
# -y todo lo que decide que dibujar segun donde esta la camara (cielo,
# atmosfera, detalle de ciudades) creia lo mismo-.
#
# `crea_vista()` devuelve una copia SOLO VISUAL del interior -la misma
# malla y las mismas luces, sin ninguna colision- para plantarla en la
# posicion REAL de la nave. HangarInterior la coloca ahi y pone una camara
# que copia cada fotograma la del piloto, llevada de la copia fisica a la
# visual: el cuerpo camina donde la precision es perfecta y los ojos miran
# desde donde la nave esta de verdad.
# `librea`: la pintura de la nave de verdad (PinturaNave.librea), que se ve
# por la cupula y la rampa, y el acento naranja de dentro.
func crea_vista(clase: String, librea: Dictionary = {}) -> Node3D:
	var escena := _escena_glb(clase)
	if escena == null:
		return null
	var vista := Node3D.new()
	vista.name = "VistaInterior"
	escena.name = "Malla"
	vista.add_child(escena)
	if not librea.is_empty():
		PinturaNave.pinta(escena, librea)
	_agrega_luces(vista, clase)
	# Los reproductores se crean al entrar en el arbol (ver _pose_posada):
	# quien monte la vista llama a pose_vista() despues de add_child().
	return vista


# Pone la vista como esta la nave posada y devuelve sus animaciones
# (nombre -> AnimationPlayer) para abrir los compartimentos.
static func pose_vista(vista: Node3D) -> Dictionary:
	if vista == null:
		return {}
	return _pose_posada(vista.get_node_or_null("Malla") as Node3D)


# Con la vista visual ya en su sitio, la copia fisica deja de dibujarse: la
# malla y las luces se apagan, la colision horneada (sus StaticBody3D
# cuelgan de la malla, pero la visibilidad no toca la fisica) sigue igual.
func oculta_visual() -> void:
	var malla := get_node_or_null("Malla") as Node3D
	if malla:
		malla.visible = false
	for luz in _luces:
		if is_instance_valid(luz):
			luz.visible = false


# Marca de las mallas que NO llevan colision.
#
# El modelo trae dos piezas: el casco -paredes, suelo, techo y los muebles
# grandes contra los que tiene sentido chocar- y la decoracion: molduras,
# tuberias, tiras de luz, pantallas, cojines. La decoracion es cinco veces mas
# triangulos que el casco y no deberia frenar a nadie.
#
# Y no es solo gasto: cada triangulo de colision es un sitio donde engancharse.
# Con el interior plantado a decenas de miles de unidades del origen la fisica
# trabaja con una resolucion de milimetros (ver `_suelo_solido`), asi que
# hornear una moldura de dos centimetros es fabricar un tope invisible. Lo que
# no tiene que parar al jugador, mejor que el motor ni lo sepa.
const MARCA_DECO := "deco"


func _hornea_colision(nodo: Node) -> void:
	if nodo is MeshInstance3D and nodo.has_meta(META_COLISION):
		_hornea_filtrada(nodo as MeshInstance3D, nodo.get_meta(META_COLISION))
	elif nodo is MeshInstance3D and not nodo.name.to_lower().contains(MARCA_DECO) \
			and not nodo.has_meta(MARCA_DECO):
		# Lo mismo que create_trimesh_collision(), pero con la forma guardada
		# por malla: se hornea una vez y las demas veces solo se cuelga.
		var mi := nodo as MeshInstance3D
		if mi.mesh != null:
			var forma: Shape3D = _formas_horneadas.get(mi.mesh)
			if forma == null:
				forma = mi.mesh.create_trimesh_shape()
				_formas_horneadas[mi.mesh] = forma
			if forma != null:
				var col := CollisionShape3D.new()
				col.shape = forma
				var cuerpo := StaticBody3D.new()
				cuerpo.collision_layer = CAPA_INTERIOR
				cuerpo.collision_mask = 0
				cuerpo.add_child(col)
				mi.add_child(cuerpo)
	for hijo in nodo.get_children():
		_hornea_colision(hijo)


# La colision de una malla sin sus menudencias (ver "colision" en INTEGRADOS).
const META_COLISION := "colision_filtrada"

# Mallas -> forma de colision ya horneada (ver _hornea_colision).
static var _formas_horneadas := {}

func _hornea_filtrada(mi: MeshInstance3D, f: Dictionary) -> void:
	var forma: ConcavePolygonShape3D = _formas_horneadas.get(mi.mesh)
	if forma == null:
		forma = _forma_filtrada(mi, f)
		_formas_horneadas[mi.mesh] = forma
	var col := CollisionShape3D.new()
	col.shape = forma
	var cuerpo := StaticBody3D.new()
	cuerpo.collision_layer = CAPA_INTERIOR
	cuerpo.collision_mask = 0
	cuerpo.add_child(col)
	mi.add_child(cuerpo)


static func _forma_filtrada(mi: MeshInstance3D, f: Dictionary) -> ConcavePolygonShape3D:
	var sin: Array = f.get("sin", [])
	var enteros: Array = f.get("enteros", [])
	var area_min := float(f.get("area_min", 0.0))
	var caras := PackedVector3Array()
	for s in mi.mesh.get_surface_count():
		var mat := mi.mesh.surface_get_material(s)
		var nombre := mat.resource_name if mat else ""
		if sin.has(nombre):
			continue
		var todos := enteros.has(nombre)
		var arr := mi.mesh.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx = arr[Mesh.ARRAY_INDEX]
		var n: int = (idx as PackedInt32Array).size() if idx != null else v.size()
		for i in range(0, n, 3):
			var a: Vector3 = v[idx[i]] if idx != null else v[i]
			var b: Vector3 = v[idx[i + 1]] if idx != null else v[i + 1]
			var c: Vector3 = v[idx[i + 2]] if idx != null else v[i + 2]
			if not todos and (b - a).cross(c - a).length() * 0.5 < area_min:
				continue
			caras.append(a)
			caras.append(b)
			caras.append(c)
	var forma := ConcavePolygonShape3D.new()
	forma.set_faces(caras)
	return forma


# Las rampas invisibles de INTEGRADOS: una caja fina inclinada, con su cara
# de arriba justo sobre la linea `desde`-`hasta`.
func _pon_rampas(clase: String) -> void:
	if not INTEGRADOS.has(clase):
		return
	for r in INTEGRADOS[clase].get("rampas", []):
		var desde: Vector3 = r[0]
		var hasta: Vector3 = r[1]
		var largo := Vector2(hasta.x - desde.x, hasta.y - desde.y).length()
		var angulo := atan2(hasta.y - desde.y, hasta.x - desde.x)
		const GROSOR := 0.3
		var caja := BoxShape3D.new()
		caja.size = Vector3(largo, GROSOR, float(r[2]))
		var col := CollisionShape3D.new()
		col.shape = caja
		var giro := Basis(Vector3(0, 0, 1), angulo)
		col.transform = Transform3D(giro, (desde + hasta) * 0.5 - giro.y * (GROSOR * 0.5))
		var cuerpo := StaticBody3D.new()
		cuerpo.name = "RampaInvisible"
		cuerpo.collision_layer = CAPA_INTERIOR
		cuerpo.collision_mask = 0
		cuerpo.add_child(col)
		add_child(cuerpo)


# Grosor de la losa de suelo. Solo tiene que ser mas que cualquier hueco por
# el que se pueda colar la capsula en un fotograma; dos metros sobran.
const GROSOR_SUELO := 2.0
# Cuanto se considera "el mismo piso" al agrupar las caras horizontales.
const TOLERANCIA_PISO := 0.05
# Grosor de la pared invisible del vano de la escotilla.
const GROSOR_TAPA := 0.3

# Extension del piso y su cota, en coordenadas locales. Los rellena
# `_suelo_solido()` y los usa la red de seguridad de `_process()`.
var _caja_piso := Rect2()
var _y_piso := 0.0

# RED DE SEGURIDAD.
#
# La pared de la escotilla tapa la forma CONOCIDA de salirse. Esto atrapa las
# demas: a decenas de miles de unidades del origen la fisica trabaja con una
# resolucion de milimetros (ver `_suelo_solido`), y un contacto desafortunado
# puede empujar la capsula al otro lado de una pared. Sin red, cualquiera de
# esas veces es una caida infinita y la unica salida es cerrar el juego.
#
# Devolver al umbral es deliberado: es el sitio del que se sabe con certeza que
# es transitable, y ademas deja al jugador justo donde puede salir.
const MARGEN_FUGA := 1.5


func _process(_delta: float) -> void:
	if not is_instance_valid(_pilot_ref) or _caja_piso.size.x <= 0.0:
		return
	var p := to_local(_pilot_ref.global_position)
	var fuera := (
		p.y < _y_piso - MARGEN_FUGA
		or p.x < _caja_piso.position.x - MARGEN_FUGA
		or p.x > _caja_piso.position.x + _caja_piso.size.x + MARGEN_FUGA
		or p.y > _y_piso + 20.0
		or p.z < _caja_piso.position.y - MARGEN_FUGA
		or p.z > _caja_piso.position.y + _caja_piso.size.y + MARGEN_FUGA
	)
	if not fuera:
		return
	push_warning("[NaveInterior] el piloto se salio del interior (local %s); se le devuelve al umbral" % p)
	_pilot_ref.velocity = Vector3.ZERO
	_pilot_ref.global_position = punto_entrada()


# UNA LOSA DE VERDAD DEBAJO DEL PISO.
#
# # El problema que resuelve
#
# La colision del interior sale de create_trimesh_collision(): ~3.900
# triangulos con sus vertices en coordenadas LOCALES, que Godot lleva a
# coordenadas de mundo en coma flotante de 32 bits. El interior se planta en la
# posicion real de la nave, que puede estar a decenas de miles de unidades del
# origen, y ademas INCLINADO (el piso es perpendicular a la vertical del sitio,
# no al eje Y). Con las dos cosas juntas cada vertice sale de combinar las tres
# coordenadas locales con la base, y al cuantizarse el piso deja de ser un
# plano: queda una escalerilla de milimetros.
#
# Medido en banco (tests/interior_caida_diag.gd), caminando 40 s por el pasillo:
# en el origen, bien; lejos pero alineado al eje Y, bien; inclinado en el
# origen, bien; lejos E inclinado, el piloto se cuela por una grieta a los 8
# metros y se queda hundido medio metro. Y colarse ahi no es un tropiezo: dentro
# del interior el piloto esta aislado en CAPA_INTERIOR y el terreno analitico
# esta apagado, asi que debajo del piso no hay absolutamente nada -se cae a
# traves del planeta hasta que se cierra el juego-.
#
# # Por que una caja lo arregla y mas margen no
#
# Una BoxShape3D no tiene vertices que cuantizar: su superficie se deduce de SU
# transformada, asi que sigue siendo un plano exacto por lejos e inclinada que
# este. La malla se queda para las paredes y los muebles -ahi un error de
# milimetros no tira a nadie al vacio-, y el suelo, que es lo unico que no
# puede fallar, pasa a ser analitico.
#
# La losa se calcula a partir de la propia malla y no con numeros a mano para
# que valga para cualquier nave que se añada despues: se buscan las caras que
# miran hacia arriba, se toma la mas baja como piso y se envuelve su extension.
# Las cuentas (recorrer todas las caras) salen igual para la misma clase de
# nave: se guardan, y las demas veces solo se montan las cajas.
static var _medidas_suelo := {}

func _suelo_solido(visual: Node, clase: String = "") -> void:
	if clase == "" or not _medidas_suelo.has(clase):
		var m := _mide_suelo(visual)
		if clase == "":
			_monta_suelo(m)
			return
		_medidas_suelo[clase] = m
	_monta_suelo(_medidas_suelo[clase])


func _mide_suelo(visual: Node) -> Dictionary:
	var formas: Array[CollisionShape3D] = []
	_recoge_formas(visual, formas)

	# Las caras vienen en coordenadas de SU forma. Con los .glb de interior
	# eso coincidia con las de este nodo, pero la Freelancer va girada y
	# desplazada dentro de "Malla" (ver INTEGRADOS): se llevan todas aqui.
	var caras_de := {}
	for cs in formas:
		if cs.shape is ConcavePolygonShape3D:
			var xf := global_transform.affine_inverse() * cs.global_transform
			caras_de[cs] = xf * (cs.shape as ConcavePolygonShape3D).get_faces()

	var y_piso := INF
	var y_techo := -INF
	for cs in formas:
		if not caras_de.has(cs):
			continue
		var caras: PackedVector3Array = caras_de[cs]
		for i in range(0, caras.size(), 3):
			y_techo = maxf(y_techo, maxf(caras[i].y, maxf(caras[i + 1].y, caras[i + 2].y)))
			if not _mira_arriba(caras[i], caras[i + 1], caras[i + 2]):
				continue
			y_piso = minf(y_piso, (caras[i].y + caras[i + 1].y + caras[i + 2].y) / 3.0)
	if y_piso == INF:
		return {}   # una malla sin ninguna cara horizontal: nada que reforzar

	var minx := INF
	var maxx := -INF
	var minz := INF
	var maxz := -INF
	# Y la planta de TODOS los suelos, no solo del mas bajo: la Freelancer
	# tiene la cabina y el pasillo 0,8 por encima de la bodega. Con solo el
	# piso bajo, las paredes de respaldo y la red de seguridad cortaban el
	# paso a la cabina como si fuera fuera de la nave.
	var todo := Rect2()
	var hay_todo := false
	for cs in formas:
		if not caras_de.has(cs):
			continue
		var caras: PackedVector3Array = caras_de[cs]
		for i in range(0, caras.size(), 3):
			var a := caras[i]
			var b := caras[i + 1]
			var c := caras[i + 2]
			if not _mira_arriba(a, b, c):
				continue
			for v in [a, b, c]:
				var q := Vector2(v.x, v.z)
				if hay_todo:
					todo = todo.expand(q)
				else:
					todo = Rect2(q, Vector2.ZERO)
					hay_todo = true
			if absf((a.y + b.y + c.y) / 3.0 - y_piso) > TOLERANCIA_PISO:
				continue
			minx = minf(minx, minf(a.x, minf(b.x, c.x)))
			maxx = maxf(maxx, maxf(a.x, maxf(b.x, c.x)))
			minz = minf(minz, minf(a.z, minf(b.z, c.z)))
			maxz = maxf(maxz, maxf(a.z, maxf(b.z, c.z)))
	if minx >= maxx or minz >= maxz:
		return {}

	# Solo en las naves con el interior en su modelo (INTEGRADOS): en las
	# demas, las paredes de respaldo siguen ciñendo el piso mas bajo, como
	# siempre -en el crucero eso es lo que separa el pasillo de la bodega-.
	var integrado := visual.has_meta("integrado")
	return {"caja": todo if (hay_todo and integrado) else Rect2(minx, minz, maxx - minx, maxz - minz),
		"y_piso": y_piso, "y_techo": y_techo, "minx": minx, "maxx": maxx, "minz": minz, "maxz": maxz}


func _monta_suelo(m: Dictionary) -> void:
	if m.is_empty():
		return
	var minx: float = m["minx"]
	var maxx: float = m["maxx"]
	var minz: float = m["minz"]
	var maxz: float = m["maxz"]
	var y_piso: float = m["y_piso"]
	var y_techo: float = m["y_techo"]
	_caja_piso = m["caja"]
	_y_piso = y_piso

	var caja := BoxShape3D.new()
	caja.size = Vector3(maxx - minx, GROSOR_SUELO, maxz - minz)
	var col := CollisionShape3D.new()
	col.shape = caja
	# La cara de arriba de la losa queda EXACTAMENTE en el piso de la malla.
	# Ni por encima -sobresaldria como un escalon invisible- ni por debajo, que
	# dejaria volver el hueco que se quiere tapar.
	col.position = Vector3((minx + maxx) * 0.5, y_piso - GROSOR_SUELO * 0.5, (minz + maxz) * 0.5)
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "SueloSolido"
	cuerpo.collision_layer = CAPA_INTERIOR
	cuerpo.collision_mask = 0
	cuerpo.add_child(col)
	add_child(cuerpo)

	_tapa_escotilla(minx, y_piso, maxf(y_techo, y_piso + 2.5), minz, maxz)
	# Mucho mas alta que el techo real -a proposito-: es la ultima linea de
	# defensa, no algo que deba coincidir con nada visible. Si el tope de
	# velocidad vertical (SUBIDA_MAXIMA, PilotFPSController.gd) alguna vez
	# deja pasar un empujon mas fuerte de lo esperado, mejor que seguir
	# subiendo tenga limite antes de encontrarse con el mundo real.
	_paredes_perimetro(_caja_piso.position.x, _caja_piso.end.x, _caja_piso.position.y, _caja_piso.end.y,
		y_piso, maxf(y_techo, y_piso + 2.5) + 15.0)


# CUATRO PAREDES ANALITICAS EN EL BORDE DEL RECTANGULO CONOCIDO.
#
# El piso ya tiene su losa de respaldo (arriba); las paredes de verdad
# siguen siendo la malla horneada, mas fina y con menos margen de vertices
# -exactamente lo que ya rompio al piso a distancia e inclinado-. Se
# reporto jugando de verdad, lejos del origen: el piloto se colaba por una
# costura de una pared real (no de la escotilla, esa ya tiene su tapa) y
# terminaba fuera del casco, en coordenadas locales mas alla de CUALQUIER
# sala (interior_umbral_diag.gd solo mide el sintoma -saltos y atascos-,
# esto ataca por que hay algo a lo que saltar: un hueco real en la malla).
#
# No hace falta conocer la forma exacta de cada sala -serial, con anchos
# distintos por tramo- para taparlo: FUERA de `_caja_piso` no deberia haber
# NUNCA nadie caminando, aterrizado ahi por una fuga o no. Cuatro cajas en
# el borde de ese rectangulo, holgadas para no rozar ninguna pared real
# -en los tramos angostos quedan varios metros de sobra-, garantizan que
# aunque la malla tenga una costura en algun lado, lo peor que pasa es
# quedar en esa franja de nadie, nunca caer al vacio de verdad. La red de
# seguridad de `_process()` ya vigila ese mismo rectangulo y devuelve al
# umbral a quien lo cruce; esto evita que haga falta.
const GROSOR_PARED_PERIMETRO := 0.5

func _paredes_perimetro(minx: float, maxx: float, minz: float, maxz: float, y_piso: float, y_techo: float) -> void:
	var alto := y_techo - y_piso
	if alto <= 0.0:
		return
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "ParedesPerimetro"
	cuerpo.collision_layer = CAPA_INTERIOR
	cuerpo.collision_mask = 0
	add_child(cuerpo)
	var g := GROSOR_PARED_PERIMETRO
	# (centro_x, centro_z, ancho_x, ancho_z) de cada tramo. Los dos primeros
	# -a lo largo de x- se alargan `g` de mas por cada punta para que las
	# cuatro cajas se solapen en las esquinas, sin dejar un hueco en la
	# diagonal justo donde dos paredes se encuentran.
	var tramos := [
		[(minx + maxx) * 0.5, minz - g * 0.5, (maxx - minx) + g * 2.0, g],
		[(minx + maxx) * 0.5, maxz + g * 0.5, (maxx - minx) + g * 2.0, g],
		[minx - g * 0.5, (minz + maxz) * 0.5, g, maxz - minz],
		[maxx + g * 0.5, (minz + maxz) * 0.5, g, maxz - minz],
	]
	# Hundido bajo el piso: sin esto la base de cada caja queda EXACTAMENTE
	# coplanar con la cara de arriba de la losa del piso, y dos superficies
	# solidas coplanares dejan a move_and_slide() con una normal ambigua
	# justo en la linea donde se tocan.
	const HUNDIDO_PISO := 0.2
	for t in tramos:
		var caja := BoxShape3D.new()
		caja.size = Vector3(t[2], alto + HUNDIDO_PISO, t[3])
		var col := CollisionShape3D.new()
		col.shape = caja
		col.position = Vector3(t[0], y_piso - HUNDIDO_PISO + (alto + HUNDIDO_PISO) * 0.5, t[1])
		cuerpo.add_child(col)


# UNA PARED INVISIBLE EN EL VANO DE LA ESCOTILLA.
#
# La escotilla es un hueco abierto -por el convenio de estas mallas la puerta
# mira a -x y no hay hoja que la cierre-, y cruzarla andando hacia atras tiraba
# al piloto al vacio: dentro del interior esta aislado en CAPA_INTERIOR y el
# suelo analitico del planeta esta apagado, asi que pasado el umbral no hay
# absolutamente nada debajo. Medido en banco (tests/interior_salida_diag.gd):
# caminando de espaldas cruza el umbral en menos de un segundo y a los seis
# segundos lleva 23 metros de caida libre, sin nada que lo detenga nunca.
#
# Pasaba IGUAL en el origen que en el sitio real, asi que no es un problema de
# precision: es que salir andando nunca estuvo contemplado. La salida de verdad
# es el aviso `cerca_de_salida_cambio` y su tecla, que ya existen; esta pared
# es lo que hace que esa sea la UNICA salida, en vez de un acuerdo tacito con
# el jugador.
func _tapa_escotilla(x_umbral: float, y_piso: float, y_techo: float, minz: float, maxz: float) -> void:
	# Hundida bajo el piso, igual que las paredes de _paredes_perimetro():
	# ver ahi por que la base no puede quedar coplanar con la losa.
	const HUNDIDO_PISO := 0.2
	var alto := y_techo - y_piso + HUNDIDO_PISO
	var caja := BoxShape3D.new()
	caja.size = Vector3(GROSOR_TAPA, alto, maxz - minz)
	var col := CollisionShape3D.new()
	col.shape = caja
	# Justo en el borde exterior del umbral y hacia AFUERA: asi no come ni un
	# centimetro del vestibulo y el vano se sigue viendo y cruzando con la
	# mirada, que es lo que hace que el interior no parezca una caja cerrada.
	col.position = Vector3(x_umbral - GROSOR_TAPA * 0.5, y_piso - HUNDIDO_PISO + alto * 0.5, (minz + maxz) * 0.5)
	var cuerpo := StaticBody3D.new()
	cuerpo.name = "TapaEscotilla"
	cuerpo.collision_layer = CAPA_INTERIOR
	cuerpo.collision_mask = 0
	cuerpo.add_child(col)
	add_child(cuerpo)


func _mira_arriba(a: Vector3, b: Vector3, c: Vector3) -> bool:
	var cruz := (b - a).cross(c - a)
	if cruz.length_squared() < 1e-12:
		return false
	# El mismo criterio que usa el controlador para decidir que algo es suelo
	# (floor_max_angle de 45 grados).
	return cruz.normalized().y >= 0.707


func _recoge_formas(n: Node, salida: Array[CollisionShape3D]) -> void:
	if n is CollisionShape3D:
		salida.append(n as CollisionShape3D)
	for h in n.get_children():
		_recoge_formas(h, salida)


func punto_entrada() -> Vector3:
	return to_global(SPAWN_LOCAL)


func mira_entrada() -> Vector3:
	return to_global(MIRA_LOCAL)


func punto_salida() -> Vector3:
	return to_global(SALIDA_LOCAL)


func mira_salida() -> Vector3:
	return to_global(MIRA_FUERA_LOCAL)
