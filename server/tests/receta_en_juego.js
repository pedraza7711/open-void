// Un planeta GENERADO por semilla (receta_planeta.js), en el juego de verdad.
//
//     node server/tests/receta_en_juego.js
//
// Levanta un servidor propio (_servidor.js), entra con un piloto en el
// sistema de inicio (desde el wipe del 15/10/2026 todo planeta es generado)
// y comprueba lo que le llega del planeta principal y de sus lunas:
//   - el planeta generado esta en el estado del mundo con la forma de su
//     receta (semilla del relieve, tipo, mar) y el nombre que sale de ella;
//   - en el paquete fijo de ciudades trae su PERFIL (paleta, cielo, nubes)
//     identico al de la receta, y tiene ciudades y puestos como cualquiera;
//   - las lunas, igual: su receta, su perfil, su ciudad y sus puestos;
//   - el perfil no viaja en el tick de 10 Hz (seria repetir ~1 KB por
//     planeta diez veces por segundo).

const WebSocket = require('E:/naves mmo/server/node_modules/ws');
const Receta = require('../receta_planeta');

const M = require('./_mundo');
const ID_NUEVO = M.PRINCIPAL.id;
const SEMILLA = M.PRINCIPAL.receta;
const TOKEN = 'banco_receta_' + Date.now();

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

const espera = (ms) => new Promise((r) => setTimeout(r, ms));

async function esperaA(cond, limiteMs, que) {
    const t0 = Date.now();
    while (Date.now() - t0 < limiteMs) {
        if (cond()) return true;
        await espera(100);
    }
    console.log('  (agotado el tiempo esperando: ' + que + ')');
    return false;
}

function conecta(url) {
    return new Promise((resolve) => {
        const ws = new WebSocket(url, { maxPayload: 64 * 1024 * 1024 });
        const c = { ws, id: null, ultimo: null, mundo: [], ciudades: null, sistema: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'BancoReceta', token: TOKEN })));
        ws.on('message', (raw) => {
            const d = JSON.parse(raw);
            if (d.type === 's_init') { c.id = d.playerId; c.sistema = d.systemId; c.ciudades = d.planetCities; resolve(c); }
            else if (d.type === 's_system_changed') { c.sistema = d.systemId; c.ciudades = d.planetCities; }
            else if (d.type === 's_world_state') {
                c.mundo = d.ships;
                const mia = d.ships.find((s) => s.id === c.id);
                if (mia) c.ultimo = mia;
            }
        });
        ws.on('error', (e) => { console.log('error de red: ' + e.message); process.exit(1); });
    });
}

async function main() {
    const url = await require('./_servidor').prepara();
    const c = await conecta(url);
    const manda = (o) => c.ws.send(JSON.stringify(o));
    await esperaA(() => c.ultimo !== null, 8000, 'primer estado');

    await esperaA(() => c.sistema === M.INICIO && c.ciudades && c.mundo.some((s) => s.id === ID_NUEVO), 10000, 'el sistema de inicio');
    comprueba('entra en el sistema de inicio', c.sistema === M.INICIO, c.sistema);

    const r = Receta.receta(SEMILLA);
    const p = c.mundo.find((s) => s.id === ID_NUEVO);
    console.log('--- El planeta generado, en el estado del mundo ---');
    comprueba('esta en el estado del sistema', !!p);
    if (p) {
        comprueba('su semilla del relieve es la de la receta', p.terrainSeed === r.terrainSeed, `${p.terrainSeed} / ${r.terrainSeed}`);
        comprueba('su tipo es el de la receta', p.planetType === r.planetType, `${p.planetType} / ${r.planetType}`);
        comprueba('su mar es el de la receta', p.seaLevel === r.seaLevel, `${p.seaLevel} / ${r.seaLevel}`);
        comprueba('su nombre sale de la receta', String(p.name).includes(r.nombre), p.name);
        comprueba('el perfil NO viaja en el tick', p.perfil === undefined);
    }

    console.log('--- El paquete fijo de ciudades ---');
    const fijo = c.ciudades && c.ciudades[ID_NUEVO];
    comprueba('el planeta generado tiene su entrada', !!fijo);
    if (fijo) {
        comprueba('trae perfil', !!fijo.perfil);
        comprueba('el perfil es exactamente el de la receta',
            JSON.stringify(fijo.perfil) === JSON.stringify(Receta.paraCliente(r)));
        comprueba('tiene su ciudad (una)', (fijo.cities || []).length === 1, `${(fijo.cities || []).length}`);
        comprueba('tiene sus puestos de carga (10 o mas)', (fijo.puestos || []).length >= 10, `${(fijo.puestos || []).length}`);
    }
    console.log('--- Las lunas ---');
    for (const l of M.LUNAS) {
        const fl = c.ciudades && c.ciudades[l.id];
        const rl = Receta.receta(l.receta);
        comprueba(l.id + ': en el mundo con su radio de luna', c.mundo.some((s) => s.id === l.id && s.radius === l.radius), String(l.radius));
        comprueba(l.id + ': su perfil es el de su receta', !!fl && JSON.stringify(fl.perfil) === JSON.stringify(Receta.paraCliente(rl)));
        comprueba(l.id + ': una ciudad y sus puestos', !!fl && fl.cities.length === 1 && fl.puestos.length >= 10,
            fl ? `${fl.cities.length} ciudad, ${fl.puestos.length} puestos` : '');
    }

    c.ws.close();
}

main().then(() => {
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
}).catch((e) => { console.log(e); process.exit(1); });
