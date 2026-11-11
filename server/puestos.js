/**
 * PUESTOS DE CARGA: los sitios de superficie donde se recoge y se entrega
 * mercancia (el oficio de transportista).
 *
 * Como las ciudades, un puesto es una entidad DISCRETA: el servidor lo genera
 * una vez a partir de la semilla del planeta y le manda al cliente los numeros
 * ya resueltos. No hay nada que replicar en tres lenguajes.
 *
 * Cada planeta tiene cinco, uno por TIPO. Cada tipo es un modelo de
 * client/assets/puestos adaptado por blender/puestos_carga.py, y su
 * distribucion -ranuras del muelle, bahias de entrega, terminal, pista,
 * cajas de colision- sale de server/puestos_modelos.json, que escribe ese mismo
 * script. La bahia que se ve y la que valida el servidor son la misma porque
 * salen del mismo archivo.
 *
 * EL SUELO ES UN PLANO. La cubierta de un puesto no es una cascara esferica a
 * radio fijo (como la de una ciudad) sino el plano tangente a distancia
 * `deckRadius` del centro: el modelo es plano y mide hasta 78 m de radio, y a
 * esa distancia la esfera ya cae 0,4 m por debajo del plano. Para una
 * direccion `dir` el suelo esta a `deckRadius / (dir . n)`. Esa cuenta tiene
 * que ser la misma en getGroundRadius (server.js), PilotFPSController._suelo_bajo
 * y PrediccionVuelo._suelo.
 *
 * MARCO LOCAL. Origen en `n * deckRadius`; ejes `ex` (x), `n` (y, arriba) y
 * `ez` (z), base DIESTRA (ex x n = ez). Se mandan ya calculados: el cliente no
 * reconstruye nada, pone Basis(ex, n, ez). Las coordenadas del JSON son
 * locales a este marco.
 */

const Terrain = require('./planet_terrain');
const Cities = require('./planet_cities');
const MODELOS = require('./puestos_modelos.json');
const Pueblos = require('./pueblos.js');
const Interiores = require('./interiores.js');
const Mar = require('./mar.js');
const PueblosMar = require('./pueblos_mar.js');
const Terminales = require('./terminales.js');
const Sectores = require('./sectores.js');

const TIPOS = ['colonia', 'puerto_industrial', 'investigacion', 'deposito', 'avanzado'];

// Quien opera cada tipo de puesto. La reputacion (fase de contratos) se lleva
// por empresa: cada una tiene su caracter y su exigencia.
const EMPRESAS = {
    titan: { id: 'titan', nombre: 'Consorcio Titan', repMin: 0 },
    helix: { id: 'helix', nombre: 'Helix Farmacéutica', repMin: 20 },
    vega: { id: 'vega', nombre: 'Vega Industries', repMin: 45 },
    frontera: { id: 'frontera', nombre: 'Cooperativa Frontera', repMin: 0 },
    colonos: { id: 'colonos', nombre: 'Colonos Unidos', repMin: 0 },
};
const EMPRESA_DE_TIPO = {
    puerto_industrial: 'titan', investigacion: 'helix', deposito: 'vega',
    avanzado: 'frontera', colonia: 'colonos',
};

// Que produce y que consume cada tipo: de aqui salen los contratos.
const ECONOMIA = {
    puerto_industrial: { produce: ['componentes', 'herramientas', 'repuestos'], consume: ['alimentos', 'reactivos', 'nucleos', 'grano', 'cristal'] },
    investigacion: { produce: ['medicamentos', 'muestras', 'instrumental'], consume: ['reactivos', 'repuestos', 'componentes', 'muestras', 'cristal'] },
    deposito: { produce: ['reactivos', 'nucleos', 'cristal'], consume: ['componentes', 'herramientas'] },
    // Una repetidora no fabrica nada, pero manda muestras de campo a analizar.
    avanzado: { produce: ['muestras'], consume: ['repuestos', 'alimentos', 'medicamentos', 'herramientas', 'grano', 'instrumental'] },
    colonia: { produce: ['alimentos', 'grano'], consume: ['herramientas', 'medicamentos', 'componentes', 'repuestos', 'instrumental'] },
};

const SUFIJOS = ['Vega', 'Orión', 'Kestrel', 'Helios', 'Nadir', 'Boreal', 'Tycho', 'Cygnus', 'Lyra',
    'Draco', 'Altair', 'Rigel', 'Deneb', 'Sirio', 'Hydra', 'Perseo', 'Auriga', 'Fénix'];

// Holgura de la cubierta sobre el punto mas alto del terreno que pisa, y paso
// de la rejilla con que se mide. Con paso 4 un promontorio entre muestras no
// sube mas de un palmo: 2,5 de holgura sobran (puestos.js lo verifica con una
// rejilla el doble de fina).
const DECK_CLEARANCE = 2.5;
const PASO_REJILLA = 4.0;
// El faldon baja esto por debajo del punto mas bajo.
const BASE_EMBED = 4.0;
// Anillo alrededor de la huella que tambien se mide: por ahi baja el talud y
// el terreno no puede asomar por encima de la cubierta.
const TALUD = 18.0;
// Distancias minimas, en metros sobre la superficie.
const LEJOS_CIUDAD = 2500.0;       // desde el borde del casco urbano
const LEJOS_PUESTO = 1500.0;
// Wipe del 15/10/2026: al menos 10 puestos (pueblos) por planeta, los cinco tipos
// dos veces, y a menos de ZONA_PUESTOS de la ciudad (con planetas de 70-100 km,
// repartidos por toda la esfera quedarian a cientos de km unos de otros).
const CUANTOS_PUESTOS = 10;
const ZONA_PUESTOS = 60000.0;
const LEJOS_SITIO = 700.0;         // yacimientos (las ruinas ya no: ver generaPuestos)
const MAX_LATITUD = 0.75;
const SEMILLA = 314.0;
// Candidatas: mas densas que las de las ciudades (700, a ~940 m unas de
// otras). Un puesto mide 50-90 m de radio y lo que importa es encontrar la
// loma llana: con 700 el mejor sitio de Jita Prime tenia 7,6 m de desnivel y
// la mediana de los cinco elegidos, 18. Se filtra con una rejilla gruesa y
// solo las mejores se miden en serio.
const CANDIDATAS = 4000;
const FINALISTAS = 80;
const ANGULO_AUREO = Math.PI * (3.0 - Math.sqrt(5.0));

/**
 * ¿Sus puestos son PUEBLOS (pueblos.js)? Los planetas aridos y de cañones,
 * el mismo criterio que las bases del desierto (bases_mundo.esArido).
 */
function esArido(p) {
    if (!p || p.gaseoso) return false;
    const fam = p.perfil && p.perfil.familia;
    return fam === 'arido' || fam === 'canon' || p.planetType === 'canyon';
}

/**
 * Que pueblo le toca al puesto que cae en `d` (direccion unitaria): 'desierto' en los
 * aridos y cañones, 'nieve' en los helados y en los puestos que caen en nieve de un
 * planeta con casquetes (la misma cuenta que pinta la nieve en planet_biomes.gdshader:
 * la cota de nieve baja con la latitud segun el snowLine del perfil), y null en el resto
 * (conservan su modelo con losa).
 */
function estiloDe(p, d) {
    if (!p || p.gaseoso) return null;
    if (esArido(p)) return 'desierto';
    const perfil = p.perfil || {};
    if (perfil.familia === 'helado') return 'nieve';
    // Wipe del 15/10/2026: todo puesto es un PUEBLO. Donde no hay nieve, el de su
    // familia: los templados tienen el suyo (16/10/2026, pueblos_templado.js), los exoticos el
    // del pantano (17/10/2026, pueblos_exotico.js); el resto, el del desierto (no hay todavia kit
    // volcanico).
    const sinNieve = perfil.familia === 'templado' ? 'templado' : (perfil.familia === 'exotico' ? 'exotico' : 'desierto');
    const sl = perfil.snowLine;
    if (!d || typeof sl !== 'number' || sl >= 1.2) return sinNieve;
    const elev = Terrain.planetElevation(d[0], d[1], d[2], p.terrainSeed || 0.0, p.radius);
    const alt = (elev - (p.seaLevel || 0.0)) * 7000.0 * Terrain.AMPLITUDE_RATIO;
    const liso = (a, b, x) => {
        const t = Math.max(0, Math.min(1, (x - a) / (b - a)));
        return t * t * (3 - 2 * t);
    };
    const cota = 210.0 + (-20.0 - 210.0) * liso(sl - 0.45, sl + 0.18, Math.abs(d[1]));
    return liso(cota, cota + 45.0, alt) > 0.5 ? 'nieve' : sinNieve;
}

// El casquete: latitudes donde se busca el puesto polar.
const LATITUD_POLAR = [0.8, 0.95];

/**
 * El sitio del puesto polar de un planeta con casquetes (o null): de las candidatas en
 * LATITUD_POLAR, en tierra firme y con nieve (estiloDe), la de menos relieve.
 */
function sitioPolar(planet, evitar, radioMax) {
    if (!planet || planet.gaseoso || esArido(planet)) return null;
    const perfil = planet.perfil || {};
    if (perfil.familia === 'helado' || typeof perfil.snowLine !== 'number' || perfil.snowLine >= 1.0) return null;
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const mar = planet.seaLevel || 0.0;
    const gruesas = [];
    for (const d of candidatas(seed + SEMILLA + 77.0)) {
        const lat = Math.abs(d[1]);
        if (lat < LATITUD_POLAR[0] || lat > LATITUD_POLAR[1]) continue;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + Cities.LAND_MARGIN) continue;
        if (evitar.some((e) => _angulo(d, e.d) * R < e.m)) continue;
        if (estiloDe(planet, d) !== 'nieve') continue;
        const ext = Cities.surfaceExtremes(d, 70.0, R, seed, mar, 7);
        if (ext.anyWater) continue;
        gruesas.push({ d, relieve: ext.hi - ext.lo });
    }
    gruesas.sort((a, b) => a.relieve - b.relieve);
    let mejor = null;
    for (const c of gruesas.slice(0, 30)) {
        const ext = Cities.surfaceExtremes(c.d, radioMax, R, seed, mar, Cities.gridSamples(radioMax, 12.0));
        if (ext.anyWater) continue;
        if (!mejor || ext.hi - ext.lo < mejor.relieve) mejor = { d: c.d, relieve: ext.hi - ext.lo };
    }
    return mejor;
}

/**
 * Los sitios de los puertos de un planeta TEMPLADO con mar (16/10/2026): pueblos de costa
 * (pueblos_templado.js), con embarcaderos. Plaza y talud en tierra firme (sin agua a 70 m) y
 * el agua a menos de ~110 m; los de menos relieve, separados entre si. Hasta `cuantos`.
 */
function sitiosCosteros(planet, evitar, cuantos) {
    if (!planet || planet.gaseoso) return [];
    const perfil = planet.perfil || {};
    if (perfil.familia !== 'templado' && perfil.familia !== 'exotico') return [];
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const mar = planet.seaLevel || 0.0;
    const gruesas = [];
    for (const d of candidatas(seed + SEMILLA + 151.0)) {
        if (Math.abs(d[1]) > MAX_LATITUD) continue;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + Cities.LAND_MARGIN) continue;
        if (evitar.some((e) => _angulo(d, e.d) * R < e.m)) continue;
        const cerca = Cities.surfaceExtremes(d, 72.0, R, seed, mar, 9);
        if (cerca.anyWater) continue;
        // agua DE VERDAD (no el margen de surfaceExtremes) a 78-114 m: mas de 0,6 m de fondo
        if (!aguaCerca(d, R, seed, mar)) continue;
        gruesas.push({ d, relieve: cerca.hi - cerca.lo });
    }
    gruesas.sort((a, b) => a.relieve - b.relieve);
    const out = [];
    for (const c of gruesas) {
        if (out.length >= cuantos) break;
        if (out.some((e) => _angulo(c.d, e.d) * R < LEJOS_PUESTO)) continue;
        out.push(c);
    }
    return out;
}

/**
 * Los sitios de los ASENTAMIENTOS DEL MAR (17/10/2026): uno o dos puestos mas por planeta que flotan
 * en mar abierto (pueblos_mar.js). Agua de verdad -ni lava, ni banquisa, ni la de los helados- con
 * fondo de sobra bajo todo el asentamiento (8 m en el centro, 5 m hasta 128 m), lo mas cerca posible
 * de la ciudad (dentro de ZONA_PUESTOS) y lejos de lo demas. Hasta `cuantos`.
 */
const MAR_RADIO = [0, 45, 90, 128];
function sitiosMarinos(planet, evitar, centro, cuantos) {
    if (!Mar.tieneMar(planet)) return [];
    const perfil = planet.perfil || {};
    if (perfil.familia === 'helado') return [];
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const gruesas = [];
    for (const d of candidatas(seed + SEMILLA + 233.0)) {
        if (Math.abs(d[1]) > MAX_LATITUD) continue;
        if (Mar.profundidad(planet, d) < 8.0) continue;
        if (centro && _angulo(d, centro) * R > ZONA_PUESTOS) continue;
        if (evitar.some((e) => _angulo(d, e.d) * R < e.m)) continue;
        gruesas.push({ d, lejos: centro ? _angulo(d, centro) * R : 0 });
    }
    gruesas.sort((a, b) => a.lejos - b.lejos);
    const out = [];
    for (const c of gruesas) {
        if (out.length >= cuantos) break;
        if (out.some((e) => _angulo(c.d, e.d) * R < LEJOS_PUESTO)) continue;
        let hondo = Mar.esMar(planet, c.d);
        for (const r of MAR_RADIO.slice(1)) {
            if (!hondo) break;
            for (const q of Mar.bordeDisco(planet, c.d, r)) {
                if (!Mar.esMar(planet, q) || Mar.profundidad(planet, q) < 5.0) {
                    hondo = false;
                    break;
                }
            }
        }
        if (hondo) out.push(c);
    }
    return out;
}

function aguaCerca(d, R, seed, mar) {
    const amp = Terrain.amplitud(R);
    const semilla = Math.abs(d[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let e1 = [semilla[1] * d[2] - semilla[2] * d[1], semilla[2] * d[0] - semilla[0] * d[2], semilla[0] * d[1] - semilla[1] * d[0]];
    const l1 = Math.hypot(...e1);
    e1 = e1.map((v) => v / l1);
    const e2 = [d[1] * e1[2] - d[2] * e1[1], d[2] * e1[0] - d[0] * e1[2], d[0] * e1[1] - d[1] * e1[0]];
    for (let k = 0; k < 24; k++) {
        const t = 2 * Math.PI * k / 24, c = Math.cos(t), s = Math.sin(t);
        for (const r of [78, 90, 102, 114]) {
            const f = r / R;
            const q = [d[0] + (e1[0] * c + e2[0] * s) * f, d[1] + (e1[1] * c + e2[1] * s) * f, d[2] + (e1[2] * c + e2[2] * s) * f];
            const l = Math.hypot(...q);
            if ((mar - Terrain.planetElevation(q[0] / l, q[1] / l, q[2] / l, seed, R)) * amp > 0.6) return true;
        }
    }
    return false;
}

function candidatas(semilla) {
    const out = [];
    for (let i = 0; i < CANDIDATAS; i++) {
        const y = 1.0 - (2.0 * i + 1.0) / CANDIDATAS;
        const r = Math.sqrt(Math.max(0.0, 1.0 - y * y));
        const th = ANGULO_AUREO * i + semilla * 2.399;
        out.push([Math.cos(th) * r, y, Math.sin(th) * r]);
    }
    return out;
}

function _hash(str) {
    let h = 2166136261;
    for (let i = 0; i < str.length; i++) {
        h ^= str.charCodeAt(i);
        h = Math.imul(h, 16777619);
    }
    return h >>> 0;
}

function _angulo(a, b) {
    const dot = a[0] * b[0] + a[1] * b[1] + a[2] * b[2];
    return Math.acos(Math.max(-1, Math.min(1, dot)));
}

/** Marco local diestro (ex, n, ez) de un puesto con giro `g` alrededor de n. */
function marco(n, g) {
    const semilla = Math.abs(n[1]) < 0.9 ? [0, 1, 0] : [1, 0, 0];
    let r = [
        semilla[1] * n[2] - semilla[2] * n[1],
        semilla[2] * n[0] - semilla[0] * n[2],
        semilla[0] * n[1] - semilla[1] * n[0],
    ];
    const rl = Math.hypot(r[0], r[1], r[2]);
    r = [r[0] / rl, r[1] / rl, r[2] / rl];
    // atras = r x n: con (r, n, atras) la base es diestra
    const b = [
        r[1] * n[2] - r[2] * n[1],
        r[2] * n[0] - r[0] * n[2],
        r[0] * n[1] - r[1] * n[0],
    ];
    const c = Math.cos(g), s = Math.sin(g);
    const ex = [r[0] * c - b[0] * s, r[1] * c - b[1] * s, r[2] * c - b[2] * s];
    const ez = [r[0] * s + b[0] * c, r[1] * s + b[1] * c, r[2] * s + b[2] * c];
    return { ex, ez };
}

/**
 * Los cinco puestos de un planeta. Deterministas: reiniciar el servidor no los
 * mueve. `ciudades`, `yacimientos` y `pois` son los ya generados, para no
 * pisarlos.
 */
function generaPuestos(planet, ciudades, yacimientos, pois) {
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const mar = planet.seaLevel || 0.0;

    const evitar = [];
    for (const c of ciudades || []) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.cityRadius || 900) + LEJOS_CIUDAD });
    for (const y of yacimientos || []) evitar.push({ d: [y.nx, y.ny, y.nz], m: (y.radius || 350) + LEJOS_SITIO });
    // Las ruinas (`pois`) ya NO se esquivan aqui: desde el 19/10/2026 son ellas
    // las que esquivan a los pueblos (Cities.generatePOIs), y asi moverlas no
    // mueve pueblos a los que apuntan contratos y cajas por id. El parametro
    // se queda para no romper a quien lo pasa.

    // Criba gruesa (70 m, rejilla de 7) y despues las finalistas con el radio
    // de la huella mas grande. Solo ordena: la cubierta de cada elegida se
    // mide aparte con rejilla fina sobre su huella real.
    // La ciudad del planeta (la primera): los puestos se agrupan alrededor.
    const centro = (ciudades && ciudades.length) ? [ciudades[0].nx, ciudades[0].ny, ciudades[0].nz] : null;
    const gruesas = [];
    for (const d of candidatas(seed + SEMILLA)) {
        if (Math.abs(d[1]) > MAX_LATITUD) continue;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + Cities.LAND_MARGIN) continue;
        if (evitar.some((e) => _angulo(d, e.d) * R < e.m)) continue;
        const ext = Cities.surfaceExtremes(d, 70.0, R, seed, mar, 7);
        if (ext.anyWater) continue;
        gruesas.push({ d, relieve: ext.hi - ext.lo, cerca: !centro || _angulo(d, centro) * R < ZONA_PUESTOS });
    }
    // Primero los de cerca de la ciudad, de mas llano a menos; detras el resto,
    // por si cerca no hay sitio para todos (un archipielago).
    gruesas.sort((a, b) => (b.cerca - a.cerca) || (a.relieve - b.relieve));
    const radioMax = Math.max(...TIPOS.map((t) => MODELOS.tipos[t].huella)) + TALUD;
    const puntuadas = [];
    for (const c of gruesas.slice(0, FINALISTAS)) {
        const ext = Cities.surfaceExtremes(c.d, radioMax, R, seed, mar, Cities.gridSamples(radioMax, 12.0));
        if (ext.anyWater) continue;
        puntuadas.push({ d: c.d, relieve: ext.hi - ext.lo, cerca: c.cerca });
    }
    puntuadas.sort((a, b) => (b.cerca - a.cerca) || (a.relieve - b.relieve));

    const elegidas = [];
    // En un planeta con casquetes polares (ni helado ni arido), el puesto AVANZADO -el
    // ultimo- se va al casquete: una base polar (pueblos_nieve.js) en la loma mas llana
    // con nieve.
    const polar = sitioPolar(planet, evitar, radioMax);
    // En un templado con mar, los dos puertos industriales (los huecos 1 y 6) se van a la
    // orilla: pueblos de costa con embarcaderos.
    const costeros = sitiosCosteros(planet, polar ? evitar.concat([{ d: polar.d, m: LEJOS_PUESTO }]) : evitar, 2);
    const reservados = (polar ? 1 : 0) + costeros.length;
    for (const c of puntuadas) {
        if (elegidas.length >= CUANTOS_PUESTOS - reservados) break;
        if (elegidas.some((e) => _angulo(c.d, e.d) * R < LEJOS_PUESTO)) continue;
        if (polar && _angulo(c.d, polar.d) * R < LEJOS_PUESTO) continue;
        if (costeros.some((e) => _angulo(c.d, e.d) * R < LEJOS_PUESTO)) continue;
        elegidas.push(c);
    }
    costeros.forEach((c, k) => elegidas.splice(Math.min(1 + 5 * k, elegidas.length), 0, c));
    if (polar && elegidas.length === CUANTOS_PUESTOS - 1) elegidas.push(polar);

    const puestos = [];
    const usados = new Set(); // los nombres ya dados en este planeta
    for (let i = 0; i < elegidas.length; i++) {
        // La colonia -la mas grande- se queda con el sitio mas llano.
        // Los cinco tipos por turno; el polar (el ultimo) sigue siendo el avanzado.
        const tipo = (polar && i === elegidas.length - 1 && elegidas[i] === polar) ? 'avanzado' : TIPOS[i % TIPOS.length];
        // Con el indice: dos puestos del mismo tipo no se llaman igual.
        const h = _hash(planet.id + ':' + tipo + (i >= TIPOS.length ? ':' + i : ''));
        const m = MODELOS.tipos[tipo];
        // El hash solo propone el nombre: si ya lo lleva otro pueblo del planeta, el
        // siguiente sufijo (o numero). El hash no cambia: sitio, giro y trazado tampoco.
        const nombre = nombreLibre(usados, tipo === 'puerto_industrial'
            ? (k) => `${m.nombre} ${String(1 + ((h >>> 5) % 9) + k).padStart(2, '0')}`
            : (k) => `${m.nombre} ${SUFIJOS[((h >>> 12) + k) % SUFIJOS.length]}`);
        puestos.push(hazPuestoEn(planet, i, elegidas[i].d, tipo, nombre, h));
    }

    // Y uno o dos ASENTAMIENTOS DEL MAR (17/10/2026), detras de los de tierra: los que ya habia no
    // cambian de id ni de sitio. El primero, un mercado (colonia); el segundo, un puerto.
    const ocupados = evitar.concat(puestos.map((p) => ({ d: [p.nx, p.ny, p.nz], m: LEJOS_PUESTO })));
    sitiosMarinos(planet, ocupados, centro, 2).forEach((c, k) => {
        const tipo = TIPOS_MAR[k];
        const m = MODELOS.tipos[tipo];
        const d = c.d;
        const h = _hash(planet.id + ':' + tipo + ':mar:' + k);
        const g = ((h % 3600) / 3600) * 2 * Math.PI;
        const { ex, ez } = marco(d, g);
        const empresa = EMPRESAS[EMPRESA_DE_TIPO[tipo]];
        const p = {
            id: `${planet.id}_puesto_${puestos.length}`,
            nombre: nombreLibre(usados, (j) => `${NOMBRES_MAR[tipo]} ${SUFIJOS[((h >>> 12) + j) % SUFIJOS.length]}`),
            tipo,
            modelo: m.modelo,
            empresaId: empresa.id,
            empresa: empresa.nombre,
            planetId: planet.id,
            nx: d[0],
            ny: d[1],
            nz: d[2],
            ex,
            ez,
            giro: Number(g.toFixed(6)),
            plataformaRadio: m.huella,
            talud: TALUD,
            deckRadius: 0,
            baseRadius: 0,
            produce: ECONOMIA[tipo].produce,
            consume: ECONOMIA[tipo].consume,
        };
        puestos.push(p);
        hazPuebloMar(p, planet, h);
    });

    // Y las CABECERAS DE LOS CUMULOS (10/11/2026, sectores.js): un pueblo en cada sector del planeta
    // fuera de la zona de la ciudad, con la funcion que pide el sitio y sus satelites alrededor
    // (que monta hitos.js). Detras de todo lo anterior: los ids de siempre no cambian.
    const yaHay = evitar.concat(puestos.map((p) => ({ d: [p.nx, p.ny, p.nz], m: p.plataformaRadio || 80 })));
    for (const c of Sectores.genera(planet, ciudades, yaHay, yacimientos, usados)) {
        const i = puestos.length;
        const p = hazPuestoEn(planet, i, c.d, c.tipo, c.nombre, _hash(planet.id + ':cumulo:' + c.sector));
        p.cumulo = { sector: c.sector, funcion: c.funcion, comarca: c.comarca, sat: c.sat };
        puestos.push(p);
    }
    return puestos;
}

/**
 * Un puesto de tipo `tipo` en la direccion `d`: su marco, su cubierta y, si le toca, su pueblo.
 * `i` es su indice en el planeta (el id es `<planeta>_puesto_<i>`) y `h` el hash del que salen giro y trazado.
 */
function hazPuestoEn(planet, i, d, tipo, nombre, h) {
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const mar = planet.seaLevel || 0.0;
    const m = MODELOS.tipos[tipo];
    const radioMedido = m.huella + TALUD;
    const ext = Cities.surfaceExtremes(d, radioMedido, R, seed, mar,
        Cities.gridSamples(radioMedido, PASO_REJILLA));
    const g = ((h % 3600) / 3600) * 2 * Math.PI;
    const { ex, ez } = marco(d, g);
    const empresa = EMPRESAS[EMPRESA_DE_TIPO[tipo]];
    const estilo = estiloDe(planet, d);
    const pueblo = !!estilo;
    // Un pueblo no lleva cubierta: la plaza se ALLANA a la cota media del
    // terreno (como la casa del jugador) y el resto sigue el relieve.
    const medida = pueblo ? Cities.surfaceExtremes(d, Pueblos.ALLANADO.radio, R, seed, mar,
        Cities.gridSamples(Pueblos.ALLANADO.radio, PASO_REJILLA)) : null;
    const p = {
        id: `${planet.id}_puesto_${i}`,
        nombre,
        tipo,
        modelo: m.modelo,
        empresaId: empresa.id,
        empresa: empresa.nombre,
        planetId: planet.id,
        // Sin redondear: el marco tiene que ser ortonormal de verdad. Con
        // seis decimales `n` deja de ser unitario en 1e-6, y a 7 km del
        // centro eso son milimetros de error en el plano del suelo.
        nx: d[0],
        ny: d[1],
        nz: d[2],
        ex,
        ez,
        giro: Number(g.toFixed(6)),
        plataformaRadio: m.huella,
        talud: TALUD,
        deckRadius: Number((ext.hi + DECK_CLEARANCE).toFixed(3)),
        baseRadius: Number((ext.lo - BASE_EMBED).toFixed(3)),
        produce: ECONOMIA[tipo].produce,
        consume: ECONOMIA[tipo].consume,
    };
    if (pueblo) hazPueblo(p, planet, medida, h, estilo);
    return p;
}

/**
 * El primero de `propuesta(0)`, `propuesta(1)`... que no este en `usados`, y lo
 * anota. Dos pueblos de un planeta no se llaman igual: la radio, el salvamento y
 * los contratos los nombran, y con nombres repetidos no se sabe de cual hablan.
 */
function nombreLibre(usados, propuesta) {
    let nombre = propuesta(0);
    for (let k = 1; usados.has(nombre) && k < 100; k++) nombre = propuesta(k);
    usados.add(nombre);
    return nombre;
}

// Los tipos de los asentamientos del mar, por orden, y como se llaman.
const TIPOS_MAR = ['colonia', 'puerto_industrial'];
const NOMBRES_MAR = { colonia: 'Mercado Flotante', puerto_industrial: 'Puerto Flotante' };

/**
 * Un asentamiento del mar: su origen es la CUBIERTA (la lamina del mar + PueblosMar.CUBIERTA) y lo
 * que se pisa son sus plataformas -el circulo del centro y los hexagonos-, que pasan al allanado
 * (`allanados`, con la forma hexagonal: Viviendas.sueloCasas y NetworkManager.nivela_casas).
 */
function hazPuebloMar(p, planet, h) {
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    p.pueblo = true;
    p.estilo = 'mar';
    p.semillaPueblo = (h ^ 0x7a11e5) >>> 0;
    const rMar = Mar.radioMar(planet);
    p.deckRadius = Number((rMar + PueblosMar.CUBIERTA).toFixed(3));
    const fondo = R + Terrain.MIN_HEIGHT + Terrain.planetElevation(p.nx, p.ny, p.nz, seed, R) * Terrain.amplitud(R);
    p.baseRadius = Number((fondo - BASE_EMBED).toFixed(3));
    p.platformRadius = PueblosMar.ALLANADO.radio;
    p.talud = PueblosMar.ALLANADO.talud;
    Object.defineProperty(p, '_relieve', {
        value: { R, seed, mar: planet.seaLevel || 0.0 },
        enumerable: false,
    });
    const pl = planoDe(p);
    p.plataformaRadio = Math.ceil(pl.radio + 4);
    const r3 = (v) => Number(v.toFixed(6));
    p.allanados = pl.plataformas.map((q) => {
        const w = aPlaneta(p, q.x, 0, q.z);
        const l = Math.hypot(w.x, w.y, w.z);
        const e = {
            nx: r3(w.x / l), ny: r3(w.y / l), nz: r3(w.z / l), deckRadius: Number(l.toFixed(3)),
            platformRadius: q.forma === 'circulo' ? q.r - 0.4 : q.r, talud: q.forma === 'circulo' ? 0.4 : 0.15, mar: true,
        };
        if (q.forma === 'hex') e.hex = [r3(p.ex[0]), r3(p.ex[1]), r3(p.ex[2]), r3(p.ez[0]), r3(p.ez[1]), r3(p.ez[2])];
        return e;
    });
}

// ------------------------------------------------------------
//  Pueblos (planetas aridos)
// ------------------------------------------------------------

// El plano de cada pueblo, generado la primera vez que se pide (id -> plano).
const planos = new Map();

/**
 * Convierte un puesto en pueblo: su origen pasa a la cota del allanado (no a
 * una cubierta por encima del terreno), lleva los campos con que se allana
 * el suelo -los de una casa: platformRadius, talud y deckRadius como cota-,
 * y su radio pasa a ser el del pueblo entero. El plano se genera aparte
 * (`planoDe`), a la primera.
 */
function hazPueblo(p, planet, medida, h, estilo = 'desierto') {
    p.pueblo = true;
    p.estilo = estilo;
    p.semillaPueblo = (h ^ 0x7a11e5) >>> 0;
    p.deckRadius = Number(medida.media.toFixed(3));
    p.baseRadius = Number((medida.lo - BASE_EMBED).toFixed(3));
    p.platformRadius = Pueblos.ALLANADO.radio;
    p.talud = Pueblos.ALLANADO.talud;
    // Con que relieve se asienta (no viaja al cliente)
    Object.defineProperty(p, '_relieve', {
        value: { R: planet.radius || 7000.0, seed: planet.terrainSeed || 0.0, mar: planet.seaLevel || 0.0 },
        enumerable: false,
    });
    p.plataformaRadio = Math.ceil(planoDe(p).radio + 4);
}

/**
 * El suelo del pueblo en su marco local: el relieve de verdad, allanado bajo
 * la plaza con la misma curva que la casa del jugador (Viviendas.sueloCasas,
 * NetworkManager.nivela_casas y la malla de PlanetSurface).
 */
function sueloPueblo(p) {
    const { R, seed, mar } = p._relieve;
    const A = { radio: p.platformRadius || Pueblos.ALLANADO.radio, talud: Number.isFinite(p.talud) ? p.talud : Pueblos.ALLANADO.talud };
    return (x, z) => {
        const q = aPlaneta(p, x, 0, z);
        const l = Math.hypot(q.x, q.y, q.z);
        const nx = q.x / l, ny = q.y / l, nz = q.z / l;
        let r = Terrain.planetSurfaceRadius(nx, ny, nz, R, seed, mar);
        const dist = Math.hypot(nx - p.nx, ny - p.ny, nz - p.nz) * R;
        if (dist <= A.radio) r = p.deckRadius;
        else if (dist < A.radio + A.talud) {
            let t = (dist - A.radio) / A.talud;
            t = t * t * (3 - 2 * t);
            r = p.deckRadius + (r - p.deckRadius) * t;
        }
        const s = r / l;
        return aLocal(p, q.x * s, q.y * s, q.z * s).y;
    };
}

/**
 * La profundidad del agua bajo (x, z) del marco del pueblo, en metros: > 0 en el mar,
 * <= 0 en tierra (cuanto sobresale). Con el mismo allanado que sueloPueblo.
 */
function aguaPueblo(p) {
    const { R, seed, mar } = p._relieve;
    const A = Pueblos.ALLANADO;
    const amp = Terrain.amplitud(R);
    const rMar = R + Terrain.MIN_HEIGHT + mar * amp;
    return (x, z) => {
        const q = aPlaneta(p, x, 0, z);
        const l = Math.hypot(q.x, q.y, q.z);
        const nx = q.x / l, ny = q.y / l, nz = q.z / l;
        let r = R + Terrain.MIN_HEIGHT + Terrain.planetElevation(nx, ny, nz, seed, R) * amp;
        const dist = Math.hypot(nx - p.nx, ny - p.ny, nz - p.nz) * R;
        if (dist <= A.radio) r = p.deckRadius;
        else if (dist < A.radio + A.talud) {
            let t = (dist - A.radio) / A.talud;
            t = t * t * (3 - 2 * t);
            r = p.deckRadius + (r - p.deckRadius) * t;
        }
        return rMar - r;
    };
}

/** El plano del pueblo de un puesto (o null si no es pueblo). */
function planoDe(p) {
    if (!p || !p.pueblo || !p._relieve) return null;
    let pl = planos.get(p.id);
    if (!pl) {
        const viejo = MODELOS.tipos[p.tipo] || {};
        pl = Pueblos.genera(p.semillaPueblo, p.tipo, {
            estilo: p.estilo || 'desierto',
            variante: p.variante,
            suelo: sueloPueblo(p),
            agua: p.estilo === 'templado' || p.estilo === 'exotico' ? aguaPueblo(p) : null,
            radioCubierta: p.estilo === 'mar' || p.variante === 'mar' ? p.deckRadius : 0,
            nRanuras: (viejo.ranuras || []).length || 12,
            nBahias: (viejo.bahias || []).length || 4,
        });
        planos.set(p.id, pl);
    }
    return pl;
}


/**
 * La cantina y la tienda de un pueblo: [{tipo, x, y, z, r, pos}], con x/y/z en
 * el marco del pueblo y `pos` (el centro de la sala, a 1 m del suelo) relativa
 * al centro del planeta. Vacio si no es pueblo.
 */
function localesDe(p) {
    const pl = planoDe(p);
    if (!pl) return [];
    return pl.piezas.filter((q) => Pueblos.LOCAL.test(q.n)).map((q) => ({
        tipo: /^p[bntem]_cantina/.test(q.n) ? 'cantina' : 'tienda', n: q.n, x: q.x, y: q.y || 0, z: q.z, r: q.r || 0,
        pos: aPlaneta(p, q.x, (q.y || 0) + 1.0, q.z),
    }));
}

// ------------------------------------------------------------
//  Terminales de viajeros (terminales.js, docs/pasajeros_fase2.md)
// ------------------------------------------------------------

const TERMINALES_TIERRA = 2;
const LEJOS_CIUDAD_TERMINAL = 1200.0;      // del borde del casco urbano: estan cerca de la ciudad

/**
 * Las TERMINALES de viajeros de un planeta (03/11/2026): dos en tierra y, si tiene mar, una flotante.
 * Son aparte de los puestos (no tienen carga: ni muelle ni bahias), pero tienen su misma forma
 * (id, marco, allanado, plano) y el cliente las recibe con ellos. Deterministas: solo esquivan lo que
 * sale de la semilla (ciudades, puestos, ruinas, maravillas) y lo demas las esquiva a ellas (bases,
 * circuitos, cuevas, yacimientos). Ids `<planeta>_terminal_<k>`.
 */
function generaTerminales(planet, ciudades, puestos, pois, maravillas) {
    if (!planet || planet.gaseoso) return [];
    const R = planet.radius || 7000.0;
    const seed = planet.terrainSeed || 0.0;
    const mar = planet.seaLevel || 0.0;
    const A = Terminales.ALLANADO;
    const evitar = [];
    for (const c of ciudades || []) evitar.push({ d: [c.nx, c.ny, c.nz], m: (c.cityRadius || 900) + LEJOS_CIUDAD_TERMINAL });
    for (const p of puestos || []) evitar.push({ d: [p.nx, p.ny, p.nz], m: LEJOS_PUESTO });
    for (const p of pois || []) if (isFinite(p.nx)) evitar.push({ d: [p.nx, p.ny, p.nz], m: 400 });
    for (const m of maravillas || []) if (isFinite(m.nx)) evitar.push({ d: [m.nx, m.ny, m.nz], m: (m.radio || 300) + 300 });
    const centro = (ciudades && ciudades.length) ? [ciudades[0].nx, ciudades[0].ny, ciudades[0].nz] : null;
    const usados = new Set((puestos || []).map((p) => p.nombre));
    const out = [];

    // EN TIERRA: lo mas llano cerca de la ciudad, con sitio para la plaza allanada entera
    const gruesas = [];
    for (const d of candidatas(seed + SEMILLA + 911.0)) {
        if (Math.abs(d[1]) > MAX_LATITUD) continue;
        if (Terrain.planetElevation(d[0], d[1], d[2], seed, R) <= mar + Cities.LAND_MARGIN) continue;
        if (evitar.some((e) => _angulo(d, e.d) * R < e.m)) continue;
        const ext = Cities.surfaceExtremes(d, 70.0, R, seed, mar, 7);
        if (ext.anyWater) continue;
        gruesas.push({ d, relieve: ext.hi - ext.lo, cerca: !centro || _angulo(d, centro) * R < ZONA_PUESTOS });
    }
    gruesas.sort((a, b) => (b.cerca - a.cerca) || (a.relieve - b.relieve));
    const rMedido = A.radio + A.talud;
    const elegidas = [];
    for (const c of gruesas.slice(0, FINALISTAS)) {
        if (elegidas.length >= TERMINALES_TIERRA) break;
        if (elegidas.some((e) => _angulo(c.d, e.d) * R < LEJOS_PUESTO * 2)) continue;
        const ext = Cities.surfaceExtremes(c.d, rMedido, R, seed, mar, Cities.gridSamples(rMedido, 12.0));
        if (ext.anyWater || ext.hi - ext.lo > 40) continue;
        elegidas.push(c);
    }
    elegidas.forEach((c, k) => {
        const d = c.d;
        const h = _hash(planet.id + ':terminal:' + k);
        const g = ((h % 3600) / 3600) * 2 * Math.PI;
        const { ex, ez } = marco(d, g);
        const estilo = estiloDe(planet, d);
        const medida = Cities.surfaceExtremes(d, A.radio, R, seed, mar, Cities.gridSamples(A.radio, PASO_REJILLA));
        const p = baseTerminal(planet, k, d, ex, ez, g, h, usados);
        p.variante = Terminales.varianteDe(estilo, h);
        p.deckRadius = Number(medida.media.toFixed(3));
        p.baseRadius = Number((medida.lo - BASE_EMBED).toFixed(3));
        p.platformRadius = A.radio;
        p.talud = A.talud;
        Object.defineProperty(p, '_relieve', { value: { R, seed, mar }, enumerable: false });
        const pl = planoDe(p);
        p.plataformaRadio = Math.ceil(pl.radio + 4);
        // dos allanados: la PLATAFORMA (alzada, primero: gana) y la plaza entera
        // (los dos, HUNDE por debajo de las losas y de la plataforma: a la misma cota, el terreno las tapaba)
        const H = Terminales.HUNDE;
        p.allanados = [
            { nx: p.nx, ny: p.ny, nz: p.nz, deckRadius: Number((p.deckRadius + Terminales.ALZA_PAD - H).toFixed(3)), platformRadius: pl.radioPista, talud: 0.3 },
            { nx: p.nx, ny: p.ny, nz: p.nz, deckRadius: Number((p.deckRadius - H).toFixed(3)), platformRadius: A.radio, talud: A.talud },
        ];
        out.push(p);
    });

    // EN EL MAR: una, flotante (como los asentamientos del mar)
    const ocupados = evitar.concat(out.map((p) => ({ d: [p.nx, p.ny, p.nz], m: LEJOS_PUESTO })));
    sitiosMarinos(planet, ocupados, centro, 1).forEach((c) => {
        const k = out.length;
        const d = c.d;
        const h = _hash(planet.id + ':terminal:mar');
        const g = ((h % 3600) / 3600) * 2 * Math.PI;
        const { ex, ez } = marco(d, g);
        const p = baseTerminal(planet, k, d, ex, ez, g, h, usados);
        p.variante = 'mar';
        p.estiloMar = true;
        const rMar = Mar.radioMar(planet);
        p.deckRadius = Number((rMar + Terminales.CUBIERTA).toFixed(3));
        const fondo = R + Terrain.MIN_HEIGHT + Terrain.planetElevation(d[0], d[1], d[2], seed, R) * Terrain.amplitud(R);
        p.baseRadius = Number((fondo - BASE_EMBED).toFixed(3));
        p.platformRadius = 30.6;
        p.talud = 0.4;
        Object.defineProperty(p, '_relieve', { value: { R, seed, mar }, enumerable: false });
        const pl = planoDe(p);
        p.plataformaRadio = Math.ceil(pl.radio + 4);
        const r3 = (v) => Number(v.toFixed(6));
        p.allanados = pl.plataformas.map((q) => {
            const w = aPlaneta(p, q.x, 0, q.z);
            const l = Math.hypot(w.x, w.y, w.z);
            const e = {
                nx: r3(w.x / l), ny: r3(w.y / l), nz: r3(w.z / l), deckRadius: Number(l.toFixed(3)),
                platformRadius: q.forma === 'circulo' ? q.r - 0.4 : q.r, talud: q.forma === 'circulo' ? 0.4 : 0.15, mar: true,
            };
            if (q.forma === 'hex') e.hex = [r3(p.ex[0]), r3(p.ex[1]), r3(p.ex[2]), r3(p.ez[0]), r3(p.ez[1]), r3(p.ez[2])];
            return e;
        });
        out.push(p);
    });
    return out;
}

const NOMBRES_TERMINAL = ['Terminal de Viajeros', 'Estación de Viajeros', 'Terminal'];

function baseTerminal(planet, k, d, ex, ez, g, h, usados) {
    const base = NOMBRES_TERMINAL[(h >>> 3) % NOMBRES_TERMINAL.length];
    return {
        id: `${planet.id}_terminal_${k}`,
        nombre: nombreLibre(usados, (j) => `${base} ${SUFIJOS[((h >>> 12) + j) % SUFIJOS.length]}`),
        tipo: 'terminal',
        terminalViajeros: true,
        modelo: '',
        empresaId: '',
        empresa: 'Viajeros',
        planetId: planet.id,
        nx: d[0],
        ny: d[1],
        nz: d[2],
        ex,
        ez,
        giro: Number(g.toFixed(6)),
        pueblo: true,
        estilo: 'terminal',
        semillaPueblo: (h ^ 0x7e2a11) >>> 0,
        plataformaRadio: 80,
        produce: [],
        consume: [],
    };
}

/** Los allanados de los pueblos de un planeta, con la forma de una casa (para sueloCasas). */
function allanadosDe(lista) {
    return (lista || []).filter((p) => p.pueblo).flatMap((p) => p.allanados || [{
        nx: p.nx, ny: p.ny, nz: p.nz, deckRadius: p.deckRadius, platformRadius: p.platformRadius, talud: p.talud,
    }]);
}

/** Puesto cuya cubierta contiene la direccion dada, o null. */
function puestoEnDireccion(lista, nx, ny, nz) {
    if (!lista || lista.length === 0) return null;
    for (const p of lista) {
        const c = nx * p.nx + ny * p.ny + nz * p.nz;
        if (c <= 0.0) continue;
        // distancia sobre el plano de la cubierta hasta el centro
        const tan = Math.sqrt(Math.max(0.0, 1.0 - c * c)) / c;
        if (tan * p.deckRadius <= p.plataformaRadio) return p;
    }
    return null;
}

/** Radio del suelo (el plano de la cubierta) en la direccion dada. Un pueblo
 *  no tiene cubierta: su suelo es el terreno allanado (allanadosDe). */
function sueloEn(p, nx, ny, nz) {
    const c = nx * p.nx + ny * p.ny + nz * p.nz;
    return p.deckRadius / Math.max(c, 1e-6);
}

/** Posicion relativa al centro del planeta -> coordenadas locales del puesto. */
function aLocal(p, x, y, z) {
    const ox = x - p.nx * p.deckRadius, oy = y - p.ny * p.deckRadius, oz = z - p.nz * p.deckRadius;
    return {
        x: ox * p.ex[0] + oy * p.ex[1] + oz * p.ex[2],
        y: ox * p.nx + oy * p.ny + oz * p.nz,
        z: ox * p.ez[0] + oy * p.ez[1] + oz * p.ez[2],
    };
}

/** Coordenadas locales del puesto -> posicion relativa al centro del planeta. */
function aPlaneta(p, x, y, z) {
    return {
        x: p.nx * (p.deckRadius + y) + p.ex[0] * x + p.ez[0] * z,
        y: p.ny * (p.deckRadius + y) + p.ex[1] * x + p.ez[1] * z,
        z: p.nz * (p.deckRadius + y) + p.ex[2] * x + p.ez[2] * z,
    };
}

/**
 * La distribucion de un puesto -ranuras, bahias, terminal, pista-: la del
 * plano de su pueblo, o la del modelo de su tipo. Acepta el puesto (lo
 * correcto) o, por compatibilidad, el nombre del tipo.
 */
function modelo(p) {
    if (p && typeof p === 'object') return planoDe(p) || MODELOS.tipos[p.tipo] || null;
    return MODELOS.tipos[p] || null;
}

/** Centro de la pista en coordenadas del planeta (para guiar y aterrizar). */
function pista(p) {
    const m = modelo(p);
    const c = m.pista.centro;
    return Object.assign(aPlaneta(p, c[0], c[1], c[2]), { radio: m.pista.radio });
}

/**
 * Lo que un puesto lleva fuera de sus campos: el relieve con que se asento
 * (`_relieve`, no enumerable) y su plano ya hecho (cache del modulo). Un
 * worker_thread (generador_sistemas.js) devuelve los puestos como datos y
 * esto se pierde por el camino: `oculto` lo saca alli y `adopta` lo vuelve
 * a poner en este hilo.
 */
function oculto(p) {
    if (!p || !p._relieve) return null;
    return { relieve: p._relieve, plano: p.pueblo ? planoDe(p) : null };
}
function adopta(p, o) {
    if (!p || !o || !o.relieve) return;
    Object.defineProperty(p, '_relieve', { value: o.relieve, enumerable: false });
    if (o.plano) planos.set(p.id, o.plano);
}

/** Lo que se manda al cliente: el puesto y su distribucion. */
function paraCliente(p) {
    const out = Object.assign({}, p);
    if (p.pueblo) out.plano = planoParaCliente(p);
    return out;
}

// El plano tal como viaja: el mismo, pero con el interior de la cantina y la tienda compactado
// (Interiores.paraCliente). Se guarda, como el plano.
const planosCliente = new Map();
function planoParaCliente(p) {
    const pl = planoDe(p);
    if (!pl) return pl;
    let c = planosCliente.get(p.id);
    if (!c || c.de !== pl) {
        const piezas = pl.piezas.map((q) => (q.dentro ? Object.assign({}, q, { dentro: Interiores.paraCliente(q.dentro) }) : q));
        c = { de: pl, plano: Object.assign({}, pl, { piezas }) };
        planosCliente.set(p.id, c);
    }
    return c.plano;
}

/** Distribuciones de todos los tipos, una sola vez en s_init. */
function modelosParaCliente() {
    return MODELOS.tipos;
}

module.exports = {
    TIPOS,
    EMPRESAS,
    esArido,
    estiloDe,
    _aguaPueblo: (p) => aguaPueblo(p),
    sitiosCosteros,
    sitiosMarinos,
    generaTerminales,
    _sueloPueblo: (p) => sueloPueblo(p),
    planoDe,
    oculto,
    adopta,
    allanadosDe,
    localesDe,
    ECONOMIA,
    DECK_CLEARANCE,
    PASO_REJILLA,
    TALUD,
    LEJOS_CIUDAD,
    LEJOS_PUESTO,
    generaPuestos,
    puestoEnDireccion,
    sueloEn,
    aLocal,
    aPlaneta,
    marco,
    modelo,
    pista,
    paraCliente,
    modelosParaCliente,
};
