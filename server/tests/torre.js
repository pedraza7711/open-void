// TORRE DE CONTROL: la logica, sin F5 ni red.
//
//     node server/tests/torre.js
//
// Un planeta con una ciudad, dos naves de jugador y un locutor falso que
// tiene todo grabado. Recorre contacto, autorizacion, espera, intrusion,
// toma, despegue y salida, y mira que cada cosa se diga una vez.

const path = require('path');
const os = require('os');
process.env.NAVES_DATA = process.env.NAVES_DATA || path.join(os.tmpdir(), 'torre_test_' + process.pid);

const HangarC = require('../hangar_ciudad');
const Torre = require('../torre/index.js');

let fallos = 0;
function comprueba(n, c, d) {
    if (!c) fallos++;
    console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : ''));
}

// Todo lo que se le pide a F5: nunca debe llevar el nombre del piloto.
const pedidos = [];
const locutor = {
    pide: (t) => { pedidos.push(t); return { estado: 'listo', archivo: 'voz/x.mp3', duracion: 1000, texto: t }; },
    tiene: () => true, libre: () => false, salud: () => {}, resumen: () => ({}),
};
const dichos = [];
Torre.inicia({ locutor, azar: () => 0, envia: (id, m) => { if (m.type === 's_torre') dichos.push({ id, m: m.momento, ciudad: m.ciudad, texto: m.partes.map((p) => p.texto).join(' ') }); } });

const R = 7000, DECK = 7030;
const ciudad = { id: 'c1', name: 'Jita Prime Alfa', nx: 0, ny: 1, nz: 0, deckRadius: DECK, cityRadius: 900 };
const planeta = { id: 'p1', entityType: 'planet', systemId: 's', x: 0, y: 0, z: 0, radius: R, cities: [ciudad] };

// Pone la nave a `horiz` metros sobre la superficie del centro de la ciudad y a `alt` de la cubierta.
function pon(ship, horiz, alt) {
    const a = horiz / DECK;
    const r = DECK + alt;
    ship.x = Math.sin(a) * r; ship.y = Math.cos(a) * r; ship.z = 0;
}
const A = { id: 'a', name: 'Halcon', token: 'ta', systemId: 's' };
const B = { id: 'b', name: 'Cometa', token: 'tb', systemId: 's' };
const ships = new Map([['p1', planeta], ['a', A], ['b', B]]);
let t = Date.now();
function paso(seg) {
    const fin = t + seg * 1000;
    while (t < fin) { t += 250; Torre.tick(t, ships); }
}
const RealNow = Date.now;
Date.now = () => t;
function ultimo(id) { const l = dichos.filter((d) => d.id === id); return l.length ? l[l.length - 1].m : ''; }
function cuantos(id, m) { return dichos.filter((d) => d.id === id && d.m === m).length; }

console.log('--- Contacto ---');
pon(A, 30000, 3000); pon(B, 30000, 3000);
paso(1);
comprueba('lejos no hay contacto', dichos.length === 0);
pon(A, 7000, 2000);
paso(1);
comprueba('al entrar en la zona, contacto', ultimo('a') === 'contacto');
comprueba('la cabecera dice la ciudad', dichos[dichos.length - 1].texto.includes('Halcon, aquí torre de Jita Prime Alfa.'),
    dichos[dichos.length - 1].texto);
paso(3);
comprueba('el contacto no se repite', cuantos('a', 'contacto') === 1);

console.log('--- Autorizacion ---');
Torre.solicita(A);
comprueba('pide pista con la plataforma libre: autorizado', ultimo('a') === 'autorizado');
comprueba('autorizar reserva la plataforma', HangarC.estado('c1', t).naveId === 'a');
Torre.solicita(A);
comprueba('pedir otra vez: ya autorizado', ultimo('a') === 'ya_autorizado');

console.log('--- Espera ---');
pon(B, 6000, 1500);
paso(1);
comprueba('B entra: contacto', ultimo('b') === 'contacto');
comprueba('dos en la zona y A autorizado: trafico a A', cuantos('a', 'trafico') === 1);
Torre.solicita(B);
comprueba('B pide con la plataforma reservada: espera', ultimo('b') === 'espera');

console.log('--- Toma ---');
pon(A, 0, 3);
A.isLanded = true; A.landedCityId = 'c1';
HangarC.aterriza('c1', A, t);
paso(1);
comprueba('A se posa autorizado: posado', ultimo('a') === 'posado');
// 12/10/2026: la boca del hangar se ocupa solo mientras A se posa y baja; B, el siguiente de la cola, puede ir
// bajando ya (si llega antes de que A haya bajado, el servidor lo sostiene en el aire).
comprueba('A en la plataforma: B, que esperaba, pasa a tener turno', cuantos('b', 'autorizado_espera') >= 1, ultimo('b'));
comprueba('y la torre se lo dice una vez', cuantos('b', 'autorizado_espera') === 1);

console.log('--- Intrusion ---');
const C = { id: 'c', name: 'Orion', token: 'tc', systemId: 's' };
ships.set('c', C);
pon(C, 3000, 1200);
paso(1);
pon(C, 200, 150);
paso(1);
comprueba('C baja sobre la plataforma sin permiso: intrusion', ultimo('c') === 'intrusion', ultimo('c'));
paso(5);
comprueba('el aviso tiene pausa', cuantos('c', 'intrusion') === 1);
ships.delete('c'); Torre.sale(C);

console.log('--- La cola: tres en espera ---');
// B tiene turno; otras dos piden pista y esperan, cada una con su puesto.
const D = { id: 'd', name: 'Vega', token: 'td', systemId: 's' };
const E = { id: 'e', name: 'Lira', token: 'te', systemId: 's' };
ships.set('d', D); ships.set('e', E);
pon(D, 4000, 1500); pon(E, 4500, 1500);
paso(1);
Torre.solicita(D); Torre.solicita(E);
comprueba('D y E esperan', ultimo('d') === 'espera' && ultimo('e') === 'espera');
comprueba('en la cola, por orden: B, D, E', JSON.stringify(HangarC.estado('c1', t).cola) === '["b","d","e"]',
    JSON.stringify(HangarC.estado('c1', t).cola));
comprueba('D sabe que es el segundo', Torre._interno().naves.get('d').puesto === 2);
// B se posa y baja: D pasa a tener turno; E sube al primer puesto de espera.
pon(B, 0, 3); B.isLanded = true; B.landedCityId = 'c1';
HangarC.aterriza('c1', B, t);
paso(1);
comprueba('B se posa: D autorizado', cuantos('d', 'autorizado_espera') === 1, ultimo('d'));
comprueba('E sigue esperando, ahora el segundo', ultimo('e') === 'espera' && Torre._interno().naves.get('e').puesto === 2);
// D se va de la zona sin aterrizar: deja el turno y E lo coge.
pon(D, 30000, 3000);
paso(1);
comprueba('D se va: E autorizado', cuantos('e', 'autorizado_espera') === 1, ultimo('e'));
ships.delete('d'); ships.delete('e'); Torre.sale(D); Torre.sale(E); HangarC.retira(E);
B.isLanded = false; B.landedCityId = ''; HangarC.libera(B);
pon(B, 3000, 1200);

console.log('--- Despegue ---');
A.guardada = false;
paso(1);
Torre.solicita(A);
comprueba('posado, pedir: despegue', ultimo('a') === 'despegue');
A.isLanded = false; A.landedCityId = '';
pon(A, 0, 60);
paso(1);
comprueba('despegar con permiso no regaña', cuantos('a', 'despegue_sin_permiso') === 0);
comprueba('subir desde la plataforma no es una intrusion', cuantos('a', 'intrusion') === 0, ultimo('a'));

console.log('--- Salida ---');
pon(A, 12000, 2000);
paso(1);
comprueba('lejos: salida', ultimo('a') === 'salida');
Torre.solicita(A);
comprueba('fuera de zona no hay torre', ultimo('a') === 'sin_torre');

console.log('--- Caducidad ---');
pon(A, 5000, 1000);
paso(1);
comprueba('vuelve a entrar: contacto', ultimo('a') === 'contacto');
Torre.solicita(B);
comprueba('B pide pista y la tiene', ultimo('b') === 'autorizado' || ultimo('b') === 'ya_autorizado', ultimo('b'));
// El turno dura dos minutos si no se posa.
paso(125);
comprueba('la autorizacion de B caduca sin aterrizar', cuantos('b', 'caducada') === 1);

console.log('--- Plataforma ya retenida por la propia nave ---');
// La nave saco su nave del almacen (fase 'plataforma') y se fue volando sin
// soltarla: pedir pista no puede autorizar y cancelar en el mismo tic.
HangarC._reinicia();
pon(A, 5000, 800); A.isLanded = false; A.guardada = false;
paso(1);
HangarC.aterriza('c1', 'a', t);
const antes = cuantos('a', 'caducada');
Torre.solicita(A);
paso(2);
comprueba('autoriza y no cancela al momento', Torre._interno().naves.get('a').autorizado && cuantos('a', 'caducada') === antes, ultimo('a'));
comprueba('una plataforma retenida por una nave que vuela se suelta',
    HangarC.sueltaHuerfanas((id) => (id === 'a' ? A : null)).length === 1 && HangarC.estado('c1', t).fase === 'libre');

console.log('--- Posada en el campo, lejos de la ciudad ---');
// Antes la metia en la zona por estar posada y al tic siguiente la sacaba:
// "salida" una y otra vez.
pon(A, 20000, 0); A.isLanded = true; A.landedCityId = '';
paso(1);
const salidas = cuantos('a', 'salida');
paso(10);
comprueba('posada lejos, la torre calla', cuantos('a', 'salida') === salidas, ultimo('a'));
A.isLanded = false;
paso(1);

console.log('--- Despegar desde la superficie, cerca de la ciudad ---');
// Dentro de la zona pero fuera de la plataforma: la torre no tiene nada que decir.
pon(A, 600, 0); A.isLanded = true; A.landedCityId = '';
paso(1);
const antesSup = dichos.filter((d) => d.id === 'a').length;
A.isLanded = false; pon(A, 600, 40);
paso(2);
comprueba('despega del campo, la torre calla', cuantos('a', 'despegue_sin_permiso') === 0
    && dichos.filter((d) => d.id === 'a').length === antesSup, ultimo('a'));

console.log('--- Sin nombres en la voz ---');
comprueba('a F5 no se le pide nada con el nombre del piloto', pedidos.length > 0 && !pedidos.some((t) => /Halcon/.test(t)),
    pedidos.find((t) => /Halcon/.test(t)) || String(pedidos.length) + ' pedidos');
comprueba('ni con el de la ciudad', !pedidos.some((t) => /Jita/.test(t)));

console.log('--- Variedad ---');
const Frases = require('../torre/frases.js');
comprueba('mas de cien frases fijas', Frases.fijas().length >= 100, String(Frases.fijas().length));
comprueba('sin cifras ni exclamaciones', !Frases.fijas().some((x) => /[\d!¡]/.test(x)));

Date.now = RealNow;
console.log(fallos ? `\n${fallos} fallos` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
