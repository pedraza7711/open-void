/**
 * ============================================================
 *  DESPACHADOR: QUE MOTOR DESARROLLA LA IDEA
 *
 *  Elige el backend por `NAVES_IA_BACKEND` -'omniroute' (por defecto),
 *  'anthropic' o 'llamacpp'- y le reenvia el trabajo. Nadie fuera de este archivo
 *  necesita saber que hay mas de un motor: `app.js` y los bancos siguen
 *  llamando a `IA.generaPlan(...)`, `IA.disponible()`, etc., igual que
 *  antes de que existiera el segundo.
 *
 *  La variable se lee EN CADA LLAMADA, no una vez al cargar el modulo.
 *  Si se leyera una sola vez, un banco que cambia `process.env` a mitad
 *  de la prueba -o un admin que reinicia con otra variable- se quedaria
 *  con el motor viejo hasta reiniciar el proceso entero.
 *
 *  El esquema y las instrucciones (`admin/prompt.js`) no dependen de
 *  ningun motor, asi que se reexportan aqui tal cual: es donde ya las
 *  buscaban `app.js` y los bancos.
 * ============================================================
 */

const Prompt = require('./prompt.js');
const Anthropic = require('./backends/anthropic.js');
const LlamaCpp = require('./backends/llamacpp.js');
const OmniRoute = require('./backends/omniroute.js');

const BACKENDS = { omniroute: OmniRoute, anthropic: Anthropic, llamacpp: LlamaCpp };


/** El backend activo ahora mismo. OmniRoute si la variable no dice otra cosa reconocible. */
function backend() {
    const id = String(process.env.NAVES_IA_BACKEND || '').trim().toLowerCase();
    return BACKENDS[id] || OmniRoute;
}


function generaPlan(args) {
    return backend().generaPlan(args);
}


/** Si HAY QUE PREGUNTAR A LA RED para saberlo (llama.cpp) o basta con mirar el entorno (Claude). */
function disponible(...args) {
    return backend().disponible(...args);
}


/** Version sincrona, mejor esfuerzo: para el aviso de arranque por consola. */
function hayCredenciales() {
    return backend().hayCredenciales();
}


function idBackend() {
    return backend().id;
}


function etiquetaBackend() {
    return backend().etiqueta;
}


// `MODELO` como propiedad viva y no como valor congelado al cargar: el
// backend de Claude siempre vale lo mismo, pero mantenerlo como getter
// evita que un dia alguien lo lea antes de que el backend este decidido
// y se quede con un valor que ya no aplica.
Object.defineProperty(module.exports, 'MODELO', {
    enumerable: true,
    get() { return backend().MODELO || etiquetaBackend(); },
});

module.exports.esquema = Prompt.esquema;
module.exports.formatoDe = Prompt.formatoDe;
module.exports.instrucciones = Prompt.instrucciones;
module.exports.describeCola = Prompt.describeCola;
module.exports.generaPlan = generaPlan;
module.exports.disponible = disponible;
module.exports.hayCredenciales = hayCredenciales;
module.exports.idBackend = idBackend;
module.exports.etiquetaBackend = etiquetaBackend;
module.exports.BACKENDS = BACKENDS;
