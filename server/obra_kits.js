'use strict';

// ============================================================
//  LAS PIEZAS DE LOS PUEBLOS, TAMBIEN PARA LA OBRA
//
//  Ademas del kit cv_ de la vivienda (catalogo_vivienda.json), en la obra se
//  pueden poner las piezas de los kits con que se generan los pueblos: el del
//  desierto (pb_ y su interior pbi_), la nieve (pn_), el templado (pt_, pti_),
//  el exotico (pe_, pei_) y el mar (pm_). Van todas como piezas LIBRES: sin
//  rejilla, con su caja en planta y su altura sacadas del manifiesto del kit
//  (huellas, alturas y las cajas de colision de `piezas`).
//
//  La caja va centrada en el origen de la pieza (asi la tratan forma() del
//  servidor y ObraGeometria.gd), de modo que si las cajas del modelo estan
//  corridas se toma la mitad mas larga a cada lado: mejor que sobre a que
//  algo asome por la pared de al lado.
//
//  Fuera quedan las que no son para construir (la pista de aterrizaje, la
//  ranura de la bahia, los digitos de los carteles) y las que no caben en
//  ninguna parcela.
// ============================================================

const KITS = [
    { archivo: 'pueblo_kit.json', familias: [['pbi_', 'desierto_interior'], ['pb_', 'desierto']] },
    { archivo: 'pueblo_nieve_kit.json', familias: [['pn_', 'nieve']] },
    { archivo: 'pueblo_templado_kit.json', familias: [['pti_', 'templado_interior'], ['pt_', 'templado']] },
    { archivo: 'pueblo_exotico_kit.json', familias: [['pei_', 'exotico_interior'], ['pe_', 'exotico']] },
    { archivo: 'pueblo_mar_kit.json', familias: [['pm_', 'mar']] },
];

// En el orden en que salen en la paleta.
const GRUPOS = [
    { id: 'vivienda', nombre: 'Vivienda' },
    { id: 'desierto', nombre: 'Pueblo del desierto' },
    { id: 'desierto_interior', nombre: 'Desierto · interior' },
    { id: 'nieve', nombre: 'Pueblo de la nieve' },
    { id: 'templado', nombre: 'Pueblo templado' },
    { id: 'templado_interior', nombre: 'Templado · interior' },
    { id: 'exotico', nombre: 'Pueblo exótico' },
    { id: 'exotico_interior', nombre: 'Exótico · interior' },
    { id: 'mar', nombre: 'Asentamiento del mar' },
];

const FUERA = /_(pista|ranura|dig_\d+)$/;

// Lo que cuesta, en unidades del acabado, segun el volumen de su caja.
const M3_POR_UNIDAD = 8;
const COSTE_MAX = 150;

const r2 = (v) => Math.round(v * 100) / 100;

function familiaDe(id, familias) {
    for (const [pre, fam] of familias) if (id.startsWith(pre)) return fam;
    return '';
}

/** «pb_casa_a_b» -> «Casa A · adobe blanco», «pn_pino_c» -> «Pino C». */
function nombreDe(id) {
    let resto = id.replace(/^[a-z]+_/, '');
    let tono = '';
    // Las casas y torres del desierto vienen en adobe blanco (_b) y terracota (_t).
    const m = /^pb_(casa_[a-z]|torre)_([bt])$/.exec(id);
    if (m) { resto = m[1]; tono = m[2] === 'b' ? ' · adobe blanco' : ' · terracota'; }
    const t = resto.split('_').map((w) => (w.length === 1 ? w.toUpperCase() : w)).join(' ').trim();
    return (t ? t[0].toUpperCase() + t.slice(1) : id) + tono;
}

/**
 * Las piezas de los kits como entradas del catalogo de la obra (las mismas
 * claves que catalogo_vivienda.json). `radio`: lo que mide la parcela; lo que
 * no cabe dentro ni en el centro no se ofrece.
 */
function piezas(radio = 19.7) {
    const out = [];
    const vistos = new Set();
    for (const k of KITS) {
        let kit;
        try { kit = require('./' + k.archivo); } catch (e) { continue; }
        const cajas = kit.piezas || {};
        const huellas = kit.huellas || {};
        const alturas = kit.alturas || {};
        for (const id of Object.keys(huellas).length ? Object.keys(huellas) : Object.keys(cajas)) {
            if (vistos.has(id) || FUERA.test(id)) continue;
            const fam = familiaDe(id, k.familias);
            if (!fam) continue;
            const h = Array.isArray(huellas[id]) ? huellas[id] : [0, 0];
            let hx = (Number(h[0]) || 0) / 2, hz = (Number(h[1]) || 0) / 2;
            let y1 = Number(alturas[id]) || 0;
            for (const b of (cajas[id] || [])) {
                hx = Math.max(hx, Math.abs(b[0] - b[3] / 2), Math.abs(b[0] + b[3] / 2));
                hz = Math.max(hz, Math.abs(b[2] - b[5] / 2), Math.abs(b[2] + b[5] / 2));
                y1 = Math.max(y1, b[1] + b[4] / 2);
            }
            hx = Math.max(hx, 0.1); hz = Math.max(hz, 0.1);
            if (Math.hypot(hx, hz) > radio) continue;
            // Desde el suelo: lo que tiene ruedas o patas (un carro, una plataforma) no deja pasar nada por debajo.
            const alto = Math.max(r2(y1), 0.2);
            const elevacion = 0;
            const vol = (2 * hx) * (2 * hz) * alto;
            vistos.add(id);
            out.push({
                id, nombre: nombreDe(id), ranura: 'libre', kit: fam,
                ancho: r2(2 * hx), fondo: r2(2 * hz), alto, elevacion,
                n: Math.max(1, Math.min(COSTE_MAX, Math.round(vol / M3_POR_UNIDAD))),
            });
        }
    }
    return out;
}

module.exports = { piezas, GRUPOS, KITS, FUERA };
