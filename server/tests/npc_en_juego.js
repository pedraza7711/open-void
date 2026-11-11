/**
 * LA FLOTA, CABLEADA AL JUEGO DE VERDAD
 *
 *     node server/tests/npc_en_juego.js
 *
 * server/tests/npc_flota.js prueba la faena con un mundo de mentira. Esto
 * levanta el servidor de verdad en un puerto aparte, le deja un evento en
 * la cola del disco y comprueba con un cliente de verdad lo que solo se
 * puede romper en el cableado:
 *
 *   - que los mineros EXISTEN en el estado del mundo, con su `modelo` y su
 *     `oficio`, que es lo unico que el cliente necesita para ponerles una
 *     malla el dia que la haya,
 *   - que se mueven,
 *   - y que cuando el JUGADOR pica una roca del cinturon, la cuenta del
 *     evento baja. Eso es una linea de server.js, no de la faena, y sin
 *     ella el jugador se llevaria mineral gratis: la veta no se agotaria
 *     nunca y el precio seguiria dependiendo del reloj.
 *
 * Tarda medio minuto porque hay que ir hasta el asteroide y picar de
 * verdad. Es tiempo bien gastado: un ejecutor perfecto conectado a nada
 * funciona igual de bien en sus propias pruebas.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco_npc';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

// La cola de verdad se aparta: un banco no puede llevarse por delante los
// eventos de la partida del piloto.
if (fs.existsSync(COLA)) fs.renameSync(COLA, RESPALDO);
function restaura() {
    try {
        if (fs.existsSync(COLA)) fs.unlinkSync(COLA);
        if (fs.existsSync(RESPALDO)) fs.renameSync(RESPALDO, COLA);
    } catch (e) { /* da igual: es limpieza */ }
}

const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_banco_npc',
    tipo: 'descubrimiento',
    sistema: MUNDO.INICIO,
    planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad',
    ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    // Cerca del sitio donde entra un jugador nuevo, para que el viaje del
    // banco sea corto. Donde caiga da igual: lo que se mide es el
    // cableado, no la geografia.
    x: 1200, y: 60, z: 900,
    cuantos: 2, mena: 40, impacto: -0.5, semilla: 31337,
    inicio: ahora - 60 * 1000,
    duracionEfectoMs: 2 * 60 * 60 * 1000,
    duracionRecuperacionMs: 60 * 60 * 1000,
    texto: 'Veta de Pyroxeres del banco de NPC.',
}, ahora);
if (!r.ok) { console.log('el evento no valida: ' + r.razon); restaura(); process.exit(2); }
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

const idsRocas = Eventos.idsAsteroides(r.evento);

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO }),
    cwd: RAIZ,
    stdio: ['ignore', 'pipe', 'pipe'],
});
let salida = '';
servidor.stdout.on('data', (d) => { salida += d.toString(); });
servidor.stderr.on('data', (d) => { salida += d.toString(); });

// Se ESPERA a que el servidor de pruebas haya muerto antes de reponer la
// cola. Matarlo y reponer en la misma linea deja una carrera que ya se
// perdio una vez: el servidor siguio vivo un instante, volvio a escribir su
// cola encima de la repuesta, y la partida del piloto se quedo con el
// evento del banco y sin los suyos.
function termina(codigo) {
    const fin = () => {
        restaura();
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    };
    const plazoMuerte = setTimeout(fin, 4000);
    servidor.on('exit', () => { clearTimeout(plazoMuerte); setTimeout(fin, 250); });
    servidor.kill();
}

listo(PUERTO).then(() => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    let yo = '';
    let paso = 'entrando';
    let mineros = null;
    let primeraPosicion = null;
    let menaAlEmpezar = null;
    let restoVisto = null;
    let mineroVisto = null;
    // El ultimo estado del mundo, para poder mirarlo desde un temporizador.
    let ultimoEstado = [];

    const plazo = setTimeout(() => {
        comprueba('el banco llega al final', false,
            'se quedo en "' + paso + '"\n' + salida.slice(-500));
        termina(1);
    }, 60000);

    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }

        if (m.type === 's_init') {
            yo = m.playerId;
            console.log('--- Al entrar ---');
            const n = (m.noticias || [])[0];
            comprueba('la noticia dice CUANTO QUEDA de la veta',
                n && n.volumen === 80 && n.restante === 80 && n.resto === 1,
                n ? JSON.stringify([n.volumen, n.restante, n.resto]) : 'no hay noticia');
            paso = 'esperando la flota';
            return;
        }

        if (m.type === 's_eventos') {
            const e = (m.eventos || []).find((x) => x.id === 'ev_banco_npc');
            if (e) restoVisto = e;
            return;
        }

        if (m.type !== 's_world_state') return;
        const naves = m.ships || [];
        ultimoEstado = naves;

        if (paso === 'esperando la flota') {
            const flota = naves.filter((s) => s.oficio === 'minero');
            // Las dos cosas: la flota sale en el bucle de simulacion -diez
            // veces por segundo- y las rocas las pone el reloj de eventos,
            // asi que hay que esperar a que estén las dos.
            if (flota.length === 0
                || naves.filter((s) => idsRocas.includes(s.id)).length === 0) return;
            paso = 'flota vista';
            console.log('');
            console.log('--- La flota ---');
            mineros = flota;
            mineroVisto = flota[0];
            comprueba('hay un minero en el mundo', flota.length >= 1,
                flota.length + ' naves: ' + flota.map((s) => s.name).join(', '));
            comprueba('con el modelo que el cliente traduce a malla',
                flota[0].modelo === 'minero_ligero', String(flota[0].modelo));
            comprueba('marcado como NPC', flota[0].isNPC === true);
            comprueba('y como nave, no como roca',
                flota[0].entityType === 'ship', String(flota[0].entityType));
            primeraPosicion = { x: flota[0].x, y: flota[0].y, z: flota[0].z,
                t: m.timestamp, speed: flota[0].speed, t0: m.timestamp, recorrido: 0, vs: [] };

            const rocas = naves.filter((s) => idsRocas.includes(s.id));
            comprueba('las rocas del cinturon estan',
                rocas.length === idsRocas.length,
                rocas.length + ' de ' + idsRocas.length);
            comprueba('con la mena del libro del evento',
                rocas.length > 0 && rocas[0].oreAmount === 40,
                rocas.length ? String(rocas[0].oreAmount) : '-');

            // A por la roca. Se va en curvatura porque el banco no va a
            // pilotar: lo que se prueba es que picar mueva la cuenta.
            menaAlEmpezar = rocas[0].oreAmount;
            setTimeout(() => {
                paso = 'yendo a la roca';
                ws.send(JSON.stringify({ type: 'c_warp_to', targetId: idsRocas[0] }));
            }, 3000);
            return;
        }

        if (mineroVisto && primeraPosicion) {
            // QUE SE MUEVA, Y A SU VELOCIDAD.
            //
            // No es un detalle: el bucle de simulacion da por hecho que
            // toda nave es un jugador, y ya intento pilotar al minero tres
            // veces -la rama de aterrizaje, la de inercia y el modelo de
            // vuelo manual entero-. El sintoma de la ultima era justo este:
            // un minero de crucero 60 moviendose a 35 y diciendo ir a 21.
            // Se mide lo que RECORRE entre dos estados del mundo, porque
            // `speed` es lo que la nave dice y no lo que hace.
            const ahoraEsta = naves.find((s) => s.id === mineroVisto.id);
            const pp = primeraPosicion;
            if (ahoraEsta && pp) {
                // Paquete a paquete, con el reloj del SERVIDOR (el de pared
                // de aqui suma lo que tarde en llegar cada paquete), y la
                // MEDIANA: el minero va a crucero sin rampa, pero se para al
                // llegar a cada punto y a picar, y gira en cada tramo. Medir
                // de punta a punta en 1,5 s daba 47,6 u/s cuando una de esas
                // paradas caia dentro (falso fallo, segun el momento). Solo
                // cuentan los tramos en que DICE ir en marcha: si dijera 21
                // yendo a 35, cuenta, y la mediana sale 35.
                const dt = (m.timestamp - pp.t) / 1000;
                const d = Math.hypot(ahoraEsta.x - pp.x, ahoraEsta.y - pp.y, ahoraEsta.z - pp.z);
                if (dt > 0) {
                    pp.recorrido += d;
                    if (pp.speed > 0 && ahoraEsta.speed > 0) pp.vs.push(d / dt);
                    Object.assign(pp, { x: ahoraEsta.x, y: ahoraEsta.y, z: ahoraEsta.z, t: m.timestamp, speed: ahoraEsta.speed });
                }
                const total = (m.timestamp - pp.t0) / 1000;
                // Dos segundos en marcha (a 10 paquetes por segundo), o 20 s
                // de reloj si se pasa el rato picando.
                if (pp.vs.length >= 20 || total > 20.0) {
                    comprueba('el minero se mueve, no esta de adorno', pp.recorrido > 50,
                        pp.recorrido.toFixed(0) + ' unidades en ' + total.toFixed(1) + ' s');
                    const vs = pp.vs.slice().sort((a, b) => a - b);
                    const v = vs.length ? vs[Math.floor(vs.length / 2)] : 0;
                    // Crucero 60 en npc_flota.js. Holgura, pero no tanta
                    // como para que 35 pase por 60.
                    comprueba('y a su velocidad de crucero, no a la de otro',
                        vs.length >= 10 && v > 48 && v < 72, v.toFixed(1) + ' u/s (mediana de '
                        + vs.length + ' tramos en marcha), la nave dice ' + ahoraEsta.speed);
                    primeraPosicion = null;
                }
            }
        }

        if (paso === 'yendo a la roca') {
            const mia = naves.find((s) => s.id === yo);
            const roca = naves.find((s) => s.id === idsRocas[0]);
            if (!mia || !roca || mia.isWarping) return;
            const d = Math.hypot(mia.x - roca.x, mia.y - roca.y, mia.z - roca.z);
            // La roca esta dentro de la atmosfera: la curvatura se corta al
            // entrar y el IFCS deja la nave parada donde sea. El ultimo tramo
            // se vuela, un poco de gas hacia ella (la curvatura dejo el morro
            // apuntandola), y al llegar se suelta: el acoplado frena solo.
            if (d > 140) {
                ws.send(JSON.stringify({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, strafe: 0, lift: 0, boost: false, brake: false, throttle: 0.35 }));
                return;
            }
            ws.send(JSON.stringify({ type: 'c_flight_input', yaw: 0, pitch: 0, roll: 0, strafe: 0, lift: 0, boost: false, brake: false, throttle: 0 }));
            paso = 'picando';
            console.log('');
            console.log('--- Picando la veta ---');
            comprueba('el jugador llega a la roca', true, d.toFixed(0) + ' m');
            ws.send(JSON.stringify({ type: 'c_mine_asteroid', targetId: idsRocas[0] }));
            // Un par de pulsos de mineria y a mirar la cuenta.
            setTimeout(() => {
                paso = 'comprobando';
                if (primeraPosicion) comprueba('se llego a medir la velocidad del minero', false,
                    primeraPosicion.vs.length + ' tramos en marcha');
                const roca2 = ultimoEstado.find((s) => s.id === idsRocas[0]);
                comprueba('la roca tiene menos mineral que antes',
                    roca2 && roca2.oreAmount < menaAlEmpezar,
                    (roca2 ? roca2.oreAmount : '?') + ' de ' + menaAlEmpezar);
                // Y LO QUE IMPORTA: la cuenta del evento ha bajado con
                // ello. Sin la linea de server.js que lo apunta, la roca
                // se vacia y el evento sigue diciendo que la veta esta
                // entera.
                comprueba('y la cuenta del evento ha bajado con ella',
                    restoVisto && restoVisto.restante < 80,
                    restoVisto ? restoVisto.restante + 'u de 80' : 'sin s_eventos');
                comprueba('el cliente recibe el estado vivo del evento',
                    restoVisto !== null && restoVisto.resto < 1.0,
                    restoVisto ? String(restoVisto.resto) : 'no llego');
                clearTimeout(plazo);
                termina(fallos === 0 ? 0 : 1);
            }, 14000);
            return;
        }
    });

    ws.on('error', (e) => {
        comprueba('el servidor acepta conexiones', false,
            e.message + '\n' + salida.slice(0, 400));
        termina(1);
    });
});
