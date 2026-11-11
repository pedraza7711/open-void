const WebSocket = require('ws');
const assert = require('assert');

console.log('=== TEST UNITARIO: ITEM 3 ROADMAP (AUTENTICACIÓN Y LOGIN CON CONTRASEÑA) ===');

let WS_URL = 'ws://localhost:8080';  // o el del servidor propio: ver _servidor.js

async function runTest() {
    // 1. Registro de nuevo comandante
    console.log('[TEST 1] Registrando comandante "Piloto_Prueba"...');
    const ws1 = new WebSocket(WS_URL);
    await new Promise((resolve) => ws1.on('open', resolve));

    let authResult1 = null;
    ws1.on('message', (raw) => {
        const msg = JSON.parse(raw);
        if (msg.type === 's_auth_success') {
            authResult1 = msg;
        }
    });

    ws1.send(JSON.stringify({
        type: 'c_auth',
        name: 'Piloto_Prueba',
        password: 'ClaveSecreta123',
        token: 'tok_prueba_12345'
    }));

    await new Promise((r) => setTimeout(r, 600));
    assert(authResult1 !== null, 'El servidor debió responder s_auth_success para el nuevo usuario');
    assert.strictEqual(authResult1.name, 'Piloto_Prueba');
    console.log('  ✅ Registro exitoso. Token recibido:', authResult1.token);
    ws1.close();

    await new Promise((r) => setTimeout(r, 500));

    // 2. Intento de Login con Contraseña Incorrecta
    console.log('[TEST 2] Intentando login con contraseña INCORRECTA...');
    const ws2 = new WebSocket(WS_URL);
    await new Promise((resolve) => ws2.on('open', resolve));

    let authFail = null;
    ws2.on('message', (raw) => {
        const msg = JSON.parse(raw);
        if (msg.type === 's_auth_failed') {
            authFail = msg;
        }
    });

    ws2.send(JSON.stringify({
        type: 'c_auth',
        name: 'Piloto_Prueba',
        password: 'PasswordEquivocado',
        token: 'tok_prueba_12345'
    }));

    await new Promise((r) => setTimeout(r, 600));
    assert(authFail !== null, 'El servidor debió enviar s_auth_failed al usar contraseña errónea');
    console.log('  ✅ Autenticación rechazada correctamente:', authFail.reason);
    ws2.close();

    await new Promise((r) => setTimeout(r, 500));

    // 3. Re-login con Contraseña CORRECTA
    console.log('[TEST 3] Re-login con contraseña CORRECTA...');
    const ws3 = new WebSocket(WS_URL);
    await new Promise((resolve) => ws3.on('open', resolve));

    let authResult3 = null;
    ws3.on('message', (raw) => {
        const msg = JSON.parse(raw);
        if (msg.type === 's_auth_success') {
            authResult3 = msg;
        }
    });

    ws3.send(JSON.stringify({
        type: 'c_auth',
        name: 'Piloto_Prueba',
        password: 'ClaveSecreta123',
        token: 'tok_prueba_12345'
    }));

    await new Promise((r) => setTimeout(r, 600));
    assert(authResult3 !== null, 'El servidor debió permitir el acceso con la clave correcta');
    assert.strictEqual(authResult3.name, 'Piloto_Prueba');
    console.log('  ✅ Re-login exitoso para Piloto_Prueba!');
    ws3.close();

    console.log('\n🎉 ¡TODAS LAS PRUEBAS DE AUTENTICACIÓN Y PERSISTENCIA DE LOGIN PASARON EXITOSAMENTE!');
    process.exit(0);
}

require('./_servidor').prepara().then((u) => { WS_URL = u; return runTest(); }).catch((err) => {
    console.error('❌ PRUEBA FALLIDA:', err);
    process.exit(1);
});
