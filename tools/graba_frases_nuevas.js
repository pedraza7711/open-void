// Graba YA con F5 las frases fijas de unos momentos de la IA de la nave y de
// la torre, en las carpetas de voz de verdad (server/data/ia_nave/voz y
// server/data/torre/voz), con el mismo locutor y la misma clave que usa el
// servidor. Sin esto se graban solas, pero en los ratos libres de F5 mientras
// se juega: la primera vez que salen, tardan o van solo con subtitulo.
//
//   node tools/graba_frases_nuevas.js                      (los de los piratas del aire y las torretas)
//   node tools/graba_frases_nuevas.js ia:emboscada_babor torre:salida_piratas
//
// Hace falta F5 encendido (D:\FASE8 VOICE, puerto 8000). Sin NAVES_DATA ni PORT:
// con ellos el locutor no pide nada a F5 (server/radio/locutor.js).
const path = require('path');
const SERVER = path.join(__dirname, '..', 'server');
const { Locutor } = require(path.join(SERVER, 'radio', 'locutor.js'));
const IAConfig = require(path.join(SERVER, 'ia_nave', 'config.js'));
const IAFrases = require(path.join(SERVER, 'ia_nave', 'frases.js'));
const TorreConfig = require(path.join(SERVER, 'torre', 'config.js'));
const TorreFrases = require(path.join(SERVER, 'torre', 'frases.js'));

const POR_DEFECTO = [
    'ia:combate_entra', 'ia:torreta_abatido',
    'ia:emboscada_babor', 'ia:emboscada_estribor', 'ia:emboscada_popa', 'ia:emboscada_proa',
    'ia:emboscada_perdidos', 'ia:emboscada_retirada', 'ia:emboscada_limpia', 'ia:guarida_cerca',
    'torre:salida_piratas',
];

function textosIA(momento) {
    const m = IAConfig.leeFrases()[momento];
    if (!m) throw new Error('la IA no tiene el momento ' + momento);
    return m.datos.concat(m.remates).map((l) => IAFrases.lee(l, [1]).texto)
        .filter((t) => t && IAFrases.huecos(t).length === 0);
}

function textosTorre(momento) {
    const m = TorreFrases.MOMENTOS[momento];
    if (!m) throw new Error('la torre no tiene el momento ' + momento);
    return m.frases.slice();
}

(async () => {
    const pedidos = process.argv.slice(2).length ? process.argv.slice(2) : POR_DEFECTO;
    IAConfig.asegura();
    TorreConfig.asegura();
    const ia = new Locutor(IAConfig.DIRS.voz, IAConfig.lee, null, '[IA NAVE]', 1);
    const torre = new Locutor(TorreConfig.DIRS.voz, TorreConfig.lee, null, '[TORRE]', 0);
    const trabajos = [];
    for (const p of pedidos) {
        const [quien, momento] = p.split(':');
        const loc = quien === 'torre' ? torre : ia;
        const textos = quien === 'torre' ? textosTorre(momento) : textosIA(momento);
        for (const t of textos) trabajos.push({ loc, t, momento });
    }
    const faltan = trabajos.filter((x) => !x.loc.tiene(x.t));
    console.log(`${trabajos.length} frases, faltan ${faltan.length}`);
    for (const x of faltan) x.loc.pide(x.t, 0, true);
    const t0 = Date.now();
    let antes = -1;
    while (true) {
        const estados = faltan.map((x) => x.loc.pide(x.t, 0, true).estado);
        const listas = estados.filter((e) => e === 'listo').length;
        const errores = faltan.filter((x, i) => estados[i] === 'error');
        if (listas !== antes) { console.log(`  ${listas}/${faltan.length} grabadas (${((Date.now() - t0) / 1000).toFixed(0)} s)`); antes = listas; }
        if (listas + errores.length === faltan.length) {
            for (const x of errores) console.log('  FALLO ' + x.momento + ': ' + x.t + ' — ' + (x.loc.pide(x.t, 0, true).error || ''));
            console.log(errores.length ? 'TERMINADO CON FALLOS' : 'LISTO');
            process.exit(errores.length ? 1 : 0);
        }
        await new Promise((r) => setTimeout(r, 1000));
    }
})().catch((e) => { console.error(e); process.exit(1); });
