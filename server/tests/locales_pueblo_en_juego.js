/**
 * LA CANTINA Y LA TIENDA DE LOS PUEBLOS CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/locales_pueblo_en_juego.js
 *
 * Un piloto a pie en el pueblo del puerto industrial del planeta del inicio (_mundo.js):
 *   - lejos de la tienda el chatarrero no atiende; dentro (y en el mostrador de la calle) si;
 *   - compra un botiquin (cobra lo de la tabla) y se lo revende (a la mitad de su valor);
 *     el botin lo paga por encima de su valor;
 *   - la cantina: desde la tienda no se entra; dentro si, y entonces se juega a la tragaperras
 *     (no a la ruleta: los pueblos no tienen); al salir andando deja de estar en la cantina.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const Chatarrero = require('../chatarrero.js');
const Objetos = require('../objetos.js');

const PUERTO = 8131;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_locales_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_CANTINA_EXHIBICION_S: '0', NAVES_CARRERA_EXHIBICION_S: '0' }),
    cwd: RAIZ, stdio: ['ignore', process.env.VER ? 'inherit' : 'ignore', 'inherit'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});

function conecta(nombre, clave) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', cola: [], inv: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_world_state') return;
            if (m.type === 's_inventario') st.inv = m;
            st.cola.push(m);
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.yo) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 8000) { clearInterval(mira); reject(new Error('sin s_init')); }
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
    console.log('--- Precios (puro) ---');
    comprueba('el botin lo paga por encima de su valor', Chatarrero.pagaPor('nucleo_datos') > Objetos.CATALOGO.nucleo_datos.valor,
        `${Chatarrero.pagaPor('nucleo_datos')} > ${Objetos.CATALOGO.nucleo_datos.valor}`);
    comprueba('lo demas, a la mitad', Chatarrero.pagaPor('botiquin') === Math.round(Objetos.CATALOGO.botiquin.valor * 0.5));
    comprueba('las llaves no las quiere', Chatarrero.pagaPor('llave_nivel_1') === 0);
    for (const [id, o] of Object.entries(Chatarrero.OFERTAS)) {
        comprueba(`${id}: vender lo comprado no da dinero`, Chatarrero.pagaPor(o.objeto) * o.n < o.precio, `${Chatarrero.pagaPor(o.objeto) * o.n} < ${o.precio}`);
    }

    const MUNDO = require('./_mundo');
    const planeta = MUNDO.PRINCIPAL;
    const C = [planeta.x, planeta.y, planeta.z];
    const ps = Puestos.generaPuestos(planeta, MUNDO.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const puesto = ps.find((p) => p.tipo === 'puerto_industrial');
    const locales = Puestos.localesDe(puesto);
    const tienda = locales.find((l) => l.tipo === 'tienda');
    const cantina = locales.find((l) => l.tipo === 'cantina');
    comprueba('el pueblo tiene cantina y tienda', !!tienda && !!cantina, locales.map((l) => l.tipo).join(','));
    const mundo = (x, y, z) => { const q = Puestos.aPlaneta(puesto, x, y, z); return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z }; };
    const en = (l, dx = 0, dz = 0) => mundo(l.x + dx, l.y + 1.0, l.z + dz);
    const pose = (c, p) => c.ws.send(JSON.stringify({ type: 'c_foot_pose', x: p.x, y: p.y, z: p.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz }));

    // Primero se crea el piloto y se le dan creditos en su ficha (como tragaperras_en_juego.js).
    let s = arranca();
    for (let i = 0; i < 120 && !fs.existsSync(path.join(DATOS, 'circuitos.json')); i++) await espera(500);
    let a;
    try { a = await conecta('Chatarrera', 'LocalesBanco123'); } catch (e) { await espera(2000); a = await conecta('Chatarrera', 'LocalesBanco123'); }
    a.ws.close();
    await espera(800);
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    for (const j of Object.values(pj.jugadores)) j.credits = 5000;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    s = arranca(); await listo(PUERTO);
    try { a = await conecta('Chatarrera', 'LocalesBanco123'); } catch (e) { await espera(2000); a = await conecta('Chatarrera', 'LocalesBanco123'); }
    const lejos = mundo(0, 1, -30);
    a.ws.send(JSON.stringify({ type: 'c_disembark', x: lejos.x, y: lejos.y, z: lejos.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz }));
    await espera(300);

    console.log('--- La tienda ---');
    let r = await pide(a, { type: 'c_chatarrero' }, 's_chatarrero');
    comprueba('lejos de la tienda no atiende', r && !r.aqui);
    r = await pide(a, { type: 'c_chatarrero_compra', id: 'botiquin' }, 's_chatarrero');
    comprueba('...ni vende', r && r.resultado && !r.resultado.ok, r && r.resultado && r.resultado.motivo);
    pose(a, en(tienda)); await espera(150);
    r = await pide(a, { type: 'c_chatarrero' }, 's_chatarrero');
    comprueba('dentro de la tienda atiende', r && r.aqui && r.puestoId === puesto.id && r.ofertas.length === Object.keys(Chatarrero.OFERTAS).length);
    const antes = r.credits;
    r = await pide(a, { type: 'c_chatarrero_compra', id: 'botiquin' }, 's_chatarrero');
    comprueba('compra un botiquin', r.resultado.ok && r.credits === antes - Chatarrero.OFERTAS.botiquin.precio, `${antes} -> ${r.credits}`);
    const hueco = r.compra.find((x) => x.id === 'botiquin');
    comprueba('...y le ofrece comprarlo a la mitad', hueco && hueco.unidad === Chatarrero.pagaPor('botiquin'), JSON.stringify(hueco));
    const n0 = hueco.n;
    const c0 = r.credits;
    r = await pide(a, { type: 'c_chatarrero_vende', hueco: hueco.hueco, n: 1 }, 's_chatarrero');
    comprueba('se lo vende', r.resultado.ok && r.credits === c0 + Chatarrero.pagaPor('botiquin'), `${c0} -> ${r.credits}`);
    const queda = r.compra.find((x) => x.id === 'botiquin');
    comprueba('...y sale de la mochila', (queda ? queda.n : 0) === n0 - 1);
    r = await pide(a, { type: 'c_chatarrero_vende', hueco: 999 }, 's_chatarrero');
    comprueba('un hueco que no existe, no', !r.resultado.ok, r.resultado.motivo);
    r = await pide(a, { type: 'c_chatarrero_compra', id: 'rifle_precision' }, 's_chatarrero');
    comprueba('lo que no tiene, no', !r.resultado.ok, r.resultado.motivo);
    // Desde la calle, delante del mostrador (la fachada mira a -Z del marco de la pieza)
    const giro = [[0, -1], [1, 0], [0, 1], [-1, 0]][tienda.r % 4];
    pose(a, en(tienda, giro[0] * 4.6, giro[1] * 4.6)); await espera(150);
    r = await pide(a, { type: 'c_chatarrero' }, 's_chatarrero');
    comprueba('desde la calle, por el mostrador, tambien', r && r.aqui);

    console.log('--- La cantina ---');
    r = await pide(a, { type: 'c_cantina_entra', puestoId: puesto.id }, 's_cantina');
    comprueba('desde la tienda no se entra en la cantina', r && !r.ok, r && r.motivo);
    pose(a, en(cantina, 1.0, 1.0)); await espera(150);
    r = await pide(a, { type: 'c_cantina_entra', puestoId: puesto.id }, 's_cantina');
    comprueba('dentro, si', r && r.ok && r.ciudadId === 'pueblo_' + puesto.id, r && r.ciudadId);
    r = await pide(a, { type: 'c_tragaperras_info', maquina: 0 }, 's_tragaperras_info');
    comprueba('se juega a la tragaperras', r && r.bote !== undefined, r ? 'bote ' + r.bote : 'sin respuesta');
    r = await pide(a, { type: 'c_ruleta_mesa' }, 's_ruleta_respuesta', 1500);
    comprueba('no hay ruleta', !r || !r.ok, r ? r.motivo : 'sin mesa');
    pose(a, lejos); await espera(150);
    r = await pide(a, { type: 'c_tragaperras_tira', maquina: 0, apuesta: 1, lineas: 1 }, 's_tragaperras_respuesta');
    comprueba('al salir andando ya no se juega', r && !r.ok && r.motivo === 'fuera', r && r.motivo);

    a.ws.close();
    await mata(s);
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(1); });
