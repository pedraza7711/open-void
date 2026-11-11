/**
 * VIAJEROS CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/viajeros_en_juego.js
 *
 * Un piloto aparece 40 m sobre la pista de un pueblo del planeta del inicio,
 * aterriza (c_land), baja, acepta en la terminal un encargo de viajeros,
 * vuelve a subir y los viajeros embarcan: pesan en la carga del IFCS. Anuncia
 * turbulencias. Se apaga el servidor (los viajeros siguen a bordo al volver)
 * y el piloto reaparece sobre el pueblo de destino: al posarse bajan y se
 * liquida con su recibo, sus reseñas y el parte de vuelo.
 */
const { spawn } = require('child_process');

// Asientos de pasaje (fase 2) en la bodega de babor de la Laborer, mirando al
// pasillo: sin asientos no hay plazas (server/deco_nave.js plazasDe).
const ASIENTOS = { decoNaveSeq: 3, regaloAsientos: true, decoNave: [
    { id: 'n1', tipo: 'ps_banco_pasaje', x: 8.5, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n2', tipo: 'ps_butaca', x: 6.0, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n3', tipo: 'ps_butaca_acolchada', x: 4.0, y: 0.08, z: -3.0, giro: Math.PI },
] };

const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const M = require('./_mundo');

const PUERTO = 8131;
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_viajeros_juego_'));
let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const lee = (f) => JSON.parse(fs.readFileSync(path.join(DATOS, f), 'utf8'));

let servidor = null;
function arranca() {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS });
    delete env.NAVES_TEST_POSADO;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], { env, cwd: RAIZ, stdio: 'ignore' });
}
const mata = () => new Promise((res) => {
    if (!servidor) return res();
    const plazo = setTimeout(res, 4000);
    servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    servidor.kill(); servidor = null;
});

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { token: '', yoId: '', yo: null, viajeros: null, cola: [], eventos: [] };
        ws.on('open', () => ws.send(JSON.stringify(Object.assign({ type: 'c_auth', name: nombre, password: 'Viajeros12345' }, token ? { token } : {}))));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yoId = m.playerId;
            if (m.type === 's_world_state') { const yo = (m.ships || []).find((s) => s.id === st.yoId); if (yo) st.yo = yo; return; }
            if (m.type === 's_viajeros') st.viajeros = m;
            if (m.type === 's_viajeros_evento') st.eventos.push(...m.eventos);
            st.cola.push(m);
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, st }), 1800);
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
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(100); }
    return false;
}

(async () => {
    const planeta = Object.assign({}, M.PRINCIPAL);
    const C = [planeta.x, planeta.y, planeta.z];
    const ps = Puestos.generaPuestos(planeta, M.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const sobre = (puesto, alto) => {
        const p = Puestos.pista(puesto);
        return { x: C[0] + p.x + puesto.nx * alto, y: C[1] + p.y + puesto.ny * alto, z: C[2] + p.z + puesto.nz * alto };
    };
    const enTerminal = (puesto) => {
        const t = Puestos.modelo(puesto).terminal.pos;
        const q = Puestos.aPlaneta(puesto, t[0], t[1], t[2] + 1.2);
        return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z };
    };
    const Viajeros = require('../viajeros');
    const conDestino = ps.filter((a) => ps.some((b) => b.id !== a.id && Viajeros.km(a, b, planeta) >= 15 && Viajeros.km(a, b, planeta) <= 150));
    const origen = conDestino[0];
    comprueba('hay un pueblo con otro a 15-150 km', !!origen, `${ps.length} pueblos`);
    if (!origen) return fin();

    arranca(); await M.listo(PUERTO);
    let c = await conecta('Chofer'); const token = c.st.token; c.ws.close();
    await espera(400); await mata();
    let p = lee('players.json');
    Object.assign(p.jugadores[token], Object.assign({ systemId: M.INICIO, rotY: 0, rotX: 0, credits: 20000 }, ASIENTOS, sobre(origen, 40)));
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));

    console.log(`--- Aterrizar en ${origen.nombre} ---`);
    arranca(); await M.listo(PUERTO);
    c = await conecta('Chofer', token);
    c.ws.send(JSON.stringify({ type: 'c_land' }));
    const posada = await hasta(() => c.st.yo && c.st.yo.isLanded, 40000);
    comprueba('se posa en el pueblo', posada && c.st.yo.landedPuestoId === origen.id, c.st.yo && `${c.st.yo.landedPuestoId}`);
    const cargaVacia = c.st.yo && c.st.yo.ifcs ? c.st.yo.ifcs.carga : 0;

    console.log('--- La terminal ---');
    const n = c.st.yo;
    c.ws.send(JSON.stringify({ type: 'c_disembark', x: n.x, y: n.y, z: n.z, headingX: 0, headingY: 0, headingZ: 1, upX: origen.nx, upY: origen.ny, upZ: origen.nz, escala: 1 }));
    await espera(400);
    const t = enTerminal(origen);
    c.ws.send(JSON.stringify({ type: 'c_foot_pose', x: t.x, y: t.y, z: t.z, headingX: 0, headingY: 0, headingZ: 1, upX: origen.nx, upY: origen.ny, upZ: origen.nz }));
    await espera(300);
    // El tablon se repone cada 30 s: puede tardar en tener algo.
    let tablon = null;
    await hasta(() => false, 0);
    for (let k = 0; k < 40 && !(tablon && tablon.ofertas && tablon.ofertas.length); k++) {
        tablon = await pide(c, { type: 'c_viajeros_pide', puestoId: origen.id }, 's_viajeros');
        if (!(tablon && tablon.ofertas && tablon.ofertas.length)) await espera(1000);
    }
    comprueba('el tablón del pueblo tiene encargos de viajeros', tablon && tablon.ofertas.length > 0,
        tablon && tablon.ofertas.map((o) => `${o.id} a ${o.destinoNombre} (${o.km} km, ${o.viajeros.length} viajeros)`).join('; '));
    const oferta = tablon.ofertas.slice().sort((a, b) => b.viajeros.length - a.viajeros.length)[0];
    const destino = ps.find((x) => x.id === oferta.destino);
    const credAntes = tablon.creditos;
    let r = await pide(c, { type: 'c_viajeros_acepta', id: oferta.id }, 's_viajeros_result');
    comprueba('acepta en la terminal', r && r.ok, r && r.motivo);
    await espera(300);
    comprueba('cobra fianza y tasa', c.st.viajeros && c.st.viajeros.creditos === credAntes - oferta.viajeros.length * (oferta.fianzaPorPlaza + oferta.tasaAnden),
        c.st.viajeros && `${credAntes} -> ${c.st.viajeros.creditos}`);
    r = await pide(c, { type: 'c_viajeros_anuncio' }, 's_viajeros_result');
    comprueba('sin viajeros a bordo no hay a quién anunciar', r && !r.ok && r.motivo === 'sin_viajeros');

    console.log('--- Embarque ---');
    c.ws.send(JSON.stringify({ type: 'c_board' }));
    const subieron = await hasta(() => c.st.eventos.some((e) => e.tipo === 'embarque'), 5000);
    comprueba('al subir el piloto, embarcan', subieron);
    // (fase 3: suben andando desde la fila: unos 20 s)
    const sentados = await hasta(() => {
        const a = c.st.viajeros && c.st.viajeros.activos.find((x) => x.id === oferta.id);
        return a && a.viajeros.every((v) => v.estado === 'a_bordo');
    }, 60000);
    comprueba('suben andando y se sientan', sentados, c.st.viajeros && c.st.viajeros.activos.map((a) => a.viajeros.map((v) => v.estado).join(',')).join(' | '));
    await hasta(() => c.st.yo && c.st.yo.ifcs && c.st.yo.ifcs.carga > cargaVacia, 4000);
    comprueba('los viajeros pesan en el IFCS', c.st.yo && c.st.yo.ifcs && c.st.yo.ifcs.carga > cargaVacia,
        c.st.yo && c.st.yo.ifcs && `${cargaVacia} -> ${c.st.yo.ifcs.carga}`);
    r = await pide(c, { type: 'c_viajeros_anuncio' }, 's_viajeros_result');
    comprueba('anuncia turbulencias', r && r.ok && r.segundos > 0, r && `${r.segundos} s, credibilidad ${r.cred}`);
    const activo = c.st.viajeros.activos.find((a) => a.id === oferta.id);
    comprueba('van a bordo', activo && activo.viajeros.every((v) => v.estado === 'a_bordo'));
    c.ws.close();
    await espera(1500); await mata();

    console.log(`--- Al destino: ${destino.nombre} (${oferta.km} km) ---`);
    const guardado = lee('viajeros.json');
    comprueba('el encargo queda guardado con los viajeros a bordo', guardado.activos[oferta.id]
        && guardado.activos[oferta.id].viajeros.every((v) => v.estado === 'a_bordo'));
    p = lee('players.json');
    Object.assign(p.jugadores[token], Object.assign({ isLanded: false, isOnFoot: false, landedOnId: null }, sobre(destino, 40)));
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(p));
    arranca(); await M.listo(PUERTO);
    c = await conecta('Chofer', token);
    c.ws.send(JSON.stringify({ type: 'c_land' }));
    const llegada = await hasta(() => c.st.eventos.some((e) => e.tipo === 'liquidado'), 45000);
    const ev = c.st.eventos.find((e) => e.tipo === 'liquidado');
    comprueba('al posarse en el destino bajan y se liquida', llegada, c.st.yo && `${c.st.yo.landedPuestoId}`);
    if (ev) {
        const rec = ev.recibo;
        comprueba('recibo con una línea por viajero y la fianza devuelta', rec.lineas.filter((l) => /★|☆/.test(l.concepto)).length === rec.n
            && rec.lineas.some((l) => l.concepto === 'Fianza devuelta'), rec.lineas.map((l) => `${l.concepto}: ${l.importe}`).join(' | '));
        comprueba('reseñas con estrellas', rec.resenas.length === rec.n, rec.resenas.map((x) => `${x.nombre} ${x.estrellas}★ "${x.texto}"`).join('; '));
        comprueba('el parte de vuelo tiene el embarque, el anuncio y la bajada', rec.parte
            && ['embarque', 'anuncio', 'bajada'].every((tp) => rec.parte.marcas.some((m) => m.tipo === tp)),
            rec.parte && rec.parte.marcas.map((m) => m.tipo).join(','));
        comprueba('cobra', rec.total > 0, `${rec.total} cr, ${rec.estrellas}★`);
    }
    comprueba('el aterrizaje automático no arranca aplausos (ni propina)', !c.st.eventos.some((e) => e.tipo === 'aplauso')
        && ev && !ev.recibo.lineas.some((l) => l.concepto.startsWith('Propina')));
    await hasta(() => c.st.yo && c.st.yo.ifcs && c.st.yo.ifcs.carga <= cargaVacia + 1e-6, 4000);
    comprueba('ya no pesan', c.st.yo && c.st.yo.ifcs && c.st.yo.ifcs.carga <= cargaVacia + 1e-6);
    c.ws.close();
    await fin();
})().catch(async (e) => { console.log('ERROR ' + e.stack); fallos++; await fin(); });

async function fin() {
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
