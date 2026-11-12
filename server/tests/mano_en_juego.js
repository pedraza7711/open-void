/**
 * ARMAS DE MANO, SALUD Y MUERTE A PIE, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/mano_en_juego.js
 *
 * armas_mano.js ya prueba la geometria (tests/armas_mano.js). Aqui, dos
 * pilotos dentro de la misma estacion: el kit inicial, recargar desde la
 * mochila, la cadencia, que el disparo lo ven los dos y choca con las
 * paredes, que en cooperativo no hay fuego amigo, y -con NAVES_TEST_PVP=1,
 * en un segundo arranque- el daño, el botiquin, caer, la bolsa con lo que
 * llevaba y recogerla.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
const Armas = require('../armas_mano.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const PUERTO = 8092;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_mano_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const arranca = (env) => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_SIN_ENEMIGOS: '1' }, env || {}),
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
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoMano1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, yo: '', ultimo: {}, disparos: [], saludes: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoMano1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_mano_disparo') p.disparos.push(m);
            if (m.type === 's_pie_salud') p.saludes.push(m.salud);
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
const pose = (p, x, z, hx, hz) => manda(p, { type: 'c_foot_pose', x, y: 0, z, headingX: hx, headingY: 0, headingZ: hz, upX: 0, upY: 1, upZ: 0 });
// A dispara desde sus ojos hacia (dx, dz), un poco hacia abajo: al pecho de
// quien este a 3 m (a la altura de los ojos seria a la cabeza, que dobla).
const dispara = (p, x, z, dx, dz) => manda(p, { type: 'c_mano_dispara', ox: x, oy: Armas.OJOS, oz: z, dx, dy: -0.13 * Math.hypot(dx, dz), dz });

async function entran(A, B) {
    manda(A, { type: 'c_estacion_entra', evId: 'ev_mano' });
    manda(B, { type: 'c_estacion_entra', evId: 'ev_mano' });
    await hasta(() => A.ultimo.s_estacion && B.ultimo.s_estacion && A.ultimo.s_mano_estado, 4000);
    return A.ultimo.s_estacion.desc.entrada;
}

(async () => {
    // --- Sembrar dos pilotos junto a una estacion; B lleva dos botiquines ---
    let s = arranca(); await listo(PUERTO);
    const tA = await token('Tirador_A');
    const tB = await token('Blanco_B');
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    Object.assign(pj.jugadores[tA], { systemId: MUNDO.INICIO, x: 20000, y: 0, z: 100 });
    Object.assign(pj.jugadores[tB], { systemId: MUNDO.INICIO, x: 20040, y: 0, z: 100,
        inventario: { huecos: [{ id: 'botiquin', n: 2 }, { id: 'nucleo_datos', n: 3 }], equipado: { arma: null, cargador: 0 }, kit: false } });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    const ahora = Date.now();
    const r = Eventos.valida({ id: 'ev_mano', tipo: 'derelicto', sistema: MUNDO.INICIO, recurso: 'Feldespato',
        x: 20000, y: 0, z: 0, nivel: 1, semilla: 99, impacto: 0, inicio: ahora - 5000,
        duracionEfectoMs: 60 * 60 * 1000, duracionRecuperacionMs: 0, texto: 'x', anunciado: true }, ahora);
    fs.writeFileSync(path.join(DATOS, 'eventos.json'), JSON.stringify({ version: 1, eventos: [r.evento] }));

    // ===================== Sin fuego amigo =====================
    console.log('--- Cooperativo (sin fuego amigo) ---');
    s = arranca(); await listo(PUERTO);
    let A = await piloto('Tirador_A');
    let B = await piloto('Blanco_B');
    const e = await entran(A, B);
    const est = A.ultimo.s_mano_estado;
    comprueba('el kit inicial: pistola en la mano', est.arma === 'pistola_ligera', JSON.stringify(est));
    comprueba('  con el cargador vacio y 36 celulas en la mochila', est.cargador === 0 && est.reserva === 36);

    pose(A, e.px, e.pz, 0, 1);
    await espera(150);
    dispara(A, e.px, e.pz, 0, 1);
    await espera(400);
    comprueba('sin carga no dispara', A.disparos.length === 0);
    manda(A, { type: 'c_mano_recarga' });
    await hasta(() => A.ultimo.s_mano_estado.cargador === 12, 2000);
    comprueba('recargar mete 12 celulas de la mochila en el arma', A.ultimo.s_mano_estado.cargador === 12
        && A.ultimo.s_mano_estado.reserva === 24, JSON.stringify(A.ultimo.s_mano_estado));
    dispara(A, e.px, e.pz, 0, 1);
    await espera(300);
    comprueba('recargando no dispara', A.disparos.length === 0);
    await espera(1300);

    // Hacia la compuerta de la esclusa, a 1,85 m: pared.
    dispara(A, e.px, e.pz, 0, -1);
    await hasta(() => A.disparos.length > 0 && B.disparos.length > 0, 2000);
    const d0 = A.disparos[0];
    comprueba('el disparo lo ven los dos', A.disparos.length === 1 && B.disparos.length === 1);
    comprueba('  y choca con la pared de la compuerta', d0 && d0.que === 'pared' && Math.abs(d0.fin.z - d0.o.z) < 2.3,
        d0 ? 'acaba a ' + Math.abs(d0.fin.z - d0.o.z).toFixed(2) + ' m' : '');
    // Una rafaga pegada: la cadencia deja pasar uno.
    A.disparos = [];
    await espera(Armas.ARMAS.pistola_ligera.cadencia * 1000 + 100);
    for (let k = 0; k < 5; k++) dispara(A, e.px, e.pz, 0, -1);
    await espera(500);
    comprueba('la cadencia no deja disparar mas rapido', A.disparos.length === 1, A.disparos.length + ' de 5');

    // B justo delante de A: sin fuego amigo el disparo le atraviesa.
    pose(B, e.px, e.pz + 3, 0, -1);
    await espera(400);
    A.disparos = [];
    dispara(A, e.px, e.pz, 0, 1);
    await espera(500);
    comprueba('en cooperativo no hay fuego amigo', A.disparos.length === 1 && A.disparos[0].que !== 'persona'
        && B.saludes.length === 0, A.disparos[0] ? A.disparos[0].que : '');
    A.ws.close(); B.ws.close();
    await espera(800);
    await mata(s);

    // ===================== Con fuego amigo =====================
    console.log('');
    console.log('--- Con NAVES_TEST_PVP=1: daño, botiquin, caer y la bolsa ---');
    s = arranca({ NAVES_TEST_PVP: '1' }); await listo(PUERTO);
    A = await piloto('Tirador_A');
    B = await piloto('Blanco_B');
    await entran(A, B);
    comprueba('el cargador se guardo entre visitas', A.ultimo.s_mano_estado.cargador >= 9,
        String(A.ultimo.s_mano_estado.cargador));
    pose(A, e.px, e.pz, 0, 1);
    pose(B, e.px, e.pz + 4, 0, -1);
    await espera(400);

    const tiro = async () => {
        const antes = A.disparos.length;
        dispara(A, e.px, e.pz, 0, 1);
        await hasta(() => A.disparos.length > antes, 1500);
        await espera(Armas.ARMAS.pistola_ligera.cadencia * 1000 + 60);
        return A.disparos[A.disparos.length - 1];
    };
    const t1 = await tiro();
    await tiro();
    comprueba('el disparo da en B', t1 && t1.que === 'persona' && t1.id === B.yo, t1 ? t1.que : '');
    comprueba('  y le quita vida', B.ultimo.s_pie_salud && B.ultimo.s_pie_salud.salud === 100 - 2 * 18,
        JSON.stringify(B.saludes));

    // B se cura: +40 en 3 s, con tope en 100.
    const hueco = B.ultimo.s_inventario.inv.huecos.findIndex((h) => h && h.id === 'botiquin');
    manda(B, { type: 'c_inv_usa', hueco });
    await espera(3500);
    comprueba('el botiquin cura', B.ultimo.s_pie_salud.salud === 100, String(B.ultimo.s_pie_salud.salud));
    comprueba('  y gasta uno', B.ultimo.s_inventario.inv.huecos[hueco].n === 1);

    // Y cae: seis disparos de 18.
    for (let k = 0; k < 8 && !B.ultimo.s_pie_muerto; k++) {
        if (A.ultimo.s_mano_estado.cargador === 0) {
            manda(A, { type: 'c_mano_recarga' });
            await espera(Armas.ARMAS.pistola_ligera.recarga * 1000 + 200);
        }
        await tiro();
    }
    await hasta(() => B.ultimo.s_estacion_fuera, 2000);
    comprueba('B cae', !!B.ultimo.s_pie_muerto && B.ultimo.s_pie_muerto.por === 'Tirador_A');
    comprueba('  y vuelve a su cabina', B.ultimo.s_estacion_fuera && B.ultimo.s_estacion_fuera.motivo === 'muerte');
    await hasta(() => A.ultimo.s_estacion_bolsas, 2000);
    const bolsas = A.ultimo.s_estacion_bolsas ? A.ultimo.s_estacion_bolsas.bolsas : [];
    const bolsa = bolsas[0];
    comprueba('deja una bolsa con lo que llevaba', bolsa && bolsa.dueno === 'Blanco_B'
        && bolsa.cosas.some((c) => c.id === 'nucleo_datos'), bolsa ? JSON.stringify(bolsa.cosas) : 'ninguna');
    const invB = B.ultimo.s_inventario.inv;
    // Menos un cargador de celulas: sin ellas volveria a por la bolsa sin poder disparar.
    const restoB = invB.huecos.filter(Boolean);
    comprueba('  su mochila queda vacia salvo un cargador de celulas, y conserva el arma',
        restoB.length === 1 && restoB[0].id === 'celula_energia' && restoB[0].n === Armas.ARMAS.pistola_ligera.cargador
        && invB.equipado.arma === 'pistola_ligera', JSON.stringify(restoB));
    const celBolsa = bolsa ? bolsa.cosas.filter((c) => c.id === 'celula_energia').reduce((s, c) => s + c.n, 0) : 0;
    comprueba('  y el resto de las celulas va a la bolsa', celBolsa > 0, celBolsa + ' en la bolsa');

    // A la recoge.
    pose(A, bolsa.px, bolsa.pz - 1, 0, 1);
    await espera(300);

    // Antes, revisarla: mirar dentro, coger una sola cosa y dejar algo.
    A.ultimo.s_bolsa = null;
    manda(A, { type: 'c_bolsa_mira', bolsaId: bolsa.id });
    await hasta(() => A.ultimo.s_bolsa, 2000);
    const vista = A.ultimo.s_bolsa || {};
    comprueba('[E] abre la bolsa y se ve lo de dentro', vista.ok && vista.dueno === 'Blanco_B'
        && vista.cosas.length === bolsa.cosas.length, JSON.stringify(vista.cosas));
    const iNucleo = (vista.cosas || []).findIndex((c) => c.id === 'nucleo_datos');
    A.ultimo.s_bolsa = null;
    manda(A, { type: 'c_bolsa_toma', bolsaId: bolsa.id, idx: iNucleo });
    await hasta(() => A.ultimo.s_bolsa, 2000);
    comprueba('  coger solo el núcleo de datos', A.ultimo.s_bolsa && !A.ultimo.s_bolsa.cosas.some((c) => c.id === 'nucleo_datos')
        && A.ultimo.s_inventario.inv.huecos.some((h) => h && h.id === 'nucleo_datos'), JSON.stringify(A.ultimo.s_bolsa && A.ultimo.s_bolsa.cosas));
    const iDeja = A.ultimo.s_inventario.inv.huecos.findIndex((h) => h && h.id === 'nucleo_datos');
    A.ultimo.s_bolsa = null;
    manda(A, { type: 'c_bolsa_deja', bolsaId: bolsa.id, hueco: iDeja });
    await hasta(() => A.ultimo.s_bolsa, 2000);
    comprueba('  y volver a dejarlo en la bolsa', A.ultimo.s_bolsa && A.ultimo.s_bolsa.cosas.some((c) => c.id === 'nucleo_datos')
        && !A.ultimo.s_inventario.inv.huecos[iDeja]);
    pose(A, bolsa.px + 30, bolsa.pz, 0, 1);
    await espera(300);
    A.ultimo.s_bolsa = null;
    manda(A, { type: 'c_bolsa_toma', bolsaId: bolsa.id, idx: 0 });
    await hasta(() => A.ultimo.s_bolsa, 2000);
    comprueba('  lejos de la bolsa no se coge nada', A.ultimo.s_bolsa && !A.ultimo.s_bolsa.ok && A.ultimo.s_bolsa.razon === 'Demasiado lejos.');
    pose(A, bolsa.px, bolsa.pz - 1, 0, 1);
    await espera(300);

    manda(A, { type: 'c_estacion_bolsa', bolsaId: bolsa.id });
    await hasta(() => A.ultimo.s_estacion_bolsas && A.ultimo.s_estacion_bolsas.bolsas.length === 0, 2000);
    comprueba('A recoge la bolsa', A.ultimo.s_estacion_bolsas.bolsas.length === 0);
    comprueba('  y se queda con lo de dentro', A.ultimo.s_inventario.inv.huecos.some((h) => h && h.id === 'nucleo_datos'));

    A.ws.close(); B.ws.close();
    await espera(800);
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e2) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
