/**
 * EL HANGAR DE CADA CIUDAD: una boca en la pista, un almacen para cada piloto.
 *
 * 12/10/2026, rehecho para muchos jugadores. Antes la ciudad tenia UNA plataforma que atendia una nave a la vez
 * de principio a fin: mientras alguien sacaba su nave y no despegaba, nadie mas podia aterrizar ni pedir la suya
 * ("plataforma ocupada"); una reserva de aterrizaje que nadie usaba la bloqueaba dos minutos; al desconectarse la
 * nave guardada se perdia ("no tienes nave en este hangar"); y una nave que se posaba con la plataforma ocupada
 * quedaba encima de la otra. Ahora:
 *
 *   - Cada NAVE lleva su propia secuencia (fase y cuando empezo). Guardar y pedir la nave no esperan a nadie: el
 *     almacen de la ciudad tiene sitio para todos y cada piloto ve su plataforma (el cliente dibuja la del suyo,
 *     ver PlanetCity._fase_del_hangar). Diez pilotos pueden sacar su nave a la vez.
 *   - Lo unico compartido es la BOCA del hangar, el pozo de la pista: solo una nave puede estar sobre ella
 *     posandose y bajando (espera, baja) o subiendo para despegar (sube, y unos segundos despues para que se
 *     aparte). Eso es poco tiempo (6 s al aterrizar, unos 10 al despegar), y nadie mas se posa encima mientras
 *     tanto: la nave que llega se queda sostenida en el aire (puedePosarse, en juego/bucle.js).
 *   - Para aterrizar hay una COLA por orden de llegada: la torre autoriza al primero y a los demas les dice su
 *     puesto. Una reserva que nadie usa caduca y pasa el turno.
 *   - Lo guardado va por PILOTO (el token de la cuenta, no el id de la conexion, que cambia al reconectar) y se
 *     guarda en disco (data/hangares.json): ni reconectar ni reiniciar el servidor pierde la nave.
 *
 *   aterrizar:  espera -> baja (la plataforma lleva la nave a la bahia) -> hunde (al almacen) -> GUARDADA (la nave
 *               desaparece del mundo; el piloto queda a pie en la bahia) -> vuelve (la plataforma vacia sube).
 *   pedirla:    pedida_baja -> pedida_hunde -> carga -> pedida_sube -> plataforma (la nave espera al piloto en la
 *               bahia, sin estorbar a nadie) -> sube (el ascensor la lleva a la pista al despegar).
 *
 * Como el ascensor y el tren del subte, es una FUNCION DEL TIEMPO: el servidor solo guarda la fase y cuando
 * empezo, y cada cliente calcula la altura. Las duraciones tienen que ser las de client/scripts/HangarCiudad.gd
 * (FASES).
 */
const fs = require('fs');
const path = require('path');
const { DATA } = require('./rutas');

const DUR = {
    espera: 1.2,
    baja: 5.0,
    hunde: 3.5,
    vuelve: 8.5,
    pedida_baja: 5.0,
    pedida_hunde: 3.5,
    carga: 0.6,
    pedida_sube: 3.5,
    // La subida al despegar la cronometra hangar_lift.js (ajuste hangar_ascensor_s); esto es lo que tarda el
    // ascensor en el cliente. La fase acaba cuando la nave se suelta (libera).
    sube: 5.0,
};
// Lo que sigue a cada fase. 'plataforma' y 'sube' no acaban solas; tras 'vuelve' la nave ya no tiene fase.
const SIGUE = {
    espera: 'baja', baja: 'hunde', hunde: 'vuelve', vuelve: null,
    pedida_baja: 'pedida_hunde', pedida_hunde: 'carga', carga: 'pedida_sube', pedida_sube: 'plataforma',
};
// Las fases en que la nave esta SOBRE la boca del pozo: mientras dure, ninguna otra se posa ni sube.
const EN_BOCA = new Set(['espera', 'baja', 'sube']);
// Las de guardar: si el piloto se desconecta en medio, la nave acaba guardada igual.
const GUARDANDO = new Set(['espera', 'baja', 'hunde', 'vuelve']);
const RESERVA_S = 120;      // lo que dura el turno de aterrizaje del primero de la cola si no llega a posarse
const COLA_VISTO_S = 15;    // quien espera en la cola y deja de pedir turno (se fue) sale de ella
const DESPEJE_S = 6;        // tras soltarse arriba, lo que la nave que despega aun ocupa la boca
const POR_TURNO_S = 20;     // lo que se calcula que tarda cada nave de la cola, para avisar del puesto
// La plataforma solo recoge lo que se posa SOBRE el pozo: a menos de esto del centro de la pista (el pozo mide 22 de
// radio y la Freelancer 19 de media envergadura, asi que hay margen para un posado a mano). Mas lejos se esta en la
// pista, posada como en el campo: sin hangar, y sin solaparse con quien baja por el pozo.
const CAPTURA_M = 60;
// Altura a la que se sostiene la nave que llega con la boca ocupada, hasta que se libera.
const RETENIDA_M = 35;

const fases = new Map();      // id de nave -> { ciudadId, fase, t0, clave }
const guardadas = new Map();  // clave del piloto (token) -> id de ciudad
const colas = new Map();      // id de ciudad -> [{ naveId, visto, turno }] (turno: desde cuando es el primero)
const despejes = new Map();   // id de ciudad -> { naveId, hasta }

// --- identidad -----------------------------------------------------------------------------------------------
// Se aceptan naves (objetos) o ids sueltos, que es lo que usan los bancos. Lo guardado va por la clave del piloto.
const idDe = (n) => (n && typeof n === 'object' ? n.id : n);
const claveDe = (n) => (n && typeof n === 'object' ? (n.token || n.id) : n);

// --- disco ---------------------------------------------------------------------------------------------------
const ARCHIVO = () => path.join(DATA, 'hangares.json');
let cargado = false;
let sucio = false;

function _carga() {
    if (cargado) return;
    cargado = true;
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        for (const [k, v] of Object.entries((d && d.guardadas) || {})) {
            if (typeof v === 'string' && v) guardadas.set(k, v);
        }
    } catch (e) { /* sin archivo todavia */ }
}

function _marca() { sucio = true; }

function guardaEnDisco(forzar = false) {
    if (!sucio && !forzar) return;
    // Solo las de pilotos de verdad: los bancos usan ids cortos y no deben llegar al disco.
    const o = {};
    for (const [k, v] of guardadas) if (String(k).length >= 8) o[k] = v;
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify({ guardadas: o }));
        fs.renameSync(tmp, ARCHIVO());
        sucio = false;
    } catch (err) {
        console.error('[HANGAR] no se pudo guardar:', err.message);
    }
}

let _intervalo = null;
/** Lo llama el servidor al arrancar: lee lo guardado y lo vuelca al disco cada pocos segundos. */
function arranca() {
    _carga();
    if (_intervalo) return;
    _intervalo = setInterval(() => guardaEnDisco(), 5000);
    if (_intervalo.unref) _intervalo.unref();
    process.on('exit', () => guardaEnDisco());
}

function _guarda(clave, ciudadId) {
    _carga();
    if (guardadas.get(clave) !== ciudadId) { guardadas.set(clave, ciudadId); _marca(); }
}

function _saca(clave) {
    _carga();
    if (guardadas.delete(clave)) _marca();
}

// --- fases de cada nave --------------------------------------------------------------------------------------

function _avanza(naveId, f, ahora, sucesos) {
    while (f.fase && SIGUE[f.fase] !== undefined && ahora >= f.t0 + DUR[f.fase] * 1000) {
        const hecho = f.fase;
        f.t0 += DUR[hecho] * 1000;
        f.fase = SIGUE[hecho];
        if (hecho === 'hunde') {
            _guarda(f.clave, f.ciudadId);
            sucesos.push({ tipo: 'guardada', naveId, ciudadId: f.ciudadId });
        }
        if (hecho === 'carga') sucesos.push({ tipo: 'sacada', naveId, ciudadId: f.ciudadId });
        if (f.fase === null) {
            fases.delete(naveId);
            return;
        }
    }
}

/** La fase de una nave al instante `ahora`, avanzada. Los sucesos que salgan los recoge `tick`. */
function _fase(naveId, ahora) {
    const f = fases.get(naveId);
    if (!f) return null;
    _avanza(naveId, f, ahora, _pendientes);
    return fases.get(naveId) || null;
}
// Sucesos que han salido al avanzar fuera de `tick` (al consultar): no se pierden, los entrega el siguiente tick.
let _pendientes = [];

/** La nave que ocupa la boca de la ciudad, o null. `excepto`: no contar esa. */
function ocupante(ciudadId, ahora, excepto) {
    for (const [id, f0] of fases) {
        if (id === excepto || f0.ciudadId !== ciudadId) continue;
        const f = _fase(id, ahora);
        if (f && EN_BOCA.has(f.fase)) return id;
    }
    const d = despejes.get(ciudadId);
    if (d) {
        if (ahora >= d.hasta) despejes.delete(ciudadId);
        else if (d.naveId !== excepto) return d.naveId;
    }
    return null;
}

/** Segundos que quedan para que la boca se libere (aproximado: para avisar al piloto). */
function _quedaBoca(ciudadId, ahora, excepto) {
    let queda = 0;
    for (const [id, f] of fases) {
        if (id === excepto || f.ciudadId !== ciudadId || !EN_BOCA.has(f.fase)) continue;
        let s = (f.t0 - ahora) / 1000;
        if (f.fase === 'espera') s += DUR.espera + DUR.baja;
        else if (f.fase === 'baja') s += DUR.baja;
        else s += DUR.sube + 0.4 + DESPEJE_S;
        queda = Math.max(queda, s);
    }
    const d = despejes.get(ciudadId);
    if (d && d.naveId !== excepto) queda = Math.max(queda, (d.hasta - ahora) / 1000);
    return Math.max(1, Math.ceil(queda));
}

// --- la cola para aterrizar ----------------------------------------------------------------------------------

function _cola(ciudadId, ahora) {
    let c = colas.get(ciudadId);
    if (!c) return [];
    // Fuera quien ya no pide turno y el primero que no ha llegado a posarse a tiempo.
    let cambio = true;
    while (cambio) {
        cambio = false;
        for (let i = 0; i < c.length; i++) {
            const e = c[i];
            const caduca = i === 0
                ? (e.turno && ahora - e.turno > RESERVA_S * 1000)
                : (ahora - e.visto > COLA_VISTO_S * 1000);
            if (caduca) { c.splice(i, 1); cambio = true; break; }
        }
    }
    if (c.length && !c[0].turno) c[0].turno = ahora;
    if (!c.length) colas.delete(ciudadId);
    return c;
}

function _quitaDeColas(naveId) {
    for (const [cid, c] of colas) {
        const i = c.findIndex((e) => e.naveId === naveId);
        if (i >= 0) c.splice(i, 1);
        if (!c.length) colas.delete(cid);
    }
}

/**
 * La nave pide turno para aterrizar (la torre o el aterrizaje automatico). Entra en la cola si no estaba;
 * `ok` cuando es la primera. Hay que volver a pedirlo mientras se espera (la torre lo hace cada tic): quien
 * deja de pedirlo sale de la cola.
 */
function reserva(ciudadId, nave, ahora) {
    const naveId = idDe(nave);
    // Si ya tiene fase en esta ciudad (saco la nave y no la ha soltado), no necesita turno.
    const f = _fase(naveId, ahora);
    if (f && f.ciudadId === ciudadId) return { ok: true, puesto: 1 };
    // En la cola de otra ciudad ya no.
    for (const [cid, c] of colas) {
        if (cid === ciudadId) continue;
        const i = c.findIndex((e) => e.naveId === naveId);
        if (i >= 0) { c.splice(i, 1); if (!c.length) colas.delete(cid); }
    }
    let c = colas.get(ciudadId);
    if (!c) { c = []; colas.set(ciudadId, c); }
    let e = c.find((x) => x.naveId === naveId);
    if (!e) { e = { naveId, visto: ahora, turno: 0 }; c.push(e); }
    e.visto = ahora;
    c = _cola(ciudadId, ahora);
    const i = c.findIndex((x) => x.naveId === naveId);
    if (i === 0) return { ok: true, puesto: 1 };
    if (i < 0) {
        // Su turno acaba de caducar: vuelve a la cola, al final.
        c.push({ naveId, visto: ahora, turno: 0 });
        colas.set(ciudadId, c);
        return { ok: false, motivo: 'plataforma_ocupada', puesto: c.length, espera: (c.length - 1) * POR_TURNO_S };
    }
    return { ok: false, motivo: 'plataforma_ocupada', puesto: i + 1, espera: i * POR_TURNO_S };
}

/** Si la nave tiene turno en esta ciudad: es la primera de la cola o ya tiene una fase alli. */
function tieneTurno(ciudadId, nave, ahora) {
    const naveId = idDe(nave);
    const f = _fase(naveId, ahora);
    if (f && f.ciudadId === ciudadId) return true;
    const c = _cola(ciudadId, ahora);
    return c.length > 0 && c[0].naveId === naveId;
}

/** La nave deja de esperar turno (se ha ido de la zona). */
function retira(nave) { _quitaDeColas(idDe(nave)); }

/**
 * Si la nave puede tocar la plataforma ahora: la boca no la ocupa otra. Si no, el bucle la sostiene en el aire
 * hasta que se libere (asi nunca se posa una nave encima de otra).
 */
function puedePosarse(ciudadId, nave, ahora) {
    return !ocupante(ciudadId, ahora, idDe(nave));
}

/** Si la plataforma esta centrando la nave (recien posada): el bucle la lleva al centro del pozo. */
function centrando(nave, ahora) {
    const f = _fase(idDe(nave), ahora);
    return !!f && (f.fase === 'espera' || f.fase === 'baja');
}

// --- aterrizar, pedir, despegar ------------------------------------------------------------------------------

/**
 * La nave se ha posado en la plataforma. Empieza su secuencia. Si es de un piloto que ya tenia la nave guardada
 * aqui (vuelve a entrar en la partida), queda guardada directamente; y si por lo que sea la boca estuviera ocupada
 * por otra, tambien, para no dejar una encima de otra.
 */
function aterriza(ciudadId, nave, ahora) {
    const naveId = idDe(nave), clave = claveDe(nave);
    _carga();
    _quitaDeColas(naveId);
    if (guardadas.get(clave) === ciudadId) return { guardarYa: true };
    const f = _fase(naveId, ahora);
    if (f && f.ciudadId === ciudadId) return { guardarYa: false };
    if (ocupante(ciudadId, ahora, naveId)) {
        fases.delete(naveId);
        _guarda(clave, ciudadId);
        return { guardarYa: true };
    }
    fases.set(naveId, { ciudadId, fase: 'espera', t0: ahora, clave });
    return { guardarYa: false };
}

/** El piloto pide su nave en el terminal: solo si esta guardada en esta ciudad. No espera a nadie. */
function pide(ciudadId, nave, ahora) {
    const naveId = idDe(nave), clave = claveDe(nave);
    _carga();
    if (guardadas.get(clave) !== ciudadId) return { ok: false, motivo: 'no_tienes_nave_guardada' };
    const f = _fase(naveId, ahora);
    // Pedida dos veces: la primera sigue en marcha. Mientras la plataforma vacia vuelve ('vuelve') si se puede.
    if (f && f.ciudadId === ciudadId && f.fase !== 'vuelve') return { ok: false, motivo: 'ya_pedida' };
    _saca(clave);
    fases.set(naveId, { ciudadId, fase: 'pedida_baja', t0: ahora, clave });
    return { ok: true };
}

/**
 * El piloto pide despegar desde la plataforma. Empieza la subida ('sube') si la boca esta libre; si no, espera
 * unos segundos (`espera`).
 */
function despega(ciudadId, nave, ahora) {
    const naveId = idDe(nave), clave = claveDe(nave);
    const f = _fase(naveId, ahora);
    if (f && f.ciudadId === ciudadId && f.fase === 'sube') return { ok: true };
    if (f && f.ciudadId === ciudadId && f.fase !== 'espera' && f.fase !== 'plataforma') {
        return { ok: false, motivo: 'hangar_ocupado', espera: 5 };
    }
    if (ocupante(ciudadId, ahora, naveId)) {
        return { ok: false, motivo: 'boca_ocupada', espera: _quedaBoca(ciudadId, ahora, naveId) };
    }
    // Desde la bahia el ascensor sube entero. Recien posada (aun arriba, 'espera') ya esta en la pista: la fase
    // empieza acabada, para que la plataforma no baje y vuelva a subir; la boca sigue ocupada hasta que se suelte.
    const desdeArriba = !(f && f.ciudadId === ciudadId && f.fase === 'plataforma');
    fases.set(naveId, { ciudadId, fase: 'sube', t0: desdeArriba ? ahora - DUR.sube * 1000 : ahora, clave });
    return { ok: true };
}

/**
 * La nave sale de la plataforma (se suelta arriba, despega del suelo, se la lleva otro sitio): pierde su fase,
 * su turno y lo que tuviera guardado. Si estaba subiendo, aun ocupa la boca unos segundos.
 */
function libera(nave, ahora = Date.now()) {
    const naveId = idDe(nave);
    const f = fases.get(naveId);
    if (f && f.fase === 'sube') despejes.set(f.ciudadId, { naveId, hasta: ahora + DESPEJE_S * 1000 });
    fases.delete(naveId);
    _quitaDeColas(naveId);
    if (nave && typeof nave === 'object') _saca(claveDe(nave));
    else _saca(naveId);
}

/**
 * El piloto se desconecta. Lo que este en el hangar se queda en el ALMACEN: a medio guardar acaba guardada, y
 * pedida (o esperando en la bahia, o subiendo) vuelve a el. Asi al volver a entrar la encuentra en el terminal.
 * Una nave posada en la plataforma sin fase (no deberia pasar) tambien se guarda. Devuelve la ciudad o ''.
 */
function sale(nave, ahora = Date.now()) {
    const naveId = idDe(nave), clave = claveDe(nave);
    const f = fases.get(naveId);
    let ciudad = '';
    if (f) ciudad = f.ciudadId;
    else if (nave && typeof nave === 'object' && nave.isLanded && nave.landedCityId) ciudad = nave.landedCityId;
    fases.delete(naveId);
    _quitaDeColas(naveId);
    const d = f && despejes.get(f.ciudadId);
    if (d && d.naveId === naveId) despejes.delete(f.ciudadId);
    if (ciudad) _guarda(clave, ciudad);
    return ciudad;
}

/** Ciudad donde el piloto tiene la nave guardada, o ''. Para restaurarla al entrar en la partida. */
function ciudadDe(nave) {
    _carga();
    return guardadas.get(claveDe(nave)) || '';
}

/** Se olvida lo guardado (la ciudad ya no existe en su sistema). */
function olvida(nave) { _saca(claveDe(nave)); }

function estaGuardada(nave) { _carga(); return guardadas.has(claveDe(nave)); }

/**
 * La deja guardada en el almacen de una ciudad sin pasar por la plataforma: la nave de un pasajero que
 * llega a la ciudad en la nave de otro (juego/a_bordo.js). La pide en el terminal como cualquier otra.
 */
function guarda(nave, ciudadId) {
    libera(nave);
    _guarda(claveDe(nave), ciudadId);
}

/**
 * Fases de naves que ya no estan en la plataforma: volando, sin posar, sin estar guardada ni con el piloto a pie
 * (salio de la plataforma sin el despegue de siempre), o que ya no existen. `naveDe(id)` da la nave o null.
 */
function sueltaHuerfanas(naveDe, ahora = Date.now()) {
    const sueltas = [];
    for (const [id, f] of Array.from(fases)) {
        const n = naveDe(id);
        if (!n) {
            // Se fue sin pasar por `sale`: lo que estaba guardandose o en el almacen, se queda en el almacen.
            fases.delete(id);
            if (GUARDANDO.has(f.fase) || f.fase.startsWith('pedida') || f.fase === 'carga' || f.fase === 'plataforma') {
                _guarda(f.clave, f.ciudadId);
            }
            sueltas.push({ ciudadId: f.ciudadId, naveId: id });
            continue;
        }
        if (!n.isLanded && !n.guardada && !n.isParked && !n.isOnFoot) {
            libera(n, ahora);
            sueltas.push({ ciudadId: f.ciudadId, naveId: id });
        }
    }
    return sueltas;
}

/** Avanza todas las fases. Devuelve los sucesos (guardada / sacada) para que el servidor los aplique. */
function tick(ahora) {
    const sucesos = _pendientes;
    _pendientes = [];
    for (const [id, f] of Array.from(fases)) _avanza(id, f, ahora, sucesos);
    for (const cid of Array.from(colas.keys())) _cola(cid, ahora);
    for (const [cid, d] of Array.from(despejes)) if (ahora >= d.hasta) despejes.delete(cid);
    return sucesos;
}

/** Lo que se le cuenta al cliente de una nave: la fase de SU plataforma, cuando empezo y si esta guardada. */
function paraNave(ciudadId, nave, ahora) {
    _carga();
    const guardada = guardadas.get(claveDe(nave)) === ciudadId;
    const f = _fase(idDe(nave), ahora);
    if (f && f.ciudadId === ciudadId) return { fase: f.fase, t0: f.t0, guardada };
    return { fase: guardada ? 'guardada' : '', t0: 0, guardada };
}

/** Como esta la boca de una ciudad (torre, bancos y registro): quien la ocupa o tiene el turno, y la cola. */
function estado(ciudadId, ahora) {
    const ocupa = ocupante(ciudadId, ahora, null);
    const c = _cola(ciudadId, ahora);
    const fase = ocupa ? 'ocupada' : (c.length ? 'reservada' : 'libre');
    return { fase, naveId: ocupa || (c.length ? c[0].naveId : null), turno: c.length ? c[0].naveId : null,
        cola: c.map((e) => e.naveId) };
}

function _reinicia() {
    fases.clear(); guardadas.clear(); colas.clear(); despejes.clear();
    _pendientes = [];
    cargado = true;     // los bancos no leen el disco
    sucio = false;
}

module.exports = {
    DUR, SIGUE, EN_BOCA, RESERVA_S, COLA_VISTO_S, DESPEJE_S, CAPTURA_M, RETENIDA_M,
    arranca, guardaEnDisco,
    reserva, tieneTurno, retira, puedePosarse, centrando, ocupante, quedaBoca: _quedaBoca,
    aterriza, pide, despega, libera, sale, guarda, ciudadDe, olvida, estaGuardada,
    sueltaHuerfanas, tick, paraNave, estado, _reinicia,
};
