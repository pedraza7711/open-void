/**
 * LA CARGA SE MUEVE: cajas sueltas que resbalan por la bodega, golpes,
 * correas que revientan y aterrizajes duros.
 *
 * Puro: recibe las cajas de una bodega, sus zonas y lo que ha sentido la nave
 * en este tick, y devuelve donde quedan y cuanto se han dañado. server.js lo
 * llama desde volarIFCS con una muestra por subpaso del IFCS.
 *
 * LA FISICA, en el plano del suelo de la bodega:
 *   - La nave empuja con una aceleracion PROPIA (todo menos la gravedad: lo
 *     mismo que siente el piloto, IFCS t.gAde/gLat/gVer). Una caja apoyada
 *     siente la contraria -la pseudofuerza- y el suelo la sujeta con un
 *     rozamiento proporcional a lo que la aprieta contra el: la componente
 *     vertical de esa aceleracion propia.
 *   - Posada o sobrevolando (el IFCS compensa la gravedad: ~1 g hacia arriba)
 *     una caja aguanta sin moverse hasta 0,45 g de empuje horizontal. En el
 *     espacio, sin gravedad que compensar, el suelo no la aprieta: CUALQUIER
 *     empuje la lanza contra el mamparo. Por eso hay que amarrar.
 *   - Resbalando, rozamiento dinamico 0,35. Se para contra las paredes de su
 *     zona y contra otras cajas: el golpe hace daño segun la velocidad y la
 *     fragilidad.
 *   - Amarrada no se mueve... hasta 9 g: ahi revienta la correa (y se daña).
 *   - Una caja apilada que resbala hasta quedar sin apoyo se cae al suelo.
 *
 * EJES: los del interior (bodegas.json). +x hacia la derecha de la nave y +z
 * hacia atras (ver HangarInterior._monta_interior: eje_x = -basis.x del
 * cliente, eje_z = eje_x x arriba). Un acelerón hacia delante empuja las cajas
 * hacia +z; uno hacia la derecha, hacia -x.
 *
 * SALVO con `proa: '+x'` en la carga de la clase (bodegas.json): la Freelancer
 * MAX se entra por la rampa de POPA, asi que su interior va con +x hacia el
 * morro y +z hacia la derecha. Ahi un acelerón hacia delante empuja hacia -x
 * (hacia la rampa) y uno hacia la derecha, hacia -z.
 */

const Bodegas = require('./bodegas');

const G0 = 9.81;
const MU_ESTATICO = 0.45;
const MU_DINAMICO = 0.35;
const G_CORREA = 9.0;
const DAÑO_POR_V2 = 3.5;        // puntos de estado por (m/s)^2 x fragilidad (5 m/s a una fragil: -70)
const V_GOLPE_MIN = 0.6;        // por debajo, rozarse no es golpe
const IMPACTO_SUELO_SEGURO = 3.0;
const DAÑO_ATERRIZAJE = 8.0;    // por m/s de impacto por encima de 3, x fragilidad
const APOYO_CAIDA = 0.5;

function _aabb(c, x, y, z) {
    return Bodegas.aabb(c.talla, x, y, z, Bodegas.normalizaGiro(c.ubicacion.giro));
}

// La zona de ese tipo donde esta la caja: puede haber varias con el mismo
// (la Freelancer estiba en dos bodegas, una a cada banda del pasillo).
function _zona(zonas, nombre, x, z) {
    const delTipo = zonas.filter((q) => q.tipo === nombre);
    return delTipo.find((q) => x >= q.r[0] - 0.01 && x <= q.r[1] + 0.01 && z >= q.r[2] - 0.01 && z <= q.r[3] + 0.01)
        || delTipo[0] || zonas[0];
}

/**
 * Un tick. `cajas`: las de la bodega (objetos del registro, se leen, no se
 * tocan). `estado`: memoria entre ticks {id: {vx, vz}} (la guarda la nave).
 * `muestras`: [{ade, lat, ver}] en g, una por subpaso, de duracion `h`.
 * Devuelve {cambios: {id: {x, y, z, estado, amarrada, rota}}, golpes: [{id, v, daño}]}.
 */
function paso(cajas, zonas, estado, muestras, h, proa = '') {
    const cambios = {};
    const golpes = [];
    if (!cajas.length || !muestras.length) return { cambios, golpes };
    // Copia de trabajo de posiciones
    const pos = {};
    for (const c of cajas) {
        pos[c.id] = { x: c.ubicacion.x, y: c.ubicacion.y, z: c.ubicacion.z, estado: c.estado, amarrada: !!c.ubicacion.amarrada };
        if (!estado[c.id]) estado[c.id] = { vx: 0, vz: 0 };
    }
    const cambia = (c) => {
        const p = pos[c.id];
        cambios[c.id] = { x: p.x, y: p.y, z: p.z, estado: p.estado, amarrada: p.amarrada, rota: !!cambios[c.id]?.rota };
    };

    for (const m of muestras) {
        const ax = proa === '+x' ? -m.ade * G0 : -m.lat * G0;
        const az = proa === '+x' ? -m.lat * G0 : m.ade * G0;
        const normal = Math.max(0, m.ver) * G0;
        const aH = Math.hypot(ax, az);
        const gH = aH / G0;
        for (const c of cajas) {
            const p = pos[c.id];
            const v = estado[c.id];
            if (p.amarrada) {
                if (gH > G_CORREA) {
                    p.amarrada = false;
                    p.estado = Math.max(0, p.estado - 10 * (c.fragilidad || 0.15));
                    cambia(c);
                    cambios[c.id].rota = true;
                } else {
                    continue;
                }
            }
            const vel = Math.hypot(v.vx, v.vz);
            if (vel < 1e-4) {
                if (aH <= MU_ESTATICO * normal) continue;          // el rozamiento la sujeta
            }
            // Resbala: empuje menos rozamiento dinamico (opuesto a la velocidad)
            let fx = ax, fz = az;
            const roce = MU_DINAMICO * normal;
            if (vel > 1e-4) {
                fx -= roce * v.vx / vel;
                fz -= roce * v.vz / vel;
            } else if (aH > 1e-6) {
                fx -= roce * ax / aH;
                fz -= roce * az / aH;
            }
            let nvx = v.vx + fx * h, nvz = v.vz + fz * h;
            // El rozamiento frena hasta parar; no la hace volver.
            if (vel > 1e-4 && nvx * v.vx + nvz * v.vz < 0) {
                nvx = 0; nvz = 0;
            }
            v.vx = nvx; v.vz = nvz;
            if (Math.abs(v.vx) < 1e-5 && Math.abs(v.vz) < 1e-5) continue;
            _mueve(c, p, v, cajas, pos, zonas, h, golpes);
            cambia(c);
        }
    }
    // Cajas apiladas que se quedaron sin apoyo: al suelo (o a lo que haya debajo)
    for (const c of cajas) {
        const p = pos[c.id];
        if (p.y <= Bodegas.SUELO + 0.001) continue;
        const r = _aabb(c, p.x, p.y, p.z);
        const area = (r.maxX - r.minX) * (r.maxZ - r.minZ);
        let apoyo = 0;
        let debajo = Bodegas.SUELO;
        for (const o of cajas) {
            if (o.id === c.id) continue;
            const q = pos[o.id];
            const ro = _aabb(o, q.x, q.y, q.z);
            const dx = Math.min(r.maxX, ro.maxX) - Math.max(r.minX, ro.minX);
            const dz = Math.min(r.maxZ, ro.maxZ) - Math.max(r.minZ, ro.minZ);
            if (dx > 0 && dz > 0 && ro.maxY <= p.y + 0.02) {
                if (Math.abs(ro.maxY - p.y) < 0.02) apoyo += dx * dz;
                debajo = Math.max(debajo, ro.maxY);
            }
        }
        if (apoyo < area * APOYO_CAIDA) {
            const altura = p.y - debajo;
            if (altura > 0.01) {
                const vCaida = Math.sqrt(2 * G0 * altura);
                const d = DAÑO_POR_V2 * vCaida * vCaida * (c.fragilidad || 0.15);
                p.estado = Math.max(0, p.estado - d);
                p.y = Math.round(debajo * 1000) / 1000;
                golpes.push({ id: c.id, v: vCaida, daño: d, caida: true });
                cambia(c);
            }
        }
    }
    return { cambios, golpes };
}

/** Avanza una caja que resbala y la para contra paredes y otras cajas. */
function _mueve(c, p, v, cajas, pos, zonas, h, golpes) {
    const zonaNombre = c.ubicacion.zona || 'bodega';
    const zona = _zona(zonas, zonaNombre, p.x, p.z);
    const [x0, x1, z0, z1] = zona.r;
    for (const eje of ['x', 'z']) {
        const dv = eje === 'x' ? v.vx : v.vz;
        if (Math.abs(dv) < 1e-6) continue;
        const antes = p[eje];
        p[eje] += dv * h;
        let r = _aabb(c, p.x, p.y, p.z);
        let choque = false;
        // paredes de la zona
        if (eje === 'x') {
            if (r.minX < x0) { p.x += x0 - r.minX; choque = true; }
            if (r.maxX > x1) { p.x -= r.maxX - x1; choque = true; }
        } else {
            if (r.minZ < z0) { p.z += z0 - r.minZ; choque = true; }
            if (r.maxZ > z1) { p.z -= r.maxZ - z1; choque = true; }
        }
        // otras cajas a su altura
        r = _aabb(c, p.x, p.y, p.z);
        for (const o of cajas) {
            if (o.id === c.id) continue;
            const q = pos[o.id];
            const ro = _aabb(o, q.x, q.y, q.z);
            if (ro.minY >= r.maxY - 0.02 || ro.maxY <= r.minY + 0.02) continue;
            const sx = Math.min(r.maxX, ro.maxX) - Math.max(r.minX, ro.minX);
            const sz = Math.min(r.maxZ, ro.maxZ) - Math.max(r.minZ, ro.minZ);
            if (sx > 0.001 && sz > 0.001) {
                p[eje] = antes;
                choque = true;
                // la otra, si esta suelta, recibe parte del golpe
                r = _aabb(c, p.x, p.y, p.z);
            }
        }
        if (choque) {
            // Apretada contra lo que ya tocaba (la nave sigue empujando) no es
            // un golpe: solo cuenta si ha RECORRIDO algo antes de chocar.
            const recorrido = Math.abs(p[eje] - antes);
            const vImp = Math.abs(dv);
            if (vImp >= V_GOLPE_MIN && recorrido > 0.002) {
                const d = DAÑO_POR_V2 * vImp * vImp * (c.fragilidad || 0.15);
                p.estado = Math.max(0, p.estado - d);
                golpes.push({ id: c.id, v: vImp, daño: d });
            }
            if (eje === 'x') v.vx = 0; else v.vz = 0;
        }
    }
}

/**
 * Un aterrizaje (o un choque contra el suelo) a `impacto` m/s: todas las cajas
 * sufren por encima de 3 m/s, las sueltas el doble (saltan).
 */
function aterrizaje(cajas, impacto) {
    const cambios = {};
    const golpes = [];
    if (impacto <= IMPACTO_SUELO_SEGURO) return { cambios, golpes };
    for (const c of cajas) {
        const k = c.ubicacion.amarrada ? 1.0 : 2.0;
        const d = DAÑO_ATERRIZAJE * (impacto - IMPACTO_SUELO_SEGURO) * (c.fragilidad || 0.15) * k;
        const estado = Math.max(0, c.estado - d);
        cambios[c.id] = { x: c.ubicacion.x, y: c.ubicacion.y, z: c.ubicacion.z, estado, amarrada: !!c.ubicacion.amarrada };
        golpes.push({ id: c.id, v: impacto, daño: d, aterrizaje: true });
    }
    return { cambios, golpes };
}

module.exports = {
    G0, MU_ESTATICO, MU_DINAMICO, G_CORREA, DAÑO_POR_V2, V_GOLPE_MIN, IMPACTO_SUELO_SEGURO,
    paso, aterrizaje,
};
