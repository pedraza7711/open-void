// ============================================================
//  SISTEMA DE INTELIGENCIA ARTIFICIAL PARA NPCS (PIRATAS Y GUARDIANES)
//
//  Implementa el punto 7 del ROADMAP:
//  Los NPCs piratas y guardianes patrullan su sector, detectan
//  jugadores cercanos por radar, persiguen a rango optimo y entran
//  en combate usando rayos laser.
// ============================================================

const Facciones = require('./facciones.js');
const Rodeo = require('./rodeo.js');
const Disparos = require('./disparos.js');
const { giraHacia } = require('./misiles.js');

const DT = 0.1; // 10 ticks por segundo

/**
 * Inicializa las variables de IA para un NPC recien creado.
 */
function initNpcData(ship) {
    if (!ship || !ship.isNPC) return;
    
    ship.spawnX = (ship.x !== undefined) ? ship.x : 0;
    ship.spawnY = (ship.y !== undefined) ? ship.y : 0;
    ship.spawnZ = (ship.z !== undefined) ? ship.z : 0;
    
    ship.aiState = 'PATROL'; // 'PATROL', 'ATTACK', 'RETURN'
    ship.patrolRadius = 400.0;
    ship.patrolTimer = 0.0;
    ship.waypointX = ship.spawnX;
    ship.waypointY = ship.spawnY;
    ship.waypointZ = ship.spawnZ;

    // Distancias de deteccion y combate equilibradas por tipo de nave
    const isCruiser = ship.name.includes('Crucero') || ship.name.includes('Acorazado');
    ship.detectRadius = isCruiser ? 750.0 : 450.0;
    ship.optimalRange = isCruiser ? 350.0 : 200.0;
    ship.weaponRange = isCruiser ? 550.0 : 350.0;
    ship.maxSpeed = isCruiser ? 14.0 : 20.0;
    ship.weaponDamage = isCruiser ? 8.0 : 4.0;
    ship.weaponCapCost = 4.0;
    ship.weaponCooldown = 0.0;
    // El primer misil de un crucero no sale nada mas verte: da unos
    // segundos para reaccionar al primer contacto.
    ship.misilCooldown = 6.0;
    // LA CORREA. Hasta donde se aleja de casa persiguiendo a alguien.
    //
    // Antes no hacia falta: el unico objetivo posible era el jugador, y si
    // el jugador huia el NPC volvia solo al salir de su radio de
    // deteccion. Desde que el combate va por facciones, un pirata tambien
    // persigue a un carguero civil, y un carguero civil se va a la otra
    // punta del sistema. Sin correa el pirata se iba detras, y se vio en
    // un banco que llevaba años pasando: un piloto recien llegado recibia
    // fuego en el punto de entrada, a mil setecientos metros de donde
    // deberia estar ese pirata.
    ship.leashRadius = ship.detectRadius * 2.5;
}

/**
 * Actualiza el comportamiento de IA de todos los NPCs del mapa.
 */
/**
 * Los planetas de cada sistema, listos para rodeo.js: centro y dos
 * radios -el de suelo, con margen de terreno, y el de vuelo alto para
 * arquear por encima sin rozar la atmosfera-. Se calcula UNA vez por
 * tick para todo el mapa, no una vez por nave: antes de esto un pirata
 * persiguiendo a alguien al otro lado de un planeta lo atravesaba por el
 * centro, porque `_moveTowards` apuntaba en linea recta sin mirar que
 * hubiera algo en medio.
 */
function _planetasPorSistema(shipsMap) {
    const out = new Map();
    for (const ent of shipsMap.values()) {
        if (ent.entityType !== 'planet') continue;
        const radio = ent.radius || 7000;
        const lista = out.get(ent.systemId) || [];
        lista.push({
            centro: { x: ent.x, y: ent.y, z: ent.z },
            radioSuelo: radio + 400,
            radioAlto: radio + 4500,
        });
        out.set(ent.systemId, lista);
    }
    return out;
}


// `muere(atacante, blanco, sistema)` es el resuelveMuerte del servidor: lo
// usa el combate de las naves de batalla (_handleAttackState) cuando deja a
// alguien a cero. Sin el -los bancos que no lo pasan- se hace lo de antes.
//
// `opc` (opcional, lo pasa el bucle del servidor; los bancos viejos no):
//   aire(ship)      el aire donde vuela -densidad, viento, rafaga, vertical,
//                   gravedad y `agl(x,y,z)`, la altura sobre el suelo-, o null
//                   fuera de una atmosfera. Con aire, los cazas siguen el
//                   terreno en vez de rodear el planeta por arriba, y vuelan
//                   con alas: sustentacion, perdida, viento y rachas.
//   ve(a, b)        si `a` ve a `b` (el relieve tapa). Lo que no se ve no se
//                   ataca, salvo lo que se vio hace nada (MEMORIA_MS).
//   detecta(a, b)   factor del radio de deteccion (las tormentas lo encogen).
function updateAllNpcs(shipsMap, broadcastEventToSystem, lanzaMisil, disparaNpc, muere, opc = {}) {
    const ahoraMs = Date.now();
    const planetasPorSistema = _planetasPorSistema(shipsMap);
    for (const ship of shipsMap.values()) {
        // La flota civil de los eventos -mineros y cargueros- lleva
        //  puesto y no entra aqui. Un minero que abre fuego contra
        // el jugador no es una complicacion interesante, es un error: son
        // civiles, y quien los pilota es npc_flota.js.
        if (!ship.isNPC || ship.oficio || ship.entityType === 'asteroid' || ship.entityType === 'planet' || ship.entityType === 'station' || ship.entityType === 'stargate' || ship.entityType === 'estacion_abandonada' || ship.entityType === 'contenedor') {
            continue;
        }

        if (!ship.aiState) {
            initNpcData(ship);
        }
        // Se vuelve a poner cada tic si sigue en combate de caza.
        ship.vueloPropio = false;

        if (ship.isDestroyed) {
            ship.isFiringWeapon = false;
            ship.lockedTargetId = null;
            continue;
        }

        // 1. A QUIEN LE DISPARA: el hostil mas cercano del sector.
        //
        // Esto decia "if (other.isNPC) continue", o sea "solo el jugador es
        // objetivo", y por eso dos NPC no se habian disparado nunca. Ahora
        // lo decide la tabla de facciones: un pirata sigue atacando al
        // jugador -es hostil a 'piloto'- pero tambien a un guardia, y un
        // guardia ataca al pirata. De ahi sale una batalla sin una sola
        // linea que hable de batallas.
        const miFaccion = Facciones.de(ship);
        let targetPlayer = null;
        let minDist = ship.detectRadius;
        // A igualdad de alcance manda la PRIORIDAD, no la distancia: entre
        // un jugador y un carguero civil se dispara al jugador aunque este
        // mas lejos. Si no, un pirata te ignora para tirotear al carguero
        // que te pasa al lado.
        let mejorPrioridad = -1;

        // Lejos de casa no se persigue a nadie: se vuelve. Se mira antes
        // de buscar objetivo para que el de vuelta no encuentre otro por
        // el camino y se aleje aun mas.
        const leash = ship.leashRadius || (ship.detectRadius * 2.5);
        const lejosDeCasa = Math.sqrt(
            Math.pow(ship.x - ship.spawnX, 2)
            + Math.pow(ship.y - ship.spawnY, 2)
            + Math.pow(ship.z - ship.spawnZ, 2)) > leash;


        for (const other of shipsMap.values()) {
            // Lejos de casa no se busca a nadie: se vuelve.
            if (lejosDeCasa) break;
            // Dos guardas que antes venian gratis y ahora hay que
            // escribir: solo NAVES -antes los asteroides y los planetas
            // quedaban fuera por ser NPC, y ahora habria que dispararle a
            // un planeta- y no a uno mismo, que tambien esta en el mapa.
            if (other === ship || other.isDestroyed) continue;
            // Los piratas y guardias fijos de cada sistema son 'npc', no
            // 'ship', y tambien son blanco -la misma regla que
            // disparos.js/misiles.js-: sin ellos la patrulla de Jita no
            // le tocaba un pelo a los piratas de Jita.
            const tipo = other.entityType || 'ship';
            if (tipo !== 'ship' && tipo !== 'npc') continue;
            if (other.systemId !== ship.systemId || other.isLanded) continue;
            // La guardia le dispara ademas a quien lleve la marca de
            // criminal -server.js la pone al agredir a un inocente en
            // alta seguridad-, sea de la faccion que sea. Sin esto la
            // tabla de facciones diria que un piloto nunca es hostil para
            // la guardia, y agredir en Jita no tendria consecuencia real.
            const esCriminal = miFaccion === 'guardia'
                && other.criminal && other.criminalUntil > Date.now();
            if (!esCriminal && !Facciones.esHostil(miFaccion, Facciones.de(other))) continue;
            // El piloto nuevo en alta seguridad (novato.js lo marca): los piratas lo dejan en
            // paz, salvo que les haya disparado hace poco (combate.js, agrede).
            if (miFaccion === 'pirata' && other.novatoIntocable && !((other.atacaPiratasHasta || 0) > Date.now())) continue;
            
            const dx = other.x - ship.x;
            const dy = other.y - ship.y;
            const dz = other.z - ship.z;
            const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);

            // Los piratas HUELEN la carga valiosa: la detectan de mas lejos
            // y la prefieren a cualquier otro blanco (server.js: valorCarga).
            const olfato = miFaccion === 'pirata' && (other.valorCarga || 0) > 0;
            const factor = opc.detecta ? opc.detecta(ship, other) : 1;
            const alcance = ship.detectRadius * (olfato ? 1.6 : 1.0) * factor;
            // A quien tiene fijado y vio hace nada lo sigue aunque se aleje o
            // se esconda (y a quien le señala su guarida o su emboscada,
            // emboscadas.js, que le dan `vistoHasta`).
            const recuerda = ship.lockedTargetId === other.id && (ship.vistoHasta || 0) > ahoraMs;
            if (dist >= alcance && !recuerda) continue;
            if (opc.ve) {
                // El relieve tapa: a quien no ve no lo ataca, salvo que lo recuerde.
                const loVe = opc.ve(ship, other);
                if (!loVe && !recuerda) continue;
                if (loVe && dist < alcance * 1.5 && (!ship.lockedTargetId || ship.lockedTargetId === other.id)) {
                    ship.vistoHasta = ahoraMs + MEMORIA_MS;
                }
            }
            const pri = Facciones.prioridad(Facciones.de(other)) + (olfato ? 0.5 : 0);
            if (pri > mejorPrioridad || (pri === mejorPrioridad && dist < minDist)) {
                mejorPrioridad = pri;
                minDist = dist;
                targetPlayer = other;
            }
        }

        // 2. Transición de Estados
        if (targetPlayer) {
            ship.aiState = 'ATTACK';
            ship.lockedTargetId = targetPlayer.id;
        } else if (ship.aiState === 'ATTACK') {
            ship.aiState = 'RETURN';
            ship.lockedTargetId = null;
            ship.isFiringWeapon = false;
        }

        // 3. Ejecución del Estado
        const planetas = planetasPorSistema.get(ship.systemId);
        // Los que viven en el aire (emboscadas, patrullas de guarida) no
        // patrullan ni vuelven a la antigua: _moveTowards no sabe del suelo.
        const aire = (opc.aire && (ship.enAire || ship.aiState === 'ATTACK')) ? opc.aire(ship) : null;
        ship._aire = aire;
        if (ship.enAire && aire && ship.aiState !== 'ATTACK') {
            _vueloAereo(ship, aire);
        } else if (ship.aiState === 'PATROL') {
            _handlePatrolState(ship, planetas);
        } else if (ship.aiState === 'RETURN') {
            _handleReturnState(ship, planetas);
        } else if (ship.aiState === 'ATTACK' && targetPlayer) {
            if (!ship.deBatalla && disparaNpc) {
                _combateCaza(ship, targetPlayer, planetas, lanzaMisil, disparaNpc, aire);
            } else {
                _handleAttackState(ship, targetPlayer, broadcastEventToSystem, planetas, lanzaMisil, muere);
            }
        }
    }
}

function _handlePatrolState(ship, planetas) {
    ship.patrolTimer -= DT;
    if (ship.patrolTimer <= 0) {
        ship.patrolTimer = 5.0 + Math.random() * 8.0;
        const ang = Math.random() * Math.PI * 2;
        const rad = Math.random() * ship.patrolRadius;
        ship.waypointX = ship.spawnX + Math.cos(ang) * rad;
        ship.waypointY = ship.spawnY + (Math.random() - 0.5) * 100.0;
        ship.waypointZ = ship.spawnZ + Math.sin(ang) * rad;
    }

    _moveTowards(ship, ship.waypointX, ship.waypointY, ship.waypointZ, ship.maxSpeed * 0.4, planetas);
}

function _handleReturnState(ship, planetas) {
    const distToSpawn = _moveTowards(ship, ship.spawnX, ship.spawnY, ship.spawnZ, ship.maxSpeed * 0.7, planetas);
    if (distToSpawn < 30.0) {
        ship.aiState = 'PATROL';
    }
}

function _handleAttackState(ship, target, broadcastEventToSystem, planetas, lanzaMisil, muere) {
    const dx = target.x - ship.x;
    const dy = target.y - ship.y;
    const dz = target.z - ship.z;
    const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);

    // Mantenimiento de distancia óptima y maniobra de persecución
    if (dist > ship.optimalRange) {
        _moveTowards(ship, target.x, target.y, target.z, ship.maxSpeed, planetas);
    } else {
        // Órbita circular táctica alrededor de la nave del jugador
        const orbitSpeed = ship.maxSpeed * 0.8;
        const perpX = -dz / (dist + 0.001);
        const perpZ = dx / (dist + 0.001);
        
        ship.x += perpX * orbitSpeed * DT;
        ship.z += perpZ * orbitSpeed * DT;
        
        // Orientar proa hacia la nave objetivo
        ship.rotY = Math.atan2(dx, dz) * (180.0 / Math.PI);
        ship.rotX = Math.atan2(dy, Math.sqrt(dx * dx + dz * dz)) * (180.0 / Math.PI);
    }

    // Misiles: solo los cruceros y acorazados, y a su ritmo -el de
    // misiles.js, MISIL_NPC-. Quien llama decide si se puede; aqui solo
    // se pide.
    const esGrande = ship.name.includes('Crucero') || ship.name.includes('Acorazado');
    if (esGrande && lanzaMisil) lanzaMisil(ship, target);

    // Disparo de Láseres si está dentro de alcance
    if (dist <= ship.weaponRange) {
        ship.isFiringWeapon = true;
        
        if (ship.weaponCooldown > 0) {
            ship.weaponCooldown -= DT;
        } else {
            const isCruiser = ship.name.includes('Crucero') || ship.name.includes('Acorazado');
            ship.weaponCooldown = isCruiser ? 3.2 : 2.4; // Cadencia de disparo pirata justa

            // Cálculo de puntería y precisión por velocidad y distancia
            const targetSpeed = Math.sqrt((target.vx || 0) ** 2 + (target.vy || 0) ** 2 + (target.vz || 0) ** 2);
            const targetMaxSpeed = target.maxSpeed || 25.0;
            const targetSpeedRatio = Math.min(1.0, targetSpeed / targetMaxSpeed);
            
            // Si la nave navega rápido o está en el límite del rango, el disparo puede fallar
            const hitProbability = Math.max(0.25, 0.90 - (dist / ship.weaponRange) * 0.40 - targetSpeedRatio * 0.35);
            const isHit = Math.random() < hitProbability;

            let dmgApplied = 0.0;

            if (isHit) {
                dmgApplied = ship.weaponDamage;
                let dmg = dmgApplied;
                if (target.shield > 0) {
                    const sDmg = Math.min(target.shield, dmg);
                    target.shield -= sDmg;
                    dmg -= sDmg;
                }
                if (dmg > 0 && target.armor > 0) {
                    const aDmg = Math.min(target.armor, dmg);
                    target.armor -= aDmg;
                    dmg -= aDmg;
                }
                if (dmg > 0) {
                    target.hull = Math.max(0, target.hull - dmg);
                }
            }

            // Emitir evento s_weapon_fired para dibujar los rayos láser en el cliente
            if (broadcastEventToSystem) {
                broadcastEventToSystem(ship.systemId, {
                    type: 's_weapon_fired',
                    attackerId: ship.id,
                    targetId: target.id,
                    damage: dmgApplied,
                    targetShield: target.shield,
                    targetArmor: target.armor,
                    targetHull: target.hull
                });
            }

            // Si la nave del jugador es destruida por el NPC
            //
            // Con `muere` la muerte la resuelve el servidor, igual que la
            // de un cañonazo: el piloto reaparece y un pirata o guardia
            // fijo rebrota. Solo con isDestroyed se quedaban muertos para
            // siempre -nadie mas lo deshace-, y desde que las naves de
            // batalla pueden fijar a los NPC fijos, eso tambien les toca.
            if (target.hull <= 0 && !target.isDestroyed && muere) {
                muere(ship, target, ship.systemId);
            } else if (target.hull <= 0 && !target.isDestroyed) {
                target.isDestroyed = true;
                if (broadcastEventToSystem) {
                    broadcastEventToSystem(ship.systemId, {
                        type: 's_ship_destroyed',
                        shipId: target.id,
                        killerId: ship.id
                    });
                }
            }
        }
    } else {
        ship.isFiringWeapon = false;
    }
}

// ============================================================
//  COMBATE DE CAZA (fase 2: se apunta con la nave)
//
//  Para los NPC sueltos -piratas del mapa, guardias de patrulla fija-. Los
//  de una batalla de eventos siguen con `_handleAttackState`: su ritmo de
//  bajas esta medido (server/tests/batalla.js) y con proyectiles
//  esquivables cambiaria entero.
//
//  Vuelan de verdad: velocidad con inercia y giro limitado, asi que trazan
//  curvas y se les puede adelantar el tiro. Los cazas hacen PASADAS -van a
//  por ti, cruzan, rompen hacia un lado y vuelven- y disparan rafagas solo
//  cuando te tienen delante del morro. Los grandes te rodean a media
//  distancia disparando con torretas, que no necesitan encararte.
//  Sus proyectiles son de verdad (disparos.js): se ven venir y se esquivan.
// ============================================================

//  CON FISICA (21/10/2026). Antes el vector velocidad giraba `giro` rad/s
//  al instante: el morro era la velocidad y no habia inercia de giro, asi
//  que un caza cambiaba de sentido como un arcade. Ahora cada caza tiene un
//  MORRO aparte de su velocidad, como la nave del jugador:
//    - el giro del morro acelera y frena (`acelGiro`, rad/s²) hasta `giro`,
//    - el motor empuja hacia el morro (`acel`), y lo que la velocidad tiene
//      de lado lo corrigen los propulsores laterales (`lat`, m/s²): en un
//      giro cerrado derrapa y la trayectoria se queda atras del morro,
//    - y el piloto no pasa de `gmax` (m/s²) de aceleracion lateral: cuanto
//      mas rapido va, mas abierto gira.
//  Siguen siendo mas agiles que una carguera, pero predecibles: tienen
//  inercia, se pasan de largo y se les puede adelantar el tiro.
//  EN EL AIRE (22/10/2026), con `aire` (ver updateAllNpcs): las alas dan
//  giro con la velocidad (`ala`, m/s² de aceleracion lateral a `vRef` y aire
//  pleno, que crece con el cuadrado de la velocidad), por debajo de `vPerdida`
//  el ala no sostiene y cae, el viento los arrastra, las rachas los sacuden,
//  y siguen el terreno a `agl` m como poco en vez de rodear el planeta.
const TIPOS_CAZA = {
    caza:    { vmax: 70, giro: 1.25, acelGiro: 2.4, lat: 22, gmax: 70, acel: 30, ala: 45, vRef: 60, vPerdida: 32, agl: 45, alcance: 380, rafaga: 3, entre: 0.1, cadencia: 1.1, danio: 2.5, error: 2.5, cono: 12 },
    cazador: { vmax: 85, giro: 1.45, acelGiro: 2.8, lat: 26, gmax: 80, acel: 36, ala: 55, vRef: 70, vPerdida: 36, agl: 40, alcance: 380, rafaga: 4, entre: 0.1, cadencia: 1.0, danio: 3.0, error: 2.0, cono: 12 },
    grande:  { vmax: 38, giro: 0.55, acelGiro: 0.5, lat: 6, gmax: 25, acel: 12, ala: 10, vRef: 35, vPerdida: 18, agl: 90, alcance: 450, rafaga: 2, entre: 0.2, cadencia: 1.6, danio: 4.0, error: 3.0, cono: 180, orbita: 220 },
};
// Cuanto recuerda un NPC a quien dejo de ver tras el relieve (ms).
const MEMORIA_MS = 4000;
// Lo que sacude una racha (por m/s de racha): giro (rad/s) y velocidad (m/s²).
const RACHA_GIRO = 0.012;
const RACHA_VEL = 2.5;
// Lo rapido que el ala frena una caida al salir de la perdida (m/s²).
const CAIDA_RECUPERA = 12;
// Por debajo de esto (m sobre el suelo) un NPC no baja nunca.
const SUELO_MIN = 6;
// El cañon de cada tipo: el de los NPC con su daño.
const CANON_DE = {};
for (const k of Object.keys(TIPOS_CAZA)) {
    CANON_DE[k] = Object.assign({}, Disparos.CANON_NPC, { danio: TIPOS_CAZA[k].danio });
}

function _tipoCaza(ship) {
    const n = ship.name || '';
    if (n.includes('Crucero') || n.includes('Acorazado')) return 'grande';
    if (n.includes('Cazador')) return 'cazador';
    return 'caza';
}

function _combateCaza(ship, target, planetas, lanzaMisil, disparaNpc, aire = null) {
    const tipo = _tipoCaza(ship);
    const c = TIPOS_CAZA[tipo];
    // Lo pilota esto y nada mas: el bucle del servidor le aplicaba encima
    // su modelo de vuelo arcade -con el gas a cero-, que le comia la
    // velocidad en cada tic (server.js, rama `manualFlight` de los NPC).
    ship.vueloPropio = true;
    // Nunca el laser fijado de siempre: el bucle del servidor dispara solo
    // a quien tenga esto encendido, y estos ya disparan proyectiles.
    ship.isFiringWeapon = false;

    const dx = target.x - ship.x, dy = target.y - ship.y, dz = target.z - ship.z;
    const dist = Math.sqrt(dx * dx + dy * dy + dz * dz) || 0.001;
    const tv = { x: target.vx || 0, y: target.vy || 0, z: target.vz || 0 };
    const frente = _frente(ship);

    // --- Maniobra ---
    let meta;
    if (tipo === 'grande') {
        // Rodear a media distancia: un punto de la circunferencia, un poco
        // por delante en el sentido de giro (la tangente es radial x arriba).
        const rx = -dx / dist, ry = -dy / dist, rz = -dz / dist;
        if (!ship.sentidoOrbita) ship.sentidoOrbita = Math.random() < 0.5 ? 1 : -1;
        let tx = -rz, tz = rx;
        const tl = Math.hypot(tx, tz) || 1;
        tx = tx / tl * ship.sentidoOrbita; tz = tz / tl * ship.sentidoOrbita;
        meta = {
            x: target.x + rx * c.orbita + tx * 150,
            y: target.y + ry * c.orbita + 30,
            z: target.z + rz * c.orbita + tz * 150,
        };
    } else {
        if (!ship.fase) ship.fase = 'ataque';
        if (ship.fase === 'ataque') {
            // A donde vas a estar, no a donde estas.
            const t = Math.min(1.5, dist / c.vmax * 0.5);
            meta = { x: target.x + tv.x * t, y: target.y + tv.y * t, z: target.z + tv.z * t };
            if (dist < 120) {
                // Rompe: sigue de largo y tuerce fuerte hacia un lado al
                // azar. A 120 m y no mas cerca: con el giro que tiene, mas
                // tarde es una embestida y no una pasada.
                ship.fase = 'rompe';
                ship.faseT = 2.5 + Math.random() * 1.5;
                const az = { x: (Math.random() - 0.5) * 2, y: (Math.random() - 0.5) * 0.8, z: (Math.random() - 0.5) * 2 };
                const l = Math.hypot(frente.x + az.x, frente.y + az.y, frente.z + az.z) || 1;
                ship.rompeDir = { x: (frente.x + az.x) / l, y: (frente.y + az.y) / l, z: (frente.z + az.z) / l };
            }
        }
        if (ship.fase === 'rompe') {
            const r = ship.rompeDir || frente;
            meta = { x: ship.x + r.x * 400, y: ship.y + r.y * 400, z: ship.z + r.z * 400 };
            ship.faseT -= DT;
            if (ship.faseT <= 0 && dist > 250) ship.fase = 'ataque';
            if (dist > 420) ship.fase = 'ataque';
        }
    }
    _vuela(ship, meta, c.vmax, c, planetas, aire);

    // --- Cañones ---
    const canon = CANON_DE[tipo];
    ship.cicloCanon = (ship.cicloCanon || 0) - DT;
    if (ship.rafagaQueda > 0) {
        ship.entreCanon = (ship.entreCanon || 0) - DT;
        if (ship.entreCanon <= 0) {
            ship.rafagaQueda--;
            ship.entreCanon = c.entre;
            const f = _frente(ship);
            const o = tipo === 'grande'
                ? { x: ship.x, y: ship.y, z: ship.z }
                : { x: ship.x + f.x * 4, y: ship.y + f.y * 4, z: ship.z + f.z * 4 };
            disparaNpc(ship, o, Disparos.apuntaNpc(o, target, canon, c.error), canon, target.id);
        }
    } else if (ship.cicloCanon <= 0 && dist <= c.alcance) {
        // Solo si lo tiene delante del morro (los grandes, con torretas,
        // en cualquier direccion).
        const t = Disparos.interceptacion(ship, target, tv, canon.velocidad) || 0;
        const lx = target.x + tv.x * t - ship.x, ly = target.y + tv.y * t - ship.y, lz = target.z + tv.z * t - ship.z;
        const ll = Math.hypot(lx, ly, lz) || 1;
        const cos = (lx * frente.x + ly * frente.y + lz * frente.z) / ll;
        if (cos >= Math.cos(c.cono * Math.PI / 180)) {
            ship.rafagaQueda = c.rafaga;
            ship.entreCanon = 0;
            ship.cicloCanon = c.cadencia;
        }
    }

    // --- Misiles, los grandes ---
    if (tipo === 'grande' && lanzaMisil) lanzaMisil(ship, target);
}

/** Hacia donde mira: su morro si vuela con fisica, si no su velocidad, si no sus angulos. */
function _frente(ship) {
    if (ship.morro) return ship.morro;
    const v = Math.hypot(ship.vx || 0, ship.vy || 0, ship.vz || 0);
    if (v > 1) return { x: ship.vx / v, y: ship.vy / v, z: ship.vz / v };
    const yr = (ship.rotY || 0) * Math.PI / 180, pr = (ship.rotX || 0) * Math.PI / 180;
    return { x: Math.sin(yr) * Math.cos(pr), y: Math.sin(pr), z: Math.cos(yr) * Math.cos(pr) };
}

/**
 * Un paso de vuelo con fisica hacia `meta` (ver TIPOS_CAZA): el morro gira
 * con aceleracion limitada, el motor empuja hacia el morro y los
 * propulsores laterales corrigen la deriva, sin pasar de `gmax`. Rodea los
 * planetas por el camino, igual que `_moveTowards`. Puro salvo `ship`:
 * server/tests/npc_fisica.js.
 */
function _vuela(ship, meta, vel, c, planetas, aire = null) {
    // En el aire no se rodea el planeta por arriba (rodeo.js empuja a todo lo
    // que baje de 400 m hacia la capa de los 4,5 km): se sigue el terreno.
    const rumbo = (!aire && planetas && planetas.length) ? Rodeo.evita(ship, meta, planetas) : meta;
    const dx = rumbo.x - ship.x, dy = rumbo.y - ship.y, dz = rumbo.z - ship.z;
    const l = Math.hypot(dx, dy, dz);
    if (l < 0.5) return;
    let des = { x: dx / l, y: dy / l, z: dz / l };
    if (aire) des = _sigueTerreno(ship, des, c, aire);
    const acelGiro = c.acelGiro || c.giro * 2;
    const lat = c.lat || c.acel;
    const gmax = c.gmax || 1e9;

    // --- El morro: su giro acelera y frena ---
    let m = ship.morro ? ship.morro : _frente(ship);
    let w = ship.wGiro || { x: 0, y: 0, z: 0 };
    let ax = m.y * des.z - m.z * des.y, ay = m.z * des.x - m.x * des.z, az = m.x * des.y - m.y * des.x;
    const sen = Math.hypot(ax, ay, az);
    const cos = m.x * des.x + m.y * des.y + m.z * des.z;
    const ang = Math.atan2(sen, cos);
    if (sen > 1e-6) { ax /= sen; ay /= sen; az /= sen; } else if (cos < 0) {
        // Justo de espaldas: cualquier eje perpendicular vale.
        const ref = Math.abs(m.y) < 0.9 ? { x: 0, y: 1, z: 0 } : { x: 1, y: 0, z: 0 };
        ax = m.y * ref.z - m.z * ref.y; ay = m.z * ref.x - m.x * ref.z; az = m.x * ref.y - m.y * ref.x;
        const al = Math.hypot(ax, ay, az) || 1; ax /= al; ay /= al; az /= al;
    } else { ax = 0; ay = 0; az = 0; }
    // La tasa que pide: la que le deja frenar a tiempo, hasta su maximo.
    // Y nunca mas de lo que falta en un tic: cerca del rumbo, se clava.
    const tasa = Math.min(c.giro, Math.sqrt(2 * acelGiro * ang) * 0.9, ang / DT);
    let ddx = ax * tasa - w.x, ddy = ay * tasa - w.y, ddz = az * tasa - w.z;
    const dl = Math.hypot(ddx, ddy, ddz);
    const dmax = acelGiro * DT;
    if (dl > dmax) { ddx *= dmax / dl; ddy *= dmax / dl; ddz *= dmax / dl; }
    w = { x: w.x + ddx, y: w.y + ddy, z: w.z + ddz };
    const wl = Math.hypot(w.x, w.y, w.z);
    if (wl > 1e-9) {
        // Rodrigues: el morro gira wl*DT alrededor de w.
        const kx = w.x / wl, ky = w.y / wl, kz = w.z / wl, a = wl * DT;
        const ca = Math.cos(a), sa = Math.sin(a);
        const kdm = kx * m.x + ky * m.y + kz * m.z;
        m = {
            x: m.x * ca + (ky * m.z - kz * m.y) * sa + kx * kdm * (1 - ca),
            y: m.y * ca + (kz * m.x - kx * m.z) * sa + ky * kdm * (1 - ca),
            z: m.z * ca + (kx * m.y - ky * m.x) * sa + kz * kdm * (1 - ca),
        };
        const ml = Math.hypot(m.x, m.y, m.z) || 1;
        m = { x: m.x / ml, y: m.y / ml, z: m.z / ml };
    }

    // --- En el aire: perdida y rachas, que tuercen el morro ---
    const dens = aire ? Math.max(0, Math.min(1, aire.dens || 0)) : 0;
    const wv = aire ? (aire.viento || { x: 0, y: 0, z: 0 }) : { x: 0, y: 0, z: 0 };
    let perdida = 0;
    if (dens > 0.05) {
        const vfA = ((ship.vx || 0) - wv.x) * m.x + ((ship.vy || 0) - wv.y) * m.y + ((ship.vz || 0) - wv.z) * m.z;
        perdida = Math.max(0, Math.min(1, 1 - vfA / (c.vPerdida || 30))) * dens;
        if (perdida > 0) {
            // Sin sustentacion el morro cae hacia el suelo.
            const u = aire.up;
            const cx = -(m.y * u.z - m.z * u.y), cy = -(m.z * u.x - m.x * u.z), cz = -(m.x * u.y - m.y * u.x);
            w = { x: w.x + cx * perdida * 1.2 * DT, y: w.y + cy * perdida * 1.2 * DT, z: w.z + cz * perdida * 1.2 * DT };
        }
        const rq = aire.racha;
        if (rq) {
            const k = RACHA_GIRO * (aire.rafaga || 0) * dens;
            w = { x: w.x + (m.y * rq[2] - m.z * rq[1]) * k, y: w.y + (m.z * rq[0] - m.x * rq[2]) * k, z: w.z + (m.x * rq[1] - m.y * rq[0]) * k };
        }
    }

    // --- La velocidad: motor hacia el morro y propulsores laterales ---
    // En el aire, respecto al aire: el viento se suma al final. La caida de
    // la perdida va aparte (`caida`): los laterales no la anulan, solo el ala
    // cuando vuelve a sostener.
    const up0 = aire ? aire.up : { x: 0, y: 0, z: 0 };
    const caida0 = ship.caida || 0;
    const vx0 = (ship.vx || 0) - wv.x + up0.x * caida0, vy0 = (ship.vy || 0) - wv.y + up0.y * caida0,
        vz0 = (ship.vz || 0) - wv.z + up0.z * caida0;
    const vf = vx0 * m.x + vy0 * m.y + vz0 * m.z;
    let px = vx0 - m.x * vf, py = vy0 - m.y * vf, pz = vz0 - m.z * vf;
    const pl = Math.hypot(px, py, pz);
    // Empuje adelante (o retro), hacia la velocidad pedida.
    const aF = Math.max(-c.acel, Math.min(c.acel, (vel - vf) / DT));
    // Lo de lado se corrige con los laterales -y en el aire, con las alas,
    // que dan mas cuanto mas rapido-, sin pasar de lo que aguanta el piloto.
    const q = vf > 0 ? Math.min(1.6, (vf / (c.vRef || 60)) ** 2) : 0;
    const latAire = lat + (c.ala || 0) * dens * q * (1 - perdida);
    const aL = Math.min(latAire, gmax, pl / DT);
    if (pl > 1e-9) { const k = (pl - aL * DT) / pl; px *= k; py *= k; pz *= k; }
    const vfN = vf + aF * DT;
    let nvx = m.x * vfN + px, nvy = m.y * vfN + py, nvz = m.z * vfN + pz;
    // En perdida cae cada vez mas deprisa; con el ala sosteniendo, se recupera.
    let caida = caida0;
    if (dens > 0.05 && perdida > 0.02) caida += (aire.g || 9.81) * perdida * DT;
    else caida = Math.max(0, caida - CAIDA_RECUPERA * DT);
    ship.caida = caida;
    if (dens > 0.05) {
        // Las rachas empujan.
        const rq = aire.racha;
        if (rq) {
            const k = RACHA_VEL * (aire.rafaga || 0) * dens * DT;
            nvx += rq[0] * k; nvy += rq[1] * k; nvz += rq[2] * k;
        }
    }
    ship.vx = nvx + wv.x - up0.x * caida; ship.vy = nvy + wv.y - up0.y * caida; ship.vz = nvz + wv.z - up0.z * caida;
    ship.x += ship.vx * DT; ship.y += ship.vy * DT; ship.z += ship.vz * DT;
    ship.perdida = perdida;
    if (aire && aire.agl) {
        // Nunca bajo el suelo: si lo roza, se le sube y se le quita la bajada.
        const h = aire.agl(ship.x, ship.y, ship.z);
        if (h < SUELO_MIN) {
            const sube = SUELO_MIN - h;
            ship.x += aire.up.x * sube; ship.y += aire.up.y * sube; ship.z += aire.up.z * sube;
            const vb = ship.vx * aire.up.x + ship.vy * aire.up.y + ship.vz * aire.up.z;
            if (vb < 0) { ship.vx -= aire.up.x * vb; ship.vy -= aire.up.y * vb; ship.vz -= aire.up.z * vb; }
            ship.caida = 0;
            ship.rozaSuelo = (ship.rozaSuelo || 0) + 1;
        }
    }
    ship.speed = Math.hypot(ship.vx, ship.vy, ship.vz);
    ship.morro = m;
    ship.wGiro = w;
    ship.derrape = pl > 1e-6 ? Math.atan2(Math.hypot(px, py, pz), Math.max(0.01, vfN)) : 0;
    ship.rotY = Math.atan2(m.x, m.z) * 180 / Math.PI;
    ship.rotX = Math.asin(Math.max(-1, Math.min(1, m.y))) * 180 / Math.PI;
    // Se inclina hacia donde gira (guiñada a estribor = ala de estribor
    // abajo = rotZ positivo, como la nave del piloto en vuelo.js): solo se
    // ve, pero un caza que gira plano parece un tornillo.
    const incl = Math.max(-65, Math.min(65, -w.y * 50 * Math.min(1, ship.speed / 20)));
    ship.rotZ = (ship.rotZ || 0) + (incl - (ship.rotZ || 0)) * 0.3;
}

/**
 * Seguir el terreno: mira la altura sobre el suelo ahora y donde estara en
 * 1,5 y 3 s; si se acerca a su minimo (`c.agl`), endereza el rumbo hacia
 * arriba, y cerca del suelo no deja picar. Devuelve el rumbo corregido.
 */
function _sigueTerreno(ship, des, c, aire) {
    const u = aire.up;
    const minimo = c.agl || 45;
    if (!aire.agl) return des;
    let peor = aire.agl(ship.x, ship.y, ship.z);
    for (const t of [1.5, 3.0]) {
        peor = Math.min(peor, aire.agl(ship.x + (ship.vx || 0) * t, ship.y + (ship.vy || 0) * t, ship.z + (ship.vz || 0) * t));
    }
    let d = des;
    const baja = d.x * u.x + d.y * u.y + d.z * u.z;
    if (peor < minimo * 1.5 && baja < 0) {
        // No picar mas: lo que el rumbo tiene de bajada, fuera.
        d = { x: d.x - u.x * baja, y: d.y - u.y * baja, z: d.z - u.z * baja };
    }
    if (peor < minimo * 2) {
        const k = Math.min(2.5, (minimo * 2 - peor) / minimo);
        d = { x: d.x + u.x * k, y: d.y + u.y * k, z: d.z + u.z * k };
    }
    const l = Math.hypot(d.x, d.y, d.z) || 1;
    ship.aglVista = peor;
    return { x: d.x / l, y: d.y / l, z: d.z / l };
}

/**
 * Lo que hace en el aire quien vive en el (emboscadas y patrullas de las
 * guaridas, emboscadas.js) cuando no esta atacando: PATROL da vueltas a su
 * `patrulla` ({x,y,z,radio}) a su altura; RETURN vuelve a su punto de
 * salida. Siempre con fisica y siguiendo el terreno.
 */
function _vueloAereo(ship, aire) {
    const c = TIPOS_CAZA[_tipoCaza(ship)];
    ship.vueloPropio = true;
    ship.isFiringWeapon = false;
    let meta;
    const p = ship.patrulla;
    if (ship.aiState === 'PATROL' && p) {
        // Un punto de la circunferencia un poco por delante: da vueltas.
        const u = aire.up;
        const rx = ship.x - p.x, ry = ship.y - p.y, rz = ship.z - p.z;
        const ru = rx * u.x + ry * u.y + rz * u.z;
        let hx = rx - u.x * ru, hy = ry - u.y * ru, hz = rz - u.z * ru;
        let hl = Math.hypot(hx, hy, hz);
        if (hl < 1) {
            const e = Math.abs(u.x) < 0.9 ? { x: 1, y: 0, z: 0 } : { x: 0, y: 1, z: 0 };
            hx = e.x; hy = e.y; hz = e.z; hl = 1;
        }
        hx /= hl; hy /= hl; hz /= hl;
        const tx = u.y * hz - u.z * hy, ty = u.z * hx - u.x * hz, tz = u.x * hy - u.y * hx;
        const r = p.radio || 2000;
        meta = { x: p.x + (hx * 0.92 + tx * 0.4) * r, y: p.y + (hy * 0.92 + ty * 0.4) * r, z: p.z + (hz * 0.92 + tz * 0.4) * r };
    } else {
        meta = { x: ship.spawnX, y: ship.spawnY, z: ship.spawnZ };
        if (Math.hypot(ship.x - meta.x, ship.y - meta.y, ship.z - meta.z) < 150) ship.aiState = 'PATROL';
    }
    _vuela(ship, meta, c.vmax * (ship.aiState === 'PATROL' ? 0.6 : 0.85), c, null, aire);
}

/**
 * Mueve la nave hacia (tx,ty,tz), rodeando por el camino cualquier
 * planeta del sistema que el tramo recto atravesaria.
 *
 * El rumbo de vuelo puede desviarse -rodea.js apunta a un lado si hace
 * falta-, pero la distancia que se DEVUELVE es siempre la de verdad hasta
 * el destino real: quien llama (por ejemplo `_handleReturnState`, que
 * mira si ya esta a menos de 30 unidades de casa) necesita saber cuando
 * ha llegado, no cuando ha llegado al ultimo punto de rodeo.
 */
function _moveTowards(ship, tx, ty, tz, speed, planetas) {
    const dx = tx - ship.x;
    const dy = ty - ship.y;
    const dz = tz - ship.z;
    const dist = Math.sqrt(dx * dx + dy * dy + dz * dz);

    const rumbo = (planetas && planetas.length)
        ? Rodeo.evita(ship, { x: tx, y: ty, z: tz }, planetas)
        : { x: tx, y: ty, z: tz };
    const rdx = rumbo.x - ship.x;
    const rdy = rumbo.y - ship.y;
    const rdz = rumbo.z - ship.z;
    const rdist = Math.sqrt(rdx * rdx + rdy * rdy + rdz * rdz);

    if (rdist > 1.0) {
        const vx = (rdx / rdist) * speed;
        const vy = (rdy / rdist) * speed;
        const vz = (rdz / rdist) * speed;

        ship.x += vx * DT;
        ship.y += vy * DT;
        ship.z += vz * DT;

        ship.rotY = Math.atan2(rdx, rdz) * (180.0 / Math.PI);
        ship.rotX = Math.atan2(rdy, Math.sqrt(rdx * rdx + rdz * rdz)) * (180.0 / Math.PI);
    }
    // Fuera del combate de caza vuela a la antigua: el morro y el giro de la
    // fisica (_vuela) ya no valen, y al volver al combate se parte de aqui.
    ship.morro = null;
    ship.wGiro = null;
    ship.rotZ = 0;
    ship.caida = 0;

    return dist;
}

module.exports = {
    TIPOS_CAZA,
    MEMORIA_MS,
    _vuela,
    _vueloAereo,
    initNpcData,
    updateAllNpcs
};
