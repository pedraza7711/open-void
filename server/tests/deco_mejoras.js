/**
 * MUEBLES FABRICADOS Y SUS MEJORAS
 *
 *     node server/tests/deco_mejoras.js
 *
 * Lo que importa: que una pieza de tienda no dé nada, que la mejora salga
 * del MATERIAL y no del numero de piezas (diez lamparas pequeñas = dos
 * grandes con el mismo mineral), que tenga rendimientos decrecientes y
 * tope, que la calidad viaje sin perderse inventario -> casa -> inventario,
 * y que cada mejora llegue de verdad a su sitio.
 */

const path = require('path');
const os = require('os');
const fs = require('fs');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'deco-mejoras-'));
process.env.NAVES_TALLER_SERIE_S = '10';

const Lotes = require('../lotes.js');
const Deco = require('../decoracion.js');
const DecoTienda = require('../deco_tienda.js');
const DecoNave = require('../deco_nave.js');
const M = require('../deco_mejoras.js');
const Taller = require('../taller.js');
const Almacen = require('../almacen.js');
const Naves = require('../naves.js');
const Objetos = require('../objetos.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const LB = { pur: 900, dur: 900, con: 900, ene: 900, est: 900 };
fs.writeFileSync(path.join(process.env.NAVES_DATA, 'lotes.json'), JSON.stringify({ version: 1, lotes: {
    SCOR: { id: 'SCOR', clase: 'Scordite', nombre: 'Scor', attr: LB, muere: Date.now() + 1e9, reservas: 1e6, gastado: 0 },
    CRIS: { id: 'CRIS', clase: 'Cristal Abisal', nombre: 'Cris', attr: LB, muere: Date.now() + 1e9, reservas: 1e6, gastado: 0 },
} }));
Lotes.carga();

const nave = () => ({ name: 'Pedraza', token: 'tok', credits: 50000, modulos: {}, shield: 100, armor: 100,
    maxShield: 100, maxArmor: 100, cargoHold: {}, shipModel: 'scout' });
const casa = () => ({ id: 'casa1', objetos: [], almacen: { Scordite: 200, 'Cristal Abisal': 200 },
    lotes: { Scordite: { SCOR: 200 }, 'Cristal Abisal': { CRIS: 200 } } });
const catalogo = Deco.catalogoParaCliente();
const deCat = (cat) => catalogo.filter((e) => e.categoria === cat).sort((a, b) => M.material(a.id) - M.material(b.id));

console.log('\nMaterial y puntos');
{
    const mats = catalogo.map((e) => M.material(e.id));
    comprueba('el material va de 2 a 40', Math.min(...mats) >= 2 && Math.max(...mats) <= 40, Math.min(...mats) + '..' + Math.max(...mats));
    const luces = deCat('iluminacion');
    const chica = luces[0], grande = luces[luces.length - 1];
    comprueba('la lámpara pequeña pide menos que la grande', M.material(chica.id) < M.material(grande.id),
        chica.id + ' ' + M.material(chica.id) + ' / ' + grande.id + ' ' + M.material(grande.id));
    const pChica = M.puntosDe({ tipo: chica.id, cal: 0.8 }) / M.material(chica.id);
    const pGrande = M.puntosDe({ tipo: grande.id, cal: 0.8 }) / M.material(grande.id);
    comprueba('por unidad de mineral dan lo mismo', Math.abs(pChica - pGrande) < 1e-9, pChica + ' = ' + pGrande);
    comprueba('una pieza de tienda no da nada', M.puntosDe({ tipo: grande.id }) === 0);
    comprueba('cada categoría del catálogo tiene función', catalogo.every((e) => M.funcionDe(e.id)),
        catalogo.filter((e) => !M.funcionDe(e.id)).map((e) => e.categoria).join(','));
}

console.log('\nRendimientos decrecientes y tope');
{
    const tipo = deCat('almacenaje').pop().id;
    const con = (n) => M.calcula(Array.from({ length: n }, () => ({ tipo, cal: 1 })), 'casa').almacen.valor;
    const v1 = con(1), v2 = con(2), v5 = con(5), v40 = con(40);
    comprueba('la segunda pieza da menos que la primera', v2 - v1 < v1, v1 + ' → ' + v2);
    comprueba('nunca pasa del tope', v40 <= M.FUNCIONES.almacen.tope + 1e-9 && v40 > 0.14, 'con 40: ' + v40);
    comprueba('la quinta casi no suma', v5 - con(4) < v1 / 3, (v5 - con(4)).toFixed(3));
    const m = M.calcula([{ tipo, cal: 1 }, { tipo: deCat('dormitorio')[0].id, cal: 0.5 }], 'casa');
    comprueba('cada función cuenta lo suyo', m.almacen.piezas === 1 && m.descanso.piezas === 1);
    comprueba('lo de nave no cuenta en casa', M.calcula([{ tipo: deCat('nave_bodega')[0].id, cal: 1 }], 'casa').almacen.piezas === 0);
}

console.log('\nInventario de decoración con calidad');
{
    const s = nave();
    const t = deCat('iluminacion')[0].id;
    DecoTienda.compra(s, t, 1);
    DecoTienda.meteFabricada(s, t, 0.5);
    DecoTienda.meteFabricada(s, t, 0.9);
    comprueba('tres unidades, dos fabricadas', DecoTienda.cuantas(s, t) === 3 && DecoTienda.fabricadas(s, t).length === 2);
    const g = DecoTienda.consume(s, t);
    comprueba('al colocar se gasta la mejor fabricada', g && g.cal === 0.9);
    DecoTienda.consume(s, t);
    const g3 = DecoTienda.consume(s, t);
    comprueba('y al final la de tienda', g3 && g3.cal === 0 && DecoTienda.cuantas(s, t) === 0);
    comprueba('sin unidades no hay nada', DecoTienda.consume(s, t) === false);
    DecoTienda.devuelve(s, t, 0.9);
    comprueba('quitarla la devuelve con su calidad', DecoTienda.fabricadas(s, t)[0] === 0.9);
    const limpio = DecoTienda.limpiaFab({ [t]: [0.9, 0.4], noexiste: [0.5] }, { [t]: 1 });
    comprueba('del disco: cuadra con las unidades y quita lo raro', JSON.stringify(limpio) === JSON.stringify({ [t]: [0.9] }));
    // En la casa y en la nave, la pieza lleva su calidad.
    const c = casa();
    const r = Deco.coloca(c, t, 0, 0, 0, 0.9);
    comprueba('colocada en casa lleva cal', r.ok && r.obj.cal === 0.9, r.motivo || '');
    const ln = DecoNave.limpia([{ id: 'n1', tipo: deCat('nave_luces')[0].id, x: 1, y: 0.1, z: 0, giro: 0, cal: 0.7 }]);
    comprueba('la nave guarda la cal al limpiar', ln[0].cal === 0.7 && DecoNave.publica(ln[0]).cal === 0.7);
}

console.log('\nFabricar un mueble');
{
    const s = nave(), c = casa();
    Taller.asegura(s);
    comprueba('se empieza sabiendo el de iluminación', s.taller.planos.includes('deco_iluminacion'));
    comprueba('hay 21 planos de muebles', Taller.PLANOS_MUEBLES.length === 21);
    comprueba('sin modelo no se empieza', Taller.empieza(s, c, 'deco_iluminacion', []).motivo === 'elige_modelo');
    comprueba('con un modelo de otra familia tampoco',
        Taller.empieza(s, c, 'deco_iluminacion', [], deCat('almacenaje')[0].id).motivo === 'modelo_no_es_de_ese_plano');
    const luces = deCat('iluminacion');
    const grande = luces[luces.length - 1].id;
    const antes = c.almacen.Scordite + c.almacen['Cristal Abisal'];
    let r = Taller.empieza(s, c, 'deco_iluminacion', [], grande);
    const gastado = antes - c.almacen.Scordite - c.almacen['Cristal Abisal'];
    comprueba('pide el material de su tamaño', r.ok && Math.abs(gastado - M.material(grande)) <= 1, gastado + ' de ' + M.material(grande));
    const fin = Taller.termina(s, true, '');
    comprueba('sale un mueble con calidad', fin.ok && fin.item.tipo === 'deco' && fin.item.modelo === grande && fin.item.calidad > 0.8,
        JSON.stringify(fin.item));
    comprueba('no ocupa sitio en el taller', s.taller.inv.length === 0);
    comprueba('el fijado recuerda el modelo', fin.fijado && fin.fijado.modelo === grande);
    const chica = luces[0].id;
    const antes2 = c.almacen.Scordite + c.almacen['Cristal Abisal'];
    Taller.empieza(s, c, 'deco_iluminacion', [], chica);
    comprueba('la pequeña gasta menos', antes2 - c.almacen.Scordite - c.almacen['Cristal Abisal'] < gastado);
    Taller.abandona(s);
    const se = Taller.serie(s, c, fin.fijado.id, 2, [], 1000);
    comprueba('en serie', se.ok && se.hechos === 2);
    const hechos = Taller.avanza(s, 1000 + 25000);
    comprueba('la serie da muebles del mismo modelo', hechos.length === 2 && hechos.every((h) => h.tipo === 'deco' && h.modelo === grande));
    const pc = Taller.planoParaCliente(Taller.plano('deco_iluminacion'), true);
    comprueba('el cliente ve los modelos con su material', pc.modelos.length === luces.length && pc.modelos.every((m) => m.material > 0));
}

console.log('\nCada mejora en su sitio');
{
    // Casa con rincón de taller y buena luz.
    const s = nave(), c = casa();
    const puntosAntes = Taller.puntosDe(Taller.asegura(s));
    for (const e of deCat('taller').slice(-3)) c.objetos.push({ id: 'x' + e.id, tipo: e.id, x: 0, z: 0, giro: 0, cal: 1 });
    for (const e of deCat('iluminacion').slice(-3)) c.objetos.push({ id: 'y' + e.id, tipo: e.id, x: 0, z: 0, giro: 0, cal: 1 });
    const bon = M.deCasa(c);
    let r = Taller.empieza(s, c, 'comp_filtro', []);
    comprueba('el rincón de taller da puntos de experimentación', r.ok && r.proto.puntos === puntosAntes + bon.experimentacion.valor
        && bon.experimentacion.valor >= 1, puntosAntes + ' + ' + bon.experimentacion.valor);
    const sin = Object.assign({}, r.proto, { bonoExito: 0 });
    comprueba('la buena luz sube el acierto', Taller.probabilidades(r.proto, 'pur').exito > Taller.probabilidades(sin, 'pur').exito,
        Taller.probabilidades(sin, 'pur').exito + ' → ' + Taller.probabilidades(r.proto, 'pur').exito);
    Taller.abandona(s);
    // Almacenaje.
    const c2 = casa();
    comprueba('sin muebles, el almacén de siempre', Almacen.capacidad(c2) === Almacen.CAPACIDAD);
    for (const e of deCat('almacenaje').slice(-4)) c2.objetos.push({ id: 'a' + e.id, tipo: e.id, x: 0, z: 0, giro: 0, cal: 1 });
    comprueba('con armarios fabricados, más almacén', Almacen.capacidad(c2) > Almacen.CAPACIDAD, String(Almacen.capacidad(c2)));
    // Descanso: la serie va mas deprisa.
    const s3 = nave(), c3 = casa();
    Taller.empieza(s3, c3, 'comp_filtro', []);
    const f3 = Taller.termina(s3, true, '').fijado;
    Taller.serie(s3, c3, f3.id, 1, [], 0);
    const lento = s3.taller.cola[0].fin;
    s3.taller.cola = [];
    for (const e of deCat('dormitorio').slice(-4)) c3.objetos.push({ id: 'd' + e.id, tipo: e.id, x: 0, z: 0, giro: 0, cal: 1 });
    Taller.serie(s3, c3, f3.id, 1, [], 0);
    comprueba('el descanso acelera la serie', s3.taller.cola[0].fin < lento, lento + ' → ' + s3.taller.cola[0].fin);
    // Nave: bodega.
    const sn = nave();
    Naves.aplica(sn);
    const cap = sn.cargoCapacity;
    sn.decoNave = deCat('nave_bodega').slice(-4).map((e, i) => ({ id: 'n' + i, tipo: e.id, x: 0, y: 0, z: 0, giro: 0, cal: 1 }));
    Naves.aplica(sn);
    comprueba('los muebles de bodega amplían la bodega', sn.cargoCapacity > cap && sn.cargoCapacity <= Math.round(cap * 1.1), cap + ' → ' + sn.cargoCapacity);
    Naves.aplica(sn);
    comprueba('y aplicarlo dos veces no lo acumula', sn.cargoCapacity <= Math.round(cap * 1.1));
    sn.decoNave = sn.decoNave.map((o) => Object.assign({}, o, { cal: undefined }));
    Naves.aplica(sn);
    comprueba('los de tienda no amplían nada', sn.cargoCapacity === cap);
    // Nave: cocina, el desgaste mas lento.
    const sd = nave();
    Taller.asegura(sd).inv.push({ id: 'P1', tipo: 'pieza', modulo: 'motor', montada: true, aguante: 1000, aguanteMax: 1000 });
    Taller.desgasta(sd, { motor: 100 });
    const sinCocina = 1000 - sd.taller.inv[0].aguante;
    sd.taller.inv[0].aguante = 1000;
    sd.decoNave = deCat('nave_cocina').slice(-4).map((e, i) => ({ id: 'k' + i, tipo: e.id, x: 0, y: 0, z: 0, giro: 0, cal: 1 }));
    Taller.desgasta(sd, { motor: 100 });
    comprueba('la cocina de a bordo gasta menos las piezas', 1000 - sd.taller.inv[0].aguante < sinCocina,
        sinCocina + ' → ' + (1000 - sd.taller.inv[0].aguante));
    // Humor y puente.
    const sh = nave();
    sh.decoNave = deCat('nave_plantas').map((e, i) => ({ id: 'h' + i, tipo: e.id, x: 0, y: 0, z: 0, giro: 0, cal: 1 }));
    comprueba('las plantas ponen de buen humor a la IA', M.bono(sh, 'humor') > 0, String(M.bono(sh, 'humor')));
    comprueba('y la IA tiene frases para eso', !!require('../ia_nave/frases.js').MOMENTOS.buen_humor);
    comprueba('el texto para el cliente', M.paraCliente(sh, null).nave.find((f) => f.id === 'humor').texto !== 'como siempre');
}

console.log('\nDe dónde salen los planos');
{
    const planos = Object.entries(Objetos.CATALOGO).filter(([id]) => id.startsWith('plano_deco_'));
    comprueba('un objeto por plano de muebles', planos.length === Taller.PLANOS_MUEBLES.length);
    comprueba('y todos se aprenden', planos.every(([, o]) => Taller.plano(o.plano) && Taller.plano(o.plano).capa === 'deco'));
    const de = (tabla) => Objetos.TABLAS_BOTIN[tabla].filter((e) => e[0].startsWith('plano_deco_')).map((e) => Taller.plano(Objetos.CATALOGO[e[0]].plano).ambito);
    comprueba('en las estaciones, muebles de casa', de('rara_estacion').length === 13 && de('rara_estacion').every((a) => a === 'casa'));
    comprueba('en las bases, muebles de nave', de('rara_base').length === 8 && de('rara_base').every((a) => a === 'nave'));
    comprueba('en los pecios, de todo', de('rara_pecio').length === 21);
    comprueba('la tabla común no da planos', Objetos.TABLAS_BOTIN.comun.every((e) => !e[0].startsWith('plano_')));
    comprueba('cada sitio usa su tabla', Objetos.tablaDe('rara', 'base') === 'rara_base' && Objetos.tablaDe('comun', 'base') === 'comun');
    comprueba('el gremio también puede regalarlos', Taller.PLANOS_PREMIO.some((id) => id.startsWith('deco_')));
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
