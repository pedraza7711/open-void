/**
 * CARGA REFRIGERADA Y PELIGROSA, CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/carga_especial_en_juego.js
 *
 * El tiempo va acelerado (NAVES_TEST_ACELERA): cada segundo real son cinco
 * minutos para la temperatura y las fugas.
 *   - Alimentos en la bodega de un explorador SIN frio: se calientan, se rompe
 *     la cadena de frio y pierden estado. Con la camara frigorifica, no.
 *   - Reactivos: sin contencion no se pueden estibar; con el modulo, si. Un
 *     golpe fuerte abre una fuga que quema el casco hasta que explota.
 *   - Contratos: la Freelancer trae de serie un frigorifico y un compartimento
 *     de contencion (bodegas.json), asi que acepta refrigerados sin el
 *     modulo; los modulos hacen fria o estanca la bodega ENTERA. Sin
 *     licencia no se aceptan peligrosos.
 *     La licencia pide reputacion y creditos.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');

const PUERTO = 8102;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_especial_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_TEST_CAJAS: '1', NAVES_TEST_ACELERA: '300' }),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});

function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', cola: [], cajas: {}, mis: null, casco: null, avisos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'Especial123' })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_cajas') for (const c of m.cajas) st.cajas[c.id] = c;
            if (m.type === 's_caja_cambio' || (m.type === 's_caja_result' && m.caja)) st.cajas[m.caja.id] = m.caja;
            if (m.type === 's_mis_contratos') st.mis = m;
            if (m.type === 's_carga_golpe') st.avisos.push(m);
            if (m.type === 's_world_state') {
                const yo = (m.ships || []).find((x) => x.id === st.yo);
                if (yo) st.casco = yo.hull;
                return;
            }
            st.cola.push(m);
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.yo && st.mis) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 6000) { clearInterval(mira); reject(new Error('sin init')); }
        }, 50);
    });
}
async function pide(c, msg, tipo, ms = 3000) {
    c.st.cola = c.st.cola.filter((m) => m.type !== tipo);
    c.ws.send(JSON.stringify(msg));
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        const m = c.st.cola.find((x) => x.type === tipo);
        if (m) { c.st.cola.splice(c.st.cola.indexOf(m), 1); return m; }
        await espera(30);
    }
    return null;
}

(async () => {
    // El planeta del sistema de inicio (_mundo.js).
    const M = require('./_mundo');
    const planeta = M.PRINCIPAL;
    const C = [planeta.x, planeta.y, planeta.z];
    const ps = Puestos.generaPuestos(planeta, M.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const colonia = ps.find((p) => p.tipo === 'colonia');
    const deposito = ps.find((p) => p.tipo === 'deposito');
    const mundo = (p, x, y, z) => { const q = Puestos.aPlaneta(p, x, y, z); return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z }; };
    const junto = (p, n) => { const r = Puestos.modelo(p).ranuras[n - 1].pos; return mundo(p, r[0], 0, r[2] + 1.0); };
    const terminal = (p) => { const t = Puestos.modelo(p).terminal.pos; return mundo(p, t[0], 0, t[2]); };
    const pose = (c, q) => c.ws.send(JSON.stringify({ type: 'c_foot_pose', x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 }));

    // Pilotos: Frio (camara frigorifica y contencion, reputacion 50, dinero) y Pelado (nada).
    let s = arranca(); await listo(PUERTO);
    let a = await conecta('PilotoFrio'); a.ws.close();
    let b = await conecta('PilotoPelado'); b.ws.close();
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[a.st.token], { modulos: { frio: 1, contencion: 1 }, credits: 20000,
        reputacion: { general: 50, empresas: {} } });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca(); await listo(PUERTO);
    a = await conecta('PilotoFrio');
    b = await conecta('PilotoPelado');
    for (const c of [a, b]) {
        const q = junto(colonia, 1);
        c.ws.send(JSON.stringify({ type: 'c_disembark', x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 }));
    }
    await espera(300);
    comprueba('el equipo de cada nave llega al cliente: modulos solo en la de A', a.st.mis.equipo.bodegaFria
        && a.st.mis.equipo.bodegaEstanca && !b.st.mis.equipo.bodegaFria && !b.st.mis.equipo.bodegaEstanca,
        JSON.stringify(a.st.mis.equipo) + ' / ' + JSON.stringify(b.st.mis.equipo));
    comprueba('...y las dos tienen frio y contencion de serie (sus compartimentos)',
        b.st.mis.equipo.frio && b.st.mis.equipo.contencion);

    console.log('--- Cadena de frio ---');
    for (const [c, n] of [[a, 1], [b, 2]]) {
        const r = await pide(c, { type: 'c_caja_prueba', puestoId: colonia.id, producto: 'alimentos', talla: 'M', n: 1 }, 's_caja_prueba');
        c.fria = r.ids[0];
        const ranura = (c.st.cajas[c.fria] || {}).ubicacion?.ranura || n;
        pose(c, junto(colonia, ranura)); await espera(200);
        const cg = await pide(c, { type: 'c_caja_coge', id: c.fria }, 's_caja_result');
        const co = await pide(c, { type: 'c_caja_coloca', x: 4.4, z: 2.2 }, 's_caja_result');
        comprueba(`${c === a ? 'con frio' : 'sin frio'}: se carga`, cg.ok && co.ok, (cg.motivo || '') + (co.motivo || ''));
    }
    await espera(4500);     // ~20 min de juego
    const fa = a.st.cajas[a.fria], fb = b.st.cajas[b.fria];
    // (Con el reloj a x300 cada tic son 5 min: el rato en brazos ya calienta un poco.)
    comprueba('con camara frigorifica vuelve a 4 °C y apenas sufre', fa.temp.actual <= 6 && fa.estado >= 95,
        `${fa.temp.actual} °C, ${fa.estado} %`);
    comprueba('sin frio se calienta, se rompe la cadena y pierde estado', fb.temp.actual > 6 && fb.temp.roto && fb.estado < 100
        && fb.historial.some((h) => /cadena de fr/.test(h.suceso)), `${fb.temp.actual} °C, ${fb.estado} %`);
    comprueba('y avisa en pantalla', b.st.avisos.some((m) => m.frio), `${b.st.avisos.length} avisos`);
    // Estibada sola ([Y]) sin el modulo, una refrigerada va a su frigorifico.
    {
        const r = await pide(b, { type: 'c_caja_prueba', puestoId: colonia.id, producto: 'alimentos', talla: 'M', n: 1 }, 's_caja_prueba');
        const id = r.ids[0];
        await espera(150);
        pose(b, junto(colonia, (b.st.cajas[id] || {}).ubicacion?.ranura || 1)); await espera(200);
        await pide(b, { type: 'c_caja_coge', id }, 's_caja_result');
        const es = await pide(b, { type: 'c_caja_estiba' }, 's_caja_result');
        comprueba('[Y] sin el modulo: la refrigerada va al frigorifico', es.ok && es.caja.ubicacion.zona === 'refrigerado',
            es.ok ? JSON.stringify([es.caja.ubicacion.x, es.caja.ubicacion.z, es.caja.ubicacion.zona]) : es.motivo);
    }

    console.log('--- Mercancia peligrosa ---');
    for (const c of [a, b]) {
        const q = junto(deposito, 1);
        pose(c, q);
    }
    await espera(200);
    for (const c of [b, a]) {
        const r = await pide(c, { type: 'c_caja_prueba', puestoId: deposito.id, producto: 'reactivos', talla: 'M', n: 1 }, 's_caja_prueba');
        c.quimica = r.ids[0];
        await espera(150);
        const ranura = c.st.cajas[c.quimica].ubicacion.ranura;
        pose(c, junto(deposito, ranura)); await espera(200);
        const cg = await pide(c, { type: 'c_caja_coge', id: c.quimica }, 's_caja_result');
        const co = await pide(c, { type: 'c_caja_coloca', x: 5.6, z: 2.2 }, 's_caja_result');
        if (c === b) {
            comprueba('sin el modulo, fuera de su compartimento no se estiba', cg.ok && !co.ok && co.motivo === 'requiere_contencion', co.motivo);
            const es = await pide(c, { type: 'c_caja_estiba' }, 's_caja_result');
            comprueba('...pero [Y] la lleva al de contencion', es.ok && es.caja.ubicacion.zona === 'contencion',
                es.ok ? JSON.stringify([es.caja.ubicacion.x, es.caja.ubicacion.z]) : es.motivo);
        }
        else comprueba('con el modulo de contencion, si', cg.ok && co.ok, co.motivo);
    }
    const casco0 = a.st.casco;
    // Un golpe que la deja al 6 %: la fuga (1 %/s en tiempo real) la hace
    // explotar en unos segundos.
    await pide(a, { type: 'c_prueba_golpe', id: a.quimica, daño: 94 }, 's_caja_result', 600);
    await espera(2500);
    comprueba('un golpe fuerte abre una fuga', a.st.cajas[a.quimica].fuga, `estado ${a.st.cajas[a.quimica].estado}`);
    comprueba('la fuga quema el casco y avisa', a.st.casco < casco0 && a.st.avisos.some((m) => m.fuga), `casco ${casco0} -> ${a.st.casco}`);
    await espera(6000);
    const exp = a.st.cajas[a.quimica];
    comprueba('hasta que explota y se pierde', a.st.avisos.some((m) => m.explosion) && exp && exp.ubicacion.tipo === 'perdida',
        exp ? exp.ubicacion.tipo : 'no esta');

    console.log('--- Contratos y licencia ---');
    pose(b, terminal(colonia)); pose(a, terminal(colonia)); await espera(300);
    await espera(1500);
    const tablon = await pide(b, { type: 'c_contratos_pide', puestoId: colonia.id }, 's_contratos');
    const fria = (tablon.ofertas || []).find((o) => o.requisitos.compartimento === 'refrigerado' && o.repMin <= 10);
    if (fria) {
        const r = await pide(b, { type: 'c_contrato_acepta', id: fria.id }, 's_contrato_result');
        comprueba('sin el modulo tambien se acepta un refrigerado (va en su frigorifico)', r.ok, r.motivo);
    } else {
        comprueba('la colonia ofrece refrigerados', false, (tablon.ofertas || []).map((o) => o.producto).join(','));
    }
    let r = await pide(b, { type: 'c_licencia_compra', id: 'peligrosas' }, 's_contrato_result');
    comprueba('la licencia pide reputacion', !r.ok && r.motivo === 'reputacion', r.motivo);
    r = await pide(a, { type: 'c_licencia_compra', id: 'peligrosas' }, 's_contrato_result');
    await espera(200);
    comprueba('con reputacion y creditos, se compra y se guarda', r.ok && a.st.mis.reputacion.licencias.includes('peligrosas'), r.motivo);

    a.ws.close(); b.ws.close();
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
    process.exit(fallos ? 1 : 0);
})();
