/**
 * EL SERVIDOR LOCAL DE VERDAD, SI HAY UNO ESCUCHANDO
 *
 *     node admin/tests/ia_llamacpp_en_vivo.js
 *
 * A diferencia de todos los demas bancos de este proyecto, este NO
 * levanta su propio servidor: pregunta si hay uno de llama.cpp ya
 * arrancado en LLAMACPP_URL (127.0.0.1:8081 por defecto) y, si no lo hay,
 * se salta con un aviso -exit 0, no es un fallo del codigo, es que esta
 * maquina no tiene el modelo cargado ahora mismo-.
 *
 * Si lo hay, pide un plan de verdad y comprueba lo que NINGUN banco con
 * un `fetch` falso puede comprobar: que el modelo responde dentro de un
 * tiempo razonable, que el JSON que produce de verdad cumple el esquema,
 * y que lo que decida sobre facciones lo revisa `Buzon.admite` -la misma
 * funcion que usa el servidor del juego- antes de dar el plan por bueno.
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
        cities: [
            { id: 'c_ast', name: 'Astillero Gamma', role: 'astillero', nx: 0, ny: 1, nz: 0, deckRadius: 7050 },
            { id: 'c_ref', name: 'Refinería Beta', role: 'refineria', nx: 1, ny: 0, nz: 0, deckRadius: 7020 },
        ],
    }],
    AHORA);

async function main() {
    console.log('--- ¿Hay un servidor de verdad? ---');
    const arriba = await LlamaCpp.disponible();
    if (!arriba) {
        console.log('  --   sin servidor en ' + LlamaCpp.config().url + '; se salta el banco (no es un fallo)');
        process.exit(0);
    }
    comprueba('LlamaCpp.disponible() lo confirma', arriba);

    console.log('');
    console.log('--- Un plan de verdad ---');
    const t0 = Date.now();
    const r = await LlamaCpp.generaPlan({
        idea: 'Una banda pirata ataca la Refinería Beta; mientras dura el combate no llega Feldespato.',
        catalogo,
        cola: { programados: [], enCurso: [] },
        ahora: AHORA,
    });
    const segundos = Math.round((Date.now() - t0) / 1000);
    console.log('       tardó ' + segundos + ' s');

    comprueba('responde algo, ok o no', typeof r.ok === 'boolean');
    if (!r.ok) {
        comprueba('el banco llega al final aunque el modelo falle', false,
            'tipo=' + r.tipo + ' razon=' + r.razon + ' -- revisa LLAMACPP_THINKING/LLAMACPP_MAX_TOKENS');
    } else {
        comprueba('trae al menos un evento', r.plan.eventos.length >= 1, r.plan.eventos.length + ' eventos');
        comprueba('responde en menos de diez minutos', segundos < 600, segundos + ' s');
        comprueba('dice que modelo ha sido', !!r.modelo, r.modelo);

        // Lo que NINGUN fetch falso puede probar: que las reglas de
        // verdad -las del servidor del juego- aceptan o rechazan cada
        // evento con motivo, sea cual sea el acierto del modelo.
        const v = Plan.previsualiza(r.plan, AHORA + 15 * 60000, AHORA, catalogo, [], 'camp_en_vivo');
        console.log('');
        console.log('       plan: ' + JSON.stringify(r.plan.titulo));
        for (const f of v.filas) {
            console.log('       ' + (f.ok ? 'OK ' : 'MAL') + ' ' + f.carta.tipo + ' en ' + f.carta.ciudadId
                + (f.ok ? '' : ' -> ' + f.razon));
        }
        comprueba('cada evento tiene un veredicto claro de Buzon.admite, acierte o no el modelo',
            v.filas.every((f) => typeof f.ok === 'boolean' && (f.ok || f.razon)));
    }

    console.log('');
    console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
    process.exit(fallos === 0 ? 0 : 1);
}

main().catch((e) => {
    console.log('  MAL  el banco llega al final   ' + e.stack);
    process.exit(1);
});
