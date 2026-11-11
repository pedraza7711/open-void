/**
 * MISILES, CABLEADOS AL JUEGO DE VERDAD
 *
 *     node server/tests/misiles_en_juego.js
 *
 * server/tests/misiles.js mide el guiado sin red. Esto levanta el servidor
 * y comprueba con un cliente lo que solo se rompe en el cableado:
 *
 *   - que sin objetivo el servidor dice POR QUE no lanza, en vez de callar,
 *   - que el misil sale (s_missile_launched), que VIAJA -aparece en el
 *     estado del mundo en posiciones distintas- y que pega (s_missile_hit)
 *     tras un rato, no al instante,
 *   - que el impacto le quita de verdad escudo al pirata,
 *   - y que el cargador baja y se ve en el estado del mundo, que es de
 *     donde lo lee el HUD.
 */
const WebSocket = require('ws');

let WS_URL = 'ws://localhost:8080';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const espera = async (cond, ms) => {
    const t0 = Date.now();
    while (!cond() && Date.now() - t0 < ms) await new Promise((r) => setTimeout(r, 100));
    return cond();
};

// El dron pirata del sistema mas cercano al inicio (el inicio no tiene piratas): se salta alli.
const MUNDO = require('./_mundo');
const CAZA = MUNDO.buscaSistema((e) => e.faccion === 'pirata' && /Drone/.test(e.name || ''), MUNDO.Galaxia.RANGO_SALTO);
const PIRATA = CAZA.entidad.id;

async function run() {
    const ws = new WebSocket(WS_URL);
    await new Promise((r) => ws.on('open', r));
    const envia = (o) => ws.send(JSON.stringify(o));

    let yo = null, miNave = null, pirata = null, sistema = null;
    let denegado = null, lanzado = null, impacto = null, tLanzado = 0, tImpacto = 0;
    const posiciones = [];

    ws.on('message', (raw) => {
        const msg = JSON.parse(raw);
        // Quitar el seguro de las armas, o no sale ningun misil.
        if (msg.type === 's_init') { yo = msg.playerId; ws.send(JSON.stringify({ type: 'c_armamento', on: true })); }
        else if (msg.type === 's_system_changed') sistema = msg.systemId;
        else if (msg.type === 's_salto' && msg.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
        else if (msg.type === 's_missile_denied') denegado = msg.motivo;
        else if (msg.type === 's_missile_launched' && msg.attackerId === yo && !lanzado) {
            lanzado = msg; tLanzado = Date.now();
        } else if (msg.type === 's_missile_hit' && lanzado && msg.id === lanzado.id) {
            impacto = msg; tImpacto = Date.now();
        } else if (msg.type === 's_world_state') {
            for (const s of msg.ships) {
                if (s.id === yo) miNave = s;
                if (s.id === PIRATA) pirata = s;
            }
            if (lanzado && !impacto) {
                const m = (msg.misiles || []).find((x) => x.id === lanzado.id);
                if (m) posiciones.push(m);
            }
        }
    });

    envia({ type: 'c_auth', name: 'Piloto_Test_Misil_' + Date.now(), password: 'PassMisil123' });
    await espera(() => yo && miNave, 5000);
    comprueba('piloto dentro', !!yo);
    comprueba('sale con el cargador lleno', miNave && miNave.misiles === 6 && miNave.misilesMax === 6,
        miNave ? miNave.misiles + ' / ' + miNave.misilesMax : '');

    console.log('[1] Sin objetivo');
    envia({ type: 'c_fire_missile' });
    await espera(() => denegado, 2000);
    comprueba('dice por que no', /objetivo/i.test(denegado || ''), String(denegado));

    console.log('[2] Hasta el pirata');
    envia({ type: 'c_salto', destino: CAZA.sistema });
    comprueba('salta al sistema del pirata', await espera(() => sistema === CAZA.sistema && pirata, 40000), CAZA.sistema);
    envia({ type: 'c_warp_to', targetId: PIRATA });
    await espera(() => miNave && miNave.isWarping, 3000);
    await espera(() => miNave && !miNave.isWarping, 15000);
    const dist = () => Math.hypot(pirata.x - miNave.x, pirata.y - miNave.y, pirata.z - miNave.z);
    if (dist() > 800) {
        envia({ type: 'c_approach', targetId: PIRATA });
        await espera(() => dist() < 800, 20000);
    }
    // Los piratas vuelan con inercia (npc_ai.js, 21/10/2026) y en plena pasada
    // pueden estar a 40 m: se espera a tenerlo a mas de 150 para que el vuelo
    // del misil se pueda medir.
    await espera(() => dist() > 150, 15000);
    const d0 = dist();
    console.log('  a ' + d0.toFixed(0) + ' m del pirata');

    console.log('[3] Lanzar');
    envia({ type: 'c_lock_target', targetId: PIRATA });
    await new Promise((r) => setTimeout(r, 300));
    const escudoAntes = pirata.shield;
    envia({ type: 'c_fire_missile' });
    await espera(() => lanzado, 2000);
    comprueba('sale el misil', !!lanzado, lanzado ? lanzado.id : '');
    comprueba('con su semilla de serpenteo', lanzado && typeof lanzado.semilla === 'number');

    await espera(() => impacto, 20000);
    comprueba('pega', !!impacto, impacto ? 'daño ' + impacto.damage : 'no llego');
    const vuelo = (tImpacto - tLanzado) / 1000;
    comprueba('tarda un poco', vuelo >= 1.0, vuelo.toFixed(1) + ' s a ' + d0.toFixed(0) + ' m');
    comprueba('viaja por el estado del mundo', posiciones.length >= 5, posiciones.length + ' posiciones');
    if (posiciones.length >= 2) {
        const a = posiciones[0], b = posiciones[posiciones.length - 1];
        comprueba('y se mueve', Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z) > 30);
    }
    if (impacto) {
        comprueba('le quita escudo al pirata', impacto.targetShield < escudoAntes,
            'escudo ' + escudoAntes.toFixed(0) + ' -> ' + impacto.targetShield.toFixed(0));
    }

    await new Promise((r) => setTimeout(r, 500));
    comprueba('el cargador baja', miNave.misiles === 5, miNave.misiles + ' / ' + miNave.misilesMax);

    console.log('[4] Cadencia');
    denegado = null;
    lanzado = null;
    envia({ type: 'c_fire_missile' });
    envia({ type: 'c_fire_missile' });
    await new Promise((r) => setTimeout(r, 600));
    comprueba('dos pulsaciones seguidas lanzan uno', miNave.misiles === 4, miNave.misiles + ' / 6');
    comprueba('y no se queja de la segunda', denegado === null, String(denegado));

    ws.close();
    console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO BIEN');
    process.exit(fallos ? 1 : 0);
}

require('./_servidor').prepara({ NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }).then((u) => { WS_URL = u; return run(); }).catch((e) => {
    console.error('PRUEBA FALLIDA:', e);
    process.exit(1);
});
