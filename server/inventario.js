'use strict';

// ============================================================
//  INVENTARIO PERSONAL
//
//  La mochila del piloto: HUECOS casillas, cada una con un objeto y
//  cuantas unidades (hasta su `apila` del catalogo), mas el arma que lleva
//  en la mano. Vive en la ficha del jugador (`ship.inventario`, en la
//  lista CAMPOS de persistence.js) y solo la toca el servidor: el cliente
//  pide y recibe la mochila entera de vuelta (s_inventario).
//
//  Todo aqui es puro -no manda mensajes ni escribe disco- para poder
//  probarlo sin levantar un servidor.
// ============================================================

const Objetos = require('./objetos.js');
const Ajustes = require('./ajustes');

const HUECOS = 20;


// Lo que lleva todo piloto la primera vez que se mira la mochila: nadie
// deberia entrar desarmado en su primera estacion.
// El rifle de precision (bases del desierto) llego despues: a las mochilas
// guardadas de antes se les da UNA vez (`kitRifle`), con sitio o en cuanto
// lo haya.
const KIT_INICIAL = { arma: 'pistola_ligera', celulas: 36, extras: ['rifle_precision'] };

function nuevo() {
    // `cargador`: las celulas que hay DENTRO del arma de la mano. Se guardan
    // aparte de la mochila: al cambiar de arma vuelven a ella, asi que ni se
    // duplican ni se pierden.
    return { huecos: new Array(Ajustes.valor('mochila_huecos')).fill(null), equipado: { arma: null, cargador: 0 }, kit: false, kitRifle: false };
}


/**
 * Lo que venga de disco o de una partida vieja, puesto en forma: huecos
 * de mas o de menos, objetos que ya no existen en el catalogo, cantidades
 * absurdas. Nunca se confia en lo guardado.
 */
function normaliza(inv) {
    const out = nuevo();
    if (!inv || typeof inv !== 'object') return out;
    const huecos = Array.isArray(inv.huecos) ? inv.huecos : [];
    for (let i = 0; i < Ajustes.valor('mochila_huecos'); i++) {
        const h = huecos[i];
        if (!h || !Objetos.existe(h.id)) continue;
        const n = Math.floor(Number(h.n));
        if (!(n > 0)) continue;
        out.huecos[i] = { id: h.id, n: Math.min(n, Objetos.CATALOGO[h.id].apila) };
    }
    const arma = inv.equipado && inv.equipado.arma;
    if (arma && Objetos.existe(arma) && Objetos.CATALOGO[arma].tipo === 'arma') {
        out.equipado.arma = arma;
        out.equipado.cargador = Math.max(0, Math.min(200, Math.floor(Number(inv.equipado.cargador)) || 0));
    }
    out.kit = inv.kit === true;
    out.kitRifle = inv.kitRifle === true;
    return out;
}


/** El kit de la primera vez. Devuelve si se acaba de dar. */
function daKit(inv) {
    let dado = false;
    if (!inv.kit) {
        inv.kit = true;
        if (!inv.equipado.arma) inv.equipado.arma = KIT_INICIAL.arma;
        else mete(inv, KIT_INICIAL.arma, 1);
        mete(inv, 'celula_energia', KIT_INICIAL.celulas);
        dado = true;
    }
    if (!inv.kitRifle) {
        // Solo si cabe entero: con la mochila llena se intenta la proxima vez.
        if (KIT_INICIAL.extras.every((id) => cabe(inv, id))) {
            for (const id of KIT_INICIAL.extras) mete(inv, id, 1);
            inv.kitRifle = true;
            dado = true;
        }
    }
    return dado;
}


/**
 * Caer a pie: la mochila se vacia en la bolsa del suelo, pero el piloto se
 * queda con `celulas` celulas de energia (un cargador del arma de la mano).
 * Si llevaba menos, se completan: volver a por la bolsa sin poder disparar
 * era volver a caer, y esa segunda vez ya no deja nada que recoger.
 *
 * @returns {Array} lo que va a la bolsa ({id, n}).
 */
function vaciaAlCaer(inv, celulas) {
    const guarda = Math.max(0, Math.floor(celulas) || 0);
    gasta(inv, 'celula_energia', guarda);
    const cosas = inv.huecos.filter(Boolean);
    inv.huecos = new Array(Ajustes.valor('mochila_huecos')).fill(null);
    if (guarda > 0) mete(inv, 'celula_energia', guarda);
    return cosas;
}


/** Cuantas unidades de `id` hay en la mochila. */
function cuenta(inv, id) {
    let n = 0;
    for (const h of inv.huecos) if (h && h.id === id) n += h.n;
    return n;
}


/** Saca hasta `n` unidades de `id` de donde las haya. Devuelve cuantas saco. */
function gasta(inv, id, n) {
    let queda = Math.floor(n);
    for (let i = inv.huecos.length - 1; i >= 0 && queda > 0; i--) {
        const h = inv.huecos[i];
        if (!h || h.id !== id) continue;
        const toma = Math.min(h.n, queda);
        h.n -= toma;
        queda -= toma;
        if (h.n <= 0) inv.huecos[i] = null;
    }
    return Math.floor(n) - queda;
}


/**
 * Mete `n` unidades de `id`. Primero rellena las pilas que ya hay del
 * mismo objeto, luego ocupa huecos libres.
 *
 * @returns {number} lo que NO cupo (0 si entro todo).
 */
function mete(inv, id, n) {
    if (!Objetos.existe(id)) return n;
    const apila = Objetos.CATALOGO[id].apila;
    let queda = Math.floor(n);
    for (const h of inv.huecos) {
        if (queda <= 0) break;
        if (h && h.id === id && h.n < apila) {
            const cabe = Math.min(apila - h.n, queda);
            h.n += cabe;
            queda -= cabe;
        }
    }
    for (let i = 0; i < inv.huecos.length && queda > 0; i++) {
        if (inv.huecos[i]) continue;
        const pon = Math.min(apila, queda);
        inv.huecos[i] = { id: id, n: pon };
        queda -= pon;
    }
    return queda;
}


/** Cuanto de `id` cabria ahora mismo, sin meterlo. */
function cabe(inv, id) {
    if (!Objetos.existe(id)) return 0;
    const apila = Objetos.CATALOGO[id].apila;
    let total = 0;
    for (const h of inv.huecos) {
        if (!h) total += apila;
        else if (h.id === id) total += apila - h.n;
    }
    return total;
}


/**
 * Saca `n` unidades del hueco `i` (todas si n no viene).
 *
 * @returns {{id: string, n: number} | null} lo sacado, o null si no habia.
 */
function saca(inv, i, n) {
    const h = inv.huecos[i];
    if (!h) return null;
    const cuantas = Math.max(1, Math.min(h.n, Math.floor(n === undefined ? h.n : n)));
    h.n -= cuantas;
    if (h.n <= 0) inv.huecos[i] = null;
    return { id: h.id, n: cuantas };
}


/** Mueve (o intercambia) el contenido de dos huecos. Junta pilas iguales. */
function mueve(inv, de, a) {
    if (de === a || de < 0 || a < 0 || de >= Ajustes.valor('mochila_huecos') || a >= Ajustes.valor('mochila_huecos')) return false;
    const x = inv.huecos[de];
    const y = inv.huecos[a];
    if (!x) return false;
    if (y && y.id === x.id) {
        const apila = Objetos.CATALOGO[x.id].apila;
        const pasa = Math.min(apila - y.n, x.n);
        y.n += pasa;
        x.n -= pasa;
        if (x.n <= 0) inv.huecos[de] = null;
        return true;
    }
    inv.huecos[de] = y;
    inv.huecos[a] = x;
    return true;
}


/** Lo que paga el mercado por `n` unidades del hueco `i`. */
function vendeValor(inv, i, n) {
    const h = inv.huecos[i];
    if (!h) return 0;
    const cuantas = Math.max(1, Math.min(h.n, Math.floor(n === undefined ? h.n : n)));
    return Objetos.CATALOGO[h.id].valor * cuantas;
}


module.exports = {
    HUECOS,
    KIT_INICIAL,
    daKit,
    vaciaAlCaer,
    cuenta,
    gasta,
    nuevo,
    normaliza,
    mete,
    cabe,
    saca,
    mueve,
    vendeValor,
};
