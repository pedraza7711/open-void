'use strict';

// La defensa antiaerea de las bases (antiaereo.js), sin servidor:
//
//     node server/tests/antiaereo.js
//
// Una base de verdad (Bases.genera) en el polo de un planeta liso, y naves de
// mentira a distintas distancias: quien recibe aviso, a quien se dispara,
// cuantos misiles a la vez, y si una nave que se queda dentro de la zona
// acaba en el suelo con los misiles de misiles.js volando de verdad.

const Antiaereo = require('../antiaereo.js');
const Misiles = require('../misiles.js');
const Bases = require('../bases.js');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

const R = 7000;
const planeta = { x: 0, y: 0, z: 0 };
const base = { id: 'b1', nx: 0, ny: 1, nz: 0, ex: [1, 0, 0], ez: [0, 0, 1], deckRadius: R };
const plano = Bases.genera(321);

function nave(id, x, alto, z, extra = {}) {
    // (x, z) en el plano tangente, `alto` sobre la cubierta
    return Object.assign({ id, x, y: R + alto, z, vx: 0, vy: 0, vz: 0, shield: 100, armor: 100, hull: 100, systemId: 's' }, extra);
}
function cand(naves) {
    return naves.map((n) => ({ nave: n, rel: Antiaereo.relativa(base, { x: n.x, y: n.y, z: n.z }), posada: !!n.isLanded }));
}

// --- Zonas ---
const lejos = nave('lejos', 6000, 300, 0);
const aviso = nave('aviso', 4000, 300, 0);
const dentro = nave('dentro', 1500, 400, 0);
const alta = nave('alta', 500, 3500, 0);
const posadaLejos = nave('posada_lejos', 2500, 2, 0, { isLanded: true });
const posadaCerca = nave('posada_cerca', 900, 2, 0, { isLanded: true });
const z = (n) => Antiaereo.zona(Antiaereo.relativa(base, n), !!n.isLanded);
comprueba('a 6 km, nada', z(lejos) === '');
comprueba('a 4 km, aviso', z(aviso) === 'aviso');
comprueba('a 1,5 km, fuego', z(dentro) === 'fuego');
comprueba('por encima del techo, nada', z(alta) === '');
comprueba('posada a 2,5 km (el que vino a pie), nada', z(posadaLejos) === '');
comprueba('posada junto a la base, fuego', z(posadaCerca) === 'fuego');
// La otra cara del planeta y otro planeta alineado con la base: planta corta
// pero muy por debajo; antes les caian misiles a traves del mundo.
const antipoda = nave('antipoda', 300, -2 * R - 200, 0);
const otroPlaneta = nave('otro_planeta', 800, -60000, 0);
const otroPosado = nave('otro_posado', 100, -60000, 0, { isLanded: true });
const enCanon = nave('en_canon', 1500, -300, 0);
comprueba('en la otra cara del planeta, nada', z(antipoda) === '');
comprueba('en otro planeta bajo la base, nada', z(otroPlaneta) === '' && z(otroPosado) === '');
comprueba('volando por un cañón algo por debajo, fuego', z(enCanon) === 'fuego');

// --- Un repaso: avisos y lanzamientos ---
const est = {};
const r1 = Antiaereo.tick(est, plano.vls, cand([lejos, aviso, dentro]), 0, () => 0);
comprueba('avisa a las dos de la zona', r1.avisos.length === 2, r1.avisos.map((a) => a.nave.id + ':' + a.nivel).join(' '));
comprueba('lanza dos a la de dentro, ninguno a la del aviso',
    r1.lanzar.length === Antiaereo.MAX_EN_AIRE && r1.lanzar.every((l) => l.nave === dentro));
const r2 = Antiaereo.tick(est, plano.vls, cand([dentro]), 1000, () => 2);
comprueba('con dos en el aire no lanza mas', r2.lanzar.length === 0);
comprueba('no repite el aviso enseguida', r2.avisos.length === 0);

// --- Una nave que se queda dentro: los misiles vuelan de verdad ---
const blanco = nave('blanco', 1800, 350, 600, { vx: 0, vz: 60 });
const enVuelo = [];
const est2 = {};
let impactos = 0, t = 0, lanzados = 0;
const DT = 0.1;
for (; t < 90 && blanco.hull > 0; t += DT) {
    // La nave da vueltas a 60 m/s dentro de la zona
    const a = t * 0.06;
    blanco.vx = -Math.sin(a) * 60; blanco.vz = Math.cos(a) * 60;
    blanco.x += blanco.vx * DT; blanco.z += blanco.vz * DT;
    if (Math.round(t * 10) % 3 === 0) {
        const r = Antiaereo.tick(est2, plano.vls, cand([blanco]), t * 1000, () => enVuelo.length);
        for (const l of r.lanzar) {
            enVuelo.push(Misiles.lanza(Antiaereo.lanzador(base, planeta, l.vls, 's'), blanco, Antiaereo.MISIL_SAM));
            lanzados++;
        }
    }
    for (const m of enVuelo.slice()) {
        const res = Misiles.avanza(m, blanco, DT);
        if (res === 'vuela') continue;
        enVuelo.splice(enVuelo.indexOf(m), 1);
        if (res === 'impacto') {
            impactos++;
            let d = m.danio;
            for (const k of ['shield', 'armor', 'hull']) { const q = Math.min(blanco[k], d); blanco[k] -= q; d -= q; }
        }
    }
}
comprueba('quedarse dentro es caer', blanco.hull <= 0, `${impactos} impactos de ${lanzados} lanzados en ${t.toFixed(0)} s`);
comprueba('los misiles salen hacia arriba', (() => {
    const m = Misiles.lanza(Antiaereo.lanzador(base, planeta, plano.vls[0], 's'), dentro, Antiaereo.MISIL_SAM);
    return m.vy > 40 && Math.abs(m.vx) < 1 && Math.abs(m.vz) < 1;
})());

console.log(fallos ? `\n${fallos} FALLO(S)` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
