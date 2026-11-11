/**
 * SALVAMENTO: lo que pasa en el mar y alguien tiene que ir a resolver.
 *
 * Tres tipos de incidente, en los planetas con agua (Mar.tieneMar) y con
 * alguna ciudad que de la noticia:
 *
 *   naufragio — unos naufragos en el agua, en mar abierto. Se recogen
 *               NADANDO hasta ellos o AMARIZANDO al lado (se les lanza un
 *               cabo). Van a bordo hasta que la nave se posa en una
 *               ciudad, que paga por cabeza y sube la reputacion.
 *   pecio     — una nave varada en un bajio, medio hundida. Tiene puntos
 *               de registro a lo largo del casco: se llega a nado (o
 *               andando por el fondo) y cada uno da botin.
 *   alijo     — contrabando escondido junto a la costa. No se anuncia
 *               donde: solo lo encuentra el escaner (R) de cerca. Botin y
 *               celulas de combustible.
 *
 * Y dos EN TIERRA, tierra adentro y lejos de las ciudades, para ir en
 * speeder (o andando, si hay paciencia): la nave puede llegar cerca, pero
 * el sitio exacto se busca a ras de suelo.
 *
 *   restos    — una nave estrellada, con puntos de registro a lo largo del
 *               casco, como el pecio. Botin raro.
 *   zulo      — contrabando enterrado. Como el alijo: no se anuncia donde y
 *               solo lo encuentra el escaner de cerca. Botin y celulas.
 *
 * Y uno COOPERATIVO (fase 4 del multijugador), tambien en tierra:
 *
 *   carguero  — un carguero pesado partido en dos secciones. Cada seccion
 *               necesita DOS PILOTOS A LA VEZ: uno a pie junto a la junta
 *               (luz roja), que corta, y otro que SOSTIENE la seccion desde
 *               el punto de amarre (anillo azul), montado en el speeder o
 *               con la nave posada al lado. Cada uno pide su parte (el
 *               cliente la repite mientras sigue en su sitio) y vale unos
 *               segundos (VENTANA_COOP_MS): si en ese rato el otro papel lo
 *               tiene OTRO piloto, la seccion se suelta. Un piloto solo no
 *               puede hacer los dos papeles. Cada uno se lleva su botin, y la
 *               paga del desguace (RECOMPENSA_COOP) se reparte a partes
 *               iguales entre los dos y los compañeros de escuadron de
 *               cualquiera de ellos que esten en el sistema.
 *
 * Cada uno dura un plazo; resuelto o caducado, desaparece, y mas adelante
 * sale otro (tick). La noticia la da la radio de la ciudad mas cercana.
 *
 * DONDE (19/10/2026). Los de tierra ya no nacen solo alrededor de la ciudad:
 * con planetas de 70-100 km, eso dejaba el resto del mapa sin nada. Cada uno
 * se cuelga de un ANCLA al azar -la ciudad, uno de los pueblos (puestos) o,
 * el zulo, unas ruinas (pois)- a la distancia que su tipo diga para ese
 * ancla, y en tierra hay varios a la vez (MAX_TIERRA_POR_PLANETA). El
 * director (director.js) tambien los provoca, como ultimo paso de un arco:
 * entonces el ancla la elige el (`opciones.cerca`) y trae su `motivo`.
 *
 * El estado vive en memoria: un incidente es algo que pasa, no un sitio del
 * mapa, y un reinicio que se lo lleva no le quita nada guardado a nadie. Lo
 * que si se guarda es lo que el piloto lleva a bordo (`rescatados`, en la
 * ficha) y lo que se metio en la mochila.
 *
 * Funciones sobre el planeta y la nave: se prueban sin el juego
 * (tests/salvamento.js).
 */
const Mar = require('./mar');
const Ajustes = require('./ajustes');
const Objetos = require('./objetos');
const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');

const TIPOS = {
    naufragio: { medio: 'mar', plazoMs: 25 * 60 * 1000, peso: 3, prof: [15, Infinity], elementos: 3 },
    pecio: { medio: 'mar', plazoMs: 60 * 60 * 1000, peso: 2, prof: [3, 12], elementos: 3 },
    alijo: { medio: 'mar', plazoMs: 45 * 60 * 1000, peso: 2, prof: [1, 6], elementos: 1 },
    // En tierra: entre [min, max] m de su ancla, segun cual sea: la ciudad,
    // un pueblo o unas ruinas. Sin la clave, ese ancla no vale para el tipo.
    restos: { medio: 'tierra', plazoMs: 60 * 60 * 1000, peso: 2, ciudad: [2500, 9000], pueblo: [1500, 6000], elementos: 3 },
    zulo: { medio: 'tierra', plazoMs: 45 * 60 * 1000, peso: 2, ciudad: [2000, 7000], pueblo: [1200, 5000], ruina: [40, 220], elementos: 1 },
    carguero: { medio: 'tierra', plazoMs: 75 * 60 * 1000, peso: 1.5, ciudad: [3000, 9000], pueblo: [2000, 7000], elementos: 2, coop: true },
};
const ANCLAS = ['ciudad', 'pueblo', 'ruina'];
// Lo minimo que se aparta un incidente de tierra de cualquier poblado, sea
// cual sea su ancla: de la ciudad y del borde de la plataforma de un pueblo.
const APARTE_CIUDAD = 1500.0;
const APARTE_PUEBLO = 400.0;
// Los que se resuelven en tierra (a pie o en speeder, sin mirar la lamina).
const EN_TIERRA = new Set(['restos', 'zulo', 'carguero']);
// Ocultos hasta que el escaner los encuentra de cerca.
const OCULTOS = new Set(['alijo', 'zulo']);
const NOMBRES = Object.keys(TIPOS);

const RECOMPENSA_NAUFRAGO = Number(process.env.NAVES_RECOMPENSA_NAUFRAGO) || 350;
const REPUTACION_NAUFRAGO = 1.5;
const MAX_A_BORDO = 6;                 // las literas y la cabina de la Freelancer
const ALCANCE_PIE = 4.5;               // m del piloto (nadando o andando) al elemento
const ALCANCE_SPEEDER = 8.0;           // m del speeder al elemento (en tierra)
const ALCANCE_NAVE = 30.0;             // m de la nave amarizada a un naufrago
const ALTURA_MAX_PIE = 6.0;            // m sobre la lamina: el piloto tiene que estar EN el agua
const DISPERSION = 25.0;               // m: los naufragos, alrededor del punto
const LARGO_PECIO = 12.0;              // m del centro a cada extremo del casco
// Restos: la carga desperdigada alrededor de la Freelancer estrellada (36 m
// de ala a ala y 38 de largo), fuera del casco: [a lo largo, al costado] en m.
const CARGA_RESTOS = [[-27, 5], [-6, 24], [15, -23]];
// El carguero partido: cada seccion tiene la junta (donde se corta, junto al
// casco) y el amarre (donde se sostiene, fuera, con sitio para la nave):
// [a lo largo, al costado] en m.
const CORTE_CARGUERO = [[-11, 6], [11, 6]];
const AMARRE_CARGUERO = [[-14, 30], [14, 30]];
const VENTANA_COOP_MS = Number(process.env.NAVES_VENTANA_COOP_MS) || 6000;
const ALCANCE_AMARRE_SPEEDER = 10.0;   // m del speeder al amarre
const ALCANCE_AMARRE_NAVE = 40.0;      // m de la nave posada al amarre
const RECOMPENSA_COOP = 1500;          // por seccion, a repartir
const REPUTACION_COOP = 1.0;           // a cada uno de los dos
const MAX_POR_PLANETA = 1;             // en el mar, a la vez
const MAX_TIERRA_POR_PLANETA = 4;      // en tierra, a la vez (sin contar los del director)
const PROBABILIDAD = Number(process.env.NAVES_SALVAMENTO_PROBABILIDAD) || 0.35;   // por tick y planeta libre
const INTENTOS = 600;

// planetId -> [incidentes]
const estado = new Map();
let seq = 0;

function arco(a, b, r) {
    const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return Math.acos(Math.max(-1, Math.min(1, dot))) * r;
}

/** El punto a (x, y) metros de `d` en el plano tangente de ejes u, v. */
function desplaza(d, u, v, x, y, r) {
    return Mar.norm([d[0] + (u[0] * x + v[0] * y) / r, d[1] + (u[1] * x + v[1] * y) / r,
        d[2] + (u[2] * x + v[2] * y) / r]);
}

function ejes(d) {
    const semilla = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    const u = Mar.norm(Mar.cruz(semilla, d));
    return [u, Mar.cruz(d, u)];
}

/** Azar repetible a partir de un numero: el mismo punto de registro da siempre lo mismo. */
function azarDe(semilla) {
    let s = (Math.floor(semilla) >>> 0) || 1;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

/** La ciudad mas cercana a `d` (para la noticia y el rumbo), o null. */
function ciudadCercana(planeta, d) {
    let mejor = null, md = Infinity;
    for (const c of planeta.cities || []) {
        const a = arco(d, [c.nx, c.ny, c.nz], planeta.radius || 7000);
        if (a < md) { md = a; mejor = c; }
    }
    return mejor ? { ciudad: mejor, distancia: md } : null;
}

/** Un nombre de pois sin el icono del principio ("⚙️ Silo..." -> "Silo..."). */
function sinIcono(nombre) {
    return String(nombre || '').replace(/^[^\p{L}\p{N}]+/u, '').trim();
}

/** Los pueblos de tierra (los flotantes del mar no sirven de ancla en tierra). */
function pueblosDeTierra(planeta) {
    return (planeta.puestos || []).filter((p) => !Mar.esMar(planeta, [p.nx, p.ny, p.nz]));
}

/**
 * Los sitios de los que se puede colgar un incidente de `tipo`:
 * [{ancla, nombre, d: [x,y,z], dist: [min, max]}].
 */
function anclasDe(planeta, tipo) {
    const t = TIPOS[tipo];
    const out = [];
    if (t.ciudad) for (const c of planeta.cities || []) out.push({ ancla: 'ciudad', nombre: c.name, d: Mar.norm([c.nx, c.ny, c.nz]), dist: t.ciudad });
    if (t.pueblo) {
        for (const p of pueblosDeTierra(planeta)) {
            const borde = p.plataformaRadio || 80;
            out.push({ ancla: 'pueblo', nombre: p.nombre, d: Mar.norm([p.nx, p.ny, p.nz]), dist: [t.pueblo[0] + borde, t.pueblo[1] + borde] });
        }
    }
    if (t.ruina) {
        // Solo las que estan en tierra util. Desde el 19/10/2026 generatePOIs
        // ya las pone en tierra firme fuera de los polos; el filtro se queda
        // por si un planeta raro no tiene donde y caen en la direccion vieja.
        for (const r of (planeta.pois || []).filter((x) => esTierra(planeta, [x.nx, x.ny, x.nz]))) {
            const borde = r.radius || 0;
            out.push({ ancla: 'ruina', nombre: sinIcono(r.name), d: Mar.norm([r.nx, r.ny, r.nz]), dist: [t.ruina[0], t.ruina[1] + borde * 0.5] });
        }
    }
    return out;
}

/** El sitio con nombre mas cercano a `d` (ciudad o pueblo), para la noticia: {nombre, d, distancia} o null. */
function lugarCercano(planeta, d) {
    const r = planeta.radius || 7000;
    let mejor = null;
    const mira = (nombre, c) => {
        const a = arco(d, c, r);
        if (!mejor || a < mejor.distancia) mejor = { nombre, d: c, distancia: a };
    };
    for (const c of planeta.cities || []) mira(c.name, [c.nx, c.ny, c.nz]);
    for (const p of pueblosDeTierra(planeta)) mira(p.nombre, [p.nx, p.ny, p.nz]);
    return mejor;
}

/** ¿Bien apartado de la ciudad y de los pueblos? */
function apartado(planeta, d) {
    const r = planeta.radius || 7000;
    for (const c of planeta.cities || []) if (arco(d, Mar.norm([c.nx, c.ny, c.nz]), r) < APARTE_CIUDAD) return false;
    for (const p of planeta.puestos || []) {
        if (arco(d, [p.nx, p.ny, p.nz], r) < (p.plataformaRadio || 80) + APARTE_PUEBLO) return false;
    }
    return true;
}

/** Hacia donde queda `d` visto desde la ciudad: norte, sureste... (el norte es +Y del planeta). */
function rumbo(desde, hacia) {
    const arriba = desde;
    let norte = [-arriba[0] * arriba[1], 1 - arriba[1] * arriba[1], -arriba[2] * arriba[1]];
    if (Math.hypot(...norte) < 1e-6) norte = [1, 0, 0];
    norte = Mar.norm(norte);
    const este = Mar.cruz(norte, arriba);
    const v = [hacia[0] - desde[0], hacia[1] - desde[1], hacia[2] - desde[2]];
    const ang = Math.atan2(v[0] * este[0] + v[1] * este[1] + v[2] * este[2], v[0] * norte[0] + v[1] * norte[1] + v[2] * norte[2]);
    const nombres = ['al norte', 'al noreste', 'al este', 'al sureste', 'al sur', 'al suroeste', 'al oeste', 'al noroeste'];
    return nombres[((Math.round(ang / (Math.PI / 4)) % 8) + 8) % 8];
}

function redacta(inc, planeta) {
    const aqui = [inc.nx, inc.ny, inc.nz];
    // En tierra se cuenta desde el sitio con nombre mas cercano, pueblo o
    // ciudad: "a 3 km al norte de Ciudad X" no sirve a 50 km de la ciudad.
    const c0 = ciudadCercana(planeta, aqui);
    const cerca = EN_TIERRA.has(inc.tipo) ? lugarCercano(planeta, aqui)
        : (c0 ? { nombre: c0.ciudad.name, d: [c0.ciudad.nx, c0.ciudad.ny, c0.ciudad.nz], distancia: c0.distancia } : null);
    const donde = cerca ? `a ${Math.max(1, Math.round(cerca.distancia / 1000))} km ${rumbo(cerca.d, aqui)} de ${cerca.nombre}`
        : 'en mar abierto';
    // Sin el icono ni el "(Planeta Gigante 7km)" del nombre de la entidad.
    const pl = String(planeta.name || 'el planeta').replace(/\s*\([^)]*\)\s*$/, '')
        .replace(/^[^\p{L}\p{N}]+/u, '').trim() || 'el planeta';
    if (inc.tipo === 'naufragio') {
        return `🛟 Socorro en ${pl}: un pesquero se ha hundido ${donde}. Hay ${inc.elementos.length} náufragos en el agua. `
            + `Las ciudades pagan ${RECOMPENSA_NAUFRAGO} créditos por cada uno que vuelva vivo.`;
    }
    if (inc.tipo === 'pecio') {
        return `⚓ Un carguero ha encallado en un bajío de ${pl}, ${donde}. La tripulación lo ha abandonado; `
            + 'la carga sigue a bordo para quien llegue primero.';
    }
    if (inc.tipo === 'restos') {
        return `💥 Una nave se ha estrellado en el interior de ${pl}, ${donde}. No hay donde posarse cerca: `
            + 'habrá que llegar por tierra y registrar los restos antes que los chatarreros.';
    }
    if (inc.tipo === 'carguero') {
        return `🏗️ Un carguero pesado se ha partido al aterrizar de emergencia en ${pl}, ${donde}. `
            + 'Desguazarlo es trabajo de dos: uno corta las juntas y otro sostiene cada sección desde fuera, con el speeder o con la nave. '
            + `El desguace paga ${RECOMPENSA_COOP} créditos por sección, a repartir.`;
    }
    if (inc.tipo === 'zulo') {
        if (inc.ancla && inc.ancla.tipo === 'ruina') {
            return `🗝️ Dicen que unos contrabandistas escondieron la carga entre las ruinas de ${pl}: ${inc.ancla.nombre}. `
                + 'Nadie sabe en qué rincón. Solo un escáner a ras de suelo daría con ella.';
        }
        const lejos = cerca ? `a unos ${Math.max(1, Math.round(cerca.distancia / 1000))} km de ${cerca.nombre}`
            : 'lejos de cualquier sitio';
        return `🗝️ Dicen que unos contrabandistas enterraron la carga tierra adentro en ${pl}, ${lejos}. `
            + 'Solo un escáner a ras de suelo daría con ella.';
    }
    return `📦 Se rumorea que hay un alijo de contrabando escondido en la costa de ${pl}, cerca de `
        + `${cerca ? cerca.nombre : 'algún puerto'}. Nadie dice dónde. Un buen escáner lo encontraría.`;
}

/** Un incidente nuevo de ese tipo en el planeta, o null si no hay sitio. */
/** Tierra firme, fuera de poblado y de los polos helados. */
function esTierra(planeta, d) {
    if (planeta.gaseoso || Math.abs(d[1]) > 0.85) return false;
    if (Mar.esMar(planeta, d)) return false;
    const bruta = Terrain.planetElevation(d[0], d[1], d[2], planeta.terrainSeed || 0.0, planeta.radius);
    if (bruta <= (planeta.seaLevel || 0) + 0.01) return false;
    return !Cities.townAtDirection(planeta.cities, d[0], d[1], d[2], planeta.radius || 7000.0);
}

function puedeTener(planeta, tipo) {
    if (!(planeta.cities || []).length || !TIPOS[tipo] || planeta.gaseoso) return false;
    return TIPOS[tipo].medio === 'tierra' ? true : Mar.tieneMar(planeta);
}

/**
 * `opciones` (el director): `cerca` {nx, ny, nz}, el sitio del que colgarlo
 * en vez de un ancla al azar (a la distancia de un pueblo); `motivo`, la
 * frase que explica por que ha pasado y va delante de la noticia.
 */
function nace(planeta, tipo, ahora, azar = Math.random, opciones = {}) {
    if (!puedeTener(planeta, tipo)) return null;
    const t = TIPOS[tipo];
    const r = planeta.radius || 7000.0;
    const enTierra = t.medio === 'tierra';
    const valido = (p) => (enTierra ? esTierra(planeta, p) : Mar.esMar(planeta, p));
    let anclas = enTierra ? anclasDe(planeta, tipo) : [];
    if (enTierra && opciones.cerca) {
        const c = opciones.cerca;
        // `exacto`: casi encima del punto (un pirata derribado cae donde cae,
        // emboscadas.js), no a kilometros como un encargo.
        anclas = [{ ancla: 'encargo', nombre: '', d: Mar.norm([c.nx, c.ny, c.nz]),
            dist: opciones.exacto ? [10, 80] : (t.pueblo || t.ciudad) }];
    }
    if (enTierra && !anclas.length) return null;
    for (let i = 0; i < INTENTOS; i++) {
        let d;
        let ancla = null;
        if (enTierra) {
            // Colgado de un ancla al azar, a la distancia que el tipo pide para ella.
            ancla = anclas[Math.floor(azar() * anclas.length)];
            const [cu, cv] = ejes(ancla.d);
            const ang = azar() * Math.PI * 2;
            const dist = ancla.dist[0] + azar() * (ancla.dist[1] - ancla.dist[0]);
            d = desplaza(ancla.d, cu, cv, Math.cos(ang) * dist, Math.sin(ang) * dist, r);
            if (!apartado(planeta, d)) continue;
        } else {
            const z = azar() * 2 - 1, a = azar() * Math.PI * 2, s = Math.sqrt(1 - z * z);
            d = [s * Math.cos(a), z, s * Math.sin(a)];
        }
        if (!valido(d)) continue;
        const prof = enTierra ? 0 : Mar.profundidad(planeta, d);
        if (!enTierra && (prof < t.prof[0] || prof > t.prof[1])) continue;
        const [u, v] = ejes(d);
        const giro = azar() * Math.PI * 2;
        const h = [u[0] * Math.cos(giro) + v[0] * Math.sin(giro), u[1] * Math.cos(giro) + v[1] * Math.sin(giro),
            u[2] * Math.cos(giro) + v[2] * Math.sin(giro)];
        const lado = Mar.cruz(d, h);
        const elementos = [];
        for (let k = 0; k < t.elementos; k++) {
            let p = d;
            if (tipo === 'naufragio') {
                const ang = azar() * Math.PI * 2, rr = DISPERSION * Math.sqrt(azar());
                p = desplaza(d, u, v, Math.cos(ang) * rr, Math.sin(ang) * rr, r);
            } else if (tipo === 'pecio') {
                // A lo largo del casco: popa, centro y proa, un poco a un costado.
                const x = (k - 1) * LARGO_PECIO;
                p = desplaza(d, h, lado, x, 4.0, r);
            } else if (tipo === 'restos') {
                const [x, y] = CARGA_RESTOS[k % CARGA_RESTOS.length];
                p = desplaza(d, h, lado, x, y, r);
            } else if (tipo === 'carguero') {
                const [x, y] = CORTE_CARGUERO[k % CORTE_CARGUERO.length];
                p = desplaza(d, h, lado, x, y, r);
            }
            if (!valido(p)) { p = null; break; }
            const el = { idx: k, nx: p[0], ny: p[1], nz: p[2], hecho: false };
            if (TIPOS[tipo].coop) {
                const [ax, ay] = AMARRE_CARGUERO[k % AMARRE_CARGUERO.length];
                const a = desplaza(d, h, lado, ax, ay, r);
                if (!valido(a)) { p = null; break; }
                el.ax = a[0]; el.ay = a[1]; el.az = a[2];
                el.roles = {};
            }
            elementos.push(el);
        }
        if (elementos.length !== t.elementos) continue;
        // Que no caiga encima de otro.
        const otros = estado.get(planeta.id) || [];
        if (otros.some((o) => arco(d, [o.nx, o.ny, o.nz], r) < 2000)) continue;
        const inc = {
            id: 'mar_' + tipo + '_' + (++seq),
            tipo,
            medio: t.medio,
            planetId: planeta.id,
            systemId: planeta.systemId,
            nx: d[0], ny: d[1], nz: d[2],
            hx: h[0], hy: h[1], hz: h[2],
            profundidad: Math.round(prof * 10) / 10,
            nivel: 1 + Math.floor(azar() * 3),
            semilla: Math.floor(azar() * 1e9),
            creado: ahora,
            hasta: ahora + t.plazoMs,
            elementos,
        };
        if (ancla) inc.ancla = { tipo: ancla.ancla, nombre: ancla.nombre };
        if (opciones.campana) inc.campana = String(opciones.campana);
        inc.texto = redacta(inc, planeta);
        // El porque va detras del icono: "💥 Tras la batalla... Una nave se ha estrellado...".
        if (opciones.motivo) inc.texto = inc.texto.replace(/^(\S+\s)/u, `$1${String(opciones.motivo).trim()} `);
        return inc;
    }
    return null;
}

function deLPlaneta(planetaId) {
    return estado.get(planetaId) || [];
}

function busca(id) {
    for (const lista of estado.values()) {
        const inc = lista.find((x) => x.id === id);
        if (inc) return inc;
    }
    return null;
}

function quita(inc) {
    const lista = estado.get(inc.planetId);
    if (!lista) return;
    const i = lista.indexOf(inc);
    if (i >= 0) lista.splice(i, 1);
}

/** Mete un incidente ya hecho (los bancos y el admin). */
function pon(inc) {
    if (!estado.has(inc.planetId)) estado.set(inc.planetId, []);
    estado.get(inc.planetId).push(inc);
    return inc;
}

/**
 * Cada tanto: caducan los vencidos y, en cada planeta con mar sin
 * incidente, a veces nace uno. Devuelve {nuevos, caducados}.
 */
function tick(planetas, ahora, azar = Math.random) {
    const nuevos = [], caducados = [];
    for (const lista of estado.values()) {
        for (const inc of lista.slice()) {
            if (inc.hasta <= ahora) { lista.splice(lista.indexOf(inc), 1); caducados.push(inc); }
        }
    }
    for (const p of planetas) {
        for (const medio of ['mar', 'tierra']) {
            const tipos = NOMBRES.filter((n) => TIPOS[n].medio === medio && puedeTener(p, n));
            if (!tipos.length) continue;
            // Los del director (campana) no cuentan: son de mas, por un arco.
            const tope = medio === 'tierra' ? Ajustes.valor('salv_tierra_por_planeta') : Ajustes.valor('salv_por_planeta');
            if (deLPlaneta(p.id).filter((x) => (x.medio || 'mar') === medio && !x.campana).length >= tope) continue;
            if (azar() >= Ajustes.valor('salv_probabilidad')) continue;
            let r = azar() * tipos.reduce((s, n) => s + TIPOS[n].peso, 0);
            let tipo = tipos[0];
            for (const n of tipos) { r -= TIPOS[n].peso; if (r <= 0) { tipo = n; break; } }
            const inc = nace(p, tipo, ahora, azar);
            if (inc) nuevos.push(pon(inc));
        }
    }
    return { nuevos, caducados };
}

/**
 * Un piloto o una nave intenta resolver el elemento `idx`. `actor`:
 * {dir: direccion unitaria desde el centro del planeta, sobreMar: metros
 * sobre la lamina, aPie: bool, amarizada: bool, speeder: bool (montado)}. No toca la nave: devuelve
 * lo que hay que darle, y el que llama lo aplica (salvo los rescatados, que
 * se cuentan aqui mismo).
 *
 * @returns {{ok: true, tipo, elemento, botin?: Array, terminado: bool} | {ok: false, motivo: string}}
 */
function accion(planeta, inc, idx, ship, actor) {
    const el = inc && inc.elementos[idx];
    if (!el) return { ok: false, motivo: 'no_existe' };
    if (el.hecho) return { ok: false, motivo: 'ya_hecho' };
    if (TIPOS[inc.tipo] && TIPOS[inc.tipo].coop) return accionCoop(planeta, inc, el, ship, actor);
    const r = planeta.radius || 7000.0;
    const dist = arco(actor.dir, [el.nx, el.ny, el.nz], r);
    const desdeNave = inc.tipo === 'naufragio' && actor.amarizada && !actor.aPie;
    if (EN_TIERRA.has(inc.tipo)) {
        if (!actor.aPie || dist > (actor.speeder ? Ajustes.valor('salv_alcance_speeder') : Ajustes.valor('salv_alcance_pie'))) return { ok: false, motivo: 'lejos' };
    } else if (desdeNave ? dist > Ajustes.valor('salv_alcance_nave') : (!actor.aPie || dist > Ajustes.valor('salv_alcance_pie') || actor.sobreMar > ALTURA_MAX_PIE)) {
        return { ok: false, motivo: 'lejos' };
    }
    const out = { ok: true, tipo: inc.tipo, elemento: idx, terminado: false };
    if (inc.tipo === 'naufragio') {
        if ((ship.rescatados || 0) >= Ajustes.valor('salv_max_a_bordo')) return { ok: false, motivo: 'a_bordo_lleno' };
        ship.rescatados = (ship.rescatados || 0) + 1;
        out.aBordo = ship.rescatados;
    } else {
        const azar = azarDe(inc.semilla + idx * 7919);
        out.botin = Objetos.tiraBotin(inc.tipo === 'pecio' || inc.tipo === 'restos' ? 'rara_pecio' : 'comun', inc.nivel, azar);
        if (OCULTOS.has(inc.tipo)) {
            const cel = out.botin.find((b) => b.id === 'celula_combustible');
            if (cel) cel.n += 2;
            else out.botin.push({ id: 'celula_combustible', n: 2 });
        }
    }
    el.hecho = true;
    if (inc.elementos.every((e) => e.hecho)) {
        quita(inc);
        out.terminado = true;
    }
    return out;
}

/**
 * Una parte de una seccion cooperativa. El papel lo decide donde esta el
 * actor: a pie (sin speeder) junto a la junta corta; en el speeder, o con la
 * nave posada, junto al amarre, sostiene. `actor.ahora` para los bancos.
 * Devuelve {ok, esperando, rol, falta} mientras falte el otro, y al soltarse
 * la seccion {ok, coop: true, pilotos: [{token, nombre, rol}], botines: {token: botin}}.
 */
function accionCoop(planeta, inc, el, ship, actor) {
    const r = planeta.radius || 7000.0;
    const ahora = actor.ahora || Date.now();
    const aCorte = arco(actor.dir, [el.nx, el.ny, el.nz], r);
    const aAmarre = arco(actor.dir, [el.ax, el.ay, el.az], r);
    let rol = '';
    if (actor.aPie && !actor.speeder && aCorte <= Ajustes.valor('salv_alcance_pie')) rol = 'corta';
    else if (actor.aPie && actor.speeder && aAmarre <= ALCANCE_AMARRE_SPEEDER) rol = 'sostiene';
    else if (!actor.aPie && actor.posada && aAmarre <= ALCANCE_AMARRE_NAVE) rol = 'sostiene';
    if (!rol) return { ok: false, motivo: 'lejos' };
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const otro = rol === 'corta' ? 'sostiene' : 'corta';
    el.roles = el.roles || {};
    el.roles[rol] = { token: ship.token, nombre: ship.name || '', t: ahora };
    const o = el.roles[otro];
    const base = { ok: true, tipo: inc.tipo, elemento: el.idx, rol, falta: otro };
    if (!o || ahora - o.t > Ajustes.valor('salv_ventana_coop_ms')) return Object.assign(base, { esperando: true });
    if (o.token === ship.token) return Object.assign(base, { esperando: true, solo: true });
    // ¡A la vez! La seccion se suelta.
    el.hecho = true;
    const pilotos = [{ token: ship.token, nombre: ship.name || '', rol }, { token: o.token, nombre: o.nombre, rol: otro }];
    const botines = {};
    for (const [k, p] of pilotos.entries()) {
        botines[p.token] = Objetos.tiraBotin('rara_pecio', Math.min(3, inc.nivel + 1), azarDe(inc.semilla + el.idx * 7919 + k * 104729));
    }
    inc.participantes = inc.participantes || [];
    for (const p of pilotos) if (!inc.participantes.includes(p.nombre)) inc.participantes.push(p.nombre);
    const out = Object.assign(base, { coop: true, pilotos, botines, recompensa: Ajustes.valor('salv_recompensa_coop'), terminado: false });
    delete out.falta;
    if (inc.elementos.every((e) => e.hecho)) {
        quita(inc);
        out.terminado = true;
        out.participantes = inc.participantes.slice();
    }
    return out;
}

/**
 * La paga del desguace de una seccion: a partes iguales entre los que la
 * soltaron y los compañeros de escuadron de cualquiera de ellos que esten en
 * el sistema (`companeros(token)` -> tokens presentes). [{token, creditos}]
 */
function repartoCoop(total, actores, companeros) {
    const todos = [];
    for (const t of actores) {
        if (!todos.includes(t)) todos.push(t);
        for (const c of (companeros ? companeros(t) : [])) if (!todos.includes(c)) todos.push(c);
    }
    if (!todos.length) return [];
    const parte = Math.floor(total / todos.length);
    const out = todos.map((t) => ({ token: t, creditos: parte }));
    out[0].creditos += total - parte * todos.length;
    return out;
}

/** Al posarse en una ciudad: se cobran los rescatados. {n, total} o null. */
function cobraRescate(ship, Reputacion) {
    const n = Math.floor(ship.rescatados || 0);
    if (n <= 0) return null;
    const total = n * Ajustes.valor('salv_recompensa_naufrago');
    ship.credits = (ship.credits || 0) + total;
    ship.rescatados = 0;
    if (Reputacion) Reputacion.aplica(ship, '', n * Ajustes.valor('salv_rep_naufrago'));
    return { n, total };
}

function paraCliente(inc) {
    return {
        id: inc.id, tipo: inc.tipo, medio: inc.medio || 'mar', planetId: inc.planetId, texto: inc.texto,
        nx: inc.nx, ny: inc.ny, nz: inc.nz, hx: inc.hx, hy: inc.hy, hz: inc.hz,
        hasta: inc.hasta, nivel: inc.nivel, profundidad: inc.profundidad,
        // El alijo se manda, pero el cliente no lo pinta hasta que el
        // escaner lo encuentra.
        oculto: OCULTOS.has(inc.tipo),
        coop: !!(TIPOS[inc.tipo] && TIPOS[inc.tipo].coop),
        elementos: inc.elementos.map((e) => {
            const o = { idx: e.idx, nx: e.nx, ny: e.ny, nz: e.nz, hecho: e.hecho };
            if (e.ax !== undefined) {
                o.ax = e.ax; o.ay = e.ay; o.az = e.az;
                // Quien esta en cada papel ahora mismo (solo el nombre).
                const vivo = (p) => (p && Date.now() - p.t <= Ajustes.valor('salv_ventana_coop_ms') ? p.nombre : '');
                o.corta = vivo(e.roles && e.roles.corta);
                o.sostiene = vivo(e.roles && e.roles.sostiene);
            }
            return o;
        }),
    };
}

/** Los de un sistema, para el cliente. `planetas`: los planetas del sistema. */
function delSistema(planetas) {
    const out = [];
    for (const p of planetas) for (const inc of deLPlaneta(p.id)) out.push(paraCliente(inc));
    return out;
}

module.exports = {
    VENTANA_COOP_MS, RECOMPENSA_COOP, REPUTACION_COOP, ALCANCE_AMARRE_NAVE, ALCANCE_AMARRE_SPEEDER, repartoCoop,
    ANCLAS, anclasDe, lugarCercano, MAX_TIERRA_POR_PLANETA,
    TIPOS, NOMBRES, EN_TIERRA, OCULTOS, RECOMPENSA_NAUFRAGO, REPUTACION_NAUFRAGO, MAX_A_BORDO, ALCANCE_PIE,
    ALCANCE_NAVE, ALCANCE_SPEEDER, esTierra, puedeTener,
    nace, pon, tick, accion, busca, deLPlaneta, cobraRescate, paraCliente, delSistema, arco, redacta,
    _estado: () => estado,
};
