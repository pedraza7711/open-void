/**
 * ============================================================
 *  INDUSTRIA: el gremio, el mercado de ciudad y el andamiaje
 *
 *  Lo que une el taller de cada piloto (taller.js) con los demas:
 *
 *  EL GREMIO DE FORJADORES. Cada ciudad publica encargos de fabricacion
 *  segun su papel: la refineria pide componentes, el astillero piezas, el
 *  puerto consumibles de nave, la gasera celdas de energia. "5 Bobinas
 *  conductoras, calidad 0,45 o mas, en 3 dias". Paga segun la calidad
 *  entregada, y si se supera lo pedido en 0,20 (o es el primer encargo del
 *  piloto) regala un plano que no se vende en ninguna tienda.
 *
 *  EL MERCADO DE CIUDAD. Un piloto deja una pieza o un componente a la
 *  venta en una ciudad, al precio que quiera, y otro lo compra alli. El
 *  dinero le llega al vendedor aunque este desconectado. A los 7 dias, lo
 *  que no se vendio vuelve al taller de su dueño.
 *
 *  EL ANDAMIAJE. Con un solo piloto todo funciona: la ciudad compra de todo
 *  y vende los modulos de catalogo. Pero cuantos mas fabricantes ACTIVOS
 *  ESTA SEMANA hay de una familia (laser, motor...) en un sistema, mas cara
 *  y peor es la tienda: el precio de catalogo sube un 15 % por fabricante
 *  (hasta x1,6) y con tres o mas el astillero deja de venderlo y manda a
 *  encargarselo a un piloto. El NPC sigue comprando piezas de jugador al
 *  40 % de su valor: quien fabrica solo siempre tiene salida.
 *
 *  Se guarda en data/industria.json. Funciones puras sobre datos mas
 *  carga/guarda: se prueba con node (tests/industria.js).
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { DATA } = require('./rutas');
const Taller = require('./taller');

const ARCHIVO = () => path.join(DATA, 'industria.json');
const DIA = 86400000;
const SEMANA = 7 * DIA;

const ANDAMIAJE_POR_FABRICANTE = 0.15;
const ANDAMIAJE_TOPE = 1.6;
const ANDAMIAJE_RETIRA = 3;
const NPC_COMPRA = 0.4;

const GREMIO_POR_CIUDAD = 3;
const GREMIO_PLAZO = 3 * DIA;
const GREMIO_URGENTE = 1.5;
const MERCADO_VIDA = SEMANA;
const MERCADO_POR_PILOTO = 10;

// Que pide cada gremio. Los consumibles de mochila no: pierden la calidad al
// entrar en ella.
const PIDE = {
    refineria: ['comp_placa', 'comp_bobina', 'comp_filtro'],
    astillero: ['pz_laser', 'pz_motor', 'pz_blindaje', 'pz_escudo', 'pz_deposito', 'pz_casco_presion', 'comp_placa'],
    puerto: ['comp_inyector', 'comp_celda', 'pz_deposito', 'comp_filtro'],
    avanzada: ['comp_placa', 'comp_bobina', 'comp_inyector', 'pz_blindaje'],
    gasera: ['comp_celda', 'comp_inyector', 'pz_casco_presion'],
};
const NOMBRE_GREMIO = {
    refineria: 'Gremio de Forjadores · Refinería',
    astillero: 'Gremio de Forjadores · Astillero',
    puerto: 'Gremio de Forjadores · Puerto',
    avanzada: 'Gremio de Forjadores · Avanzada',
    gasera: 'Gremio de Forjadores · Gasera',
};

let estado = null;
let sucio = false;

function _vacio() {
    return { version: 1, seq: 1000, actividad: {}, gremio: {}, mercado: [], hitos: {} };
}

function carga() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        estado = Object.assign(_vacio(), d && typeof d === 'object' ? d : {});
        if (!Array.isArray(estado.mercado)) estado.mercado = [];
    } catch (e) {
        estado = _vacio();
    }
    sucio = false;
    return estado;
}

function _e() {
    if (!estado) carga();
    return estado;
}

function guarda(forzar = false) {
    if (!sucio && !forzar) return;
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(_e()));
        fs.renameSync(tmp, ARCHIVO());
        sucio = false;
    } catch (err) {
        console.error('[INDUSTRIA] no se pudo guardar:', err.message);
    }
}

function marca() { sucio = true; }

function _id(pre) {
    const e = _e();
    e.seq += 1 + (e.seq % 5);
    marca();
    return pre + e.seq.toString(36).toUpperCase();
}


// --- Actividad de fabricantes y andamiaje ---

/** Apunta que `token` fabrico algo de esa familia en ese sistema. */
function anotaFabricacion(token, nombre, sistema, familia, ahora = Date.now()) {
    if (!token || !familia || sistema === undefined || sistema === null) return;
    const e = _e();
    const a = e.actividad[token] || (e.actividad[token] = { nombre: '', sistemas: {} });
    a.nombre = String(nombre || a.nombre || '').slice(0, 32);
    const s = a.sistemas[sistema] || (a.sistemas[sistema] = {});
    s[familia] = ahora;
    marca();
}

/** Fabricantes activos esta semana de esa familia en ese sistema (sin contar a `excepto`). */
function fabricantes(sistema, familia, excepto = '', ahora = Date.now()) {
    let n = 0;
    for (const [tok, a] of Object.entries(_e().actividad)) {
        if (tok === excepto) continue;
        const t = a.sistemas && a.sistemas[sistema] && a.sistemas[sistema][familia];
        if (t && ahora - t <= SEMANA) n++;
    }
    return n;
}

/** {factor, retirado, fabricantes} de la tienda de ese modulo en ese sistema. */
function andamiaje(sistema, modulo, excepto = '', ahora = Date.now()) {
    if (!Taller.FAMILIAS.includes(modulo)) return { factor: 1, retirado: false, fabricantes: 0 };
    const f = fabricantes(sistema, modulo, excepto, ahora);
    return {
        factor: Math.min(Ajustes.valor('andamiaje_tope'), 1 + Ajustes.valor('andamiaje_por_fabricante') * f),
        retirado: f >= Ajustes.valor('andamiaje_retira'),
        fabricantes: f,
    };
}

/** El NPC compra una pieza o componente de jugador: lo que paga. */
function precioNPC(item) {
    return Math.max(1, Math.round(Taller.valorDe(item) * Ajustes.valor('npc_compra')));
}


// --- Gremio ---

function _contrato(ciudad, sistema, ahora, azar) {
    const role = ciudad.role || 'puerto';
    const lista = PIDE[role] || PIDE.puerto;
    const plano = lista[Math.floor(azar() * lista.length) % lista.length];
    const p = Taller.plano(plano);
    const n = p.capa === 'pieza' ? 1 + Math.floor(azar() * 2) : 3 + Math.floor(azar() * 6);
    const calidadMin = Math.round((0.30 + azar() * 0.40) * 20) / 20;
    const urgente = azar() < 0.2;
    return {
        id: _id('G'),
        ciudadId: ciudad.id, ciudadNombre: ciudad.name || ciudad.id, sistema, role,
        gremio: NOMBRE_GREMIO[role] || 'Gremio de Forjadores',
        plano, nombre: p.nombre, capa: p.capa, n, calidadMin, urgente,
        base: p.valor,
        creado: ahora, expira: ahora + (Ajustes.valor('gremio_plazo_dias') * 86400000),
    };
}

/** Pago de un encargo con esa calidad media entregada. */
function pagoGremio(c, calidad) {
    return Math.round(c.base * c.n * Math.pow(0.6 + calidad, 2) * (c.urgente ? Ajustes.valor('gremio_urgente') : 1));
}

/** El tablon del gremio de esa ciudad: caduca lo viejo y rellena. */
function tablon(ciudad, sistema, ahora = Date.now(), azar = Math.random) {
    const e = _e();
    let l = (e.gremio[ciudad.id] || []).filter((c) => c.expira > ahora);
    while (l.length < Ajustes.valor('gremio_por_ciudad')) l.push(_contrato(ciudad, sistema, ahora, azar));
    if (JSON.stringify(l) !== JSON.stringify(e.gremio[ciudad.id] || [])) marca();
    e.gremio[ciudad.id] = l;
    return l.map((c) => Object.assign({}, c, {
        pagoMin: pagoGremio(c, c.calidadMin),
        pagoBueno: pagoGremio(c, Math.min(1, c.calidadMin + 0.2)),
        quedaH: Math.max(0, Math.round((c.expira - ahora) / 3600000)),
    }));
}

/**
 * Entrega un encargo del gremio con lo que hay en el taller del piloto.
 * `ids`: los items a entregar (si no, los que cumplen, de peor a mejor:
 * lo mejor se lo queda el piloto). Devuelve {ok, pago, calidad, plano?}.
 */
function entregaGremio(ship, ciudad, contratoId, ids, ahora = Date.now(), azar = Math.random) {
    const e = _e();
    const l = e.gremio[ciudad.id] || [];
    const c = l.find((x) => x.id === contratoId);
    if (!c || c.expira <= ahora) return { ok: false, motivo: 'encargo_caducado' };
    const t = Taller.asegura(ship);
    let validos = t.inv.filter((x) => x.plano === c.plano && x.calidad >= c.calidadMin - 1e-9
        && !(x.tipo === 'pieza' && !(x.aguante > 0)));
    if (Array.isArray(ids) && ids.length) {
        const set = new Set(ids);
        validos = validos.filter((x) => set.has(x.id));
    } else {
        validos.sort((a, b) => a.calidad - b.calidad);
    }
    if (validos.length < c.n) return { ok: false, motivo: 'no_tienes_suficientes', tienes: validos.length, faltan: c.n };
    const entregados = validos.slice(0, c.n);
    const calidad = entregados.reduce((s, x) => s + x.calidad, 0) / c.n;
    for (const x of entregados) Taller.quitaItem(ship, x.id);
    const pago = pagoGremio(c, calidad);
    ship.credits = (ship.credits || 0) + pago;
    Taller.anotaVenta(ship, entregados[0], c.n);
    t.gremioHechos = (t.gremioHechos || 0) + 1;
    let plano = '';
    if (calidad >= c.calidadMin + 0.2 - 1e-9 || t.gremioHechos === 1) {
        plano = Taller.planoNuevoPara(ship, azar);
        if (plano) Taller.aprende(ship, plano);
    }
    e.gremio[ciudad.id] = l.filter((x) => x.id !== contratoId);
    marca();
    return { ok: true, pago, calidad: Math.round(calidad * 1000) / 1000, plano, planoNombre: plano ? Taller.plano(plano).nombre : '',
        contrato: c, credits: Math.floor(ship.credits) };
}


// --- Mercado de ciudad ---

function _caduca(ahora) {
    for (const o of _e().mercado) {
        if (!o.caducado && ahora - o.t > MERCADO_VIDA) { o.caducado = true; marca(); }
    }
}

/** Lo que se vende en ese sistema (las de otras ciudades, solo para mirar). */
function mercado(sistema, ahora = Date.now()) {
    _caduca(ahora);
    return _e().mercado.filter((o) => o.sistema === sistema && !o.caducado).map((o) => ({
        id: o.id, ciudadId: o.ciudadId, ciudadNombre: o.ciudadNombre, vendedor: o.nombre, precio: o.precio,
        item: Taller.itemParaCliente(o.item), t: o.t,
        quedaH: Math.max(0, Math.round((o.t + MERCADO_VIDA - ahora) / 3600000)),
    }));
}

function misOfertas(token, ahora = Date.now()) {
    _caduca(ahora);
    return _e().mercado.filter((o) => o.token === token).map((o) => ({
        id: o.id, ciudadNombre: o.ciudadNombre, precio: o.precio, caducado: !!o.caducado,
        item: Taller.itemParaCliente(o.item),
    }));
}

function poneEnVenta(ship, ciudad, sistema, itemId, precio, ahora = Date.now()) {
    const p = Math.floor(Number(precio));
    if (!Number.isFinite(p) || p < 1 || p > 10000000) return { ok: false, motivo: 'precio_invalido' };
    if (_e().mercado.filter((o) => o.token === ship.token).length >= Ajustes.valor('mercado_por_piloto')) return { ok: false, motivo: 'demasiadas_ofertas' };
    const item = Taller.quitaItem(ship, itemId);
    if (!item) return { ok: false, motivo: 'no_tienes_ese_objeto' };
    const o = { id: _id('M'), ciudadId: ciudad.id, ciudadNombre: ciudad.name || ciudad.id, sistema,
        token: ship.token, nombre: ship.name || '', item, precio: p, t: ahora };
    _e().mercado.push(o);
    marca();
    return { ok: true, oferta: o };
}

/**
 * Compra una oferta. Solo en su ciudad. Devuelve {ok, oferta} y quien
 * llama paga al vendedor (puede estar desconectado: Comercio.abona).
 */
function compra(ship, ciudad, ofertaId, ahora = Date.now()) {
    _caduca(ahora);
    const e = _e();
    const o = e.mercado.find((x) => x.id === ofertaId && !x.caducado);
    if (!o) return { ok: false, motivo: 'ya_no_esta' };
    if (o.ciudadId !== ciudad.id) return { ok: false, motivo: 'en_otra_ciudad', ciudad: o.ciudadNombre };
    if (o.token === ship.token) return { ok: false, motivo: 'es_tuya' };
    if ((ship.credits || 0) < o.precio) return { ok: false, motivo: 'sin_creditos' };
    if (!Taller.meteItem(ship, o.item)) return { ok: false, motivo: 'taller_lleno' };
    ship.credits -= o.precio;
    e.mercado = e.mercado.filter((x) => x.id !== o.id);
    marca();
    return { ok: true, oferta: o };
}

/** El dueño retira su oferta (o recoge una caducada). */
function retira(ship, ofertaId) {
    const e = _e();
    const o = e.mercado.find((x) => x.id === ofertaId && x.token === ship.token);
    if (!o) return { ok: false, motivo: 'ya_no_esta' };
    if (!Taller.meteItem(ship, o.item)) return { ok: false, motivo: 'taller_lleno' };
    e.mercado = e.mercado.filter((x) => x.id !== o.id);
    marca();
    return { ok: true, oferta: o };
}

/** Devuelve al taller todo lo caducado de ese piloto (al entrar o al mirar). */
function recogeCaducadas(ship, ahora = Date.now()) {
    _caduca(ahora);
    const e = _e();
    const vuelven = [];
    for (const o of e.mercado.filter((x) => x.token === ship.token && x.caducado)) {
        if (!Taller.meteItem(ship, o.item)) break;
        vuelven.push(o);
        e.mercado = e.mercado.filter((x) => x.id !== o.id);
        marca();
    }
    return vuelven;
}


// --- Hitos del servidor (los anuncia la radio una sola vez) ---

/** true si es la primera vez que pasa ese hito. */
function hito(clave, datos, ahora = Date.now()) {
    const e = _e();
    if (e.hitos[clave]) return false;
    e.hitos[clave] = Object.assign({ t: ahora }, datos || {});
    marca();
    return true;
}

let _intervalo = null;
function arranca() {
    _e();
    if (_intervalo) return;
    _intervalo = setInterval(() => guarda(), 5000);
    if (_intervalo.unref) _intervalo.unref();
    process.on('exit', () => guarda());
}

function _reinicia() {
    estado = _vacio();
    sucio = false;
}


module.exports = {
    ANDAMIAJE_POR_FABRICANTE, ANDAMIAJE_TOPE, ANDAMIAJE_RETIRA, NPC_COMPRA, GREMIO_PLAZO, MERCADO_VIDA, PIDE,
    carga, guarda, arranca, marca,
    anotaFabricacion, fabricantes, andamiaje, precioNPC,
    tablon, pagoGremio, entregaGremio,
    mercado, misOfertas, poneEnVenta, compra, retira, recogeCaducadas,
    hito,
    _reinicia,
};
