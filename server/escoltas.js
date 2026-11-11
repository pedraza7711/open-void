/**
 * ============================================================
 *  ESCOLTAS
 *
 *  Un piloto mercante publica "busco escolta": a que puesto va y cuanto
 *  paga. El pago sale de su cuenta y queda en GARANTIA (como los encargos de
 *  comercio.js): no lo tiene nadie hasta que se cierre.
 *
 *  Un escolta lo acepta estando cerca (mismo sistema, a menos de ACEPTA_M, o
 *  posados en la misma ciudad) y, si los dos vuelan, se pone en formacion con
 *  el. En ese momento se apunta LA CARGA del mercante: las cajas de su bodega
 *  (con su valor) y el mineral.
 *
 *  Se cierra cuando el mercante llega -posado, a menos de LLEGADA_M de la
 *  terminal del puesto de destino-:
 *   - el escolta tiene que estar cerca (mismo sistema, a menos de CERCA_M):
 *     si no, no escoltaba a nadie y no cobra;
 *   - cobra la parte de la garantia que llega de la carga, por VALOR: la
 *     carga intacta, todo; la mitad de la carga, la mitad.
 *  Si el mercante MUERE, se cierra en el acto y el escolta no cobra (la carga
 *  ha caido en un contenedor: el trabajo era que eso no pasara). Si el
 *  escolta abandona, no cobra. Si el mercante lo cancela con el escolta ya
 *  en marcha, el escolta se lleva CANCELA_FRACCION por las molestias. Lo que
 *  no se gana vuelve al mercante, este o no conectado.
 *
 *  El plazo corre con el mercante conectado (PLAZO_S): pasado, falla.
 *  Persistente en data/escoltas.json. `Tablon` es la logica pura
 *  (tests/escoltas.js); el pegamento con los sockets va abajo.
 * ============================================================
 */
const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Cajas = require('./cajas.js');
const Economy = require('./economy.js');

const PAGO_MIN = 200;
const PAGO_MAX = 1000000;
const VIDA_PUBLICADA_MS = 60 * 60 * 1000;
const PLAZO_S = 90 * 60;
const ACEPTA_M = 5000;
const CERCA_M = 4000;
const LLEGADA_M = 600;
const CANCELA_FRACCION = 0.3;
const ESTADO_MS = 2000;
const SEPARACION = 60;

/** El valor de una caja para la escolta: su valor, o el del mineral si es refinado. */
function valorCaja(k) {
    if (!k) return 0;
    return k.valor || Economy.valorRefinado(k, null) || 0;
}

/** La carga de un piloto, para apuntarla: cajas de la bodega y mineral. */
function cargaDe(cajas, cargoHold) {
    const out = { cajas: {}, mineral: {}, valor: 0 };
    for (const k of cajas) {
        const v = valorCaja(k);
        out.cajas[k.id] = v;
        out.valor += v;
    }
    for (const [ore, n] of Object.entries(cargoHold || {})) {
        const u = Math.floor(n || 0);
        if (u <= 0) continue;
        out.mineral[ore] = u;
        out.valor += u * (Economy.ORE_BASE_PRICE[ore] || 0);
    }
    out.valor = Math.round(out.valor);
    return out;
}

/**
 * Que fraccion (0-1) del valor apuntado sigue a bordo: las cajas que siguen
 * (por su valor de entonces) y el mineral hasta lo que habia (lo de mas no
 * cuenta: no se escolta lo que se compro por el camino).
 */
function fraccion(antes, ahora) {
    if (!antes || !(antes.valor > 0)) return 0;
    let v = 0;
    for (const [id, val] of Object.entries(antes.cajas)) if (ahora.cajas[id] !== undefined) v += val;
    for (const [ore, n] of Object.entries(antes.mineral)) {
        v += Math.min(n, ahora.mineral[ore] || 0) * (Economy.ORE_BASE_PRICE[ore] || 0);
    }
    return Math.max(0, Math.min(1, v / antes.valor));
}


class Tablon {
    constructor(archivo) {
        this.archivo = archivo;
        this.seq = 300;
        this.lista = {};
    }

    carga() {
        if (!this.archivo || !fs.existsSync(this.archivo)) return;
        try {
            const b = JSON.parse(fs.readFileSync(this.archivo, 'utf8'));
            this.lista = b.escoltas || {};
            this.seq = b.seq || this.seq;
        } catch (e) {
            console.error('[ESCOLTAS] escoltas.json ilegible, se empieza limpio:', e.message);
        }
    }

    guarda() {
        if (!this.archivo) return;
        const tmp = this.archivo + '.tmp';
        try {
            fs.mkdirSync(path.dirname(this.archivo), { recursive: true });
            fs.writeFileSync(tmp, JSON.stringify({ seq: this.seq, escoltas: this.lista }));
            fs.renameSync(tmp, this.archivo);
        } catch (e) {
            console.error('[ESCOLTAS] no se pudo guardar:', e.message);
        }
    }

    get(id) { return this.lista[id] || null; }
    publicadas() { return Object.values(this.lista).filter((e) => e.estado === 'publicada'); }
    enCurso() { return Object.values(this.lista).filter((e) => e.estado === 'en_curso'); }
    deMercante(token) { return Object.values(this.lista).filter((e) => e.mercante === token); }
    deEscolta(token) { return Object.values(this.lista).filter((e) => e.escolta === token); }

    /** Publica. `destino` {id, nombre, sistema}; `carga` (cargaDe). Cobra la garantia. */
    publica(ship, datos, carga, ahora = Date.now()) {
        if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
        const pago = datos.pago;
        if (!Number.isInteger(pago) || pago < Ajustes.valor('escolta_pago_min') || pago > PAGO_MAX) return { ok: false, motivo: 'pago_invalido' };
        if ((ship.credits || 0) < pago) return { ok: false, motivo: 'sin_creditos' };
        if (!datos.destino || !datos.destino.id) return { ok: false, motivo: 'sin_destino' };
        if (!carga || !(carga.valor > 0)) return { ok: false, motivo: 'sin_carga' };
        if (this.deMercante(ship.token).some((e) => e.estado === 'publicada' || e.estado === 'en_curso')) {
            return { ok: false, motivo: 'ya_tienes' };
        }
        this.seq += 1;
        const e = {
            id: 'S' + this.seq,
            mercante: ship.token, mercanteNombre: ship.name || '',
            sistema: ship.systemId,
            destino: datos.destino.id, destinoNombre: datos.destino.nombre || '', destinoSistema: datos.destino.sistema || '',
            pago, estado: 'publicada', valorCarga: carga.valor,
            creado: ahora, caduca: ahora + (Ajustes.valor('escolta_vida_min') * 60000),
            escolta: '', escoltaNombre: '', usadoS: 0, plazoS: (Ajustes.valor('escolta_plazo_min') * 60),
        };
        ship.credits -= pago;
        this.lista[e.id] = e;
        this.guarda();
        return { ok: true, escolta: e };
    }

    /** El escolta acepta. `carga`: la del mercante en este momento. */
    acepta(id, ship, carga, ahora = Date.now()) {
        const e = this.get(id);
        if (!e || e.estado !== 'publicada') return { ok: false, motivo: 'ya_no_esta' };
        if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
        if (e.mercante === ship.token) return { ok: false, motivo: 'tu_mismo' };
        if (this.deEscolta(ship.token).some((x) => x.estado === 'en_curso')) return { ok: false, motivo: 'ya_escoltas' };
        if (!carga || !(carga.valor > 0)) return { ok: false, motivo: 'sin_carga' };
        e.estado = 'en_curso';
        e.escolta = ship.token;
        e.escoltaNombre = ship.name || '';
        e.aceptada = ahora;
        e.carga = carga;
        e.valorCarga = carga.valor;
        this.guarda();
        return { ok: true, escolta: e };
    }

    /**
     * Cierra una escolta en curso o publicada. `motivo`: 'llegada' (con
     * `fraccionLlega` y `escoltaCerca`), 'muerte', 'abandono', 'cancela',
     * 'plazo', 'retirada', 'caducada'. Devuelve {pagoEscolta, devolucion}:
     * lo que va a cada uno (el pegamento lo abona).
     */
    cierra(id, motivo, datos = {}, ahora = Date.now()) {
        const e = this.get(id);
        if (!e || (e.estado !== 'en_curso' && e.estado !== 'publicada')) return { ok: false, motivo: 'ya_no_esta' };
        let pagoEscolta = 0;
        if (e.estado === 'en_curso') {
            if (motivo === 'llegada' && datos.escoltaCerca) pagoEscolta = Math.round(e.pago * Math.max(0, Math.min(1, datos.fraccionLlega || 0)));
            else if (motivo === 'cancela') pagoEscolta = Math.round(e.pago * Ajustes.valor('escolta_cancela'));
        }
        e.estado = motivo === 'llegada' ? (pagoEscolta > 0 ? 'cumplida' : 'fallida')
            : (motivo === 'retirada' || motivo === 'caducada' ? motivo : 'fallida');
        e.motivo = motivo;
        e.cerrada = ahora;
        e.pagado = pagoEscolta;
        e.fraccion = datos.fraccionLlega;
        const devolucion = e.pago - pagoEscolta;
        // Las cerradas se quedan un rato para el historial y se purgan en el tick.
        this.guarda();
        return { ok: true, escolta: e, pagoEscolta, devolucion };
    }

    /** Las publicadas que nadie acepto a tiempo, y las cerradas de hace mas de un dia (se olvidan). */
    caducadas(ahora = Date.now()) {
        const out = this.publicadas().filter((e) => e.caduca <= ahora);
        for (const e of Object.values(this.lista)) {
            if (e.cerrada && ahora - e.cerrada > 24 * 3600 * 1000) delete this.lista[e.id];
        }
        return out;
    }

    /** Lo que ve un piloto de una escolta (sin tokens). */
    paraCliente(e, token) {
        return {
            id: e.id, mercante: e.mercanteNombre, escolta: e.escoltaNombre, sistema: e.sistema,
            destino: e.destino, destinoNombre: e.destinoNombre, destinoSistema: e.destinoSistema,
            pago: e.pago, estado: e.estado, valorCarga: e.valorCarga, caduca: e.caduca,
            usadoS: Math.round(e.usadoS || 0), plazoS: e.plazoS, pagado: e.pagado, motivo: e.motivo || '',
            mio: e.mercante === token, escolto: e.escolta === token,
        };
    }
}


// ============================================================
//  PEGAMENTO
// ============================================================

const tablon = new Tablon(path.join(require('./rutas.js').DATA, 'escoltas.json'));
tablon.carga();
let ctx = null;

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
    sin_sesion: 'Sin sesión.',
    pago_invalido: 'El pago tiene que ser entre ' + Ajustes.valor('escolta_pago_min') + ' y ' + PAGO_MAX + ' créditos.',
    sin_creditos: 'No tienes esos créditos.',
    sin_destino: 'Elige a qué puesto vas.',
    sin_carga: 'No llevas carga que escoltar.',
    ya_tienes: 'Ya tienes una escolta publicada o en marcha.',
    ya_no_esta: 'Esa escolta ya no está.',
    tu_mismo: 'No puedes escoltarte a ti mismo.',
    ya_escoltas: 'Ya estás escoltando a alguien.',
    lejos: 'Tienes que estar cerca del mercante: mismo sistema, a menos de ' + (Ajustes.valor('escolta_acepta_m') / 1000) + ' km.',
    otro_sistema: 'El mercante está en otro sistema.',
    no_conectado: 'El mercante no está conectado.',
    no_es_tuya: 'Esa escolta no es tuya.',
    muerto: 'Con la nave destruida, no.',
};
function texto(m) { return TEXTOS[m] || m; }

function resultado(socket, accion, r) {
    envia(socket, { type: 's_escolta_result', accion, ok: !!r.ok, motivo: r.motivo || '', texto: r.ok ? (r.texto || '') : texto(r.motivo) });
}

function avisa(token, t) {
    const k = conectado(token);
    if (k) return envia(k.socket, { type: 's_escolta_aviso', texto: t });
    const f = ctx.Persist.cargaFicha(token);
    if (f) require('./chat.js').almacen.anotaPrivado(token, { canal: 'privado', de: 'Gremio de escoltas', para: f.name || '', texto: t, t: Date.now() });
}

function abona(token, n, t) {
    if (n > 0) require('./comercio.js').abona(token, n, t);
    else if (t) avisa(token, t);
}

function cargaAhora(ship) {
    return cargaDe(Cajas.enBodega(ship.token), ship.cargoHold);
}

function puestoDestino(id) {
    const r = ctx.puestoPorId(String(id || ''));
    return r ? { id: r.puesto.id, nombre: r.puesto.nombre, sistema: r.planeta.systemId, r } : null;
}

function nombreSistema(id) {
    const s = ctx && ctx.SOLAR_SYSTEMS[id];
    const n = String((s && s.name) || id || '');
    const i = n.indexOf(' (');
    return i > 0 ? n.slice(0, i) : n;
}

function enviaTablon(socket, ship) {
    // Los destinos: los puestos del mundo, los de su sistema primero.
    const destinos = ctx.mundoContratos().puestos.map(({ puesto, planeta }) => ({ id: puesto.id, nombre: puesto.nombre,
        sistema: planeta.systemId, sistemaNombre: nombreSistema(planeta.systemId) }))
        .sort((a, b) => (a.sistema === ship.systemId ? 0 : 1) - (b.sistema === ship.systemId ? 0 : 1) || a.nombre.localeCompare(b.nombre))
        .slice(0, 60);
    envia(socket, {
        type: 's_escoltas',
        publicadas: tablon.publicadas().map((e) => Object.assign(tablon.paraCliente(e, ship.token), { sistemaNombre: nombreSistema(e.sistema) })),
        mias: tablon.deMercante(ship.token).concat(tablon.deEscolta(ship.token)).map((e) => tablon.paraCliente(e, ship.token)),
        destinos, pagoMin: Ajustes.valor('escolta_pago_min'), valorCarga: cargaAhora(ship).valor,
    });
}

function publica(data, ship, socket) {
    const d = puestoDestino(data.destino);
    const r = tablon.publica(ship, { destino: d, pago: Number(data.pago) }, cargaAhora(ship));
    if (!r.ok) return resultado(socket, 'publica', r);
    ctx.guardaFichaDe(ship);
    const e = r.escolta;
    console.log(`[ESCOLTA] ${ship.name} busca escolta hasta ${e.destinoNombre}: ${e.pago} cr`);
    resultado(socket, 'publica', { ok: true, texto: 'Publicado: buscas escolta hasta ' + e.destinoNombre + '. ' + e.pago + ' cr en garantía.' });
    // Que se entere el sistema: una linea en el chat local y la lista a quien la mire.
    ctx.broadcastEventToSystem(ship.systemId, { type: 's_escolta_aviso', texto: '🛡️ ' + ship.name + ' busca escolta hasta '
        + e.destinoNombre + ' (' + e.pago + ' cr). Mira el tablón de escoltas [F7].' });
    enviaTablon(socket, ship);
}

function motivoCerca(a, b) {
    if (a.isDestroyed || b.isDestroyed) return 'muerto';
    if (a.systemId !== b.systemId) return 'otro_sistema';
    const ca = ctx.landedCityOf(a), cb = ctx.landedCityOf(b);
    if (ca && cb && ca === cb) return '';
    return Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z) <= Ajustes.valor('escolta_acepta_m') ? '' : 'lejos';
}

function acepta(data, ship, socket) {
    const e = tablon.get(String(data.id || ''));
    if (!e || e.estado !== 'publicada') return resultado(socket, 'acepta', { ok: false, motivo: 'ya_no_esta' });
    if (e.mercante === ship.token) return resultado(socket, 'acepta', { ok: false, motivo: 'tu_mismo' });
    const m = conectado(e.mercante);
    if (!m) return resultado(socket, 'acepta', { ok: false, motivo: 'no_conectado' });
    const lejos = motivoCerca(ship, m.ship);
    if (lejos) return resultado(socket, 'acepta', { ok: false, motivo: lejos });
    const r = tablon.acepta(e.id, ship, cargaAhora(m.ship));
    if (!r.ok) return resultado(socket, 'acepta', r);
    // En formacion con el mercante, si los dos vuelan.
    const Formacion = require('./formacion.js');
    if (!Formacion.motivoNo(ship, m.ship) && !Formacion.empieza(ship, m.ship, SEPARACION, ctx.ships.values())) {
        ship.lockedTargetId = m.ship.id;
        envia(socket, { type: 's_formacion', estado: 'uniendose', targetId: m.ship.id, distance: ship.formacionDist, escolta: true });
    }
    console.log(`[ESCOLTA] ${ship.name} escolta a ${e.mercanteNombre} hasta ${e.destinoNombre}`);
    resultado(socket, 'acepta', { ok: true, texto: 'Escoltas a ' + e.mercanteNombre + ' hasta ' + e.destinoNombre
        + '. Cobras si llega con la carga: ' + e.pago + ' cr si llega toda.' });
    envia(m.socket, { type: 's_escolta_aviso', texto: '🛡️ ' + ship.name + ' acepta escoltarte hasta ' + e.destinoNombre + '.' });
    require('./misiones_grupo.js').anuncia('escolta_inicio', { pilotos: [e.mercanteNombre, ship.name], mercante: e.mercanteNombre,
        escolta: ship.name, destino: e.destinoNombre, sistema: ship.systemId });
    enviaTablon(socket, ship);
    enviaTablon(m.socket, m.ship);
}

/** Cierra y abona. */
function cierra(e, motivo, datos = {}) {
    const r = tablon.cierra(e.id, motivo, datos);
    if (!r.ok) return r;
    const textos = {
        llegada: r.pagoEscolta > 0
            ? `🛡️ ${e.mercanteNombre} llega a ${e.destinoNombre} con el ${Math.round((datos.fraccionLlega || 0) * 100)} % de la carga.`
            : `🛡️ ${e.mercanteNombre} llega a ${e.destinoNombre}, pero su escolta no estaba con él.`,
        muerte: `🛡️ ${e.mercanteNombre} ha caído antes de llegar a ${e.destinoNombre}: la escolta falla.`,
        abandono: `🛡️ ${e.escoltaNombre} abandona la escolta de ${e.mercanteNombre}.`,
        cancela: `🛡️ ${e.mercanteNombre} cancela la escolta hasta ${e.destinoNombre}.`,
        plazo: `🛡️ La escolta de ${e.mercanteNombre} hasta ${e.destinoNombre} se queda sin plazo.`,
        retirada: `🛡️ Retiras tu petición de escolta.`,
        caducada: `🛡️ Nadie aceptó tu petición de escolta hasta ${e.destinoNombre}.`,
    };
    const t = textos[motivo] || 'Escolta cerrada.';
    if (e.escolta) abona(e.escolta, r.pagoEscolta, t + (r.pagoEscolta > 0 ? ' Cobras ' + r.pagoEscolta + ' cr.' : ' No cobras.'));
    abona(e.mercante, r.devolucion, t + (r.devolucion > 0 ? ' Recuperas ' + r.devolucion + ' cr de la garantía.' : ''));
    console.log(`[ESCOLTA] ${e.id} ${motivo}: escolta ${r.pagoEscolta}, devuelto ${r.devolucion}`);
    if (motivo === 'llegada' && r.pagoEscolta > 0) {
        require('./misiones_grupo.js').anuncia('escolta_fin', { pilotos: [e.mercanteNombre, e.escoltaNombre], mercante: e.mercanteNombre,
            escolta: e.escoltaNombre, destino: e.destinoNombre, sistema: e.destinoSistema || e.sistema, creditos: r.pagoEscolta });
        for (const tok of [e.mercante, e.escolta]) {
            const k = conectado(tok);
            if (k) ctx.IANave.evento(k.ship, 'escolta_cumplida');
        }
    }
    for (const tok of [e.mercante, e.escolta]) {
        const k = tok && conectado(tok);
        if (k) { enviaTablon(k.socket, k.ship); envia(k.socket, { type: 's_escolta', activa: null }); }
    }
    return r;
}

function retira(data, ship, socket) {
    const e = tablon.get(String(data.id || ''));
    if (!e) return resultado(socket, 'retira', { ok: false, motivo: 'ya_no_esta' });
    if (e.mercante !== ship.token && e.escolta !== ship.token) return resultado(socket, 'retira', { ok: false, motivo: 'no_es_tuya' });
    let motivo;
    if (e.estado === 'publicada' && e.mercante === ship.token) motivo = 'retirada';
    else if (e.estado === 'en_curso') motivo = e.mercante === ship.token ? 'cancela' : 'abandono';
    else return resultado(socket, 'retira', { ok: false, motivo: 'ya_no_esta' });
    cierra(e, motivo);
    resultado(socket, 'retira', { ok: true, texto: 'Hecho.' });
}

function atiende(data, ship, socket) {
    switch (data.type) {
        case 'c_escoltas_pide': enviaTablon(socket, ship); return true;
        case 'c_escolta_publica': publica(data, ship, socket); return true;
        case 'c_escolta_acepta': acepta(data, ship, socket); return true;
        case 'c_escolta_retira': retira(data, ship, socket); return true;
        default: return false;
    }
}

/** El mercante ha muerto: su escolta falla. (Llamar ANTES de soltar la carga.) */
function alMorir(ship) {
    if (!ctx || !ship.token) return;
    for (const e of tablon.deMercante(ship.token)) if (e.estado === 'en_curso') cierra(e, 'muerte');
}

function llegado(ship, e) {
    const d = puestoDestino(e.destino);
    if (!d || d.sistema !== ship.systemId) return false;
    const posado = ship.isLanded || ship.isParked || ship.isOnFoot || process.env.NAVES_TEST_POSADO === '1';
    if (!posado) return false;
    const t = ctx.terminalDe(d.r.puesto);
    return Math.hypot(ship.x - t.x, ship.y - t.y, ship.z - t.z) <= Ajustes.valor('escolta_llegada_m');
}

let _ultimoEstado = 0;
function tick() {
    const ahora = Date.now();
    for (const e of tablon.caducadas(ahora)) cierra(e, 'caducada');
    const estado = ahora - _ultimoEstado >= ESTADO_MS;
    if (estado) _ultimoEstado = ahora;
    for (const e of tablon.enCurso()) {
        const m = conectado(e.mercante);
        if (!m) continue;
        e.usadoS = (e.usadoS || 0) + 1;
        const es = conectado(e.escolta);
        if (llegado(m.ship, e)) {
            const cerca = !!es && es.ship.systemId === m.ship.systemId && !es.ship.isDestroyed
                && Math.hypot(es.ship.x - m.ship.x, es.ship.y - m.ship.y, es.ship.z - m.ship.z) <= Ajustes.valor('escolta_cerca_m');
            cierra(e, 'llegada', { escoltaCerca: cerca, fraccionLlega: fraccion(e.carga, cargaAhora(m.ship)) });
            continue;
        }
        if (e.usadoS > e.plazoS) { cierra(e, 'plazo'); continue; }
        if (estado) {
            // Cada uno ve donde esta el otro (marcador en el HUD).
            const de = (k) => (k ? { nombre: k.ship.name, id: k.ship.id, sistema: k.ship.systemId,
                x: Math.round(k.ship.x), y: Math.round(k.ship.y), z: Math.round(k.ship.z) } : null);
            const base = { id: e.id, destino: e.destino, destinoNombre: e.destinoNombre, pago: e.pago,
                fraccion: Math.round(fraccion(e.carga, cargaAhora(m.ship)) * 100) / 100, usadoS: e.usadoS, plazoS: e.plazoS };
            envia(m.socket, { type: 's_escolta', activa: Object.assign({ papel: 'mercante', otro: de(es) }, base) });
            if (es) envia(es.socket, { type: 's_escolta', activa: Object.assign({ papel: 'escolta', otro: de(m) }, base) });
        }
    }
    if (estado && tablon.enCurso().length) tablon.guarda();
}

function arranca(c) {
    ctx = c;
    setInterval(() => {
        try { tick(); } catch (e) { console.error('[ESCOLTAS] tick:', e.stack || e.message); }
    }, 1000).unref();
}

module.exports = {
    Tablon, tablon, cargaDe, fraccion, valorCaja,
    PAGO_MIN, ACEPTA_M, CERCA_M, LLEGADA_M, CANCELA_FRACCION, PLAZO_S,
    arranca, atiende, alMorir,
};
