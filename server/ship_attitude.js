/**
 * ACTITUD DE LA NAVE
 *
 * Vive en un modulo aparte por una razon practica: server.js abre el
 * puerto nada mas cargarse, asi que no se puede exigir desde un banco de
 * pruebas sin levantar un servidor. Y esto es geometria pura, que es
 * justo lo que hay que poder medir.
 */

function cross3(a, b) {
    return {
        x: a.y * b.z - a.z * b.y,
        y: a.z * b.x - a.x * b.z,
        z: a.x * b.y - a.y * b.x,
    };
}

function norm3(v) {
    const l = Math.sqrt(v.x * v.x + v.y * v.y + v.z * v.z) || 1.0;
    return { x: v.x / l, y: v.y / l, z: v.z / l };
}

/**
 * Nivela la actitud de la nave hacia una vertical dada.
 *
 * Hace falta porque la actitud vive en DOS sitios: el vector `up` (mas
 * `heading`), que es lo que usa el vuelo manual, y los angulos
 * rotX/rotY/rotZ, que son lo que usa el piloto automatico. El aterrizaje
 * automatico solo enderezaba los angulos, asi que la nave se veia recta
 * mientras bajaba y, en el instante de posarse -cuando landingMode se
 * apaga y la nave vuelve a mando manual-, daba un tiron y se quedaba con
 * la inclinacion que traia de antes. Se veia posada torcida sobre la
 * plataforma.
 *
 * Aqui se tocan las dos representaciones a la vez y con el mismo valor,
 * asi que el relevo entre automatico y manual no se nota.
 *
 * `k` es cuanto se acerca a la vertical en este tick: 1 la clava.
 */
function levelToVertical(ship, ux, uy, uz, k) {
    const arriba = norm3({ x: ux, y: uy, z: uz });

    let up = norm3({
        x: ship.upX || 0,
        y: (ship.upY !== undefined ? ship.upY : 1),
        z: ship.upZ || 0,
    });
    up = norm3({
        x: up.x + (arriba.x - up.x) * k,
        y: up.y + (arriba.y - up.y) * k,
        z: up.z + (arriba.z - up.z) * k,
    });

    // El morro se mantiene, pero tumbado sobre el plano del suelo: la
    // nave se endereza sin girar sobre si misma, que es como se posa una
    // nave y no como se posa un tornillo.
    let fwd = norm3({
        x: ship.headingX || 0,
        y: ship.headingY || 0,
        z: (ship.headingZ !== undefined ? ship.headingZ : 1),
    });
    const d = fwd.x * up.x + fwd.y * up.y + fwd.z * up.z;
    let f = { x: fwd.x - up.x * d, y: fwd.y - up.y * d, z: fwd.z - up.z * d };
    if (f.x * f.x + f.y * f.y + f.z * f.z < 1e-6) {
        // Morro justo en la vertical: cualquier rumbo vale.
        f = cross3(up, { x: 1, y: 0, z: 0 });
        if (f.x * f.x + f.y * f.y + f.z * f.z < 1e-6) {
            f = cross3(up, { x: 0, y: 0, z: 1 });
        }
    }
    fwd = norm3(f);

    ship.upX = up.x; ship.upY = up.y; ship.upZ = up.z;
    ship.headingX = fwd.x; ship.headingY = fwd.y; ship.headingZ = fwd.z;

    // Y los angulos, con las MISMAS formulas que publica el vuelo manual.
    // Ojo: rotX no es cero. Un rumbo horizontal en un punto cualquiera de
    // la esfera tiene componente vertical en coordenadas del mundo, y
    // poner rotX a cero -que era lo que hacia el aterrizaje- deja el
    // morro horizontal en el MUNDO, o sea torcido respecto al suelo en
    // todas partes menos en el polo.
    ship.rotY = (Math.atan2(fwd.x, fwd.z) * 180) / Math.PI;
    const horiz = Math.sqrt(fwd.x * fwd.x + fwd.z * fwd.z);
    ship.rotX = (Math.atan2(fwd.y, Math.max(0.001, horiz)) * 180) / Math.PI;
    const hr = norm3(cross3(fwd, arriba));
    ship.rotZ = (Math.atan2(
        up.x * hr.x + up.y * hr.y + up.z * hr.z,
        up.x * arriba.x + up.y * arriba.y + up.z * arriba.z) * 180) / Math.PI;
}

module.exports = { levelToVertical };
