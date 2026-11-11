/**
 * CARRERAS DE SPEEDERS CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/carreras_en_juego.js
 *
 * Arranca un servidor propio (datos temporales), lee el circuito que le ha
 * salido al planeta del sistema de inicio y pone pilotos en el:
 *   - Rayo: se inscribe montado en la parrilla y corre la vuelta por la
 *     pista (mandando c_speeder como GarajeSpeeder) algo mas deprisa que los
 *     de la casa: debe ganar, cobrar el premio y dejar el record de vuelta.
 *   - Atajo: se inscribe y corta por dentro del lazo: puertas falladas.
 *   - Mirona: a pie junto a la parrilla, apuesta a Rayo y cobra.
 *   - Trampas: lejos de la linea no puede inscribirse; en un crono salta
 *     400 m de golpe y queda descalificado.
 * Y Rayo hace una vuelta cronometrada (arranca al cruzar la linea lanzado).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Puestos = require('../puestos.js');

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_carreras_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
// El planeta del sistema de inicio (_mundo.js); el nombre JITA se queda por no tocar el resto.
const M = require('./_mundo');
const JITA = { id: M.PRINCIPAL.id, x: M.PRINCIPAL.x, y: M.PRINCIPAL.y, z: M.PRINCIPAL.z };

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_CARRERA_INSCRIPCION_S: '12', NAVES_CARRERA_EXHIBICION_S: '0', NAVES_CARRERA_VUELTAS: '1' }),
    cwd: RAIZ, stdio: ['ignore', process.env.VER ? 'inherit' : 'ignore', 'inherit'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoCarrera1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, yo: '', carrera: [], eventos: [], fin: null, estados: 0 };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoCarrera1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_carrera') p.carrera.push(m);
            if (m.type === 's_carrera_evento') p.eventos.push(m);
            if (m.type === 's_carrera_fin') p.fin = m;
            if (m.type === 's_carrera_estado') { p.estados++; p.estado = m; }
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
const respuesta = (p, accion) => p.carrera.find((m) => m.accion === accion);

(async () => {
    let s = arranca(); await listo(PUERTO);
    const nombres = ['Rayo', 'Atajo', 'Mirona', 'Trampas'];
    const toks = {};
    for (const n of nombres) toks[n] = await token(n);
    await mata(s);
    const circ = JSON.parse(fs.readFileSync(path.join(DATOS, 'circuitos.json'), 'utf8'));
    const c = circ.planetas[JITA.id].circuitos[0];
    comprueba('el planeta del inicio tiene circuito', !!c, c ? `${c.nombre}, categoría ${c.categoria}` : '');
    if (!c) process.exit(1);
    const CM = require('../carreras_mundo.js');
    const plano = CM.plano(c);
    const n = plano.pista.length;
    const L = n * plano.paso;
    console.log(`    ${c.nombre}: ${L.toFixed(0)} m, ancho ${plano.ancho}, vuelta ideal ${plano.vueltaIdeal} s, ${plano.rivales.length} rivales`);
    const aMundo = (x, y, z) => { const q = Puestos.aPlaneta(c, x, y, z); return [JITA.x + q.x, JITA.y + q.y, JITA.z + q.z]; };
    const arriba = (x, z) => { const q = Puestos.aPlaneta(c, x, 0, z); const l = Math.hypot(q.x, q.y, q.z); return [q.x / l, q.y / l, q.z / l]; };
    // Un punto de la pista a `sm` metros de la linea y `lat` a la derecha.
    const enPista = (sm, lat = 0) => {
        const u = (((sm % L) + L) % L) / plano.paso;
        const i = Math.floor(u) % n, j = (i + 1) % n, f = u - Math.floor(u);
        const a = plano.pista[i], b = plano.pista[j];
        const t = plano._t[i];
        return { x: a[0] + (b[0] - a[0]) * f - t[1] * lat, y: a[1] + (b[1] - a[1]) * f, z: a[2] + (b[2] - a[2]) * f + t[0] * lat, i };
    };
    // Las naves, posadas junto a la recta de salida (dentro del lazo).
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    nombres.forEach((nom, k) => {
        const q = enPista(-80 - k * 25, plano.interior * 70);
        const w = aMundo(q.x, q.y + 3, q.z);
        Object.assign(pj.jugadores[toks[nom]], { systemId: M.INICIO, x: w[0], y: w[1], z: w[2], rotY: 0, rotX: 0, credits: 10000 });
    });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    s = arranca(); await listo(PUERTO);
    const P = {};
    for (const nom of nombres) P[nom] = await piloto(nom);
    const speeder = (p, q, v, montado = 1) => {
        const w = aMundo(q.x, q.y + 0.45, q.z);
        const u = arriba(q.x, q.z);
        const t = plano._t[q.i];
        const f = [c.ex[0] * t[0] + c.ez[0] * t[1], c.ex[1] * t[0] + c.ez[1] * t[1], c.ex[2] * t[0] + c.ez[2] * t[1]];
        manda(p, { type: 'c_speeder', fuera: true, x: w[0], y: w[1], z: w[2], fx: f[0], fy: f[1], fz: f[2],
            ux: u[0], uy: u[1], uz: u[2], m: montado, v, g: 0, f: 0, a: 0, c: 0, p: 0 });
    };
    for (const nom of nombres) {
        const q = enPista(-40, 0);
        const w = aMundo(q.x, q.y + 0.1, q.z);
        const u = arriba(q.x, q.z);
        manda(P[nom], { type: 'c_disembark', x: w[0], y: w[1], z: w[2], headingX: c.ex[0], headingY: c.ex[1], headingZ: c.ex[2],
            upX: u[0], upY: u[1], upZ: u[2] });
    }
    await espera(800);
    const pos = { Rayo: -30, Atajo: -45 };
    speeder(P.Rayo, enPista(pos.Rayo, -3), 0);
    speeder(P.Atajo, enPista(pos.Atajo, 3), 0);

    // Lejos de la linea: no.
    speeder(P.Trampas, enPista(L / 2, 0), 0);
    await espera(400);
    manda(P.Trampas, { type: 'c_carrera_inscribe', circuitoId: c.id });
    await hasta(() => respuesta(P.Trampas, 'inscribe'), 3000);
    const lejos = respuesta(P.Trampas, 'inscribe');
    comprueba('lejos de la linea no se inscribe', lejos && !lejos.ok && lejos.motivo === 'lejos', JSON.stringify(lejos && lejos.motivo));

    manda(P.Rayo, { type: 'c_carrera_inscribe', circuitoId: c.id });
    await hasta(() => respuesta(P.Rayo, 'inscribe'), 3000);
    const ins = respuesta(P.Rayo, 'inscribe');
    comprueba('Rayo se inscribe', ins && ins.ok, JSON.stringify(ins));
    comprueba('paga la cuota', ins && ins.credits === 10000 - plano.cuota, `${ins && ins.credits} CR (cuota ${plano.cuota})`);
    manda(P.Atajo, { type: 'c_carrera_inscribe', circuitoId: c.id });
    await hasta(() => respuesta(P.Atajo, 'inscribe'), 3000);
    comprueba('Atajo se apunta a la misma', (respuesta(P.Atajo, 'inscribe') || {}).ok);

    // Mirona apuesta a Rayo.
    manda(P.Mirona, { type: 'c_carrera_info', circuitoId: c.id });
    await hasta(() => respuesta(P.Mirona, 'info'), 3000);
    const inf = respuesta(P.Mirona, 'info');
    const idRayo = 'j' + P.Rayo.yo;
    comprueba('la informacion trae las cuotas', inf && inf.cuotas && inf.cuotas[idRayo] > 1, JSON.stringify(inf && inf.cuotas));
    manda(P.Mirona, { type: 'c_carrera_apuesta', circuitoId: c.id, piloto: idRayo, cantidad: 1000 });
    await hasta(() => respuesta(P.Mirona, 'apuesta'), 3000);
    const ap = respuesta(P.Mirona, 'apuesta');
    comprueba('Mirona apuesta 1000 a Rayo', ap && ap.ok, JSON.stringify(ap));

    // Hasta el verde, quietos en la parrilla (mandando, como el cliente).
    const quietos = setInterval(() => {
        speeder(P.Rayo, enPista(pos.Rayo, -3), 0);
        speeder(P.Atajo, enPista(pos.Atajo, 3), 0);
    }, 100);
    const verde = await hasta(() => P.Rayo.eventos.some((e) => e.tipo === 'verde'), 30000);
    clearInterval(quietos);
    comprueba('semaforo y salida', verde && P.Rayo.eventos.some((e) => e.tipo === 'salida'));
    comprueba('el estado se difunde', P.Mirona.estados > 20, P.Mirona.estados + ' estados');

    // La vuelta: Rayo por la pista, algo mas rapido que el mejor de la casa;
    // Atajo tambien, pero al llegar a cada puerta se va 20 m por fuera de los
    // conos (y vuelve).
    const mejorCasa = Math.max(...plano.rivales.map((r) => r.habilidad));
    const ritmo = Math.min(1, mejorCasa + 0.06);
    let ultimo = Date.now();
    const corre = setInterval(() => {
        const ahora = Date.now();
        const dt = (ahora - ultimo) / 1000;
        ultimo = ahora;
        for (const [nom, k] of [['Rayo', ritmo], ['Atajo', ritmo * 0.97]]) {
            const i = Math.floor((((pos[nom] % L) + L) % L) / plano.paso) % n;
            const v = plano._v[i] * k;
            pos[nom] += v * dt;
            let lat = 0;
            if (nom === 'Atajo') {
                const s2 = ((pos[nom] % L) + L) % L;
                const cerca = plano.puertas.some((g) => g > 0 && Math.abs(g * plano.paso - s2) < 30);
                lat = cerca ? plano.ancho / 2 + 20 : 0;
            }
            speeder(P[nom], enPista(pos[nom], lat), v);
        }
    }, 100);
    const llego = await hasta(() => !!P.Mirona.fin, (plano.vueltaIdeal / ritmo) * 1000 + 70000);
    clearInterval(corre);
    comprueba('la carrera termina', llego);
    const fin = P.Mirona.fin;
    if (fin) {
        for (const r of fin.resultados) {
            console.log(`    ${r.pos}. ${r.nombre.padEnd(14)} ${r.estado.padEnd(13)} ${r.tiempo.toFixed(2)} s  mejor ${r.mejorVuelta.toFixed(2)}  penal ${r.penal}  premio ${r.premio}`);
        }
        const rRayo = fin.resultados.find((r) => r.id === idRayo);
        comprueba('Rayo gana', rRayo && rRayo.pos === 1 && rRayo.estado === 'fin', JSON.stringify(rRayo));
        const esperado = plano.vueltaIdeal / ritmo;
        comprueba('su tiempo es el de la vuelta que corrio', rRayo && Math.abs(rRayo.tiempo - esperado) < esperado * 0.06,
            `${rRayo && rRayo.tiempo} s, esperado ~${esperado.toFixed(1)}`);
        comprueba('los de la casa llegan', fin.resultados.filter((r) => r.tipo === 'npc' && r.estado === 'fin').length >= 1);
        const rAtajo = fin.resultados.find((r) => r.id === 'j' + P.Atajo.yo);
        comprueba('Atajo, penalizado por las puertas', rAtajo && rAtajo.penal >= 5, JSON.stringify(rAtajo));
    }
    await hasta(() => respuesta(P.Rayo, 'resultado') && respuesta(P.Mirona, 'resultado'), 5000);
    const resR = respuesta(P.Rayo, 'resultado');
    comprueba('Rayo cobra el premio', resR && resR.ganado > 0 && resR.credits === 10000 - plano.cuota + resR.ganado,
        `${resR && resR.ganado} CR, saldo ${resR && resR.credits}`);
    const resM = respuesta(P.Mirona, 'resultado');
    comprueba('Mirona cobra la apuesta', resM && ap && resM.ganado === Math.round(1000 * ap.cuota), `${resM && resM.ganado} CR a x${ap && ap.cuota}`);
    comprueba('record de vuelta', P.Mirona.eventos.some((e) => e.tipo === 'noticia' && /Récord de vuelta/.test(e.texto)));

    // Vuelta cronometrada: arranca al cruzar la linea lanzado.
    await espera(16000);   // la sesion terminada se borra a los 15 s
    pos.Rayo = -200;
    speeder(P.Rayo, enPista(pos.Rayo, 0), 30);
    await espera(300);
    P.Rayo.carrera = [];
    P.Rayo.fin = null;
    manda(P.Rayo, { type: 'c_carrera_inscribe', circuitoId: c.id, modo: 'crono' });
    await hasta(() => respuesta(P.Rayo, 'inscribe'), 3000);
    comprueba('vuelta cronometrada', (respuesta(P.Rayo, 'inscribe') || {}).ok, JSON.stringify(respuesta(P.Rayo, 'inscribe')));
    ultimo = Date.now();
    const crono = setInterval(() => {
        const ahora = Date.now();
        const dt = (ahora - ultimo) / 1000;
        ultimo = ahora;
        const i = Math.floor((((pos.Rayo % L) + L) % L) / plano.paso) % n;
        const v = plano._v[i];
        pos.Rayo += v * dt;
        speeder(P.Rayo, enPista(pos.Rayo, 0), v);
    }, 100);
    const okCrono = await hasta(() => P.Rayo.fin && P.Rayo.fin.modo === 'crono', plano.vueltaIdeal * 1000 + 30000);
    clearInterval(crono);
    const rc = okCrono && P.Rayo.fin.resultados[0];
    comprueba('el crono mide la vuelta', rc && Math.abs(rc.tiempo - plano.vueltaIdeal) < plano.vueltaIdeal * 0.06,
        `${rc && rc.tiempo} s (ideal ${plano.vueltaIdeal})`);

    // El tramposo: se inscribe en un crono y salta 400 m de golpe.
    await espera(16000);
    let tq = -100;
    speeder(P.Trampas, enPista(tq, 0), 30);
    await espera(300);
    manda(P.Trampas, { type: 'c_carrera_inscribe', circuitoId: c.id, modo: 'crono' });
    await espera(500);
    const salta = setInterval(() => {
        tq += 4;
        if (tq > 60 && tq < 70) tq += 400;
        speeder(P.Trampas, enPista(tq, 0), 40);
    }, 100);
    const desc = await hasta(() => P.Trampas.carrera.some((m) => m.accion === 'aviso' && /Descalificado/.test(m.texto)), 15000);
    clearInterval(salta);
    comprueba('el que salta queda descalificado', desc);

    for (const nom of nombres) P[nom].ws.close();
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos ? `--- ${fallos} FALLO(S)` : '--- todo bien');
    process.exit(fallos ? 1 : 0);
})();
