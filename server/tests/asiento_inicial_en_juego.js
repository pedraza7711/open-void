// LA BUTACA DE PASAJE DE SERIE: todo piloto entra con una en el inventario de decoracion (una vez).
//
//     node server/tests/asiento_inicial_en_juego.js
//
// Servidor real con datos temporales: un piloto nuevo entra, tiene 1 ps_butaca; sale y vuelve a
// entrar, y sigue con 1 (no se regala dos veces).
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const M = require('./_mundo');

const PUERTO = 8139;
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_asiento_inicial_'));
let fallos = 0;
const comprueba = (n, ok, d = '') => { if (!ok) fallos++; console.log(`  ${ok ? 'OK ' : 'MAL'}  ${n}${d ? '   ' + d : ''}`); };
let servidor = null;
const arranca = () => { servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }), cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'] }); };
const mata = () => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill();
});
const entra = () => new Promise((resolve) => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoButaca', password: 'BancoButaca123' })));
    ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') setTimeout(() => { ws.close(); resolve(m.token); }, 1500); });
});
const butacas = (t) => ((JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8')).jugadores[t] || {}).decoInv || {}).ps_butaca || 0;

(async () => {
    arranca();
    await M.listo(PUERTO);
    const t = await entra();
    await entra();
    await mata();
    comprueba('el piloto nuevo tiene una butaca de pasaje', butacas(t) === 1, `${butacas(t)} butacas`);
    arranca();
    await M.listo(PUERTO);
    await entra();
    await mata();
    comprueba('y al volver a entrar no se le regala otra', butacas(t) === 1, `${butacas(t)} butacas`);
    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log('');
    console.log(fallos ? `${fallos} FALLOS` : 'TODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
