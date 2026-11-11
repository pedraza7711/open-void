/**
 * EMBOSCADAS A BAJA ALTURA, EN EL JUEGO DE VERDAD
 *
 *     node server/tests/emboscadas_en_juego.js
 *
 * server/tests/emboscadas.js mide las reglas sin red. Esto levanta el
 * servidor (con el dado trucado: NAVES_EMB_PROB=0.6, cada 3 s, y sin el tope
 * de seguridad), salta a un sistema cercano, pone la nave a 300 m sobre tierra firme de su
 * planeta, lejos de la ciudad, y comprueba el cableado:
 *
 *   - sale una emboscada: piratas `emb...` que aparecen a 1,2-2 km, BAJOS,
 *   - la IA de a bordo avisa por donde (s_ia emboscada_*),
 *   - vuelan siguiendo el terreno (nunca bajo el suelo) y atacan,
 *   - las torretas de la IA les disparan y el modo combate entra,
 *   - derribados, sus restos caen como incidente de salvamento,
 *   - y subiendo por encima de la altura maxima, los que queden se retiran,
 *   - una guarida (NAVES_TEST_GUARIDAS: todas las bases lo son) lanza su
 *     patrulla al acercarse, la IA avisa, vienen a por ti y, limpia, se van.
 */
const WebSocket = require('ws');
const M = require('./_mundo');
const Terrain = require('../planet_terrain.js');
const Salvamento = require('../salvamento.js');

let WS_URL = 'ws://localhost:8080';
// Uno al alcance de un salto con planeta de tierra (todos los cercanos al inicio
// tienen seguridad 1: el banco quita el tope con NAVES_EMB_SEGURIDAD_MAX).
const SISTEMA = 'G1_3';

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
    const pl = M.planetas(SISTEMA).find((p) => !/Luna|Gas/i.test(p.name || ''));
    // Tierra firme lejos de la ciudad (en la zona segura no hay emboscadas):
    // se busca desde el lado contrario del planeta.
    const ciu = M.ciudad(pl);
    // Tierra adentro, no en la costa: ahi los restos caerian al mar.
    const plS = Object.assign({}, pl, { cities: M.ciudades(pl), puestos: [] });
    const tierra = (d) => Salvamento.esTierra(plS, d) && Salvamento.esTierra(plS, [d[0] + 0.004, d[1], d[2]]) && Salvamento.esTierra(plS, [d[0], d[1], d[2] + 0.004]);
    const dir = M.buscaDir(pl, (d, suelo, fondo) => fondo === 0 && tierra(d), ciu ? [-ciu.nx, -ciu.ny, -ciu.nz] : null, -2);
    const ALTO = 300;
    const punto = M.pose(pl, dir, ALTO);
    const agl = (s) => {
        const dx = s.x - pl.x, dy = s.y - pl.y, dz = s.z - pl.z;
        const d = Math.hypot(dx, dy, dz);
        return d - Terrain.planetSurfaceRadius(dx / d, dy / d, dz / d, pl.radius, pl.terrainSeed, pl.seaLevel);
    };

    const ws = new WebSocket(WS_URL);
    await new Promise((r) => ws.on('open', r));
    const envia = (o) => ws.send(JSON.stringify(o));
    let yo = null, miNave = null, sistema = null;
    const piratas = new Map();
    const vistosEmb = new Set();
    const ia = [];
    let tirosTorreta = 0, aTorretaEmb = 0, combate = false, minAgl = Infinity, aparicion = null;
    let restosEmb = 0;
    let bases = [];
    let tirosGuar = 0;
    const guardias = new Map();

    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        if (m.type === 's_init') yo = m.playerId;
        else if (m.type === 's_system_changed') sistema = m.systemId;
        else if (m.type === 's_salto' && m.estado === 'listo') envia({ type: 'c_salto_palanca' });
        else if (m.type === 's_ia') ia.push(m.momento);
        if (m.planetCities && m.planetCities[pl.id]) bases = m.planetCities[pl.id].bases || bases;
        if (m.type === 's_bases' && m.planetId === pl.id) bases = m.bases || bases;
        else if (m.type === 's_disparo') { if (m.attackerId === yo && m.torreta) tirosTorreta++; }
        else if (m.type === 's_disparo_impacto') { if (m.attackerId === yo && m.torreta && String(m.targetId).startsWith('emb')) aTorretaEmb++; }
        if (m.type === 's_disparo' && m.attackerId === yo && m.torreta && String(m.objetivoId || '').startsWith('guar_')) tirosGuar++;
        else if (m.type === 's_salvamento') {
            restosEmb = (m.incidentes || []).filter((i) => /emboscada/i.test(i.texto || '')).length;
        } else if (m.type === 's_world_state') {
            piratas.clear();
            guardias.clear();
            for (const s of m.ships) {
                if (s.id === yo) { miNave = s; if (s.ifcs && s.ifcs.combate) combate = true; }
                if (String(s.id).startsWith('guar_')) guardias.set(s.id, s);
                if (String(s.id).startsWith('emb')) {
                    piratas.set(s.id, s);
                    if (!vistosEmb.has(s.id)) {
                        vistosEmb.add(s.id);
                        if (!aparicion && miNave) aparicion = { d: Math.hypot(s.x - miNave.x, s.y - miNave.y, s.z - miNave.z), agl: agl(s) };
                    }
                    if (!s.isDestroyed) minAgl = Math.min(minAgl, agl(s));
                }
            }
        }
    });

    envia({ type: 'c_auth', name: 'Piloto_Test_Emb_' + Date.now(), password: 'PassEmb123' });
    await espera(() => yo && miNave, 5000);
    envia({ type: 'c_salto', destino: SISTEMA });
    comprueba('salta al sistema', await espera(() => sistema === SISTEMA, 40000), SISTEMA);
    // A 300 m sobre tierra firme, quieta con la asistencia, y armada.
    envia({ type: 'c_ifcs', orden: 'asistido', valor: true });
    envia({ type: 'c_prueba_tp', x: punto.x, y: punto.y, z: punto.z });
    envia({ type: 'c_armamento', on: true });
    await espera(() => miNave && Math.hypot(miNave.x - punto.x, miNave.y - punto.y, miNave.z - punto.z) < 50, 5000);
    comprueba('la nave esta a ~300 m sobre el suelo', miNave && Math.abs(agl(miNave) - ALTO) < 60, miNave ? agl(miNave).toFixed(0) + ' m' : '');

    console.log('[1] La emboscada');
    comprueba('sale una emboscada', await espera(() => vistosEmb.size > 0, 30000), vistosEmb.size + ' piratas');
    comprueba('aparecen lejos (1,2-2 km)', aparicion && aparicion.d > 1100 && aparicion.d < 2100, aparicion ? aparicion.d.toFixed(0) + ' m' : '');
    comprueba('y bajos, a ras de suelo', aparicion && aparicion.agl > 30 && aparicion.agl < 250, aparicion ? aparicion.agl.toFixed(0) + ' m' : '');
    comprueba('la IA avisa por donde', await espera(() => ia.some((x) => /^emboscada_(babor|estribor|popa|proa)$/.test(x)), 6000), ia.join(','));

    console.log('[2] El combate a baja altura');
    // La nave se queda quieta: que vengan.
    await espera(() => aTorretaEmb >= 3 || (vistosEmb.size > 0 && piratas.size === 0), 45000);
    comprueba('los piratas se acercan y las torretas les disparan', tirosTorreta > 0, tirosTorreta + ' tiros, ' + aTorretaEmb + ' impactos');
    comprueba('modo combate', combate);
    comprueba('nunca se meten bajo el suelo', minAgl > 3, minAgl.toFixed(1) + ' m como poco');

    console.log('[3] Derribado: recompensa y restos en tierra');
    const creditosAntes = miNave.credits || 0;
    const uno = [...piratas.keys()][0];
    if (uno) {
        envia({ type: 'c_prueba_mata', id: uno });
        comprueba('cobra la recompensa', await espera(() => (miNave.credits || 0) > creditosAntes, 5000),
            ((miNave.credits || 0) - creditosAntes) + ' créditos');
        comprueba('sus restos caen al suelo como incidente de salvamento', await espera(() => restosEmb > 0, 8000), restosEmb + ' restos');
        comprueba('y el derribado desaparece', await espera(() => !piratas.has(uno), 8000));
    } else {
        console.log('  (ya no quedaba ninguno)');
    }
    if (piratas.size) {
        // Subir por encima de la altura maxima: se retiran.
        const alto = M.pose(pl, dir, 4500);
        envia({ type: 'c_prueba_tp', x: alto.x, y: alto.y, z: alto.z });
        comprueba('subiendo muy alto, la IA dice que se retiran', await espera(() => ia.includes('emboscada_retirada'), 8000), ia.join(','));
        comprueba('y desaparecen', await espera(() => piratas.size === 0, 40000), piratas.size + ' quedan');
    }

    console.log('[5] Una guarida pirata');
    const g = bases.find((b) => b.guarida);
    comprueba('el planeta arido tiene una guarida marcada', !!g, g ? g.nombre : bases.length + ' bases');
    if (g) {
        // A 4,5 km de la guarida (fuera de sus antiaereos, 3,2 km; dentro de su radar, 6), a 500 m del suelo.
        const n = [g.nx, g.ny, g.nz];
        const e = [n[2], 0, -n[0]];
        const el = Math.hypot(...e) || 1;
        const cerca = n.map((x, i) => x + e[i] / el * (4500 / pl.radius));
        const p2 = M.pose(pl, cerca, 500);
        envia({ type: 'c_prueba_tp', x: p2.x, y: p2.y, z: p2.z });
        const guar = () => [...guardias.values()].filter((s) => String(s.id).startsWith('guar_' + g.id));
        comprueba('la guarida lanza su patrulla', await espera(() => guar().length === 2, 8000), guar().length + ' cazas');
        comprueba('la IA avisa de la guarida', await espera(() => ia.includes('guarida_cerca'), 5000));
        await new Promise((r) => setTimeout(r, 4000));
        const altas = guar().map((s) => agl(s));
        comprueba('la patrulla vuela sobre el terreno', altas.length > 0 && altas.every((h) => h > 20), altas.map((h) => h.toFixed(0)).join(', ') + ' m');
        const t0 = tirosGuar;
        let minD = Infinity, fijan = false;
        const serie = [];
        let tic = 0;
        const mira = setInterval(() => {
            if (++tic % 10 === 0) serie.push(guar().map((s) => Math.round(Math.hypot(s.x - miNave.x, s.y - miNave.y, s.z - miNave.z)) + (s.lockedTargetId === yo ? '*' : '') + '/' + Math.round(agl(s))).join(' '));
            for (const s of guar()) {
                minD = Math.min(minD, Math.hypot(s.x - miNave.x, s.y - miNave.y, s.z - miNave.z));
                if (s.lockedTargetId === yo) fijan = true;
            }
        }, 200);
        comprueba('su radar nos ve y la patrulla nos fija', await espera(() => fijan, 15000));
        comprueba('y viene a por nosotros: las torretas le disparan', await espera(() => tirosGuar > t0, 50000),
            (tirosGuar - t0) + ' tiros, se acerco a ' + minD.toFixed(0) + ' m');
        clearInterval(mira);
        if (process.env.SERIE) console.log('   serie (m al piloto, * = fijado / m de altura):', serie.join(' | '));
        envia({ type: 'c_prueba_base_limpia', id: g.id });
        comprueba('limpia la guarida, la patrulla se va', await espera(() => guar().length === 0, 8000));
    }

    ws.close();
    console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO BIEN');
    process.exit(fallos ? 1 : 0);
}

require('./_servidor').prepara({
    NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0', NAVES_TEST_CAJAS: '1',
    NAVES_EMB_PROB: '0.6', NAVES_EMB_CADA_S: '3', NAVES_EMB_SEGURIDAD_MAX: '1.01', NAVES_TEST_GUARIDAS: '1',
}).then((u) => { WS_URL = u; return run(); }).catch((e) => {
    console.error('PRUEBA FALLIDA:', e);
    process.exit(1);
});
