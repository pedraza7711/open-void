/**
 * LAS TRAGAPERRAS DE LA CANTINA CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/tragaperras_en_juego.js
 *
 * Servidor propio (NAVES_TEST_POSADO; bote que sale cada 10.000 CR jugados para verlo caer;
 * NAVES_TEST_TRAGAPERRAS deja elegir las paradas). Ludo y Fausta entran en la cantina; Tito no.
 *   - fuera de la cantina no se juega;
 *   - la tabla de premios llega escalada por el RTP de los ajustes;
 *   - lo que no vale (lineas, por encima del tope, sin creditos, demasiado deprisa, la maquina de otro);
 *   - cada tirada cobra lo que dicen las reglas (tragaperras.js con esas paradas y ese factor) y el
 *     saldo cuadra tirada a tirada; Fausta ve girar la maquina de Ludo;
 *   - tres nebulosas dan 10 tiradas gratis: no cuestan, van con la apuesta con que salieron y pagan doble;
 *   - el bote crece con cada tirada, alguien se lo lleva y vuelve a la semilla; se guarda en disco.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const T = require('../tragaperras.js');

const PUERTO = 8111;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_tragaperras_'));
const CADA = 10000;
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1', NAVES_TEST_TRAGAPERRAS: '1',
        NAVES_TRAGAPERRAS_BOTE_CADA: String(CADA), NAVES_CANTINA_EXHIBICION_S: '0', NAVES_CARRERA_EXHIBICION_S: '0' }),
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
        const p = { ws, nombre, yo: '', info: null, resp: [], res: [], vistas: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoTragaperras1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_tragaperras_info') p.info = m;
            if (m.type === 's_tragaperras_respuesta' || m.type === 's_tragaperras_resultado') p.resp.push(m);
            if (m.type === 's_tragaperras_resultado') p.res.push(m);
            if (m.type === 's_tragaperras_vista') p.vistas.push(m);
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
async function tira(p, m) {
    await espera(760);
    return pide(p, Object.assign({ type: 'c_tragaperras_tira' }, m));
}

(async () => {
    let s = arranca();
    for (let i = 0; i < 120 && !fs.existsSync(path.join(DATOS, 'circuitos.json')); i++) await espera(500);
    for (const n of ['Ludo', 'Fausta', 'Tito']) { const p = await piloto(n); p.ws.close(); }
    await espera(800);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    for (const j of Object.values(pj.jugadores)) j.credits = 100000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca();
    await listo(PUERTO);
    try {
        const ludo = await piloto('Ludo');
        const fausta = await piloto('Fausta');
        const tito = await piloto('Tito');
        await espera(500);
        const r0 = await pide(tito, { type: 'c_tragaperras_tira', maquina: 0, apuesta: 1, lineas: 20 });
        comprueba('fuera de la cantina no se juega', r0.ok === false && r0.motivo === 'fuera', r0.motivo);
        manda(ludo, { type: 'c_cantina_entra' });
        manda(fausta, { type: 'c_cantina_entra' });
        await espera(600);
        manda(ludo, { type: 'c_tragaperras_info', maquina: 1 });
        await hasta(() => ludo.info, 3000);
        const deBote = T.parteBote(0.01, 2000, CADA);
        const factor = T.factor(0.95, deBote);
        const i = ludo.info || {};
        comprueba('la tabla de premios llega escalada por el RTP', i.tabla && Math.abs(i.tabla.estrella[2] - Math.round(1000 * factor * 10) / 10) < 1e-9
            && i.lineas.length === 20 && i.topes.max === 50, i.tabla ? `estrella x5 = ${i.tabla.estrella[2]}, bote ${i.bote}` : '');
        let saldo = 100000;
        const malo = [
            [{ maquina: 1, apuesta: 2, lineas: 7 }, 'no_vale'], [{ maquina: 9, apuesta: 2, lineas: 5 }, 'no_vale'],
            [{ maquina: 1, apuesta: 51, lineas: 5 }, 'tope'], [{ maquina: 1, apuesta: 0, lineas: 5 }, 'no_vale'],
        ];
        let bien = 0;
        for (const [m, mot] of malo) { const r = await tira(ludo, m); if (r.ok === false && r.motivo === mot) bien++; }
        comprueba('lo que no vale se rechaza (lineas, maquina, tope, cero)', bien === malo.length, `${bien}/${malo.length}`);
        // Tiradas de Ludo en la maquina 1, comprobando cada una con las reglas.
        let cuadran = 0;
        let tiradas = 0;
        let bote0 = i.bote;
        let creceBien = true;
        let boteGanado = null;
        for (let k = 0; k < 45; k++) {
            const r = await tira(ludo, { maquina: 1, apuesta: 50, lineas: 20 });
            if (r.type !== 's_tragaperras_resultado') continue;
            tiradas++;
            const e = T.evalua(r.paradas, 50, 20, 1, factor);
            const esperado = saldo - 1000 + e.premio + r.boteGanado;
            if (r.premio === e.premio + r.boteGanado && r.apostado === 1000 && r.credits === esperado
                && JSON.stringify(r.rodillos) === JSON.stringify(e.rodillos) && r.ganadoras.length === e.ganadoras.length) cuadran++;
            saldo = r.credits;
            if (r.boteGanado > 0) {
                if (boteGanado === null) boteGanado = { gana: r.boteGanado, antes: bote0, despues: r.bote };
            } else if (Math.abs(r.bote - Math.floor(bote0 + 10)) > 1) creceBien = false;
            bote0 = r.bote;
            if (r.gratis) break;      // si salen gratis de verdad, se prueban luego
        }
        comprueba('cada tirada cobra lo que dicen las reglas y el saldo cuadra', tiradas > 5 && cuadran === tiradas, `${cuadran}/${tiradas}, saldo ${saldo}`);
        comprueba('el bote crece el 1 % de cada tirada', creceBien);
        comprueba('alguien se lleva el bote y vuelve a la semilla', boteGanado && boteGanado.gana >= 2000 && boteGanado.despues === 2000,
            boteGanado ? JSON.stringify(boteGanado) : 'no salio en ' + tiradas);
        await hasta(() => fausta.vistas.length > 0, 2000);
        comprueba('Fausta ve girar la maquina de Ludo', fausta.vistas.some((v) => v.maquina === 1 && v.nombre === 'Ludo' && v.rodillos.length === 5));
        const oc = await tira(fausta, { maquina: 1, apuesta: 1, lineas: 1 });
        comprueba('la maquina de Ludo esta ocupada para Fausta', oc.ok === false && oc.motivo === 'ocupada');
        manda(ludo, { type: 'c_tragaperras_tira', maquina: 1, apuesta: 1, lineas: 1 });
        const dep = await pide(ludo, { type: 'c_tragaperras_tira', maquina: 1, apuesta: 1, lineas: 1 });
        comprueba('dos tiradas seguidas sin esperar: la segunda no', dep.ok === false && dep.motivo === 'deprisa');
        await hasta(() => ludo.res.length > tiradas, 2000);
        saldo = ludo.res[ludo.res.length - 1].credits;
        // Las gratis: unas paradas con tres nebulosas.
        let p3 = null;
        const lens = T.TIRAS.map((t) => t.length);
        for (let n = 0; n < 300000 && !p3; n++) {
            const p = lens.map((x) => Math.floor(Math.random() * x));
            const e = T.evalua(p, 1, 20);
            if (e.scatter && e.scatter.n === 3) p3 = p;
        }
        const rf = await tira(fausta, { maquina: 3, apuesta: 5, lineas: 10, paradas: p3 });
        const ef = T.evalua(p3, 5, 10, 1, factor);
        comprueba('tres nebulosas: 10 tiradas gratis', rf.gratis && rf.gratis.ganadas === 10 && rf.gratis.quedan === 10 && rf.premio === ef.premio + rf.boteGanado,
            rf.gratis ? JSON.stringify(rf.gratis) : JSON.stringify(rf).slice(0, 200));
        let sf = rf.credits;
        const g1 = await tira(fausta, { maquina: 3, apuesta: 50, lineas: 20 });
        const eg = T.evalua(g1.paradas, 5, 10, T.GRATIS_MULT, factor);
        comprueba('la gratis no cuesta, va con 5 x 10 lineas y paga doble', g1.enGratis && g1.apostado === 0 && g1.apuesta === 5 && g1.lineas === 10
            && g1.premio === eg.premio && g1.credits === sf + eg.premio && g1.gratis.quedan === 9, `premio ${g1.premio}, quedan ${g1.gratis && g1.gratis.quedan}`);
        sf = g1.credits;
        let ultima = g1;
        for (let k = 0; k < 60 && ultima.gratis && ultima.gratis.quedan > 0; k++) ultima = await tira(fausta, { maquina: 3, apuesta: 1, lineas: 1 });
        comprueba('se acaban las gratis', ultima.gratis && ultima.gratis.quedan === 0, `ganado en gratis ${ultima.gratis && ultima.gratis.ganado}`);
        const tras = await tira(fausta, { maquina: 3, apuesta: 1, lineas: 1 });
        comprueba('y la siguiente vuelve a costar', tras.apostado === 1 && !tras.enGratis);
        await espera(2600);
        const guardado = JSON.parse(fs.readFileSync(path.join(DATOS, 'tragaperras.json'), 'utf8'));
        comprueba('el bote se guarda en disco', Object.values(guardado.botes || {}).some((v) => Math.floor(v) === tras.bote), JSON.stringify(guardado));
    } catch (e) {
        fallos++;
        console.log('  MAL  excepcion: ' + (e.stack || e.message));
    }
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* nada */ }
    console.log(fallos ? `\n${fallos} fallo(s)` : '\nTodo bien');
    process.exit(fallos ? 1 : 0);
})();
