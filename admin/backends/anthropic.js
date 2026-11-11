/**
 * ============================================================
 *  BACKEND: CLAUDE (API DE ANTHROPIC)
 *
 *  El motor por defecto. Habla con la API de verdad, con salida forzada
 *  por esquema y respaldo automatico si el modelo declina.
 *
 *  El contrato que cumple -y que tiene que cumplir cualquier otro
 *  backend- es `generaPlan(...)` devolviendo siempre
 *  `{ok:true, plan, modelo, uso}` o `{ok:false, tipo, razon}`, nunca
 *  lanzando; y `disponible()`/`hayCredenciales()` para el aviso de la
 *  pantalla. Quien llama (admin/ia.js) no sabe ni le importa que motor
 *  hay detras.
 * ============================================================
 */

const Anthropic = require('@anthropic-ai/sdk');
const Prompt = require('../prompt.js');

const MODELO = 'claude-opus-5';

const Cliente = Anthropic.default || Anthropic;


/**
 * Pide el plan. `cliente` se puede inyectar -los bancos lo sustituyen por
 * uno falso-; si no, se crea uno con las credenciales del entorno.
 *
 * Nunca lanza: devuelve {ok:false, tipo, razon} con un motivo que se
 * pueda enseñar tal cual en pantalla.
 */
async function generaPlan({ idea, catalogo, cola, ahora, cliente }) {
    const texto = String(idea || '').trim();
    if (!texto) return { ok: false, tipo: 'entrada', razon: 'Escribe una idea.' };
    if (texto.length > 4000) return { ok: false, tipo: 'entrada', razon: 'La idea es demasiado larga (máximo 4.000 caracteres).' };
    if (!catalogo) return { ok: false, tipo: 'catalogo', razon: 'No hay catálogo del mundo: arranca el servidor del juego una vez para que lo genere.' };

    let formato;
    try {
        formato = Prompt.formatoDe(catalogo);
    } catch (e) {
        return { ok: false, tipo: 'catalogo', razon: e.message };
    }

    let c = cliente;
    if (!c) {
        try {
            c = new Cliente();
        } catch (e) {
            return { ok: false, tipo: 'credenciales', razon: textoCredenciales() };
        }
    }

    let respuesta;
    try {
        // `create` y no `parse`: con `parse`, una respuesta rechazada o
        // cortada revienta al intentar leerse como JSON antes de que se
        // pueda mirar por que se paro. Aqui se mira primero el motivo y
        // luego se parsea con el mismo formato.
        respuesta = await c.beta.messages.create({
            model: MODELO,
            max_tokens: 16000,
            // Si el modelo declina por politica, la API reintenta con el
            // modelo de respaldo que toque dentro de la misma llamada.
            betas: ['server-side-fallback-2026-07-01'],
            fallbacks: 'default',
            system: [{ type: 'text', text: Prompt.instrucciones(catalogo), cache_control: { type: 'ephemeral' } }],
            // Solo {type, schema}: la funcion `parse` es de este lado.
            output_config: { format: { type: formato.type, schema: formato.schema } },
            messages: [{
                role: 'user',
                content: 'Eventos que ya hay en el mundo:\n' + Prompt.describeCola(cola || { programados: [], enCurso: [] }, ahora)
                    + '\n\nIdea del administrador:\n' + texto,
            }],
        });
    } catch (e) {
        return errorDeApi(e);
    }

    if (respuesta.stop_reason === 'refusal') {
        const d = respuesta.stop_details || {};
        return { ok: false, tipo: 'rechazo', razon: 'El modelo no ha querido desarrollar esta idea'
            + (d.explanation ? ': ' + d.explanation : '.') };
    }
    if (respuesta.stop_reason === 'max_tokens') {
        return { ok: false, tipo: 'formato', razon: 'La respuesta se cortó por larga. Prueba con una idea más acotada.' };
    }
    const bloque = (respuesta.content || []).find((b) => b.type === 'text');
    if (!bloque) return { ok: false, tipo: 'formato', razon: 'El modelo no devolvió ningún plan.' };

    let plan;
    try {
        plan = formato.parse(bloque.text);
    } catch (e) {
        return { ok: false, tipo: 'formato', razon: 'El plan no cumple el formato: ' + e.message };
    }
    return {
        ok: true,
        plan: plan,
        modelo: respuesta.model,
        uso: respuesta.usage ? {
            entrada: respuesta.usage.input_tokens,
            salida: respuesta.usage.output_tokens,
            cache: respuesta.usage.cache_read_input_tokens || 0,
        } : null,
    };
}


function textoCredenciales() {
    return 'No hay credenciales de Claude. Define ANTHROPIC_API_KEY antes de arrancar la app '
        + '(o inicia sesión con `ant auth login`). Mientras tanto puedes crear eventos a mano.';
}


function errorDeApi(e) {
    if (e instanceof Cliente.AuthenticationError) {
        return { ok: false, tipo: 'credenciales', razon: 'La clave de Claude no es válida. ' + textoCredenciales() };
    }
    if (e instanceof Cliente.PermissionDeniedError) {
        return { ok: false, tipo: 'credenciales', razon: 'La clave no tiene permiso para este modelo (' + MODELO + ').' };
    }
    if (e instanceof Cliente.RateLimitError) {
        return { ok: false, tipo: 'api', razon: 'Demasiadas peticiones seguidas. Espera un momento y vuelve a probar.' };
    }
    if (e instanceof Cliente.BadRequestError) {
        return { ok: false, tipo: 'api', razon: 'La API rechazó la petición: ' + e.message };
    }
    if (e instanceof Cliente.APIConnectionError) {
        return { ok: false, tipo: 'api', razon: 'No se pudo conectar con la API de Claude. ¿Hay conexión a internet?' };
    }
    if (e instanceof Cliente.APIError) {
        return { ok: false, tipo: 'api', razon: 'Error de la API (' + e.status + '): ' + e.message };
    }
    // El constructor sin credenciales tambien acaba aqui en algunas
    // versiones del SDK: el error se lanza al hacer la peticion.
    if (/auth|api.?key|credential/i.test(String(e && e.message))) {
        return { ok: false, tipo: 'credenciales', razon: textoCredenciales() };
    }
    return { ok: false, tipo: 'api', razon: 'Error inesperado: ' + (e && e.message) };
}


/** Si parece haber credenciales. Sincrono: no hay red que consultar. */
function hayCredenciales() {
    if (process.env.ANTHROPIC_API_KEY || process.env.ANTHROPIC_AUTH_TOKEN) return true;
    try {
        const os = require('os');
        const fs = require('fs');
        const path = require('path');
        return fs.existsSync(path.join(os.homedir(), '.config', 'anthropic'));
    } catch (e) {
        return false;
    }
}


/** Version async del mismo chequeo, para que el dispatcher trate a todos los backends igual. */
async function disponible() {
    return hayCredenciales();
}


module.exports = {
    id: 'anthropic',
    etiqueta: 'Claude',
    MODELO,
    generaPlan,
    hayCredenciales,
    disponible,
};
