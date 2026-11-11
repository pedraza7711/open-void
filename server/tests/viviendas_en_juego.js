/**
 * VIVIENDAS CONTRA UN SERVIDOR DE VERDAD
 *
 *     node server/tests/viviendas_en_juego.js
 *
 * Levanta un servidor propio, con su carpeta de datos propia, y
 * comprueba tres cosas que el banco de unidad no puede ver:
 *
 *   1. Que reclamar sin estar a pie o sin estar posado se rechaza. El
 *      servidor no se fia de la intencion del cliente, igual que no se
 *      fia de que diga estar posado para venderle mineral.
 *   2. Que una casa que ya existe en disco llega a los clientes en el
 *      s_init, que su dueño la reconoce como suya y un extraño no, y
 *      que el token del dueño NO VIAJA. Ese token es la credencial de
 *      la cuenta: si se colara en el mensaje que reciben los demas,
 *      cualquiera podria entrar como el.
 *   3. Que la casa sobrevive a un reinicio del servidor.
 *
 * Lo que NO se prueba aqui es la compra completa por la red, porque
 * exige tener la nave POSADA en la superficie y aterrizar de verdad es
 * una maniobra de vuelo atmosferico que ningun banco de este proyecto
 * simula -la misma limitacion que ya documenta
 * piloto_a_pie_en_juego.js-. Esa parte la cubre tests/viviendas.js
 * llamando al modulo directamente.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_casa_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO) }),
        cwd: RAIZ,
        stdio: ['ignore', 'pipe', 'pipe'],
    });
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

// Conecta y devuelve todo lo que hace falta mirar, incluidos los
// mensajes EN CRUDO: para comprobar que un token no viaja no vale
// mirar el objeto ya interpretado, hay que mirar el texto.
function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { yo: '', token: '', crudos: [], planetCities: null, listas: 0, resultados: [] };
        ws.on('open', () => ws.send(JSON.stringify(
            token ? { type: 'c_auth', name: nombre, password: 'BancoCasa123', token }
                  : { type: 'c_auth', name: nombre, password: 'BancoCasa123' })));
        ws.on('message', (bruto) => {
            const texto = bruto.toString();
            let m;
            try { m = JSON.parse(texto); } catch (e) { return; }
            if (m.type === 's_init') { est.yo = m.playerId; est.planetCities = m.planetCities; est.crudos.push(texto); }
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_housing_list') { est.planetCities = m.planetCities; est.listas++; est.crudos.push(texto); }
            if (m.type === 's_housing_result' || m.type === 's_housing_preview') est.resultados.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1200);
    });
}

function casasDe(est) {
    const out = [];
    for (const pid of Object.keys(est.planetCities || {})) {
        for (const c of (est.planetCities[pid].houses || [])) out.push(c);
    }
    return out;
}

async function main() {
    arranca();
    await listo(PUERTO);

    console.log('--- Reclamar sin estar a pie ---');
    const a = await conecta('DueñoCasa');
    comprueba('el jugador entra y recibe token', !!a.est.token);

    a.ws.send(JSON.stringify({ type: 'c_housing_preview' }));
    await espera(700);
    const pv = a.est.resultados.find((m) => m.type === 's_housing_preview');
    comprueba('la previsualizacion contesta', !!pv);
    comprueba('y dice que no se puede, por no estar a pie',
        pv && pv.ok === false && pv.motivo === 'no_estas_a_pie', pv && pv.motivo);
    comprueba('y aun asi informa del precio', pv && pv.coste > 0, pv && String(pv.coste));

    a.ws.send(JSON.stringify({ type: 'c_claim_housing' }));
    await espera(700);
    const rr = a.est.resultados.find((m) => m.type === 's_housing_result');
    comprueba('reclamar sin estar a pie se rechaza',
        rr && rr.ok === false && rr.motivo === 'no_estas_a_pie', rr && rr.motivo);
    comprueba('y no se cobro nada', rr && rr.credits >= 0);

    const tokenDueño = a.est.token;
    a.ws.close();
    await espera(300);

    // --- Se siembra una casa en disco, como si ya se hubiera comprado ---
    console.log('');
    console.log('--- Una casa que ya existe en disco ---');
    await mata();

    // Una parcela de verdad en el planeta del sistema de inicio (_mundo.js).
    const MUNDO = require('./_mundo');
    const PARCELA = MUNDO.parcela();
    const casa = {
        id: 'casa_' + MUNDO.PRINCIPAL.id + '_0_banco',
        ownerToken: tokenDueño,
        ownerName: 'DueñoCasa',
        systemId: MUNDO.INICIO,
        planetId: MUNDO.PRINCIPAL.id,
        nx: PARCELA.nx, ny: PARCELA.ny, nz: PARCELA.nz,
        platformRadius: PARCELA.platformRadius,
        deckRadius: PARCELA.deckRadius,
        // Ya medida sobre el terreno de ahora: sin esto el servidor la reasienta
        // al arrancar (viviendas.reasienta) y la cota que se compara es otra.
        terreno: require('../planet_terrain.js').TERRAIN_VERSION,
        asiento: require('../viviendas.js').ASIENTO,
        talud: 12,
        baseRadius: PARCELA.baseRadius,
        seed: 12.5,
        nivel: 1,
        createdAt: Date.now(),
    };
    fs.writeFileSync(path.join(process.env.NAVES_DATA, 'viviendas.json'),
        JSON.stringify({ version: 1, casas: [casa] }, null, 1));

    arranca();
    await listo(PUERTO);

    const b = await conecta('DueñoCasa', tokenDueño);
    const suyas = casasDe(b.est);
    comprueba('la casa llega al cliente', suyas.length === 1,
        `recibidas ${suyas.length}`);
    comprueba('el dueño la reconoce como suya', suyas[0] && suyas[0].mio === true);
    comprueba('llega con el nombre del dueño',
        suyas[0] && suyas[0].ownerName === 'DueñoCasa', suyas[0] && suyas[0].ownerName);
    comprueba('y con la cota de su cubierta',
        suyas[0] && Math.abs(suyas[0].deckRadius - casa.deckRadius) < 0.01);

    // El cliente solo ve las casas de su sistema: la previsualizacion le dice si tiene una en
    // cualquier sitio, para ofrecer «Mudar» y no «Reclamar».
    b.ws.send(JSON.stringify({ type: 'c_housing_preview' }));
    await espera(700);
    const pvb = b.est.resultados.find((m) => m.type === 's_housing_preview');
    comprueba('la previsualizacion dice que ya tiene casa', pvb && pvb.tieneCasa === true);
    comprueba('y dónde está (el planeta del inicio)', pvb && (pvb.casaDonde || '').includes(MUNDO.PRINCIPAL.name.replace(/^\S+\s/, '').split(' (')[0]), pvb && pvb.casaDonde);

    // LO IMPORTANTE: el token no puede aparecer en NINGUN mensaje.
    const hayToken = b.est.crudos.some((t) => t.indexOf(tokenDueño) !== -1
        && t.indexOf('s_auth_success') === -1);
    comprueba('el token del dueño NO viaja en los mensajes de vivienda', !hayToken);

    console.log('');
    console.log('--- Un extraño ve la casa, pero no como suya ---');
    const c = await conecta('Vecino' + Date.now());
    const vistas = casasDe(c.est);
    comprueba('el extraño tambien ve la casa', vistas.length === 1);
    comprueba('pero no le pertenece', vistas[0] && vistas[0].mio === false);
    const filtrado = c.est.crudos.some((t) => t.indexOf(tokenDueño) !== -1);
    comprueba('y el token del dueño tampoco le llega a el', !filtrado);

    console.log('');
    console.log('--- Sobrevive a un reinicio ---');
    b.ws.close();
    c.ws.close();
    await espera(300);
    await mata();
    arranca();
    await listo(PUERTO);

    const d = await conecta('DueñoCasa', tokenDueño);
    const tras = casasDe(d.est);
    comprueba('la casa sigue ahi tras reiniciar', tras.length === 1);
    comprueba('y sigue siendo del mismo dueño', tras[0] && tras[0].mio === true);
    d.ws.close();

    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => { console.log('ERROR: ' + e.message); acaba(1); });
