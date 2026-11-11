// Escribe la "foto" de la generacion de sistemas: definicion completa (con
// los planetas expandidos por la receta) de los visitados de data/galaxia.json
// y de una muestra fija de celdas. La usa tests/galaxia_visitados.js.
//     node server/tests/_foto_galaxia.js <salida.json>
const G = require('../galaxia');
const Receta = require('../receta_planeta');
function foto(id) {
    const def = G.definicion(id);
    if (!def) return null;
    for (const e of def.entities) if (e.type === 'planet') Receta.expande(e);
    return def;
}
const visitados = G.visitados();
const muestra = [];
for (let x = -30; x < 30 && muestra.length < 600; x++)
    for (let y = -30; y < 30 && muestra.length < 600; y++) {
        const e = G.estrella(x, y);
        if (e && !e.nucleo && !visitados.includes(e.id)) muestra.push(e.id);
    }
const out = { visitados: {}, muestra: {}, gas: {} };
for (const id of visitados) out.visitados[id] = foto(id);
for (const id of muestra) { out.muestra[id] = foto(id); out.gas[id] = G.tieneGaseoso(id); }
require('fs').writeFileSync(process.argv[2], JSON.stringify(out));
console.log(`${visitados.length} visitados, ${muestra.length} de muestra`);
