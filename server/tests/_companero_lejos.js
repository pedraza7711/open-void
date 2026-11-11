/**
 * UNA COMPAÑERA DE ESCUADRON EN OTRO SISTEMA
 *
 * Lo lanza carga_cliente_real.js con ESCUADRON=1: "Kira" entra en el sistema
 * donde la sembraron (Amamake), acepta cualquier invitacion a escuadron,
 * se hace amiga del piloto de la prueba y habla por el canal del escuadron.
 * Para ver en el juego real la lista y el mapa F4 con alguien lejos.
 *
 *     node _companero_lejos.js <url> <nombre>
 */
const WebSocket = require('ws');
const url = process.argv[2];
const nombre = process.argv[3] || 'Kira';
const destino = process.env.PILOTO || 'PilotoCarga';
const ws = new WebSocket(url);
const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
let habla = false;

ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_grupo_invitacion') setTimeout(() => manda({ type: 'c_grupo_responder', si: true }), 500);
    if (m.type === 's_grupo' && m.grupo && !habla && m.grupo.miembros.some((x) => x.nombre === destino)) {
        habla = true;
        setTimeout(() => manda({ type: 'c_chat', canal: 'grupo', texto: 'Aquí Kira, desde Amamake. El iridio está a 30 la unidad.' }), 3000);
    }
});
setTimeout(() => manda({ type: 'c_amigo', nombre: destino, si: true }), 3000);
// Que no la echen por inactiva: un mando en cero de vez en cuando.
setInterval(() => manda({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, throttle: 0, lift: 0, strafe: 0 }), 1000);
