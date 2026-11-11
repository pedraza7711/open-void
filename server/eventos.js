/**
 * ============================================================
 *  EVENTOS DEL MUNDO
 *
 *  Un evento no es "algo que pasa una vez": es un dato con fechas que
 *  varios sistemas leen mientras dura. Descubrir un cinturon de mineral
 *  hace aparecer asteroides Y hunde el precio de ese mineral en la
 *  ciudad de al lado, y las dos cosas se deshacen solas: los asteroides
 *  de golpe cuando se agota la veta, el precio poco a poco.
 *
 *  EL EFECTO ES UNA FUNCION DEL TIEMPO, NO UNA MUTACION.
 *
 *  Esta es la decision que sostiene todo lo demas. La forma facil seria
 *  "aplica -40% y guardalo; cuando expire, quitalo", pero eso es un
 *  trabajo de limpieza que se puede perder: un reinicio del servidor a
 *  media hora del evento te deja el mineral barato para siempre, o unos
 *  asteroides huerfanos que nadie va a borrar. Aqui no hay nada que
 *  limpiar: `fuerza(evento, ahora)` vale cero cuando el evento ha
 *  pasado, asi que el mundo vuelve solo a su sitio aunque el servidor se
 *  caiga en el peor momento. Es la misma regla que ya siguen la lluvia,
 *  el trafico y el ascensor del hangar en el cliente: derivar, no
 *  guardar.
 *
 *  Y por eso las fechas son ABSOLUTAS, en milisegundos de reloj, no
 *  cuentas de tick: un servidor que cuenta ticks pierde la memoria del
 *  mundo en cada arranque.
 *
 *  TODO NUMERO QUE VENGA DE FUERA SE ACOTA. Hoy los eventos los sortea
 *  el propio servidor, pero la idea es que algun dia los escriba una
 *  herramienta de autoria con ayuda de una IA. El ejecutor no puede
 *  romperse por un JSON mal formado venga de quien venga, asi que
 *  `valida()` es la unica puerta de entrada y recorta todo.
 *
 *  Modulo aparte de server.js porque server.js abre el puerto nada mas
 *  cargarse: esto es logica pura y hay que poder medirla sin levantar un
 *  servidor.
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Economy = require('./economy.js');
const Facciones = require('./facciones.js');
const Batalla = require('./batalla.js');

const DIR = require('./rutas.js').DATA;
const ARCHIVO = path.join(DIR, 'eventos.json');
const TEMPORAL = ARCHIVO + '.tmp';
const VERSION = 1;

// --- Topes ---
//
// Ninguno es decorativo. Un evento con 500 asteroides tira el sistema,
// y uno con -400% de precio te paga por vender.
const MAX_ASTEROIDES = 12;
// La veta de una roca. Baja a proposito: con una unidad de mineral
// ocupando 25 m3, una bodega de 500 son veinte unidades, asi que una
// roca de 45 son dos bodegas y el cinturon entero una docena. Cuando
// valian 500 cada una, un cinturon eran doscientos viajes y no habia
// flota que pudiera agotarlo ni prisa que valiera.
const MIN_MENA = 10;
const MAX_MENA = 1500;
const MAX_IMPACTO = 0.6;
const MIN_EFECTO_MS = 60 * 1000;
const MAX_EFECTO_MS = 6 * 60 * 60 * 1000;
const MAX_RECUPERACION_MS = 48 * 60 * 60 * 1000;
const MAX_TEXTO = 240;
// El tamaño del evento en unidades de mineral, que es el denominador de
// todo: la veta entera de un hallazgo, el deficit de la ciudad en una
// escasez.
const MAX_VOLUMEN = MAX_ASTEROIDES * MAX_MENA;
// Lo que le falta a una ciudad cuando no se dice. Son treinta bodegas de
// jugador: una sola no arregla la escasez de una ciudad, y eso es lo
// correcto -tambien evita que vender tu carga te hunda tu propio precio.
const DEMANDA_POR_DEFECTO = 600;

// Los dos tipos que hay.
//
//   descubrimiento — aparece mineral: rocas nuevas y el precio SE HUNDE
//                    en la ciudad de al lado, que se le llena el almacen.
//   escasez        — falta mineral: no hay rocas y el precio SE DISPARA
//                    en esa ciudad, que lo necesita.
//
// El segundo es casi gratis -mismo dato, impacto positivo, sin
// asteroides- y es lo que le da dos direcciones a la economia. Con solo
// descubrimientos los eventos siempre abaratan, y un evento que abarata
// es un motivo para NO ir; uno que encarece es un motivo para ir.
//   batalla        — dos bandos armados se matan en un sitio. No mueve
//                    ningun precio por decreto: lo que hace es ESTORBAR.
//                    Mientras dure, la flota civil no pasa por ahi, asi
//                    que la escasez que los cargueros tenian que cubrir se
//                    alarga sola. Esa es toda su economia, y es la buena:
//                    el precio sube porque nadie pudo llevar la carga.
//   patrulla       — una sola flota pirata planta bandera en un sitio y se
//                    queda. Es una batalla con bandoA a 0: mismo libro de
//                    cuentas, mismas naves por indice, pero al no haber
//                    segundo bando no se disparan entre ellas -comparten
//                    faccion-, solo al piloto y a los civiles que se
//                    acerquen. No se resuelve sola como una batalla: dura
//                    hasta que alguien la limpia a tiros o vence el plazo.
//   convoy         — un cargamento de verdad entra en la ciudad: mismo
//                    reparto de naves civiles que una escasez -npc_flota.js
//                    saca cargueros de verdad, visibles, volando la ruta-,
//                    pero al reves: SIN rocas y con el precio bajando, no
//                    subiendo, porque lo que llega es mercancia de sobra y
//                    no un hueco por cubrir. Es lo que un descubrimiento no
//                    tiene: trafico real que se puede ver entrar.
//   socorro        — una sola nave a la deriva con carga de valor. Es un
//                    descubrimiento de una sola roca -mismo camino de
//                    minado, ya probado-, pero pequeño y con prisa: dura
//                    poco y no toca ningun precio, porque lo que ofrece no
//                    es una veta que explotar sino un hallazgo puntual
//                    antes de que se lo lleve otro -o los piratas-.
//   derelicto      — una estacion abandonada a la deriva. No es una roca
//                    ni una flota: es un SITIO en el que entrar a pie
//                    (estaciones.js genera su plano de la semilla). No toca
//                    precios; lo que ofrece es botin y peligro, y cuanto
//                    de cada cosa lo dice su nivel (1 a 3).
const TIPOS = ['descubrimiento', 'escasez', 'batalla', 'patrulla', 'convoy', 'socorro', 'derelicto'];
// Las dos flotas de una batalla no se tocan mas alla de esto. Quien
// dispara a quien lo decide facciones.js, y quien pilota, npc_ai.js: aqui
// solo se lleva la cuenta de lo que queda en pie.
const MAX_BANDO = 8;
// Por mucho que se acumulen eventos sobre la misma ciudad, el precio no
// puede desplomarse a cero ni dispararse.
const MOD_MINIMO = 0.25;
const MOD_MAXIMO = 3.0;

// --- Sorteo ---
const EFECTO_POR_DEFECTO_MS = 2 * 60 * 60 * 1000;      // 2 h de cinturon
const RECUPERACION_POR_DEFECTO_MS = 24 * 60 * 60 * 1000; // 24 h de precio
const ESCASEZ_EFECTO_MS = 3 * 60 * 60 * 1000;            // 3 h pagando de mas
const ESCASEZ_RECUPERACION_MS = 8 * 60 * 60 * 1000;      // y 8 h volviendo
// Una batalla dura lo que dura el combate, no lo que diga el reloj: con
// las naves y el armamento de batalla.js se decide en unos cinco minutos.
// La media hora es el plazo maximo, por si un bando se queda mirando -y
// para que el mundo vuelva solo a su sitio si el servidor se cae en medio.
const BATALLA_EFECTO_MS = 30 * 60 * 1000;
const BATALLA_RECUPERACION_MS = 10 * 60 * 1000;
// Una patrulla no se decide sola -no hay segundo bando que la acabe-, asi
// que su plazo es mas largo: es el tiempo que tiene el piloto para
// limpiarla o rodearla antes de que se disperse por su cuenta.
const PATRULLA_EFECTO_MS = 40 * 60 * 1000;
const PATRULLA_RECUPERACION_MS = 5 * 60 * 1000;
// Un convoy es una entrega, no una veta: dura menos que un descubrimiento
// y se corrige antes, igual que una escasez -son la misma ventana de
// trafico civil, solo que el precio va al reves.
const CONVOY_EFECTO_MS = 2 * 60 * 60 * 1000;
const CONVOY_RECUPERACION_MS = 10 * 60 * 60 * 1000;
// Un socorro es breve a proposito: es la prisa lo que lo hace un socorro
// y no un cinturon mas.
const SOCORRO_EFECTO_MS = 20 * 60 * 1000;
const SOCORRO_RECUPERACION_MS = 10 * 60 * 1000;
// Una estacion abandonada se queda lo bastante para recorrerla con calma
// y volver a por lo que no cupo; ocupada no se borra (Estaciones.ocupada).
const DERELICTO_EFECTO_MS = 90 * 60 * 1000;
const DERELICTO_RECUPERACION_MS = 0;
// Los dos bandos que hoy se pelean. Vienen de la tabla de facciones, que
// es la que decide que se disparen; aqui solo se eligen.
const BANDOS = ['guardia', 'pirata'];
// Cada cuanto se plantea el servidor si sortear uno nuevo, y con que
// probabilidad. Sale un evento cada ~40 minutos de media.
const INTERVALO_SORTEO_MS = 10 * 60 * 1000;
const PROBABILIDAD_SORTEO = 0.25;
// SIEMPRE HAY UNA ESTACION ABANDONADA en algun sitio. El sorteo normal casi
// nunca la saca (un 5 % de una tirada de cada cuatro, cada diez minutos: una
// cada trece horas), asi que el servidor repone una fija cuando no queda
// ninguna: a los DERELICTO_PRIMERO_MS de arrancar y a los
// DERELICTO_REPOSICION_MS de caducar la anterior. Ver server.js.
const DERELICTO_PRIMERO_MS = 3 * 60 * 1000;
const DERELICTO_REPOSICION_MS = 2 * 60 * 1000;
// Como mucho estos a la vez: el mundo tiene que notarse vivo, no
// convertirse en una feria. Subido de 3 a 5 cuando el sorteo paso de
// caer siempre en Jita a repartirse entre los cuatro sistemas: con el
// tope viejo, la mayoria del tiempo dos sistemas se habrian quedado sin
// un solo evento por no caberles sitio en la cuenta global.
const MAX_VIVOS = 5;


function limita(v, min, max) {
    const n = Number(v);
    if (!isFinite(n)) return min;
    return Math.max(min, Math.min(max, n));
}


/**
 * Comprueba y ACOTA un evento en bruto. Es la unica puerta de entrada:
 * lo sortee el servidor o lo escriba una herramienta, pasa por aqui.
 *
 * @returns {{ok: true, evento: object} | {ok: false, razon: string}}
 */
function valida(bruto, ahora) {
    if (!bruto || typeof bruto !== 'object') {
        return { ok: false, razon: 'no es un objeto' };
    }
    if (!TIPOS.includes(bruto.tipo)) {
        return { ok: false, razon: 'tipo desconocido: ' + bruto.tipo };
    }
    // El recurso de una batalla es lo que llevaban en las bodegas, o sea
    // lo que se podra rascar de los restos. Sigue siendo obligatorio
    // porque un combate del que no cae nada es un adorno caro.
    if (!Economy.ORE_TYPES.includes(bruto.recurso)) {
        return { ok: false, razon: 'mineral desconocido: ' + bruto.recurso };
    }
    if (bruto.tipo === 'batalla') {
        const n = Math.round(limita(bruto.cuantos, 2, MAX_ASTEROIDES));
        if (n < 2) return { ok: false, razon: 'una batalla necesita dos naves' };
    }
    if (typeof bruto.sistema !== 'string' || bruto.sistema === '') {
        return { ok: false, razon: 'sin sistema' };
    }

    const inicio = Number(bruto.inicio);
    if (!isFinite(inicio)) return { ok: false, razon: 'sin fecha de inicio' };

    // Se calculan antes porque el volumen sale de ellos cuando no viene
    // dicho: la veta entera de un hallazgo es sus rocas por su mena.
    const cuantos = (bruto.tipo === 'escasez' || bruto.tipo === 'convoy' || bruto.tipo === 'derelicto') ? 0
        // Un socorro es UNA nave a la deriva, no un cinturon: por muchas
        // que le pidan, siempre es una sola.
        : (bruto.tipo === 'socorro' ? 1 : Math.round(limita(bruto.cuantos, 1, MAX_ASTEROIDES)));
    // En una batalla la `mena` NO es mineral: es el casco de cada nave, y
    // tiene que valer lo que aguanta una nave de verdad. No se acepta otro
    // numero porque no significa nada: con 70 en vez de 700 las diez naves
    // entran al mundo casi muertas y el combate se resuelve en el primer
    // tic, antes de que nadie pueda verlo. Visto sembrando una a mano: los
    // ocho derribos salieron seguidos en el arranque del servidor.
    const mena = (bruto.tipo === 'batalla' || bruto.tipo === 'patrulla')
        ? Batalla.INTEGRIDAD
        : Math.round(limita(bruto.mena, MIN_MENA, MAX_MENA));
    const volumen = Math.round(limita(
        (bruto.volumen === undefined || bruto.volumen === null)
            ? (cuantos > 0 ? cuantos * mena : Ajustes.valor('eventos_demanda'))
            : bruto.volumen,
        1, MAX_VOLUMEN));
    // Cuantas de las naves son del PRIMER bando. El resto son del
    // segundo, y el indice decide de quien es cada una: la nave i es del
    // bando A si i < bandoA. Un solo numero en vez de dos listas, y el
    // indice ya viajaba con cada nave para el libro de cuentas.
    const bandoA = bruto.tipo === 'batalla'
        ? Math.round(limita(bruto.bandoA, 1, Math.max(1, cuantos - 1)))
        : 0;

    // Lo que le queda a cada roca. Si no viene, estan enteras; si viene
    // de un archivo se acota una por una y se rellena lo que falte, que
    // es lo que pasa si alguien edita la cola a mano o cambia MAX_MENA.
    const vetas = [];
    for (let i = 0; i < cuantos; i++) {
        const v = Array.isArray(bruto.vetas) && bruto.vetas[i] !== undefined
            ? bruto.vetas[i] : mena;
        vetas.push(Math.round(limita(v, 0, mena)));
    }

    const efecto = limita(bruto.duracionEfectoMs, MIN_EFECTO_MS, MAX_EFECTO_MS);
    const recuperacion = limita(bruto.duracionRecuperacionMs, 0, MAX_RECUPERACION_MS);

    let texto = String(bruto.texto || '').replace(/\s+/g, ' ').trim();
    if (texto.length > MAX_TEXTO) texto = texto.slice(0, MAX_TEXTO);

    return {
        ok: true,
        evento: {
            id: String(bruto.id || ('ev_' + Math.floor(inicio) + '_'
                + Math.floor(Math.random() * 100000))).slice(0, 64),
            tipo: bruto.tipo,
            sistema: String(bruto.sistema).slice(0, 64),
            planetaId: String(bruto.planetaId || '').slice(0, 64),
            ciudadId: String(bruto.ciudadId || '').slice(0, 64),
            ciudadNombre: String(bruto.ciudadNombre || '').slice(0, 64),
            // El nombre de la ciudad NO basta: cada planeta tiene su
            // Refineria Gamma, y dos en el mismo sistema. Sin el planeta la
            // noticia manda al piloto a la que no es.
            planetaNombre: String(bruto.planetaNombre || '').slice(0, 64),
            recurso: bruto.recurso,
            x: limita(bruto.x, -100000, 100000),
            y: limita(bruto.y, -100000, 100000),
            z: limita(bruto.z, -100000, 100000),
            // Una escasez no trae rocas: el evento es que NO hay
            // mineral. El minimo de uno solo vale para el
            // descubrimiento, donde un cinturon sin asteroides no seria
            // un cinturon.
            cuantos: cuantos,
            mena: mena,
            volumen: volumen,
            // EL LIBRO DE CUENTAS. Es lo unico que se guarda de lo que
            // pasa DENTRO de un evento, y es lo que hace que el precio se
            // recupere porque alguien se llevo el mineral y no porque un
            // reloj lo diga.
            //
            //   vetas  - lo que le queda a cada roca. Una por indice, y
            //            el indice es parte del id del asteroide, asi que
            //            la roca que se agoto en el mundo es la misma que
            //            figura vacia aqui. Sobrevive a un reinicio: sin
            //            esto, reiniciar el servidor rellenaba el
            //            cinturon entero.
            //   movido - unidades ENTREGADAS en la ciudad de una escasez.
            //            Aqui no hay rocas que descontar: lo que cierra
            //            el hueco es la carga que llega.
            vetas: vetas,
            movido: Math.round(limita(bruto.movido, 0, volumen)),
            // Solo para las batallas: cuantas naves son del primer bando y
            // de que faccion es cada uno. Se acotan contra la tabla de
            // facciones en facciones.js, pero aqui no se importa ese
            // modulo a proposito -este es el ejecutor, y tiene que poder
            // validar un evento aunque la tabla cambie.
            bandoA: bandoA,
            faccionA: String(bruto.faccionA || '').slice(0, 32),
            // Una patrulla no trae segundo bando: todas sus naves son
            // faccionB -bandoA se queda a 0-, y sin esto una patrulla
            // escrita a mano sin decir faccion se quedaria sin dueño.
            faccionB: String(bruto.faccionB
                || (bruto.tipo === 'patrulla' ? 'pirata' : '')).slice(0, 32),
            impacto: limita(bruto.impacto, -MAX_IMPACTO, MAX_IMPACTO),
            semilla: Math.floor(limita(bruto.semilla, 0, 1e9)),
            inicio: inicio,
            finEfecto: inicio + efecto,
            finRecuperacion: inicio + efecto + recuperacion,
            texto: texto,
            // Si ya salio el titular. Hace falta desde que un evento puede
            // estar PROGRAMADO: antes todo evento empezaba al crearse y la
            // noticia se mandaba en ese momento; uno que empieza manana
            // tiene que anunciarse manana, y un reinicio entre medias no
            // puede ni perderlo ni repetirlo. Por eso se guarda.
            anunciado: bruto.anunciado === true,
            // De donde vino: 'sorteo' si lo tiro el servidor, 'admin' si
            // llego por el buzon. Solo es informacion, ninguna regla del
            // mundo lo mira: un evento es un evento lo escriba quien lo
            // escriba.
            origen: String(bruto.origen || 'sorteo').slice(0, 16),
            // Varios eventos que salieron de la misma idea -una batalla y
            // la escasez que provoca- comparten campana. Sirve para
            // listarlos juntos y para anularlos juntos.
            campana: String(bruto.campana || '').slice(0, 64),
            titulo: String(bruto.titulo || '').slice(0, 80),
            // Solo para un derelicto: lo dificil que es (1 a 3) y que cajas
            // de dentro ya se abrieron. Lo segundo es el libro de cuentas
            // de la estacion: sin el, un reinicio la rellenaria.
            nivel: bruto.tipo === 'derelicto' ? Math.round(limita(bruto.nivel, 1, 3)) : 0,
            cajasAbiertas: bruto.tipo === 'derelicto' && Array.isArray(bruto.cajasAbiertas)
                ? bruto.cajasAbiertas.map((x) => String(x).slice(0, 32)).slice(0, 200) : [],
            // Los enemigos de dentro que ya cayeron: no resucitan.
            enemigosMuertos: bruto.tipo === 'derelicto' && Array.isArray(bruto.enemigosMuertos)
                ? bruto.enemigosMuertos.map((x) => String(x).slice(0, 32)).slice(0, 100) : [],
            // Las puertas con tarjeta ya abiertas y los peligros que ya no
            // estan (minas reventadas, torretas rotas).
            puertasAbiertas: bruto.tipo === 'derelicto' && Array.isArray(bruto.puertasAbiertas)
                ? bruto.puertasAbiertas.map((x) => String(x).slice(0, 32)).slice(0, 20) : [],
            peligrosFuera: bruto.tipo === 'derelicto' && Array.isArray(bruto.peligrosFuera)
                ? bruto.peligrosFuera.map((x) => String(x).slice(0, 32)).slice(0, 100) : [],
            // Las mochilas de los que cayeron dentro, para que un reinicio no
            // se las trague. Se acotan como todo lo que viene de disco.
            bolsas: bruto.tipo === 'derelicto' && Array.isArray(bruto.bolsas)
                ? bruto.bolsas.slice(0, 50).filter((b) => b && Array.isArray(b.cosas)).map((b) => ({
                    id: String(b.id).slice(0, 32),
                    px: limita(b.px, -500, 500), pz: limita(b.pz, -500, 500),
                    dueno: String(b.dueno || '').slice(0, 32),
                    cosas: b.cosas.slice(0, 20).filter((c) => c && typeof c.id === 'string')
                        .map((c) => ({ id: c.id.slice(0, 32), n: Math.max(1, Math.floor(Number(c.n)) || 1) })),
                })) : [],
        },
    };
}


/** Si el evento sigue teniendo algun efecto pendiente. */
function vivo(ev, ahora) {
    return ahora < ev.finRecuperacion;
}


/** Los que siguen vivos. Lo demas se tira: no hay nada que limpiar. */
function vivos(lista, ahora) {
    return (lista || []).filter((ev) => vivo(ev, ahora));
}


/**
 * Si el evento ya ha empezado. Distinto de estar en efecto: uno que
 * termino hace diez minutos ya empezo, y uno programado para mañana esta
 * vivo -hay que guardarlo- pero todavia no ha empezado.
 */
function empezado(ev, ahora) {
    return ahora >= ev.inicio;
}


/**
 * Los que cuentan para el tope de eventos simultaneos: los que ya han
 * empezado. Los programados no, o una cola de ideas del administrador
 * para la semana que viene dejaria el mundo sin un solo sorteo hasta
 * entonces.
 */
function enCurso(lista, ahora) {
    return (lista || []).filter((ev) => empezado(ev, ahora) && vivo(ev, ahora));
}


/** Si el cinturon existe AHORA MISMO. */
function enEfecto(ev, ahora) {
    return ahora >= ev.inicio && ahora < ev.finEfecto;
}


/**
 * Unidades de mineral que le quedan al evento.
 *
 * En un hallazgo es lo que queda en las rocas; en una escasez, lo que le
 * falta a la ciudad. Las dos cosas son "cuanto queda de esto", y por eso
 * responden a la misma pregunta con una sola funcion.
 */
function restante(ev) {
    if (ev.vetas && ev.vetas.length > 0) {
        let s = 0;
        for (const v of ev.vetas) s += v;
        return Math.max(0, s);
    }
    return Math.max(0, (ev.volumen || 0) - (ev.movido || 0));
}


/** Fraccion del evento que sigue en pie, de 1 (intacto) a 0 (consumido). */
function resto(ev) {
    if (!ev.volumen || ev.volumen <= 0) return 0;
    return Math.max(0, Math.min(1, restante(ev) / ev.volumen));
}


/**
 * Lo que le queda en pie a un bando de una batalla, en puntos de casco.
 *
 * `lado` es 'a' o 'b'. Sale del mismo array `vetas` que las rocas: la
 * nave i esta en vetas[i], y es del bando A si i < bandoA.
 */
function fuerzaDe(ev, lado) {
    if (ev.tipo !== 'batalla' || !ev.vetas) return 0;
    let s = 0;
    for (let i = 0; i < ev.vetas.length; i++) {
        const esA = i < ev.bandoA;
        if ((lado === 'a') === esA) s += ev.vetas[i];
    }
    return s;
}


/**
 * Si la batalla ya se decidio: uno de los dos bandos no tiene nada en pie.
 *
 * No vale mirar `restante`, que es la suma de los dos: cuando un bando
 * cae entero, al otro le queda casco de sobra y la suma sigue siendo
 * grande. Una batalla no acaba cuando no queda nadie, acaba cuando no
 * queda NADIE DE UN LADO.
 */
function batallaResuelta(ev) {
    if (ev.tipo !== 'batalla') return false;
    return fuerzaDe(ev, 'a') <= 0 || fuerzaDe(ev, 'b') <= 0;
}


/** Quien gano, o cadena vacia si sigue abierta. */
function ganador(ev) {
    if (!batallaResuelta(ev)) return '';
    return fuerzaDe(ev, 'a') > 0 ? ev.faccionA : ev.faccionB;
}


/**
 * Si el evento sigue siendo un SITIO AL QUE IR.
 *
 * Distinto de estar vivo: un evento vive hasta que termina de recuperar el
 * precio, que puede ser un dia despues de que ya no haya nada alli. Y
 * distinto por tipo: una batalla deja de ser un destino cuando se decide,
 * aunque al ganador le quede casco de sobra.
 */
function navegable(ev, ahora) {
    if (!enEfecto(ev, ahora)) return false;
    if (ev.tipo === 'batalla') return !batallaResuelta(ev);
    return restante(ev) > 0;
}


/**
 * Las zonas por las que la flota civil no pasa: donde hay una batalla.
 *
 * Aqui esta la consecuencia economica entera de una batalla, y no hay
 * ningun numero de precio de por medio. Los cargueros que cierran una
 * escasez tienen que LLEGAR a la ciudad; si hay dos flotas disparandose
 * encima de la plataforma, no llegan, y la escasez se alarga y paga mas
 * porque nadie pudo traer la carga. Igual que el precio del mineral sube
 * porque se agoto la veta, no porque un reloj lo diga.
 */
function peligros(lista, ahora, radio) {
    const out = [];
    for (const ev of lista || []) {
        if (ev.tipo !== 'batalla') continue;
        if (!navegable(ev, ahora)) continue;
        out.push({ x: ev.x, y: ev.y, z: ev.z, radio: radio || 1500, id: ev.id });
    }
    return out;
}


/** Si ya no queda nada que llevarse ni nada que cubrir. */
function consumido(ev) {
    return restante(ev) <= 0;
}


/**
 * Cuanto pesa el evento en este instante, de 0 a 1.
 *
 * Dos cosas lo apagan, y esa es la idea entera:
 *
 *   EL RELOJ - vale 1 mientras dura el efecto y baja en linea recta
 *   durante la recuperacion. Es el tope de arriba y el que garantiza que
 *   no haya nada que limpiar: pasado el plazo vale cero por si solo,
 *   aunque el servidor se caiga en el peor momento.
 *
 *   EL LIBRO DE CUENTAS - se multiplica por lo que QUEDA. Un hallazgo
 *   abarata el mineral porque hay una veta gorda al lado; a medida que
 *   los mineros se la llevan, deja de haberla y el precio vuelve. Una
 *   escasez encarece porque a la ciudad le falta carga; a medida que los
 *   cargueros la traen, deja de faltarle. En los dos casos el precio se
 *   recupera porque alguien movio el mineral, no porque venciera un
 *   plazo, y el plazo se queda solo como red de seguridad.
 *
 * Sigue siendo una funcion del mundo y no una mutacion: el libro de
 * cuentas es un apunte de lo que se llevaron, no un precio guardado.
 */
function fuerza(ev, ahora) {
    let base;
    if (ahora < ev.inicio) return 0;
    else if (ahora < ev.finEfecto) base = 1;
    else if (ahora >= ev.finRecuperacion) return 0;
    else {
        const total = ev.finRecuperacion - ev.finEfecto;
        if (total <= 0) return 0;
        base = 1 - (ahora - ev.finEfecto) / total;
    }
    return base * resto(ev);
}


/**
 * Saca mineral de una roca del evento. Devuelve lo que de verdad salio,
 * que puede ser menos de lo pedido si la roca ya estaba casi vacia.
 *
 * Es el unico camino para vaciar una veta: lo use un jugador con su laser
 * o un minero de la flota, la cuenta es la misma y el precio se mueve
 * igual. Que el jugador tambien pele el cinturon no es un descuido, es lo
 * justo.
 */
function extraeDeVeta(ev, indice, cantidad) {
    // `Number.isInteger(indice)` y no una comparacion suelta: un indice
    // undefined -paso real, minando un resto de batalla que nunca tuvo
    // indiceVeta- hace que CUALQUIER comparacion con el de falso
    // (undefined < 0 es false, undefined >= length tambien), asi que
    // `indice < 0 || indice >= length` no lo atrapaba y se colaba hasta
    // Math.min(cantidad, ev.vetas[undefined]), que es NaN. Y ese NaN se
    // contagiaba al oreAmount de la piedra y a la bodega del jugador, y de
    // ahi al guardado en disco -JSON.stringify(NaN) se escribe como null,
    // asi que quedaba permanente-.
    //
    // Tampoco vale `!(indice >= 0)`: parece que rechaza lo mismo, pero
    // `null >= 0` es CIERTO en JavaScript -null se convierte en 0 para
    // comparar-, asi que un indice null se seguia colando. Se vio
    // rompiendo el banco a proposito con ese caso exacto.
    // `Number.isInteger` no compara, mira el tipo: null, undefined, NaN,
    // decimales y cadenas quedan fuera sin ambiguedad.
    if (!ev.vetas || !Number.isInteger(indice) || indice < 0 || indice >= ev.vetas.length) return 0;
    const pedido = Math.floor(cantidad);
    if (!Number.isFinite(pedido)) return 0;
    const sale = Math.max(0, Math.min(pedido, ev.vetas[indice]));
    ev.vetas[indice] -= sale;
    return sale;
}


/**
 * Entrega carga contra la escasez de una ciudad. Devuelve lo aceptado.
 *
 * Se le da la lista entera y no un evento porque quien descarga no sabe
 * -ni tiene por que- si lo que trae le hace falta a alguien: se busca
 * aqui.
 */
function entrega(lista, ciudadId, recurso, cantidad, ahora) {
    let queda = Math.max(0, Math.floor(cantidad));
    let total = 0;
    for (const ev of lista || []) {
        if (queda <= 0) break;
        // Una escasez se cierra porque llega carga que hacia falta; un
        // convoy se agota porque ya ha entregado todo lo que traia. Es el
        // mismo apunte -cuanto queda por mover- para dos historias
        // distintas.
        if (ev.tipo !== 'escasez' && ev.tipo !== 'convoy') continue;
        if (ev.ciudadId !== ciudadId || ev.recurso !== recurso) continue;
        if (!enEfecto(ev, ahora)) continue;
        const hueco = Math.max(0, (ev.volumen || 0) - (ev.movido || 0));
        const pone = Math.min(hueco, queda);
        ev.movido = (ev.movido || 0) + pone;
        queda -= pone;
        total += pone;
    }
    return total;
}


/**
 * Multiplicador de precio de un mineral en una ciudad.
 *
 * Se multiplican los de todos los eventos que apunten ahi, no se suman:
 * dos descubrimientos del mismo mineral abaratan sobre lo ya abaratado.
 */
function modificadorPrecio(lista, ciudadId, recurso, ahora) {
    let mod = 1.0;
    for (const ev of lista || []) {
        if (ev.ciudadId !== ciudadId || ev.recurso !== recurso) continue;
        mod *= 1 + ev.impacto * fuerza(ev, ahora);
    }
    return Math.max(Ajustes.valor('eventos_mod_min'), Math.min(Ajustes.valor('eventos_mod_max'), mod));
}


/** Tabla de precios de una ciudad con los eventos ya aplicados. */
function preciosDe(lista, roleId, ciudadId, ahora) {
    const out = {};
    for (const ore of Economy.ORE_TYPES) {
        out[ore] = Math.max(1, Math.round(
            Economy.priceFor(roleId, ore)
            * modificadorPrecio(lista, ciudadId, ore, ahora)));
    }
    return out;
}


/**
 * Los asteroides del cinturon, con id y sitio DETERMINISTAS.
 *
 * Salen de la semilla del evento, no de Math.random: asi el cinturon
 * cae en el mismo sitio para todos los jugadores y sigue estando donde
 * estaba si el servidor se reinicia a mitad del evento. Es lo mismo que
 * ya se hace con las ciudades de un planeta.
 */
function asteroidesDe(ev) {
    const out = [];
    // Una batalla tambien tiene `cuantos` y `vetas` -son sus naves- y sin
    // esta guarda el cinturon se llenaria de asteroides con forma de
    // crucero de combate. Un socorro SI usa este camino: es un
    // descubrimiento de una sola roca, con otro nombre.
    if (ev.tipo !== 'descubrimiento' && ev.tipo !== 'socorro') return out;
    for (let i = 0; i < ev.cuantos; i++) {
        // Una roca vacia no es una roca: es el hueco que dejo. Al que
        // llega tarde le espera un cinturon pelado, y eso se ve en que
        // hay menos piedras, no en que las piedras esten a cero.
        const queda = ev.vetas ? ev.vetas[i] : ev.mena;
        if (!(queda > 0)) continue;
        // Ruido barato y reproducible. No hace falta mas: son posiciones
        // de adorno dentro de una nube, no colision replicada.
        const s = (ev.semilla + i * 7919) % 100000;
        const a = Math.sin(s * 12.9898) * 43758.5453;
        const b = Math.sin(s * 78.233) * 12345.6789;
        const c = Math.sin(s * 39.425) * 24634.6345;
        const rx = (a - Math.floor(a)) - 0.5;
        const ry = (b - Math.floor(b)) - 0.5;
        const rz = (c - Math.floor(c)) - 0.5;
        out.push({
            id: ev.id + '_ast' + i,
            // El indice viaja con la roca: es como se sabe a que apunte
            // del libro descontar cuando alguien la mina.
            indice: i,
            name: ev.tipo === 'socorro'
                ? ('🛰️ Nave a la deriva (' + ev.recurso + ')')
                : ('🪨 ' + ev.recurso + ' (veta nueva)'),
            oreType: ev.recurso,
            oreAmount: queda,
            maxOre: ev.mena,
            x: ev.x + rx * 90,
            y: ev.y + ry * 40,
            z: ev.z + rz * 90,
        });
    }
    return out;
}


/** Todos los ids de asteroide que puede llegar a crear un evento. */
function idsAsteroides(ev) {
    const out = [];
    for (let i = 0; i < ev.cuantos; i++) out.push(ev.id + '_ast' + i);
    return out;
}


/**
 * El texto de la noticia. Plantilla, sin IA: hoy la noticia es texto en
 * pantalla y lo unico que tiene que hacer es decir QUE ha pasado y
 * DONDE, que es lo que convierte el evento en algo que el piloto puede
 * aprovechar. El dia que haya locutor, esto es lo que se le da a leer.
 */
function redacta(tipo, recurso, ciudadNombre, sistema, bandos) {
    const donde = ciudadNombre ? ciudadNombre : sistema;
    if (tipo === 'batalla') {
        const quienes = (bandos && bandos.length === 2)
            ? bandos[0] + ' y ' + bandos[1] : 'dos flotas';
        return 'Combate abierto entre ' + quienes + ' sobre ' + donde
            + '. El trafico de carga esta cortado y hay restos a la deriva.';
    }
    if (tipo === 'escasez') {
        return 'Escasez de ' + recurso + ' en ' + donde
            + '. Pagan muy por encima de lo normal a quien lleve carga.';
    }
    if (tipo === 'patrulla') {
        return 'Patrulla pirata avistada sobre ' + donde
            + '. La zona no es segura: dispara a quien se acerque, civil o no.';
    }
    if (tipo === 'convoy') {
        return 'Convoy de mercancias entrando en ' + donde
            + '. El ' + recurso + ' va a estar barato mientras dure la descarga.';
    }
    if (tipo === 'derelicto') {
        return 'Una estación abandonada deriva cerca de ' + donde
            + '. Nadie responde a bordo, pero sus bodegas siguen selladas.';
    }
    if (tipo === 'socorro') {
        return 'Señal de socorro cerca de ' + donde + ': una nave a la deriva '
            + 'con ' + recurso + ' a bordo. Antes de que la encuentren los piratas.';
    }
    return 'Un prospector informa de una veta abundante de ' + recurso
        + ' cerca de ' + donde + '. El precio del ' + recurso
        + ' se desploma en la zona.';
}


/**
 * "🌍 Toroslu VI (Planeta Templado 7km)" -> "Toroslu VI". El nombre de la
 * entidad lleva icono y ficha tecnica; en una noticia solo cabe el nombre.
 */
function nombreCortoPlaneta(nombre) {
    return String(nombre || '')
        .replace(/\s*\([^)]*\)\s*$/, '')
        .replace(/^[^\p{L}\p{N}]+/u, '')
        .trim();
}

/**
 * Le pone al evento el planeta de su ciudad, en el campo y en el texto:
 * "Refineria Gamma" -> "Refineria Gamma (Toroslu VI)". Vale para todo lo
 * que crea eventos -sorteo, director, buzon- y para los ya guardados.
 * Devuelve true si ha cambiado algo.
 */
function ponPlaneta(ev, nombrePlaneta) {
    const planeta = nombreCortoPlaneta(nombrePlaneta);
    if (!planeta || ev.planetaNombre) return false;
    ev.planetaNombre = planeta.slice(0, 64);
    const ciudad = ev.ciudadNombre;
    if (ciudad && typeof ev.texto === 'string' && ev.texto.includes(ciudad)) {
        ev.texto = ev.texto.replace(ciudad, ciudad + ' (' + ev.planetaNombre + ')');
    }
    return true;
}


/**
 * Sortea un descubrimiento. `contexto` es lo que el servidor sabe y este
 * modulo no: que sistema, que planeta y que ciudades hay.
 *
 * Devuelve un evento ya validado, o null si el contexto no da para uno.
 */
function sortea(contexto, ahora, tipoForzado) {
    if (!contexto || !contexto.ciudades || contexto.ciudades.length === 0) {
        return null;
    }
    const azar = () => Math.random();
    const ciudad = contexto.ciudades[Math.floor(azar() * contexto.ciudades.length)];
    // De la roca: una veta o un convoy de Salmuera no tienen sentido (ver Economy.ROCA).
    const recurso = Economy.ROCA[Math.floor(azar() * Economy.ROCA.length)];
    // Mas escaseces que hallazgos: son las que mandan al piloto a algun
    // sitio, y las que hacen que valga la pena tener la bodega llena. Las
    // batallas son las mas raras de las tres: son las que mas ruido hacen
    // en el mundo -cortan el trafico de una ciudad entera- y un sistema en
    // guerra permanente deja de ser noticia.
    const dado = azar();
    const tipo = tipoForzado && TIPOS.includes(tipoForzado) ? tipoForzado : dado < 0.32 ? 'escasez'
        : (dado < 0.55 ? 'descubrimiento'
        : (dado < 0.72 ? 'batalla'
        : (dado < 0.84 ? 'patrulla'
        : (dado < 0.90 ? 'convoy'
        : (dado < 0.95 ? 'socorro' : 'derelicto')))));

    // DONDE ESTA LA COSA. Lo pone el servidor y no lo calcula el cliente:
    // sin un sitio, la noticia es un mensaje sobre algo que no se puede
    // encontrar, y calculandolo en los dos lados acabarian discrepando.
    //
    //   - Un hallazgo esta en su cinturon: orbita alta alrededor del
    //     planeta, lejos de la superficie para que no caiga sobre una
    //     ciudad y cerca para que el viaje sea corto.
    //   - Una escasez esta en la CIUDAD que la sufre, que es a donde hay
    //     que llevar la carga.
    //   - Una batalla esta SOBRE la ciudad, y eso es a proposito: ahi es
    //     donde estorba. Mientras dure, la flota civil no se acerca y la
    //     escasez que tenian que cubrir los cargueros se alarga sola.
    const { x: px, y: py, z: pz } = coloca(tipo, ciudad, contexto, azar);

    // Los dos bandos, en orden al azar: que la guardia salga a la
    // izquierda o a la derecha no significa nada, pero que siempre gane el
    // mismo si.
    const bandos = azar() < 0.5 ? BANDOS : [BANDOS[1], BANDOS[0]];
    const naves = 4 + Math.floor(azar() * 5);

    const r = valida({
        tipo: tipo,
        sistema: contexto.sistema,
        planetaId: contexto.planetaId,
        ciudadId: ciudad.id,
        ciudadNombre: ciudad.name,
        recurso: recurso,
        x: px, y: py, z: pz,
        cuantos: tipo === 'batalla' ? naves
            : (tipo === 'patrulla' ? (2 + Math.floor(azar() * 3))
            : (tipo === 'socorro' ? 1 : 4 + Math.floor(azar() * 5))),
        // Los dos bandos, casi parejos: una batalla de cinco contra uno se
        // decide antes de que nadie llegue a verla. Una patrulla no tiene
        // segundo bando -bandoA se queda a 0 dentro de valida()-, todas
        // sus naves son piratas.
        bandoA: Math.max(1, Math.round(naves / 2)),
        faccionA: tipo === 'patrulla' ? '' : bandos[0],
        faccionB: tipo === 'patrulla' ? 'pirata' : bandos[1],
        // Cuatro a ocho rocas de 30 a 60 unidades: un cinturon de entre
        // seis y diecinueve bodegas de jugador. Da para una carrera con
        // la flota y no para doscientos viajes.
        // Un socorro es una sola roca, asi que le toca ser generosa: un
        // hallazgo puntual paga mas por unidad que un cinturon entero, o
        // no compensaria la prisa.
        mena: (tipo === 'batalla' || tipo === 'patrulla')
            ? Batalla.INTEGRIDAD : (tipo === 'socorro'
                ? 80 + Math.floor(azar() * 121) : 30 + Math.floor(azar() * 31)),
        volumen: tipo === 'escasez'
            ? 500 + Math.floor(azar() * 201) : undefined,
        // Una escasez SUBE el precio; un hallazgo lo baja. Una batalla -y
        // una patrulla, que es una batalla con un solo bando- no tocan
        // ningun precio: lo que hacen es cortar el trafico, y de ahi sale
        // el efecto -en la escasez que los cargueros ya no cubren.
        // Un socorro tampoco toca precios: es un hallazgo de una sola
        // pieza, no una veta que hunda el mercado de la ciudad de al lado.
        impacto: (tipo === 'batalla' || tipo === 'patrulla' || tipo === 'socorro'
                || tipo === 'derelicto') ? 0
            : (tipo === 'escasez'
                ? (0.35 + azar() * 0.25)
                : -(0.25 + azar() * 0.25)),
        semilla: Math.floor(azar() * 1e9),
        // Mas estaciones faciles que dificiles.
        nivel: tipo === 'derelicto' ? (azar() < 0.5 ? 1 : (azar() < 0.65 ? 2 : 3)) : 0,
        inicio: ahora,
        // La escasez dura menos y se corrige antes: es una ventana para
        // aprovecharla, no un estado del mundo.
        duracionEfectoMs: tipo === 'batalla' ? (Ajustes.valor('ev_batalla_min') * 60000)
            : (tipo === 'patrulla' ? (Ajustes.valor('ev_patrulla_min') * 60000)
            : (tipo === 'convoy' ? (Ajustes.valor('ev_convoy_h') * 3600000)
            : (tipo === 'socorro' ? (Ajustes.valor('ev_socorro_min') * 60000)
            : (tipo === 'derelicto' ? (Ajustes.valor('ev_derelicto_min') * 60000)
            : (tipo === 'escasez' ? (Ajustes.valor('ev_escasez_h') * 3600000) : (Ajustes.valor('ev_hallazgo_h') * 3600000)))))),
        duracionRecuperacionMs: tipo === 'batalla' ? (Ajustes.valor('ev_batalla_recup_min') * 60000)
            : (tipo === 'patrulla' ? (Ajustes.valor('ev_patrulla_recup_min') * 60000)
            : (tipo === 'convoy' ? (Ajustes.valor('ev_convoy_recup_h') * 3600000)
            : (tipo === 'socorro' ? (Ajustes.valor('ev_socorro_recup_min') * 60000)
            : (tipo === 'derelicto' ? DERELICTO_RECUPERACION_MS
            : (tipo === 'escasez' ? (Ajustes.valor('ev_escasez_recup_h') * 3600000) : (Ajustes.valor('ev_hallazgo_recup_h') * 3600000)))))),
        texto: redacta(tipo, recurso, ciudad.name, contexto.sistema,
            [Facciones.ficha(bandos[0]).nombre, Facciones.ficha(bandos[1]).nombre]),
    }, ahora);
    return r.ok ? r.evento : null;
}


/**
 * DONDE va un evento de ese tipo alrededor de esa ciudad.
 *
 * Sale del sorteo tal cual estaba, y esta aparte porque ahora hay dos
 * sitios que crean eventos: el sorteo y el buzon del administrador. Si
 * cada uno colocase a su manera, una batalla escrita a mano caeria dentro
 * del planeta o a veinte kilometros de la ciudad que dice estorbar.
 *
 * `azar` se pasa para que el buzon pueda usar uno con semilla: el mismo
 * evento tiene que caer en el mismo sitio en la vista previa del
 * administrador y en el mundo.
 */
function coloca(tipo, ciudad, contexto, azar) {
    const tirada = azar || Math.random;
    const c = contexto.centro || {};
    if ((tipo === 'batalla' || tipo === 'patrulla') && ciudad.nx !== undefined) {
        const r0 = (ciudad.deckRadius || (contexto.radioPlaneta || 7000)) + 1200;
        return { x: (c.x || 0) + ciudad.nx * r0, y: (c.y || 0) + ciudad.ny * r0, z: (c.z || 0) + ciudad.nz * r0 };
    }
    if ((tipo === 'escasez' || tipo === 'convoy') && ciudad.nx !== undefined) {
        const r0 = ciudad.deckRadius || (contexto.radioPlaneta || 7000);
        return { x: (c.x || 0) + ciudad.nx * r0, y: (c.y || 0) + ciudad.ny * r0, z: (c.z || 0) + ciudad.nz * r0 };
    }
    // Una estacion abandonada y una nave de socorro estan "cerca de" su
    // ciudad, que es lo que dice la noticia: en el cielo de la ciudad, a
    // 2,5-4 km sobre la cubierta y desplazadas de lado hasta 2 km, para no
    // caer encima de las torres ni del sitio de una batalla. Con la orbita
    // al azar de los cinturones podian quedar al otro lado del planeta.
    if ((tipo === 'derelicto' || tipo === 'socorro') && ciudad.nx !== undefined) {
        const r0 = (ciudad.deckRadius || (contexto.radioPlaneta || 7000)) + 2500 + tirada() * 1500;
        // Dos ejes tangentes a la superficie sobre la ciudad.
        const ref = Math.abs(ciudad.ny) < 0.9 ? [0, 1, 0] : [1, 0, 0];
        let ux = ref[1] * ciudad.nz - ref[2] * ciudad.ny;
        let uy = ref[2] * ciudad.nx - ref[0] * ciudad.nz;
        let uz = ref[0] * ciudad.ny - ref[1] * ciudad.nx;
        const lu = Math.hypot(ux, uy, uz) || 1;
        ux /= lu; uy /= lu; uz /= lu;
        const vx = ciudad.ny * uz - ciudad.nz * uy;
        const vy = ciudad.nz * ux - ciudad.nx * uz;
        const vz = ciudad.nx * uy - ciudad.ny * ux;
        const ang = tirada() * Math.PI * 2;
        const lado = 800 + tirada() * 1200;
        const a = Math.cos(ang) * lado, b = Math.sin(ang) * lado;
        return {
            x: (c.x || 0) + ciudad.nx * r0 + ux * a + vx * b,
            y: (c.y || 0) + ciudad.ny * r0 + uy * a + vy * b,
            z: (c.z || 0) + ciudad.nz * r0 + uz * a + vz * b,
        };
    }
    const radio = (contexto.radioPlaneta || 7000) + 2500 + tirada() * 2500;
    const ang = tirada() * Math.PI * 2;
    const alt = (tirada() - 0.5) * 2000;
    return { x: (c.x || 0) + Math.cos(ang) * radio, y: (c.y || 0) + alt, z: (c.z || 0) + Math.sin(ang) * radio };
}


/**
 * Una firma de lo que hay en los libros de cuentas ahora mismo.
 *
 * Existe para saber CUANDO hay que escribir el archivo. Antes solo se
 * guardaba al aparecer o morir un evento, o sea que todo lo que pasa
 * DENTRO de uno -la veta que se vacia, las naves que caen en una batalla,
 * la carga que llega a una ciudad- no llegaba al disco hasta que por
 * casualidad se sorteara otro. Un reinicio en medio devolvia el cinturon a
 * como estaba la ultima vez que hubo suerte.
 *
 * Se compara la firma y no los objetos enteros porque esto se mira cada
 * pocos segundos y no merece serializar tres eventos para no escribir
 * nada.
 */
function firma(lista) {
    let s = '';
    for (const ev of lista || []) {
        s += ev.id + ':' + restante(ev) + ':' + (ev.movido || 0)
            + ':' + (ev.anunciado ? 1 : 0) + ':' + (ev.planetaNombre || '')
            + ':' + (ev.cajasAbiertas ? ev.cajasAbiertas.length : 0)
            + ':' + (ev.bolsas ? JSON.stringify(ev.bolsas).length : 0)
            + ':' + (ev.enemigosMuertos ? ev.enemigosMuertos.length : 0)
            + ':' + (ev.puertasAbiertas ? ev.puertasAbiertas.length : 0)
            + ':' + (ev.peligrosFuera ? ev.peligrosFuera.length : 0) + '|';
    }
    return s;
}


// ------------------------------------------------------------
//  Guardado
//
//  Los eventos vivos se guardan para que un reinicio no borre la
//  historia del mundo. Mismo patron que las partidas: un solo JSON,
//  escrito a un temporal y renombrado, que es atomico.
// ------------------------------------------------------------

function carga(ahora) {
    try {
        if (!fs.existsSync(ARCHIVO)) return [];
        const bruto = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
        if (!bruto || bruto.version !== VERSION || !Array.isArray(bruto.eventos)) {
            return [];
        }
        // Se vuelven a validar al cargar: un archivo de otra version, o
        // tocado a mano, no puede meter un evento imposible en el mundo.
        const out = [];
        for (const b of bruto.eventos) {
            // Las vetas y lo entregado van dentro de b, asi que se
            // recuperan solos al revalidar. Es lo que hace que un
            // reinicio a media hora del evento no rellene el cinturon.
            const r = valida(Object.assign({}, b, {
                duracionEfectoMs: b.finEfecto - b.inicio,
                duracionRecuperacionMs: b.finRecuperacion - b.finEfecto,
                // Un archivo de antes de que existiera `anunciado`: todo
                // lo que ya habia empezado se anuncio en su dia, porque
                // entonces la noticia salia al crearse. Sin esto, el
                // primer arranque con esta version repetiria todos los
                // titulares en curso.
                anunciado: b.anunciado === undefined
                    ? ahora >= b.inicio : b.anunciado,
            }), ahora);
            if (r.ok && vivo(r.evento, ahora)) out.push(r.evento);
        }
        return out;
    } catch (e) {
        console.log('[EVENTOS] no se pudo leer la cola: ' + e.message);
        return [];
    }
}


function guarda(lista) {
    try {
        if (!fs.existsSync(DIR)) fs.mkdirSync(DIR, { recursive: true });
        fs.writeFileSync(TEMPORAL,
            JSON.stringify({ version: VERSION, eventos: lista }, null, 1));
        fs.renameSync(TEMPORAL, ARCHIVO);
    } catch (e) {
        console.log('[EVENTOS] no se pudo guardar la cola: ' + e.message);
    }
}


/**
 * Lo que se le manda al cliente de un evento.
 *
 * Lista blanca explicita, no el objeto entero: el evento lleva semilla y
 * fechas internas que no le hacen falta a nadie fuera, y mandar el
 * objeto tal cual es como se acaba dependiendo por accidente de un campo
 * que un dia se renombra.
 *
 * Va el SITIO porque sin el la noticia es un mensaje sobre algo que no
 * se puede encontrar: el cinturon aparece en orbita alta y el radar
 * alcanza nueve kilometros.
 */
function resumen(ev) {
    return {
        id: ev.id,
        tipo: ev.tipo,
        texto: ev.texto,
        sistema: ev.sistema,
        recurso: ev.recurso,
        ciudad: ev.ciudadNombre,
        planeta: ev.planetaNombre || '',
        ciudadId: ev.ciudadId,
        x: ev.x, y: ev.y, z: ev.z,
        hasta: ev.finEfecto,
        // CUANTO QUEDA. Sin esto la flota trabaja a escondidas: el
        // cinturon se vacia y el piloto no tiene forma de saber que llega
        // tarde hasta que esta alli. Es un numero, no un adorno.
        volumen: ev.volumen,
        restante: restante(ev),
        resto: Number(resto(ev).toFixed(3)),
        // De una batalla lo que se quiere saber es como va, y eso son dos
        // numeros, no uno: la suma no dice nada porque no distingue "van
        // empatados" de "uno ya perdio".
        faccionA: ev.faccionA || '',
        faccionB: ev.faccionB || '',
        fuerzaA: fuerzaDe(ev, 'a'),
        fuerzaB: fuerzaDe(ev, 'b'),
        resuelta: batallaResuelta(ev),
        // Un descubrimiento se va a un sitio; una escasez, a una ciudad.
        // El cliente necesita saberlo para decidir a que apunta.
        conCinturon: ev.cuantos > 0,
        nivel: ev.nivel || 0,
    };
}


module.exports = {
    valida,
    resumen,
    ponPlaneta,
    nombreCortoPlaneta,
    TIPOS,
    vivo,
    vivos,
    enEfecto,
    fuerza,
    restante,
    resto,
    consumido,
    firma,
    fuerzaDe,
    batallaResuelta,
    ganador,
    navegable,
    empezado,
    enCurso,
    coloca,
    peligros,
    extraeDeVeta,
    entrega,
    modificadorPrecio,
    preciosDe,
    asteroidesDe,
    idsAsteroides,
    redacta,
    sortea,
    carga,
    guarda,
    INTERVALO_SORTEO_MS,
    DERELICTO_PRIMERO_MS,
    DERELICTO_REPOSICION_MS,
    PROBABILIDAD_SORTEO,
    MAX_VIVOS,
    MAX_ASTEROIDES,
    MOD_MINIMO,
    MOD_MAXIMO,
    MAX_VOLUMEN,
    DEMANDA_POR_DEFECTO,
    MAX_BANDO,
    TIPOS,
    MIN_MENA,
    MAX_MENA,
    MAX_IMPACTO,
    MIN_EFECTO_MS,
    MAX_EFECTO_MS,
    MAX_RECUPERACION_MS,
    MAX_TEXTO,
    EFECTO_POR_DEFECTO_MS,
    RECUPERACION_POR_DEFECTO_MS,
    ESCASEZ_EFECTO_MS,
    ESCASEZ_RECUPERACION_MS,
    BATALLA_EFECTO_MS,
    BATALLA_RECUPERACION_MS,
    PATRULLA_EFECTO_MS,
    PATRULLA_RECUPERACION_MS,
    CONVOY_EFECTO_MS,
    CONVOY_RECUPERACION_MS,
    SOCORRO_EFECTO_MS,
    SOCORRO_RECUPERACION_MS,
    DERELICTO_EFECTO_MS,
    DERELICTO_RECUPERACION_MS,
};
