/**
 * ============================================================
 *  MERCADO LOCAL: LA OFERTA BAJA EL PRECIO
 *
 *  Vender mineral en una ciudad no es gratis para el precio de esa
 *  ciudad: cuanto mas se vende de golpe, mas baja lo que paga, y sube
 *  solo, poco a poco, si nadie vuelve a vender. Es la misma idea que ya
 *  usan los eventos del mundo -un numero que sube y baja con el
 *  tiempo, `Eventos.fuerza()`-, pero aqui quien lo mueve es el propio
 *  jugador vendiendo, no un sorteo.
 *
 *  EL MODELO: por cada ciudad y cada mineral se lleva la cuenta de
 *  cuanto se ha vendido "hace poco" -un cubo que se llena con cada venta
 *  y se vacia solo, a ritmo constante. Cuanto mas lleno esta el cubo, mas
 *  barato paga la ciudad ese mineral. Deliberadamente LINEAL y no
 *  exponencial: quien vendio el doble tarda el doble en que se le
 *  olvide, ni mas ni menos, y así el numero se puede explicar en una
 *  frase.
 *
 *  No hace falta un tick propio: el cubo no se vacia con un reloj que
 *  hay que atender, se CALCULA vacio a partir de cuando se lleno por
 *  ultima vez. Un reinicio a media tarde de vender no borra ni adelanta
 *  nada, exactamente por la misma razon que un evento sobrevive a un
 *  reinicio: el efecto es una funcion del tiempo, no una mutacion.
 *
 *  Modulo aparte, como eventos.js: logica pura sobre datos, medible sin
 *  servidor, con su propio archivo en disco para que la oferta vendida
 *  sobreviva a un reinicio.
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');

const DIR = require('./rutas.js').DATA;
const ARCHIVO = path.join(DIR, 'mercado.json');
const TEMPORAL = ARCHIVO + '.tmp';
const VERSION = 1;

// Cuanto hace falta vender de golpe para hundir el precio hasta el
// suelo. Tres o cuatro bodegas llenas del mineral mejor pagado (20
// unidades cada una, ORE_VOLUME de economy.js): notarse tiene que
// notarse, pero no con la primera bodega del dia.
const SATURACION = 150;
// Por encima de esto no se acumula mas: vender diez veces la saturacion
// de golpe no puede dejar el precio hundido diez veces mas tiempo del
// que se tarda en vaciar el cubo entero.
// El suelo: nunca paga menos de la mitad, por mucho que se venda. Un
// suelo mas bajo convertiria "vender mucho" en "vender gratis", que no
// es el castigo que se busca -solo que la MISMA ruta deje de ser
// siempre la mejor si se explota sin parar.
const MOD_MINIMO = 0.5;
const MOD_MAXIMO = 1.0;
// Cuanto tarda un cubo LLENO (a SATURACION) en vaciarse solo. Ocho
// horas: una tarde de mineria intensiva se nota hasta la noche, pero no
// dicta el precio una semana entera. Lineal, asi que medio cubo tarda la
// mitad y dos cubos el doble.
const RECUPERACION_MS_COMPLETA = 8 * 60 * 60 * 1000;

let mercado = null; // Map "ciudadId|mineral" -> { vendido, ultimo }


function clave(ciudadId, ore) {
    return ciudadId + '|' + ore;
}


/** Lo que queda del cubo ahora mismo, tras vaciarse lo que corresponda. */
function _decae(apunte, ahora) {
    if (!apunte) return 0;
    const transcurrido = Math.max(0, ahora - apunte.ultimo);
    return Math.max(0, apunte.vendido - transcurrido * (Ajustes.valor('mercado_saturacion') / (Ajustes.valor('mercado_recuperacion_h') * 3600000)));
}


function carga() {
    mercado = new Map();
    try {
        if (!fs.existsSync(ARCHIVO)) return;
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        if (!bruto || bruto.version !== VERSION || !Array.isArray(bruto.apuntes)) return;
        for (const a of bruto.apuntes) {
            if (!a || typeof a.clave !== 'string') continue;
            const vendido = Number(a.vendido);
            const ultimo = Number(a.ultimo);
            if (!isFinite(vendido) || !isFinite(ultimo) || vendido <= 0) continue;
            mercado.set(a.clave, { vendido, ultimo });
        }
    } catch (e) {
        console.log('[MERCADO] no se pudo leer: ' + e.message);
    }
}


function guarda() {
    if (!mercado) return;
    try {
        if (!fs.existsSync(DIR)) fs.mkdirSync(DIR, { recursive: true });
        const apuntes = [];
        for (const [k, v] of mercado) apuntes.push({ clave: k, vendido: v.vendido, ultimo: v.ultimo });
        fs.writeFileSync(TEMPORAL, JSON.stringify({ version: VERSION, apuntes }, null, 1));
        fs.renameSync(TEMPORAL, ARCHIVO);
    } catch (e) {
        console.log('[MERCADO] no se pudo guardar: ' + e.message);
    }
}


/** Cuanto queda "reciente" de vendido en esa ciudad para ese mineral. */
function vendidoReciente(ciudadId, ore, ahora) {
    if (!mercado) carga();
    return _decae(mercado.get(clave(ciudadId, ore)), ahora);
}


/**
 * Anota una venta: la oferta local sube, y el precio de ese mineral en
 * esa ciudad bajara mientras el cubo no se vacie.
 */
function registraVenta(ciudadId, ore, cantidad, ahora) {
    if (!(cantidad > 0)) return;
    if (!mercado) carga();
    const k = clave(ciudadId, ore);
    const antes = _decae(mercado.get(k), ahora);
    mercado.set(k, { vendido: Math.min(Ajustes.valor('mercado_saturacion') * 4, antes + cantidad), ultimo: ahora });
}


/**
 * El multiplicador de precio por la oferta local reciente, de
 * MOD_MINIMO (cubo lleno o mas) a MOD_MAXIMO (cubo vacio).
 */
function modificador(ciudadId, ore, ahora) {
    const reciente = vendidoReciente(ciudadId, ore, ahora);
    const frac = Math.min(1, reciente / Ajustes.valor('mercado_saturacion'));
    return Math.max(Ajustes.valor('mercado_mod_min'), Math.min(MOD_MAXIMO, 1 - frac * (MOD_MAXIMO - Ajustes.valor('mercado_mod_min'))));
}


/** Vacia el estado en memoria. Solo para los bancos de pruebas. */
function _reinicia() {
    mercado = new Map();
}


module.exports = {
    SATURACION,
    get TOPE_ACUMULADO() { return Ajustes.valor('mercado_saturacion') * 4; },
    MOD_MINIMO,
    MOD_MAXIMO,
    RECUPERACION_MS_COMPLETA,
    carga,
    guarda,
    vendidoReciente,
    registraVenta,
    modificador,
    _reinicia,
};
