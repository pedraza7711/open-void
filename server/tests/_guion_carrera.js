/**
 * UNA CARRERA DE SPEEDERS PARA EL TRAILER (client/tests/trailer.gd, ESCENA=carrera)
 *
 * Corre con el código de verdad (server/carreras_juego.js, sin servidor: un ctx de mentira) una
 * carrera de exhibición de los de la casa en un circuito: parrilla, semáforo, salida y unos
 * segundos de carrera. Devuelve lo que el servidor habría mandado al sistema (s_carrera_estado
 * cada 0,2 s y s_carrera_evento) como GUION de la animática: señales de NetworkManager a su
 * segundo. El cliente pinta a los de la casa con eso (CircuitoCarreras._pilotos), y trailer.gd
 * pone las cámaras con su distancia recorrida y su lado (CircuitoCarreras.en_pista).
 *
 *   const r = require('./_guion_carrera').simula(c, planeta, { tras_verde: 40 });
 *   // r = { guion: [{t, senal, d}], verde: s, pilotos: [[t, [[id, d, lat, v, pos], ...]], ...] }
 */
const Mundo = require('../carreras_mundo');

function simula(c, planeta, opciones = {}) {
    const ahora0 = 2_000_000_000_000;
    const DT = 100;
    const mensajes = [];
    let t = ahora0;
    // Sin el setInterval de arranca(): el tick lo damos aquí, con nuestra hora.
    const si = global.setInterval;
    global.setInterval = () => 0;
    const Carreras = require('../carreras_juego');
    const piloto = { id: 'trailer', token: 'x', systemId: planeta.systemId, entityType: 'ship',
        x: planeta.x + c.nx * (planeta.radius + 20), y: planeta.y + c.ny * (planeta.radius + 20), z: planeta.z + c.nz * (planeta.radius + 20) };
    const ctx = {
        ships: new Map([[planeta.id, Object.assign({ entityType: 'planet', circuitos: [c] }, planeta)], ['trailer', piloto]]),
        broadcastEventToSystem: (_sis, m) => mensajes.push({ t: (t - ahora0) / 1000, m: JSON.parse(JSON.stringify(m)) }),
        sendToPlayer: () => {},
    };
    Carreras.arranca(ctx);
    global.setInterval = si;
    Mundo.adopta(planeta.id, { circuitos: [c] });
    Carreras._ultimaVez.set(c.id, ahora0 - 1e9);
    const realNow = Date.now;
    Date.now = () => t;
    let verde = -1;
    try {
        Carreras.tick(t);
        const ses = Carreras._sesiones.get(c.id);
        if (!ses) throw new Error('no se abre la carrera de exhibición en ' + c.id);
        // Sin esperar la inscripción: a la parrilla enseguida (5 s de semáforo).
        ses.plazo = t + (opciones.antes_s || 1) * 1000;
        const fin = (opciones.antes_s || 1) + 5 + (opciones.tras_verde || 40);
        while ((t - ahora0) / 1000 < fin) {
            t += DT;
            Carreras.tick(t);
            if (verde < 0 && ses.verde && t >= ses.verde) verde = (ses.verde - ahora0) / 1000;
        }
    } finally {
        Date.now = realNow;
    }
    const guion = [];
    const pilotos = [];
    for (const { t: tt, m } of mensajes) {
        const senal = m.type === 's_carrera_estado' ? 'carrera_estado' : m.type === 's_carrera_evento' ? 'carrera_evento' : '';
        if (!senal) continue;
        guion.push({ t: +tt.toFixed(2), senal, d: m });
        if (senal === 'carrera_estado') pilotos.push([+tt.toFixed(2), m.pilotos.map((p) => [p[0], p[3], p[4], p[5], p[7]])]);
    }
    return { guion, pilotos, verde, duracion: (t - ahora0) / 1000 };
}

module.exports = { simula };
