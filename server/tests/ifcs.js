/**
 * EL NUCLEO DEL IFCS, SIN SERVIDOR
 *
 *     node server/tests/ifcs.js
 *
 * Comprueba la fisica y el comportamiento de server/ifcs.js con mandos
 * sinteticos: que flota, que acelera hasta el tope y no mas, que frena solo
 * en acoplado y conserva la inercia en desacoplado, que derrapa al virar
 * rapido, que el G-safe recorta, que el piloto se desmaya sin el, que la
 * carga pesa, y que la actitud sigue siendo una base ortonormal tras mucho
 * rato de mandos al azar.
 *
 * Todo con la ASISTENCIA encendida: es el IFCS de siempre, con cuentas
 * exactas. El vuelo realista (asistencia apagada) y el aire lo prueba
 * tests/vuelo_realista_sim.js. Los tiempos son los de la Laborer de
 * carguera (20/10/2026): 1,8 g hacia delante y giros lentos.
 */
const I = require('../ifcs.js');
const cfgN = () => Object.assign(I.configNueva(), { asistido: true });

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const P = I.perfilDe(null);
const SIN_G = { gx: 0, gy: 0, gz: 0, densidad: 0, carga: 0 };
const CON_G = { gx: 0, gy: -9.81, gz: 0, densidad: 1, carga: 0 };
const nada = () => ({ cabeceo: 0, guinada: 0, alabeo: 0, adelante: 0, lateral: 0, vertical: 0, boost: false, freno: false });
const nuevo = () => I.estadoNuevo(0, 0, 0, 0, 0, 1, 0, 1, 0);
const vel = (e) => Math.sqrt(e.vx * e.vx + e.vy * e.vy + e.vz * e.vz);
function corre(e, m, cfg, env, s, t) { I.avanza(e, m, cfg, P, env, s, t); }

console.log('--- Flotar ---');
{
    const e = nuevo(); const c = cfgN();
    corre(e, nada(), c, CON_G, 10);
    comprueba('acoplado y sin mandos, con gravedad: se queda donde esta', Math.abs(e.py) < 0.05 && vel(e) < 0.01, `y=${e.py.toFixed(3)} v=${vel(e).toFixed(3)}`);
    const e2 = nuevo(); const c2 = cfgN(); c2.desacoplado = true;
    corre(e2, nada(), c2, CON_G, 10);
    comprueba('desacoplado tambien compensa la gravedad', Math.abs(e2.py) < 0.05, `y=${e2.py.toFixed(3)}`);
}

console.log('--- Acelerar, tope y frenar ---');
{
    const e = nuevo(); const c = cfgN();
    const m = nada(); m.adelante = 1;
    const t = {};
    corre(e, m, c, SIN_G, 2.0, t);
    const a2 = vel(e) / 2.0;
    comprueba('acelera como mucho a su empuje hacia delante', a2 <= P.acel.adelante + 0.1 && a2 > P.acel.adelante * 0.8, `${a2.toFixed(1)} m/s²`);
    corre(e, m, c, SIN_G, 10.0, t);
    comprueba('y se queda en el tope SCM', Math.abs(vel(e) - P.vmax.scm) < 1.0, `${vel(e).toFixed(1)} m/s`);
    comprueba('hacia donde mira', e.vz / vel(e) > 0.999);
    comprueba('telemetria: velocidad hacia delante', Math.abs(t.vAde - vel(e)) < 0.01);
    const m0 = nada();
    corre(e, m0, c, SIN_G, 3.0);
    const trasSoltar = vel(e);
    corre(e, m0, c, SIN_G, 16.0);
    comprueba('al soltar, el acoplado frena solo', trasSoltar < P.vmax.scm && vel(e) < 0.05, `${trasSoltar.toFixed(1)} -> ${vel(e).toFixed(3)}`);
    comprueba('frena con los retros (mas flojos que el principal)', P.vmax.scm - trasSoltar <= P.acel.atras * 3.0 + 1, `perdio ${(P.vmax.scm - trasSoltar).toFixed(1)} m/s en 3 s`);
}

console.log('--- Modos y limitador ---');
{
    for (const modo of I.MODOS) {
        const e = nuevo(); const c = cfgN(); c.modo = modo;
        const m = nada(); m.adelante = 1;
        corre(e, m, c, SIN_G, 25);
        comprueba(`modo ${modo}: tope ${P.vmax[modo]}`, Math.abs(vel(e) - P.vmax[modo]) < 1.0, vel(e).toFixed(1));
    }
    const e = nuevo(); const c = cfgN(); c.limitador = 60;
    const m = nada(); m.adelante = 1;
    corre(e, m, c, SIN_G, 10);
    comprueba('el limitador recorta el tope', Math.abs(vel(e) - 60) < 0.5, vel(e).toFixed(1));
    c.limitador = 999;
    corre(e, m, c, SIN_G, 10);
    comprueba('pero no deja pasar del del modo', Math.abs(vel(e) - P.vmax.scm) < 1.0, vel(e).toFixed(1));
}

console.log('--- Desacoplado: inercia ---');
{
    const e = nuevo(); const c = cfgN(); c.desacoplado = true;
    const m = nada(); m.adelante = 1;
    corre(e, m, c, SIN_G, 1.0);
    const v1 = vel(e);
    corre(e, nada(), c, SIN_G, 5.0);
    comprueba('al soltar conserva la velocidad', Math.abs(vel(e) - v1) < 0.01, `${v1.toFixed(1)} -> ${vel(e).toFixed(1)}`);
    const m2 = nada(); m2.guinada = 1;
    corre(e, m2, c, SIN_G, 4.0);
    const cosang = (e.vx * e.fx + e.vy * e.fy + e.vz * e.fz) / vel(e);
    comprueba('girar no tuerce la trayectoria: vuela de lado', cosang < 0.6 && Math.abs(vel(e) - v1) < 0.01, `angulo morro-velocidad ${(Math.acos(cosang) * 57.3).toFixed(0)}°`);
    const mf = nada(); mf.freno = true;
    corre(e, mf, c, SIN_G, 6.0);
    comprueba('el freno para tambien en desacoplado', vel(e) < 0.05, vel(e).toFixed(3));
}

console.log('--- Derrape: virar rapido en acoplado ---');
{
    const e = nuevo(); const c = cfgN();
    const m = nada(); m.adelante = 1;
    corre(e, m, c, SIN_G, 8);
    m.guinada = 1;
    corre(e, m, c, SIN_G, 2.0);
    const cosang = (e.vx * e.fx + e.vy * e.fy + e.vz * e.fz) / vel(e);
    const ang = Math.acos(Math.min(1, cosang)) * 57.3;
    comprueba('la trayectoria se queda atras del morro (derrapa)', ang > 10, `${ang.toFixed(0)}°`);
    m.guinada = 0;
    corre(e, m, c, SIN_G, 16);
    const cos2 = (e.vx * e.fx + e.vy * e.fy + e.vz * e.fz) / vel(e);
    comprueba('y el IFCS la vuelve a alinear', cos2 > 0.999, `${(Math.acos(Math.min(1, cos2)) * 57.3).toFixed(2)}°`);
}

console.log('--- Giro con inercia ---');
{
    const e = nuevo(); const c = cfgN();
    const m = nada(); m.cabeceo = 1;
    corre(e, m, c, SIN_G, 0.1);
    comprueba('el morro arranca con aceleracion limitada', e.wp < P.giro.cabeceo && e.wp > 0, `${e.wp.toFixed(1)} °/s a los 0,1 s`);
    corre(e, m, c, SIN_G, 1.0);
    comprueba('y llega a su tasa maxima', Math.abs(e.wp - P.giro.cabeceo) < 0.01, e.wp.toFixed(1));
    corre(e, nada(), c, SIN_G, 1.0);
    comprueba('al soltar se para', e.wp === 0);
    const e2 = nuevo(); const c2 = cfgN(); c2.modo = 'precision';
    corre(e2, m, c2, SIN_G, 2.0);
    comprueba('en precision gira mas despacio', Math.abs(e2.wp - P.giro.cabeceo * I.GIRO_MODO.precision) < 0.01, e2.wp.toFixed(1));
    // Signos, los del vuelo de siempre.
    const s1 = nuevo(); const ms = nada(); ms.cabeceo = 1; corre(s1, ms, cfgN(), SIN_G, 1.0);
    comprueba('cabeceo positivo = morro arriba', s1.fy > 0.1);
    const s2 = nuevo(); const my = nada(); my.guinada = 1; corre(s2, my, cfgN(), SIN_G, 1.5);
    // Derecha de la nave = morro x arriba; mirando a +z con arriba +y es -x.
    comprueba('guiñada positiva = morro a la derecha', s2.fx < -0.1);
}

console.log('--- Postcombustion y G-safe ---');
{
    const e = nuevo(); const c = cfgN(); c.gsafe = false; c.modo = 'nav';
    const m = nada(); m.adelante = 1; m.boost = true;
    const t = {};
    corre(e, m, c, SIN_G, 0.5, t);
    comprueba('con postcombustion empuja mas', vel(e) / 0.5 > P.acel.adelante * 1.3, `${(vel(e) / 0.5).toFixed(1)} m/s²`);
    comprueba('y gasta reserva', e.boost < 1, e.boost.toFixed(3));
    // En desacoplado se empuja sin parar: ahi si se agota. (En acoplado, ya en
    // el tope no hace falta empujar y no se gasta.)
    c.desacoplado = true;
    corre(e, m, c, SIN_G, P.boostDuracion + 1, t);
    comprueba('empujando sin parar, la reserva se acaba', e.boost === 0);
    comprueba('y sin reserva ya no hay postcombustion', t.boosting === false);
    corre(e, nada(), c, SIN_G, P.boostRecarga + 1, t);
    comprueba('y se recarga', e.boost === 1);
    // G-safe: un caza con propulsores de 12 g no debe pasar de 7 hacia delante.
    const P2 = I.perfilDe({ acel: { adelante: 120 } });
    const e2 = nuevo(); const c2 = cfgN(); c2.modo = 'nav';
    const t2 = {};
    I.avanza(e2, m, c2, P2, SIN_G, 0.3, t2);
    comprueba('G-safe recorta el empuje al limite del piloto', Math.abs(t2.gAde - P2.gsafe.adelante) < 0.05, `${t2.gAde.toFixed(2)} g`);
}

console.log('--- Fuerza G y desmayo ---');
{
    // Sin G-safe y con propulsores verticales de 9 g, subiendo a fondo.
    const P3 = I.perfilDe({ acel: { arriba: 90 }, vmax: { scm: 2000 } });
    const e = nuevo(); const c = cfgN(); c.gsafe = false;
    const m = nada(); m.vertical = 1;
    const t = {};
    let segundos = 0;
    while (e.inconsciente <= 0 && segundos < 20) { I.avanza(e, m, c, P3, SIN_G, 0.1, t); segundos += 0.1; }
    comprueba('a 9 g sostenidas el piloto pierde el conocimiento', e.inconsciente > 0, `a los ${segundos.toFixed(1)} s (${t.gVer.toFixed(1)} g)`);
    const v0 = vel(e);
    I.avanza(e, m, c, P3, SIN_G, 1.0, t);
    comprueba('inconsciente, los mandos no responden: el IFCS frena', vel(e) < v0, `${v0.toFixed(0)} -> ${vel(e).toFixed(0)} m/s`);
    I.avanza(e, nada(), c, P3, SIN_G, I.INCONSCIENTE_S + 10, t);
    comprueba('y se despierta', e.inconsciente === 0 && e.estres < 0.5);
    const e2 = nuevo(); const c2 = cfgN();
    let desmayo = false;
    for (let i = 0; i < 200; i++) { I.avanza(e2, m, c2, P3, SIN_G, 0.1); if (e2.inconsciente > 0) desmayo = true; }
    comprueba('con G-safe no se llega a desmayar', !desmayo, `estres ${e2.estres.toFixed(2)}`);
}

console.log('--- Carga y aire ---');
{
    const m = nada(); m.adelante = 1;
    const e = nuevo(); corre(e, m, cfgN(), { ...SIN_G, carga: 1 }, 1.0);
    comprueba('con la bodega llena acelera menos', Math.abs(vel(e) - P.acel.adelante / (1 + P.pesoCarga)) < 1.5, `${vel(e).toFixed(1)} m/s en 1 s`);
    const e2 = nuevo(); const c2 = cfgN(); c2.modo = 'nav';
    corre(e2, m, c2, CON_G, 60);
    const terminal = Math.sqrt(P.acel.adelante / P.aero.cd0);
    comprueba('en el aire la resistencia pone un techo natural', vel(e2) < P.vmax.nav && Math.abs(vel(e2) - terminal) < 15, `${vel(e2).toFixed(0)} m/s (teorico ${terminal.toFixed(0)})`);
}

console.log('--- Proximidad al suelo ---');
{
    // Suelo en y = 0, gravedad hacia abajo, mando abajo a fondo desde 300 m.
    const e = I.estadoNuevo(0, 300, 0, 0, 0, 1, 0, 1, 0); const c = cfgN();
    const m = nada(); m.vertical = -1;
    let alTocar = null;
    for (let i = 0; i < 60 * 40 && alTocar === null; i++) {
        I.paso(e, m, c, P, { gx: 0, gy: -9.81, gz: 0, densidad: 1, carga: 0, alt: Math.max(0, e.py) }, I.PASO, null);
        if (e.py <= 3) alTocar = -e.vy;
    }
    comprueba('bajando a fondo, llega al suelo despacio (acoplado)', alTocar !== null && alTocar < 5, `${alTocar && alTocar.toFixed(1)} m/s a 3 m`);
    const e2 = I.estadoNuevo(0, 300, 0, 0, 0, 1, 0, 1, 0); const c2 = cfgN(); c2.desacoplado = true;
    let v2 = null;
    for (let i = 0; i < 60 * 40 && v2 === null; i++) {
        I.paso(e2, m, c2, P, { gx: 0, gy: -9.81, gz: 0, densidad: 1, carga: 0, alt: Math.max(0, e2.py) }, I.PASO, null);
        if (e2.py <= 3) v2 = -e2.vy;
    }
    comprueba('en desacoplado no hay asistencia: el piloto manda', v2 !== null && v2 > 30, `${v2 && v2.toFixed(1)} m/s a 3 m`);
}

console.log('--- Nivelar ---');
{
    // Nave inclinada 40° en alabeo y 25° en cabeceo, con gravedad hacia -y.
    const e = nuevo();
    const r1 = Math.PI / 180;
    const cr = Math.cos(40 * r1), sr = Math.sin(40 * r1), cp = Math.cos(25 * r1), sp = Math.sin(25 * r1);
    e.fx = 0; e.fy = sp; e.fz = cp;
    e.ux = sr * 1; e.uy = cr * cp; e.uz = -cr * sp;
    const l = Math.hypot(e.ux, e.uy, e.uz); e.ux /= l; e.uy /= l; e.uz /= l;
    const c = cfgN(); c.nivelar = true;
    const G = { gx: 0, gy: -9.81, gz: 0, densidad: 0, carga: 0 };
    corre(e, nada(), c, G, 4);
    const ang = Math.acos(Math.min(1, e.uy)) * 57.3;
    comprueba('con nivelar, la nave vuelve a nivel sola', ang < 1.5, `${ang.toFixed(2)}° de la vertical`);
    // Deshacer 40° de alabeo y 25° de cabeceo a la vez mueve algo el rumbo
    // (los giros no conmutan); el IFCS lo compensa con guiñada, no del todo.
    comprueba('cambiando poco el rumbo', Math.abs(Math.atan2(e.fx, e.fz)) < 6 / 57.3, `rumbo ${(Math.atan2(e.fx, e.fz) * 57.3).toFixed(2)}°`);
    const m = nada(); m.cabeceo = 1;
    corre(e, m, c, G, 1.5);
    comprueba('pero el piloto manda en el eje que toca', e.fy > 0.3, `morro ${(Math.asin(e.fy) * 57.3).toFixed(0)}° arriba`);
    const e2 = nuevo(); e2.ux = 0.5; e2.uy = Math.sqrt(0.75); const c2 = cfgN();
    corre(e2, nada(), c2, G, 4);
    comprueba('sin nivelar, la actitud se conserva', Math.abs(e2.ux - 0.5) < 1e-6);
}

console.log('--- Crucero ---');
{
    const e = nuevo(); const c = cfgN(); c.crucero = true;
    const m = nada(); m.adelante = 1;
    corre(e, m, c, SIN_G, 3.0);
    corre(e, nada(), c, SIN_G, 5.0);
    comprueba('en crucero, soltar el gas mantiene la velocidad', vel(e) > 40 && Math.abs(vel(e) - e.cruceroVel) < 0.5, `${vel(e).toFixed(1)} m/s`);
}

console.log('--- La actitud no se deforma ---');
{
    const e = nuevo(); const c = cfgN();
    let s = 12345;
    const rnd = () => { s = (s * 1103515245 + 12345) % 2147483648; return s / 2147483648 * 2 - 1; };
    for (let i = 0; i < 3000; i++) {
        const m = { cabeceo: rnd(), guinada: rnd(), alabeo: rnd(), adelante: rnd(), lateral: rnd(), vertical: rnd(), boost: rnd() > 0.5, freno: false };
        I.avanza(e, m, c, P, CON_G, 0.1);
    }
    const lf = Math.hypot(e.fx, e.fy, e.fz), lu = Math.hypot(e.ux, e.uy, e.uz);
    const dot = e.fx * e.ux + e.fy * e.uy + e.fz * e.uz;
    comprueba('morro y arriba siguen unitarios y perpendiculares', Math.abs(lf - 1) < 1e-9 && Math.abs(lu - 1) < 1e-9 && Math.abs(dot) < 1e-9,
        `|f|-1=${(lf - 1).toExponential(1)} f·u=${dot.toExponential(1)}`);
    comprueba('y ningun numero se rompe', [e.px, e.py, e.pz, e.vx, e.vy, e.vz].every(Number.isFinite));
}

console.log('--- Bajar con el morro cabeceado va recto hacia abajo ---');
{
    // Morro 48 grados hacia abajo (como una nave aparcada torcida), gravedad
    // hacia -y y sobre el suelo: Ctrl a fondo tiene que bajar en la vertical,
    // no hacia atras por el eje de la nave.
    const a = 48 * Math.PI / 180;
    const e = I.estadoNuevo(0, 0, 0, 0, -Math.sin(a), Math.cos(a), 0, Math.cos(a), Math.sin(a));
    const cfg = cfgN();
    const env = { gx: 0, gy: -9.81, gz: 0, densidad: 1, carga: 0, alt: 800 };
    const m = { cabeceo: 0, guinada: 0, alabeo: 0, adelante: 0, lateral: 0, vertical: -1 };
    I.avanza(e, m, cfg, P, env, 4, {});
    const horiz = Math.sqrt(e.px * e.px + e.pz * e.pz);
    comprueba('baja', e.py < -10, 'y=' + e.py.toFixed(1));
    comprueba('y casi no se mueve en horizontal', horiz < Math.abs(e.py) * 0.05, 'horizontal=' + horiz.toFixed(2) + ' m');
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
