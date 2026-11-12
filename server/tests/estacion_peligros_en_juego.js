/**
 * PELIGROS Y PUERTAS CON TARJETA, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/estacion_peligros_en_juego.js
 *
 * estacion_peligros.js se prueba solo (tests/estacion_peligros.js). Aqui, en
 * una estacion de nivel 3 con los cinco peligros: la puerta con tarjeta no
 * se abre sin ella; la tarjeta sale de su caja y abre la puerta (y se
 * gasta); un arco, la radiacion, una mina y una torreta quitan vida; a la
 * torreta se la rompe a tiros; en la sala sin presion se gasta el parche
 * del traje y, sin parche, el vacio quita vida. Los enemigos, quietos
 * (NAVES_TEST_SIN_ENEMIGOS): aqui solo se prueba lo demas.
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

const PUERTO = 8104;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_pel_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const C = Estaciones.CELDA;
const DX = [0, 1, 0, -1];
const DZ = [-1, 0, 1, 0];

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_SIN_ENEMIGOS: '1' }),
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
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoPel1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, yo: '', ultimo: {}, salud: [], peligros: [], torreta: [], avisos: [], puertas: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoPel1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_pie_salud') p.salud.push(m);
            if (m.type === 's_estacion_peligro') p.peligros.push(m);
            if (m.type === 's_estacion_aviso') p.avisos.push(m);
            if (m.type === 's_estacion_puerta') p.puertas.push(m);
            if (m.type === 's_mano_disparo' && String(m.por).startsWith('t:')) p.torreta.push(m);
            p.ultimo[m.type] = m;
        });
        const listo = setInterval(() => { if (p.yo) { clearInterval(listo); resolve(p); } }, 100);
    });
}
const manda = (p, m) => p.ws.send(JSON.stringify(m));
const pon = (p, x, z) => manda(p, { type: 'c_foot_pose', x, y: 0, z, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(50);
    }
    return cond();
}
const cuenta = (P, id) => P.ultimo.s_inventario.inv.huecos.filter((h) => h && h.id === id).reduce((s, h) => s + h.n, 0);
const danoDe = (P, de) => P.salud.filter((m) => m.de === de);

// Una de nivel 3 con todo.
let SEMILLA = 0;
for (let s = 1; s < 5000 && !SEMILLA; s++) {
    const d = Estaciones.genera(s, 3);
    const tipos = new Set(d.peligros.map((h) => h.tipo));
    if (tipos.size === 5 && d.cerraduras.length > 0) SEMILLA = s;
}
const desc = Estaciones.genera(SEMILLA, 3);

(async () => {
    let s = arranca(); await listo(PUERTO);
    const t = await token('Saqueador');
    await espera(1000);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[t], { systemId: MUNDO.INICIO, x: 20000, y: 0, z: 100,
        inventario: { huecos: [{ id: 'celula_energia', n: 60 }, { id: 'parche_traje', n: 1 }],
            equipado: { arma: 'blaster', cargador: 8 }, kit: true } });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    const ahora = Date.now();
    const r = Eventos.valida({ id: 'ev_pel', tipo: 'derelicto', sistema: MUNDO.INICIO, recurso: 'Feldespato',
        x: 20000, y: 0, z: 0, nivel: 3, semilla: SEMILLA, impacto: 0, inicio: ahora - 5000,
        duracionEfectoMs: 60 * 60 * 1000, duracionRecuperacionMs: 0, texto: 'x', anunciado: true }, ahora);
    fs.writeFileSync(path.join(DATOS, 'eventos.json'), JSON.stringify({ version: 1, eventos: [r.evento] }));

    s = arranca(); await listo(PUERTO);
    const P = await piloto('Saqueador');
    const entra = async () => {
        P.ultimo.s_estacion = null;
        manda(P, { type: 'c_estacion_entra', evId: 'ev_pel' });
        await hasta(() => P.ultimo.s_estacion && P.ultimo.s_inventario, 4000);
    };
    const sale = async () => {
        pon(P, desc.entrada.salida.px, desc.entrada.salida.pz + 0.5);
        await espera(200);
        P.ultimo.s_estacion_fuera = null;
        manda(P, { type: 'c_estacion_sale' });
        await hasta(() => P.ultimo.s_estacion_fuera, 3000);
    };
    await entra();
    const est = P.ultimo.s_estacion;
    console.log('Semilla ' + SEMILLA + ': ' + desc.peligros.length + ' peligros, ' + desc.cerraduras.length + ' puertas con tarjeta');
    comprueba('el plano trae puertas con tarjeta y peligros', est.desc.cerraduras.length > 0 && est.desc.peligros.length > 0);
    await hasta(() => P.ultimo.s_estacion_estado && P.ultimo.s_estacion_estado.peligros, 2000);
    comprueba('  y el estado, lo que hacen', !!(P.ultimo.s_estacion_estado.peligros
        && Array.isArray(P.ultimo.s_estacion_estado.peligros.torretas)));

    // --- Puerta con tarjeta ---
    console.log('');
    console.log('--- Puerta con tarjeta ---');
    const puerta = desc.cerraduras[0];
    const delante = { x: puerta.px - DX[puerta.lado] * 1.2, z: puerta.pz - DZ[puerta.lado] * 1.2 };
    pon(P, delante.x, delante.z);
    await espera(200);
    manda(P, { type: 'c_estacion_puerta', id: puerta.id });
    await hasta(() => P.ultimo.s_estacion_denegada, 2000);
    comprueba('sin tarjeta no se abre', !!P.ultimo.s_estacion_denegada && P.puertas.length === 0,
        P.ultimo.s_estacion_denegada ? P.ultimo.s_estacion_denegada.razon : '');
    const cj = desc.cajas.find((c) => (c.extra || []).some((x) => x.id === puerta.llave));
    const cc = desc.celdas[cj.celda];
    const hacia = { x: Math.sign(cc.x * C - cj.px) * 1.2, z: Math.sign(cc.z * C - cj.pz) * 1.2 };
    pon(P, cj.px + hacia.x, cj.pz + hacia.z);
    await espera(200);
    P.ultimo.s_estacion_caja = null;
    manda(P, { type: 'c_estacion_caja', cajaId: cj.id });
    await hasta(() => P.ultimo.s_estacion_caja, 2000);
    await espera(200);
    comprueba('la tarjeta sale de su caja', cuenta(P, puerta.llave) === 1,
        P.ultimo.s_estacion_caja ? JSON.stringify(P.ultimo.s_estacion_caja.botin)
            : (P.ultimo.s_estacion_caja_denegada || {}).razon);
    pon(P, delante.x, delante.z);
    await espera(200);
    manda(P, { type: 'c_estacion_puerta', id: puerta.id });
    await hasta(() => P.puertas.length > 0, 2000);
    await espera(200);
    comprueba('con ella, se abre para todos', P.puertas.some((m) => m.id === puerta.id));
    comprueba('  y la tarjeta se gasta', cuenta(P, puerta.llave) === 0);

    // --- Arco ---
    console.log('');
    console.log('--- Peligros ---');
    const arco = desc.peligros.find((h) => h.tipo === 'arco');
    pon(P, arco.px, arco.pz);
    await hasta(() => danoDe(P, 'Un arco eléctrico').length > 0, 5000);
    comprueba('un arco electrico quita vida', danoDe(P, 'Un arco eléctrico').length > 0,
        'salud ' + (P.salud.length ? P.salud[P.salud.length - 1].salud : 100));
    comprueba('  y el HUD sabe que estas en el', P.ultimo.s_estacion_estado.zonas
        && P.ultimo.s_estacion_estado.zonas[P.yo] && P.ultimo.s_estacion_estado.zonas[P.yo].zona === 'arco');

    // --- Radiacion ---
    const rad = desc.peligros.find((h) => h.tipo === 'radiacion');
    pon(P, rad.px + 1, rad.pz);
    await hasta(() => danoDe(P, 'La radiación').length >= 2, 4000);
    comprueba('la radiacion quita vida poco a poco', danoDe(P, 'La radiación').length >= 2,
        danoDe(P, 'La radiación').length + ' golpes');
    await sale();
    await entra();

    // --- Mina ---
    const mina = desc.peligros.find((h) => h.tipo === 'mina');
    pon(P, mina.px + 0.6, mina.pz);
    await hasta(() => P.peligros.some((m) => m.id === mina.id && m.que === 'revienta'), 3000);
    await espera(300);
    comprueba('una mina revienta al pisarla', P.peligros.some((m) => m.id === mina.id && m.que === 'revienta'));
    const dm = danoDe(P, 'Una mina');
    comprueba('  y hace daño', dm.length > 0, dm.length ? 'salud ' + dm[0].salud : '');
    await sale();
    await entra();
    comprueba('  y no vuelve', est && P.ultimo.s_estacion.peligrosFuera.includes(mina.id));

    // --- Torreta ---
    const tor = desc.peligros.find((h) => h.tipo === 'torreta');
    const ct = desc.celdas[tor.celda];
    const inst = Estaciones.abre({ id: 'sombra', semilla: SEMILLA, nivel: 3 });
    let sitio = null;
    for (let k = 0; k < 4 && !sitio; k++) {
        if (!ct.puertas[k]) continue;
        const q = { x: ct.x * C + DX[k] * 2.2, z: ct.z * C + DZ[k] * 2.2 };
        if (Estaciones.aLaVista(inst, { x: tor.px, y: tor.py - 0.25, z: tor.pz }, { x: q.x, y: 1.5, z: q.z })) sitio = q;
    }
    pon(P, sitio.x, sitio.z);
    await hasta(() => P.torreta.length > 0, 4000);
    comprueba('la torreta dispara al que ve', P.torreta.length > 0,
        P.torreta.filter((d) => d.que === 'persona').length + ' de ' + P.torreta.length + ' dan');
    const o = { x: sitio.x, y: Armas.OJOS, z: sitio.z };
    for (let k = 0; k < 8 && !P.peligros.some((m) => m.id === tor.id && m.que === 'rota'); k++) {
        manda(P, { type: 'c_mano_dispara', ox: o.x, oy: o.y, oz: o.z, dx: tor.px - o.x, dy: tor.py - o.y, dz: tor.pz - o.z });
        await espera(Armas.ARMAS.blaster.cadencia * 1000 + 80);
    }
    await hasta(() => P.peligros.some((m) => m.id === tor.id && m.que === 'rota'), 1000);
    comprueba('  y se rompe a tiros', P.peligros.some((m) => m.id === tor.id && m.que === 'rota'));
    const n0 = P.torreta.length;
    await espera(2000);
    comprueba('  rota ya no dispara', P.torreta.length === n0);
    await sale();
    await entra();

    // --- Vacio ---
    const vac = desc.peligros.find((h) => h.tipo === 'vacio');
    const cv = desc.celdas[vac.celda];
    const dentro = { x: cv.x * C + 2.2 * DX[cv.puertas.findIndex(Boolean)], z: cv.z * C + 2.2 * DZ[cv.puertas.findIndex(Boolean)] };
    const saludAntes = P.salud.length;
    pon(P, dentro.x, dentro.z);
    await hasta(() => P.avisos.length > 0, 2000);
    await espera(300);
    comprueba('sin presion se pone el parche del traje', P.avisos.length > 0 && cuenta(P, 'parche_traje') === 0,
        P.avisos.length ? P.avisos[0].texto : '');
    await espera(1500);
    comprueba('  y con el traje sellado no quita vida', danoDe(P, 'El vacío').length === 0 && P.salud.length === saludAntes);
    comprueba('  (el HUD cuenta lo que le queda)', P.ultimo.s_estacion_estado.zonas[P.yo]
        && P.ultimo.s_estacion_estado.zonas[P.yo].sello > 0 && P.ultimo.s_estacion_estado.zonas[P.yo].sello <= 60, JSON.stringify(P.ultimo.s_estacion_estado.zonas[P.yo]));

    P.ws.close();
    await espera(800);
    await mata(s);
    // Sin parche: el vacio muerde. Otro piloto, sin nada en la mochila.
    s = arranca(); await listo(PUERTO);
    const Q = await piloto('Descuidado');
    Q.ws.close();
    await espera(800);
    await mata(s);
    // Despues de apagarlo: la ficha nueva se guarda al desconectar.
    const pj2 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const tq = Object.keys(pj2.jugadores).find((k) => pj2.jugadores[k].name === 'Descuidado');
    Object.assign(pj2.jugadores[tq], { systemId: MUNDO.INICIO, x: 20000, y: 0, z: 100 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj2));
    s = arranca(); await listo(PUERTO);
    const R = await piloto('Descuidado');
    manda(R, { type: 'c_estacion_entra', evId: 'ev_pel' });
    await hasta(() => R.ultimo.s_estacion, 4000);
    pon(R, dentro.x, dentro.z);
    await hasta(() => danoDe(R, 'El vacío').length > 0, 3000);
    comprueba('sin parche, el vacio quita vida', danoDe(R, 'El vacío').length > 0,
        danoDe(R, 'El vacío').length ? 'salud ' + danoDe(R, 'El vacío').slice(-1)[0].salud : '');
    comprueba('  y lo que se abrio sigue abierto tras el reinicio', R.ultimo.s_estacion
        && R.ultimo.s_estacion.puertasAbiertas.includes(puerta.id) && R.ultimo.s_estacion.peligrosFuera.includes(tor.id));

    R.ws.close();
    await espera(800);
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e2) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
