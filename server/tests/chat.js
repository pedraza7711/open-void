/**
 * EL CHAT, SIN SERVIDOR: filtro, limites de frecuencia y lo que se guarda.
 * El extremo a extremo (canales, buzon offline, reinicio) esta en
 * chat_en_juego.js.
 */
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_chat_'));
const Chat = require('../chat.js');

let ok = 0;
function prueba(nombre, fn) { fn(); ok++; console.log('  OK  ' + nombre); }

console.log('--- Filtro ---');
prueba('un mensaje normal pasa tal cual', () => {
    assert.deepStrictEqual(Chat.limpia('Hola, ¿alguien va a Lirna?'), { ok: true, texto: 'Hola, ¿alguien va a Lirna?' });
});
prueba('vacio no', () => assert(!Chat.limpia('   ').ok));
prueba('se corta en LARGO_MAX', () => assert.strictEqual(Chat.limpia('a'.repeat(999)).texto.length, Chat.LARGO_MAX));
prueba('el insulto se tapa, el resto queda', () => {
    const r = Chat.limpia('vaya mierda de ruta');
    assert(r.ok && r.texto.startsWith('vaya ') && r.texto.endsWith(' de ruta') && !r.texto.includes('mierda'));
});
prueba('"computadora" no es un insulto', () => assert.strictEqual(Chat.limpia('mi computadora').texto, 'mi computadora'));
prueba('los enlaces se quitan', () => {
    assert.strictEqual(Chat.limpia('mira http://estafa.xyz/x ya').texto, 'mira [enlace] ya');
    assert.strictEqual(Chat.limpia('entra en www.algo.com').texto, 'entra en [enlace]');
});
prueba('gritar se baja', () => assert.strictEqual(Chat.limpia('VENDO IRIDIO BARATO').texto, 'Vendo iridio barato'));
prueba('sin saltos de linea', () => assert.strictEqual(Chat.limpia('a\nb\tc').texto, 'a b c'));

console.log('--- Frecuencia ---');
prueba('rafaga: RAFAGA mensajes y luego espera', () => {
    const l = new Chat.Limitador();
    for (let i = 0; i < Chat.RAFAGA; i++) { assert.strictEqual(l.espera('a', 'local', 1000 + i), 0); l.apunta('a', 'local', 1000 + i); }
    assert(l.espera('a', 'local', 1000 + Chat.RAFAGA) > 0);
    assert.strictEqual(l.espera('a', 'local', 1000 + Chat.RAFAGA_MS + 1), 0, 'se libera pasado RAFAGA_MS');
    assert.strictEqual(l.espera('b', 'local', 1000 + Chat.RAFAGA), 0, 'otro piloto no espera');
});
prueba('comercio: uno cada ESPERA_COMERCIO_MS', () => {
    const l = new Chat.Limitador();
    l.apunta('a', 'comercio', 0);
    assert(l.espera('a', 'comercio', 1000) > 0);
    assert.strictEqual(l.espera('a', 'local', 1000), 0, 'el local no se ve afectado');
    assert.strictEqual(l.espera('a', 'comercio', Chat.ESPERA_COMERCIO_MS), 0);
});

console.log('--- Almacen ---');
prueba('historial acotado y sobrevive a guardar y cargar', () => {
    const arch = path.join(process.env.NAVES_DATA, 'prueba_chat.json');
    const a = new Chat.Almacen(arch);
    for (let i = 0; i < Chat.HISTORIAL + 20; i++) a.anota('local:Jita', { de: 'x', texto: 'm' + i, t: i });
    a.anotaPrivado('tokA', { de: 'B', para: 'A', texto: 'hola', t: 5 });
    a.ignora('tokA', 'Pesado', true);
    a.guarda();
    const b = new Chat.Almacen(arch);
    b.carga();
    assert.strictEqual(b.canales['local:Jita'].length, Chat.HISTORIAL);
    assert.strictEqual(b.ultimos('local:Jita', 1)[0].texto, 'm' + (Chat.HISTORIAL + 19));
    assert.strictEqual(b.privadosDe('tokA')[0].texto, 'hola');
    assert(b.ignoraA('tokA', 'pesado'), 'ignorar no distingue mayusculas');
    b.ignora('tokA', 'pesado', false);
    assert(!b.ignoraA('tokA', 'Pesado'));
});

console.log('\nCHAT: ' + ok + ' pruebas OK');
