/**
 * ============================================================
 *  LA FLOTA QUE RESPONDE A LOS EVENTOS
 *
 *  Cuando se anuncia una veta, alguien mas va a por ella. Cuando a una
 *  ciudad le falta mineral, alguien se lo lleva. Esos "alguien" son estos
 *  NPC: mineros que salen al cinturon, cargan y descargan en la ciudad, y
 *  cargueros que traen carga de fuera a la ciudad que la necesita.
 *
 *  POR QUE EXISTEN. Un evento cuyo efecto solo depende del reloj es un
 *  anuncio: pasa el rato y se apaga. Lo que convierte el anuncio en una
 *  situacion es que haya competencia. La veta se acaba porque se la
 *  llevan, y la escasez se cierra porque llega carga, asi que llegar
 *  tarde no es "llegar cuando el numero ya bajo": es llegar y encontrarse
 *  el cinturon pelado, con las piedras que faltan y los mineros de otro
 *  volviendo cargados. El precio y el paisaje cuentan la misma historia
 *  porque salen del mismo apunte -el de eventos.js-, y ese apunte lo
 *  mueven estos NPC igual que lo mueve el jugador con su laser.
 *
 *  NADA DESAPARECE DELANTE DE NADIE. Es la regla que manda sobre las
 *  demas en este archivo. Un NPC que ha terminado no se borra donde se le
 *  ve: pone rumbo afuera y se va, y solo deja de existir cuando esta
 *  lejos y nadie tiene un ojo encima. Lo mismo valen las rocas (eso lo
 *  hace server.js con la misma funcion de aqui, `alguienMira`). Cuesta
 *  cuatro lineas y es la diferencia entre un mundo y un decorado que se
 *  monta y desmonta cuando miras a otro lado.
 *
 *  LOS MODELOS SON DATOS. Hoy hay uno o dos cascos y todos los NPC usan
 *  el generado por el cliente. Manaña habra mallas de verdad, y no puede
 *  hacer falta tocar la faena para ponerlas: cada oficio dice de que
 *  `modelo` es, el nombre viaja en el estado del mundo y el cliente lo
 *  traduce a malla en UN sitio (client/scripts/ModelosNave.gd). Cambiar
 *  un minero por un remolcador de tres mallas es añadir una fila a esa
 *  tabla, aqui no se toca nada.
 *
 *  Modulo aparte, como el resto de la logica: server.js abre el puerto al
 *  cargarse y esto hay que poder medirlo sin levantar un servidor. Todo
 *  lo que este archivo sabe del mundo entra por el contexto de
 *  `actualiza`, asi que un banco puede darle un mundo de mentira.
 * ============================================================
 */

const Eventos = require('./eventos.js');
const Ajustes = require('./ajustes');
const Rodeo = require('./rodeo.js');

// ------------------------------------------------------------
//  Los oficios
//
//  Una fila por tipo de nave de la flota. Todo lo que distingue a un
//  minero de un carguero esta aqui: si hace falta un tercer oficio
//  -un remolcador que recoja restos, un patrullero de aduanas- se añade
//  una fila y el resto del archivo no se entera.
// ------------------------------------------------------------
const OFICIOS = {
    // Va al cinturon, pica y baja la carga a la ciudad.
    //
    //   bodega 30 unidades y 18 s por unidad -> 9 minutos de picar por
    //   viaje. Es lento a proposito: con la flota picando al ritmo del
    //   jugador la veta se esfumaba en diez minutos y el evento no daba
    //   tiempo ni a llegar. El banco de ritmo fija el objetivo: la veta
    //   entera se agota en algo mas o menos la mitad de la ventana.
    minero: {
        modelo: 'minero_ligero',
        nombre: 'Minero',
        icono: '⛏',
        cuantos: 2,
        bodega: 30,
        ritmoS: 18.0,
        crucero: 60.0,
        alcance: 120.0,
        // A que distancia se queda de la roca para picar. NO es un
        // detalle: sin esto la nave vuela hacia el CENTRO de la piedra y
        // se mete dentro, porque solo deja de acercarse cuando ya esta a
        // tiro. Se vio jugando: el radar decia "minero a 11 m" y no habia
        // nada que ver, porque estaba dentro del asteroide.
        parada: 70.0,
        // El radio del sitio propio de cada nave sobre la ciudad o en la
        // puerta. Dos naves no pueden ocupar el mismo metro cubico.
        separacion: 180.0,
        descargaS: 20.0,
        cargaS: 0.0,
    },
    // Trae mineral de fuera a la ciudad que lo necesita. No pica: su
    // trabajo es el viaje.
    //
    //   Pesado y lento (35 m/s): un carguero rapido cerraba la escasez de
    //   una ciudad en veinte minutos de las tres horas que dura.
    carguero: {
        modelo: 'carguero_pesado',
        nombre: 'Carguero',
        icono: '📦',
        cuantos: 2,
        bodega: 20,
        ritmoS: 0.0,
        crucero: 35.0,
        alcance: 400.0,
        parada: 0.0,
        separacion: 260.0,
        descargaS: 30.0,
        cargaS: 30.0,
    },
};


/** Que oficio le toca a cada tipo de evento, o null si no le toca ninguno. */
function oficioDe(ev) {
    if (ev.tipo === 'descubrimiento') return 'minero';
    // Una escasez trae cargueros porque a la ciudad le falta algo; un
    // convoy trae los mismos cargueros porque hay mercancia de sobra
    // entrando -mismo trafico, historia economica al reves-.
    if (ev.tipo === 'escasez' || ev.tipo === 'convoy') return 'carguero';
    return null;
}


// ------------------------------------------------------------
//  Ver y no ver
// ------------------------------------------------------------

// Nada aparece ni desaparece a menos de esta distancia de un piloto.
//
// Cuatro kilometros: una nave pequeña a esa distancia es un punto, pero
// sigue dentro del radar (9 km), asi que lo que se ve es un contacto que
// entra o sale del sistema. Eso es lo que parece un sistema con trafico.
// Lo que no puede pasar -y esto lo impide- es que algo se esfume delante
// del morro.
const VISTA = 4000.0;


function _lejos(a, b) {
    const dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz);
}


/**
 * Si algun piloto tiene ese punto lo bastante cerca como para notar que
 * algo aparece o desaparece en el.
 *
 * La usa tambien server.js para las rocas del cinturon: la regla es una,
 * y tener dos seria tener una mal.
 */
function alguienMira(punto, jugadores, sistema) {
    for (const j of jugadores || []) {
        if (!j || j.isDestroyed) continue;
        if (sistema && j.systemId !== sistema) continue;
        if (_lejos(punto, j) < VISTA) return true;
    }
    return false;
}


/**
 * Si ese punto cae dentro de alguna zona peligrosa.
 *
 * AQUI ESTA LA CONSECUENCIA ECONOMICA DE UNA BATALLA, y no hay un solo
 * numero de precio de por medio. Un carguero que iba a cerrar una escasez
 * tiene que LLEGAR a la ciudad; si hay dos flotas disparandose encima de
 * la plataforma, no llega, la escasez sigue abierta y la ciudad sigue
 * pagando de mas. El precio sube porque nadie pudo traer la carga, que es
 * la unica razon decente para que suba un precio.
 *
 * Y sirve para lo otro: desde que el combate va por facciones, un pirata
 * le dispara a un minero. Un civil desarmado no tiene nada que hacer ahi,
 * asi que da media vuelta.
 */
function enPeligro(punto, peligros) {
    for (const p of peligros || []) {
        const dx = punto.x - p.x, dy = punto.y - p.y, dz = punto.z - p.z;
        const r = p.radio || 1500;
        if (dx * dx + dy * dy + dz * dz < r * r) return true;
    }
    return false;
}


// ------------------------------------------------------------
//  Sitios
//
//  Deterministas a partir de la semilla del evento: la flota de un evento
//  entra y sale siempre por el mismo sitio, y sigue haciendolo despues de
//  un reinicio. Es la misma regla que las rocas.
// ------------------------------------------------------------

/**
 * Por donde entra y sale la flota de un evento.
 *
 * Un poco por encima del cinturon, en una direccion que sale de la
 * semilla. No es la puerta estelar de verdad y no hace falta que lo sea:
 * lo que importa es que sea un sitio fijo, fuera de la ciudad, al que se
 * pueda ir y del que se pueda venir.
 */
function entradaDe(ev, centro, radioPlaneta) {
    const s = (ev.semilla || 0) % 100000;
    const a = (Math.sin(s * 0.7139) * 0.5 + 0.5) * Math.PI * 2.0;
    const b = (Math.sin(s * 1.3733) * 0.5 + 0.5) * Math.PI - Math.PI * 0.5;
    const r = (radioPlaneta || 7000) + 4500;
    return {
        x: (centro.x || 0) + Math.cos(b) * Math.cos(a) * r,
        y: (centro.y || 0) + Math.sin(b) * r * 0.4,
        z: (centro.z || 0) + Math.cos(b) * Math.sin(a) * r,
    };
}


// ------------------------------------------------------------
//  Ritmo
//
//  El numero de diseño de todo esto, puesto donde se puede medir.
//  server/tests/npc_flota.js comprueba que sale lo que se quiere, igual
//  que progresion.js comprueba lo que cuesta la primera bodega.
// ------------------------------------------------------------

/**
 * Minutos que tarda la flota en llevarse un evento entero, sin contar con
 * el jugador.
 *
 * `paseo` es el viaje de ida en unidades: del cinturon a la ciudad para un
 * minero, de la entrada a la ciudad para un carguero.
 */
function minutosParaAgotar(ev, paseo) {
    const clave = oficioDe(ev);
    if (!clave) return 0;
    const o = OFICIOS[clave];
    const viajes = Math.ceil(Eventos.restante(ev) / o.bodega);
    const picar = o.bodega * o.ritmoS;
    const andar = 2.0 * (paseo / o.crucero);
    const parado = o.descargaS + o.cargaS;
    return (viajes / o.cuantos) * (picar + andar + parado) / 60.0;
}


/** La ventana del evento en minutos, para comparar con lo anterior. */
function minutosDeVentana(ev) {
    return (ev.finEfecto - ev.inicio) / 60000.0;
}


// ------------------------------------------------------------
//  La faena
// ------------------------------------------------------------

// Las cinco cosas que puede estar haciendo una nave de la flota. No hay
// combate: son civiles, y npc_ai.js los deja en paz precisamente por
// llevar `oficio` puesto.
const VIENE = 'VIENE';      // entrando al sistema, hacia su tajo
const MINA = 'MINA';        // pegado a una roca, picando
const ENTREGA = 'ENTREGA';  // hacia la ciudad, a soltar la carga
const CARGA = 'CARGA';      // hacia la entrada, a por mas carga
const SEVA = 'SEVA';        // se acabo: rumbo afuera y a casa

// Cuanto se espera entre altas de un mismo evento, para que no aparezcan
// en formacion.
const ENTRE_ALTAS_MS = 25000;

// Estado transitorio de la flota, por evento. No se guarda en el evento a
// proposito: el evento es un dato validado que va al disco, y esto es
// cuando le toca dar de alta al siguiente. Si el servidor se reinicia, la
// flota se rehace sola -y debe hacerlo, porque los NPC tampoco persisten.
const _altas = new Map();


/** Prepara una nave recien creada como miembro de la flota. */
function viste(nave, ev, clave, indice) {
    const o = OFICIOS[clave];
    // El OFICIO es lo que la saca del sistema de combate: npc_ai.js pasa
    // de largo con cualquier nave que lo lleve. Un minero que dispara al
    // jugador no es una complicacion interesante, es un error.
    nave.oficio = clave;
    // Y SU BANDO. Sin esto un minero no tiene faccion, y una nave sin
    // faccion que sea NPC se toma por pirata -que es el defecto que
    // mantiene el mundo viejo funcionando-. Las consecuencias eran las
    // tres a la vez: los piratas dejaban en paz a los mineros porque los
    // veian de los suyos, la guardia les disparaba, y lo mas absurdo, la
    // propia flota se marcaba a si misma como zona peligrosa y se
    // bloqueaba el trabajo. Se vio contando naves por bando en el servidor
    // de verdad: salian cinco piratas y cero civiles, y cuatro de esos
    // cinco eran cargueros.
    nave.faccion = 'civil';
    // Y el MODELO es lo unico que el cliente necesita para ponerle malla.
    // Hoy no hay malla y usa el casco generado; el dia que la haya, esto
    // sigue diciendo lo mismo.
    nave.modelo = o.modelo;
    nave.isNPC = true;
    nave.entityType = 'ship';
    nave.deFlota = ev.id;
    nave.faena = VIENE;
    nave.espera = 0.0;
    nave.picoteo = 0.0;
    nave.bodegaNpc = clave === 'carguero' ? o.bodega : 0;
    nave.bodegaMax = o.bodega;
    nave.recursoNpc = ev.recurso;
    nave.rocaNpc = null;
    nave.maxSpeed = o.crucero;
    nave.speed = 0;
    // Civiles: no llevan nada con lo que disparar y no se les puede
    // reventar de un golpe por accidente.
    nave.weaponDamage = 0;
    nave.weaponRange = 0;
    nave.indiceFlota = indice;
    return nave;
}


/** El punto al que va una nave segun lo que este haciendo. */
function _destino(nave, ev, sitios) {
    if (nave.faena === ENTREGA) return sitios.ciudad;
    if (nave.faena === CARGA || nave.faena === SEVA) return sitios.entrada;
    if (nave.faena === VIENE) {
        return nave.oficio === 'minero' ? sitios.cinturon : sitios.ciudad;
    }
    return null;
}


/**
 * Si el camino recto de `a` a `b` atraviesa el planeta de `sitios`, y a
 * donde apuntar en su lugar si hace falta rodearlo. Vive en `rodeo.js`
 * -es el mismo calculo que usan ahora `c_approach`/`c_warp_to` y la IA de
 * combate, no solo esta flota- y aqui solo se traduce `sitios` a la forma
 * que esa libreria espera.
 */
function _atajaPorDentro(a, b, centro, r) {
    return Rodeo.atajaPorDentro(a, b, centro, r);
}


function _sinAtravesar(nave, destino, sitios) {
    if (!sitios || !sitios.centro || !sitios.radioSuelo) return destino;
    return Rodeo.rodeaUno(nave, destino, sitios);
}


/**
 * El sitio propio de una nave alrededor de un punto.
 *
 * Dos naves que van al mismo destino acaban en la misma coordenada
 * exacta, porque las dos vuelan hacia el punto hasta que lo alcanzan. Con
 * un asteroide eso es una nave dentro de una piedra; con la plataforma de
 * una ciudad, dos cargueros dentro el uno del otro. Cada una se queda en
 * un punto distinto de un circulo alrededor del sitio de verdad.
 *
 * El angulo va por el aureo (137,5 grados) porque reparte bien unos pocos
 * puntos sin que dos caigan cerca; con multiplos de 90 grados, el quinto
 * minero volveria al sitio del primero.
 */
function _apartadero(punto, nave, radio) {
    if (!(radio > 0.0)) return punto;
    const i = nave.indiceFlota || 0;
    const a = i * 2.3999632;
    return {
        x: punto.x + Math.cos(a) * radio,
        y: punto.y + ((i % 2 === 0) ? 1 : -1) * radio * 0.4,
        z: punto.z + Math.sin(a) * radio,
    };
}


/** Mueve la nave hacia un punto y devuelve lo que le queda. */
function _haciaEl(nave, p, dt) {
    const dx = p.x - nave.x, dy = p.y - nave.y, dz = p.z - nave.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
    if (d < 0.001) { nave.speed = 0; return d; }
    const v = Math.min(nave.maxSpeed, d / Math.max(dt, 0.0001));
    nave.x += (dx / d) * v * dt;
    nave.y += (dy / d) * v * dt;
    nave.z += (dz / d) * v * dt;
    nave.speed = v;
    // Orientacion, para que el cliente no las dibuje todas mirando al
    // mismo lado. Mismos angulos que usan los piratas.
    nave.rotY = Math.atan2(dx, dz) * (180.0 / Math.PI);
    nave.rotX = Math.atan2(dy, Math.sqrt(dx * dx + dz * dz)) * (180.0 / Math.PI);
    return d;
}


/**
 * La roca del evento con mena que este mas cerca, prefiriendo una que no
 * este cogida por otro minero. Null si no queda ninguna.
 *
 * Sin lo de "que no este cogida", los dos mineros de un evento van
 * siempre a la misma piedra -la mas cercana lo es para los dos-, se
 * amontonan y dejan el resto del cinturon intacto. Si todas estan
 * cogidas se comparte, que es mejor que quedarse parado.
 */
function _rocaLibre(nave, ev, naves, ocupadas) {
    let mejor = null;
    let mejorD = Infinity;
    let suplente = null;
    let suplenteD = Infinity;
    for (const id of Eventos.idsAsteroides(ev)) {
        const roca = naves.get(id);
        if (!roca || roca.isDestroyed || !(roca.oreAmount > 0)) continue;
        const d = _lejos(nave, roca);
        const cogida = ocupadas && ocupadas.has(id) && nave.rocaNpc !== id;
        if (cogida) {
            if (d < suplenteD) { suplenteD = d; suplente = roca; }
        } else if (d < mejorD) {
            mejorD = d; mejor = roca;
        }
    }
    return mejor || suplente;
}


/** Si al evento le queda faena para la flota. */
function _hayFaena(ev, ahora) {
    return Eventos.enEfecto(ev, ahora) && Eventos.restante(ev) > 0;
}


/**
 * Un tick de una nave de la flota.
 *
 * Devuelve `true` si hay que darla de baja del mundo. No la borra ella:
 * quien tiene el mapa es server.js, y una funcion que decide y otra que
 * ejecuta se pueden probar por separado.
 */
function pilota(nave, ev, ctx) {
    const o = OFICIOS[nave.oficio];
    if (!o) return true;
    const dt = ctx.dt;
    const ahora = ctx.ahora;
    const sitios = ctx.sitios;

    // Si donde hay que trabajar se han puesto a disparar, no se trabaja.
    // Con carga encima se pasa por la ciudad si la ciudad esta tranquila;
    // si tampoco lo esta, a casa con todo.
    if (nave.faena !== SEVA && ctx.peligros && ctx.peligros.length > 0) {
        const tajo = (nave.oficio === 'minero') ? sitios.cinturon : sitios.ciudad;
        if (enPeligro(tajo, ctx.peligros) || enPeligro(nave, ctx.peligros)) {
            nave.faena = (nave.bodegaNpc > 0
                && !enPeligro(sitios.ciudad, ctx.peligros)) ? ENTREGA : SEVA;
            nave.isMining = false;
            nave.miningTargetId = null;
        }
    }

    // El evento se acabo (o se lo llevaron): se recoge y se va. Nunca se
    // borra aqui mismo -eso es lo que haria desaparecer una nave delante
    // del jugador.
    if (!ev || (!_hayFaena(ev, ahora) && nave.faena !== ENTREGA && nave.faena !== SEVA)) {
        // Con la bodega hecha, primero pasa por la ciudad: la ultima
        // carga tambien cuenta.
        nave.faena = (nave.bodegaNpc > 0) ? ENTREGA : SEVA;
    }

    if (nave.faena === MINA) {
        const roca = _rocaLibre(nave, ev, ctx.naves, ctx.ocupadas);
        if (!roca || nave.bodegaNpc >= o.bodega) {
            nave.faena = ENTREGA;
            nave.rocaNpc = null;
        } else {
            nave.rocaNpc = roca.id;
            if (ctx.ocupadas) ctx.ocupadas.add(roca.id);
            // Se vuela al APARTADERO de la roca, no a la roca: el destino
            // es un sitio al lado de la piedra. Lo que decide si se puede
            // picar sigue siendo la distancia a la piedra.
            const donde = _apartadero(roca, nave, o.parada);
            _haciaEl(nave, _sinAtravesar(nave, donde, sitios), dt);
            const d = _lejos(nave, roca);
            if (d <= o.alcance) {
                nave.speed = 0;
                nave.isMining = true;
                nave.miningTargetId = roca.id;
                nave.picoteo += dt;
                if (nave.picoteo >= o.ritmoS) {
                    nave.picoteo = 0.0;
                    // POR AQUI se vacia la veta, y es el mismo camino que
                    // usa el laser del jugador: una unidad menos en el
                    // libro del evento y una unidad menos en la roca.
                    const sale = Eventos.extraeDeVeta(ev, roca.indiceVeta, 1);
                    if (sale > 0) {
                        roca.oreAmount = Math.max(0, roca.oreAmount - sale);
                        nave.bodegaNpc += sale;
                        if (ctx.pulso) ctx.pulso(nave, roca, sale);
                    }
                }
            } else {
                nave.isMining = false;
                nave.miningTargetId = null;
            }
            return false;
        }
    }

    nave.isMining = false;
    nave.miningTargetId = null;

    const p0 = _destino(nave, ev, sitios);
    if (!p0) return false;
    // Cada nave a su apartadero. La ciudad y la puerta son un punto solo y
    // hasta cuatro naves van a ellos.
    const p = _apartadero(p0, nave, o.separacion);
    // Se vuela al punto de paso si hace falta, pero lo que se mide para
    // saber si se ha llegado es la distancia al DESTINO de verdad: si no,
    // la nave se daria por llegada en el punto alto y descargaria a cuatro
    // kilometros de la plataforma.
    _haciaEl(nave, _sinAtravesar(nave, p, sitios), dt);
    const d = _lejos(nave, p);

    if (nave.faena === VIENE) {
        if (d <= o.alcance * 2.0) {
            nave.faena = (nave.oficio === 'minero') ? MINA : ENTREGA;
        }
        return false;
    }

    if (nave.faena === ENTREGA) {
        if (d > o.alcance * 2.0) return false;
        nave.speed = 0;
        nave.espera += dt;
        if (nave.espera < o.descargaS) return false;
        nave.espera = 0.0;
        // DESCARGA. Lo que trae cuenta contra la escasez de esta ciudad
        // si la hay -y da igual si el que lo trae es un carguero que
        // venia a eso o un minero que casualmente saco ese mineral del
        // cinturon de al lado. Que las dos cosas se cierren solas es lo
        // que hace que la economia parezca una y no dos.
        if (nave.bodegaNpc > 0) {
            const puesto = Eventos.entrega(ctx.eventos, ev.ciudadId,
                nave.recursoNpc, nave.bodegaNpc, ahora);
            if (ctx.descarga) ctx.descarga(nave, ev, nave.bodegaNpc, puesto);
            nave.bodegaNpc = 0;
        }
        if (!_hayFaena(ev, ahora)) {
            nave.faena = SEVA;
        } else {
            nave.faena = (nave.oficio === 'minero') ? MINA : CARGA;
        }
        return false;
    }

    if (nave.faena === CARGA) {
        if (d > o.alcance * 2.0) return false;
        nave.speed = 0;
        nave.espera += dt;
        if (nave.espera < o.cargaS) return false;
        nave.espera = 0.0;
        nave.bodegaNpc = o.bodega;
        nave.faena = VIENE;
        return false;
    }

    if (nave.faena === SEVA) {
        // Baja SOLO cuando ya esta en la puerta y nadie la ve irse. Si
        // hay alguien mirando se queda por ahi: una nave de mas en el
        // radar no le hace daño a nadie, y esfumarse delante del morro
        // si.
        if (d > o.alcance * 2.0) return false;
        return !alguienMira(nave, ctx.jugadores, nave.systemId);
    }

    return false;
}


/**
 * Un tick de toda la flota: da de alta lo que falte, pilota lo que hay y
 * devuelve las bajas.
 *
 * El contexto es todo lo que este modulo sabe del mundo:
 *
 *   ahora, dt        - reloj
 *   eventos          - los vivos, para poder entregar contra una escasez
 *   naves            - Map de todo lo que existe (para las rocas)
 *   flota            - las naves de la flota que ya existen
 *   jugadores        - para la regla de no aparecer ni desaparecer a la vista
 *   sitiosDe(ev)     - {ciudad, cinturon, entrada} en coordenadas del mundo
 *   crea(id, nombre, sistema) - crea la nave y la mete en el mundo
 *   borra(id)
 *   pulso, descarga  - avisos opcionales, para que server.js pueda
 *                      contarlo por el canal de la partida
 */
/**
 * Las zonas peligrosas DEL SISTEMA de ese evento, no de cualquier otro.
 *
 * `ctx.peligros` viajaba como una sola lista, calculada solo para Jita:
 * mientras el mundo fue un unico sistema con vida no se notaba, pero en
 * cuanto Amamake y Rens tuvieron su propio planeta -y su propia
 * posibilidad de patrulla o batalla-, una flota civil en Amamake seguia
 * mirando el peligro de Jita, que no es el suyo. Ahora `ctx.peligros` es
 * un Map por sistema, y cada nave o alta consulta el que le toca.
 */
function _peligrosDe(ctx, sistema) {
    if (!ctx.peligros) return [];
    if (typeof ctx.peligros.get === 'function') return ctx.peligros.get(sistema) || [];
    return ctx.peligros;
}


function actualiza(ctx) {
    const ahora = ctx.ahora;
    const bajas = [];
    // Las rocas que ya tiene cogidas alguien en esta vuelta, para que dos
    // mineros no se amontonen en la misma piedra dejando el resto intacto.
    const ocupadas = new Set();

    // --- Pilotar lo que hay ---
    const porEvento = new Map();
    for (const nave of ctx.flota) {
        const ev = (ctx.eventos || []).find((e) => e.id === nave.deFlota);
        const sitios = ev ? ctx.sitiosDe(ev) : null;
        if (!ev || !sitios) {
            // Sin evento no hay tajo: rumbo afuera con lo que ya sabe.
            nave.faena = SEVA;
            if (!alguienMira(nave, ctx.jugadores, nave.systemId)) {
                bajas.push(nave.id);
            }
            continue;
        }
        const n = (porEvento.get(ev.id) || 0) + 1;
        porEvento.set(ev.id, n);
        if (pilota(nave, ev, {
            dt: ctx.dt, ahora: ahora, sitios: sitios, naves: ctx.naves,
            eventos: ctx.eventos, jugadores: ctx.jugadores,
            pulso: ctx.pulso, descarga: ctx.descarga, ocupadas: ocupadas,
            peligros: _peligrosDe(ctx, ev.sistema),
        })) {
            bajas.push(nave.id);
            porEvento.set(ev.id, n - 1);
        }
    }
    for (const id of bajas) ctx.borra(id);

    // --- Dar de alta lo que falte ---
    //
    // De una en una y con espera entre medias: una flota que aparece
    // entera en el mismo tick entra en formacion militar, que es justo lo
    // que no es.
    for (const ev of ctx.eventos || []) {
        const clave = oficioDe(ev);
        if (!clave) continue;
        if (!_hayFaena(ev, ahora)) continue;
        const o = OFICIOS[clave];
        const hay = porEvento.get(ev.id) || 0;
        if (hay >= o.cuantos) continue;

        const cuando = _altas.get(ev.id) || 0;
        if (ahora < cuando) continue;

        const sitios = ctx.sitiosDe(ev);
        if (!sitios) continue;
        if (alguienMira(sitios.entrada, ctx.jugadores, ev.sistema)) continue;
        // Y no se manda a nadie hacia un tiroteo. Que la flota no salga es
        // lo que hace que la escasez se alargue: nadie decide que el
        // precio suba, simplemente no llega la carga.
        const tajo = (clave === 'minero') ? sitios.cinturon : sitios.ciudad;
        const peligrosEv = _peligrosDe(ctx, ev.sistema);
        if (enPeligro(tajo, peligrosEv) || enPeligro(sitios.entrada, peligrosEv)) {
            continue;
        }

        _altas.set(ev.id, ahora + (Ajustes.valor('flota_entre_altas_s') * 1000));
        const id = ev.id + '_' + clave + hay;
        const nombre = o.icono + ' ' + o.nombre + ' ' + _matricula(ev, hay)
            + ' (' + ev.recurso + ')';
        const nave = ctx.crea(id, nombre, ev.sistema);
        if (!nave) continue;
        viste(nave, ev, clave, hay);
        nave.x = sitios.entrada.x;
        nave.y = sitios.entrada.y;
        nave.z = sitios.entrada.z;
        porEvento.set(ev.id, hay + 1);
    }

    // Los eventos que ya no estan no tienen por que seguir ocupando la
    // tabla de altas.
    if (_altas.size > 0) {
        const vivos = new Set((ctx.eventos || []).map((e) => e.id));
        for (const id of Array.from(_altas.keys())) {
            if (!vivos.has(id)) _altas.delete(id);
        }
    }

    return bajas;
}


// Una matricula estable, para que dos mineros no se llamen igual.
const LETRAS = 'ABCDEFGHJKLMNPRSTUVXYZ';
function _matricula(ev, i) {
    const s = (ev.semilla || 0) + i * 977;
    return LETRAS[s % LETRAS.length] + LETRAS[(s >> 5) % LETRAS.length]
        + '-' + (100 + (s % 900));
}


/** Para los bancos y para server.js: olvidar la espera entre altas. */
function olvida() {
    _altas.clear();
}


module.exports = {
    OFICIOS,
    VISTA,
    VIENE, MINA, ENTREGA, CARGA, SEVA,
    oficioDe,
    alguienMira,
    enPeligro,
    entradaDe,
    atajaPorDentro: _atajaPorDentro,
    minutosParaAgotar,
    minutosDeVentana,
    viste,
    pilota,
    actualiza,
    olvida,
};
