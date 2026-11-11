// VIAJEROS QUE SALTAN A OTRO SISTEMA, contra un servidor de verdad (fase 5 de pasajeros)
//
//     node server/tests/viajeros_salto_en_juego.js
//
// Un piloto con asientos de pasaje, la licencia de pasaje y reputacion embarca un encargo (el banco:
// c_viajeros_prueba, NAVES_TEST_CAJAS=1) y salta con la palanca a un sistema generado al alcance
// (como galaxia_en_juego.js). Comprueba:
//   - los viajeros siguen a bordo al llegar al otro sistema (viven en el servidor);
//   - el salto les cuesta (evento 'salto' con su frase; el miedoso pierde confort);
//   - el sistema de inicio es de alta seguridad: la aduana de pasaje cobra su tasa (evento 'aduana'
//     y `aduana` en el encargo, que sale en el recibo al cobrar).
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');
const Cities = require('../planet_cities.js');
const Puestos = require('../puestos.js');
const M = require('./_mundo');

const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_viajeros_salto_'));
const PUERTO = 8199;
const NOMBRE = 'PilotoSalto', CLAVE = 'BancoSalto123';
const ASIENTOS = { decoNaveSeq: 3, regaloAsientos: true, decoNave: [
    { id: 'n1', tipo: 'ps_banco_pasaje', x: 8.5, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n2', tipo: 'ps_butaca', x: 6.0, y: 0.08, z: -3.0, giro: Math.PI },
    { id: 'n3', tipo: 'ps_butaca_acolchada', x: 4.0, y: 0.08, z: -3.0, giro: Math.PI },
] };

let fallos = 0;
const comprueba = (n, ok, d = '') => { if (!ok) fallos++; console.log(`  ${ok ? 'OK ' : 'MAL'}  ${n}${d ? '   ' + d : ''}`); };
const espera = (ms) => new Promise((r) => setTimeout(r, ms));
async function hasta(cond, ms) {
    const t0 = Date.now();
    while (Date.now() - t0 < ms) { if (cond()) return true; await espera(100); }
    return cond();
}
let srv = null;
const arranca = () => { srv = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
    env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS, NAVES_TEST_CAJAS: '1',
        NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }), cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'] }); };
const mata = () => new Promise((res) => {
    if (!srv) return res();
    const plazo = setTimeout(res, 4000);
    srv.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
    srv.kill(); srv = null;
});

function entra() {
    return new Promise((resolve) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO, { maxPayload: 64 * 1024 * 1024 });
        const c = { ws, token: null, sistema: null, mapa: null, viajeros: null, eventos: [], saltos: [] };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: NOMBRE, password: CLAVE })));
        ws.on('message', (b) => {
            const d = JSON.parse(b.toString());
            if (d.type === 's_auth_success') { c.token = d.token; resolve(c); }
            else if (d.type === 's_system_changed') c.sistema = d.systemId;
            else if (d.type === 's_mapa_galaxia') c.mapa = d;
            else if (d.type === 's_viajeros') c.viajeros = d;
            else if (d.type === 's_viajeros_evento') c.eventos.push(...d.eventos);
            else if (d.type === 's_salto') {
                c.saltos.push(d);
                if (d.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            }
        });
    });
}

(async () => {
    const planeta = Object.assign({}, M.PRINCIPAL);
    const ps = Puestos.generaPuestos(planeta, M.ciudades(planeta), Cities.generateDeposits(planeta), Cities.generatePOIs(planeta));
    arranca();
    await M.listo(PUERTO);
    let c = await entra();
    const token = c.token;
    c.ws.close();
    await mata();
    const f = path.join(DATOS, 'players.json');
    const pj = JSON.parse(fs.readFileSync(f, 'utf8'));
    Object.assign(pj.jugadores[token], ASIENTOS, { credits: 50000, licencias: ['pasaje'],
        reputacion: { general: 60, empresas: {} } });
    fs.writeFileSync(f, JSON.stringify(pj));
    arranca();
    await M.listo(PUERTO);
    c = await entra();
    const manda = (o) => c.ws.send(JSON.stringify(o));
    await espera(1500);

    console.log('--- Embarcan ---');
    manda({ type: 'c_viajeros_prueba', que: 'embarca', puestoId: ps[0].id, tipos: ['miedoso', 'apurado', 'turista'] });
    const a = () => (c.viajeros ? c.viajeros.activos : []).flatMap((x) => x.viajeros).filter((v) => v.estado === 'a_bordo');
    comprueba('tres viajeros a bordo', await hasta(() => a().length === 3, 8000), `${a().length}`);
    const miedosoAntes = (a().find((v) => v.tipo === 'miedoso') || {}).confort;

    console.log('--- El salto ---');
    manda({ type: 'c_mapa_galaxia' });
    await hasta(() => c.mapa, 5000);
    const destino = (c.mapa.estrellas || []).find((e) => !e.nucleo && e.distancia <= c.mapa.rango);
    comprueba('hay un sistema al alcance', !!destino, destino ? destino.id : '');
    if (destino) manda({ type: 'c_salto', destino: destino.id });
    comprueba('salta a otro sistema', await hasta(() => c.sistema === (destino && destino.id), 40000), String(c.sistema));
    await espera(2500);
    const salto = c.eventos.find((e) => e.tipo === 'salto');
    comprueba('el salto les cuesta, y alguien lo dice', !!salto, salto ? `${salto.nombre}: «${salto.texto}»` : '');
    const aduana = c.eventos.find((e) => e.tipo === 'aduana');
    comprueba('la aduana de pasaje cobra su tasa (inicio: alta seguridad)', !!aduana && aduana.ok && aduana.tasa > 0, aduana ? aduana.texto : '');
    manda({ type: 'c_viajeros_pide' });
    await espera(1500);
    comprueba('siguen a bordo en el otro sistema', a().length === 3, `${a().length}`);
    const mi = a().find((v) => v.tipo === 'miedoso');
    comprueba('y el miedoso lo ha notado', mi && mi.confort < miedosoAntes, mi ? `${miedosoAntes} -> ${mi.confort}` : '');
    const act = (c.viajeros.activos || [])[0] || {};
    comprueba('la tasa queda apuntada en el encargo', act.aduana > 0, `${act.aduana} cr`);
    c.ws.close();
    await mata();
    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
    process.exit(fallos ? 1 : 0);
})();
