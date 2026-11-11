/**
 * CONEXIONES: un jugador entra, y todo lo que manda mientras esta.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

let ctx;
// El salvamento (naufragios, pecios, alijos): ver c_salvamento_accion.
const Idioma = require('../idioma.js');
const Torretas = require('../torretas.js');
// El cronometro del arbitro de rendimiento (NAVES_CRONO=1; apagado no hace nada).
const Crono = require('../crono.js');
// La clave ya comprobada de un c_auth (Persist.preparaClave). Un Symbol: no se puede mandar en un JSON.
const PRE_CLAVE = Symbol('preClave');
const BasesMundo = require('../bases_mundo.js');
const Salvamento = require('../salvamento');
// Las libreas de la nave (c_pintura_compra / c_pintura_pon).
const Pinturas = require('../pinturas');
const Mar = require('../mar');
// La prospeccion con el speeder (sondeo, cristales, parrilla): ver c_sondeo.
const Prospeccion = require('../prospeccion');
// Los hitos repartidos por los planetas, bajo demanda (hitos.js).
const Hitos = require('../hitos');
const HitosJuego = require('../hitos_juego');
const CaminosMundo = require('../caminos_mundo');
const Yacimientos = require('../yacimientos');
const Lotes = require('../lotes');
const Obra = require('../vivienda_obra');
// Los ajustes que se cambian desde el mando (pestaña Ajustes del juego).
const Ajustes = require('../ajustes');
// Las carreras de speeders (inscripcion, apuestas, la carrera): ver carreras_juego.js.
const CarrerasJuego = require('../carreras_juego');
// La ruleta de la cantina de las carreras: ver ruleta_juego.js (las reglas, ruleta.js).
const RuletaJuego = require('../ruleta_juego');
// Las tragaperras de la cantina: ver tragaperras_juego.js (las reglas, tragaperras.js).
const TragaperrasJuego = require('../tragaperras_juego');

/**
 * El speeder montado de esta nave: {planeta, dir, vel} con la direccion
 * unitaria desde el centro del planeta mas cercano, o null si no va
 * montado. La posicion es la que manda su cliente (c_speeder).
 */
function speederMontado(ship) {
    const sp = ship.speeder;
    if (!ship.isOnFoot || !sp || sp.m !== 1) return null;
    let planeta = null, md = Infinity;
    for (const e of ships.values()) {
        if (e.entityType !== 'planet' || e.systemId !== ship.systemId) continue;
        const d = Math.hypot(sp.x - e.x, sp.y - e.y, sp.z - e.z) - (e.radius || 7000);
        if (d < md) { md = d; planeta = e; }
    }
    // Sobre el radio BASE: el relieve sube varios cientos de metros.
    if (!planeta || md > 2500) return null;
    const dx = sp.x - planeta.x, dy = sp.y - planeta.y, dz = sp.z - planeta.z;
    const d = Math.hypot(dx, dy, dz) || 1;
    return { planeta, dir: [dx / d, dy / d, dz / d], vel: Number(sp.v) || 0 };
}

/** Lo que el piloto sabe de su prospeccion: balizas y parrilla. */
function estadoProspeccion(ship) {
    // Las balizas de yacimientos que ya se agotaron no se pintan.
    const vivos = new Set();
    for (const e of ships.values()) {
        if (e.entityType === 'planet') for (const y of (e.deposits || [])) vivos.add(y.id);
    }
    Prospeccion.limpiaSondeos(ship, (id) => vivos.has(id));
    return { sondeos: ship.sondeos || {}, carga: ship.speederCarga || {}, cargaMax: Ajustes.valor('prosp_carga_speeder'),
        cargaTotal: Prospeccion.cargaTotal(ship) };
}
let ATMO_CEILING, findPlanetWithin, Terrain, ATMOSPHERE_THICKNESS, Admins, Almacen, Bodegas, Cajas, Cities, Contratos, DecoNave, DecoTienda,
    Decoracion, Disparos, Economy, Editor, Empresas, Eventos, FLY_DEADZONE, HangarC, IANave,
    Inventario, LANDING_CLEARANCE, LICENCIAS, Lift, Mercado, Metro, Misiles, Motores, Naves,
    Persist, Puestos, Radio, Reputacion, Ropa, SOLAR_SYSTEMS, Viviendas, WARP_ORBIT_MARGIN,
    abreCajaEstacion, abrePuertaEstacion, aceptaContrato, aduana, amarraCaja, aplicaCambiosCarga,
    aplicaOrdenIFCS, avisaMineriaDetenida, cajaParaCliente, citiesForSystem, cogeCaja,
    colocaCajaEnBodega, createPasajero, createShip, daKitSiToca, difundeCaja, editorMensaje,
    entraEnEstacion, enviaCajas, enviaInventario, enviaInventarioDeco, enviaMisContratos,
    enviaPinturas, enviaRopa, equipaDesdeInventario, equipoCarga, estibaCaja, eventosDe, expulsaPasajerosDe,
    findPlanetToLand, findPlanetUnder, getGroundRadius, guardaFichaDe, invDe, landedCityOf,
    lanzaMisil, liquidaContrato, manoDispara, manoRecarga, mataJugador, migraNaveRetirada,
    mundoContratos, nombreAtuendo, numFinito, parcelaDelPiloto, perfilIFCS, ponAtuendoEntero,
    ponLook, posaJuntoACasa, preciosDeCiudad, puestoPorId, reapareceJugador, recalculaKgCajas,
    recogeBolsa, registraDisparo, ropaAlEntrar, safeOrbitRadius, saleDeEstacion, sendToPlayer,
    ships, sueltaCaja, syncHeadingFromAngles, usaDeInventario, vendeDeInventario, wss,
    refinaBodega, purgaRefineria, vendeRefinadoEnCiudad, cajasDeCasa, cajaACasa, cajaDeCasa, ABordo;

// La torre de control (server/torre/): un modulo unico, como el hangar.
const Torre = require('../torre/index.js');
const Proteccion = require('../proteccion');
const Formacion = require('../formacion');
const PilotoVisible = require('../piloto_visible');
const Chat = require('../chat');
const Novato = require('../novato');
const Grupos = require('../grupos');
const Comercio = require('../comercio');
const Armeria = require('../armeria');
const Chatarrero = require('../chatarrero');
const LocalesPueblo = require('../locales_pueblo');
// Fase 4 del multijugador: contenedor de botin, escoltas y misiones de grupo.
const Contenedores = require('../contenedores');
const Sistemas = require('../sistemas_nave');
const Escoltas = require('../escoltas');
const MisionesGrupo = require('../misiones_grupo');
// Lotes, taller, gremio y mercado de ciudad.
const JuegoIndustria = require('./industria');

// Lo que se le dice al piloto que intenta disparar con el seguro puesto.
const ARMAS_EN_SEGURO = 'Armas en seguro: ármalas con [F5]';

// La nave de un compañero de escuadron en la que `ship` esta de visita (su
// pasajero dentro de ella), o null. Para reparar sus sistemas a pie.
function naveDeCompanero(ship, socket, id) {
    const host = ships.get(id);
    const p = socket.pasajeroId ? ships.get(socket.pasajeroId) : null;
    if (!host || !p || p.insideShipId !== host.id || !host.token || !ship.token) return null;
    const g = Grupos.social.grupoDe(ship.token);
    return g && g.miembros.includes(host.token) ? host : null;
}

/**
 * Al entrar en la partida: si el piloto tiene la nave guardada en el almacen de una ciudad (hangar_ciudad.js), la
 * nave entra ya posada en la plataforma de esa ciudad y GUARDADA; el cliente pone al piloto a pie junto al terminal.
 * Si esa ciudad ya no esta en su sistema, se olvida (la nave queda donde diga la ficha).
 */
function restauraHangar(ship) {
    const ciudadId = HangarC.ciudadDe(ship);
    if (!ciudadId) return;
    for (const p of ships.values()) {
        if (p.entityType !== 'planet' || p.systemId !== ship.systemId || !p.cities) continue;
        const c = p.cities.find((x) => x.id === ciudadId);
        if (!c) continue;
        const r = getGroundRadius(p, c.nx, c.ny, c.nz) + LANDING_CLEARANCE;
        ship.x = p.x + c.nx * r; ship.y = p.y + c.ny * r; ship.z = p.z + c.nz * r;
        ship.speed = 0; ship.targetSpeed = 0;
        ship.vx = 0; ship.vy = 0; ship.vz = 0;
        ship.isLanded = true;
        ship.landedOnId = p.id;
        ship.amarizada = false;
        ship.landedCity = c.name || '';
        ship.landedCityId = c.id;
        ship.landedCityRole = c.role || '';
        ship.landedPuestoId = '';
        ship.guardada = true;
        ship.isNavigating = false; ship.landingMode = false; ship.climbMode = false;
        ship.isWarping = false; ship.takeoffLift = 0;
        console.log(`[HANGAR] ${ship.name} vuelve: su nave esta en el almacen de ${c.name || ciudadId}`);
        return;
    }
    console.log(`[HANGAR] ${ship.name} tenia la nave en ${ciudadId}, que no esta en ${ship.systemId}: se olvida`);
    HangarC.olvida(ship);
}

function conecta(c) {
    ctx = c;
    ({ ATMO_CEILING, findPlanetWithin, Terrain, ATMOSPHERE_THICKNESS, Admins, Almacen, Bodegas, Cajas, Cities, Contratos, DecoNave,
    DecoTienda, Decoracion, Disparos, Economy, Editor, Empresas, Eventos, FLY_DEADZONE, HangarC,
    IANave, Inventario, LANDING_CLEARANCE, LICENCIAS, Lift, Mercado, Metro, Misiles, Motores,
    Naves, Persist, Puestos, Radio, Reputacion, Ropa, SOLAR_SYSTEMS, Viviendas, WARP_ORBIT_MARGIN,
    abreCajaEstacion, abrePuertaEstacion, aceptaContrato, aduana, amarraCaja, aplicaCambiosCarga,
    aplicaOrdenIFCS, avisaMineriaDetenida, cajaParaCliente, citiesForSystem, cogeCaja,
    colocaCajaEnBodega, createPasajero, createShip, daKitSiToca, difundeCaja, editorMensaje,
    entraEnEstacion, enviaCajas, enviaInventario, enviaInventarioDeco, enviaMisContratos,
    enviaPinturas, enviaRopa, equipaDesdeInventario, equipoCarga, estibaCaja, eventosDe, expulsaPasajerosDe,
    findPlanetToLand, findPlanetUnder, getGroundRadius, guardaFichaDe, invDe, landedCityOf,
    lanzaMisil, liquidaContrato, manoDispara, manoRecarga, mataJugador, migraNaveRetirada,
    mundoContratos, nombreAtuendo, numFinito, parcelaDelPiloto, perfilIFCS, ponAtuendoEntero,
    ponLook, posaJuntoACasa, preciosDeCiudad, puestoPorId, reapareceJugador, recalculaKgCajas,
    recogeBolsa, registraDisparo, ropaAlEntrar, safeOrbitRadius, saleDeEstacion, sendToPlayer,
    ships, sueltaCaja, syncHeadingFromAngles, usaDeInventario, vendeDeInventario, wss,
    refinaBodega, purgaRefineria, vendeRefinadoEnCiudad, cajasDeCasa, cajaACasa, cajaDeCasa, ABordo } = ctx);
}



function arranca() {
    Grupos.arranca(ctx);
    Comercio.arranca(ctx);
    Contenedores.arranca(ctx);
    Escoltas.arranca(ctx);
    MisionesGrupo.arranca(ctx);
    JuegoIndustria.arranca(ctx);
    CarrerasJuego.arranca(ctx);
    RuletaJuego.arranca(ctx);
    TragaperrasJuego.arranca(ctx);
    wss.on('connection', (socket, req) => {
        // La IP real (detras de Cloudflare, la de CF-Connecting-IP) y el cubo de mensajes.
        const admite = Proteccion.vigila(socket, req);
        const playerId = `player_${ctx.nextPlayerId++}`;
        const INICIO = require('../galaxia').SISTEMA_INICIO;
        const ship = createShip(playerId, `Piloto_${playerId}`, INICIO);
        ships.set(playerId, ship);
        socket.playerId = playerId;
        socket.playerSystemId = INICIO;

        syncHeadingFromAngles(ship);
        console.log(`[+] Jugador conectado: ${playerId} en ${INICIO} desde ${socket.ip}`);

        socket.send(JSON.stringify({
            type: 's_init',
            playerId: playerId,
            systemId: INICIO,
            systemName: SOLAR_SYSTEMS[INICIO].name,
            ship: ship,
            planetCities: citiesForSystem(INICIO),
            // La distribucion de cada tipo de puesto de carga (ranuras, bahias,
            // terminal, pista, colisiones): sale de puestos_modelos.json, el mismo
            // que usa el servidor para validar.
            puestosModelos: Puestos.modelosParaCliente(),
            // Salas, zonas de carga, anclajes y porton de cada interior, y las
            // medidas de las cajas: server/bodegas.json y cajas_tallas.json.
            bodegas: Bodegas.paraCliente(),
            // Los titulares de lo que ya esta pasando. Quien entra a media
            // hora de un evento tiene que poder enterarse: la noticia se
            // manda una sola vez al dispararse, asi que sin esto el mundo se
            // le mueve por debajo sin explicacion.
            // `anunciado` y no `enEfecto`: uno que ya se agoto pero sigue
            // recuperando precio -vivo para el libro de cuentas, aunque ya no
            // sea un sitio al que ir- tambien merece su titular, que es de lo
            // que informa. `eventos` ya solo trae los vivos -sincronizaEventos
            // tira los muertos-, asi que no hace falta filtrar tambien por eso
            // aqui: un evento que de verdad termino ni siquiera esta en la lista.
            noticias: eventosDe(INICIO)
                .filter((ev) => ev.anunciado)
                .map(Eventos.resumen),
            // Lo que suena en la radio ahora mismo, para engancharse a mitad.
            radio: Radio.paraCliente(Date.now()),
            // Volumenes y demas numeros afinables desde el mando (server/ajustes.js).
            ajustes: Ajustes.valores(),
        }));

        // El catalogo de decoracion es publico y no depende de quien seas: se
        // manda una vez al conectar. Por ahora todos tienen todo; cuando haya
        // que comprar o encontrar las piezas, aqui se filtrara por jugador.
        socket.send(JSON.stringify({
            type: 's_deco_catalog',
            objetos: Decoracion.catalogoParaCliente(),
        }));
        // Y el de la obra (piezas para levantar la casa a mano).
        socket.send(JSON.stringify(Object.assign({ type: 's_obra_catalog' }, Obra.catalogoParaCliente())));

        // `parseado` solo lo pasa este mismo archivo, al retomar un login (c_auth) y
        // lo que llego mientras: ws llama con (datos, esBinario).
        const atiende = (rawMessage, _binario, parseado) => {
            // Una sesion ya cerrada (expulsada por otra) no toca nada: su nave
            // ya se guardo y lo que hiciera ahora pisaria la ficha de la nueva.
            if (socket.sesionCerrada) return;
            if (!parseado && !admite()) return;
            // Mientras se comprueba la clave de un login, lo demas espera su turno.
            if (!parseado && socket.colaAuth) { socket.colaAuth.push(rawMessage); return; }
            try {
                const data = parseado || JSON.parse(rawMessage);
                // Una sesion de rodaje (c_rodaje, mas abajo) solo mira: ni chat, ni comercio, ni nada.
                if (socket.rodaje) return;
                // El chat entre pilotos: todo en chat.js.
                if (typeof data.type === 'string' && data.type.startsWith('c_chat')
                    && Chat.atiende(data, ship, socket, ctx)) return;
                // Las ayudas al piloto nuevo: guia, busqueda de materiales y gracias (novato.js).
                if (typeof data.type === 'string' && Novato.atiende(data, ship, socket)) return;
                // Escuadron, ficha del piloto y amigos: grupos.js.
                if (typeof data.type === 'string' && Grupos.atiende(data, ship, socket)) return;
                // Intercambio, traspaso de cajas y encargos entre pilotos: comercio.js.
                if (typeof data.type === 'string' && Comercio.atiende(data, ship, socket)) return;
                // Contenedor de botin, escoltas y contratos de escuadron (fase 4).
                if (typeof data.type === 'string' && (Contenedores.atiende(data, ship, socket)
                    || Escoltas.atiende(data, ship, socket) || MisionesGrupo.atiende(data, ship, socket))) return;
                // Lotes, taller, gremio y mercado de ciudad: juego/industria.js.
                if (typeof data.type === 'string' && JuegoIndustria.atiende(data, ship, socket)) return;
                // Carreras de speeders: inscripcion, apuestas, informacion del circuito.
                if (typeof data.type === 'string' && CarrerasJuego.atiende(data, ship, socket)) return;
                // La ruleta de la cantina.
                if (typeof data.type === 'string' && RuletaJuego.atiende(data, ship, socket)) return;
                // Las tragaperras de la cantina.
                if (typeof data.type === 'string' && TragaperrasJuego.atiende(data, ship, socket)) return;

                if (data.type === 'c_rodaje') {
                    // --- SESION DE RODAJE (render de animaticas, client/scripts/RodajeRender.gd) ---
                    //
                    // Un segundo proceso del juego del admin que graba una animatica a
                    // fotogramas fijos. No inicia sesion como el (eso expulsaria su partida):
                    // se presenta con el token de una sesion de ADMIN conectada y pasa a
                    // espectador de su sistema. Sin nave en el mundo (nadie lo ve) y sin
                    // token propio (no guarda ficha, no expulsa, no comercia).
                    const tok = String(data.token || '');
                    let admin = null;
                    if (!socket.token && !socket.rodaje && tok.length >= 8) {
                        for (const c of wss.clients) {
                            if (c === socket || c.readyState !== 1 || c.sesionCerrada || c.token !== tok) continue;
                            const n = ships.get(c.playerId);
                            if (n && Admins.esAdmin(n.name)) admin = { c, n };
                        }
                    }
                    if (!admin) {
                        socket.send(JSON.stringify({ type: 's_rodaje', ok: false,
                            motivo: socket.token ? 'ya_tienes_sesion' : 'sin_sesion_de_admin' }));
                        return;
                    }
                    ships.delete(socket.playerId);
                    socket.rodaje = true;
                    const sis = admin.n.systemId;
                    socket.playerSystemId = sis;
                    console.log(`[RODAJE] sesion de rodaje de ${admin.n.name} en ${sis}`);
                    socket.send(JSON.stringify({ type: 's_rodaje', ok: true, naveId: admin.c.playerId,
                        nombre: admin.n.name, systemId: sis }));
                    socket.send(JSON.stringify({
                        type: 's_system_changed',
                        systemId: sis,
                        systemName: SOLAR_SYSTEMS[sis].name,
                        spawnX: admin.n.x, spawnY: admin.n.y, spawnZ: admin.n.z,
                        planetCities: citiesForSystem(sis, null),
                    }));
                    return;
                }
                if (data.type === 'c_auth') {
                    const username = (data.name || '').trim();
                    const password = (data.password || '').trim();
                    const token = data.token;
                    // El cliente que sabe rehacer el estado a partir de diferencias
                    // (s_world_delta, juego/bucle.js difundeEstado). Los viejos, foto completa.
                    socket.estadoDelta = data.delta === 1;

                    // La clave (scrypt) se comprueba FUERA del hilo del juego: antes
                    // scryptSync paraba el servidor entero ~50 ms en cada login
                    // (tests/arbitro_rendimiento.js). Al volver se retoma este mismo
                    // mensaje y luego lo que haya llegado mientras, en orden.
                    if (username && password && !data[PRE_CLAVE]) {
                        socket.colaAuth = socket.colaAuth || [];
                        Persist.preparaClave(username, password).catch(() => null).then((pre) => {
                            let cola = socket.colaAuth || [];
                            socket.colaAuth = null;
                            if (socket.sesionCerrada || socket.readyState !== 1) return;
                            data[PRE_CLAVE] = pre || {};
                            atiende(null, false, data);
                            while (cola.length) {
                                // Otro c_auth en la cola vuelve a esperar: lo que quede, detras.
                                if (socket.colaAuth) { socket.colaAuth.push(...cola); break; }
                                const r = cola.shift();
                                let d; try { d = JSON.parse(r); } catch (e) { continue; }
                                atiende(r, false, d);
                            }
                        });
                        return;
                    }

                    if (username && password) {
                        const authRes = Persist.autenticaJugador(username, password, token, data[PRE_CLAVE]);
                        if (!authRes.success) {
                            console.log(`[AUTENTICACIÓN RECHAZADA] ${authRes.reason}`);
                            socket.send(JSON.stringify({
                                type: 's_auth_failed',
                                reason: authRes.reason
                            }));
                            return;
                        }

                        expulsaSesionVieja(authRes.token, socket);
                        const vistoAntes = (Persist.cargaFicha(authRes.token) || {}).visto || 0;
                        socket.token = authRes.token;
                        ship.token = authRes.token;
                        ship.name = username;

                        const sistemaAntes = ship.systemId;
                        Persist.aplicaFicha(authRes.token, ship);
                        // Un sistema generado se carga aqui si nadie lo habia hecho.
                        ctx.asegurarSistemaDe(ship);
                        migraNaveRetirada(ship, socket);
                        syncHeadingFromAngles(ship);
                        restauraHangar(ship);

                        // SOLO PARA PRUEBAS: deja la nave posada a 15 m de la casa del
                        // jugador, para probar en el juego real sin hacer la maniobra de
                        // aterrizaje.
                        if (process.env.NAVES_TEST_POSADO === '1') {
                            const casaP = Viviendas.deLJugador(ship.token);
                            if (casaP) posaJuntoACasa(ship, casaP);
                        }

                        console.log(`[AUTENTICACIÓN ÉXITO] Comandante ${ship.name} (${authRes.isNew ? 'Nuevo Registro' : 'Login Exitoso'}) en ${ship.systemId} con ${Math.floor(ship.credits || 0)} CR`);

                        IANave.entra(ship);
                        // La guia y los hitos del piloto nuevo (novato.js). Una cuenta que ya
                        // existia sin ellos entra como veterana.
                        Novato.alEntrar(ship, !!authRes.isNew);
                        Novato.cobraPendiente(ship);
                        // La butaca de pasaje de serie (juego/viajeros.js), una vez por piloto
                        ctx.daAsientoInicial(ship, null);
                        socket.send(JSON.stringify({
                            type: 's_auth_success',
                            token: authRes.token,
                            name: ship.name,
                            systemId: ship.systemId,
                            admin: Admins.esAdmin(ship.name),
                        }));
                        // Los diseños del editor de mapa: los necesita cualquiera para dibujar lo colocado.
                        socket.send(JSON.stringify({ type: 's_editor_disenos', disenos: Editor.disenos() }));

                        // Las casas, otra vez, ahora que se sabe quien es.
                        //
                        // El s_init se manda ANTES de autenticar, asi que
                        // alli ninguna vivienda podia venir marcada como
                        // propia. Al cambiar de sistema se reenvian en
                        // s_system_changed, pero volver a entrar al MISMO
                        // sistema no dispara ese mensaje: sin esto, quien
                        // reconecta en su planeta de siempre no reconocia su
                        // propia casa.
                        //
                        // Al cliente nuevo (el de las diferencias, c_auth con delta: 1) no se le
                        // repiten los ~900 KB de ciudades, pueblos y circuitos que acaba de
                        // recibir en s_init: en el sistema de inicio solo las casas ("casas"), y
                        // en otro sistema nada, que s_system_changed se lo manda entero ahora.
                        if (socket.estadoDelta && ship.systemId !== sistemaAntes) {
                            // Nada: s_system_changed, mas abajo.
                        } else if (!socket.estadoDelta || ship.systemId !== INICIO) {
                            socket.send(JSON.stringify({
                                type: 's_housing_list',
                                planetCities: citiesForSystem(ship.systemId, ship.token),
                            }));
                        } else {
                            const casas = {};
                            for (const ent of ships.values()) {
                                if (ent.systemId !== ship.systemId || ent.entityType !== 'planet') continue;
                                casas[ent.id] = (ent.houses || []).map((c) => Viviendas.paraCliente(c, ship.token));
                            }
                            socket.send(JSON.stringify({ type: 's_housing_list', casas }));
                        }
                        daKitSiToca(ship);
                        enviaInventarioDeco(socket, ship);
                        ropaAlEntrar(socket, ship);
                        recalculaKgCajas(ship);
                        enviaCajas(socket, ship);
                        enviaMisContratos(socket, ship);
                        ctx.enviaViajeros(socket, ship);
                        Chat.alEntrar(ship, socket, vistoAntes);
                        Grupos.alEntrar(ship, socket);
                        Contenedores.alEntrar(ship);

                        if (ship.systemId !== sistemaAntes) {
                            socket.playerSystemId = ship.systemId;
                            socket.send(JSON.stringify({
                                type: 's_system_changed',
                                systemId: ship.systemId,
                                systemName: SOLAR_SYSTEMS[ship.systemId].name,
                                spawnX: ship.x, spawnY: ship.y, spawnZ: ship.z,
                                planetCities: citiesForSystem(ship.systemId, ship.token),
                            }));
                        }
                        return;
                    }

                    if (data.name) ship.name = data.name;

                    if (typeof data.token === 'string' && data.token.length >= 8) {
                        expulsaSesionVieja(data.token, socket);
                        const vistoAntes = (Persist.cargaFicha(data.token) || {}).visto || 0;
                        socket.token = data.token;
                        ship.token = data.token;
                        const sistemaAntes = ship.systemId;
                        const restaurada = Persist.aplicaFicha(data.token, ship);
                        Novato.alEntrar(ship, !restaurada);
                        if (restaurada) {
                            ctx.asegurarSistemaDe(ship);
                            migraNaveRetirada(ship, socket);
                            syncHeadingFromAngles(ship);
                            restauraHangar(ship);
                            console.log(`[PERSISTENCIA] ${ship.name} recupera su partida `
                                + `en ${ship.systemId} con ${Math.floor(ship.credits || 0)} creditos`);

                            if (ship.systemId !== sistemaAntes) {
                                socket.playerSystemId = ship.systemId;
                                socket.send(JSON.stringify({
                                    type: 's_system_changed',
                                    systemId: ship.systemId,
                                    systemName: SOLAR_SYSTEMS[ship.systemId].name,
                                    spawnX: ship.x, spawnY: ship.y, spawnZ: ship.z,
                                    planetCities: citiesForSystem(ship.systemId, ship.token),
                                }));
                            }
                        } else {
                            console.log(`[PERSISTENCIA] ${ship.name} es un piloto nuevo`);
                        }
                        ropaAlEntrar(socket, ship);
                        Persist.anotaFicha(data.token, ship);
                        Chat.alEntrar(ship, socket, vistoAntes);
                        Grupos.alEntrar(ship, socket);
                        Contenedores.alEntrar(ship);
                    }
                } else if (data.type === 'c_navigate' && (ship.isOnFoot || ship.isParked)) {
                    // A pie nadie pilota: un clic que se cuele (decorando la casa) no puede mandar la nave
                    // posada a ningun sitio. La despegaba, y al despegar el piloto perdia el "a pie".
                } else if (data.type === 'c_navigate') {
                    ship.followTargetId = null;
                    Formacion.termina(ship);
                    ship.targetX = Number(data.targetX);
                    ship.targetY = Number(data.targetY || 0);
                    ship.targetZ = Number(data.targetZ);
                    ship.isNavigating = true;
                    ship.isWarping = false;
                } else if (data.type === 'c_warp_to' && String(data.targetId || '').startsWith('ciudad:')) {
                    // CURVATURA HASTA UNA CIUDAD. En un planeta grande (Brumal
                    // Magna, 200 km) las ciudades estan a cientos de km unas de
                    // otras: en NAV serian 10-25 minutos. Se salta hasta 400 m
                    // por encima del techo atmosferico sobre la ciudad -mas
                    // abajo la reentrada cancelaria la curvatura- y desde ahi se
                    // baja a pedir pista. Rodeo.evita la lleva alrededor del
                    // planeta como a cualquier otro salto.
                    const cid = String(data.targetId).slice(7);
                    let planeta = null, ciudad = null;
                    for (const e of ships.values()) {
                        if (e.systemId !== ship.systemId || e.entityType !== 'planet') continue;
                        const c = (e.cities || []).find((x) => x.id === cid);
                        if (c) { planeta = e; ciudad = c; break; }
                    }
                    const fxW = Sistemas.fxDe(ship);
                    if (!ciudad) {
                        // Nada: una ciudad de otro sistema, o un id que no existe.
                    } else if (fxW && fxW.curvatura <= 0) {
                        sendToPlayer(ship.id, { type: 's_sistemas_niega', que: 'curvatura' });
                    } else if (ship.isLanded || findPlanetWithin(ship, ATMO_CEILING)) {
                        // Dentro del aire la curvatura se cancela sola en el
                        // primer tic (bucle.js, REENTRADA): mejor decirlo.
                        sendToPlayer(ship.id, { type: 's_social_aviso',
                            texto: `Para saltar a ${ciudad.name} sube por encima de ${Math.round(ATMO_CEILING / 100) / 10} km: dentro de la atmósfera la curvatura no arranca.` });
                    } else {
                        // Y por encima del aire MAS ALTO del planeta: el tramo final
                        // pasa sobre colinas de hasta ~1,8 km, donde el aire llega
                        // mas arriba que sobre la ciudad (ver planetasDeSistema).
                        const pr = planeta.radius || 7000.0;
                        const r = Math.max((ciudad.deckRadius || getGroundRadius(planeta, ciudad.nx, ciudad.ny, ciudad.nz))
                            + ATMO_CEILING + 400.0, pr + Terrain.H_MAX * Terrain.amplitud(pr) + ATMO_CEILING + 300.0);
                        ship.manualFlight = false;
                        ship.followTargetId = null;
                        Formacion.termina(ship);
                        ship.targetX = planeta.x + ciudad.nx * r;
                        ship.targetY = planeta.y + ciudad.ny * r;
                        ship.targetZ = planeta.z + ciudad.nz * r;
                        const dx = ship.targetX - ship.x, dy = ship.targetY - ship.y, dz = ship.targetZ - ship.z;
                        const dist = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
                        ship.rotY = (Math.atan2(dx / dist, dz / dist) * 180) / Math.PI;
                        ship.rotX = (Math.atan2(dy, Math.max(0.1, Math.sqrt(dx * dx + dz * dz))) * 180) / Math.PI;
                        ship.isWarping = true;
                        ship.isNavigating = true;
                        ship.warpLargo = true;
                        ship.speed = ship.warpSpeed * (fxW ? Math.max(0.2, fxW.curvatura) : 1);
                        console.log(`[WARP INICIO] ${ship.name} salta a la ciudad ${ciudad.name} de ${planeta.name} | Dist: ${dist.toFixed(0)}m`);
                    }
                } else if (data.type === 'c_warp_to') {
                    var targetEnt = ships.get(data.targetId);
                    const fxW = Sistemas.fxDe(ship);
                    if (fxW && fxW.curvatura <= 0) {
                        // Sin impulsor de curvatura no hay viaje rapido.
                        sendToPlayer(ship.id, { type: 's_sistemas_niega', que: 'curvatura' });
                    } else if (targetEnt && targetEnt.systemId === ship.systemId) {
                        ship.manualFlight = false;
                        ship.followTargetId = null;
                        Formacion.termina(ship);
                    
                        const dx = targetEnt.x - ship.x;
                        const dy = targetEnt.y - ship.y;
                        const dz = targetEnt.z - ship.z;
                        const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);
                    
                        // Para un planeta hay que llegar JUSTO POR ENCIMA de la
                        // atmosfera. Apuntar a radio+120 dejaba el destino dentro
                        // del relieve, y como entrar en atmosfera cancela la
                        // curvatura, cada warp era un salto de unos metros que
                        // habia que repetir una y otra vez.
                        let stopOffset = 25.0;
                        if (targetEnt.entityType === 'planet') {
                            const pr = targetEnt.radius || 7000.0;
                            // Radio del terreno en la direccion por la que se llega.
                            const adx = ship.x - targetEnt.x;
                            const ady = ship.y - targetEnt.y;
                            const adz = ship.z - targetEnt.z;
                            const ad = Math.sqrt(adx * adx + ady * ady + adz * adz) || 1.0;
                            const floor = getGroundRadius(targetEnt, adx / ad, ady / ad, adz / ad);
                            stopOffset = floor + ATMOSPHERE_THICKNESS + Ajustes.valor('curvatura_margen_orbita');
                        }
                    
                        if (dist <= stopOffset + 5.0) {
                            console.log(`[WARP] ${ship.name} ya esta en las inmediaciones de ${targetEnt.name}`);
                        }

                        if (dist > stopOffset + 5.0) {
                            const dirX = dx / dist;
                            const dirY = dy / dist;
                            const dirZ = dz / dist;
                        
                            ship.targetX = targetEnt.x - dirX * stopOffset;
                            ship.targetY = targetEnt.y - dirY * stopOffset;
                            ship.targetZ = targetEnt.z - dirZ * stopOffset;
                        
                            ship.rotY = (Math.atan2(dirX, dirZ) * 180) / Math.PI;
                            const horizDist = Math.sqrt(dx * dx + dz * dz);
                            ship.rotX = (Math.atan2(dy, Math.max(0.1, horizDist)) * 180) / Math.PI;
                        
                            ship.isWarping = true;
                            ship.isNavigating = true;
                            // Curvatura larga (bucle.js) para TODO destino: desde el
                            // wipe todos los planetas pasan de 70 km, y a 250 m/s
                            // fijos rodear uno para ir a un evento, una estacion o
                            // una nave eran 20 minutos. Los ultimos 3 km, igual que antes.
                            ship.warpLargo = true;
                            ship.speed = ship.warpSpeed * (fxW ? Math.max(0.2, fxW.curvatura) : 1);
                            console.log(`[WARP INICIO] ${ship.name} salta a ${targetEnt.name} (${targetEnt.entityType}) | Pos: (${ship.x.toFixed(1)}, ${ship.y.toFixed(1)}, ${ship.z.toFixed(1)}) -> Target: (${ship.targetX.toFixed(1)}, ${ship.targetY.toFixed(1)}, ${ship.targetZ.toFixed(1)}) | Pitch: ${ship.rotX.toFixed(1)}° Yaw: ${ship.rotY.toFixed(1)}° | Dist: ${dist.toFixed(1)}m`);
                        }
                    }
                } else if (data.type === 'c_mapa_galaxia') {
                    ctx.enviaMapa(ship, socket);
                } else if (data.type === 'c_salto') {
                    ctx.pideSalto(ship, socket, data.destino);
                } else if (data.type === 'c_salto_palanca') {
                    ctx.tiraPalanca(ship, socket);
                } else if (data.type === 'c_salto_cancela') {
                    ctx.cancelaSalto(ship, socket, 'piloto');
                } else if (data.type === 'c_jump_gate') {
                    var gateEnt = ships.get(data.gateId);
                    if (gateEnt && gateEnt.entityType === 'stargate' && gateEnt.targetSystem) {
                        const distToGate = Math.sqrt(Math.pow(ship.x - gateEnt.x, 2) + Math.pow(ship.y - gateEnt.y, 2) + Math.pow(ship.z - gateEnt.z, 2));
                    
                        if (distToGate <= 60.0) {
                            const newSystem = gateEnt.targetSystem;
                            // Junto a la puerta de llegada del otro lado.
                            let llegada = { x: 0, y: 0, z: 0 };
                            for (const ent of SOLAR_SYSTEMS[newSystem].entities) {
                                if (ent.type === 'stargate') {
                                    llegada = { x: ent.x + 30, y: ent.y, z: ent.z + 30 };
                                    break;
                                }
                            }
                            ctx.cambiaDeSistema(ship, socket, newSystem, llegada, 'PUERTA ESTELAR');
                        }
                    }
                } else if (data.type === 'c_mine_asteroid') {
                    var targetEnt = ships.get(data.targetId);
                    if (targetEnt && targetEnt.systemId === ship.systemId) {
                        if (targetEnt.entityType === 'asteroid') {
                            ship.isMining = !ship.isMining;
                            ship.miningTargetId = ship.isMining ? targetEnt.id : null;
                            ship._avisoCapMineria = false;
                            console.log(`[MINERIA] ${ship.name} estado de minería: ${ship.isMining} en asteroide ${targetEnt.name}`);
                        } else if (targetEnt.entityType === 'planet') {
                            // Item 14.3: hace falta estar posado, no solo
                            // sobrevolando. Antes esto fallaba en silencio si
                            // el jugador lo intentaba sin aterrizar.
                            if (ship.isLanded && ship.landedOnId === targetEnt.id) {
                                ship.isMiningPlanet = !ship.isMiningPlanet;
                                ship.planetMiningTargetId = ship.isMiningPlanet ? targetEnt.id : null;
                                ship._avisoCapMineria = false;
                                console.log(`[MINERIA PLANETARIA] ${ship.name} estado minero planetario: ${ship.isMiningPlanet} en bioma ${ship.currentBiome}`);
                            } else {
                                avisaMineriaDetenida(ship, 'no_posado');
                            }
                        }
                    }
                } else if (data.type === 'c_approach') {
                    Formacion.termina(ship);
                    ship.isWarping = false;
                    ship.followTargetId = data.targetId;
                } else if (data.type === 'c_formacion') {
                    // Volar al costado de otra nave e imitarla (formacion.js).
                    const motivo = Formacion.empieza(ship, ships.get(data.targetId), data.distance, ships.values());
                    sendToPlayer(ship.id, motivo
                        ? { type: 's_formacion', estado: 'rechazada', motivo }
                        : { type: 's_formacion', estado: 'uniendose', targetId: data.targetId,
                            distance: ship.formacionDist });
                } else if (data.type === 'c_stop') {
                    ship.isNavigating = false;
                    ship.isWarping = false;
                    ship.isMining = false;
                    ship.landingMode = false;
                    ship.climbMode = false;
                    ship.followTargetId = null;
                    Formacion.termina(ship);
                    ship.inYaw = 0;
                    ship.inPitch = 0;
                    ship.inRoll = 0;
                    ship.inThrottle = 0;
                    ship.inLift = 0;
                    ship.inStrafe = 0;
                    ship.speed = 0;
                    // Con el IFCS la velocidad es un vector con inercia: ponerla a
                    // cero no para nada. Se frena con todo hasta quedar quieta.
                    ship.fullStop = true;
                } else if (data.type === 'c_flight_input' && ship.isOnFoot) {
                    // A pie no se vuela: los mandos que lleguen (la W de
                    // caminar, si el cliente aun los manda) no mueven la nave.
                    ship.inYaw = 0; ship.inPitch = 0; ship.inRoll = 0;
                    ship.inThrottle = 0; ship.inLift = 0; ship.inStrafe = 0;
                    ship.inBoost = false; ship.inFreno = false;
                } else if (data.type === 'c_flight_input') {
                    // La navegacion es manual siempre: no hay condicion de
                    // cercania. Cualquier entrada cancela los automatismos,
                    // que quedan reservados a la formacion, seguir y acercarse.
                    const cl = (v) => Math.max(-1, Math.min(1, Number(v) || 0));
                    ship.inYaw = cl(data.yaw);
                    ship.inPitch = cl(data.pitch);
                    ship.inRoll = cl(data.roll);
                    ship.inThrottle = cl(data.throttle);
                    ship.inLift = cl(data.lift);
                    ship.inStrafe = cl(data.strafe);
                    ship.inBoost = !!data.boost;
                    ship.inFreno = !!data.brake;
                    if (!ship.ifcsCola) ship.ifcsCola = [];
                    ship.ifcsCola.push({
                        t: Date.now(),
                        seq: Number.isFinite(Number(data.seq)) ? Number(data.seq) : 0,
                        m: {
                            cabeceo: ship.inPitch, guinada: ship.inYaw, alabeo: ship.inRoll,
                            adelante: ship.inThrottle, lateral: ship.inStrafe, vertical: ship.inLift,
                            boost: ship.inBoost, freno: ship.inFreno,
                        },
                    });
                    if (ship.ifcsCola.length > 40) ship.ifcsCola.splice(0, ship.ifcsCola.length - 40);
                    if (data.full_stop) {
                        ship.fullStop = true;
                    } else if (ship.inThrottle !== 0) {
                        ship.fullStop = false;
                    }

                    // Con zona muerta: el residuo del raton al decaer no debe
                    // contar como orden del piloto, o cancelaria la formacion en
                    // el mismo instante de activarla.
                    const dzi = (v) => (Math.abs(v) < FLY_DEADZONE ? 0 : v);
                    const anyInput = dzi(ship.inYaw) !== 0 || dzi(ship.inPitch) !== 0
                        || dzi(ship.inRoll) !== 0 || dzi(ship.inThrottle) !== 0
                        || dzi(ship.inLift) !== 0 || dzi(ship.inStrafe) !== 0;

                    if (anyInput) {
                        Grupos.mandosDelPiloto(ship);
                        if (ship.formacionId || ship.followTargetId
                                || ship.landingMode || ship.climbMode || ship.isNavigating) {
                            console.log(`[MANDOS] ${ship.name} cancela el modo automatico`);
                        }
                        Formacion.termina(ship);
                        ship.followTargetId = null;
                        ship.landingMode = false;
                        ship.colaAterrizaje = null;
                        ship.climbMode = false;
                        ship.isNavigating = false;
                        // Despegar es dar gas o empuje vertical... salvo en
                        // una ciudad. Alli la nave esta en el fondo del
                        // hangar, y salir de ahi es subir en el ascensor: con
                        // el gas se colaba por el techo y aparecia en la
                        // pista de golpe. De un hangar se sale con [L].
                        // Y con los motores al 100 %, como el [L].
                        if (Lift.despegaConGas(ship) && Motores.listos(ship)
                                && (ship.inThrottle > 0.05 || ship.inLift > 0.05
                                    || Math.abs(ship.inStrafe) > 0.05)) {
                            ship.isLanded = false;
                            ship.landedOnId = null;
                        }
                    }
                } else if (data.type === 'c_flight_release') {
                    ship.inYaw = 0; ship.inPitch = 0; ship.inRoll = 0;
                    ship.inThrottle = 0; ship.inLift = 0;
                    ship.inStrafe = 0; ship.inBoost = false; ship.inFreno = false;
                } else if (data.type === 'c_ifcs') {
                    // --- ORDENES AL IFCS: teclado hoy, botones de cabina mañana ---
                    //
                    // Todas pasan por aqui y por aplicaOrdenIFCS, y el estado
                    // resultante viaja en cada world_state (ifcs): la cabina
                    // enseña lo que dice el servidor, no lo que cree haber pulsado.
                    aplicaOrdenIFCS(ship, String(data.orden || ''), data.valor);
                } else if (data.type === 'c_ifcs_perfil') {
                    // Los numeros de la clase de nave, para que el cliente
                    // prediga con los MISMOS que usa el servidor.
                    socket.send(JSON.stringify({
                        type: 's_ifcs_perfil',
                        shipModel: ship.shipModel || 'scout',
                        perfil: perfilIFCS(ship),
                    }));
                } else if (data.type === 'c_land') {
                    // Descenso vertical hacia el punto de terreno o cubierta de ciudad bajo la nave.
                    //
                    // Solo desde LANDING_ARM_ALTITUDE. El servidor lo vuelve a
                    // comprobar aunque el cliente ya apague el boton: la
                    // autoridad de donde se puede aterrizar es suya.
                    const planet = findPlanetToLand(ship);
                    if (planet) {
                        const dx = ship.x - planet.x;
                        const dy = ship.y - planet.y;
                        const dz = ship.z - planet.z;
                        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
                        if (d > 0.001) {
                            let nx = dx / d, ny = dy / d, nz = dz / d;

                            // Si estamos dentro del área urbana de una ciudad, guiar hacia el centro de su cubierta
                            const city = Cities.townAtDirection(planet.cities, nx, ny, nz, planet.radius || 7000.0);
                            if (city) {
                                nx = city.nx;
                                ny = city.ny;
                                nz = city.nz;
                            }

                            const floor = getGroundRadius(planet, nx, ny, nz);
                            const target = floor + LANDING_CLEARANCE;

                            // A la boca del hangar se baja por turnos (hangar_ciudad.js): con otras antes en la
                            // cola, esta espera en el aire y se le dice su puesto. Queda apuntada: cuando le toque,
                            // la nave baja sola (juego/bucle.js, colaAterrizaje), sin tener que volver a pedirlo.
                            ship.colaAterrizaje = null;
                            if (city) {
                                const rp = HangarC.reserva(city.id, ship, Date.now());
                                // La torre se entera: autoriza, o pone en espera.
                                Torre.aterrizajeAuto(ship, city, rp.ok);
                                if (!rp.ok) {
                                    ship.colaAterrizaje = { ciudadId: city.id, desde: Date.now(),
                                        x: planet.x + nx * target, y: planet.y + ny * target, z: planet.z + nz * target };
                                    socket.send(JSON.stringify({ type: 's_land_denied', motivo: rp.motivo, ciudad: city.name,
                                        espera: rp.espera, puesto: rp.puesto || 0 }));
                                    IANave.evento(ship, 'aterrizaje_denegado');
                                    return;
                                }
                            }

                            ship.targetX = planet.x + nx * target;
                            ship.targetY = planet.y + ny * target;
                            ship.targetZ = planet.z + nz * target;
                            ship.isNavigating = false;
                            ship.isWarping = false;
                            ship.isMining = false;
                            ship.landingMode = true;
                            ship.followTargetId = null;
                            Formacion.termina(ship);
                            console.log(`[APROXIMACION] ${ship.name} inicia descenso sobre ${city ? city.name : planet.name}`);
                        }
                    }
                } else if (data.type === 'c_disembark') {
                    // Bajarse a caminar: en el hangar de una ciudad
                    // (ModoAPie.gd/PilotoAPie.gd), en una estacion o en campo
                    // abierto sobre un planeta (el desembarco mas antiguo,
                    // HangarInterior.gd/PilotFPSController.gd), o EN PLENO
                    // VUELO -sin estar posada en nada-. Los tres primeros
                    // caminos son visuales -el servidor no conoce ni el hangar
                    // de la ciudad ni la losa que planta el desembarco en
                    // estacion/campo abierto-, asi que solo hace falta
                    // garantizar que la nave este de verdad posada en algo
                    // (`isLanded`) o ya aparcada (`isParked`, ver abajo); no
                    // hace falta exigir ademas `landedCityId`, que solo se
                    // rellena al posarse sobre la plataforma concreta de una
                    // ciudad.
                    // Con el piloto a pie ninguna orden de vuelo sigue en pie: una navegacion que se colara
                    // antes (un clic decorando la casa) tenia a la nave aparcada dando vueltas sin parar.
                    ship.isNavigating = false;
                    ship.followTargetId = null;
                    ship.footInt = null; ship.footTren = null;
                    Formacion.termina(ship);
                    if (ship.isParked) {
                        ship.speed = 0; ship.targetSpeed = 0;
                        ship.vx = 0; ship.vy = 0; ship.vz = 0;
                    }
                    // NAVES_TEST_POSADO: solo para los bancos, que no pueden aterrizar de verdad.
                    if (!ship.isLanded && !ship.isParked && process.env.NAVES_TEST_POSADO !== '1') {
                        // Bajarse sin estar posada en nada: la unica forma de
                        // que el interior (una foto fija tomada al entrar, ver
                        // NaveInterior.gd) no quede desincronizado del casco es
                        // que la nave deje de moverse DEL TODO. `isParked`
                        // saca a la nave entera del bucle de vuelo manual (ver
                        // `autoMode` mas arriba, mismo mecanismo que motores
                        // apagados) hasta que su piloto vuelva a subir.
                        ship.isWarping = false;
                        ship.isNavigating = false;
                        Formacion.termina(ship);
                        ship.followTargetId = null;
                        ship.landingMode = false;
                        ship.climbMode = false;
                        ship.speed = 0; ship.targetSpeed = 0;
                        ship.vx = 0; ship.vy = 0; ship.vz = 0;
                        ship.inYaw = 0; ship.inPitch = 0; ship.inRoll = 0;
                        ship.inThrottle = 0; ship.inLift = 0;
                        ship.isParked = true;
                        console.log(`[APARCADA] ${ship.name} se detiene en pleno vuelo para que el piloto camine dentro`);
                    }
                    if (ship.isLanded || ship.isParked || process.env.NAVES_TEST_POSADO === '1') {
                        ship.isOnFoot = true;
                        // Bajar de nuevo tras caer junto a una base (juego/bases.js):
                        // de una pieza otra vez.
                        if (!ship.enEstacion) { ship.muertoPie = false; ship.saludPie = ctx.SALUD_PIE; }
                        ship.footX = numFinito(data.x, 0);
                        ship.footY = numFinito(data.y, 0);
                        ship.footZ = numFinito(data.z, 0);
                        ship.footHeadingX = numFinito(data.headingX, 0);
                        ship.footHeadingY = numFinito(data.headingY, 0);
                        ship.footHeadingZ = numFinito(data.headingZ, 1);
                        ship.footUpX = numFinito(data.upX, 0);
                        ship.footUpY = numFinito(data.upY, 1);
                        ship.footUpZ = numFinito(data.upZ, 0);
                        ship.footEscala = Math.max(0.05, Math.min(20, numFinito(data.escala, 1)));
                        // En pleno vuelo no hay afuera: el piloto esta dentro de
                        // su nave, que es donde dice el servidor y no donde la
                        // pintaba el cliente (va por detras a cierta velocidad).
                        if (ship.isParked && !ship.isLanded) {
                            ship.footX = ship.x; ship.footY = ship.y; ship.footZ = ship.z;
                        }
                        if (data.look !== undefined) ponLook(ship, socket, String(data.look));
                        else if (data.atuendo !== undefined) ponAtuendoEntero(ship, socket, nombreAtuendo(data.atuendo));
                    }
                } else if (data.type === 'c_estacion_entra') {
                    entraEnEstacion(socket, ship, String(data.evId || ''));
                    if (ship.enEstacion) Novato.hito(ship, 'primera_estacion');
                } else if (data.type === 'c_cueva_cofre') {
                    // El cofre de la guarida de una cueva (juego/cuevas.js).
                    ctx.abreCofre(socket, ship);
                } else if (data.type === 'c_base_entra') {
                    // El interior de una base del desierto (juego/bases.js).
                    ctx.entraEnBase(socket, ship, String(data.baseId || ''));
                } else if (data.type === 'c_estacion_sale') {
                    saleDeEstacion(ship, 'salida', true);
                } else if (data.type === 'c_estacion_caja') {
                    abreCajaEstacion(socket, ship, String(data.cajaId || ''));
                } else if (data.type === 'c_estacion_puerta') {
                    abrePuertaEstacion(socket, ship, String(data.id || ''));
                } else if (data.type === 'c_inventario') {
                    enviaInventario(socket, ship);
                } else if (data.type === 'c_inv_mueve') {
                    Inventario.mueve(invDe(ship), Math.floor(Number(data.de)), Math.floor(Number(data.a)));
                    enviaInventario(socket, ship);
                } else if (data.type === 'c_inv_tira') {
                    const i = Math.floor(Number(data.hueco));
                    if (i >= 0 && i < Ajustes.valor('mochila_huecos')) Inventario.saca(invDe(ship), i);
                    enviaInventario(socket, ship);
                } else if (data.type === 'c_inv_equipa') {
                    equipaDesdeInventario(ship, Math.floor(Number(data.hueco)));
                    enviaInventario(socket, ship);
                } else if (data.type === 'c_inv_vende') {
                    vendeDeInventario(socket, ship, Math.floor(Number(data.hueco)), data.n);
                } else if (data.type === 'c_armeria' || data.type === 'c_armeria_compra') {
                    // --- ARMERIA (server/armeria.js) ---
                    // Como la tienda de decoracion: solo posado en una ciudad, y
                    // el precio sale de la tabla, nunca del cliente.
                    let r = null;
                    if (data.type === 'c_armeria_compra') {
                        if (!landedCityOf(ship) && process.env.NAVES_TEST_TIENDA !== '1') {
                            r = { ok: false, motivo: 'Solo se compra posado en una ciudad.' };
                        } else {
                            r = Armeria.compra(ship, invDe(ship), String(data.id || ''), data.veces);
                            if (r.ok) {
                                guardaFichaDe(ship);
                                console.log(`[ARMERIA] ${ship.name} compra ${r.unidades} x ${r.objeto} por ${r.coste}`);
                            }
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_armeria', ofertas: Armeria.lista(), credits: Math.floor(ship.credits || 0),
                        resultado: r ? { ok: !!r.ok, motivo: r.motivo || '', nombre: r.nombre || '', coste: r.coste || 0 } : null,
                    }));
                    if (r && r.ok) enviaInventario(socket, ship);
                } else if (data.type === 'c_chatarrero' || data.type === 'c_chatarrero_compra' || data.type === 'c_chatarrero_vende') {
                    // --- EL CHATARRERO DE LOS PUEBLOS (server/chatarrero.js) ---
                    // Solo a pie en la tienda de un pueblo (dentro o en el
                    // mostrador de la calle): lo mira locales_pueblo.js.
                    const aqui = LocalesPueblo.donde(ships, ship, 'tienda');
                    const inv = invDe(ship);
                    let r = null;
                    if (!aqui) r = { ok: false, motivo: 'Aquí no hay a quién venderle nada.' };
                    else if (data.type === 'c_chatarrero_compra') r = Chatarrero.compra(ship, inv, String(data.id || ''), data.veces);
                    else if (data.type === 'c_chatarrero_vende') r = Chatarrero.vende(ship, inv, Math.floor(Number(data.hueco)), data.n);
                    if (r && r.ok) {
                        guardaFichaDe(ship);
                        console.log(`[CHATARRERO] ${ship.name} ${r.accion === 'compra' ? 'compra' : 'vende'} ${r.unidades} x ${r.id} por ${r.coste || r.pago}`);
                    }
                    socket.send(JSON.stringify(Object.assign({
                        type: 's_chatarrero', aqui: !!aqui, puestoId: aqui ? aqui.puesto.id : '', credits: Math.floor(ship.credits || 0),
                        resultado: r ? { ok: !!r.ok, accion: r.accion || '', motivo: r.motivo || '', nombre: r.nombre || '', unidades: r.unidades || 0,
                            coste: r.coste || 0, pago: r.pago || 0 } : null,
                    }, Chatarrero.lista(inv))));
                    if (r && r.ok) enviaInventario(socket, ship);
                } else if (data.type === 'c_salvamento_accion') {
                    // Recoger un naufrago, registrar un punto de un pecio o abrir
                    // un alijo. El cliente pide; el SERVIDOR mira donde esta el
                    // piloto (a pie: footX/Y/Z) o la nave (amarizada) y decide.
                    const inc = Salvamento.busca(String(data.id || ''));
                    const planeta = inc ? ships.get(inc.planetId) : null;
                    let r = { ok: false, motivo: 'no_existe' };
                    if (inc && planeta && planeta.systemId === ship.systemId) {
                        const aPie = !!ship.isOnFoot && !ship.enEstacion;
                        const px = aPie ? ship.footX : ship.x, py = aPie ? ship.footY : ship.y, pz = aPie ? ship.footZ : ship.z;
                        const dx = px - planeta.x, dy = py - planeta.y, dz = pz - planeta.z;
                        const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
                        r = Salvamento.accion(planeta, inc, Math.floor(Number(data.idx)), ship, {
                            dir: [dx / d, dy / d, dz / d],
                            sobreMar: d - Mar.radioMar(planeta),
                            aPie,
                            amarizada: !aPie && ship.isLanded && !!ship.amarizada,
                            // Montado, la pose a pie va con el speeder (GarajeSpeeder.gd).
                            speeder: aPie && !!ship.speeder && ship.speeder.m === 1,
                            // La nave posada junto al amarre (el carguero a dos).
                            posada: !aPie && !!(ship.isLanded || process.env.NAVES_TEST_POSADO === '1'),
                        });
                    }
                    if (r.ok && r.esperando) {
                        // Desguace a dos: este papel ya esta; falta el otro.
                    } else if (r.ok && r.coop) {
                        MisionesGrupo.desguace(r, inc, ship);
                        ctx.difundeSalvamento(ship.systemId);
                        if (r.terminado) console.log('[SALVAMENTO] ' + inc.id + ' desguazado');
                    } else if (r.ok) {
                        if (r.botin) {
                            const inv = invDe(ship);
                            r.noCupo = [];
                            for (const b of r.botin) {
                                const queda = Inventario.mete(inv, b.id, b.n);
                                if (queda > 0) r.noCupo.push({ id: b.id, n: queda });
                            }
                            enviaInventario(socket, ship);
                            IANave.evento(ship, Salvamento.OCULTOS.has(inc.tipo) ? 'alijo_encontrado' : 'pecio_registrado');
                        } else {
                            IANave.evento(ship, 'naufrago_a_bordo');
                        }
                        guardaFichaDe(ship);
                        console.log(`[SALVAMENTO] ${ship.name}: ${inc.tipo} ${inc.id} #${r.elemento}${r.terminado ? ' (terminado)' : ''}`);
                        ctx.difundeSalvamento(ship.systemId);
                    }
                    socket.send(JSON.stringify(Object.assign({ type: 's_salvamento_resultado', id: String(data.id || ''),
                        idx: Number(data.idx), rescatados: ship.rescatados || 0 }, r)));
                } else if (data.type === 'c_inv_usa') {
                    usaDeInventario(socket, ship, Math.floor(Number(data.hueco)));
                } else if (data.type === 'c_world_full') {
                    // El cliente perdio el hilo de las diferencias: la proxima, foto completa.
                    socket.wsN = -1;
                } else if (data.type === 'c_latido') {
                    // La ida y vuelta: el cliente mide su latencia con esto y la
                    // manda en cada disparo (compensacion de latencia, armas_mano.js).
                    socket.send(JSON.stringify({ type: 's_latido', t: numFinito(data.t, 0) }));
                } else if (data.type === 'c_mano_dispara') {
                    manoDispara(socket, ship, data);
                } else if (data.type === 'c_mano_recarga') {
                    manoRecarga(socket, ship);
                } else if (data.type === 'c_estacion_bolsa') {
                    recogeBolsa(socket, ship, String(data.bolsaId || ''));
                } else if (data.type === 'c_bolsa_mira') {
                    ctx.miraBolsa(socket, ship, String(data.bolsaId || ''));
                } else if (data.type === 'c_bolsa_toma') {
                    ctx.tomaDeBolsa(socket, ship, String(data.bolsaId || ''), Math.floor(Number(data.idx)), data.n);
                } else if (data.type === 'c_bolsa_deja') {
                    ctx.dejaEnBolsa(socket, ship, String(data.bolsaId || ''), Math.floor(Number(data.hueco)));
                } else if (data.type === 'c_speeder') {
                    // El speeder de la bodega de la Freelancer (cliente:
                    // GarajeSpeeder.gd), fuera de la nave. Solo se guarda y se
                    // reparte para que los demas lo pinten: el servidor no
                    // simula nada. Fuera solo con el piloto a pie.
                    if (data.fuera && ship.isOnFoot) {
                        const n = (k, d, tope) => Math.max(-tope, Math.min(tope, numFinito(data[k], d)));
                        ship.speeder = {
                            x: numFinito(data.x, ship.x), y: numFinito(data.y, ship.y), z: numFinito(data.z, ship.z),
                            fx: n('fx', 0, 1), fy: n('fy', 0, 1), fz: n('fz', -1, 1),
                            ux: n('ux', 0, 1), uy: n('uy', 1, 1), uz: n('uz', 0, 1),
                            m: data.m ? 1 : 0, v: n('v', 0, 80), g: n('g', 0, 1), f: n('f', 0, 1),
                            a: n('a', 0, 1), c: n('c', 0, 1), p: n('p', 1, 1),
                            // Cuando llego (las carreras miden el tiempo entre avisos).
                            t: Date.now(),
                        };
                    } else {
                        ship.speeder = null;
                    }
                } else if (data.type === 'c_hitos_pide') {
                    // Los hitos a menos de Hitos.RADIO_ENVIO de un punto de un planeta de SU sistema
                    // (el cliente pide al moverse unos km). Como mucho uno cada 0,5 s.
                    const pl = ships.get(String(data.planeta || ''));
                    const ahora = Date.now();
                    const d = [Number(data.nx), Number(data.ny), Number(data.nz)];
                    const ld = Math.hypot(d[0], d[1], d[2]);
                    if (pl && pl.entityType === 'planet' && pl.systemId === ship.systemId && ld > 0.5 && isFinite(ld)
                            && !(ship._hitosPideT && ahora - ship._hitosPideT < 500)) {
                        ship._hitosPideT = ahora;
                        const dir = d.map((v) => v / ld);
                        const est = ship.hitos || {};
                        const lista = Hitos.cerca(pl, dir).map((h) => Hitos.paraCliente(pl, h, est[h.id]));
                        socket.send(JSON.stringify({ type: 's_hitos', planeta: pl.id, nx: dir[0], ny: dir[1], nz: dir[2], hitos: lista }));
                    }
                } else if (data.type === 'c_caminos_pide') {
                    // Los caminos de un planeta de SU sistema (caminos_mundo.js), enteros: el
                    // cliente los pide una vez al acercarse. Como mucho uno cada 2 s.
                    const pl = ships.get(String(data.planeta || ''));
                    const ahora = Date.now();
                    if (pl && pl.entityType === 'planet' && pl.systemId === ship.systemId
                            && !(ship._caminosPideT && ahora - ship._caminosPideT < 2000)) {
                        ship._caminosPideT = ahora;
                        socket.send(JSON.stringify({ type: 's_caminos', planeta: pl.id, red: CaminosMundo.paraCliente(pl) }));
                    }
                } else if (data.type === 'c_hito_accion') {
                    // Detectado/identificado (solo habla la IA), registrar o recoger (hitos_juego.js). El
                    // servidor mira donde esta el piloto (a pie: footX/Y/Z; si no, la nave).
                    const pl = ships.get(String(data.planeta || ''));
                    const h = pl && pl.entityType === 'planet' && pl.systemId === ship.systemId ? Hitos.porId(pl, data.id) : null;
                    const que = String(data.accion || '');
                    let r = { ok: false, motivo: 'no_existe' };
                    if (h) {
                        const aPie = !!ship.isOnFoot && !ship.enEstacion;
                        const sp = speederMontado(ship);
                        const px = sp ? null : (aPie ? ship.footX : ship.x), py = aPie ? ship.footY : ship.y, pz = aPie ? ship.footZ : ship.z;
                        let dir;
                        if (sp) dir = sp.dir;
                        else {
                            const dx = px - pl.x, dy = py - pl.y, dz = pz - pl.z;
                            const d = Math.hypot(dx, dy, dz) || 1;
                            dir = [dx / d, dy / d, dz / d];
                        }
                        r = HitosJuego.accion(pl, h, ship, que, { dir, aPie, speeder: !!sp,
                            posada: !aPie && !!(ship.isLanded || process.env.NAVES_TEST_POSADO === '1') });
                        if (r.ok) {
                            if (que === 'detectado') IANave.evento(ship, 'senal_detectada', { firma: require('../hitos_tipos').FIRMAS[r.firma] || r.firma, km: Math.max(1, Math.round(r.km)) });
                            else if (que === 'identificado') IANave.evento(ship, 'senal_identificada', { nombre: r.nombre });
                            else if (que === 'registrar') {
                                IANave.evento(ship, 'hito_descubierto', { nombre: r.nombre, creditos: r.pago });
                                guardaFichaDe(ship);
                                console.log(`[HITOS] ${ship.name}: registra ${h.id} (${h.tipo})${r.primero ? ' — el primero' : ''}`);
                            } else if (que === 'recoger') {
                                const inv = invDe(ship);
                                r.noCupo = [];
                                for (const b of r.botin) {
                                    const queda = Inventario.mete(inv, b.id, b.n);
                                    if (queda > 0) r.noCupo.push({ id: b.id, n: queda });
                                }
                                enviaInventario(socket, ship);
                                IANave.evento(ship, 'hito_botin');
                                guardaFichaDe(ship);
                            }
                        }
                    }
                    socket.send(JSON.stringify(Object.assign({ type: 's_hito', id: String(data.id || ''), accion: que,
                        creditos: ship.credits }, r)));
                } else if (data.type === 'c_prospeccion_estado') {
                    socket.send(JSON.stringify(Object.assign({ type: 's_prospeccion', accion: 'estado', ok: true },
                        estadoProspeccion(ship))));
                } else if (data.type === 'c_afloramiento') {
                    // Recoger un cristal pasando al lado con el speeder.
                    const m = speederMontado(ship);
                    let r = { ok: false, motivo: 'sin_speeder' };
                    const y = m ? (m.planeta.deposits || []).find((d) => d.id === String(data.dep || '')) : null;
                    if (m && !y) r = { ok: false, motivo: 'no_existe' };
                    if (y) {
                        r = Prospeccion.recoge(m.planeta, y, Math.floor(Number(data.i)), ship, m.dir, Date.now());
                        if (r.ok) {
                            Yacimientos.marcaSucio();
                            guardaFichaDe(ship);
                            ctx.difundeYacimientos(m.planeta);
                            console.log(`[PROSPECCION] ${ship.name} recoge ${r.n}u de ${r.mineral} (parrilla ${r.carga}/${Prospeccion.CARGA_SPEEDER})`);
                        }
                    }
                    socket.send(JSON.stringify(Object.assign({ type: 's_prospeccion', accion: 'recoge',
                        dep: String(data.dep || ''), i: Math.floor(Number(data.i)) }, r, estadoProspeccion(ship))));
                } else if (data.type === 'c_sondeo') {
                    // Clavar la sonda en un yacimiento: informe y baliza.
                    const m = speederMontado(ship);
                    let r = { ok: false, motivo: 'sin_speeder' };
                    const y = m ? (m.planeta.deposits || []).find((d) => d.id === String(data.dep || '')) : null;
                    if (m && !y) r = { ok: false, motivo: 'no_existe' };
                    if (y) {
                        r = Prospeccion.sondea(m.planeta, y, ship, m.dir, m.vel);
                        JuegoIndustria.alSondear(ship, r);
                        if (r.ok && r.nuevo) {
                            Novato.hito(ship, 'primer_sondeo');
                            guardaFichaDe(ship);
                            console.log(`[PROSPECCION] ${ship.name} sondea ${y.name}: +${r.pago} creditos`);
                        }
                    }
                    socket.send(JSON.stringify(Object.assign({ type: 's_prospeccion', accion: 'sondeo',
                        dep: String(data.dep || ''), credits: Math.floor(ship.credits || 0) }, r, estadoProspeccion(ship))));
                } else if (data.type === 'c_speeder_descarga') {
                    // Al guardar el speeder: la parrilla, a la bodega de la nave.
                    let r = { ok: false, motivo: 'no_a_pie' };
                    if (ship.isOnFoot) {
                        r = Object.assign({ ok: true }, Prospeccion.descarga(ship));
                        guardaFichaDe(ship);
                        console.log(`[PROSPECCION] ${ship.name} descarga ${JSON.stringify(r.movido)} (quedan ${r.queda})`);
                    }
                    socket.send(JSON.stringify(Object.assign({ type: 's_prospeccion', accion: 'descarga',
                        cargoUsed: ctx.cargoUsed(ship), cargoCapacity: ship.cargoCapacity || 0 }, r, estadoProspeccion(ship))));
                } else if (data.type === 'c_board') {
                    ship.speeder = null;
                    // Volver a subir a la nave. La nave nunca se movio -su
                    // x/y/z de siempre siguio siendo la verdad todo este
                    // tiempo-, asi que aqui no hay nada que reconciliar.
                    //
                    // Si solo estaba APARCADA (nunca aterrizo de verdad), subir
                    // es exactamente el momento de "despegar": se suelta la
                    // bandera ya, no se espera a que se mueva. Quien este de
                    // visita dentro se queda: viaja con la nave (juego/a_bordo.js).
                    ship.isParked = false;
                    ship.isOnFoot = false;
                    ship.footInt = null; ship.footTren = null;
                    ship.transpaleta = false;
                } else if (data.type === 'c_atuendo') {
                    // El probador (MenuAtuendo.gd). Es solo aspecto: se guarda
                    // en la nave -y en el pasajero si esta de visita- para que
                    // los demas lo vean vestido asi.
                    // Ahora la ropa se compra: un conjunto entero solo si es tuyo.
                    ponAtuendoEntero(ship, socket, nombreAtuendo(data.atuendo));
                } else if (data.type === 'c_look') {
                    // El probador por prendas: lo que se lleva, mezclado.
                    ponLook(ship, socket, String(data.look || ''));
                } else if (data.type === 'c_ropa_compra') {
                    // Comprar una prenda o un conjunto entero. Como la tienda de
                    // decoracion: solo en una ciudad, y el precio es el del
                    // catalogo, nunca el del cliente.
                    let r;
                    const enCiudad = landedCityOf(ship) || process.env.NAVES_TEST_TIENDA === '1';
                    if (!enCiudad) {
                        r = { ok: false, motivo: 'no_estas_en_ciudad' };
                    } else {
                        r = Ropa.compra(ship, { id: data.id, conjunto: data.conjunto });
                        if (r.ok) {
                            guardaFichaDe(ship);
                            console.log(`[ROPA] ${ship.name} compra ${r.ids.join(', ')} por ${r.coste}`);
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_ropa_compra_result', ok: !!r.ok, motivo: r.motivo || '',
                        ids: r.ids || [], coste: r.coste || 0, credits: Math.floor(ship.credits || 0),
                    }));
                    if (r.ok) enviaRopa(socket, ship);
                } else if (data.type === 'c_pintura_compra' || data.type === 'c_pintura_pon') {
                    // Las libreas de la nave (pinturas.js): se compran y se
                    // cambian solo aterrizado en un astillero, al precio del
                    // catalogo. Ponerse una de las tuyas es gratis y no se
                    // guarda en disco al momento (ya lo hace el autoguardado):
                    // asi un cliente que cambie en bucle no frena el servidor.
                    const ciudad = landedCityOf(ship);
                    const enAstillero = (ciudad && ciudad.role === 'astillero') || process.env.NAVES_TEST_TIENDA === '1';
                    const id = typeof data.id === 'string' ? data.id : '';
                    let r;
                    if (!enAstillero) {
                        r = { ok: false, motivo: 'no_estas_en_astillero' };
                    } else if (data.type === 'c_pintura_compra') {
                        r = Pinturas.compra(ship, id);
                        if (r.ok) {
                            guardaFichaDe(ship);
                            console.log(`[PINTURA] ${ship.name} compra ${r.id} por ${r.coste}`);
                        }
                    } else {
                        r = Pinturas.pon(ship, id);
                    }
                    socket.send(JSON.stringify(Object.assign({
                        type: 's_pintura_result', orden: data.type === 'c_pintura_compra' ? 'compra' : 'pon',
                        ok: !!r.ok, motivo: r.motivo || '', id: r.id || '', coste: r.coste || 0,
                        credits: Math.floor(ship.credits || 0),
                    }, Pinturas.paraCliente(ship))));
                } else if (data.type === 'c_foot_pose') {
                    // Actualizacion periodica mientras se camina. De visita
                    // dentro de una nave ajena esto es la posicion (LOCAL al
                    // interior) del pasajero, no la del piloto -por eso se
                    // mira socket.pasajeroId ANTES que ship.isOnFoot-. Se
                    // ignora si el servidor no tiene registrado ninguno de
                    // los dos, para no revivir una posicion vieja.
                    if (socket.pasajeroId && ships.has(socket.pasajeroId)) {
                        const p = ships.get(socket.pasajeroId);
                        // Por si la nave anfitriona la tiene un jugador que no la ve
                        // aun: el marco del interior ya viaja en x/y/z.
                        p.footX = numFinito(data.x, p.footX);
                        p.footY = numFinito(data.y, p.footY);
                        p.footZ = numFinito(data.z, p.footZ);
                        p.footHeadingX = numFinito(data.headingX, p.footHeadingX);
                        p.footHeadingY = numFinito(data.headingY, p.footHeadingY);
                        p.footHeadingZ = numFinito(data.headingZ, p.footHeadingZ);
                        p.footUpX = numFinito(data.upX, p.footUpX);
                        p.footUpY = numFinito(data.upY, p.footUpY);
                        p.footUpZ = numFinito(data.upZ, p.footUpZ);
                        // La linterna (LinternaPiloto.gd) y hacia donde apunta.
                        p.footLuz = !!data.luz;
                        p.footCab = Math.max(-1.6, Math.min(1.6, numFinito(data.cab, 0)));
                    } else if (ship.isOnFoot && data.int) {
                        // Caminando por dentro de SU nave: la pose va en el marco
                        // del interior (NaveInterior), y aparte. footX/Y/Z siguen
                        // siendo la nave -lo que miran las cajas, el taller y la
                        // bodega para "a pie junto a ella"-. Solo es para que la
                        // vean los que van de visita (y desde fuera, por la rampa).
                        const r2 = (v) => Math.round(numFinito(v, 0) * 100) / 100;
                        const r3 = (v) => Math.round(numFinito(v, 0) * 1000) / 1000;
                        ship.footInt = [r2(data.x), r2(data.y), r2(data.z), r3(data.headingX), r3(data.headingY), r3(data.headingZ)];
                        ship.footTren = null;
                        ship.footArma = '';
                        ship.footLuz = !!data.luz;
                        ship.footCab = Math.max(-1.6, Math.min(1.6, numFinito(data.cab, 0)));
                    } else if (ship.isOnFoot) {
                        ship.footInt = null;
                        // Viajando en el subte: la pose tambien en el marco del tren (CiudadMetro.marco_tren), para
                        // que los demas cuelguen el avatar de su tren y no vaya a tirones detras del vagon.
                        if (typeof data.tren === 'string' && data.tren && Array.isArray(data.tl) && data.tl.length === 6) {
                            const r2t = (v) => Math.round(numFinito(v, 0) * 100) / 100;
                            const r3t = (v) => Math.round(numFinito(v, 0) * 1000) / 1000;
                            ship.footTren = [data.tren.slice(0, 80), r2t(data.tl[0]), r2t(data.tl[1]), r2t(data.tl[2]),
                                r3t(data.tl[3]), r3t(data.tl[4]), r3t(data.tl[5])];
                        } else {
                            ship.footTren = null;
                        }
                        // Nadando (1) o buceando (2), y hacia donde mira al
                        // bucear: lo usan los demas para la pose de nado.
                        const nado = Math.round(numFinito(data.nado, 0));
                        ship.footNado = nado === 1 || nado === 2 ? nado : 0;
                        ship.footCab = Math.max(-1.6, Math.min(1.6, numFinito(data.cab, 0)));
                        ship.footBuceo = Math.max(0, Math.min(300, numFinito(data.bu, 0)));
                        // El arma que lleva fuera (ArmaSuperficie): los demas
                        // le ven empuñarla, apuntando segun footCab.
                        ship.footArma = data.arma === 'Pistola' || data.arma === 'Rifle' ? data.arma : '';
                        // Agachado: la caja de impacto es mas baja, se apunta
                        // mejor y los guardias le ven peor (armas_mano.js).
                        ship.footAgacha = !!data.ag;
                        // La linterna (LinternaPiloto.gd); footCab dice hacia donde apunta.
                        ship.footLuz = !!data.luz;
                        ship.footX = numFinito(data.x, ship.footX);
                        ship.footY = numFinito(data.y, ship.footY);
                        ship.footZ = numFinito(data.z, ship.footZ);
                        ship.footHeadingX = numFinito(data.headingX, ship.footHeadingX);
                        ship.footHeadingY = numFinito(data.headingY, ship.footHeadingY);
                        ship.footHeadingZ = numFinito(data.headingZ, ship.footHeadingZ);
                        ship.footUpX = numFinito(data.upX, ship.footUpX);
                        ship.footUpY = numFinito(data.upY, ship.footUpY);
                        ship.footUpZ = numFinito(data.upZ, ship.footUpZ);
                    }
                } else if (data.type === 'c_entra_interior') {
                    // Entrar al interior de una nave ajena aterrizada, DE
                    // VISITA: crea la entidad ligera de pasajero (ver
                    // createPasajero). La propia nave no pasa por aqui -el
                    // dueno entra con su propio piloto, ya tiene slot a pie
                    // (HangarInterior.gd lo resuelve local, sin red)-.
                    const objetivo = ships.get(String(data.shipId || ''));
                    const clase = objetivo ? Naves.def(objetivo.shipModel) : null;
                    if (socket.pasajeroId) {
                        socket.send(JSON.stringify({ type: 's_entra_interior_result', ok: false, razon: 'Ya estás dentro de otra nave.' }));
                    } else if (!objetivo || (objetivo.entityType || 'ship') !== 'ship' || objetivo.id === ship.id) {
                        socket.send(JSON.stringify({ type: 's_entra_interior_result', ok: false, razon: 'Esa nave no existe.' }));
                    } else if (!clase || !clase.interior) {
                        socket.send(JSON.stringify({ type: 's_entra_interior_result', ok: false, razon: 'Esa nave no tiene interior.' }));
                    // NAVES_TEST_POSADO: solo para los bancos, que no pueden aterrizar de verdad.
                    // isParked: la nave anfitriona esta aparcada en pleno vuelo
                    // -su piloto se bajo a caminar dentro-, tan inmovil como
                    // una aterrizada (ver el comentario grande junto al campo
                    // `isParked`), asi que entrar de visita es igual de seguro.
                    } else if (!(objetivo.isLanded || objetivo.isParked || process.env.NAVES_TEST_POSADO === '1') || objetivo.guardada) {
                        socket.send(JSON.stringify({ type: 's_entra_interior_result', ok: false, razon: 'Solo se puede entrar con la nave aterrizada o aparcada.' }));
                    } else {
                        const pid = 'pasajero_' + (ctx.nextPasajeroId++);
                        ships.set(pid, createPasajero(pid, ship.name, ship.systemId, objetivo.id, ship.footAtuendo || '', ship.footLook || '',
                            ship.id, objetivo));
                        socket.pasajeroId = pid;
                        socket.send(JSON.stringify({ type: 's_entra_interior_result', ok: true, clase: clase.interior, pasajeroId: pid, shipId: objetivo.id }));
                        console.log(`[INTERIOR] ${ship.name} entra de visita en la nave de ${objetivo.name}`);
                    }
                } else if (data.type === 'c_sale_interior') {
                    if (socket.pasajeroId) {
                        // Bajandose lejos de donde subio (la nave ha viajado): su
                        // nave le sigue y queda posada al lado (juego/a_bordo.js).
                        // `lejos` lo dice el cliente, que ya ha decidido donde lo
                        // pone; el servidor solo lo hace si es verdad.
                        const p = ships.get(socket.pasajeroId);
                        let movida = false;
                        if (p && data.lejos) movida = ABordo.alBajar(p, ship);
                        ships.delete(socket.pasajeroId);
                        socket.pasajeroId = null;
                        socket.send(JSON.stringify({ type: 's_sale_interior_result', movida }));
                    }
                } else if (data.type === 'c_sell_cargo'
                        || data.type === 'c_sell_refinado'
                        || data.type === 'c_repair'
                        || data.type === 'c_repostar'
                        || data.type === 'c_upgrade_cargo'
                        || data.type === 'c_buy_module'
                        || data.type === 'c_buy_ship') {
                    // --- MERCADO DE CIUDAD ---
                    //
                    // Aqui es donde la mineria deja de ser un callejon sin
                    // salida. El precio lo pone el PAPEL de la ciudad, asi que
                    // a donde lleves el mineral importa.
                    //
                    // El servidor NO se fia de que el cliente diga estar
                    // posado: vuelve a comprobar la posicion contra la
                    // plataforma. Las reglas del trato viven en economy.js.
                    const ciudad = landedCityOf(ship);
                    let r;
                    // Con un contenedor ajeno a bordo la aduana no deja comerciar (contenedores.js).
                    const aduana = Contenedores.bloqueoMercado(ship);
                    if (!ciudad) {
                        r = { ok: false, reason: 'Hay que estar posado en la plataforma de una ciudad.' };
                    } else if (aduana) {
                        r = { ok: false, reason: aduana, razon: aduana };
                    } else if (data.type === 'c_sell_cargo') {
                        // La MISMA tabla que se le enseña al piloto: si se
                        // calculara aparte, un evento -o la propia oferta
                        // local- podria hacer que lo cobrado y lo anunciado no
                        // coincidieran.
                        const ahora = Date.now();
                        r = Economy.applySale(ship, ciudad.role, data.ore,
                            preciosDeCiudad(ship.systemId, ciudad.role, ciudad.id, ahora));
                        if (r.ok) {
                            for (const linea of r.desglose || []) {
                                // Cuenta contra la escasez de la ciudad, igual
                                // que lo que descarga un carguero: si trae
                                // mineral a una ciudad que lo necesita, la
                                // necesidad baja. Una bodega sobre un deficit
                                // de treinta apenas se nota, y eso es lo
                                // correcto -tampoco queremos que vender te
                                // hunda tu propio precio por esta via.
                                Eventos.entrega(eventosDe(ship.systemId), ciudad.id,
                                    linea.ore, linea.cantidad, ahora);
                                // Y cuenta contra el precio LOCAL de esa
                                // ciudad -item 12-, que es la via que si
                                // existe a proposito para eso: vender mucho de
                                // golpe tiene que notarse en lo que paga esa
                                // ciudad la proxima vez, aunque no haya
                                // ningun evento de por medio.
                                Mercado.registraVenta(ciudad.id, linea.ore, linea.cantidad, ahora);
                            }
                            Mercado.guarda();
                        }
                    } else if (data.type === 'c_sell_refinado') {
                        // Las cajas de la refineria de a bordo: con la MISMA
                        // tabla que el mineral suelto, y contando igual contra
                        // la escasez y la oferta local de la ciudad.
                        const ahora = Date.now();
                        r = vendeRefinadoEnCiudad(ship, ciudad,
                            preciosDeCiudad(ship.systemId, ciudad.role, ciudad.id, ahora));
                        if (r.ok) {
                            for (const linea of r.desglose) {
                                Eventos.entrega(eventosDe(ship.systemId), ciudad.id, linea.ore, linea.cantidad, ahora);
                                Mercado.registraVenta(ciudad.id, linea.ore, linea.cantidad, ahora);
                            }
                            Mercado.guarda();
                            guardaFichaDe(ship);
                        }
                    } else if (data.type === 'c_repair') {
                        r = Economy.applyRepair(ship, ciudad.role);
                    } else if (data.type === 'c_repostar') {
                        r = Economy.applyRefuel(ship, ciudad.role);
                    } else if (data.type === 'c_buy_module') {
                        // Que vende cada ciudad y a que recargo lo decide su
                        // papel; las reglas del modulo, modulos.js. El
                        // servidor no se fia del id que llegue: si esta
                        // ciudad no lo vende, no se vende.
                        r = Economy.applyModule(ship, ciudad.role, String(data.modulo || ''));
                    } else if (data.type === 'c_buy_ship') {
                        // Cambiar de clase de nave: solo en un astillero, y
                        // solo si esta en su catalogo. Ver naves.js.
                        // Cambiar de nave con cajas dentro las dejaria en una bodega
                        // que ya no existe.
                        if (Cajas.enBodega(ship.token).length || Cajas.enMano(ship.token)) {
                            r = { ok: false, razon: 'Descarga la bodega antes de cambiar de nave.' };
                        } else {
                            r = Economy.applyShip(ship, ciudad.role, String(data.nave || ''));
                        }
                    } else {
                        r = Economy.applyCargoUpgrade(ship, ciudad.role);
                    }

                    if (r.ok) {
                        if (data.type === 'c_sell_cargo' || data.type === 'c_sell_refinado') {
                            IANave.evento(ship, 'venta', { creditos: r.total });
                            Novato.hito(ship, 'primera_venta');
                        }
                        else if (data.type === 'c_repair') {
                            IANave.evento(ship, 'reparacion');
                            if (r.sistemas) socket.send(JSON.stringify({ type: 's_sistemas', estado: Sistemas.paraCliente(ship) }));
                        }
                        const que = data.type === 'c_sell_cargo' ? 'vendio por'
                            : data.type === 'c_sell_refinado' ? 'vendio refinado por'
                            : (data.type === 'c_repair' ? 'reparo por'
                            : data.type === 'c_repostar' ? ('reposto ' + r.unidades + ' u por')
                            : (data.type === 'c_buy_ship' ? ('paso a ' + r.shipModel + ' por')
                            : (r.label ? ('monto ' + r.label + ' ' + r.nivel + '/' + r.de + ' por')
                            : 'amplio bodega por')));
                        console.log(`[MERCADO] ${ship.name} ${que} ${r.total} `
                            + `creditos en ${ciudad.name}`);
                    }
                    socket.send(JSON.stringify(Object.assign({
                        type: 's_trade_result',
                        action: data.type,
                        city: ciudad ? ciudad.name : '',
                        credits: Math.floor(ship.credits || 0),
                        cargoCapacity: ship.cargoCapacity,
                        equipo: equipoCarga(ship),
                    }, r)));
                } else if (data.type === 'c_housing_preview'
                        || data.type === 'c_claim_housing') {
                    // --- RECLAMAR UNA PARCELA ---
                    //
                    // Sin mas, el sitio es donde el servidor ya sabe que estan
                    // tus pies (footX/Y/Z). Desde la vista cenital el cliente
                    // manda ademas el punto elegido y el giro (nx, ny, nz, giro),
                    // que parcelaDelPiloto solo acepta al alcance de los pies.
                    //
                    // Previsualizar y comprar pasan por la MISMA validacion.
                    // Con dos funciones distintas acabaria pintando en verde
                    // un sitio que al pagar se rechaza.
                    const sitio = parcelaDelPiloto(ship, data);
                    if (data.type === 'c_housing_preview') {
                        // El cliente solo conoce las casas del sistema en el que esta: con la casa
                        // en otro, sin esto le saldria «Reclamar» en vez de «Mudar».
                        const suya = Viviendas.deLJugador(ship.token);
                        let casaDonde = '';
                        if (suya) {
                            const sis = SOLAR_SYSTEMS[suya.systemId];
                            const pl = sis && (sis.entities || []).find((e) => e.id === suya.planetId);
                            casaDonde = [pl && pl.name, sis && sis.name].filter(Boolean).join(', ');
                        }
                        let pv;
                        if (!sitio.ok) {
                            pv = { ok: false, motivo: sitio.motivo };
                        } else {
                            // Con casa, la pregunta es si se puede MUDAR aqui: la propia no cuenta como vecina.
                            const lista = (sitio.planet.houses || []).filter((c) => !suya || c.id !== suya.id);
                            pv = Viviendas.validaParcela(sitio.planet, sitio.nx, sitio.ny, sitio.nz, lista);
                        }
                        socket.send(JSON.stringify({
                            type: 's_housing_preview',
                            ok: !!pv.ok,
                            motivo: pv.motivo || '',
                            coste: Viviendas.precioDe(Viviendas.estiloValido(data.estilo) ? data.estilo : Viviendas.ESTILO_DEFECTO),
                            mudanza: Ajustes.valor('casa_mudanza'),
                            tieneCasa: !!suya,
                            casaDonde,
                            estilos: Viviendas.estilosParaCliente(),
                            credits: Math.floor(ship.credits || 0),
                            platformRadius: Viviendas.PLATFORM_RADIUS,
                            talud: Viviendas.TALUD,
                            deckRadius: pv.deckRadius || 0,
                            // El punto medido (el elegido, o bajo los pies) y su giro: el
                            // cliente coloca ahi el fantasma, a la cota allanada.
                            nx: sitio.ok ? sitio.nx : 0,
                            ny: sitio.ok ? sitio.ny : 0,
                            nz: sitio.ok ? sitio.nz : 0,
                            giro: sitio.ok ? Viviendas.giroValido(sitio.giro) : 0,
                            elegido: !!(sitio.ok && sitio.elegido),
                            alcance: Ajustes.valor('casa_alcance_colocar'),
                        }));
                    } else {
                        let r;
                        if (!sitio.ok) {
                            r = { ok: false, motivo: sitio.motivo };
                        } else {
                            r = Viviendas.aplicaCompra(ship, sitio.planet,
                                sitio.planet.houses || [], ship.systemId, data.estilo,
                                { nx: sitio.nx, ny: sitio.ny, nz: sitio.nz, giro: sitio.giro });
                        }
                        if (r.ok) {
                            // La entidad del planeta cachea las casas porque
                            // getGroundRadius las mira en cada tick: si no se
                            // añade aqui, la cubierta no existe hasta que se
                            // reinicie el servidor.
                            if (!sitio.planet.houses) sitio.planet.houses = [];
                            sitio.planet.houses.push(r.casa);
                            Novato.hito(ship, 'primera_casa');
                            Persist.anotaFicha(ship.token, ship);
                            if (daKitSiToca(ship)) enviaInventarioDeco(socket, ship);
                            console.log(`[VIVIENDA] ${ship.name} reclama parcela en `
                                + `${sitio.planet.name} (${r.casa.estilo}) por ${Viviendas.precioDe(r.casa.estilo)} creditos`);

                            // Aviso al resto del sistema. No vale una sola
                            // carga para todos: `mio` es distinto para cada
                            // uno, y el token del dueño no puede viajar.
                            for (const cliente of wss.clients) {
                                if (cliente.readyState !== 1) continue;
                                if (cliente.playerSystemId !== ship.systemId) continue;
                                cliente.send(JSON.stringify({
                                    type: 's_housing_added',
                                    planetId: sitio.planet.id,
                                    casa: Viviendas.paraCliente(r.casa, cliente.token),
                                }));
                            }
                        }
                        socket.send(JSON.stringify({
                            type: 's_housing_result',
                            ok: !!r.ok,
                            motivo: r.motivo || '',
                            credits: Math.floor(ship.credits || 0),
                            casa: r.ok ? Viviendas.paraCliente(r.casa, ship.token) : null,
                        }));
                    }
                } else if (data.type === 'c_housing_move' || data.type === 'c_housing_delete') {
                    // --- MUDAR O DERRIBAR LA PROPIA CASA ---
                    //
                    // Mudar: a la parcela donde estan tus pies -o la elegida en la vista cenital, con
                    // su giro-, con la misma validacion que comprar.
                    // Derribar: desde cualquier sitio; los muebles vuelven al inventario.
                    // Para los demas es lo mismo en los dos casos: la casa desaparece de donde estaba
                    // (s_housing_removed) y, si se muda, aparece en el sitio nuevo (s_housing_added).
                    const muda = data.type === 'c_housing_move';
                    const antes = Viviendas.deLJugador(ship.token);
                    let r;
                    let sitio = null;
                    if (muda) {
                        sitio = parcelaDelPiloto(ship, data);
                        r = sitio.ok
                            ? Viviendas.muda(ship, sitio.planet, sitio.nx, sitio.ny, sitio.nz, sitio.planet.houses || [], ship.systemId, sitio.giro)
                            : { ok: false, motivo: sitio.motivo };
                    } else {
                        r = Viviendas.elimina(ship, antes ? Cajas.enCasa(antes.id).length : 0);
                    }
                    if (r.ok) {
                        const casa = r.casa;
                        const planetaViejo = ships.get(muda ? r.planetaAntes : casa.planetId);
                        // Fuera de la cache del planeta donde estaba (getGroundRadius la mira cada tick)...
                        if (planetaViejo && planetaViejo.houses) {
                            planetaViejo.houses = planetaViejo.houses.filter((c) => c.id !== casa.id);
                        }
                        // ...y dentro de la del sitio nuevo.
                        if (muda) {
                            if (!sitio.planet.houses) sitio.planet.houses = [];
                            sitio.planet.houses.push(casa);
                        } else {
                            for (const o of (casa.objetos || [])) DecoTienda.devuelve(ship, o.tipo, o.cal);
                            enviaInventarioDeco(socket, ship);
                        }
                        guardaFichaDe(ship);
                        Persist.anotaFicha(ship.token, ship);
                        console.log(`[VIVIENDA] ${ship.name} ${muda ? 'muda su casa a ' + sitio.planet.name : 'derriba su casa'}`);
                        for (const cliente of wss.clients) {
                            if (cliente.readyState !== 1) continue;
                            if (cliente.playerSystemId !== ship.systemId) continue;
                            cliente.send(JSON.stringify({ type: 's_housing_removed',
                                planetId: planetaViejo ? planetaViejo.id : casa.planetId, casaId: casa.id }));
                            if (muda) {
                                cliente.send(JSON.stringify({ type: 's_housing_added', planetId: casa.planetId,
                                    casa: Viviendas.paraCliente(casa, cliente.token) }));
                            }
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_housing_result',
                        op: muda ? 'mudar' : 'eliminar',
                        ok: !!r.ok,
                        motivo: r.motivo || '',
                        credits: Math.floor(ship.credits || 0),
                        casa: (r.ok && muda) ? Viviendas.paraCliente(r.casa, ship.token) : null,
                    }));
                } else if (data.type === 'c_deco_place'
                        || data.type === 'c_deco_move'
                        || data.type === 'c_deco_remove') {
                    // --- AMUEBLAR LA PROPIA CASA ---
                    //
                    // El cliente propone y el servidor dispone: la posicion y el
                    // giro que llegan son una sugerencia, y lo que queda puesto es
                    // lo que devuelve Decoracion, ya ajustado. Solo el dueño, y
                    // estando en su casa.
                    const op = data.type === 'c_deco_place' ? 'place'
                        : (data.type === 'c_deco_move' ? 'move' : 'remove');
                    const casa = Viviendas.deLJugador(ship.token);
                    let r;
                    if (!casa) {
                        r = { ok: false, motivo: 'no_tienes_casa' };
                    } else {
                        const permiso = Decoracion.puedeEditar(ship, casa, ships.get(casa.planetId));
                        if (!permiso.ok) {
                            r = permiso;
                        } else {
                            const x = Number(data.x);
                            const z = Number(data.z);
                            const giro = data.giro === undefined ? 0 : Number(data.giro);
                            // El piso (0 la planta baja; los de arriba, sobre la obra levantada a mano).
                            const piso = data.p === undefined ? 0 : Number(data.p);
                            if (op === 'place') {
                                const tipoP = String(data.tipo || '');
                                if (Decoracion.deCatalogo(tipoP) && !DecoTienda.tiene(ship, tipoP)) {
                                    r = { ok: false, motivo: 'no_tienes_pieza' };
                                } else {
                                    // Primero se gasta y se guarda, despues se coloca: si el
                                    // servidor cae en medio se pierde una pieza, nunca se duplica.
                                    const gastada = DecoTienda.consume(ship, tipoP);
                                    if (gastada) guardaFichaDe(ship);
                                    r = Decoracion.coloca(casa, tipoP, x, z, giro, gastada && gastada.cal, piso);
                                    if (!r.ok && gastada) { DecoTienda.devuelve(ship, tipoP, gastada.cal); guardaFichaDe(ship); }
                                }
                            } else if (op === 'move') {
                                r = Decoracion.mueve(casa, String(data.id || ''), x, z, giro, piso);
                            } else {
                                r = Decoracion.quita(casa, String(data.id || ''));
                                // Al reves: la casa ya no la tiene, y despues vuelve al inventario.
                                if (r.ok) { DecoTienda.devuelve(ship, r.obj.tipo, r.obj.cal); guardaFichaDe(ship); }
                            }
                        }
                    }
                    const publica = (o) => ({ id: o.id, tipo: o.tipo, x: o.x, z: o.z, giro: o.giro, y: o.y || 0, sobre: o.sobre || '',
                        ...(o.cal > 0 ? { cal: o.cal } : {}), ...(o.p > 0 ? { p: o.p } : {}) });
                    const pub = (r.ok && r.obj) ? publica(r.obj) : null;
                    if (r.ok) {
                        console.log(`[DECORACION] ${ship.name}: ${op} ${pub.tipo} (${pub.id}) en ${casa.id}`);
                        // Los muebles son publicos: se avisa a todo el sistema, no
                        // solo al dueño. Quien entre despues los recibe con la casa.
                        for (const cliente of wss.clients) {
                            if (cliente.readyState !== 1) continue;
                            if (cliente.playerSystemId !== ship.systemId) continue;
                            cliente.send(JSON.stringify({
                                type: 's_deco_cambio',
                                planetId: casa.planetId,
                                casaId: casa.id,
                                op: op,
                                obj: pub,
                            }));
                            // Lo que lleva encima una pieza que se mueve viaja con ella: se
                            // avisa de cada uno como un movimiento mas.
                            for (const hijo of (r.hijos || [])) {
                                cliente.send(JSON.stringify({
                                    type: 's_deco_cambio',
                                    planetId: casa.planetId,
                                    casaId: casa.id,
                                    op: 'move',
                                    obj: publica(hijo),
                                }));
                            }
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_deco_result',
                        ok: !!r.ok,
                        op: op,
                        motivo: r.motivo || '',
                        obj: pub,
                        hijos: (r.hijos || []).map(publica),
                        inventario: DecoTienda.paraCliente(ship).inventario,
                        fabricadas: DecoTienda.paraCliente(ship).fabricadas,
                        todo: DecoTienda.todo(),
                        // La pieza a la que se ha chocado, para que el cliente
                        // pueda señalarla.
                        con: r.con || '',
                    }));
                } else if (data.type === 'c_obra_poner'
                        || data.type === 'c_obra_mover'
                        || data.type === 'c_obra_quitar'
                        || data.type === 'c_obra_desmontar') {
                    // --- LEVANTAR LA CASA A MANO (vivienda_obra.js) ---
                    //
                    // Como amueblar, pero en la casa propia o en una ajena con llave:
                    // el cliente dice cual (`casaId`); sin ella, la mia.
                    const op = { c_obra_poner: 'poner', c_obra_mover: 'mover', c_obra_quitar: 'quitar', c_obra_desmontar: 'desmontar' }[data.type];
                    const casaId = String(data.casaId || '');
                    let casa = casaId ? Viviendas.deLPlaneta(String(data.planetId || '')).find((c) => c.id === casaId) : null;
                    if (!casa && !casaId) casa = Viviendas.deLJugador(ship.token);
                    let r;
                    if (!casa) {
                        r = { ok: false, motivo: 'no_hay_casa' };
                    } else {
                        const permiso = Obra.puedeConstruir(ship, casa, ships.get(casa.planetId));
                        if (!permiso.ok) r = permiso;
                        else if (op === 'poner') r = Obra.coloca(casa, ship, data, String(data.orden || 'mejor'));
                        else if (op === 'mover') r = Obra.mueve(casa, String(data.id || ''), data);
                        // Quitar y desmontar devuelven material al almacen: solo el dueño.
                        else if (casa.ownerToken !== ship.token) r = { ok: false, motivo: 'no_es_tuya' };
                        else if (op === 'quitar') r = Obra.quita(casa, String(data.id || ''));
                        else r = Obra.desmontaTodo(casa);
                        // Un invitado paga con su bodega.
                        if (r.ok && op === 'poner' && casa.ownerToken !== ship.token) guardaFichaDe(ship);
                    }
                    if (r.ok) {
                        console.log(`[OBRA] ${ship.name}: ${op} ${r.pieza ? r.pieza.tipo + ' (' + r.pieza.id + ')' : (r.ids || []).length + ' piezas'} en ${casa.id}`);
                        const aviso = JSON.stringify({
                            type: 's_obra_cambio', planetId: casa.planetId, casaId: casa.id, op,
                            pieza: r.pieza ? Obra.publica(r.pieza) : null, ids: r.ids || [],
                        });
                        for (const cliente of wss.clients) {
                            if (cliente.readyState !== 1 || cliente.playerSystemId !== ship.systemId) continue;
                            cliente.send(aviso);
                        }
                    }
                    const mia = casa && casa.ownerToken === ship.token;
                    socket.send(JSON.stringify({
                        type: 's_obra_result', ok: !!r.ok, op, motivo: r.motivo || '', con: r.con || '',
                        falta: r.falta || '', n: r.n || 0, de: r.de || '',
                        pieza: r.pieza ? Obra.publica(r.pieza) : null, vuelto: r.vuelto || {},
                        // Lo que queda para seguir construyendo.
                        almacen: mia ? Object.assign({}, casa.almacen || {}) : null,
                        bodega: Object.assign({}, ship.cargoHold || {}),
                    }));
                } else if (data.type === 'c_obra_rejilla') {
                    // Girar la rejilla de la obra de MI casa (vivienda_obra.giraRejilla): a pie y
                    // cerca, como construir; se avisa a todo el sistema, como una pieza.
                    const casa = Viviendas.deLJugador(ship.token);
                    let r;
                    if (!casa) r = { ok: false, motivo: 'no_hay_casa' };
                    else {
                        const permiso = Obra.puedeConstruir(ship, casa, ships.get(casa.planetId));
                        r = permiso.ok ? Obra.giraRejilla(casa, ship, data.giro) : permiso;
                    }
                    if (r.ok) {
                        const aviso = JSON.stringify({ type: 's_obra_cambio', planetId: casa.planetId, casaId: casa.id, op: 'rejilla', rejilla: r.rejilla });
                        for (const cliente of wss.clients) {
                            if (cliente.readyState !== 1 || cliente.playerSystemId !== ship.systemId) continue;
                            cliente.send(aviso);
                        }
                    }
                    socket.send(JSON.stringify({ type: 's_obra_result', ok: !!r.ok, op: 'rejilla', motivo: r.motivo || '', con: r.con || '',
                        rejilla: casa ? Obra.rejillaDe(casa) : 0 }));
                } else if (data.type === 'c_obra_llave') {
                    // Llaves de obra de MI casa: a un piloto conectado por nombre, a mi escuadron
                    // entero, o quitarsela a uno.
                    const casa = Viviendas.deLJugador(ship.token);
                    let r;
                    if (!casa) {
                        r = { ok: false, motivo: 'no_tienes_casa' };
                    } else if (data.quitar) {
                        r = Obra.quitaLlave(casa, ship, String(data.nombre || ''));
                    } else if (data.escuadron) {
                        const g = Grupos.social.grupoDe(ship.token);
                        r = g ? Obra.daLlaves(casa, ship, g.miembros.map((t) => ({ token: t, nombre: Grupos.nombreDe(t) })))
                            : { ok: false, motivo: 'sin_escuadron' };
                    } else {
                        const nombre = String(data.nombre || '').trim().toLowerCase();
                        let quien = null;
                        for (const c of wss.clients) {
                            const nave = c.readyState === 1 && ships.get(c.playerId);
                            if (nave && nave.token && String(nave.name || '').toLowerCase() === nombre) { quien = nave; break; }
                        }
                        r = quien ? Obra.daLlaves(casa, ship, [{ token: quien.token, nombre: quien.name }]) : { ok: false, motivo: 'no_conectado' };
                        // Se le avisa y se le manda la casa de nuevo, ya con su llave.
                        if (r.ok && r.dadas && quien) {
                            const k = Grupos.conectado(quien.token);
                            if (k) {
                                k.socket.send(JSON.stringify({ type: 's_obra_llave_recibida', de: ship.name, casaId: casa.id, planetId: casa.planetId,
                                    casa: Viviendas.paraCliente(casa, quien.token) }));
                            }
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_obra_llaves', ok: !!r.ok, motivo: r.motivo || '', dadas: r.dadas || 0,
                        llaves: casa ? (casa.llaves || []).map((l) => l.nombre) : [],
                    }));
                } else if (typeof data.type === 'string' && data.type.startsWith('c_viajeros_')) {
                    // El transporte de viajeros (juego/viajeros.js).
                    ctx.mensajeViajeros(socket, ship, data);
                } else if (data.type === 'c_contratos_pide') {
                    // El tablon de un puesto (y lo mio, para la pestaña de mis contratos).
                    const pid = String(data.puestoId || '');
                    socket.send(JSON.stringify({
                        type: 's_contratos', puestoId: pid,
                        ofertas: Contratos.ofertas(pid).map((c) => Object.assign(Contratos.paraCliente(c), {
                            repTuya: Reputacion.conEmpresa(ship, c.empresaId),
                            // Un encargo publicado por este mismo piloto: se ve, pero no se acepta.
                            propio: !!c.deJugador && c.cliente === ship.token,
                        })),
                        capacidad: Bodegas.capacidad(ship),
                        necesita: (() => { const r = puestoPorId(pid); return r ? Contratos.existencias(r.puesto) : {}; })(),
                    }));
                    enviaMisContratos(socket, ship);
                } else if (data.type === 'c_contrato_acepta') {
                    // Para el escuadron: misiones_grupo.js reparte las cajas y avisa a todos.
                    const r = data.escuadron ? MisionesGrupo.aceptaEscuadron(ship, String(data.id || ''), String(data.reparto || 'iguales'))
                        : aceptaContrato(ship, String(data.id || ''));
                    socket.send(JSON.stringify({ type: 's_contrato_result', accion: 'acepta', ok: !!r.ok, motivo: r.motivo || '',
                        texto: r.texto || '', escuadron: !!data.escuadron,
                        contrato: r.contrato ? Contratos.paraCliente(r.contrato) : null }));
                    if (r.ok && r.contrato.escuadron) {
                        // Ya difundido y avisado en misiones_grupo.js.
                    } else if (r.ok) {
                        for (const cid of r.contrato.cajaIds) difundeCaja(Cajas.get(cid), ship.systemId);
                        if (r.contrato.deJugador) {
                            const k = Comercio.conectado(r.contrato.cliente);
                            if (k) k.socket.send(JSON.stringify({ type: 's_trade_aviso',
                                texto: ship.name + ' acepta tu encargo ' + r.contrato.id + ' a ' + r.contrato.destinoNombre + '.' }));
                        }
                        guardaFichaDe(ship);
                        enviaMisContratos(socket, ship);
                        IANave.evento(ship, 'contrato_aceptado');
                    }
                } else if (data.type === 'c_licencia_compra') {
                    const lic = LICENCIAS[String(data.id || '')];
                    let motivo = '';
                    if (!lic) motivo = 'licencia_desconocida';
                    else if (Array.isArray(ship.licencias) && ship.licencias.includes(lic.id)) motivo = 'ya_la_tienes';
                    else if (Reputacion.de(ship).general < lic.repMin) motivo = 'reputacion';
                    else if ((ship.credits || 0) < lic.precio) motivo = 'sin_creditos';
                    if (!motivo) {
                        ship.credits -= lic.precio;
                        ship.licencias = (Array.isArray(ship.licencias) ? ship.licencias : []).concat([lic.id]);
                        guardaFichaDe(ship);
                    }
                    socket.send(JSON.stringify({ type: 's_contrato_result', accion: 'licencia', ok: !motivo, motivo }));
                    enviaMisContratos(socket, ship);
                } else if (data.type === 'c_deuda_paga') {
                    // Pagar lo que se debe por carga valiosa perdida: hasta que no se
                    // salda, ninguna empresa da contratos.
                    const pagar = Math.max(0, Math.min(ship.deuda || 0, ship.credits || 0,
                        Number.isFinite(data.cantidad) ? data.cantidad : Infinity));
                    ship.deuda = Math.max(0, (ship.deuda || 0) - pagar);
                    ship.credits = (ship.credits || 0) - pagar;
                    if (pagar > 0) guardaFichaDe(ship);
                    socket.send(JSON.stringify({ type: 's_contrato_result', accion: 'deuda', ok: pagar > 0,
                        motivo: pagar > 0 ? '' : 'nada_que_pagar', pagado: Math.round(pagar) }));
                    enviaMisContratos(socket, ship);
                } else if (data.type === 'c_contrato_abandona') {
                    const r = Contratos.abandona(String(data.id || ''), ship);
                    socket.send(JSON.stringify({ type: 's_contrato_result', accion: 'abandona', ok: !!r.ok, motivo: r.motivo || '' }));
                    if (r.ok) {
                        for (const cid of r.recogidas) difundeCaja(Cajas.get(cid), ship.systemId);
                        // De escuadron: los demas tambien se quedan sin esas cajas.
                        const otros = new Set(r.recogidas.map((cid) => (Cajas.get(cid) || {}).token).filter((t) => t && t !== ship.token));
                        for (const s2 of ships.values()) {
                            if (s2.isNPC || !otros.has(s2.token)) continue;
                            recalculaKgCajas(s2);
                            const so = ctx.socketDe(s2);
                            if (so) enviaMisContratos(so, s2);
                        }
                        if (r.devolucion) Comercio.cierraEncargo(r);
                        recalculaKgCajas(ship);
                        guardaFichaDe(ship);
                        socket.send(JSON.stringify({ type: 's_contrato_evento', tipo: 'abandonado', recibo: r.recibo }));
                        IANave.evento(ship, 'contrato_abandonado');
                        enviaMisContratos(socket, ship);
                    }
                } else if (data.type === 'c_empresa') {
                    // Fundar, contratar o despedir pilotos, cobrar la caja.
                    let r;
                    const op = String(data.op || '');
                    if (op === 'funda') r = Empresas.funda(ship, data.nombre);
                    else if (op === 'contrata') r = Empresas.contrata(ship, mundoContratos(), String(data.origen || ''),
                        String(data.destino || ''), String(data.producto || ''));
                    else if (op === 'despide') r = Empresas.despide(ship, String(data.piloto || ''));
                    else if (op === 'cobra') r = Empresas.cobra(ship);
                    else r = { ok: false, motivo: 'operacion' };
                    if (r.ok) guardaFichaDe(ship);
                    socket.send(JSON.stringify({ type: 's_contrato_result', accion: 'empresa_' + op, ok: !!r.ok,
                        motivo: r.motivo || '', cobrado: r.cobrado || 0 }));
                    enviaMisContratos(socket, ship);
                } else if (data.type === 'c_rutas_pide') {
                    // Rutas posibles desde un puesto, para contratar un piloto.
                    const o = mundoContratos().puestos.find((x) => x.puesto.id === String(data.puestoId || ''));
                    const rutas = [];
                    if (o) {
                        for (const prod of o.puesto.produce || []) {
                            for (const d of mundoContratos().puestos) {
                                if (d === o || !(d.puesto.consume || []).includes(prod)) continue;
                                const r = Contratos.ruta(mundoContratos(), o, d);
                                rutas.push({ producto: prod, nombreProducto: (Cajas.producto(prod) || {}).nombre || prod,
                                    destino: d.puesto.id, destinoNombre: d.puesto.nombre, alcance: r.alcance, km: Math.round(r.km * 10) / 10 });
                            }
                        }
                    }
                    socket.send(JSON.stringify({ type: 's_rutas', puestoId: String(data.puestoId || ''), rutas }));
                } else if (data.type === 'c_transpaleta') {
                    // LA TRANSPALETA: sin ella las cajas grandes (L, 220-600 kg) no se
                    // mueven. Hay una en el muelle de cada puesto (y habia otra a
                    // bordo del carguero, hoy retirado); se coge alli, se sube con
                    // ella por la rampa de la Freelancer y se deja al volver a los
                    // mandos.
                    let motivo = '';
                    if (data.on) {
                        let cerca = ship.shipModel === 'carguero' && ship.isOnFoot;
                        if (!cerca && ship.isOnFoot) {
                            for (const { puesto, planeta } of mundoContratos().puestos) {
                                const d = Math.hypot(ship.footX - planeta.x, ship.footY - planeta.y, ship.footZ - planeta.z);
                                const n = [(ship.footX - planeta.x) / d, (ship.footY - planeta.y) / d, (ship.footZ - planeta.z) / d];
                                if (Puestos.puestoEnDireccion([puesto], n[0], n[1], n[2])) { cerca = true; break; }
                            }
                        }
                        if (!ship.isOnFoot) motivo = 'no_a_pie';
                        else if (!cerca) motivo = 'sin_transpaleta';
                    }
                    if (!motivo) ship.transpaleta = !!data.on;
                    socket.send(JSON.stringify({ type: 's_transpaleta', ok: !motivo, motivo, on: !!ship.transpaleta }));
                } else if (data.type === 'c_cajas_pide') {
                    enviaCajas(socket, ship);
                } else if (data.type === 'c_sistemas_pide') {
                    // --- SISTEMAS DE A BORDO --- (sistemas_nave/)
                    // El estado resuelto de la nave propia; con `plano: true`,
                    // tambien el plano entero (fichas, piezas y recorridos), que
                    // no cambia y basta con pedirlo una vez.
                    // Con `nave`: la de un compañero en la que se esta de visita.
                    const host = data.nave ? naveDeCompanero(ship, socket, String(data.nave)) : ship;
                    if (!host) return;
                    const m = { type: 's_sistemas', estado: Sistemas.paraCliente(host) };
                    if (host !== ship) m.nave = host.id;
                    if (data.plano === true) m.plano = Sistemas.planoParaCliente();
                    socket.send(JSON.stringify(m));
                } else if (data.type === 'c_sistema_repara') {
                    // Reparar a pie una pieza ({pieza}) o una linea ({linea})
                    // desde su registro. El servidor comprueba a pie, posada,
                    // junto a la nave, que este rota y los componentes; el
                    // bucle la termina (Sistemas.avanzaReparacion).
                    // Con `nave`, la de un compañero de escuadron en la que se esta de
                    // visita: se repara con los componentes de quien repara.
                    const que = data.pieza ? { pieza: String(data.pieza) } : { linea: String(data.linea || '') };
                    const host = data.nave ? naveDeCompanero(ship, socket, String(data.nave)) : ship;
                    const r = host ? Sistemas.empiezaReparacion(ship, que, Date.now(), host)
                        : { ok: false, motivo: 'no_es_companero' };
                    if (r.ok && host !== ship) ship._reparando.pasajero = socket.pasajeroId;
                    socket.send(JSON.stringify(Object.assign({ type: 's_sistema_reparando' }, r, host && host !== ship ? { nave: host.id } : {})));
                } else if (data.type === 'c_cuadro') {
                    // El cuadro desde la cabina (fase 4): un disyuntor
                    // ({disyuntor, abierto}) o una prioridad ({prioridad, valor}).
                    const r = data.disyuntor !== undefined
                        ? Sistemas.ponDisyuntor(ship, String(data.disyuntor), !!data.abierto)
                        : Sistemas.ponPrioridad(ship, String(data.prioridad || ''), Number(data.valor));
                    if (!r.ok) socket.send(JSON.stringify({ type: 's_sistemas_niega', que: r.motivo }));
                    socket.send(JSON.stringify({ type: 's_sistemas', estado: Sistemas.paraCliente(ship) }));
                } else if (data.type === 'c_sistema_repara_cancela') {
                    const t = Sistemas.cancelaReparacion(ship);
                    socket.send(JSON.stringify({ type: 's_sistema_reparando', ok: false, motivo: 'cancelada', trabajo: t }));
                } else if (data.type === 'c_refinar') {
                    // --- REFINERIA DE A BORDO --- (juego/cajas.js, refineria.js)
                    // En cualquier momento, tambien en vuelo: responde s_refineria.
                    refinaBodega(ship);
                } else if (data.type === 'c_refineria_purga') {
                    // El boton rojo de la maquina (o la pantalla de carga): responde s_refineria.
                    purgaRefineria(ship);
                } else if (data.type === 'c_casa_cajas_pide') {
                    const casa = Viviendas.deLJugador(ship.token);
                    socket.send(JSON.stringify({ type: 's_casa_cajas', op: 'lista', ok: !!casa, motivo: casa ? '' : 'no_tienes_casa',
                        cajas: cajasDeCasa(casa, ship.token), max: Ajustes.valor('almacen_cajas') }));
                } else if (data.type === 'c_caja_a_casa' || data.type === 'c_caja_de_casa') {
                    // --- CAJAS DE REFINADO EN EL ALMACEN DE LA CASA ---
                    // Mismo permiso que el almacen de mineral: el dueño, a pie
                    // en su plataforma. Cajas.mueve guarda en el acto.
                    const r = data.type === 'c_caja_a_casa' ? cajaACasa(ship) : cajaDeCasa(ship, String(data.id || ''));
                    if (r.ok && r.caja) difundeCaja(r.caja, ship.systemId);
                    const casa = r.casa || Viviendas.deLJugador(ship.token);
                    socket.send(JSON.stringify({
                        type: 's_casa_cajas', op: data.type === 'c_caja_a_casa' ? 'guarda' : 'saca',
                        ok: !!r.ok, motivo: r.motivo || '', cajas: cajasDeCasa(casa, ship.token), max: Ajustes.valor('almacen_cajas'),
                    }));
                } else if (data.type === 'c_caja_coge' || data.type === 'c_caja_suelta'
                        || data.type === 'c_caja_coloca' || data.type === 'c_caja_amarra'
                        || data.type === 'c_caja_estiba') {
                    // --- CAJAS A PIE ---
                    // El cliente propone; aqui se comprueba todo -distancia a la
                    // pose, reglas de estiba, dueño- y Cajas.mueve cambia la caja
                    // de sitio y lo guarda en el acto.
                    const num = (v) => (typeof v === 'number' ? v : NaN);
                    let r;
                    let accion;
                    if (data.type === 'c_caja_coge') {
                        accion = 'coge';
                        r = cogeCaja(ship, String(data.id || ''));
                    } else if (data.type === 'c_caja_suelta') {
                        accion = 'suelta';
                        r = sueltaCaja(ship, num(data.x), num(data.y), num(data.z), num(data.giro));
                    } else if (data.type === 'c_caja_coloca') {
                        accion = 'coloca';
                        r = colocaCajaEnBodega(ship, num(data.x), num(data.z), data.giro === undefined ? 0 : num(data.giro));
                    } else if (data.type === 'c_caja_estiba') {
                        accion = 'coloca';
                        r = estibaCaja(ship);
                    } else {
                        accion = 'amarra';
                        r = amarraCaja(ship, String(data.id || ''), !!data.on);
                    }
                    socket.send(JSON.stringify({
                        type: 's_caja_result', accion, ok: !!r.ok, motivo: r.motivo || '', bahia: r.bahia || 0,
                        caja: r.caja ? cajaParaCliente(r.caja, ship.token) : null, venta: r.venta || null,
                    }));
                    if (r.ok && r.venta) {
                        IANave.evento(ship, 'venta', { creditos: r.venta.total });
                        console.log(`[MERCADO] ${ship.name} entrego ${r.venta.nombre} en ${r.venta.lugar} por ${r.venta.total} creditos`);
                    }
                    if (r.ok && r.caja) difundeCaja(r.caja, ship.systemId);
                    if (r.ok && r.entrega) {
                        const c = r.entrega.contrato;
                        socket.send(JSON.stringify({ type: 's_contrato_evento', tipo: 'entrega', contrato: Contratos.paraCliente(c),
                            texto: `Entrega ${c.entregadas}/${c.nCajas} · ${c.destinoNombre}` }));
                        if (r.entrega.completo) liquidaContrato(ship, c.id, 'entregado');
                        else enviaMisContratos(socket, ship);
                    }
                } else if (data.type === 'c_prueba_golpe' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: un golpe de `daño` a una caja de la propia bodega.
                    const c = Cajas.get(String(data.id || ''));
                    if (c && c.ubicacion.tipo === 'bodega' && c.ubicacion.token === ship.token) {
                        const d = Number(data.daño) || 10;
                        aplicaCambiosCarga(ship, {
                            cambios: { [c.id]: { x: c.ubicacion.x, y: c.ubicacion.y, z: c.ubicacion.z,
                                estado: Math.max(0, c.estado - d), amarrada: !!c.ubicacion.amarrada } },
                            golpes: [{ id: c.id, v: 3, daño: d }],
                        });
                    }
                } else if (data.type === 'c_prueba_tp' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: poner la nave en un punto (el tramo de vuelo entre
                    // puestos ya lo cubren los bancos del IFCS).
                    const num = (v) => (typeof v === 'number' && Number.isFinite(v) ? v : null);
                    if (num(data.x) !== null && num(data.y) !== null && num(data.z) !== null) {
                        ship.x = data.x; ship.y = data.y; ship.z = data.z;
                        ship.vx = 0; ship.vy = 0; ship.vz = 0; ship.speed = 0;
                        ship.ifcsVolando = false;
                        // Y el crucero: con su consigna de antes del salto, la nave
                        // volvia a acelerar sola hacia ella (la pesca subia a 30 m).
                        ship.ifcsCrucero = 0;
                        // Y el ascenso de un despegue (si no, la seguia subiendo).
                        ship.climbMode = false;
                    }
                } else if (data.type === 'c_prueba_mata' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: derriba a un NPC como si le hubiera rematado
                    // este piloto (recompensa, restos, emboscadas.js...).
                    const n = ships.get(String(data.id || ''));
                    if (n && n.isNPC && !n.isDestroyed) {
                        n.shield = 0; n.armor = 0; n.hull = 0;
                        ctx.resuelveMuerte(ship, n, ship.systemId);
                    }
                } else if (data.type === 'c_prueba_base_limpia' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: da por limpia una base (una guarida deja de lanzar patrullas).
                    const b = BasesMundo.busca(String(data.id || ''));
                    if (b) BasesMundo.marcaLimpia(b);
                } else if (data.type === 'c_prueba_salvamento' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: un incidente de salvamento ya, en el planeta pedido.
                    const pl = ships.get(String(data.planetId || ''));
                    const inc = pl ? Salvamento.nace(pl, String(data.tipo || 'naufragio'), Date.now()) : null;
                    if (inc) Salvamento.pon(inc);
                    socket.send(JSON.stringify({ type: 's_prueba_salvamento', incidente: inc ? Salvamento.paraCliente(inc) : null }));
                    if (inc) ctx.difundeSalvamento(ship.systemId);
                } else if (data.type === 'c_prueba_oferta' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: una oferta corriente o de convoy en el tablon de un puesto.
                    const o = Contratos.ofertaDePrueba(mundoContratos(), String(data.puestoId || ''),
                        { convoy: !!data.convoy, nCajas: Number(data.nCajas) || undefined });
                    socket.send(JSON.stringify({ type: 's_prueba_oferta', oferta: o ? Contratos.paraCliente(o) : null }));
                } else if (data.type === 'c_prueba_dote' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: creditos, mineral y objetos de la mochila de un piloto.
                    if (Number.isFinite(data.creditos)) ship.credits = data.creditos;
                    if (data.mineral && typeof data.mineral === 'object') ship.cargoHold = Object.assign({}, data.mineral);
                    if (Array.isArray(data.objetos)) for (const o of data.objetos) Inventario.mete(invDe(ship), String(o.id), Number(o.n) || 1);
                    guardaFichaDe(ship);
                    enviaInventario(socket, ship);
                    socket.send(JSON.stringify({ type: 's_prueba_dote', creditos: ship.credits, mineral: ship.cargoHold, inv: invDe(ship) }));
                } else if (data.type === 'c_caja_prueba' && process.env.NAVES_TEST_CAJAS === '1') {
                    // SOLO BANCOS: cajas sembradas en el muelle de un puesto, sin contrato.
                    const r = puestoPorId(String(data.puestoId || ''));
                    const hechas = [];
                    if (r && ship.token) {
                        const m = Puestos.modelo(r.puesto);
                        for (let k = 0; k < Math.min(20, Number(data.n) || 1); k++) {
                            const hueco = Cajas.ranuraLibre(r.puesto.id, m.ranuras.length);
                            if (!hueco) break;
                            const c = Cajas.crea({
                                producto: String(data.producto || 'componentes'), talla: data.talla,
                                token: ship.token, contratoId: data.libre ? '' : 'prueba', origen: r.puesto.id,
                                destino: String(data.destino || ''),
                            }, { tipo: 'muelle', puestoId: r.puesto.id, ranura: hueco.ranura, nivel: hueco.nivel });
                            hechas.push(c.id);
                            difundeCaja(c, ship.systemId);
                        }
                    }
                    socket.send(JSON.stringify({ type: 's_caja_prueba', ids: hechas }));
                } else if (data.type === 'c_deco_nave_pide') {
                    // Lo que hay puesto dentro de una nave: al entrar en la propia
                    // o de visita en otra. Es publico, como los muebles de una casa.
                    const nave = ships.get(String(data.shipId || ''));
                    socket.send(JSON.stringify({
                        type: 's_deco_nave',
                        shipId: String(data.shipId || ''),
                        objetos: (nave && (nave.entityType || 'ship') === 'ship') ? DecoNave.paraCliente(nave) : [],
                    }));
                } else if (data.type === 'c_deco_nave_place'
                        || data.type === 'c_deco_nave_move'
                        || data.type === 'c_deco_nave_remove') {
                    // --- DECORAR EL INTERIOR DE LA PROPIA NAVE ---
                    //
                    // Mismo trato que la casa: el cliente propone, el servidor
                    // comprueba y lo que queda es lo que devuelve DecoNave. Las
                    // piezas salen del mismo inventario que las de la casa.
                    const op = data.type === 'c_deco_nave_place' ? 'place'
                        : (data.type === 'c_deco_nave_move' ? 'move' : 'remove');
                    let r = DecoNave.puedeEditar(ship, !!socket.pasajeroId);
                    if (r.ok) {
                        // Solo numeros de verdad: un NaN llega por JSON como null, y
                        // Number(null) es 0 -un sitio valido, la escotilla-.
                        const num = (v) => (typeof v === 'number' ? v : NaN);
                        const x = num(data.x), y = num(data.y), z = num(data.z);
                        const giro = data.giro === undefined ? 0 : num(data.giro);
                        // Asientos de pasaje: ni sobre las cajas ni tocar uno con alguien sentado.
                        const opciones = {
                            cajas: Cajas.enBodega(ship.token).map((k) => Bodegas.aabb(k.talla, k.ubicacion.x, k.ubicacion.y,
                                k.ubicacion.z, Bodegas.normalizaGiro(k.ubicacion.giro))).filter(Boolean),
                            ocupadas: ctx.piezasOcupadasDe(ship),
                        };
                        if (op === 'place') {
                            const tipoP = String(data.tipo || '');
                            if (!Decoracion.deCatalogo(tipoP)) {
                                r = { ok: false, motivo: 'objeto_desconocido' };
                            } else if (!DecoTienda.tiene(ship, tipoP)) {
                                r = { ok: false, motivo: 'no_tienes_pieza' };
                            } else {
                                // Primero se gasta y se guarda, despues se coloca: si el
                                // servidor cae en medio se pierde una pieza, nunca se duplica.
                                const gastada = DecoTienda.consume(ship, tipoP);
                                if (gastada) guardaFichaDe(ship);
                                r = DecoNave.coloca(ship, tipoP, x, y, z, giro, gastada && gastada.cal, opciones);
                                if (!r.ok && gastada) DecoTienda.devuelve(ship, tipoP, gastada.cal);
                                // Un mueble fabricado puede cambiar la bodega (deco_mejoras.js).
                                if (r.ok && r.obj.cal) Naves.aplica(ship);
                                guardaFichaDe(ship);
                            }
                        } else if (op === 'move') {
                            r = DecoNave.mueve(ship, String(data.id || ''), x, y, z, giro, opciones);
                            if (r.ok) guardaFichaDe(ship);
                        } else {
                            r = DecoNave.quita(ship, String(data.id || ''), opciones);
                            // Al reves: la nave ya no la tiene, y despues vuelve al inventario.
                            if (r.ok) { DecoTienda.devuelve(ship, r.obj.tipo, r.obj.cal); if (r.obj.cal) Naves.aplica(ship); guardaFichaDe(ship); }
                        }
                    }
                    const pub = (r.ok && r.obj) ? DecoNave.publica(r.obj) : null;
                    if (r.ok) {
                        console.log(`[DECO NAVE] ${ship.name}: ${op} ${pub.tipo} (${pub.id})`);
                        // Un asiento de pasaje cambia las plazas del tablon.
                        if (DecoNave.esAsiento(Decoracion.deCatalogo(pub.tipo))) ctx.enviaViajeros(socket, ship);
                        // Publico: quien este de visita dentro lo ve cambiar.
                        for (const cliente of wss.clients) {
                            if (cliente.readyState !== 1 || cliente.playerSystemId !== ship.systemId) continue;
                            cliente.send(JSON.stringify({ type: 's_deco_nave_cambio', shipId: ship.id, op, obj: pub }));
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_deco_nave_result',
                        ok: !!r.ok,
                        op,
                        motivo: r.motivo || '',
                        obj: pub,
                        con: r.con || '',
                        inventario: DecoTienda.paraCliente(ship).inventario,
                        fabricadas: DecoTienda.paraCliente(ship).fabricadas,
                        todo: DecoTienda.todo(),
                    }));
                } else if (data.type === 'c_home_store' || data.type === 'c_home_take') {
                    // --- ALMACEN DE LA CASA ---
                    //
                    // Mover mineral entre la bodega de la nave y el almacen. Solo el
                    // dueño, a pie en su plataforma. El orden de los guardados
                    // importa: si el servidor cae entre uno y otro, se pierden
                    // unidades pero nunca se duplican. Al GUARDAR se persiste
                    // primero la nave (ya sin las unidades) y luego la casa; al
                    // SACAR, primero la casa (ya sin ellas) y luego la nave.
                    const op = data.type === 'c_home_store' ? 'store' : 'take';
                    const casa = Viviendas.deLJugador(ship.token);
                    let r;
                    if (!casa) {
                        r = { ok: false, motivo: 'no_tienes_casa' };
                    } else {
                        const permiso = Almacen.puedeUsar(ship, casa, ships.get(casa.planetId));
                        if (!permiso.ok) {
                            r = permiso;
                        } else {
                            const item = String(data.item || '');
                            const lote = typeof data.lote === 'string' ? data.lote.slice(0, 16) : '';
                            r = op === 'store' ? Almacen.guarda(casa, ship, item, data.cantidad, lote)
                                               : Almacen.saca(casa, ship, item, data.cantidad, lote);
                            if (r.ok) {
                                const guardaNave = () => { Persist.anotaFicha(ship.token, ship); Persist.guardaEnDisco(); };
                                if (op === 'store') { guardaNave(); Viviendas.guarda(); }
                                else { Viviendas.guarda(); guardaNave(); }
                                console.log(`[ALMACEN] ${ship.name}: ${op} ${r.movido} ${r.item} en ${casa.id}`);
                            }
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_home_result',
                        ok: !!r.ok,
                        op: op,
                        motivo: r.motivo || '',
                        item: r.item || '',
                        movido: r.movido || 0,
                        almacen: casa ? Object.assign({}, casa.almacen || {}) : {},
                        capacidad: casa ? Almacen.capacidad(casa) : Ajustes.valor('almacen_capacidad'),
                        cajas: cajasDeCasa(casa, ship.token),
                        cajasMax: Ajustes.valor('almacen_cajas'),
                        cargoHold: ship.cargoHold || {},
                        // De que lote es cada unidad (lotes.js), de la bodega y del almacen.
                        lotes: Lotes.paraCliente(Lotes.deNave(ship)),
                        almacenLotes: casa ? Lotes.paraCliente(Almacen.lotesDe(casa)) : {},
                    }));
                } else if (data.type === 'c_torre') {
                    // El piloto llama a la torre: pide pista o, posado, despegar.
                    // Sin transceptor, la torre no le oye.
                    const fxT = Sistemas.fxDe(ship);
                    if (fxT && fxT.comunicaciones <= 0) sendToPlayer(ship.id, { type: 's_sistemas_niega', que: 'comunicaciones' });
                    else Torre.solicita(ship);
                } else if (data.type === 'c_idioma') {
                    // En que idioma juega: la IA, la torre y la radio le hablan en
                    // el (server/idioma.js). No se guarda: el cliente lo manda al entrar.
                    ship.idioma = Idioma.valido(String(data.codigo || ''));
                } else if (data.type === 'c_ia_nivel') {
                    // Cuanto habla la IA de a bordo: normal, callada o silenciada.
                    IANave.nivel(ship, String(data.nivel || ''));
                    socket.send(JSON.stringify({ type: 's_ia_nivel', nivel: IANave.nivelDe(ship) }));
                } else if (data.type === 'c_radio_dedicatoria') {
                    // Una dedicatoria para que la lea el locutor. Filtro y
                    // espera por cuenta en radio/dedicatorias.js.
                    const r = ship.token
                        ? Radio.dedicatoria(ship.token, ship.name, String(data.texto || '').slice(0, 400))
                        : { ok: false, motivo: 'Tienes que haber entrado con tu comandante.' };
                    socket.send(JSON.stringify(Object.assign({ type: 's_radio_dedicatoria' }, r)));
                } else if (data.type === 'c_home_respawn') {
                    // Elegir si al morir se reaparece en la casa. Solo el dueño.
                    const casa = Viviendas.deLJugador(ship.token);
                    let ok = false, motivo = '';
                    if (!casa) motivo = 'no_tienes_casa';
                    else {
                        casa.reaparecer = data.valor === true;
                        Viviendas.guarda();
                        ok = true;
                    }
                    socket.send(JSON.stringify({ type: 's_home_respawn', ok, motivo, valor: !!(casa && casa.reaparecer) }));
                } else if (data.type === 'c_test_kill' && process.env.NAVES_TEST_MUERTE === '1') {
                    // SOLO PARA PRUEBAS: mata al propio jugador sin tener que pelear.
                    mataJugador(ship, null);
                } else if (data.type === 'c_home_style') {
                    // Cambiar el estilo de MI casa: estando a pie en ella, como el almacen.
                    const casa = Viviendas.deLJugador(ship.token);
                    let r;
                    if (!casa) {
                        r = { ok: false, motivo: 'no_tienes_casa' };
                    } else {
                        const permiso = Almacen.puedeUsar(ship, casa, ships.get(casa.planetId));
                        r = permiso.ok ? Viviendas.cambiaEstilo(casa, ship, String(data.estilo || '')) : permiso;
                        if (r.ok) {
                            guardaFichaDe(ship);
                            console.log(`[VIVIENDA] ${ship.name} cambia el estilo de ${casa.id} a ${r.estilo} por ${r.coste}`);
                            // El estilo es publico, como la casa: se avisa a todo el sistema.
                            for (const cliente of wss.clients) {
                                if (cliente.readyState !== 1) continue;
                                if (cliente.playerSystemId !== ship.systemId) continue;
                                cliente.send(JSON.stringify({ type: 's_housing_style', planetId: casa.planetId, casaId: casa.id, estilo: r.estilo }));
                            }
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_housing_style_result', ok: !!r.ok, motivo: r.motivo || '', estilo: r.estilo || '',
                        coste: r.coste || 0, credits: Math.floor(ship.credits || 0),
                    }));
                } else if (data.type === 'c_hangar_pedir') {
                    // Pedir mi nave guardada, desde el terminal del hangar.
                    let r;
                    if (!ship.isLanded || !ship.landedCityId) {
                        r = { ok: false, motivo: 'no_estas_en_ciudad' };
                    } else {
                        r = HangarC.pide(ship.landedCityId, ship, Date.now());
                        if (r.ok) {
                            // Sale del almacen fria: hay que encenderla y esperar a que caliente para despegar.
                            Motores.apagaTodo(ship);
                            console.log(`[HANGAR] ${ship.name} pide su nave en ${ship.landedCity}`);
                        }
                    }
                    socket.send(JSON.stringify({ type: 's_hangar_result', ok: !!r.ok, motivo: r.motivo || '', espera: r.espera || 0 }));
                } else if (data.type === 'c_metro_tren' || data.type === 'c_metro_estado') {
                    // --- EL SUBTE ---
                    //
                    // Solo desde una ciudad con la nave posada, como el mercado. El tren es UNO por ciudad y
                    // lo ven todos los que estan en el sistema: se guarda de donde a donde va y cuando arranca,
                    // y cada cliente calcula el resto (ver metro.js).
                    let ciudadId = ship.isLanded ? String(ship.landedCityId || '') : '';
                    // NAVES_TEST_POSADO: solo para los bancos, que no pueden aterrizar de verdad.
                    if (ciudadId === '' && process.env.NAVES_TEST_POSADO === '1') ciudadId = 'prueba_' + ship.systemId;
                    if (ciudadId === '') {
                        socket.send(JSON.stringify({ type: 's_metro_result', ok: false, motivo: 'no_estas_en_ciudad' }));
                    } else if (data.type === 'c_metro_estado') {
                        socket.send(JSON.stringify(Object.assign({ type: 's_metro_estado', ciudadId, ahora: Date.now() },
                            Metro.paraCliente(ciudadId, Date.now()))));
                    } else {
                        const ahora = Date.now();
                        const r = Metro.solicita(ciudadId, String(data.a || ''), ahora);
                        socket.send(JSON.stringify({ type: 's_metro_result', ok: !!r.ok, motivo: r.motivo || '', ciudadId,
                            encolado: !!r.encolado }));
                        if (r.ok) {
                            console.log(`[SUBTE] ${ship.name} manda el tren de ${ciudadId} a ${r.viaje.a} (${r.viaje.dur.toFixed(1)} s)${r.encolado ? ' en cuanto llegue' : ''}`);
                            // `encolado`: sale cuando acabe el viaje en curso (metro.js, PARADA_S).
                            const aviso = JSON.stringify({ type: 's_metro_tren', ciudadId, de: r.viaje.de, a: r.viaje.a,
                                t0: r.viaje.t0, dur: r.viaje.dur, ahora, por: ship.name, encolado: !!r.encolado });
                            for (const cliente of wss.clients) {
                                if (cliente.readyState !== 1) continue;
                                if (cliente.playerSystemId !== ship.systemId) continue;
                                cliente.send(aviso);
                            }
                        }
                    }
                } else if (typeof data.type === 'string' && data.type.startsWith('c_editor_')) {
                    // --- EDITOR DE MAPA (editor_mapa.js) ---
                    //
                    // Pedir lo de un marco lo puede cualquiera (todos ven lo colocado); todo lo demas,
                    // solo los admins (admins.js). Cada cambio se difunde a todos los clientes.
                    editorMensaje(socket, ship, data);
                } else if (data.type === 'c_deco_buy') {
                    // --- TIENDA DE DECORACION ---
                    //
                    // Solo en una ciudad, como el mercado: el servidor vuelve a mirar
                    // que la nave este posada en la plataforma de una. El precio sale
                    // del catalogo, nunca del cliente.
                    let r;
                    const enCiudad = landedCityOf(ship) || process.env.NAVES_TEST_TIENDA === '1';
                    if (!enCiudad) {
                        r = { ok: false, motivo: 'no_estas_en_ciudad' };
                    } else {
                        r = DecoTienda.compra(ship, String(data.tipo || ''), data.cantidad);
                        if (r.ok) {
                            guardaFichaDe(ship);
                            console.log(`[TIENDA] ${ship.name} compra ${r.cantidad} x ${r.tipo} por ${r.coste}`);
                        }
                    }
                    socket.send(JSON.stringify({
                        type: 's_deco_buy_result',
                        ok: !!r.ok,
                        motivo: r.motivo || '',
                        tipo: r.tipo || '',
                        cantidad: r.cantidad || 0,
                        coste: r.coste || 0,
                        credits: Math.floor(ship.credits || 0),
                        inventario: DecoTienda.paraCliente(ship).inventario,
                        fabricadas: DecoTienda.paraCliente(ship).fabricadas,
                        todo: DecoTienda.todo(),
                    }));
                } else if (data.type === 'c_takeoff') {
                    const ciudad = ship.landedCity;
                    // Una nave guardada no despega: hay que pedirla en el terminal del hangar. Y mientras la
                    // plataforma la baja o la sube tampoco (solo al posarse, o ya esperando en la bahia).
                    if (ship.landedCityId) {
                        const hp = HangarC.paraNave(ship.landedCityId, ship, Date.now());
                        if (hp.guardada || (hp.fase !== '' && hp.fase !== 'espera' && hp.fase !== 'plataforma')) {
                            socket.send(JSON.stringify({ type: 's_hangar_result', ok: false,
                                motivo: hp.guardada ? 'nave_guardada' : 'hangar_ocupado' }));
                            return;
                        }
                    }
                    // Ni apagada ni con los motores aun calentando: el cliente ya lo impide, pero la regla es del servidor.
                    if (!Motores.listos(ship)) {
                        socket.send(JSON.stringify({ type: 's_hangar_result', ok: false,
                            motivo: Motores.apagada(ship) ? 'motores_apagados' : 'motores_frios' }));
                        return;
                    }
                    // Con los motores apagados no se despega. Sin esto, [L]
                    // levantaba una nave apagada y el bucle la volvia a
                    // clavar: la plataforma subia sola y la nave se quedaba.
                    // Desde la plataforma, el ascensor sube por la boca del hangar, y esa solo la usa una nave a
                    // la vez: si otra se esta posando o subiendo, unos segundos de espera (hangar_ciudad.js).
                    if (!Motores.apagada(ship) && ship.isLanded && ship.landedCityId && !((ship.takeoffLift || 0) > 0)) {
                        const rd = HangarC.despega(ship.landedCityId, ship, Date.now());
                        if (!rd.ok) {
                            socket.send(JSON.stringify({ type: 's_hangar_result', ok: false, motivo: rd.motivo,
                                espera: rd.espera || 0 }));
                            return;
                        }
                    }
                    const que = Motores.apagada(ship)
                        ? 'nada'
                        : Lift.pideDespegue(ship, findPlanetUnder(ship) !== null);
                    if (que === 'ascensor') {
                        ship.landingMode = false;
                        ship.isNavigating = false;
                        console.log(`[DESPEGUE] ${ship.name} sube en el ascensor de ${ciudad}`);
                    } else if (que === 'ascenso') {
                        ship.climbMode = true;
                        ship.landingMode = false;
                        ship.isNavigating = false;
                        console.log(`[DESPEGUE] ${ship.name} inicia ascenso`);
                    }
                } else if (data.type === 'c_lock_target') {
                    if (ships.has(data.targetId) && data.targetId !== ship.id && !ships.get(data.targetId).guardada) {
                        ship.lockedTargetId = data.targetId;
                    }
                } else if (data.type === 'c_rampa') {
                    // --- EL BOTON DE LA RAMPA (dentro de la nave o en la consola) ---
                    // Cerrarla vale siempre; abrirla, solo posada: en vuelo no hay
                    // a donde bajar.
                    const cerrar = data.cerrada !== false;
                    if (cerrar || ship.isLanded) ship.rampaCerrada = cerrar;
                } else if (data.type === 'c_engines') {
                    const que = Motores.pideMotores(ship, data.on !== false);
                    if (que === 'encendida') {
                        console.log(`[MOTORES] ${ship.name} enciende`);
                    } else if (que === 'apagada') {
                        console.log(`[MOTORES] ${ship.name} apaga en ${ship.landedCity || 'superficie'}`);
                    }
                } else if (data.type === 'c_motores_listos') {
                    // El monitor de la cabina ha llegado al 100 %.
                    Motores.confirmaListos(ship);
                } else if (data.type === 'c_asiento') {
                    PilotoVisible.asiento(ship, data);
                } else if (data.type === 'c_mirada') {
                    PilotoVisible.mirada(ship, data);
                } else if (data.type === 'c_pulsa') {
                    PilotoVisible.pulsa(ship, data);
                } else if (data.type === 'c_gesto') {
                    // A pie: pulsar un boton de la cabina, abrir una taquilla,
                    // saludar. Lo ven los demas (AvatarPersonaje.accion). En la
                    // nave de otro, lo hace el pasajero.
                    const quien = socket.pasajeroId && ships.has(socket.pasajeroId) ? ships.get(socket.pasajeroId) : ship;
                    PilotoVisible.gesto(quien, data);
                } else if (data.type === 'c_faro') {
                    // Sin restriccion: posado o en vuelo, es solo una luz.
                    ship.faro = data.on === true;
                } else if (data.type === 'c_unlock_target') {
                    ship.lockedTargetId = null;
                    Formacion.termina(ship);
                    ship.followTargetId = null;
                    ship.isFiringWeapon = false;
                    ship.isMining = false;
                } else if (data.type === 'c_armamento') {
                    // El seguro de las armas: sin armar no sale nada, ni
                    // cañones, ni misiles, ni el laser de combate. El laser
                    // MINERO es una herramienta y no depende de el. Con
                    // `on` lo fija; sin el, alterna.
                    ship.armado = typeof data.on === 'boolean' ? data.on : !ship.armado;
                    if (!ship.armado) ship.isFiringWeapon = false;
                } else if (data.type === 'c_torretas') {
                    // Las torretas de la IA de a bordo: 'libre' (a cualquier
                    // pirata), 'fijado' (solo a quien nos fije o fijemos),
                    // 'alto' (alto el fuego) o 'siguiente'.
                    Torretas.ponModo(ship, String(data.modo || 'siguiente'));
                } else if (data.type === 'c_fire_weapon') {
                    if (ship.lockedTargetId && !ship.armado && !ship.isFiringWeapon) {
                        sendToPlayer(ship.id, { type: 's_missile_denied', motivo: ARMAS_EN_SEGURO });
                    } else if (ship.lockedTargetId) {
                        ship.isFiringWeapon = !ship.isFiringWeapon;
                    }
                } else if (data.type === 'c_disparo') {
                    // Un disparo de los cañones: origen y direccion los pone el
                    // cliente (con su asistencia de punteria ya aplicada) y aqui
                    // se validan. `tv` es el instante del servidor que el piloto
                    // estaba viendo, para la compensacion de retardo.
                    const o = { x: Number(data.ox), y: Number(data.oy), z: Number(data.oz) };
                    const d = { x: Number(data.dx), y: Number(data.dy), z: Number(data.dz) };
                    const fxC = Sistemas.fxDe(ship);
                    const canones = fxC ? Math.max(fxC.armas.canon_b, fxC.armas.canon_e) : 1;
                    const motivo = !ship.armado ? 'seguro' : (canones <= 0 ? 'canones_averiados' : Disparos.valida(ship, o, d));
                    if (motivo === '') {
                        const pr = Disparos.dispara(ship, o, d, Number(data.tv), Date.now());
                        pr.danio *= canones;
                        pr.cseq = Number(data.cseq) || 0;
                        registraDisparo(ship, pr, '');
                    } else {
                        // Solo al tirador: el ya dibujo ese proyectil al pulsar,
                        // y sin esto veria volar uno que no existe.
                        sendToPlayer(ship.id, { type: 's_disparo_rechazado', cseq: Number(data.cseq) || 0, motivo });
                    }
                } else if (data.type === 'c_fire_missile') {
                    const objetivo = ship.lockedTargetId ? ships.get(ship.lockedTargetId) : null;
                    const fxM = Sistemas.fxDe(ship);
                    const motivo = !ship.armado ? ARMAS_EN_SEGURO
                        : (fxM && fxM.armas.misiles <= 0 ? 'Lanzador de misiles averiado' : Misiles.puedeLanzar(ship, objetivo));
                    if (motivo === '') {
                        lanzaMisil(ship, objetivo, Misiles.MISIL);
                    } else if (motivo !== Misiles.ESPERA) {
                        sendToPlayer(ship.id, { type: 's_missile_denied', motivo: motivo });
                    }
                }
            } catch (err) {
                // La traza completa importa: con solo err.message un
                // ReferenceError en un comando pasa desapercibido.
                console.error(`[!] Error procesando mensaje de ${playerId}:`, err.stack || err.message);
            }
        };
        socket.on('message', Crono.envuelveMensaje(atiende));

        // La limpieza de la sesion, una sola vez: la llama el 'close' y tambien
        // expulsaSesionVieja, que necesita que ocurra YA y no cuando llegue el
        // evento (para entonces la sesion nueva ya habria cargado la ficha).
        socket.cierraSesion = () => {
            if (socket.sesionCerrada) return;
            socket.sesionCerrada = true;
            // Guardar ANTES de borrar la nave del mapa, o no queda nada que
            // guardar. Este es exactamente el punto donde se perdia todo.
            if (socket.token) {
                // Un intercambio a medias se cierra sin mover nada, antes de guardar.
                Comercio.alSalir(socket.token);
                // Desconectarse durante la cuenta atras de la muerte guardaria
                // la nave con el casco a cero y la posicion del cadaver. Al
                // volver estaria "viva" con 0 de casco. Se la hace reaparecer
                // aqui mismo, con su penalizacion, y se guarda eso.
                if (ship.isDestroyed) {
                    reapareceJugador(ship);
                }
                // Una caja en brazos no puede quedarse flotando en el aire de
                // alguien que ya no esta: vuelve al sitio (valido) de donde salio.
                const enBrazos = Cajas.enMano(socket.token);
                if (enBrazos) {
                    const previa = enBrazos.ubicacion.previa || { tipo: 'perdida', motivo: 'sin_sitio', t: Date.now() };
                    Cajas.mueve(enBrazos.id, 'mano', previa, 'devuelta al desconectar', '', { token: socket.token });
                    difundeCaja(enBrazos, ship.systemId);
                }
                Persist.anotaFicha(socket.token, ship);
                Persist.guardaEnDisco();
                console.log(`[PERSISTENCIA] partida de ${ship.name} guardada`);
            }
            console.log(`[-] Jugador desconectado: ${playerId}`);
            // Si estaba dentro de una estacion, sale: la nave se queda aparcada
            // en la esclusa y al volver aparece en su cabina.
            if (ship.enEstacion) saleDeEstacion(ship, 'desconexion', false);
            // Lo que tenga en el hangar se queda en el almacen de la ciudad, a su nombre: al volver lo pide en el
            // terminal (hangar_ciudad.js lo guarda en disco).
            {
                // Sin cuenta (no llego a entrar) no hay a nombre de quien guardar nada.
                const enHangar = ship.token ? HangarC.sale(ship) : (HangarC.libera(ship.id), '');
                if (enHangar) console.log(`[HANGAR] ${ship.name} se va: su nave queda en el almacen de ${enHangar}`);
            }
            if (socket.pasajeroId) ships.delete(socket.pasajeroId);
            IANave.sale(ship);
            Torre.sale(ship);
            ships.delete(playerId);
            Grupos.alSalir(socket.token);
            // Sin token, ningun guardado rezagado puede escribir esta nave.
            ship.token = null;
            socket.token = null;
        };
        socket.on('close', () => socket.cierraSesion());
    });
}

/**
 * UNA CUENTA, UNA SESION. Entrar dos veces con el mismo piloto dejaba dos
 * naves con la misma ficha: lo que vendia una y lo que guardaba la otra se
 * pisaban, y con comercio entre jugadores eso es duplicar dinero. Gana la
 * sesion NUEVA (quien se reconecta tras un corte no tiene que esperar a que
 * caduque la vieja): la vieja se guarda, se retira y se cierra antes de que
 * la nueva lea la ficha.
 */
function expulsaSesionVieja(token, socket) {
    for (const otro of ctx.wss.clients) {
        if (otro === socket || otro.token !== token) continue;
        console.log(`[SESION] ${token.slice(0, 8)}... entra otra vez: se cierra la sesion anterior`);
        try {
            otro.send(JSON.stringify({ type: 's_expulsado',
                motivo: 'Has entrado con este piloto desde otro sitio.' }));
        } catch (e) { /* ya estaba cerrandose */ }
        if (otro.cierraSesion) otro.cierraSesion();
        otro.close(4001, 'sesion duplicada');
    }
}

module.exports = {
    conecta, arranca,
};
