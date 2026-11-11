// EL SALTO GALACTICO contra un servidor de verdad (dos arranques).
//
//     node server/tests/galaxia_en_juego.js
//
// Primer arranque, con su propia carpeta de datos:
//   - el mapa llega centrado en el sistema de inicio, con su alcance y estrellas generadas;
//   - el servidor RECHAZA: un destino fuera de alcance, uno que no existe y
//     el propio sistema;
//   - un salto se carga y se cancela a peticion del piloto;
//   - otro se carga, y a los ~6 s la nave esta en un sistema GENERADO: con
//     su nombre, sus planetas en el estado del mundo, ciudades y perfil (los
//     que no son gaseosos) en el paquete fijo, y su estacion;
//   - el sistema queda apuntado como visitado (galaxia.json).
// Segundo arranque, sobre los mismos datos: el piloto vuelve a entrar y
// aparece en ese sistema generado, que el servidor ha vuelto a cargar.
// Tercer arranque: el piloto, parado 5 m sobre la capa de nubes de un
// gigante gaseoso -justo lo que en un planeta con suelo le posaria solo-:
// no se posa, no se le ofrece aterrizar y c_land no hace nada.

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Galaxia = require('../galaxia');
const Receta = require('../receta_planeta');
const Terreno = require('../planet_terrain');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_galaxia_'));
const PUERTO = 8197;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s); el inicio es G0_0: _mundo.js.
const { listo, INICIO } = require('./_mundo');
const URL = 'ws://127.0.0.1:' + PUERTO;
const NOMBRE = 'PilotoGalaxia', CLAVE = 'BancoIFCS123';

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function esperaA(cond, ms, que) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await espera(100); }
    console.log('  (agotado esperando: ' + que + ')');
    return false;
}

function arranca() {
    return spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            // El salto pide morro y velocidad hacia la estrella (salto.js): aqui no se vuela.
            NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }),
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

function entra() {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket(URL, { maxPayload: 64 * 1024 * 1024 });
        const c = { ws, id: null, yo: null, mundo: [], sistema: null, ciudades: null, mapa: null, saltos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: NOMBRE, password: CLAVE })));
        ws.on('message', (b) => {
            const d = JSON.parse(b.toString());
            if (d.type === 's_init') c.id = d.playerId;
            else if (d.type === 's_auth_success') resolve(c);
            else if (d.type === 's_system_changed') { c.sistema = d.systemId; c.nombreSistema = d.systemName; c.ciudades = d.planetCities; }
            else if (d.type === 's_world_state') {
                c.mundo = d.ships; c.sistemaMundo = d.systemId;
                c.yo = d.ships.find((s) => s.id === c.id) || c.yo;
            } else if (d.type === 's_mapa_galaxia') c.mapa = d;
            else if (d.type === 's_salto') {
                c.saltos.push(d);
                // Cargado, el motor espera la palanca: se tira enseguida.
                if (d.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            }
            else if (d.type === 's_contratos') c.tablon = d;
        });
        ws.on('error', reject);
    });
}

async function main() {
    console.log('--- Primer arranque ---');
    let srv = arranca();
    await listo(PUERTO);
    const c = await entra();
    const manda = (o) => c.ws.send(JSON.stringify(o));
    await esperaA(() => c.yo !== null, 8000, 'primer estado');

    manda({ type: 'c_mapa_galaxia' });
    await esperaA(() => c.mapa, 5000, 'el mapa');
    const m = c.mapa || { estrellas: [] };
    comprueba('el mapa llega centrado en el sistema de inicio', m.centro === INICIO, m.centro);
    comprueba('con el alcance del motor', m.rango === Galaxia.RANGO_SALTO, String(m.rango));
    const enRango = m.estrellas.filter((e) => !e.nucleo && e.distancia <= m.rango);
    const lejos = m.estrellas.find((e) => e.distancia > m.rango + 0.5);
    comprueba('hay estrellas generadas al alcance', enRango.length > 0, enRango.map((e) => e.id).join(', '));
    comprueba('el de inicio se ve con su nombre', m.estrellas.some((e) => e.id === INICIO && !!e.nombre));

    console.log('--- Lo que el servidor no deja ---');
    const motivoDe = async (destino) => {
        const n = c.saltos.length;
        manda({ type: 'c_salto', destino });
        await esperaA(() => c.saltos.length > n, 3000, 'respuesta al salto');
        return c.saltos[c.saltos.length - 1] || {};
    };
    let r = await motivoDe(lejos ? lejos.id : 'G999_999');
    comprueba('fuera de alcance: rechazado', r.estado === 'rechazado' && r.motivo === 'lejos', JSON.stringify(r));
    r = await motivoDe('G-0_x');
    comprueba('un destino que no existe: rechazado', r.estado === 'rechazado' && r.motivo === 'destino');
    r = await motivoDe(INICIO);
    comprueba('el propio sistema: rechazado', r.estado === 'rechazado');

    console.log('--- Cargar y cancelar ---');
    const destino = enRango[0];
    r = await motivoDe(destino.id);
    comprueba('el salto se carga', r.estado === 'cargando' && r.segundos > 0, JSON.stringify(r));
    manda({ type: 'c_salto_cancela' });
    await esperaA(() => c.saltos.some((s) => s.estado === 'cancelado'), 3000, 'cancelacion');
    comprueba('y se cancela', c.saltos.some((s) => s.estado === 'cancelado' && s.motivo === 'piloto'));
    await espera(7000);
    comprueba('cancelado, no salta', c.sistemaMundo === INICIO || c.sistemaMundo === undefined, c.sistemaMundo);

    console.log('--- El salto ---');
    r = await motivoDe(destino.id);
    const llega = await esperaA(() => c.saltos.some((s) => s.estado === 'hecho') && c.sistema === destino.id
        && c.sistemaMundo === destino.id, 15000, 'llegar');
    comprueba(`llega a ${destino.id}`, llega, c.nombreSistema);
    const planetas = c.mundo.filter((e) => e.entityType === 'planet');
    comprueba('su estado del mundo tiene planetas', planetas.length >= 1, planetas.map((p) => p.name).join(' | '));
    comprueba('y su estacion', c.mundo.some((e) => e.entityType === 'station'));
    const fijo = c.ciudades || {};
    const conSuelo = planetas.filter((p) => p.planetType !== 'gas');
    comprueba('cada planeta con suelo trae ciudades y su perfil', conSuelo.every((p) =>
        fijo[p.id] && fijo[p.id].cities.length > 0 && fijo[p.id].perfil), `${conSuelo.length} con suelo`);
    // Un gaseoso no tiene suelo: ni ciudades de verdad ni puestos, solo sus
    // refinerias flotantes sobre las nubes (planet_cities.js, generateGaseras).
    comprueba('un gaseoso, si hay, solo con refinerias flotantes y sin puestos', planetas.filter((p) => p.planetType === 'gas').every((p) =>
        fijo[p.id] && fijo[p.id].cities.length > 0 && fijo[p.id].cities.every((ci) => ci.flotante && ci.role === 'gasera')
        && fijo[p.id].puestos.length === 0 && fijo[p.id].perfil.gas));
    const yo = c.yo || {};
    comprueba('la nave aparece fuera de toda atmosfera', !yo.isInAtmosphere);
    // Completo quiere decir con trabajo: el tablon de un puesto del sistema
    // nuevo tiene ofertas (los contratos guardaban en cache solo los puestos
    // que habia al arrancar).
    const puesto = conSuelo.map((p) => (fijo[p.id].puestos || [])[0]).find(Boolean);
    let ofertas = 0;
    for (let k = 0; puesto && k < 30 && ofertas === 0; k++) {
        c.tablon = null;
        manda({ type: 'c_contratos_pide', puestoId: puesto.id });
        await esperaA(() => c.tablon, 2000, 'el tablon');
        ofertas = c.tablon && c.tablon.ofertas ? c.tablon.ofertas.length : 0;
        if (ofertas === 0) await espera(1000);
    }
    comprueba('el tablon de un puesto del sistema nuevo tiene ofertas', ofertas > 0,
        puesto ? `${puesto.id}: ${ofertas} ofertas` : 'sin puesto');
    comprueba('el mapa ahora esta centrado en el nuevo sistema', await (async () => {
        c.mapa = null; manda({ type: 'c_mapa_galaxia' });
        await esperaA(() => c.mapa, 5000, 'mapa nuevo');
        return c.mapa && c.mapa.centro === destino.id && c.mapa.estrellas.some((e) => e.id === destino.id && e.conocido);
    })());

    c.ws.close();
    await espera(1500);
    await mata(srv);
    let vis = [];
    try { vis = JSON.parse(fs.readFileSync(path.join(DATOS, 'galaxia.json'), 'utf8')).visitados; } catch (e) { /* */ }
    comprueba('queda apuntado como visitado', vis.includes(destino.id), JSON.stringify(vis));

    console.log('--- Segundo arranque, mismos datos ---');
    srv = arranca();
    await listo(PUERTO);
    const c2 = await entra();
    const vuelve = await esperaA(() => c2.sistema === destino.id && c2.sistemaMundo === destino.id, 10000, 'volver al sistema');
    comprueba('el piloto reaparece en el sistema generado', vuelve, `${c2.sistema} / ${c2.sistemaMundo}`);
    comprueba('con sus planetas', c2.mundo.filter((e) => e.entityType === 'planet').length === planetas.length);
    c2.ws.close();
    await espera(1500);
    await mata(srv);

    console.log('--- Tercer arranque: sobre un gigante gaseoso ---');
    // El gaseoso mas cercano al inicio que haya en la galaxia, buscado y no
    // escrito: si cambia el generador, el banco sigue encontrando uno.
    // Con la generacion que tiene cada sistema en los datos de ESTE servidor
    // (su carpeta temporal), no en los del juego: aqui G-3_-1 se visito ahora,
    // en la generacion de ahora, y en el juego es de la 1.
    let gal = {};
    try { gal = JSON.parse(fs.readFileSync(path.join(DATOS, 'galaxia.json'), 'utf8')); } catch (e) { /* */ }
    const genBanco = (id) => ((gal.visitados || []).includes(id) ? ((gal.generacion || {})[id] || 1) : Galaxia.GENERACION);
    let gas = null;
    for (let rr = 1; rr < 30 && !gas; rr++) {
        for (let x = -rr; x <= rr && !gas; x++) for (let y = -rr; y <= rr && !gas; y++) {
            const e = Galaxia.estrella(x, y);
            if (!e || e.nucleo) continue;
            const g = Galaxia.definicion(e.id, genBanco(e.id)).entities.find((t) => t.type === 'planet' && Receta.receta(t.receta).planetType === 'gas');
            if (g) gas = { sistema: e.id, ent: g, r: Receta.receta(g.receta) };
        }
    }
    comprueba('hay un gigante gaseoso en la galaxia', !!gas, gas ? `${gas.ent.id} en ${gas.sistema}` : '');
    if (!gas) return;
    // La capa de nubes, con la amplitud del relieve de verdad (amplitud(R): por encima
    // de 21 km ya no crece con el radio).
    const nub = gas.r.radius + Terreno.MIN_HEIGHT + 0.5 * Terreno.amplitud(gas.r.radius);
    const dir = [0.3, 0.8, 0.52];
    const nd = Math.hypot(...dir);
    const sobre = nub + 5;
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const ficha = Object.values(pj.jugadores).find((f) => f.name === NOMBRE) || Object.values(pj.jugadores)[0];
    Object.assign(ficha, { systemId: gas.sistema, x: gas.ent.x + dir[0] / nd * sobre, y: gas.ent.y + dir[1] / nd * sobre,
        z: gas.ent.z + dir[2] / nd * sobre, isLanded: false, isParked: false, speed: 0 });
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    srv = arranca();
    await listo(PUERTO);
    const c3 = await entra();
    await esperaA(() => c3.sistemaMundo === gas.sistema && c3.yo, 10000, 'entrar en el sistema del gaseoso');
    await espera(3000);
    const y3 = c3.yo || {};
    comprueba('esta junto al gaseoso', c3.sistemaMundo === gas.sistema && Math.abs(Math.hypot(y3.x - gas.ent.x, y3.y - gas.ent.y, y3.z - gas.ent.z) - nub) < 60,
        `a ${(Math.hypot(y3.x - gas.ent.x, y3.y - gas.ent.y, y3.z - gas.ent.z) - nub).toFixed(1)} m de las nubes`);
    comprueba('parado sobre las nubes, NO se posa', !y3.isLanded);
    comprueba('no se le ofrece aterrizar', !y3.canLand);
    c3.ws.send(JSON.stringify({ type: 'c_land' }));
    await espera(2500);
    comprueba('y c_land no hace nada', !(c3.yo || {}).isLanded && !(c3.yo || {}).landingMode);
    comprueba('el bioma dice donde esta', /gaseoso/.test((c3.yo || {}).currentBiome || ''), (c3.yo || {}).currentBiome);
    c3.ws.close();
    await espera(500);
    await mata(srv);
}

main().catch((e) => { console.log(e); fallos++; }).finally(() => {
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
});
