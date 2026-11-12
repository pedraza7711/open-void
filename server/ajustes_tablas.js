/**
 * TABLAS DEL JUEGO EDITABLES DESDE EL MANDO
 *
 * Lo que no es un numero suelto sino una tabla -las fichas de las naves, las armas, los precios
 * de cada mineral, los modulos del astillero...- se edita en el mando de eventos (pestaña
 * "Ajustes del juego", apartado Tablas). Aqui:
 *
 *  - TABLAS dice que tablas hay, de que modulo salen y que significa cada campo;
 *  - lo que el admin cambia se guarda en `data/tablas.json`, por tabla y ruta:
 *        { "naves": { "crucero/stats/maxHull": 200 } }
 *  - `aplica()` mete esos valores DENTRO de la tabla de verdad (el mismo objeto que usa todo el
 *    codigo), asi que el cambio vale en el acto sin tocar a quien la lee. Antes devuelve cada
 *    celda a su valor de fabrica, que se copia la primera vez: quitar un cambio lo deshace.
 *
 * Solo se tocan numeros que ya existen en la tabla: no se añaden filas ni campos.
 *
 * AÑADIR UNA TABLA: una entrada en TABLAS. `campos` traduce los nombres de campo (la ultima parte
 * de la ruta, o la ruta entera) a algo legible; lo que no este se enseña con su nombre de codigo.
 */
const fs = require('fs');
const path = require('path');
const { DATA } = require('./rutas.js');

const ARCHIVO = path.join(DATA, 'tablas.json');

const CAMPOS_NAVE = {
    precio: ['Precio', 'cr'], 'stats/cargoCapacity': ['Bodega', 'm³'], 'stats/maxArmor': ['Blindaje', ''],
    'stats/maxShield': ['Escudo', ''], 'stats/maxHull': ['Casco', ''],
    'vuelo/acel/adelante': ['Empuje adelante', 'm/s²'], 'vuelo/acel/atras': ['Empuje atrás', 'm/s²'],
    'vuelo/acel/lateral': ['Empuje lateral', 'm/s²'], 'vuelo/acel/arriba': ['Empuje arriba', 'm/s²'],
    'vuelo/acel/abajo': ['Empuje abajo', 'm/s²'],
    'vuelo/giro/cabeceo': ['Giro: cabeceo', '°/s'], 'vuelo/giro/guinada': ['Giro: guiñada', '°/s'], 'vuelo/giro/alabeo': ['Giro: alabeo', '°/s'],
    'vuelo/acelGiro/cabeceo': ['Arranque del cabeceo', '°/s²'], 'vuelo/acelGiro/guinada': ['Arranque de la guiñada', '°/s²'],
    'vuelo/acelGiro/alabeo': ['Arranque del alabeo', '°/s²'],
    'vuelo/vmax/precision': ['Velocidad modo precisión', 'm/s'], 'vuelo/vmax/scm': ['Velocidad modo combate', 'm/s'],
    'vuelo/vmax/nav': ['Velocidad modo viaje', 'm/s'], 'vuelo/boost': ['Postcombustión', '×'], 'vuelo/boostDuracion': ['Duración de la postcombustión', 's'],
};

const TABLAS = [
    // ------------------------------------------------------------ naves
    {
        id: 'perfil_vuelo', area: 'Naves', nombre: 'Vuelo de la Laborer (perfil base)', modulo: './ifcs.js', exporta: 'PERFIL_BASE', unaFila: 'Laborer',
        explica: 'Cómo vuela la nave de todos (y la base de las demás: cada clase de nave pisa los campos que cambia). '
            + 'Empuje de los propulsores, giro y velocidad de cada modo. Los pilotos conectados reciben el perfil nuevo al momento.',
        campos: {
            'acel/adelante': ['Empuje adelante', 'm/s²'], 'acel/atras': ['Empuje atrás', 'm/s²'], 'acel/lateral': ['Empuje lateral', 'm/s²'],
            'acel/arriba': ['Empuje arriba', 'm/s²'], 'acel/abajo': ['Empuje abajo', 'm/s²'],
            'giro/cabeceo': ['Giro: cabeceo', '°/s'], 'giro/guinada': ['Giro: guiñada', '°/s'], 'giro/alabeo': ['Giro: alabeo', '°/s'],
            'acelGiro/cabeceo': ['Arranque del cabeceo', '°/s²'], 'acelGiro/guinada': ['Arranque de la guiñada', '°/s²'], 'acelGiro/alabeo': ['Arranque del alabeo', '°/s²'],
            'vmax/precision': ['Velocidad modo precisión', 'm/s'], 'vmax/scm': ['Velocidad modo combate', 'm/s'], 'vmax/nav': ['Velocidad modo viaje', 'm/s'],
            boost: ['Postcombustión', '×'], boostDuracion: ['Duración de la postcombustión', 's'], boostRecarga: ['Recarga de la postcombustión', 's'],
            'gsafe/adelante': ['G-safe adelante', 'g'], 'gsafe/atras': ['G-safe atrás', 'g'], 'gsafe/lateral': ['G-safe lateral', 'g'],
            'gsafe/arriba': ['G-safe arriba', 'g'], 'gsafe/abajo': ['G-safe abajo', 'g'],
            pesoCarga: ['Lo que pesa la bodega llena', ''],
            // El casco en el aire (20/10/2026, ver PERFIL_BASE.aero en ifcs.js).
            'aero/vSust': ['Aire: velocidad a la que el casco sostiene 1 g', 'm/s'],
            'aero/alfaRef': ['Aire: ángulo de ataque para ese 1 g', '°'],
            'aero/alfaPerdida': ['Aire: ángulo de pérdida', '°'], 'aero/anchoPerdida': ['Aire: lo brusca que es la pérdida (más = más suave)', '°'],
            'aero/plana': ['Aire: sustentación que queda en pérdida', '×'],
            'aero/cd0': ['Aire: resistencia del casco', ''], 'aero/cdi': ['Aire: resistencia al sustentar', ''],
            'aero/cdCanto': ['Aire: resistencia volando de lado o de panza', ''], 'aero/kLado': ['Aire: fuerza lateral al derrapar', ''],
            'aero/kCabeceo': ['Aire: veleta en cabeceo', '°/s² por °'], 'aero/kGuinada': ['Aire: veleta en guiñada', '°/s² por °'],
            'aero/kDiedro': ['Aire: diedro (derrapar levanta el ala de ese lado; nivela sola)', '°/s² por °'],
            'aero/amortCabeceo': ['Aire: amortiguación del cabeceo', '1/s'], 'aero/amortGuinada': ['Aire: amortiguación de la guiñada', '1/s'],
            'aero/amortAlabeo': ['Aire: amortiguación del alabeo', '1/s'], 'aero/caidaAla': ['Aire: el ala cae en pérdida', '°/s²'],
            'aero/envergadura': ['Aire: envergadura (el efecto suelo llega a la mitad)', 'm'],
        },
    },
    {
        id: 'naves', area: 'Naves', nombre: 'Clases de nave', modulo: './naves.js', exporta: 'NAVES', nombreFila: 'nombre',
        explica: 'Precio, bodega, defensas y vuelo de cada clase de nave (las que no dicen un campo usan el de la Laborer). '
            + 'Las defensas y la bodega se aplican a cada nave cuando se recalcula (al entrar, comprar o cambiar módulos).',
        campos: CAMPOS_NAVE,
    },
    {
        id: 'modulos', area: 'Naves', nombre: 'Módulos del astillero', modulo: './modulos.js', exporta: 'MODULOS', nombreFila: 'label',
        explica: 'Cada módulo mejora un valor de la nave: parte de "base" y cada nivel suma "paso". "Coste nivel N" es lo que cuesta cada mejora.',
        campos: { base: ['Valor sin mejorar', ''], paso: ['Cuánto suma cada nivel', ''], 'costes/0': ['Coste nivel 1', 'cr'], 'costes/1': ['Coste nivel 2', 'cr'], 'costes/2': ['Coste nivel 3', 'cr'] },
    },
    // ------------------------------------------------------------ armas
    {
        id: 'canon', area: 'Armas', nombre: 'Cañón láser del jugador', modulo: './disparos.js', exporta: 'CANON', unaFila: 'Cañón',
        explica: 'El arma de la nave del jugador.',
        campos: {
            velocidad: ['Velocidad del proyectil', 'm/s'], vida: ['Vida del proyectil (alcance)', 's'], danio: ['Daño por proyectil', ''],
            cadencia: ['Segundos entre disparos', 's'], capCoste: ['Condensador por disparo', ''], desvioMax: ['Desvío máximo del morro', '°'],
            retrocesoMax: ['Compensación de retardo máxima', 'ms'],
        },
    },
    {
        id: 'canon_npc', area: 'Armas', nombre: 'Cañón de los piratas', modulo: './disparos.js', exporta: 'CANON_NPC', unaFila: 'Cañón NPC',
        explica: 'El cañón de los NPC: más lento (se ve venir) y más flojo. El daño y la cadencia de cada tipo de NPC están en "Cazas NPC".',
        campos: 'canon',
    },
    {
        id: 'misil', area: 'Armas', nombre: 'Misiles del jugador', modulo: './misiles.js', exporta: 'MISIL', unaFila: 'Misil',
        explica: 'Los misiles guiados de la nave del jugador.',
        campos: {
            alcance: ['Alcance para lanzar', 'm'], danio: ['Daño', ''], cadencia: ['Segundos entre lanzamientos', 's'], cargador: ['Misiles que lleva', ''],
            recarga: ['Segundos en fabricar uno', 's'], velSalida: ['Velocidad de salida', 'm/s'], velMax: ['Velocidad de crucero', 'm/s'],
            acel: ['Aceleración', 'm/s²'], giroInicial: ['Giro al salir', 'rad/s'], giroMax: ['Giro máximo', 'rad/s'], tiempoGiro: ['Tiempo hasta el giro máximo', 's'],
            radioImpacto: ['Radio de la espoleta', 'm'], vida: ['Combustible', 's'],
        },
    },
    { id: 'misil_npc', area: 'Armas', nombre: 'Misiles de los piratas', modulo: './misiles.js', exporta: 'MISIL_NPC', unaFila: 'Misil NPC', explica: 'Los misiles que lanzan los cruceros piratas.', campos: 'misil' },
    { id: 'misil_sam', area: 'Armas', nombre: 'Misiles antiaéreos de las bases', modulo: './antiaereo.js', exporta: 'MISIL_SAM', unaFila: 'Misil SAM', explica: 'Los que disparan las bases del desierto.', campos: 'misil' },
    {
        id: 'armas_mano', area: 'Armas', nombre: 'Armas de mano', modulo: './armas_mano.js', exporta: 'ARMAS',
        explica: 'Las armas a pie (las del jugador y las de los enemigos de estaciones y bases).',
        campos: {
            dano: ['Daño por impacto', ''], cadencia: ['Segundos entre disparos', 's'], cargador: ['Células del cargador', ''], alcance: ['Alcance', 'm'],
            dispersion: ['Dispersión apuntando', 'rad'], dispersionCadera: ['Dispersión desde la cadera', 'rad'], recarga: ['Tiempo de recarga', 's'],
        },
    },
    {
        id: 'cazas_npc', area: 'Armas', nombre: 'Cazas NPC', modulo: './npc_ai.js', exporta: 'TIPOS_CAZA',
        explica: 'Cómo vuelan y disparan los NPC que te persiguen.',
        campos: {
            vmax: ['Velocidad máxima', 'm/s'], giro: ['Giro máximo del morro', 'rad/s'], acelGiro: ['Aceleración de giro', 'rad/s²'],
            lat: ['Propulsores laterales (corrigen la deriva)', 'm/s²'], gmax: ['Aceleración lateral que aguanta el piloto', 'm/s²'],
            acel: ['Aceleración', 'm/s²'], alcance: ['Alcance de tiro', 'm'],
            rafaga: ['Disparos por ráfaga', ''], entre: ['Segundos entre disparos de la ráfaga', 's'], cadencia: ['Segundos entre ráfagas', 's'],
            danio: ['Daño por disparo', ''], error: ['Error de puntería', '°'], cono: ['Cono de tiro', '°'], orbita: ['Distancia de órbita', 'm'],
        },
    },
    // ------------------------------------------------------------ economia
    {
        id: 'precios_mineral', area: 'Economía', nombre: 'Precio base de cada mineral', modulo: './economy.js', exporta: 'ORE_BASE_PRICE',
        explica: 'Créditos por unidad antes de lo que pague más o menos cada ciudad (su demanda) y de los eventos.',
        campos: { valor: ['Precio por unidad', 'cr'] },
    },
    {
        id: 'ciudades', area: 'Economía', nombre: 'Tipos de ciudad', modulo: './economy.js', exporta: 'CITY_ROLES', nombreFila: 'label',
        explica: 'Lo que paga cada tipo de ciudad por cada mineral (1 = precio base; 1,7 = paga un 70 % más) y lo que cobra por reparar.',
        campos: { default_demand: ['Demanda de lo que no dice', '×'], repair_factor: ['Precio de reparar', '×'], modulo_factor: ['Precio de los módulos', '×'],
            fuel_factor: ['Precio del combustible', '×'], prefijo_demand: ['Demanda', '×'] },
    },
    {
        id: 'objetos', area: 'Economía', nombre: 'Objetos (valor)', modulo: './objetos.js', exporta: 'CATALOGO', nombreFila: 'nombre',
        explica: 'Lo que vale cada objeto de la mochila (lo que se paga al comprarlo o venderlo) y cuántos se apilan en un hueco.',
        campos: { valor: ['Valor', 'cr'], apila: ['Se apilan', ''] },
    },
    {
        id: 'armeria', area: 'Economía', nombre: 'Armería de ciudad', modulo: './armeria.js', exporta: 'OFERTAS', nombreFila: 'nombre',
        explica: 'Lo que cuesta cada arma de mano y cada cargador en la armería del mercado, y cuántas unidades da cada compra. '
            + 'Conviene que el precio quede muy por encima del valor de venta del objeto (tabla Objetos).',
        campos: { precio: ['Precio', 'cr'], n: ['Unidades por compra', ''] },
    },
    {
        id: 'libreas', area: 'Economía', nombre: 'Libreas de la nave (pinturas)', modulo: './pinturas.js', exporta: 'LIBREAS', nombreFila: 'nombre',
        explica: 'Lo que cuesta cada librea en el astillero. Se compra una vez y se puede cambiar gratis entre las tuyas. '
            + 'Los colores no se editan aquí: están en server/pinturas.js.',
        campos: { precio: ['Precio', 'cr'], ignora: ['canales'] },
    },
    {
        id: 'chatarrero', area: 'Economía', nombre: 'Chatarrero de los pueblos', modulo: './chatarrero.js', exporta: 'OFERTAS', nombreFila: 'nombre',
        explica: 'Lo que vende el chatarrero de la tienda de los pueblos del desierto, a qué precio y cuántas unidades da cada compra. '
            + 'Conviene que quede por encima de la armería de las ciudades (está en mitad de la nada) y del valor de venta del objeto.',
        campos: { precio: ['Precio', 'cr'], n: ['Unidades por compra', ''] },
    },
    {
        id: 'productos', area: 'Economía', nombre: 'Productos de las cajas de carga', modulo: './cajas.js', exporta: 'PRODUCTOS', nombreFila: 'nombre',
        explica: 'Lo que vale cada producto que se transporta en cajas, por kilo.',
        campos: { valorKg: ['Valor por kilo', 'cr/kg'], 'temp/0': ['Temperatura mínima', '°C'], 'temp/1': ['Temperatura máxima', '°C'],
            fragilidad: ['Fragilidad', ''], kg: ['Peso fijo', 'kg'] },
    },
    {
        id: 'fragilidad', area: 'Economía', nombre: 'Fragilidad de la carga', modulo: './cajas.js', exporta: 'FRAGILIDAD',
        explica: 'Cuánto daño se lleva cada tipo de carga con los golpes (0 = nada, 1 = todo).',
        campos: { valor: ['Fragilidad', ''] },
    },
    {
        id: 'tarifas', area: 'Economía', nombre: 'Tarifa de cada tipo de carga', modulo: './contratos.js', exporta: 'TARIFA',
        explica: 'Lo que paga un contrato según el tipo de carga (1 = normal).',
        campos: { valor: ['Tarifa', '×'] },
    },
    {
        id: 'tallas_caja', area: 'Economía', nombre: 'Tallas de las cajas', modulo: './cajas.js', exporta: 'TALLAS', nombreFila: 'nombre',
        explica: 'Peso mínimo y máximo de cada talla de caja (las medidas no se tocan: son las del modelo).',
        campos: { 'kg/0': ['Peso mínimo', 'kg'], 'kg/1': ['Peso máximo', 'kg'], ignora: ['medidas'] },
    },
    {
        id: 'niveles_taller', area: 'Economía', nombre: 'Mejoras del taller', modulo: './taller.js', exporta: 'NIVELES_TALLER',
        explica: 'Lo que cuesta cada mejora del taller de casa.',
        campos: { valor: ['Coste', 'cr'] }, nombreFilas: ['Nivel 1', 'Nivel 2', 'Nivel 3'],
    },
    {
        id: 'planos', area: 'Economía', nombre: 'Planos del taller', modulo: './taller.js', exporta: 'PLANOS', nombreFila: 'nombre',
        explica: 'El valor de lo que se fabrica y cuántas unidades de mineral pide cada hueco del plano.',
        campos: { valor: ['Valor', 'cr'], prefijo_ranuras: ['Unidades del hueco', ''], min: ['Cantidad mínima', ''], max: ['Cantidad máxima', ''],
            ignora: ['stats', 'peso'] },
    },
    {
        id: 'rangos_rep', area: 'Economía', nombre: 'Rangos de reputación', modulo: './reputacion.js', exporta: 'RANGOS', nombreFila: 'nombre',
        explica: 'Reputación mínima para cada rango de transportista.',
        campos: { min: ['Reputación mínima', ''] },
    },
    // ------------------------------------------------------------ estaciones abandonadas
    {
        id: 'est_niveles', area: 'Estaciones abandonadas', nombre: 'Enemigos por nivel de estación', modulo: './estacion_ia.js',
        exporta: ['MULT_SALUD', 'PUNTERIA', 'DANO'], porNivel: true,
        explica: 'Para cada nivel de estación (1, 2, 3): cuánta más salud tienen los enemigos, su puntería (0 a 1) y qué parte del daño de su arma hacen.',
        campos: { MULT_SALUD: ['Salud', '×'], PUNTERIA: ['Puntería', ''], DANO: ['Daño', '×'] },
    },
    {
        id: 'est_peligros_niveles', area: 'Estaciones abandonadas', nombre: 'Peligros por nivel de estación', modulo: './estacion_peligros.js',
        exporta: ['DANO_ARCO', 'DPS_RADIACION', 'DANO_MINA', 'SALUD_TORRETA', 'DANO_TORRETA', 'PUNTERIA_TORRETA'], porNivel: true,
        explica: 'Para cada nivel de estación: daño de los arcos eléctricos, de la radiación (por segundo), de las minas, y salud, daño y puntería de las torretas.',
        campos: {
            DANO_ARCO: ['Daño del arco', ''], DPS_RADIACION: ['Radiación', '/s'], DANO_MINA: ['Daño de mina', ''],
            SALUD_TORRETA: ['Salud de torreta', ''], DANO_TORRETA: ['Daño de torreta', ''], PUNTERIA_TORRETA: ['Puntería de torreta', ''],
        },
    },
];

// ------------------------------------------------------------ lectura de las tablas

const _fabrica = {};      // id -> {ruta: valor} de fabrica (la primera vez que se ve)
let _tocados = {};        // lo de data/tablas.json
let _mtime = -1;

function _objetos(t) {
    const m = require(t.modulo);
    const ex = Array.isArray(t.exporta) ? t.exporta : [t.exporta];
    return ex.map((e) => [e, m[e]]);
}

function _campos(t) {
    return typeof t.campos === 'string' ? TABLAS.find((x) => x.id === t.campos).campos : (t.campos || {});
}

/** Las celdas numericas de una tabla: [{fila, nombreFila, ruta, campo, valor}]. `ruta` es la ruta completa. */
function celdas(t) {
    const campos = _campos(t);
    const ignora = campos.ignora || [];
    const out = [];
    const anda = (obj, ruta, fila, nombreFila, sub) => {
        if (typeof obj === 'number') {
            out.push({ fila, nombreFila, ruta: ruta.join('/'), campo: sub.join('/') || 'valor', valor: obj });
            return;
        }
        if (!obj || typeof obj !== 'object') return;
        for (const k of Object.keys(obj)) {
            if (ignora.includes(k)) continue;
            anda(obj[k], ruta.concat(k), fila, nombreFila, sub.concat(k));
        }
    };
    for (const [nombreExport, obj] of _objetos(t)) {
        if (!obj) continue;
        if (t.porNivel) {
            // {1: x, 2: y}: una fila por nivel, una columna por tabla.
            for (const nivel of Object.keys(obj)) {
                if (typeof obj[nivel] === 'number') out.push({ fila: nivel, nombreFila: 'Nivel ' + nivel, ruta: nombreExport + '/' + nivel, campo: nombreExport, valor: obj[nivel] });
            }
        } else if (t.unaFila) {
            anda(obj, [], 'fila', t.unaFila, []);
        } else if (Array.isArray(obj) && obj.every((x) => typeof x === 'number')) {
            obj.forEach((v, i) => out.push({ fila: String(i), nombreFila: (t.nombreFilas || [])[i] || String(i + 1), ruta: String(i), campo: 'valor', valor: v }));
        } else if (Object.values(obj).every((x) => typeof x === 'number')) {
            for (const k of Object.keys(obj)) out.push({ fila: k, nombreFila: k, ruta: k, campo: 'valor', valor: obj[k] });
        } else {
            for (const k of Object.keys(obj)) {
                const fila = obj[k];
                const nombreFila = (t.nombreFila && fila && fila[t.nombreFila]) || k;
                anda(fila, [k], k, nombreFila, []);
            }
        }
    }
    // La copia de fabrica se hace la primera vez, antes de aplicar nada.
    if (!_fabrica[t.id]) {
        _fabrica[t.id] = {};
        for (const c of out) _fabrica[t.id][c.ruta] = c.valor;
    }
    for (const c of out) c.fabrica = _fabrica[t.id][c.ruta];
    return out;
}

/** El nombre legible de un campo y su unidad. */
function nombreCampo(t, campo) {
    const campos = _campos(t);
    if (campos[campo]) return { nombre: campos[campo][0], unidad: campos[campo][1] };
    // `prefijo_X`: todos los campos que empiezan por X (p. ej. demand/Feldespato).
    const partes = campo.split('/');
    if (campos['prefijo_' + partes[0]]) {
        const resto = partes.slice(1).filter((p) => !/^\d+$/.test(p) && p !== 'n').join(' ');
        return { nombre: campos['prefijo_' + partes[0]][0] + (resto ? ': ' + resto : (partes[1] ? ' ' + (Number(partes[1]) + 1) : '')), unidad: campos['prefijo_' + partes[0]][1] };
    }
    return { nombre: campo, unidad: '' };
}

function _set(t, ruta, valor) {
    const partes = ruta.split('/');
    let obj;
    if (Array.isArray(t.exporta)) {
        obj = require(t.modulo)[partes.shift()];
    } else {
        obj = require(t.modulo)[t.exporta];
    }
    for (let i = 0; i < partes.length - 1; i++) {
        if (!obj || typeof obj !== 'object') return false;
        obj = obj[partes[i]];
    }
    const k = partes[partes.length - 1];
    if (!obj || typeof obj[k] !== 'number') return false;
    obj[k] = valor;
    return true;
}

function _lee() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        return d && typeof d === 'object' ? d : {};
    } catch (e) {
        if (e.code !== 'ENOENT') console.log('[TABLAS] tablas.json no se entiende: ' + e.message);
        return {};
    }
}

/** Devuelve cada tabla a fabrica y le pone lo de data/tablas.json. */
function aplica() {
    _tocados = _lee();
    let n = 0;
    for (const t of TABLAS) {
        const cs = celdas(t);   // asegura la copia de fabrica
        const cambios = _tocados[t.id] || {};
        for (const c of cs) {
            const v = Object.prototype.hasOwnProperty.call(cambios, c.ruta) && isFinite(Number(cambios[c.ruta]))
                ? Number(cambios[c.ruta]) : c.fabrica;
            if (v !== c.valor) { _set(t, c.ruta, v); n++; }
        }
    }
    return n;
}

/** Lo que enseña el mando: las tablas con sus celdas, nombres y lo cambiado. */
function paraMando() {
    const tocados = _lee();
    return TABLAS.map((t) => {
        const cs = celdas(t);
        const cambios = tocados[t.id] || {};
        const columnas = [];
        for (const c of cs) if (!columnas.includes(c.campo)) columnas.push(c.campo);
        const filas = [];
        for (const c of cs) {
            let f = filas.find((x) => x.fila === c.fila);
            if (!f) { f = { fila: c.fila, nombre: c.nombreFila, celdas: {} }; filas.push(f); }
            const editado = Object.prototype.hasOwnProperty.call(cambios, c.ruta);
            f.celdas[c.campo] = { ruta: c.ruta, valor: editado ? Number(cambios[c.ruta]) : c.fabrica, fabrica: c.fabrica, editado };
        }
        return {
            id: t.id, area: t.area, nombre: t.nombre, explica: t.explica,
            columnas: columnas.map((c) => Object.assign({ campo: c }, nombreCampo(t, c))),
            filas,
            cambiados: Object.keys(cambios).length,
        };
    });
}

/** Cambia (o devuelve a fabrica, con valor undefined) una celda. Lo usa el mando. */
function guarda(idTabla, ruta, valor) {
    const t = TABLAS.find((x) => x.id === idTabla);
    if (!t) return { ok: false, razon: 'Esa tabla no existe.' };
    const c = celdas(t).find((x) => x.ruta === ruta);
    if (!c) return { ok: false, razon: 'Esa celda no existe.' };
    const todo = _lee();
    todo[idTabla] = todo[idTabla] || {};
    if (valor === undefined || valor === null || valor === '') {
        delete todo[idTabla][ruta];
    } else {
        const n = Number(valor);
        if (!isFinite(n)) return { ok: false, razon: 'No es un número.' };
        todo[idTabla][ruta] = n;
    }
    if (!Object.keys(todo[idTabla]).length) delete todo[idTabla];
    fs.mkdirSync(path.dirname(ARCHIVO), { recursive: true });
    fs.writeFileSync(ARCHIVO + '.tmp', JSON.stringify(todo, null, 2) + '\n');
    fs.renameSync(ARCHIVO + '.tmp', ARCHIVO);
    return { ok: true };
}

/** Aplica al arrancar y vigila el archivo: al cambiar, aplica y llama a `alCambiar()`. */
function vigila(alCambiar, cadaMs) {
    try { _mtime = fs.statSync(ARCHIVO).mtimeMs; } catch (e) { _mtime = 0; }
    const n = aplica();
    if (n) console.log('[TABLAS] ' + n + ' valores cambiados desde el mando.');
    const t = setInterval(() => {
        let m = 0;
        try { m = fs.statSync(ARCHIVO).mtimeMs; } catch (e) { m = 0; }
        if (m === _mtime) return;
        _mtime = m;
        const k = aplica();
        console.log('[TABLAS] Tablas cambiadas desde el mando (' + k + ' valores).');
        if (alCambiar) alCambiar();
    }, cadaMs || 2000);
    if (t.unref) t.unref();
    return t;
}

module.exports = { TABLAS, ARCHIVO, celdas, aplica, paraMando, guarda, vigila };
