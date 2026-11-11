/**
 * EMPRESA DE LOGISTICA DEL JUGADOR
 *
 * De transportista independiente a dueño de una empresa: con reputacion 30 y
 * 15 000 creditos se funda una (nombre propio), y se contratan PILOTOS NPC,
 * cada uno con una nave arrendada y una RUTA fija entre dos puestos (de un
 * productor a quien consume ese producto). Los pilotos hacen viajes solos,
 * aunque el dueño no este conectado:
 *   - cada viaje dura lo que la ruta estimada (contratos.ruta) x1,5, mas carga
 *     y descarga;
 *   - al llegar cobra el 35 % de lo que pagaria un contrato de esa ruta, y
 *     REPONE las existencias del destino (la economia viva lo nota);
 *   - en sistemas de baja seguridad, los piratas pueden quedarse la carga
 *     (el viaje no cobra);
 *   - cada piloto cuesta un sueldo por hora.
 * Lo ganado se acumula en la caja de la empresa hasta que el dueño lo cobra
 * en una terminal de contratos.
 *
 * Persistente en data/empresas.json. Puro respecto a la red.
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { DATA } = require('./rutas');
const Contratos = require('./contratos');
const Reputacion = require('./reputacion');

const ARCHIVO = () => path.join(DATA, 'empresas.json');
const COSTE_FUNDAR = 15000;
const REP_FUNDAR = 30;
const COSTE_PILOTO = 6000;
const SUELDO_H = 300;
const MAX_PILOTOS = 8;
const CARGA_S = 240;        // cargar y descargar, por viaje
const KG_VIAJE = 900;
const NOMBRES = ['Iria', 'Bastian', 'Nadia', 'Teo', 'Lucía', 'Marek', 'Ona', 'Dario', 'Sol', 'Kai', 'Vera', 'Ilan'];

let estado = null;

function _e() {
    if (!estado) {
        try {
            estado = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
            if (!estado || !estado.empresas) estado = { version: 1, empresas: {} };
        } catch (e) {
            estado = { version: 1, empresas: {} };
        }
    }
    return estado;
}

function guarda() {
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(_e()));
        fs.renameSync(tmp, ARCHIVO());
    } catch (err) {
        console.error('[EMPRESAS] no se pudo guardar:', err.message);
    }
}

function de(token) {
    return _e().empresas[token] || null;
}

function funda(ship, nombre) {
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (de(ship.token)) return { ok: false, motivo: 'ya_tienes_empresa' };
    nombre = String(nombre || '').trim().slice(0, 32);
    if (nombre.length < 3) return { ok: false, motivo: 'nombre_corto' };
    if (Reputacion.de(ship).general < Ajustes.valor('empresa_rep')) return { ok: false, motivo: 'reputacion' };
    if ((ship.credits || 0) < Ajustes.valor('empresa_coste')) return { ok: false, motivo: 'sin_creditos' };
    ship.credits -= Ajustes.valor('empresa_coste');
    const emp = { nombre, fundada: Date.now(), dueno: ship.name || '', caja: 0, ganadoTotal: 0, viajes: 0, pilotos: [] };
    _e().empresas[ship.token] = emp;
    guarda();
    return { ok: true, empresa: emp };
}

/** Contrata un piloto para la ruta origen -> destino con ese producto. */
function contrata(ship, mundo, origenId, destinoId, producto, ahora = Date.now()) {
    const emp = de(ship.token);
    if (!emp) return { ok: false, motivo: 'sin_empresa' };
    if (emp.pilotos.length >= Ajustes.valor('empresa_max_pilotos')) return { ok: false, motivo: 'plantilla_llena' };
    const o = mundo.puestos.find((x) => x.puesto.id === origenId);
    const d = mundo.puestos.find((x) => x.puesto.id === destinoId);
    if (!o || !d || o === d) return { ok: false, motivo: 'ruta_invalida' };
    if (!(o.puesto.produce || []).includes(producto) || !(d.puesto.consume || []).includes(producto)) {
        return { ok: false, motivo: 'ruta_invalida' };
    }
    if ((ship.credits || 0) < Ajustes.valor('empresa_coste_piloto')) return { ok: false, motivo: 'sin_creditos' };
    ship.credits -= Ajustes.valor('empresa_coste_piloto');
    const r = Contratos.ruta(mundo, o, d);
    const p = {
        id: 'np' + (emp.pilotos.length + 1) + '_' + (ahora % 100000),
        nombre: NOMBRES[(emp.pilotos.length * 7 + ahora) % NOMBRES.length],
        origen: origenId, origenNombre: o.puesto.nombre, destino: destinoId, destinoNombre: d.puesto.nombre,
        producto, alcance: r.alcance,
        duracionS: Math.round(r.estimadoS * 1.5 + Ajustes.valor('empresa_carga_s')),
        pagoViaje: Math.round((250 + Ajustes.valor('empresa_kg_viaje') * (0.35 + r.km * 0.11)) * 0.35),
        progresoS: 0, viajes: 0, ganado: 0, perdidos: 0,
        riesgo: Math.max(0, 1 - Math.min(o.planeta.seguridad ?? 1, d.planeta.seguridad ?? 1)) * 0.25,
    };
    emp.pilotos.push(p);
    guarda();
    return { ok: true, piloto: p };
}

function despide(ship, pilotoId) {
    const emp = de(ship.token);
    if (!emp) return { ok: false, motivo: 'sin_empresa' };
    const n = emp.pilotos.length;
    emp.pilotos = emp.pilotos.filter((p) => p.id !== pilotoId);
    if (emp.pilotos.length === n) return { ok: false, motivo: 'no_existe' };
    guarda();
    return { ok: true };
}

/** Avanza `dt` segundos todas las empresas: viajes, sueldos, existencias. */
function tick(mundo, dt, azar = Math.random) {
    let cambio = false;
    for (const emp of Object.values(_e().empresas)) {
        for (const p of emp.pilotos) {
            p.progresoS += dt;
            emp.caja -= Ajustes.valor('empresa_sueldo_h') * dt / 3600;
            while (p.progresoS >= p.duracionS) {
                p.progresoS -= p.duracionS;
                p.viajes += 1;
                emp.viajes += 1;
                if (azar() < p.riesgo) {
                    p.perdidos += 1;
                } else {
                    p.ganado += p.pagoViaje;
                    emp.caja += p.pagoViaje;
                    emp.ganadoTotal += p.pagoViaje;
                    const d = mundo.puestos.find((x) => x.puesto.id === p.destino);
                    if (d) {
                        // Un viaje son unas diez cajas medianas para el destino.
                        for (let k = 0; k < 10; k++) Contratos.anotaSuministro(d.puesto, p.producto);
                    }
                }
                cambio = true;
            }
        }
    }
    if (cambio) guarda();
    return cambio;
}

/** El dueño cobra la caja de la empresa (si es positiva) o paga su deuda. */
function cobra(ship) {
    const emp = de(ship.token);
    if (!emp) return { ok: false, motivo: 'sin_empresa' };
    const c = Math.round(emp.caja);
    ship.credits = (ship.credits || 0) + c;
    emp.caja -= c;
    guarda();
    return { ok: true, cobrado: c };
}

function paraCliente(token) {
    const emp = de(token);
    if (!emp) return null;
    return Object.assign({}, emp, { caja: Math.round(emp.caja), pilotos: emp.pilotos.map((p) => Object.assign({}, p)) });
}

function _reinicia() {
    estado = { version: 1, empresas: {} };
}

module.exports = {
    COSTE_FUNDAR, REP_FUNDAR, COSTE_PILOTO, SUELDO_H, MAX_PILOTOS,
    de, funda, contrata, despide, tick, cobra, paraCliente, guarda, _reinicia,
};

