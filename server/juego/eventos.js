/**
 * EVENTOS DEL MUNDO: carga, sorteo, batallas, buzon, derelicto, director y radio.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

let ctx;
let Batalla, Buzon, Director, Economy, Estaciones, Eventos, Facciones, Flota, IANave, Radio,
    SOLAR_SYSTEMS, broadcastEventToSystem, ciudadPorId, createShip, preciosDeCiudad, sendToPlayer,
    ships, wss;

// La torre de control (server/torre/): un modulo unico, como el hangar.
const Torre = require('../torre/index.js');
const Ajustes = require('../ajustes');
const Clima = require('../clima.js');
const Emboscadas = require('../emboscadas.js');
const BasesMundo = require('../bases_mundo.js');

function conecta(c) {
    ctx = c;
    ({ Batalla, Buzon, Director, Economy, Estaciones, Eventos, Facciones, Flota, IANave, Radio,
    SOLAR_SYSTEMS, broadcastEventToSystem, ciudadPorId, createShip, preciosDeCiudad, sendToPlayer,
    ships, wss } = ctx);
}

// Se calculan en arranca(): dependen de otros trozos.
let eventos, proximoSorteo, DERELICTO_PRIMERO, DERELICTO_REPOSICION, sinDerelictoDesde,
    ultimaFirma, catalogo, mundoDeLaRadio, director, directorGuardado;

// La estacion abandonada fija (ver Eventos.DERELICTO_*): desde cuando no hay
// ninguna en curso. Al arrancar cuenta como si faltase desde hace un rato,
// de modo que la primera llega a los DERELICTO_PRIMERO_MS.
const DERELICTO_FIJO = process.env.NAVES_DERELICTO_FIJO !== '0';

/**
 * Los pilotos de verdad. No los NPC ni las rocas: es la lista contra la
 * que se comprueba si algo puede aparecer o desaparecer sin que se note.
 * Los posados cuentan -desde la plataforma se ve el cielo.
 */
function jugadores() {
    const out = [];
    for (const s of ships.values()) {
        if (s.isNPC || s.isDestroyed) continue;
        if (s.entityType && s.entityType !== 'ship') continue;
        out.push(s);
    }
    return out;
}

/**
 * Los tres sitios de un evento en coordenadas del mundo: la ciudad a la
 * que se lleva la carga, el cinturon donde se pica y la puerta por la que
 * la flota entra y sale.
 *
 * Lo calcula el servidor porque es el unico que sabe donde estan los
 * planetas y sus ciudades; npc_flota.js solo pilota hacia puntos.
 */
function sitiosDe(ev) {
    const planeta = ships.get(ev.planetaId);
    if (!planeta) return null;
    const centro = { x: planeta.x, y: planeta.y, z: planeta.z };
    const radio = planeta.radius || 7000;
    const c = ciudadPorId(ev.sistema, ev.ciudadId);
    let ciudad;
    if (c && c.nx !== undefined) {
        // Por encima de la cubierta: la flota descarga en vuelo
        // estacionario sobre la plataforma. Posarla de verdad seria
        // meterla en el modelo de vuelo atmosferico entero para no ganar
        // nada que se vea.
        const r = (c.deckRadius || radio) + 350;
        ciudad = {
            x: centro.x + c.nx * r, y: centro.y + c.ny * r,
            z: centro.z + c.nz * r,
        };
    } else {
        ciudad = { x: ev.x, y: ev.y, z: ev.z };
    }
    return {
        ciudad: ciudad,
        cinturon: { x: ev.x, y: ev.y, z: ev.z },
        entrada: Flota.entradaDe(ev, centro, radio),
        // Y el planeta, porque la flota vuela en linea recta y entre el
        // cinturon y la ciudad hay siete kilometros de roca. Sin esto los
        // mineros hacian el viaje POR DENTRO del planeta.
        centro: centro,
        // Por encima de la cordillera mas alta (unas 260 unidades).
        radioSuelo: radio + 400,
        radioAlto: radio + 4500,
    };
}

/** Las naves de la flota civil que ahora mismo existen. */
function navesDeFlota() {
    const out = [];
    for (const s of ships.values()) {
        if (s.deFlota) out.push(s);
    }
    return out;
}

/** Todos los eventos que afectan al sistema de una nave. */
function eventosDe(systemId) {
    return eventos.filter((ev) => ev.sistema === systemId);
}

/**
 * Los que siguen dando SITIO AL QUE IR. No es lo mismo que estar vivo.
 *
 * Un evento vive hasta que termina de recuperar el precio, que puede ser
 * un dia entero despues; pero en cuanto la veta se agota -o se cierra su
 * ventana- ya no hay nada alli que hacer. Y una flecha que apunta a algo
 * que ya no existe es peor que no tener flecha: manda al piloto a volar
 * setenta y seis metros para encontrarse el vacio.
 *
 * El precio sigue recuperandose por su cuenta; eso no necesita que nadie
 * vaya a ningun sitio.
 */
function eventosNavegables(systemId, ahora) {
    return eventosDe(systemId).filter((ev) => Eventos.navegable(ev, ahora));
}

/**
 * Pone el mundo al dia con los eventos: crea y borra los asteroides de
 * cada cinturon segun si su ventana esta abierta.
 *
 * No hay "aplicar" ni "deshacer": se compara lo que deberia haber con lo
 * que hay. Asi da igual cuantos ticks se hayan perdido, o que el
 * servidor se haya reiniciado a media hora del evento.
 */
function sincronizaEventos(ahora) {
    const antes = eventos.length;
    eventos = Eventos.vivos(eventos, ahora);

    // El planeta de cada evento, venga de donde venga (sorteo, director,
    // buzon o el archivo de antes de este arreglo). Va antes del titular:
    // "Refineria Gamma" a secas hay una en cada planeta.
    for (const ev of eventos) {
        const planeta = ships.get(ev.planetaId);
        if (planeta) Eventos.ponPlaneta(ev, planeta.name);
    }

    // Las que TIENE que haber ahora mismo. `asteroidesDe` ya deja fuera
    // las vetas vacias: una roca agotada no es una roca a cero, es una
    // piedra que ya no esta. Asi el que llega tarde ve un cinturon
    // pelado, con huecos, y no un cinturon completo sin mineral.
    const debidas = new Set();
    for (const ev of eventos) {
        if (!Eventos.enEfecto(ev, ahora)) continue;
        for (const spec of Eventos.asteroidesDe(ev)) {
            debidas.add(spec.id);
            if (ships.has(spec.id)) continue;
            const roca = createShip(spec.id, spec.name, ev.sistema);
            roca.x = spec.x; roca.y = spec.y; roca.z = spec.z;
            roca.isNPC = true;
            roca.entityType = 'asteroid';
            roca.oreType = spec.oreType;
            roca.oreAmount = spec.oreAmount;
            roca.maxOre = spec.maxOre;
            roca.maxSpeed = 0;
            roca.deEvento = ev.id;
            // El indice es lo que ata la piedra a su apunte en el libro
            // del evento. Sin el, minar una roca descontaria de otra.
            roca.indiceVeta = spec.indice;
            ships.set(spec.id, roca);
        }
    }

    // Las naves de una batalla -o de una patrulla, que es una batalla con
    // un solo bando-, del mismo modo y por la misma razon: el libro dice
    // cual sigue en pie y cual exploto, asi que un reinicio a mitad de
    // combate no resucita a la flota entera con el casco lleno.
    for (const ev of eventos) {
        if (ev.tipo !== 'batalla' && ev.tipo !== 'patrulla') continue;
        if (!Eventos.enEfecto(ev, ahora)) continue;
        for (const spec of Batalla.navesDe(ev)) {
            debidas.add(spec.id);
            if (ships.has(spec.id)) continue;
            const nave = createShip(spec.id, spec.name, ev.sistema);
            Batalla.viste(nave, spec, ev);
            ships.set(spec.id, nave);
        }
    }

    // Las estaciones abandonadas: una entidad quieta donde diga el evento.
    // Lo de dentro -el plano, las cajas- no es una entidad del mundo: lo
    // lleva estaciones.js y solo lo reciben los que entran.
    for (const ev of eventos) {
        if (ev.tipo !== 'derelicto' || !Eventos.enEfecto(ev, ahora)) continue;
        const id = ev.id + '_est';
        debidas.add(id);
        if (ships.has(id)) continue;
        const est = createShip(id, '🛰️ Estación abandonada (nivel ' + ev.nivel + ')', ev.sistema);
        est.x = ev.x; est.y = ev.y; est.z = ev.z;
        est.isNPC = true;
        est.entityType = 'estacion_abandonada';
        est.maxSpeed = 0;
        est.deEvento = ev.id;
        est.nivelEstacion = ev.nivel;
        ships.set(id, est);
    }

    // Y las que ya no: se agotaron, se cerro la ventana o su evento
    // murio. Se buscan por la marca que llevan puesta y no por la lista de
    // eventos, que ya no las tiene: si no, un reinicio en mal momento
    // dejaria rocas huerfanas que nadie volveria a mirar.
    //
    // PERO NO SE BORRAN DELANTE DE NADIE. Si hay un piloto cerca, la
    // piedra se queda ahi -vacia, que es como se ha quedado- hasta que se
    // marche. Una roca de mas no le hace daño a nadie; una roca que se
    // esfuma a doscientos metros del morro rompe el mundo. Y si estaba
    // picando cuando venció el plazo, se queda con lo que le quedaba a la
    // piedra: el mundo no le quita de las manos lo que ya tenia.
    const testigos = jugadores();
    for (const [id, ent] of ships) {
        if (!ent.deEvento || debidas.has(id)) continue;
        // Los restos de un combate flotan su rato aunque su batalla ya
        // este decidida: son el premio de haber ido, y barrerlos en cuanto
        // gana un bando seria quitarselos de las manos al que iba a por
        // ellos.
        if (ent.esResto && ent.caduca > ahora) continue;
        if (Flota.alguienMira(ent, testigos, ent.systemId)) continue;
        // Con gente dentro, una estacion no se va: se quedaria caminando
        // por un sitio que ya no existe.
        if (ent.entityType === 'estacion_abandonada' && Estaciones.ocupada(ent.deEvento)) continue;
        ships.delete(id);
    }
    Estaciones.limpia(new Set(eventos.map((ev) => ev.id)));

    // EL TITULAR SALE CUANDO EMPIEZA, no cuando se crea. Mientras todos
    // los eventos empezaban al sortearse daba igual; desde que llegan
    // programados por el buzon, uno de mañana anunciado hoy es un spoiler
    // y uno de mañana anunciado mañana es una noticia. Va aqui, en el
    // unico sitio que ya compara la hora con cada evento, y queda apuntado
    // en el evento para que un reinicio no lo repita.
    for (const ev of eventos) {
        if (ev.anunciado || !Eventos.empezado(ev, ahora)) continue;
        ev.anunciado = true;
        console.log('[EVENTOS] ' + (ev.origen === 'admin' ? '(admin) ' : '') + ev.texto);
        broadcastEventToSystem(ev.sistema,
            Object.assign({ type: 's_noticia' }, Eventos.resumen(ev)));
    }

    // Se guarda si ha cambiado el NUMERO de eventos o lo que hay dentro de
    // ellos. Lo segundo es lo que faltaba: un reinicio a media veta la
    // devolvia a como estaba la ultima vez que se sorteo algo.
    const firmaAhora = Eventos.firma(eventos);
    if (eventos.length !== antes || firmaAhora !== ultimaFirma) {
        ultimaFirma = firmaAhora;
        Eventos.guarda(eventos);
    }
}

/**
 * Un tick de las batallas: pasar al libro lo que le queda a cada nave y
 * convertir en restos a las que acaban de caer.
 *
 * Va en el bucle de simulacion y no en el reloj de eventos porque una nave
 * puede caer en cualquier decima de segundo, y una nave destruida deja de
 * salir en el estado del mundo en el tick siguiente: si los restos
 * tardaran cinco segundos en aparecer, el jugador veria la explosion y
 * cinco segundos de vacio.
 *
 * Aqui es donde el disparo del jugador cuenta igual que el de un NPC. No
 * hay ninguna linea que hable del jugador: se mira lo que le queda a la
 * nave, la haya tocado quien la haya tocado.
 */
function sincronizaBatallas(ahora) {
    for (const ev of eventos) {
        if (ev.tipo !== 'batalla' && ev.tipo !== 'patrulla') continue;
        for (const id of Batalla.idsNaves(ev)) {
            const nave = ships.get(id);
            if (!nave) continue;
            const cayo = Batalla.apunta(ev, nave);
            if (!cayo) continue;

            const spec = Batalla.restosDe(ev, nave, ahora);
            const restos = createShip(spec.id, spec.name, ev.sistema);
            restos.x = spec.x; restos.y = spec.y; restos.z = spec.z;
            restos.isNPC = true;
            restos.entityType = 'asteroid';
            restos.oreType = spec.oreType;
            restos.oreAmount = spec.oreAmount;
            restos.maxOre = spec.maxOre;
            restos.maxSpeed = 0;
            restos.deEvento = ev.id;
            restos.esResto = true;
            restos.caduca = spec.caduca;
            restos.modelo = spec.modelo;
            ships.set(spec.id, restos);
            ships.delete(nave.id);

            broadcastEventToSystem(ev.sistema, {
                type: 's_ship_destroyed',
                shipId: nave.id,
                killerId: '',
            });
            if (ev.tipo === 'batalla') {
                console.log('[BATALLA] cae ' + nave.name + ' | ' + ev.faccionA
                    + ' ' + Eventos.fuerzaDe(ev, 'a') + ' - '
                    + Eventos.fuerzaDe(ev, 'b') + ' ' + ev.faccionB);
            } else {
                console.log('[PATRULLA] cae ' + nave.name + ' | quedan '
                    + Eventos.restante(ev) + ' de casco en la patrulla');
            }
        }
        if (ev.tipo === 'batalla') {
            if (Eventos.batallaResuelta(ev) && !ev.avisada) {
                ev.avisada = true;
                console.log('[BATALLA] la gana ' + Eventos.ganador(ev));
            }
        } else if (ev.tipo === 'patrulla') {
            if (Eventos.restante(ev) <= 0 && !ev.avisada) {
                ev.avisada = true;
                console.log('[PATRULLA] dispersada');
            }
        }
    }
}

/**
 * Las zonas por las que la flota civil no pasa.
 *
 * Dos cosas: una batalla abierta, y cualquier nave armada que le tenga
 * ganas a un civil. La segunda hace falta porque desde que el combate va
 * por facciones, un pirata SI le dispara a un minero -antes solo le
 * disparaba al jugador-, y un minero desarmado plantado al lado de un
 * pirata es un minero muerto y un evento que no se cierra nunca.
 */
function peligrosPara(sistema, ahora) {
    const out = Eventos.peligros(eventosDe(sistema), ahora, 1500);
    for (const s of ships.values()) {
        if (!s.isNPC || s.isDestroyed || s.systemId !== sistema) continue;
        if ((s.entityType || 'ship') !== 'ship') continue;
        if (!Facciones.esHostil(Facciones.de(s), 'civil')) continue;
        out.push({ x: s.x, y: s.y, z: s.z, radio: 1200, id: s.id });
    }
    return out;
}

/**
 * Lo mismo que `peligrosPara`, pero de LOS CUATRO sistemas a la vez, uno
 * por clave. Con Amamake y Rens ya poblados, un evento -o un pirata
 * suelto- puede estorbar en cualquiera de los cuatro, y la flota civil de
 * cada uno tiene que mirar el peligro de SU sistema, no siempre el de
 * Jita.
 */
function peligrosDeTodos(ahora) {
    const out = new Map();
    for (const sysId of Object.keys(SOLAR_SYSTEMS)) {
        out.set(sysId, peligrosPara(sysId, ahora));
    }
    return out;
}

/**
 * Los sistemas con un planeta poblado -con ciudades de verdad-, listos
 * para que el sorteo elija entre ellos.
 *
 * Antes esto devolvia SIEMPRE el primero que encontraba, que en el orden
 * de `SOLAR_SYSTEMS` es Jita: con Amamake y Rens ya con su propio
 * planeta, quedarse con el primero habria dejado a los otros tres sin un
 * solo hallazgo, escasez, batalla, patrulla, convoy o socorro jamas,
 * exactamente el mismo defecto que dejaba medio universo vacio.
 */
function sistemasConPlaneta() {
    const out = [];
    // Para que el director reparta (Director.eligeZona): donde hay pilotos.
    const conGente = new Set(jugadores().map((s) => s.systemId));
    for (const [sysId, sysData] of Object.entries(SOLAR_SYSTEMS)) {
        for (const ent of sysData.entities) {
            if (ent.type !== 'planet') continue;
            const planeta = ships.get(ent.id);
            if (!planeta || !planeta.cities || planeta.cities.length === 0) continue;
            // Las refinerias flotantes de un gaseoso no entran en los eventos
            // del mundo: ni cinturones ni flota civil bajando a ellas.
            if (planeta.gaseoso) continue;
            out.push({ sysId, ent, planeta, conJugadores: conGente.has(sysId) });
        }
    }
    return out;
}

/** Contexto para sortear un evento, en UN sistema con planeta elegido al azar. */
function contextoDeSorteo() {
    // El mismo reparto que el director: casi siempre donde hay pilotos.
    // (eligeZona mira `.planeta.conJugadores`: se envuelve cada uno.)
    const candidatos = Director.eligeZona(sistemasConPlaneta().map((x) => ({ x, planeta: x })), Math.random)
        .map((y) => y.x);
    if (candidatos.length === 0) return null;
    const { sysId, ent, planeta } = candidatos[Math.floor(Math.random() * candidatos.length)];
    return {
        sistema: sysId,
        planetaId: ent.id,
        radioPlaneta: planeta.radius || 7000,
        centro: { x: planeta.x, y: planeta.y, z: planeta.z },
        // Con su sitio: una escasez apunta a la ciudad que la
        // sufre, que es a donde hay que llevar la carga.
        ciudades: planeta.cities.map((c) => ({
            id: c.id, name: c.name,
            nx: c.nx, ny: c.ny, nz: c.nz,
            deckRadius: c.deckRadius,
        })),
    };
}

/**
 * Lo que un autor de eventos necesita saber del mundo, sacado de los
 * planetas que acaban de crearse. La app de administracion lo lee de
 * data/mundo.json: asi no hay ninguna lista de ciudades copiada a mano.
 */
function catalogoDelMundo() {
    const planetas = [];
    for (const ent of ships.values()) {
        if (ent.entityType === 'planet') planetas.push(ent);
    }
    return Buzon.construyeCatalogo(
        Object.entries(SOLAR_SYSTEMS).map(([id, s]) => ({ id: id, nombre: s.name })),
        planetas, Date.now());
}

/**
 * Al cargarse un sistema generado (galaxia.js) durante la partida: sus
 * ciudades entran en el catalogo, o la app y la radio no las conocerian
 * hasta el siguiente arranque.
 */
function refrescaCatalogo() {
    if (!catalogo) return;
    catalogo = catalogoDelMundo();
    Buzon.guardaCatalogo(catalogo);
}

/**
 * Lee las cartas del buzon, admite o rechaza cada una y la archiva con la
 * respuesta. El servidor es el UNICO que escribe eventos.json: quien
 * quiera meter un evento deja una carta y espera contestacion.
 */
function procesaBuzon(ahora) {
    let cartas;
    try {
        cartas = Buzon.lee();
    } catch (e) {
        console.log('[BUZON] no se pudo leer: ' + e.message);
        return;
    }
    if (cartas.length === 0) return;
    let cambio = false;
    for (const carta of cartas) {
        let r;
        if (carta.error) {
            r = { ok: false, razon: 'JSON ilegible: ' + carta.error };
        } else if (carta.contenido && carta.contenido.accion === 'anular') {
            r = Buzon.anula(carta.contenido, ahora, eventos);
            if (r.ok) { eventos = r.lista; cambio = true; }
        } else {
            r = Buzon.admite(carta.contenido, ahora, { catalogo: catalogo, lista: eventos });
            if (r.ok) { eventos.push(r.evento); cambio = true; }
        }
        try {
            Buzon.archiva(carta, r, ahora);
        } catch (e) {
            console.log('[BUZON] no se pudo archivar ' + carta.nombre + ': ' + e.message);
        }
        console.log('[BUZON] ' + carta.nombre + ' -> ' + (r.ok ? 'aceptada' : 'rechazada: ' + r.razon));
    }
    if (cambio) {
        Eventos.guarda(eventos);
        ultimaFirma = Eventos.firma(eventos);
    }
}

/**
 * Que siempre haya una estacion abandonada en curso en algun sistema. No
 * cuenta para MAX_VIVOS: es aparte del sorteo, que sigue pudiendo sacar
 * otra. Si falta, se repone a los DERELICTO_REPOSICION_MS con el mismo
 * sorteo (sistema, planeta, sitio y nivel al azar), forzando el tipo.
 */
function reponeDerelicto(ahora) {
    if (!DERELICTO_FIJO) return;
    const hay = eventos.some((ev) => ev.tipo === 'derelicto' && Eventos.enCurso([ev], ahora).length > 0);
    if (hay) {
        sinDerelictoDesde = 0;
        return;
    }
    if (!sinDerelictoDesde) sinDerelictoDesde = ahora;
    if (ahora - sinDerelictoDesde < DERELICTO_REPOSICION) return;
    const ev = Eventos.sortea(contextoDeSorteo(), ahora, 'derelicto');
    if (!ev) return;
    sinDerelictoDesde = 0;
    eventos.push(ev);
    Eventos.guarda(eventos);
    console.log(`[EVENTOS] estacion abandonada fija: ${ev.id} en ${ev.sistema}, nivel ${ev.nivel}`);
    sincronizaEventos(ahora);
}

// EL DIRECTOR (director.js) sustituye al sorteo de siempre: arcos de
// eventos encadenados, con memoria para no repetirse y texto procedural.
// NAVES_DIRECTOR=0 vuelve al sorteo viejo.
const DIRECTOR = process.env.NAVES_DIRECTOR !== '0';

/** Todos los planetas con ciudades, con lo que el director necesita de cada uno. */
function mundoDelDirector() {
    return sistemasConPlaneta().map(({ sysId, ent, planeta, conJugadores }) => ({
        sistema: sysId,
        conJugadores,
        planetaId: ent.id,
        radioPlaneta: planeta.radius || 7000,
        centro: { x: planeta.x, y: planeta.y, z: planeta.z },
        ciudades: planeta.cities.map((c) => ({
            id: c.id, name: c.name, role: c.role,
            nx: c.nx, ny: c.ny, nz: c.nz,
            deckRadius: c.deckRadius,
        })),
    }));
}

/**
 * Los pasos de tierra del director a los que ya les toca (ver
 * Director.tierraListos). Los siembra server.js en su reloj de salvamento,
 * que es el que sabe de incidentes y los cuenta a los sistemas.
 */
function tierraDelDirector(ahora) {
    if (!DIRECTOR || !director) return [];
    const listos = Director.tierraListos(director, ahora);
    if (listos.length) Director.guarda(director);
    return listos;
}

function arranca() {
    // ------------------------------------------------------------
    //  EVENTOS DEL MUNDO
    //
    //  Se cargan del disco descartando los que ya han pasado -no hay nada
    //  que limpiar, un evento muerto simplemente no cuenta- y a partir de
    //  ahi el mundo se sortea solo: cada rato puede aparecer un cinturon
    //  nuevo en algun sitio.
    //
    //  El ejecutor es esto de aqui y nada mas. La idea es que algun dia los
    //  eventos los escriba una herramienta de autoria y lleguen por la cola
    //  del archivo; el servidor no tiene por que enterarse de quien los
    //  escribio, solo de que pasan por Eventos.valida().
    // ------------------------------------------------------------
    eventos = Eventos.carga(Date.now());

    if (eventos.length > 0) {
        console.log('[EVENTOS] ' + eventos.length + ' en curso al arrancar');
    }

    proximoSorteo = Date.now() + (Ajustes.valor('eventos_intervalo_min') * 60000);

    // (Las pruebas acortan los plazos con estas dos variables.)
    DERELICTO_PRIMERO = Number(process.env.NAVES_DERELICTO_PRIMERO_MS) || Eventos.DERELICTO_PRIMERO_MS;

    DERELICTO_REPOSICION = Number(process.env.NAVES_DERELICTO_REPOSICION_MS) || (Ajustes.valor('ev_derelicto_reposicion_min') * 60000);

    sinDerelictoDesde = Date.now() - DERELICTO_REPOSICION + DERELICTO_PRIMERO;

    // Lo ultimo que se escribio al disco. Sirve para no escribir cuando no ha
    // pasado nada y, sobre todo, para escribir cuando SI ha pasado: lo que
    // ocurre dentro de un evento -la veta que se vacia, las naves que caen-
    // cambia cada segundo y antes no se guardaba nunca.
    ultimaFirma = Eventos.firma(eventos);

    // El mundo se pone al dia YA, no en el primer latido del reloj. Si no,
    // durante los primeros cinco segundos el cinturon de un evento que sigue en
    // curso no existe -y la flota, que va a diez por segundo, sale de casa
    // antes que sus propias rocas.
    sincronizaEventos(Date.now());

    catalogo = catalogoDelMundo();

    Buzon.guardaCatalogo(catalogo);

    // LA RADIO DEL MUNDO (server/radio/). Una sola emision para todos: cada
    // cambio de lo que suena sale a todos los clientes, esten en el sistema
    // que esten. Late cada segundo, aparte del reloj de eventos, que va de
    // cinco en cinco: un corte de noticia con cinco segundos de retraso ya se
    // nota.
    Radio.inicia((mensaje) => {
        const payload = JSON.stringify(mensaje);
        for (const cliente of wss.clients) {
            if (cliente.readyState === 1) cliente.send(payload);
        }
    });

    // LA IA DE LA NAVE (server/ia_nave/): la voz de a bordo de cada piloto.
    // Solo pregraba cuando el locutor de la radio no esta ocupado: la misma GPU.
    IANave.inicia({
        envia: (id, mensaje) => sendToPlayer(id, mensaje),
        seguridadDe: (sys) => (SOLAR_SYSTEMS[sys] && SOLAR_SYSTEMS[sys].security !== undefined ? SOLAR_SYSTEMS[sys].security : 1),
        radioLibre: Radio.locutorLibre,
        // Las ayudas al novato (novato.js) oyen todos los momentos: hitos y avisos.
        alMomento: (s, momento) => require('../novato').momento(s, momento),
    });
    // LA TORRE DE CONTROL de cada ciudad (server/torre/), con la voz de Cintia.
    Torre.inicia({
        envia: (id, mensaje) => sendToPlayer(id, mensaje),
        radioLibre: Radio.locutorLibre,
        // Al salir de su espacio, si hay emboscadas recientes o una guarida en la region.
        piratasCerca: (ship) => {
            for (const pl of ctx.ships.values()) {
                if (pl.entityType !== 'planet' || pl.systemId !== ship.systemId || pl.gaseoso) continue;
                const dx = ship.x - pl.x, dy = ship.y - pl.y, dz = ship.z - pl.z;
                const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
                if (d - (pl.radius || 7000) > 8000) continue;
                return Emboscadas.zonaCaliente(pl, [dx / d, dy / d, dz / d], BasesMundo.deLPlaneta(pl.id));
            }
            return false;
        },
    });

    mundoDeLaRadio = (() => {
        const ciudades = [];
        const conSistema = [];
        for (const sys of catalogo.sistemas) {
            for (const p of sys.planetas) {
                ciudades.push(...p.ciudades);
                for (const c of p.ciudades) conSistema.push({ sistema: sys.id, ciudad: c });
            }
        }
        return {
            ciudades: ciudades.length,
            sistemas: catalogo.sistemas.filter((x) => x.planetas.length).length,
            roles: [...new Set(ciudades.map((c) => c.rol).filter(Boolean))],
            // Para el boletin del mercado: de cada mineral, la ciudad que mejor
            // lo paga y la que peor, AHORA (eventos y oferta local incluidos,
            // el mismo precio que se cobra). `base` es la media de todas las
            // ciudades: lo que se sale de ella es lo que merece boletin.
            mercado: (ahora) => {
                const out = [];
                const tablas = conSistema.map((x) => ({ x: x,
                    precios: preciosDeCiudad(x.sistema, x.ciudad.rol, x.ciudad.id, ahora) }));
                for (const ore of Economy.ORE_TYPES) {
                    let mejor = null, peor = null, suma = 0;
                    for (const t of tablas) {
                        const p = t.precios[ore] || 0;
                        suma += p;
                        if (!mejor || p > mejor.p) mejor = { t: t, p: p };
                        if (!peor || p < peor.p) peor = { t: t, p: p };
                    }
                    if (!tablas.length) break;
                    const base = suma / tablas.length;
                    for (const m of (mejor === peor ? [mejor] : [mejor, peor])) {
                        out.push({ ore: ore, ciudad: m.t.x.ciudad.nombre, sistema: m.t.x.sistema, precio: m.p, base: base });
                    }
                }
                return out;
            },
            // Para el parte del tiempo (clima.js): los episodios que vienen
            // en las comarcas con pueblos de los planetas cargados.
            clima: (ahora) => Clima.pronostico(
                [...ships.values()].filter((e) => e.entityType === 'planet' && !e.gaseoso && e.puestos && e.puestos.length), ahora),
        };
    })();

    setInterval(() => {
        try {
            Radio.tick(Date.now(), eventos, mundoDeLaRadio);
        } catch (e) {
            console.log('[RADIO] error en la parrilla: ' + (e && e.stack));
        }
    }, 1000);

    director = Director.carga();

    directorGuardado = director.proximo;

    // Un solo reloj para los eventos, aparte del bucle de simulacion: esto
    // va en minutos y aquel en decimas de segundo.
    setInterval(() => {
        const ahora = Date.now();
        procesaBuzon(ahora);
        sincronizaEventos(ahora);
        reponeDerelicto(ahora);

        if (DIRECTOR) {
            const nuevos = Director.planifica(director, ahora, mundoDelDirector(), eventos);
            if (director.proximo !== directorGuardado) {
                directorGuardado = director.proximo;
                Director.guarda(director);
            }
            if (nuevos.length === 0) return;
            for (const ev of nuevos) {
                eventos.push(ev);
                console.log('[DIRECTOR] ' + ev.campana + ' ' + ev.tipo + ' en ' + ev.ciudadNombre
                    + (ev.inicio > ahora ? ' (dentro de ' + Math.round((ev.inicio - ahora) / 60000) + ' min)' : ''));
            }
            Eventos.guarda(eventos);
            sincronizaEventos(ahora);
            return;
        }

        if (ahora < proximoSorteo) return;
        proximoSorteo = ahora + (Ajustes.valor('eventos_intervalo_min') * 60000);
        // Cuentan los que YA HAN EMPEZADO. Los programados por el buzon no
        // pueden dejar el mundo sin sorteos hasta la semana que viene.
        if (Eventos.enCurso(eventos, ahora).length >= Ajustes.valor('eventos_max_vivos')) return;
        if (Math.random() > Ajustes.valor('eventos_probabilidad')) return;

        const ev = Eventos.sortea(contextoDeSorteo(), ahora);
        if (!ev) return;
        eventos.push(ev);
        Eventos.guarda(eventos);
        // La noticia la manda sincronizaEventos, UNA vez, en cuanto el evento
        // empieza: es el mismo camino para lo sorteado y para lo programado.
        sincronizaEventos(ahora);
    }, 5000);

    // El estado VIVO de los eventos abiertos. El titular se manda una vez,
    // pero lo que queda de una veta cambia mientras la flota trabaja, y sin
    // esto el piloto no tiene forma de saber que llega tarde hasta que esta
    // alli. Va aparte del estado del mundo -que sale diez veces por segundo-
    // porque esto cambia en minutos.
    //
    // Se manda la LISTA ENTERA y no lo que ha cambiado: son tres eventos como
    // mucho, y una lista completa arregla sola cualquier desajuste.
    setInterval(() => {
        // Y los de TODA la galaxia, para la pagina de EVENTOS de la cabina:
        // con solo los del sistema propio, el piloto ve "sin eventos" con
        // una estacion abandonada esperando dos saltos mas alla.
        const ahoraTodos = Date.now();
        const todos = eventos.filter((ev) => Eventos.navegable(ev, ahoraTodos)).map((ev) => {
            const sys = SOLAR_SYSTEMS[ev.sistema];
            const nombre = sys && sys.name ? String(sys.name).replace(/\s*\(.*$/, '') : ev.sistema;
            return Object.assign(Eventos.resumen(ev), { sistemaNombre: nombre });
        });
        for (const sysId of Object.keys(SOLAR_SYSTEMS)) {
            // SE MANDA AUNQUE ESTE VACIA, y esto no es un detalle: la lista
            // del cliente se reemplaza con la que llega, asi que callarse
            // cuando no queda ninguno deja el ultimo evento en pantalla para
            // siempre. Justo el caso que importa -el de "ya no hay nada
            // ahi"- es el que no se estaria contando.
            broadcastEventToSystem(sysId, {
                type: 's_eventos',
                eventos: eventosNavegables(sysId, Date.now()).map(Eventos.resumen),
                todos: todos,
            });
        }
    }, 4000);
}

module.exports = {
    conecta, arranca, jugadores, sitiosDe, navesDeFlota, eventosDe, eventosNavegables,
    sincronizaEventos, sincronizaBatallas, peligrosPara, peligrosDeTodos, sistemasConPlaneta,
    contextoDeSorteo, catalogoDelMundo, refrescaCatalogo, procesaBuzon, reponeDerelicto, mundoDelDirector, tierraDelDirector,
    get eventos() { return eventos; },
    get proximoSorteo() { return proximoSorteo; },
    get DERELICTO_FIJO() { return DERELICTO_FIJO; },
    get DERELICTO_PRIMERO() { return DERELICTO_PRIMERO; },
    get DERELICTO_REPOSICION() { return DERELICTO_REPOSICION; },
    get sinDerelictoDesde() { return sinDerelictoDesde; },
    get ultimaFirma() { return ultimaFirma; },
    get catalogo() { return catalogo; },
    get mundoDeLaRadio() { return mundoDeLaRadio; },
    get DIRECTOR() { return DIRECTOR; },
    get director() { return director; },
    get directorGuardado() { return directorGuardado; },
};
