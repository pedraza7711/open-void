/**
 * LEVANTAR LA CASA A MANO CONTRA UN SERVIDOR DE VERDAD
 *
 *     node server/tests/vivienda_obra_en_juego.js
 *
 * Servidor propio con su carpeta de datos y una parcela vacia (estilo
 * obra) con material en el almacen. Por la red y con dos clientes:
 *
 *   1. Llega el catalogo de piezas al conectar.
 *   2. El dueño pone un suelo y una pared; se le contesta, se avisa a todo
 *      el sistema y el almacen baja.
 *   3. Un rechazo (ranura ocupada, sin apoyo) no avisa a nadie.
 *   4. El otro piloto, sin llave, no puede; con llave construye pagando
 *      con su bodega, y no puede quitar.
 *   5. Lo construido sobrevive a un reinicio y llega a quien entra.
 *
 * Como decoracion_en_juego.js, con NAVES_DECO_SIN_CERCANIA=1: posarse de
 * verdad no lo simula ningun banco.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8137;
const MUNDO = require('./_mundo');
const { listo } = MUNDO;
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_obra_red_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DECO_SIN_CERCANIA: '1' });
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'] });
    servidor.stdout.on('data', () => {});
    servidor.stderr.on('data', () => {});
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 400); });
        servidor.kill();
        servidor = null;
    });
}
function acaba(codigo) {
    mata().then(() => {
        try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', catalogo: null, casas: [], cambios: [], resultados: [], llaves: [], ship: null };
        ws.on('open', () => ws.send(JSON.stringify(
            token ? { type: 'c_auth', name: nombre, password: 'BancoObra123', token }
                : { type: 'c_auth', name: nombre, password: 'BancoObra123' })));
        ws.on('message', (bruto) => {
            let m;
            try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_obra_catalog') est.catalogo = m;
            if (m.type === 's_init' || m.type === 's_housing_list') {
                est.casas = [];
                for (const pid of Object.keys(m.planetCities || {})) est.casas.push(...(m.planetCities[pid].houses || []));
            }
            if (m.type === 's_obra_cambio') est.cambios.push(m);
            if (m.type === 's_obra_result') est.resultados.push(m);
            if (m.type === 's_obra_llaves') est.llaves.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1200);
    });
}

async function pide(cli, msg, lista = 'resultados') {
    const antes = cli.est[lista].length;
    cli.ws.send(JSON.stringify(msg));
    for (let i = 0; i < 40; i++) {
        await espera(50);
        if (cli.est[lista].length > antes) return cli.est[lista][cli.est[lista].length - 1];
    }
    return null;
}

const casaObra = (tok) => {
    const p = MUNDO.parcela(MUNDO.PRINCIPAL, 0);
    return {
        id: 'casa_obra', ownerToken: tok, ownerName: 'Obrero', systemId: MUNDO.INICIO, planetId: MUNDO.PRINCIPAL.id,
        nx: p.nx, ny: p.ny, nz: p.nz, platformRadius: p.platformRadius, talud: p.talud,
        deckRadius: p.deckRadius, baseRadius: p.baseRadius, seed: 1, nivel: 1, estilo: 'obra',
        objetos: [], piezas: [], llaves: [], almacen: { Feldespato: 200 }, createdAt: Date.now(),
    };
};

async function main() {
    arranca();
    await listo(PUERTO);
    let a = await conecta('Obrero');
    let b = await conecta('Vecino');
    const tokA = a.est.token, tokB = b.est.token;
    a.ws.close(); b.ws.close();
    await espera(300);
    await mata();
    fs.writeFileSync(path.join(process.env.NAVES_DATA, 'viviendas.json'), JSON.stringify({ version: 1, casas: [casaObra(tokA)] }));

    console.log('--- El dueño construye ---');
    arranca();
    await listo(PUERTO);
    a = await conecta('Obrero', tokA);
    b = await conecta('Vecino', tokB);
    comprueba('llega el catalogo de piezas', a.est.catalogo && a.est.catalogo.piezas.length >= 10 && a.est.catalogo.celda === 3);
    const pl = MUNDO.PRINCIPAL.id;
    let r = await pide(a, { type: 'c_obra_poner', tipo: 'suelo', acabado: 'piedra', i: 3, j: 2, p: 0 });
    comprueba('pone un suelo', r && r.ok, r && r.motivo);
    comprueba('el almacen baja', r && r.almacen && r.almacen.Feldespato === 194, r && JSON.stringify(r.almacen));
    r = await pide(a, { type: 'c_obra_poner', tipo: 'pared', acabado: 'piedra', i: 3, j: 2, p: 0, lado: 'x' });
    comprueba('pone una pared', r && r.ok, r && r.motivo);
    await espera(300);
    comprueba('el otro piloto ve las dos piezas', b.est.cambios.filter((c) => c.op === 'poner').length === 2);
    comprueba('el aviso dice la casa y la ranura', b.est.cambios[1] && b.est.cambios[1].casaId === 'casa_obra'
        && b.est.cambios[1].pieza.r === 'bx' && b.est.cambios[1].pieza.i === 3);

    r = await pide(a, { type: 'c_obra_rejilla', giro: 0.5 });
    comprueba('el dueño gira la rejilla', r && r.ok && r.op === 'rejilla' && Math.abs(r.rejilla - 0.5) < 1e-3, r && (r.motivo || r.rejilla));
    await espera(300);
    comprueba('el otro piloto se entera del giro', b.est.cambios.some((c) => c.op === 'rejilla' && Math.abs(c.rejilla - 0.5) < 1e-3));
    r = await pide(b, { type: 'c_obra_rejilla', giro: 1 });
    comprueba('el otro no gira la mia (no tiene casa)', r && !r.ok, r && r.motivo);

    const n = b.est.cambios.length;
    r = await pide(a, { type: 'c_obra_poner', tipo: 'suelo', i: 3, j: 2, p: 0 });
    comprueba('ranura ocupada se rechaza', r && !r.ok && r.motivo === 'ocupado', r && r.motivo);
    r = await pide(a, { type: 'c_obra_poner', tipo: 'suelo', i: -3, j: 2, p: 1 });
    comprueba('un suelo en el aire se rechaza', r && !r.ok && r.motivo === 'sin_apoyo', r && r.motivo);
    r = await pide(a, { type: 'c_obra_poner', tipo: 'suelo', i: 'x', j: {}, p: 'q' });
    comprueba('lo mal formado no tumba nada', r && !r.ok, r && r.motivo);
    await espera(200);
    comprueba('los rechazos no se avisan', b.est.cambios.length === n);

    console.log('');
    console.log('--- Invitado con llave ---');
    r = await pide(b, { type: 'c_obra_poner', casaId: 'casa_obra', planetId: pl, tipo: 'suelo', i: 4, j: 2, p: 0 });
    comprueba('sin llave no', r && !r.ok && r.motivo === 'sin_llave', r && r.motivo);
    r = await pide(a, { type: 'c_obra_llave', nombre: 'vecino' }, 'llaves');
    comprueba('el dueño le da llave por su nombre', r && r.ok && r.dadas === 1 && r.llaves[0] === 'Vecino', r && (r.motivo || JSON.stringify(r.llaves)));
    r = await pide(b, { type: 'c_obra_poner', casaId: 'casa_obra', planetId: pl, tipo: 'suelo', i: 4, j: 2, p: 0 });
    comprueba('con llave pero sin material en la bodega no', r && !r.ok && r.motivo === 'faltan_materiales' && r.de === 'bodega', r && r.motivo);
    r = await pide(b, { type: 'c_obra_quitar', casaId: 'casa_obra', planetId: pl, id: 'o1' });
    comprueba('el invitado no quita', r && !r.ok && r.motivo === 'no_es_tuya', r && r.motivo);
    r = await pide(a, { type: 'c_obra_llave', nombre: 'Vecino', quitar: true }, 'llaves');
    comprueba('se le quita la llave', r && r.ok && r.llaves.length === 0, r && r.motivo);
    r = await pide(a, { type: 'c_obra_llave', nombre: 'nadie_conectado' }, 'llaves');
    comprueba('a quien no esta conectado no', r && !r.ok && r.motivo === 'no_conectado', r && r.motivo);

    a.ws.close(); b.ws.close();
    await espera(300);
    await mata();

    console.log('');
    console.log('--- Tras reiniciar ---');
    arranca();
    await listo(PUERTO);
    b = await conecta('Vecino', tokB);
    const casa = b.est.casas.find((c) => c.id === 'casa_obra');
    comprueba('la casa llega con sus dos piezas', casa && casa.piezas && casa.piezas.length === 2, casa ? String((casa.piezas || []).length) : 'sin casa');
    comprueba('sin lotes ni tokens', casa && !JSON.stringify(casa).includes(tokA) && !JSON.stringify(casa).includes('"mat"'));
    comprueba('el estilo es obra', casa && casa.estilo === 'obra');
    comprueba('y conserva el giro de la rejilla', casa && Math.abs((casa.rejilla || 0) - 0.5) < 1e-3, casa && String(casa.rejilla));
    b.ws.close();
    acaba(fallos ? 1 : 0);
}

main().catch((e) => { console.error(e); fallos++; acaba(1); });
