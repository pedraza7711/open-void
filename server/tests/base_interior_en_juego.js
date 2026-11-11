/**
 * EL INTERIOR DE UNA BASE DEL DESIERTO Y SU LIMPIEZA, CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/base_interior_en_juego.js
 *
 * Una base en un planeta de cañon con todos sus guardias de fuera muertos menos uno y su
 * interior ya vaciado (data/bases.json), sin IA (NAVES_TEST_SIN_ENEMIGOS):
 *   - junto a la compuerta del heroe, c_base_entra mete al piloto en el
 *     interior: s_estacion con el kit de la base y sus salas colosales,
 *   - lejos de la compuerta se niega,
 *   - desde la esclusa, c_estacion_sale lo deja A PIE fuera, delante de la
 *     compuerta, y vuelve a estar en la zona de la base,
 *   - al tumbar al ultimo guardia de fuera la base queda limpia
 *     (s_base_limpia, s_bases con limpia) y se apunta en disco,
 *   - pasado su plazo se va, y nace otra en otro sitio con su noticia.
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

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const Estaciones = require('../estaciones.js');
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
        NAVES_BASES_TICK_MS: '1000', NAVES_TEST_SIN_ENEMIGOS: '1',
        NAVES_BASE_LIMPIA_MS: '6000', NAVES_BASE_MUDANZA_MS: '2000' }),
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
            if (m.type === 's_estacion_denegada') p.negadas = (p.negadas || []).concat([m.razon]);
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

    // Todos los de fuera muertos menos el blanco, y el interior vacio.
    base.muertos = plano.guardias.filter((g) => g.id !== blanco.id).map((g) => g.id);
    const F = Bases.FACCIONES[plano.faccion];
    const ev = { id: base.id + '_int', tipo: 'base', baseId: base.id, nivel: 3,
        semilla: (Math.imul(base.semilla >>> 0, 2654435761) ^ 0x5eed) >>> 0,
        faccion: { id: plano.faccion, nombre: F.nombre, atuendos: F.atuendos, armas: F.armas } };
    const desc0 = Estaciones.genera(ev.semilla, ev.nivel, { tema: 'base_desierto', faccion: ev.faccion });
    ev.totalEnemigos = desc0.enemigos.length;
    ev.enemigosMuertos = desc0.enemigos.map((e) => e.id);
    base.interior = ev;

    let s = arranca(); await listo(PUERTO);
    const t = await token('Asaltante');
    const t2 = await token('Companera');
    await mata(s);
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const lejos = aMundo(6000, suelo(6000, 0) + 3, 0);
    Object.assign(pj.jugadores[t], { systemId: kaisu.systemId, x: lejos.x, y: lejos.y, z: lejos.z, rotY: 0, rotX: 0 });
    Object.assign(pj.jugadores[t2], { systemId: kaisu.systemId, x: lejos.x + 20, y: lejos.y, z: lejos.z, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    fs.writeFileSync(path.join(DATOS, 'bases.json'), JSON.stringify({ version: 1,
        planetas: { [kaisu.id]: { bases: [base], pendientes: [], seq: 1 } } }));

    s = arranca(); await listo(PUERTO);
    const A = await piloto('Asaltante');
    const pose = (x, y, z, tipo = 'c_foot_pose') => {
        const w = aMundo(x, y, z);
        const q = Puestos.aPlaneta(base, x, 0, z); const l = Math.hypot(q.x, q.y, q.z);
        manda(A, { type: tipo, x: w.x, y: w.y, z: w.z, headingX: base.ex[0], headingY: base.ex[1], headingZ: base.ex[2],
            upX: q.x / l, upY: q.y / l, upZ: q.z / l });
    };
    const pu = plano.puerta;
    const FR = [[0, -1], [1, 0], [0, 1], [-1, 0]][pu.lado || 0];
    // Lejos de la compuerta: no deja.
    pose(2500, suelo(2500, 0), 0, 'c_disembark');
    await espera(400);
    const x1 = pu.x + FR[0] * 25, z1 = pu.z + FR[1] * 25;
    pose(x1, suelo(x1, z1), z1);
    await hasta(() => A.zonas.some((z) => z.dentro), 3000);
    manda(A, { type: 'c_base_entra', baseId: base.id });
    await hasta(() => (A.negadas || []).length > 0, 2000);
    comprueba('lejos de la compuerta no deja entrar', !A.ultimo.s_estacion && (A.negadas || []).length > 0, (A.negadas || []).join(' / '));
    // Junto a la compuerta
    const x2 = pu.x + FR[0] * 2.5, z2 = pu.z + FR[1] * 2.5;
    pose(x2, suelo(x2, z2), z2);
    await espera(300);
    manda(A, { type: 'c_base_entra', baseId: base.id });
    await hasta(() => A.ultimo.s_estacion, 3000);
    const se = A.ultimo.s_estacion;
    comprueba('junto a la compuerta entra en el interior', !!se && se.base === base.id, se ? se.evId : '');
    const d = se ? se.desc : { celdas: [] };
    const colos = [...new Set(d.celdas.filter((c) => c.tam === 3).map((c) => c.mod))];
    comprueba('  con el kit de la base y sus salas colosales', d.kit === 'base' && colos.includes('mando_central'), colos.join(', '));
    comprueba('  y el interior que ya estaba vacio sigue vacio', se && se.enemigos.length === 0);
    await hasta(() => A.zonas.some((z) => !z.dentro), 2000);
    comprueba('  (dentro ya no cuenta como en la zona de fuera)', A.zonas.some((z) => !z.dentro));
    // Cooperativo: una compañera entra por la misma compuerta, a la misma instancia.
    const B = await piloto('Companera');
    const poseB = (x, y, z, tipo = 'c_foot_pose') => {
        const w = aMundo(x, y, z);
        const q = Puestos.aPlaneta(base, x, 0, z); const l = Math.hypot(q.x, q.y, q.z);
        manda(B, { type: tipo, x: w.x, y: w.y, z: w.z, headingX: base.ex[0], headingY: base.ex[1], headingZ: base.ex[2],
            upX: q.x / l, upY: q.y / l, upZ: q.z / l });
    };
    poseB(x2 + 1, suelo(x2 + 1, z2), z2, 'c_disembark');
    await espera(300);
    poseB(x2 + 1, suelo(x2 + 1, z2), z2);
    await hasta(() => B.zonas.some((z) => z.dentro), 3000);
    manda(B, { type: 'c_base_entra', baseId: base.id });
    await hasta(() => B.ultimo.s_estacion, 3000);
    comprueba('una compañera entra en la misma instancia', B.ultimo.s_estacion && B.ultimo.s_estacion.evId === se.evId);
    await hasta(() => A.ultimo.s_estacion_estado && A.ultimo.s_estacion_estado.jugadores.length === 2, 3000);
    comprueba('  y se ven los dos dentro', A.ultimo.s_estacion_estado && A.ultimo.s_estacion_estado.jugadores.length === 2);
    B.ws.close();
    // A la esclusa y fuera
    const sal = d.entrada.salida;
    manda(A, { type: 'c_foot_pose', x: sal.px, y: 0, z: sal.pz, headingX: 0, headingY: 0, headingZ: -1, upX: 0, upY: 1, upZ: 0 });
    await espera(200);
    A.zonas = [];
    manda(A, { type: 'c_estacion_sale' });
    await hasta(() => A.ultimo.s_estacion_fuera, 3000);
    const fu = A.ultimo.s_estacion_fuera;
    comprueba('al salir queda a pie, delante de la compuerta', fu && fu.aPie && fu.base === base.id
        && Math.hypot(fu.pos.x - pu.x, fu.pos.z - pu.z) < 4, fu ? JSON.stringify(fu.pos) : '');
    await hasta(() => A.zonas.some((z) => z.dentro), 3000);
    comprueba('  y vuelve a estar en la zona de la base', A.zonas.some((z) => z.dentro));

    // El ultimo guardia de fuera: con el, la base queda limpia.
    await hasta(() => A.ultimo.s_inventario, 2000);
    const i = A.ultimo.s_inventario.inv.huecos.findIndex((h) => h && h.id === 'rifle_precision');
    manda(A, { type: 'c_inv_equipa', hueco: i });
    await hasta(() => A.ultimo.s_mano_estado && A.ultimo.s_mano_estado.arma === 'rifle_precision', 2000);
    manda(A, { type: 'c_mano_recarga' });
    await espera(Armas.ARMAS.rifle_precision.recarga * 1000 + 300);
    pose(sitio.x, sitio.y, sitio.z);
    await espera(250);
    const o = { x: sitio.x, y: sitio.y + Armas.OJOS, z: sitio.z };
    const c = { x: blanco.x, y: blanco.y + 1.2, z: blanco.z };
    manda(A, { type: 'c_mano_dispara', apunta: true, ox: o.x, oy: o.y, oz: o.z, dx: c.x - o.x, dy: c.y - o.y, dz: c.z - o.z });
    await hasta(() => A.ultimo.s_base_limpia, 3000);
    comprueba('al caer el ultimo, la base queda limpia', !!A.ultimo.s_base_limpia, A.ultimo.s_base_limpia ? A.ultimo.s_base_limpia.texto : '');
    await hasta(() => A.ultimo.s_bases && A.ultimo.s_bases.bases.some((b) => b.id === base.id && b.limpia), 2000);
    comprueba('  y el sistema la ve limpia (s_bases)', A.ultimo.s_bases && A.ultimo.s_bases.bases.some((b) => b.id === base.id && b.limpia));
    await espera(1500);
    const disco = JSON.parse(fs.readFileSync(path.join(DATOS, 'bases.json'), 'utf8'));
    const bd = disco.planetas[kaisu.id].bases.find((b) => b.id === base.id);
    comprueba('  apuntado en data/bases.json', bd && bd.limpiadaEn > 0);

    // Fase 5: la mudanza. Con los plazos cortos del banco (NAVES_BASE_LIMPIA_MS,
    // NAVES_BASE_MUDANZA_MS), la limpia se va y nace otra en otro sitio, con
    // su noticia.
    await hasta(() => A.ultimo.s_bases && !A.ultimo.s_bases.bases.some((b) => b.id === base.id), 15000);
    comprueba('pasado su plazo, la base limpia desaparece', A.ultimo.s_bases && !A.ultimo.s_bases.bases.some((b) => b.id === base.id));
    await hasta(() => A.ultimo.s_base_noticia, 15000);
    const nb = A.ultimo.s_base_noticia;
    comprueba('  y nace otra, con su noticia', !!nb && nb.baseId !== base.id, nb ? nb.texto : '');
    // La noticia puede llegar antes que la lista de bases que ya la trae.
    await hasta(() => nb && A.ultimo.s_bases && A.ultimo.s_bases.bases.some((b) => b.id === nb.baseId), 5000);
    const nueva = A.ultimo.s_bases && A.ultimo.s_bases.bases.find((b) => nb && b.id === nb.baseId);
    comprueba('  en otro sitio (lejos de la vieja)', !!nueva
        && Math.acos(Math.min(1, nueva.nx * base.nx + nueva.ny * base.ny + nueva.nz * base.nz)) * kaisu.radius > 3000,
    nueva ? (Math.acos(Math.min(1, nueva.nx * base.nx + nueva.ny * base.ny + nueva.nz * base.nz)) * kaisu.radius / 1000).toFixed(1) + ' km' : '');

    A.ws.close();
    await mata(s);
    fs.rmSync(DATOS, { recursive: true, force: true });
    console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
