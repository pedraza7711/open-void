/**
 * CAÑONES APUNTADOS, CABLEADOS AL JUEGO DE VERDAD
 *
 *     node server/tests/canones_en_juego.js
 *
 * server/tests/disparos.js mide la balistica sin red. Esto levanta el
 * servidor y, con un cliente que apunta como lo haria el juego -al punto de
 * adelanto del pirata, con el instante de la foto que esta viendo-,
 * comprueba el cableado:
 *
 *   - que el pirata suelto ya no orbita parado: vuela rapido y hace pasadas,
 *   - que dispara proyectiles (s_disparo) hacia el piloto,
 *   - que el disparo del piloto vuelve con su `cseq` y pega
 *     (s_disparo_impacto), y que el impacto le quita escudo de verdad,
 *   - y que un disparo imposible -hacia atras- ni sale.
 */
const WebSocket = require('ws');

let WS_URL = 'ws://localhost:8080';
// El dron pirata del sistema mas cercano al inicio (el inicio no tiene piratas): se salta alli.
const MUNDO = require('./_mundo');
const CAZA = MUNDO.buscaSistema((e) => e.faccion === 'pirata' && /Drone/.test(e.name || ''), MUNDO.Galaxia.RANGO_SALTO);
const PIRATA = CAZA.entidad.id;

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = async (cond, ms) => {
    const t0 = Date.now();
    while (!cond() && Date.now() - t0 < ms) await new Promise((r) => setTimeout(r, 50));
    return cond();
};

async function run() {
    const ws = new WebSocket(WS_URL);
    await new Promise((r) => ws.on('open', r));
    const envia = (o) => ws.send(JSON.stringify(o));

    let yo = null, miNave = null, pirata = null, foto = 0, sistema = null;
    const ecos = new Map();          // cseq -> s_disparo
    let impactos = 0, impactosAlPiloto = 0, disparosPirata = 0, velPirata = 0;
    let escudoMin = Infinity;

    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        // Quitar el seguro de las armas, o no sale ningun disparo.
        if (m.type === 's_init') { yo = m.playerId; ws.send(JSON.stringify({ type: 'c_armamento', on: true })); }
        else if (m.type === 's_system_changed') sistema = m.systemId;
        else if (m.type === 's_salto' && m.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
        else if (m.type === 's_disparo') {
            if (m.attackerId === yo) ecos.set(m.cseq, m);
            if (m.attackerId === PIRATA && m.objetivoId === yo) disparosPirata++;
        } else if (m.type === 's_disparo_impacto') {
            if (m.attackerId === yo && m.targetId === PIRATA) { impactos++; escudoMin = Math.min(escudoMin, m.targetShield); }
            if (m.attackerId === PIRATA && m.targetId === yo) impactosAlPiloto++;
        } else if (m.type === 's_world_state') {
            foto = m.timestamp;
            for (const s of m.ships) {
                if (s.id === yo) miNave = s;
                if (s.id === PIRATA) { pirata = s; velPirata = Math.max(velPirata, s.speed || 0); }
            }
        }
    });

    envia({ type: 'c_auth', name: 'Piloto_Test_Canon_' + Date.now(), password: 'PassCanon123' });
    await espera(() => yo && miNave, 5000);
    envia({ type: 'c_salto', destino: CAZA.sistema });
    comprueba('salta al sistema del pirata', await espera(() => sistema === CAZA.sistema, 40000), CAZA.sistema);
    await espera(() => pirata, 5000);
    envia({ type: 'c_warp_to', targetId: PIRATA });
    await espera(() => miNave && miNave.isWarping, 3000);
    await espera(() => miNave && !miNave.isWarping, 15000);
    envia({ type: 'c_approach', targetId: PIRATA });
    const dist = () => Math.hypot(pirata.x - miNave.x, pirata.y - miNave.y, pirata.z - miNave.z);

    console.log('[1] El pirata viene a por ti');
    await espera(() => disparosPirata > 0, 25000);
    // Los piratas generados (desde el wipe) van a unos 48 m/s: parado seria 0-5.
    comprueba('vuela rapido (no orbita parado)', velPirata > 30, velPirata.toFixed(0) + ' m/s');
    comprueba('dispara proyectiles al piloto', disparosPirata > 0, String(disparosPirata));

    console.log('[2] Disparar con adelanto');
    let cseq = 0;
    const t0 = Date.now();
    while (Date.now() - t0 < 20000 && impactos < 3) {
        await new Promise((r) => setTimeout(r, 210));
        if (!pirata || !miNave) continue;
        // Como el juego: al punto de adelanto, desde donde se ve la nave,
        // diciendo que foto se esta viendo.
        const o = { x: miNave.x, y: miNave.y, z: miNave.z };
        const v = { x: pirata.vx || 0, y: pirata.vy || 0, z: pirata.vz || 0 };
        const r = { x: pirata.x - o.x, y: pirata.y - o.y, z: pirata.z - o.z };
        const a = v.x * v.x + v.y * v.y + v.z * v.z - 450 * 450;
        const b = 2 * (r.x * v.x + r.y * v.y + r.z * v.z);
        const c = r.x * r.x + r.y * r.y + r.z * r.z;
        const t = (-b - Math.sqrt(b * b - 4 * a * c)) / (2 * a);
        const d = { x: r.x + v.x * t, y: r.y + v.y * t, z: r.z + v.z * t };
        // El morro del servidor tiene que ir mas o menos hacia ahi: con
        // `c_approach` apunta al pirata; si el adelanto se va de 25°, el
        // servidor lo rechaza, como debe.
        cseq++;
        envia({ type: 'c_disparo', ox: o.x, oy: o.y, oz: o.z, dx: d.x, dy: d.y, dz: d.z, tv: foto, cseq });
    }
    comprueba('los disparos vuelven con su numero', ecos.size > 0, ecos.size + ' de ' + cseq);
    comprueba('pegan', impactos > 0, impactos + ' impactos a ' + dist().toFixed(0) + ' m');
    // Contra el escudo lleno del pirata: 120 un drone, 350 un crucero (galaxia.js).
    const escudoLleno = (pirata && (pirata.maxShield || pirata.shieldMax)) || (/Crucero/.test((pirata && pirata.name) || '') ? 350 : 120);
    comprueba('y quitan escudo', escudoMin < escudoLleno, 'escudo ' + escudoMin.toFixed(0) + ' de ' + escudoLleno);

    console.log('[3] Un disparo imposible no sale');
    const antes = ecos.size;
    const f = { x: miNave.headingX || 0, y: miNave.headingY || 0, z: miNave.headingZ || 1 };
    envia({ type: 'c_disparo', ox: miNave.x, oy: miNave.y, oz: miNave.z, dx: -f.x, dy: -f.y, dz: -f.z, tv: foto, cseq: 99999 });
    await new Promise((r) => setTimeout(r, 600));
    comprueba('hacia atras: sin eco', !ecos.has(99999), ecos.size - antes + ' ecos nuevos');
    console.log('  (el pirata le ha acertado al piloto ' + impactosAlPiloto + ' veces)');

    ws.close();
    console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO BIEN');
    process.exit(fallos ? 1 : 0);
}

require('./_servidor').prepara({ NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }).then((u) => { WS_URL = u; return run(); }).catch((e) => {
    console.error('PRUEBA FALLIDA:', e);
    process.exit(1);
});
