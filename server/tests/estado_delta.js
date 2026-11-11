/**
 * EL ESTADO POR DIFERENCIAS DA LO MISMO QUE LA FOTO COMPLETA
 *
 *     node server/tests/estado_delta.js
 *
 * Dos pilotos en el mismo sistema: A pide diferencias (c_auth con delta: 1,
 * s_world_delta) y B la foto completa de siempre (s_world_state). Unos
 * cuantos pilotos mas vuelan alrededor, entran y se van. En cada tick (mismo
 * "n") lo que A rehace -con la misma cuenta que NetworkManager.gd,
 * _estado_sistema- tiene que ser exactamente lo que ve B: las mismas
 * entidades, en el mismo orden, con los mismos campos (B se ve entero a si
 * mismo y A lo ve sin los campos privados). Y pesa mucho menos.
 */
const WebSocket = require('ws');
const M = require('./_mundo');
const { CAMPOS_PRIVADOS, publica } = require('../juego/bucle.js');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

/** La cuenta del cliente (NetworkManager.gd, _estado_sistema), en JS. */
function rehace() {
    const st = { cache: new Map(), orden: [], n: -1, sis: '', pedidas: 0 };
    st.aplica = (m) => {
        if (m.type === 's_world_state') {
            st.cache.clear(); st.orden = []; st.n = m.n === undefined ? -1 : m.n; st.sis = m.systemId;
            for (const s of m.ships) { st.orden.push(s.id); st.cache.set(s.id, Object.assign({}, s)); }
            return m.ships;
        }
        if (m.systemId !== st.sis || st.n < 0 || m.previo !== st.n) { st.n = -1; st.pedidas++; return null; }
        st.n = m.n;
        if (m.ids) {
            st.orden = m.ids;
            for (const id of [...st.cache.keys()]) if (!m.ids.includes(id)) st.cache.delete(id);
        }
        const mezcla = (e, c) => {
            for (const [k, v] of Object.entries(c)) {
                if (k.startsWith('~')) e[k.slice(1)] = Object.assign({}, e[k.slice(1)] || {}, v);
                else e[k] = v;
            }
            return e;
        };
        for (const [id, c] of Object.entries(m.cambios)) st.cache.set(id, mezcla(st.cache.get(id) || {}, c));
        for (const [id, ks] of Object.entries(m.quita)) { const e = st.cache.get(id); if (e) for (const k of ks) delete e[k]; }
        if (m.yo) {
            const e = mezcla(st.cache.get(m.yo.id) || {}, m.yo.c);
            for (const k of m.yo.q) delete e[k];
            st.cache.set(m.yo.id, e);
        }
        return st.orden.map((id) => st.cache.get(id)).filter(Boolean).map((e) => Object.assign({}, e));
    };
    return st;
}

function piloto(url, nombre, delta) {
    const p = { ws: new WebSocket(url), id: null, bytes: 0, porN: new Map(), mensajes: 0, deltas: 0 };
    p.st = rehace();
    p.ws.on('open', () => p.ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: 'Delta12345', delta: delta ? 1 : undefined })));
    p.ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        if (m.type === 's_init') p.id = m.playerId;
        if (m.type !== 's_world_state' && m.type !== 's_world_delta') return;
        p.bytes += raw.length; p.mensajes++;
        if (m.type === 's_world_delta') p.deltas++;
        const naves = delta ? p.st.aplica(m) : m.ships;
        if (m.type === 's_world_state') p.completas = (p.completas || []).concat([m.n]);
        if (!naves && delta) p.ws.send(JSON.stringify({ type: 'c_world_full' }));
        if (naves) p.porN.set(m.n, naves);
    });
    return p;
}

require('./_servidor').prepara({ NAVES_TEST_CAJAS: '1' }).then(async (url) => {
    const A = piloto(url, 'DeltaA', true);
    const B = piloto(url, 'DeltaB', false);
    await espera(2500);
    // Los que vuelan alrededor (y uno que entra y se va a media prueba).
    const otros = [];
    const c = M.ciudad(M.PRINCIPAL);
    for (let i = 0; i < 6; i++) {
        const o = piloto(url, 'DeltaO' + i, i % 2 === 0);
        otros.push(o);
    }
    await espera(2000);
    const sitio = (k) => M.pose(M.PRINCIPAL, [c.nx + k * 0.002, c.ny, c.nz - k * 0.002], 60 + k * 20);
    for (const [k, p] of [A, B, ...otros].entries()) {
        const s = sitio(k);
        p.ws.send(JSON.stringify({ type: 'c_prueba_tp', x: s.x, y: s.y, z: s.z }));
    }
    let seq = 0;
    const vuelo = setInterval(() => {
        for (const p of [A, B, ...otros]) {
            p.ws.send(JSON.stringify({ type: 'c_flight_input', seq: seq++, yaw: Math.sin(seq / 30), pitch: 0.1, roll: 0, throttle: 0.7, lift: 0, strafe: 0 }));
        }
    }, 50);
    for (const p of [A, B]) { p.bytes = 0; p.mensajes = 0; p.deltas = 0; }
    await espera(4000);
    otros[5].ws.close();                                   // uno se va
    const tarde = piloto(url, 'DeltaTarde', false);       // y otro llega
    await espera(2000);
    A.ws.send(JSON.stringify({ type: 'c_world_full' }));  // y A pide foto completa a media partida
    await espera(4000);
    clearInterval(vuelo);
    await espera(500);

    // Comparar tick a tick.
    let comparados = 0, distintos = 0, primero = '';
    for (const [n, deB] of B.porN) {
        const deA = A.porN.get(n);
        if (!deA) continue;
        comparados++;
        const idsA = deA.map((s) => s.id).join(','), idsB = deB.map((s) => s.id).join(',');
        let mal = idsA !== idsB ? `ids distintos en n=${n}` : '';
        for (let i = 0; !mal && i < deB.length; i++) {
            let b = Object.assign({}, deB[i]);
            const a = Object.assign({}, deA[i]);
            if (b.id === B.id) b = publica(b);   // A ve a B como lo ven los demas (sin lo privado)
            if (b.id === A.id) continue;                                      // A se ve entero; B no (abajo)
            // El orden de las claves no importa (un Dictionary de Godot no lo usa).
            const canon = (o) => JSON.stringify(Object.keys(o).sort().map((k) => [k, o[k]]));
            if (canon(a) !== canon(b)) {
                const k = [...new Set([...Object.keys(a), ...Object.keys(b)])].find((k) => JSON.stringify(a[k]) !== JSON.stringify(b[k]));
                mal = `n=${n} ${b.id}.${k}: A ${JSON.stringify(a[k])} B ${JSON.stringify(b[k])}`;
            }
        }
        if (mal) { distintos++; if (!primero) primero = mal; }
    }
    // Lo de A visto por A: lo publico igual que lo ve B, y lo privado igual que en su ultima foto completa.
    const canon = (o) => JSON.stringify(Object.keys(o).sort().map((k) => [k, o[k]]));
    let malYo = '', yoComparados = 0;
    for (const [n, deB] of B.porN) {
        const deA = A.porN.get(n);
        if (!deA) continue;
        const a = deA.find((s) => s.id === A.id), b = deB.find((s) => s.id === A.id);
        if (!a || !b) continue;
        yoComparados++;
        const aPub = publica(a);
        if (!malYo && canon(aPub) !== canon(b)) malYo = 'n=' + n + ' lo publico de A no cuadra';
    }
    const nFoto = (A.completas || []).slice(-1)[0];
    const foto = A.porN.get(nFoto), antes = A.porN.get(nFoto - 1) || A.porN.get([...A.porN.keys()].filter((k) => k < nFoto).pop());
    if (foto && antes) {
        const f = foto.find((s) => s.id === A.id), r = antes.find((s) => s.id === A.id);
        for (const k of ['credits', 'cargoHold', 'cargoUsed']) {
            if (!malYo && JSON.stringify(f[k]) !== JSON.stringify(r[k])) malYo = 'lo privado (' + k + ') no cuadra con la foto';
        }
        if (!malYo && !('credits' in r)) malYo = 'A no tiene sus campos privados';
    }
    comprueba('A se rehace bien a si mismo (con lo privado)', !malYo && yoComparados > 50 && !!foto, malYo || `${yoComparados} ticks`);
    comprueba('A recibe diferencias', A.deltas > A.mensajes * 0.8, `${A.deltas} de ${A.mensajes}`);
    comprueba('se comparan muchos ticks', comparados >= 60, `${comparados}`);
    comprueba('lo rehecho es identico a la foto completa', distintos === 0, distintos ? `${distintos} distintos; ${primero}` : '');
    const ahorro = 1 - A.bytes / Math.max(1, B.bytes);
    comprueba('y pesa mucho menos', ahorro > 0.5, `A ${(A.bytes / 1024).toFixed(0)} KB, B ${(B.bytes / 1024).toFixed(0)} KB (-${Math.round(ahorro * 100)} %)`);
    comprueba('no hizo falta pedir foto completa (salvo la pedida)', A.st.pedidas === 0, `${A.st.pedidas}`);
    tarde.ws.close();
    console.log(fallos ? `\n${fallos} MAL` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
});
