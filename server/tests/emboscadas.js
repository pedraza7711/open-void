/**
 * EMBOSCADAS EN RUTA Y GUARIDAS PIRATAS (server/emboscadas.js), SIN RED
 *
 *     node server/tests/emboscadas.js
 *
 * Un planeta de mentira (esfera de 10 km con el suelo liso y una cresta de
 * 400 m para esconderse) y un piloto volando bajo:
 *   1. cuando hay emboscadas y cuando no (seguridad, carga, clima, guarida,
 *      poblados, altura, novatos),
 *   2. donde aparecen: detras, a 1,3-1,8 km, bajos y, si se puede, ocultos,
 *   3. como acaban: derribados (restos en tierra, respiro), perdidos (el
 *      relieve), huida, posarse en un poblado; y la IA lo dice,
 *   4. guaridas: patrulla al acercarse, relanzan, se recogen sin nadie, y
 *      limpiar la guarida acaba con todo.
 */
const E = require('../emboscadas.js');
const NpcAI = require('../npc_ai.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const R = 10000;
// La cresta: una pared de 400 m en el meridiano x=0 (la mitad z<0 del planeta).
const CRESTA = 400;
const PLANETA = { id: 'pl', name: '🌍 Prueba (Planeta 10km)', systemId: 'S', x: 0, y: 0, z: 0, radius: R, entityType: 'planet',
    cities: [{ nx: 0, ny: 0, nz: 1, cityRadius: 900 }], puestos: [] };
let conCresta = false;
function suelo(d) {
    if (conCresta && Math.abs(d.x) < 0.012 && d.z < 0) return R + CRESTA;
    return R;
}
let semilla = 7;
const azar = () => { semilla = (semilla * 1103515245 + 12345) % 2147483648; return semilla / 2147483648; };

function mundo() {
    const ships = new Map();
    const dichos = [];
    const radios = [];
    const restos = [];
    let ahora = 1_000_000;
    let veSiempre = null;
    const agl = (pl, x, y, z) => Math.hypot(x, y, z) - suelo({ x: x / Math.hypot(x, y, z), y: y / Math.hypot(x, y, z), z: z / Math.hypot(x, y, z) });
    const ve = (a, b) => {
        if (veSiempre !== null) return veSiempre;
        for (let k = 1; k < 12; k++) {
            const t = k / 12;
            if (agl(null, a.x + (b.x - a.x) * t, a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t) < 3) return false;
        }
        return true;
    };
    const ctx = {
        ships, azar,
        get ahora() { return ahora; },
        planetaDe: () => PLANETA,
        agl, suelo: (pl, d) => suelo(d), ve,
        seguridad: () => mundo.sec,
        clima: () => ({ fuerza: mundo.tormenta }),
        guaridas: () => mundo.guaridas,
        crea: (id, name, sistema) => ({ id, name, systemId: sistema, hull: 100, armor: 100, maxHull: 100, maxArmor: 100 }),
        initNpc: (n) => NpcAI.initNpcData(n),
        pon: (n) => ships.set(n.id, n),
        quita: (id) => ships.delete(id),
        avisa: (s, m, d) => dichos.push({ m, d }),
        radio: (t, d) => radios.push(t),
        restos: (pl, n, nombre) => restos.push({ n, nombre }),
    };
    return { ships, ctx, dichos, radios, restos, avanza: (ms) => { ahora += ms; }, ve: (v) => { veSiempre = v; }, get ahora() { return ahora; } };
}
mundo.sec = 0.4; mundo.tormenta = 0; mundo.guaridas = [];

// Un piloto a `alt` m sobre el ecuador (lejos de la ciudad del polo +z), volando a +y.
function piloto(w, alt = 300, extra) {
    const s = Object.assign({ id: 'yo', token: 't1', name: 'Piloto', systemId: 'S', entityType: 'ship',
        x: R + alt, y: 0, z: 0, vx: 0, vy: 60, vz: 0, headingX: 0, headingY: 1, headingZ: 0, upX: 1, upY: 0, upZ: 0,
        valorCarga: 0 }, extra || {});
    w.ships.set(s.id, s);
    return s;
}
const piratas = (w) => [...w.ships.values()].filter((n) => n.isNPC);

console.log('--- 1. Cuando hay emboscadas ---');
{
    const base = { seguridad: 0.4, valorCarga: 0, tormenta: 0, guarida: false };
    const p0 = E.probabilidad(base);
    comprueba('en un sistema seguro (1,0) nunca', E.probabilidad(Object.assign({}, base, { seguridad: 1 })) === 0);
    comprueba('menos seguro, mas probable', E.probabilidad(Object.assign({}, base, { seguridad: 0.1 })) > p0);
    comprueba('con carga valiosa, mas', E.probabilidad(Object.assign({}, base, { valorCarga: 30000 })) > p0 * 2.5,
        `${p0.toFixed(3)} -> ${E.probabilidad(Object.assign({}, base, { valorCarga: 30000 })).toFixed(3)}`);
    comprueba('con tormenta, mas', E.probabilidad(Object.assign({}, base, { tormenta: 1 })) > p0 * 2);
    comprueba('junto a una guarida, mucho mas', E.probabilidad(Object.assign({}, base, { guarida: true })) >= p0 * 3.9);
    comprueba('nunca pasa de 0,6', E.probabilidad({ seguridad: 0, valorCarga: 1e6, tormenta: 1, guarida: true }) <= 0.6);
    comprueba('junto a la ciudad, zona segura', E.cercaDePoblado(PLANETA, [0, 0.2, 0.98].map((v, i, a) => v / Math.hypot(...a))));
    comprueba('lejos, no', !E.cercaDePoblado(PLANETA, [1, 0, 0]));

    // El tic con un dado que siempre sale.
    const prueba = (nombre, prep, espera) => {
        E._reinicia();
        const w = mundo();
        const s = piloto(w, 300);
        semilla = 3;
        const azarSiempre = () => 0;
        prep(w, s);
        w.ctx.azar = azarSiempre;
        E.tick(w.ctx);
        comprueba(nombre, (piratas(w).length > 0) === espera, `${piratas(w).length} piratas`);
    };
    prueba('volando bajo y lejos: emboscada', () => {}, true);
    prueba('en un sistema seguro: no', () => { mundo.sec = 1; }, false);
    mundo.sec = 0.4;
    prueba('alto (3 km): no', (w, s) => { s.x = R + 3000; }, false);
    prueba('posado: no', (w, s) => { s.isLanded = true; }, false);
    prueba('novato protegido: no', (w, s) => { s.novatoIntocable = true; }, false);
    prueba('junto a la ciudad: no', (w, s) => { s.x = 0; s.y = 0; s.z = R + 300; }, false);
}

console.log('--- 2. Donde aparecen ---');
{
    E._reinicia();
    const w = mundo();
    const s = piloto(w, 300, { valorCarga: 40000 });
    semilla = 11;
    const e = E.lanza(w.ctx, s, { planeta: PLANETA, up: { x: 1, y: 0, z: 0 }, n: [1, 0, 0], agl: 300 }, 0.2, { fuerza: 0 }, null);
    const ps = piratas(w);
    comprueba('salen de 1 a 3', ps.length >= 1 && ps.length <= 3, `${ps.length}`);
    const d = ps.map((n) => Math.hypot(n.x - s.x, n.y - s.y, n.z - s.z));
    comprueba('a 1,2-2 km', d.every((x) => x > 1150 && x < 2050), d.map((x) => x.toFixed(0)).join(', '));
    comprueba('por detras (respecto a hacia donde va)', ps.every((n) => (n.y - s.y) < 300), ps.map((n) => (n.y - s.y).toFixed(0)).join(', '));
    const alturas = ps.map((n) => Math.hypot(n.x, n.y, n.z) - R);
    comprueba('bajos, a ras de suelo', alturas.every((h) => h > 50 && h < 150), alturas.map((h) => h.toFixed(0)).join(', '));
    comprueba('van a por el y saben donde esta', ps.every((n) => n.aiState === 'ATTACK' && n.lockedTargetId === 'yo' && n.enAire));
    comprueba('piratas con recompensa y en el aire', ps.every((n) => n.faccion === 'pirata' && n.bounty > 0 && n.enAire && n.emboscada === e.id));
    comprueba('la IA dice por donde', w.dichos.some((x) => /^emboscada_(babor|estribor|popa|proa)$/.test(x.m)), w.dichos.map((x) => x.m).join(','));
    // Con una cresta detras: se esconden tras ella.
    E._reinicia();
    conCresta = true;
    const w2 = mundo();
    // Volando hacia +z por el meridiano x=0... no: hacia -z con la cresta detras (z<0 es la cresta).
    const s2 = piloto(w2, 120, { x: 0, y: R + 120, z: 900, vx: 0, vy: 0, vz: 60, headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0 });
    let ocultos = 0, tiradas = 0;
    for (let i = 0; i < 12; i++) {
        E._reinicia();
        for (const id of [...w2.ships.keys()]) if (id !== 'yo') w2.ships.delete(id);
        semilla = 100 + i;
        const e2 = E.lanza(w2.ctx, s2, { planeta: PLANETA, up: { x: 0, y: 1, z: 0 }, n: [0, 1, 0], agl: 120 }, 0.4, { fuerza: 0 }, null);
        tiradas++;
        if (e2.oculto) ocultos++;
    }
    comprueba('con una cresta detras, casi siempre salen ocultos tras ella', ocultos >= tiradas * 0.75, `${ocultos}/${tiradas}`);
    conCresta = false;
}

console.log('--- 3. Como acaban ---');
function emboscadaDe(n = 2) {
    E._reinicia();
    const w = mundo();
    const s = piloto(w, 300);
    semilla = 5;
    let e;
    do {
        for (const id of [...w.ships.keys()]) if (id !== 'yo') w.ships.delete(id);
        E._reinicia();
        e = E.lanza(w.ctx, s, { planeta: PLANETA, up: { x: 1, y: 0, z: 0 }, n: [1, 0, 0], agl: 300 }, 0.2, { fuerza: 0 }, null);
    } while (e.ids.length < n);
    return { w, s, e };
}
{
    const { w, s, e } = emboscadaDe(2);
    w.ve(true);
    for (const id of e.ids) w.ships.get(id).isDestroyed = true;
    w.avanza(1000); E.tick(w.ctx);
    comprueba('derribados: sus restos caen al suelo (salvamento)', w.restos.length === 2, `${w.restos.length} incidentes`);
    w.avanza(3000); E.tick(w.ctx);
    comprueba('y desaparecen tras verlos caer', piratas(w).length === 0);
    comprueba('la IA celebra', w.dichos.some((x) => x.m === 'emboscada_limpia'));
    comprueba('se acaba', !E.activas.has(s.id));
    // Respiro: el dado ya no tira.
    w.ctx.azar = () => 0;
    w.avanza(60000); E.tick(w.ctx);
    comprueba('respiro: no hay otra enseguida', piratas(w).length === 0);
    w.avanza(7 * 60000); E.tick(w.ctx);
    comprueba('pasado el respiro, puede haber otra', piratas(w).length > 0);
}
{
    const { w, s } = emboscadaDe(1);
    w.ve(false);
    for (let i = 0; i < 25; i++) { w.avanza(1000); E.tick(w.ctx); }
    comprueba('si ninguno le ve un rato, lo pierden', w.dichos.some((x) => x.m === 'emboscada_perdidos'), w.dichos.map((x) => x.m).join(','));
    comprueba('y se van por donde vinieron', piratas(w).every((n) => n.aiState === 'RETURN' && !n.lockedTargetId && n.detectRadius === 0));
    for (let i = 0; i < 30; i++) { w.avanza(1000); E.tick(w.ctx); }
    comprueba('al rato ya no estan', piratas(w).length === 0);
    void s;
}
{
    const { w, s } = emboscadaDe(1);
    w.ve(true);
    // Lejos de todos: se rinde.
    for (const n of piratas(w)) { n.x = s.x; n.y = s.y - 5000; n.z = s.z; }
    for (let i = 0; i < 18; i++) { w.avanza(1000); E.tick(w.ctx); }
    comprueba('huyendo lejos, abandonan', w.dichos.some((x) => x.m === 'emboscada_retirada'));
}
{
    const { w, s } = emboscadaDe(1);
    w.ve(true);
    // Posado junto a la ciudad.
    s.x = 0; s.y = 0; s.z = R + 2; s.isLanded = true;
    w.avanza(1000); E.tick(w.ctx);
    comprueba('posandose en un poblado, se retiran', !E.activas.has(s.id) && w.dichos.some((x) => x.m === 'emboscada_retirada'));
}

console.log('--- 4. Guaridas ---');
{
    // Una base que sea guarida (las mismas siempre, por su id).
    let id = 0;
    while (!E.esGuarida({ id: 'base_' + id })) id++;
    let noEs = 0;
    while (E.esGuarida({ id: 'base_' + noEs })) noEs++;
    const fr = Array.from({ length: 400 }, (_, i) => E.esGuarida({ id: 'b' + i })).filter(Boolean).length / 400;
    comprueba('algo mas de la mitad de las bases son guaridas', fr > 0.45 && fr < 0.75, (fr * 100).toFixed(0) + ' %');
    E._reinicia();
    const w = mundo();
    // La guarida en el ecuador, a ~8 km del piloto (fuera de su radar).
    const a = 8000 / R;
    const g = { id: 'base_' + id, nx: Math.cos(a), ny: Math.sin(a), nz: 0, limpiadaEn: 0 };
    mundo.guaridas = [g, { id: 'base_' + noEs, nx: 0, ny: -1, nz: 0 }];
    const s = piloto(w, 300);
    w.ctx.azar = () => 0.999;   // sin emboscadas: solo la patrulla
    E.tick(w.ctx);
    let ps = piratas(w).filter((n) => n.guarida === g.id);
    comprueba('con un piloto cerca, la guarida lanza su patrulla', ps.length === 2, `${ps.length}`);
    comprueba('que vuela en el aire dando vueltas sobre ella', ps.every((n) => n.enAire && n.patrulla && n.aiState === 'PATROL'));
    comprueba('solo la base que es guarida', piratas(w).every((n) => n.guarida === g.id));
    comprueba('la IA avisa de la guarida', w.dichos.some((x) => x.m === 'guarida_cerca'));
    comprueba('y la radio lo cuenta', w.radios.includes('guarida'));
    comprueba('lejos de su radar, la patrulla no viene', ps.every((n) => n.aiState === 'PATROL'));
    // Se acerca a 3 km de la guarida, a la vista (en este planeta de 10 km, a 4 la curvatura ya
    // le tapa): su radar le manda la patrulla.
    const ag = 3000 / R;
    const s0 = { x: s.x, y: s.y, z: s.z };
    s.x = (R + 300) * Math.cos(a - ag); s.y = (R + 300) * Math.sin(a - ag); s.z = 0;
    w.avanza(1000); E.tick(w.ctx);
    comprueba('cerca de la guarida, su radar le manda la patrulla', ps.every((n) => n.aiState === 'ATTACK' && n.lockedTargetId === 'yo'),
        ps.map((n) => n.aiState + '/' + n.lockedTargetId).join(' ') + ', a ' + Math.hypot(s.x - (R + 40) * Math.cos(a), s.y - (R + 40) * Math.sin(a), s.z).toFixed(0) + ' m');
    Object.assign(s, s0);
    // Derriban uno: restos, y relanza al rato.
    ps[0].isDestroyed = true;
    w.avanza(1000); E.tick(w.ctx);
    w.avanza(3000); E.tick(w.ctx);
    comprueba('derribado uno: restos y fuera', w.restos.length === 1 && piratas(w).length === 1);
    w.avanza(E.GUAR_RELANZA_MS); E.tick(w.ctx);
    comprueba('al rato relanza', piratas(w).length === 2);
    // Se va el piloto: recogen la patrulla.
    s.x = -R - 300;
    for (let i = 0; i < 70; i++) { w.avanza(1000); E.tick(w.ctx); }
    comprueba('sin nadie cerca, recogen la patrulla', piratas(w).length === 0);
    // Vuelve y la limpian.
    s.x = R + 300;
    w.avanza(1000); E.tick(w.ctx);
    comprueba('vuelve y la patrulla sale otra vez', piratas(w).length === 2);
    g.limpiadaEn = w.ahora;
    w.avanza(1000); E.tick(w.ctx);
    comprueba('limpia la guarida: la patrulla se va', piratas(w).length === 0);
    comprueba('y la radio lo celebra', w.radios.includes('guarida_limpia'));
    w.ctx.azar = () => 0;
    for (let i = 0; i < 3; i++) { w.avanza(31000); E.tick(w.ctx); }
    comprueba('ya no vuelve a salir', piratas(w).filter((n) => n.guarida).length === 0);
    mundo.guaridas = [];
}
{
    E._reinicia();
    const w = mundo();
    const s = piloto(w, 300);
    E.lanza(w.ctx, s, { planeta: PLANETA, up: { x: 1, y: 0, z: 0 }, n: [1, 0, 0], agl: 300 }, 0.2, { fuerza: 0 }, null);
    comprueba('tras una emboscada, la zona queda caliente (la torre avisa)', E.zonaCaliente(PLANETA, [1, 0, 0], []));
    comprueba('lejos de alli, no', !E.zonaCaliente(PLANETA, [-1, 0, 0], []));
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
