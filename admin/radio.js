/**
 * ============================================================
 *  MANDO DE EVENTOS: LA RADIO
 *
 *  La radio la programa el servidor del juego (server/radio/). Desde aqui
 *  no se le habla: se escriben sus ajustes (data/radio/config.json), se
 *  dejan comunicados y ordenes en data/radio/avisos/ y se lee lo que
 *  publica en data/radio/estado.json. Los temas se suben a
 *  data/radio/musica/, que el servidor vuelve a mirar cada minuto.
 *
 *  Lo unico que va directo es F5-TTS, para la lista de voces y para
 *  "probar voz": no pasa por el mundo y no tiene sentido esperar al
 *  servidor del juego para oir como suena una frase.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const Config = require('../server/radio/config.js');
const Mp3 = require('../server/radio/mp3.js');
const Radio = require('../server/radio/index.js');

// El servidor escribe el estado cada 3 s: si tiene mas de esto, esta apagado.
const ESTADO_VIEJO_MS = 15 * 1000;
const MAX_SUBIDA = 80 * 1024 * 1024;
const CARPETAS = ['musica', 'cortinillas'];


function nombreSeguro(nombre) {
    const base = path.basename(String(nombre || '')).replace(/[\\/:*?"<>|\u0000-\u001f]+/g, '_').trim();
    if (!base || base.startsWith('.')) return '';
    return (/\.mp3$/i.test(base) ? base : base + '.mp3').slice(0, 150);
}


function dejaAviso(contenido) {
    Config.asegura();
    const ruta = path.join(Config.DIRS.avisos, Date.now() + '_' + Math.floor(Math.random() * 1e6) + '.json');
    Config.escribeJson(ruta, contenido);
}


async function f5(ruta, opciones, plazoMs) {
    const cfg = Config.lee();
    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), plazoMs || 4000);
    try {
        return await fetch(cfg.f5Url + ruta, Object.assign({ signal: controlador.signal }, opciones || {}));
    } finally {
        clearTimeout(plazo);
    }
}


function listaCarpeta(carpeta) {
    try {
        return fs.readdirSync(Config.DIRS[carpeta]).filter((f) => /\.mp3$/i.test(f));
    } catch (e) {
        return [];
    }
}


const RUTAS = {
    'GET /api/radio/estado': async () => {
        const ahora = Date.now();
        const est = Config.leeJson(Config.ARCHIVOS.estado, null);
        const vivo = !!(est && ahora - est.escrito < ESTADO_VIEJO_MS);
        let f5ok = false;
        try {
            const r = await f5('/health', {}, 1500);
            f5ok = r.ok;
        } catch (e) { /* apagado */ }
        const config = Config.lee();
        // La biblioteca la cuenta el servidor, pero si esta apagado se
        // enseña al menos lo que hay en la carpeta.
        const biblioteca = vivo ? est.biblioteca : listaCarpeta('musica').map((a) => ({ archivo: a, titulo: a, duracion: 0, veces: 0 }));
        const cortinillas = vivo ? est.cortinillas : listaCarpeta('cortinillas').map((a) => ({ archivo: a, titulo: a, duracion: 0 }));
        return {
            codigo: 200,
            cuerpo: {
                ahora: ahora,
                servidor: vivo,
                f5: f5ok,
                config: config,
                emision: vivo ? est : null,
                biblioteca: (biblioteca || []).map((t) => Object.assign({}, t, { activo: !config.desactivados.includes(t.archivo) })),
                cortinillas: cortinillas || [],
            },
        };
    },

    'POST /api/radio/config': async (datos) => {
        const actual = Config.leeJson(Config.ARCHIVOS.config, {});
        const nuevo = Config.normaliza(Object.assign({}, actual, datos || {}));
        Config.escribeJson(Config.ARCHIVOS.config, nuevo);
        return { codigo: 200, cuerpo: { ok: true, config: nuevo } };
    },

    'POST /api/radio/activa': async (datos) => {
        const archivo = String(datos.archivo || '');
        const actual = Config.normaliza(Config.leeJson(Config.ARCHIVOS.config, {}));
        const fuera = new Set(actual.desactivados);
        if (datos.activo) fuera.delete(archivo); else fuera.add(archivo);
        actual.desactivados = [...fuera];
        Config.escribeJson(Config.ARCHIVOS.config, actual);
        return { codigo: 200, cuerpo: { ok: true } };
    },

    'POST /api/radio/borra': async (datos) => {
        const carpeta = CARPETAS.includes(datos.carpeta) ? datos.carpeta : '';
        const archivo = nombreSeguro(datos.archivo);
        if (!carpeta || !archivo) return { codigo: 400, cuerpo: { ok: false, razon: 'Archivo no válido.' } };
        try {
            fs.unlinkSync(path.join(Config.DIRS[carpeta], archivo));
        } catch (e) {
            return { codigo: 404, cuerpo: { ok: false, razon: 'No existe ' + archivo + '.' } };
        }
        dejaAviso({ accion: 'escanea' });
        return { codigo: 200, cuerpo: { ok: true } };
    },

    'POST /api/radio/aviso': async (datos) => {
        const texto = String(datos.texto || '').trim();
        if (!texto) return { codigo: 400, cuerpo: { ok: false, razon: 'Escribe el comunicado.' } };
        if (texto.length > 1000) return { codigo: 400, cuerpo: { ok: false, razon: 'Demasiado largo (máximo 1.000 caracteres).' } };
        dejaAviso({ texto: texto });
        return { codigo: 200, cuerpo: { ok: true } };
    },

    'POST /api/radio/saltar': async () => {
        dejaAviso({ accion: 'saltar' });
        return { codigo: 200, cuerpo: { ok: true } };
    },

    'GET /api/radio/voces': async () => {
        try {
            const r = await f5('/v1/voices', {}, 4000);
            const lista = await r.json();
            return { codigo: 200, cuerpo: { ok: true, voces: (lista || []).map((v) => ({
                nombre: v.name, transcripcion: !!v.has_transcript, motor: (v.config && v.config.engine) || '' })) } };
        } catch (e) {
            return { codigo: 502, cuerpo: { ok: false, razon: 'F5-TTS no contesta en ' + Config.lee().f5Url + '.' } };
        }
    },

    'POST /api/radio/prueba': async (datos) => {
        const cfg = Config.lee();
        const texto = String(datos.texto || '').trim().slice(0, 600);
        if (!texto) return { codigo: 400, cuerpo: { ok: false, razon: 'Escribe algo para que lo diga.' } };
        const t0 = Date.now();
        try {
            const r = await f5('/v1/audio/speech', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                body: JSON.stringify({
                    engine: 'f5-spanish', model: 'f5-spanish', input: texto,
                    voice: String(datos.voz || cfg.voz), response_format: 'mp3',
                    speed: Number(datos.velocidad) || cfg.velocidad, nfe_step: cfg.pasos, seed: cfg.semilla,
                }),
            }, 120000);
            if (!r.ok) return { codigo: 502, cuerpo: { ok: false, razon: 'F5 contestó ' + r.status + ': ' + (await r.text()).slice(0, 200) } };
            const buf = Buffer.from(await r.arrayBuffer());
            const tipo = buf.toString('latin1', 0, 4) === 'RIFF' ? 'audio/wav' : 'audio/mpeg';
            return { codigo: 200, cuerpo: { ok: true, segundos: (Date.now() - t0) / 1000,
                audio: 'data:' + tipo + ';base64,' + buf.toString('base64') } };
        } catch (e) {
            return { codigo: 502, cuerpo: { ok: false, razon: 'F5-TTS no contesta en ' + cfg.f5Url + '.' } };
        }
    },
};


/**
 * La subida de un MP3: cuerpo binario, no JSON. `?carpeta=musica&nombre=x.mp3`.
 * Se comprueba que de verdad sea un MP3 con duracion antes de dejarlo: un
 * archivo roto en la carpeta seria un tema que no suena nunca.
 */
function subida(req, res, responde) {
    const url = new URL(req.url, 'http://x');
    const carpeta = CARPETAS.includes(url.searchParams.get('carpeta')) ? url.searchParams.get('carpeta') : '';
    const nombre = nombreSeguro(url.searchParams.get('nombre'));
    if (!carpeta || !nombre) { responde(res, 400, { ok: false, razon: 'Falta la carpeta o el nombre.' }); return; }
    const trozos = [];
    let tam = 0;
    let cortado = false;
    req.on('data', (t) => {
        tam += t.length;
        if (tam > MAX_SUBIDA) {
            cortado = true;
            responde(res, 413, { ok: false, razon: 'Demasiado grande (máximo 80 MB).' });
            req.destroy();
            return;
        }
        trozos.push(t);
    });
    req.on('end', () => {
        if (cortado) return;
        const buf = Buffer.concat(trozos);
        const duracion = Mp3.duracionDe(buf);
        if (!(duracion > 0)) { responde(res, 400, { ok: false, razon: nombre + ' no parece un MP3 válido.' }); return; }
        Config.asegura();
        const destino = path.join(Config.DIRS[carpeta], nombre);
        fs.writeFileSync(destino + '.tmp', buf);
        fs.renameSync(destino + '.tmp', destino);
        const et = Mp3.etiquetas(buf);
        dejaAviso({ accion: 'escanea' });
        console.log('[ADMIN] Radio: subido ' + carpeta + '/' + nombre + ' (' + Math.round(duracion / 1000) + ' s)');
        responde(res, 200, { ok: true, archivo: nombre, duracion: duracion, titulo: et.titulo || '', artista: et.artista || '' });
    });
}


/** Los audios de la radio, para escucharlos en el panel: /radio-archivos/<carpeta>/<archivo>. */
function sirveAudio(req, res) {
    if (!req.url.startsWith('/radio-archivos/')) return false;
    req.url = '/radio/' + req.url.slice('/radio-archivos/'.length);
    if (!Radio.sirve(req, res)) { res.writeHead(404); res.end(); }
    return true;
}


module.exports = { RUTAS, subida, sirveAudio, nombreSeguro };
