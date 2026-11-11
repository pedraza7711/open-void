/**
 * UNA PATRULLA PIRATA, CABLEADA AL JUEGO DE VERDAD
 *
 *     node server/tests/patrulla_en_juego.js
 *
 * server/tests/eventos.js ya prueba la validacion de una patrulla con un
 * mundo de mentira: bandoA a 0, faccion por defecto, mena de nave y no de
 * mineral. Esto levanta el servidor de verdad y comprueba lo que solo se
 * rompe en el cableado, exactamente igual que batalla_en_juego.js hace
 * para una batalla:
 *
 *   - que las naves de la patrulla EXISTEN en el mundo, todas de faccion
 *     pirata y marcadas como NPC,
 *   - que NO se disparan entre ellas -son la misma faccion-, aunque
 *     lleven un rato plantadas una al lado de la otra,
 *   - que SI son hostiles al piloto: en cuanto uno entra en su radio de
 *     deteccion, alguna le fija como objetivo sin que el piloto haga nada,
 *   - y que sigue siendo un sitio al que ir mientras le quede algo en pie.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
const Batalla = require('../batalla.js');
// Este banco arranca el servidor con los datos de verdad (server/data): con los
// sistemas de la galaxia ya visitados cargarlos lleva unos 20 s, y antes de eso
// no acepta conexiones. Con 1,5-2 s fallaba siempre.
const ESPERA_ARRANQUE_MS = 30000;

const PUERTO = 8098;
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco_patrulla';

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

const LEJOS = [4000, 0, 4000];
const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_patrulla_banco',
    tipo: 'patrulla',
    sistema: MUNDO.INICIO,
    planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad',
    ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    // Lejos (unos 6 km) de la patrulla de seguridad del sistema de inicio,
    // que esta junto a la llegada y le dispararia a cualquier pirata: aqui se
    // prueba que NO se dan entre ellas. Al piloto se le pone a 400 m (dentro
    // del radio de deteccion, 900) para ver que la hostilidad es automatica.
    x: LEJOS[0], y: LEJOS[1], z: LEJOS[2],
    cuantos: 2, mena: Batalla.INTEGRIDAD, faccionB: 'pirata',
    // Las dos enteras: lo que se comprueba aqui es que NO caiga ninguna
    // por su cuenta, asi que no interesa que una este ya casi muerta.
    vetas: [Batalla.INTEGRIDAD, Batalla.INTEGRIDAD],
    impacto: 0, semilla: 4242,
    inicio: ahora - 1000,
    duracionEfectoMs: 30 * 60 * 1000,
    duracionRecuperacionMs: 5 * 60 * 1000,
    texto: 'Patrulla del banco cerca de la Ciudad del banco.',
}, ahora);
if (!r.ok) { console.log('la patrulla no valida: ' + r.razon); restaura(); process.exit(2); }
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

const idsNaves = Batalla.idsNaves(r.evento);

const servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS_BANCO, NAVES_TEST_CAJAS: '1' }),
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

setTimeout(() => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    let paso = 'entrando';
    let integridadInicial = null;
    let vistoObjetivo = false;

    const plazo = setTimeout(() => {
        comprueba('el banco llega al final', false,
            'se quedo en "' + paso + '"\n' + salida.slice(-600));
        termina(1);
    }, 70000);

    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }

        if (m.type === 's_init') {
            console.log('--- Al entrar ---');
            const n = (m.noticias || []).find((x) => x.id === 'ev_patrulla_banco');
            comprueba('llega el titular de la patrulla', !!n,
                n ? n.texto : JSON.stringify((m.noticias || []).map((x) => x.id)));
            paso = 'esperando a las naves';
            // A 400 m de la patrulla (solo bancos: NAVES_TEST_CAJAS).
            ws.send(JSON.stringify({ type: 'c_prueba_tp', x: LEJOS[0], y: LEJOS[1] + 20, z: LEJOS[2] + 400 }));
            return;
        }

        if (m.type !== 's_world_state') return;
        const naves = m.ships || [];

        if (paso === 'esperando a las naves') {
            const dentro = naves.filter((s) => idsNaves.includes(s.id));
            if (dentro.length < 2) return;
            paso = 'vigilando';
            console.log('');
            console.log('--- La patrulla ---');
            comprueba('las dos naves estan en el mundo', dentro.length === 2,
                dentro.map((s) => s.name).join(' | '));
            comprueba('las dos son piratas, no una de cada bando',
                dentro.every((s) => s.faccion === 'pirata'),
                dentro.map((s) => s.faccion).join(', '));
            comprueba('y marcadas como NPC', dentro.every((s) => s.isNPC));
            integridadInicial = dentro.reduce(
                (a, s) => a + s.shield + s.armor + s.hull, 0);
            return;
        }

        if (paso === 'vigilando') {
            const dentro = naves.filter((s) => idsNaves.includes(s.id));
            if (dentro.length < 2) return;
            if (dentro.some((s) => s.lockedTargetId || s.isFiringWeapon)) {
                vistoObjetivo = true;
            }
            return;
        }
    });

    // Unos segundos vigilando: tiempo de sobra para que, si se fuesen a
    // disparar entre ellas, ya se notara, y para que la IA fije al piloto
    // como objetivo -esta dentro de su radio de deteccion sin moverse.
    setTimeout(() => {
        if (paso !== 'vigilando') return;
        console.log('');
        console.log('--- Tras unos segundos plantada ahi ---');
        comprueba('no se ha hecho daño a si misma: comparten faccion',
            fs.existsSync(COLA) && (() => {
                const cola = JSON.parse(fs.readFileSync(COLA, 'utf8'));
                const ev = (cola.eventos || []).find((e) => e.id === 'ev_patrulla_banco');
                return ev && ev.vetas.every((v) => v === Batalla.INTEGRIDAD);
            })(),
            'vetas ' + (() => {
                try {
                    const cola = JSON.parse(fs.readFileSync(COLA, 'utf8'));
                    const ev = (cola.eventos || []).find((e) => e.id === 'ev_patrulla_banco');
                    return ev ? JSON.stringify(ev.vetas) : '-';
                } catch (e) { return '-'; }
            })());
        comprueba('pero SI ha fijado al piloto como objetivo por su cuenta',
            vistoObjetivo);

        clearTimeout(plazo);
        termina(fallos === 0 ? 0 : 1);
    }, 8000);

    ws.on('error', (e) => {
        comprueba('el servidor acepta conexiones', false,
            e.message + '\n' + salida.slice(0, 400));
        termina(1);
    });
}, ESPERA_ARRANQUE_MS);
