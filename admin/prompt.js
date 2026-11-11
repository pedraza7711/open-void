/**
 * ============================================================
 *  EL ESQUEMA Y LAS INSTRUCCIONES, SIN ATARLOS A NINGUN MOTOR
 *
 *  Lo que hace falta para pedirle un plan a CUALQUIER modelo: el esquema
 *  que fuerza la forma de la respuesta y el texto que le explica las
 *  reglas del juego. Nada de aqui sabe que existe Claude ni llama.cpp -
 *  eso lo decide admin/ia.js, que elige el backend y llama a estas
 *  funciones desde el que toque.
 *
 *  Vivia dentro de ia.js cuando solo habia un motor. Se separo al añadir
 *  el segundo: el prompt y el esquema son el mismo trabajo lo sirva quien
 *  lo sirva, y duplicarlo es como acaban desincronizandose las reglas.
 * ============================================================
 */

const { z } = require('zod');
const Plan = require('./plan.js');


/**
 * El esquema del plan. Sale del catalogo para que las enumeraciones sean
 * las del mundo de ahora mismo.
 *
 * Todos los campos son obligatorios, tambien los que no aplican a un tipo
 * -las facciones de una escasez-, con un valor neutro. Es mas facil de
 * cumplir para el modelo y mas facil de leer despues que una mezcla de
 * opcionales y nulos.
 */
function esquema(catalogo) {
    const ciudades = Plan.ciudadesAdmitidas(catalogo).map((c) => c.id);
    const facciones = catalogo.facciones.filter((f) => f.combate).map((f) => f.id);
    if (ciudades.length === 0) throw new Error('El catálogo no tiene ninguna ciudad que admita eventos.');
    return z.object({
        titulo: z.string().describe('Nombre corto de la campaña, para la lista del administrador.'),
        resumen: z.string().describe('Qué has entendido de la idea y cómo la traduces, en dos o tres frases.'),
        limitaciones: z.array(z.string()).describe('Partes de la idea que el juego no puede hacer hoy y qué se ha hecho en su lugar. Vacío si todo cabe.'),
        eventos: z.array(z.object({
            clave: z.string().describe('Nombre corto en minúsculas, sin espacios: "ataque", "escasez_pyro".'),
            tipo: z.enum(catalogo.tipos),
            ciudadId: z.enum(ciudades),
            recurso: z.enum(catalogo.recursos),
            minutosDesdeInicio: z.number().describe('Cuándo empieza, en minutos desde el inicio de la campaña. El primero suele ser 0.'),
            duracionMin: z.number().describe('Minutos que dura el efecto. 0 = la duración habitual de ese tipo.'),
            recuperacionMin: z.number().describe('Minutos que tarda el precio en volver a su sitio al acabar. 0 = la habitual.'),
            cuantos: z.number().describe('Rocas del hallazgo o naves de la batalla. 0 en una escasez.'),
            mena: z.number().describe('Mineral por roca en un hallazgo. 0 en los demás.'),
            volumen: z.number().describe('Déficit en unidades de una escasez. 0 en los demás.'),
            impacto: z.number().describe('Cambio de precio: negativo en un hallazgo, positivo en una escasez, 0 en una batalla.'),
            faccionA: z.enum(['', ...facciones]).describe('Primer bando de una batalla; vacío en los demás.'),
            faccionB: z.enum(['', ...facciones]).describe('Segundo bando de una batalla; vacío en los demás.'),
            bandoA: z.number().describe('Naves del primer bando en una batalla; 0 en los demás.'),
            titulo: z.string().describe('Titular corto.'),
            texto: z.string().describe('La noticia que leen los pilotos, en español, de 240 caracteres como mucho.'),
            porque: z.string().describe('Para el administrador: por qué este evento, y de cuál de los anteriores es consecuencia.'),
        })),
    });
}


/**
 * El formato que se manda al modelo: JSON Schema estricto con las
 * enumeraciones dentro, y un `parse` que valida con zod.
 *
 * NO se usa `zodOutputFormat` del SDK de Anthropic aqui -este modulo no
 * depende de el a proposito, porque llama.cpp no lo tiene- y tampoco
 * conviene: ese helper pasa el esquema por un transformador que no
 * reconoce `enum` y lo convierte en texto dentro de la descripcion. Con
 * eso la API recibia `ciudadId: string` con la lista de ids como
 * sugerencia, y la promesa de que la IA no puede inventarse una ciudad no
 * se cumplia. Se vio mirando lo que de verdad se mandaba. Aqui se genera
 * el JSON Schema con zod directamente, que ya sale en la forma estricta
 * que piden tanto Anthropic como llama.cpp.
 */
function formatoDe(catalogo) {
    const zesq = esquema(catalogo);
    const schema = z.toJSONSchema(zesq, { reused: 'inline' });
    delete schema.$schema;
    return {
        type: 'json_schema',
        schema: schema,
        parse(texto) {
            let bruto;
            try {
                bruto = JSON.parse(texto);
            } catch (e) {
                throw new Error('no es JSON (' + e.message + ')');
            }
            const r = zesq.safeParse(bruto);
            if (!r.success) {
                throw new Error(r.error.issues.slice(0, 4)
                    .map((i) => i.path.join('.') + ': ' + i.message).join('; '));
            }
            return r.data;
        },
    };
}


function minutos(ms) {
    return Math.round(ms / 60000);
}


/**
 * Las instrucciones. Todo lo que dicen de las mecanicas esta sacado del
 * codigo del servidor; si una mecanica cambia, este texto tiene que
 * cambiar con ella, y por eso los numeros salen del catalogo y no van
 * escritos a mano.
 */
function instrucciones(catalogo) {
    const L = catalogo.limites;
    const D = catalogo.duraciones;
    const ciudades = Plan.ciudadesAdmitidas(catalogo);
    const rol = (id) => (catalogo.roles.find((r) => r.id === id) || {});
    const lineasCiudad = ciudades.map((c) => '- ' + c.id + ' — ' + c.nombre + ' (' + (rol(c.rol).nombre || c.rol)
        + ', planeta ' + c.planeta + ', sistema ' + c.sistema + '): ' + (rol(c.rol).descripcion || ''));
    const lineasFaccion = catalogo.facciones.map((f) => '- ' + f.id + ' — ' + f.nombre
        + (f.combate ? ', armada' : ', desarmada')
        + (f.hostiles.length ? '; dispara a: ' + f.hostiles.join(', ') : '; no dispara a nadie'));
    const noAdmiten = catalogo.sistemas.filter((s) => !s.admite).map((s) => s.nombre);

    return [
        'Eres el diseñador narrativo de un MMO de naves espaciales con economía de minería. Un administrador te da una idea general y tú la conviertes en un plan de eventos que el servidor del juego ejecutará a su hora.',
        '',
        'El juego solo sabe hacer TRES tipos de evento. Todo plan se compone únicamente con ellos; las consecuencias de una idea se expresan como eventos posteriores en la línea de tiempo.',
        '',
        '1. descubrimiento — aparece una veta: `cuantos` rocas (1-' + L.maxAsteroides + ') con `mena` unidades de `recurso` cada una (' + L.minMena + '-' + L.maxMena + '; lo normal son 30-60), en órbita alta del planeta, cerca de la ciudad. El precio de ese mineral BAJA en esa ciudad (`impacto` negativo, hasta -' + L.maxImpacto + '). Mineros NPC salen a por ella y compiten con los jugadores: la veta se agota de verdad. Duración habitual ' + minutos(D.descubrimiento.efectoMs) + ' min y ' + minutos(D.descubrimiento.recuperacionMs) + ' min de recuperación del precio.',
        '2. escasez — a la ciudad le falta `recurso`: paga más por él (`impacto` positivo, hasta +' + L.maxImpacto + '). `volumen` es el déficit en unidades (lo normal 500-700; una bodega de jugador son unas 20). La escasez se cierra cuando jugadores y cargueros NPC entregan esa cantidad; el precio vuelve durante la recuperación. No aparece nada en el espacio. Habitual ' + minutos(D.escasez.efectoMs) + ' min y ' + minutos(D.escasez.recuperacionMs) + ' min.',
        '3. batalla — `cuantos` naves (2-' + L.maxAsteroides + ') combaten SOBRE la ciudad: `bandoA` son de `faccionA` y el resto de `faccionB`. Las DOS facciones tienen que dispararse ENTRE SI, en los dos sentidos: mira la lista de abajo y comprueba que cada una aparece en la lista "dispara a" de la otra antes de elegirlas -una pareja donde solo una dispara a la otra no es una batalla valida y el servidor la rechazará-. Dura hasta que un bando cae entero (unos cinco minutos con naves parejas) o vence el plazo (habitual ' + minutos(D.batalla.efectoMs) + ' min). Consecuencias reales: mientras dura, los cargueros civiles no cruzan la zona, así que una escasez en esa ciudad NO se cubre y se alarga; cada nave caída deja restos minables de `recurso`. Una batalla no mueve precios por sí sola: `impacto` 0. Cuando programas la batalla nadie sabe quién ganará: no escribas textos posteriores que den por hecho un vencedor.',
        '',
        'Ciudades donde se puede programar (usa el id):',
        ...lineasCiudad,
        noAdmiten.length ? ('Todavía no admiten eventos: ' + noAdmiten.join(', ') + '. Si la idea ocurre allí, trasládala a una ciudad admitida y dilo en limitaciones.') : '',
        '',
        'Minerales: ' + catalogo.recursos.join(', ') + '.',
        '',
        'Facciones (usa el id, no el nombre, en faccionA/faccionB):',
        ...lineasFaccion,
        '',
        'Tiempo: `minutosDesdeInicio` cuenta desde el inicio de la campaña, que decide el administrador. Encadena causa y efecto con retrasos creíbles (una batalla y, 10-30 minutos después, la escasez que provoca). Duración 0 = la habitual de su tipo; la duración máxima de efecto es ' + minutos(L.maxEfectoMs) + ' min.',
        '',
        'Lo que el juego NO puede hacer hoy, entre otras cosas: crear facciones, naves o ciudades nuevas; destruir o conquistar ciudades; dar créditos, misiones o recompensas a jugadores; condicionar un evento al resultado de otro; eventos en sistemas no admitidos; cambios permanentes. Si la idea lo pide, haz la aproximación más honesta con los tres tipos y explícalo en `limitaciones`. No escondas una limitación dentro de un texto bonito.',
        '',
        'Textos: español de España, estilo de teletipo del mundo del juego, nombrando la ciudad. Máximo ' + L.maxTexto + ' caracteres. No prometas en el texto nada que el evento no haga.',
        '',
        'Entre 1 y ' + Plan.MAX_EVENTOS_POR_PLAN + ' eventos. Prefiere pocos eventos bien encadenados a muchos sueltos. En `porque` explica al administrador cada decisión.',
        '',
        'Responde SOLO con el JSON del plan. Nada de explicación antes o después, nada de razonamiento en el texto de la respuesta.',
    ].filter((l) => l !== null).join('\n');
}


/** La cola actual, para que el plan no choque con lo que ya esta pasando. */
function describeCola(cola, ahora) {
    const lineas = [];
    const f = (e) => {
        const cuando = e.inicio > ahora
            ? 'empieza en ' + minutos(e.inicio - ahora) + ' min'
            : 'en curso, acaba en ' + Math.max(0, minutos(e.finEfecto - ahora)) + ' min';
        return '- ' + e.tipo + ' de ' + e.recurso + ' en ' + e.ciudad
            + (e.tipo === 'batalla' ? ' (' + e.faccionA + ' contra ' + e.faccionB + ')' : '') + ', ' + cuando;
    };
    for (const e of cola.programados) lineas.push(f(e));
    for (const e of cola.enCurso) lineas.push(f(e));
    return lineas.length ? lineas.join('\n') : '(no hay eventos en curso ni programados)';
}


module.exports = {
    esquema,
    formatoDe,
    minutos,
    instrucciones,
    describeCola,
};
