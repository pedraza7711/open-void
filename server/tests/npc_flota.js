/**
 * LA FLOTA SE LLEVA LA VETA
 *
 *     node server/tests/npc_flota.js
 *
 * Aqui se mide lo unico que de verdad importa de los NPC mineros: que el
 * precio se recupere PORQUE ALGUIEN SE LLEVO EL MINERAL, y no porque
 * venciera un plazo. Se simula un evento entero -horas de juego en unos
 * milisegundos- y se comprueba que:
 *
 *   - la veta se vacia sola porque la flota pica y descarga,
 *   - el precio vuelve a lo normal a la vez y por eso mismo,
 *   - el que llega tarde se encuentra menos piedras, no piedras vacias,
 *   - NADA aparece ni desaparece delante de un piloto,
 *   - y un reinicio no rellena el cinturon.
 *
 * Ademas se fija el RITMO, que es una decision de diseño y no una regla de
 * codigo: la flota tiene que tardar en llevarse la veta algo del orden de
 * la mitad de la ventana del evento. Si tarda diez minutos, llegar tarde
 * es lo normal y el evento no sirve; si tarda mas que la ventana, la flota
 * es decorado y el precio vuelve a depender del reloj. Es el mismo tipo de
 * comprobacion que hace progresion.js con lo que cuesta la primera bodega,
 * y esta aqui por lo mismo: se rompe sola en cuanto alguien toca un numero.
 *
 * El mundo es de mentira -un Map, tres puntos y ninguna fisica- porque lo
 * que se prueba es la faena. Que el cableado con el servidor de verdad
 * funcione lo prueba server/tests/npc_en_juego.js, que es donde se rompen
 * las cosas.
 */

const Eventos = require('../eventos.js');
const Flota = require('../npc_flota.js');
const Economy = require('../economy.js');
const NpcAI = require('../npc_ai.js');
const Facciones = require('../facciones.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const CIUDAD = { x: 0, y: 0, z: 0 };
const CINTURON = { x: 3000, y: 200, z: 0 };
const ENTRADA = { x: 4200, y: 400, z: 900 };
// El paso de la simulacion. Un segundo por vuelta: hay que poder simular
// una hora de juego, y con la decima de segundo del servidor de verdad
// serian treinta y seis mil vueltas por prueba. Nada de lo que se mide
// aqui depende del paso -no hay inercia ni fisica-, y el banco de juego
// corre con el paso de verdad.
const PASO = 1.0;


function nuevoEvento(campos) {
    const ahora = Date.now();
    const r = Eventos.valida(Object.assign({
        tipo: 'descubrimiento',
        sistema: 'Jita',
        planetaId: 'planet_jita_1',
        ciudadId: 'ciudad_banco',
        ciudadNombre: 'Ciudad del banco',
        recurso: 'Feldespato',
        x: CINTURON.x, y: CINTURON.y, z: CINTURON.z,
        cuantos: 5, mena: 40, impacto: -0.5, semilla: 4242,
        inicio: ahora,
        duracionEfectoMs: 2 * 60 * 60 * 1000,
        duracionRecuperacionMs: 60 * 60 * 1000,
        texto: 'Veta del banco.',
    }, campos), ahora);
    if (!r.ok) throw new Error('el evento del banco no valida: ' + r.razon);
    return r.evento;
}


/**
 * El mundo de mentira. Imita lo que hace server.js con las rocas -crearlas
 * segun el libro del evento y retirarlas cuando nadie mire- porque es
 * justo lo que la flota necesita tener delante.
 */
function mundo(ev, jugadores, sitios) {
    const naves = new Map();
    const yo = {
        naves: naves,
        // EL RELOJ DE LA SIMULACION, y que avance no es un detalle: la
        // flota espera veinticinco segundos entre dar de alta una nave y
        // la siguiente, para que no aparezcan en formacion. Con el reloj
        // parado esa espera no vencia NUNCA y todo lo de aqui se medía con
        // un solo minero en vez de dos. Se vio porque el banco de
        // amontonamiento pedia dos naves y solo habia una.
        reloj: Date.now(),
        jugadores: jugadores || [],
        bajas: [],
        creadas: 0,
        sincroniza: function () {
            const debidas = new Set();
            if (Eventos.enEfecto(ev, yo.reloj)) {
                for (const spec of Eventos.asteroidesDe(ev)) {
                    debidas.add(spec.id);
                    if (naves.has(spec.id)) continue;
                    naves.set(spec.id, {
                        id: spec.id, name: spec.name, systemId: 'Jita',
                        entityType: 'asteroid', isNPC: true,
                        x: spec.x, y: spec.y, z: spec.z,
                        oreType: spec.oreType, oreAmount: spec.oreAmount,
                        maxOre: spec.maxOre, indiceVeta: spec.indice,
                        deEvento: ev.id,
                    });
                }
            }
            for (const [id, ent] of naves) {
                if (!ent.deEvento || debidas.has(id)) continue;
                if (Flota.alguienMira(ent, yo.jugadores, ent.systemId)) continue;
                naves.delete(id);
            }
        },
        ctx: null,
    };
    yo.ctx = {
        ahora: Date.now(),
        dt: PASO,
        eventos: [ev],
        naves: naves,
        flota: [],
        jugadores: yo.jugadores,
        sitiosDe: () => sitios || { ciudad: CIUDAD, cinturon: CINTURON, entrada: ENTRADA },
        crea: (id, nombre, sistema) => {
            const n = {
                id: id, name: nombre, systemId: sistema,
                x: 0, y: 0, z: 0, rotY: 0, rotX: 0, speed: 0,
                isDestroyed: false, entityType: 'ship',
            };
            naves.set(id, n);
            yo.creadas++;
            return n;
        },
        borra: (id) => { naves.delete(id); yo.bajas.push(id); },
    };
    yo.tick = function (vueltas) {
        for (let i = 0; i < (vueltas || 1); i++) {
            yo.reloj += PASO * 1000.0;
            yo.ctx.ahora = yo.reloj;
            yo.sincroniza();
            const flota = [];
            for (const n of naves.values()) if (n.deFlota) flota.push(n);
            yo.ctx.flota = flota;
            yo.ctx.jugadores = yo.jugadores;
            Flota.actualiza(yo.ctx);
        }
    };
    yo.flota = function () {
        const out = [];
        for (const n of naves.values()) if (n.deFlota) out.push(n);
        return out;
    };
    yo.rocas = function () {
        const out = [];
        for (const n of naves.values()) if (n.entityType === 'asteroid') out.push(n);
        return out;
    };
    return yo;
}


// El tiempo de espera entre altas es real, y en el banco no queremos
// esperar veinticinco segundos de reloj de pared.
function sinEspera() { Flota.olvida(); }


// ------------------------------------------------------------
console.log('--- El ritmo de diseño ---');
// ------------------------------------------------------------
{
    // Con el evento tipico que sortea el servidor.
    const hallazgo = nuevoEvento({ cuantos: 6, mena: 45 });
    const paseoMinero = Math.sqrt(
        Math.pow(CINTURON.x - CIUDAD.x, 2) + Math.pow(CINTURON.y - CIUDAD.y, 2));
    const m = Flota.minutosParaAgotar(hallazgo, paseoMinero);
    const v = Flota.minutosDeVentana(hallazgo);
    console.log('       veta de ' + hallazgo.volumen + 'u, ventana de '
        + v.toFixed(0) + ' min, la flota tarda ' + m.toFixed(0) + ' min');
    comprueba('la flota tarda del orden de media ventana en pelar la veta',
        m > v * 0.25 && m < v * 0.85, (m / v).toFixed(2) + ' de la ventana');
    comprueba('y no menos de veinte minutos, que si no llegar tarde es lo normal',
        m >= 20, m.toFixed(0) + ' min');

    const escasez = nuevoEvento({
        tipo: 'escasez', recurso: 'Piroxeno', impacto: 0.5,
        duracionEfectoMs: 3 * 60 * 60 * 1000,
    });
    const m2 = Flota.minutosParaAgotar(escasez, 4500);
    const v2 = Flota.minutosDeVentana(escasez);
    console.log('       deficit de ' + escasez.volumen + 'u, ventana de '
        + v2.toFixed(0) + ' min, los cargueros tardan ' + m2.toFixed(0) + ' min');
    comprueba('los cargueros tardan del orden de media ventana en cubrirla',
        m2 > v2 * 0.25 && m2 < v2 * 0.85, (m2 / v2).toFixed(2) + ' de la ventana');
}


// ------------------------------------------------------------
console.log('');
console.log('--- Salen a por ella ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({});
    const m = mundo(ev, []);
    m.tick(1);
    comprueba('al anunciarse la veta sale un minero', m.flota().length === 1,
        m.flota().length + ' naves');
    const uno = m.flota()[0];
    comprueba('y entra por la puerta, no en medio del cinturon',
        Math.abs(uno.x - ENTRADA.x) < 1 && Math.abs(uno.z - ENTRADA.z) < 1,
        '(' + uno.x.toFixed(0) + ', ' + uno.z.toFixed(0) + ')');
    comprueba('con su oficio puesto', uno.oficio === 'minero', String(uno.oficio));
    comprueba('y con un modelo que el cliente pueda traducir a malla',
        uno.modelo === 'minero_ligero', String(uno.modelo));
    comprueba('desarmado: es un civil',
        uno.weaponDamage === 0 && uno.weaponRange === 0);
    // Y con su BANDO puesto, que no es lo mismo que ir desarmado. Una nave
    // NPC sin faccion se toma por pirata -es el defecto que mantiene
    // funcionando el mundo viejo-, asi que un minero sin bando hacia tres
    // destrozos a la vez: los piratas lo dejaban en paz por creerlo de los
    // suyos, la guardia le disparaba, y la propia flota se marcaba a si
    // misma como zona de combate y se bloqueaba el trabajo.
    comprueba('y del bando civil, no del de nadie',
        Facciones.de(uno) === 'civil', Facciones.de(uno));
    comprueba('asi que un pirata si le dispara',
        Facciones.esHostil('pirata', Facciones.de(uno)));
    comprueba('y la guardia no',
        !Facciones.esHostil('guardia', Facciones.de(uno)));
    comprueba('ni el minero es un peligro para otro minero',
        !Facciones.esHostil(Facciones.de(uno), 'civil'));

    // El segundo TARDA, pero llega. Una flota que aparece entera en el
    // mismo tick entra en formacion militar; una que nunca completa el
    // segundo deja la mitad del trabajo sin hacer, y eso estuvo pasando en
    // este banco con el reloj parado.
    m.tick(10);
    comprueba('el segundo no aparece pegado al primero',
        m.flota().length === 1, m.flota().length + ' naves a los 10 s');
    m.tick(25);
    comprueba('pero acaba saliendo', m.flota().length === 2,
        m.flota().length + ' naves a los 35 s');
}


// ------------------------------------------------------------
console.log('');
console.log('--- No aparecen delante del morro ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({});
    // Un piloto parado justo en la puerta de entrada.
    const yo = { id: 'yo', systemId: 'Jita', entityType: 'ship',
        x: ENTRADA.x, y: ENTRADA.y, z: ENTRADA.z };
    const m = mundo(ev, [yo]);
    m.tick(20);
    comprueba('con un piloto en la puerta no se da de alta a nadie',
        m.flota().length === 0, m.flota().length + ' naves');

    // Y en cuanto se va, salen.
    yo.x = ENTRADA.x + Flota.VISTA + 500;
    m.tick(2);
    comprueba('en cuanto se aparta, sale la flota', m.flota().length === 1,
        m.flota().length + ' naves');
}


// ------------------------------------------------------------
console.log('');
console.log('--- Se la llevan, y el precio vuelve por eso ---');
// ------------------------------------------------------------
let segundosDeVerdad = 0;
{
    sinEspera();
    const ev = nuevoEvento({ cuantos: 5, mena: 40 });
    const ahora = Date.now();
    const base = Economy.priceFor('refineria', 'Feldespato');
    const alPrincipio = Eventos.preciosDe([ev], 'refineria', ev.ciudadId, ahora);
    comprueba('mientras la veta esta entera el precio esta hundido',
        alPrincipio.Feldespato < base * 0.7,
        alPrincipio.Feldespato + ' frente a ' + base);

    const m = mundo(ev, []);
    let vueltas = 0;
    const TOPE = 60 * 60 * 4;   // cuatro horas simuladas, de sobra
    while (Eventos.restante(ev) > 0 && vueltas < TOPE) {
        m.tick(1);
        vueltas++;
    }
    segundosDeVerdad = vueltas;
    comprueba('la flota deja la veta a cero sin ayuda de nadie',
        Eventos.restante(ev) === 0, Eventos.restante(ev) + 'u en ' + vueltas + ' s');
    const minutos = vueltas / 60;
    comprueba('y tarda lo que dice el diseño, no lo que sale',
        minutos > 25 && minutos < 100, minutos.toFixed(0) + ' min');

    // Lo que se queria: el precio ha vuelto, y el reloj no ha tenido nada
    // que ver -la ventana del evento son dos horas y sigue abierta.
    comprueba('la ventana del evento sigue abierta', Eventos.enEfecto(ev, Date.now()));
    const alFinal = Eventos.preciosDe([ev], 'refineria', ev.ciudadId, Date.now());
    comprueba('y aun asi el precio ha vuelto a lo normal',
        alFinal.Feldespato === base, alFinal.Feldespato + ' de ' + base);
    comprueba('porque la fuerza del evento la marca el libro, no el reloj',
        Eventos.fuerza(ev, Date.now()) === 0,
        'fuerza ' + Eventos.fuerza(ev, Date.now()));

    // Y el cinturon esta PELADO: no quedan piedras, no quedan piedras
    // vacias. Hace falta un tick mas porque la piedra que se acaba de
    // vaciar se retira al principio del siguiente, no en el mismo en que
    // se saco la ultima unidad: es lo mismo que hace el servidor.
    m.tick(1);
    comprueba('el cinturon se queda sin piedras, no con piedras vacias',
        Eventos.asteroidesDe(ev).length === 0
        && m.rocas().length === 0,
        Eventos.asteroidesDe(ev).length + ' en el libro, '
        + m.rocas().length + ' en el mundo');
}


// ------------------------------------------------------------
console.log('');
console.log('--- Nadie se mete dentro de nada ---');
// ------------------------------------------------------------
{
    // ESTE ES EL BANCO QUE FALTABA, y lo dijo el juego: el radar marcaba
    // "Minero a 11 m" y no habia nada que ver. Los dos mineros estaban en
    // las coordenadas EXACTAS del asteroide, dentro de la piedra y dentro
    // el uno del otro.
    //
    // La causa es de las que no se ven leyendo: la nave vuela hacia el
    // punto y solo comprueba si puede picar DESPUES de moverse, asi que
    // sigue acercandose hasta llegar al centro. Y como la roca mas cercana
    // lo es para los dos mineros, los dos iban a la misma.
    sinEspera();
    const ev = nuevoEvento({ cuantos: 5, mena: 40 });
    const m = mundo(ev, []);
    // Hasta que los dos esten trabajando de verdad.
    m.tick(60 * 12);
    const flota = m.flota();
    comprueba('hay dos mineros en faena', flota.length === 2,
        flota.length + ' naves');

    let pegado = Infinity;
    let entreNaves = Infinity;
    for (const n of flota) {
        for (const r of m.rocas()) {
            pegado = Math.min(pegado, Math.sqrt(
                Math.pow(n.x - r.x, 2) + Math.pow(n.y - r.y, 2)
                + Math.pow(n.z - r.z, 2)));
        }
    }
    for (let i = 0; i < flota.length; i++) {
        for (let j = i + 1; j < flota.length; j++) {
            entreNaves = Math.min(entreNaves, Math.sqrt(
                Math.pow(flota[i].x - flota[j].x, 2)
                + Math.pow(flota[i].y - flota[j].y, 2)
                + Math.pow(flota[i].z - flota[j].z, 2)));
        }
    }
    comprueba('ningun minero esta dentro de una piedra', pegado > 40,
        'lo mas cerca de una roca: ' + pegado.toFixed(1) + ' u');
    comprueba('ni dos mineros en el mismo sitio', entreNaves > 30,
        'lo mas cerca entre naves: ' + entreNaves.toFixed(1) + ' u');
    // Y a la vez lo bastante cerca para picar, que es lo que se estropea
    // si uno se pasa de prudente con la distancia.
    comprueba('pero si lo bastante cerca para trabajar',
        Eventos.restante(ev) < ev.volumen,
        (ev.volumen - Eventos.restante(ev)) + 'u sacadas');

    // Y cada uno a su piedra: si los dos pican la misma, el cinturon se
    // vacia de una en una y el resto se queda intacto.
    const rocas = new Set(flota.map((n) => n.rocaNpc).filter((x) => x));
    comprueba('y cada uno a una piedra distinta', rocas.size === flota.length,
        Array.from(rocas).join(', '));
}


// ------------------------------------------------------------
console.log('');
console.log('--- El que llega tarde se lo encuentra pelado ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({ cuantos: 6, mena: 40 });
    const m = mundo(ev, []);
    m.tick(1);
    m.sincroniza();
    const alPrincipio = m.rocas().length;
    // Media hora de flota trabajando.
    m.tick(60 * 40);
    m.sincroniza();
    const luego = m.rocas().length;
    comprueba('a la media hora hay menos piedras que al principio',
        luego < alPrincipio, alPrincipio + ' -> ' + luego + ' piedras');
    comprueba('y las que quedan tienen mineral de verdad',
        m.rocas().every((r) => r.oreAmount > 0),
        m.rocas().map((r) => r.oreAmount).join(', '));
}


// ------------------------------------------------------------
console.log('');
console.log('--- Nada se esfuma delante de nadie ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({ cuantos: 1, mena: 40 });
    // El piloto empieza lejos: si estuviera en la puerta no saldria nadie
    // y no habria nada que ver desaparecer.
    const yo = { id: 'yo', systemId: 'Jita', entityType: 'ship',
        x: 90000, y: 0, z: 0 };
    const m = mundo(ev, [yo]);
    m.tick(5);
    comprueba('sale un minero con el piloto lejos', m.flota().length === 1,
        m.flota().length + ' naves');

    // Y ahora se acaba la faena de golpe -da igual como: la veta se agoto,
    // el plazo vencio- y el piloto esta justo en la puerta por la que la
    // flota se va. Es el momento exacto en el que la forma facil borraria
    // una nave delante de sus ojos.
    Eventos.extraeDeVeta(ev, 0, 999);
    comprueba('la veta se agota', Eventos.restante(ev) === 0);
    yo.x = ENTRADA.x; yo.y = ENTRADA.y; yo.z = ENTRADA.z;
    m.tick(60 * 10);
    comprueba('con el piloto en la puerta NO se borran: se quedan a la vista',
        m.flota().length > 0, m.flota().length + ' naves');
    // Y en cuanto se aparta, se van.
    yo.x = ENTRADA.x + Flota.VISTA + 1000;
    m.tick(30);
    comprueba('cuando se aparta, la flota desaparece (ya lejos y sin testigos)',
        m.flota().length === 0, m.flota().length + ' naves');
}

{
    sinEspera();
    // Y lo mismo con las piedras: la ventana se cierra con un piloto
    // encima del cinturon.
    const ahora = Date.now();
    const ev = nuevoEvento({ cuantos: 4, mena: 40, inicio: ahora - 61000,
        duracionEfectoMs: 60 * 1000, duracionRecuperacionMs: 60 * 60 * 1000 });
    comprueba('la ventana de este evento ya se cerro',
        !Eventos.enEfecto(ev, ahora));
    const yo = { id: 'yo', systemId: 'Jita', entityType: 'ship',
        x: CINTURON.x, y: CINTURON.y, z: CINTURON.z };
    // Se meten a mano las piedras que habria si el evento estuviera
    // abierto, que es la situacion de verdad: estaban ahi y el plazo
    // vencio con el piloto delante.
    const m = mundo(ev, [yo]);
    for (const spec of Eventos.asteroidesDe(ev)) {
        m.naves.set(spec.id, {
            id: spec.id, name: spec.name, systemId: 'Jita',
            entityType: 'asteroid', isNPC: true,
            x: spec.x, y: spec.y, z: spec.z,
            oreType: spec.oreType, oreAmount: spec.oreAmount,
            maxOre: spec.maxOre, indiceVeta: spec.indice, deEvento: ev.id,
        });
    }
    const habia = m.rocas().length;
    m.sincroniza();
    comprueba('con el piloto encima, las piedras se quedan aunque el plazo pasara',
        m.rocas().length === habia, habia + ' -> ' + m.rocas().length);
    // Se marcha.
    yo.x = CINTURON.x + Flota.VISTA + 1000;
    m.sincroniza();
    comprueba('y se retiran cuando se va', m.rocas().length === 0,
        m.rocas().length + ' piedras');
}


// ------------------------------------------------------------
console.log('');
console.log('--- No se ataja por dentro del planeta ---');
// ------------------------------------------------------------
{
    // Lo que se vio en el servidor de verdad: el minero salia de la
    // entrada, ponia rumbo a la ciudad y como la ciudad estaba al otro
    // lado, cruzaba el planeta por el centro. Y de paso el bucle de
    // aterrizaje lo daba por posado en medio de un casquete polar.
    sinEspera();
    const CENTRO = { x: 0, y: 0, z: 0 };
    const RADIO = 7000;
    const planeta = {
        // La ciudad a un lado y el cinturon al otro: el caso peor, y el
        // que sale solo la mitad de las veces.
        ciudad: { x: RADIO + 350, y: 0, z: 0 },
        cinturon: { x: -(RADIO + 3000), y: 300, z: 0 },
        entrada: { x: 0, y: 1000, z: RADIO + 4500 },
        centro: CENTRO, radioSuelo: RADIO + 400, radioAlto: RADIO + 4500,
    };
    comprueba('el camino recto de la ciudad al cinturon atraviesa el planeta',
        Flota.atajaPorDentro(planeta.ciudad, planeta.cinturon, CENTRO, RADIO + 400));

    const ev = nuevoEvento({ cuantos: 3, mena: 40,
        x: planeta.cinturon.x, y: planeta.cinturon.y, z: planeta.cinturon.z });
    const m = mundo(ev, [], planeta);
    let masCerca = Infinity;
    let vueltas = 0;
    // Lo bastante para dos viajes enteros de ida y vuelta.
    while (vueltas < 60 * 60 && Eventos.restante(ev) > ev.volumen - 60) {
        m.tick(1);
        vueltas++;
        for (const n of m.flota()) {
            masCerca = Math.min(masCerca, Math.sqrt(
                n.x * n.x + n.y * n.y + n.z * n.z));
        }
    }
    comprueba('y aun asi ninguna nave de la flota entra en el planeta',
        masCerca >= RADIO, 'lo mas cerca que pasa: ' + masCerca.toFixed(0)
        + ' del centro (el planeta mide ' + RADIO + ')');
    comprueba('pero llega a descargar de verdad sobre la plataforma',
        Eventos.restante(ev) < ev.volumen,
        (ev.volumen - Eventos.restante(ev)) + 'u sacadas en '
        + (vueltas / 60).toFixed(0) + ' min');
}


// ------------------------------------------------------------
console.log('');
console.log('--- La escasez se cubre porque llega carga ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({
        tipo: 'escasez', recurso: 'Piroxeno', impacto: 0.5, volumen: 100,
        duracionEfectoMs: 3 * 60 * 60 * 1000,
    });
    const base = Economy.priceFor('astillero', 'Piroxeno');
    const antes = Eventos.preciosDe([ev], 'astillero', ev.ciudadId, Date.now());
    comprueba('al faltar mineral, la ciudad paga de mas',
        antes.Piroxeno > base * 1.3, antes.Piroxeno + ' frente a ' + base);

    const m = mundo(ev, []);
    let vueltas = 0;
    while (Eventos.restante(ev) > 0 && vueltas < 60 * 60 * 4) {
        m.tick(1);
        vueltas++;
    }
    comprueba('los cargueros la cubren del todo', Eventos.restante(ev) === 0,
        Eventos.restante(ev) + 'u en ' + (vueltas / 60).toFixed(0) + ' min');
    comprueba('sin pasarse de lo que hacia falta',
        ev.movido === ev.volumen, ev.movido + ' de ' + ev.volumen);
    const luego = Eventos.preciosDe([ev], 'astillero', ev.ciudadId, Date.now());
    comprueba('y el precio vuelve a lo normal con la ventana aun abierta',
        luego.Piroxeno === base && Eventos.enEfecto(ev, Date.now()),
        luego.Piroxeno + ' de ' + base);
}


// ------------------------------------------------------------
console.log('');
console.log('--- Un reinicio no rellena el cinturon ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({ cuantos: 5, mena: 40 });
    const m = mundo(ev, []);
    m.tick(60 * 25);
    const quedaba = Eventos.restante(ev);
    comprueba('la flota se ha llevado algo pero no todo',
        quedaba > 0 && quedaba < ev.volumen, quedaba + ' de ' + ev.volumen);

    // Lo que hace el servidor al arrancar: leer el evento del disco y
    // volver a validarlo. Es donde se perdia la cuenta.
    const guardado = JSON.parse(JSON.stringify(ev));
    const r = Eventos.valida(Object.assign({}, guardado, {
        duracionEfectoMs: guardado.finEfecto - guardado.inicio,
        duracionRecuperacionMs: guardado.finRecuperacion - guardado.finEfecto,
    }), Date.now());
    comprueba('tras el reinicio sigue faltando lo mismo',
        r.ok && Eventos.restante(r.evento) === quedaba,
        Eventos.restante(r.evento) + ' vs ' + quedaba);
    comprueba('y las piedras vuelven como estaban, no enteras',
        Eventos.asteroidesDe(r.evento).length === Eventos.asteroidesDe(ev).length
        && JSON.stringify(r.evento.vetas) === JSON.stringify(ev.vetas),
        JSON.stringify(r.evento.vetas));
}


// ------------------------------------------------------------
console.log('');
console.log('--- El jugador pica del mismo libro ---');
// ------------------------------------------------------------
{
    const ev = nuevoEvento({ cuantos: 2, mena: 40 });
    const base = Economy.priceFor('refineria', 'Feldespato');
    // Un piloto se lleva la veta entera el solo.
    let saco = 0;
    for (let i = 0; i < 2; i++) {
        while (ev.vetas[i] > 0) saco += Eventos.extraeDeVeta(ev, i, 1);
    }
    comprueba('lo que saca el jugador sale del mismo sitio', saco === ev.volumen,
        saco + 'u de ' + ev.volumen);
    const p = Eventos.preciosDe([ev], 'refineria', ev.ciudadId, Date.now());
    comprueba('y hunde el evento igual que lo hundiria la flota',
        p.Feldespato === base, p.Feldespato + ' de ' + base);
}


// ------------------------------------------------------------
console.log('');
console.log('--- Son civiles ---');
// ------------------------------------------------------------
{
    sinEspera();
    const ev = nuevoEvento({});
    const m = mundo(ev, []);
    m.tick(2);
    const minero = m.flota()[0];
    // Un jugador pegado al minero: si el sistema de combate lo tocase,
    // esto es lo que lo dispararia.
    const victima = {
        id: 'victima', name: 'Piloto', systemId: 'Jita', entityType: 'ship',
        isNPC: false, isDestroyed: false, isLanded: false,
        x: minero.x + 20, y: minero.y, z: minero.z,
        shield: 100, armor: 100, hull: 100, maxSpeed: 20,
    };
    m.naves.set('victima', victima);
    NpcAI.updateAllNpcs(m.naves, () => {});
    comprueba('la IA de combate no toca a un minero',
        minero.aiState === undefined && !minero.isFiringWeapon,
        'aiState ' + String(minero.aiState));
    comprueba('y el jugador sale sin un rasguño',
        victima.hull === 100 && victima.shield === 100);
}


console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
