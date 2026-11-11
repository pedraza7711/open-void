/**
 * ============================================================
 *  COMERCIO ENTRE PILOTOS
 *
 *  Tres maneras de que algo pase de las manos de un piloto a las de otro.
 *
 *  INTERCAMBIO DIRECTO (c_trade_*). Uno propone -desde la ficha, el objetivo
 *  fijado o /comerciar Nombre- y el otro acepta. Se abre una mesa con dos
 *  columnas: cada uno pone creditos, objetos de la mochila, mineral de la
 *  bodega y cajas fisicas (las suyas, sin contrato). Cada cambio de oferta
 *  sube la VERSION y quita el "Listo" de los dos: nadie confirma algo que no
 *  ha visto. Con los dos listos llega la confirmacion final, que tiene que
 *  traer la version que el piloto esta viendo; con las dos confirmaciones se
 *  ejecuta.
 *
 *  Lo ofrecido queda BLOQUEADO: las cajas no se pueden levantar mientras
 *  estan en la mesa (juego/cajas.js, cogeCaja) y, si algo de lo ofrecido
 *  deja de estar (se vende, se gasta, se pierde), la mesa lo nota en el
 *  siguiente repaso y quita los "Listo". Al ejecutar se vuelve a comprobar
 *  TODO desde cero -lo que hay en cada cartera, que lo de cada uno cabe en la
 *  mochila, la bodega de mineral y la bodega de cajas del otro, que siguen
 *  cerca- y se hace de una vez: primero las cajas (con vuelta atras si una
 *  fallara), despues creditos, objetos y mineral en memoria, y las dos fichas
 *  en una sola escritura de players.json. Node no corta una funcion a la
 *  mitad: o pasa todo o no pasa nada. Desconectarse, saltar de sistema o
 *  morir cierran la mesa sin mover nada. Cada intercambio queda en
 *  data/comercio.jsonl y en el historial de cada caja.
 *
 *  Solo a menos de CERCA_M metros (de la nave o del piloto a pie), o
 *  posados los dos en la misma ciudad.
 *
 *  TRASPASO DE CAJAS. A pie, con una caja en brazos, se le puede dar a otro
 *  piloto que este al lado y con las manos libres (c_caja_da: el otro acepta
 *  o no). Y el dueño de una nave puede dar PERMISO a otro para que le deje
 *  cajas en la bodega (c_bodega_permiso); con permiso, c_caja_a_bodega_ajena
 *  la estiba en el mejor hueco de esa bodega. La caja cambia de dueño.
 *
 *  ENCARGOS DE TRANSPORTE. Un piloto publica en el tablon del puesto un
 *  contrato con sus cajas (contratos.js, "encargos de pilotos"); el pago
 *  queda en garantia. Aqui va el pegamento: llevar las cajas al muelle,
 *  abonar la garantia al que toque aunque no este conectado, y avisar.
 *
 *  `Mesa` y las funciones de oferta son logica pura (tests/comercio.js); lo
 *  de abajo es el pegamento con los sockets (tests/comercio_en_juego.js).
 * ============================================================
 */
const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Objetos = require('./objetos.js');
const Inventario = require('./inventario.js');
const Economy = require('./economy.js');
const Lotes = require('./lotes.js');
const Cajas = require('./cajas.js');

const CERCA_M = 50;
const PROPUESTA_MS = 60 * 1000;
const MESA_MAX_MS = 15 * 60 * 1000;      // una mesa abierta y olvidada se cierra sola
const OBJETOS_MAX = 20;
const CAJAS_MAX = 12;
const MINERALES_MAX = 20;
const CREDITOS_MAX = 1e9;
const DAR_CAJA_M = 5;                   // a pie, de mano a mano
const DAR_CAJA_MS = 30 * 1000;


// ------------------------------------------------------------ ofertas (puro)

function ofertaVacia() {
    return { creditos: 0, objetos: [], mineral: {}, cajas: [] };
}

/**
 * Lo que manda el cliente, puesto en forma. Un numero negativo, NaN,
 * fraccionario o absurdo, un objeto que no existe o una caja repetida no se
 * "arreglan": la oferta entera se rechaza. Quien manda eso esta haciendo
 * trampa o tiene un fallo, y en ningun caso debe entrar en la mesa.
 */
function normalizaOferta(bruta) {
    if (!bruta || typeof bruta !== 'object') return { ok: false, motivo: 'oferta_invalida' };
    const entero = (v) => typeof v === 'number' && Number.isInteger(v) && v >= 0;
    const creditos = bruta.creditos === undefined ? 0 : bruta.creditos;
    if (!entero(creditos) || creditos > CREDITOS_MAX) return { ok: false, motivo: 'creditos_invalidos' };
    const out = ofertaVacia();
    out.creditos = creditos;
    const objetos = bruta.objetos === undefined ? [] : bruta.objetos;
    if (!Array.isArray(objetos) || objetos.length > OBJETOS_MAX) return { ok: false, motivo: 'oferta_invalida' };
    const porId = new Map();
    for (const o of objetos) {
        if (!o || typeof o.id !== 'string' || !Objetos.existe(o.id)) return { ok: false, motivo: 'objeto_desconocido' };
        if (!entero(o.n) || o.n < 1 || o.n > 10000) return { ok: false, motivo: 'cantidad_invalida' };
        porId.set(o.id, (porId.get(o.id) || 0) + o.n);
    }
    out.objetos = [...porId].map(([id, n]) => ({ id, n }));
    const mineral = bruta.mineral === undefined ? {} : bruta.mineral;
    if (!mineral || typeof mineral !== 'object' || Array.isArray(mineral)) return { ok: false, motivo: 'oferta_invalida' };
    const claves = Object.keys(mineral);
    if (claves.length > MINERALES_MAX) return { ok: false, motivo: 'oferta_invalida' };
    for (const k of claves) {
        const n = mineral[k];
        if (k.length > 40 || !entero(n) || n > 1e6) return { ok: false, motivo: 'cantidad_invalida' };
        if (n > 0) out.mineral[k] = n;
    }
    const cajas = bruta.cajas === undefined ? [] : bruta.cajas;
    if (!Array.isArray(cajas) || cajas.length > CAJAS_MAX) return { ok: false, motivo: 'oferta_invalida' };
    if (cajas.some((id) => typeof id !== 'string' || id.length > 20)) return { ok: false, motivo: 'oferta_invalida' };
    if (new Set(cajas).size !== cajas.length) return { ok: false, motivo: 'cajas_repetidas' };
    out.cajas = cajas.slice();
    return { ok: true, oferta: out };
}

function ofertaVaciaEs(o) {
    return !o.creditos && !o.objetos.length && !Object.keys(o.mineral).length && !o.cajas.length;
}

/** ¿Puede pasar esta caja a otro piloto? Las de un contrato de empresa, no (la paga iria a quien no es). */
function transferible(caja) {
    if (!caja) return false;
    if (caja.contratoId && !caja.rescate) return false;
    return true;
}

/**
 * ¿Tiene `cartera` lo que dice `oferta`? `cartera`: {creditos, inv, carga
 * (cargoHold), cajas: [cajas en su bodega], encima(caja) -> bool}. Devuelve
 * '' si si, o el motivo.
 */
function faltaEnCartera(oferta, cartera) {
    if (oferta.creditos > Math.floor(cartera.creditos || 0)) return 'sin_creditos';
    for (const o of oferta.objetos) {
        if (Inventario.cuenta(cartera.inv, o.id) < o.n) return 'sin_objetos';
    }
    for (const [k, n] of Object.entries(oferta.mineral)) {
        if (Math.floor((cartera.carga || {})[k] || 0) < n) return 'sin_mineral';
    }
    const enBodega = new Map((cartera.cajas || []).map((c) => [c.id, c]));
    for (const id of oferta.cajas) {
        const c = enBodega.get(id);
        if (!c) return 'caja_no_esta';
        if (!transferible(c)) return 'caja_de_contrato';
        // Una caja con otra encima no sale sin que salga tambien la de encima.
        if (cartera.encima && cartera.encima(c, oferta.cajas)) return 'caja_con_encima';
    }
    return '';
}

/**
 * Lo que queda en la mochila de quien da `sale` y recibe `entra`, simulado
 * sobre una copia; null si algo de lo que entra no cabe.
 */
function simulaMochila(inv, sale, entra) {
    const copia = { huecos: inv.huecos.map((h) => (h ? { id: h.id, n: h.n } : null)), equipado: inv.equipado, kit: inv.kit };
    for (const o of sale) if (Inventario.gasta(copia, o.id, o.n) < o.n) return null;
    for (const o of entra) if (Inventario.mete(copia, o.id, o.n) > 0) return null;
    return copia;
}

/** Igual con el mineral (`capacidad` en m³, como cargoCapacity): null si no cabe. */
function simulaCarga(carga, capacidad, sale, entra) {
    const copia = Object.assign({}, carga || {});
    for (const [k, n] of Object.entries(sale)) copia[k] = (copia[k] || 0) - n;
    const cabe = Economy.unitsThatFit(copia, capacidad);
    let entraTotal = 0;
    for (const [k, n] of Object.entries(entra)) { copia[k] = (copia[k] || 0) + n; entraTotal += n; }
    if (entraTotal > cabe) return null;
    return copia;
}


// ------------------------------------------------------------ la mesa (puro)

class Mesa {
    constructor() {
        this.tratos = new Map();     // id -> trato
        this.de = new Map();         // token -> id del trato en que esta
        this.seq = 0;
    }

    trato(token) {
        const id = this.de.get(token);
        return id ? this.tratos.get(id) || null : null;
    }

    otro(t, token) {
        return t.a === token ? t.b : t.a;
    }

    /** `a` propone a `b`. */
    propone(a, b, ahora) {
        if (!a || !b) return { ok: false, motivo: 'sin_piloto' };
        if (a === b) return { ok: false, motivo: 'tu_mismo' };
        if (this.de.has(a)) return { ok: false, motivo: 'ya_comerciando' };
        if (this.de.has(b)) return { ok: false, motivo: 'otro_ocupado' };
        const t = {
            id: 'T' + (++this.seq), a, b, estado: 'propuesto', t: ahora, version: 0,
            ofertas: { [a]: ofertaVacia(), [b]: ofertaVacia() },
            listo: { [a]: false, [b]: false }, confirma: { [a]: false, [b]: false },
        };
        this.tratos.set(t.id, t);
        this.de.set(a, t.id);
        this.de.set(b, t.id);
        return { ok: true, trato: t };
    }

    /** `b` responde a la propuesta que le hicieron. */
    responde(b, si, ahora) {
        const t = this.trato(b);
        if (!t || t.estado !== 'propuesto' || t.b !== b) return { ok: false, motivo: 'sin_propuesta' };
        if (!si) { this.cierra(t); return { ok: true, trato: t, rechazada: true }; }
        t.estado = 'abierto';
        t.t = ahora;
        return { ok: true, trato: t };
    }

    /** Cambia la oferta de `token`. Cualquier cambio quita los "Listo" de los dos. */
    ofrece(token, oferta) {
        const t = this.trato(token);
        if (!t || t.estado !== 'abierto') return { ok: false, motivo: 'sin_trato' };
        t.ofertas[token] = oferta;
        this.reinicia(t);
        return { ok: true, trato: t };
    }

    reinicia(t) {
        t.version++;
        for (const k of [t.a, t.b]) { t.listo[k] = false; t.confirma[k] = false; }
    }

    listo(token, si) {
        const t = this.trato(token);
        if (!t || t.estado !== 'abierto') return { ok: false, motivo: 'sin_trato' };
        if (!si) { t.listo[token] = false; for (const k of [t.a, t.b]) t.confirma[k] = false; return { ok: true, trato: t }; }
        if (ofertaVaciaEs(t.ofertas[t.a]) && ofertaVaciaEs(t.ofertas[t.b])) return { ok: false, motivo: 'mesa_vacia' };
        t.listo[token] = true;
        return { ok: true, trato: t };
    }

    /**
     * La confirmacion final: solo con los dos listos y sobre la version que
     * se esta viendo. `listos` = true cuando ya han confirmado los dos.
     */
    confirma(token, version) {
        const t = this.trato(token);
        if (!t || t.estado !== 'abierto') return { ok: false, motivo: 'sin_trato' };
        if (!t.listo[t.a] || !t.listo[t.b]) return { ok: false, motivo: 'no_listos' };
        if (version !== t.version) return { ok: false, motivo: 'oferta_cambiada' };
        t.confirma[token] = true;
        return { ok: true, trato: t, listos: t.confirma[t.a] && t.confirma[t.b] };
    }

    cierra(t) {
        if (!t) return;
        this.tratos.delete(t.id);
        if (this.de.get(t.a) === t.id) this.de.delete(t.a);
        if (this.de.get(t.b) === t.id) this.de.delete(t.b);
        t.estado = 'cerrado';
    }

    /** Propuestas sin respuesta y mesas olvidadas. */
    caducadas(ahora) {
        const out = [];
        for (const t of this.tratos.values()) {
            if ((t.estado === 'propuesto' && ahora - t.t > (Ajustes.valor('comercio_propuesta_s') * 1000)) || ahora - t.t > (Ajustes.valor('comercio_mesa_min') * 60000)) out.push(t);
        }
        return out;
    }

    /** ¿Esta esa caja en alguna mesa abierta? */
    bloqueada(id) {
        for (const t of this.tratos.values()) {
            if (t.estado !== 'abierto') continue;
            if (t.ofertas[t.a].cajas.includes(id) || t.ofertas[t.b].cajas.includes(id)) return true;
        }
        return false;
    }
}


// ============================================================
//  PEGAMENTO CON EL SERVIDOR
// ============================================================

const mesa = new Mesa();
let ctx = null;
const darCaja = new Map();           // token que recibe -> {de, cajaId, t}
const ARCHIVO_LOG = () => path.join(require('./rutas.js').DATA, 'comercio.jsonl');

function envia(socket, datos) {
    if (socket && socket.readyState === 1) socket.send(JSON.stringify(datos));
}

/** El socket y la nave del piloto con ese token, si esta conectado. */
function conectado(token) {
    if (!ctx || !token) return null;
    for (const c of ctx.wss.clients) {
        if (c.readyState !== 1 || c.token !== token || c.sesionCerrada) continue;
        const nave = ctx.ships.get(c.playerId);
        if (nave) return { socket: c, ship: nave };
    }
    return null;
}

function nombreDe(token) {
    const c = conectado(token);
    if (c) return c.ship.name;
    const f = ctx && ctx.Persist.cargaFicha(token);
    return (f && f.name) || '?';
}

const TEXTOS = {
    sin_piloto: 'No hay ningún piloto con ese nombre.',
    no_es_piloto: 'Eso no es un piloto.',
    tu_mismo: 'Comerciar contigo mismo no cuenta.',
    no_conectado: 'Ese piloto no está conectado.',
    ya_comerciando: 'Ya tienes un intercambio abierto.',
    otro_ocupado: 'Ese piloto ya está en otro intercambio.',
    sin_propuesta: 'No tienes ninguna propuesta de intercambio.',
    sin_trato: 'No estás en ningún intercambio.',
    lejos: 'Hay que estar a menos de ' + Ajustes.valor('comercio_cerca_m') + ' m, o posados en la misma ciudad.',
    otro_sistema: 'Ese piloto está en otro sistema.',
    oferta_invalida: 'Oferta no válida.',
    creditos_invalidos: 'Esa cantidad de créditos no vale.',
    cantidad_invalida: 'Esa cantidad no vale.',
    objeto_desconocido: 'Ese objeto no existe.',
    cajas_repetidas: 'Esa caja ya está en la oferta.',
    sin_creditos: 'No tienes esos créditos.',
    sin_objetos: 'No tienes esos objetos en la mochila.',
    sin_mineral: 'No tienes ese mineral en la bodega.',
    caja_no_esta: 'Esa caja no está en tu bodega.',
    caja_de_contrato: 'Las cajas de un contrato no se pueden traspasar.',
    caja_con_encima: 'Esa caja tiene otra encima: ofrece también la de arriba o quítala.',
    mesa_vacia: 'La mesa está vacía: alguien tiene que ofrecer algo.',
    no_listos: 'Los dos tenéis que estar listos.',
    oferta_cambiada: 'La oferta ha cambiado: revísala antes de confirmar.',
    muerto: 'Con la nave destruida no se comercia.',
};

function texto(m) { return TEXTOS[m] || m; }

function aviso(socket, t) {
    envia(socket, { type: 's_trade_aviso', texto: t });
}

/** Donde esta el piloto: a pie, sus pies; si no, su nave. */
function posDe(s) {
    if (s.isOnFoot && Number.isFinite(s.footX)) return { x: s.footX, y: s.footY, z: s.footZ };
    return { x: s.x, y: s.y, z: s.z };
}

/** '' si pueden comerciar, o el motivo. */
function motivoLejos(a, b) {
    if (a.isDestroyed || b.isDestroyed) return 'muerto';
    if (a.systemId !== b.systemId) return 'otro_sistema';
    const ca = ctx.landedCityOf(a);
    const cb = ctx.landedCityOf(b);
    if (ca && cb && ca === cb && a.landedOnId === b.landedOnId) return '';
    const p = posDe(a), q = posDe(b);
    return Math.hypot(p.x - q.x, p.y - q.y, p.z - q.z) <= Ajustes.valor('comercio_cerca_m') ? '' : 'lejos';
}

/** El token al que se refiere un mensaje: por nombre o por id de nave. '' si no es un piloto. */
function tokenObjetivo(data) {
    if (data.id) {
        const s = ctx.ships.get(String(data.id));
        if (s && s.token && (s.entityType || 'ship') === 'ship' && !s.isNPC) return s.token;
        if (s) return '';
    }
    return ctx.Persist.tokenDeNombre(String(data.nombre || '').trim());
}

/** Lo que un piloto tiene para comerciar, tal cual lo mira el servidor. */
function carteraDe(ship) {
    const cajas = Cajas.enBodega(ship.token);
    return {
        creditos: ship.credits || 0,
        inv: ctx.invDe(ship),
        carga: ship.cargoHold || {},
        cajas,
        // Encima de esta caja hay otra que NO va en la oferta.
        encima: (caja, ofrecidas) => cajas.some((o) => o.id !== caja.id && !ofrecidas.includes(o.id) && apoyaEn(o, caja)),
    };
}

function apoyaEn(arriba, abajo) {
    const B = ctx.Bodegas;
    const u = abajo.ubicacion, v = arriba.ubicacion;
    const r = B.aabb(abajo.talla, u.x, u.y, u.z, B.normalizaGiro(u.giro));
    const q = B.aabb(arriba.talla, v.x, v.y, v.z, B.normalizaGiro(v.giro));
    return !!r && !!q && Math.abs(q.minY - r.maxY) < 0.02 && q.minX < r.maxX - 0.01 && q.maxX > r.minX + 0.01
        && q.minZ < r.maxZ - 0.01 && q.maxZ > r.minZ + 0.01;
}

function resumenCaja(c) {
    return { id: c.id, nombre: c.nombre, producto: c.producto, categoria: c.categoria, talla: c.talla, kg: c.kg,
        estado: Math.round(c.estado), valor: c.valor || 0, mineral: c.mineral || '', unidades: c.unidades || 0 };
}

/** Una oferta para enseñarla: con nombres de objetos y el detalle de las cajas. */
function ofertaParaCliente(o) {
    return {
        creditos: o.creditos,
        objetos: o.objetos.map((x) => ({ id: x.id, n: x.n, nombre: (Objetos.CATALOGO[x.id] || {}).nombre || x.id })),
        mineral: Object.assign({}, o.mineral),
        cajas: o.cajas.map((id) => Cajas.get(id)).filter(Boolean).map(resumenCaja),
    };
}

/** Lo que puede poner en la mesa (la columna de la izquierda de su ventana). */
function enviaCartera(token) {
    const c = conectado(token);
    if (!c) return;
    const s = c.ship;
    const inv = ctx.invDe(s);
    const objetos = new Map();
    for (const h of inv.huecos) if (h) objetos.set(h.id, (objetos.get(h.id) || 0) + h.n);
    const mineral = {};
    for (const [k, v] of Object.entries(s.cargoHold || {})) if (Math.floor(v || 0) > 0) mineral[k] = Math.floor(v);
    envia(c.socket, {
        type: 's_trade_cartera',
        creditos: Math.floor(s.credits || 0),
        objetos: [...objetos].map(([id, n]) => ({ id, n, nombre: (Objetos.CATALOGO[id] || {}).nombre || id })),
        mineral,
        capacidad: s.cargoCapacity || 0,
        cajas: Cajas.enBodega(s.token).filter(transferible).map(resumenCaja),
    });
}

function estadoPara(t, token) {
    const otro = mesa.otro(t, token);
    return {
        type: 's_trade', id: t.id, estado: t.estado, version: t.version,
        otro: nombreDe(otro),
        yo: { oferta: ofertaParaCliente(t.ofertas[token]), listo: t.listo[token], confirma: t.confirma[token] },
        el: { oferta: ofertaParaCliente(t.ofertas[otro]), listo: t.listo[otro], confirma: t.confirma[otro] },
    };
}

function difunde(t) {
    for (const k of [t.a, t.b]) { const c = conectado(k); if (c) envia(c.socket, estadoPara(t, k)); }
}

function cancela(t, motivo, quien) {
    if (!t || t.estado === 'cerrado') return;
    mesa.cierra(t);
    for (const k of [t.a, t.b]) {
        const c = conectado(k);
        if (!c) continue;
        envia(c.socket, { type: 's_trade_fin', ok: false, id: t.id, motivo,
            texto: motivoCierre(motivo, quien && quien !== k ? nombreDe(quien) : '') });
    }
}

function motivoCierre(m, otro) {
    if (m === 'cancelado') return otro ? otro + ' cierra el intercambio.' : 'Intercambio cancelado.';
    if (m === 'rechazado') return otro ? otro + ' rechaza el intercambio.' : 'Intercambio rechazado.';
    if (m === 'desconectado') return 'El otro piloto se ha desconectado: no se ha movido nada.';
    if (m === 'caducado') return 'El intercambio ha caducado.';
    return 'Intercambio cerrado: ' + texto(m);
}

function anotaLog(registro) {
    try {
        fs.mkdirSync(path.dirname(ARCHIVO_LOG()), { recursive: true });
        fs.appendFileSync(ARCHIVO_LOG(), JSON.stringify(registro) + '\n');
    } catch (e) {
        console.error('[COMERCIO] no se pudo anotar en el registro:', e.message);
    }
}

/**
 * EL INTERCAMBIO. Todo se comprueba antes de tocar nada; luego se aplica sin
 * esperar a nada (ni red ni disco a medias): primero las cajas, con vuelta
 * atras si una no se dejara mover, despues lo demas en memoria y las dos
 * fichas en una sola escritura. Devuelve {ok} o {ok:false, motivo, quien}.
 */
function ejecuta(t) {
    const A = conectado(t.a), B = conectado(t.b);
    if (!A || !B) return { ok: false, motivo: 'desconectado', cerrar: true };
    const lejos = motivoLejos(A.ship, B.ship);
    if (lejos) return { ok: false, motivo: lejos, cerrar: true };
    const lados = [
        { tok: t.a, s: A.ship, sale: t.ofertas[t.a], entra: t.ofertas[t.b] },
        { tok: t.b, s: B.ship, sale: t.ofertas[t.b], entra: t.ofertas[t.a] },
    ];
    // 1) Cada uno tiene lo que ofrece.
    for (const l of lados) {
        const falta = faltaEnCartera(l.sale, carteraDe(l.s));
        if (falta) return { ok: false, motivo: falta, quien: l.tok };
    }
    // 2) A cada uno le cabe lo que recibe.
    for (const l of lados) {
        l.inv = simulaMochila(ctx.invDe(l.s), l.sale.objetos, l.entra.objetos);
        if (!l.inv) return { ok: false, motivo: 'no_cabe_mochila', quien: l.tok };
        l.carga = simulaCarga(l.s.cargoHold, l.s.cargoCapacity, l.sale.mineral, l.entra.mineral);
        if (!l.carga) return { ok: false, motivo: 'no_cabe_mineral', quien: l.tok };
        const quedan = Cajas.enBodega(l.tok).filter((c) => !l.sale.cajas.includes(c.id));
        l.sitios = [];
        for (const id of l.entra.cajas) {
            const caja = Cajas.get(id);
            const sitio = ctx.sitioEnBodega(l.s, caja, quedan);
            if (!sitio.ok) return { ok: false, motivo: 'no_cabe_cajas', quien: l.tok };
            l.sitios.push({ id, sitio });
            quedan.push(Object.assign({}, caja, { ubicacion: { tipo: 'bodega', x: sitio.x, y: sitio.y, z: sitio.z, giro: sitio.giro } }));
        }
    }
    // 3) Aplicar. El registro va antes: si el proceso muriera a mitad, queda
    //    constancia de lo que se estaba haciendo.
    const ahora = Date.now();
    const registro = { t: ahora, id: t.id, a: A.ship.name, b: B.ship.name,
        daA: t.ofertas[t.a], daB: t.ofertas[t.b], estado: 'aplicando' };
    anotaLog(registro);
    const movidas = [];
    for (const l of lados) {
        const destino = l === lados[0] ? lados[1] : lados[0];
        for (const { id, sitio } of destino.sitios) {
            if (!l.sale.cajas.includes(id)) continue;
            const antes = Object.assign({}, Cajas.get(id).ubicacion);
            const tokenAntes = Cajas.get(id).token;
            const r = Cajas.mueve(id, 'bodega', {
                tipo: 'bodega', token: destino.tok, x: sitio.x, y: sitio.y, z: sitio.z, giro: sitio.giro, zona: sitio.zona,
                amarrada: false, anclaje: null,
            }, 'intercambiada: ' + l.s.name + ' → ' + destino.s.name, '', { token: l.tok, ahora });
            if (!r.ok) {
                // No deberia pasar (se acaba de comprobar), pero si pasa nada queda a medias.
                for (const m of movidas.reverse()) {
                    Cajas.mueve(m.id, 'bodega', m.antes, 'intercambio deshecho', '', { ahora });
                    Cajas.actualiza(m.id, { token: m.tokenAntes }, null, '');
                }
                anotaLog({ t: Date.now(), id: t.id, estado: 'deshecho', caja: id, motivo: r.motivo });
                return { ok: false, motivo: 'caja_no_esta', quien: l.tok };
            }
            if (tokenAntes) Cajas.actualiza(id, { token: destino.tok }, null, '');
            movidas.push({ id, antes, tokenAntes });
        }
    }
    // Los lotes del mineral que cambia de manos (lotes.js): de cada lote en
    // proporcion, y llegan al otro con su nombre y su calidad.
    const partesLotes = new Map();
    for (const l of lados) {
        const lotes = Lotes.deNave(l.s);
        const m = {};
        for (const [ore, n] of Object.entries(l.sale.mineral || {})) {
            if (n > 0) m[ore] = Lotes.quita(lotes, ore, n, 'proporcional');
        }
        partesLotes.set(l, m);
    }
    for (const l of lados) {
        l.s.credits = (l.s.credits || 0) - l.sale.creditos + l.entra.creditos;
        l.s.inventario = l.inv;
        l.s.cargoHold = l.carga;
    }
    for (const l of lados) {
        const destino = l === lados[0] ? lados[1] : lados[0];
        for (const [ore, partes] of Object.entries(partesLotes.get(l))) Lotes.pon(destino.s.lotes, ore, partes);
    }
    for (const l of lados) Lotes.deNave(l.s);
    ctx.Persist.anotaFicha(t.a, A.ship);
    ctx.Persist.anotaFicha(t.b, B.ship);
    ctx.Persist.guardaEnDisco();
    anotaLog(Object.assign({}, registro, { t: Date.now(), estado: 'hecho' }));
    for (const l of lados) {
        ctx.recalculaKgCajas(l.s);
        if (l.entra.creditos > l.sale.creditos) ctx.IANave.evento(l.s, 'venta', { creditos: l.entra.creditos - l.sale.creditos });
        require('./novato').hito(l.s, 'primer_comercio');
    }
    for (const m of movidas) ctx.difundeCaja(Cajas.get(m.id), A.ship.systemId);
    console.log(`[COMERCIO] ${A.ship.name} ⇄ ${B.ship.name}: ${JSON.stringify(t.ofertas[t.a])} por ${JSON.stringify(t.ofertas[t.b])}`);
    return { ok: true };
}

/** Repasa una mesa abierta: si algo ofrecido ya no esta, fuera los "Listo". */
function repasa(t) {
    const A = conectado(t.a), B = conectado(t.b);
    if (!A || !B) return cancela(t, 'desconectado');
    const lejos = motivoLejos(A.ship, B.ship);
    if (lejos) return cancela(t, lejos);
    if (t.estado !== 'abierto') return;
    for (const [tok, c] of [[t.a, A], [t.b, B]]) {
        const falta = faltaEnCartera(t.ofertas[tok], carteraDe(c.ship));
        if (!falta) continue;
        if (t.listo[t.a] || t.listo[t.b] || !t._aviso) {
            mesa.reinicia(t);
            t._aviso = true;
            for (const k of [t.a, t.b]) {
                const o = conectado(k);
                if (o) aviso(o.socket, (k === tok ? 'Tu oferta' : 'La oferta de ' + c.ship.name) + ' ya no vale: ' + texto(falta));
            }
            difunde(t);
            enviaCartera(tok);
        }
        return;
    }
    t._aviso = false;
}


/**
 * Mensajes de comercio. True si era uno de ellos.
 *   c_trade_propone  {nombre | id}
 *   c_trade_responde {si}
 *   c_trade_oferta   {oferta: {creditos, objetos: [{id, n}], mineral: {ore: n}, cajas: [id]}}
 *   c_trade_listo    {si}
 *   c_trade_confirma {version}
 *   c_trade_cancela
 *   c_trade_cartera
 *   c_caja_da            {nombre | id}       dar la caja en brazos a otro a pie
 *   c_caja_da_responde   {si}
 *   c_bodega_permiso     {nombre | id, si}   dejar (o no) que otro cargue en mi bodega
 *   c_caja_a_bodega_ajena {id | nombre}      cargar la caja en brazos en la nave de otro
 *   c_encargo_prepara / c_encargo_publica / c_encargo_retira (encargos)
 */
function atiende(data, ship, socket) {
    const t = data.type;
    if (!(t.startsWith('c_trade_') || t.startsWith('c_caja_da') || t === 'c_bodega_permiso'
        || t === 'c_caja_a_bodega_ajena' || t.startsWith('c_encargo_'))) return false;
    const yo = socket.token;
    if (!yo) { aviso(socket, 'Entra con tu comandante primero.'); return true; }
    const ahora = Date.now();

    if (t === 'c_trade_propone') {
        const otro = tokenObjetivo(data);
        if (otro === '') return aviso(socket, texto('no_es_piloto')), true;
        if (!otro) return aviso(socket, texto('sin_piloto')), true;
        if (otro === yo) return aviso(socket, texto('tu_mismo')), true;
        const c = conectado(otro);
        if (!c) return aviso(socket, texto('no_conectado')), true;
        const lejos = motivoLejos(ship, c.ship);
        if (lejos) return aviso(socket, texto(lejos)), true;
        const r = mesa.propone(yo, otro, ahora);
        if (!r.ok) return aviso(socket, texto(r.motivo)), true;
        envia(c.socket, { type: 's_trade_propuesta', de: ship.name, deId: ship.id, segundos: (Ajustes.valor('comercio_propuesta_s') * 1000) / 1000 });
        aviso(socket, 'Propuesta de intercambio enviada a ' + c.ship.name + '.');
        envia(socket, estadoPara(r.trato, yo));
        return true;
    }

    if (t === 'c_trade_responde') {
        const r = mesa.responde(yo, data.si !== false, ahora);
        if (!r.ok) return aviso(socket, texto(r.motivo)), true;
        if (r.rechazada) {
            const c = conectado(r.trato.a);
            if (c) envia(c.socket, { type: 's_trade_fin', ok: false, id: r.trato.id, motivo: 'rechazado',
                texto: motivoCierre('rechazado', ship.name) });
            envia(socket, { type: 's_trade_fin', ok: false, id: r.trato.id, motivo: 'rechazado', texto: 'Intercambio rechazado.' });
            return true;
        }
        const A = conectado(r.trato.a);
        const lejos = A ? motivoLejos(A.ship, ship) : 'desconectado';
        if (lejos) { cancela(r.trato, lejos); return true; }
        difunde(r.trato);
        enviaCartera(r.trato.a);
        enviaCartera(r.trato.b);
        return true;
    }

    if (t === 'c_trade_oferta') {
        const tr = mesa.trato(yo);
        if (!tr || tr.estado !== 'abierto') return aviso(socket, texto('sin_trato')), true;
        const n = normalizaOferta(data.oferta);
        if (!n.ok) { aviso(socket, texto(n.motivo)); return envia(socket, estadoPara(tr, yo)), true; }
        const falta = faltaEnCartera(n.oferta, carteraDe(ship));
        if (falta) { aviso(socket, texto(falta)); return envia(socket, estadoPara(tr, yo)), true; }
        mesa.ofrece(yo, n.oferta);
        tr._aviso = false;
        difunde(tr);
        return true;
    }

    if (t === 'c_trade_listo') {
        const r = mesa.listo(yo, data.si !== false);
        if (!r.ok) return aviso(socket, texto(r.motivo)), true;
        difunde(r.trato);
        return true;
    }

    if (t === 'c_trade_confirma') {
        const r = mesa.confirma(yo, Number(data.version));
        if (!r.ok) {
            aviso(socket, texto(r.motivo));
            const tr = mesa.trato(yo);
            if (tr) envia(socket, estadoPara(tr, yo));
            return true;
        }
        if (!r.listos) { difunde(r.trato); return true; }
        const tr = r.trato;
        const res = ejecuta(tr);
        if (!res.ok) {
            if (res.cerrar) { cancela(tr, res.motivo); return true; }
            mesa.reinicia(tr);
            for (const k of [tr.a, tr.b]) {
                const c = conectado(k);
                if (c) aviso(c.socket, 'No se ha podido cerrar: ' + (res.quien === k ? '' : nombreDe(res.quien) + ': ')
                    + textoEjecucion(res.motivo, res.quien === k));
            }
            difunde(tr);
            return true;
        }
        mesa.cierra(tr);
        for (const k of [tr.a, tr.b]) {
            const c = conectado(k);
            if (!c) continue;
            const otro = mesa.otro(tr, k);
            envia(c.socket, { type: 's_trade_fin', ok: true, id: tr.id, motivo: 'hecho',
                texto: 'Intercambio cerrado con ' + nombreDe(otro) + '.',
                recibido: ofertaParaCliente(tr.ofertas[otro]), dado: ofertaParaCliente(tr.ofertas[k]) });
            ctx.enviaInventario(c.socket, c.ship);
        }
        return true;
    }

    if (t === 'c_trade_cancela') {
        const tr = mesa.trato(yo);
        if (!tr) return aviso(socket, texto('sin_trato')), true;
        cancela(tr, tr.estado === 'propuesto' && tr.b === yo ? 'rechazado' : 'cancelado', yo);
        return true;
    }

    if (t === 'c_trade_cartera') {
        enviaCartera(yo);
        return true;
    }

    if (t === 'c_caja_da') return daCaja(data, ship, socket, ahora), true;
    if (t === 'c_caja_da_responde') return recibeCaja(data, ship, socket, ahora), true;
    if (t === 'c_bodega_permiso') return permisoBodega(data, ship, socket), true;
    if (t === 'c_caja_a_bodega_ajena') return cajaABodegaAjena(data, ship, socket), true;
    if (t === 'c_encargo_prepara') return preparaEncargo(data, ship, socket), true;
    if (t === 'c_encargo_publica') return publicaEncargo(data, ship, socket), true;
    if (t === 'c_encargo_retira') return retiraEncargo(data, ship, socket), true;
    return false;
}

function textoEjecucion(m, mio) {
    const t = {
        no_cabe_mochila: mio ? 'no te cabe en la mochila.' : 'no le cabe en la mochila.',
        no_cabe_mineral: mio ? 'no te cabe el mineral en la bodega.' : 'no le cabe el mineral en la bodega.',
        no_cabe_cajas: mio ? 'las cajas no caben en tu bodega.' : 'las cajas no caben en su bodega.',
    }[m];
    return t || texto(m);
}


// ------------------------------------------------------------ traspaso de cajas

function resultadoCaja(socket, accion, r, ship) {
    envia(socket, { type: 's_caja_traspaso', accion, ok: !!r.ok, motivo: r.motivo || '', texto: r.texto || '',
        caja: r.caja ? ctx.cajaParaCliente(r.caja, ship.token) : null });
}

function daCaja(data, ship, socket, ahora) {
    const caja = Cajas.enMano(ship.token);
    const otro = tokenObjetivo(data);
    let motivo = '';
    const c = otro ? conectado(otro) : null;
    if (!caja) motivo = 'nada_en_mano';
    else if (!transferible(caja)) motivo = 'caja_de_contrato';
    else if (!ship.isOnFoot) motivo = 'no_a_pie';
    else if (!otro) motivo = otro === '' ? 'no_es_piloto' : 'sin_piloto';
    else if (otro === ship.token) motivo = 'tu_mismo';
    else if (!c) motivo = 'no_conectado';
    else motivo = motivoDar(ship, c.ship);
    if (motivo) return resultadoCaja(socket, 'da', { ok: false, motivo, texto: texto(motivo) }, ship);
    darCaja.set(otro, { de: ship.token, cajaId: caja.id, t: ahora });
    envia(c.socket, { type: 's_caja_ofrecida', de: ship.name, caja: resumenCaja(caja), segundos: DAR_CAJA_MS / 1000 });
    resultadoCaja(socket, 'da', { ok: true, texto: 'Le tiendes la caja a ' + c.ship.name + '.' }, ship);
}

/** '' si `a` (con la caja) puede darsela en mano a `b`. */
function motivoDar(a, b) {
    if (!b.isOnFoot) return 'otro_no_a_pie';
    if (a.systemId !== b.systemId) return 'otro_sistema';
    if (Cajas.enMano(b.token)) return 'otro_manos_ocupadas';
    const d = Math.hypot((a.footX || 0) - (b.footX || 0), (a.footY || 0) - (b.footY || 0), (a.footZ || 0) - (b.footZ || 0));
    return d <= Ajustes.valor('comercio_dar_caja_m') ? '' : 'lejos_mano';
}

Object.assign(TEXTOS, {
    nada_en_mano: 'No llevas ninguna caja en brazos.',
    no_a_pie: 'Tienes que estar a pie.',
    otro_no_a_pie: 'El otro piloto tiene que estar a pie.',
    otro_manos_ocupadas: 'El otro piloto ya lleva una caja.',
    lejos_mano: 'Acércate más: hay que estar a ' + Ajustes.valor('comercio_dar_caja_m') + ' m para darle la caja.',
    sin_permiso: 'No tienes permiso para cargar en esa nave: pídeselo a su piloto.',
    nave_en_vuelo: 'Esa nave tiene que estar posada o aparcada.',
    lejos_nave: 'Acércate a esa nave.',
    ya_no_vale: 'Esa caja ya no está en sus brazos.',
    bodega_llena: 'No cabe en esa bodega.',
    bodega_sin_peso: 'Esa bodega no aguanta tanto peso.',
    requiere_contencion: 'Esa nave no tiene contención para carga peligrosa.',
    frigorifico_lleno: 'Esa nave no tiene sitio en frío para carga refrigerada.',
});

function recibeCaja(data, ship, socket, ahora) {
    const p = darCaja.get(ship.token);
    darCaja.delete(ship.token);
    if (!p || ahora - p.t > DAR_CAJA_MS) return resultadoCaja(socket, 'recibe', { ok: false, motivo: 'sin_oferta', texto: 'Nadie te está dando una caja.' }, ship);
    const D = conectado(p.de);
    if (data.si === false) {
        if (D) aviso(D.socket, ship.name + ' no quiere la caja.');
        return resultadoCaja(socket, 'recibe', { ok: false, motivo: 'rechazada', texto: 'No la coges.' }, ship);
    }
    const caja = Cajas.get(p.cajaId);
    let motivo = '';
    if (!D || !caja || caja.ubicacion.tipo !== 'mano' || caja.ubicacion.token !== p.de) motivo = 'ya_no_vale';
    else if (!ship.isOnFoot) motivo = 'no_a_pie';
    else if (Cajas.enMano(ship.token)) motivo = 'manos_ocupadas';
    else if (caja.talla === 'L' && !ship.transpaleta) motivo = 'demasiado_pesada';
    else motivo = motivoDar(D.ship, ship);
    if (motivo === 'otro_no_a_pie') motivo = 'no_a_pie';
    if (motivo) return resultadoCaja(socket, 'recibe', { ok: false, motivo, texto: texto(motivo) }, ship);
    // Si se desconecta con ella en brazos, vuelve a "de donde salio": un
    // hueco de SU bodega si lo hay; si no, a donde la tenia quien se la dio.
    const sitio = ctx.sitioEnBodega(ship, caja, Cajas.enBodega(ship.token));
    const previa = sitio.ok
        ? { tipo: 'bodega', token: ship.token, x: sitio.x, y: sitio.y, z: sitio.z, giro: sitio.giro, zona: sitio.zona, amarrada: false, anclaje: null }
        : caja.ubicacion.previa;
    const r = Cajas.mueve(caja.id, 'mano', { tipo: 'mano', token: ship.token, previa },
        'dada en mano: ' + D.ship.name + ' → ' + ship.name, '', { token: p.de, ahora });
    if (!r.ok) return resultadoCaja(socket, 'recibe', { ok: false, motivo: 'ya_no_vale', texto: texto('ya_no_vale') }, ship);
    if (caja.token) Cajas.actualiza(caja.id, { token: ship.token }, null, '');
    anotaLog({ t: ahora, tipo: 'caja_en_mano', de: D.ship.name, a: ship.name, caja: caja.id });
    ctx.difundeCaja(Cajas.get(caja.id), ship.systemId);
    resultadoCaja(D.socket, 'dada', { ok: true, caja: Cajas.get(caja.id), texto: ship.name + ' coge la caja.' }, D.ship);
    resultadoCaja(socket, 'recibe', { ok: true, caja: Cajas.get(caja.id), texto: 'Coges la caja de ' + D.ship.name + '.' }, ship);
}

/** Permisos de bodega de esta sesion: dueño -> Set de tokens que pueden cargar. */
const permisos = new Map();

function permisoBodega(data, ship, socket) {
    const otro = tokenObjetivo(data);
    if (!otro) return aviso(socket, texto(otro === '' ? 'no_es_piloto' : 'sin_piloto'));
    if (otro === ship.token) return aviso(socket, texto('tu_mismo'));
    const set = permisos.get(ship.token) || new Set();
    if (data.si === false) set.delete(otro); else set.add(otro);
    permisos.set(ship.token, set);
    const nombre = nombreDe(otro);
    envia(socket, { type: 's_bodega_permiso', nombre, si: data.si !== false, lista: [...set].map(nombreDe) });
    aviso(socket, data.si === false ? nombre + ' ya no puede cargar en tu bodega.' : nombre + ' puede dejar cajas en tu bodega.');
    const c = conectado(otro);
    if (c) aviso(c.socket, data.si === false ? ship.name + ' te retira el permiso de su bodega.'
        : ship.name + ' te deja cargar cajas en su bodega: acércate con una caja en brazos.');
}

function tienePermiso(dueño, quien) {
    return (permisos.get(dueño) || new Set()).has(quien);
}

function cajaABodegaAjena(data, ship, socket) {
    const caja = Cajas.enMano(ship.token);
    let destino = null;
    if (data.id) destino = ctx.ships.get(String(data.id));
    if (!destino && data.nombre) {
        const tok = ctx.Persist.tokenDeNombre(String(data.nombre).trim());
        const c = tok && conectado(tok);
        destino = c ? c.ship : null;
    }
    let motivo = '';
    if (!caja) motivo = 'nada_en_mano';
    else if (!transferible(caja)) motivo = 'caja_de_contrato';
    else if (!ship.isOnFoot) motivo = 'no_a_pie';
    else if (!destino || !destino.token || destino.isNPC || (destino.entityType || 'ship') !== 'ship') motivo = 'sin_piloto';
    else if (destino.token === ship.token) motivo = 'tu_mismo';
    else if (!conectado(destino.token)) motivo = 'no_conectado';
    else if (!tienePermiso(destino.token, ship.token)) motivo = 'sin_permiso';
    else if (destino.systemId !== ship.systemId) motivo = 'otro_sistema';
    else if (!(destino.isLanded || destino.isParked || process.env.NAVES_TEST_POSADO === '1')) motivo = 'nave_en_vuelo';
    else if (Math.hypot((ship.footX || 0) - destino.x, (ship.footY || 0) - destino.y, (ship.footZ || 0) - destino.z) > ctx.ALCANCE_NAVE) motivo = 'lejos_nave';
    if (motivo) return resultadoCaja(socket, 'bodega_ajena', { ok: false, motivo, texto: texto(motivo) }, ship);
    const sitio = ctx.sitioEnBodega(destino, caja, Cajas.enBodega(destino.token));
    if (!sitio.ok) return resultadoCaja(socket, 'bodega_ajena', { ok: false, motivo: sitio.motivo, texto: texto(sitio.motivo) }, ship);
    const r = Cajas.mueve(caja.id, 'mano', {
        tipo: 'bodega', token: destino.token, x: sitio.x, y: sitio.y, z: sitio.z, giro: sitio.giro, zona: sitio.zona,
        amarrada: false, anclaje: null,
    }, 'cargada por ' + ship.name + ' en la nave de ' + destino.name, sitio.zona, { token: ship.token });
    if (!r.ok) return resultadoCaja(socket, 'bodega_ajena', { ok: false, motivo: 'ya_no_vale', texto: texto('ya_no_vale') }, ship);
    if (caja.token) Cajas.actualiza(caja.id, { token: destino.token }, null, '');
    ctx.recalculaKgCajas(destino);
    anotaLog({ t: Date.now(), tipo: 'caja_a_bodega', de: ship.name, a: destino.name, caja: caja.id });
    ctx.difundeCaja(Cajas.get(caja.id), ship.systemId);
    const c = conectado(destino.token);
    if (c) {
        aviso(c.socket, ship.name + ' deja ' + caja.nombre + ' (' + caja.id + ') en tu bodega.');
        ctx.enviaCajas(c.socket, destino);
    }
    resultadoCaja(socket, 'bodega_ajena', { ok: true, caja: Cajas.get(caja.id),
        texto: caja.nombre + ' cargada en la nave de ' + destino.name + '.' }, ship);
}


// ------------------------------------------------------------ creditos a quien no esta

/**
 * Abona creditos a un piloto, este conectado (a su nave) o no (a su ficha
 * guardada, que es lo que cargara al entrar). Con aviso: en pantalla si esta,
 * y en sus privados si no.
 */
function abona(token, creditos, textoAviso) {
    if (!token) return false;
    const c = conectado(token);
    if (c) {
        c.ship.credits = (c.ship.credits || 0) + creditos;
        ctx.guardaFichaDe(c.ship);
        if (textoAviso) aviso(c.socket, textoAviso);
        return true;
    }
    const f = ctx.Persist.cargaFicha(token);
    if (!f) return false;
    f.credits = (f.credits || 0) + creditos;
    ctx.Persist.guardaEnDisco();
    if (textoAviso) {
        require('./chat.js').almacen.anotaPrivado(token, { canal: 'privado', de: 'Tablón de carga', para: f.name || '',
            texto: textoAviso, t: Date.now() });
    }
    return true;
}

/** Avisa al cliente de un encargo (conectado: en pantalla; si no, en sus privados). */
function avisaCliente(token, t) {
    const c = conectado(token);
    if (c) return aviso(c.socket, t);
    const f = ctx.Persist.cargaFicha(token);
    if (f) require('./chat.js').almacen.anotaPrivado(token, { canal: 'privado', de: 'Tablón de carga', para: f.name || '', texto: t, t: Date.now() });
}


// ------------------------------------------------------------ encargos de transporte

// Lo mas lejos que puede estar la nave de la terminal para publicar con lo de su bodega.
const ENCARGO_NAVE_M = 500;

function puestoYTerminal(ship, puestoId) {
    const r = ctx.puestoPorId(String(puestoId || ''));
    if (!r) return { motivo: 'puesto_desconocido' };
    const term = ctx.terminalDe(r.puesto);
    if (!ship.isOnFoot || ctx.distPie(ship, term) > ctx.ALCANCE_TERMINAL) return { motivo: 'lejos_de_la_terminal' };
    if (Math.hypot(ship.x - term.x, ship.y - term.y, ship.z - term.z) > ENCARGO_NAVE_M) return { motivo: 'nave_lejos' };
    return { r, term };
}

function enviaEncargos(socket, ship, puestoId) {
    const o = ctx.mundoContratos().puestos.find((x) => x.puesto.id === puestoId);
    const destinos = [];
    if (o) {
        for (const d of ctx.mundoContratos().puestos) {
            if (d === o) continue;
            const r = ctx.Contratos.ruta(ctx.mundoContratos(), o, d);
            destinos.push({ id: d.puesto.id, nombre: d.puesto.nombre, alcance: r.alcance, km: Math.round(r.km * 10) / 10,
                sugerido: Math.round((250 + 0.4 * 200 + r.km * 25) / 10) * 10 });
        }
        destinos.sort((a, b) => a.km - b.km);
    }
    envia(socket, {
        type: 's_encargos', puestoId,
        cajas: Cajas.enBodega(ship.token).filter((c) => transferible(c) && !mesa.bloqueada(c.id)).map(resumenCaja),
        destinos: destinos.slice(0, 40),
        mios: ctx.Contratos.encargosDe(ship.token).map(ctx.Contratos.paraCliente),
        pagoMin: Ajustes.valor('encargo_pago_min'), cajasMax: Ajustes.valor('encargo_cajas_max'), max: Ajustes.valor('encargos_max'),
    });
}

Object.assign(TEXTOS, {
    puesto_desconocido: 'Ese puesto no existe.',
    lejos_de_la_terminal: 'Acércate a la terminal del puesto.',
    nave_lejos: 'Tu nave tiene que estar posada en este puesto: las cajas salen de su bodega.',
    pago_invalido: 'El pago no vale.',
    sin_cajas: 'Elige las cajas que hay que llevar.',
    demasiadas_cajas: 'Demasiadas cajas para un encargo.',
    ruta_invalida: 'Elige otro destino.',
    demasiados_encargos: 'Ya tienes demasiados encargos publicados.',
    muelle_lleno: 'El muelle está lleno ahora mismo.',
    ya_no_esta: 'Ese encargo ya no está.',
    no_es_tuyo: 'Ese encargo no es tuyo.',
    en_intercambio: 'Esa caja está en un intercambio.',
});

function resultadoEncargo(socket, accion, r) {
    envia(socket, { type: 's_contrato_result', accion, ok: !!r.ok, motivo: r.motivo || '', texto: r.ok ? (r.texto || '') : texto(r.motivo),
        contrato: r.contrato ? ctx.Contratos.paraCliente(r.contrato) : null });
}

function preparaEncargo(data, ship, socket) {
    enviaEncargos(socket, ship, String(data.puestoId || ''));
}

function publicaEncargo(data, ship, socket) {
    const pt = puestoYTerminal(ship, data.puestoId);
    if (pt.motivo) return resultadoEncargo(socket, 'encarga', { ok: false, motivo: pt.motivo });
    const mundo = ctx.mundoContratos();
    const origen = mundo.puestos.find((x) => x.puesto.id === pt.r.puesto.id);
    const destino = mundo.puestos.find((x) => x.puesto.id === String(data.destino || ''));
    const ids = Array.isArray(data.cajas) ? data.cajas.map(String) : [];
    const enBodega = new Map(Cajas.enBodega(ship.token).map((c) => [c.id, c]));
    const cajas = [];
    for (const id of ids) {
        const c = enBodega.get(id);
        if (!c) return resultadoEncargo(socket, 'encarga', { ok: false, motivo: 'caja_no_esta' });
        if (!transferible(c)) return resultadoEncargo(socket, 'encarga', { ok: false, motivo: 'caja_de_contrato' });
        if (mesa.bloqueada(id)) return resultadoEncargo(socket, 'encarga', { ok: false, motivo: 'en_intercambio' });
        cajas.push(c);
    }
    // Una ranura del muelle por caja.
    const m = ctx.Puestos.modelo(pt.r.puesto);
    const ocupadas = new Map();
    for (const q of Cajas.enMuelle(pt.r.puesto.id)) ocupadas.set(q.ubicacion.ranura, (ocupadas.get(q.ubicacion.ranura) || 0) + 1);
    const huecos = [];
    for (let nivel = 0; nivel < 2 && huecos.length < cajas.length; nivel++) {
        for (let k = 1; k <= m.ranuras.length && huecos.length < cajas.length; k++) {
            if ((ocupadas.get(k) || 0) === nivel) { huecos.push({ ranura: k, nivel }); ocupadas.set(k, nivel + 1); }
        }
    }
    // Encima de una que se va no puede quedar otra que se queda.
    const cartera = carteraDe(ship);
    if (cajas.some((c) => cartera.encima(c, ids))) return resultadoEncargo(socket, 'encarga', { ok: false, motivo: 'caja_con_encima' });
    const r = ctx.Contratos.publica(ship, { origen, destino, cajas, pago: data.pago, plazoS: data.plazoS, huecos }, mundo);
    if (!r.ok) return resultadoEncargo(socket, 'encarga', r);
    const c = r.contrato;
    const movidas = [];
    for (let k = 0; k < cajas.length; k++) {
        const caja = cajas[k];
        const antes = Object.assign({}, caja.ubicacion);
        const mv = Cajas.mueve(caja.id, 'bodega', { tipo: 'muelle', puestoId: pt.r.puesto.id, ranura: huecos[k].ranura, nivel: huecos[k].nivel },
            'en el muelle para el encargo ' + c.id, pt.r.puesto.id, { token: ship.token });
        if (!mv.ok) {
            for (const x of movidas) Cajas.mueve(x.id, 'muelle', x.antes, 'encargo deshecho', '');
            ctx.Contratos.deshazPublicacion(c.id, ship);
            return resultadoEncargo(socket, 'encarga', { ok: false, motivo: 'caja_no_esta' });
        }
        movidas.push({ id: caja.id, antes });
        Cajas.actualiza(caja.id, { contratoId: c.id, origen: c.origen, destino: c.destino }, null, '');
    }
    ctx.recalculaKgCajas(ship);
    ctx.guardaFichaDe(ship);
    for (const x of movidas) ctx.difundeCaja(Cajas.get(x.id), ship.systemId);
    anotaLog({ t: Date.now(), tipo: 'encargo_publicado', de: ship.name, contrato: c.id, garantia: c.garantia, cajas: c.cajaIds });
    resultadoEncargo(socket, 'encarga', { ok: true, contrato: c,
        texto: 'Encargo ' + c.id + ' publicado: ' + c.garantia + ' cr en garantía hasta que llegue.' });
    enviaEncargos(socket, ship, pt.r.puesto.id);
}

/** Las cajas de un encargo que no llego a salir: ya sin contrato, en el muelle, de su dueño. */
function sueltaCajasDe(c) {
    for (const id of c.cajaIds) {
        const k = Cajas.get(id);
        if (k && k.contratoId === c.id) {
            Cajas.actualiza(id, { contratoId: '', token: c.cliente }, 'encargo ' + c.id + ' ' + c.estado, '');
            ctx.difundeCaja(Cajas.get(id), '');
        }
    }
}

function retiraEncargo(data, ship, socket) {
    const r = ctx.Contratos.retira(String(data.id || ''), ship);
    if (!r.ok) return resultadoEncargo(socket, 'retira', r);
    sueltaCajasDe(r.contrato);
    ctx.guardaFichaDe(ship);
    anotaLog({ t: Date.now(), tipo: 'encargo_retirado', de: ship.name, contrato: r.contrato.id, garantia: r.contrato.garantia });
    resultadoEncargo(socket, 'retira', { ok: true, contrato: r.contrato,
        texto: 'Encargo retirado: recuperas ' + r.contrato.garantia + ' cr. Tus cajas siguen en el muelle.' });
    enviaEncargos(socket, ship, r.contrato.origen);
}

/**
 * Cierra un encargo liquidado (entregado, fallido o abandonado): las cajas
 * que no llegaron vuelven al muelle de origen -salvo las que quedaron tiradas
 * entre los restos de una nave, que son de quien las rescate- y lo que no se
 * gano de la garantia vuelve al cliente.
 */
function cierraEncargo(r) {
    const c = r.contrato;
    for (const k of r.perdidas || []) {
        const caja = Cajas.get(k.id);
        if (!caja) continue;
        if (caja.ubicacion.tipo === 'suelo' && caja.rescate) continue;
        if (caja.ubicacion.tipo === 'perdida') continue;
        if (caja.ubicacion.tipo === 'muelle' && caja.ubicacion.puestoId === c.origen) {
            // Nadie llego a cargarla: se queda en su pale, otra vez del cliente.
            ctx.difundeCaja(Cajas.actualiza(caja.id, { token: c.cliente, contratoId: '' }, 'encargo ' + c.id + ' ' + c.estado, c.origen), '');
            continue;
        }
        const devuelta = ctx.cajaAlMuelle(caja.id, ['muelle', 'suelo', 'bodega', 'mano'], c.origen, c.cliente,
            'devuelta al muelle de origen (encargo ' + c.estado + ')');
        if (devuelta) ctx.difundeCaja(devuelta, '');
    }
    const d = r.devolucion;
    const entregadas = r.recibo.entregadas;
    let t = 'Tu encargo ' + c.id + ' a ' + c.destinoNombre + ': ';
    if (c.estado === 'entregado') t += c.piloto + ' entregó ' + entregadas + '/' + c.nCajas + ' cajas; le pagas ' + d.pagado + ' cr.';
    else if (c.estado === 'abandonado') t += c.piloto + ' lo abandonó; tus cajas vuelven al muelle de ' + c.origenNombre + '.';
    else t += 'no llegó a tiempo; lo que no se perdió vuelve al muelle de ' + c.origenNombre + '.';
    if (d.creditos > 0) t += ' Recuperas ' + d.creditos + ' cr de la garantía.';
    if (d.creditos > 0) abona(d.token, d.creditos, t); else avisaCliente(d.token, t);
    anotaLog({ t: Date.now(), tipo: 'encargo_cerrado', contrato: c.id, estado: c.estado, transportista: c.piloto,
        pagado: d.pagado, devuelto: d.creditos });
}


// ------------------------------------------------------------ ciclo de vida

/** Al cerrar la sesion: su mesa se cierra (sin mover nada) y las cajas que tendia, tambien. */
function alSalir(token) {
    if (!token) return;
    const t = mesa.trato(token);
    if (t) cancela(t, 'desconectado');
    darCaja.delete(token);
    for (const [k, p] of darCaja) if (p.de === token) darCaja.delete(k);
}

/** Ha muerto o ha saltado: la mesa se cierra en el acto. */
function alCambiar(ship, motivo) {
    if (!ship || !ship.token) return;
    const t = mesa.trato(ship.token);
    if (t) cancela(t, motivo);
}

function tick() {
    const ahora = Date.now();
    for (const t of mesa.caducadas(ahora)) cancela(t, 'caducado');
    for (const t of [...mesa.tratos.values()]) repasa(t);
    for (const [k, p] of darCaja) if (ahora - p.t > DAR_CAJA_MS) darCaja.delete(k);
    for (const c of ctx.Contratos.caducaEncargos(ahora)) {
        sueltaCajasDe(c);
        abona(c.cliente, c.garantia, 'Tu encargo ' + c.id + ' a ' + c.destinoNombre + ' caducó sin transportista: '
            + 'recuperas ' + c.garantia + ' cr. Tus cajas siguen en el muelle de ' + c.origenNombre + '.');
        anotaLog({ t: ahora, tipo: 'encargo_caducado', contrato: c.id, devuelto: c.garantia });
    }
}

function arranca(c) {
    ctx = c;
    setInterval(() => {
        try { tick(); } catch (e) { console.error('[COMERCIO] tick:', e.stack || e.message); }
    }, 500).unref();
}

function bloqueada(id) {
    return mesa.bloqueada(id);
}


module.exports = {
    Mesa, mesa, CERCA_M, PROPUESTA_MS, DAR_CAJA_M,
    ofertaVacia, normalizaOferta, faltaEnCartera, simulaMochila, simulaCarga, transferible,
    arranca, atiende, alSalir, alCambiar, bloqueada, abona, cierraEncargo, motivoLejos, conectado,
};
