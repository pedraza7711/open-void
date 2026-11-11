/**
 * EVENTOS DEL MUNDO
 *
 *     node server/tests/eventos.js
 *
 * Lo que se mide es la CURVA ENTERA en el tiempo, adelantando el reloj:
 * antes del evento, durante, en la recuperacion y despues. Es la unica
 * forma de probar esto, porque un evento no es una funcion que se llama:
 * es un dato que hay que mirar en varios instantes.
 *
 * Y se prueba el caso que mas duele y que ningun jugador reportaria como
 * fallo: **reiniciar el servidor a media hora del evento**. Si el efecto
 * fuese una mutacion guardada, ese reinicio dejaria el mineral barato
 * para siempre o unos asteroides huerfanos. Siendo funcion del tiempo,
 * cargar el evento a mitad tiene que dar exactamente lo mismo que no
 * haberse caido.
 */

const Eventos = require('../eventos.js');
const Economy = require('../economy.js');
const Batalla = require('../batalla.js');

let fallos = 0;

function comprueba(nombre, cond, detalle = '') {
    if (cond) {
        console.log('  OK   ' + nombre + '   ' + detalle);
    } else {
        fallos++;
        console.log('  MAL  ' + nombre + '   ' + detalle);
    }
}

const T0 = 1000000000000;
const HORA = 3600 * 1000;

function nuevo(extra) {
    const r = Eventos.valida(Object.assign({
        id: 'ev_prueba',
        tipo: 'descubrimiento',
        sistema: 'Jita',
        planetaId: 'p1',
        ciudadId: 'c1',
        ciudadNombre: 'Refinería Beta',
        recurso: 'Pyroxeres',
        x: 100, y: 0, z: 200,
        cuantos: 5,
        mena: 400,
        impacto: -0.40,
        semilla: 12345,
        inicio: T0,
        duracionEfectoMs: 2 * HORA,
        duracionRecuperacionMs: 24 * HORA,
        texto: 'Veta de Pyroxeres cerca de Refinería Beta.',
    }, extra || {}), T0);
    if (!r.ok) throw new Error('el evento de prueba no valida: ' + r.razon);
    return r.evento;
}

console.log('--- La curva de un descubrimiento ---');
{
    const ev = nuevo();
    const lista = [ev];
    const mod = (t) => Eventos.modificadorPrecio(lista, 'c1', 'Pyroxeres', t);

    comprueba('antes de empezar no pasa nada',
        Eventos.fuerza(ev, T0 - HORA) === 0 && mod(T0 - HORA) === 1.0);
    comprueba('al dispararse, el cinturon existe',
        Eventos.enEfecto(ev, T0) === true);
    comprueba('y el precio se hunde del todo',
        Math.abs(mod(T0) - 0.60) < 0.001, mod(T0).toFixed(3));
    comprueba('a la hora sigue igual de hundido',
        Math.abs(mod(T0 + HORA) - 0.60) < 0.001, mod(T0 + HORA).toFixed(3));

    comprueba('a las dos horas el cinturon se agota',
        Eventos.enEfecto(ev, T0 + 2 * HORA) === false);
    comprueba('pero el precio NO vuelve de golpe',
        Math.abs(mod(T0 + 2 * HORA) - 0.60) < 0.01, mod(T0 + 2 * HORA).toFixed(3));

    // A mitad de la recuperacion, a mitad de camino.
    const medio = T0 + 2 * HORA + 12 * HORA;
    comprueba('a mitad de la recuperacion va por la mitad',
        Math.abs(mod(medio) - 0.80) < 0.01, mod(medio).toFixed(3));

    const fin = T0 + 26 * HORA;
    comprueba('a las 26 horas el precio es el de siempre',
        Math.abs(mod(fin) - 1.0) < 0.001, mod(fin).toFixed(3));
    comprueba('y el evento ya no esta vivo', Eventos.vivo(ev, fin) === false);
    comprueba('la limpieza es no contarlo, no borrarlo',
        Eventos.vivos(lista, fin).length === 0);

    // Y la curva no puede ir hacia atras en ningun tramo: un precio que
    // sube y baja sin que pase nada se lee como un fallo del mercado.
    let anterior = mod(T0);
    let monotona = true;
    for (let t = T0; t <= fin; t += 15 * 60 * 1000) {
        const m = mod(t);
        if (m < anterior - 1e-9) monotona = false;
        anterior = m;
    }
    comprueba('el precio solo se recupera, nunca retrocede', monotona);
}

console.log('');
console.log('--- Reiniciar el servidor a media hora del evento ---');
{
    // Se guarda y se vuelve a cargar, que es lo que hace un arranque.
    const ev = nuevo();
    const aMitad = T0 + HORA;
    const revivido = Eventos.valida(Object.assign({}, ev, {
        duracionEfectoMs: ev.finEfecto - ev.inicio,
        duracionRecuperacionMs: ev.finRecuperacion - ev.finEfecto,
    }), aMitad);
    comprueba('el evento guardado se vuelve a validar', revivido.ok === true,
        revivido.razon || '');

    const antes = Eventos.modificadorPrecio([ev], 'c1', 'Pyroxeres', aMitad);
    const despues = Eventos.modificadorPrecio([revivido.evento], 'c1',
        'Pyroxeres', aMitad);
    comprueba('y el mundo esta exactamente igual que si no se hubiera caido',
        Math.abs(antes - despues) < 1e-9,
        antes.toFixed(4) + ' frente a ' + despues.toFixed(4));

    // Los asteroides tambien: mismo sitio, mismos ids.
    const a1 = Eventos.asteroidesDe(ev);
    const a2 = Eventos.asteroidesDe(revivido.evento);
    let iguales = a1.length === a2.length;
    for (let i = 0; i < a1.length && iguales; i++) {
        if (a1[i].id !== a2[i].id || Math.abs(a1[i].x - a2[i].x) > 1e-9) {
            iguales = false;
        }
    }
    comprueba('el cinturon sigue donde estaba', iguales,
        a1.length + ' asteroides');

    // Y un evento que ya habia acabado no revive al cargar.
    const muerto = Eventos.carga ? null : null;
    comprueba('un evento pasado no se carga',
        Eventos.vivos([ev], T0 + 40 * HORA).length === 0);
}

console.log('');
console.log('--- Lo que llega de fuera se acota ---');
{
    // El dia que los eventos los escriba una herramienta con ayuda de una
    // IA, esto es lo unico que separa al mundo de un JSON absurdo.
    const bestial = Eventos.valida({
        tipo: 'descubrimiento', sistema: 'Jita', recurso: 'Veldspar',
        inicio: T0, cuantos: 5000, mena: 999999, impacto: -4.0,
        duracionEfectoMs: 999 * HORA, duracionRecuperacionMs: 9999 * HORA,
        texto: 'x'.repeat(5000),
    }, T0);
    comprueba('un evento desmedido se acota, no se rechaza', bestial.ok === true);
    comprueba('los asteroides tienen tope',
        bestial.evento.cuantos <= Eventos.MAX_ASTEROIDES,
        String(bestial.evento.cuantos));
    comprueba('el impacto en el precio tiene tope',
        bestial.evento.impacto >= -0.6, String(bestial.evento.impacto));
    comprueba('la duracion tiene tope',
        bestial.evento.finEfecto - bestial.evento.inicio <= 6 * HORA,
        ((bestial.evento.finEfecto - bestial.evento.inicio) / HORA) + ' h');
    comprueba('el texto tiene tope', bestial.evento.texto.length <= 240,
        String(bestial.evento.texto.length));

    // La `mena` de una batalla no es mineral: es el casco de cada nave, y
    // un numero de mineral ahi es un combate que no se puede ver. Sembrando
    // una a mano con 70 -que es una mena de roca perfectamente razonable-
    // las diez naves entraron al mundo casi muertas y los ocho derribos
    // salieron seguidos en el arranque del servidor, antes de que hubiera
    // un solo jugador conectado.
    {
        const b = Eventos.valida({
            tipo: 'batalla', sistema: 'Jita', recurso: 'Pyroxeres',
            inicio: T0, cuantos: 10, bandoA: 5,
            faccionA: 'guardia', faccionB: 'pirata',
            mena: 70, impacto: 0,
            duracionEfectoMs: 3 * HORA, duracionRecuperacionMs: HORA,
            texto: 'x',
        }, T0);
        comprueba('una batalla usa el casco de una nave, no la mena que le pidan',
            b.ok && b.evento.mena === Batalla.INTEGRIDAD,
            'pedida 70, real ' + (b.ok ? b.evento.mena : '-'));
        comprueba('asi que no nace resuelta',
            b.ok && !Eventos.batallaResuelta(b.evento)
                && Eventos.fuerzaDe(b.evento, 'a') === 5 * Batalla.INTEGRIDAD,
            'fuerza A ' + (b.ok ? Eventos.fuerzaDe(b.evento, 'a') : '-'));
    }

    // Una patrulla es una batalla con un solo bando: mismo libro, mismas
    // naves por indice, pero bandoA se queda a 0 sin pedirlo -no hay
    // primer bando que poner-, y sin faccion dicha cae en pirata, que es
    // quien patrulla por defecto.
    {
        const p = Eventos.valida({
            tipo: 'patrulla', sistema: 'Jita', recurso: 'Pyroxeres',
            inicio: T0, cuantos: 3, bandoA: 99, mena: 40, impacto: 0.5,
            duracionEfectoMs: HORA, duracionRecuperacionMs: HORA, texto: 'x',
        }, T0);
        comprueba('una patrulla no acepta bandoA, sea cual sea el que le pidan',
            p.ok && p.evento.bandoA === 0, 'bandoA ' + (p.ok ? p.evento.bandoA : '-'));
        comprueba('sin faccion, cae en pirata',
            p.ok && p.evento.faccionB === 'pirata', p.ok ? p.evento.faccionB : '-');
        comprueba('usa el casco de una nave, no la mena que le pidan',
            p.ok && p.evento.mena === Batalla.INTEGRIDAD,
            'pedida 40, real ' + (p.ok ? p.evento.mena : '-'));
        comprueba('todas sus naves salen de Batalla.navesDe, todas de faccionB',
            p.ok && Batalla.navesDe(p.evento).length === 3
                && Batalla.navesDe(p.evento).every((n) => n.faccion === 'pirata'),
            p.ok ? JSON.stringify(Batalla.navesDe(p.evento).map((n) => n.faccion)) : '-');
        comprueba('es un sitio al que ir mientras le quede algo en pie',
            p.ok && Eventos.navegable(p.evento, T0), '');
        const vacia = Object.assign({}, p.evento, { vetas: p.evento.vetas.map(() => 0) });
        comprueba('y deja de serlo en cuanto se limpia entera',
            p.ok && !Eventos.navegable(vacia, T0), '');
    }

    // Un convoy es una escasez al reves en la validacion: cero rocas
    // forzado, aunque le pidan cuantas quiera, y su reparto se cierra con
    // el mismo `entrega()` que usa una escasez -es lo que hace que el
    // convoy se de por descargado cuando ya trajo toda su carga-.
    {
        const c = Eventos.valida({
            tipo: 'convoy', sistema: 'Jita', recurso: 'Pyroxeres',
            inicio: T0, cuantos: 6, impacto: 0.4, volumen: 300,
            duracionEfectoMs: HORA, duracionRecuperacionMs: HORA, texto: 'x',
            ciudadId: 'c1',
        }, T0);
        comprueba('un convoy no trae rocas, aunque le pidan',
            c.ok && c.evento.cuantos === 0, 'cuantos ' + (c.ok ? c.evento.cuantos : '-'));
        const entregado = Eventos.entrega([c.evento], 'c1', 'Pyroxeres', 120, T0);
        comprueba('entregar carga de un convoy la descuenta de su propio volumen',
            c.ok && entregado === 120 && c.evento.movido === 120,
            'entregado ' + entregado + ', movido ' + (c.ok ? c.evento.movido : '-'));
        comprueba('y al entregarlo todo deja de ser un sitio al que ir',
            c.ok && Eventos.entrega([c.evento], 'c1', 'Pyroxeres', 999, T0) > 0
                && !Eventos.navegable(c.evento, T0),
            'restante ' + (c.ok ? Eventos.restante(c.evento) : '-'));
    }

    // Un socorro es un descubrimiento de una sola pieza: mismo camino de
    // asteroidesDe(), forzado a una unidad y sin tocar precios.
    {
        const s = Eventos.valida({
            tipo: 'socorro', sistema: 'Jita', recurso: 'Pyroxeres',
            inicio: T0, cuantos: 9, impacto: -0.5, mena: 150,
            duracionEfectoMs: HORA, duracionRecuperacionMs: HORA, texto: 'x',
        }, T0);
        comprueba('un socorro es siempre una sola nave, aunque le pidan mas',
            s.ok && s.evento.cuantos === 1, 'cuantos ' + (s.ok ? s.evento.cuantos : '-'));
        const rocas = Eventos.asteroidesDe(s.evento);
        comprueba('y sale por el mismo camino que un descubrimiento, una sola pieza',
            s.ok && rocas.length === 1 && rocas[0].oreAmount === 150,
            s.ok ? JSON.stringify(rocas) : '-');
        comprueba('con su propio nombre, no el de una veta cualquiera',
            s.ok && rocas[0].name.includes('deriva'), s.ok ? rocas[0].name : '-');
    }

    comprueba('un mineral que no existe se rechaza',
        Eventos.valida({ tipo: 'descubrimiento', sistema: 'Jita',
            recurso: 'Kriptonita', inicio: T0 }, T0).ok === false);
    comprueba('un tipo desconocido se rechaza',
        Eventos.valida({ tipo: 'invasion', sistema: 'Jita',
            recurso: 'Veldspar', inicio: T0 }, T0).ok === false);
    comprueba('basura se rechaza', Eventos.valida('hola', T0).ok === false);

    // Aunque se apilen eventos, el precio no puede desplomarse a cero.
    const muchos = [];
    for (let i = 0; i < 10; i++) {
        muchos.push(nuevo({ id: 'ev' + i, impacto: -0.6 }));
    }
    const m = Eventos.modificadorPrecio(muchos, 'c1', 'Pyroxeres', T0);
    comprueba('apilando eventos el precio no llega a cero',
        m >= Eventos.MOD_MINIMO - 1e-9, m.toFixed(4));
}

console.log('');
console.log('--- Una escasez sube el precio y no trae rocas ---');
{
    const esc = nuevo({
        id: 'ev_escasez', tipo: 'escasez', impacto: 0.5, cuantos: 8,
        duracionEfectoMs: 3 * HORA, duracionRecuperacionMs: 8 * HORA,
        texto: Eventos.redacta('escasez', 'Pyroxeres', 'Puerto Delta', 'Jita'),
    });
    comprueba('no trae ni un asteroide', esc.cuantos === 0
        && Eventos.asteroidesDe(esc).length === 0,
        'pedimos 8 y salen ' + esc.cuantos);
    const mod = (t) => Eventos.modificadorPrecio([esc], 'c1', 'Pyroxeres', t);
    comprueba('el precio SUBE mientras dura', mod(T0) > 1.4, mod(T0).toFixed(2));
    comprueba('a las tres horas empieza a corregirse',
        mod(T0 + 3 * HORA + 4 * HORA) < mod(T0), mod(T0 + 7 * HORA).toFixed(2));
    comprueba('y a las once vuelve a lo normal',
        Math.abs(mod(T0 + 11 * HORA) - 1.0) < 0.001);

    const tabla = Eventos.preciosDe([esc], 'refineria', 'c1', T0);
    comprueba('la tabla lo refleja',
        tabla['Pyroxeres'] > Economy.priceTable('refineria')['Pyroxeres'],
        Economy.priceTable('refineria')['Pyroxeres'] + ' -> ' + tabla['Pyroxeres']);
    comprueba('el texto dice que pagan de mas',
        esc.texto.includes('Escasez') && esc.texto.includes('Pyroxeres'),
        esc.texto);

    // Un hallazgo y una escasez del mismo mineral en la misma ciudad se
    // cancelan en parte, no se pisan.
    const hallazgo = nuevo({ id: 'ev_h', impacto: -0.4 });
    const juntos = Eventos.modificadorPrecio([esc, hallazgo], 'c1', 'Pyroxeres', T0);
    comprueba('un hallazgo y una escasez a la vez se compensan',
        juntos > 0.8 && juntos < 1.1, juntos.toFixed(3));
}

console.log('');
console.log('--- Lo que se le manda al cliente ---');
{
    const ev = nuevo();
    const r = Eventos.resumen(ev);
    for (const campo of ['id', 'tipo', 'texto', 'recurso', 'ciudad',
            'x', 'y', 'z', 'hasta', 'conCinturon']) {
        if (r[campo] === undefined) {
            comprueba('falta el campo ' + campo + ' en el resumen', false);
        }
    }
    comprueba('el resumen lleva el SITIO', r.x === ev.x && r.z === ev.z,
        'sin el, la noticia habla de algo que no se puede encontrar');
    comprueba('y dice si hay cinturon al que ir', r.conCinturon === true);
    comprueba('una escasez dice que no',
        Eventos.resumen(nuevo({ tipo: 'escasez' })).conCinturon === false);
    comprueba('no se cuela la semilla', r.semilla === undefined);
}

console.log('');
console.log('--- Solo afecta a lo suyo ---');
{
    const ev = nuevo();
    comprueba('otro mineral de la misma ciudad no se toca',
        Eventos.modificadorPrecio([ev], 'c1', 'Veldspar', T0) === 1.0);
    comprueba('el mismo mineral en otra ciudad tampoco',
        Eventos.modificadorPrecio([ev], 'c2', 'Pyroxeres', T0) === 1.0);
}

console.log('');
console.log('--- La tabla que se enseña es la que se cobra ---');
{
    // Un solo calculo para las dos cosas. Si se enseñara una tabla y se
    // cobrara con otra, el jugador veria 21 y le pagarian 35 sin que
    // nada fallase.
    const ev = nuevo();
    const tabla = Eventos.preciosDe([ev], 'refineria', 'c1', T0);
    const base = Economy.priceTable('refineria');
    comprueba('el mineral del evento baja',
        tabla['Pyroxeres'] < base['Pyroxeres'],
        base['Pyroxeres'] + ' -> ' + tabla['Pyroxeres']);
    comprueba('los demas no', tabla['Veldspar'] === base['Veldspar']);
    comprueba('y nunca baja de 1', tabla['Pyroxeres'] >= 1);

    const nave = { cargoHold: { Pyroxeres: 10 }, credits: 0 };
    const venta = Economy.applySale(nave, 'refineria', 'Pyroxeres', tabla);
    comprueba('vender cobra exactamente lo de la tabla',
        // Por la pureza del lote (lotes.js): sin lote, el comun paga 0,88.
        venta.ok && nave.credits === Math.round(10 * tabla['Pyroxeres'] * 0.88),
        nave.credits + ' por ' + Math.round(10 * tabla['Pyroxeres'] * 0.88));
}

console.log('');
console.log('--- Sortear ---');
{
    const ctx = {
        sistema: 'Jita', planetaId: 'p1', radioPlaneta: 7000,
        centro: { x: 0, y: 0, z: 0 },
        ciudades: [{ id: 'c1', name: 'Refinería Beta' },
                   { id: 'c2', name: 'Puerto Delta' }],
    };
    let bien = true;
    let motivo = '';
    let hallazgos = 0;
    let escaseces = 0;
    let batallas = 0;
    let patrullas = 0;
    let convoyes = 0;
    let socorros = 0;
    let derelictos = 0;
    // Cuatrocientas tiradas dejaban batalla (17%) y hallazgo (23%) a un
    // margen tan corto que el sorteo fallaba el test real por puro azar,
    // sin que las probabilidades de eventos.js estuvieran mal: paso dos
    // veces seguidas con 89/51 y 86/50 batallas/patrullas. Con dos mil
    // tiradas el margen estadistico entre esos dos huecos se abre lo
    // bastante como para que "las mas raras" deje de ser una moneda al
    // aire.
    const TIRADAS = 2000;
    for (let i = 0; i < TIRADAS; i++) {
        const ev = Eventos.sortea(ctx, T0);
        if (!ev) { bien = false; motivo = 'no sortea'; break; }
        if (!['c1', 'c2'].includes(ev.ciudadId)) { bien = false; motivo = 'ciudad'; }
        if (!Economy.ORE_TYPES.includes(ev.recurso)) { bien = false; motivo = 'mineral'; }
        if (ev.texto.length < 10) { bien = false; motivo = 'texto'; }

        if (ev.tipo === 'descubrimiento') {
            hallazgos++;
            // Un hallazgo ABARATA y trae rocas.
            if (ev.cuantos < 1 || ev.cuantos > Eventos.MAX_ASTEROIDES) {
                bien = false; motivo = 'cuantos';
            }
            if (ev.impacto >= 0) { bien = false; motivo = 'un hallazgo no puede encarecer'; }
            // Y el cinturon cae FUERA del planeta, o los asteroides
            // saldrian enterrados en el terreno.
            if (Math.hypot(ev.x, ev.y, ev.z) < 7000) { bien = false; motivo = 'dentro del planeta'; }
        } else if (ev.tipo === 'escasez') {
            escaseces++;
            // Una escasez ENCARECE y no trae nada.
            if (ev.cuantos !== 0) { bien = false; motivo = 'una escasez no trae rocas'; }
            if (ev.impacto <= 0) { bien = false; motivo = 'una escasez no puede abaratar'; }
        } else if (ev.tipo === 'batalla') {
            batallas++;
            // Una batalla necesita DOS bandos, y ninguno puede quedarse
            // sin naves antes de empezar: con bandoA a cero o a todas, el
            // combate estaria decidido en el momento de sortearlo.
            if (ev.cuantos < 2) { bien = false; motivo = 'una batalla con menos de dos naves'; }
            if (ev.bandoA < 1 || ev.bandoA >= ev.cuantos) {
                bien = false; motivo = 'bandos imposibles';
            }
            if (!ev.faccionA || !ev.faccionB || ev.faccionA === ev.faccionB) {
                bien = false; motivo = 'los dos bandos son el mismo';
            }
            if (Eventos.fuerzaDe(ev, 'a') <= 0 || Eventos.fuerzaDe(ev, 'b') <= 0) {
                bien = false; motivo = 'un bando empieza derrotado';
            }
            // Y NO toca ningun precio: lo que hace una batalla es cortar
            // el trafico. Si ademas moviera el precio por decreto, el
            // efecto se estaria contando dos veces.
            if (ev.impacto !== 0) { bien = false; motivo = 'una batalla no decreta precios'; }
        } else if (ev.tipo === 'patrulla') {
            patrullas++;
            // Una patrulla es un solo bando: bandoA siempre a 0, todas las
            // naves de faccionB, y esa faccion tiene que saber disparar.
            if (ev.cuantos < 1) { bien = false; motivo = 'una patrulla sin naves'; }
            if (ev.bandoA !== 0) { bien = false; motivo = 'una patrulla no tiene bandoA'; }
            if (!ev.faccionB) { bien = false; motivo = 'una patrulla sin dueño'; }
            // La mena de una patrulla es el casco de cada nave, igual que
            // en una batalla: no es mineral por roca.
            if (ev.mena !== Batalla.INTEGRIDAD) { bien = false; motivo = 'mena de patrulla rara'; }
            if (ev.impacto !== 0) { bien = false; motivo = 'una patrulla no decreta precios'; }
        } else if (ev.tipo === 'convoy') {
            convoyes++;
            // Un convoy es una escasez al reves: mismo trafico de
            // cargueros, cero rocas, pero el precio BAJA en vez de subir.
            if (ev.cuantos !== 0) { bien = false; motivo = 'un convoy no trae rocas'; }
            if (ev.impacto >= 0) { bien = false; motivo = 'un convoy no puede encarecer'; }
        } else if (ev.tipo === 'socorro') {
            socorros++;
            // Un socorro es SIEMPRE una sola nave, y no toca precios: es
            // un hallazgo puntual, no una veta que hunda el mercado.
            if (ev.cuantos !== 1) { bien = false; motivo = 'un socorro no es un cinturon'; }
            if (ev.impacto !== 0) { bien = false; motivo = 'un socorro no decreta precios'; }
        } else if (ev.tipo === 'derelicto') {
            derelictos++;
            // Una estacion abandonada es un sitio al que entrar: sin rocas,
            // sin precios, y con un nivel de 1 a 3.
            if (ev.cuantos !== 0) { bien = false; motivo = 'un derelicto no trae rocas'; }
            if (ev.impacto !== 0) { bien = false; motivo = 'un derelicto no decreta precios'; }
            if (!(ev.nivel >= 1 && ev.nivel <= 3)) { bien = false; motivo = 'nivel de derelicto raro'; }
        } else {
            bien = false; motivo = 'tipo raro';
        }
    }
    comprueba('dos mil sorteos y todos razonables', bien, motivo);
    // Y salen de los seis tipos. Con hallazgos solos la economia tendria
    // una sola direccion -un evento que abarata es un motivo para NO ir-;
    // sin batallas ni patrullas, nada corta nunca una ruta.
    comprueba('salen de los siete tipos',
        hallazgos > 200 && escaseces > 200 && batallas > 50 && patrullas > 25
        && convoyes > 25 && socorros > 25 && derelictos > 25,
        hallazgos + ' hallazgos, ' + escaseces + ' escaseces, ' + batallas + ' batallas, '
        + patrullas + ' patrullas, ' + convoyes + ' convoyes, ' + socorros + ' socorros, ' + derelictos + ' derelictos');
    // Las batallas y las patrullas son las mas raras a proposito: son las
    // que mas ruido hacen, y un sistema en guerra permanente deja de ser
    // noticia.
    comprueba('y las batallas y patrullas son las menos frecuentes',
        batallas < hallazgos && batallas < escaseces
        && patrullas < hallazgos && patrullas < escaseces,
        batallas + ' batallas, ' + patrullas + ' patrullas, de ' + TIRADAS);
    comprueba('sin ciudades no se sortea nada',
        Eventos.sortea({ sistema: 'Jita', ciudades: [] }, T0) === null);
    comprueba('sin contexto tampoco', Eventos.sortea(null, T0) === null);
}

console.log('');
console.log('--- extraeDeVeta: un indice malo no puede dar NaN ---');
{
    // Esto rompio una partida de verdad: un resto de batalla lleva
    // `deEvento` pero nunca tuvo `indiceVeta`, asi que el codigo de
    // mineria llamaba a esto con `indice` a `undefined`. La guarda vieja
    // -`indice < 0 || indice >= length`- no lo atrapaba: cualquier
    // comparacion con undefined da false, asi que se colaba hasta
    // Math.min(cantidad, ev.vetas[undefined]), que es NaN. Ese NaN
    // acababa en la bodega del jugador y de ahi en el disco, donde
    // JSON.stringify(NaN) se escribe como null. Se prueba cada forma en
    // la que un indice puede llegar mal, no solo `undefined`.
    const libro = { vetas: [40, 30, 20] };
    comprueba('un indice undefined no da NaN, da 0',
        Eventos.extraeDeVeta(libro, undefined, 10) === 0);
    comprueba('y no toca el libro', JSON.stringify(libro.vetas) === '[40,30,20]');
    comprueba('un indice NaN tampoco', Eventos.extraeDeVeta(libro, NaN, 10) === 0);
    comprueba('un indice negativo, el de siempre', Eventos.extraeDeVeta(libro, -1, 10) === 0);
    comprueba('uno por encima del final', Eventos.extraeDeVeta(libro, 3, 10) === 0);
    comprueba('null tambien', Eventos.extraeDeVeta(libro, null, 10) === 0);
    comprueba('una cantidad que no es un numero tampoco cuela',
        Eventos.extraeDeVeta(libro, 0, NaN) === 0 && libro.vetas[0] === 40);
    comprueba('pero un indice bueno sigue sacando lo suyo',
        Eventos.extraeDeVeta(libro, 1, 12) === 12 && libro.vetas[1] === 18);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
