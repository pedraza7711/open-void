'use strict';

// Los kits de piezas de los pueblos, juntos: el del desierto (pb_, pueblo_kit.json,
// tools/blender_pueblo_kit.py), el de la nieve (pn_, pueblo_nieve_kit.json,
// tools/blender_pueblo_nieve_kit.py). Los prefijos no se pisan, asi que basta con
// mezclar las tablas. Lo usan pueblos.js, pueblos_nieve.js e interiores.js.

const DESIERTO = require('./pueblo_kit.json');
let NIEVE = {};
try {
    NIEVE = require('./pueblo_nieve_kit.json');
} catch (e) {
    NIEVE = {};
}

// Y el templado (pt_, pueblo_templado_kit.json, tools/blender_pueblo_templado_kit.py; con su kit de
// interior pti_ de tools/blender_pueblo_interior_templado_kit.py).
let TEMPLADO = {};
try {
    TEMPLADO = require('./pueblo_templado_kit.json');
} catch (e) {
    TEMPLADO = {};
}

// Y el exotico (pe_, pueblo_exotico_kit.json, tools/blender_pueblo_exotico_kit.py).
let EXOTICO = {};
try {
    EXOTICO = require('./pueblo_exotico_kit.json');
} catch (e) {
    EXOTICO = {};
}

// Y el del mar (pm_, pueblo_mar_kit.json, tools/blender_pueblo_mar_kit.py): asentamientos flotantes.
let MAR = {};
try {
    MAR = require('./pueblo_mar_kit.json');
} catch (e) {
    MAR = {};
}

// Y el de las terminales de viajeros (tp_, terminal_kit.json, tools/blender_pueblo_terminal_kit.py).
let TERMINAL = {};
try {
    TERMINAL = require('./terminal_kit.json');
} catch (e) {
    TERMINAL = {};
}

const KIT = {};
for (const kit of [DESIERTO, NIEVE, TEMPLADO, EXOTICO, MAR, TERMINAL]) {
    for (const k of Object.keys(kit)) {
        const a = KIT[k], b = kit[k];
        if (k === 'interior' && a && b) {
            // los kits de interior (pbi_ del desierto, pti_ del templado): se juntan sus tablas
            KIT[k] = {
                suelo: a.suelo !== undefined ? a.suelo : b.suelo,
                enganche: Object.assign({}, a.enganche, b.enganche),
                tenibles: [...new Set([...(a.tenibles || []), ...(b.tenibles || [])])],
            };
        } else if (a && typeof a === 'object' && !Array.isArray(a) && b && typeof b === 'object' && !Array.isArray(b)) KIT[k] = Object.assign({}, a, b);
        else if (a === undefined) KIT[k] = b;
    }
}

module.exports = KIT;
