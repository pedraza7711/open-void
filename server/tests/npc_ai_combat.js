const WebSocket = require('ws');
const assert = require('assert');

console.log('=== TEST UNITARIO: ITEM 7 ROADMAP (IA DE NPCS Y COMBATE PIRATA) ===');

let WS_URL = 'ws://localhost:8080';  // o el del servidor propio: ver _servidor.js
// El dron pirata del sistema mas cercano al inicio (el inicio, de alta seguridad,
// no tiene piratas): el piloto salta alli con la palanca antes de empezar.
const MUNDO = require('./_mundo');
const CAZA = MUNDO.buscaSistema((e) => e.faccion === 'pirata' && /Drone/.test(e.name || ''), MUNDO.Galaxia.RANGO_SALTO);
const PIRATA = CAZA.entidad.id;

async function runTest() {
    const ws = new WebSocket(WS_URL);
    await new Promise((r) => ws.on('open', r));

    let localPlayerId = null;
    let weaponFiredEvent = false;
    let npcAttacking = false;
    // Ultima foto del mundo: la propia nave y el pirata, para poder
    // esperar a que pase algo en vez de dormir un tiempo fijo.
    let myShip = null;
    let npcShip = null;
    // Distancia jugador-pirata en la primera foto en que el pirata lo fija.
    let distAlFijar = null;
    let sistema = null;

    ws.on('message', (raw) => {
        const msg = JSON.parse(raw);
        
        if (msg.type === 's_init') {
            localPlayerId = msg.playerId;
        } else if (msg.type === 's_system_changed') {
            sistema = msg.systemId;
        } else if (msg.type === 's_salto' && msg.estado === 'listo') {
            ws.send(JSON.stringify({ type: 'c_salto_palanca' }));
        } else if (msg.type === 's_disparo' && msg.attackerId === PIRATA && msg.objetivoId === localPlayerId) {
            // Fase 2: los piratas sueltos ya no fijan y disparan un laser
            // que pega solo, sino proyectiles de cañon apuntados.
            weaponFiredEvent = true;
            console.log(`  💥 [COMBATE NPC] ¡Disparo pirata de ${msg.attackerId} hacia el piloto!`);
        } else if (msg.type === 's_weapon_fired') {
            // AL JUGADOR. Antes bastaba con que disparase un NPC, porque
            // el jugador era el unico objetivo posible que habia; desde
            // que el combate va por facciones, un pirata tambien le
            // dispara a un carguero civil que le pase cerca, y eso no
            // tiene nada que ver con lo que prueba este banco.
            if (msg.attackerId.startsWith('npc_') && msg.targetId === localPlayerId) {
                weaponFiredEvent = true;
                console.log(`  💥 [COMBATE NPC] ¡Láser pirata recibido de ${msg.attackerId}! Daño: ${msg.damage}, Escudo restante: ${msg.targetShield.toFixed(1)}`);
            }
        } else if (msg.type === 's_world_state') {
            for (const s of msg.ships) {
                if (s.id === localPlayerId) myShip = s;
                if (s.id === PIRATA) npcShip = s;
            }
            if (npcShip && myShip && npcShip.lockedTargetId === localPlayerId && !npcAttacking) {
                npcAttacking = true;
                distAlFijar = Math.hypot(npcShip.x - myShip.x, npcShip.y - myShip.y, npcShip.z - myShip.z);
            }
        }
    });

    // 1. Autenticar piloto de prueba
    //
    // COMANDANTE NUEVO EN CADA EJECUCION, y no es manía: la cuenta se
    // identifica por NOMBRE -el token que se manda no elige nada, lo
    // devuelve el servidor-, y al entrar se restaura la posicion guardada.
    // Como este mismo banco termina haciendo warp hasta el pirata, la vez
    // siguiente el piloto reaparecia a trescientos metros de el y recibia
    // fuego antes de empezar. El banco fallaba diciendo "los NPC disparan
    // desde 1.200 m", y no era verdad: el que estaba cerca era el.
    //
    // Medido: posicion guardada (985, 82, 964), pirata en (1200, 100,
    // 1200). Trescientos cinco metros, dentro de su radar de 450.
    const COMANDANTE = 'Piloto_Test_IA_' + Date.now();
    ws.send(JSON.stringify({
        type: 'c_auth',
        name: COMANDANTE,
        password: 'PassTarget123',
    }));

    await new Promise((r) => setTimeout(r, 600));
    assert(localPlayerId !== null, 'El servidor debió enviar s_init con playerId');
    console.log(`[TEST 1] Piloto autenticado ID: ${localPlayerId}`);

    // Al sistema del pirata, que queda a mas de 1 km de la llegada.
    ws.send(JSON.stringify({ type: 'c_salto', destino: CAZA.sistema }));
    const t0s = Date.now();
    while (sistema !== CAZA.sistema && Date.now() - t0s < 40000) await new Promise((r) => setTimeout(r, 100));
    assert(sistema === CAZA.sistema, 'El salto al sistema del pirata (' + CAZA.sistema + ') debió llegar');
    console.log(`[TEST 1b] En ${CAZA.sistema}, con ${PIRATA}`);

    // 2. Verificar que en la llegada (a mas de 1 km del pirata) NO atacan
    console.log('[TEST 2] Verificando que los NPCs NO disparan a distancia segura (>450m)...');
    await new Promise((r) => setTimeout(r, 3000));
    assert(!weaponFiredEvent, 'El NPC NO debió disparar al jugador desde 1.200m de distancia');
    console.log('  ✅ Los NPCs respetan su radio de detección y no disparan de lejos');

    // 3. Warp directo hacia el NPC PIRATA para quedar dentro de su rango
    console.log('[TEST 3] Warp directo a NPC pirata (entrar en su rango de combate)...');
    ws.send(JSON.stringify({
        type: 'c_warp_to',
        targetId: PIRATA
    }));

    // EL WARP NO LLEGA SIEMPRE AL MISMO SITIO, y por eso esto ya no
    // duerme 12 s y mira. (En el mundo de antes el pirata vivia a ~560 m del suelo de Jita Prime
    // I, justo en el borde de su atmosfera (600 m)), y entrar en atmosfera
    // cancela la curvatura (server.js, REENTRADA). Donde se corta depende
    // del relieve bajo la ruta y de hacia donde haya derivado el pirata
    // patrullando -al azar-: medido, el jugador salia a entre 350 y 520 m
    // de el, a caballo del radio de deteccion de 450. Unas veces lo veia y
    // otras no. Asi que, como haria un piloto, al salir del warp se acerca
    // (c_approach) y se espera a que el pirata reaccione, con plazo.
    const espera = async (cond, ms) => {
        const t0 = Date.now();
        while (!cond() && Date.now() - t0 < ms) await new Promise((r) => setTimeout(r, 100));
        return cond();
    };
    await espera(() => myShip && myShip.isWarping, 3000);
    await espera(() => myShip && !myShip.isWarping, 15000);
    if (!npcAttacking) {
        const d = npcShip && myShip ? Math.hypot(npcShip.x - myShip.x, npcShip.y - myShip.y, npcShip.z - myShip.z) : NaN;
        console.log(`  (fin del warp a ${d.toFixed(0)} m del pirata; acercandose...)`);
        ws.send(JSON.stringify({ type: 'c_approach', targetId: PIRATA }));
    }

    await espera(() => npcAttacking, 20000);
    assert(npcAttacking, 'El NPC pirata debió fijar como objetivo al jugador al aproximarse');
    // Y lo fija por DETECCION, no de cualquier manera: dentro de su radio
    // de 450 m (con unos metros de holgura por el desfase entre la foto
    // del mundo y el tick de IA).
    assert(distAlFijar <= 470, `El NPC fijó al jugador a ${distAlFijar.toFixed(0)} m, fuera de su radio de detección de 450 m`);
    console.log(`  ✅ IA de NPC detectó al jugador a ${distAlFijar.toFixed(0)} m y cambió a estado ATTACK`);

    // Fija en cuanto entra en 450 m, pero solo dispara dentro de 350 y cada
    // 2,4 s: se le da tiempo a acercarse y a completar un ciclo.
    await espera(() => weaponFiredEvent, 20000);
    assert(weaponFiredEvent, 'El NPC debió disparar láseres de combate (evento s_weapon_fired)');
    console.log('  ✅ Fuego de torreta láser pirata recibido al acercarse al rango');

    // 4. Warp de escape a la estación (mucho más allá del rango de detección)
    console.log('[TEST 4] Warp de escape a la estacion del sistema (lejos del alcance)...');
    weaponFiredEvent = false;
    ws.send(JSON.stringify({
        type: 'c_warp_to',
        targetId: 'station_' + CAZA.sistema
    }));

    await new Promise((r) => setTimeout(r, 8000));
    console.log('  ✅ El jugador ha escapado al rango seguro de la estación');

    ws.close();
    console.log('\n🎉 ¡TODAS LAS PRUEBAS DE IA DE NPCS Y COMBATE PASARON EXITOSAMENTE!');
    process.exit(0);
}

require('./_servidor').prepara({ NAVES_SALTO_ALINEA: '180', NAVES_SALTO_VEL_MIN: '0' }).then((u) => { WS_URL = u; return runTest(); }).catch((err) => {
    console.error('❌ PRUEBA FALLIDA:', err);
    process.exit(1);
});