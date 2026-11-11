/**
 * EL BACKEND DE LLAMA.CPP
 *
 *     node admin/tests/ia_llamacpp.js
 *
 * Sin red: se inyecta una funcion `peticion` con la forma de `fetch` que
 * devuelve respuestas ya escritas, con la forma exacta que dio el
 * servidor de verdad en las pruebas manuales -incluida la que se queda
 * pensando y no llega a escribir el plan-. Lo que se prueba:
 *
 *   - la peticion que se manda: URL, esquema con los enum de verdad
 *     dentro, el pensamiento apagado por defecto;
 *   - los tres fallos que se vieron probando contra el modelo real:
 *     sin servidor (ECONNREFUSED), cortado por pensar de mas, y un plan
 *     que no respeta las reglas de facciones -que no es un fallo de este
 *     backend, es lo que tiene que pasar: lo cazan las mismas reglas de
 *     `Buzon.admite` que usa el servidor-;
 *   - que el despachador (`ia.js`) elige este backend con la variable de
 *     entorno y no antes.
 */

const Buzon = require('../../server/buzon.js');
const Plan = require('../plan.js');
const LlamaCpp = require('../backends/llamacpp.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const AHORA = Date.now();
const catalogo = Buzon.construyeCatalogo(
    [{ id: 'Jita', nombre: 'Jita' }],
    [{
        id: 'p_jita', name: 'Jita Prime I', systemId: 'Jita', radius: 7000, x: 0, y: -8000, z: 0,
        cities: [{ id: 'c_ast', name: 'Astillero Gamma', role: 'astillero', nx: 0, ny: 1, nz: 0, deckRadius: 7050 }],
    }],
    AHORA);
const cola = { programados: [], enCurso: [] };

/** Un plan valido, tal y como lo devolveria el modelo si acertara. */
const PLAN_BUENO = {
    titulo: 'x', resumen: 'x', limitaciones: [],
    eventos: [{
        clave: 'ataque', tipo: 'batalla', ciudadId: 'c_ast', recurso: 'Pyroxeres',
        minutosDesdeInicio: 0, duracionMin: 0, recuperacionMin: 0,
        cuantos: 8, mena: 0, volumen: 0, impacto: 0, faccionA: 'guardia', faccionB: 'pirata', bandoA: 4,
        titulo: 't', texto: 't', porque: 'p',
    }],
};

/** Fabrica una `Response` falsa con la forma que usa este backend. */
function respuestaFalsa(cuerpo, opciones) {
    const status = (opciones && opciones.status) || 200;
    return {
        ok: status >= 200 && status < 300,
        status: status,
        statusText: (opciones && opciones.statusText) || '',
        json: async () => cuerpo,
        text: async () => JSON.stringify(cuerpo),
    };
}

/** Un `fetch` falso que apunta lo que se le pidio. */
function fetchFalso(responder) {
    const llamadas = [];
    return {
        llamadas,
        fn: async (url, opciones) => {
            llamadas.push({ url, opciones, cuerpo: opciones && opciones.body ? JSON.parse(opciones.body) : null });
            return responder(url, opciones);
        },
    };
}

function chatOk(content, extra) {
    return respuestaFalsa(Object.assign({
        model: 'C:\\modelos ai\\qwen3.8-9b-distill-uncensored-heretic-q4_k_m.gguf',
        choices: [{ finish_reason: 'stop', message: { role: 'assistant', content } }],
        usage: { prompt_tokens: 1200, completion_tokens: 300, prompt_tokens_details: { cached_tokens: 900 } },
    }, extra || {}));
}


console.log('--- La peticion que se manda ---');
{
    const f = fetchFalso(() => chatOk(JSON.stringify(PLAN_BUENO)));
    delete process.env.LLAMACPP_URL;
    delete process.env.LLAMACPP_THINKING;
    LlamaCpp.generaPlan({ idea: 'Piratas atacan el astillero', catalogo, cola, ahora: AHORA, peticion: f.fn })
        .then((r) => {
            const p = f.llamadas[0];
            comprueba('a la URL por defecto', p.url === 'http://127.0.0.1:8081/v1/chat/completions', p.url);
            comprueba('pidiendo salida por esquema', p.cuerpo.response_format.type === 'json_schema');
            comprueba('con los enum de las ciudades DE VERDAD dentro',
                p.cuerpo.response_format.json_schema.schema.properties.eventos.items.properties.ciudadId.enum.includes('c_ast'));
            comprueba('el pensamiento apagado por defecto', p.cuerpo.chat_template_kwargs.enable_thinking === false);
            comprueba('con las instrucciones como system y la idea en el ultimo mensaje',
                p.cuerpo.messages[0].role === 'system' && /Piratas atacan el astillero/.test(p.cuerpo.messages[1].content));
            comprueba('y el resultado se lee bien', r.ok === true && r.plan.eventos.length === 1, r.razon || '');
            comprueba('con el nombre corto del modelo, no la ruta entera',
                r.modelo === 'qwen3.8-9b-distill-uncensored-heretic-q4_k_m.gguf', r.modelo);
            comprueba('y el aprovechamiento de cache que informa el servidor',
                r.uso && r.uso.cache === 900, JSON.stringify(r.uso));

            console.log('');
            console.log('--- LLAMACPP_THINKING=1 lo enciende ---');
            process.env.LLAMACPP_THINKING = '1';
            const f2 = fetchFalso(() => chatOk(JSON.stringify(PLAN_BUENO)));
            return LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: f2.fn }).then(() => {
                comprueba('con la variable a 1', f2.llamadas[0].cuerpo.chat_template_kwargs.enable_thinking === true);
                delete process.env.LLAMACPP_THINKING;
                pruebaFallos();
            });
        })
        .catch((e) => { comprueba('el banco llega al final (peticion)', false, e.stack); pruebaFallos(); });
}


function pruebaFallos() {
    console.log('');
    console.log('--- El fallo que se vio probando de verdad: pensar de mas ---');
    // EXACTAMENTE la forma que devolvio el servidor real con margen corto:
    // content vacio, reasoning_content lleno, finish_reason length.
    const pensando = respuestaFalsa({
        model: 'x', choices: [{ finish_reason: 'length', message: { role: 'assistant', content: '', reasoning_content: 'Pensando...' } }],
        usage: { prompt_tokens: 10, completion_tokens: 300 },
    });
    LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: async () => pensando }).then((r) => {
        comprueba('se dice EXACTAMENTE lo que paso, no un "error de formato" generico',
            !r.ok && r.tipo === 'formato' && /agotó los tokens pensando/.test(r.razon), r.razon);

        console.log('');
        console.log('--- Sin servidor escuchando ---');
        const rechazo = Object.assign(new Error('fetch failed'), { cause: { code: 'ECONNREFUSED' } });
        return LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: async () => { throw rechazo; } });
    }).then((r) => {
        comprueba('dice que no hay servidor y donde se busco',
            !r.ok && /No hay ningún servidor.*127\.0\.0\.1:8081/.test(r.razon), r.razon);

        console.log('');
        console.log('--- Se agota el tiempo ---');
        process.env.LLAMACPP_TIMEOUT_MS = '50';
        // Un `fetch` de verdad rechaza con AbortError en cuanto se
        // cancela su señal; esta version falsa hace lo mismo, y por lo
        // demas NUNCA resuelve por su cuenta -si el backend no cortara,
        // el banco se quedaria colgado, que es justo lo que se prueba.
        const cuelga = (url, opciones) => new Promise((resolve, reject) => {
            opciones.signal.addEventListener('abort', () => {
                reject(Object.assign(new Error('The operation was aborted'), { name: 'AbortError' }));
            });
        });
        return LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: cuelga }).then((r) => {
            delete process.env.LLAMACPP_TIMEOUT_MS;
            comprueba('dice que se agoto el tiempo, no un error de red generico',
                !r.ok && /no ha contestado en/.test(r.razon), r.razon);

            console.log('');
            console.log('--- Cortado por largo, sin estar pensando ---');
            const largo = respuestaFalsa({
                model: 'x', choices: [{ finish_reason: 'length', message: { role: 'assistant', content: '{"titulo":"a' } }],
                usage: { prompt_tokens: 10, completion_tokens: 6000 },
            });
            return LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: async () => largo });
        });
    }).then((r) => {
        comprueba('sugiere subir el limite, no repite el mensaje de "pensando"',
            !r.ok && /Sube LLAMACPP_MAX_TOKENS/.test(r.razon) && !/pensando/.test(r.razon), r.razon);

        console.log('');
        console.log('--- Un plan mal formado no cuela ---');
        return LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: async () => chatOk('esto no es json') });
    }).then((r) => {
        comprueba('un JSON roto se rechaza con motivo', !r.ok && r.tipo === 'formato', r.razon);

        console.log('');
        console.log('--- El servidor contesta con un error HTTP ---');
        const error500 = respuestaFalsa({ error: { message: 'no hay slots libres' } }, { status: 503, statusText: 'Service Unavailable' });
        return LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: async () => error500 });
    }).then((r) => {
        comprueba('se enseña el codigo y el mensaje del servidor',
            !r.ok && /503/.test(r.razon) && /no hay slots libres/.test(r.razon), r.razon);

        pruebaModeloDebil();
    }).catch((e) => comprueba('el banco llega al final (fallos)', false, e.stack));
}


function pruebaModeloDebil() {
    console.log('');
    console.log('--- El otro fallo que se vio de verdad: un plan valido con una regla de dominio rota ---');
    // Exactamente lo que hizo el modelo real: JSON perfecto, pero
    // "piloto" no es hostil de "pirata" en las dos direcciones. Esto NO
    // lo cachea el backend -no tiene por que saber de facciones-, lo
    // cachea Buzon.admite, la MISMA funcion que usa el servidor.
    const planRoto = JSON.parse(JSON.stringify(PLAN_BUENO));
    planRoto.eventos[0].faccionA = 'piloto';
    LlamaCpp.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, peticion: async () => chatOk(JSON.stringify(planRoto)) })
        .then((r) => {
            comprueba('el backend lo deja pasar: no es su trabajo saber de facciones', r.ok === true, r.razon || '');
            const v = Plan.previsualiza(r.plan, AHORA + 600000, AHORA, catalogo, [], 'camp_debil');
            comprueba('pero la vista previa -las reglas de siempre- lo rechaza con motivo',
                !v.todoOk && /no se disparan entre sí/.test(v.filas[0].razon), v.filas[0].razon);

            pruebaDespachador();
        }).catch((e) => comprueba('el banco llega al final (modelo debil)', false, e.stack));
}


function pruebaDespachador() {
    console.log('');
    console.log('--- El despachador elige el backend por la variable de entorno ---');
    delete require.cache[require.resolve('../ia.js')];
    const IA = require('../ia.js');

    comprueba('sin la variable, OmniRoute', IA.idBackend() === 'omniroute');
    process.env.NAVES_IA_BACKEND = 'llamacpp';
    comprueba('con la variable a llamacpp, el local', IA.idBackend() === 'llamacpp');
    comprueba('y MODELO cambia con el', IA.MODELO !== 'claude-opus-5', IA.MODELO);
    process.env.NAVES_IA_BACKEND = 'algo-que-no-existe';
    comprueba('un valor que no reconoce vuelve a OmniRoute, no revienta', IA.idBackend() === 'omniroute');
    delete process.env.NAVES_IA_BACKEND;
    comprueba('y quitar la variable tambien vuelve a OmniRoute', IA.idBackend() === 'omniroute');

    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}
