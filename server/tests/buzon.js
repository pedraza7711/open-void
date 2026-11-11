/**
 * EL BUZON DE EVENTOS
 *
 *     node server/tests/buzon.js
 *
 * Las reglas con las que el servidor admite un evento que llega de fuera,
 * sin levantar nada. Son las MISMAS que usa la vista previa de la app de
 * administracion, asi que lo que se prueba aqui es tambien lo que el
 * autor ve antes de mandar.
 *
 * Lo que mas importa:
 *   - que un evento programado sea inerte hasta su hora, y que su titular
 *     salga al empezar y no al llegar;
 *   - que lo que no se puede hacer se RECHACE con un motivo que se
 *     entienda, y lo que se hace distinto se DIGA (ajustes);
 *   - que nada ya empezado se pueda anular.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
// Carpeta de datos propia ANTES de cargar los modulos: la prueba del
// reinicio escribe un eventos.json de verdad y lo lee con Eventos.carga.
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_buzonu_'));
const Buzon = require('../buzon.js');
const Eventos = require('../eventos.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const AHORA = 1800000000000;
const MIN = 60 * 1000;
const HORA = 60 * MIN;

// Un mundo pequeño con la forma que tiene de verdad: dos sistemas, los
// dos con planeta y ciudades, asi que los dos admiten eventos -la flota
// civil y las zonas de peligro ya trabajan en cualquier sistema
// poblado, no solo en Jita-.
const catalogo = Buzon.construyeCatalogo(
    [{ id: 'Jita', nombre: 'Jita' }, { id: 'Aura_Prime', nombre: 'Aura Prime' }],
    [
        {
            id: 'p_jita', name: 'Jita Prime I', systemId: 'Jita', radius: 7000,
            x: 0, y: -8000, z: 0,
            cities: [
                { id: 'c_ast', name: 'Astillero Gamma', role: 'astillero', nx: 0, ny: 1, nz: 0, deckRadius: 7050 },
                { id: 'c_pue', name: 'Puerto Delta', role: 'puerto', nx: 1, ny: 0, nz: 0, deckRadius: 7020 },
            ],
        },
        {
            id: 'p_aura', name: 'Aura IV', systemId: 'Aura_Prime', radius: 7000,
            x: 0, y: 0, z: 0,
            cities: [{ id: 'c_aura', name: 'Refinería Aura', role: 'refineria', nx: 0, ny: 0, nz: 1, deckRadius: 7000 }],
        },
        // Un planeta sin ciudades no es un sitio al que mandar eventos.
        { id: 'p_gas', name: 'Gigante', systemId: 'Jita', radius: 9000, x: 50000, y: 0, z: 0, cities: [] },
    ],
    AHORA);

function carta(extra) {
    return Object.assign({
        id: 'adm_prueba',
        tipo: 'escasez',
        sistema: 'Jita',
        ciudadId: 'c_ast',
        recurso: 'Pyroxeres',
        volumen: 600,
        impacto: 0.5,
        inicio: AHORA + 30 * MIN,
        texto: 'Falta Pyroxeres en el Astillero Gamma.',
        titulo: 'Escasez en el astillero',
        campana: 'camp_1',
    }, extra || {});
}


console.log('--- El catalogo del mundo ---');
{
    const jita = catalogo.sistemas.find((s) => s.id === 'Jita');
    comprueba('lista los sistemas', catalogo.sistemas.length === 2);
    comprueba('los dos sistemas poblados admiten eventos',
        jita.admite === true && catalogo.sistemas.find((s) => s.id === 'Aura_Prime').admite === true);
    comprueba('solo los planetas con ciudades', jita.planetas.length === 1,
        jita.planetas.map((p) => p.nombre).join(', '));
    comprueba('las ciudades llevan su papel',
        jita.planetas[0].ciudades[0].rol === 'astillero');
    comprueba('y las facciones, con quien dispara a quien',
        catalogo.facciones.find((f) => f.id === 'pirata').hostiles.includes('guardia'));
    comprueba('lleva los topes del ejecutor, no unos copiados',
        catalogo.limites.maxImpacto === Eventos.MAX_IMPACTO
        && catalogo.limites.maxAsteroides === Eventos.MAX_ASTEROIDES);
    // Tiene que poder viajar por un archivo: la app lo lee de disco.
    comprueba('sobrevive a JSON', JSON.stringify(JSON.parse(JSON.stringify(catalogo))) === JSON.stringify(catalogo));
}


console.log('');
console.log('--- Lo que entra ---');
{
    const r = Buzon.admite(carta(), AHORA, { catalogo, lista: [] });
    comprueba('una escasez programada bien escrita entra', r.ok === true, r.razon || '');
    const ev = r.evento;
    comprueba('con la ciudad y el planeta que tocan',
        ev.ciudadNombre === 'Astillero Gamma' && ev.planetaId === 'p_jita');
    comprueba('en la plataforma de la ciudad, no en el origen',
        Math.abs(ev.y - (-8000 + 7050)) < 1e-6, ev.x + ', ' + ev.y + ', ' + ev.z);
    comprueba('empieza cuando se pidio', ev.inicio === AHORA + 30 * MIN);
    comprueba('marcado como del administrador y sin anunciar',
        ev.origen === 'admin' && ev.anunciado === false);
    comprueba('conserva campaña y titulo', ev.campana === 'camp_1' && ev.titulo === 'Escasez en el astillero');
    comprueba('sin duraciones, las de su tipo',
        ev.finEfecto - ev.inicio === Eventos.ESCASEZ_EFECTO_MS, Math.round((ev.finEfecto - ev.inicio) / MIN) + ' min');
    comprueba('y sin nada que avisar', r.ajustes.length === 0, JSON.stringify(r.ajustes));

    // El mismo evento tiene que caer en el mismo sitio en la vista previa
    // y en el servidor. Un hallazgo tira dados para su orbita.
    const h1 = Buzon.admite(carta({ tipo: 'descubrimiento', cuantos: 5, mena: 40, impacto: -0.3 }), AHORA, { catalogo, lista: [] });
    const h2 = Buzon.admite(carta({ tipo: 'descubrimiento', cuantos: 5, mena: 40, impacto: -0.3 }), AHORA + 5000, { catalogo, lista: [] });
    comprueba('un hallazgo cae en el mismo sitio en la vista previa y en el mundo',
        h1.ok && h2.ok && h1.evento.x === h2.evento.x && h1.evento.z === h2.evento.z,
        h1.ok ? Math.round(h1.evento.x) + ', ' + Math.round(h1.evento.z) : h1.razon);
    const d = Math.hypot(h1.evento.x - 0, h1.evento.y + 8000, h1.evento.z - 0);
    comprueba('en orbita alta, fuera del planeta', d > 7000 + 2000 && d < 7000 + 5500, Math.round(d) + ' u del centro');

    const bat = Buzon.admite(carta({
        id: 'adm_bat', tipo: 'batalla', faccionA: 'guardia', faccionB: 'pirata', cuantos: 8, bandoA: 4,
    }), AHORA, { catalogo, lista: [] });
    comprueba('una batalla entre guardia y piratas entra', bat.ok === true, bat.razon || '');
    comprueba('sobre la ciudad', bat.ok && bat.evento.y > -8000 + 7050, bat.ok ? String(Math.round(bat.evento.y)) : '');
    comprueba('y el impacto que traia se ignora y se dice',
        bat.ok && bat.evento.impacto === 0 && bat.ajustes.some((a) => /no mueve precios/.test(a)),
        JSON.stringify(bat.ajustes));

    const tarde = Buzon.admite(carta({ inicio: AHORA - 30 * 1000 }), AHORA, { catalogo, lista: [] });
    comprueba('llegar unos segundos tarde no es motivo de rechazo: empieza ya',
        tarde.ok && tarde.evento.inicio === AHORA);
}


console.log('');
console.log('--- Lo que se ajusta, y se dice ---');
{
    const r = Buzon.admite(carta({ impacto: 0.95, volumen: 999999, duracionEfectoMs: 30 * HORA }), AHORA, { catalogo, lista: [] });
    comprueba('un evento desmedido entra acotado', r.ok === true, r.razon || '');
    comprueba('y cada recorte queda escrito', r.ajustes.length === 3, JSON.stringify(r.ajustes));
    comprueba('el impacto dice a cuanto se queda', r.ajustes.some((a) => /0\.95 → 0\.6/.test(a)));
    comprueba('la duracion tambien', r.ajustes.some((a) => /Duración 30 h → 6 h/.test(a)), JSON.stringify(r.ajustes));
}


console.log('');
console.log('--- Lo que se rechaza, con motivo ---');
{
    const casos = [
        ['un tipo que no existe', carta({ tipo: 'invasion' }), /desconocido/],
        ['una ciudad que no existe', carta({ ciudadId: 'c_fantasma' }), /No existe la ciudad/],
        ['una hora ya pasada de verdad', carta({ inicio: AHORA - HORA }), /ya ha pasado/],
        ['demasiada antelacion', carta({ inicio: AHORA + 30 * 24 * HORA }), /antelación/],
        ['un mineral que no existe', carta({ recurso: 'Kriptonita' }), /mineral desconocido/],
        ['sin texto de noticia', carta({ texto: '   ' }), /texto/],
        ['sin id', carta({ id: '' }), /id/],
        ['una batalla con civiles', carta({ tipo: 'batalla', faccionA: 'guardia', faccionB: 'civil' }), /no llevan armas/],
        ['una batalla de una faccion contra si misma', carta({ tipo: 'batalla', faccionA: 'pirata', faccionB: 'pirata' }), /distintas/],
        ['una batalla con una faccion inventada', carta({ tipo: 'batalla', faccionA: 'guardia', faccionB: 'aliens' }), /desconocida/],
        // Piloto y guardia son de combate, pero la guardia no dispara a
        // los pilotos: esa batalla no se decidiria nunca.
        ['una batalla entre bandos que no se disparan', carta({ tipo: 'batalla', faccionA: 'guardia', faccionB: 'piloto' }), /no se disparan/],
        ['basura', 'hola', /no es un evento/],
    ];
    for (const [nombre, c, patron] of casos) {
        const r = Buzon.admite(c, AHORA, { catalogo, lista: [] });
        comprueba(nombre, r.ok === false && patron.test(r.razon), r.razon || 'ENTRO');
    }

    // Cualquier sistema poblado admite eventos, no solo Jita: es justo lo
    // que dejo de ser cierto cuando Amamake y Rens tuvieron su propio
    // planeta con ciudades.
    const otroSistema = Buzon.admite(carta({ id: 'adm_aura', sistema: 'Aura_Prime', ciudadId: 'c_aura' }),
        AHORA, { catalogo, lista: [] });
    comprueba('un sistema distinto de Jita tambien admite eventos',
        otroSistema.ok === true, otroSistema.razon || '');

    const ya = Buzon.admite(carta(), AHORA, { catalogo, lista: [] }).evento;
    const dup = Buzon.admite(carta(), AHORA, { catalogo, lista: [ya] });
    comprueba('la misma carta dos veces no duplica el evento', !dup.ok && /Ya hay/.test(dup.razon), dup.razon);

    const muchos = [];
    for (let i = 0; i < Buzon.MAX_PROGRAMADOS; i++) {
        muchos.push(Object.assign({}, ya, { id: 'p' + i }));
    }
    const tope = Buzon.admite(carta({ id: 'adm_otro' }), AHORA, { catalogo, lista: muchos });
    comprueba('hay tope de programados', !tope.ok && /tope/.test(tope.razon), tope.razon);
    const ahoraMismo = Buzon.admite(carta({ id: 'adm_otro', inicio: AHORA }), AHORA, { catalogo, lista: muchos });
    comprueba('pero el tope no impide lo que empieza ya', ahoraMismo.ok === true, ahoraMismo.razon || '');
}


console.log('');
console.log('--- Programado quiere decir inerte ---');
{
    const r = Buzon.admite(carta({ tipo: 'descubrimiento', cuantos: 5, mena: 40, impacto: -0.4 }), AHORA, { catalogo, lista: [] });
    const ev = r.evento;
    const antes = AHORA + 10 * MIN;
    const durante = AHORA + 31 * MIN;
    comprueba('antes de su hora no esta en efecto', !Eventos.enEfecto(ev, antes));
    comprueba('no toca el precio', Eventos.modificadorPrecio([ev], 'c_ast', 'Pyroxeres', antes) === 1.0);
    comprueba('no es un sitio al que ir', !Eventos.navegable(ev, antes));
    comprueba('pero esta vivo: hay que guardarlo', Eventos.vivo(ev, antes));
    comprueba('y no cuenta para el tope del sorteo', Eventos.enCurso([ev], antes).length === 0);
    comprueba('a su hora, si', Eventos.enEfecto(ev, durante) && Eventos.enCurso([ev], durante).length === 1);
    comprueba('y ahi hunde el precio', Eventos.modificadorPrecio([ev], 'c_ast', 'Pyroxeres', durante) < 1.0);
}


console.log('');
console.log('--- Anular ---');
{
    const futuro = Buzon.admite(carta({ id: 'a1', campana: 'camp_x' }), AHORA, { catalogo, lista: [] }).evento;
    const futuro2 = Buzon.admite(carta({ id: 'a2', campana: 'camp_x', inicio: AHORA + 2 * HORA }), AHORA, { catalogo, lista: [] }).evento;
    const empezado = Buzon.admite(carta({ id: 'a3', campana: 'camp_x', inicio: AHORA }), AHORA, { catalogo, lista: [] }).evento;
    const lista = [futuro, futuro2, empezado];

    const uno = Buzon.anula({ accion: 'anular', id: 'a1' }, AHORA + MIN, lista);
    comprueba('se anula uno programado', uno.ok && uno.lista.length === 2 && !uno.lista.some((e) => e.id === 'a1'));

    const ya = Buzon.anula({ accion: 'anular', id: 'a3' }, AHORA + MIN, lista);
    comprueba('uno que ya empezo no se anula', !ya.ok && /nada desaparece/.test(ya.razon), ya.razon);

    const camp = Buzon.anula({ accion: 'anular', campana: 'camp_x' }, AHORA + MIN, lista);
    comprueba('una campaña se anula entera... lo que falta por empezar',
        camp.ok && camp.anulados.length === 2 && camp.seQuedan.join() === 'a3',
        JSON.stringify(camp.anulados) + ' quedan ' + JSON.stringify(camp.seQuedan));

    const nada = Buzon.anula({ accion: 'anular', id: 'zzz' }, AHORA, lista);
    comprueba('anular lo que no existe se dice', !nada.ok && /No hay/.test(nada.razon));
}


console.log('');
console.log('--- Un reinicio no repite ni pierde titulares ---');
{
    // Un archivo de ANTES de que existiera `anunciado`.
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'buzon_'));
    const viejoEmpezado = Buzon.admite(carta({ id: 'v1', inicio: AHORA }), AHORA, { catalogo, lista: [] }).evento;
    const viejoFuturo = Buzon.admite(carta({ id: 'v2', inicio: AHORA + HORA }), AHORA, { catalogo, lista: [] }).evento;
    delete viejoEmpezado.anunciado;
    delete viejoFuturo.anunciado;

    // Por el ARCHIVO y Eventos.carga, que es lo que hace un arranque. Una
    // copia de la regla aqui pasaria aunque carga() la hubiera perdido.
    const conCampo = Object.assign({}, viejoFuturo, { id: 'v3', anunciado: false });
    Eventos.guarda([viejoEmpezado, viejoFuturo, conCampo]);
    const cargados = Eventos.carga(AHORA + MIN);
    const de = (id) => cargados.find((e) => e.id === id) || {};
    comprueba('el archivo viejo se carga entero', cargados.length === 3, cargados.length + ' eventos');
    comprueba('lo que ya habia empezado se da por anunciado', de('v1').anunciado === true);
    comprueba('lo que estaba por empezar, no', de('v2').anunciado === false);
    comprueba('y un evento con la marca la conserva tal cual', de('v3').anunciado === false);
    const ya = Object.assign({}, conCampo, { id: 'v4', inicio: AHORA, anunciado: true });
    Eventos.guarda([ya]);
    comprueba('uno ya anunciado sigue anunciado tras reiniciar', (Eventos.carga(AHORA + MIN)[0] || {}).anunciado === true);

    // La firma tiene que moverse al anunciar: si no, el servidor no
    // guarda y un reinicio vuelve a mandar la noticia.
    const a = Object.assign({}, conCampo);
    const f1 = Eventos.firma([a]);
    a.anunciado = true;
    comprueba('anunciar cambia la firma, asi que se guarda', Eventos.firma([a]) !== f1);
    fs.rmSync(dir, { recursive: true, force: true });
}


console.log('');
console.log('--- Las cartas en disco ---');
{
    const dir = fs.mkdtempSync(path.join(os.tmpdir(), 'buzon_'));
    Buzon.deja(carta({ id: 'uno' }), dir);
    Buzon.deja(carta({ id: 'dos' }), dir);
    fs.writeFileSync(path.join(dir, '9999_rota.json'), '{ esto no es json');
    // Un temporal a medio escribir: no se lee.
    fs.writeFileSync(path.join(dir, '.0000_a_medias.json.tmp'), '{');
    const cartas = Buzon.lee(dir);
    comprueba('se leen las cartas y no los temporales', cartas.length === 3, cartas.map((c) => c.nombre).join(', '));
    comprueba('una carta ilegible llega como error, no rompe la lectura',
        cartas.some((c) => c.error) && cartas.filter((c) => c.contenido).length === 2);

    const r = Buzon.admite(cartas[0].contenido, AHORA, { catalogo, lista: [] });
    Buzon.archiva(cartas[0], r, AHORA, dir);
    Buzon.archiva(cartas[2], { ok: false, razon: 'JSON ilegible' }, AHORA + 1, dir);
    comprueba('archivar la saca del buzon', Buzon.lee(dir).length === 1);
    const resp = Buzon.respuestas(10, dir);
    comprueba('y deja la respuesta a la vista, la mas nueva primero',
        resp.length === 2 && resp[0].resultado.ok === false && resp[1].resultado.ok === true,
        resp.map((x) => x.resultado.ok).join(','));
    fs.rmSync(dir, { recursive: true, force: true });
}


fs.rmSync(process.env.NAVES_DATA, { recursive: true, force: true });
console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
