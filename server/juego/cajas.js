/**
 * CAJAS DE CARGA: donde estan, quien las ve y las operaciones a pie.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */
const Ajustes = require('../ajustes');

let ctx;
let Almacen, Bodegas, Cajas, Contratos, DecoNave, DecoTienda, Economy, IANave, Mercado, Puestos, Refineria, Viviendas,
    equipoCarga, getGroundRadius, guardaFichaDe, recalculaKgCajas, ships, socketDe, wss;

// comercio.js se pide al usarlo: no es un trozo del servidor sino un modulo con su propio pegamento.
function Comercio() { return require('../comercio'); }

function conecta(c) {
    ctx = c;
    ({ Almacen, Bodegas, Cajas, Contratos, DecoNave, DecoTienda, Economy, IANave, Mercado, Puestos, Refineria, Viviendas,
    equipoCarga, getGroundRadius, guardaFichaDe, recalculaKgCajas, ships, socketDe, wss } = ctx);
}

// ============================================================
//  CAJAS DE CARGA: donde estan, quien las ve, y las operaciones a pie
// ============================================================

// A que distancia de la pose a pie se puede levantar o soltar una caja. Con
// holgura sobre el alcance del cliente (2,2 m) por la latencia de la pose.
const ALCANCE_CAJA = 4.0;
// Lo mas lejos de su nave que puede estar la ultima pose a pie de alguien que
// esta colocando cajas en la bodega (dentro de la propia nave no se manda
// pose: la ultima es la de fuera, junto a la escotilla o el porton).
const ALCANCE_NAVE = 45.0;

function puestoPorId(id) {
    for (const e of ships.values()) {
        if (e.entityType !== 'planet' || !e.puestos) continue;
        const p = e.puestos.find((q) => q.id === id);
        if (p) return { puesto: p, planeta: e };
    }
    return null;
}

function planetaPorId(id) {
    const e = ships.get(id);
    return e && e.entityType === 'planet' ? e : null;
}

/** Sistema en el que esta una caja (para saber a quien avisar), o ''. */
/** La nave (a los mandos, no pasajeros) de ese piloto, o null. */
function naveDeToken(token) {
    if (!token) return null;
    for (const s of ships.values()) {
        if (s.token === token && s.entityType !== 'pasajero') return s;
    }
    return null;
}

/**
 * Una caja tal como la ve `tokenQueMira`. Las de una bodega llevan ademas
 * el id de la nave (`naveId`): el cliente las dibuja en la bodega del casco
 * que vuela, la propia y las de los demas (ShipController, "CARGA").
 */
function cajaParaCliente(caja, tokenQueMira) {
    const d = Cajas.paraCliente(caja, tokenQueMira);
    if (d.ubicacion.tipo === 'bodega') {
        const nave = naveDeToken(caja.ubicacion.token);
        if (nave) d.ubicacion.naveId = nave.id;
    }
    return d;
}

function sistemaDeCaja(caja) {
    const u = caja.ubicacion;
    // En una bodega: donde este esa nave (la ven los del sistema).
    if (u.tipo === 'bodega') {
        const nave = naveDeToken(u.token);
        return nave ? nave.systemId : '';
    }
    if (u.tipo === 'muelle' || u.tipo === 'entregada') {
        const r = puestoPorId(u.puestoId);
        return r ? r.planeta.systemId : '';
    }
    if (u.tipo === 'suelo') {
        const pl = planetaPorId(u.planetId);
        return pl ? pl.systemId : '';
    }
    return '';
}

/** Posicion en el mundo de una caja del muelle o del suelo, o null. */
function posCajaMundo(caja) {
    const u = caja.ubicacion;
    if (u.tipo === 'muelle') {
        const r = puestoPorId(u.puestoId);
        const m = r && Puestos.modelo(r.puesto);
        const ran = m && m.ranuras[u.ranura - 1];
        if (!ran) return null;
        let y = ran.pos[1];
        if (u.nivel > 0) {
            const debajo = Cajas.enMuelle(u.puestoId).find((c) => c.ubicacion.ranura === u.ranura && c.ubicacion.nivel === 0);
            y += debajo ? Bodegas.medidas(debajo.talla)[1] : 0.8;
        }
        const q = Puestos.aPlaneta(r.puesto, ran.pos[0], y, ran.pos[2]);
        return { x: r.planeta.x + q.x, y: r.planeta.y + q.y, z: r.planeta.z + q.z };
    }
    if (u.tipo === 'suelo') {
        const pl = planetaPorId(u.planetId);
        if (!pl) return null;
        return { x: pl.x + u.nx * u.r, y: pl.y + u.ny * u.r, z: pl.z + u.nz * u.r };
    }
    return null;
}

function distPie(ship, p) {
    return Math.hypot((ship.footX || 0) - p.x, (ship.footY || 0) - p.y, (ship.footZ || 0) - p.z);
}

/** Las cajas que le interesan a este piloto: las suyas y las de los muelles y suelos de su sistema. */
function cajasVisibles(ship) {
    const out = [];
    for (const c of Cajas.vivas()) {
        const u = c.ubicacion;
        const propia = (u.tipo === 'mano' || u.tipo === 'bodega') && u.token === ship.token;
        // Las de las bodegas ajenas tambien, si esa nave esta en el sistema:
        // por su rampa abierta se ve lo que lleva.
        if (propia || ((u.tipo === 'muelle' || u.tipo === 'suelo' || u.tipo === 'bodega')
                && sistemaDeCaja(c) === ship.systemId)) {
            out.push(cajaParaCliente(c, ship.token));
        }
    }
    return out;
}

function enviaCajas(socket, ship) {
    if (!ship.token) return;
    socket.send(JSON.stringify({ type: 's_cajas', cajas: cajasVisibles(ship) }));
    anunciaBodega(socket, ship);
    // Y como va su refineria: la cola sigue ahi aunque se haya desconectado.
    if (Refineria.defDe(ship)) {
        socket.send(JSON.stringify(Object.assign({ type: 's_refineria' },
            Refineria.paraCliente(ship, !!cajaEnBandeja(ship)))));
    }
}

/**
 * La otra mitad de enviaCajas: este piloto acaba de llegar al sistema (entra
 * al juego o salta) y los que ya estaban no saben lo que lleva en la bodega
 * -difundeCaja solo avisa cuando una caja se mueve-. Sin esto, la carga de
 * un compañero que entra con la bodega llena no se veia por su rampa.
 */
function anunciaBodega(socket, ship) {
    const cajas = Cajas.enBodega(ship.token);
    if (!cajas.length || !ship.systemId) return;
    for (const cliente of wss.clients) {
        if (cliente === socket || cliente.readyState !== 1 || !cliente.token) continue;
        if (cliente.token === ship.token || cliente.playerSystemId !== ship.systemId) continue;
        for (const c of cajas) {
            cliente.send(JSON.stringify({ type: 's_caja_cambio', caja: cajaParaCliente(c, cliente.token) }));
        }
    }
}

/**
 * Avisa del nuevo estado de una caja a quien le importe: su dueño siempre, y
 * los que estan en el sistema si esta en un muelle, en el suelo o en la
 * bodega de una nave de alli (la ven).
 */
function difundeCaja(caja, sistemaExtra) {
    const sistema = sistemaDeCaja(caja) || sistemaExtra || '';
    for (const cliente of wss.clients) {
        if (cliente.readyState !== 1 || !cliente.token) continue;
        if (cliente.token !== caja.token && cliente.token !== caja.ubicacion.token
            && cliente.playerSystemId !== sistema) continue;
        cliente.send(JSON.stringify({ type: 's_caja_cambio', caja: cajaParaCliente(caja, cliente.token) }));
    }
}

/** ¿Hay otra caja apoyada encima de esta en la bodega? */
function tieneEncimaEnBodega(caja, token) {
    const u = caja.ubicacion;
    const r = Bodegas.aabb(caja.talla, u.x, u.y, u.z, Bodegas.normalizaGiro(u.giro));
    return Cajas.enBodega(token).some((o) => {
        if (o.id === caja.id) return false;
        const q = Bodegas.aabb(o.talla, o.ubicacion.x, o.ubicacion.y, o.ubicacion.z, Bodegas.normalizaGiro(o.ubicacion.giro));
        return Math.abs(q.minY - r.maxY) < 0.02 && q.minX < r.maxX - 0.01 && q.maxX > r.minX + 0.01
            && q.minZ < r.maxZ - 0.01 && q.maxZ > r.minZ + 0.01;
    });
}

function posadaOAparcada(ship) {
    return ship.isLanded || ship.isParked || process.env.NAVES_TEST_POSADO === '1';
}

/** Levantar una caja (del muelle, del suelo o de la propia bodega). */
function cogeCaja(ship, id) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_a_pie' };
    if (Cajas.enMano(ship.token)) return { ok: false, motivo: 'manos_ocupadas' };
    const caja = Cajas.get(id);
    if (!caja) return { ok: false, motivo: 'caja_desconocida' };
    // La de un compañero de escuadron, del mismo contrato, tambien se puede cargar.
    const deEscuadron = caja.token && caja.token !== ship.token && Contratos.puedeCargar(caja, ship.token);
    if (caja.token && caja.token !== ship.token && !deEscuadron) return { ok: false, motivo: 'no_es_tuya' };
    // Ofrecida en un intercambio: no se mueve hasta que se cierre o se cancele.
    if (Comercio().bloqueada(id)) return { ok: false, motivo: 'en_intercambio' };
    // En el muelle esperando a un transportista (encargo publicado): primero hay que retirarlo.
    if (caja.contratoId && Contratos.encargoPublicado(caja.contratoId)) return { ok: false, motivo: 'publicada' };
    if (caja.talla === 'L' && !ship.transpaleta) return { ok: false, motivo: 'demasiado_pesada' };
    const u = caja.ubicacion;
    let lugar = '';
    if (u.tipo === 'muelle' || u.tipo === 'suelo') {
        const p = posCajaMundo(caja);
        if (!p || distPie(ship, p) > Ajustes.valor('cajas_alcance')) return { ok: false, motivo: 'lejos' };
        if (u.tipo === 'muelle' && u.nivel === 0 && Cajas.enMuelle(u.puestoId).some(
            (c) => c.ubicacion.ranura === u.ranura && c.ubicacion.nivel === 1)) {
            return { ok: false, motivo: 'tiene_encima' };
        }
        lugar = u.puestoId || u.planetId || '';
    } else if (u.tipo === 'bodega') {
        if (u.token !== ship.token) return { ok: false, motivo: 'no_es_tuya' };
        if (deEscuadron) return { ok: false, motivo: 'no_es_tuya' };
        if (!posadaOAparcada(ship)) return { ok: false, motivo: 'en_vuelo' };
        // La de la bandeja de la refineria la sujeta la bandeja, no una correa.
        if (u.amarrada && !Refineria.enBandeja(caja)) return { ok: false, motivo: 'amarrada' };
        // Recien salida de la refineria, al rojo: hay que esperar a que se enfrie.
        if (Refineria.enBandeja(caja) && Refineria.calienteRestante(ship) > 0) {
            return { ok: false, motivo: 'caliente', segundos: Math.ceil(Refineria.calienteRestante(ship)) };
        }
        if (tieneEncimaEnBodega(caja, ship.token)) return { ok: false, motivo: 'tiene_encima' };
        lugar = 'bodega';
    } else {
        return { ok: false, motivo: 'no_esta_ahi' };
    }
    const previa = Object.assign({}, u);
    const r = Cajas.mueve(id, ['muelle', 'suelo', 'bodega'], { tipo: 'mano', token: ship.token, previa },
        u.tipo === 'bodega' ? 'descargada' : 'recogida', lugar);
    if (r.ok && deEscuadron) Cajas.actualiza(id, { token: ship.token }, null, '');
    if (r.ok && u.tipo === 'bodega') recalculaKgCajas(ship);
    return r;
}

/** Soltar la caja en brazos en el suelo, fuera de la nave, en (x, y, z) del mundo. */
function sueltaCaja(ship, x, y, z, giro) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const caja = Cajas.enMano(ship.token);
    if (!caja) return { ok: false, motivo: 'nada_en_mano' };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_a_pie' };
    if (![x, y, z].every(Number.isFinite)) return { ok: false, motivo: 'posicion_invalida' };
    const punto = { x, y, z };
    if (distPie(ship, punto) > Ajustes.valor('cajas_alcance')) return { ok: false, motivo: 'lejos' };
    let planeta = null;
    for (const e of ships.values()) {
        if (e.entityType !== 'planet' || e.systemId !== ship.systemId) continue;
        const d = Math.hypot(x - e.x, y - e.y, z - e.z);
        if (Math.abs(d - (e.radius || 7000)) < 1500) { planeta = e; break; }
    }
    if (!planeta) return { ok: false, motivo: 'sin_suelo' };
    const dx = x - planeta.x, dy = y - planeta.y, dz = z - planeta.z;
    const d = Math.hypot(dx, dy, dz);
    const nx = dx / d, ny = dy / d, nz = dz / d;
    const r = getGroundRadius(planeta, nx, ny, nz);
    if (Math.abs(d - r) > 2.5) return { ok: false, motivo: 'sin_suelo' };
    const puesto = Puestos.puestoEnDireccion(planeta.puestos, nx, ny, nz);
    // MINERAL REFINADO en cualquier bahia de entrega de un puesto: se vende
    // ahi mismo, con un plus por haberlo traido a mano.
    if (puesto && Cajas.esRefinado(caja)) {
        const l = Puestos.aLocal(puesto, dx, dy, dz);
        const m = Puestos.modelo(puesto);
        const bahia = m.bahias.find((b) => Math.abs(l.x - b.centro[0]) <= b.ancho / 2 && Math.abs(l.z - b.centro[2]) <= b.fondo / 2);
        if (bahia) return vendeRefinadoEnPuesto(ship, caja, puesto, bahia);
    }
    // ¿En una bahia de entrega? Si es el destino de su contrato y la bahia
    // indicada, se ENTREGA; en otra bahia del destino, se avisa.
    if (puesto && (caja.contratoId || caja.rescate) && caja.destino === puesto.id) {
        const l = Puestos.aLocal(puesto, dx, dy, dz);
        const m = Puestos.modelo(puesto);
        const bahia = m.bahias.find((b) => Math.abs(l.x - b.centro[0]) <= b.ancho / 2 && Math.abs(l.z - b.centro[2]) <= b.fondo / 2);
        if (bahia && caja.rescate) {
            const pago = Contratos.recompensaRescate(caja);
            const r = Cajas.mueve(caja.id, 'mano', { tipo: 'entregada', puestoId: puesto.id, bahia: bahia.n, t: Date.now() },
                'rescatada y entregada', puesto.id, { token: ship.token });
            if (r.ok) {
                ship.credits = (ship.credits || 0) + pago;
                r.rescate = pago;
                guardaFichaDe(ship);
            }
            return r;
        }
        if (bahia) {
            const v = Contratos.puedeEntregar(caja, puesto.id, bahia.n);
            if (!v.ok) return { ok: false, motivo: v.motivo, bahia: v.bahia || 0 };
            const r = Cajas.mueve(caja.id, 'mano', { tipo: 'entregada', puestoId: puesto.id, bahia: bahia.n, t: Date.now() },
                'entregada', puesto.id + ' · Almacén ' + bahia.n, { token: ship.token });
            if (r.ok) {
                r.entrega = Contratos.anotaEntrega(r.caja, puesto, ship.token);
                // Un encargo de otro piloto: la caja es suya y le espera en el
                // muelle del destino (la de una empresa se la queda el puesto).
                const c = r.entrega && r.entrega.contrato;
                if (c && c.deJugador) r.caja = cajaAlMuelle(caja.id, 'entregada', puesto.id, c.cliente, 'en el muelle, para su dueño') || r.caja;
            }
            return r;
        }
    }
    return Cajas.mueve(caja.id, 'mano', {
        tipo: 'suelo', planetId: planeta.id, nx, ny, nz, r, giro: Number.isFinite(giro) ? giro : 0,
        puestoId: puesto ? puesto.id : '',
    }, 'soltada', puesto ? puesto.id : planeta.id, { token: ship.token });
}

/** Colocar la caja en brazos en la bodega de la propia nave. */
function colocaCajaEnBodega(ship, x, z, giro) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const caja = Cajas.enMano(ship.token);
    if (!caja) return { ok: false, motivo: 'nada_en_mano' };
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_a_pie' };
    if (!posadaOAparcada(ship)) return { ok: false, motivo: 'en_vuelo' };
    // Aparcada en pleno vuelo no hay "fuera": el piloto a pie solo puede
    // estar dentro de su nave, y la pose que mando al levantarse es la de la
    // nave tal como la pintaba su cliente, que a cierta velocidad va decenas
    // de metros por detras de la del servidor. Posada, en cambio, si se
    // puede estar lejos, en el muelle o en otro sitio: ahi se mira.
    const enVuelo = ship.isParked && !ship.isLanded;
    if (!enVuelo && Math.hypot((ship.footX || 0) - ship.x, (ship.footY || 0) - ship.y, (ship.footZ || 0) - ship.z) > Ajustes.valor('cajas_alcance_nave')
        && process.env.NAVES_TEST_POSADO !== '1') {
        return { ok: false, motivo: 'lejos_de_la_nave' };
    }
    const v = Bodegas.validaCaja(ship, Cajas.enBodega(ship.token), caja, x, z, giro);
    if (!v.ok) return v;
    if (caja.categoria === 'peligrosa' && v.zona !== 'contencion' && !equipoCarga(ship).bodegaEstanca) {
        return { ok: false, motivo: 'requiere_contencion' };
    }
    const r = Cajas.mueve(caja.id, 'mano', {
        tipo: 'bodega', token: ship.token, x: v.x, y: v.y, z: v.z, giro: v.giro, zona: v.zona,
        amarrada: false, anclaje: null,
    }, 'cargada', v.zona, { token: ship.token });
    if (r.ok) {
        recalculaKgCajas(ship);
        IANave.evento(ship, 'carga_cargada');
    }
    return r;
}

/**
 * Estibar sin apuntar: la caja en brazos va al mejor hueco de la bodega
 * (Bodegas.buscaHueco), con las mismas comprobaciones que colocarla a mano.
 * Para cargar un contrato entero sin ir caja a caja hasta el fondo.
 */
function estibaCaja(ship) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const caja = Cajas.enMano(ship.token);
    if (!caja) return { ok: false, motivo: 'nada_en_mano' };
    const sitio = sitioEnBodega(ship, caja, Cajas.enBodega(ship.token));
    if (!sitio.ok) return sitio;
    return colocaCajaEnBodega(ship, sitio.x, sitio.z, sitio.giro);
}

/**
 * A que zonas de la bodega de `ship` puede ir `caja`, por orden, y que se
 * dice si no cabe en ninguna. La peligrosa, en contencion (salvo con la
 * bodega entera estanca); la refrigerada, en el frigorifico (salvo con la
 * bodega entera fria: fuera se calienta y se estropea); el resto, en la
 * bodega, y en los compartimentos solo si ya no cabe.
 */
function ordenZonas(ship, caja) {
    const eq = equipoCarga(ship);
    if (caja.categoria === 'peligrosa' && !eq.bodegaEstanca) {
        return { orden: [(z) => z.tipo === 'contencion'], sinSitio: 'requiere_contencion' };
    }
    if (caja.categoria === 'refrigerada' && !eq.bodegaFria) {
        return { orden: [(z) => z.tipo === 'refrigerado'], sinSitio: 'frigorifico_lleno' };
    }
    if (caja.categoria === 'refrigerada') return { orden: [(z) => z.tipo === 'refrigerado', null], sinSitio: 'bodega_llena' };
    return { orden: [(z) => z.tipo === 'bodega', null], sinSitio: 'bodega_llena' };
}

/**
 * El mejor sitio para `caja` en la bodega de `ship` si dentro estan
 * `enBodega`, SIN colocarla: {ok, x, y, z, giro, zona} o {ok:false, motivo}.
 * Lo usan la estiba automatica, el intercambio entre pilotos (que mira
 * antes de mover nada si todo cabe) y el traspaso a una bodega ajena.
 */
function sitioEnBodega(ship, caja, enBodega) {
    const kg = enBodega.reduce((t, c) => t + (c.id === caja.id ? 0 : (c.kg || 0)), caja.kg || 0);
    if (kg > Bodegas.pesoMax(ship) + 1e-6) return { ok: false, motivo: 'bodega_sin_peso' };
    const { orden, sinSitio } = ordenZonas(ship, caja);
    for (const zonaValida of orden) {
        const hueco = Bodegas.buscaHueco(ship, enBodega, caja, zonaValida);
        if (hueco) return hueco;
    }
    return { ok: false, motivo: sinSitio };
}

/**
 * Deja una caja en el muelle de `puestoId` a nombre de `token` (y ya sin
 * contrato): un encargo entregado, devuelto o caducado. Si los pales estan
 * llenos se pone encima, que una caja de un piloto no se pierde por eso.
 */
function cajaAlMuelle(id, desde, puestoId, token, suceso) {
    const r = puestoPorId(puestoId);
    const m = r && Puestos.modelo(r.puesto);
    const n = m ? m.ranuras.length : 1;
    const hueco = Cajas.ranuraLibre(puestoId, n)
        || { ranura: 1 + (Cajas.enMuelle(puestoId).length % n), nivel: 2 };
    const mv = Cajas.mueve(id, desde, { tipo: 'muelle', puestoId, ranura: hueco.ranura, nivel: hueco.nivel },
        suceso, puestoId);
    if (!mv.ok) return null;
    return Cajas.actualiza(id, { token, contratoId: '' }, null, '');
}

/**
 * La nave de este piloto era de una clase retirada (naves.js) y acaba de
 * pasar a la Freelancer: sus cajas estaban colocadas en la bodega de la
 * otra nave, asi que se reacomodan en esta (Bodegas.buscaHueco, sin mirar
 * el peso: lo que ya llevaba no se tira) y se le avisa.
 */
function migraNaveRetirada(ship, socket) {
    const m = ship.naveRetirada;
    if (!m) return;
    delete ship.naveRetirada;
    const puestas = [];
    let sinSitio = 0;
    for (const c of Cajas.enBodega(ship.token)) {
        const h = Bodegas.buscaHueco(ship, puestas, c, null, { sinPeso: true });
        if (!h) { sinSitio++; continue; }
        Cajas.ajustaUbicacion(c.id, { x: h.x, y: h.y, z: h.z, giro: h.giro, zona: h.zona, amarrada: false, anclaje: null },
            'reacomodada', h.zona, Date.now(), false);
        puestas.push(Cajas.get(c.id));
    }
    Cajas.guarda();
    recalculaKgCajas(ship);
    // La decoracion estaba en las salas de la otra nave: lo que no quepa en
    // la Freelancer vuelve al inventario, para colocarlo de nuevo.
    let deco = 0;
    for (const o of (Array.isArray(ship.decoNave) ? ship.decoNave.slice() : [])) {
        if (DecoNave.valida(ship, o.tipo, o.x, o.y, o.z, o.giro, o.id).ok) continue;
        DecoNave.quita(ship, o.id);
        DecoTienda.devuelve(ship, o.tipo, o.cal);
        deco++;
    }
    guardaFichaDe(ship);
    console.log(`[NAVES] ${ship.name}: ${m.nombre} retirado -> Cendal Laborer, +${m.precio} cr, ${puestas.length} cajas reacomodadas`
        + (sinSitio ? `, ${sinSitio} sin sitio` : '') + (deco ? `, ${deco} piezas de decoracion al inventario` : ''));
    if (socket) {
        socket.send(JSON.stringify({ type: 's_contrato_evento', tipo: 'nave_retirada',
            texto: `Tu ${m.nombre} se ha retirado del servicio: ahora vuelas una Cendal Laborer y te devolvemos `
                + `${m.precio} créditos para mejorarla en el astillero.`
                + (puestas.length ? ` Tu carga (${puestas.length} ${puestas.length === 1 ? 'caja' : 'cajas'}) está en su bodega.` : '')
                + (deco === 1 ? ' Una pieza de decoración ha vuelto a tu inventario.'
                    : (deco ? ` ${deco} piezas de decoración han vuelto a tu inventario.` : '')) }));
    }
}

// ============================================================
//  REFINERIA DE A BORDO (refineria.js): cola, bandeja y venta
// ============================================================

// Lo que paga un puesto por el mineral: segun a que se dedica (el papel de
// ciudad al que mas se parece), con su oferta local.
const ROL_DE_PUESTO = {
    puerto_industrial: 'refineria', deposito: 'refineria', colonia: 'avanzada',
    investigacion: 'puerto', avanzado: 'avanzada',
};
function preciosDePuesto(puesto, ahora = Date.now()) {
    const tabla = Economy.priceTable(ROL_DE_PUESTO[puesto.tipo] || 'puerto');
    const out = {};
    for (const ore of Economy.ORE_TYPES) {
        out[ore] = Math.max(1, Math.round(tabla[ore] * Mercado.modificador(puesto.id, ore, ahora)));
    }
    return out;
}

function vendeRefinadoEnPuesto(ship, caja, puesto, bahia) {
    const ahora = Date.now();
    const total = Economy.valorRefinado(caja, preciosDePuesto(puesto, ahora), Ajustes.valor('entrega_a_mano'));
    const r = Cajas.mueve(caja.id, 'mano', { tipo: 'vendida', puestoId: puesto.id, bahia: bahia.n, t: ahora },
        'vendida', puesto.id + ' · Almacén ' + bahia.n, { token: ship.token });
    if (!r.ok) return r;
    ship.credits = (ship.credits || 0) + total;
    Mercado.registraVenta(puesto.id, caja.mineral, caja.unidades || 0, ahora);
    Mercado.guarda();
    guardaFichaDe(ship);
    r.venta = { total, nombre: caja.nombre, lugar: puesto.nombre || puesto.id, creditos: Math.floor(ship.credits) };
    return r;
}

function cajaEnBandeja(ship) {
    return Cajas.enBodega(ship.token).find((c) => Refineria.enBandeja(c)) || null;
}

function enviaRefineria(ship, extra = {}) {
    const s = socketDe(ship);
    if (!s) return;
    s.send(JSON.stringify(Object.assign({ type: 's_refineria' },
        Refineria.paraCliente(ship, !!cajaEnBandeja(ship)), extra)));
}

/** El piloto pulsa "Refinar". */
function refinaBodega(ship) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const antes = Object.assign({}, ship.cargoHold || {});
    const r = Refineria.refina(ship);
    // Lo que ha entrado en la tolva, por mineral: el cliente lo ve caer.
    const entra = {};
    if (r.ok) {
        console.log(`[REFINERIA] ${ship.name}: ${r.hechas} cajas a la cola` + (r.sinPeso ? ' (falta peso para el resto)' : ''));
        for (const [m, v] of Object.entries(antes)) {
            const d = (v || 0) - ((ship.cargoHold || {})[m] || 0);
            if (d > 0) entra[m] = d;
        }
        guardaFichaDe(ship);
        // Arrancar el horno en frio es un momento; añadir a una cola en marcha, no.
        if (r.arranca) IANave.evento(ship, 'refino_inicio');
    }
    enviaRefineria(ship, { ok: !!r.ok, motivo: r.motivo || (r.sinPeso ? 'bodega_sin_peso' : ''), hechas: r.hechas || 0,
        arranca: !!r.arranca, entra });
    return r;
}

/** El boton rojo: purgar la refineria recalentada. */
function purgaRefineria(ship) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const r = Refineria.purga(ship);
    if (r.ok) {
        guardaFichaDe(ship);
        IANave.evento(ship, 'refino_purga');
    }
    enviaRefineria(ship, { purga: !!r.ok, motivo: r.motivo || '' });
    return r;
}

/** Cada tick, por piloto: si la maquina tiene una caja hecha y la bandeja esta libre, sale. */
function tickRefineria(ship) {
    const st = ship.refineria;
    if (!st || !Array.isArray(st.cola) || !st.cola.length || !ship.token) return;
    const def = Refineria.defDe(ship);
    if (!def) return;
    const enBandeja = cajaEnBandeja(ship);
    const estabaRecalentada = !!st.recalentada;
    const mineral = Refineria.tick(ship, !enBandeja);
    if (!mineral) {
        if (st.recalentada && !estabaRecalentada) {
            // Demasiado tiempo con la caja hecha esperando: se para hasta la purga.
            console.log(`[REFINERIA] ${ship.name}: recalentada`);
            guardaFichaDe(ship);
            enviaRefineria(ship, { recalento: true });
            IANave.evento(ship, 'refino_recalentado');
            return;
        }
        // La caja esta hecha y espera a que se vacie la bandeja: se avisa una vez.
        if (enBandeja && !st.avisadaEspera && Refineria.paraCliente(ship, true).esperando) {
            st.avisadaEspera = true;
            enviaRefineria(ship);
            IANave.evento(ship, 'refino_bandeja');
        }
        return;
    }
    st.avisadaEspera = false;
    const [x, z] = def.salida;
    const ua = st.ultimaAttr;
    st.ultimaAttr = null;
    const attr = ua && ua.attr ? Object.assign({}, ua.attr, { pur: Math.min(1000, Math.round((ua.attr.pur || 0) * 1.1)) }) : null;
    const caja = Cajas.crea({ producto: Cajas.productoRefinado(mineral), token: ship.token, origen: 'refinería',
        attr, lote: ua ? ua.lote : '' }, {
        tipo: 'bodega', token: ship.token, x, y: Bodegas.SUELO, z, giro: 0, zona: Refineria.ZONA_SALIDA,
        amarrada: true, anclaje: null,
    });
    recalculaKgCajas(ship);
    difundeCaja(caja, ship.systemId);
    guardaFichaDe(ship);
    enviaRefineria(ship, { salio: caja.id });
    IANave.evento(ship, st.cola.length ? 'refino_caja' : 'refino_listo');
}

/**
 * En el mercado de una ciudad: vende todas las cajas de refinado de la
 * bodega (y la que lleve en brazos) con la tabla `precios` de esa ciudad.
 */
function vendeRefinadoEnCiudad(ship, ciudad, precios) {
    const cajas = Cajas.enBodega(ship.token).filter((c) => Cajas.esRefinado(c));
    const mano = Cajas.enMano(ship.token);
    if (mano && Cajas.esRefinado(mano)) cajas.push(mano);
    if (!cajas.length) return { ok: false, reason: 'No llevas cajas de mineral refinado.' };
    const ahora = Date.now();
    const lineas = {};
    let total = 0;
    for (const c of cajas) {
        const v = Economy.valorRefinado(c, precios);
        const r = Cajas.mueve(c.id, ['bodega', 'mano'], { tipo: 'vendida', ciudadId: ciudad.id, t: ahora },
            'vendida', ciudad.name || ciudad.id, { token: ship.token });
        if (!r.ok) continue;
        total += v;
        const l = lineas[c.mineral] || (lineas[c.mineral] = { ore: c.mineral, cajas: 0, cantidad: 0, total: 0, refinado: true });
        l.cajas++;
        l.cantidad += c.unidades || 0;
        l.total += v;
        difundeCaja(r.caja, ship.systemId);
    }
    if (!total) return { ok: false, reason: 'No llevas cajas de mineral refinado.' };
    ship.credits = (ship.credits || 0) + total;
    recalculaKgCajas(ship);
    return { ok: true, total, desglose: Object.values(lineas) };
}

/** Las cajas de refinado que lleva el piloto, por mineral (para el panel del mercado). */
function refinadoQueLleva(ship) {
    const out = {};
    const cajas = Cajas.enBodega(ship.token).filter((c) => Cajas.esRefinado(c));
    const mano = Cajas.enMano(ship.token);
    if (mano && Cajas.esRefinado(mano)) cajas.push(mano);
    for (const c of cajas) {
        const l = out[c.mineral] || (out[c.mineral] = { cajas: 0, unidades: 0 });
        l.cajas++;
        l.unidades += c.unidades || 0;
    }
    return out;
}

// ------------------------------------------------------------ almacen de la casa

/** Las cajas guardadas en casa, como las ve su dueño. */
function cajasDeCasa(casa, token) {
    return casa ? Cajas.enCasa(casa.id).map((c) => cajaParaCliente(c, token)) : [];
}

function permisoCasa(ship) {
    const casa = Viviendas.deLJugador(ship.token);
    if (!casa) return { ok: false, motivo: 'no_tienes_casa' };
    const p = Almacen.puedeUsar(ship, casa, ships.get(casa.planetId));
    return p.ok ? { ok: true, casa } : p;
}

/** La caja en brazos, al almacen de la casa. Solo mineral refinado. */
function cajaACasa(ship) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const caja = Cajas.enMano(ship.token);
    if (!caja) return { ok: false, motivo: 'nada_en_mano' };
    if (!Cajas.esRefinado(caja)) return { ok: false, motivo: 'solo_refinado' };
    const p = permisoCasa(ship);
    if (!p.ok) return p;
    if (Cajas.enCasa(p.casa.id).length >= Ajustes.valor('almacen_cajas')) return { ok: false, motivo: 'casa_llena' };
    const r = Cajas.mueve(caja.id, 'mano', { tipo: 'casa', token: ship.token, casaId: p.casa.id },
        'guardada en casa', p.casa.id, { token: ship.token });
    if (r.ok) r.casa = p.casa;
    return r;
}

/** Una caja del almacen de la casa, a los brazos. */
function cajaDeCasa(ship, id) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (Cajas.enMano(ship.token)) return { ok: false, motivo: 'manos_ocupadas' };
    const p = permisoCasa(ship);
    if (!p.ok) return p;
    const caja = Cajas.get(id);
    if (!caja || caja.ubicacion.tipo !== 'casa' || caja.ubicacion.casaId !== p.casa.id) return { ok: false, motivo: 'no_esta_ahi' };
    const r = Cajas.mueve(id, 'casa', { tipo: 'mano', token: ship.token, previa: Object.assign({}, caja.ubicacion) },
        'sacada de casa', p.casa.id, { token: ship.token });
    if (r.ok) r.casa = p.casa;
    return r;
}

/** Amarrar (o soltar) una caja de la bodega al anclaje mas cercano. */
function amarraCaja(ship, id, poner) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const caja = Cajas.get(id);
    if (!caja || caja.ubicacion.tipo !== 'bodega' || caja.ubicacion.token !== ship.token) {
        return { ok: false, motivo: 'no_esta_ahi' };
    }
    if (!ship.isOnFoot) return { ok: false, motivo: 'no_a_pie' };
    if (Refineria.enBandeja(caja)) return { ok: false, motivo: 'en_bandeja' };
    if (poner) {
        const a = Bodegas.anclajeCercano(ship, caja.ubicacion.x, caja.ubicacion.z);
        if (!a || a.d > 1.6) return { ok: false, motivo: 'sin_anclaje' };
        Cajas.ajustaUbicacion(id, { amarrada: true, anclaje: [a.x, a.z] }, 'amarrada', 'bodega');
    } else {
        Cajas.ajustaUbicacion(id, { amarrada: false, anclaje: null }, 'desamarrada', 'bodega');
    }
    return { ok: true, caja: Cajas.get(id) };
}

module.exports = {
    conecta, puestoPorId, planetaPorId, naveDeToken, cajaParaCliente, sistemaDeCaja, posCajaMundo,
    distPie, cajasVisibles, enviaCajas, anunciaBodega, difundeCaja, tieneEncimaEnBodega, posadaOAparcada,
    cogeCaja, sueltaCaja, colocaCajaEnBodega, estibaCaja, sitioEnBodega, ordenZonas, cajaAlMuelle, migraNaveRetirada, amarraCaja,
    preciosDePuesto, cajaEnBandeja, enviaRefineria, refinaBodega, purgaRefineria, tickRefineria, vendeRefinadoEnCiudad,
    refinadoQueLleva, cajasDeCasa, cajaACasa, cajaDeCasa,
    get ALCANCE_CAJA() { return Ajustes.valor('cajas_alcance'); },
    get ALCANCE_NAVE() { return Ajustes.valor('cajas_alcance_nave'); },
};
