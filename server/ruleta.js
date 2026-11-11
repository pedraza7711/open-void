'use strict';

// ============================================================
//  LA RULETA (europea, un solo cero): las reglas
//
//  Puro: que apuestas valen, cuanto pagan y que se cobra con un numero.
//  La mesa (fases, apuestas de cada uno, pagos) va en ruleta_juego.js; lo
//  que se ve, en client/scripts/RuletaMesa.gd.
//
//  EL PAÑO (como en una mesa de verdad): los numeros del 1 al 36 en doce
//  calles de tres (1-2-3, 4-5-6 ... 34-35-36) y el cero arriba de las tres.
//
//  APUESTAS SENCILLAS ("dentro"), sobre los numeros:
//    pleno         1 numero                         paga 35 a 1
//    caballo       2 contiguos (tambien 0-1, 0-2, 0-3)        17 a 1
//    transversal   una calle de 3 (y los trios 0-1-2, 0-2-3)  11 a 1
//    cuadro        4 que hacen esquina                         8 a 1
//    cuatro        los primeros cuatro: 0-1-2-3                8 a 1
//    seisena       dos calles seguidas (6)                     5 a 1
//  FUERA:
//    docena        1-12, 13-24, 25-36                          2 a 1
//    columna       1-4-7…34, 2-5-8…35, 3-6-9…36               2 a 1
//    suertes       rojo/negro, par/impar, falta (1-18) /
//                  pasa (19-36)                                1 a 1
//  LA PARTAGE: si sale el cero, las suertes sencillas no se pierden enteras,
//  se devuelve la mitad.
//
//  ANUNCIADAS (de la ruleta francesa, por sectores del cilindro), que se
//  reparten en sencillas con una ficha de la cantidad que se diga:
//    vecinos del cero  9 fichas (0-2-3 x2, 4/7, 12/15, 18/21, 19/22, 32/35,
//                      25/26/28/29 x2)
//    tercio            6 fichas (5/8, 10/11, 13/16, 23/24, 27/30, 33/36)
//    huerfanos         5 fichas (1, 6/9, 14/17, 17/20, 31/34)
//    juego del cero    4 fichas (0/3, 12/15, 26, 32/35)
//    vecinos de N      5 plenos: N y dos a cada lado en el cilindro
// ============================================================

const CILINDRO = [0, 32, 15, 19, 4, 21, 2, 25, 17, 34, 6, 27, 13, 36, 11, 30, 8, 23, 10, 5, 24, 16, 33, 1, 20, 14,
    31, 9, 22, 18, 29, 7, 28, 12, 35, 3, 26];
const ROJOS = new Set([1, 3, 5, 7, 9, 12, 14, 16, 18, 19, 21, 23, 25, 27, 30, 32, 34, 36]);

const PAGO = { pleno: 35, caballo: 17, transversal: 11, cuadro: 8, cuatro: 8, seisena: 5, docena: 2, columna: 2,
    rojo: 1, negro: 1, par: 1, impar: 1, falta: 1, pasa: 1 };
const SUERTES = ['rojo', 'negro', 'par', 'impar', 'falta', 'pasa'];
const DENTRO = ['pleno', 'caballo', 'transversal', 'cuadro', 'cuatro', 'seisena'];

const ANUNCIADAS = {
    vecinos: [['transversal', [0, 2, 3]], ['transversal', [0, 2, 3]], ['caballo', [4, 7]], ['caballo', [12, 15]],
        ['caballo', [18, 21]], ['caballo', [19, 22]], ['caballo', [32, 35]], ['cuadro', [25, 26, 28, 29]],
        ['cuadro', [25, 26, 28, 29]]],
    tercio: [['caballo', [5, 8]], ['caballo', [10, 11]], ['caballo', [13, 16]], ['caballo', [23, 24]], ['caballo', [27, 30]],
        ['caballo', [33, 36]]],
    huerfanos: [['pleno', [1]], ['caballo', [6, 9]], ['caballo', [14, 17]], ['caballo', [17, 20]], ['caballo', [31, 34]]],
    juego_cero: [['caballo', [0, 3]], ['caballo', [12, 15]], ['pleno', [26]], ['caballo', [32, 35]]],
};

const color = (n) => (n === 0 ? 'verde' : ROJOS.has(n) ? 'rojo' : 'negro');
// En el paño: calle (0..11) y columna (0..2) de un numero.
const calle = (n) => Math.floor((n - 1) / 3);
const columnaDe = (n) => (n - 1) % 3;
const esNumero = (n) => Number.isInteger(n) && n >= 0 && n <= 36;

/**
 * Normaliza y comprueba una apuesta sencilla: {tipo, numeros} -> {tipo, numeros (ordenados), clave} o null.
 * Las de fuera llevan en `numeros` los que cubren (se calculan aqui; lo que mande el cliente da igual).
 */
function valida(tipo, numeros) {
    tipo = String(tipo || '');
    let ns = Array.isArray(numeros) ? numeros.map(Number) : [];
    if (!PAGO[tipo]) return null;
    if (DENTRO.includes(tipo)) {
        if (!ns.every(esNumero) || new Set(ns).size !== ns.length) return null;
        ns.sort((a, b) => a - b);
    }
    const ok = (() => {
        switch (tipo) {
            case 'pleno': return ns.length === 1;
            case 'caballo': {
                if (ns.length !== 2) return false;
                const [a, b] = ns;
                if (a === 0) return b >= 1 && b <= 3;
                if (b - a === 1) return calle(a) === calle(b);                 // misma calle, columnas seguidas
                return b - a === 3;                                            // misma columna, calles seguidas
            }
            case 'transversal': {
                if (ns.length !== 3) return false;
                if (ns[0] === 0) return (ns[1] === 1 && ns[2] === 2) || (ns[1] === 2 && ns[2] === 3);
                return columnaDe(ns[0]) === 0 && ns[1] === ns[0] + 1 && ns[2] === ns[0] + 2;
            }
            case 'cuadro': {
                if (ns.length !== 4 || ns[0] === 0) return false;
                const a = ns[0];
                return columnaDe(a) < 2 && ns[1] === a + 1 && ns[2] === a + 3 && ns[3] === a + 4;
            }
            case 'cuatro': ns = [0, 1, 2, 3]; return true;
            case 'seisena': {
                if (ns.length !== 6) return false;
                const a = ns[0];
                return a >= 1 && columnaDe(a) === 0 && a <= 31 && ns.every((n, i) => n === a + i);
            }
            case 'docena': {
                const d = Number(numeros && numeros.docena !== undefined ? numeros.docena : ns[0]);
                if (![1, 2, 3].includes(d)) return false;
                ns = Array.from({ length: 12 }, (_, i) => (d - 1) * 12 + 1 + i);
                return true;
            }
            case 'columna': {
                const c = Number(numeros && numeros.columna !== undefined ? numeros.columna : ns[0]);
                if (![1, 2, 3].includes(c)) return false;
                ns = Array.from({ length: 12 }, (_, i) => c + i * 3);
                return true;
            }
            case 'rojo': ns = [...ROJOS].sort((a, b) => a - b); return true;
            case 'negro': ns = range36().filter((n) => !ROJOS.has(n)); return true;
            case 'par': ns = range36().filter((n) => n % 2 === 0); return true;
            case 'impar': ns = range36().filter((n) => n % 2 === 1); return true;
            case 'falta': ns = range36().filter((n) => n <= 18); return true;
            case 'pasa': ns = range36().filter((n) => n >= 19); return true;
            default: return false;
        }
    })();
    if (!ok) return null;
    const clave = ['docena', 'columna'].includes(tipo) ? tipo + ':' + ns[0] : SUERTES.includes(tipo) ? tipo : tipo + ':' + ns.join('-');
    return { tipo, numeros: ns, clave };
}

function range36() {
    return Array.from({ length: 36 }, (_, i) => i + 1);
}

/** Una anunciada en sencillas (cada una con `ficha`), o null. */
function anunciada(nombre, ficha, n = null) {
    nombre = String(nombre || '');
    if (nombre === 'vecinos_de') {
        if (!esNumero(Number(n))) return null;
        const i = CILINDRO.indexOf(Number(n));
        return [-2, -1, 0, 1, 2].map((d) => valida('pleno', [CILINDRO[(i + d + 37) % 37]])).map((a) => Object.assign(a, { cantidad: ficha }));
    }
    const lista = ANUNCIADAS[nombre];
    if (!lista) return null;
    return lista.map(([t, ns]) => Object.assign(valida(t, ns), { cantidad: ficha }));
}

/**
 * Lo que devuelve una apuesta al salir `numero`: la cantidad mas lo ganado si acierta, la mitad en
 * una suerte sencilla con el cero (la partage), 0 si pierde.
 */
function devuelve(apuesta, numero) {
    const c = apuesta.cantidad;
    if (apuesta.numeros.includes(numero)) return c * (PAGO[apuesta.tipo] + 1);
    if (numero === 0 && SUERTES.includes(apuesta.tipo)) return Math.floor(c / 2);
    return 0;
}

/** Cuantas fichas se ponen en la mesa con una anunciada (para el tope). */
function fichasDe(nombre) {
    return nombre === 'vecinos_de' ? 5 : (ANUNCIADAS[nombre] || []).length;
}

module.exports = { CILINDRO, ROJOS, PAGO, SUERTES, DENTRO, ANUNCIADAS, color, valida, anunciada, devuelve, fichasDe };
