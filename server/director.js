/**
 * ============================================================
 *  DIRECTOR DE EVENTOS
 *
 *  El que decide, sin IA y sin nadie mirando, que pasa en el mundo. Sustituye
 *  al sorteo viejo (`Eventos.sortea` cada diez minutos con un 25 %), que tenia
 *  tres defectos que se notaban jugando un dia entero:
 *
 *    - Cada evento salia suelto. Una batalla no tenia consecuencias y una
 *      escasez no tenia causa: el mundo era una lista de sucesos, no una
 *      historia.
 *    - Sin memoria. Nada impedia tres escaseces de Feldespato seguidas en la
 *      misma refineria, y en un dia salian decenas de eventos casi iguales.
 *    - Un solo texto por tipo. La quinta patrulla pirata decia exactamente
 *      lo mismo que la primera.
 *
 *  Lo que hace este modulo:
 *
 *  ARCOS. Cada vez que le toca, el director elige un ARQUETIPO -una receta de
 *  uno a tres eventos encadenados, "batalla y luego escasez en la misma
 *  ciudad porque los cargueros no pueden pasar"- y lo rellena al azar: que
 *  ciudad, que mineral, cuantas naves, cuanto dura, cuanto tarda el segundo
 *  paso. Los pasos posteriores entran PROGRAMADOS (inicio en el futuro), por
 *  el mismo camino que los eventos del buzon: su titular sale cuando
 *  empiezan.
 *
 *  MEMORIA. Guarda en data/director.json lo que ha hecho en las ultimas 48 h
 *  y penaliza lo reciente: un arquetipo, una ciudad, un sistema o un mineral
 *  usados hace poco pesan mucho menos en la siguiente tirada, y hay topes
 *  diarios por tipo. Tambien recuerda las ultimas frases que uso, para no
 *  repetir texto.
 *
 *  TEXTO PROCEDURAL. Cada noticia se compone de piezas -una fuente, un
 *  nucleo, un gancho y, si viene de otro paso del arco, un enlace que lo
 *  cita- con varias variantes cada una. Son cientos de combinaciones por
 *  tipo, y las piezas usadas hace poco se evitan.
 *
 *  RITMO. No es un reloj fijo: entre arco y arco hay una pausa al azar que
 *  empieza a contar cuando termina de ARRANCAR el arco anterior, y de vez en
 *  cuando una calma larga. Con el mundo lleno (MAX_VIVOS en curso) espera.
 *
 *  Todo lo que no es archivo es puro: `planifica(estado, ahora, mundo,
 *  eventos, azar)` no toca nada fuera de `estado`, asi que el banco
 *  (server/tests/director.js) puede simular dias enteros en un segundo.
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Eventos = require('./eventos.js');
const Economy = require('./economy.js');
const Facciones = require('./facciones.js');
const Batalla = require('./batalla.js');
const { DATA } = require('./rutas.js');

const ARCHIVO = path.join(DATA, 'director.json');
const MIN = 60 * 1000;
const HORA = 60 * MIN;
const DIA = 24 * HORA;

// --- Ritmo ---
// Pausa entre el ultimo arranque de un arco y el primero del siguiente.
const PAUSA_MIN = [14, 40];
// De vez en cuando, un rato largo sin nada: un mundo que nunca descansa
// tambien se vuelve ruido.
const PROB_CALMA = 0.15;
const CALMA_MIN = [60, 110];
// Todo arco empieza con este margen: la radio (server/radio/) tiene que
// tener lista la voz de la noticia para el instante en que empiece, y F5
// tarda de cinco a diez segundos por frase. Con minuto y medio sobra.
const PREAVISO_MS = 90 * 1000;
// El primer arco tras arrancar el servidor, para que no haya que esperar
// media hora para ver algo -pero tampoco en el mismo segundo-.
const PRIMERO_MIN = [2, 6];
// Si el mundo esta lleno, cuando volver a mirar.
const REINTENTO_MIN = 5;
// --- Donde ---
// Parte de los arcos que cae en un sistema con pilotos dentro; el resto, en
// uno vacio. Con la galaxia infinita cada sistema visitado se queda en el
// sorteo para siempre, y repartir a ciegas acababa con casi todo pasando
// donde no habia nadie. Tampoco TODO donde hay gente: la escasez de una
// ciudad lejana es lo que hace que valga la pena viajar, y la radio la cuenta.
const PROB_CON_JUGADORES = 0.7;

// --- Topes diarios (ventana movil de 24 h) ---
const MAX_ARCOS_DIA = 22;
const MAX_TIPO_DIA = { escasez: 7, descubrimiento: 6, batalla: 4, patrulla: 5, convoy: 5, socorro: 5, tierra: 8 };
// Un paso de tierra que no se pudo sembrar a su hora (servidor caido, planeta
// sin sitio) se tira pasado este rato: la causa ya no es noticia.
const TIERRA_CADUCA_MS = 60 * MIN;
const MEMORIA_FRASES_TIERRA = 12;
// Cuanto pesa cada repeticion en las ultimas 24 h. 0,4 quiere decir que un
// arquetipo usado una vez hoy pesa menos de la mitad, dos veces un sexto.
const DECAE_ARQUETIPO = 0.4;
const DECAE_CIUDAD = 0.45;
const DECAE_SISTEMA = 0.75;
const DECAE_RECURSO = 0.55;
// Frases recordadas para no repetirlas.
// 80 (antes 60): cada noticia gasta tres o cuatro piezas, y con 60 la
// memoria no cubria las veinte ultimas noticias que mira el banco.
const MEMORIA_FRASES = 80;
const MEMORIA_MS = 48 * HORA;


// ------------------------------------------------------------
//  Arquetipos
//
//  `en`:  'ciudad' la misma del primer paso, 'vecina' otra del mismo
//         planeta (o de cualquier otro si el planeta solo tiene una).
//  `t`:   minutos desde el arranque del arco, [min, max].
//  `mismoRecurso`: por defecto todos los pasos comparten mineral; con
//         false el paso tira el suyo.
// ------------------------------------------------------------

const ARQUETIPOS = [
    { id: 'escasez', peso: 1.2, titulos: ['Crisis de {recurso} en {ciudad}', 'Silos vacíos en {ciudad}', '{ciudad} pide {recurso}'],
        pasos: [{ tipo: 'escasez', en: 'ciudad', t: [0, 0] }] },
    { id: 'hallazgo', peso: 1.0, titulos: ['Veta de {recurso} junto a {ciudad}', 'Fiebre del {recurso}', 'Rocas nuevas en {ciudad}'],
        pasos: [{ tipo: 'descubrimiento', en: 'ciudad', t: [0, 0] }] },
    { id: 'socorro', peso: 0.6, titulos: ['Nave a la deriva', 'Baliza de emergencia en {ciudad}', 'SOS cerca de {ciudad}'],
        pasos: [{ tipo: 'socorro', en: 'ciudad', t: [0, 0] }] },
    { id: 'convoy', peso: 0.5, titulos: ['Llega un convoy a {ciudad}', 'Descarga de {recurso} en {ciudad}'],
        pasos: [{ tipo: 'convoy', en: 'ciudad', t: [0, 0] }] },
    { id: 'patrulla', peso: 0.5, titulos: ['Piratas sobre {ciudad}', 'Espacio inseguro en {ciudad}'],
        pasos: [{ tipo: 'patrulla', en: 'ciudad', t: [0, 0] }] },
    { id: 'bloqueo', peso: 0.8, titulos: ['Bloqueo en {ciudad}', 'La guerra corta la ruta de {ciudad}'],
        pasos: [{ tipo: 'batalla', en: 'ciudad', t: [0, 0] },
            { tipo: 'escasez', en: 'ciudad', t: [6, 15] }] },
    { id: 'acoso', peso: 0.7, titulos: ['Acoso pirata en {ciudad}', 'Cargueros bajo fuego'],
        pasos: [{ tipo: 'patrulla', en: 'ciudad', t: [0, 0] },
            { tipo: 'socorro', en: 'vecina', t: [8, 20] }] },
    { id: 'fiebre', peso: 0.6, titulos: ['Fiebre del {recurso}', 'El hallazgo atrae a los piratas'],
        pasos: [{ tipo: 'descubrimiento', en: 'ciudad', t: [0, 0] },
            { tipo: 'patrulla', en: 'ciudad', t: [15, 35] }] },
    { id: 'respuesta', peso: 0.5, titulos: ['La guardia responde en {ciudad}', 'Contraataque sobre {ciudad}'],
        pasos: [{ tipo: 'patrulla', en: 'ciudad', t: [0, 0] },
            { tipo: 'batalla', en: 'ciudad', t: [12, 25] }] },
    { id: 'alivio', peso: 0.6, titulos: ['Escasez y rescate en {ciudad}', 'Llega ayuda a {ciudad}'],
        pasos: [{ tipo: 'escasez', en: 'ciudad', t: [0, 0] },
            { tipo: 'convoy', en: 'ciudad', t: [35, 70] }] },
    { id: 'crisis', peso: 0.4, titulos: ['Crisis regional de {recurso}', 'Falta {recurso} en el sistema'],
        pasos: [{ tipo: 'escasez', en: 'ciudad', t: [0, 0] },
            { tipo: 'escasez', en: 'vecina', t: [10, 30] },
            { tipo: 'convoy', en: 'ciudad', t: [45, 80] }] },
    { id: 'naufragio', peso: 0.45, titulos: ['Tras la batalla, los restos', 'Supervivientes en {ciudad}'],
        pasos: [{ tipo: 'batalla', en: 'ciudad', t: [0, 0] },
            { tipo: 'socorro', en: 'vecina', t: [10, 22], mismoRecurso: false }] },
    // Los que acaban EN TIERRA (19/10/2026): lo que pasa arriba cae abajo.
    // El paso `tierra` no es un evento de eventos.js: es un incidente de
    // salvamento (salvamento.js) en el planeta del arco, colgado de un pueblo
    // o de la ciudad al azar, con la causa delante de la noticia.
    { id: 'derribo', peso: 0.6, titulos: ['Restos de la batalla de {ciudad}', 'Cae una nave cerca de {ciudad}'],
        pasos: [{ tipo: 'batalla', en: 'ciudad', t: [0, 0] },
            { tipo: 'tierra', incidente: 'restos', en: 'ciudad', t: [8, 20] }] },
    { id: 'enterrado', peso: 0.5, titulos: ['El botín de los piratas de {ciudad}', 'Contrabando bajo tierra'],
        pasos: [{ tipo: 'patrulla', en: 'ciudad', t: [0, 0] },
            { tipo: 'tierra', incidente: 'zulo', en: 'ciudad', t: [15, 35] }] },
    { id: 'forzoso', peso: 0.5, titulos: ['Aterrizaje forzoso cerca de {ciudad}', 'El carguero que no llegó'],
        pasos: [{ tipo: 'socorro', en: 'ciudad', t: [0, 0] },
            { tipo: 'tierra', incidente: 'carguero', en: 'ciudad', t: [10, 25] }] },
    { id: 'suministros', peso: 0.4, titulos: ['La ayuda no llega a {ciudad}', 'Suministros por el suelo'],
        pasos: [{ tipo: 'escasez', en: 'ciudad', t: [0, 0] },
            { tipo: 'tierra', incidente: 'carguero', en: 'ciudad', t: [20, 45] }] },
    { id: 'caida', peso: 0.5, titulos: ['Una nave cae cerca de {ciudad}', 'Accidente tierra adentro'],
        pasos: [{ tipo: 'tierra', incidente: 'restos', en: 'ciudad', t: [0, 0] }] },
];

// Los incidentes que un paso `tierra` puede pedir (los de tierra de salvamento.js).
const INCIDENTES_TIERRA = ['restos', 'zulo', 'carguero'];


// ------------------------------------------------------------
//  Texto
// ------------------------------------------------------------

// EL TONO. Estas frases las lee en voz alta el locutor de la radio
// (server/radio/): profesional, sereno, imperturbable y con humor seco.
// Cuenta todo como si fuera perfectamente normal aunque no lo sea. Nada
// de exclamaciones; la ironia va en el remate.

const FUENTES = ['Un prospector independiente', 'La baliza de la guardia', 'Un carguero de paso',
    'El control de tráfico local', 'Una transmisión sin firmar', 'Un minero veterano',
    'Los sensores de la estación orbital'];

const NUCLEOS = {
    descubrimiento: [
        '{fuente} informa de una veta abundante de {recurso} cerca de {ciudad}.',
        'Los sensores de largo alcance han localizado un cinturón rico en {recurso} en la órbita de {ciudad}.',
        'Un cúmulo de rocas cargadas de {recurso} ha aparecido a la deriva junto a {ciudad}, sin que nadie lo pidiera.',
        'Una tormenta de partículas ha dejado al descubierto vetas de {recurso} cerca de {ciudad}.',
        '{fuente} ha marcado un campo de asteroides con {recurso} a poca distancia de {ciudad}.',
    ],
    escasez: [
        '{ciudad} se ha quedado sin reservas de {recurso}.',
        'Una avería en los silos de {ciudad} ha echado a perder todo su {recurso}. Nos aseguran que no volverá a ocurrir.',
        'La demanda de {recurso} en {ciudad} se ha disparado sin previo aviso.',
        'Los depósitos de {recurso} de {ciudad} están bajo mínimos.',
        '{fuente} confirma que {ciudad} no tiene {recurso} para esta semana. Ni, previsiblemente, para la siguiente.',
    ],
    batalla: [
        'Les informamos de que {a} y {b} intercambian fuego sobre {ciudad}.',
        'Combate abierto sobre {ciudad} entre {a} y {b}.',
        '{a} y {b} han decidido resolver sus diferencias a las puertas de {ciudad}.',
        '{fuente} avisa de un enfrentamiento entre {a} y {b} en el espacio de {ciudad}.',
    ],
    patrulla: [
        'Se ha avistado una patrulla pirata sobre {ciudad}.',
        'Una banda de piratas ha plantado bandera en el espacio de {ciudad}.',
        'Naves sin transpondedor merodean sobre {ciudad}, con la discreción habitual del gremio.',
        '{fuente} ha detectado piratas armados rondando {ciudad}.',
    ],
    convoy: [
        'Un convoy de mercancías entra en {ciudad} cargado de {recurso}.',
        'Llega a {ciudad} un envío extraordinario de {recurso}.',
        'Una flota de cargueros descarga {recurso} en los muelles de {ciudad}.',
        '{fuente} anuncia la llegada de un convoy de {recurso} a {ciudad}.',
    ],
    socorro: [
        'Se recibe una señal de socorro cerca de {ciudad}: una nave a la deriva con {recurso} a bordo.',
        'Un carguero averiado pide ayuda junto a {ciudad}. Lleva {recurso} en la bodega y muy pocas opciones.',
        'Se ha captado una baliza de emergencia cerca de {ciudad}, con {recurso} en la carga.',
        '{fuente} ha encontrado una nave sin motores a la deriva cerca de {ciudad}.',
    ],
};

const GANCHOS = {
    descubrimiento: ['El precio del {recurso} se desploma en la zona. Las buenas noticias, para unos, siempre son malas para otros.',
        'Quien llegue primero se lleva lo mejor. Quien llegue segundo, la lección.',
        'Las refinerías ya están bajando lo que pagan. Con una rapidez admirable.',
        'Los cargueros civiles no tardarán en llegar. Ellos no escuchan la radio: ya lo sabían.'],
    escasez: ['Pagan generosamente, lo cual, en esta economía, ya es noticia en sí mismo.',
        'Cualquier bodega llena de {recurso} vale ahora bastante más que su piloto.',
        'El mercado local ofrece primas por cada entrega. No hacen preguntas.',
        'Aceptan entregas de cualquier piloto, incluso de los que no inspiran confianza.'],
    batalla: ['Se ruega a los pilotos que no tengan especial interés en convertirse en chatarra que elijan otra ruta.',
        'El tráfico de carga queda cortado. El paisaje, algo más metálico que de costumbre.',
        'Los restos que caigan llevarán {recurso} en las bodegas. Hay quien lo considera una oportunidad.',
        'Se recomienda a los civiles mantenerse lejos. A los demás, también.'],
    patrulla: ['Disparan a todo lo que se mueve, lo cual, al menos, es un criterio claro.',
        'La guardia pide ayuda para despejar la zona. Ofrecen agradecimiento, que no es poco.',
        'Se recomienda ir armado, o no ir.',
        'Los cargueros se niegan a pasar por ahí. Nadie se lo reprocha.'],
    convoy: ['El {recurso} va a estar barato mientras dure la descarga. Buen momento para comprar. Para vender, ninguno.',
        'Mal momento para vender {recurso} en la zona. Excelente para quejarse de ello.',
        'Los precios del {recurso} bajan en la zona. Disfrútenlo, no durará.'],
    socorro: ['Conviene llegar antes que los piratas. Ellos no suelen responder a las señales de socorro con buenas intenciones.',
        'La carga es de quien llegue primero. La tripulación, suponemos, agradecerá la visita.',
        'No aguantará mucho tiempo a la deriva. Pocas cosas lo hacen.'],
};

// Como se cita el paso anterior del arco.
const ENLACES = {
    batalla: ['Con la ruta cortada por el combate, ', 'Tras los choques sobre {previa}, ', 'Como consecuencia de la batalla, '],
    patrulla: ['Como era de temer, ', 'Con los piratas rondando {previa}, ', 'Tras el paso de los piratas, '],
    descubrimiento: ['Atraídos por el hallazgo, ', 'La noticia de la veta ha corrido, y ahora ', 'Tras el hallazgo junto a {previa}, '],
    escasez: ['Para cubrir la escasez, ', 'La crisis se extiende: ', 'Tras la escasez en {previa}, '],
    convoy: ['Tras la llegada del convoy, '],
    socorro: ['Tras la señal de socorro, '],
};

// La causa de un incidente de tierra, segun el paso anterior del arco. Va
// delante del texto de salvamento.js, que ya dice que y donde. 'solo': el
// arco empieza en tierra.
const MOTIVOS_TIERRA = {
    restos: {
        batalla: ['La batalla sobre {previa} ha tenido una baja que no se ha quedado en el espacio.',
            'No todo lo que se derriba sobre {previa} se queda en órbita.',
            'Uno de los participantes en el combate de {previa} ha abandonado la discusión por la vía rápida.'],
        patrulla: ['Los piratas de {previa} han derribado a un carguero que no quiso detenerse.'],
        socorro: ['La nave a la deriva junto a {previa} no ha esperado a nadie: ha entrado en la atmósfera.'],
        solo: ['El control de tráfico de {previa} ha perdido una señal de su pantalla. Ha preferido no comentarlo.',
            'Una nave de paso por {previa} ha descubierto que la gravedad no negocia.',
            ''],
    },
    zulo: {
        patrulla: ['Los piratas que rondaban {previa} han bajado a esconder lo que se llevaron.',
            'Antes de irse de {previa}, los piratas han dejado algo enterrado. Para la vuelta, suponemos.'],
        batalla: ['Alguien ha aprovechado el jaleo sobre {previa} para bajar carga sin pasar por la aduana.'],
        solo: [''],
    },
    carguero: {
        socorro: ['El carguero averiado de {previa} ha intentado aterrizar. Lo ha conseguido a medias.',
            'La nave en apuros de {previa} ha elegido el suelo. El suelo no ha sido amable.'],
        escasez: ['Un carguero que llevaba suministros a {previa} se ha partido al aterrizar de emergencia.',
            'La ayuda para {previa} ha llegado al planeta. En dos trozos.'],
        convoy: ['Uno de los cargueros del convoy de {previa} no ha llegado entero.'],
        solo: [''],
    },
};

/** La causa de un incidente de tierra ('' si no hace falta), sin repetir frases recientes. */
function motivoTierra(incidente, previo, ciudad, estado, azar) {
    const grupo = MOTIVOS_TIERRA[incidente] || {};
    const clave = previo && grupo[previo.tipo] ? previo.tipo : 'solo';
    const lista = grupo[clave] || [''];
    // Memoria aparte: si gastaran la de las noticias, estas se repetirian antes.
    if (!Array.isArray(estado.frasesTierra)) estado.frasesTierra = [];
    const memoria = { frases: estado.frasesTierra };
    const p = pieza(lista, 'm_' + incidente + '_' + clave, memoria, azar);
    estado.frasesTierra.push(p.clave);
    while (estado.frasesTierra.length > MEMORIA_FRASES_TIERRA) estado.frasesTierra.shift();
    return rellena(p.texto, { previa: previo ? previo.ciudad : ciudad });
}


/** El nombre de una faccion como se dice en una frase: "los piratas", "la Guardia estelar". */
function conArticulo(id) {
    if (id === 'pirata') return 'los piratas';
    if (id === 'guardia') return 'la Guardia estelar';
    if (id === 'civil') return 'los civiles';
    if (id === 'piloto') return 'los pilotos independientes';
    return Facciones.ficha(id).nombre;
}


function rellena(plantilla, d) {
    return plantilla.replace(/\{(\w+)\}/g, (m, k) => (d[k] !== undefined ? d[k] : m));
}


/** Elige una pieza evitando las usadas hace poco. Devuelve {texto, clave}. */
function pieza(lista, grupo, estado, azar) {
    const usadas = new Set(estado.frases);
    const libres = lista.map((t, i) => i).filter((i) => !usadas.has(grupo + ':' + i));
    const pool = libres.length ? libres : lista.map((t, i) => i);
    const i = pool[Math.floor(azar() * pool.length)];
    return { texto: lista[i], clave: grupo + ':' + i };
}


function redacta(tipo, datos, previo, estado, azar) {
    const claves = [];
    const coge = (lista, grupo) => {
        const p = pieza(lista, grupo, estado, azar);
        claves.push(p.clave);
        return p.texto;
    };
    const d = Object.assign({}, datos);
    d.fuente = rellena(coge(FUENTES, 'fuente'), d);
    const plantilla = coge(NUCLEOS[tipo], 'n_' + tipo);
    let nucleo = rellena(plantilla, d);
    if (previo && ENLACES[previo.tipo]) {
        // Si el paso anterior fue en la MISMA ciudad, los enlaces que la
        // nombran sobran: "Tras los choques sobre X, ... en X".
        const enlaces = previo.ciudad === d.ciudad
            ? ENLACES[previo.tipo].filter((e) => !e.includes('{previa}')) : ENLACES[previo.tipo];
        const enlace = rellena(coge(enlaces.length ? enlaces : ENLACES[previo.tipo], 'e_' + previo.tipo),
            Object.assign({}, d, { previa: previo.ciudad }));
        // "Tras X, " + "la demanda..." -> minuscula tras la coma, salvo que
        // la frase empiece por un nombre propio (ciudad, fuente, faccion),
        // que en la plantilla es un hueco {..}.
        nucleo = enlace + (plantilla.startsWith('{') ? nucleo : nucleo.charAt(0).toLowerCase() + nucleo.slice(1));
    }
    // "los piratas y la Guardia..." al principio de frase.
    nucleo = nucleo.charAt(0).toUpperCase() + nucleo.slice(1);
    let texto = nucleo + ' ' + rellena(coge(GANCHOS[tipo], 'g_' + tipo), d);
    if (texto.length > 240) texto = nucleo.slice(0, 240);
    for (const c of claves) estado.frases.push(c);
    while (estado.frases.length > MEMORIA_FRASES) estado.frases.shift();
    return texto;
}


// ------------------------------------------------------------
//  Azar con pesos y memoria
// ------------------------------------------------------------

function entre(azar, par) {
    return par[0] + azar() * (par[1] - par[0]);
}


function eligePeso(items, peso, azar) {
    const pesos = items.map(peso);
    const total = pesos.reduce((a, b) => a + b, 0);
    if (!(total > 0)) return null;
    let r = azar() * total;
    for (let i = 0; i < items.length; i++) {
        r -= pesos[i];
        if (r <= 0) return items[i];
    }
    return items[items.length - 1];
}


/** Cuantas veces aparece `valor` en el campo `campo` del historial de las ultimas 24 h. */
function usos(estado, ahora, campo, valor) {
    let n = 0;
    for (const h of estado.historial) {
        if (ahora - h.t > DIA) continue;
        const v = h[campo];
        if (Array.isArray(v)) n += v.filter((x) => x === valor).length;
        else if (v === valor) n++;
    }
    return n;
}


// ------------------------------------------------------------
//  Estado y archivo
// ------------------------------------------------------------

function nuevoEstado() {
    // `tierra`: los pasos de tierra programados que aun no han empezado
    // (tierraListos los entrega a su hora). Se guardan: un reinicio no se
    // come el final de un arco.
    return { version: 1, proximo: 0, historial: [], frases: [], tierra: [], frasesTierra: [] };
}


function carga(ruta) {
    try {
        const e = JSON.parse(fs.readFileSync(ruta || ARCHIVO, 'utf8'));
        const out = nuevoEstado();
        out.proximo = Number(e.proximo) || 0;
        out.historial = Array.isArray(e.historial) ? e.historial.filter((h) => h && isFinite(h.t)) : [];
        out.frases = Array.isArray(e.frases) ? e.frases.map(String).slice(-MEMORIA_FRASES) : [];
        out.tierra = Array.isArray(e.tierra) ? e.tierra.filter((x) => x && isFinite(x.inicio)
            && INCIDENTES_TIERRA.includes(x.incidente) && typeof x.planetaId === 'string') : [];
        out.frasesTierra = Array.isArray(e.frasesTierra) ? e.frasesTierra.map(String).slice(-MEMORIA_FRASES_TIERRA) : [];
        return out;
    } catch (e) {
        return nuevoEstado();
    }
}


function guarda(estado, ruta) {
    const destino = ruta || ARCHIVO;
    try {
        fs.mkdirSync(path.dirname(destino), { recursive: true });
        fs.writeFileSync(destino + '.tmp', JSON.stringify(estado));
        fs.renameSync(destino + '.tmp', destino);
    } catch (e) {
        console.log('[DIRECTOR] no se pudo guardar: ' + e.message);
    }
}


// ------------------------------------------------------------
//  Planificacion
// ------------------------------------------------------------

/**
 * Lo que toque hacer ahora. Devuelve la lista de eventos NUEVOS (ya
 * validados, puede que vacia) y deja en `estado` cuando volver a mirar.
 *
 * `mundo`: [{sistema, planetaId, radioPlaneta, centro, ciudades: [{id,
 *           name, role, nx, ny, nz, deckRadius}]}]
 * `eventos`: la lista viva del servidor, para no pisar ciudades ocupadas
 *           y respetar MAX_VIVOS.
 */
function planifica(estado, ahora, mundo, eventos, azar) {
    const tira = azar || Math.random;
    estado.historial = estado.historial.filter((h) => ahora - h.t < MEMORIA_MS);

    if (!estado.proximo) {
        estado.proximo = ahora + entre(tira, PRIMERO_MIN) * MIN;
        return [];
    }
    if (ahora < estado.proximo) return [];

    const lista = eventos || [];
    if (Eventos.enCurso(lista, ahora).length >= Ajustes.valor('eventos_max_vivos')) {
        estado.proximo = ahora + Ajustes.valor('director_reintento_min') * MIN;
        return [];
    }
    const arcosHoy = estado.historial.filter((h) => ahora - h.t < DIA).length;
    if (arcosHoy >= Ajustes.valor('director_arcos_dia')) {
        estado.proximo = ahora + 30 * MIN;
        return [];
    }

    if (!Array.isArray(estado.tierra)) estado.tierra = [];
    const { eventos: nuevos, tierra } = arco(estado, ahora, mundo || [], lista, tira);
    if (nuevos.length === 0 && tierra.length === 0) {
        estado.proximo = ahora + Ajustes.valor('director_reintento_min') * MIN;
        return [];
    }
    estado.tierra.push(...tierra);
    const ultimo = Math.max(...nuevos.map((ev) => ev.inicio), ...tierra.map((x) => x.inicio));
    const pausa = tira() < Ajustes.valor('director_prob_calma') ? entre(tira, CALMA_MIN) : entre(tira, PAUSA_MIN);
    estado.proximo = ultimo + pausa * MIN;
    return nuevos;
}


/**
 * Los pasos de tierra a los que ya les toca: los saca de `estado.tierra` y
 * los devuelve para que el servidor siembre su incidente
 * (Salvamento.nace con `motivo` y `campana`). Los que llevan demasiado
 * esperando se tiran sin devolverlos.
 */
function tierraListos(estado, ahora) {
    if (!Array.isArray(estado.tierra) || !estado.tierra.length) return [];
    const listos = [];
    const quedan = [];
    for (const x of estado.tierra) {
        if (x.inicio > ahora) quedan.push(x);
        else if (ahora - x.inicio <= TIERRA_CADUCA_MS) listos.push(x);
    }
    estado.tierra = quedan;
    return listos;
}


/**
 * De los sitios candidatos, los de la zona que toque: con pilotos
 * (`planeta.conJugadores`) o sin ellos, segun PROB_CON_JUGADORES. Si todos
 * son del mismo lado no se tira el dado: con un solo sistema, o con nadie
 * conectado, se queda como estaba.
 */
function eligeZona(sitios, tira) {
    const con = sitios.filter((x) => x.planeta.conJugadores);
    if (con.length === 0 || con.length === sitios.length) return sitios;
    return tira() < Ajustes.valor('director_prob_con_jugadores')
        ? con : sitios.filter((x) => !x.planeta.conJugadores);
}


function arco(estado, ahora, mundo, lista, tira) {
    // Ciudades que ya tienen algo vivo o programado: ahi no se amontona.
    // Cuenta el efecto, no la recuperacion: un hallazgo tarda un dia en
    // devolver el precio a su sitio, y bloquear la ciudad todo ese rato
    // dejaria el mundo sin sitios libres.
    const ocupadas = new Set(lista.filter((ev) => ahora < ev.finEfecto && ev.tipo !== 'derelicto')
        .map((ev) => ev.ciudadId));
    // Un arco que acaba (o es todo) en tierra no deja evento vivo en su
    // ciudad: sin esto, el siguiente podia empezar en la misma.
    for (const x of estado.tierra || []) ocupadas.add(x.ciudadId);
    const ultimoH = estado.historial[estado.historial.length - 1];
    if (ultimoH && ahora - ultimoH.t < 2 * HORA) for (const c of ultimoH.ciudades || []) ocupadas.add(c);
    const nada = { eventos: [], tierra: [] };
    const ciudades = [];
    for (const p of mundo) {
        for (const c of p.ciudades || []) ciudades.push({ planeta: p, ciudad: c });
    }
    if (ciudades.length === 0) return nada;

    // Cuantos de cada tipo lleva hoy.
    const tiposHoy = {};
    for (const h of estado.historial) {
        if (ahora - h.t > DIA) continue;
        for (const t of h.tipos || []) tiposHoy[t] = (tiposHoy[t] || 0) + 1;
    }
    const ultimoArq = estado.historial.length ? estado.historial[estado.historial.length - 1].arq : '';

    const arq = eligePeso(ARQUETIPOS, (a) => {
        const cuenta = {};
        for (const p of a.pasos) cuenta[p.tipo] = (cuenta[p.tipo] || 0) + 1;
        for (const t of Object.keys(cuenta)) {
            if ((tiposHoy[t] || 0) + cuenta[t] > (MAX_TIPO_DIA[t] || 99)) return 0;
        }
        if (a.pasos.some((p) => p.en === 'vecina') && ciudades.length < 2) return 0;
        let w = a.peso * Math.pow(DECAE_ARQUETIPO, usos(estado, ahora, 'arq', a.id));
        if (a.id === ultimoArq) w *= 0.05;
        return w;
    }, tira);
    if (!arq) return nada;

    // La ciudad del primer paso.
    const libres = eligeZona(ciudades.filter((x) => !ocupadas.has(x.ciudad.id)), tira);
    const base = eligePeso(libres, (x) => Math.pow(DECAE_CIUDAD, usos(estado, ahora, 'ciudades', x.ciudad.id))
        * Math.pow(DECAE_SISTEMA, usos(estado, ahora, 'sistemas', x.planeta.sistema)), tira);
    if (!base) return nada;

    // El mineral: lo que la ciudad necesita pesa mas en una escasez, lo
    // que le sobra en un convoy o un hallazgo. Y lo reciente, menos.
    const primerTipo = arq.pasos[0].tipo;
    const eligeRecurso = (ciudad, tipo) => eligePeso(Economy.ROCA, (r) => {
        const rol = Economy.CITY_ROLES[ciudad.role] || {};
        const dem = (rol.demand && rol.demand[r]) || rol.default_demand || 1;
        const afinidad = tipo === 'escasez' ? (dem > 1.2 ? 3 : dem < 0.8 ? 0.4 : 1)
            : (tipo === 'convoy' || tipo === 'descubrimiento') ? (dem < 0.8 ? 2 : 1) : 1;
        return afinidad * Math.pow(DECAE_RECURSO, usos(estado, ahora, 'recursos', r));
    }, tira);
    const recursoArco = eligeRecurso(base.ciudad, primerTipo);

    const campana = 'dir_' + ahora.toString(36);
    const titulo = rellena(arq.titulos[Math.floor(tira() * arq.titulos.length)],
        { ciudad: base.ciudad.name, recurso: recursoArco });
    const out = [];
    const tierra = [];
    let previo = null;
    arq.pasos.forEach((paso, i) => {
        if (paso.tipo === 'tierra') {
            // En el planeta del paso anterior (o del primero): lo que cae, cae ahi.
            const inicio = ahora + PREAVISO_MS + Math.round(entre(tira, paso.t) * MIN);
            tierra.push({
                id: campana + '_' + (i + 1), campana, titulo,
                incidente: paso.incidente,
                sistema: base.planeta.sistema, planetaId: base.planeta.planetaId,
                ciudadId: base.ciudad.id, ciudadNombre: base.ciudad.name,
                inicio,
                motivo: motivoTierra(paso.incidente, previo, base.ciudad.name, estado, tira),
            });
            previo = { tipo: 'tierra', ciudad: base.ciudad.name };
            return;
        }
        let sitio = base;
        if (paso.en === 'vecina') {
            const mismas = ciudades.filter((x) => x.planeta === base.planeta && x.ciudad.id !== base.ciudad.id
                && !ocupadas.has(x.ciudad.id));
            const otras = ciudades.filter((x) => x.ciudad.id !== base.ciudad.id && !ocupadas.has(x.ciudad.id));
            const pool = mismas.length ? mismas : otras;
            if (pool.length) sitio = pool[Math.floor(tira() * pool.length)];
        }
        const recurso = paso.mismoRecurso === false ? eligeRecurso(sitio.ciudad, paso.tipo) : recursoArco;
        const inicio = ahora + PREAVISO_MS + Math.round(entre(tira, paso.t) * MIN);
        const ev = construye(paso.tipo, sitio, recurso, inicio, previo, estado, tira, {
            id: campana + '_' + (i + 1), campana: campana, titulo: titulo,
        });
        if (ev) {
            out.push(ev);
            ocupadas.add(sitio.ciudad.id);
            previo = { tipo: paso.tipo, ciudad: sitio.ciudad.name };
        }
    });
    // Si el paso de arriba no salio, el de tierra se queda sin causa: fuera.
    if (out.length === 0 && arq.pasos[0].tipo !== 'tierra') return nada;
    if (out.length === 0 && tierra.length === 0) return nada;

    estado.historial.push({
        t: ahora,
        arq: arq.id,
        tipos: out.map((ev) => ev.tipo).concat(tierra.map(() => 'tierra')),
        ciudades: [...new Set(out.map((ev) => ev.ciudadId).concat(tierra.map((x) => x.ciudadId)))],
        sistemas: [...new Set(out.map((ev) => ev.sistema).concat(tierra.map((x) => x.sistema)))],
        recursos: [...new Set(out.map((ev) => ev.recurso))],
    });
    return { eventos: out, tierra };
}


/** Un evento de un tipo en un sitio, con numeros al azar dentro de lo razonable. */
function construye(tipo, sitio, recurso, inicio, previo, estado, tira, extra) {
    const { planeta, ciudad } = sitio;
    const contexto = { radioPlaneta: planeta.radioPlaneta, centro: planeta.centro };
    const pos = Eventos.coloca(tipo, ciudad, contexto, tira);
    const bandos = tira() < 0.5 ? ['guardia', 'pirata'] : ['pirata', 'guardia'];
    const naves = 4 + Math.floor(tira() * 5);
    // Un poco de variedad en cuanto dura cada cosa: +-20 % sobre lo de
    // siempre. Las batallas no: su plazo es un tope, no un ritmo.
    const varia = (ms) => Math.round(ms * (0.8 + tira() * 0.4));
    const dur = DURACIONES[tipo];
    const d = { ciudad: ciudad.name, recurso: recurso,
        a: conArticulo(bandos[0]), b: conArticulo(bandos[1]) };

    const r = Eventos.valida({
        id: extra.id,
        tipo: tipo,
        sistema: planeta.sistema,
        planetaId: planeta.planetaId,
        ciudadId: ciudad.id,
        ciudadNombre: ciudad.name,
        recurso: recurso,
        x: pos.x, y: pos.y, z: pos.z,
        cuantos: tipo === 'batalla' ? naves
            : tipo === 'patrulla' ? 2 + Math.floor(tira() * 3)
            : tipo === 'socorro' ? 1 : 3 + Math.floor(tira() * 7),
        bandoA: Math.max(1, Math.round(naves / 2)),
        faccionA: tipo === 'batalla' ? bandos[0] : '',
        faccionB: tipo === 'batalla' ? bandos[1] : (tipo === 'patrulla' ? 'pirata' : ''),
        mena: (tipo === 'batalla' || tipo === 'patrulla') ? Batalla.INTEGRIDAD
            : tipo === 'socorro' ? 80 + Math.floor(tira() * 121) : 25 + Math.floor(tira() * 41),
        volumen: tipo === 'escasez' ? 400 + Math.floor(tira() * 401) : undefined,
        impacto: tipo === 'escasez' ? 0.3 + tira() * 0.3
            : (tipo === 'descubrimiento' || tipo === 'convoy') ? -(0.2 + tira() * 0.3) : 0,
        semilla: Math.floor(tira() * 1e9),
        inicio: inicio,
        duracionEfectoMs: tipo === 'batalla' ? dur[0] : varia(dur[0]),
        duracionRecuperacionMs: tipo === 'batalla' ? dur[1] : varia(dur[1]),
        texto: redacta(tipo, d, previo, estado, tira),
        titulo: extra.titulo,
        campana: extra.campana,
        origen: 'director',
        anunciado: false,
    }, inicio);
    return r.ok ? r.evento : null;
}


// Las mismas duraciones de base que usa eventos.js en su sorteo.
const DURACIONES = {
    descubrimiento: [2 * HORA, 24 * HORA],
    escasez: [3 * HORA, 8 * HORA],
    batalla: [30 * MIN, 10 * MIN],
    patrulla: [40 * MIN, 5 * MIN],
    convoy: [2 * HORA, 10 * HORA],
    socorro: [20 * MIN, 10 * MIN],
};


// ------------------------------------------------------------
//  Misiones de grupo (fase 4 del multijugador)
//
//  No las decide el director -las montan los pilotos: un convoy, una
//  escolta, un desguace a dos-, pero las cuenta el, con su misma manera:
//  una fuente, un nucleo con los nombres y un gancho, cada pieza con
//  variantes que se evitan si se usaron hace poco. Al empezar se dice que
//  pasa; al acabar, quien lo hizo.
// ------------------------------------------------------------

const GRUPO_FUENTES = [
    'Tráfico de {sistema} informa:', 'Desde los muelles de {sistema}:', 'Noticia de la red de transportistas:',
    'Última hora en {sistema}:', 'Nos llega de {sistema}:',
];
const GRUPO_NUCLEOS = {
    convoy_inicio: [
        'un convoy de {n} pilotos sale de {origen} hacia {destino}. Van {pilotos}.',
        '{pilotos} cargan un convoy en {origen} con destino {destino}.',
        'el escuadrón de {pilotos} ha aceptado un convoy de {origen} a {destino}.',
    ],
    convoy_fin: [
        'el convoy de {pilotos} ha llegado a {destino}. {Creditos} créditos a repartir.',
        '{pilotos} han entregado su convoy en {destino} y cobran {creditos} créditos.',
        'convoy completado en {destino}. Lo han llevado {pilotos}.',
    ],
    contrato_fin: [
        'el escuadrón de {pilotos} ha cumplido un contrato en {destino}.',
        '{pilotos} entregan juntos un cargamento en {destino}: {creditos} créditos.',
    ],
    escolta_inicio: [
        '{escolta} escolta a {mercante} hasta {destino}.',
        '{mercante} sale hacia {destino} con {escolta} cubriéndole las espaldas.',
        'el mercante {mercante} ha contratado a {escolta} como escolta hasta {destino}.',
    ],
    escolta_fin: [
        '{mercante} ha llegado a {destino} sano y salvo gracias a {escolta}.',
        'escolta cumplida: {escolta} deja a {mercante} en {destino} con la carga a bordo.',
        '{escolta} cobra {creditos} créditos por llevar a {mercante} hasta {destino}.',
    ],
    desguace_fin: [
        '{pilotos} han desguazado el carguero partido de {planeta}.',
        'el carguero estrellado en {planeta} ya es chatarra: lo han desmontado {pilotos}.',
        'trabajo a dos manos en {planeta}: {pilotos} se reparten el desguace del carguero.',
    ],
};
const GRUPO_GANCHOS = {
    convoy_inicio: ['Se ruega no dispararles.', 'Los piratas ya han tomado nota.', 'Mucha carga y pocas prisas.', ''],
    convoy_fin: ['El puesto respira.', 'Así sí.', ''],
    contrato_fin: ['Cuando hay escuadrón, se nota.', ''],
    escolta_inicio: ['Quien quiera la carga, que pase primero por la escolta.', 'Buen viaje.', ''],
    escolta_fin: ['Ni un rasguño en la bodega.', 'Así da gusto.', ''],
    desguace_fin: ['Hace falta ser dos para esto.', 'Las piezas ya circulan por el mercado.', ''],
};

/** "Ana", "Ana y Beto", "Ana, Beto y Carla". */
function listaNombres(nombres) {
    const l = (nombres || []).filter(Boolean);
    if (l.length <= 1) return l[0] || 'unos pilotos';
    return l.slice(0, -1).join(', ') + ' y ' + l[l.length - 1];
}

/**
 * La noticia de una mision de grupo. 'datos': pilotos (nombres), sistema,
 * origen, destino, planeta, mercante, escolta, creditos. 'estado' lleva la
 * memoria de frases ({frases: []}, la del director u otra). '' si el tipo
 * no existe.
 */
function redactaGrupo(tipo, datos, estado, azar = Math.random) {
    const nucleos = GRUPO_NUCLEOS[tipo];
    if (!nucleos) return '';
    const est = estado || { frases: [] };
    if (!Array.isArray(est.frases)) est.frases = [];
    const coge = (lista, grupo) => {
        const p = pieza(lista, grupo, est, azar);
        est.frases.push(p.clave);
        if (est.frases.length > MEMORIA_FRASES) est.frases.splice(0, est.frases.length - MEMORIA_FRASES);
        return p.texto;
    };
    const sistema = String(datos.sistema || '').replace(/_/g, ' ').replace(/\s*\(.*$/, '') || 'la red';
    const cr = Math.round(Number(datos.creditos) || 0).toLocaleString('es-ES');
    const d = {
        sistema, n: (datos.pilotos || []).length, pilotos: listaNombres(datos.pilotos),
        origen: datos.origen || 'el puesto', destino: datos.destino || 'su destino', planeta: datos.planeta || 'el planeta',
        mercante: datos.mercante || 'un mercante', escolta: datos.escolta || 'su escolta', creditos: cr, Creditos: cr,
    };
    const partes = [rellena(coge(GRUPO_FUENTES, 'gfuente'), d), rellena(coge(nucleos, 'g_' + tipo), d)];
    const gancho = coge(GRUPO_GANCHOS[tipo] || [''], 'ggancho_' + tipo);
    if (gancho) partes.push(gancho);
    let t = partes.join(' ');
    // Mayuscula tras los dos puntos de la fuente.
    t = t.replace(/:\s+(\p{Ll})/u, (m, l) => ': ' + l.toUpperCase());
    return t;
}

module.exports = {
    redactaGrupo, listaNombres, GRUPO_NUCLEOS,
    ARQUETIPOS,
    PREAVISO_MS,
    ENLACES,
    conArticulo,
    pieza,
    rellena,
    MAX_ARCOS_DIA,
    MAX_TIPO_DIA,
    nuevoEstado,
    planifica,
    tierraListos,
    INCIDENTES_TIERRA,
    MOTIVOS_TIERRA,
    TIERRA_CADUCA_MS,
    eligeZona,
    PROB_CON_JUGADORES,
    redacta,
    carga,
    guarda,
    ARCHIVO,
};
