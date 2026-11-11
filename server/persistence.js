// ============================================================
//  PERSISTENCIA DEL JUGADOR
//
//  Hasta ahora `socket.on('close')` hacia `ships.delete(playerId)` y ahi
//  se acababa todo: creditos, bodega, mejoras y posicion desaparecian.
//  Sin esto no hay progresion, y nada de lo que se construya encima
//  importa: da igual que el mapa tenga sitios distintos y precios
//  distintos si al cerrar la ventana vuelves a empezar.
//
//  A quien pertenece cada partida lo dice un TOKEN que el cliente guarda
//  y manda al conectar, y desde el punto 3 del ROADMAP tambien nombre y
//  contraseña (autenticaJugador). La contraseña se guarda con hash.
//
//  Formato: un solo JSON con {token: ficha}. Con un puñado de jugadores
//  sobra, se lee de un vistazo y se puede editar a mano para depurar. Si
//  algun dia hay cientos, esto se cambia por SQLite sin tocar el resto:
//  el servidor solo llama a cargaFicha / guardaFicha.
// ============================================================

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');

const DIR = require('./rutas.js').DATA;
const ARCHIVO = path.join(DIR, 'players.json');
// Se escribe primero aqui y luego se renombra. Un renombrado es atomico
// en el sistema de archivos, asi que un corte de luz a media escritura
// deja el archivo anterior intacto en vez de uno a medias e ilegible.
const TEMPORAL = ARCHIVO + '.tmp';

// Version del formato. Si algun dia cambia la forma de la ficha, esto
// permite migrar en vez de descartar partidas.
const Naves = require('./naves.js');
const Combustible = require('./combustible.js');
const DecoTienda = require('./deco_tienda.js');
const Ropa = require('./ropa.js');
const DecoNave = require('./deco_nave.js');
const Lotes = require('./lotes.js');
const Sistemas = require('./sistemas_nave');

// Copia limpia de los campos que son objetos anidados: la ficha no puede
// compartir el objeto vivo de la nave (se guardaria a medio cambiar).
function copiaCampo(campo, v) {
    if (campo === 'lotes' || campo === 'speederLotes') return Lotes.limpia(v);
    if (campo === 'decoFab') return DecoTienda.limpiaFab(v);
    if (campo === 'sistemas') return Sistemas.limpia(v);
    if (campo === 'taller' || campo === 'novato') {
        try { return JSON.parse(JSON.stringify(v)); } catch (e) { return undefined; }
    }
    return v;
}

const VERSION = 1;

// Lo que se guarda de una nave, y NADA mas. Una lista blanca explicita
// en vez de volcar el objeto entero: la nave lleva decenas de campos de
// estado momentaneo -temporizadores de mineria, objetivo fijado, si esta
// disparando- que no tienen ningun sentido al dia siguiente, y guardarlos
// solo sirve para revivir situaciones absurdas.
const CAMPOS = [
    'name',
    // La contraseña NO esta aqui: no vive en la nave (que es lo que se copia)
    // sino solo en la ficha, y en forma de hash. Ver claveHash.
    'systemId',
    'x', 'y', 'z',
    'rotY', 'rotX',
    'shield', 'armor', 'hull', 'capacitor',
    'credits',
    'cargoHold',
    // La bodega se guarda por costumbre y para poder leer partidas
    // viejas, pero YA NO ES LA VERDAD: la verdad es `modulos`, y la
    // capacidad se recalcula al entrar. Ver modulos.js.
    'cargoCapacity',
    'cargoUpgrades',
    // Los niveles comprados, que es lo unico que hace falta guardar: los
    // metros cubicos, los u/s y los puntos de blindaje salen de aqui.
    'modulos',
    // La CLASE de nave (ver naves.js): 'scout', 'crucero'... El plus de
    // estadisticas y el modelo se derivan de este id, igual que los
    // niveles de modulos derivan sus numeros.
    'shipModel',
    // Puntero de conveniencia a la vivienda, para saber de un vistazo si
    // ya tienes casa. NO es la autoridad: la propiedad vive en
    // data/viviendas.json, porque una casa tiene que seguir en pie con
    // su dueño desconectado. Si alguna vez discrepan, manda aquel.
    'homeId',
    // Piezas de decoracion compradas y sin colocar (id -> unidades) y si ya se
    // le dio el kit de mudanza. Ver deco_tienda.js.
    'decoInv',
    'decoKit',
    // La calidad de las piezas fabricadas que hay en decoInv (id -> [cal]).
    'decoFab',
    // Lo colocado dentro de la propia nave, y el contador de sus ids. Ver
    // deco_nave.js.
    'decoNave',
    'decoNaveSeq',
    // Si ya se le regalaron las butacas de pasaje (juego/viajeros.js).
    'regaloAsientos',
    // El oficio de transportista: reputacion (general y por empresa), lo que
    // se debe por carga valiosa perdida y las licencias compradas.
    'reputacion', 'deuda', 'licencias',
    // La mochila del piloto a pie: huecos y arma equipada. Ver inventario.js.
    'inventario',
    // La ropa comprada (ids logicas), si ya se le dio el traje de la primera
    // vez, y lo que lleva puesto. Ver ropa.js.
    'ropaInv', 'ropaKit', 'footLook', 'footAtuendo',
    // Las libreas de la nave compradas y la que lleva puesta. Ver pinturas.js
    // (se limpian al entrar, en jugador.js ropaAlEntrar).
    'pinturasInv', 'pintura',
    // La cola de la refineria de a bordo: el mineral que ya salio de la
    // bodega y aun no ha salido en caja. Ver refineria.js.
    'refineria',
    // Lo que queda en el deposito (combustible.js). El maximo no: sale del
    // modulo `deposito`, como todos los numeros de la nave.
    'combustible',
    // Los naufragos a bordo (salvamento.js): se cobran al posarse en una ciudad.
    'rescatados',
    // La prospeccion con el speeder (prospeccion.js): lo que lleva en la
    // parrilla y los yacimientos ya sondeados (sus balizas).
    'speederCarga', 'sondeos', 'hitos',
    // De que lote es cada unidad de la bodega y de la parrilla (lotes.js), y
    // el taller del piloto: planos, componentes, piezas fabricadas y montadas,
    // y su reputacion de fabricante (taller.js).
    'lotes', 'speederLotes', 'taller',
    // Lo ROTO de los sistemas de la nave: piezas por debajo del 100 % y
    // lineas cortadas o con fuga (sistemas_nave/). Lo sano no se guarda.
    'sistemas',
    // Las ayudas al piloto nuevo (novato.js): la guia del primer dia, los hitos,
    // los avisos ya vistos, las horas de juego y las gracias.
    'novato',
    // La asistencia atmosferica del IFCS que eligio el piloto ([Y], ifcs.js):
    // es una preferencia de como se vuela, no se pierde al reconectar.
    'vueloAsistido',
];

let fichas = new Map();


/** Lee el archivo al arrancar. Si no existe o esta roto, se empieza limpio. */
function carga() {
    try {
        if (!fs.existsSync(ARCHIVO)) {
            console.log('[PERSISTENCIA] sin partidas guardadas todavia');
            return;
        }
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        if (bruto.version !== VERSION) {
            console.log('[PERSISTENCIA] formato ' + bruto.version
                + ' desconocido (se espera ' + VERSION + '), se ignora');
            return;
        }
        fichas = new Map(Object.entries(bruto.jugadores || {}));
        console.log('[PERSISTENCIA] ' + fichas.size + ' pilotos cargados');
    } catch (e) {
        // Nunca tumbar el servidor por un guardado corrupto: es preferible
        // empezar de cero a no poder arrancar.
        console.log('[PERSISTENCIA] no se pudo leer el guardado: ' + e.message);
        fichas = new Map();
    }
}


function guardaEnDisco() {
    try {
        if (!fs.existsSync(DIR)) fs.mkdirSync(DIR, { recursive: true });
        const bruto = {
            version: VERSION,
            guardado: new Date().toISOString(),
            jugadores: Object.fromEntries(fichas),
        };
        fs.writeFileSync(TEMPORAL, JSON.stringify(bruto, null, 2));
        fs.renameSync(TEMPORAL, ARCHIVO);
        return true;
    } catch (e) {
        console.log('[PERSISTENCIA] fallo al guardar: ' + e.message);
        return false;
    }
}


/**
 * Una bodega tal y como puede persistirse: solo numeros de verdad, nunca
 * negativos. Existe porque ya se colo un NaN una vez -minando un resto de
 * batalla sin indiceVeta- y JSON.stringify(NaN) se escribe como `null`;
 * una vez en el archivo, esa unidad se queda rota para siempre porque
 * nada en el juego normal vuelve a tocarla. Se pasa tanto al guardar como
 * al cargar: al guardar, para no escribir nunca un numero imposible; al
 * cargar, para que una ficha que ya se guardo rota -como esta- se cure
 * sola la proxima vez que ese piloto entre, sin tocar el JSON a mano.
 */
function limpiaCargoHold(cargoHold) {
    const limpio = {};
    for (const [mineral, cantidad] of Object.entries(cargoHold || {})) {
        limpio[mineral] = (Number.isFinite(cantidad) && cantidad > 0) ? cantidad : 0;
    }
    return limpio;
}


/** Ficha guardada de un token, o null. */
function cargaFicha(token) {
    if (!token) return null;
    return fichas.get(token) || null;
}


/**
 * Copia a la ficha lo que merece la pena de una nave.
 * No escribe en disco: eso lo hace el volcado periodico.
 */
function anotaFicha(token, ship) {
    if (!token || !ship) return;
    const ficha = {};
    for (const campo of CAMPOS) {
        if (ship[campo] === undefined) continue;
        ficha[campo] = (campo === 'cargoHold')
            ? limpiaCargoHold(ship.cargoHold)
            : (campo === 'decoInv' ? DecoTienda.limpia(ship.decoInv)
                : (campo === 'decoNave' ? DecoNave.limpia(ship.decoNave)
                    : (campo === 'ropaInv' ? Ropa.limpia(ship.ropaInv) : copiaCampo(campo, ship[campo]))));
    }
    // Un jugador nunca se guarda muerto. Si se desconecta durante la
    // cuenta atras, el temporizador de reaparicion muere con la conexion
    // y al volver quedaria fuera del bucle del tick para siempre: el
    // mismo fallo que se acaba de arreglar, por la puerta de atras.
    ficha.isDestroyed = false;
    ficha.visto = Date.now();
    // La clave se arrastra de la ficha anterior: la nave no la lleva.
    const antes = fichas.get(token);
    if (antes && antes.password) ficha.password = antes.password;
    fichas.set(token, ficha);
}


/**
 * Vuelca la ficha sobre una nave recien creada.
 * Devuelve true si habia partida que restaurar.
 */
function aplicaFicha(token, ship) {
    const ficha = cargaFicha(token);
    if (!ficha) return false;
    for (const campo of CAMPOS) {
        if (ficha[campo] === undefined) continue;
        ship[campo] = (campo === 'cargoHold')
            ? limpiaCargoHold(ficha[campo])
            : (campo === 'modulos' ? Object.assign({}, ficha[campo])
                : (campo === 'decoInv' ? DecoTienda.limpia(ficha[campo])
                    : (campo === 'decoNave' ? DecoNave.limpia(ficha[campo])
                        : (campo === 'ropaInv' ? Ropa.limpia(ficha[campo]) : copiaCampo(campo, ficha[campo])))));
    }
    // Los numeros de la nave se DERIVAN de los niveles, siempre, aqui.
    // Este es el unico sitio por el que una nave entra al juego con una
    // partida detras, asi que es el unico sitio donde hace falta: si se
    // hiciera en cada sitio que lee la capacidad, tarde o temprano habria
    // uno que no lo hace. Tambien es donde se convierte la ficha vieja.
    // Naves.aplica ya llama a Modulos.aplica por dentro: primero los
    // niveles de modulo, despues el plus de la clase de nave encima.
    Naves.aplica(ship);
    // Una ficha de antes del combustible entra con el deposito lleno.
    Combustible.asegura(ship);
    // Y una de antes de los sistemas, con la nave sana.
    Sistemas.asegura(ship);
    // La asistencia elegida (sin campo: la de serie, realista).
    if (typeof ship.vueloAsistido === 'boolean' && ship.ifcsCfg) ship.ifcsCfg.asistido = ship.vueloAsistido;
    ship.isDestroyed = false;
    // La nave vuelve quieta. Guardar la velocidad haria que al entrar
    // saliese disparada sin que nadie hubiera tocado nada.
    ship.speed = 0;
    ship.targetSpeed = 0;
    ship.vx = 0; ship.vy = 0; ship.vz = 0;
    return true;
}


/** El token del piloto con ese nombre (sin distinguir mayusculas), o null. */
function tokenDeNombre(nombre) {
    const n = String(nombre || '').toLowerCase().trim();
    if (!n) return null;
    for (const [t, f] of fichas) {
        if (f.name && f.name.toLowerCase().trim() === n) return t;
    }
    return null;
}


function olvida(token) {
    fichas.delete(token);
}


function cuantos() {
    return fichas.size;
}


// LAS CONTRASEÑAS, CON HASH. Antes iban en claro en players.json: quien viera
// el archivo -o una copia de seguridad- tenia la clave de todos, y mucha
// gente repite claves. scrypt viene con Node, no añade dependencias.
// Formato: "scrypt$<sal hex>$<hash hex>". Una clave sin ese prefijo es de las
// viejas en claro: se acepta una vez y se convierte al vuelo.
function claveHash(clave) {
    const sal = crypto.randomBytes(16);
    return 'scrypt$' + sal.toString('hex') + '$'
        + crypto.scryptSync(clave, sal, 32).toString('hex');
}

function claveCoincide(guardada, clave) {
    if (!guardada.startsWith('scrypt$')) return guardada === clave;
    const [, salHex, hashHex] = guardada.split('$');
    const esperado = Buffer.from(hashHex, 'hex');
    const real = crypto.scryptSync(clave, Buffer.from(salHex, 'hex'), esperado.length);
    return crypto.timingSafeEqual(esperado, real);
}

/**
 * El trabajo caro del login, FUERA del hilo del juego. scryptSync bloqueaba
 * el servidor entero ~50 ms por cada login o registro (el tick, los demas
 * pilotos, todo; tests/arbitro_rendimiento.js). Esto lo hace con
 * crypto.scrypt, que va al pool de hilos de Node, y devuelve lo que
 * autenticaJugador necesita: {nombre, guardada, coincide} si la ficha ya
 * tenia la clave con hash, y {hash} con una nueva si va a hacer falta
 * (registro o clave vieja en claro). conexiones.js lo espera y luego llama
 * a autenticaJugador(..., pre), que ya no calcula nada.
 */
function preparaClave(username, password) {
    const nameLower = String(username || '').toLowerCase().trim();
    let ficha = null;
    for (const f of fichas.values()) {
        if (f.name && f.name.toLowerCase().trim() === nameLower) { ficha = f; break; }
    }
    const scrypt = (clave, sal, n) => new Promise((res, rej) =>
        crypto.scrypt(clave, sal, n, (err, buf) => (err ? rej(err) : res(buf))));
    if (ficha && ficha.password && ficha.password.startsWith('scrypt$')) {
        const guardada = ficha.password;
        const [, salHex, hashHex] = guardada.split('$');
        const esperado = Buffer.from(hashHex, 'hex');
        return scrypt(password, Buffer.from(salHex, 'hex'), esperado.length)
            .then((real) => ({ nombre: nameLower, guardada, coincide: crypto.timingSafeEqual(esperado, real) }));
    }
    const sal = crypto.randomBytes(16);
    return scrypt(password, sal, 32)
        .then((h) => ({ nombre: nameLower, hash: 'scrypt$' + sal.toString('hex') + '$' + h.toString('hex') }));
}


/**
 * Autentica o registra un piloto con Nombre + Contraseña + Token.
 * Devuelve { success: boolean, reason?: string, isNew?: boolean, token?: string }
 */
function autenticaJugador(username, password, token, pre) {
    if (!username || !password) {
        return { success: false, reason: 'Nombre de piloto y contraseña requeridos' };
    }

    const nameLower = username.toLowerCase().trim();
    
    // Buscar si ya existe una ficha con este nombre de usuario
    let tokenEncontrado = null;
    let fichaEncontrada = null;

    for (const [t, f] of fichas.entries()) {
        if (f.name && f.name.toLowerCase().trim() === nameLower) {
            tokenEncontrado = t;
            fichaEncontrada = f;
            break;
        }
    }

    if (fichaEncontrada) {
        // El usuario ya existe: comprobar contraseña
        // Con lo de preparaClave, si es de esta misma ficha y esta clave; si no, como siempre.
        const yaVisto = pre && pre.nombre === nameLower && pre.guardada !== undefined
            && pre.guardada === fichaEncontrada.password;
        if (fichaEncontrada.password && !(yaVisto ? pre.coincide : claveCoincide(fichaEncontrada.password, password))) {
            return { success: false, reason: `Contraseña incorrecta para el comandante "${username}"` };
        }
        // Sin clave guardada, o con una vieja en claro: se guarda ya con hash.
        if (!fichaEncontrada.password || !fichaEncontrada.password.startsWith('scrypt$')) {
            fichaEncontrada.password = (pre && pre.nombre === nameLower && pre.hash) || claveHash(password);
            guardaEnDisco();
        }
        return { success: true, isNew: false, token: tokenEncontrado, shipData: fichaEncontrada };
    }

    // El nombre de usuario NO existe: Registro de nuevo comandante
    const nuevoToken = (token && token.length >= 8) ? token : 'tok_' + Math.random().toString(36).substring(2, 15) + Math.random().toString(36).substring(2, 15);
    
    const nuevaFicha = {
        name: username,
        password: (pre && pre.nombre === nameLower && pre.hash) || claveHash(password),
        systemId: require('./galaxia').SISTEMA_INICIO,
        x: 0, y: 0, z: 0,
        rotY: 0, rotX: 0,
        shield: 100, armor: 100, hull: 100, capacitor: 100,
        credits: 0,
        cargoHold: {},
        cargoCapacity: 500,
        modulos: {},
        visto: Date.now()
    };

    fichas.set(nuevoToken, nuevaFicha);
    guardaEnDisco();
    console.log(`[PERSISTENCIA] ¡Nuevo comandante registrado en base de datos: ${username}!`);
    return { success: true, isNew: true, token: nuevoToken, shipData: nuevaFicha };
}


module.exports = {
    ARCHIVO,
    CAMPOS,
    limpiaCargoHold,
    carga,
    preparaClave,
    guardaEnDisco,
    cargaFicha,
    anotaFicha,
    aplicaFicha,
    autenticaJugador,
    claveHash,
    claveCoincide,
    tokenDeNombre,
    olvida,
    cuantos,
};
