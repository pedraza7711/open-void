/**
 * ============================================================
 *  BUZON DE EVENTOS
 *
 *  Por donde entran al mundo los eventos que escribe alguien de fuera: la
 *  app de administracion, o cualquier herramienta que sepa dejar un JSON
 *  en una carpeta. El servidor mira la carpeta cada pocos segundos, admite
 *  o rechaza cada archivo y lo archiva con la respuesta.
 *
 *  POR QUE UNA CARPETA Y NO ESCRIBIR EN eventos.json.
 *
 *  Porque eventos.json tiene un dueño, que es el servidor, y lo reescribe
 *  cada vez que se mueve un libro de cuentas. Si otro proceso escribe en
 *  el, gana el ultimo en escribir. Ya se pago una vez: se sembro una
 *  batalla a mano con el servidor en marcha, y el servidor la borro al
 *  guardar su propia copia medio segundo despues. Con un buzon hay un solo
 *  escritor del archivo del mundo, y quien propone solo deja cartas.
 *
 *  Y cada carta recibe respuesta: se mueve a `aceptados/` o `rechazados/`
 *  con el motivo dentro. La app de administracion no tiene que adivinar
 *  que paso con su evento.
 *
 *  LAS REGLAS DE ADMISION VIVEN AQUI Y LAS USAN LOS DOS LADOS. La vista
 *  previa de la app llama a `admite()` con el mismo catalogo del mundo que
 *  usa el servidor, asi que lo que la app enseña como "entraria asi" es lo
 *  que el servidor va a hacer. Si cada lado tuviera sus reglas, un dia la
 *  app diria que si y el servidor que no.
 *
 *  Funciones puras salvo las de archivo, que van al final. Banco:
 *  server/tests/buzon.js y server/tests/buzon_en_juego.js.
 * ============================================================
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const Eventos = require('./eventos.js');
const Facciones = require('./facciones.js');
const Economy = require('./economy.js');

const { DATA } = require('./rutas.js');

const DIR = path.join(DATA, 'buzon');
const ACEPTADOS = path.join(DIR, 'aceptados');
const RECHAZADOS = path.join(DIR, 'rechazados');
const CATALOGO = path.join(DATA, 'mundo.json');

// Como mucho con esta antelacion. Mas alla, un evento es una promesa que
// nadie va a recordar haber hecho, y el mundo habra cambiado para cuando
// llegue.
const MAX_ANTELACION_MS = 14 * 24 * 60 * 60 * 1000;
// Un evento que llega con la hora ya pasada se admite si es por poco -la
// app lo mando "ahora" y el servidor lo leyo cinco segundos despues- y se
// rechaza si es por mucho: empezarlo tarde seria enseñar un titular de
// algo que se suponia que ya habia pasado.
const TOLERANCIA_PASADO_MS = 2 * 60 * 1000;
// Tope de programados a la vez. Una idea puede traer tres o cuatro
// consecuencias; cuarenta es una semana entera de campañas, no un fallo
// de la IA repitiendo lo mismo en bucle.
const MAX_PROGRAMADOS = 40;
// Donde funciona el mundo entero: la flota civil -la que pela una veta o
// cubre una escasez- y las zonas de peligro de una batalla trabajan en
// cualquier sistema con un planeta poblado. Antes eran solo Jita: Amamake
// y Rens no tenian ni planeta ni ciudades, asi que un evento alli se
// habria creado pero nadie lo habria consumido, y una batalla no habria
// cortado ninguna ruta -habria sido decorado-. Con los cuatro sistemas
// poblados y `peligrosPara`/`Flota.actualiza` mirando cada uno por su
// cuenta, ya no hace falta la lista: cualquier sistema del catalogo vale.
const SISTEMAS_ADMITIDOS = null;


// ------------------------------------------------------------
//  El catalogo del mundo
// ------------------------------------------------------------

/**
 * Lo que un autor de eventos necesita saber del mundo: que sitios hay,
 * que minerales, que facciones y que topes. Lo escribe el servidor al
 * arrancar, desde los planetas que acaba de crear, y lo lee la app. No se
 * copia a mano en ningun sitio.
 *
 * `planetas` es lo que devuelve el servidor: entidades con `cities`.
 */
function construyeCatalogo(sistemas, planetas, ahora) {
    const out = {
        version: 1,
        generado: ahora,
        tipos: Eventos.TIPOS.slice(),
        recursos: Economy.ORE_TYPES.slice(),
        facciones: Object.keys(Facciones.FACCIONES).map((id) => {
            const f = Facciones.FACCIONES[id];
            return {
                id: id,
                nombre: f.nombre,
                combate: !!f.combate,
                hostiles: (f.hostiles || []).slice(),
            };
        }),
        roles: Object.keys(Economy.CITY_ROLES).map((id) => {
            const r = Economy.CITY_ROLES[id];
            return { id: id, nombre: r.label, descripcion: r.blurb };
        }),
        limites: {
            maxAsteroides: Eventos.MAX_ASTEROIDES,
            minMena: Eventos.MIN_MENA,
            maxMena: Eventos.MAX_MENA,
            maxImpacto: Eventos.MAX_IMPACTO,
            minEfectoMs: Eventos.MIN_EFECTO_MS,
            maxEfectoMs: Eventos.MAX_EFECTO_MS,
            maxRecuperacionMs: Eventos.MAX_RECUPERACION_MS,
            maxTexto: Eventos.MAX_TEXTO,
            maxVolumen: Eventos.MAX_VOLUMEN,
            maxAntelacionMs: MAX_ANTELACION_MS,
            maxProgramados: MAX_PROGRAMADOS,
        },
        duraciones: {
            descubrimiento: { efectoMs: (Ajustes.valor('ev_hallazgo_h') * 3600000), recuperacionMs: (Ajustes.valor('ev_hallazgo_recup_h') * 3600000) },
            escasez: { efectoMs: (Ajustes.valor('ev_escasez_h') * 3600000), recuperacionMs: (Ajustes.valor('ev_escasez_recup_h') * 3600000) },
            batalla: { efectoMs: (Ajustes.valor('ev_batalla_min') * 60000), recuperacionMs: (Ajustes.valor('ev_batalla_recup_min') * 60000) },
        },
        sistemas: [],
    };
    for (const sys of sistemas) {
        const suyo = {
            id: sys.id,
            nombre: sys.nombre,
            admite: !SISTEMAS_ADMITIDOS || SISTEMAS_ADMITIDOS.includes(sys.id),
            planetas: [],
        };
        for (const p of planetas) {
            if (p.systemId !== sys.id || !p.cities || p.cities.length === 0) continue;
            suyo.planetas.push({
                id: p.id,
                nombre: p.name,
                radio: p.radius || 7000,
                centro: { x: p.x, y: p.y, z: p.z },
                ciudades: p.cities.map((c) => ({
                    id: c.id,
                    nombre: c.name,
                    rol: c.role || '',
                    nx: c.nx, ny: c.ny, nz: c.nz,
                    deckRadius: c.deckRadius,
                })),
            });
        }
        out.sistemas.push(suyo);
    }
    return out;
}


/** El sitio de una ciudad, con la forma que espera `Eventos.coloca`. */
function lugarDe(catalogo, sistemaId, ciudadId) {
    const sys = (catalogo && catalogo.sistemas || []).find((s) => s.id === sistemaId);
    if (!sys) return null;
    for (const p of sys.planetas) {
        const c = p.ciudades.find((x) => x.id === ciudadId);
        if (!c) continue;
        return {
            sistema: sys,
            planeta: p,
            ciudad: c,
            contexto: { radioPlaneta: p.radio, centro: p.centro },
        };
    }
    return null;
}


// ------------------------------------------------------------
//  Admision
// ------------------------------------------------------------

/**
 * Un azar con semilla. La colocacion de un hallazgo en su orbita tira
 * dados, y la vista previa de la app y el servidor tienen que sacar los
 * mismos: el cinturon que el administrador ve en el mapa es el que va a
 * aparecer.
 */
function azarDe(semilla) {
    let s = (Math.floor(semilla) >>> 0) || 1;
    return () => {
        // xorshift32: suficiente para colocar una roca, y reproducible.
        s ^= s << 13; s >>>= 0;
        s ^= s >>> 17;
        s ^= s << 5; s >>>= 0;
        return s / 4294967296;
    };
}


/**
 * Decide si un evento propuesto entra en el mundo, y como.
 *
 * `ctx`:
 *   catalogo  - el del mundo (construyeCatalogo)
 *   lista     - los eventos que ya hay, para no duplicar y para el tope
 *
 * Devuelve el evento YA VALIDADO por `Eventos.valida`, y la lista de
 * `ajustes`: todo lo que se pidio y no se va a hacer tal cual. Un
 * impacto de 0,9 que se queda en 0,6 no es un rechazo, pero el autor
 * tiene que saberlo antes de fiarse de su evento.
 */
function admite(bruto, ahora, ctx) {
    if (!bruto || typeof bruto !== 'object' || Array.isArray(bruto)) {
        return { ok: false, razon: 'La carta no es un evento.' };
    }
    const catalogo = ctx && ctx.catalogo;
    const lista = (ctx && ctx.lista) || [];

    if (!Eventos.TIPOS.includes(bruto.tipo)) {
        return { ok: false, razon: 'Tipo de evento desconocido: "' + bruto.tipo
            + '". Los que existen: ' + Eventos.TIPOS.join(', ') + '.' };
    }

    // DONDE. Sin ciudad un evento es un titular sobre algo que no se
    // puede encontrar, y la ciudad es ademas lo que decide a quien le
    // sube o le baja el precio.
    const lugar = lugarDe(catalogo, bruto.sistema, bruto.ciudadId);
    if (!lugar) {
        return { ok: false, razon: 'No existe la ciudad "' + bruto.ciudadId
            + '" en el sistema "' + bruto.sistema + '".' };
    }
    if (!lugar.sistema.admite) {
        return { ok: false, razon: lugar.sistema.nombre + ' todavía no admite eventos: '
            + 'ni la flota civil ni las zonas de peligro funcionan allí, así que el '
            + 'evento sería decorado.' };
    }

    // CUANDO.
    const ajustes = [];
    let inicio = Number(bruto.inicio);
    if (!isFinite(inicio)) {
        inicio = ahora;
        ajustes.push('Sin hora de inicio: empieza en cuanto se lea.');
    }
    if (inicio < ahora - TOLERANCIA_PASADO_MS) {
        return { ok: false, razon: 'La hora de inicio ya ha pasado ('
            + Math.round((ahora - inicio) / 60000) + ' min). Un evento no se '
            + 'estrena tarde: el titular hablaría de algo que ya tenía que haber ocurrido.' };
    }
    if (inicio > ahora + MAX_ANTELACION_MS) {
        return { ok: false, razon: 'Demasiada antelación: como mucho '
            + Math.round(MAX_ANTELACION_MS / 86400000) + ' días.' };
    }
    if (inicio < ahora) inicio = ahora;

    // QUIEN, en una batalla. `Eventos.valida` no mira la tabla de
    // facciones a proposito -es el ejecutor-, pero aqui si hay que
    // mirarla: una batalla entre dos bandos que no se disparan no termina
    // nunca, bloquea la ruta hasta que venza el reloj y no deja restos.
    if (bruto.tipo === 'batalla') {
        const a = Facciones.FACCIONES[bruto.faccionA];
        const b = Facciones.FACCIONES[bruto.faccionB];
        if (!a || !b) {
            return { ok: false, razon: 'Facción desconocida en la batalla: "'
                + bruto.faccionA + '" contra "' + bruto.faccionB + '".' };
        }
        if (bruto.faccionA === bruto.faccionB) {
            return { ok: false, razon: 'Una batalla necesita dos facciones distintas.' };
        }
        if (!a.combate || !b.combate) {
            return { ok: false, razon: 'Los ' + (a.combate ? b.nombre : a.nombre)
                + ' no llevan armas: no pueden estar en una batalla.' };
        }
        if (!Facciones.esHostil(bruto.faccionA, bruto.faccionB)
            || !Facciones.esHostil(bruto.faccionB, bruto.faccionA)) {
            return { ok: false, razon: a.nombre + ' y ' + b.nombre + ' no se disparan '
                + 'entre sí: la batalla no terminaría nunca.' };
        }
    }
    // Una patrulla es un solo bando: no hace falta que se disparen entre
    // si -es la misma faccion-, pero si que sepan disparar a algo.
    if (bruto.tipo === 'patrulla') {
        const b = Facciones.FACCIONES[bruto.faccionB || 'pirata'];
        if (!b) {
            return { ok: false, razon: 'Facción desconocida en la patrulla: "'
                + bruto.faccionB + '".' };
        }
        if (!b.combate) {
            return { ok: false, razon: 'Los ' + b.nombre
                + ' no llevan armas: no pueden formar una patrulla.' };
        }
    }

    // QUE NO SE REPITA. Un id que ya esta en el mundo es la misma carta
    // echada dos veces -la app reintento, o alguien copio el archivo-, y
    // meterla otra vez duplicaria el evento entero.
    const id = String(bruto.id || '').slice(0, 64);
    if (!id) return { ok: false, razon: 'El evento no trae id.' };
    if (lista.some((ev) => ev.id === id)) {
        return { ok: false, razon: 'Ya hay un evento con el id "' + id + '".' };
    }
    const programados = lista.filter((ev) => ev.inicio > ahora).length;
    if (inicio > ahora && programados >= MAX_PROGRAMADOS) {
        return { ok: false, razon: 'Ya hay ' + programados + ' eventos programados, el tope es '
            + MAX_PROGRAMADOS + '.' };
    }

    const semilla = isFinite(Number(bruto.semilla))
        ? Math.floor(Number(bruto.semilla)) : hashTexto(id);
    const sitio = Eventos.coloca(bruto.tipo, lugar.ciudad, lugar.contexto, azarDe(semilla));
    const dur = duracionesPorDefecto(bruto.tipo);

    const r = Eventos.valida({
        id: id,
        tipo: bruto.tipo,
        sistema: bruto.sistema,
        planetaId: lugar.planeta.id,
        ciudadId: lugar.ciudad.id,
        ciudadNombre: lugar.ciudad.nombre,
        recurso: bruto.recurso,
        x: sitio.x, y: sitio.y, z: sitio.z,
        cuantos: bruto.cuantos,
        bandoA: bruto.bandoA,
        faccionA: bruto.faccionA,
        faccionB: bruto.faccionB,
        mena: bruto.mena,
        volumen: bruto.volumen,
        // Una batalla o una patrulla no tocan precios por decreto: su
        // efecto sale de cortar la ruta. Un socorro tampoco: es un
        // hallazgo de una sola pieza, no una veta. Si el autor les pone
        // impacto, se ignora y se dice.
        impacto: (bruto.tipo === 'batalla' || bruto.tipo === 'patrulla' || bruto.tipo === 'socorro')
            ? 0 : bruto.impacto,
        semilla: semilla,
        inicio: inicio,
        duracionEfectoMs: bruto.duracionEfectoMs === undefined ? dur.efectoMs : bruto.duracionEfectoMs,
        duracionRecuperacionMs: bruto.duracionRecuperacionMs === undefined
            ? dur.recuperacionMs : bruto.duracionRecuperacionMs,
        texto: bruto.texto,
        titulo: bruto.titulo,
        campana: bruto.campana,
        origen: 'admin',
        anunciado: false,
    }, ahora);
    if (!r.ok) return { ok: false, razon: r.razon };
    const ev = r.evento;

    if (!ev.texto) return { ok: false, razon: 'El evento no trae texto de noticia.' };
    anotaAjustes(bruto, ev, ajustes);
    return { ok: true, evento: ev, ajustes: ajustes };
}


/** Lo que se pidio y no se va a hacer tal cual, dicho en castellano. */
function anotaAjustes(bruto, ev, ajustes) {
    const num = (v) => Number(v);
    const distinto = (a, b, tol) => isFinite(num(a)) && Math.abs(num(a) - b) > (tol || 1e-9);
    const esFlota = ev.tipo === 'batalla' || ev.tipo === 'patrulla';
    const sinImpacto = esFlota || ev.tipo === 'socorro';
    if (sinImpacto && isFinite(num(bruto.impacto)) && num(bruto.impacto) !== 0) {
        const quien = ev.tipo === 'batalla' ? 'Una batalla'
            : (ev.tipo === 'patrulla' ? 'Una patrulla' : 'Un socorro');
        ajustes.push(quien + ' no mueve precios por sí solo: el impacto pedido se ignora. '
            + (esFlota ? 'Su efecto es cortar la ruta de los cargueros.'
                : 'Es un hallazgo de una sola pieza, no una veta.'));
    } else if (distinto(bruto.impacto, ev.impacto, 0.001)) {
        ajustes.push('Impacto en el precio ' + bruto.impacto + ' → ' + ev.impacto
            + ' (tope ±' + Eventos.MAX_IMPACTO + ').');
    }
    if (ev.tipo !== 'escasez' && ev.tipo !== 'convoy' && ev.tipo !== 'socorro'
        && distinto(bruto.cuantos, ev.cuantos)) {
        ajustes.push((esFlota ? 'Naves' : 'Rocas') + ' ' + bruto.cuantos
            + ' → ' + ev.cuantos + '.');
    }
    if (esFlota && distinto(bruto.mena, ev.mena)) {
        ajustes.push('En una ' + (ev.tipo === 'batalla' ? 'batalla' : 'patrulla')
            + ' la mena es el casco de cada nave: ' + ev.mena + ', no ' + bruto.mena + '.');
    } else if (ev.tipo === 'descubrimiento' && distinto(bruto.mena, ev.mena)) {
        ajustes.push('Mineral por roca ' + bruto.mena + ' → ' + ev.mena + '.');
    }
    if (ev.tipo === 'batalla' && distinto(bruto.bandoA, ev.bandoA)) {
        ajustes.push('Naves del primer bando ' + bruto.bandoA + ' → ' + ev.bandoA + '.');
    }
    if (ev.tipo === 'escasez' && distinto(bruto.volumen, ev.volumen)) {
        ajustes.push('Déficit de la ciudad ' + bruto.volumen + ' → ' + ev.volumen + ' unidades.');
    } else if (ev.tipo === 'convoy' && distinto(bruto.volumen, ev.volumen)) {
        ajustes.push('Carga del convoy ' + bruto.volumen + ' → ' + ev.volumen + ' unidades.');
    }
    const efecto = ev.finEfecto - ev.inicio;
    if (distinto(bruto.duracionEfectoMs, efecto, 1000)) {
        ajustes.push('Duración ' + minutos(bruto.duracionEfectoMs) + ' → ' + minutos(efecto) + '.');
    }
    const recup = ev.finRecuperacion - ev.finEfecto;
    if (distinto(bruto.duracionRecuperacionMs, recup, 1000)) {
        ajustes.push('Recuperación ' + minutos(bruto.duracionRecuperacionMs) + ' → '
            + minutos(recup) + '.');
    }
    if (String(bruto.texto || '').replace(/\s+/g, ' ').trim().length > ev.texto.length) {
        ajustes.push('El texto se corta a ' + Eventos.MAX_TEXTO + ' caracteres.');
    }
}


function minutos(ms) {
    const m = Math.round(Number(ms) / 60000);
    return m >= 120 ? (Math.round(m / 6) / 10) + ' h' : m + ' min';
}


function duracionesPorDefecto(tipo) {
    if (tipo === 'batalla') return { efectoMs: (Ajustes.valor('ev_batalla_min') * 60000), recuperacionMs: (Ajustes.valor('ev_batalla_recup_min') * 60000) };
    if (tipo === 'patrulla') return { efectoMs: (Ajustes.valor('ev_patrulla_min') * 60000), recuperacionMs: (Ajustes.valor('ev_patrulla_recup_min') * 60000) };
    if (tipo === 'convoy') return { efectoMs: (Ajustes.valor('ev_convoy_h') * 3600000), recuperacionMs: (Ajustes.valor('ev_convoy_recup_h') * 3600000) };
    if (tipo === 'socorro') return { efectoMs: (Ajustes.valor('ev_socorro_min') * 60000), recuperacionMs: (Ajustes.valor('ev_socorro_recup_min') * 60000) };
    if (tipo === 'escasez') return { efectoMs: (Ajustes.valor('ev_escasez_h') * 3600000), recuperacionMs: (Ajustes.valor('ev_escasez_recup_h') * 3600000) };
    return { efectoMs: (Ajustes.valor('ev_hallazgo_h') * 3600000), recuperacionMs: (Ajustes.valor('ev_hallazgo_recup_h') * 3600000) };
}


function hashTexto(s) {
    let h = 2166136261;
    for (let i = 0; i < s.length; i++) {
        h ^= s.charCodeAt(i);
        h = Math.imul(h, 16777619) >>> 0;
    }
    return h % 1000000000;
}


/**
 * Anula eventos que TODAVIA NO HAN EMPEZADO: uno por id, o todos los de
 * una campaña.
 *
 * Uno que ya empezo no se anula, y no por prudencia administrativa: es la
 * misma regla que la de las rocas, nada desaparece delante de un piloto.
 * Si una batalla esta en marcha, esta en marcha.
 */
function anula(orden, ahora, lista) {
    const id = String(orden.id || '');
    const campana = String(orden.campana || '');
    if (!id && !campana) return { ok: false, razon: 'La orden de anular no dice qué.' };
    const tocados = lista.filter((ev) => (id && ev.id === id) || (campana && ev.campana === campana));
    if (tocados.length === 0) {
        return { ok: false, razon: 'No hay ningún evento ' + (id ? '"' + id + '"' : 'de la campaña "' + campana + '"') + '.' };
    }
    const empezados = tocados.filter((ev) => Eventos.empezado(ev, ahora));
    const quitar = new Set(tocados.filter((ev) => !Eventos.empezado(ev, ahora)).map((ev) => ev.id));
    if (quitar.size === 0) {
        return { ok: false, razon: 'Ya ha empezado: un evento en marcha no se anula, '
            + 'nada desaparece delante de un piloto.' };
    }
    return {
        ok: true,
        anulados: Array.from(quitar),
        seQuedan: empezados.map((ev) => ev.id),
        lista: lista.filter((ev) => !quitar.has(ev.id)),
    };
}


// ------------------------------------------------------------
//  Archivos
// ------------------------------------------------------------

/**
 * Deja una carta en el buzon. Escribe a un temporal y renombra: el
 * servidor mira la carpeta cada cinco segundos y no puede leer un JSON a
 * medio escribir. Los temporales empiezan por punto y el lector los
 * ignora.
 */
function deja(contenido, dir) {
    const d = dir || DIR;
    fs.mkdirSync(d, { recursive: true });
    const base = String(contenido.id || contenido.accion || 'carta')
        .replace(/[^A-Za-z0-9_.-]/g, '_').slice(0, 60);
    const nombre = Date.now() + '_' + base + '.json';
    const tmp = path.join(d, '.' + nombre + '.tmp');
    fs.writeFileSync(tmp, JSON.stringify(contenido, null, 1));
    fs.renameSync(tmp, path.join(d, nombre));
    return nombre;
}


/** Las cartas pendientes, en orden de llegada. */
function lee(dir) {
    const d = dir || DIR;
    if (!fs.existsSync(d)) return [];
    const out = [];
    for (const nombre of fs.readdirSync(d).sort()) {
        if (nombre.startsWith('.') || !nombre.endsWith('.json')) continue;
        const ruta = path.join(d, nombre);
        let st;
        try { st = fs.statSync(ruta); } catch (e) { continue; }
        if (!st.isFile()) continue;
        try {
            out.push({ nombre: nombre, contenido: JSON.parse(fs.readFileSync(ruta, 'utf8')) });
        } catch (e) {
            out.push({ nombre: nombre, error: e.message });
        }
    }
    return out;
}


/** Mueve la carta a su carpeta con la respuesta dentro. */
function archiva(carta, resultado, ahora, dir) {
    const d = dir || DIR;
    const destino = path.join(d, resultado.ok ? 'aceptados' : 'rechazados');
    fs.mkdirSync(destino, { recursive: true });
    const cuerpo = {
        carta: carta.contenido === undefined ? null : carta.contenido,
        resultado: {
            ok: !!resultado.ok,
            razon: resultado.razon || '',
            ajustes: resultado.ajustes || [],
            id: resultado.evento ? resultado.evento.id : (carta.contenido && carta.contenido.id) || '',
            anulados: resultado.anulados || [],
            procesado: ahora,
        },
    };
    fs.writeFileSync(path.join(destino, carta.nombre), JSON.stringify(cuerpo, null, 1));
    try { fs.unlinkSync(path.join(d, carta.nombre)); } catch (e) { /* ya no esta */ }
}


/** Las ultimas respuestas, de la mas nueva a la mas vieja. */
function respuestas(limite, dir) {
    const d = dir || DIR;
    const out = [];
    for (const sub of ['aceptados', 'rechazados']) {
        const carpeta = path.join(d, sub);
        if (!fs.existsSync(carpeta)) continue;
        for (const nombre of fs.readdirSync(carpeta)) {
            if (!nombre.endsWith('.json')) continue;
            try {
                const cuerpo = JSON.parse(fs.readFileSync(path.join(carpeta, nombre), 'utf8'));
                out.push(Object.assign({ archivo: nombre }, cuerpo));
            } catch (e) { /* una respuesta rota no tapa las demas */ }
        }
    }
    out.sort((a, b) => ((b.resultado && b.resultado.procesado) || 0) - ((a.resultado && a.resultado.procesado) || 0));
    return out.slice(0, limite || 50);
}


function guardaCatalogo(catalogo, ruta) {
    const r = ruta || CATALOGO;
    fs.mkdirSync(path.dirname(r), { recursive: true });
    fs.writeFileSync(r + '.tmp', JSON.stringify(catalogo, null, 1));
    fs.renameSync(r + '.tmp', r);
}


function leeCatalogo(ruta) {
    try {
        return JSON.parse(fs.readFileSync(ruta || CATALOGO, 'utf8'));
    } catch (e) {
        return null;
    }
}


module.exports = {
    DIR,
    ACEPTADOS,
    RECHAZADOS,
    CATALOGO,
    MAX_ANTELACION_MS,
    MAX_PROGRAMADOS,
    TOLERANCIA_PASADO_MS,
    SISTEMAS_ADMITIDOS,
    construyeCatalogo,
    lugarDe,
    admite,
    anula,
    azarDe,
    deja,
    lee,
    archiva,
    respuestas,
    guardaCatalogo,
    leeCatalogo,
};
