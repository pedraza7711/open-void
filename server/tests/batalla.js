/**
 * DOS FLOTAS SE MATAN, Y ESO TIENE CONSECUENCIAS
 *
 *     node server/tests/batalla.js
 *
 * Lo que se mide, en orden de importancia:
 *
 *   - que un NPC dispare por BANDO y no por "es un jugador". Es el cambio
 *     de fondo: la IA de combate llevaba desde siempre con una sola regla,
 *     "ataca a lo que no sea NPC", y por eso dos NPC no se habian
 *     disparado nunca.
 *   - que una batalla TERMINE, y termine porque un bando se queda sin
 *     naves, no porque venza un plazo.
 *   - que el jugador pueda inclinarla. Una batalla que se resuelve igual
 *     estes o no es una animacion cara.
 *   - que lo que cae deje RESTOS con carga, que es el motivo para meterse.
 *   - y que mientras dure, la flota civil no pase por ahi: de ahi sale
 *     toda la economia de una batalla, sin tocar un solo precio.
 *
 * El mundo es de mentira -un Map y ninguna fisica- pero la IA de combate
 * es la de verdad: npc_ai.js sin tocar. El cableado con el servidor lo
 * prueba server/tests/batalla_en_juego.js.
 */

const Eventos = require('../eventos.js');
const Facciones = require('../facciones.js');
const Batalla = require('../batalla.js');
const Flota = require('../npc_flota.js');
const NpcAI = require('../npc_ai.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

// npc_ai corre a decimas de segundo fijas: cada vuelta es 0,1 s.
const DT = 0.1;


/** Lo minimo que una nave necesita para existir en este banco. */
function nave(id, nombre, extra) {
    return Object.assign({
        id: id, name: nombre, systemId: 'Jita', entityType: 'ship',
        x: 0, y: 0, z: 0, vx: 0, vy: 0, vz: 0, rotX: 0, rotY: 0,
        speed: 0, maxSpeed: 20,
        maxShield: 100, shield: 100, maxArmor: 100, armor: 100,
        maxHull: 100, hull: 100, maxCapacitor: 100, capacitor: 100,
        isNPC: false, isDestroyed: false, isLanded: false,
        weaponCooldown: 0, isFiringWeapon: false, lockedTargetId: null,
    }, extra || {});
}


function nuevaBatalla(campos) {
    const ahora = Date.now();
    const r = Eventos.valida(Object.assign({
        tipo: 'batalla', sistema: 'Jita', planetaId: 'planet_jita_1',
        ciudadId: 'ciudad_banco', ciudadNombre: 'Ciudad del banco',
        recurso: 'Pyroxeres',
        x: 0, y: 0, z: 0,
        cuantos: 6, bandoA: 3, mena: Batalla.INTEGRIDAD,
        faccionA: 'guardia', faccionB: 'pirata',
        impacto: 0, semilla: 1234,
        inicio: ahora,
        duracionEfectoMs: 30 * 60 * 1000,
        duracionRecuperacionMs: 10 * 60 * 1000,
        texto: 'Combate del banco.',
    }, campos), ahora);
    if (!r.ok) throw new Error('la batalla del banco no valida: ' + r.razon);
    return r.evento;
}


/**
 * El mundo. `tick` hace lo mismo que el bucle del servidor y en el mismo
 * orden: primero la IA de combate, despues pasar al libro lo que queda y
 * convertir en restos lo que ha caido.
 */
function mundo(ev) {
    const naves = new Map();
    const yo = { naves: naves, restos: [], ahora: Date.now() };

    yo.crea = function () {
        for (const spec of Batalla.navesDe(ev)) {
            if (naves.has(spec.id)) continue;
            const n = nave(spec.id, spec.name);
            Batalla.viste(n, spec, ev);
            naves.set(spec.id, n);
        }
    };

    yo.tick = function (vueltas) {
        for (let i = 0; i < (vueltas || 1); i++) {
            yo.ahora += DT * 1000;
            yo.crea();
            // La misma recarga pasiva que el bucle del servidor, con la
            // misma regla. Sin esto el banco no puede ver el fallo que mas
            // duele de una batalla: que no termine nunca.
            for (const n of naves.values()) {
                if (!n.deBatalla) continue;
                if (!Batalla.recargaEscudo(n)) continue;
                n.shield = Math.min(n.maxShield, n.shield + 0.3);
            }
            NpcAI.updateAllNpcs(naves, function () {});
            for (const id of Batalla.idsNaves(ev)) {
                const n = naves.get(id);
                if (!n) continue;
                if (!Batalla.apunta(ev, n)) continue;
                const spec = Batalla.restosDe(ev, n, yo.ahora);
                naves.set(spec.id, Object.assign(nave(spec.id, spec.name), {
                    entityType: 'asteroid', isNPC: true, maxSpeed: 0,
                    x: spec.x, y: spec.y, z: spec.z,
                    oreType: spec.oreType, oreAmount: spec.oreAmount,
                    esResto: true, caduca: spec.caduca,
                }));
                yo.restos.push(spec);
                naves.delete(id);
            }
        }
    };

    yo.vivas = function (faccion) {
        const out = [];
        for (const n of naves.values()) {
            if (n.deBatalla && (!faccion || n.faccion === faccion)) out.push(n);
        }
        return out;
    };
    return yo;
}


// ------------------------------------------------------------
console.log('--- Quien le dispara a quien ---');
// ------------------------------------------------------------
{
    comprueba('un pirata sigue atacando al jugador, como siempre',
        Facciones.esHostil('pirata', 'piloto'));
    comprueba('y ahora tambien a un guardia',
        Facciones.esHostil('pirata', 'guardia'));
    comprueba('y el guardia al pirata',
        Facciones.esHostil('guardia', 'pirata'));
    comprueba('un civil no dispara a nadie',
        !Facciones.esHostil('civil', 'pirata')
        && !Facciones.esHostil('civil', 'piloto'));
    comprueba('nadie dispara a los suyos',
        !Facciones.esHostil('pirata', 'pirata'));
    // Esto es lo que hace que los sistemas ya escritos se sigan portando
    // igual: sus NPC no tienen faccion puesta.
    comprueba('un NPC sin faccion es pirata',
        Facciones.de({ isNPC: true }) === 'pirata');
    comprueba('y lo que no es NPC, un piloto',
        Facciones.de({ isNPC: false }) === 'piloto');
}


// ------------------------------------------------------------
console.log('');
console.log('--- La IA dispara por bando ---');
// ------------------------------------------------------------
{
    const naves = new Map();
    const g = nave('g', 'Guardia', { isNPC: true, faccion: 'guardia', x: 0 });
    const p = nave('p', 'Pirata', { isNPC: true, faccion: 'pirata', x: 120 });
    naves.set('g', g); naves.set('p', p);
    for (let i = 0; i < 80; i++) NpcAI.updateAllNpcs(naves, function () {});
    comprueba('el guardia ataca al pirata',
        g.aiState === 'ATTACK' && g.lockedTargetId === 'p', String(g.aiState));
    comprueba('y el pirata al guardia',
        p.aiState === 'ATTACK' && p.lockedTargetId === 'g', String(p.aiState));
    comprueba('y se hacen daño de verdad',
        g.shield < g.maxShield && p.shield < p.maxShield,
        'escudos ' + g.shield.toFixed(0) + ' / ' + p.shield.toFixed(0));
}

{
    // Un civil al lado de un guardia: ni uno ni otro tienen nada que
    // hacer. Antes de las facciones esto no se podia ni plantear.
    const naves = new Map();
    const g = nave('g', 'Guardia', { isNPC: true, faccion: 'guardia', x: 0 });
    const c = nave('c', 'Minero', { isNPC: true, faccion: 'civil', oficio: 'minero', x: 100 });
    naves.set('g', g); naves.set('c', c);
    for (let i = 0; i < 60; i++) NpcAI.updateAllNpcs(naves, function () {});
    comprueba('un guardia no le dispara a un minero civil',
        c.shield === c.maxShield && g.aiState !== 'ATTACK',
        'escudo del minero ' + c.shield);

    // Pero un pirata SI. Es la consecuencia de que el combate vaya por
    // bandos, y esta escrita a proposito: por eso la flota civil tiene que
    // saber esquivar.
    const naves2 = new Map();
    const pi = nave('pi', 'Pirata', { isNPC: true, faccion: 'pirata', x: 0 });
    const c2 = nave('c2', 'Minero', { isNPC: true, faccion: 'civil', oficio: 'minero', x: 100 });
    naves2.set('pi', pi); naves2.set('c2', c2);
    for (let i = 0; i < 80; i++) NpcAI.updateAllNpcs(naves2, function () {});
    comprueba('un pirata si le dispara a un minero civil',
        c2.shield < c2.maxShield, 'escudo del minero ' + c2.shield.toFixed(0));
    comprueba('y el minero no responde: va desarmado',
        pi.shield === pi.maxShield);

    // Y CON LOS DOS DELANTE, al jugador. Un pirata que te ignora para
    // tirotear al carguero que te pasa al lado convierte un ataque en un
    // espectaculo; y ademas el civil siempre seria el blanco facil, porque
    // siempre esta mas cerca de algo.
    const naves3 = new Map();
    const pi3 = nave('pi3', 'Pirata', { isNPC: true, faccion: 'pirata', x: 0 });
    const civ = nave('civ', 'Minero', {
        isNPC: true, faccion: 'civil', oficio: 'minero', x: 60 });
    const yo3 = nave('yo3', 'Piloto', { x: 260 });
    naves3.set('pi3', pi3); naves3.set('civ', civ); naves3.set('yo3', yo3);
    for (let i = 0; i < 40; i++) NpcAI.updateAllNpcs(naves3, function () {});
    comprueba('con un civil cerca y un jugador lejos, dispara AL JUGADOR',
        pi3.lockedTargetId === 'yo3', String(pi3.lockedTargetId));
    comprueba('y el civil se libra', civ.shield === civ.maxShield,
        'escudo ' + civ.shield);
}

{
    // La guarda que antes venia gratis: los asteroides y los planetas eran
    // NPC, asi que el filtro "no ataques a NPC" los dejaba fuera solo.
    const naves = new Map();
    const p = nave('p', 'Pirata', { isNPC: true, faccion: 'pirata', x: 0 });
    const roca = nave('roca', 'Asteroide', {
        isNPC: true, entityType: 'asteroid', x: 60, faccion: 'guardia' });
    const planeta = nave('pl', 'Planeta', {
        isNPC: true, entityType: 'planet', x: 80, faccion: 'guardia' });
    naves.set('p', p); naves.set('roca', roca); naves.set('pl', planeta);
    for (let i = 0; i < 60; i++) NpcAI.updateAllNpcs(naves, function () {});
    comprueba('no se le dispara a un asteroide ni a un planeta',
        roca.shield === roca.maxShield && planeta.shield === planeta.maxShield
        && p.aiState !== 'ATTACK', String(p.aiState));
}


{
    // LA CORREA. Un pirata no persigue a nadie hasta el otro lado del
    // sistema, y esto no es un capricho: desde que el combate va por
    // facciones, un pirata persigue a un carguero civil, y un carguero
    // civil cruza el sistema entero. Sin correa el pirata se iba detras y
    // acababa disparandole a un piloto recien llegado en el punto de
    // entrada, a kilometros de donde deberia estar. Salio en un banco que
    // llevaba años pasando.
    const naves = new Map();
    const p = nave('p', 'Pirata', { isNPC: true, faccion: 'pirata' });
    naves.set('p', p);
    NpcAI.updateAllNpcs(naves, function () {});   // le pone casa en el origen

    // Ahora esta lejisimos de casa y con una presa al lado.
    p.x = 5000; p.y = 0; p.z = 0;
    const c = nave('c', 'Carguero', {
        isNPC: true, faccion: 'civil', oficio: 'carguero', x: 5050 });
    naves.set('c', c);
    for (let i = 0; i < 60; i++) NpcAI.updateAllNpcs(naves, function () {});
    comprueba('lejos de su zona, un pirata no ataca: vuelve',
        p.aiState !== 'ATTACK' && c.shield === c.maxShield,
        'estado ' + String(p.aiState) + ', escudo del carguero ' + c.shield);
    comprueba('y de hecho vuelve hacia casa',
        Math.abs(p.x) < 5000, 'x ' + p.x.toFixed(0) + ' (salio de 5000)');
}


// ------------------------------------------------------------
console.log('');
console.log('--- Una batalla termina, y termina sola ---');
// ------------------------------------------------------------
let vueltasSolas = 0;
{
    const ev = nuevaBatalla({});
    const m = mundo(ev);
    m.crea();
    comprueba('salen las seis naves', m.vivas().length === 6,
        m.vivas().length + ' naves');
    comprueba('tres de cada bando',
        m.vivas('guardia').length === 3 && m.vivas('pirata').length === 3);
    comprueba('empiezan empatadas',
        Eventos.fuerzaDe(ev, 'a') === Eventos.fuerzaDe(ev, 'b'),
        Eventos.fuerzaDe(ev, 'a') + ' - ' + Eventos.fuerzaDe(ev, 'b'));

    let vueltas = 0;
    const TOPE = 60 * 60 * 10;   // diez minutos simulados
    while (!Eventos.batallaResuelta(ev) && vueltas < TOPE) {
        m.tick(1);
        vueltas++;
    }
    vueltasSolas = vueltas;
    const minutos = (vueltas * DT) / 60;
    comprueba('se decide sin que nadie la empuje',
        Eventos.batallaResuelta(ev), Eventos.fuerzaDe(ev, 'a') + ' - '
        + Eventos.fuerzaDe(ev, 'b') + ' en ' + minutos.toFixed(1) + ' min');
    comprueba('y tarda unos minutos, ni un suspiro ni una tarde',
        minutos > 1.0 && minutos < 9.0, minutos.toFixed(1) + ' min');
    comprueba('hay un ganador con nombre', Eventos.ganador(ev) !== '',
        Eventos.ganador(ev));
    comprueba('al perdedor no le queda ni una nave',
        m.vivas(Eventos.ganador(ev) === 'guardia' ? 'pirata' : 'guardia').length === 0);
    comprueba('al ganador si', m.vivas(Eventos.ganador(ev)).length > 0,
        m.vivas(Eventos.ganador(ev)).length + ' en pie');

    // Y deja de ser un sitio al que ir, aunque su ventana siga abierta:
    // ahi ya no hay combate, hay chatarra.
    comprueba('la ventana del evento sigue abierta',
        Eventos.enEfecto(ev, Date.now()));
    comprueba('pero ya no es un destino', !Eventos.navegable(ev, Date.now()));
    comprueba('y deja de estorbar', Eventos.peligros([ev], Date.now()).length === 0);

    console.log('');
    console.log('--- Lo que queda flotando ---');
    // Todas las caidas, no solo las del perdedor: ganar una batalla no es
    // salir sin un rasguño. En esta cayeron las tres del bando vencido y
    // dos del vencedor.
    const caidas = ev.vetas.filter(function (x) { return x <= 0; }).length;
    comprueba('cada nave caida deja restos', m.restos.length === caidas,
        m.restos.length + ' restos de ' + caidas + ' naves caidas');
    comprueba('con carga que se puede rascar',
        m.restos.length > 0
        && m.restos.every(function (r) { return r.oreAmount > 0; })
        && m.restos[0].oreType === 'Pyroxeres',
        m.restos.length ? (m.restos[0].oreAmount + 'u de ' + m.restos[0].oreType)
            : 'no cayo nadie');
    comprueba('y con fecha de caducidad: la chatarra se dispersa',
        m.restos.length > 0 && m.restos[0].caduca > Date.now());
}


// ------------------------------------------------------------
console.log('');
console.log('--- Mas naves no descontrolan el reloj ---');
// ------------------------------------------------------------
{
    // Un combate tiene que durar lo mismo tenga cuatro naves o diez: lo
    // que se quiere es que dé tiempo a llegar desde el otro lado del
    // sistema y que no bloquee una ciudad media tarde. Con mas naves hay
    // mas fuego pero tambien mas casco que romper, y conviene comprobar
    // que eso se compensa en vez de suponerlo.
    const ev = nuevaBatalla({ cuantos: 10, bandoA: 5 });
    const m = mundo(ev);
    m.crea();
    let vueltas = 0;
    while (!Eventos.batallaResuelta(ev) && vueltas < 60 * 60 * 20) {
        m.tick(1);
        vueltas++;
    }
    const minutos = (vueltas * DT) / 60;
    comprueba('un cinco contra cinco tambien se decide, y en un rato parecido',
        Eventos.batallaResuelta(ev) && minutos > 2.0 && minutos < 14.0,
        minutos.toFixed(1) + ' min');
}


// ------------------------------------------------------------
console.log('');
console.log('--- El jugador la puede inclinar ---');
// ------------------------------------------------------------
{
    // La MISMA batalla, con la misma semilla, pero alguien entra a favor
    // de un bando. Si el resultado no cambia, el combate es una animacion.
    const ev = nuevaBatalla({});
    const m = mundo(ev);
    m.crea();
    let vueltas = 0;
    while (!Eventos.batallaResuelta(ev) && vueltas < 60 * 60 * 10) {
        m.tick(1);
        // Cada segundo, el piloto le mete un mordisco al bando B. No hay
        // ninguna linea en el codigo que hable del jugador: se le baja el
        // casco a una nave y el libro se entera solo.
        if (vueltas % 10 === 0) {
            const victima = m.vivas('pirata')[0];
            if (victima) {
                let dmg = 60;
                const s = Math.min(victima.shield, dmg); victima.shield -= s; dmg -= s;
                const a = Math.min(victima.armor, dmg); victima.armor -= a; dmg -= a;
                victima.hull = Math.max(0, victima.hull - dmg);
            }
        }
        vueltas++;
    }
    comprueba('con el piloto ayudando, gana el bando al que ayuda',
        Eventos.ganador(ev) === 'guardia', Eventos.ganador(ev));
    comprueba('y se decide antes que sola', vueltas < vueltasSolas,
        ((vueltas * DT) / 60).toFixed(1) + ' min frente a '
        + ((vueltasSolas * DT) / 60).toFixed(1) + ' min');
}


// ------------------------------------------------------------
console.log('');
console.log('--- Un reinicio no resucita a nadie ---');
// ------------------------------------------------------------
{
    const ev = nuevaBatalla({});
    const m = mundo(ev);
    m.crea();
    // Hasta que caiga la primera, con tope: el momento en que hay una
    // baja es el unico que sirve para esto, y cuando llega depende de la
    // punteria, que va al azar.
    let vueltas = 0;
    while (!ev.vetas.some(function (x) { return x <= 0; }) && vueltas < 60 * 60 * 10) {
        m.tick(1);
        vueltas++;
    }
    const caidas = ev.vetas.filter(function (v) { return v <= 0; }).length;
    const enPie = Eventos.restante(ev);
    comprueba('ha caido alguien pero no todos',
        caidas > 0 && !Eventos.batallaResuelta(ev),
        caidas + ' caidas, ' + enPie + ' puntos en pie');

    const guardado = JSON.parse(JSON.stringify(ev));
    const r = Eventos.valida(Object.assign({}, guardado, {
        duracionEfectoMs: guardado.finEfecto - guardado.inicio,
        duracionRecuperacionMs: guardado.finRecuperacion - guardado.finEfecto,
    }), Date.now());
    comprueba('tras el reinicio siguen caidas las mismas',
        r.ok && Batalla.navesDe(r.evento).length === Batalla.navesDe(ev).length,
        Batalla.navesDe(r.evento).length + ' naves vuelven');
    comprueba('y con el casco que tenian, no lleno',
        Eventos.restante(r.evento) === enPie,
        Eventos.restante(r.evento) + ' vs ' + enPie);
}


// ------------------------------------------------------------
console.log('');
console.log('--- La flota civil no cruza un tiroteo ---');
// ------------------------------------------------------------
{
    const ciudad = { x: 0, y: 0, z: 0 };
    const ev = nuevaBatalla({ x: ciudad.x, y: ciudad.y, z: ciudad.z });
    const zonas = Eventos.peligros([ev], Date.now(), 1500);
    comprueba('una batalla abierta es una zona peligrosa', zonas.length === 1);
    comprueba('la ciudad de debajo esta dentro', Flota.enPeligro(ciudad, zonas));
    comprueba('y un sitio a diez kilometros, no',
        !Flota.enPeligro({ x: 10000, y: 0, z: 0 }, zonas));

    // Y lo que importa: con la zona cerrada, los cargueros no cubren la
    // escasez. Ahi esta toda la economia de una batalla.
    const ahora = Date.now();
    const escasez = Eventos.valida({
        tipo: 'escasez', sistema: 'Jita', planetaId: 'planet_jita_1',
        ciudadId: 'ciudad_banco', ciudadNombre: 'Ciudad del banco',
        recurso: 'Pyroxeres', x: ciudad.x, y: ciudad.y, z: ciudad.z,
        impacto: 0.5, volumen: 100, semilla: 7,
        inicio: ahora, duracionEfectoMs: 3 * 60 * 60 * 1000,
        duracionRecuperacionMs: 60 * 60 * 1000, texto: 'Escasez del banco.',
    }, ahora).evento;

    function corre(peligrosEn) {
        Flota.olvida();
        const copia = JSON.parse(JSON.stringify(escasez));
        const naves = new Map();
        let altas = 0;
        const ctx = {
            ahora: ahora, dt: 1.0, eventos: [copia], naves: naves, flota: [],
            jugadores: [], peligros: peligrosEn(0),
            sitiosDe: function () {
                return {
                    ciudad: ciudad,
                    cinturon: { x: 3000, y: 0, z: 0 },
                    entrada: { x: 6000, y: 0, z: 0 },
                };
            },
            crea: function (id, nombre, sistema) {
                const n = { id: id, name: nombre, systemId: sistema,
                    x: 0, y: 0, z: 0, isDestroyed: false, entityType: 'ship' };
                naves.set(id, n);
                altas++;
                return n;
            },
            borra: function (id) { naves.delete(id); },
        };
        for (let i = 0; i < 60 * 40; i++) {
            ctx.ahora = ahora + i * 1000;
            ctx.peligros = peligrosEn(i);
            const flota = [];
            for (const n of naves.values()) if (n.deFlota) flota.push(n);
            ctx.flota = flota;
            Flota.actualiza(ctx);
        }
        // Se cuentan las ALTAS, no las que sobreviven al final: una nave
        // que dio media vuelta y se fue ya no esta, y es justo la que hay
        // que haber visto salir.
        return { cubierto: copia.movido, altas: altas };
    }

    const tranquilo = corre(function () { return []; });
    const enGuerra = corre(function () { return zonas; });
    comprueba('sin batalla, los cargueros cubren la escasez',
        tranquilo.cubierto > 0, tranquilo.cubierto + 'u entregadas');
    comprueba('CON batalla encima de la ciudad, no entregan nada',
        enGuerra.cubierto === 0, enGuerra.cubierto + 'u entregadas');
    comprueba('y ni siquiera se les manda salir',
        enGuerra.altas === 0, enGuerra.altas + ' naves dadas de alta');

    // Y LA OTRA GUARDA, que es distinta: uno que YA iba de camino cuando
    // empieza el tiroteo tiene que dar media vuelta. Son dos frenos -no
    // salir y volverse- y con mirar solo el resultado, romper uno no se
    // nota porque el otro tapa el agujero.
    const pillados = corre(function (segundo) {
        return segundo < 120 ? [] : zonas;
    });
    comprueba('el que ya iba de camino da media vuelta',
        pillados.cubierto === 0 && pillados.altas > 0,
        pillados.altas + ' naves habian salido, ' + pillados.cubierto + 'u entregadas');
    comprueba('asi que la escasez sigue abierta y la ciudad sigue pagando de mas',
        Eventos.fuerza(escasez, ahora) === 1);
}


// ------------------------------------------------------------
console.log('');
console.log('--- Los NPC fijos del mapa tambien son blanco ---');
// ------------------------------------------------------------
{
    // Los piratas y guardias escritos en SOLAR_SYSTEMS llegan como
    // entityType 'npc', no 'ship'. La IA solo miraba 'ship', asi que la
    // patrulla de Jita pasaba al lado de los piratas de Jita sin verlos.
    const naves = new Map();
    const g = nave('g', 'Patrulla fija', { isNPC: true, entityType: 'npc', faccion: 'guardia' });
    const p = nave('p', 'Pirata fijo', { isNPC: true, entityType: 'npc', faccion: 'pirata', x: 200 });
    naves.set('g', g); naves.set('p', p);
    for (let i = 0; i < 5; i++) NpcAI.updateAllNpcs(naves, function () {});
    comprueba('la patrulla fija le apunta al pirata fijo',
        g.lockedTargetId === 'p', 'fija a ' + String(g.lockedTargetId));
    comprueba('y el pirata fijo a la patrulla',
        p.lockedTargetId === 'g', 'fija a ' + String(p.lockedTargetId));

    // Pero una roca, una estacion o un planeta siguen sin serlo, aunque
    // sean NPC y por eso, para la tabla, "piratas".
    const naves2 = new Map();
    const g2 = nave('g2', 'Patrulla fija', { isNPC: true, entityType: 'npc', faccion: 'guardia' });
    naves2.set('g2', g2);
    for (const t of ['asteroid', 'station', 'stargate', 'planet']) {
        naves2.set(t, nave(t, t, { isNPC: true, entityType: t, x: 100 }));
    }
    for (let i = 0; i < 5; i++) NpcAI.updateAllNpcs(naves2, function () {});
    comprueba('ni rocas ni estaciones ni puertas ni planetas',
        g2.lockedTargetId === null, 'fija a ' + String(g2.lockedTargetId));

    // Una nave de batalla que tumba a un pirata fijo usa el combate
    // antiguo, que solo marcaba isDestroyed: nadie lo deshacia y el pirata
    // no volvia nunca. Con `muere` la muerte la resuelve el servidor.
    const naves3 = new Map();
    const b = nave('b', 'Guardia de batalla', {
        isNPC: true, faccion: 'guardia', deBatalla: 'ev_banco' });
    const pf = nave('pf', 'Pirata fijo', {
        isNPC: true, entityType: 'npc', faccion: 'pirata', x: 100,
        shield: 0, armor: 0, hull: 1 });
    naves3.set('b', b); naves3.set('pf', pf);
    const muertos = [];
    for (let i = 0; i < 300 && muertos.length === 0; i++) {
        NpcAI.updateAllNpcs(naves3, function () {}, null, null,
            function (atacante, blanco) { muertos.push(atacante.id + '>' + blanco.id); });
    }
    comprueba('la muerte del pirata fijo pasa por el servidor',
        muertos.length === 1 && muertos[0] === 'b>pf', muertos.join(', ') || 'nadie');
    comprueba('y no lo deja marcado para siempre',
        !pf.isDestroyed);
}


console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
