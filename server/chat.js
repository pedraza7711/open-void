/**
 * ============================================================
 *  CHAT ENTRE PILOTOS
 *
 *  Lo minimo para que cruzarse con alguien sirva de algo: poder hablarle, y
 *  que lo dicho no se pierda al cerrar el juego.
 *
 *  Canales:
 *   - local     todo el sistema en el que estas.
 *   - cerca     las naves a menos de CERCA_M (o los que pasean por la misma
 *               ciudad, que tienen la nave al lado). El cliente lo pinta
 *               tambien como bocadillo sobre el nombre.
 *   - comercio  toda la galaxia, para comprar y vender. Uno cada
 *               ESPERA_COMERCIO_MS, o seria un muro de anuncios.
 *   - privado   a un piloto por su nombre. Si no esta conectado le queda en
 *               el buzon y lo ve al entrar ("Tienes 3 mensajes de Kira").
 *   - grupo     tu escuadron (grupos.js), este donde este cada uno. Se
 *               guarda: quien entra tarde lee lo que se dijo.
 *   - ayuda     toda la galaxia, para preguntar. Los pilotos nuevos llevan
 *               la marca 🌱 y los que ya han ayudado a alguno, la 🧭
 *               (novato.js): asi se ve quien pregunta y quien sabe.
 *
 *  Lo que se conserva (data/chat.json, escritura atomica como players.json):
 *  los ultimos HISTORIAL mensajes de cada canal local y del de comercio, los
 *  privados de cada piloto y a quien ignora. "cerca" no se guarda: es la
 *  conversacion de barra, y al volver ya no estas en esa barra.
 *
 *  Filtro: el mismo de las dedicatorias de la radio (radio/dedicatorias.js),
 *  pero aqui no se rechaza la frase: se tapa la palabra. Entre pilotos se
 *  habla como se habla; lo que no se quiere es leer insultos de la lista.
 *
 *  La logica (limpia, Limitador, Almacen) es pura y se prueba sin servidor
 *  en server/tests/chat.js; `atiende` y `alEntrar` son el pegamento con los
 *  sockets y los usa juego/conexiones.js.
 * ============================================================
 */
const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { grosero } = require('./radio/dedicatorias.js');

const LARGO_MAX = 300;
const HISTORIAL = 100;           // mensajes por canal que se guardan
const AL_ENTRAR = 50;            // los que se mandan al conectar o cambiar de sistema
const PRIVADOS_MAX = 200;        // privados por piloto
const CERCA_M = 5000;
const ESPERA_COMERCIO_MS = 30 * 1000;
// Rafaga: como mucho RAFAGA mensajes en RAFAGA_MS en cualquier canal.
const RAFAGA = 5;
const RAFAGA_MS = 10 * 1000;
const CANALES = ['local', 'cerca', 'comercio', 'privado', 'grupo', 'ayuda'];


/** Limpia un mensaje. {ok, texto} o {ok:false, motivo} para enseñar tal cual. */
function limpia(bruto) {
    let t = String(bruto == null ? '' : bruto)
        .replace(/[\u0000-\u001f\u007f]/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
    if (!t) return { ok: false, motivo: 'Mensaje vacío.' };
    if (t.length > Ajustes.valor('chat_largo_max')) t = t.slice(0, Ajustes.valor('chat_largo_max'));
    // Los enlaces no: son la puerta del spam y de las estafas.
    t = t.replace(/(https?:\/\/\S+|www\.\S+|\S+\.(com|net|org|es|gg|io|ru|xyz)\b\S*)/gi, '[enlace]');
    // Palabra a palabra, conservando lo demas tal cual.
    t = t.replace(/\S+/g, (p) => (grosero(p) ? '*'.repeat(Math.min(p.length, 6)) : p));
    // Gritar no: una frase casi toda en mayusculas se baja.
    const letras = t.replace(/[^\p{L}]/gu, '');
    const mayus = t.replace(/[^\p{Lu}]/gu, '');
    if (letras.length >= 10 && mayus.length / letras.length > 0.7) {
        t = t.toLowerCase();
        t = t.charAt(0).toUpperCase() + t.slice(1);
    }
    return { ok: true, texto: t };
}


/** Cuanto le queda a cada piloto para poder hablar. */
class Limitador {
    constructor() { this.rafagas = new Map(); this.comercio = new Map(); }

    /** Milisegundos de espera (0: puede hablar ya). */
    espera(quien, canal, ahora) {
        const r = (this.rafagas.get(quien) || []).filter((t) => ahora - t < (Ajustes.valor('chat_rafaga_s') * 1000));
        let ms = r.length >= Ajustes.valor('chat_rafaga') ? r[0] + (Ajustes.valor('chat_rafaga_s') * 1000) - ahora : 0;
        if (canal === 'comercio') {
            const c = this.comercio.get(quien);
            if (c !== undefined) ms = Math.max(ms, c + (Ajustes.valor('chat_espera_comercio_s') * 1000) - ahora);
        }
        return Math.max(0, ms);
    }

    apunta(quien, canal, ahora) {
        const r = (this.rafagas.get(quien) || []).filter((t) => ahora - t < (Ajustes.valor('chat_rafaga_s') * 1000));
        r.push(ahora);
        this.rafagas.set(quien, r);
        if (canal === 'comercio') this.comercio.set(quien, ahora);
    }
}


/**
 * Lo que sobrevive a un reinicio. `canales` va por clave de historial
 * ('local:Jita', 'comercio'); `privados` y `ignorados`, por token.
 */
class Almacen {
    constructor(archivo) {
        this.archivo = archivo;
        this.canales = {};
        this.privados = {};
        this.ignorados = {};
        this.sucio = false;
    }

    carga() {
        if (!this.archivo || !fs.existsSync(this.archivo)) return;
        try {
            const b = JSON.parse(fs.readFileSync(this.archivo, 'utf8'));
            this.canales = b.canales || {};
            this.privados = b.privados || {};
            this.ignorados = b.ignorados || {};
        } catch (e) {
            console.error('[CHAT] chat.json ilegible, se empieza limpio:', e.message);
        }
    }

    guarda() {
        if (!this.archivo || !this.sucio) return;
        this.sucio = false;
        const tmp = this.archivo + '.tmp';
        try {
            fs.mkdirSync(path.dirname(this.archivo), { recursive: true });
            fs.writeFileSync(tmp, JSON.stringify({
                canales: this.canales, privados: this.privados, ignorados: this.ignorados }));
            fs.renameSync(tmp, this.archivo);
        } catch (e) {
            console.error('[CHAT] no se pudo guardar:', e.message);
        }
    }

    anota(clave, msg) {
        const lista = this.canales[clave] || (this.canales[clave] = []);
        lista.push(msg);
        if (lista.length > HISTORIAL) lista.splice(0, lista.length - HISTORIAL);
        this.sucio = true;
    }

    ultimos(clave, n = AL_ENTRAR) {
        return (this.canales[clave] || []).slice(-n);
    }

    /** Un privado queda en el buzon de los DOS: quien lo manda tambien quiere ver la conversacion. */
    anotaPrivado(token, msg) {
        if (!token) return;
        const lista = this.privados[token] || (this.privados[token] = []);
        lista.push(msg);
        if (lista.length > PRIVADOS_MAX) lista.splice(0, lista.length - PRIVADOS_MAX);
        this.sucio = true;
    }

    privadosDe(token, n = AL_ENTRAR) {
        return (this.privados[token] || []).slice(-n);
    }

    ignora(token, nombre, si) {
        const n = String(nombre).toLowerCase();
        const lista = new Set(this.ignorados[token] || []);
        if (si) lista.add(n); else lista.delete(n);
        this.ignorados[token] = [...lista];
        this.sucio = true;
    }

    ignoraA(token, nombre) {
        return !!token && (this.ignorados[token] || []).includes(String(nombre).toLowerCase());
    }
}


const almacen = new Almacen(path.join(require('./rutas.js').DATA, 'chat.json'));
const limitador = new Limitador();
almacen.carga();
// Cada pocos segundos si ha cambiado algo, como el autoguardado de los pilotos.
setInterval(() => almacen.guarda(), 5000).unref();
process.on('exit', () => almacen.guarda());


function claveHistorial(canal, ship) {
    if (canal === 'grupo') {
        const g = grupoDe(ship.token);
        return g ? 'grupo:' + g.id : null;
    }
    return canal === 'local' ? 'local:' + ship.systemId : canal;
}

// grupos.js no depende del chat; se pide aqui y no arriba por si un dia si.
function grupoDe(token) {
    return require('./grupos.js').social.grupoDe(token);
}

function envia(socket, datos) {
    if (socket.readyState === 1) socket.send(JSON.stringify(datos));
}

/** Los clientes conectados y autenticados, con su nave. */
function* conectados(wss, ships) {
    for (const c of wss.clients) {
        if (c.readyState !== 1 || !c.token || c.sesionCerrada) continue;
        const nave = ships.get(c.playerId);
        if (nave) yield [c, nave];
    }
}

function distancia(a, b) {
    const dx = a.x - b.x, dy = a.y - b.y, dz = a.z - b.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz);
}


/**
 * Atiende un c_chat* de un piloto. Devuelve true si era un mensaje del chat.
 *   c_chat            {canal, texto, para?}
 *   c_chat_historial  {canal}            (al cambiar de sistema, o al abrir)
 *   c_chat_ignorar    {nombre, si}
 *   c_chat_reportar   {nombre, canal}
 */
function atiende(data, ship, socket, ctx) {
    const { wss, ships, Persist } = ctx;
    const ahora = Date.now();
    if (data.type === 'c_chat') {
        if (!socket.token) return envia(socket, { type: 's_chat_error', motivo: 'Entra con tu comandante para hablar.' }), true;
        const canal = String(data.canal || 'local');
        if (!CANALES.includes(canal)) return envia(socket, { type: 's_chat_error', motivo: 'Canal desconocido.' }), true;
        const r = limpia(data.texto);
        if (!r.ok) return envia(socket, { type: 's_chat_error', motivo: r.motivo }), true;
        const espera = limitador.espera(socket.token, canal, ahora);
        if (espera > 0) {
            return envia(socket, { type: 's_chat_error',
                motivo: 'Espera ' + Math.ceil(espera / 1000) + ' s antes de volver a escribir'
                    + (canal === 'comercio' ? ' en comercio.' : '.') }), true;
        }
        const msg = { canal, de: ship.name, deId: ship.id, texto: r.texto, t: ahora };
        // La marca del piloto nuevo (🌱) o de quien ya ha ayudado a alguno (🧭).
        const Novato = require('./novato');
        if (Novato.esNovato(ship)) msg.novato = true;
        else if (Novato.esGuia(ship)) msg.guia = true;

        if (canal === 'privado') {
            const para = String(data.para || '').trim();
            const tokenPara = Persist.tokenDeNombre(para);
            if (!tokenPara) return envia(socket, { type: 's_chat_error', motivo: 'No hay ningún piloto llamado "' + para + '".' }), true;
            if (tokenPara === socket.token) return envia(socket, { type: 's_chat_error', motivo: 'Hablar solo no cuenta.' }), true;
            msg.para = Persist.cargaFicha(tokenPara).name;
            limitador.apunta(socket.token, canal, ahora);
            almacen.anotaPrivado(socket.token, msg);
            let entregado = false;
            if (!almacen.ignoraA(tokenPara, ship.name)) {
                almacen.anotaPrivado(tokenPara, msg);
                for (const [c] of conectados(wss, ships)) {
                    if (c.token === tokenPara) { envia(c, Object.assign({ type: 's_chat' }, msg)); entregado = true; }
                }
            }
            // A quien lo manda, su copia, y si quedo en el buzon.
            envia(socket, Object.assign({ type: 's_chat', enBuzon: !entregado }, msg));
            return true;
        }

        if (canal === 'grupo') {
            const g = grupoDe(socket.token);
            if (!g) return envia(socket, { type: 's_chat_error', motivo: 'No estás en ningún escuadrón. /invitar Nombre para formar uno.' }), true;
            limitador.apunta(socket.token, canal, ahora);
            almacen.anota('grupo:' + g.id, msg);
            const paquete = JSON.stringify(Object.assign({ type: 's_chat' }, msg));
            for (const [c] of conectados(wss, ships)) {
                if (g.miembros.includes(c.token)) c.send(paquete);
            }
            return true;
        }
        if (canal === 'local') msg.sistema = ship.systemId;
        limitador.apunta(socket.token, canal, ahora);
        if (canal !== 'cerca') almacen.anota(claveHistorial(canal, ship), msg);
        const paquete = JSON.stringify(Object.assign({ type: 's_chat' }, msg));
        for (const [c, nave] of conectados(wss, ships)) {
            if (canal !== 'comercio' && canal !== 'ayuda' && nave.systemId !== ship.systemId) continue;
            if (canal === 'cerca' && nave !== ship && distancia(nave, ship) > Ajustes.valor('chat_cerca_m')) continue;
            if (almacen.ignoraA(c.token, ship.name)) continue;
            c.send(paquete);
        }
        return true;
    }

    if (data.type === 'c_chat_historial') {
        const canal = String(data.canal || 'local');
        if (canal === 'privado') {
            envia(socket, { type: 's_chat_historial', canal, mensajes: almacen.privadosDe(socket.token) });
        } else if (canal === 'grupo') {
            const clave = claveHistorial('grupo', ship);
            envia(socket, { type: 's_chat_historial', canal, mensajes: clave ? almacen.ultimos(clave) : [] });
        } else if (canal === 'local' || canal === 'comercio' || canal === 'ayuda') {
            envia(socket, { type: 's_chat_historial', canal, sistema: ship.systemId,
                mensajes: filtraIgnorados(almacen.ultimos(claveHistorial(canal, ship)), socket.token) });
        }
        return true;
    }

    if (data.type === 'c_chat_ignorar') {
        if (!socket.token) return true;
        const nombre = String(data.nombre || '').trim();
        if (!nombre) return true;
        almacen.ignora(socket.token, nombre, data.si !== false);
        envia(socket, { type: 's_chat_ignorados', lista: almacen.ignorados[socket.token] || [] });
        return true;
    }

    if (data.type === 'c_chat_reportar') {
        // Al buzon de reportes con lo que se dijo alrededor: el admin lo lee
        // en data/chat_reportes.jsonl. Sin automatismos: lo decide una persona.
        const nombre = String(data.nombre || '').trim().slice(0, 40);
        const canal = String(data.canal || 'local');
        const clave = canal === 'privado' ? null : claveHistorial(canal, ship);
        const contexto = canal === 'privado' ? almacen.privadosDe(socket.token, 20)
            : (clave ? almacen.ultimos(clave, 20) : []);
        try {
            fs.appendFileSync(path.join(require('./rutas.js').DATA, 'chat_reportes.jsonl'),
                JSON.stringify({ t: ahora, quien: ship.name, sobre: nombre, canal, contexto }) + '\n');
        } catch (e) { console.error('[CHAT] no se pudo anotar el reporte:', e.message); }
        envia(socket, { type: 's_chat_error', motivo: 'Reporte enviado. Gracias, piloto.' });
        return true;
    }
    return false;
}

function filtraIgnorados(lista, token) {
    return lista.filter((m) => !almacen.ignoraA(token, m.de));
}


/**
 * Al entrar con el comandante: el historial del sistema y de comercio, los
 * privados, y cuantos llegaron mientras no estaba (los posteriores a la
 * ultima vez que se le vio, `visto` de su ficha ANTES de esta sesion).
 */
function alEntrar(ship, socket, vistoAntes) {
    if (!socket.token) return;
    envia(socket, { type: 's_chat_historial', canal: 'local', sistema: ship.systemId,
        mensajes: filtraIgnorados(almacen.ultimos(claveHistorial('local', ship)), socket.token) });
    envia(socket, { type: 's_chat_historial', canal: 'comercio',
        mensajes: filtraIgnorados(almacen.ultimos('comercio'), socket.token) });
    envia(socket, { type: 's_chat_historial', canal: 'ayuda',
        mensajes: filtraIgnorados(almacen.ultimos('ayuda'), socket.token) });
    const clave = claveHistorial('grupo', ship);
    if (clave) envia(socket, { type: 's_chat_historial', canal: 'grupo', mensajes: almacen.ultimos(clave) });
    const privados = almacen.privadosDe(socket.token);
    const nuevos = privados.filter((m) => m.t > (vistoAntes || 0) && m.de !== ship.name);
    const de = [...new Set(nuevos.map((m) => m.de))];
    envia(socket, { type: 's_chat_historial', canal: 'privado', mensajes: privados,
        nuevos: nuevos.length, de });
    envia(socket, { type: 's_chat_ignorados', lista: almacen.ignorados[socket.token] || [] });
}


module.exports = {
    limpia, Limitador, Almacen, atiende, alEntrar, almacen,
    CANALES, CERCA_M, LARGO_MAX, ESPERA_COMERCIO_MS, RAFAGA, RAFAGA_MS, HISTORIAL,
};
