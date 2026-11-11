/**
 * LA CANTINA DE LAS CARRERAS CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/cantina_carreras.js
 *
 * Servidor propio (Jita, datos temporales, NAVES_TEST_POSADO para "estar en
 * una ciudad" sin aterrizar). Ludo y Fausta se quedan en el espacio, lejos de
 * cualquier circuito:
 *   - sin entrar en la cantina no se abre nada y apostar da 'lejos';
 *   - Ludo entra (c_cantina_entra): recibe los circuitos del sistema y la casa
 *     abre una carrera aunque no haya nadie en el planeta;
 *   - Ludo apuesta a los dos favoritos y Fausta (fuera) no puede;
 *   - al acabar, Ludo cobra lo que tocaba (cantidad x cuota) y le llega
 *     s_cantina_premio;
 *   - sale de la cantina: no se abre la siguiente.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8099;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cantina_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_CARRERA_INSCRIPCION_S: '10', NAVES_CARRERA_EXHIBICION_S: '0', NAVES_CARRERA_VUELTAS: '1',
        NAVES_CANTINA_EXHIBICION_S: '10', NAVES_CANTINA_INSCRIPCION_S: '8' }),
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
        const p = { ws, nombre, yo: '', carrera: [], cantina: [], premios: [], eventos: [], fin: null, estado: null, credits: 0 };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoCantina1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_carrera') { p.carrera.push(m); if (m.credits !== undefined) p.credits = m.credits; }
            if (m.type === 's_cantina') { p.cantina.push(m); if (m.credits !== undefined) p.credits = m.credits; }
            if (m.type === 's_cantina_premio') p.premios.push(m);
            if (m.type === 's_carrera_evento') p.eventos.push(m);
            if (m.type === 's_carrera_fin') p.fin = m;
            if (m.type === 's_carrera_estado') p.estado = m;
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
const ultima = (p, accion) => p.carrera.filter((m) => m.accion === accion).pop();

(async () => {
    // Primero se crean las cuentas y se les dan creditos (los nuevos empiezan sin nada).
    let s = arranca();
    await listo(PUERTO);
    for (const n of ['Ludo', 'Fausta']) { const p = await piloto(n); p.ws.close(); }
    await espera(1500);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    for (const j of Object.values(pj.jugadores)) j.credits = 5000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca();
    await listo(PUERTO);
    try {
        const ludo = await piloto('Ludo');
        const fausta = await piloto('Fausta');
        await espera(500);

        // Sin nadie en la cantina ni cerca: nada se abre.
        await espera(2500);
        comprueba('sin cantina no se abre ninguna carrera', !ludo.eventos.some((e) => e.tipo === 'abre'));

        manda(ludo, { type: 'c_cantina_entra' });
        await hasta(() => ludo.cantina.length, 3000);
        const ent = ludo.cantina[0] || {};
        comprueba('entra en la cantina', ent.ok === true, ent.motivo || '');
        comprueba('recibe los circuitos del sistema', (ent.circuitos || []).length > 0,
            (ent.circuitos || []).map((c) => `${c.nombre} (${c.planeta})`).join(', '));

        const abre = await hasta(() => ludo.eventos.some((e) => e.tipo === 'abre'), 15000);
        const ev = ludo.eventos.find((e) => e.tipo === 'abre') || {};
        comprueba('la casa abre una carrera para la cantina', abre, ev.texto || '');
        await hasta(() => ludo.estado && ludo.estado.estado === 'inscripcion', 3000);
        const cid = ev.circuitoId;
        const cuotas = ev.cuotas || {};
        const orden = Object.keys(cuotas).sort((a, b) => cuotas[a] - cuotas[b]);
        comprueba('hay cuotas para apostar', orden.length >= 2, orden.map((k) => `${k} x${cuotas[k]}`).join(' · '));

        const antes = ludo.credits || 0;
        manda(ludo, { type: 'c_carrera_apuesta', circuitoId: cid, piloto: orden[0], cantidad: 100 });
        await hasta(() => ultima(ludo, 'apuesta'), 3000);
        manda(ludo, { type: 'c_carrera_apuesta', circuitoId: cid, piloto: orden[1], cantidad: 50 });
        await hasta(() => ludo.carrera.filter((m) => m.accion === 'apuesta').length >= 2, 3000);
        const aps = ludo.carrera.filter((m) => m.accion === 'apuesta');
        comprueba('Ludo apuesta desde la cantina (lejos del circuito)', aps.length === 2 && aps.every((a) => a.ok),
            aps.map((a) => a.ok ? `${a.cantidad} a ${a.nombrePiloto} x${a.cuota}` : a.motivo).join(' · '));

        manda(fausta, { type: 'c_carrera_apuesta', circuitoId: cid, piloto: orden[0], cantidad: 100 });
        await hasta(() => ultima(fausta, 'apuesta'), 3000);
        const af = ultima(fausta, 'apuesta') || {};
        comprueba('Fausta, fuera de la cantina y lejos, no puede', af.ok === false && af.motivo === 'lejos', af.motivo || '');

        // La carrera (solo los de la casa) llega a su fin.
        const acaba = await hasta(() => ludo.fin && ludo.fin.circuitoId === cid, 240000);
        comprueba('la carrera acaba', acaba, ludo.fin ? ludo.fin.resultados.slice(0, 3).map((r) => `${r.pos}. ${r.nombre}`).join(' · ') : '');
        await hasta(() => ultima(ludo, 'resultado') && ludo.premios.length, 4000);
        const res = ultima(ludo, 'resultado') || {};
        const ganador = ludo.fin && ludo.fin.resultados[0] && ludo.fin.resultados[0].id;
        const deberia = aps.filter((a) => a.ok && a.piloto === ganador).reduce((s, a) => s + Math.round(a.cantidad * a.cuota), 0);
        comprueba('cobra lo que toca', res.ganado === deberia, `ganador ${ganador}, cobra ${res.ganado}, esperado ${deberia}`);
        comprueba('el saldo cuadra', res.credits === antes - 150 + deberia, `${antes} -> ${res.credits}`);
        const pr = ludo.premios[0] || {};
        comprueba('llega el aviso de premios a la cantina', !!ludo.premios.length,
            `${pr.ganador || '?'} gana; cobran: ${(pr.cobran || []).map((c) => c.nombre + ' ' + c.cantidad).join(', ') || 'nadie'}`);

        // Sale: no se abre la siguiente.
        manda(ludo, { type: 'c_cantina_sale' });
        const n = ludo.eventos.filter((e) => e.tipo === 'abre').length;
        await espera(14000);
        comprueba('al salir no se abre otra', ludo.eventos.filter((e) => e.tipo === 'abre').length === n);
    } catch (e) {
        fallos++;
        console.log('  MAL  excepcion: ' + (e.stack || e.message));
    }
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* nada */ }
    console.log(fallos ? `\n${fallos} fallo(s)` : '\nTodo bien');
    process.exit(fallos ? 1 : 0);
})();
