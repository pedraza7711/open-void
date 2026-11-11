/**
 * VUELCA UN CIRCUITO DE CARRERAS PARA LOS BANCOS DEL CLIENTE
 *
 *     node server/tests/vuelca_circuito.js [planeta] [n]
 *
 * Arranca un servidor con datos temporales (nacen los circuitos), toma el
 * circuito n (0) del planeta (el del sistema de inicio) y escribe lo que recibiria el
 * cliente (carreras_mundo.paraCliente) en client/tests/datos/circuito_banco.json,
 * junto con el radio, la semilla y el mar del planeta. Lo usa
 * client/tests/retransmision_fotos.gd (la tele de la cantina sin servidor).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_vuelca_'));
// Cualquier planeta del inicio (planet_G0_0_1, sus lunas...): _mundo.js.
const MUNDO = require('./_mundo');
const pid = process.argv[2] || MUNDO.PRINCIPAL.id;
const PL = MUNDO.planeta(pid);
const PLANETAS = { [pid]: { radius: PL.radius, seed: PL.terrainSeed, mar: PL.seaLevel } };
const n = Number(process.argv[3] || 0);

const s = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: '8097', NAVES_DATA: DATOS }), cwd: RAIZ, stdio: 'ignore',
});
const vigila = setInterval(() => {
    if (!fs.existsSync(path.join(DATOS, 'circuitos.json'))) return;
    clearInterval(vigila);
    s.kill();
    setTimeout(() => {
        process.env.NAVES_DATA = DATOS;
        const circ = JSON.parse(fs.readFileSync(path.join(DATOS, 'circuitos.json'), 'utf8'));
        const c = circ.planetas[pid].circuitos[n];
        const CM = require('../carreras_mundo.js');
        const sale = Object.assign({ planeta: Object.assign({ id: pid }, PLANETAS[pid]) }, { circuito: CM.paraCliente(c) });
        const destino = path.join(RAIZ, '..', 'client', 'tests', 'datos');
        fs.mkdirSync(destino, { recursive: true });
        fs.writeFileSync(path.join(destino, 'circuito_banco.json'), JSON.stringify(sale));
        console.log(`${c.nombre} (${pid}, kit ${c.kit}) -> client/tests/datos/circuito_banco.json`);
        try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* nada */ }
    }, 600);
}, 1000);
