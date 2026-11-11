/**
 * LA REFINERIA DE A BORDO: del mineral en bruto de la bodega a cajas.
 *
 * El piloto pulsa "Refinar" (en el panel de la bodega o en la propia
 * maquina) cuando quiera, tambien en vuelo. Cada REFINADO_UNIDADES de un
 * mineral salen del `cargoHold` EN EL ACTO -la bodega de mineral se vacia
 * y se puede seguir minando- y entran en la cola de la maquina. La maquina
 * prensa una caja cada REFINADO_S y la suelta por su compuerta a la
 * bandeja de rodillos (bodegas.json, `carga.refineria`). Si la bandeja esta
 * ocupada, la caja hecha espera dentro: salen de una en una, a medida que
 * el piloto las va recogiendo y estibando a mano.
 *
 * Lo que queda en la cola cuenta ya como peso de la bodega: no se puede
 * refinar mas de lo que despues se podra estibar.
 *
 * LA CAJA SALE AL ROJO: durante ENFRIADO_S no se puede levantar de la
 * bandeja (cogeCaja responde 'caliente').
 *
 * RECALENTAMIENTO, sin castigo: si una caja hecha espera mas de
 * RECALENTAR_S a que se vacie la bandeja, la maquina se recalienta y se
 * para hasta que el piloto la PURGA (c_refineria_purga, el boton rojo de la
 * maquina o la pantalla de carga). La purga dura PURGA_S y no se pierde
 * nada: la cola sigue donde estaba.
 *
 * Modulo puro: muta la nave que le pasan y devuelve que hacer. Crear la
 * caja, difundirla y avisar lo hace juego/cajas.js.
 */

const Cajas = require('./cajas');
const Ajustes = require('./ajustes');
const Bodegas = require('./bodegas');
const Economy = require('./economy');
const Lotes = require('./lotes');

// Segundos por caja. NAVES_REFINADO_S: solo para los bancos, que no esperan.
const REFINADO_S = Number(process.env.NAVES_REFINADO_S) || 12;
// Tope de la cola: con la bodega mas grande y el mineral mas ligero no se
// llega, pero un estado corrupto no puede crecer sin fin.
const COLA_MAX = 40;
// La caja recien salida, al rojo; la espera antes de recalentarse; la purga.
// NAVES_ENFRIADO_S, NAVES_RECALENTAR_S y NAVES_PURGA_S: para los bancos.
const num = (v, def) => (v !== undefined && v !== '' && Number.isFinite(Number(v)) ? Number(v) : def);
const ENFRIADO_S = num(process.env.NAVES_ENFRIADO_S, 8);
const RECALENTAR_S = num(process.env.NAVES_RECALENTAR_S, 60);
const PURGA_S = num(process.env.NAVES_PURGA_S, 4);
const ZONA_SALIDA = 'salida_refineria';

/** La definicion de la refineria de esta nave (bodegas.json), o null. */
function defDe(ship) {
    const c = Bodegas.cargaDe(ship);
    return (c && c.refineria) || null;
}

function estado(ship) {
    const st = ship.refineria;
    if (!st || typeof st !== 'object' || !Array.isArray(st.cola)) {
        ship.refineria = { cola: [], colaAttr: [], t0: 0 };
    } else {
        // Lo que venga del disco, sin fiarse: solo minerales conocidos.
        st.cola = st.cola.filter((m) => Economy.REFINABLES.includes(m)).slice(0, COLA_MAX);
        // De que lote es cada caja de la cola (lotes.js), alineado con `cola`.
        if (!Array.isArray(st.colaAttr) || st.colaAttr.length !== st.cola.length) {
            st.colaAttr = st.cola.map((_, i) => (Array.isArray(st.colaAttr) && st.colaAttr[i]) || null);
        }
        if (!Number.isFinite(st.t0)) st.t0 = 0;
        st.recalentada = !!st.recalentada;
        for (const k of ['esperaDesde', 'purgaHasta', 'calienteHasta']) {
            if (!Number.isFinite(st[k])) st[k] = 0;
        }
    }
    return ship.refineria;
}

function kgDe(mineral) {
    const p = Cajas.producto(Cajas.productoRefinado(mineral));
    return (p && p.kg) || 100;
}

/** ¿La caja esta en la bandeja de salida? */
function enBandeja(caja) {
    return !!(caja && caja.ubicacion && caja.ubicacion.tipo === 'bodega' && caja.ubicacion.zona === ZONA_SALIDA);
}

/**
 * Mete en la cola todo el mineral que se pueda refinar. Devuelve
 * {ok, hechas, motivo, sinPeso}: `sinPeso` si quedo mineral por falta de
 * peso en la bodega.
 */
function refina(ship, ahora = Date.now()) {
    if (!defDe(ship)) return { ok: false, motivo: 'sin_refineria' };
    if (!ship.cargoHold) ship.cargoHold = {};
    const st = estado(ship);
    const n = Ajustes.valor('refinado_unidades');
    let kg = Cajas.enBodega(ship.token).reduce((t, c) => t + (c.kg || 0), 0);
    for (const m of st.cola) kg += kgDe(m);
    const tope = Bodegas.pesoMax(ship);
    const estabaParada = st.cola.length === 0;
    let hechas = 0;
    let sinPeso = false;
    let llena = false;
    for (const ore of Economy.REFINABLES) {
        while (Math.floor(ship.cargoHold[ore] || 0) >= n) {
            if (st.cola.length >= COLA_MAX) { llena = true; break; }
            const k = kgDe(ore);
            if (kg + k > tope + 1e-6) { sinPeso = true; break; }
            // A la maquina van los MEJORES lotes: refinar es para lo que vale.
            const partes = Lotes.sacaDeNave(ship, ore, n, 'mejor');
            const principal = partes.slice().sort((a, b) => b.n - a.n)[0];
            st.cola.push(ore);
            st.colaAttr.push({ attr: Lotes.mezcla(partes), lote: principal ? principal.id : Lotes.COMUN });
            kg += k;
            hechas++;
        }
    }
    if (!hechas) {
        return { ok: false, motivo: sinPeso ? 'bodega_sin_peso' : (llena ? 'refineria_llena' : 'nada_que_refinar') };
    }
    if (estabaParada) st.t0 = ahora;
    return { ok: true, hechas, sinPeso, arranca: estabaParada };
}

/**
 * Un paso de la maquina. `bandejaLibre`: si no hay ninguna caja en la
 * bandeja. Devuelve el mineral de la caja que sale ahora, o ''. Si la caja
 * hecha lleva demasiado esperando, la maquina se recalienta (`recalentada`).
 */
function tick(ship, bandejaLibre, ahora = Date.now()) {
    const st = ship.refineria;
    if (!st || !Array.isArray(st.cola) || !st.cola.length) return '';
    if (st.recalentada || ahora < (st.purgaHasta || 0)) return '';
    if (ahora - (st.t0 || 0) < Ajustes.valor('refineria_s') * 1000) return '';
    if (!bandejaLibre) {
        if (!st.esperaDesde) st.esperaDesde = ahora;
        else if (ahora - st.esperaDesde >= Ajustes.valor('refineria_recalentar_s') * 1000) st.recalentada = true;
        return '';
    }
    const m = st.cola.shift();
    // Lo que sale lleva la calidad de su lote. Quien crea la caja lo lee de
    // `ultimaAttr` (tickRefineria, juego/cajas.js).
    st.ultimaAttr = Array.isArray(st.colaAttr) ? (st.colaAttr.shift() || null) : null;
    st.t0 = ahora;
    st.esperaDesde = 0;
    st.calienteHasta = ahora + Ajustes.valor('refineria_enfriado_s') * 1000;
    return m;
}

/** Segundos que le quedan a la caja de la bandeja para poder cogerse. */
function calienteRestante(ship, ahora = Date.now()) {
    const st = ship.refineria;
    return st ? Math.max(0, ((st.calienteHasta || 0) - ahora) / 1000) : 0;
}

/** El boton de purga: solo si esta recalentada. La cola no se toca. */
function purga(ship, ahora = Date.now()) {
    if (!defDe(ship)) return { ok: false, motivo: 'sin_refineria' };
    const st = estado(ship);
    if (!st.recalentada) return { ok: false, motivo: 'no_hace_falta_purgar' };
    st.recalentada = false;
    st.esperaDesde = 0;
    st.purgaHasta = ahora + Ajustes.valor('refineria_purga_s') * 1000;
    // Lo que estaba hecho sigue hecho: sale en cuanto acabe la purga.
    return { ok: true };
}

/** Lo que ve el cliente: cuantas en cola, de que, y cuanto falta para la siguiente. */
function paraCliente(ship, bandejaOcupada, ahora = Date.now()) {
    const st = ship.refineria;
    const cola = st && Array.isArray(st.cola) ? st.cola : [];
    const porMineral = {};
    for (const m of cola) porMineral[m] = (porMineral[m] || 0) + 1;
    const restante = cola.length ? Math.max(0, Ajustes.valor('refineria_s') - (ahora - (st.t0 || 0)) / 1000) : 0;
    return {
        cola: cola.length,
        porMineral,
        restante: Math.round(restante * 10) / 10,
        total: Ajustes.valor('refineria_s'),
        // La caja ya esta hecha pero no puede salir: la bandeja esta ocupada.
        esperando: cola.length > 0 && restante <= 0 && !!bandejaOcupada,
        bandeja: !!bandejaOcupada,
        unidades: Ajustes.valor('refinado_unidades'),
        // Recalentamiento: cuanto lleva esperando la caja hecha (sobre
        // `recalentarS`), si se ha parado y cuanto le queda a la purga.
        recalentada: !!(st && st.recalentada),
        esperaS: st && st.esperaDesde && cola.length ? Math.round((ahora - st.esperaDesde) / 100) / 10 : 0,
        recalentarS: Ajustes.valor('refineria_recalentar_s'),
        purgaS: st ? Math.round(Math.max(0, ((st.purgaHasta || 0) - ahora) / 1000) * 10) / 10 : 0,
        // La caja de la bandeja, al rojo: segundos hasta poder cogerla.
        caliente: bandejaOcupada ? Math.round(calienteRestante(ship, ahora) * 10) / 10 : 0,
        enfriadoS: Ajustes.valor('refineria_enfriado_s'),
    };
}

module.exports = {
    REFINADO_S, COLA_MAX, ZONA_SALIDA, ENFRIADO_S, RECALENTAR_S, PURGA_S,
    defDe, estado, kgDe, enBandeja, refina, tick, calienteRestante, purga, paraCliente,
};
