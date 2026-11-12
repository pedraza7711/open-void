// Obra: la vivienda hecha a mano, pieza a pieza (vivienda_obra.js), contra
// el modulo directamente.
//
//     node server/tests/vivienda_obra.js
//
// Ranuras de la rejilla, apoyo y voladizo, hueco de escalera, piezas libres
// por caja, choques con la casa hecha, la puerta, el almacen y los muebles,
// quien paga y con que, lo que vuelve al desmontar, y las llaves.

const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_obra_'));
process.env.NAVES_DECO_SIN_CERCANIA = '1';

const Viviendas = require('../viviendas');
const Obra = require('../vivienda_obra');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

function casaNueva(estilo = 'obra') {
    return { id: 'casa_o', ownerToken: 'tok_dueno', ownerName: 'D', planetId: 'p', nx: 0, ny: 1, nz: 0,
        platformRadius: 20, deckRadius: 7040, baseRadius: 7030, estilo, objetos: [], piezas: [],
        almacen: { Feldespato: 1000, 'Cristal Abisal': 50 }, llaves: [] };
}
const dueno = { token: 'tok_dueno', name: 'D', cargoHold: {} };
const pon = (casa, d, quien = dueno) => Obra.coloca(casa, quien, Object.assign({ acabado: 'piedra', p: 0 }, d));

console.log('=== Catalogo ===');
const cat = Obra.catalogoParaCliente();
comprueba('trae piezas de las cuatro ranuras', ['celda', 'volumen', 'borde', 'libre']
    .every((r) => cat.piezas.some((p) => p.ranura === r)));
comprueba('celda de 3 m y pisos de 3 m', cat.celda === 3 && cat.alto === 3);
comprueba('el estilo obra esta entre los estilos', !!Viviendas.ESTILOS.obra);

console.log('');
console.log('=== Rejilla ===');
let casa = casaNueva();
let r = pon(casa, { tipo: 'suelo', i: 4, j: 0 });
comprueba('un suelo en la parcela se pone', r.ok, r.motivo || '');
comprueba('se cobra del almacen', casa.almacen.Feldespato === 994, String(casa.almacen.Feldespato));
comprueba('lleva calidad del lote', r.ok && r.pieza.cal > 0, r.ok ? String(r.pieza.cal) : '');
r = pon(casa, { tipo: 'suelo', i: 4, j: 0 });
comprueba('dos piezas en la misma ranura no', !r.ok && r.motivo === 'ocupado', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 7, j: 0 });
comprueba('fuera de la zona plana no', !r.ok && r.motivo === 'fuera_de_parcela', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 0.5, j: 0 });
comprueba('una celda que no es entera no', !r.ok && r.motivo === 'posicion_invalida', r.motivo);
r = pon(casa, { tipo: 'pared', i: 4, j: 0 });
comprueba('una pared sin lado no', !r.ok && r.motivo === 'posicion_invalida', r.motivo);
r = pon(casa, { tipo: 'pared', i: 4, j: 0, lado: 'x' });
comprueba('una pared en un borde si', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'nada', i: 0, j: 0 });
comprueba('una pieza que no existe no', !r.ok && r.motivo === 'pieza_desconocida', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 0, j: 0, p: 9 });
comprueba('por encima del ultimo piso no', !r.ok && r.motivo === 'piso_invalido', r.motivo);

console.log('');
console.log('=== Apoyo ===');
casa = casaNueva();
r = pon(casa, { tipo: 'suelo', i: 0, j: 3, p: 1 });
comprueba('un suelo en el aire no', !r.ok && r.motivo === 'sin_apoyo', r.motivo);
pon(casa, { tipo: 'suelo', i: 0, j: 3 });
r = pon(casa, { tipo: 'pared', i: 0, j: 3, lado: 'z' });
comprueba('pared en el piso 0', r.ok, r.motivo || '');
const pared = r.pieza;
r = pon(casa, { tipo: 'suelo', i: 0, j: 3, p: 1 });
comprueba('un suelo sobre una pared si', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'suelo', i: 1, j: 3, p: 1 });
comprueba('una celda de voladizo si', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'suelo', i: 2, j: 3, p: 1 });
comprueba('dos celdas de voladizo no', !r.ok && r.motivo === 'sin_apoyo', r.motivo);
r = pon(casa, { tipo: 'pared', i: 1, j: 3, p: 1, lado: 'x' });
comprueba('una pared sobre el suelo de arriba si', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'pared', i: 3, j: 3, p: 1, lado: 'x' });
comprueba('una pared de arriba sin suelo no', !r.ok && r.motivo === 'sin_apoyo', r.motivo);
r = pon(casa, { tipo: 'pared', i: 0, j: 3, p: 1, lado: 'z' });
comprueba('una pared sobre otra pared si', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'pared', i: -3, j: 3, p: 1, lado: 'z' });
comprueba('sin pared debajo ni suelo no', !r.ok && r.motivo === 'sin_apoyo', r.motivo);
r = Obra.quita(casa, pared.id);
comprueba('quitar la pared que lo aguanta todo no', !r.ok && r.motivo === 'sostiene', r.motivo);
const media = pon(casa, { tipo: 'media_pared', i: 3, j: 3, lado: 'z' });
const puntal = pon(casa, { tipo: 'columna', i: 3, j: 3 });
r = pon(casa, { tipo: 'suelo', i: 3, j: 3, p: 1 });
comprueba('una columna sostiene un suelo', r.ok && media.ok && puntal.ok, r.motivo || '');

console.log('');
console.log('=== Escalera ===');
casa = casaNueva();
pon(casa, { tipo: 'pared', i: 0, j: 0, lado: 'x' });
// Giro 0: sube hacia -z, ocupa (0, 0) y (0, -1).
r = pon(casa, { tipo: 'escalera', i: 0, j: 0, giro: 0 });
comprueba('una escalera en el piso 0', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'columna', i: 0, j: -1 });
comprueba('ocupa tambien la celda de delante', !r.ok && r.motivo === 'ocupado', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 0, j: 0, p: 1 });
comprueba('no se tapa el hueco de la escalera', !r.ok && r.motivo === 'hueco_de_escalera', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 0, j: -1, p: 1 });
comprueba('ni por la celda de arriba', !r.ok && r.motivo === 'hueco_de_escalera', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 1, j: 0, p: 1 });
comprueba('el rellano junto a ella si', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'escalera', i: 3, j: 0, giro: Math.PI / 2 });
comprueba('se guarda en cuartos de vuelta', r.ok && r.pieza.giro === 1, r.ok ? String(r.pieza.giro) : '');
comprueba('girada un cuarto ocupa (2, 0)', r.ok && !pon(casa, { tipo: 'columna', i: 2, j: 0 }).ok, r.motivo || '');

console.log('=== Piezas libres ===');
casa = casaNueva();
r = pon(casa, { tipo: 'farol', x: 5.2, z: -7.4, giro: 0.3 });
comprueba('un farol en cualquier punto', r.ok, r.motivo || '');
comprueba('queda donde se apunta', r.ok && r.pieza.x === 5.2 && r.pieza.z === -7.4);
const farol = r.pieza;
r = pon(casa, { tipo: 'jardinera', x: 5.3, z: -7.3 });
comprueba('otra encima no', !r.ok && r.motivo === 'ocupado', r.motivo);
r = pon(casa, { tipo: 'pared', i: 2, j: -3, lado: 'z' });
comprueba('una pared que atraviesa el farol no', !r.ok && r.motivo === 'ocupado', r.motivo);
r = Obra.mueve(casa, farol.id, { x: 10, z: 10, p: 0, giro: 1 });
comprueba('el farol se mueve', r.ok && farol.x === 10, r.motivo || '');
r = pon(casa, { tipo: 'farol', x: 0, z: 9, p: 1 });
comprueba('en el piso 1 sin suelo no', !r.ok && r.motivo === 'sin_apoyo', r.motivo);
r = Obra.mueve(casa, 'no_existe', { x: 0, z: 0, p: 0 });
comprueba('mover lo que no hay no', !r.ok);

console.log('');
console.log('=== Junto a una casa hecha ===');
casa = casaNueva('basica');
r = pon(casa, { tipo: 'suelo', i: 0, j: 0 });
comprueba('dentro de la casa no se construye', !r.ok && r.motivo === 'casa', r.motivo);
r = pon(casa, { tipo: 'pared', i: 0, j: 1, lado: 'z' });
comprueba('una pared tapando la puerta no', !r.ok && (r.motivo === 'puerta'), r.motivo);
r = pon(casa, { tipo: 'suelo', i: 0, j: 2 });
comprueba('un suelo delante de la puerta si (se pisa)', r.ok, r.motivo || '');
r = pon(casa, { tipo: 'pared', i: 0, j: -3, lado: 'z' });
comprueba('sobre el almacen de cajas no', !r.ok && r.motivo === 'almacen', r.motivo);
r = pon(casa, { tipo: 'suelo', i: 4, j: 3 });
comprueba('un porche a un lado si', r.ok, r.motivo || '');
casa.objetos.push({ id: 'd1', tipo: 'fuente', x: 12, z: 6, giro: 0, y: 0, sobre: '' });
r = pon(casa, { tipo: 'columna', i: 4, j: 2 });
comprueba('una columna sobre una fuente no', !r.ok && r.motivo === 'mueble', r.motivo);

console.log('');
console.log('=== Material ===');
casa = casaNueva();
casa.almacen = { Feldespato: 5 };
r = pon(casa, { tipo: 'suelo', i: 0, j: 0 });
comprueba('sin material suficiente no', !r.ok && r.motivo === 'faltan_materiales', r.motivo);
comprueba('y no se saca nada', casa.almacen.Feldespato === 5);
casa.almacen = { Feldespato: 100 };
r = pon(casa, { tipo: 'pared_ventana', i: 0, j: 0, lado: 'x' });
comprueba('una ventana pide vidrio', !r.ok && r.motivo === 'faltan_materiales' && r.falta === 'Vidrio', r.falta || r.motivo);
casa.almacen = { Feldespato: 100, Piroxeno: 100 };
r = pon(casa, { tipo: 'suelo', i: 0, j: 0, acabado: 'metal' });
comprueba('el metal cuesta mas', r.ok && 200 - casa.almacen.Feldespato - casa.almacen.Piroxeno === 9,
    JSON.stringify(casa.almacen));
r = Obra.quita(casa, r.pieza.id);
comprueba('al quitarla vuelve la mitad', r.ok && Object.values(r.vuelto).reduce((a, b) => a + b, 0) === 4, JSON.stringify(r.vuelto || {}));

console.log('');
console.log('=== Llaves ===');
casa = casaNueva();
const amigo = { token: 'tok_amigo', name: 'Amigo', cargoHold: { Feldespato: 30 }, isOnFoot: true };
comprueba('sin llave no construye', !Obra.puedeConstruir(amigo, casa, {}).ok);
r = Obra.daLlaves(casa, amigo, [{ token: 'tok_amigo', nombre: 'Amigo' }]);
comprueba('solo el dueño da llaves', !r.ok && r.motivo === 'no_es_tuya');
r = Obra.daLlaves(casa, dueno, [{ token: 'tok_amigo', nombre: 'Amigo' }, { token: 'tok_dueno', nombre: 'D' }]);
comprueba('el dueño se la da (y no a si mismo)', r.ok && r.dadas === 1 && casa.llaves.length === 1);
comprueba('con llave construye', Obra.puedeConstruir(amigo, casa, {}).ok);
const antes = casa.almacen.Feldespato;
r = pon(casa, { tipo: 'suelo', i: 1, j: 1 }, amigo);
comprueba('el invitado paga con su bodega', r.ok && amigo.cargoHold.Feldespato === 24 && casa.almacen.Feldespato === antes,
    JSON.stringify(amigo.cargoHold));
const pc = Viviendas.paraCliente(casa, 'tok_amigo');
comprueba('el invitado ve que tiene llave y no ve el almacen', pc.llave === true && !pc.almacen && pc.piezas.length === 1);
comprueba('el dueño ve a quien dio llave', JSON.stringify(Viviendas.paraCliente(casa, 'tok_dueno').llaves) === '["Amigo"]');
r = Obra.quitaLlave(casa, dueno, 'Amigo');
comprueba('se le quita la llave', r.ok && !Obra.puedeConstruir(amigo, casa, {}).ok);

console.log('');
console.log('=== Derribo y estilo ===');
casa = casaNueva();
pon(casa, { tipo: 'suelo', i: 0, j: 0 });
pon(casa, { tipo: 'pared', i: 0, j: 0, lado: 'x' });
pon(casa, { tipo: 'suelo', i: 0, j: 0, p: 1 });
r = Viviendas.cambiaEstilo(casa, { token: 'tok_dueno', credits: 1e6 }, 'basica');
comprueba('no cae una casa hecha encima de la obra', !r.ok && r.motivo === 'obra_estorba', r.motivo);
const almacenAntes = casa.almacen.Feldespato;
r = Obra.desmontaTodo(casa);
comprueba('desmontarlo todo deja la parcela vacia', r.ok && casa.piezas.length === 0 && r.ids.length === 3);
comprueba('y devuelve material', casa.almacen.Feldespato === almacenAntes + 9, String(casa.almacen.Feldespato - almacenAntes));

console.log('');
console.log('=== Muebles en el piso de arriba ===');
{
    const Deco = require('../decoracion');
    casa = casaNueva();
    casa.almacen = { Feldespato: 1e5, 'Cristal Abisal': 1e3 };
    const filas = [-1, 0, 1];
    for (const i of filas) for (const j of filas) pon(casa, { tipo: 'suelo', i, j });
    for (const i of filas) { pon(casa, { tipo: 'pared', i, j: 1, lado: 'z' }); pon(casa, { tipo: 'pared', i, j: -2, lado: 'z' }); }
    for (const i of filas) for (const j of filas) pon(casa, { tipo: 'suelo', i, j, p: 1 });
    // Paredes y techo arriba, salvo la fila delantera (terraza).
    for (const i of filas) pon(casa, { tipo: 'pared', i, j: -2, lado: 'z', p: 1 });
    for (const i of filas) for (const j of [-1, 0]) pon(casa, { tipo: 'suelo', i, j, p: 2 });
    for (const j of [-1, 0]) { pon(casa, { tipo: 'pared', i: 1, j, lado: 'x', p: 1 }); pon(casa, { tipo: 'pared', i: -2, j, lado: 'x', p: 1 }); }
    for (const i of filas) pon(casa, { tipo: 'pared', i, j: 0, lado: 'z', p: 1 });
    comprueba('la casa de dos pisos se levanta', casa.piezas.length > 30, String(casa.piezas.length));

    let m = Deco.coloca(casa, 'sofa', 0, -1.5, 0, 0, 1);
    comprueba('un sofa arriba, bajo el techo de arriba', m.ok && m.obj.p === 1 && m.obj.y === 3, m.ok ? 'y=' + m.obj.y : m.motivo);
    const sofaArriba = m.ok ? m.obj : null;
    m = Deco.coloca(casa, 'sofa', 0, 3.0, 0, 0, 1);
    comprueba('en la terraza (sin techo) lo de interior no', !m.ok && m.motivo === 'solo_interior', m.motivo);
    m = Deco.coloca(casa, 'fuente', 0, 3.0, 0, 0, 1);
    comprueba('lo de exterior en la terraza si', m.ok && m.obj.y === 3, m.ok ? '' : m.motivo);
    m = Deco.coloca(casa, 'fuente', 0, 7.5, 0, 0, 1);
    comprueba('arriba sin suelo debajo no', !m.ok && m.motivo === 'sin_suelo', m.motivo);
    m = Deco.coloca(casa, 'sofa', 0, -1.5, 0, 0, 0);
    comprueba('el mismo sitio abajo es otro piso: cabe', m.ok && m.obj.y === 0, m.ok ? '' : m.motivo);
    m = Deco.coloca(casa, 'fuente', 0.2, -1.4, 0, 0, 1);
    comprueba('arriba choca con lo de arriba', !m.ok && (m.motivo === 'ocupado' || m.motivo === 'demasiado_alto'), m.motivo);
    m = Deco.valida(casa, 'jarron', 0, -1.5, 0, null, 1);
    comprueba('y se apila sobre lo de arriba, no sobre lo de abajo', m.ok && m.sobre === sofaArriba.id && m.y > 3, m.ok ? m.sobre + ' y=' + m.y : m.motivo);
    m = Deco.coloca(casa, 'sofa', 0, -1.5, 0, 0, 9);
    comprueba('un piso que no existe no', !m.ok && m.motivo === 'piso_invalido', m.motivo);
    m = Deco.coloca(casa, 'sofa', 0, -1.5, 0, 0, 1.5);
    comprueba('un piso que no es entero no', !m.ok && m.motivo === 'piso_invalido', m.motivo);
    // Mover de un piso a otro.
    m = Deco.mueve(casa, sofaArriba.id, -2.5, -3.5, 0, 0);
    comprueba('se baja un mueble de piso moviendolo', m.ok && !m.obj.p && m.obj.y === 0, m.ok ? 'y=' + m.obj.y : m.motivo);
    m = Deco.mueve(casa, sofaArriba.id, 0, -1.5, 0, 1);
    comprueba('y se vuelve a subir', m.ok && m.obj.p === 1 && m.obj.y === 3, m.ok ? '' : m.motivo);
    // La obra no se puede quitar de debajo de un mueble, ni el techo de encima de lo de dentro.
    const losa = casa.piezas.find((q) => q.r === 'c' && q.p === 1 && q.i === 0 && q.j === -1);
    let q = Obra.quita(casa, losa.id);
    comprueba('no se quita el suelo de debajo de un mueble', !q.ok && q.motivo === 'mueble_encima', q.motivo);
    const techo = casa.piezas.find((x) => x.r === 'c' && x.p === 2 && x.i === 0 && x.j === -1);
    q = Obra.quita(casa, techo.id);
    comprueba('ni el techo de encima de un sofa', !q.ok && q.motivo === 'mueble_encima', q.motivo);
    q = Obra.desmontaTodo(casa);
    comprueba('ni se desmonta todo con muebles arriba', !q.ok && q.motivo === 'mueble_encima', q.motivo);
    // Una pared no se levanta atravesando un mueble de arriba.
    q = pon(casa, { tipo: 'farol', x: 0.3, z: -1.5, p: 1 });
    comprueba('una pieza de obra no atraviesa un mueble de arriba', !q.ok && q.motivo === 'mueble', q.motivo);
    // Apilado arriba: algo sobre una mesa del piso de arriba.
    const mesa = Deco.coloca(casa, 'mesa_comedor', -3, -3.5, 0, 0, 1);
    const encima = mesa.ok ? Deco.coloca(casa, 'jarron', -3, -3.5, 0, 0, 1) : { ok: false, motivo: mesa.motivo };
    comprueba('se apila sobre una mesa de arriba', encima.ok && encima.obj.sobre === mesa.obj.id && encima.obj.y > 3,
        encima.ok ? 'y=' + encima.obj.y : encima.motivo);
    // Una silla tiene las patas unos milimetros por debajo de su base: no choca con su suelo.
    const silla = Deco.coloca(casa, 'silla', -3.6, -2.2, 0, 0, 1);
    comprueba('una silla arriba no choca con el suelo que pisa', silla.ok, silla.ok ? '' : silla.motivo + ' ' + (silla.con || ''));
    const pc = Viviendas.paraCliente(casa, 'tok_dueno');
    comprueba('el cliente recibe el piso de cada mueble', pc.objetos.some((o) => o.p === 1) && pc.objetos.some((o) => !o.p));
}

console.log('');
console.log(fallos === 0 ? 'TODO BIEN' : fallos + ' FALLOS');
process.exit(fallos ? 1 : 0);
