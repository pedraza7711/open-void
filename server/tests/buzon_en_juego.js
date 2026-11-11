/**
 * UNA CARTA EN EL BUZON SE CONVIERTE EN UN EVENTO A SU HORA
 *
 *     node server/tests/buzon_en_juego.js
 *
 * De extremo a extremo: servidor de verdad en otro puerto, cartas de
 * verdad en la carpeta y un cliente de verdad escuchando. server/tests/
 * buzon.js prueba las reglas; esto prueba el cableado, que es donde se
 * rompen:
 *
 *   - que el servidor LEE el buzon mientras corre y contesta cada carta;
 *   - que un evento programado NO se anuncia al llegar, y SI al empezar,
 *     una sola vez;
 *   - que su cinturon no existe antes de hora y si despues;
 *   - que anular funciona con lo que falta por empezar y no con lo que
 *     ya esta en marcha;
 *   - que un reinicio no repite el titular.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

// UNA CARPETA DE DATOS PROPIA, antes de cargar ningun modulo del servidor
// -la leen al cargarse-. Este banco empezo apartando y reponiendo los
// archivos del juego, y eso solo funciona si no hay un servidor de juego
// corriendo: con uno en marcha, los dos leen el mismo buzon y se quitan
// las cartas. Con NAVES_DATA cada servidor tiene la suya.
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_buzon_'));
const Buzon = require('../buzon.js');
const Eventos = require('../eventos.js');

const PUERTO = 8094;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo, INICIO } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATA = process.env.NAVES_DATA;
const COLA = path.join(DATA, 'eventos.json');
const BUZON = Buzon.DIR;

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

function restaura() {
    try { fs.rmSync(DATA, { recursive: true, force: true }); } catch (e) { /* es limpieza */ }
}

let servidor = null;
let log = '';
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO) }),
        cwd: RAIZ,
        stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (d) => { log += d.toString(); });
    servidor.stderr.on('data', (d) => { log += d.toString(); });
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const s = servidor;
        servidor = null;
        const plazo = setTimeout(resolve, 4000);
        // Se espera al exit DE VERDAD: un servidor moribundo que guarda
        // despues de que se haya repuesto el archivo se lo lleva por
        // delante. Ya paso.
        s.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 300); });
        s.kill();
    });
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

/** Un cliente que apunta todo lo que oye. */
function escucha() {
    const oido = { noticias: [], init: null, estados: 0, naves: [] };
    const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
    ws.on('open', () => ws.send(JSON.stringify({
        type: 'c_auth', name: 'Oyente_' + Date.now(), password: 'OyentePass123',
    })));
    ws.on('message', (bruto) => {
        let m;
        try { m = JSON.parse(bruto.toString()); } catch (e) { return; }
        if (m.type === 's_init') oido.init = m;
        if (m.type === 's_noticia') oido.noticias.push(m);
        if (m.type === 's_world_state') { oido.estados++; oido.naves = m.ships || []; }
    });
    ws.on('error', () => {});
    oido.cierra = () => { try { ws.close(); } catch (e) { /* nada */ } };
    return oido;
}

async function hasta(cond, ms, paso) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) {
        if (cond()) return true;
        await espera(paso || 250);
    }
    return cond();
}

function respuestaDe(id) {
    return Buzon.respuestas(100).find((r) => r.resultado && (r.resultado.id === id
        || (r.carta && (r.carta.id === id || r.carta.campana === id))));
}
function colaActual() {
    try { return JSON.parse(fs.readFileSync(COLA, 'utf8')).eventos || []; } catch (e) { return []; }
}


async function main() {
    fs.mkdirSync(DATA, { recursive: true });
    fs.writeFileSync(COLA, JSON.stringify({ version: 1, eventos: [] }));
    arranca();
    await listo(PUERTO);

    console.log('--- El servidor publica el catalogo del mundo ---');
    const catalogo = Buzon.leeCatalogo();
    const jita = catalogo && catalogo.sistemas.find((s) => s.id === INICIO);
    comprueba('data/mundo.json existe y tiene las ciudades del sistema de inicio',
        !!jita && jita.planetas.length > 0 && jita.planetas[0].ciudades.length > 0,
        jita ? jita.planetas.map((p) => p.nombre + ' (' + p.ciudades.length + ')').join(', ') : 'sin catalogo');
    if (!jita) return;
    const ciudad = jita.planetas[0].ciudades[0];

    const oido = escucha();
    await hasta(() => oido.init !== null, 8000);

    console.log('');
    console.log('--- Cartas ---');
    const ahora = Date.now();
    const EMPIEZA_EN = 25 * 1000;
    const hallazgo = {
        id: 'adm_banco_hallazgo', tipo: 'descubrimiento', sistema: INICIO, ciudadId: ciudad.id,
        recurso: 'Pyroxeres', cuantos: 4, mena: 40, impacto: -0.4,
        inicio: ahora + EMPIEZA_EN, texto: 'BANCO: veta programada cerca de ' + ciudad.nombre + '.',
        campana: 'camp_banco',
    };
    const batallaLejana = {
        id: 'adm_banco_batalla', tipo: 'batalla', sistema: INICIO, ciudadId: ciudad.id,
        recurso: 'Scordite', faccionA: 'guardia', faccionB: 'pirata', cuantos: 6, bandoA: 3,
        inicio: ahora + 60 * 60 * 1000, texto: 'BANCO: batalla programada para dentro de una hora.',
        campana: 'camp_banco',
    };
    const imposible = {
        id: 'adm_banco_imposible', tipo: 'batalla', sistema: INICIO, ciudadId: ciudad.id,
        recurso: 'Scordite', faccionA: 'guardia', faccionB: 'civil',
        inicio: ahora + 60 * 1000, texto: 'BANCO: esto no deberia entrar.',
    };
    Buzon.deja(hallazgo);
    Buzon.deja(batallaLejana);
    Buzon.deja(imposible);
    fs.writeFileSync(path.join(BUZON, Date.now() + '_ilegible.json'), '{ no es json');

    const contestadas = await hasta(() => Buzon.lee().length === 0, 12000);
    comprueba('el servidor lee el buzon mientras corre y lo vacia', contestadas,
        Buzon.lee().length + ' cartas sin leer');

    const rH = respuestaDe('adm_banco_hallazgo');
    const rB = respuestaDe('adm_banco_batalla');
    const rI = respuestaDe('adm_banco_imposible');
    comprueba('el hallazgo programado, aceptado', rH && rH.resultado.ok === true, rH ? rH.resultado.razon : 'sin respuesta');
    comprueba('la batalla de dentro de una hora, aceptada', rB && rB.resultado.ok === true, rB ? rB.resultado.razon : 'sin respuesta');
    comprueba('la batalla contra civiles, rechazada con motivo',
        rI && rI.resultado.ok === false && /no llevan armas/.test(rI.resultado.razon), rI ? rI.resultado.razon : 'sin respuesta');
    comprueba('el JSON roto, rechazado sin tumbar nada',
        Buzon.respuestas(100).some((r) => r.carta === null && /ilegible/.test(r.resultado.razon)));
    const cola = colaActual();
    comprueba('los dos aceptados estan en la cola del mundo',
        cola.some((e) => e.id === 'adm_banco_hallazgo') && cola.some((e) => e.id === 'adm_banco_batalla'),
        cola.map((e) => e.id).join(', '));

    console.log('');
    console.log('--- Antes de su hora ---');
    const idsRocas = Eventos.idsAsteroides(cola.find((e) => e.id === 'adm_banco_hallazgo'));
    comprueba('no hay titular todavia',
        !oido.noticias.some((n) => n.id === 'adm_banco_hallazgo'), oido.noticias.length + ' noticias');
    comprueba('ni cinturon', !oido.naves.some((s) => idsRocas.includes(s.id)));
    const tardio = escucha();
    await hasta(() => tardio.init !== null, 8000);
    comprueba('y quien entra ahora no se entera por adelantado',
        tardio.init && !(tardio.init.noticias || []).some((n) => n.id === 'adm_banco_hallazgo'));
    tardio.cierra();

    console.log('');
    console.log('--- A su hora ---');
    const llego = await hasta(() => oido.noticias.some((n) => n.id === 'adm_banco_hallazgo'),
        EMPIEZA_EN + 15000);
    const cuando = Date.now();
    comprueba('el titular sale al empezar', llego,
        llego ? Math.round((cuando - (ahora + EMPIEZA_EN)) / 1000) + ' s despues de su hora' : 'no llego');
    comprueba('no antes', llego && cuando >= ahora + EMPIEZA_EN - 1000);
    const hayRocas = await hasta(() => oido.naves.some((s) => idsRocas.includes(s.id)), 8000);
    comprueba('y el cinturon aparece', hayRocas,
        oido.naves.filter((s) => idsRocas.includes(s.id)).length + ' de ' + idsRocas.length + ' rocas');
    await espera(7000);
    comprueba('el titular sale UNA vez',
        oido.noticias.filter((n) => n.id === 'adm_banco_hallazgo').length === 1,
        oido.noticias.filter((n) => n.id === 'adm_banco_hallazgo').length + ' veces');
    comprueba('la batalla de dentro de una hora sigue callada',
        !oido.noticias.some((n) => n.id === 'adm_banco_batalla'));

    console.log('');
    console.log('--- Anular ---');
    Buzon.deja({ accion: 'anular', id: 'adm_banco_hallazgo' });
    Buzon.deja({ accion: 'anular', id: 'adm_banco_batalla' });
    await hasta(() => Buzon.lee().length === 0, 12000);
    const anulaciones = Buzon.respuestas(100).filter((r) => r.carta && r.carta.accion === 'anular');
    const aH = anulaciones.find((r) => r.carta.id === 'adm_banco_hallazgo');
    const aB = anulaciones.find((r) => r.carta.id === 'adm_banco_batalla');
    comprueba('lo que ya ha empezado no se anula', aH && aH.resultado.ok === false, aH ? aH.resultado.razon : 'sin respuesta');
    comprueba('lo que falta por empezar, si', aB && aB.resultado.ok === true, aB ? aB.resultado.razon : 'sin respuesta');
    const cola2 = colaActual();
    comprueba('y desaparece de la cola del mundo',
        !cola2.some((e) => e.id === 'adm_banco_batalla') && cola2.some((e) => e.id === 'adm_banco_hallazgo'),
        cola2.map((e) => e.id).join(', '));
    oido.cierra();

    console.log('');
    console.log('--- Un reinicio no repite el titular ---');
    await mata();
    const guardado = colaActual().find((e) => e.id === 'adm_banco_hallazgo');
    comprueba('en el disco consta como anunciado', guardado && guardado.anunciado === true);
    arranca();
    await listo(PUERTO);
    const otra = escucha();
    await hasta(() => otra.init !== null, 8000);
    await espera(7000);
    comprueba('tras reiniciar no vuelve a sonar',
        !otra.noticias.some((n) => n.id === 'adm_banco_hallazgo'), otra.noticias.length + ' noticias');
    comprueba('pero quien entra ve lo que esta en marcha',
        otra.init && (otra.init.noticias || []).some((n) => n.id === 'adm_banco_hallazgo'));
    otra.cierra();
}

main()
    .catch((e) => comprueba('el banco llega al final', false, e.stack || e.message))
    .then(() => mata())
    .then(() => {
        restaura();
        if (fallos > 0) {
            console.log('');
            console.log('--- log del servidor (buzon/eventos) ---');
            console.log(log.split(/\r?\n/).filter((l) => /BUZON|EVENTOS|Error|at /.test(l)).slice(-30).join('\n'));
        }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(fallos === 0 ? 0 : 1);
    });
