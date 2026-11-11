// Muerte y reaparicion del jugador. Se ejecuta con el servidor levantado:
//     node server/tests/muerte.js
//
// El fallo que persigue este banco es concreto y era permanente: con el
// casco a cero, la nave del jugador quedaba marcada isDestroyed y el bucle
// del tick la saltaba para siempre. No se movia, no recibia estado y
// ningun comando surtia efecto. La unica salida era reconectar, y al
// reconectar se borraba todo. El respawn del NPC estaba escrito como caso
// particular; el del jugador no existia.
//
// Por eso la comprobacion que de verdad importa no es "recibo el mensaje
// de reaparicion" sino LA ULTIMA: que despues de morir la nave vuelve a
// obedecer. Un mensaje se puede mandar y dejar la nave igual de muerta.

const WebSocket = require('E:/naves mmo/server/node_modules/ws');

let URL = 'ws://127.0.0.1:8080';  // o el del servidor propio: ver _servidor.js
let fallos = 0;

function comprueba(nombre, cond, detalle) {
    if (cond) {
        console.log('  OK   ' + nombre);
    } else {
        console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : ''));
        fallos++;
    }
}

function conecta(etiqueta) {
    return new Promise((resolve) => {
        const ws = new WebSocket(URL);
        const estado = { ws, id: null, etiqueta, ultimo: null, muerte: null, respawn: null };
        ws.on('message', (raw) => {
            const d = JSON.parse(raw);
            if (d.type === 's_init') {
                estado.id = d.playerId;
                // Con las armas armadas, o el atacante no dispara.
                ws.send(JSON.stringify({ type: 'c_armamento', on: true }));
                resolve(estado);
            } else if (d.type === 's_world_state') {
                estado.mundo = d.ships;
                const mia = d.ships.find((s) => s.id === estado.id);
                if (mia) estado.ultimo = mia;
            } else if (d.type === 's_you_died') {
                estado.muerte = d;
            } else if (d.type === 's_respawn') {
                estado.respawn = d;
            }
        });
        ws.on('error', (e) => { console.log('error de red: ' + e.message); process.exit(1); });
    });
}

const manda = (c, o) => c.ws.send(JSON.stringify(o));
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

async function esperaA(cond, limiteMs, queEsperaba) {
    const t0 = Date.now();
    while (Date.now() - t0 < limiteMs) {
        if (cond()) return true;
        await espera(100);
    }
    console.log('  (agotado el tiempo esperando: ' + queEsperaba + ')');
    return false;
}

function dist(a, b) {
    return Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);
}

// Le da gas y mira si se mueve. Es LA comprobacion del punto: el fallo
// no era cosmetico, la nave quedaba fuera del bucle del tick y ningun
// comando surtia efecto.
async function compruebaQueObedece(cliente, nota) {
    console.log('');
    console.log('--- Lo que de verdad estaba roto: obedece? ---');
    const partida = cliente.ultimo
        ? { x: cliente.ultimo.x, y: cliente.ultimo.y, z: cliente.ultimo.z }
        : null;
    if (!partida) {
        comprueba('la nave responde a los mandos despues de morir', false,
            'ni siquiera aparece en el estado del mundo');
        return;
    }
    const pulso = setInterval(() => {
        manda(cliente, { type: 'c_flight_input',
            yaw: 0, pitch: 0, roll: 0, throttle: 1, lift: 0 });
    }, 50);
    const seMovio = await esperaA(
        () => cliente.ultimo && dist(cliente.ultimo, partida) > 20.0,
        12000, 'que la nave se mueva');
    clearInterval(pulso);
    manda(cliente, { type: 'c_flight_release' });
    comprueba('la nave responde a los mandos despues de morir', seMovio,
        seMovio ? '' : 'se quedo clavada' + (nota ? ' (' + nota + ')' : ''));
}


async function main() {
    const victima = await conecta('victima');
    const atacante = await conecta('atacante');
    console.log('conectados: victima=' + victima.id + '  atacante=' + atacante.id);

    await esperaA(() => victima.ultimo && atacante.ultimo, 5000, 'primer estado');

    const antes = { x: victima.ultimo.x, y: victima.ultimo.y, z: victima.ultimo.z };
    const estacion = (victima.mundo || []).find((s) => s.entityType === 'station');
    comprueba('hay una estacion en el sistema', !!estacion);

    console.log('');
    console.log('--- Matando a la victima ---');
    manda(atacante, { type: 'c_lock_target', targetId: victima.id });
    await espera(300);
    manda(atacante, { type: 'c_fire_weapon' });

    // 300 puntos entre escudo, blindaje y casco, 18 por disparo cada
    // segundo, y el escudo regenera 3/s: unos 20 segundos.
    const murio = await esperaA(() => victima.muerte !== null, 45000, 's_you_died');
    comprueba('la victima recibe el aviso de muerte', murio);
    if (murio) {
        console.log('    "' + victima.muerte.killerName + '" en '
            + victima.muerte.seconds + ' s');
        comprueba('el aviso dice quien la mato', !!victima.muerte.killerName);
        comprueba('y cuanto falta para volver', victima.muerte.seconds > 0);
    }
    // Que deje de disparar, o remata a la victima nada mas reaparecer.
    manda(atacante, { type: 'c_fire_weapon' });
    manda(atacante, { type: 'c_unlock_target' });

    console.log('');
    console.log('--- Reaparicion ---');
    const volvio = await esperaA(() => victima.respawn !== null, 20000, 's_respawn');
    comprueba('la victima reaparece sola, sin reconectar', volvio);
    if (!volvio) {
        // Sin reaparicion no hay nada mas que medir, pero SI conviene
        // enseñar el sintoma de verdad: la nave sigue ahi y no obedece.
        // Un banco que solo dijera 'falta un mensaje' no describiria el
        // fallo que se esta persiguiendo.
        await compruebaQueObedece(victima, 'seguia muerta');
        console.log('');
        console.log(fallos + ' COMPROBACIONES FALLIDAS');
        victima.ws.close();
        atacante.ws.close();
        process.exit(1);
    }

    const r = victima.respawn;
    console.log('    en ' + r.stationName + '  casco ' + r.hull + '  blindaje ' + r.armor);

    // Vuelve a estar en el estado del mundo: mientras isDestroyed sea
    // cierto, el bucle del tick la salta y no sale en el worldUpdate.
    victima.ultimo = null;
    const enElMundo = await esperaA(() => victima.ultimo !== null, 5000, 'volver al worldUpdate');
    comprueba('vuelve a aparecer en el estado del mundo', enElMundo);

    if (estacion && enElMundo) {
        const d = dist(victima.ultimo, estacion);
        console.log('    distancia a la estacion: ' + d.toFixed(1));
        comprueba('reaparece junto a la estacion de su sistema', d < 60,
            d.toFixed(1) + ' unidades');
        comprueba('y no donde la mataron', dist(victima.ultimo, antes) > 1.0);
    }

    const v = victima.ultimo;
    comprueba('el escudo vuelve entero', v.shield >= 99, 'escudo ' + v.shield);
    comprueba('el casco vuelve TOCADO, no nuevo', v.hull > 0 && v.hull < 100,
        'casco ' + v.hull);
    comprueba('el blindaje tambien', v.armor > 0 && v.armor < 100,
        'blindaje ' + v.armor);
    comprueba('no queda minando ni navegando de antes',
        !v.isMining && !v.isNavigating && !v.isWarping && !v.isLanded);

    await compruebaQueObedece(victima, '');

    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' COMPROBACIONES FALLIDAS');
    victima.ws.close();
    atacante.ws.close();
    process.exit(fallos === 0 ? 0 : 1);
}

require('./_servidor').prepara().then((u) => { URL = u; return main(); })
    .catch((e) => { console.log('ERROR: ' + e.message); process.exit(1); });
