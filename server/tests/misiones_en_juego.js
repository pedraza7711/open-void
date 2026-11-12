/**
 * MISIONES DE GRUPO CON UN SERVIDOR DE VERDAD Y TRES PILOTOS
 *
 *     node server/tests/misiones_en_juego.js
 *
 * Ana y Beto forman escuadron; Carla va por libre.
 *  - CONVOY: solo no se acepta; en escuadron si, y las cajas acaban en las
 *    bodegas de los dos; Carla (del sistema) oye la noticia con los nombres;
 *    Carla no puede tocar las cajas;
 *  - CONTRATO DE ESCUADRON: el lider cambia el reparto (Beto no puede); Beto
 *    entrega tambien una caja de Ana; al liquidar cada uno cobra su parte por
 *    cajas, con su recibo, y sale la noticia;
 *  - DESGUACE A DOS: Ana sola no puede hacer los dos papeles; Ana corta a pie
 *    y Beto sostiene con la nave posada: cada uno su botin, la paga a medias;
 *    con la segunda seccion, noticia con los dos nombres;
 *  - CONTENEDOR: Carla muere con mineral y una caja; cae el contenedor (se ve
 *    en el mundo) y a ella le llega la clave y el GPS; Beto se lo lleva en
 *    el sistema de inicio (alta seguridad): queda marcado criminal y el GPS de Carla se
 *    apaga; con la clave mala no abre, con la buena saca mineral; Beto muere
 *    y el contenedor de Carla vuelve a flotar, y cae otro con lo de Beto;
 *    Carla recoge lo suyo (lo que quiere) y Ana se lleva el de Beto y lo
 *    suelta: el GPS de Beto vuelve;
 *  - ESCOLTA: Ana publica con garantia; Carla acepta de cerca; Ana llega con
 *    la carga y Carla al lado: Carla cobra, sale la noticia; otra escolta en
 *    la que Ana muere: Carla no cobra y a Ana le vuelve la garantia.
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
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_misiones_juego_'));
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
            NAVES_TEST_CAJAS: '1', NAVES_TEST_SIN_ENEMIGOS: '1', NAVES_TEST_MUERTE: '1', NAVES_SALVAMENTO_PROBABILIDAD: '0.000001' }),
        cwd: RAIZ, stdio: ['ignore', process.env.VER_SERVIDOR ? 'inherit' : 'ignore', 'inherit'],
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

function piloto(nombre) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, id: '', cola: [], avisos: [], noticias: [], yo: null, mundo: [], cerrado: false, conts: null, escolta: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'clave_' + nombre })));
        ws.on('close', () => { p.cerrado = true; });
        ws.on('message', (raw) => {
            let m; try { m = JSON.parse(raw); } catch (e) { return; }
            if (m.type === 's_init') p.id = m.playerId;
            else if (m.type === 's_world_state') {
                p.mundo = m.ships || [];
                const yo = p.mundo.find((x) => x.id === p.id);
                if (yo) p.yo = yo;
                return;
            } else if (m.type === 's_contenedores') { p.conts = m; return; }
            else if (m.type === 's_escolta') { p.escolta = m.activa; return; }
            else if (m.type === 's_noticia') p.noticias.push(m.texto);
            else if (['s_trade_aviso', 's_social_aviso', 's_contenedor_aviso', 's_escolta_aviso'].includes(m.type)) p.avisos.push(m.texto);
            else if (m.type === 's_contrato_evento' && m.texto) p.avisos.push(m.texto);
            else if (m.type === 's_grupo') { p.grupo = m.grupo; return; }
            p.cola.push(m);
            if (p.cola.length > 400) p.cola.splice(0, 100);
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
    const m = Puestos.modelo(puesto);
    const mundoDe = (pu, x, y, z) => { const q = Puestos.aPlaneta(pu, x, y, z); return { x: C[0] + q.x, y: C[1] + q.y, z: C[2] + q.z }; };
    const mundo = (x, y, z) => mundoDe(puesto, x, y, z);
    const term = m.terminal.pos;
    const pTerm = mundo(term[0], 0, term[2] + 1.0);
    const pose = (p, q, pu = puesto) => p.manda('c_foot_pose', { x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: pu.nx, upY: pu.ny, upZ: pu.nz });
    const baja = (p, q, pu = puesto) => p.manda('c_disembark', { x: q.x, y: q.y, z: q.z, headingX: 0, headingY: 0, headingZ: 1,
        upX: pu.nx, upY: pu.ny, upZ: pu.nz });
    const naveEn = (pu) => mundoDe(pu, m.terminal.pos[0] - 25, 3, m.terminal.pos[2]);
    const tp = (p, q) => p.manda('c_prueba_tp', { x: q.x, y: q.y, z: q.z });

    const servidor = await arranca();
    process.on('exit', () => { try { servidor.kill(); } catch (e) { /* ya */ } });
    const ana = await piloto('AnaMision');
    const beto = await piloto('BetoMision');
    const carla = await piloto('CarlaMision');
    for (const p of [ana, beto, carla]) { tp(p, naveEn(puesto)); }
    await espera(200);
    baja(ana, pTerm); baja(beto, pTerm); baja(carla, pTerm);
    await espera(300);

    console.log('--- Escuadron ---');
    ana.manda('c_grupo_invitar', { nombre: 'BetoMision' });
    await hasta(() => beto.cola.some((x) => x.type === 's_grupo_invitacion'));
    beto.manda('c_grupo_responder', { si: true });
    comprueba('Ana y Beto en escuadron, Ana de lider', await hasta(() => ana.grupo && ana.grupo.miembros.length === 2 && ana.grupo.lider === 'AnaMision'));

    console.log('--- Convoy ---');
    const tablonDe = async (p) => (await p.pide('c_contratos_pide', { puestoId: puesto.id }, 's_contratos')).ofertas;
    let conv = null;
    for (let k = 0; k < 6 && !conv; k++) {
        const o = (await ana.pide('c_prueba_oferta', { puestoId: puesto.id, convoy: true }, 's_prueba_oferta')).oferta;
        if (o) conv = o;
    }
    comprueba('hay un convoy en el tablon', !!conv && conv.convoy && (await tablonDe(ana)).some((o) => o.id === conv.id),
        conv ? conv.nCajas + ' cajas, ' + conv.kg + ' kg' : '');
    let r = await ana.pide('c_contrato_acepta', { id: conv.id }, 's_contrato_result');
    comprueba('sola, Ana no puede aceptarlo', r && !r.ok && r.motivo === 'solo_escuadron', r && r.motivo);
    r = await carla.pide('c_contrato_acepta', { id: conv.id, escuadron: true }, 's_contrato_result');
    comprueba('Carla sin escuadron, tampoco', r && !r.ok && r.motivo === 'sin_grupo', r && r.motivo);
    carla.noticias = [];
    r = await ana.pide('c_contrato_acepta', { id: conv.id, escuadron: true, reparto: 'iguales' }, 's_contrato_result');
    comprueba('para el escuadron, si', r && r.ok && r.contrato && r.contrato.escuadron && r.contrato.escuadron.miembros.length === 2,
        r && (r.motivo || JSON.stringify(r.contrato.escuadron)));
    comprueba('a los dos les llega el aviso con su parte', await hasta(() => ana.oyo('para el escuadrón') && beto.oyo('AnaMision acepta')),
        beto.avisos.slice(-1)[0]);
    const cajasDe = async (p) => (await p.pide('c_cajas_pide', {}, 's_cajas')).cajas;
    const cajasDeContrato = async (p, id) => (await cajasDe(p)).filter((c) => c.contratoId === id);
    const cajasConv = (p) => cajasDeContrato(p, conv.id);
    const ca = (await cajasConv(ana)).filter((c) => c.ubicacion.tipo === 'bodega' && c.ubicacion.mia);
    const cb = (await cajasConv(beto)).filter((c) => c.ubicacion.tipo === 'bodega' && c.ubicacion.mia);
    comprueba('las cajas ya estan en las bodegas de los dos', ca.length > 0 && cb.length > 0, ca.length + ' + ' + cb.length);
    comprueba('Carla, del sistema, oye la noticia con los nombres', await hasta(() => carla.noticias.some((t) => /AnaMision/.test(t) && /BetoMision/.test(t))),
        carla.noticias.slice(-1)[0]);
    const enMuelle = (await cajasConv(carla)).filter((c) => c.ubicacion.tipo === 'muelle');
    if (enMuelle.length) {
        const ran = m.ranuras[enMuelle[0].ubicacion.ranura - 1].pos;
        pose(carla, mundo(ran[0], 0, ran[2] + 1.0)); await espera(150);
        r = await carla.pide('c_caja_coge', { id: enMuelle[0].id }, 's_caja_result');
        comprueba('Carla no puede llevarse una caja del convoy', r && !r.ok && r.motivo === 'no_es_tuya', r && r.motivo);
        pose(carla, pTerm);
    }
    // El convoy se abandona (es largo de entregar): lo prueba el contrato pequeño.
    r = await beto.pide('c_contrato_abandona', { id: conv.id }, 's_contrato_result');
    comprueba('Beto, que no lo acepto, no puede abandonarlo', r && !r.ok, r && r.motivo);
    r = await ana.pide('c_contrato_abandona', { id: conv.id }, 's_contrato_result');
    comprueba('Ana, la responsable, si', r && r.ok, r && r.motivo);
    comprueba('...y las cajas salen de las dos bodegas', (await cajasConv(beto)).filter((c) => c.ubicacion.tipo === 'bodega').length === 0);

    console.log('--- Contrato de escuadron, entregado ---');
    let peq = null;
    for (let k = 0; k < 30 && !peq; k++) {
        const o = (await ana.pide('c_prueba_oferta', { puestoId: puesto.id, nCajas: 3 }, 's_prueba_oferta')).oferta;
        if (o && o.destinoPlaneta === MUNDO.PRINCIPAL.id && o.destino !== puesto.id) peq = o;
    }
    comprueba('un contrato local de 3 cajas', !!peq, peq ? peq.id + ' a ' + peq.destinoNombre : '');
    r = await ana.pide('c_contrato_acepta', { id: peq.id, escuadron: true, reparto: 'iguales' }, 's_contrato_result');
    comprueba('aceptado para el escuadron', r && r.ok, r && r.motivo);
    r = await beto.pide('c_contrato_reparto', { id: peq.id, reparto: 'cajas' }, 's_contrato_result');
    comprueba('Beto no es el lider: no cambia el reparto', r && !r.ok && r.motivo === 'no_lider', r && r.motivo);
    r = await ana.pide('c_contrato_reparto', { id: peq.id, reparto: 'cajas' }, 's_contrato_result');
    comprueba('Ana (lider) lo pone por cajas', r && r.ok, r && r.motivo);
    const misB = await beto.pide('c_contratos_pide', { puestoId: puesto.id }, 's_mis_contratos');
    const verB = misB && misB.activos.find((c) => c.id === peq.id);
    comprueba('Beto lo ve en sus contratos, por cajas', !!verB && verB.escuadron.reparto === 'cajas' && verB.responsable === 'AnaMision');
    // Todas las cajas: las del muelle, primero a la bodega de quien le toquen.
    const destino = ps.find((p) => p.id === peq.destino);
    const mo = Puestos.modelo(destino);
    const bah = mo.bahias.find((b) => b.n === peq.bahia) || mo.bahias[0];
    const dejar = mundoDe(destino, bah.centro[0], 0, bah.centro[2]);
    const entrega = async (p, id) => {
        const c = (await cajasDe(p)).find((x) => x.id === id);
        if (!c) return 'no la ve';
        if (c.ubicacion.tipo === 'muelle') {
            const ran = m.ranuras[c.ubicacion.ranura - 1].pos;
            pose(p, mundo(ran[0], 0, ran[2] + 1.0)); await espera(120);
        }
        const r1 = await p.pide('c_caja_coge', { id }, 's_caja_result');
        if (!r1 || !r1.ok) return 'coge: ' + (r1 && r1.motivo);
        pose(p, mundoDe(destino, bah.centro[0], 0, bah.centro[2] + 0.5), destino); await espera(150);
        const r2 = await p.pide('c_caja_suelta', { x: dejar.x, y: dejar.y, z: dejar.z }, 's_caja_result');
        pose(p, pTerm); await espera(100);
        return r2 && r2.ok ? 'ok' : 'suelta: ' + (r2 && r2.motivo);
    };
    const todas = (await cajasDeContrato(ana, peq.id)).concat(await cajasDeContrato(beto, peq.id)).filter((c, i, l) => l.findIndex((x) => x.id === c.id) === i);
    comprueba('tres cajas, repartidas', todas.length === 3, todas.map((c) => c.id + (c.mia ? '' : '*')).join(','));
    // Beto entrega dos (una de Ana, si Ana tiene alguna); Ana la ultima.
    const ordenB = [];
    const mias = async (p) => (await cajasDeContrato(p, peq.id)).filter((c) => c.mia).map((c) => c.id);
    const idsA = await mias(ana);
    const idsB = await mias(beto);
    // Ana saca una de las suyas de la bodega y la deja en el suelo del
    // puesto: Beto, del mismo escuadron, la puede recoger y entregar.
    if (idsA.length) {
        const id = idsA.shift();
        const c = (await cajasDe(ana)).find((x) => x.id === id);
        let ok = c && c.ubicacion.tipo === 'bodega' ? (await ana.pide('c_caja_coge', { id }, 's_caja_result')) : null;
        const suelo = mundo(term[0] + 3, 0, term[2] + 3);
        pose(ana, mundo(term[0] + 3, 0, term[2] + 3.5)); await espera(150);
        if (ok && ok.ok) ok = await ana.pide('c_caja_suelta', { x: suelo.x, y: suelo.y, z: suelo.z }, 's_caja_result');
        comprueba('Ana deja una de sus cajas en el suelo del puesto', !!ok && ok.ok, ok && ok.motivo);
        pose(beto, mundo(term[0] + 3, 0, term[2] + 3.5)); await espera(150);
        ordenB.push(id);
    }
    if (idsB.length) ordenB.push(idsB.shift());
    while (ordenB.length < 2 && idsB.length) ordenB.push(idsB.shift());
    while (ordenB.length < 2 && idsA.length) ordenB.push(idsA.shift());
    const ordenA = idsA.concat(idsB);
    const antesA = ana.creditos(), antesB = beto.creditos();
    for (const id of ordenB) { const res = await entrega(beto, id); comprueba('Beto entrega ' + id, res === 'ok', res); }
    for (const id of ordenA) {
        const res = await entrega(ana, id);
        comprueba('Ana entrega ' + id, res === 'ok', res);
    }
    const liqA = await hasta(() => ana.cola.some((x) => x.type === 's_contrato_evento' && x.tipo === 'liquidado'), 5000);
    const evA = ana.cola.find((x) => x.type === 's_contrato_evento' && x.tipo === 'liquidado');
    const evB = beto.cola.find((x) => x.type === 's_contrato_evento' && x.tipo === 'liquidado');
    comprueba('se liquida, y cada uno recibe su recibo', liqA && !!evB, evA ? JSON.stringify(evA.recibo.escuadron) : '');
    if (evA && evB) {
        const total = evA.recibo.total;
        comprueba('por cajas: Beto (2) cobra el doble que Ana (1)', evB.recibo.tuParte >= 2 * evA.recibo.tuParte - 1
            && evA.recibo.tuParte + evB.recibo.tuParte === total, evA.recibo.tuParte + ' / ' + evB.recibo.tuParte + ' de ' + total);
        await hasta(() => beto.creditos() === antesB + evB.recibo.tuParte && ana.creditos() === antesA + evA.recibo.tuParte);
        comprueba('y el dinero llega a cada uno', beto.creditos() === antesB + evB.recibo.tuParte && ana.creditos() === antesA + evA.recibo.tuParte,
            ana.creditos() + ' / ' + beto.creditos());
    }
    comprueba('sale la noticia del escuadron', await hasta(() => carla.noticias.some((t) => /AnaMision y BetoMision|BetoMision y AnaMision/.test(t)
        && t.includes(peq.destinoNombre))), carla.noticias.slice(-1)[0]);

    console.log('--- Desguace a dos ---');
    const pi = (await ana.pide('c_prueba_salvamento', { planetId: MUNDO.PRINCIPAL.id, tipo: 'carguero' }, 's_prueba_salvamento')).incidente;
    comprueba('nace un carguero partido en el planeta del inicio', !!pi && pi.coop && pi.elementos.length === 2, pi ? pi.texto : '');
    const sobre = (d, alt) => ({ x: C[0] + d[0] * (MUNDO.PRINCIPAL.radius + alt), y: C[1] + d[1] * (MUNDO.PRINCIPAL.radius + alt), z: C[2] + d[2] * (MUNDO.PRINCIPAL.radius + alt) });
    const corte = (e) => [e.nx, e.ny, e.nz];
    const amarre = (e) => [e.ax, e.ay, e.az];
    const e0 = pi.elementos[0];
    // Ana a pie en la junta; Beto con la nave posada en el amarre (a los mandos).
    beto.manda('c_board', {}); await espera(150);
    tp(ana, sobre(corte(e0), 30)); tp(beto, sobre(amarre(e0), 3));
    await espera(150);
    baja(ana, sobre(corte(e0), 0.5)); await espera(150);
    pose(ana, sobre(corte(e0), 0.5)); await espera(150);
    r = await ana.pide('c_salvamento_accion', { id: pi.id, idx: 0 }, 's_salvamento_resultado');
    comprueba('Ana corta: espera a quien sostenga', r && r.ok && r.esperando && r.rol === 'corta', JSON.stringify(r));
    const antesDA = ana.creditos(), antesDB = beto.creditos();
    r = await beto.pide('c_salvamento_accion', { id: pi.id, idx: 0 }, 's_salvamento_resultado');
    comprueba('Beto sostiene con la nave: la seccion se suelta', r && r.ok && r.coop && r.botin && r.botin.length > 0, JSON.stringify(r));
    comprueba('Ana tambien recibe su botin', await hasta(() => ana.cola.some((x) => x.type === 's_salvamento_resultado' && x.coop && x.botin && x.botin.length)));
    comprueba('la paga del desguace, a medias', await hasta(() => ana.creditos() === antesDA + 750 && beto.creditos() === antesDB + 750),
        (ana.creditos() - antesDA) + ' / ' + (beto.creditos() - antesDB));
    const e1 = pi.elementos[1];
    pose(ana, sobre(amarre(e1), 0.5)); await espera(150);
    r = await ana.pide('c_salvamento_accion', { id: pi.id, idx: 1 }, 's_salvamento_resultado');
    comprueba('a pie junto al amarre no se sostiene (hace falta speeder o nave)', r && !r.ok, JSON.stringify(r));
    tp(beto, sobre(amarre(e1), 3)); pose(ana, sobre(corte(e1), 0.5)); await espera(200);
    carla.noticias = [];
    await ana.pide('c_salvamento_accion', { id: pi.id, idx: 1 }, 's_salvamento_resultado');
    r = await beto.pide('c_salvamento_accion', { id: pi.id, idx: 1 }, 's_salvamento_resultado');
    comprueba('la segunda seccion termina el carguero', r && r.ok && r.terminado, JSON.stringify(r && { t: r.terminado, m: r.motivo }));
    comprueba('noticia del desguace con los dos nombres', await hasta(() => carla.noticias.some((t) => /AnaMision/.test(t) && /BetoMision/.test(t))),
        carla.noticias.slice(-1)[0]);

    console.log('--- Contenedor de botin ---');
    ana.manda('c_board', {}); carla.manda('c_board', {});
    const punto = { x: 30000, y: 500, z: 30000 };
    tp(carla, punto); tp(beto, { x: punto.x + 40, y: punto.y, z: punto.z }); tp(ana, { x: punto.x - 300, y: punto.y, z: punto.z });
    await carla.pide('c_prueba_dote', { creditos: 1000, mineral: { Feldespato: 15, Piroxeno: 8 } }, 's_prueba_dote');
    await beto.pide('c_prueba_dote', { creditos: beto.creditos(), mineral: { Corindón: 6 } }, 's_prueba_dote');
    await espera(300);
    carla.manda('c_test_kill', {});
    comprueba('Carla recibe la clave de su contenedor', await hasta(() => carla.oyo('Clave:')), carla.avisos.slice(-1)[0]);
    const clave = (carla.avisos.find((a) => a.includes('Clave:')) || '').match(/Clave: (\d{4}-[A-Z]{2})/);
    comprueba('...con su GPS (flotando, en el inicio, donde cayo)', await hasta(() => carla.conts && carla.conts.mios.some((c) => c.estado === 'flotando'
        && c.sistema === MUNDO.INICIO && Math.abs(c.x - punto.x) < 5 && c.mineral.Feldespato === 15)), JSON.stringify(carla.conts && carla.conts.mios));
    const idK = carla.conts.mios[0].id;
    comprueba('se ve en el mundo, con su dueña en el nombre', await hasta(() => beto.mundo.some((e) => e.entityType === 'contenedor'
        && e.contenedorId === idK && /CarlaMision/.test(e.name))));
    comprueba('Carla vuelve a la vida con la bodega vacia de mineral', await hasta(() => carla.yo && !carla.yo.isDestroyed
        && !Object.values(carla.yo.cargoHold || {}).some((v) => v > 0), 12000));
    r = await ana.pide('c_loot_container', { id: idK }, 's_contenedor_result');
    comprueba('Ana, a 300 m, no llega', r && !r.ok && r.motivo === 'lejos', r && r.motivo);
    r = await beto.pide('c_loot_container', { id: 'cont_' + idK }, 's_contenedor_result');
    comprueba('Beto se lo lleva (por el id de la entidad)', r && r.ok && r.accion === 'recoge', r && r.texto);
    comprueba('...y en el inicio (alta seguridad) eso le marca criminal', r && r.criminal && await hasta(() => beto.yo && beto.yo.criminal));
    comprueba('desaparece del mundo', await hasta(() => !beto.mundo.some((e) => e.entityType === 'contenedor' && e.contenedorId === idK)));
    comprueba('el GPS de Carla se apaga', await hasta(() => carla.conts && carla.conts.mios.some((c) => c.id === idK && c.estado === 'robado'
        && c.x === undefined)), JSON.stringify(carla.conts && carla.conts.mios));
    comprueba('Beto lo lleva cerrado', await hasta(() => beto.conts && beto.conts.llevo.some((c) => c.id === idK && !c.abierto && c.mineral === undefined)));
    r = await beto.pide('c_loot_container', { id: idK, mineral: { Feldespato: 5 } }, 's_contenedor_result');
    comprueba('sin clave no saca nada', r && !r.ok && r.motivo === 'cerrado', r && r.motivo);
    r = await beto.pide('c_container_clave', { id: idK, clave: '0000-ZZ' }, 's_contenedor_result');
    comprueba('clave mala', r && !r.ok && r.motivo === 'clave_mal', r && r.motivo);
    r = await beto.pide('c_container_clave', { id: idK, clave: clave ? clave[1] : '' }, 's_contenedor_result');
    comprueba('con la clave que le "dice" Carla, abre', r && r.ok, r && r.motivo);
    r = await beto.pide('c_loot_container', { id: idK, mineral: { Piroxeno: 8 } }, 's_contenedor_result');
    comprueba('y saca los 8 de Piroxeno', r && r.ok && await hasta(() => beto.yo.cargoHold.Piroxeno === 8), r && r.texto);
    carla.avisos = [];
    beto.manda('c_test_kill', {});
    comprueba('muere Beto: el de Carla vuelve a flotar y su GPS emite', await hasta(() => carla.conts && carla.conts.mios.some((c) => c.id === idK
        && c.estado === 'flotando'))
        && carla.oyo('vuelve a emitir'));
    comprueba('...y cae otro con lo de Beto (Corindón y Piroxeno)', await hasta(() => beto.conts && beto.conts.mios.some((c) => c.mineral.Corindón === 6
        && c.mineral.Piroxeno === 8)), JSON.stringify(beto.conts && beto.conts.mios));
    const idKB = beto.conts.mios[0].id;
    comprueba('los dos se ven en el mundo', await hasta(() => ana.mundo.filter((e) => e.entityType === 'contenedor').length === 2));
    // Carla vuelve a por lo suyo.
    await hasta(() => carla.yo && !carla.yo.isDestroyed, 12000);
    const kC = carla.conts.mios.find((c) => c.id === idK);
    tp(carla, { x: kC.x + 20, y: kC.y, z: kC.z }); await espera(250);
    r = await carla.pide('c_loot_container', { id: idK }, 's_contenedor');
    comprueba('Carla abre el suyo sin clave y ve lo que hay', r && r.contenedor.mio && r.contenedor.abierto && r.contenedor.mineral.Feldespato === 15
        && r.contenedor.cajas.length === 0, JSON.stringify(r && r.contenedor));
    r = await carla.pide('c_loot_container', { id: idK, mineral: { Feldespato: 25 } }, 's_contenedor_result');
    comprueba('no le cabe mas de lo que hay', r && !r.ok && r.motivo === 'no_hay', r && r.motivo);
    r = await carla.pide('c_loot_container', { id: idK, mineral: { Feldespato: 10 } }, 's_contenedor_result');
    comprueba('elige 10 de Feldespato; el resto se queda flotando', r && r.ok && !r.vacio && await hasta(() => carla.yo.cargoHold.Feldespato === 10));
    r = await carla.pide('c_loot_container', { id: idK, mineral: { Feldespato: 5 } }, 's_contenedor_result');
    comprueba('con lo ultimo, el contenedor desaparece', r && r.ok && r.vacio && await hasta(() => !ana.mundo.some((e) => e.contenedorId === idK)));
    // Ana se lleva el de Beto y lo suelta: rescate pagado.
    const kB = beto.conts.mios.find((c) => c.id === idKB);
    tp(ana, { x: kB.x + 10, y: kB.y, z: kB.z }); await espera(250);
    r = await ana.pide('c_loot_container', { id: idKB }, 's_contenedor_result');
    comprueba('Ana se lleva el de Beto', r && r.ok, r && r.motivo);
    comprueba('el de Beto, robado', await hasta(() => beto.conts && beto.conts.mios.some((c) => c.id === idKB && c.estado === 'robado')));
    r = await ana.pide('c_drop_container', { id: idKB }, 's_contenedor_result');
    comprueba('Ana lo suelta', r && r.ok, r && r.motivo);
    comprueba('y el GPS de Beto vuelve', await hasta(() => beto.conts && beto.conts.mios.some((c) => c.id === idKB && c.estado === 'flotando')));
    r = await ana.pide('c_drop_container', { id: idKB }, 's_contenedor_result');
    comprueba('no se suelta dos veces', r && !r.ok && r.motivo === 'no_lo_llevas');

    console.log('--- Escolta ---');
    await hasta(() => beto.yo && !beto.yo.isDestroyed, 12000);
    tp(ana, naveEn(puesto)); tp(carla, naveEn(puesto)); await espera(200);
    await ana.pide('c_prueba_dote', { creditos: 5000, mineral: { Feldespato: 50 } }, 's_prueba_dote');
    const otro = ps.find((p) => p.id !== puesto.id && p.tipo !== 'puerto_industrial') || ps.find((p) => p.id !== puesto.id);
    let tab = await ana.pide('c_escoltas_pide', {}, 's_escoltas');
    comprueba('el tablon de escoltas trae destinos y lo que vale la carga', tab && tab.destinos.some((d) => d.id === otro.id) && tab.valorCarga === 400,
        tab && tab.valorCarga);
    r = await ana.pide('c_escolta_publica', { destino: otro.id, pago: 1200 }, 's_escolta_result');
    comprueba('Ana busca escolta: 1200 en garantia', r && r.ok && await hasta(() => ana.creditos() === 3800), r && r.texto);
    tab = await carla.pide('c_escoltas_pide', {}, 's_escoltas');
    const pub = tab.publicadas.find((e) => e.mercante === 'AnaMision');
    comprueba('Carla la ve publicada, sin tokens', !!pub && !JSON.stringify(pub).includes('tok'));
    r = await ana.pide('c_escolta_acepta', { id: pub.id }, 's_escolta_result');
    comprueba('Ana no puede escoltarse', r && !r.ok && r.motivo === 'tu_mismo');
    tp(carla, { x: 90000, y: 0, z: 0 }); await espera(200);
    r = await carla.pide('c_escolta_acepta', { id: pub.id }, 's_escolta_result');
    comprueba('de lejos no se acepta', r && !r.ok && r.motivo === 'lejos', r && r.motivo);
    tp(carla, naveEn(puesto)); await espera(200);
    carla.noticias = [];
    beto.noticias = [];
    r = await carla.pide('c_escolta_acepta', { id: pub.id }, 's_escolta_result');
    comprueba('de cerca, Carla acepta', r && r.ok, r && r.motivo);
    comprueba('noticia: Carla escolta a Ana', await hasta(() => beto.noticias.some((t) => /CarlaMision/.test(t) && /AnaMision/.test(t))), beto.noticias.slice(-1)[0]);
    comprueba('cada una ve a la otra (marcador)', await hasta(() => ana.escolta && ana.escolta.otro && ana.escolta.otro.nombre === 'CarlaMision'
        && carla.escolta && carla.escolta.papel === 'escolta'));
    // Llegan al destino, juntas.
    const antesC = carla.creditos();
    tp(ana, naveEn(otro)); tp(carla, naveEn(otro));
    comprueba('Ana llega con la carga y Carla cobra los 1200', await hasta(() => carla.creditos() === antesC + 1200, 6000),
        (carla.creditos() - antesC) + '');
    comprueba('...y a Ana no le vuelve nada (carga entera)', ana.creditos() === 3800, ana.creditos() + '');
    comprueba('sale la noticia con las dos', await hasta(() => beto.noticias.some((t) => /CarlaMision/.test(t) && /AnaMision/.test(t) && t.includes(otro.nombre))),
        beto.noticias.slice(-1)[0]);
    // Otra en la que Ana muere.
    tp(ana, naveEn(puesto)); tp(carla, naveEn(puesto)); await espera(200);
    r = await ana.pide('c_escolta_publica', { destino: otro.id, pago: 1000 }, 's_escolta_result');
    tab = await carla.pide('c_escoltas_pide', {}, 's_escoltas');
    const pub2 = tab.publicadas.find((e) => e.mercante === 'AnaMision');
    r = await carla.pide('c_escolta_acepta', { id: pub2.id }, 's_escolta_result');
    comprueba('segunda escolta en marcha', r && r.ok, r && r.motivo);
    const antesC2 = carla.creditos();
    ana.manda('c_test_kill', {});
    comprueba('Ana muere: le vuelve la garantia entera', await hasta(() => ana.creditos() === 3800, 5000), ana.creditos() + '');
    comprueba('...y Carla no cobra', carla.creditos() === antesC2 && await hasta(() => carla.oyo('ha caído antes de llegar')));
    tab = await carla.pide('c_escoltas_pide', {}, 's_escoltas');
    comprueba('en su lista queda fallida', tab.mias.some((e) => e.id === pub2.id && e.estado === 'fallida' && e.motivo === 'muerte'));

    for (const p of [ana, beto, carla]) p.ws.close();
    servidor.kill();
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.error('ERROR', e); process.exit(1); });
