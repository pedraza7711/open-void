/**
 * ============================================================
 *  AYUDAS PARA NUEVOS JUGADORES
 *
 *  Todo lo que acompaña a un piloto que acaba de llegar, en un solo sitio:
 *
 *  1. EL PRIMER DIA. Una guia de siete pasos (sentarse, despegar, escanear,
 *     minar, refinar, vender, casa) que el cliente enseña en un recuadro y
 *     la IA de a bordo va contando con su voz. Cada paso se da por hecho en
 *     cuanto pasa, en el orden que sea; al acabarlos todos, un premio.
 *  2. AVISOS DE LA PRIMERA VEZ. La primera vez que algo pasa (bodega llena,
 *     condensador a cero, primera atmosfera, el mar, un plano en la
 *     mochila...) se explica que hacer. Una sola vez por cuenta.
 *  3. HITOS. Una lista de primeras veces (primera venta, primera casa,
 *     primer salto galactico...) con un premio en creditos cada una. Le dice
 *     al jugador que mas se puede hacer, sin obligarle a nada.
 *  4. PROTECCION DEL NOVATO. Las primeras horas de juego, morir no pierde
 *     la carga propia, y en los sistemas de alta seguridad los piratas no le
 *     atacan.
 *  5. LA MARCA DE NOVATO (🌱 en el chat) y las GRACIAS: un novato puede
 *     agradecer la ayuda a un veterano (/gracias Nombre), que cobra un poco
 *     y gana el distintivo de guia (🧭).
 *  6. BUSCAR UN MATERIAL. El sitio mas cercano donde sale una materia
 *     prima (wiki de la ayuda, «Buscar el más cercano»): un asteroide, un
 *     yacimiento, un banco de peces o un gigante gaseoso.
 *
 *  Todo vive en `ship.novato` (en la ficha, persistence.js):
 *    { v, desde, minutos, veterano, guia, pasos:{id:t}, hitos:{id:t},
 *      avisos:{id:t}, gracias:[nombres], ayudas, protegidoFin }
 *
 *  Un piloto que ya existia antes de esto entra como VETERANO: sin guia,
 *  sin avisos y sin proteccion, pero con los hitos para ganar.
 *
 *  Lo que pasa en el juego llega por dos caminos: los momentos de la IA de
 *  a bordo (IANave.evento ya se llama en casi todos: venta, entrega,
 *  recompensa...; `momento`) y llamadas directas (`hito`) donde la IA no
 *  habla (el primer mineral, la primera casa, el taller...).
 *
 *  ENCENDIDO Y APAGADO. En el servidor de verdad, siempre. En los bancos de
 *  prueba (los que ponen NAVES_DATA o PORT: datos temporales o un puerto
 *  propio; iniciar_servidor.bat no pone ninguno) va APAGADO: sus
 *  pilotos son cuentas nuevas y cuentan creditos exactos o esperan que los
 *  piratas les disparen. NAVES_NOVATO=1 lo enciende (y =0 lo apaga) a mano.
 *  Apagado, todo piloto es veterano y los hitos no pagan; buscar un
 *  material sigue funcionando.
 *
 *  Logica sobre la nave y los datos que se le pasan: el banco
 *  (server/tests/novato.js) lo prueba sin levantar el juego.
 * ============================================================
 */
const Ajustes = require('./ajustes');

// ------------------------------------------------------------ la guia

// `cliente`: solo lo sabe el cliente (sentarse, el escaner) y lo dice el.
// `texto`: lo que se enseña en el recuadro, con {T} para las teclas.
const PASOS = [
    { id: 'mandos', titulo: 'Siéntate a los mandos', cliente: true,
        texto: 'Acércate al asiento del piloto y pulsa {E}. Con el ratón capturado ({Tab}) mueves la mirada.' },
    { id: 'primer_vuelo', titulo: 'Echa a volar',
        texto: 'Acelera con {W}: {A}/{D} alabean, el ratón apunta el morro y {Mayús} es la postcombustión. Si la nave está posada y apagada, enciende MOTORES en la pantalla ESTADO / CONTROLES, espera unos 10 s y despega con {L}.' },
    { id: 'escaner', titulo: 'Escanea el sistema', cliente: true,
        texto: 'Pulsa {R}: el escáner de largo alcance enseña todo lo que hay en el sistema. Sobre un planeta, además, te dice hacia dónde queda el yacimiento más cercano.' },
    { id: 'primer_mineral', titulo: 'Mina algo',
        texto: 'Lo más fácil: baja a un planeta y pósate ({L}) en una montaña, un desierto, junto a la lava o en un polo; fija el planeta en CONTACTOS y pulsa {F1}. Si en el sistema hay asteroides, también vale fijar uno con un clic y pulsar {F1}.' },
    { id: 'primera_caja', titulo: 'Refina una caja',
        texto: 'Con 5 unidades de mineral: levántate ({H}), baja a la bodega y pulsa {E} en la palanca de la refinería. Las cajas valen más que el mineral suelto.' },
    { id: 'primera_venta', titulo: 'Vende en una ciudad',
        texto: 'Baja a un planeta, pide pista a la torre ({Ctrl+T}) y pósate en la plataforma: el mercado tiene «Vender todo» y «Vender cajas». Cada mineral se paga mejor en una ciudad (mira el mercado).' },
    { id: 'primera_casa', titulo: 'Reclama tu casa',
        texto: 'Posa la nave en un sitio que te guste, levántate ({H}), sal por la rampa con {E} y pulsa {V}: reclama la parcela (cuesta 1.200 cr; si no te llega, haz otro viaje de mineral). En casa tendrás almacén ({K}) y taller ({N}) para fabricar.' },
];
const IDS_PASOS = PASOS.map((p) => p.id);

// ------------------------------------------------------------ los hitos

// [id, nombre, como se consigue, premio en creditos]
const HITOS = [
    ['primer_vuelo', 'Primer vuelo', 'Despega con tu nave.', 100],
    ['primer_mineral', 'Primer mineral', 'Mina un asteroide o un yacimiento.', 150],
    ['primera_caja', 'Primera caja refinada', 'Refina mineral en la bodega de tu nave.', 150],
    ['primera_venta', 'Primera venta', 'Vende algo en el mercado de una ciudad.', 150],
    ['primera_casa', 'Casa propia', 'Reclama una parcela con [V].', 500],
    ['primer_componente', 'Primer componente', 'Fabrica un componente en el taller de casa [N].', 200],
    ['primera_pieza', 'Primera pieza de nave', 'Fabrica una pieza (láser, motor, escudo...).', 400],
    ['primer_mueble', 'Primer mueble fabricado', 'Fabrica un mueble en el taller.', 300],
    ['primer_plano', 'Primer plano', 'Aprende un plano desde la mochila.', 300],
    ['primer_gremio', 'Encargo del gremio', 'Entrega un encargo del Gremio de Forjadores.', 400],
    ['primer_contrato', 'Primer contrato', 'Entrega un contrato de carga a tiempo.', 300],
    ['primer_pirata', 'Primer pirata', 'Derriba a un pirata y cobra su recompensa.', 300],
    ['primer_mar', 'Del fondo del mar', 'Mina un yacimiento submarino, amarizado.', 300],
    ['primer_pez', 'Primera pesca', 'Pesca un banco con la red de arrastre.', 250],
    ['primer_gas', 'Primer gas', 'Sorbe gas en un gigante gaseoso con el sifón.', 300],
    ['primer_helio', 'Helio-3', 'Baja a por Helio-3, por debajo de 700 m.', 500],
    ['primer_sondeo', 'Prospector', 'Sondea un yacimiento con el speeder.', 200],
    ['primer_rescate', 'Rescatador', 'Cobra un rescate de náufragos.', 300],
    ['primera_estacion', 'Explorador', 'Entra en una estación abandonada.', 300],
    ['primera_base', 'Asalto', 'Ayuda a limpiar una base del desierto.', 600],
    ['primer_salto', 'Primer salto galáctico', 'Fija rumbo en el mapa [F4] y tira de la palanca de salto [K].', 400],
    ['primer_comercio', 'Trato hecho', 'Cierra un intercambio con otro piloto.', 200],
    ['primera_ayuda', 'Echar una mano', 'Que un piloto nuevo te dé las gracias (/gracias).', 300],
];
const HITO = new Map(HITOS.map(([id, nombre, como, premio]) => [id, { id, nombre, como, premio }]));

// ------------------------------------------------------------ los avisos

// [id, titulo, texto]. El de la muerte cambia si esta protegido.
const AVISOS = {
    bodega_llena: ['Bodega llena',
        'Ya no cabe más. Refina cajas en la bodega (valen más) o véndelo en una ciudad: la Refinería paga ×1,7 el Feldespato y el Corindón; el Astillero, el Piroxeno. Ampliar la bodega se hace en el TALLER del Astillero o del Puerto.'],
    condensador: ['Condensador vacío',
        'El láser gasta el condensador y se ha parado. Espera unos segundos a que se recargue (la barra de abajo) y vuelve a pulsar {F1}.'],
    combustible_bajo: ['Poco combustible',
        'Solo lo gastan la postcombustión y el salto galáctico. Amariza en el mar ({L} sobre el agua) y se rellena gratis, o reposta en el mercado de una ciudad.'],
    seguridad_baja: ['Sistema peligroso',
        'La seguridad aquí es menor de 0,5: los piratas atacan a todo el mundo. Ojo: tu protección de piloto nuevo solo vale en sistemas de seguridad 0,9 o más. Lleva el escudo y el blindaje mejorados, y no cargues lo que no puedas perder.'],
    atmosfera: ['Dentro de la atmósfera',
        'Con {J} nivelas la nave y con {L} te posas donde quieras. Para entrar en una ciudad pide pista a la torre ({Ctrl+T}): te asigna plataforma y te enseña el pasillo de luces.'],
    mar: ['Mar debajo',
        'Pósate en el agua ({L}): la nave flota y rellena el combustible gratis. En el fondo hay Salmuera, Cristal Abisal y Clatrato: búscalos con {R} y mina amarizado encima. Con la Red de arrastre, además, se pesca.'],
    gaseoso: ['Gigante gaseoso',
        'No tiene suelo, pero sí gas. Con el Sifón de gas (se compra en la refinería de gas) sacas Hidrógeno y, por debajo de 700 m, Helio-3. Desde 450 m la presión daña el casco.'],
    a_pie: ['A pie en un planeta',
        'Con {V} reclamas una casa aquí mismo; con {J}, al pie de la rampa, sacas el speeder. {E} o {H} junto a la nave para volver a subir. {L} enciende la linterna.'],
    plano: ['Un plano en la mochila',
        'Abre la mochila ({I}, en cualquier sitio), clic derecho sobre el plano y «Aprender»: se aprende para siempre. Luego se fabrica en el taller de tu casa ({N}).'],
    criminal: ['Eres criminal aquí',
        'Has atacado a quien no debías. Durante un rato la guardia de este sistema te disparará. Aléjate o espera a que pase.'],
    casco: ['Casco tocado',
        'Repara en el mercado de cualquier ciudad (botón Reparar). El escudo se recarga solo; el blindaje y el casco no.'],
    muerte: ['Te han derribado', ''],
    proteccion_fin: ['Se acabó la protección de novato',
        'Ya llevas unas horas: desde ahora, si te derriban, tu carga queda en un contenedor con clave (búscalo en [F7]) y los piratas te atacan en todas partes. Buen viaje, piloto.'],
};

// Los que tienen su frase en la IA (ia_nave/frases.js, aviso_<id>).
const AVISOS_CON_VOZ = ['atmosfera', 'mar', 'gaseoso', 'a_pie', 'plano', 'proteccion_fin'];

// Momentos de la IA de a bordo que son un hito o un aviso.
const MOMENTO_HITO = {
    entrega: 'primer_contrato', recompensa: 'primer_pirata', rescate_pagado: 'primer_rescate',
    base_limpia: 'primera_base', yacimiento_marino: 'primer_mar', gas_recoge: 'primer_gas',
    gas_helio: 'primer_helio', despegue: 'primer_vuelo', refino_bandeja: 'primera_caja',
};
const MOMENTO_AVISO = {
    bodega_llena: 'bodega_llena', condensador: 'condensador', combustible_bajo: 'combustible_bajo',
    seguridad_baja: 'seguridad_baja', criminal: 'criminal', casco: 'casco', casco_critico: 'casco', muerte: 'muerte',
};

// Las materias primas que se pueden buscar, y donde.
const MINERALES_ROCA = ['Feldespato', 'Corindón', 'Piroxeno', 'Agua Pesada'];
const MINERALES_MAR = ['Salmuera', 'Cristal Abisal', 'Clatrato de Gas'];
const PECES = ['Sardina Estelar', 'Atún de Plata', 'Bacalao Polar', 'Calamar Abisal'];
const GASES = ['Hidrógeno', 'Helio-3'];
const BUSCABLES = MINERALES_ROCA.concat(MINERALES_MAR, PECES, GASES);


let opciones = {
    envia: () => {},                 // (shipId, mensaje)
    ia: () => {},                    // (ship, momento): la IA lo dice, aunque este hablando de otra cosa
    seguridadDe: () => 1,
    sistemas: () => ({}),            // SOLAR_SYSTEMS
    ships: new Map(),
    bancosDe: () => [],              // cardumenes.bancosDe(planeta)
    estrellasCerca: () => [],        // galaxia: [{id, nombre, x, y}] cerca de un sistema
    tieneGaseoso: () => false,
    tokenDeNombre: () => null,
    naveDeToken: () => null,
    fichaDe: () => null,
    anota: () => {},                 // copia la nave a su ficha
    guardaDisco: () => {},           // escribe las fichas (para la de un desconectado)
};

/** ¿Estan encendidas las ayudas? Ver la cabecera. */
function activas() {
    const e = process.env.NAVES_NOVATO;
    if (e === '1') return true;
    if (e === '0') return false;
    // El servidor de verdad (iniciar_servidor.bat) no pone ni datos ni puerto;
    // los bancos ponen al menos uno de los dos.
    return !process.env.NAVES_DATA && !process.env.PORT;
}

function inicia(o) {
    opciones = Object.assign({}, opciones, o || {});
}


// ------------------------------------------------------------ el estado

/** El estado de novato de la nave; lo crea si no hay. `nuevo`: cuenta recien registrada. */
function asegura(ship, nuevo) {
    if (!ship) return null;
    let n = ship.novato;
    if (!n || typeof n !== 'object') {
        n = ship.novato = {
            v: 1, desde: Date.now(), minutos: 0, veterano: !(nuevo && activas()),
            guia: nuevo && activas() ? 'activa' : 'hecha', pasos: {}, hitos: {}, avisos: {}, gracias: [], ayudas: 0,
        };
    }
    for (const k of ['pasos', 'hitos', 'avisos']) if (!n[k] || typeof n[k] !== 'object') n[k] = {};
    if (!Array.isArray(n.gracias)) n.gracias = [];
    if (!Number.isFinite(n.minutos)) n.minutos = 0;
    if (!Number.isFinite(n.ayudas)) n.ayudas = 0;
    if (!['activa', 'oculta', 'saltada', 'hecha'].includes(n.guia)) n.guia = 'hecha';
    return n;
}

/** ¿Sigue siendo novato? Las primeras horas de juego de una cuenta nueva. */
function esNovato(ship) {
    const n = ship && ship.novato;
    if (!n || n.veterano) return false;
    return (n.minutos || 0) < Ajustes.valor('novato_horas') * 60;
}

/** Morir no le quita la carga propia. */
function protegido(ship) {
    return esNovato(ship);
}

/** Tiene el distintivo de guia: algun novato le ha dado las gracias. */
function esGuia(ship) {
    return !!(ship && ship.novato && ship.novato.ayudas > 0);
}

function pasoActual(n) {
    for (const p of PASOS) if (!n.pasos[p.id]) return p;
    return null;
}

/** Lo que el cliente necesita para pintar la guia y los hitos. */
function paraCliente(ship) {
    const n = asegura(ship, false);
    const actual = pasoActual(n);
    const quedan = Math.max(0, Ajustes.valor('novato_horas') * 60 - (n.minutos || 0));
    return {
        guia: n.guia,
        paso: actual ? actual.id : '',
        pasos: PASOS.map((p) => ({ id: p.id, titulo: p.titulo, texto: p.texto, hecho: !!n.pasos[p.id] })),
        premioFinal: Ajustes.valor('novato_premio_guia'),
        hitos: HITOS.map(([id, nombre, como, premio]) => ({
            id, nombre, como, premio: Math.round(premio * Ajustes.valor('novato_premio_hitos')), hecho: n.hitos[id] || 0 })),
        novato: esNovato(ship),
        minutosProteccion: esNovato(ship) ? Math.ceil(quedan) : 0,
        guiaDe: n.ayudas || 0,
        seguridadPiratas: Ajustes.valor('novato_seguridad_piratas'),
    };
}

function enviaEstado(ship, extra) {
    if (!ship || ship.isNPC) return;
    opciones.envia(ship.id, Object.assign({ type: 's_novato', estado: paraCliente(ship) }, extra || {}));
}


// ------------------------------------------------------------ guia y hitos

/**
 * Ha pasado `id` (un hito, o un paso de la guia que no es hito). Paga el
 * hito la primera vez, avanza la guia y se lo cuenta al cliente.
 * Devuelve true si era nuevo.
 */
function hito(ship, id) {
    if (!ship || ship.isNPC || !ship.token || !activas()) return false;
    const n = asegura(ship, false);
    let nuevo = false;
    const extra = {};
    const h = HITO.get(id);
    if (h && !n.hitos[id]) {
        n.hitos[id] = Date.now();
        const premio = Math.round(h.premio * Ajustes.valor('novato_premio_hitos'));
        ship.credits = (ship.credits || 0) + premio;
        extra.hito = { id, nombre: h.nombre, premio };
        nuevo = true;
    }
    if (IDS_PASOS.includes(id) && !n.pasos[id]) {
        const antes = pasoActual(n);
        n.pasos[id] = Date.now();
        nuevo = true;
        if (n.guia === 'activa' || n.guia === 'oculta') {
            const ahora = pasoActual(n);
            if (!ahora) {
                n.guia = 'hecha';
                const premio = Ajustes.valor('novato_premio_guia');
                ship.credits = (ship.credits || 0) + premio;
                extra.guiaHecha = { premio };
                opciones.ia(ship, 'guia_fin');
            } else if (antes && antes.id !== ahora.id && n.guia === 'activa') {
                extra.paso = ahora.id;
                opciones.ia(ship, 'guia_' + ahora.id);
            }
        }
    }
    if (nuevo) {
        opciones.anota(ship);
        enviaEstado(ship, extra);
    }
    return nuevo;
}

/** Un aviso de primera vez. Solo a novatos (o a quien no lo haya visto y no sea veterano). */
function aviso(ship, id) {
    if (!ship || ship.isNPC || !ship.token) return false;
    const n = asegura(ship, false);
    if (n.veterano || n.avisos[id] || !AVISOS[id]) return false;
    if (id !== 'proteccion_fin' && !esNovato(ship)) return false;
    n.avisos[id] = Date.now();
    let [titulo, texto] = AVISOS[id];
    if (id === 'muerte') {
        texto = protegido(ship)
            ? 'Como eres nuevo, conservas tu carga: reapareces en la estación con todo. La protección dura tus primeras '
                + Ajustes.valor('novato_horas') + ' horas de juego; después, la carga queda en un contenedor con clave donde caíste.'
            : 'Tu carga queda en un contenedor con clave donde caíste: búscalo en [F7] antes de que otro se la lleve.';
    }
    opciones.anota(ship);
    opciones.envia(ship.id, { type: 's_novato', aviso: { id, titulo, texto } });
    // Los que vienen de un momento de la IA ya los comenta ella (bodega
    // llena, condensador...): aqui solo habla de lo que antes callaba.
    if (AVISOS_CON_VOZ.includes(id)) opciones.ia(ship, 'aviso_' + id);
    return true;
}

/** Un momento de la IA de a bordo (IANave.evento lo llama para cada uno). */
function momento(ship, m) {
    if (!ship || ship.isNPC || !ship.token) return;
    if (MOMENTO_HITO[m]) hito(ship, MOMENTO_HITO[m]);
    if (MOMENTO_AVISO[m]) aviso(ship, MOMENTO_AVISO[m]);
}


// ------------------------------------------------------------ cada segundo

let ultimoTick = 0;

function tick(ahora, ships) {
    if (!activas()) return;
    const dt = ultimoTick ? Math.min(5000, ahora - ultimoTick) : 0;
    if (dt < 1000 && ultimoTick) return;
    ultimoTick = ahora;
    for (const ship of (ships || opciones.ships).values()) {
        if (ship.isNPC || !ship.token || !ship.novato || ship.isDestroyed) continue;
        const n = ship.novato;
        const eraNovato = esNovato(ship);
        n.minutos = (n.minutos || 0) + dt / 60000;
        if (eraNovato && !esNovato(ship)) aviso(ship, 'proteccion_fin');
        // Los piratas no le atacan en alta seguridad (npc_ai.js lo mira).
        ship.novatoIntocable = esNovato(ship)
            && opciones.seguridadDe(ship.systemId) >= Ajustes.valor('novato_seguridad_piratas');

        // Despegar desde el espacio (no estaba posado): moverse ya cuenta.
        if (!n.hitos.primer_vuelo && !ship.isOnFoot && !ship.isLanded && !ship.isParked && (ship.speed || 0) > 15) {
            hito(ship, 'primer_vuelo');
        }
        if (n.veterano || !esNovato(ship)) continue;
        const bioma = String(ship.currentBiome || '');
        if (bioma && !ship.isOnFoot) {
            if (bioma.includes('gigante gaseoso')) aviso(ship, 'gaseoso');
            else if (bioma === 'Océano' || bioma.startsWith('Banquisa')) aviso(ship, 'mar');
            else aviso(ship, 'atmosfera');
        }
        // A pie en campo abierto: en una ciudad no se puede construir.
        if (ship.isOnFoot && ship.isLanded && !ship.enEstacion && !ship.townCityId && bioma && !bioma.includes('gaseoso')) aviso(ship, 'a_pie');
        const huecos = (ship.inventario && ship.inventario.huecos) || [];
        if (!n.avisos.plano && huecos.some((h) => h && String(h.id || '').startsWith('plano_'))) aviso(ship, 'plano');
    }
}


// ------------------------------------------------------------ al entrar

/**
 * Al autenticarse. `nuevo`: la cuenta se acaba de registrar (sin ficha
 * de antes). Manda el estado y, con la guia activa, la IA presenta el paso
 * en el que se quedo.
 */
function alEntrar(ship, nuevo) {
    if (!ship || !ship.token) return;
    const n = asegura(ship, !!nuevo);
    enviaEstado(ship);
    if (n.guia === 'activa') {
        const p = pasoActual(n);
        if (p) setTimeout(() => opciones.ia(ship, nuevo ? 'guia_bienvenida' : 'guia_' + p.id), 9000).unref?.();
    }
}


// ------------------------------------------------------------ lo que pide el cliente

/**
 *   c_novato_estado
 *   c_novato_paso   {id}          un paso que solo sabe el cliente (mandos, escaner)
 *   c_novato_guia   {accion}      ocultar | mostrar | saltar | retomar
 *   c_novato_busca  {material}
 *   c_novato_gracias {nombre}
 * Devuelve true si era suyo.
 */
function atiende(data, ship, socket) {
    const tipo = data && data.type;
    if (typeof tipo !== 'string' || !tipo.startsWith('c_novato')) return false;
    const envia = (m) => { if (socket && socket.readyState === 1) socket.send(JSON.stringify(m)); };
    if (!ship || !ship.token) return true;
    const n = asegura(ship, false);
    if (tipo === 'c_novato_estado') {
        enviaEstado(ship);
    } else if (tipo === 'c_novato_paso') {
        const id = String(data.id || '');
        const p = PASOS.find((x) => x.id === id);
        if (p && p.cliente) hito(ship, id);
    } else if (tipo === 'c_novato_guia') {
        const a = String(data.accion || '');
        if (a === 'ocultar' && n.guia === 'activa') n.guia = 'oculta';
        else if ((a === 'mostrar' || a === 'retomar') && (n.guia === 'oculta' || n.guia === 'saltada')) {
            n.guia = pasoActual(n) ? 'activa' : 'hecha';
            const p = pasoActual(n);
            if (p) opciones.ia(ship, 'guia_' + p.id);
        } else if (a === 'saltar' && (n.guia === 'activa' || n.guia === 'oculta')) n.guia = 'saltada';
        opciones.anota(ship);
        enviaEstado(ship);
    } else if (tipo === 'c_novato_busca') {
        envia(Object.assign({ type: 's_novato_busca' }, busca(ship, String(data.material || ''))));
    } else if (tipo === 'c_novato_gracias') {
        envia(Object.assign({ type: 's_novato_gracias' }, gracias(ship, String(data.nombre || ''))));
    }
    return true;
}


// ------------------------------------------------------------ gracias

/**
 * Un novato da las gracias a quien le ha ayudado. Una vez por pareja; el
 * otro no puede ser novato (ni el mismo). El veterano cobra y suma una
 * ayuda; la primera le da el hito y el distintivo de guia.
 */
function gracias(ship, nombre) {
    const n = asegura(ship, false);
    if (!esNovato(ship)) return { ok: false, motivo: 'Solo los pilotos nuevos pueden dar las gracias así. Tú ya eres veterano.' };
    const limpio = nombre.trim();
    if (!limpio) return { ok: false, motivo: 'Uso: /gracias Nombre' };
    const token = opciones.tokenDeNombre(limpio);
    if (!token) return { ok: false, motivo: 'No hay ningún piloto llamado «' + limpio + '».' };
    if (token === ship.token) return { ok: false, motivo: 'Agradecerte a ti mismo no cuenta.' };
    const clave = limpio.toLowerCase();
    if (n.gracias.includes(clave)) return { ok: false, motivo: 'Ya le diste las gracias a ' + limpio + '.' };
    if (n.gracias.length >= Ajustes.valor('novato_gracias_max')) return { ok: false, motivo: 'Ya has dado todas las gracias que se pueden dar.' };
    const otro = opciones.naveDeToken(token);
    // Desconectado: se le apunta en la ficha y lo cobra al entrar (Persist).
    const ficha = otro ? null : opciones.fichaDe(token);
    const destino = otro || ficha;
    if (!destino) return { ok: false, motivo: 'No se encuentra a ' + limpio + '.' };
    const nd = asegura(destino, false);
    if (!nd.veterano && (nd.minutos || 0) < Ajustes.valor('novato_horas') * 60) {
        return { ok: false, motivo: limpio + ' también es nuevo: las gracias son para quien ya sabe.' };
    }
    n.gracias.push(clave);
    nd.ayudas = (nd.ayudas || 0) + 1;
    const premio = Ajustes.valor('novato_gracias_premio');
    destino.credits = (destino.credits || 0) + premio;
    opciones.anota(ship);
    if (otro) {
        opciones.anota(otro);
        opciones.envia(otro.id, { type: 's_novato', agradecido: { de: ship.name, premio, ayudas: nd.ayudas } });
        hito(otro, 'primera_ayuda');
    } else {
        // El hito se cobra al entrar: queda apuntado como pendiente, en su ficha.
        nd.ayudaPendiente = true;
        opciones.guardaDisco();
    }
    return { ok: true, nombre: limpio, premio };
}

/** Al entrar un veterano al que le dieron las gracias estando fuera. */
function cobraPendiente(ship) {
    const n = ship && ship.novato;
    if (n && n.ayudaPendiente) {
        delete n.ayudaPendiente;
        hito(ship, 'primera_ayuda');
    }
}


// ------------------------------------------------------------ buscar un material

function dist(a, b) {
    return Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);
}

/** El punto de la superficie de un planeta en la direccion (nx, ny, nz), un poco por encima. */
function sobre(planeta, d, alto) {
    const r = (planeta.radius || 7000) + (alto || 0);
    return { x: planeta.x + d.nx * r, y: planeta.y + d.ny * r, z: planeta.z + d.nz * r };
}

/**
 * El sitio mas cercano donde sale `material`, para poner rumbo:
 *   {ok, material, nombre, x, y, z, dist, como}    en este sistema
 *   {ok:false, material, motivo}                   no hay aqui (con una pista de donde)
 */
function busca(ship, material) {
    const mat = BUSCABLES.find((m) => m.toLowerCase() === String(material).toLowerCase());
    if (!mat) return { ok: false, material, motivo: 'Eso no se saca de ningún sitio: se fabrica o se encuentra en el botín.' };
    const yo = ship;
    const cands = [];
    for (const e of opciones.ships.values()) {
        if (e.systemId !== ship.systemId || e.isDestroyed) continue;
        const tipo = e.entityType || '';
        // Asteroides, vetas de eventos, restos de piratas y naves a la deriva: se minan igual.
        if (MINERALES_ROCA.includes(mat) && e.oreType === mat && (e.oreAmount || 0) > 0 && tipo !== 'planet') {
            cands.push({ nombre: e.name || ('Asteroide de ' + mat), x: e.x, y: e.y, z: e.z,
                como: 'Fíjalo con un clic y pulsa F1 (láser minero).' });
        }
        if (tipo !== 'planet') continue;
        if (MINERALES_ROCA.includes(mat) || MINERALES_MAR.includes(mat)) {
            for (const y of (e.deposits || [])) {
                if (y.oreType !== mat || (y.restante !== undefined && y.restante <= 0)) continue;
                const p = sobre(e, y, 60);
                cands.push({ nombre: (y.name || mat) + ' (' + limpiaNombre(e.name) + ')', x: p.x, y: p.y, z: p.z,
                    como: y.marino ? 'Amariza encima ({L} sobre el agua) y pulsa F1.' : 'Aterriza encima ({L}) y pulsa F1.' });
            }
        }
        if (PECES.includes(mat)) {
            for (const b of opciones.bancosDe(e)) {
                if (b.especie !== mat || (b.restante !== undefined && b.restante <= 0)) continue;
                const p = sobre(e, b, 20);
                cands.push({ nombre: 'Banco de ' + mat + ' (' + limpiaNombre(e.name) + ')', x: p.x, y: p.y, z: p.z,
                    como: 'Con la Red de arrastre: pasa por encima a menos de 25 m del agua, entre 15 y 45 m/s. El banco se mueve: búscalo en el SONAR al llegar.' });
            }
        }
        if (GASES.includes(mat) && e.gaseoso) {
            const v = { x: yo.x - e.x, y: yo.y - e.y, z: yo.z - e.z };
            const l = Math.hypot(v.x, v.y, v.z) || 1;
            const p = sobre(e, { nx: v.x / l, ny: v.y / l, nz: v.z / l }, 300);
            cands.push({ nombre: limpiaNombre(e.name) + ' (gigante gaseoso)', x: p.x, y: p.y, z: p.z,
                como: mat === 'Helio-3'
                    ? 'Con el Sifón de gas, baja despacio por debajo de 700 m de las nubes (desde 450 m, la presión daña el casco).'
                    : 'Con el Sifón de gas, baja despacio entre las nubes (40-700 m de profundidad).' });
        }
    }
    if (cands.length) {
        for (const c of cands) c.dist = dist(c, yo);
        cands.sort((a, b) => a.dist - b.dist);
        const c = cands[0];
        return { ok: true, material: mat, nombre: c.nombre, x: c.x, y: c.y, z: c.z, dist: Math.round(c.dist), como: c.como };
    }
    return { ok: false, material: mat, motivo: pistaFuera(ship, mat) };
}

function limpiaNombre(s) {
    return String(s || '').replace(/^[^\p{L}\p{N}]+/u, '').replace(/\s*\(.*\)\s*$/, '').trim() || 'el planeta';
}

/** No hay en este sistema: donde mirar. */
function pistaFuera(ship, mat) {
    if (GASES.includes(mat)) {
        const cerca = opciones.estrellasCerca(ship.systemId).filter((s) => opciones.tieneGaseoso(s.id));
        return 'En este sistema no hay ningún gigante gaseoso. '
            + (cerca.length ? 'El más cercano está en ' + cerca[0].nombre + ' (a ' + String(cerca[0].al).replace('.', ',') + ' años luz): en el mapa galáctico ([F4]) lleva un aro de nubes achatado junto a la estrella.'
                : 'Búscalos en el mapa galáctico ([F4]): los sistemas con gigante gaseoso llevan un aro de nubes achatado junto a la estrella.');
    }
    if (PECES.includes(mat)) {
        return 'Ahora mismo no hay bancos de ' + mat + ' en este sistema. Hacen falta planetas o lunas con mar; '
            + 'los bancos salen y se agotan, así que vuelve a probar en un rato.';
    }
    if (MINERALES_MAR.includes(mat)) {
        return 'Ahora mismo no hay yacimientos de ' + mat + ' en este sistema. Salen en el fondo de los planetas con océano: '
            + 'se agotan y vuelven a salir en otro sitio en unos minutos.';
    }
    // De roca: un sistema conocido con asteroides de ese mineral.
    const sis = opciones.sistemas();
    for (const [id, s] of Object.entries(sis)) {
        if (id === ship.systemId) continue;
        if ((s.entities || []).some((e) => e.type === 'asteroid' && e.oreType === mat)) {
            return 'En este sistema no queda ningún sitio conocido con ' + mat + '. Hay asteroides en ' + String(s.name || id).replace(/\s*\(.*\)\s*$/, '')
                + '. En los planetas, sale en su bioma (míralo en la ficha).';
        }
    }
    return 'En este sistema no queda ningún sitio conocido con ' + mat + '. En los planetas sale en su bioma (míralo en la ficha).';
}


module.exports = {
    PASOS, HITOS, AVISOS, BUSCABLES, MOMENTO_HITO, MOMENTO_AVISO,
    inicia, activas, asegura, esNovato, protegido, esGuia, paraCliente, enviaEstado,
    hito, aviso, momento, tick, alEntrar, atiende, gracias, cobraPendiente, busca,
    _reinicia: () => { ultimoTick = 0; },
};
