/**
 * PROTECCION DE LA PUERTA: lo que el servidor necesita para vivir detras de
 * Cloudflare (Cloudflare Tunnel) y aguantar a quien entre con malas ideas.
 *
 * Cloudflare para los ataques de red, pero no a alguien que conecte con el
 * juego y mande basura. Esto pone, por conexion y por IP:
 *   - un tamaño maximo de mensaje (MAX_MENSAJE, se le pasa a `ws`),
 *   - un cubo de mensajes por segundo: lo que rebosa se tira, y quien rebosa
 *     sin parar se echa,
 *   - un tope de conexiones abiertas a la vez y de conexiones nuevas por minuto,
 *   - un latido (ping) cada LATIDO_S: Cloudflare corta los WebSocket que pasan
 *     unos 100 s callados, y asi ademas se cierran las conexiones muertas.
 *
 * LA IP REAL. Detras del tunel todas las conexiones llegan de cloudflared, o
 * sea de 127.0.0.1; la del jugador viene en la cabecera CF-Connecting-IP. Esa
 * cabecera solo se cree si la conexion llega de la propia maquina (cloudflared
 * corre al lado): si el puerto estuviera abierto a internet, cualquiera podria
 * mandarla inventada. Sin cabecera y desde la propia maquina es un banco de
 * pruebas o el piloto de casa: no tiene limites.
 *
 * Todo se cambia con variables de entorno, sin tocar codigo (ver mas abajo).
 * NAVES_LIMITA_LOCAL=1 trata tambien lo local como de fuera: para medir con un
 * cliente de verdad si el juego se acerca a los limites.
 */

const num = (v, def) => (Number.isFinite(Number(v)) && v !== undefined && v !== '' ? Number(v) : def);

// Lo mas grande que puede mandar un cliente de una vez. El cliente no manda
// nada ni de lejos tan grande (lo grande va del servidor al cliente); el de
// fabrica de `ws` son 100 MB, que es una invitacion a llenar la memoria.
const MAX_MENSAJE = num(process.env.NAVES_MAX_MENSAJE, 2 * 1024 * 1024);
// El cubo: se rellena a MSG_POR_S y caben MSG_RAFAGA. Holgado a proposito; el
// cliente manda el vuelo cada fotograma y algo mas encima.
const MSG_POR_S = num(process.env.NAVES_MSG_POR_S, 200);
const MSG_RAFAGA = num(process.env.NAVES_MSG_RAFAGA, 400);
// Mensajes tirados en una ventana de 10 s a partir de los cuales se le echa.
const TIRADOS_PARA_ECHAR = num(process.env.NAVES_TIRADOS_PARA_ECHAR, 2000);
// Conexiones abiertas a la vez desde una IP (una casa con varios jugadores
// comparte IP) y conexiones nuevas por minuto.
const CONEX_POR_IP = num(process.env.NAVES_CONEX_POR_IP, 6);
const CONEX_NUEVAS_MIN = num(process.env.NAVES_CONEX_NUEVAS_MIN, 30);
// El latido. Quien no contesta a DOS seguidos esta muerto.
const LATIDO_S = num(process.env.NAVES_LATIDO_S, 30);

// Codigos de cierre propios (4000-4999 son libres para la aplicacion).
const CIERRE_INUNDA = 4008;

const abiertasPorIp = new Map();     // ip -> conexiones abiertas
const nuevasPorIp = new Map();       // ip -> [marcas de tiempo del ultimo minuto]

function esLocal(dir) {
    return dir === '127.0.0.1' || dir === '::1' || dir === '::ffff:127.0.0.1';
}

/** La IP del jugador y si hay que aplicarle limites. */
function ipDe(req) {
    const directa = (req.socket && req.socket.remoteAddress) || '';
    if (esLocal(directa)) {
        const cf = req.headers['cf-connecting-ip'];
        if (typeof cf === 'string' && cf.trim()) return { ip: cf.trim(), limitada: true };
        return { ip: directa, limitada: !!process.env.NAVES_LIMITA_LOCAL };
    }
    return { ip: directa.replace(/^::ffff:/, ''), limitada: true };
}

/**
 * Para `ws` (opcion verifyClient): rechaza la conexion antes de abrirla si la
 * IP ya tiene demasiadas abiertas o ha abierto demasiadas este minuto.
 */
function verifyClient(info, cb) {
    const { ip, limitada } = ipDe(info.req);
    if (!limitada) return cb(true);
    const ahora = Date.now();
    const nuevas = (nuevasPorIp.get(ip) || []).filter((t) => ahora - t < 60000);
    if ((abiertasPorIp.get(ip) || 0) >= CONEX_POR_IP || nuevas.length >= CONEX_NUEVAS_MIN) {
        console.log(`[PROTECCION] ${ip}: conexion rechazada (demasiadas)`);
        nuevasPorIp.set(ip, nuevas);
        return cb(false, 429, 'Demasiadas conexiones');
    }
    nuevas.push(ahora);
    nuevasPorIp.set(ip, nuevas);
    cb(true);
}

/**
 * Al abrirse una conexion: le apunta la IP, la cuenta y le pone el cubo.
 * Devuelve la funcion que hay que llamar con cada mensaje: true si se
 * atiende, false si se tira.
 */
function vigila(socket, req) {
    const { ip, limitada } = ipDe(req);
    socket.ip = ip;
    socket.vivo = true;
    socket.on('pong', () => { socket.vivo = true; });
    // Sin oyente, un error de UNA conexion (mensaje de mas de MAX_MENSAJE, trama
    // mal formada) es una excepcion sin atrapar y tumba el servidor entero.
    // `ws` cierra la conexion por su cuenta; aqui solo se apunta.
    socket.on('error', (e) => console.log(`[PROTECCION] ${ip}: ${e.code || e.message}, conexion cerrada`));
    if (limitada) abiertasPorIp.set(ip, (abiertasPorIp.get(ip) || 0) + 1);
    socket.on('close', () => {
        if (!limitada) return;
        const n = (abiertasPorIp.get(ip) || 1) - 1;
        if (n <= 0) abiertasPorIp.delete(ip); else abiertasPorIp.set(ip, n);
    });
    if (!limitada) return () => true;

    let fichas = MSG_RAFAGA;
    let ultimo = Date.now();
    let tirados = 0, ventana = ultimo;
    return () => {
        const ahora = Date.now();
        fichas = Math.min(MSG_RAFAGA, fichas + (ahora - ultimo) / 1000 * MSG_POR_S);
        ultimo = ahora;
        if (fichas >= 1) { fichas -= 1; return true; }
        if (ahora - ventana > 10000) { ventana = ahora; tirados = 0; }
        if (tirados === 0) console.log(`[PROTECCION] ${ip}: manda demasiado, se tiran mensajes`);
        if (++tirados >= TIRADOS_PARA_ECHAR) {
            console.log(`[PROTECCION] ${ip}: se le echa por inundar`);
            socket.close(CIERRE_INUNDA, 'demasiados mensajes');
        }
        return false;
    };
}

/** El latido: un ping a todos cada LATIDO_S; quien no contesto al anterior, fuera. */
function arrancaLatido(wss) {
    const t = setInterval(() => {
        for (const s of wss.clients) {
            if (!s.vivo) { s.terminate(); continue; }
            s.vivo = false;
            try { s.ping(); } catch (e) { /* ya cerrandose */ }
        }
    }, LATIDO_S * 1000);
    t.unref();
    wss.on('close', () => clearInterval(t));
}

module.exports = { MAX_MENSAJE, verifyClient, vigila, arrancaLatido, ipDe, CIERRE_INUNDA };
