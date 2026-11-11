/**
 * CAÑONES APUNTADOS, SIN RED
 *
 *     node server/tests/disparos.js
 *
 * Lo que tiene que cumplir el disparo con la nave: que pegue si se apunta
 * bien y falle si no, que la compensacion de retardo acierte a lo que el
 * piloto VEIA y no a donde esta la nave ahora, que el servidor no acepte
 * disparos imposibles, y que los NPC apunten con adelanto y con su error.
 */
const D = require('../disparos.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const DT = 0.1;

function nave(id, x, y, z, extra) {
    return Object.assign({ id, name: 'Nave ' + id, systemId: 'Jita', entityType: 'ship',
        x, y, z, vx: 0, vy: 0, vz: 0, headingX: 0, headingY: 0, headingZ: 1,
        capacitor: 100 }, extra || {});
}

/** Vuela un proyectil hasta que acaba. `mueve(t)` mueve los blancos. */
function vuela(p, naves, hist, t0, mueve) {
    let ahora = t0;
    for (let i = 0; i < 40; i++) {
        ahora += DT * 1000;
        if (mueve) mueve(ahora);
        for (const n of naves) hist.anota(n, ahora);
        const r = D.avanza(p, naves, DT, (n, t) => hist.posicion(n, t));
        if (r.r !== 'vuela') return r;
    }
    return { r: 'colgado' };
}

console.log('=== APUNTAR BIEN PEGA, APUNTAR MAL FALLA ===');
{
    const hist = new D.Historial();
    const a = nave('a', 0, 0, 0), b = nave('b', 0, 0, 300);
    const p = D.dispara(a, { x: 0, y: 0, z: 4 }, { x: 0, y: 0, z: 1 }, 0, 0);
    const r = vuela(p, [a, b], hist, 0);
    comprueba('al frente, a 300 m: pega', r.r === 'impacto' && r.nave === b, r.r);
    comprueba('en el casco, no en el centro', Math.abs(p.z - (300 - D.radioDe(b))) < 1.0, 'z=' + p.z.toFixed(1));
    const p2 = D.dispara(a, { x: 0, y: 0, z: 4 }, { x: 0.05, y: 0, z: 1 }, 0, 0);
    comprueba('3° de lado a 300 m: falla', vuela(p2, [a, b], new D.Historial(), 0).r === 'fin');
    const p3 = D.dispara(a, { x: 0, y: 0, z: 4 }, { x: 0, y: 0, z: 1 }, 0, 0);
    const lejos = nave('c', 0, 0, 600);
    comprueba('a 600 m no llega (alcance ~400)', vuela(p3, [a, lejos], new D.Historial(), 0).r === 'fin');
    const p4 = D.dispara(a, { x: 0, y: 0, z: 4 }, { x: 0, y: 0, z: 1 }, 0, 0);
    comprueba('no se pega a si mismo', vuela(p4, [a], new D.Historial(), 0).r === 'fin');
}

console.log('=== UN CAZA CRUZANDO: HAY QUE ADELANTARSE ===');
{
    // Cruza de izquierda a derecha a 80 m/s, a 250 m.
    const mk = () => nave('b', -60, 0, 250, { vx: 80 });
    const mueve = (b) => () => { b.x += b.vx * DT; };
    const a = nave('a', 0, 0, 0);
    let b = mk();
    const recto = D.dispara(a, { x: 0, y: 0, z: 0 }, { x: -60, y: 0, z: 250 }, 0, 0);
    comprueba('apuntando a donde esta: falla', vuela(recto, [a, b], new D.Historial(), 0, mueve(b)).r === 'fin');
    b = mk();
    a.canonUltimo = 0;
    const t = D.interceptacion({ x: 0, y: 0, z: 0 }, b, { x: 80, y: 0, z: 0 }, D.CANON.velocidad);
    const adelantado = D.dispara(a, { x: 0, y: 0, z: 0 }, { x: -60 + 80 * t, y: 0, z: 250 }, 0, 0);
    const r = vuela(adelantado, [a, b], new D.Historial(), 0, mueve(b));
    comprueba('al punto de adelanto: pega', r.r === 'impacto', 't=' + t.toFixed(2) + ' s');
}

console.log('=== COMPENSACION DE RETARDO ===');
{
    // El piloto VE al caza donde estaba hace 200 ms y le apunta ahi. Sin
    // compensar, el disparo se probaria contra donde esta ahora -16 m mas
    // alla- y fallaria.
    const hist = new D.Historial();
    const a = nave('a', 0, 0, 0);
    const b = nave('b', 0, 0, 200, { vx: 80 });
    let ahora = 10000;
    for (let i = 0; i < 10; i++) { b.x += b.vx * DT; ahora += 100; hist.anota(b, ahora); hist.anota(a, ahora); }
    const visto = hist.posicion(b, ahora - 200);
    const t = D.interceptacion({ x: 0, y: 0, z: 0 }, visto, { x: 80, y: 0, z: 0 }, D.CANON.velocidad);
    const dir = { x: visto.x + 80 * t, y: 0, z: visto.z };
    const con = D.dispara(a, { x: 0, y: 0, z: 0 }, dir, ahora - 200, ahora);
    comprueba('con el instante que veia: pega', vuela(con, [a, b], hist, ahora, () => { b.x += b.vx * DT; }).r === 'impacto');

    const hist2 = new D.Historial();
    const b2 = nave('b', 0, 0, 200, { vx: 80 });
    let ahora2 = 10000;
    for (let i = 0; i < 10; i++) { b2.x += b2.vx * DT; ahora2 += 100; hist2.anota(b2, ahora2); }
    a.canonUltimo = 0;
    const sin = D.dispara(a, { x: 0, y: 0, z: 0 }, dir, ahora2, ahora2);
    comprueba('sin compensar, el mismo disparo falla', vuela(sin, [a, b2], hist2, ahora2, () => { b2.x += b2.vx * DT; }).r === 'fin');

    a.canonUltimo = 0;
    const tramposo = D.dispara(a, { x: 0, y: 0, z: 0 }, dir, ahora - 5000, ahora);
    comprueba('el retroceso tiene tope', ahora - tramposo.tv === D.CANON.retrocesoMax, (ahora - tramposo.tv) + ' ms');
}

console.log('=== EL SERVIDOR NO ACEPTA DISPAROS IMPOSIBLES ===');
{
    const a = nave('a', 0, 0, 0);
    const o = { x: 0, y: 0, z: 3 };
    comprueba('normal: se acepta', D.valida(a, o, { x: 0, y: 0, z: 1 }) === '');
    comprueba('hacia atras: no', D.valida(a, o, { x: 0, y: 0, z: -1 }) === 'direccion');
    comprueba('a 20° del morro: si', D.valida(a, o, { x: Math.sin(0.35), y: 0, z: Math.cos(0.35) }) === '');
    comprueba('desde 200 m de la nave: no', D.valida(a, { x: 200, y: 0, z: 0 }, { x: 0, y: 0, z: 1 }) === 'origen');
    const rapida = nave('r', 0, 0, 0, { vz: 170 });
    comprueba('a 170 m/s, 60 m por delante: si (prediccion)', D.valida(rapida, { x: 0, y: 0, z: 60 }, { x: 0, y: 0, z: 1 }) === '');
    D.dispara(a, o, { x: 0, y: 0, z: 1 }, 1000, 1000);
    comprueba('justo despues: cadencia', D.valida(a, o, { x: 0, y: 0, z: 1 }, D.CANON, 1050) === 'cadencia');
    comprueba('un poco antes de tiempo (vaiven de red): se acepta', D.valida(a, o, { x: 0, y: 0, z: 1 }, D.CANON, 1170) === '');
    a.canonUltimo = 0; a.capacitor = 1;
    comprueba('sin condensador: no', D.valida(a, o, { x: 0, y: 0, z: 1 }) === 'condensador');
    a.capacitor = 100; a.isLanded = true;
    comprueba('posado: no', D.valida(a, o, { x: 0, y: 0, z: 1 }) === 'posado');
    a.isLanded = false;
    comprueba('datos rotos: no', D.valida(a, o, { x: NaN, y: 0, z: 1 }) === 'datos');
    // En piloto automatico la proa (headingX..) se queda vieja y solo giran
    // los angulos: manda lo que dicen los angulos.
    const auto = nave('au', 0, 0, 0, { rotY: 90, rotX: 0 });
    comprueba('piloto automatico: vale el morro de los angulos', D.valida(auto, o, { x: 1, y: 0, z: 0 }) === '');
    comprueba('y no la proa vieja', D.valida(auto, o, { x: 0, y: 0, z: 1 }) === 'direccion');
    const c = nave('c', 0, 0, 0);
    D.dispara(c, o, { x: 0, y: 0, z: 1 }, 0, 0);
    comprueba('cada disparo gasta condensador', Math.abs(c.capacitor - (100 - D.CANON.capCoste)) < 1e-9, c.capacitor.toFixed(1));
    const cps = D.CANON.capCoste / D.CANON.cadencia;
    comprueba('disparando sin parar se gasta mas de lo que recarga (6/s)', cps > 6, cps.toFixed(1) + '/s');
}

console.log('=== LOS NPC APUNTAN CON ADELANTO Y FALLAN ALGUNA ===');
{
    let semilla = 7;
    const azar = () => { semilla = (semilla * 16807) % 2147483647; return semilla / 2147483647; };
    // Cuantas pegan contra un piloto que cruza a 60 m/s, con el error de
    // un caza pirata (npc_ai.js). `esquiva` cambia de rumbo mientras el
    // proyectil viaja, que es lo que invalida el punto de adelanto.
    function tanda(esquiva) {
        let pegan = 0;
        for (let i = 0; i < 200; i++) {
            const pirata = nave('p', 0, 0, 0, { isNPC: true, faccion: 'pirata' });
            const piloto = nave('j', -40, 10, 250, { vx: 60 });
            const d = D.apuntaNpc(pirata, piloto, D.CANON_NPC, 2.5, azar);
            const pr = D.dispara(pirata, { x: 0, y: 0, z: 0 }, d, 0, 0, D.CANON_NPC);
            let t = 0;
            const mueve = () => {
                t += DT;
                if (esquiva && t > 0.2) { piloto.vx = -30; piloto.vy = 45; }
                piloto.x += piloto.vx * DT; piloto.y += piloto.vy * DT;
            };
            if (vuela(pr, [pirata, piloto], new D.Historial(), 0, mueve).r === 'impacto') pegan++;
        }
        return pegan;
    }
    const recto = tanda(false), esquivando = tanda(true);
    comprueba('a 250 m contra uno que cruza recto, pegan bastantes', recto > 60, recto + ' / 200');
    comprueba('pero no todas', recto < 190, recto + ' / 200');
    comprueba('esquivar sirve: pegan mucho menos', esquivando < recto * 0.5, esquivando + ' / 200');
    const quieto = nave('q', 0, 0, 200);
    const d0 = D.apuntaNpc(nave('p', 0, 0, 0), quieto, D.CANON_NPC, 0);
    comprueba('sin error, a uno quieto, justo al centro', Math.abs(d0.z - 1) < 1e-9);
}

console.log('=== HISTORIAL ===');
{
    const h = new D.Historial(1000);
    const n = nave('n', 0, 0, 0);
    for (let t = 0; t <= 2000; t += 100) { n.x = t / 10; h.anota(n, t); }
    comprueba('interpola entre muestras', Math.abs(h.posicion(n, 1550).x - 155) < 1e-9, String(h.posicion(n, 1550).x));
    comprueba('en el futuro, la actual', h.posicion(n, 9999).x === n.x);
    comprueba('solo guarda un segundo', h.muestras.get('n').length <= 12, String(h.muestras.get('n').length));
}

console.log(fallos ? '\n' + fallos + ' FALLOS' : '\nTODO BIEN');
process.exit(fallos ? 1 : 0);
