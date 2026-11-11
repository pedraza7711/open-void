/**
 * LA PELEA DEL TOLMO PARA EL TRAILER (client/tests/trailer.gd, ESCENA=cueva)
 *
 * Simula con la IA de verdad (server/tolmo_ia.js) a un piloto que entra en la guarida de una
 * cueva: se acerca, el tolmo despierta y brama, el piloto se aparta disparándole, le llueven
 * piedras, el tolmo carga y acaba con un zarpazo a la cara. Devuelve lo que el servidor habría
 * mandado (s_cueva_estado a 10 Hz, s_cueva_piedra, s_cueva_impacto, s_cueva_suceso) como el
 * GUION de la animática (señales de NetworkManager a su segundo), y por dónde iba el piloto
 * (para poner la cámara), todo en el marco del interior.
 *
 *   const G = require('./_guion_tolmo'); const r = G.simula(cv);
 *   // r = { guion: [{t, senal, d}], piloto: [[t, x, y, z]], tolmo: [[t, x, y, z, yaw, anim]], marcas: {...} }
 */
const TolmoIA = require('../tolmo_ia');
const Cuevas = require('../cuevas');

const HZ = 10;
const DT = 1 / HZ;

/** Semilla fija: la misma pelea cada vez. */
function azar(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}

function simula(cv, opciones = {}) {
    const g = cv.guarida;
    const piezas = cv.plano.piezas;
    const pg = piezas[piezas.length - 1];                  // la pieza de la guarida: por donde se entra
    const t0 = 1_000_000;
    const inst = TolmoIA.crea(cv, false);
    inst.animDesde = t0;
    const rnd = azar(opciones.semilla || 7);
    // Entra por la junta de la guarida, un par de metros dentro, hacia el tolmo.
    const hacia = { x: g.tolmo.x - pg.x, z: g.tolmo.z - pg.z };
    const lh = Math.hypot(hacia.x, hacia.z) || 1;
    const fx = hacia.x / lh, fz = hacia.z / lh;
    // (empieza a `opciones.desde` m del tolmo, si cabe: unos pasos antes de que despierte)
    const ini = Math.max(2.5, lh - (opciones.desde || 19));
    const p = { id: 'yo', x: pg.x + fx * ini, y: g.centro.y, z: pg.z + fz * ini, vx: 0, vz: 0, enGuarida: true };
    const guion = [];
    const piloto = [];
    const tolmo = [];
    const marcas = { despierta: -1, bramido: -1, piedras: [], impactos: [], golpes: [], zarpazo: -1, puno: -1 };
    let fase = 'entra';
    let tFase = 0;
    let lado = 1;
    let fin = -1;
    const DUR = opciones.duracion || 60;
    for (let k = 0; k <= DUR * HZ; k++) {
        const t = k * DT;
        const ahora = t0 + t * 1000;
        const dx = p.x - inst.x, dz = p.z - inst.z;
        const d = Math.hypot(dx, dz) || 1;
        const ux = dx / d, uz = dz / d;
        let vx = 0, vz = 0;
        // ---- el piloto ----
        if (fase === 'entra') {
            // anda hacia el tolmo hasta que despierta
            if (inst.estado === 'dormido') { vx = -ux * 1.3; vz = -uz * 1.3; } else { fase = 'mira'; tFase = t; }
        } else if (fase === 'mira') {
            // se queda clavado mientras despierta y brama; luego se aparta
            if (['alerta', 'anda', 'carga', 'gira', 'lanza'].includes(inst.estado) && t - tFase > 1.0) { fase = 'aparta'; tFase = t; }
            else if (t - tFase > 1.2) { vx = ux * 0.9; vz = uz * 0.9; }   // paso atrás, despacio
        } else if (fase === 'aparta') {
            // de lado y hacia atrás, lo más lejos que deja la sala (el radio es de unos 16 m): de
            // lejos lanza piedras, y entre piedra y piedra se le echa encima
            const quiere = opciones.distancia || 22;
            const radial = (d - quiere) * -0.6;
            const lx = -uz * lado, lz = ux * lado;
            vx = ux * radial + lx * 2.6; vz = uz * radial + lz * 2.6;
            if (rnd() < 0.02) lado = -lado;
            // disparándole: un tiro cada 0,4 s (el golpe y el bramido de media vida salen solos)
            if (k % 4 === 0) TolmoIA.dana(inst, (opciones.dano || 35) * (0.8 + rnd() * 0.4), ahora);
            if (t - tFase > (opciones.aparta_s || 14) && inst.estado !== 'lanza') { fase = 'quieto'; tFase = t; }
        } else if (fase === 'quieto') {
            // se queda quieto (recargando, por ejemplo): carga y zarpazo
            if (marcas.zarpazo >= 0 && fin < 0) fin = t + (opciones.tras_zarpazo || 5.0);
        }
        // dentro de la guarida
        const nx = p.x + vx * DT, nz = p.z + vz * DT;
        const lc = { x: nx, y: p.y, z: nz };
        const dc = Math.hypot(nx - g.centro.x, nz - g.centro.z);
        const dentro = Cuevas.enGuarida(cv, lc) && (fase === 'entra' || dc < g.radio + 5);
        if (dentro) { p.x = nx; p.z = nz; }
        else if (fase === 'aparta') lado = -lado;
        p.vx = vx; p.vz = vz;
        // ---- el tolmo ----
        const r = TolmoIA.tick(inst, [p], DT, ahora, rnd);
        if (marcas.despierta < 0 && inst.estado === 'despierta') marcas.despierta = t;
        if (marcas.bramido < 0 && inst.anim === 'bramido') marcas.bramido = t;
        if (inst.anim === 'golpe' && (marcas.golpes.length === 0 || t - marcas.golpes[marcas.golpes.length - 1] > 2)) marcas.golpes.push(t);
        for (const s of r.sucesos) {
            if (s.que === 'piedra') {
                const q = s.piedra;
                marcas.piedras.push(t);
                guion.push({ t, senal: 'cueva_piedra', d: { cuevaId: cv.id, id: q.id,
                    o: { x: +q.x.toFixed(3), y: +q.y.toFixed(3), z: +q.z.toFixed(3) },
                    v: { x: +q.v.x.toFixed(3), y: +q.v.y.toFixed(3), z: +q.v.z.toFixed(3) } } });
            } else if (s.que === 'impacto') {
                marcas.impactos.push(t);
                guion.push({ t, senal: 'cueva_impacto', d: { cuevaId: cv.id, id: s.piedra, a: s.id || '',
                    p: { x: +s.p.x.toFixed(2), y: +s.p.y.toFixed(2), z: +s.p.z.toFixed(2) } } });
            } else if (s.que === 'puno' || s.que === 'zarpazo') {
                if (s.que === 'zarpazo' && marcas.zarpazo < 0) marcas.zarpazo = t;
                if (s.que === 'puno' && marcas.puno < 0) marcas.puno = t;
                guion.push({ t, senal: 'cueva_suceso', d: { cuevaId: cv.id, que: s.que, p: s.p || null } });
            }
        }
        guion.push({ t, senal: 'cueva_estado', d: { cuevaId: cv.id, tolmo: TolmoIA.paraCliente(inst, ahora), cofre: { abierto: false, por: '' } } });
        piloto.push([+t.toFixed(2), +p.x.toFixed(3), +p.y.toFixed(3), +p.z.toFixed(3)]);
        tolmo.push([+t.toFixed(2), +inst.x.toFixed(3), +inst.y.toFixed(3), +inst.z.toFixed(3), +inst.yaw.toFixed(4), inst.anim]);
        if (fin > 0 && t >= fin) break;
    }
    return { guion, piloto, tolmo, marcas, duracion: piloto[piloto.length - 1][0] };
}

module.exports = { simula };
