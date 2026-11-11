// EL COMBUSTIBLE (server/combustible.js, y como lo cobra la ciudad en economy.js)
//
//     node server/tests/combustible.js
//
// Lo que importa es la promesa de diseño: volar es gratis, solo gastan el
// boost y el salto, nadie se queda varado, y el agua llena el deposito.
const C = require('../combustible');
const E = require('../economy');
const Modulos = require('../modulos');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}
const nave = (extra = {}) => { const s = Object.assign({ modulos: {} }, extra); Modulos.aplica(s); return s; };
const DT = 0.1;

console.log('--- Una ficha de antes');
{
    const s = nave();
    comprueba('el deposito base es de 100', C.max(s) === 100, C.max(s));
    comprueba('sin numero se puede saltar (cuenta como lleno)', C.puedeSaltar(s) && C.puedeBoost(s));
    C.asegura(s);
    comprueba('y entra lleno', s.combustible === 100);
    s.combustible = 9999; C.asegura(s);
    comprueba('nunca por encima del maximo', s.combustible === 100);
}

console.log('--- Volar es gratis');
{
    const s = nave({ combustible: 50 });
    for (let i = 0; i < 600; i++) C.tick(s, DT, {});
    comprueba('un minuto volando sin boost no gasta', s.combustible === 50, s.combustible);
}

console.log('--- La postcombustion gasta');
{
    const s = nave({ combustible: 50 });
    for (let i = 0; i < 80; i++) C.tick(s, DT, { boostSeg: DT });
    const esperado = 50 - 8 * C.CONSUMO_BOOST;
    comprueba('una barra de boost (8 s) gasta lo suyo', Math.abs(s.combustible - esperado) < 1e-6, s.combustible.toFixed(2));
    s.combustible = 0;
    C.tick(s, DT, {});
    comprueba('sin combustible no hay boost', !C.puedeBoost(s));
    for (let i = 0; i < 100; i++) C.tick(s, DT, {});
    comprueba('y la pizca de la emergencia no lo enciende', s.combustible > 0 && !C.puedeBoost(s), s.combustible.toFixed(2));
    s.combustible = C.REENCENDIDO_BOOST; C.tick(s, DT, {});
    comprueba('con unas cuantas unidades vuelve', C.puedeBoost(s));
}

console.log('--- El salto');
{
    const s = nave({ combustible: C.COSTE_SALTO - 1 });
    comprueba('con menos de lo que cuesta no se salta', !C.puedeSaltar(s) && C.cobraSalto(s) === false
        && s.combustible === C.COSTE_SALTO - 1);
    s.combustible = 45;
    comprueba('con bastante se cobra', C.cobraSalto(s) && s.combustible === 45 - C.COSTE_SALTO, s.combustible);
}

console.log('--- Nadie se queda varado');
{
    const s = nave({ combustible: 0 });
    let t = 0;
    while (!C.puedeSaltar(s) && t < 7200) { C.tick(s, 1, {}); t++; }
    comprueba('la celula de emergencia junta un salto', C.puedeSaltar(s), Math.round(t / 60) + ' min');
    comprueba('y tarda lo suyo (entre 10 y 30 minutos)', t >= 600 && t <= 1800, t + ' s');
    for (let i = 0; i < 3600; i++) C.tick(s, 1, {});
    comprueba('pero no pasa de un salto', Math.abs(s.combustible - C.COSTE_SALTO) < 1e-9, s.combustible);
}

console.log('--- El agua llena el deposito');
{
    const s = nave({ combustible: 10 });
    let r, avisoLleno = 0, repostando = 0;
    for (let i = 0; i < 600; i++) {
        r = C.tick(s, DT, { amarizada: true });
        if (r.lleno) avisoLleno++;
        if (r.repostando) repostando++;
    }
    comprueba('amarizada, en un minuto se llena', s.combustible === 100, s.combustible);
    comprueba('avisa de lleno una sola vez', avisoLleno === 1, avisoLleno);
    comprueba('y deja de decir que reposta al llenarse', !r.repostando && repostando > 0);

    const sin = nave({ combustible: 10 });
    for (let i = 0; i < 100; i++) C.tick(sin, DT, { rasante: true });
    comprueba('en rasante SIN colector no reposta', sin.combustible < 11, sin.combustible.toFixed(2));
    const con = nave({ combustible: 10, modulos: { colector: 1 } });
    for (let i = 0; i < 100; i++) C.tick(con, DT, { rasante: true });
    comprueba('con colector si', Math.abs(con.combustible - (10 + 10 * C.REPOSTA_RASANTE)) < 1e-6, con.combustible.toFixed(2));
    const boostYAgua = nave({ combustible: 50, modulos: { colector: 1 } });
    C.tick(boostYAgua, 1, { rasante: true, boostSeg: 1 });
    comprueba('en rasante con boost se gasta y se llena a la vez',
        Math.abs(boostYAgua.combustible - (50 - C.CONSUMO_BOOST + C.REPOSTA_RASANTE)) < 1e-6);
}

console.log('--- Avisos de reserva');
{
    const s = nave({ combustible: 21 });
    let avisos = 0;
    for (let i = 0; i < 100; i++) if (C.tick(s, DT, { boostSeg: DT }).bajo) avisos++;
    comprueba('al cruzar el 20 % avisa una vez', avisos === 1, avisos);
}

console.log('--- Celulas');
{
    const s = nave({ combustible: 90 });
    comprueba('una celula llena hasta el maximo, sin pasarse', C.usaCelula(s) === 10 && s.combustible === 100);
    comprueba('lleno no entra nada', C.usaCelula(s) === 0);
    const v = nave({ combustible: 0 });
    comprueba('vacio entran 25', C.usaCelula(v) === C.CELULA && v.combustible === C.CELULA);
}

console.log('--- El modulo de deposito');
{
    const s = nave({ modulos: { deposito: 2 } });
    comprueba('dos niveles: 200 u', C.max(s) === 200, C.max(s));
}

console.log('--- Repostar en ciudad');
{
    const s = nave({ combustible: 40, credits: 10000 });
    const q = E.refuelQuote('refineria', s);
    const r = E.applyRefuel(s, 'refineria');
    comprueba('llena y cobra lo presupuestado', r.ok && s.combustible === 100 && r.total === q.coste
        && s.credits === 10000 - q.coste, `${q.coste} cr`);
    comprueba('lleno no se cobra', E.applyRefuel(s, 'refineria').ok === false);
    const pobre = nave({ combustible: 0, credits: 30 });
    const rp = E.applyRefuel(pobre, 'puerto');
    comprueba('sin bastante dinero echa lo que se puede pagar', rp.ok && pobre.combustible === 10
        && pobre.credits === 0, `${pobre.combustible} u, quedan ${pobre.credits} cr`);
    const nada = nave({ combustible: 0, credits: 0 });
    comprueba('y sin nada, nada', E.applyRefuel(nada, 'puerto').ok === false && nada.combustible === 0);
    comprueba('en la avanzada sale mas caro que en la refineria',
        E.refuelQuote('avanzada', nave({ combustible: 0 })).coste > E.refuelQuote('refineria', nave({ combustible: 0 })).coste);
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
