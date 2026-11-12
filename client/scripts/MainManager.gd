extends Node3D
const OpcionesVideo = preload("res://scripts/OpcionesVideo.gd")

const NAVE_INTERIOR = preload("res://scripts/NaveInterior.gd")
# Solo para saber si el piloto esta en una cueva (contexto_ayuda), como LuzSitio.
const CUEVAS = preload("res://scripts/CuevasPlaneta.gd")

@export var ship_scene: PackedScene
@onready var camera: Camera3D = $CameraOrbit
@onready var ships_container: Node3D = $ShipsContainer
@onready var hud_label: Label = $CanvasLayer/HUD/StatusLabel
var menu_pausa: CanvasLayer = null
var city_market: PanelContainer = null
# Un aviso que manda sobre el texto de estado unos segundos (p. ej. plataforma ocupada).
var _aviso_ext := ""
var _aviso_ext_t := 0.0
var housing_panel: PanelContainer = null
var deco_tienda: PanelContainer = null
var ship_audio: Node = null
var musica: Node = null
var radio: Node = null
var ia_nave: Node = null
# La guia del piloto nuevo (GuiaNovato.gd, server/novato.js).
var guia_novato: Node = null
# El ultimo estado de la nave propia que llego del servidor (contexto_ayuda lo lee).
var estado_propio: Dictionary = {}
var modo_a_pie: Node = null
var noticias: CanvasLayer = null
var death_screen: Control = null
# Lo que se ve y se oye de un combate (CombateFX.gd) y su HUD (CombateHUD.gd).
# Los drones de mineria (DronesMineria.gd): como se VE minar.
var drones_mineria: Node3D = null
# Pitido, escaneo y radar de los yacimientos (DetectorYacimientos.gd).
var detector_yacimientos: Node = null
# Los bancos de peces del mar (Cardumenes.gd): se ven, salen en el radar y en el escaneo.
var cardumenes: Node = null
# Naufragios, pecios y alijos del mar (Salvamento.gd).
var salvamento: Node = null
# Las señales de los hitos (Senales.gd): radar, [R], registrar y recoger.
var senales: Node = null
# El Cuaderno de hitos (CuadernoHitos.gd): Mayus+R.
var cuaderno_hitos: Control = null
var combate_fx: Node3D = null
var combate_hud: Control = null
# id -> {nombre, faccion, criminal} de cada nave del ultimo estado del
# servidor: para saber cuales son enemigas ([F3]).
var bandos: Dictionary = {}
# [F3] solo mira hasta aqui: lo que cabe en el radar.
const ALCANCE_F3 := 9000.0
# Los cañones apuntados con el morro (Canones.gd, fase 2).
var canones: Node = null

# UI de Overview y Target Locks
@onready var overview_list: VBoxContainer = $CanvasLayer/HUD/OverviewPanel/Margin/VBox/Scroll/OverviewList
@onready var overview_count_label: Label = $CanvasLayer/HUD/OverviewPanel/Margin/VBox/TitleRow/OverviewCount
@onready var target_lock_panel: PanelContainer = $CanvasLayer/HUD/TargetLockPanel
@onready var target_title_label: Label = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/TargetTitle
@onready var target_stats_label: Label = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/TargetStats
@onready var target_bars: VBoxContainer = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/Bars
@onready var shield_bar: ProgressBar = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/Bars/ShieldRow/ShieldBar
@onready var armor_bar: ProgressBar = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/Bars/ArmorRow/ArmorBar
@onready var hull_bar: ProgressBar = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/Bars/HullRow/HullBar
@onready var btn_approach: Button = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/HBoxActions/BtnApproach
@onready var btn_formacion: Button = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/HBoxActions/BtnFormacion
var btn_minar: Button = null
@onready var btn_unlock: Button = $CanvasLayer/HUD/TargetLockPanel/Margin/VBox/HBoxActions/BtnUnlock
@onready var btn_laser: Button = $CanvasLayer/HUD/ModulePanel/Margin/HBox/BtnLaser
@onready var btn_land: Button = $CanvasLayer/HUD/ModulePanel/Margin/HBox/BtnLand
@onready var btn_stop: Button = $CanvasLayer/HUD/ModulePanel/Margin/HBox/BtnStop
@onready var pilot_name_label: Label = $CanvasLayer/HUD/PilotPanel/Margin/VBox/PilotName
@onready var pilot_credits_label: Label = $CanvasLayer/HUD/PilotPanel/Margin/VBox/PilotCredits
@onready var pilot_cargo_label: Label = $CanvasLayer/HUD/PilotPanel/Margin/VBox/PilotCargo
@onready var pilot_system_label: Label = $CanvasLayer/HUD/PilotPanel/Margin/VBox/PilotSystem
@onready var cargo_bar: ProgressBar = $CanvasLayer/HUD/CargoPanel/Margin/VBox/CargoBar
@onready var peso_label: Label = $CanvasLayer/HUD/CargoPanel/Margin/VBox/PesoLabel
@onready var capacitor_bar: ProgressBar = $CanvasLayer/HUD/CargoPanel/Margin/VBox/CapacitorBar
@onready var cargo_value_labels: Dictionary = {
	"Feldespato": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowFeldespato/Val,
	"Corindón": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowCorindón/Val,
	"Piroxeno": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowPiroxeno/Val,
	"Agua Pesada": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowAgua/Val,
	# Los del mar (yacimientos submarinos): su fila solo se ve si se llevan.
	"Salmuera": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowSalmuera/Val,
	"Cristal Abisal": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowCristal/Val,
	"Clatrato de Gas": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowClatrato/Val,
	# La pesca: igual, solo si se lleva.
	"Sardina Estelar": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowSardina/Val,
	"Atún de Plata": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowAtun/Val,
	"Bacalao Polar": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowBacalao/Val,
	"Calamar Abisal": $CanvasLayer/HUD/CargoPanel/Margin/VBox/RowCalamar/Val,
}
const PESCADO := ["Sardina Estelar", "Atún de Plata", "Bacalao Polar", "Calamar Abisal"]
const MINERALES_DEL_MAR := ["Salmuera", "Cristal Abisal", "Clatrato de Gas",
	"Sardina Estelar", "Atún de Plata", "Bacalao Polar", "Calamar Abisal"]

var active_ships: Dictionary = {} # ship_id -> ShipController node
# Lo ultimo de la bodega de mineral (world_state), para la refineria de a bordo.
var ultimo_cargo_hold: Dictionary = {}
var _refinar_boton: Button = null
var _refinar_estado: Label = null
var local_ship_node: Node3D = null
# La sesion a pie dentro de una estacion abandonada (EstacionSesion.gd), o
# null. Mientras exista, la nave esta aparcada en la esclusa y nada de lo de
# volar o de caminar por fuera responde.
var estacion_sesion: Node = null
# El rumor de la refineria de a bordo, oido desde lejos (RefineriaRumor.gd).
var refineria_rumor: Node = null
const ALCANCE_ACOPLE_ESTACION := 240.0
var _estacion_avisada := ""
var current_locked_target_id: String = ""
var current_formacion_id: String = ""
# 'uniendose' mientras va hacia el costado de la guia, 'en_formacion' ya en su sitio.
var formacion_estado: String = ""
# El seguro de las armas: el boton del panel de modulos y lo que dijo el
# servidor la ultima vez (para avisar solo al cambiar).
var btn_armas: Button = null
var armas_armadas := false
# Metros en diagonal hasta la nave de delante en la V (server/formacion.js: 15..300).
const FORMACION_SEPARACION := 50.0

# Diccionario persistente para las filas de la Visión General (Overview UI)
var overview_rows: Dictionary = {}

# --- Item 13 del ROADMAP: sensacion de peligro ---
#
# El overview pasivo solo enseña lo que cae dentro de este radio: antes
# se veia el sistema entero gratis, sin ningun coste ni decision de por
# medio. Mas alla de esto hace falta pedir un escaneo -[R]-, que dura
# poco y tiene que recargar, asi que encenderlo es una decision, no un
# estado permanente.
const ALCANCE_PASIVO := 2500.0
const ESCANEO_DURACION_MS := 8000
const ESCANEO_COOLDOWN_MS := 25000
var escaneo_hasta_ms: int = 0
var escaneo_disponible_ms: int = 0
# Quien me tenia fijado en el ULTIMO estado del mundo, para avisar solo
# en el instante en que alguien empieza a apuntarme, no en cada tick
# mientras dura.
var fijando_sobre_mi: Dictionary = {}

var flight_controls: Node = null
var radar: Control = null
var ifcs_hud: Control = null
# El oficio de transportista: la terminal de contratos (se abre desde un
# puesto) y el seguimiento en pantalla, en su propia capa porque tiene que
# verse tambien a pie, con el HUD de vuelo escondido.
var contratos_panel: Node = null
var seguimiento_contratos: Control = null
# El mapa de la galaxia y el motor de salto [F4] (server/galaxia.js).
var mapa_galactico: Node = null
# El ritual del salto: rumbo a la estrella, velocidad, la palanca y el
# hiperespacio (MotorSalto.gd).
var motor_salto: Node = null
var escuadron: Node = null
var intercambio: Node = null
var misiones: Node = null


func _ready() -> void:
	add_to_group("main_manager")
	# Lo que se dibuja a mano (draw_string con ThemeDB.fallback_font: mira,
	# mapa, radar...) con la misma letra que los paneles.
	ThemeDB.fallback_font = UIStyle.FUENTE
	add_child(UIStyle.SONIDOS.new())
	# SSAO solo a pie: volando costaba 12,5 ms de GPU (ver SsaoSegunSitio.gd).
	var we_ssao := get_node_or_null("WorldEnvironment") as WorldEnvironment
	if we_ssao and we_ssao.environment:
		var ssao := preload("res://scripts/SsaoSegunSitio.gd").new()
		ssao.name = "SsaoSegunSitio"
		add_child(ssao)
		ssao.setup(self, we_ssao.environment)
		# Opciones de video (F9): despues de SsaoSegunSitio, que con
		# CALIDAD_ALTA ya ha puesto lo suyo.
		var video: Node = OpcionesVideo.new()
		video.name = "OpcionesVideo"
		add_child(video)
		video.setup(self, we_ssao.environment)
		# Controles y sonido (Mayús+F9): teclas reasignables, raton, gamepad y volumenes.
		var controles: Node = load("res://scripts/OpcionesControles.gd").new()
		controles.name = "OpcionesControles"
		add_child(controles)
		controles.setup(self)
		# Modo foto (Ctrl+P): camara libre, sin HUD, y la foto a Imagenes.
		var foto: CanvasLayer = load("res://scripts/ModoFoto.gd").new()
		foto.name = "ModoFoto"
		foto.setup(self, we_ssao.environment)
		add_child(foto)
		# Modo director (solo admins, dentro del modo foto): animaticas para los cortos.
		var director: Node = load("res://scripts/DirectorModo.gd").new()
		director.name = "DirectorModo"
		director.setup(self, foto)
		foto.add_child(director)
	# Aplicar tema visual sci-fi al HUD completo.
	var hud := get_node_or_null("CanvasLayer/HUD")
	if hud:
		hud.theme = UIStyle.build_theme()

	# Filtros de imagen (F10). Se monta siempre, pero el pase de pantalla
	# solo se dibuja si hay algun filtro encendido.
	var post_script = load("res://scripts/PostProceso.gd")
	if post_script:
		var post = post_script.new()
		post.name = "PostProceso"
		add_child(post)

	# Luz del sitio: a ras de un planeta apaga el relleno azul del espacio y
	# le da hora al sol (ver LuzSitio.gd). En el espacio no cambia nada.
	var luz_sitio = load("res://scripts/LuzSitio.gd").new()
	luz_sitio.name = "LuzSitio"
	add_child(luz_sitio)

	# Trafico ambiental: formaciones de Freelancer que pasan cerca en los
	# planetas (solo visual, ver TraficoAmbiental.gd).
	var trafico = load("res://scripts/TraficoAmbiental.gd").new()
	trafico.name = "TraficoAmbiental"
	add_child(trafico)
	# Y gente paseando en grupos a ras de suelo (PeatonesAmbiente.gd).
	var peatones = load("res://scripts/PeatonesAmbiente.gd").new()
	peatones.name = "PeatonesAmbiente"
	add_child(peatones)
	# Y alguno que pasa en speeder (SpeedersAmbiente.gd).
	var speeders = load("res://scripts/SpeedersAmbiente.gd").new()
	speeders.name = "SpeedersAmbiente"
	add_child(speeders)

	# Mandos de vuelo atmosferico: se activan solos al entrar en atmosfera.
	var fc_script = load("res://scripts/FlightControls.gd")
	if fc_script:
		flight_controls = fc_script.new()
		flight_controls.name = "FlightControls"
		add_child(flight_controls)

	# Radar atmosferico.
	var radar_script = load("res://scripts/AtmosphereRadar.gd")
	if radar_script and hud:
		radar = radar_script.new()
		radar.name = "RadarAtmosferico"
		hud.add_child(radar)
		radar.main_node = self

	# HUD del sistema de vuelo (IFCS): trayectoria, velocidad, modos, fuerza G.
	var ifcs_hud_script = load("res://scripts/IFCSHud.gd")
	if ifcs_hud_script and hud:
		ifcs_hud = ifcs_hud_script.new()
		ifcs_hud.name = "IFCSHud"
		ifcs_hud.main_node = self
		hud.add_child(ifcs_hud)
	# Las torretas de la IA de a bordo: vista desde popa, estado y consejo (TorretasHud.gd).
	if hud:
		var torretas_hud: Control = load("res://scripts/TorretasHud.gd").new()
		torretas_hud.name = "TorretasHud"
		torretas_hud.main_node = self
		hud.add_child(torretas_hud)
	hud_limpio = load("res://scripts/HudLimpio.gd").new()
	hud_limpio.setup(self)
	add_child(hud_limpio)
	# La mochila con [I] en cualquier sitio (MochilaGlobal.gd).
	var mochila_global: CanvasLayer = load("res://scripts/MochilaGlobal.gd").new()
	mochila_global.setup(self)
	add_child(mochila_global)

	var capa_seguimiento := CanvasLayer.new()
	capa_seguimiento.name = "CapaSeguimientoContratos"
	capa_seguimiento.layer = 9
	add_child(capa_seguimiento)
	seguimiento_contratos = load("res://scripts/SeguimientoContrato.gd").new()
	capa_seguimiento.add_child(seguimiento_contratos)
	# Los viajeros a bordo (server/viajeros.js) y su parte de vuelo al llegar.
	capa_seguimiento.add_child(load("res://scripts/ViajerosHUD.gd").new())
	add_child(load("res://scripts/ParteVuelo.gd").new())
	# Los viajeros sentados en sus asientos de pasaje (fase 2).
	add_child(load("res://scripts/ViajerosCabina.gd").new())
	contratos_panel = load("res://scripts/ContratosPanel.gd").new()
	add_child(contratos_panel)
	mapa_galactico = load("res://scripts/MapaGalactico.gd").new()
	add_child(mapa_galactico)
	motor_salto = load("res://scripts/MotorSalto.gd").new()
	add_child(motor_salto)

	# Sonido de la nave.
	var audio_script = load("res://scripts/ShipAudio.gd")
	if audio_script:
		ship_audio = audio_script.new()
		add_child(ship_audio)

	# Bajarse de la nave dentro del hangar (F).
	var pie_script = load("res://scripts/ModoAPie.gd")
	if pie_script:
		modo_a_pie = pie_script.new()
		add_child(modo_a_pie)

	# Probador del personaje a pie (O): cambiar de atuendo.
	var probador_script = load("res://scripts/MenuAtuendo.gd")
	if probador_script:
		add_child(probador_script.new())

	# Noticias del mundo, como texto en pantalla.
	var noticias_script = load("res://scripts/Noticias.gd")
	if noticias_script:
		noticias = noticias_script.new()
		add_child(noticias)
		# Las noticias de eventos las cuenta la radio (Radio.gd); el cartel
		# queda para cuando el locutor no puede hablar.
		NetworkManager.noticia.connect(func(texto, info):
			if radio:
				radio.noticia_de_texto(texto, info)
			else:
				noticias.anuncia(texto))
		# Item 8: recompensa por NPC y aviso de seguridad. Mismo cartel que
		# las noticias del mundo -no hace falta una UI nueva para dos
		# mensajes que ya caben en una linea de texto.
		NetworkManager.bounty_received.connect(func(creditos, de):
			noticias.anuncia(tr('💰 Recompensa: +') + str(creditos) + tr(' cr. por ') + de))
		NetworkManager.criminal_flagged.connect(func(_sistema, _hasta, texto):
			noticias.anuncia('⚠ ' + texto))
		# Bases del desierto (server/antiaereo.js): entrar en su zona antiaerea.
		NetworkManager.base_aviso.connect(func(d):
			avisa(str(d.get("texto", "")))
			noticias.anuncia(str(d.get("texto", ""))))
		# Nace una base en otro sitio (se mudo una limpia): el rumor, en titulares.
		NetworkManager.base_noticia.connect(func(d): noticias.anuncia(str(d.get("texto", ""))))
		NetworkManager.base_limpia.connect(func(d): noticias.anuncia(str(d.get("texto", ""))))
		# El taller (server/juego/industria.js): lo que termina la serie, las
		# piezas que se gastan y los planos aprendidos llegan con el panel cerrado.
		NetworkManager.industria.connect(_al_aviso_taller)
		# Item 14.2: la mineria ya avisa por que se detiene o salta un
		# pulso, en vez de fallar en silencio como antes -bodega llena y
		# fuera de rango tampoco decian nada-.
		NetworkManager.refineria_cambio.connect(_al_cambiar_refineria)
		# La refineria trabajando se oye amortiguada en toda la nave.
		refineria_rumor = preload("res://scripts/RefineriaRumor.gd").new()
		refineria_rumor.main = self
		add_child(refineria_rumor)
		NetworkManager.formacion.connect(_on_formacion)
		NetworkManager.mining_halted.connect(func(motivo):
			var texto: String = {
				"sin_condensador": "⚡ Condensador al mínimo: el láser minero espera a que regenere",
				"bodega_llena": "📦 Bodega llena: extracción detenida · ⚙ Refinar la vacía en cajas",
				"fuera_de_rango": "📡 Fuera de alcance del asteroide: extracción detenida",
				"sin_yacimiento": "⛏️ Sin yacimiento minable aquí -océano, lava o plataforma de ciudad",
				"no_posado": "🛬 Hay que aterrizar antes de poder minar la superficie",
			}.get(motivo, "Extracción detenida")
			noticias.anuncia(texto))

	# Musica de fondo. En su propio bus, para poder equilibrarla contra
	# el motor y el viento sin tocarlos.
	var musica_script = load("res://scripts/MusicaFondo.gd")
	if musica_script:
		musica = musica_script.new()
		add_child(musica)

	# La radio del mundo: una emision unica que programa el servidor.
	var radio_script = load("res://scripts/Radio.gd")
	if radio_script:
		radio = radio_script.new()
		radio.musica = musica
		radio.noticias = noticias
		add_child(radio)

	# El chat entre pilotos (server/chat.js): [Intro] para escribir.
	var chat_script = load("res://scripts/Chat.gd")
	if chat_script:
		var chat = chat_script.new()
		chat.name = "Chat"
		chat.noticias = noticias
		chat.main = self
		add_child(chat)

	# Escuadron, ficha del piloto y amigos (server/grupos.js): [F6].
	var escuadron_script = load("res://scripts/Escuadron.gd")
	if escuadron_script:
		escuadron = escuadron_script.new()
		escuadron.noticias = noticias
		escuadron.main = self
		add_child(escuadron)

	# Intercambio entre pilotos y traspaso de cajas (server/comercio.js).
	var intercambio_script = load("res://scripts/Intercambio.gd")
	if intercambio_script:
		intercambio = intercambio_script.new()
		intercambio.main = self
		add_child(intercambio)
	# Fase 4 del multijugador: contenedor de botin y escoltas.
	var misiones_script = load("res://scripts/Misiones.gd")
	if misiones_script:
		misiones = misiones_script.new()
		misiones.main = self
		misiones.noticias = noticias
		add_child(misiones)

	# La IA de a bordo: comenta lo que le pasa al piloto (server/ia_nave).
	var ia_script = load("res://scripts/IANave.gd")
	if ia_script:
		ia_nave = ia_script.new()
		add_child(ia_nave)
	# La guia del primer dia, los avisos de la primera vez y los hitos (server/novato.js).
	var guia_script = load("res://scripts/GuiaNovato.gd")
	if guia_script:
		guia_novato = guia_script.new()
		guia_novato.main = self
		add_child(guia_novato)

	# La torre de control de cada ciudad, con la voz de Cintia (server/torre).
	var torre_script = load("res://scripts/TorreControl.gd")
	if torre_script:
		add_child(torre_script.new())
	# Lo que la torre enciende en el mundo: pasillo, PAPI y luces del pozo.
	var pasillo_script = load("res://scripts/PasilloAproximacion.gd")
	if pasillo_script:
		add_child(pasillo_script.new())
	# El HUD proyectado en la cupula (horizonte, rumbo, destino, senda).
	var hud_cristal_script = load("res://scripts/HudCristal.gd")
	if hud_cristal_script:
		add_child(hud_cristal_script.new())
	# Radioaltimetro, baliza y tonos de senda: la aproximacion de oido.
	var instrumentos_script = load("res://scripts/InstrumentosSonoros.gd")
	if instrumentos_script:
		add_child(instrumentos_script.new())
	# El mapa de relieve de la pagina MAPA de las pantallas.
	var mapa_script = load("res://scripts/MapaMovil.gd")
	if mapa_script:
		add_child(mapa_script.new())

	# Pantalla de muerte.
	var muerte_script = load("res://scripts/DeathScreen.gd")
	if muerte_script and hud:
		death_screen = muerte_script.new()
		hud.add_child(death_screen)

	_monta_refinar()

	# Mercado de ciudad.
	var mercado_script = load("res://scripts/CityMarket.gd")
	if mercado_script and hud:
		city_market = mercado_script.new()
		hud.add_child(city_market)
		city_market.offset_top = 360.0

	# Panel de vivienda. Se abre a mano con [V] caminando por la
	# superficie -a diferencia del mercado, no depende de estar posado
	# sobre nada concreto: cualquier punto del planeta puede ser una
	# parcela.
	#
	# Va en su PROPIA CanvasLayer, no dentro de "hud": dock_in_hangar()
	# apaga "hud" entero (`hud.visible = false`) al bajarse a pie en
	# campo abierto -que es EXACTAMENTE cuando hace falta este panel-, y
	# no lo vuelve a encender hasta volver a subir a la nave. Metido
	# dentro de "hud" el panel podia marcarse visible por dentro y no
	# dibujarse nunca, porque un ancestro invisible se lleva por delante
	# a todos sus hijos sin mirar su propio `visible`.
	var vivienda_script = load("res://scripts/HousingPanel.gd")
	if vivienda_script:
		var capa_vivienda := CanvasLayer.new()
		capa_vivienda.name = "CapaVivienda"
		add_child(capa_vivienda)
		housing_panel = vivienda_script.new()
		capa_vivienda.add_child(housing_panel)

	# Tienda de decoracion: la abren los locales de la galeria del subte
	# (GaleriaTiendas.gd). Tambien en su propia capa.
	var tienda_script = load("res://scripts/DecoTienda.gd")
	if tienda_script:
		var capa_tienda := CanvasLayer.new()
		capa_tienda.name = "CapaTiendaDeco"
		capa_tienda.layer = 20
		add_child(capa_tienda)
		deco_tienda = tienda_script.new()
		capa_tienda.add_child(deco_tienda)

	# Editor de mapa (F10, solo admins): EditorMapa.gd. Lo editado lo dibuja MapaEditado (autoload).
	var editor_script = load("res://scripts/EditorMapa.gd")
	if editor_script:
		add_child(editor_script.new())

	# Boton de salir (esquina inferior derecha, solo con el cursor suelto).
	add_child(load("res://scripts/BotonSalir.gd").new())
	# Menu de Esc: Continuar, opciones, ayuda y salir.
	menu_pausa = load("res://scripts/MenuPausa.gd").new()
	menu_pausa.name = "MenuPausa"
	menu_pausa.main = self
	add_child(menu_pausa)
	# Guia para nuevos jugadores (F12, o el boton "❓ Ayuda" junto al de salir).
	var ayuda = load("res://scripts/AyudaJuego.gd").new()
	ayuda.name = "AyudaJuego"
	add_child(ayuda)

	# El proceso que renderiza una animatica (-- --rodaje=<nombre>): sin login, entra como
	# sesion de rodaje del admin (RodajeRender.gd).
	var rodaje_nombre: String = load("res://scripts/RodajeRender.gd").nombre_pedido()
	if rodaje_nombre != "":
		var rodaje: Node = load("res://scripts/RodajeRender.gd").new()
		rodaje.name = "RodajeRender"
		rodaje.setup(self, rodaje_nombre)
		add_child(rodaje)
	# Panel de Autenticación / Login de Piloto.
	var login_script = load("res://scripts/LoginPanel.gd")
	if login_script and hud and rodaje_nombre == "":
		var login_panel = login_script.new()
		hud.add_child(login_panel)
		if death_screen:
			hud.move_child(death_screen, hud.get_child_count() - 1)

	NetworkManager.aterrizaje_denegado.connect(func(info):
		# A la boca del hangar se baja por turnos (server/hangar_ciudad.js): la torre avisa cuando toque.
		var puesto := int(info.get("puesto", 0))
		if puesto > 1:
			_aviso_ext = tr("Hangar con tráfico: eres el n.º %d en la cola. La torre te avisará cuando te toque") % puesto
		else:
			_aviso_ext = tr("Plataforma ocupada: espera %d s e inténtalo de nuevo") % int(info.get("espera", 20))
		_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 5.0)
	NetworkManager.hangar_result.connect(func(info):
		if not bool(info.get("ok", true)):
			var m := {"nave_guardada": "Tu nave está guardada: pídela en el terminal (E)", "hangar_ocupado": "La plataforma del hangar está ocupada",
				"boca_ocupada": tr("Otra nave está en la boca del hangar: espera %d s") % maxi(1, int(info.get("espera", 5))),
				"no_tienes_nave_guardada": "No tienes ninguna nave guardada en este hangar", "ya_pedida": "Tu nave ya está saliendo del almacén",
				"motores_apagados": "Motores apagados: enciéndelos antes de despegar", "motores_frios": "Motores calentando: espera a que estén al 100 %"}
			_aviso_ext = str(m.get(str(info.get("motivo", "")), "No se puede despegar ahora"))
			_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 4.0)
	NetworkManager.world_state_updated.connect(_on_world_state_updated)
	NetworkManager.estacion_entrada.connect(_entra_en_estacion)
	NetworkManager.estacion_fuera.connect(func(d): sale_de_estacion(str(d.get("motivo", "")), d))
	NetworkManager.estacion_denegada.connect(func(info):
		if estacion_sesion == null:
			_aviso_ext = "🛰 " + str(info.get("razon", ""))
			_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 4.0)
	NetworkManager.player_initialized.connect(_on_player_initialized)
	NetworkManager.connected_to_server.connect(_on_connected)
	NetworkManager.disconnected_from_server.connect(_on_disconnected)
	NetworkManager.weapon_fired.connect(_on_weapon_fired)
	NetworkManager.ship_destroyed.connect(_on_ship_destroyed)
	_monta_combate()
	NetworkManager.system_changed.connect(_on_system_changed)
	NetworkManager.auth_success.connect(func(_n, _t): _registra_sistema_editado(NetworkManager.current_system_id))
	NetworkManager.auth_success.connect(func(_n, _t): _arranca_junto_al_asiento.call_deferred())
	NetworkManager.mining_pulse.connect(_on_mining_pulse)
	NetworkManager.planet_mining_pulse.connect(_on_planet_mining_pulse)
	
	if btn_laser: btn_laser.pressed.connect(_on_btn_laser_pressed)
	if btn_land: btn_land.pressed.connect(func(): toggle_landing())
	if btn_stop: btn_stop.pressed.connect(_on_btn_stop_pressed)
	if btn_unlock: btn_unlock.pressed.connect(_on_btn_unlock_pressed)
	if btn_approach: btn_approach.pressed.connect(_on_btn_approach_pressed)
	if btn_formacion: btn_formacion.pressed.connect(_on_btn_formacion_pressed)
	# MINAR en el panel del objetivo: asteroides, o el planeta con la nave posada.
	if btn_formacion and btn_formacion.get_parent():
		btn_minar = Button.new()
		btn_minar.name = "BtnMinar"
		btn_minar.text = "⛏ Minar"
		btn_minar.visible = false
		btn_minar.pressed.connect(func():
			if current_locked_target_id != "":
				NetworkManager.send_mine_asteroid(current_locked_target_id))
		btn_formacion.get_parent().add_child(btn_minar)
	
	var hbox_modules = get_node_or_null("CanvasLayer/HUD/ModulePanel/Margin/HBox")
	if hbox_modules:
		var btn_hangar = Button.new()
		btn_hangar.name = "BtnHangar"
		btn_hangar.text = "🚶 Hangar 3D [H]"
		btn_hangar.modulate = Color(0.4, 0.9, 1.0)
		btn_hangar.pressed.connect(func(): dock_in_hangar())
		hbox_modules.add_child(btn_hangar)
		btn_armas = Button.new()
		btn_armas.name = "BtnArmas"
		btn_armas.tooltip_text = "Seguro de las armas: en seguro no salen ni cañones, ni misiles, ni el láser de combate"
		btn_armas.pressed.connect(func(): toggle_armamento())
		hbox_modules.add_child(btn_armas)
		_pinta_btn_armas(false)
		var btn_misil = Button.new()
		btn_misil.name = "BtnMisil"
		btn_misil.text = "🚀 Misil [F2]"
		btn_misil.modulate = Color(1.0, 0.7, 0.4)
		btn_misil.pressed.connect(func(): lanza_misil())
		hbox_modules.add_child(btn_misil)
		var btn_enemigo = Button.new()
		btn_enemigo.name = "BtnEnemigo"
		btn_enemigo.text = "🎯 Enemigo [F3]"
		btn_enemigo.modulate = Color(1.0, 0.5, 0.45)
		btn_enemigo.pressed.connect(func(): fija_enemigo_cercano())
		hbox_modules.add_child(btn_enemigo)
	
	if hud_label:
		hud_label.text = "Conectando al servidor espacial multisectorial..."

# Lo que los admins pongan en el espacio de este sistema (MapaEditado.gd): coordenadas del servidor,
# las mismas en las que se colocan las naves.
var _sistema_editado := ""


func _registra_sistema_editado(sys_id: String) -> void:
	var me := get_node_or_null("/root/MapaEditado")
	if me == null or ships_container == null or sys_id == "":
		return
	if _sistema_editado != "" and _sistema_editado != sys_id:
		me.quita_marco("sistema", _sistema_editado)
	_sistema_editado = sys_id
	me.registra_marco("sistema", sys_id, ships_container, 0, Callable(), 3.2)


func _on_connected() -> void:
	if hud_label:
		hud_label.text = tr("Conectado · sector ") + NetworkManager.current_system_name

func _on_disconnected() -> void:
	if hud_label:
		hud_label.text = "¡Desconectado del Servidor!"

func _on_system_changed(sys_id: String, sys_name: String) -> void:
	print("[MainManager] Limpiando sector anterior para cargar: ", sys_name)
	clear_all_ships()
	# Un rumbo a un material (fija_ruta) era de este sistema: en el otro no vale.
	if ruta_id.begins_with("material:"):
		ruta_id = ""
		ruta_pos = Vector3.INF
		ruta_nombre = ""
	if combate_fx:
		combate_fx.limpia()
	_registra_sistema_editado(sys_id)
	if hud_label:
		hud_label.text = tr("🌀 ¡SALTO DE PUERTA COMPLETADO! Bienvenido a: ") + sys_name

func clear_all_ships() -> void:
	for s_id in active_ships.keys():
		var node = active_ships[s_id]
		if is_instance_valid(node):
			node.queue_free()
	active_ships.clear()
	
	for s_id in overview_rows.keys():
		var row = overview_rows[s_id]
		if is_instance_valid(row.hbox):
			row.hbox.queue_free()
	overview_rows.clear()
	
	current_locked_target_id = ""
	current_formacion_id = ""
	if target_lock_panel: target_lock_panel.visible = false

func _on_player_initialized(player_id: String, ship_data: Dictionary) -> void:
	print("[MainManager] Mi nave inicializada: ", player_id)

func _on_world_state_updated(ships_data: Array) -> void:
	var updated_ids: Dictionary = {}
	_avisa_estacion_cercana()

	# Aviso de fijacion entrante: si alguien empieza a apuntarme -no
	# seguia apuntandome ya-, un cartel. Sin esto el primer indicio de
	# que alguien va a por ti era el laser en si.
	var nuevos_fijando: Dictionary = {}
	for s_data in ships_data:
		var s_id = s_data.get("id", "")
		if s_id == NetworkManager.local_player_id: continue
		if str(s_data.get("lockedTargetId", "")) != NetworkManager.local_player_id: continue
		nuevos_fijando[s_id] = true
		if not fijando_sobre_mi.has(s_id) and noticias:
			noticias.anuncia("⚠ ¡" + str(s_data.get("name", s_id)) + tr(" te ha fijado como objetivo!"))
	fijando_sobre_mi = nuevos_fijando
	if drones_mineria:
		drones_mineria.actualiza(ships_data)

	for s_data in ships_data:
		var s_id = s_data.get("id", "")
		updated_ids[s_id] = true
		
		var ship_node: Node3D = null
		if active_ships.has(s_id) and is_instance_valid(active_ships[s_id]):
			ship_node = active_ships[s_id]
		else:
			if ship_scene:
				ship_node = ship_scene.instantiate()
				ships_container.add_child(ship_node)
				
				var is_local = (s_id == NetworkManager.local_player_id)
				var p_name = s_data.get("name", "Nave_" + s_id)
				# Los datos van con el alta: el tipo de entidad decide que casco
				# se monta, y despues de montarlo ya no se puede cambiar.
				ship_node.setup(s_id, p_name, is_local, s_data)
				
				if is_local:
					local_ship_node = ship_node
					if camera and camera.has_method("update_camera_transform"):
						camera.target_node = local_ship_node
					_arranca_junto_al_asiento.call_deferred()

				active_ships[s_id] = ship_node
		
		if ship_node and ship_node.has_method("update_server_state"):
			ship_node.update_server_state(s_data)

		if s_id == NetworkManager.local_player_id:
			var raw_locked = s_data.get("lockedTargetId", "")
			var locked_id: String = str(raw_locked) if raw_locked != null else ""
			
			var raw_form = s_data.get("formacionId", "")
			current_formacion_id = str(raw_form) if raw_form != null else ""
			formacion_estado = str(s_data.get("formacionEstado", "")) if s_data.get("formacionEstado") != null else ""
			
			if locked_id != "" and active_ships.has(locked_id):
				current_locked_target_id = locked_id
				update_target_lock_ui(locked_id)
			else:
				current_locked_target_id = ""
				if target_lock_panel: target_lock_panel.visible = false
				
			var is_firing = s_data.get("isFiringWeapon", false)
			var armado_ahora := bool(s_data.get("armado", false))
			if armado_ahora != armas_armadas:
				armas_armadas = armado_ahora
				_pinta_btn_armas(armado_ahora)
				_aviso_ext = "⚔ ARMAS ARMADAS" if armado_ahora else "🔒 Armas en seguro"
				_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 2.5
			var is_warping = s_data.get("isWarping", false)
			var is_mining = s_data.get("isMining", false)
			var is_mining_planet = s_data.get("isMiningPlanet", false)
			# El espacio ocupado lo dice el SERVIDOR. Sumar las unidades
			# aqui era contarlas como metros cubicos, y desde que una
			# unidad de mineral ocupa veinticinco la cuenta salia
			# veinticinco veces corta: la barra de bodega marcaba 20 de
			# 500 con la bodega llena.
			var cargo_cap = s_data.get("cargoCapacity", 500)
			var cargo_used = int(s_data.get("cargoUsed", 0))
			var cargo_hold = s_data.get("cargoHold", {})
			if cargo_hold is Dictionary:
				_actualiza_panel_bodega(cargo_hold, cargo_used, cargo_cap)
			_actualiza_panel_condensador(s_data)
			if combate_hud:
				combate_hud.misiles = int(s_data.get("misiles", 0))
				combate_hud.misiles_max = int(s_data.get("misilesMax", 0))
				combate_hud.recarga = float(s_data.get("misilRecarga", 0.0))
				combate_hud.objetivo = active_ships.get(current_locked_target_id) if current_locked_target_id != "" else null
				combate_hud.en_vuelo = not bool(s_data.get("isLanded", false)) and current_hangar_node == null 					and estacion_sesion == null and not (modo_a_pie != null and modo_a_pie.a_pie())
			_actualiza_peso_carga(cargo_used, cargo_cap)

			_actualiza_panel_piloto(s_data, cargo_used, cargo_cap)

			if city_market:
				city_market.a_pie = current_hangar_node != null or estacion_sesion != null 					or (modo_a_pie != null and modo_a_pie.a_pie())
				city_market.actualiza(s_data)
			if deco_tienda:
				deco_tienda.actualiza(s_data)
			if detector_yacimientos:
				# Los muebles de puente fabricados alargan el detector (deco_mejoras.js).
				detector_yacimientos.alcance = 1.0 + float(s_data.get("detectorExtra", 0.0))
			if ship_audio:
				ship_audio.actualiza(s_data)
				if is_instance_valid(local_ship_node) and "agua_bajo_nave" in local_ship_node:
					ship_audio.pon_agua(float(local_ship_node.agua_bajo_nave))
				if camera:
					ship_audio.pon_cabina(bool(camera.cockpit_mode))
			if radio:
				# La radio de a bordo se oye con el piloto en la nave; a pie,
				# los altavoces del mundo y, por dentro de la nave, el hangar,
				# el ascensor y el subte, la misma radio de fondo, mas baja.
				radio.en_nave = current_hangar_node == null and estacion_sesion == null 					and not (modo_a_pie != null and modo_a_pie.a_pie())
				radio.pon_senal(_senal_radio(s_data))
				radio.ambiente = _lugar_radio()

			var in_atmo = s_data.get("isInAtmosphere", false)
			var current_biome = Idioma.traduce(str(s_data.get("currentBiome", "")))
			estado_propio = s_data
			var altitude = s_data.get("altitude", 0)

			if hud_label:
				if is_warping:
					hud_label.text = tr("⚡ Motor de curvatura en marcha · 250 m/s hacia ") + NetworkManager.current_system_name
				elif s_data.get("takingOff", false):
					hud_label.text = "⬆️ Subiendo a la pista · la plataforma del hangar eleva la nave…"
				elif modo_a_pie != null and modo_a_pie.texto_estado() != "":
					# A pie en el hangar: la nave pedida sube, o ya espera y hay que decir con que tecla se aborda.
					hud_label.text = modo_a_pie.texto_estado()
				elif s_data.get("guardada", false):
					hud_label.text = "🅿️ Tu nave está GUARDADA en el hangar | Pídela en el terminal (E) para despegar"
				elif s_data.get("isLanded", false) and str(s_data.get("hangarFase", "")) in ["espera", "baja", "hunde", "vuelve"]:
					hud_label.text = "⬇️ El hangar guarda tu nave..."
				elif s_data.get("isLanded", false):
					var donde: String = str(s_data.get("landedCity", ""))
					if donde == "" and str(s_data.get("townCityId", "")) != "":
						donde = tr("las afueras de ") + current_biome
					hud_label.text = (tr("🛬 POSADO en ") + (donde if donde != "" else current_biome)
						+ tr(" · [L] despegar"))
				elif s_data.get("landingMode", false):
					var l_phase = int(s_data.get("landingPhase", 1))
					if l_phase == 1:
						hud_label.text = "🎯 Alineando en el centro de la plataforma · se detiene a 15 m · [L] para abortar"
					else:
						hud_label.text = tr("⬇️ Descenso final · ") + _metros(altitude) + tr(" · [L] para abortar")
				elif in_atmo:
					# Sin la lista de teclas: el HUD limpio (HudLimpio.gd) la
					# da una vez al empezar, y los mandos estan en las
					# pantallas de la cabina.
					hud_label.text = "🪐 " + current_biome + " · " + _metros(altitude) + " · " + _miles(int(s_data.get("speed", 0))) + tr(" m/s")
				elif is_mining or is_mining_planet:
					hud_label.text = tr("⛏️ Extrayendo mineral · bodega ") + str(cargo_used) + " / " + str(cargo_cap) + tr(" m³")
				elif s_data.get("canLand", false):
					hud_label.text = tr("🪐 Órbita baja · ") + _miles(int(s_data.get("speed", 0))) + tr(" m/s · ") + _metros(altitude) + tr(" · [L] para posarte")
				else:
					hud_label.text = "📍 " + NetworkManager.current_system_name + " · " + _miles(int(s_data.get("speed", 0))) + tr(" m/s")
					
			if _aviso_ext_t > Time.get_ticks_msec() / 1000.0 and hud_label:
				hud_label.text = _aviso_ext

			if btn_laser:
				if is_firing:
					btn_laser.text = "[F1] DISPARANDO"
					btn_laser.modulate = Color(1.0, 0.35, 0.35)
				elif is_mining or is_mining_planet:
					btn_laser.text = "[F1] EXTRAYENDO..."
					btn_laser.modulate = Color(0.4, 0.95, 0.5)
				else:
					btn_laser.text = "[F1] Láser"
					btn_laser.modulate = Color.WHITE

			if btn_land:
				var can_l: bool = bool(s_data.get("canLand", false)) or bool(s_data.get("isLanded", false))
				btn_land.visible = can_l or in_atmo
				if s_data.get("isLanded", false):
					btn_land.text = "🛫 Despegar [L]"
					btn_land.modulate = Color(0.4, 0.9, 1.0)
				else:
					btn_land.text = "🛬 Posar [L]"
					btn_land.modulate = Color(1.0, 0.8, 0.3) if can_l else Color(0.7, 0.7, 0.7)

	# Los eventos abiertos, con su distancia y hacia donde girar. Se
	# refresca aqui, con el estado del mundo, porque depende de donde
	# esta la nave: una lista de eventos sin rumbo ni distancia no sirve
	# para ir a ninguno.
	if noticias and is_instance_valid(local_ship_node) and camera:
		# Los ejes de la CAMARA, que mira hacia su -Z. Se le pasan
		# sueltos: la nave mira hacia su +Z y confundirlos pone la flecha
		# justo al reves.
		var b: Basis = camera.global_transform.basis
		noticias.pon_eventos(NetworkManager.eventos_abiertos(),
			local_ship_node.global_position, -b.z, b.x, b.y)

	for key_id in active_ships.keys():
		var s_node = active_ships[key_id]
		if is_instance_valid(s_node) and s_node.has_method("set_target_locked"):
			s_node.set_target_locked(key_id == current_locked_target_id)

	var current_keys = active_ships.keys()
	for s_id in current_keys:
		if not updated_ids.has(s_id):
			var node_to_remove = active_ships[s_id]
			active_ships.erase(s_id)
			if is_instance_valid(node_to_remove):
				node_to_remove.queue_free()

	update_overview_panel(ships_data)

## El color de amenaza de un contacto: por facción, y por encima de todo
## la marca de criminal -item 8-, que importa mas que de que bando sea.
func _color_amenaza(s_data: Dictionary) -> Color:
	if bool(s_data.get("criminal", false)):
		return Color(1.0, 0.25, 0.85)
	match str(s_data.get("faccion", "")):
		"pirata": return Color(1.0, 0.4, 0.35)
		"guardia": return Color(0.4, 0.75, 1.0)
		"civil": return Color(0.65, 0.65, 0.65)
		_: return Color.WHITE

func update_overview_panel(ships_data: Array) -> void:
	if not overview_list: return

	var present_ids: Dictionary = {}
	var local_pos = local_ship_node.global_position if local_ship_node else Vector3.ZERO
	bandos.clear()
	for c_data in ships_data:
		bandos[str(c_data.get("id", ""))] = {
			"nombre": str(c_data.get("name", "")),
			"faccion": str(c_data.get("faccion", "")),
			"criminal": bool(c_data.get("criminal", false)),
		}
	var contact_count := 0
	var ahora := Time.get_ticks_msec()
	var escaneando := ahora < escaneo_hasta_ms
	var nuevos_contactos: Array = []

	for s_data in ships_data + _filas_ciudades():
		var s_id = s_data.get("id", "")
		if s_id == NetworkManager.local_player_id: continue

		var ship_pos = Vector3(s_data.get("x", 0), s_data.get("y", 0), s_data.get("z", 0))
		var dist = int(local_pos.distance_to(ship_pos))
		# Las ciudades de un planeta grande van siempre en la lista, con su
		# boton de curvatura (no son contactos: ni radar ni recuento).
		if str(s_data.get("entityType", "")) == "ciudad":
			present_ids[s_id] = true
			var txt_c: String = str(s_data.get("name", s_id)) + " (" + _km(dist) + ")"
			if overview_rows.has(s_id):
				overview_rows[s_id].btn_target.text = txt_c
			else:
				var hb_c := HBoxContainer.new()
				hb_c.custom_minimum_size = Vector2(0, 32)
				var bt_c := Button.new()
				bt_c.text = txt_c
				bt_c.modulate = Color(0.55, 0.85, 1.0)
				bt_c.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bt_c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				bt_c.tooltip_text = "Ciudad de un planeta grande: la curvatura te deja sobre ella, por encima de la atmósfera"
				hb_c.add_child(bt_c)
				var bw_c := Button.new()
				bw_c.text = "CURVATURA"
				bw_c.custom_minimum_size = Vector2(52, 30)
				bw_c.modulate = Color(0.95, 0.82, 0.25)
				var id_c: String = s_id
				bw_c.pressed.connect(func(): NetworkManager.send_warp_to(id_c))
				bt_c.pressed.connect(func(): NetworkManager.send_warp_to(id_c))
				hb_c.add_child(bw_c)
				overview_list.add_child(hb_c)
				overview_rows[s_id] = {"hbox": hb_c, "btn_target": bt_c, "btn_warp": bw_c}
			continue
		# El radar pasivo no ve mas alla de su alcance. Sin escaneo activo,
		# un contacto lejano ni siquiera aparece en la lista -es la misma
		# regla que ya seguia "nada aparece delante de nadie" del lado del
		# servidor, aplicada aqui a lo que el piloto PERCIBE, no a lo que
		# existe-.
		if dist > Ajustes.f("radar_pasivo", ALCANCE_PASIVO) and not escaneando:
			continue

		present_ids[s_id] = true
		contact_count += 1
		nuevos_contactos.append({"id": s_id, "nombre": str(s_data.get("name", s_id)), "dist": float(dist),
			"tipo": str(s_data.get("entityType", "ship")), "color": _color_amenaza(s_data)})
		var p_name = s_data.get("name", s_id)
		var speed = int(s_data.get("speed", 0))
		var ent_type = s_data.get("entityType", "ship")
		var lejano: bool = dist > Ajustes.f("radar_pasivo", ALCANCE_PASIVO)
		var label_text = (p_name + (" 📡" if lejano else "") + " (" + str(dist) + tr("m)"))
		var color := _color_amenaza(s_data)

		if overview_rows.has(s_id):
			var row = overview_rows[s_id]
			row.btn_target.text = label_text
			row.btn_target.modulate = color
			if row.has("btn_lock") and is_instance_valid(row.btn_lock):
				row.btn_lock.modulate = Color(1.0, 0.4, 0.4) if s_id == current_locked_target_id else Color.WHITE
			if row.has("btn_orb") and is_instance_valid(row.btn_orb) and row.btn_orb != null:
				row.btn_orb.modulate = Color(0.3, 0.8, 1.0) if s_id == current_formacion_id else Color.WHITE
		else:
			var hbox = HBoxContainer.new()
			hbox.custom_minimum_size = Vector2(0, 32)
			
			var btn_target = Button.new()
			btn_target.text = label_text
			btn_target.modulate = color
			btn_target.alignment = HORIZONTAL_ALIGNMENT_LEFT
			btn_target.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			var target_id_capture = s_id
			btn_target.pressed.connect(func(): lock_target_by_id(target_id_capture))
			hbox.add_child(btn_target)
			
			var btn_lock = Button.new()
			btn_lock.text = "LOCK"
			btn_lock.custom_minimum_size = Vector2(48, 30)
			btn_lock.modulate = Color(1.0, 0.4, 0.4) if s_id == current_locked_target_id else Color.WHITE
			btn_lock.pressed.connect(func(): lock_target_by_id(target_id_capture))
			hbox.add_child(btn_lock)
			
			var btn_warp = Button.new()
			btn_warp.text = "CURVATURA"
			btn_warp.custom_minimum_size = Vector2(52, 30)
			btn_warp.modulate = Color(0.95, 0.82, 0.25)
			btn_warp.pressed.connect(func(): NetworkManager.send_warp_to(target_id_capture))
			hbox.add_child(btn_warp)

			var btn_orb: Button = null
			if ent_type == "stargate":
				var btn_jump = Button.new()
				btn_jump.text = "JUMP"
				btn_jump.custom_minimum_size = Vector2(50, 30)
				btn_jump.modulate = Color(0.3, 0.95, 0.5)
				btn_jump.pressed.connect(func(): NetworkManager.send_jump_gate(target_id_capture))
				hbox.add_child(btn_jump)
			elif ent_type == "asteroid":
				var btn_mine = Button.new()
				btn_mine.text = "MINAR"
				btn_mine.custom_minimum_size = Vector2(52, 30)
				btn_mine.modulate = Color(0.85, 0.92, 0.25)
				btn_mine.pressed.connect(func(): NetworkManager.send_mine_asteroid(target_id_capture))
				hbox.add_child(btn_mine)
			elif ent_type == "contenedor":
				# El contenedor de botin (Misiones.gd): abrirlo si es tuyo, llevartelo si no.
				var btn_botin = Button.new()
				btn_botin.text = "BOTÍN"
				btn_botin.tooltip_text = "Contenedor de carga: el tuyo lo abres; el de otro te lo llevas cerrado"
				btn_botin.custom_minimum_size = Vector2(58, 30)
				btn_botin.modulate = Color(1.0, 0.72, 0.25)
				btn_botin.pressed.connect(func():
					if misiones:
						misiones.botin(target_id_capture))
				hbox.add_child(btn_botin)
			elif ent_type == "planet":
				var btn_land = Button.new()
				btn_land.text = "LAND"
				btn_land.custom_minimum_size = Vector2(50, 30)
				btn_land.modulate = Color(0.3, 0.9, 0.6)
				btn_land.pressed.connect(func(): NetworkManager.send_warp_to(target_id_capture))
				hbox.add_child(btn_land)
			elif ent_type == "ship" or ent_type == "npc":
				btn_orb = Button.new()
				btn_orb.text = "FORM"
				btn_orb.tooltip_text = "Volar en formación con esta nave"
				btn_orb.custom_minimum_size = Vector2(50, 30)
				btn_orb.modulate = Color(0.3, 0.8, 1.0) if s_id == current_formacion_id else Color.WHITE
				btn_orb.pressed.connect(func(): formacion_con(target_id_capture))
				hbox.add_child(btn_orb)
			
			overview_list.add_child(hbox)
			overview_rows[s_id] = {
				"hbox": hbox,
				"btn_target": btn_target,
				"btn_lock": btn_lock,
				"btn_warp": btn_warp,
				"btn_orb": btn_orb
			}

	nuevos_contactos.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	contactos = nuevos_contactos
	_actualiza_destinos()

	if overview_count_label:
		var sufijo := " · 📡 ESCANEANDO" if escaneando else " · [R] escanear"
		overview_count_label.text = (str(contact_count) + tr(" contacto")
			+ ("s" if contact_count != 1 else "") + sufijo)

	var existing_ids = overview_rows.keys()
	for s_id in existing_ids:
		if not present_ids.has(s_id):
			var row = overview_rows[s_id]
			if is_instance_valid(row.hbox):
				row.hbox.queue_free()
			overview_rows.erase(s_id)

# Filas de la lista de navegacion para las ciudades de los planetas GRANDES
# (radio > 21 km) del sistema: alli estan a cientos de km unas de otras y se
# llega con curvatura (c_warp_to con "ciudad:<id>", server/juego/conexiones.js).
# En los planetas de siempre no hace falta: estan a un vuelo corto.
func _filas_ciudades() -> Array:
	var filas: Array = []
	for pid in active_ships:
		var pl = active_ships[pid]
		if not is_instance_valid(pl) or str(pl.get("entity_type")) != "planet":
			continue
		var radio := float(pl.get("planet_radius")) if pl.get("planet_radius") != null else 7000.0
		if radio <= PlanetTerrain.RELIEVE_RADIO:
			continue
		for c in NetworkManager.get_cities_for_planet(str(pid)):
			if not (c is Dictionary) or str(c.get("id", "")) == "":
				continue
			var n := Vector3(float(c.get("nx", 0.0)), float(c.get("ny", 0.0)), float(c.get("nz", 0.0)))
			if n.length_squared() < 0.001:
				continue
			var p: Vector3 = (pl as Node3D).global_position + n.normalized() * float(c.get("deckRadius", radio))
			filas.append({"id": "ciudad:" + str(c["id"]), "name": "🏙️ " + str(c.get("name", "Ciudad")),
				"entityType": "ciudad", "x": p.x, "y": p.y, "z": p.z})
	return filas


static func _km(m: float) -> String:
	return (Idioma.t("%.1f km") % (m / 1000.0)) if m >= 10000.0 else (str(int(m)) + Idioma.t(" m"))


func lock_target_by_id(target_id: String) -> void:
	print("[MainManager] Solicitando fijar objetivo: ", target_id)
	NetworkManager.send_lock_target(target_id)
	if hud_label:
		hud_label.text = tr("Fijando objetivo: ") + target_id

func formacion_con(target_id: String) -> void:
	NetworkManager.send_lock_target(target_id)
	NetworkManager.send_formacion(target_id, Ajustes.f("formacion_separacion", FORMACION_SEPARACION))

func _nombre_de(id: String) -> String:
	var n = active_ships.get(id)
	if n != null and is_instance_valid(n) and n.get("ship_name"):
		return str(n.get("ship_name"))
	return id

func _on_formacion(info: Dictionary) -> void:
	if hud_label == null:
		return
	var estado := str(info.get("estado", ""))
	if estado == "uniendose":
		hud_label.text = tr("✈ Formación con ") + _nombre_de(str(info.get("targetId", ""))) 			+ tr(" en V a ") + str(int(float(info.get("distance", Ajustes.f("formacion_separacion", FORMACION_SEPARACION))))) + tr(" m · cualquier mando la rompe")
		return
	var texto: String = {
		"sin_objetivo": "No hay nave con la que hacer formación",
		"ella_misma": "No se puede hacer formación con esa nave",
		"no_es_nave": "Solo se hace formación con otra nave",
		"lejos": "Demasiado lejos para hacer formación (máx. 20 km)",
		"posada": "Despega antes de entrar en formación",
		"guia_posada": "La nave guía se ha posado",
		"perdida": "Se ha perdido el contacto con la nave guía",
	}.get(str(info.get("motivo", "")), "Formación imposible")
	hud_label.text = ("✈ Formación rota: " if estado == "rota" else "✈ ") + texto

func _actualiza_panel_piloto(s_data: Dictionary, cargo_used: int, cargo_cap: int) -> void:
	if pilot_name_label:
		pilot_name_label.text = "🚀 " + str(s_data.get("name", "Piloto"))
	# La nave nace como "Piloto_player_N" al conectar y el servidor la
	# renombra al iniciar sesion: la pantalla de ESTADO lee ship_name.
	if local_ship_node and is_instance_valid(local_ship_node) and s_data.has("name"):
		local_ship_node.ship_name = str(s_data["name"])
	if pilot_credits_label:
		pilot_credits_label.text = "💳 " + _miles(int(s_data.get("credits", 0))) + tr(" cr")
	if pilot_cargo_label:
		pilot_cargo_label.text = "📦 " + str(cargo_used) + " / " + str(cargo_cap) + tr(" m³")
	if pilot_system_label:
		pilot_system_label.text = "📍 " + NetworkManager.current_system_name

# LA REFINERIA DE A BORDO (server/refineria.js): el boton en el panel de la
# bodega y una linea con como va. El mineral sale de la bodega al pulsar,
# en cualquier momento, y las cajas salen de una en una por la compuerta de
# la maquina, en la bodega (RefineriaNave.gd).
const REFINADO_UNIDADES := 5
const MOTIVOS_REFINERIA := {
	"nada_que_refinar": "⚙ Nada que refinar: hacen falta 5 u de un mineral por caja",
	"bodega_sin_peso": "⚙ La bodega de cajas no aguanta más peso: estiba o vende alguna",
	"refineria_llena": "⚙ La cola de la refinería está llena",
	"sin_refineria": "⚙ Esta nave no tiene refinería",
	"no_hace_falta_purgar": "⚙ La refinería no necesita purga: solo cuando se recalienta",
}

func _monta_refinar() -> void:
	var vbox := get_node_or_null("CanvasLayer/HUD/CargoPanel/Margin/VBox")
	if vbox == null:
		return
	var fila := HBoxContainer.new()
	fila.name = "RowRefinar"
	fila.add_theme_constant_override("separation", 6)
	_refinar_boton = Button.new()
	_refinar_boton.text = "⚙ Refinar"
	_refinar_boton.tooltip_text = tr("Prensa el mineral en cajas de %d u (valen un 30 %% más).
Salen por la compuerta de la refinería, en la bodega: recógelas y estíbalas a mano.") % REFINADO_UNIDADES
	_refinar_boton.add_theme_font_size_override("font_size", 12)
	_refinar_boton.focus_mode = Control.FOCUS_NONE
	_refinar_boton.pressed.connect(func(): NetworkManager.send_refinar())
	fila.add_child(_refinar_boton)
	_refinar_estado = Label.new()
	_refinar_estado.add_theme_font_size_override("font_size", 11)
	_refinar_estado.add_theme_color_override("font_color", Color(0.95, 0.7, 0.25))
	_refinar_estado.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_refinar_estado.autowrap_mode = TextServer.AUTOWRAP_WORD
	fila.add_child(_refinar_estado)
	var hint := vbox.get_node_or_null("CargoHint")
	vbox.add_child(fila)
	if hint != null:
		vbox.move_child(fila, hint.get_index())
		(hint as Label).text = "Vende en ciudades, o refina y vende las cajas"
	# El panel crece hacia arriba con la fila nueva.
	var panel := get_node_or_null("CanvasLayer/HUD/CargoPanel") as Control
	if panel != null:
		panel.offset_top -= 34.0


func _actualiza_refinar() -> void:
	if _refinar_boton == null:
		return
	var se_puede := false
	for k in ultimo_cargo_hold.keys():
		# El pescado no se refina (server/economy.js, REFINABLES).
		if not (str(k) in PESCADO) and int(ultimo_cargo_hold[k]) >= Ajustes.i("refinado_unidades", REFINADO_UNIDADES):
			se_puede = true
	_refinar_boton.disabled = not se_puede
	var st := NetworkManager.refineria_estado()
	var cola := int(st.get("cola", 0))
	if bool(st.get("recalentada", false)):
		_refinar_estado.text = tr("🔥 Recalentada: púrgala (botón rojo) · %d en cola") % cola
	elif float(st.get("purgaS", 0.0)) > 0.0:
		_refinar_estado.text = tr("Purgando · %d s") % int(ceil(float(st.get("purgaS", 0.0))))
	elif bool(st.get("esperando", false)):
		_refinar_estado.text = tr("Caja en la bandeja · %d en cola") % cola
	elif cola > 0:
		_refinar_estado.text = tr("Refinando · %d en cola · %d s") % [cola, int(ceil(float(st.get("restante", 0.0))))]
	elif bool(st.get("bandeja", false)):
		_refinar_estado.text = "Caja lista en la bandeja"
	else:
		_refinar_estado.text = ""


func _al_cambiar_refineria(info: Dictionary) -> void:
	if noticias == null:
		return
	if bool(info.get("recalento", false)):
		noticias.anuncia("🔥 La refinería se ha recalentado: púrgala con el botón rojo de la máquina")
		return
	if info.has("purga"):
		if bool(info.get("purga", false)):
			noticias.anuncia("⚙ Purgando la refinería: vuelve a arrancar en unos segundos")
		else:
			var mp := str(info.get("motivo", ""))
			noticias.anuncia(str(MOTIVOS_REFINERIA.get(mp, "⚙ " + mp)))
		return
	if not info.has("ok"):
		return
	if bool(info.get("ok", false)):
		var n := int(info.get("hechas", 0))
		var t := tr("⚙ Refinando %d %s: salen por la compuerta de la bodega") % [n, tr("caja") if n == 1 else tr("cajas")]
		if str(info.get("motivo", "")) == "bodega_sin_peso":
			t += " · el resto no cabe de peso"
		noticias.anuncia(t)
	else:
		var m := str(info.get("motivo", ""))
		noticias.anuncia(str(MOTIVOS_REFINERIA.get(m, "⚙ " + m)))


func _actualiza_panel_bodega(cargo_hold: Dictionary, cargo_used: int, cargo_cap: int) -> void:
	ultimo_cargo_hold = cargo_hold
	_actualiza_refinar()
	if cargo_bar:
		cargo_bar.max_value = float(cargo_cap)
		cargo_bar.value = float(cargo_used)
	for mineral in cargo_value_labels.keys():
		var lbl: Label = cargo_value_labels[mineral]
		if is_instance_valid(lbl):
			lbl.text = str(int(cargo_hold.get(mineral, 0))) + tr(" u")
			if mineral in MINERALES_DEL_MAR:
				lbl.get_parent().visible = int(cargo_hold.get(mineral, 0)) > 0

# Item 14.2: barra de condensador, con la reserva de mineria (20) marcada
# en rojo -asi se ve por que el laser minero deja de disparar antes de
# llegar a cero, sin tener que explicarlo cada vez con un cartel.
const _RESERVA_MINERIA_VISUAL := 20.0
func _actualiza_panel_condensador(s_data: Dictionary) -> void:
	if not capacitor_bar: return
	var cap = float(s_data.get("capacitor", 100))
	var cap_max = float(s_data.get("maxCapacitor", 100))
	capacitor_bar.max_value = cap_max
	capacitor_bar.value = cap
	if cap <= Ajustes.f("mineria_reserva", _RESERVA_MINERIA_VISUAL):
		capacitor_bar.modulate = Color(1.0, 0.35, 0.35)
	elif cap <= cap_max * 0.4:
		capacitor_bar.modulate = Color(1.0, 0.8, 0.3)
	else:
		capacitor_bar.modulate = Color(0.42, 0.9, 1.0)

# Item 14.1: la carga pesa en el manejo. Este aviso es solo lectura -el
# servidor ya aplica la penalizacion sobre los mandos-, para que el
# piloto sepa POR QUE su nave responde peor sin tener que adivinarlo.
func _actualiza_peso_carga(cargo_used: int, cargo_cap: int) -> void:
	if not peso_label or cargo_cap <= 0: return
	var frac := float(cargo_used) / float(cargo_cap)
	if frac >= 0.85:
		peso_label.text = "⚠ Nave SOBRECARGADA: maniobra muy degradada"
		peso_label.modulate = Color(1.0, 0.35, 0.35)
	elif frac >= 0.5:
		peso_label.text = "⚠ Nave pesada: maniobra degradada"
		peso_label.modulate = Color(1.0, 0.8, 0.3)
	else:
		peso_label.text = ""

func update_target_lock_ui(target_id: String) -> void:
	if not target_lock_panel or not active_ships.has(target_id):
		if target_lock_panel: target_lock_panel.visible = false
		return
		
	var target_node = active_ships[target_id]
	target_lock_panel.visible = true
	
	var dist = 0
	if local_ship_node:
		dist = int(local_ship_node.global_position.distance_to(target_node.global_position))
		
	target_title_label.text = tr("🎯 TARGET FIJADO: ") + target_node.ship_name
	
	var is_ship = (target_node.entity_type != "asteroid" and target_node.entity_type != "planet" and target_node.entity_type != "stargate" and target_node.entity_type != "station")
	if target_bars:
		target_bars.visible = is_ship
	if shield_bar:
		shield_bar.max_value = target_node.max_shield_hp
		shield_bar.value = target_node.shield_hp
	if armor_bar:
		armor_bar.max_value = target_node.max_armor_hp
		armor_bar.value = target_node.armor_hp
	if hull_bar:
		hull_bar.max_value = target_node.max_hull_hp
		hull_bar.value = target_node.hull_hp

	if target_node.entity_type == "asteroid":
		target_stats_label.text = tr("Distancia: ") + str(dist) + tr("m | Mineral: ") + target_node.ore_type + tr("\nReservas del Asteroide: ") + str(target_node.ore_amount) + " / " + str(target_node.max_ore) + tr(" u")
	elif target_node.entity_type == "planet":
		target_stats_label.text = tr("Distancia Atmosférica: ") + str(dist) + tr("m | Tipo: Planeta Gigante Procedimental\nBiomas: 🌋 Volcánico • 🧊 Glacial • 🏜️ Desértico • 🏔️ Montañoso")
	elif target_node.entity_type == "station":
		target_stats_label.text = tr("Distancia: ") + str(dist) + tr("m | Estación Comercial Hub")
	elif target_node.entity_type == "stargate":
		target_stats_label.text = tr("Distancia: ") + str(dist) + tr("m | Puerta de Salto Estelar")
	else:
		target_stats_label.text = tr("Distancia: ") + str(dist) + tr("m | Vel: ") + str(int(target_node.current_speed)) + tr(" m/s")
	
	if btn_minar:
		var posada: bool = local_ship_node != null and bool(local_ship_node.get("is_landed"))
		btn_minar.visible = target_node.entity_type == "asteroid" or (target_node.entity_type == "planet" and posada)
	if target_node.entity_type == "planet" and local_ship_node != null and bool(local_ship_node.get("is_landed")):
		target_stats_label.text = "Posado en la superficie | [F1] o ⛏ Minar para extraer mineral
En un yacimiento rinde más: búscalo con el escáner, el pitido y el visor térmico [U]"
	if btn_formacion:
		btn_formacion.visible = target_node.entity_type == "ship" or target_node.entity_type == "npc"
		if current_formacion_id == target_id:
			btn_formacion.modulate = Color(0.3, 0.9, 1.0)
			btn_formacion.text = "✈ En formación" if formacion_estado == "en_formacion" else "✈ Uniéndose…"
		else:
			btn_formacion.modulate = Color.WHITE
			btn_formacion.text = "Formación"

func _on_mining_pulse(miner_id: String, asteroid_id: String, ore_type: String, extracted: int, remaining_ore: int, cargo_used: int, cargo_cap: int) -> void:
	# Lo dibujan los drones: este es el instante en que se acoplan con el mineral.
	if drones_mineria:
		drones_mineria.pulso(miner_id, ore_type)

	if hud_label and miner_id == NetworkManager.local_player_id:
		hud_label.text = tr("⛏️ ¡Extracción exitosa! +") + str(extracted) + tr("u de ") + ore_type + tr(" | Bodega: ") + str(cargo_used) + " / " + str(cargo_cap) + tr(" m³")

func _on_planet_mining_pulse(miner_id: String, planet_id: String, biome: String, ore_type: String, extracted: int, cargo_used: int, cargo_cap: int) -> void:
	if drones_mineria:
		drones_mineria.pulso(miner_id, ore_type)

	if hud_label and miner_id == NetworkManager.local_player_id:
		var p: Dictionary = NetworkManager.ultimo_pulso_planeta
		var donde := "[" + biome + "]"
		if str(p.get("depositId", "")) != "":
			var cant := maxf(1.0, float(p.get("cantidad", 1)))
			var queda := int(round(100.0 * float(p.get("restante", 0)) / cant))
			donde = tr("%s ×%s · %d %%") % [str(p.get("depositName", "")), str(p.get("richness", "")), queda]
			if queda <= 0:
				donde = tr("%s AGOTADO: habrá que buscar otro") % str(p.get("depositName", ""))
		avisa("⛏️ +" + str(extracted) + tr("u de ") + ore_type + " · " + donde + tr(" | Bodega: ") + str(cargo_used) + " / " + str(cargo_cap) + tr(" m³"))

## El efecto de combate y su HUD. El HUD va en su propia capa, por encima
## de la del HUD de siempre: "hud" se apaga entero al bajar a pie.
func _monta_combate() -> void:
	drones_mineria = load("res://scripts/DronesMineria.gd").new()
	drones_mineria.main = self
	add_child(drones_mineria)
	detector_yacimientos = load("res://scripts/DetectorYacimientos.gd").new()
	detector_yacimientos.main = self
	add_child(detector_yacimientos)
	cardumenes = load("res://scripts/Cardumenes.gd").new()
	cardumenes.main = self
	add_child(cardumenes)
	salvamento = load("res://scripts/Salvamento.gd").new()
	salvamento.main = self
	add_child(salvamento)
	senales = load("res://scripts/Senales.gd").new()
	senales.main = self
	add_child(senales)
	var capa_cuaderno := CanvasLayer.new()
	capa_cuaderno.name = "CapaCuaderno"
	capa_cuaderno.layer = 20
	add_child(capa_cuaderno)
	cuaderno_hitos = load("res://scripts/CuadernoHitos.gd").new()
	cuaderno_hitos.main = self
	cuaderno_hitos.senales = senales
	capa_cuaderno.add_child(cuaderno_hitos)
	combate_fx = load("res://scripts/CombateFX.gd").new()
	combate_fx.name = "CombateFX"
	combate_fx.main = self
	add_child(combate_fx)
	var capa := CanvasLayer.new()
	capa.name = "CapaCombate"
	capa.layer = 5
	add_child(capa)
	combate_hud = load("res://scripts/CombateHUD.gd").new()
	combate_hud.fx = combate_fx
	capa.add_child(combate_hud)
	combate_fx.hud = combate_hud
	canones = load("res://scripts/Canones.gd").new()
	canones.name = "Canones"
	canones.main = self
	canones.fx = combate_fx
	add_child(canones)
	combate_hud.canones = canones
	NetworkManager.disparo.connect(combate_fx.disparo)
	NetworkManager.disparo_impacto.connect(combate_fx.disparo_impacto)
	NetworkManager.disparo_rechazado.connect(combate_fx.disparo_rechazado)
	NetworkManager.missile_launched.connect(combate_fx.misil_lanzado)
	NetworkManager.missile_hit.connect(combate_fx.misil_impacto)
	NetworkManager.missile_lost.connect(combate_fx.misil_perdido)
	NetworkManager.misiles_estado.connect(combate_fx.misiles_estado)
	NetworkManager.missile_denied.connect(func(motivo: String):
		_aviso_ext = "🚀 " + motivo
		_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 3.0)
	# Sistemas de a bordo: el estado (para la pantalla de sistemas y los
	# registros), cada averia con su sintoma y lo que se niega por una.
	NetworkManager.sistemas.connect(_on_sistemas)
	NetworkManager.sistema_averia.connect(_on_sistema_averia)
	NetworkManager.sistema_reparado.connect(func(d: Dictionary):
		if d.get("estado") is Dictionary and not d.has("nave"):
			sistemas_estado = d["estado"])
	NetworkManager.sistemas_niega.connect(func(que: String):
		_aviso_ext = "⚠ " + str(SISTEMAS_NIEGA.get(que, "Sistema averiado"))
		_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 3.5)


## Enemigo quiere decir que te dispara: los piratas (el unico bando que
## tiene a los pilotos en su lista de hostiles, server/facciones.js) y
## cualquiera marcado como criminal, que ademas es presa legal.
func es_enemigo(id: String) -> bool:
	var c: Dictionary = bandos.get(id, {})
	return c.get("faccion", "") == "pirata" or bool(c.get("criminal", false))


## Los enemigos a la vista, del mas cercano al mas lejano.
func enemigos_cercanos() -> Array:
	var lista: Array = []
	if not is_instance_valid(local_ship_node):
		return lista
	var yo: Vector3 = local_ship_node.global_position
	for id in active_ships:
		var n = active_ships[id]
		if id == NetworkManager.local_player_id or not is_instance_valid(n) or not n.visible:
			continue
		if not es_enemigo(id):
			continue
		var d: float = yo.distance_to(n.global_position)
		if d <= Ajustes.f("radar_alcance", ALCANCE_F3):
			lista.append({"id": id, "d": d})
	lista.sort_custom(func(a, b): return a["d"] < b["d"])
	return lista


## [F3]: fija al enemigo mas cercano. Si ya tienes fijado uno de la lista,
## salta al siguiente mas lejano (y del ultimo vuelve al primero): asi, con
## varios alrededor, se recorren todos pulsando.
func fija_enemigo_cercano() -> void:
	if current_hangar_node != null or estacion_sesion != null or (modo_a_pie != null and modo_a_pie.a_pie()):
		return
	var lista := enemigos_cercanos()
	if lista.is_empty():
		_aviso_ext = "🎯 Ningún enemigo a la vista"
		_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 2.5
		return
	var i := 0
	for k in lista.size():
		if lista[k]["id"] == current_locked_target_id:
			i = (k + 1) % lista.size()
			break
	var elegido: Dictionary = lista[i]
	lock_target_by_id(elegido["id"])
	var nombre: String = bandos.get(elegido["id"], {}).get("nombre", elegido["id"])
	_aviso_ext = tr("🎯 %s · %d m%s") % [nombre, int(elegido["d"]),
		(tr("  (%d de %d)") % [i + 1, lista.size()]) if lista.size() > 1 else ""]
	_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 2.5


# --- Sistemas de a bordo (server/sistemas_nave/) ---

## Lo ultimo que dijo el servidor de los sistemas de la nave propia, y el
## plano (fichas, piezas, recorridos) en cuanto se pide una vez.
var sistemas_estado: Dictionary = {}
var sistemas_plano: Dictionary = {}

const SISTEMAS_NIEGA := {
	"torreta": "Torreta dorsal sin servicio: el láser no sale",
	"curvatura": "Impulsor de curvatura averiado: no hay viaje rápido",
	"comunicaciones": "Sin transceptor: la torre no le oye",
	"canones_averiados": "Cañones sin servicio",
	"cuadro_averiado": "Cuadro sin servicio: los disyuntores no responden",
	"vital": "Eso es vital: su prioridad no se toca",
	"no_es_ramal": "Esa línea no tiene disyuntor en el cuadro",
	"fuera_de_rango": "Prioridad fuera de rango (1 a 6)",
	"sin_sistemas": "Esta nave no tiene sistemas que tocar",
}


func _on_sistemas(data: Dictionary) -> void:
	# El de la nave de un compañero (de visita) es cosa de SistemasNave.
	if data.has("nave"):
		if data.get("plano") is Dictionary:
			sistemas_plano = data["plano"]
		return
	if data.get("estado") is Dictionary:
		sistemas_estado = data["estado"]
	if data.get("plano") is Dictionary:
		sistemas_plano = data["plano"]
	var em = sistemas_estado.get("emergencia")
	if em != null:
		_aviso_ext = "🔋 Reactor arrancado por emergencia" if str(em) == "arrancado" \
			else tr("🔋 Arranque de emergencia del reactor en %s s") % str(em)
		_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 4.0


## Una averia: lo que se ha roto y lo que se nota (el sintoma de su ficha).
func _on_sistema_averia(data: Dictionary) -> void:
	if data.get("sistemas") is Dictionary:
		sistemas_estado = data["sistemas"]
	var txt := ""
	if str(data.get("tipo", "")) == "linea":
		txt = tr("⚠ %s: %s") % ["Línea cortada" if str(data.get("estado", "")) == "cortada" else "Fuga", str(data.get("nombre", ""))]
	else:
		var f: Dictionary = data["fallo"] if data.get("fallo") is Dictionary else {}
		txt = tr("⚠ %s: %s") % [str(data.get("nombre", "")), str(f.get("nombre", "dañado"))]
		if f.has("sintoma"):
			txt += " — " + str(f["sintoma"])
	_aviso_ext = txt
	_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 6.0


## [F2]: un misil al objetivo fijado. Lo que haga falta comprobar -alcance,
## cargador, que sea una nave- lo comprueba el servidor y, si no sale, dice
## por que (s_missile_denied).
func lanza_misil() -> void:
	if current_hangar_node != null or estacion_sesion != null or (modo_a_pie != null and modo_a_pie.a_pie()):
		return
	NetworkManager.send_fire_missile()


func _on_weapon_fired(attacker_id: String, target_id: String, dmg: float, shield: float, armor: float, hull: float) -> void:
	if active_ships.has(attacker_id) and active_ships.has(target_id):
		var attacker_node = active_ships[attacker_id]
		var target_node = active_ships[target_id]
		# Rafaga de proyectiles; el escudo del blanco destella cuando le
		# llegan, no ahora (CombateFX).
		if combate_fx:
			combate_fx.rafaga(attacker_node, target_node, dmg, shield, attacker_id)
		elif attacker_node.has_method("fire_laser_at"):
			attacker_node.fire_laser_at(target_node.global_position)
			
	if hud_label and attacker_id == NetworkManager.local_player_id:
		hud_label.text = tr("💥 Impacto láser a ") + target_id + " (" + str(int(dmg)) + tr(" daño) - Escudo objetivo: ") + str(int(shield)) + "%"

func _on_ship_destroyed(ship_id: String, killer_id: String) -> void:
	print("[Combate] Nave o entidad destruida: ", ship_id, " por ", killer_id)
	if active_ships.has(ship_id):
		var ship_node = active_ships[ship_id]
		# Una nave revienta; una roca agotada solo se va (llega por el
		# mismo mensaje).
		var tipo := str(ship_node.get("entity_type"))
		if combate_fx and ship_node.visible and (tipo == "ship" or tipo == "npc"):
			combate_fx.explosion(ship_node.global_position, 1.6, true)
		ship_node.visible = false
	# Si el muerto soy yo, el HUD lo cuenta la pantalla de muerte, que
	# recibe su propio mensaje del servidor con la cuenta atras. Este
	# evento lo ve TODO el sistema y su texto taparia aquel.
	if ship_id == NetworkManager.local_player_id:
		return
	if hud_label:
		hud_label.text = tr("🔥 ¡NAVE O ASTEROIDE AGOTADO: ") + ship_id + "!"

func _on_btn_laser_pressed() -> void:
	toggle_weapon()

func _on_btn_stop_pressed() -> void:
	NetworkManager.send_stop()
	if hud_label: hud_label.text = "Orden de parada enviada."

func _on_btn_unlock_pressed() -> void:
	NetworkManager.send_unlock_target()
	current_locked_target_id = ""
	current_formacion_id = ""
	if target_lock_panel: target_lock_panel.visible = false
	if hud_label: hud_label.text = "Objetivo liberado."

func _on_btn_approach_pressed() -> void:
	if current_locked_target_id != "":
		NetworkManager.send_approach(current_locked_target_id)
		if hud_label: hud_label.text = tr("Aproximándose a: ") + current_locked_target_id

func _on_btn_formacion_pressed() -> void:
	if current_locked_target_id != "":
		formacion_con(current_locked_target_id)

func toggle_landing() -> void:
	if local_ship_node == null:
		return
	if modo_a_pie and modo_a_pie.a_pie():
		# A pie no se despega. El ascensor se llevaria la nave con el
		# piloto de pie en la plataforma, y la fisica del personaje no
		# sabe nada de suelos que se mueven.
		if hud_label:
			hud_label.text = "⚠️ Sube a la nave [F] antes de despegar"
		return
	if local_ship_node.get("taking_off"):
		# Ya esta subiendo: pulsar otra vez no adelanta nada.
		return
	if local_ship_node.is_landed:
		if local_ship_node.has_method("motores_listos") and not local_ship_node.motores_listos():
			if hud_label:
				hud_label.text = ("⚠️ Motores calentando: espera a que estén al 100 %" if local_ship_node.motores_on
					else "⚠️ Motores apagados: enciéndelos antes de despegar")
			return
		NetworkManager.send_takeoff()
	elif local_ship_node.can_land:
		NetworkManager.send_land()
	elif hud_label:
		# El automatico ya no se ordena desde arriba del todo: hay que
		# bajar volando hasta 100 sobre la plataforma. Sin este aviso, la
		# tecla simplemente no hacia nada y parecia estropeada.
		hud_label.text = "⚠️ Acércate a menos de 100 m del suelo para el aterrizaje automático [L]"


var current_hangar_node: Node3D = null
# Fotograma en el que se acaba de volver a la nave. Una sola pulsacion de [H] la
# ven el piloto, el hangar y este script: sin esto, el primero que la ve embarca
# y el ultimo, al encontrar el hangar ya suelto, desembarca de nuevo.
var _fotograma_embarque := -1

## La estacion abandonada a la que la nave esta lo bastante cerca para
## acoplarse, o null.
func estacion_cercana() -> Node3D:
	if not is_instance_valid(local_ship_node):
		return null
	var mejor: Node3D = null
	var mejor_d := ALCANCE_ACOPLE_ESTACION
	for id in active_ships:
		var n = active_ships[id]
		if not is_instance_valid(n) or str(n.get("entity_type")) != "estacion_abandonada":
			continue
		var d: float = n.global_position.distance_to(local_ship_node.global_position)
		if d < mejor_d:
			mejor = n
			mejor_d = d
	return mejor


func _avisa_estacion_cercana() -> void:
	if estacion_sesion != null:
		return
	var e := estacion_cercana()
	var id := str(e.get_instance_id()) if e != null else ""
	if e != null and id != _estacion_avisada and noticias:
		noticias.anuncia("🛰 Estación abandonada al alcance: detén la nave y pulsa [H] para acoplarte")
	_estacion_avisada = id


func intenta_entrar_en_estacion() -> bool:
	var e := estacion_cercana()
	if e == null:
		return false
	var id := ""
	for k in active_ships:
		if active_ships[k] == e:
			id = str(k)
	NetworkManager.send_estacion_entra(id.trim_suffix("_est"))
	return true


func _entra_en_estacion(datos: Dictionary) -> void:
	if estacion_sesion != null:
		return
	if flight_controls and flight_controls.has_method("set_flight_enabled"):
		flight_controls.set_flight_enabled(false)
	var hud := get_node_or_null("CanvasLayer/HUD")
	if hud:
		hud.visible = false
	# Los titulares y la lista de destinos son del espacio de fuera.
	if noticias:
		noticias.visible = false
	# El interior de una base del desierto se entra a pie desde fuera: el
	# piloto de la superficie (HangarInterior) se queda en pausa y escondido
	# hasta que se sale (sale_de_estacion lo devuelve junto a la compuerta).
	if current_hangar_node != null and is_instance_valid(current_hangar_node):
		_pausa_hangar(true)
	estacion_sesion = load("res://scripts/EstacionSesion.gd").new()
	estacion_sesion.setup(datos, self)
	add_child(estacion_sesion)
	print("[MainManager] 🛰 Dentro de la estación ", datos.get("evId", ""))


## El desembarco de superficie en pausa (dentro de una base) o de vuelta.
func _pausa_hangar(si: bool) -> void:
	var h := current_hangar_node
	h.process_mode = Node.PROCESS_MODE_DISABLED if si else Node.PROCESS_MODE_INHERIT
	h.visible = not si
	var capa = h.get("hud_layer")
	if capa is CanvasLayer:
		(capa as CanvasLayer).visible = not si
	for c in h.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = not si


var _saliendo_estacion := false

func sale_de_estacion(motivo: String = "", datos: Dictionary = {}) -> void:
	if estacion_sesion == null or _saliendo_estacion:
		return
	var de_base := str(datos.get("base", "")) != "" and current_hangar_node != null and is_instance_valid(current_hangar_node)
	# Al caer, la pantalla de "has caido" se queda un momento: pasar de un
	# tiro a la cabina sin transicion no se entiende.
	if motivo == "muerte":
		_saliendo_estacion = true
		await get_tree().create_timer(2.5).timeout
		_saliendo_estacion = false
		if estacion_sesion == null:
			return
	estacion_sesion.queue_free()
	estacion_sesion = null
	if noticias:
		noticias.visible = true
	if de_base:
		_pausa_hangar(false)
		if bool(datos.get("aPie", false)):
			_vuelve_junto_a_la_compuerta(str(datos.get("base", "")), datos.get("pos", {}))
			print("[MainManager] 🏜 Fuera de la base, junto a la compuerta")
			return
		# Al caer dentro: a la cabina, como en una estacion.
		undock_from_hangar()
		return
	_fotograma_embarque = Engine.get_process_frames()
	if flight_controls and flight_controls.has_method("set_flight_enabled"):
		flight_controls.set_flight_enabled(true)
	var hud := get_node_or_null("CanvasLayer/HUD")
	if hud:
		hud.visible = true
	if camera:
		camera.make_current()
	print("[MainManager] 🚀 De vuelta en la cabina")


## Saliendo del interior de una base: el piloto de superficie, a pie delante
## de la compuerta (`pos`, en el marco de la base), mirando hacia fuera.
func _vuelve_junto_a_la_compuerta(base_id: String, pos: Dictionary) -> void:
	var piloto = current_hangar_node.get("fps_pilot")
	if piloto == null or not is_instance_valid(piloto):
		return
	# El marco de la base: su holder si esta montada; si no, el mismo calculado
	# de sus datos (BaseDesierto.base_de / origen_de, en el nodo de las bases).
	var holder: Node3D = null
	for b in get_tree().get_nodes_in_group("bases_desierto"):
		holder = b.nodo_de(base_id)
		if holder == null and not (b.datos_de(base_id) as Dictionary).is_empty():
			var dat: Dictionary = b.datos_de(base_id)
			holder = Node3D.new()
			b.add_child(holder)
			holder.transform = Transform3D(b.base_de(dat), b.origen_de(dat))
			holder.get_tree().create_timer(1.0).timeout.connect(holder.queue_free)
		if holder:
			break
	if holder:
		var local := Vector3(float(pos.get("x", 0)), float(pos.get("y", 0)) + 0.15, float(pos.get("z", 0)))
		var fuera := Vector3(float(pos.get("fx", 0)), 0.0, float(pos.get("fz", 1)))
		var arriba := holder.global_transform.basis.y.normalized()
		var donde := holder.to_global(local)
		piloto.setup_orientation(arriba, donde, holder.to_global(local + fuera * 5.0))
	if piloto.get("camera"):
		piloto.camera.make_current()
	if piloto.has_method("_capture_mouse"):
		piloto._capture_mouse(true)


# AL CARGAR EL JUEGO, SENTADO EN LA SILLA DEL PILOTO.
#
# Se empieza a los mandos y en vista de cabina, como si uno acabara de
# sentarse (lo mismo que deja HangarInterior al terminar de sentarse con
# [E]). Antes se aparecia de pie junto al asiento y habia que andar hasta
# el; DE_PIE_AL_ENTRAR=1 lo devuelve. Solo una vez por sesion, y solo si
# la clase tiene interior con asiento; si no, a los mandos en persecucion
# como siempre. EN_MANDOS=1 lo desactiva (pruebas que necesitan volar).
var _arranque_en_asiento_hecho := false

func _arranca_junto_al_asiento() -> void:
	if _arranque_en_asiento_hecho or OS.get_environment("EN_MANDOS") == "1":
		return
	# Solo DESPUES del login. Al conectar, el servidor ya da una nave
	# provisional y la manda en el mundo; meterse en ella con el login aun
	# delante dejaba el panel de login escondido (el HUD no se ve a pie) y
	# reaparecia al sentarse en los mandos. Se vuelve a llamar desde
	# auth_success.
	if not NetworkManager.autenticado:
		return
	_arranque_en_asiento_hecho = true
	# Que lleguen los primeros estados del servidor (posado, arriba, clase)
	# y se monte el casco de la nave del piloto -la de la sesion, no la
	# provisional- antes de meterse dentro.
	await get_tree().create_timer(1.0).timeout
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 5000 and not (is_instance_valid(local_ship_node)
			and active_ships.get(NetworkManager.local_player_id) == local_ship_node):
		await get_tree().process_frame
	if not is_instance_valid(local_ship_node) or current_hangar_node != null or estacion_sesion != null:
		return
	if modo_a_pie and modo_a_pie.a_pie():
		return
	# Con la nave guardada en el almacen del hangar se empieza a pie junto al terminal (ModoAPie), no dentro.
	if bool(local_ship_node.get("guardada")):
		return
	var clase_nave := str(local_ship_node.get("ship_model")) if local_ship_node.get("ship_model") != null else ""
	if NAVE_INTERIOR.asiento(clase_nave).is_empty():
		return
	if OS.get_environment("DE_PIE_AL_ENTRAR") == "1":
		dock_in_hangar(true)
		return
	if camera and camera.has_method("pon_vista_cabina"):
		camera.pon_vista_cabina(true)


func dock_in_hangar(junto_al_asiento: bool = false) -> void:
	if current_hangar_node != null:
		return

	if not is_instance_valid(local_ship_node):
		return

	# HAY QUE ESTAR POSADO, O ACEPTAR APARCAR EN PLENO VUELO.
	#
	# La condicion era `not posado and sin ciudad posada and sin ciudad
	# debajo`, o sea que bastaba con que se cumpliera UNA de las tres para
	# desembarcar. Sobrevolando una ciudad, `townCityId` viene lleno -es
	# el casco urbano, 900 unidades- y la comprobacion pasaba: se pulsaba
	# H en pleno vuelo y el piloto aparecia en el suelo mientras su nave
	# seguia volando sola.
	#
	# Ahora bajarse SIN estar posado tambien es valido -a proposito-, pero
	# solo para entrar DIRECTO al interior: no hay "afuera" a donde bajar en
	# pleno vuelo (sin planeta ni plataforma no hay suelo que pisar fuera
	# del propio casco). El servidor exige lo mismo del otro lado
	# (c_disembark en server.js): si la nave no esta `isLanded`, la frena y
	# la deja `isParked` antes de aceptar el desembarco.
	var esta_posado := bool(local_ship_node.get("is_landed"))
	if not esta_posado:
		var clase_nave := str(local_ship_node.get("ship_model")) if local_ship_node.get("ship_model") != null else ""
		if not NAVE_INTERIOR.existe_interior(clase_nave):
			if hud_label:
				hud_label.text = "⚠️ Esta nave no tiene interior: hay que posarse [L] para bajarse"
			return
	if bool(local_ship_node.get("taking_off")):
		if hud_label:
			hud_label.text = "⚠️ La nave está subiendo a la pista"
		return

	# EN UNA CIUDAD CON HANGAR MANDA EL MODO A PIE.
	#
	# El desembarco de aqui abajo es el antiguo: se construye una losa
	# plana propia y despues coloca al piloto a la cota del TERRENO, que
	# bajo una ciudad esta 44 unidades por debajo de la cubierta y fuera
	# del hangar. El resultado era salir de la nave y aparecer en la
	# calle, atravesando el hangar. Sigue valiendo para estaciones y para
	# posarse en campo abierto, que es para lo que se escribio.
	# Al cargar el juego se va derecho al interior: el hangar de la ciudad
	# dejaria al piloto fuera de la nave, no junto al asiento.
	if not junto_al_asiento and modo_a_pie and modo_a_pie.has_method("hay_hangar_de_ciudad") and modo_a_pie.hay_hangar_de_ciudad():
		modo_a_pie.baja()
		return

	# Desactivar mandos de vuelo de la nave para que no acelere al pulsar WASD
	if flight_controls and flight_controls.has_method("set_flight_enabled"):
		flight_controls.set_flight_enabled(false)
	NetworkManager.send_stop()

	var hud := get_node_or_null("CanvasLayer/HUD")
	if hud:
		hud.visible = false

	var hangar_script = load("res://scripts/HangarInterior.gd")
	if hangar_script:
		current_hangar_node = hangar_script.new()
		# Fuera de una ciudad o un puesto no hay nombre de sitio: el bioma
		# (antes decia "Superficie de ciudad" posada en pleno desierto).
		var s_name = "A bordo"
		var bioma_aqui := Idioma.traduce(str(estado_propio.get("currentBiome", ""))).get_slice(" (", 0)
		if bioma_aqui != "":
			s_name = tr("A bordo · ") + bioma_aqui
		if local_ship_node.get("current_landed_city"):
			s_name = str(local_ship_node.get("current_landed_city"))
		elif str(local_ship_node.get("landed_puesto_id")) != "":
			var pu: Dictionary = NetworkManager.find_puesto(str(local_ship_node.get("landed_puesto_id")))
			if not pu.is_empty():
				s_name = str(pu.get("nombre", s_name))
		elif str(local_ship_node.get("landed_city_id")) != "":
			var c_info = NetworkManager.find_city(str(local_ship_node.get("landed_city_id")))
			if not c_info.is_empty():
				s_name = str(c_info.get("name", s_name))

		current_hangar_node.setup(s_name, local_ship_node, self, true)
		add_child(current_hangar_node)
		print("[MainManager] 🚶 Desembarcando a pie en 1ª persona al lado de la nave (Mandos de Nave APAGADOS)...")

func undock_from_hangar() -> void:
	_fotograma_embarque = Engine.get_process_frames()
	# Sentado a los mandos: el primer paso de la guia del piloto nuevo.
	if guia_novato:
		guia_novato.paso_cliente("mandos")
	if current_hangar_node != null:
		current_hangar_node.queue_free()
		current_hangar_node = null

	# Reactivar mandos de vuelo de la nave
	if flight_controls and flight_controls.has_method("set_flight_enabled"):
		flight_controls.set_flight_enabled(true)

	var hud := get_node_or_null("CanvasLayer/HUD")
	if hud:
		hud.visible = true

	if camera:
		camera.make_current()

	print("[MainManager] 🚀 Embarcando en la nave. Lista para despegar con [L]...")

## Escaneo de largo alcance: durante ESCANEO_DURACION_MS el overview deja
## de recortar por ALCANCE_PASIVO y enseña el sistema entero, como antes
## de este item. Tiene recarga: no es un interruptor, es una decision que
## se paga con no poder repetirla en un rato.
## El Cuaderno de hitos (lo descubierto, con el mapa del planeta).
func abre_cuaderno() -> void:
	if cuaderno_hitos:
		cuaderno_hitos.alterna()


func activar_escaneo() -> void:
	var ahora := Time.get_ticks_msec()
	if ahora < escaneo_disponible_ms:
		if hud_label:
			hud_label.text = tr("📡 Escáner recargando: ") + str(int(ceil((escaneo_disponible_ms - ahora) / 1000.0))) + "s"
		return
	escaneo_hasta_ms = ahora + int(Ajustes.f("escaneo_duracion_s", ESCANEO_DURACION_MS / 1000.0) * 1000)
	if guia_novato:
		guia_novato.paso_cliente("escaner")
	escaneo_disponible_ms = ahora + int(Ajustes.f("escaneo_recarga_s", ESCANEO_COOLDOWN_MS / 1000.0) * 1000)
	if noticias:
		noticias.anuncia("📡 Escaneo de largo alcance activado")
	# Sobre un planeta, ademas, la direccion aproximada del yacimiento mas cercano.
	if detector_yacimientos:
		var firma: String = detector_yacimientos.escaneo()
		if firma != "":
			if noticias:
				noticias.anuncia(firma)
			avisa(firma)
	# Y sobre el mar, el banco de peces mas cercano.
	if cardumenes:
		var banco: String = cardumenes.escaneo()
		if banco != "" and noticias:
			noticias.anuncia(banco)
	# Y la señal de hito mas cercana: la identifica (Senales.gd).
	if senales:
		var sen: String = senales.escaneo()
		if sen != "":
			if noticias:
				noticias.anuncia(sen)
			avisa(sen)
	# Y el incidente de salvamento mas cercano (descubre un alijo si esta cerca).
	if salvamento:
		var inc: String = salvamento.escaneo()
		if inc != "":
			if noticias:
				noticias.anuncia(inc)
			avisa(inc)

## [F5]: pone o quita el seguro de las armas. Lo decide el servidor; el
## boton y el aviso cambian cuando llega su estado (armado en s_world_state).
func toggle_armamento() -> void:
	if current_hangar_node != null or estacion_sesion != null or (modo_a_pie != null and modo_a_pie.a_pie()):
		return
	NetworkManager.send_armamento()


func _pinta_btn_armas(armado: bool) -> void:
	if btn_armas == null:
		return
	btn_armas.text = "⚔ ARMADAS [F5]" if armado else "🔒 Seguro [F5]"
	btn_armas.modulate = Color(1.0, 0.35, 0.3) if armado else Color(0.6, 0.85, 0.6)


func toggle_weapon() -> void:
	if current_locked_target_id == "":
		if hud_label:
			hud_label.text = "⚠️ ¡No hay objetivo fijado! Selecciona una nave o asteroide primero."
		return
		
	if active_ships.has(current_locked_target_id):
		var node = active_ships[current_locked_target_id]
		if node.entity_type == "asteroid" or node.entity_type == "planet":
			NetworkManager.send_mine_asteroid(current_locked_target_id)
			return
			
	NetworkManager.send_toggle_weapon()


# Lo que la radio necesita para saber como llega la señal (Radio.pon_senal):
# si se va en curvatura, si se esta en un planeta, a que distancia queda
# la estacion o puerta mas cercana y si hay un tiroteo cerca.
const RADIO_COMBATE_CERCA := 2500.0

## Donde camina el piloto, para que la radio suene de fondo (Radio.ambiente).
## Sentado a los mandos de su nave (ni a pie, ni dentro, ni en una estacion).
func a_los_mandos() -> bool:
	return local_ship_node != null and current_hangar_node == null and estacion_sesion == null 		and not (modo_a_pie != null and modo_a_pie.a_pie())


## Donde esta el piloto, para que la ayuda (F12) abra el tema de ese sitio:
## estacion, base, speeder, ciudad_pie (subte y galeria), nave (por dentro),
## ciudad (hangar o posado en una), a_pie (en un planeta), gaseoso, mar,
## planeta (en la atmosfera) o espacio.
func contexto_ayuda() -> String:
	if estacion_sesion != null:
		var d = estacion_sesion.get("datos")
		return "base" if d is Dictionary and d.get("base") else "estacion"
	if CUEVAS.bajo_techo > 0.5:
		return "cueva"
	if get_tree().get_first_node_in_group("speeder_montado") != null:
		return "speeder"
	var lugar := _lugar_radio()
	if lugar == "nave":
		return "nave"
	if lugar == "hangar":
		return "ciudad"
	if _en_una_cantina():
		return "cantina"
	if lugar != "":
		return "ciudad_pie"
	if current_hangar_node != null or (modo_a_pie != null and modo_a_pie.a_pie()):
		return "a_pie"
	var bioma := str(estado_propio.get("currentBiome", ""))
	if bioma.contains("gigante gaseoso"):
		return "gaseoso"
	if bool(estado_propio.get("isLanded", false)) and str(estado_propio.get("landedCity", "")) != "":
		return "ciudad"
	if bioma == "Océano" or bioma.begins_with("Banquisa"):
		return "mar"
	if bool(estado_propio.get("isInAtmosphere", false)):
		return "planeta"
	return "espacio"


# La de la ciudad (bajo la galeria) o la de un pueblo.
func _en_una_cantina() -> bool:
	var metro := get_tree().get_first_node_in_group("metro_ciudad")
	if metro != null and metro.has_method("piloto_en_cantina") and metro.piloto_en_cantina():
		return true
	for l in get_tree().get_nodes_in_group("local_pueblo"):
		if str(l.get("tipo")) == "cantina" and l.has_method("piloto_dentro") and l.piloto_dentro():
			return true
	return false


func _lugar_radio() -> String:
	if current_hangar_node != null and current_hangar_node.has_method("lugar_radio"):
		return current_hangar_node.lugar_radio()
	if modo_a_pie != null and modo_a_pie.a_pie():
		return modo_a_pie.lugar_radio()
	return ""


func _senal_radio(s_data: Dictionary) -> Dictionary:
	var repetidor := INF
	var combate := bool(s_data.get("isFiringWeapon", false))
	if is_instance_valid(local_ship_node):
		var yo := local_ship_node.global_position
		for n in active_ships.values():
			if not is_instance_valid(n) or n == local_ship_node:
				continue
			var tipo := str(n.get("entity_type"))
			if tipo == "station" or tipo == "stargate":
				repetidor = minf(repetidor, yo.distance_to(n.global_position))
			elif not combate and bool(n.get("disparando")) \
					and yo.distance_to(n.global_position) < RADIO_COMBATE_CERCA:
				combate = true
	return {
		"curvatura": bool(s_data.get("isWarping", false)),
		"posada": bool(s_data.get("isLanded", false)),
		"atmosfera": bool(s_data.get("isInAtmosphere", false)),
		"repetidor": repetidor,
		"combate": combate,
	}


func _unhandled_input(event: InputEvent) -> void:
	# Esc que nadie ha usado (ningun panel ni modo delante) abre el menu.
	# MainManager es la raiz: le llega despues que a todos sus hijos.
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE and menu_pausa != null and not ModoFoto.activo and not UIStyle.hay_modal(get_tree()):
		menu_pausa.abre()
		get_viewport().set_input_as_handled()
		return
	# Las teclas de la nave (F1, L, R, H...) no cuentan con un panel delante.
	if event is InputEventKey and UIStyle.hay_modal(get_tree()):
		return
	if event is InputEventKey and event.pressed:
		if event.keycode == KEY_F1:
			toggle_weapon()
		elif event.keycode == KEY_F2 and not event.echo:
			lanza_misil()
		elif event.keycode == KEY_F5 and not event.echo and event.shift_pressed:
			# Mayus+F5: el modo de las torretas de la IA (libre, solo fijados, alto el fuego).
			if current_hangar_node == null and estacion_sesion == null and not (modo_a_pie != null and modo_a_pie.a_pie()):
				NetworkManager.send_json({"type": "c_torretas", "modo": "siguiente"})
		elif event.keycode == KEY_F5 and not event.echo:
			toggle_armamento()
		elif event.keycode == KEY_F3 and not event.echo:
			fija_enemigo_cercano()
		elif event.keycode == KEY_F8 and not event.echo and current_hangar_node == null and not (modo_a_pie != null and modo_a_pie.a_pie()) and estacion_sesion == null:
			# El escaner de circuitos (SistemasNave.gd) solo existe a pie:
			# en los mandos F8 no hacia nada y no decia por que.
			avisa("🔧 El escáner de circuitos [F8] se usa a pie: levántate con [H]")
		elif event.keycode == KEY_L:
			# A pie la L es la linterna (LinternaPiloto.gd), no el tren.
			var a_pie_l := get_tree().get_first_node_in_group("piloto_a_pie")
			if a_pie_l == null or not a_pie_l.is_processing_unhandled_input():
				toggle_landing()
		elif event.keycode == KEY_R and event.shift_pressed and not event.ctrl_pressed and not event.echo:
			abre_cuaderno()
		elif event.keycode == KEY_R:
			# La misma R ata y desata una caja a pie (CargaAPie.gd): a pie
			# -en el hangar o caminando por dentro de la nave- no debe
			# ademas activar el escaner de largo alcance.
			var a_pie: bool = current_hangar_node != null or (modo_a_pie != null and modo_a_pie.a_pie()) 				or estacion_sesion != null
			if not a_pie:
				activar_escaneo()
		elif event.keycode == KEY_U and not event.echo:
			# El visor del cristal de la cabina: normal, polarizado, nocturno, termico.
			var a_pie_u: bool = current_hangar_node != null or (modo_a_pie != null and modo_a_pie.a_pie()) 				or estacion_sesion != null
			if not a_pie_u and local_ship_node != null and local_ship_node.has_method("accion_cabina"):
				local_ship_node.accion_cabina("vision")
		elif event.keycode == KEY_H and estacion_sesion != null:
			# Dentro de una estacion se sale por la esclusa con [E] (la
			# atiende EstacionSesion): H no debe desembarcar en la nave.
			pass
		elif event.keycode == KEY_H and current_hangar_node == null 				and not (modo_a_pie and modo_a_pie.a_pie()) and intenta_entrar_en_estacion():
			pass
		elif event.keycode == KEY_H:
			# H y F hacen lo mismo dentro de un hangar de ciudad: son la
			# misma accion y tener dos que se comportan distinto es como
			# se llego a la calle en vez de a la bahia.
			if modo_a_pie and modo_a_pie.a_pie():
				modo_a_pie.sube()
			elif current_hangar_node != null:
				undock_from_hangar()
			elif Engine.get_process_frames() != _fotograma_embarque:
				dock_in_hangar()
			
	if estacion_sesion != null:
		return
	# Con el raton capturado para volar, el clic izquierdo es el gatillo
	# (Canones.gd): ni fija ni manda la nave al centro de la pantalla.
	if canones and canones.puede_disparar() and event is InputEventMouseButton 			and event.button_index == MOUSE_BUTTON_LEFT:
		return
	# A pie el clic es del piloto (colocar muebles, coger cajas...), no una orden a la nave. Antes cada
	# clic decorando la casa mandaba la nave posada "a ese punto": despegaba sola, se quedaba dando
	# vueltas sin llegar nunca y el servidor dejaba de tener al piloto a pie.
	if current_hangar_node != null or (modo_a_pie and modo_a_pie.a_pie()):
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		var mouse_pos = event.position
		
		var clicked_ship_id: String = ""
		var closest_dist: float = 60.0
		
		for s_id in active_ships.keys():
			if s_id == NetworkManager.local_player_id: continue
			var s_node = active_ships[s_id]
			if camera:
				var screen_pos = camera.unproject_position(s_node.global_position)
				var dist = mouse_pos.distance_to(screen_pos)
				if dist < closest_dist:
					closest_dist = dist
					clicked_ship_id = s_id
					
		if clicked_ship_id != "":
			lock_target_by_id(clicked_ship_id)
			return

		var ray_origin = camera.project_ray_origin(mouse_pos)
		var ray_dir = camera.project_ray_normal(mouse_pos)
		
		var target_depth = 120.0
		if local_ship_node and camera:
			target_depth = camera.global_position.distance_to(local_ship_node.global_position) + 80.0
			
		var target_3d = ray_origin + ray_dir * target_depth
		NetworkManager.send_navigate_to(target_3d)


# Creditos y bodega, que son el marcador del bucle minar -> vender.
func _creditos(s_data: Dictionary) -> String:
	return tr("%s cr | Bodega %d/%d m³") % [
		_miles(int(s_data.get("credits", 0))),
		int(s_data.get("cargoUsed", 0)),
		int(s_data.get("cargoCapacity", 0))]


# La altura en la linea de estado: "40 m", "1.250 m" o "12,4 km".
func _metros(alt) -> String:
	var m := float(alt)
	if absf(m) >= 10000.0:
		return (tr("%.1f km") % (m / 1000.0)).replace(".", ",")
	return _miles(int(round(m))) + tr(" m")


func _miles(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "." + out
	return ("-" if n < 0 else "") + out


# ------------------------------------------------------------
#  LO QUE LEEN LAS PANTALLAS DE LA CABINA (MFDLienzo.gd)
# ------------------------------------------------------------

var hud_limpio: Node = null
# La vision general, como lista: {id, nombre, dist, tipo, color}.
var contactos: Array = []
# Ciudades, puestos y eventos del planeta: {id, nombre, tipo, dist, rumbo_rel, pos}.
var destinos: Array = []
# Los eventos abiertos del sistema, del mas cercano al mas lejano, con el
# mismo formato que `destinos` y el evento entero en "evento".
var eventos_cabina: Array = []
# Los avisos que han pasado por la linea de estado y las noticias.
var registro: Array = []
# El destino marcado en la pantalla de DESTINOS (el casco lo señala).
var ruta_id := ""
var ruta_pos := Vector3.INF
var ruta_nombre := ""
var _destinos_t := 0
var _todos_destinos := {}


# Un aviso corto en la linea de estado, que se va solo.
func _al_aviso_taller(d: Dictionary) -> void:
	# Se empieza a cargar un lote nuevo (server/lotes.js): cual es y lo que paga.
	if str(d.get("type", "")) == "s_lote_aviso":
		var l: Dictionary = d.get("lote", {})
		var a: Dictionary = l.get("attr", {})
		var verbo: String = {"minando": "⛏ Minando", "pescando": "🐟 Pescando", "sorbiendo": "🌀 Sorbiendo"}.get(str(d.get("como", "")), "⛏ Cargando")
		var t := tr("%s el lote «%s» de %s — Pureza %d · Dureza %d · Conductividad %d · Energía %d · Estabilidad %d. La ciudad lo paga ×%s.") % [
			verbo, str(l.get("nombre", "")), str(l.get("clase", "")), int(a.get("pur", 0)), int(a.get("dur", 0)), int(a.get("con", 0)),
			int(a.get("ene", 0)), int(a.get("est", 0)), str(d.get("factor", 1)).replace(".", ",")]
		if str(l.get("excepcional", "")) != "":
			t += " ★ ¡Excepcional!"
		avisa(t)
		anota(t, Color(0.6, 0.9, 1.0))
		return
	if str(d.get("type", "")) != "s_taller_aviso":
		return
	var txt := ""
	if d.get("hechos") is Array:
		var partes: Array = []
		for h in d["hechos"]:
			partes.append(tr("%s ×%d (calidad %.2f)") % [str(h.get("nombre", "")), int(h.get("n", 1)), float(h.get("calidad", 0))])
		txt = tr("🛠 Taller: terminado ") + ", ".join(partes)
		if int(d.get("quedan", 0)) > 0:
			txt += tr(". Quedan %d en cola.") % int(d.get("quedan", 0))
	elif str(d.get("desgaste", "")) != "":
		var p: Dictionary = d.get("pieza", {})
		if str(d["desgaste"]) == "averiada":
			txt = tr("⚠ %s averiada: ya no suma nada. Repárala en el taller [N].") % str(p.get("nombre", "Pieza"))
		else:
			txt = tr("⚠ %s gastada (menos del 25 %%): rinde un 15 %% menos.") % str(p.get("nombre", "Pieza"))
	elif str(d.get("aprendido", "")) != "":
		txt = tr("📜 Plano aprendido: %s. Ya puedes fabricarlo en el taller [N].") % str(d["aprendido"])
	if txt != "":
		avisa(txt)
		anota(txt)


func avisa(texto: String) -> void:
	_aviso_ext = texto
	_aviso_ext_t = Time.get_ticks_msec() / 1000.0 + 4.0
	if hud_label:
		hud_label.text = texto


func anota(texto: String, color: Color = Color(0.93, 0.97, 1.0)) -> void:
	registro.push_front({"hora": Time.get_time_string_from_system().substr(0, 8), "texto": texto, "color": color})
	if registro.size() > 40:
		registro.resize(40)


## Una ruta a un punto que no esta en DESTINOS (la wiki: «Buscar el más cercano»).
## El casco la señala igual; se borra con otra ruta o pulsandola en DESTINOS.
func fija_ruta(id: String, nombre: String, pos: Vector3) -> void:
	ruta_id = id
	ruta_pos = pos
	ruta_nombre = nombre
	avisa(tr("🧭 Ruta a ") + nombre)


func pon_ruta(id: String) -> void:
	if id == ruta_id:
		ruta_id = ""
		ruta_pos = Vector3.INF
		ruta_nombre = ""
		avisa("Ruta borrada")
		return
	var d: Dictionary = _todos_destinos.get(id, {})
	if d.is_empty():
		for x in destinos:
			if str(x.get("id", "")) == id:
				d = x
	if not d.is_empty():
		ruta_id = id
		ruta_pos = d["pos"]
		ruta_nombre = str(d.get("nombre", ""))
		avisa(tr("🧭 Ruta a ") + ruta_nombre)


# Los eventos de los demas sistemas: sin distancia ni rumbo (estan a un
# salto), con el nombre del sistema para saber a donde saltar.
func _eventos_de_otros_sistemas() -> Array:
	var out: Array = []
	for e in NetworkManager.eventos_galaxia:
		if str(e.get("sistema", "")) == NetworkManager.current_system_id:
			continue
		out.append({"id": "e:" + str(e.get("id", "")), "nombre": nombre_evento(e), "tipo": "evento",
			"evento": e, "otro_sistema": str(e.get("sistemaNombre", e.get("sistema", "")))})
	return out


# Lo que es un evento, en corto: "Escasez de Feldespato", "Combate"...
static func nombre_evento(e: Dictionary) -> String:
	var rec := str(e.get("recurso", ""))
	match str(e.get("tipo", "")):
		"descubrimiento": return Idioma.t("Veta de ") + rec
		"escasez": return Idioma.t("Escasez de ") + rec
		"batalla": return "Combate"
		"patrulla": return "Patrulla pirata"
		"convoy": return Idioma.t("Convoy de ") + rec
		"socorro": return Idioma.t("Socorro · ") + rec
		"derelicto": return Idioma.t("Estación abandonada N%d") % int(e.get("nivel", 1))
	return "Evento"


# La casa propia como destino ({} si no tienes): busca en todos los planetas del sistema, no solo en el de debajo.
func _destino_casa(yo: Vector3, arriba: Vector3, morro: Vector3, derecha: Vector3) -> Dictionary:
	for pid in NetworkManager.planet_cities:
		for h in NetworkManager.get_houses_for_planet(str(pid)):
			if not (h is Dictionary) or not bool(h.get("mio", false)):
				continue
			var planeta = active_ships.get(str(pid))
			if planeta == null or not is_instance_valid(planeta):
				continue
			var n := Vector3(float(h.get("nx", 0)), float(h.get("ny", 1)), float(h.get("nz", 0))).normalized()
			var pos: Vector3 = (planeta as Node3D).global_position + n * float(h.get("deckRadius", 7000.0))
			var v := pos - yo
			var hz := v - arriba * v.dot(arriba)
			var nombre := "Mi casa"
			var pn := str(planeta.get("ship_name")) if planeta.get("ship_name") != null else ""
			if planeta != local_ship_node._busca_planeta() and pn != "":
				nombre += " · " + pn
			return {"id": "h:" + str(h.get("id", pid)), "nombre": nombre, "tipo": "casa", "pos": pos,
				"dist": v.length(),
				"rumbo_rel": rad_to_deg(atan2(hz.dot(derecha), hz.dot(morro))) if hz.length_squared() > 1.0 else 0.0}
	return {}


func _actualiza_destinos() -> void:
	var ahora := Time.get_ticks_msec()
	if ahora - _destinos_t < 400:
		return
	_destinos_t = ahora
	var salida: Array = []
	if not is_instance_valid(local_ship_node) or not local_ship_node.has_method("_busca_planeta"):
		destinos = salida
		eventos_cabina = _eventos_de_otros_sistemas()
		return
	var yo: Vector3 = local_ship_node.global_position
	var planeta: Node3D = local_ship_node._busca_planeta()
	var arriba: Vector3 = local_ship_node.get("arriba_servidor") if local_ship_node.get("arriba_servidor") != null else Vector3.UP
	if arriba.length_squared() < 0.5:
		arriba = Vector3.UP
	arriba = arriba.normalized()
	var vp: Node3D = local_ship_node.get("visual_pivot")
	var morro: Vector3 = vp.global_transform.basis.z if vp else -local_ship_node.global_transform.basis.z
	morro = (morro - arriba * morro.dot(arriba))
	if morro.length_squared() < 0.0001:
		morro = arriba.cross(Vector3.RIGHT)
	morro = morro.normalized()
	var derecha := morro.cross(arriba).normalized()
	var candidatos: Array = []
	if planeta != null:
		var pid := str(planeta.get("player_id"))
		for c in NetworkManager.get_cities_for_planet(pid):
			if c is Dictionary:
				var n := Vector3(float(c.get("nx", 0)), float(c.get("ny", 1)), float(c.get("nz", 0))).normalized()
				candidatos.append({"id": "c:" + str(c.get("id", c.get("name", ""))), "nombre": str(c.get("name", "Ciudad")),
					"tipo": "ciudad", "pos": planeta.global_position + n * float(c.get("deckRadius", 7000.0))})
		for p in NetworkManager.get_puestos_for_planet(pid):
			if p is Dictionary:
				var n2 := Vector3(float(p.get("nx", 0)), float(p.get("ny", 1)), float(p.get("nz", 0))).normalized()
				candidatos.append({"id": "p:" + str(p.get("id", "")), "nombre": str(p.get("nombre", "Puesto")),
					"tipo": "puesto", "pos": planeta.global_position + n2 * float(p.get("deckRadius", 7000.0))})
	var de_eventos: Array = []
	for e in NetworkManager.eventos_abiertos():
		de_eventos.append({"id": "e:" + str(e.get("id", "")), "nombre": nombre_evento(e),
			"tipo": "evento", "evento": e, "pos": Vector3(float(e.get("x", 0)), float(e.get("y", 0)), float(e.get("z", 0)))})
	candidatos.append_array(de_eventos)
	for c2 in candidatos:
		var v: Vector3 = (c2["pos"] as Vector3) - yo
		var h := v - arriba * v.dot(arriba)
		c2["dist"] = v.length()
		c2["rumbo_rel"] = rad_to_deg(atan2(h.dot(derecha), h.dot(morro))) if h.length_squared() > 1.0 else 0.0
		salida.append(c2)
	salida.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	# Los eventos quedan fuera del recorte: un evento lejano sigue siendo un
	# sitio al que se quiere poner rumbo desde la pagina de EVENTOS.
	var eventos_ord: Array = salida.filter(func(x): return x["tipo"] == "evento")
	eventos_cabina = eventos_ord + _eventos_de_otros_sistemas()
	if salida.size() > 40:
		salida = salida.filter(func(x): return x["tipo"] != "evento")
		salida.resize(mini(salida.size(), 40 - mini(eventos_ord.size(), 20)))
		salida.append_array(eventos_ord)
		salida.sort_custom(func(a, b): return float(a["dist"]) < float(b["dist"]))
	# TU CASA, siempre la primera y aunque este en otro planeta del sistema: es el destino al que mas se vuelve
	# y, sin el radar atmosferico, el unico sitio donde se puede ver donde queda.
	var casa := _destino_casa(yo, arriba, morro, derecha)
	if not casa.is_empty():
		salida.push_front(casa)
	destinos = salida
	# Todos, sin recortar, y los puestos de los encargos aunque esten en otro
	# planeta del sistema: la pantalla de CONTRATOS les pone rumbo.
	var todos := {}
	for c3 in candidatos:
		todos[c3["id"]] = c3
	if not casa.is_empty():
		todos[casa["id"]] = casa
	for pid2 in _puestos_de_encargos():
		if todos.has("p:" + pid2):
			continue
		var x := _destino_puesto_lejano(pid2, yo, arriba, morro, derecha)
		if not x.is_empty():
			todos[x["id"]] = x
	_todos_destinos = todos
	if ruta_id != "" and todos.has(ruta_id):
		ruta_pos = todos[ruta_id]["pos"]


## Un destino por su id ("p:<puesto>", "c:…", "e:…", "h:…") aunque se haya
## quedado fuera del recorte de DESTINOS: {id, nombre, tipo, pos, dist, rumbo_rel} o {}.
func destino_por_id(id: String) -> Dictionary:
	return _todos_destinos.get(id, {})


# Los puestos a los que llevan los encargos en curso (cajas y viajeros).
func _puestos_de_encargos() -> Array:
	var out: Array = []
	for c in NetworkManager.mis_contratos:
		for k in ["origen", "destino"]:
			if str(c.get(k, "")) != "" and not out.has(str(c[k])):
				out.append(str(c[k]))
	for c in NetworkManager.viajeros_activos:
		for v in c.get("viajeros", []):
			var d := str(v.get("destino", c.get("destino", "")))
			if d != "" and not out.has(d):
				out.append(d)
	return out


# Un puesto de otro planeta del sistema (si su planeta esta cargado).
func _destino_puesto_lejano(pid: String, yo: Vector3, arriba: Vector3, morro: Vector3, derecha: Vector3) -> Dictionary:
	for planeta_id in NetworkManager.planet_cities:
		for p in NetworkManager.get_puestos_for_planet(str(planeta_id)):
			if not (p is Dictionary) or str(p.get("id", "")) != pid:
				continue
			var planeta = active_ships.get(str(planeta_id))
			if planeta == null or not is_instance_valid(planeta):
				return {}
			var n := Vector3(float(p.get("nx", 0)), float(p.get("ny", 1)), float(p.get("nz", 0))).normalized()
			var pos: Vector3 = (planeta as Node3D).global_position + n * float(p.get("deckRadius", 7000.0))
			var v := pos - yo
			var h := v - arriba * v.dot(arriba)
			return {"id": "p:" + pid, "nombre": str(p.get("nombre", "Puesto")), "tipo": "puesto", "pos": pos, "dist": v.length(),
				"rumbo_rel": rad_to_deg(atan2(h.dot(derecha), h.dot(morro))) if h.length_squared() > 1.0 else 0.0}
	return {}
