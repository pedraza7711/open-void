// Persistencia del jugador. Con el servidor levantado:
//     node server/tests/persistencia.js
//
// Lo que se prueba es el ciclo entero y de verdad: se conecta con un
// token, se mina mineral, se mueve la nave, se DESCONECTA, y se vuelve a
// conectar con el mismo token para ver si sigue todo ahi.
//
// No vale comprobar solo que el archivo de guardado existe: lo que estaba
// roto no era escribir, era que `ships.delete(playerId)` borraba la nave
// al cerrar la conexion y no habia nada que volver a leer.

const WebSocket = require('E:/naves mmo/server/node_modules/ws');
const fs = require('fs');
const Persist = require('../persistence');

let URL = 'ws://127.0.0.1:8080';  // o el del servidor propio: ver _servidor.js
// Token propio del banco, para no pisar la partida de nadie. NUEVO EN CADA
// EJECUCION, y eso importa: el banco empezaba borrando su ficha del disco,
// pero el servidor que esta en marcha tiene al piloto en MEMORIA y lo
// vuelve a guardar encima. Con un token fijo, la segunda vez que se corria
// el banco entraba con la bodega y el sector de la vez anterior y fallaba
// en su primera linea -"un piloto nuevo empieza con la bodega vacia"- sin
// que hubiera nada roto. Un banco que solo pasa la primera vez no es un
// banco.
const TOKEN = 'banco_persistencia_' + Date.now();

let fallos = 0;
function comprueba(nombre, cond, detalle) {
    if (cond) console.log('  OK   ' + nombre);
    else { console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); fallos++; }
}

console.log('--- limpiaCargoHold: una ficha rota no se puede volver a guardar rota ---');
{
    // Esto no es teorico: una partida de verdad quedo con
    // `cargoHold["Agua Pesada"] = null` -un NaN escrito a disco- por minar
    // un resto de batalla. `null` es justo la forma que toma un NaN al
    // pasar por JSON.stringify, asi que la funcion tiene que curarlo, no
    // solo rechazar un NaN en caliente.
    const curada = Persist.limpiaCargoHold({ Feldespato: 40, 'Agua Pesada': null, Piroxeno: NaN, Corindón: -5 });
    comprueba('un null se convierte en 0', curada['Agua Pesada'] === 0);
    comprueba('un NaN tambien', curada.Piroxeno === 0);
    comprueba('un negativo tambien -no se puede minar carga negativa', curada.Corindón === 0);
    comprueba('lo que ya estaba bien se queda igual', curada.Feldespato === 40);
    comprueba('una bodega vacia o sin definir no revienta',
        Object.keys(Persist.limpiaCargoHold(undefined)).length === 0
        && Object.keys(Persist.limpiaCargoHold({})).length === 0);
}
console.log('');

const espera = (ms) => new Promise((r) => setTimeout(r, ms));

function conecta(nombre) {
    return new Promise((resolve) => {
        const ws = new WebSocket(URL);
        const c = { ws, id: null, ultimo: null, mundo: [] };
        ws.on('open', () => {
            ws.send(JSON.stringify({ type: 'c_auth', name: nombre, token: TOKEN }));
        });
        ws.on('message', (raw) => {
            const d = JSON.parse(raw);
            if (d.type === 's_init') { c.id = d.playerId; resolve(c); }
            else if (d.type === 's_system_changed') { c.sistema = d.systemId; }
            // El salto con palanca: cargado, se tira enseguida.
            else if (d.type === 's_salto' && d.estado === 'listo') ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
            else if (d.type === 's_world_state') {
                c.mundo = d.ships;
                const mia = d.ships.find((s) => s.id === c.id);
                if (mia) c.ultimo = mia;
            }
        });
        ws.on('error', (e) => { console.log('error de red: ' + e.message); process.exit(1); });
    });
}

const manda = (c, o) => c.ws.send(JSON.stringify(o));

async function esperaA(cond, limiteMs, que) {
    const t0 = Date.now();
    while (Date.now() - t0 < limiteMs) {
        if (cond()) return true;
        await espera(100);
    }
    console.log('  (agotado el tiempo esperando: ' + que + ')');
    return false;
}

function cierra(c) {
    return new Promise((resolve) => {
        c.ws.on('close', resolve);
        c.ws.close();
    });
}

function totalBodega(nave) {
    let t = 0;
    for (const v of Object.values(nave.cargoHold || {})) t += v;
    return t;
}

async function main() {
    // Partir de cero para que el resultado no dependa de ejecuciones
    // anteriores del propio banco.
    Persist.carga();
    Persist.olvida(TOKEN);
    Persist.guardaEnDisco();

    console.log('--- Primera sesion ---');
    let c = await conecta('BancoPersistencia');
    await esperaA(() => c.ultimo !== null, 5000, 'primer estado');
    console.log('  entra como ' + c.id + ', creditos ' + (c.ultimo.credits || 0)
        + ', bodega ' + totalBodega(c.ultimo));
    comprueba('un piloto nuevo empieza con la bodega vacia', totalBodega(c.ultimo) === 0);

    // Minar de verdad: es la unica forma limpia de que la nave acumule
    // algo que merezca la pena guardar. El sistema de inicio no tiene
    // asteroides, asi que se salta (con la palanca, como un jugador; el
    // servidor del banco no pide alinearse ni velocidad) al sistema mas
    // cercano que los tenga. De paso se comprueba que el SECTOR tambien se
    // conserva, no solo la carga.
    const M = require('./_mundo');
    const DESTINO = M.buscaSistema((e) => e.type === 'asteroid', M.Galaxia.RANGO_SALTO).sistema;
    manda(c, { type: 'c_salto', destino: DESTINO });
    const salto = await esperaA(() => c.sistema === DESTINO, 40000, 'saltar');
    comprueba('salta a ' + DESTINO + ' (con asteroides)', salto);
    await espera(1500);

    const roca = c.mundo.find((s) => s.entityType === 'asteroid');
    comprueba('hay un asteroide donde minar', !!roca);
    manda(c, { type: 'c_approach', targetId: roca.id });
    await esperaA(() => {
        const dd = Math.hypot(c.ultimo.x - roca.x, c.ultimo.y - roca.y,
            c.ultimo.z - roca.z);
        return dd < 140;
    }, 40000, 'llegar al asteroide');
    manda(c, { type: 'c_mine_asteroid', targetId: roca.id });
    // Cuatro unidades, no cuarenta. El laser saca UNA unidad cada cuatro
    // segundos, asi que en veinticinco segundos no caben mas de seis; y una
    // bodega de 500 m3 son veinte unidades enteras, asi que cuarenta era
    // mas que la nave. El numero viejo es de cuando una unidad ocupaba un
    // metro cubico: lo que se prueba aqui es que la mineria FUNCIONE y que
    // lo minado sobreviva a la desconexion, no a que ritmo va -de eso se
    // ocupa server/tests/progresion.js.
    const mino = await esperaA(() => totalBodega(c.ultimo) >= 4, 25000,
        'minar cuatro unidades');
    comprueba('se puede minar', mino, 'bodega ' + totalBodega(c.ultimo));
    manda(c, { type: 'c_mine_asteroid', targetId: roca.id });   // parar
    await espera(400);

    const antes = {
        bodega: Object.assign({}, c.ultimo.cargoHold),
        total: totalBodega(c.ultimo),
        capacidad: c.ultimo.cargoCapacity,
        sistema: c.ultimo.systemId,
        x: c.ultimo.x, y: c.ultimo.y, z: c.ultimo.z,
        nombre: c.ultimo.name,
    };
    console.log('  antes de salir: ' + antes.total + ' m3 de mineral en ' + antes.sistema);

    console.log('');
    console.log('--- Se desconecta ---');
    await cierra(c);
    await espera(700);

    comprueba('el guardado existe en disco', fs.existsSync(Persist.ARCHIVO));

    console.log('');
    console.log('--- Vuelve con el mismo token ---');
    // Nombre distinto a proposito: lo que identifica es el TOKEN, no el
    // nombre, y conviene que el banco lo demuestre.
    c = await conecta('OtroNombreDistinto');
    await esperaA(() => c.ultimo !== null, 5000, 'estado tras volver');
    const d = c.ultimo;
    console.log('  vuelve como ' + c.id + ', bodega ' + totalBodega(d)
        + ' m3 en ' + d.systemId);

    comprueba('la bodega sobrevive a la desconexion', totalBodega(d) === antes.total,
        totalBodega(d) + ' vs ' + antes.total);
    for (const [mineral, cantidad] of Object.entries(antes.bodega)) {
        if (cantidad <= 0) continue;
        comprueba('  se conserva "' + mineral + '"', (d.cargoHold[mineral] || 0) === cantidad,
            (d.cargoHold[mineral] || 0) + ' vs ' + cantidad);
    }
    comprueba('la capacidad de bodega se conserva', d.cargoCapacity === antes.capacidad);
    comprueba('el sector se conserva: vuelve a ' + DESTINO + ', no al de inicio',
        d.systemId === antes.sistema && d.systemId === DESTINO,
        'esta en ' + d.systemId);
    const desvio = Math.hypot(d.x - antes.x, d.y - antes.y, d.z - antes.z);
    comprueba('reaparece donde lo dejo', desvio < 5.0, desvio.toFixed(1) + ' unidades');
    comprueba('la nave vuelve parada, no lanzada', Math.abs(d.speed) < 0.5,
        'velocidad ' + d.speed);

    console.log('');
    console.log('--- Un token distinto es otro piloto ---');
    await cierra(c);
    await espera(400);
    const otro = await new Promise((resolve) => {
        const ws = new WebSocket(URL);
        const o = { ws, id: null, ultimo: null };
        ws.on('open', () => ws.send(JSON.stringify({
            type: 'c_auth', name: 'Desconocido', token: 'token_que_no_existe_12345' })));
        ws.on('message', (raw) => {
            const m = JSON.parse(raw);
            if (m.type === 's_init') { o.id = m.playerId; resolve(o); }
            else if (m.type === 's_world_state') {
                const mia = m.ships.find((s) => s.id === o.id);
                if (mia) o.ultimo = mia;
            }
        });
    });
    await esperaA(() => otro.ultimo !== null, 5000, 'estado del otro piloto');
    comprueba('no hereda la bodega ajena', totalBodega(otro.ultimo) === 0,
        totalBodega(otro.ultimo) + ' m3');
    otro.ws.close();

    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' COMPROBACIONES FALLIDAS');
    process.exit(fallos === 0 ? 0 : 1);
}

require('./_servidor').prepara({ NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }).then((u) => { URL = u; return main(); })
    .catch((e) => { console.log('ERROR: ' + e.message); process.exit(1); });
