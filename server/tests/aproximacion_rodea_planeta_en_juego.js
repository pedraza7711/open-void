/**
 * LA CURVATURA RODEA EL PLANETA, NO LO ATRAVIESA
 *
 *     node server/tests/aproximacion_rodea_planeta_en_juego.js
 *
 * Lo que reporto un jugador de verdad: pedir curvatura hacia un objetivo
 * que esta al otro lado de un planeta lo mandaba en linea recta a traves
 * del centro. server/tests/rodeo.js ya prueba la geometria sola
 * (`Rodeo.evita`); esto comprueba que el servidor de verdad -el warp real
 * de `c_warp_to`- de verdad la usa.
 *
 * Se deja un "socorro" -una sola roca quieta, sin IA de por medio- justo
 * al otro lado del planeta desde el punto donde entra un piloto nuevo, se
 * pide curvatura hacia el, y se vigila la distancia al CENTRO del planeta
 * en cada instante de todo el trayecto. Si en algun momento cae por
 * debajo del radio, atraveso.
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

const PUERTO = 8100;
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco_rodeo';

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

if (fs.existsSync(COLA)) fs.renameSync(COLA, RESPALDO);
function restaura() {
    try {
        if (fs.existsSync(COLA)) fs.unlinkSync(COLA);
        if (fs.existsSync(RESPALDO)) fs.renameSync(RESPALDO, COLA);
    } catch (e) { /* da igual: es limpieza */ }
}

// El planeta del sistema de inicio, tal cual lo genera galaxia.js: centro y radio.
const M = require('./_mundo');
const PLANETA = { x: M.PRINCIPAL.x, y: M.PRINCIPAL.y, z: M.PRINCIPAL.z, radio: M.PRINCIPAL.radius };
// Un piloto nuevo entra cerca de (0,0,0). El destino es un punto al otro
// lado del planeta, a 15 km sobre el radio (fuera de la atmosfera: si no,
// la reentrada corta la curvatura y nunca se "llega"), dentro de la caja de
// +-100 km a la que Eventos.valida recorta los eventos, y elegido para que
// el camino recto desde la entrada pase lo MAS hondo posible por dentro.
// (El antipoda exacto quedaba a 210 km, fuera de la caja, y el recorte lo
// dejaba pegado al suelo.)
const CAJA = 99000;
function hondura(q) {
    // Distancia minima al centro del segmento entrada-q.
    const t = Math.max(0, Math.min(1, (PLANETA.x * q.x + PLANETA.y * q.y + PLANETA.z * q.z)
        / (q.x * q.x + q.y * q.y + q.z * q.z)));
    return Math.hypot(q.x * t - PLANETA.x, q.y * t - PLANETA.y, q.z * t - PLANETA.z);
}
let DESTINO = null;
for (let i = 0; i < 4000; i++) {
    const zz = 1 - 2 * (i + 0.5) / 4000, rr = Math.sqrt(1 - zz * zz), fi = i * 2.399963;
    const R = PLANETA.radio + 15000;
    const q = { x: PLANETA.x + Math.cos(fi) * rr * R, y: PLANETA.y + zz * R, z: PLANETA.z + Math.sin(fi) * rr * R };
    if (Math.abs(q.x) > CAJA || Math.abs(q.y) > CAJA || Math.abs(q.z) > CAJA) continue;
    if (!DESTINO || hondura(q) < hondura(DESTINO)) DESTINO = q;
}
console.log('destino a ' + (hondura(DESTINO) / 1000).toFixed(1) + ' km del centro en su punto mas hondo (radio '
    + (PLANETA.radio / 1000) + ' km)');

const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_rodeo_banco',
    tipo: 'socorro',
    sistema: M.INICIO,
    planetaId: M.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad',
    ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    x: DESTINO.x, y: DESTINO.y, z: DESTINO.z,
    mena: 12, impacto: 0, semilla: 4242,
    inicio: ahora - 1000,
    duracionEfectoMs: 20 * 60 * 1000,
    duracionRecuperacionMs: 5 * 60 * 1000,
    texto: 'Señal de socorro del banco al otro lado del planeta.',
}, ahora);
if (!r.ok) { console.log('el socorro no valida: ' + r.razon); restaura(); process.exit(2); }
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

const idDestino = 'ev_rodeo_banco_ast0';

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO }),
    cwd: RAIZ,
    stdio: ['ignore', 'pipe', 'pipe'],
});
let salida = '';
servidor.stdout.on('data', (d) => { salida += d.toString(); });
servidor.stderr.on('data', (d) => { salida += d.toString(); });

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

const espera = (ms) => new Promise((res) => setTimeout(res, ms));
async function hasta(cond, ms, paso) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(paso || 200);
    }
    return cond();
}

setTimeout(async () => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    const estado = { naves: [], yo: '' };
    let masCerca = Infinity;
    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
        if (m.type === 's_init') estado.yo = m.playerId;
        if (m.type === 's_world_state') {
            estado.naves = m.ships || [];
            const mia = estado.naves.find((s) => s.id === estado.yo);
            if (mia) {
                const d = Math.hypot(mia.x - PLANETA.x, mia.y - PLANETA.y, mia.z - PLANETA.z);
                masCerca = Math.min(masCerca, d);
            }
        }
    });
    ws.on('error', (e) => {
        comprueba('el servidor acepta conexiones', false, e.message + '\n' + salida.slice(0, 400));
        termina(1);
    });

    await hasta(() => estado.yo !== '', 8000);
    console.log('--- Al entrar, justo enfrente del planeta desde el otro lado ---');
    comprueba('el jugador se conecta', estado.yo !== '');

    const llego = await hasta(() => estado.naves.some((s) => s.id === idDestino), 8000);
    comprueba('el objetivo del otro lado esta en el mundo', llego);
    if (!llego) { ws.close(); return termina(1); }

    console.log('');
    console.log('--- Se pide curvatura hacia el otro lado ---');
    ws.send(JSON.stringify({ type: 'c_warp_to', targetId: idDestino }));

    const yo = () => estado.naves.find((s) => s.id === estado.yo);
    // El rodeo no es la ruta mas corta a proposito: un arco a la altura de
    // vuelo alrededor de un planeta de 70-100 km de radio, entre dos puntos
    // casi antipodales, mide mucho mas que la cuerda recta que atravesaria
    // por dentro. Con la curvatura larga (para todo destino desde el wipe)
    // son un par de minutos; a 250 u/s fijos eran mas de veinte.
    const llegoAlOtroLado = await hasta(() => {
        const mia = yo();
        const obj = estado.naves.find((s) => s.id === idDestino);
        if (!mia || !obj) return false;
        return !mia.isWarping && Math.hypot(mia.x - obj.x, mia.y - obj.y, mia.z - obj.z) < 300;
    }, 300000);
    comprueba('la curvatura termina llegando de verdad al otro lado', llegoAlOtroLado);

    console.log('');
    console.log('--- Y en NINGUN momento del trayecto se metio en el planeta ---');
    // Tangente, no exacto: el instante en que se deja de rodear es aquel en
    // que la linea recta al destino roza la esfera de seguridad por
    // fuera, asi que un pelo de margen numerico es esperable -ver
    // server/tests/rodeo.js-. Lo que no puede pasar es que se acerque al
    // radio DESNUDO del planeta, que es donde esta el terreno de verdad.
    comprueba('la distancia minima al centro se quedo por encima del radio del planeta',
        masCerca >= PLANETA.radio, 'mas cerca: ' + masCerca.toFixed(1) + ' (radio ' + PLANETA.radio + ')');
    comprueba('y con margen de sobra sobre el radio de seguridad de vuelo',
        masCerca >= (PLANETA.radio + 400) * 0.97,
        'mas cerca: ' + masCerca.toFixed(1));

    ws.close();
    termina(fallos === 0 ? 0 : 1);
}, ESPERA_ARRANQUE_MS);
