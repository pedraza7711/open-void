/**
 * EL SEGURO DE LAS ARMAS CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/armamento_en_juego.js
 *
 * Un piloto entra con las armas en seguro: el cañon, el misil y el laser de
 * combate se rechazan. c_armamento las arma (y el world_state lo dice) y otra
 * vez las devuelve al seguro, cortando el laser si estaba disparando.
 */
const WebSocket = require('ws');
const { prepara } = require('./_servidor');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

(async () => {
    const url = await prepara();
    const ws = new WebSocket(url);
    const st = { yo: '', nave: null, rechazos: [], denegados: [], ecos: 0 };
    ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoSeguro', password: 'BancoSeguro123' })));
    ws.on('message', (raw) => {
        const m = JSON.parse(raw.toString());
        if (m.type === 's_init') st.yo = m.playerId;
        if (m.type === 's_disparo_rechazado') st.rechazos.push(m.motivo);
        if (m.type === 's_missile_denied') st.denegados.push(m.motivo);
        if (m.type === 's_disparo' && m.attackerId === st.yo) st.ecos++;
        if (m.type === 's_world_state') st.nave = (m.ships || []).find((s) => s.id === st.yo) || st.nave;
    });
    const envia = (m) => ws.send(JSON.stringify(m));
    const t0 = Date.now();
    while (!st.nave && Date.now() - t0 < 8000) await espera(50);
    const n = st.nave;
    const disparo = (cseq) => envia({ type: 'c_disparo', ox: n.x, oy: n.y, oz: n.z,
        dx: n.headingX, dy: n.headingY, dz: n.headingZ, tv: Date.now(), cseq });

    console.log('--- En seguro ---');
    comprueba('entra con las armas en seguro', st.nave.armado === false, String(st.nave.armado));
    disparo(1);
    envia({ type: 'c_fire_missile' });
    await espera(400);
    comprueba('el cañon no dispara', st.rechazos.includes('seguro') && st.ecos === 0, JSON.stringify(st.rechazos));
    comprueba('el misil tampoco, y dice por que', st.denegados.some((d) => /seguro/i.test(d)), JSON.stringify(st.denegados));

    console.log('--- Armadas ---');
    envia({ type: 'c_armamento' });
    await espera(400);
    comprueba('c_armamento las arma', st.nave.armado === true, String(st.nave.armado));
    st.rechazos = [];
    disparo(2);
    await espera(400);
    comprueba('ya no se rechaza por el seguro', !st.rechazos.includes('seguro'), JSON.stringify(st.rechazos) + ' ecos ' + st.ecos);

    console.log('--- Otra vez en seguro ---');
    envia({ type: 'c_armamento' });
    await espera(400);
    comprueba('vuelve al seguro', st.nave.armado === false, String(st.nave.armado));
    envia({ type: 'c_armamento', on: false });
    await espera(300);
    comprueba('con on:false se queda en seguro (no alterna)', st.nave.armado === false, String(st.nave.armado));

    ws.close();
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO OK');
    process.exit(fallos ? 1 : 0);
})().catch((e) => { console.error(e); process.exit(2); });
