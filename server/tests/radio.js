/**
 * RADIO DEL MUNDO
 *
 *     node server/tests/radio.js
 *
 * Simula horas de emision en un segundo, con un reloj falso, una
 * biblioteca falsa y un locutor falso que tarda ocho segundos en tener
 * lista cada frase (lo que tarda F5 de verdad). Se mide lo que se oiria:
 *
 *   - que la musica no para y no repite tema seguido,
 *   - que la noticia de un evento suena EN EL SEGUNDO en que empieza,
 *     cortando la cancion,
 *   - que mientras dura se recuerda, sin pasarse de frecuencia,
 *   - que al acabar se cuenta como acabo,
 *   - que con F5 caido la radio sigue con musica,
 *   - que sin musica sigue viva con silencios y locutor,
 *   - y las piezas sueltas: duracion de MP3/WAV y el servidor de archivos.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_radio_'));

const { Emisora } = require('../radio/emisora.js');
const { duracionWav } = require('../radio/locutor.js');
const Mp3 = require('../radio/mp3.js');
const Config = require('../radio/config.js');
const Eventos = require('../eventos.js');
const Batalla = require('../batalla.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

function azarDe(semilla) {
    let s = semilla >>> 0 || 1;
    return () => { s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0; return s / 4294967296; };
}

const T0 = Date.UTC(2026, 8, 28, 12, 0, 0);
const MIN = 60000;
let reloj = T0;

/** Biblioteca de mentira: seis temas de 2 a 4 minutos, sin repetir los dos ultimos. */
function bibliotecaFalsa(nTemas) {
    const temas = [];
    for (let i = 0; i < nTemas; i++) temas.push({ archivo: 't' + i + '.mp3', titulo: 'Tema ' + i, duracion: (120 + i * 25) * 1000 });
    const sonado = [];
    return {
        elige() {
            if (!temas.length) return null;
            const libres = temas.filter((t) => !sonado.slice(-2).includes(t.archivo));
            const t = libres[Math.floor(Math.random() * libres.length)] || temas[0];
            sonado.push(t.archivo);
            return t;
        },
        cortinilla() { return { archivo: 'c.mp3', titulo: 'Sintonía', duracion: 4000 }; },
    };
}

/** Locutor de mentira: cada frase esta lista 8 s despues de pedirla, o nunca si `caido`. */
function locutorFalso() {
    const pedidos = new Map();
    const l = {
        caido: false,
        textos: [],
        pide(texto) {
            if (l.caido) return { estado: 'error', error: 'F5 caído' };
            if (!pedidos.has(texto)) { pedidos.set(texto, reloj); l.textos.push(texto); }
            if (reloj - pedidos.get(texto) >= 8000) {
                return { estado: 'listo', archivo: 'voz/' + pedidos.size + '.mp3', duracion: 6000 + texto.length * 60, texto };
            }
            return { estado: 'pendiente' };
        },
        olvida() {},
        resumen() { return {}; },
    };
    return l;
}

const cfg = Config.normaliza({ recordatorioMin: 8, relleno: 0.4 });
const mundo = { ciudades: 16, sistemas: 4, roles: ['refineria', 'astillero', 'puerto', 'avanzada'] };

function batalla(id, inicio) {
    return Eventos.valida({
        id: id, tipo: 'batalla', sistema: 'Jita', planetaId: 'p', ciudadId: 'c1', ciudadNombre: 'Refinería Alfa',
        recurso: 'Feldespato', x: 0, y: 0, z: 0, cuantos: 6, bandoA: 3, faccionA: 'guardia', faccionB: 'pirata',
        mena: Batalla.INTEGRIDAD, impacto: 0, semilla: 1, inicio: inicio,
        duracionEfectoMs: 30 * MIN, duracionRecuperacionMs: 10 * MIN,
        texto: 'Les informamos de que la Guardia estelar y los piratas intercambian fuego sobre Refinería Alfa.',
        origen: 'director',
    }, inicio).evento;
}

/** Corre la emisora de `desde` a `hasta`, en pasos de 1 s. Devuelve los segmentos que sonaron. */
function corre(emisora, desde, hasta, eventos, alPaso) {
    const segs = [];
    for (reloj = desde; reloj < hasta; reloj += 1000) {
        if (alPaso) alPaso(reloj);
        const nuevo = emisora.tick(reloj, eventos(), mundo);
        if (nuevo && emisora.actual) segs.push(Object.assign({}, emisora.actual));
    }
    return segs;
}


console.log('');
console.log('--- Una hora sin noticias ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(7));
    const segs = corre(em, T0, T0 + 60 * MIN, () => []);
    const musica = segs.filter((s) => s.tipo === 'musica');
    const voz = segs.filter((s) => s.tipo === 'voz');
    comprueba('suena musica todo el rato', musica.length >= 15, musica.length + ' temas en una hora');
    let seguidos = 0;
    for (let i = 1; i < musica.length; i++) if (musica[i].archivo === musica[i - 1].archivo) seguidos++;
    comprueba('nunca el mismo tema dos veces seguidas', seguidos === 0);
    comprueba('el locutor habla a veces entre temas', voz.length >= 3 && voz.length < musica.length, voz.length + ' locuciones');
    comprueba('solo relleno (no hay eventos)', voz.every((s) => s.clase === 'relleno'));
    comprueba('nunca dos locuciones seguidas', segs.every((s, i) => i === 0 || s.presenta || !(s.tipo === 'voz' && segs[i - 1].tipo === 'voz')));
    const presentaciones = segs.filter((s) => s.presenta);
    comprueba('la presentacion va justo detras de una frase y antes del tema que presenta', presentaciones.length > 0
        && presentaciones.every((p) => {
            const i = segs.indexOf(p);
            const tema = segs[i + 1];
            return segs[i - 1].tipo === 'voz' && !segs[i - 1].presenta && (!tema || (tema.tipo === 'musica' && p.texto.includes(tema.titulo)));
        }), presentaciones.length + ' presentaciones');
    let huecos = 0;
    for (let i = 1; i < segs.length; i++) {
        const fin = segs[i - 1].inicio + segs[i - 1].duracion;
        if (segs[i].inicio - fin > 1000) huecos++;
    }
    comprueba('sin huecos entre segmentos (tic de 1 s)', huecos === 0, huecos + ' huecos');
    console.log('       muestra: ' + voz.slice(0, 2).map((s) => '"' + s.texto + '"').join(' | '));
}

console.log('');
console.log('--- Una batalla programada ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(3));
    const inicio = T0 + 10 * MIN;
    const ev = batalla('b1', inicio);
    let enLaLista = false;
    // El evento aparece en la cola del servidor 90 s antes de empezar (el preaviso del director).
    const segs = corre(em, T0, T0 + 50 * MIN, () => (enLaLista ? [ev] : []), (t) => {
        if (t >= inicio - 90 * 1000) enLaLista = true;
        // A los 20 min de empezar, la guardia gana: el bando pirata cae entero.
        if (t === inicio + 20 * MIN) for (let i = ev.bandoA; i < ev.vetas.length; i++) ev.vetas[i] = 0;
    });
    const noticia = segs.find((s) => s.clase === 'noticia');
    comprueba('se da la noticia', !!noticia);
    const antes = segs[segs.indexOf(noticia) - 1];
    comprueba('...cortando la cancion con una cortinilla', antes && antes.tipo === 'cortinilla');
    comprueba('...que suena en el segundo en que empieza el evento', antes && antes.inicio - inicio <= 1000,
        antes ? ((antes.inicio - inicio) / 1000) + ' s de retraso; la voz, justo detras' : '');
    const cortada = segs.filter((s) => s.tipo === 'musica' && s.inicio < inicio).pop();
    comprueba('la cancion que sonaba quedo cortada', cortada && cortada.inicio + cortada.duracion > inicio);
    comprueba('la noticia lleva el texto del evento', noticia && noticia.texto.includes('intercambian fuego'));
    const recs = segs.filter((s) => s.clase === 'recordatorio');
    comprueba('se recuerda mientras dura', recs.length >= 1, recs.length + ' recordatorios');
    const separados = recs.every((r, i) => i === 0 || r.inicio - recs[i - 1].inicio >= cfg.recordatorioMin * MIN);
    comprueba('los recordatorios respetan la frecuencia', separados);
    comprueba('ningun recordatorio despues de acabar', recs.every((r) => r.inicio < inicio + 20 * MIN + 5 * MIN));
    const cierre = segs.find((s) => s.clase === 'cierre');
    comprueba('al acabar se cuenta quien gano', cierre && /Guardia estelar/.test(cierre.texto), cierre ? '"' + cierre.texto + '"' : '');
    comprueba('solo una noticia de ese evento', segs.filter((s) => s.clase === 'noticia').length === 1);
    if (recs[0]) console.log('       recordatorio: "' + recs[0].texto + '"');
}

console.log('');
console.log('--- Un evento que empieza sin preaviso ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(11));
    const inicio = T0 + 5 * MIN;
    const ev = batalla('b2', inicio);
    const segs = corre(em, T0, T0 + 15 * MIN, () => (reloj >= inicio ? [ev] : []));
    const noticia = segs.find((s) => s.clase === 'noticia');
    // 8 s de F5 + 4 s de cortinilla.
    comprueba('sale en cuanto el locutor la tiene (segundos)', noticia && noticia.inicio - inicio <= 13000,
        noticia ? ((noticia.inicio - inicio) / 1000) + ' s' : 'no salió');
}

console.log('');
console.log('--- F5 caido ---');
{
    const loc = locutorFalso();
    loc.caido = true;
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(5));
    const inicio = T0 + 5 * MIN;
    const ev = batalla('b3', inicio);
    let error = null;
    let segs = [];
    try { segs = corre(em, T0, T0 + 30 * MIN, () => [ev]); } catch (e) { error = e; }
    comprueba('no revienta', !error, error ? error.stack : '');
    comprueba('sigue la musica', segs.filter((s) => s.tipo === 'musica').length >= 7);
    comprueba('y no suena ninguna voz', segs.every((s) => s.tipo !== 'voz'));
    comprueba('no se queda esperando la noticia para siempre', em.urgentes.length === 0);
}

console.log('');
console.log('--- Sin musica ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(0), loc, () => cfg, azarDe(9));
    const segs = corre(em, T0, T0 + 20 * MIN, () => []);
    comprueba('la radio sigue viva con silencios', segs.some((s) => s.tipo === 'silencio'));
    comprueba('y el locutor habla entre medias', segs.filter((s) => s.tipo === 'voz').length >= 5,
        segs.filter((s) => s.tipo === 'voz').length + ' locuciones');
}

console.log('');
console.log('--- Comunicado del admin y saltar ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(13));
    corre(em, T0, T0 + 2 * MIN, () => []);
    em.aviso('Se recuerda que el mantenimiento de la red será esta noche.', reloj);
    const segs = corre(em, reloj, reloj + MIN, () => []);
    const aviso = segs.find((s) => s.clase === 'aviso');
    comprueba('el comunicado corta y suena en segundos', aviso && aviso.inicio - (T0 + 2 * MIN) <= 13000,
        aviso ? ((aviso.inicio - T0 - 2 * MIN) / 1000) + ' s (voz + cortinilla)' : '');
    comprueba('lleva su presentacion', aviso && aviso.texto.includes('mantenimiento'), aviso ? '"' + aviso.texto + '"' : '');
    const antes = em.actual.id;
    em.salta(reloj);
    em.tick(reloj, [], mundo);
    comprueba('saltar pasa al siguiente segmento', em.actual.id !== antes);
}

console.log('');
console.log('--- Lo que hacen los pilotos ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(21));
    corre(em, T0, T0 + 30 * 1000, () => []);
    const sonaba = em.actual;
    const ok = em.suceso('recompensa', { piloto: 'Kira_Vance', npc: '🏴☠️ Drone Pirata Alfa', creditos: 150, sistema: 'Jita' }, reloj);
    comprueba('se admite una recompensa', ok);
    comprueba('...pero una segunda del mismo tipo espera fuera',
        !em.suceso('recompensa', { piloto: 'Otro', npc: 'Crucero', creditos: 300, sistema: 'Jita' }, reloj));
    comprueba('un agresor no se cuenta dos veces',
        em.suceso('criminal', { piloto: 'Malo', sistema: 'Jita' }, reloj, 'criminal_x')
        && !em.suceso('criminal', { piloto: 'Malo', sistema: 'Jita' }, reloj, 'criminal_x'));
    const segs = corre(em, reloj, reloj + 20 * MIN, () => []);
    comprueba('no corta la musica: el tema que sonaba termina entero',
        segs[0] && segs[0].inicio === sonaba.inicio + sonaba.duracion);
    const rec = segs.find((s) => s.clase === 'suceso' && s.texto.includes('Kira Vance'));
    const cri = segs.find((s) => s.clase === 'suceso' && s.texto.includes('Malo'));
    comprueba('la recompensa se cuenta entre dos temas', rec && segs[segs.indexOf(rec) - 1].tipo === 'musica',
        rec ? '"' + rec.texto + '"' : 'no sono');
    comprueba('...con el nombre y la cifra como se dicen', rec && !/[_\d]/.test(rec.texto) && rec.texto.includes('ciento cincuenta'));
    comprueba('y el agresor tambien, despues', cri && segs.indexOf(cri) > segs.indexOf(rec));

    // Un suceso viejo ya no es noticia.
    em.suceso('carga', { piloto: 'Ana', creditos: 5000, sistema: 'Rens' }, reloj - 25 * MIN);
    const tarde = corre(em, reloj, reloj + 15 * MIN, () => []);
    comprueba('lo que caduca no se cuenta', !tarde.some((s) => s.texto && s.texto.includes('Ana')));

    // Con la radio apagada, o con los sucesos apagados, no entra nada.
    const cfgSin = Config.normaliza({ sucesos: false, dedicatorias: false });
    const em2 = new Emisora(bibliotecaFalsa(6), locutorFalso(), () => cfgSin, azarDe(2));
    comprueba('el admin puede apagar los sucesos y las dedicatorias',
        !em2.suceso('derribo', { piloto: 'a', asesino: 'b', sistema: 'Jita' }, reloj)
        && !em2.suceso('dedicatoria', { piloto: 'a', texto: 'hola a todos' }, reloj));
}

console.log('');
console.log('--- Si la voz del suceso llega tarde, espera al siguiente hueco ---');
{
    // Un locutor que tarda cuatro minutos: mas de lo que dura un tema.
    const lento = locutorFalso();
    const pideRapido = lento.pide;
    let lentitud = true;
    const pedidos = new Map();
    lento.pide = function (texto, prio, fija) {
        if (!lentitud || !texto.includes('Lenta')) return pideRapido(texto, prio, fija);
        if (!pedidos.has(texto)) pedidos.set(texto, reloj);
        return reloj - pedidos.get(texto) >= 4 * MIN
            ? { estado: 'listo', archivo: 'voz/lenta.mp3', duracion: 7000, texto } : { estado: 'pendiente' };
    };
    const cfgSiempre = Config.normaliza({ relleno: 0 });
    const em = new Emisora(bibliotecaFalsa(3), lento, () => cfgSiempre, azarDe(5));
    corre(em, T0, T0 + 10 * 1000, () => []);
    em.suceso('derribo', { piloto: 'Lenta', asesino: 'Bruno', sistema: 'Amamake' }, reloj);
    const segs = corre(em, reloj, reloj + 20 * MIN, () => []);
    const d = segs.find((s) => s.texto && s.texto.includes('Lenta'));
    comprueba('se cuenta igualmente, un tema mas tarde', !!d, d ? ((d.inicio - T0) / 60000).toFixed(1) + ' min' : 'se perdio');
}

console.log('');
console.log('--- El boletin del mercado ---');
{
    const loc = locutorFalso();
    const cfgBol = Config.normaliza({ boletinMin: 20, relleno: 0 });
    let llamadas = 0;
    const mundoMercado = Object.assign({}, mundo, {
        mercado() {
            llamadas++;
            return [{ ore: 'Piroxeno', ciudad: 'Refinería Alfa', sistema: 'Jita', precio: 52, base: 35 },
                { ore: 'Feldespato', ciudad: 'Puerto Gris', sistema: 'Aura_Prime', precio: 5, base: 8 }];
        },
    });
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfgBol, azarDe(9));
    const segs = [];
    for (reloj = T0; reloj < T0 + 70 * MIN; reloj += 1000) {
        if (em.tick(reloj, [], mundoMercado) && em.actual) segs.push(Object.assign({}, em.actual));
    }
    const bol = segs.filter((s) => s.clase === 'boletin');
    comprueba('sale cada veinte minutos, mas o menos', bol.length >= 3 && bol.length <= 4, bol.length + ' en setenta minutos');
    comprueba('el primero no sale nada mas encender', bol.length && bol[0].inicio - T0 >= 10 * MIN,
        bol.length ? ((bol[0].inicio - T0) / 60000).toFixed(1) + ' min' : '');
    comprueba('cuenta la ciudad cara y la saturada, con el precio en palabras',
        bol.length && bol[0].texto.includes('Refinería Alfa') && bol[0].texto.includes('cincuenta y dos')
        && bol[0].texto.includes('Puerto Gris'), bol.length ? '"' + bol[0].texto + '"' : '');
    comprueba('solo se calculan los precios cuando toca', llamadas === bol.length, llamadas + ' consultas');
}

console.log('');
console.log('--- Dedicatorias ---');
{
    const D = require('../radio/dedicatorias.js');
    comprueba('una normal pasa tal cual', D.valida('Para mi hermano, que vuelva pronto de Rens.').ok);
    comprueba('no se cuelan palabras normales que llevan una grosera dentro',
        D.valida('Reconocer el terreno desde la computadora').ok);
    comprueba('un insulto no se lee', !D.valida('eres un gilipollas').ok);
    comprueba('ni disfrazado', !D.valida('m.i.e.r.d.a para todos').ok && !D.valida('p0lla').ok);
    comprueba('ni enlaces', !D.valida('pasaos por www.algo.com').ok);
    comprueba('ni parrafadas', !D.valida('a'.repeat(D.LARGO_MAX + 1)).ok);
    const grito = D.valida('HOLA A TODOS LOS PILOTOS!!!!');
    comprueba('a gritos, se baja el tono', grito.ok && grito.texto === 'Hola a todos los pilotos!', grito.texto);
    const b = new D.Buzon();
    b.apunta('tok', T0);
    comprueba('una por piloto cada diez minutos',
        b.espera('tok', T0 + MIN) > 0 && b.espera('tok', T0 + D.ESPERA_MS) === 0 && b.espera('otro', T0) === 0);
}

console.log('');
console.log('--- Quien entra tarde ---');
{
    const loc = locutorFalso();
    const em = new Emisora(bibliotecaFalsa(6), loc, () => cfg, azarDe(1));
    corre(em, T0, T0 + 90 * 1000, () => []);
    const p = em.paraCliente(reloj);
    comprueba('el cliente recibe desde cuando suena y cuanto dura', p.actual && p.actual.inicio <= reloj && p.actual.duracion > 0);
    comprueba('...y puede calcular por donde va', p.ahora - p.actual.inicio >= 0 && p.ahora - p.actual.inicio < p.actual.duracion,
        ((p.ahora - p.actual.inicio) / 1000) + ' s dentro de "' + p.actual.titulo + '"');
    cfg.encendida = false;
    const r = em.tick(reloj, [], mundo);
    comprueba('apagar la radio para la emision', r && r.apagada && em.actual === null);
    cfg.encendida = true;
}

console.log('');
console.log('--- Piezas: duracion de audio ---');
{
    // Un WAV de 1 s, 16 bits, 24 kHz, mono.
    const datos = Buffer.alloc(48000);
    const cab = Buffer.alloc(44);
    cab.write('RIFF', 0); cab.writeUInt32LE(36 + datos.length, 4); cab.write('WAVE', 8);
    cab.write('fmt ', 12); cab.writeUInt32LE(16, 16); cab.writeUInt16LE(1, 20); cab.writeUInt16LE(1, 22);
    cab.writeUInt32LE(24000, 24); cab.writeUInt32LE(48000, 28); cab.writeUInt16LE(2, 32); cab.writeUInt16LE(16, 34);
    cab.write('data', 36); cab.writeUInt32LE(datos.length, 40);
    comprueba('WAV de un segundo', duracionWav(Buffer.concat([cab, datos])) === 1000);
    // MP3: 100 frames MPEG1 capa III, 128 kbps, 44,1 kHz (417 bytes, 1152 muestras cada uno).
    const frame = Buffer.alloc(417);
    frame[0] = 0xff; frame[1] = 0xfb; frame[2] = 0x90; frame[3] = 0x64;
    const mp3 = Buffer.concat(Array(100).fill(frame));
    const esperado = Math.round(100 * 1152 / 44100 * 1000);
    comprueba('MP3 de cien frames', Mp3.duracionDe(mp3) === esperado, Mp3.duracionDe(mp3) + ' ms');
    comprueba('lo que no es MP3 dura cero', Mp3.duracionDe(Buffer.from('hola, esto no es audio')) === 0);
    const real = path.join(__dirname, '..', '..', 'client', 'assets', 'musica', 'espacio_retro_80.mp3');
    if (fs.existsSync(real)) {
        const d = Mp3.duracionArchivo(real);
        comprueba('un MP3 real del juego (ffprobe: 170,26 s)', Math.abs(d - 170261) < 300, (d / 1000) + ' s');
    }
}

console.log('');
console.log('--- Piezas: servidor de archivos ---');
(async () => {
    const http = require('http');
    const Radio = require('../radio/index.js');
    Config.asegura();
    const bytes = Buffer.alloc(5000, 7);
    fs.writeFileSync(path.join(Config.DIRS.voz, 'abc.mp3'), bytes);
    const srv = http.createServer((req, res) => { if (!Radio.sirve(req, res)) { res.writeHead(404); res.end('no'); } });
    await new Promise((r) => srv.listen(0, '127.0.0.1', r));
    const base = 'http://127.0.0.1:' + srv.address().port;
    const a = await fetch(base + '/radio/voz/abc.mp3');
    const cuerpo = Buffer.from(await a.arrayBuffer());
    comprueba('sirve un archivo de voz', a.status === 200 && a.headers.get('content-type') === 'audio/mpeg' && cuerpo.length === 5000);
    const b = await fetch(base + '/radio/voz/abc.mp3', { headers: { Range: 'bytes=100-199' } });
    comprueba('atiende rangos', b.status === 206 && Buffer.from(await b.arrayBuffer()).length === 100);
    const c = await fetch(base + '/radio/voz/..%2F..%2Fconfig.json');
    comprueba('no deja salir de la carpeta', c.status === 404);
    const d = await fetch(base + '/radio/otra/abc.mp3');
    comprueba('solo sus carpetas', d.status === 404);
    srv.close();

    console.log('');
    console.log('--- Frases fijas: se guardan, no caducan y se pregraban ---');
    {
        const { Locutor } = require('../radio/locutor.js');
        const Guiones = require('../radio/guiones.js');
        const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_voz_'));
        const frame = Buffer.alloc(417);
        frame[0] = 0xff; frame[1] = 0xfb; frame[2] = 0x90; frame[3] = 0x64;
        let llamadas = 0;
        const f5 = async () => { llamadas++; return { ok: true, arrayBuffer: async () => Buffer.concat(Array(50).fill(frame)) }; };
        const loc = new Locutor(dir, () => cfg, f5);
        loc.disponible = true;
        const espera = async (l = loc) => { while (l.ocupado || l.cola.length) await new Promise((r) => setTimeout(r, 5)); };

        loc.pide('Una opinión cualquiera.', 1, true);
        loc.pide('Son las diez, hora de la red estelar.', 1, false);
        await espera();
        const archivos = fs.readdirSync(dir).sort();
        comprueba('la fija se guarda con f_ y la normal sin', archivos.length === 2
            && archivos.filter((f) => f.startsWith('f_')).length === 1, archivos.join(', '));

        // Tres dias despues: la hora se borra, la opinion no.
        const viejo = new Date(Date.now() - 3 * 24 * 3600 * 1000);
        for (const f of fs.readdirSync(dir)) fs.utimesSync(path.join(dir, f), viejo, viejo);
        loc.poda(Date.now());
        const quedan = fs.readdirSync(dir);
        comprueba('la poda de 48 h no toca las fijas', quedan.length === 1 && quedan[0].startsWith('f_'), quedan.join(', '));

        // Un locutor nuevo (reinicio) la encuentra en disco sin llamar a F5.
        const loc2 = new Locutor(dir, () => cfg, f5);
        const antes = llamadas;
        const r = loc2.pide('Una opinión cualquiera.', 1, true);
        comprueba('tras reiniciar suena sin volver a generarla', r.estado === 'listo' && llamadas === antes);
        comprueba('y al usarla se le renueva la fecha', Date.now() - fs.statSync(path.join(dir, quedan[0])).mtimeMs < 60000);

        // Pregrabar: libre() y tiene() dejan recorrer la lista de una en una.
        const tema = { archivo: 'Astrolabe Jump.mp3', titulo: 'Astrolabe Jump' };
        const lista = Guiones.fijas({ emisora: 'Radio Red Estelar', mundo, temas: [tema] });
        comprueba('hay mas de ciento sesenta frases fijas', lista.length > 160, lista.length + ' (con las 4 del tema)');
        const presentaciones = Guiones.presentaciones(tema);
        comprueba('cada tema tiene sus presentaciones, siempre las mismas', presentaciones.length === 4
            && presentaciones.every((t) => t.includes('Astrolabe Jump'))
            && JSON.stringify(presentaciones) === JSON.stringify(Guiones.presentaciones(Object.assign({}, tema))));
        for (const t of presentaciones) { loc2.disponible = true; loc2.pide(t, 2, true); await espera(loc2); }
        comprueba('las presentaciones quedan grabadas', presentaciones.every((t) => loc2.tiene(t)));
        loc2.borra(presentaciones);
        comprueba('al quitar el tema se borran sus presentaciones', presentaciones.every((t) => !loc2.tiene(t))
            && fs.readdirSync(dir).length === 1);
        fs.rmSync(dir, { recursive: true, force: true });
    }

    console.log('');
    console.log('Orden de la lista');
    {
        const { Biblioteca } = require('../radio/biblioteca.js');
        const bib = new Biblioteca({}, null);
        for (const [a, ti] of [['a.mp3', 'Alfa'], ['b.mp3', 'Beta'], ['c.mp3', 'Gamma'], ['d.mp3', 'Delta']]) {
            bib.musica[a] = { archivo: a, titulo: ti, duracion: 1000 };
        }
        const orden = ['c.mp3', 'a.mp3'];  // b y d, sin colocar, detras por titulo: Beta, Delta
        const seq = [];
        for (let i = 0; i < 6; i++) seq.push(bib.elige(T0 + i, null, [], orden).archivo);
        comprueba('suena en el orden de la lista', seq.join() === 'c.mp3,a.mp3,b.mp3,d.mp3,c.mp3,a.mp3', seq.join());
        const seq2 = [];
        for (let i = 0; i < 3; i++) seq2.push(bib.elige(T0 + 10 + i, null, ['d.mp3'], orden).archivo);
        comprueba('se salta los apagados', seq2.join() === 'b.mp3,c.mp3,a.mp3', seq2.join());
        // Acaba de sonar a.mp3; se reordena y a.mp3 pasa al final: sigue d.
        const nuevo = ['c.mp3', 'd.mp3', 'b.mp3', 'a.mp3'];
        comprueba('reordenar sigue desde el ultimo que sono', bib.elige(T0 + 20, null, [], nuevo).archivo === 'c.mp3'
            && bib.elige(T0 + 21, null, [], nuevo).archivo === 'd.mp3');
    }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
