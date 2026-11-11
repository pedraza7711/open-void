/**
 * LA RULETA DE LA CANTINA CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/ruleta_en_juego.js
 *
 * Servidor propio (NAVES_TEST_POSADO, rondas de 6 s). Ludo y Fausta entran en la cantina; Tito no.
 *   - fuera de la cantina no se juega;
 *   - Ludo pone un pleno, un caballo, rojo y los vecinos del cero; una apuesta que no vale y una por
 *     encima del tope se rechazan; Fausta ve las fichas de Ludo en la mesa;
 *   - Ludo retira y vuelve a poner; tras el «no va más» no se puede apostar;
 *   - al acabar el giro, a cada uno se le paga exactamente lo que dicen las reglas (ruleta.js) y su
 *     saldo cuadra; el numero va al historial;
 *   - en la ronda siguiente, «repetir» vuelve a poner lo mismo.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const R = require('../ruleta.js');

const PUERTO = 8094;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ruleta_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_RULETA_APUESTAS_S: '6', NAVES_CANTINA_EXHIBICION_S: '0', NAVES_CARRERA_EXHIBICION_S: '0' }),
    cwd: RAIZ, stdio: ['ignore', process.env.VER ? 'inherit' : 'ignore', 'inherit'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, yo: '', mesa: null, mesas: [], resp: [], res: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoRuleta1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_ruleta') { p.mesa = m; p.mesas.push(m); }
            if (m.type === 's_ruleta_respuesta') p.resp.push(m);
            if (m.type === 's_ruleta_resultado') p.res.push(m);
        });
        const listo = setInterval(() => { if (p.yo) { clearInterval(listo); resolve(p); } }, 100);
    });
}
const manda = (p, m) => { if (p.ws.readyState === 1) p.ws.send(JSON.stringify(m)); };
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(50);
    }
    return cond();
}
async function pide(p, m) {
    const n = p.resp.length;
    manda(p, m);
    await hasta(() => p.resp.length > n, 3000);
    return p.resp[p.resp.length - 1] || {};
}

(async () => {
    let s = arranca();
    for (let i = 0; i < 120 && !fs.existsSync(path.join(DATOS, 'circuitos.json')); i++) await espera(500);
    for (const n of ['Ludo', 'Fausta', 'Tito']) { const p = await piloto(n); p.ws.close(); }
    await espera(800);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    for (const j of Object.values(pj.jugadores)) j.credits = 10000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca();
    await listo(PUERTO);
    try {
        const ludo = await piloto('Ludo');
        const fausta = await piloto('Fausta');
        const tito = await piloto('Tito');
        await espera(500);
        const r0 = await pide(tito, { type: 'c_ruleta_apuesta', tipo: 'pleno', numeros: [7], cantidad: 100 });
        comprueba('fuera de la cantina no se juega', r0.ok === false && r0.motivo === 'fuera', r0.motivo);
        manda(ludo, { type: 'c_cantina_entra' });
        manda(fausta, { type: 'c_cantina_entra' });
        // Se espera al principio de una ronda de apuestas, con tiempo por delante.
        const ok = await hasta(() => ludo.mesa && ludo.mesa.fase === 'apuestas' && ludo.mesa.quedan > 4000, 30000);
        comprueba('la mesa abre las apuestas con gente en la cantina', ok, ludo.mesa ? `ronda ${ludo.mesa.ronda}` : '');
        const ronda = ludo.mesa.ronda;
        const apuestas = [
            { type: 'c_ruleta_apuesta', tipo: 'pleno', numeros: [17], cantidad: 100 },
            { type: 'c_ruleta_apuesta', tipo: 'caballo', numeros: [0, 3], cantidad: 50 },
            { type: 'c_ruleta_apuesta', tipo: 'rojo', numeros: [], cantidad: 200 },
            { type: 'c_ruleta_apuesta', anunciada: 'vecinos', cantidad: 10 },
        ];
        let bien = 0;
        for (const a of apuestas) if ((await pide(ludo, a)).ok) bien++;
        comprueba('Ludo pone pleno, caballo, rojo y vecinos del cero', bien === 4, `${bien}/4, saldo ${ludo.resp[ludo.resp.length - 1].credits}`);
        const mala = await pide(ludo, { type: 'c_ruleta_apuesta', tipo: 'caballo', numeros: [3, 4], cantidad: 50 });
        comprueba('un caballo que no existe no vale', mala.ok === false && mala.motivo === 'no_vale');
        const tope = await pide(ludo, { type: 'c_ruleta_apuesta', tipo: 'pleno', numeros: [17], cantidad: 950 });
        comprueba('pasarse del tope de la casilla no vale', tope.ok === false && tope.motivo === 'tope_casilla');
        const poca = await pide(ludo, { type: 'c_ruleta_apuesta', tipo: 'pleno', numeros: [8], cantidad: 3 });
        comprueba('una ficha por debajo del minimo no vale', poca.ok === false && poca.motivo === 'poco');
        await hasta(() => fausta.mesa && fausta.mesa.apuestas.some((a) => a.nombre === 'Ludo' && a.clave === 'pleno:17'), 3000);
        comprueba('Fausta ve las fichas de Ludo en la mesa', fausta.mesa.apuestas.some((a) => a.nombre === 'Ludo' && !a.mia && a.clave === 'pleno:17'));
        const ret = await pide(ludo, { type: 'c_ruleta_retira' });
        comprueba('Ludo retira sus fichas y recupera lo puesto', ret.ok && ret.credits === 10000, `saldo ${ret.credits}`);
        bien = 0;
        for (const a of apuestas) if ((await pide(ludo, a)).ok) bien++;
        await pide(fausta, { type: 'c_ruleta_apuesta', tipo: 'docena', numeros: [2], cantidad: 300 });
        await pide(fausta, { type: 'c_ruleta_apuesta', tipo: 'impar', numeros: [], cantidad: 100 });
        const puestoLudo = 100 + 50 + 200 + 90;
        comprueba('y las vuelve a poner', bien === 4 && ludo.resp[ludo.resp.length - 1].credits === 10000 - puestoLudo);
        await hasta(() => ludo.mesa.fase === 'girando', 15000);
        const n = ludo.mesa.numero;
        comprueba('no va más: la bola gira hacia un numero', ludo.mesa.fase === 'girando' && n >= 0 && n <= 36, `sale el ${n} (${R.color(n)})`);
        const tarde = await pide(fausta, { type: 'c_ruleta_apuesta', tipo: 'pleno', numeros: [n], cantidad: 100 });
        comprueba('con la bola girando no se apuesta', tarde.ok === false && tarde.motivo === 'cerrada');
        await hasta(() => ludo.res.length && fausta.res.length, 15000);
        // Lo que dicen las reglas.
        const calcula = (lista) => lista.reduce((s, a) => s + R.devuelve(a, n), 0);
        const deLudo = [Object.assign(R.valida('pleno', [17]), { cantidad: 100 }), Object.assign(R.valida('caballo', [0, 3]), { cantidad: 50 }),
            Object.assign(R.valida('rojo', []), { cantidad: 200 }), ...R.anunciada('vecinos', 10)];
        const deFausta = [Object.assign(R.valida('docena', [2]), { cantidad: 300 }), Object.assign(R.valida('impar', []), { cantidad: 100 })];
        const rl = ludo.res[0];
        const rf = fausta.res[0];
        comprueba('a Ludo se le paga lo que dicen las reglas', rl.numero === n && rl.vuelve === calcula(deLudo) && rl.credits === 10000 - puestoLudo + rl.vuelve,
            `apostó ${rl.apostado}, vuelve ${rl.vuelve}, saldo ${rl.credits}`);
        comprueba('a Fausta tambien', rf.vuelve === calcula(deFausta) && rf.credits === 10000 - 400 + rf.vuelve, `vuelve ${rf.vuelve}, saldo ${rf.credits}`);
        await hasta(() => ludo.mesa.fase === 'apuestas' && ludo.mesa.ronda > ronda, 12000);
        comprueba('el numero queda en el historial y empieza otra ronda', ludo.mesa.historial[0] === n && ludo.mesa.apuestas.length === 0,
            `historial ${ludo.mesa.historial.join(',')}`);
        const rep = await pide(ludo, { type: 'c_ruleta_repite' });
        comprueba('repetir pone otra vez lo de la ronda anterior', rep.ok && rep.puesto === puestoLudo, `${rep.puesto}`);
        // Ludo se va; Fausta sigue: la mesa sigue girando (Ludo cobra aunque se haya ido de la cantina).
        manda(ludo, { type: 'c_cantina_sale' });
        const r2 = await hasta(() => ludo.res.length >= 2, 25000);
        comprueba('quien se va de la cantina con fichas en la mesa cobra igual', r2, r2 ? `vuelve ${ludo.res[1].vuelve}` : '');
    } catch (e) {
        fallos++;
        console.log('  MAL  excepcion: ' + (e.stack || e.message));
    }
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* nada */ }
    console.log(fallos ? `\n${fallos} fallo(s)` : '\nTodo bien');
    process.exit(fallos ? 1 : 0);
})();
