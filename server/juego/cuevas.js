/**
 * LAS CUEVAS A PIE: el tolmo, sus piedras, el cofre y morir dentro (28/10/2026).
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los otros trozos
 * le llega en conecta(ctx); lo que corre solo esta en arranca().
 *
 * LA ZONA: un piloto a pie con los pies DENTRO del interior de una cueva (server/cuevas.js: bajo
 * tierra, en el propio planeta; el cliente le lleva del umbral de la boca a la entrada y al revés).
 * Para el cliente es como la zona de una base (s_base_zona con baseId `cueva:<id>`): ArmaSuperficie
 * le pone el arma, la vida y el HUD, y lo que se dice va en el marco del interior (el holder que
 * monta CuevasPlaneta.gd). Lo propio de la cueva va en s_cueva_estado (el tolmo y el cofre, 10 Hz),
 * s_cueva_piedra (sale una piedra), s_cueva_impacto (cae o da), s_cueva_suceso (zarpazo, puñetazo,
 * muere el tolmo) y s_cueva_cofre (alguien lo abre).
 *
 * El tolmo y el cofre son de todos (data/cuevas.json, server/cuevas.js): muerto o abierto, así se
 * queda hasta que se repone. Lo que hace el tolmo, en server/tolmo_ia.js.
 */

let ctx;
const Cuevas = require('../cuevas');
const TolmoIA = require('../tolmo_ia');
const Ajustes = require('../ajustes');
const Objetos = require('../objetos');
let Armas, Inventario, enviaEstadoMano, enviaInventario, enviaSaludPie, guardaFichaDe, invDe, numFinito, ships, socketDe;

function conecta(c) {
    ctx = c;
    ({ Armas, Inventario, enviaEstadoMano, enviaInventario, enviaSaludPie, guardaFichaDe, invDe, numFinito, ships, socketDe } = ctx);
}

const MARGEN = 0.85;
const HOLGURA_OJOS = 3.0;
const ALCANCE_BOLSA = 3.0;
const ALCANCE_COFRE = 4.0;
const PREFIJO = 'cueva:';

// cueva.id -> { cv, planeta, tolmo, bolsas, ultimoTic }
const instancias = new Map();

function instDe(planeta, cv) {
    let inst = instancias.get(cv.id);
    if (!inst || inst.cv !== cv) {
        Cuevas.repone(cv.id);
        const e = Cuevas.de(cv.id);
        inst = { cv, planeta, tolmo: TolmoIA.crea(cv, !!e.tolmoMuertoEn), bolsas: e.bolsas || (e.bolsas = []), ultimoTic: 0, pasos: new Map() };
        instancias.set(cv.id, inst);
    }
    return inst;
}

function planetasConCuevas(systemId) {
    const out = [];
    for (const e of ships.values()) {
        if (e.entityType === 'planet' && e.systemId === systemId && e.cuevas && e.cuevas.length) out.push(e);
    }
    return out;
}

/** La cueva en la que tiene los pies el piloto, o null: {planeta, cv, l} (l en el marco del interior). */
function zonaDe(ship, planetas) {
    if (!ship || ship.isNPC || !ship.isOnFoot || ship.enEstacion) return null;
    if (!isFinite(ship.footX)) return null;
    for (const planeta of planetas || planetasConCuevas(ship.systemId)) {
        for (const cv of planeta.cuevas) {
            // primero, si está cerca (barato), y luego dentro de alguna pieza
            const dx = ship.footX - planeta.x, dy = ship.footY - planeta.y, dz = ship.footZ - planeta.z;
            const r = Math.hypot(dx, dy, dz) || 1;
            const ang = Math.acos(Math.min(1, (dx * cv.nx + dy * cv.ny + dz * cv.nz) / r));
            if (ang * planeta.radius > 400) continue;
            const l = Cuevas.aLocal(cv, dx, dy, dz);
            if (Cuevas.dentro(cv, l)) return { planeta, cv, l };
        }
    }
    return null;
}

function enviaAZona(cuevaId, datos) {
    const txt = JSON.stringify(datos);
    for (const s of ships.values()) {
        if (s.enCueva !== cuevaId) continue;
        const so = socketDe(s);
        if (so) so.send(txt);
    }
}

function enviaBolsas(inst) {
    enviaAZona(inst.cv.id, { type: 's_base_bolsas', baseId: PREFIJO + inst.cv.id, bolsas: inst.bolsas });
}

function estadoCofre(inst) {
    const e = Cuevas.de(inst.cv.id);
    return { abierto: !!e.cofreAbiertoEn, por: e.cofrePor || '' };
}

function enviaEstado(inst, ahora = Date.now()) {
    enviaAZona(inst.cv.id, { type: 's_cueva_estado', cuevaId: inst.cv.id, tolmo: TolmoIA.paraCliente(inst.tolmo, ahora),
        cofre: estadoCofre(inst) });
}

// ------------------------------------------------------------
//  Disparar dentro
// ------------------------------------------------------------

/** c_mano_dispara dentro de una cueva (lo desvía juego/bases.js: disparaEnBase). */
function disparaEnCueva(socket, ship, data) {
    if (ship.muertoPie) return;
    const z = zonaDe(ship);
    if (!z) return;
    const inst = instDe(z.planeta, z.cv);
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
    const d = Armas.tiroPiloto(ship, def, data, ahora);
    if (!d) return;
    // Solo se le da desde la guarida: por los tramos la roca está en medio (y el tolmo no sale).
    const enSala = Cuevas.enGuarida(z.cv, pies);
    if (enSala) TolmoIA.ruido(inst.tolmo, ahora);
    const imp = enSala ? TolmoIA.impacto(inst.tolmo, o, d, def.alcance) : null;
    const t = imp ? imp.t : def.alcance;
    const r3 = (v) => Number(v.toFixed(3));
    enviaAZona(z.cv.id, {
        type: 's_mano_disparo', base: PREFIJO + z.cv.id, por: ship.id, arma: id, que: imp ? 'tolmo' : 'nada', id: imp ? 'tolmo' : '',
        cabeza: !!(imp && imp.cabeza), zona: imp && imp.cabeza ? 'cabeza' : '', n: Math.floor(numFinito(data.n, 0)),
        o: { x: r3(o.x), y: r3(o.y), z: r3(o.z) },
        fin: { x: r3(o.x + d.x * t), y: r3(o.y + d.y * t), z: r3(o.z + d.z * t) },
    });
    if (imp) {
        const dano = def.dano * (imp.cabeza ? Ajustes.valor('pie_mult_cabeza') : 1);
        const r = TolmoIA.dana(inst.tolmo, dano, ahora);
        if (r.muerto) tolmoCae(inst, ship, imp.cabeza);
        enviaEstado(inst, ahora);
    }
    enviaEstadoMano(socket, ship);
}

function tolmoCae(inst, quien, cabeza) {
    Cuevas.marcaTolmoMuerto(inst.cv.id);
    Cuevas.guarda();       // pasa poco: se guarda ya (matar el proceso en Windows no avisa)
    enviaAZona(inst.cv.id, { type: 's_cueva_suceso', cuevaId: inst.cv.id, que: 'muere', por: quien ? quien.name : '', cabeza: !!cabeza });
    console.log(`[CUEVA] ${quien ? quien.name : 'alguien'} abate al tolmo de ${inst.cv.nombre} (${inst.cv.id})` + (cabeza ? ' a la cabeza' : ''));
}

// ------------------------------------------------------------
//  El cofre
// ------------------------------------------------------------

/** c_cueva_cofre: abrir el cofre de la guarida (con el tolmo muerto y estando al lado). */
function abreCofre(socket, ship) {
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_cueva_cofre', ok: false, razon }));
    const z = zonaDe(ship);
    if (!z || ship.muertoPie) return niega('Aquí no hay ningún cofre.');
    const inst = instDe(z.planeta, z.cv);
    const c = z.cv.guarida.cofre;
    if (Math.hypot(z.l.x - c.x, z.l.z - c.z) > ALCANCE_COFRE) return niega('Acércate más al cofre.');
    if (inst.tolmo.estado !== 'muerto') return niega('Con el tolmo vivo, ni lo intentes.');
    const e = Cuevas.de(z.cv.id);
    if (e.cofreAbiertoEn) return niega('Ya lo abrió ' + (e.cofrePor || 'alguien') + '. Vacío, hasta que la cueva se reponga.');
    e.veces = (e.veces || 0) + 1;
    const botin = Cuevas.botinCofre(z.cv, e.veces);
    Cuevas.marcaCofre(z.cv.id, ship.name);
    Cuevas.guarda();
    // Todo a una bolsa junto al cofre, del lado de quien lo abre: que cada uno coja lo que quiera.
    const dx = z.l.x - c.x, dz = z.l.z - c.z;
    const dd = Math.hypot(dx, dz) || 1;
    const bolsa = { id: 'cv' + Date.now().toString(36), px: Number((c.x + dx / dd * 1.4).toFixed(2)),
        py: Number((c.y || 0).toFixed(2)), pz: Number((c.z + dz / dd * 1.4).toFixed(2)), dueno: 'Cofre de la expedición', cosas: botin };
    inst.bolsas.push(bolsa);
    enviaBolsas(inst);
    enviaAZona(z.cv.id, { type: 's_cueva_cofre', ok: true, cuevaId: z.cv.id, por: ship.name, botin, bolsaId: bolsa.id });
    enviaEstado(inst);
    console.log(`[CUEVA] ${ship.name} abre el cofre de ${z.cv.nombre}: ` + botin.map((b) => b.n + ' ' + b.id).join(', '));
}

// ------------------------------------------------------------
//  Salud y muerte dentro
// ------------------------------------------------------------

function danaPie(ship, dano, de) {
    if (!ship.enCueva || ship.muertoPie || !(dano > 0)) return;
    ship.saludPie = Math.max(0, (ship.saludPie != null ? ship.saludPie : ctx.SALUD_PIE) - dano);
    ship.curaHasta = 0;
    enviaSaludPie(ship, de);
    if (ship.saludPie <= 0) muerePie(ship, de);
}

/** Caer en la cueva: la mochila se queda en una bolsa donde cayó y el piloto vuelve a su cabina. */
function muerePie(ship, de) {
    const inst = instancias.get(ship.enCueva);
    ship.muertoPie = true;
    const inv = invDe(ship);
    if (inst) {
        const cosas = Inventario.vaciaAlCaer(inv, ctx.celulasAlCaer(inv));
        if (cosas.length > 0) {
            const p = inst.planeta;
            const l = Cuevas.aLocal(inst.cv, ship.footX - p.x, ship.footY - p.y, ship.footZ - p.z);
            inst.bolsas.push({ id: 'b' + ship.id + '_' + Date.now().toString(36), px: Number(l.x.toFixed(2)),
                py: Number(l.y.toFixed(2)), pz: Number(l.z.toFixed(2)), dueno: ship.name, cosas });
            enviaBolsas(inst);
        }
    }
    const so = socketDe(ship);
    if (so) so.send(JSON.stringify({ type: 's_pie_muerto', por: de || '', fuera: true }));
    console.log(`[CUEVA] ${ship.name} cae en ${ship.enCueva}` + (de ? ' (por ' + de + ')' : ''));
    ship.isOnFoot = false;
    ship.speeder = null;
    ship.transpaleta = false;
    if (ship.isParked && !ship.isLanded) ship.isParked = false;
    sale(ship);
    guardaFichaDe(ship);
    if (so) enviaInventario(so, ship);
}

function sale(ship) {
    if (!ship.enCueva) return;
    const so = socketDe(ship);
    if (so) so.send(JSON.stringify({ type: 's_base_zona', dentro: false, baseId: PREFIJO + ship.enCueva }));
    ship.enCueva = null;
}

/** Una bolsa del suelo de la cueva (las operaciones con ella están en estaciones.js). */
function bolsaCueva(ship, bolsaId) {
    const z = zonaDe(ship);
    if (!z || ship.muertoPie) return { razon: 'Aquí no hay nada que recoger.' };
    const inst = instDe(z.planeta, z.cv);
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
            Cuevas.de(inst.cv.id).bolsas = inst.bolsas;
            enviaBolsas(inst);
        },
    };
}

// ------------------------------------------------------------
//  Diez veces por segundo
// ------------------------------------------------------------

let ticsGuarda = 0;

function tickCuevas() {
    const ahora = Date.now();
    if (++ticsGuarda >= 100) { ticsGuarda = 0; Cuevas.guarda(); }
    const porSistema = new Map();
    const grupos = new Map();
    for (const s of ships.values()) {
        if (s.isNPC || !s.token || (s.entityType && s.entityType !== 'ship')) continue;
        if (!s.isOnFoot || s.enEstacion || s.muertoPie) { if (s.enCueva && !s.muertoPie) sale(s); continue; }
        if (!porSistema.has(s.systemId)) porSistema.set(s.systemId, planetasConCuevas(s.systemId));
        const z = zonaDe(s, porSistema.get(s.systemId));
        if (!z) { sale(s); continue; }
        if (s.enCueva !== z.cv.id) entraEnZona(s, z);
        if (!grupos.has(z.cv.id)) grupos.set(z.cv.id, { z, gente: [] });
        grupos.get(z.cv.id).gente.push({ ship: s, l: z.l });
    }
    for (const { z, gente } of grupos.values()) {
        const inst = instDe(z.planeta, z.cv);
        const dt = Math.min(0.25, (ahora - (inst.ultimoTic || ahora)) / 1000) || 0.1;
        inst.ultimoTic = ahora;
        // repuesto mientras no había nadie: un tolmo nuevo
        if (Cuevas.repone(z.cv.id, ahora) || (inst.tolmo.estado === 'muerto' && !Cuevas.de(z.cv.id).tolmoMuertoEn)) {
            inst.tolmo = TolmoIA.crea(z.cv, false);
        }
        const jugadores = [];
        for (const { ship, l } of gente) {
            if (ship.curaHasta > ahora) {
                const antes = Math.round(ship.saludPie);
                ship.saludPie = Math.min(ctx.SALUD_PIE, ship.saludPie + ctx.CURA_BOTIQUIN * (ship.curaFactor || 1) / (ctx.CURA_SEGUNDOS * 10));
                if (Math.round(ship.saludPie) !== antes) enviaSaludPie(ship, '');
            }
            // su velocidad (para que el tolmo apunte adonde va a estar)
            const antes = inst.pasos.get(ship.id);
            const vx = antes ? (l.x - antes.x) / Math.max(0.05, (ahora - antes.t) / 1000) : 0;
            const vz = antes ? (l.z - antes.z) / Math.max(0.05, (ahora - antes.t) / 1000) : 0;
            inst.pasos.set(ship.id, { x: l.x, z: l.z, t: ahora });
            jugadores.push({ id: ship.id, x: l.x, y: l.y, z: l.z, vx: Math.max(-8, Math.min(8, vx)), vz: Math.max(-8, Math.min(8, vz)),
                enGuarida: Cuevas.enGuarida(z.cv, l) });
        }
        if (process.env.NAVES_TEST_SIN_ENEMIGOS !== '1') {
            const r = TolmoIA.tick(inst.tolmo, jugadores, dt, ahora);
            for (const s of r.sucesos) {
                if (s.que === 'dano') {
                    const b = ships.get(s.id);
                    if (b) danaPie(b, s.dano, s.por);
                } else if (s.que === 'piedra') {
                    const p = s.piedra;
                    enviaAZona(z.cv.id, { type: 's_cueva_piedra', cuevaId: z.cv.id, id: p.id,
                        o: { x: +p.x.toFixed(3), y: +p.y.toFixed(3), z: +p.z.toFixed(3) },
                        v: { x: +p.v.x.toFixed(3), y: +p.v.y.toFixed(3), z: +p.v.z.toFixed(3) } });
                } else if (s.que === 'impacto') {
                    enviaAZona(z.cv.id, { type: 's_cueva_impacto', cuevaId: z.cv.id, id: s.piedra, a: s.id || '',
                        p: { x: +s.p.x.toFixed(2), y: +s.p.y.toFixed(2), z: +s.p.z.toFixed(2) } });
                } else if (s.que === 'puno' || s.que === 'zarpazo') {
                    enviaAZona(z.cv.id, { type: 's_cueva_suceso', cuevaId: z.cv.id, que: s.que, p: s.p || null });
                }
            }
        }
        enviaEstado(inst, ahora);
    }
}

function entraEnZona(ship, z) {
    if (ship.enCueva) sale(ship);
    ship.enCueva = z.cv.id;
    if (!(ship.saludPie > 0)) ship.saludPie = ctx.SALUD_PIE;
    const inst = instDe(z.planeta, z.cv);
    const so = socketDe(ship);
    console.log(`[CUEVA] ${ship.name} entra en ${z.cv.nombre} (${z.cv.id})`);
    if (!so) return;
    // Para ArmaSuperficie es la zona de una «base» sin guardias: arma, vida, HUD y bolsas.
    so.send(JSON.stringify({
        type: 's_base_zona', dentro: true, baseId: PREFIJO + z.cv.id, nombre: z.cv.nombre, cueva: true,
        salud: Math.round(ship.saludPie), bolsas: inst.bolsas, alarma: false, guardias: [],
    }));
    so.send(JSON.stringify({ type: 's_cueva_estado', cuevaId: z.cv.id, tolmo: TolmoIA.paraCliente(inst.tolmo), cofre: estadoCofre(inst) }));
    enviaInventario(so, ship);
    enviaEstadoMano(so, ship);
}

function arranca() {
    setInterval(tickCuevas, 100);
    process.on('exit', () => Cuevas.guarda(true));
}

module.exports = {
    conecta, arranca, disparaEnCueva, abreCofre, bolsaCueva, tickCuevas,
    zonaDeCueva: zonaDe, saleDeCueva: sale, danaPieCueva: danaPie,
    get instanciasCueva() { return instancias; },
};
