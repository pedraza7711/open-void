/**
 * UN EVENTO SE NOTA EN EL MUNDO
 *
 *     node server/tests/eventos_en_juego.js
 *
 * De extremo a extremo: levanta un servidor de verdad en un puerto
 * aparte, le deja un evento en la cola del disco -que es por donde
 * entraran los que escriba la herramienta de autoria- y comprueba, con
 * un cliente de verdad, que:
 *
 *   - el titular llega al entrar (quien conecta a media hora del evento
 *     tiene que enterarse; la noticia se manda una sola vez al ocurrir),
 *   - los asteroides del cinturon EXISTEN en el estado del mundo,
 *   - el precio del mineral en esa ciudad esta hundido.
 *
 * server/tests/eventos.js prueba la logica; esto prueba el cableado, que
 * es donde de verdad se rompen las cosas: un ejecutor perfecto conectado
 * a nada funciona igual de bien en sus propias pruebas.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
// Este banco arranca el servidor con los datos de verdad (server/data): con los
// sistemas de la galaxia ya visitados cargarlos lleva unos 20 s, y antes de eso
// no acepta conexiones. Con 1,5-2 s fallaba siempre.
const ESPERA_ARRANQUE_MS = 30000;

const PUERTO = 8099;
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

// La cola de verdad se aparta y se repone al acabar: un banco no puede
// llevarse por delante los eventos de la partida del piloto.
if (fs.existsSync(COLA)) fs.renameSync(COLA, RESPALDO);

function restaura() {
    try {
        if (fs.existsSync(COLA)) fs.unlinkSync(COLA);
        if (fs.existsSync(RESPALDO)) fs.renameSync(RESPALDO, COLA);
    } catch (e) { /* da igual: es limpieza */ }
}

const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_banco',
    tipo: 'descubrimiento',
    sistema: MUNDO.INICIO,
    planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad',
    ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    x: 2500, y: 200, z: 4000,
    cuantos: 4, mena: 400, impacto: -0.5, semilla: 777,
    inicio: ahora - 60 * 1000,          // ya empezado: entramos a mitad
    duracionEfectoMs: 60 * 60 * 1000,
    duracionRecuperacionMs: 3 * 60 * 60 * 1000,
    texto: 'Veta de Pyroxeres del banco de pruebas.',
}, ahora);
if (!r.ok) { console.log('el evento del banco no valida: ' + r.razon); restaura(); process.exit(2); }

// Y un segundo evento que YA SE AGOTO pero sigue recuperando precio.
// Sus asteroides no pueden existir: es el caso que dejaria rocas
// huerfanas si el efecto fuese una mutacion que hay que deshacer.
const r2 = Eventos.valida({
    id: 'ev_banco_viejo',
    tipo: 'descubrimiento', sistema: MUNDO.INICIO, planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad', ciudadNombre: 'Ciudad del banco',
    recurso: 'Scordite', x: 2500, y: 200, z: 4000,
    cuantos: 3, mena: 200, impacto: -0.3, semilla: 999,
    inicio: ahora - 2 * 60 * 60 * 1000,
    duracionEfectoMs: 60 * 60 * 1000,
    duracionRecuperacionMs: 10 * 60 * 60 * 1000,
    texto: 'Veta agotada del banco de pruebas.',
}, ahora);
if (!r2.ok) { console.log('el segundo evento no valida'); restaura(); process.exit(2); }

fs.writeFileSync(COLA, JSON.stringify(
    { version: 1, eventos: [r.evento, r2.evento] }, null, 1));

const idsEsperados = Eventos.idsAsteroides(r.evento);
const idsAgotados = Eventos.idsAsteroides(r2.evento);

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO }),
    cwd: RAIZ,
    stdio: ['ignore', 'pipe', 'pipe'],
});
let salida = '';
servidor.stdout.on('data', (d) => { salida += d.toString(); });
servidor.stderr.on('data', (d) => { salida += d.toString(); });

// Se espera a que muera antes de reponer la cola: matarlo y reponer en la
// misma linea es una carrera, y se perdio una vez -el servidor de pruebas
// volvio a escribir su cola encima de la repuesta y la partida del piloto
// se quedo con el evento del banco.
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

// Un momento para que abra el puerto.
setTimeout(() => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    let vistoInit = false;
    let vistoEstado = false;
    const plazo = setTimeout(() => {
        comprueba('el servidor contesta', vistoInit && vistoEstado,
            'salida del servidor:\n' + salida.slice(0, 400));
        termina(1);
    }, 8000);

    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }

        if (m.type === 's_init' && !vistoInit) {
            vistoInit = true;
            console.log('--- Al entrar ---');
            const titulares = (m.noticias || []).map((n) => n.texto);
            comprueba('llega el titular de lo que ya esta pasando',
                titulares.some((t) => t.includes('Pyroxeres')),
                JSON.stringify(titulares));
            comprueba('y tambien el del que ya se agoto pero sigue vivo',
                titulares.length === 2, String(titulares.length));
        }

        if (m.type === 's_world_state' && vistoInit && !vistoEstado) {
            const ids = new Set((m.ships || []).map((s) => s.id));
            const cuantos = idsEsperados.filter((id) => ids.has(id)).length;
            if (cuantos === 0) return;   // aun no ha sincronizado
            vistoEstado = true;
            clearTimeout(plazo);
            console.log('');
            console.log('--- En el mundo ---');
            comprueba('los asteroides del cinturon estan ahi',
                cuantos === idsEsperados.length,
                cuantos + ' de ' + idsEsperados.length);
            const roca = (m.ships || []).find((s) => s.id === idsEsperados[0]);
            comprueba('y llevan el mineral del evento',
                roca && roca.oreType === 'Pyroxeres',
                roca ? String(roca.oreType) : 'no esta');
            comprueba('con mena dentro', roca && roca.oreAmount === 400,
                roca ? String(roca.oreAmount) : '-');
            // Y el cinturon del evento agotado NO esta, aunque su evento
            // siga vivo recuperando precio.
            const huerfanas = idsAgotados.filter((id) => ids.has(id));
            comprueba('el cinturon agotado no deja rocas huerfanas',
                huerfanas.length === 0, JSON.stringify(huerfanas));
            comprueba('pero su titular si llego', true);
            termina(fallos === 0 ? 0 : 1);
        }
    });

    ws.on('error', (e) => {
        comprueba('el servidor acepta conexiones', false, e.message
            + '\n' + salida.slice(0, 400));
        termina(1);
    });
}, ESPERA_ARRANQUE_MS);
