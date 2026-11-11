/**
 * BASES DEL DESIERTO A PIE: disparo en superficie, guardias de fuera y
 * muerte a pie junto a una base.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que tiene que correr solo
 * esta en arranca().
 *
 * LA ZONA DE UNA BASE: un piloto a pie (o en el speeder) sobre el planeta,
 * fuera de toda estacion, a menos de BaseIA.ACTIVA m del centro de una base.
 * Dentro de la zona el piloto lleva su arma de mano (ArmaSuperficie.gd en el
 * cliente), los guardias de fuera (base_ia.js) le ven y le disparan, y la
 * salud a pie cuenta igual que en una estacion. Todo lo que se dice de la
 * base va en su marco LOCAL (Puestos.aLocal: origen en el centro, a la cota
 * del terreno, y hacia arriba): el cliente lo pasa a su mundo con el mismo
 * holder donde monta la base (BaseDesierto.gd).
 */

let ctx;
const BaseIA = require('../base_ia');
const Ajustes = require('../ajustes');
const BasesMundo = require('../bases_mundo');
const Bases = require('../bases');
const Estaciones = require('../estaciones');
const EstacionIA = require('../estacion_ia');
let Armas, IANave, Inventario, Puestos, enviaEstadoMano, enviaInventario, enviaSaludPie, guardaFichaDe,
    invDe, numFinito, ships, socketDe;

function conecta(c) {
    ctx = c;
    ({ Armas, IANave, Inventario, Puestos, enviaEstadoMano, enviaInventario, enviaSaludPie, guardaFichaDe,
        invDe, numFinito, ships, socketDe } = ctx);
}

// Margen sobre la cadencia, como en las estaciones (MARGEN_CADENCIA).
const MARGEN = 0.85;
// Lo que puede separarse el origen del disparo que dice el cliente de los
// ojos que conoce el servidor: la pose llega a 10 Hz y en el speeder se va a
// 50 m/s.
const HOLGURA_OJOS = 3.0;
const ALCANCE_BOLSA = 3.0;
// Hasta donde de la compuerta del heroe se puede pedir entrar.
const ALCANCE_PUERTA = 6.0;
const PVP = process.env.NAVES_TEST_PVP === '1';

// base.id -> instancia de BaseIA
const instancias = new Map();

function instDe(base) {
    let inst = instancias.get(base.id);
    if (!inst || inst.base !== base) {
        inst = BaseIA.crea(base, BasesMundo.plano(base), BasesMundo.sueloDe(base));
        // Las bolsas viven en la base (data/bases.json): un reinicio no se
        // las come.
        if (!Array.isArray(base.bolsas)) base.bolsas = [];
        inst.bolsas = base.bolsas;
        instancias.set(base.id, inst);
    }
    return inst;
}

/** Olvida la instancia de una base que se ha ido. */
function olvidaBase(id) {
    instancias.delete(id);
}

/** Planetas con bases de un sistema. */
function planetasConBases(systemId) {
    const out = [];
    for (const e of ships.values()) {
        if (e.entityType === 'planet' && e.systemId === systemId && e.bases && e.bases.length) out.push(e);
    }
    return out;
}

/**
 * La base en cuya zona esta el piloto, o null: {planeta, base, l} con `l`
 * la posicion de sus pies en el marco de la base.
 */
function zonaDe(ship, planetas) {
    if (!ship || ship.isNPC || !ship.isOnFoot || ship.enEstacion) return null;
    if (!isFinite(ship.footX)) return null;
    for (const planeta of planetas || planetasConBases(ship.systemId)) {
        for (const base of planeta.bases) {
            const l = Puestos.aLocal(base, ship.footX - planeta.x, ship.footY - planeta.y, ship.footZ - planeta.z);
            if (Math.hypot(l.x, l.z) < Ajustes.valor('base_activa') && Math.abs(l.y) < 600) return { planeta, base, l };
        }
    }
    return null;
}

function local(ship, z) {
    return Puestos.aLocal(z.base, ship.footX - z.planeta.x, ship.footY - z.planeta.y, ship.footZ - z.planeta.z);
}

/** A todos los que estan en la zona de esta base. */
function enviaAZona(baseId, datos) {
    const txt = JSON.stringify(datos);
    for (const s of ships.values()) {
        if (s.enBase !== baseId) continue;
        const so = socketDe(s);
        if (so) so.send(txt);
    }
}

function enviaBolsas(inst) {
    enviaAZona(inst.base.id, { type: 's_base_bolsas', baseId: inst.base.id, bolsas: inst.bolsas });
}


// ------------------------------------------------------------
//  Disparar a pie junto a una base
// ------------------------------------------------------------

/** c_mano_dispara fuera de una estacion: solo vale en la zona de una base. */
function disparaEnBase(socket, ship, data) {
    if (ship.muertoPie) return;
    // Dentro de una cueva (juego/cuevas.js): alli no hay guardias, esta el tolmo.
    if (ship.enCueva) return ctx.disparaEnCueva(socket, ship, data);
    const z = zonaDe(ship);
    if (!z) return;
    const inst = instDe(z.base);
    const inv = invDe(ship);
    const id = inv.equipado.arma;
    const def = Armas.ARMAS[id];
    if (!def) return;
    const ahora = Date.now();
    if (ahora < (ship.manoRecargaHasta || 0)) return;
    if (ahora - (ship.manoUltimo || 0) < def.cadencia * 1000 * MARGEN) return;
    if (inv.equipado.cargador <= 0) return enviaEstadoMano(socket, ship);
    inv.equipado.cargador -= 1;
    ship.manoUltimo = ahora;

    const pies = z.l;
    const ojos = { x: pies.x, y: pies.y + Armas.OJOS, z: pies.z };
    let o = { x: numFinito(data.ox, ojos.x), y: numFinito(data.oy, ojos.y), z: numFinito(data.oz, ojos.z) };
    if (Math.hypot(o.x - ojos.x, o.y - ojos.y, o.z - ojos.z) > HOLGURA_OJOS) o = ojos;
    // La dispersion con la semilla del tiro (la misma que pinta el cliente).
    const d = Armas.tiroPiloto(ship, def, data, ahora);
    if (!d) return;

    // Los guardias, donde estaban cuando el piloto apreto el gatillo (lo que
    // lleva de retraso, `lag`: compensacion de latencia).
    const personas = BaseIA.comoBlancos(inst, ahora - Armas.rebobina(data.lag));
    if (PVP) {
        for (const q of ships.values()) {
            if (q.id === ship.id || q.enBase !== z.base.id || q.muertoPie) continue;
            const lq = local(q, z);
            personas.push({ id: q.id, x: lq.x, y: lq.y, z: lq.z, agacha: !!q.footAgacha });
        }
    }
    const sucesos = [];
    BaseIA.ruido(inst, pies.x, pies.y, pies.z, id, ahora, Math.random, sucesos);
    const imp = BaseIA.impacto(inst, o, d, def.alcance, personas);
    // A los que les pasa cerca, bajo fuego.
    BaseIA.cercano(inst, o, d, imp.t, ahora);
    const r3 = (v) => Number(v.toFixed(3));
    enviaAZona(z.base.id, {
        type: 's_mano_disparo', base: z.base.id, por: ship.id, arma: id, que: imp.que, id: imp.id, cabeza: !!imp.cabeza,
        zona: imp.zona || '', n: Math.floor(numFinito(data.n, 0)),
        o: { x: r3(o.x), y: r3(o.y), z: r3(o.z) },
        fin: { x: r3(o.x + d.x * imp.t), y: r3(o.y + d.y * imp.t), z: r3(o.z + d.z * imp.t) },
    });
    // A la cabeza, doble; a las piernas, menos.
    const dano = def.dano * Armas.multZona(imp.zona, Ajustes.valor('pie_mult_cabeza'));
    if (imp.que === 'persona' && imp.id.startsWith('g:')) {
        const r = BaseIA.dana(inst, imp.id.slice(2), dano, pies, ahora, Math.random, sucesos);
        if (r.muerto) guardiaCae(inst, r, ship, imp.cabeza);
    } else if (imp.que === 'persona') {
        const blanco = ships.get(imp.id);
        if (blanco) danaPieFuera(blanco, dano, ship.name);
    }
    reparteSucesos(inst, sucesos);
    enviaEstadoMano(socket, ship);
}

/** Un guardia cae: queda muerto para siempre (data/bases.json) y suelta su bolsa. */
function guardiaCae(inst, r, quien, cabeza) {
    BasesMundo.marcaMuerto(inst.base, r.guardia.id);
    enviaAZona(inst.base.id, { type: 's_base_cae', baseId: inst.base.id, id: r.guardia.id,
        por: quien ? quien.name : '', cabeza: !!cabeza });
    enviaBolsas(inst);
    console.log(`[BASE] ${quien ? quien.name : 'alguien'} abate a ${r.guardia.nombre} ${r.guardia.id} en ${inst.base.id}`
        + (cabeza ? ' (a la cabeza)' : '') + ` · quedan ${BaseIA.vivos(inst).length}`);
    compruebaLimpia(inst.base);
}

// ------------------------------------------------------------
//  El interior (fase 4): una instancia de estaciones.js con el tema de la base
// ------------------------------------------------------------

/**
 * El "evento" del interior de una base: lo que estaciones.js necesita para
 * abrir su instancia (semilla, nivel, faccion) y donde apunta lo que pasa
 * dentro (cajas abiertas, enemigos muertos, bolsas, puertas). Vive en la
 * propia base, asi que se guarda con ella en data/bases.json.
 */
function interiorDe(base) {
    if (!base.interior) {
        const plano = BasesMundo.plano(base);
        const F = Bases.FACCIONES[plano.faccion] || Bases.FACCIONES.vanguardia;
        const ev = { id: base.id + '_int', tipo: 'base', baseId: base.id, nivel: 3,
            semilla: (Math.imul(base.semilla >>> 0, 2654435761) ^ 0x5eed) >>> 0,
            faccion: { id: plano.faccion, nombre: F.nombre, atuendos: F.atuendos, armas: F.armas } };
        // Cuantos hay dentro en total: para saber cuando esta limpia sin abrirla.
        ev.totalEnemigos = Estaciones.genera(ev.semilla, ev.nivel, { tema: 'base_desierto', faccion: ev.faccion }).enemigos.length;
        base.interior = ev;
        BasesMundo.toca();
    }
    return base.interior;
}

/** c_base_entra: junto a la compuerta del heroe, al interior (hasta 6). */
function entraEnBase(socket, ship, baseId) {
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_estacion_denegada', razon }));
    if (ship.muertoPie || ship.enEstacion) return;
    const z = zonaDe(ship);
    if (!z || z.base.id !== baseId) return niega('Acércate a la compuerta de la base.');
    if (z.base.limpiadaEn && (Ajustes.valor('base_limpia_min') * 60000) - (Date.now() - z.base.limpiadaEn) < 15000) {
        return niega('La base se está desmantelando.');
    }
    const pu = BasesMundo.plano(z.base).puerta;
    if (!pu || Math.hypot(z.l.x - pu.x, z.l.z - pu.z) > ALCANCE_PUERTA || Math.abs(z.l.y - (pu.y || 0)) > 4) {
        return niega('Acércate más a la compuerta.');
    }
    sale(ship);
    ctx.metePiloto(socket, ship, interiorDe(z.base));
}

/** El frente (hacia fuera) de la compuerta del heroe, en el marco de la base. */
const FRENTES = [[0, -1], [1, 0], [0, 1], [-1, 0]];

/**
 * Al salir del interior: el piloto, a pie, tres metros delante de la
 * compuerta y mirando hacia fuera. Devuelve donde (en el marco de la base:
 * el cliente lo pasa a su mundo con el holder) o null si la base ya no esta.
 */
function ponFueraDeBase(ship, ev) {
    const base = BasesMundo.busca(ev.baseId);
    const planeta = base && ships.get(base.planetId);
    if (!base || !planeta) return null;
    const plano = BasesMundo.plano(base);
    const pu = plano.puerta || { x: 0, z: 0, lado: 0 };
    const [fx, fz] = FRENTES[pu.lado || 0] || FRENTES[0];
    const x = pu.x + fx * 3.0, z = pu.z + fz * 3.0;
    const y = BasesMundo.sueloDe(base)(x, z);
    const w = Puestos.aPlaneta(base, x, y, z);
    ship.isOnFoot = true;
    ship.footX = planeta.x + w.x; ship.footY = planeta.y + w.y; ship.footZ = planeta.z + w.z;
    ship.footHeadingX = base.ex[0] * fx + base.ez[0] * fz;
    ship.footHeadingY = base.ex[1] * fx + base.ez[1] * fz;
    ship.footHeadingZ = base.ex[2] * fx + base.ez[2] * fz;
    ship.footUpX = base.nx; ship.footUpY = base.ny; ship.footUpZ = base.nz;
    return { x: Number(x.toFixed(2)), y: Number(y.toFixed(2)), z: Number(z.toFixed(2)), fx, fz };
}

/**
 * Fase 5: la base queda limpia cuando no queda nadie en pie, fuera ni
 * dentro. El interior cuenta solo si se ha entrado alguna vez (si no, nadie
 * lo ha vaciado).
 */
function compruebaLimpia(base) {
    if (!base || base.limpiadaEn) return false;
    if (BasesMundo.guardiasVivos(base).length > 0) return false;
    const ev = base.interior;
    if (!ev) return false;
    const inst = Estaciones.de(ev.id);
    const quedan = inst ? EstacionIA.vivos(inst).length
        : (ev.totalEnemigos || 0) - (Array.isArray(ev.enemigosMuertos) ? ev.enemigosMuertos.length : 0);
    if (quedan > 0) return false;
    if (!BasesMundo.marcaLimpia(base)) return false;
    console.log('[BASE] ' + base.id + ' limpia: ' + Math.round((Ajustes.valor('base_limpia_min') * 60000) / 60000) + ' min para saquearla');
    avisaLimpia(base);
    return true;
}

/**
 * La base ya no tiene quien la defienda: se dice a todos los de la zona y a
 * los de dentro (con la voz de a bordo), y al sistema la lista nueva (la
 * base sale como `limpia`). Los antiaereos siguen: nunca se apagan.
 */
function avisaLimpia(base) {
    const minutos = Math.round((Ajustes.valor('base_limpia_min') * 60000) / 60000);
    const plano = BasesMundo.plano(base);
    const datos = { type: 's_base_limpia', baseId: base.id, nombre: plano.nombre, minutos,
        texto: '🏳 ' + plano.nombre + ' limpia: ' + minutos + ' min para saquearla antes de que la desmantelen' };
    const txt = JSON.stringify(datos);
    const dentroId = base.interior && base.interior.id;
    for (const s of ships.values()) {
        if (s.enBase !== base.id && !(dentroId && s.enEstacion === dentroId)) continue;
        const so = socketDe(s);
        if (so) so.send(txt);
        IANave.evento(s, 'base_limpia');
    }
    const planeta = ships.get(base.planetId);
    if (planeta) {
        ctx.broadcastEventToSystem(planeta.systemId, { type: 's_bases', planetId: planeta.id,
            bases: (planeta.bases || []).map(BasesMundo.paraCliente) });
    }
}

function compruebaLimpiaBase(baseId) {
    return compruebaLimpia(BasesMundo.busca(baseId));
}

function reparteSucesos(inst, sucesos) {
    // Lo que gritan los guardias ("¡Contacto!", "¡Lo rodeo!"...), de una vez.
    const gritos = [];
    for (const s of sucesos) {
        if (s.que === 'alarma') {
            console.log('[BASE] alarma en ' + inst.base.id);
            enviaAZona(inst.base.id, { type: 's_base_alarma', baseId: inst.base.id, alarma: true });
            for (const p of ships.values()) if (p.enBase === inst.base.id) IANave.evento(p, 'base_alarma');
        } else if (s.que === 'calma') {
            enviaAZona(inst.base.id, { type: 's_base_alarma', baseId: inst.base.id, alarma: false });
        } else if (s.que === 'grito') {
            gritos.push({ id: s.id, grito: s.grito, texto: s.texto });
        }
    }
    if (gritos.length > 0) enviaAZona(inst.base.id, { type: 's_npc_grito', base: inst.base.id, gritos });
}


// ------------------------------------------------------------
//  Salud a pie fuera de una estacion
// ------------------------------------------------------------

function danaPieFuera(ship, dano, de) {
    if (!ship.enBase || ship.muertoPie) return;
    ship.saludPie = Math.max(0, (ship.saludPie != null ? ship.saludPie : ctx.SALUD_PIE) - dano);
    ship.curaHasta = 0;
    enviaSaludPie(ship, de);
    if (ship.saludPie <= 0) muerePieFuera(ship, de);
}

/**
 * Caer junto a una base: la mochila (menos el arma de la mano y un cargador
 * de celulas, Inventario.vaciaAlCaer) se queda en
 * el suelo, en una bolsa que puede recoger cualquiera, y el piloto vuelve a
 * su cabina, como al caer dentro de una estacion.
 */
function muerePieFuera(ship, de) {
    const base = BasesMundo.busca(ship.enBase);
    ship.muertoPie = true;
    const inv = invDe(ship);
    const planeta = base && ships.get(base.planetId);
    const cosas = base && planeta ? Inventario.vaciaAlCaer(inv, ctx.celulasAlCaer(inv)) : [];
    if (cosas.length > 0) {
        const inst = instDe(base);
        const l = Puestos.aLocal(base, ship.footX - planeta.x, ship.footY - planeta.y, ship.footZ - planeta.z);
        inst.bolsas.push({
            id: 'b' + ship.id + '_' + Date.now().toString(36),
            px: Number(l.x.toFixed(2)), py: Number(l.y.toFixed(2)), pz: Number(l.z.toFixed(2)),
            dueno: ship.name, cosas,
        });
        BasesMundo.toca();
        enviaBolsas(inst);
    }
    const so = socketDe(ship);
    if (so) so.send(JSON.stringify({ type: 's_pie_muerto', por: de || '', fuera: true }));
    console.log(`[BASE] ${ship.name} cae junto a ${ship.enBase}` + (de ? ' (por ' + de + ')' : ''));
    // A la cabina, como c_board.
    ship.isOnFoot = false;
    ship.speeder = null;
    ship.transpaleta = false;
    if (ship.isParked && !ship.isLanded) ship.isParked = false;
    sale(ship);
    guardaFichaDe(ship);
    if (so) enviaInventario(so, ship);
}

/** Sale de la zona de su base (se aleja, sube a la nave, se desconecta). */
function sale(ship) {
    if (!ship.enBase) return;
    const so = socketDe(ship);
    if (so) so.send(JSON.stringify({ type: 's_base_zona', dentro: false, baseId: ship.enBase }));
    ship.enBase = null;
}

/**
 * Una bolsa del suelo de la base, si se esta a su alcance (las operaciones
 * con ella -mirar, coger, dejar- estan en estaciones.js: son las mismas
 * dentro y fuera). Devuelve {bolsa, cambia()} o {razon}.
 */
function bolsaBase(ship, bolsaId) {
    const z = zonaDe(ship);
    if (!z || ship.muertoPie) return { razon: 'Aquí no hay nada que recoger.' };
    const inst = instDe(z.base);
    const bolsa = inst.bolsas.find((b) => b.id === bolsaId);
    if (!bolsa) return { razon: 'Esa bolsa ya no está.' };
    if (Math.hypot(z.l.x - bolsa.px, z.l.y - (bolsa.py || 0), z.l.z - bolsa.pz) > ALCANCE_BOLSA) return { razon: 'Demasiado lejos.' };
    return {
        bolsa,
        cambia: () => {
            if (bolsa.cosas.length === 0) {
                const k = inst.bolsas.indexOf(bolsa);
                if (k >= 0) inst.bolsas.splice(k, 1);
            }
            BasesMundo.toca();
            enviaBolsas(inst);
        },
    };
}


// ------------------------------------------------------------
//  Diez veces por segundo
// ------------------------------------------------------------

let ticsGuarda = 0;

function tickBases() {
    const ahora = Date.now();
    // Lo de dentro de un interior (cajas, enemigos muertos, bolsas) se apunta
    // en su base: con gente dentro, que se guarde de vez en cuando.
    if (++ticsGuarda >= 50) {
        ticsGuarda = 0;
        for (const inst of Estaciones._instancias.values()) {
            if (inst.ev.tipo === 'base' && inst.dentro.size > 0) BasesMundo.toca();
        }
    }
    const porSistema = new Map();
    const grupos = new Map();   // base.id -> {z, gente: [{ship, l}]}
    for (const s of ships.values()) {
        if (s.isNPC || !s.token || (s.entityType && s.entityType !== 'ship')) continue;
        if (!s.isOnFoot || s.enEstacion || s.muertoPie) { if (s.enBase && !s.muertoPie) sale(s); continue; }
        if (!porSistema.has(s.systemId)) porSistema.set(s.systemId, planetasConBases(s.systemId));
        const z = zonaDe(s, porSistema.get(s.systemId));
        if (!z) { sale(s); continue; }
        if (s.enBase !== z.base.id) entraEnZona(s, z);
        if (!grupos.has(z.base.id)) grupos.set(z.base.id, { z, gente: [] });
        grupos.get(z.base.id).gente.push({ ship: s, l: z.l });
    }
    for (const { z, gente } of grupos.values()) {
        const inst = instDe(z.base);
        const dt = Math.min(0.25, (ahora - (inst.ultimoTic || ahora)) / 1000) || 0.1;
        inst.ultimoTic = ahora;
        const jugadores = [];
        for (const { ship, l } of gente) {
            // El botiquin, como dentro de una estacion.
            if (ship.curaHasta > ahora) {
                const antes = Math.round(ship.saludPie);
                ship.saludPie = Math.min(ctx.SALUD_PIE, ship.saludPie + ctx.CURA_BOTIQUIN * (ship.curaFactor || 1) / (ctx.CURA_SEGUNDOS * 10));
                if (Math.round(ship.saludPie) !== antes) enviaSaludPie(ship, '');
            }
            const antes = ship._pieBase;
            const moviendose = antes ? Math.hypot(l.x - antes.x, l.z - antes.z) > 0.15 : false;
            ship._pieBase = { x: l.x, z: l.z };
            jugadores.push({ id: ship.id, x: l.x, y: l.y, z: l.z, moviendose, agacha: !!ship.footAgacha });
        }
        if (process.env.NAVES_TEST_SIN_ENEMIGOS !== '1') {
            const r = BaseIA.tick(inst, jugadores, dt, ahora, Math.random);
            const r3 = (v) => Number(v.toFixed(3));
            for (const d of r.disparos) {
                enviaAZona(z.base.id, {
                    type: 's_mano_disparo', base: z.base.id, por: d.por, arma: d.arma, que: d.que, id: d.id, cabeza: !!d.cabeza,
                    o: { x: r3(d.o.x), y: r3(d.o.y), z: r3(d.o.z) },
                    fin: { x: r3(d.fin.x), y: r3(d.fin.y), z: r3(d.fin.z) },
                });
                if (d.que === 'persona') {
                    const blanco = ships.get(d.id);
                    const g = BaseIA.prepara(inst).get(d.por.slice(2));
                    if (blanco) danaPieFuera(blanco, d.dano, g ? g.nombre : 'Un guardia');
                }
            }
            reparteSucesos(inst, r.sucesos);
        }
        enviaAZona(z.base.id, {
            type: 's_base_estado', baseId: z.base.id,
            guardias: BaseIA.paraCliente(inst), alarma: BaseIA.enAlarma(inst, ahora),
        });
    }
}

function entraEnZona(ship, z) {
    if (ship.enBase) sale(ship);
    ship.enBase = z.base.id;
    if (!(ship.saludPie > 0)) ship.saludPie = ctx.SALUD_PIE;
    const inst = instDe(z.base);
    const so = socketDe(ship);
    console.log(`[BASE] ${ship.name} entra en la zona de ${z.base.id} (${Math.round(Math.hypot(z.l.x, z.l.z))} m)`);
    if (!so) return;
    so.send(JSON.stringify({
        type: 's_base_zona', dentro: true, baseId: z.base.id, nombre: BasesMundo.plano(z.base).nombre,
        salud: Math.round(ship.saludPie), bolsas: inst.bolsas, alarma: BaseIA.enAlarma(inst, Date.now()),
        guardias: BaseIA.paraCliente(inst),
    }));
    enviaInventario(so, ship);
    enviaEstadoMano(so, ship);
}

function arranca() {
    setInterval(tickBases, 100);
}

module.exports = {
    conecta, arranca, instDe, olvidaBase, zonaDe, disparaEnBase, guardiaCae, danaPieFuera, muerePieFuera,
    bolsaBase, tickBases, interiorDe, entraEnBase, ponFueraDeBase, compruebaLimpiaBase,
    saleDeZonaBase: sale,
    enviaAZonaBase: enviaAZona,
    get instanciasBase() { return instancias; },
};
