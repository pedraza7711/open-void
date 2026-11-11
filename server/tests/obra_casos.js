// Genera los casos con los que el cliente comprueba que su copia de las
// reglas de la obra (client/scripts/ObraGeometria.gd) coincide con el
// servidor (vivienda_obra.js):
//
//     node server/tests/obra_casos.js
//
// Escribe client/tests/obra_casos.json. Cada escena es una parcela que se va
// construyendo al azar -poner y quitar- y cada paso guarda lo que contesto el
// servidor: ok y motivo. El material no entra (lo cobra solo el servidor):
// aqui se valida con candidata() + valida(), y quitar con sueltas(). Entre medias
// se prueban muebles (decoracion.valida) contra la obra: paredes solidas y, en la
// parcela vacia, interior solo bajo techo.

const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_obra_casos_'));
const Ajustes = require('../ajustes');
const Obra = require('../vivienda_obra');
const Deco = require('../decoracion');

function mulberry32(a) {
    return function () {
        a |= 0; a = (a + 0x6D2B79F5) | 0;
        let t = Math.imul(a ^ (a >>> 15), 1 | a);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}
const elige = (rnd, l) => l[Math.floor(rnd() * l.length)];

const cat = Obra.catalogoParaCliente();
const deco = Deco.catalogoParaCliente();
const ESCENAS = 16;
// Las de los kits de los pueblos (obra_kits.js) son casi todo el catalogo: una de cada cuatro.
const DE_VIVIENDA = cat.piezas.filter((e) => e.kit === 'vivienda');
const DE_KITS = cat.piezas.filter((e) => e.kit !== 'vivienda');
const PASOS = 300;

const escenas = [];
for (let s = 0; s < ESCENAS; s++) {
    const rnd = mulberry32(1000 + s);
    const estilo = s % 3 === 0 ? 'basica' : 'obra';
    // En la mitad de las escenas, la rejilla de la obra girada (vivienda_obra.giraRejilla).
    const rejilla = [0, 0, 0.6, 2.3][s % 4];
    const casa = { platformRadius: 20, estilo, piezas: [], objetos: [], ...(rejilla ? { rejilla } : {}) };
    // Unos muebles de fuera para que choquen.
    if (s % 2 === 0) {
        casa.objetos.push({ id: 'd1', tipo: 'fuente', x: 12, z: 6, giro: 0.4, y: 0, sobre: '' });
        casa.objetos.push({ id: 'd2', tipo: 'fuente', x: -10, z: 9, giro: 0, y: 0, sobre: '' });
    }
    const pasos = [];
    let seq = 0;
    let nm = 0;
    const muebles = deco.filter((e) => e.ambito !== 'nave');
    // Primero, en la mitad de las escenas, una casa de dos pisos levantada (con muros y techo
    // arriba en las filas -1 y 0) para que haya muebles de arriba que aceptar y rechazar.
    if (s % 2 === 1) {
        const base = [];
        const F = [-1, 0, 1];
        for (const i of F) for (const j of F) base.push({ tipo: 'suelo', i, j, p: 0 });
        for (const i of F) { base.push({ tipo: 'pared', i, j: 1, lado: 'z', p: 0 }); base.push({ tipo: 'pared', i, j: -2, lado: 'z', p: 0 }); }
        for (const j of F) { base.push({ tipo: 'pared', i: 1, j, lado: 'x', p: 0 }); base.push({ tipo: 'pared', i: -2, j, lado: 'x', p: 0 }); }
        for (const i of F) for (const j of F) base.push({ tipo: 'suelo', i, j, p: 1 });
        for (const i of F) base.push({ tipo: 'pared', i, j: -2, lado: 'z', p: 1 });
        for (const j of [-1, 0]) { base.push({ tipo: 'pared', i: 1, j, lado: 'x', p: 1 }); base.push({ tipo: 'pared', i: -2, j, lado: 'x', p: 1 }); }
        for (const i of F) for (const j of [-1, 0]) base.push({ tipo: 'suelo', i, j, p: 2 });
        for (const b of base) {
            const d = Object.assign({ acabado: 'piedra', giro: 0 }, b);
            const c = Obra.candidata(d);
            const v = c.ok ? Obra.valida(casa, c.pieza) : c;
            const esperado = { ok: !!v.ok, motivo: v.motivo || '' };
            if (v.ok) { seq++; const pieza = Object.assign({ id: 'o' + seq }, c.pieza); casa.piezas.push(pieza); esperado.pieza = pieza; }
            pasos.push({ op: 'poner', d, esperado });
        }
    }
    for (let k = 0; k < PASOS; k++) {
        if (rnd() < 0.15) {
            const e = elige(rnd, muebles);
            const cerca = rnd() < 0.6;
            const x = Math.round((rnd() - 0.5) * (cerca ? 10 : 36) * 100) / 100;
            const z = Math.round((rnd() - 0.5) * (cerca ? 10 : 36) * 100) / 100;
            const giro = Math.round(rnd() * 6.28 * 1000) / 1000;
            const p = rnd() < 0.5 ? 0 : (rnd() < 0.8 ? 1 : 2);
            const v = Deco.valida(casa, e.id, x, z, giro, null, p);
            const esperado = { ok: v.ok, motivo: v.motivo || '' };
            if (v.ok) {
                Object.assign(esperado, { x: v.x, z: v.z, giro: v.giro, y: v.y });
                const o = { id: 'm' + (++nm), tipo: e.id, x: v.x, z: v.z, giro: v.giro, y: v.y, sobre: v.sobre };
                if (p > 0) o.p = p;
                casa.objetos.push(o);
            }
            pasos.push({ op: 'mueble', tipo: e.id, x, z, giro, p, esperado });
            continue;
        }
        if (casa.piezas.length > 3 && rnd() < 0.12) {
            const v = elige(rnd, casa.piezas);
            const resto = casa.piezas.filter((p) => p.id !== v.id);
            const caen = Obra.sueltas(resto);
            const mueble = caen.length ? '' : Obra.muebleQueCae(casa, resto);
            const ok = caen.length === 0 && !mueble;
            pasos.push({ op: 'quitar', id: v.id, esperado: { ok, motivo: ok ? '' : (mueble ? 'mueble_encima' : 'sostiene') } });
            if (ok) casa.piezas = resto;
            continue;
        }
        const e = elige(rnd, DE_KITS.length && rnd() < 0.25 ? DE_KITS : DE_VIVIENDA);
        // Pisos bajos casi siempre, para que haya apoyo de verdad.
        const p = rnd() < 0.55 ? 0 : (rnd() < 0.7 ? 1 : Math.floor(rnd() * 6));
        const d = { tipo: rnd() < 0.02 ? 'nada' : e.id, acabado: rnd() < 0.02 ? 'oro' : elige(rnd, ['madera', 'piedra', 'metal']), p };
        if (e.ranura === 'libre') {
            d.x = Math.round((rnd() - 0.5) * 38 * 100) / 100;
            d.z = Math.round((rnd() - 0.5) * 38 * 100) / 100;
            d.giro = Math.round(rnd() * 7 * 1000) / 1000;
        } else {
            d.i = Math.floor(rnd() * 11) - 5;
            d.j = Math.floor(rnd() * 11) - 5;
            d.giro = elige(rnd, [0, Math.PI / 2, Math.PI, 3 * Math.PI / 2, 0.3, 2.6]);
            if (e.ranura === 'borde') d.lado = elige(rnd, ['x', 'z', 'x', 'z', '']);
        }
        const c = Obra.candidata(d);
        let esperado;
        if (!c.ok) esperado = { ok: false, motivo: c.motivo };
        else {
            const v = Obra.valida(casa, c.pieza);
            esperado = { ok: v.ok, motivo: v.motivo || '' };
            if (v.ok) {
                seq++;
                const pieza = Object.assign({ id: 'o' + seq }, c.pieza);
                casa.piezas.push(pieza);
                esperado.pieza = pieza;
            }
        }
        pasos.push({ op: 'poner', d, esperado });
    }
    escenas.push({ estilo, rejilla, objetos: casa.objetos.filter((o) => !/^m/.test(o.id)), pasos });
}

const salida = path.join(__dirname, '..', '..', 'client', 'tests', 'obra_casos.json');
fs.writeFileSync(salida, JSON.stringify({
    catalogo: cat, deco: casasDeco(), voladizo: Ajustes.valor('obra_voladizo'), pisos: Ajustes.valor('obra_pisos'), escenas,
}));
const n = escenas.reduce((t, e) => t + e.pasos.length, 0);
const oks = escenas.reduce((t, e) => t + e.pasos.filter((p) => p.esperado.ok).length, 0);
const motivos = {};
for (const e of escenas) for (const p of e.pasos) if (!p.esperado.ok) motivos[p.esperado.motivo] = (motivos[p.esperado.motivo] || 0) + 1;
console.log(`${n} pasos, ${oks} aceptados; rechazos: ${JSON.stringify(motivos)}`);
console.log('-> ' + salida);

function casasDeco() {
    return deco;
}
