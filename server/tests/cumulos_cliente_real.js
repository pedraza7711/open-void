/**
 * LOS CUMULOS (sectores.js) EN EL JUEGO REAL
 *
 *     VENTANA=1 FOTOS=<dir> node server/tests/cumulos_cliente_real.js
 *     CUANTOS=4 ...                     (cabeceras que visita; 3 de serie)
 *     TIPOS=fortin,granja ...           (en vez de cabeceras: un satelite con esa instalacion, solo sus fotos)
 *     NOCHE=1 ...                       (los busca en la cara de noche: para ver las luces)
 *
 * Arranca el servidor con datos temporales y el teletransporte de los bancos (NAVES_TEST_CAJAS) y
 * lanza client/tests/cumulos_real.gd con Main.tscn de verdad: va a varias cabeceras de cumulo del
 * planeta del inicio (de dia y de funciones distintas), comprueba que el pueblo se monta y saca fotos
 * desde el aire y a ras de suelo; despues va a uno de sus satelites y fotografia las instalaciones.
 * Mide los fps sobre la cabecera. Sin VENTANA no hay fotos.
 *
 * Los sitios (cabecera, satelite, camara) los calcula este lado con el relieve de verdad (_mundo.js)
 * y se los pasa al cliente en CUMULOS, en coordenadas del planeta.
 */
const { spawn, spawnSync } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const M = require('./_mundo');

const PUERTO = 8139;
const RAIZ = path.join(__dirname, '..');
const CLIENTE = path.join(RAIZ, '..', 'client');
const GODOT = 'E:/godot naves/Godot_v4.7.2-stable_win64.exe';
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cumulos_real_'));
process.env.NAVES_DATA = DATOS;
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Sectores = require('../sectores');

// Los cumulos del planeta del inicio, con la misma cuenta que el servidor.
const p = Object.assign({}, M.PRINCIPAL);
p.cities = M.ciudades(M.PRINCIPAL);
const puestos = Puestos.generaPuestos(p, p.cities, Cities.generateDeposits(p));
const cabeceras = puestos.filter((q) => q.cumulo && q.cumulo.sat.length && M.luz([q.nx, q.ny, q.nz]) > 0.35);
const elegidas = [];
for (const q of cabeceras) {
    if (elegidas.some((e) => e.cumulo.funcion === q.cumulo.funcion)) continue;
    elegidas.push(q);
    if (elegidas.length >= (Number(process.env.CUANTOS) || 3)) break;
}
const local = (dir, alto) => { const u = M.pose(p, dir, alto); return [u.nx * u.r, u.ny * u.r, u.nz * u.r]; };
const CUMULOS = elegidas.map((q) => {
    const s = q.cumulo.sat[0];
    return {
        id: q.id, nombre: q.nombre, funcion: q.cumulo.funcion, estilo: q.estilo, satelites: q.cumulo.sat.length,
        sat: {
            nave: local(s, 130), centro: local(s, 6),
            ojos: [0, 2.1, 4.2].map((a) => local(Sectores.desplaza(s, 240, a, p.radius), 95)),
            cerca: local(Sectores.desplaza(s, 135, 1.0, p.radius), 24),
        },
    };
});
const sitio = (s) => ({
    nave: local(s, 130), centro: local(s, 6),
    ojos: [0, 2.1, 4.2].map((a) => local(Sectores.desplaza(s, 240, a, p.radius), 95)),
    cerca: local(Sectores.desplaza(s, 135, 1.0, p.radius), 24),
});
if (process.env.TIPOS) {
    // Un satelite con cada instalacion pedida (hitos.js satelites), montando el planeta como el servidor.
    const Hitos = require('../hitos');
    const Ruinas = require('../ruinas');
    p.puestos = puestos;
    p.pois = Cities.generatePOIs(p, puestos);
    Ruinas.monta(p, p.pois);
    p.deposits = []; p.bases = []; p.circuitos = []; p.houses = [];
    const noche = !!process.env.NOCHE;
    CUMULOS.length = 0;
    for (const tipo of process.env.TIPOS.split(',')) {
        const h = Hitos.satelites(p).find((x) => x.tipo === tipo && (noche ? M.luz(x.d) < -0.3 : M.luz(x.d) > (Number(process.env.LUZ) || 0.35)));
        if (!h) { console.log(`(no hay ${tipo} ${noche ? 'de noche' : 'de dia'} en este planeta)`); continue; }
        const q = puestos.find((x) => x.id === h.cumulo);
        CUMULOS.push({ id: q.id, nombre: `${h.nombre} (de ${q.nombre})`, funcion: tipo, estilo: h.estilo, satelites: q.cumulo.sat.length,
            solo_sat: true, sat: sitio(q.cumulo.sat[h.satelite]) });
    }
}
console.log(`cabeceras de dia: ${cabeceras.length}; se visitan: ${CUMULOS.map((c) => `${c.nombre} [${c.funcion}, ${c.estilo}, ${c.satelites} sat]`).join(', ')}`);

let servidor = null;
const arranca = () => { servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_CAJAS: '1' }), cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'] }); };
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill(); servidor = null;
});

(async () => {
    if (!CUMULOS.length) { console.log('MAL  no hay cabeceras de dia con satelites'); process.exit(1); }
    arranca();
    await M.listo(PUERTO);
    const args = ['--path', CLIENTE, '--script', 'tests/cumulos_real.gd'];
    if (!process.env.VENTANA) args.unshift('--headless');
    const r = spawnSync(GODOT, args, {
        env: Object.assign({}, process.env, { NAVES_SERVIDOR: 'ws://127.0.0.1:' + PUERTO, CUMULOS: JSON.stringify(CUMULOS), PLANETA_ID: p.id }),
        encoding: 'utf8', timeout: 560000,
    });
    const salida = (r.stdout || '') + (r.stderr || '');
    console.log(salida.split('\n').filter((x) => /^\s*(OK|MAL|---|TODO|FALLO|  )|SCRIPT ERROR|ERROR|fps/.test(x)).join('\n'));
    await mata();
    fs.rmSync(DATOS, { recursive: true, force: true });
    process.exit(r.status === 0 ? 0 : 1);
})();
