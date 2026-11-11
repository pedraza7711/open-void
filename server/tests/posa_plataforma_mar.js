'use strict';
// La nave se POSA en las plataformas de un asentamiento del mar (pueblos_mar.js): sobre la cubierta, no
// amarizada (antes el bucle miraba solo si debajo habia mar y la daba por amarizada: el cliente la
// hundia hasta su linea de flotacion, media nave dentro de la plataforma). Y al lado, en el agua, si amariza.
//
//   node server/tests/posa_plataforma_mar.js

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves-posa-mar-'));
const M = require('./_mundo');
const { listo } = M;
const Puestos = require('../puestos');
const Cities = require('../planet_cities');
const Mar = require('../mar');
const PUERTO = 8217;

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_CAJAS: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'pipe'],
    });
    servidor.stderr.on('data', (d) => process.stdout.write('       [srv!] ' + d));
}
function mata() {
    return new Promise((res) => {
        if (!servidor) return res();
        const plazo = setTimeout(res, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        servidor.kill();
    });
}
function conecta() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { token: '', yo: '', nave: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoFlotante', password: 'BancoMar123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_init') est.yo = m.playerId;
            if (m.type === 's_auth_success') { est.token = m.token; resolve({ ws, est }); }
            if (m.type === 's_world_state') est.nave = (m.ships || []).find((n) => n.id === est.yo) || est.nave;
        });
    });
}

(async () => {
    const puestosDe = (p) => Puestos.generaPuestos(p, M.ciudades(p), Cities.generateDeposits(p), Cities.generatePOIs(p));
    const pl = M.buscaPlaneta((p) => p.systemId === M.INICIO && puestosDe(p).some((q) => q.estilo === 'mar'));
    if (!pl) throw new Error('no hay asentamiento del mar en el sistema del inicio');
    const pu = puestosDe(pl).find((q) => q.estilo === 'mar');
    const plano = Puestos.planoDe(pu);
    const C = [pl.x, pl.y, pl.z];
    console.log(`(${pu.nombre} en ${pl.id})`);
    const sobre = (x, z, alto) => {
        const q = Puestos.aPlaneta(pu, x, alto, z);
        return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z };
    };
    // altura de la nave sobre la cubierta (m), en el marco del puesto
    const altura = () => {
        const nv = c.est.nave;
        return Puestos.aLocal(pu, nv.x - C[0], nv.y - C[1], nv.z - C[2]).y;
    };

    arranca(); await listo(PUERTO);
    let c = await conecta();
    const token = c.est.token;
    c.ws.close(); await mata();
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[token], Object.assign({ systemId: pl.systemId }, sobre(0, 0, 40)));
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    arranca(); await listo(PUERTO);
    c = await conecta();
    await hasta(() => c.est.nave, 8000);

    const posa = async (nombre, x, z, agua) => {
        // (recien despegada, el despegue la sigue subiendo: se repite el salto hasta que se queda)
        const fin = Date.now() + 10000;
        while (Date.now() < fin) {
            c.ws.send(JSON.stringify(Object.assign({ type: 'c_prueba_tp' }, sobre(x, z, 12))));
            await espera(400);
            const nv = c.est.nave;
            const q = nv ? Puestos.aLocal(pu, nv.x - C[0], nv.y - C[1], nv.z - C[2]) : null;
            if (q && !nv.isLanded && Math.abs(q.y - 12) < 3 && Math.hypot(q.x - x, q.z - z) < 3) break;
        }
        c.ws.send(JSON.stringify({ type: 'c_land' }));
        await hasta(() => c.est.nave && c.est.nave.isLanded, 15000);
        await espera(800);
        const nv = c.est.nave;
        const h = altura();
        if (agua) {
            comprueba(`${nombre}: amariza`, !!(nv && nv.isLanded && nv.amarizada), `${h.toFixed(2)} m sobre la cubierta`);
        } else {
            comprueba(`${nombre}: se posa`, !!(nv && nv.isLanded), String(nv && nv.isLanded));
            comprueba(`${nombre}: no amariza`, !!(nv && !nv.amarizada), String(nv && nv.amarizada));
            // (el centro de la nave queda LANDING_CLEARANCE, 3 m, sobre su suelo; amarizada, ~1 m mas abajo)
            comprueba(`${nombre}: sobre la cubierta, no hundida`, h > 2.0 && h < 4.0, `${h.toFixed(2)} m sobre la cubierta`);
        }
        c.ws.send(JSON.stringify({ type: 'c_takeoff' }));
        await hasta(() => c.est.nave && !c.est.nave.isLanded, 5000);
        await espera(500);
    };
    await posa('plataforma central', 0, 0, false);
    const hx = plano.plataformas.find((q) => q.forma === 'hex' && q.r > 15);
    await posa('isla hexagonal', hx.x, hx.z, false);
    // en el agua, lejos de todo
    const ang = Math.atan2(hx.z, hx.x) + Math.PI / 6;
    await posa('el mar de al lado', Math.cos(ang) * 40, Math.sin(ang) * 40, true);

    c.ws.close(); await mata();
    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
