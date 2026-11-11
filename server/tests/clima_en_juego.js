/**
 * EL CLIMA CON EFECTO, CON UN SERVIDOR DE VERDAD (19/10/2026)
 *
 *     node server/tests/clima_en_juego.js
 *
 * Datos temporales, con ventanas de clima de un minuto y mal tiempo seguro
 * (ajustes.json escrito antes de arrancar), el reloj de salvamento rapido y
 * el de los contratos acelerado:
 *   - al acabar cada tormenta de polvo o ventisca nacen restos o zulos en
 *     esa comarca, con la causa en la noticia, aparte del tope normal y sin
 *     pasar de clima_salv_max por planeta;
 *   - en el planeta del inicio, el pueblo bajo el temporal gasta mas que uno
 *     de fuera, y su demanda sale URGENTE "por la tormenta de polvo" en los
 *     tablones (c_contratos_pide).
 * (El radar y la radio no pasan por la red: van en tests/clima.js y en la
 * paridad tests/clima_paridad.js.)
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_clima_juego_'));
process.env.NAVES_DATA = DATOS;
fs.writeFileSync(path.join(DATOS, 'ajustes.json'), JSON.stringify({ valores: {
    clima_ventana_s: 60, clima_prob: 1, clima_salv_prob: 1, clima_salv_max: 2,
} }));
const Clima = require('../clima');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const MUNDO = require('./_mundo');
const { listo } = require('./_mundo');
const PUERTO = 8219;
const PL = MUNDO.PRINCIPAL;

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const fin = Date.now() + ms;
    while (Date.now() < fin) { if (cond()) return true; await espera(250); }
    return cond();
}

// Los pueblos del planeta del inicio, como los genera server.js: uno bajo
// tormentas (comarca de sabana) y otro sin clima ninguno.
const pl = Object.assign({}, PL);
pl.cities = Cities.generateCities(pl);
pl.puestos = Puestos.generaPuestos(pl, pl.cities, Cities.generateDeposits(pl));
const dir = (p) => [p.nx, p.ny, p.nz];
const CON = Clima.pueblosEn(pl, 'sabana')[0];
const SIN = pl.puestos.find((p) => { const c = Clima.pliega(require('../comarcas').pesos(pl, dir(p))); return c.sabana + c.pantano + c.aurora < 0.001; });

let servidor = null;
let errores = 0;
function arranca() {
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS,
            NAVES_SALVAMENTO_TICK_MS: '1500', NAVES_TEST_ACELERA: '150' }),
        cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', (d) => {
        for (const l of String(d).split('\n')) {
            if (/\[SALVAMENTO\].*(tormenta|ventisca)/i.test(l)) process.stdout.write('       ' + l.trim().slice(0, 200) + '\n');
            if (/TypeError|ReferenceError|error en/i.test(l)) { errores++; process.stdout.write('       [srv] ' + l.trim() + '\n'); }
        }
    });
    servidor.stderr.on('data', (d) => { if (/Error/.test(String(d))) errores++; process.stdout.write('       [srv!] ' + d); });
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
        const est = { lista: [], noticias: [], tablones: {} };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: 'PilotoClima', password: 'BancoClima123' })));
        ws.on('message', (b) => {
            const m = JSON.parse(b.toString());
            if (m.type === 's_auth_success') resolve({ ws, est });
            if (m.type === 's_salvamento') est.lista = m.incidentes || [];
            if (m.type === 's_salvamento_noticia') est.noticias.push(m);
            if (m.type === 's_contratos') est.tablones[m.puestoId] = m;
        });
    });
}

(async () => {
    comprueba('el planeta del inicio tiene un pueblo bajo tormentas y otro sin clima', !!CON && !!SIN,
        `${CON && CON.nombre} / ${SIN && SIN.nombre}`);
    arranca(); await listo(PUERTO);
    const c = await conecta();
    const delClima = () => c.est.lista.filter((x) => x.medio === 'tierra' && /tormenta de polvo|ventisca/i.test(x.texto));

    console.log('--- Tras la tormenta, restos o zulos');
    comprueba('al acabar un episodio nacen incidentes del clima', await hasta(() => delClima().length > 0, 80000),
        delClima().map((x) => `${x.tipo} en ${x.planetId}`).join(', '));
    const uno = delClima()[0];
    if (uno) {
        comprueba('  restos o zulo, con la causa tras el icono', ['restos', 'zulo'].includes(uno.tipo)
            && /^\S+ (La|Al|El|Tras|Una)\b/u.test(uno.texto), uno.texto.slice(0, 160));
        comprueba('  y la noticia sale al sistema', c.est.noticias.some((n) => n.id === uno.id));
        const p = MUNDO.planeta(uno.planetId);
        const k = Clima.pliega(require('../comarcas').pesos(p, [uno.nx, uno.ny, uno.nz]));
        comprueba('  dentro de su comarca (sabana para tormenta, aurora para ventisca)',
            /tormenta/i.test(uno.texto) ? k.sabana > 0.3 : k.aurora > 0.3, JSON.stringify({ sabana: +k.sabana.toFixed(2), aurora: +k.aurora.toFixed(2) }));
    }
    // Tres minutos de episodios (uno por minuto): no se acumulan sin fin.
    await espera(130000);
    const porPlaneta = {};
    for (const x of delClima()) porPlaneta[x.planetId] = (porPlaneta[x.planetId] || 0) + 1;
    comprueba('nunca mas de clima_salv_max (2) por planeta', Object.values(porPlaneta).every((n) => n <= 2) && Object.keys(porPlaneta).length > 0,
        JSON.stringify(porPlaneta));
    const normales = c.est.lista.filter((x) => x.medio === 'tierra' && x.planetId === PL.id && !/tormenta de polvo|ventisca/i.test(x.texto));
    comprueba('y los corrientes siguen a lo suyo (su tope aparte)', normales.length <= 4, `${normales.length} corrientes en ${PL.id}`);

    console.log('--- El temporal y las existencias');
    for (const p of pl.puestos) c.ws.send(JSON.stringify({ type: 'c_contratos_pide', puestoId: p.id }));
    await hasta(() => pl.puestos.every((p) => c.est.tablones[p.id]), 10000);
    const media = (o) => { const v = Object.values(o || {}); return v.reduce((a, b) => a + b, 0) / Math.max(1, v.length); };
    const sCon = media(c.est.tablones[CON.id] && c.est.tablones[CON.id].necesita);
    const sSin = media(c.est.tablones[SIN.id] && c.est.tablones[SIN.id].necesita);
    comprueba(`el pueblo bajo la tormenta (${CON.nombre}) se ha quedado con menos que el de fuera (${SIN.nombre})`, sCon < sSin - 5,
        `${sCon.toFixed(1)} contra ${sSin.toFixed(1)}`);
    const hacia = [];
    for (const p of pl.puestos) for (const o of (c.est.tablones[p.id] || {}).ofertas || []) if (o.destino === CON.id) hacia.push(o);
    const urg = hacia.filter((o) => o.urgente);
    comprueba('sus contratos salen como DEMANDA URGENTE', urg.length > 0, `${urg.length} de ${hacia.length}`);
    comprueba('  y dicen que es por la tormenta de polvo', urg.some((o) => o.clima === 'tormenta de polvo'), urg.map((o) => o.clima || '-').join(', '));
    comprueba('sin errores en el servidor', errores === 0, `${errores}`);

    c.ws.close();
    await mata();
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})().catch(async (e) => {
    console.log('ERROR ' + (e && e.stack));
    await mata();
    process.exit(1);
});
