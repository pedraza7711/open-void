/**
 * ============================================================
 *  LAS VOCES DE LOS VIAJEROS: GRABA SUS FRASES CON F5-TTS
 *
 *     node server/viajeros_voces/genera.js              graba lo que falte
 *     node server/viajeros_voces/genera.js --prueba 3   solo tres, para oirlas
 *     node server/viajeros_voces/genera.js --limpia     ademas borra los mp3 que ya no se usan
 *     IDIOMA=en node server/viajeros_voces/genera.js    en ingles (server/i18n/en/viajeros.json), en la
 *                                                       subcarpeta en/ con su indice y el motor f5-english
 *
 *  Cada frase que puede decir un viajero (server/viajeros.js FRASES: quejas,
 *  sustos, aplausos, la charla a pie...) en las cuatro VOCES de abajo, dos
 *  de hombre y dos de mujer: el viajero habla con la de su cuerpo
 *  (ViajerosCabina.gd, por su semilla). Quedan en
 *  client/assets/sonido/viajeros/<hash>.mp3 con un indice.json.
 *
 *  Como el locutor de las carreras (server/locutor_carreras/genera.js): el
 *  nombre es un hash de la voz, los ajustes y el texto, asi que lo grabado
 *  no se repite y cambiar una frase solo graba esa. Las frases con un
 *  pueblo dentro ({destino}) no se graban: solo se leen.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const Mp3 = require('../radio/mp3.js');
const { FRASES } = require('../viajeros.js');
const Idioma = require('../idioma.js');

const F5 = process.env.F5_URL || 'http://127.0.0.1:8000';
// Voces con transcripcion (rapidas) que no usa nadie mas: el locutor es
// Daniel, la radio radio_locutor, la IA CAMPO_SPA y la torre cintia.
const VOCES = { Masculino: ['Diego', 'Fede'], Femenino: ['Laura', 'andrea'] };
const AJUSTES = { velocidad: 1.0, pasos: 32, semilla: 1717 };
const IDIOMA = Idioma.valido(process.env.IDIOMA || Idioma.BASE);
const MOTOR = Idioma.MOTOR[IDIOMA];
const DIR = path.join(__dirname, '..', '..', 'client', 'assets', 'sonido', 'viajeros', IDIOMA === Idioma.BASE ? '' : IDIOMA);
const INDICE = path.join(DIR, 'indice.json');

/** Todas las frases que se dicen en voz alta: [{momento, texto}], sin repetir. */
function todas() {
    const out = [];
    const vistas = new Set();
    const mete = (momento, l) => {
        for (const t of l) {
            if (t.includes('{') || vistas.has(t)) continue;
            vistas.add(t);
            // En otro idioma, el texto traducido (el que el cliente ve en el subtitulo).
            const tr = IDIOMA === Idioma.BASE ? t : Idioma.exacto(t, IDIOMA);
            if (!tr) { console.error('Sin traducir (' + IDIOMA + '): ' + t); continue; }
            out.push({ momento, texto: tr });
        }
    };
    const plano = (momento, x) => {
        if (Array.isArray(x)) mete(momento, x);
        else for (const v of Object.values(x)) plano(momento, v);
    };
    for (const m of ['queja', 'grave', 'lento', 'aplauso', 'aterrizaje_duro', 'curvatura', 'maravilla', 'desvio_no', 'charla',
        // lo que pasa en ruta (fase 4)
        'bajada_no', 'urgencia', 'urgencia_otros', 'urgencia_no', 'urgencia_ok', 'urgencia_tarde',
        'ventanilla', 'ventanilla_vuelve', 'ventanilla_corta', 'ventanilla_miedo', 'ventanilla_fin',
        // el salto (fase 5) y despegar a medias (fase 3)
        'salto', 'se_queda', 'de_pie', 'vuelve_asiento']) {
        plano(m, FRASES[m]);
    }
    return out;
}

function clave(voz, texto) {
    const a = AJUSTES;
    const partes = [voz, a.velocidad, a.pasos, a.semilla, texto];
    if (IDIOMA !== Idioma.BASE) partes.push(MOTOR);
    return crypto.createHash('sha1').update(partes.join('|')).digest('hex').slice(0, 16);
}

async function graba(voz, texto) {
    const res = await fetch(F5 + '/v1/audio/speech', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ engine: MOTOR, model: MOTOR, input: texto, voice: voz,
            response_format: 'mp3', speed: AJUSTES.velocidad, nfe_step: AJUSTES.pasos, seed: AJUSTES.semilla }),
        signal: AbortSignal.timeout(180000),
    });
    if (!res.ok) throw new Error('F5 contestó ' + res.status + ' ' + (await res.text()).slice(0, 200));
    const buf = Buffer.from(await res.arrayBuffer());
    if (buf.toString('latin1', 0, 4) === 'RIFF') throw new Error('F5 devolvió WAV (sin ffmpeg): hace falta mp3');
    const ms = Mp3.duracionDe(buf);
    if (!(ms > 0)) throw new Error('audio vacío o ilegible');
    return { buf, ms };
}

function leeIndice() {
    try { return JSON.parse(fs.readFileSync(INDICE, 'utf8')); } catch (e) { return { frases: [] }; }
}

function escribeIndice(frases) {
    const ind = { voces: VOCES, ajustes: AJUSTES, generado: new Date().toISOString(), frases };
    fs.writeFileSync(INDICE + '.tmp', JSON.stringify(ind, null, 1));
    fs.renameSync(INDICE + '.tmp', INDICE);
}

async function main() {
    const args = process.argv.slice(2);
    const prueba = args.includes('--prueba') ? parseInt(args[args.indexOf('--prueba') + 1] || '3', 10) : 0;
    fs.mkdirSync(DIR, { recursive: true });
    const salud = await fetch(F5 + '/health').then((r) => r.json()).catch(() => null);
    if (!salud || salud.status !== 'ready') {
        console.error('F5-TTS no contesta en ' + F5 + ' (D:\\FASE8 VOICE: env\\python.exe server.py)');
        process.exit(1);
    }
    const previas = new Map(leeIndice().frases.map((f) => [f.archivo, f]));
    const voces = [].concat(...Object.values(VOCES));
    // Primero todas las frases en una voz, luego en la siguiente: si se corta,
    // ya hay voces completas.
    const lista = [];
    for (const voz of voces) for (const f of todas()) lista.push(Object.assign({ voz }, f));
    const hechas = [];
    let nuevas = 0;
    let fallos = 0;
    const t0 = Date.now();
    for (let i = 0; i < lista.length; i++) {
        const f = lista[i];
        const archivo = clave(f.voz, f.texto) + '.mp3';
        const ruta = path.join(DIR, archivo);
        if (fs.existsSync(ruta)) {
            const p = previas.get(archivo);
            hechas.push({ voz: f.voz, momento: f.momento, texto: f.texto, archivo, ms: p ? p.ms : Mp3.duracionDe(fs.readFileSync(ruta)) });
            continue;
        }
        if (prueba && nuevas >= prueba) continue;
        try {
            const t1 = Date.now();
            const { buf, ms } = await graba(f.voz, f.texto);
            fs.writeFileSync(ruta, buf);
            hechas.push({ voz: f.voz, momento: f.momento, texto: f.texto, archivo, ms });
            nuevas++;
            console.log(`[${i + 1}/${lista.length}] ${((Date.now() - t1) / 1000).toFixed(1)} s  ${(ms / 1000).toFixed(1)} s de voz  ${f.voz} ${f.momento}: ${f.texto}`);
            if (nuevas % 10 === 0) escribeIndice(hechas);
        } catch (e) {
            fallos++;
            console.error(`[${i + 1}/${lista.length}] MAL ${f.voz} ${f.momento}: ${e.message}`);
        }
    }
    escribeIndice(hechas);
    if (args.includes('--limpia')) {
        const vale = new Set(hechas.map((h) => h.archivo));
        for (const n of fs.readdirSync(DIR)) {
            const base = n.replace(/\.import$/, '');
            if (base.endsWith('.mp3') && !vale.has(base)) fs.unlinkSync(path.join(DIR, n));
        }
    }
    console.log(`\n${hechas.length}/${lista.length} frases en el indice, ${nuevas} nuevas, ${fallos} fallos, ${((Date.now() - t0) / 60000).toFixed(1)} min`);
    process.exit(fallos ? 1 : 0);
}

if (require.main === module) main();
module.exports = { todas, clave, VOCES };
