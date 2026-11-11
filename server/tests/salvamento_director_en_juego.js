/**
 * EL SALVAMENTO EN TIERRA, POR TODO EL PLANETA Y POR EL DIRECTOR (19/10/2026)
 *
 *     node server/tests/salvamento_director_en_juego.js
 *
 * Un servidor de verdad, con datos temporales:
 *   - un paso `tierra` del director que ya toca (escrito en director.json antes
 *     de arrancar) se convierte en un incidente de tierra en el planeta del
 *     inicio, con su causa delante, y sale de la cola del director;
 *   - con el reloj de salvamento acelerado, en tierra hay varios a la vez
 *     (salv_tierra_por_planeta) y no se quedan pegados a la ciudad: se
 *     cuelgan de los pueblos.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_salv_director_'));
process.env.NAVES_DATA = DATOS;
const S = require('../salvamento');
const MUNDO = require('./_mundo');
const { listo } = require('./_mundo');
const PUERTO = 8217;
const PL = MUNDO.PRINCIPAL;
const CIUDAD = MUNDO.ciudad(PL);
const MOTIVO = 'La batalla sobre ' + CIUDAD.name + ' ha tenido una baja que no se ha quedado en el espacio.';

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(200); }
    return cond();
}

// El director, con un paso de tierra pendiente que empieza ya y el siguiente
// arco dentro de una hora (para que no meta nada mas durante el banco).
fs.writeFileSync(path.join(DATOS, 'director.json'), JSON.stringify({
    version: 1, proximo: Date.now() + 3600 * 1000, historial: [], frases: [],
    tierra: [{
        id: 'dir_banco_2', campana: 'dir_banco', titulo: 'Restos de la batalla', incidente: 'restos',
        sistema: MUNDO.INICIO, planetaId: PL.id, ciudadId: CIUDAD.id, ciudadNombre: CIUDAD.name,
        inicio: Date.now(), motivo: MOTIVO,
    }],
}));

let servidor = null;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            NAVES_SALVAMENTO_TICK_MS: '1500', NAVES_SALVAMENTO_PROBABILIDAD: '1' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (d) => {
        for (const l of String(d).split('\n')) if (/\[SALVAMENTO\]/.test(l)) process.stdout.write('       ' + l.trim() + '\n');
    });
    servidor.stderr.on('data', (d) => process.stdout.write('       [srv!] ' + d));
}
function mata() {
    return new Promise((res) => {
        if (!servidor) return res();
        const plazo = setTimeout(res, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        servidor.kill();
    });
}
function conecta() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const est = { lista: [], noticias: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoSalvaDir', password: 'BancoSalvaDir123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') resolve({ ws, est });
            if (m.type === 's_salvamento') est.lista = m.incidentes || [];
            if (m.type === 's_salvamento_noticia') est.noticias.push(m);
        });
    });
}

(async () => {
    arranca(); await listo(PUERTO);
    const c = await conecta();
    const deTierra = () => c.est.lista.filter((x) => x.medio === 'tierra' && x.planetId === PL.id);

    console.log('--- El paso de tierra del director');
    const conMotivo = () => deTierra().find((x) => x.texto.includes(MOTIVO));
    comprueba('se convierte en un incidente de tierra', await hasta(() => !!conMotivo(), 20000), conMotivo() ? conMotivo().texto : '');
    const inc = conMotivo();
    comprueba('  de restos, con la causa tras el icono', !!inc && inc.tipo === 'restos' && /^\S+ La batalla sobre /u.test(inc.texto));
    comprueba('  y la noticia sale al sistema', c.est.noticias.some((n) => n.texto.includes(MOTIVO)));
    const dir = JSON.parse(fs.readFileSync(path.join(DATOS, 'director.json'), 'utf8'));
    comprueba('  y sale de la cola del director', Array.isArray(dir.tierra) && dir.tierra.length === 0, JSON.stringify(dir.tierra));

    console.log('--- Varios a la vez, por todo el planeta');
    const tope = S.MAX_TIERRA_POR_PLANETA;
    comprueba('en tierra llega a su tope, mas el del director', await hasta(() => deTierra().length >= tope + 1, 30000),
        deTierra().length + ' en tierra');
    await espera(4000);
    comprueba('  y no pasa de el', deTierra().length <= tope + 1, deTierra().length + ' en tierra');
    const lejos = deTierra().map((x) => S.arco([x.nx, x.ny, x.nz], MUNDO.norma ? MUNDO.norma([CIUDAD.nx, CIUDAD.ny, CIUDAD.nz])
        : [CIUDAD.nx, CIUDAD.ny, CIUDAD.nz], PL.radius));
    comprueba('  repartidos: alguno a mas de 10 km de la ciudad', lejos.some((m) => m > 10000),
        lejos.map((m) => Math.round(m / 1000) + ' km').join(', '));
    comprueba('  y las noticias nombran pueblos, no solo la ciudad',
        deTierra().some((x) => !x.texto.includes(' de ' + CIUDAD.name + '.') && !x.texto.includes(' de ' + CIUDAD.name + ' ')),
        deTierra().map((x) => (x.texto.match(/ de ([^.]+)\./) || [])[1]).join(' | '));

    c.ws.close();
    await mata();
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => {
    console.log('ERROR ' + (e && e.stack));
    await mata();
    process.exit(1);
});
