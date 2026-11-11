/**
 * ============================================================
 *  ESCUADRONES, AMIGOS Y FICHA DEL PILOTO
 *
 *  Lo que convierte cruzarse con alguien en volver a buscarlo.
 *
 *  ESCUADRON. Hasta MAX_MIEMBROS pilotos con un lider. Se invita con
 *  /invitar Nombre o desde la nave fijada; el invitado acepta o rechaza
 *  (la invitacion caduca a los INVITACION_MS). Quien invita sin escuadron
 *  lo funda al aceptar el otro, y queda de lider. Solo el lider invita,
 *  expulsa, pasa el mando y pide la formacion. Si el lider se va, manda el
 *  siguiente; con un solo piloto el escuadron se disuelve. Los miembros
 *  siguen siendolo desconectados: el escuadron sobrevive a la noche.
 *  Cada segundo, cada miembro conectado recibe donde estan los demas
 *  (s_grupo), aunque esten en otro sistema: con eso pinta los marcadores
 *  del HUD y del mapa F4.
 *
 *  FORMACION DEL ESCUADRON. El lider la pide y los demas se van solos a su
 *  hueco en la V (formacion.js) en cuanto pueden: mismo sistema, en vuelo,
 *  a menos de 20 km. Quien toca los mandos se suelta y no se le vuelve a
 *  enganchar hasta que pida /formar. Si es la guia la que se posa o se va,
 *  no es culpa de nadie: se vuelve a formar cuando se pueda.
 *
 *  AMIGOS. /amigo Nombre lo apunta en tu lista; si el otro tambien te tiene,
 *  sois amigos y cada uno ve si el otro esta conectado y en que sistema, y
 *  le llega un aviso cuando entra. Sin reciprocidad no se ve nada: nadie
 *  puede seguirle la pista a otro solo con apuntarlo.
 *
 *  FICHA. Lo publico de un piloto: nombre, nave, reputacion, escuadron y
 *  cuando se le vio por ultima vez. NUNCA creditos ni bodega.
 *
 *  Todo va por TOKEN (el nombre puede cambiar de mayusculas, el token no).
 *  Se guarda en data/grupos.json, con escritura atomica como chat.json.
 *  `Social` es la logica pura y se prueba sin servidor (tests/grupos.js);
 *  lo de abajo es el pegamento con los sockets.
 * ============================================================
 */
const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Formacion = require('./formacion.js');

const MAX_MIEMBROS = 5;
const INVITACION_MS = 2 * 60 * 1000;
const AMIGOS_MAX = 100;
const SEPARACION_GRUPO = 50;     // m entre naves de la V del escuadron


class Social {
    constructor(archivo) {
        this.archivo = archivo;
        this.grupos = {};            // id -> {id, lider, miembros: [tokens], formacion}
        this.amigos = {};            // token -> [tokens]
        this.seq = 0;
        this.invitaciones = new Map();   // token invitado -> {de, grupoId, t}
        this.sueltos = new Map();        // grupoId -> Set de tokens fuera de la V
        this.sucio = false;
    }

    // ------------------------------------------------------- disco

    carga() {
        if (!this.archivo || !fs.existsSync(this.archivo)) return;
        try {
            const b = JSON.parse(fs.readFileSync(this.archivo, 'utf8'));
            this.grupos = b.grupos || {};
            this.amigos = b.amigos || {};
            this.seq = b.seq || 0;
        } catch (e) {
            console.error('[GRUPOS] grupos.json ilegible, se empieza limpio:', e.message);
        }
    }

    guarda() {
        if (!this.archivo || !this.sucio) return;
        this.sucio = false;
        const tmp = this.archivo + '.tmp';
        try {
            fs.mkdirSync(path.dirname(this.archivo), { recursive: true });
            fs.writeFileSync(tmp, JSON.stringify({ grupos: this.grupos, amigos: this.amigos, seq: this.seq }));
            fs.renameSync(tmp, this.archivo);
        } catch (e) {
            console.error('[GRUPOS] no se pudo guardar:', e.message);
        }
    }

    // ------------------------------------------------------- escuadron

    grupoDe(token) {
        if (!token) return null;
        for (const g of Object.values(this.grupos)) if (g.miembros.includes(token)) return g;
        return null;
    }

    /** {ok} o {ok:false, motivo}. Deja la invitacion pendiente para `a`. */
    invita(de, a, ahora) {
        if (!de || !a) return { ok: false, motivo: 'sin_piloto' };
        if (de === a) return { ok: false, motivo: 'tu_mismo' };
        const g = this.grupoDe(de);
        if (g && g.lider !== de) return { ok: false, motivo: 'no_lider' };
        const suyo = this.grupoDe(a);
        if (suyo) return { ok: false, motivo: g && suyo.id === g.id ? 'ya_esta' : 'ya_en_grupo' };
        if (g && g.miembros.length >= Ajustes.valor('grupo_max')) return { ok: false, motivo: 'lleno' };
        this.invitaciones.set(a, { de, grupoId: g ? g.id : null, t: ahora });
        return { ok: true };
    }

    invitacionDe(token, ahora) {
        const inv = this.invitaciones.get(token);
        if (!inv) return null;
        if (ahora - inv.t > (Ajustes.valor('grupo_invitacion_s') * 1000)) { this.invitaciones.delete(token); return null; }
        return inv;
    }

    /** Acepta la invitacion pendiente. {ok, grupo} o {ok:false, motivo}. */
    acepta(token, ahora) {
        const inv = this.invitacionDe(token, ahora);
        if (!inv) return { ok: false, motivo: 'sin_invitacion' };
        this.invitaciones.delete(token);
        if (this.grupoDe(token)) return { ok: false, motivo: 'ya_en_grupo' };
        // Lo que vale es donde esta HOY quien invito, no donde estaba al invitar.
        let g = this.grupoDe(inv.de);
        if (g && g.lider !== inv.de) return { ok: false, motivo: 'caducada' };
        if (!g && inv.grupoId) return { ok: false, motivo: 'caducada' };
        if (g && g.miembros.length >= Ajustes.valor('grupo_max')) return { ok: false, motivo: 'lleno' };
        if (!g) {
            const id = 'g' + (++this.seq);
            g = { id, lider: inv.de, miembros: [inv.de], formacion: false };
            this.grupos[id] = g;
        }
        g.miembros.push(token);
        this.sucio = true;
        return { ok: true, grupo: g };
    }

    rechaza(token) {
        const inv = this.invitaciones.get(token) || null;
        this.invitaciones.delete(token);
        return inv;
    }

    /** Sale del escuadron. {grupo, disuelto, lider} o null si no estaba en ninguno. */
    sale(token) {
        const g = this.grupoDe(token);
        if (!g) return null;
        g.miembros = g.miembros.filter((t) => t !== token);
        const s = this.sueltos.get(g.id);
        if (s) s.delete(token);
        this.sucio = true;
        if (g.miembros.length <= 1) {
            delete this.grupos[g.id];
            this.sueltos.delete(g.id);
            return { grupo: g, disuelto: true, lider: null };
        }
        const liderAntes = g.lider;
        if (g.lider === token) g.lider = g.miembros[0];
        return { grupo: g, disuelto: false, lider: g.lider, liderAntes };
    }

    /** El lider echa a alguien. Motivo o null. */
    expulsa(lider, objetivo) {
        const g = this.grupoDe(lider);
        if (!g) return 'sin_grupo';
        if (g.lider !== lider) return 'no_lider';
        if (lider === objetivo) return 'tu_mismo';
        if (!g.miembros.includes(objetivo)) return 'no_esta';
        this.sale(objetivo);
        return null;
    }

    /** El lider pasa el mando a otro miembro. Motivo o null. */
    pasaMando(lider, otro) {
        const g = this.grupoDe(lider);
        if (!g) return 'sin_grupo';
        if (g.lider !== lider) return 'no_lider';
        if (!g.miembros.includes(otro)) return 'no_esta';
        g.lider = otro;
        this.sucio = true;
        return null;
    }

    /**
     * /formar. El lider la enciende o apaga para todos (encenderla vuelve a
     * enganchar a los sueltos); un miembro solo puede volver a ella.
     * Devuelve {formacion, quien:'lider'|'miembro'} o {motivo}.
     */
    pideFormacion(token, si) {
        const g = this.grupoDe(token);
        if (!g) return { motivo: 'sin_grupo' };
        if (g.lider === token) {
            g.formacion = si === undefined ? !g.formacion : !!si;
            this.sueltos.delete(g.id);
            this.sucio = true;
            return { formacion: g.formacion, quien: 'lider' };
        }
        if (!g.formacion) return { motivo: 'sin_formacion' };
        const s = this.sueltos.get(g.id);
        if (s) s.delete(token);
        return { formacion: true, quien: 'miembro' };
    }

    suelta(token) {
        const g = this.grupoDe(token);
        if (!g) return;
        if (!this.sueltos.has(g.id)) this.sueltos.set(g.id, new Set());
        this.sueltos.get(g.id).add(token);
    }

    estaSuelto(token) {
        const g = this.grupoDe(token);
        return !!g && !!this.sueltos.get(g.id) && this.sueltos.get(g.id).has(token);
    }

    // ------------------------------------------------------- amigos

    /** Apunta a `otro` en la lista de `token`. {ok, mutuo} o {ok:false, motivo}. */
    anadeAmigo(token, otro) {
        if (token === otro) return { ok: false, motivo: 'tu_mismo' };
        const lista = this.amigos[token] || (this.amigos[token] = []);
        if (lista.includes(otro)) return { ok: false, motivo: 'ya_esta', mutuo: this.sonAmigos(token, otro) };
        if (lista.length >= Ajustes.valor('amigos_max')) return { ok: false, motivo: 'lleno' };
        lista.push(otro);
        this.sucio = true;
        return { ok: true, mutuo: this.sonAmigos(token, otro) };
    }

    quitaAmigo(token, otro) {
        const lista = this.amigos[token] || [];
        if (!lista.includes(otro)) return false;
        this.amigos[token] = lista.filter((t) => t !== otro);
        this.sucio = true;
        return true;
    }

    sonAmigos(a, b) {
        return (this.amigos[a] || []).includes(b) && (this.amigos[b] || []).includes(a);
    }

    amigosDe(token) {
        return (this.amigos[token] || []).slice();
    }

    /** Quienes te tienen apuntado sin que tu los tengas: solicitudes. */
    solicitudesPara(token) {
        const mias = this.amigos[token] || [];
        const out = [];
        for (const [t, lista] of Object.entries(this.amigos)) {
            if (t !== token && lista.includes(token) && !mias.includes(t)) out.push(t);
        }
        return out;
    }
}


// =============================================================== en juego

const social = new Social(path.join(require('./rutas.js').DATA, 'grupos.json'));
social.carga();
setInterval(() => social.guarda(), 5000).unref();
process.on('exit', () => social.guarda());

let ctx = null;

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

function nombreSistema(id) {
    const s = ctx && ctx.SOLAR_SYSTEMS[id];
    if (!s) return id || '';
    const n = String(s.name || id);
    const i = n.indexOf(' (');
    return i > 0 ? n.slice(0, i) : n;
}

const TEXTOS = {
    sin_piloto: 'No hay ningún piloto con ese nombre.',
    tu_mismo: 'Eso es contigo mismo.',
    no_lider: 'Solo el líder del escuadrón puede hacer eso.',
    ya_esta: 'Ya está en tu escuadrón.',
    ya_en_grupo: 'Ese piloto ya vuela en otro escuadrón.',
    lleno: 'El escuadrón está completo (' + Ajustes.valor('grupo_max') + ' pilotos).',
    sin_invitacion: 'No tienes ninguna invitación pendiente.',
    caducada: 'Esa invitación ya no vale: quien te invitó cambió de escuadrón.',
    sin_grupo: 'No estás en ningún escuadrón.',
    no_esta: 'Ese piloto no está en tu escuadrón.',
    sin_formacion: 'El líder no ha pedido formación.',
    no_es_piloto: 'Eso no es un piloto.',
};

function aviso(socket, texto) {
    envia(socket, { type: 's_social_aviso', texto });
}

/** Lo que ve cada miembro de su escuadron. */
function estadoGrupo(g) {
    if (!g) return null;
    return {
        id: g.id,
        lider: nombreDe(g.lider),
        formacion: !!g.formacion,
        max: Ajustes.valor('grupo_max'),
        miembros: g.miembros.map((t) => {
            const c = conectado(t);
            const m = { nombre: nombreDe(t), lider: t === g.lider, conectado: !!c };
            if (c) {
                const s = c.ship;
                m.id = s.id;
                m.sistema = s.systemId;
                m.sistemaNombre = nombreSistema(s.systemId);
                m.x = Math.round(s.x); m.y = Math.round(s.y); m.z = Math.round(s.z);
                m.posado = !!(s.isLanded || s.isParked || s.isOnFoot);
                m.enFormacion = !!s.formacionId;
                m.casco = s.maxHull ? Math.round(100 * (s.hull || 0) / s.maxHull) : undefined;
            }
            return m;
        }),
    };
}

function difundeGrupo(g) {
    if (!g) return;
    const datos = { type: 's_grupo', grupo: estadoGrupo(g) };
    for (const t of g.miembros) { const c = conectado(t); if (c) envia(c.socket, datos); }
}

function avisaGrupo(g, texto, salvo) {
    if (!g) return;
    for (const t of g.miembros) {
        if (t === salvo) continue;
        const c = conectado(t);
        if (c) aviso(c.socket, texto);
    }
}

/** La lista de amigos de `token`, con estado solo para los mutuos. */
function listaAmigos(token) {
    const lista = social.amigosDe(token).map((t) => {
        const mutuo = social.sonAmigos(token, t);
        const a = { nombre: nombreDe(t), mutuo };
        if (mutuo) {
            const c = conectado(t);
            a.conectado = !!c;
            if (c) { a.sistema = c.ship.systemId; a.sistemaNombre = nombreSistema(c.ship.systemId); }
            else { const f = ctx.Persist.cargaFicha(t); a.visto = (f && f.visto) || 0; }
        }
        return a;
    });
    lista.sort((a, b) => (b.conectado === true) - (a.conectado === true) || a.nombre.localeCompare(b.nombre));
    return { type: 's_amigos', lista, solicitudes: social.solicitudesPara(token).map(nombreDe) };
}

function enviaAmigos(token) {
    const c = conectado(token);
    if (!c) return;
    const datos = listaAmigos(token);
    c.socket._amigosUlt = JSON.stringify(datos);
    envia(c.socket, datos);
}

/** Lo publico de un piloto. Ni creditos ni bodega: por construccion, no se leen. */
function ficha(token, quien) {
    const c = conectado(token);
    const f = ctx.Persist.cargaFicha(token) || {};
    const fuente = c ? c.ship : f;
    const rep = fuente.reputacion && Number.isFinite(fuente.reputacion.general) ? fuente.reputacion.general : 10;
    const modelo = fuente.shipModel || 'scout';
    const g = social.grupoDe(token);
    return {
        type: 's_ficha',
        nombre: c ? c.ship.name : (f.name || '?'),
        nave: modelo,
        naveNombre: ctx.Naves.def(modelo).nombre,
        reputacion: rep,
        rango: ctx.Reputacion.rango(rep).nombre,
        escuadron: g ? { lider: nombreDe(g.lider), miembros: g.miembros.length,
            nombres: g.miembros.map(nombreDe) } : null,
        conectado: !!c,
        visto: c ? Date.now() : (f.visto || 0),
        esAmigo: !!quien && social.amigosDe(quien).includes(token),
        mutuo: !!quien && social.sonAmigos(quien, token),
        mismoEscuadron: !!quien && !!g && g.miembros.includes(quien),
    };
}

/** El token al que se refiere un mensaje: por nombre o por id de nave. */
function tokenObjetivo(data) {
    if (data.id) {
        const s = ctx.ships.get(String(data.id));
        if (s && s.token && s.entityType === 'ship') return s.token;
        if (s) return '';      // existe, pero no es un piloto (un NPC)
    }
    return ctx.Persist.tokenDeNombre(String(data.nombre || '').trim());
}


/**
 * Atiende los mensajes de grupo, ficha y amigos. True si era uno de ellos.
 *   c_grupo_invitar   {nombre | id}
 *   c_grupo_responder {si}
 *   c_grupo_salir
 *   c_grupo_expulsar  {nombre}
 *   c_grupo_lider     {nombre}
 *   c_grupo_formacion {si?}
 *   c_ficha           {nombre | id}
 *   c_amigo           {nombre, si}
 *   c_amigos
 */
function atiende(data, ship, socket) {
    const t = data.type;
    if (!(t.startsWith('c_grupo') || t === 'c_ficha' || t === 'c_amigo' || t === 'c_amigos')) return false;
    const yo = socket.token;
    if (!yo) { aviso(socket, 'Entra con tu comandante primero.'); return true; }
    const ahora = Date.now();

    if (t === 'c_grupo_invitar') {
        const otro = tokenObjetivo(data);
        if (otro === '') return aviso(socket, TEXTOS.no_es_piloto), true;
        if (!otro) return aviso(socket, TEXTOS.sin_piloto), true;
        const r = social.invita(yo, otro, ahora);
        if (!r.ok) return aviso(socket, TEXTOS[r.motivo] || r.motivo), true;
        const c = conectado(otro);
        if (!c) {
            social.invitaciones.delete(otro);
            return aviso(socket, nombreDe(otro) + ' no está conectado.'), true;
        }
        const g = social.grupoDe(yo);
        envia(c.socket, { type: 's_grupo_invitacion', de: ship.name,
            miembros: g ? g.miembros.length : 1, segundos: (Ajustes.valor('grupo_invitacion_s') * 1000) / 1000 });
        aviso(socket, 'Invitación enviada a ' + c.ship.name + '.');
        return true;
    }

    if (t === 'c_grupo_responder') {
        if (data.si === false) {
            const inv = social.rechaza(yo);
            if (!inv) return aviso(socket, TEXTOS.sin_invitacion), true;
            const c = conectado(inv.de);
            if (c) aviso(c.socket, ship.name + ' rechaza tu invitación.');
            aviso(socket, 'Invitación rechazada.');
            return true;
        }
        const r = social.acepta(yo, ahora);
        if (!r.ok) return aviso(socket, TEXTOS[r.motivo] || r.motivo), true;
        avisaGrupo(r.grupo, ship.name + ' se une al escuadrón.', yo);
        aviso(socket, 'Te unes al escuadrón de ' + nombreDe(r.grupo.lider) + '. /g para hablarles.');
        difundeGrupo(r.grupo);
        return true;
    }

    if (t === 'c_grupo_salir') {
        const r = social.sale(yo);
        if (!r) return aviso(socket, TEXTOS.sin_grupo), true;
        sueltaDeLaV(ship);
        envia(socket, { type: 's_grupo', grupo: null });
        aviso(socket, 'Dejas el escuadrón.');
        avisaGrupo(r.grupo, ship.name + ' deja el escuadrón.' + (r.disuelto ? ' El escuadrón se disuelve.' : ''));
        if (r.disuelto) {
            for (const m of r.grupo.miembros) { const c = conectado(m); if (c) { sueltaDeLaV(c.ship); envia(c.socket, { type: 's_grupo', grupo: null }); } }
        } else {
            if (r.lider !== r.liderAntes) avisaGrupo(r.grupo, nombreDe(r.lider) + ' es ahora el líder.');
            difundeGrupo(r.grupo);
        }
        return true;
    }

    if (t === 'c_grupo_expulsar') {
        const otro = ctx.Persist.tokenDeNombre(String(data.nombre || '').trim());
        if (!otro) return aviso(socket, TEXTOS.sin_piloto), true;
        const g = social.grupoDe(yo);
        const motivo = social.expulsa(yo, otro);
        if (motivo) return aviso(socket, TEXTOS[motivo] || motivo), true;
        const c = conectado(otro);
        if (c) { sueltaDeLaV(c.ship); envia(c.socket, { type: 's_grupo', grupo: null }); aviso(c.socket, ship.name + ' te expulsa del escuadrón.'); }
        if (social.grupos[g.id]) {
            avisaGrupo(g, nombreDe(otro) + ' sale del escuadrón.');
            difundeGrupo(g);
        } else {
            envia(socket, { type: 's_grupo', grupo: null });
            aviso(socket, 'El escuadrón se disuelve.');
        }
        return true;
    }

    if (t === 'c_grupo_lider') {
        const otro = ctx.Persist.tokenDeNombre(String(data.nombre || '').trim());
        if (!otro) return aviso(socket, TEXTOS.sin_piloto), true;
        const motivo = social.pasaMando(yo, otro);
        if (motivo) return aviso(socket, TEXTOS[motivo] || motivo), true;
        const g = social.grupoDe(yo);
        // La V era la del lider viejo: se rehace con el nuevo.
        for (const m of g.miembros) { const c = conectado(m); if (c) sueltaDeLaV(c.ship); }
        avisaGrupo(g, nombreDe(otro) + ' es ahora el líder.');
        difundeGrupo(g);
        return true;
    }

    if (t === 'c_grupo_formacion') {
        const r = social.pideFormacion(yo, data.si);
        if (r.motivo) return aviso(socket, TEXTOS[r.motivo] || r.motivo), true;
        const g = social.grupoDe(yo);
        if (r.quien === 'lider') {
            if (!r.formacion) for (const m of g.miembros) { const c = conectado(m); if (c) sueltaDeLaV(c.ship); }
            avisaGrupo(g, r.formacion ? '✈ ' + ship.name + ' pide formación: el escuadrón le sigue en V. Tocar los mandos te suelta (/formar para volver).'
                : '✈ ' + ship.name + ' rompe la formación.');
        } else {
            aviso(socket, '✈ Vuelves a la formación del escuadrón.');
        }
        difundeGrupo(g);
        return true;
    }

    if (t === 'c_ficha') {
        const otro = tokenObjetivo(data);
        if (otro === '') return aviso(socket, TEXTOS.no_es_piloto), true;
        if (!otro) return aviso(socket, TEXTOS.sin_piloto), true;
        envia(socket, ficha(otro, yo));
        return true;
    }

    if (t === 'c_amigo') {
        const otro = tokenObjetivo(data);
        if (!otro) return aviso(socket, TEXTOS.sin_piloto), true;
        const nombre = nombreDe(otro);
        if (data.si === false) {
            if (social.quitaAmigo(yo, otro)) aviso(socket, nombre + ' ya no está en tu lista.');
            else aviso(socket, nombre + ' no estaba en tu lista.');
        } else {
            const r = social.anadeAmigo(yo, otro);
            if (!r.ok && r.motivo !== 'ya_esta') return aviso(socket, r.motivo === 'tu_mismo' ? TEXTOS.tu_mismo : 'Tu lista de amigos está llena.'), true;
            const c = conectado(otro);
            if (r.mutuo) {
                aviso(socket, '★ ' + nombre + ' y tú sois amigos.');
                if (c && r.ok) aviso(c.socket, '★ ' + ship.name + ' acepta tu amistad.');
            } else {
                aviso(socket, nombre + ' está en tu lista. Verás dónde anda cuando también te añada.');
                if (c && r.ok) aviso(c.socket, '★ ' + ship.name + ' quiere ser tu amigo: /amigo ' + ship.name + ' para aceptar.');
            }
        }
        enviaAmigos(yo);
        enviaAmigos(otro);
        return true;
    }

    if (t === 'c_amigos') {
        enviaAmigos(yo);
        return true;
    }
    return false;
}


/** Saca a una nave de la V del escuadron (no de una formacion que pidio a mano). */
function sueltaDeLaV(ship) {
    if (ship && ship._formacionGrupo) {
        ship._formacionGrupo = false;
        if (ship.formacionId) Formacion.termina(ship);
    }
}

/** Al entrar con el comandante: su escuadron, sus amigos, y el aviso a ellos. */
function alEntrar(ship, socket) {
    if (!socket.token) return;
    const yo = socket.token;
    const g = social.grupoDe(yo);
    envia(socket, { type: 's_grupo', grupo: estadoGrupo(g) });
    if (g) {
        avisaGrupo(g, '◆ ' + ship.name + ' vuelve al escuadrón.', yo);
        difundeGrupo(g);
    }
    enviaAmigos(yo);
    const sol = social.solicitudesPara(yo);
    if (sol.length) aviso(socket, '★ ' + sol.map(nombreDe).join(', ') + (sol.length === 1 ? ' quiere' : ' quieren')
        + ' ser tu amigo: /amigo Nombre para aceptar.');
    for (const t of social.amigosDe(yo)) {
        if (!social.sonAmigos(yo, t)) continue;
        const c = conectado(t);
        if (c) {
            aviso(c.socket, '★ ' + ship.name + ' se ha conectado (' + nombreSistema(ship.systemId) + ').');
            enviaAmigos(t);
        }
    }
}

/** Al cerrar la sesion: que sus compañeros y amigos lo vean desconectado. */
function alSalir(token) {
    if (!token) return;
    const g = social.grupoDe(token);
    if (g) difundeGrupo(g);
    for (const t of social.amigosDe(token)) if (social.sonAmigos(token, t)) enviaAmigos(t);
}

/**
 * Un piloto ha tocado los mandos (conexiones.js, antes de romper la
 * formacion): si iba en la V del escuadron, queda suelto.
 */
function mandosDelPiloto(ship) {
    if (!ship._formacionGrupo || !ship.formacionId || !ship.token) return;
    ship._formacionGrupo = false;
    social.suelta(ship.token);
    const c = conectado(ship.token);
    if (c) aviso(c.socket, '✈ Te sueltas de la formación del escuadrón. /formar para volver.');
}

/** Lo que pinta el mapa F4: compañeros y amigos conectados, y donde estan. */
function paraMapa(token) {
    const out = [];
    const vistos = new Set([token]);
    const g = social.grupoDe(token);
    for (const t of g ? g.miembros : []) {
        if (vistos.has(t)) continue;
        vistos.add(t);
        const c = conectado(t);
        if (c) out.push({ nombre: c.ship.name, sistema: c.ship.systemId, tipo: 'grupo' });
    }
    for (const t of social.amigosDe(token)) {
        if (vistos.has(t) || !social.sonAmigos(token, t)) continue;
        vistos.add(t);
        const c = conectado(t);
        if (c) out.push({ nombre: c.ship.name, sistema: c.ship.systemId, tipo: 'amigo' });
    }
    return out;
}

/** Un segundo del escuadron: la V automatica, y el estado a cada miembro. */
function tick() {
    for (const g of Object.values(social.grupos)) {
        const conectados = g.miembros.map(conectado).filter(Boolean);
        if (!conectados.length) continue;
        if (g.formacion) {
            const L = conectado(g.lider);
            for (const c of conectados) {
                const s = c.ship;
                if (!L || s === L.ship) continue;
                if (s._formacionGrupo && s.formacionId === L.ship.id) continue;
                const motivo = Formacion.motivoNo(s, L.ship);
                if (motivo) { s._formacionGrupo = false; continue; }
                // Iba en la V y ya no, sin que la guia se fuera: fue el piloto
                // (c_stop, navegar, acercarse...). Se le respeta.
                if (s._formacionGrupo) { s._formacionGrupo = false; social.suelta(s.token); continue; }
                if (s.formacionId || s.followTargetId || s.isNavigating || social.estaSuelto(s.token)) continue;
                if (s.isDestroyed || s.enEstacion) continue;
                if (!Formacion.empieza(s, L.ship, SEPARACION_GRUPO, ctx.ships.values())) {
                    s._formacionGrupo = true;
                    s.lockedTargetId = L.ship.id;
                    envia(c.socket, { type: 's_formacion', estado: 'uniendose', targetId: L.ship.id,
                        distance: s.formacionDist, grupo: true });
                }
            }
        }
        difundeGrupo(g);
    }
    // Los amigos: solo si algo cambio (entrar, salir, saltar de sistema).
    for (const c of ctx.wss.clients) {
        if (c.readyState !== 1 || !c.token || c.sesionCerrada) continue;
        if (!social.amigosDe(c.token).length && !social.solicitudesPara(c.token).length) continue;
        const d = listaAmigos(c.token);
        const j = JSON.stringify(d);
        if (j !== c._amigosUlt) { c._amigosUlt = j; envia(c, d); }
    }
}

function arranca(c) {
    ctx = c;
    setInterval(() => {
        try { tick(); } catch (e) { console.error('[GRUPOS] tick:', e.stack || e.message); }
    }, 1000).unref();
}


module.exports = {
    Social, social, MAX_MIEMBROS, INVITACION_MS, SEPARACION_GRUPO,
    arranca, atiende, alEntrar, alSalir, mandosDelPiloto, paraMapa, ficha, estadoGrupo, nombreDe, conectado,
};
