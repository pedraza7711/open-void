/**
 * LA BASE PARA EL MULTIJUGADOR: lo que tiene que estar bien ANTES de que haya
 * comercio entre jugadores.
 *
 *  1. El s_world_state no reparte la cartera ni la bodega de los demas: cada
 *     uno recibe su propia nave entera y las ajenas sin CAMPOS_PRIVADOS.
 *  2. Las contraseñas se guardan con hash, y una vieja en claro se convierte.
 *  3. Entrar dos veces con el mismo piloto cierra la sesion anterior.
 */
const WebSocket = require('ws');
const assert = require('assert');
const fs = require('fs');
const os = require('os');
const path = require('path');

const Persist = require('../persistence.js');
const { CAMPOS_PRIVADOS } = require('../juego/bucle.js');

const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function cliente(url, nombre, clave, token) {
    const ws = new WebSocket(url);
    const c = { ws, id: '', mensajes: [], ultimoEstado: null, cerrado: false };
    ws.on('message', (raw) => {
        const m = JSON.parse(raw);
        if (m.type === 's_init') c.id = m.playerId;
        if (m.type === 's_world_state') c.ultimoEstado = m;
        else c.mensajes.push(m);
    });
    ws.on('close', () => { c.cerrado = true; });
    c.listo = new Promise((res) => ws.on('open', () => {
        ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave, token }));
        res();
    }));
    return c;
}

async function prueba() {
    // --- 2a. El hash, sin servidor ---
    const h = Persist.claveHash('Secreta');
    assert(h.startsWith('scrypt$') && !h.includes('Secreta'), 'el hash no debe llevar la clave');
    assert(Persist.claveCoincide(h, 'Secreta'), 'la clave buena debe coincidir');
    assert(!Persist.claveCoincide(h, 'Otra'), 'la clave mala no debe coincidir');
    assert(Persist.claveCoincide('vieja', 'vieja'), 'una clave vieja en claro todavia vale');
    console.log('  ✅ hash scrypt: coincide la buena, no la mala, acepta las viejas');

    const datos = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_seguridad_'));
    const url = await require('./_servidor').prepara({ NAVES_DATA: datos });

    const a = cliente(url, 'Ana_Seg', 'ClaveAna', 'tok_seguridad_ana');
    const b = cliente(url, 'Beto_Seg', 'ClaveBeto', 'tok_seguridad_beto');
    await Promise.all([a.listo, b.listo]);
    await espera(1500);

    // --- 1. Lo privado no viaja a los demas ---
    assert(b.ultimoEstado, 'Beto debe recibir el estado del mundo');
    const anaVistaPorBeto = b.ultimoEstado.ships.find((s) => s.id === a.id);
    const betoVistoPorBeto = b.ultimoEstado.ships.find((s) => s.id === b.id);
    assert(anaVistaPorBeto, 'Beto debe ver la nave de Ana en el mismo sistema');
    for (const k of CAMPOS_PRIVADOS) {
        assert(!(k in anaVistaPorBeto), `Beto no debe ver "${k}" de Ana`);
    }
    assert('credits' in betoVistoPorBeto && 'cargoHold' in betoVistoPorBeto,
        'Beto si debe ver sus propios creditos y su bodega');
    assert(typeof anaVistaPorBeto.x === 'number' && anaVistaPorBeto.name === 'Ana_Seg',
        'lo publico de Ana (posicion, nombre) debe seguir llegando');
    console.log('  ✅ s_world_state: cada uno ve su cartera, no la de los demas');

    // --- 3. Una cuenta, una sesion ---
    const a2 = cliente(url, 'Ana_Seg', 'ClaveAna', 'tok_seguridad_ana');
    await a2.listo;
    await espera(1500);
    assert(a.mensajes.some((m) => m.type === 's_expulsado'), 'la sesion vieja debe recibir s_expulsado');
    assert(a.cerrado, 'la sesion vieja debe cerrarse');
    assert(a2.mensajes.some((m) => m.type === 's_auth_success'), 'la sesion nueva debe entrar');
    const anasEnElMundo = b.ultimoEstado.ships.filter((s) => s.name === 'Ana_Seg');
    assert.strictEqual(anasEnElMundo.length, 1, 'en el mundo debe quedar una sola Ana');
    console.log('  ✅ sesion duplicada: la vieja se cierra y queda una sola nave');

    // --- 2b. En disco, con hash ---
    const jugadores = JSON.parse(fs.readFileSync(path.join(datos, 'players.json'), 'utf8')).jugadores;
    for (const [tok, f] of Object.entries(jugadores)) {
        assert(f.password && f.password.startsWith('scrypt$'), `la clave de ${tok} debe ir con hash`);
        assert(!f.password.includes('ClaveAna') && !f.password.includes('ClaveBeto'),
            'ninguna clave en claro en players.json');
    }
    console.log('  ✅ players.json: todas las claves con hash');

    // Y la clave sigue valiendo tras el guardado de la expulsion.
    const a3 = cliente(url, 'Ana_Seg', 'ClaveAna', 'tok_seguridad_ana');
    await a3.listo;
    await espera(800);
    assert(a3.mensajes.some((m) => m.type === 's_auth_success'), 'la clave debe seguir valiendo');
    console.log('  ✅ la clave sobrevive al guardado');

    console.log('\nSEGURIDAD MULTIJUGADOR: OK');
    process.exit(0);
}

prueba().catch((e) => { console.error('❌ PRUEBA FALLIDA:', e); process.exit(1); });
