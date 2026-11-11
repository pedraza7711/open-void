// EL PLANETA DEL INICIO (70-100 km) contra un servidor de verdad: llegar y moverse.
//
//     node server/tests/grande_curvatura.js
//
// Antes era Brumal Magna (200 km), que se fue con el wipe del 15/10/2026;
// ahora todos los planetas son grandes. El piloto entra en el sistema de
// inicio junto a la estacion. Comprueba que:
//   - el planeta llega en el estado del mundo con su radio y su ciudad;
//   - c_warp_to "ciudad:<id>" lo lleva con curvatura hasta 400 m por encima
//     del techo atmosferico sobre esa ciudad (cientos de km rodeando el
//     planeta, sin atravesarlo);
//   - pedirlo desde DENTRO de la atmosfera no arranca y avisa;
//   - desde alli, el descenso automatico ([L]) llega a posarse en la ciudad.

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_grande_'));
const PUERTO = 8211;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const URL = 'ws://127.0.0.1:' + PUERTO;
const NOMBRE = 'PilotoGrande', CLAVE = 'BancoIFCS123';
// El planeta del sistema de inicio (_mundo.js) y la ciudad de su primera luna.
const MUNDO = require('./_mundo');
const PLANETA = MUNDO.PRINCIPAL;
const CENTRO = [PLANETA.x, PLANETA.y, PLANETA.z];
const RADIO = PLANETA.radius;
const TECHO = 3200;  // server.js, ATMO_CEILING

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function esperaA(cond, ms) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await espera(100); }
    return cond();
}
function arranca() {
    return spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
}
function mata(s) {
    return new Promise((res) => {
        const plazo = setTimeout(res, 4000);
        s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        s.kill();
    });
}
function entra() {
    return new Promise((resolve) => {
        const ws = new WebSocket(URL, { maxPayload: 64 * 1024 * 1024 });
        const c = { ws, id: null, token: null, yo: null, mundo: [], ciudades: null, avisos: [], minDist: Infinity };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: NOMBRE, password: CLAVE })));
        ws.on('message', (b) => {
            const d = JSON.parse(b.toString());
            if (d.type === 's_init') { c.id = d.playerId; if (d.planetCities) c.ciudades = d.planetCities; }
            else if (d.type === 's_auth_success') { c.token = d.token; resolve(c); }
            else if (d.type === 's_system_changed') c.ciudades = d.planetCities;
            else if (d.type === 's_social_aviso') c.avisos.push(d.texto);
            else if (d.type === 's_world_state') {
                c.mundo = d.ships;
                c.yo = d.ships.find((s) => s.id === c.id) || c.yo;
                if (c.yo) c.minDist = Math.min(c.minDist, Math.hypot(c.yo.x - CENTRO[0], c.yo.y - CENTRO[1], c.yo.z - CENTRO[2]));
            }
        });
    });
}
const manda = (c, m) => c.ws.send(JSON.stringify(m));

(async () => {
    // Primer arranque: el piloto nace en el sistema de inicio, junto a la estacion.
    const s0 = arranca(); await listo(PUERTO);
    let c = await entra(); await espera(500);
    const tok0 = c.token;
    let s = s0;
    await esperaA(() => c.yo && c.mundo.length > 0, 10000);
    console.log('--- El planeta del inicio ---');
    const pl = c.mundo.find((e) => e.id === PLANETA.id);
    comprueba('el planeta esta en el mundo', !!pl);
    comprueba('con su radio', pl && Math.abs((pl.radius || 0) - RADIO) < 1, pl ? String(pl.radius) : '-');
    await esperaA(() => c.ciudades, 5000);
    const lista = c.ciudades && c.ciudades[PLANETA.id];
    const ciudades = lista ? (Array.isArray(lista) ? lista : lista.cities) : [];
    comprueba('con su ciudad (una)', ciudades && ciudades.length === 1, ciudades ? ciudades.length + ' ciudades' : '-');
    if (!ciudades || !ciudades.length) { await fin(s, c); return; }

    // Su unica ciudad.
    const desde = [c.yo.x - CENTRO[0], c.yo.y - CENTRO[1], c.yo.z - CENTRO[2]];
    const ld = Math.hypot(...desde);
    const ciudad = ciudades[0];
    const arco = Math.acos((ciudad.nx * desde[0] + ciudad.ny * desde[1] + ciudad.nz * desde[2]) / ld) * RADIO;
    console.log(`  destino: ${ciudad.name}, a ${(arco / 1000).toFixed(0)} km de arco sobre la superficie`);

    console.log('--- Curvatura hasta la ciudad ---');
    c.minDist = Infinity;
    const t0 = Date.now();
    manda(c, { type: 'c_warp_to', targetId: 'ciudad:' + ciudad.id });
    comprueba('arranca la curvatura', await esperaA(() => c.yo && c.yo.isWarping, 5000));
    const llego = await esperaA(() => c.yo && !c.yo.isWarping, 900000);
    const seg = (Date.now() - t0) / 1000;
    comprueba('llega', llego, `${seg.toFixed(0)} s`);
    const p = [c.yo.x - CENTRO[0], c.yo.y - CENTRO[1], c.yo.z - CENTRO[2]];
    const r = Math.hypot(...p);
    const cosC = (p[0] * ciudad.nx + p[1] * ciudad.ny + p[2] * ciudad.nz) / r;
    const lado = Math.acos(Math.min(1, cosC)) * RADIO;
    const alt = r - (ciudad.deckRadius || RADIO);
    comprueba('sobre la ciudad', lado < 300, `${lado.toFixed(0)} m de lado`);
    // Por encima del aire mas alto del planeta (relieve maximo ~1,8 km + techo).
    comprueba('por encima del techo atmosferico', alt > TECHO && alt < TECHO + 2500, `${alt.toFixed(0)} m sobre la cubierta`);
    comprueba('sin atravesar el planeta por el camino', c.minDist > RADIO, `paso a ${((c.minDist - RADIO) / 1000).toFixed(1)} km del radio`);

    // Ya fuera del aire, otra ciudad (la de una luna): tambien se puede.
    const lunaC = MUNDO.LUNAS[0] && c.ciudades[MUNDO.LUNAS[0].id];
    const otra = lunaC ? (Array.isArray(lunaC) ? lunaC : lunaC.cities)[0] : ciudad;
    manda(c, { type: 'c_warp_to', targetId: 'ciudad:' + otra.id });
    comprueba('desde alli, a otra ciudad tambien', await esperaA(() => c.yo && c.yo.isWarping, 5000));
    await esperaA(() => c.yo && !c.yo.isWarping, 300000);

    // Segundo arranque: el piloto 80 m sobre la cubierta de la ciudad -lo que
    // le queda tras bajar a mano desde donde le deja la curvatura-.
    c.token = c.token || tok0;
    c.ws.close(); await mata(s);
    const pj2 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const rr = (ciudad.deckRadius || RADIO) + 80;
    Object.assign(pj2.jugadores[c.token], { systemId: MUNDO.INICIO, x: CENTRO[0] + ciudad.nx * rr, y: CENTRO[1] + ciudad.ny * rr,
        z: CENTRO[2] + ciudad.nz * rr, rotY: 0, rotX: 0, isLanded: false });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj2));
    s = arranca(); await listo(PUERTO);
    const tok = c.token;
    c = await entra(); c.token = tok;
    await esperaA(() => c.yo, 10000);

    console.log('--- Desde dentro de la atmosfera no arranca ---');
    const n0 = c.avisos.length;
    manda(c, { type: 'c_warp_to', targetId: 'ciudad:' + otra.id });
    await espera(1500);
    comprueba('no salta', c.yo && !c.yo.isWarping);
    comprueba('y se lo dice', c.avisos.length > n0, c.avisos[c.avisos.length - 1] || '');

    console.log('--- Aterrizar en la ciudad ---');
    manda(c, { type: 'c_land' });
    const posada = await esperaA(() => c.yo && c.yo.isLanded, 120000);
    comprueba('se posa', posada);
    comprueba('en esa ciudad', posada && (c.yo.landedCityId === ciudad.id || c.yo.townCityId === ciudad.id),
        `${c.yo.landedCityId || c.yo.townCityId || '-'}`);
    await fin(s, c);
})();

async function fin(s, c) {
    try { c.ws.close(); } catch (e) { /* ya cerrado */ }
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
    process.exit(fallos === 0 ? 0 : 1);
}
