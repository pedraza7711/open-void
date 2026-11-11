'use strict';
// Escribe el plano de un pueblo TEMPLADO de verdad (un puesto de un planeta generado, con su
// relieve y su agua) y la rejilla del terreno, para verlo en Blender sin arrancar el juego
// (tools/blender_pueblo_templado_vista.py).
//
//   node server/tests/pueblo_templado_prueba.js <salida.json> [bosque|costa|ladera] [n-esimo]
//
// Busca entre las recetas templadas el n-esimo puesto (0 = el primero) cuyo pueblo salga de esa
// manera.

const fs = require('fs');
const Receta = require('../receta_planeta');
const Puestos = require('../puestos');

const salida = process.argv[2] || 'pueblo_templado.json';
const quiere = process.argv[3] || 'bosque';
let nEsimo = Number(process.argv[4] || 0);

let hallado = null;
for (let s = 1; s < 400 && !hallado; s++) {
    const sem = s * 7919 + 3;
    if (Receta.receta(sem).familia !== 'templado') continue;
    const pl = Receta.expande({ id: 'planet_prueba_' + s, receta: sem });
    pl.x = 0; pl.y = 0; pl.z = 0; pl.cities = [];
    for (const p of Puestos.generaPuestos(pl, [], [], [])) {
        if (p.estilo !== 'templado') continue;
        const plano = Puestos.planoDe(p);
        if (plano.manera !== quiere) continue;
        if (nEsimo-- > 0) continue;
        hallado = { p, plano, sem };
        break;
    }
}
if (!hallado) throw new Error('no hay pueblo ' + quiere);
const { p, plano, sem } = hallado;
const suelo = Puestos._sueloPueblo(p);
const agua = Puestos._aguaPueblo(p);
const paso = 2.0, n = 130;
const alturas = [], aguas = [];
for (let j = 0; j <= n; j++) {
    const fa = [], fw = [];
    for (let i = 0; i <= n; i++) {
        const x = -n * paso / 2 + i * paso, z = -n * paso / 2 + j * paso;
        const s = suelo(x, z), w = agua(x, z);
        // el suelo de verdad bajo el agua (suelo() da la lamina del agua)
        fa.push(+(w > 0 ? s - w : s).toFixed(3));
        fw.push(+w.toFixed(2));
    }
    alturas.push(fa);
    aguas.push(fw);
}
fs.writeFileSync(salida, JSON.stringify({ plano, rejilla: { paso, n, alturas, aguas } }));
console.log(`${quiere}: receta ${sem}, ${p.id} (${p.tipo}): ${plano.piezas.length} piezas -> ${salida}`);
