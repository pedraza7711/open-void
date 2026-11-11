/**
 * ============================================================
 *  CONTENEDOR DE BOTIN (ROADMAP punto 1)
 *
 *  Al morir, la carga no desaparece: cae en un CONTENEDOR cerrado que flota
 *  donde estaba la nave. Dentro va el mineral de la bodega (cargoHold) y las
 *  cajas propias sin contrato (refinado, cajas compradas o intercambiadas).
 *  Las cajas de un contrato siguen su camino de siempre (pierdeCargaDe:
 *  tiradas en el suelo para quien las rescate, o perdidas): son de la
 *  empresa, no del piloto.
 *
 *  REGLAS (las decididas en el ROADMAP, y las que alli quedaban abiertas,
 *  decididas aqui y anotadas en el punto 1):
 *
 *  - Lo recoge CUALQUIERA, desde el primer momento (c_loot_container). Un
 *    tercero se lo lleva ENTERO y CERRADO: va en un inventario aparte de la
 *    nave (no cuenta para la bodega) y no puede abrirlo sin la clave.
 *  - El DUEÑO no lo recoge entero: estando junto a el (o sabiendo la clave
 *    otro) ELIGE que pasa a su bodega -mineral por unidades, cajas una a
 *    una- con el tope normal de la bodega. Lo que deja sigue flotando. Asi
 *    suicidarse en bucle no da bodega infinita.
 *  - La CLAVE la genera el servidor al morir y solo la ve el dueño (en su
 *    lista de contenedores). Quien la sepa -porque se la dijeron por el chat,
 *    que ahora existe- puede abrirlo con c_container_clave y sacar como el
 *    dueño. Cinco intentos cada diez minutos por piloto y contenedor.
 *  - GPS: mientras FLOTA, su posicion le llega a su dueño aunque este en
 *    otro sistema (s_contenedores, cada GPS_MS, solo a el). En cuanto alguien
 *    lo recoge, la señal se apaga: el dueño ve "en manos de alguien", nada mas.
 *  - SOLTARLO (c_drop_container) lo devuelve al espacio donde este la nave,
 *    intacto y con el GPS encendido: es como se paga un rescate.
 *  - NADA SE ANIDA: si muere quien lleva contenedores ajenos, cada uno cae
 *    por su cuenta, con su dueño y su clave, mas el nuevo con su carga.
 *  - VIDA: VIDA_MS (2 h) que solo corren mientras flota; al soltarlo le
 *    quedan al menos VIDA_MIN_SOLTAR_MS. Vacio, desaparece en el acto.
 *  - SAQUEAR EN ALTA SEGURIDAD (>= SEGURIDAD_ALTA) un contenedor ajeno es
 *    delito: marca de criminal, como disparar a un inocente.
 *  - Con un contenedor ajeno a bordo, el mercado de las ciudades no atiende
 *    (la aduana huele la carga de dudosa procedencia) salvo en los sistemas
 *    sin ley (seguridad < SEGURIDAD_REFUGIO: Amamake). En el juego no hay
 *    atraque en estaciones: el "bloqueo de atraque" del ROADMAP es este.
 *
 *  Persistente en data/contenedores.json (escritura atomica en cada cambio:
 *  un contenedor nunca esta en dos sitios). Lo que flota es ademas una
 *  entidad del mundo (entityType 'contenedor') para que se vea y se pueda
 *  fijar; la verdad vive aqui.
 *
 *  `Deposito` es la logica pura (tests/contenedores.js); el pegamento con
 *  los sockets va abajo (tests/contenedores_en_juego.js).
 * ============================================================
 */
const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Cajas = require('./cajas.js');
const Economy = require('./economy.js');
const Lotes = require('./lotes.js');

const VIDA_MS = Number(process.env.NAVES_CONTENEDOR_VIDA_MS) || 2 * 3600 * 1000;
const VIDA_MIN_SOLTAR_MS = 30 * 60 * 1000;
const ALCANCE_NAVE = 80;          // m de la nave al contenedor
const ALCANCE_PIE = 8;            // m del piloto a pie
const INTENTOS_CLAVE = 5;
const VENTANA_CLAVE_MS = 10 * 60 * 1000;
const SEGURIDAD_ALTA = 0.8;
const SEGURIDAD_REFUGIO = 0.5;
const CRIMINAL_MS = 5 * 60 * 1000;
const GPS_MS = 2000;
const HISTORIAL_MAX = 20;

/** Una clave legible: cuatro cifras y dos letras ("4821-QX"). Sin I ni O. */
function nuevaClave(azar = Math.random) {
    const L = 'ABCDEFGHJKLMNPQRSTUVWXYZ';
    let n = '';
    for (let k = 0; k < 4; k++) n += Math.floor(azar() * 10);
    return n + '-' + L[Math.floor(azar() * L.length)] + L[Math.floor(azar() * L.length)];
}

function vacio(c) {
    return !c.cajas.length && !Object.values(c.mineral).some((v) => v > 0);
}


class Deposito {
    constructor(archivo) {
        this.archivo = archivo;
        this.seq = 900;
        this.lista = {};          // id -> contenedor
        this.intentos = new Map(); // id + ':' + token -> [t]
    }

    carga() {
        if (!this.archivo || !fs.existsSync(this.archivo)) return;
        try {
            const b = JSON.parse(fs.readFileSync(this.archivo, 'utf8'));
            this.lista = b.contenedores || {};
            this.seq = b.seq || this.seq;
        } catch (e) {
            console.error('[CONTENEDORES] contenedores.json ilegible, se empieza limpio:', e.message);
        }
    }

    guarda() {
        if (!this.archivo) return;
        const tmp = this.archivo + '.tmp';
        try {
            fs.mkdirSync(path.dirname(this.archivo), { recursive: true });
            fs.writeFileSync(tmp, JSON.stringify({ seq: this.seq, contenedores: this.lista }));
            fs.renameSync(tmp, this.archivo);
        } catch (e) {
            console.error('[CONTENEDORES] no se pudo guardar:', e.message);
        }
    }

    get(id) { return this.lista[id] || null; }
    todos() { return Object.values(this.lista); }
    flotando() { return this.todos().filter((c) => c.ubicacion.tipo === 'espacio'); }
    deDueño(token) { return this.todos().filter((c) => c.dueño === token); }
    llevados(token) { return this.todos().filter((c) => c.ubicacion.tipo === 'nave' && c.ubicacion.token === token); }
    /** Los que lleva `token` y no son suyos: lo que la aduana huele. */
    ajenos(token) { return this.llevados(token).filter((c) => c.dueño !== token); }

    _anota(c, suceso, ahora) {
        c.historial.push({ t: ahora, suceso });
        if (c.historial.length > HISTORIAL_MAX) c.historial.splice(1, c.historial.length - HISTORIAL_MAX);
    }

    _borra(c) {
        delete this.lista[c.id];
        for (const k of [...this.intentos.keys()]) if (k.startsWith(c.id + ':')) this.intentos.delete(k);
    }

    /**
     * La carga de `ship` cae en un contenedor nuevo en `pos` {systemId, x, y, z}.
     * Se lleva el mineral (vacia cargoHold) y las cajas de `cajas` (las mueve
     * cajas.js a {tipo: 'contenedor'}). null si no habia nada que soltar.
     */
    creaAlMorir(ship, cajas, pos, ahora = Date.now(), azar = Math.random) {
        const mineral = {};
        for (const [ore, n] of Object.entries(ship.cargoHold || {})) {
            const u = Math.floor(n || 0);
            if (u > 0) mineral[ore] = u;
        }
        if (!Object.keys(mineral).length && !cajas.length) return null;
        this.seq += 1 + Math.floor(azar() * 5);
        const c = {
            id: 'K' + this.seq,
            dueño: ship.token, dueñoNombre: ship.name || '',
            clave: nuevaClave(azar),
            mineral, cajas: [],
            creado: ahora, restanteMs: (Ajustes.valor('contenedor_vida_h') * 3600000),
            abiertoPara: [],
            ubicacion: { tipo: 'espacio', systemId: pos.systemId, x: pos.x, y: pos.y, z: pos.z, desde: ahora },
            historial: [{ t: ahora, suceso: 'cae de la nave de ' + (ship.name || '?') }],
        };
        // Con el mineral se van sus lotes (lotes.js).
        c.lotes = Lotes.limpia(Lotes.deNave(ship));
        for (const ore of Object.keys(mineral)) ship.cargoHold[ore] = 0;
        ship.lotes = {};
        for (const k of cajas) {
            const r = Cajas.mueve(k.id, ['bodega', 'mano'], { tipo: 'contenedor', contenedorId: c.id }, 'en el contenedor ' + c.id, '');
            if (r.ok) c.cajas.push(k.id);
        }
        if (vacio(c)) return null;
        this.lista[c.id] = c;
        this.guarda();
        return c;
    }

    /** Todo lo que lleva `token` vuelve al espacio en `pos` (al morir). Devuelve los soltados. */
    sueltaTodos(token, pos, ahora = Date.now()) {
        const out = [];
        let k = 0;
        for (const c of this.llevados(token)) {
            const a = (k++) * 2.4;
            this._aEspacio(c, { systemId: pos.systemId, x: pos.x + Math.cos(a) * 12, y: pos.y + 4, z: pos.z + Math.sin(a) * 12 }, ahora);
            this._anota(c, 'cae al destruirse la nave que lo llevaba', ahora);
            out.push(c);
        }
        if (out.length) this.guarda();
        return out;
    }

    _aEspacio(c, pos, ahora) {
        c.ubicacion = { tipo: 'espacio', systemId: pos.systemId, x: pos.x, y: pos.y, z: pos.z, desde: ahora };
        c.restanteMs = Math.max(c.restanteMs, VIDA_MIN_SOLTAR_MS);
    }

    /** Un tercero se lo lleva entero y cerrado. */
    recoge(id, ship, ahora = Date.now()) {
        const c = this.get(id);
        if (!c) return { ok: false, motivo: 'ya_no_esta' };
        if (c.ubicacion.tipo !== 'espacio') return { ok: false, motivo: 'ya_no_esta' };
        if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
        if (c.dueño === ship.token) return { ok: false, motivo: 'es_tuyo' };
        c.ubicacion = { tipo: 'nave', token: ship.token, nombre: ship.name || '', desde: ahora };
        this._anota(c, 'recogido por ' + (ship.name || '?'), ahora);
        this.guarda();
        return { ok: true, contenedor: c };
    }

    /** Suelta uno que lleva `ship` en `pos`. */
    suelta(id, ship, pos, ahora = Date.now()) {
        const c = this.get(id);
        if (!c || c.ubicacion.tipo !== 'nave' || c.ubicacion.token !== ship.token) return { ok: false, motivo: 'no_lo_llevas' };
        this._aEspacio(c, pos, ahora);
        this._anota(c, 'soltado por ' + (ship.name || '?'), ahora);
        this.guarda();
        return { ok: true, contenedor: c };
    }

    /** ¿Puede `token` sacar cosas de `c`? (su dueño, o quien acerto la clave) */
    puedeAbrir(c, token) {
        return !!c && !!token && (c.dueño === token || c.abiertoPara.includes(token));
    }

    /** Probar la clave. {ok} o {ok:false, motivo: 'clave_mal'|'demasiados_intentos'} */
    abre(id, token, clave, ahora = Date.now()) {
        const c = this.get(id);
        if (!c) return { ok: false, motivo: 'ya_no_esta' };
        if (this.puedeAbrir(c, token)) return { ok: true, contenedor: c };
        const k = id + ':' + token;
        const ts = (this.intentos.get(k) || []).filter((t) => ahora - t < (Ajustes.valor('contenedor_ventana_min') * 60000));
        if (ts.length >= Ajustes.valor('contenedor_intentos')) return { ok: false, motivo: 'demasiados_intentos' };
        ts.push(ahora);
        this.intentos.set(k, ts);
        const limpia = (s) => String(s || '').toUpperCase().replace(/[^0-9A-Z]/g, '');
        if (!clave || limpia(clave) !== limpia(c.clave)) return { ok: false, motivo: 'clave_mal', quedan: Ajustes.valor('contenedor_intentos') - ts.length };
        c.abiertoPara.push(token);
        this.intentos.delete(k);
        this.guarda();
        return { ok: true, contenedor: c };
    }

    /**
     * Saca mineral a la bodega de `ship`: `pedido` {ore: unidades}. Todo o
     * nada: si algo no esta o no cabe (cargoCapacity), no se mueve nada.
     * Las cajas van aparte (sacaCaja), que necesitan sitio en la bodega.
     */
    sacaMineral(id, ship, pedido, ahora = Date.now()) {
        const c = this.get(id);
        if (!c) return { ok: false, motivo: 'ya_no_esta' };
        if (!this.puedeAbrir(c, ship.token)) return { ok: false, motivo: 'cerrado' };
        if (c.ubicacion.tipo === 'nave' && c.ubicacion.token !== ship.token) return { ok: false, motivo: 'ya_no_esta' };
        if (!pedido || typeof pedido !== 'object') return { ok: false, motivo: 'pedido_invalido' };
        let total = 0;
        for (const [ore, n] of Object.entries(pedido)) {
            if (!Number.isInteger(n) || n < 0) return { ok: false, motivo: 'pedido_invalido' };
            if (n > (c.mineral[ore] || 0)) return { ok: false, motivo: 'no_hay' };
            total += n;
        }
        if (total === 0) return { ok: true, contenedor: c, movido: 0, vacio: vacio(c) };
        if (total > Economy.unitsThatFit(ship.cargoHold, ship.cargoCapacity)) return { ok: false, motivo: 'no_cabe' };
        ship.cargoHold = ship.cargoHold || {};
        for (const [ore, n] of Object.entries(pedido)) {
            if (!n) continue;
            if (!c.lotes || typeof c.lotes !== 'object') c.lotes = {};
            Lotes.reconcilia(c.lotes, c.mineral);
            const partes = Lotes.quita(c.lotes, ore, n, 'mejor');
            c.mineral[ore] -= n;
            if (c.mineral[ore] <= 0) delete c.mineral[ore];
            Lotes.poneEnNave(ship, ore, partes);
        }
        this._anota(c, (ship.name || '?') + ' saca ' + total + ' u de mineral', ahora);
        return this._cierra(c, { ok: true, contenedor: c, movido: total });
    }

    /** Quita la caja `cajaId` del contenedor (el pegamento ya la puso en la bodega). */
    quitaCaja(id, cajaId, quien, ahora = Date.now()) {
        const c = this.get(id);
        if (!c) return { ok: false, motivo: 'ya_no_esta' };
        const i = c.cajas.indexOf(cajaId);
        if (i < 0) return { ok: false, motivo: 'no_hay' };
        c.cajas.splice(i, 1);
        this._anota(c, (quien || '?') + ' saca la caja ' + cajaId, ahora);
        return this._cierra(c, { ok: true, contenedor: c });
    }

    _cierra(c, r) {
        r.vacio = vacio(c);
        if (r.vacio) this._borra(c);
        this.guarda();
        return r;
    }

    /**
     * Pasa el tiempo: la vida de lo que flota baja. Devuelve los caducados
     * (ya fuera del deposito; sus cajas, las pierde el pegamento).
     */
    tick(dtMs) {
        const caducados = [];
        for (const c of this.flotando()) {
            c.restanteMs -= dtMs;
            if (c.restanteMs <= 0) { this._borra(c); caducados.push(c); }
        }
        return caducados;
    }

    /** Lo que ve su dueño: con clave y, si flota, donde esta (el GPS). */
    paraDueño(c) {
        const o = {
            id: c.id, clave: c.clave, mineral: Object.assign({}, c.mineral), cajas: c.cajas.length,
            restanteMs: Math.round(c.restanteMs), estado: c.ubicacion.tipo === 'espacio' ? 'flotando' : 'robado',
        };
        if (c.ubicacion.tipo === 'espacio') {
            o.sistema = c.ubicacion.systemId;
            o.x = Math.round(c.ubicacion.x); o.y = Math.round(c.ubicacion.y); o.z = Math.round(c.ubicacion.z);
        } else if (c.ubicacion.token === c.dueño) {
            o.estado = 'a_bordo';
        }
        return o;
    }

    /** Lo que ve quien lo lleva o lo tiene delante: de quien es, y el contenido si lo puede abrir. */
    paraOtro(c, token) {
        const abierto = this.puedeAbrir(c, token);
        const o = { id: c.id, dueño: c.dueñoNombre, mio: c.dueño === token, abierto, restanteMs: Math.round(c.restanteMs),
            estado: c.ubicacion.tipo === 'espacio' ? 'flotando' : 'a_bordo' };
        if (abierto) {
            o.mineral = Object.assign({}, c.mineral);
            o.cajas = c.cajas.map((id) => Cajas.get(id)).filter(Boolean)
                .map((k) => ({ id: k.id, nombre: k.nombre, talla: k.talla, kg: k.kg, valor: k.valor, mineral: k.mineral || '' }));
        } else {
            o.nCajas = c.cajas.length;
        }
        return o;
    }
}


// ============================================================
//  PEGAMENTO
// ============================================================

const deposito = new Deposito(path.join(require('./rutas.js').DATA, 'contenedores.json'));
deposito.carga();
let ctx = null;
const PREFIJO = 'cont_';

function envia(socket, datos) {
    if (socket && socket.readyState === 1) socket.send(JSON.stringify(datos));
}

function conectado(token) {
    if (!ctx || !token) return null;
    for (const c of ctx.wss.clients) {
        if (c.readyState !== 1 || c.token !== token || c.sesionCerrada) continue;
        const nave = ctx.ships.get(c.playerId);
        if (nave) return { socket: c, ship: nave };
    }
    return null;
}

const TEXTOS = {
    ya_no_esta: 'Ese contenedor ya no está.',
    lejos: 'Acércate más: a menos de ' + Ajustes.valor('contenedor_alcance_nave') + ' m con la nave, o de ' + Ajustes.valor('contenedor_alcance_pie') + ' m a pie.',
    otro_sistema: 'Ese contenedor está en otro sistema.',
    es_tuyo: 'Es tuyo: elige qué te llevas a la bodega.',
    cerrado: 'Está cerrado con clave.',
    clave_mal: 'Clave incorrecta.',
    demasiados_intentos: 'Demasiados intentos: el cierre se bloquea un rato.',
    no_lo_llevas: 'No llevas ese contenedor.',
    no_cabe: 'No te cabe en la bodega.',
    no_hay: 'Eso ya no está en el contenedor.',
    pedido_invalido: 'Pedido no válido.',
    muerto: 'Con la nave destruida, no.',
    en_estacion: 'Desde dentro de una estación, no.',
    sin_sesion: 'Sin sesión.',
};
function texto(m) { return TEXTOS[m] || m; }

function aviso(socket, t) { envia(socket, { type: 's_contenedor_aviso', texto: t }); }

function idEntidad(c) { return PREFIJO + c.id; }

function posDe(s) {
    if (s.isOnFoot && Number.isFinite(s.footX)) return { x: s.footX, y: s.footY, z: s.footZ, aPie: true };
    return { x: s.x, y: s.y, z: s.z, aPie: false };
}

/** La entidad del mundo de cada contenedor que flota, y fuera las que sobran. */
function sincronizaEntidades() {
    if (!ctx) return;
    const debidas = new Set();
    for (const c of deposito.flotando()) {
        const id = idEntidad(c);
        debidas.add(id);
        let e = ctx.ships.get(id);
        if (!e) {
            e = ctx.createShip(id, '📦 Contenedor de ' + (c.dueñoNombre || '?'), c.ubicacion.systemId);
            e.isNPC = true;
            e.entityType = 'contenedor';
            e.maxSpeed = 0; e.speed = 0; e.targetSpeed = 0;
            e.contenedorId = c.id;
            ctx.ships.set(id, e);
        }
        e.systemId = c.ubicacion.systemId;
        e.x = c.ubicacion.x; e.y = c.ubicacion.y; e.z = c.ubicacion.z;
        e.dueñoNombre = c.dueñoNombre;
    }
    for (const [id, e] of ctx.ships) {
        if (e.entityType === 'contenedor' && !debidas.has(id)) {
            // Quien lo tuviera fijado, lo suelta.
            for (const s of ctx.ships.values()) if (s.lockedTargetId === id) s.lockedTargetId = null;
            ctx.ships.delete(id);
        }
    }
}

/** La lista de cada piloto: los suyos (con GPS si flotan) y los que lleva. */
function enviaLista(token) {
    const k = conectado(token);
    if (!k) return;
    const datos = {
        type: 's_contenedores',
        mios: deposito.deDueño(token).map((c) => deposito.paraDueño(c)),
        llevo: deposito.llevados(token).filter((c) => c.dueño !== token).map((c) => deposito.paraOtro(c, token)),
        refugio: refugio(k.ship.systemId),
    };
    const j = JSON.stringify(datos);
    // Solo si cambia algo que no sea el reloj (cada GPS_MS lo manda igual: el reloj tambien cuenta).
    envia(k.socket, datos);
    return j;
}

function seguridad(sistema) {
    const s = ctx && ctx.SOLAR_SYSTEMS[sistema];
    return s && Number.isFinite(s.security) ? s.security : 1;
}

/** En los sistemas sin ley la aduana no pregunta. */
function refugio(sistema) {
    return seguridad(sistema) < Ajustes.valor('contenedor_refugio');
}

/** ¿El mercado de esta ciudad atiende a este piloto? '' si si, el motivo si no. */
function bloqueoMercado(ship) {
    if (!ship || !ship.token) return '';
    const n = deposito.ajenos(ship.token).length;
    if (!n || refugio(ship.systemId)) return '';
    return 'La aduana detecta carga de dudosa procedencia a bordo (' + n + ' contenedor' + (n > 1 ? 'es' : '')
        + ' ajeno' + (n > 1 ? 's' : '') + '). Aquí no te atienden: suéltalo o vete a un sistema sin ley.';
}

/** '' si `ship` llega al contenedor `c` (flotando), o el motivo. */
function motivoLejos(ship, c) {
    if (ship.isDestroyed) return 'muerto';
    if (ship.enEstacion) return 'en_estacion';
    if (c.ubicacion.tipo !== 'espacio') return 'ya_no_esta';
    if (c.ubicacion.systemId !== ship.systemId) return 'otro_sistema';
    const p = posDe(ship);
    const d = Math.hypot(p.x - c.ubicacion.x, p.y - c.ubicacion.y, p.z - c.ubicacion.z);
    return d <= (p.aPie ? Ajustes.valor('contenedor_alcance_pie') : Ajustes.valor('contenedor_alcance_nave')) ? '' : 'lejos';
}

function resultado(socket, accion, r, extra) {
    envia(socket, Object.assign({ type: 's_contenedor_result', accion, ok: !!r.ok, motivo: r.motivo || '',
        texto: r.ok ? (r.texto || '') : texto(r.motivo) }, extra || {}));
}

/** El contenido, a quien lo mira de cerca (o lo lleva). */
function enviaContenido(socket, ship, c) {
    envia(socket, { type: 's_contenedor', contenedor: deposito.paraOtro(c, ship.token),
        libre: Economy.unitsThatFit(ship.cargoHold, ship.cargoCapacity) });
}

function marcaCriminal(ship, c) {
    if (seguridad(ship.systemId) < Ajustes.valor('ley_seguridad_alta')) return false;
    const ya = ship.criminal && ship.criminalUntil > Date.now();
    ship.criminal = true;
    ship.criminalUntil = Date.now() + (Ajustes.valor('ley_criminal_min') * 60000);
    if (!ya) {
        ctx.Radio.suceso('saqueo', { piloto: ship.name, dueño: c.dueñoNombre, sistema: ship.systemId }, 'saqueo_' + ship.id);
        ctx.IANave.evento(ship, 'criminal');
    }
    ctx.sendToPlayer(ship.id, { type: 's_criminal', sistema: ship.systemId, hasta: ship.criminalUntil,
        texto: 'Saqueo en alta seguridad: la guardia de ' + ship.systemId.replace('_', ' ') + ' te tiene marcado durante '
            + Math.round((Ajustes.valor('ley_criminal_min') * 60000) / 60000) + ' minutos.' });
    return true;
}

/** Saca cajas del contenedor a la bodega de `ship`, una a una (las que quepan). */
function sacaCajas(c, ship, ids) {
    const movidas = [];
    let motivo = '';
    for (const id of ids) {
        if (!c.cajas.includes(id)) { motivo = 'no_hay'; continue; }
        const caja = Cajas.get(id);
        if (!caja) { deposito.quitaCaja(c.id, id, ship.name); continue; }
        const sitio = ctx.sitioEnBodega(ship, caja, Cajas.enBodega(ship.token));
        if (!sitio.ok) { motivo = 'no_cabe'; continue; }
        const r = Cajas.mueve(id, 'contenedor', {
            tipo: 'bodega', token: ship.token, x: sitio.x, y: sitio.y, z: sitio.z, giro: sitio.giro, zona: sitio.zona,
            amarrada: false, anclaje: null,
        }, 'sacada del contenedor ' + c.id + ' por ' + ship.name, sitio.zona);
        if (!r.ok) { motivo = 'no_hay'; continue; }
        Cajas.actualiza(id, { token: ship.token }, null, '');
        movidas.push(id);
        const q = deposito.quitaCaja(c.id, id, ship.name);
        if (q.vacio) break;
    }
    if (movidas.length) {
        ctx.recalculaKgCajas(ship);
        for (const id of movidas) ctx.difundeCaja(Cajas.get(id), ship.systemId);
    }
    return { movidas, motivo };
}

/** c_loot_container {id, mineral?, cajas?}: abrir/sacar (dueño o con clave) o llevarselo (un tercero). */
function saquea(data, ship, socket) {
    const c = deposito.get(String(data.id || '').replace(PREFIJO, ''));
    if (!c) return resultado(socket, 'saquea', { ok: false, motivo: 'ya_no_esta' });
    const lleva = c.ubicacion.tipo === 'nave' && c.ubicacion.token === ship.token;
    if (!lleva) {
        const m = motivoLejos(ship, c);
        if (m) return resultado(socket, 'saquea', { ok: false, motivo: m });
    }
    const abre = deposito.puedeAbrir(c, ship.token);
    const pide = (data.mineral && typeof data.mineral === 'object') || Array.isArray(data.cajas);
    if (abre && !pide) return enviaContenido(socket, ship, c);
    if (abre) {
        let movido = 0;
        let motivo = '';
        if (data.mineral && typeof data.mineral === 'object') {
            const r = deposito.sacaMineral(c.id, ship, data.mineral);
            if (!r.ok) motivo = r.motivo;
            else movido += r.movido;
        }
        let cajas = [];
        if (!motivo && Array.isArray(data.cajas) && deposito.get(c.id)) {
            const r = sacaCajas(c, ship, data.cajas.map(String).slice(0, 30));
            cajas = r.movidas;
            if (!cajas.length && r.motivo) motivo = r.motivo;
        }
        ctx.guardaFichaDe(ship);
        const sigue = deposito.get(c.id);
        if (!sigue) sincronizaEntidades();
        resultado(socket, 'saca', { ok: !motivo || movido > 0 || cajas.length > 0, motivo,
            texto: 'Pasas a la bodega ' + movido + ' u de mineral' + (cajas.length ? ' y ' + cajas.length + ' caja(s)' : '') + '.'
                + (sigue ? '' : ' El contenedor queda vacío y desaparece.') }, { vacio: !sigue });
        if (sigue) enviaContenido(socket, ship, sigue);
        if (cajas.length) ctx.enviaCajas(socket, ship);
        enviaLista(ship.token);
        if (c.dueño !== ship.token) enviaLista(c.dueño);
        return;
    }
    if (lleva) return resultado(socket, 'saquea', { ok: false, motivo: 'cerrado' });
    // Un tercero: se lo lleva cerrado.
    const r = deposito.recoge(c.id, ship);
    if (!r.ok) return resultado(socket, 'saquea', r);
    sincronizaEntidades();
    const criminal = marcaCriminal(ship, c);
    console.log(`[CONTENEDOR] ${ship.name} recoge el contenedor ${c.id} de ${c.dueñoNombre}${criminal ? ' (CRIMINAL)' : ''}`);
    resultado(socket, 'recoge', { ok: true, texto: 'Te llevas el contenedor de ' + c.dueñoNombre + '. Está cerrado con clave.'
        + (criminal ? ' En alta seguridad esto es un delito: la guardia te busca.' : '') }, { criminal });
    enviaLista(ship.token);
    const d = conectado(c.dueño);
    if (d) {
        aviso(d.socket, '📦 Alguien ha recogido tu contenedor ' + c.id + '. La señal del GPS se ha apagado.');
        ctx.IANave.evento(d.ship, 'contenedor_robado');
    }
    enviaLista(c.dueño);
}

function clave(data, ship, socket) {
    const id = String(data.id || '').replace(PREFIJO, '');
    const c = deposito.get(id);
    if (!c) return resultado(socket, 'clave', { ok: false, motivo: 'ya_no_esta' });
    const lleva = c.ubicacion.tipo === 'nave' && c.ubicacion.token === ship.token;
    if (!lleva) {
        const m = motivoLejos(ship, c);
        if (m) return resultado(socket, 'clave', { ok: false, motivo: m });
    }
    const r = deposito.abre(id, ship.token, String(data.clave || ''));
    if (!r.ok) return resultado(socket, 'clave', r, { quedan: r.quedan });
    resultado(socket, 'clave', { ok: true, texto: 'Clave correcta: el contenedor se abre.' });
    enviaContenido(socket, ship, c);
    enviaLista(ship.token);
}

function soltar(data, ship, socket) {
    if (ship.isDestroyed) return resultado(socket, 'suelta', { ok: false, motivo: 'muerto' });
    if (ship.enEstacion) return resultado(socket, 'suelta', { ok: false, motivo: 'en_estacion' });
    const id = String(data.id || '').replace(PREFIJO, '');
    // A unos metros de la nave, por detras, para no chocar con el.
    const h = { x: ship.headingX || 0, y: ship.headingY || 0, z: ship.headingZ != null ? ship.headingZ : 1 };
    const pos = { systemId: ship.systemId, x: ship.x - h.x * 25, y: ship.y - h.y * 25 + 3, z: ship.z - h.z * 25 };
    const r = deposito.suelta(id, ship, pos);
    if (!r.ok) return resultado(socket, 'suelta', r);
    sincronizaEntidades();
    const c = r.contenedor;
    console.log(`[CONTENEDOR] ${ship.name} suelta el contenedor ${c.id} de ${c.dueñoNombre} en ${ship.systemId}`);
    resultado(socket, 'suelta', { ok: true, texto: 'Sueltas el contenedor de ' + c.dueñoNombre + '. Su GPS vuelve a emitir.' });
    enviaLista(ship.token);
    const d = conectado(c.dueño);
    if (d) aviso(d.socket, '📡 Tu contenedor ' + c.id + ' vuelve a emitir: está flotando en ' + nombreSistema(c.ubicacion.systemId) + '.');
    enviaLista(c.dueño);
}

function nombreSistema(id) {
    const s = ctx && ctx.SOLAR_SYSTEMS[id];
    const n = String((s && s.name) || id || '');
    const i = n.indexOf(' (');
    return i > 0 ? n.slice(0, i) : n;
}

function atiende(data, ship, socket) {
    switch (data.type) {
        case 'c_loot_container': saquea(data, ship, socket); return true;
        case 'c_container_clave': clave(data, ship, socket); return true;
        case 'c_drop_container': soltar(data, ship, socket); return true;
        case 'c_contenedores_pide': enviaLista(ship.token); return true;
        default: return false;
    }
}

/**
 * Al morir (antes de pierdeCargaDe, que se lleva las cajas de contrato): cae
 * todo lo ajeno que llevaba, cada uno por su cuenta, y su propia carga en un
 * contenedor nuevo. Devuelve el nuevo (o null).
 */
function alMorir(ship) {
    if (!ctx || !ship.token) return null;
    const pos = { systemId: ship.systemId, x: ship.x, y: ship.y, z: ship.z };
    const soltados = deposito.sueltaTodos(ship.token, pos);
    // Las cajas propias sin contrato (y la de las manos, si no es de contrato).
    const mano = Cajas.enMano(ship.token);
    const libres = Cajas.enBodega(ship.token).concat(mano ? [mano] : [])
        .filter((k) => !k.contratoId && !require('./comercio.js').bloqueada(k.id));
    const c = deposito.creaAlMorir(ship, libres, pos);
    sincronizaEntidades();
    if (libres.length) ctx.recalculaKgCajas(ship);
    for (const s of soltados) {
        const d = conectado(s.dueño);
        if (d && s.dueño !== ship.token) aviso(d.socket, '📡 Tu contenedor ' + s.id + ' vuelve a emitir: quien lo llevaba ha caído en '
            + nombreSistema(ship.systemId) + '.');
        enviaLista(s.dueño);
    }
    if (c) {
        console.log(`[CONTENEDOR] ${ship.name} pierde su carga: contenedor ${c.id} (clave ${c.clave}) en ${ship.systemId}`);
        const k = conectado(ship.token);
        if (k) aviso(k.socket, '📦 Tu carga ha quedado en el contenedor ' + c.id + ', flotando donde caíste. '
            + 'Clave: ' + c.clave + '. Su GPS te dirá dónde está mientras nadie se lo lleve (2 h).');
    }
    enviaLista(ship.token);
    return c;
}

let _ultimoGps = 0;
function tick(dtMs) {
    const caducados = deposito.tick(dtMs);
    for (const c of caducados) {
        for (const id of c.cajas) Cajas.mueve(id, 'contenedor', { tipo: 'perdida', motivo: 'contenedor caducado', t: Date.now() }, 'perdida con el contenedor', '');
        console.log(`[CONTENEDOR] ${c.id} de ${c.dueñoNombre} caduca`);
        enviaLista(c.dueño);
    }
    if (caducados.length) { deposito.guarda(); sincronizaEntidades(); }
    const ahora = Date.now();
    if (ahora - _ultimoGps >= GPS_MS) {
        _ultimoGps = ahora;
        const tokens = new Set();
        for (const c of deposito.todos()) {
            tokens.add(c.dueño);
            if (c.ubicacion.tipo === 'nave') tokens.add(c.ubicacion.token);
        }
        for (const t of tokens) enviaLista(t);
    }
}

let _guardaVida = 0;
function arranca(c) {
    ctx = c;
    sincronizaEntidades();
    let antes = Date.now();
    setInterval(() => {
        try {
            const ahora = Date.now();
            tick(ahora - antes);
            antes = ahora;
            // El reloj de vida se guarda de vez en cuando (no en cada segundo).
            if (++_guardaVida % 30 === 0 && deposito.flotando().length) deposito.guarda();
        } catch (e) { console.error('[CONTENEDORES] tick:', e.stack || e.message); }
    }, 1000).unref();
}

/** Al entrar: su lista, para que vea al momento lo que tiene flotando. */
function alEntrar(ship) {
    if (ship && ship.token) setTimeout(() => enviaLista(ship.token), 500);
}

module.exports = {
    Deposito, deposito, nuevaClave, vacio,
    VIDA_MS, VIDA_MIN_SOLTAR_MS, ALCANCE_NAVE, ALCANCE_PIE, INTENTOS_CLAVE, SEGURIDAD_ALTA, SEGURIDAD_REFUGIO,
    arranca, atiende, alMorir, alEntrar, bloqueoMercado, refugio, sincronizaEntidades,
};
