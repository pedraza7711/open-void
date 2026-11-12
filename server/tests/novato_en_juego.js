/**
 * LAS AYUDAS AL PILOTO NUEVO CONTRA UN SERVIDOR DE VERDAD
 *
 *     node server/tests/novato_en_juego.js
 *
 * Levanta un servidor propio (datos temporales, NAVES_NOVATO=1) y prueba lo
 * que el banco de unidad (tests/novato.js) no ve: que la cuenta recien
 * registrada recibe la guia, que un paso del cliente la avanza, que al morir
 * conserva la carga, que un pirata no le dispara (y con las ayudas
 * apagadas, si), el canal Ayuda con la marca 🌱, las gracias y la busqueda
 * del material mas cercano.
 */
const { spawn } = require('child_process');
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await espera(100); }
    return !!cond();
}

function arranca(puerto, novato) {
    const datos = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_novato_juego_'));
    const s = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(puerto), NAVES_DATA: datos, NAVES_NOVATO: novato,
            NAVES_TEST_MUERTE: '1', NAVES_TEST_CAJAS: '1', NAVES_DIRECTOR: '0',
            NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    s.log = '';
    s.stdout.on('data', (d) => { s.log += d; });
    s.stderr.on('data', (d) => { s.log += d; });
    return s;
}
function mata(s) {
    return new Promise((r) => { const t = setTimeout(r, 4000); s.on('exit', () => { clearTimeout(t); setTimeout(r, 300); }); s.kill(); });
}

function conecta(puerto, nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + puerto);
        const st = { ws, nombre, id: null, msgs: [], yo: null, autenticado: false };
        ws.on('message', (raw) => {
            const d = JSON.parse(raw);
            st.msgs.push(d);
            if (d.type === 's_init') {
                st.id = d.playerId;
                ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'clave_' + nombre }));
            } else if (d.type === 's_system_changed') {
                st.sistema = d.systemId;
            } else if (d.type === 's_salto' && d.estado === 'listo') {
                // Cargado el motor de salto: se tira de la palanca enseguida.
                ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            } else if (d.type === 's_auth_success') {
                st.autenticado = true;
                resolve(st);
            } else if (d.type === 's_world_state') {
                const yo = (d.ships || []).find((s) => s.id === st.id);
                if (yo) {
                    // Lo mas bajo que ha llegado cada barra desde la ultima marca (golpes).
                    if (st.min) for (const k of ['shield', 'armor', 'hull']) st.min[k] = Math.min(st.min[k], yo[k]);
                    st.yo = yo;
                }
            }
        });
        ws.on('error', reject);
    });
}
const manda = (c, o) => c.ws.send(JSON.stringify(o));
// El sistema de inicio es de alta seguridad: sin piratas. Las pruebas del pirata
// van al sistema mas cercano que tenga uno (saltando con la palanca, como un jugador).
const M = require('./_mundo');
const PIRATAS = M.buscaSistema((e) => e.faccion === 'pirata', M.Galaxia.RANGO_SALTO);
const PIRATA = PIRATAS.entidad;
async function saltaAlPirata(c) {
    manda(c, { type: 'c_salto', destino: PIRATAS.sistema });
    await hasta(() => c.sistema === PIRATAS.sistema, 40000);
    await espera(1500);
    manda(c, { type: 'c_prueba_tp', x: PIRATA.x, y: PIRATA.y, z: PIRATA.z - 120 });
}
const ultimo = (c, f) => [...c.msgs].reverse().find(f);

(async () => {
    const PUERTO = 8131;
    let srv = arranca(PUERTO, '1');
    await listo(PUERTO);

    console.log('--- Cuenta nueva ---');
    const a = await conecta(PUERTO, 'Nuevita');
    await hasta(() => ultimo(a, (m) => m.type === 's_novato' && m.estado), 3000);
    const est = (ultimo(a, (m) => m.type === 's_novato' && m.estado) || {}).estado || {};
    comprueba('recibe la guía activa, en el primer paso', est.guia === 'activa' && est.paso === 'mandos', est.guia + ' ' + est.paso);
    comprueba('con 7 pasos y 23 hitos', (est.pasos || []).length === 7 && (est.hitos || []).length === 23);
    comprueba('y es novata', est.novato === true && est.minutosProteccion > 0, String(est.minutosProteccion));

    a.msgs.length = 0;
    manda(a, { type: 'c_novato_paso', id: 'mandos' });
    await hasta(() => ultimo(a, (m) => m.type === 's_novato' && m.estado), 3000);
    const est2 = (ultimo(a, (m) => m.type === 's_novato' && m.estado) || {}).estado || {};
    comprueba('sentarse (lo dice el cliente) avanza la guía', est2.paso === 'primer_vuelo', est2.paso);

    console.log('');
    console.log('--- Morir protegido ---');
    manda(a, { type: 'c_prueba_dote', mineral: { Feldespato: 7 } });
    await hasta(() => ultimo(a, (m) => m.type === 's_prueba_dote'), 3000);
    a.msgs.length = 0;
    manda(a, { type: 'c_test_kill' });
    await hasta(() => ultimo(a, (m) => m.type === 's_you_died'), 4000);
    const aviso = (ultimo(a, (m) => m.type === 's_novato' && m.aviso) || {}).aviso || {};
    comprueba('al morir se le explica que conserva la carga', /conservas tu carga/.test(aviso.texto || ''), aviso.titulo);
    comprueba('no se crea contenedor con su carga', !ultimo(a, (m) => m.type === 's_contenedor_aviso' && /contenedor/.test(m.texto || '')));
    await hasta(() => ultimo(a, (m) => m.type === 's_respawn'), 20000);
    await espera(800);
    comprueba('y reaparece con su mineral', a.yo && (a.yo.cargoHold || {}).Feldespato === 7, JSON.stringify(a.yo && a.yo.cargoHold));

    console.log('');
    console.log('');
    console.log('--- Canal Ayuda, marca y gracias ---');
    const b = await conecta(PUERTO, 'Otronovato');
    await espera(500);
    manda(a, { type: 'c_chat', canal: 'ayuda', texto: '¿Dónde se vende el Feldespato?' });
    await hasta(() => ultimo(b, (m) => m.type === 's_chat' && m.canal === 'ayuda'), 3000);
    const msg = ultimo(b, (m) => m.type === 's_chat' && m.canal === 'ayuda') || {};
    comprueba('el canal Ayuda le llega al otro', msg.texto === '¿Dónde se vende el Feldespato?');
    comprueba('con la marca de novato', msg.novato === true);
    manda(a, { type: 'c_novato_gracias', nombre: 'Otronovato' });
    await hasta(() => ultimo(a, (m) => m.type === 's_novato_gracias'), 3000);
    const gr = ultimo(a, (m) => m.type === 's_novato_gracias') || {};
    comprueba('las gracias a otro novato no valen', gr.ok === false && /también es nuevo/.test(gr.motivo || ''), gr.motivo);

    console.log('');
    console.log('--- Buscar el material más cercano ---');
    manda(a, { type: 'c_novato_busca', material: 'Feldespato' });
    await hasta(() => ultimo(a, (m) => m.type === 's_novato_busca'), 3000);
    const bu = ultimo(a, (m) => m.type === 's_novato_busca') || {};
    comprueba('Feldespato en el sistema de inicio: un sitio, con su posición', bu.ok && /Feldespato/.test(bu.nombre) && Number.isFinite(bu.x), bu.nombre + ' a ' + bu.dist + ' m');
    manda(a, { type: 'c_novato_busca', material: 'Helio-3' });
    await hasta(() => ultimo(a, (m) => m.type === 's_novato_busca' && m.material === 'Helio-3'), 3000);
    const bh = ultimo(a, (m) => m.type === 's_novato_busca' && m.material === 'Helio-3') || {};
    comprueba('Helio-3 sin gaseoso en el inicio: dice a dónde saltar', bh.ok === false && /años luz/.test(bh.motivo || ''), bh.motivo);

    console.log('');
    console.log('--- Un pirata no le dispara ---');
    await saltaAlPirata(a);
    comprueba('salta al sistema del pirata', a.sistema === PIRATAS.sistema, PIRATAS.sistema + ', ' + PIRATA.name);
    await espera(1000);
    a.min = { shield: a.yo.shield, armor: a.yo.armor, hull: a.yo.hull };
    const antesA = Object.assign({}, a.min);
    await espera(9000);
    comprueba('a 120 m del pirata, ni un rasguño', a.min.shield >= antesA.shield - 0.5 && a.min.armor >= antesA.armor && a.min.hull >= antesA.hull,
        'escudo ' + antesA.shield + '→' + a.min.shield + ', blindaje ' + antesA.armor + '→' + a.min.armor);

    a.ws.close(); b.ws.close();
    await mata(srv);

    console.log('');
    console.log('--- Con las ayudas apagadas, el pirata sí dispara ---');
    srv = arranca(PUERTO + 1, '0');
    await listo(PUERTO + 1);
    const c = await conecta(PUERTO + 1, 'Sinayuda');
    await espera(800);
    const ec = (ultimo(c, (m) => m.type === 's_novato' && m.estado) || {}).estado || {};
    comprueba('la cuenta nueva entra sin guía', ec.guia === 'hecha' && ec.novato === false, ec.guia);
    await hasta(() => c.yo, 5000);
    await saltaAlPirata(c);
    await espera(1000);
    c.min = { shield: c.yo.shield, armor: c.yo.armor, hull: c.yo.hull };
    const antesC = Object.assign({}, c.min);
    const dañado = await hasta(() => c.min.shield < antesC.shield - 0.5 || c.min.armor < antesC.armor || c.min.hull < antesC.hull, 15000);
    comprueba('el mismo pirata le ataca', dañado, 'escudo ' + antesC.shield + '→' + c.min.shield);
    c.ws.close();
    await mata(srv);

    console.log('');
    console.log(fallos ? 'FALLOS: ' + fallos : 'TODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.log('ERROR ' + e.stack); process.exit(1); });
