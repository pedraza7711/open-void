/**
 * UNA PARTIDA CON UNA NAVE RETIRADA, CON UN SERVIDOR DE VERDAD
 *
 *     node server/tests/nave_retirada_en_juego.js
 *
 * Todos vuelan la Freelancer (naves.js): quien tenia un crucero, al entrar,
 * pasa a la Freelancer con el precio devuelto, su carga se reacomoda en la
 * bodega nueva (estaba colocada en la del crucero) y la decoracion que no
 * cabe vuelve al inventario. Y se le avisa.
 */
const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8096;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
const RAIZ = path.join(__dirname, '..');
const DATOS = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_retirada_'));
const Bodegas = require('../bodegas.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}
const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function arranca() {
    return spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env: Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DATA: DATOS }),
        cwd: RAIZ, stdio: ['ignore', 'ignore', 'ignore'],
    });
}
function mata(s) {
    return new Promise((res) => {
        const plazo = setTimeout(res, 4000);
        s.on('exit', () => { clearTimeout(plazo); setTimeout(res, 300); });
        s.kill();
    });
}
function conecta(nombre, clave) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const st = { yo: '', token: '', cola: [], cajas: null };
        ws.on('open', () => ws.send(JSON.stringify({ type: 'c_auth', name: nombre, password: clave })));
        ws.on('message', (b) => {
            let m; try { m = JSON.parse(b.toString()); } catch (e) { return; }
            if (m.type === 's_auth_success') st.token = m.token;
            if (m.type === 's_init') st.yo = m.playerId;
            if (m.type === 's_cajas') st.cajas = m.cajas;
            if (m.type !== 's_world_state') st.cola.push(m);
        });
        ws.on('error', reject);
        const t0 = Date.now();
        const mira = setInterval(() => {
            if (st.yo && st.token) { clearInterval(mira); resolve({ ws, st }); }
            else if (Date.now() - t0 > 6000) { clearInterval(mira); reject(new Error('sin s_init')); }
        }, 50);
    });
}

function caja(id, token, talla, kg, x, z) {
    return {
        id, producto: 'componentes', nombre: 'Componentes', categoria: 'normal', talla, kg, valor: 100,
        fragilidad: 0.15, temp: null, token, contratoId: '', empresaId: '', origen: '', destino: '',
        estado: 100, siempreAmarrada: false, historial: [{ t: Date.now(), suceso: 'cargada', lugar: 'bodega' }],
        // Donde estaba en la bodega del CRUCERO (x 3,1-9,9; z -7,5 a -2,4).
        ubicacion: { tipo: 'bodega', token, x, y: 0.08, z, giro: 0, zona: 'bodega', amarrada: true, anclaje: [x, z] },
    };
}

(async () => {
    let s = arranca(); await listo(PUERTO);
    let a = await conecta('Retirado', 'BancoRetirado1');
    const token = a.st.token;
    a.ws.close();
    await mata(s);

    // La partida vieja: un crucero con 8 cajas en su bodega y dos piezas de
    // decoracion, una en la sala del fondo del crucero que en la Freelancer
    // es el pasillo alto (x 22).
    const pj = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const f = pj.jugadores[token];
    f.shipModel = 'crucero';
    f.credits = 500;
    f.decoNave = [{ id: 'n1', tipo: 'nv_bitacora', x: 12.0, y: 0.08, z: 1.0, giro: 0 },
        { id: 'n2', tipo: 'nv_extintor', x: 22.0, y: 1.2, z: 0.0, giro: 0 }];
    f.decoNaveSeq = 2;
    fs.writeFileSync(path.join(DATOS, 'players.json'), JSON.stringify(pj));
    const cajas = {};
    for (let i = 0; i < 8; i++) {
        cajas['R' + i] = caja('R' + i, token, 'M', 100, 3.6 + (i % 4) * 1.1, -6.9 + Math.floor(i / 4) * 1.1);
    }
    fs.writeFileSync(path.join(DATOS, 'cajas.json'), JSON.stringify({ version: 1, seq: 100, cajas }));

    s = arranca(); await listo(PUERTO);
    a = await conecta('Retirado', 'BancoRetirado1');
    await espera(800);
    a.ws.send(JSON.stringify({ type: 'c_cajas_pide' }));
    await espera(500);
    const aviso = a.st.cola.find((m) => m.type === 's_contrato_evento' && m.tipo === 'nave_retirada');
    comprueba('avisa del cambio de nave', !!aviso, aviso ? aviso.texto : '');
    a.ws.close();
    await mata(s);

    const pj2 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8'));
    const f2 = pj2.jugadores[token];
    comprueba('ahora vuela la Freelancer', f2.shipModel === 'scout', f2.shipModel);
    comprueba('con el precio del crucero devuelto', f2.credits === 500 + 18000, f2.credits);
    comprueba('la decoracion que cabe se queda', (f2.decoNave || []).some((o) => o.id === 'n1'));
    comprueba('la que no, vuelve al inventario', !(f2.decoNave || []).some((o) => o.id === 'n2')
        && Number((f2.decoInv || {}).nv_extintor) === 1, JSON.stringify(f2.decoInv));
    const cj = JSON.parse(fs.readFileSync(path.join(DATOS, 'cajas.json'), 'utf8')).cajas;
    const ship = { shipModel: 'scout' };
    const puestas = [];
    let bien = true;
    for (let i = 0; i < 8; i++) {
        const c = cj['R' + i];
        const u = c.ubicacion;
        const v = Bodegas.validaCaja(ship, puestas, c, u.x, u.z, u.giro, { sinPeso: true });
        if (u.tipo !== 'bodega' || !v.ok || Math.abs(v.y - u.y) > 1e-6) { bien = false; console.log('    ', c.id, JSON.stringify(u), v.motivo); }
        puestas.push(c);
    }
    comprueba('las 8 cajas, en sitios validos de la bodega de la Freelancer', bien);
    comprueba('sueltas (no hay anclajes donde estaban)', Object.values(cj).every((c) => !c.ubicacion.amarrada));

    s = arranca(); await listo(PUERTO);
    a = await conecta('Retirado', 'BancoRetirado1');
    await espera(800);
    comprueba('una sola vez: al volver a entrar no avisa de nuevo',
        !a.st.cola.some((m) => m.type === 's_contrato_evento' && m.tipo === 'nave_retirada'));
    a.ws.close();
    await mata(s);
    const f3 = JSON.parse(fs.readFileSync(path.join(DATOS, 'players.json'), 'utf8')).jugadores[token];
    comprueba('ni devuelve el dinero otra vez', f3.credits === 18500, f3.credits);

    try { fs.rmSync(DATOS, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})().catch((e) => { console.log('ERROR', e); process.exit(1); });
