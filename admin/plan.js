/**
 * ============================================================
 *  PLANES DE EVENTOS
 *
 *  Un PLAN es lo que sale de una idea: un titulo, lo que se entendio, lo
 *  que no se puede hacer, y una linea de tiempo de eventos contados en
 *  MINUTOS DESDE EL INICIO. Lo escribe la IA o el administrador a mano, y
 *  es lo que se edita en pantalla.
 *
 *  Una CARTA es lo que se deja en el buzon del servidor: el mismo evento
 *  con su hora absoluta, su sistema y su id.
 *
 *  Aqui no hay red ni IA: son funciones puras, y la vista previa llama a
 *  `Buzon.admite` -la misma funcion que usa el servidor al leer la carta-
 *  con el mismo catalogo del mundo. Lo que esta pantalla dice que va a
 *  entrar es lo que entra. Banco: admin/tests/plan.js.
 * ============================================================
 */

const Buzon = require('../server/buzon.js');
const Eventos = require('../server/eventos.js');

const MIN = 60 * 1000;
// Una idea son unas pocas consecuencias encadenadas. Mas que esto ya no es
// un suceso, es una temporada, y la IA repitiendo lo mismo en bucle se
// parece mucho a una temporada.
const MAX_EVENTOS_POR_PLAN = 8;


/** Todas las ciudades en las que se puede programar algo, con su sistema. */
function ciudadesAdmitidas(catalogo) {
    const out = [];
    for (const sys of (catalogo && catalogo.sistemas) || []) {
        if (!sys.admite) continue;
        for (const p of sys.planetas) {
            for (const c of p.ciudades) {
                out.push({ id: c.id, nombre: c.nombre, rol: c.rol, sistema: sys.id, planeta: p.nombre });
            }
        }
    }
    return out;
}


/** Un id de campaña legible: se ve en los archivos y en los registros. */
function nuevaCampana(ahora) {
    const d = new Date(ahora);
    const dos = (n) => String(n).padStart(2, '0');
    return 'camp_' + d.getFullYear() + dos(d.getMonth() + 1) + dos(d.getDate())
        + '_' + dos(d.getHours()) + dos(d.getMinutes())
        + '_' + Math.random().toString(36).slice(2, 6);
}


function limpiaClave(s, i) {
    const c = String(s || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '')
        .replace(/[^a-z0-9]+/g, '_').replace(/^_+|_+$/g, '').slice(0, 16);
    return c || ('ev' + i);
}


/**
 * De un plan a las cartas del buzon.
 *
 * Los numeros que no aplican a un tipo -la mena de una escasez, las
 * facciones de un hallazgo- no se mandan: asi el servidor pone lo suyo en
 * vez de un cero que alguien dejo en el formulario.
 */
function aCartas(plan, inicioMs, catalogo, campana) {
    const ciudades = ciudadesAdmitidas(catalogo);
    const eventos = (plan && Array.isArray(plan.eventos)) ? plan.eventos.slice(0, MAX_EVENTOS_POR_PLAN) : [];
    return eventos.map((e, i) => {
        const ciudad = ciudades.find((c) => c.id === e.ciudadId);
        const carta = {
            id: (campana + '_' + (i + 1) + '_' + limpiaClave(e.clave || e.tipo, i)).slice(0, 64),
            campana: campana,
            tipo: e.tipo,
            sistema: ciudad ? ciudad.sistema : String(e.sistema || ''),
            ciudadId: e.ciudadId,
            recurso: e.recurso,
            inicio: Math.round(Number(inicioMs) + Math.max(0, Number(e.minutosDesdeInicio) || 0) * MIN),
            titulo: e.titulo || '',
            texto: e.texto || '',
        };
        if (Number(e.duracionMin) > 0) carta.duracionEfectoMs = Math.round(Number(e.duracionMin) * MIN);
        if (Number(e.recuperacionMin) > 0) carta.duracionRecuperacionMs = Math.round(Number(e.recuperacionMin) * MIN);
        if (e.tipo === 'descubrimiento') {
            carta.cuantos = e.cuantos;
            carta.mena = e.mena;
            carta.impacto = e.impacto;
        } else if (e.tipo === 'escasez') {
            carta.volumen = e.volumen;
            carta.impacto = e.impacto;
        } else if (e.tipo === 'batalla') {
            carta.cuantos = e.cuantos;
            carta.bandoA = e.bandoA;
            carta.faccionA = e.faccionA;
            carta.faccionB = e.faccionB;
            // Se manda para que, si la IA le puso impacto, el servidor lo
            // diga en los ajustes en vez de callarselo.
            if (Number(e.impacto)) carta.impacto = e.impacto;
        }
        return carta;
    });
}


/**
 * Lo que pasaria si se mandase el plan ahora.
 *
 * Cada evento se admite contra la cola del mundo MAS los eventos del plan
 * que ya se han admitido antes que el: dos eventos del mismo plan no
 * pueden repetir id, y el tope de programados cuenta los de este plan.
 */
function previsualiza(plan, inicioMs, ahora, catalogo, listaActual, campana) {
    const camp = campana || nuevaCampana(ahora);
    const cartas = aCartas(plan, inicioMs, catalogo, camp);
    const lista = (listaActual || []).slice();
    const filas = [];
    for (const carta of cartas) {
        const r = Buzon.admite(carta, ahora, { catalogo, lista });
        if (r.ok) lista.push(r.evento);
        filas.push({
            carta: carta,
            ok: r.ok,
            razon: r.razon || '',
            ajustes: r.ajustes || [],
            evento: r.ok ? {
                id: r.evento.id,
                inicio: r.evento.inicio,
                finEfecto: r.evento.finEfecto,
                finRecuperacion: r.evento.finRecuperacion,
                ciudad: r.evento.ciudadNombre,
                impacto: r.evento.impacto,
                cuantos: r.evento.cuantos,
                volumen: r.evento.volumen,
            } : null,
        });
    }
    const avisos = [];
    const total = (plan && Array.isArray(plan.eventos)) ? plan.eventos.length : 0;
    if (total > MAX_EVENTOS_POR_PLAN) {
        avisos.push('El plan trae ' + total + ' eventos; solo se mandan los ' + MAX_EVENTOS_POR_PLAN + ' primeros.');
    }
    if (filas.length === 0) avisos.push('El plan no tiene ningún evento.');
    return {
        campana: camp,
        filas: filas,
        avisos: avisos,
        todoOk: filas.length > 0 && filas.every((f) => f.ok),
    };
}


/**
 * La cola del mundo contada para una persona: que esta programado, que
 * esta pasando y que termino hace poco. Sale de eventos.json, que el
 * servidor escribe y aqui solo se lee.
 */
function resumenCola(eventos, ahora) {
    const fila = (ev) => ({
        id: ev.id,
        tipo: ev.tipo,
        titulo: ev.titulo || '',
        texto: ev.texto,
        ciudad: ev.ciudadNombre,
        recurso: ev.recurso,
        faccionA: ev.faccionA || '',
        faccionB: ev.faccionB || '',
        origen: ev.origen || 'sorteo',
        campana: ev.campana || '',
        inicio: ev.inicio,
        finEfecto: ev.finEfecto,
        finRecuperacion: ev.finRecuperacion,
        anunciado: !!ev.anunciado,
        restante: Eventos.restante(ev),
        volumen: ev.volumen,
        fuerzaA: Eventos.fuerzaDe(ev, 'a'),
        fuerzaB: Eventos.fuerzaDe(ev, 'b'),
        resuelta: Eventos.batallaResuelta(ev),
    });
    const programados = [];
    const enCurso = [];
    const recuperando = [];
    for (const ev of eventos || []) {
        if (ahora < ev.inicio) programados.push(fila(ev));
        else if (ahora < ev.finEfecto) enCurso.push(fila(ev));
        else if (ahora < ev.finRecuperacion) recuperando.push(fila(ev));
    }
    programados.sort((a, b) => a.inicio - b.inicio);
    enCurso.sort((a, b) => a.finEfecto - b.finEfecto);
    recuperando.sort((a, b) => a.finRecuperacion - b.finRecuperacion);
    return { programados, enCurso, recuperando };
}


/** Un plan vacio con un evento de ejemplo, para empezar a mano. */
function planManual(catalogo) {
    const ciudad = ciudadesAdmitidas(catalogo)[0];
    return {
        titulo: 'Evento a mano',
        resumen: '',
        limitaciones: [],
        eventos: [eventoVacio(catalogo, ciudad ? ciudad.id : '')],
    };
}


function eventoVacio(catalogo, ciudadId) {
    return {
        clave: 'escasez',
        tipo: 'escasez',
        ciudadId: ciudadId || '',
        recurso: (catalogo && catalogo.recursos && catalogo.recursos[0]) || 'Feldespato',
        minutosDesdeInicio: 0,
        duracionMin: 0,
        recuperacionMin: 0,
        cuantos: 6,
        mena: 45,
        volumen: 600,
        impacto: 0.4,
        faccionA: '',
        faccionB: '',
        bandoA: 0,
        titulo: '',
        texto: '',
        porque: '',
    };
}


module.exports = {
    MAX_EVENTOS_POR_PLAN,
    ciudadesAdmitidas,
    nuevaCampana,
    aCartas,
    previsualiza,
    resumenCola,
    planManual,
    eventoVacio,
};
