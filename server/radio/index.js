/**
 * ============================================================
 *  RADIO DEL MUNDO
 *
 *  Une las piezas (config, biblioteca, locutor, parrilla) con el disco y
 *  con el servidor del juego. server.js solo tiene que:
 *
 *    Radio.inicia(enviaATodos)      al arrancar
 *    Radio.tick(ahora, eventos, mundo)  una vez por segundo
 *    Radio.paraCliente(ahora)       en s_init, para quien entra
 *    Radio.sirve(req, res)          en su servidor HTTP: los archivos
 *    Radio.suceso(tipo, datos, clave)  cuando un piloto hace algo contable
 *    Radio.dedicatoria(quien, piloto, texto)  lo que manda un piloto
 *
 *  El mando de eventos no habla con este proceso: escribe config.json y
 *  deja avisos en avisos/, y lee estado.json. Mismo patron que el buzon.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const Config = require('./config.js');
const { Biblioteca } = require('./biblioteca.js');
const { Locutor, PREGRABA } = require('./locutor.js');
const { LocutorIdiomas } = require('./idiomas.js');
const Idioma = require('../idioma.js');
const { Emisora } = require('./emisora.js');
const Guiones = require('./guiones.js');
const Dedicatorias = require('./dedicatorias.js');

const ESCANEO_MS = 60 * 1000;
const ESTADO_MS = 3 * 1000;
const PODA_MS = 3600 * 1000;
// Cada cuanto se mira si F5 esta libre para grabar una frase fija.
const PREGRABA_MS = 5 * 1000;

let biblioteca = null;
let locutor = null;
let emisora = null;
let envia = () => {};
let ultimoEscaneo = 0;
let ultimoEstado = 0;
let ultimaPoda = 0;
let ultimoPregrabado = 0;
let pregrabado = { hechas: 0, total: 0 };
const buzonDedicatorias = new Dedicatorias.Buzon();


function inicia(enviaATodos) {
    Config.asegura();
    envia = enviaATodos || envia;
    biblioteca = new Biblioteca(Config.DIRS, Config.ARCHIVOS.biblioteca);
    biblioteca.escanea(Date.now());
    // La voz en español y, al lado, la de cada otro idioma (radio/idiomas.js).
    const otros = {};
    for (const id of Idioma.IDIOMAS) {
        if (id !== Idioma.BASE) otros[id] = new Locutor(Config.DIRS.voz, Config.lee, null, '[RADIO ' + id + ']', undefined, Idioma.MOTOR[id]);
    }
    locutor = new LocutorIdiomas(new Locutor(Config.DIRS.voz, Config.lee), otros);
    emisora = new Emisora(biblioteca, locutor, Config.lee);
    const temas = biblioteca.temas(Config.lee().desactivados).length;
    console.log('[RADIO] ' + Config.lee().emisora + ' en el aire: ' + temas + ' temas, voz "' + Config.lee().voz
        + '" en ' + Config.lee().f5Url + '. Música en ' + Config.DIRS.musica);
    if (temas === 0) console.log('[RADIO] Aviso: no hay música. Súbela desde el mando de eventos (pestaña Radio).');
}


/**
 * Vuelve a mirar las carpetas. Si ha desaparecido un tema, se borran
 * tambien sus presentaciones: ya no se van a decir nunca.
 */
function escanea(ahora) {
    const antes = Object.assign({}, biblioteca.musica);
    if (!biblioteca.escanea(ahora)) return;
    for (const [archivo, tema] of Object.entries(antes)) {
        if (!biblioteca.musica[archivo]) locutor.borra(Guiones.presentaciones(tema));
    }
    console.log('[RADIO] biblioteca: ' + biblioteca.temas(Config.lee().desactivados).length + ' temas');
}


/**
 * Si F5 no tiene nada que hacer, graba la siguiente frase fija que falte
 * (relleno y presentaciones de los temas en antena). Una cada vez, con la
 * prioridad mas baja: una noticia que llegue pasa delante. Asi, con el
 * tiempo, todo el relleno suena al instante, incluso con F5 apagado.
 */
function pregraba(ahora, mundo) {
    const cfg = Config.lee();
    const lista = Guiones.fijas({ emisora: cfg.emisora, mundo: mundo, temas: biblioteca.temas(cfg.desactivados) });
    const faltan = lista.filter((t) => !locutor.tiene(t));
    pregrabado = { hechas: lista.length - faltan.length, total: lista.length };
    if (faltan.length && locutor.libre()) locutor.pide(faltan[0], PREGRABA, true);
    // Los otros idiomas, cuando el español ya esta entero.
    if (faltan.length || !locutor.libre()) return;
    const otras = locutor.faltan(lista);
    pregrabado.otros = otras.length;
    if (otras.length) locutor.otros[otras[0][0]].pide(otras[0][1], PREGRABA, true);
}


/** Avisos y ordenes que deja el admin en avisos/: {texto}, {accion:'saltar'} o {accion:'escanea'}. */
function leeAvisos(ahora) {
    let archivos = [];
    try { archivos = fs.readdirSync(Config.DIRS.avisos).filter((f) => f.endsWith('.json')).sort(); } catch (e) { return; }
    for (const f of archivos) {
        const ruta = path.join(Config.DIRS.avisos, f);
        const a = Config.leeJson(ruta, null);
        try { fs.unlinkSync(ruta); } catch (e) { continue; }
        if (!a) continue;
        if (a.accion === 'saltar') {
            emisora.salta(ahora);
            console.log('[RADIO] el admin salta lo que suena');
        } else if (a.accion === 'escanea') {
            // Tras subir o borrar un tema: que no haya que esperar al minuto.
            escanea(ahora);
            escribeEstado(ahora);
        } else if (a.texto && String(a.texto).trim()) {
            emisora.aviso(String(a.texto).slice(0, 1000), ahora);
            console.log('[RADIO] comunicado del admin: ' + String(a.texto).slice(0, 80));
        }
    }
}


function tick(ahora, eventos, mundo) {
    if (!emisora) return;
    if (ahora - ultimoEscaneo > ESCANEO_MS) {
        ultimoEscaneo = ahora;
        escanea(ahora);
        locutor.salud(ahora);
    }
    if (ahora - ultimaPoda > PODA_MS) {
        ultimaPoda = ahora;
        locutor.poda(ahora);
    }
    leeAvisos(ahora);
    if (ahora - ultimoPregrabado > PREGRABA_MS) {
        ultimoPregrabado = ahora;
        pregraba(ahora, mundo);
    }
    const nuevo = emisora.tick(ahora, eventos, mundo);
    if (nuevo) {
        const a = emisora.actual;
        if (a) {
            console.log('[RADIO] ' + (a.tipo === 'musica' ? '♪ ' + a.titulo
                : a.tipo === 'voz' ? '🎙 (' + a.clase + ') ' + a.texto.slice(0, 90)
                : a.tipo) + ' [' + Math.round(a.duracion / 1000) + ' s]');
        }
        envia(Object.assign({ type: 's_radio' }, emisora.paraCliente(ahora)));
    }
    if (ahora - ultimoEstado > ESTADO_MS) {
        ultimoEstado = ahora;
        escribeEstado(ahora);
    }
}


function escribeEstado(ahora) {
    try {
        const veces = biblioteca.vecesHoy(ahora);
        Config.escribeJson(Config.ARCHIVOS.estado, Object.assign(emisora.resumen(ahora), {
            escrito: ahora,
            config: Config.lee(),
            pregrabado: pregrabado,
            biblioteca: Object.values(biblioteca.musica).map((t) => ({
                archivo: t.archivo, titulo: t.titulo, artista: t.artista, duracion: t.duracion, veces: veces[t.archivo] || 0,
            })),
            cortinillas: Object.values(biblioteca.cortinillas).map((t) => ({ archivo: t.archivo, titulo: t.titulo, duracion: t.duracion })),
        }));
    } catch (e) {
        // El panel se quedara con el estado anterior; nada que hacer aqui.
    }
}


function paraCliente(ahora) {
    return emisora ? emisora.paraCliente(ahora) : { ahora: ahora, actual: null };
}


// ------------------------------------------------------------
//  HTTP: los archivos de audio
// ------------------------------------------------------------

const TIPOS = { '.mp3': 'audio/mpeg', '.wav': 'audio/wav' };

/**
 * Sirve GET /radio/<carpeta>/<archivo> de musica, voz o cortinillas.
 * Devuelve false si la ruta no es suya. Admite Range (el cliente puede
 * pedir por trozos) y cachea sin miedo: un nombre de voz es un hash, y un
 * tema que cambia de contenido cambia de tamaño y fecha.
 */
function sirve(req, res) {
    let url;
    try { url = decodeURIComponent((req.url || '').split('?')[0]); } catch (e) { return false; }
    const m = url.match(/^\/radio\/(musica|voz|cortinillas)\/([^/\\]+)$/);
    if (!m) return false;
    if (req.method !== 'GET' && req.method !== 'HEAD') {
        res.writeHead(405); res.end(); return true;
    }
    const nombre = m[2];
    const ext = path.extname(nombre).toLowerCase();
    if (!TIPOS[ext] || nombre.startsWith('.')) { res.writeHead(404); res.end(); return true; }
    const ruta = path.join(Config.DIRS[m[1]], nombre);
    let st;
    try { st = fs.statSync(ruta); } catch (e) { res.writeHead(404); res.end(); return true; }
    const cabeceras = {
        'Content-Type': TIPOS[ext],
        'Accept-Ranges': 'bytes',
        'Cache-Control': 'public, max-age=86400',
        'Access-Control-Allow-Origin': '*',
    };
    const rango = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || '');
    if (rango && (rango[1] || rango[2])) {
        let desde = rango[1] ? Number(rango[1]) : Math.max(0, st.size - Number(rango[2]));
        let hasta = rango[1] && rango[2] ? Number(rango[2]) : st.size - 1;
        hasta = Math.min(hasta, st.size - 1);
        if (desde > hasta) { res.writeHead(416, { 'Content-Range': 'bytes */' + st.size }); res.end(); return true; }
        res.writeHead(206, Object.assign(cabeceras, {
            'Content-Range': 'bytes ' + desde + '-' + hasta + '/' + st.size, 'Content-Length': hasta - desde + 1 }));
        if (req.method === 'HEAD') { res.end(); return true; }
        fs.createReadStream(ruta, { start: desde, end: hasta }).pipe(res);
        return true;
    }
    res.writeHead(200, Object.assign(cabeceras, { 'Content-Length': st.size }));
    if (req.method === 'HEAD') { res.end(); return true; }
    fs.createReadStream(ruta).pipe(res);
    return true;
}


/**
 * Algo que ha hecho un piloto, para que lo cuente el locutor entre dos
 * temas (tipos y datos: Guiones.suceso). Si ya hay de sobra que contar,
 * se descarta sin mas: no todo lo que pasa es noticia.
 */
function suceso(tipo, datos, clave) {
    if (!emisora) return false;
    const ok = emisora.suceso(tipo, datos, Date.now(), clave);
    if (ok) console.log('[RADIO] suceso (' + tipo + ') en cola: ' + JSON.stringify(datos).slice(0, 120));
    return ok;
}


/**
 * Una dedicatoria de un piloto. `quien`: su token (la espera va por
 * cuenta, no por conexion). Devuelve {ok} o {ok:false, motivo}, con un
 * motivo para enseñarselo al piloto.
 */
function dedicatoria(quien, piloto, texto) {
    const ahora = Date.now();
    if (!emisora || !Config.lee().encendida) return { ok: false, motivo: 'La radio está fuera del aire.' };
    if (!Config.lee().dedicatorias) return { ok: false, motivo: 'La radio no admite dedicatorias ahora mismo.' };
    const falta = buzonDedicatorias.espera(quien, ahora);
    if (falta > 0) {
        return { ok: false, motivo: 'Ya mandaste una hace poco. Podrás mandar otra en ' + Math.ceil(falta / 60000) + ' min.' };
    }
    const v = Dedicatorias.valida(texto);
    if (!v.ok) return v;
    if (!emisora.suceso('dedicatoria', { piloto: piloto, texto: v.texto }, ahora)) {
        return { ok: false, motivo: 'Hay demasiadas dedicatorias esperando. Prueba dentro de un rato.' };
    }
    buzonDedicatorias.apunta(quien, ahora);
    console.log('[RADIO] dedicatoria de ' + piloto + ': ' + v.texto);
    return { ok: true };
}


/**
 * Si el locutor de la radio no tiene nada entre manos. La IA de la nave
 * usa la misma GPU: solo pregraba cuando la radio no la necesita.
 */
function locutorLibre() {
    return !locutor || locutor.libre();
}


module.exports = { inicia, tick, paraCliente, sirve, suceso, dedicatoria, locutorLibre };
