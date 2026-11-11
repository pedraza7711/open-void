// Decoracion de viviendas: reglas de colocacion, movimiento, borrado y
// persistencia, contra el modulo directamente.
//
//     node server/tests/decoracion.js
//
// Lo que se prueba es lo que un servidor no puede fiarse de que haga el
// cliente: que una pieza cae DENTRO o FUERA segun su ambito, que no se
// solapa con otra, que una de pared se pega al muro con el giro que toca,
// que no se tapa la puerta, que el limite de piezas se respeta, y que
// todo sobrevive a un reinicio.

const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_deco_'));

const Viviendas = require('../viviendas');
const Deco = require('../decoracion');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}
const cerca = (a, b, tol = 0.002) => Math.abs(a - b) <= tol;

function casaNueva() {
    return { id: 'casa_t', ownerToken: 'tok_dueno', ownerName: 'D', planetId: 'p', nx: 0, ny: 1, nz: 0,
        platformRadius: 26, deckRadius: 7040, baseRadius: 7030, objetos: [] };
}

console.log('=== El catalogo ===');
const cat = Deco.catalogoParaCliente();
comprueba('carga todo el catalogo', cat.length >= 150, String(cat.length));
comprueba('cada pieza trae medidas y modelo',
    cat.every(e => e.ancho > 0 && e.fondo > 0 && e.alto > 0 && /\.glb$/.test(e.modelo)));
comprueba('los ids son unicos', new Set(cat.map(e => e.id)).size === cat.length);
comprueba('cada modelo existe en el cliente',
    cat.every(e => fs.existsSync(path.join(__dirname, '..', '..', 'client', e.modelo.replace('res://', '')))));
const montajes = new Set(cat.map(e => e.montaje));
comprueba('hay piezas de suelo, pared y techo', montajes.has('suelo') && montajes.has('pared') && montajes.has('techo'));

console.log('');
console.log('=== Las medidas de la casa coinciden con el cliente ===');
const gd = fs.readFileSync(path.join(__dirname, '..', '..', 'client', 'scripts', 'PlanetHousing.gd'), 'utf8');
function constanteGd(nombre) {
    const m = gd.match(new RegExp('const\\s+' + nombre + '\\s*:?=\\s*([0-9.]+)'));
    return m ? parseFloat(m[1]) : NaN;
}
comprueba('ANCHO', constanteGd('ANCHO') === Deco.CASA.ancho, String(constanteGd('ANCHO')));
comprueba('FONDO', constanteGd('FONDO') === Deco.CASA.fondo, String(constanteGd('FONDO')));
comprueba('ALTO_PARED', constanteGd('ALTO_PARED') === Deco.CASA.alto, String(constanteGd('ALTO_PARED')));
comprueba('GROSOR', constanteGd('GROSOR') === Deco.CASA.grosor, String(constanteGd('GROSOR')));
comprueba('PUERTA_ANCHO', constanteGd('PUERTA_ANCHO') === Deco.CASA.puertaAncho, String(constanteGd('PUERTA_ANCHO')));
comprueba('TECHO_VUELO', constanteGd('TECHO_VUELO') === Deco.CASA.vueloTecho, String(constanteGd('TECHO_VUELO')));

console.log('');
console.log('=== Colocar ===');
let casa = casaNueva();
let r = Deco.coloca(casa, 'sofa', -2.0, -1.0, 0);
comprueba('un sofa dentro de la casa se coloca', r.ok, r.motivo || '');
comprueba('recibe un id', r.ok && /^d[0-9a-z]+$/.test(r.obj.id), r.ok ? r.obj.id : '');
comprueba('queda guardado en la casa', casa.objetos.length === 1);

r = Deco.coloca(casa, 'sofa', 30, 0, 0);
comprueba('fuera de la parcela se rechaza', !r.ok, r.motivo);
r = Deco.coloca(casa, 'objeto_que_no_existe', 0, 0, 0);
comprueba('un objeto que no esta en el catalogo se rechaza', !r.ok && r.motivo === 'objeto_desconocido', r.motivo);
r = Deco.coloca(casa, 'sofa', NaN, 0, 0);
comprueba('coordenadas que no son numeros se rechazan', !r.ok && r.motivo === 'posicion_invalida', r.motivo);
r = Deco.coloca(casa, 'sofa', 0, 0, Infinity);
comprueba('un giro infinito se rechaza', !r.ok);

console.log('');
console.log('=== Interior y exterior ===');
casa = casaNueva();
r = Deco.coloca(casa, 'fuente', 0, 0, 0);
comprueba('una fuente de exterior NO entra en la casa', !r.ok && r.motivo === 'solo_exterior', r.motivo);
r = Deco.coloca(casa, 'fuente', 0, 12, 0);
comprueba('la misma fuente si va en el jardin', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'fuente', 0, 60 - 1, 0);
comprueba('pero no fuera de la plataforma', !r.ok, r.motivo);
r = Deco.coloca(casa, 'cama', 0, 14, 0);
comprueba('una cama de interior NO va al jardin', !r.ok && r.motivo === 'solo_interior', r.motivo);
r = Deco.coloca(casa, 'mesa_rustica', 0, 14, 0);
comprueba('una pieza "ambos" va fuera', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'mesa_rustica', -2, -1, 0);
comprueba('y tambien dentro', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'seto', 4.9, 0, 0);
comprueba('una pieza de exterior no puede quedar debajo del alero', !r.ok, r.motivo);

console.log('');
console.log('=== Muros del interior ===');
casa = casaNueva();
r = Deco.coloca(casa, 'sofa', 4.4, 0, 0);
comprueba('una pieza que se sale por el muro se rechaza', !r.ok && r.motivo === 'solo_interior', r.motivo);
r = Deco.coloca(casa, 'sofa', 0, 3.3, 0);
comprueba('y por la pared delantera', !r.ok, r.motivo);

console.log('');
console.log('=== La puerta ===');
casa = casaNueva();
r = Deco.coloca(casa, 'mesa', 0, 2.5, 0);
comprueba('no se puede tapar el umbral por dentro', !r.ok && r.motivo === 'puerta', r.motivo);
r = Deco.coloca(casa, 'arbol_grande', 0, 6.5, 0);
comprueba('ni por fuera', !r.ok && r.motivo === 'puerta', r.motivo);
r = Deco.coloca(casa, 'arbol_grande', 8, 6.5, 0);
comprueba('a un lado de la puerta si vale', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'alfombra', 0, 2.2, 0);
comprueba('una alfombra en el umbral no molesta', r.ok, r.motivo || '');

console.log('');
console.log('=== Solapes ===');
casa = casaNueva();
Deco.coloca(casa, 'mesa', -2, -1, 0);
r = Deco.coloca(casa, 'mesa', -2.9, -1, 0);
comprueba('dos mesas que se pisan a medias se rechazan (con el centro dentro de la otra se apilarian)', !r.ok && r.motivo === 'ocupado', r.motivo);
r = Deco.coloca(casa, 'mesa', -2.9, -1, 0);
comprueba('ni parcialmente encima', !r.ok && r.motivo === 'ocupado', r.motivo);
r = Deco.coloca(casa, 'mesa', 1.0, -1, 0);
comprueba('a un lado, con hueco, si', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'alfombra', -2, -1, 0);
comprueba('una alfombra puede ir bajo una mesa', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'mesa', -2, 1.8, Math.PI / 2);
comprueba('el solape se mide con el giro puesto', r.ok, r.motivo || '');
const c2 = casaNueva();
Deco.coloca(c2, 'estanteria', -3, -2, 0);
r = Deco.coloca(c2, 'estanteria', -3, -2.1, Math.PI / 2);
comprueba('girar una pieza no la deja atravesar a otra', !r.ok, r.motivo);

console.log('');
console.log('=== Piezas de pared ===');
casa = casaNueva();
r = Deco.coloca(casa, 'tapiz_desierto', 0.0, -3.0, 0);
comprueba('un tapiz se pega al muro del fondo', r.ok && r.obj.z < -3.2, r.ok ? 'z=' + r.obj.z : r.motivo);
comprueba('mirando hacia dentro (giro de media vuelta)', r.ok && cerca(Math.abs(r.obj.giro), Math.PI, 0.001), r.ok ? String(r.obj.giro) : '');
r = Deco.coloca(casa, 'tapiz_estelar', -4.0, 1.0, 1.234);
comprueba('el giro que manda el cliente se IGNORA en una pared', r.ok && cerca(r.obj.giro, Deco.giroHacia(1, 0)), r.ok ? String(r.obj.giro) : r.motivo);
comprueba('y queda en el muro izquierdo', r.ok && r.obj.x < -4.2, r.ok ? 'x=' + r.obj.x : '');
r = Deco.coloca(casa, 'cuadro_paisaje', 0.0, 3.4, 0);
comprueba('en la pared de la puerta se aparta de la puerta', r.ok && Math.abs(r.obj.x) >= 0.9 + 0.15, r.ok ? 'x=' + r.obj.x : r.motivo);
r = Deco.coloca(casa, 'tapiz_desierto', 0.0, -3.0, 0);
comprueba('dos tapices no pueden ocupar el mismo trozo de muro', !r.ok && r.motivo === 'ocupado', r.motivo);
r = Deco.coloca(casa, 'tapiz_desierto', 3.5, -3.0, 0);
comprueba('en otro trozo de muro si', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'sofa', 0.0, -2.6, 0);
comprueba('un sofa puede ir bajo un tapiz colgado', r.ok, r.motivo || '');

console.log('');
console.log('=== Piezas de techo ===');
casa = casaNueva();
r = Deco.coloca(casa, 'arana', 0, 0, 0);
comprueba('una lampara de araña cuelga en el interior', r.ok, r.motivo || '');
r = Deco.coloca(casa, 'arana', 9, 0, 0);
comprueba('no fuera de la casa', !r.ok && r.motivo === 'fuera_del_interior', r.motivo);
r = Deco.coloca(casa, 'mesa', 0, 0, 0);
comprueba('y no impide poner una mesa debajo', r.ok, r.motivo || '');

console.log('');
console.log('=== Mover ===');
casa = casaNueva();
const a = Deco.coloca(casa, 'mesa', -2, -1, 0).obj;
const b = Deco.coloca(casa, 'sofa', 2, -1, 0).obj;
r = Deco.mueve(casa, a.id, -2.5, 0.5, 0.7);
comprueba('mover una pieza a un sitio libre', r.ok && cerca(r.obj.x, -2.5) && cerca(r.obj.z, 0.5) && cerca(r.obj.giro, 0.7), r.motivo || '');
comprueba('conserva su id y su tipo', r.ok && r.obj.id === a.id && r.obj.tipo === 'mesa');
comprueba('no se duplica', casa.objetos.length === 2);
r = Deco.mueve(casa, a.id, 0.6, -1, 0);
comprueba('mover pisando a otra se rechaza', !r.ok && r.motivo === 'ocupado', r.motivo);
comprueba('y la pieza se queda donde estaba', cerca(casa.objetos.find(o => o.id === a.id).x, -2.5));
r = Deco.mueve(casa, a.id, -2.4, 0.5, 0.7);
comprueba('una pieza no choca consigo misma al moverse un poco', r.ok, r.motivo || '');
r = Deco.mueve(casa, 'd_inexistente', 0, 0, 0);
comprueba('mover algo que no existe se rechaza', !r.ok && r.motivo === 'no_existe', r.motivo);
r = Deco.mueve(casa, a.id, 30, 0, 0);
comprueba('mover fuera de la parcela se rechaza', !r.ok, r.motivo);

console.log('');
console.log('=== Quitar ===');
r = Deco.quita(casa, b.id);
comprueba('quitar una pieza', r.ok && casa.objetos.length === 1, r.motivo || '');
r = Deco.quita(casa, b.id);
comprueba('quitarla dos veces se rechaza', !r.ok && r.motivo === 'no_existe', r.motivo);
r = Deco.coloca(casa, 'sofa', 2, -1, 0);
comprueba('el hueco vuelve a estar libre', r.ok, r.motivo || '');
comprueba('los ids no se reutilizan', r.ok && r.obj.id !== b.id, r.ok ? r.obj.id : '');

console.log('');
console.log('=== Limite ===');
casa = casaNueva();
let puestas = 0;
for (let i = 0; i < 600 && puestas < Deco.MAX_OBJETOS; i++) {
    const rr = Deco.coloca(casa, 'antorcha', -22 + (i % 23) * 2.0, -22 + Math.floor(i / 23) * 2.0, 0);
    if (rr.ok) puestas++;
}
comprueba('se llega al tope de piezas', casa.objetos.length === Deco.MAX_OBJETOS, String(casa.objetos.length));
r = Deco.coloca(casa, 'antorcha', 1, 13, 0);
comprueba('pasado el tope se rechaza', !r.ok && r.motivo === 'casa_llena', r.motivo);

console.log('');
console.log('=== Quien puede amueblar ===');
const planeta = { x: 0, y: 0, z: 0 };
casa = casaNueva();
delete process.env.NAVES_DECO_SIN_CERCANIA;
const dentro = { token: 'tok_dueno', isOnFoot: true, footX: 0, footY: 7040, footZ: 0 };
comprueba('el dueño, a pie y en su casa, puede', Deco.puedeEditar(dentro, casa, planeta).ok);
comprueba('otro jugador no', Deco.puedeEditar(Object.assign({}, dentro, { token: 'otro' }), casa, planeta).motivo === 'no_es_tuya');
comprueba('sin sesion no', Deco.puedeEditar({ isOnFoot: true }, casa, planeta).motivo === 'sin_sesion');
comprueba('el dueño en la nave no', Deco.puedeEditar(Object.assign({}, dentro, { isOnFoot: false }), casa, planeta).motivo === 'no_estas_a_pie');
comprueba('el dueño lejos de la casa no',
    Deco.puedeEditar(Object.assign({}, dentro, { footX: 500 }), casa, planeta).motivo === 'estas_lejos');
comprueba('el dueño justo al borde del alcance si',
    Deco.puedeEditar(Object.assign({}, dentro, { footX: Deco.ALCANCE_EDICION - 1 }), casa, planeta).ok);

console.log('');
console.log('=== Persistencia ===');
Viviendas._reinicia();
const compra = { token: 'tok_p', name: 'P', credits: 5000, systemId: 'Jita', footX: 0, footY: 0, footZ: 0 };
// Se registra una casa directamente en el almacen, como si ya se hubiera comprado.
Viviendas.carga();
const guardada = { id: 'casa_persist', ownerToken: 'tok_p', ownerName: 'P', systemId: 'Jita', planetId: 'planet_x',
    nx: 0, ny: 1, nz: 0, platformRadius: 26, deckRadius: 7040, baseRadius: 7030, seed: 1, nivel: 1, objetos: [], createdAt: 1 };
fs.writeFileSync(path.join(process.env.NAVES_DATA, 'viviendas.json'), JSON.stringify({ version: 1, casas: [guardada] }));
Viviendas.carga();
let enMemoria = Viviendas.deLPlaneta('planet_x')[0];
comprueba('la casa cargada trae su lista de objetos', Array.isArray(enMemoria.objetos));
const p1 = Deco.coloca(enMemoria, 'sofa', -2, -1, 0.5);
const p2 = Deco.coloca(enMemoria, 'tapiz_desierto', 0, -3, 0);
const p3 = Deco.coloca(enMemoria, 'planta', 3, 1, 0);
Deco.mueve(enMemoria, p3.obj.id, 3.5, 1.5, 1.0);
Deco.quita(enMemoria, p2.obj.id);
const antes = JSON.stringify(enMemoria.objetos);
Viviendas._reinicia();
Viviendas.carga();
enMemoria = Viviendas.deLPlaneta('planet_x')[0];
comprueba('tras reiniciar siguen los objetos', JSON.stringify(enMemoria.objetos) === antes, enMemoria.objetos.length + ' objetos');
comprueba('con su ultima posicion', cerca(enMemoria.objetos.find(o => o.id === p3.obj.id).x, 3.5));
comprueba('y sin el que se quito', !enMemoria.objetos.find(o => o.id === p2.obj.id));
const p4 = Deco.coloca(enMemoria, 'planta', -3, 1.5, 0);
comprueba('el contador de ids sigue tras reiniciar (sin repetir)',
    p4.ok && ![p1.obj.id, p2.obj.id, p3.obj.id].includes(p4.obj.id), p4.ok ? p4.obj.id : p4.motivo);

console.log('');
console.log('=== Un objeto roto en el archivo no tumba la casa ===');
const rota = JSON.parse(JSON.stringify(guardada));
rota.objetos = [{ id: 'd1', tipo: 'sofa', x: 1, z: 1, giro: 0 }, { id: 'd2' }, null, { id: 'd3', tipo: 'mesa', x: 'no', z: 1, giro: 0 }];
fs.writeFileSync(path.join(process.env.NAVES_DATA, 'viviendas.json'), JSON.stringify({ version: 1, casas: [rota] }));
Viviendas._reinicia();
Viviendas.carga();
const cargada = Viviendas.deLPlaneta('planet_x')[0];
comprueba('la casa carga', !!cargada);
comprueba('solo se conserva el objeto sano', cargada && cargada.objetos.length === 1 && cargada.objetos[0].id === 'd1');
const antigua = JSON.parse(JSON.stringify(guardada));
delete antigua.objetos;
fs.writeFileSync(path.join(process.env.NAVES_DATA, 'viviendas.json'), JSON.stringify({ version: 1, casas: [antigua] }));
Viviendas._reinicia();
Viviendas.carga();
comprueba('una casa guardada antes de la decoracion carga con lista vacia',
    Array.isArray(Viviendas.deLPlaneta('planet_x')[0].objetos) && Viviendas.deLPlaneta('planet_x')[0].objetos.length === 0);

console.log('');
console.log('=== Lo que viaja por la red ===');
const publico = Viviendas.paraCliente(Object.assign({}, guardada, { objetos: [{ id: 'd1', tipo: 'sofa', x: 1, z: 2, giro: 0, secreto: 'x' }] }), 'otro');
comprueba('la casa lleva sus objetos', publico.objetos.length === 1 && publico.objetos[0].tipo === 'sofa');
comprueba('y solo los campos publicos', !('secreto' in publico.objetos[0]));
comprueba('el token del dueño sigue sin viajar', JSON.stringify(publico).indexOf('tok_p') === -1);

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' COMPROBACIONES FALLIDAS');
process.exit(fallos === 0 ? 0 : 1);
