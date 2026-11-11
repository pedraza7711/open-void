/**
 * CATALOGO DE ROPA DEL SERVIDOR
 *
 *     node tools/genera_catalogo_ropa.js
 *
 * Lee el catalogo que exporta el generador del personaje
 * (client/personaje/exportados/catalogo.json) y escribe
 * server/catalogo_ropa.json: cada prenda por su id LOGICA (la misma para los
 * dos cuerpos, p. ej. "Piloto_Casco"), con su hueco, su conjunto, en que
 * cuerpos existe y su precio; y cada conjunto con sus piezas y su precio (la
 * suma de las piezas con descuento).
 *
 * El precio de una prenda: una base segun el hueco (una pechera vale mas que
 * unos guantes) que sube con el detalle de la malla (los triangulos: una
 * armadura trabajada cuesta mas que un mono). Redondeado a 5.
 *
 * La ropa basica (interior, cejas, pelo, vello) no se vende: la lleva todo el
 * mundo y no entra en el catalogo.
 */
const fs = require('fs');
const path = require('path');

const RAIZ = path.join(__dirname, '..');
const ORIGEN = path.join(RAIZ, 'client', 'personaje', 'exportados', 'catalogo.json');
const DESTINO = path.join(RAIZ, 'server', 'catalogo_ropa.json');

const BASE_HUECO = {
    Cabeza: 90, Cara: 60, Cuello: 40, Torso: 70, Chaqueta: 120, Pechera: 160,
    Hombreras: 110, Brazales: 70, Manos: 50, Cintura: 40, Faldon: 60, Piernas: 80,
    Musleras: 60, Rodilleras: 50, Grebas: 70, Pies: 80, Espalda: 100, Capa: 140,
};
const DESCUENTO_CONJUNTO = 0.75;
// El traje con el que empieza todo piloto.
const KIT = 'Piloto';

const cat = JSON.parse(fs.readFileSync(ORIGEN, 'utf8'));
const redondea = (v) => Math.max(10, Math.round(v / 5) * 5);

const piezas = {};
for (const p of cat.prendas) {
    if (!p.conjunto || !BASE_HUECO[p.slot]) continue;
    const ya = piezas[p.id];
    const tri = p.triangulos || 0;
    if (ya) {
        if (!ya.cuerpos.includes(p.cuerpo)) ya.cuerpos.push(p.cuerpo);
        ya._tri = Math.max(ya._tri, tri);
        continue;
    }
    piezas[p.id] = { slot: p.slot, conjunto: p.conjunto, cuerpos: [p.cuerpo], _tri: tri };
}
for (const [id, p] of Object.entries(piezas)) {
    p.precio = redondea(BASE_HUECO[p.slot] * (1 + p._tri / 4000));
    p.nombre = id.replace(new RegExp('^' + p.conjunto + '_'), '').replace(/_/g, ' ');
    delete p._tri;
}

const conjuntos = {};
for (const [nombre, porCuerpo] of Object.entries(cat.conjuntos)) {
    const ids = (porCuerpo.Masculino || porCuerpo.Femenino || []).filter((id) => piezas[id]);
    if (ids.length === 0) continue;
    const suma = ids.reduce((s, id) => s + piezas[id].precio, 0);
    conjuntos[nombre] = { piezas: ids, precio: nombre === KIT ? 0 : redondea(suma * DESCUENTO_CONJUNTO) };
}

fs.writeFileSync(DESTINO, JSON.stringify({ kit: KIT, descuento: DESCUENTO_CONJUNTO, piezas, conjuntos }, null, 0));
const precios = Object.values(piezas).map((p) => p.precio).sort((a, b) => a - b);
const cps = Object.values(conjuntos).map((c) => c.precio).sort((a, b) => a - b);
console.log(`[ROPA] ${Object.keys(piezas).length} prendas (de ${precios[0]} a ${precios[precios.length - 1]}, mediana ${precios[precios.length >> 1]}), `
    + `${Object.keys(conjuntos).length} conjuntos (de ${cps[1]} a ${cps[cps.length - 1]}) -> ${DESTINO}`);
