extends Node3D

# ============================================================
#  PARCHE DE SUPERFICIE PLANETARIA
#
#  La esfera del planeta tiene 128x64 segmentos sobre un radio de
#  7000: cada celda mide ~340 unidades. Sirve para verlo desde
#  orbita, pero es inservible para aterrizar, porque el relieve
#  queda por debajo de la resolucion de la malla.
#
#  Este nodo genera una teselacion fina de la zona que hay bajo la
#  nave y la va recentrando conforme esta se desplaza. La extension
#  del parche crece con la altitud, de modo que la densidad en
#  pantalla se mantiene aproximadamente constante.
#
#  Las alturas salen de PlanetTerrain.gd, replica exacta de la
#  funcion del servidor: se aterriza sobre lo que se ve.
#
#  LA CONSTRUCCION VA EN UN HILO APARTE
#
#  Calcular el parche costaba 206 ms a resolucion 128, en el hilo
#  principal: cada recentrado durante el descenso congelaba el juego
#  ese tiempo. Ahora se calcula en segundo plano y el parche viejo
#  sigue en pantalla hasta que el nuevo esta listo, asi que un
#  recentrado no cuesta un solo fotograma perdido.
#
#  Esto es seguro porque el parche es SOLO VISUAL: la colision y el
#  aterrizaje los resuelve el servidor con su propia replica de la
#  funcion de terreno, y nada del cliente lee esta malla. Un parche
#  que llega un instante tarde no puede desplazar el suelo.
# ============================================================

const PatchTerrain = preload("res://scripts/PlanetTerrain.gd")
const VegMallas = preload("res://scripts/VegetacionMallas.gd")
const Ambiente = preload("res://scripts/AmbientePlaneta.gd")
const BX = preload("res://scripts/BiomasExtra.gd")
const Oceano = preload("res://scripts/OceanoGerstner.gd")
const OlasMar = preload("res://scripts/OlasMar.gd")
const Bosques = preload("res://scripts/Bosques.gd")
const Impostores = preload("res://scripts/ImpostoresArboles.gd")

# Vertices por lado. 256 -> 65.536 vertices, ~130k triangulos.
#
# Antes eran 128. La silueta del horizonte a baja altura es un poligono
# con los bordes de las celdas del parche, asi que su dentado es
# directamente proporcional al tamaño de celda: a 220 metros de altura,
# 37 unidades con 128 y 18,5 con 256. Se puede pagar porque la normal ya
# no cuesta tres evaluaciones extra por vertice y porque el calculo no
# bloquea el hilo principal.
const RESOLUCION_BASE := 256
# En un planeta grande el parche llega al horizonte (a 20 m de altura, 3,6 km
# de semiancho frente a 0,8 en uno de 7 km) y con 256 vertices las celdas a
# ras de suelo median ~28 m: entre vertice y vertice la malla rellenaba
# hondonadas y quedaba metros por encima del suelo del servidor. Ahi la
# rejilla es mas fina (setup). RESOLUCION_PARCHE=<n> la fuerza (bancos).
const RESOLUCION_GRANDE := 512
var RESOLUTION := RESOLUCION_BASE
# Rejilla mas densa en el centro (planetas grandes, 16/10/2026). La fila i esta en
# u = semiancho * sinh(k s) / sinh(k), con s lineal en [-1, 1]: la celda bajo la nave
# es k/sinh(k) = 0,49 de la media y la del borde (el horizonte) 2,1 veces. Con la
# rejilla uniforme (384), a 100 m de altura en un planeta de 85 km las celdas eran de 28 m
# y los cantiles de la costa salian en serrucho; ahora (512) son de ~10 m bajo la nave (~5 m
# a 20 m de altura), y ya no hace falta fingir la celda (_job_celda_cerca). Todo lo que
# lee el parche por indice pasa por malla_g/malla_ginv. SIN_PARCHE_DENSO=1 compara.
# 27/10/2026: de 2,2 a 3,2 (celda bajo la nave 0,26 de la media). Con el parche minimo de
# 4 km (PARCHE_MIN_CERCA) la celda bajo la nave quedaba en 7,7 m y a ese tamaño el LOD
# borra los escalones de las mesetas: el suelo dibujado salia 26 m por debajo del de
# verdad. Con 3,2 son 4,1 m (escalones enteros hasta 5 m); a 1 km, 13 m en vez de 11,5.
const PARCHE_K := 3.2
var _parche_k := 0.0
# Semiancho minimo del parche cerca del suelo (planetas grandes, 27/10/2026). Antes salia
# del horizonte geometrico: posado, 1,2 km, y a 1 km ya mandaba la franja del borde, que
# dibuja la esfera lejana (triangulos de cientos de metros): en lomas, 174 m de error. Y
# como la camara pasa de 4 a 100 m de altura (cambio de vista, despegar), el parche
# alternaba entre 1,2 y 4,7 km y en cada cambio el suelo subia o bajaba 26 m bajo la nave
# y hasta 130 m a 1 km ("el terreno se baja y se sube"). Con 4 km fijos no alterna.
# SIN_PARCHE_MINIMO=1 compara.
const PARCHE_MIN_CERCA := 4000.0
var _parche_min := 0.0

# Se reconstruye cuando la nave se aleja de este porcentaje del
# semiancho del parche, o cuando la altitud cambia lo bastante.
const RECENTER_FRACTION := 0.28
# A RAS DE SUELO (a pie o en el speeder, 3/11/2026) se recentra mucho antes: lejos
# del centro las celdas crecen (rejilla densa, PARCHE_K) y el nivel de detalle
# suaviza el relieve, y con el parche minimo de 4 km la camara podia alejarse
# 1,1 km antes de rehacerlo. Medido en las pistas (tests/pista_bajo_speeder.gd,
# DESPLAZA): a 1 km la malla quedaba hasta 25 m por encima del suelo de verdad (6 de
# media) y el speeder, que va por el suelo de verdad, se veia hundido; a 250 m,
# 2,4 m como mucho y 0,4 de media. Rehacerlo cuesta ~1,2 s en un hilo y 17 ms en
# el principal: a 200 km/h, uno cada 4-5 s. SIN_RECENTRAR_SUELO=1 compara.
const RECENTRAR_SUELO := 0.22
const SUELO_ALTURA := 25.0
var _recentrar_suelo := OS.get_environment("SIN_RECENTRAR_SUELO") != "1"
const ALTITUDE_CHANGE_FACTOR := 1.6
# El parche no ENCOGE hasta llevar este rato sobrando (23/10/2026). Al encoger,
# lo que queda fuera vuelve a la esfera lejana DE GOLPE (eso no lo suaviza la
# transicion): volando rasante sobre lomas, cada cresta lo agrandaba y cada
# vaguada lo encogia, y las montañas de 4-7 km saltaban hasta 300 m. Mientras,
# los recentrados conservan el tamaño. SIN_ENCOGE_LENTO=1 compara.
const ENCOGE_S := 5.0
const ENCOGE_DESDE := 150.0
var _encoge_lento := OS.get_environment("SIN_ENCOGE_LENTO") != "1"
# A ras de suelo (SUELO_ALTURA) encoge en cuanto sobra un 10 %, no un 60 %: ver update_for_viewer.
# SIN_ENCOGE_SUELO=1 compara.
const ENCOGE_SUELO_FACTOR := 0.9
var _encoge_suelo := OS.get_environment("SIN_ENCOGE_SUELO") != "1"
var _t_sobra := -1.0

# Margen sobre el grosor de atmosfera del servidor (600).
# Por encima de esto manda la esfera. Se sube bastante sobre el
# grosor de atmosfera para que no quede una franja de altitudes con
# la esfera basta llenando la pantalla.
const ACTIVE_ALTITUDE := 2600.0
var _apagado_lejos := false
var _mar_lejos_t := 0

# Para comparar con el antes: sin la celda fina junto a la nave (ver _job_celda_cerca).
var _sin_celda_cerca := OS.get_environment("SIN_CELDA_CERCA") == "1"

var planet_radius: float = 7000.0
var terrain_seed: float = 0.0
var sea_level: float = 0.0
# Nodo del planeta: aporta la paleta para que el parche y la esfera
# lejana no se vean como dos materiales distintos al relevarse.
var planet_owner: Node = null

var _mesh_instance: MeshInstance3D = null
var _material: ShaderMaterial = null
# Malla de oceano con olas de Gerstner cerca de la camara.
var _oceano: Node3D = null

# --- Sembrado: rocas, matas y arboles ---
#
# Puramente decorativo -no hay malla que replicar en el servidor, nadie
# colisiona con esto- asi que se calcula del lado del cliente con hashes
# sobre una reticula FIJA de mundo: el mismo sitio da siempre la misma
# roca, la misma mata, el mismo arbol.
#
# Se siembra ALREDEDOR DE LA CAMARA, en una tarea propia, y se rehace cada
# SEMBRADO_REHACER metros de avance (o cuando cambia la malla del parche).
# Antes rocas y matas iban en la tarea del parche, sobre su rejilla, y los
# arboles en otra ligada al centro del parche; al volar bajo el parche se
# queda atras respecto de la camara, la rejilla cambia de tamaño con la
# altura, y por encima de cierta altura directamente no se sembraba: todo
# aparecia y desaparecia DE GOLPE. Ahora:
#   - lo que ya estaba en el lote anterior se queda tal cual (misma
#     reticula, misma instancia, mismo instante de nacimiento);
#   - lo nuevo entra fundiendose (vegetacion_viento.gdshader, `ahora`);
#   - hacia el borde del lote se disuelve por distancia, con un radio que
#     deja margen para lo que se avanza mientras se calcula el siguiente.
const SEMBRADO_RADIO := 520.0
const SEMBRADO_REHACER := 50.0
# Por encima, nada: a esa altura los arboles son pixeles y ya los
# representa el color de bosque del terreno.
const SEMBRADO_ALTURA_MAX := 700.0
const SCATTER_MAX := 4200
# Tamaño de celda del terreno con que se DECIDE que se siembra en cada sitio
# (independiente de la altura de vuelo, ver _calcula_sembrado_cercano).
const DETALLE_DECISION := 8.0
# Rocas: distancia de fundido por metro de ancho (vegetacion_viento.gdshader,
# fade_por_tamano). Una de 1,1 m se funde hacia los 110 m; una de 4,4, a 440.
# SIN_ROCA_TAMANO=1 lo quita, para comparar.
var _roca_fade_tamano := 0.0 if OS.get_environment("SIN_ROCA_TAMANO") == "1" else 100.0
# Reticula de rocas y matas (metros).
const LATTICE := 20.0
var _mm_roca: MultiMeshInstance3D = null
var _mm_veg: MultiMeshInstance3D = null
var _sembrado_task: int = -1
var _sem_centro: Vector3 = Vector3.ZERO   # direccion de la ultima siembra
var _sem_sucio := false                   # el parche cambio desde entonces
var _sem_dir: Vector3
var _sem_verts: PackedVector3Array
var _sem_normals: PackedVector3Array
var _sem_patch_center: Vector3
var _sem_patch_half: float
var _sem_radio: float = 0.0
var _sem_to_sun: Vector3 = Vector3.UP
var _sem_reb_dir: PackedVector3Array
var _sem_reb_r1: PackedFloat32Array
var _sem_col_cliff: Color
var _sem_col_hielo: Color
var _sem_col_desierto: Color
var _sem_col_llano: Color
var _sem_col_estepa: Color
var _sem_linea_nieve: float = 0.70
# Resultado por clase: [transformaciones, colores, claves de reticula].
var _sem_out: Dictionary = {}
# Lo plantado ahora mismo, por clase ("roca", "veg", "pino", "fron",
# "pasto"): {"xf", "col", "clave", "nac", "muere"}, arrays paralelos a las
# instancias del MultiMesh. "muere" > 0: ya no esta en el lote y se esta
# desvaneciendo (vegetacion_viento.gdshader).
var _actual: Dictionary = {}
# Sube cada vez que cambia lo plantado: la reproyeccion de alturas que hace
# la tarea del parche solo vale si nada cambio mientras tanto.
var _actual_version: int = 0
# Cuanto se entierra el pie de cada clase bajo el suelo interpolado.
const HUNDIDO := {"roca": 0.0, "veg": 0.0, "pino": 0.35, "fron": 0.35, "pasto": 0.06, "flor": 0.06,
	"baobab": 0.6, "acacia": 0.3, "sauce": 0.3, "seta": 0.4, "cactus": 0.3, "piruleta": 0.3,
	"girasol": 0.06, "junco": 0.1}
# Clases de la flora de las comarcas (BiomasExtra.gd). Las de arbol salen
# de la siembra grande; las de mata, de la del pasto.
const BX_ARBOLES := ["baobab", "acacia", "sauce", "seta", "cactus", "piruleta"]
const BX_MATAS := ["girasol", "junco"]
const FUNDIDO := 0.8
# Reproyeccion en la tarea del parche: por clase, clave -> direccion de lo
# plantado al lanzarla, y clave -> radio del suelo NUEVO en esa direccion.
var _job_reproy_r: Dictionary = {}
# Radio util del ultimo lote y velocidad suavizada de la camara, para
# colocar el fundido por distancia.
var _radio_lote: float = 0.0
var _vel_camara: float = 0.0
var _ultima_dir: Vector3 = Vector3.ZERO
var _ultimo_t: float = 0.0
var _mats_sembrado: Array[ShaderMaterial] = []
# Lo que el sembrado copia del terreno para su bruma (como ImpostoresArboles).
const BRUMA_DEL_TERRENO := ["haze_color", "haze_distance", "haze_distance_high", "haze_ceiling",
	"haze_scale_height", "atmo_color", "sunset_color", "sun_direction",
	"cp_fisico", "cp_rayleigh", "cp_aerosoles", "cp_ozono"]
var _fade_fin: float = 0.0
var _t_fundido: float = 0.0
# Malla sobre la que se calculo el lote en vuelo: si cuando termina ya hay
# otra, el lote no se aplica (quedaria flotando o enterrado) y se repite.
var _sem_malla: Mesh = null
var _malla_verts: PackedVector3Array
var _malla_normals: PackedVector3Array
# Lo que tardo la ultima siembra, para los bancos de prueba.
var arb_ms: float = 0.0
# La siembra en paralelo (_calcula_sembrado_cercano): los candidatos, ya sin
# repetir, van en orden de distancia por anillos de SEM_ANILLO m y se evaluan
# en trozos de SEM_TROZO en todos los nucleos. La mezcla los recorre en ese
# orden, asi que un tope (ARBOL_MAX...) recorta el borde EXTERIOR del lote, en
# circulo, y no medio lado como cuando se cortaba el barrido por filas.
const SEM_ANILLO := 8.0
# Densidad en la reticula de los impostores, para conservar la de siempre: la
# reticula 3D de antes se saltaba nodos y daba ~0,78 de lo que pedia el
# bosque (2.307 arboles donde ahora salian 3.059, y +1-2 ms de GPU). Los
# carteles lejanos usan el mismo factor (uniforme `densidad`), asi siguen
# siendo los mismos arboles. Los arbustos no tienen cartel: van aparte.
# Wipe del 15/10/2026: al 30 % de lo de antes (0,78 y 0,76), por los fps.
# 16/10/2026: a la mitad por rendimiento (antes 0,234 y 0,228), pedido del usuario.
const DENSIDAD_ARBOL := 0.117
const DENSIDAD_ARBUSTO := 0.114
const SEM_TROZO := 160
var _sem_job: Dictionary = {}
# Hilos para las tareas en grupo (parche y siembra): todos menos dos. Con
# todos, el hilo principal se quedaba sin nucleo mientras coincidian las dos
# y un paso que cuesta 1 ms tardaba 20-27 (medido en sembrado_vuelo_bajo).
var _hilos_grupo: int = maxi(1, OS.get_processor_count() - 2)
var _sem_cand: Array[Vector3i] = []
var _sem_cand_anillo: PackedInt32Array = PackedInt32Array()
var _sem_trozos: Array = []
var _sem_filas: Array = []
# Especies de cada tipo que lleva el atlas de impostores, y las que no
# (_listas_lejos): el arbol cercano usa la del cartel cuando existe.
var _esp_lejos: Dictionary = {}
# Relevo cercanos/impostores (0..1) y el ultimo radio de fundido con cercanos.
var _relevo: float = 0.0
var _relevo_df: float = 0.0
var _t_relevo: float = 0.0
var _esp_resto: Dictionary = {}
# Radio hasta el que llego la siembra antes de un tope (o el del lote).
var _sem_radio_tope: float = 1.0e9
# Lo plantado al lanzar cada tarea (copia superficial de _actual: sus
# diccionarios por clase nunca se modifican, se sustituyen) y lo que la tarea
# deja ya mezclado y empaquetado (_mezcla), por clase.
var _sem_prev: Dictionary = {}
var _sem_listo: Dictionary = {}
# Lote ya calculado que se vuelca por partes: [clase, instancia, datos].
var _sem_cola: Array = []
const VUELCOS_POR_FOTOGRAMA := 6
var _vuelco_de_golpe := OS.get_environment("VUELCO_DE_GOLPE") == "1"
var _pas_prev: Dictionary = {}
var _pas_listo: Dictionary = {}
var _job_actual: Dictionary = {}
var _job_reproy_listo: Dictionary = {}

# Paleta del propio material del terreno, leida despues de aplicar el
# perfil del planeta -volcanico o no- para que la roca y la vegetacion
# se mimeticen con el bioma que pisan en vez de llevar un gris generico.
var _col_roca: Color = Color(0.32, 0.29, 0.27)
var _col_cliff: Color = Color(0.19, 0.17, 0.16)
var _col_hielo: Color = Color(0.72, 0.77, 0.82)
var _col_desierto: Color = Color(0.55, 0.42, 0.24)
var _col_llano: Color = Color(0.20, 0.30, 0.13)
var _col_estepa: Color = Color(0.36, 0.35, 0.18)
var _linea_nieve: float = 0.70

# --- Arboles ---
#
# Crecen EXACTAMENTE sobre las manchas de bosque que pinta el shader del
# terreno (Bosques.gd replica su mascara): de lejos el bosque es color, de
# cerca son arboles. Mas algun arbol suelto en el pasto, como las encinas
# de las colinas doradas. Se siembran con el resto (ver arriba).
const ARBOL_RED := 6.0
const ARBOL_MAX := 9000
# Arbustos por lote, aparte del de arboles (no le quitan sitio).
const ARBUSTO_MAX := 4000
var _mm_pino: MultiMeshInstance3D = null
var _mm_frondoso: MultiMeshInstance3D = null
# Especies de la coleccion low-poly (VegMallas.ESPECIES_ARBOL), por tipo
# ("pino", "fron", "otono") -> clases. Sus MultiMesh van en _mm_bx. Si el glb
# no esta, se quedan vacias y se siembran los pinos y frondosos de siempre.
var _especies: Dictionary = {}
var _clases_especie: Array = []
# Las de los arbustos estilizados (tipo "arbusto"), ver _elige_arbusto.
var _clases_arbusto: Array = []
# Arbol de comarca de codigo (low-poly) -> especies estilizadas que lo
# sustituyen. Vacio sin los estilizados. Ver COMARCA_ESTIL. Las de tipo
# "comarca" (acacias, baobabs y sauces hechos deformando presets en
# blender/arboles_estilizados.py) solo salen aqui: van en _clases_comarca.
var _comarca_especies: Dictionary = {}
var _clases_comarca: Array = []
# Que especies estilizadas (por un trozo de su nombre) hacen de cada arbol de
# comarca. Setas y cactus no son arboles: siguen con su malla.
const COMARCA_ESTIL := {
	"piruleta": ["_fron_"],
	"acacia": ["_comarca_acacia"],
	"baobab": ["_comarca_baobab"],
	"sauce": ["_comarca_sauce"],
}
var _arb_flora: float = 0.0
# Comarcas de sabana, pantano, pradera, setas y aurora. Lo pone el planeta
# (ShipController.biomas_extra) antes de setup().
var biomas_extra: bool = false
# MultiMesh de su flora, por clase (BX_ARBOLES y BX_MATAS).
var _mm_bx: Dictionary = {}
# Mascara de hojas de los arboles estilizados (los de serie), o null.
var _hojas_estil: Texture2D = null
# MultiMesh visible -> su hijo de solo sombra (arboles estilizados).
var _sombras: Dictionary = {}
# Lo que sale de la tarea del pasto para las matas de comarca.
var _pas_bx: Dictionary = {}
# Rocas de RockForm (VegMallas.ROCAS_RF): una clase por roca, con su
# MultiMesh en _mm_bx. Vacio sin el glb o con SIN_ROCKFORM=1, y entonces se
# siembra el icosaedro de siempre (clase "roca").
var _clases_rf: Array = []
# Familia de cada clase de _clases_rf ("canto", "losa", "bloque", "pico", "columna").
var _familia_rf: Dictionary = {}


# --- Pasto alrededor de quien mira ---
#
# Matas de pasto hasta PASTO_RADIO metros de la camara, solo a ras de suelo
# (de pie o en vuelo muy bajo). Del color del pasto que pisan -la misma
# mezcla prado/seco que el shader, via Bosques.humedad- para que se lean
# como el propio suelo levantandose, no como un adorno encima. Se rehacen,
# en una tarea aparte, cuando la camara se aleja PASTO_REHACER metros del
# ultimo centro; hacia el borde las matas encogen, asi que el limite no se
# ve como un corte.
const PASTO_RADIO := 34.0
var _rocas_en_todo := OS.get_environment("ROCAS_EN_TODO") == "1"
# 16/10/2026: 0,8 -> 1,13 m = la mitad de matas (rendimiento, pedido del usuario).
const PASTO_RED := 1.13
const PASTO_REHACER := 7.0
const PASTO_ALTURA_MAX := 45.0
# Por encima de esta velocidad de la camara el pasto no se rehace (16/10/2026):
# a 150 m/s y 40 m de altura se rehacia cada 7 m y daba tirones de ~50 ms cada
# ~0,3 s (fps_sitio_real: >50 ms de 35 a 3 subiendo por encima de la altura del
# pasto). Volando no se ve; a pie y al posarse va como siempre. PASTO_SIN_FRENO=1 compara.
const PASTO_VEL_MAX := 40.0
var _pasto_vel_dir := Vector3.ZERO
var _pasto_vel_t := 0
var _pasto_vel := 0.0
var _pasto_sin_freno := OS.get_environment("PASTO_SIN_FRENO") == "1"
const PASTO_MAX := 9000
var _mm_pasto: MultiMeshInstance3D = null
# Flores silvestres: en manchas de un solo color dentro del prado verde.
# Salen de la misma tarea que el pasto y comparten su material.
var _mm_flores: MultiMeshInstance3D = null
var _pas_flor_xf: Array = []
var _pas_flor_col: Array = []
var _pas_flor_claves: Array = []
# Colores de las manchas de flores (amarillo, blanco, lila, amapola).
const COLORES_FLOR := [Color(1.0, 0.82, 0.18), Color(0.96, 0.95, 0.90),
	Color(0.62, 0.45, 0.88), Color(0.92, 0.30, 0.16)]
var _pasto_task: int = -1
var _pasto_centro: Vector3 = Vector3.ZERO   # direccion unitaria de la ultima siembra
var _pas_dir: Vector3
var _pas_verts: PackedVector3Array
var _pas_normals: PackedVector3Array
var _pas_patch_center: Vector3
var _pas_patch_half: float
var _pas_to_sun: Vector3 = Vector3.UP
var _pas_llano: Color
var _pas_seco: Color
var _pas_reb_dir: PackedVector3Array
var _pas_reb_r1: PackedFloat32Array
var _pas_corredor: Dictionary = {}
var _pas_xf: Array = []
var _pas_col: Array = []
var _pas_claves: Array = []

var _patch_center: Vector3 = Vector3.ZERO   # direccion unitaria
var _patch_half_size: float = 0.0
var _has_patch: bool = false

# Esfera de baja resolucion. Mientras el parche esta activo NO se apaga,
# se hunde unas decenas de unidades: asi sus triangulos de 340 u no
# asoman por encima del terreno fino, pero siguen rellenando lo que hay
# mas alla del borde del parche. Apagarla dejaba un corte dentado contra
# el cielo en el horizonte, porque el parche llega a ~2400 unidades y un
# pico de 200 metros se ve desde 3400.
var far_sphere: MeshInstance3D = null

# Hundimiento de la esfera mientras el parche esta activo. Tiene que
# superar la diferencia entre el relieve pleno que dibuja la esfera y el
# atenuado que lleva la malla del parche, que llega a unas 20 unidades.
const FAR_SPHERE_SINK := -35.0
# Con el borde fundido (BORDE_METROS) el parche acaba justo sobre la superficie que
# dibuja la esfera, y basta hundirla unos metros para que el parche quede encima
# en la celda y media en que se solapan. Hundida 35 m, mas alla del parche todo el terreno quedaba mas bajo
# y el borde se veia como el canto de una meseta contra el horizonte (19/10/2026).
const FAR_SPHERE_SINK_BORDE := -4.0
# En la franja del borde (max(|u|,|v|)/semiancho de BORDE_DESDE a BORDE_HASTA) la
# malla del parche pasa a la superficie que DIBUJA la esfera lejana (_esfera_en: sus
# triangulos, no la funcion) con sus normales, y el sombreado a su nivel de detalle;
# entera al 0,97, antes de la celda y media que la esfera deja sin recortar.
# La franja mide BORDE_METROS (la esfera, con celdas de 1,1 km, se separa decenas de
# metros del terreno de verdad: en 150 m eso era una pared oscura a contraluz), sin
# empezar antes de 0,45 (a pie en una loma el parche mide ~800 m) ni despues de 0,8
# (volando, el parche llega al horizonte y no hace falta mas). SIN_BORDE_ESFERA=1
# compara; BORDE_DESDE=<f> fija el comienzo.
const BORDE_METROS := 1500.0
var BORDE_DESDE := -1.0
const BORDE_HASTA := 0.97
var _job_borde_desde := 0.8
var _sin_borde_esfera := false
var _job_celda_esfera := 0.0
var _job_esf_seg := 384
var _job_esf_anillos := 192

# Bajo cada hangar la esfera se hunde bastante mas: el suelo de la bahia
# esta ~61 bajo la cubierta, y la cubierta hasta 60 sobre el terreno.
# Con FAR_SPHERE_SINK solo, en Avanzada Gamma el relieve de la esfera
# asomaba 9 unidades por encima del suelo del hangar.
const HOYO_ESFERA := -120.0
# Medio lado del hangar con margen. El hoyo tiene que llegar, a plena
# profundidad, a todos los vertices de los triangulos de la esfera que
# pisan el hangar: medio lado mas celda y media.
const HOYO_HANGAR := 80.0
var _hoyo_r0 := 600.0
var _hoyo_r1 := 800.0

# --- Rebaje del terreno bajo las ciudades ---
#
# El hangar se entierra 34 unidades bajo la cubierta de la ciudad, y el
# terreno NO se aplana ahi: la cubierta solo esta 14 sobre el punto mas
# alto de la plataforma, asi que el relieve pasa justo por en medio de
# la bahia. Medido en las cuatro ciudades de Jita: dentro del hueco del
# hangar el terreno queda entre 15 y 51 por debajo de la cubierta, y la
# bahia va de -34 a -0,4. O sea que lo corta SIEMPRE. En la foto se ve
# como una loma verde a la altura de la cintura, dentro del hangar.
#
# No se puede arreglar subiendo la cubierta -eso devuelve la ciudad a
# flotar, que es justo lo que se corrigio- ni tocando la funcion de
# terreno, que esta replicada en el servidor. Se hunde AQUI, en la malla
# del parche, que es puramente visual: la colision la resuelve el
# servidor con su replica y lo que se pisa en la ciudad es la cubierta,
# que viene de un numero suyo. Nada de lo que se toca aqui se pisa.
#
# El hundimiento es invisible desde fuera porque queda dentro del volumen
# que ya tapan la cubierta y su talud, y se funde a cero justo en el pie
# del talud, que es donde el faldon se entierra en el relieve. Si el
# fundido acabase mas lejos se abriria una rendija por debajo del faldon.
const HOLGURA_HANGAR := 10.0
const HANGAR := preload("res://scripts/HangarCiudad.gd")
const CIUDAD := preload("res://scripts/PlanetCity.gd")

# Una entrada por ciudad, en arrays paralelos: el hilo recorre esto
# 65.536 veces y un Dictionary por vertice y ciudad se nota.
var _reb_dir: PackedVector3Array = PackedVector3Array()
var _reb_tope: PackedFloat32Array = PackedFloat32Array()
var _reb_r0: PackedFloat32Array = PackedFloat32Array()
var _reb_r1: PackedFloat32Array = PackedFloat32Array()

# --- Construccion en segundo plano ---
# Identificador de la tarea en vuelo, o -1 si no hay ninguna.
var _build_task: int = -1
# Parametros de la tarea en vuelo. Se fijan ANTES de lanzarla y no se
# tocan mientras corre: el hilo los lee sin sincronizacion.
var _job_center: Vector3 = Vector3.ZERO
var _job_half_size: float = 0.0
var _job_cell_size: float = 0.0
# Celda del nivel de detalle junto al centro del parche (ver _celda_vertice).
var _job_celda_cerca: float = 0.0
var _job_filas: Array = []
# Por fila: peso del borde (0 = parche puro) y normal de la esfera en ese vertice.
var _job_filas_w: Array = []
var _job_filas_n: Array = []
var _job_esf_eps := 90.0
var _job_tangent: Vector3
var _job_bitangent: Vector3
var _job_half_angle: float
var _job_k := 0.0
var _job_fondo := 0.0
var _job_amp := 1.0
## Metros que la malla del parche baja bajo el nivel del mar siguiendo el fondo.
## Con la malla bajo el agua el parche no pinta agua (parche_fondo en el shader): la primera
## prueba, pintandola, dejaba una costura blanca. SIN_FONDO_PARCHE=1 compara.
const FONDO_PARCHE := 80.0
var _sin_fondo := OS.get_environment("SIN_FONDO_PARCHE") == "1"
var _job_step: float
# Rebajes que caen dentro del parche, filtrados antes de lanzar la
# tarea: el hilo los lee sin sincronizacion, igual que el resto.
var _job_reb_dir: PackedVector3Array = PackedVector3Array()
var _job_reb_tope: PackedFloat32Array = PackedFloat32Array()
var _job_reb_r0: PackedFloat32Array = PackedFloat32Array()
var _job_reb_r1: PackedFloat32Array = PackedFloat32Array()
# Resultado. Lo escribe el hilo y solo se lee tras confirmar que la
# tarea termino, que es lo que garantiza la visibilidad de la escritura.
var _job_verts: PackedVector3Array
var _job_normals: PackedVector3Array
# La misma malla como textura (normal en rgb, radio en a) para los arboles
# lejanos (ImpostoresArboles), que la leen en la GPU. Se arma en el hilo.
var _job_img_parche: Image = null
# La ultima puesta, por si los impostores se crean despues del parche.
var _img_parche: Image = null
var _img_parche_base: Array = []

# TRANSICION SUAVE DEL RELIEVE (23/10/2026). Al rehacerse el parche, lo que
# estaba en su borde (celdas gruesas) o en la esfera lejana (celdas de 340 m,
# picos romos) pasaba DE GOLPE a la altura de verdad: volando bajo y rapido,
# o en las animaticas, las montañas de delante crecian o se hundian de un
# fotograma a otro. Ahora cada vertice del parche nuevo lleva lo que se veia
# antes en su sitio (el parche viejo, o la esfera si caia fuera) y el shader
# lo lleva de lo viejo a lo nuevo en MORPH_S segundos: en el primer fotograma
# del parche nuevo se ve exactamente lo de antes. Mientras dura no se lanza
# otro parche. SIN_MORPH=1 compara.
const MORPH_S := 1.2
var _sin_morph := OS.get_environment("SIN_MORPH") == "1"
var _morph := 1.0
var _morph_t0 := 0.0
# Lo plantado y los impostores se pasan a la malla nueva a mitad de la
# transicion (la mitad del desfase, en vez de todo al principio o al final).
var _reproy_pendiente := false
# Centro, tangente, bitangente, semiangulo, paso y k de la malla que se dibuja.
var _malla_base: Array = []
var _job_con_morph := true
var _proximo_sin_morph := false
var _job_v_hay := false
var _job_v_verts: PackedVector3Array
var _job_v_normals: PackedVector3Array
var _job_v_base: Array = []
var _job_v_esfera := false
var _job_v_sink := 0.0
var _job_filas_m: Array = []
var _job_morph: PackedFloat32Array
var _malla_morph: PackedFloat32Array

# RODAJE (render de animaticas, RodajeRender.gd). El motor va a paso fijo y
# cada fotograma puede tardar lo que haga falta: el parche, la siembra y el
# pasto se esperan en el mismo fotograma (nada llega tarde), el parche se
# rehace mas a menudo (saltos mas pequeños) y los fundidos van con el reloj
# del rodaje, no con el de la pared.
static var rodaje := false
static var reloj_rodaje := 0.0
const RECENTRAR_RODAJE := 0.4
# Arboles lejanos (ver ImpostoresArboles.gd). SIN_IMPOSTORES=1 los quita.
var _impostores: Node3D = null
var _sin_flora := false
var _usa_impostores: bool = OS.get_environment("SIN_IMPOSTORES") != "1"
# El indice no depende del terreno: mismo tamaño de rejilla, misma
# lista. Se calcula una vez y se reutiliza en cada reconstruccion.
var _indices: PackedInt32Array


func setup(p_radius: float, p_seed: float) -> void:
	planet_radius = p_radius
	terrain_seed = p_seed
	RESOLUTION = RESOLUCION_GRANDE if planet_radius > PatchTerrain.RELIEVE_RADIO else RESOLUCION_BASE
	if OS.get_environment("RESOLUCION_PARCHE") != "":
		RESOLUTION = maxi(16, int(OS.get_environment("RESOLUCION_PARCHE")))

	_parche_k = PARCHE_K if planet_radius > PatchTerrain.RELIEVE_RADIO else 0.0
	if OS.get_environment("SIN_PARCHE_DENSO") == "1":
		_parche_k = 0.0
	elif OS.get_environment("PARCHE_K") != "":
		_parche_k = float(OS.get_environment("PARCHE_K"))
	_parche_min = PARCHE_MIN_CERCA if _parche_k > 0.0 and OS.get_environment("SIN_PARCHE_MINIMO") != "1" else 0.0
	_sin_borde_esfera = OS.get_environment("SIN_BORDE_ESFERA") == "1"
	if OS.get_environment("BORDE_DESDE") != "":
		BORDE_DESDE = float(OS.get_environment("BORDE_DESDE"))
	_indices = _build_indices()

	_mesh_instance = MeshInstance3D.new()
	_mesh_instance.name = "SurfacePatch"
	_mesh_instance.visible = false
	# El parche se solapa con la esfera de baja resolucion; sin esto
	# el z-fighting produce parpadeo en toda la zona de aterrizaje.
	_mesh_instance.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON

	_material = ShaderMaterial.new()
	_material.shader = load("res://shaders/planet_biomes.gdshader")
	if planet_owner and planet_owner.has_method("apply_planet_profile"):
		planet_owner.apply_planet_profile(_material)
	else:
		_material.set_shader_parameter("planet_radius", planet_radius)
		_material.set_shader_parameter("terrain_seed", terrain_seed)
		OlasMar.aplica(_material, terrain_seed, planet_radius)
		_material.set_shader_parameter("sea_level", sea_level)
	# Los vertices llegan ya desplazados desde GDScript.
	_material.set_shader_parameter("apply_displacement", false)
	_material.set_shader_parameter("normal_eps", 4.0)
	_material.set_shader_parameter("grain_scale", 2400.0)
	_material.set_shader_parameter("detail_strength", 1.0)
	_mesh_instance.material_override = _material

	add_child(_mesh_instance)

	_oceano = Oceano.new()
	_oceano.name = "Oceano"
	add_child(_oceano)
	_oceano.setup(_material, planet_radius)

	# La paleta se lee DESPUES de aplicar el perfil: asi un mundo volcanico
	# siembra roca de ceniza oscura y no el gris generico de un mundo
	# templado. Si nadie aplico un perfil -bancos de pruebas sin nave-
	# el parametro no esta puesto y toca quedarse con el valor por
	# defecto que ya trae el campo, no con un Nil.
	_col_roca = _material.get_shader_parameter("rock_color") if \
		_material.get_shader_parameter("rock_color") != null else _col_roca
	_col_cliff = _material.get_shader_parameter("cliff_color") if \
		_material.get_shader_parameter("cliff_color") != null else _col_cliff
	_col_hielo = _material.get_shader_parameter("ice_color") if \
		_material.get_shader_parameter("ice_color") != null else _col_hielo
	_col_desierto = _material.get_shader_parameter("desert_color") if \
		_material.get_shader_parameter("desert_color") != null else _col_desierto
	_col_llano = _material.get_shader_parameter("lowland_color") if \
		_material.get_shader_parameter("lowland_color") != null else _col_llano
	_col_estepa = _material.get_shader_parameter("steppe_color") if \
		_material.get_shader_parameter("steppe_color") != null else _col_estepa
	var snow_param = _material.get_shader_parameter("snow_line")
	if snow_param != null:
		_linea_nieve = float(snow_param)

	# Doble cara tambien en la roca. Es DECORATIVA y no tiene colision,
	# asi que el jugador puede caminar literalmente adentro de una grande:
	# con una sola cara visible, desde dentro el recorte de caras traseras
	# apaga TODA la roca y deja ver el cielo a traves del hueco. A doble
	# cara, en cambio, se ve solido tambien desde dentro.
	_mm_roca = _crea_multimesh(VegMallas.malla_roca(), true)
	_mm_veg = _crea_multimesh(VegMallas.malla_vegetacion(), true)
	# El material de vegetacion tambien para rocas (sin viento) y matas:
	# es el que sabe aparecer y desvanecerse sin saltos.
	_mm_roca.material_override = _material_viento(0.0, 1.0, false)
	(_mm_roca.material_override as ShaderMaterial).set_shader_parameter("fade_por_tamano", _roca_fade_tamano)
	_mm_veg.material_override = _material_viento(0.10, 1.4, true)
	add_child(_mm_roca)
	add_child(_mm_veg)
	_prepara_rocas_rf()



# El material por defecto de _crea_multimesh, UNO por variante y compartido:
# casi siempre se sustituye enseguida por el de viento, y al soltarse el
# StandardMaterial3D Godot liberaba su shader; la especie siguiente lo
# volvia a compilar (~19 ms cada vez, dos por especie con la sombra: ~40 ms
# por especie al preparar un planeta).
static var _mat_mm: Dictionary = {}


static func _material_mm(doble_cara: bool) -> StandardMaterial3D:
	if _mat_mm.has(doble_cara):
		return _mat_mm[doble_cara]
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	# Los tintes salen de la paleta del shader del terreno, que es
	# source_color (sRGB). Tomados como lineales -el defecto- rocas, matas y
	# arboles salian varias veces mas claros que el suelo que pisan: las
	# rocas, casi blancas.
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	if doble_cara:
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mat_mm[doble_cara] = mat
	return mat


func _crea_multimesh(malla: ArrayMesh, doble_cara: bool) -> MultiMeshInstance3D:
	var mat := _material_mm(doble_cara)

	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	# Instante de nacimiento de cada instancia (fundido de entrada).
	mm.use_custom_data = true
	mm.mesh = malla
	mm.instance_count = 0

	var inst := MultiMeshInstance3D.new()
	inst.name = "RocasOVegetacion"
	inst.multimesh = mm
	inst.material_override = mat
	inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	inst.visible = false
	return inst


# Sitios donde no brota vegetacion aunque el terreno no se hunda: los puestos
# de carga. Su cubierta flota unos metros sobre el relieve (ver puestos.js), y
# un arbol de debajo la atravesaria. Se suman a las ciudades solo en las copias
# que usan el pasto y el sembrado, no en el rebaje del terreno.
var _veda_dir: PackedVector3Array = PackedVector3Array()
var _veda_r1: PackedFloat32Array = PackedFloat32Array()

func set_puestos(lista: Array) -> void:
	_veda_dir = PackedVector3Array()
	_veda_r1 = PackedFloat32Array()
	for p in lista:
		if not (p is Dictionary):
			continue
		_veda_dir.append(Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 1.0)),
			float(p.get("nz", 0.0))).normalized())
		_veda_r1.append(float(p.get("plataformaRadio", 50.0)) + float(p.get("talud", 10.0)))
	_vedas_impostores()


# --- Circuitos de carreras ---
#
# La pista de un circuito (server/carreras.js) va por el terreno de siempre,
# sin allanar, pero sin arboles ni rocas encima: se marcan las celdas de
# CORREDOR_CELDA m que toca su franja (el ancho mas un margen) y la siembra
# se salta lo que caiga en una. Una consulta por candidato, sin bucles.
const CORREDOR_CELDA := 8.0
const CORREDOR_TRAMOS := 160
var _corredor: Dictionary = {}
var _corredor_poli := PackedVector4Array()
var _sem_corredor: Dictionary = {}
var _firma_corredor := ""


## lista: [{"puntos": PackedVector3Array (direcciones unitarias, locales al
## planeta, cada pocos metros por el eje de la pista), "medio": semiancho}]
var _corredor_circuitos: Dictionary = {}
var _corredor_hitos: Dictionary = {}


## Las piezas de los hitos cercanos (HitosPlaneta.gd): [[direccion, radio m], ...]. Se juntan con
## las celdas de los circuitos: ni arboles ni rocas encima.
func set_vedas_hitos(zonas: Array) -> void:
	var celdas := {}
	var k := planet_radius / CORREDOR_CELDA
	for z in zonas:
		var cz: Vector3 = z[0]
		var rz: float = float(z[1])
		var tz := (Vector3.UP if absf(cz.y) < 0.9 else Vector3.RIGHT).cross(cz).normalized()
		var bz := cz.cross(tz)
		var u := -rz
		while u <= rz + 0.01:
			var w := -rz
			while w <= rz + 0.01:
				if u * u + w * w <= rz * rz:
					celdas[Vector3i(((cz + (tz * u + bz * w) / planet_radius).normalized() * k).floor())] = true
				w += 4.0
			u += 4.0
	if celdas.size() == _corredor_hitos.size() and celdas.keys() == _corredor_hitos.keys():
		return
	_corredor_hitos = celdas
	_corredor = _une_corredores()
	_sem_sucio = true


func _une_corredores() -> Dictionary:
	if _corredor_hitos.is_empty() and _corredor_caminos.is_empty():
		return _corredor_circuitos
	var u := _corredor_circuitos.duplicate()
	u.merge(_corredor_hitos)
	u.merge(_corredor_caminos)
	return u



# --- Caminos entre asentamientos (CaminosPlaneta.gd) ---
# Los tramos de pista cercanos: sus celdas, sin arboles, rocas ni pasto (como los circuitos), y
# su polilinea para los impostores (detras de la de los circuitos, en el mismo cupo).
var _corredor_caminos: Dictionary = {}
var _caminos_poli := PackedVector4Array()
var _circuitos_poli := PackedVector4Array()

## lista: [{"puntos": PackedVector3Array (direcciones, polilinea abierta), "medio": semiancho m}]
func set_caminos(lista: Array) -> void:
	var celdas := {}
	var k := planet_radius / CORREDOR_CELDA
	for e in lista:
		var pts: PackedVector3Array = e.get("puntos", PackedVector3Array())
		var medio: float = float(e.get("medio", 4.0))
		for i in pts.size() - 1:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[i + 1]
			var largo := a.distance_to(b) * planet_radius
			var pasos := maxi(1, int(ceil(largo / 4.0)))
			var t := (b - a).normalized()
			for j in pasos + 1:
				var c := a.lerp(b, float(j) / pasos).normalized()
				var der := t.cross(c).normalized()
				var l := -medio
				while l <= medio + 0.01:
					celdas[Vector3i(((c + der * (l / planet_radius)).normalized() * k).floor())] = true
					l += 4.0
	_corredor_caminos = celdas
	_corredor = _une_corredores()
	_sem_sucio = true
	# Para los impostores: lo que quepa detras de los circuitos.
	var poli := PackedVector4Array()
	var cupo := CORREDOR_TRAMOS - _circuitos_poli.size()
	var total := 0
	for e in lista:
		total += (e.get("puntos", PackedVector3Array()) as PackedVector3Array).size() + 2
	var cada := maxi(1, int(ceil(float(total) / float(maxi(cupo - lista.size() * 2, 8)))))
	for e in lista:
		var pts: PackedVector3Array = e.get("puntos", PackedVector3Array())
		if pts.size() < 2:
			continue
		var medio: float = float(e.get("medio", 4.0)) + 6.0
		var i := 0
		while i < pts.size() - 1:
			poli.append(Vector4(pts[i].x, pts[i].y, pts[i].z, medio))
			i += cada
		var u: Vector3 = pts[pts.size() - 1]
		poli.append(Vector4(u.x, u.y, u.z, medio))
		poli.append(Vector4(0.0, 0.0, 0.0, -1.0))
	_caminos_poli = poli
	_corredor_poli = _circuitos_poli + _caminos_poli
	if _impostores != null:
		_impostores.set_corredor(_corredor_poli)


func set_corredores(lista: Array, firma: String = "") -> void:
	if firma != "" and firma == _firma_corredor:
		return
	_firma_corredor = firma
	var celdas := {}
	var k := planet_radius / CORREDOR_CELDA
	for e in lista:
		# Zonas redondas (gradas, boxes): cada celda que toque su circulo.
		for z in e.get("zonas", []):
			var cz: Vector3 = z[0]
			var rz: float = float(z[1])
			var tz := (Vector3.UP if absf(cz.y) < 0.9 else Vector3.RIGHT).cross(cz).normalized()
			var bz := cz.cross(tz)
			var u := -rz
			while u <= rz + 0.01:
				var w := -rz
				while w <= rz + 0.01:
					if u * u + w * w <= rz * rz:
						var qz := (cz + (tz * u + bz * w) / planet_radius).normalized()
						celdas[Vector3i((qz * k).floor())] = true
					w += 4.0
				u += 4.0
		var pts: PackedVector3Array = e.get("puntos", PackedVector3Array())
		var medio: float = float(e.get("medio", 20.0))
		var n := pts.size()
		for i in n:
			var a: Vector3 = pts[i]
			var b: Vector3 = pts[(i + 1) % n]
			var largo := a.distance_to(b) * planet_radius
			var pasos := maxi(1, int(ceil(largo / 4.0)))
			var t := (b - a).normalized()
			for j in pasos:
				var c := a.lerp(b, float(j) / pasos).normalized()
				var der := t.cross(c).normalized()
				var l := -medio
				while l <= medio + 0.01:
					var q := (c + der * (l / planet_radius)).normalized()
					celdas[Vector3i((q * k).floor())] = true
					l += 4.0
	_corredor_circuitos = celdas
	_corredor = _une_corredores()
	_sem_sucio = true
	# Los arboles lejanos (impostores) se deciden en la GPU: alli va la pista
	# como polilinea gruesa (como mucho CORREDOR_TRAMOS puntos entre todas).
	var total := 0
	for e in lista:
		total += (e.get("puntos", PackedVector3Array()) as PackedVector3Array).size()
	var cada := maxi(1, int(ceil(float(total) / float(CORREDOR_TRAMOS - lista.size() * 2))))
	var poli := PackedVector4Array()
	for e in lista:
		var pts: PackedVector3Array = e.get("puntos", PackedVector3Array())
		var medio: float = float(e.get("medio", 20.0))
		if pts.is_empty():
			continue
		var i := 0
		while i < pts.size():
			poli.append(Vector4(pts[i].x, pts[i].y, pts[i].z, medio))
			i += cada
		poli.append(Vector4(pts[0].x, pts[0].y, pts[0].z, medio))
		poli.append(Vector4(0.0, 0.0, 0.0, -1.0))
	_circuitos_poli = poli
	_corredor_poli = _circuitos_poli + _caminos_poli
	if _impostores != null:
		_impostores.set_corredor(_corredor_poli)



#
# Una casa se asienta en el terreno ALLANADO (server/viviendas.js): dentro de
# su zona plana el suelo esta a su cota (deckRadius) y en el talud se funde con
# el relieve. Aqui se hace lo mismo con la malla del parche, que es puramente
# visual: lo que se pisa lo dicen Viviendas.sueloCasas en el servidor y
# NetworkManager.nivela_casas en el cliente, con la misma curva. Y la zona,
# talud incluido, queda vedada a la vegetacion y las rocas.
var _niv_dir: PackedVector3Array = PackedVector3Array()
var _niv_cota: PackedFloat32Array = PackedFloat32Array()
var _niv_r0: PackedFloat32Array = PackedFloat32Array()
var _niv_r1: PackedFloat32Array = PackedFloat32Array()
var _job_niv_dir: PackedVector3Array = PackedVector3Array()
var _job_niv_cota: PackedFloat32Array = PackedFloat32Array()
var _job_niv_r0: PackedFloat32Array = PackedFloat32Array()
var _job_niv_r1: PackedFloat32Array = PackedFloat32Array()
var _veda_casa_dir: PackedVector3Array = PackedVector3Array()
var _veda_casa_r1: PackedFloat32Array = PackedFloat32Array()
var _firma_casas := ""
# Posicion GLOBAL desde la que se arma el parche en vez de la camara, o null. La
# pone la vista cenital de la casa (ver ShipController._update_surface_patch).
var foco_forzado = null
# Las vedas comparan con el radio de veda MAS un margen (40 m los arboles y
# las rocas, 25 el pasto: los de una ciudad). Para una casa basta bastante
# menos: se descuenta esto, y los arboles se apartan unos 20 m del talud.
const VEDA_CASA_DESCUENTO := 20.0

# Las viviendas del planeta (las de NetworkManager). Solo rehace el parche y la
# siembra si algo cambio: PlanetHousing la llama cada medio segundo.
func set_casas(lista: Array) -> void:
	var firma := ""
	for h in lista:
		if h is Dictionary:
			firma += "%s|%s|%s|%s|%s|%s|%s;" % [h.get("nx"), h.get("ny"), h.get("nz"),
				h.get("deckRadius"), h.get("platformRadius"), h.get("talud"), h.get("veda", "")]
	if firma == _firma_casas:
		return
	_firma_casas = firma
	_niv_dir = PackedVector3Array()
	_niv_cota = PackedFloat32Array()
	_niv_r0 = PackedFloat32Array()
	_niv_r1 = PackedFloat32Array()
	_veda_casa_dir = PackedVector3Array()
	_veda_casa_r1 = PackedFloat32Array()
	for h in lista:
		if not (h is Dictionary):
			continue
		# (las plataformas de los asentamientos del mar no allanan el terreno: estan sobre el agua)
		if h.get("mar", false):
			continue
		var n := Vector3(float(h.get("nx", 0.0)), float(h.get("ny", 1.0)), float(h.get("nz", 0.0)))
		var r0 := float(h.get("platformRadius", 20.0))
		var r1 := r0 + float(h.get("talud", 0.0))
		_niv_dir.append(n)
		_niv_cota.append(float(h.get("deckRadius", planet_radius)))
		_niv_r0.append(r0)
		_niv_r1.append(r1)
		_veda_casa_dir.append(n.normalized())
		# un pueblo trae su propia veda (todo el pueblo, no solo la plaza)
		_veda_casa_r1.append(float(h["veda"]) if h.has("veda") else r1 - VEDA_CASA_DESCUENTO)
	# El parche, la siembra y el pasto que hubiera se hicieron sin esto.
	_has_patch = false
	_sem_sucio = true
	_pasto_centro = Vector3.ZERO
	_vedas_impostores()


# Allana el radio `r` del parche bajo las casas (ver set_casas). La MISMA cuenta
# que NetworkManager.nivela_casas, con las listas filtradas del hilo.
func _nivela_casas(dir: Vector3, r: float) -> float:
	for k in range(_job_niv_dir.size()):
		var d: float = dir.distance_to(_job_niv_dir[k]) * planet_radius
		if d >= _job_niv_r1[k] and d > _job_niv_r0[k]:
			continue
		if d <= _job_niv_r0[k]:
			return _job_niv_cota[k]
		return lerpf(_job_niv_cota[k], r, smoothstep(_job_niv_r0[k], _job_niv_r1[k], d))
	return r


# Las ciudades del planeta, tal como las manda el servidor. Solo se usan
# para hundir el terreno bajo cada una y dejarle sitio al hangar.
func set_ciudades(lista: Array) -> void:
	_reb_dir = PackedVector3Array()
	_reb_tope = PackedFloat32Array()
	_reb_r0 = PackedFloat32Array()
	_reb_r1 = PackedFloat32Array()
	# Profundidad del hangar bajo la cubierta, mas holgura para que su
	# suelo no quede a ras del relieve.
	var hondo: float = (HANGAR.CIMA_MODELO + HANGAR.HUNDIMIENTO) * HANGAR.ESCALA + HOLGURA_HANGAR
	for c in lista:
		if not (c is Dictionary):
			continue
		var dir := Vector3(
			float(c.get("nx", 0.0)),
			float(c.get("ny", 1.0)),
			float(c.get("nz", 0.0))
		).normalized()
		var deck := float(c.get("deckRadius", planet_radius))
		var plat := float(c.get("platformRadius", 170.0))
		_reb_dir.append(dir)
		_reb_tope.append(deck - hondo)
		_reb_r0.append(plat + 5.0)
		_reb_r1.append(plat + CIUDAD.TALUD)
	# El parche que hubiera se calculo sin esto.
	_has_patch = false
	_vedas_impostores()


func _exit_tree() -> void:
	# Sin esto, salir del juego con una construccion en vuelo deja el
	# hilo trabajando sobre un objeto que se esta destruyendo.
	if _build_task != -1:
		WorkerThreadPool.wait_for_task_completion(_build_task)
		_build_task = -1
	if _sembrado_task != -1:
		WorkerThreadPool.wait_for_task_completion(_sembrado_task)
		_sembrado_task = -1
	if _pasto_task != -1:
		WorkerThreadPool.wait_for_task_completion(_pasto_task)
		_pasto_task = -1


# viewer_local: posicion de la CAMARA en el espacio local del planeta.
#
# Se centra en la camara, no en la nave: el parche existe para lo que
# se ve, y apagar la esfera basta mientras el parche esta en otro sitio
# hacia desaparecer el planeta entero.
# Peor tiempo (ms) de cada parte de update_for_viewer: lo leen los bancos y
# MedidorTirones para saber QUE dio el tiron. `perfil_ultimo`, el del ultimo
# fotograma.
var perfil: Dictionary = {}
var perfil_ultimo: Dictionary = {}


func _mide(seccion: String, u0: int) -> int:
	var u := Time.get_ticks_usec()
	var ms := float(u - u0) / 1000.0
	perfil_ultimo[seccion] = ms
	if ms > float(perfil.get(seccion, 0.0)):
		perfil[seccion] = ms
	return u


# Lo deprisa que va la camara (m/s, suavizado): a pie el parche se recentra antes (RECENTRAR_PIE_M).
var _vel_vista := 0.0
var _vista_antes := Vector3.INF
var _t_vista := -1.0
const RECENTRAR_PIE_M := 100.0
const RECENTRAR_PIE_S := 5.0        # deprisa, lo que se recorre en este rato (y el 22 % como tope)


func _mide_vel_vista(v: Vector3) -> void:
	var t := _reloj()
	if _vista_antes != Vector3.INF and t > _t_vista:
		var dt := t - _t_vista
		var vel := v.distance_to(_vista_antes) / dt
		# Un salto (reaparecer, el modo foto) no es ir deprisa: se ignora.
		if vel < 2000.0:
			_vel_vista = lerpf(_vel_vista, vel, clampf(dt * 2.0, 0.0, 1.0))
	_vista_antes = v
	_t_vista = t


func update_for_viewer(viewer_local: Vector3) -> void:
	if _mesh_instance == null:
		return

	# Lo primero, recoger una construccion terminada. Aunque estemos por
	# encima de la altitud de activacion hay que recogerla igual, o la
	# tarea queda colgada para siempre.
	var u := Time.get_ticks_usec()
	_recoger_construccion()
	u = _mide("recoger_parche", u)
	_recoger_sembrado()
	_vacia_cola_siembra(VUELCOS_POR_FOTOGRAMA)
	u = _mide("recoger_siembra", u)
	_recoger_pasto()
	u = _mide("recoger_pasto", u)
	# LEJOS (16/10/2026): por encima del relieve mas alto mas ACTIVE_ALTITUDE no
	# puede haber parche. Ya apagado, no hay nada que hacer: cada luna lejana
	# gastaba ~0,6 ms por fotograma en oleaje, relieve exacto y apagar el oceano
	# otra vez. El oleaje (lo que se ve del mar desde lejos) se refresca 1 vez/s.
	var techo_relieve := planet_radius + PatchTerrain.MIN_HEIGHT \
		+ PatchTerrain.H_MAX * PatchTerrain.amplitud(planet_radius) + ACTIVE_ALTITUDE
	if viewer_local.length() > techo_relieve and not _has_patch and _apagado_lejos:
		_mar_lejos_t += 1
		if _mar_lejos_t >= 60:
			_mar_lejos_t = 0
			_actualiza_mar(viewer_local)
		return
	_actualiza_mar(viewer_local)
	u = _mide("mar", u)

	var dist := viewer_local.length()
	if dist < 0.001:
		return

	var dir := viewer_local / dist
	_mide_vel_vista(viewer_local)
	var floor_radius := PatchTerrain.surface_radius(dir, planet_radius, terrain_seed, sea_level)
	var altitude := dist - floor_radius

	# La vegetacion se va preparando al acercarse, unos ms por fotograma.
	if altitude < PREPARA_ALTURA:
		_prepara_poco_a_poco()
		u = _mide("preparacion", u)

	if altitude > ACTIVE_ALTITUDE:
		if _has_patch:
			_mesh_instance.visible = false
			if _mm_roca: _mm_roca.visible = false
			if _mm_veg: _mm_veg.visible = false
			if _mm_pino: _mm_pino.visible = false
			if _mm_frondoso: _mm_frondoso.visible = false
			if _mm_pasto: _mm_pasto.visible = false
			if _mm_flores: _mm_flores.visible = false
			for inst_bx in _mm_bx.values():
				(inst_bx as MultiMeshInstance3D).visible = false
			if _impostores:
				_impostores.apaga()
			_pasto_centro = Vector3.ZERO
			_sem_centro = Vector3.ZERO
			# Al volver, todo tiene que entrar fundiendose otra vez.
			_actual.clear()
			_actual_version += 1
			_has_patch = false
			_set_far_sphere_sink(0.0)
			_recorta_esfera(false)
			_actualiza_hoyos()
		if _oceano:
			_oceano.apaga(_mesh_instance)
		_apagado_lejos = true
		return
	_apagado_lejos = false

	# El parche debe alcanzar el horizonte. Si se queda corto, mas alla
	# de su borde asoma la esfera de 340 u por celda y sus triangulos
	# cortan el terreno fino en franjas.
	#   horizonte = sqrt(2*R*h + h^2)
	var horizon: float = sqrt(maxf(0.0, 2.0 * planet_radius * altitude + altitude * altitude))
	var half_size: float = clampf(maxf(horizon * 1.25 + 150.0, _parche_min), 300.0, 9000.0)
	# Cerca de una ciudad el parche tiene que tapar entero el hoyo de la
	# esfera bajo su hangar; si no, ese hoyo no se hace (ver _actualiza_hoyos)
	# y la esfera asoma dentro de la bahia. Dentro del hangar la altitud
	# es negativa y el parche bajaba a 300.
	for k in range(_reb_dir.size()):
		var dc: float = _reb_dir[k].distance_to(dir) * planet_radius
		if dc < _hoyo_r1 + 600.0:
			half_size = maxf(half_size, dc + _hoyo_r1 + 150.0)

	var needs_rebuild := not _has_patch
	# SALTO: la camara ya esta fuera (o casi) del parche: un corte de plano de una animatica, el modo
	# foto, reaparecer. No se espera a que acabe una transicion ni se hace otra: lo que se veia antes
	# no tiene nada que ver con lo de ahora.
	var salto := false
	if not needs_rebuild:
		var encoger := half_size * ALTITUDE_CHANGE_FACTOR < _patch_half_size
		# A RAS DE SUELO (05/11/2026): llegando volando el parche se hace de ~6 km, y al bajarse
		# a pie el que toca es el minimo de 4 km: con el 1,6 de arriba no encogia nunca, y a
		# 300 m del centro de uno de 6 km la celda pasa de 20 m. La ruina del silo (Samor VI)
		# se vio flotando 4 m sobre un suelo liso; el banco (ruina_real LLEGADA=1), 25 m.
		if _encoge_suelo and altitude < SUELO_ALTURA and half_size < _patch_half_size * ENCOGE_SUELO_FACTOR:
			encoger = true
		# Cerca del suelo manda la precision: encoge ya (con el parche grande, las celdas bajo la
		# camara pasaban de 5 a 15 m y el suelo se veia hasta 25 m por encima o por debajo del de verdad:
		# la nave posada y los hitos parecian hundidos o flotando).
		# En el rodaje no: alli el parche se recentra a menudo (RECENTRAR_RODAJE) y la camara siempre
		# cae en la zona fina, y lo que importa es que no salten las montañas.
		if _encoge_lento and (rodaje or altitude > ENCOGE_DESDE):
			if not encoger:
				_t_sobra = -1.0
			elif _t_sobra < 0.0:
				_t_sobra = _reloj()
			encoger = encoger and _reloj() - _t_sobra >= ENCOGE_S
			if half_size < _patch_half_size and not encoger:
				half_size = _patch_half_size
		# Desplazamiento angular convertido a distancia en superficie.
		var moved: float = _patch_center.distance_to(dir) * planet_radius
		salto = moved > _patch_half_size * 0.8
		var fraccion := RECENTER_FRACTION
		if rodaje:
			fraccion *= RECENTRAR_RODAJE
		var limite := INF
		if not rodaje and _recentrar_suelo and altitude < SUELO_ALTURA:
			fraccion *= RECENTRAR_SUELO
			# Despacio (a pie) aun antes: a 250 m del centro la malla queda hasta 3,6 m por
			# debajo de una ruina en una loma (ruina_real LLEGADA=1, 05/11/2026), y andando
			# rehacerlo cada 100 m es una vez cada 15-20 s. Deprisa (speeder) sigue el 22 %:
			# a 200 km/h, cada 100 m serian dos tirones de 17 ms por segundo.
			limite = clampf(_vel_vista * RECENTRAR_PIE_S, RECENTRAR_PIE_M, INF)
		if moved > minf(_patch_half_size * fraccion, limite):
			needs_rebuild = true
		elif half_size > _patch_half_size * ALTITUDE_CHANGE_FACTOR:
			needs_rebuild = true
		elif encoger:
			needs_rebuild = true

	# Solo una construccion a la vez. Si hay una en vuelo se deja
	# terminar: encadenar peticiones mientras la nave desciende deprisa
	# solo produciria trabajo que se tira sin llegar a verse.
	_avanza_morph()
	if salto and _morph < 1.0:
		_morph = 1.0
		_material.set_shader_parameter("morph", 1.0)
		if _reproy_pendiente:
			_pasa_a_malla_nueva()
	if needs_rebuild and _build_task == -1 and _morph >= 1.0:
		_proximo_sin_morph = salto
		_lanzar_construccion(dir, half_size)
		if rodaje:
			_espera_parche()
	u = _mide("lanzar_parche", u)

	# El parche anterior sigue en pantalla mientras se calcula el nuevo.
	if _has_patch:
		_mesh_instance.visible = true
		_set_far_sphere_sink(FAR_SPHERE_SINK if _job_celda_esfera <= 0.0 else FAR_SPHERE_SINK_BORDE)
		if _oceano:
			_oceano.actualiza(dir, _mesh_instance, maxf(altitude, 0.0))
	u = _mide("oceano", u)

	_actualiza_reloj(dir)
	u = _mide("reloj", u)
	_actualiza_sembrado(dir, altitude)
	u = _mide("lanzar_siembra", u)
	_actualiza_pasto(dir, altitude)
	u = _mide("lanzar_pasto", u)
	_actualiza_impostores(viewer_local, dir, altitude)
	_mide("impostores", u)
	if rodaje:
		_espera_siembras(dir, altitude)


# La transicion del relieve: el shader lleva cada vertice de lo que se veia
# antes (CUSTOM0) a su altura nueva segun `morph`.
func _avanza_morph() -> void:
	if _morph >= 1.0:
		return
	_morph = clampf((_reloj() - _morph_t0) / MORPH_S, 0.0, 1.0)
	_material.set_shader_parameter("morph", smoothstep(0.0, 1.0, _morph))
	if _morph >= 0.5 and _reproy_pendiente:
		_pasa_a_malla_nueva()


# El radio al que se DIBUJA ahora el suelo en `dir` (direccion en el marco del
# planeta): el parche con su transicion a medias, o la esfera lejana con su
# hundimiento si cae fuera. Para los bancos (tests/morph_terreno_real.gd).
func altura_vista(dir: Vector3) -> float:
	if _has_patch and not _malla_base.is_empty():
		var bv := _malla_base
		var m := _muestra_parche(dir, _malla_verts, _malla_normals, bv[0], bv[1], bv[2], bv[3], bv[4], bv[5])
		if not m.is_empty():
			var r := float(m[0])
			if _morph < 1.0 and _malla_morph.size() == _malla_verts.size() * 4:
				# El desfase, interpolado sobre el mismo triangulo que la altura.
				var dd: float = dir.dot(bv[0])
				var fi: float = (malla_ginv(dir.dot(bv[1]) / dd / bv[3], bv[5]) + 1.0) * bv[3] / bv[4]
				var fj: float = (malla_ginv(dir.dot(bv[2]) / dd / bv[3], bv[5]) + 1.0) * bv[3] / bv[4]
				var i0 := int(fi)
				var j0 := int(fj)
				var ai := fi - i0
				var aj := fj - j0
				var k00 := j0 * RESOLUTION + i0
				var da := _malla_morph[k00 * 4]
				var db := _malla_morph[(k00 + 1) * 4]
				var dc := _malla_morph[(k00 + RESOLUTION) * 4]
				var dl: float
				if ai + aj <= 1.0:
					dl = da + (db - da) * ai + (dc - da) * aj
				else:
					var dd2 := _malla_morph[(k00 + RESOLUTION + 1) * 4]
					dl = dd2 + (dc - dd2) * (1.0 - ai) + (db - dd2) * (1.0 - aj)
				r += dl * (1.0 - smoothstep(0.0, 1.0, _morph))
			return r
	if not is_instance_valid(far_sphere) or _job_celda_esfera <= 0.0:
		return -1.0
	var sink := 0.0
	if _has_patch:
		sink = FAR_SPHERE_SINK if _job_celda_esfera <= 0.0 else FAR_SPHERE_SINK_BORDE
	return _esfera_en(dir, {}, {}).w + sink


# Rodaje: el parche lanzado, hecho y puesto en este mismo fotograma.
func _espera_parche() -> void:
	if _build_task == -1:
		return
	while not WorkerThreadPool.is_task_completed(_build_task):
		OS.delay_usec(300)
	_recoger_construccion()
	_avanza_morph()


# Rodaje: la siembra y el pasto que tocan aqui, plantados ya. Puede hacer
# falta mas de una vuelta: un lote calculado sobre la malla de antes se repite.
func _espera_siembras(dir: Vector3, altitude: float) -> void:
	for _vuelta in range(3):
		var hubo := false
		if _sembrado_task != -1:
			while not WorkerThreadPool.is_task_completed(_sembrado_task):
				OS.delay_usec(300)
			_recoger_sembrado()
			hubo = true
		if _pasto_task != -1:
			while not WorkerThreadPool.is_task_completed(_pasto_task):
				OS.delay_usec(300)
			_recoger_pasto()
			hubo = true
		_vacia_cola_siembra(1000)
		_actualiza_sembrado(dir, altitude)
		_actualiza_pasto(dir, altitude)
		if not hubo and _sembrado_task == -1 and _pasto_task == -1:
			return


# El estado del mar cambia con el reloj (OlasMar.viento): el parche, las
# rejillas de oceano y la esfera lejana lo leen del mismo sitio que la nave
# que flota, o la nave subiria y bajaria con otras olas.
#
# El parche y las rejillas cuentan las olas desde un origen junto a la camara
# (OlasMar.origen): en un planeta grande, con float32, el agua se quedaba quieta.
func _actualiza_mar(viewer_local: Vector3 = Vector3.ZERO) -> void:
	OlasMar.aplica(_material, terrain_seed, planet_radius, -1.0, OlasMar.origen(viewer_local))
	if is_instance_valid(far_sphere):
		OlasMar.aplica(far_sphere.material_override as ShaderMaterial, terrain_seed, planet_radius)


# Color de la calima del planeta. Lo mueve el ambiente del bioma: el
# aire de un desierto no es del mismo color que el de un casquete polar.
#
# Se aplica a las DOS capas -parche cercano y esfera lejana- porque son
# dos materiales distintos con el mismo shader. Tiñendo solo una, el
# relevo entre ambas se vuelve visible como una linea de color.
# Distancia de la calima (haze_distance) en el parche y en la esfera lejana:
# la acortan los episodios de clima (AmbientePlaneta.bruma_distancia).
#
# Se escala tambien haze_distance_high en la misma proporcion: el shader
# mezcla las dos segun la altura de la camara, que mide desde el radio
# NOMINAL. En un planeta grande el mar y las colinas ya suman cientos de
# metros, la mezcla se iba a la distancia alta y acortar solo la baja no
# cambiaba nada (medido: 2160 m frente a 2530 con una tormenta a 121).
const BRUMA_BASE := 600.0
const BRUMA_ALTA := 9000.0

# altura_capa: haze_scale_height. Una tormenta de polvo levanta el polvo
# cientos de metros; con la capa de siempre (180 m) la calima no llegaba a
# las mesetas de la sabana y solo se teñian los arboles.
func set_bruma(distancia: float, altura_capa: float = 180.0) -> void:
	var alta := BRUMA_ALTA * distancia / BRUMA_BASE
	var mats: Array = [_material]
	if is_instance_valid(far_sphere):
		mats.append(far_sphere.material_override)
	for m in mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("haze_distance", distancia)
			(m as ShaderMaterial).set_shader_parameter("haze_distance_high", alta)
			(m as ShaderMaterial).set_shader_parameter("haze_scale_height", altura_capa)


func set_calima(c: Color) -> void:
	if _material:
		_material.set_shader_parameter("haze_color", c)
	if is_instance_valid(far_sphere):
		var mat := far_sphere.material_override as ShaderMaterial
		if mat:
			mat.set_shader_parameter("haze_color", c)


# Celda de la malla de la esfera lejana (la que usa su shader para el relieve).
func _celda_esfera() -> float:
	if not is_instance_valid(far_sphere):
		return 0.0
	var mat := far_sphere.material_override as ShaderMaterial
	if mat == null:
		return 0.0
	var valor = mat.get_shader_parameter("mesh_cell_size")
	return float(valor) if valor != null else 0.0


func _set_far_sphere_sink(sink: float) -> void:
	if not is_instance_valid(far_sphere):
		return
	far_sphere.visible = true
	var mat := far_sphere.material_override as ShaderMaterial
	if mat:
		mat.set_shader_parameter("radius_bias", sink)


# Donde esta el parche, la esfera lejana no se pinta (planet_biomes,
# `parche_medio`). Hundirla FAR_SPHERE_SINK no basta en un canon: su malla
# basta rellena las gargantas hacia la media y queda decenas de metros por
# encima del suelo exacto, cruzando el cielo y la nave posada
# (tests/asiento_real.gd). Se deja celda y media en el borde para que no se
# abra rendija entre las dos.
func _recorta_esfera(activo: bool) -> void:
	if not is_instance_valid(far_sphere):
		return
	var mat := far_sphere.material_override as ShaderMaterial
	if mat == null:
		return
	if not activo:
		mat.set_shader_parameter("parche_medio", 0.0)
		return
	var c := _patch_center
	var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(c).normalized()
	var medio := (_patch_half_size - 1.5 * _job_cell_size) / planet_radius
	mat.set_shader_parameter("parche_centro", c)
	mat.set_shader_parameter("parche_t", t)
	mat.set_shader_parameter("parche_b", c.cross(t))
	mat.set_shader_parameter("parche_medio", maxf(medio, 0.0))


# Los hoyos de la esfera lejana bajo los hangares: solo los de ciudades
# que el parche actual tapa ENTERAS. Un hoyo fuera del parche se veria
# como un crater de 120 de hondo alrededor de la ciudad.
func _actualiza_hoyos() -> void:
	if not is_instance_valid(far_sphere):
		return
	var mat := far_sphere.material_override as ShaderMaterial
	if mat == null:
		return
	var valor = mat.get_shader_parameter("mesh_cell_size")
	var celda: float = float(valor) if valor != null else 344.0
	if celda <= 0.0:
		celda = 344.0
	_hoyo_r0 = HOYO_HANGAR + celda * 1.5
	_hoyo_r1 = _hoyo_r0 + celda * 0.5
	var dirs := PackedVector3Array()
	if _has_patch:
		for k in range(_reb_dir.size()):
			if dirs.size() >= 8:
				break
			var d: float = _reb_dir[k].distance_to(_patch_center) * planet_radius
			if d + _hoyo_r1 < _patch_half_size:
				dirs.append(_reb_dir[k])
	mat.set_shader_parameter("hollow_count", dirs.size())
	if dirs.size() > 0:
		mat.set_shader_parameter("hollow_dirs", dirs)
	mat.set_shader_parameter("hollow_depth", HOYO_ESFERA)
	mat.set_shader_parameter("hollow_r0", _hoyo_r0)
	mat.set_shader_parameter("hollow_r1", _hoyo_r1)


# ------------------------------------------------------------
#  Construccion en segundo plano
# ------------------------------------------------------------

func _lanzar_construccion(center_dir: Vector3, half_size: float) -> void:
	_job_center = center_dir
	_job_half_size = half_size
	# Lo plantado se apoya en la malla vieja. La tarea calcula tambien la
	# altura del suelo NUEVO bajo cada instancia, y ambas cosas cambian en el
	# mismo fotograma: sin esto, medio segundo de arboles flotando o
	# enterrados cada vez que el parche se rehacia (hasta 2 m al subir).
	# La foto de lo plantado se pasa tal cual (copia superficial): las
	# direcciones, los radios nuevos y hasta el buffer ya reproyectado los
	# calcula el hilo (antes, un diccionario de miles de claves aqui mismo).
	_job_actual = _actual.duplicate()
	_job_reproy_r = {}
	_job_reproy_listo = {}
	# Tamaño de celda en unidades de mundo: decide cuanto relieve fino
	# puede representar esta malla sin producir normales ruidosas.
	_job_cell_size = (half_size * 2.0) / float(RESOLUTION - 1)
	# En un planeta grande el parche llega al horizonte con celdas de ~28 m a
	# ras de suelo (en uno de 7 km son ~6), y con esa celda el nivel de detalle
	# rellena calas y hondonadas: la malla quedaba hasta 19 m por ENCIMA del
	# suelo del servidor junto al agua (la lamina es plana y se vuela pegado a
	# ella) y la nave y la camara atravesaban lo que se veia. Junto a la nave
	# los vertices van casi exactos (la celda con que la cresta ya es la de la
	# colision); el detalle grueso solo hacia el borde. SIN_CELDA_CERCA=1 compara.
	_job_celda_esfera = 0.0 if _sin_borde_esfera else _celda_esfera()
	_job_borde_desde = clampf(BORDE_HASTA - BORDE_METROS / maxf(half_size, 1.0), 0.45, 0.8)
	if BORDE_DESDE >= 0.0:
		_job_borde_desde = BORDE_DESDE
	var esf_malla = far_sphere.mesh if is_instance_valid(far_sphere) else null
	if esf_malla is SphereMesh:
		_job_esf_seg = (esf_malla as SphereMesh).radial_segments
		_job_esf_anillos = (esf_malla as SphereMesh).rings
		var mat_esf := far_sphere.material_override as ShaderMaterial
		var eps_esf = mat_esf.get_shader_parameter("normal_eps") if mat_esf else null
		_job_esf_eps = float(eps_esf) if eps_esf != null else 90.0
	else:
		_job_celda_esfera = 0.0
	_job_celda_cerca = _job_cell_size
	if planet_radius > PatchTerrain.RELIEVE_RADIO and not _sin_celda_cerca and _parche_k <= 0.001:
		_job_celda_cerca = minf(_job_cell_size, PatchTerrain.CRESTA_CELDA_EXACTA)
	# Solo las ciudades que caen dentro del parche. Con cuatro por planeta
	# no es un ahorro grande, pero deja el bucle del hilo vacio en la
	# inmensa mayoria de los parches, que es donde se paga.
	_job_reb_dir = PackedVector3Array()
	_job_reb_tope = PackedFloat32Array()
	_job_reb_r0 = PackedFloat32Array()
	_job_reb_r1 = PackedFloat32Array()
	for k in range(_reb_dir.size()):
		var d: float = _reb_dir[k].distance_to(center_dir) * planet_radius
		if d > half_size * 1.5 + _reb_r1[k]:
			continue
		_job_reb_dir.append(_reb_dir[k])
		_job_reb_tope.append(_reb_tope[k])
		_job_reb_r0.append(_reb_r0[k])
		_job_reb_r1.append(_reb_r1[k])
	_job_niv_dir = PackedVector3Array()
	_job_niv_cota = PackedFloat32Array()
	_job_niv_r0 = PackedFloat32Array()
	_job_niv_r1 = PackedFloat32Array()
	for k in range(_niv_dir.size()):
		if _niv_dir[k].distance_to(center_dir) * planet_radius > half_size * 1.5 + _niv_r1[k]:
			continue
		_job_niv_dir.append(_niv_dir[k])
		_job_niv_cota.append(_niv_cota[k])
		_job_niv_r0.append(_niv_r0[k])
		_job_niv_r1.append(_niv_r1[k])
	# Lo que se ve ahora, para la transicion (ver MORPH_S): el parche (los arrays
	# empaquetados se copian al escribirse, el hilo lee siempre estos) o la esfera.
	_job_con_morph = not _sin_morph and not _proximo_sin_morph
	_proximo_sin_morph = false
	_job_v_hay = _has_patch and not _malla_base.is_empty() and _malla_verts.size() > 0
	_job_v_verts = _malla_verts
	_job_v_normals = _malla_normals
	_job_v_base = _malla_base
	_job_v_esfera = esf_malla is SphereMesh and _job_celda_esfera > 0.0
	_job_v_sink = (FAR_SPHERE_SINK if _job_celda_esfera <= 0.0 else FAR_SPHERE_SINK_BORDE) if _has_patch else 0.0
	_build_task = WorkerThreadPool.add_task(_calcular_en_hilo, true,
		"Parche de superficie planetaria")


func _recoger_construccion() -> void:
	if _build_task == -1:
		return
	if not WorkerThreadPool.is_task_completed(_build_task):
		return

	# Ademas de liberar la tarea, esto sincroniza: garantiza que las
	# escrituras del hilo son visibles aqui.
	WorkerThreadPool.wait_for_task_completion(_build_task)
	_build_task = -1
	# Lo que quede en la cola va sobre la malla vieja: entero antes de reproyectar.
	_vacia_cola_siembra(1000)

	if _job_verts.size() != RESOLUTION * RESOLUTION:
		return

	var u := Time.get_ticks_usec()
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _job_verts
	arrays[Mesh.ARRAY_NORMAL] = _job_normals
	arrays[Mesh.ARRAY_INDEX] = _indices
	var con_morph := _job_con_morph and _job_morph.size() == RESOLUTION * RESOLUTION * 4
	var formato := 0
	if con_morph:
		arrays[Mesh.ARRAY_CUSTOM0] = _job_morph
		formato = Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT

	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, formato)
	_mesh_instance.mesh = mesh
	u = _mide("parche_malla", u)
	# Copia propia de los vertices de la malla que se dibuja, para las
	# siembras. Pedirselos a la malla (surface_get_arrays) los copia entero
	# desde el servidor de render: 25-45 ms en el hilo principal cada vez que
	# se sembraba, o sea un tiron cada 50 m de vuelo y cada 7 m de pasto.
	_malla_verts = _job_verts
	_malla_normals = _job_normals

	_patch_center = _job_center
	_patch_half_size = _job_half_size
	_malla_base = [_job_center, _job_tangent, _job_bitangent, _job_half_angle, _job_step, _job_k]
	_malla_morph = _job_morph if con_morph else PackedFloat32Array()
	_job_morph = PackedFloat32Array()
	_morph = 0.0 if con_morph else 1.0
	_morph_t0 = _reloj()
	_material.set_shader_parameter("morph", _morph)

	_material.set_shader_parameter("mesh_cell_size", _job_cell_size)
	_material.set_shader_parameter("celda_cerca",
		_job_celda_cerca if _job_celda_cerca < _job_cell_size else 0.0)
	_material.set_shader_parameter("cerca_centro", _job_center)
	_material.set_shader_parameter("cerca_t", _job_tangent)
	_material.set_shader_parameter("cerca_b", _job_bitangent)
	_material.set_shader_parameter("cerca_medio", _job_half_angle)
	_material.set_shader_parameter("parche_k", _job_k)
	_material.set_shader_parameter("borde_celda_esfera", _job_celda_esfera)
	_material.set_shader_parameter("borde_desde", _job_borde_desde)
	_material.set_shader_parameter("borde_hasta", BORDE_HASTA)
	_material.set_shader_parameter("sin_costa_malla", OS.get_environment("SIN_COSTA_MALLA") == "1")
	_material.set_shader_parameter("parche_fondo", not _sin_fondo)
	_material.set_shader_parameter("oceano_exacto", OS.get_environment("OCEANO_EXACTO") == "1")
	_material.set_shader_parameter("normal_eps", maxf(1.0, _job_cell_size * 0.75))
	_material.set_shader_parameter("grain_scale",
		clampf(400000.0 / _job_half_size, 300.0, 6000.0))

	_has_patch = true
	_recorta_esfera(true)
	_actualiza_hoyos()
	u = _mide("parche_esfera", u)
	# El proximo lote se calculara ya sobre ESTA malla.
	_sem_sucio = true
	_reproy_pendiente = true
	if _morph >= 0.5:
		_pasa_a_malla_nueva()


# Lo plantado y los impostores, a la malla nueva (a mitad de la transicion).
func _pasa_a_malla_nueva() -> void:
	_reproy_pendiente = false
	var u := Time.get_ticks_usec()
	_reproyecta()
	u = _mide("parche_reproyecta", u)
	if _job_img_parche != null:
		_img_parche = _job_img_parche
		_img_parche_base = [_job_center, _job_tangent, _job_bitangent, _job_half_angle, _job_step]
		if _impostores:
			_impostores.set_parche(_img_parche, _job_center, _job_tangent, _job_bitangent,
				_job_half_angle, _job_step, RESOLUTION, _parche_k)
	_mide("parche_impostores", u)


# ------------------------------------------------------------
#  Sembrado alrededor de la camara (ver SEMBRADO_RADIO)
# ------------------------------------------------------------

# Los MultiMesh de arboles, con el color de bosque del propio planeta. Se
# preparan al primer sembrado y no en setup(): quien aplica la paleta del
# planeta puede hacerlo despues de setup() (el banco de fotos lo hace), y
# leida alli `flora` todavia no existia. Solo si el planeta tiene flora
# (los volcanicos y el cañon no).
# Material de vegetacion con viento (shaders/vegetacion_viento.gdshader).
func _material_viento(amplitud: float, velocidad: float, normal_arriba: bool) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/vegetacion_viento.gdshader")
	m.set_shader_parameter("amplitud", amplitud)
	m.set_shader_parameter("velocidad", velocidad)
	m.set_shader_parameter("normal_arriba", normal_arriba)
	# SIN_BRUMA_SEMBRADO=1: sin la bruma del terreno, para comparar.
	m.set_shader_parameter("con_bruma", OS.get_environment("SIN_BRUMA_SEMBRADO") != "1")
	_mats_sembrado.append(m)
	return m


# Reloj de los fundidos de entrada (segundos) y velocidad de la camara.
static func _reloj() -> float:
	if rodaje:
		return reloj_rodaje
	return float(Time.get_ticks_msec()) / 1000.0


func _actualiza_reloj(dir: Vector3) -> void:
	var t := _reloj()
	if _ultima_dir != Vector3.ZERO and t > _ultimo_t:
		var v := _ultima_dir.distance_to(dir) * planet_radius / (t - _ultimo_t)
		# Suavizada: un tiron de un fotograma no debe mover el fundido.
		_vel_camara = lerpf(_vel_camara, minf(v, 400.0), clampf((t - _ultimo_t) * 2.0, 0.0, 1.0))
	_ultima_dir = dir
	_ultimo_t = t
	# El fundido por distancia deja margen para lo que se avanza mientras se
	# calcula el lote siguiente: el borde real del lote nunca queda a la vista.
	# Lo que se avanza mientras se calcula el lote siguiente: la velocidad por
	# lo que tarda DE VERDAD la siembra (arb_ms, medido), no por un tiempo
	# supuesto. Con 0,9 s fijos, al encarecerse el terreno (relieve v2, 1,2 s
	# por lote a ras de suelo) el borde real del lote asomaba volando rasante.
	# Con la siembra en paralelo (~0,1-0,2 s) el suelo de 0,9 s fijos tiraba
	# el fundido a ~130 m volando bajo: los arboles nacian a la vista. Queda
	# un minimo por los fotogramas que tarda en volcarse el lote.
	var t_lote := maxf(0.3, arb_ms / 1000.0 * 1.3 + 0.15)
	var margen := clampf(SEMBRADO_REHACER + _vel_camara * t_lote, 60.0, 300.0)
	var objetivo := maxf(_radio_lote - margen, 40.0)
	# Sin saltos: el radio util cambia de golpe con cada lote, y llevado tal
	# cual al fundido encendia o apagaba de un fotograma a otro todo lo que
	# quedaba entre el radio viejo y el nuevo.
	var dt := clampf(t - _t_fundido, 0.0, 0.2)
	_t_fundido = t
	_fade_fin = objetivo if _fade_fin <= 0.0 else move_toward(_fade_fin, objetivo, 90.0 * dt)
	var fin := _fade_fin
	# La bruma del sembrado es la del terreno (vegetacion_viento, con_bruma).
	var bruma := {}
	if _material:
		for p in BRUMA_DEL_TERRENO:
			var v = _material.get_shader_parameter(p)
			if v != null:
				bruma[p] = v
	var r_mar := planet_radius + PatchTerrain.MIN_HEIGHT + sea_level * PatchTerrain.amplitud(planet_radius)
	for m in _mats_sembrado:
		m.set_shader_parameter("ahora", t)
		m.set_shader_parameter("planet_radius", planet_radius)
		m.set_shader_parameter("r_mar", r_mar)
		for p in bruma:
			m.set_shader_parameter(p, bruma[p])
		if m == (_mm_pasto.material_override if _mm_pasto else null):
			continue
		m.set_shader_parameter("fade_fin", fin)
		m.set_shader_parameter("fade_ini", fin * 0.72)


# La vegetacion de un planeta se prepara POR PASOS: la base (pinos, pasto,
# flores), luego una especie de la coleccion por llamada, luego los
# impostores y la flora de las comarcas. _prepara_poco_a_poco da unos pasos
# por fotograma al acercarse (PREPARA_ALTURA); _prepara_arboles termina de
# golpe lo que falte cuando ya hace falta. Antes todo caia en el fotograma
# en que se cruzaban los 2600 m de altura al bajar.
const PREPARA_ALTURA := 12000.0
const PREPARA_MS := 2.0
var _prep_pasos: Array = []
var _prep_empezada := false
var _prep_hecha := false
var _prep_ctx: Dictionary = {}
# Peor tiempo de cada paso de la preparacion (bancos).
var perfil_pasos: Dictionary = {}
var traza_pasos: PackedStringArray = PackedStringArray()


func _prepara_arboles() -> bool:
	if not _prep_hecha:
		_empieza_preparacion()
		while not _prep_pasos.is_empty():
			if (_prep_pasos[0] as Callable).call(true):
				_prep_pasos.pop_front()
		_prep_hecha = true
	return _mm_pino != null


func _prepara_poco_a_poco() -> void:
	if _prep_hecha:
		return
	_empieza_preparacion()
	var u0 := Time.get_ticks_usec()
	while not _prep_pasos.is_empty():
		var paso: Callable = _prep_pasos[0]
		var u_p := Time.get_ticks_usec()
		var hecho: bool = paso.call(false)
		var ms_p := float(Time.get_ticks_usec() - u_p) / 1000.0
		if OS.get_environment("TRAZA_PASOS") == "1":
			traza_pasos.append("%s %s %.1f" % [paso.get_method(), _prep_ctx.get("i", "-"), ms_p])
		if ms_p > float(perfil_pasos.get(paso.get_method(), 0.0)):
			perfil_pasos[paso.get_method()] = ms_p
		if not hecho:
			break
		_prep_pasos.pop_front()
		if Time.get_ticks_usec() - u0 > int(PREPARA_MS * 1000.0):
			break
	if _prep_pasos.is_empty():
		_prep_hecha = true


func _empieza_preparacion() -> void:
	if _prep_empezada:
		return
	_prep_empezada = true
	var flora_p = _material.get_shader_parameter("flora")
	_arb_flora = float(flora_p) if flora_p != null else 0.0
	if _arb_flora <= 0.0 or PatchTerrain.forma(terrain_seed) == PatchTerrain.FORMA_CANON:
		return
	var copa_p = _material.get_shader_parameter("forest_color")
	var copa: Color = copa_p if copa_p != null else Color(0.085, 0.13, 0.06)
	# El color de la mancha de bosque es el de las copas VISTAS DE LEJOS, con
	# sus huecos de sombra: cada copa por separado es algo mas clara.
	copa = copa * 1.35
	_prep_ctx = {"copa": copa}
	if OS.get_environment("SIN_ESTILIZADOS") != "1":
		VegMallas.precarga_estilizadas()
		if ResourceLoader.load_threaded_get_status(VegMallas.HOJAS_TEX) == ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			ResourceLoader.load_threaded_request(VegMallas.HOJAS_TEX)
	_prep_pasos = [_paso_base, _paso_especies, _paso_impostores, _paso_nodos_impostores,
		_paso_hornea_impostores, _paso_comarcas]


func _paso_impostores(_forzar: bool) -> bool:
	_crea_impostores()
	return true


func _paso_nodos_impostores(forzar: bool) -> bool:
	if _impostores == null:
		return true
	while not _impostores.crea_nodo():
		if not forzar:
			return false
	return true


func _paso_hornea_impostores(_forzar: bool) -> bool:
	if _impostores != null and _prep_ctx.has("imp_especies"):
		_impostores.hornea(_prep_ctx["imp_especies"])
	return true


func _paso_base(_forzar: bool) -> bool:
	var copa: Color = _prep_ctx["copa"]
	_mm_pino = _crea_multimesh(VegMallas.malla_pino(copa), true)
	_mm_pino.name = "Pinos"
	_mm_frondoso = _crea_multimesh(VegMallas.malla_frondoso(copa * Color(1.12, 1.08, 0.95)), true)
	_mm_frondoso.name = "Frondosos"
	# Con viento: las copas se mecen, los troncos no.
	_mm_pino.material_override = _material_viento(0.018, 1.0, false)
	_mm_frondoso.material_override = _material_viento(0.022, 0.9, false)
	# Pasto, con el mismo criterio de flora que los arboles.
	_mm_pasto = _crea_multimesh(VegMallas.malla_pasto(), true)
	_mm_pasto.name = "Pasto"
	var m_pasto := _material_viento(0.16, 1.7, true)
	m_pasto.set_shader_parameter("rugosidad", 0.85)
	# Se aparta al paso del piloto y bajo la nave (set_pisadores).
	m_pasto.set_shader_parameter("pisable", true)
	m_pasto.set_shader_parameter("fade_ini", PASTO_RADIO * 0.62)
	m_pasto.set_shader_parameter("fade_fin", PASTO_RADIO * 0.84)
	_mm_pasto.material_override = m_pasto
	# Matas de medio metro: su sombra no se veria y cuesta como todo lo demas.
	_mm_pasto.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm_pasto)
	_mm_flores = _crea_multimesh(VegMallas.malla_flores(), true)
	_mm_flores.name = "Flores"
	# El MISMO material que el pasto: mismo viento, mismos fundidos.
	_mm_flores.material_override = m_pasto
	_mm_flores.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_mm_flores)
	var llano_p = _material.get_shader_parameter("lowland_color")
	var seco_p = _material.get_shader_parameter("steppe_color")
	_pas_llano = llano_p if llano_p != null else _col_llano
	_pas_seco = seco_p if seco_p != null else _col_estepa
	add_child(_mm_pino)
	add_child(_mm_frondoso)
	return true


func _paso_comarcas(_forzar: bool) -> bool:
	if biomas_extra:
		var mallas := {"baobab": VegMallas.malla_baobab(), "acacia": VegMallas.malla_acacia(),
			"sauce": VegMallas.malla_sauce(), "seta": VegMallas.malla_seta(),
			"cactus": VegMallas.malla_cactus(),
			"piruleta": VegMallas.malla_piruleta(Color(0.20, 0.44, 0.13))}
		for clase in mallas:
			var mi := _crea_multimesh(mallas[clase], true)
			mi.name = "BX_" + str(clase)
			# El sauce lleva cintas largas que se mecen; el resto, como los arboles.
			var m_bx := _material_viento(0.05 if clase == "sauce" else 0.015, 0.8, false)
			mi.material_override = m_bx
			# Bioluminiscencia: motas de las setas y puntas de los sauces, de noche.
			var sol_bx = _material.get_shader_parameter("sun_direction")
			if sol_bx != null:
				m_bx.set_shader_parameter("to_sol", -(sol_bx as Vector3).normalized())
			if clase == "seta":
				m_bx.set_shader_parameter("brillo_color", Color(1.0, 0.45, 0.12))
				m_bx.set_shader_parameter("brillo_noche", 3.2)
				m_bx.set_shader_parameter("brillo_dia", 0.08)
			elif clase == "sauce":
				m_bx.set_shader_parameter("brillo_color", Color(0.35, 1.0, 0.80))
				m_bx.set_shader_parameter("brillo_noche", 1.8)
			add_child(mi)
			_mm_bx[clase] = mi
		var matas := {"girasol": VegMallas.malla_girasol(), "junco": VegMallas.malla_junco()}
		for clase in matas:
			var mi := _crea_multimesh(matas[clase], true)
			mi.name = "BX_" + str(clase)
			# El mismo material que el pasto: mismo viento, mismos fundidos.
			mi.material_override = _mm_pasto.material_override
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_mm_bx[clase] = mi
	return true


# ------------------------------------------------------------
#  Arboles lejanos (ImpostoresArboles.gd)
# ------------------------------------------------------------

func _crea_impostores() -> void:
	if not _usa_impostores or _impostores != null:
		return
	var especies: Array = []
	for clase in _clases_especie:
		var tipo := ""
		for t in _especies:
			if (_especies[t] as Array).has(clase):
				tipo = t
		var esp := {"malla": (_mm_bx[clase] as MultiMeshInstance3D).multimesh.mesh, "tipo": tipo}
		if _hojas_estil != null:
			esp["hojas"] = _hojas_estil
		especies.append(esp)
	if especies.is_empty():
		# Sin la coleccion: los pinos y frondosos de codigo.
		especies = [{"malla": _mm_pino.multimesh.mesh, "tipo": "pino"},
			{"malla": _mm_frondoso.multimesh.mesh, "tipo": "fron"}]
	_impostores = Impostores.new()
	_impostores.name = "ArbolesLejanos"
	add_child(_impostores)
	var r_mar := planet_radius + PatchTerrain.MIN_HEIGHT 		+ sea_level * PatchTerrain.amplitud(planet_radius)
	_impostores.configura(planet_radius, terrain_seed, r_mar, _escala_bioma(), _arb_flora,
		biomas_extra, _material)
	_vedas_impostores()
	if _img_parche != null:
		_impostores.set_parche(_img_parche, _img_parche_base[0], _img_parche_base[1],
			_img_parche_base[2], _img_parche_base[3], _img_parche_base[4], RESOLUTION, _parche_k)
	_impostores.set_densidad(Ajustes.f("arboles_densidad", DENSIDAD_ARBOL))
	_prep_ctx["imp_especies"] = especies


func _vedas_impostores() -> void:
	if _impostores == null:
		return
	var lista: Array = []
	for k in range(_reb_dir.size()):
		lista.append([_reb_dir[k], _reb_r1[k]])
	for k in range(_veda_dir.size()):
		lista.append([_veda_dir[k], _veda_r1[k]])
	for k in range(_veda_casa_dir.size()):
		lista.append([_veda_casa_dir[k], _veda_casa_r1[k]])
	_impostores.set_vedas(lista)
	_impostores.set_corredor(_corredor_poli)


func _actualiza_impostores(viewer_local: Vector3, dir: Vector3, altitude: float) -> void:
	if not _usa_impostores or not _has_patch:
		return
	# Por encima de la siembra cercana tambien: los arboles se preparan aunque
	# no se llegue a bajar de SEMBRADO_ALTURA_MAX.
	if _mm_pino == null and not _sin_flora:
		_sin_flora = not _prepara_arboles()
	if _impostores == null:
		return
	var cam := viewer_local
	var vp := get_viewport()
	var c3d := vp.get_camera_3d() if vp else null
	if c3d and is_inside_tree():
		cam = to_local(c3d.global_position)
	# Relevo con los arboles de verdad: el tramo en el que ellos se van. El
	# hueco se abre (y se cierra) en FUNDIDO s, lo mismo que tardan ellos en
	# entrar por edad: antes, al llegar el primer lote, el anillo interior de
	# carteles se cortaba en un fotograma.
	var hay_cercanos := _sem_centro != Vector3.ZERO and _fade_fin > 0.0
	var t_rel := _reloj()
	var dt_rel := clampf(t_rel - _t_relevo, 0.0, 0.2)
	_t_relevo = t_rel
	_relevo = move_toward(_relevo, 1.0 if hay_cercanos else 0.0, dt_rel / FUNDIDO)
	if hay_cercanos:
		_relevo_df = _fade_fin
	var df := _relevo_df if _relevo > 0.0 else 0.0
	var di := df * 0.72
	var alcance := _patch_half_size * 0.95 - _patch_center.distance_to(dir) * planet_radius
	# IMPOSTORES_SOLOS=1 (depuracion): sin los arboles de verdad y con los
	# lejanos hasta los pies, para compararlos de cerca con la misma luz.
	if OS.get_environment("IMPOSTORES_SOLOS") == "1":
		di = 0.0
		df = 0.0
		for c_arb in _clases_arbol():
			var inst_a := _instancia_de(c_arb)
			if inst_a:
				inst_a.visible = false
	_impostores.actualiza(cam, di, df, alcance, _material, maxf(altitude, 0.0), _relevo)


# Un MultiMesh por especie de la coleccion low-poly, con el follaje llevado
# al color de bosque del planeta. Dos materiales compartidos (coniferas y
# copa redonda): cada material se actualiza cada fotograma (_actualiza_reloj).
# Un paso: la primera llamada prepara materiales y la lista; cada una de las
# siguientes, UNA especie (con `forzar`, todas). true cuando ha terminado.
func _paso_especies(forzar: bool) -> bool:
	# SIN_COLECCION=1: los pinos y frondosos de siempre, para comparar.
	if OS.get_environment("SIN_COLECCION") == "1":
		return true
	if not _prep_ctx.has("lista"):
		var estil_pedido := OS.get_environment("SIN_ESTILIZADOS") != "1"
		# La carga del glb va en segundo plano: se espera sin bloquear.
		if estil_pedido and not forzar and (not VegMallas.estilizadas_cargadas()
				or ResourceLoader.load_threaded_get_status(VegMallas.HOJAS_TEX) == ResourceLoader.THREAD_LOAD_IN_PROGRESS):
			return false
		if not _prepara_lista_especies():
			return true
		if not forzar:
			return false   # la primera especie, en el fotograma siguiente
	var lista: Array = _prep_ctx["lista"]
	while int(_prep_ctx["i"]) < lista.size():
		_prepara_especie(lista[int(_prep_ctx["i"])])
		_prep_ctx["i"] = int(_prep_ctx["i"]) + 1
		if not forzar:
			break
	if int(_prep_ctx["i"]) < lista.size():
		return false
	_listas_lejos()
	return true


# Materiales y lista de especies; false si no hay coleccion.
func _prepara_lista_especies() -> bool:
	# Los de serie son los propios (blender/arboles_propios.py, ver
	# VegetacionMallas; ARBOLES=rei: los del paquete de Rei). SIN_ESTILIZADOS=1,
	# o sin su glb: la coleccion low-poly.
	var estil := OS.get_environment("SIN_ESTILIZADOS") != "1" and not VegMallas.mallas_estilizadas().is_empty()
	var mallas: Dictionary = VegMallas.mallas_estilizadas() if estil else VegMallas.mallas_arboles()
	if mallas.is_empty():
		return false
	var m_pino := _material_viento(0.018, 1.0, false)
	var m_fron := _material_viento(0.022, 0.9, false)
	# Los de la malla de sombra: el mismo viento y los mismos fundidos (la
	# sombra se mece y aparece con su arbol), sin recorte de hojas.
	var m_pino_s: ShaderMaterial = null
	var m_fron_s: ShaderMaterial = null
	if estil:
		m_pino_s = _material_viento(0.018, 1.0, false)
		m_fron_s = _material_viento(0.022, 0.9, false)
		if ResourceLoader.load_threaded_get_status(VegMallas.HOJAS_TEX) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
			_hojas_estil = ResourceLoader.load_threaded_get(VegMallas.HOJAS_TEX)
		else:
			_hojas_estil = load(VegMallas.HOJAS_TEX)
		for m in [m_pino, m_fron]:
			m.set_shader_parameter("usa_hojas", true)
			m.set_shader_parameter("textura_hojas", _hojas_estil)
	_prep_ctx["estil"] = estil
	_prep_ctx["mallas"] = mallas
	_prep_ctx["m"] = [m_pino, m_fron, m_pino_s, m_fron_s]
	_prep_ctx["lista"] = VegMallas.especies_estilizadas() if estil else VegMallas.ESPECIES_ARBOL
	_prep_ctx["i"] = 0
	return true


func _prepara_especie(e: Array) -> void:
	var copa: Color = _prep_ctx["copa"]
	var estil: bool = _prep_ctx["estil"]
	var mallas: Dictionary = _prep_ctx["mallas"]
	var m_pino: ShaderMaterial = _prep_ctx["m"][0]
	var m_fron: ShaderMaterial = _prep_ctx["m"][1]
	var m_pino_s: ShaderMaterial = _prep_ctx["m"][2]
	var m_fron_s: ShaderMaterial = _prep_ctx["m"][3]
	if true:
		var base: ArrayMesh = mallas.get(e[0])
		if base == null:
			return
		var clase: String = "esp_" + String(e[0]).trim_prefix("arbol_")
		var tipo: String = e[1]
		var malla := VegMallas.malla_estilizada(base, copa) if estil else VegMallas.malla_arbol(base, copa)
		var mi := _crea_multimesh(malla, true)
		mi.name = "Arbol_" + clase
		mi.material_override = m_pino if tipo == "pino" else m_fron
		add_child(mi)
		# Estilizados: las miles de hojas recortadas no dan sombra (era ~40 % del
		# coste extra); la da su malla "_sombra" (bloques macizos + tronco), en
		# un MultiMesh hijo que copia las instancias (_copia_sombra) y hereda
		# la visibilidad. ESTIL_SOMBRA=hojas: la sombra de antes, para comparar.
		if estil:
			var m_sombra: ArrayMesh = mallas.get(String(e[0]) + "_sombra")
			if m_sombra != null and OS.get_environment("ESTIL_SOMBRA") != "hojas":
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				# Doble cara como el resto aunque da igual (el material se
				# sustituye enseguida): la otra variante del material por defecto
				# compilaba su shader aqui, 20 ms en la primera especie.
				var sombra := _crea_multimesh(m_sombra, true)
				sombra.name = "Sombra"
				# _crea_multimesh lo deja oculto; aqui manda la visibilidad del padre.
				sombra.visible = true
				sombra.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
				sombra.material_override = m_pino_s if tipo == "pino" else m_fron_s
				mi.add_child(sombra)
				_sombras[mi] = sombra
		_mm_bx[clase] = mi
		if not _especies.has(tipo):
			_especies[tipo] = []
		_especies[tipo].append(clase)
		# Los arbustos van aparte: se siembran por su cuenta y no van a los
		# impostores lejanos (de lejos no se ven).
		if tipo == "arbusto":
			_clases_arbusto.append(clase)
		elif tipo == "comarca":
			_clases_comarca.append(clase)
		else:
			_clases_especie.append(clase)
		if estil:
			for c_arb in COMARCA_ESTIL:
				for trozo in COMARCA_ESTIL[c_arb]:
					if String(e[0]).contains(trozo):
						if not _comarca_especies.has(c_arb):
							_comarca_especies[c_arb] = []
						(_comarca_especies[c_arb] as Array).append(clase)
						break


# Un MultiMesh por roca de RockForm, todas con el mismo material: el de la
# roca de siempre (sin viento, con sus fundidos) mas el atlas de normales.
func _prepara_rocas_rf() -> void:
	if OS.get_environment("SIN_ROCKFORM") == "1" or not _clases_rf.is_empty():
		return
	var mallas: Dictionary = VegMallas.mallas_rocas_rf()
	if mallas.is_empty() or not ResourceLoader.exists(VegMallas.ROCAS_NORMAL):
		return
	var m_rf := _material_viento(0.0, 1.0, false)
	m_rf.set_shader_parameter("fade_por_tamano", _roca_fade_tamano)
	m_rf.set_shader_parameter("usa_normal", true)
	m_rf.set_shader_parameter("mapa_normal", load(VegMallas.ROCAS_NORMAL))
	for e in VegMallas.ROCAS_RF:
		var base: ArrayMesh = mallas.get(e[0])
		if base == null:
			continue
		var clase: String = "rf_" + String(e[0]).trim_suffix("_low")
		var mi := _crea_multimesh(base, true)
		mi.name = "Roca_" + clase
		mi.material_override = m_rf
		add_child(mi)
		_mm_bx[clase] = mi
		_clases_rf.append(clase)
		_familia_rf[clase] = e[1]


# Las clases de roca que se siembran: la de siempre y las de RockForm.
func _clases_roca() -> Array:
	return ["roca"] + _clases_rf


# Que roca de RockForm va en un sitio. Cantos en lo llano y lo verde; losas
# en las laderas y la nieve; bloques y picos en el desierto y los roquedos;
# columnas en roquedos empinados.
# `h` es un hash fijo del sitio (0..1): la misma piedra siempre.
func _elige_roca_rf(h: float, slope: float, w_desierto: float, w_roca: float, w_nieve: float) -> String:
	var peso := {"canto": 1.0, "losa": 0.35 + slope * 1.6 + w_nieve,
		"bloque": 0.15 + w_desierto * 0.9 + w_roca * 0.6,
		"pico": 0.05 + w_desierto * 0.8 + w_roca * 0.5,
		"columna": 0.05 + slope * 0.8 + w_roca * 0.7}
	var total := 0.0
	for c in _clases_rf:
		total += float(peso[_familia_rf[c]])
	var x := h * total
	for c in _clases_rf:
		x -= float(peso[_familia_rf[c]])
		if x <= 0.0:
			return c
	return _clases_rf[-1]


# Todas las clases que salen de la siembra grande de arboles.
func _clases_arbol() -> Array:
	return ["pino", "fron"] + BX_ARBOLES + _clases_especie + _clases_arbusto + _clases_comarca


# LO QUE ESQUIVA EL SPEEDER (Speeder.gd): radio que no se puede atravesar,
# en fraccion del ancho de la instancia. Pinos: el piso mas bajo del cono
# (0,27 del ancho, a 2 m del suelo: el speeder con su jinete no cabe
# debajo). Frondosos y especies: el tronco, con algo de margen (la copa
# empieza alta y se pasa por debajo). Roca: la roca entera (esfera de radio
# 1 escalada).
const OBSTACULO_RADIO := {"roca": 0.95, "pino": 0.27, "fron": 0.09, "baobab": 0.22, "acacia": 0.1,
	"sauce": 0.3, "seta": 0.25, "cactus": 0.2, "piruleta": 0.1}
const OBSTACULO_RADIO_ESPECIE := 0.14
# El radio DURO: lo que de verdad no se atraviesa (troncos y rocas). El de
# arriba es el preferido; en un bosque tan cerrado que no deja hueco, el
# speeder roza el follaje pero no pasa por un tronco.
const OBSTACULO_DURO := {"roca": 0.95, "pino": 0.045, "fron": 0.06, "baobab": 0.16, "cactus": 0.12, "seta": 0.1}
const OBSTACULO_DURO_ESPECIE := 0.06


## Arboles y rocas plantados a menos de `radio` de `centro` (coordenadas de
## este nodo, las del planeta), para que el speeder los rodee: una lista de
## [posicion, radio preferido, radio duro]. Lo que se esta desvaneciendo no cuenta.
## `que`: "" todo, "roca" solo las rocas, "arbol" solo los arboles.
func obstaculos_cerca(centro: Vector3, radio: float, que := "") -> Array:
	var out := []
	var r2 := radio * radio
	var clases: Array = []
	if que != "arbol":
		clases += _clases_roca()
	if que != "roca":
		clases += _clases_arbol()
	for clase in clases:
		if not _actual.has(clase):
			continue
		var c_obs: String = "roca" if _familia_rf.has(clase) else clase
		var k: float = OBSTACULO_RADIO.get(c_obs, OBSTACULO_RADIO_ESPECIE)
		var kd: float = OBSTACULO_DURO.get(c_obs, OBSTACULO_DURO_ESPECIE)
		# Un arbusto se prefiere rodear, pero se puede atravesar.
		if _clases_arbusto.has(clase):
			k = 0.35
			kd = 0.0
		var d: Dictionary = _actual[clase]
		var xfs: Array = d["xf"]
		var muere: Array = d["muere"]
		for i in xfs.size():
			if float(muere[i]) > 0.0:
				continue
			var xf: Transform3D = xfs[i]
			if xf.origin.distance_squared_to(centro) > r2:
				continue
			var ancho := xf.basis.x.length()
			out.append([xf.origin, ancho * k, ancho * kd])
	return out


static func _hundido(clase: String) -> float:
	if clase.begins_with("rf_"):
		return 0.0
	return float(HUNDIDO.get(clase, 0.35))


# Lo que pisa la hierba: posiciones del MUNDO con su radio en w, y su
# fuerza (> 1: el chorro de una nave, que la hace ondear). Lo llama
# ReaccionesSuelo cada fotograma; vale para el pasto, las flores, los
# girasoles y los juncos, que comparten material.
func set_pisadores(pos: PackedVector4Array, fuerzas: PackedFloat32Array) -> void:
	if _mm_pasto == null:
		return
	var m := _mm_pasto.material_override as ShaderMaterial
	if m == null:
		return
	var n := mini(pos.size(), 4)
	var p4 := PackedVector4Array()
	var f4 := PackedFloat32Array()
	p4.resize(4)
	f4.resize(4)
	for i in range(n):
		p4[i] = pos[i]
		f4[i] = fuerzas[i]
	m.set_shader_parameter("pisa_n", n)
	m.set_shader_parameter("pisa", p4)
	m.set_shader_parameter("pisa_f", f4)


func _actualiza_sembrado(dir: Vector3, altitude: float) -> void:
	if not _has_patch or _sembrado_task != -1 or _reproy_pendiente:
		return
	# Con un parche en obra, se espera: el lote saldria sobre la malla que
	# esta a punto de cambiar y se tiraria (ver _recoger_sembrado).
	if _build_task != -1 and altitude <= SEMBRADO_ALTURA_MAX:
		return
	if altitude > SEMBRADO_ALTURA_MAX:
		if _sem_centro != Vector3.ZERO:
			var todas: Array = [_mm_veg]
			for c_arb in _clases_roca() + _clases_arbol():
				todas.append(_instancia_de(c_arb))
			for inst in todas:
				if inst:
					inst.visible = false
			_sem_centro = Vector3.ZERO
			for clase in _clases_roca() + ["veg"] + _clases_arbol():
				_actual.erase(clase)
			_sem_cola.clear()
			_actual_version += 1
		return
	if _sem_centro != Vector3.ZERO and not _sem_sucio \
			and _sem_centro.distance_to(dir) * planet_radius < SEMBRADO_REHACER:
		return
	# El lote nuevo se mezcla con _actual: el anterior tiene que estar entero.
	if not _sem_cola.is_empty():
		return
	_prepara_arboles()
	_sem_malla = _mesh_instance.mesh
	_sem_verts = _malla_verts
	_sem_normals = _malla_normals
	_sem_patch_center = _patch_center
	_sem_patch_half = _patch_half_size
	_sem_dir = dir
	# Lo que abarca la malla del parche desde aqui, con algo de margen.
	_sem_radio = minf(SEMBRADO_RADIO,
		_patch_half_size * 0.95 - _patch_center.distance_to(dir) * planet_radius)
	var sol = _material.get_shader_parameter("sun_direction")
	_sem_to_sun = -(sol as Vector3).normalized() if sol != null else Vector3.UP
	_sem_reb_dir = _reb_dir.duplicate()
	_sem_reb_r1 = _reb_r1.duplicate()
	_sem_reb_dir.append_array(_veda_dir)
	_sem_reb_r1.append_array(_veda_r1)
	_sem_reb_dir.append_array(_veda_casa_dir)
	_sem_reb_r1.append_array(_veda_casa_r1)
	_sem_corredor = _corredor
	_sem_col_cliff = _col_cliff
	_sem_col_hielo = _col_hielo
	_sem_col_desierto = _col_desierto
	_sem_col_llano = _col_llano
	_sem_col_estepa = _col_estepa
	_sem_linea_nieve = _linea_nieve
	_sem_sucio = false
	_sem_prev = _actual.duplicate()
	_sembrado_task = WorkerThreadPool.add_task(_calcula_sembrado_cercano, true, "Sembrado cercano")


func _recoger_sembrado() -> void:
	if _sembrado_task == -1 or not WorkerThreadPool.is_task_completed(_sembrado_task):
		return
	# Con un parche en obra se espera a que llegue (y el lote, calculado
	# sobre la malla vieja, se repite): aplicarlo ahora obligaria a
	# reproyectarlo en el hilo principal al llegar el parche.
	if _build_task != -1:
		return
	WorkerThreadPool.wait_for_task_completion(_sembrado_task)
	_sembrado_task = -1
	_sem_prev = {}
	if _sem_malla != _mesh_instance.mesh:
		# Calculado sobre la malla anterior: lo plantado ya se reproyecto
		# sobre la nueva (_reproyecta) y este lote se repite sobre ella.
		_sem_sucio = true
		_sem_listo = {}
		return
	_sem_centro = _sem_dir
	# Si un tope corto la siembra antes del borde, el fundido se queda en
	# lo que de verdad se planto.
	_radio_lote = minf(_sem_radio, _sem_radio_tope)
	# A la cola: se vuelcan unas pocas especies por fotograma (_vacia_cola_siembra).
	# De golpe eran ~60 MultiMesh (y sus sombras) en un solo fotograma: un tiron
	# de ~50 ms cada ~0,3 s volando bajo (16/10/2026). VUELCO_DE_GOLPE=1 compara.
	for clase in _clases_roca() + ["veg"] + _clases_arbol():
		var inst := _instancia_de(clase)
		if inst == null or not _sem_listo.has(clase):
			continue
		_sem_cola.append([clase, inst, _sem_listo[clase]])
	_sem_listo = {}
	_vacia_cola_siembra(1000 if _vuelco_de_golpe else VUELCOS_POR_FOTOGRAMA)


func _vacia_cola_siembra(maximo: int) -> void:
	var k := 0
	while k < maximo and not _sem_cola.is_empty():
		var e: Array = _sem_cola.pop_front()
		var inst: MultiMeshInstance3D = e[1]
		if is_instance_valid(inst):
			_aplica(e[0], inst, e[2])
			inst.visible = inst.multimesh.instance_count > 0 and _has_patch
		k += 1


# Mezcla un lote con lo que ya habia plantado. Lo que ya estaba (misma clave
# de reticula) conserva su instante de nacimiento -sigue a la vista, sin
# parpadear-; lo nuevo nace en `t` y entra fundiendose; lo que ya no esta en
# el lote no se borra de golpe: se queda FUNDIDO segundos desvaneciendose.
# Pura: corre en los hilos de la siembra y del pasto, que reciben `prev` (lo
# plantado al lanzarse) y dejan hecho tambien el buffer del MultiMesh. En el
# hilo principal solo queda asignarlo (_aplica): mezclar y empaquetar ~13 000
# instancias en GDScript eran ~10-15 ms de tiron cada 50 m de vuelo.
static func _mezcla(prev: Dictionary, xfs: Array, cols: Array, claves: Array, t: float) -> Dictionary:
	var p_clave: Array = prev.get("clave", [])
	var p_xf: Array = prev.get("xf", [])
	var p_col: Array = prev.get("col", [])
	var p_nac: Array = prev.get("nac", [])
	var p_muere: Array = prev.get("muere", [])
	var idx_prev := {}
	for j in range(p_clave.size()):
		idx_prev[p_clave[j]] = j
	var n_xf := []
	var n_col := []
	var n_clave := []
	var n_nac := []
	var n_muere := []
	var en_lote := {}
	for i in range(xfs.size()):
		var k = claves[i]
		en_lote[k] = true
		var t0 := t
		if idx_prev.has(k):
			var jp: int = idx_prev[k]
			var m_prev: float = p_muere[jp]
			if m_prev <= 0.0:
				t0 = float(p_nac[jp])
			else:
				t0 = _renace(float(p_nac[jp]), m_prev, t)
		n_xf.append(xfs[i])
		n_col.append(cols[i])
		n_clave.append(k)
		n_nac.append(t0)
		n_muere.append(0.0)
	for j in range(p_clave.size()):
		var k = p_clave[j]
		if en_lote.has(k):
			continue
		var m0: float = p_muere[j]
		if m0 <= 0.0:
			m0 = t
		if t - m0 >= FUNDIDO:
			continue
		n_xf.append(p_xf[j])
		n_col.append(p_col[j])
		n_clave.append(k)
		n_nac.append(p_nac[j])
		n_muere.append(m0)
	var d := {"xf": n_xf, "col": n_col, "clave": n_clave, "nac": n_nac, "muere": n_muere}
	d["buf"] = _buffer_de(n_xf, n_col, n_nac, n_muere)
	return d


# Buffer de un MultiMesh TRANSFORM_3D + color + custom (20 floats por
# instancia): transformada 3x4 por filas, color, y nacimiento/muerte.
static func _buffer_de(xfs: Array, cols: Array, nac: Array, muere: Array) -> PackedFloat32Array:
	var n := xfs.size()
	var buf := PackedFloat32Array()
	buf.resize(n * 20)
	var o := 0
	for i in range(n):
		var xf: Transform3D = xfs[i]
		var bs := xf.basis
		var c: Color = cols[i]
		buf[o] = bs.x.x
		buf[o + 1] = bs.y.x
		buf[o + 2] = bs.z.x
		buf[o + 3] = xf.origin.x
		buf[o + 4] = bs.x.y
		buf[o + 5] = bs.y.y
		buf[o + 6] = bs.z.y
		buf[o + 7] = xf.origin.y
		buf[o + 8] = bs.x.z
		buf[o + 9] = bs.y.z
		buf[o + 10] = bs.z.z
		buf[o + 11] = xf.origin.z
		buf[o + 12] = c.r
		buf[o + 13] = c.g
		buf[o + 14] = c.b
		buf[o + 15] = c.a
		buf[o + 16] = nac[i]
		buf[o + 17] = muere[i]
		o += 20
	return buf


# Pone lo ya mezclado en su MultiMesh (y en el de su sombra) de una vez.
# `_actual` se sustituye por un diccionario NUEVO, nunca se modifica el que
# habia: los hilos de siembra pueden estar leyendo el viejo.
func _aplica(clase: String, inst: MultiMeshInstance3D, d: Dictionary) -> void:
	var buf: PackedFloat32Array = d["buf"]
	_actual[clase] = d
	_actual_version += 1
	var n := (d["xf"] as Array).size()
	var mm := inst.multimesh
	mm.instance_count = n
	if n > 0:
		mm.buffer = buf
	var s: MultiMeshInstance3D = _sombras.get(inst)
	if s != null:
		s.multimesh.instance_count = n
		if n > 0:
			s.multimesh.buffer = buf


# Mezcla y vuelca en el hilo principal (lo que no viene ya mezclado).
func _vuelca(clase: String, inst: MultiMeshInstance3D, xfs: Array, cols: Array, claves: Array) -> void:
	_aplica(clase, inst, _mezcla(_actual.get(clase, {}), xfs, cols, claves, _reloj()))


# Nacimiento para algo que se estaba desvaneciendo y vuelve a estar en el
# lote (un nodo de la reticula que roza la esfera sale en un lote y no en el
# siguiente): sigue desde la visibilidad que tenia, sin volver a cero. Con el
# fundido a ~400 m esos vaivenes quedan a la vista. Inversa de smoothstep:
# x = 0,5 - sin(asin(1 - 2v) / 3).
static func _renace(nac: float, muere: float, t: float) -> float:
	var entra := 1.0 if nac <= 0.0 else smoothstep(0.0, FUNDIDO, t - nac)
	var v := clampf(entra * (1.0 - smoothstep(0.0, FUNDIDO, t - muere)), 0.0, 1.0)
	return t - FUNDIDO * (0.5 - sin(asin(1.0 - 2.0 * v) / 3.0))


# Apoya lo plantado en la malla que se acaba de poner. La tarea del parche ya
# dejo hecho, para cada clase tal como estaba al lanzarla, las transformadas
# nuevas y su buffer (_job_reproy_listo); si la clase cambio mientras tanto
# (un lote de pasto, por ejemplo), se reproyecta aqui con los radios por
# clave que tambien calculo la tarea.
func _reproyecta() -> void:
	var verts: PackedVector3Array = _job_verts
	var normals: PackedVector3Array = _job_normals
	var c := _patch_center
	var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(c).normalized()
	var b := c.cross(t)
	var half_angle := _patch_half_size / planet_radius
	var step := (half_angle * 2.0) / float(RESOLUTION - 1)
	for clase in _actual.keys():
		var inst := _instancia_de(clase)
		if inst == null:
			continue
		var d: Dictionary = _actual[clase]
		var xfs: Array = d["xf"]
		if inst.multimesh.instance_count != xfs.size():
			continue
		var nd := d.duplicate()
		var listo: Dictionary = _job_reproy_listo.get(clase, {})
		if not listo.is_empty() and is_same(listo["src"], d):
			nd["xf"] = listo["xf"]
			nd["buf"] = listo["buf"]
		else:
			var radios: Dictionary = _job_reproy_r.get(clase, {})
			var claves: Array = d["clave"]
			var hundido: float = _hundido(clase)
			var n_xf := xfs.duplicate()
			for i in range(n_xf.size()):
				var xf: Transform3D = n_xf[i]
				var dir := xf.origin.normalized()
				var r: float = radios.get(claves[i], -1.0)
				if r <= 0.0:
					var m := _muestra_parche(dir, verts, normals, c, t, b, half_angle, step, _parche_k)
					if m.is_empty():
						continue
					r = m[0]
				xf.origin = dir * (r - hundido)
				n_xf[i] = xf
			nd["xf"] = n_xf
			nd["buf"] = _buffer_de(n_xf, d["col"], d["nac"], d["muere"])
		_aplica(clase, inst, nd)
	_job_reproy_listo = {}


func _instancia_de(clase: String) -> MultiMeshInstance3D:
	match clase:
		"roca": return _mm_roca
		"veg": return _mm_veg
		"pino": return _mm_pino
		"fron": return _mm_frondoso
		"pasto": return _mm_pasto
		"flor": return _mm_flores
	return _mm_bx.get(clase)


# ------------------------------------------------------------
#  Pasto (tarea aparte, ver PASTO_RADIO)
# ------------------------------------------------------------

func _actualiza_pasto(dir: Vector3, altitude: float) -> void:
	if not _has_patch or _pasto_task != -1 or _reproy_pendiente or not _prepara_arboles() or _mm_pasto == null:
		return
	if _build_task != -1 and altitude <= PASTO_ALTURA_MAX:
		return
	if altitude > PASTO_ALTURA_MAX:
		if _mm_pasto.visible:
			_mm_pasto.visible = false
			if _mm_flores: _mm_flores.visible = false
			for c_bx in BX_MATAS:
				if _mm_bx.has(c_bx):
					(_mm_bx[c_bx] as MultiMeshInstance3D).visible = false
				_actual.erase(c_bx)
			_pasto_centro = Vector3.ZERO
			_actual.erase("pasto")
			_actual.erase("flor")
			_actual_version += 1
		return
	if _pasto_centro != Vector3.ZERO \
			and _pasto_centro.distance_to(dir) * planet_radius < PASTO_REHACER:
		return
	# Velocidad de la camara (suavizada) desde la ultima vez que se miro.
	var t_ms := int(_reloj() * 1000.0)
	if _pasto_vel_t > 0 and t_ms > _pasto_vel_t:
		var v_ahora := _pasto_vel_dir.distance_to(dir) * planet_radius / (float(t_ms - _pasto_vel_t) / 1000.0)
		_pasto_vel = lerpf(_pasto_vel, v_ahora, 0.3)
	_pasto_vel_dir = dir
	_pasto_vel_t = t_ms
	if _pasto_vel > PASTO_VEL_MAX and _pasto_centro != Vector3.ZERO and not _pasto_sin_freno and not rodaje:
		return
	_pas_verts = _malla_verts
	_pas_normals = _malla_normals
	_pas_patch_center = _patch_center
	_pas_patch_half = _patch_half_size
	_pas_dir = dir
	var sol = _material.get_shader_parameter("sun_direction")
	_pas_to_sun = -(sol as Vector3).normalized() if sol != null else Vector3.UP
	_pas_reb_dir = _reb_dir.duplicate()
	_pas_reb_r1 = _reb_r1.duplicate()
	_pas_reb_dir.append_array(_veda_dir)
	_pas_reb_r1.append_array(_veda_r1)
	_pas_reb_dir.append_array(_veda_casa_dir)
	_pas_reb_r1.append_array(_veda_casa_r1)
	_pas_corredor = _corredor
	_pas_prev = _actual.duplicate()
	_pasto_task = WorkerThreadPool.add_task(_calcula_pasto, true, "Pasto cercano")


func _recoger_pasto() -> void:
	if _pasto_task == -1 or not WorkerThreadPool.is_task_completed(_pasto_task):
		return
	# Un lote que se aplicase con un parche en obra obligaria a reproyectarlo
	# en el hilo principal al llegar el parche (ver _reproyecta): se espera.
	if _build_task != -1:
		return
	WorkerThreadPool.wait_for_task_completion(_pasto_task)
	_pasto_task = -1
	if _pas_verts != _malla_verts:
		# Calculado sobre la malla anterior: se repite sobre la nueva.
		_pas_prev = {}
		_pas_listo = {}
		_pasto_centro = Vector3.ZERO
		return
	_pasto_centro = _pas_dir
	_pas_prev = {}
	var listo := _pas_listo
	_pas_listo = {}
	_aplica("pasto", _mm_pasto, listo["pasto"])
	_mm_pasto.visible = _mm_pasto.multimesh.instance_count > 0 and _has_patch
	if _mm_flores:
		_aplica("flor", _mm_flores, listo["flor"])
		_mm_flores.visible = _mm_flores.multimesh.instance_count > 0 and _has_patch
	for c_bx in BX_MATAS:
		if not _mm_bx.has(c_bx) or not listo.has(c_bx):
			continue
		var mi: MultiMeshInstance3D = _mm_bx[c_bx]
		_aplica(c_bx, mi, listo[c_bx])
		mi.visible = mi.multimesh.instance_count > 0 and _has_patch


# Altura y normal del parche que se dibuja en la direccion `dir`, por
# interpolacion de su rejilla. Vector4(r, nx, ny, nz); r < 0 si cae fuera.
# Posicion (fraccion del semiancho, en [-1, 1]) de la fila s de la rejilla, y su
# inversa. k = 0: rejilla uniforme. Ver PARCHE_K.
static func malla_g(s: float, k: float) -> float:
	return s if k <= 0.001 else sinh(k * s) / sinh(k)


static func malla_ginv(x: float, k: float) -> float:
	if k <= 0.001:
		return x
	var y := x * sinh(k)
	return log(y + sqrt(y * y + 1.0)) / k


# Cuanto mide la celda en s respecto de la media (derivada de malla_g).
static func malla_dg(s: float, k: float) -> float:
	return 1.0 if k <= 0.001 else k * cosh(k * s) / sinh(k)


static func _muestra_parche(dir: Vector3, verts: PackedVector3Array, normals: PackedVector3Array,
		c: Vector3, t: Vector3, b: Vector3, half_angle: float, step: float, k: float = 0.0) -> Array:
	var dd := dir.dot(c)
	if dd <= 0.0:
		return []
	var fi := (malla_ginv(dir.dot(t) / dd / half_angle, k) + 1.0) * half_angle / step
	var fj := (malla_ginv(dir.dot(b) / dd / half_angle, k) + 1.0) * half_angle / step
	# Vertices por lado, de la rejilla que se muestrea (cambia con el planeta).
	var res := int(round(2.0 * half_angle / step)) + 1
	if fi < 0.0 or fj < 0.0 or fi >= float(res - 1) or fj >= float(res - 1):
		return []
	var i0 := int(fi)
	var j0 := int(fj)
	var ai := fi - float(i0)
	var aj := fj - float(j0)
	var k00 := j0 * res + i0
	# La altura, sobre el MISMO triangulo que dibuja la GPU (_build_indices
	# parte cada celda por la diagonal (i+1,j)-(i,j+1)), no bilineal: con
	# celdas de 20 m, volando alto, la interpolacion bilineal se separaba del
	# triangulo dibujado mas de un metro en las laderas.
	var ra := verts[k00].length()
	var rb := verts[k00 + 1].length()
	var rc := verts[k00 + res].length()
	var r: float
	if ai + aj <= 1.0:
		r = ra + (rb - ra) * ai + (rc - ra) * aj
	else:
		var rd := verts[k00 + res + 1].length()
		r = rd + (rc - rd) * (1.0 - ai) + (rb - rd) * (1.0 - aj)
	var nrm := (normals[k00].lerp(normals[k00 + 1], ai)).lerp(
		normals[k00 + res].lerp(normals[k00 + res + 1], ai), aj).normalized()
	return [r, nrm]


func _calcula_pasto() -> void:
	_calcula_lote_pasto()
	var t := _reloj()
	var listo := {}
	listo["pasto"] = _mezcla(_pas_prev.get("pasto", {}), _pas_xf, _pas_col, _pas_claves, t)
	listo["flor"] = _mezcla(_pas_prev.get("flor", {}), _pas_flor_xf, _pas_flor_col, _pas_flor_claves, t)
	for c_bx in _pas_bx:
		var o: Array = _pas_bx[c_bx]
		listo[c_bx] = _mezcla(_pas_prev.get(c_bx, {}), o[0], o[1], o[2], t)
	_pas_listo = listo


func _calcula_lote_pasto() -> void:
	var xfs := []
	var cols := []
	var claves := []
	_pas_claves = claves
	var f_xfs := []
	var f_cols := []
	var f_claves := []
	var bx_out := {"girasol": [[], [], []], "junco": [[], [], []]}
	_pas_bx = bx_out
	_pas_flor_xf = f_xfs
	_pas_flor_col = f_cols
	_pas_flor_claves = f_claves
	var verts := _pas_verts
	var normals := _pas_normals
	if verts.size() != RESOLUTION * RESOLUTION:
		_pas_xf = xfs
		_pas_col = cols
		return
	var c := _pas_patch_center
	var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(c).normalized()
	var b := c.cross(t)
	var half_angle := _pas_patch_half / planet_radius
	var step := (half_angle * 2.0) / float(RESOLUTION - 1)
	var r_mar := planet_radius + PatchTerrain.MIN_HEIGHT \
		+ sea_level * PatchTerrain.amplitud(planet_radius)
	var n_reb := _pas_reb_dir.size()

	# Base tangente alrededor de quien mira, y la misma reticula FIJA de
	# mundo que los arboles (cada sitio, siempre la misma mata).
	var cv := _pas_dir
	var upv := Vector3.UP if absf(cv.y) < 0.9 else Vector3.RIGHT
	var tv := upv.cross(cv).normalized()
	var bv := cv.cross(tv)
	var paso := PASTO_RED * 0.5
	var n := int(ceil(PASTO_RADIO / paso))
	var vistos := {}
	var oblicua := absf(cv.x) + absf(cv.y) + absf(cv.z)
	# El clima templado cambia en escalas de decenas de metros: una sola
	# evaluacion vale para toda la mancha de pasto.
	var temp := Bosques.templado(cv, planet_radius, _arb_flora)
	# Las comarcas con pasto propio (todas menos la aurora) lo tienen aunque
	# caigan en el cinturon arido: una sabana es justo eso.
	var bx_memo := {}
	if biomas_extra:
		var w_c := _bx_pesos_memo(cv, bx_memo)
		var con_pasto := w_c[0] + w_c[1] + w_c[2] + w_c[3]
		for t_c in range(5, BX.NT):
			if BX.def(t_c).has("pasto"):
				con_pasto += w_c[t_c]
		temp = maxf(temp, minf(con_pasto, 1.0))
	if temp < 0.05:
		_pas_xf = xfs
		_pas_col = cols
		return
	for jj in range(-n, n + 1):
		for ii in range(-n, n + 1):
			if xfs.size() >= PASTO_MAX:
				break
			var du := float(ii) * paso
			var dv := float(jj) * paso
			var dist2 := du * du + dv * dv
			if dist2 > PASTO_RADIO * PASTO_RADIO:
				continue
			var p := (cv + tv * (du / planet_radius) + bv * (dv / planet_radius)).normalized() * planet_radius
			var key := Vector3i(roundi(p.x / PASTO_RED), roundi(p.y / PASTO_RED), roundi(p.z / PASTO_RED))
			if vistos.has(key):
				continue
			vistos[key] = true
			var kf := Vector3(key)
			var h1 := _hash13(kf * 0.2371 + Vector3(5.1, 2.7, 1.3))
			if h1 > 0.95 * temp / oblicua:
				continue
			var h2 := _hash13(kf * 0.1917 + Vector3(3.7, 8.9, 6.3))
			var h3 := _hash13(kf * 0.3833 + Vector3(9.9, 1.1, 2.7))
			var h4 := _hash13(kf * 0.0411 + Vector3(4.3, 7.3, 8.2))
			var jit := Vector3(h2 - 0.5, h3 - 0.5, h4 - 0.5) * PASTO_RED * 0.9
			var dir := (kf * PASTO_RED + jit).normalized()
			var m := _muestra_parche(dir, verts, normals, c, t, b, half_angle, step, _parche_k)
			if m.is_empty():
				continue
			var r: float = m[0]
			var nrm: Vector3 = m[1]
			var alt := (r - r_mar) * _escala_bioma()
			# Ni en la arena de la orilla, ni por encima de la linea de nieve
			# templada, ni en la roca de las paredes.
			if alt < 3.0 or alt > 150.0:
				continue
			var slope := Bosques.pendiente(nrm, dir)
			if slope > 0.45:
				continue
			var cerca_ciudad := false
			for k in range(n_reb):
				if dir.distance_to(_pas_reb_dir[k]) * planet_radius < _pas_reb_r1[k] + 25.0:
					cerca_ciudad = true
					break
			if cerca_ciudad:
				continue
			# La pista de un circuito de carreras: tierra pisada, sin hierba.
			if not _pas_corredor.is_empty() and _pas_corredor.has(Vector3i((dir * (planet_radius / CORREDOR_CELDA)).floor())):
				continue
			# Comarca dominante aqui, si la hay: su propio pasto y sus matas.
			if biomas_extra:
				var w_p := _bx_pesos_memo(dir, bx_memo)
				var tb := _bx_dominante(w_p)
				if tb == BX.AURORA:
					continue
				if tb >= 5:
					var d_b := BX.def(tb)
					if not d_b.has("pasto"):
						continue
					var borde_g := 1.0 - smoothstep(PASTO_RADIO * 0.65, PASTO_RADIO, sqrt(dist2))
					if borde_g < 0.08:
						continue
					var pos_g := dir * (r - 0.06)
					var alto_g := lerpf(0.35, 0.75, h3) * float(d_b["pasto"][1]) * borde_g
					var ancho_g := lerpf(0.55, 0.95, h4) * borde_g
					var mata_g := ""
					for mt in d_b.get("matas", []):
						if h2 < float(mt[1]):
							mata_g = mt[0]
							alto_g = lerpf(float(mt[2]), float(mt[3]), h3) * borde_g
							break
					if mata_g != "" and bx_out.has(mata_g):
						var v_g := lerpf(0.85, 1.1, h2)
						bx_out[mata_g][0].append(_xf_sembrado(pos_g, dir, h4 * TAU, Vector3(ancho_g, alto_g, ancho_g)))
						bx_out[mata_g][1].append(Color(v_g, v_g, v_g))
						bx_out[mata_g][2].append(key)
					else:
						var col_g: Color = BX.gira(d_b["pasto"][0], terrain_seed, tb) * lerpf(0.85, 1.12, h2)
						col_g.a = 1.0
						xfs.append(_xf_sembrado(pos_g, dir, h4 * TAU, Vector3(ancho_g, alto_g, ancho_g)))
						cols.append(col_g)
						claves.append(key)
					continue
				if tb >= 0:
					var dist_b := sqrt(dist2)
					var borde_b := 1.0 - smoothstep(PASTO_RADIO * 0.65, PASTO_RADIO, dist_b)
					if borde_b < 0.08:
						continue
					var pos_b := dir * (r - 0.06)
					var mancha_b := Bosques.vnoise(dir * planet_radius / 9.0 + Vector3(5.0, 1.0, 3.0))
					var col_b: Color = PASTO_BX[tb] * lerpf(0.85, 1.12, h2)
					var alto_b := lerpf(0.35, 0.75, h3) * borde_b
					var ancho_b := lerpf(0.55, 0.95, h4) * borde_b
					var mata := ""
					if tb == BX.SABANA:
						# Pasto seco alto, hasta la rodilla.
						alto_b *= 1.7
					elif tb == BX.PANTANO and h2 < 0.20:
						mata = "junco"
						alto_b = lerpf(1.3, 2.2, h3) * borde_b
					elif tb == BX.SETAS and mancha_b > 0.52 and h2 < 0.5:
						mata = "girasol"
						alto_b = lerpf(0.9, 1.5, h3) * borde_b
						ancho_b = alto_b * 0.9
					elif tb == BX.PRADERA and mancha_b > 0.62 and h2 < 0.45:
						var cual_b := int(clampf(Bosques.vnoise(dir * planet_radius / 25.0 + Vector3(13.0, 7.0, 2.0)), 0.0, 0.999) * 4.0)
						var c_fb: Color = COLORES_FLOR[cual_b] * lerpf(0.85, 1.1, h3)
						c_fb.a = 1.0
						f_xfs.append(_xf_sembrado(pos_b, dir, h4 * TAU, Vector3(ancho_b, alto_b * 0.9, ancho_b)))
						f_cols.append(c_fb)
						f_claves.append(key)
						continue
					if mata != "":
						var o_b: Array = bx_out[mata]
						var v_b := lerpf(0.85, 1.1, h2)
						o_b[0].append(_xf_sembrado(pos_b, dir, h4 * TAU, Vector3(ancho_b, alto_b, ancho_b)))
						o_b[1].append(Color(v_b, v_b, v_b))
						o_b[2].append(key)
					else:
						col_b.a = 1.0
						xfs.append(_xf_sembrado(pos_b, dir, h4 * TAU, Vector3(ancho_b, alto_b, ancho_b)))
						cols.append(col_b)
						claves.append(key)
					continue
			var sol := Bosques.solana(nrm, dir, _pas_to_sun)
			var hum := Bosques.humedad(dir, planet_radius, alt, sol)
			# La MISMA mezcla que el shader: verde donde hay agua, dorado donde no.
			var seco := smoothstep(0.56, 0.40, hum)
			var col := _pas_llano.lerp(_pas_seco, seco)
			col = col * lerpf(0.85, 1.12, h2)
			col.a = 1.0
			# Hacia el borde encogen hasta desaparecer: sin corte visible.
			var dist := sqrt(dist2)
			var borde := 1.0 - smoothstep(PASTO_RADIO * 0.65, PASTO_RADIO, dist)
			var alto := lerpf(0.35, 0.75, h3) * lerpf(1.0, 0.75, seco) * borde
			if alto < 0.05:
				continue
			var ancho := lerpf(0.55, 0.95, h4) * borde
			var pos := dir * (r - 0.06)
			# Flores: en manchas (ruido de ~9 m) y solo en el prado verde,
			# cada mancha de UN color (ruido de ~25 m elige cual).
			var wp_f := dir * planet_radius
			var mancha_f := Bosques.vnoise(wp_f / 9.0 + Vector3(5.0, 1.0, 3.0))
			if seco < 0.5 and mancha_f > 0.60 and h2 < 0.55:
				var cual := int(clampf(Bosques.vnoise(wp_f / 25.0 + Vector3(13.0, 7.0, 2.0)), 0.0, 0.999) * 4.0)
				var c_flor: Color = COLORES_FLOR[cual] * lerpf(0.85, 1.1, h3)
				c_flor.a = 1.0
				f_xfs.append(_xf_sembrado(pos, dir, h4 * TAU, Vector3(ancho, alto * 0.9, ancho)))
				f_cols.append(c_flor)
				f_claves.append(key)
			else:
				xfs.append(_xf_sembrado(pos, dir, h4 * TAU, Vector3(ancho, alto, ancho)))
				cols.append(col)
				claves.append(key)
	_pas_xf = xfs
	_pas_col = cols
	_pas_claves = claves


# Corre en un hilo del pool: solo lee los _sem_* fijados al lanzarla y
# escribe _sem_out. Rocas, matas y arboles alrededor de _sem_dir, apoyados
# en la malla del parche que se esta dibujando.
func _calcula_sembrado_cercano() -> void:
	_calcula_lote_cercano()
	var t := _reloj()
	var listo := {}
	for clase in _sem_out:
		var o: Array = _sem_out[clase]
		listo[clase] = _mezcla(_sem_prev.get(clase, {}), o[0], o[1], o[2], t)
	_sem_listo = listo


func _calcula_lote_cercano() -> void:
	var t_ini := Time.get_ticks_usec()
	var out := {"roca": [[], [], []], "veg": [[], [], []], "pino": [[], [], []], "fron": [[], [], []]}
	for c_bx in BX_ARBOLES + _clases_especie + _clases_arbusto + _clases_comarca + _clases_rf:
		out[c_bx] = [[], [], []]
	_sem_radio_tope = 1.0e9
	var verts := _sem_verts
	var normals := _sem_normals
	if verts.size() != RESOLUTION * RESOLUTION or _sem_radio <= 1.0:
		_sem_out = out
		return
	var c := _sem_patch_center
	var up := Vector3.UP if absf(c.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(c).normalized()
	var b := c.cross(t)
	var half_angle := _sem_patch_half / planet_radius
	var step := (half_angle * 2.0) / float(RESOLUTION - 1)
	var r_mar := planet_radius + PatchTerrain.MIN_HEIGHT \
		+ sea_level * PatchTerrain.amplitud(planet_radius)
	var radio_m := _sem_radio

	# Base tangente alrededor de quien mira.
	var cv := _sem_dir
	var upv := Vector3.UP if absf(cv.y) < 0.9 else Vector3.RIGHT
	var tv := upv.cross(cv).normalized()
	var bv := cv.cross(tv)
	# Una superficie cruza mas nodos de una reticula 3D cuanto mas oblicua
	# esta respecto de sus ejes (hasta 1,73 veces): se compensa para que la
	# densidad no dependa del sitio del planeta.
	var oblicua := absf(cv.x) + absf(cv.y) + absf(cv.z)
	# Lo que leen los trozos en paralelo (solo lectura).
	_sem_job = {"verts": verts, "normals": normals, "c": c, "t": t, "b": b,
		"half": half_angle, "step": step, "r_mar": r_mar, "oblicua": oblicua}
	var n_anillos := int(ceil(radio_m / SEM_ANILLO)) + 1

	# --- Rocas y matas (reticula LATTICE) ---
	#
	# Sin rocas ni matas en un planeta cañon: la clasificacion de bioma
	# (Ambiente.clasifica) no esta pensada para esa forma -asoma "verde" por
	# latitud aunque el mundo entero sea desierto-.
	if PatchTerrain.forma(terrain_seed) != PatchTerrain.FORMA_CANON:
		var paso_r := LATTICE * 0.5
		var n_r := int(ceil(radio_m / paso_r))
		var vistos_r := {}
		var anillos_r := _anillos_vacios(n_anillos)
		for jj in range(-n_r, n_r + 1):
			for ii in range(-n_r, n_r + 1):
				var du := float(ii) * paso_r
				var dv := float(jj) * paso_r
				var d2 := du * du + dv * dv
				if d2 > radio_m * radio_m:
					continue
				var p := (cv + tv * (du / planet_radius) + bv * (dv / planet_radius)).normalized() * planet_radius
				var key := Vector3i(roundi(p.x / LATTICE), roundi(p.y / LATTICE), roundi(p.z / LATTICE))
				if vistos_r.has(key):
					continue
				vistos_r[key] = true
				# Cota rapida: la densidad de roca no pasa de 0.65.
				if _hash13((Vector3(key) * LATTICE).normalized() * 401.7) > 0.65:
					continue
				anillos_r[int(sqrt(d2) / SEM_ANILLO)].append(key)
		_sem_en_paralelo(anillos_r, _trozo_rocas, "Siembra: rocas")
		var n_rocas := 0
		for tr in _sem_trozos:
			var cl: PackedStringArray = tr[0]
			for i in range(cl.size()):
				if n_rocas >= SCATTER_MAX:
					_sem_radio_tope = minf(_sem_radio_tope, float((tr[4] as PackedInt32Array)[i]) * SEM_ANILLO)
					break
				n_rocas += 1
				out[cl[i]][0].append(tr[1][i])
				out[cl[i]][1].append((tr[2] as PackedColorArray)[i])
				out[cl[i]][2].append(tr[3][i])
		_sem_trozos = []

	# --- Arboles: la reticula de los impostores (celdas de las caras del cubo) ---
	#
	# Los arboles de verdad se colocan en las MISMAS celdas, con el mismo hash
	# (pcg) y las mismas reglas que arboles_impostor.gdshader: en la franja en
	# que se relevan, cada arbol se funde con SU cartel en el mismo sitio. Con
	# una reticula y un hash distintos, en esa franja unos arboles se iban y
	# salian otros en otro sitio. Se recorren las celdas directamente (por
	# filas, en paralelo): ni muestras ni diccionario de repetidos.
	if _mm_pino != null and _arb_flora > 0.0:
		var filas := _filas_celdas(cv, radio_m)
		_sem_job["cv"] = cv
		_sem_job["radio"] = radio_m
		_sem_filas = filas
		_sem_trozos = []
		_sem_trozos.resize(filas.size())
		if not filas.is_empty():
			var grupo := WorkerThreadPool.add_group_task(_fila_arboles, filas.size(), _hilos_grupo, true,
				"Siembra: arboles")
			WorkerThreadPool.wait_for_group_task_completion(grupo)
		_sem_filas = []
		# De dentro afuera, para que los topes recorten el borde exterior.
		var anillos := _anillos_vacios(n_anillos + 1)
		for ti in range(_sem_trozos.size()):
			var an: PackedInt32Array = _sem_trozos[ti][4]
			for ii in range(an.size()):
				(anillos[mini(an[ii] - 1, n_anillos)] as Array).append(ti * 65536 + ii)
		var n_arb := 0
		var n_arbustos := 0
		var tope_arb := false
		for ia in range(anillos.size()):
			for cod in anillos[ia]:
				var tr: Array = _sem_trozos[int(cod) >> 16]
				var i: int = int(cod) & 0xFFFF
				var tipos: PackedByteArray = tr[5]
				if tipos[i] == 0:
					if n_arb >= ARBOL_MAX:
						if not tope_arb:
							tope_arb = true
							_sem_radio_tope = minf(_sem_radio_tope, float(ia) * SEM_ANILLO)
						continue
					n_arb += 1
				else:
					if n_arbustos >= ARBUSTO_MAX:
						continue
					n_arbustos += 1
				var clase: String = (tr[0] as PackedStringArray)[i]
				out[clase][0].append(tr[1][i])
				out[clase][1].append((tr[2] as PackedColorArray)[i])
				out[clase][2].append(tr[3][i])
		_sem_trozos = []
	_sem_job = {}
	_sem_out = out
	arb_ms = float(Time.get_ticks_usec() - t_ini) / 1000.0


static func _anillos_vacios(n: int) -> Array:
	var a := []
	a.resize(n)
	for i in range(n):
		a[i] = []
	return a


# Aplana los anillos (de dentro afuera) en _sem_cand y evalua los candidatos
# en trozos repartidos por todos los nucleos; cada trozo deja en _sem_trozos
# [clases, transformaciones, colores, claves, anillos, tipos], en orden.
func _sem_en_paralelo(anillos: Array, trozo: Callable, nombre: String) -> void:
	_sem_cand = []
	_sem_cand_anillo = PackedInt32Array()
	for ia in range(anillos.size()):
		var lista: Array = anillos[ia]
		for k in lista:
			_sem_cand.append(k)
			_sem_cand_anillo.append(ia + 1)
	var n_trozos := ceili(float(_sem_cand.size()) / float(SEM_TROZO))
	_sem_trozos = []
	_sem_trozos.resize(n_trozos)
	if n_trozos > 0:
		var grupo := WorkerThreadPool.add_group_task(trozo, n_trozos, _hilos_grupo, true, nombre)
		WorkerThreadPool.wait_for_group_task_completion(grupo)
	_sem_cand = []


func _trozo_rocas(idx: int) -> void:
	var cl := PackedStringArray()
	var xfs := []
	var cols := PackedColorArray()
	var claves := []
	var an := PackedInt32Array()
	var j: Dictionary = _sem_job
	var verts: PackedVector3Array = j["verts"]
	var normals: PackedVector3Array = j["normals"]
	var c: Vector3 = j["c"]
	var t: Vector3 = j["t"]
	var b: Vector3 = j["b"]
	var half_angle: float = j["half"]
	var step: float = j["step"]
	var n_reb := _sem_reb_dir.size()
	var i0 := idx * SEM_TROZO
	var i1 := mini(i0 + SEM_TROZO, _sem_cand.size())
	for ic in range(i0, i1):
		var key: Vector3i = _sem_cand[ic]
		# Todo lo que decide QUE va aqui y COMO se orienta usa la
		# direccion de reticula, no la muestra: el mismo sitio de
		# siempre da la misma roca, venga la muestra de donde venga.
		var dir_lat := (Vector3(key) * LATTICE).normalized()
		var hh := _hash13(dir_lat * 401.7)
		var m := _muestra_parche(dir_lat, verts, normals, c, t, b, half_angle, step, _parche_k)
		if m.is_empty():
			continue
		var r: float = m[0]
		# QUE va aqui se decide con el terreno a detalle FIJO, no con la
		# malla del parche: esa cambia de tamaño de celda con la altura,
		# su pendiente con ella, y la misma piedra se convertia en mata
		# (o desaparecia) al subir o bajar. La malla solo da la altura
		# a la que apoyarla.
		var slope := Bosques.pendiente(PatchTerrain.surface_normal_lod(
			dir_lat, planet_radius, terrain_seed, sea_level, DETALLE_DECISION), dir_lat)
		var cerca_ciudad := false
		for k in range(n_reb):
			if dir_lat.distance_to(_sem_reb_dir[k]) * planet_radius < _sem_reb_r1[k] + 40.0:
				cerca_ciudad = true
				break
		if cerca_ciudad:
			continue
		# La pista de un circuito de carreras, despejada.
		if not _sem_corredor.is_empty() and _sem_corredor.has(Vector3i((dir_lat * (planet_radius / CORREDOR_CELDA)).floor())):
			continue
		# La MISMA clasificacion que ya usa la niebla del ambiente, asi
		# el color y el sitio casan con el bioma que pinta el suelo.
		var bioma: Dictionary = Ambiente.clasifica(
			dir_lat, terrain_seed, sea_level, planet_radius, _sem_linea_nieve, biomas_extra)
		var w_agua: float = bioma["agua"]
		if w_agua > 0.5:
			continue
		var w_nieve: float = bioma["nieve"]
		# Comarca de piedras (pedregal, basalto, cristales): las suyas.
		var rocas_c: Array = []
		if biomas_extra:
			for t_r in range(5, BX.NT):
				if float(bioma.get(BX.CLAVES[t_r], 0.0)) > 0.5 and BX.def(t_r).has("rocas"):
					rocas_c = BX.def(t_r)["rocas"]
					break
		# 16/10/2026: piedras SOLO en la nieve (pedido del usuario, por rendimiento).
		# ROCAS_EN_TODO=1 las devuelve a todos los biomas. Las comarcas de
		# piedras son la excepcion: sin ellas no se leen.
		if w_nieve < 0.5 and not _rocas_en_todo and rocas_c.is_empty():
			continue
		var w_desierto: float = bioma["desierto"]
		var w_roca: float = bioma["roca"]
		var hh2 := _hash13(dir_lat * 401.7 + Vector3(91.7, 23.1, 57.9))
		var hh3 := _hash13(dir_lat * 137.3 + Vector3(11.1, 47.3, 71.7))
		# Roca: acantilados por pendiente, mas la que ya trae el bioma
		# -picos nevados, canchales-. El desierto pesa mucho menos: son
		# dunas, no un pedregal.
		var dens_roca: float = clampf(
			maxf(lerpf(0.10, 0.65, slope), maxf(w_roca, w_nieve) * 0.45 + w_desierto * 0.05),
			0.0, 1.0)
		if not rocas_c.is_empty() and w_nieve < 0.5:
			dens_roca = float(rocas_c[0])
		if hh > dens_roca:
			continue
		var pos := dir_lat * r
		var lado: float = lerpf(1.1, 4.4, hh2)
		var achate: float = lerpf(0.55, 1.25, hh3)
		# El gris neutro se tiñe hacia el hielo o la arena segun el
		# bioma que pisa.
		var tinte: Color = _sem_col_cliff.lerp(_sem_col_desierto, w_desierto) \
			.lerp(_sem_col_hielo, w_nieve)
		if not rocas_c.is_empty() and w_nieve < 0.5:
			tinte = rocas_c[1]
		var c_roca := "roca"
		var xf_roca: Transform3D
		if _clases_rf.is_empty():
			xf_roca = _xf_sembrado(pos, dir_lat, hh3 * TAU, Vector3(lado, lado * achate, lado))
		else:
			c_roca = _elige_roca_rf(_hash13(dir_lat * 263.9 + Vector3(5.3, 71.9, 33.1)),
				slope, w_desierto, w_roca, w_nieve)
			# Escala en los ejes de la ROCA (la de _xf_sembrado va en
			# los del mundo y torceria una aguja): ya trae su forma,
			# asi que se achata poco.
			var ach_rf: float = lerpf(0.8, 1.15, hh3)
			var xf0 := _xf_sembrado(pos, dir_lat, hh3 * TAU, Vector3.ONE)
			xf_roca = Transform3D(xf0.basis * Basis.from_scale(Vector3(lado, lado * ach_rf, lado)), pos)
		cl.append(c_roca)
		xfs.append(xf_roca)
		cols.append(tinte * lerpf(0.75, 1.25, hh2))
		claves.append(key)
		an.append(_sem_cand_anillo[ic])
		# Las matas de tres planos cruzados (malla_vegetacion) ya no se
		# siembran: de cerca se leian como carton. El verde del suelo
		# lo ponen el pasto, las flores y los arboles.
	_sem_trozos[idx] = [cl, xfs, cols, claves, an, PackedByteArray()]


# --- Reticula de los impostores, en GDScript (ver arboles_impostor.gdshader) ---

# Hash entero pcg, el mismo que el shader (uint de 32 bits).
static func _pcg(v: int) -> int:
	var s := (v * 747796405 + 2891336453) & 0xFFFFFFFF
	var w := (((s >> ((s >> 28) + 4)) ^ s) * 277803737) & 0xFFFFFFFF
	return ((w >> 22) ^ w) & 0xFFFFFFFF


# h_celda del shader para el nivel 1: [0, 1).
static func _h_celda(f: int, i: int, j: int, sal: int) -> float:
	var h := _pcg(((i + 1048576) & 0xFFFFFFFF)
		^ _pcg(((j + 1048576) & 0xFFFFFFFF) ^ _pcg((f * 977 + 131 + sal) & 0xFFFFFFFF)))
	return float(h >> 8) / 16777216.0


# Paso de la reticula en la coordenada de cara (como ImpostoresArboles._delta).
func _delta_celdas() -> float:
	return Impostores.CELDA / (planet_radius * PI * 0.25)


# Filas de celdas [cara, j, i0, i1] que pueden caer a menos de `radio` m de
# cv, en cada cara del cubo que toque el circulo (como
# ImpostoresArboles.actualiza para su anillo).
func _filas_celdas(cv: Vector3, radio: float) -> Array:
	var filas := []
	var delta := _delta_celdas()
	var lim_lo := int(floor(-1.0 / delta))
	var lim_hi := int(floor(1.0 / delta))
	for f in range(6):
		var cara: Array = Impostores.CARAS[f]
		var df: float = cv.dot(cara[0])
		if df < 0.2:
			continue
		var x: float = atan(cv.dot(cara[1]) / df) / (PI * 0.25)
		var y: float = atan(cv.dot(cara[2]) / df) / (PI * 0.25)
		var cx := int(floor(x / delta))
		var cy := int(floor(y / delta))
		# Lo que mide como minimo una celda por aqui (se estrecha hacia las
		# aristas), con margen.
		var xc := clampf(x, -1.0, 1.0)
		var yc := clampf(y, -1.0, 1.0)
		var p0 := Impostores._dir_cara(cara, xc, yc)
		var paso := minf(p0.distance_to(Impostores._dir_cara(cara, xc + delta, yc)),
			p0.distance_to(Impostores._dir_cara(cara, xc, yc + delta))) * planet_radius * 0.85
		var nc := int(ceil((radio + 10.0) / maxf(paso, 0.5)))
		var x0 := maxi(cx - nc, lim_lo)
		var x1 := mini(cx + nc, lim_hi)
		for j in range(maxi(cy - nc, lim_lo), mini(cy + nc, lim_hi) + 1):
			if x0 <= x1:
				filas.append(PackedInt32Array([f, j, x0, x1]))
	return filas


# Una fila de celdas de la reticula de los impostores (tarea en grupo). Las
# mismas decisiones que la siembra de siempre (bosque, comarca, arbusto,
# especie) con el hash de la celda, y la probabilidad compensada por el AREA
# de la celda como en el shader (no por la oblicuidad de una reticula 3D).
func _fila_arboles(idx: int) -> void:
	var cl := PackedStringArray()
	var xfs := []
	var cols := PackedColorArray()
	var claves := []
	var an := PackedInt32Array()
	# 0: arbol (cuenta para ARBOL_MAX); 1: arbusto (ARBUSTO_MAX).
	var tipos := PackedByteArray()
	var fila: PackedInt32Array = _sem_filas[idx]
	var f := fila[0]
	var jc := fila[1]
	var cara: Array = Impostores.CARAS[f]
	var cf: Vector3 = cara[0]
	var cu: Vector3 = cara[1]
	var cvv: Vector3 = cara[2]
	var j: Dictionary = _sem_job
	var verts: PackedVector3Array = j["verts"]
	var normals: PackedVector3Array = j["normals"]
	var c: Vector3 = j["c"]
	var t: Vector3 = j["t"]
	var b: Vector3 = j["b"]
	var half_angle: float = j["half"]
	var step: float = j["step"]
	var r_mar: float = j["r_mar"]
	var cv: Vector3 = j["cv"]
	var radio: float = j["radio"]
	var delta := _delta_celdas()
	var n_reb := _sem_reb_dir.size()
	# Memoria de comarcas propia de cada fila: un diccionario compartido
	# entre hilos no es seguro.
	var bx_memo := {}
	for ic in range(fila[2], fila[3] + 1):
		var h1 := _h_celda(f, ic, jc, 37)
		# Cota rapida: ni con bosque pleno pasaria (como el shader).
		if h1 >= 0.9:
			continue
		var jx := _h_celda(f, ic, jc, 11) - 0.5
		var jy := _h_celda(f, ic, jc, 23) - 0.5
		var x := (float(ic) + 0.5 + jx * 0.9) * delta
		var y := (float(jc) + 0.5 + jy * 0.9) * delta
		if absf(x) > 1.0 or absf(y) > 1.0:
			continue   # cae en otra cara: tampoco lo dibuja el impostor
		var ax := tan(x * PI * 0.25)
		var ay := tan(y * PI * 0.25)
		var dir := (cf + cu * ax + cvv * ay).normalized()
		var dist := dir.distance_to(cv) * planet_radius
		if dist > radio:
			continue
		# Area de la celda respecto de la del centro de la cara.
		var area := (1.0 + ax * ax) * (1.0 + ay * ay) / pow(1.0 + ax * ax + ay * ay, 1.5)
		var area_d := area * Ajustes.f("arboles_densidad", DENSIDAD_ARBOL)
		if h1 > 0.9 * area_d:
			continue
		var anillo := int(dist / SEM_ANILLO) + 1
		var key := Vector3i(f, ic, jc)
		var kf := Vector3(key)
		var h2 := _h_celda(f, ic, jc, 41)
		var h3 := _h_celda(f, ic, jc, 53)
		var h4 := _h_celda(f, ic, jc, 67)
		# Sobre la MISMA malla que se dibuja: interpolacion de la rejilla.
		var m := _muestra_parche(dir, verts, normals, c, t, b, half_angle, step, _parche_k)
		if m.is_empty():
			continue
		var r: float = m[0]
		# La decision, con el terreno a detalle fijo; la malla del parche,
		# solo para apoyarlo.
		var alt := (PatchTerrain.surface_radius_lod(dir, planet_radius, terrain_seed,
			sea_level, DETALLE_DECISION) - r_mar) * _escala_bioma()
		if alt < 2.0 or alt > 130.0:
			continue
		var nrm := PatchTerrain.surface_normal_lod(dir, planet_radius, terrain_seed,
			sea_level, DETALLE_DECISION)
		var slope := Bosques.pendiente(nrm, dir)
		if slope > 0.55:
			continue
		var cerca_ciudad := false
		for k in range(n_reb):
			if dir.distance_to(_sem_reb_dir[k]) * planet_radius < _sem_reb_r1[k] + 40.0:
				cerca_ciudad = true
				break
		if cerca_ciudad:
			continue
		# La pista de un circuito de carreras, despejada (los impostores, igual).
		if not _sem_corredor.is_empty() and _sem_corredor.has(Vector3i((dir * (planet_radius / CORREDOR_CELDA)).floor())):
			continue
		# Comarca: su propia flora en vez de pinos y encinas (sin impostor).
		# Sus densidades estaban pensadas contra la oblicuidad; aqui, area.
		if biomas_extra:
			var w_a := _bx_pesos_memo(dir, bx_memo)
			var tb := _bx_dominante(w_a)
			if tb >= 0:
				var esp_bx: Array = _bx_especie(tb, dir, alt, h1, h2, h3, h4, 1.0 / area_d)
				if not esp_bx.is_empty():
					var clase_b: String = esp_bx[0]
					var alto_b: float = esp_bx[1]
					var ancho_b: float = esp_bx[2]
					# Con los estilizados, los arboles de comarca tambien: la
					# malla de codigo era low-poly. Se queda su tamaño y
					# proporcion (la acacia, ancha), con una especie de forma
					# parecida (_comarca_especies).
					var sust: Array = _comarca_especies.get(clase_b, [])
					if clase_b.begins_with("esp:"):
						sust = _especies.get(clase_b.trim_prefix("esp:"), [])
						if sust.is_empty():
							continue   # sin los estilizados no hay con que
					if not sust.is_empty():
						var h9 := _hash13(kf * 0.5871 + Vector3(3.6, 7.2, 1.9))
						clase_b = sust[mini(int(h9 * sust.size()), sust.size() - 1)]
					var pos_b := dir * (r - _hundido(clase_b))
					var v_b := lerpf(0.82, 1.12, h2)
					cl.append(clase_b)
					xfs.append(_xf_sembrado(pos_b, dir, h4 * TAU, Vector3(ancho_b, alto_b, ancho_b)))
					var tinte_b: Color = BX.def(tb).get("tinte", Color.WHITE)
					cols.append(Color(v_b * lerpf(0.95, 1.06, h3), v_b, v_b * 0.95) * tinte_b)
					claves.append(key)
					an.append(anillo)
					tipos.append(0)
				continue
		var temp := Bosques.templado(dir, planet_radius, _arb_flora)
		if temp < 0.05:
			continue
		var sol := Bosques.solana(nrm, dir, _sem_to_sun)
		var hum := Bosques.humedad(dir, planet_radius, alt, sol)
		var bq := Bosques.bosque(dir, planet_radius, alt, slope, hum) * temp
		var prob := bq * 0.9
		var suelto := false
		if bq < 0.05 and hum > 0.50 and hum < 0.60:
			# Arbol suelto en el pasto.
			prob = 0.035 * temp
			suelto = true
		if h1 > prob * area_d:
			# Sin arbol: quiza un arbusto, en el borde del bosque y en
			# claros, y alguno suelto por el pasto.
			var arb := _elige_arbusto(kf, bq, hum, temp, 1.0 / (area * Ajustes.f("arbustos_densidad", DENSIDAD_ARBUSTO)))
			if arb != "":
				var h7 := _hash13(kf * 0.7193 + Vector3(2.8, 6.6, 1.4))
				var alto_a := lerpf(1.4, 3.2, h7)
				var ancho_a := alto_a * lerpf(0.85, 1.15, h4)
				var v_a := lerpf(0.82, 1.12, h2)
				cl.append(arb)
				xfs.append(_xf_sembrado(dir * (r - 0.2), dir, h4 * TAU, Vector3(ancho_a, alto_a, ancho_a)))
				cols.append(Color(v_a * lerpf(0.95, 1.06, h3), v_a, v_a * 0.92))
				claves.append(key)
				an.append(anillo)
				tipos.append(1)
			continue
		# Especie: pinos en altura y en las umbrias, copa redonda en lo
		# bajo, en la solana y casi siempre en los arboles sueltos.
		var p_pino := clampf(0.30 + smoothstep(25.0, 90.0, alt) * 0.55 - sol * 0.25, 0.0, 1.0)
		if suelto:
			p_pino *= 0.25
		var es_pino := h3 < p_pino
		var alto := lerpf(9.0, 15.0, h2) if es_pino else lerpf(6.0, 10.5, h2)
		var ancho := alto * lerpf(0.85, 1.15, h4)
		# Hundido: el suelo interpolado puede diferir unos decimetros del
		# triangulo que se dibuja.
		var pos := dir * (r - 0.35)
		var v := lerpf(0.80, 1.15, h2)
		var clase := "pino" if es_pino else "fron"
		var esp := _elige_especie(es_pino, f, ic, jc, dir)
		if esp != "":
			clase = esp
			# La especie ya trae su proporcion (malla de un metro de alto
			# con su ancho real): solo se varia un poco, como el cartel.
			ancho = alto * lerpf(0.88, 1.12, h4)
		cl.append(clase)
		xfs.append(_xf_sembrado(pos, dir, h4 * TAU, Vector3(ancho, alto, ancho)))
		cols.append(Color(v * lerpf(0.95, 1.08, h3), v, v * 0.92))
		claves.append(key)
		an.append(anillo)
		tipos.append(0)
	_sem_trozos[idx] = [cl, xfs, cols, claves, an, tipos]


# Arbusto para un sitio de la reticula de arboles donde no ha salido arbol,
# o "". Donde empieza el bosque (bq bajo pero no nulo) y en los claros de
# dentro; sueltos, muy pocos, en el pasto humedo.
func _elige_arbusto(kf: Vector3, bq: float, hum: float, temp: float, oblicua: float) -> String:
	if _clases_arbusto.is_empty():
		return ""
	# Medido con SOLO=40 de planet_shots: con 0,32 de borde y sin sotobosque
	# salian 163 arbustos por 2.307 arboles y no se veia ninguno.
	var borde := smoothstep(0.02, 0.25, bq) * (1.0 - smoothstep(0.35, 0.7, bq)) * 0.85
	var sotobosque := smoothstep(0.3, 0.7, bq) * 0.45
	var pasto := smoothstep(0.40, 0.48, hum) * (1.0 - smoothstep(0.64, 0.72, hum)) * 0.12
	var h6 := _hash13(kf * 0.6131 + Vector3(5.5, 2.2, 8.8))
	if h6 > (borde + sotobosque + pasto) * temp / oblicua:
		return ""
	var h8 := _hash13(kf * 0.2741 + Vector3(9.4, 4.1, 3.3))
	return _clases_arbusto[mini(int(h8 * _clases_arbusto.size()), _clases_arbusto.size() - 1)]


# Especie de la coleccion para un arbol ya decidido en la celda (f, i, j), o
# "" si no hay coleccion. Las copas doradas y rojas van en MANCHAS de otoño
# (ruido de ~60 m), no salpicadas: sueltas, entre el verde, se leian como
# confeti. Con los mismos hashes que el cartel lejano (h5, h6): si la especie
# del cartel existe, es esa, y el relevo no cambia de arbol. Las que no caben
# en el atlas de impostores (_esp_lejos) salen en su parte proporcional.
func _elige_especie(es_pino: bool, f: int, i: int, j: int, dir: Vector3) -> String:
	if _clases_especie.is_empty():
		return ""
	var h5 := _h_celda(f, i, j, 71)
	var tipo := "pino"
	if not es_pino:
		tipo = "fron"
		var otono := smoothstep(0.62, 0.78,
			Bosques.vnoise(dir * planet_radius / 60.0 + Vector3(17.0, 3.0, 11.0))) * 0.75
		if _especies.has("otono") and _h_celda(f, i, j, 89) < otono:
			tipo = "otono"
	var lista: Array = _especies.get(tipo, [])
	if lista.is_empty():
		return ""
	var lejos: Array = _esp_lejos.get(tipo, [])
	var resto: Array = _esp_resto.get(tipo, [])
	if lejos.is_empty():
		return lista[mini(int(h5 * lista.size()), lista.size() - 1)]
	if resto.is_empty() or _h_celda(f, i, j, 97) < float(lejos.size()) / float(lista.size()):
		return lejos[mini(int(h5 * lejos.size()), lejos.size() - 1)]
	return resto[mini(int(h5 * resto.size()), resto.size() - 1)]


# Las especies de cada tipo que lleva el atlas de los impostores, en su orden
# (la misma regla que ImpostoresArboles.hornea), y las que se quedan fuera.
func _listas_lejos() -> void:
	_esp_lejos = {}
	_esp_resto = {}
	var n := mini(_clases_especie.size(), 40 - 3 * Impostores.GRUPOS_POR_TIPO)
	for k in range(_clases_especie.size()):
		var clase: String = _clases_especie[k]
		var tipo := ""
		for tp in _especies:
			if (_especies[tp] as Array).has(clase):
				tipo = tp
		if tipo == "":
			continue
		if not _esp_lejos.has(tipo):
			_esp_lejos[tipo] = []
			_esp_resto[tipo] = []
		if k < n and (_esp_lejos[tipo] as Array).size() < 16:
			(_esp_lejos[tipo] as Array).append(clase)
		else:
			(_esp_resto[tipo] as Array).append(clase)


# Los umbrales de altura de la vegetacion se pensaron para un planeta de
# 7000, como los del shader (bioma_escala): en uno mayor se escalan.
func _escala_bioma() -> float:
	return 7000.0 / minf(maxf(planet_radius, 1.0), PatchTerrain.RELIEVE_RADIO)


# Pasto de cada comarca (sRGB, como la paleta): sabana, pantano, pradera,
# setas. La aurora no tiene pasto.
const PASTO_BX := [Color(0.74, 0.62, 0.34), Color(0.22, 0.32, 0.14),
	Color(0.30, 0.58, 0.16), Color(0.44, 0.47, 0.18), Color(0.8, 0.8, 0.8)]


# Pesos de comarca con memoria por celdas de 40 m: las comarcas cambian
# en cientos de metros y la cuenta de 26 centros por cada arbol candidato
# se notaba en el tiempo de siembra.
func _bx_pesos_memo(dir: Vector3, memo: Dictionary) -> PackedFloat32Array:
	var p := dir * planet_radius
	var k := Vector3i(roundi(p.x / 40.0), roundi(p.y / 40.0), roundi(p.z / 40.0))
	if memo.has(k):
		return memo[k]
	var w: PackedFloat32Array = BX.pesos(dir, terrain_seed)
	memo[k] = w
	return w


# La comarca que manda aqui, o -1 si manda el bioma de siempre.
static func _bx_dominante(w: PackedFloat32Array) -> int:
	var mejor := -1
	var wm := 0.5
	for t in range(w.size()):
		if w[t] > wm:
			wm = w[t]
			mejor = t
	return mejor


# Que arbol de comarca va aqui: [clase, alto, ancho], o [] si ninguno.
# h1 decide si hay arbol (contra la densidad); h2-h4, tamaño y especie.
func _bx_especie(tb: int, dir: Vector3, alt: float, h1: float, h2: float, h3: float,
		h4: float, oblicua: float) -> Array:
	var wp := dir * planet_radius
	if tb >= 5:
		# [clase, dens, alto_min, alto_max, ancho_k, arboleda]: la primera
		# que acierta. Las arboledas, manchas de ~80 m.
		var grove_g := smoothstep(0.52, 0.70, Bosques.vnoise(wp / 80.0 + Vector3(4.0, 8.0, 6.0)))
		var umbral := 0.0
		for a in BX.def(tb).get("arboles", []):
			umbral += (float(a[1]) + float(a[5]) * grove_g) / oblicua
			if h1 < umbral:
				var alto_g := lerpf(float(a[2]), float(a[3]), h2)
				return [a[0], alto_g, alto_g * float(a[4]) * lerpf(0.85, 1.1, h4)]
		return []
	if tb == BX.SABANA:
		# Arboles sueltos y, de vez en cuando, una arboleda de baobabs.
		var grove := smoothstep(0.56, 0.72, Bosques.vnoise(wp / 90.0 + Vector3(2.0, 7.0, 1.0)))
		if h1 > (0.02 + 0.22 * grove) / oblicua:
			return []
		if h3 < 0.45 + 0.45 * grove:
			var alto := lerpf(14.0, 24.0, h2)
			return ["baobab", alto, alto * lerpf(0.85, 1.05, h4)]
		var alto_a := lerpf(6.0, 9.5, h2)
		return ["acacia", alto_a, alto_a * lerpf(1.15, 1.45, h4)]
	if tb == BX.PANTANO:
		if h1 > 0.20 * (1.0 - smoothstep(30.0, 70.0, alt)) / oblicua:
			return []
		var alto_s := lerpf(7.0, 12.0, h2)
		return ["sauce", alto_s, alto_s * lerpf(0.8, 1.0, h4)]
	if tb == BX.PRADERA:
		var grove_p := smoothstep(0.50, 0.70, Bosques.vnoise(wp / 70.0 + Vector3(9.0, 3.0, 5.0)))
		if h1 > (0.02 + 0.40 * grove_p) / oblicua:
			return []
		var alto_p := lerpf(6.0, 11.0, h2)
		return ["piruleta", alto_p, alto_p * lerpf(0.75, 0.95, h4)]
	if tb == BX.SETAS:
		if h1 > 0.11 / oblicua:
			return []
		var alto_m := lerpf(9.0, 22.0, h2 * h2)
		return ["seta", alto_m, alto_m * lerpf(0.8, 1.2, h4)]
	if tb == BX.AURORA:
		if h1 > 0.025 / oblicua:
			return []
		var alto_c := lerpf(3.0, 7.0, h2)
		return ["cactus", alto_c, alto_c * lerpf(0.8, 1.0, h4)]
	return []


# Hash barato para decidir posicion/orientacion/densidad. Solo se usa
# para adorno -nunca para la forma del terreno- asi que no le alcanza
# la restriccion de paridad con el servidor. Frecuencias moderadas
# sobre un vector unitario: no se acumulan octavas, asi que no sufre la
# rotura de hash13 con coordenadas grandes que si afecta al relieve.
# Punto de una retícula fija de eje mundo mas cercano a p, como direccion
# unitaria. La retícula NO depende de ninguna base que gire con el
# jugador ni con el parche, asi que el mismo lugar de siempre cae
# siempre en el mismo punto, venga la muestra real de donde venga.
static func _lattice_dir(p: Vector3, cell: float) -> Vector3:
	var snapped := Vector3(
		roundf(p.x / cell) * cell,
		roundf(p.y / cell) * cell,
		roundf(p.z / cell) * cell)
	if snapped.length_squared() < 1.0:
		return p.normalized()
	return snapped.normalized()


static func _hash13(p: Vector3) -> float:
	var v := sin(p.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453
	return v - floor(v)


# Construye la base y la transformacion de una instancia posada sobre
# la superficie, con la vertical local (no la del mundo) y un giro
# aleatorio alrededor de ella.
static func _xf_sembrado(pos: Vector3, arriba: Vector3, yaw: float, esc: Vector3) -> Transform3D:
	var ref := Vector3.UP if absf(arriba.y) < 0.9 else Vector3.RIGHT
	var derecha := ref.cross(arriba).normalized()
	var frente := arriba.cross(derecha).normalized()
	var d := derecha * cos(yaw) + frente * sin(yaw)
	var f := arriba.cross(d).normalized()
	var base := Basis(d, arriba, -f).scaled(esc)
	return Transform3D(base, pos)


# Corre en un hilo del pool. No puede tocar el arbol de escena: solo
# lee los parametros del trabajo, que estan fijados desde antes de
# lanzarlo, y escribe en _job_verts / _job_normals.
func _calcular_en_hilo() -> void:
	var center_dir := _job_center
	var half_size := _job_half_size
	var cell_size := _job_cell_size

	# Base tangente estable alrededor de la direccion central.
	var up := Vector3.UP if absf(center_dir.y) < 0.9 else Vector3.RIGHT
	var tangent := up.cross(center_dir).normalized()
	var bitangent := center_dir.cross(tangent)

	# Semiancho angular equivalente al semiancho en superficie.
	var half_angle := half_size / planet_radius
	var step := (half_angle * 2.0) / float(RESOLUTION - 1)

	# Las filas de la rejilla son independientes: se reparten entre todos los
	# nucleos. Con el relieve v2 (giroides, ver PlanetTerrain._relieve) un
	# parche de 256x256 en un solo hilo tardaba ~1,5 s, y al volar bajo el
	# terreno fino llegaba con ese retraso.
	_job_filas = []
	_job_filas.resize(RESOLUTION)
	_job_filas_w = []
	_job_filas_w.resize(RESOLUTION)
	_job_filas_n = []
	_job_filas_n.resize(RESOLUTION)
	_job_filas_m = []
	_job_filas_m.resize(RESOLUTION)
	_job_tangent = tangent
	_job_bitangent = bitangent
	_job_half_angle = half_angle
	_job_k = _parche_k
	_job_amp = PatchTerrain.amplitud(planet_radius)
	_job_fondo = sea_level - (0.0 if _sin_fondo else FONDO_PARCHE / _job_amp)
	_job_step = step
	var grupo := WorkerThreadPool.add_group_task(_calcula_fila, RESOLUTION, _hilos_grupo, true,
		"Filas del parche")
	WorkerThreadPool.wait_for_group_task_completion(grupo)
	var verts := PackedVector3Array()
	for fila in _job_filas:
		verts.append_array(fila)
	_job_filas = []
	var pesos := PackedFloat32Array()
	var n_esf := PackedVector3Array()
	for k in range(RESOLUTION):
		pesos.append_array(_job_filas_w[k])
		n_esf.append_array(_job_filas_n[k])
	_job_filas_w = []
	_job_filas_n = []
	var morph := PackedFloat32Array()
	if _job_con_morph:
		for k in range(RESOLUTION):
			morph.append_array(_job_filas_m[k])
	_job_filas_m = []
	_job_morph = morph

	# --- Normales a partir de los vecinos de la rejilla ---
	#
	# Antes cada vertice llamaba a surface_normal_lod, que evalua el
	# terreno TRES veces mas para sus propias diferencias finitas: cuatro
	# evaluaciones por vertice en vez de una. Los vecinos ya estan
	# calculados y son exactamente la superficie que se dibuja, asi que
	# la normal ademas queda mejor casada con la geometria. Medido: de
	# 206 ms a 57 ms a resolucion 128.
	var normals := PackedVector3Array()
	normals.resize(RESOLUTION * RESOLUTION)
	# Las normales, de la malla recortada al mar: la de verdad baja por el fondo
	# (FONDO_PARCHE) y, promediada con esas caras, la arena de la orilla salia con
	# una franja de dientes oscuros. En tierra es la misma malla.
	var vn := verts
	if _job_fondo < sea_level:
		vn = verts.duplicate()
		var r_mar := planet_radius + PatchTerrain.MIN_HEIGHT + sea_level * _job_amp
		for k in range(vn.size()):
			var lk := vn[k].length()
			if lk < r_mar and lk > 0.0:
				vn[k] = vn[k] * (r_mar / lk)
	var datos_img := PackedFloat32Array()
	if _usa_impostores:
		datos_img.resize(RESOLUTION * RESOLUTION * 4)
	for j in range(RESOLUTION):
		for i in range(RESOLUTION):
			var idx: int = j * RESOLUTION + i
			# En el borde se usa diferencia de un solo lado.
			var izq: int = idx if i == 0 else idx - 1
			var der: int = idx if i == RESOLUTION - 1 else idx + 1
			var aba: int = idx if j == 0 else idx - RESOLUTION
			var arr: int = idx if j == RESOLUTION - 1 else idx + RESOLUTION

			var du := vn[der] - vn[izq]
			var dv := vn[arr] - vn[aba]
			var nrm := du.cross(dv)
			if nrm.length_squared() < 0.000001:
				nrm = verts[idx]
			nrm = nrm.normalized()
			if nrm.dot(verts[idx]) < 0.0:
				nrm = -nrm
			# En la franja del borde la malla es la de la esfera (triangulos de 1 km) y
			# sus caras daran la luz de una faceta; la esfera se ilumina con normales
			# SUAVES interpoladas. Con el sol bajo, la franja salia oscura y cortada en
			# seco donde empieza la esfera. Se funde a la normal de la esfera.
			var wn: float = pesos[idx]
			if wn > 0.0:
				nrm = nrm.lerp(n_esf[idx], wn).normalized()
			normals[idx] = nrm
			if _usa_impostores:
				datos_img[idx * 4] = nrm.x
				datos_img[idx * 4 + 1] = nrm.y
				datos_img[idx * 4 + 2] = nrm.z
				datos_img[idx * 4 + 3] = verts[idx].length()

	_job_verts = verts
	_job_normals = normals
	_job_img_parche = Image.create_from_data(RESOLUTION, RESOLUTION, false,
		Image.FORMAT_RGBAF, datos_img.to_byte_array()) if _usa_impostores else null

	var reproy := {}
	var listos := {}
	for clase in _job_actual:
		var d: Dictionary = _job_actual[clase]
		var xfs: Array = d["xf"]
		var claves: Array = d["clave"]
		var hundido: float = _hundido(clase)
		var radios := {}
		var n_xf := xfs.duplicate()
		for i in range(n_xf.size()):
			var xf: Transform3D = n_xf[i]
			var dir := xf.origin.normalized()
			var m := _muestra_parche(dir, verts, normals, center_dir, tangent, bitangent, half_angle, step, _parche_k)
			if m.is_empty():
				continue
			radios[claves[i]] = float(m[0])
			xf.origin = dir * (float(m[0]) - hundido)
			n_xf[i] = xf
		reproy[clase] = radios
		listos[clase] = {"src": d, "xf": n_xf,
			"buf": _buffer_de(n_xf, d["col"], d["nac"], d["muere"])}
	_job_reproy_r = reproy
	_job_reproy_listo = listos
	_job_actual = {}


# Una fila de la rejilla del parche (tarea de grupo, ver _calcular_en_hilo).
# Cada fila escribe SOLO su propia casilla de _job_filas.
func _calcula_fila(j: int) -> void:
	var fila := PackedVector3Array()
	fila.resize(RESOLUTION)
	var v := _job_half_angle * malla_g(-1.0 + float(j) * _job_step / _job_half_angle, _job_k)
	var n_reb: int = _job_reb_dir.size()
	var n_niv: int = _job_niv_dir.size()
	var cache_esf := {}
	var cache_nrm := {}
	var fila_w := PackedFloat32Array()
	fila_w.resize(RESOLUTION)
	var fila_n := PackedVector3Array()
	fila_n.resize(RESOLUTION)
	var fila_m := PackedFloat32Array()
	if _job_con_morph:
		fila_m.resize(RESOLUTION * 4)
	for i in range(RESOLUTION):
		var u := _job_half_angle * malla_g(-1.0 + float(i) * _job_step / _job_half_angle, _job_k)
		# Proyeccion tangente -> esfera. Con angulos pequeños la
		# distorsion es despreciable y evita trigonometria por vertice.
		var dir := (_job_center + _job_tangent * u + _job_bitangent * v).normalized()
		# Bajo el mar la malla sigue el FONDO (hasta FONDO_PARCHE), no la lamina:
		# recortada al nivel del mar, la orilla solo podia pasar por vertices y salia
		# en dientes de sierra a cada celda (16/10/2026). El agua la pintan las
		# rejillas del oceano, que cubren todo el parche, y el parche descarta su
		# agua honda; asi el mar corta la ladera en una linea continua.
		var w := 0.0
		if _job_celda_esfera > 0.0:
			w = smoothstep(_job_borde_desde, BORDE_HASTA,
				maxf(absf(u), absf(v)) / maxf(_job_half_angle, 1e-9))
		var r := 0.0
		if w < 1.0:
			var h := PatchTerrain.elevation_lod(dir, terrain_seed, _celda_vertice(u, v), planet_radius)
			h = maxf(h, _job_fondo)
			r = planet_radius + PatchTerrain.MIN_HEIGHT + h * _job_amp
		fila_w[i] = w
		if w > 0.0:
			var rn := _esfera_en(dir, cache_esf, cache_nrm)
			r = lerpf(r, rn.w, w)
			fila_n[i] = Vector3(rn.x, rn.y, rn.z)
		if n_reb > 0:
			r = _hunde_bajo_ciudad(dir, r)
		if n_niv > 0:
			r = _nivela_casas(dir, r)
		fila[i] = dir * r
		if _job_con_morph:
			_lo_de_antes(dir, r, fila_m, i * 4, cache_esf, cache_nrm)
	_job_filas[j] = fila
	_job_filas_w[j] = fila_w
	_job_filas_n[j] = fila_n
	_job_filas_m[j] = fila_m


# Lo que se veia antes en la direccion `dir` (ver MORPH_S): cuanto hay que
# subir (o bajar) el vertice nuevo, de radio `r`, para ponerlo alli, y la
# normal de alli. Del parche viejo si caia dentro; si no, de la esfera lejana
# con su hundimiento. Sin nada que medir, se queda donde esta.
func _lo_de_antes(dir: Vector3, r: float, out: PackedFloat32Array, k: int,
		cache_esf: Dictionary, cache_nrm: Dictionary) -> void:
	var m: Array = []
	if _job_v_hay:
		var bv: Array = _job_v_base
		m = _muestra_parche(dir, _job_v_verts, _job_v_normals, bv[0], bv[1], bv[2], bv[3], bv[4], bv[5])
	var r0 := r
	var n0 := Vector3.ZERO
	if not m.is_empty():
		r0 = float(m[0])
		n0 = m[1]
	elif _job_v_esfera:
		var rn := _esfera_en(dir, cache_esf, cache_nrm)
		r0 = rn.w + _job_v_sink
		n0 = Vector3(rn.x, rn.y, rn.z)
	out[k] = r0 - r
	if n0 == Vector3.ZERO:
		# Sin referencia: la normal nueva (el shader la mezcla consigo misma).
		out[k + 1] = 0.0
		out[k + 2] = 0.0
		out[k + 3] = 0.0
	else:
		out[k + 1] = n0.x
		out[k + 2] = n0.y
		out[k + 3] = n0.z


# Radio al que la esfera lejana DIBUJA la direccion `d` (sin su hundimiento): el
# plano del triangulo de su malla que la contiene, con los vertices desplazados
# como en planet_biomes (pt_surface_radius_lod con su celda). Misma topologia que
# SphereMesh::create_mesh_array de Godot: filas j de latitud (cos(PI j/(anillos+1)))
# y columnas i de longitud (sin, cos de TAU i/segmentos), y en cada cuadro los
# triangulos (P[i-1], P[i], T[i-1]) y (P[i], T[i], T[i-1]). Aproximarla con la
# funcion de terreno a esa celda no bastaba: entre vertices a 1,1 km la esfera es
# plana y en una vaguada quedaba decenas de metros por ENCIMA del borde del parche;
# como esta recortada dentro, por la rendija se veia el cielo (una raya azul clara
# siguiendo el cuadrado del parche, de pie en una loma: 20/10/2026).
func _esfera_en(d: Vector3, cache: Dictionary, cache_n: Dictionary) -> Vector4:
	var filas := _job_esf_anillos + 1
	var cols := _job_esf_seg
	var fj := acos(clampf(d.y, -1.0, 1.0)) / PI * float(filas)
	var phi := atan2(d.x, d.z)
	if phi < 0.0:
		phi += TAU
	var fi := phi / TAU * float(cols)
	var j := clampi(int(floor(fj)) + 1, 1, filas)
	var i := clampi(int(floor(fi)) + 1, 1, cols)
	var a := fi - float(i - 1)
	var b := fj - float(j - 1)
	var c0: Vector2i
	var c1: Vector2i
	var c2: Vector2i
	if a + b <= 1.0:
		c0 = Vector2i(j - 1, i - 1)
		c1 = Vector2i(j - 1, i)
		c2 = Vector2i(j, i - 1)
	else:
		c0 = Vector2i(j - 1, i)
		c1 = Vector2i(j, i)
		c2 = Vector2i(j, i - 1)
	var v0 := _vertice_esfera(c0.x, c0.y, cache)
	var v1 := _vertice_esfera(c1.x, c1.y, cache)
	var v2 := _vertice_esfera(c2.x, c2.y, cache)
	var e1 := v1 - v0
	var e2 := v2 - v0
	var nrm := e1.cross(e2)
	var den := nrm.dot(d)
	if absf(den) < 1e-12 or nrm.length_squared() < 1e-12:
		return Vector4(d.x, d.y, d.z, v0.length())
	var t := nrm.dot(v0) / den
	# Baricentricas del punto en el triangulo, para la normal de vertice interpolada.
	var q := d * t - v0
	var area := nrm.dot(nrm)
	var b1 := q.cross(e2).dot(nrm) / area
	var b2 := e1.cross(q).dot(nrm) / area
	var n_i := (_normal_esfera(c0.x, c0.y, cache_n) * (1.0 - b1 - b2)
		+ _normal_esfera(c1.x, c1.y, cache_n) * b1
		+ _normal_esfera(c2.x, c2.y, cache_n) * b2).normalized()
	return Vector4(n_i.x, n_i.y, n_i.z, t)


# Normal de un vertice de la esfera, como pt_surface_normal_lod en su shader
# (paso normal_eps de su material, no el de PlanetTerrain.surface_normal_lod).
func _normal_esfera(j: int, i: int, cache: Dictionary) -> Vector3:
	var clave := j * (_job_esf_seg + 1) + i
	if cache.has(clave):
		return cache[clave]
	var n := _dir_esfera(j, i)
	var up := Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT
	var t := up.cross(n).normalized()
	var b := n.cross(t)
	var eps := _job_esf_eps / planet_radius
	var nt := (n + t * eps).normalized()
	var nb := (n + b * eps).normalized()
	var p0 := n * _radio_lod_esfera(n)
	var nrm := (nt * _radio_lod_esfera(nt) - p0).cross(nb * _radio_lod_esfera(nb) - p0).normalized()
	if nrm.dot(n) < 0.0:
		nrm = -nrm
	cache[clave] = nrm
	return nrm


func _dir_esfera(j: int, i: int) -> Vector3:
	var th := PI * float(j) / float(_job_esf_anillos + 1)
	var ph := TAU * float(i) / float(_job_esf_seg)
	return Vector3(sin(ph) * sin(th), cos(th), cos(ph) * sin(th))


func _radio_lod_esfera(n: Vector3) -> float:
	var h := maxf(PatchTerrain.elevation_lod(n, terrain_seed, _job_celda_esfera, planet_radius), sea_level)
	return planet_radius + PatchTerrain.MIN_HEIGHT + h * _job_amp


func _vertice_esfera(j: int, i: int, cache: Dictionary) -> Vector3:
	var clave := j * (_job_esf_seg + 1) + i
	if cache.has(clave):
		return cache[clave]
	var n := _dir_esfera(j, i)
	var p := n * _radio_lod_esfera(n)
	cache[clave] = p
	return p


# Celda del nivel de detalle de un vertice: casi exacta en el tercio central
# (la nave se aleja hasta RECENTER_FRACTION del semiancho antes de rehacerlo)
# y fundida hasta la del parche a dos tercios. Fuera de los planetas grandes
# las dos son la misma.
func _celda_vertice(u: float, v: float) -> float:
	if _job_k > 0.001:
		# La celda que de verdad tiene la malla en ese punto (la mayor de sus dos lados).
		var h := maxf(_job_half_angle, 1e-9)
		return _job_cell_size * maxf(malla_dg(malla_ginv(u / h, _job_k), _job_k),
			malla_dg(malla_ginv(v / h, _job_k), _job_k))
	if _job_celda_cerca >= _job_cell_size:
		return _job_cell_size
	var d := sqrt(u * u + v * v) / maxf(_job_half_angle, 1e-9)
	return lerpf(_job_celda_cerca, _job_cell_size, smoothstep(0.34, 0.66, d))


# Baja el terreno bajo la plataforma de una ciudad hasta dejar libre el
# hueco del hangar. Devuelve el radio corregido.
#
# Es un TECHO, no un desplazamiento: donde el terreno ya esta por debajo
# no se toca nada, asi que una ciudad en un valle sigue viendose igual.
# Y se funde hasta el pie del talud, donde vale exactamente lo de antes.
func _hunde_bajo_ciudad(dir: Vector3, r: float) -> float:
	for k in range(_job_reb_dir.size()):
		# Cuerda por radio: a estas distancias -unos cientos de unidades
		# sobre un radio de 7000- la diferencia con el arco es de
		# milesimas, y evita un acos por vertice y ciudad.
		var d: float = dir.distance_to(_job_reb_dir[k]) * planet_radius
		if d >= _job_reb_r1[k]:
			continue
		var t: float = smoothstep(_job_reb_r0[k], _job_reb_r1[k], d)
		r = minf(r, lerpf(_job_reb_tope[k], r, t))
	return r


# La lista de indices solo depende del tamaño de la rejilla.
func _build_indices() -> PackedInt32Array:
	var indices := PackedInt32Array()
	indices.resize((RESOLUTION - 1) * (RESOLUTION - 1) * 6)
	var k := 0
	for j in range(RESOLUTION - 1):
		for i in range(RESOLUTION - 1):
			var a := j * RESOLUTION + i
			var b := a + 1
			var c := a + RESOLUTION
			var d := c + 1
			indices[k] = a; indices[k + 1] = c; indices[k + 2] = b
			indices[k + 3] = b; indices[k + 4] = c; indices[k + 5] = d
			k += 6
	return indices
