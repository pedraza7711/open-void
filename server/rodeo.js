/**
 * ============================================================
 *  RODEAR UN PLANETA
 *
 *  Un camino recto de un punto a otro puede meterse por dentro de un
 *  planeta si los dos puntos caen en caras opuestas: una ciudad y el
 *  cinturon de su mismo planeta, o un fugitivo que cruza al otro lado
 *  durante una persecucion. Esto ya lo resolvia npc_flota.js para su
 *  propia flota civil -esta libreria es ese mismo calculo, generalizado
 *  para que lo use cualquiera: el `c_approach`/`c_warp_to` del jugador y
 *  la IA de combate de npc_ai.js, que antes atravesaban el planeta sin
 *  que nada se lo impidiera.
 *
 *  EL METODO: no se calcula una ruta de antemano. Cada tick se pregunta
 *  "¿el camino recto de donde estoy a donde quiero ir corta el
 *  planeta?", y si corta, se apunta un poco al lado -veinte grados,
 *  rodeando la esfera- en vez de al destino real. Como esto se repite
 *  cada tick con la posicion ya movida, el resultado es un arco que se
 *  deshace solo en cuanto el camino recto vuelve a estar libre.
 *
 *  Es una funcion del instante, no un plan guardado: si el destino se
 *  mueve -un objetivo huyendo- o el servidor se reinicia a media
 *  maniobra, el rumbo se recalcula solo con lo que hay ahora.
 * ============================================================
 */

// Cuanto se gira por vez al rodear un planeta, en radianes. Veinte grados:
// lo bastante corto como para que el trozo recto entre el sitio donde se
// esta y el punto al que se apunta no vuelva a meterse por dentro, y lo
// bastante largo como para no dar una vuelta de mil pasos.
const PASO_RODEO = 0.35;
// Lo que puede hundirse, en metros, el trozo recto entre dos puntos de la
// altura de paso. Con 20 grados fijos, en un planeta de 200 km la cuerda
// bajaba 3 km por debajo de esa altura y metia la nave en la atmosfera (y
// la reentrada cancela la curvatura). El paso se acorta para que no baje mas
// de esto; en los de 7 km sigue siendo de 20 grados (en Rens VI, 17).
const HUNDIDO_MAX = 300;


function direccion(p, centro) {
    const dx = p.x - centro.x, dy = p.y - centro.y, dz = p.z - centro.z;
    const d = Math.sqrt(dx * dx + dy * dy + dz * dz);
    if (d < 0.001) return { x: 0, y: 1, z: 0 };
    return { x: dx / d, y: dy / d, z: dz / d };
}


/** Una perpendicular cualquiera, pero SIEMPRE la misma para el mismo vector. */
function perpendicular(a) {
    // Se cruza con el eje del mundo con el que menos alineado esta: con el
    // mas alineado el producto vectorial se va a cero y sale basura.
    const ax = Math.abs(a.x), ay = Math.abs(a.y), az = Math.abs(a.z);
    let e;
    if (ax <= ay && ax <= az) e = { x: 1, y: 0, z: 0 };
    else if (ay <= az) e = { x: 0, y: 1, z: 0 };
    else e = { x: 0, y: 0, z: 1 };
    const c = {
        x: a.y * e.z - a.z * e.y,
        y: a.z * e.x - a.x * e.z,
        z: a.x * e.y - a.y * e.x,
    };
    const d = Math.sqrt(c.x * c.x + c.y * c.y + c.z * c.z) || 1;
    return { x: c.x / d, y: c.y / d, z: c.z / d };
}


/**
 * Si el camino recto de `a` a `b` pasa por debajo de `r` alrededor de
 * `centro`, o sea: si atraviesa el planeta.
 *
 * Solo cuenta cuando el punto mas bajo del camino cae EN MEDIO. Si el que
 * esta bajo es uno de los dos extremos -que es lo que pasa al bajar a la
 * ciudad, o al aterrizar- no hay nada que esquivar: se esta llegando, no
 * atravesando.
 */
function atajaPorDentro(a, b, centro, r) {
    const vx = b.x - a.x, vy = b.y - a.y, vz = b.z - a.z;
    const largo = vx * vx + vy * vy + vz * vz;
    if (largo < 1.0) return false;
    const t = ((centro.x - a.x) * vx + (centro.y - a.y) * vy
        + (centro.z - a.z) * vz) / largo;
    if (t <= 0.001 || t >= 0.999) return false;
    const px = a.x + vx * t, py = a.y + vy * t, pz = a.z + vz * t;
    const dx = px - centro.x, dy = py - centro.y, dz = pz - centro.z;
    return Math.sqrt(dx * dx + dy * dy + dz * dz) < r;
}


/**
 * El punto de rodeo alrededor de UN planeta, o `destino` tal cual si no
 * hace falta esquivarlo.
 *
 * `planeta` es `{ centro: {x,y,z}, radioSuelo, radioAlto }`. `radioSuelo`
 * es el radio a esquivar -el del planeta con margen de terreno-, y
 * `radioAlto` la altura a la que se traza el arco de rodeo.
 *
 * La primera version de esto (en npc_flota.js) apuntaba a UN punto alto
 * sobre el destino y se quedaba corta: cuando el origen y el destino
 * estan en caras opuestas, la cuerda entre dos puntos altos antipodales
 * sigue pasando por el centro del planeta. Salio en un banco de pruebas
 * -paso a 138 unidades del centro de un planeta de 7000-, no razonando.
 */
function rodeaUno(desde, destino, planeta) {
    if (!planeta) return destino;
    const centro = planeta.centro;
    const radioSuelo = planeta.radioSuelo;
    if (!centro || !radioSuelo) return destino;
    if (!atajaPorDentro(desde, destino, centro, radioSuelo)) return destino;

    const R = planeta.radioAlto || (radioSuelo + 4000);
    const a = direccion(desde, centro);
    const b = direccion(destino, centro);
    let cos = a.x * b.x + a.y * b.y + a.z * b.z;
    cos = Math.max(-1, Math.min(1, cos));
    const ang = Math.acos(cos);
    if (ang < 0.001) return destino;

    // El eje del giro: la parte de `b` perpendicular a `a`. En las
    // antipodas exactas esa parte es cero y vale cualquier perpendicular,
    // pero tiene que ser siempre la MISMA: si se sortea, la nave cambia
    // de idea cada tick y se queda temblando en el sitio.
    let eje;
    if (ang > Math.PI - 0.02) {
        eje = perpendicular(a);
    } else {
        const px = b.x - a.x * cos, py = b.y - a.y * cos, pz = b.z - a.z * cos;
        const d = Math.sqrt(px * px + py * py + pz * pz) || 1;
        eje = { x: px / d, y: py / d, z: pz / d };
    }
    const th = Math.min(PASO_RODEO, 2 * Math.acos(Math.max(-1, 1 - HUNDIDO_MAX / R)), ang);
    const c = Math.cos(th), s = Math.sin(th);
    return {
        x: centro.x + (a.x * c + eje.x * s) * R,
        y: centro.y + (a.y * c + eje.y * s) * R,
        z: centro.z + (a.z * c + eje.z * s) * R,
    };
}


/**
 * A donde apuntar AHORA para acabar en `destino` sin atravesar ninguno de
 * los planetas de la lista. Se recalcula en cada tick con la posicion de
 * verdad, asi que no hace falta guardar ninguna ruta ni saber de
 * antemano cuantos planetas hay en el sistema.
 *
 * Se para en el primero que de verdad haga falta rodear: en la escala de
 * este juego dos planetas no se interponen a la vez en un mismo tramo, y
 * pedir mas que eso seria resolver un problema que no existe.
 */
function evita(desde, destino, planetas) {
    for (const p of planetas || []) {
        const r = rodeaUno(desde, destino, p);
        if (r !== destino) return r;
    }
    return destino;
}


module.exports = {
    PASO_RODEO,
    direccion,
    perpendicular,
    atajaPorDentro,
    rodeaUno,
    evita,
};
