/**
 * ESCUADRONES Y AMIGOS, la logica pura (grupos.js: Social), sin servidor.
 *
 *     node server/tests/grupos.js
 */
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_grupos_'));
const { Social, MAX_MIEMBROS, INVITACION_MS } = require('../grupos.js');

let n = 0;
function caso(nombre, f) { f(); n++; console.log('  ✅ ' + nombre); }

const archivo = path.join(process.env.NAVES_DATA, 'g.json');
const s = new Social(archivo);
const T = 1000;

caso('invitar sin escuadron y aceptar lo funda, con quien invita de lider', () => {
    assert.deepStrictEqual(s.invita('ana', 'beto', T), { ok: true });
    const r = s.acepta('beto', T + 10);
    assert(r.ok);
    assert.strictEqual(r.grupo.lider, 'ana');
    assert.deepStrictEqual(r.grupo.miembros, ['ana', 'beto']);
    assert.strictEqual(s.grupoDe('ana'), s.grupoDe('beto'));
});

caso('solo el lider invita; nadie se invita a si mismo ni a uno de otro escuadron', () => {
    assert.strictEqual(s.invita('beto', 'carla', T).motivo, 'no_lider');
    assert.strictEqual(s.invita('ana', 'ana', T).motivo, 'tu_mismo');
    assert.strictEqual(s.invita('ana', 'beto', T).motivo, 'ya_esta');
    s.invita('dani', 'eva', T); s.acepta('eva', T);
    assert.strictEqual(s.invita('ana', 'eva', T).motivo, 'ya_en_grupo');
});

caso('rechazar borra la invitacion; aceptar sin invitacion falla', () => {
    s.invita('ana', 'carla', T);
    assert(s.rechaza('carla'));
    assert.strictEqual(s.acepta('carla', T).motivo, 'sin_invitacion');
});

caso('la invitacion caduca', () => {
    s.invita('ana', 'carla', T);
    assert.strictEqual(s.acepta('carla', T + INVITACION_MS + 1).motivo, 'sin_invitacion');
});

caso('hasta ' + MAX_MIEMBROS + ' pilotos', () => {
    for (const x of ['c1', 'c2', 'c3']) { s.invita('ana', x, T); assert(s.acepta(x, T).ok, x); }
    assert.strictEqual(s.grupoDe('ana').miembros.length, MAX_MIEMBROS);
    assert.strictEqual(s.invita('ana', 'c4', T).motivo, 'lleno');
});

caso('una invitacion aceptada con el escuadron ya lleno no entra', () => {
    const g = s.grupoDe('ana');
    s.sale('c3');
    s.invita('ana', 'c4', T);
    s.invita('ana', 'c5', T);
    assert(s.acepta('c4', T).ok);
    assert.strictEqual(s.acepta('c5', T).motivo, 'lleno');
    assert.strictEqual(g.miembros.length, MAX_MIEMBROS);
});

caso('expulsar: solo el lider, y no a si mismo', () => {
    assert.strictEqual(s.expulsa('beto', 'c1'), 'no_lider');
    assert.strictEqual(s.expulsa('ana', 'ana'), 'tu_mismo');
    assert.strictEqual(s.expulsa('ana', 'eva'), 'no_esta');
    assert.strictEqual(s.expulsa('ana', 'c1'), null);
    assert.strictEqual(s.grupoDe('c1'), null);
});

caso('si sale el lider manda el siguiente', () => {
    const r = s.sale('ana');
    assert.strictEqual(r.disuelto, false);
    assert.strictEqual(r.lider, 'beto');
    assert.strictEqual(s.grupoDe('beto').lider, 'beto');
});

caso('pasar el mando', () => {
    assert.strictEqual(s.pasaMando('c2', 'beto'), 'no_lider');
    assert.strictEqual(s.pasaMando('beto', 'c2'), null);
    assert.strictEqual(s.grupoDe('beto').lider, 'c2');
});

caso('con un solo piloto el escuadron se disuelve', () => {
    s.sale('c4');
    const r = s.sale('beto');
    assert(r.disuelto);
    assert.strictEqual(s.grupoDe('c2'), null);
    assert.strictEqual(s.grupoDe('beto'), null);
});

caso('formacion: el lider la pide; quien toca los mandos queda suelto hasta /formar', () => {
    s.invita('lid', 'm1', T); s.acepta('m1', T);
    assert.strictEqual(s.pideFormacion('m1').motivo, 'sin_formacion');
    assert.deepStrictEqual(s.pideFormacion('lid', true), { formacion: true, quien: 'lider' });
    s.suelta('m1');
    assert(s.estaSuelto('m1'));
    assert.strictEqual(s.pideFormacion('m1').quien, 'miembro');
    assert(!s.estaSuelto('m1'));
    s.suelta('m1');
    s.pideFormacion('lid', true);      // el lider la vuelve a pedir: todos dentro
    assert(!s.estaSuelto('m1'));
    assert.strictEqual(s.pideFormacion('lid', false).formacion, false);
});

caso('amigos: hace falta que sea mutuo', () => {
    assert.deepStrictEqual(s.anadeAmigo('kira', 'lu'), { ok: true, mutuo: false });
    assert(!s.sonAmigos('kira', 'lu'));
    assert.deepStrictEqual(s.solicitudesPara('lu'), ['kira']);
    assert.deepStrictEqual(s.anadeAmigo('lu', 'kira'), { ok: true, mutuo: true });
    assert(s.sonAmigos('lu', 'kira'));
    assert.deepStrictEqual(s.solicitudesPara('lu'), []);
    assert.strictEqual(s.anadeAmigo('lu', 'lu').motivo, 'tu_mismo');
    assert.strictEqual(s.anadeAmigo('lu', 'kira').motivo, 'ya_esta');
    assert(s.quitaAmigo('lu', 'kira'));
    assert(!s.sonAmigos('kira', 'lu'));
    assert.deepStrictEqual(s.solicitudesPara('lu'), ['kira']);
});

caso('se guarda de forma atomica y se recupera; las invitaciones no', () => {
    s.invita('lid', 'm2', T);
    s.guarda();
    assert(fs.existsSync(archivo) && !fs.existsSync(archivo + '.tmp'));
    const otra = new Social(archivo);
    otra.carga();
    assert.deepStrictEqual(otra.grupoDe('m1').miembros, ['lid', 'm1']);
    assert.strictEqual(otra.grupoDe('m1').lider, 'lid');
    assert.deepStrictEqual(otra.amigosDe('kira'), ['lu']);
    assert.strictEqual(otra.invitacionDe('m2', T), null);
    // Los ids siguen sin repetirse tras el reinicio.
    otra.invita('nuevo1', 'nuevo2', T);
    const g = otra.acepta('nuevo2', T).grupo;
    assert(!Object.keys(s.grupos).includes(g.id) || s.grupos[g.id].miembros.includes('nuevo1'));
});

caso('un archivo roto no tumba nada', () => {
    const roto = path.join(process.env.NAVES_DATA, 'roto.json');
    fs.writeFileSync(roto, '{ esto no es json');
    const x = new Social(roto);
    x.carga();
    assert.deepStrictEqual(x.grupos, {});
});

console.log('\nGRUPOS: ' + n + ' casos OK');
process.exit(0);
