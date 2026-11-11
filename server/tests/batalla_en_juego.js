/**
 * UNA BATALLA, CABLEADA AL JUEGO DE VERDAD
 *
 *     node server/tests/batalla_en_juego.js
 *
 * server/tests/batalla.js prueba el combate con un mundo de mentira. Esto
 * levanta el servidor de verdad en un puerto aparte, le deja una batalla
 * en la cola del disco y comprueba con un cliente de verdad lo que solo se
 * rompe en el cableado:
 *
 *   - que las naves de los dos bandos EXISTEN en el estado del mundo, con
 *     su `faccion` puesta,
 *   - que se hacen daño -o sea que la IA de combate las ve como enemigas-,
 *   - que la que cae desaparece y en su sitio quedan RESTOS que se pueden
 *     minar,
 *   - y que al decidirse, la batalla sale de la lista de sitios a los que
 *     ir.
 *
 * La batalla va trucada para durar segundos: un bando entero con el casco
 * casi a cero. No es hacer trampa, es no tardar ocho minutos en comprobar
 * un cable -lo que dura un combate de verdad lo mide el otro banco.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const WebSocket = require('ws');
const Eventos = require('../eventos.js');
const Batalla = require('../batalla.js');

const PUERTO = 8097;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
// Datos de prueba en una carpeta temporal, nunca los del servidor de verdad (server/data):
// antes este banco dejaba sus pilotos de prueba en la partida.
const DATOS_BANCO = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_banco_'));
// El sistema de inicio y su planeta (_mundo.js): desde el wipe no hay Jita.
const MUNDO = require('./_mundo');
const COLA = path.join(DATOS_BANCO, 'eventos.json');
const RESPALDO = COLA + '.banco_batalla';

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

const ahora = Date.now();
const r = Eventos.valida({
    id: 'ev_batalla_banco',
    tipo: 'batalla',
    sistema: MUNDO.INICIO,
    planetaId: MUNDO.PRINCIPAL.id,
    ciudadId: 'banco_sin_ciudad',
    ciudadNombre: 'Ciudad del banco',
    recurso: 'Pyroxeres',
    // Cerca de donde entra un piloto nuevo, para poder mirarlo de cerca.
    x: 900, y: 40, z: 700,
    cuantos: 2, bandoA: 1, mena: Batalla.INTEGRIDAD,
    faccionA: 'guardia', faccionB: 'pirata',
    // El guardia entero y el pirata con el casco pelado: en unos segundos
    // esto se acaba.
    vetas: [Batalla.INTEGRIDAD, 30],
    impacto: 0, semilla: 4242,
    inicio: ahora - 1000,
    duracionEfectoMs: 30 * 60 * 1000,
    duracionRecuperacionMs: 5 * 60 * 1000,
    texto: 'Combate del banco sobre la Ciudad del banco.',
}, ahora);
if (!r.ok) { console.log('la batalla no valida: ' + r.razon); restaura(); process.exit(2); }
fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [r.evento] }, null, 1));

const idsNaves = Batalla.idsNaves(r.evento);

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

listo(PUERTO).then(() => {
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    let paso = 'entrando';
    let integridadInicial = null;

    const plazo = setTimeout(() => {
        comprueba('el banco llega al final', false,
            'se quedo en "' + paso + '"\n' + salida.slice(-600));
        termina(1);
    }, 60000);

    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }

        if (m.type === 's_init') {
            console.log('--- Al entrar ---');
            const n = (m.noticias || []).find((x) => x.id === 'ev_batalla_banco');
            comprueba('llega el titular del combate', !!n,
                n ? n.texto : JSON.stringify((m.noticias || []).map((x) => x.id)));
            comprueba('y dice como van los dos bandos, no uno solo',
                n && n.fuerzaA > 0 && n.fuerzaB > 0,
                n ? n.faccionA + ' ' + n.fuerzaA + ' - ' + n.fuerzaB + ' ' + n.faccionB : '-');
            paso = 'esperando a las naves';
            return;
        }

        if (m.type !== 's_world_state') return;
        const naves = m.ships || [];

        if (paso === 'esperando a las naves') {
            const dentro = naves.filter((s) => idsNaves.includes(s.id));
            if (dentro.length < 2) return;
            paso = 'combatiendo';
            console.log('');
            console.log('--- Las dos flotas ---');
            comprueba('las dos naves estan en el mundo', dentro.length === 2,
                dentro.map((s) => s.name).join(' | '));
            const g = dentro.find((s) => s.faccion === 'guardia');
            const p = dentro.find((s) => s.faccion === 'pirata');
            comprueba('una de cada bando, con su faccion puesta', !!g && !!p,
                dentro.map((s) => s.faccion).join(', '));
            comprueba('y marcadas como NPC', dentro.every((s) => s.isNPC));
            integridadInicial = (g.shield + g.armor + g.hull)
                + (p.shield + p.armor + p.hull);
            return;
        }

        if (paso === 'combatiendo') {
            const dentro = naves.filter((s) => idsNaves.includes(s.id));
            const restos = naves.filter((s) => String(s.id).endsWith('_restos'));
            if (restos.length === 0) {
                // Mientras no caiga nadie, al menos que se estén pegando.
                if (dentro.length === 2) {
                    const ahoraInt = dentro.reduce(
                        (a, s) => a + s.shield + s.armor + s.hull, 0);
                    if (ahoraInt < integridadInicial) {
                        global.seHicieronDaño = true;
                    }
                }
                return;
            }
            paso = 'resuelta';
            console.log('');
            console.log('--- Se decide ---');
            comprueba('se hacen daño de verdad antes de caer',
                !!global.seHicieronDaño);
            comprueba('la nave caida ya no esta', dentro.length === 1,
                dentro.length + ' en pie');
            const resto = restos[0];
            comprueba('y en su sitio quedan restos', !!resto, resto ? resto.name : '-');
            comprueba('que se pueden minar, y llevan carga',
                resto.entityType === 'asteroid' && resto.oreAmount > 0
                && resto.oreType === 'Pyroxeres',
                resto.oreAmount + 'u de ' + resto.oreType);
            return;
        }

        if (paso === 'resuelta' && m.type === 's_world_state') {
            // Ya solo falta ver que sale de la lista de destinos.
            return;
        }
    });

    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
        if (m.type !== 's_eventos' || paso !== 'resuelta') return;
        const sigue = (m.eventos || []).find((e) => e.id === 'ev_batalla_banco');
        console.log('');
        console.log('--- Y deja de ser un destino ---');
        comprueba('una batalla decidida sale de la lista de sitios a los que ir',
            !sigue, sigue ? 'sigue con ' + sigue.fuerzaA + '-' + sigue.fuerzaB : 'fuera');
        clearTimeout(plazo);
        termina(fallos === 0 ? 0 : 1);
    });

    ws.on('error', (e) => {
        comprueba('el servidor acepta conexiones', false,
            e.message + '\n' + salida.slice(0, 400));
        termina(1);
    });
});
