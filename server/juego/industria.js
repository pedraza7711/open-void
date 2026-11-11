/**
 * LA INDUSTRIA EN RED: lo que pide el cliente del taller (taller.js), del
 * gremio y del mercado de ciudad (industria.js), y el paso de cada segundo
 * que gasta las piezas montadas y saca lo que acaba la produccion en serie.
 *
 * Mensajes (todos responden a quien pregunta):
 *
 *   c_lotes                          -> s_lotes {bodega, speeder, almacen}
 *   c_taller                         -> s_taller {estado}
 *   c_taller_empieza {plano, elegidas, modelo}   (modelo: en un plano de muebles)
 *   c_taller_experimenta {stat}
 *   c_taller_termina {fijar, nombre}
 *   c_taller_abandona
 *   c_taller_serie {fijado, n, elegidas}
 *   c_taller_mejora
 *   c_taller_monta / c_taller_desmonta / c_taller_repara {pieza}
 *   c_gremio                         -> s_gremio {tablon, ciudad}
 *   c_gremio_entrega {id, ids?}
 *   c_mercado                        -> s_mercado {ofertas, mias, ciudad}
 *   c_mercado_vende {item, precio}
 *   c_mercado_compra {id}
 *   c_mercado_retira {id}
 *   c_npc_vende {item}
 *
 * Fabricar exige estar a pie en la casa (como el almacen). Montar y
 * reparar, estar posado o a pie. El gremio y el mercado, posado en la
 * ciudad.
 */

const Lotes = require('../lotes');
const Ajustes = require('../ajustes');
const Taller = require('../taller');
const Industria = require('../industria');
const Comercio = require('../comercio');
const Modulos = require('../modulos');
const DecoTienda = require('../deco_tienda');

let ctx = null;

const TEXTOS = {
    no_tienes_casa: 'Necesitas una vivienda: el taller está en casa.',
    no_es_tuya: 'Esa casa no es tuya.',
    no_estas_a_pie: 'Tienes que estar a pie en tu casa.',
    estas_lejos: 'Acércate a tu casa: el banco de taller está allí.',
    sin_sesion: 'Tienes que haber entrado con tu comandante.',
    plano_desconocido: 'Ese plano no existe.',
    no_sabes_ese_plano: 'Todavía no sabes ese plano.',
    ya_hay_prototipo: 'Ya hay un prototipo en el banco: termínalo o déjalo.',
    taller_lleno: 'El taller está lleno: vende, entrega o monta algo.',
    faltan_ingredientes: 'Faltan ingredientes',
    sin_prototipo: 'No hay ningún prototipo en el banco.',
    stat_desconocida: 'Esa estadística no existe.',
    sin_puntos: 'No te quedan puntos de experimentación.',
    al_tope: 'Esa estadística ya está al tope (+0,20).',
    fijado_desconocido: 'Ese plano fijado ya no existe.',
    cola_llena: 'La cola del taller está llena.',
    al_maximo: 'El taller ya está al máximo.',
    sin_creditos: 'No te llega el dinero.',
    no_tienes_esa_pieza: 'No tienes esa pieza.',
    no_hace_falta: 'Está entera: no hace falta repararla.',
    sin_componentes: 'Para reparar hace falta un componente cualquiera en el taller.',
    no_posado: 'Tienes que estar posado o a pie.',
    no_en_ciudad: 'Tienes que estar posado en una ciudad.',
    encargo_caducado: 'Ese encargo ya no está.',
    no_tienes_suficientes: 'No tienes suficientes de esa calidad.',
    precio_invalido: 'Precio no válido.',
    demasiadas_ofertas: 'Ya tienes 10 cosas a la venta.',
    no_tienes_ese_objeto: 'Ya no tienes eso.',
    ya_no_esta: 'Ya no está a la venta.',
    en_otra_ciudad: 'Eso se vende en otra ciudad',
    es_tuya: 'Es tuya: retírala si quieres.',
    elige_modelo: 'Elige qué modelo quieres fabricar.',
    modelo_no_es_de_ese_plano: 'Ese modelo no sale de este plano.',
    demasiados_muebles: 'Ya tienes 99 de ese modelo sin colocar.',
};
const texto = (m, extra) => (TEXTOS[m] || m || '') + (extra ? ': ' + extra : '');

function envia(socket, msg) {
    try { if (socket && socket.readyState === 1) socket.send(JSON.stringify(msg)); } catch (e) { /* cerrado */ }
}

function casaDe(ship) {
    return ship && ship.token ? ctx.Viviendas.deLJugador(ship.token) : null;
}

function sistemaDeCasa(casa) {
    const p = casa && ctx.ships.get(casa.planetId);
    return p ? p.systemId : null;
}

/** null si se puede fabricar ahora, o el motivo. */
function puedeFabricar(ship, casa) {
    if (!ship.token) return 'sin_sesion';
    if (!casa) return 'no_tienes_casa';
    const p = ctx.Almacen.puedeUsar(ship, casa, ctx.ships.get(casa.planetId));
    return p.ok ? null : p.motivo;
}

function nombreSistema(id) {
    const s = ctx.SOLAR_SYSTEMS && ctx.SOLAR_SYSTEMS[id];
    return (s && s.name) || String(id || '');
}

function guarda(ship) {
    ctx.guardaFichaDe(ship);
}

/** Recalcula los numeros de la nave (piezas montadas) y se lo dice al cliente. */
function recalcula(ship) {
    ctx.Naves.aplica(ship);
}

/** Mete consumibles en la mochila; lo que no cabe espera en el taller. */
function aMochila(ship, objeto, n) {
    const t = Taller.asegura(ship);
    if (!t.pendientes || typeof t.pendientes !== 'object') t.pendientes = {};
    t.pendientes[objeto] = (t.pendientes[objeto] || 0) + n;
    const inv = ctx.invDe(ship);
    let metido = false;
    for (const [id, k] of Object.entries(t.pendientes)) {
        const queda = ctx.Inventario.mete(inv, id, k);
        if (queda < k) metido = true;
        if (queda > 0) t.pendientes[id] = queda; else delete t.pendientes[id];
    }
    return metido;
}

/** Un mueble fabricado, al inventario de decoracion con su calidad. */
function aDecoracion(ship, item) {
    if (!DecoTienda.meteFabricada(ship, item.modelo, item.calidad)) {
        console.log('[TALLER] ' + ship.name + ': no cabe otro ' + item.modelo + ' en el inventario de decoración');
        return false;
    }
    return true;
}

function enviaDeco(socket, ship) {
    if (ctx.enviaInventarioDeco) ctx.enviaInventarioDeco(socket, ship);
}

/** Lo que pasa al terminar algo: actividad, hitos y la radio. */
function alFabricar(ship, casa, item) {
    if (!item) return;
    // Los hitos del piloto nuevo (novato.js).
    const hitoDe = { comp: 'primer_componente', pieza: 'primera_pieza', deco: 'primer_mueble' }[item.tipo];
    if (hitoDe) require('../novato').hito(ship, hitoDe);
    if (item.tipo === 'pieza') {
        Industria.anotaFabricacion(ship.token, ship.name, sistemaDeCasa(casa) || ship.systemId, item.modulo);
        if (item.calidad >= 0.8 && Industria.hito('pieza_maestra:' + item.plano, { piloto: ship.name, calidad: item.calidad })) {
            ctx.Radio.suceso('pieza_maestra', { piloto: ship.name,
                texto: 'un ' + item.nombre.toLowerCase() + ' de calidad ' + item.calidad.toFixed(2).replace('.', ',') },
                'pieza_maestra:' + item.plano);
        }
    }
}

function estadoTaller(ship) {
    const casa = casaDe(ship);
    Industria.recogeCaducadas(ship);
    return Taller.paraCliente(ship, casa);
}

function respondeTaller(socket, ship, r, extra = {}) {
    envia(socket, Object.assign({ type: 's_taller', ok: !!(r && r.ok), motivo: r && r.motivo ? texto(r.motivo, r.ranura) : '',
        credits: Math.floor(ship.credits || 0), estado: estadoTaller(ship) }, extra));
}

function lotesPara(ship) {
    const casa = casaDe(ship);
    if (!ship.speederLotes || typeof ship.speederLotes !== 'object') ship.speederLotes = {};
    Lotes.reconcilia(ship.speederLotes, ship.speederCarga || {});
    return {
        bodega: Lotes.paraCliente(Lotes.deNave(ship)),
        speeder: Lotes.paraCliente(ship.speederLotes),
        almacen: casa ? Lotes.paraCliente(ctx.Almacen.lotesDe(casa)) : {},
        nombres: Lotes.NOMBRES_ATRIBUTO,
    };
}

function ciudadDe(ship) {
    return ctx.landedCityOf(ship);
}


// ------------------------------------------------------------ mensajes

function atiende(data, ship, socket) {
    const tipo = data.type;
    if (tipo === 'c_lotes') {
        envia(socket, Object.assign({ type: 's_lotes' }, lotesPara(ship)));
        return true;
    }
    if (tipo.startsWith('c_taller')) {
        atiendeTaller(tipo, data, ship, socket);
        return true;
    }
    if (tipo === 'c_gremio' || tipo === 'c_gremio_entrega') {
        atiendeGremio(tipo, data, ship, socket);
        return true;
    }
    if (tipo.startsWith('c_mercado') || tipo === 'c_npc_vende') {
        atiendeMercado(tipo, data, ship, socket);
        return true;
    }
    return false;
}

function atiendeTaller(tipo, data, ship, socket) {
    if (!ship.token) return respondeTaller(socket, ship, { ok: false, motivo: 'sin_sesion' });
    const casa = casaDe(ship);
    const elegidas = Array.isArray(data.elegidas) ? data.elegidas.map((x) => String(x || '').slice(0, 80)) : [];
    let r = { ok: true };
    let extra = {};
    if (tipo === 'c_taller') {
        // Solo mirar.
    } else if (tipo === 'c_taller_empieza' || tipo === 'c_taller_serie') {
        const no = puedeFabricar(ship, casa);
        if (no) r = { ok: false, motivo: no };
        else if (tipo === 'c_taller_empieza') {
            const modelo = String(data.modelo || '').slice(0, 60);
            r = modelo && DecoTienda.cuantas(ship, modelo) >= Ajustes.valor('deco_por_pieza') ? { ok: false, motivo: 'demasiados_muebles' }
                : Taller.empieza(ship, casa, String(data.plano || ''), elegidas, modelo);
        }
        else r = Taller.serie(ship, casa, String(data.fijado || ''), Number(data.n) || 1, elegidas);
        if (r.ok) ctx.Viviendas.guarda();
        if (r.ok && tipo === 'c_taller_serie') extra.serie = r.hechos;
    } else if (tipo === 'c_taller_experimenta') {
        r = Taller.experimenta(ship, String(data.stat || ''));
        if (r.ok) extra.resultado = r.resultado, extra.stat = r.stat;
    } else if (tipo === 'c_taller_termina') {
        r = Taller.termina(ship, !!data.fijar, String(data.nombre || '').slice(0, 40));
        if (r.ok) {
            if (r.item.tipo === 'cons') aMochila(ship, r.item.objeto, r.item.n), ctx.enviaInventario(socket, ship);
            if (r.item.tipo === 'deco') aDecoracion(ship, r.item), enviaDeco(socket, ship);
            alFabricar(ship, casa, r.item);
            extra.item = (r.item.tipo === 'cons' || r.item.tipo === 'deco') ? r.item : Taller.itemParaCliente(r.item);
        }
    } else if (tipo === 'c_taller_abandona') {
        r = Taller.abandona(ship);
    } else if (tipo === 'c_taller_mejora') {
        const no = puedeFabricar(ship, casa);
        r = no ? { ok: false, motivo: no } : Taller.mejoraTaller(ship);
    } else if (tipo === 'c_taller_monta' || tipo === 'c_taller_desmonta' || tipo === 'c_taller_repara') {
        if (!ship.isLanded && !ship.isOnFoot) r = { ok: false, motivo: 'no_posado' };
        else {
            const id = String(data.pieza || '');
            r = tipo === 'c_taller_monta' ? Taller.monta(ship, id)
                : (tipo === 'c_taller_desmonta' ? Taller.desmonta(ship, id) : Taller.repara(ship, id));
            if (r.ok) recalcula(ship);
        }
    }
    if (r.ok && tipo !== 'c_taller') guarda(ship);
    respondeTaller(socket, ship, r, extra);
}

function atiendeGremio(tipo, data, ship, socket) {
    const ciudad = ciudadDe(ship);
    if (!ciudad) return envia(socket, { type: 's_gremio', ok: false, motivo: texto('no_en_ciudad'), tablon: [] });
    let r = { ok: true };
    if (tipo === 'c_gremio_entrega') {
        r = Industria.entregaGremio(ship, ciudad, String(data.id || ''), Array.isArray(data.ids) ? data.ids.map(String) : null);
        if (r.ok) {
            guarda(ship);
            ctx.IANave.evento(ship, 'venta', { creditos: r.pago });
            require('../novato').hito(ship, 'primer_gremio');
            if (r.plano) require('../novato').hito(ship, 'primer_plano');
            console.log(`[GREMIO] ${ship.name} entrega ${r.contrato.n} ${r.contrato.nombre} (${r.calidad}) en ${ciudad.name}: ${r.pago} cr` + (r.plano ? ' + plano ' + r.plano : ''));
            marcaSiToca(ship);
        }
    }
    envia(socket, { type: 's_gremio', ok: !!r.ok, motivo: r.ok ? '' : texto(r.motivo, r.tienes !== undefined ? r.tienes + ' de ' + r.faltan : ''),
        entrega: tipo === 'c_gremio_entrega' && r.ok ? { pago: r.pago, calidad: r.calidad, plano: r.plano, planoNombre: r.planoNombre } : null,
        ciudad: { id: ciudad.id, nombre: ciudad.name, role: ciudad.role },
        tablon: Industria.tablon(ciudad, ship.systemId), credits: Math.floor(ship.credits || 0),
        estado: estadoTaller(ship) });
}

function atiendeMercado(tipo, data, ship, socket) {
    const ciudad = ciudadDe(ship);
    let r = { ok: true };
    let extra = {};
    if (tipo !== 'c_mercado' && tipo !== 'c_mercado_retira' && !ciudad) r = { ok: false, motivo: 'no_en_ciudad' };
    else if (tipo === 'c_mercado_vende') {
        r = Industria.poneEnVenta(ship, ciudad, ship.systemId, String(data.item || ''), data.precio);
        if (r.ok) {
            recalcula(ship);
            console.log(`[MERCADO] ${ship.name} pone a la venta ${r.oferta.item.nombre} por ${r.oferta.precio} en ${ciudad.name}`);
        }
    } else if (tipo === 'c_mercado_compra') {
        r = Industria.compra(ship, ciudad, String(data.id || ''));
        if (r.ok) {
            const o = r.oferta;
            Comercio.abona(o.token, o.precio, 'Vendido en el mercado de ' + o.ciudadNombre + ': ' + o.item.nombre
                + ' a ' + (ship.name || 'un piloto') + ' por ' + o.precio + ' cr.');
            const vend = Comercio.conectado(o.token);
            if (vend) { Taller.anotaVenta(vend.ship, o.item); marcaSiToca(vend.ship); guarda(vend.ship); }
            console.log(`[MERCADO] ${ship.name} compra ${o.item.nombre} a ${o.nombre} por ${o.precio}`);
        }
    } else if (tipo === 'c_mercado_retira') {
        r = Industria.retira(ship, String(data.id || ''));
    } else if (tipo === 'c_npc_vende') {
        const t = Taller.asegura(ship);
        const item = t.inv.find((x) => x.id === String(data.item || ''));
        if (!item) r = { ok: false, motivo: 'no_tienes_ese_objeto' };
        else {
            const pago = Industria.precioNPC(item);
            Taller.quitaItem(ship, item.id);
            ship.credits = (ship.credits || 0) + pago;
            Taller.anotaVenta(ship, item);
            recalcula(ship);
            marcaSiToca(ship);
            extra.venta = { pago, nombre: item.nombre };
            ctx.IANave.evento(ship, 'venta', { creditos: pago });
        }
    }
    if (r.ok && tipo !== 'c_mercado') guarda(ship);
    envia(socket, Object.assign({ type: 's_mercado', ok: !!r.ok, motivo: r.ok ? '' : texto(r.motivo, r.ciudad),
        ciudad: ciudad ? { id: ciudad.id, nombre: ciudad.name } : null,
        ofertas: Industria.mercado(ship.systemId), mias: Industria.misOfertas(ship.token),
        npc: Taller.asegura(ship).inv.map((x) => ({ id: x.id, precio: Industria.precioNPC(x) })),
        credits: Math.floor(ship.credits || 0), estado: estadoTaller(ship) }, extra));
}

/** Cien piezas vendidas: marca de fabricante (una vez por piloto). */
function marcaSiToca(ship) {
    const t = Taller.asegura(ship);
    if ((t.vendidas || 0) >= 100 && !t.marca) {
        t.marca = true;
        if (Industria.hito('marca:' + ship.token, { piloto: ship.name })) {
            ctx.Radio.suceso('marca_fabricante', { piloto: ship.name }, 'marca:' + ship.token);
        }
    }
}

/** Un lote excepcional sondeado: a la radio (una vez por lote). */
function alSondear(ship, r) {
    if (!r || !r.ok || !r.lote || !r.lote.excepcional) return;
    const l = r.lote;
    if (!Industria.hito('lote:' + l.id, { piloto: ship.name })) return;
    const atr = (Lotes.NOMBRES_ATRIBUTO[l.excepcional] || l.excepcional).toLowerCase();
    ctx.Radio.suceso('lote_excepcional', { piloto: ship.name, sistema: nombreSistema(ship.systemId),
        texto: l.clase + ' «' + l.nombre + '», con una ' + atr + ' de ' + l.attr[l.excepcional] }, 'lote:' + l.id);
}


// ------------------------------------------------------------ cada segundo

const ULT = Symbol('industria');

function usoDe(ship, dt) {
    const u = ship[ULT] || (ship[ULT] = { escudo: ship.shield, blindaje: ship.armor, comb: ship.combustible });
    const uso = {};
    if (ship.isMining || ship.isMiningPlanet) uso.laser = dt;
    if (!ship.isLanded && !ship.isOnFoot && (ship.speed || 0) > 2) uso.motor = dt;
    if (Number.isFinite(u.escudo) && ship.shield < u.escudo - 0.01) uso.escudo = (u.escudo - ship.shield) * 2;
    if (Number.isFinite(u.blindaje) && ship.armor < u.blindaje - 0.01) uso.blindaje = (u.blindaje - ship.armor) * 4;
    if (Number.isFinite(u.comb) && ship.combustible < u.comb - 0.001) uso.deposito = (u.comb - ship.combustible) * 30;
    if ((ship.gasProf || 0) > Modulos.def('casco_presion').base) uso.casco_presion = dt * 2;
    u.escudo = ship.shield; u.blindaje = ship.armor; u.comb = ship.combustible;
    return uso;
}

function tick() {
    const ahora = Date.now();
    for (const ship of ctx.ships.values()) {
        if (!ship || !ship.token || ship.isNPC || ship.entityType === 'planet' || !ship.taller) continue;
        const c = Comercio.conectado(ship.token);
        if (!c || c.ship !== ship) continue;
        // La produccion en serie.
        const hechos = Taller.avanza(ship, ahora);
        if (hechos.length) {
            const casa = casaDe(ship);
            let mochila = false;
            let deco = false;
            for (const it of hechos) {
                if (it.tipo === 'cons') mochila = aMochila(ship, it.objeto, it.n) || mochila;
                if (it.tipo === 'deco') deco = aDecoracion(ship, it) || deco;
                alFabricar(ship, casa, it);
            }
            if (mochila) ctx.enviaInventario(c.socket, ship);
            if (deco) enviaDeco(c.socket, ship);
            guarda(ship);
            envia(c.socket, { type: 's_taller_aviso', hechos: hechos.map((x) => ({ nombre: x.nombre || (Taller.plano(x.plano) || {}).nombre, n: x.n || 1, calidad: x.calidad })),
                quedan: ship.taller.cola.length });
        }
        // El desgaste de lo montado.
        if (ship.isDestroyed) continue;
        const cambios = Taller.desgasta(ship, usoDe(ship, 1));
        if (cambios.length) {
            recalcula(ship);
            for (const ch of cambios) {
                envia(c.socket, { type: 's_taller_aviso', desgaste: ch.a, pieza: Taller.itemParaCliente(ch.pieza) });
                ctx.IANave.evento(ship, ch.a === 'averiada' ? 'pieza_averiada' : 'pieza_gastada', { pieza: ch.pieza.nombre });
            }
        }
    }
}

function arranca(c) {
    ctx = c;
    Lotes.arranca();
    Industria.arranca();
    // La tienda de modulos mira a los fabricantes del sistema (sin contar al que compra).
    Modulos.ponAndamiaje((ship, id) => Industria.andamiaje(ship.systemId, id, ship.token || ''));
    setInterval(() => {
        try { tick(); } catch (e) { console.error('[INDUSTRIA] tick:', e.stack || e.message); }
    }, 1000).unref();
}

module.exports = { arranca, atiende, alSondear, lotesPara, TEXTOS };
