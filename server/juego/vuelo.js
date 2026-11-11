/**
 * VUELO: orbitas, planetas cercanos, IFCS de los jugadores y la carga mientras vuela.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

let ctx;
// Los sistemas de a bordo (sistemas_nave/): los daños que nota el IFCS.
const Sistemas = require('../sistemas_nave');
const Ajustes = require('../ajustes');
// El combustible: sin el, la postcombustion no empuja (combustible.js).
const Combustible = require('../combustible');
const Cities = require('../planet_cities');
// El viento del planeta (el del oleaje) y las tormentas de las comarcas.
const Viento = require('../viento');
const Clima = require('../clima');
let ATMOSPHERE_THICKNESS, ATMO_CEILING, Bodegas, Cajas, CargaFisica, DT, FLY_DEADZONE, IANave,
    IFCS, LANDING_ARM_ALTITUDE, LANDING_RANGE, Naves, WARP_ORBIT_MARGIN, cargoUsed, difundeCaja,
    getGroundRadius, ships, wss;

function conecta(c) {
    ctx = c;
    ({ ATMOSPHERE_THICKNESS, ATMO_CEILING, Bodegas, Cajas, CargaFisica, DT, FLY_DEADZONE, IANave,
    IFCS, LANDING_ARM_ALTITUDE, LANDING_RANGE, Naves, WARP_ORBIT_MARGIN, cargoUsed, difundeCaja,
    getGroundRadius, ships, wss } = ctx);
}

// Los daños para el IFCS: los de los sistemas de a bordo (sistemas_nave, fxIFCS) y, encima, el
// ladeo de los viajeros que se juntan en una ventanilla (juego/viajeros.js, fase 4): como un lado del
// casco que sustenta menos (alaB/alaE). Lo mismo va al cliente en paraClienteIFCS.danos.
const SANO = { ade: 1, atr: 1, lat: 1, arr: 1, aba: 1, cab: 1, gui: 1, ala: 1, post: 1, desacoplado: false, mx: 0, alaB: 1, alaE: 1 };
function danosIFCS(ship) {
    const d = Sistemas.fxIFCS(ship);
    const l = ctx.ladeoViajeros ? ctx.ladeoViajeros(ship) : null;
    if (!l || ship.enginesOn === false) return d;
    const q = Object.assign({}, SANO, d || {});
    const k = l.lado === 'estribor' ? 'alaE' : 'alaB';
    q[k] = Math.round(q[k] * (1 - l.d) * 10000) / 10000;
    // y el peso de mas en ese lado, en toneladas (babor positivo): ifcs.js AVERIA_CM_ALABEO
    q.cm = Math.round((l.lado === 'estribor' ? -1 : 1) * (l.kg || 0) / 1000 * 1000) / 1000;
    return q;
}

// Planeta cuya atmosfera contiene a la nave, si hay alguno.
// Radio minimo seguro alrededor de una entidad. Para un planeta, la
// distancia pedida se mide desde la SUPERFICIE, no desde el centro:
// orbitar a 50 m un cuerpo de radio 7000 situa el centro de la orbita
// 7 km bajo tierra. La nave cae hacia el y su velocidad angular crece
// sin limite, con lo que acaba girando sobre si misma cada vez mas rapido.
function safeOrbitRadius(ship, ent, requested) {
    if (ent.entityType !== 'planet') return requested;

    const dx = ship.x - ent.x, dy = ship.y - ent.y, dz = ship.z - ent.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1.0;
    const floor = getGroundRadius(ent, dx / d, dy / d, dz / d);

    // La peticion se interpreta como altitud, con un minimo por encima
    // de la atmosfera para que la orbita sea estable.
    const altitude = Math.max(requested, ATMOSPHERE_THICKNESS + Ajustes.valor('curvatura_margen_orbita'));
    return floor + altitude;
}

// Rotacion de v alrededor del eje unitario k (Rodrigues).
function rotateAround(v, k, angleRad) {
    const c = Math.cos(angleRad), sn = Math.sin(angleRad);
    const dot = k.x * v.x + k.y * v.y + k.z * v.z;
    const cx = k.y * v.z - k.z * v.y;
    const cy = k.z * v.x - k.x * v.z;
    const cz = k.x * v.y - k.y * v.x;
    return {
        x: v.x * c + cx * sn + k.x * dot * (1 - c),
        y: v.y * c + cy * sn + k.y * dot * (1 - c),
        z: v.z * c + cz * sn + k.z * dot * (1 - c),
    };
}

function cross3(a, b) {
    return {
        x: a.y * b.z - a.z * b.y,
        y: a.z * b.x - a.x * b.z,
        z: a.x * b.y - a.y * b.x,
    };
}

function norm3(v) {
    const l = Math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) || 1.0;
    return { x: v.x / l, y: v.y / l, z: v.z / l };
}

// Reconstruye la actitud desde rotY/rotX. Necesario tras un warp o un
// salto de puerta: esos comandos mueven la nave y giran los angulos
// directamente, y el vuelo manual seguiria con la actitud vieja.
function syncHeadingFromAngles(ship) {
    const yr = (ship.rotY * Math.PI) / 180;
    const pr = ((ship.rotX || 0) * Math.PI) / 180;
    const cp = Math.cos(pr);
    ship.headingX = Math.sin(yr) * cp;
    ship.headingY = Math.sin(pr);
    ship.headingZ = Math.cos(yr) * cp;

    // Vertical: la del planeta si esta cerca, la del mundo si no.
    const pl = findPlanetWithin(ship, ATMO_CEILING);
    let u = pl
        ? norm3({ x: ship.x - pl.x, y: ship.y - pl.y, z: ship.z - pl.z })
        : { x: 0, y: 1, z: 0 };
    const f = norm3({ x: ship.headingX, y: ship.headingY, z: ship.headingZ });
    const d = u.x * f.x + u.y * f.y + u.z * f.z;
    u = { x: u.x - f.x * d, y: u.y - f.y * d, z: u.z - f.z * d };
    if (u.x * u.x + u.y * u.y + u.z * u.z < 0.0001) {
        u = cross3(f, { x: 1, y: 0, z: 0 });
    }
    u = norm3(u);
    ship.upX = u.x; ship.upY = u.y; ship.upZ = u.z;
    ship.targetSpeed = ship.speed || 0;
}

function findPlanetWithin(ship, range) {
    for (const ent of ships.values()) {
        if (ent.systemId !== ship.systemId || ent.entityType !== 'planet') continue;
        const dx = ship.x - ent.x, dy = ship.y - ent.y, dz = ship.z - ent.z;
        const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
        if (d <= 0.001) continue;
        const floor = getGroundRadius(ent, dx / d, dy / d, dz / d);
        if (d - floor < range) return ent;
    }
    return null;
}

// Alcance del comando de aterrizaje.
function findPlanetUnder(ship) {
    return findPlanetWithin(ship, Ajustes.valor('auto_aterrizaje_alcance'));
}

// El planeta sobre el que se puede PEDIR el aterrizaje automatico: el
// mismo, pero solo desde cerca. En un gigante gaseoso, solo sobre una de sus
// refinerias flotantes: fuera de ellas no hay suelo, y el descenso
// automatico acabaria en el fondo de las nubes.
function findPlanetToLand(ship) {
    const p = findPlanetWithin(ship, Ajustes.valor('auto_aterrizaje_altura'));
    if (!p || !p.gaseoso) return p;
    const dx = ship.x - p.x, dy = ship.y - p.y, dz = ship.z - p.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
    if (d <= 0.001) return null;
    return Cities.townAtDirection(p.cities, dx / d, dy / d, dz / d, p.radius || 7000) ? p : null;
}

// Alcance del vuelo manual, mas generoso.
function findPlanetForFlight(ship) {
    return findPlanetWithin(ship, ATMO_CEILING);
}

// ============================================================
//  IFCS: vuelo manual de los jugadores (ver ifcs.js)
// ============================================================

// Gravedad: la del planeta mas cercano, 9,81 m/s² en la superficie y con el
// cuadrado de la distancia. Se desvanece en los ultimos GRAVEDAD_DESVANECE
// metros para no dar un escalon al salir de su influencia.
const GRAVEDAD_HASTA = 14000.0;
const GRAVEDAD_DESVANECE = 4000.0;
// Densidad del aire: 1 al nivel del mar, cayendo con la altura, y cero en el
// techo de la atmosfera (ATMO_CEILING).
const AIRE_ESCALA = 1000.0;
// HIELO EN EL CASCO (ifcs.js, HIELO_*): el frio y la humedad del sitio, que
// solo calcula el servidor y le manda al cliente (paraClienteIFCS). Frio de
// los planetas helados en cualquier sitio, altura (m sobre el suelo) desde
// la que el aire empieza a helar, y humedad normal del aire.
const FRIO_HELADO = 0.7;
const ALTURA_FRIA = 1800.0;
const HUMEDAD_BASE = 0.35;

// Perfiles del IFCS por clase de nave, ya mezclados con el base.
const perfilesIFCS = new Map();
function perfilIFCS(ship) {
    const id = ship.shipModel || 'scout';
    if (!perfilesIFCS.has(id)) perfilesIFCS.set(id, IFCS.perfilDe(Naves.def(id).vuelo));
    return perfilesIFCS.get(id);
}

/** Gravedad, aire y carga en la posicion de la nave. */
function entornoIFCS(ship) {
    const env = { gx: 0, gy: 0, gz: 0, densidad: 0, carga: 0, alt: -1 };
    const planet = findPlanetWithin(ship, Ajustes.valor('gravedad_alcance'));
    if (planet) {
        const dx = ship.x - planet.x, dy = ship.y - planet.y, dz = ship.z - planet.z;
        const r = Math.sqrt(dx * dx + dy * dy + dz * dz) || 1.0;
        const R = planet.radius || 7000.0;
        const alt = r - getGroundRadius(planet, dx / r, dy / r, dz / r);
        const fade = Math.max(0, Math.min(1, (Ajustes.valor('gravedad_alcance') - alt) / Ajustes.valor('gravedad_desvanece')));
        const g = IFCS.G0 * (R / r) * (R / r) * fade;
        env.gx = -dx / r * g; env.gy = -dy / r * g; env.gz = -dz / r * g;
        env.alt = Math.max(0, alt);
        if (alt < ATMO_CEILING) {
            env.densidad = Math.max(0, Math.exp(-Math.max(0, alt) / Ajustes.valor('aire_escala'))
                - Math.exp(-ATMO_CEILING / Ajustes.valor('aire_escala')));
            // El viento y las rafagas (viento.js; misma cuenta en PrediccionVuelo).
            const n = [dx / r, dy / r, dz / r];
            const v = Viento.en(planet.terrainSeed || 0, n, alt, Date.now() / 1000, !!planet.gaseoso, tormentaEn(ship, planet, n));
            env.vientoX = v.x; env.vientoY = v.y; env.vientoZ = v.z;
            env.rafaga = v.rafaga;
            env.cx = planet.x; env.cy = planet.y; env.cz = planet.z;
            const fr = frioEn(planet, n, alt, ship._tormentaCache && ship._tormentaCache.k);
            env.frio = fr.frio; env.humedad = fr.humedad;
        }
    }
    env.carga = cargaIFCS(ship);
    return env;
}

// La tormenta de la comarca bajo la nave (0..1): tormenta de polvo, ventisca
// o, a medias, la llovizna. Las comarcas son caras de calcular: se mira una
// vez por segundo y por nave (el clima cambia en minutos). El episodio entero
// (`k`) queda en la cache: de el sale tambien el frio de una ventisca.
function tormentaEn(ship, planet, n) {
    const ahora = Date.now();
    const c = ship._tormentaCache;
    if (c && c.planeta === planet.id && ahora - c.t < 1000) return c.v;
    let v = 0;
    let k = null;
    try {
        k = Clima.en(planet, n, ahora);
        v = Math.max(k.tormenta || 0, k.ventisca || 0, 0.5 * (k.llovizna || 0));
    } catch (e) {
        v = 0;
    }
    ship._tormentaCache = { planeta: planet.id, t: ahora, v, k };
    return v;
}

function _liso(a, b, x) {
    const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
    return t * t * (3 - 2 * t);
}

/**
 * El frio (0..1, 0 = no hiela) y la humedad (0..1) del aire en la direccion
 * `n` del planeta, a `alt` metros sobre el suelo, con el episodio de clima
 * `k` (Clima.en, o null). Frio: el de un planeta helado en cualquier sitio,
 * el de los casquetes (la misma cota de latitud que pinta la nieve, con el
 * snowLine del perfil), el de la altura y el de una ventisca. Humedad: la
 * normal (un tercio en los aridos, volcanicos y cañones), la de una llovizna
 * y la de una ventisca. Un gaseoso no hiela (su aire es otra cosa).
 */
function frioEn(planet, n, alt, k) {
    if (!planet || planet.gaseoso) return { frio: 0, humedad: 0 };
    const perfil = planet.perfil || {};
    let frio = 0;
    if (perfil.familia === 'helado') frio = Ajustes.valor('hielo_frio_helado');
    const sl = perfil.snowLine;
    if (typeof sl === 'number' && sl < 1.2) frio = Math.max(frio, _liso(sl - 0.45, sl + 0.18, Math.abs(n[1])));
    frio = Math.max(frio, _liso(Ajustes.valor('hielo_altura_fria'), ATMO_CEILING * 0.95, alt));
    const ventisca = k ? (k.ventisca || 0) : 0;
    frio = Math.max(frio, ventisca);
    const seco = perfil.familia === 'arido' || perfil.familia === 'volcanico' || perfil.familia === 'canon';
    const humedad = Math.max(Ajustes.valor('hielo_humedad') * (seco ? 1 / 3 : 1), ventisca, 0.8 * (k ? (k.llovizna || 0) : 0));
    return { frio: Math.round(frio * 1000) / 1000, humedad: Math.round(humedad * 1000) / 1000 };
}

/**
 * Un tick del IFCS para la nave de un jugador. La nave guarda su estado de
 * vuelo en sus propios campos (x/y/z, vx/vy/vz, heading, up, wp/wy/wr...):
 * aqui se pasan al modulo puro y se devuelven, asi que el resto del bucle
 * -contacto con el suelo, aterrizaje- sigue leyendo y corrigiendo los
 * mismos campos de siempre.
 */
function volarIFCS(ship) {
    const cfg = ship.ifcsCfg || (ship.ifcsCfg = Object.assign(IFCS.configNueva(),
        typeof ship.vueloAsistido === 'boolean' ? { asistido: ship.vueloAsistido } : {}));
    // Viene de un modo automatico (orbita, aproximacion, descenso...), que
    // mueven la nave a su manera: se arranca con su velocidad hacia el morro.
    if (!ship.ifcsVolando) {
        const sp = ship.speed || 0;
        ship.vx = ship.headingX * sp; ship.vy = ship.headingY * sp; ship.vz = ship.headingZ * sp;
        ship.wp = 0; ship.wy = 0; ship.wr = 0;
        ship.ifcsVolando = true;
        ship.ifcsUltimoTick = 0;
    }
    // TIEMPO REAL, no DT. En Windows setInterval(100) dispara cada ~109 ms
    // (la resolucion del temporizador es de 15,6 ms): integrando 0,1 s fijos
    // por tick la nave volaba un 9% a camara lenta respecto al reloj, y la
    // prediccion del cliente -que si va con el reloj- se le adelantaba sin
    // parar: 8 m de correccion a 170 m/s.
    const finTick = Date.now();
    const dtReal = ship.ifcsUltimoTick
        ? Math.max(0.02, Math.min(0.25, (finTick - ship.ifcsUltimoTick) / 1000)) : DT;
    ship.ifcsUltimoTick = finTick;
    if (ship.isLanded) {
        // Posada no vuela: se despega dando gas o empuje (c_flight_input
        // suelta el posado) y hasta entonces se queda clavada.
        ship.vx = 0; ship.vy = 0; ship.vz = 0;
        ship.wp = 0; ship.wy = 0; ship.wr = 0;
        ship.speed = 0;
        ship.ifcsCrucero = 0;
        ship.ifcsEmpA = 0;
        ship.ifcsT = {};
        return;
    }
    const e = {
        px: ship.x, py: ship.y, pz: ship.z,
        vx: ship.vx || 0, vy: ship.vy || 0, vz: ship.vz || 0,
        fx: ship.headingX, fy: ship.headingY, fz: ship.headingZ,
        ux: ship.upX, uy: ship.upY, uz: ship.upZ,
        wp: ship.wp || 0, wy: ship.wy || 0, wr: ship.wr || 0,
        boost: ship.ifcsBoost, estres: ship.ifcsEstres,
        inconsciente: ship.ifcsInconsciente, cruceroVel: ship.ifcsCrucero || 0,
        hielo: ship.ifcsHielo || 0, empA: ship.ifcsEmpA || 0,
    };
    // Una actitud rota (otro modo la dejo con el arriba paralelo al morro)
    // se endereza antes de volar.
    const f0 = norm3({ x: e.fx, y: e.fy, z: e.fz });
    let u0 = norm3({ x: e.ux, y: e.uy, z: e.uz });
    if (Math.abs(f0.x * u0.x + f0.y * u0.y + f0.z * u0.z) > 0.99) {
        u0 = Math.abs(f0.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
    }
    const r0 = norm3(cross3(f0, u0));
    u0 = norm3(cross3(r0, f0));
    e.fx = f0.x; e.fy = f0.y; e.fz = f0.z; e.ux = u0.x; e.uy = u0.y; e.uz = u0.z;

    const dz = (v) => (Math.abs(v) < FLY_DEADZONE ? 0 : v);
    const limpia = (x) => ({
        cabeceo: dz(x.cabeceo), guinada: dz(x.guinada), alabeo: dz(x.alabeo),
        adelante: dz(x.adelante), lateral: dz(x.lateral || 0), vertical: dz(x.vertical),
        // Sin combustible el boton no hace nada: ni empuja ni gasta la barra.
        boost: !!x.boost && Combustible.puedeBoost(ship),
        // [Detener] del panel y la parada total de siempre frenan hasta parar.
        freno: !!x.freno || !!ship.fullStop,
    });
    const ahora = {
        cabeceo: ship.inPitch, guinada: ship.inYaw, alabeo: ship.inRoll,
        adelante: ship.inThrottle, lateral: ship.inStrafe, vertical: ship.inLift,
        boost: ship.inBoost, freno: ship.inFreno,
    };
    // CADA SUBPASO CON EL MANDO DE SU MOMENTO.
    //
    // El tick cubre los ultimos DT segundos. Aplicar a todo el el ultimo
    // mando recibido adelantaba el servidor hasta 100 ms respecto a lo que
    // hizo el piloto: pulsar el gas al final del tick daba el tick entero de
    // aceleracion. La prediccion del cliente, que aplica el mando en su
    // instante, tenia que corregir ese adelanto en cada cambio de mando, y se
    // veia como un tiron. Asi el servidor vuela lo mismo que el cliente,
    // desplazado solo por lo que tarda la red.
    const cola = ship.ifcsCola || [];
    const fin = finTick;
    const pasos = Math.max(1, Math.round(dtReal / IFCS.PASO));
    const h = dtReal / pasos;
    // Los daños de los sistemas de a bordo: cada eje empuja y gira lo que le
    // dejan sus propulsores, y sin unidad inercial no hay vuelo acoplado. El
    // cliente aplica lo mismo (paraClienteIFCS.danos), asi que no hay tiron.
    const danos = danosIFCS(ship);
    const perfil = IFCS.conDanos(perfilIFCS(ship), danos);
    const cfgVuelo = danos && danos.desacoplado ? Object.assign({}, cfg, { desacoplado: true }) : cfg;
    const env = entornoIFCS(ship);
    // El modo combate lo decide torretas.js (un hostil encima o las torretas
    // disparando): propulsores de maniobra a plena potencia.
    env.combate = ship.enCombate ? 1 : 0;
    const t = {};
    let vigente = ship.ifcsVigente || ahora;
    // Sin paquetes nuevos en este tick (un paron del cliente), el ultimo
    // aplicado sigue siendo el de antes, no el 0.
    let usado = ship.ifcsSeqUsado || 0;
    let n = 0;
    // Lo que siente la nave en cada subpaso: la carga suelta de la bodega
    // resbala con ello (carga_fisica.js).
    const muestras = [];
    // La G vertical "de reposo" con que se comparan los viajeros (fase 5 de pasajeros): 1 en el aire
    // de un planeta; en el vacio, la gravedad del sitio cerca de un cuerpo sin aire y 0 lejos: flotar
    // en orbita o en el espacio no es un tiron de 1 g (es ingravidez: `ingr`).
    const gLocal = Math.sqrt((env.gx || 0) ** 2 + (env.gy || 0) ** 2 + (env.gz || 0) ** 2) / IFCS.G0;
    const g0 = env.densidad > 0 ? 1 : (env.alt >= 0 && env.alt < 3000 ? Math.min(1, gLocal) : 0);
    const ingr = env.densidad <= 0 && g0 < 0.05;
    for (let j = 0; j < pasos; j++) {
        const inicio = fin - dtReal * 1000 + j * h * 1000;
        while (n < cola.length && cola[n].t <= inicio) {
            vigente = cola[n].m;
            usado = cola[n].seq;
            n++;
        }
        // El reloj del paso: las rafagas son funcion de el (ifcs.js, rafaga).
        env.t = (inicio + h * 1000) / 1000;
        IFCS.paso(e, limpia(vigente), cfgVuelo, perfil, env, h, t);
        // Lo que empujo la postcombustion, para cobrarlo en el bucle.
        if (t.boosting) ship.boostSeg = (ship.boostSeg || 0) + h;
        muestras.push({ ade: t.gAde || 0, lat: t.gLat || 0, ver: t.gVer || 0, g0, ingr });
    }
    if (ship.kgCajas > 0) aplicaFisicaCarga(ship, muestras, h);
    // Los viajeros sienten las mismas G (juego/viajeros.js).
    if (ship.kgViajeros > 0) ctx.pasoViajeros(ship, muestras, h);
    // Lo que llego en el ultimo subpaso vale desde el tick siguiente.
    while (n < cola.length && cola[n].t <= fin) {
        vigente = cola[n].m;
        usado = cola[n].seq;
        n++;
    }
    cola.splice(0, n);
    ship.ifcsVigente = vigente;
    ship.ifcsSeqUsado = usado;

    ship.x = e.px; ship.y = e.py; ship.z = e.pz;
    ship.vx = e.vx; ship.vy = e.vy; ship.vz = e.vz;
    ship.headingX = e.fx; ship.headingY = e.fy; ship.headingZ = e.fz;
    ship.upX = e.ux; ship.upY = e.uy; ship.upZ = e.uz;
    ship.wp = e.wp; ship.wy = e.wy; ship.wr = e.wr;
    ship.ifcsBoost = e.boost; ship.ifcsEstres = e.estres;
    ship.ifcsInconsciente = e.inconsciente; ship.ifcsCrucero = e.cruceroVel;
    ship.ifcsHielo = e.hielo; ship.ifcsEmpA = e.empA;
    // El frio y la humedad con que se ha volado: el cliente predice con ellos.
    ship.ifcsFrio = env.frio || 0; ship.ifcsHumedad = env.humedad || 0;
    ship.ifcsT = t;
    ship.speed = Math.sqrt(e.vx * e.vx + e.vy * e.vy + e.vz * e.vz);
    ship.targetSpeed = t.tope || 0;
    if (ship.fullStop && ship.speed < 0.5) ship.fullStop = false;

    // Angulos para orientar la malla en el cliente (y lo que ven los demas).
    const fwd = { x: e.fx, y: e.fy, z: e.fz };
    const up = { x: e.ux, y: e.uy, z: e.uz };
    ship.rotY = (Math.atan2(fwd.x, fwd.z) * 180) / Math.PI;
    const horiz = Math.sqrt(fwd.x * fwd.x + fwd.z * fwd.z);
    ship.rotX = (Math.atan2(fwd.y, Math.max(0.001, horiz)) * 180) / Math.PI;
    const planet = findPlanetForFlight(ship);
    if (planet) {
        const lu = norm3({ x: ship.x - planet.x, y: ship.y - planet.y, z: ship.z - planet.z });
        const hr = norm3(cross3(fwd, lu));
        ship.rotZ = (Math.atan2(up.x * hr.x + up.y * hr.y + up.z * hr.z,
            up.x * lu.x + up.y * lu.y + up.z * lu.z) * 180) / Math.PI;
    } else {
        ship.rotZ = 0;
    }
    ship.isNavigating = false;
    ship.stalling = false;
}

/**
 * Una orden al IFCS: lo que hoy son teclas y mañana botones de la cabina.
 *
 *   modo          'precision' | 'scm' | 'nav' | 'siguiente'
 *   desacoplado   true/false, o sin valor para alternar
 *   gsafe         idem
 *   crucero       idem; al encenderlo fija la velocidad que se lleva
 *   nivelar       idem; mantiene la nave a nivel en cabeceo y alabeo
 *   asistido      idem; la asistencia atmosferica (apagada = vuelo realista)
 *   limitador     m/s (0 = el tope del modo), o 'mas' / 'menos'
 *
 * Devuelve true si la orden existe.
 */
function aplicaOrdenIFCS(ship, orden, valor) {
    const cfg = ship.ifcsCfg || (ship.ifcsCfg = IFCS.configNueva());
    const alterna = (actual) => (typeof valor === 'boolean' ? valor : !actual);
    const perfil = perfilIFCS(ship);
    switch (orden) {
        case 'modo': {
            let modo = String(valor || '');
            if (modo === 'siguiente') {
                modo = IFCS.MODOS[(IFCS.MODOS.indexOf(cfg.modo) + 1) % IFCS.MODOS.length];
            }
            if (!IFCS.MODOS.includes(modo)) return false;
            cfg.modo = modo;
            // El limitador es de cada modo: al cambiar, vuelve a su tope.
            cfg.limitador = 0;
            return true;
        }
        case 'desacoplado':
            cfg.desacoplado = alterna(cfg.desacoplado);
            return true;
        case 'gsafe':
            cfg.gsafe = alterna(cfg.gsafe);
            return true;
        case 'nivelar':
            cfg.nivelar = alterna(cfg.nivelar);
            return true;
        case 'asistido':
            cfg.asistido = alterna(cfg.asistido);
            // Se guarda en la ficha (persistence.js): es una preferencia.
            ship.vueloAsistido = cfg.asistido;
            return true;
        case 'crucero': {
            cfg.crucero = alterna(cfg.crucero);
            if (cfg.crucero) {
                const f = (ship.vx || 0) * ship.headingX + (ship.vy || 0) * ship.headingY + (ship.vz || 0) * ship.headingZ;
                ship.ifcsCrucero = Math.max(0, f);
            }
            return true;
        }
        case 'limitador': {
            const vm = perfil.vmax[cfg.modo] || perfil.vmax.scm;
            const actual = cfg.limitador > 0 ? Math.min(cfg.limitador, vm) : vm;
            const paso = cfg.modo === 'precision' ? 2 : 10;
            let nuevo;
            if (valor === 'mas') nuevo = actual + paso;
            else if (valor === 'menos') nuevo = actual - paso;
            else nuevo = Number(valor);
            if (!Number.isFinite(nuevo)) return false;
            nuevo = Math.max(0, Math.min(vm, nuevo));
            // Al tope del modo = sin limitador.
            cfg.limitador = (nuevo >= vm || nuevo === 0) ? 0 : Math.max(paso, nuevo);
            return true;
        }
        default:
            return false;
    }
}

/** Estado del IFCS para el cliente: lo que la cabina enseña. */
/**
 * Cuanto pesa lo que lleva la nave, para el IFCS: el mineral como fraccion de
 * la tolva (como siempre) mas las CAJAS como fraccion del peso maximo de la
 * bodega. La calcula el servidor y la manda en ifcs.carga: la prediccion del
 * cliente la toma de ahi, asi que las dos masas son la misma.
 */
function cargaIFCS(ship) {
    const mineral = ship.cargoCapacity > 0 ? Math.min(1, cargoUsed(ship) / ship.cargoCapacity) : 0;
    const cap = Bodegas.capacidad(ship);
    // Los viajeros a bordo pesan como carga (95 kg con su equipaje, viajeros.js).
    const cajas = cap.pesoMax > 0 ? ((ship.kgCajas || 0) + (ship.kgViajeros || 0)) / cap.pesoMax : 0;
    return Math.min(1.5, mineral + cajas);
}

function socketDe(ship) {
    for (const cliente of wss.clients) {
        if (cliente.readyState === 1 && cliente.token && cliente.token === ship.token) return cliente;
    }
    return null;
}

/**
 * Aplica a la bodega lo que devuelve carga_fisica: posiciones, estado,
 * correas rotas. Se guarda en disco y se avisa al dueño como mucho cada
 * medio segundo mientras algo se mueve (no cada tick), y siempre que hay un
 * golpe, para el sonido y el aviso del HUD.
 */
function aplicaCambiosCarga(ship, r) {
    const ahora = Date.now();
    const ids = Object.keys(r.cambios);
    if (!ids.length && !r.golpes.length) return;
    for (const id of ids) {
        const c = r.cambios[id];
        const caja = Cajas.get(id);
        if (!caja) continue;
        caja.estado = c.estado;
        Cajas.ajustaUbicacion(id, { x: c.x, y: c.y, z: c.z, amarrada: c.amarrada, anclaje: c.amarrada ? caja.ubicacion.anclaje : null },
            c.rota ? 'correa rota' : null, 'bodega', ahora, false);
    }
    for (const g of r.golpes) {
        const caja = Cajas.get(g.id);
        if (caja && caja.categoria === 'peligrosa' && g.daño >= 10 && !caja.fuga) {
            caja.fuga = true;
            caja.historial.push({ t: ahora, suceso: 'fuga', lugar: 'bodega' });
            IANave.evento(ship, 'carga_fuga');
        }
        if (caja && g.daño >= 1) {
            caja.historial.push({ t: ahora, suceso: g.aterrizaje ? 'aterrizaje duro' : (g.caida ? 'caida' : 'golpe'), lugar: 'bodega' });
        }
    }
    ship.cargaSucia = true;
    // La IA de a bordo: una caja destruida o un golpe serio (los del
    // aterrizaje ya los comenta el propio aterrizaje brusco).
    if (r.golpes.some((g) => (Cajas.get(g.id) || {}).estado <= 0 && g.daño > 0)) IANave.evento(ship, 'caja_rota');
    else if (r.golpes.some((g) => g.daño >= 5 && !g.aterrizaje)) IANave.evento(ship, 'carga_golpe');
    const s = socketDe(ship);
    if (s && r.golpes.length) {
        s.send(JSON.stringify({
            type: 's_carga_golpe',
            golpes: r.golpes.map((g) => ({ id: g.id, v: Math.round(g.v * 10) / 10, daño: Math.round(g.daño),
                estado: Math.round((Cajas.get(g.id) || {}).estado || 0), caida: !!g.caida, aterrizaje: !!g.aterrizaje })),
            rotas: ids.filter((id) => r.cambios[id].rota),
        }));
    }
    if (ahora - (ship.cargaEnviada || 0) > 500 || r.golpes.length) {
        ship.cargaEnviada = ahora;
        ship.cargaSucia = false;
        Cajas.guarda();
        for (const id of ids) {
            const caja = Cajas.get(id);
            if (caja) difundeCaja(caja, ship.systemId);
        }
    }
}

// La caja de la bandeja de la refineria va sujeta por la bandeja, fuera de
// las zonas de estiba: ni resbala ni la empuja nada (refineria.js).
function cajasSueltas(ship) {
    return Cajas.enBodega(ship.token).filter((c) => c.ubicacion.zona !== 'salida_refineria');
}

function aplicaFisicaCarga(ship, muestras, h) {
    const cajas = cajasSueltas(ship);
    if (!cajas.length) return;
    const def = Bodegas.cargaDe(ship);
    if (!def) return;
    ship.cargaEstado = ship.cargaEstado || {};
    // Volar con carga suelta cuenta aunque no se mueva: la liquidacion premia
    // la carga que fue amarrada TODO el viaje.
    if (!ship.isLanded && !ship.isParked && ship.speed > 1.0) {
        for (const c of cajas) {
            if (!c.ubicacion.amarrada && c.siempreAmarrada) c.siempreAmarrada = false;
        }
    }
    // Posada, la nave no se mueve: la sujeta el suelo, y lo que queda de
    // las cuentas del IFCS (el empuje residual contra el tren, sin la
    // normal del suelo en `ver`) hacia resbalar la carga suelta casi medio
    // metro estando parada. En tierra la bodega solo siente la gravedad.
    // (NAVES_TEST_POSADO: los bancos que dan la nave por posada sin
    // aterrizarla, como en c_disembark.)
    const posada = ship.isLanded || (process.env.NAVES_TEST_POSADO === '1' && ship.isOnFoot);
    if (posada) muestras = muestras.map(() => ({ ade: 0, lat: 0, ver: 1 }));
    aplicaCambiosCarga(ship, CargaFisica.paso(cajas, def.zonas, ship.cargaEstado, muestras, h, def.proa || ''));
    if (ship.cargaSucia && Date.now() - (ship.cargaEnviada || 0) > 500) {
        // Lo ultimo que se movio, aunque ya este quieto.
        aplicaCambiosCarga(ship, { cambios: {}, golpes: [] });
        ship.cargaEnviada = Date.now();
        ship.cargaSucia = false;
        Cajas.guarda();
        for (const c of cajas) difundeCaja(c, ship.systemId);
    }
}

function danaCargaPorImpacto(ship, dmg) {
    const cajas = Cajas.enBodega(ship.token);
    if (!cajas.length || Math.random() > 0.5) return;
    const c = cajas[Math.floor(Math.random() * cajas.length)];
    const d = Math.min(40, dmg * 0.6 * (c.fragilidad || 0.15) * 4);
    aplicaCambiosCarga(ship, {
        cambios: { [c.id]: { x: c.ubicacion.x, y: c.ubicacion.y, z: c.ubicacion.z, estado: Math.max(0, c.estado - d),
            amarrada: !!c.ubicacion.amarrada } },
        golpes: [{ id: c.id, v: 0, daño: d, impacto: true }],
    });
}

function golpeDeAterrizaje(ship, impacto) {
    // Tambien sin cajas: la IA de a bordo comenta los aterrizajes bruscos.
    IANave.impactoAterrizaje(ship, impacto);
    ctx.aterrizajeViajeros(ship, impacto);
    if (!(impacto > CargaFisica.IMPACTO_SUELO_SEGURO)) return;
    const cajas = cajasSueltas(ship);
    if (!cajas.length) return;
    aplicaCambiosCarga(ship, CargaFisica.aterrizaje(cajas, impacto));
}

/** Recalcula el peso de las cajas de la bodega (al cargar, descargar o entrar). */
function recalculaKgCajas(ship) {
    if (!ship || !ship.token) return 0;
    let kg = 0;
    let valor = 0;
    for (const c of Cajas.enBodega(ship.token)) {
        kg += c.kg;
        if (c.categoria === 'valiosa') valor += c.valor;
    }
    ship.kgCajas = kg;
    ship.valorCarga = valor;
    return kg;
}

function paraClienteIFCS(ship) {
    const cfg = ship.ifcsCfg || IFCS.configNueva();
    const t = ship.ifcsT || {};
    const r2 = (v) => Math.round((v || 0) * 100) / 100;
    return {
        modo: cfg.modo,
        desacoplado: !!cfg.desacoplado,
        gsafe: !!cfg.gsafe,
        crucero: !!cfg.crucero,
        nivelar: !!cfg.nivelar,
        asistido: !!cfg.asistido,
        // El modo combate (torretas.js): el cliente predice con el.
        combate: !!ship.enCombate,
        limitador: cfg.limitador || 0,
        tope: t.tope || IFCS.topeVelocidad(perfilIFCS(ship), cfg),
        carga: cargaIFCS(ship),
        cruceroVel: r2(ship.ifcsCrucero),
        boost: r2(ship.ifcsBoost),
        estres: r2(ship.ifcsEstres),
        inconsciente: r2(ship.ifcsInconsciente),
        wp: r2(ship.wp), wy: r2(ship.wy), wr: r2(ship.wr),
        gAde: r2(t.gAde), gLat: r2(t.gLat), gVer: r2(t.gVer),
        empAde: r2(t.empAde), empLat: r2(t.empLat), empVer: r2(t.empVer),
        boosting: !!t.boosting,
        // El aire (ifcs.js): angulo de ataque, derrape, perdida, cuanto vuela
        // como avion, rafagas y el viento en ejes de la nave.
        alfa: r2(t.alfa), beta: r2(t.beta), perdida: r2(t.perdida), aero: r2(t.aero),
        rafaga: r2(t.rafaga), vientoAde: r2(t.vientoAde), vientoLat: r2(t.vientoLat), vAire: r2(t.vAire),
        // Hielo en el casco (0..1), el frio y la humedad con que se integra
        // (el cliente los usa tal cual: solo el servidor sabe del clima), el
        // efecto suelo y lo que tuercen las averias (°/s²).
        hielo: Math.round((ship.ifcsHielo || 0) * 10000) / 10000,
        frio: ship.ifcsFrio || 0, humedad: ship.ifcsHumedad || 0,
        suelo: r2(t.suelo), avGui: r2(t.avGui), avAla: r2(t.avAla),
        // El ultimo paquete de mandos que el IFCS ya ha aplicado.
        seq: ship.ifcsSeqUsado || 0,
        // Los daños de los sistemas (sin daños no se manda nada).
        danos: danosIFCS(ship) || undefined,
    };
}

module.exports = {
    conecta, safeOrbitRadius, rotateAround, cross3, norm3, syncHeadingFromAngles, findPlanetWithin,
    findPlanetUnder, findPlanetToLand, findPlanetForFlight, perfilIFCS, entornoIFCS, volarIFCS,
    aplicaOrdenIFCS, cargaIFCS, socketDe, frioEn, aplicaCambiosCarga, aplicaFisicaCarga,
    danaCargaPorImpacto, golpeDeAterrizaje, recalculaKgCajas, paraClienteIFCS,
    get GRAVEDAD_HASTA() { return Ajustes.valor('gravedad_alcance'); },
    get GRAVEDAD_DESVANECE() { return Ajustes.valor('gravedad_desvanece'); },
    get AIRE_ESCALA() { return Ajustes.valor('aire_escala'); },
    get perfilesIFCS() { return perfilesIFCS; },
};
