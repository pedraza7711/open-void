/**
 * DECORAR CONTRA UN SERVIDOR DE VERDAD
 *
 *     node server/tests/decoracion_en_juego.js
 *
 * Levanta un servidor propio con su carpeta de datos, siembra dos casas de
 * dos dueños distintos y comprueba, por la red y con dos clientes:
 *
 *   1. Que sin estar a pie no se puede amueblar (la regla de cercania).
 *   2. Que el dueño coloca, mueve y quita, que cada cambio se contesta al
 *      que lo pide y se AVISA A TODOS los del sistema, y que un cambio
 *      rechazado no avisa a nadie.
 *   3. Que un jugador solo toca SU casa: el de la otra casa amuebla la
 *      suya sin alterar la primera, y uno sin casa no puede nada.
 *   4. Que los mensajes mal formados no tumban al servidor.
 *   5. Que ráfagas de peticiones no rompen los ids ni el orden.
 *   6. Que todo sobrevive a un reinicio del servidor y se le manda a
 *      quien entra despues, y que el token del dueño no viaja nunca.
 *
 * La regla de "estar a pie y cerca" no se puede probar por la red aqui:
 * exige tener la nave POSADA en la superficie, y aterrizar de verdad es
 * una maniobra que ningun banco de este proyecto simula. Se prueba en su
 * forma negativa -sin estar a pie se rechaza- contra el servidor, y en su
 * forma completa en tests/decoracion.js contra el modulo. El resto de
 * pruebas arrancan el servidor con NAVES_DECO_SIN_CERCANIA=1, que existe
 * SOLO para esto.
 */

const { spawn } = require('child_process');
const path = require('path');
const fs = require('fs');
const os = require('os');
const WebSocket = require('ws');

const PUERTO = 8098;
// Espera a que el servidor acabe de cargar el sistema de inicio (~10 s): _mundo.js.
const { listo } = require('./_mundo');
// Las parcelas de las casas: de verdad, en el planeta del sistema de inicio (_mundo.js).
const MUNDO_CASAS = require('./_mundo');
const parcelaCasa = (k) => { const p = MUNDO_CASAS.parcela(MUNDO_CASAS.PRINCIPAL, k);
    return { systemId: MUNDO_CASAS.INICIO, planetId: MUNDO_CASAS.PRINCIPAL.id, nx: p.nx, ny: p.ny, nz: p.nz,
        platformRadius: p.platformRadius, talud: p.talud, deckRadius: p.deckRadius, baseRadius: p.baseRadius }; };
const RAIZ = path.join(__dirname, '..');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_deco_red_'));

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

let servidor = null;
function arranca(sinCercania) {
    const env = Object.assign({}, process.env, { PORT: String(PUERTO), NAVES_DECO_TODO: '1' });
    if (sinCercania) env.NAVES_DECO_SIN_CERCANIA = '1';
    else delete env.NAVES_DECO_SIN_CERCANIA;
    servidor = spawn(process.execPath, [path.join(RAIZ, 'server.js')], {
        env, cwd: RAIZ, stdio: ['ignore', 'pipe', 'pipe'],
    });
    servidor.stdout.on('data', () => {});
    servidor.stderr.on('data', () => {});
}
function mata() {
    return new Promise((resolve) => {
        if (!servidor) return resolve();
        const plazo = setTimeout(resolve, 4000);
        servidor.on('exit', () => { clearTimeout(plazo); setTimeout(resolve, 400); });
        servidor.kill();
        servidor = null;
    });
}
function acaba(codigo) {
    mata().then(() => {
        try { fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true }); } catch (e) { /* limpieza */ }
        console.log('');
        console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
        process.exit(codigo);
    });
}
const espera = (ms) => new Promise((res) => setTimeout(res, ms));

function conecta(nombre, token) {
    return new Promise((resolve, reject) => {
        const ws = new WebSocket('ws://127.0.0.1:' + PUERTO);
        const est = { token: '', crudos: [], catalogo: null, casas: [], cambios: [], resultados: [] };
        ws.on('open', () => ws.send(JSON.stringify(
            token ? { type: 'c_auth', name: nombre, password: 'BancoDeco123', token }
                  : { type: 'c_auth', name: nombre, password: 'BancoDeco123' })));
        ws.on('message', (bruto) => {
            const texto = bruto.toString();
            let m;
            try { m = JSON.parse(texto); } catch (e) { return; }
            if (m.type === 's_auth_success') est.token = m.token;
            if (m.type === 's_deco_catalog') est.catalogo = m.objetos;
            if (m.type === 's_init' || m.type === 's_housing_list') {
                est.crudos.push(texto);
                // Las de TODOS los planetas: un sistema tiene varios, y quedarse con las
                // del ultimo dejaba las de un planeta pisadas por las de otro.
                est.casas = [];
                for (const pid of Object.keys(m.planetCities || {})) {
                    est.casas.push(...(m.planetCities[pid].houses || []));
                }
            }
            if (m.type === 's_deco_cambio') { est.cambios.push(m); est.crudos.push(texto); }
            if (m.type === 's_deco_result') { est.resultados.push(m); est.crudos.push(texto); }
        });
        ws.on('error', reject);
        setTimeout(() => resolve({ ws, est }), 1200);
    });
}

// Manda una peticion y devuelve su respuesta.
async function pide(cli, msg) {
    const antes = cli.est.resultados.length;
    cli.ws.send(JSON.stringify(msg));
    for (let i = 0; i < 40; i++) {
        await espera(50);
        if (cli.est.resultados.length > antes) return cli.est.resultados[cli.est.resultados.length - 1];
    }
    return null;
}

const casaA = (tok, obj) => ({
    id: 'casa_A', ownerToken: tok, ownerName: 'DuenoA', ...parcelaCasa(0),
    
    seed: 1, nivel: 1, objetos: obj || [], createdAt: Date.now(),
});
const casaB = (tok) => ({
    id: 'casa_B', ownerToken: tok, ownerName: 'DuenoB', ...parcelaCasa(1),
    
    seed: 2, nivel: 1, objetos: [], createdAt: Date.now(),
});

async function main() {
    // --- Se consiguen dos tokens reales ---
    arranca(false);
    await listo(PUERTO);
    let a = await conecta('DuenoA');
    let b = await conecta('DuenoB');
    const tokA = a.est.token;
    const tokB = b.est.token;
    a.ws.close(); b.ws.close();
    await espera(300);
    await mata();

    fs.writeFileSync(path.join(process.env.NAVES_DATA, 'viviendas.json'),
        JSON.stringify({ version: 1, casas: [casaA(tokA), casaB(tokB)] }));

    console.log('--- Sin estar a pie no se amuebla ---');
    arranca(false);
    await listo(PUERTO);
    a = await conecta('DuenoA', tokA);
    comprueba('el dueño entra y recibe el catalogo', Array.isArray(a.est.catalogo) && a.est.catalogo.length >= 150,
        a.est.catalogo ? String(a.est.catalogo.length) : 'sin catalogo');
    let r = await pide(a, { type: 'c_deco_place', tipo: 'sofa', x: -2, z: -1, giro: 0 });
    comprueba('colocar sin estar a pie se rechaza', r && r.ok === false && r.motivo === 'no_estas_a_pie', r && r.motivo);
    comprueba('y no cambia nada en la casa', a.est.cambios.length === 0);
    a.ws.close();
    await espera(300);
    await mata();

    console.log('');
    console.log('--- El dueño amuebla, y se avisa a todos ---');
    arranca(true);
    await listo(PUERTO);
    a = await conecta('DuenoA', tokA);
    b = await conecta('DuenoB', tokB);
    const extra = await conecta('Visitante' + Date.now());
    r = await pide(a, { type: 'c_deco_place', tipo: 'sofa', x: -2, z: -1, giro: 0.5 });
    comprueba('colocar un sofa', r && r.ok === true, r && r.motivo);
    const sofa = r && r.obj;
    comprueba('devuelve id y posicion', sofa && /^d/.test(sofa.id) && sofa.x === -2 && sofa.z === -1);
    await espera(300);
    comprueba('el dueño recibe el aviso', a.est.cambios.some((c) => c.op === 'place' && c.obj.id === sofa.id));
    comprueba('el otro dueño lo recibe tambien', b.est.cambios.some((c) => c.op === 'place' && c.obj.id === sofa.id));
    comprueba('y un visitante sin casa', extra.est.cambios.some((c) => c.op === 'place' && c.obj.id === sofa.id));
    comprueba('el aviso dice de que casa es', a.est.cambios[0] && a.est.cambios[0].casaId === 'casa_A');

    const nAntes = a.est.cambios.length;
    r = await pide(a, { type: 'c_deco_place', tipo: 'sofa', x: -2, z: 0.1, giro: 0 });
    comprueba('colocar pisando a medias se rechaza', r && r.ok === false && r.motivo === 'ocupado', r && r.motivo);
    comprueba('dice con quien se choca', r && r.con === sofa.id, r && r.con);
    await espera(200);
    comprueba('un rechazo NO se avisa a nadie', a.est.cambios.length === nAntes && extra.est.cambios.length === 1);

    r = await pide(a, { type: 'c_deco_move', id: sofa.id, x: 1.5, z: -1.5, giro: 1.0 });
    comprueba('mover el sofa', r && r.ok === true && r.obj.x === 1.5 && r.obj.giro === 1, r && r.motivo);
    await espera(200);
    comprueba('el movimiento se avisa', extra.est.cambios.some((c) => c.op === 'move' && c.obj.id === sofa.id && c.obj.x === 1.5));

    r = await pide(a, { type: 'c_deco_place', tipo: 'tapiz_desierto', x: 0.3, z: -3.0, giro: 3.0 });
    comprueba('un tapiz de pared se ajusta al muro', r && r.ok === true && r.obj.z < -3.2, r && (r.motivo || 'z=' + r.obj.z));
    const tapiz = r && r.obj;
    r = await pide(a, { type: 'c_deco_place', tipo: 'fuente', x: 0, z: 0, giro: 0 });
    comprueba('una fuente dentro de casa se rechaza', r && r.ok === false && r.motivo === 'solo_exterior', r && r.motivo);
    r = await pide(a, { type: 'c_deco_place', tipo: 'fuente', x: 0, z: 12, giro: 0 });
    comprueba('y en el jardin se acepta', r && r.ok === true, r && r.motivo);

    r = await pide(a, { type: 'c_deco_remove', id: tapiz.id });
    comprueba('quitar el tapiz', r && r.ok === true, r && r.motivo);
    await espera(200);
    comprueba('quitar tambien se avisa', extra.est.cambios.some((c) => c.op === 'remove' && c.obj.id === tapiz.id));
    r = await pide(a, { type: 'c_deco_remove', id: tapiz.id });
    comprueba('quitarlo otra vez se rechaza', r && r.ok === false && r.motivo === 'no_existe', r && r.motivo);

    console.log('');
    console.log('--- Cada uno toca solo lo suyo ---');
    r = await pide(extra, { type: 'c_deco_place', tipo: 'sofa', x: -2, z: -1, giro: 0 });
    comprueba('quien no tiene casa no puede amueblar', r && r.ok === false && r.motivo === 'no_tienes_casa', r && r.motivo);
    r = await pide(b, { type: 'c_deco_move', id: sofa.id, x: 0, z: 0, giro: 0 });
    comprueba('el dueño de OTRA casa no puede mover un mueble ajeno', r && r.ok === false && r.motivo === 'no_existe', r && r.motivo);
    r = await pide(b, { type: 'c_deco_remove', id: sofa.id });
    comprueba('ni quitarlo', r && r.ok === false && r.motivo === 'no_existe', r && r.motivo);
    r = await pide(b, { type: 'c_deco_place', tipo: 'cama', x: 0, z: -1, giro: 0 });
    comprueba('pero si amueblar la suya', r && r.ok === true, r && r.motivo);
    await espera(200);
    comprueba('y ese aviso dice que es de la casa B', a.est.cambios.some((c) => c.casaId === 'casa_B' && c.obj.tipo === 'cama'));

    console.log('');
    console.log('--- Apilar: una planta sobre una mesa ---');
    r = await pide(a, { type: 'c_deco_place', tipo: 'mesa', x: 3, z: 1, giro: 0 });
    comprueba('colocar una mesa', r && r.ok === true, r && r.motivo);
    const mesa = r && r.obj;
    r = await pide(a, { type: 'c_deco_place', tipo: 'planta', x: 3, z: 1, giro: 0 });
    comprueba('una planta encima queda apoyada en ella', r && r.ok === true && r.obj.sobre === mesa.id && Math.abs(r.obj.y - 0.77) < 0.01, JSON.stringify(r && (r.obj || r.motivo)));
    const planta = r && r.obj;
    await espera(250);
    comprueba('el visitante recibe la planta con su altura y su soporte', extra.est.cambios.some((c) => c.op === 'place' && c.obj.id === planta.id && c.obj.sobre === mesa.id && Math.abs(c.obj.y - 0.77) < 0.01));
    const nAvisos = extra.est.cambios.length;
    r = await pide(a, { type: 'c_deco_remove', id: mesa.id });
    comprueba('la mesa con la planta encima no se quita', r && r.ok === false && r.motivo === 'tiene_encima' && r.con === planta.id, r && r.motivo);
    await espera(200);
    comprueba('y ese rechazo no se avisa', extra.est.cambios.length === nAvisos);
    r = await pide(a, { type: 'c_deco_place', tipo: 'planta', x: 3.7, z: 1, giro: 0 });
    comprueba('una segunda planta donde ya hay otra encima de la mesa: ocupado', r && r.ok === false && r.motivo === 'ocupado', r && r.motivo);
    r = await pide(a, { type: 'c_deco_move', id: mesa.id, x: 2.8, z: 0.9, giro: Math.PI / 2 });
    comprueba('mover la mesa arrastra la planta', r && r.ok === true && r.hijos.length === 1 && r.hijos[0].id === planta.id, r && r.motivo);
    await espera(250);
    const movs = extra.est.cambios.filter((c) => c.op === 'move' && (c.obj.id === planta.id || c.obj.id === mesa.id));
    const ultimoPlanta = movs.filter((c) => c.obj.id === planta.id).pop();
    comprueba('el visitante ve moverse la mesa Y la planta', movs.some((c) => c.obj.id === mesa.id) && !!ultimoPlanta && ultimoPlanta.obj.sobre === mesa.id);
    comprueba('la planta sigue a la altura de la mesa', ultimoPlanta && Math.abs(ultimoPlanta.obj.y - 0.77) < 0.01 && Math.abs(ultimoPlanta.obj.x - 2.8) < 0.5);
    r = await pide(a, { type: 'c_deco_move', id: planta.id, x: -3.5, z: 2.4, giro: 0 });
    comprueba('bajar la planta de la mesa al suelo', r && r.ok === true && r.obj.sobre === '' && r.obj.y === 0, r && r.motivo);
    await pide(a, { type: 'c_deco_move', id: mesa.id, x: 3, z: 1, giro: 0 });
    r = await pide(a, { type: 'c_deco_move', id: planta.id, x: 3, z: 1, giro: 0 });
    comprueba('y volver a subirla', r && r.ok === true && r.obj.sobre === mesa.id, r && r.motivo);

    console.log('');
    console.log('--- Mensajes mal formados ---');
    const malos = [
        { type: 'c_deco_place' },
        { type: 'c_deco_place', tipo: 'sofa' },
        { type: 'c_deco_place', tipo: 'sofa', x: 'hola', z: 1 },
        { type: 'c_deco_place', tipo: 12345, x: 0, z: 0 },
        { type: 'c_deco_place', tipo: {}, x: 0, z: 0 },
        { type: 'c_deco_place', tipo: 'sofa', x: 1e308, z: -1e308, giro: 0 },
        { type: 'c_deco_place', tipo: '__proto__', x: 0, z: 0 },
        { type: 'c_deco_move' },
        { type: 'c_deco_move', id: null, x: 0, z: 0 },
        { type: 'c_deco_remove' },
        { type: 'c_deco_remove', id: { $ne: 1 } },
    ];
    let todosContestados = true;
    let ningunoOk = true;
    for (const m of malos) {
        const rr = await pide(a, m);
        if (!rr) todosContestados = false;
        else if (rr.ok) ningunoOk = false;
    }
    comprueba('todos reciben respuesta', todosContestados);
    comprueba('y ninguno se acepta', ningunoOk);
    a.ws.send('esto no es json');
    a.ws.send(JSON.stringify([1, 2, 3]));
    await espera(300);
    r = await pide(a, { type: 'c_deco_place', tipo: 'silla', x: -3, z: 1, giro: 0 });
    comprueba('el servidor sigue vivo y funcionando', r && r.ok === true, r && r.motivo);

    console.log('');
    console.log('--- Rafagas ---');
    const ids = new Set();
    const antesRes = a.est.resultados.length;
    for (let i = 0; i < 20; i++) {
        a.ws.send(JSON.stringify({ type: 'c_deco_place', tipo: 'antorcha', x: -11.25 + (i % 10) * 2.5, z: 11 + Math.floor(i / 10) * 3, giro: 0 }));
    }
    for (let i = 0; i < 60 && a.est.resultados.length < antesRes + 20; i++) await espera(50);
    const rafaga = a.est.resultados.slice(antesRes);
    comprueba('las 20 peticiones reciben respuesta', rafaga.length === 20, String(rafaga.length));
    for (const x of rafaga) if (x.ok) ids.add(x.obj.id);
    comprueba('todas caben y cada una tiene id propio', ids.size === 20, String(ids.size));

    console.log('');
    console.log('--- El token no viaja ---');
    const tokens = [tokA, tokB];
    const fuga = [a, b, extra].some((c) => c.est.crudos.some((t) =>
        tokens.some((tk) => t.indexOf(tk) !== -1) && t.indexOf('s_auth_success') === -1));
    comprueba('ningun mensaje de decoracion lleva un token', !fuga);

    const esperadasA = a.est.cambios.filter((c) => c.casaId === 'casa_A');
    a.ws.close(); b.ws.close(); extra.ws.close();
    await espera(300);
    await mata();

    console.log('');
    console.log('--- Sobrevive a un reinicio ---');
    arranca(true);
    await listo(PUERTO);
    const d = await conecta('DuenoA', tokA);
    const casaDeA = d.est.casas.find((c) => c.id === 'casa_A');
    const casaDeB = d.est.casas.find((c) => c.id === 'casa_B');
    comprueba('la casa A llega con sus muebles', casaDeA && casaDeA.objetos.length > 0, casaDeA ? String(casaDeA.objetos.length) : 'sin casa');
    // Estado final esperado de A, reconstruido de los avisos.
    const finalA = new Map();
    for (const c of esperadasA) {
        if (c.op === 'remove') finalA.delete(c.obj.id);
        else finalA.set(c.obj.id, c.obj);
    }
    const mismos = casaDeA && casaDeA.objetos.length === finalA.size
        && casaDeA.objetos.every((o) => {
            const e = finalA.get(o.id);
            return e && e.tipo === o.tipo && e.x === o.x && e.z === o.z && e.giro === o.giro && (e.y || 0) === (o.y || 0) && (e.sobre || '') === (o.sobre || '');
        });
    comprueba('identicos a lo que se fue avisando (posicion y giro)', !!mismos,
        casaDeA ? casaDeA.objetos.length + ' vs ' + finalA.size : '');
    comprueba('el sofa esta donde se dejo tras moverlo', casaDeA && casaDeA.objetos.some((o) => o.tipo === 'sofa' && o.x === 1.5));
    const mesaTras = casaDeA && casaDeA.objetos.find((o) => o.tipo === 'mesa');
    const plantaTras = casaDeA && casaDeA.objetos.find((o) => o.tipo === 'planta' && o.sobre);
    comprueba('la pila mesa + planta sigue apilada tras el reinicio', !!mesaTras && !!plantaTras && plantaTras.sobre === mesaTras.id && Math.abs(plantaTras.y - 0.77) < 0.01);
    comprueba('el tapiz quitado no vuelve', casaDeA && !casaDeA.objetos.some((o) => o.tipo === 'tapiz_desierto'));
    comprueba('la casa B conserva su cama y ninguno de A', casaDeB && casaDeB.objetos.length === 1 && casaDeB.objetos[0].tipo === 'cama');
    comprueba('el dueño sigue reconociendo su casa', casaDeA && casaDeA.mio === true && casaDeB && casaDeB.mio === false);
    const fugaTras = d.est.crudos.some((t) => t.indexOf(tokA) !== -1 || t.indexOf(tokB) !== -1);
    comprueba('y el token sigue sin viajar en la lista de casas', !fugaTras);

    r = await pide(d, { type: 'c_deco_place', tipo: 'lampara', x: 3, z: 2, giro: 0 });
    comprueba('se puede seguir amueblando tras el reinicio', r && r.ok === true, r && r.motivo);
    comprueba('sin reutilizar ningun id', r && r.ok && !casaDeA.objetos.some((o) => o.id === r.obj.id), r && r.obj && r.obj.id);
    d.ws.close();

    acaba(fallos === 0 ? 0 : 1);
}

main().catch((e) => { console.log('ERROR: ' + e.message); acaba(1); });
