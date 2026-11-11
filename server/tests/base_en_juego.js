/**
 * A PIE JUNTO A UNA BASE DEL DESIERTO, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/base_en_juego.js
 *
 * base_ia.js ya prueba a los guardias por separado (tests/base_ia.js). Aqui,
 * un piloto que se baja en un planeta de cañon con una base escrita en data/bases.json: que
 * al acercarse a pie entra en la zona (s_base_zona, con los guardias), que el
 * kit le da el rifle de precision, que con la mira tumba a un centinela de un
 * tiro, que la base entra en alarma, que el guardia queda muerto en disco y
 * deja su bolsa, que los guardias le disparan y le quitan salud, y que al
 * alejarse sale de la zona.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Armas = require('../armas_mano.js');
const Puestos = require('../puestos.js');
const T = require('../planet_terrain.js');
const Cities = require('../planet_cities.js');
const BM = require('../bases_mundo.js');
const BaseIA = require('../base_ia.js');
const Bases = require('../bases.js');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_base_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1',
        NAVES_BASES_TICK_MS: '1000' }),
    cwd: RAIZ, stdio: ['ignore', process.env.VER ? 'inherit' : 'ignore', 'inherit'],
});
const mata = (s) => new Promise((res) => {
    const plazo = setTimeout(res, 4000);
    s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    s.kill();
});
function token(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoBase1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, yo: '', ultimo: {}, disparos: [], saludes: [], caidas: [], zonas: [], alarmas: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoBase1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') p.yo = m.playerId;
            if (m.type === 's_mano_disparo') p.disparos.push(m);
            if (m.type === 's_pie_salud') p.saludes.push(m.salud);
            if (m.type === 's_base_cae') p.caidas.push(m);
            if (m.type === 's_base_zona') p.zonas.push(m);
            if (m.type === 's_base_alarma') p.alarmas.push(m);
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

(async () => {
    // El planeta de cañon mas cercano al inicio (antes Kaisu, planet_jita_2): las
    // bases solo nacen en los aridos. Su sistema se apunta como visitado.
    const M = require('./_mundo');
    const kaisu = Object.assign({}, M.buscaPlaneta((p) => M.familia(p) === 'canon'));
    M.visita(DATOS, kaisu.systemId);
    kaisu.cities = M.ciudades(kaisu);
    kaisu.pois = Cities.generatePOIs(kaisu);
    kaisu.puestos = Puestos.generaPuestos(kaisu, kaisu.cities, Cities.generateDeposits(kaisu), kaisu.pois);
    let semilla = 7;
    const azar = () => { semilla = (semilla * 1664525 + 1013904223) >>> 0; return semilla / 4294967296; };
    const base = BM.nace(kaisu, [], azar, 0);
    const plano = BM.plano(base);
    const suelo = BM.sueloDe(base);
    console.log('[BASE] ' + base.id + ' ' + base.arquetipo + ', ' + plano.guardias.length + ' guardias');
    // A local -> mundo
    const aMundo = (x, y, z) => {
        const q = Puestos.aPlaneta(base, x, y, z);
        return { x: kaisu.x + q.x, y: kaisu.y + q.y, z: kaisu.z + q.z };
    };

    // El blanco: un centinela de torre (no se mueve), y un sitio en el suelo a
    // 40-90 m desde donde se le vea.
    const inst = BaseIA.crea(base, plano, suelo);
    let blanco = null, sitio = null;
    for (const g of plano.guardias.filter((q) => q.tipo !== 'patrulla')) {
        for (let k = 0; k < 48 && !sitio; k++) {
            const a = k / 48 * Math.PI * 2;
            const r = 40 + (k % 3) * 20;
            const x = g.x + Math.sin(a) * r, z = g.z + Math.cos(a) * r;
            if (!Bases.puntoLibre(inst.solidos, x, z, 1.0)) continue;
            const y = suelo(x, z);
            if (BaseIA.aLaVista(inst, { x, y: y + Armas.OJOS, z }, { x: g.x, y: g.y + 1.7, z: g.z })) {
                blanco = g;
                sitio = { x, y, z };
            }
        }
        if (sitio) break;
    }
    comprueba('hay un centinela a la vista desde algun sitio del suelo', !!sitio,
        sitio ? blanco.id + ' (' + blanco.tipo + ', ' + blanco.y.toFixed(1) + ' m) desde ' + sitio.x.toFixed(0) + ',' + sitio.z.toFixed(0) : '');
    if (!sitio) process.exit(1);

    let s = arranca(); await listo(PUERTO);
    const t = await token('Infiltrado');
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    // La nave, posada lejos: a 6 km, fuera de los antiaereos.
    const lejos = aMundo(6000, suelo(6000, 0) + 3, 0);
    Object.assign(pj.jugadores[t], { systemId: kaisu.systemId, x: lejos.x, y: lejos.y, z: lejos.z, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    fs.writeFileSync(path.join(DATOS, 'bases.json'), JSON.stringify({ version: 1,
        planetas: { [kaisu.id]: { bases: [base], pendientes: [], seq: 1 } } }));

    s = arranca(); await listo(PUERTO);
    const A = await piloto('Infiltrado');
    const up = (() => { const q = Puestos.aPlaneta(base, sitio.x, 0, sitio.z); const l = Math.hypot(q.x, q.y, q.z); return [q.x / l, q.y / l, q.z / l]; })();
    const pose = (x, y, z, tipo = 'c_foot_pose') => {
        const w = aMundo(x, y, z);
        manda(A, { type: tipo, x: w.x, y: w.y, z: w.z, headingX: base.ex[0], headingY: base.ex[1], headingZ: base.ex[2],
            upX: up[0], upY: up[1], upZ: up[2] });
    };
    // Se baja lejos y va andando (aqui, de golpe) hasta el sitio.
    pose(2500, suelo(2500, 0), 0, 'c_disembark');
    await espera(600);
    comprueba('a 2,5 km no esta en la zona de la base', A.zonas.length === 0);
    pose(sitio.x, sitio.y, sitio.z);
    await hasta(() => A.zonas.some((z) => z.dentro), 3000);
    const zona = A.zonas.find((z) => z.dentro);
    comprueba('al acercarse entra en la zona', !!zona, zona ? zona.nombre + ', ' + zona.guardias.length + ' guardias' : '');
    comprueba('  con los guardias en pie', zona && zona.guardias.length === plano.guardias.length);
    await hasta(() => A.ultimo.s_inventario && A.ultimo.s_mano_estado, 2000);
    const inv = A.ultimo.s_inventario.inv;
    const i = inv.huecos.findIndex((h) => h && h.id === 'rifle_precision');
    comprueba('el kit trae el rifle de precision', i >= 0);
    manda(A, { type: 'c_inv_equipa', hueco: i });
    await hasta(() => A.ultimo.s_mano_estado.arma === 'rifle_precision', 2000);
    manda(A, { type: 'c_mano_recarga' });
    await hasta(() => A.ultimo.s_mano_estado.cargador === 5, 2000);
    comprueba('con el rifle en la mano y 5 en el cargador', A.ultimo.s_mano_estado.arma === 'rifle_precision'
        && A.ultimo.s_mano_estado.cargador === 5, JSON.stringify(A.ultimo.s_mano_estado));
    await espera(Armas.ARMAS.rifle_precision.recarga * 1000 + 200);

    // A la cabeza, con la mira.
    const o = { x: sitio.x, y: sitio.y + Armas.OJOS, z: sitio.z };
    const cab = { x: blanco.x, y: blanco.y + 1.7, z: blanco.z };
    pose(sitio.x, sitio.y, sitio.z);
    await espera(150);
    manda(A, { type: 'c_mano_dispara', apunta: true, ox: o.x, oy: o.y, oz: o.z, dx: cab.x - o.x, dy: cab.y - o.y, dz: cab.z - o.z });
    await hasta(() => A.caidas.length > 0, 2500);
    const mio = A.disparos.find((d) => d.por === A.yo);
    comprueba('el disparo se ve en la zona, en el marco de la base', mio && mio.base === base.id,
        mio ? mio.que + ' ' + mio.id + (mio.cabeza ? ' (cabeza)' : '') : 'sin disparo');
    comprueba('el centinela cae de un tiro', A.caidas.some((c) => c.id === blanco.id), JSON.stringify(A.caidas));
    await hasta(() => A.alarmas.some((m) => m.alarma), 2000);
    comprueba('la base entra en alarma', A.alarmas.some((m) => m.alarma) || (A.ultimo.s_base_estado && A.ultimo.s_base_estado.alarma));
    await hasta(() => A.ultimo.s_base_bolsas, 1500);
    comprueba('deja una bolsa con botin', A.ultimo.s_base_bolsas && A.ultimo.s_base_bolsas.bolsas.length === 1
        && A.ultimo.s_base_bolsas.bolsas[0].cosas.length > 0);
    // El ultimo estado recibido puede ser de antes del disparo (con la maquina
    // cargada llega tarde): se espera al siguiente.
    await hasta(() => A.ultimo.s_base_estado && !A.ultimo.s_base_estado.guardias.some((g) => g.id === blanco.id), 3000);
    const est = A.ultimo.s_base_estado;
    comprueba('y ya no esta entre los guardias', est && !est.guardias.some((g) => g.id === blanco.id));

    // Los guardias responden: tiros de 'g:' y salud que baja (o al menos tiros).
    await hasta(() => A.disparos.some((d) => String(d.por).startsWith('g:')), 20000);
    const suyos = A.disparos.filter((d) => String(d.por).startsWith('g:'));
    comprueba('los guardias disparan', suyos.length > 0, suyos.length + ' tiros');
    await hasta(() => A.saludes.length > 0, 15000);
    comprueba('  y le quitan salud', A.saludes.length > 0, A.saludes.join(','));

    // En disco
    await espera(1500);
    const disco = JSON.parse(fs.readFileSync(path.join(DATOS, 'bases.json'), 'utf8'));
    const bd = disco.planetas[kaisu.id].bases.find((b) => b.id === base.id);
    comprueba('el guardia queda muerto en data/bases.json', bd && bd.muertos.includes(blanco.id));
    comprueba('  y su bolsa tambien', bd && Array.isArray(bd.bolsas) && bd.bolsas.length >= 1);

    // Se aleja
    pose(2500, suelo(2500, 0), 0);
    await hasta(() => A.zonas.some((z) => !z.dentro), 3000);
    comprueba('al alejarse sale de la zona', A.zonas.some((z) => !z.dentro));

    A.ws.close();
    await mata(s);
    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
