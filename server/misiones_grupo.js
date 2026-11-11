/**
 * ============================================================
 *  MISIONES DE GRUPO (fase 4 del multijugador)
 *
 *  El pegamento de lo que se hace entre varios pilotos:
 *
 *  CONTRATOS DE ESCUADRON. Un miembro acepta un contrato del tablon "para el
 *  escuadron" (c_contrato_acepta {escuadron: true, reparto}). Cuentan los
 *  miembros que estan EN EL PUESTO: conectados, en el sistema, con la nave a
 *  menos de EN_PUESTO_M de la terminal (o a pie junto a ella). La carga se
 *  mide contra lo que cargan todos juntos; las cajas se asignan a cada uno
 *  segun su sitio libre (contratos.js: asignaCajas) y los estibadores del
 *  puesto las meten en su bodega si cabe -si no, le esperan en el muelle a
 *  su nombre-. Cualquier miembro puede cargar y entregar cualquier caja del
 *  contrato. Al liquidar, la paga y la reputacion se reparten como diga el
 *  lider (c_contrato_reparto {id, reparto: 'iguales'|'cajas'}), a cada uno
 *  este o no conectado. Un CONVOY solo se acepta asi, con 2 pilotos o mas.
 *
 *  DESGUACE A DOS (salvamento.js, tipo 'carguero'): cuando una seccion se
 *  suelta, cada uno de los dos se lleva su botin y la paga del desguace se
 *  reparte entre ellos y sus compañeros de escuadron en el sistema.
 *
 *  ANUNCIOS. Al empezar y al acabar una mision de grupo, el director la
 *  redacta (director.js: redactaGrupo) y sale como noticia al sistema
 *  (s_noticia, tipo 'grupo'), y la radio la cuenta con los nombres.
 *
 *  La escolta va en escoltas.js y el contenedor de botin en contenedores.js.
 * ============================================================
 */
const Cajas = require('./cajas.js');
const Ajustes = require('./ajustes');
const Contratos = require('./contratos.js');
const Director = require('./director.js');
const Grupos = require('./grupos.js');
const Salvamento = require('./salvamento.js');
const Inventario = require('./inventario.js');
const Reputacion = require('./reputacion.js');

const EN_PUESTO_M = 500;           // la nave de un miembro, de la terminal
const A_PIE_M = 60;                // o el piloto a pie

let ctx = null;
const memoria = { frases: [] };
let seq = 0;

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

function nombreSistema(id) {
    const s = ctx && ctx.SOLAR_SYSTEMS[id];
    const n = String((s && s.name) || id || '');
    const i = n.indexOf(' (');
    return (i > 0 ? n.slice(0, i) : n).replace(/^[^\p{L}\p{N}]+/u, '').trim();
}

function nombrePlaneta(p) {
    return String((p && p.name) || 'el planeta').replace(/\s*\([^)]*\)\s*$/, '').replace(/^[^\p{L}\p{N}]+/u, '').trim();
}

/**
 * Una mision de grupo empieza o acaba: noticia al sistema y a la radio.
 * `datos.sistema` es el id del sistema; los nombres, tal cual.
 */
function anuncia(tipo, datos) {
    const d = Object.assign({}, datos);
    const sistemaId = d.sistema || '';
    if (ctx && sistemaId) d.sistema = nombreSistema(sistemaId);
    const texto = Director.redactaGrupo(tipo, d, memoria);
    if (!texto || !ctx) return texto;
    const msg = { type: 's_noticia', id: 'grupo_' + Date.now().toString(36) + '_' + (++seq), tipo: 'grupo', grupo: tipo,
        texto, sistema: sistemaId, pilotos: d.pilotos || [] };
    if (sistemaId) ctx.broadcastEventToSystem(sistemaId, msg);
    else for (const c of ctx.wss.clients) envia(c, msg);
    ctx.Radio.suceso(tipo, d, tipo + ':' + (d.pilotos || []).join(',') + ':' + (d.destino || d.planeta || ''));
    console.log('[GRUPO] ' + texto);
    return texto;
}


// ------------------------------------------------------------ contratos de escuadron

const TEXTOS = {
    sin_grupo: 'No estás en ningún escuadrón.',
    solo_escuadron: 'Un convoy solo lo acepta un escuadrón.',
    faltan_pilotos: 'Hacen falta al menos ' + Ajustes.valor('convoy_min_pilotos') + ' pilotos del escuadrón en el puesto, con la nave aquí.',
    escuadron_pequeno: 'Entre todas las naves del escuadrón que están aquí no cabe tanta carga.',
    encargo_solo: 'Los encargos de otros pilotos se aceptan de uno en uno.',
    no_lider: 'Solo el líder del escuadrón (o quien aceptó) cambia el reparto.',
    reparto_invalido: 'Reparto no válido.',
};

/** Los miembros del escuadron de `ship` que estan en el puesto `puesto`, con lo que puede cargar cada uno. */
function miembrosEnPuesto(ship, puesto) {
    const g = Grupos.social.grupoDe(ship.token);
    if (!g) return null;
    const term = ctx.terminalDe(puesto);
    const r = ctx.puestoPorId(puesto.id);
    const out = [];
    for (const t of g.miembros) {
        const k = conectado(t);
        if (!k || k.ship.isDestroyed || !r || k.ship.systemId !== r.planeta.systemId) continue;
        const s = k.ship;
        const naveCerca = Math.hypot(s.x - term.x, s.y - term.y, s.z - term.z) <= Ajustes.valor('mision_grupo_puesto_m');
        const pieCerca = s.isOnFoot && ctx.distPie(s, term) <= Ajustes.valor('mision_grupo_pie_m');
        if (!naveCerca && !pieCerca && t !== ship.token) continue;
        const kg = Cajas.enBodega(t).reduce((a, c) => a + (c.kg || 0), 0);
        out.push({ token: t, nombre: s.name || '', pesoMax: Math.max(0, ctx.Bodegas.pesoMax(s) - kg), ship: s, socket: k.socket });
    }
    // El que acepta, el primero.
    out.sort((a, b) => (a.token === ship.token ? -1 : 0) - (b.token === ship.token ? -1 : 0));
    return { grupo: g, miembros: out };
}

/** Acepta `id` para el escuadron. Mismo resultado que aceptaContrato, con `estibadas`. */
function aceptaEscuadron(ship, id, reparto) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    let origen = null;
    for (const { puesto } of ctx.mundoContratos().puestos) {
        if (Contratos.ofertas(puesto.id).some((o) => o.id === id)) { origen = puesto; break; }
    }
    if (!origen) return { ok: false, motivo: 'ya_no_esta' };
    if (!ship.isOnFoot || ctx.distPie(ship, ctx.terminalDe(origen)) > ctx.ALCANCE_TERMINAL) return { ok: false, motivo: 'lejos_de_la_terminal' };
    const enPuesto = miembrosEnPuesto(ship, origen);
    if (!enPuesto) return { ok: false, motivo: 'sin_grupo', texto: TEXTOS.sin_grupo };
    const m = ctx.Puestos.modelo(origen);
    const eq = ctx.equipoCarga(ship);
    const r = Contratos.acepta(id, ship, {
        capacidad: ctx.Bodegas.capacidad(ship), nRanuras: m.ranuras.length, frio: eq.frio, contencion: eq.contencion,
        escuadron: { grupoId: enPuesto.grupo.id, reparto, miembros: enPuesto.miembros.map((x) => ({ token: x.token, nombre: x.nombre, pesoMax: x.pesoMax })) },
    });
    if (!r.ok) return Object.assign(r, { texto: TEXTOS[r.motivo] || '' });
    const c = r.contrato;
    // Los estibadores del puesto meten en cada bodega lo que le toca, si cabe.
    const porMiembro = {};
    for (const cid of c.cajaIds) {
        const caja = Cajas.get(cid);
        const x = enPuesto.miembros.find((q) => q.token === caja.token);
        const p = porMiembro[caja.token] || (porMiembro[caja.token] = { total: 0, bodega: 0 });
        p.total++;
        if (!x) continue;
        const posada = x.ship.isLanded || x.ship.isParked || process.env.NAVES_TEST_POSADO === '1';
        if (!posada || Math.hypot(x.ship.x - ctx.terminalDe(origen).x, x.ship.y - ctx.terminalDe(origen).y,
            x.ship.z - ctx.terminalDe(origen).z) > Ajustes.valor('mision_grupo_puesto_m')) continue;
        const sitio = ctx.sitioEnBodega(x.ship, caja, Cajas.enBodega(x.token));
        if (!sitio.ok) continue;
        const mv = Cajas.mueve(cid, 'muelle', {
            tipo: 'bodega', token: x.token, x: sitio.x, y: sitio.y, z: sitio.z, giro: sitio.giro, zona: sitio.zona,
            amarrada: false, anclaje: null,
        }, 'cargada por los estibadores del puesto', sitio.zona);
        if (mv.ok) p.bodega++;
    }
    const nombres = enPuesto.miembros.map((x) => x.nombre);
    for (const x of enPuesto.miembros) {
        ctx.recalculaKgCajas(x.ship);
        ctx.guardaFichaDe(x.ship);
        const p = porMiembro[x.token] || { total: 0, bodega: 0 };
        const muelle = p.total - p.bodega;
        envia(x.socket, { type: 's_contrato_evento', tipo: 'escuadron', contrato: Contratos.paraCliente(c),
            texto: (x.token === ship.token ? 'Aceptas' : ship.name + ' acepta') + ' ' + (c.convoy ? 'el convoy ' : 'el contrato ') + c.id
                + ' para el escuadrón (' + nombres.join(', ') + '). Te tocan ' + p.total + ' cajas'
                + (p.bodega ? ': ' + p.bodega + ' ya en tu bodega (amárralas antes de despegar)' : '')
                + (muelle ? (p.bodega ? ' y ' : ': ') + muelle + ' te esperan en el muelle' : '') + '. Entrega en ' + c.destinoNombre
                + ', Almacén ' + c.bahia + '. Reparto: ' + (c.escuadron.reparto === 'cajas' ? 'por cajas entregadas' : 'a partes iguales') + '.' });
        ctx.enviaMisContratos(x.socket, x.ship);
        ctx.enviaCajas(x.socket, x.ship);
        ctx.IANave.evento(x.ship, 'convoy_aceptado');
    }
    for (const cid of c.cajaIds) ctx.difundeCaja(Cajas.get(cid), ship.systemId);
    console.log(`[GRUPO] ${ship.name} acepta ${c.id} para el escuadron: ${nombres.join(', ')} (${c.nCajas} cajas)`);
    if (c.convoy) {
        anuncia('convoy_inicio', { pilotos: nombres, origen: c.origenNombre, destino: c.destinoNombre, sistema: ship.systemId });
    }
    return Object.assign(r, { estibadas: porMiembro, texto: '' });
}

/** Aplica creditos, reputacion y deuda a un piloto, este conectado o no. */
function pagaA(token, creditos, rep, empresaId, deuda, aviso) {
    const k = conectado(token);
    const obj = k ? k.ship : ctx.Persist.cargaFicha(token);
    if (!obj) return false;
    obj.credits = (obj.credits || 0) + (creditos || 0);
    if (rep) Reputacion.aplica(obj, empresaId || '', rep);
    if (deuda > 0) obj.deuda = (obj.deuda || 0) + deuda;
    if (k) ctx.guardaFichaDe(k.ship);
    else {
        ctx.Persist.guardaEnDisco();
        if (aviso) require('./chat.js').almacen.anotaPrivado(token, { canal: 'privado', de: 'Tablón de carga', para: obj.name || '', texto: aviso, t: Date.now() });
    }
    return true;
}

/**
 * Cierra un contrato de escuadron ya liquidado (Contratos.liquida con
 * escuadron): paga a cada uno su parte y su reputacion, la fianza y la
 * deuda al responsable, y avisa.
 */
function cierraEscuadron(r) {
    const c = r.contrato;
    const entregado = r.recibo.motivo === 'entregado';
    for (const p of r.reparto) {
        const t = (entregado ? 'Contrato ' + c.id + ' liquidado: te tocan ' + p.creditos + ' cr'
            : 'Contrato ' + c.id + ' fallido') + ' (reparto ' + (c.escuadron.reparto === 'cajas' ? 'por cajas' : 'a partes iguales') + ').';
        pagaA(p.token, p.creditos, p.rep, c.empresaId, 0, t);
        const k = conectado(p.token);
        if (k) {
            ctx.recalculaKgCajas(k.ship);
            envia(k.socket, { type: 's_contrato_evento', tipo: entregado ? 'liquidado' : 'fallido',
                recibo: Object.assign({}, r.recibo, { tuParte: p.creditos, reputacion: p.rep }) });
            ctx.enviaMisContratos(k.socket, k.ship);
        }
    }
    const resp = r.responsable;
    if (resp.creditos || resp.deuda) pagaA(resp.token, resp.creditos, 0, '', resp.deuda,
        resp.creditos ? 'Fianza del contrato ' + c.id + ': recuperas ' + resp.creditos + ' cr.' : '');
    if (entregado && r.recibo.total > 0) {
        const r2 = ctx.puestoPorId(c.destino);
        anuncia(c.convoy ? 'convoy_fin' : 'contrato_fin', { pilotos: r.reparto.map((p) => p.nombre), destino: c.destinoNombre,
            origen: c.origenNombre, creditos: r.recibo.total, sistema: r2 ? r2.planeta.systemId : '' });
    }
    console.log(`[GRUPO] ${c.id} ${r.recibo.motivo}: ` + r.reparto.map((p) => p.nombre + ' ' + p.creditos).join(', '));
}

function cambiaReparto(data, ship, socket) {
    const id = String(data.id || '');
    const g = Grupos.social.grupoDe(ship.token);
    const r = Contratos.cambiaReparto(id, ship.token, String(data.reparto || ''), !!g && g.lider === ship.token);
    envia(socket, { type: 's_contrato_result', accion: 'reparto', ok: !!r.ok, motivo: r.motivo || '',
        texto: r.ok ? 'Reparto: ' + (r.contrato.escuadron.reparto === 'cajas' ? 'por cajas entregadas' : 'a partes iguales') + '.'
            : (TEXTOS[r.motivo] || r.motivo) });
    if (!r.ok) return;
    for (const m of r.contrato.escuadron.miembros) {
        const k = conectado(m.token);
        if (!k) continue;
        ctx.enviaMisContratos(k.socket, k.ship);
        if (m.token !== ship.token) envia(k.socket, { type: 's_social_aviso', texto: ship.name + ' cambia el reparto de ' + id + ': '
            + (r.contrato.escuadron.reparto === 'cajas' ? 'por cajas entregadas' : 'a partes iguales') + '.' });
    }
}


// ------------------------------------------------------------ desguace a dos

/** Una seccion del carguero se ha soltado (Salvamento.accion con coop). */
function desguace(r, inc, ship) {
    const planeta = ctx.ships.get(inc.planetId);
    const tokens = r.pilotos.map((p) => p.token);
    // Cada uno, su botin y un poco de reputacion.
    for (const p of r.pilotos) {
        const k = conectado(p.token);
        if (!k) continue;
        const inv = ctx.invDe(k.ship);
        const noCupo = [];
        for (const b of r.botines[p.token] || []) {
            const queda = Inventario.mete(inv, b.id, b.n);
            if (queda > 0) noCupo.push({ id: b.id, n: queda });
        }
        Reputacion.aplica(k.ship, '', Ajustes.valor('salv_rep_coop'));
        ctx.enviaInventario(k.socket, k.ship);
        ctx.IANave.evento(k.ship, 'desguace_coop');
        ctx.guardaFichaDe(k.ship);
        if (k.ship !== ship) {
            envia(k.socket, Object.assign({ type: 's_salvamento_resultado', id: inc.id, idx: r.elemento }, r,
                { botin: r.botines[p.token] || [], noCupo, botines: undefined, pilotos: r.pilotos.map((x) => ({ nombre: x.nombre, rol: x.rol })) }));
        } else {
            r.botin = r.botines[p.token] || [];
            r.noCupo = noCupo;
        }
    }
    // La paga del desguace: los dos y sus compañeros de escuadron en el sistema.
    const companeros = (t) => {
        const g = Grupos.social.grupoDe(t);
        if (!g) return [];
        return g.miembros.filter((m) => { const k = conectado(m); return k && k.ship.systemId === inc.systemId; });
    };
    const reparto = Salvamento.repartoCoop(r.recompensa, tokens, companeros);
    const nombres = r.pilotos.map((p) => p.nombre).join(' y ');
    for (const x of reparto) {
        require('./comercio.js').abona(x.token, x.creditos, '🏗️ Desguace de una sección del carguero (' + nombres + '): te tocan '
            + x.creditos + ' cr.');
    }
    r.reparto = reparto.map((x) => ({ nombre: Grupos.nombreDe(x.token), creditos: x.creditos }));
    console.log(`[SALVAMENTO] desguace ${inc.id} #${r.elemento}: ${nombres}; reparto ` + r.reparto.map((x) => x.nombre + ' ' + x.creditos).join(', '));
    if (r.terminado) {
        anuncia('desguace_fin', { pilotos: r.participantes || r.pilotos.map((p) => p.nombre), planeta: nombrePlaneta(planeta),
            sistema: inc.systemId });
    }
    // Sin tokens hacia el cliente.
    delete r.botines;
    r.pilotos = r.pilotos.map((x) => ({ nombre: x.nombre, rol: x.rol }));
    return r;
}


function atiende(data, ship, socket) {
    if (data.type === 'c_contrato_reparto') { cambiaReparto(data, ship, socket); return true; }
    return false;
}

function arranca(c) {
    ctx = c;
}

module.exports = {
    EN_PUESTO_M, arranca, atiende, anuncia, aceptaEscuadron, cierraEscuadron, desguace, miembrosEnPuesto,
};
