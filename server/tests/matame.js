// MATAME: un atacante de mentira, para poder probar la muerte jugando solo.
//
//     node server/tests/matame.js
//
// Hoy no hay forma de morir jugando en solitario: los NPC no tienen
// conducta -no fijan objetivo ni disparan- y no existe daño por choque,
// asi que el unico daño del juego sale de que OTRO JUGADOR te dispare.
//
// Esto se conecta al servidor como un jugador mas, busca tu nave, se
// acerca y te dispara hasta matarte. Sirve para ver la pantalla de muerte
// y la reaparicion sin necesitar a otra persona.
//
// Mientras el punto 7 del ROADMAP (IA de NPCs) no exista, esta es la
// unica manera de probar el punto 1 desde dentro del juego.

const WebSocket = require('E:/naves mmo/server/node_modules/ws');

const URL = 'ws://127.0.0.1:8080';
// Un poco por dentro del alcance del arma (weaponRange = 200), para no
// estar entrando y saliendo de rango con el movimiento de la victima.
const RANGO_DISPARO = 180.0;

const ws = new WebSocket(URL);
let yo = null;
let victimaId = null;
let disparando = false;
let ticks = 0;

const manda = (o) => ws.send(JSON.stringify(o));
const dist = (a, b) => Math.hypot(a.x - b.x, a.y - b.y, a.z - b.z);

ws.on('open', () => console.log('conectado como atacante'));

ws.on('message', (raw) => {
    const d = JSON.parse(raw);

    if (d.type === 's_init') {
        yo = d.playerId;
        ws.send(JSON.stringify({ type: 'c_armamento', on: true }));
        console.log('soy ' + yo + '. Buscando a alguien a quien disparar...');
        return;
    }
    if (d.type !== 's_world_state') return;
    ticks++;

    const mia = d.ships.find((s) => s.id === yo);
    if (!mia) return;

    // La victima es el otro jugador: ni yo, ni NPC, ni asteroide, ni
    // estacion, ni planeta, ni puerta.
    if (!victimaId) {
        const cand = d.ships.find((s) =>
            s.id !== yo && s.entityType === 'ship' && !s.name.includes('Pirata')
            && !s.name.includes('Drone') && !s.name.includes('Defensor'));
        if (!cand) {
            if (ticks % 30 === 0) {
                console.log('  no veo a nadie. ¿Esta el juego abierto y en este sector?');
            }
            return;
        }
        victimaId = cand.id;
        console.log('objetivo: ' + cand.name + ' (' + victimaId + ')');
        // Acercarse: el atacante aparece cerca del origen y la victima
        // puede estar en cualquier parte del sistema.
        manda({ type: 'c_approach', targetId: victimaId });
    }

    const victima = d.ships.find((s) => s.id === victimaId);
    if (!victima) {
        // Ha muerto o ha cambiado de sector: dejar de disparar y esperar.
        if (disparando) {
            manda({ type: 'c_fire_weapon' });
            manda({ type: 'c_unlock_target' });
            disparando = false;
            console.log('objetivo fuera de vista. Fin.');
            setTimeout(() => process.exit(0), 500);
        }
        return;
    }

    const d3 = dist(mia, victima);

    if (!disparando) {
        if (d3 <= RANGO_DISPARO) {
            manda({ type: 'c_lock_target', targetId: victimaId });
            manda({ type: 'c_fire_weapon' });
            disparando = true;
            console.log('a ' + d3.toFixed(0) + ' unidades. FUEGO.');
        } else if (ticks % 20 === 0) {
            console.log('  acercandome... ' + d3.toFixed(0) + ' unidades');
            // Reinsistir: si la victima se mueve, la orden de aproximacion
            // se queda apuntando a donde estaba.
            manda({ type: 'c_approach', targetId: victimaId });
        }
        return;
    }

    if (ticks % 10 === 0) {
        console.log('  escudo ' + Math.round(victima.shield)
            + '  blindaje ' + Math.round(victima.armor)
            + '  casco ' + Math.round(victima.hull)
            + '   (' + d3.toFixed(0) + ' u)');
    }

    // Si se aleja, volver a perseguirla en vez de disparar al vacio.
    if (d3 > RANGO_DISPARO * 1.15) {
        manda({ type: 'c_approach', targetId: victimaId });
    }
});

ws.on('error', (e) => {
    console.log('error: ' + e.message);
    console.log('¿esta el servidor levantado? node server/server.js');
    process.exit(1);
});
