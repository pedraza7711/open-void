// Genera los casos con los que el cliente comprueba que su copia de las
// reglas de colocacion (client/scripts/DecoGeometria.gd) coincide con el
// servidor:
//
//     node server/tests/deco_casos.js
//
// Escribe client/tests/deco_casos.json. Cada ESCENA es una casa que se va
// amueblando paso a paso -colocar, mover, quitar-, y cada paso guarda lo
// que el servidor CONTESTO. El banco del cliente repite los pasos con su
// propio codigo y exige la misma respuesta: mismo ok, mismo motivo y la
// posicion y el giro ajustados al decimal.
//
// Se mezclan a proposito posiciones facilies y de borde: pegadas a muros,
// en el umbral, justo al limite de la parcela, fuera, con giros raros.

const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_casos_'));
const Deco = require('../decoracion');

function mulberry32(a) {
    return function () {
        a |= 0; a = (a + 0x6D2B79F5) | 0;
        let t = Math.imul(a ^ (a >>> 15), 1 | a);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

const catalogo = Deco.catalogoParaCliente();
const ESCENAS = 16;
const PASOS = 260;

function elige(rnd, lista) { return lista[Math.floor(rnd() * lista.length)]; }
const dec = (v, n) => Math.round(v * n) / n;

function posicionAlAzar(rnd) {
    const k = rnd();
    let x; let z;
    if (k < 0.50) {                       // dentro de la casa
        x = (rnd() - 0.5) * 9.4;
        z = (rnd() - 0.5) * 7.4;
    } else if (k < 0.80) {                // jardin
        const a = rnd() * Math.PI * 2;
        const r = 4 + rnd() * 22;
        x = Math.cos(a) * r;
        z = Math.sin(a) * r;
    } else if (k < 0.92) {                // pegado a los muros o a la puerta
        const lado = Math.floor(rnd() * 4);
        const t = (rnd() - 0.5) * 9;
        if (lado === 0) { x = t; z = -3.3 + (rnd() - 0.5) * 0.6; }
        else if (lado === 1) { x = t * 0.2; z = 3.3 + (rnd() - 0.5) * 0.6; }
        else if (lado === 2) { x = -4.3 + (rnd() - 0.5) * 0.6; z = t * 0.7; }
        else { x = 4.3 + (rnd() - 0.5) * 0.6; z = t * 0.7; }
    } else {                              // limites y absurdos
        x = elige(rnd, [0, 0.9, -0.9, 25.7, -25.9, 26.5, 59.9, 61, -100, 4.325, -4.325, 3.325]);
        z = elige(rnd, [0, 1.3, -1.3, 25.7, -25.9, 26.5, 59.9, 61, -100, 3.325, -3.325]);
    }
    const giro = rnd() < 0.4
        ? elige(rnd, [0, Math.PI / 2, Math.PI, -Math.PI / 2, Math.PI / 4, 2.5, -2.5])
        : (rnd() - 0.5) * 14;
    return { x: dec(x, 100000), z: dec(z, 100000), giro: dec(giro, 100000) };
}

// Las piezas que se apoyan (y las que sostienen) caen a menudo sobre otra, para que
// el apilado se ejerza de verdad y no solo por casualidad.
const SOSTIENEN = catalogo.filter(e => e.superficie > 0).map(e => e.id);
const APOYABLES = catalogo.filter(e => e.apoyable).map(e => e.id);
function cercaDeUnSoporte(rnd, casa, pos) {
    const soportes = casa.objetos.filter(o => SOSTIENEN.includes(o.tipo));
    if (soportes.length === 0 || rnd() > 0.65) return pos;
    const o = elige(rnd, soportes);
    return { x: dec(o.x + (rnd() < 0.5 ? 0 : (rnd() - 0.5) * 0.9), 100000), z: dec(o.z + (rnd() < 0.5 ? 0 : (rnd() - 0.5) * 0.5), 100000),
        giro: rnd() < 0.6 ? o.giro : pos.giro };
}
const pub = (o) => ({ id: o.id, tipo: o.tipo, x: o.x, z: o.z, giro: o.giro, y: o.y || 0, sobre: o.sobre || '' });

const escenas = [];
let total = 0;
let aceptados = 0;
const motivos = {};

for (let s = 0; s < ESCENAS; s++) {
    const rnd = mulberry32(1000 + s * 7919);
    const casa = { id: 'c' + s, ownerToken: 't', objetos: [], platformRadius: require('../viviendas.js').PLATFORM_RADIUS };
    const pasos = [];
    for (let p = 0; p < PASOS; p++) {
        const dado = rnd();
        const hay = casa.objetos.length > 0;
        let paso;
        if (dado < 0.62 || !hay) {
            // Un tercio de las piezas son de las que se apoyan y otro tercio de las que
            // sostienen: sin este sesgo casi nunca se llegaria a apilar.
            const k = rnd();
            const tipo = rnd() < 0.05 ? 'no_existe_' + Math.floor(rnd() * 9)
                : (k < 0.35 ? elige(rnd, APOYABLES) : (k < 0.6 ? elige(rnd, SOSTIENEN) : elige(rnd, catalogo).id));
            const chica = (catalogo.find(e => e.id === tipo) || {}).apoyable;
            const dentroCasa = SOSTIENEN.includes(tipo) && rnd() < 0.7;
            const pos0 = dentroCasa ? { x: dec((rnd() - 0.5) * 8, 100000), z: dec((rnd() - 0.5) * 5.6, 100000), giro: elige(rnd, [0, Math.PI / 2, Math.PI, -Math.PI / 2]) } : posicionAlAzar(rnd);
            const pos = chica ? cercaDeUnSoporte(rnd, casa, pos0) : pos0;
            const r = Deco.coloca(casa, tipo, pos.x, pos.z, pos.giro);
            paso = { op: 'place', tipo, x: pos.x, z: pos.z, giro: pos.giro,
                esperado: r.ok ? Object.assign({ ok: true }, pub(r.obj))
                    : { ok: false, motivo: r.motivo } };
        } else if (dado < 0.90) {
            const o = elige(rnd, casa.objetos);
            let pos = rnd() < 0.5
                ? { x: dec(o.x + (rnd() - 0.5) * 2, 100000), z: dec(o.z + (rnd() - 0.5) * 2, 100000), giro: dec(o.giro + (rnd() - 0.5), 100000) }
                : posicionAlAzar(rnd);
            if ((catalogo.find(e => e.id === o.tipo) || {}).apoyable) pos = cercaDeUnSoporte(rnd, casa, pos);
            const r = Deco.mueve(casa, o.id, pos.x, pos.z, pos.giro);
            paso = { op: 'move', id: o.id, x: pos.x, z: pos.z, giro: pos.giro,
                esperado: r.ok ? Object.assign({ ok: true, hijos: (r.hijos || []).map(pub) }, pub(r.obj))
                    : { ok: false, motivo: r.motivo } };
        } else {
            const o = elige(rnd, casa.objetos);
            const r = Deco.quita(casa, o.id);
            paso = { op: 'remove', id: o.id, esperado: r.ok ? { ok: true } : { ok: false, motivo: r.motivo } };
        }
        total++;
        if (paso.esperado.ok) aceptados++;
        else motivos[paso.esperado.motivo] = (motivos[paso.esperado.motivo] || 0) + 1;
        pasos.push(paso);
    }
    escenas.push({ pasos, finales: casa.objetos.map(o => Object.assign({ tipo: o.tipo }, pub(o))) });
}

const salida = path.join(__dirname, '..', '..', 'client', 'tests', 'deco_casos.json');
fs.writeFileSync(salida, JSON.stringify({ catalogo, plataforma: require('../viviendas.js').PLATFORM_RADIUS, escenas }));
console.log('casos escritos: ' + total + ' (' + aceptados + ' aceptados)');
console.log('rechazos por motivo: ' + JSON.stringify(motivos));
console.log('-> ' + salida);
try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
