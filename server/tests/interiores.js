/**
 * EL GENERADOR DE INTERIORES DE LOS PUEBLOS (server/interiores.js)
 *
 *     node server/tests/interiores.js
 *
 * Con 300 semillas en cada cascara (pb_cantina*, pb_tienda* del desierto con el kit pbi_; pt_cantina y
 * pt_tienda del templado, cabañas de madera con el kit pti_; pe_cantina y pe_tienda del exotico, modulos
 * blancos con el kit pei_):
 *   - es determinista (misma semilla, mismo interior) y cambia de una semilla a otra;
 *   - todas las piezas y cajas solidas caen dentro de la sala (con un margen para el grueso);
 *   - nada solido tapa la puerta ni el paso de entrada;
 *   - la cantina tiene barra (con camarero), tele y de 2 a 5 tragaperras sin pisarse; la tienda, chatarrero;
 *   - salen todas las paletas y los tres suelos de cada estilo, y en algunas cantinas del desierto una
 *     arcada; en las de madera, el fuego (chimenea o estufa) y algun ventanal con vistas;
 *   - las piezas que usa existen en el kit (glb exportado).
 */
const fs = require('fs');
const path = require('path');
const I = require('../interiores.js');
const KIT = require('../pueblo_kits.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const CASCARAS = ['pb_cantina', 'pb_cantina_b', 'pb_cantina_c', 'pb_tienda', 'pb_tienda_b', 'pb_tienda_c', 'pt_cantina', 'pt_tienda', 'pe_cantina', 'pe_tienda'];
const N = 300;
const usadas = new Set();
const paletas = { pb: new Set(), pt: new Set(), pe: new Set() };
const suelos = { pb: new Set(), pt: new Set(), pe: new Set() };
for (const n of CASCARAS) {
    const an = KIT.anclas[n];
    const det = JSON.stringify(I.genera(n, 1234)) === JSON.stringify(I.genera(n, 1234));
    const distinto = JSON.stringify(I.genera(n, 1)) !== JSON.stringify(I.genera(n, 2));
    const estilo = n.slice(0, 2);
    let fuera = 0, tapaPuerta = 0, malTraga = 0, sinCosas = 0, arcadas = 0, pisadas = 0, fuegos = 0, vistas = 0;
    let ejemplo = '';
    for (let s = 1; s <= N; s++) {
        const r = I.genera(n, s * 7717);
        paletas[estilo].add(r.paleta);
        suelos[estilo].add(r.suelo);
        if (r.piezas.some((p) => /^(pti_chimenea|pti_estufa|pei_terrario|pei_capsula)$/.test(p.n))) fuegos++;
        if (r.piezas.some((p) => /^p[te]i_(ventanal|ojo_buey)/.test(p.n))) vistas++;
        const [x0, , z0, x1, H, z1] = r.sala;
        for (const p of r.piezas) {
            usadas.add(p.n);
            if (p.x < x0 - 0.05 || p.x > x1 + 0.05 || p.z < z0 - 0.05 || p.z > z1 + 0.05 || p.y > H + 0.05) {
                fuera++;
                if (!ejemplo) ejemplo = `${p.n} en (${p.x}, ${p.y}, ${p.z})`;
            }
        }
        const sol = I.solidosDe(r).slice(1);       // sin la losa del suelo
        for (const c of sol) {
            if (c[0] - c[3] / 2 < x0 - 0.1 || c[0] + c[3] / 2 > x1 + 0.1 || c[2] - c[5] / 2 < z0 - 0.1 || c[2] + c[5] / 2 > z1 + 0.1) fuera++;
        }
        // la puerta (abertura que llega al suelo): el paso de 1,4 m de fondo, libre hasta 2 m de alto
        for (const a of an.abertura || []) {
            if (a[1] > 0.3) continue;
            const xa = Math.min(a[0], a[3]) + 0.1, xb = Math.max(a[0], a[3]) - 0.1;
            for (const c of sol) {
                const cx0 = c[0] - c[3] / 2, cx1 = c[0] + c[3] / 2, cz0 = c[2] - c[5] / 2, cz1 = c[2] + c[5] / 2, cy0 = c[1] - c[4] / 2;
                if (cx1 > xa && cx0 < xb && cz0 < z0 + 1.4 && cz1 > z0 && cy0 < 2.0) tapaPuerta++;
            }
        }
        if (/cantina/.test(n)) {
            const t = r.anclas.traga;
            if (t.length < 2 || t.length > 5) malTraga++;
            for (let i = 0; i < t.length; i++) for (let j = i + 1; j < t.length; j++) {
                if (Math.hypot(t[i][0] - t[j][0], t[i][2] - t[j][2]) < 0.95) pisadas++;
            }
            if (!r.anclas.tele.length || r.anclas.barra.length !== 2 || !r.anclas.camarero.length) sinCosas++;
            if (r.piezas.some((p) => p.n === 'pbi_arco')) arcadas++;
        } else if (!r.anclas.chatarrero.length) sinCosas++;
    }
    console.log(`--- ${n} ---`);
    comprueba('determinista y distinto por semilla', det && distinto);
    comprueba('todo dentro de la sala', fuera === 0, fuera ? `${fuera} fuera, p. ej. ${ejemplo}` : '');
    comprueba('nada tapa la puerta', tapaPuerta === 0, tapaPuerta ? `${tapaPuerta} cajas en el paso` : '');
    comprueba('tiene lo suyo (barra, tele y camarero / chatarrero)', sinCosas === 0, `${sinCosas} sin`);
    if (/cantina/.test(n)) {
        comprueba('de 2 a 5 tragaperras, sin pisarse', malTraga === 0 && pisadas === 0, `${malTraga} mal, ${pisadas} pisadas`);
        if (estilo === 'pb') comprueba('arcada en algunas', arcadas > 0 && arcadas < N, `${arcadas}/${N}`);
    }
    if (estilo === 'pt' || estilo === 'pe') {
        if (/cantina/.test(n)) comprueba('la cantina de madera tiene su fuego (casi siempre)', fuegos >= N * 0.95, `${fuegos}/${N}`);
        else comprueba('estufa en algunas tiendas', fuegos > 0 && fuegos < N, `${fuegos}/${N}`);
        comprueba('ventanal con vistas en casi todas', vistas > N * 0.8, `${vistas}/${N}`);
    }
}
console.log('--- El kit ---');
for (const [estilo, lista, sl, carpeta, pre] of [['pb', I.PALETAS, I.SUELOS, 'pueblo', 'pbi_'], ['pt', I.PALETAS_TEMPLADO, I.SUELOS_TEMPLADO, 'pueblo_templado', 'pti_'],
    ['pe', I.PALETAS_EXOTICO, I.SUELOS_EXOTICO, 'pueblo_exotico', 'pei_']]) {
    comprueba(`salen todas las paletas (${pre})`, paletas[estilo].size === lista.length, [...paletas[estilo]].join(', '));
    comprueba(`salen los tres suelos (${pre})`, suelos[estilo].size === sl.length, [...suelos[estilo]].join(', '));
    const mias = [...usadas, ...suelos[estilo]].filter((n) => n.startsWith(pre));
    const faltan = mias.filter((n) => !fs.existsSync(path.join(__dirname, '..', '..', 'client', 'assets', carpeta, n + '.glb')));
    comprueba(`cada pieza usada tiene su glb (${pre})`, faltan.length === 0, faltan.join(', ') || `${mias.length} piezas`);
    const sinUsar = Object.keys(KIT.huellas).filter((n) => n.startsWith(pre) && !usadas.has(n) && !suelos[estilo].has(n));
    comprueba(`se usan todas las piezas del kit (${pre})`, sinUsar.length === 0, sinUsar.join(', '));
}
const ten = KIT.interior.tenibles;
comprueba('los kits de interior juntos (tenibles de pbi_, pti_ y pei_)', ['pbi_', 'pti_', 'pei_'].every((q) => ten.some((t) => t.startsWith(q))), `${ten.length}`);

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
