'use strict';
/**
 * CLIMA DE LAS COMARCAS (servidor)
 *
 * La misma cuenta que client/scripts/AmbientePlaneta.gd (evento_en y
 * clima_en): episodios por TIPO de comarca, sacados del reloj en ventanas
 * de CLIMA_VENTANA segundos. En cada ventana, con probabilidad CLIMA_PROB,
 * hay episodio, que sube y baja suave dentro de ella. Todos -clientes y
 * servidor- ven el mismo tiempo sin un mensaje de red.
 *
 *   sabana  -> tormenta de polvo
 *   pantano -> llovizna y bruma
 *   aurora  -> ventisca
 *
 * Las comarcas nuevas tiran del clima de la vieja que imitan (`como` de
 * ComarcasCatalogo.gd, BiomasExtra.pliega): el cañón verde es sabana y la
 * selva luminosa es pantano. Banco de paridad: tests/clima_paridad.js.
 *
 * Lo que hace el clima en el juego (19/10/2026):
 *   - al acabar una tormenta o una ventisca nacen restos o zulos en esa
 *     comarca (server.js, reloj de salvamento: Clima.acabados + Clima.sitio);
 *   - durante una ventisca el radar del speeder y el escaner de salvamento
 *     ven menos (mermaRadar; el cliente hace la misma cuenta);
 *   - la radio da el parte de los episodios que vienen (pronostico);
 *   - un temporal hace que los pueblos de la comarca gasten mas
 *     existencias (contratos.consume: multConsumo).
 */
const Ajustes = require('./ajustes');
const Comarcas = require('./comarcas');
const Mar = require('./mar');

const CLIMA_VENTANA = 600;     // s
const CLIMA_PROB = 0.40;
// Indice de cada tipo en la cuenta (CLIMA_TIPOS del cliente).
const TIPOS = { sabana: 0, pantano: 1, aurora: 2 };
const EPISODIO = { sabana: 'tormenta', pantano: 'llovizna', aurora: 'ventisca' };
const NOMBRE = { tormenta: 'tormenta de polvo', llovizna: 'llovizna y bruma', ventisca: 'ventisca' };
// Las comarcas nuevas que heredan clima (las demas heredan de biomas sin clima).
const COMO = { canon_verde: 'sabana', luminosa: 'pantano' };
// Lo que el radar y el escaner ven en plena ventisca (fraccion de su alcance).
const VENTISCA_RADAR = 0.35;
// En pleno temporal, los pueblos de la comarca gastan esto mas deprisa.
const TEMPORAL_CONSUMO = 3.0;
// Al acabar una tormenta o ventisca: probabilidad de que deje algo en cada
// planeta, y cuantos incidentes del clima puede haber a la vez en uno.
const CLIMA_SALV_PROB = 0.6;
const CLIMA_SALV_MAX = 2;
// Peso de comarca a partir del cual un sitio "esta" en ella (la regla de la flora).
const DENTRO = 0.5;

const fposmod = (a, b) => {
    const r = a % b;
    return r < 0 ? r + b : r;
};
const ventanaS = () => Ajustes.valor('clima_ventana_s');
const prob = () => Ajustes.valor('clima_prob');

/** El sorteo de la ventana para un tipo (0..1): hay episodio si es <= CLIMA_PROB. */
function sorteo(tipo, ventana) {
    return fposmod(Math.sin((ventana + tipo * 37.0) * 12.9898) * 43758.5453, 1.0);
}

/** 0..1: cuanto episodio hay en el instante `tUnix` (s) para el tipo (indice). Como evento_en. */
function eventoEn(tipo, tUnix) {
    const v = ventanaS();
    const ventana = Math.floor(tUnix / v);
    const h = sorteo(tipo, ventana);
    if (h > prob()) return 0.0;
    const fase = fposmod(tUnix, v) / v;
    const forma = Math.min(Math.max(Math.sin(fase * Math.PI) * 1.6, 0.0), 1.0);
    return forma * (0.6 + (1.0 - 0.6) * (h / prob()));
}

/** Pesos de comarca (NT) plegados a los tres climas: {sabana, pantano, aurora}. */
function pliega(w) {
    const r = { sabana: 0, pantano: 0, aurora: 0 };
    if (!w) return r;
    for (let t = 0; t < Comarcas.NT; t++) {
        const k = Comarcas.CLAVES[t];
        const a = TIPOS[k] !== undefined ? k : COMO[k];
        if (a) r[a] += w[t];
    }
    return r;
}

function _con(pc, tUnix) {
    const out = {
        tormenta: pc.sabana * eventoEn(TIPOS.sabana, tUnix),
        llovizna: pc.pantano * eventoEn(TIPOS.pantano, tUnix),
        ventisca: pc.aurora * eventoEn(TIPOS.aurora, tUnix),
    };
    out.fuerza = Math.max(out.tormenta, out.llovizna, out.ventisca);
    out.episodio = out.fuerza <= 0 ? ''
        : (out.tormenta === out.fuerza ? 'tormenta' : out.llovizna === out.fuerza ? 'llovizna' : 'ventisca');
    return out;
}

/** El clima en la direccion unitaria `d` con semilla y config de comarcas dadas. */
function enCon(d, semilla, cfg, tUnix) {
    return _con(pliega(Comarcas.pesosCon(d, semilla, cfg)), tUnix);
}

/**
 * El clima en la direccion `d` del planeta en el instante `ahoraMs`:
 * {tormenta, llovizna, ventisca, fuerza (la mayor), episodio ('' si nada)}.
 * Un planeta sin comarcas no tiene clima.
 */
function en(planeta, d, ahoraMs = Date.now()) {
    return _con(pliega(Comarcas.pesos(planeta, d)), ahoraMs / 1000);
}

/** Fraccion del alcance del radar y del escaner con esa ventisca (0..1). */
function mermaRadar(ventisca) {
    const v = Math.min(Math.max(Number(ventisca) || 0, 0), 1);
    return 1.0 - v * (1.0 - Ajustes.valor('clima_ventisca_radar'));
}

/** Por cuanto se multiplica el gasto de existencias con un temporal de esa fuerza. */
function multConsumo(fuerza) {
    const f = Math.min(Math.max(Number(fuerza) || 0, 0), 1);
    return 1.0 + f * (Ajustes.valor('clima_temporal_consumo') - 1.0);
}

/** Si el tipo tiene episodio en la ventana; su fuerza maxima (0 si no). */
function fuerzaVentana(tipo, ventana) {
    const h = sorteo(TIPOS[tipo], ventana);
    return h > prob() ? 0 : 0.6 + 0.4 * (h / prob());
}

/**
 * Los episodios que han ACABADO entre `desdeMs` (excluido) y `hastaMs`
 * (incluido): [{tipo, episodio, ventana, fuerza, finMs}]. Acaba al cerrarse
 * su ventana (ahi la forma vuelve a cero).
 */
function acabados(desdeMs, hastaMs, tipos = Object.keys(TIPOS)) {
    const v = ventanaS() * 1000;
    const out = [];
    if (!(hastaMs > desdeMs)) return out;
    // Nunca mas de un dia de ventanas atras (un reinicio largo no las recupera todas).
    const desde = Math.max(desdeMs, hastaMs - 86400000);
    for (let fin = Math.floor(desde / v) * v + v; fin <= hastaMs; fin += v) {
        if (fin <= desde) continue;
        const ventana = Math.round(fin / v) - 1;
        for (const tipo of tipos) {
            const f = fuerzaVentana(tipo, ventana);
            if (f > 0) out.push({ tipo, episodio: EPISODIO[tipo], ventana, fuerza: f, finMs: fin });
        }
    }
    return out;
}

/**
 * Los episodios en curso o que empiezan antes de `horizonteMs`, por tipo:
 * [{tipo, episodio, ventana, desdeMs, hastaMs, enCurso, fuerza}].
 */
function proximos(ahoraMs, horizonteMs) {
    const v = ventanaS() * 1000;
    const out = [];
    const v0 = Math.floor(ahoraMs / v);
    for (let w = v0; w * v < ahoraMs + horizonteMs; w++) {
        for (const tipo of Object.keys(TIPOS)) {
            const f = fuerzaVentana(tipo, w);
            if (f <= 0) continue;
            if (out.some((x) => x.tipo === tipo)) continue;     // el primero de cada tipo
            out.push({ tipo, episodio: EPISODIO[tipo], ventana: w, desdeMs: w * v, hastaMs: (w + 1) * v,
                enCurso: w === v0, fuerza: f });
        }
    }
    return out;
}

function _dir(o) {
    return [Number(o.nx) || 0, Number(o.ny) || 0, Number(o.nz) || 0];
}

/** Los pueblos del planeta que caen en una comarca de ese tipo de clima. */
function pueblosEn(planeta, tipo) {
    return (planeta.puestos || []).filter((p) => pliega(Comarcas.pesos(planeta, _dir(p)))[tipo] > DENTRO);
}

/**
 * Donde colgar un incidente tras un episodio de ese tipo: un pueblo de la
 * comarca si lo hay (y su nombre), o el centro de una region de ese tipo.
 * {d, pueblo} o null si el planeta no tiene esa comarca.
 */
function sitio(planeta, tipo, azar = Math.random) {
    // Los flotantes del mar no sirven: el incidente va en tierra.
    const pueblos = pueblosEn(planeta, tipo).filter((p) => !Mar.esMar(planeta, _dir(p)));
    if (pueblos.length) {
        const p = pueblos[Math.floor(azar() * pueblos.length)];
        return { d: _dir(p), pueblo: p.name || p.nombre || '' };
    }
    const reg = Comarcas.regiones(planeta);
    if (!reg) return null;
    const cands = [];
    for (let i = 0; i < reg.cen.length; i++) {
        const t = reg.tip[i];
        if (t < 0) continue;
        const k = Comarcas.CLAVES[t];
        if ((TIPOS[k] !== undefined ? k : COMO[k]) !== tipo) continue;
        if (Math.abs(reg.cen[i][1]) > 0.85) continue;      // los polos helados no son tierra de salvamento
        if (pliega(Comarcas.pesos(planeta, reg.cen[i]))[tipo] > DENTRO) cands.push(reg.cen[i]);
    }
    if (!cands.length) return null;
    return { d: cands[Math.floor(azar() * cands.length)], pueblo: '' };
}

/**
 * El parte para la radio: los episodios que vienen (o siguen) en las
 * comarcas con pueblos. `planetas`: entidades con puestos. Devuelve
 * [{episodio, nombre, planeta, pueblos: [nombres], enMin, enCurso}],
 * uno por tipo y planeta.
 */
function pronostico(planetas, ahoraMs, horizonteMs = 30 * 60000) {
    const out = [];
    const vienen = proximos(ahoraMs, horizonteMs);
    if (!vienen.length) return out;
    for (const pl of planetas) {
        if (!pl || pl.gaseoso || !Comarcas.pesos(pl, [0, 1, 0])) continue;
        const nombrePl = String(pl.name || '').replace(/\s*\([^)]*\)\s*$/, '').replace(/^[^\p{L}\p{N}]+/u, '').trim();
        for (const x of vienen) {
            const pueblos = pueblosEn(pl, x.tipo).map((p) => String(p.name || p.nombre || '').replace(/^[^\p{L}\p{N}]+/u, '').trim()).filter(Boolean);
            if (!pueblos.length) continue;
            out.push({ episodio: x.episodio, nombre: NOMBRE[x.episodio], planeta: nombrePl || 'el planeta', pueblos,
                enMin: Math.max(0, Math.round((x.desdeMs - ahoraMs) / 60000)), enCurso: x.enCurso,
                quedaMin: Math.max(0, Math.round((x.hastaMs - ahoraMs) / 60000)) });
        }
    }
    return out;
}

// Lo que se dice delante de la noticia de salvamento (salvamento.js le
// antepone `motivo` al texto, detras del icono).
const MOTIVOS = {
    tormenta: {
        zulo: ['La tormenta de polvo ha barrido la arena y ha dejado algo al descubierto.',
            'Al amainar la tormenta de polvo ha asomado lo que alguien enterró con prisa.',
            'El viento de la tormenta de polvo se ha llevado medio metro de suelo. Debajo había algo.'],
        restos: ['La tormenta de polvo ha sorprendido a una nave que volaba demasiado bajo.',
            'Una nave intentó cruzar la tormenta de polvo en vez de rodearla.',
            'Tras la tormenta de polvo falta una nave en las pantallas de tráfico.'],
    },
    ventisca: {
        zulo: ['La ventisca se ha llevado la nieve que tapaba un escondite.',
            'Al pasar la ventisca, el hielo ha dejado ver algo que no es hielo.'],
        restos: ['Una nave se perdió en la ventisca y la encontró el suelo.',
            'La ventisca ha dejado una nave donde no debía.'],
    },
};
// Los episodios que dejan algo al acabar (la llovizna no).
const DEJAN = ['sabana', 'aurora'];

/**
 * Lo que dejan las tormentas y ventiscas que han acabado entre `desdeMs` y
 * `hastaMs`: en cada planeta con esa comarca, con probabilidad
 * clima_salv_prob, unos restos o un zulo colgados de un pueblo de la
 * comarca (o del centro de una region suya). Van marcados con `campana`
 * (clima_<tipo>_<ventana>): no cuentan para el tope normal de salvamento,
 * pero hay como mucho clima_salv_max a la vez por planeta. Devuelve los
 * incidentes ya metidos (Salvamento.pon).
 */
function siembraTras(planetas, desdeMs, hastaMs, azar = Math.random) {
    const Salvamento = require('./salvamento');
    const out = [];
    const eps = acabados(desdeMs, hastaMs, DEJAN);
    if (!eps.length) return out;
    for (const ep of eps) {
        for (const pl of planetas) {
            if (!pl || pl.gaseoso || !(pl.cities || []).length) continue;
            const campana = `clima_${ep.tipo}_${ep.ventana}`;
            const mios = Salvamento.deLPlaneta(pl.id).filter((x) => String(x.campana || '').startsWith('clima_'));
            if (mios.length >= Ajustes.valor('clima_salv_max')) continue;
            if (mios.some((x) => x.campana === campana)) continue;
            if (!Comarcas.pesos(pl, [0, 1, 0])) continue;
            if (azar() >= Ajustes.valor('clima_salv_prob')) continue;
            const s = sitio(pl, ep.tipo, azar);
            if (!s) continue;
            const tipo = azar() < 0.5 ? 'zulo' : 'restos';
            const lista = MOTIVOS[ep.episodio][tipo];
            const motivo = lista[Math.floor(azar() * lista.length)];
            const inc = Salvamento.nace(pl, tipo, hastaMs, azar,
                { cerca: { nx: s.d[0], ny: s.d[1], nz: s.d[2] }, motivo, campana });
            if (!inc) continue;
            inc.clima = ep.episodio;
            out.push(Salvamento.pon(inc));
        }
    }
    return out;
}

module.exports = {
    MOTIVOS, DEJAN, siembraTras,
    CLIMA_VENTANA, CLIMA_PROB, TIPOS, EPISODIO, NOMBRE, COMO, VENTISCA_RADAR, TEMPORAL_CONSUMO, DENTRO,
    sorteo, eventoEn, pliega, en, enCon, mermaRadar, multConsumo, fuerzaVentana, acabados, proximos,
    pueblosEn, sitio, pronostico,
};
