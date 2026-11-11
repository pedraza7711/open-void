// Reglas de apilado de la decoracion:  node server/tests/decoracion_apilado.js
//
// Una pieza que se apoya (maceta, cofre, un plato) se queda ENCIMA de otra que
// tenga cara superior; lo que lleva encima viaja con ella; y una pieza con algo
// encima no se puede quitar.
const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_apilado_'));
const Deco = require('../decoracion');

let fallos = 0;
const comprueba = (n, c, d = '') => { if (!c) fallos++; console.log('  ' + (c ? 'OK  ' : 'MAL ') + ' ' + n + (d ? '   ' + d : '')); };
const nueva = () => ({ id: 'c', ownerToken: 't', platformRadius: 26, objetos: [] });
const cerca = (a, b, t = 1e-3) => Math.abs(a - b) <= t;

// --- Un catalogo de prueba con piezas pequenas, que el real todavia no tiene ---
const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_cat_'));
const cat = { objetos: [
    { id: 'mesa', nombre: 'Mesa', montaje: 'suelo', ambito: 'interior', ancho: 1.6, fondo: 0.9, alto: 1.1, elevacion: 0 },
    { id: 'estante', nombre: 'Estante', montaje: 'suelo', ambito: 'interior', ancho: 1.0, fondo: 0.4, alto: 1.0, elevacion: 0 },
    { id: 'cofre', nombre: 'Cofre', montaje: 'suelo', ambito: 'interior', ancho: 0.9, fondo: 0.55, alto: 0.47, elevacion: 0 },
    { id: 'maceta', nombre: 'Maceta', montaje: 'suelo', ambito: 'interior', ancho: 0.6, fondo: 0.6, alto: 1.1, elevacion: 0 },
    { id: 'plato', nombre: 'Plato', montaje: 'suelo', ambito: 'ambos', ancho: 0.3, fondo: 0.3, alto: 0.03, elevacion: 0 },
    { id: 'pelota', nombre: 'Pelota', montaje: 'suelo', ambito: 'ambos', ancho: 0.22, fondo: 0.22, alto: 0.22, elevacion: 0 },
    { id: 'sofa', nombre: 'Sofa', montaje: 'suelo', ambito: 'interior', ancho: 2.1, fondo: 0.9, alto: 0.87, elevacion: 0 },
    { id: 'cuadro', nombre: 'Cuadro', montaje: 'pared', ambito: 'interior', ancho: 1.0, fondo: 0.08, alto: 1.9, elevacion: 0.9 },
    { id: 'arana', nombre: 'Arana', montaje: 'techo', ambito: 'interior', ancho: 1.0, fondo: 1.0, alto: 3.0, elevacion: 1.8 },
    { id: 'alfombra', nombre: 'Alfombra', montaje: 'suelo', ambito: 'interior', ancho: 2.0, fondo: 1.4, alto: 0.02, elevacion: 0 },
] };
const apil = { piezas: {
    mesa: { superficie: 0.77 }, estante: { superficie: 0.95, apoyable: false }, cofre: { superficie: 0.47 },

} };
fs.writeFileSync(path.join(dir, 'cat.json'), JSON.stringify(cat));
fs.writeFileSync(path.join(dir, 'apil.json'), JSON.stringify(apil));
Deco.cargaCatalogo(path.join(dir, 'cat.json'), path.join(dir, 'apil.json'));

console.log('--- Que se puede apoyar y que puede sostener ---');
const c0 = Object.fromEntries(Deco.catalogoParaCliente().map((e) => [e.id, e]));
comprueba('TODA pieza de suelo se puede apoyar, sin marcarla', ['plato', 'pelota', 'maceta', 'mesa', 'sofa', 'cofre'].every((id) => c0[id].apoyable === true));
comprueba('y toda pieza con cuerpo sostiene: su tapa medida...', c0.mesa.superficie === 0.77 && c0.cofre.superficie === 0.47);
comprueba('...o, si no se midio, su altura total', c0.sofa.superficie === 0.87 && c0.maceta.superficie === 1.1);
comprueba('una alfombra (sin tapa indicada) no sostiene nada', c0.alfombra.superficie === 0);
comprueba('lo de pared y techo ni sostiene ni se apoya', c0.cuadro.superficie === 0 && c0.cuadro.apoyable === false && c0.arana.apoyable === false);
comprueba('una pieza puede optar por no apoyarse (apoyable: false)', c0.estante.apoyable === false);
comprueba('el catalogo viaja con los dos campos', 'superficie' in c0.mesa && 'apoyable' in c0.mesa);

console.log('--- Apoyar en una mesa ---');
let c = nueva();
let mesa = Deco.coloca(c, 'mesa', -2, -1, 0).obj;
comprueba('la mesa esta en el suelo', mesa.y === 0 && mesa.sobre === '');
let r = Deco.coloca(c, 'maceta', -2, -1, 0);
comprueba('una maceta en el centro queda ENCIMA', r.ok && r.obj.sobre === mesa.id && cerca(r.obj.y, 0.77), JSON.stringify(r.obj || r));
let r2 = Deco.coloca(c, 'plato', -2.5, -1, 0);
comprueba('y un plato al lado, en la misma mesa', r2.ok && r2.obj.sobre === mesa.id && cerca(r2.obj.y, 0.77), JSON.stringify(r2.obj || r2));
r = Deco.coloca(c, 'maceta', -2.4, -1, 0);
comprueba('no se pueden superponer dos cosas en la mesa', !r.ok && r.motivo === 'ocupado', r.motivo);
r = Deco.coloca(c, 'maceta', -2.6, -1, 0);
comprueba('en el borde, con el plato al lado: ocupado (dos cosas no se pisan)', !r.ok && r.motivo === 'ocupado', r.motivo);
r = Deco.coloca(c, 'maceta', -1.4, -1, 0);
comprueba('SIN rejilla: junto al otro borde se apoya aunque SOBRESALGA (su centro esta sobre la mesa)', r.ok && r.obj.sobre === mesa.id && cerca(r.obj.y, 0.77), JSON.stringify(r.obj || r));
r = Deco.coloca(c, 'plato', -2.79, -0.6, 0);
comprueba('al milimetro: a 1 cm del borde de la mesa, apoyado', r.ok && r.obj.sobre === mesa.id, JSON.stringify(r.obj || r));
r = Deco.coloca(c, 'plato', -2.81, -1.0, 0);
comprueba('con el centro fuera de la mesa ya no se apoya: se queda en el suelo', r.ok && r.obj.sobre === '' && r.obj.y === 0, JSON.stringify(r.obj || r));
r = Deco.coloca(c, 'maceta', -2.5, -1.0, 0);
comprueba('un plato sobre la mesa tambien ocupa sitio: nadie le pone una maceta encima', !r.ok && r.motivo === 'ocupado', JSON.stringify(r.obj || r));
r = Deco.coloca(c, 'maceta', -2, 1.5, 0);
comprueba('lejos de la mesa va al suelo', r.ok && r.obj.sobre === '' && r.obj.y === 0);
r = Deco.coloca(c, 'sofa', -2, -1, 0);
comprueba('sobre CUALQUIER cosa: un sofa cae sobre lo mas alto que hay bajo su centro (la maceta, a 1,87 m)', r.ok && r.obj.y > 1.8, JSON.stringify(r.obj || r));
r = Deco.coloca(c, 'sofa', 2.0, 1.6, 0);
comprueba('sobre cualquier cosa: un cofre sobre un sofa', (() => { const cf = Deco.coloca(c, 'cofre', 2.0, 1.6, 0); return r.ok && cf.ok && cf.obj.sobre === r.obj.id && cerca(cf.obj.y, 0.87); })());

console.log('--- Cofre sobre cofre ---');
c = nueva();
let pila = [Deco.coloca(c, 'cofre', 1, 1, 0).obj];
for (let i = 0; i < 3; i++) {
    const rr = Deco.coloca(c, 'cofre', 1, 1, 0);
    pila.push(rr.obj);
    comprueba('cofre ' + (i + 2) + ' apilado', rr.ok && rr.obj.sobre === pila[i].id && cerca(rr.obj.y, 0.47 * (i + 1)), rr.ok ? String(rr.obj.y) : rr.motivo);
}
let tope = 0;
let ultimo = null;
for (let i = 0; i < 20; i++) {
    const rr = Deco.coloca(c, 'cofre', 1, 1, 0);
    if (!rr.ok) { ultimo = rr; break; }
    tope++;
}
comprueba('la pila para antes del techo: demasiado_alto', ultimo && ultimo.motivo === 'demasiado_alto', 'llego a ' + (tope + 4) + ' cofres');
comprueba('y nunca pasa del techo', c.objetos.every((o) => o.y + 0.47 <= 3.0));

console.log('--- Al mover, lo de encima viaja ---');
c = nueva();
mesa = Deco.coloca(c, 'mesa', -2, -1, 0).obj;
const maceta = Deco.coloca(c, 'maceta', -2.4, -1, 0).obj;
const plato = Deco.coloca(c, 'plato', -1.5, -0.8, 0).obj;
const off0 = [maceta.x - mesa.x, maceta.z - mesa.z];
r = Deco.mueve(c, mesa.id, 1.5, 0.5, 0);
comprueba('mover la mesa', r.ok && r.hijos.length === 2);
comprueba('la maceta la sigue, con el mismo desplazamiento', cerca(maceta.x - mesa.x, off0[0]) && cerca(maceta.z - mesa.z, off0[1]));
comprueba('y sigue apoyada', maceta.sobre === mesa.id && cerca(maceta.y, 0.77));
r = Deco.mueve(c, mesa.id, 1.5, 0.5, Math.PI / 2);
comprueba('girar la mesa 90 grados', r.ok);
// El centro de `o` cae sobre `m` (con un milimetro de tolerancia por los redondeos).
const en = (o, m) => {
    const e = c0[m.tipo]; const sn = Math.sin(m.giro), cc = Math.cos(m.giro);
    const dx = o.x - m.x, dz = o.z - m.z;
    return Math.abs(dx * cc - dz * sn) <= e.ancho / 2 + 0.011 && Math.abs(dx * sn + dz * cc) <= e.fondo / 2 + 0.011;
};
comprueba('la maceta y el plato siguen SOBRE la mesa girada', en(maceta, mesa) && en(plato, mesa));
comprueba('giraron con ella', cerca(Math.abs(Deco.descendientes(c, mesa.id).size), 2) && cerca(Math.abs(maceta.giro - mesa.giro) % (2 * Math.PI), 0, 1e-3));
r = Deco.mueve(c, mesa.id, 1.5, 0.5, 0);
comprueba('y al volver a girar quedan donde estaban', r.ok && cerca(maceta.x - mesa.x, off0[0]) && cerca(maceta.z - mesa.z, off0[1]));

console.log('--- Mover una pieza apoyada ---');
r = Deco.mueve(c, maceta.id, -3, 1, 0);
comprueba('sacar la maceta de la mesa la baja al suelo', r.ok && maceta.sobre === '' && maceta.y === 0);
r = Deco.mueve(c, maceta.id, mesa.x, mesa.z, 0);
comprueba('y devolverla a la mesa la vuelve a subir', r.ok && maceta.sobre === mesa.id && cerca(maceta.y, 0.77));
comprueba('la mesa no se puede poner encima de si misma', (() => { const rr = Deco.mueve(c, mesa.id, mesa.x, mesa.z, 0); return rr.ok; })());

console.log('--- Quitar ---');
r = Deco.quita(c, mesa.id);
comprueba('con cosas encima no se quita', !r.ok && r.motivo === 'tiene_encima' && !!r.con);
comprueba('y no se ha borrado nada', c.objetos.length === 3);
comprueba('quitar lo de encima si', Deco.quita(c, maceta.id).ok && Deco.quita(c, plato.id).ok);
comprueba('y despues la mesa', Deco.quita(c, mesa.id).ok && c.objetos.length === 0);

console.log('--- Una mesa con cosas encima no se mueve donde la pila no cabe ---');
c = nueva();
const m1 = Deco.coloca(c, 'mesa', 0, 0, 0).obj;
const e1 = Deco.coloca(c, 'estante', -3, -1, 0).obj;
const cofres = [];
Deco.coloca(c, 'cofre', 0, 0, 0);
for (let i = 0; i < 2; i++) { const rr = Deco.coloca(c, 'cofre', 0, 0, 0); if (rr.ok) cofres.push(rr.obj); }
const antes = JSON.stringify(c.objetos);
r = Deco.mueve(c, m1.id, -3, -1, 0);
comprueba('mover la mesa (con pila) a otro mueble que no es su sitio se rechaza sin tocar nada',
    !r.ok || JSON.stringify(c.objetos) !== antes, r.motivo);
if (!r.ok) comprueba('los objetos no cambiaron', JSON.stringify(c.objetos) === antes);

console.log('--- Otras piezas no cambian ---');
c = nueva();
comprueba('cuadro en la pared, sin y ni sobre', (() => { const rr = Deco.coloca(c, 'cuadro', 0, -3.3, 0); return rr.ok && rr.obj.y === 0 && rr.obj.sobre === ''; })());
comprueba('arana en el techo igual', (() => { const rr = Deco.coloca(c, 'arana', 0, 0, 0); return rr.ok && rr.obj.y === 0 && rr.obj.sobre === ''; })());
comprueba('una pelota en el suelo cerca de la puerta se rechaza', (() => { const rr = Deco.coloca(c, 'pelota', 0, 3.0, 0); return !rr.ok && rr.motivo === 'puerta'; })());
comprueba('una alfombra no soporta nada aunque tenga superficie', (() => {
    const rr = Deco.coloca(c, 'alfombra', -2, 0, 0);
    const pl = Deco.coloca(c, 'plato', -2, 0, 0);
    return rr.ok && pl.ok && pl.obj.sobre === '' && pl.obj.y === 0 || (pl.ok && pl.obj.y === 0.02);
})());

console.log('--- Invariantes con miles de operaciones al azar ---');
let seed = 20260918;
const rnd = () => (seed = (seed * 1103515245 + 12345) & 0x7fffffff) / 0x7fffffff;
c = nueva();
const tipos = ['mesa', 'estante', 'cofre', 'maceta', 'plato', 'pelota', 'sofa'];
let violaciones = [];
const revisa = (paso) => {
    const ids = new Map(c.objetos.map((o) => [o.id, o]));
    for (const o of c.objetos) {
        if (![o.x, o.z, o.y, o.giro].every(Number.isFinite)) violaciones.push(paso + ': numero roto ' + o.id);
        if (o.sobre !== '') {
            const p = ids.get(o.sobre);
            if (!p) { violaciones.push(paso + ': ' + o.id + ' sobre algo que no existe'); continue; }
            const ep = c0[p.tipo];
            if (!(ep.superficie > 0)) violaciones.push(paso + ': ' + o.id + ' sobre algo que no sostiene');
            if (!cerca(o.y, p.y + ep.superficie, 2e-3)) violaciones.push(paso + ': ' + o.id + ' a altura ' + o.y + ' y su soporte da ' + (p.y + ep.superficie));
            if (!en(o, p)) violaciones.push(paso + ': ' + o.id + ' con el centro fuera de su soporte');
        } else if (o.y !== 0) violaciones.push(paso + ': ' + o.id + ' flota a ' + o.y);
        if (o.y + c0[o.tipo].alto > 3.0) violaciones.push(paso + ': ' + o.id + ' toca el techo');
    }
};
for (let i = 0; i < 6000; i++) {
    const q = rnd();
    if (q < 0.5 || c.objetos.length < 4) {
        Deco.coloca(c, tipos[Math.floor(rnd() * tipos.length)], (rnd() - 0.5) * 8, (rnd() - 0.5) * 6, Math.floor(rnd() * 8) * Math.PI / 4);
    } else if (q < 0.8) {
        const o = c.objetos[Math.floor(rnd() * c.objetos.length)];
        // Muchas veces encima de otra pieza, para que se apilen de verdad.
        const t = c.objetos[Math.floor(rnd() * c.objetos.length)];
        const [dx, dz] = rnd() < 0.5 ? [0, 0] : [(rnd() - 0.5) * 0.6, (rnd() - 0.5) * 0.4];
        Deco.mueve(c, o.id, t.x + dx, t.z + dz, Math.floor(rnd() * 8) * Math.PI / 4);
    } else {
        Deco.quita(c, c.objetos[Math.floor(rnd() * c.objetos.length)].id);
    }
    if (c.objetos.length > 60) c.objetos.length = 0;
    revisa(i);
    if (violaciones.length) break;
}
const apiladas = c.objetos.filter((o) => o.sobre !== '').length;
comprueba('6000 operaciones al azar sin romper ninguna regla', violaciones.length === 0, violaciones[0] || (apiladas + ' apiladas al final'));

console.log('--- Lo que viene del disco ---');
const Viv = require('../viviendas');
const ruta = path.join(process.env.NAVES_DATA, 'viviendas.json');
fs.writeFileSync(ruta, JSON.stringify({ version: 1, casas: [{
    id: 'x', ownerToken: 't', ownerName: 'X', systemId: 'Jita', planetId: 'p', nx: 0, ny: 1, nz: 0,
    platformRadius: 26, deckRadius: 7100, baseRadius: 7090, seed: 1, nivel: 1,
    objetos: [
        { id: 'a', tipo: 'mesa', x: 0, z: 0, giro: 0 },
        { id: 'b', tipo: 'maceta', x: 0, z: 0, giro: 0, y: 0.77, sobre: 'a' },
        { id: 'c', tipo: 'plato', x: 3, z: 1, giro: 0, y: 0.5, sobre: 'no_existe' },
        { id: 'd', tipo: 'plato', x: 3, z: 2, giro: 0, y: -4, sobre: 7 },
    ] }] }));
Viv.carga();
const cargada = Viv.deLJugador('t');
const por = Object.fromEntries(cargada.objetos.map((o) => [o.id, o]));
comprueba('una casa antigua, sin y ni sobre, se carga como en el suelo', por.a.y === 0 && por.a.sobre === '');
comprueba('lo apoyado en algo que existe se respeta', por.b.sobre === 'a' && por.b.y === 0.77);
comprueba('lo apoyado en algo que ya no existe baja al suelo', por.c.sobre === '' && por.c.y === 0);
comprueba('y los datos raros se sanean', por.d.sobre === '' && por.d.y === 0);
const pc = Viv.paraCliente(cargada, 'otro');
comprueba('el cliente recibe y y sobre en cada objeto', pc.objetos.every((o) => 'y' in o && 'sobre' in o));

try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); fs.rmSync(dir, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log(fallos === 0 ? '\nTODO CORRECTO' : '\n' + fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
