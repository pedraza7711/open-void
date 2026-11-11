/**
 * REPUTACION DE TRANSPORTISTA
 *
 * Cada piloto tiene una reputacion general (0-100) y una por empresa. Las
 * empresas miran la suya y la general para decidir que contratos le enseñan:
 * al principio solo encargos pequeños; con reputacion, carga valiosa y rutas
 * entre sistemas. Se guarda en la ficha del piloto (persistence.js: CAMPOS).
 *
 * Suben las entregas a tiempo y con la mercancia intacta; bajan el retraso,
 * el daño, abandonar un contrato y fallarlo.
 */

const RANGOS = [
    { min: 85, nombre: 'Élite' },
    { min: 60, nombre: 'Profesional' },
    { min: 30, nombre: 'Transportista' },
    { min: 0, nombre: 'Novato' },
];

function nueva() {
    return { general: 10, empresas: {} };
}

function de(ship) {
    if (!ship.reputacion || typeof ship.reputacion !== 'object') ship.reputacion = nueva();
    if (!Number.isFinite(ship.reputacion.general)) ship.reputacion.general = 10;
    if (!ship.reputacion.empresas || typeof ship.reputacion.empresas !== 'object') ship.reputacion.empresas = {};
    return ship.reputacion;
}

function _acota(v) {
    return Math.max(0, Math.min(100, Math.round(v * 10) / 10));
}

/** Cambia la reputacion general en `delta` y la de la empresa en 1,5 veces eso. */
function aplica(ship, empresaId, delta) {
    const r = de(ship);
    r.general = _acota(r.general + delta);
    if (empresaId) {
        const e = Number.isFinite(r.empresas[empresaId]) ? r.empresas[empresaId] : r.general;
        r.empresas[empresaId] = _acota(e + delta * 1.5);
    }
    return r;
}

/** La reputacion que cuenta para una empresa: la suya si la hay, si no la general. */
function conEmpresa(ship, empresaId) {
    const r = de(ship);
    return Number.isFinite(r.empresas[empresaId]) ? Math.max(r.empresas[empresaId], r.general * 0.8) : r.general;
}

function rango(valor) {
    return RANGOS.find((x) => valor >= x.min) || RANGOS[RANGOS.length - 1];
}

function paraCliente(ship) {
    const r = de(ship);
    return { general: r.general, rango: rango(r.general).nombre, empresas: Object.assign({}, r.empresas),
        deuda: Math.round(ship.deuda || 0), licencias: Array.isArray(ship.licencias) ? ship.licencias.slice() : [] };
}

module.exports = { RANGOS, nueva, de, aplica, conEmpresa, rango, paraCliente };
