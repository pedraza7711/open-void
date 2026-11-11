/**
 * CONTRATOS DE TRANSPORTE y carga especial (frio y fugas).
 *
 * Trozo de server.js (ver "Trozos" en su cabecera). Lo que usa del servidor y de los
 * otros trozos le llega en conecta(ctx), antes de nada; lo que el servidor ejecutaba
 * al cargar esta en arranca(), que se llama en el mismo punto que antes.
 */

let ctx;
let Bodegas, Cajas, Contratos, Empresas, IANave, Puestos, Reputacion, SOLAR_SYSTEMS, difundeCaja,
    distPie, findPlanetWithin, getGroundRadius, guardaFichaDe, mataJugador, planetaPorId,
    puestoPorId, recalculaKgCajas, ships, sistemaDeCaja, socketDe, wss;

function conecta(c) {
    ctx = c;
    ({ Bodegas, Cajas, Contratos, Empresas, IANave, Puestos, Reputacion, SOLAR_SYSTEMS,
    difundeCaja, distPie, findPlanetWithin, getGroundRadius, guardaFichaDe, mataJugador,
    planetaPorId, puestoPorId, recalculaKgCajas, ships, sistemaDeCaja, socketDe, wss } = ctx);
}

// ============================================================
//  CONTRATOS DE TRANSPORTE
// ============================================================

// Lo mas lejos de la terminal del puesto que se puede aceptar un contrato.
const ALCANCE_TERMINAL = 8.0;
let _mundoContratos = null;
const Galaxia = require('../galaxia');
const Ajustes = require('../ajustes');

/** Al cargarse un sistema generado: sus puestos tienen que entrar en el tablon. */
function invalidaMundo() {
    _mundoContratos = null;
}

/** Los puestos de todos los sistemas y como se salta entre sistemas. */
function mundoContratos() {
    if (_mundoContratos) return _mundoContratos;
    const puestos = [];
    const vecinos = {};
    for (const e of ships.values()) {
        if (e.entityType === 'planet' && e.puestos) {
            if (e.seguridad === undefined) e.seguridad = (SOLAR_SYSTEMS[e.systemId] || {}).security ?? 1;
            for (const p of e.puestos) puestos.push({ puesto: p, planeta: e });
        }
        if (e.entityType === 'stargate' && e.targetSystem) {
            (vecinos[e.systemId] = vecinos[e.systemId] || new Set()).add(e.targetSystem);
        }
    }
    // Saltos entre dos sistemas: por puertas si las hay (el nucleo), y si no
    // por el motor de salto -años luz entre su alcance-. Los generados no
    // tienen puertas: sin esto todo destino fuera del nucleo valia 5 saltos,
    // estuviera al lado o en la otra punta.
    const saltos = (a, b) => {
        if (a === b) return 0;
        const vistos = new Set([a]);
        let frontera = [a];
        for (let d = 1; d < 10; d++) {
            const sig = [];
            for (const s of frontera) {
                for (const v of (vecinos[s] || [])) {
                    if (v === b) return d;
                    if (!vistos.has(v)) { vistos.add(v); sig.push(v); }
                }
            }
            frontera = sig;
        }
        const ly = Galaxia.distancia(a, b);
        return Number.isFinite(ly) ? Math.max(1, Math.ceil(ly / Ajustes.valor('salto_alcance'))) : 5;
    };
    _mundoContratos = { puestos, saltos };
    return _mundoContratos;
}

function terminalDe(puesto) {
    const r = puestoPorId(puesto.id);
    const m = Puestos.modelo(puesto);
    const t = m.terminal.pos;
    const q = Puestos.aPlaneta(puesto, t[0], t[1], t[2]);
    return { x: r.planeta.x + q.x, y: r.planeta.y + q.y, z: r.planeta.z + q.z };
}

/** Lo que tiene la nave para carga especial: frio y contencion. */
function equipoCarga(ship) {
    const def = Bodegas.cargaDe(ship);
    const zonas = def ? def.zonas.map((z) => z.tipo) : [];
    return {
        frio: (ship.modFrio || 0) >= 1 || zonas.includes('refrigerado'),
        contencion: (ship.modContencion || 0) >= 1 || zonas.includes('contencion'),
        bodegaFria: (ship.modFrio || 0) >= 1,
        bodegaEstanca: (ship.modContencion || 0) >= 1,
        // Lo que aguanta la bodega de esta nave (sube con "Bodega ampliada"):
        // el cliente lo usa para el fantasma y el indicador de peso.
        pesoMax: Bodegas.pesoMax(ship),
    };
}

const LICENCIAS = {
    peligrosas: { id: 'peligrosas', nombre: 'Transporte de mercancías peligrosas', precio: 5000, repMin: 40 },
    // Fase 5 de pasajeros: hace falta para aceptar encargos de viajeros a otro sistema
    pasaje: { id: 'pasaje', nombre: 'Transporte interestelar de pasajeros', precio: 8000, repMin: 30 },
};

/**
 * ADUANA: las puertas de alta seguridad (>= 0,8, a un lado u otro) escanean
 * la bodega. Mercancia peligrosa sin licencia: marca de criminal 5 minutos
 * (la guardia dispara) y aviso.
 */
function aduana(ship, socket, desde, hacia) {
    const alta = Math.max((desde && desde.security) || 0, (hacia && hacia.security) || 0) >= 0.8;
    if (!alta || !ship.token) return;
    const peligrosas = Cajas.enBodega(ship.token).filter((c) => c.categoria === 'peligrosa');
    if (!peligrosas.length) return;
    const conLicencia = Array.isArray(ship.licencias) && ship.licencias.includes('peligrosas');
    if (conLicencia) {
        socket.send(JSON.stringify({ type: 's_contrato_evento', tipo: 'aduana', ok: true,
            texto: 'Aduana: mercancía peligrosa declarada. Licencia en regla.' }));
        return;
    }
    ship.criminal = true;
    ship.criminalUntil = Date.now() + 5 * 60 * 1000;
    IANave.evento(ship, 'aduana');
    socket.send(JSON.stringify({ type: 's_contrato_evento', tipo: 'aduana', ok: false,
        texto: `Aduana: ${peligrosas.length} cajas de mercancía peligrosa SIN LICENCIA. La guardia te busca.` }));
}

function aceptaContrato(ship, id) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    // Hay que estar a pie junto a la terminal del puesto de origen.
    let origen = null;
    for (const { puesto } of mundoContratos().puestos) {
        if (Contratos.ofertas(puesto.id).some((o) => o.id === id)) { origen = puesto; break; }
    }
    if (!origen) return { ok: false, motivo: 'ya_no_esta' };
    if (!ship.isOnFoot || distPie(ship, terminalDe(origen)) > Ajustes.valor('contrato_alcance_terminal')) return { ok: false, motivo: 'lejos_de_la_terminal' };
    const m = Puestos.modelo(origen);
    const eq = equipoCarga(ship);
    return Contratos.acepta(id, ship, { capacidad: Bodegas.capacidad(ship), nRanuras: m.ranuras.length,
        frio: eq.frio, contencion: eq.contencion });
}

function enviaMisContratos(socket, ship) {
    if (!socket || !ship.token) return;
    socket.send(JSON.stringify({
        type: 's_mis_contratos',
        // Los suyos y los de su escuadron en los que va (con el reparto).
        activos: Contratos.activosDe(ship.token).concat(Contratos.deEscuadronDe(ship.token)).map(Contratos.paraCliente),
        recibos: Contratos.recibosDe(ship.token),
        reputacion: Reputacion.paraCliente(ship),
        creditos: Math.floor(ship.credits || 0),
        equipo: equipoCarga(ship),
        licencias: Object.values(LICENCIAS),
        empresa: Empresas.paraCliente(ship.token),
        empresaCostes: { fundar: Ajustes.valor('empresa_coste'), repFundar: Ajustes.valor('empresa_rep'), piloto: Ajustes.valor('empresa_coste_piloto'),
            sueldoH: Ajustes.valor('empresa_sueldo_h'), maxPilotos: Ajustes.valor('empresa_max_pilotos') },
    }));
}

/** Cierra un contrato (entregado o fallido), paga y avisa. */
function liquidaContrato(ship, id, motivo) {
    if (motivo === 'entregado') IANave.evento(ship, 'entrega');
    else if (motivo === 'fallido') IANave.evento(ship, 'contrato_fallido');
    const r = Contratos.liquida(id, ship, motivo);
    if (!r) return null;
    // Un contrato de escuadron: lo no entregado vuelve a la empresa como
    // siempre, y la paga y la reputacion se reparten (misiones_grupo.js).
    if (r.reparto) {
        for (const k of r.perdidas) {
            if (k.ubicacion.tipo !== 'perdida') {
                Cajas.mueve(k.id, ['muelle', 'suelo', 'bodega', 'mano'], { tipo: 'perdida', motivo: 'recuperada', t: Date.now() },
                    'recogida por la empresa', r.contrato.empresa);
            }
            difundeCaja(Cajas.get(k.id), ship.systemId);
        }
        require('../misiones_grupo').cierraEscuadron(r);
        console.log(`[CONTRATO] escuadron de ${ship.name}: ${id} ${motivo}, total ${r.recibo.total}`);
        return r;
    }
    // Un encargo de otro piloto: lo no entregado vuelve a su muelle y lo no
    // ganado de la garantia, a su cuenta (comercio.js).
    if (r.devolucion) require('../comercio').cierraEncargo(r);
    // Lo no entregado vuelve a la empresa (o ya se perdio).
    else for (const k of r.perdidas) {
        if (k.ubicacion.tipo !== 'perdida') {
            Cajas.mueve(k.id, ['muelle', 'suelo', 'bodega', 'mano'], { tipo: 'perdida', motivo: 'recuperada', t: Date.now() },
                'recogida por la empresa', r.contrato.empresa);
        }
        difundeCaja(Cajas.get(k.id), ship.systemId);
    }
    recalculaKgCajas(ship);
    guardaFichaDe(ship);
    const s = socketDe(ship);
    if (s) {
        s.send(JSON.stringify({ type: 's_contrato_evento', tipo: motivo === 'entregado' ? 'liquidado' : 'fallido', recibo: r.recibo }));
        enviaMisContratos(s, ship);
    }
    console.log(`[CONTRATO] ${ship.name}: ${id} ${motivo}, cobra ${r.recibo.total}`);
    return r;
}

/**
 * La carga de la bodega y de las manos se pierde (nave destruida). Sobre un
 * planeta -a menos de 300 m del suelo- las cajas quedan TIRADAS alrededor de
 * los restos, sin dueño: cualquiera puede recogerlas y, dejandolas en la
 * bahia de su destino original, cobra el 30 % de su valor (rescate). En el
 * espacio se pierden.
 */
function pierdeCargaDe(ship, motivo, soloContrato) {
    if (!ship.token) return;
    // `soloContrato`: el piloto nuevo protegido (novato.js) conserva sus cajas propias.
    const perdidas = Cajas.enBodega(ship.token).concat(Cajas.enMano(ship.token) ? [Cajas.enMano(ship.token)] : [])
        .filter((k) => !soloContrato || k.contratoId);
    const contratos = new Set();
    const planeta = findPlanetWithin(ship, 300);
    let k0 = 0;
    for (const k of perdidas) {
        if (planeta) {
            const dx = ship.x - planeta.x, dy = ship.y - planeta.y, dz = ship.z - planeta.z;
            const d = Math.hypot(dx, dy, dz);
            const semilla = [0, 1, 0];
            let tx = semilla[1] * dz / d - semilla[2] * dy / d, ty = semilla[2] * dx / d - semilla[0] * dz / d,
                tz = semilla[0] * dy / d - semilla[1] * dx / d;
            const tl = Math.hypot(tx, ty, tz) || 1;
            tx /= tl; ty /= tl; tz /= tl;
            const a = (k0++) * 2.4;
            const rad = 3 + k0 * 1.2;
            let nx = dx + Math.cos(a) * rad * tx, ny = dy + Math.cos(a) * rad * ty, nz = dz + Math.cos(a) * rad * tz;
            const nl = Math.hypot(nx, ny, nz);
            nx /= nl; ny /= nl; nz /= nl;
            Cajas.mueve(k.id, ['bodega', 'mano'], {
                tipo: 'suelo', planetId: planeta.id, nx, ny, nz, r: getGroundRadius(planeta, nx, ny, nz), giro: a, puestoId: '',
            }, 'tirada entre los restos', planeta.id);
            Cajas.actualiza(k.id, { token: '', rescate: true, estado: Math.max(0, k.estado - 25) }, null, '');
        } else {
            Cajas.mueve(k.id, ['bodega', 'mano'], { tipo: 'perdida', motivo, t: Date.now() }, 'perdida: ' + motivo, '');
        }
        const r = Contratos.anotaPerdida(k);
        if (r && r.completo) contratos.add(r.contrato.id);
        difundeCaja(Cajas.get(k.id), ship.systemId);
    }
    recalculaKgCajas(ship);
    for (const id of contratos) liquidaContrato(ship, id, 'fallido');
}

// ------------------------------------------------------------ carga especial
// TEMPERATURA de la carga refrigerada: tiende a la del sitio donde esta con
// tau = 20 min. En el muelle y en frio (camara del carguero o modulo), a 4 °C;
// en una bodega sin frio, 15 °C; en el suelo o en brazos, lo que haga en el
// planeta. Fuera de su rango pierde estado (0,5 % por minuto) y deja en el
// historial "cadena de frio interrumpida".
// FUGAS de la carga peligrosa: un golpe fuerte (>= 10 de daño) la abre. Una
// caja con fuga en la bodega quema el casco (2/s) y se consume (1 %/s); a 0,
// explota (-40 de casco) y se pierde. Sacarla de la nave para la sangria.
const TAU_TEMP = 1200;
const AMBIENTE_PLANETA = { terrestrial: 22, volcanic: 45, canyon: 30 };
function ambienteDe(caja, eq) {
    const u = caja.ubicacion;
    if (u.tipo === 'muelle') return 4;
    if (u.tipo === 'bodega') return (u.zona === 'refrigerado' || (eq && eq.bodegaFria)) ? 4 : 15;
    if (u.tipo === 'suelo') {
        const pl = planetaPorId(u.planetId);
        return AMBIENTE_PLANETA[(pl && pl.planetType) || 'terrestrial'] || 22;
    }
    return 18;
}

function tickCargaEspecial(dt, dtFuga = dt) {
    const k = 1 - Math.exp(-dt / TAU_TEMP);
    const tocadas = new Set();
    for (const caja of Cajas.vivas()) {
        const u = caja.ubicacion;
        let nave = null;
        if (u.tipo === 'bodega' || u.tipo === 'mano') {
            nave = [...ships.values()].find((x) => x.token === u.token && !x.isNPC) || null;
            if (!nave) continue;      // piloto desconectado: su carga no corre
        }
        if (caja.temp) {
            const eq = nave ? equipoCarga(nave) : null;
            const amb = ambienteDe(caja, eq);
            caja.temp.actual = Math.round((caja.temp.actual + (amb - caja.temp.actual) * k) * 100) / 100;
            const fuera = caja.temp.actual < caja.temp.min - 0.05 || caja.temp.actual > caja.temp.max + 0.05;
            if (fuera) {
                if (!caja.temp.roto) {
                    caja.temp.roto = true;
                    caja.historial.push({ t: Date.now(), suceso: 'cadena de frío interrumpida', lugar: u.tipo });
                    if (nave) IANave.evento(nave, 'cadena_frio');
                }
                caja.estado = Math.max(0, caja.estado - 0.5 * dt / 60);
            }
            tocadas.add(caja);
            if (nave && fuera && nave.cargaAvisoFrio !== Math.floor(Date.now() / 30000)) {
                nave.cargaAvisoFrio = Math.floor(Date.now() / 30000);
                const s = socketDe(nave);
                if (s) s.send(JSON.stringify({ type: 's_carga_golpe', golpes: [], rotas: [],
                    frio: { id: caja.id, temp: caja.temp.actual } }));
            }
        }
        if (caja.fuga && nave && u.tipo === 'bodega') {
            nave.hull = Math.max(0, (nave.hull || 0) - 2 * dtFuga);
            caja.estado = Math.max(0, caja.estado - 1 * dtFuga);
            tocadas.add(caja);
            const s = socketDe(nave);
            if (caja.estado <= 0) {
                nave.hull = Math.max(0, nave.hull - 40);
                Cajas.mueve(caja.id, 'bodega', { tipo: 'perdida', motivo: 'explosion', t: Date.now() }, 'explotó', 'bodega');
                const r = Contratos.anotaPerdida(caja);
                recalculaKgCajas(nave);
                if (s) s.send(JSON.stringify({ type: 's_carga_golpe', golpes: [], rotas: [], explosion: caja.id }));
                IANave.evento(nave, 'carga_explosion');
                if (r && r.completo) liquidaContrato(nave, r.contrato.id, 'fallido');
                if (nave.hull <= 0 && !nave.isDestroyed) { nave.isDestroyed = true; mataJugador(nave, null); }
            } else if (s) {
                s.send(JSON.stringify({ type: 's_carga_golpe', golpes: [], rotas: [], fuga: { id: caja.id, estado: Math.round(caja.estado) } }));
            }
        }
    }
    if (tocadas.size) {
        Cajas.guarda();
        for (const c of tocadas) difundeCaja(c, sistemaDeCaja(c));
    }
}

// Reloj de los contratos: el plazo corre por segundo de conexion, los
// tablones se reponen y lo vencido (el doble del plazo) falla.
let _reponeHace = 0;

function arranca() {
    setInterval(() => {
        const ahora = Date.now();
        if (ahora - _reponeHace > 30000) {
            _reponeHace = ahora;
            Contratos.consume(mundoContratos(), 30 / 3600 * (Number(process.env.NAVES_TEST_ACELERA) || 1));
            Contratos.repone(mundoContratos(), ahora);
        }
        for (const cliente of wss.clients) {
            if (cliente.readyState !== 1 || !cliente.token) continue;
            Contratos.sumaTiempo(cliente.token, 1);
        }
        // NAVES_TEST_ACELERA: solo bancos, para ver en segundos lo que tarda minutos.
        tickCargaEspecial(1.0 * (Number(process.env.NAVES_TEST_ACELERA) || 1), 1.0);
        Empresas.tick(mundoContratos(), 1.0 * (Number(process.env.NAVES_TEST_ACELERA) || 1));
        for (const c of Contratos.vencidos()) {
            const nave = [...ships.values()].find((x) => x.token === c.token && !x.isNPC);
            if (nave) liquidaContrato(nave, c.id, 'fallido');
        }
    }, 1000);
}

module.exports = {
    invalidaMundo,
    conecta, arranca, mundoContratos, terminalDe, equipoCarga, aduana, aceptaContrato,
    enviaMisContratos, liquidaContrato, pierdeCargaDe, ambienteDe, tickCargaEspecial,
    get ALCANCE_TERMINAL() { return Ajustes.valor('contrato_alcance_terminal'); },
    get _mundoContratos() { return _mundoContratos; },
    get LICENCIAS() { return LICENCIAS; },
    get TAU_TEMP() { return TAU_TEMP; },
    get AMBIENTE_PLANETA() { return AMBIENTE_PLANETA; },
    get _reponeHace() { return _reponeHace; },
};
