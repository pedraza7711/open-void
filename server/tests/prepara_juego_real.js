// Prepara un servidor de pruebas (puerto 8090) para probar la decoracion a mano
// con el cliente real: cuenta "Decorador" / "BancoDeco123", casa sembrada y
// nave posada a 15 m de ella.
const { spawn } = require('child_process');
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const path = require('path'); const fs = require('fs'); const WebSocket = require('ws');
const RAIZ = path.join(__dirname, '..');
const DATOS = process.env.NAVES_DATA || path.join(require('os').tmpdir(), 'naves_juego_real');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
fs.mkdirSync(DATOS, { recursive: true });
const env = () => Object.assign({}, process.env, { PORT: '8090', NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' });
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
function arranca(salida) { return spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env: env(), cwd: RAIZ, stdio: ['ignore', salida, salida] }); }
(async () => {
    let s = arranca('ignore'); await listo(8090);
    const token = await new Promise((res) => { const ws = new WebSocket('ws://127.0.0.1:8090');
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'Decorador', password: 'BancoDeco123' })));
        ws.on('message', (b) => { const m = JSON.parse(b); if (m.type === 's_auth_success') { ws.close(); res(m.token); } }); });
    s.kill(); await espera(800);
    // Un poco de mineral en la bodega para probar el almacen.
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    pj.jugadores[token].cargoHold = { Feldespato: 12, Corindón: 5, 'Agua Pesada': 0, Piroxeno: 0 };
    pj.jugadores[token].credits = 2000;   // para probar la tienda de decoracion
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [{
        id: 'casa_real', ownerToken: token, ownerName: 'Decorador', ...parcelaCasa(0),
        
        seed: 1, nivel: 1, seqDeco: 1, createdAt: Date.now(), objetos: [] }] }));
    console.log('listo: datos en ' + DATOS);
})();
