/**
 * COMBATE: misiles, disparos, daño, muertes y agresion.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

const Sistemas = require('../sistemas_nave');
const Ajustes = require('../ajustes');

let ctx;
let DT, DURACION_CRIMINAL_MS, DURACION_RESTOS_NPC_MS, Disparos, Facciones, IANave, Misiles, Radio,
    SEGURIDAD_ALTA, SOLAR_SYSTEMS, broadcastEventToSystem, createShip, danaCargaPorImpacto,
    disparosEnVuelo, historialPos, mataJugador, misilesEnVuelo, sendToPlayer, ships;

function conecta(c) {
    ctx = c;
    ({ DT, DURACION_CRIMINAL_MS, DURACION_RESTOS_NPC_MS, Disparos, Facciones, IANave, Misiles,
    Radio, SEGURIDAD_ALTA, SOLAR_SYSTEMS, broadcastEventToSystem, createShip, danaCargaPorImpacto,
    disparosEnVuelo, historialPos, mataJugador, misilesEnVuelo, sendToPlayer, ships } = ctx);
}

/**
 * Suelta un misil y se lo cuenta al sistema. El cliente lo dibuja desde
 * aqui: lo ve salir del lanzador, y el serpenteo lo pone el.
 */
function lanzaMisil(nave, objetivo, conf) {
    const m = Misiles.lanza(nave, objetivo, conf);
    misilesEnVuelo.set(m.id, m);
    agrede(nave, objetivo, nave.systemId);
    broadcastEventToSystem(nave.systemId, {
        type: 's_missile_launched',
        id: m.id,
        attackerId: m.atacanteId,
        targetId: m.objetivoId,
        x: m.x, y: m.y, z: m.z,
        vx: m.vx, vy: m.vy, vz: m.vz,
        semilla: m.semilla,
    });
    IANave.misil(nave, objetivo);
}

/** Lo que pide npc_ai.js: un crucero pirata lanza si puede, y si no, nada. */
function lanzaMisilNpc(nave, objetivo) {
    if (Misiles.puedeLanzar(nave, objetivo, Misiles.MISIL_NPC) !== '') return;
    lanzaMisil(nave, objetivo, Misiles.MISIL_NPC);
}

/**
 * Un tic de todos los misiles: vuelan, pegan o se pierden. El daño va por
 * el mismo camino que el laser -aplicaDanio y resuelveMuerte-, asi que un
 * misil mata igual, paga la misma recompensa y deja los mismos restos.
 */
function avanzaMisiles() {
    for (const [id, m] of misilesEnVuelo) {
        const objetivo = ships.get(m.objetivoId);
        const r = Misiles.avanza(m, objetivo, DT);
        if (r === 'vuela') continue;
        misilesEnVuelo.delete(id);

        if (r === 'perdido') {
            broadcastEventToSystem(m.sistema, {
                type: 's_missile_lost', id: m.id, x: m.x, y: m.y, z: m.z,
            });
            IANave.misilAcaba(ships.get(m.atacanteId), objetivo, false);
            continue;
        }

        aplicaDanio(objetivo, m.danio, m);
        IANave.misilAcaba(ships.get(m.atacanteId), objetivo, true);
        broadcastEventToSystem(m.sistema, {
            type: 's_missile_hit',
            id: m.id,
            attackerId: m.atacanteId,
            targetId: objetivo.id,
            damage: m.danio,
            x: m.x, y: m.y, z: m.z,
            targetShield: objetivo.shield,
            targetArmor: objetivo.armor,
            targetHull: objetivo.hull,
        });
        if (objetivo.hull <= 0 && !objetivo.isDestroyed) {
            // Quien lo lanzo puede haberse desconectado con el misil en el
            // aire: el misil mata igual, pero ya no cobra nadie.
            const atacante = ships.get(m.atacanteId)
                || { id: m.atacanteId, name: 'un misil', isNPC: true };
            resuelveMuerte(atacante, objetivo, m.sistema);
        }
    }
}

/** Los misiles de un sistema, tal como van en `s_world_state`. */
function misilesDe(sysId) {
    const out = [];
    for (const m of misilesEnVuelo.values()) {
        if (m.sistema !== sysId) continue;
        out.push({
            id: m.id, x: +m.x.toFixed(2), y: +m.y.toFixed(2), z: +m.z.toFixed(2),
            vx: +m.vx.toFixed(2), vy: +m.vy.toFixed(2), vz: +m.vz.toFixed(2),
            targetId: m.objetivoId,
        });
    }
    return out;
}

/**
 * Da de alta un proyectil y se lo cuenta al sistema. Los clientes lo
 * dibujan desde aqui; el del propio tirador ya lo dibujo al disparar y lo
 * reconoce por `cseq`.
 */
function registraDisparo(nave, pr, objetivoId) {
    disparosEnVuelo.set(pr.id, pr);
    broadcastEventToSystem(nave.systemId, {
        type: 's_disparo',
        id: pr.id,
        attackerId: nave.id,
        cseq: pr.cseq || 0,
        x: +pr.x.toFixed(2), y: +pr.y.toFixed(2), z: +pr.z.toFixed(2),
        dx: +pr.dx.toFixed(4), dy: +pr.dy.toFixed(4), dz: +pr.dz.toFixed(4),
        v: pr.conf.velocidad,
        vida: pr.conf.vida,
        // A quien apuntaba un NPC: el HUD avisa de fuego entrante.
        objetivoId: objetivoId || '',
        // De que torreta de la IA de a bordo sale, si sale de una (torretas.js).
        torreta: pr.torreta || undefined,
    });
}

/** Lo que pide npc_ai.js para disparar un cañon. */
function disparaNpc(nave, o, d, conf, objetivoId) {
    const ahora = Date.now();
    const pr = Disparos.dispara(nave, o, d, ahora, ahora, conf);
    pr.faccion = Facciones.de(nave);
    registraDisparo(nave, pr, objetivoId);
}

/**
 * Un tic de todos los proyectiles. Antes, se anota donde esta cada nave
 * (el historial de la compensacion de retardo). El daño va por el mismo
 * camino que el laser y el misil.
 */
function avanzaDisparos() {
    const ahora = Date.now();
    const porSistema = new Map();
    for (const n of ships.values()) {
        if (!Disparos.esBlanco(n)) continue;
        historialPos.anota(n, ahora);
        let l = porSistema.get(n.systemId);
        if (!l) { l = []; porSistema.set(n.systemId, l); }
        l.push(n);
    }
    for (const id of historialPos.muestras.keys()) {
        if (!ships.has(id)) historialPos.olvida(id);
    }
    // Entre NPC del mismo bando no hay fuego amigo; un piloto, en cambio,
    // pega a quien se le cruce, y si es un inocente, `agrede` lo apunta.
    const esAmigo = (pr, n) => pr.faccion && n.isNPC && Facciones.de(n) === pr.faccion;
    const posEn = (n, t) => historialPos.posicion(n, t);

    for (const [id, pr] of disparosEnVuelo) {
        const r = Disparos.avanza(pr, porSistema.get(pr.sistema) || [], DT, posEn, esAmigo);
        if (r.r === 'vuela') continue;
        disparosEnVuelo.delete(id);
        if (r.r !== 'impacto') continue;

        const blanco = r.nave;
        const atacante = ships.get(pr.atacanteId)
            || { id: pr.atacanteId, name: 'un disparo', isNPC: true };
        aplicaDanio(blanco, pr.danio, pr);
        if (ships.has(pr.atacanteId)) agrede(atacante, blanco, pr.sistema);
        broadcastEventToSystem(pr.sistema, {
            type: 's_disparo_impacto',
            id: pr.id,
            attackerId: pr.atacanteId,
            cseq: pr.cseq || 0,
            targetId: blanco.id,
            damage: pr.danio,
            x: +pr.x.toFixed(2), y: +pr.y.toFixed(2), z: +pr.z.toFixed(2),
            targetShield: blanco.shield,
            targetArmor: blanco.armor,
            targetHull: blanco.hull,
            torreta: pr.torreta || undefined,
        });
        if (blanco.hull <= 0 && !blanco.isDestroyed) {
            // Si lo remata una torreta, la IA de a bordo se lo apunta (torretas.js).
            muerteDeTorreta = !!pr.torreta;
            resuelveMuerte(atacante, blanco, pr.sistema);
            muerteDeTorreta = false;
        }
    }
}

// El derribo que se esta resolviendo lo ha hecho una torreta de la IA.
let muerteDeTorreta = false;

// El aviso de la IA de a bordo por familia de la pieza tocada.
const AVISO_FAMILIA = {
    energia: 'averia_energia', distribucion: 'averia_energia', avionica: 'averia_avionica',
    propulsion: 'averia_propulsion', viaje: 'averia_viaje', termica: 'averia_fluidos', combustible: 'averia_fluidos',
    defensa: 'averia_escudo', armas: 'averia_armas', utilidad: 'averia_armas', vida: 'averia_vida', modulo: 'averia_modulo',
};

/**
 * El daño de un disparo, por capas: primero el escudo, luego el blindaje y
 * lo que sobre, al casco. Lo mismo para el laser que para el misil. Lo que
 * llega al casco, ademas, rompe algo concreto cerca de por donde entra
 * (sistemas_nave/, `impacto`): `origen` es de donde viene el golpe.
 */
function aplicaDanio(targetShip, danio, origen) {
    let dmg = danio;
    if (targetShip.shield > 0) {
        const shieldDmg = Math.min(targetShip.shield, dmg);
        targetShip.shield -= shieldDmg;
        dmg -= shieldDmg;
    }
    if (dmg > 0 && targetShip.armor > 0) {
        const armorDmg = Math.min(targetShip.armor, dmg);
        targetShip.armor -= armorDmg;
        dmg -= armorDmg;
    }
    if (dmg > 0) {
        targetShip.hull = Math.max(0, targetShip.hull - dmg);
        // Un impacto que atraviesa el blindaje sacude la bodega:
        // una caja al azar se lleva parte.
        if (!targetShip.isNPC && targetShip.kgCajas > 0) danaCargaPorImpacto(targetShip, dmg);
        if (!targetShip.isNPC && origen && targetShip.hull > 0) {
            const r = Sistemas.impacto(targetShip, dmg, origen);
            if (r && r.tipo !== 'estructura') {
                sendToPlayer(targetShip.id, Object.assign({ type: 's_sistema_averia' }, r,
                    { estado: r.tipo === 'linea' ? r.estado : undefined, sistemas: Sistemas.paraCliente(targetShip) }));
                IANave.evento(targetShip, r.tipo === 'linea' ? 'linea_cortada' : (AVISO_FAMILIA[r.familia] || 'averia_energia'));
            }
        }
    }
}

/**
 * Lo que pasa cuando un disparo -laser o misil- deja una nave a cero: el
 * aviso a todo el sistema, y despues restos, recompensa, rebrote del NPC
 * o la muerte del piloto, segun quien fuera.
 */
function resuelveMuerte(ship, targetShip, sysId) {
    targetShip.isDestroyed = true;
    // La IA de a bordo del que dispara: un pirata cobrado o un hostil menos.
    // Un civil derribado no se celebra.
    if (ship && !ship.isNPC && targetShip.isNPC && !targetShip.oficio) {
        const pre = muerteDeTorreta ? 'torreta_' : '';
        IANave.evento(ship, pre + (targetShip.bounty ? 'recompensa' : 'abatido'), { creditos: targetShip.bounty || 0 });
    }
    broadcastEventToSystem(sysId, {
        type: 's_ship_destroyed',
        shipId: targetShip.id,
        killerId: ship.id
    });

    if (targetShip.deBatalla) {
        // Una nave de una batalla NO rebrota: su
        // sitio en el libro queda a cero y lo que
        // deja son restos. Sin esta guarda, el
        // bando al que el jugador ayuda se
        // reconstruye solo cada diez segundos y la
        // batalla no se decide jamas.
        targetShip.hull = 0;
        targetShip.armor = 0;
        targetShip.shield = 0;
        targetShip.isDestroyed = false;
    } else if (targetShip.isNPC) {
        // Recompensa y botin -item 8-. Solo si el
        // NPC los trae en sus datos (los piratas
        // con `bounty`), solo si quien lo mato es
        // un piloto (que un NPC cobre por matar a
        // otro NPC no significa nada), y nunca
        // para la flota civil de un evento -tiene
        // `oficio`, no es un enemigo, es una
        // victima-.
        if (!ship.isNPC && !targetShip.oficio && targetShip.bounty) {
            ship.credits = (ship.credits || 0) + targetShip.bounty;
            sendToPlayer(ship.id, {
                type: 's_bounty',
                creditos: targetShip.bounty,
                de: targetShip.name,
            });
            Radio.suceso('recompensa', { piloto: ship.name, npc: targetShip.name,
                creditos: targetShip.bounty, sistema: sysId });
            if (targetShip.lootOre) {
                const restoId = targetShip.id + '_restos_' + Date.now();
                const resto = createShip(restoId, '💥 Restos de ' + targetShip.name, sysId);
                resto.x = targetShip.x; resto.y = targetShip.y; resto.z = targetShip.z;
                resto.isNPC = true;
                resto.entityType = 'asteroid';
                resto.oreType = targetShip.lootOre;
                resto.oreAmount = targetShip.lootAmount;
                resto.maxOre = targetShip.lootAmount;
                resto.maxSpeed = 0;
                // Sin evento real detras: este id no
                // coincidira nunca con nada que
                // `sincronizaEventos` de por debido,
                // asi que entra directo en su barrido
                // de limpieza -mismo camino que un
                // resto de batalla, mismo respeto a
                // "nada desaparece delante de nadie".
                resto.deEvento = 'recompensa_' + targetShip.id;
                resto.esResto = true;
                resto.caduca = Date.now() + (Ajustes.valor('restos_npc_min') * 60000);
                resto.modelo = 'restos';
                ships.set(restoId, resto);
            }
        }
        // Rebrota, pero no encima de sus restos: antes solo se le rellenaba
        // la vida a los diez segundos y volvia a aparecer en el mismo
        // punto, delante del que lo acababa de matar. Ahora tarda un
        // minuto y sale en su zona de patrulla, del lado contrario a
        // donde cayo.
        const muertoX = targetShip.x, muertoZ = targetShip.z;
        setTimeout(() => {
            if (!ships.has(targetShip.id)) return;
            const cx = targetShip.spawnX !== undefined ? targetShip.spawnX : muertoX;
            const cy = targetShip.spawnY !== undefined ? targetShip.spawnY : targetShip.y;
            const cz = targetShip.spawnZ !== undefined ? targetShip.spawnZ : muertoZ;
            let ang = Math.atan2(cz - muertoZ, cx - muertoX);
            if (!isFinite(ang) || (cx === muertoX && cz === muertoZ)) ang = Math.random() * Math.PI * 2;
            ang += (Math.random() - 0.5) * Math.PI * 0.5;
            const rad = 250 + Math.random() * 150;
            targetShip.x = cx + Math.cos(ang) * rad;
            targetShip.y = cy;
            targetShip.z = cz + Math.sin(ang) * rad;
            targetShip.vx = 0; targetShip.vy = 0; targetShip.vz = 0;
            targetShip.aiState = 'PATROL';
            targetShip.waypointX = targetShip.x;
            targetShip.waypointY = targetShip.y;
            targetShip.waypointZ = targetShip.z;
            targetShip.isFiringWeapon = false;
            targetShip.isDestroyed = false;
            targetShip.shield = targetShip.maxShield;
            targetShip.armor = targetShip.maxArmor;
            targetShip.hull = targetShip.maxHull;
        }, 60000);
    } else {
        // El respawn del jugador no estaba "mal": no
        // existia. El del NPC se escribio como caso
        // particular dentro de este if y el del
        // jugador nunca se llego a escribir, asi que
        // una nave con el casco a cero se quedaba
        // fuera del bucle del tick -que abre con
        // `if (ship.isDestroyed) continue`- para
        // siempre: sin fisica, sin estado y sin
        // responder a ningun comando.
        mataJugador(targetShip, ship);
    }
}

/**
 * Marca a `ship` como criminal si acaba de disparar a un inocente en un
 * sistema de alta seguridad. No hace falta matar a nadie: el disparo ya
 * es la agresion, igual que en la vida real de un sistema vigilado.
 *
 * "Inocente" es cualquiera que no sea pirata -un piloto, un civil
 * desarmado, o la propia guardia-. Disparar a un pirata nunca es
 * agresion, en ningun sistema: es la razon de ser de la recompensa.
 *
 * La marca la lee `npc_ai.js` para que la guardia del sistema le
 * dispare al criminal aunque su faccion -normalmente 'piloto'- no sea
 * hostil por tabla.
 */
function agrede(ship, targetShip, sistemaId) {
    if (ship.isNPC) return;
    // Quien dispara a un pirata pierde un rato la tregua del novato (npc_ai.js):
    // los piratas se defienden.
    if (Facciones.de(targetShip) === 'pirata') { ship.atacaPiratasHasta = Date.now() + 120000; return; }
    const seguridad = (SOLAR_SYSTEMS[sistemaId] && SOLAR_SYSTEMS[sistemaId].security) || 0;
    if (seguridad < Ajustes.valor('ley_seguridad_alta')) return;

    const yaEraCriminal = ship.criminal && ship.criminalUntil > Date.now();
    ship.criminal = true;
    ship.criminalUntil = Date.now() + (Ajustes.valor('ley_criminal_min') * 60000);
    if (!yaEraCriminal) {
        console.log(`[AGRESION] ${ship.name} marcado criminal en ${sistemaId} por disparar a ${targetShip.name}`);
        Radio.suceso('criminal', { piloto: ship.name, sistema: sistemaId }, 'criminal_' + ship.id);
        IANave.evento(ship, 'criminal');
        sendToPlayer(ship.id, {
            type: 's_criminal',
            sistema: sistemaId,
            hasta: ship.criminalUntil,
            texto: 'Agresión detectada. La seguridad de ' + sistemaId.replace('_', ' ')
                + ' te tiene marcado durante ' + Math.round((Ajustes.valor('ley_criminal_min') * 60000) / 60000) + ' minutos.',
        });
    }
}

module.exports = {
    conecta, lanzaMisil, lanzaMisilNpc, avanzaMisiles, misilesDe, registraDisparo, disparaNpc,
    avanzaDisparos, aplicaDanio, resuelveMuerte, agrede,
};
