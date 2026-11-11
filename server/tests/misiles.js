/**
 * MISILES GUIADOS, SIN RED
 *
 *     node server/tests/misiles.js
 *
 * Lo que pidio el jugador, medido: que tarden un poco en llegar y que, si
 * salen, peguen. Se lanza contra blancos que se portan de todas las
 * maneras que se le ocurren a un piloto que no quiere morir -quieto, huir
 * recto, esquivar a los lados, dar vueltas cerradas- y se cuenta cuantos
 * llegan y cuanto tardan.
 */
const M = require('../misiles.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const DT = 0.1;

function nave(id, x, y, z) {
    const n = { id, systemId: 'Jita', entityType: 'ship', x, y, z, vx: 0, vy: 0, vz: 0,
        headingX: 0, headingY: 0, headingZ: 1 };
    M.equipaNave(n);
    return n;
}

/**
 * Vuela un misil contra un blanco que se mueve con `mueve(blanco, t)`.
 * Devuelve { r: 'impacto'|'perdido', t }.
 */
function vuela(dist, mueve, conf) {
    const a = nave('a', 0, 0, 0);
    const b = nave('b', 0, 0, dist);
    const m = M.lanza(a, b, conf);
    let t = 0;
    for (;;) {
        t += DT;
        mueve(b, t);
        b.x += b.vx * DT; b.y += b.vy * DT; b.z += b.vz * DT;
        const r = M.avanza(m, b, DT);
        if (r !== 'vuela') return { r, t };
    }
}

const quieto = () => {};
const huyeRecto = (b) => { b.vx = 0; b.vy = 0; b.vz = 40; };          // mas que cualquier nave (17,5)
const esquiva = (b, t) => { b.vx = 35 * Math.sign(Math.sin(t * 1.5)); b.vy = 10 * Math.cos(t * 2); b.vz = 0; };
const circulo = (b, t) => { b.vx = 30 * Math.cos(t * 1.2); b.vy = 0; b.vz = 30 * Math.sin(t * 1.2); };
const deFrente = (b) => { b.vx = 0; b.vy = 0; b.vz = -30; };           // viene hacia el lanzador

console.log('=== MISILES: SEGUIMIENTO ===');
for (const [nombre, mueve] of [['quieto', quieto], ['huye recto a 40 m/s', huyeRecto],
        ['esquiva a los lados', esquiva], ['vueltas cerradas', circulo], ['de frente', deFrente]]) {
    for (const dist of [60, 300, 800]) {
        const { r, t } = vuela(dist, mueve);
        comprueba(nombre + ' a ' + dist + ' m', r === 'impacto', r + ' en ' + t.toFixed(1) + ' s');
    }
}

console.log('=== MISILES: TARDAN UN POCO ===');
{
    const { t } = vuela(300, quieto);
    comprueba('a 300 m no es instantaneo', t >= 2.0, t.toFixed(1) + ' s (el laser: 0)');
    comprueba('a 300 m tampoco es eterno', t <= 5.0, t.toFixed(1) + ' s');
    const lejos = vuela(800, quieto).t;
    comprueba('a 800 m llega antes de agotarse', lejos < M.MISIL.vida, lejos.toFixed(1) + ' s');
}

console.log('=== MISILES: SALE HACIA LA PROA Y LUEGO TUERCE ===');
{
    // El blanco a la derecha y la nave mirando al frente: el misil no
    // puede girar 90 grados de golpe, primero avanza hacia la proa.
    const a = nave('a', 0, 0, 0);
    const b = nave('b', 300, 0, 0);
    const m = M.lanza(a, b);
    M.avanza(m, b, DT); M.avanza(m, b, DT);
    comprueba('los primeros tics van hacia la proa', m.z > Math.abs(m.x),
        'x=' + m.x.toFixed(1) + ' z=' + m.z.toFixed(1));
    let r = 'vuela';
    for (let i = 0; i < 200 && r === 'vuela'; i++) r = M.avanza(m, b, DT);
    comprueba('y aun asi pega', r === 'impacto', r);
}

console.log('=== MISILES: SE PIERDEN SI NO HAY A QUIEN PEGAR ===');
{
    const a = nave('a', 0, 0, 0);
    const b = nave('b', 0, 0, 400);
    const m = M.lanza(a, b);
    M.avanza(m, b, DT);
    b.isDestroyed = true;
    comprueba('blanco destruido: perdido', M.avanza(m, b, DT) === 'perdido');
    const m2 = M.lanza(a, nave('c', 0, 0, 400));
    const c = nave('c', 0, 0, 400); c.systemId = 'Rens';
    comprueba('blanco en otro sistema: perdido', M.avanza(m2, c, DT) === 'perdido');
}

console.log('=== MISILES: CARGADOR, CADENCIA Y RECARGA ===');
{
    const a = nave('a', 0, 0, 0);
    const b = nave('b', 0, 0, 300);
    comprueba('se puede lanzar', M.puedeLanzar(a, b) === '');
    M.lanza(a, b);
    comprueba('justo despues, cadencia', M.puedeLanzar(a, b) === M.ESPERA);
    comprueba('gasta uno', a.misiles === M.MISIL.cargador - 1, a.misiles + ' / ' + M.MISIL.cargador);
    for (let i = 0; i < 20; i++) M.tickNave(a, DT);
    comprueba('pasada la cadencia, otra vez', M.puedeLanzar(a, b) === '');
    a.misiles = 0;
    comprueba('sin misiles: avisa', /Sin misiles/.test(M.puedeLanzar(a, b)));
    for (let i = 0; i < Math.round(M.MISIL.recarga / DT) + 1; i++) M.tickNave(a, DT);
    comprueba('recarga uno en ' + M.MISIL.recarga + ' s', a.misiles === 1, String(a.misiles));
    const lejos = nave('l', 0, 0, M.MISIL.alcance + 50);
    comprueba('fuera de alcance: avisa', /alcance/.test(M.puedeLanzar(a, lejos)));
    const roca = nave('r', 0, 0, 100); roca.entityType = 'asteroid';
    comprueba('a una roca no', /solo fijan naves/.test(M.puedeLanzar(a, roca)));
    a.isLanded = true;
    comprueba('posado no', /posado/.test(M.puedeLanzar(a, b)));
    const vieja = { id: 'v', systemId: 'Jita', x: 0, y: 0, z: 0 };
    M.tickNave(vieja, DT);
    comprueba('una nave de disco sin campos se equipa sola', vieja.misiles === M.MISIL.cargador);
}

console.log('=== MISILES DE PIRATA: MAS LENTOS, PERO TAMBIEN PEGAN ===');
{
    const { r, t } = vuela(400, esquiva, M.MISIL_NPC);
    comprueba('el pirata pega a quien esquiva', r === 'impacto', t.toFixed(1) + ' s');
    const propio = vuela(400, esquiva).t;
    comprueba('y tarda mas que el del jugador', t > propio, t.toFixed(1) + ' > ' + propio.toFixed(1));
}

console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO BIEN');
process.exit(fallos ? 1 : 0);
