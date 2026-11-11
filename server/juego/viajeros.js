/**
 * VIAJEROS: el transporte de pasajeros en el mundo (server/viajeros.js).
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 *
 * Aqui se cuenta lo que pasa en el mundo al modulo, que no sabe de naves ni
 * de sockets: los mensajes del piloto (tablon, aceptar, anuncio, desvio), el
 * vuelo de cada tick (pasoViajeros, desde volarIFCS), el aterrizaje, la
 * entrada en curvatura, el embarque y el desembarque (posada en el pueblo) y
 * la muerte. Y se avisa al piloto: s_viajeros (el tablon y lo suyo) y
 * s_viajeros_evento (quejas, aplausos, el desvio, el recibo).
 */

let ctx;
let IANave, Puestos, Reputacion, distPie, guardaFichaDe, mundoContratos, planetaPorId, ships, socketDe, terminalDe, wss;
const Viajeros = require('../viajeros');
const Ajustes = require('../ajustes');
const DecoNave = require('../deco_nave');
const DecoTienda = require('../deco_tienda');
const CaminoNave = require('../camino_nave');
const Bodegas = require('../bodegas');
const Cajas = require('../cajas');
const Viento = require('../viento');
const Clima = require('../clima');

// El asiento de serie: todo piloto lo tiene en el inventario de decoracion (una vez por piloto,
// al entrar); los demas se compran en la tienda de pasaje.
const REGALO = { ps_butaca: 1 };

function conecta(c) {
    ctx = c;
    ({ IANave, Puestos, Reputacion, distPie, guardaFichaDe, mundoContratos, planetaPorId, ships, socketDe, terminalDe, wss } = ctx);
}

function _manda(ship, msg, socket) {
    const s = socket || socketDe(ship);
    if (s) s.send(JSON.stringify(msg));
}

/** Las plazas de los asientos de pasaje de la nave, hasta el tope (DecoNave.plazasDe). */
function asientosDe(ship) {
    return DecoNave.plazasDe(ship).slice(0, Ajustes.valor('viajeros_plazas_max'));
}

function plazasDe(ship) {
    return asientosDe(ship).length;
}

/** Los asientos puestos (para pintarlos en vuelo, cuando no esta DecoNave). */
function piezasDe(ship) {
    const Deco = require('../decoracion');
    return (Array.isArray(ship.decoNave) ? ship.decoNave : []).filter((o) => DecoNave.esAsiento(Deco.deCatalogo(o.tipo))).map(DecoNave.publica);
}

/**
 * A quien viaja de pasajero en la nave (a_bordo.js): los viajeros que van
 * sentados, sin el dinero, para que los vea (ViajerosCabina.gd).
 */
function enviaCabina(ship) {
    if (!ship.token || !ctx.ABordo) return;
    const pas = ctx.ABordo.pasajerosDe(ship.id);
    if (!pas.length) return;
    const activos = Viajeros.activosDe(ship.token).map(Viajeros.paraCliente).map((c) => ({
        id: c.id, destino: c.destino, destinoNombre: c.destinoNombre,
        viajeros: c.viajeros.map((v) => ({ nombre: v.nombre, tipo: v.tipo, estado: v.estado, confort: v.confort,
            plaza: v.plaza, aspecto: v.aspecto })),
    }));
    const msg = JSON.stringify({ type: 's_viajeros_cabina', shipId: ship.id, activos, asientos: asientosDe(ship), piezas: piezasDe(ship) });
    // El pasajero no tiene token: su socket lleva su id (socket.pasajeroId).
    const ids = new Set(pas.map(([pid]) => pid));
    for (const cliente of wss.clients) {
        if (cliente.readyState === 1 && ids.has(cliente.pasajeroId)) cliente.send(msg);
    }
}

/**
 * El asiento de serie (al entrar, y por si acaso al mirar un tablon): una butaca de pasaje al
 * inventario de decoracion, una sola vez por piloto. Quien ya recibio el regalo viejo no recibe otra.
 */
function daAsientoInicial(ship, socket) {
    if (ship.regaloAsientos === true || !ship.token) return;
    ship.regaloAsientos = true;
    for (const [tipo, n] of Object.entries(REGALO)) DecoTienda.regala(ship, tipo, n);
    guardaFichaDe(ship);
    if (socket) socket.send(JSON.stringify({ type: 's_viajeros_evento', eventos: [{ tipo: 'regalo_asientos',
        texto: 'Tienes una butaca de pasaje en tu inventario de decoración: colócala en la nave para llevar viajeros. Si quieres más, cómpralas en la tienda de pasaje.' }] }));
}

/** Lo que ve el cliente de una oferta o encargo, con el nombre del sistema de destino (fase 5). */
function _paraCliente(c) {
    const o = Viajeros.paraCliente(c);
    if (o.destinoSistema) o.destinoSistemaNombre = ((ctx.SOLAR_SYSTEMS || {})[o.destinoSistema] || {}).name || o.destinoSistema;
    return o;
}

/** El tablon de un pueblo (si se pide) y lo del piloto: encargos en curso y recibos. */
function enviaViajeros(socket, ship, puestoId) {
    if (!socket || !ship.token) return;
    const msg = {
        type: 's_viajeros',
        activos: Viajeros.activosDe(ship.token).map(_paraCliente),
        recibos: Viajeros.recibosDe(ship.token),
        plazas: plazasDe(ship), ocupadas: Viajeros.plazasOcupadas(ship.token), asientos: asientosDe(ship),
        piezas: piezasDe(ship),
        creditos: Math.floor(ship.credits || 0),
    };
    if (puestoId !== undefined) {
        msg.puestoId = puestoId;
        msg.ofertas = Viajeros.ofertas(puestoId).map(_paraCliente);
    }
    socket.send(JSON.stringify(msg));
}

/** Avisa al piloto de lo que ha pasado a bordo, y a la IA de la nave de lo gordo. */
function _eventos(ship, eventos) {
    if (!eventos || !eventos.length) return;
    _manda(ship, { type: 's_viajeros_evento', eventos });
    for (const e of eventos) {
        if (e.tipo === 'aplauso') IANave.evento(ship, 'viajeros_aplauso');
        else if (e.tipo === 'desvio' && e.clase === 'urgencia') IANave.evento(ship, 'viajero_urgencia');
        else if (e.tipo === 'desvio') IANave.evento(ship, 'viajero_desvio');
        else if (e.tipo === 'pronostico') IANave.evento(ship, 'viajeros_rachas');
        else if (e.tipo === 'ventanilla') IANave.evento(ship, 'viajeros_ventanilla');
        else if (e.tipo === 'queja' && e.nivel <= 40) IANave.evento(ship, 'viajero_queja');
    }
}

function _actualizaKg(ship) {
    ship.kgViajeros = ship.token ? Viajeros.kgABordo(ship.token) : 0;
}

/** Los recibos de lo que se acaba de liquidar, al piloto. */
function _liquidados(ship, lista) {
    for (const r of lista) {
        if (!r || !r.recibo) continue;
        if (r.recibo.motivo === 'entregado') IANave.evento(ship, 'viajeros_llegada');
        _manda(ship, { type: 's_viajeros_evento', eventos: [{ tipo: r.recibo.motivo === 'entregado' ? 'liquidado' : 'fallido', recibo: r.recibo }] });
        console.log(`[VIAJEROS] ${ship.name}: ${r.recibo.contrato} ${r.recibo.motivo}, cobra ${r.recibo.total}, ${r.recibo.estrellas}★`);
    }
    if (lista.length) {
        _actualizaKg(ship);
        guardaFichaDe(ship);
        const s = socketDe(ship);
        if (s) enviaViajeros(s, ship);
    }
}

/**
 * El mundo de los viajeros: los puestos de los contratos de carga y, ademas, las TERMINALES de
 * viajeros de cada planeta (terminales.js; no estan en `planeta.puestos` porque no tienen carga).
 * Se rehace cuando se rehace el de los contratos (se cargo un sistema).
 */
let _mundoV = null;
function mundoViajeros() {
    const m = mundoContratos();
    if (_mundoV && _mundoV.base === m) return _mundoV;
    const puestos = m.puestos.slice();
    for (const e of ships.values()) {
        if (e.entityType !== 'planet' || !e.terminales) continue;
        for (const p of e.terminales) puestos.push({ puesto: p, planeta: e });
    }
    _mundoV = Object.assign({}, m, { puestos, base: m });
    return _mundoV;
}

/** Donde esta la terminal de encargos de un puesto o de una terminal de viajeros (coordenadas del mundo). */
function _terminalDe(puesto) {
    const r = mundoViajeros().puestos.find((x) => x.puesto.id === puesto.id);
    if (!r) return terminalDe(puesto);
    const t = Puestos.modelo(puesto).terminal.pos;
    const q = Puestos.aPlaneta(puesto, t[0], t[1], t[2]);
    return { x: r.planeta.x + q.x, y: r.planeta.y + q.y, z: r.planeta.z + q.z };
}

/** El puesto de origen de una oferta. */
function _origenDe(id) {
    for (const { puesto } of mundoViajeros().puestos) {
        if (Viajeros.ofertas(puesto.id).some((o) => o.id === id)) return puesto;
    }
    return null;
}

/** Los mensajes c_viajeros_*. Devuelve true si era uno de ellos. */
function mensajeViajeros(socket, ship, data) {
    const t = data.type;
    if (t === 'c_viajeros_pide') {
        daAsientoInicial(ship, socket);
        enviaViajeros(socket, ship, data.puestoId === undefined ? undefined : String(data.puestoId));
        return true;
    }
    if (t === 'c_viajeros_acepta') {
        const id = String(data.id || '');
        let r;
        const origen = _origenDe(id);
        if (!origen) r = { ok: false, motivo: 'ya_no_esta' };
        else if (!ship.isOnFoot || distPie(ship, _terminalDe(origen)) > Ajustes.valor('contrato_alcance_terminal')) r = { ok: false, motivo: 'lejos_de_la_terminal' };
        else if (plazasDe(ship) < 1) r = { ok: false, motivo: 'sin_asientos' };
        else r = Viajeros.acepta(id, ship, { plazas: plazasDe(ship) });
        socket.send(JSON.stringify({ type: 's_viajeros_result', accion: 'acepta', ok: !!r.ok, motivo: r.motivo || '',
            contrato: r.contrato ? Viajeros.paraCliente(r.contrato) : null }));
        if (r.ok) {
            guardaFichaDe(ship);
            IANave.evento(ship, 'contrato_aceptado');
        }
        enviaViajeros(socket, ship, origen ? origen.id : undefined);
        return true;
    }
    if (t === 'c_viajeros_abandona') {
        const r = Viajeros.abandona(String(data.id || ''), ship);
        socket.send(JSON.stringify({ type: 's_viajeros_result', accion: 'abandona', ok: !!r.ok, motivo: r.motivo || '' }));
        if (r.ok) {
            _actualizaKg(ship);
            guardaFichaDe(ship);
            socket.send(JSON.stringify({ type: 's_viajeros_evento', eventos: [{ tipo: 'abandonado', recibo: r.recibo }] }));
            IANave.evento(ship, 'contrato_abandonado');
        }
        enviaViajeros(socket, ship);
        return true;
    }
    if (t === 'c_viajeros_anuncio') {
        // Con gente en la ventanilla, la tecla es "vuelvan a sus asientos" (fase 4).
        const vuelven = Viajeros.vuelvanAsientos(ship.token);
        if (vuelven) {
            _eventos(ship, vuelven);
            socket.send(JSON.stringify({ type: 's_viajeros_result', accion: 'vuelvan', ok: true, motivo: '' }));
            enviaViajeros(socket, ship);
            return true;
        }
        const cred = Viajeros.anuncia(ship.token);
        socket.send(JSON.stringify({ type: 's_viajeros_result', accion: 'anuncio', ok: cred !== null,
            motivo: cred === null ? 'sin_viajeros' : '', cred: cred === null ? 0 : Math.round(cred * 100) / 100,
            segundos: cred === null ? 0 : Math.round(Ajustes.valor('viajeros_anuncio_s') * Math.min(1, cred)) }));
        if (cred !== null) enviaViajeros(socket, ship);
        return true;
    }
    // SOLO BANCOS (NAVES_TEST_CAJAS=1): embarcar un encargo aqui mismo, o abrir ya lo que pasa en ruta.
    if (t === 'c_viajeros_prueba' && process.env.NAVES_TEST_CAJAS === '1') {
        const mundo = mundoViajeros();
        if (data.que === 'embarca') {
            const origen = mundo.puestos.find((x) => x.puesto.id === String(data.puestoId || ''));
            if (!origen) return true;
            let o = null;
            const tipos = Array.isArray(data.tipos) ? data.tipos.map(String) : null;
            for (let k = 0; k < 200 && (!o || (tipos && o.viajeros.length < 1)); k++) o = Viajeros._nuevaOferta(mundo, origen, Math.random, Date.now() + k);
            if (!o) return true;
            if (tipos) {
                while (o.viajeros.length < tipos.length) o.viajeros.push(Object.assign({}, o.viajeros[0], { nombre: o.viajeros[0].nombre + ' ' + o.viajeros.length }));
                o.viajeros = o.viajeros.slice(0, tipos.length);
                o.viajeros.forEach((v, i) => { v.tipo = tipos[i]; });
            }
            Viajeros._ponOferta(origen.puesto.id, o);
            Viajeros.acepta(o.id, ship, { plazas: plazasDe(ship) });
            // `andando` (fase 3): suben andando desde la fila (la nave, posada en ese puesto)
            Viajeros.embarca(ship.token, origen.puesto.id, asientosDe(ship),
                data.andando ? { andando: true, caminos: _caminosDe(ship), banco: !!origen.puesto.terminalViajeros } : {});
            _actualizaKg(ship);
            guardaFichaDe(ship);
        } else if (data.que === 'baja') {
            // Todos los de a bordo van a donde esta posada la nave: empiezan a bajar andando
            for (const c of Viajeros.activosDe(ship.token)) {
                for (const v of c.viajeros) {
                    if (v.estado === 'a_bordo' && ship.landedPuestoId) { v.destino = ship.landedPuestoId; v.destinoNombre = 'aquí'; }
                }
            }
        } else {
            const o = _sobre(ship);
            _eventos(ship, Viajeros._fuerza(ship.token, String(data.que || ''), { lado: data.lado, rumor: () => _rumor(o),
                pos: o ? { nx: o.n[0], ny: o.n[1], nz: o.n[2], planetaId: o.planeta.id } : null, kmA: _kmA(o, mundo) }, mundo));
        }
        enviaViajeros(socket, ship);
        return true;
    }
    if (t === 'c_viajeros_desvio') {
        _eventos(ship, Viajeros.respondeDesvio(ship.token, String(data.id || ''), !!data.acepta));
        enviaViajeros(socket, ship);
        return true;
    }
    return false;
}

/** El vuelo de un tick, desde volarIFCS: las G de cada subpaso. */
function pasoViajeros(ship, muestras, h) {
    if (!ship.token || !(ship.kgViajeros > 0)) return;
    _eventos(ship, Viajeros.paso(ship.token, muestras, h));
}

/**
 * Al tocar suelo (golpeDeAterrizaje), con la velocidad de toque. El
 * aterrizaje automatico (c_land) no cuenta ni para bien ni para mal: el
 * aplauso es para quien posa la nave a mano.
 */
function aterrizajeViajeros(ship, impacto) {
    if (!ship.token || !(ship.kgViajeros > 0) || ship.landingMode) return;
    _eventos(ship, Viajeros.aterrizaje(ship.token, impacto));
}

/** La nave del piloto destruida: sus encargos fallan (la guardia rescata a los viajeros). */
function fallanViajerosDe(ship) {
    if (!ship.token || !Viajeros.activosDe(ship.token).length) return;
    _liquidados(ship, Viajeros.fallanDe(ship));
}

/** ¿Esta la nave cerca (en el aire) de la maravilla `m`? */
function _cercaDe(ship) {
    const pl = ship.landedOnId ? planetaPorId(ship.landedOnId) : null;
    const planeta = pl || ctx.findPlanetForFlight(ship);
    return (m) => {
        if (!planeta) return false;
        const dx = ship.x - planeta.x, dy = ship.y - planeta.y, dz = ship.z - planeta.z;
        const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
        const dot = (dx * m.nx + dy * m.ny + dz * m.nz) / d;
        const arco = Math.acos(Math.max(-1, Math.min(1, dot))) * (planeta.radius || 7000);
        return arco < (m.radio || 300) + Ajustes.valor('viajeros_maravilla_dist');
    };
}

/** El planeta bajo la nave (posada o en vuelo) y la direccion de la nave desde su centro. */
function _sobre(ship) {
    const planeta = (ship.landedOnId ? planetaPorId(ship.landedOnId) : null) || ctx.findPlanetForFlight(ship);
    if (!planeta) return null;
    const dx = ship.x - planeta.x, dy = ship.y - planeta.y, dz = ship.z - planeta.z;
    const r = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1;
    return { planeta, r, n: [dx / r, dy / r, dz / r] };
}

/** El lado de la nave (babor/estribor) hacia el que queda la direccion `m` del planeta. */
function _ladoDe(ship, o, m) {
    const f = [ship.headingX || 0, ship.headingY || 0, ship.headingZ || 1];
    const u = o.n;
    // derecha = adelante x arriba (ejes de Godot: -Z adelante, +X a la derecha)
    const der = [f[1] * u[2] - f[2] * u[1], f[2] * u[0] - f[0] * u[2], f[0] * u[1] - f[1] * u[0]];
    const a = [m[0] - u[0], m[1] - u[1], m[2] - u[2]];
    return der[0] * a[0] + der[1] * a[1] + der[2] * a[2] > 0 ? 'estribor' : 'babor';
}

/** Una maravilla del planeta a la vista (cerca y en el aire): { nombre, lado } o null. */
function _vistaDe(ship, o) {
    if (!o) return null;
    for (const m of o.planeta.maravillas || []) {
        const dot = o.n[0] * m.nx + o.n[1] * m.ny + o.n[2] * m.nz;
        const arco = Math.acos(Math.max(-1, Math.min(1, dot))) * (o.planeta.radius || 7000);
        if (arco < (m.radio || 300) + Ajustes.valor('viajeros_maravilla_dist')) return { nombre: m.nombre || '', lado: _ladoDe(ship, o, [m.nx, m.ny, m.nz]) };
    }
    return null;
}

const RUMBOS = ['al norte', 'al noreste', 'al este', 'al sureste', 'al sur', 'al suroeste', 'al oeste', 'al noroeste'];

/** "a unos 12 km al noreste de Puerto Alfa": de la ciudad o el pueblo mas cercano a `d`. */
function _lugar(planeta, d) {
    const R = planeta.radius || 7000;
    let mejor = null;
    const mira = (nombre, x) => {
        if (!x || x.nx === undefined) return;
        const dot = Math.max(-1, Math.min(1, x.nx * d[0] + x.ny * d[1] + x.nz * d[2]));
        const k = Math.acos(dot) * R;
        if (!mejor || k < mejor.k) mejor = { nombre: String(nombre || '').replace(/^[^\p{L}]+/u, ''), x, k };
    };
    for (const c of planeta.cities || []) mira(c.name || c.nombre, c);
    for (const p of planeta.puestos || []) mira(p.nombre, p);
    for (const p of planeta.terminales || []) mira(p.nombre, p);
    if (!mejor) return 'por aquí cerca';
    // El rumbo de la ciudad al sitio, con el norte en +Y (como el mapa del Cuaderno)
    const c = [mejor.x.nx, mejor.x.ny, mejor.x.nz];
    let e = [-c[2], 0, c[0]];
    const le = Math.hypot(e[0], e[2]) || 1;
    e = [e[0] / le, 0, e[2] / le];
    const nn = [c[1] * e[2] - c[2] * e[1], c[2] * e[0] - c[0] * e[2], c[0] * e[1] - c[1] * e[0]];
    const a = [d[0] - c[0], d[1] - c[1], d[2] - c[2]];
    const ang = Math.atan2(a[0] * e[0] + a[1] * e[1] + a[2] * e[2], a[0] * nn[0] + a[1] * nn[1] + a[2] * nn[2]);
    const rumbo = RUMBOS[((Math.round(ang / (Math.PI / 4)) % 8) + 8) % 8];
    return `a unos ${Math.max(1, Math.round(mejor.k / 1000))} km ${rumbo} de ${mejor.nombre}`;
}

/**
 * Un rumor de verdad (fase 4): una guarida (base), una ruina, un yacimiento o una cueva del planeta
 * a menos de RUMOR_KM de la nave. La zona va desplazada al azar (no se da el sitio exacto).
 */
const RUMOR_KM = 80;
const RUMOR_RADIO = 3000;
function _rumor(o) {
    if (!o) return null;
    const pl = o.planeta;
    const R = pl.radius || 7000;
    const cand = [];
    const mira = (clase, x, nombre) => {
        if (!x || x.nx === undefined) return;
        const dot = Math.max(-1, Math.min(1, x.nx * o.n[0] + x.ny * o.n[1] + x.nz * o.n[2]));
        if (Math.acos(dot) * R < RUMOR_KM * 1000) cand.push({ clase, x, nombre });
    };
    for (const b of pl.bases || []) mira('guarida', b, 'Guarida');
    for (const p of pl.pois || []) mira('ruina', p, p.name);
    for (const d of pl.deposits || []) mira('yacimiento', d, d.name);
    for (const c of pl.cuevas || []) mira('cueva', c, c.nombre);
    if (!cand.length) return null;
    const k = cand[Math.floor(Math.random() * cand.length)];
    // El centro de la zona, hasta 2/3 del radio lejos del sitio de verdad
    const t = Math.random() * 2 * Math.PI;
    const dd = Math.random() * RUMOR_RADIO * 0.66 / R;
    const c = [k.x.nx, k.x.ny, k.x.nz];
    let e = [-c[2], 0, c[0]];
    const le = Math.hypot(e[0], e[2]) || 1;
    e = [e[0] / le, 0, e[2] / le];
    const nn = [c[1] * e[2] - c[2] * e[1], c[2] * e[0] - c[0] * e[2], c[0] * e[1] - c[1] * e[0]];
    const z = [c[0] + (e[0] * Math.cos(t) + nn[0] * Math.sin(t)) * dd, c[1] + (e[1] * Math.cos(t) + nn[1] * Math.sin(t)) * dd,
        c[2] + (e[2] * Math.cos(t) + nn[2] * Math.sin(t)) * dd];
    const lz = Math.hypot(z[0], z[1], z[2]) || 1;
    const centro = [z[0] / lz, z[1] / lz, z[2] / lz];
    return { clase: k.clase, nombre: String(k.nombre || ''), lugar: _lugar(pl, centro), planetaId: pl.id,
        nx: centro[0], ny: centro[1], nz: centro[2], radio: RUMOR_RADIO };
}

/**
 * El PRONOSTICO de rachas (fase 4): la fuerza de las rachas (viento.js, la misma cuenta que el
 * vuelo) en el rumbo de la nave, a su velocidad, cada 10 s hasta `viajeros_pronostico_s`, con la
 * altura sobre el suelo de alli y la tormenta de alli. Devuelve { segundos, fuerza } de la primera
 * zona fuerte, o null (si ya va metida en una, no se avisa: el aviso es para antes).
 */
function _pronostico(ship, o) {
    if (!o || ship.isWarping || !(ship.speed > 20)) return null;
    const pl = o.planeta;
    const umbral = Ajustes.valor('viajeros_pronostico_racha');
    const ahora = Date.now() / 1000;
    const rafagaEn = (p, t) => {
        const r = Math.hypot(p[0], p[1], p[2]) || 1;
        const n = [p[0] / r, p[1] / r, p[2] / r];
        const alt = r - ctx.getGroundRadius(pl, n[0], n[1], n[2]);
        if (alt > 6000) return 0;
        let tor = 0;
        try {
            const k = Clima.en(pl, n, (ahora + t) * 1000);
            tor = Math.max(k.tormenta || 0, k.ventisca || 0, 0.5 * (k.llovizna || 0));
        } catch (e) {
            tor = 0;
        }
        return Viento.en(pl.terrainSeed || 0, n, alt, ahora + t, !!pl.gaseoso, tor).rafaga;
    };
    const p0 = [ship.x - pl.x, ship.y - pl.y, ship.z - pl.z];
    if (rafagaEn(p0, 0) >= umbral * 0.8) return null;
    const v = [ship.vx || 0, ship.vy || 0, ship.vz || 0];
    for (let t = 10; t <= Ajustes.valor('viajeros_pronostico_s'); t += 10) {
        const f = rafagaEn([p0[0] + v[0] * t, p0[1] + v[1] * t, p0[2] + v[2] * t], t);
        if (f >= umbral) return { segundos: t, fuerza: f };
    }
    return null;
}

/** La distancia (km) de la nave a cada puesto o terminal de su planeta, por id. */
function _kmA(o, mundo) {
    return (pid) => {
        if (!o) return null;
        const d = mundo.puestos.find((x) => x.puesto.id === pid);
        if (!d || d.planeta.id !== o.planeta.id) return null;
        return Viajeros.km({ nx: o.n[0], ny: o.n[1], nz: o.n[2] }, d.puesto, d.planeta);
    };
}

/**
 * Al cambiar de sistema (juego/salto.js cambiaDeSistema): el salto les cuesta y, si una de las dos
 * puertas es de alta seguridad (>= 0,8), pasan la aduana de pasaje: tasa por viajero, y sin la
 * licencia de pasaje se quedan retenidos los de los encargos a otro sistema.
 */
function saltoViajeros(ship, desde, hacia) {
    if (!ship.token || !(ship.kgViajeros > 0)) return;
    _eventos(ship, Viajeros.salto(ship.token));
    const alta = Math.max((desde && desde.security) || 0, (hacia && hacia.security) || 0) >= 0.8;
    if (!alta) return;
    const lic = Array.isArray(ship.licencias) && ship.licencias.includes('pasaje');
    const r = Viajeros.aduanaPasaje(ship.token, ship, lic);
    if (r.n) {
        _manda(ship, { type: 's_viajeros_evento', eventos: [{ tipo: 'aduana', ok: true, n: r.n, tasa: r.tasa,
            texto: `Aduana de pasaje: ${r.n} viajero${r.n === 1 ? '' : 's'} declarado${r.n === 1 ? '' : 's'}. Tasa: ${r.tasa} cr (se descuenta al cobrar).` }] });
    }
    if (r.retenidos.length) {
        ship.criminal = true;
        ship.criminalUntil = Date.now() + 5 * 60 * 1000;
        IANave.evento(ship, 'aduana');
        _manda(ship, { type: 's_viajeros_evento', eventos: [{ tipo: 'aduana', ok: false,
            texto: 'Aduana de pasaje: viajeros a otro sistema SIN LICENCIA. Quedan retenidos y la guardia te busca.' }] });
        _liquidados(ship, r.retenidos);
    }
    _actualizaKg(ship);
}

/** El ladeo de la gente en la ventanilla, para el IFCS (juego/vuelo.js, danosIFCS). */
function ladeoViajeros(ship) {
    if (!ship.token || !(ship.kgViajeros > 0) || ship.isLanded) return null;
    return Viajeros.ladeo(ship.token);
}

/**
 * Los caminos de la rampa a cada plaza de la nave (camino_nave.js, fase 3): { plazaId: [[x, z]...] }.
 * Se rehacen solo si cambian los muebles o las cajas de la bodega.
 */
function _caminosDe(ship) {
    let plantas = [];
    try {
        plantas = Cajas.enBodega(ship.token).filter((o) => o.ubicacion)
            .map((o) => Bodegas.aabb(o.talla, o.ubicacion.x, o.ubicacion.y, o.ubicacion.z, Bodegas.normalizaGiro(o.ubicacion.giro))).filter(Boolean);
    } catch (e) {
        plantas = [];
    }
    const clave = JSON.stringify([ship.shipModel, ship.decoNave || [], plantas]);
    if (ship._caminosV && ship._caminosV.clave === clave) return ship._caminosV.mapa;
    const mapa = {};
    const r = CaminoNave.rejilla(ship, { cajas: plantas });
    for (const p of DecoNave.plazasDe(ship)) {
        const c = r ? CaminoNave.caminoA(ship, p, { rejilla: r }) : null;
        if (c) mapa[p.id] = c;
    }
    ship._caminosV = { clave, mapa };
    return mapa;
}

/** Cada segundo, por piloto conectado. */
function _tickPiloto(ship, mundo, ahora) {
    const token = ship.token;
    if (!Viajeros.activosDe(token).length) return;
    const posado = ship.isLanded && ship.landedPuestoId ? ship.landedPuestoId : null;
    // Los que van andando (fase 3): acaban de subir o de bajar, o la nave se fue a medias.
    const an = Viajeros.andando(token, ship, posado, ahora);
    if (an.eventos.length || an.bajados.length) {
        const evs = an.eventos.slice();
        if (an.bajados.length) evs.push({ tipo: 'bajada', nombres: an.bajados.map((b) => b.nombre), puesto: posado || '' });
        _eventos(ship, evs);
        const s = socketDe(ship);
        if (s) enviaViajeros(s, ship);
    }
    _liquidados(ship, an.liquidados);
    // Posada en un pueblo: bajan los que van alli y suben los que esperan, andando (el piloto puede
    // estar a los mandos o a pie: los ve llegar).
    if (posado) {
        const caminos = _caminosDe(ship);
        const r = Viajeros.desembarca(token, posado, ship, ahora, { andando: true, caminos });
        if (r.bajados.length) {
            _manda(ship, { type: 's_viajeros_evento', eventos: [{ tipo: 'bajada', nombres: r.bajados.map((b) => b.nombre), puesto: posado }] });
        }
        _liquidados(ship, r.liquidados);
        const pv = mundo.puestos.find((x) => x.puesto.id === posado);
        const n = Viajeros.embarca(token, posado, asientosDe(ship), { andando: true, caminos, ahora, banco: !!(pv && pv.puesto.terminalViajeros) });
        if (n || r.empiezan) {
            if (n) _manda(ship, { type: 's_viajeros_evento', eventos: [{ tipo: 'embarque', n, andando: true }] });
            if (r.empiezan) _manda(ship, { type: 's_viajeros_evento', eventos: [{ tipo: 'desembarque', n: r.empiezan }] });
            const s = socketDe(ship);
            if (s) enviaViajeros(s, ship);
            enviaCabina(ship);
        }
    }
    _actualizaKg(ship);
    if (!(ship.kgViajeros > 0)) return;
    // La entrada en curvatura, venga de donde venga (navegacion, ciudad, pueblo).
    if (ship.isWarping && !ship._viajerosWarp) _eventos(ship, Viajeros.curvatura(token));
    ship._viajerosWarp = !!ship.isWarping;
    const volando = !ship.isLanded && !ship.isParked;
    const o = _sobre(ship);
    const evs = Viajeros.tick(token, { volando, warp: !!ship.isWarping, alt: ship.altitude || 0, vel: ship.speed || 0,
        cerca: _cercaDe(ship), kmA: _kmA(o, mundo), pos: o ? { nx: o.n[0], ny: o.n[1], nz: o.n[2], planetaId: o.planeta.id } : null,
        vista: volando ? _vistaDe(ship, o) : null, rumor: () => _rumor(o) }, 1, mundo, ahora);
    // El rumor: al Cuaderno del piloto (el cliente lo apunta con su zona)
    _eventos(ship, evs);
    // El pronostico, cada 2 s, en vuelo
    if (volando && (ship._viajerosPron = (ship._viajerosPron || 0) + 1) % 2 === 0) {
        const p = _pronostico(ship, o);
        if (p) _eventos(ship, Viajeros.pronostico(token, p.segundos, p.fuerza));
    }
}

let _reponeHace = 0;
let _guardaHace = 0;
let _estadoHace = 0;

function arranca() {
    Viajeros.carga();
    setInterval(() => {
        const ahora = Date.now();
        const mundo = mundoViajeros();
        if (ahora - _reponeHace > 30000) {
            _reponeHace = ahora;
            Viajeros.repone(mundo, ahora);
        }
        const conectados = new Set();
        for (const cliente of wss.clients) {
            if (cliente.readyState !== 1 || !cliente.token) continue;
            conectados.add(cliente.token);
            Viajeros.sumaTiempo(cliente.token, 1 * (Number(process.env.NAVES_TEST_ACELERA) || 1));
        }
        const mandaEstado = ahora - _estadoHace > 3000;
        if (mandaEstado) _estadoHace = ahora;
        for (const ship of ships.values()) {
            if (ship.isNPC || !ship.token || !conectados.has(ship.token) || ship.entityType === 'planet' || ship.entityType === 'pasajero') continue;
            _tickPiloto(ship, mundo, ahora);
            // El confort de cada uno, para la tira "A bordo", cada pocos segundos.
            if (mandaEstado && ship.kgViajeros > 0) {
                const s = socketDe(ship);
                if (s) enviaViajeros(s, ship);
                enviaCabina(ship);
            }
        }
        for (const c of Viajeros.vencidos()) {
            const nave = [...ships.values()].find((x) => x.token === c.token && !x.isNPC);
            if (nave) _liquidados(nave, [Viajeros.liquida(c.id, nave, 'fallido', ahora)]);
        }
        if (ahora - _guardaHace > 10000) {
            _guardaHace = ahora;
            Viajeros.guardaSiHace();
        }
    }, 1000);
}

/** Para el modo decoracion: lo que no puede tocar (asientos con alguien sentado). */
function piezasOcupadasDe(ship) {
    return ship.token ? Viajeros.piezasOcupadas(ship.token) : new Set();
}

module.exports = {
    conecta, arranca, enviaViajeros, piezasOcupadasDe, mundoViajeros, daAsientoInicial, mensajeViajeros, pasoViajeros, aterrizajeViajeros, fallanViajerosDe,
    ladeoViajeros, saltoViajeros,
};
