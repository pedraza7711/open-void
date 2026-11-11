'use strict';

// El generador de las bases del desierto (bases.js), sin servidor:
//
//     node server/tests/bases.js
//
// Que la misma semilla da la misma base; que todas las piezas existen en el
// kit; que los guardias de a pie no estan metidos en una pared; y que desde
// fuera del muro se puede llegar andando hasta la compuerta del interior.

const Bases = require('../bases.js');
const fs = require('fs');
const path = require('path');

let fallos = 0;
function comprueba(nombre, ok, detalle) {
    if (!ok) fallos++;
    console.log('  ' + (ok ? 'OK ' : 'MAL') + '  ' + nombre + (detalle ? '   ' + detalle : ''));
}

// --- Determinismo ---
const a = JSON.stringify(Bases.genera(4242));
comprueba('la misma semilla da la misma base', a === JSON.stringify(Bases.genera(4242)));
comprueba('otra semilla da otra base', a !== JSON.stringify(Bases.genera(4243)));

// --- El kit del cliente y el del servidor son el mismo ---
const cliente = path.join(__dirname, '..', '..', 'client', 'assets', 'base', 'colisiones.json');
comprueba('colisiones.json del cliente igual al del servidor',
    fs.existsSync(cliente) && JSON.stringify(JSON.parse(fs.readFileSync(cliente, 'utf-8'))) === JSON.stringify(Bases.KIT));

/** Rejilla de paso a pie (1 m): libre si ninguna caja solida baja de 1,8 m sobre la celda. */
function rejillaPaso(desc) {
    const R = Math.ceil(desc.radio);
    const n = 2 * R + 1;
    const bloqueo = new Uint8Array(n * n);
    for (const c of Bases.solidosDe(desc)) {
        if (c[1] - c[4] / 2 > 1.8) continue;
        const x0 = Math.floor(c[0] - c[3] / 2 - 0.4), x1 = Math.ceil(c[0] + c[3] / 2 + 0.4);
        const z0 = Math.floor(c[2] - c[5] / 2 - 0.4), z1 = Math.ceil(c[2] + c[5] / 2 + 0.4);
        for (let x = x0; x <= x1; x++) for (let z = z0; z <= z1; z++) {
            if (Math.abs(x) <= R && Math.abs(z) <= R) bloqueo[(z + R) * n + (x + R)] = 1;
        }
    }
    return { R, n, bloqueo };
}

/** ¿Se llega andando desde el borde de la cubierta hasta (x, z)? */
function alcanzable(desc, x, z) {
    const { R, n, bloqueo } = rejillaPaso(desc);
    const visto = new Uint8Array(n * n);
    const cola = [];
    for (let i = -R; i <= R; i++) {
        for (const [px, pz] of [[i, -R], [i, R], [-R, i], [R, i]]) {
            const k = (pz + R) * n + (px + R);
            if (!bloqueo[k] && !visto[k]) { visto[k] = 1; cola.push([px, pz]); }
        }
    }
    const meta = [Math.round(x), Math.round(z)];
    while (cola.length) {
        const [cx, cz] = cola.pop();
        if (Math.abs(cx - meta[0]) <= 1 && Math.abs(cz - meta[1]) <= 1) return true;
        for (const [dx, dz] of [[1, 0], [-1, 0], [0, 1], [0, -1]]) {
            const nx = cx + dx, nz = cz + dz;
            if (Math.abs(nx) > R || Math.abs(nz) > R) continue;
            const k = (nz + R) * n + (nx + R);
            if (bloqueo[k] || visto[k]) continue;
            visto[k] = 1;
            cola.push([nx, nz]);
        }
    }
    return false;
}

// --- En masa ---
const errores = [];
const porArquetipo = {};
const piezasVistas = new Set();
let guardiasTotal = 0, vlsTotal = 0, minGuardias = Infinity, maxPiezas = 0;
const N = 120;
for (let s = 1; s <= N; s++) {
    const d = Bases.genera(s * 1009 + 17);
    porArquetipo[d.arquetipo] = (porArquetipo[d.arquetipo] || 0) + 1;
    maxPiezas = Math.max(maxPiezas, d.piezas.length);
    for (const p of d.piezas) {
        piezasVistas.add(p.n);
        if (!Bases.KIT.piezas[p.n] && !Bases.KIT.huellas[p.n]) errores.push(`${s}: pieza desconocida ${p.n}`);
        if (Math.hypot(p.x, p.z) > d.radio) errores.push(`${s}: ${p.n} fuera de la cubierta`);
    }
    const sol = Bases.solidosDe(d);
    for (const g of d.guardias) {
        if (g.y < 0.5 && !Bases.puntoLibre(sol, g.x, g.z, 0.3)) errores.push(`${s}: guardia ${g.id} (${g.tipo}) dentro de algo`);
        if (g.ruta) {
            for (let i = 0; i + 1 < g.ruta.length; i++) {
                const [ax, az] = g.ruta[i], [bx, bz] = g.ruta[i + 1];
                if (!Bases.segmentoLibre(sol, ax, az, bx, bz, 0.5)) errores.push(`${s}: ruta de ${g.id} atraviesa algo`);
            }
        }
    }
    guardiasTotal += d.guardias.length;
    minGuardias = Math.min(minGuardias, d.guardias.length);
    vlsTotal += d.vls.length;
    if (d.vls.length < 4) errores.push(`${s}: solo ${d.vls.length} lanzadores`);
    if (!d.guardias.some((g) => g.tipo === 'francotirador')) errores.push(`${s}: sin francotiradores`);
    if (!alcanzable(d, d.puerta.x, d.puerta.z)) errores.push(`${s}: la compuerta no se alcanza a pie desde fuera`);
}
comprueba(`${N} bases validas`, errores.length === 0, errores.slice(0, 8).join(' | '));
comprueba('salen los cuatro arquetipos', Object.keys(porArquetipo).length === 4, JSON.stringify(porArquetipo));
comprueba('se usan casi todas las piezas del kit', piezasVistas.size >= Object.keys(Bases.KIT.huellas).length - 2,
    `${piezasVistas.size} de ${Object.keys(Bases.KIT.huellas).length}`);
comprueba('guardias suficientes', minGuardias >= 12, `media ${(guardiasTotal / N).toFixed(1)}, minimo ${minGuardias}`);
console.log(`  ·    lanzadores por base ${(vlsTotal / N).toFixed(1)}, piezas como mucho ${maxPiezas}`);

const t0 = Date.now();
for (let s = 0; s < 20; s++) Bases.genera(99 + s);
comprueba('generar es rapido', (Date.now() - t0) / 20 < 60, `${((Date.now() - t0) / 20).toFixed(1)} ms por base`);

// --- El interior (fase 4): cada pieza que pide el generador esta en el kit bi_ ---
{
    const Estaciones = require('../estaciones.js');
    const KITI = require('../base_interior_colisiones.json');
    const dirCli = path.join(__dirname, '..', '..', 'client', 'assets', 'base_interior');
    const faltan = new Set();
    let colosales = 0, malos = 0;
    for (let s = 0; s < 20; s++) {
        const F = Object.values(Bases.FACCIONES)[s % 4];
        const d = Estaciones.genera(1000 + s * 31, 3, { tema: 'base_desierto',
            faccion: { id: 'x', nombre: F.nombre, atuendos: F.atuendos, armas: F.armas } });
        if (Estaciones.validaGrafo(d).length) malos++;
        if (d.celdas.some((c) => c.mod === 'mando_central')) colosales++;
        for (const c of d.celdas) {
            const n = 'bi_' + c.mod + '_v' + c.variante;
            if (!KITI.piezas[n] || !fs.existsSync(path.join(dirCli, n + '.glb'))) faltan.add(n);
        }
    }
    for (const n of ['bi_puerta', 'bi_pared_cierre', 'bi_evacuacion']) {
        if (!KITI.piezas[n] || !fs.existsSync(path.join(dirCli, n + '.glb'))) faltan.add(n);
    }
    comprueba('interior: 20 bases con plano valido', malos === 0, malos + ' con errores');
    comprueba('interior: todas con centro de mando colosal', colosales === 20);
    comprueba('interior: todas las piezas en el kit bi_ (servidor y cliente)', faltan.size === 0, [...faltan].join(', '));
}

console.log(fallos ? `\n${fallos} FALLO(S)` : '\nTodo bien');
process.exit(fallos ? 1 : 0);
