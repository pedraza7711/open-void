/**
 * LA APP DE ADMINISTRACION
 *
 *     node admin/tests/plan.js
 *
 * Sin red y sin gastar un token: la IA se sustituye por un cliente falso
 * que devuelve respuestas con la forma exacta de la API. Lo que se prueba:
 *
 *   - que un plan se convierte en cartas con la hora, el sistema y los
 *     campos que tocan a cada tipo;
 *   - que la vista previa dice LO MISMO que dira el servidor, porque llama
 *     a la misma funcion con el mismo catalogo;
 *   - que la IA se usa bien: el esquema, las enumeraciones del mundo, y
 *     que un rechazo, un corte o una clave mala se cuentan con un motivo
 *     legible en vez de reventar;
 *   - que la app HTTP no manda nada a medias y no acepta peticiones sin
 *     su cabecera.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
const http = require('http');

process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_admin_'));
process.env.ANTHROPIC_API_KEY = process.env.ANTHROPIC_API_KEY || '';

// Este banco prueba el backend de Claude con un cliente falso; el motor
// por defecto ahora es OmniRoute, asi que se elige a mano.
process.env.NAVES_IA_BACKEND = 'anthropic';

const Buzon = require('../../server/buzon.js');
const Plan = require('../plan.js');
const IA = require('../ia.js');
const App = require('../app.js');
const Anthropic = require('@anthropic-ai/sdk');
const Cliente = Anthropic.default || Anthropic;

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const AHORA = Date.now();
const MIN = 60000;

const catalogo = Buzon.construyeCatalogo(
    [{ id: 'Jita', nombre: 'Jita' }, { id: 'Aura_Prime', nombre: 'Aura Prime' }],
    [
        {
            id: 'p_jita', name: 'Jita Prime I', systemId: 'Jita', radius: 7000, x: 0, y: -8000, z: 0,
            cities: [
                { id: 'c_ast', name: 'Astillero Gamma', role: 'astillero', nx: 0, ny: 1, nz: 0, deckRadius: 7050 },
                { id: 'c_pue', name: 'Puerto Delta', role: 'puerto', nx: 1, ny: 0, nz: 0, deckRadius: 7020 },
            ],
        },
        {
            id: 'p_aura', name: 'Aura IV', systemId: 'Aura_Prime', radius: 7000, x: 0, y: 0, z: 0,
            cities: [{ id: 'c_aura', name: 'Refinería Aura', role: 'refineria', nx: 0, ny: 0, nz: 1, deckRadius: 7000 }],
        },
    ], AHORA);
Buzon.guardaCatalogo(catalogo);

// El plan que devolveria la IA para "piratas atacan el astillero".
const PLAN = {
    titulo: 'Asalto al astillero',
    resumen: 'Una banda pirata ataca el Astillero Gamma; el combate corta la llegada de Pyroxeres.',
    limitaciones: ['El juego no puede destruir el astillero: se representa con la batalla y la escasez.'],
    eventos: [
        {
            clave: 'ataque', tipo: 'batalla', ciudadId: 'c_ast', recurso: 'Pyroxeres',
            minutosDesdeInicio: 0, duracionMin: 0, recuperacionMin: 0,
            cuantos: 8, mena: 0, volumen: 0, impacto: 0, faccionA: 'guardia', faccionB: 'pirata', bandoA: 4,
            titulo: 'Piratas sobre el astillero', texto: 'Una banda pirata abre fuego sobre el Astillero Gamma. La Guardia responde.',
            porque: 'Es el suceso de la idea.',
        },
        {
            clave: 'escasez_pyro', tipo: 'escasez', ciudadId: 'c_ast', recurso: 'Pyroxeres',
            minutosDesdeInicio: 15, duracionMin: 120, recuperacionMin: 0,
            cuantos: 0, mena: 0, volumen: 650, impacto: 0.45, faccionA: '', faccionB: '', bandoA: 0,
            titulo: 'Falta Pyroxeres', texto: 'Con el combate encima, los cargueros no llegan: el Astillero Gamma paga el Pyroxeres muy por encima de lo normal.',
            porque: 'Consecuencia de la batalla: la ruta de cargueros está cortada.',
        },
    ],
};


console.log('--- De plan a cartas ---');
{
    const inicio = AHORA + 10 * MIN;
    const cartas = Plan.aCartas(PLAN, inicio, catalogo, 'camp_t');
    comprueba('una carta por evento', cartas.length === 2);
    comprueba('con la hora absoluta que toca', cartas[0].inicio === inicio && cartas[1].inicio === inicio + 15 * MIN);
    comprueba('el sistema sale de la ciudad, no se lo inventa nadie', cartas[0].sistema === 'Jita');
    comprueba('ids unicos y con la campaña dentro', cartas[0].id !== cartas[1].id && cartas[0].id.startsWith('camp_t_'), cartas.map((c) => c.id).join(', '));
    comprueba('la duracion 0 no se manda: el servidor pone la habitual', cartas[0].duracionEfectoMs === undefined);
    comprueba('la que viene se manda en ms', cartas[1].duracionEfectoMs === 120 * MIN);
    comprueba('una escasez no lleva facciones ni rocas', cartas[1].faccionA === undefined && cartas[1].cuantos === undefined);
    comprueba('una batalla no lleva volumen', cartas[0].volumen === undefined && cartas[0].faccionB === 'pirata');
}


console.log('');
console.log('--- La vista previa dice lo que dira el servidor ---');
{
    const inicio = AHORA + 10 * MIN;
    const v = Plan.previsualiza(PLAN, inicio, AHORA, catalogo, [], 'camp_v');
    comprueba('un plan bien hecho entra entero', v.todoOk === true, v.filas.map((f) => f.ok ? 'ok' : f.razon).join(' | '));
    // Lo que importa: para cada carta, el servidor contestaria lo mismo.
    let igual = true;
    const lista = [];
    for (const f of v.filas) {
        const r = Buzon.admite(f.carta, AHORA, { catalogo, lista });
        if (r.ok) lista.push(r.evento);
        if (r.ok !== f.ok || JSON.stringify(r.ajustes || []) !== JSON.stringify(f.ajustes)) igual = false;
        if (r.ok && (r.evento.x !== undefined) && f.evento && r.evento.inicio !== f.evento.inicio) igual = false;
    }
    comprueba('carta a carta, el mismo veredicto y los mismos ajustes que el servidor', igual);

    const malo = JSON.parse(JSON.stringify(PLAN));
    malo.eventos[0].faccionB = 'civil';
    const v2 = Plan.previsualiza(malo, inicio, AHORA, catalogo, [], 'camp_v2');
    comprueba('si un evento no entra, se ve cual y por que',
        v2.todoOk === false && v2.filas[0].ok === false && /no llevan armas/.test(v2.filas[0].razon), v2.filas[0].razon);
    comprueba('y el resto sigue diciendo lo suyo', v2.filas[1].ok === true);

    const repetido = Plan.previsualiza(PLAN, inicio, AHORA, catalogo, [], 'camp_v');
    const yaEnElMundo = repetido.filas.map((f) => Buzon.admite(f.carta, AHORA, { catalogo, lista: [] }).evento);
    const otraVez = Plan.previsualiza(PLAN, inicio, AHORA, catalogo, yaEnElMundo, 'camp_v');
    comprueba('mandar dos veces la misma campaña se detecta antes de mandar',
        otraVez.todoOk === false && /Ya hay/.test(otraVez.filas[0].razon), otraVez.filas[0].razon);

    const largo = { eventos: new Array(Plan.MAX_EVENTOS_POR_PLAN + 3).fill(0).map(() => Object.assign({}, PLAN.eventos[1])) };
    const v3 = Plan.previsualiza(largo, inicio, AHORA, catalogo, [], 'camp_l');
    comprueba('un plan con demasiados eventos se recorta y se avisa',
        v3.filas.length === Plan.MAX_EVENTOS_POR_PLAN && v3.avisos.length === 1, v3.avisos.join(''));
}


console.log('');
console.log('--- Lo que se le pide a la IA ---');
{
    const instr = IA.instrucciones(catalogo);
    comprueba('las instrucciones nombran las ciudades por su id', instr.includes('c_ast') && instr.includes('Astillero Gamma'));
    comprueba('y no ofrecen las de un sistema que no admite eventos', !instr.includes('c_aura'));
    comprueba('pero dicen que existe y que no se puede', instr.includes('Todavía no admiten eventos: Aura Prime'));
    comprueba('los topes salen del catalogo, no escritos a mano', instr.includes('hasta -' + catalogo.limites.maxImpacto));
    comprueba('avisan de que una batalla no tiene ganador conocido', /nadie sabe quién ganará/.test(instr));

    const fmt = IA.formatoDe(catalogo);
    const props = fmt.schema.properties.eventos.items.properties;
    // Lo que se comprueba es el ENUM EN EL ESQUEMA QUE VIAJA, no que los
    // ids aparezcan en algun sitio del texto. Con el helper del SDK
    // aparecian -dentro de la descripcion- y la API no restringia nada.
    comprueba('el esquema que viaja RESTRINGE las ciudades con enum',
        Array.isArray(props.ciudadId.enum) && props.ciudadId.enum.includes('c_ast') && !props.ciudadId.enum.includes('c_aura'),
        JSON.stringify(props.ciudadId));
    comprueba('y solo facciones armadas', props.faccionA.enum.includes('pirata') && !props.faccionA.enum.includes('civil'));
    comprueba('y los tipos y minerales tambien son enum', Array.isArray(props.tipo.enum) && Array.isArray(props.recurso.enum));
    comprueba('en la forma estricta: sin propiedades de mas y todo obligatorio',
        fmt.schema.additionalProperties === false && fmt.schema.properties.eventos.items.additionalProperties === false
        && fmt.schema.properties.eventos.items.required.length === Object.keys(props).length);
    comprueba('sin claves que la API no entiende', !JSON.stringify(fmt.schema).includes('$schema'));
    comprueba('el plan de ejemplo cumple el esquema', (() => { try { fmt.parse(JSON.stringify(PLAN)); return true; } catch (e) { return false; } })());
    const inventado = JSON.parse(JSON.stringify(PLAN));
    inventado.eventos[0].ciudadId = 'c_atlantida';
    comprueba('y uno con una ciudad inventada no', (() => { try { fmt.parse(JSON.stringify(inventado)); return false; } catch (e) { return true; } })());
}


/** Un cliente falso con la forma de la API. Apunta lo que se le pidio. */
function falso(respuesta, error) {
    const pedidos = [];
    return {
        pedidos,
        beta: {
            messages: {
                create: async (params) => {
                    pedidos.push(params);
                    if (error) throw error;
                    return respuesta;
                },
            },
        },
    };
}

function respuestaApi(extra) {
    return Object.assign({
        id: 'msg_x', type: 'message', role: 'assistant', model: IA.MODELO,
        stop_reason: 'end_turn', stop_details: null,
        content: [{ type: 'text', text: JSON.stringify(PLAN) }],
        usage: { input_tokens: 3000, output_tokens: 900, cache_read_input_tokens: 0 },
    }, extra || {});
}


async function pruebaIA() {
    console.log('');
    console.log('--- La llamada a la IA ---');
    const cola = { programados: [], enCurso: [{ tipo: 'escasez', recurso: 'Veldspar', ciudad: 'Puerto Delta', inicio: AHORA - MIN, finEfecto: AHORA + 60 * MIN }] };

    const c = falso(respuestaApi());
    const r = await IA.generaPlan({ idea: 'Piratas atacan el astillero', catalogo, cola, ahora: AHORA, cliente: c });
    comprueba('una respuesta buena da un plan', r.ok === true && r.plan.eventos.length === 2, r.razon || '');
    const p = c.pedidos[0] || {};
    comprueba('con el modelo que toca', p.model === 'claude-opus-5', p.model);
    comprueba('con salida estructurada', p.output_config && p.output_config.format && p.output_config.format.type === 'json_schema');
    comprueba('y los enum llegan de verdad a la peticion',
        JSON.stringify(p.output_config.format.schema).includes('"enum":["descubrimiento"'));
    comprueba('con respaldo por si el modelo declina', p.fallbacks === 'default' && (p.betas || []).includes('server-side-fallback-2026-07-01'));
    comprueba('con las instrucciones en cache', p.system && p.system[0].cache_control && p.system[0].cache_control.type === 'ephemeral');
    comprueba('sin parametros que este modelo rechaza', p.temperature === undefined && !(p.thinking && p.thinking.budget_tokens));
    const mensaje = p.messages && p.messages[0].content;
    comprueba('y le cuenta lo que ya esta pasando en el mundo', /escasez de Veldspar en Puerto Delta/.test(mensaje), '');
    // El formato viaja por la red: la funcion `parse` no puede formar parte
    // de lo que se manda, y JSON.stringify la quita.
    comprueba('lo que se manda es JSON puro', !JSON.stringify(p).includes('"parse"'));

    const rechazo = await IA.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA,
        cliente: falso(respuestaApi({ stop_reason: 'refusal', stop_details: { type: 'refusal', category: null, explanation: 'no' }, content: [{ type: 'text', text: '{"tit' }] })) });
    comprueba('un rechazo se cuenta, no revienta', !rechazo.ok && rechazo.tipo === 'rechazo', rechazo.razon);

    const cortada = await IA.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA,
        cliente: falso(respuestaApi({ stop_reason: 'max_tokens', content: [{ type: 'text', text: '{"titulo":"a' }] })) });
    comprueba('una respuesta cortada tambien', !cortada.ok && /cortó/.test(cortada.razon), cortada.razon);

    const basura = await IA.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA,
        cliente: falso(respuestaApi({ content: [{ type: 'text', text: '{"titulo": 3}' }] })) });
    comprueba('un plan que no cumple el esquema se rechaza con motivo', !basura.ok && basura.tipo === 'formato', basura.razon.slice(0, 60));

    const errAuth = new Cliente.AuthenticationError(401, { type: 'error', error: { type: 'authentication_error', message: 'invalid x-api-key' } }, 'invalid x-api-key', new Headers());
    const auth = await IA.generaPlan({ idea: 'x', catalogo, cola, ahora: AHORA, cliente: falso(null, errAuth) });
    comprueba('una clave mala dice que es la clave', !auth.ok && auth.tipo === 'credenciales', auth.razon.slice(0, 50));

    const vacia = await IA.generaPlan({ idea: '   ', catalogo, cola, ahora: AHORA, cliente: falso(respuestaApi()) });
    comprueba('sin idea no se llama a nadie', !vacia.ok && vacia.tipo === 'entrada');

    const sinCat = await IA.generaPlan({ idea: 'x', catalogo: null, cola, ahora: AHORA, cliente: falso(respuestaApi()) });
    comprueba('sin catalogo se dice que hay que arrancar el juego', !sinCat.ok && /arranca el servidor/.test(sinCat.razon));
}


function pide(puerto, metodo, ruta, cuerpo, cabeceras) {
    return new Promise((resolve, reject) => {
        const datos = cuerpo === undefined ? null : JSON.stringify(cuerpo);
        const req = http.request({
            host: '127.0.0.1', port: puerto, method: metodo, path: ruta,
            headers: Object.assign(datos ? { 'Content-Type': 'application/json' } : {}, cabeceras || {}),
        }, (res) => {
            let t = '';
            res.on('data', (d) => { t += d; });
            res.on('end', () => {
                let j = null;
                try { j = JSON.parse(t); } catch (e) { /* html */ }
                resolve({ codigo: res.statusCode, json: j, texto: t, tipo: res.headers['content-type'] });
            });
        });
        req.on('error', reject);
        if (datos) req.write(datos);
        req.end();
    });
}


async function pruebaHttp() {
    console.log('');
    console.log('--- La app por HTTP ---');
    const srv = App.crea();
    await new Promise((r) => srv.listen(0, '127.0.0.1', r));
    const puerto = srv.address().port;
    const H = { 'X-Naves-Admin': '1' };
    try {
        const pag = await pide(puerto, 'GET', '/');
        comprueba('sirve la pagina', pag.codigo === 200 && /Mando de eventos/.test(pag.texto));
        const fuera = await pide(puerto, 'GET', '/../server/data/players.json');
        comprueba('y no deja salir de su carpeta', fuera.codigo === 403 || fuera.codigo === 404, String(fuera.codigo));

        const est = await pide(puerto, 'GET', '/api/estado');
        comprueba('el estado trae el catalogo y la cola', est.codigo === 200 && est.json.catalogo && est.json.cola.programados);

        const sinCab = await pide(puerto, 'POST', '/api/envia', { plan: PLAN, inicio: AHORA + 10 * MIN });
        comprueba('sin su cabecera no se manda nada', sinCab.codigo === 403 && Buzon.lee().length === 0);

        const malo = JSON.parse(JSON.stringify(PLAN));
        malo.eventos[1].ciudadId = 'c_aura';
        const aMedias = await pide(puerto, 'POST', '/api/envia', { plan: malo, inicio: AHORA + 10 * MIN }, H);
        comprueba('si un evento no entra, no se manda NINGUNO', aMedias.codigo === 409 && Buzon.lee().length === 0, aMedias.json && aMedias.json.razon);

        const bien = await pide(puerto, 'POST', '/api/envia', { plan: PLAN, inicio: AHORA + 10 * MIN }, H);
        const cartas = Buzon.lee();
        comprueba('un plan bueno deja una carta por evento', bien.codigo === 200 && cartas.length === 2, cartas.map((c) => c.nombre).join(', '));
        comprueba('y lo que hay en las cartas es lo que vio la vista previa',
            cartas.every((c) => bien.json.vista.filas.some((f) => f.carta.id === c.contenido.id)));
        // El servidor del juego las leeria asi:
        const lista = [];
        const veredictos = cartas.map((c) => {
            const r = Buzon.admite(c.contenido, Date.now(), { catalogo, lista });
            if (r.ok) lista.push(r.evento);
            return r.ok;
        });
        comprueba('y el servidor las aceptaria todas', veredictos.every(Boolean));

        const anula = await pide(puerto, 'POST', '/api/anula', { campana: bien.json.campana }, H);
        const carta = Buzon.lee().find((c) => c.contenido.accion === 'anular');
        comprueba('anular deja su carta', anula.codigo === 200 && carta && carta.contenido.campana === bien.json.campana);

        const sinIA = await pide(puerto, 'POST', '/api/idea', { idea: 'algo' }, H);
        comprueba('sin credenciales la IA falla con un motivo legible, no con un 500',
            sinIA.codigo === 502 && sinIA.json && sinIA.json.tipo === 'credenciales', sinIA.json && sinIA.json.razon.slice(0, 60));
    } finally {
        srv.close();
    }
}


(async () => {
    try {
        await pruebaIA();
        // La prueba HTTP sin credenciales solo tiene sentido si de verdad
        // no hay: con una clave puesta llamaria a la API.
        if (!process.env.ANTHROPIC_API_KEY && !process.env.ANTHROPIC_AUTH_TOKEN) {
            await pruebaHttp();
        } else {
            console.log('\n  (se salta la prueba HTTP: hay credenciales y llamaria a la API)');
        }
    } catch (e) {
        comprueba('el banco llega al final', false, e.stack);
    }
    fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true });
    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
})();
