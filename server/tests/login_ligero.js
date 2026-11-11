/**
 * EL LOGIN NO REPITE LAS CIUDADES
 *
 *     node server/tests/login_ligero.js
 *
 * s_init (antes de autenticar) ya trae ciudades, pueblos y circuitos del
 * sistema de inicio (~900 KB). Tras el c_auth se mandaban OTRA VEZ enteros en
 * s_housing_list solo para marcar la casa propia. El cliente nuevo (c_auth con
 * delta: 1) recibe ahora solo las casas ("casas"); el viejo, lo de siempre.
 * Y con solo eso el dueño reconoce su casa al volver a entrar.
 */
const fs = require('fs');
const path = require('path');
const os = require('os');
const WebSocket = require('ws');
const M = require('./_mundo');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_login_ligero_'));
const TOKEN = 'tok_login_ligero_1';
const P = M.parcela();
fs.writeFileSync(path.join(DATOS, 'viviendas.json'), JSON.stringify({ version: 1, casas: [{
    id: 'casa_' + M.PRINCIPAL.id + '_0_ligero', ownerToken: TOKEN, ownerName: 'Ligero', systemId: M.INICIO,
    planetId: M.PRINCIPAL.id, nx: P.nx, ny: P.ny, nz: P.nz, platformRadius: P.platformRadius, deckRadius: P.deckRadius,
    terreno: require('../planet_terrain.js').TERRAIN_VERSION, asiento: require('../viviendas.js').ASIENTO,
    talud: 12, baseRadius: P.baseRadius, seed: 12.5, nivel: 1, createdAt: Date.now() }] }));

/** Entra y cuenta lo que llega; la casa vista como la veria NetworkManager tras s_housing_list. */
function entra(url, nombre, delta) {
    return new Promise((res) => {
        const ws = new WebSocket(url);
        const r = { bytes: {}, ciudades: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'Ligero12345', token: TOKEN, delta: delta ? 1 : undefined })));
        ws.on('message', (raw) => {
            const m = JSON.parse(raw);
            r.bytes[m.type] = (r.bytes[m.type] || 0) + raw.length;
            if (m.type === 's_init') r.ciudades = m.planetCities;
            if (m.type === 's_housing_list') {
                if (m.casas) for (const [pid, cs] of Object.entries(m.casas)) { if (r.ciudades[pid]) r.ciudades[pid].houses = cs; }
                else r.ciudades = m.planetCities;
                r.lista = m;
            }
        });
        setTimeout(() => { ws.close(); res(r); }, 3500);
    });
}

require('./_servidor').prepara({ NAVES_DATA: DATOS }).then(async (url) => {
    const viejo = await entra(url, 'Ligero', false);
    const nuevo = await entra(url, 'Ligero', true);
    const kb = (r) => Math.round((r.bytes.s_housing_list || 0) / 1024);
    comprueba('el cliente viejo recibe las ciudades enteras otra vez', !!(viejo.lista && viejo.lista.planetCities), `${kb(viejo)} KB`);
    comprueba('el nuevo, solo las casas', !!(nuevo.lista && nuevo.lista.casas && !nuevo.lista.planetCities), `${kb(nuevo)} KB`);
    const casa = (r) => ((r.ciudades && r.ciudades[M.PRINCIPAL.id] && r.ciudades[M.PRINCIPAL.id].houses) || [])[0];
    comprueba('y el dueño reconoce su casa igual', casa(nuevo) && casa(nuevo).mio === true && casa(viejo) && casa(viejo).mio === true);
    // Los bancos de peces nadan (cambian entre un login y el otro): fuera de la comparacion.
    const sinPeces = (c) => JSON.stringify(c, (k, v) => (k === 'cardumenes' ? undefined : v));
    const a = sinPeces(nuevo.ciudades), b = sinPeces(viejo.ciudades);
    let i = 0; while (i < a.length && a[i] === b[i]) i++;
    comprueba('lo demas que tiene el nuevo es lo mismo que el viejo', a === b, a === b ? '' : 'nuevo ...' + a.slice(Math.max(0, i - 120), i + 60) + '\n        viejo ...' + b.slice(Math.max(0, i - 120), i + 60));
    console.log(fallos ? `\n${fallos} MAL` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
});
