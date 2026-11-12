/**
 * MERCADO LOCAL: LA OFERTA BAJA EL PRECIO
 *
 *     node server/tests/mercado.js
 *
 * Lo que importa probar no es que el numero baje -eso es una resta-,
 * sino la curva completa en el tiempo: que un cubo lleno se vacie solo a
 * ritmo constante, que dos minerales de la misma ciudad no se pisen, que
 * dos ciudades del mismo mineral no se pisen, y que un reinicio a media
 * recuperacion no adelante ni atrase nada -la misma propiedad que ya
 * exige eventos.js de sus propios numeros.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_mercado_'));
const Mercado = require('../mercado.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const T0 = 1000000000000;
const HORA = 60 * 60 * 1000;

console.log('--- Sin ventas, el precio es el normal ---');
{
    Mercado._reinicia();
    comprueba('modificador 1.0 si nunca se ha vendido nada',
        Mercado.modificador('c1', 'Feldespato', T0) === 1.0);
}

console.log('');
console.log('--- Vender de golpe hunde el precio ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION, T0);
    comprueba('con el cubo lleno, el precio cae al suelo',
        Mercado.modificador('c1', 'Feldespato', T0) === Mercado.MOD_MINIMO,
        Mercado.modificador('c1', 'Feldespato', T0));
}
{
    Mercado._reinicia();
    Mercado.registraVenta('c2', 'Feldespato', Mercado.SATURACION / 2, T0);
    const mod = Mercado.modificador('c2', 'Feldespato', T0);
    const esperado = 1 - 0.5 * (Mercado.MOD_MAXIMO - Mercado.MOD_MINIMO);
    comprueba('a medio cubo, el precio esta a medio camino del suelo',
        Math.abs(mod - esperado) < 0.001, mod + ' vs ' + esperado);
}

console.log('');
console.log('--- Se recupera con el tiempo, en linea recta ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION, T0);
    const alaHora = Mercado.vendidoReciente('c1', 'Feldespato', T0 + HORA);
    const esperado = Mercado.SATURACION * (1 - HORA / Mercado.RECUPERACION_MS_COMPLETA);
    comprueba('una hora despues queda proporcionalmente menos, no exponencial',
        Math.abs(alaHora - esperado) < 0.01, alaHora + ' vs ' + esperado);
    comprueba('al cabo del tiempo entero de recuperacion, el cubo esta vacio',
        Mercado.modificador('c1', 'Feldespato', T0 + Mercado.RECUPERACION_MS_COMPLETA) === Mercado.MOD_MAXIMO);
    comprueba('y no se pasa de vacio -no sube el precio por encima de lo normal-',
        Mercado.modificador('c1', 'Feldespato', T0 + Mercado.RECUPERACION_MS_COMPLETA * 5) === Mercado.MOD_MAXIMO);
}

console.log('');
console.log('--- Vender el doble tarda el doble en olvidarse ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION * 2, T0);
    comprueba('a la mitad del tiempo de recuperacion normal, sigue a tope',
        Mercado.modificador('c1', 'Feldespato', T0 + Mercado.RECUPERACION_MS_COMPLETA / 2) === Mercado.MOD_MINIMO);
    comprueba('hace falta el doble de tiempo para vaciarlo del todo',
        Mercado.modificador('c1', 'Feldespato', T0 + Mercado.RECUPERACION_MS_COMPLETA * 2 + 1) === Mercado.MOD_MAXIMO);
}

console.log('');
console.log('--- Nada se acumula sin limite ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION * 100, T0);
    comprueba('el cubo tiene tope, no crece sin fin',
        Mercado.vendidoReciente('c1', 'Feldespato', T0) === Mercado.TOPE_ACUMULADO,
        String(Mercado.vendidoReciente('c1', 'Feldespato', T0)));
}

console.log('');
console.log('--- Cada mineral y cada ciudad llevan su propia cuenta ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION, T0);
    comprueba('vender Feldespato no toca el Piroxeno de la misma ciudad',
        Mercado.modificador('c1', 'Piroxeno', T0) === Mercado.MOD_MAXIMO);
    comprueba('ni el Feldespato de otra ciudad',
        Mercado.modificador('c2', 'Feldespato', T0) === Mercado.MOD_MAXIMO);
}

console.log('');
console.log('--- Vender otra vez con el cubo a medio vaciar se SUMA a lo que queda ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION, T0);
    const mediaVida = T0 + Mercado.RECUPERACION_MS_COMPLETA / 2;
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION / 2, mediaVida);
    const esperado = Mercado.SATURACION / 2 + Mercado.SATURACION / 2;
    comprueba('lo que quedaba mas lo nuevo, no lo nuevo solo',
        Math.abs(Mercado.vendidoReciente('c1', 'Feldespato', mediaVida) - esperado) < 0.01,
        Mercado.vendidoReciente('c1', 'Feldespato', mediaVida) + ' vs ' + esperado);
}

console.log('');
console.log('--- Un reinicio a media recuperacion no adelanta ni atrasa nada ---');
{
    Mercado._reinicia();
    Mercado.registraVenta('c1', 'Feldespato', Mercado.SATURACION, T0);
    Mercado.guarda();
    const antesDeRecargar = Mercado.vendidoReciente('c1', 'Feldespato', T0 + HORA);

    Mercado._reinicia();
    Mercado.carga();
    const trasRecargar = Mercado.vendidoReciente('c1', 'Feldespato', T0 + HORA);
    comprueba('el archivo se lee igual que se escribio',
        Math.abs(antesDeRecargar - trasRecargar) < 0.01,
        antesDeRecargar + ' vs ' + trasRecargar);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
