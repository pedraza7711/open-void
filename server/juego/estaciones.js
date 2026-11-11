/**
 * ESTACIONES ABANDONADAS: inventario, a pie, armas de mano y peligros.
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

let ctx;
const Combustible = require('../combustible');
const Ajustes = require('../ajustes');
let Armas, EstacionIA, EstacionPeligros, Estaciones, Inventario, Objetos, guardaFichaDe,
    landedCityOf, numFinito, ships, socketDe;

function conecta(c) {
    ctx = c;
    ({ Armas, EstacionIA, EstacionPeligros, Estaciones, Inventario, Objetos, guardaFichaDe,
    landedCityOf, numFinito, ships, socketDe } = ctx);
}

/**
 * Deja al jugador fuera de juego y programa su reaparicion.
 */
// ------------------------------------------------------------
//  ESTACIONES ABANDONADAS E INVENTARIO PERSONAL
//
//  El plano de cada estacion y lo que pasa dentro viven en estaciones.js;
//  aqui solo se decide quien puede entrar, se aparca la nave y se habla
//  con los clientes. Dentro, las foot* del piloto son coordenadas DE LA
//  ESTACION (su esclusa en el origen), no del sistema.
// ------------------------------------------------------------

// A cuanto hay que acercarse a la estacion con la nave para acoplarse.
const ALCANCE_ACOPLE = 250;

/** La mochila de un piloto, puesta en forma la primera vez que se toca. */
function invDe(ship) {
    if (!ship._invNormal) {
        ship.inventario = Inventario.normaliza(ship.inventario);
        Inventario.daKit(ship.inventario);
        ship._invNormal = true;
    }
    return ship.inventario;
}

function enviaInventario(socket, ship) {
    if (!socket) return;
    socket.send(JSON.stringify({ type: 's_inventario', inv: invDe(ship), catalogo: Objetos.CATALOGO }));
}

/** Para en seco, como al bajarse a caminar en pleno vuelo (c_disembark). */
function aparca(ship) {
    ship.isWarping = false;
    ship.isNavigating = false;
    ship.formacionId = null;
    ship.followTargetId = null;
    ship.landingMode = false;
    ship.climbMode = false;
    ship.speed = 0; ship.targetSpeed = 0;
    ship.vx = 0; ship.vy = 0; ship.vz = 0;
    ship.inYaw = 0; ship.inPitch = 0; ship.inRoll = 0;
    ship.inThrottle = 0; ship.inLift = 0;
    ship.isParked = true;
}

/** Quien esta dentro de una estacion, como lo ven los demas de dentro. */
function jugadoresEnEstacion(inst) {
    const out = [];
    for (const id of inst.dentro) {
        const p = ships.get(id);
        if (!p) continue;
        out.push({
            id: p.id, name: p.name,
            x: Number((p.footX || 0).toFixed(2)),
            y: Number((p.footY || 0).toFixed(2)),
            z: Number((p.footZ || 0).toFixed(2)),
            hx: Number((p.footHeadingX || 0).toFixed(3)),
            hz: Number((p.footHeadingZ != null ? p.footHeadingZ : 1).toFixed(3)),
            atuendo: p.footAtuendo || '',
            look: p.footLook || '',
            // El arma que lleva en la mano, por su modelo del personaje.
            arma: (Armas.ARMAS[invDe(p).equipado.arma] || {}).modelo || '',
            salud: Math.round(p.saludPie != null ? p.saludPie : Ajustes.valor('pie_salud')),
        });
    }
    return out;
}

function enviaAEstacion(inst, datos) {
    const txt = JSON.stringify(datos);
    for (const id of inst.dentro) {
        const p = ships.get(id);
        const so = p ? socketDe(p) : null;
        if (so) so.send(txt);
    }
}

function entraEnEstacion(socket, ship, evId) {
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_estacion_denegada', razon }));
    const ev = ctx.eventos.find((e) => e.id === evId && e.tipo === 'derelicto');
    const ent = ships.get(evId + '_est');
    if (!ev || !ent) return niega('Esa estación ya no está.');
    if (ship.enEstacion) return niega('Ya estás dentro de una estación.');
    if (ship.systemId !== ent.systemId) return niega('Esa estación está en otro sistema.');
    const dx = ship.x - ent.x, dy = ship.y - ent.y, dz = ship.z - ent.z;
    if (dx * dx + dy * dy + dz * dz > Ajustes.valor('estacion_acople') * Ajustes.valor('estacion_acople')) {
        return niega('Acércate más a la estación para acoplarte.');
    }
    if ((ship.speed || 0) > 2.0 && !ship.isParked) return niega('Detén la nave para acoplarte.');
    metePiloto(socket, ship, ev);
}

/**
 * Mete al piloto en la instancia de `ev`: un derelicto o el interior de una
 * base del desierto (ev.tipo 'base', ver juego/bases.js). Lo de dentro es lo
 * mismo para los dos.
 */
function metePiloto(socket, ship, ev) {
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_estacion_denegada', razon }));
    const inst = Estaciones.abre(ev);
    if (!Estaciones.entra(inst, ship.id)) return niega(ev.tipo === 'base' ? 'Dentro ya hay demasiada gente.' : 'La estación está llena.');

    // A una base se entra a pie: la nave se queda posada donde esta.
    if (!ship.isLanded && ev.tipo !== 'base') aparca(ship);
    const e = Estaciones.puntoEntrada(inst);
    ship.enEstacion = ev.id;
    ship.isOnFoot = true;
    ship.footX = e.px; ship.footY = 0; ship.footZ = e.pz;
    ship.footHeadingX = 0; ship.footHeadingY = 0; ship.footHeadingZ = 1;
    ship.footUpX = 0; ship.footUpY = 1; ship.footUpZ = 0;
    ship.footEscala = 1;
    console.log(`[ESTACION] ${ship.name} entra en ${ev.id} (nivel ${ev.nivel}, ${inst.dentro.size} dentro)`);
    socket.send(JSON.stringify({
        type: 's_estacion',
        evId: ev.id,
        base: ev.tipo === 'base' ? ev.baseId : undefined,
        desc: inst.desc,
        abiertas: Array.from(inst.abiertas),
        jugadores: jugadoresEnEstacion(inst),
        bolsas: inst.bolsas,
        enemigos: EstacionIA.paraCliente(inst),
        puertasAbiertas: Array.from(inst.puertasAbiertas),
        peligrosFuera: EstacionPeligros.fuera(inst),
        peligros: EstacionPeligros.paraCliente(inst, Date.now()),
        salud: Ajustes.valor('pie_salud'),
    }));
    ship.saludPie = Ajustes.valor('pie_salud');
    ship.muertoPie = false;
    ship.curaHasta = 0;
    enviaInventario(socket, ship);
    enviaEstadoMano(socket, ship);
}

/**
 * Saca al piloto de su estacion. `comprueba`: si es el piloto quien lo
 * pide, solo desde la compuerta; si es el mundo (se desconecto, le
 * volaron la nave), sale sin mas.
 */
function saleDeEstacion(ship, motivo, comprueba) {
    if (!ship.enEstacion) return;
    const inst = Estaciones.de(ship.enEstacion);
    const so = socketDe(ship);
    if (comprueba && inst && !Estaciones.enSalida(inst, ship.footX || 0, ship.footZ || 0)) {
        if (so) so.send(JSON.stringify({ type: 's_estacion_denegada', razon: 'Para volver a la nave: la compuerta de la esclusa o la cápsula de evacuación del puente.' }));
        return;
    }
    if (inst) Estaciones.sale(inst, ship.id);
    console.log(`[ESTACION] ${ship.name} sale de ${ship.enEstacion} (${motivo})`);
    ship.enEstacion = null;
    // Del interior de una base se sale a pie, junto a su compuerta (salvo
    // al caer, que es a la cabina como en una estacion).
    if (inst && inst.ev.tipo === 'base' && motivo !== 'muerte' && motivo !== 'desconexion') {
        const fuera = ctx.ponFueraDeBase(ship, inst.ev);
        if (fuera) {
            if (so) so.send(JSON.stringify({ type: 's_estacion_fuera', motivo, base: inst.ev.baseId, aPie: true, pos: fuera }));
            return;
        }
    }
    ship.isOnFoot = false;
    // Como al volver a subir (c_board): la nave arranca desde donde se
    // aparco, junto a la estacion.
    if (!ship.isLanded) ship.isParked = false;
    if (so) so.send(JSON.stringify({ type: 's_estacion_fuera', motivo, base: inst && inst.ev.tipo === 'base' ? inst.ev.baseId : undefined }));
}

function abreCajaEstacion(socket, ship, cajaId) {
    const inst = Estaciones.de(ship.enEstacion);
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_estacion_caja_denegada', cajaId, razon }));
    if (!inst) return niega('No estás en una estación.');
    const r = Estaciones.abreCaja(inst, cajaId, ship.footX || 0, ship.footZ || 0);
    if (!r.ok) return niega(r.razon);
    // Las tarjetas de acceso, directas a la mochila si caben (siempre se
    // quieren). El resto se queda en la caja, que se abre al lado de la
    // mochila como la bolsa de un caido: se coge lo que sirva, aunque la
    // mochila vaya llena (antes, o cabia todo o no se abria).
    const inv = invDe(ship);
    const resto = [];
    for (const b of r.botin) {
        const sobra = Objetos.CATALOGO[b.id] && Objetos.CATALOGO[b.id].tipo === 'llave' ? Inventario.mete(inv, b.id, b.n) : b.n;
        if (sobra > 0) resto.push({ id: b.id, n: sobra });
    }
    let bolsaId = '';
    if (resto.length > 0) {
        // Entre la caja y quien la abre, para que se vea y se alcance.
        const dx = (ship.footX || 0) - r.caja.px;
        const dz = (ship.footZ || 0) - r.caja.pz;
        const d = Math.hypot(dx, dz) || 1;
        const bolsa = {
            id: 'c' + (siguienteBolsa++) + '_' + Date.now().toString(36),
            px: Number((r.caja.px + dx / d * 0.6).toFixed(2)), pz: Number((r.caja.pz + dz / d * 0.6).toFixed(2)),
            dueno: 'Caja', cosas: resto,
        };
        bolsaId = bolsa.id;
        inst.bolsas.push(bolsa);
        inst.ev.bolsas = inst.bolsas;
        enviaAEstacion(inst, { type: 's_estacion_bolsas', bolsas: inst.bolsas });
    }
    enviaAEstacion(inst, { type: 's_estacion_caja', cajaId, por: ship.name, porId: ship.id, botin: r.botin, bolsaId });
    enviaInventario(socket, ship);
    guardaFichaDe(ship);
}

function equipaDesdeInventario(ship, i) {
    const inv = invDe(ship);
    const h = inv.huecos[i];
    if (!h || Objetos.CATALOGO[h.id].tipo !== 'arma') return;
    const antes = inv.equipado.arma;
    inv.equipado.arma = h.id;
    inv.huecos[i] = antes ? { id: antes, n: 1 } : null;
    // Lo que quedaba en el cargador vuelve a la mochila: ni se pierde ni se
    // duplica al ir cambiando de arma.
    if (inv.equipado.cargador > 0) Inventario.mete(inv, 'celula_energia', inv.equipado.cargador);
    inv.equipado.cargador = 0;
    const so = socketDe(ship);
    if (so && (ship.enEstacion || ship.enBase || ship.enCueva)) enviaEstadoMano(so, ship);
}

/** Vender botin: solo posado en una ciudad, que es donde hay mercado. */
function vendeDeInventario(socket, ship, i, n) {
    const inv = invDe(ship);
    const h = inv.huecos[i];
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_inv_venta', ok: false, razon }));
    if (!h) return niega('Ese hueco está vacío.');
    if (!landedCityOf(ship)) return niega('Solo se vende posado en una ciudad.');
    const valor = Inventario.vendeValor(inv, i, n);
    if (!(valor > 0)) return niega('Eso no tiene comprador.');
    const sacado = Inventario.saca(inv, i, n);
    ship.credits = (ship.credits || 0) + valor;
    socket.send(JSON.stringify({ type: 's_inv_venta', ok: true, id: sacado.id, n: sacado.n, valor }));
    enviaInventario(socket, ship);
    guardaFichaDe(ship);
}

// ------------------------------------------------------------
//  ARMAS DE MANO, SALUD Y MUERTE A PIE (dentro de una estacion)
//
//  La salud a pie es de la visita: se llena al entrar y no se guarda. El
//  cargador si (inventario.equipado.cargador), porque son celulas de la
//  mochila. Fuego amigo: apagado en cooperativo; NAVES_TEST_PVP=1 lo
//  enciende para los bancos.
// ------------------------------------------------------------
const SALUD_PIE = 100;
const CURA_BOTIQUIN = 40;
const CURA_SEGUNDOS = 3;
// Margen sobre la cadencia: los disparos llegan con el temblor de la red, y
// negar uno legitimo se nota mas que dejar pasar uno un pelo adelantado.
const MARGEN_CADENCIA = 0.85;
const PVP_ESTACION = process.env.NAVES_TEST_PVP === '1';
let siguienteBolsa = 1;

function enviaEstadoMano(socket, ship) {
    if (!socket) return;
    const inv = invDe(ship);
    const def = Armas.ARMAS[inv.equipado.arma];
    socket.send(JSON.stringify({
        type: 's_mano_estado',
        arma: inv.equipado.arma || '',
        cargador: inv.equipado.cargador,
        capacidad: def ? def.cargador : 0,
        reserva: Inventario.cuenta(inv, 'celula_energia'),
        recargando: Math.max(0, ((ship.manoRecargaHasta || 0) - Date.now()) / 1000),
        ficha: def || null,
        // La sal de la dispersion (Armas.tiroPiloto) y el ultimo tiro que conto.
        sal: ship.manoSal >>> 0 || (ship.manoSal = (Math.floor(Math.random() * 4294967295) >>> 0) || 1),
        n: ship.manoN || 0,
    }));
}

function enviaSaludPie(ship, de) {
    const so = socketDe(ship);
    if (so) so.send(JSON.stringify({ type: 's_pie_salud', salud: Math.round(ship.saludPie), de }));
}

function manoDispara(socket, ship, data) {
    // Fuera de una estacion solo se dispara junto a una base (juego/bases.js).
    if (!ship.enEstacion) return ctx.disparaEnBase(socket, ship, data);
    const inst = Estaciones.de(ship.enEstacion);
    if (!inst || ship.muertoPie) return;
    const inv = invDe(ship);
    const id = inv.equipado.arma;
    const def = Armas.ARMAS[id];
    if (!def) return;
    const ahora = Date.now();
    if (ahora < (ship.manoRecargaHasta || 0)) return;
    if (ahora - (ship.manoUltimo || 0) < def.cadencia * 1000 * MARGEN_CADENCIA) return;
    if (inv.equipado.cargador <= 0) return enviaEstadoMano(socket, ship);
    inv.equipado.cargador -= 1;
    ship.manoUltimo = ahora;

    // Sale de los ojos que conoce el servidor; el origen del cliente solo se
    // acepta si esta a un paso de ellos (la pose llega a 10 Hz).
    const ojos = { x: ship.footX || 0, y: (ship.footY || 0) + Armas.OJOS, z: ship.footZ || 0 };
    let o = { x: numFinito(data.ox, ojos.x), y: numFinito(data.oy, ojos.y), z: numFinito(data.oz, ojos.z) };
    if (Math.hypot(o.x - ojos.x, o.y - ojos.y, o.z - ojos.z) > 1.2) o = ojos;
    // La dispersion con la semilla del tiro (la misma que pinta el cliente).
    const d = Armas.tiroPiloto(ship, def, data, ahora);
    if (!d) return;

    // Los enemigos siempre son blanco, donde estaban cuando el piloto apreto
    // el gatillo (lo que lleva de retraso, `lag`); los compañeros, solo con
    // fuego amigo.
    const personas = EstacionIA.comoBlancos(inst, ahora - Armas.rebobina(data.lag));
    EstacionIA.ruido(inst, ship.footX || 0, ship.footZ || 0, ahora);
    if (PVP_ESTACION) {
        for (const otroId of inst.dentro) {
            const q = ships.get(otroId);
            if (!q || q.id === ship.id || q.muertoPie) continue;
            personas.push({ id: q.id, x: q.footX || 0, y: q.footY || 0, z: q.footZ || 0, agacha: !!q.footAgacha });
        }
    }
    let imp = Armas.impacto(o, d, def.alcance, Estaciones.solidos(inst), personas);
    // A los que les pasa cerca, bajo fuego.
    EstacionIA.cercano(inst, o, d, imp.t, ahora);
    // Una mina o una torreta delante de lo que fuera a dar.
    const peligro = EstacionPeligros.blanco(inst, o, d, imp.t);
    if (peligro) imp = { t: peligro.t, que: 'peligro', id: peligro.id };
    const r3 = (v) => Number(v.toFixed(3));
    enviaAEstacion(inst, {
        type: 's_mano_disparo', por: ship.id, arma: id, que: imp.que, id: imp.id, cabeza: !!imp.cabeza,
        zona: imp.zona || '', n: Math.floor(numFinito(data.n, 0)),
        o: { x: r3(o.x), y: r3(o.y), z: r3(o.z) },
        fin: { x: r3(o.x + d.x * imp.t), y: r3(o.y + d.y * imp.t), z: r3(o.z + d.z * imp.t) },
    });
    // A la cabeza, doble; a las piernas, menos.
    const dano = def.dano * Armas.multZona(imp.zona, Ajustes.valor('pie_mult_cabeza'));
    if (imp.que === 'peligro') {
        const g = EstacionPeligros.golpea(inst, imp.id, def.dano, ahora);
        if (g.rota) {
            enviaAEstacion(inst, { type: 's_estacion_peligro', id: imp.id, que: 'rota', por: ship.name });
            console.log(`[ESTACION] ${ship.name} destruye la torreta ${imp.id} en ${inst.ev.id}`);
        }
    } else if (imp.que === 'persona' && imp.id.startsWith('e:')) {
        const r = EstacionIA.dana(inst, imp.id.slice(2), dano, { x: ship.footX || 0, z: ship.footZ || 0 }, ahora, Math.random);
        if (r.muerto) enemigoCae(inst, r, ship);
    } else if (imp.que === 'persona') {
        const blanco = ships.get(imp.id);
        if (blanco) danaPie(blanco, dano, ship.name);
    }
    enviaEstadoMano(socket, ship);
}

/** Un enemigo cae: su botin al suelo, como la mochila de un piloto. */
function enemigoCae(inst, r, quien) {
    inst.bolsas.push(r.bolsa);
    inst.ev.bolsas = inst.bolsas;
    // El interior de una base: puede que con este quede limpia.
    if (inst.ev.tipo === 'base') ctx.compruebaLimpiaBase(inst.ev.baseId);
    enviaAEstacion(inst, { type: 's_enemigo_cae', id: r.enemigo.id, por: quien ? quien.name : '' });
    enviaAEstacion(inst, { type: 's_estacion_bolsas', bolsas: inst.bolsas });
    console.log(`[ESTACION] ${quien ? quien.name : 'alguien'} tumba a ${r.enemigo.nombre} (${r.enemigo.id}) en ${inst.ev.id}`);
}

/**
 * Los enemigos de una estacion ocupada, un tic: mueve, ve y dispara
 * (estacion_ia.js), y aqui se reparte lo que pase igual que un disparo de
 * piloto.
 */
function tickEnemigos(inst, jugadores, dt, ahora) {
    // Para los bancos que prueban otra cosa (entrar, cajas, disparar entre
    // pilotos): los enemigos se quedan quietos donde el plano los puso.
    if (process.env.NAVES_TEST_SIN_ENEMIGOS === '1') return;
    if (jugadores.length === 0) return;
    const { disparos, gritos } = EstacionIA.tick(inst, jugadores, dt, ahora, Math.random);
    repartePlomo(inst, disparos, (d) => {
        const quien = EstacionIA.prepara(inst).get(d.por.slice(2));
        return quien ? quien.nombre : 'Un enemigo';
    });
    // Lo que gritan ("¡Contacto!", "¡Recargando!"...): el cliente lo pinta sobre su cabeza.
    if (gritos && gritos.length > 0) enviaAEstacion(inst, { type: 's_npc_grito', gritos });
}

/** Los pilotos vivos de dentro, como los ven la IA y los peligros. */
function jugadoresDentro(inst) {
    const jugadores = [];
    for (const id of inst.dentro) {
        const p = ships.get(id);
        if (!p || p.muertoPie) continue;
        const x = p.footX || 0;
        const z = p.footZ || 0;
        const moviendose = p._pieAntes ? Math.hypot(x - p._pieAntes.x, z - p._pieAntes.z) > 0.15 : false;
        p._pieAntes = { x, z };
        jugadores.push({ id: p.id, x, y: p.footY || 0, z, moviendose, agacha: !!p.footAgacha });
    }
    return jugadores;
}

/** Disparos de la estacion (enemigos, torretas): a todos, y el daño. */
function repartePlomo(inst, disparos, nombreDe) {
    const r3 = (v) => Number(v.toFixed(3));
    for (const d of disparos) {
        enviaAEstacion(inst, {
            type: 's_mano_disparo', por: d.por, arma: d.arma, que: d.que, id: d.id, cabeza: !!d.cabeza,
            o: { x: r3(d.o.x), y: r3(d.o.y), z: r3(d.o.z) },
            fin: { x: r3(d.fin.x), y: r3(d.fin.y), z: r3(d.fin.z) },
        });
        if (d.que === 'persona') {
            const blanco = ships.get(d.id);
            if (blanco) danaPie(blanco, d.dano, nombreDe(d));
        }
    }
}

/**
 * Los peligros de una estacion ocupada, un tic (estacion_peligros.js). Aqui
 * se cobra el daño, se gasta el parche del traje al entrar en una sala sin
 * presion y se avisa de las minas que revientan.
 */
function tickPeligros(inst, jugadores, dt, ahora) {
    if (jugadores.length === 0) return {};
    const r = EstacionPeligros.tick(inst, jugadores, dt, ahora, Math.random);
    repartePlomo(inst, r.disparos, () => 'Una torreta');
    for (const m of r.revientan) {
        enviaAEstacion(inst, { type: 's_estacion_peligro', id: m.id, que: 'revienta', x: m.x, z: m.z });
    }
    for (const id of r.enVacio) {
        const p = ships.get(id);
        if (!p || (p.selladoHasta || 0) > ahora) continue;
        const inv = invDe(p);
        if (Inventario.gasta(inv, 'parche_traje', 1) > 0) {
            p.selladoHasta = ahora + (Ajustes.valor('est_sello_s') * 1000);
            const so = socketDe(p);
            if (so) {
                so.send(JSON.stringify({ type: 's_estacion_aviso',
                    texto: '🩹 Sin presión: parche de traje puesto (' + (Ajustes.valor('est_sello_s') * 1000) / 1000 + ' s)' }));
                enviaInventario(so, p);
            }
            continue;
        }
        p._dosisVacio = (p._dosisVacio || 0) + Ajustes.valor('est_vacio_dps') * dt;
        if (p._dosisVacio >= 2) {
            const n = Math.floor(p._dosisVacio);
            p._dosisVacio -= n;
            r.danos.push({ id, dano: n, de: 'El vacío', tipo: 'vacio' });
        }
    }
    for (const d of r.danos) {
        const p = ships.get(d.id);
        if (p) danaPie(p, d.dano, d.de);
    }
    // Para el aviso del HUD: en que peligro esta cada uno y cuanto le queda
    // de traje sellado.
    const zonas = {};
    for (const j of jugadores) {
        const p = ships.get(j.id);
        const sello = p ? Math.max(0, Math.ceil(((p.selladoHasta || 0) - ahora) / 1000)) : 0;
        if (r.zonas[j.id] || sello > 0) zonas[j.id] = { zona: r.zonas[j.id] || '', sello };
    }
    return zonas;
}

/** Abrir una puerta con tarjeta: una de su nivel o mas, y se gasta. */
function abrePuertaEstacion(socket, ship, id) {
    const inst = Estaciones.de(ship.enEstacion);
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_estacion_denegada', razon }));
    if (!inst || ship.muertoPie) return niega('No estás en una estación.');
    const p = (inst.desc.cerraduras || []).find((q) => q.id === id);
    if (!p) return niega('Esa puerta no tiene cerradura.');
    const inv = invDe(ship);
    const nivel = Number(String(p.llave).slice(-1)) || 1;
    let llave = null;
    for (let n = nivel; n <= 3 && !llave; n++) {
        if (Inventario.cuenta(inv, 'llave_nivel_' + n) > 0) llave = 'llave_nivel_' + n;
    }
    if (!llave) return niega('Cerrada. Necesitas una tarjeta de acceso de nivel ' + nivel + '.');
    const r = Estaciones.abrePuerta(inst, id, ship.footX || 0, ship.footZ || 0);
    if (!r.ok) return niega(r.razon);
    Inventario.gasta(inv, llave, 1);
    enviaAEstacion(inst, { type: 's_estacion_puerta', id, por: ship.name });
    enviaInventario(socket, ship);
    guardaFichaDe(ship);
    console.log(`[ESTACION] ${ship.name} abre la puerta ${id} de ${inst.ev.id}`);
}

function manoRecarga(socket, ship) {
    if ((!ship.enEstacion && !ship.enBase && !ship.enCueva) || ship.muertoPie) return;
    const inv = invDe(ship);
    const def = Armas.ARMAS[inv.equipado.arma];
    if (!def || Date.now() < (ship.manoRecargaHasta || 0)) return;
    const falta = def.cargador - inv.equipado.cargador;
    if (falta <= 0) return;
    const saca = Inventario.gasta(inv, 'celula_energia', falta);
    if (saca <= 0) {
        socket.send(JSON.stringify({ type: 's_estacion_denegada', razon: 'No te quedan células de energía.' }));
        return;
    }
    inv.equipado.cargador += saca;
    ship.manoRecargaHasta = Date.now() + def.recarga * 1000;
    enviaEstadoMano(socket, ship);
}

function danaPie(ship, dano, de) {
    if (!ship.enEstacion) return ctx.danaPieFuera(ship, dano, de);
    if (ship.muertoPie) return;
    ship.saludPie = Math.max(0, (ship.saludPie != null ? ship.saludPie : Ajustes.valor('pie_salud')) - dano);
    ship.curaHasta = 0;
    enviaSaludPie(ship, de);
    if (ship.saludPie <= 0) muerePie(ship, de);
}

/** Las celulas que se quedan al caer: un cargador del arma de la mano. */
function celulasAlCaer(inv) {
    const def = Armas.ARMAS[inv.equipado.arma];
    return def ? def.cargador : 0;
}

/**
 * Caer dentro: todo lo que llevaba en la mochila -menos el arma de la mano,
 * su cargador y un cargador de celulas de repuesto- se queda en el suelo en
 * una bolsa que puede recoger cualquiera, el mismo al volver a entrar o un
 * compañero. Y a la cabina.
 */
function muerePie(ship, de) {
    const inst = Estaciones.de(ship.enEstacion);
    ship.muertoPie = true;
    const inv = invDe(ship);
    const cosas = inst ? Inventario.vaciaAlCaer(inv, celulasAlCaer(inv)) : [];
    if (inst && cosas.length > 0) {
        const bolsa = {
            id: 'b' + (siguienteBolsa++) + '_' + Date.now().toString(36),
            px: Number((ship.footX || 0).toFixed(2)), pz: Number((ship.footZ || 0).toFixed(2)),
            dueno: ship.name, cosas,
        };
        inst.bolsas.push(bolsa);
        inst.ev.bolsas = inst.bolsas;
        enviaAEstacion(inst, { type: 's_estacion_bolsas', bolsas: inst.bolsas });
    }
    const so = socketDe(ship);
    if (so) so.send(JSON.stringify({ type: 's_pie_muerto', por: de || '' }));
    console.log(`[ESTACION] ${ship.name} cae dentro de ${ship.enEstacion}` + (de ? ' (por ' + de + ')' : ''));
    guardaFichaDe(ship);
    saleDeEstacion(ship, 'muerte', false);
    if (so) enviaInventario(so, ship);
}

// ------------------------------------------------------------
//  Bolsas del suelo (la de un enemigo o un piloto caido): se abren con [E]
//  y se pasa lo que se quiera, en los dos sentidos. Dentro de una estacion
//  o en el exterior de una base (bases.js: bolsaBase), lo mismo.
// ------------------------------------------------------------

// Pilas distintas que caben en una bolsa al dejar cosas en ella.
const BOLSA_MAX_PILAS = 40;

/** La bolsa `bolsaId` si se esta a su alcance: {bolsa, cambia()} o {razon}. */
function localizaBolsa(ship, bolsaId) {
    if (!ship.enEstacion && ship.enCueva) return ctx.bolsaCueva(ship, bolsaId);
    if (!ship.enEstacion) return ctx.bolsaBase(ship, bolsaId);
    let inst = Estaciones.de(ship.enEstacion);
    if (!inst || ship.muertoPie) return { razon: 'No estás en una estación.' };
    const bolsa = inst.bolsas.find((b) => b.id === bolsaId);
    if (!bolsa) return { razon: 'Esa bolsa ya no está.' };
    if (Math.hypot((ship.footX || 0) - bolsa.px, (ship.footZ || 0) - bolsa.pz) > Estaciones.ALCANCE_CAJA) return { razon: 'Demasiado lejos.' };
    return {
        bolsa,
        cambia: () => {
            if (bolsa.cosas.length === 0) inst.bolsas = inst.bolsas.filter((b) => b.id !== bolsaId);
            inst.ev.bolsas = inst.bolsas;
            enviaAEstacion(inst, { type: 's_estacion_bolsas', bolsas: inst.bolsas });
        },
    };
}

function enviaBolsa(socket, bolsaId, loc, razon) {
    socket.send(JSON.stringify({ type: 's_bolsa', bolsaId, ok: !loc.razon && !razon, razon: loc.razon || razon || '',
        dueno: loc.bolsa ? loc.bolsa.dueno || '' : '', cosas: loc.bolsa ? loc.bolsa.cosas : [] }));
}

/** Tras pasar algo: a todos las bolsas, al piloto su mochila y la bolsa. */
function trasPasar(socket, ship, bolsaId, loc, razon) {
    loc.cambia();
    enviaInventario(socket, ship);
    enviaEstadoMano(socket, ship);
    guardaFichaDe(ship);
    enviaBolsa(socket, bolsaId, loc, razon);
}

/** c_bolsa_mira: lo que lleva dentro, sin tocarla. */
function miraBolsa(socket, ship, bolsaId) {
    enviaBolsa(socket, bolsaId, localizaBolsa(ship, bolsaId));
}

/** c_estacion_bolsa: cogerlo todo. Lo que no cabe se queda en la bolsa. */
function recogeBolsa(socket, ship, bolsaId) {
    const loc = localizaBolsa(ship, bolsaId);
    if (loc.razon) return enviaBolsa(socket, bolsaId, loc);
    const inv = invDe(ship);
    const antes = loc.bolsa.cosas.reduce((a, c) => a + c.n, 0);
    const quedan = [];
    for (const c of loc.bolsa.cosas) {
        const sobra = Inventario.mete(inv, c.id, c.n);
        if (sobra > 0) quedan.push({ id: c.id, n: sobra });
    }
    loc.bolsa.cosas = quedan;
    const cogido = antes - quedan.reduce((a, c) => a + c.n, 0);
    trasPasar(socket, ship, bolsaId, loc,
        cogido === 0 ? 'No te cabe nada: haz sitio en tu mochila.' : quedan.length > 0 ? 'No te ha cabido todo.' : '');
}

/** c_bolsa_toma: una pila de la bolsa (o `n` de ella) a la mochila. */
function tomaDeBolsa(socket, ship, bolsaId, idx, n) {
    const loc = localizaBolsa(ship, bolsaId);
    if (loc.razon) return enviaBolsa(socket, bolsaId, loc);
    const c = loc.bolsa.cosas[idx];
    if (!c) return enviaBolsa(socket, bolsaId, loc, 'Eso ya no está en la bolsa.');
    const pide = Math.max(1, Math.min(c.n, Math.floor(Number(n)) || c.n));
    const sobra = Inventario.mete(invDe(ship), c.id, pide);
    if (sobra === pide) return enviaBolsa(socket, bolsaId, loc, 'No te cabe: haz sitio en tu mochila.');
    c.n -= pide - sobra;
    if (c.n <= 0) loc.bolsa.cosas.splice(idx, 1);
    trasPasar(socket, ship, bolsaId, loc, sobra > 0 ? 'Solo te ha cabido una parte.' : '');
}

/** c_bolsa_deja: un hueco de la mochila a la bolsa (lo que no sirve). */
function dejaEnBolsa(socket, ship, bolsaId, hueco) {
    const loc = localizaBolsa(ship, bolsaId);
    if (loc.razon) return enviaBolsa(socket, bolsaId, loc);
    const inv = invDe(ship);
    if (!(hueco >= 0 && hueco < inv.huecos.length) || !inv.huecos[hueco]) return enviaBolsa(socket, bolsaId, loc);
    const igual = loc.bolsa.cosas.find((c) => c.id === inv.huecos[hueco].id);
    if (!igual && loc.bolsa.cosas.length >= BOLSA_MAX_PILAS) return enviaBolsa(socket, bolsaId, loc, 'La bolsa está llena.');
    const sacado = Inventario.saca(inv, hueco);
    if (igual) igual.n += sacado.n;
    else loc.bolsa.cosas.push(sacado);
    trasPasar(socket, ship, bolsaId, loc);
}

function usaDeInventario(socket, ship, i) {
    const inv = invDe(ship);
    const h = inv.huecos[i];
    const niega = (razon) => socket.send(JSON.stringify({ type: 's_estacion_denegada', razon }));
    if (!h) return;
    if (h.id === 'botiquin') {
        if (!ship.enEstacion && !ship.enBase && !ship.enCueva) return niega('Fuera no te hace falta.');
        if ((ship.saludPie || 0) >= Ajustes.valor('pie_salud')) return niega('Ya estás entero.');
        Inventario.saca(inv, i, 1);
        ship.curaHasta = Date.now() + Ajustes.valor('pie_botiquin_s') * 1000;
        // Los muebles de enfermeria fabricados de la nave curan mas (deco_mejoras.js).
        ship.curaFactor = 1 + require('../deco_mejoras').bono(ship, 'enfermeria');
        enviaInventario(socket, ship);
    } else if (h.id === 'celula_combustible') {
        // Al deposito de la nave (combustible.js). Desde donde sea: la nave
        // esta conectada al traje, y es lo que te saca de un sistema sin agua.
        if (ship.enEstacion) return niega('Hazlo desde tu nave.');
        if (Combustible.usaCelula(ship) <= 0) {
            Combustible.asegura(ship);
            return niega('El depósito ya está lleno.');
        }
        // La celula ya se ha vaciado: sale de la mochila aunque solo entrara
        // una parte.
        Inventario.saca(inv, i, 1);
        enviaInventario(socket, ship);
        guardaFichaDe(ship);
    } else if (Objetos.CATALOGO[h.id].tipo === 'plano') {
        // Un plano del taller (taller.js): se aprende y desaparece.
        const r = require('../taller').aprende(ship, Objetos.CATALOGO[h.id].plano);
        if (!r.ok) return niega(r.motivo === 'ya_lo_sabes' ? 'Ese plano ya lo sabes. Puedes venderlo.' : 'Ese plano no sirve.');
        Inventario.saca(inv, i, 1);
        enviaInventario(socket, ship);
        guardaFichaDe(ship);
        socket.send(JSON.stringify({ type: 's_taller_aviso', aprendido: r.nombre }));
        require('../novato').hito(ship, 'primer_plano');
    } else if (Objetos.CATALOGO[h.id].tipo === 'arma') {
        equipaDesdeInventario(ship, i);
        enviaInventario(socket, ship);
    }
}

/** Diez veces por segundo, a cada uno de dentro: donde estan los demas. */
function difundeEstaciones() {
    const ahora = Date.now();
    for (const inst of Estaciones._instancias.values()) {
        if (inst.dentro.size === 0) continue;
        for (const id of inst.dentro) {
            const p = ships.get(id);
            if (!p || !(p.curaHasta > ahora) || p.muertoPie) continue;
            const antes = Math.round(p.saludPie);
            p.saludPie = Math.min(Ajustes.valor('pie_salud'), p.saludPie + Ajustes.valor('pie_botiquin') * (p.curaFactor || 1) / (Ajustes.valor('pie_botiquin_s') * 10));
            if (Math.round(p.saludPie) !== antes) enviaSaludPie(p, '');
        }
        const dt = Math.min(0.25, (ahora - (inst._ultimoTic || ahora)) / 1000) || 0.1;
        inst._ultimoTic = ahora;
        const jugadores = jugadoresDentro(inst);
        // Las puertas, antes de que nadie mire ni dispare a traves de ellas.
        Estaciones.mueveCorrederas(inst, jugadores.concat(EstacionIA.vivos(inst)));
        tickEnemigos(inst, jugadores, dt, ahora);
        const zonas = tickPeligros(inst, jugadores, dt, ahora);
        if (inst.dentro.size === 0) continue;
        enviaAEstacion(inst, { type: 's_estacion_estado', evId: inst.ev.id, jugadores: jugadoresEnEstacion(inst),
            enemigos: EstacionIA.paraCliente(inst), peligros: EstacionPeligros.paraCliente(inst, ahora), zonas });
    }
}

function arranca() {
    setInterval(difundeEstaciones, 100);
}

module.exports = {
    conecta, arranca, invDe, enviaInventario, aparca, jugadoresEnEstacion, enviaAEstacion,
    entraEnEstacion, metePiloto, saleDeEstacion, abreCajaEstacion, equipaDesdeInventario, vendeDeInventario,
    enviaEstadoMano, enviaSaludPie, manoDispara, enemigoCae, tickEnemigos, jugadoresDentro,
    repartePlomo, tickPeligros, abrePuertaEstacion, manoRecarga, danaPie, muerePie, celulasAlCaer, recogeBolsa,
    miraBolsa, tomaDeBolsa, dejaEnBolsa,
    usaDeInventario, difundeEstaciones,
    get ALCANCE_ACOPLE() { return Ajustes.valor('estacion_acople'); },
    get SALUD_PIE() { return Ajustes.valor('pie_salud'); },
    get CURA_BOTIQUIN() { return Ajustes.valor('pie_botiquin'); },
    get CURA_SEGUNDOS() { return Ajustes.valor('pie_botiquin_s'); },
    get MARGEN_CADENCIA() { return MARGEN_CADENCIA; },
    get PVP_ESTACION() { return PVP_ESTACION; },
    get siguienteBolsa() { return siguienteBolsa; },
};
