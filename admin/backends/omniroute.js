/**
 * ============================================================
 *  BACKEND: OMNIROUTE (ROUTER LOCAL COMPATIBLE CON OPENAI)
 *
 *  El motor por defecto. Habla con un OmniRoute que ya este corriendo en
 *  esta maquina por su API compatible con OpenAI
 *  (`/v1/chat/completions`), y es el router el que decide a que
 *  proveedor de verdad se manda la peticion. Asi el mando no necesita
 *  ninguna clave de Anthropic.
 *
 *  Configuracion, todo por variable de entorno:
 *
 *    OMNIROUTE_URL         http://localhost:20128/v1 por defecto.
 *    OMNIROUTE_API_KEY     La clave que da el panel de OmniRoute. Opcional:
 *                          en local el router deja chatear sin ella (solo
 *                          la pide para listar modelos), pero si se
 *                          activa la autenticacion hace falta.
 *    OMNIROUTE_MODEL       El modelo (o combo) tal como lo nombra
 *                          OmniRoute. auto/best-free por defecto.
 *    OMNIROUTE_TEMPERATURE 0.3 por defecto.
 *    OMNIROUTE_MAX_TOKENS  16000 por defecto.
 *    OMNIROUTE_TIMEOUT_MS  300000 (5 min) por defecto.
 *
 *  Se pide salida por esquema (`response_format: json_schema`), pero no
 *  todos los proveedores que hay detras del router la respetan igual: por
 *  eso la respuesta se limpia de vallas de Markdown antes de parsearla, y
 *  el plan pasa despues por el mismo `formato.parse` (zod) que con
 *  cualquier otro motor.
 * ============================================================
 */

const Prompt = require('../prompt.js');

const URL_POR_DEFECTO = 'http://localhost:20128/v1';
const MODELO_POR_DEFECTO = 'auto/best-free';


function config() {
    return {
        url: (process.env.OMNIROUTE_URL || URL_POR_DEFECTO).replace(/\/+$/, ''),
        clave: process.env.OMNIROUTE_API_KEY || '',
        modelo: process.env.OMNIROUTE_MODEL || MODELO_POR_DEFECTO,
        temperatura: Number(process.env.OMNIROUTE_TEMPERATURE || 0.3),
        maxTokens: Math.max(256, Number(process.env.OMNIROUTE_MAX_TOKENS || 16000)),
        timeoutMs: Math.max(5000, Number(process.env.OMNIROUTE_TIMEOUT_MS || 300000)),
    };
}


function cabeceras(cfg) {
    const h = { 'Content-Type': 'application/json' };
    if (cfg.clave) h.Authorization = 'Bearer ' + cfg.clave;
    return h;
}


/**
 * Pide el plan. `peticion` es la funcion tipo `fetch` a usar -los bancos
 * la sustituyen por una falsa-; por defecto es el `fetch` global de Node.
 *
 * Nunca lanza: mismo contrato que los demas backends.
 */
async function generaPlan({ idea, catalogo, cola, ahora, peticion }) {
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

    const cfg = config();
    const pide = peticion || fetch;

    if (!cfg.modelo) {
        const lista = await modelos(pide, cfg);
        return { ok: false, tipo: 'credenciales', razon: 'Falta OMNIROUTE_MODEL: define qué modelo de OmniRoute usar'
            + (lista.length ? ' (disponibles: ' + lista.slice(0, 20).join(', ') + ')' : '') + '.' };
    }

    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), cfg.timeoutMs);

    let res;
    try {
        res = await pide(cfg.url + '/chat/completions', {
            method: 'POST',
            headers: cabeceras(cfg),
            signal: controlador.signal,
            body: JSON.stringify({
                model: cfg.modelo,
                max_tokens: cfg.maxTokens,
                temperature: cfg.temperatura,
                stream: false,
                response_format: { type: 'json_schema', json_schema: { name: 'plan', strict: true, schema: formato.schema } },
                messages: [
                    { role: 'system', content: Prompt.instrucciones(catalogo)
                        + '\n\nResponde SOLO con el objeto JSON del plan, sin texto alrededor ni bloques de código.' },
                    {
                        role: 'user',
                        content: 'Eventos que ya hay en el mundo:\n' + Prompt.describeCola(cola || { programados: [], enCurso: [] }, ahora)
                            + '\n\nIdea del administrador:\n' + texto,
                    },
                ],
            }),
        });
    } catch (e) {
        return errorDeRed(e, cfg);
    } finally {
        clearTimeout(plazo);
    }

    if (!res.ok) {
        let detalle = '';
        try {
            const cuerpo = await res.json();
            detalle = (cuerpo.error && cuerpo.error.message) || JSON.stringify(cuerpo).slice(0, 300);
        } catch (e) {
            try { detalle = (await res.text()).slice(0, 300); } catch (e2) { /* nada que enseñar */ }
        }
        if (res.status === 401 || res.status === 403) {
            return { ok: false, tipo: 'credenciales', razon: 'OmniRoute rechazó la clave (' + res.status + '). '
                + 'Revisa OMNIROUTE_API_KEY. Detalle: ' + detalle };
        }
        return { ok: false, tipo: 'api', razon: 'OmniRoute contestó ' + res.status + ': ' + (detalle || res.statusText) };
    }

    let cuerpo;
    try {
        cuerpo = await res.json();
    } catch (e) {
        return { ok: false, tipo: 'formato', razon: 'La respuesta de OmniRoute no es JSON válido: ' + e.message };
    }

    const eleccion = (cuerpo.choices || [])[0];
    if (!eleccion) return { ok: false, tipo: 'formato', razon: 'OmniRoute no devolvió ninguna respuesta.' };

    if (eleccion.finish_reason === 'length') {
        return { ok: false, tipo: 'formato', razon: 'La respuesta se cortó por larga. Sube OMNIROUTE_MAX_TOKENS '
            + '(ahora ' + cfg.maxTokens + ') o prueba con una idea más acotada.' };
    }
    const mensaje = eleccion.message || {};
    if (mensaje.refusal) {
        return { ok: false, tipo: 'rechazo', razon: 'El modelo no ha querido desarrollar esta idea: ' + mensaje.refusal };
    }

    const contenido = limpia(mensaje.content);
    if (!contenido) return { ok: false, tipo: 'formato', razon: 'El modelo no devolvió ningún plan.' };

    let plan;
    try {
        plan = formato.parse(contenido);
    } catch (e) {
        return { ok: false, tipo: 'formato', razon: 'El plan no cumple el formato: ' + e.message };
    }

    return {
        ok: true,
        plan: plan,
        modelo: cuerpo.model || cfg.modelo,
        uso: cuerpo.usage ? {
            entrada: cuerpo.usage.prompt_tokens || 0,
            salida: cuerpo.usage.completion_tokens || 0,
            cache: (cuerpo.usage.prompt_tokens_details && cuerpo.usage.prompt_tokens_details.cached_tokens) || 0,
        } : null,
    };
}


/** El contenido como texto, sin vallas ```json ni texto antes/despues del objeto. */
function limpia(contenido) {
    let t = Array.isArray(contenido)
        ? contenido.map((p) => (p && (p.text || '')) || '').join('')
        : String(contenido || '');
    t = t.trim();
    const valla = t.match(/^```(?:json)?\s*([\s\S]*?)\s*```$/i);
    if (valla) t = valla[1].trim();
    if (!t.startsWith('{')) {
        const a = t.indexOf('{');
        const b = t.lastIndexOf('}');
        if (a >= 0 && b > a) t = t.slice(a, b + 1);
    }
    return t;
}


/** Ids de los modelos que ofrece el router; lista vacia si no se puede preguntar. */
async function modelos(pide, cfg) {
    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), 3000);
    try {
        const res = await pide(cfg.url + '/models', { headers: cabeceras(cfg), signal: controlador.signal });
        if (!res.ok) return [];
        const cuerpo = await res.json();
        return (cuerpo.data || []).map((m) => m.id).filter(Boolean);
    } catch (e) {
        return [];
    } finally {
        clearTimeout(plazo);
    }
}


function errorDeRed(e, cfg) {
    if (e && e.name === 'AbortError') {
        return { ok: false, tipo: 'api', razon: 'OmniRoute no ha contestado en ' + Math.round(cfg.timeoutMs / 1000)
            + ' s. Sube OMNIROUTE_TIMEOUT_MS o prueba con una idea más corta.' };
    }
    const causa = e && e.cause;
    if (causa && (causa.code === 'ECONNREFUSED' || causa.code === 'ENOTFOUND')) {
        return { ok: false, tipo: 'credenciales', razon: 'No hay ningún OmniRoute escuchando en ' + cfg.url
            + '. Arráncalo o cambia OMNIROUTE_URL.' };
    }
    return { ok: false, tipo: 'api', razon: 'No se pudo hablar con ' + cfg.url + ': ' + (e && e.message) };
}


/**
 * Si el router contesta AHORA MISMO y hay modelo elegido. Cualquier
 * respuesta HTTP vale -sin clave, `/models` contesta 401 aunque el chat
 * funcione-: lo que se mira es que haya alguien escuchando.
 */
async function disponible(peticion) {
    const cfg = config();
    if (!cfg.modelo) return false;
    const pide = peticion || fetch;
    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), 2000);
    try {
        const res = await pide(cfg.url + '/models', { headers: cabeceras(cfg), signal: controlador.signal });
        return res.ok || res.status === 401 || res.status === 403;
    } catch (e) {
        return false;
    } finally {
        clearTimeout(plazo);
    }
}


/** Sincrono, sin red: solo dice si hay modelo elegido. */
function hayCredenciales() {
    return !!config().modelo;
}


module.exports = {
    id: 'omniroute',
    etiqueta: 'OmniRoute',
    get MODELO() { return config().modelo; },
    config,
    generaPlan,
    disponible,
    hayCredenciales,
};
