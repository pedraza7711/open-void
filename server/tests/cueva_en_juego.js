/**
 * UNA CUEVA CON EL SERVIDOR DE VERDAD
 *
 *     node server/tests/cueva_en_juego.js
 *
 * tolmo_ia.js y cuevas.js ya se prueban por separado. Aquí, un piloto en el planeta del inicio:
 * que las cuevas llegan con los datos del planeta; que a pie fuera de la cueva no está en su zona;
 * que al poner los pies en la entrada del interior entra (s_base_zona con baseId cueva:...) y le
 * llega el estado del tolmo (dormido); que con el cofre cerrado y el tolmo vivo no se abre; que al
 * acercarse a la guarida el tolmo se despierta; que le dispara, le baja la vida y lo mata; que el
 * cofre se abre y deja una bolsa con botín que se puede coger; que todo queda en data/cuevas.json; y
 * que al volver a salir deja la zona.
 *
 * La vida del tolmo y su daño, rebajados en data/ajustes.json para que el banco sea corto.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Armas = require('../armas_mano.js');
const Cuevas = require('../cuevas.js');
const M = require('./_mundo');

const PUERTO = 8099;
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cueva_'));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const arranca = () => spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_POSADO: '1' }),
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
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoCueva1' })));
        ws.on('message', (b) => { const m = JSON.parse(b.toString()); if (m.type === 's_auth_success') { ws.close(); resolve(m.token); } });
    });
}
function piloto(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const p = { ws, nombre, yo: '', ultimo: {}, zonas: [], estados: [], piedras: [], saludes: [], sucesos: [], cofres: [], ciudades: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'BancoCueva1' })));
        ws.on('message', (b) => {
            let m;
            try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_init') { p.yo = m.playerId; p.ciudades = m.planetCities || null; }
            if (m.planetCities && !p.ciudades) p.ciudades = m.planetCities;
            if (m.type === 's_base_zona') p.zonas.push(m);
            if (m.type === 's_cueva_estado') p.estados.push(m);
            if (m.type === 's_cueva_piedra') p.piedras.push(m);
            if (m.type === 's_pie_salud') p.saludes.push(m.salud);
            if (m.type === 's_cueva_suceso') p.sucesos.push(m);
            if (m.type === 's_cueva_cofre') p.cofres.push(m);
            p.ultimo[m.type] = m;
        });
        const t = setInterval(() => { if (p.yo) { clearInterval(t); resolve(p); } }, 100);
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
    const pl = M.PRINCIPAL;
    fs.writeFileSync(path.join(DATOS, 'ajustes.json'), JSON.stringify({ valores: {
        tolmo_salud: 300, tolmo_dano_zarpazo: 1, tolmo_dano_piedra: 1, tolmo_dano_puno: 1 } }));
    let s = arranca(); await M.listo(PUERTO);
    const t = await token('Espeleologo');
    await mata(s);
    // La nave posada en el planeta del inicio, junto a su ciudad.
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const c = M.ciudad(pl);
    const cerca = M.pose(pl, [c.nx, c.ny, c.nz], 40);
    Object.assign(pj.jugadores[t], { systemId: pl.systemId, x: cerca.x, y: cerca.y, z: cerca.z, rotY: 0, rotX: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));

    s = arranca(); await M.listo(PUERTO);
    const A = await piloto('Espeleologo');
    await hasta(() => A.ciudades, 3000);
    const datos = A.ciudades && A.ciudades[pl.id];
    const cuevas = (datos && datos.cuevas) || [];
    comprueba('las cuevas llegan con los datos del planeta', cuevas.length >= 2, cuevas.map((x) => x.nombre).join(' · '));
    if (!cuevas.length) { await mata(s); process.exit(1); }
    const cv = cuevas[0];
    comprueba('  con su plano y su guarida', cv.plano.piezas.length >= 5 && !!cv.guarida.cofre, cv.plano.piezas.map((p) => p.n).join(' > '));
    const enMundo = (l, interior = true) => {
        const q = Cuevas.aPlaneta(cv, l.x, l.y, l.z, interior);
        return { x: pl.x + q.x, y: pl.y + q.y, z: pl.z + q.z };
    };
    const up = [cv.nx, cv.ny, cv.nz];
    const pose = (l, tipo = 'c_foot_pose', interior = true) => {
        const w = enMundo(l, interior);
        manda(A, { type: tipo, x: w.x, y: w.y, z: w.z, headingX: cv.ex[0], headingY: cv.ex[1], headingZ: cv.ex[2],
            upX: up[0], upY: up[1], upZ: up[2] });
    };

    // Fuera, delante de la boca: no está en la cueva.
    pose(Cuevas.fueraDeBoca(cv), 'c_disembark', false);
    await espera(700);
    comprueba('delante de la boca no está en la zona de la cueva', !A.zonas.some((z) => z.dentro && String(z.baseId).startsWith('cueva:')));
    // Pasa el umbral: en la entrada del interior.
    pose(Cuevas.entrada(cv));
    await hasta(() => A.zonas.some((z) => z.dentro), 3000);
    const zona = A.zonas.find((z) => z.dentro);
    comprueba('en la entrada del interior entra en la zona', zona && zona.baseId === 'cueva:' + cv.id, zona ? zona.nombre : '');
    await hasta(() => A.estados.length > 0, 2000);
    comprueba('  le llega el tolmo, dormido', A.estados.length > 0 && A.estados[A.estados.length - 1].tolmo.estado === 'dormido');

    // El arma
    await hasta(() => A.ultimo.s_inventario && A.ultimo.s_mano_estado, 2000);
    const inv = A.ultimo.s_inventario.inv;
    const i = inv.huecos.findIndex((h) => h && h.id === 'rifle_precision');
    if (i >= 0) {
        manda(A, { type: 'c_inv_equipa', hueco: i });
        await hasta(() => A.ultimo.s_mano_estado.arma === 'rifle_precision', 2000);
    }
    manda(A, { type: 'c_mano_recarga' });
    const arma = A.ultimo.s_mano_estado.arma;
    await espera(((Armas.ARMAS[arma] || {}).recarga || 2) * 1000 + 300);
    comprueba('con un arma cargada', A.ultimo.s_mano_estado.cargador > 0, arma + ' ×' + A.ultimo.s_mano_estado.cargador);

    // Con el tolmo vivo, el cofre no se abre
    const cof = cv.guarida.cofre;
    const junto = { x: cof.x + 1.6, y: cof.y, z: cof.z };
    pose(junto);
    await espera(400);
    manda(A, { type: 'c_cueva_cofre' });
    await hasta(() => A.cofres.length > 0, 2000);
    comprueba('con el tolmo vivo el cofre no se abre', A.cofres.length > 0 && !A.cofres[0].ok, A.cofres[0] && A.cofres[0].razon);
    await hasta(() => A.estados.some((e) => e.tolmo.estado !== 'dormido'), 4000);
    comprueba('al acercarse a la guarida el tolmo se despierta', A.estados.some((e) => e.tolmo.estado !== 'dormido'),
        A.estados[A.estados.length - 1].tolmo.estado);

    // A tiros
    const tolmo = () => A.estados[A.estados.length - 1].tolmo;
    let tiros = 0;
    const desde = { x: cv.guarida.centro.x, y: cv.guarida.centro.y, z: cv.guarida.centro.z };
    pose(desde);
    await espera(300);
    while (tolmo().salud > 0 && tiros < 40) {
        const tm = tolmo();
        const o = { x: desde.x, y: desde.y + Armas.OJOS, z: desde.z };
        const blanco = { x: tm.x, y: tm.y + 4.2, z: tm.z };
        if (A.ultimo.s_mano_estado.cargador <= 0) {
            manda(A, { type: 'c_mano_recarga' });
            await espera(((Armas.ARMAS[arma] || {}).recarga || 2) * 1000 + 300);
        }
        manda(A, { type: 'c_mano_dispara', apunta: true, ox: o.x, oy: o.y, oz: o.z, dx: blanco.x - o.x, dy: blanco.y - o.y, dz: blanco.z - o.z, n: tiros });
        tiros++;
        await espera(((Armas.ARMAS[arma] || {}).cadencia || 0.5) * 1000 + 120);
    }
    await hasta(() => tolmo().estado === 'muerto', 3000);
    comprueba('le baja la vida y lo mata', tolmo().estado === 'muerto', tiros + ' tiros');
    comprueba('  y se cuenta que muere', A.sucesos.some((x) => x.que === 'muere'));

    // El cofre
    pose(junto);
    await espera(400);
    const antes = A.cofres.length;
    manda(A, { type: 'c_cueva_cofre' });
    await hasta(() => A.cofres.length > antes, 2000);
    const abierto = A.cofres[A.cofres.length - 1];
    comprueba('con el tolmo muerto el cofre se abre', abierto && abierto.ok, abierto && abierto.ok ? abierto.botin.map((b) => b.n + ' ' + b.id).join(', ') : abierto && abierto.razon);
    await hasta(() => A.ultimo.s_base_bolsas && A.ultimo.s_base_bolsas.bolsas.some((b) => b.id === abierto.bolsaId), 2000);
    comprueba('  y deja una bolsa con el botín', !!(A.ultimo.s_base_bolsas && A.ultimo.s_base_bolsas.bolsas.some((b) => b.id === abierto.bolsaId)));
    const invAntes = JSON.stringify(A.ultimo.s_inventario.inv.huecos);
    manda(A, { type: 'c_estacion_bolsa', bolsaId: abierto.bolsaId });
    await hasta(() => JSON.stringify(A.ultimo.s_inventario.inv.huecos) !== invAntes, 2500);
    comprueba('  que se puede coger', JSON.stringify(A.ultimo.s_inventario.inv.huecos) !== invAntes);
    const otra = A.cofres.length;
    manda(A, { type: 'c_cueva_cofre' });
    await hasta(() => A.cofres.length > otra, 2000);
    comprueba('abierto, ya no da más', A.cofres.length > otra && !A.cofres[A.cofres.length - 1].ok, A.cofres[A.cofres.length - 1].razon);

    // Al salir de la cueva, fuera de la zona
    pose(Cuevas.fueraDeBoca(cv), 'c_foot_pose', false);
    await hasta(() => A.zonas.some((z) => !z.dentro), 2000);
    comprueba('al volver a la boca sale de la zona', A.zonas.some((z) => !z.dentro && z.baseId === 'cueva:' + cv.id));

    await mata(s);
    const disco = JSON.parse(fs.readFileSync(path.join(DATOS, 'cuevas.json'), 'utf8'));
    const e = disco.cuevas[cv.id];
    comprueba('en data/cuevas.json: tolmo muerto y cofre abierto', e && e.tolmoMuertoEn > 0 && e.cofreAbiertoEn > 0 && e.cofrePor === 'Espeleologo');

    console.log('FIN cueva_en_juego: ' + fallos + ' fallos');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.log('MAL ' + e.stack); process.exit(1); });
