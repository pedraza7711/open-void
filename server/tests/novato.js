/**
 * LAS AYUDAS AL PILOTO NUEVO (server/novato.js), sin levantar el juego.
 *
 *     node server/tests/novato.js
 *
 * Guia del primer dia, hitos con premio, avisos de una vez, proteccion,
 * gracias entre pilotos y la busqueda del material mas cercano.
 */
// Con datos temporales las ayudas van apagadas (novato.js): aqui se encienden.
process.env.NAVES_NOVATO = '1';
process.env.NAVES_DATA = require('fs').mkdtempSync(require('path').join(require('os').tmpdir(), 'naves_novato_'));
const Novato = require('../novato');
const Ajustes = require('../ajustes');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + (detalle ? '   ' + detalle : ''));
    else { fallos++; console.log('  MAL  ' + nombre + (detalle ? '   ' + detalle : '')); }
}

const enviados = [];
const dichos = [];
const ships = new Map();
const fichas = {};
let guardadoDisco = 0;
Novato.inicia({
    envia: (id, m) => enviados.push({ id, m }),
    ia: (s, momento) => dichos.push(momento),
    seguridadDe: (sys) => ({ Solano: 1, Brecha: 0.4 })[sys] ?? 1,
    sistemas: () => ({
        Solano: { name: 'Solano (Seguridad 1.0)', entities: [] },
        Brecha: { name: 'Brecha (Seguridad 0.4 - Peligro Pirata)', entities: [{ type: 'asteroid', oreType: 'Agua Pesada' }] },
    }),
    ships,
    bancosDe: (p) => p._bancos || [],
    estrellasCerca: () => [{ id: 'G1_1', nombre: 'Vexa', al: 3.4 }, { id: 'G2_2', nombre: 'Orum', al: 5 }],
    tieneGaseoso: (id) => id === 'G2_2',
    tokenDeNombre: (n) => ({ veterana: 'tokV', ausente: 'tokA', novata2: 'tokN2', yo: 'tokYo' })[n.toLowerCase()] || null,
    naveDeToken: (t) => [...ships.values()].find((s) => s.token === t) || null,
    fichaDe: (t) => fichas[t] || null,
    anota: () => {},
    guardaDisco: () => { guardadoDisco++; },
});

function nave(id, extra) {
    const s = Object.assign({ id, token: 'tok' + id, name: id, systemId: 'Solano', x: 0, y: 0, z: 0, credits: 0 }, extra || {});
    ships.set(id, s);
    return s;
}
const ultimo = (tipo) => [...enviados].reverse().find((e) => e.m.type === tipo);

console.log('--- Cuenta nueva y cuenta vieja ---');
const yo = nave('Yo');
Novato.alEntrar(yo, true);
comprueba('la cuenta nueva empieza con la guía activa', yo.novato.guia === 'activa' && !yo.novato.veterano);
comprueba('y es novata', Novato.esNovato(yo) && Novato.protegido(yo));
comprueba('recibe su estado', ultimo('s_novato') && ultimo('s_novato').m.estado.paso === 'mandos');
const vieja = nave('Vieja');
Novato.alEntrar(vieja, false);
comprueba('una cuenta de antes entra como veterana, sin guía', vieja.novato.veterano && vieja.novato.guia === 'hecha');
comprueba('y sin protección', !Novato.protegido(vieja));

console.log('');
console.log('--- La guía y los hitos ---');
let antes = yo.credits;
Novato.hito(yo, 'primer_vuelo');
comprueba('un paso hecho fuera de orden cuenta', !!yo.novato.pasos.primer_vuelo);
comprueba('y paga su hito', yo.credits - antes === 100, String(yo.credits - antes));
comprueba('la guía sigue en el primer paso pendiente', Novato.paraCliente(yo).paso === 'mandos');
antes = yo.credits;
Novato.hito(yo, 'primer_vuelo');
comprueba('un hito no se cobra dos veces', yo.credits === antes);
dichos.length = 0;
Novato.atiende({ type: 'c_novato_paso', id: 'mandos' }, yo, null);
comprueba('el cliente puede dar por hecho «a los mandos»', !!yo.novato.pasos.mandos);
comprueba('y la IA presenta el siguiente pendiente (el escáner)', dichos.includes('guia_escaner'), dichos.join(','));
Novato.atiende({ type: 'c_novato_paso', id: 'primera_venta' }, yo, null);
comprueba('pero no puede dar por hecho lo que sabe el servidor', !yo.novato.pasos.primera_venta);
Novato.momento(yo, 'refino_bandeja');
comprueba('el momento de la IA «refino_bandeja» es la primera caja', !!yo.novato.hitos.primera_caja);
for (const id of ['escaner', 'primer_mineral', 'primera_venta']) Novato.hito(yo, id);
antes = yo.credits;
dichos.length = 0;
Novato.hito(yo, 'primera_casa');
comprueba('al acabar los siete pasos la guía queda hecha', yo.novato.guia === 'hecha');
comprueba('con el premio final y el de la casa', yo.credits - antes === 500 + Ajustes.valor('novato_premio_guia'), String(yo.credits - antes));
comprueba('y la IA lo celebra', dichos.includes('guia_fin'));

console.log('');
console.log('--- Ocultar, saltar y retomar ---');
const otro = nave('Otro');
Novato.alEntrar(otro, true);
Novato.atiende({ type: 'c_novato_guia', accion: 'ocultar' }, otro, null);
comprueba('se puede ocultar', otro.novato.guia === 'oculta');
Novato.hito(otro, 'mandos');
comprueba('oculta, los pasos se siguen apuntando', !!otro.novato.pasos.mandos);
Novato.atiende({ type: 'c_novato_guia', accion: 'saltar' }, otro, null);
comprueba('se puede saltar', otro.novato.guia === 'saltada');
Novato.atiende({ type: 'c_novato_guia', accion: 'retomar' }, otro, null);
comprueba('y retomar donde se quedó', otro.novato.guia === 'activa' && Novato.paraCliente(otro).paso === 'primer_vuelo');

console.log('');
console.log('--- Avisos de la primera vez ---');
enviados.length = 0;
Novato.momento(otro, 'bodega_llena');
comprueba('la bodega llena avisa al novato', !!(ultimo('s_novato') && ultimo('s_novato').m.aviso && ultimo('s_novato').m.aviso.id === 'bodega_llena'));
enviados.length = 0;
Novato.momento(otro, 'bodega_llena');
comprueba('una sola vez', !ultimo('s_novato'));
Novato.momento(vieja, 'bodega_llena');
comprueba('al veterano no le avisa', !vieja.novato.avisos.bodega_llena);
Novato.momento(otro, 'muerte');
const muerte = ultimo('s_novato').m.aviso;
comprueba('al morir protegido le dice que conserva la carga', /conservas tu carga/.test(muerte.texto));
dichos.length = 0;
otro.currentBiome = 'Océano';
Novato._reinicia();
Novato.tick(Date.now(), ships);
comprueba('volar sobre el mar le avisa (y la IA lo dice)', !!otro.novato.avisos.mar && dichos.includes('aviso_mar'));
otro.inventario = { huecos: [null, { id: 'plano_pz_laser', n: 1 }] };
Novato.tick(Date.now() + 2000, ships);
comprueba('un plano en la mochila le avisa', !!otro.novato.avisos.plano);

console.log('');
console.log('--- Protección y piratas ---');
comprueba('novato en Solano: los piratas no le atacan', otro.novatoIntocable === true);
otro.systemId = 'Brecha';
Novato.tick(Date.now() + 4000, ships);
comprueba('en Brecha (0,4), sí', otro.novatoIntocable === false);
otro.novato.minutos = Ajustes.valor('novato_horas') * 60 - 0.001;
otro.systemId = 'Solano';
enviados.length = 0;
Novato.tick(Date.now() + 6000, ships);
comprueba('pasadas sus horas deja de ser novato', !Novato.esNovato(otro) && !otro.novatoIntocable);
comprueba('y se le avisa del fin de la protección', !!otro.novato.avisos.proteccion_fin);

console.log('');
console.log('--- Gracias ---');
const novata = nave('Novata');
Novato.alEntrar(novata, true);
const veterana = nave('Veterana', { token: 'tokV' });
Novato.alEntrar(veterana, false);
let r = Novato.gracias(novata, 'Veterana');
comprueba('un novato da las gracias a un veterano', r.ok, r.motivo || '');
comprueba('el veterano cobra y gana el hito y la marca de guía',
    veterana.credits === Ajustes.valor('novato_gracias_premio') + 300 && Novato.esGuia(veterana), String(veterana.credits));
r = Novato.gracias(novata, 'veterana');
comprueba('a la misma persona, una sola vez', !r.ok);
r = Novato.gracias(veterana, 'Novata');
comprueba('un veterano no puede dar gracias', !r.ok);
const novata2 = nave('Novata2', { token: 'tokN2' });
Novato.alEntrar(novata2, true);
r = Novato.gracias(novata, 'Novata2');
comprueba('ni se le dan a otro novato', !r.ok, r.motivo);
fichas.tokA = { name: 'Ausente', credits: 10 };
r = Novato.gracias(novata, 'Ausente');
comprueba('a un piloto desconectado se le apunta en la ficha', r.ok && fichas.tokA.credits === 10 + Ajustes.valor('novato_gracias_premio')
    && fichas.tokA.novato.ayudaPendiente && guardadoDisco === 1);
const ausente = nave('Ausente', { token: 'tokA', novato: fichas.tokA.novato });
Novato.cobraPendiente(ausente);
comprueba('y cobra el hito al entrar', !!ausente.novato.hitos.primera_ayuda && !ausente.novato.ayudaPendiente);

console.log('');
console.log('--- Buscar el material más cercano ---');
const planeta = { id: 'p1', entityType: 'planet', systemId: 'Solano', name: '🌍 Solano Prime I (Planeta Gigante 7km)', x: 10000, y: 0, z: 0, radius: 7000,
    deposits: [{ id: 'd1', oreType: 'Feldespato', name: 'Veta Madre de Feldespato', nx: 0, ny: 1, nz: 0, restante: 50 },
        { id: 'd2', oreType: 'Salmuera', name: 'Poza de Salmuera', nx: 1, ny: 0, nz: 0, marino: true, restante: 30 }],
    _bancos: [{ id: 'b1', especie: 'Bacalao Polar', nx: 0, ny: -1, nz: 0, restante: 20 }] };
ships.set('p1', planeta);
ships.set('a1', { id: 'a1', entityType: 'asteroid', systemId: 'Solano', name: '🪨 Asteroide de Feldespato (pobre)', oreType: 'Feldespato', oreAmount: 100, x: 500, y: 0, z: 0 });
ships.set('a2', { id: 'a2', entityType: 'asteroid', systemId: 'Solano', name: 'Agotado', oreType: 'Corindón', oreAmount: 0, x: 50, y: 0, z: 0 });
const buscador = nave('Buscador');
r = Novato.busca(buscador, 'feldespato');
comprueba('Feldespato: el asteroide, que está más cerca que el yacimiento', r.ok && r.nombre.includes('Asteroide') && r.dist === 500, JSON.stringify(r));
r = Novato.busca(buscador, 'Salmuera');
comprueba('Salmuera: el yacimiento marino, encima del agua', r.ok && r.nombre.includes('Poza') && Math.round(r.x) === 10000 + 7060 && /Amariza/.test(r.como), JSON.stringify(r));
r = Novato.busca(buscador, 'Bacalao Polar');
comprueba('Bacalao Polar: el banco', r.ok && r.nombre.includes('Banco'), JSON.stringify(r));
r = Novato.busca(buscador, 'Corindón');
comprueba('una roca agotada no cuenta', !r.ok, r.motivo);
r = Novato.busca(buscador, 'Agua Pesada');
comprueba('sin Agua Pesada aquí, dice dónde hay asteroides', !r.ok && /Brecha/.test(r.motivo), r.motivo);
r = Novato.busca(buscador, 'Helio-3');
comprueba('sin gigante gaseoso, el sistema más cercano que tiene uno', !r.ok && /Orum/.test(r.motivo) && /5 años luz/.test(r.motivo), r.motivo);
ships.set('g1', { id: 'g1', entityType: 'planet', systemId: 'Solano', name: 'Gaseoso', gaseoso: true, x: 0, y: 20000, z: 0, radius: 9000 });
r = Novato.busca(buscador, 'Hidrógeno');
comprueba('con un gigante gaseoso en el sistema, rumbo a él', r.ok && Math.round(r.y) === 20000 - 9300, JSON.stringify(r));
r = Novato.busca(buscador, 'Placa de casco');
comprueba('lo fabricado no se busca', !r.ok);

console.log('');
console.log(fallos ? 'FALLOS: ' + fallos : 'TODO CORRECTO');
process.exit(fallos ? 1 : 0);
