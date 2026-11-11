/**
 * LAS TORRETAS DE LA LABORER (server/torretas.js), SIN RED
 *
 *     node server/tests/torretas.js
 *
 *   1. Los arcos: arriba solo la dorsal, abajo solo la ventral, de costado
 *      las dos, y los conos ciegos (proa a ras de la panza, popa a ras del lomo).
 *   2. El consejo de la IA: que ala levantar o bajar, girar, «es suyo».
 *   3. A quien dispara: solo armada, solo a hostiles; alto el fuego; la
 *      tregua del novato no la rompe la IA, pero se defiende.
 *   4. Punteria: con la nave quieta acierta mucho mas que dando bandazos.
 *   5. La ventral se recoge posada; el modo combate entra y sale.
 */
const T = require('../torretas.js');
const D = require('../disparos.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const GRAD = 180 / Math.PI;
let semilla = 12345;
const azar = () => { semilla = (semilla * 1103515245 + 12345) % 2147483648; return semilla / 2147483648; };

// La nave mira a +z con arriba +y: estribor (morro x arriba) es -x.
function nave(extra) {
    return Object.assign({
        id: 'yo', systemId: 'S', entityType: 'ship', x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0, armado: true,
    }, extra || {});
}
// Un pirata a `dist` m en la direccion local (r, u, f) de la nave de serie.
function pirata(r, u, f, dist, extra) {
    const l = Math.hypot(r, u, f);
    return Object.assign({
        id: 'p1', systemId: 'S', entityType: 'npc', isNPC: true, faccion: 'pirata', name: 'Drone pirata',
        x: -r / l * dist, y: u / l * dist, z: f / l * dist, vx: 0, vy: 0, vz: 0,
        aiState: 'ATTACK', lockedTargetId: 'yo', shield: 100, armor: 0, hull: 100,
    }, extra || {});
}
const ESHOSTIL = { esHostil: (n) => n.isNPC && n.faccion === 'pirata', azar };
const quienVe = (r, u, f) => {
    const l = Math.hypot(r, u, f);
    const d = { r: r / l, u: u / l, f: f / l };
    return T.MONTAJES.filter((m) => T.enArco(m, d) === '').map((m) => m.id).join('+') || 'ninguna';
};

console.log('--- 1. Arcos ---');
comprueba('encima: solo la dorsal', quienVe(0, 1, 0) === 'dorsal', quienVe(0, 1, 0));
comprueba('debajo: solo la ventral', quienVe(0, -1, 0) === 'ventral', quienVe(0, -1, 0));
comprueba('de costado, a la altura del ala: las dos', quienVe(1, 0, 0) === 'dorsal+ventral' && quienVe(-1, 0.05, 0.2) === 'dorsal+ventral', quienVe(1, 0, 0));
comprueba('delante a ras: la dorsal (la barbilla tapa a la ventral)', quienVe(0, 0, 1) === 'dorsal', quienVe(0, 0, 1));
comprueba('detras a ras: la ventral (las aletas tapan a la dorsal)', quienVe(0, 0, -1) === 'ventral', quienVe(0, 0, -1));
comprueba('delante y un poco abajo: ninguna (bajo el morro)', quienVe(0, -0.2, 1) === 'ninguna', quienVe(0, -0.2, 1));
comprueba('detras y un poco arriba: ninguna (tras las aletas)', quienVe(0, 0.2, -1) === 'ninguna', quienVe(0, 0.2, -1));
comprueba('a 30° sobre el ala: solo la dorsal', quienVe(1, Math.tan(30 / GRAD), 0) === 'dorsal', quienVe(1, Math.tan(30 / GRAD), 0));

console.log('--- 2. El consejo de la IA ---');
function consejoCon(r, u, f, dist = 300, extraNave) {
    const s = nave(extraNave);
    const p = pirata(r, u, f, dist);
    T.paso(s, [s, p], 0.1, 1000, ESHOSTIL);
    return s.torretas.consejo || {};
}
const k = (o) => (o.c || '-') + (o.lado ? ' ' + o.lado : '');
comprueba('de costado: bien', consejoCon(1, 0, 0.3).c === 'bien', k(consejoCon(1, 0, 0.3)));
comprueba('arriba a estribor: levante el ala de estribor', k(consejoCon(1, 1, 0.2)) === 'levanta_ala estribor', k(consejoCon(1, 1, 0.2)));
comprueba('abajo a babor: baje el ala de babor', k(consejoCon(-1, -1, 0.2)) === 'baja_ala babor', k(consejoCon(-1, -1, 0.2)));
comprueba('justo encima: alabee', consejoCon(0.1, 1, 0.1).c === 'alabee', k(consejoCon(0.1, 1, 0.1)));
comprueba('detras: gire', consejoCon(0.1, 0.25, -1).c === 'gire', k(consejoCon(0.1, 0.25, -1)));
comprueba('delante: es suyo, capitan', consejoCon(0, 0.1, 1).c === 'morro', k(consejoCon(0, 0.1, 1)));
comprueba('con el seguro puesto: quite el seguro', consejoCon(1, 0, 0, 300, { armado: false }).c === 'seguro');
comprueba('lejos: fuera de alcance', consejoCon(1, 0, 0, 900).c === 'lejos', k(consejoCon(1, 0, 0, 900)));
// Ladeada 90° a estribor (arriba = -x... el ala de estribor abajo): lo que
// estaba "encima" queda de costado.
{
    const s = nave({ upX: -1, upY: 0, upZ: 0 });
    const p = pirata(0, 1, 0.2, 300);   // en coordenadas del mundo: arriba
    T.paso(s, [s, p], 0.1, 1000, ESHOSTIL);
    comprueba('alabeando 90° el de encima queda de costado: bien', s.torretas.consejo.c === 'bien', k(s.torretas.consejo));
}

console.log('--- 3. A quien dispara ---');
function disparos(seg, s, otros) {
    let n = 0;
    for (let t = 0; t < seg; t += 0.1) n += T.paso(s, [s, ...otros], 0.1, 1000 + t * 1000, ESHOSTIL).length;
    return n;
}
comprueba('a un pirata de costado que nos ataca: las dos torretas', (() => {
    const s = nave(); const n = disparos(3, s, [pirata(1, 0, 0, 300)]);
    return n >= 12 && s.torretas.t.every((t) => t.estado === 'fuego' || t.estado === 'busca');
})());
comprueba('en seguro no sale nada', disparos(3, nave({ armado: false }), [pirata(1, 0, 0, 300)]) === 0);
comprueba('alto el fuego: nada', (() => { const s = nave(); T.ponModo(s, 'alto'); return disparos(3, s, [pirata(1, 0, 0, 300)]) === 0; })());
comprueba('a un civil o a un piloto, nunca', disparos(3, nave(), [
    pirata(1, 0, 0, 300, { faccion: 'civil', id: 'c1', lockedTargetId: '', aiState: 'PATROL' }),
    { id: 'otro', systemId: 'S', entityType: 'ship', x: 300, y: 0, z: 0, vx: 0, vy: 0, vz: 0 }]) === 0);
const pasivo = { lockedTargetId: '', aiState: 'PATROL' };
comprueba('modo libre: a un pirata que pasa', disparos(3, nave(), [pirata(1, 0, 0, 300, pasivo)]) > 0);
comprueba('modo fijado: al que pasa no', (() => { const s = nave(); T.ponModo(s, 'fijado'); return disparos(3, s, [pirata(1, 0, 0, 300, pasivo)]) === 0; })());
comprueba('modo fijado: al que fija el capitan si', (() => {
    const s = nave({ lockedTargetId: 'p1' }); T.ponModo(s, 'fijado'); return disparos(3, s, [pirata(1, 0, 0, 300, pasivo)]) > 0;
})());
comprueba('novato: la IA no rompe la tregua', disparos(3, nave({ novatoIntocable: true }), [pirata(1, 0, 0, 300, pasivo)]) === 0);
comprueba('novato: pero se defiende del que le ataca', disparos(3, nave({ novatoIntocable: true }), [pirata(1, 0, 0, 300)]) > 0);
comprueba('fuera de alcance no gasta', disparos(3, nave(), [pirata(1, 0, 0, 1200)]) === 0);
comprueba('justo encima dispara solo la dorsal', (() => {
    const s = nave(); disparos(2, s, [pirata(0, 1, 0, 300)]);
    return s.torretas.t[0].estado !== 'sin_angulo' && s.torretas.t[1].estado === 'sin_angulo';
})(), 'dorsal y ventral: ' + (() => { const s = nave(); disparos(2, s, [pirata(0, 1, 0, 300)]); return s.torretas.t.map((t) => t.estado).join(', '); })());

console.log('--- 4. Punteria: quieta contra bandazos ---');
// Un pirata cruza de costado a 300 m a 60 m/s durante 12 s. Se vuelan los
// proyectiles de verdad (disparos.js) y se cuentan los impactos.
function punteria(bandazos) {
    semilla = 777;
    const s = nave();
    const p = pirata(1, 0, 0, 300);
    p.vz = 60; p.z = -360;
    const vivos = [];
    let salen = 0, pegan = 0;
    let yaw = 0;
    for (let t = 0; t < 12; t += 0.1) {
        if (bandazos) {
            // Guiñada de vaiven, ±30 °/s.
            const w = 30 * Math.sin(t * 1.3);
            yaw += w / GRAD * 0.1;
            s.headingX = Math.sin(yaw); s.headingZ = Math.cos(yaw);
            s.wy = w;
        }
        p.x += p.vx * 0.1; p.y += p.vy * 0.1; p.z += p.vz * 0.1;
        for (const d of T.paso(s, [s, p], 0.1, t * 1000, ESHOSTIL)) {
            vivos.push(D.dispara({ id: 'yo', systemId: 'S' }, d.o, d.d, t * 1000, t * 1000, T.TORRETA));
            salen++;
        }
        for (let i = vivos.length - 1; i >= 0; i--) {
            const r = D.avanza(vivos[i], [p], 0.1, (n) => ({ x: n.x, y: n.y, z: n.z }), null);
            if (r.r === 'vuela') continue;
            if (r.r === 'impacto') pegan++;
            vivos.splice(i, 1);
        }
    }
    return { salen, pegan, tasa: salen ? pegan / salen : 0 };
}
const quieta = punteria(false), baila = punteria(true);
comprueba('con la nave quieta acierta bastante', quieta.tasa > 0.45, `${quieta.pegan}/${quieta.salen} (${(quieta.tasa * 100).toFixed(0)} %)`);
comprueba('dando bandazos acierta bastante menos', baila.tasa < quieta.tasa * 0.75, `${baila.pegan}/${baila.salen} (${(baila.tasa * 100).toFixed(0)} %)`);

console.log('--- 5. Ventral recogida y modo combate ---');
{
    const s = nave({ isLanded: true });
    T.paso(s, [s, pirata(0, -1, 0, 300)], 0.1, 1000, ESHOSTIL);
    comprueba('posada, la ventral va recogida', s.torretas.t[1].estado === 'recogida');
    const a = nave({ landingMode: true });
    T.paso(a, [a, pirata(0, -1, 0, 300)], 0.1, 1000, ESHOSTIL);
    comprueba('aterrizando, tambien', a.torretas.t[1].estado === 'recogida');
}
{
    const s = nave();
    const p = pirata(1, 0, 0, 1500);
    T.paso(s, [s, p], 0.1, 1000, ESHOSTIL);
    comprueba('un pirata que nos fija a 1,5 km: modo combate', s.torretas.combate === true);
    p.lockedTargetId = ''; p.aiState = 'PATROL'; p.x = -5000;
    T.paso(s, [s, p], 0.1, 6000, ESHOSTIL);
    comprueba('se queda unos segundos despues', s.torretas.combate === true);
    T.paso(s, [s, p], 0.1, 9500, ESHOSTIL);
    comprueba('y se apaga', s.torretas.combate === false);
    const q = nave();
    T.paso(q, [q, pirata(1, 0, 0, 1500, pasivo)], 0.1, 1000, ESHOSTIL);
    comprueba('un pirata lejos que no nos fija: sin modo combate', q.torretas.combate === false);
}
{
    const s = nave();
    s.wy = 30;
    for (let t = 0; t < 3; t += 0.1) T.paso(s, [s, pirata(0, 1, 0, 300)], 0.1, 1000 + t * 1000, ESHOSTIL);
    comprueba('dando bandazos con un hostil cerca: «quieto»', s.torretas.consejo.c === 'quieto', k(s.torretas.consejo));
}
{
    const s = nave();
    T.paso(s, [s, pirata(1, 0, 0, 300)], 0.1, 1000, ESHOSTIL);
    const c = T.paraCliente(s);
    comprueba('al cliente: modo, combate, consejo y cada torreta', c.modo === 'libre' && c.t.length === 2 && Array.isArray(c.t[0].d) && c.consejo);
    comprueba('a los demas: seis numeros', T.aimsDe(s).length === 6);
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
