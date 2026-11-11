/**
 * ============================================================
 *  BACKEND: SERVIDOR LOCAL DE LLAMA.CPP
 *
 *  Habla con un `llama-server` que ya este corriendo en esta maquina, por
 *  su API compatible con OpenAI (`/v1/chat/completions`). No hace falta
 *  ninguna clave: hace falta que el servidor este arriba.
 *
 *  Configuracion, todo por variable de entorno porque esto es local a
 *  cada maquina y no tiene sentido en un archivo versionado:
 *
 *    LLAMACPP_URL          http://127.0.0.1:8081 por defecto. NO 8080: ese
 *                          es el puerto del juego, y en Windows un bind
 *                          especifico a 127.0.0.1 le roba las conexiones
 *                          al bind comodin (`::`) del servidor de Node.
 *                          Se vio en vivo: el cliente de Godot conectaba
 *                          a un llama-server puesto sin querer en el
 *                          8080 y recibia un 415 en vez del juego.
 *    LLAMACPP_MODEL        Solo para las etiquetas; llama-server sirve un
 *                          unico modelo y ese campo no elige nada.
 *    LLAMACPP_THINKING     '1' para dejar pensar al modelo. Por defecto
 *                          NO: ver el porque abajo.
 *    LLAMACPP_TEMPERATURE  0.3 por defecto: menos variedad, mas apego al
 *                          esquema y a las reglas de facciones.
 *    LLAMACPP_MAX_TOKENS   6000 por defecto.
 *    LLAMACPP_TIMEOUT_MS   360000 (6 min) por defecto.
 *
 *  POR QUE EL PENSAMIENTO VIENE APAGADO. Se probo en vivo contra un Qwen3
 *  de 9B con razonamiento: con 300 tokens de margen se quedaba entero
 *  "pensando" en voz alta sin escribir una sola letra de la respuesta, y
 *  la unica salida era subir el limite y esperar -mas lento y mas caro en
 *  tiempo, sin que el razonamiento ayudase a rellenar mejor un esquema que
 *  la gramatica ya obliga a cumplir-. `chat_template_kwargs:
 *  {enable_thinking:false}` es un campo que entienden las plantillas de
 *  chat de Qwen3; en un modelo que no lo reconozca, se ignora sin mas.
 *
 *  POR QUE HAY QUE SEGUIR MIRANDO LA VISTA PREVIA CON LUPA. El mismo
 *  modelo, con el esquema real del plan, devolvio JSON perfectamente
 *  valido -pero eligio una batalla entre dos facciones que no se disparan
 *  en los dos sentidos, y el buzon la rechazo. Un modelo de este tamaño se
 *  equivoca en reglas de dominio que un modelo grande no se saltaria. Eso
 *  no se arregla desde aqui: se arregla en que `Buzon.admite` es la MISMA
 *  funcion para la vista previa y para el servidor, asi que el error se ve
 *  en pantalla con su motivo antes de mandar nada, lo escriba quien lo
 *  escriba.
 * ============================================================
 */

const Prompt = require('../prompt.js');

const URL_POR_DEFECTO = 'http://127.0.0.1:8081';


function config() {
    return {
        url: (process.env.LLAMACPP_URL || URL_POR_DEFECTO).replace(/\/+$/, ''),
        etiquetaModelo: process.env.LLAMACPP_MODEL || '',
        pensar: /^(1|true|si|sí)$/i.test(String(process.env.LLAMACPP_THINKING || '')),
        temperatura: Number(process.env.LLAMACPP_TEMPERATURE || 0.3),
        maxTokens: Math.max(256, Number(process.env.LLAMACPP_MAX_TOKENS || 6000)),
        timeoutMs: Math.max(5000, Number(process.env.LLAMACPP_TIMEOUT_MS || 360000)),
    };
}


/**
 * Pide el plan. `peticion` es la funcion tipo `fetch` a usar -los bancos
 * la sustituyen por una falsa-; por defecto es el `fetch` global de Node.
 *
 * Nunca lanza: mismo contrato que el backend de Anthropic.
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
    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), cfg.timeoutMs);

    let res;
    try {
        res = await pide(cfg.url + '/v1/chat/completions', {
            method: 'POST',
            headers: { 'Content-Type': 'application/json' },
            signal: controlador.signal,
            body: JSON.stringify({
                model: cfg.etiquetaModelo || 'local',
                max_tokens: cfg.maxTokens,
                temperature: cfg.temperatura,
                // Especifico de las plantillas de Qwen3; un modelo que no
                // lo entienda simplemente lo ignora.
                chat_template_kwargs: { enable_thinking: cfg.pensar },
                response_format: { type: 'json_schema', json_schema: { name: 'plan', schema: formato.schema } },
                messages: [
                    { role: 'system', content: Prompt.instrucciones(catalogo) },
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
        if (res.status === 400 && /json_schema|response_format|grammar/i.test(detalle)) {
            return { ok: false, tipo: 'catalogo', razon: 'Este servidor de llama.cpp no acepta salida forzada por esquema '
                + '(response_format json_schema). Hace falta una versión de llama-server que lo soporte. Detalle: ' + detalle };
        }
        return { ok: false, tipo: 'api', razon: 'El servidor local contestó ' + res.status + ': ' + (detalle || res.statusText) };
    }

    let cuerpo;
    try {
        cuerpo = await res.json();
    } catch (e) {
        return { ok: false, tipo: 'formato', razon: 'La respuesta del servidor local no es JSON válido: ' + e.message };
    }

    const eleccion = (cuerpo.choices || [])[0];
    if (!eleccion) return { ok: false, tipo: 'formato', razon: 'El servidor local no devolvió ninguna respuesta.' };

    if (eleccion.finish_reason === 'length') {
        const mensaje = eleccion.message || {};
        if (!mensaje.content && mensaje.reasoning_content) {
            // Es EXACTAMENTE el fallo que se vio en las pruebas: el
            // modelo gasto todo el margen pensando y no llego a escribir
            // el plan. Se dice tal cual, con la solucion a mano.
            return { ok: false, tipo: 'formato', razon: 'El modelo agotó los tokens pensando y no llegó a escribir el plan. '
                + 'Sube LLAMACPP_MAX_TOKENS (ahora ' + cfg.maxTokens + ') o desactiva el pensamiento (no definas LLAMACPP_THINKING).' };
        }
        return { ok: false, tipo: 'formato', razon: 'La respuesta se cortó por larga. Sube LLAMACPP_MAX_TOKENS '
            + '(ahora ' + cfg.maxTokens + ') o prueba con una idea más acotada.' };
    }

    const contenido = eleccion.message && eleccion.message.content;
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
        modelo: cfg.etiquetaModelo || nombreCorto(cuerpo.model) || 'local',
        uso: cuerpo.usage ? {
            entrada: cuerpo.usage.prompt_tokens || 0,
            salida: cuerpo.usage.completion_tokens || 0,
            cache: (cuerpo.usage.prompt_tokens_details && cuerpo.usage.prompt_tokens_details.cached_tokens) || 0,
        } : null,
    };
}


function nombreCorto(ruta) {
    if (!ruta) return '';
    const partes = String(ruta).replace(/\\/g, '/').split('/');
    return partes[partes.length - 1] || String(ruta);
}


function errorDeRed(e, cfg) {
    if (e && e.name === 'AbortError') {
        return { ok: false, tipo: 'api', razon: 'El modelo local no ha contestado en ' + Math.round(cfg.timeoutMs / 1000)
            + ' s. Sube LLAMACPP_TIMEOUT_MS o prueba con una idea más corta.' };
    }
    const causa = e && e.cause;
    if (causa && (causa.code === 'ECONNREFUSED' || causa.code === 'ENOTFOUND')) {
        return { ok: false, tipo: 'credenciales', razon: 'No hay ningún servidor de llama.cpp escuchando en ' + cfg.url
            + '. Arráncalo (llama-server ...) o cambia LLAMACPP_URL.' };
    }
    return { ok: false, tipo: 'api', razon: 'No se pudo hablar con ' + cfg.url + ': ' + (e && e.message) };
}


/**
 * Si hay un servidor respondiendo AHORA MISMO. A diferencia de una clave
 * de API, esto solo se sabe preguntando: por eso es async y por eso el
 * chequeo de verdad vive aqui y no en una version sincrona que tendria
 * que adivinar.
 */
async function disponible(peticion) {
    const cfg = config();
    const pide = peticion || fetch;
    const controlador = new AbortController();
    const plazo = setTimeout(() => controlador.abort(), 2000);
    try {
        const res = await pide(cfg.url + '/health', { signal: controlador.signal });
        return res.ok;
    } catch (e) {
        return false;
    } finally {
        clearTimeout(plazo);
    }
}


/**
 * Version sincrona para sitios que no pueden esperar a una red -el aviso
 * de arranque por consola-. No comprueba nada de verdad: solo dice si
 * este backend esta elegido, que es toda la certeza que se puede dar sin
 * preguntarle a nadie.
 */
function hayCredenciales() {
    return true;
}


module.exports = {
    id: 'llamacpp',
    etiqueta: 'Local (llama.cpp)',
    config,
    generaPlan,
    disponible,
    hayCredenciales,
};
