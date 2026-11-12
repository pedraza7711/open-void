/**
 * LOS ENEMIGOS DE UNA ESTACION, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/estacion_ia_en_juego.js
 *
 * estacion_ia.js se prueba solo (tests/estacion_ia.js). Aqui: el piloto
 * entra, se pone a la vista de un enemigo, que le ve y le dispara (le quita
 * vida); el piloto le devuelve los tiros hasta tumbarlo; el enemigo suelta
 * una bolsa que se puede recoger; y al salir y volver a entrar sigue muerto.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
const Estaciones = require('../estaciones.js');
const Armas = require('../armas_mano.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const PUERTO = 8091;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ia_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIA1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, yo: '', ultimo: {}, disparosEnemigos: [], misDisparos: [], caidas: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoIA1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_mano_disparo' && String(m.por).startsWith('e:')) p.disparosEnemigos.push(m);
            if (m.type === 's_mano_disparo' && m.por === p.yo) p.misDisparos.push(m);
            if (m.type === 's_enemigo_cae') p.caidas.push(m);
            p.ultimo[m.type] = m;
        });
        const listo = setInterval(() => { if (p.yo) { clearInterval(listo); resolve(p); } }, 100);
    });
}
const manda = (p, m) => p.ws.send(JSON.stringify(m));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(50);
    }
    return cond();
}

(async () => {
    let s = arranca(); await listo(PUERTO);
    const t = await token('Cazador');
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[t], { systemId: MUNDO.INICIO, x: 20000, y: 0, z: 100 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    const ahora = Date.now();
    const r = Eventos.valida({ id: 'ev_ia', tipo: 'derelicto', sistema: MUNDO.INICIO, recurso: 'Feldespato',
        x: 20000, y: 0, z: 0, nivel: 1, semilla: 99, impacto: 0, inicio: ahora - 5000,
        duracionEfectoMs: 60 * 60 * 1000, duracionRecuperacionMs: 0, texto: 'x', anunciado: true }, ahora);
    fs.writeFileSync(path.join(DATOS, 'eventos.json'), JSON.stringify({ version: 1, eventos: [r.evento] }));

    // Donde plantarse: en la sala del primer enemigo, al otro lado de su
    // cruz de pasos, a la vista y a ~4 m.
    const desc = Estaciones.genera(99, 1);
    const objetivo = desc.enemigos[0];
    const celda = desc.celdas[objetivo.celda];
    const cx = celda.x * Estaciones.CELDA;
    const cz = celda.z * Estaciones.CELDA;
    const sitio = { x: cx - (objetivo.px - cx), z: cz - (objetivo.pz - cz) };
    // Si el mueble del centro (el nucleo del reactor) tapa, otro brazo de la
    // cruz desde el que si le vea.
    const sombra = Estaciones.abre({ id: 'sombra', semilla: 99, nivel: 1 });
    const ve = (q) => Math.hypot(q.x - objetivo.px, q.z - objetivo.pz) > 2
        && Estaciones.aLaVista(sombra, { x: objetivo.px, y: Armas.OJOS, z: objetivo.pz }, { x: q.x, y: 1.2, z: q.z });
    for (const [ox, oz] of [[0, 2.2], [0, -2.2], [2.2, 0], [-2.2, 0], [2.2, 2.2], [-2.2, 2.2], [2.2, -2.2], [-2.2, -2.2]]) {
        if (ve(sitio)) break;
        sitio.x = cx + ox;
        sitio.z = cz + oz;
    }

    s = arranca(); await listo(PUERTO);
    const P = await piloto('Cazador');
    manda(P, { type: 'c_estacion_entra', evId: 'ev_ia' });
    await hasta(() => P.ultimo.s_estacion && P.ultimo.s_mano_estado, 4000);
    const est = P.ultimo.s_estacion;
    comprueba('al entrar llegan los enemigos', est.enemigos.length === desc.enemigos.length && est.enemigos.length > 0,
        est.enemigos.length + ' enemigos, de ' + est.enemigos[0].nombre);
    manda(P, { type: 'c_mano_recarga' });

    console.log('');
    console.log('--- A la vista de ' + objetivo.id + ' (' + objetivo.atuendo + ', ' + objetivo.arma + ') ---');
    manda(P, { type: 'c_foot_pose', x: sitio.x, y: 0, z: sitio.z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    const meDispara = await hasta(() => P.disparosEnemigos.some((d) => d.por === 'e:' + objetivo.id), 6000);
    comprueba('el enemigo le ve y le dispara', meDispara, P.disparosEnemigos.length + ' disparos enemigos: ' + P.disparosEnemigos.map((d) => d.por + '/' + d.que).join(' '));
    const tocado = await hasta(() => P.ultimo.s_pie_salud && P.ultimo.s_pie_salud.salud < 100, 8000);
    comprueba('  y le quita vida', tocado, P.ultimo.s_pie_salud ? 'salud ' + P.ultimo.s_pie_salud.salud + ', de ' + P.ultimo.s_pie_salud.de : '');

    // Devolverle los tiros al pecho hasta que caiga.
    let k = 0;
    while (!P.caidas.some((c) => c.id === objetivo.id) && k < 30 && !P.ultimo.s_pie_muerto) {
        const yo = P.ultimo.s_estacion_estado.enemigos.find((e) => e.id === objetivo.id);
        if (!yo) break;
        if (P.ultimo.s_mano_estado.cargador === 0) {
            manda(P, { type: 'c_mano_recarga' });
            await espera(Armas.ARMAS.pistola_ligera.recarga * 1000 + 150);
        }
        manda(P, { type: 'c_mano_dispara', ox: sitio.x, oy: Armas.OJOS, oz: sitio.z,
            dx: yo.x - sitio.x, dy: 1.2 - Armas.OJOS, dz: yo.z - sitio.z });
        await espera(Armas.ARMAS.pistola_ligera.cadencia * 1000 + 80);
        k++;
    }
    const aciertos = P.misDisparos.filter((d) => d.que === 'persona' && d.id === 'e:' + objetivo.id).length;
    comprueba('los disparos del piloto le dan', aciertos > 0, aciertos + ' de ' + P.misDisparos.length);
    comprueba('  y cae', P.caidas.some((c) => c.id === objetivo.id && c.por === 'Cazador'));
    await hasta(() => P.ultimo.s_estacion_bolsas, 2000);
    const bolsa = (P.ultimo.s_estacion_bolsas || { bolsas: [] }).bolsas.find((b) => b.dueno === objetivo.nombre);
    comprueba('  dejando una bolsa con botin', bolsa && bolsa.cosas.length > 0, bolsa ? JSON.stringify(bolsa.cosas) : '');
    await espera(300);
    comprueba('  y ya no sale entre los vivos', !P.ultimo.s_estacion_estado.enemigos.some((e) => e.id === objetivo.id));
    if (bolsa) {
        manda(P, { type: 'c_foot_pose', x: bolsa.px, y: 0, z: bolsa.pz - 1, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
        await espera(200);
        manda(P, { type: 'c_estacion_bolsa', bolsaId: bolsa.id });
        await hasta(() => !P.ultimo.s_estacion_bolsas.bolsas.some((b) => b.id === bolsa.id), 2000);
        comprueba('su botin se recoge', !P.ultimo.s_estacion_bolsas.bolsas.some((b) => b.id === bolsa.id));
    }

    // Salir y volver: sigue muerto.
    manda(P, { type: 'c_foot_pose', x: desc.entrada.salida.px, y: 0, z: desc.entrada.salida.pz + 0.5, headingX: 0, headingY: 0, headingZ: -1, upX: 0, upY: 1, upZ: 0 });
    await espera(200);
    manda(P, { type: 'c_estacion_sale' });
    await hasta(() => P.ultimo.s_estacion_fuera, 3000);
    P.ultimo.s_estacion = null;
    manda(P, { type: 'c_estacion_entra', evId: 'ev_ia' });
    await hasta(() => P.ultimo.s_estacion, 3000);
    comprueba('al volver a entrar sigue muerto', P.ultimo.s_estacion
        && !P.ultimo.s_estacion.enemigos.some((e) => e.id === objetivo.id),
        P.ultimo.s_estacion ? P.ultimo.s_estacion.enemigos.length + ' vivos' : '');

    P.ws.close();
    await espera(800);
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e2) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
