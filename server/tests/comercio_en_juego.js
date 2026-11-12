/**
 * COMERCIO ENTRE PILOTOS CON UN SERVIDOR DE VERDAD Y TRES PILOTOS
 *
 *     node server/tests/comercio_en_juego.js
 *
 * Ana y Beto, a pie en el muelle de un puesto del planeta del inicio; Carla, lejos.
 *  - proponer de lejos no se puede; de cerca, si; el otro acepta;
 *  - ofertas MANIPULADAS (negativos, creditos que no tienes, una caja de
 *    contrato, una caja ajena, objetos que no existen) se rechazan y la mesa
 *    no cambia;
 *  - cambiar la oferta quita los "Listo"; confirmar una version vieja no
 *    vale; las cajas ofrecidas no se pueden levantar;
 *  - el intercambio: creditos, mineral, un objeto y una caja fisica, con su
 *    historial, y la caja estibada en la bodega del otro;
 *  - DUPLICAR DINERO: desconectarse a mitad de la confirmacion, entrar con
 *    otra sesion en mitad del trato, o gastar lo ofrecido antes de cerrar:
 *    nunca se crea ni se pierde un credito (Ana + Beto = siempre lo mismo),
 *    tampoco tras reiniciar el servidor;
 *  - la caja en mano de un piloto a otro, y en la bodega ajena con permiso;
 *  - un encargo de transporte: garantia, aceptar, entregar en el destino,
 *    cobrar, y la caja esperando a su dueño en el muelle; otro abandonado
 *    devuelve la garantia entera.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const net = require('net');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_comercio_juego_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

function puertoLibre() {
    return new Promise((res) => {
        const srv = net.createServer();
        srv.listen(0, '127.0.0.1', () => { const p = srv.address().port; srv.close(() => res(p)); });
    });
}

let PUERTO = 0;
async function arranca() {
    const hijo = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
            NAVES_TEST_CAJAS: '1', NAVES_TEST_SIN_ENEMIGOS: '1', NAVES_TEST_MUERTE: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
    const t0 = Date.now();
    while (Date.now() - t0 < 15000) {
        const vivo = await new Promise((res) => {
            const s = net.connect({ host: '127.0.0.1', port: PUERTO });
            s.on('connect', () => { s.destroy(); res(true); });
            s.on('error', () => res(false));
        });
        if (vivo) { await espera(1500); return hijo; }
        await espera(200);
    }
    throw new Error('el servidor no arranco');
}
function mata(s) {
    return new Promise((res) => {
        const plazo = setTimeout(res, 4000);
        s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        s.kill();
    });
}

function piloto(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, id: '', cola: [], avisos: [], trade: null, fin: [], cajas: null, yo: null, cerrado: false };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'clave_' + nombre })));
        ws.on('close', () => { p.cerrado = true; });
        ws.on('message', (raw) => {
            let m; try { m = JSON.parse(raw); } catch (e) { return; }
            if (m.type === 's_init') p.id = m.playerId;
            else if (m.type === 's_world_state') {
                const yo = (m.ships || []).find((x) => x.id === p.id);
                if (yo) p.yo = yo;
                return;
            } else if (m.type === 's_trade_aviso') p.avisos.push(m.texto);
            else if (m.type === 's_trade') p.trade = m;
            else if (m.type === 's_trade_fin') { p.fin.push(m); p.trade = null; }
            else if (m.type === 's_cajas') p.cajas = m.cajas;
            p.cola.push(m);
        });
        ws.on('error', reject);
        p.manda = (type, extra) => ws.send(JSON.stringify(Object.assign({ type }, extra || {})));
        p.pide = async (type, extra, tipo, ms = 3000) => {
            p.cola = p.cola.filter((m) => m.type !== tipo);
            p.manda(type, extra);
            const fin = Date.now() + ms;
            while (Date.now() < fin) {
                const m = p.cola.find((x) => x.type === tipo);
                if (m) { p.cola.splice(p.cola.indexOf(m), 1); return m; }
                await espera(30);
            }
            return null;
        };
        p.oyo = (trozo) => p.avisos.some((a) => a.includes(trozo));
        p.creditos = () => (p.yo ? Math.round(p.yo.credits) : NaN);
        p.sale = () => new Promise((res) => { if (p.cerrado) return res(); ws.on('close', res); ws.close(); });
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (p.id && p.yo && p.yo.credits !== undefined && p.cola.some((m) => m.type === 's_auth_success')) { clearInterval(mira); resolve(p); }
            else if (Date.now() - t0 > 8000) { clearInterval(mira); reject(new Error(nombre + ': sin s_init / estado')); }
        }, 50);
    });
}

async function hasta(cond, ms = 4000) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await espera(40); }
    return cond();
}

(async () => {
    PUERTO = await puertoLibre();
    const planeta = Object.assign({}, MUNDO.PRINCIPAL);
    const C = [MUNDO.PRINCIPAL.x, MUNDO.PRINCIPAL.y, MUNDO.PRINCIPAL.z];
    const ps = Puestos.generaPuestos(planeta, Cities.generateCities(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    const puesto = ps.find((p) => p.tipo === 'puerto_industrial');
    const otroPuesto = ps.find((p) => p.id !== puesto.id);
    const m = Puestos.modelo(puesto);
    const mundoDe = (pu, x, y, z) => { const q = Puestos.aPlaneta(pu, x, y, z); return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z }; };
    const mundo = (x, y, z) => mundoDe(puesto, x, y, z);
    const r1 = m.ranuras[0].pos;
    const junto = mundo(r1[0], 0, r1[2] + 1.0);
    const lejos = mundo(r1[0] + 90, 0, r1[2]);
    const term = m.terminal.pos;
    const pose = (p, q, pu = puesto) => p.manda('c_foot_pose', { x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: pu.nx, upY: pu.ny, upZ: pu.nz });
    const baja = (p, q) => p.manda('c_disembark', { x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: puesto.nx, upY: puesto.ny, upZ: puesto.nz });
    const naveA = mundo(r1[0] - 25, 3, r1[2]);
    const tp = (p, q) => p.manda('c_prueba_tp', { x: q.x, y: q.y, z: q.z });

    let servidor = await arranca();
    process.on('exit', () => { try { servidor.kill(); } catch (e) { /* ya */ } });
    let ana = await piloto('AnaComercio');
    let beto = await piloto('BetoComercio');
    const carla = await piloto('CarlaComercio');
    for (const p of [ana, beto, carla]) tp(p, naveA);
    baja(ana, junto); baja(beto, junto); baja(carla, lejos);
    await espera(300);
    await ana.pide('c_prueba_dote', { creditos: 10000, mineral: { Feldespato: 10 }, objetos: [{ id: 'botiquin', n: 3 }] }, 's_prueba_dote');
    await beto.pide('c_prueba_dote', { creditos: 2000, mineral: {} }, 's_prueba_dote');
    await carla.pide('c_prueba_dote', { creditos: 500, mineral: {} }, 's_prueba_dote');
    await hasta(() => ana.creditos() === 10000 && beto.creditos() === 2000);
    const TOTAL = 12000;

    console.log('--- Cajas de Ana en su bodega ---');
    const libres = (await ana.pide('c_caja_prueba', { puestoId: puesto.id, producto: 'componentes', talla: 'M', n: 2, libre: true }, 's_caja_prueba')).ids;
    const deContrato = (await ana.pide('c_caja_prueba', { puestoId: puesto.id, producto: 'herramientas', talla: 'S', n: 1 }, 's_caja_prueba')).ids[0];
    const ranuraDe = async (p, id) => {
        const cs = (await p.pide('c_cajas_pide', {}, 's_cajas')).cajas;
        const c = cs.find((x) => x.id === id);
        return c && c.ubicacion.tipo === 'muelle' ? c.ubicacion.ranura : 0;
    };
    for (const id of [...libres, deContrato]) {
        const ran = m.ranuras[(await ranuraDe(ana, id)) - 1].pos;
        pose(ana, mundo(ran[0], 0, ran[2] + 1.0)); await espera(120);
        const r1c = await ana.pide('c_caja_coge', { id }, 's_caja_result');
        const r2c = await ana.pide('c_caja_estiba', {}, 's_caja_result');
        comprueba('Ana estiba ' + id, r1c && r1c.ok && r2c && r2c.ok, (r1c && r1c.motivo) + '/' + (r2c && r2c.motivo));
    }
    const [caja1, caja2] = libres;
    pose(ana, junto); await espera(200);

    console.log('--- Proponer ---');
    ana.manda('c_trade_propone', { nombre: 'CarlaComercio' });
    comprueba('de lejos no se puede', await hasta(() => ana.oyo('menos de 50 m')), ana.avisos.slice(-1)[0]);
    ana.manda('c_trade_propone', { nombre: 'AnaComercio' });
    comprueba('contigo mismo no', await hasta(() => ana.oyo('contigo mismo')));
    const prop = await (async () => { ana.manda('c_trade_propone', { id: beto.id }); return hasta(() => beto.cola.some((x) => x.type === 's_trade_propuesta')); })();
    comprueba('Beto recibe la propuesta (por el id de su nave)', prop);
    carla.manda('c_trade_propone', { nombre: 'BetoComercio' });
    comprueba('con Beto ocupado, Carla no puede', await hasta(() => carla.oyo('otro intercambio') || carla.oyo('menos de 50')), carla.avisos.slice(-1)[0]);
    beto.manda('c_trade_responde', { si: true });
    comprueba('se abre la mesa para los dos', await hasta(() => ana.trade && ana.trade.estado === 'abierto' && beto.trade && beto.trade.estado === 'abierto'));
    const cartera = ana.cola.filter((x) => x.type === 's_trade_cartera').pop();
    comprueba('la cartera de Ana trae sus cajas libres, no la de contrato', !!cartera && cartera.cajas.some((c) => c.id === caja1)
        && !cartera.cajas.some((c) => c.id === deContrato) && cartera.mineral.Feldespato === 10,
        cartera ? cartera.cajas.map((c) => c.id).join(',') : 'sin cartera');

    console.log('--- Ofertas manipuladas ---');
    const version0 = ana.trade.version;
    const prueba = async (oferta, trozo, nombre) => {
        ana.avisos = [];
        ana.manda('c_trade_oferta', { oferta });
        const oido = await hasta(() => ana.oyo(trozo), 2000);
        comprueba(nombre, oido && ana.trade.version === version0, ana.avisos.join(' | '));
    };
    await prueba({ creditos: -500 }, 'no vale', 'créditos negativos');
    await prueba({ creditos: 1e6 }, 'No tienes esos créditos', 'más créditos de los que tiene');
    await prueba({ creditos: 10.5 }, 'no vale', 'créditos con decimales');
    await prueba({ cajas: [deContrato] }, 'contrato', 'una caja de contrato');
    await prueba({ cajas: [caja1, caja1] }, 'ya está en la oferta', 'la misma caja dos veces');
    await prueba({ objetos: [{ id: 'nave_de_guerra', n: 1 }] }, 'no existe', 'un objeto que no existe');
    await prueba({ objetos: [{ id: 'botiquin', n: 50 }] }, 'mochila', 'más botiquines de los que tiene');
    await prueba({ mineral: { Feldespato: 11 } }, 'mineral', 'más mineral del que tiene');
    beto.avisos = [];
    beto.manda('c_trade_oferta', { oferta: { cajas: [caja1] } });
    comprueba('Beto ofrece una caja de Ana', await hasta(() => beto.oyo('no está en tu bodega')), beto.avisos.join(' | '));

    console.log('--- Listo, cambios y confirmacion ---');
    ana.manda('c_trade_oferta', { oferta: { creditos: 3000, mineral: { Feldespato: 5 }, objetos: [{ id: 'botiquin', n: 1 }], cajas: [caja1] } });
    beto.manda('c_trade_oferta', { oferta: { creditos: 500 } });
    await hasta(() => beto.trade.el.oferta.creditos === 3000 && ana.trade.el.oferta.creditos === 500);
    comprueba('Beto ve la caja de Ana con su detalle', beto.trade.el.oferta.cajas.length === 1 && beto.trade.el.oferta.cajas[0].kg > 0
        && beto.trade.el.oferta.objetos[0].nombre === 'Botiquín', JSON.stringify(beto.trade.el.oferta.cajas[0]));
    let r = await ana.pide('c_caja_coge', { id: caja1 }, 's_caja_result');
    comprueba('la caja ofrecida no se puede levantar', r && !r.ok && r.motivo === 'en_intercambio', r && r.motivo);
    ana.manda('c_trade_listo', { si: true }); beto.manda('c_trade_listo', { si: true });
    await hasta(() => ana.trade.yo.listo && ana.trade.el.listo);
    const vieja = ana.trade.version;
    beto.manda('c_trade_oferta', { oferta: { creditos: 400 } });
    comprueba('cambiar la oferta quita los dos Listo', await hasta(() => ana.trade.version > vieja && !ana.trade.yo.listo && !ana.trade.el.listo));
    ana.manda('c_trade_listo', { si: true }); beto.manda('c_trade_listo', { si: true });
    await hasta(() => ana.trade.yo.listo && ana.trade.el.listo);
    ana.avisos = [];
    ana.manda('c_trade_confirma', { version: vieja });
    comprueba('confirmar una version vieja no vale', await hasta(() => ana.oyo('ha cambiado')) && !ana.trade.yo.confirma);
    const v = ana.trade.version;
    ana.manda('c_trade_confirma', { version: v });
    await hasta(() => ana.trade && ana.trade.yo.confirma);
    comprueba('con una confirmacion no pasa nada aun', ana.fin.length === 0 && ana.creditos() === 10000);
    beto.manda('c_trade_confirma', { version: v });
    comprueba('con las dos, se cierra', await hasta(() => ana.fin.length === 1 && beto.fin.length === 1 && ana.fin[0].ok && beto.fin[0].ok),
        JSON.stringify(ana.fin[0] || {}));
    await hasta(() => ana.creditos() === 7400 && beto.creditos() === 4600);
    comprueba('créditos: Ana 10000-3000+400, Beto 2000-400+3000', ana.creditos() === 7400 && beto.creditos() === 4600,
        ana.creditos() + ' / ' + beto.creditos());
    comprueba('mineral: 5 Feldespato pasan a Beto', Math.round(beto.yo.cargoHold.Feldespato || 0) === 5 && Math.round(ana.yo.cargoHold.Feldespato) === 5,
        JSON.stringify(beto.yo.cargoHold));
    const invB = (await beto.pide('c_inventario', {}, 's_inventario')).inv;
    comprueba('el botiquín está en la mochila de Beto', invB.huecos.some((h) => h && h.id === 'botiquin' && h.n === 1));
    let cajasB = (await beto.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    const c1 = cajasB.find((x) => x.id === caja1);
    comprueba('la caja está en la bodega de Beto y es suya', !!c1 && c1.ubicacion.tipo === 'bodega' && c1.mia && c1.ubicacion.mia,
        c1 ? JSON.stringify(c1.ubicacion) : 'no la ve');
    comprueba('...y su historial cuenta el intercambio', !!c1 && c1.historial.some((h) => /intercambiada: AnaComercio → BetoComercio/.test(h.suceso)));
    const log = fs.readFileSync(path.join(DATOS, 'comercio.jsonl'), 'utf8').trim().split('\n').map((l) => JSON.parse(l));
    comprueba('queda en el registro de comercio', log.some((x) => x.estado === 'hecho' && x.a === 'AnaComercio'));

    console.log('--- Duplicar dinero: desconectarse en mitad de la confirmacion ---');
    const suma = () => ana.creditos() + beto.creditos();
    const abre = async () => {
        ana.fin = []; beto.fin = [];
        ana.manda('c_trade_propone', { nombre: 'BetoComercio' });
        await hasta(() => beto.cola.some((x) => x.type === 's_trade_propuesta'));
        beto.cola = beto.cola.filter((x) => x.type !== 's_trade_propuesta');
        beto.manda('c_trade_responde', { si: true });
        await hasta(() => ana.trade && ana.trade.estado === 'abierto');
    };
    await abre();
    ana.manda('c_trade_oferta', { oferta: { creditos: 7000 } });
    await hasta(() => beto.trade && beto.trade.el.oferta.creditos === 7000);
    ana.manda('c_trade_listo', { si: true }); beto.manda('c_trade_listo', { si: true });
    await hasta(() => ana.trade.yo.listo && ana.trade.el.listo && beto.trade.yo.listo);
    const vd = ana.trade.version;
    ana.manda('c_trade_confirma', { version: vd });
    ana.ws.terminate();                // corte en seco, sin esperar
    beto.manda('c_trade_confirma', { version: vd });
    comprueba('Beto ve cerrarse la mesa sin intercambio', await hasta(() => beto.fin.length === 1 && !beto.fin[0].ok), JSON.stringify(beto.fin[0] || {}));
    ana = await piloto('AnaComercio'); baja(ana, junto); await espera(300);
    await hasta(() => beto.creditos() === 4600);
    comprueba('nadie gana ni pierde: Ana 7400, Beto 4600', ana.creditos() === 7400 && beto.creditos() === 4600, ana.creditos() + ' / ' + beto.creditos());

    console.log('--- Duplicar dinero: otra sesion entra con la mesa abierta ---');
    await abre();
    ana.manda('c_trade_oferta', { oferta: { creditos: 7000 } });
    beto.manda('c_trade_oferta', { oferta: { creditos: 1 } });
    await hasta(() => beto.trade && beto.trade.el.oferta.creditos === 7000);
    ana.manda('c_trade_listo', { si: true }); beto.manda('c_trade_listo', { si: true });
    await hasta(() => ana.trade.yo.listo && ana.trade.el.listo);
    const v2 = ana.trade.version;
    ana.manda('c_trade_confirma', { version: v2 });
    const ana2 = await piloto('AnaComercio');      // la sesion vieja queda expulsada
    beto.manda('c_trade_confirma', { version: v2 });
    ana2.manda('c_trade_confirma', { version: v2 });
    comprueba('la mesa se cierra con la sesion vieja', await hasta(() => beto.fin.length === 1 && !beto.fin[0].ok), JSON.stringify(beto.fin[0] || {}));
    comprueba('la sesion nueva no hereda la mesa', await hasta(() => ana2.oyo('ningún intercambio')));
    ana = ana2; baja(ana, junto); await espera(300);
    comprueba('los créditos no se mueven: ' + TOTAL, suma() === TOTAL && ana.creditos() === 7400, ana.creditos() + ' + ' + beto.creditos());

    console.log('--- Gastar lo ofrecido antes de cerrar ---');
    await abre();
    ana.manda('c_trade_oferta', { oferta: { creditos: 7000 } });
    await hasta(() => beto.trade && beto.trade.el.oferta.creditos === 7000);
    ana.manda('c_trade_listo', { si: true }); beto.manda('c_trade_listo', { si: true });
    await hasta(() => ana.trade.yo.listo && ana.trade.el.listo);
    // Se lo gasta (el banco le baja los creditos como si comprara algo).
    await ana.pide('c_prueba_dote', { creditos: 100 }, 's_prueba_dote');
    comprueba('la mesa lo nota y quita los Listo', await hasta(() => !ana.trade.yo.listo && !ana.trade.el.listo && beto.oyo('ya no vale')),
        beto.avisos.slice(-1)[0]);
    const v3 = ana.trade.version;
    beto.manda('c_trade_listo', { si: true }); ana.manda('c_trade_listo', { si: true });
    await espera(200);
    ana.manda('c_trade_confirma', { version: v3 }); beto.manda('c_trade_confirma', { version: v3 });
    await espera(700);
    comprueba('no se cobra lo que ya no hay', beto.creditos() === 4600 && ana.creditos() === 100 && beto.fin.length === 0,
        ana.creditos() + ' / ' + beto.creditos());
    ana.manda('c_trade_cancela');
    comprueba('Ana cierra la mesa', await hasta(() => beto.fin.length === 1 && /cierra el intercambio/.test(beto.fin[0].texto)), JSON.stringify(beto.fin[0] || {}));
    await ana.pide('c_prueba_dote', { creditos: 7400 }, 's_prueba_dote');

    console.log('--- Saltar o morir cierra la mesa ---');
    await abre();
    tp(beto, { x: naveA.x + 5000, y: naveA.y, z: naveA.z });
    beto.manda('c_board');
    await espera(200);
    comprueba('Beto se aleja (a los mandos, a 5 km): se cierra', await hasta(() => ana.fin.length === 1 && !ana.fin[0].ok, 3000),
        JSON.stringify(ana.fin[0] || {}));
    tp(beto, naveA); baja(beto, junto); await espera(400);
    baja(carla, junto); await espera(300);
    ana.fin = []; carla.fin = [];
    ana.manda('c_trade_propone', { nombre: 'CarlaComercio' });
    await hasta(() => carla.cola.some((x) => x.type === 's_trade_propuesta'));
    carla.manda('c_trade_responde', { si: true });
    await hasta(() => ana.trade && ana.trade.estado === 'abierto');
    carla.manda('c_trade_oferta', { oferta: { creditos: 500 } });
    await hasta(() => ana.trade.el.oferta.creditos === 500);
    carla.manda('c_test_kill');
    comprueba('Carla muere con la mesa abierta: se cierra sin mover nada', await hasta(() => ana.fin.length === 1 && ana.fin[0].motivo === 'muerto'),
        JSON.stringify(ana.fin[0] || {}));
    baja(carla, lejos);

    console.log('--- Caja en mano ---');
    pose(ana, junto); pose(beto, junto); await espera(150);
    r = await ana.pide('c_caja_coge', { id: caja2 }, 's_caja_result');
    comprueba('Ana coge la caja 2 de su bodega', r && r.ok, r && r.motivo);
    r = await ana.pide('c_caja_da', { nombre: 'CarlaComercio' }, 's_caja_traspaso');
    comprueba('a Carla no (está lejos)', r && !r.ok && r.motivo === 'lejos_mano', r && r.motivo);
    r = await ana.pide('c_caja_da', { nombre: 'BetoComercio' }, 's_caja_traspaso');
    comprueba('se la tiende a Beto', r && r.ok, r && r.motivo);
    comprueba('Beto ve la caja ofrecida', await hasta(() => beto.cola.some((x) => x.type === 's_caja_ofrecida' && x.caja.id === caja2)));
    r = await beto.pide('c_caja_da_responde', { si: true }, 's_caja_traspaso');
    comprueba('Beto la coge', r && r.ok && r.caja.ubicacion.tipo === 'mano' && r.caja.mia, r && r.motivo);
    r = await beto.pide('c_caja_estiba', {}, 's_caja_result');
    comprueba('y la estiba en su bodega', r && r.ok, r && r.motivo);

    console.log('--- A la bodega de otro, con permiso ---');
    r = await beto.pide('c_caja_coge', { id: caja2 }, 's_caja_result');
    comprueba('Beto la vuelve a coger', r && r.ok, r && r.motivo);
    r = await beto.pide('c_caja_a_bodega_ajena', { nombre: 'AnaComercio' }, 's_caja_traspaso');
    comprueba('sin permiso, no', r && !r.ok && r.motivo === 'sin_permiso', r && r.motivo);
    ana.manda('c_bodega_permiso', { nombre: 'BetoComercio', si: true });
    comprueba('Beto se entera del permiso', await hasta(() => beto.oyo('te deja cargar')));
    r = await beto.pide('c_caja_a_bodega_ajena', { nombre: 'AnaComercio' }, 's_caja_traspaso');
    comprueba('con permiso, a la bodega de Ana', r && r.ok, r && r.motivo);
    const cajasA = (await ana.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    const c2 = cajasA.find((x) => x.id === caja2);
    comprueba('es de Ana otra vez, en su bodega, con todo el historial', !!c2 && c2.mia && c2.ubicacion.tipo === 'bodega'
        && c2.historial.some((h) => /dada en mano/.test(h.suceso)) && c2.historial.some((h) => /cargada por BetoComercio/.test(h.suceso)),
        c2 ? c2.historial.map((h) => h.suceso).join(' · ') : 'no la ve');
    comprueba('Ana se entera', ana.oyo('deja ') && ana.oyo('en tu bodega'));

    console.log('--- Encargo de transporte ---');
    const pTerm = mundo(term[0], 0, term[2] + 1.0);
    pose(ana, pTerm); await espera(200);
    const antesEnc = ana.creditos();
    r = await ana.pide('c_encargo_publica', { puestoId: puesto.id, destino: otroPuesto.id, cajas: [caja2], pago: 50 }, 's_contrato_result');
    comprueba('un pago ridículo no vale', r && !r.ok && r.motivo === 'pago_invalido', r && r.motivo);
    r = await ana.pide('c_encargo_publica', { puestoId: puesto.id, destino: otroPuesto.id, cajas: [deContrato], pago: 800 }, 's_contrato_result');
    comprueba('con una caja de contrato, no', r && !r.ok && r.motivo === 'caja_de_contrato', r && r.motivo);
    r = await ana.pide('c_encargo_publica', { puestoId: puesto.id, destino: otroPuesto.id, cajas: [caja2], pago: 800 }, 's_contrato_result');
    comprueba('Ana publica el encargo', r && r.ok, r && r.motivo);
    const enc = r && r.contrato;
    await hasta(() => ana.creditos() === antesEnc - 800);
    comprueba('la garantía sale de su cuenta', ana.creditos() === antesEnc - 800, ana.creditos() + '');
    pose(beto, pTerm); await espera(200);
    const tablon = await beto.pide('c_contratos_pide', { puestoId: puesto.id }, 's_contratos');
    const visto = tablon && tablon.ofertas.find((o) => o.id === enc.id);
    comprueba('Beto lo ve en el tablón, con el nombre de Ana y sin su token', !!visto && visto.deJugador && visto.clienteNombre === 'AnaComercio'
        && !('cliente' in visto) && !visto.propio);
    r = await ana.pide('c_contrato_acepta', { id: enc.id }, 's_contrato_result');
    comprueba('Ana no puede aceptar el suyo', r && !r.ok && r.motivo === 'es_tuyo', r && r.motivo);
    const ranE = m.ranuras[(await ranuraDe(ana, caja2)) - 1].pos;
    pose(ana, mundo(ranE[0], 0, ranE[2] + 1.0)); await espera(150);
    r = await ana.pide('c_caja_coge', { id: caja2 }, 's_caja_result');
    comprueba('publicada, ni su dueña la levanta', r && !r.ok && r.motivo === 'publicada', r && r.motivo);
    r = await beto.pide('c_contrato_acepta', { id: enc.id }, 's_contrato_result');
    comprueba('Beto lo acepta', r && r.ok, r && r.motivo);
    comprueba('a Ana le llega el aviso', await hasta(() => ana.oyo('acepta tu encargo')));
    pose(beto, mundo(ranE[0], 0, ranE[2] + 1.0)); await espera(150);
    r = await beto.pide('c_caja_coge', { id: caja2 }, 's_caja_result');
    comprueba('Beto recoge la caja del muelle', r && r.ok, r && r.motivo);
    const mo = Puestos.modelo(otroPuesto);
    const bah = mo.bahias.find((b) => b.n === enc.bahia) || mo.bahias[0];
    const dejar = mundoDe(otroPuesto, bah.centro[0], 0, bah.centro[2]);
    pose(beto, mundoDe(otroPuesto, bah.centro[0], 0, bah.centro[2] + 0.5), otroPuesto); await espera(200);
    const antesBeto = beto.creditos();
    r = await beto.pide('c_caja_suelta', { x: dejar.x, y: dejar.y, z: dejar.z }, 's_caja_result');
    comprueba('la deja en la bahía del destino', r && r.ok, r && r.motivo);
    comprueba('Beto cobra los 800', await hasta(() => beto.creditos() === antesBeto + 800), beto.creditos() + '');
    const cajasA2 = (await ana.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    const c2b = cajasA2.find((x) => x.id === caja2);
    comprueba('la caja espera a Ana en el muelle del destino, suya y sin contrato', !!c2b && c2b.ubicacion.tipo === 'muelle'
        && c2b.ubicacion.puestoId === otroPuesto.id && c2b.mia && !c2b.contratoId, c2b ? JSON.stringify(c2b.ubicacion) : 'no la ve');
    comprueba('a Ana le cuentan la entrega', await hasta(() => ana.oyo('entregó 1/1')), ana.avisos.slice(-1)[0]);

    console.log('--- Encargo abandonado ---');
    pose(ana, pTerm); pose(beto, pTerm); await espera(150);
    const otraLibre = (await ana.pide('c_caja_prueba', { puestoId: puesto.id, producto: 'grano', talla: 'S', n: 1, libre: true }, 's_caja_prueba')).ids[0];
    const ranL = m.ranuras[(await ranuraDe(ana, otraLibre)) - 1].pos;
    pose(ana, mundo(ranL[0], 0, ranL[2] + 1.0)); await espera(150);
    await ana.pide('c_caja_coge', { id: otraLibre }, 's_caja_result');
    await ana.pide('c_caja_estiba', {}, 's_caja_result');
    pose(ana, pTerm); await espera(150);
    const antes2 = ana.creditos();
    r = await ana.pide('c_encargo_publica', { puestoId: puesto.id, destino: otroPuesto.id, cajas: [otraLibre], pago: 600 }, 's_contrato_result');
    const enc2 = r && r.contrato;
    comprueba('segundo encargo', r && r.ok, r && r.motivo);
    r = await beto.pide('c_contrato_acepta', { id: enc2.id }, 's_contrato_result');
    comprueba('Beto lo acepta', r && r.ok, r && r.motivo);
    await ana.sale();
    await espera(300);
    r = await beto.pide('c_contrato_abandona', { id: enc2.id }, 's_contrato_result');
    comprueba('y lo abandona con Ana desconectada', r && r.ok, r && r.motivo);
    ana = await piloto('AnaComercio'); baja(ana, pTerm); await espera(300);
    comprueba('Ana, al volver, tiene toda la garantía', ana.creditos() === antes2, ana.creditos() + ' / ' + antes2);
    const priv = ana.cola.find((x) => x.type === 's_chat_historial' && x.canal === 'privado');
    comprueba('...y un privado del tablón contándoselo', !!priv && priv.mensajes.some((x) => x.de === 'Tablón de carga' && /abandonó/.test(x.texto)),
        priv ? JSON.stringify(priv.mensajes.slice(-1)) : 'sin privados');
    const cajasA3 = (await ana.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    const cl = cajasA3.find((x) => x.id === otraLibre);
    comprueba('su caja vuelve a ser suya, en el muelle de origen', !!cl && cl.mia && cl.ubicacion.tipo === 'muelle'
        && cl.ubicacion.puestoId === puesto.id && !cl.contratoId, cl ? JSON.stringify(cl.ubicacion) : 'no la ve');

    console.log('--- Encargo retirado ---');
    r = await ana.pide('c_encargo_publica', { puestoId: puesto.id, destino: otroPuesto.id, cajas: [], pago: 600 }, 's_contrato_result');
    comprueba('sin cajas no hay encargo', r && !r.ok && r.motivo === 'sin_cajas', r && r.motivo);
    pose(ana, mundo(m.ranuras[cl.ubicacion.ranura - 1].pos[0], 0, m.ranuras[cl.ubicacion.ranura - 1].pos[2] + 1.0)); await espera(150);
    await ana.pide('c_caja_coge', { id: otraLibre }, 's_caja_result');
    await ana.pide('c_caja_estiba', {}, 's_caja_result');
    pose(ana, pTerm); await espera(150);
    const antes3 = ana.creditos();
    r = await ana.pide('c_encargo_publica', { puestoId: puesto.id, destino: otroPuesto.id, cajas: [otraLibre], pago: 300 }, 's_contrato_result');
    comprueba('tercer encargo', r && r.ok, r && r.motivo);
    r = await beto.pide('c_encargo_retira', { id: r.contrato.id }, 's_contrato_result');
    comprueba('Beto no puede retirar el de Ana', r && !r.ok && r.motivo === 'no_es_tuyo', r && r.motivo);
    const prep = await ana.pide('c_encargo_prepara', { puestoId: puesto.id }, 's_encargos');
    comprueba('Ana ve sus encargos y los destinos', prep && prep.mios.length === 1 && prep.destinos.length > 0, prep && prep.mios.length + '');
    r = await ana.pide('c_encargo_retira', { id: prep.mios[0].id }, 's_contrato_result');
    comprueba('Ana lo retira', r && r.ok, r && r.motivo);
    comprueba('...y recupera los 300', await hasta(() => ana.creditos() === antes3), ana.creditos() + '');
    pose(ana, mundo(m.ranuras[0].pos[0], 0, m.ranuras[0].pos[2] + 1.0)); await espera(100);
    const cajasA4 = (await ana.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    const cr = cajasA4.find((x) => x.id === otraLibre);
    comprueba('su caja queda en el muelle, suya y sin contrato', !!cr && cr.mia && !cr.contratoId && cr.ubicacion.tipo === 'muelle');

    console.log('--- Reinicio: todo sigue cuadrando ---');
    const fA = ana.creditos(), fB = beto.creditos();
    await Promise.all([ana.sale(), beto.sale(), carla.sale()]);
    await espera(300);
    await mata(servidor);
    servidor = await arranca();
    ana = await piloto('AnaComercio');
    beto = await piloto('BetoComercio');
    comprueba('tras reiniciar, los mismos créditos', ana.creditos() === fA && beto.creditos() === fB, `${ana.creditos()}/${fA} ${beto.creditos()}/${fB}`);
    const cajasR = (await beto.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    comprueba('y la caja intercambiada sigue en la bodega de Beto', cajasR.some((x) => x.id === caja1 && x.ubicacion.tipo === 'bodega' && x.mia));
    await Promise.all([ana.sale(), beto.sale()]);
    await mata(servidor);

    console.log(fallos ? `\n❌ ${fallos} comprobaciones MAL` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.error('ERROR', e); process.exit(1); });
