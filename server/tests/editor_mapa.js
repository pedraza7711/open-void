'use strict';

// El editor de mapa (editor_mapa.js), sin servidor:
//
//     node server/tests/editor_mapa.js
//
// Crear, editar y borrar objetos con todo validado; las piezas fijas; la biblioteca de diseños;
// deshacer y rehacer por autor sin pisar lo de otro; los puntos de guardado (crear, restaurar, y
// deshacer la restauracion); y que todo sobrevive a volver a cargar la carpeta.

const fs = require('fs');
const os = require('os');
const path = require('path');
const { Editor } = require('../editor_mapa.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

const DIR = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_editor_'));
let E = new Editor(DIR);
const HANGAR = { tipo: 'hangar', ref: 'planet_jita_1_city_0' };
const caja = (x) => ({ fuente: { tipo: 'deco', ref: 'caja' }, marco: HANGAR, pos: [x, 0.9, 2] });

// --- Validacion ---
let r = E.opera('Ana', { op: 'crea', obj: caja(1) });
comprueba('crea un objeto', r.ok && E.estado.objetos[r.id], r.motivo);
const id1 = r.id;
const o1 = E.estado.objetos[id1];
comprueba('  con giro, escala y solido por defecto', o1.rot.join() === '0,0,0,1' && o1.escala.join() === '1,1,1' && o1.solido === true);
comprueba('no en una estacion abandonada', !E.opera('Ana', { op: 'crea', obj: Object.assign(caja(1), { marco: { tipo: 'estacion', ref: 'ev_1' } }) }).ok);
comprueba('ni con escala absurda', !E.opera('Ana', { op: 'crea', obj: Object.assign(caja(1), { escala: [0, 1, 1] }) }).ok
    && !E.opera('Ana', { op: 'crea', obj: Object.assign(caja(1), { escala: [100, 1, 1] }) }).ok);
comprueba('ni un modelo fuera de assets', !E.opera('Ana', { op: 'crea', obj: { fuente: { tipo: 'modelo', ref: 'res://../server.js' }, marco: HANGAR, pos: [0, 0, 0] } }).ok);
comprueba('ni un diseño que no existe', !E.opera('Ana', { op: 'crea', obj: { fuente: { tipo: 'diseno', ref: 'dzz' }, marco: HANGAR, pos: [0, 0, 0] } }).ok);
r = E.opera('Ana', { op: 'crea', obj: { fuente: { tipo: 'luz', ref: '' }, marco: HANGAR, pos: [0, 3, 0], props: { energia: 999, color: [2, 0.5, 0] } } });
const luz = E.estado.objetos[r.id];
comprueba('una luz: sin solido y con sus props acotadas', r.ok && !luz.solido && luz.props.energia === 50 && luz.props.color[0] === 1);
r = E.opera('Ana', { op: 'crea', obj: { fuente: { tipo: 'texto', ref: '' }, marco: HANGAR, pos: [0, 3, 0], props: { texto: 'x'.repeat(500) } } });
comprueba('un texto demasiado largo se queda en el de por defecto', r.ok && E.estado.objetos[r.id].props.texto === 'Texto');

// --- Editar, colores por pieza ---
r = E.opera('Ana', { op: 'edita', id: id1, cambios: { escala: [2, 1, 3], rot: [0, 0, 2, 0], colores: { 'Cuerpo#0': { color: [1, 0, 0], emite: 3 } }, solido: false } });
const o1b = E.estado.objetos[id1];
comprueba('edita: estira, gira (cuaternion normalizado), colorea una pieza y la hace decorativa',
    r.ok && o1b.escala.join() === '2,1,3' && o1b.rot[2] === 1 && o1b.colores['Cuerpo#0'].emite === 3 && o1b.solido === false);
comprueba('  sin poder cambiar lo que es', E.opera('Ana', { op: 'edita', id: id1, cambios: { fuente: { tipo: 'luz' } } }).ok
    && E.estado.objetos[id1].fuente.tipo === 'deco');

// --- Piezas fijas ---
r = E.opera('Ana', { op: 'fija', clave: 'hangar:planet_jita_1_city_0/Consola_06', valor: { oculto: true } });
comprueba('oculta una pieza fija del juego', r.ok && E.estado.fijas['hangar:planet_jita_1_city_0/Consola_06'].oculto === true);
comprueba('  con una clave que tenga sentido', !E.opera('Ana', { op: 'fija', clave: 'Consola_06', valor: { oculto: true } }).ok);
const m = E.marco('hangar', 'planet_jita_1_city_0');
comprueba('lo de un marco: sus objetos y sus piezas fijas', m.objetos.length === 3 && Object.keys(m.fijas).length === 1);
comprueba('  y nada de otro marco', E.marco('hangar', 'otra').objetos.length === 0);

// --- Diseños ---
r = E.opera('Ana', { op: 'diseno_guarda', diseno: { nombre: 'Farol', formas: [
    { prim: 'cilindro', pos: [0, 1, 0], escala: [0.1, 2, 0.1], color: [0.2, 0.2, 0.2] },
    { prim: 'esfera', pos: [0, 2.1, 0], escala: [0.4, 0.4, 0.4], color: [1, 0.9, 0.5], emite: 4 }] } });
const dis = r.id;
comprueba('guarda un diseño hecho con formas', r.ok && E.disenos()[dis].formas.length === 2);
comprueba('  no con una forma rara', !E.opera('Ana', { op: 'diseno_guarda', diseno: { nombre: 'x', formas: [{ prim: 'tetera', pos: [0, 0, 0] }] } }).ok);
r = E.opera('Ana', { op: 'crea', obj: { fuente: { tipo: 'diseno', ref: dis }, marco: HANGAR, pos: [3, 0.9, 3] } });
comprueba('y se coloca como cualquier objeto', r.ok);
const idFarol = r.id;
comprueba('no se borra un diseño en uso', E.opera('Ana', { op: 'diseno_borra', id: dis }).motivo === 'diseno_en_uso');

// --- Deshacer y rehacer ---
r = E.opera('Ana', { op: 'borra', id: idFarol });
comprueba('borra', r.ok && !E.estado.objetos[idFarol]);
r = E.deshace('Ana');
comprueba('deshacer lo devuelve', r.ok && E.estado.objetos[idFarol]);
r = E.rehace('Ana');
comprueba('rehacer lo vuelve a borrar', r.ok && !E.estado.objetos[idFarol]);
E.deshace('Ana');
r = E.opera('Beto', { op: 'edita', id: idFarol, cambios: { pos: [5, 0.9, 5] } });
comprueba('otro admin lo mueve', r.ok);
r = E.rehace('Ana');
comprueba('  y rehacer no pisa lo que hizo el otro', !r.ok && r.motivo === 'modificado_por_otro' && E.estado.objetos[idFarol].pos[0] === 5);
comprueba('Beto deshace lo suyo sin tocar lo de Ana', E.deshace('Beto').ok && E.estado.objetos[idFarol].pos[0] === 3);
comprueba('sin nada que deshacer, lo dice', E.deshace('Nadie').motivo === 'nada_que_deshacer');

// --- Lotes y copias de piezas fijas ---
{
    const a = E.opera('Luis', { op: 'crea', obj: caja(20) }).id;
    const b = E.opera('Luis', { op: 'crea', obj: caja(21) }).id;
    const clave = 'ciudad:planet_jita_1_city_0/Edificios_0#3';
    r = E.opera('Luis', { op: 'lote', ops: [
        { op: 'edita', id: a, cambios: { pos: [30, 0.9, 2] } },
        { op: 'edita', id: b, cambios: { pos: [31, 0.9, 2] } },
        { op: 'fija', clave, valor: { pos: [5, 0, 5] } },
        { op: 'crea', obj: { fuente: { tipo: 'copia', ref: clave }, marco: { tipo: 'ciudad', ref: 'planet_jita_1_city_0' }, pos: [6, 0, 6] } },
    ] });
    comprueba('un lote aplica todo junto', r.ok && E.estado.objetos[a].pos[0] === 30 && E.estado.objetos[b].pos[0] === 31
        && E.estado.fijas[clave] && r.ids.length === 4 && E.estado.objetos[r.ids[3]], r.motivo);
    comprueba('  la copia de una pieza fija guarda su clave', r.ok && E.estado.objetos[r.ids[3]].fuente.ref === clave);
    const copiaId = r.ids[3];
    r = E.deshace('Luis');
    comprueba('  y se deshace de una vez', r.ok && E.estado.objetos[a].pos[0] === 20 && E.estado.objetos[b].pos[0] === 21
        && !E.estado.fijas[clave] && !E.estado.objetos[copiaId]);
    r = E.opera('Luis', { op: 'lote', ops: [{ op: 'edita', id: a, cambios: { pos: [40, 0, 0] } }, { op: 'borra', id: 'nada' }] });
    comprueba('un lote con algo mal no aplica nada', !r.ok && E.estado.objetos[a].pos[0] === 20);
    comprueba('una copia con clave rara no vale', !E.opera('Luis', { op: 'crea', obj: { fuente: { tipo: 'copia', ref: '../x' }, marco: HANGAR, pos: [0, 0, 0] } }).ok);
    E.opera('Luis', { op: 'lote', ops: [{ op: 'borra', id: a }, { op: 'borra', id: b }] });
}

// --- Puntos de guardado ---
const antes = Object.keys(E.estado.objetos).length;
r = E.creaPunto('Ana', 'Hangar con farol');
comprueba('crea un punto de guardado', r.ok && E.puntos().some((p) => p.id === r.id && p.nombre === 'Hangar con farol'));
const punto = r.id;
E.opera('Ana', { op: 'borra', id: id1 });
E.opera('Ana', { op: 'crea', obj: caja(9) });
r = E.restauraPunto('Ana', punto);
comprueba('restaurarlo deja el mapa como estaba', r.ok && Object.keys(E.estado.objetos).length === antes && E.estado.objetos[id1]);
comprueba('  y antes guarda un punto automatico', E.puntos().some((p) => p.nombre.startsWith('antes de restaurar')));
r = E.deshace('Ana');
comprueba('la restauracion tambien se deshace', r.ok && !E.estado.objetos[id1]);
comprueba('un punto que no existe', !E.restauraPunto('Ana', '../../x').ok);

// --- Disco ---
const estado = JSON.stringify(E.estado);
E = new Editor(DIR);
comprueba('todo sobrevive a volver a cargar', JSON.stringify(E.estado) === estado);
comprueba('  y el historial sigue numerando', E.n > 10, 'n=' + E.n);
const lineas = fs.readFileSync(path.join(DIR, 'historial.jsonl'), 'utf8').trim().split('\n');
comprueba('el historial queda apuntado con autor y fecha', lineas.length === E.n && JSON.parse(lineas[0]).autor === 'Ana');
r = E.opera('Ana', { op: 'crea', obj: caja(4) });
comprueba('los ids no se repiten tras recargar', r.ok && !Object.keys(JSON.parse(estado).objetos).includes(r.id));

try { fs.rmSync(DIR, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
