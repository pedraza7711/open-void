/**
 * VIAJAR DE PASAJERO EN LA NAVE DE OTRO (las reglas, sin servidor)
 *
 *     node server/tests/a_bordo.js
 *
 * juego/a_bordo.js con un mundo de mentira: la nave del pasajero le sigue
 * al bajarse lejos (posada al lado), al llegar a un almacen de ciudad
 * (guardada en el), y en un salto (cambia de sistema con la anfitriona); los
 * pasajeros sin anfitriona se echan. Lo que llega por la red, en
 * a_bordo_en_juego.js.
 */
const HangarC = require('../hangar_ciudad');
const JuegoABordo = require('../juego/a_bordo.js');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };

const ships = new Map();
const avisos = [];
const guardadas = [];
JuegoABordo.conecta({
    ships,
    getGroundRadius: () => 1000,
    broadcastEventToSystem: (sys, m) => avisos.push(Object.assign({ sys }, m)),
    guardaFichaDe: (n) => guardadas.push(n.id),
});
const { ABordo } = JuegoABordo;

function nave(id, extra) {
    return Object.assign({
        id, name: id, systemId: 'Jita', entityType: 'ship', x: 0, y: 0, z: 0,
        headingX: 0, headingY: 0, headingZ: 1, upX: 0, upY: 1, upZ: 0, rotY: 0.5,
        isLanded: false, isParked: false, isOnFoot: false, landedOnId: null,
    }, extra);
}
function pasajero(id, host, dueno) {
    return {
        id, name: id, systemId: host.systemId, entityType: 'pasajero', insideShipId: host.id, dueno,
        hostX0: host.x, hostY0: host.y, hostZ0: host.z, hostLandedOn0: host.landedOnId || null,
    };
}
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);

ships.set('planeta', { id: 'planeta', entityType: 'planet', systemId: 'Jita', x: 0, y: 0, z: 0, radius: 1000 });

console.log('--- Bajarse donde esta la nave ---');
let host = nave('host', { x: 0, y: 1000, z: 0, isLanded: true, landedOnId: 'planeta' });
let suya = nave('suya', { x: 0, y: 0, z: 1000, isLanded: true, landedOnId: 'planeta', isOnFoot: true });
ships.set('host', host); ships.set('suya', suya);
let p = pasajero('pasajero_1', host, 'suya');
ships.set('pasajero_1', p);
comprueba('sin moverse la anfitriona, no ha viajado', !ABordo.haViajado(p, host));
comprueba('y al bajarse la nave propia no se mueve', ABordo.alBajar(p, suya) === false && suya.z === 1000);
// La anfitriona vuela a otro sitio del planeta y se posa.
host.x = 1000; host.y = 0; host.z = 0;
comprueba('ahora si ha viajado', ABordo.haViajado(p, host));
host.isLanded = false;
comprueba('en vuelo no se mueve nada', ABordo.alBajar(p, suya) === false && suya.z === 1000);
host.isLanded = true;
comprueba('posada lejos: la nave propia le sigue', ABordo.alBajar(p, suya) === true);
const d = dist(suya, host);
comprueba('queda al lado de la anfitriona (unos 34 m)', d > 25 && d < 40, d.toFixed(1) + ' m');
comprueba('en el suelo del planeta', Math.abs(Math.hypot(suya.x, suya.y, suya.z) - 1000) < 1e-6);
comprueba('posada en ese planeta, con el piloto a pie', suya.isLanded && suya.landedOnId === 'planeta' && suya.isOnFoot);
comprueba('mirando como ella', suya.rotY === host.rotY && suya.headingZ === host.headingZ);
comprueba('y se guarda la ficha', guardadas.includes('suya'));

console.log('--- La anfitriona entra en el almacen de una ciudad ---');
HangarC._reinicia();
avisos.length = 0;
host = nave('host2', { x: 0, y: 1000, z: 0, isLanded: true, landedOnId: 'planeta' });
suya = nave('suya2', { x: 0, y: 0, z: 1000, isLanded: true, landedOnId: 'planeta', isOnFoot: true });
ships.set('host2', host); ships.set('suya2', suya);
ships.set('pasajero_2', pasajero('pasajero_2', host, 'suya2'));
host.x = 0; host.y = 0; host.z = -1000; host.landedCityId = 'ciudad_x'; host.landedCity = 'Ciudad X';
ABordo.alGuardar(host, 'ciudad_x');
comprueba('el pasajero sale', !ships.has('pasajero_2') && avisos.some((a) => a.pasajeroId === 'pasajero_2' && a.motivo === 'guardada'));
comprueba('su nave queda guardada en ese almacen', suya.guardada && HangarC.estaGuardada('suya2')
    && HangarC.paraNave('ciudad_x', 'suya2', Date.now()).guardada);
comprueba('en esa ciudad, posada y con el piloto a pie', suya.isLanded && suya.landedCityId === 'ciudad_x' && suya.isOnFoot);
comprueba('y la puede pedir en el terminal', HangarC.pide('ciudad_x', 'suya2', Date.now()).ok);

console.log('--- La anfitriona salta de sistema ---');
avisos.length = 0;
host = nave('host3', { x: 50, y: 0, z: 0, isLanded: false });
suya = nave('suya3', { x: 0, y: 0, z: 1000, isLanded: true, landedOnId: 'planeta', isOnFoot: true });
ships.set('host3', host); ships.set('suya3', suya);
ships.set('pasajero_3', pasajero('pasajero_3', host, 'suya3'));
const cambios = [];
const cambia = (v, s, dest, sitio) => { cambios.push({ id: v.id, dest, sitio }); v.systemId = dest; Object.assign(v, sitio); };
ABordo.alSaltar(host, 'Amarr', { x: 100, y: 0, z: 100 }, cambia, () => null);
comprueba('el pasajero sale (vuelve a sus mandos)', !ships.has('pasajero_3') && avisos.some((a) => a.pasajeroId === 'pasajero_3' && a.motivo === 'salto'));
comprueba('su nave salta al mismo sistema', cambios.length === 1 && cambios[0].id === 'suya3' && suya.systemId === 'Amarr');
comprueba('al lado de la llegada, no encima', dist(suya, { x: 100, y: 0, z: 100 }) > 20 && dist(suya, { x: 100, y: 0, z: 100 }) < 80);
comprueba('ya no esta posada ni a pie', !suya.isLanded && !suya.isOnFoot && suya.landedOnId === null);

console.log('--- Pasajeros sin anfitriona ---');
avisos.length = 0;
ships.set('pasajero_4', pasajero('pasajero_4', nave('fantasma', {}), 'suya'));
ships.set('pasajero_5', pasajero('pasajero_5', ships.get('host'), 'suya'));
ABordo.huerfanos();
comprueba('el de una nave que ya no esta, fuera', !ships.has('pasajero_4') && avisos.some((a) => a.pasajeroId === 'pasajero_4' && a.motivo === 'nave_perdida'));
comprueba('el de una nave que sigue, dentro', ships.has('pasajero_5'));
ships.get('host').systemId = 'Otro';
ABordo.huerfanos();
comprueba('el de una nave que se fue a otro sistema, fuera', !ships.has('pasajero_5'));

console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
