/**
 * CAJAS FISICAS CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/cajas_en_juego.js
 *
 * Un piloto a pie en el muelle de un puesto del planeta del inicio levanta cajas,
 * las mete en la bodega de su nave, las apila y las amarra. Se comprueba lo
 * que el servidor NO debe dejar pasar -coger de lejos, dos a la vez, cajas
 * ajenas, apilar sobre una fragil, pasar del techo o del peso, levantar una
 * amarrada o una que tiene otra encima- y que una caja nunca se duplica ni se
 * pierde: ni al reiniciar el servidor, ni al desconectarse con ella en brazos.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');

const PUERTO = 8101;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cajas_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function arranca() {
    return spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, {
            PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1', NAVES_TEST_CAJAS: '1',
        }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
}
function mata(s) {
    return new Promise((res) => {
        const plazo = setTimeout(res, 4000);
        s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        s.kill();
    });
}

function conecta(nombre, clave) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', cola: [], cajas: null, ifcs: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_cajas') st.cajas = m.cajas;
            if (m.type === 's_world_state') {
                const yo = (m.ships || []).find((x) => x.id === st.yo);
                if (yo && yo.ifcs) st.ifcs = yo.ifcs;
                return;
            }
            st.cola.push(m);
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.yo && st.cajas) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 6000) { clearInterval(mira); reject(new Error('sin s_init / s_cajas')); }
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

const coge = (c, id) => pide(c, { type: 'c_caja_coge', id }, 's_caja_result');
const coloca = (c, x, z, giro = 0) => pide(c, { type: 'c_caja_coloca', x, z, giro }, 's_caja_result');
const amarra = (c, id, on) => pide(c, { type: 'c_caja_amarra', id, on }, 's_caja_result');

(async () => {
    // Desde el wipe del 15/10/2026 TODOS los puestos son pueblos (pueblos.js):
    // sin cubierta, el suelo es la plaza allanada. Por defecto, el puerto
    // industrial del planeta del inicio.
    // PUEBLO=nieve: un pueblo de la nieve (pueblos_nieve.js) del planeta helado
    // mas cercano al inicio (en el de inicio, una de sus lunas).
    const M = require('./_mundo');
    const enNieve = process.env.PUEBLO === 'nieve';
    // PUEBLO=exotico: un pueblo de pantano (pueblos_exotico.js) del planeta exotico mas cercano
    const enExotico = process.env.PUEBLO === 'exotico';
    // PUEBLO=mar: el mercado flotante (pueblos_mar.js) del planeta con mar mas cercano
    const enMar = process.env.PUEBLO === 'mar';
    const enPueblo = true;
    const puestosDe = (p) => Puestos.generaPuestos(p, M.ciudades(p), Cities.generateDeposits(p), Cities.generatePOIs(p));
    const planeta = enNieve ? M.buscaPlaneta((p) => M.familia(p) === 'helado' && puestosDe(p).some((q) => q.estilo === 'nieve'))
        : enExotico ? M.buscaPlaneta((p) => M.familia(p) === 'exotico' && puestosDe(p).some((q) => q.estilo === 'exotico'))
        : enMar ? M.buscaPlaneta((p) => puestosDe(p).some((q) => q.estilo === 'mar'))
        : M.PRINCIPAL;
    const C = [planeta.x, planeta.y, planeta.z];
    const ps = puestosDe(planeta);
    const puesto = enNieve ? ps.find((p) => p.estilo === 'nieve')
        : enExotico ? ps.find((p) => p.estilo === 'exotico')
        : enMar ? ps.find((p) => p.estilo === 'mar') : ps.find((p) => p.tipo === 'puerto_industrial');
    const m = Puestos.modelo(puesto);
    if (enPueblo) console.log(`(pueblo ${puesto.nombre}: ${m.piezas.length} piezas, ${m.ranuras.length} ranuras)`);
    // En un pueblo la y = 0 del marco es la cota del allanado; el suelo junto al
    // muelle es el de sus ranuras (el pale mide 0,14).
    const y0 = enPueblo ? m.ranuras[0].pos[1] - 0.14 : 0.0;
    const mundo = (x, y, z) => { const q = Puestos.aPlaneta(puesto, x, y + y0, z); return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z }; };
    const r1 = m.ranuras[0].pos;
    const junto = mundo(r1[0], 0.0, r1[2] + 1.4);
    const lejos = mundo(r1[0] + 30, 0.0, r1[2]);
    const pose = (c, p) => c.ws.send(JSON.stringify({ type: 'c_foot_pose', x: p.x, y: p.y, z: p.z, headingX: 0, headingY: 0, headingZ: 1, upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz }));

    let s = arranca(); await listo(PUERTO);
    let a = await conecta('Transportista', 'CajasBanco123');
    let b = await conecta('Ladron', 'CajasBanco123');
    if (enNieve || (enMar && planeta.systemId !== M.PRINCIPAL.systemId)) {
        // los dos pilotos, a Rens (las cajas solo se ven y se tocan en su sistema)
        const tokens = [a.st.token, b.st.token];
        a.ws.close(); b.ws.close();
        await mata(s);
        const ruta = path.join(DATOS, 'players.json');
        const pj = JSON.parse(fs.readFileSync(ruta, 'utf8'));
        for (const tk of tokens) Object.assign(pj.jugadores[tk], { systemId: planeta.systemId, x: lejos.x, y: lejos.y + 30, z: lejos.z });
        fs.writeFileSync(ruta, JSON.stringify(pj));
        s = arranca(); await listo(PUERTO);
        a = await conecta('Transportista', 'CajasBanco123');
        b = await conecta('Ladron', 'CajasBanco123');
    }
    // A pie, lejos del muelle.
    for (const c of [a, b]) {
        c.ws.send(JSON.stringify({ type: 'c_disembark', x: lejos.x, y: lejos.y, z: lejos.z, headingX: 0, headingY: 0, headingZ: 1, upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz }));
    }
    await espera(300);

    console.log('--- Cajas en el muelle ---');
    const siembra = await pide(a, { type: 'c_caja_prueba', puestoId: puesto.id, producto: 'componentes', talla: 'M', n: 3 }, 's_caja_prueba');
    const fragiles = await pide(a, { type: 'c_caja_prueba', puestoId: puesto.id, producto: 'muestras', talla: 'S', n: 1 }, 's_caja_prueba');
    const [c1, c2, c3] = siembra.ids;
    const f1 = fragiles.ids[0];
    comprueba('se siembran en ranuras distintas', siembra.ids.length === 3 && !!f1, siembra.ids.join(','));
    await espera(200);
    const vistas = (await pide(b, { type: 'c_cajas_pide' }, 's_cajas')).cajas;
    comprueba('las ve otro piloto del sistema (estan en el muelle)', vistas.filter((x) => x.ubicacion.tipo === 'muelle').length === 4,
        `${vistas.length} cajas`);
    comprueba('...pero no son suyas', vistas.every((x) => !x.mia));

    console.log('--- Levantar ---');
    let r = await coge(a, c1);
    comprueba('de lejos, no', !r.ok && r.motivo === 'lejos', r.motivo);
    pose(a, mundo(r1[0], 0.0, r1[2] + 1.0)); pose(b, mundo(r1[0], 0.0, r1[2] + 1.0));
    await espera(150);
    r = await coge(b, c1);
    comprueba('una caja ajena, no', !r.ok && r.motivo === 'no_es_tuya', r.motivo);
    r = await coge(a, c1);
    comprueba('de cerca, si', r.ok && r.caja.ubicacion.tipo === 'mano', r.motivo);
    r = await coge(a, c2);
    comprueba('dos a la vez, no', !r.ok && (r.motivo === 'manos_ocupadas' || r.motivo === 'lejos'), r.motivo);

    // La bodega de la Freelancer son dos zonas, una a cada banda del pasillo
    // central (x 0,9-13,3; z 0,8-3,5 y -3,5 a -0,8): la disposicion de la
    // prueba -pensada para la bodega del explorador antiguo- va en la de
    // estribor, a lo largo: x = 5 + z_antigua, z = x_antigua - 2,7; lo que
    // va al lado de la pila, 0,8 mas lejos (antes la pila resbalaba con la
    // nave posada; ahora no, ver "posada, la pila no resbala").
    console.log('--- A la bodega del scout (Freelancer: dos bandas de 0,9-13,3 x 0,8-3,5; a estribor desde 3,7, por la refineria, apilado hasta 3,3) ---');
    r = await coloca(a, 13.9, 2.2);
    comprueba('fuera de la bodega, no', !r.ok && r.motivo === 'fuera_de_la_bodega', r.motivo);
    r = await coloca(a, 5.0, 0.0);
    comprueba('en el pasillo, no', !r.ok && r.motivo === 'fuera_de_la_bodega', r.motivo);
    r = await coloca(a, 4.3, 2.2);
    comprueba('en el suelo de la bodega', r.ok && Math.abs(r.caja.ubicacion.y - 0.08) < 1e-6, r.ok ? `y ${r.caja.ubicacion.y}` : r.motivo);
    await espera(200);
    comprueba('el IFCS nota el peso', a.st.ifcs && a.st.ifcs.carga > 0.05, a.st.ifcs ? `carga ${a.st.ifcs.carga}` : 'sin ifcs');
    // El otro piloto, en el mismo sistema, la ve en la bodega de A (por su
    // rampa abierta, ShipController): con el id de la nave, y no como suya.
    const vista = b.st.cola.filter((m) => m.type === 's_caja_cambio' && m.caja.id === c1).pop();
    comprueba('el otro piloto ve la caja en la bodega de la nave de A', !!vista && vista.caja.ubicacion.tipo === 'bodega'
        && vista.caja.ubicacion.naveId === a.st.yo && !vista.caja.mia && !vista.caja.ubicacion.mia,
        vista ? JSON.stringify(vista.caja.ubicacion) : 'no le llego');
    // Segunda: encima de la primera
    pose(a, mundo(m.ranuras[1].pos[0], 0, m.ranuras[1].pos[2] + 1.0)); await espera(150);
    r = await coge(a, c2); comprueba('segunda caja', r.ok, r.motivo);
    r = await coloca(a, 4.3, 2.2);
    comprueba('se apila encima (la altura la pone el servidor)', r.ok && Math.abs(r.caja.ubicacion.y - 0.88) < 1e-6,
        r.ok ? `y ${r.caja.ubicacion.y}` : r.motivo);
    pose(a, mundo(m.ranuras[2].pos[0], 0, m.ranuras[2].pos[2] + 1.0)); await espera(150);
    r = await coge(a, c3); comprueba('tercera caja', r.ok, r.motivo);
    r = await coloca(a, 4.3, 2.2);
    comprueba('una tercera en la pila, si (caben cuatro medianas)', r.ok && Math.abs(r.caja.ubicacion.y - 1.68) < 1e-6,
        r.ok ? `y ${r.caja.ubicacion.y}` : r.motivo);
    r = await coge(a, c3); comprueba('y se vuelve a bajar de la pila', r.ok, r.motivo);
    r = await coloca(a, 6.3, 2.2);
    comprueba('al lado, en el suelo', r.ok && Math.abs(r.caja.ubicacion.y - 0.08) < 1e-6, r.motivo);

    a.ws.send(JSON.stringify({ type: 'c_cajas_pide' })); await espera(300);
    const pila = a.st.cajas.filter((x) => x.ubicacion.tipo === 'bodega' && Math.abs(x.ubicacion.z - 2.2) < 0.01 && x.ubicacion.x < 5.3);
    comprueba('posada, la pila no resbala', pila.length === 2 && pila.every((x) => Math.abs(x.ubicacion.x - 4.3) < 0.01),
        pila.map((x) => x.ubicacion.x.toFixed(3)).join(', '));
    console.log('--- Fragil ---');
    pose(a, mundo(m.ranuras[3].pos[0], 0, m.ranuras[3].pos[2] + 1.0)); await espera(150);
    r = await coge(a, f1); comprueba('la caja fragil', r.ok, r.motivo);
    r = await coloca(a, 6.95, 2.2);
    comprueba('medio apoyada (42 %) no se sostiene', !r.ok && r.motivo === 'mal_apoyada', r.motivo);
    r = await coloca(a, 7.35, 3.0);
    comprueba('fragil en el suelo', r.ok, r.motivo);
    // Nada encima de una fragil: se prueba levantando la de 3,3 y poniendola sobre la fragil
    r = await coge(a, c3); comprueba('se levanta la del lado (no tiene nada encima)', r.ok, r.motivo);
    r = await coloca(a, 7.2, 2.8);
    comprueba('nada encima de una fragil', !r.ok && (r.motivo === 'sobre_fragil' || r.motivo === 'mal_apoyada'), r.motivo);
    r = await coloca(a, 6.3, 1.5, Math.PI / 2);
    comprueba('se vuelve a dejar, girada un cuarto', r.ok && Math.abs(r.caja.ubicacion.giro - Math.PI / 2) < 1e-6, r.motivo);

    console.log('--- Amarrar y descargar ---');
    r = await coge(a, c1);
    comprueba('la de abajo de una pila no se puede sacar', !r.ok && r.motivo === 'tiene_encima', r.motivo);
    r = await amarra(a, c2, true);
    comprueba('se amarra a un anclaje', r.ok && r.caja.ubicacion.amarrada && Array.isArray(r.caja.ubicacion.anclaje), r.motivo);
    r = await coge(a, c2);
    comprueba('amarrada no se levanta', !r.ok && r.motivo === 'amarrada', r.motivo);
    r = await amarra(a, c2, false);
    r = await coge(a, c2);
    comprueba('desamarrada si', r.ok, r.motivo);
    // Estiba automatica: sin apuntar, al mejor hueco (Bodegas.buscaHueco).
    r = await pide(a, { type: 'c_caja_estiba' }, 's_caja_result');
    // Al fondo de la bodega, pero no en los compartimentos (x 11,3-13,3):
    // esos quedan para el frio y lo peligroso.
    comprueba('[Y] la estiba sola, en el suelo y al fondo de la bodega (antes de los compartimentos)',
        r.ok && r.caja.ubicacion.tipo === 'bodega' && r.caja.ubicacion.zona === 'bodega'
        && Math.abs(r.caja.ubicacion.y - 0.08) < 1e-6 && r.caja.ubicacion.x > 10.0 && r.caja.ubicacion.x < 11.3,
        r.ok ? JSON.stringify([r.caja.ubicacion.x, r.caja.ubicacion.y, r.caja.ubicacion.z]) : r.motivo);
    r = await pide(a, { type: 'c_caja_estiba' }, 's_caja_result');
    comprueba('sin nada en brazos, no', !r.ok && r.motivo === 'nada_en_mano', r.motivo);
    r = await coge(a, c2); comprueba('y se vuelve a coger', r.ok, r.motivo);

    console.log('--- Soltar en el suelo del puesto ---');
    const suelo = mundo(r1[0] + 2.0, 0.0, r1[2] + 3.0);
    pose(a, mundo(r1[0] + 2.0, 0, r1[2] + 2.0)); await espera(150);
    const aire = mundo(r1[0] + 2.0, 2.9, r1[2] + 3.0);
    r = await pide(a, { type: 'c_caja_suelta', x: aire.x, y: aire.y, z: aire.z }, 's_caja_result');
    comprueba('en el aire, no', !r.ok && r.motivo === 'sin_suelo', r.motivo);
    r = await pide(a, { type: 'c_caja_suelta', x: suelo.x, y: suelo.y, z: suelo.z }, 's_caja_result');
    comprueba(enPueblo ? 'en la plaza del pueblo, si' : 'en la cubierta del puesto, si', r.ok && r.caja.ubicacion.tipo === 'suelo' && r.caja.ubicacion.puestoId === puesto.id, r.motivo);

    console.log('--- Desconectarse con una caja en brazos ---');
    r = await coge(a, c2);
    comprueba('se vuelve a levantar del suelo', r.ok, r.motivo);
    a.ws.close();
    await espera(600);
    b.st.cola = [];
    a = await conecta('Transportista', 'CajasBanco123');
    const tras = a.st.cajas.find((x) => x.id === c2);
    comprueba('vuelve a donde estaba (el suelo), no se pierde', tras && tras.ubicacion.tipo === 'suelo', tras ? tras.ubicacion.tipo : 'no esta');
    // B ya estaba en el sistema: al entrar A con la bodega llena, le llega
    // lo que lleva (antes solo se enteraba si A movia alguna caja). Aqui la
    // nave de A no esta posada y la fisica de la carga ya las reenvia al
    // reasentarse; para ver el aviso solo, se espera a que se queden
    // quietas y se repite lo de entrar (enviaCajas, como en c_cajas_pide).
    a.ws.send(JSON.stringify({ type: 'c_disembark', x: lejos.x, y: lejos.y, z: lejos.z, headingX: 0, headingY: 0, headingZ: 1, upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz }));
    await espera(1500);
    b.st.cola = [];
    await espera(700);
    const quietas = !b.st.cola.some((m) => m.type === 's_caja_cambio');
    a.ws.send(JSON.stringify({ type: 'c_cajas_pide' }));
    await espera(300);
    const llegan = new Set(b.st.cola.filter((m) => m.type === 's_caja_cambio' && m.caja.ubicacion.tipo === 'bodega'
        && m.caja.ubicacion.naveId === a.st.yo).map((m) => m.caja.id));
    const lleva = a.st.cajas.filter((x) => x.ubicacion.tipo === 'bodega');
    comprueba('quien ya estaba ve la bodega del que entra', quietas && lleva.length > 0 && lleva.every((x) => llegan.has(x.id)),
        `${llegan.size} de ${lleva.length}` + (quietas ? '' : ' (la carga no se quedo quieta)'));

    console.log('--- Reinicio del servidor ---');
    const antes = a.st.cajas.map((x) => x.id + ':' + x.ubicacion.tipo).sort().join(',');
    a.ws.close(); b.ws.close();
    await mata(s);
    s = arranca(); await listo(PUERTO);
    a = await conecta('Transportista', 'CajasBanco123');
    const despues = a.st.cajas.map((x) => x.id + ':' + x.ubicacion.tipo).sort().join(',');
    comprueba('las mismas cajas en los mismos sitios', antes === despues, despues);
    const enBodega = a.st.cajas.filter((x) => x.ubicacion.tipo === 'bodega');
    comprueba('la bodega conserva posicion y amarre', enBodega.length === 3
        && enBodega.some((x) => x.id === c1 && Math.abs(x.ubicacion.z - 2.2) < 1e-6), enBodega.map((x) => x.id).join(','));
    const hist = a.st.cajas.find((x) => x.id === c1).historial.map((h) => h.suceso).join(' > ');
    comprueba('cada caja lleva su historial', /creada.*recogida.*cargada/.test(hist), hist);
    await espera(400);
    comprueba('el peso sigue ahi tras reiniciar (IFCS)', a.st.ifcs && a.st.ifcs.carga > 0.12, a.st.ifcs ? `${a.st.ifcs.carga}` : '');
    a.ws.close();
    await mata(s);
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
    process.exit(fallos === 0 ? 0 : 1);
})();
