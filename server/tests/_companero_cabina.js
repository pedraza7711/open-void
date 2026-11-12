/**
 * UN VECINO EN SU CABINA, PARA VER AL PILOTO DE OTRO JUGADOR
 *
 * Lo lanza carga_cliente_real.js con VECINO=1: otra Freelancer flotando a tu
 * lado en el espacio del sistema de inicio, con su piloto haciendo cosas sin parar, como
 * las haria un jugador (ver server/piloto_visible.js):
 *   - mira alrededor (c_mirada): a un lado, al otro, arriba, abajo
 *   - mueve las palancas: alabeos cortos a un lado y al otro (la nave se
 *     mece un poco, pero no se va)
 *   - sube y baja el asiento (c_asiento)
 *   - pulsa botones de la placa lateral (c_pulsa)
 *
 *     node _companero_cabina.js <url> <nombre>
 */
const WebSocket = require('ws');
// El sistema de inicio y su planeta (_mundo.js): desde el wipe del 15/10/2026 no hay Jita.
const MUNDO = require('./_mundo');
const url = process.argv[2];
const nombre = process.argv[3] || 'Vecino';
const ws = new WebSocket(url);
const manda = (m) => { if (ws.readyState === 1) ws.send(JSON.stringify(m)); };
let listo = false;
let seq = 0;

ws.on('open', () => manda({ type: 'c_auth', name: nombre, password: 'BancoIFCS123' }));
ws.on('message', (b) => {
    let m;
    try { m = JSON.parse(b.toString()); } catch (e) { return; }
    if (m.type === 's_init') listo = true;
});

// La mirada: [segundos, guiñada, cabeceo].
const MIRADAS = [[3, 0, 0], [3, 1.1, 0.1], [2, 0, 0], [3, -1.3, 0.2], [2, 0, -0.5], [3, 0.6, 0.45], [2, 0, 0]];
const BOTONES = ['luces_cabina', 'faro', 'luces_trip', 'vision', 'luces_cabina', 'faro', 'luces_trip', 'vision'];
const t0 = Date.now();
let ultimaMirada = '';
let boton = 0;
let ultimoBoton = 0;
let ultimoAsiento = 0;
let asientoArriba = false;

setInterval(() => {
    if (!listo) return;
    const t = (Date.now() - t0) / 1000;
    // Palancas: un alabeo corto cada 4 s, alternando el lado; con un poco
    // de cabeceo. El resto del tiempo, sueltas (el IFCS la endereza).
    const fase = t % 4;
    const lado = Math.floor(t / 4) % 2 ? 1 : -1;
    const roll = fase < 0.6 ? 0.45 * lado : 0;
    const pitch = fase > 2 && fase < 2.5 ? 0.3 : 0;
    manda({ type: 'c_flight_input', yaw: 0, pitch, roll, throttle: 0, lift: 0, strafe: 0,
        boost: false, brake: false, seq: ++seq });
    // La mirada, en ciclo.
    const vuelta = MIRADAS.reduce((s, x) => s + x[0], 0);
    let tm = t % vuelta;
    for (const [dur, g, c] of MIRADAS) {
        if (tm < dur) {
            const k = g + ',' + c;
            if (k !== ultimaMirada) { ultimaMirada = k; manda({ type: 'c_mirada', g, c }); }
            break;
        }
        tm -= dur;
    }
    // Un boton cada 5 s.
    if (t - ultimoBoton > 5) {
        ultimoBoton = t;
        manda({ type: 'c_pulsa', id: BOTONES[boton++ % BOTONES.length] });
    }
    // El asiento: arriba y abajo cada 12 s.
    if (t - ultimoAsiento > 12) {
        ultimoAsiento = t;
        asientoArriba = !asientoArriba;
        manda({ type: 'c_asiento', y: asientoArriba ? 0.25 : 0, z: asientoArriba ? 0.1 : 0 });
    }
}, 33);

// CHARLA=1: ademas habla por el chat (server/chat.js), para ver el chat entre
// jugadores en el juego real (client/tests/chat_fotos.gd): un saludo por
// "cerca" (bocadillo sobre su nave), un anuncio en comercio y un privado al
// piloto de la prueba. Luego, una frase por "cerca" cada 6 s.
if (process.env.CHARLA) {
    const destino = process.env.PILOTO || 'PilotoCarga';
    const FRASES = ['¿Tú también esperas a la escolta?', 'Esa Freelancer tuya está más limpia que la mía.',
        'Dicen que en Amamake pagan bien el iridio.', 'Si vas a Lirna, avisa y vamos juntos.'];
    let n = 0;
    const chat = (canal, texto, para) => manda(Object.assign({ type: 'c_chat', canal, texto }, para ? { para } : {}));
    setTimeout(() => chat('cerca', '¡Buenas, piloto! Te veo desde aquí.'), 4000);
    setTimeout(() => chat('comercio', 'Vendo 40 m³ de iridio en la estación. Precio de amigo.'), 6000);
    setTimeout(() => chat('privado', 'Oye, te dejo la caja en el muelle 3. Ni una palabra a la torre.', destino), 8000);
    setTimeout(() => setInterval(() => chat('cerca', FRASES[n++ % FRASES.length]), 6000), 10000);
}

// ESCUADRON=1: ademas monta un escuadron (server/grupos.js), para verlo en
// el juego real (client/tests/escuadron_fotos.gd). Invita a "Kira" (que esta
// en otro sistema, _companero_lejos.js) y al piloto de la prueba hasta que
// entren; cuando entra este, le saluda por el canal del escuadron, le añade
// de amigo y pide formacion: el piloto de la prueba se pone solo en su V.
if (process.env.ESCUADRON) {
    const destino = process.env.PILOTO || 'PilotoCarga';
    let miembros = [];
    let saludado = false;
    ws.on('message', (b) => {
        let m;
        try { m = JSON.parse(b.toString()); } catch (e) { return; }
        if (m.type !== 's_grupo') return;
        miembros = m.grupo ? m.grupo.miembros.map((x) => x.nombre) : [];
        if (!saludado && miembros.includes(destino)) {
            saludado = true;
            setTimeout(() => manda({ type: 'c_chat', canal: 'grupo', texto: 'Bienvenido al escuadrón. Pegadito a mi cola.' }), 1500);
            setTimeout(() => manda({ type: 'c_amigo', nombre: destino, si: true }), 2500);
            setTimeout(() => manda({ type: 'c_grupo_formacion', si: true }), 4000);
        }
    });
    setInterval(() => {
        if (!listo) return;
        if (!miembros.includes('Kira')) manda({ type: 'c_grupo_invitar', nombre: 'Kira' });
        else if (!miembros.includes(destino)) manda({ type: 'c_grupo_invitar', nombre: destino });
    }, 4000);
}

// MISIONES=1: ademas pide escolta (server/escoltas.js) hasta el primer puesto
// que le ofrezca el tablon, para que el piloto de la prueba la acepte
// (client/tests/misiones_fotos.gd), y la vuelve a pedir si se cierra.
if (process.env.MISIONES) {
    let publicada = false;
    ws.on('message', (b) => {
        let m;
        try { m = JSON.parse(b.toString()); } catch (e) { return; }
        if (m.type === 's_escoltas') {
            const viva = m.mias.some((e) => e.estado === 'publicada' || e.estado === 'en_curso');
            if (!viva && m.destinos.length && !publicada) {
                publicada = true;
                const d = m.destinos.find((x) => x.sistema === MUNDO.INICIO) || m.destinos[0];
                manda({ type: 'c_escolta_publica', destino: d.id, pago: 1800 });
                setTimeout(() => manda({ type: 'c_chat', canal: 'cerca', texto: 'Busco escolta hasta ' + d.nombre + '. Pago 1.800.' }), 800);
            } else if (viva) publicada = false;
        }
    });
    setInterval(() => { if (listo) manda({ type: 'c_escoltas_pide' }); }, 5000);
}

// COMERCIO=1: ademas comercia con el piloto de la prueba (server/comercio.js),
// para ver el intercambio en el juego real (client/tests/comercio_fotos.gd).
// Le propone un intercambio hasta que lo acepta; en la mesa pone 600 cr y la
// caja de Feldespato refinado de su bodega; se pone Listo en cuanto el otro lo
// esta, y confirma unos segundos despues de que el otro confirme.
if (process.env.COMERCIO) {
    const destino = process.env.PILOTO || 'PilotoCarga';
    let trato = null;
    let ofrecido = false;
    let confirmando = false;
    let cajaId = '';
    let cerrado = false;
    ws.on('message', (b) => {
        let m;
        try { m = JSON.parse(b.toString()); } catch (e) { return; }
        if (m.type === 's_trade_cartera' && m.cajas.length) cajaId = m.cajas[0].id;
        if (m.type === 's_trade_fin') { trato = null; if (m.ok) cerrado = true; }
        if (m.type === 's_trade') trato = m;
        if (!trato || trato.estado !== 'abierto') return;
        if (!ofrecido && cajaId) {
            ofrecido = true;
            setTimeout(() => {
                manda({ type: 'c_trade_oferta', oferta: { creditos: 600, cajas: [cajaId] } });
                manda({ type: 'c_chat', canal: 'cerca', texto: 'Te dejo el Feldespato refinado y 600 cr. ¿Qué me das?' });
            }, 2500);
        }
        if (m.type !== 's_trade') return;
        if (m.el.listo && !m.yo.listo) setTimeout(() => manda({ type: 'c_trade_listo', si: true }), 1500);
        if (m.el.confirma && m.yo.listo && !m.yo.confirma && !confirmando) {
            confirmando = true;
            setTimeout(() => { confirmando = false; manda({ type: 'c_trade_confirma', version: trato ? trato.version : m.version }); }, 3500);
        }
    });
    setInterval(() => {
        if (!listo || trato || cerrado) return;
        manda({ type: 'c_trade_propone', nombre: destino });
    }, 5000);
}
