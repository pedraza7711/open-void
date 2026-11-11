extends Node

const SALIDA := preload("res://scripts/Salida.gd")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		SALIDA.cierra(get_tree())

# Gestor de Red WebSocket para Godot 4 (Navegación & Minería Multisectorial EVE)
signal connected_to_server()
signal disconnected_from_server()
signal player_initialized(player_id: String, ship_data: Dictionary)
signal world_state_updated(ships: Array)
signal weapon_fired(attacker_id: String, target_id: String, damage: float, shield: float, armor: float, hull: float)
signal ship_destroyed(ship_id: String, killer_id: String)
# Misiles guiados (server/misiles.js): sale, pega, se pierde, o el servidor
# dice por que no ha salido. Las posiciones en vuelo llegan con cada foto
# del mundo, en `misiles_estado`.
signal missile_launched(data: Dictionary)
signal missile_hit(data: Dictionary)
signal missile_lost(data: Dictionary)
signal missile_denied(motivo: String)
signal misiles_estado(lista: Array)
# Cañones apuntados (server/disparos.js): un proyectil que sale y uno que pega.
signal disparo(data: Dictionary)
signal disparo_impacto(data: Dictionary)
signal disparo_rechazado(cseq: int, motivo: String)
signal system_changed(system_id: String, system_name: String)
signal mining_pulse(miner_id: String, asteroid_id: String, ore_type: String, extracted: int, remaining_ore: int, cargo_used: int, cargo_cap: int)
signal planet_mining_pulse(miner_id: String, planet_id: String, biome: String, ore_type: String, extracted: int, cargo_used: int, cargo_cap: int)
signal trade_result(info: Dictionary)
signal auth_success(name: String, token: String)
signal auth_failed(reason: String)
# Morir es un suceso PERSONAL: ship_destroyed lo recibe todo el sistema y
# sirve para que los demas te vean estallar; estos dos solo llegan al muerto.
signal you_died(info: Dictionary)
signal respawned(info: Dictionary)
# Los yacimientos de un planeta cambiaron (uno se agoto o nacio otro).
signal yacimientos_cambiados(planet_id: String)
signal bases_cambiadas(planet_id: String)   # s_bases: una base del desierto nacio o se mudo
signal base_aviso(data: Dictionary)          # s_base_aviso: zona antiaerea / fuego
# A pie junto a una base (server/juego/bases.js): todo en el marco local de la base.
signal base_zona(data: Dictionary)           # s_base_zona: entra/sale de la zona de combate
signal base_estado(data: Dictionary)         # s_base_estado, 10 Hz: guardias y alarma
signal base_cae(data: Dictionary)            # s_base_cae: un guardia abatido
signal base_bolsas(data: Dictionary)         # s_base_bolsas: lo que hay en el suelo
signal base_alarma(data: Dictionary)         # s_base_alarma: suena o se apaga
signal base_limpia(data: Dictionary)         # s_base_limpia: ya no queda nadie; 20 min de saqueo
signal base_noticia(data: Dictionary)        # s_base_noticia: nace una base (rumor de donde)
# Las cuevas (server/juego/cuevas.js): la zona es la de una base (s_base_zona con baseId cueva:<id>);
# lo propio de la cueva llega aparte.
signal cueva_estado(data: Dictionary)        # s_cueva_estado, 10 Hz: el tolmo y el cofre
signal cueva_piedra(data: Dictionary)        # s_cueva_piedra: el tolmo lanza una piedra
signal cueva_impacto(data: Dictionary)       # s_cueva_impacto: la piedra cae o da
signal cueva_suceso(data: Dictionary)        # s_cueva_suceso: zarpazo, puñetazo, muere el tolmo
signal cueva_cofre(data: Dictionary)         # s_cueva_cofre: alguien abre el cofre (o no puede)
# Carreras de speeders (server/carreras_juego.js): respuestas propias, el estado
# de cada carrera en marcha (5 por segundo), lo que pasa en ella y el final.
signal carrera(data: Dictionary)
signal carrera_estado(data: Dictionary)
signal carrera_evento(data: Dictionary)
signal carrera_fin(data: Dictionary)
# La cantina de las carreras (nivel -3 de la galeria del subte, CantinaCarreras.gd): entrar/salir y lo que
# se ha cobrado en cada carrera del sistema.
signal cantina(data: Dictionary)
signal cantina_premio(data: Dictionary)
# La ruleta de la cantina (server/ruleta_juego.js): el estado de la mesa, lo tuyo de cada giro y las respuestas.
signal ruleta(data: Dictionary)
signal ruleta_resultado(data: Dictionary)
signal ruleta_respuesta(data: Dictionary)
# Las tragaperras de la cantina (server/tragaperras_juego.js): la tabla, tus tiradas, los errores y las de los demas.
signal tragaperras_info(data: Dictionary)
signal tragaperras_resultado(data: Dictionary)
signal tragaperras_respuesta(data: Dictionary)
signal tragaperras_vista(data: Dictionary)
# La pesca (server/cardumenes.js): un pulso de red de cualquier nave del sistema.
signal pesca_pulso(data: Dictionary)
# El salvamento (server/salvamento.js): la noticia de un incidente nuevo, lo
# que ha salido de una accion propia y el cobro de los naufragos en ciudad.
signal salvamento_noticia(texto: String)
signal salvamento_resultado(data: Dictionary)
signal salvamento_pago(data: Dictionary)
## Los incidentes de salvamento abiertos en el sistema (s_salvamento).
var salvamento: Array = []
## LA PROSPECCION CON EL SPEEDER (server/prospeccion.js): los yacimientos ya
## sondeados (id -> {planetId, nx, ny, nz, name, ore, richness}: las balizas)
## y lo que lleva la parrilla del speeder ({mineral: n}).
var sondeos: Dictionary = {}
var speeder_carga: Dictionary = {}
var speeder_carga_total := 0
var speeder_carga_max := 40
## Cada respuesta del servidor (recoge, sondeo, descarga, estado).
signal prospeccion(data: Dictionary)
# Los hitos cercanos de un planeta (server/hitos.js): los monta HitosPlaneta.gd.
signal hitos(data: Dictionary)
# Los caminos de un planeta (s_caminos, server/caminos.js): CaminosPlaneta.gd.
signal caminos(data: Dictionary)
# Lo que paso al registrar, recoger o escanear un hito (Senales.gd).
signal hito_resultado(data: Dictionary)
# Cuando llego la ultima lista de bancos de cada planeta (ms), para moverlos
# entre mensajes con su rumbo y su velocidad.
var cardumenes_ms: Dictionary = {}
# Una noticia del mundo: un evento acaba de dispararse. Llega una sola
# vez, al ocurrir.
signal noticia(texto: String, info: Dictionary)
# La radio del mundo (server/radio/): lo que suena ahora en la emision
# unica -tema, locutor o silencio- y desde cuando, en hora del servidor.
# Llega al entrar (dentro de s_init) y cada vez que cambia.
signal radio_cambio(info: Dictionary)
# Respuesta a una dedicatoria: {ok} o {ok: false, motivo}.
signal radio_dedicatoria(info: Dictionary)
# El chat entre pilotos (server/chat.js, Chat.gd): un mensaje {canal, de,
# deId, texto, t, para?}, el historial de un canal al entrar o al cambiar de
# sistema, un aviso (espera, piloto inexistente...) y a quien se ignora.
signal chat(msg: Dictionary)
signal chat_historial(info: Dictionary)
signal chat_error(motivo: String)
signal chat_ignorados(lista: Array)
# Se ha entrado con este piloto desde otro sitio y el servidor cierra esta sesion.
signal expulsado(motivo: String)
# Se perdio la conexion en partida y se vuelve a intentar dentro de `espera` s.
signal reconectando(intento: int, espera: float)
# Escuadron, ficha y amigos (server/grupos.js, Escuadron.gd): el escuadron
# entero cada segundo (null si no hay), una invitacion pendiente, la ficha
# publica de un piloto, la lista de amigos y un aviso para el registro.
signal grupo(g)
signal grupo_invitacion(info: Dictionary)
signal ficha_piloto(info: Dictionary)
signal amigos(info: Dictionary)
signal social_aviso(texto: String)
# Comercio entre pilotos (server/comercio.js, Intercambio.gd y ContratosPanel.gd):
# la mesa del intercambio, la cartera, las propuestas, las cajas que te tienden
# y los encargos de transporte. Llega el mensaje entero; cada uno mira su `type`.
signal comercio(data: Dictionary)
# Fase 4 del multijugador (Misiones.gd): el contenedor de botin (GPS, clave,
# saquear y soltar) y las escoltas. Llega el mensaje entero, como comercio.
signal misiones(data: Dictionary)
# Lotes, taller, gremio y mercado de ciudad (server/juego/industria.js):
# s_lotes, s_taller, s_taller_aviso, s_gremio, s_mercado. Llega el mensaje
# entero; TallerPanel y CityMarket miran su `type`.
signal industria(data: Dictionary)
# Lo que dice la IA de a bordo (server/ia_nave): {momento, urgente, partes}.
signal ia_nave(info: Dictionary)
# Las ayudas al piloto nuevo (server/novato.js): s_novato (estado de la guia y
# los hitos, un aviso, un hito ganado, unas gracias), s_novato_busca y
# s_novato_gracias. Lo pinta GuiaNovato.gd; la ayuda (F12) lee `novato_estado`.
signal novato(data: Dictionary)
# La torre de control de la ciudad (server/torre/): lo que dice y su estado
# (zona, autorizacion, espera), que pintan el pasillo y el HUD del cristal.
signal torre(info: Dictionary)
signal torre_estado(estado: Dictionary)
# Item 8: recompensa por un NPC y aviso de que la seguridad te ha marcado
# criminal. Tan personales como you_died/respawned -solo le llegan a
# quien dispara-.
signal bounty_received(creditos: int, de: String)
signal criminal_flagged(sistema: String, hasta: int, texto: String)
# Item 14.2: el laser minero se detuvo o esta saltando pulsos, y por que
# -bodega llena, fuera de rango, o sin condensador de sobra-. Cubre
# tambien los dos primeros motivos, que antes fallaban en silencio.
signal mining_halted(motivo: String)
# Vuelo en formacion (server/formacion.js): aceptada, rechazada o rota.
signal formacion(info: Dictionary)
# Vivienda: la previsualizacion y el resultado de reclamar son personales
# (solo le llegan a quien pregunta/compra); housing_added es publico, una
# casa nueva que acaba de aparecer en el sistema para todo el mundo.
signal housing_preview(info: Dictionary)
signal housing_result(info: Dictionary)
signal housing_added(planet_id: String, casa: Dictionary)
# Una casa derribada o mudada: desaparece de donde estaba (si se mudo, llega despues un housing_added).
signal housing_removed(planet_id: String, casa_id: String)
# Respuesta a cambiar el estilo de mi casa.
signal housing_style_result(info: Dictionary)
# El subte: el tren de la ciudad sale de una estacion a otra (lo ven todos), su estado al preguntar, y la
# respuesta a mi peticion.
signal metro_tren(info: Dictionary)
signal metro_estado(info: Dictionary)
signal metro_result(info: Dictionary)
# El hangar: la respuesta a pedir mi nave, y el aviso de que no se puede aterrizar ahora.
signal hangar_result(info: Dictionary)
signal aterrizaje_denegado(info: Dictionary)
signal entra_interior_result(info: Dictionary)
signal sale_interior(info: Dictionary)
# Respuesta a c_sale_interior: `movida` si la nave propia se ha venido al lado
# (se bajo lejos de donde subio, server/juego/a_bordo.js).
signal sale_interior_result(info: Dictionary)
# Cuanto adelanta el reloj del servidor al mio (ms): con el, todos calculan el tren en el mismo instante.
var reloj_servidor_ms: float = 0.0
# Decoracion de viviendas. deco_cambio es PUBLICO -un mueble se coloco, se
# movio o se quito en una casa del sistema, se vea o no-; deco_result solo
# le llega a quien lo pidio.
signal deco_cambio(planet_id: String, casa_id: String, op: String, obj: Dictionary)
signal deco_result(info: Dictionary)
# La casa hecha a mano (server/vivienda_obra.js): catalogo, cambios de cualquier casa del
# sistema, respuesta a lo que pedi, y llaves de obra.
signal obra_catalogo_recibido()
# La sesion de rodaje (render de animaticas, RodajeRender.gd): {ok, naveId, nombre, systemId, motivo}.
signal rodaje_respuesta(info: Dictionary)
signal obra_cambio(planet_id: String, casa_id: String, op: String, info: Dictionary)
signal obra_result(info: Dictionary)
signal obra_llaves(info: Dictionary)
signal obra_llave_recibida(info: Dictionary)
# Respuesta del almacen de la casa (solo le llega a quien lo pidio).
signal home_result(info: Dictionary)
# Respuesta a elegir si se reaparece en casa.
signal home_respawn(info: Dictionary)
signal deco_catalogo_recibido()
# Las piezas de decoracion que tiene el piloto sin colocar cambiaron.
signal deco_inventario_cambio()
# Respuesta a una compra en la tienda de decoracion.
signal deco_buy_result(info: Dictionary)
# Decoracion del interior de una nave (ver server/deco_nave.js): la lista
# entera de una nave, pedida al entrar; un cambio en cualquier nave del
# sistema (publico, como los muebles de una casa); y la respuesta a una
# peticion propia.
signal deco_nave_lista(ship_id: String, objetos: Array)
signal deco_nave_cambio(ship_id: String, op: String, obj: Dictionary)
signal deco_nave_result(info: Dictionary)
# Los numeros de vuelo de la clase de nave propia (ver server/ifcs.js), para
# que la prediccion del cliente use los mismos que el servidor.
signal ifcs_perfil_recibido(ship_model: String, perfil: Dictionary)
# Cajas de carga: el estado de todas las que le interesan a este piloto
# (NetworkManager.cajas) cambio -una sola, o todas al llegar s_cajas-.
signal cajas_cambiaron(caja: Dictionary)
signal caja_result(info: Dictionary)
# La refineria de a bordo (server/refineria.js): cola, cuenta atras y bandeja.
signal refineria_cambio(info: Dictionary)
# Las cajas de refinado guardadas en el almacen de la casa.
signal casa_cajas(info: Dictionary)
# Contratos de transporte (server/contratos.js).
signal contratos_recibidos(data: Dictionary)   # el tablon de un puesto
# El mapa de la galaxia alrededor del sistema actual (server/galaxia.js) y el
# estado del motor de salto: cargando / cancelado / rechazado / hecho.
signal mapa_galaxia(data: Dictionary)
signal salto(data: Dictionary)
signal mis_contratos_cambiaron()
signal contrato_evento(data: Dictionary)       # entrega, liquidado, fallido, abandonado
signal contrato_result(data: Dictionary)
# Viajeros (server/viajeros.js): el tablon y lo mio, lo que pasa a bordo, y la respuesta a cada orden.
signal viajeros_cambiaron()
signal viajeros_tablon(data: Dictionary)
signal viajeros_evento(evento: Dictionary)      # queja, aplauso, desvio, liquidado...
signal viajeros_result(data: Dictionary)
signal carga_golpe(data: Dictionary)           # la carga suelta golpea en la bodega
signal transpaleta_cambio(data: Dictionary)
signal rutas_recibidas(data: Dictionary)
# El atuendo del personaje a pie cambio en el probador (MenuAtuendo.gd).
signal atuendo_cambiado(nombre: String)
# La ropa por prendas (server/ropa.js): lo que se lleva puesto cambio (lo
# confirma el servidor), cambio lo que tienes o el catalogo, y el resultado
# de vestirse o de comprar.
signal look_cambiado(look: String)
signal ropa_cambio
signal look_result(data: Dictionary)
signal ropa_compra_result(data: Dictionary)
# Libreas de la nave (server/pinturas.js): llego o cambio el catalogo (las
# naves repintan lo que esperaba por el), cambio lo que tienes, y el
# resultado de comprar o ponerse una.
signal pinturas_catalogo
signal pinturas_cambio
signal pintura_result(data: Dictionary)
var pinturas_inventario: Array = []
var pinturas_todo := false
var pintura_puesta := ""
# Editor de mapa (server/editor_mapa.js): lo de un marco, cada cambio, el resultado de una orden y
# los puntos de guardado. Lo dibuja MapaEditado.gd para todos; lo edita EditorMapa.gd (admins).
signal editor_marco(data: Dictionary)
signal editor_cambio(data: Dictionary)
signal editor_result(data: Dictionary)
signal editor_puntos(data: Dictionary)
signal editor_disenos_cambio
signal editor_admin(admin: bool)
# El servidor ha contestado "no_a_pie" a una peticion de caja cuando el
# cliente esta caminando: se ha perdido el "a pie" del servidor (por ejemplo,
# si se reinicio y se volvio a entrar sin cerrar el juego). Quien sabe donde
# esta el piloto (HangarInterior, ModoAPie) vuelve a mandar el desembarco y
# llama a reintenta_caja(). Ver _peticion_caja().
signal a_pie_perdido()
# Estaciones abandonadas (server/estaciones.js) y la mochila del piloto.
signal estacion_entrada(info: Dictionary)      # s_estacion: el plano y quien esta
signal estacion_estado(info: Dictionary)       # s_estacion_estado, 10 Hz
signal estacion_caja(info: Dictionary)         # alguien abrio una caja
signal estacion_denegada(info: Dictionary)
signal estacion_caja_denegada(info: Dictionary)
signal estacion_fuera(info: Dictionary)
signal inventario_cambio()
signal inventario_venta(info: Dictionary)
# La armeria del mercado (server/armeria.js): {ofertas, credits, resultado}.
signal armeria(data: Dictionary)
# El chatarrero de la tienda de los pueblos (server/chatarrero.js): {aqui, ofertas, compra, credits, resultado}.
signal chatarrero(data: Dictionary)
signal mano_estado(info: Dictionary)           # arma, cargador, reserva, recargando
signal mano_disparo(info: Dictionary)          # un disparo de alguien de dentro
signal npc_grito(info: Dictionary)             # s_npc_grito: lo que gritan los enemigos y los guardias
signal pie_salud(info: Dictionary)
signal pie_muerto(info: Dictionary)
signal estacion_bolsas(info: Dictionary)
signal bolsa_abierta(info: Dictionary)   # s_bolsa: lo que hay dentro de la bolsa que se revisa
signal enemigo_cae(info: Dictionary)
# Fase 4: una puerta con tarjeta abierta, una mina que revienta o una
# torreta rota, y los avisos sueltos del servidor (el parche del traje).
signal estacion_puerta(info: Dictionary)
signal estacion_peligro(info: Dictionary)
signal estacion_aviso(info: Dictionary)
# Sistemas de a bordo (server/sistemas_nave/): el estado resuelto (y el plano,
# si se pidio), una averia concreta y lo que no se puede hacer por una.
signal sistemas(data: Dictionary)
signal sistema_averia(data: Dictionary)
signal sistemas_niega(que: String)
# Reparar a pie (fase 3): la respuesta al empezar (o por que no) y el final.
signal sistema_reparando(data: Dictionary)
signal sistema_reparado(data: Dictionary)

# Atuendo del personaje a pie. Se recuerda entre partidas en este archivo
# y viaja al servidor al bajarse de la nave y al cambiarlo, para que los
# demas lo vean igual. '' = el de fabrica (AvatarPersonaje.ATUENDO_DEFECTO).
const ARCHIVO_PERSONAJE := "user://personaje.cfg"
var atuendo: String = ""
# Lo que se lleva puesto prenda a prenda ("<Cuerpo>|id,id,..."). Manda el
# servidor (s_ropa_inventario): la ropa se compra y solo se puede llevar la
# propia. El archivo solo lo recuerda para enseñarlo antes de conectar.
var look: String = ""
# El arma que se lleva fuera, a pie ("Pistola", "Rifle" o ""): la pone
# ArmaSuperficie cada fotograma y viaja con c_foot_pose, para que los demas
# vean al piloto empuñandola (ShipController._actualiza_avatar_a_pie).
var arma_pie: String = ""
# Si el piloto a pie va agachado (PilotFPSController): viaja en la pose y el
# servidor le pone la caja de impacto baja (server/armas_mano.js).
var agachado_pie := false
# Ida y vuelta al servidor (ms), medida con c_latido cada LATIDO_S: la mitad
# va en cada disparo para que el servidor lo mire contra donde estaban los
# enemigos al apretar el gatillo (compensacion de latencia).
var latencia_ms := 80.0
const LATIDO_S := 2.0
var _t_latido := 0.0
# El catalogo de ropa ({piezas, conjuntos, kit}) y lo que tienes (ids).
var ropa_catalogo: Dictionary = {}
var ropa_inventario: Array = []
var ropa_todo := false
# Si este piloto es admin (lo dice el servidor al entrar: server/admins.js) y la biblioteca de diseños.
var es_admin := false
# El proceso de rodaje (RodajeRender.gd, -- --rodaje=...) no carga el mundo del invitado con
# el que entra: solo el del admin, cuando el servidor le da la sesion de rodaje. Antes cargaba
# los dos y, al cambiar de sistema con el primero a medio cargar (hilos del terreno, la
# maravilla...), la beta (plantilla release) se caia con 0xc0000005 y el render no acababa.
var rodaje_esperando := _es_rodaje()

var editor_disenos: Dictionary = {}
var _editor_pedido := 0

# Eventos del mundo que siguen abiertos, con su sitio. Se guardan aqui y
# no solo se anuncian: el titular pasa, y despues el piloto tiene que
# poder seguir yendo. Un evento del que solo queda el recuerdo de un
# mensaje es un evento que no existe.
var eventos_activos: Array = []
# Los abiertos de TODA la galaxia (con "sistemaNombre"), para la pagina de
# EVENTOS de la cabina. Los del sistema propio siguen en eventos_activos.
var eventos_galaxia: Array = []

var socket: WebSocketPeer = WebSocketPeer.new()
var is_connected_to_host: bool = false
var local_player_id: String = ""
# Ciudades por planeta, tal como las manda el servidor. Llegan una sola
# vez -en s_init y en s_system_changed- porque son datos fijos.
var planet_cities: Dictionary = {}
# Las cajas de refinado guardadas en MI casa, en el orden del servidor (s_casa_cajas).
var cajas_casa: Array = []
# El ultimo s_planet_mining_pulse tal cual (con depositName, richness, restante, cantidad).
var ultimo_pulso_planeta: Dictionary = {}
# Distribucion de cada tipo de puesto de carga (ranuras, bahias, terminal,
# pista, colisiones), tal cual la manda el servidor en s_init. Sale de
# server/puestos_modelos.json, el mismo archivo con el que valida.
var puestos_modelos: Dictionary = {}
# Puesto al que hay que ir ahora (origen o destino del contrato en curso), o "".
# Lo pinta el radar en verde y lo marca Objetivos.gd.
var puesto_objetivo: String = ""
# Salas, zonas de carga, anclajes y porton de cada interior, y medidas de las
# cajas (server/bodegas.json + cajas_tallas.json), de s_init.
var bodegas: Dictionary = {}
# id -> caja (Dictionary tal cual la manda el servidor): las propias y las de
# los muelles y el suelo del sistema.
var cajas: Dictionary = {}
# Lo ultimo que dijo el servidor de la refineria (s_refineria), con la hora
# local a la que llego para descontar la cuenta atras.
var refineria: Dictionary = {}
var refineria_t := 0.0
# Mis encargos de viajeros, sus recibos y mis plazas (s_viajeros).
var viajeros_activos: Array = []
var viajeros_recibos: Array = []
var viajeros_plazas := 0
var viajeros_ocupadas := 0
# Las plazas de mis asientos de pasaje ({id, pieza, clase, x, y, z, giro},
# coordenadas del interior) y los asientos mismos ({id, tipo, x, y, z, giro}).
var viajeros_asientos: Array = []
var viajeros_piezas: Array = []
# Viajando de pasajero en la nave de otro: sus viajeros y asientos
# (s_viajeros_cabina, sin el dinero), para verlos sentados.
var viajeros_cabina: Dictionary = {}
# Mis contratos activos, mis recibos y mi reputacion (s_mis_contratos).
var mis_contratos: Array = []
var mis_recibos: Array = []
var reputacion: Dictionary = {}
# Lo que tiene mi nave para carga especial {frio, contencion, bodegaFria,
# bodegaEstanca} y las licencias que se pueden comprar.
var equipo_carga: Dictionary = {}
var licencias_disponibles: Array = []
# Mi empresa de logistica (o null) y sus costes; si llevo la transpaleta.
var empresa = null
var empresa_costes: Dictionary = {}
var con_transpaleta := false
# Catalogo de decoracion, tal como lo manda el servidor al conectar: por id
# y en el orden del archivo.
var deco_catalogo: Dictionary = {}
# Catalogo de obra por id, y el bruto (celda, alto, acabados, vidrio, piezas en orden).
var obra_catalogo: Dictionary = {}
var obra_datos: Dictionary = {}
var deco_lista: Array = []
# Piezas compradas y sin colocar (id -> unidades). Con `deco_todo` el servidor deja
# usar todo el catalogo sin comprar nada.
var deco_inventario: Dictionary = {}
# De esas, las fabricadas en el taller: id -> [calidades], de mejor a peor
# (server/deco_tienda.js). Solo ellas dan mejora al colocarlas.
var deco_fabricadas: Dictionary = {}
var deco_todo: bool = false
# Los estilos de casa que ofrece el servidor: [{id, nombre, descripcion, extra, precio, cambio}].
var estilos_casa: Array = []
# Lo ultimo que dijo el servidor de la guia y los hitos (server/novato.js, paraCliente).
var novato_estado: Dictionary = {}

var current_system_id: String = "G0_0"
var current_system_name: String = ""
var server_url: String = "ws://127.0.0.1:8080"

# LA RECONEXION. Detras de Cloudflare la conexion se corta de vez en cuando
# (mantenimiento de su red, un reinicio del servidor). Si se corta EN PARTIDA el
# juego vuelve a conectar solo, con esperas que van creciendo, recarga la escena
# -el mundo se monta de cero, como al entrar- y el LoginPanel entra solo con el
# mismo piloto al ver `reconexion_auto`. Una expulsion (el mismo piloto entro
# desde otro sitio) no se reintenta: pelearian las dos sesiones.
# NAVES_SIN_RECONEXION=1 la apaga (bancos que cortan a proposito).
const RECONEXION_ESPERAS := [1.0, 2.0, 4.0, 8.0, 15.0]
const CIERRE_SESION_DUPLICADA := 4001
var reconexion_auto := false
var _reconectando := false
var _reconexion_intento := 0
var _reconexion_espera := 0.0
var _intentando := false
var _expulsado := false

static func _es_rodaje() -> bool:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rodaje="):
			return true
	return false


func _ready() -> void:
	# Cerrar la ventana pasa por SALIDA.cierra (audio callado antes de salir).
	get_tree().auto_accept_quit = false
	_carga_identidad()
	Idioma.cambiado.connect(send_idioma)
	var cfg := ConfigFile.new()
	if cfg.load(ARCHIVO_PERSONAJE) == OK:
		atuendo = str(cfg.get_value("personaje", "atuendo", ""))
		look = str(cfg.get_value("personaje", "look", ""))
	# Los bancos de prueba levantan su propio servidor en otro puerto; sin
	# esto todos se conectarian al del juego.
	var otro := OS.get_environment("NAVES_SERVIDOR")
	if otro != "":
		server_url = otro
	# El lanzador de la beta (lanzador/) arranca el juego con
	# `-- --servidor=ws://host:puerto`: el de los testers no es este PC.
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--servidor="):
			server_url = arg.trim_prefix("--servidor=")
	# El catalogo de decoracion que llega al conectar pesa mas de 100 KB (y
	# crece con cada tanda de piezas). Con el bufer de fabrica de Godot, 64 KB,
	# el socket se cerraba solo con el codigo 1009 ("Message too big") y el
	# juego no llegaba a conectar. Se deja holgura de sobra.
	socket.inbound_buffer_size = 4 * 1024 * 1024
	socket.outbound_buffer_size = 1024 * 1024
	socket.max_queued_packets = 4096
	# Un ping propio cada 30 s: Cloudflare corta los WebSocket que pasan unos
	# 100 s callados (en el login, por ejemplo). El servidor tambien late.
	if "heartbeat_interval" in socket:
		socket.heartbeat_interval = 30.0
	print("[NetworkManager] Conectando a ", server_url)
	socket.connect_to_url(server_url)

func _process(_delta: float) -> void:
	socket.poll()
	var state = socket.get_ready_state()
	
	if state == WebSocketPeer.STATE_OPEN:
		if not is_connected_to_host:
			is_connected_to_host = true
			_reconectando = false
			_intentando = false
			_reconexion_intento = 0
			print("[NetworkManager] Conexión establecida con el servidor.")
			emit_signal("connected_to_server")

		while socket.get_available_packet_count() > 0:
			var packet = socket.get_packet()
			var text_data = packet.get_string_from_utf8()
			parse_incoming_message(text_data)
		# El latido: para medir la ida y vuelta (latencia_ms).
		_t_latido -= _delta
		if autenticado and _t_latido <= 0.0:
			_t_latido = LATIDO_S
			send_json({"type": "c_latido", "t": Time.get_ticks_msec()})

	elif state == WebSocketPeer.STATE_CLOSED:
		if is_connected_to_host:
			is_connected_to_host = false
			var en_partida := autenticado
			print("[NetworkManager] Desconectado del servidor (código %d)." % socket.get_close_code())
			autenticado = false
			emit_signal("disconnected_from_server")
			if en_partida and not _expulsado and socket.get_close_code() != CIERRE_SESION_DUPLICADA 					and OS.get_environment("NAVES_SIN_RECONEXION") == "":
				_empieza_reconexion()
		elif _intentando:
			# El intento no llego a abrir: el siguiente, algo mas tarde.
			_intentando = false
			_reconexion_intento += 1
			_programa_reintento()
		if _reconectando and not _intentando:
			_reconexion_espera -= _delta
			if _reconexion_espera <= 0.0:
				_intentando = true
				print("[NetworkManager] Reconectando a ", server_url, " (intento ", _reconexion_intento + 1, ")")
				socket.connect_to_url(server_url)


func _empieza_reconexion() -> void:
	_reconectando = true
	_reconexion_intento = 0
	reconexion_auto = true
	_programa_reintento()
	# El mundo de antes ya no vale (otro id de jugador, otras naves): se monta de
	# cero, como al arrancar, y el LoginPanel nuevo entra solo.
	get_tree().reload_current_scene.call_deferred()


func _programa_reintento() -> void:
	_reconexion_espera = RECONEXION_ESPERAS[mini(_reconexion_intento, RECONEXION_ESPERAS.size() - 1)]
	emit_signal("reconectando", _reconexion_intento + 1, _reconexion_espera)


## Deja de reintentar (el piloto prefiere esperar o salir).
func cancela_reconexion() -> void:
	_reconectando = false
	reconexion_auto = false

# EL ESTADO DEL SISTEMA POR DIFERENCIAS. Al entrar se pide (c_auth con
# delta: 1) y el servidor manda una foto completa (s_world_state) y luego solo
# lo que cambia (s_world_delta: cambios -"~campo" trae solo las claves que
# cambian de un objeto-, quita, ids si cambian y lo que cambia de la entrada
# propia; server/juego/bucle.js, difundeEstado; tests/estado_delta.js). Aqui se rehacen los
# mismos diccionarios que traia la foto completa, asi que world_state_updated
# no cambia para nadie. Antes cada entidad viajaba entera 10 veces por
# segundo: con 30 pilotos juntos, 765 KB/s y su JSON que parsear en cada
# fotograma de red (server/tests/arbitro_rendimiento.js).
var _ws_cache: Dictionary = {}   # id -> la entrada completa
var _ws_orden: Array = []
var _ws_n: int = -1
var _ws_sis: String = ""


# Aplica unos cambios a una entrada. Un objeto que cambia en parte ("~campo")
# se copia antes de tocarlo: el de antes lo pueden tener aun los que escuchan.
func _ws_mezcla(e: Dictionary, c: Dictionary) -> Dictionary:
	for k in c:
		var ks := str(k)
		if ks.begins_with("~"):
			var nk := ks.substr(1)
			var antes = e.get(nk)
			var d: Dictionary = (antes as Dictionary).duplicate() if antes is Dictionary else {}
			var sub: Dictionary = c[k]
			for s in sub:
				d[s] = sub[s]
			e[nk] = d
		else:
			e[k] = c[k]
	return e


func _estado_sistema(msg_type: String, data: Dictionary) -> void:
	var ships: Array = []
	if msg_type == "s_world_state":
		ships = data.get("ships", [])
		_ws_cache.clear()
		_ws_orden.clear()
		_ws_n = int(data.get("n", -1))
		_ws_sis = str(data.get("systemId", ""))
		if _ws_n >= 0:
			for s in ships:
				if s is Dictionary:
					var id := str(s.get("id", ""))
					_ws_orden.append(id)
					# Una copia: lo que se emite lo pueden tocar los que escuchan.
					_ws_cache[id] = (s as Dictionary).duplicate()
	else:
		if str(data.get("systemId", "")) != _ws_sis or _ws_n < 0 or int(data.get("previo", -2)) != _ws_n:
			# Se perdio el hilo: la proxima, foto completa.
			_ws_n = -1
			send_json({"type": "c_world_full"})
			return
		_ws_n = int(data.get("n", -1))
		if data.has("ids"):
			_ws_orden = data["ids"]
			var quedan := {}
			for id in _ws_orden:
				quedan[str(id)] = true
			for id in _ws_cache.keys():
				if not quedan.has(id):
					_ws_cache.erase(id)
		var cambios: Dictionary = data.get("cambios", {})
		for id in cambios:
			_ws_cache[id] = _ws_mezcla(_ws_cache.get(id, {}), cambios[id])
		var quita: Dictionary = data.get("quita", {})
		for id in quita:
			if _ws_cache.has(id):
				for k in quita[id]:
					(_ws_cache[id] as Dictionary).erase(k)
		var yo = data.get("yo")
		if yo is Dictionary:
			var yid := str(yo.get("id", ""))
			var e: Dictionary = _ws_mezcla(_ws_cache.get(yid, {}), yo.get("c", {}))
			for k in yo.get("q", []):
				e.erase(k)
			_ws_cache[yid] = e
		for id in _ws_orden:
			var e = _ws_cache.get(str(id))
			if e != null:
				ships.append((e as Dictionary).duplicate())
	if data.has("timestamp"):
		reloj_servidor_ms = float(data["timestamp"]) - Time.get_unix_time_from_system() * 1000.0
	current_system_id = data.get("systemId", current_system_id)
	current_system_name = data.get("systemName", current_system_name)
	emit_signal("world_state_updated", ships)
	emit_signal("misiles_estado", data.get("misiles", []))


func parse_incoming_message(json_str: String) -> void:
	var json = JSON.new()
	var parse_result = json.parse(json_str)
	if parse_result != OK:
		return
		
	var data = json.data
	if not data is Dictionary:
		return
		
	var msg_type = data.get("type", "")
	# Lo mas frecuente primero (10 por segundo): el estado del sistema.
	if msg_type == "s_world_delta" or msg_type == "s_world_state":
		if not rodaje_esperando:
			_estado_sistema(msg_type, data)
		return
	# Los textos que manda el servidor, al idioma elegido (Idioma.gd). Lo que
	# escriben los pilotos en el chat no se toca.
	# La IA, la torre y la radio hablan con voz grabada en español: van aparte.
	if not msg_type in ["s_chat", "s_chat_historial", "s_radio_dedicatoria", "s_ia", "s_torre", "s_radio"]:
		Idioma.traduce_mensaje(data)
	if msg_type == "s_auth_success":
		piloto_token = data.get("token", piloto_token)
		piloto_nombre = data.get("name", piloto_nombre)
		es_admin = bool(data.get("admin", false))
		autenticado = true
		_expulsado = false
		emit_signal("auth_success", piloto_nombre, piloto_token)
		send_prospeccion_estado()
		send_idioma()
		print("[NetworkManager] ¡Autenticación exitosa como: ", piloto_nombre, "!")
	elif msg_type == "s_cajas":
		cajas.clear()
		for c in data.get("cajas", []):
			if c is Dictionary:
				cajas[str(c.get("id", ""))] = c
		emit_signal("cajas_cambiaron", {})
	elif msg_type == "s_caja_cambio":
		var c: Dictionary = data.get("caja", {})
		var id := str(c.get("id", ""))
		if id != "":
			var u: Dictionary = c.get("ubicacion", {})
			var t := str(u.get("tipo", ""))
			if t == "entregada" or t == "perdida" or t == "vendida" or t == "casa":
				cajas.erase(id)
			else:
				cajas[id] = c
			emit_signal("cajas_cambiaron", c)
	elif msg_type == "s_refineria":
		refineria = data
		refineria_t = Time.get_ticks_msec() / 1000.0
		emit_signal("refineria_cambio", data)
	elif msg_type == "s_casa_cajas":
		# La copia que dibuja el almacen de la casa (PlanetHousing) y que mira la [E] de CargaAPie.
		if data.get("cajas") is Array:
			cajas_casa = data["cajas"]
		emit_signal("casa_cajas", data)
	elif msg_type == "s_caja_result":
		# "Tienes que ir a pie" yendo a pie: se resincroniza y se repite una
		# vez, sin enseñar el error (si vuelve a fallar, ya si se enseña).
		if not bool(data.get("ok", false)) and str(data.get("motivo", "")) == "no_a_pie" \
				and not _caja_reintentada and not _ultima_caja.is_empty() \
				and not get_signal_connection_list("a_pie_perdido").is_empty():
			_caja_reintentada = true
			print("[NetworkManager] el servidor no me tenia a pie: se lo vuelvo a decir y repito ", _ultima_caja.get("type", ""))
			emit_signal("a_pie_perdido")
			return
		var cr = data.get("caja", null)
		if cr is Dictionary and str(cr.get("id", "")) != "":
			cajas[str(cr["id"])] = cr
		emit_signal("caja_result", data)
	elif msg_type == "s_mapa_galaxia":
		emit_signal("mapa_galaxia", data)
	elif msg_type == "s_salto":
		emit_signal("salto", data)
	elif msg_type == "s_contratos":
		emit_signal("contratos_recibidos", data)
	elif msg_type == "s_mis_contratos":
		mis_contratos = data.get("activos", [])
		mis_recibos = data.get("recibos", [])
		reputacion = data.get("reputacion", {})
		equipo_carga = data.get("equipo", {})
		licencias_disponibles = data.get("licencias", [])
		empresa = data.get("empresa", null)
		empresa_costes = data.get("empresaCostes", {})
		emit_signal("mis_contratos_cambiaron")
	elif msg_type == "s_contrato_evento":
		emit_signal("contrato_evento", data)
	elif msg_type == "s_contrato_result":
		emit_signal("contrato_result", data)
	elif msg_type == "s_viajeros":
		viajeros_activos = data.get("activos", [])
		viajeros_recibos = data.get("recibos", [])
		viajeros_plazas = int(data.get("plazas", 0))
		viajeros_ocupadas = int(data.get("ocupadas", 0))
		viajeros_asientos = data.get("asientos", [])
		viajeros_piezas = data.get("piezas", [])
		emit_signal("viajeros_cambiaron")
		if data.has("ofertas"):
			emit_signal("viajeros_tablon", data)
	elif msg_type == "s_viajeros_evento":
		for e in data.get("eventos", []):
			if e is Dictionary:
				emit_signal("viajeros_evento", e)
	elif msg_type == "s_viajeros_result":
		emit_signal("viajeros_result", data)
	elif msg_type == "s_viajeros_cabina":
		viajeros_cabina = data
		viajeros_cabina["t"] = Time.get_ticks_msec()
	elif msg_type == "s_transpaleta":
		con_transpaleta = bool(data.get("on", false))
		emit_signal("transpaleta_cambio", data)
	elif msg_type == "s_rutas":
		emit_signal("rutas_recibidas", data)
	elif msg_type == "s_carga_golpe":
		emit_signal("carga_golpe", data)
	elif msg_type == "s_auth_failed":
		var reason = data.get("reason", "Error de autenticación")
		emit_signal("auth_failed", reason)
		print("[NetworkManager] Autenticación rechazada: ", reason)
	elif msg_type == "s_init":
		local_player_id = data.get("playerId", "")
		planet_cities = data.get("planetCities", {})
		puestos_modelos = data.get("puestosModelos", puestos_modelos)
		bodegas = data.get("bodegas", bodegas)
		current_system_id = data.get("systemId", "G0_0")
		current_system_name = data.get("systemName", "")
		print("[NetworkManager] Jugador asignado ID: ", local_player_id, " en ", current_system_name)
		emit_signal("player_initialized", local_player_id, data.get("ship", {}))
		# Lo que ya estaba pasando cuando entramos. Se emite como noticia
		# normal: para el jugador es lo mismo, y asi no hay dos caminos
		# distintos para enseñar lo mismo.
		eventos_activos.clear()
		for n in data.get("noticias", []):
			if n is Dictionary:
				_anota_evento(n)
				# Marcado: lo que ya estaba pasando al entrar no es ultima
				# hora, y la radio no lo va a locutar ahora mismo.
				n["al_entrar"] = true
				emit_signal("noticia", str(n.get("texto", "")), n)
		if data.get("radio") is Dictionary:
			emit_signal("radio_cambio", data["radio"])
		Ajustes.pon(data.get("ajustes", null))
	elif msg_type == "s_ajustes":
		# El admin ha cambiado algo en el mando (server/ajustes.js).
		Ajustes.pon(data.get("valores", null))
	elif msg_type == "s_noticia":
		_anota_evento(data)
		emit_signal("noticia", str(data.get("texto", "")), data)
	elif msg_type == "s_radio":
		emit_signal("radio_cambio", data)
	elif msg_type == "s_radio_dedicatoria":
		emit_signal("radio_dedicatoria", data)
	elif msg_type == "s_chat":
		emit_signal("chat", data)
	elif msg_type == "s_chat_historial":
		emit_signal("chat_historial", data)
	elif msg_type == "s_chat_error":
		emit_signal("chat_error", str(data.get("motivo", "")))
	elif msg_type == "s_chat_ignorados":
		emit_signal("chat_ignorados", data.get("lista", []))
	elif msg_type == "s_expulsado":
		_expulsado = true
		emit_signal("expulsado", str(data.get("motivo", "")))
	elif msg_type == "s_grupo":
		emit_signal("grupo", data.get("grupo"))
	elif msg_type == "s_grupo_invitacion":
		emit_signal("grupo_invitacion", data)
	elif msg_type == "s_ficha":
		emit_signal("ficha_piloto", data)
	elif msg_type == "s_amigos":
		emit_signal("amigos", data)
	elif msg_type == "s_social_aviso":
		emit_signal("social_aviso", str(data.get("texto", "")))
	elif msg_type in ["s_trade", "s_trade_propuesta", "s_trade_fin", "s_trade_aviso", "s_trade_cartera",
			"s_caja_ofrecida", "s_caja_traspaso", "s_bodega_permiso", "s_encargos"]:
		emit_signal("comercio", data)
	elif msg_type in ["s_lotes", "s_taller", "s_taller_aviso", "s_gremio", "s_mercado", "s_lote_aviso"]:
		if data.has("credits"):
			creditos_industria = int(data.get("credits", 0))
		emit_signal("industria", data)
	elif msg_type in ["s_contenedores", "s_contenedor", "s_contenedor_result", "s_contenedor_aviso",
			"s_escoltas", "s_escolta", "s_escolta_result", "s_escolta_aviso"]:
		emit_signal("misiones", data)
	elif msg_type == "s_ia":
		emit_signal("ia_nave", data)
	elif msg_type in ["s_novato", "s_novato_busca", "s_novato_gracias"]:
		if data.get("estado") is Dictionary:
			novato_estado = data["estado"]
		emit_signal("novato", data)
	elif msg_type == "s_torre":
		emit_signal("torre", data)
	elif msg_type == "s_torre_estado":
		if data.get("estado") is Dictionary:
			emit_signal("torre_estado", data["estado"])
	elif msg_type == "s_eventos":
		# La lista COMPLETA de lo que sigue abierto, con lo que le queda a
		# cada veta. Reemplaza y no fusiona: asi un evento que se agoto
		# antes de plazo -porque la flota se llevo el mineral- desaparece de
		# la lista sin que haya que avisar de nada, y cualquier desajuste se
		# arregla con el siguiente mensaje.
		var frescos: Array = []
		for e in data.get("eventos", []):
			if e is Dictionary and _se_puede_ir(e):
				frescos.append(e)
		eventos_activos = frescos
		var galaxia: Array = []
		for e2 in data.get("todos", []):
			if e2 is Dictionary and _se_puede_ir(e2):
				galaxia.append(e2)
		eventos_galaxia = galaxia
	elif msg_type == "s_hangar_result":
		emit_signal("hangar_result", data)
	elif msg_type == "s_land_denied":
		emit_signal("aterrizaje_denegado", data)
	elif msg_type == "s_entra_interior_result":
		emit_signal("entra_interior_result", data)
	elif msg_type == "s_estacion":
		emit_signal("estacion_entrada", data)
	elif msg_type == "s_estacion_estado":
		emit_signal("estacion_estado", data)
	elif msg_type == "s_estacion_caja":
		emit_signal("estacion_caja", data)
	elif msg_type == "s_estacion_denegada":
		emit_signal("estacion_denegada", data)
	elif msg_type == "s_estacion_caja_denegada":
		emit_signal("estacion_caja_denegada", data)
	elif msg_type == "s_estacion_fuera":
		emit_signal("estacion_fuera", data)
	elif msg_type == "s_inventario":
		inventario = data.get("inv", inventario)
		if data.has("catalogo"):
			catalogo_objetos = data["catalogo"]
		emit_signal("inventario_cambio")
	elif msg_type == "s_inv_venta":
		emit_signal("inventario_venta", data)
	elif msg_type == "s_armeria":
		emit_signal("armeria", data)
	elif msg_type == "s_chatarrero":
		emit_signal("chatarrero", data)
	elif msg_type == "s_mano_estado":
		emit_signal("mano_estado", data)
	elif msg_type == "s_mano_disparo":
		emit_signal("mano_disparo", data)
	elif msg_type == "s_npc_grito":
		emit_signal("npc_grito", data)
	elif msg_type == "s_latido":
		# Suavizado: un pico de red no mueve de golpe lo que se rebobina.
		var rtt := float(Time.get_ticks_msec() - int(data.get("t", 0)))
		if rtt >= 0.0 and rtt < 3000.0:
			latencia_ms = lerpf(latencia_ms, rtt, 0.3)
	elif msg_type == "s_pie_salud":
		emit_signal("pie_salud", data)
	elif msg_type == "s_pie_muerto":
		emit_signal("pie_muerto", data)
	elif msg_type == "s_estacion_bolsas":
		emit_signal("estacion_bolsas", data)
	elif msg_type == "s_bolsa":
		emit_signal("bolsa_abierta", data)
	elif msg_type == "s_enemigo_cae":
		emit_signal("enemigo_cae", data)
	elif msg_type == "s_estacion_puerta":
		emit_signal("estacion_puerta", data)
	elif msg_type == "s_estacion_peligro":
		emit_signal("estacion_peligro", data)
	elif msg_type == "s_estacion_aviso":
		emit_signal("estacion_aviso", data)
	elif msg_type == "s_sale_interior":
		emit_signal("sale_interior", data)
	elif msg_type == "s_sale_interior_result":
		emit_signal("sale_interior_result", data)
	elif msg_type == "s_system_changed":
		planet_cities = data.get("planetCities", {})
		current_system_id = data.get("systemId", "G0_0")
		current_system_name = data.get("systemName", "")
		print("[NetworkManager] ¡SALTO COMPLETADO A: ", current_system_name, "!")
		emit_signal("system_changed", current_system_id, current_system_name)
	elif msg_type == "s_housing_list":
		# Llega justo tras el login: s_init se manda ANTES de autenticar,
		# asi que ninguna casa pudo marcarse "mia" ahi, y si el sistema es
		# el mismo de antes s_system_changed tampoco se dispara. Sin esto
		# un piloto que reconecta no reconoce su propia casa.
		# Al cliente con diferencias (c_auth con delta: 1) le llegan solo las
		# casas de cada planeta: lo demas ya vino en s_init (~900 KB menos).
		if data.has("casas"):
			var casas: Dictionary = data["casas"]
			for pid in casas:
				if planet_cities.has(pid) and planet_cities[pid] is Dictionary:
					planet_cities[pid]["houses"] = casas[pid]
		else:
			planet_cities = data.get("planetCities", planet_cities)
	elif msg_type == "s_housing_added":
		var pid := str(data.get("planetId", ""))
		var casa: Dictionary = data.get("casa", {})
		if pid != "" and planet_cities.has(pid) and planet_cities[pid] is Dictionary:
			var lista: Array = planet_cities[pid].get("houses", [])
			lista.append(casa)
			planet_cities[pid]["houses"] = lista
		emit_signal("housing_added", pid, casa)
	elif msg_type == "s_housing_removed":
		var cid := str(data.get("casaId", ""))
		# Se busca en todos los planetas: el servidor dice donde estaba, pero la copia local manda.
		for pid_r in planet_cities:
			var item_r = planet_cities[pid_r]
			if item_r is Dictionary:
				item_r["houses"] = (item_r.get("houses", []) as Array).filter(
					func(h): return not (h is Dictionary and str(h.get("id", "")) == cid))
		emit_signal("housing_removed", str(data.get("planetId", "")), cid)
	elif msg_type == "s_housing_style":
		# El estilo es publico: se pone al dia en la copia local de esa casa. Las casas dibujadas
		# lo notan al sincronizarse y se rehacen.
		var c := casa_por_id(str(data.get("casaId", "")))
		if not c.is_empty():
			c["estilo"] = str(data.get("estilo", "basica"))
	elif msg_type == "s_metro_tren" or msg_type == "s_metro_estado":
		if data.has("ahora"):
			reloj_servidor_ms = float(data["ahora"]) - Time.get_unix_time_from_system() * 1000.0
		emit_signal("metro_tren" if msg_type == "s_metro_tren" else "metro_estado", data)
	elif msg_type == "s_metro_result":
		emit_signal("metro_result", data)
	elif msg_type == "s_housing_style_result":
		emit_signal("housing_style_result", data)
	elif msg_type == "s_ropa_catalogo":
		ropa_catalogo = data.get("catalogo", {})
		ropa_cambio.emit()
	elif msg_type == "s_ropa_inventario":
		ropa_inventario = data.get("inventario", [])
		ropa_todo = bool(data.get("todo", false))
		var del_servidor := str(data.get("look", ""))
		if del_servidor != "" and del_servidor != look:
			look = del_servidor
			_guarda_personaje()
			look_cambiado.emit(look)
		ropa_cambio.emit()
	elif msg_type == "s_look_result":
		if bool(data.get("ok", false)):
			look = str(data.get("look", look))
			_guarda_personaje()
		look_result.emit(data)
	elif msg_type == "s_ropa_compra_result":
		ropa_compra_result.emit(data)
	elif msg_type == "s_pintura_catalogo":
		var cat = data.get("libreas", {})
		PinturaNave.catalogo = cat if cat is Dictionary else {}
		pinturas_catalogo.emit()
	elif msg_type == "s_pintura_inventario":
		pinturas_inventario = data.get("inventario", [])
		pinturas_todo = bool(data.get("todo", false))
		pintura_puesta = str(data.get("puesta", ""))
		pinturas_cambio.emit()
	elif msg_type == "s_pintura_result":
		if data.has("inventario"):
			pinturas_inventario = data.get("inventario", [])
		if data.has("puesta"):
			pintura_puesta = str(data.get("puesta", ""))
		pintura_result.emit(data)
		pinturas_cambio.emit()
	elif msg_type == "s_editor_marco":
		editor_marco.emit(data)
	elif msg_type == "s_editor_cambio":
		# Los diseños viven aqui: los cambios de la biblioteca se aplican antes de avisar.
		for c in data.get("cambios", []):
			if c is Dictionary and str(c.get("coleccion", "")) == "disenos":
				if c.get("valor") == null:
					editor_disenos.erase(str(c.get("clave", "")))
				else:
					editor_disenos[str(c.get("clave", ""))] = c["valor"]
				editor_disenos_cambio.emit()
		editor_cambio.emit(data)
	elif msg_type == "s_editor_result":
		if str(data.get("motivo", "")) == "no_eres_admin":
			es_admin = false
		editor_result.emit(data)
	elif msg_type == "s_editor_admin":
		es_admin = bool(data.get("admin", false))
		editor_admin.emit(es_admin)
	elif msg_type == "s_editor_puntos":
		editor_puntos.emit(data)
	elif msg_type == "s_editor_disenos":
		editor_disenos = data.get("disenos", {}) if data.get("disenos") is Dictionary else {}
		editor_disenos_cambio.emit()
	elif msg_type == "s_deco_catalog":
		deco_catalogo.clear()
		deco_lista = []
		for e in data.get("objetos", []):
			if e is Dictionary and e.has("id"):
				deco_catalogo[str(e["id"])] = e
				deco_lista.append(e)
		emit_signal("deco_catalogo_recibido")
	elif msg_type == "s_deco_cambio":
		_aplica_cambio_deco(data)
	elif msg_type == "s_rodaje":
		rodaje_esperando = false
		emit_signal("rodaje_respuesta", data)
	elif msg_type == "s_obra_catalog":
		obra_datos = data
		obra_catalogo.clear()
		for e in data.get("piezas", []):
			if e is Dictionary and e.has("id"):
				obra_catalogo[str(e["id"])] = e
		emit_signal("obra_catalogo_recibido")
	elif msg_type == "s_obra_cambio":
		_aplica_cambio_obra(data)
	elif msg_type == "s_obra_result":
		# El almacen de la propia casa viene al dia en la respuesta.
		if data.get("almacen") is Dictionary:
			for pid in planet_cities:
				for h in (planet_cities[pid] as Dictionary).get("houses", []):
					if bool(h.get("mio", false)):
						h["almacen"] = data["almacen"]
		if data.get("pieza") is Dictionary:
			_aplica_cambio_obra({"planetId": "", "casaId": obra_casa_id, "op": str(data.get("op", "")), "pieza": data["pieza"]})
		emit_signal("obra_result", data)
	elif msg_type == "s_obra_llaves":
		for pid in planet_cities:
			for h in (planet_cities[pid] as Dictionary).get("houses", []):
				if bool(h.get("mio", false)) and data.get("llaves") is Array:
					h["llaves"] = data["llaves"]
		emit_signal("obra_llaves", data)
	elif msg_type == "s_obra_llave_recibida":
		var cl := casa_por_id(str(data.get("casaId", "")))
		if not cl.is_empty():
			cl["llave"] = true
		emit_signal("obra_llave_recibida", data)
	elif msg_type == "s_deco_result":
		# Igual que con las cajas: "tienes que estar a pie" yendo a pie es que el servidor perdio el desembarco
		# (reconexion, reinicio...). Se le vuelve a decir y se repite UNA vez, sin enseñar el error.
		if not bool(data.get("ok", false)) and str(data.get("motivo", "")) == "no_estas_a_pie" 				and not _deco_reintentada and not _ultima_deco.is_empty() 				and not get_signal_connection_list("a_pie_perdido").is_empty():
			_deco_reintentada = true
			print("[NetworkManager] el servidor no me tenia a pie: se lo vuelvo a decir y repito ", _ultima_deco.get("type", ""))
			emit_signal("a_pie_perdido")
			var repetir := _ultima_deco
			get_tree().create_timer(0.25).timeout.connect(func(): send_json(repetir))
			return
		_aplica_inventario_deco(data)
		emit_signal("deco_result", data)
	elif msg_type == "s_deco_inventory":
		_aplica_inventario_deco(data)
	elif msg_type == "s_deco_buy_result":
		_aplica_inventario_deco(data)
		emit_signal("deco_buy_result", data)
	elif msg_type == "s_ifcs_perfil":
		var pf = data.get("perfil", {})
		emit_signal("ifcs_perfil_recibido", str(data.get("shipModel", "")), pf if pf is Dictionary else {})
	elif msg_type == "s_deco_nave":
		var objs = data.get("objetos", [])
		emit_signal("deco_nave_lista", str(data.get("shipId", "")), objs if objs is Array else [])
	elif msg_type == "s_deco_nave_cambio":
		var o = data.get("obj", {})
		emit_signal("deco_nave_cambio", str(data.get("shipId", "")), str(data.get("op", "")), o if o is Dictionary else {})
	elif msg_type == "s_deco_nave_result":
		_aplica_inventario_deco(data)
		emit_signal("deco_nave_result", data)
	elif msg_type == "s_home_respawn":
		if bool(data.get("ok", false)):
			for pid in planet_cities:
				for h in (planet_cities[pid] as Dictionary).get("houses", []):
					if bool(h.get("mio", false)):
						h["reaparecer"] = bool(data.get("valor", false))
		emit_signal("home_respawn", data)
	elif msg_type == "s_home_result":
		# El almacen viaja con la casa, pero solo la tuya lo trae: se pone al dia
		# aqui para que quien lo mire vea siempre lo ultimo que dijo el servidor.
		for pid in planet_cities:
			for h in (planet_cities[pid] as Dictionary).get("houses", []):
				if bool(h.get("mio", false)):
					h["almacen"] = data.get("almacen", {})
		emit_signal("home_result", data)
	elif msg_type == "s_housing_preview":
		if data.has("estilos") and data["estilos"] is Array:
			estilos_casa = data["estilos"]
		emit_signal("housing_preview", data)
	elif msg_type == "s_housing_result":
		emit_signal("housing_result", data)
	elif msg_type == "s_mining_pulse":
		emit_signal("mining_pulse",
			data.get("minerId", ""),
			data.get("asteroidId", ""),
			data.get("oreType", ""),
			int(data.get("extracted", 0)),
			int(data.get("remainingOre", 0)),
			int(data.get("cargoUsed", 0)),
			int(data.get("cargoCapacity", 500))
		)
	elif msg_type == "s_planet_mining_pulse":
		# Entero, para quien quiera mas que la señal: el yacimiento, su
		# riqueza y lo que le queda (server/yacimientos.js).
		ultimo_pulso_planeta = data
		emit_signal("planet_mining_pulse",
			data.get("minerId", ""),
			data.get("planetId", ""),
			data.get("biome", ""),
			data.get("oreType", ""),
			int(data.get("extracted", 0)),
			int(data.get("cargoUsed", 0)),
			int(data.get("cargoCapacity", 500))
		)
	elif msg_type == "s_trade_result":
		# Una mejora puede cambiar lo que aguanta la bodega.
		if data.get("equipo") is Dictionary:
			equipo_carga = data["equipo"]
		emit_signal("trade_result", data)
	elif msg_type == "s_you_died":
		emit_signal("you_died", data)
	elif msg_type == "s_respawn":
		emit_signal("respawned", data)
	elif msg_type == "s_yacimientos":
		# Un yacimiento se agoto o nacio otro (server/yacimientos.js): la
		# lista nueva sustituye a la del planeta.
		var pid_y := str(data.get("planetId", ""))
		if planet_cities.has(pid_y) and planet_cities[pid_y] is Dictionary:
			planet_cities[pid_y]["deposits"] = data.get("deposits", [])
		emit_signal("yacimientos_cambiados", pid_y)
	elif msg_type == "s_bases":
		# Las bases del desierto de un planeta (server/bases_mundo.js): la
		# lista nueva sustituye a la de antes (una se mudo o nacio otra).
		var pid_b := str(data.get("planetId", ""))
		if planet_cities.has(pid_b) and planet_cities[pid_b] is Dictionary:
			planet_cities[pid_b]["bases"] = data.get("bases", [])
		emit_signal("bases_cambiadas", pid_b)
	elif msg_type == "s_base_aviso":
		emit_signal("base_aviso", data)
	elif msg_type == "s_base_zona":
		emit_signal("base_zona", data)
	elif msg_type == "s_base_estado":
		emit_signal("base_estado", data)
	elif msg_type == "s_base_cae":
		emit_signal("base_cae", data)
	elif msg_type == "s_base_bolsas":
		emit_signal("base_bolsas", data)
	elif msg_type == "s_base_alarma":
		emit_signal("base_alarma", data)
	elif msg_type == "s_base_limpia":
		emit_signal("base_limpia", data)
	elif msg_type == "s_base_noticia":
		emit_signal("base_noticia", data)
	elif msg_type == "s_cueva_estado":
		emit_signal("cueva_estado", data)
	elif msg_type == "s_cueva_piedra":
		emit_signal("cueva_piedra", data)
	elif msg_type == "s_cueva_impacto":
		emit_signal("cueva_impacto", data)
	elif msg_type == "s_cueva_suceso":
		emit_signal("cueva_suceso", data)
	elif msg_type == "s_cueva_cofre":
		emit_signal("cueva_cofre", data)
	elif msg_type == "s_carrera_estado":
		emit_signal("carrera_estado", data)
	elif msg_type == "s_carrera":
		emit_signal("carrera", data)
	elif msg_type == "s_carrera_evento":
		emit_signal("carrera_evento", data)
	elif msg_type == "s_carrera_fin":
		emit_signal("carrera_fin", data)
	elif msg_type == "s_cantina":
		emit_signal("cantina", data)
	elif msg_type == "s_cantina_premio":
		emit_signal("cantina_premio", data)
	elif msg_type == "s_ruleta":
		emit_signal("ruleta", data)
	elif msg_type == "s_ruleta_resultado":
		emit_signal("ruleta_resultado", data)
	elif msg_type == "s_ruleta_respuesta":
		emit_signal("ruleta_respuesta", data)
	elif msg_type == "s_tragaperras_info":
		emit_signal("tragaperras_info", data)
	elif msg_type == "s_tragaperras_resultado":
		emit_signal("tragaperras_resultado", data)
	elif msg_type == "s_tragaperras_respuesta":
		emit_signal("tragaperras_respuesta", data)
	elif msg_type == "s_tragaperras_vista":
		emit_signal("tragaperras_vista", data)
	elif msg_type == "s_cardumenes":
		# Los bancos de peces, cada pocos segundos, ya movidos.
		var pid_c := str(data.get("planetId", ""))
		if planet_cities.has(pid_c) and planet_cities[pid_c] is Dictionary:
			planet_cities[pid_c]["cardumenes"] = data.get("bancos", [])
			cardumenes_ms[pid_c] = Time.get_ticks_msec()
	elif msg_type == "s_pesca_pulso":
		emit_signal("pesca_pulso", data)
	elif msg_type == "s_salvamento":
		salvamento = data.get("incidentes", [])
	elif msg_type == "s_salvamento_noticia":
		emit_signal("salvamento_noticia", str(data.get("texto", "")))
	elif msg_type == "s_salvamento_resultado":
		emit_signal("salvamento_resultado", data)
	elif msg_type == "s_salvamento_pago":
		emit_signal("salvamento_pago", data)
	elif msg_type == "s_hitos":
		emit_signal("hitos", data)
	elif msg_type == "s_caminos":
		emit_signal("caminos", data)
	elif msg_type == "s_hito":
		emit_signal("hito_resultado", data)
	elif msg_type == "s_prospeccion":
		if data.get("sondeos") is Dictionary:
			sondeos = data["sondeos"]
		if data.get("carga") is Dictionary:
			speeder_carga = data["carga"]
		speeder_carga_total = int(data.get("cargaTotal", speeder_carga_total))
		speeder_carga_max = int(data.get("cargaMax", speeder_carga_max))
		emit_signal("prospeccion", data)
	elif msg_type == "s_bounty":
		emit_signal("bounty_received", int(data.get("creditos", 0)), str(data.get("de", "")))
	elif msg_type == "s_criminal":
		emit_signal("criminal_flagged", str(data.get("sistema", "")),
			int(data.get("hasta", 0)), str(data.get("texto", "")))
	elif msg_type == "s_weapon_fired":
		emit_signal("weapon_fired", 
			data.get("attackerId", ""), 
			data.get("targetId", ""), 
			float(data.get("damage", 0.0)), 
			float(data.get("targetShield", 0.0)),
			float(data.get("targetArmor", 0.0)),
			float(data.get("targetHull", 0.0))
		)
	elif msg_type == "s_ship_destroyed":
		emit_signal("ship_destroyed", data.get("shipId", ""), data.get("killerId", ""))
	elif msg_type == "s_missile_launched":
		emit_signal("missile_launched", data)
	elif msg_type == "s_missile_hit":
		emit_signal("missile_hit", data)
	elif msg_type == "s_missile_lost":
		emit_signal("missile_lost", data)
	elif msg_type == "s_disparo":
		emit_signal("disparo", data)
	elif msg_type == "s_disparo_impacto":
		emit_signal("disparo_impacto", data)
	elif msg_type == "s_disparo_rechazado":
		emit_signal("disparo_rechazado", int(data.get("cseq", 0)), str(data.get("motivo", "")))
	elif msg_type == "s_missile_denied":
		emit_signal("missile_denied", str(data.get("motivo", "")))
	elif msg_type == "s_sistemas":
		emit_signal("sistemas", data)
	elif msg_type == "s_sistema_averia":
		emit_signal("sistema_averia", data)
	elif msg_type == "s_sistemas_niega":
		emit_signal("sistemas_niega", str(data.get("que", "")))
	elif msg_type == "s_sistema_reparando":
		emit_signal("sistema_reparando", data)
	elif msg_type == "s_sistema_reparado":
		emit_signal("sistema_reparado", data)
	elif msg_type == "s_mining_halted":
		emit_signal("mining_halted", str(data.get("motivo", "")))
	elif msg_type == "s_formacion":
		emit_signal("formacion", data)

## El idioma del piloto: la IA de a bordo y la torre le hablan en el suyo.
func send_idioma(_codigo := "") -> void:
	if autenticado:
		send_json({"type": "c_idioma", "codigo": Idioma.actual})


func send_json(dict_data: Dictionary) -> void:
	if is_connected_to_host:
		var json_str = JSON.stringify(dict_data)
		socket.send_text(json_str)

func send_navigate_to(target_pos: Vector3) -> void:
	send_json({
		"type": "c_navigate",
		"targetX": target_pos.x,
		"targetY": target_pos.y,
		"targetZ": target_pos.z
	})

func send_approach(target_id: String) -> void:
	send_json({
		"type": "c_approach",
		"targetId": target_id
	})

# Ponerse al costado de otra nave, a `distance` metros, e imitarla.
func send_formacion(target_id: String, distance: float = 40.0) -> void:
	send_json({
		"type": "c_formacion",
		"targetId": target_id,
		"distance": distance
	})

# Encender o apagar los motores. Apagar solo vale posado; el servidor lo
# vuelve a comprobar.
func send_engines(encendidos: bool) -> void:
	send_json({"type": "c_engines", "on": encendidos})


func send_faro(encendido: bool) -> void:
	send_json({"type": "c_faro", "on": encendido})


# --- Estaciones abandonadas e inventario ---
# La mochila tal como la dijo el servidor la ultima vez; nunca se toca aqui.
var inventario: Dictionary = {}
var catalogo_objetos: Dictionary = {}

func send_estacion_entra(ev_id: String) -> void:
	send_json({"type": "c_estacion_entra", "evId": ev_id})

func send_estacion_sale() -> void:
	send_json({"type": "c_estacion_sale"})

func send_estacion_caja(caja_id: String) -> void:
	send_json({"type": "c_estacion_caja", "cajaId": caja_id})

func send_estacion_puerta(puerta_id: String) -> void:
	send_json({"type": "c_estacion_puerta", "id": puerta_id})

func pide_inventario() -> void:
	send_json({"type": "c_inventario"})

func pide_armeria() -> void:
	send_json({"type": "c_armeria"})

func send_armeria_compra(id: String, veces: int = 1) -> void:
	send_json({"type": "c_armeria_compra", "id": id, "veces": veces})

func pide_chatarrero() -> void:
	send_json({"type": "c_chatarrero"})

func send_chatarrero_compra(id: String, veces: int = 1) -> void:
	send_json({"type": "c_chatarrero_compra", "id": id, "veces": veces})

func send_chatarrero_vende(hueco: int, n: int) -> void:
	send_json({"type": "c_chatarrero_vende", "hueco": hueco, "n": n})

func send_inv_mueve(de: int, a: int) -> void:
	send_json({"type": "c_inv_mueve", "de": de, "a": a})

func send_inv_tira(hueco: int) -> void:
	send_json({"type": "c_inv_tira", "hueco": hueco})

func send_inv_equipa(hueco: int) -> void:
	send_json({"type": "c_inv_equipa", "hueco": hueco})

func send_inv_vende(hueco: int) -> void:
	send_json({"type": "c_inv_vende", "hueco": hueco})

func send_inv_usa(hueco: int) -> void:
	send_json({"type": "c_inv_usa", "hueco": hueco})

# `o` y `d` en coordenadas de la estacion (o de la base, fuera): desde los ojos,
# hacia donde se mira. `apunta`: con la mira (el rifle de precision casi no
# dispersa asi; desde la cadera, mucho).
## Un disparo a pie: origen y direccion SIN dispersion (la pone el servidor
## con la semilla del tiro, `extra.n`), mas como se dispara (`extra`: n, lag
## en ms, mueve 0..1, salto). Ver server/armas_mano.js, tiroPiloto.
func send_mano_dispara(o: Vector3, d: Vector3, apunta: bool = false, extra: Dictionary = {}) -> void:
	var m := {"type": "c_mano_dispara", "ox": o.x, "oy": o.y, "oz": o.z, "dx": d.x, "dy": d.y, "dz": d.z, "apunta": apunta}
	m.merge(extra)
	send_json(m)

## El interior de una base del desierto, desde su compuerta (server/juego/bases.js).
func send_base_entra(base_id: String) -> void:
	send_json({"type": "c_base_entra", "baseId": base_id})


## Abre el cofre de la guarida de la cueva en la que se está (server/juego/cuevas.js).
func abre_cofre_cueva() -> void:
	send_json({"type": "c_cueva_cofre"})

func send_mano_recarga() -> void:
	send_json({"type": "c_mano_recarga"})

func send_estacion_bolsa(bolsa_id: String) -> void:
	send_json({"type": "c_estacion_bolsa", "bolsaId": bolsa_id})

## Revisar una bolsa del suelo y pasar cosas de una en una (BolsaPanel).
func send_bolsa_mira(bolsa_id: String) -> void:
	send_json({"type": "c_bolsa_mira", "bolsaId": bolsa_id})

func send_bolsa_toma(bolsa_id: String, idx: int) -> void:
	send_json({"type": "c_bolsa_toma", "bolsaId": bolsa_id, "idx": idx})

func send_bolsa_deja(bolsa_id: String, hueco: int) -> void:
	send_json({"type": "c_bolsa_deja", "bolsaId": bolsa_id, "hueco": hueco})


func send_stop() -> void:
	send_json({"type": "c_stop"})

func send_lock_target(target_id: String) -> void:
	send_json({
		"type": "c_lock_target",
		"targetId": target_id
	})

func send_unlock_target() -> void:
	send_json({"type": "c_unlock_target"})

func send_toggle_weapon() -> void:
	send_json({"type": "c_fire_weapon"})

# El seguro de las armas: sin `on`, alterna.
func send_armamento() -> void:
	send_json({"type": "c_armamento"})

func send_fire_missile() -> void:
	send_json({"type": "c_fire_missile"})

# Un disparo de los cañones: desde donde, hacia donde (ya con la asistencia
# de punteria), que instante del servidor se estaba viendo y su numero, que
# vuelve en el eco para reconocerlo.
func send_disparo(o: Vector3, d: Vector3, tv: float, cseq: int) -> void:
	send_json({"type": "c_disparo", "ox": o.x, "oy": o.y, "oz": o.z,
		"dx": d.x, "dy": d.y, "dz": d.z, "tv": tv, "cseq": cseq})

func send_mine_asteroid(target_id: String) -> void:
	send_json({
		"type": "c_mine_asteroid",
		"targetId": target_id
	})

# Piloto a pie visible para otros jugadores: bajar/subir avisan una vez,
# y mientras se camina se manda la pose periodicamente. `pos` ya viene
# en coordenadas de mundo (igual que la posicion de la nave) -HangarCiudad
# no tiene transform propia, es geometria construida directamente ahi-.
func send_disembark(pos: Vector3, mirando: Vector3, arriba: Vector3, escala: float = 1.0) -> void:
	send_json({
		"type": "c_disembark",
		"x": pos.x, "y": pos.y, "z": pos.z,
		"headingX": mirando.x, "headingY": mirando.y, "headingZ": mirando.z,
		"upX": arriba.x, "upY": arriba.y, "upZ": arriba.z,
		# Cuanto mide este piloto en el mundo. No es lo mismo el hangar de
		# una ciudad -que va a escala propia- que la superficie: quien
		# baja es el unico que sabe con que controlador camina.
		"escala": escala,
		"atuendo": atuendo,
		"look": look,
	})

# Vestirse prenda a prenda. Se aplica ya (el probador y la vista en tercera
# persona lo enseñan al momento) y el servidor lo confirma o lo deshace.
func send_look(nuevo: String) -> void:
	look = nuevo
	_guarda_personaje()
	send_json({"type": "c_look", "look": nuevo})
	look_cambiado.emit(nuevo)


# ---- editor de mapa ----

func send_editor_pide(tipo: String, ref: String) -> void:
	send_json({"type": "c_editor_pide", "marco": {"tipo": tipo, "ref": ref}})


# Una operacion (crea, edita, borra, fija, restaura_fija, diseno_guarda, diseno_borra). Devuelve el
# numero de pedido, que vuelve en s_editor_result para saber a que contesta.
func send_editor_op(datos: Dictionary) -> int:
	_editor_pedido += 1
	var m := datos.duplicate(true)
	m["type"] = "c_editor_op"
	m["pedido"] = _editor_pedido
	send_json(m)
	return _editor_pedido


func send_editor(orden: String, extra: Dictionary = {}) -> void:
	var m := extra.duplicate(true)
	m["type"] = "c_editor_" + orden
	send_json(m)


# Comprar una prenda (id) o un conjunto entero (conjunto).
func send_ropa_compra(id: String, conjunto: String = "") -> void:
	send_json({"type": "c_ropa_compra", "id": id, "conjunto": conjunto})


# Libreas: comprar una (en un astillero) y ponerse una de las tuyas ("" = de serie).
func send_pintura_compra(id: String) -> void:
	send_json({"type": "c_pintura_compra", "id": id})


func send_pintura_pon(id: String) -> void:
	send_json({"type": "c_pintura_pon", "id": id})


func tiene_pintura(id: String) -> bool:
	return id == "" or pinturas_todo or pinturas_inventario.has(id)


func tiene_prenda(id: String) -> bool:
	return ropa_todo or ropa_inventario.has(id)


func _guarda_personaje() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("personaje", "atuendo", atuendo)
	cfg.set_value("personaje", "look", look)
	cfg.save(ARCHIVO_PERSONAJE)


func send_atuendo(nombre: String) -> void:
	atuendo = nombre
	var cfg := ConfigFile.new()
	cfg.set_value("personaje", "atuendo", nombre)
	cfg.save(ARCHIVO_PERSONAJE)
	send_json({"type": "c_atuendo", "atuendo": nombre})
	atuendo_cambiado.emit(nombre)

func send_board() -> void:
	send_json({"type": "c_board"})

# `nado`: 0 en seco, 1 nadando a flote, 2 buceando; `cabeceo` (rad) es hacia
# donde mira al bucear y `buceo` los metros bajo la flotacion. Para que los
# demas le vean nadar (AvatarPersonaje.nada) sobre SUS olas: cada cliente las
# mueve con su propio reloj, asi que la altura no vale, vale el buceo.
# `luz`: la linterna encendida (LinternaPiloto.gd); con ella tambien viaja el
# cabeceo, para que el haz de los demas suba y baje con la mirada.
# `interior`: caminando por dentro de la PROPIA nave, con la pose en el marco
# de su interior (el servidor la guarda aparte, footInt: ver bucle.js).
# `tren`: viajando en el subte, {ciudad, pos, mira} con la pose en el marco del
# tren (CiudadMetro.marco_tren). Los demas cuelgan el avatar de SU tren, que es
# el mismo (server/metro.js): con la pose del mundo iba a tirones detras del
# vagon, que corre a casi 40 m/s.
func send_foot_pose(pos: Vector3, mirando: Vector3, arriba: Vector3, nado: int = 0, cabeceo: float = 0.0,
		buceo: float = 0.0, luz: bool = false, interior: bool = false, tren: Dictionary = {}) -> void:
	var m := {
		"type": "c_foot_pose",
		"x": pos.x, "y": pos.y, "z": pos.z,
		"headingX": mirando.x, "headingY": mirando.y, "headingZ": mirando.z,
		"upX": arriba.x, "upY": arriba.y, "upZ": arriba.z,
	}
	if interior:
		m["int"] = 1
	if not tren.is_empty():
		var tp: Vector3 = tren["pos"]
		var tm: Vector3 = tren["mira"]
		m["tren"] = str(tren["ciudad"])
		m["tl"] = [snappedf(tp.x, 0.01), snappedf(tp.y, 0.01), snappedf(tp.z, 0.01),
			snappedf(tm.x, 0.001), snappedf(tm.y, 0.001), snappedf(tm.z, 0.001)]
	if nado > 0:
		m["nado"] = nado
		m["cab"] = snappedf(cabeceo, 0.01)
		m["bu"] = snappedf(buceo, 0.05)
	if luz:
		m["luz"] = 1
		m["cab"] = snappedf(cabeceo, 0.01)
	# Con el arma fuera tambien viaja el cabeceo: los demas la ven apuntar
	# arriba y abajo. Dentro de la nave, nunca (alli se guarda).
	if arma_pie != "" and not interior:
		m["arma"] = arma_pie
		m["cab"] = snappedf(cabeceo, 0.01)
	if agachado_pie and not interior:
		m["ag"] = 1
	send_json(m)

# El speeder de la bodega, fuera (Speeder.estado_red) o guardado ({}): los
# demas lo pintan (ShipController._actualiza_speeder_remoto).
func send_speeder(estado: Dictionary) -> void:
	var m := {"type": "c_speeder", "fuera": not estado.is_empty()}
	m.merge(estado)
	send_json(m)

func send_entra_interior(ship_id: String) -> void:
	send_json({"type": "c_entra_interior", "shipId": ship_id})

# `lejos`: la nave en la que se iba de visita ha viajado desde que se subio, y
# se baja donde esta ahora: la propia se viene al lado (server/juego/a_bordo.js).
func send_sale_interior(lejos: bool = false) -> void:
	var m := {"type": "c_sale_interior"}
	if lejos:
		m["lejos"] = true
	send_json(m)

# Un gesto a pie que ven los demas: "interactuar" (pulsar un boton, abrir una
# taquilla) o "saludar". Ver server/piloto_visible.js (GESTOS).
func send_gesto(g: String) -> void:
	send_json({"type": "c_gesto", "g": g})

func send_warp_to(target_id: String) -> void:
	send_json({
		"type": "c_warp_to",
		"targetId": target_id
	})

func send_jump_gate(gate_id: String) -> void:
	send_json({
		"type": "c_jump_gate",
		"gateId": gate_id
	})


func send_land() -> void:
	send_json({"type": "c_land"})

func send_takeoff() -> void:
	send_json({"type": "c_takeoff"})


# --- Mercado de ciudad ---
# El servidor comprueba por su cuenta que la nave este de verdad posada en
# la plataforma; aqui solo se pide.
func send_sell_cargo(ore: String = "") -> void:
	send_json({"type": "c_sell_cargo", "ore": ore})

func send_repair() -> void:
	send_json({"type": "c_repair"})

func send_repostar() -> void:
	send_json({"type": "c_repostar"})

func send_afloramiento(dep: String, i: int) -> void:
	send_json({"type": "c_afloramiento", "dep": dep, "i": i})

func send_sondeo(dep: String) -> void:
	send_json({"type": "c_sondeo", "dep": dep})

func send_speeder_descarga() -> void:
	send_json({"type": "c_speeder_descarga"})

func send_prospeccion_estado() -> void:
	send_json({"type": "c_prospeccion_estado"})

func send_salvamento_accion(id: String, idx: int) -> void:
	send_json({"type": "c_salvamento_accion", "id": id, "idx": idx})

func send_upgrade_cargo() -> void:
	send_json({"type": "c_upgrade_cargo"})

# Comprar el siguiente nivel de un modulo. El cliente NO manda el precio:
# lo pone el servidor, que es quien sabe que vende esta ciudad y con que
# recargo. Mandarlo desde aqui seria dejar que el cliente se ponga el
# suyo.
func send_buy_module(modulo: String) -> void:
	send_json({"type": "c_buy_module", "modulo": modulo})


# Cambiar de CLASE de nave (server/naves.js), solo en un astillero. Mismo
# motivo que send_buy_module: el precio lo pone el servidor.
func send_buy_ship(nave: String) -> void:
	send_json({"type": "c_buy_ship", "nave": nave})


# Devuelve la lista de ciudades de un planeta (soporta formato Array o Dictionary estructurado)
func get_cities_for_planet(planet_id: String) -> Array:
	if not planet_cities.has(planet_id):
		return []
	var item = planet_cities[planet_id]
	if item is Dictionary:
		return item.get("cities", [])
	elif item is Array:
		return item
	return []

# Los yacimientos vivos de un planeta (al azar, con fondo: server/yacimientos.js).
func get_deposits_for_planet(planet_id: String) -> Array:
	var d = get_planet_surface_data(planet_id)
	return d.get("deposits", []) if d is Dictionary else []

# Los bancos de peces de un planeta (server/cardumenes.js).
func get_cardumenes_for_planet(planet_id: String) -> Array:
	var d = get_planet_surface_data(planet_id)
	return d.get("cardumenes", []) if d is Dictionary else []

# Devuelve la estructura completa de un planeta (ciudades, yacimientos y ruinas)
func get_planet_surface_data(planet_id: String):
	if not planet_cities.has(planet_id):
		return {}
	var item = planet_cities[planet_id]
	if item is Dictionary:
		return item
	elif item is Array:
		return {"cities": item, "deposits": [], "pois": []}
	return {}

# Devuelve las viviendas de un planeta, mismo patron que get_cities_for_planet.
func get_houses_for_planet(planet_id: String) -> Array:
	if not planet_cities.has(planet_id):
		return []
	var item = planet_cities[planet_id]
	if item is Dictionary:
		return item.get("houses", [])
	return []

# Aplica un cambio de decoracion a la copia local de la casa y avisa. Es
# IDEMPOTENTE -poner un id que ya esta lo actualiza, quitar uno que no esta
# no hace nada-: el que pide un cambio lo recibe dos veces, en la respuesta
# y en el aviso a todo el sistema, y el orden entre ambos no esta
# garantizado.
func _aplica_cambio_deco(data: Dictionary) -> void:
	var pid := str(data.get("planetId", ""))
	var casa_id := str(data.get("casaId", ""))
	var op := str(data.get("op", ""))
	var obj: Dictionary = data.get("obj", {})
	if obj.is_empty():
		return
	var casa := casa_por_id(casa_id)
	if not casa.is_empty():
		var lista: Array = casa.get("objetos", [])
		var idx := -1
		for i in range(lista.size()):
			if str(lista[i].get("id", "")) == str(obj.get("id", "")):
				idx = i
				break
		if op == "remove":
			if idx >= 0:
				lista.remove_at(idx)
		elif idx >= 0:
			lista[idx] = obj
		else:
			lista.append(obj)
		casa["objetos"] = lista
	emit_signal("deco_cambio", pid, casa_id, op, obj)


# "  ★ 2 fabricadas (0,90)" para las listas de decoracion, o "".
func texto_fabricadas(id: String) -> String:
	var l = deco_fabricadas.get(id, [])
	if not (l is Array) or l.is_empty():
		return ""
	return tr("  ★ %d %s (%s)") % [l.size(), "fabricada" if l.size() == 1 else "fabricadas",
		("%.2f" % float(l[0])).replace(".", ",")]


# Guarda el inventario que viene en un mensaje, si lo trae, y avisa.
func _aplica_inventario_deco(data: Dictionary) -> void:
	if not data.has("inventario"):
		return
	var inv = data["inventario"]
	deco_inventario = inv if inv is Dictionary else {}
	var fab = data.get("fabricadas", {})
	deco_fabricadas = fab if fab is Dictionary else {}
	deco_todo = bool(data.get("todo", deco_todo))
	emit_signal("deco_inventario_cambio")


# Unidades sin colocar de una pieza (o cualquier cantidad si el servidor lo abre todo).
func deco_tiene(tipo: String) -> bool:
	return deco_todo or int(deco_inventario.get(tipo, 0)) >= 1


func send_deco_buy(tipo: String, cantidad: int) -> void:
	send_json({"type": "c_deco_buy", "tipo": tipo, "cantidad": cantidad})


func send_home_respawn(valor: bool) -> void:
	send_json({"type": "c_home_respawn", "valor": valor})

# Mi casa en cualquier planeta que se conozca, o {}.
func mi_casa() -> Dictionary:
	for pid in planet_cities:
		for h in (planet_cities[pid] as Dictionary).get("houses", []):
			if bool(h.get("mio", false)):
				return h
	return {}

func send_home_store(item: String, cantidad: int, lote: String = "") -> void:
	send_json({"type": "c_home_store", "item": item, "cantidad": cantidad, "lote": lote})

func send_home_take(item: String, cantidad: int, lote: String = "") -> void:
	send_json({"type": "c_home_take", "item": item, "cantidad": cantidad, "lote": lote})

# --- Lotes, taller, gremio y mercado (server/juego/industria.js) ---
# Los creditos que dijo el ultimo mensaje de la industria (el HUD los lee del
# estado del mundo; esto es para los paneles).
var creditos_industria := 0

func send_industria(tipo: String, datos: Dictionary = {}) -> void:
	var d := datos.duplicate()
	d["type"] = tipo
	send_json(d)

# La ultima peticion de decoracion, para repetirla UNA vez si el servidor habia perdido el "a pie".
var _ultima_deco: Dictionary = {}
var _deco_reintentada := false

func _peticion_deco(msg: Dictionary) -> void:
	_ultima_deco = msg
	_deco_reintentada = false
	send_json(msg)

# --- Obra (la casa hecha a mano) ---
# La casa en la que se esta construyendo (la propia o una ajena con llave): la respuesta del
# servidor no la repite, y se aplica a esa.
var obra_casa_id: String = ""

# `d`: {tipo, acabado, p, i, j, lado, giro} o {tipo, acabado, p, x, z, giro} para las libres.
func send_obra_poner(casa_id: String, planet_id: String, d: Dictionary, orden: String = "mejor") -> void:
	obra_casa_id = casa_id
	var msg := d.duplicate()
	msg["type"] = "c_obra_poner"
	msg["casaId"] = casa_id
	msg["planetId"] = planet_id
	msg["orden"] = orden
	send_json(msg)

func send_obra_mover(casa_id: String, planet_id: String, id: String, x: float, z: float, p: int, giro: float) -> void:
	obra_casa_id = casa_id
	send_json({"type": "c_obra_mover", "casaId": casa_id, "planetId": planet_id, "id": id, "x": x, "z": z, "p": p, "giro": giro})

func send_obra_quitar(casa_id: String, planet_id: String, id: String) -> void:
	obra_casa_id = casa_id
	send_json({"type": "c_obra_quitar", "casaId": casa_id, "planetId": planet_id, "id": id})

# Gira la rejilla de la obra de mi casa a `giro` radianes (vivienda_obra.giraRejilla).
func send_obra_rejilla(giro: float) -> void:
	send_json({"type": "c_obra_rejilla", "giro": giro})

func send_obra_desmontar() -> void:
	send_json({"type": "c_obra_desmontar"})

# Llave de obra de mi casa: a un piloto por nombre, a mi escuadron, o quitarsela.
func send_obra_llave(nombre: String, escuadron: bool = false, quitar: bool = false) -> void:
	send_json({"type": "c_obra_llave", "nombre": nombre, "escuadron": escuadron, "quitar": quitar})


# Como _aplica_cambio_deco: idempotente, porque el que pide recibe el cambio dos veces.
func _aplica_cambio_obra(data: Dictionary) -> void:
	var casa := casa_por_id(str(data.get("casaId", "")))
	var op := str(data.get("op", ""))
	if casa.is_empty():
		return
	var piezas: Array = casa.get("piezas", [])
	var pieza = data.get("pieza")
	if op == "rejilla":
		casa["rejilla"] = float(data.get("rejilla", 0.0))
	elif op == "desmontar":
		piezas = []
	elif pieza is Dictionary:
		var id := str(pieza.get("id", ""))
		piezas = piezas.filter(func(o): return str(o.get("id", "")) != id)
		if op != "quitar":
			piezas.append(pieza)
	casa["piezas"] = piezas
	emit_signal("obra_cambio", str(data.get("planetId", casa.get("planetId", ""))), str(casa.get("id", "")), op, data)


# `p`: el piso (0 la planta baja; los de arriba, sobre la obra levantada a mano).
func send_deco_place(tipo: String, x: float, z: float, giro: float, p: int = 0) -> void:
	_peticion_deco({"type": "c_deco_place", "tipo": tipo, "x": x, "z": z, "giro": giro, "p": p})

func send_deco_move(id: String, x: float, z: float, giro: float, p: int = 0) -> void:
	_peticion_deco({"type": "c_deco_move", "id": id, "x": x, "z": z, "giro": giro, "p": p})

func send_deco_remove(id: String) -> void:
	_peticion_deco({"type": "c_deco_remove", "id": id})

func send_deco_nave_pide(ship_id: String) -> void:
	send_json({"type": "c_deco_nave_pide", "shipId": ship_id})

func send_deco_nave_place(tipo: String, pos: Vector3, giro: float) -> void:
	send_json({"type": "c_deco_nave_place", "tipo": tipo, "x": pos.x, "y": pos.y, "z": pos.z, "giro": giro})

func send_deco_nave_move(id: String, pos: Vector3, giro: float) -> void:
	send_json({"type": "c_deco_nave_move", "id": id, "x": pos.x, "y": pos.y, "z": pos.z, "giro": giro})

func send_deco_nave_remove(id: String) -> void:
	send_json({"type": "c_deco_nave_remove", "id": id})

# La vivienda con ese id, buscada en todos los planetas del sistema, o {}.
func casa_por_id(casa_id: String) -> Dictionary:
	for val in planet_cities.values():
		if val is Dictionary:
			for h in val.get("houses", []):
				if str(h.get("id", "")) == casa_id:
					return h
	return {}

# La casa DEL JUGADOR en un planeta, o {}.
func mi_casa_en(planet_id: String) -> Dictionary:
	for h in get_houses_for_planet(planet_id):
		if bool(h.get("mio", false)):
			return h
	return {}


func en_linea() -> bool:
	return socket != null and socket.get_ready_state() == WebSocketPeer.STATE_OPEN


func send_metro_tren(a: String) -> void:
	send_json({"type": "c_metro_tren", "a": a})


func send_hangar_pedir() -> void:
	send_json({"type": "c_hangar_pedir"})


func send_metro_estado() -> void:
	send_json({"type": "c_metro_estado"})


func send_home_style(estilo: String) -> void:
	send_json({"type": "c_home_style", "estilo": estilo})

# El sitio de la casa: vacio = bajo los pies; con la vista cenital (ColocarCasa.gd),
# {"nx", "ny", "nz", "giro"}: direccion desde el centro del planeta (coordenadas del
# planeta) y giro en radianes. El servidor solo lo acepta al alcance de los pies.
var sitio_casa: Dictionary = {}

func _con_sitio(msg: Dictionary) -> Dictionary:
	for k in sitio_casa:
		msg[k] = sitio_casa[k]
	return msg

func send_housing_preview(estilo: String = "basica") -> void:
	send_json(_con_sitio({"type": "c_housing_preview", "estilo": estilo}))

func send_claim_housing(estilo: String = "basica") -> void:
	send_json(_con_sitio({"type": "c_claim_housing", "estilo": estilo}))

# Mudar mi casa al sitio elegido (o a donde estoy de pie) / derribarla. Contestan con
# s_housing_result (op mudar|eliminar).
func send_housing_move() -> void:
	send_json(_con_sitio({"type": "c_housing_move"}))

func send_housing_delete() -> void:
	send_json({"type": "c_housing_delete"})

# --- Cajas de carga ---
func send_cajas_pide() -> void:
	send_json({"type": "c_cajas_pide"})

# --- Refineria de a bordo y mineral refinado ---
func send_refinar() -> void:
	send_json({"type": "c_refinar"})

# El boton rojo de la refineria: solo hace algo si esta recalentada.
func send_refineria_purga() -> void:
	send_json({"type": "c_refineria_purga"})

# En el mercado de la ciudad: todas las cajas de refinado que se llevan.
func send_sell_refinado() -> void:
	send_json({"type": "c_sell_refinado"})

func send_caja_a_casa() -> void:
	send_json({"type": "c_caja_a_casa"})

func send_caja_de_casa(id: String) -> void:
	send_json({"type": "c_caja_de_casa", "id": id})

func send_casa_cajas_pide() -> void:
	send_json({"type": "c_casa_cajas_pide"})

# Cuantas cajas hay en la cola y cuanto falta para la siguiente, ya descontado.
func refineria_estado() -> Dictionary:
	var r := refineria.duplicate()
	if r.is_empty():
		return {"cola": 0, "restante": 0.0, "bandeja": false, "esperando": false}
	var pasado := Time.get_ticks_msec() / 1000.0 - refineria_t
	r["restante"] = maxf(0.0, float(r.get("restante", 0.0)) - pasado)
	r["purgaS"] = maxf(0.0, float(r.get("purgaS", 0.0)) - pasado)
	r["caliente"] = maxf(0.0, float(r.get("caliente", 0.0)) - pasado)
	r["bandeja"] = false
	for c in cajas_en_mi_bodega():
		if str((c.get("ubicacion", {}) as Dictionary).get("zona", "")) == "salida_refineria":
			r["bandeja"] = true
	if not bool(r["bandeja"]):
		r["caliente"] = 0.0
	r["recalentada"] = bool(r.get("recalentada", false))
	r["esperando"] = int(r.get("cola", 0)) > 0 and float(r["restante"]) <= 0.0 and bool(r["bandeja"]) 		and float(r["purgaS"]) <= 0.0
	# Lo que lleva esperando la caja hecha (sobre recalentarS): desde el
	# ultimo mensaje sigue contando; si entonces aun no estaba hecha, desde
	# que se acabo su cuenta atras.
	if bool(r["esperando"]) and not bool(r["recalentada"]):
		if bool(refineria.get("esperando", false)):
			r["esperaS"] = float(refineria.get("esperaS", 0.0)) + pasado
		else:
			r["esperaS"] = maxf(0.0, pasado - float(refineria.get("restante", 0.0)))
	else:
		r["esperaS"] = 0.0
	return r

# Las cajas de mineral refinado que llevo (bodega y brazos), por mineral:
# {mineral: {cajas, unidades, estado}} (estado: la media, para el precio).
func refinado_que_llevo() -> Dictionary:
	var out := {}
	for c in cajas.values():
		var u: Dictionary = c.get("ubicacion", {})
		var t := str(u.get("tipo", ""))
		if (t != "bodega" and t != "mano") or not bool(u.get("mia", false)) or str(c.get("mineral", "")) == "":
			continue
		var m := str(c["mineral"])
		var l: Dictionary = out.get(m, {"cajas": 0, "unidades": 0, "valor_factor": 0.0})
		l["cajas"] = int(l["cajas"]) + 1
		l["unidades"] = int(l["unidades"]) + int(c.get("unidades", 0))
		# La misma cuenta que economy.valorRefinado: el estado resta hasta un cuarto.
		l["valor_factor"] = float(l["valor_factor"]) + int(c.get("unidades", 0)) * (0.75 + 0.25 * clampf(float(c.get("estado", 100)) / 100.0, 0.0, 1.0))
		out[m] = l
	return out

const REFINADO_BONUS := 1.3

# La ultima peticion de caja, para repetirla UNA vez si el servidor habia
# perdido el "a pie" (ver a_pie_perdido).
var _ultima_caja: Dictionary = {}
var _caja_reintentada := false

func _peticion_caja(msg: Dictionary) -> void:
	_ultima_caja = msg
	_caja_reintentada = false
	send_json(msg)

func reintenta_caja() -> void:
	# Solo si el reintento lo pidio una caja: a_pie_perdido tambien lo emite la decoracion, y entonces
	# repetir la ultima caja seria rehacer una peticion vieja.
	if not _ultima_caja.is_empty() and _caja_reintentada:
		send_json(_ultima_caja)
		_ultima_caja = {}

func send_caja_coge(id: String) -> void:
	_peticion_caja({"type": "c_caja_coge", "id": id})

func send_caja_suelta(pos: Vector3, giro: float) -> void:
	_peticion_caja({"type": "c_caja_suelta", "x": pos.x, "y": pos.y, "z": pos.z, "giro": giro})

func send_caja_coloca(x: float, z: float, giro: float) -> void:
	_peticion_caja({"type": "c_caja_coloca", "x": x, "z": z, "giro": giro})

# Estiba automatica: el servidor pone la caja en brazos en el mejor hueco.
func send_caja_estiba() -> void:
	_peticion_caja({"type": "c_caja_estiba"})

# Kilos que aguanta la bodega de MI nave (sube con "Bodega ampliada"), o
# los de la clase si el servidor aun no lo ha dicho.
func peso_max_bodega(clase: String) -> float:
	if equipo_carga.has("pesoMax"):
		return float(equipo_carga["pesoMax"])
	return float(carga_de_interior(clase).get("pesoMax", 0.0))

func kg_en_mi_bodega() -> float:
	var kg := 0.0
	for c in cajas_en_mi_bodega():
		kg += float(c.get("kg", 0.0))
	return kg

func send_caja_amarra(id: String, poner: bool) -> void:
	_peticion_caja({"type": "c_caja_amarra", "id": id, "on": poner})

# El mapa y el salto galactico. El servidor decide si se puede: aqui solo se pide.
func send_mapa_galaxia() -> void:
	send_json({"type": "c_mapa_galaxia"})

func send_salto(destino: String) -> void:
	send_json({"type": "c_salto", "destino": destino})

func send_salto_cancela() -> void:
	send_json({"type": "c_salto_cancela"})

# La palanca de salto ha llegado arriba (MotorSalto.gd): el servidor mira el
# rumbo y la velocidad y, si valen, la nave entra en el salto.
func send_salto_palanca() -> void:
	send_json({"type": "c_salto_palanca"})

# Viajeros (server/viajeros.js, juego/viajeros.js).
func send_viajeros_pide(puesto_id: String = "") -> void:
	if puesto_id == "":
		send_json({"type": "c_viajeros_pide"})
	else:
		send_json({"type": "c_viajeros_pide", "puestoId": puesto_id})

func send_viajeros_acepta(id: String) -> void:
	send_json({"type": "c_viajeros_acepta", "id": id})

func send_viajeros_abandona(id: String) -> void:
	send_json({"type": "c_viajeros_abandona", "id": id})

func send_viajeros_anuncio() -> void:
	send_json({"type": "c_viajeros_anuncio"})

func send_viajeros_desvio(id: String, acepta: bool) -> void:
	send_json({"type": "c_viajeros_desvio", "id": id, "acepta": acepta})

func send_contratos_pide(puesto_id: String) -> void:
	send_json({"type": "c_contratos_pide", "puestoId": puesto_id})

func send_contrato_acepta(id: String, escuadron: bool = false, reparto: String = "iguales") -> void:
	if escuadron:
		send_json({"type": "c_contrato_acepta", "id": id, "escuadron": true, "reparto": reparto})
	else:
		send_json({"type": "c_contrato_acepta", "id": id})

func send_contrato_reparto(id: String, reparto: String) -> void:
	send_json({"type": "c_contrato_reparto", "id": id, "reparto": reparto})

func send_contrato_abandona(id: String) -> void:
	send_json({"type": "c_contrato_abandona", "id": id})

func send_licencia_compra(id: String) -> void:
	send_json({"type": "c_licencia_compra", "id": id})

func send_transpaleta(on: bool) -> void:
	send_json({"type": "c_transpaleta", "on": on})

func send_empresa(op: String, extra: Dictionary = {}) -> void:
	var m := {"type": "c_empresa", "op": op}
	m.merge(extra)
	send_json(m)

func send_rutas_pide(puesto_id: String) -> void:
	send_json({"type": "c_rutas_pide", "puestoId": puesto_id})

func send_deuda_paga() -> void:
	send_json({"type": "c_deuda_paga"})

# La caja que llevo en brazos, o vacio.
func caja_en_mano() -> Dictionary:
	for c in cajas.values():
		var u: Dictionary = c.get("ubicacion", {})
		if str(u.get("tipo", "")) == "mano" and bool(u.get("mia", false)):
			return c
	return {}

# Las cajas de mi bodega.
func cajas_en_mi_bodega() -> Array:
	var out: Array = []
	for c in cajas.values():
		var u: Dictionary = c.get("ubicacion", {})
		if str(u.get("tipo", "")) == "bodega" and bool(u.get("mia", false)):
			out.append(c)
	return out

# La definicion de carga del interior `clase` (bodegas.json), o vacio.
func carga_de_interior(clase: String) -> Dictionary:
	var cl: Dictionary = bodegas.get("clases", {}).get(clase, {})
	var c = cl.get("carga", null)
	return c if c is Dictionary else {}

# Medidas [ancho, alto, fondo] de una talla de caja.
func medidas_caja(talla: String) -> Vector3:
	var t: Dictionary = bodegas.get("tallas", {}).get(talla, {})
	var m: Array = t.get("medidas", [1.0, 0.8, 1.0])
	return Vector3(float(m[0]), float(m[1]), float(m[2]))


# Los puestos de carga de un planeta, mismo patron que get_cities_for_planet.
# ¿Cae `dir` dentro de un puesto (de su cubierta o, en un pueblo, de su radio)?
# Como Puestos.puestoEnDireccion del servidor.
static func en_puesto(p: Dictionary, dir: Vector3) -> bool:
	var n := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 0.0)), float(p.get("nz", 0.0)))
	var c := dir.dot(n)
	if c <= 0.0:
		return false
	var tan_a := sqrt(maxf(0.0, 1.0 - c * c)) / c
	return tan_a * float(p.get("deckRadius", 0.0)) <= float(p.get("plataformaRadio", 0.0))


# La distribucion de un puesto (ranuras, bahias, terminal, pista): la del
# plano de su pueblo o la del modelo de su tipo. Como Puestos.modelo(puesto).
func modelo_de_puesto(p: Dictionary) -> Dictionary:
	var pl = p.get("plano")
	if pl is Dictionary and not (pl as Dictionary).is_empty():
		return pl
	return puestos_modelos.get(str(p.get("tipo", "")), {})


# Lo que ALLANA el terreno de un planeta: los pueblos del desierto (su plaza,
# con la forma de una casa) y las viviendas, en ese orden, como
# getGroundRadius en el servidor. Es lo que se pasa a nivela_casas.
func get_allanados_for_planet(planet_id: String) -> Array:
	if not planet_cities.has(planet_id):
		return []
	var item = planet_cities[planet_id]
	if not (item is Dictionary):
		return []
	if not item.has("_pueblos_niv"):
		var lista: Array = []
		for p in item.get("puestos", []):
			# Los asentamientos del mar traen sus plataformas (circulo y hexagonos): server/puestos.js hazPuebloMar
			if p is Dictionary and p.has("allanados"):
				for a in p["allanados"]:
					if a is Dictionary:
						var e: Dictionary = (a as Dictionary).duplicate()
						e["veda"] = float(e.get("platformRadius", 20.0))
						lista.append(e)
				continue
			if p is Dictionary and p.has("plano"):
				var pl: Dictionary = p["plano"]
				lista.append({"nx": p.get("nx"), "ny": p.get("ny"), "nz": p.get("nz"),
					"deckRadius": p.get("deckRadius"), "platformRadius": p.get("platformRadius", 44.0),
					"talud": p.get("talud", 26.0),
					# la vegetacion se aparta del pueblo entero, no solo de la plaza
					"veda": float(pl.get("radio", 90.0)) + 12.0})
		# Y bajo el tunel de cada boca de cueva, el terreno rebajado (server/cuevas.js rebajaDe):
		# si no, la ladera asomaria dentro. La vegetacion se aparta de la boca entera.
		for cv in item.get("cuevas", []):
			if cv is Dictionary and cv.get("rebaja") is Dictionary:
				var rb: Dictionary = (cv["rebaja"] as Dictionary).duplicate()
				rb["veda"] = float(rb.get("platformRadius", 6.0)) + float(rb.get("talud", 5.0)) + 22.0
				lista.append(rb)
		item["_pueblos_niv"] = lista
	var pueblos: Array = item["_pueblos_niv"]
	var casas: Array = item.get("houses", [])
	if pueblos.is_empty():
		return casas
	return pueblos + casas


func get_puestos_for_planet(planet_id: String) -> Array:
	if not planet_cities.has(planet_id):
		return []
	var item = planet_cities[planet_id]
	if item is Dictionary:
		return item.get("puestos", [])
	return []


# Las bases del desierto de un planeta (server/bases_mundo.js). No tienen
# cubierta: cada pieza se asienta en el terreno, que sigue siendo el suelo.
func get_bases_for_planet(planet_id: String) -> Array:
	if not planet_cities.has(planet_id):
		return []
	var item = planet_cities[planet_id]
	if item is Dictionary:
		return item.get("bases", [])
	return []


# Los circuitos de carreras de un planeta (server/carreras_mundo.js): el sitio y
# el plano entero (pista, puertas, obstaculos, decorado, rivales).
func get_circuitos_for_planet(planet_id: String) -> Array:
	if not planet_cities.has(planet_id):
		return []
	var item = planet_cities[planet_id]
	if item is Dictionary:
		return item.get("circuitos", [])
	return []


# Un puesto por su id, en cualquier planeta del sistema, o vacio.
func find_puesto(puesto_id: String) -> Dictionary:
	if puesto_id == "":
		return {}
	for val in planet_cities.values():
		if val is Dictionary:
			for p in val.get("puestos", []):
				if p is Dictionary and str(p.get("id", "")) == puesto_id:
					return p
	return {}


# El suelo con las viviendas ALLANADAS: `r_terreno` es el radio del relieve natural en
# `dir` (unitaria, coordenadas del planeta). Dentro de la zona plana de una casa vale su
# cota (deckRadius); en el talud se funde con smoothstep; fuera, el relieve. La MISMA
# cuenta que Viviendas.sueloCasas en el servidor y que la malla de PlanetSurface.
static func nivela_casas(casas: Array, dir: Vector3, radio_planeta: float, r_terreno: float) -> float:
	for h in casas:
		if not (h is Dictionary):
			continue
		var n := Vector3(float(h.get("nx", 0.0)), float(h.get("ny", 0.0)), float(h.get("nz", 0.0)))
		var d := dir.distance_to(n) * radio_planeta
		var r0 := float(h.get("platformRadius", 20.0))
		var r1 := r0 + float(h.get("talud", 0.0))
		# Las islas HEXAGONALES de los asentamientos del mar: la «distancia» del hexagono (un vertice en
		# el eje x del puesto). La misma cuenta que Viviendas.sueloCasas en el servidor.
		if h.has("hex") and d < r1 * 1.2:
			var hx: Array = h["hex"]
			var v := dir - n
			var lx := v.dot(Vector3(float(hx[0]), float(hx[1]), float(hx[2]))) * radio_planeta
			var lz := v.dot(Vector3(float(hx[3]), float(hx[4]), float(hx[5]))) * radio_planeta
			d = maxf(absf(lz), maxf(absf(lx * 0.8660254 + lz * 0.5), absf(lx * 0.8660254 - lz * 0.5)))
		if d >= r1 and d > r0:
			continue
		var cota := float(h.get("deckRadius", r_terreno))
		if d <= r0:
			return cota
		return lerpf(cota, r_terreno, smoothstep(r0, r1, d))
	return r_terreno


# El suelo de un puesto en la direccion `dir` (unitaria, desde el centro del
# planeta), o -1 si `dir` no cae sobre su cubierta. La cubierta es un PLANO a
# distancia deckRadius del centro, no una cascara: la misma cuenta que
# Puestos.sueloEn en el servidor. Un PUEBLO (planetas aridos) no tiene
# cubierta: su suelo es el terreno allanado (get_allanados_for_planet).
static func suelo_de_puesto(p: Dictionary, dir: Vector3) -> float:
	if p.has("plano"):
		return -1.0
	var n := Vector3(float(p.get("nx", 0.0)), float(p.get("ny", 0.0)), float(p.get("nz", 0.0)))
	var c := dir.dot(n)
	if c <= 0.0:
		return -1.0
	var deck := float(p.get("deckRadius", 0.0))
	var tan_a := sqrt(maxf(0.0, 1.0 - c * c)) / c
	if tan_a * deck > float(p.get("plataformaRadio", 0.0)):
		return -1.0
	return deck / maxf(c, 1e-6)


# Datos de una ciudad por su id, de los que llegaron en s_init.
func find_city(city_id: String) -> Dictionary:
	if city_id == "":
		return {}
	for val in planet_cities.values():
		var lista: Array = []
		if val is Dictionary:
			lista = val.get("cities", [])
		elif val is Array:
			lista = val
		for c in lista:
			if str(c.get("id", "")) == city_id:
				return c
	return {}


func send_flight_input(yaw: float, pitch: float, roll: float,
		throttle: float, lift: float, full_stop: bool = false) -> void:
	send_json({
		"type": "c_flight_input",
		"yaw": yaw,
		"pitch": pitch,
		"roll": roll,
		"throttle": throttle,
		"lift": lift,
		"full_stop": full_stop
	})

# Mandos del IFCS (ver server/ifcs.js y FlightControls.gd): los seis ejes de
# -1 a 1, postcombustion y freno. `seq` numera los paquetes: el servidor
# devuelve el ultimo que ha usado y la prediccion se cuadra con el.
func send_mandos_vuelo(m: Dictionary, seq: int, full_stop: bool = false) -> void:
	send_json({
		"type": "c_flight_input",
		"yaw": m["guinada"], "pitch": m["cabeceo"], "roll": m["alabeo"],
		"throttle": m["adelante"], "strafe": m["lateral"], "lift": m["vertical"],
		"boost": m["boost"], "brake": m["freno"],
		"full_stop": full_stop, "seq": seq,
	})

# Una orden al IFCS: la misma puerta para el teclado y para los botones de la
# cabina (ver aplicaOrdenIFCS en server.js). Sin valor, alterna.
func send_ifcs(orden: String, valor = null) -> void:
	var d := {"type": "c_ifcs", "orden": orden}
	if valor != null:
		d["valor"] = valor
	send_json(d)

func send_ifcs_perfil() -> void:
	send_json({"type": "c_ifcs_perfil"})

func send_flight_release() -> void:
	send_json({"type": "c_flight_release"})

# ============================================================
#  IDENTIDAD DEL PILOTO
#
#  Antes el cliente mandaba "Piloto_" + un numero AL AZAR en cada
#  arranque. Eso no es identidad: es una etiqueta distinta cada vez, y
#  con ella el servidor no tiene a quien atribuir el progreso.
#
#  Ahora se genera un token una sola vez y se guarda en user://. El
#  token ES la credencial: no hay contraseña, quien tenga el archivo es
#  ese piloto. Suficiente mientras el servidor sea local, y es lo que
#  pide el punto 3 del ROADMAP como minimo.
# ============================================================

const ARCHIVO_PILOTO := "user://piloto.cfg"

var piloto_token: String = ""
# Si ya se ha iniciado sesion. Antes de eso el servidor ya da una nave
# provisional (y manda el mundo), pero el juego todavia no ha empezado: el
# login esta delante.
var autenticado := false
var piloto_nombre: String = ""
var piloto_password: String = ""


func _carga_identidad() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(ARCHIVO_PILOTO) == OK:
		piloto_token = str(cfg.get_value("piloto", "token", ""))
		piloto_nombre = str(cfg.get_value("piloto", "nombre", ""))
		piloto_password = str(cfg.get_value("piloto", "password", ""))

	if piloto_token.length() < 8:
		var cripto := Crypto.new()
		piloto_token = cripto.generate_random_bytes(16).hex_encode()
		cfg.set_value("piloto", "token", piloto_token)
		cfg.save(ARCHIVO_PILOTO)

func login_player(p_name: String, p_pass: String) -> void:
	piloto_nombre = p_name.strip_edges()
	piloto_password = p_pass.strip_edges()
	
	var cfg := ConfigFile.new()
	cfg.load(ARCHIVO_PILOTO)
	cfg.set_value("piloto", "nombre", piloto_nombre)
	cfg.set_value("piloto", "password", piloto_password)
	cfg.set_value("piloto", "token", piloto_token)
	cfg.save(ARCHIVO_PILOTO)
	
	if is_connected_to_host:
		send_json({
			"type": "c_auth",
			"name": piloto_nombre,
			"password": piloto_password,
			"token": piloto_token,
			# El estado del sistema por diferencias (_estado_sistema).
			"delta": 1
		})


# Apunta un evento en la lista de abiertos, sin repetirlo.
#
# El TITULAR se da siempre -enterarse de lo que pasa en el sistema vale
# aunque ya no se pueda aprovechar-, pero a la lista de sitios a los que ir
# solo entra lo que de verdad sigue ahi. Al entrar en la partida el
# servidor manda tambien los que estan recuperando precio, y esos no son un
# destino.
func _anota_evento(info: Dictionary) -> void:
	var id := str(info.get("id", ""))
	if id == "":
		return
	if not _se_puede_ir(info):
		return
	for e in eventos_activos:
		if str(e.get("id", "")) == id:
			return
	eventos_activos.append(info)


# Si ese evento sigue siendo un sitio al que volar: le queda algo y su
# ventana no ha vencido. Lo decide el servidor mandando o no mandando el
# evento, pero el cliente lo vuelve a mirar por su cuenta para que la
# flecha se apague en el acto y no en la siguiente lista -que tarda cuatro
# segundos- y para que siga estando bien si el servidor se calla.
func _se_puede_ir(info: Dictionary) -> bool:
	var ahora := Time.get_unix_time_from_system() * 1000.0
	if float(info.get("hasta", 0.0)) <= ahora:
		return false
	# Se mira "restante", que son UNIDADES ENTERAS, y no "resto", que es la
	# fraccion redondeada a tres decimales: una veta de 18.000 con una unidad
	# dentro da resto 0.000 y seguiria habiendo algo que picar. De un
	# servidor viejo no viene ninguno de los dos y se da por entero, que es
	# como se comportaba antes.
	if info.has("restante"):
		return float(info.get("restante", 0.0)) > 0.0
	return float(info.get("resto", 1.0)) > 0.0


# Los que siguen abiertos AHORA. Se podan al preguntar y no con un
# temporizador: `hasta` viene del servidor en milisegundos de reloj, asi
# que comparar contra la hora local es todo lo que hace falta y no hay
# nada que se pueda quedar colgado.
func eventos_abiertos() -> Array:
	var vivos: Array = []
	for e in eventos_activos:
		if _se_puede_ir(e):
			vivos.append(e)
	if vivos.size() != eventos_activos.size():
		eventos_activos = vivos
	return vivos
