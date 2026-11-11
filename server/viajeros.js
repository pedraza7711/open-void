/**
 * VIAJEROS: el transporte de pasajeros (fase 1, docs/pasajeros_fase1.md).
 *
 * Cada pueblo tiene en su tablon unos pocos ENCARGOS DE VIAJEROS a otro pueblo
 * del mismo planeta (15-150 km). Un encargo lleva de 1 a 4 viajeros, y cada uno
 * quiere una cosa (TIPOS): el apurado llegar antes, el miedoso ir suave, el
 * turista pasar por una maravilla y el tolerante, nada en especial. Los
 * encargos mezclan a proposito deseos que chocan.
 *
 * Aceptar cobra la FIANZA (por plaza, se devuelve al llegar) y la TASA DE
 * ANDEN (no se devuelve: se come los tramos cortos). Los viajeros esperan en
 * el anden hasta que el piloto sube a su nave posada en el pueblo de origen,
 * y bajan al posarse en su destino.
 *
 * EL CONFORT (100 hacia abajo) se integra aqui con las G que mide el IFCS en
 * cada subpaso (juego/vuelo.js, `muestras`), multiplicadas por la
 * sensibilidad del tipo. La curvatura no pasa por el IFCS: cobra un coste
 * fijo por tipo al entrar. El aterrizaje suave arranca aplausos; el brusco,
 * quejas. Lo perdido deja marca: solo se recupera la mitad.
 *
 * EL ANUNCIO ("abrochense") amortigua los golpes un rato; si no llega ninguno,
 * el piloto pierde credibilidad y el siguiente sirve menos. EL DESVIO: una
 * vez por viaje, un viajero puede pedir que le lleven a otro pueblo, pagando
 * mas. EL PARTE DE VUELO (las G en el tiempo y las marcas de cada queja) va
 * en el recibo.
 *
 * LO QUE PASA EN RUTA (fase 4, docs/pasajeros_fase4.md): un planificador por
 * viaje (`c.ruta`) abre como mucho `viajeros_ruta_max` peticiones (desvio, "me
 * bajo antes", urgencia medica) y la ventanilla, de una en una y nunca al final
 * del viaje. Las peticiones se contestan con [6]/[7] (respondeDesvio, segun
 * `desvio.clase`). La VENTANILLA: los turistas se juntan en un lado y la nave
 * se ladea (ladeo -> fxIFCS en juego/vuelo.js) hasta que el piloto dice
 * "vuelvan a sus asientos" (vuelvanAsientos, la tecla del anuncio). El
 * PRONOSTICO de rachas lo calcula juego/viajeros.js y solo se apunta aqui. Y
 * si el viaje va tranquilo, alguien cuenta un RUMOR (el sitio lo pone el juego).
 *
 * El plazo solo corre con el piloto conectado (`usadoS`), como en los
 * contratos de carga. Persistente en data/viajeros.json. No sabe de sockets:
 * juego/viajeros.js le pasa lo que pasa en el mundo y avisa al cliente.
 *
 * En el codigo "viajero", no "pasajero": ese nombre ya es el del jugador que
 * viaja en la nave de otro (juego/a_bordo.js).
 */

const fs = require('fs');
const path = require('path');
const { DATA } = require('./rutas');
const Ajustes = require('./ajustes');
const Reputacion = require('./reputacion');

const ARCHIVO = () => path.join(DATA, 'viajeros.json');
const RECIBOS_MAX = 20;
// Los ultimos recibos guardan el parte de vuelo entero; los viejos, sin el.
const RECIBOS_CON_PARTE = 5;
const PARTE_MAX = 600;          // puntos (cada 2 s: 20 min)
const MUESTRA_S = 2;
const UMBRALES = [80, 60, 40, 20];
const DESVIO_ESPERA_S = 20;
// El azar de lo que pasa en ruta (los bancos lo fijan con _ponAzar).
let _azar = Math.random;

const TIPOS = {
    apurado: { nombre: 'Apurado', deseo: 'Llegar antes de su plazo' },
    miedoso: { nombre: 'Miedoso', deseo: 'Un viaje suave' },
    turista: { nombre: 'Turista', deseo: 'Ver la maravilla del camino' },
    tolerante: { nombre: 'Tranquilo', deseo: '' },
};
const sens = (tipo) => Ajustes.valor('viajeros_sens_' + tipo);
// La plaza (fase 2): la butaca amortigua las G y la acolchada paga mas.
const CLASES = ['banco', 'butaca', 'acolchada'];
const clase = (v) => (CLASES.includes(v.clase) ? v.clase : 'banco');
const sensPlaza = (v) => Ajustes.valor('viajeros_plaza_sens_' + clase(v));
const tarifaPlaza = (v) => Ajustes.valor('viajeros_plaza_tarifa_' + clase(v));
const costeCurvatura = (tipo) => Ajustes.valor('viajeros_curva_' + tipo);
const plusDeseo = (tipo) => (tipo === 'tolerante' ? 0 : Ajustes.valor('viajeros_plus_' + tipo));

const NOMBRES = ['Ilen', 'Maro', 'Tavi', 'Sena', 'Orlo', 'Quima', 'Dara', 'Bento', 'Lusa', 'Feo', 'Arin', 'Nuria',
    'Celso', 'Yara', 'Timo', 'Ruca', 'Elba', 'Gaspar', 'Imo', 'Vela', 'Pío', 'Zuri', 'Hilda', 'Corvo', 'Mina',
    'Sauro', 'Lía', 'Brena', 'Teo', 'Amaro', 'Juna', 'Odil'];
const APELLIDOS = ['Varga', 'Seltún', 'Morel', 'Ostra', 'Quirós', 'Tadeo', 'Brum', 'Alcor', 'Feraz', 'Ledo', 'Nadal',
    'Corsa', 'Ibarra', 'Puyo', 'Sarmín', 'Vidal', 'Rauch', 'Tolde', 'Mezcal', 'Orta', 'Duna', 'Galván', 'Lince',
    'Peñas', 'Roble', 'Sorel', 'Umbral', 'Zarco'];

// Lo que dicen. El servidor elige la frase: el cliente solo la pinta.
const FRASES = {
    queja: {
        apurado: ['Eso fue un poco brusco, pero siga, siga.', 'Mi café acaba de cambiar de asiento.', 'Bueno, al menos vamos rápido.',
            'Se me ha borrado medio informe con ese bote.', 'Tengo una reunión, no un rodeo.', 'Vale, vale, pero sin romper nada.'],
        miedoso: ['¡Más despacio, por favor!', '¿Es normal que se mueva tanto?', 'Creo que voy a vomitar.', 'Por favor, por favor, por favor...',
            'Me prometí no volver a volar. Me lo prometí.', '¿Eso que sonó era importante?', 'No miro. No miro. No miro.'],
        turista: ['¡Uy! Casi se me cae la cámara.', '¿Esto está incluido en el precio?', 'Más suave, que no salen las fotos.',
            'Me ha salido todo movido.', '¡Eh, que el paisaje no se va a ningún lado!'],
        tolerante: ['Ejem.', 'Eso se sintió.', 'Vaya meneo.', 'Bueno, bueno.', 'Ahí se me fue el estómago un poco.'],
    },
    grave: {
        apurado: ['Llegar rápido, dije. No llegar en pedazos.', '¡Oiga, que quiero llegar vivo!', 'Esto se lo descuento de la tarifa.'],
        miedoso: ['¡Bájeme! ¡Bájeme ya!', 'Esto es el fin. Díganle a mi madre que la quise.', '¡Socorro!',
            'Señor de los cielos, si salgo de esta prometo no volver a quejarme.', 'Respira. Uno, dos... ¡ay!'],
        turista: ['Esta reseña se va a hacer famosa, y no para bien.', '¡Esto no salía en el folleto!', 'Pedí un paseo, no una centrifugadora.'],
        tolerante: ['Bueno, ya está bien, ¿no?', 'Hasta yo tengo un límite.', 'Oiga, ¿lo hace a propósito?'],
    },
    lento: ['¿Falta mucho?', '¿No puede ir más rápido?', 'A este paso llego para el entierro de mi reunión.', 'Le pago por llegar, no por pasear.',
        'Mi abuela con muletas iría más rápido.', 'Esto lo podría haber hecho en speeder.'],
    aplauso: ['¡Bravo, piloto!', '¡Qué aterrizaje!', 'Ni lo sentí. ¡Aplausos!', '¡Así se aterriza!', '¡Bravo, bravo!',
        'Como una pluma. ¡Bravo!', '¡Eso es pilotar!', 'Aplausos para el de delante.'],
    aterrizaje_duro: ['¡Ay! Mi espalda.', '¿Eso fue aterrizar o caerse?', 'Creo que dejé un diente en el asiento.',
        '¡Ay! ¿Ya hemos llegado, o nos han derribado?', 'Mis rodillas no le perdonan esto.'],
    curvatura: {
        miedoso: ['¿Qué fue eso? ¡¿Qué fue eso?!', 'Siento el estómago en la garganta.', 'Avisen antes, ¡por el amor de todo!'],
        turista: ['¡Eh, que así no se ve nada!', 'Todo rayas. Qué bonito. Qué inútil.'],
        apurado: ['¡Eso, eso! ¡Más rápido!', 'Así me gusta.'],
        tolerante: ['Uf, la curvatura.', 'Esto siempre me da cosquillas.'],
    },
    maravilla: ['¡Mira eso! ¡Valió cada crédito!', 'Qué maravilla... literalmente.', '¡Foto, foto, foto!', 'Esto no lo cuenta ninguna guía.'],
    desvio: ['Disculpe, ¿podría dejarme en {destino}? Le pago bien.', 'Cambio de planes: necesito ir a {destino}. Pago el doble... casi.',
        'Me acaban de avisar: tengo que estar en {destino}. ¿Se puede?'],
    desvio_no: ['Bueno. Lo anoto.', 'Qué poca flexibilidad.', 'Ya veo cómo es esto.'],
    // Lo que pasa en ruta (fase 4)
    bajada: ['Oiga, ¿me podría dejar en {destino}? Me queda más cerca.', 'Me bajo en {destino}, si no le importa. Le pago lo hecho.',
        'Cambio de planes: me basta con {destino}.', '¿Para en {destino}? Desde allí me apaño.'],
    // El salto a otro sistema (fase 5)
    salto: {
        miedoso: ['¡Las estrellas se estiran! ¡Se estiran!', 'Dios mío, Dios mío, Dios mío...', 'No vuelvo a salir de mi planeta. Nunca.'],
        turista: ['¡Mira eso! ¡El hiperespacio!', '¡Esto sí que es un viaje!', '¡Ni en las postales!'],
        apurado: ['¡Eso! ¡Atajo!', 'Por fin, algo de prisa.', 'Así sí se llega a tiempo.'],
        tolerante: ['Siempre me revuelve el estómago, esto.', 'Ya está. Ya pasó.', 'Uf. Otro sistema.'],
    },
    // Andar (fase 3): la nave despega con ellos a medias
    se_queda: ['¡Eh! ¡Que no he subido!', '¿Se va sin mí? ¡Oiga!', '¡Espere! ¡Mi billete!'],
    de_pie: ['¡Que estoy de pie! ¡Que estoy de pie!', '¡Ay! ¡Avise, hombre!', '¡Casi me caigo!'],
    vuelve_asiento: ['¿Otra vez arriba? Pues vale.', '¿Ya nos vamos? Pero si estaba bajando.', 'Esto es un secuestro.'],
    bajada_no: ['Pues nada, hasta el final.', 'Vale. Ya volveré andando.', 'Tampoco costaba tanto.'],
    urgencia: ['Me... me encuentro fatal. Necesito un médico.', '¡Que alguien me ayude! ¡El pecho!', 'Creo que me voy a desmayar...',
        '¡Rompí aguas! ¡Que viene! ¡Que viene ya!', 'No veo bien... todo da vueltas...'],
    urgencia_otros: {
        apurado: ['¿Otro rodeo? Bueno... es por una buena causa, supongo.', 'Mi reunión puede esperar. Supongo.'],
        miedoso: ['¡Ay, que se nos muere! ¡Que se nos muere!', 'Ahora yo también me encuentro mal.'],
        turista: ['¡Rápido, piloto!', 'Ánimo, que ya casi llegamos.'],
        tolerante: ['Tranquilo, que el piloto sabe lo que hace.', 'Respire hondo. Ya falta poco.'],
    },
    urgencia_no: ['¡¿Cómo que no?!', 'No me lo puedo creer.', 'Esto lo va a saber todo el mundo.'],
    urgencia_ok: ['¡Llegamos a tiempo! Gracias, piloto.', 'Me ha salvado la vida.', 'Gracias. De verdad, gracias.'],
    urgencia_tarde: ['Eso ha estado muy justo. Demasiado.', 'Me atienden, pero por los pelos.'],
    ventanilla: ['¡Mirad eso! ¡Por la ventanilla!', '¡Todos a este lado, que se ve todo!', '¡Foto de grupo con el paisaje!', '¡Ahí, ahí, mirad!'],
    ventanilla_vuelve: ['Vaaale, ya vuelvo.', 'Qué aguafiestas.', 'Bueno, bueno, a mi sitio.'],
    ventanilla_corta: ['¡Pero si no he hecho la foto!', '¡Un segundo más! ¡Uno!', 'Ni una foto. Ni una.'],
    ventanilla_miedo: ['¿Por qué se inclina la nave?', '¡Que se sienten, que volcamos!', 'Por favor, que vuelvan a sus sitios.'],
    ventanilla_fin: ['Qué vistas. Valen cada crédito.', 'Ya está, ya vuelvo a mi sitio.', 'Ha salido preciosa. Gracias, piloto.'],
    // El rumor (fase 4): {lugar} es la zona, mas o menos ("al norte de Puerto Alfa").
    rumor: {
        guarida: ['Dicen que hay piratas escondidos {lugar}. Yo de usted no me acercaba.', 'Mi cuñado juró haber visto naves sin baliza {lugar}.'],
        pecio: ['Un primo mío vio caer una nave {lugar}. Nadie fue a por ella.', 'Por lo visto hay un pecio {lugar}. Con la carga dentro, dicen.'],
        yacimiento: ['En el pueblo cuentan que hay mineral bueno {lugar}.', 'Un minero me dijo que {lugar} la roca brilla de noche.'],
        ruina: ['Hay unas ruinas viejas {lugar}. Nadie sabe de quién eran.', 'Mi abuela hablaba de unas ruinas {lugar}.'],
        cueva: ['Dicen que hay una cueva {lugar}, y que algo vive dentro.', 'No entre en la cueva que hay {lugar}. Hágame caso.'],
    },
    // Hablarles a pie, con la nave posada ([E] mirandolos): segun como lo lleven.
    charla: {
        bien: {
            apurado: ['Todo bien, pero cuanto antes salgamos, mejor.', 'Hasta ahora, puntual. Siga así.', 'Tengo una reunión en destino. Confío en usted.',
                'Cómodo, sí. Ahora, a correr.'],
            miedoso: ['De momento, bien. De momento.', 'Usted vuela con cuidado, ¿verdad? Dígame que sí.', 'Me he tomado una pastilla. Estoy... tranquilo.',
                'Me gusta este asiento. Tiene cinturón. Dos cinturones sería mejor.'],
            turista: ['¿Pasaremos cerca de algo bonito?', '¡Qué nave más curiosa! ¿Le puedo hacer una foto?', 'Dicen que hay vistas preciosas por esta ruta.',
                'Estoy guardando batería para lo mejor.'],
            tolerante: ['Todo en orden por aquí.', 'Buen asiento. Buen viaje.', 'No se preocupe por mí.', 'Lo que usted diga, capitán.'],
        },
        regular: {
            apurado: ['Vamos justos de tiempo, ¿lo sabe?', 'Menos paradas y más motor, por favor.', 'Mi reloj y yo empezamos a ponernos nerviosos.'],
            miedoso: ['Ese último meneo... ¿era necesario?', 'Tengo las manos sudando.', '¿Cuánto falta? Pregunto por nada.'],
            turista: ['Las fotos de antes salieron movidas.', 'Esperaba un poco más de paisaje y un poco menos de meneo.', 'Bueno, bueno, se puede mejorar.'],
            tolerante: ['Ha habido días mejores.', 'Aguanto, aguanto.', 'Algún bache, pero nada grave.'],
        },
        mal: {
            apurado: ['Pienso reclamar.', 'Ni rápido ni cómodo. Enhorabuena.', 'No me hable. Solo vuele.'],
            miedoso: ['No puedo más. De verdad que no puedo más.', 'Quiero bajarme. Ahora.', 'Si sobrevivo, me hago agricultor.'],
            turista: ['Esto no se parece en nada al folleto.', 'Voy a escribir una reseña larguísima.', 'Devuélvame el dinero y las fotos.'],
            tolerante: ['Mire, ya no estoy tan tranquilo.', 'Hasta aquí he llegado.', 'Esto ha sido demasiado, incluso para mí.'],
        },
    },
    resena: {
        5: ['Viaje impecable. Volvería a volar con este piloto.', 'Cinco estrellas. Ni una gota de café derramada.'],
        4: ['Buen viaje, algún meneo, pero bien.', 'Recomendable. El piloto sabe lo que hace.'],
        3: ['Llegué, que no es poco.', 'Normal. Ni bien ni mal.'],
        2: ['Pasé miedo. No lo recomiendo.', 'Hubo momentos que prefiero olvidar.'],
        1: ['Nunca más.', 'Debería devolverme el dinero. Y la dignidad.'],
    },
};

/** Lo que dice un viajero si le hablas, segun como lo lleve (estable un rato). */
function charla(c, i) {
    const v = c.viajeros[i];
    const banda = v.confort >= 70 ? 'bien' : (v.confort >= 40 ? 'regular' : 'mal');
    const l = (FRASES.charla[banda][v.tipo] || FRASES.charla[banda].tolerante);
    const k = Math.floor((c.usadoS || 0) / 30) + i * 7 + String(c.id).length;
    return l[k % l.length];
}

let estado = null;   // { version, seq, ofertas: {puestoId: [o]}, activos: {id: c}, recibos: {token: [r]}, corredor: {clave: [t]} }
let sucio = false;

function _vacio() {
    return { version: 1, seq: 900, ofertas: {}, activos: {}, recibos: {}, corredor: {} };
}

function carga() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        estado = (d && d.activos) ? d : _vacio();
    } catch (e) {
        estado = _vacio();
    }
    return estado;
}

function _e() {
    if (!estado) carga();
    return estado;
}

function guarda() {
    sucio = false;
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(_e()));
        fs.renameSync(tmp, ARCHIVO());
    } catch (err) {
        console.error('[VIAJEROS] no se pudo guardar:', err.message);
    }
}

/** Guarda si algo cambio desde la ultima vez (el confort cambia en cada tick: no se guarda en cada uno). */
function guardaSiHace() {
    if (sucio) guarda();
}

// Generador determinista (mulberry32) para el tablon.
function _rng(semilla) {
    let a = semilla >>> 0;
    return () => {
        a = (a + 0x6D2B79F5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function _hash(s) {
    let h = 2166136261;
    for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); }
    return h >>> 0;
}

const _elige = (lista, rnd = Math.random) => lista[Math.floor(rnd() * lista.length)];

function _angulo(a, b) {
    const dot = a.nx * b.nx + a.ny * b.ny + a.nz * b.nz;
    return Math.acos(Math.max(-1, Math.min(1, dot)));
}

/** Km de arco entre dos puestos del mismo planeta. */
function km(a, b, planeta) {
    return _angulo(a, b) * ((planeta && planeta.radius) || 7000) / 1000;
}

/** El plazo (s): lo que tarda un vuelo normal, sin curvatura, con margen. */
function plazoDe(kmRuta) {
    return Math.round(Ajustes.valor('viajeros_plazo_fijo') + kmRuta * 1000 / Ajustes.valor('viajeros_plazo_vel'));
}

/** Lo que paga un viajero por un tramo de `kmRuta`. */
function pagoDe(kmRuta) {
    return Math.round(Ajustes.valor('viajeros_tarifa_fija') + kmRuta * Ajustes.valor('viajeros_tarifa_km'));
}

/** La tarifa de un viajero de `tipo`: el tranquilo, la economica. */
function _tarifa(tipo, pago) {
    return tipo === 'tolerante' ? Math.round(pago * Ajustes.valor('viajeros_tarifa_tranquilo')) : pago;
}

/** La maravilla del planeta que menos alarga el viaje de `a` a `b` (si lo alarga menos del tope). */
function maravillaDelCamino(a, b, planeta) {
    const directo = _angulo(a, b);
    if (directo <= 0) return null;
    let mejor = null;
    for (const o of (planeta && planeta.maravillas) || []) {
        const rodeo = (_angulo(a, o) + _angulo(o, b)) / directo;
        if (rodeo <= 1 + Ajustes.valor('viajeros_rodeo_turista') && (!mejor || rodeo < mejor.rodeo)) mejor = { o, rodeo };
    }
    return mejor ? { id: mejor.o.id, nombre: mejor.o.nombre, tipo: mejor.o.tipo, nx: mejor.o.nx, ny: mejor.o.ny, nz: mejor.o.nz,
        radio: mejor.o.radio || 300, rodeo: Math.round(mejor.rodeo * 100) / 100 } : null;
}

function _corredor(e, a, b, ahora) {
    const clave = a + '>' + b;
    const lista = (e.corredor[clave] || []).filter((t) => ahora - t < 3600000);
    e.corredor[clave] = lista;
    return lista;
}

/** Los tipos de un encargo de `n`: a menudo un apurado y un miedoso juntos, para que choquen. */
function _tipos(n, rnd, conTurista, tranquila) {
    if (tranquila) return new Array(n).fill('tolerante');
    const out = [];
    if (n >= 2 && rnd() < Ajustes.valor('viajeros_prob_choque')) out.push('apurado', 'miedoso');
    if (conTurista && out.length < n && rnd() < 0.7) out.push('turista');
    const resto = conTurista ? ['apurado', 'miedoso', 'turista', 'tolerante'] : ['apurado', 'miedoso', 'tolerante'];
    while (out.length < n) out.push(_elige(resto, rnd));
    // El orden de las plazas, al azar.
    for (let i = out.length - 1; i > 0; i--) {
        const j = Math.floor(rnd() * (i + 1));
        [out[i], out[j]] = [out[j], out[i]];
    }
    return out;
}

/**
 * Una oferta nueva desde `origen` ({puesto, planeta}). `tranquila`: uno o dos
 * viajeros tolerantes, lo que puede hacer bien hasta un piloto de su primer
 * dia; cada tablon lleva al menos una.
 */
function _nuevaOferta(mundo, origen, rnd, ahora, tranquila = false) {
    const e = _e();
    const pl = origen.planeta;
    const min = Ajustes.valor('viajeros_km_min');
    const max = Ajustes.valor('viajeros_km_max');
    const tope = Ajustes.valor('viajeros_tope_corredor');
    // Fase 5: a otro planeta del sistema o a otro sistema (la ruta, como la de la carga:
    // contratos.js ruta). Las tranquilas siempre locales.
    let cand = [];
    const lejos = { interplanetario: [], intersistema: [] };
    for (const d of mundo.puestos) {
        if (d.puesto.id === origen.puesto.id) continue;
        if (_corredor(e, origen.puesto.id, d.puesto.id, ahora).length >= tope) continue;
        if (d.planeta.id !== pl.id) {
            if (tranquila || !mundo.saltos) continue;
            const r = require('./contratos').ruta(mundo, origen, d);
            lejos[r.alcance].push({ d, km: r.km, ruta: r });
            continue;
        }
        const k = km(origen.puesto, d.puesto, pl);
        if (k < min || k > max) continue;
        cand.push({ d, km: k });
    }
    // (sin destinos lejos no se tira: el tablon de un planeta solo sale igual que antes)
    const tiro = lejos.interplanetario.length || lejos.intersistema.length ? rnd() : 1;
    const pPl = Ajustes.valor('viajeros_prob_planeta');
    const pSis = Ajustes.valor('viajeros_prob_sistema');
    if (lejos.interplanetario.length && tiro < pPl) cand = lejos.interplanetario;
    else if (lejos.intersistema.length && tiro >= pPl && tiro < pPl + pSis) cand = lejos.intersistema;
    if (!cand.length) return null;
    // Desde una terminal, casi siempre a otra terminal (si la hay a tiro): la linea de verdad.
    const aTerminal = cand.filter((c) => c.d.puesto.terminalViajeros);
    const deTerminal = !!origen.puesto.terminalViajeros;
    const { d: destino, km: kmRuta } = _elige(deTerminal && aTerminal.length && rnd() < Ajustes.valor('viajeros_terminal_a_terminal') ? aTerminal : cand, rnd);
    // Y se paga mejor si sale de una terminal o va a una (el viaje de linea)
    const extra = deTerminal || destino.puesto.terminalViajeros ? Ajustes.valor('viajeros_tarifa_terminal') : 1;
    const plazas = Math.max(1, Ajustes.valor('viajeros_plazas'));
    let n;
    if (tranquila) n = 1 + Math.floor(rnd() * 2);
    else {
        const t = rnd();
        n = t < 0.2 ? 1 : (t < 0.5 ? 2 : (t < 0.8 ? 3 : 4));
    }
    n = Math.min(n, plazas);
    const elegido = cand.find((x) => x.d === destino);
    const ruta = elegido && elegido.ruta ? elegido.ruta : null;
    const alcance = ruta ? ruta.alcance : 'local';
    const saltos = alcance === 'intersistema' ? Math.max(1, mundo.saltos(pl.systemId, destino.planeta.systemId)) : 0;
    const maravilla = tranquila || ruta ? null : maravillaDelCamino(origen.puesto, destino.puesto, pl);
    const tipos = _tipos(n, rnd, !!maravilla, tranquila);
    // Lejos: el plazo de la estimacion de la carga (despegar, viajar, entrar y saltar) con margen,
    // y el pago por tramo (mas por planeta, bastante mas por sistema)
    const plazoS = ruta ? Math.round((ruta.estimadoS * Ajustes.valor('viajeros_plazo_largo') + 600) / 60) * 60 : plazoDe(kmRuta);
    const pago = alcance === 'interplanetario' ? Math.round(Ajustes.valor('viajeros_tarifa_planeta') + kmRuta * Ajustes.valor('viajeros_tarifa_km_largo'))
        : (alcance === 'intersistema' ? Math.round(Ajustes.valor('viajeros_tarifa_planeta') + saltos * Ajustes.valor('viajeros_tarifa_salto'))
            : pagoDe(kmRuta));
    const usados = new Set();
    const viajeros = tipos.map((tipo) => {
        let nombre = '';
        for (let k = 0; k < 6 && (!nombre || usados.has(nombre)); k++) nombre = _elige(NOMBRES, rnd) + ' ' + _elige(APELLIDOS, rnd);
        usados.add(nombre);
        return {
            // El tranquilo viaja en tarifa economica: no pide nada, pero tampoco paga de mas.
            nombre, tipo, kg: Math.round(Ajustes.valor('viajeros_kg') - 15 + rnd() * 30), pago: Math.round(_tarifa(tipo, pago) * extra),
            plazoV: tipo === 'apurado' ? Math.round(plazoS * Ajustes.valor('viajeros_plazo_apurado')) : plazoS,
        };
    });
    e.seq += 1 + Math.floor(rnd() * 3);
    const empresa = (require('./puestos').EMPRESAS || {})[origen.puesto.empresaId] || { id: '', nombre: '' };
    const vida = 20 + rnd() * 25;
    _corredor(e, origen.puesto.id, destino.puesto.id, ahora).push(ahora);
    return {
        id: 'V' + e.seq,
        empresaId: empresa.id || '', empresa: empresa.nombre || '',
        origen: origen.puesto.id, origenNombre: origen.puesto.nombre, origenPlaneta: pl.id,
        destino: destino.puesto.id, destinoNombre: destino.puesto.nombre,
        // (fase 5) a donde: local, interplanetario o intersistema, y por cuantas puertas
        alcance, destinoPlaneta: destino.planeta.id, destinoPlanetaNombre: destino.planeta.name || destino.planeta.id,
        destinoSistema: destino.planeta.systemId || '', saltos,
        repMin: alcance === 'interplanetario' ? Ajustes.valor('viajeros_rep_planeta') : (alcance === 'intersistema' ? Ajustes.valor('viajeros_rep_sistema') : 0),
        licencia: alcance === 'intersistema' ? 'pasaje' : null,
        km: Math.round(kmRuta * 10) / 10, plazoS, viajeros,
        pagoBase: viajeros.reduce((s, v) => s + v.pago, 0),
        fianzaPorPlaza: Ajustes.valor('viajeros_fianza'), tasaAnden: Ajustes.valor('viajeros_tasa'),
        maravilla: tipos.includes('turista') ? maravilla : null,
        tranquila,
        creado: ahora, caduca: Math.round(ahora + vida * 60000),
        estado: 'ofertado',
    };
}

/** Repone los tablones: quita lo caducado y rellena. `mundo`: { puestos: [{puesto, planeta}] }. */
function repone(mundo, ahora = Date.now()) {
    const e = _e();
    let cambio = false;
    for (const origen of mundo.puestos) {
        const id = origen.puesto.id;
        // Las terminales de viajeros (terminales.js) tienen el tablon grande; los pueblos, alguno suelto.
        const porPueblo = Ajustes.valor(origen.puesto.terminalViajeros ? 'viajeros_por_terminal' : 'viajeros_por_pueblo');
        const todas = e.ofertas[id] || [];
        const lista = todas.filter((o) => o.caduca > ahora);
        if (lista.length !== todas.length) cambio = true;
        const rnd = _rng(_hash(id + ':v:' + Math.floor(ahora / 60000)) ^ e.seq);
        let intentos = 0;
        while (lista.length < porPueblo && intentos++ < porPueblo * 3) {
            const o = _nuevaOferta(mundo, origen, rnd, ahora, !lista.some((x) => x.tranquila));
            if (o) { lista.push(o); cambio = true; }
        }
        e.ofertas[id] = lista;
    }
    for (const [k, l] of Object.entries(e.corredor)) {
        if (!l.length || ahora - l[l.length - 1] > 3600000) { delete e.corredor[k]; cambio = true; }
    }
    if (cambio) guarda();
    return cambio;
}

function ofertas(puestoId) {
    return (_e().ofertas[puestoId] || []).slice();
}

function activosDe(token) {
    return Object.values(_e().activos).filter((c) => c.token === token);
}

function activo(id) {
    return _e().activos[id] || null;
}

function recibosDe(token) {
    return (_e().recibos[token] || []).slice();
}

/** Plazas que ocupan los viajeros de un piloto (los que esperan y los que van a bordo). */
function plazasOcupadas(token) {
    let n = 0;
    for (const c of activosDe(token)) n += c.viajeros.filter((v) => v.estado !== 'bajado').length;
    return n;
}

/** Kg de los viajeros que van a bordo (para el IFCS). */
function kgABordo(token) {
    let kg = 0;
    for (const c of activosDe(token)) for (const v of c.viajeros) if (v.estado === 'a_bordo' || v.estado === 'desembarcando') kg += v.kg;
    return kg;
}

function _aBordo(c) {
    return c.viajeros.filter((v) => v.estado === 'a_bordo');
}

/**
 * Aceptar: `opciones.plazas` = las plazas de la nave. Se cobran la fianza y
 * la tasa de anden de cada viajero.
 */
function acepta(id, ship, opciones = {}, ahora = Date.now()) {
    const e = _e();
    let puestoId = null;
    let o = null;
    for (const [pid, lista] of Object.entries(e.ofertas)) {
        const k = lista.findIndex((x) => x.id === id);
        if (k >= 0) { puestoId = pid; o = lista[k]; break; }
    }
    if (!o) return { ok: false, motivo: 'ya_no_esta' };
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    if ((ship.deuda || 0) > 0) return { ok: false, motivo: 'tienes_deuda' };
    // Los viajes largos (fase 5): reputacion con la empresa y, a otro sistema, la licencia de pasaje
    if (o.licencia && !(Array.isArray(ship.licencias) && ship.licencias.includes(o.licencia))) return { ok: false, motivo: 'sin_licencia' };
    if (o.repMin > 0 && Reputacion.conEmpresa(ship, o.empresaId) < o.repMin) return { ok: false, motivo: 'sin_reputacion', repMin: o.repMin };
    const n = o.viajeros.length;
    const plazas = opciones.plazas ?? Ajustes.valor('viajeros_plazas');
    if (plazasOcupadas(ship.token) + n > plazas) return { ok: false, motivo: 'sin_plazas' };
    const coste = n * (o.fianzaPorPlaza + o.tasaAnden);
    if ((ship.credits || 0) < coste) return { ok: false, motivo: 'sin_creditos' };
    ship.credits = (ship.credits || 0) - coste;
    e.ofertas[puestoId] = e.ofertas[puestoId].filter((x) => x.id !== id);
    const c = Object.assign(o, {
        estado: 'aceptado', token: ship.token, piloto: ship.name || '', aceptado: ahora,
        usadoS: 0, vueloS: 0, muestraS: 0, gSuma: 0, gN: 0,
        parte: { puntos: [], marcas: [] },
        anuncio: { activo: false, hasta: 0, cred: 1, pico: false, n: 0 },
        // Lo que pasa en ruta (fase 4): la peticion en curso (desvio, bajada o urgencia), la
        // ventanilla y el planificador.
        desvio: null,
        ventanilla: null,
        ruta: _rutaNueva(),
        aplauso: false,
        maravillaVista: false, turistaS: 0,
    });
    for (const v of c.viajeros) {
        Object.assign(v, {
            destino: c.destino, destinoNombre: c.destinoNombre, km: c.km,
            confort: 100, perdido: 0, calmaS: 0, lentoS: 0, estado: 'esperando', quejas: 0,
            desviado: false, desvioRechazado: false,
        });
    }
    e.activos[c.id] = c;
    guarda();
    return { ok: true, contrato: c, coste };
}

function _marca(c, tipo, extra = {}) {
    c.parte.marcas.push(Object.assign({ t: Math.round(c.vueloS), tipo }, extra));
    if (c.parte.marcas.length > 200) c.parte.marcas.shift();
}

/**
 * Resta confort a un viajero; si cruza un umbral, una queja. `susto`: un
 * golpe que no se olvida (la curvatura, el aterrizaje duro): baja el techo
 * entero, no solo la mitad como las G del camino.
 */
function _malestar(c, i, m, eventos, susto = false) {
    const v = c.viajeros[i];
    if (!(m > 0) || v.estado !== 'a_bordo') return;
    const antes = v.confort;
    v.confort = Math.max(0, v.confort - m);
    if (susto) v.susto = (v.susto || 0) + m;
    else v.perdido += m;
    v.calmaS = 0;
    sucio = true;
    for (const u of UMBRALES) {
        if (antes > u && v.confort <= u) {
            v.quejas++;
            _marca(c, 'queja', { v: i, nivel: u });
            const lista = (u <= 40 ? FRASES.grave : FRASES.queja)[v.tipo] || FRASES.queja.tolerante;
            eventos.push({ tipo: 'queja', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, nivel: u, texto: _elige(lista) });
        }
    }
}

/** Hasta donde se puede recuperar: lo perdido deja marca (solo vuelve la mitad) y los sustos no vuelven. */
function techo(v) {
    return Math.max(v.confort, 100 - v.perdido * Ajustes.valor('viajeros_marca') - (v.susto || 0));
}

/** Las G que sobran en una muestra del IFCS {ade, lat, ver} (en g). */
function exceso(m) {
    const lat = Math.max(0, Math.abs(m.lat || 0) - Ajustes.valor('viajeros_g_lat'));
    // (respecto a la G de reposo del sitio, `g0`: 1 en el aire, 0 flotando en el vacio)
    const ver = Math.max(0, Math.abs((m.ver ?? 1) - (m.g0 ?? 1)) - Ajustes.valor('viajeros_g_ver'));
    const ade = Math.max(0, Math.abs(m.ade || 0) - Ajustes.valor('viajeros_g_ade'));
    return lat * lat * Ajustes.valor('viajeros_k_lat') + ver * ver * Ajustes.valor('viajeros_k_ver') + ade * ade * Ajustes.valor('viajeros_k_ade');
}

/** Cuanto pesan los golpes con el anuncio en marcha (1 = nada de alivio). */
function _alivio(c) {
    return c.anuncio.activo ? 1 - Ajustes.valor('viajeros_anuncio_alivio') * Math.min(1, c.anuncio.cred) : 1;
}

/**
 * El vuelo de un tick: `muestras` [{ade, lat, ver}] del IFCS, una por
 * subpaso de `h` segundos. Devuelve los eventos (quejas) para el cliente.
 */
function paso(token, muestras, h) {
    const eventos = [];
    for (const c of activosDe(token)) {
        const a = _aBordo(c);
        if (!a.length) continue;
        const alivio = _alivio(c);
        for (const m of muestras) {
            const g = Math.sqrt((m.ade || 0) ** 2 + (m.lat || 0) ** 2 + ((m.ver ?? 1) - 1) ** 2);
            // Para el parte: la media de cada tramo de 2 s (el pico de un subpaso exagera un tiron que ni se nota).
            c.gSuma = (c.gSuma || 0) + g;
            c.gN = (c.gN || 0) + 1;
            const x = exceso(m);
            if (c.anuncio.activo && x > Ajustes.valor('viajeros_pico')) c.anuncio.pico = true;
            if (m.ingr) c.ingravidoS = (c.ingravidoS || 0) + h;
            for (let i = 0; i < c.viajeros.length; i++) {
                const v = c.viajeros[i];
                if (v.estado !== 'a_bordo') continue;
                // La ingravidez (fase 5): al miedoso le marea; al turista le encanta (sin pasar del techo)
                if (m.ingr) {
                    if (v.tipo === 'miedoso') _malestar(c, i, Ajustes.valor('viajeros_ingravidez_miedoso') * h * sensPlaza(v), eventos);
                    else if (v.tipo === 'turista') v.confort = Math.min(techo(v), v.confort + Ajustes.valor('viajeros_ingravidez_turista') * h);
                }
                if (x > 0) {
                    _malestar(c, i, h * sens(v.tipo) * sensPlaza(v) * x * alivio, eventos);
                } else {
                    v.calmaS += h;
                    if (v.calmaS > Ajustes.valor('viajeros_calma_s')) v.confort = Math.min(techo(v), v.confort + Ajustes.valor('viajeros_recupera') * h);
                }
            }
        }
    }
    return eventos;
}

/** Entrar en curvatura: un coste fijo por tipo (la curvatura no pasa por el IFCS). */
function curvatura(token) {
    const eventos = [];
    for (const c of activosDe(token)) {
        const a = _aBordo(c);
        if (!a.length) continue;
        _marca(c, 'curvatura');
        for (let i = 0; i < c.viajeros.length; i++) {
            const v = c.viajeros[i];
            if (v.estado !== 'a_bordo') continue;
            _malestar(c, i, costeCurvatura(v.tipo), eventos, true);
        }
        const v = _elige(a);
        const lista = FRASES.curvatura[v.tipo];
        if (lista) eventos.push({ tipo: 'curvatura', contrato: c.id, v: c.viajeros.indexOf(v), nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(lista) });
    }
    return eventos;
}

/**
 * El salto a otro sistema (fase 5): como la curvatura, un coste fijo por tipo al entrar en el
 * hiperespacio (el apurado lo celebra: no le cuesta). Lo dice uno al azar.
 */
function salto(token) {
    const eventos = [];
    for (const c of activosDe(token)) {
        const a = _aBordo(c);
        if (!a.length) continue;
        _marca(c, 'salto');
        for (let i = 0; i < c.viajeros.length; i++) {
            const v = c.viajeros[i];
            if (v.estado !== 'a_bordo') continue;
            _malestar(c, i, Ajustes.valor('viajeros_salto_' + v.tipo) * sensPlaza(v), eventos, true);
        }
        const v = _elige(a);
        const lista = FRASES.salto[v.tipo];
        if (lista) eventos.push({ tipo: 'salto', contrato: c.id, v: c.viajeros.indexOf(v), nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(lista) });
        sucio = true;
    }
    return eventos;
}

/**
 * La aduana de pasaje (fase 5): en una puerta de alta seguridad, una tasa por viajero a bordo que
 * se apunta en su encargo (se descuenta al cobrar). Sin la licencia de pasaje, el control retiene a
 * los de los encargos a otro sistema: esos encargos fallan (se pierde la fianza). Devuelve
 * { n, tasa, retenidos: [liquidaciones] }.
 */
function aduanaPasaje(token, ship, conLicencia, ahora = Date.now()) {
    let n = 0;
    let tasa = 0;
    const retenidos = [];
    for (const c of activosDe(token).slice()) {
        const a = _aBordo(c);
        if (!a.length) continue;
        if (!conLicencia && c.alcance === 'intersistema') {
            _marca(c, 'aduana_retenidos');
            retenidos.push(liquida(c.id, ship, 'retenido', ahora));
            continue;
        }
        const t = a.length * Ajustes.valor('viajeros_aduana_tasa');
        c.aduana = (c.aduana || 0) + t;
        _marca(c, 'aduana', { n: a.length });
        n += a.length;
        tasa += t;
    }
    if (n || retenidos.length) guarda();
    return { n, tasa, retenidos: retenidos.filter(Boolean) };
}

/** Al tocar suelo, con la velocidad de toque (m/s). */
function aterrizaje(token, impacto) {
    const eventos = [];
    for (const c of activosDe(token)) {
        const a = _aBordo(c);
        if (!a.length) continue;
        if (impacto < Ajustes.valor('viajeros_aterriza_suave')) {
            _marca(c, 'aplauso');
            // El premio, una vez por viaje: aterrizar y despegar no da mas.
            if (!c.aplauso) {
                c.aplauso = true;
                for (const v of a) v.confort = Math.min(100, v.confort + Ajustes.valor('viajeros_aplauso_confort'));
            }
            eventos.push({ tipo: 'aplauso', contrato: c.id, texto: _elige(FRASES.aplauso) });
            continue;
        }
        let m = 0;
        if (impacto > Ajustes.valor('viajeros_aterriza_duro')) m = Ajustes.valor('viajeros_aterriza_duro_coste');
        else if (impacto > Ajustes.valor('viajeros_aterriza_brusco')) m = Ajustes.valor('viajeros_aterriza_brusco_coste');
        if (!m) continue;
        _marca(c, 'aterrizaje_duro', { v: Math.round(impacto * 10) / 10 });
        for (let i = 0; i < c.viajeros.length; i++) _malestar(c, i, m * sens(c.viajeros[i].tipo) * sensPlaza(c.viajeros[i]), eventos, true);
        eventos.push({ tipo: 'aterrizaje_duro', contrato: c.id, texto: _elige(FRASES.aterrizaje_duro) });
    }
    return eventos;
}

// ------------------------------------------------------------ lo que pasa en ruta (fase 4)

function _rutaNueva() {
    return { n: 0, proximoS: Ajustes.valor('viajeros_ruta_primero_s') * (0.5 + _azar()), ventanillaVista: false, bajoS: 0,
        rumor: false, pronosticoHastaS: -1 };
}

/** Los encargos de antes de la fase 4 (con `desvioEn`): su planificador. */
function _ruta(c) {
    if (!c.ruta) {
        c.ruta = _rutaNueva();
        if (c.desvio) c.ruta.n = 1;
        delete c.desvioEn;
    }
    return c.ruta;
}

/** Algo en curso: una peticion sin contestar, la ventanilla o una urgencia de camino. */
function _ocupado(c) {
    return !!((c.desvio && !c.desvio.respondido) || c.ventanilla
        || c.viajeros.some((v) => v.estado === 'a_bordo' && v.urgencia && !v.urgencia.fin));
}

/** ¿Queda poco para aterrizar? (el destino mas cercano de los que van a bordo, a la velocidad de ahora) */
function _alFinal(c, s) {
    if (!s.kmA) return false;
    let km = Infinity;
    for (const v of c.viajeros) {
        if (v.estado !== 'a_bordo') continue;
        const k = s.kmA(v.destino);
        if (k !== null && k !== undefined) km = Math.min(km, k);
    }
    if (km === Infinity) return false;
    if (s.warp) return km < Ajustes.valor('viajeros_ruta_final_km');
    return km < Ajustes.valor('viajeros_ruta_final_km') || km * 1000 / Math.max(30, s.vel || 0) < Ajustes.valor('viajeros_ruta_final_s');
}

/** Los puestos del planeta de la nave con su distancia a ella (km), del mas cercano al mas lejano. */
function _cercanos(s, mundo) {
    if (!s.pos || !mundo) return [];
    const out = [];
    for (const d of mundo.puestos) {
        if (d.planeta.id !== s.pos.planetaId) continue;
        out.push({ d, km: km(s.pos, d.puesto, d.planeta) });
    }
    return out.sort((a, b) => a.km - b.km);
}

/** "Me bajo antes": un pueblo o terminal que pilla de camino a su destino (rodeo pequeño). */
function _peticionBajada(c, a, s, mundo, ahora, eventos) {
    const cand = a.filter((v) => v.destino === c.destino && !v.urgencia);
    if (!cand.length || !s.pos) return false;
    const destino = mundo.puestos.find((x) => x.puesto.id === c.destino);
    if (!destino || destino.planeta.id !== s.pos.planetaId) return false;
    const directo = km(s.pos, destino.puesto, destino.planeta);
    const margen = Ajustes.valor('viajeros_bajada_rodeo');
    const opciones = _cercanos(s, mundo).filter(({ d, km: k }) => d.puesto.id !== c.destino && d.puesto.id !== c.origen
        && k >= Ajustes.valor('viajeros_ruta_final_km') && k < directo
        && k + km(d.puesto, destino.puesto, destino.planeta) <= directo * (1 + margen));
    if (!opciones.length) return false;
    const { d } = opciones[Math.floor(_azar() * opciones.length)];
    const v = cand[Math.floor(_azar() * cand.length)];
    const i = c.viajeros.indexOf(v);
    const origen = mundo.puestos.find((x) => x.puesto.id === c.origen);
    const kmNuevo = origen ? km(origen.puesto, d.puesto, d.planeta) : c.km / 2;
    // Paga lo hecho, con un pico por la molestia.
    const pago = Math.round(v.pago * Math.max(Ajustes.valor('viajeros_bajada_minimo'), Math.min(1, kmNuevo / Math.max(1, c.km)))
        * Ajustes.valor('viajeros_bajada_plus'));
    c.desvio = { clase: 'bajada', v: i, destino: d.puesto.id, destinoNombre: d.puesto.nombre, km: Math.round(kmNuevo * 10) / 10,
        pago, caduca: ahora + DESVIO_ESPERA_S * 1000, respondido: false };
    _marca(c, 'bajada_pide', { v: i });
    eventos.push({ tipo: 'desvio', clase: 'bajada', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo,
        destino: d.puesto.id, destinoNombre: d.puesto.nombre, km: c.desvio.km, pago, antes: v.pago,
        segundos: DESVIO_ESPERA_S, texto: _elige(FRASES.bajada).replace('{destino}', d.puesto.nombre) });
    return true;
}

/** Urgencia medica: al pueblo o terminal mas cercano (todos tienen dispensario), con prisa. */
function _peticionUrgencia(c, a, s, mundo, ahora, eventos) {
    if (!s.pos) return false;
    const cerca = _cercanos(s, mundo).filter(({ km: k }) => k >= 0.3 && k <= Ajustes.valor('viajeros_urgencia_km'));
    if (!cerca.length) return false;
    const { d, km: k } = cerca[0];
    const v = a[Math.floor(_azar() * a.length)];
    const i = c.viajeros.indexOf(v);
    // El plazo: lo que se tarda a la velocidad de referencia, con margen.
    const plazoS = Math.round(Ajustes.valor('viajeros_urgencia_base_s') + k * 1000 / Ajustes.valor('viajeros_urgencia_vel') * 1.5);
    c.desvio = { clase: 'urgencia', v: i, destino: d.puesto.id, destinoNombre: d.puesto.nombre, km: Math.round(k * 10) / 10,
        pago: Math.round(Ajustes.valor('viajeros_urgencia_pago')), plazoS, caduca: ahora + DESVIO_ESPERA_S * 1000, respondido: false };
    _marca(c, 'urgencia', { v: i });
    eventos.push({ tipo: 'desvio', clase: 'urgencia', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo,
        destino: d.puesto.id, destinoNombre: d.puesto.nombre, km: c.desvio.km, pago: c.desvio.pago, antes: v.pago, plazoS,
        segundos: DESVIO_ESPERA_S, texto: _elige(FRASES.urgencia) });
    return true;
}

/** El desvio de siempre (fase 1): otro pueblo a una distancia parecida, pagando mas. */
function _peticionDesvio(c, a, s, mundo, ahora, eventos) {
    const cand = a.filter((v) => v.destino === c.destino && v.tipo !== 'apurado' && !v.urgencia);
    const nuevo = cand.length ? _destinoDesvio(c, mundo) : null;
    if (!nuevo) return false;
    const v = cand[Math.floor(_azar() * cand.length)];
    const i = c.viajeros.indexOf(v);
    const pago = Math.round(_tarifa(v.tipo, pagoDe(nuevo.km)) * Ajustes.valor('viajeros_desvio_plus'));
    c.desvio = { clase: 'desvio', v: i, destino: nuevo.d.puesto.id, destinoNombre: nuevo.d.puesto.nombre, km: Math.round(nuevo.km * 10) / 10,
        pago, caduca: ahora + DESVIO_ESPERA_S * 1000, respondido: false };
    _marca(c, 'desvio', { v: i });
    eventos.push({ tipo: 'desvio', clase: 'desvio', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo,
        destino: c.desvio.destino, destinoNombre: c.desvio.destinoNombre, km: c.desvio.km, pago, antes: v.pago,
        segundos: DESVIO_ESPERA_S, texto: _elige(FRASES.desvio).replace('{destino}', nuevo.d.puesto.nombre) });
    return true;
}

/** Una ocasion del planificador: urgencia (rara), bajada o desvio, o nada. */
function _sorteaPeticion(c, a, s, mundo, ahora, eventos) {
    const pu = Ajustes.valor('viajeros_prob_urgencia');
    const pb = Ajustes.valor('viajeros_prob_bajada');
    const pd = Ajustes.valor('viajeros_prob_desvio');
    const r = _azar();
    if (r < pu) return _peticionUrgencia(c, a, s, mundo, ahora, eventos);
    if (r < pu + pb) return _peticionBajada(c, a, s, mundo, ahora, eventos);
    if (r < pu + pb + pd) return _peticionDesvio(c, a, s, mundo, ahora, eventos);
    return false;
}

/** Un viajero charlatan cuenta el rumor `r` (de juego/viajeros.js: clase, lugar, zona). */
function _cuentaRumor(c, a, r, eventos) {
    if (!r) return false;
    const cand = a.filter((v) => v.tipo === 'tolerante' || v.tipo === 'turista');
    const v = (cand.length ? cand : a)[Math.floor(_azar() * (cand.length || a.length))];
    const lista = FRASES.rumor[r.clase] || FRASES.rumor.ruina;
    _marca(c, 'rumor', { v: c.viajeros.indexOf(v) });
    eventos.push({ tipo: 'rumor', contrato: c.id, v: c.viajeros.indexOf(v), nombre: v.nombre, viajeroTipo: v.tipo,
        clase: r.clase, rumor: r, texto: _elige(lista).replace('{lugar}', r.lugar || 'por aquí cerca') });
    return true;
}

/**
 * SOLO BANCOS (c_viajeros_prueba): abre ya lo que pasa en ruta `que` (ventanilla, urgencia,
 * bajada, desvio, rumor, pronostico) en el primer encargo con gente a bordo, sin esperar a su
 * ocasion. `s` como en tick (pos, kmA, rumor) y `s.lado` para la ventanilla.
 */
function _fuerza(token, que, s, mundo, ahora = Date.now()) {
    const eventos = [];
    for (const c of activosDe(token)) {
        const a = _aBordo(c);
        if (!a.length) continue;
        _ruta(c);
        if (que === 'ventanilla') _abreVentanilla(c, a, { nombre: '', lado: s.lado || 'babor' }, eventos);
        else if (que === 'urgencia') _peticionUrgencia(c, a, s, mundo, ahora, eventos);
        else if (que === 'bajada') _peticionBajada(c, a, s, mundo, ahora, eventos);
        else if (que === 'desvio') _peticionDesvio(c, a, s, mundo, ahora, eventos);
        else if (que === 'rumor') _cuentaRumor(c, a, s.rumor ? s.rumor() : null, eventos);
        else if (que === 'pronostico') eventos.push(...pronostico(token, 40, 8));
        guarda();
        break;
    }
    return eventos;
}

/** Los turistas (y algun curioso) se juntan en la ventanilla del lado de la vista. */
function _abreVentanilla(c, a, vista, eventos) {
    const vs = [];
    for (const v of a) {
        if (v.urgencia && !v.urgencia.fin) continue;
        if (v.tipo === 'turista' || (v.tipo !== 'miedoso' && _azar() < Ajustes.valor('viajeros_ventanilla_curioso'))) vs.push(c.viajeros.indexOf(v));
    }
    if (!vs.length) return false;
    const kg = vs.reduce((t, i) => t + (c.viajeros[i].kg || Ajustes.valor('viajeros_kg')), 0);
    c.ventanilla = { lado: vista.lado === 'estribor' ? 'estribor' : 'babor', vs, kg, nombre: vista.nombre || '',
        desdeS: c.vueloS, hastaS: c.vueloS + Ajustes.valor('viajeros_ventanilla_s'), miedo: false };
    _marca(c, 'ventanilla', { lado: c.ventanilla.lado });
    sucio = true;
    const v = c.viajeros[vs[0]];
    eventos.push({ tipo: 'ventanilla', contrato: c.id, lado: c.ventanilla.lado, nombres: vs.map((i) => c.viajeros[i].nombre),
        vista: c.ventanilla.nombre, v: vs[0], nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.ventanilla) });
    return true;
}

/** Vuelven a sus asientos: `corta` si se les llama antes de la foto. */
function _cierraVentanilla(c, eventos, llamados) {
    const w = c.ventanilla;
    if (!w) return;
    c.ventanilla = null;
    sucio = true;
    const dur = c.vueloS - w.desdeS;
    const corta = llamados && dur < Ajustes.valor('viajeros_ventanilla_min_s');
    for (const i of w.vs) {
        const v = c.viajeros[i];
        if (!v || v.estado !== 'a_bordo') continue;
        if (corta && v.tipo === 'turista') _malestar(c, i, Ajustes.valor('viajeros_ventanilla_corta_coste'), eventos);
        else if (!llamados && v.tipo === 'turista') v.confort = Math.min(100, v.confort + Ajustes.valor('viajeros_ventanilla_gusto'));
    }
    _marca(c, llamados ? 'ventanilla_vuelven' : 'ventanilla_fin');
    const v = c.viajeros[w.vs[0]];
    eventos.push({ tipo: llamados ? 'ventanilla_vuelven' : 'ventanilla_fin', contrato: c.id, corta, v: w.vs[0], nombre: v ? v.nombre : '',
        viajeroTipo: v ? v.tipo : '', texto: _elige(llamados ? (corta ? FRASES.ventanilla_corta : FRASES.ventanilla_vuelve) : FRASES.ventanilla_fin) });
}

/**
 * "Vuelvan a sus asientos" (la tecla del anuncio con alguien en la ventanilla). Devuelve los
 * eventos, o null si no habia nadie levantado (entonces la tecla es el anuncio de siempre).
 */
function vuelvanAsientos(token) {
    let eventos = null;
    for (const c of activosDe(token)) {
        if (!c.ventanilla) continue;
        eventos = eventos || [];
        _cierraVentanilla(c, eventos, true);
    }
    if (eventos) guarda();
    return eventos;
}

/**
 * Lo que tuerce la nave la gente en la ventanilla: { lado, d } con `d` la sustentacion que
 * "pierde" ese lado (0..tope), o null. Va a fxIFCS (alaB/alaE) en juego/vuelo.js.
 */
function ladeo(token) {
    let kgB = 0, kgE = 0;
    for (const c of activosDe(token)) {
        if (!c.ventanilla) continue;
        if (c.ventanilla.lado === 'estribor') kgE += c.ventanilla.kg; else kgB += c.ventanilla.kg;
    }
    const neto = kgB - kgE;
    if (Math.abs(neto) < 1) return null;
    const d = Math.min(Ajustes.valor('viajeros_ventanilla_tope'), Math.abs(neto) * Ajustes.valor('viajeros_ventanilla_k'));
    return { lado: neto > 0 ? 'babor' : 'estribor', d: Math.round(d * 10000) / 10000, kg: Math.abs(neto) };
}

/**
 * El pronostico (juego/viajeros.js): rachas fuertes dentro de `segundos`. Se apunta en el parte
 * y vale para un rato (no se repite el aviso por la misma zona). Devuelve los eventos.
 */
function pronostico(token, segundos, fuerza) {
    const eventos = [];
    for (const c of activosDe(token)) {
        if (!_aBordo(c).length) continue;
        const r = _ruta(c);
        if (r.pronosticoHastaS > c.vueloS) continue;
        r.pronosticoHastaS = c.vueloS + segundos + Ajustes.valor('viajeros_pronostico_repite_s');
        _marca(c, 'pronostico', { s: Math.round(segundos) });
        eventos.push({ tipo: 'pronostico', contrato: c.id, segundos: Math.round(segundos), fuerza: Math.round(fuerza * 10) / 10 });
        sucio = true;
    }
    return eventos;
}

/** "Abrochense": amortigua los golpes un rato. Devuelve la credibilidad, o null si no hay a quien avisar. */
function anuncia(token, ahora = Date.now()) {
    let cred = null;
    for (const c of activosDe(token)) {
        if (!_aBordo(c).length) continue;
        if (c.anuncio.activo) { cred = c.anuncio.cred; continue; }
        c.anuncio.activo = true;
        c.anuncio.pico = false;
        c.anuncio.n++;
        c.anuncio.hasta = ahora + Ajustes.valor('viajeros_anuncio_s') * Math.min(1, c.anuncio.cred) * 1000;
        _marca(c, 'anuncio');
        cred = c.anuncio.cred;
        sucio = true;
    }
    if (sucio) guarda();
    return cred;
}

/** Un destino nuevo para el desvio: otro pueblo del planeta a una distancia parecida. */
function _destinoDesvio(c, mundo) {
    const origen = mundo.puestos.find((x) => x.puesto.id === c.origen);
    if (!origen) return null;
    const margen = Ajustes.valor('viajeros_desvio_margen');
    const cand = [];
    for (const d of mundo.puestos) {
        if (d.planeta.id !== origen.planeta.id || d.puesto.id === c.origen || d.puesto.id === c.destino) continue;
        const k = km(origen.puesto, d.puesto, origen.planeta);
        if (k >= c.km * (1 - margen) && k <= c.km * (1 + margen) && k >= Ajustes.valor('viajeros_km_min')) cand.push({ d, km: k });
    }
    return cand.length ? _elige(cand) : null;
}

/**
 * El reloj de un segundo, por piloto. `s`: { volando, warp, alt, vel,
 * cerca(maravilla) -> bool }. Muestrea el parte de vuelo, cierra el anuncio,
 * mira al turista y al apurado y quiza propone el desvio.
 */
function tick(token, s, dt, mundo, ahora = Date.now()) {
    const eventos = [];
    for (const c of activosDe(token)) {
        const a = _aBordo(c);
        if (!a.length) continue;
        sucio = true;
        // El anuncio se cierra: si no llego ningun golpe, el siguiente vale menos.
        if (c.anuncio.activo && ahora >= c.anuncio.hasta) {
            c.anuncio.activo = false;
            c.anuncio.cred = Math.max(Ajustes.valor('viajeros_cred_min'), Math.min(1.2,
                c.anuncio.cred + (c.anuncio.pico ? Ajustes.valor('viajeros_cred_sube') : -Ajustes.valor('viajeros_cred_baja'))));
            eventos.push({ tipo: 'anuncio_fin', contrato: c.id, util: c.anuncio.pico, cred: Math.round(c.anuncio.cred * 100) / 100 });
        }
        if (c.desvio && !c.desvio.respondido && ahora >= c.desvio.caduca) eventos.push(...respondeDesvio(token, c.id, false));
        const ruta = _ruta(c);
        // La urgencia que no llega a tiempo
        for (let i = 0; i < c.viajeros.length; i++) {
            const v = c.viajeros[i];
            if (v.estado !== 'a_bordo' || !v.urgencia || v.urgencia.fin || c.usadoS <= v.urgencia.hastaS) continue;
            v.urgencia.fin = true;
            v.urgencia.tarde = true;
            _marca(c, 'urgencia_tarde', { v: i });
            eventos.push({ tipo: 'urgencia_tarde', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.urgencia_tarde) });
        }
        if (!s.volando) {
            // Posados, nadie sigue en la ventanilla
            if (c.ventanilla) _cierraVentanilla(c, eventos, false);
            continue;
        }
        c.vueloS += dt;
        c.muestraS += dt;
        if (c.muestraS >= MUESTRA_S) {
            c.muestraS = 0;
            const g = c.gN ? c.gSuma / c.gN : 0;
            c.parte.puntos.push({ t: Math.round(c.vueloS), g: Math.round(g * 100) / 100, alt: Math.round(s.alt || 0),
                v: Math.round(s.vel || 0), w: s.warp ? 1 : 0 });
            c.gSuma = 0;
            c.gN = 0;
            // Sin pasarse: se quita uno de cada dos de la primera mitad.
            if (c.parte.puntos.length > PARTE_MAX) c.parte.puntos = c.parte.puntos.filter((p, k) => k >= PARTE_MAX / 2 || k % 2 === 0);
        }
        // El apurado y la lentitud.
        for (let i = 0; i < c.viajeros.length; i++) {
            const v = c.viajeros[i];
            if (v.estado !== 'a_bordo' || v.tipo !== 'apurado') continue;
            if (!s.warp && (s.vel || 0) < Ajustes.valor('viajeros_lento_vel')) {
                v.lentoS += dt;
                if (v.lentoS >= Ajustes.valor('viajeros_lento_s')) {
                    v.lentoS = 0;
                    _marca(c, 'lento', { v: i });
                    _malestar(c, i, Ajustes.valor('viajeros_lento_coste'), eventos);
                    eventos.push({ tipo: 'lento', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.lento) });
                }
            } else {
                v.lentoS = 0;
            }
        }
        // El turista y su maravilla: bajo, despacio y cerca, un rato.
        if (c.maravilla && !c.maravillaVista && a.some((v) => v.tipo === 'turista')) {
            if (!s.warp && s.cerca && s.cerca(c.maravilla) && (s.alt || 0) < Ajustes.valor('viajeros_maravilla_alt')
                && (s.vel || 0) < Ajustes.valor('viajeros_maravilla_vel')) {
                c.turistaS += dt;
                if (c.turistaS >= Ajustes.valor('viajeros_maravilla_s')) {
                    c.maravillaVista = true;
                    _marca(c, 'maravilla');
                    eventos.push({ tipo: 'maravilla', contrato: c.id, texto: _elige(FRASES.maravilla), maravilla: c.maravilla.nombre });
                }
            }
        }
        // La ventanilla en curso: el miedoso sufre mientras la nave va ladeada; se acaba sola.
        if (c.ventanilla) {
            const w = c.ventanilla;
            for (let i = 0; i < c.viajeros.length; i++) {
                const v = c.viajeros[i];
                if (v.estado !== 'a_bordo' || v.tipo !== 'miedoso') continue;
                _malestar(c, i, Ajustes.valor('viajeros_ventanilla_miedo') * dt * sensPlaza(v), eventos);
                if (!w.miedo) {
                    w.miedo = true;
                    eventos.push({ tipo: 'ventanilla_miedo', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.ventanilla_miedo) });
                }
            }
            if (s.warp || c.vueloS >= w.hastaS) _cierraVentanilla(c, eventos, false);
        }
        const final = _alFinal(c, s);
        // La vista que saca a los turistas a la ventanilla: una maravilla cerca, o volar bajo y despacio un rato.
        let vista = s.vista || null;
        if (!s.warp && (s.alt || 0) < Ajustes.valor('viajeros_ventanilla_alt') && (s.vel || 0) < Ajustes.valor('viajeros_ventanilla_vel')) ruta.bajoS += dt;
        else ruta.bajoS = 0;
        if (!vista && ruta.bajoS >= Ajustes.valor('viajeros_ventanilla_bajo_s')) vista = { nombre: '', lado: _azar() < 0.5 ? 'babor' : 'estribor' };
        if (vista && !ruta.ventanillaVista && !s.warp && !final && !_ocupado(c) && ruta.n < Ajustes.valor('viajeros_ruta_max')) {
            ruta.ventanillaVista = true;
            if (_azar() < Ajustes.valor('viajeros_prob_ventanilla') && _abreVentanilla(c, a, vista, eventos)) ruta.n++;
        }
        // Las peticiones (desvio, bajada, urgencia): de una en una, con vuelo por delante.
        if (mundo && !_ocupado(c) && !final && ruta.n < Ajustes.valor('viajeros_ruta_max') && c.vueloS >= ruta.proximoS) {
            ruta.proximoS = c.vueloS + Ajustes.valor('viajeros_ruta_espera_s') * (1 + _azar());
            if (_sorteaPeticion(c, a, s, mundo, ahora, eventos)) ruta.n++;
        }
        // El rumor: si el viaje va tranquilo, alguien charla (no cuenta como evento: no hay que decidir nada).
        if (!ruta.rumor && s.rumor && c.vueloS >= Ajustes.valor('viajeros_rumor_tras_s') && !_ocupado(c)) {
            const media = a.reduce((t, v) => t + v.confort, 0) / a.length;
            if (media >= Ajustes.valor('viajeros_rumor_confort') && _azar() < Ajustes.valor('viajeros_rumor_prob') * dt) {
                ruta.rumor = true;
                _cuentaRumor(c, a, s.rumor(), eventos);
            }
        }
    }
    return eventos;
}

/** El piloto acepta o rechaza el desvio. */
function respondeDesvio(token, id, acepta) {
    const c = activo(id);
    const eventos = [];
    if (!c || c.token !== token || !c.desvio || c.desvio.respondido) return eventos;
    const d = c.desvio;
    d.respondido = true;
    d.aceptado = !!acepta;
    const v = c.viajeros[d.v];
    if (!v || v.estado !== 'a_bordo') return eventos;
    const clase = d.clase || 'desvio';
    if (clase === 'bajada') {
        if (acepta) {
            v.destino = d.destino;
            v.destinoNombre = d.destinoNombre;
            v.km = d.km;
            v.pago = d.pago;
            v.bajaAntes = true;
            _marca(c, 'bajada_si', { v: d.v });
            eventos.push({ tipo: 'desvio_si', clase, contrato: c.id, v: d.v, nombre: v.nombre, destinoNombre: d.destinoNombre });
        } else {
            v.bajadaRechazada = true;
            _marca(c, 'bajada_no', { v: d.v });
            _malestar(c, d.v, Ajustes.valor('viajeros_bajada_no_coste'), eventos);
            eventos.push({ tipo: 'desvio_no', clase, contrato: c.id, v: d.v, nombre: v.nombre, texto: _elige(FRASES.bajada_no) });
        }
        guarda();
        return eventos;
    }
    if (clase === 'urgencia') {
        if (acepta) {
            v.destino = d.destino;
            v.destinoNombre = d.destinoNombre;
            v.km = d.km;
            v.urgencia = { hastaS: c.usadoS + d.plazoS, pago: d.pago, fin: false };
            // El rodeo: el plazo de todos se alarga, y al apurado no le hace gracia.
            const extra = Ajustes.valor('viajeros_urgencia_plazo_extra');
            c.plazoS += extra;
            for (let i = 0; i < c.viajeros.length; i++) {
                const o = c.viajeros[i];
                if (o.plazoV) o.plazoV += extra;
                if (i !== d.v && o.estado === 'a_bordo' && o.tipo === 'apurado') _malestar(c, i, Ajustes.valor('viajeros_urgencia_apurado_coste'), eventos);
            }
            _marca(c, 'urgencia_si', { v: d.v });
            const otros = c.viajeros.filter((o, i) => i !== d.v && o.estado === 'a_bordo');
            const o = otros.length ? otros[Math.floor(_azar() * otros.length)] : null;
            eventos.push({ tipo: 'desvio_si', clase, contrato: c.id, v: d.v, nombre: v.nombre, destinoNombre: d.destinoNombre, plazoS: d.plazoS,
                otro: o ? { v: c.viajeros.indexOf(o), nombre: o.nombre, viajeroTipo: o.tipo, texto: _elige(FRASES.urgencia_otros[o.tipo] || FRASES.urgencia_otros.tolerante) } : null });
        } else {
            v.urgenciaRechazada = true;
            _marca(c, 'urgencia_no', { v: d.v });
            _malestar(c, d.v, Ajustes.valor('viajeros_urgencia_no_coste') * 3, eventos, true);
            for (let i = 0; i < c.viajeros.length; i++) if (i !== d.v) _malestar(c, i, Ajustes.valor('viajeros_urgencia_no_coste'), eventos, true);
            eventos.push({ tipo: 'desvio_no', clase, contrato: c.id, v: d.v, nombre: v.nombre, texto: _elige(FRASES.urgencia_no) });
        }
        guarda();
        return eventos;
    }
    if (acepta) {
        v.destino = d.destino;
        v.destinoNombre = d.destinoNombre;
        v.km = d.km;
        v.pago = d.pago;
        v.desviado = true;
        _marca(c, 'desvio_si', { v: d.v });
        eventos.push({ tipo: 'desvio_si', contrato: c.id, v: d.v, nombre: v.nombre, destinoNombre: d.destinoNombre });
    } else {
        v.desvioRechazado = true;
        _marca(c, 'desvio_no', { v: d.v });
        _malestar(c, d.v, Ajustes.valor('viajeros_desvio_no_coste'), eventos);
        eventos.push({ tipo: 'desvio_no', contrato: c.id, v: d.v, nombre: v.nombre, texto: _elige(FRASES.desvio_no) });
    }
    guarda();
    return eventos;
}

// ------------------------------------------------------------ andar (fase 3, docs/pasajeros_fase3.md)
//
// Con `opciones.andando` el embarque y el desembarque llevan su tiempo: cada viajero sale de la fila
// (uno cada `viajeros_fila_sep_s`), anda el tramo de fuera hasta el pie de la rampa, la rampa y el
// camino de dentro hasta su asiento (camino_nave.js, en `opciones.caminos` por plaza) y se sienta.
// Al bajar: se levanta, anda el camino al reves, la rampa y se aleja. `v.anda` lleva los tiempos
// (ms del reloj del servidor) y el camino: el cliente coloca a cada uno por el tiempo que lleva.
// Sin `andando` (los bancos de antes) todo es al instante, como en la fase 2.

function _fila(token) {
    let k = 0;
    for (const c of activosDe(token)) for (const v of c.viajeros) if (v.estado === 'embarcando' || v.estado === 'desembarcando') k++;
    return k;
}

/**
 * La nave esta posada en `puestoId`: suben los que esperan alli, cada uno a una plaza libre de
 * `plazas` (DecoNave.plazasDe, en orden: los de un encargo quedan juntos). Sin plaza libre, no
 * sube. Devuelve cuantos empiezan a subir (o suben, sin `andando`).
 */
function embarca(token, puestoId, plazas = null, opciones = {}) {
    let n = 0;
    const ocupadas = new Set(plazasTomadas(token));
    const libres = plazas ? plazas.filter((p) => !ocupadas.has(p.id)) : null;
    const ahora = opciones.ahora || Date.now();
    let k = opciones.andando ? _fila(token) : 0;
    const vel = Ajustes.valor('viajeros_andar_vel');
    for (const c of activosDe(token)) {
        if (c.origen !== puestoId) continue;
        let m = 0;
        for (const v of c.viajeros) {
            if (v.estado !== 'esperando') continue;
            if (libres) {
                const p = libres.shift();
                if (!p) break;
                v.plaza = p.id;
                v.clase = p.clase;
            }
            const camino = opciones.andando && v.plaza && opciones.caminos ? opciones.caminos[v.plaza] : null;
            if (camino) {
                // En una terminal (opciones.banco) esperan sentados en los bancos: primero se levantan
                // y el tramo de fuera es mas largo (del banco a la rampa).
                const banco = !!opciones.banco;
                const t0 = ahora + k * Ajustes.valor('viajeros_fila_sep_s') * 1000 + (banco ? Ajustes.valor('viajeros_levantarse_s') * 1000 : 0);
                const fuera = Ajustes.valor(banco ? 'viajeros_terminal_fila_m' : 'viajeros_fila_m') + k * Ajustes.valor('viajeros_fila_hueco');
                const rampa = Ajustes.valor('viajeros_rampa_m');
                const dentro = _largo(camino);
                v.anda = { sube: true, k, banco, desdeMs: t0, fuera, rampa, camino,
                    dentroMs: Math.round(t0 + (fuera + rampa) / vel * 1000),
                    hastaMs: Math.round(t0 + ((fuera + rampa + dentro) / vel + Ajustes.valor('viajeros_sentarse_s')) * 1000) };
                v.estado = 'embarcando';
                k++;
            } else {
                v.estado = 'a_bordo';
            }
            n++; m++;
        }
        if (m) _marca(c, 'embarque');
    }
    if (n) guarda();
    return n;
}

function _largo(c) {
    let s = 0;
    for (let j = 1; j < (c || []).length; j++) s += Math.hypot(c[j][0] - c[j - 1][0], c[j][1] - c[j - 1][1]);
    return s;
}

/** Baja `v` de verdad (el desembarque acabado): la urgencia que llega, su tiempo. */
function _bajaYa(c, v, bajados) {
    v.estado = 'bajado';
    v.bajadoS = c.usadoS;
    delete v.anda;
    let urgencia = null;
    if (v.urgencia && !v.urgencia.fin) {
        v.urgencia.fin = true;
        v.urgencia.ok = true;
        urgencia = _elige(FRASES.urgencia_ok);
    }
    bajados.push({ contrato: c.id, nombre: v.nombre, urgencia });
}

/**
 * El reloj de los que andan (cada segundo, desde juego/viajeros.js). `posadoEn`: el puesto donde
 * esta posada la nave, o null. Acaban de subir o de bajar los que llegan a su hora; y si la nave
 * despega a medias: los de fuera se quedan en el anden (esperando) y los de dentro se sientan de
 * golpe (susto) o vuelven a su asiento. Devuelve { eventos, bajados, liquidados }.
 */
function andando(token, ship, posadoEn, ahora = Date.now()) {
    const eventos = [];
    const bajados = [];
    const liquidados = [];
    let cambio = false;
    for (const c of activosDe(token)) {
        let bajo = false;
        for (let i = 0; i < c.viajeros.length; i++) {
            const v = c.viajeros[i];
            if (v.estado === 'embarcando') {
                if (posadoEn !== c.origen) {
                    cambio = true;
                    if (ahora < v.anda.dentroMs) {
                        // Aun fuera: se queda en el anden
                        v.estado = 'esperando';
                        delete v.plaza;
                        delete v.anda;
                        _marca(c, 'se_queda', { v: i });
                        eventos.push({ tipo: 'se_queda', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.se_queda) });
                    } else {
                        // Dentro y de pie: se sienta como puede
                        v.estado = 'a_bordo';
                        delete v.anda;
                        _marca(c, 'de_pie', { v: i });
                        _malestar(c, i, Ajustes.valor('viajeros_de_pie_susto') * sens(v.tipo), eventos, true);
                        eventos.push({ tipo: 'de_pie', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.de_pie) });
                    }
                } else if (ahora >= v.anda.hastaMs) {
                    v.estado = 'a_bordo';
                    delete v.anda;
                    cambio = true;
                    eventos.push({ tipo: 'sentado', contrato: c.id, v: i, nombre: v.nombre });
                }
            } else if (v.estado === 'desembarcando') {
                if (posadoEn !== v.destino) {
                    cambio = true;
                    if (ahora < v.anda.sueltaMs) {
                        // Aun dentro: vuelve a su asiento, de mala gana
                        v.estado = 'a_bordo';
                        delete v.anda;
                        _malestar(c, i, Ajustes.valor('viajeros_de_pie_susto') * 0.5, eventos);
                        eventos.push({ tipo: 'vuelve_asiento', contrato: c.id, v: i, nombre: v.nombre, viajeroTipo: v.tipo, texto: _elige(FRASES.vuelve_asiento) });
                    } else {
                        _bajaYa(c, v, bajados);
                        bajo = true;
                    }
                } else if (ahora >= v.anda.hastaMs) {
                    _bajaYa(c, v, bajados);
                    bajo = true;
                    cambio = true;
                }
            }
        }
        if (bajo) _marca(c, 'bajada');
        if (bajo && c.viajeros.every((v) => v.estado === 'bajado')) liquidados.push(liquida(c.id, ship, 'entregado', ahora));
    }
    if (cambio) guarda();
    return { eventos, bajados, liquidados: liquidados.filter(Boolean) };
}

/**
 * La nave se posa en `puestoId`: bajan los que van alli. Un contrato cuyos
 * viajeros han bajado todos se liquida. Devuelve { bajados, liquidados }.
 */
/** Las plazas con alguien sentado: ["<pieza>:<n>"]. */
function plazasTomadas(token) {
    const out = [];
    for (const c of activosDe(token)) {
        for (const v of c.viajeros) {
            if ((v.estado === 'a_bordo' || v.estado === 'embarcando' || v.estado === 'desembarcando') && v.plaza) out.push(v.plaza);
        }
    }
    return out;
}

/** Las piezas de asiento con alguien sentado (no se quitan ni se mueven). */
function piezasOcupadas(token) {
    return new Set(plazasTomadas(token).map((p) => p.split(':')[0]));
}

/**
 * La nave se posa en `puestoId`: bajan los que van alli. Sin `opciones.andando`, al instante (y un
 * contrato con todos abajo se liquida); con el, empiezan a bajar andando (andando() los acaba).
 * Devuelve { bajados, liquidados, empiezan }.
 */
function desembarca(token, puestoId, ship, ahora = Date.now(), opciones = {}) {
    const bajados = [];
    const liquidados = [];
    let empiezan = 0;
    let k = opciones.andando ? _fila(token) : 0;
    const vel = Ajustes.valor('viajeros_andar_vel');
    for (const c of activosDe(token)) {
        let alguno = false;
        for (const v of c.viajeros) {
            if (v.estado !== 'a_bordo' || v.destino !== puestoId) continue;
            const camino = opciones.andando && v.plaza && opciones.caminos ? opciones.caminos[v.plaza] : null;
            if (camino) {
                const t0 = ahora + k * Ajustes.valor('viajeros_fila_sep_s') * 1000;
                const lev = Ajustes.valor('viajeros_levantarse_s');
                const fuera = Ajustes.valor('viajeros_fila_m') + k * Ajustes.valor('viajeros_fila_hueco');
                const rampa = Ajustes.valor('viajeros_rampa_m');
                const dentro = _largo(camino);
                v.anda = { sube: false, k, desdeMs: t0, fuera, rampa, camino,
                    sueltaMs: Math.round(t0 + (lev + dentro / vel) * 1000),
                    hastaMs: Math.round(t0 + (lev + (dentro + rampa + fuera) / vel) * 1000) };
                v.estado = 'desembarcando';
                k++;
                empiezan++;
                continue;
            }
            _bajaYa(c, v, bajados);
            alguno = true;
        }
        if (alguno) _marca(c, 'bajada');
        if (alguno && c.viajeros.every((v) => v.estado === 'bajado')) liquidados.push(liquida(c.id, ship, 'entregado', ahora));
    }
    if (bajados.length || empiezan) guarda();
    return { bajados, liquidados: liquidados.filter(Boolean), empiezan };
}

/** Suma tiempo de conexion a los encargos de viajeros de un piloto. */
function sumaTiempo(token, segundos) {
    let alguno = false;
    for (const c of activosDe(token)) { c.usadoS += segundos; alguno = true; }
    return alguno;
}

/** Estrellas (1-5) de un viajero: su confort, mas o menos uno por su deseo. */
function estrellas(confort, deseo) {
    const base = Math.max(1, Math.min(5, Math.round(confort / 20)));
    return Math.max(1, Math.min(5, base + (deseo === true ? 1 : (deseo === false ? -1 : 0))));
}

/** ¿Se cumplio el deseo? true / false, o null (el tolerante no pide nada). */
function deseoCumplido(c, v) {
    if (v.tipo === 'apurado') return (v.bajadoS ?? c.usadoS) <= v.plazoV;
    if (v.tipo === 'miedoso') return v.confort >= Ajustes.valor('viajeros_miedoso_ok');
    if (v.tipo === 'turista') return !!c.maravillaVista;
    return null;
}

function factorConfort(confort) {
    if (confort >= 90) return 1.15;
    if (confort >= 70) return 1.0;
    if (confort >= 50) return 0.8;
    return 0.5;
}

function _guardaRecibo(e, token, recibo) {
    const lista = e.recibos[token] || (e.recibos[token] = []);
    lista.unshift(recibo);
    if (lista.length > RECIBOS_MAX) lista.length = RECIBOS_MAX;
    for (let k = RECIBOS_CON_PARTE; k < lista.length; k++) delete lista[k].parte;
}

/**
 * Cierra un encargo: 'entregado' (bajaron todos), 'fallido' (vencido, nave
 * destruida). Paga cada viajero por su confort, su plazo y su deseo; la
 * fianza vuelve si se entrego.
 */
function liquida(id, ship, motivo = 'entregado', ahora = Date.now()) {
    const e = _e();
    const c = e.activos[id];
    if (!c) return null;
    const lineas = [];
    let total = 0;
    let rep = 0;
    const linea = (concepto, importe, extra = {}) => {
        importe = Math.round(importe);
        lineas.push(Object.assign({ concepto, importe }, extra));
        total += importe;
    };
    const resenas = [];
    const entregado = motivo === 'entregado';
    for (let i = 0; i < c.viajeros.length; i++) {
        const v = c.viajeros[i];
        const llego = entregado && v.estado === 'bajado';
        if (!llego) {
            resenas.push({ nombre: v.nombre, tipo: v.tipo, estrellas: 1, confort: Math.round(v.confort), pago: 0,
                texto: 'No llegué a destino.' });
            rep -= 3;
            continue;
        }
        const deseo = deseoCumplido(c, v);
        const t = v.bajadoS ?? c.usadoS;
        let pago = v.pago * factorConfort(v.confort) * tarifaPlaza(v);
        const partes = [];
        if (clase(v) === 'acolchada') partes.push('butaca acolchada');
        if (v.confort >= 90) partes.push('viaje cómodo');
        else if (v.confort < 50) partes.push('viaje muy incómodo');
        if (deseo === true) { pago += v.pago * plusDeseo(v.tipo); partes.push(TIPOS[v.tipo].deseo.toLowerCase() + ': cumplido'); }
        if (deseo === false) partes.push(TIPOS[v.tipo].deseo.toLowerCase() + ': no');
        if (t > c.plazoS) {
            const f = Math.min(0.5, (t - c.plazoS) / c.plazoS);
            pago -= v.pago * f;
            partes.push(`fuera de plazo (${Math.round((t - c.plazoS) / 60)} min)`);
            rep -= 1;
        }
        if (v.desviado) partes.push('desvío a ' + v.destinoNombre);
        if (v.bajaAntes) partes.push('se bajó en ' + v.destinoNombre);
        let est = estrellas(v.confort, deseo);
        if (v.urgencia && v.urgencia.ok) {
            pago += v.urgencia.pago;
            partes.push('urgencia atendida a tiempo');
            rep += Ajustes.valor('viajeros_urgencia_rep');
            est = Math.max(est, 4);
        } else if (v.urgencia && v.urgencia.tarde) {
            partes.push('urgencia: llegó tarde');
            est = Math.min(est, 2);
        }
        // Decirle que no a lo que pidio (cambiar de destino, bajarse antes) le quita una estrella: es
        // el precio del "no" (arbitro_viajeros_ruta.js: si no, rechazar ganaba siempre).
        if (v.desvioRechazado || v.bajadaRechazada) est = Math.max(1, est - 1);
        if (v.urgenciaRechazada) {
            pago *= 0.5;
            partes.push('urgencia desatendida');
            rep -= Ajustes.valor('viajeros_urgencia_rep');
            est = 1;
        }
        // Propina: una, al final, solo si fue comodo y hubo aplausos.
        const propina = v.confort >= Ajustes.valor('viajeros_propina_confort') && c.aplauso
            ? Math.round(v.pago * Ajustes.valor('viajeros_propina')) : 0;
        linea(`${v.nombre} (${TIPOS[v.tipo].nombre}) — ${'★'.repeat(est)}${'☆'.repeat(5 - est)}${partes.length ? ' — ' + partes.join(', ') : ''}`, pago);
        if (propina) linea(`Propina de ${v.nombre}`, propina);
        let texto = _elige(FRASES.resena[est]);
        if (v.urgenciaRechazada) texto = 'Me puse malo en pleno vuelo y siguió como si nada. Nunca más.';
        else if (v.urgencia && v.urgencia.ok) texto = 'Me llevó al médico a tiempo. Le debo una.';
        if (v.desvioRechazado) texto += ' Y no quiso desviarse ni un poco.';
        if (v.bajadaRechazada) texto += ' Y no me dejó bajar donde le pedí.';
        resenas.push({ nombre: v.nombre, tipo: v.tipo, estrellas: est, confort: Math.round(v.confort), pago: Math.round(pago + propina), texto, deseo });
        rep += est >= 4 ? 1.5 : (est <= 2 ? -2 : 0.3);
    }
    // La aduana de pasaje de las puertas de alta seguridad (fase 5)
    if (c.aduana > 0) linea('Aduana de pasaje', -c.aduana);
    const n = c.viajeros.length;
    const fianza = n * c.fianzaPorPlaza;
    if (entregado) {
        lineas.push({ concepto: 'Fianza devuelta', importe: 0, fianza });
        ship.credits = (ship.credits || 0) + fianza;
    } else {
        lineas.push({ concepto: 'Fianza perdida', importe: 0, fianza: -fianza });
        rep -= 10;
    }
    total = Math.max(0, total);
    ship.credits = (ship.credits || 0) + total;
    Reputacion.aplica(ship, c.empresaId, rep);
    const media = resenas.length ? resenas.reduce((s, r) => s + r.estrellas, 0) / resenas.length : 0;
    const recibo = {
        contrato: c.id, viajeros: true, empresa: c.empresa, origen: c.origenNombre, destino: c.destinoNombre, km: c.km,
        motivo, n, lineas, total, reputacion: Math.round(rep * 10) / 10, estrellas: Math.round(media * 10) / 10,
        resenas, t: ahora, usadoS: Math.round(c.usadoS), plazoS: c.plazoS, tasa: n * c.tasaAnden,
        parte: { puntos: c.parte.puntos, marcas: c.parte.marcas, nombres: c.viajeros.map((v) => v.nombre) },
    };
    c.estado = motivo;
    delete e.activos[id];
    _guardaRecibo(e, c.token, recibo);
    guarda();
    return { recibo, contrato: c };
}

/** Abandonar: se pierde la fianza, -8 de reputacion; los viajeros vuelven a su pueblo. */
function abandona(id, ship, ahora = Date.now()) {
    const e = _e();
    const c = activo(id);
    if (!c || c.token !== ship.token) return { ok: false, motivo: 'no_es_tuyo' };
    const fianza = c.viajeros.length * c.fianzaPorPlaza;
    Reputacion.aplica(ship, c.empresaId, -8);
    c.estado = 'abandonado';
    delete e.activos[id];
    const recibo = {
        contrato: c.id, viajeros: true, empresa: c.empresa, origen: c.origenNombre, destino: c.destinoNombre, km: c.km,
        motivo: 'abandonado', n: c.viajeros.length,
        lineas: [{ concepto: 'Fianza perdida', importe: 0, fianza: -fianza }],
        total: 0, reputacion: -8, estrellas: 0, resenas: [], t: ahora, usadoS: Math.round(c.usadoS), plazoS: c.plazoS,
    };
    _guardaRecibo(e, c.token, recibo);
    guarda();
    return { ok: true, recibo };
}

/** Los encargos de un piloto fallan (nave destruida). */
function fallanDe(ship, ahora = Date.now()) {
    return activosDe(ship.token).map((c) => liquida(c.id, ship, 'fallido', ahora)).filter(Boolean);
}

/** Encargos cuyo tiempo usado pasa del doble del plazo: fallidos. */
function vencidos() {
    return Object.values(_e().activos).filter((c) => c.usadoS > c.plazoS * 2);
}

/** Lo que ve el cliente de una oferta o de un encargo en curso. */
function paraCliente(c) {
    const o = Object.assign({}, c);
    delete o.token;
    delete o.parte;
    delete o.desvioEn;
    delete o.ruta;
    delete o.gSuma;
    delete o.gN;
    delete o.muestraS;
    o.viajeros = c.viajeros.map((v) => {
        const x = { nombre: v.nombre, tipo: v.tipo, tipoNombre: TIPOS[v.tipo].nombre, deseo: TIPOS[v.tipo].deseo, pago: v.pago, plazoV: v.plazoV };
        if (v.estado) Object.assign(x, { estado: v.estado, confort: Math.round(v.confort), destino: v.destino, destinoNombre: v.destinoNombre, desviado: v.desviado,
            plaza: v.plaza || '', clase: v.clase || '', aspecto: `${c.id}:${c.viajeros.indexOf(v)}`,
            urgencia: v.urgencia && !v.urgencia.fin && v.estado === 'a_bordo' ? Math.max(0, Math.round(v.urgencia.hastaS - c.usadoS)) : -1,
            anda: v.anda || null,
            ventanilla: !!(c.ventanilla && c.ventanilla.vs.includes(c.viajeros.indexOf(v))),
            charla: v.estado === 'a_bordo' ? charla(c, c.viajeros.indexOf(v)) : '' });
        return x;
    });
    if (c.anuncio) o.anuncio = { activo: c.anuncio.activo, cred: Math.round(c.anuncio.cred * 100) / 100 };
    if (c.desvio) o.desvio = Object.assign({}, c.desvio);
    if (c.ventanilla) o.ventanilla = { lado: c.ventanilla.lado, vs: c.ventanilla.vs.slice(), vista: c.ventanilla.nombre };
    return o;
}

/** Para los bancos: pone una oferta en el tablon de un pueblo. */
function _ponOferta(puestoId, o) {
    (_e().ofertas[puestoId] = _e().ofertas[puestoId] || []).push(o);
}

function _reinicia() {
    estado = _vacio();
    sucio = false;
}

/** Para los bancos: el azar de lo que pasa en ruta (null = Math.random). */
function _ponAzar(f) {
    _azar = f || Math.random;
}

module.exports = {
    TIPOS, FRASES, charla, carga, guarda, guardaSiHace, km, plazoDe, pagoDe, maravillaDelCamino, repone, ofertas, activosDe, activo,
    recibosDe, plazasOcupadas, plazasTomadas, piezasOcupadas, kgABordo, acepta, paso, curvatura, aterrizaje, anuncia, tick, respondeDesvio, embarca,
    desembarca, andando, salto, aduanaPasaje, sumaTiempo, estrellas, deseoCumplido, factorConfort, exceso, techo, liquida, abandona, fallanDe, vencidos,
    paraCliente, _reinicia, _nuevaOferta, _ponOferta, _ponAzar, _fuerza, vuelvanAsientos, ladeo, pronostico,
};
