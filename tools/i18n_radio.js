/**
 * Frases con huecos escritas a mano en ingles: server/i18n/en/_<grupo>_fuente*.json
 * llevan los huecos por nombre ({ciudad}, {recurso}...) para que se lean
 * bien; aqui se pasan a plantillas {{0}}, {{1}}... (las que entienden
 * server/idioma.js y client/scripts/Idioma.gd).
 *
 *   radio      -> server/i18n/en/radio.json (la emision: guiones.js y director.js)
 *   viajeros   -> server/i18n/en/viajeros.json y client/i18n/en/servidor_viajeros.json
 *                 (los subtitulos los traduce el cliente; las voces, viajeros_voces/genera.js)
 *
 * El ingles puede no usar un hueco ({Son} de la hora) o usarlo con otra
 * mayuscula ({Creditos} -> {creditos}): se casa sin mirar mayusculas.
 *
 *   node tools/i18n_radio.js
 */
'use strict';
const fs = require('fs');
const path = require('path');

const RAIZ = path.join(__dirname, '..');
const dir = path.join(RAIZ, 'server', 'i18n', 'en');
const GRUPOS = [
    ['radio', ['server/i18n/en/radio.json']],
    ['viajeros', ['server/i18n/en/viajeros.json', 'client/i18n/en/servidor_viajeros.json']],
];

for (const [grupo, salidas] of GRUPOS) {
    const fuente = {};
    for (const f of fs.readdirSync(dir).filter((x) => x.startsWith('_' + grupo + '_fuente') && x.endsWith('.json'))) {
        Object.assign(fuente, JSON.parse(fs.readFileSync(path.join(dir, f), 'utf8')));
    }
    const out = {};
    let mal = 0;
    for (const es in fuente) {
        const en = fuente[es].trim();
        const nombres = [];
        const clave = es.trim().replace(/\{(\w+)\}/g, (m, k) => { nombres.push(k); return '{{' + (nombres.length - 1) + '}}'; });
        const valor = en.replace(/\{(\w+)\}/g, (m, k) => {
            let i = nombres.indexOf(k);
            if (i < 0) i = nombres.findIndex((n) => n.toLowerCase() === k.toLowerCase());
            if (i < 0) { console.log('HUECO QUE NO ESTA en «' + es + '»: ' + k); mal++; return m; }
            return '{{' + i + '}}';
        });
        out[clave] = valor;
    }
    const texto = JSON.stringify(out, null, '\t') + '\n';
    for (const s of salidas) fs.writeFileSync(path.join(RAIZ, s), texto);
    console.log(grupo + ': ' + Object.keys(out).length + ' frases' + (mal ? ', ' + mal + ' huecos mal' : ''));
}
