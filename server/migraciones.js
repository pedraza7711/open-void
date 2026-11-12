/**
 * MIGRACIONES DE LA PARTIDA GUARDADA: cambios de nombre que hay que llevar a los datos ya escritos.
 *
 * Se requiere lo PRIMERO en server.js, antes de que ningun modulo lea su archivo de data/. Cada
 * migracion corre una sola vez: deja una marca en data/ y la proxima vez no hace nada.
 *
 * minerales (11/11/2026): los tres minerales de roca tenian nombres de otro juego (Veldspar, Scordite,
 *   Pyroxeres). Pasan a minerales reales: Feldespato, Corindon y Piroxeno. Los nombres estan en las
 *   bodegas, almacenes, lotes, mercados, contratos, cajas (ref_veldspar...), yacimientos, ajustes del
 *   mando... asi que se cambian en el texto de TODOS los .json de data/, con una copia antes.
 */
const fs = require('fs');
const path = require('path');

const DATA = process.env.NAVES_DATA || path.join(__dirname, 'data');

const MIGRACIONES = [
    {
        id: 'minerales_2026-11-11',
        cambios: [
            ['Veldspar', 'Feldespato'], ['veldspar', 'feldespato'],
            ['Scordite', 'Corindón'], ['scordite', 'corindon'],
            ['Pyroxeres', 'Piroxeno'], ['pyroxeres', 'piroxeno'],
        ],
    },
];

function jsonDe(carpeta) {
    const out = [];
    let nombres = [];
    try { nombres = fs.readdirSync(carpeta, { withFileTypes: true }); } catch (e) { return out; }
    for (const d of nombres) {
        const ruta = path.join(carpeta, d.name);
        if (d.isDirectory()) {
            if (!d.name.startsWith('_antes_')) out.push(...jsonDe(ruta));
        } else if (d.name.endsWith('.json')) {
            out.push(ruta);
        }
    }
    return out;
}

function aplica(m) {
    const marca = path.join(DATA, '.migrado_' + m.id);
    if (fs.existsSync(marca) || !fs.existsSync(DATA)) return 0;
    const copia = path.join(DATA, '_antes_' + m.id);
    let n = 0;
    for (const ruta of jsonDe(DATA)) {
        let texto;
        try { texto = fs.readFileSync(ruta, 'utf8'); } catch (e) { continue; }
        let nuevo = texto;
        for (const [a, b] of m.cambios) nuevo = nuevo.split(a).join(b);
        if (nuevo === texto) continue;
        // Que siga siendo JSON valido antes de tocar nada.
        try { JSON.parse(nuevo); } catch (e) { console.warn('[MIGRACION] ' + m.id + ': no se toca ' + ruta + ' (' + e.message + ')'); continue; }
        const destino = path.join(copia, path.relative(DATA, ruta));
        fs.mkdirSync(path.dirname(destino), { recursive: true });
        fs.copyFileSync(ruta, destino);
        fs.writeFileSync(ruta + '.migrando', nuevo);
        fs.renameSync(ruta + '.migrando', ruta);
        n++;
    }
    fs.writeFileSync(marca, new Date().toISOString() + ' ' + n + ' archivos\n');
    if (n > 0) console.log('[MIGRACION] ' + m.id + ': ' + n + ' archivos de la partida al dia (copia en ' + copia + ')');
    return n;
}

function migra() {
    let total = 0;
    for (const m of MIGRACIONES) total += aplica(m);
    return total;
}

migra();

module.exports = { migra, MIGRACIONES };
