// Estilos de casa (reglas):  node server/tests/viviendas_estilos.js
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_estilos_'));
const Viv = require('../viviendas');
const Terrain = require('../planet_terrain');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };

console.log('--- La lista de estilos ---');
const ids = Object.keys(Viv.ESTILOS);
const FAMILIAS = ['adobe', 'marmol', 'cristal', 'generica', 'basalto'];
comprueba('hay 32: la basica, la parcela vacia (obra) y seis por cada una de las cinco familias', ids.length === 32 && ids.includes('basica') && ids.includes('obra') && FAMILIAS.every((f) => ids.filter((e) => e === f || e.startsWith(f + '_')).length === 6), ids.length + ' estilos');
comprueba('cada uno dice su familia y el precio no baja de lo basico', ids.every((e) => Viv.ESTILOS[e].familia && (e === 'basica' || e === 'obra' || FAMILIAS.includes(Viv.ESTILOS[e].familia))) && ids.every((e) => Viv.precioDe(e) >= Viv.PRECIO));
comprueba('la basica es la de siempre y no cuesta extra', Viv.ESTILO_DEFECTO === 'basica' && Viv.ESTILOS.basica.extra === 0 && Viv.precioDe('basica') === Viv.PRECIO);
comprueba('cada estilo se paga sobre el precio base', ids.every((e) => Viv.precioDe(e) === Viv.PRECIO + Viv.ESTILOS[e].extra));
comprueba('un estilo desconocido cuesta lo basico (no se puede abusar)', Viv.precioDe('inventado') === Viv.PRECIO && Viv.precioDe(undefined) === Viv.PRECIO);
comprueba('validar: solo los conocidos', Viv.estiloValido('marmol') && !Viv.estiloValido('inventado') && !Viv.estiloValido('') && !Viv.estiloValido(null)
    && !Viv.estiloValido('__proto__') && !Viv.estiloValido('constructor') && !Viv.estiloValido('toString') && !Viv.estiloValido(5) && !Viv.estiloValido({}));
const lista = Viv.estilosParaCliente();
comprueba('al cliente le llegan nombre, descripcion y precios', lista.length === 32 && lista.every((e) => e.nombre && e.descripcion && Number.isInteger(e.precio) && Number.isInteger(e.cambio)));
comprueba('todos los modelos existen en el cliente', ids.filter((e) => e !== 'basica' && e !== 'obra').every((e) => fs.existsSync(path.join(__dirname, '..', '..', 'client', 'assets', 'casas', e + '.glb'))));

console.log('--- Comprar con estilo ---');
// Un planeta de verdad para que la parcela valga, con la misma prueba que viviendas.js.
const planeta = { id: 'planet_t', radius: 7000, terrainSeed: 3.7, seaLevel: 0.30, cities: [], deposits: [], houses: [] };
let dir = null;
for (let i = 0; i < 400 && !dir; i++) {
    const a = i * 0.618, b = Math.acos(1 - 2 * ((i * 0.37) % 1));
    const d = [Math.sin(b) * Math.cos(a), Math.cos(b), Math.sin(b) * Math.sin(a)];
    if (Viv.validaParcela(planeta, d[0], d[1], d[2], []).ok) dir = d;
}
comprueba('hay una parcela valida donde probar', !!dir);
const R = 7000 + 50;
const pie = () => ({ token: 't' + Math.random(), name: 'P', credits: 5000, systemId: 'Jita', footX: dir[0] * R, footY: dir[1] * R, footZ: dir[2] * R });
let n = pie();
let r = Viv.aplicaCompra(n, planeta, planeta.houses, 'Jita', 'marmol');
comprueba('comprar una casa de Marmol', r.ok && r.casa.estilo === 'marmol' && n.credits === 5000 - Viv.precioDe('marmol'), JSON.stringify(r.motivo));
n = pie();
r = Viv.aplicaCompra(n, planeta, [], 'Jita');
comprueba('sin decir estilo: la basica, al precio de siempre', r.ok && r.casa.estilo === 'basica' && n.credits === 5000 - Viv.PRECIO, r.motivo);
n = pie();
r = Viv.aplicaCompra(n, planeta, [], 'Jita', 'inventado');
comprueba('un estilo inventado se rechaza sin cobrar', !r.ok && r.motivo === 'estilo_desconocido' && n.credits === 5000);
n = pie(); n.credits = Viv.precioDe('basalto') - 1;
r = Viv.aplicaCompra(n, planeta, [], 'Jita', 'basalto');
comprueba('el estilo caro exige su precio, no el basico', !r.ok && r.motivo === 'sin_creditos');
n.credits = Viv.PRECIO;
r = Viv.aplicaCompra(n, planeta, [], 'Jita', 'basica');
comprueba('pero con lo justo se compra la basica', r.ok);
const casaCreada = r.casa;
comprueba('el cliente recibe el estilo en la casa (de todos, es publico)', Viv.paraCliente(casaCreada, 'otro').estilo === 'basica');

console.log('--- Cambiar de estilo ---');
n = { token: casaCreada.ownerToken, credits: 2000 };
r = Viv.cambiaEstilo(casaCreada, n, 'adobe');
comprueba('cambiar a Adobe cuesta su extra mas las obras', r.ok && r.coste === Viv.ESTILOS.adobe.extra + Viv.PRECIO_OBRAS && n.credits === 2000 - r.coste && casaCreada.estilo === 'adobe', JSON.stringify(r));
comprueba('mismo estilo: rechazado sin cobrar', (() => { const c0 = n.credits; const q = Viv.cambiaEstilo(casaCreada, n, 'adobe'); return !q.ok && q.motivo === 'ya_tiene_ese_estilo' && n.credits === c0; })());
comprueba('estilo inventado: rechazado', Viv.cambiaEstilo(casaCreada, n, 'zzz').motivo === 'estilo_desconocido');
comprueba('otro piloto no puede', Viv.cambiaEstilo(casaCreada, { token: 'otro', credits: 9999 }, 'marmol').motivo === 'no_es_tuya');
comprueba('sin sesion tampoco', Viv.cambiaEstilo(casaCreada, {}, 'marmol').motivo === 'no_es_tuya');
n.credits = 10;
comprueba('sin creditos no se cambia y no se toca la casa', (() => { const q = Viv.cambiaEstilo(casaCreada, n, 'marmol'); return !q.ok && q.motivo === 'sin_creditos' && casaCreada.estilo === 'adobe' && n.credits === 10; })());
n.credits = 500;
r = Viv.cambiaEstilo(casaCreada, n, 'basica');
comprueba('volver a la basica solo cuesta las obras', r.ok && r.coste === Viv.PRECIO_OBRAS);

console.log('--- Lo que viene del disco ---');
const ruta = path.join(process.env.NAVES_DATA, 'viviendas.json');
const base = { ownerToken: 'x', ownerName: 'X', systemId: 'Jita', planetId: 'p', nx: 0, ny: 1, nz: 0, platformRadius: 26, deckRadius: 7100, baseRadius: 7090, seed: 1, nivel: 1, objetos: [] };
fs.writeFileSync(ruta, JSON.stringify({ version: 1, casas: [
    Object.assign({ id: 'vieja' }, base),
    Object.assign({ id: 'marmol', estilo: 'marmol' }, base, { ownerToken: 'y' }),
    Object.assign({ id: 'rara', estilo: 'que_es_esto' }, base, { ownerToken: 'z' }),
    Object.assign({ id: 'proto', estilo: '__proto__' }, base, { ownerToken: 'w' }),
] }));
Viv.carga();
comprueba('una casa de antes de los estilos se carga como basica', Viv.deLJugador('x').estilo === 'basica');
comprueba('una con estilo conocido lo conserva', Viv.deLJugador('y').estilo === 'marmol');
comprueba('y una con estilo raro vuelve a la basica', Viv.deLJugador('z').estilo === 'basica' && Viv.deLJugador('w').estilo === 'basica');

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
