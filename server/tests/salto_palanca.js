// LA PALANCA DE SALTO (server/juego/salto.js), sin servidor:
//
//     node server/tests/salto_palanca.js
//
//   - Galaxia.direccion: unitaria y la de vuelta es la contraria;
//   - compruebaPalanca: el morro dentro del cono y la velocidad HACIA la
//     estrella (de lado no cuenta);
//   - tiraPalanca: cargando no entra; listo y desalineado -> palanca_no sin
//     perder la carga; listo, alineado y rapido -> entrando;
//   - tickSaltos: la carga acaba en 'listo' y NO salta sola.

const Galaxia = require('../galaxia');
const Ajustes = require('../ajustes');
const Salto = require('../juego/salto.js');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle ? '   ' + detalle : ''}`);
}

const ships = new Map();
const enviados = [];
const socket = { send: (t) => enviados.push(JSON.parse(t)) };
Salto.conecta({
    SOLAR_SYSTEMS: {}, aduana: () => {}, citiesForSystem: () => ({}), enviaCajas: () => {}, ships,
    syncHeadingFromAngles: () => {}, socketDe: () => socket, cargaSistema: () => true,
});

console.log('--- La direccion de la estrella ---');
// Del sistema de inicio a su vecino mas cercano (antes, Jita y Rens).
const M = require('./_mundo');
const INI = M.INICIO, VECINO = M.otroSistema();
const d = Galaxia.direccion(INI, VECINO);
const v = Galaxia.direccion(VECINO, INI);
comprueba('unitaria', d && Math.abs(Math.hypot(d.x, d.y, d.z) - 1) < 1e-9, JSON.stringify(d));
comprueba('la de vuelta, la contraria', v && Math.abs(d.x + v.x) + Math.abs(d.y + v.y) + Math.abs(d.z + v.z) < 1e-9);
comprueba('un destino que no existe: nada', Galaxia.direccion(INI, 'G-0_x') === null);

console.log('--- compruebaPalanca ---');
const alinea = Ajustes.valor('salto_alinea_grados');
const velMin = Ajustes.valor('salto_vel_min');
const dir = { x: 1, y: 0, z: 0 };
const nave = (grados, vHacia, vLado = 0) => {
    const a = (grados * Math.PI) / 180;
    return { headingX: Math.cos(a), headingY: 0, headingZ: Math.sin(a), vx: vHacia, vy: 0, vz: vLado };
};
let p = Salto.compruebaPalanca(nave(0, velMin + 5), dir);
comprueba('alineado y rapido: entra', p.motivo === '', JSON.stringify(p));
p = Salto.compruebaPalanca(nave(alinea + 3, velMin + 5), dir);
comprueba('fuera del cono: desalineado', p.motivo === 'desalineado' && Math.abs(p.angulo - (alinea + 3)) < 0.2, JSON.stringify(p));
p = Salto.compruebaPalanca(nave(alinea - 2, velMin + 5), dir);
comprueba('dentro del cono: entra', p.motivo === '', JSON.stringify(p));
p = Salto.compruebaPalanca(nave(0, velMin * 0.5), dir);
comprueba('despacio: lenta', p.motivo === 'lenta', JSON.stringify(p));
p = Salto.compruebaPalanca(nave(0, 10, velMin * 3), dir);
comprueba('rapido pero de lado: lenta', p.motivo === 'lenta', JSON.stringify(p));
p = Salto.compruebaPalanca(nave(0, -velMin * 2), dir);
comprueba('marcha atras: lenta', p.motivo === 'lenta', JSON.stringify(p));

console.log('--- tiraPalanca y las fases ---');
const ship = Object.assign(nave(0, 0), { id: 'p1', name: 'Banco', token: 't', systemId: INI, shield: 100, armor: 100, hull: 100,
    combustible: 1000, cargoHold: {} });
ships.set(ship.id, ship);
ship.saltoCarga = { destino: VECINO, dir, fase: 'carga', hasta: Date.now() + 60000, vida: 300, helio: 0 };
const ultimo = () => enviados[enviados.length - 1] || {};
Salto.tiraPalanca(ship, socket);
comprueba('cargando: la palanca no entra', ultimo().estado === 'palanca_no' && ultimo().motivo === 'cargando', JSON.stringify(ultimo()));
ship.saltoCarga.hasta = Date.now() - 1;
Salto.tickSaltos();
comprueba('cargado: listo', ship.saltoCarga && ship.saltoCarga.fase === 'listo' && ultimo().estado === 'listo', JSON.stringify(ultimo()));
comprueba('con la guia para el cliente', ultimo().dir && ultimo().alinea === alinea && ultimo().velMin === velMin);
Salto.tickSaltos();
comprueba('listo NO salta solo', ship.systemId === INI && ship.saltoCarga.fase === 'listo');
Object.assign(ship, nave(40, velMin + 20));
Salto.tiraPalanca(ship, socket);
comprueba('desalineado: palanca_no', ultimo().estado === 'palanca_no' && ultimo().motivo === 'desalineado', JSON.stringify(ultimo()));
comprueba('y la carga sigue lista', ship.saltoCarga && ship.saltoCarga.fase === 'listo');
Object.assign(ship, nave(1, velMin + 20));
Salto.tiraPalanca(ship, socket);
comprueba('alineado y rapido: entrando', ultimo().estado === 'entrando' && ship.saltoCarga.fase === 'entrada', JSON.stringify(ultimo()));
// Un disparo con la palanca ya arriba no aborta el salto.
ship.hull = 50;
Salto.tickSaltos();
comprueba('con la palanca arriba, el daño no lo para', ship.saltoCarga && ship.saltoCarga.fase === 'entrada');

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : `${fallos} FALLOS`);
process.exit(fallos === 0 ? 0 : 1);
