/**
 * ============================================================
 *  EL LOCUTOR DE LAS CARRERAS: GRABA LAS FRASES CON F5-TTS
 *
 *     node server/locutor_carreras/genera.js              graba lo que falte
 *     node server/locutor_carreras/genera.js --prueba 3   solo tres, para oirlas
 *     node server/locutor_carreras/genera.js --limpia     ademas borra los mp3 que ya no se usan
 *     VOZ=Diego node server/locutor_carreras/genera.js    otra voz (cambia todas: el nombre lleva la voz)
 *     IDIOMA=en node server/locutor_carreras/genera.js    en ingles (server/i18n/en/locutor_carreras.json),
 *                                                         en la subcarpeta en/ con su indice y el motor f5-english
 *
 *  Pide cada frase de frases.js al F5-TTS local (D:\FASE8 VOICE, puerto
 *  8000) y la deja en client/assets/sonido/locutor_carreras/<hash>.mp3, con
 *  un indice.json que el cliente lee (LocutorCarreras.gd). El nombre del
 *  archivo es un hash de la voz, los ajustes y el texto: lo ya grabado no
 *  se repite, y cambiar una frase solo graba esa.
 *
 *  Va con Node (fetch) y no con curl: con curl desde Git Bash los acentos
 *  llegan rotos a F5.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const Mp3 = require('../radio/mp3.js');
const { todas } = require('./frases.js');
const Idioma = require('../idioma.js');

const F5 = process.env.F5_URL || 'http://127.0.0.1:8000';
// La voz del comentarista: «Daniel» (voz de presentador, con transcripcion: 5-10 s por frase).
// La radio usa radio_locutor, la IA CAMPO_SPA y la torre cintia: esta es otra persona.
const AJUSTES = { voz: process.env.VOZ || 'Daniel', velocidad: 1.05, pasos: 32, semilla: 4242 };
const IDIOMA = Idioma.valido(process.env.IDIOMA || Idioma.BASE);
const MOTOR = Idioma.MOTOR[IDIOMA];
const DIR = path.join(__dirname, '..', '..', 'client', 'assets', 'sonido', 'locutor_carreras', IDIOMA === Idioma.BASE ? '' : IDIOMA);
const INDICE = path.join(DIR, 'indice.json');
// Como se tienen que leer algunos nombres (el texto del indice no cambia).
const PRONUNCIA = { 'Hector Lau': 'Héctor Lau' };

function clave(texto) {
    const a = AJUSTES;
    const partes = [a.voz, a.velocidad, a.pasos, a.semilla, texto];
    if (IDIOMA !== Idioma.BASE) partes.push(MOTOR);
    return crypto.createHash('sha1').update(partes.join('|')).digest('hex').slice(0, 16);
}

function paraDecir(texto) {
    let t = texto;
    if (IDIOMA === Idioma.BASE) for (const [de, a] of Object.entries(PRONUNCIA)) t = t.split(de).join(a);
    return t;
}

async function graba(texto) {
    const res = await fetch(F5 + '/v1/audio/speech', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({ engine: MOTOR, model: MOTOR, input: paraDecir(texto), voice: AJUSTES.voz,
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
    const ind = { voz: AJUSTES.voz, ajustes: AJUSTES, generado: new Date().toISOString(), frases };
    fs.writeFileSync(INDICE + '.tmp', JSON.stringify(ind, null, 1));
    fs.renameSync(INDICE + '.tmp', INDICE);
}

async function main() {
    const args = process.argv.slice(2);
    const prueba = args.includes('--prueba') ? parseInt(args[args.indexOf('--prueba') + 1] || '3', 10) : 0;
    fs.mkdirSync(DIR, { recursive: true });
    const salud = await fetch(F5 + '/health').then((r) => r.json()).catch(() => null);
    if (!salud || salud.status !== 'ready') {
        console.error('F5-TTS no contesta en ' + F5 + ' (arrancar D:\\FASE8 VOICE\\start_server.bat)');
        process.exit(1);
    }
    const previas = new Map(leeIndice().frases.map((f) => [f.archivo, f]));
    // En otro idioma: cada frase por su traduccion (las de piloto, con el nombre y el mote).
    const lista = IDIOMA === Idioma.BASE ? todas() : todas().map((f) => {
        const t = Idioma.exacto(f.plantilla, IDIOMA);
        if (!t) { console.error('Sin traducir (' + IDIOMA + '): ' + f.plantilla); return null; }
        const mote = f.mote ? (Idioma.exacto(f.mote, IDIOMA) || f.mote) : '';
        // El mote al principio de una frase («the Mole means business»): con mayuscula.
        const texto = t.replace(/\{n\}/g, f.piloto).replace(/\{m\}/g, mote)
            .replace(/(^|[.?!]\s+)(\p{Ll})/gu, (x, a, l) => a + l.toUpperCase());
        return Object.assign({}, f, { texto });
    }).filter(Boolean);
    const hechas = [];
    let nuevas = 0;
    let fallos = 0;
    const t0 = Date.now();
    for (let i = 0; i < lista.length; i++) {
        const f = lista[i];
        const archivo = clave(f.texto) + '.mp3';
        const ruta = path.join(DIR, archivo);
        if (fs.existsSync(ruta)) {
            const p = previas.get(archivo);
            hechas.push({ evento: f.evento, piloto: f.piloto, texto: f.texto, archivo, ms: p ? p.ms : Mp3.duracionDe(fs.readFileSync(ruta)) });
            continue;
        }
        if (prueba && nuevas >= prueba) continue;
        try {
            const t1 = Date.now();
            const { buf, ms } = await graba(f.texto);
            fs.writeFileSync(ruta, buf);
            hechas.push({ evento: f.evento, piloto: f.piloto, texto: f.texto, archivo, ms });
            nuevas++;
            console.log(`[${i + 1}/${lista.length}] ${((Date.now() - t1) / 1000).toFixed(1)} s  ${(ms / 1000).toFixed(1)} s de voz  ${f.evento}${f.piloto ? ' · ' + f.piloto : ''}: ${f.texto}`);
            // Se va guardando: si se corta, lo grabado ya vale.
            if (nuevas % 10 === 0) escribeIndice(hechas.concat(lista.slice(i + 1).map((g) => previas.get(clave(g.texto) + '.mp3')).filter(Boolean)));
        } catch (e) {
            fallos++;
            console.error(`[${i + 1}/${lista.length}] MAL ${f.evento}: ${e.message}`);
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

main();
