/**
 * LOS SISTEMAS PREPARADOS EN OTRO HILO SON LOS DE SIEMPRE
 *
 *     node server/tests/generador_sistemas.js
 *
 * generador_sistemas.js calcula las ciudades y los pueblos de un sistema nuevo
 * en un worker_thread mientras el piloto carga el salto. Aqui un piloto salta
 * a cinco sistemas sin visitar dos veces: con el generador y sin el
 * (NAVES_SIN_GENERADOR=1, todo en el hilo del juego como antes). Lo que el
 * servidor manda al llegar (s_system_changed: ciudades, puestos y ruinas;
 * los yacimientos y las bases nacen al azar) tiene que ser identico byte a byte. Y con el generador el
 * servidor no se para: el peor retraso de su bucle de eventos mientras salta
 * baja mucho (NAVES_CRONO).
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const net = require('net');
const WebSocket = require('ws');
const M = require('./_mundo');
const Galaxia = require('../galaxia');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
const puertoLibre = () => new Promise((res) => { const s = net.createServer(); s.listen(0, '127.0.0.1', () => { const p = s.address().port; s.close(() => res(p)); }); });

const ini = Galaxia.estrellaDe(M.INICIO);
const DESTINOS = Galaxia.estrellasCerca(ini.x, ini.y, Galaxia.RANGO_SALTO).filter((e) => e.id !== M.INICIO)
    .map((e) => e.id).slice(0, 5);

async function ronda(conGenerador) {
    const puerto = await puertoLibre();
    const datos = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_generador_'));
    const h = spawn(process.execPath, [path.join(__dirname, '..', 'server.js')], {
        cwd: path.join(__dirname, '..'),
        env: Object.assign({}, process.env, { PORT: String(puerto), NAVES_DATA: datos, NAVES_CRONO: '1', NAVES_CRONO_MS: '500',
            NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0', NAVES_SIN_GENERADOR: conGenerador ? '' : '1' }),
        stdio: ['ignore', 'pipe', 'ignore'],
    });
    let lagMax = 0, midiendo = false, preparados = 0;
    h.stdout.on('data', (b) => {
        for (const l of String(b).split('\n')) {
            if (l.includes('preparado fuera del hilo')) preparados++;
            if (!midiendo || !l.startsWith('[CRONO] ')) continue;
            try { const f = JSON.parse(l.slice(8)); if (f.lag) lagMax = Math.max(lagMax, f.lag.max); } catch (e) { /* rota */ }
        }
    });
    await M.listo(puerto);
    const ws = new WebSocket('ws://127.0.0.1:' + puerto);
    const llegadas = new Map();
    const aridos = [];
    let estado = '';
    ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'Generador', password: 'Genera12345' })));
    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        // Lo determinista (yacimientos y bases nacen al azar en cada arranque, con o sin generador).
        if (m.type === 's_system_changed') {
            const fijo = {};
            // En los aridos los circuitos esquivan bases, que nacen al azar: ahi solo se mira que los haya.
            for (const [pid, p] of Object.entries(m.planetCities || {})) {
                const fam = (p.perfil && p.perfil.familia) || '';
                const arido = fam === 'arido' || fam === 'canon';
                fijo[pid] = { cities: p.cities, puestos: p.puestos, pois: p.pois, circuitos: arido ? (p.circuitos || []).length : p.circuitos };
                if (arido) aridos.push({ pid, bases: (p.bases || []).length, circuitos: (p.circuitos || []).length });
            }
            llegadas.set(m.systemId, JSON.stringify(fijo));
        }
        if (m.type === 's_salto') {
            estado = m.estado + (m.motivo ? ' ' + m.motivo : '');
            if (m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
        }
    });
    await espera(3000);
    await espera(1500);
    midiendo = true;
    for (const d of DESTINOS) {
        ws.send(JSON.stringify({ type: 'c_salto', destino: d }));
        const t0 = Date.now();
        while (!llegadas.has(d) && Date.now() - t0 < 40000) await espera(100);
        if (!llegadas.has(d)) console.log(`     (no llega a ${d}: ${estado})`);
        await espera(1200);
    }
    midiendo = false;
    ws.close();
    h.kill();
    await espera(500);
    try { fs.rmSync(datos, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    return { llegadas, lagMax, preparados, aridos };
}

(async () => {
    console.log('destinos:', DESTINOS.join(' '));
    const sin = await ronda(false);
    const con = await ronda(true);
    comprueba('los saltos llegan (sin y con generador)', DESTINOS.every((d) => sin.llegadas.has(d) && con.llegadas.has(d)));
    comprueba('el otro hilo los prepara todos', con.preparados >= DESTINOS.length, String(con.preparados));
    const distintos = DESTINOS.filter((d) => sin.llegadas.get(d) !== con.llegadas.get(d));
    for (const d of distintos.slice(0, 1)) {
        const x = sin.llegadas.get(d) || '', y = con.llegadas.get(d) || '';
        let i = 0; while (i < x.length && x[i] === y[i]) i++;
        console.log('     primera diferencia en ' + d + ' (caracter ' + i + '):\n       sin: ' + x.slice(Math.max(0, i - 150), i + 80)
            + '\n       con: ' + y.slice(Math.max(0, i - 150), i + 80));
    }
    comprueba('ciudades, pueblos, ruinas y circuitos, identicos byte a byte', distintos.length === 0,
        distintos.length ? 'distintos: ' + distintos.join(' ') : DESTINOS.map((d) => `${d} ${Math.round((con.llegadas.get(d) || '').length / 1024)} KB`).join(', '));
    comprueba('los aridos tienen sus bases y circuitos', con.aridos.length > 0 && con.aridos.every((a) => a.bases > 0 && a.circuitos > 0),
        con.aridos.map((a) => `${a.pid}: ${a.bases} bases, ${a.circuitos} circuitos`).join('; ') || 'ninguno arido entre los destinos');
    comprueba('y el servidor se para mucho menos al llegar', con.lagMax < sin.lagMax * 0.7,
        `peor paron del bucle: sin ${Math.round(sin.lagMax)} ms, con ${Math.round(con.lagMax)} ms`);
    console.log(fallos ? `\n${fallos} MAL` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
