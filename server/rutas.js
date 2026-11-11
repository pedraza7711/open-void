/**
 * Donde guarda el servidor lo que tiene que sobrevivir a un reinicio.
 *
 * Por defecto `server/data`. La variable NAVES_DATA la cambia, y existe
 * por los bancos de extremo a extremo: levantan un servidor de verdad, y
 * si ese servidor comparte carpeta con el del juego se pisan -las cartas
 * del buzon las lee el primero que llega, y los dos reescriben
 * eventos.json-. Ya se perdieron eventos de la partida del piloto por un
 * banco que apartaba y reponia archivos a mano con el juego en marcha.
 * Con una carpeta propia no hay nada que apartar ni que reponer.
 */
const path = require('path');

const DATA = process.env.NAVES_DATA
    ? path.resolve(process.env.NAVES_DATA)
    : path.join(__dirname, 'data');

module.exports = { DATA };
