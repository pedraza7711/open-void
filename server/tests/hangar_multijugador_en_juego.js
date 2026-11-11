/**
 * MUCHOS PILOTOS EN EL MISMO HANGAR (servidor de verdad, tres clientes)
 *
 *     node server/tests/hangar_multijugador_en_juego.js
 *
 * El 11/10/2026 tres pilotos entraron por orden en el mismo hangar: despues no podian sacar la nave ("ocupado",
 * "no tienes nave en este hangar") y habia naves unas encima de otras en la plataforma. Aqui los tres llegan a
 * la vez sobre la ciudad del planeta del inicio, piden aterrizar, bajan por turnos, quedan guardadas, piden la
 * nave a la vez, uno despega, otro se desconecta y vuelve, y el servidor se reinicia. Mirando en todo momento
 * que nunca haya dos naves a la vez en la boca del pozo ni dos naves visibles en el mismo sitio.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_hangar_mj_'));
const CLAVE = 'ClaveHangar123';
const PILOTOS = ['Hangar_Uno', 'Hangar_Dos', 'Hangar_Tres'];

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let servidor = null;
let registro = '';
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (b) => { registro += b.toString(); });
    servidor.stderr.on('data', (b) => { registro += b.toString(); });
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 300); });
        servidor.kill();
        servidor = null;
    });
}
async function acaba() {
    await mata();
    if (fallos) {
        const lineas = registro.split('\n').filter((l) => /HANGAR|ATERRIZAJE|APROXIMACION|DESPEGUE|Error|error/.test(l));
        console.log('\n--- registro del servidor (hangar) ---\n' + lineas.slice(-60).join('\n'));
    }
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}

function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const e = { naves: [], yo: '', token: '', denegado: null, hangar: [], ok: false };
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (err) { return; }
            if (m.type === 's_init') e.yo = m.playerId;
            if (m.type === 's_auth_success') { e.token = m.token; e.ok = true; }
            if (m.type === 's_world_state') e.naves = m.ships || [];
            if (m.type === 's_land_denied') e.denegado = m;
            if (m.type === 's_hangar_result') e.hangar.push(m);
        });
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: CLAVE })));
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (e.ok && e.yo && e.naves.length) { clearInterval(mira); resolve({ ws, e, nombre }); }
            if (Date.now() - t0 > 10000) { clearInterval(mira); reject(new Error('no entra ' + nombre)); }
        }, 100);
    });
}
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return cond();
}
const manda = (c, m) => c.ws.send(JSON.stringify(m));
const yo = (c) => c.e.naves.find((s) => s.id === c.e.yo) || {};
const deOtro = (obs, c) => obs.e.naves.find((s) => s.id === c.e.yo) || {};
const cierra = (c) => new Promise((r) => { c.ws.on('close', r); c.ws.close(); setTimeout(r, 1500); });

(async () => {
    // La ciudad del planeta del inicio, como en carga_cliente_real.js.
    const planeta = Object.assign({}, MUNDO.PRINCIPAL);
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    const ci = Cities.generateCities(planeta)[0];
    const sobre = (alto) => {
        const r = ci.deckRadius + alto;
        return { x: C[0] + ci.nx * r, y: C[1] + ci.ny * r, z: C[2] + ci.nz * r };
    };

    // Crear las tres cuentas y dejarlas a 45, 67 y 89 m sobre el pozo (se puede pedir aterrizar desde 100), como si llegasen juntas.
    arranca();
    await listo(PUERTO);
    const tokens = [];
    for (const n of PILOTOS) { const c = await conecta(n); tokens.push(c.e.token); await cierra(c); }
    await mata();
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    tokens.forEach((t, i) => Object.assign(pj.jugadores[t], Object.assign({ systemId: MUNDO.INICIO, rotY: 0, rotX: 0 }, sobre(45 + 22 * i))));
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    arranca();
    await listo(PUERTO);
    const P = [];
    for (const n of PILOTOS) P.push(await conecta(n));
    const [A, B, Cc] = P;

    // Vigilancia continua desde el cliente de A (ve a las tres): nunca dos en la boca, nunca dos visibles juntas.
    const BOCA = ['espera', 'baja', 'sube'];
    let maxBoca = 0, juntas = 0, muestras = 0;
    const vigila = setInterval(() => {
        const ns = P.map((c) => deOtro(A, c)).filter((s) => s.id);
        muestras++;
        maxBoca = Math.max(maxBoca, ns.filter((s) => s.isLanded && BOCA.includes(s.hangarFase)).length);
        // Visibles sobre la cubierta (posadas, no guardadas, en la boca) y a menos de 30 m una de otra.
        const arriba = ns.filter((s) => s.isLanded && !s.guardada && (s.hangarFase === 'espera'));
        for (let i = 0; i < arriba.length; i++) {
            for (let j = i + 1; j < arriba.length; j++) {
                if (Math.hypot(arriba[i].x - arriba[j].x, arriba[i].y - arriba[j].y, arriba[i].z - arriba[j].z) < 30) juntas++;
            }
        }
    }, 100);

    console.log('--- Llegan las tres a la vez y piden aterrizar ---');
    for (const c of P) manda(c, { type: 'c_land' });
    await hasta(() => B.e.denegado && Cc.e.denegado, 4000);
    comprueba('A tiene turno; B y C, en cola, con su puesto', !A.e.denegado && B.e.denegado && Cc.e.denegado
        && B.e.denegado.puesto >= 2 && Cc.e.denegado.puesto >= 2 && B.e.denegado.puesto !== Cc.e.denegado.puesto,
        JSON.stringify([B.e.denegado, Cc.e.denegado].map((d) => d && d.puesto)));
    const posadas = await hasta(() => P.every((c) => yo(c).isLanded), 90000);
    comprueba('las tres acaban posadas en la plataforma, cada una en su turno, sin volver a pedirlo', posadas,
        P.map((c) => `${c.nombre}:${yo(c).isLanded ? yo(c).hangarFase : 'volando'}`).join(' '));
    comprueba('en la ciudad (no en la pista)', P.every((c) => yo(c).landedCityId === ci.id), P.map((c) => yo(c).landedCityId).join(','));
    const guardadas = await hasta(() => P.every((c) => yo(c).guardada), 30000);
    comprueba('las tres quedan guardadas en el almacen', guardadas);
    comprueba('nunca dos naves a la vez en la boca del pozo', maxBoca === 1, `max ${maxBoca} en ${muestras} muestras`);
    comprueba('nunca dos naves visibles en el mismo sitio de la cubierta', juntas === 0, `${juntas}`);

    console.log('--- Las tres piden la nave a la vez ---');
    for (const c of P) { c.e.hangar = []; manda(c, { type: 'c_hangar_pedir' }); }
    await hasta(() => P.every((c) => c.e.hangar.length), 4000);
    comprueba('el terminal dice que si a las tres', P.every((c) => c.e.hangar[0] && c.e.hangar[0].ok),
        JSON.stringify(P.map((c) => c.e.hangar[0])));
    const fuera = await hasta(() => P.every((c) => yo(c).hangarFase === 'plataforma' && !yo(c).guardada), 20000);
    comprueba('y las tres esperan a su piloto en la bahia', fuera, P.map((c) => yo(c).hangarFase).join(','));

    console.log('--- Despega una; las otras no estorban ---');
    manda(A, { type: 'c_engines', on: true });
    await espera(5600);
    manda(A, { type: 'c_motores_listos' });
    A.e.hangar = [];
    manda(A, { type: 'c_takeoff' });
    const sube = await hasta(() => yo(A).hangarFase === 'sube', 3000);
    comprueba('A sube por la boca del hangar', sube, yo(A).hangarFase);
    manda(B, { type: 'c_engines', on: true });
    await espera(5600);
    manda(B, { type: 'c_motores_listos' });
    B.e.hangar = [];
    manda(B, { type: 'c_takeoff' });
    await hasta(() => B.e.hangar.length || yo(B).hangarFase === 'sube', 3000);
    const bEspera = B.e.hangar.find((m) => m.motivo === 'boca_ocupada');
    comprueba('B, que despega justo detras, espera unos segundos a que A despeje la boca', !!bEspera || !yo(A).isLanded,
        JSON.stringify(B.e.hangar));
    const aFuera = await hasta(() => !yo(A).isLanded, 10000);
    comprueba('A sale del hangar', aFuera);
    await espera(7000);
    B.e.hangar = [];
    manda(B, { type: 'c_takeoff' });
    const bSube = await hasta(() => yo(B).hangarFase === 'sube' || !yo(B).isLanded, 4000);
    comprueba('despejada la boca, B sube', bSube, `${yo(B).hangarFase} ${JSON.stringify(B.e.hangar)}`);

    console.log('--- C se desconecta con la nave esperando en la bahia y vuelve ---');
    await cierra(Cc);
    await espera(1000);
    let C2 = await conecta('Hangar_Tres');
    await hasta(() => yo(C2).guardada, 4000);
    comprueba('vuelve con la nave guardada en el almacen de la misma ciudad', yo(C2).guardada && yo(C2).landedCityId === ci.id,
        `guardada=${yo(C2).guardada} ciudad=${yo(C2).landedCityId}`);
    C2.e.hangar = [];
    manda(C2, { type: 'c_hangar_pedir' });
    await hasta(() => C2.e.hangar.length, 3000);
    comprueba('y la pide en el terminal sin problema', C2.e.hangar[0] && C2.e.hangar[0].ok, JSON.stringify(C2.e.hangar[0]));
    await hasta(() => yo(C2).hangarFase === 'plataforma', 20000);
    await cierra(C2);

    console.log('--- Se reinicia el servidor ---');
    await espera(6000);   // lo guardado va al disco cada 5 s
    clearInterval(vigila);
    for (const c of [A, B]) await cierra(c);
    await mata();
    const disco = JSON.parse(fs.readFileSync(path.join(DATOS, 'hangares.json'), 'utf8'));
    comprueba('hangares.json guarda la nave de C a su nombre', disco.guardadas[tokens[2]] === ci.id, JSON.stringify(disco));
    arranca();
    await listo(PUERTO);
    C2 = await conecta('Hangar_Tres');
    await hasta(() => yo(C2).guardada, 4000);
    comprueba('tras el reinicio, C sigue teniendo su nave en el almacen', yo(C2).guardada && yo(C2).landedCityId === ci.id);
    C2.e.hangar = [];
    manda(C2, { type: 'c_hangar_pedir' });
    await hasta(() => C2.e.hangar.length, 3000);
    comprueba('y la saca', C2.e.hangar[0] && C2.e.hangar[0].ok, JSON.stringify(C2.e.hangar[0]));
    await cierra(C2);
    await acaba();
})().catch(async (err) => { console.error(err); fallos++; await acaba(); });
