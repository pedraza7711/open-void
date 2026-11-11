// ============================================================
//  PIRATAS EN EL AIRE: EMBOSCADAS EN RUTA Y GUARIDAS EN TIERRA
//
//  Los piratas de la galaxia viven en el espacio, junto a su punto de
//  nacimiento: dentro de una atmosfera no habia nada que temer. Esto pone
//  piratas abajo, en dos formas:
//
//  EMBOSCADAS EN RUTA. Volando bajo sobre un planeta (menos de `emb_alt_max`
//  sobre el suelo) y lejos de ciudades y pueblos, cada `emb_cada_s` se tira
//  un dado. La probabilidad sube con:
//    - lo poco seguro que es el sistema (en el de inicio, seguridad 1, nunca),
//    - el valor de la carga (los piratas huelen la bodega),
//    - el mal tiempo (con tormenta se acercan sin que se les vea),
//    - y la cercania de una guarida.
//  Si sale, 1-3 cazas aparecen DETRAS y bajos, a 1,3-1,8 km, donde el relieve
//  los tape si se puede (detras de una cresta, al fondo de un cañon), y
//  vienen a por ti: saben donde estas. La IA de a bordo avisa por donde.
//  La emboscada acaba:
//    - derribandolos (cobras la recompensa; sus restos caen al suelo como un
//      incidente de salvamento, salvamento.js),
//    - perdiendolos: si ninguno te ve durante `emb_perdido_s` (el relieve, una
//      tormenta), se retiran,
//    - huyendo lejos, posandote junto a un poblado o saliendo de la atmosfera,
//    - o por tiempo.
//  Tras una, ese piloto tiene un respiro (`emb_enfriado_min`).
//
//  GUARIDAS. Algunas bases del desierto (bases_mundo.js) son guaridas
//  piratas. Con un piloto cerca (`guar_radio_km`), la guarida lanza una
//  patrulla de dos cazas que da vueltas sobre ella y ataca a quien vea; si
//  se la derriban, relanza al rato. Ademas, cerca de una guarida las
//  emboscadas son mucho mas probables. LIMPIARLA (bases_mundo, marcaLimpia)
//  acaba con todo eso: la patrulla se retira y la radio lo cuenta.
//
//  Puro: todo lo del servidor llega en `ctx` (ver tick). Bancos:
//  server/tests/emboscadas.js (sin red) y emboscadas_en_juego.js.
// ============================================================

const Ajustes = require('./ajustes');

// Distancias de aparicion (m) y altura sobre el suelo de los que aparecen.
const APARECE_MIN = 1300;
const APARECE_MAX = 1800;
const APARECE_AGL = [60, 140];
// Cuanto dura como mucho una emboscada (s), y cuando se dan por idos los
// que se retiran (s y m).
const DURA_MAX_S = 360;
const RETIRADA_S = 25;
const RETIRADA_LEJOS = 3500;
// Huyendo: a mas de esto de todos ellos durante HUIDA_S, se rinden.
const HUIDA_LEJOS = 3200;
const HUIDA_S = 15;
// Lo que tarda en desaparecer un pirata derribado (ms: se ve la explosion).
const QUITA_MUERTO_MS = 2500;
// Guaridas: radio de la patrulla (m) y su altura sobre la guarida (m);
// cuanto tarda en relanzar a un derribado (ms) y en recoger la patrulla sin
// nadie cerca (ms).
const GUAR_PATRULLA_R = 2400;
const GUAR_PATRULLA_ALT = 350;
const GUAR_RELANZA_MS = 3 * 60 * 1000;
const GUAR_RECOGE_MS = 60 * 1000;
// Las guaridas son esta fraccion de las bases (por su id, siempre las mismas).
const GUAR_FRACCION = 0.6;
// El radar de la guarida: a quien vea a menos de esto, le manda la patrulla.
// Mas que el alcance de sus antiaereos (3,2 km): la patrulla sale al paso antes.
const GUAR_INTERCEPTA = 6000;

const activas = new Map();     // shipId -> emboscada
const enfriado = new Map();    // token (o id) -> ms hasta el que no hay otra
const proxTirada = new Map();  // shipId -> ms
const patrullas = new Map();   // guaridaId -> { ids, muertos: Map(id -> ms), ultimoCerca, anunciada }
const avisadosGuarida = new Map(); // shipId -> guaridaId en cuya zona ya se le aviso
const calientes = [];          // [{planetId, n, hasta}] donde hubo emboscada hace poco (la torre avisa)

function hash(txt) {
    let h = 2166136261;
    for (let i = 0; i < txt.length; i++) { h ^= txt.charCodeAt(i); h = Math.imul(h, 16777619); }
    return (h >>> 0) / 4294967296;
}

/** Si una base es guarida pirata (la mitad y pico, siempre las mismas). */
function esGuarida(base) {
    // Bancos: NAVES_TEST_GUARIDAS=1, todas lo son.
    if (base && process.env.NAVES_TEST_GUARIDAS === '1') return true;
    return !!base && hash('guarida:' + base.id) < GUAR_FRACCION;
}

const norma = (v) => { const l = Math.hypot(v.x, v.y, v.z) || 1; return { x: v.x / l, y: v.y / l, z: v.z / l }; };
const dot = (a, b) => a.x * b.x + a.y * b.y + a.z * b.z;
const cruz = (a, b) => ({ x: a.y * b.z - a.z * b.y, y: a.z * b.x - a.x * b.z, z: a.x * b.y - a.y * b.x });
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);

/** Distancia sobre la superficie entre dos direcciones (unitarias) de un planeta de radio r. */
function arco(a, b, r) {
    return Math.acos(Math.max(-1, Math.min(1, a[0] * b[0] + a[1] * b[1] + a[2] * b[2]))) * r;
}

/** Junto a una ciudad o un pueblo (sus antiaereos y su torre): ahi no hay emboscadas. */
function cercaDePoblado(planeta, n) {
    const r = planeta.radius || 7000;
    const lejos = Ajustes.valor('emb_poblado_m');
    for (const c of planeta.cities || []) {
        if (arco(n, [c.nx, c.ny, c.nz], r) < (c.cityRadius || c.platformRadius || 900) + lejos) return true;
    }
    for (const p of planeta.puestos || []) {
        if (arco(n, [p.nx, p.ny, p.nz], r) < (p.plataformaRadio || 80) + lejos * 0.5) return true;
    }
    return false;
}

/** La probabilidad de una tirada de emboscada (0..0,6). */
function probabilidad({ seguridad, valorCarga, tormenta, guarida }) {
    if (seguridad >= Ajustes.valor('emb_seguridad_max')) return 0;
    let p = Ajustes.valor('emb_prob');
    p *= Math.max(0, 1.4 - seguridad);
    p *= 1 + Math.min(2, (valorCarga || 0) / 15000);
    p *= 1 + 1.5 * Math.max(0, Math.min(1, tormenta || 0));
    if (guarida) p *= Ajustes.valor('guar_mult');
    return Math.min(0.6, p);
}

/** Cuantos y de que tipo: [{tipo:'caza'|'cazador'}]. */
function banda(seguridad, valorCarga, azar) {
    let n = 1;
    if (azar() < 0.35 + (1 - seguridad) * 0.4) n++;
    if ((valorCarga || 0) > 20000 && azar() < 0.4) n++;
    n = Math.min(3, n);
    const out = [];
    for (let i = 0; i < n; i++) out.push({ tipo: azar() < (1 - seguridad) * 0.5 ? 'cazador' : 'caza' });
    return out;
}

/** El planeta bajo una nave y su marco local: {planeta, n:[..], up, agl} o null. */
function marco(ship, ctx) {
    const planeta = ctx.planetaDe(ship);
    if (!planeta || planeta.gaseoso) return null;
    const rel = { x: ship.x - planeta.x, y: ship.y - planeta.y, z: ship.z - planeta.z };
    const up = norma(rel);
    return { planeta, up, n: [up.x, up.y, up.z], agl: ctx.agl(planeta, ship.x, ship.y, ship.z) };
}

/** Un punto a `agl` m sobre el suelo, en la direccion `d` (unitaria) desde el centro del planeta. */
function sobreSuelo(planeta, d, agl, ctx) {
    const r = ctx.suelo(planeta, d) + agl;
    return { x: planeta.x + d.x * r, y: planeta.y + d.y * r, z: planeta.z + d.z * r };
}

/**
 * Donde aparecen: detras del piloto (respecto a hacia donde va), a un
 * lado, a 1,3-1,8 km y bajos. Se prueban varios puntos y se prefiere uno
 * que el piloto no vea (el relieve tapa).
 */
function sitioDeAparicion(ship, m, ctx, azar) {
    const up = m.up;
    let f = { x: ship.vx || 0, y: ship.vy || 0, z: ship.vz || 0 };
    const fu = dot(f, up);
    f = { x: f.x - up.x * fu, y: f.y - up.y * fu, z: f.z - up.z * fu };
    if (Math.hypot(f.x, f.y, f.z) < 2) f = { x: ship.headingX || 0, y: ship.headingY || 0, z: ship.headingZ || 1 };
    const fv = dot(f, up);
    f = norma({ x: f.x - up.x * fv, y: f.y - up.y * fv, z: f.z - up.z * fv });
    const lado = cruz(f, up);
    const R = m.planeta.radius || 7000;
    let primero = null;
    for (let i = 0; i < 16; i++) {
        // Detras, ±110° de la popa.
        const ang = Math.PI + (azar() * 2 - 1) * 1.9;
        const d = APARECE_MIN + azar() * (APARECE_MAX - APARECE_MIN);
        const h = { x: f.x * Math.cos(ang) + lado.x * Math.sin(ang), y: f.y * Math.cos(ang) + lado.y * Math.sin(ang), z: f.z * Math.cos(ang) + lado.z * Math.sin(ang) };
        const dir = norma({ x: up.x + h.x * d / R, y: up.y + h.y * d / R, z: up.z + h.z * d / R });
        const agl = APARECE_AGL[0] + azar() * (APARECE_AGL[1] - APARECE_AGL[0]);
        const p = sobreSuelo(m.planeta, dir, agl, ctx);
        if (!primero) primero = p;
        if (!ctx.ve(p, ship)) return { p, oculto: true };
    }
    return { p: primero, oculto: false };
}

/** De que lado le vienen, para que la IA lo diga: 'babor' | 'estribor' | 'popa' | 'proa'. */
function ladoDe(ship, punto) {
    const f = norma({ x: ship.headingX || 0, y: ship.headingY || 0, z: ship.headingZ || 1 });
    const u = norma({ x: ship.upX || 0, y: ship.upY === undefined ? 1 : ship.upY, z: ship.upZ || 0 });
    const r = cruz(f, u);
    const d = norma({ x: punto.x - ship.x, y: punto.y - ship.y, z: punto.z - ship.z });
    const df = dot(d, f), dr = dot(d, r);
    if (Math.abs(df) > Math.abs(dr)) return df > 0 ? 'proa' : 'popa';
    return dr > 0 ? 'estribor' : 'babor';
}

/** Da de alta un pirata del aire (de emboscada o de patrulla). */
function creaPirata(ctx, id, tipo, p, sistema, extra) {
    const cazador = tipo === 'cazador';
    const n = ctx.crea(id, cazador ? '🏴‍☠️ Cazador Pirata' : '🏴‍☠️ Drone Pirata', sistema);
    Object.assign(n, {
        x: p.x, y: p.y, z: p.z, vx: 0, vy: 0, vz: 0,
        isNPC: true, entityType: 'npc', faccion: 'pirata',
        bounty: cazador ? 320 : 200,
        maxShield: cazador ? 170 : 120, shield: cazador ? 170 : 120,
        enAire: true,
    });
    ctx.initNpc(n);
    // Despues de initNpcData, que pone los de serie.
    n.spawnX = p.x; n.spawnY = p.y; n.spawnZ = p.z;
    n.detectRadius = 2600;
    n.leashRadius = 1e9;
    Object.assign(n, extra || {});
    ctx.pon(n);
    return n;
}

let _seq = 0;

/**
 * Un tic (una vez por segundo basta). `ctx`:
 *   ships                    el mapa de naves
 *   ahora, azar
 *   planetaDe(ship)          el planeta en cuya atmosfera esta, o null
 *   agl(planeta, x, y, z)    altura sobre el suelo
 *   suelo(planeta, d)        radio del suelo en la direccion d ({x,y,z})
 *   ve(a, b)                 si desde `a` se ve `b` (puntos o naves)
 *   seguridad(sistemaId)
 *   clima(planeta, n)        {fuerza, tormenta, ventisca}
 *   guaridas(planeta)        las bases del planeta que siguen en pie ({id, nx, ny, nz, limpiadaEn})
 *   crea(id, nombre, sistema)/pon(n)/quita(id)/initNpc(n)
 *   avisa(ship, momento, datos)   la IA de a bordo
 *   radio(tipo, datos, clave)
 *   restos(planeta, n, nombre)    un incidente de salvamento de restos ahi
 */
function tick(ctx) {
    const ahora = ctx.ahora;
    const azar = ctx.azar || Math.random;
    while (calientes.length && calientes[0].hasta < ahora) calientes.shift();

    // --- Guaridas: su patrulla ---
    tickGuaridas(ctx);

    // --- Emboscadas en curso ---
    for (const [shipId, e] of [...activas]) tickEmboscada(ctx, shipId, e);

    // --- Tiradas nuevas ---
    for (const ship of ctx.ships.values()) {
        if (ship.isNPC || (ship.entityType || 'ship') !== 'ship' || !ship.token) continue;
        if (activas.has(ship.id)) continue;
        if (ship.isDestroyed || ship.isLanded || ship.landingMode || ship.guardada || ship.isWarping) continue;
        if ((proxTirada.get(ship.id) || 0) > ahora) continue;
        proxTirada.set(ship.id, ahora + Ajustes.valor('emb_cada_s') * 1000);
        const m = marco(ship, ctx);
        if (!m || m.agl > Ajustes.valor('emb_alt_max') || m.agl < 15) continue;
        // El aviso de la guarida, aunque luego no salga emboscada.
        const g = guaridaCerca(ctx, m);
        if (g && avisadosGuarida.get(ship.id) !== g.id) {
            avisadosGuarida.set(ship.id, g.id);
            ctx.avisa(ship, 'guarida_cerca');
        }
        if ((enfriado.get(ship.token) || 0) > ahora) continue;
        if (ship.novatoIntocable && !((ship.atacaPiratasHasta || 0) > ahora)) continue;
        if (cercaDePoblado(m.planeta, m.n)) continue;
        const sec = ctx.seguridad(ship.systemId);
        const cl = ctx.clima(m.planeta, m.n) || {};
        const p = probabilidad({ seguridad: sec, valorCarga: ship.valorCarga || 0, tormenta: cl.fuerza || 0, guarida: !!g });
        if (azar() >= p) continue;
        lanza(ctx, ship, m, sec, cl, g);
    }
}

/** La guarida activa mas cercana a menos de `guar_radio_km`, o null. */
function guaridaCerca(ctx, m) {
    const R = m.planeta.radius || 7000;
    let mejor = null, md = Ajustes.valor('guar_radio_km') * 1000;
    for (const b of ctx.guaridas(m.planeta) || []) {
        if (b.limpiadaEn || !esGuarida(b)) continue;
        const d = arco(m.n, [b.nx, b.ny, b.nz], R);
        if (d < md) { md = d; mejor = b; }
    }
    return mejor;
}

/** Monta una emboscada contra `ship`. Devuelve la emboscada. */
function lanza(ctx, ship, m, sec, cl, guarida) {
    const azar = ctx.azar || Math.random;
    const id = 'emb' + (++_seq) + '_' + ctx.ahora.toString(36);
    const sitio = sitioDeAparicion(ship, m, ctx, azar);
    const up = m.up;
    const lado = cruz(norma({ x: ship.headingX || 0, y: ship.headingY || 0, z: ship.headingZ || 1 }), up);
    const ids = [];
    banda(sec, ship.valorCarga || 0, azar).forEach((b, i) => {
        // En fila de a uno de costado, a 120 m.
        const p = { x: sitio.p.x + lado.x * i * 120, y: sitio.p.y + lado.y * i * 120, z: sitio.p.z + lado.z * i * 120 };
        const n = creaPirata(ctx, id + '_' + i, b.tipo, p, ship.systemId, {
            emboscada: id,
            // Saben donde esta: vienen a por el aunque aun no le vean.
            aiState: 'ATTACK', lockedTargetId: ship.id, vistoHasta: ctx.ahora + 10000,
        });
        ids.push(n.id);
    });
    const e = { id, shipId: ship.id, token: ship.token, sistema: ship.systemId, planetId: m.planeta.id,
        ids, inicio: ctx.ahora, fase: 'caza', sinVerS: 0, lejosS: 0, derribados: 0, retiradaDesde: 0,
        oculto: sitio.oculto, tormenta: (cl && cl.fuerza) || 0, guarida: guarida ? guarida.id : '' };
    activas.set(ship.id, e);
    calientes.push({ planetId: m.planeta.id, n: m.n, hasta: ctx.ahora + 20 * 60 * 1000 });
    const ladoIA = ladoDe(ship, sitio.p);
    // La IA no dice ademas «nos atacan» (ia_nave/index.js): ya lo ha dicho mejor.
    ship._emboscadaAvisada = ctx.ahora + 20000;
    ctx.avisa(ship, 'emboscada_' + ladoIA, { piratas: ids.length });
    if (ctx.log) ctx.log(`[EMBOSCADA] ${ids.length} contra ${ship.name} en ${m.planeta.name} (${ladoIA}${sitio.oculto ? ', ocultos' : ''})`);
    return e;
}

function tickEmboscada(ctx, shipId, e) {
    const ahora = ctx.ahora;
    const ship = ctx.ships.get(shipId);
    const dt = 1;
    const vivos = [];
    for (const id of e.ids.slice()) {
        const n = ctx.ships.get(id);
        if (!n) { e.ids.splice(e.ids.indexOf(id), 1); continue; }
        if (n.isDestroyed) {
            if (!n._muertoEn) {
                n._muertoEn = ahora;
                e.derribados++;
                const m = marco(n, ctx);
                if (m) ctx.restos(m.planeta, m.n, n.name);
            } else if (ahora - n._muertoEn > QUITA_MUERTO_MS) {
                ctx.quita(id);
                e.ids.splice(e.ids.indexOf(id), 1);
            }
            continue;
        }
        vivos.push(n);
    }
    const termina = (motivo) => {
        activas.delete(shipId);
        enfriado.set(e.token || shipId, ahora + Ajustes.valor('emb_enfriado_min') * 60000);
        e.fin = motivo;
        if (ctx.log) ctx.log(`[EMBOSCADA] ${e.id} termina: ${motivo}`);
    };
    if (!vivos.length) {
        if (!e.ids.length) {
            if (ship && e.fase === 'caza' && e.derribados > 0) ctx.avisa(ship, 'emboscada_limpia');
            termina(e.derribados > 0 ? 'derribados' : 'idos');
        }
        return;
    }
    // ¿Sigue la caza?
    let motivo = '';
    const m = ship ? marco(ship, ctx) : null;
    if (!ship || ship.isDestroyed || ship.guardada || ship.systemId !== e.sistema) motivo = 'sin_piloto';
    else if (!m || m.planeta.id !== e.planetId || m.agl > Ajustes.valor('emb_alt_max') * 1.6) motivo = 'salio';
    else if ((ship.isLanded || ship.landingMode) && cercaDePoblado(m.planeta, m.n)) motivo = 'poblado';
    else if (ahora - e.inicio > DURA_MAX_S * 1000) motivo = 'tiempo';
    if (!motivo) {
        const alguno = vivos.some((n) => ctx.ve(n, ship));
        e.sinVerS = alguno ? 0 : e.sinVerS + dt;
        // Los primeros segundos vienen sin verle: no cuenta.
        if (e.sinVerS >= Ajustes.valor('emb_perdido_s') && ahora - e.inicio > 12000) motivo = 'perdidos';
        const cerca = vivos.some((n) => dist(n, ship) < HUIDA_LEJOS);
        e.lejosS = cerca ? 0 : e.lejosS + dt;
        if (e.lejosS >= HUIDA_S) motivo = 'huida';
    }
    if (!motivo) return;
    e.fase = 'retirada';
    e.retiradaDesde = ahora;
    e.fin = motivo;
    if (ship && !ship.isDestroyed) {
        if (motivo === 'perdidos') ctx.avisa(ship, 'emboscada_perdidos');
        else if (motivo === 'huida' || motivo === 'poblado' || motivo === 'salio' || motivo === 'tiempo') ctx.avisa(ship, 'emboscada_retirada');
    }
    for (const n of vivos) {
        // Se van: lejos del piloto, por donde vinieron.
        n.lockedTargetId = null;
        n.aiState = 'RETURN';
        n.detectRadius = 0;
        if (ship) {
            const d = norma({ x: n.x - ship.x, y: n.y - ship.y, z: n.z - ship.z });
            n.spawnX = n.x + d.x * 4000; n.spawnY = n.y + d.y * 4000; n.spawnZ = n.z + d.z * 4000;
        }
    }
    activas.delete(shipId);
    enfriado.set(e.token || shipId, ahora + Ajustes.valor('emb_enfriado_min') * 60000);
    // Sigue en la lista de retiradas hasta que se vayan.
    retiradas.push(e);
    if (ctx.log) ctx.log(`[EMBOSCADA] ${e.id} se retira: ${motivo}`);
}

const retiradas = [];

function tickRetiradas(ctx) {
    for (const e of retiradas.slice()) {
        const ship = ctx.ships.get(e.shipId);
        for (const id of e.ids.slice()) {
            const n = ctx.ships.get(id);
            if (!n) { e.ids.splice(e.ids.indexOf(id), 1); continue; }
            if (n.isDestroyed) {
                if (!n._muertoEn) n._muertoEn = ctx.ahora;
                else if (ctx.ahora - n._muertoEn > QUITA_MUERTO_MS) { ctx.quita(id); e.ids.splice(e.ids.indexOf(id), 1); }
                continue;
            }
            if (!ship || dist(n, ship) > RETIRADA_LEJOS || ctx.ahora - e.retiradaDesde > RETIRADA_S * 1000) {
                ctx.quita(id);
                e.ids.splice(e.ids.indexOf(id), 1);
            }
        }
        if (!e.ids.length) retiradas.splice(retiradas.indexOf(e), 1);
    }
}

// --- Guaridas ---

function tickGuaridas(ctx) {
    const ahora = ctx.ahora;
    tickRetiradas(ctx);
    // Los planetas con pilotos encima, una vez.
    const porPlaneta = new Map();
    for (const s of ctx.ships.values()) {
        if (s.isNPC || (s.entityType || 'ship') !== 'ship' || !s.token || s.isDestroyed || s.guardada) continue;
        const m = marco(s, ctx);
        if (!m || m.agl > 6000) continue;
        if (!porPlaneta.has(m.planeta.id)) porPlaneta.set(m.planeta.id, { planeta: m.planeta, pilotos: [] });
        porPlaneta.get(m.planeta.id).pilotos.push({ s, m });
    }
    const vistas = new Set();
    for (const { planeta, pilotos } of porPlaneta.values()) {
        const R = planeta.radius || 7000;
        for (const b of ctx.guaridas(planeta) || []) {
            if (!esGuarida(b)) continue;
            vistas.add(b.id);
            let st = patrullas.get(b.id);
            if (b.limpiadaEn) {
                if (st && !st.limpia) {
                    st.limpia = true;
                    recoge(ctx, st);
                    ctx.radio('guarida_limpia', { planeta: nombreLimpio(planeta) }, 'guarida_limpia_' + b.id);
                }
                continue;
            }
            const cerca = pilotos.some((x) => arco(x.m.n, [b.nx, b.ny, b.nz], R) < Ajustes.valor('guar_radio_km') * 1000);
            if (!st) { st = { id: b.id, ids: [], muertos: new Map(), ultimoCerca: 0, anunciada: -Infinity, planetId: planeta.id }; patrullas.set(b.id, st); }
            if (cerca) st.ultimoCerca = ahora;
            // Quitar a los derribados (despues de verlos caer) y apuntar cuando.
            for (const id of st.ids.slice()) {
                const n = ctx.ships.get(id);
                if (!n) { st.ids.splice(st.ids.indexOf(id), 1); continue; }
                if (n.isDestroyed) {
                    if (!n._muertoEn) {
                        n._muertoEn = ahora;
                        st.muertos.set(id, ahora);
                        const m = marco(n, ctx);
                        if (m) ctx.restos(m.planeta, m.n, n.name);
                    } else if (ahora - n._muertoEn > QUITA_MUERTO_MS) {
                        ctx.quita(id);
                        st.ids.splice(st.ids.indexOf(id), 1);
                    }
                }
            }
            if (!cerca) {
                if (st.ids.length && ahora - st.ultimoCerca > GUAR_RECOGE_MS) recoge(ctx, st);
                continue;
            }
            // Lanzar a los que falten (y relanzar a los derribados, al rato).
            const centro = sobreSuelo(planeta, { x: b.nx, y: b.ny, z: b.nz }, GUAR_PATRULLA_ALT, ctx);
            for (let k = 0; k < 2; k++) {
                const id = 'guar_' + b.id + '_' + k;
                if (st.ids.includes(id) || ctx.ships.has(id)) continue;
                const muerto = st.muertos.get(id);
                if (muerto && ahora - muerto < GUAR_RELANZA_MS) continue;
                st.muertos.delete(id);
                // Despegan de la propia guarida.
                const sale = sobreSuelo(planeta, { x: b.nx, y: b.ny, z: b.nz }, 120 + k * 40, ctx);
                creaPirata(ctx, id, k === 0 ? 'cazador' : 'caza', sale, planeta.systemId, {
                    guarida: b.id, aiState: 'PATROL', detectRadius: 1800,
                    patrulla: { x: centro.x, y: centro.y, z: centro.z, radio: GUAR_PATRULLA_R },
                    spawnX: centro.x, spawnY: centro.y, spawnZ: centro.z,
                });
                st.ids.push(id);
            }
            // El radar de la guarida: quien se acerca a la vista, recibe a la patrulla.
            const radar = sobreSuelo(planeta, { x: b.nx, y: b.ny, z: b.nz }, 40, ctx);
            const intruso = pilotos.find((x) => !x.s.isLanded && dist(x.s, radar) < GUAR_INTERCEPTA && ctx.ve(radar, x.s));
            if (intruso) {
                for (const id of st.ids) {
                    const n = ctx.ships.get(id);
                    if (!n || n.isDestroyed || n.aiState === 'ATTACK') continue;
                    n.aiState = 'ATTACK';
                    n.lockedTargetId = intruso.s.id;
                    n.vistoHasta = ahora + 10000;
                }
            }
            if (ahora - st.anunciada > 60 * 60 * 1000) {
                st.anunciada = ahora;
                ctx.radio('guarida', { planeta: nombreLimpio(planeta) }, 'guarida_' + b.id);
            }
        }
    }
    // Guaridas de planetas sin nadie, o que ya no existen (se mudaron): fuera patrulla.
    for (const st of patrullas.values()) {
        if (st.ids.length && (!vistas.has(st.id) || ahoraSinNadie(st, ahora))) recoge(ctx, st);
    }
}

function ahoraSinNadie(st, ahora) {
    return ahora - st.ultimoCerca > GUAR_RECOGE_MS;
}

function recoge(ctx, st) {
    for (const id of st.ids) ctx.quita(id);
    st.ids = [];
}

function nombreLimpio(planeta) {
    return String(planeta.name || '').replace(/\s*\([^)]*\)\s*$/, '').replace(/^[^\p{L}\p{N}]+/u, '').trim() || 'el planeta';
}

/** Para la torre: si en esa direccion del planeta hubo emboscadas hace poco o hay guarida cerca. */
function zonaCaliente(planeta, n, guaridas) {
    const R = planeta.radius || 7000;
    if (calientes.some((c) => c.planetId === planeta.id && arco(c.n, n, R) < 20000)) return true;
    for (const b of guaridas || []) {
        if (!b.limpiadaEn && esGuarida(b) && arco(n, [b.nx, b.ny, b.nz], R) < 20000) return true;
    }
    return false;
}

/** Al irse un piloto: fuera su emboscada. */
function sale(ctx, shipId) {
    const e = activas.get(shipId);
    if (!e) return;
    for (const id of e.ids) ctx.quita(id);
    activas.delete(shipId);
}

/** Lo que va al piloto: si tiene emboscada encima y cuantos quedan. */
function deNave(shipId) {
    const e = activas.get(shipId);
    return e ? { id: e.id, piratas: e.ids.length, fase: e.fase } : null;
}

function _reinicia() {
    activas.clear(); enfriado.clear(); proxTirada.clear(); patrullas.clear(); avisadosGuarida.clear();
    calientes.length = 0; retiradas.length = 0;
}

module.exports = {
    APARECE_MIN, APARECE_MAX, GUAR_PATRULLA_R, GUAR_RELANZA_MS, GUAR_INTERCEPTA, DURA_MAX_S,
    esGuarida, cercaDePoblado, probabilidad, banda, sitioDeAparicion, ladoDe, tick, lanza, zonaCaliente, sale, deNave,
    activas, patrullas, retiradas, enfriado, _reinicia,
};
