/**
 * ============================================================
 *  MANDO DE EVENTOS: LA IA DE LA NAVE
 *
 *  Como la radio: desde aqui no se le habla al servidor del juego. Se
 *  escriben sus ajustes (data/ia_nave/config.json) y sus frases
 *  (data/ia_nave/frases.json), que el servidor relee solo, y se lee lo que
 *  publica en data/ia_nave/estado.json.
 *
 *  frases.json solo guarda lo editable de cada momento (activo, prob,
 *  probRemate, esperaSeg, datos, remates). Lo demas -nombre, grupo, si es
 *  urgente- es del codigo (server/ia_nave/frases.js). "Restaurar" borra el
 *  momento del archivo y vuelve el de fabrica.
 *
 *  Probar la voz va directo a F5, igual que en la radio.
 * ============================================================
 */

const Config = require('../server/ia_nave/config.js');
const Frases = require('../server/ia_nave/frases.js');

const ESTADO_VIEJO_MS = 15 * 1000;
const EDITABLES = ['activo', 'prob', 'probRemate', 'esperaSeg', 'datos', 'remates'];


async function f5(ruta, opciones, plazoMs) {
    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), plazoMs || 4000);
    try {
        return await fetch(Config.lee().f5Url + ruta, Object.assign({ signal: controlador.signal }, opciones || {}));
    } finally {
        clearTimeout(plazo);
    }
}


/** Lo que el admin ha cambiado, tal cual esta en disco (sin normalizar). */
function editado() {
    const b = Config.leeJson(Config.ARCHIVOS.frases, {});
    return b && typeof b === 'object' ? b : {};
}


const RUTAS = {
    'GET /api/ianave/estado': async () => {
        const ahora = Date.now();
        const est = Config.leeJson(Config.ARCHIVOS.estado, null);
        const vivo = !!(est && ahora - est.escrito < ESTADO_VIEJO_MS);
        let f5ok = false;
        try { f5ok = (await f5('/health', {}, 1500)).ok; } catch (e) { /* apagado */ }
        const tocados = editado();
        const momentos = Object.entries(Frases.normaliza(tocados)).map(([id, m]) => Object.assign({ id: id, editado: !!tocados[id] }, m));
        return {
            codigo: 200,
            cuerpo: {
                ahora: ahora,
                servidor: vivo,
                f5: f5ok,
                config: Config.lee(),
                estado: vivo ? est : null,
                momentos: momentos,
            },
        };
    },

    'POST /api/ianave/config': async (datos) => {
        const actual = Config.leeJson(Config.ARCHIVOS.config, {});
        const nuevo = Config.normaliza(Object.assign({}, actual, datos || {}));
        Config.escribeJson(Config.ARCHIVOS.config, nuevo);
        return { codigo: 200, cuerpo: { ok: true, config: nuevo } };
    },

    'POST /api/ianave/momento': async (datos) => {
        const id = String((datos || {}).id || '');
        if (!Frases.MOMENTOS[id]) return { codigo: 400, cuerpo: { ok: false, razon: 'Ese momento no existe.' } };
        const todo = editado();
        const antes = Frases.normaliza(todo)[id];
        const nuevo = {};
        for (const k of EDITABLES) nuevo[k] = datos[k] !== undefined ? datos[k] : antes[k];
        // Se normaliza aqui para contestar con lo que de verdad quedara.
        const limpio = Frases.normaliza({ [id]: nuevo })[id];
        if (!limpio.datos.length) return { codigo: 400, cuerpo: { ok: false, razon: 'Deja al menos una frase de dato.' } };
        todo[id] = {};
        for (const k of EDITABLES) todo[id][k] = limpio[k];
        Config.escribeJson(Config.ARCHIVOS.frases, todo);
        return { codigo: 200, cuerpo: { ok: true, momento: Object.assign({ id: id, editado: true }, limpio) } };
    },

    'POST /api/ianave/restaura': async (datos) => {
        const id = String((datos || {}).id || '');
        const todo = editado();
        delete todo[id];
        Config.escribeJson(Config.ARCHIVOS.frases, todo);
        return { codigo: 200, cuerpo: { ok: true, momento: Object.assign({ id: id, editado: false }, Frases.normaliza({})[id]) } };
    },

    'POST /api/ianave/prueba': async (datos) => {
        const cfg = Config.lee();
        const texto = String((datos || {}).texto || '').trim().slice(0, 600);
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


module.exports = { RUTAS };
