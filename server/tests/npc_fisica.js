/**
 * LOS CAZAS PIRATAS VUELAN CON FISICA (npc_ai.js, _vuela)
 *
 *     node server/tests/npc_fisica.js
 *
 * Antes la velocidad giraba al instante y el morro era la velocidad. Ahora:
 *   - el giro del morro arranca con aceleracion limitada (no hay tirones),
 *   - darse la vuelta cuesta mas que antes,
 *   - en un giro cerrado la trayectoria se queda atras del morro (derrapa),
 *   - nunca pasa de su aceleracion lateral maxima,
 *   - y llega al rumbo sin bailar alrededor.
 */
const NpcAI = require('../npc_ai.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const GRAD = 180 / Math.PI;
const DT = 0.1;
const ang = (a, b) => Math.acos(Math.max(-1, Math.min(1, (a.x * b.x + a.y * b.y + a.z * b.z)
    / (Math.hypot(a.x, a.y, a.z) * Math.hypot(b.x, b.y, b.z))))) * GRAD;

for (const tipo of ['caza', 'cazador']) {
    const c = NpcAI.TIPOS_CAZA[tipo];
    console.log(`--- ${tipo}: giro ${c.giro} rad/s, acelGiro ${c.acelGiro} rad/s², laterales ${c.lat} m/s², gmax ${c.gmax} m/s² ---`);

    // 1. Darse la vuelta desde parado-lanzado: va a +z y el blanco esta detras.
    const s = { x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    const meta = { x: 0, y: 0, z: -5000 };
    NpcAI._vuela(s, meta, c.vmax, c, null);
    const w1 = Math.hypot(s.wGiro.x, s.wGiro.y, s.wGiro.z);
    comprueba('el giro arranca con aceleracion limitada', w1 <= c.acelGiro * DT + 1e-9,
        `${(w1 * GRAD).toFixed(1)} °/s tras un tic (antes: ${(c.giro * GRAD).toFixed(0)} de golpe)`);
    let t = DT, maxW = w1, maxLat = 0, maxDerrape = 0;
    let vAnt = { x: s.vx, y: s.vy, z: s.vz };
    while (ang(s.morro, { x: 0, y: 0, z: -1 }) > 5 && t < 20) {
        NpcAI._vuela(s, { x: s.x, y: s.y, z: s.z - 5000 }, c.vmax, c, null);
        t += DT;
        maxW = Math.max(maxW, Math.hypot(s.wGiro.x, s.wGiro.y, s.wGiro.z));
        // Aceleracion lateral: el cambio de velocidad perpendicular al morro.
        const dv = { x: s.vx - vAnt.x, y: s.vy - vAnt.y, z: s.vz - vAnt.z };
        const along = dv.x * s.morro.x + dv.y * s.morro.y + dv.z * s.morro.z;
        const latA = Math.hypot(dv.x - s.morro.x * along, dv.y - s.morro.y * along, dv.z - s.morro.z * along) / DT;
        maxLat = Math.max(maxLat, latA);
        maxDerrape = Math.max(maxDerrape, ang(s.morro, { x: s.vx, y: s.vy, z: s.vz }));
        vAnt = { x: s.vx, y: s.vy, z: s.vz };
    }
    const antes = Math.PI / c.giro;
    comprueba('darse la vuelta cuesta mas que con el giro instantaneo', t > antes,
        `${t.toFixed(1)} s (antes ${antes.toFixed(1)} s)`);
    comprueba('pero no una eternidad', t < antes * 2.2, `${t.toFixed(1)} s`);
    comprueba('nunca pasa de su giro maximo', maxW <= c.giro + 1e-6, `${(maxW * GRAD).toFixed(1)} °/s`);
    comprueba('la trayectoria se queda atras del morro (derrapa)', maxDerrape > 30, `${maxDerrape.toFixed(0)}° entre morro y velocidad`);
    // El morro gira y el cambio de velocidad de lado es a lo sumo `lat` (con algo
    // de margen: el giro del morro reparte la velocidad entre ejes).
    comprueba('los laterales no pasan de lo que dan', maxLat <= Math.min(c.lat, c.gmax) * 1.25,
        `${maxLat.toFixed(1)} m/s² (laterales ${c.lat})`);

    // 2. Llega al rumbo sin bailar: un giro de 90° y se queda quieto en el.
    const q = { x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    let pasa = 0, cruces = 0, errAnt = null;
    for (let i = 0; i < 120; i++) {
        NpcAI._vuela(q, { x: q.x + 5000, y: q.y, z: q.z }, c.vmax, c, null);
        const e = ang(q.morro, { x: 1, y: 0, z: 0 });
        if (errAnt !== null && errAnt < 1 && e >= 1) cruces++;
        errAnt = e;
        if (e < 1) pasa++;
    }
    const wFin = Math.hypot(q.wGiro.x, q.wGiro.y, q.wGiro.z);
    comprueba('llega al rumbo y se queda', errAnt < 0.5 && wFin < 0.02, `${errAnt.toFixed(2)}° de error, giro ${(wFin * GRAD).toFixed(2)} °/s`);
    comprueba('sin pasarse y volver (no baila)', cruces === 0, `${cruces} salidas del rumbo`);
    comprueba('y acaba volando hacia donde mira', ang(q.morro, { x: q.vx, y: q.vy, z: q.vz }) < 2,
        `${ang(q.morro, { x: q.vx, y: q.vy, z: q.vz }).toFixed(1)}° de derrape al final`);
    comprueba('se inclina al girar y se endereza al acabar', Math.abs(q.rotZ) < 3, `alabeo final ${q.rotZ.toFixed(1)}°`);
}

// 3. Se inclina hacia donde gira: a estribor (derecha = morro x arriba = -x
// mirando a +z) el alabeo es positivo, como la nave del piloto.
{
    const c = NpcAI.TIPOS_CAZA.caza;
    const s = { x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    let maxZ = 0;
    for (let i = 0; i < 10; i++) { NpcAI._vuela(s, { x: -5000, y: 0, z: 0 }, c.vmax, c, null); maxZ = Math.max(maxZ, s.rotZ); }
    comprueba('girando a estribor se inclina a estribor', maxZ > 15, `${maxZ.toFixed(0)}°`);
}

// 4. EN EL AIRE: suelo liso en y=0 (vertical +y), aire pleno.
console.log('--- en el aire ---');
function aire(extra) {
    return Object.assign({ dens: 1, viento: { x: 0, y: 0, z: 0 }, rafaga: 0, racha: null, up: { x: 0, y: 1, z: 0 }, g: 9.81,
        agl: (x, y, z) => y }, extra || {});
}
{
    const c = NpcAI.TIPOS_CAZA.caza;
    // Persigue un blanco BAJO el suelo: sigue el terreno y nunca se mete.
    const s = { x: 0, y: 100, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    let minY = Infinity;
    for (let i = 0; i < 300; i++) { NpcAI._vuela(s, { x: 0, y: -500, z: s.z + 2000 }, c.vmax, c, null, aire()); minY = Math.min(minY, s.y); }
    comprueba('siguiendo el terreno no se mete bajo el suelo', minY >= 6 - 1e-6, `${minY.toFixed(1)} m como poco`);
    comprueba('y vuela a ras, cerca de su minimo', s.y > 10 && s.y < c.agl * 3, `${s.y.toFixed(0)} m`);
    // En el espacio (sin aire) el mismo blanco lo atravesaria.
    const e = { x: 0, y: 100, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    for (let i = 0; i < 100; i++) NpcAI._vuela(e, { x: 0, y: -500, z: e.z + 2000 }, c.vmax, c, null, null);
    comprueba('(sin aire bajaria sin mirar)', e.y < 0, `${e.y.toFixed(0)} m`);
}
{
    const c = NpcAI.TIPOS_CAZA.caza;
    // Despacio, por debajo de la velocidad de perdida: el ala no sostiene y cae.
    const s = { x: 0, y: 800, z: 0, vx: 0, vy: 0, vz: 12, rotY: 0, rotX: 0 };
    for (let i = 0; i < 50; i++) NpcAI._vuela(s, { x: 0, y: 800, z: s.z + 2000 }, 12, c, null, aire());
    comprueba('lento en el aire entra en perdida y cae', s.y < 780 && s.perdida > 0.3, `${(800 - s.y).toFixed(0)} m en 5 s, perdida ${s.perdida.toFixed(2)}`);
    const r = { x: 0, y: 800, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    for (let i = 0; i < 50; i++) NpcAI._vuela(r, { x: 0, y: 800, z: r.z + 2000 }, c.vmax, c, null, aire());
    comprueba('rapido, el ala lo sostiene', Math.abs(r.y - 800) < 5 && r.perdida === 0, `${(r.y - 800).toFixed(1)} m`);
}
{
    const c = NpcAI.TIPOS_CAZA.caza;
    // Viento de costado de 12 m/s: la trayectoria deriva.
    const s = { x: 0, y: 800, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    for (let i = 0; i < 30; i++) NpcAI._vuela(s, { x: 0, y: 800, z: s.z + 5000 }, c.vmax, c, null, aire({ viento: { x: 12, y: 0, z: 0 } }));
    comprueba('el viento de costado lo arrastra', s.x > 20, `${s.x.toFixed(0)} m de deriva en 3 s`);
}
{
    const c = NpcAI.TIPOS_CAZA.caza;
    // Las alas: la trayectoria gira antes con aire que en el vacio.
    const t = (a) => {
        const s = { x: 0, y: 800, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
        let k = 0;
        while (k < 200) {
            NpcAI._vuela(s, { x: s.x + 5000, y: 800, z: s.z }, c.vmax, c, null, a);
            k++;
            if (s.vx / Math.hypot(s.vx, s.vy, s.vz) > 0.95) break;
        }
        return k * 0.1;
    };
    const conAire = t(aire()), sinAire = t(null);
    comprueba('con alas la trayectoria gira antes que en el vacio', conAire < sinAire * 0.8, `${conAire.toFixed(1)} s contra ${sinAire.toFixed(1)} s`);
}
{
    const c = NpcAI.TIPOS_CAZA.caza;
    // Rachas: sacuden el morro aunque vuele recto.
    const s = { x: 0, y: 800, z: 0, vx: 0, vy: 0, vz: c.vmax, rotY: 0, rotX: 0 };
    let maxW = 0;
    for (let i = 0; i < 30; i++) {
        const racha = [Math.sin(i * 1.7), Math.cos(i * 1.3), Math.sin(i * 0.9)];
        NpcAI._vuela(s, { x: 0, y: 800, z: s.z + 5000 }, c.vmax, c, null, aire({ rafaga: 4, racha }));
        maxW = Math.max(maxW, Math.hypot(s.wGiro.x, s.wGiro.y, s.wGiro.z));
    }
    comprueba('las rachas lo sacuden', maxW > 0.02, `${(maxW * GRAD).toFixed(1)} °/s de bandazo`);
}
{
    // Lo que no se ve no se ataca (updateAllNpcs con opc.ve).
    const pir = { id: 'p', name: 'Drone Pirata', isNPC: true, entityType: 'npc', faccion: 'pirata', systemId: 'S', x: 0, y: 0, z: 0 };
    const yo = { id: 'yo', name: 'Piloto', entityType: 'ship', systemId: 'S', x: 300, y: 0, z: 0, token: 't' };
    const naves = new Map([['p', pir], ['yo', yo]]);
    let ve = false;
    const opc = { ve: () => ve, detecta: () => 1, aire: () => null };
    NpcAI.updateAllNpcs(naves, () => {}, null, () => {}, null, opc);
    comprueba('tras el relieve no le ataca', pir.aiState !== 'ATTACK', pir.aiState);
    ve = true;
    NpcAI.updateAllNpcs(naves, () => {}, null, () => {}, null, opc);
    comprueba('a la vista, si', pir.aiState === 'ATTACK');
    ve = false;
    NpcAI.updateAllNpcs(naves, () => {}, null, () => {}, null, opc);
    comprueba('si se esconde, le sigue un poco (memoria)', pir.aiState === 'ATTACK');
    pir.vistoHasta = Date.now() - 1;
    NpcAI.updateAllNpcs(naves, () => {}, null, () => {}, null, opc);
    comprueba('y luego lo pierde', pir.aiState !== 'ATTACK', pir.aiState);
    // Una tormenta encoge lo que ve.
    pir.aiState = 'PATROL'; pir.lockedTargetId = null; ve = true;
    yo.x = 400;
    NpcAI.updateAllNpcs(naves, () => {}, null, () => {}, null, Object.assign({}, opc, { detecta: () => 0.45 }));
    comprueba('en una tormenta no le detecta a 400 m', pir.aiState !== 'ATTACK');
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
