/**
 * RIESGOS EN RUTA, CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/riesgos_en_juego.js
 *
 *   - PIRATAS: huelen la carga valiosa. Un pirata ignora a un piloto que pasa
 *     a 1,3 veces su radio de deteccion... salvo que lleve carga valiosa.
 *   - DERRIBO Y RESCATE: si destruyen una nave con carga sobre un planeta, sus
 *     cajas quedan tiradas entre los restos, dañadas y sin dueño. Otro piloto
 *     las recoge y, dejandolas en una bahia de su destino, cobra el 30 % de su
 *     valor.
 *   - ADUANA: saltar una puerta de alta seguridad con mercancia peligrosa sin
 *     licencia te marca como criminal.
 *   - ECONOMIA VIVA: sin entregas, las existencias caen y aparecen contratos de
 *     DEMANDA URGENTE que pagan de 2 a 4 veces.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const NpcAI = require('../npc_ai.js');
const Bodegas = require('../bodegas.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const PUERTO = 8103;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_riesgos_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const arranca = (extra = {}) => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_TEST_CAJAS: '1', NAVES_TEST_MUERTE: '1',
        NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }, extra),
    cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
async function hasta(cond, ms) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await new Promise((r) => setTimeout(r, 100)); }
    return !!cond();
}
function conecta(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', cola: [], cajas: {}, mis: null, eventos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'Riesgos123' })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_cajas') for (const c of m.cajas) st.cajas[c.id] = c;
            if (m.type === 's_caja_cambio' || (m.type === 's_caja_result' && m.caja)) st.cajas[m.caja.id] = m.caja;
            if (m.type === 's_mis_contratos') st.mis = m;
            if (m.type === 's_contrato_evento') st.eventos.push(m);
            // Cargado el motor de salto: se tira de la palanca enseguida.
            if (m.type === 's_salto' && m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            if (m.type === 's_world_state') return;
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
    console.log('--- Piratas ---');
    {
        const pirata = { id: 'np', name: 'Pirata', isNPC: true, faccion: 'pirata', systemId: 'S', x: 0, y: 0, z: 0, spawnX: 0, spawnY: 0, spawnZ: 0,
            entityType: 'ship', maxSpeed: 20, speed: 0 };
        NpcAI.initNpcData(pirata);
        const lejos = pirata.detectRadius * 1.3;
        const pobre = { id: 'p1', systemId: 'S', x: lejos, y: 0, z: 0, entityType: 'ship', hull: 100 };
        const rico = { id: 'p2', systemId: 'S', x: -lejos, y: 0, z: 0, entityType: 'ship', hull: 100, valorCarga: 12000 };
        let mapa = new Map([['np', pirata], ['p1', pobre]]);
        NpcAI.updateAllNpcs(mapa, () => {});
        comprueba('a 1,3 veces su radio ignora a un piloto sin carga valiosa', pirata.lockedTargetId !== 'p1', `${pirata.aiState}`);
        pirata.aiState = null;
        NpcAI.initNpcData(pirata);
        mapa = new Map([['np', pirata], ['p1', pobre], ['p2', rico]]);
        NpcAI.updateAllNpcs(mapa, () => {});
        comprueba('...pero huele la carga valiosa a esa distancia', pirata.lockedTargetId === 'p2', `${pirata.lockedTargetId}`);
    }

    const planeta = Object.assign({}, MUNDO.PRINCIPAL);
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    const ps = Puestos.generaPuestos(planeta, Cities.generateCities(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const puerto = ps.find((p) => p.tipo === 'puerto_industrial');
    const deposito = ps.find((p) => p.tipo === 'deposito');
    const mundo = (p, x, y, z) => { const q = Puestos.aPlaneta(p, x, y, z); return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z }; };
    const junto = (p, n) => { const r = Puestos.modelo(p).ranuras[n - 1].pos; return mundo(p, r[0], 0, r[2] + 1.0); };
    const pose = (c, q) => c.ws.send(JSON.stringify({ type: 'c_foot_pose', x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 }));

    let s = arranca(); await listo(PUERTO);
    let a = await conecta('Transportista'); a.ws.close();
    let b = await conecta('Rescatador'); b.ws.close();
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const sobre = mundo(puerto, 0, 40, 0);
    Object.assign(pj.jugadores[a.st.token], { modulos: { contencion: 1 }, x: sobre.x, y: sobre.y, z: sobre.z });
    // Donde se estiba, de la bodega de SU nave (bodegas.json) y no a mano: las
    // cajas iban a x 2-3, z 2,2, que en la Freelancer es la refineria de a
    // bordo (1/10/2026), fuera de toda zona de estiba ("fuera_de_la_bodega").
    const zonaEstiba = Bodegas.claseDe({ shipModel: pj.jugadores[a.st.token].shipModel }).carga.zonas
        .find((zn) => zn.tipo === 'bodega').r;
    const enEstiba = (k) => ({ x: zonaEstiba[0] + 0.6 + k * 1.0, z: (zonaEstiba[2] + zonaEstiba[3]) / 2 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca(); await listo(PUERTO);
    a = await conecta('Transportista');
    b = await conecta('Rescatador');
    const q0 = junto(puerto, 1);
    for (const c of [a, b]) c.ws.send(JSON.stringify({ type: 'c_disembark', x: q0.x, y: q0.y, z: q0.z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 }));
    await espera(300);

    console.log('--- Derribo y rescate ---');
    const r0 = await pide(a, { type: 'c_caja_prueba', puestoId: puerto.id, producto: 'herramientas', talla: 'S', n: 2, destino: deposito.id }, 's_caja_prueba');
    await espera(200);
    let k = 0;
    for (const id of r0.ids) {
        pose(a, junto(puerto, a.st.cajas[id].ubicacion.ranura)); await espera(200);
        await pide(a, { type: 'c_caja_coge', id }, 's_caja_result');
        const co = await pide(a, { type: 'c_caja_coloca', x: enEstiba(k).x, z: enEstiba(k).z }, 's_caja_result');
        comprueba(`${id} a bordo`, co && co.ok, co && co.motivo);
        k += 1;
    }
    a.ws.send(JSON.stringify({ type: 'c_test_kill' }));
    await espera(800);
    const tiradas = r0.ids.map((id) => b.st.cajas[id]).filter(Boolean);
    comprueba('las cajas quedan tiradas entre los restos, sin dueño', tiradas.length === 2
        && tiradas.every((c) => c.ubicacion.tipo === 'suelo' && c.rescate && !c.mia), tiradas.map((c) => c.ubicacion.tipo).join(','));
    comprueba('y dañadas', tiradas.every((c) => c.estado <= 75), tiradas.map((c) => c.estado).join(','));
    const u = tiradas[0].ubicacion;
    const donde = { x: C[0] + u.nx * u.r, y: C[1] + u.ny * u.r, z: C[2] + u.nz * u.r };
    pose(b, donde); await espera(200);
    let r = await pide(b, { type: 'c_caja_coge', id: tiradas[0].id }, 's_caja_result');
    comprueba('otro piloto la recoge', r.ok, r.motivo);
    const bahia = Puestos.modelo(deposito).bahias[0];
    const enBahia = mundo(deposito, bahia.centro[0], 0, bahia.centro[2]);
    const credAntes = b.st.mis.creditos;
    pose(b, enBahia); await espera(200);
    r = await pide(b, { type: 'c_caja_suelta', x: enBahia.x, y: enBahia.y, z: enBahia.z }, 's_caja_result');
    await pide(b, { type: 'c_contratos_pide', puestoId: deposito.id }, 's_contratos');
    await espera(200);
    comprueba('la entrega en una bahia de su destino y cobra el rescate', r.ok && r.caja.ubicacion.tipo === 'entregada'
        && b.st.mis.creditos > credAntes, `${credAntes} -> ${b.st.mis.creditos}`);

    console.log('--- Aduana ---');
    a.ws.close();
    await espera(400);
    a = await conecta('Transportista');
    a.ws.send(JSON.stringify({ type: 'c_disembark', x: q0.x, y: q0.y, z: q0.z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 }));
    const rq = await pide(a, { type: 'c_caja_prueba', puestoId: puerto.id, producto: 'reactivos', talla: 'M', n: 1 }, 's_caja_prueba');
    await espera(200);
    pose(a, junto(puerto, a.st.cajas[rq.ids[0]].ubicacion.ranura)); await espera(200);
    await pide(a, { type: 'c_caja_coge', id: rq.ids[0] }, 's_caja_result');
    const co = await pide(a, { type: 'c_caja_coloca', x: enEstiba(3).x, z: enEstiba(3).z }, 's_caja_result');
    comprueba('reactivos a bordo (con contencion)', co && co.ok, co && co.motivo);
    a.ws.send(JSON.stringify({ type: 'c_board' }));
    a.ws.send(JSON.stringify({ type: 'c_prueba_tp', x: 220, y: 15, z: 170 }));
    await espera(400);
    a.st.eventos = [];
    // Ya no hay puertas: se salta con la palanca al vecino del inicio, y la
    // aduana del sistema de salida (alta seguridad) revisa la bodega.
    a.ws.send(JSON.stringify({ type: 'c_salto', destino: MUNDO.otroSistema() }));
    await hasta(() => a.st.eventos.some((e) => e.tipo === 'aduana'), 20000);
    const ad = a.st.eventos.find((e) => e.tipo === 'aduana');
    comprueba('la aduana del inicio pilla la mercancia peligrosa sin licencia', ad && !ad.ok, ad ? ad.texto : 'sin evento');

    a.ws.close(); b.ws.close();
    await mata(s);

    console.log('--- Economia viva ---');
    // Un dia de juego sin entregas (el reloj va a x2880: 30 s de juego son 24 min).
    s = arranca({ NAVES_TEST_ACELERA: '2880' }); await listo(PUERTO);
    b = await conecta('Rescatador');
    await espera(33000);
    let urgentes = [];
    for (const p of ps) {
        const t = await pide(b, { type: 'c_contratos_pide', puestoId: p.id }, 's_contratos');
        urgentes = urgentes.concat((t.ofertas || []).filter((o) => o.urgente));
        if (p.tipo === 'colonia') comprueba('las existencias de la colonia han caido', Object.values(t.necesita).every((v) => v < 50),
            JSON.stringify(t.necesita));
    }
    comprueba('hay DEMANDA URGENTE y paga mas', urgentes.length > 0, urgentes.map((o) => `${o.producto}->${o.destinoNombre}: ${o.pagoBase}`).slice(0, 3).join(' · '));
    b.ws.close();
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
    process.exit(fallos ? 1 : 0);
})();
