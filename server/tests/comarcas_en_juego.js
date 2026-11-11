/**
 * LAS COMARCAS EN EL BUCLE DE VERDAD
 *
 *     node server/tests/comarcas_en_juego.js
 *
 * Se siembra una partida con la nave quieta a 45 m sobre una comarca de cada
 * cuerpo del sistema de inicio y se lee lo que manda el servidor: el bioma
 * tiene que nombrar la comarca (comarcas.js) y, en las de roca, su mineral.
 * El sitio se busca con la misma cuenta que pinta el cliente.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Terrain = require('../planet_terrain.js');
const Comarcas = require('../comarcas.js');

const PUERTO = 8097;
const M = require('./_mundo');
const { listo } = M;
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_comarcas_'));
const NOMBRE = 'BancoComarca';
const CLAVE = 'BancoComarca123';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

// En cada cuerpo, un sitio de tierra con comarca; si las hay de roca, una de roca.
const SITIOS = [];
for (const p of M.planetas()) {
    if (!p.biomasExtra) continue;
    const tierra = (d, suelo, fondo) => fondo <= 0.01;
    const deRoca = (d) => { const c = Comarcas.en(p, d); return c && Comarcas.INFO[c].ore; };
    const conCom = (d) => !!Comarcas.en(p, d);
    // Lejos de la ciudad (su casco tapa el bioma), pero no tanto.
    const lejos = (d) => {
        const c = M.ciudad(p);
        if (!c) return true;
        const dot = d[0] * c.nx + d[1] * c.ny + d[2] * c.nz;
        return Math.acos(Math.min(1, dot)) * p.radius > 1500;
    };
    const d = M.buscaDir(p, (d, s, f) => tierra(d, s, f) && lejos(d) && deRoca(d))
        || M.buscaDir(p, (d, s, f) => tierra(d, s, f) && lejos(d) && conCom(d));
    if (d) SITIOS.push({ p, d, com: Comarcas.en(p, d) });
    else console.log(`  (sin sitio con comarca en ${p.id})`);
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
function entra(ms) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        let yo = '', token = '', vistos = 0;
        const fin = setTimeout(() => { ws.close(); resolve({ token, nave: null }); }, ms);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: NOMBRE, password: CLAVE })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') token = m.token;
            if (m.type === 's_init') yo = m.playerId;
            if (m.type === 's_world_state' && yo) {
                const n = (m.ships || []).find((s) => s.id === yo);
                if (n && ++vistos >= 5) { clearTimeout(fin); ws.close(); resolve({ token, nave: n }); }
            }
        });
        ws.on('error', () => {});
    });
}

(async () => {
    comprueba('hay sitios con comarca en el sistema de inicio', SITIOS.length > 0, SITIOS.map((s) => `${s.p.id}:${s.com}`).join(' '));
    let s = arranca(); await listo(PUERTO);
    const { token } = await entra(4000);
    await espera(800);
    await mata(s);
    comprueba('cuenta creada', !!token);

    for (const { p, d, com } of SITIOS) {
        const suelo = Terrain.planetSurfaceRadius(d[0], d[1], d[2], p.radius, p.terrainSeed, p.seaLevel);
        const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
        const f = pj.jugadores[token];
        f.systemId = M.INICIO;
        f.x = p.x + d[0] * (suelo + 45); f.y = p.y + d[1] * (suelo + 45); f.z = p.z + d[2] * (suelo + 45);
        fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
        s = arranca(); await listo(PUERTO);
        const { nave } = await entra(6000);
        await mata(s);
        const inf = Comarcas.INFO[com];
        console.log(`${p.id} (${com}):`);
        comprueba('llega el estado de la nave', !!nave);
        if (nave) {
            comprueba('el bioma nombra la comarca', String(nave.currentBiome).startsWith(inf.nombre), `"${nave.currentBiome}"`);
            if (inf.ore) comprueba('y su mineral', String(nave.currentBiome).includes(inf.ore));
        }
    }
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
