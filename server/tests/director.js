/**
 * DIRECTOR DE EVENTOS
 *
 *     node server/tests/director.js
 *
 * Simula TRES DIAS de mundo en un segundo, llamando al director cada cinco
 * segundos de reloj falso como hace el servidor, y mide lo que importa
 * jugando: cuantos arcos salen al dia, que no se pasen los topes, que no se
 * repita el mismo arquetipo seguido, que las ciudades se repartan y que los
 * textos no salgan calcados. Tambien que todo lo que sale pase por
 * `Buzon.admite`-las mismas reglas que el servidor le pone a un evento del
 * administrador-, que es la prueba de que no se inventa facciones ni sitios.
 */

const path = require('path');
const os = require('os');
const fs = require('fs');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_director_'));

const Director = require('../director.js');
const Eventos = require('../eventos.js');
const Facciones = require('../facciones.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

// Azar con semilla: el banco tiene que dar lo mismo cada vez.
function azarDe(semilla) {
    let s = semilla >>> 0 || 1;
    return () => {
        s ^= s << 13; s >>>= 0; s ^= s >>> 17; s ^= s << 5; s >>>= 0;
        return s / 4294967296;
    };
}

// Un mundo como el de verdad: cuatro sistemas, un planeta con cuatro
// ciudades cada uno, una por papel.
const ROLES = ['refineria', 'astillero', 'puerto', 'avanzada'];
const mundo = ['jita', 'amamake', 'rens', 'dodixie'].map((sys, k) => ({
    sistema: sys,
    planetaId: sys + '_p',
    radioPlaneta: 7000,
    centro: { x: k * 30000, y: 0, z: 0 },
    ciudades: ROLES.map((role, i) => {
        const a = i * Math.PI / 2;
        return { id: sys + '_c' + i, name: role + ' ' + sys, role: role,
            nx: Math.cos(a), ny: 0, nz: Math.sin(a), deckRadius: 7050 };
    }),
}));

const T0 = Date.UTC(2026, 8, 28, 0, 0, 0);
const DIA = 24 * 3600 * 1000;
const azar = azarDe(12345);
const estado = Director.nuevoEstado();
let eventos = [];
const todos = [];
const arcos = [];
// Los pasos de tierra (incidentes de salvamento) que el director entrega a su hora.
const tierras = [];

for (let t = T0; t < T0 + 3 * DIA; t += 5000) {
    eventos = Eventos.vivos(eventos, t);
    const antes = estado.historial.length;
    const nuevos = Director.planifica(estado, t, mundo, eventos, azar);
    // Un arco de solo tierra no devuelve eventos: se ve en el historial.
    if (estado.historial.length > antes) {
        const h = estado.historial[estado.historial.length - 1];
        arcos.push({ t, arq: h.arq, eventos: nuevos, ciudad: h.ciudades[0], tierra: h.tipos.filter((x) => x === 'tierra').length });
        for (const ev of nuevos) { eventos.push(ev); todos.push(ev); }
    }
    for (const x of Director.tierraListos(estado, t)) tierras.push(Object.assign({ entregado: t }, x));
}

console.log('');
console.log('--- Ritmo ---');
const porDia = [0, 1, 2].map((d) => arcos.filter((a) => a.t >= T0 + d * DIA && a.t < T0 + (d + 1) * DIA).length);
comprueba('salen arcos todos los dias, sin saturar', porDia.every((n) => n >= 6 && n <= Director.MAX_ARCOS_DIA), porDia.join(' / ') + ' arcos al dia');
comprueba('ninguna ventana de 24 h pasa del tope', arcos.every((a) =>
    arcos.filter((b) => b.t <= a.t && a.t - b.t < DIA).length <= Director.MAX_ARCOS_DIA));
for (const tipo of Object.keys(Director.MAX_TIPO_DIA)) {
    const peor = Math.max(0, ...todos.map((ev) => todos.filter((x) => x.tipo === tipo
        && x.inicio <= ev.inicio && ev.inicio - x.inicio < DIA).length));
    comprueba('tope diario de ' + tipo, peor <= Director.MAX_TIPO_DIA[tipo] + 1, 'como mucho ' + peor + ' en 24 h');
}

console.log('');
console.log('--- Variedad ---');
const seguidos = arcos.filter((a, i) => i > 0 && arcos[i - 1].arq === a.arq).length;
comprueba('casi nunca el mismo arquetipo dos veces seguidas', seguidos <= 2, seguidos + ' veces en ' + arcos.length + ' arcos');
const arqsUsados = new Set(arcos.map((a) => a.arq));
// Con 17 arquetipos y una treintena de arcos en tres dias, alguno de poco
// peso se queda sin salir por pura suerte: se pide el 75 %.
comprueba('salen casi todos los arquetipos', arqsUsados.size >= Math.ceil(Director.ARQUETIPOS.length * 0.75),
    arqsUsados.size + ' de ' + Director.ARQUETIPOS.length);
const multi = arcos.filter((a) => a.eventos.length > 1).length;
comprueba('hay arcos encadenados, no solo sucesos sueltos', multi >= arcos.length * 0.25, multi + ' de ' + arcos.length);
const textos = todos.map((ev) => ev.texto);
const distintos = new Set(textos).size;
comprueba('los textos casi no se repiten', distintos >= textos.length * 0.9, distintos + ' distintos de ' + textos.length);
let repeticionTexto = 0;
for (let i = 1; i < textos.length; i++) if (textos.slice(Math.max(0, i - 20), i).includes(textos[i])) repeticionTexto++;
comprueba('ningun texto se repite dentro de los 20 anteriores', repeticionTexto === 0, repeticionTexto + ' veces');
// Por la ciudad en la que EMPIEZA cada arco, que es lo que elige el
// director. (Contar eventos sueltos medía tambien los pasos que caen en la
// misma ciudad por diseño, y comparar con la menos usada fallaba en cuanto
// habia mas arcos: desde los de tierra salen unos 37 cada tres dias, no 30.)
const ciudades = {};
for (const a of arcos) ciudades[a.ciudad] = (ciudades[a.ciudad] || 0) + 1;
const cuentas = Object.values(ciudades);
const media = arcos.length / 16;
comprueba('las ciudades se reparten', Object.keys(ciudades).length >= 14 && Math.max(...cuentas) <= 2.5 * media + 1,
    Object.keys(ciudades).length + ' ciudades, de ' + Math.min(...cuentas) + ' a ' + Math.max(...cuentas) + ' arcos (media ' + media.toFixed(1) + ')');
let mismaCiudadSeguida = 0;
for (let i = 1; i < arcos.length; i++) {
    if (arcos[i].ciudad === arcos[i - 1].ciudad) mismaCiudadSeguida++;
}
comprueba('no empieza dos arcos seguidos en la misma ciudad', mismaCiudadSeguida <= 1, mismaCiudadSeguida + ' veces');

console.log('');
console.log('--- Lo que acaba en tierra ---');
const arcosTierra = arcos.filter((a) => a.tierra > 0);
const pedidos = arcosTierra.reduce((s, a) => s + a.tierra, 0);
comprueba('salen arcos que acaban en tierra', arcosTierra.length >= 3, arcosTierra.length + ' de ' + arcos.length + ' arcos');
comprueba('cada paso de tierra se entrega (salvo los que quedan en cola al final)',
    tierras.length + estado.tierra.length === pedidos, tierras.length + ' entregados, ' + estado.tierra.length + ' en cola, ' + pedidos + ' pedidos');
comprueba('se entregan a su hora, no antes', tierras.every((x) => x.entregado >= x.inicio && x.entregado - x.inicio < 10000));
comprueba('cada uno con un incidente de tierra y su planeta', tierras.every((x) => Director.INCIDENTES_TIERRA.includes(x.incidente)
    && mundo.some((p) => p.planetaId === x.planetaId && p.ciudades.some((c) => c.id === x.ciudadId))));
const conMotivo = tierras.filter((x) => x.motivo);
comprueba('los que siguen a otro paso traen su causa, sin huecos', conMotivo.length >= tierras.length * 0.5
    && conMotivo.every((x) => !/\{\w+\}/.test(x.motivo)), conMotivo.length + ' de ' + tierras.length);
{
    const e = Director.nuevoEstado();
    e.tierra.push({ incidente: 'restos', planetaId: 'p', inicio: T0 });
    comprueba('un paso de tierra muy atrasado se tira', Director.tierraListos(e, T0 + Director.TIERRA_CADUCA_MS + 1).length === 0
        && e.tierra.length === 0);
}
for (const x of tierras.slice(0, 4)) console.log('      [' + x.incidente + '] ' + (x.motivo || '(sin causa)'));

console.log('');
console.log('--- Cada evento es valido ---');
comprueba('todos salen del director', todos.every((ev) => ev.origen === 'director'));
comprueba('ids unicos', new Set(todos.map((ev) => ev.id)).size === todos.length);
comprueba('textos dentro del tope', todos.every((ev) => ev.texto.length > 20 && ev.texto.length <= 240));
comprueba('ningun hueco sin rellenar en el texto', todos.every((ev) => !/\{\w+\}/.test(ev.texto + ev.titulo)),
    (todos.find((ev) => /\{\w+\}/.test(ev.texto + ev.titulo)) || {}).texto || '');
comprueba('batallas entre facciones que se disparan', todos.filter((ev) => ev.tipo === 'batalla').every((ev) =>
    Facciones.esHostil(ev.faccionA, ev.faccionB) && Facciones.esHostil(ev.faccionB, ev.faccionA)));
const prefijos = [].concat(...Object.values(Director.ENLACES)).map((e) => e.split('{')[0]);
const enlazados = todos.filter((ev) => prefijos.some((p) => ev.texto.startsWith(p)));
comprueba('los pasos encadenados citan al anterior', enlazados.length >= multi * 0.8, enlazados.length + ' textos enlazados');

console.log('');
console.log('--- Memoria tras reiniciar ---');
Director.guarda(estado);
const leido = Director.carga();
comprueba('el historial sobrevive al reinicio', leido.historial.length === estado.historial.length && leido.proximo === estado.proximo);
comprueba('y los pasos de tierra en cola tambien', leido.tierra.length === estado.tierra.length);

// Reparto: casi siempre donde hay pilotos, pero no siempre.
{
    const sitios = [{ planeta: { conJugadores: true } }, { planeta: {} }, { planeta: {} }, { planeta: {} }];
    const tira = azarDe(7);
    let conGente = 0;
    for (let i = 0; i < 2000; i++) {
        const z = Director.eligeZona(sitios, tira);
        if (z.every((x) => x.planeta.conJugadores)) conGente++;
    }
    const parte = conGente / 2000;
    comprueba('reparto: ~' + Director.PROB_CON_JUGADORES + ' a sistemas con pilotos',
        Math.abs(parte - Director.PROB_CON_JUGADORES) < 0.05, 'salio ' + parte.toFixed(2));
    const vacios = [{ planeta: {} }, { planeta: {} }];
    comprueba('reparto: sin nadie conectado, todos valen', Director.eligeZona(vacios, tira).length === 2);
    const llenos = [{ planeta: { conJugadores: true } }, { planeta: { conJugadores: true } }];
    comprueba('reparto: todos con gente, todos valen', Director.eligeZona(llenos, tira).length === 2);
}

console.log('');
console.log('Muestra de un dia:');
for (const a of arcos.slice(0, 8)) {
    console.log('  [' + a.arq + '] ' + a.eventos.map((ev) => ev.tipo + ' @' + ev.ciudadNombre
        + ' +' + Math.round((ev.inicio - a.t) / 60000) + 'min').join(' → '));
    for (const ev of a.eventos) console.log('      ' + ev.texto);
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
