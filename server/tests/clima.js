'use strict';
// CLIMA CON EFECTO (server/clima.js), sin servidor
//
//     node server/tests/clima.js
//
//   - la cuenta de los episodios: ventanas, forma, que acaban y que vienen;
//   - el clima en un sitio de un planeta de verdad (pliegue de comarcas);
//   - tras una tormenta nacen restos o zulos en esa comarca, aparte del tope
//     normal y sin pasarse de clima_salv_max;
//   - la ventisca baja el alcance del radar y del escaner;
//   - la radio da el parte de lo que viene en comarcas con pueblos;
//   - un temporal hace gastar mas a los pueblos y sus contratos salen urgentes.
// La paridad con el cliente va aparte: tests/clima_paridad.js (lanza Godot).

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_clima_'));
const Ajustes = require('../ajustes');
const Clima = require('../clima');
const Comarcas = require('../comarcas');
const Cities = require('../planet_cities');
const Puestos = require('../puestos');
const Salvamento = require('../salvamento');
const Contratos = require('../contratos');
const Guiones = require('../radio/guiones.js');
const { Emisora } = require('../radio/emisora.js');
const Config = require('../radio/config.js');
const M = require('./_mundo');

let fallos = 0;
function comprueba(nombre, ok, detalle = '') {
    if (!ok) fallos++;
    console.log(`  ${ok ? 'OK ' : 'MAL'}  ${nombre}${detalle !== '' ? '   ' + detalle : ''}`);
}
function azarCon(semilla) {
    let s = semilla >>> 0;
    return () => { s = (s * 1664525 + 1013904223) >>> 0; return s / 4294967296; };
}
const dir = (o) => [o.nx, o.ny, o.nz];
const V = Ajustes.valor('clima_ventana_s');
const VMS = V * 1000;
const T0 = Date.UTC(2026, 9, 19, 12, 0, 0);

console.log('--- La cuenta de los episodios');
{
    let ventanas = 0, conEp = [0, 0, 0], bordes = 0, rango = true;
    const w0 = Math.floor(T0 / VMS);
    for (let w = w0; w < w0 + 2000; w++) {
        ventanas++;
        for (let k = 0; k < 3; k++) {
            const medio = Clima.eventoEn(k, (w + 0.5) * V);
            if (medio > 0) conEp[k]++;
            if (medio < 0 || medio > 1) rango = false;
            if (Clima.eventoEn(k, w * V) > 1e-9) bordes++;
        }
    }
    const p = Ajustes.valor('clima_prob');
    comprueba('fuerza entre 0 y 1', rango);
    comprueba('al empezar la ventana no hay episodio (sube suave)', bordes === 0);
    comprueba(`hay episodio en ~${Math.round(p * 100)} % de las ventanas`, conEp.every((n) => Math.abs(n / ventanas - p) < 0.06),
        conEp.map((n) => (100 * n / ventanas).toFixed(1) + ' %').join(', '));
    const ac = Clima.acabados(T0, T0 + 86400000);
    const esperados = [];
    for (let w = Math.floor(T0 / VMS); (w + 1) * VMS <= T0 + 86400000; w++) {
        if ((w + 1) * VMS <= T0) continue;
        for (const t of Object.keys(Clima.TIPOS)) if (Clima.eventoEn(Clima.TIPOS[t], (w + 0.5) * V) > 0) esperados.push(t + w);
    }
    comprueba('acabados: los de un dia, ni uno mas ni uno menos', ac.length === esperados.length
        && ac.every((x) => esperados.includes(x.tipo + x.ventana)), `${ac.length} episodios acabados`);
    comprueba('acabados: cada uno al cerrar su ventana', ac.every((x) => x.finMs === (x.ventana + 1) * VMS && x.finMs > T0));
    comprueba('acabados: lo de antes no se repite', Clima.acabados(T0 + 86400000, T0 + 86400000 + 1).length <= 3
        && Clima.acabados(T0, T0).length === 0);
    const px = Clima.proximos(T0, 60 * 60000);
    comprueba('proximos: uno por tipo y empiezan antes del horizonte', px.length <= 3 && px.every((x) => x.desdeMs < T0 + 3600000 && x.hastaMs > T0),
        px.map((x) => `${x.episodio} ${x.enCurso ? 'ya' : 'en ' + Math.round((x.desdeMs - T0) / 60000) + ' min'}`).join(', '));
}

console.log('--- El pliegue de las comarcas');
{
    const w = new Array(Comarcas.NT).fill(0);
    w[Comarcas.CLAVES.indexOf('canon_verde')] = 0.7;
    w[Comarcas.CLAVES.indexOf('luminosa')] = 0.2;
    w[Comarcas.CLAVES.indexOf('aurora')] = 0.1;
    w[Comarcas.CLAVES.indexOf('salar')] = 0.5;
    const p = Clima.pliega(w);
    comprueba('el cañón verde es sabana, la selva luminosa pantano; el salar, nada', p.sabana === 0.7 && p.pantano === 0.2 && p.aurora === 0.1,
        JSON.stringify(p));
}

// Un planeta de verdad con comarca de tormentas (sabana o cañón verde) y pueblos en ella.
function monta(p) {
    const pl = Object.assign({}, p);
    pl.cities = Cities.generateCities(pl);
    pl.puestos = Puestos.generaPuestos(pl, pl.cities, Cities.generateDeposits(pl));
    pl.pois = Cities.generatePOIs(pl, pl.puestos);
    return pl;
}
let seco = null;
for (const sis of M.sistemas(14)) {
    for (const p of M.planetas(sis)) {
        const tipos = (p.perfil && p.perfil.comarcas && p.perfil.comarcas.tipos) || [];
        if (p.gaseoso || !(tipos.includes('sabana') || tipos.includes('canon_verde'))) continue;
        const pl = monta(p);
        if (Clima.pueblosEn(pl, 'sabana').length) { seco = pl; break; }
    }
    if (seco) break;
}
comprueba('hay un planeta con pueblos en comarca de tormentas', !!seco, seco ? `${seco.name} (${seco.perfil.comarcas.tipos.join(', ')})` : '');

// Instantes en plena tormenta (mitad de una ventana con episodio de sabana) y en calma total.
function ventanaCon(pred) {
    for (let w = Math.floor(T0 / VMS); ; w++) if (pred(w)) return w;
}
const wTormenta = ventanaCon((w) => Clima.fuerzaVentana('sabana', w) > 0);
const wCalma = ventanaCon((w) => Object.keys(Clima.TIPOS).every((t) => Clima.fuerzaVentana(t, w) === 0));
const enTormenta = (wTormenta + 0.5) * VMS;
const enCalma = (wCalma + 0.5) * VMS;

if (seco) {
    console.log('--- El clima en un sitio');
    const pueblo = Clima.pueblosEn(seco, 'sabana')[0];
    const c = Clima.en(seco, dir(pueblo), enTormenta);
    comprueba(`en ${pueblo.nombre}, en plena tormenta, hay tormenta de polvo`, c.episodio === 'tormenta' && c.tormenta > 0.4,
        JSON.stringify({ tormenta: +c.tormenta.toFixed(2), fuerza: +c.fuerza.toFixed(2) }));
    comprueba('y en calma, nada', Clima.en(seco, dir(pueblo), enCalma).fuerza === 0);
    const fuera = (seco.puestos || []).find((p) => Clima.pliega(Comarcas.pesos(seco, dir(p))).sabana < 0.01
        && Clima.pliega(Comarcas.pesos(seco, dir(p))).pantano < 0.01 && Clima.pliega(Comarcas.pesos(seco, dir(p))).aurora < 0.01);
    if (fuera) comprueba(`fuera de la comarca (${fuera.nombre}) apenas llega`, Clima.en(seco, dir(fuera), enTormenta).fuerza < 0.01,
        Clima.en(seco, dir(fuera), enTormenta).fuerza.toExponential(1));
    comprueba('un planeta sin comarcas no tiene clima', Clima.en({ radius: 7000, terrainSeed: 3 }, [0, 1, 0], enTormenta).fuerza === 0);

    console.log('--- Tras la tormenta: restos o zulos en la comarca');
    Ajustes.guarda('clima_salv_prob', 1);
    const fin = (wTormenta + 1) * VMS;
    // El tope normal lleno de incidentes corrientes: los del clima van aparte.
    const tope = Ajustes.valor('salv_tierra_por_planeta');
    for (let i = 0; i < tope; i++) {
        const inc = Salvamento.nace(seco, 'restos', fin - 1000, azarCon(100 + i));
        if (inc) Salvamento.pon(inc);
    }
    const normales = Salvamento.deLPlaneta(seco.id).filter((x) => !x.campana).length;
    comprueba('el tope normal esta lleno', normales >= tope, `${normales} de ${tope}`);
    const antes = Clima.siembraTras([seco], fin - 30000, fin - 1, azarCon(7));
    comprueba('antes de que acabe, nada', antes.length === 0);
    const nuevos = Clima.siembraTras([seco], fin - 30000, fin + 1000, azarCon(7));
    comprueba('al acabar la tormenta nace uno', nuevos.length === 1, nuevos.map((x) => x.texto).join(' | '));
    const inc = nuevos[0];
    if (inc) {
        comprueba('  restos o zulo, en tierra', ['restos', 'zulo'].includes(inc.tipo) && inc.medio === 'tierra');
        comprueba('  marcado del clima (no cuenta para el tope)', String(inc.campana).startsWith('clima_sabana_') && inc.clima === 'tormenta');
        comprueba('  la noticia dice que ha sido la tormenta', /tormenta de polvo/i.test(inc.texto));
        const pc = Clima.pliega(Comarcas.pesos(seco, dir(inc)));
        comprueba('  dentro de la comarca de tormentas', pc.sabana > 0.3, `peso ${pc.sabana.toFixed(2)}`);
    }
    comprueba('la misma tormenta no deja dos', Clima.siembraTras([seco], fin - 30000, fin + 1000, azarCon(8)).length === 0);
    // Muchas tormentas seguidas: nunca mas de clima_salv_max a la vez.
    let t = fin + 1000;
    for (let k = 0; k < 40; k++) { Clima.siembraTras([seco], t, t + 5 * VMS, azarCon(20 + k)); t += 5 * VMS; }
    const delClima = Salvamento.deLPlaneta(seco.id).filter((x) => String(x.campana || '').startsWith('clima_')).length;
    comprueba(`nunca mas de ${Ajustes.valor('clima_salv_max')} del clima a la vez`, delClima === Ajustes.valor('clima_salv_max'), `${delClima}`);
    // Y el tick normal sigue sin contarlos: con el tope lleno no nace ninguno corriente mas.
    Ajustes.guarda('salv_probabilidad', 1);
    const r = Salvamento.tick([seco], fin + 2000, azarCon(3));
    comprueba('el tick normal no los cuenta para su tope', r.nuevos.filter((x) => x.medio === 'tierra').length === 0
        && Salvamento.deLPlaneta(seco.id).filter((x) => !x.campana && x.medio === 'tierra').length === normales);
    Ajustes.guarda('clima_salv_max', 0);
    const lleno = Clima.siembraTras([seco], fin + 10 * VMS, fin + 200 * VMS, azarCon(9));
    comprueba('con clima_salv_max 0 no deja nada', lleno.length === 0);
    Ajustes.guarda('clima_salv_max', 2);
}

console.log('--- La ventisca y el radar');
{
    comprueba('sin ventisca, todo el alcance', Clima.mermaRadar(0) === 1);
    comprueba(`en plena ventisca, ${Ajustes.valor('clima_ventisca_radar')}`, Math.abs(Clima.mermaRadar(1) - Ajustes.valor('clima_ventisca_radar')) < 1e-12);
    comprueba('a media ventisca, a medias', Math.abs(Clima.mermaRadar(0.5) - (1 + Ajustes.valor('clima_ventisca_radar')) / 2) < 1e-12);
    let polar = null;
    for (const sis of M.sistemas(14)) {
        polar = M.planetas(sis).find((p) => !p.gaseoso && p.perfil && p.perfil.comarcas
            && (p.perfil.comarcas.polar === 'aurora' || (!p.perfil.comarcas.polar && (p.perfil.comarcas.tipos || []).includes('aurora'))));
        if (polar) break;
    }
    if (polar) {
        const reg = Comarcas.regiones(polar);
        const i = reg.tip.findIndex((t, k) => t === Comarcas.CLAVES.indexOf('aurora') && Clima.pliega(Comarcas.pesos(polar, reg.cen[k])).aurora > 0.5);
        const wV = ventanaCon((w) => Clima.fuerzaVentana('aurora', w) > 0);
        const c = i >= 0 ? Clima.en(polar, reg.cen[i], (wV + 0.5) * VMS) : null;
        comprueba(`en las dunas de la aurora de ${polar.name}, la ventisca ciega el radar`, c && c.ventisca > 0.4 && Clima.mermaRadar(c.ventisca) < 0.75,
            c ? `ventisca ${c.ventisca.toFixed(2)} -> radar al ${Math.round(Clima.mermaRadar(c.ventisca) * 100)} %` : 'sin region de aurora');
    } else comprueba('hay un planeta con aurora', false);
}

console.log('--- El parte del tiempo en la radio');
if (seco) {
    const antesDe = (wTormenta - 0.2) * VMS;   // la tormenta empieza en 12 min (con ventanas de 10)
    const pr = Clima.pronostico([seco], antesDe, 30 * 60000).filter((x) => x.episodio === 'tormenta');
    comprueba('el pronostico ve la tormenta que viene y sus pueblos', pr.length === 1 && pr[0].pueblos.length > 0 && !pr[0].enCurso,
        pr.length ? `${pr[0].nombre} en ${pr[0].enMin} min sobre ${pr[0].pueblos.join(', ')}` : '');
    const ctx = { memoria: { frases: [] }, azar: azarCon(4) };
    const texto = Guiones.tiempo(pr, ctx);
    comprueba('el locutor la anuncia con el pueblo y el planeta', pr.length && texto.includes(pr[0].pueblos[0]) && /tormenta de polvo/i.test(texto), `"${texto}"`);
    const sigue = Guiones.tiempo(Clima.pronostico([seco], enTormenta, 30 * 60000).filter((x) => x.episodio === 'tormenta'), ctx);
    comprueba('y si ya esta encima, la da por empezada', /sigue|continúa|no afloja|en curso|siguen/i.test(sigue), `"${sigue}"`);
    comprueba('sin nada que contar, calla (o cuenta la calma si se le pide)', Guiones.tiempo([], ctx) === '' && Guiones.tiempo([], ctx, true) !== '');
    // En la emisora: cada radio_tiempo_min, entre dos temas.
    let reloj = T0;
    const loc = {
        pide(t) { return { estado: 'listo', archivo: 'v.mp3', duracion: 5000 + t.length * 50, texto: t }; },
        olvida() {}, resumen() { return {}; },
    };
    const bib = {
        elige() { return { archivo: 't.mp3', titulo: 'Tema', duracion: 150000 }; },
        cortinilla() { return { archivo: 'c.mp3', titulo: 'S', duracion: 4000 }; },
    };
    const cfg = Config.normaliza({ boletinMin: 0, relleno: 0 });
    let consultas = 0;
    const mundo = { ciudades: 1, sistemas: 1, roles: [], clima: (ahora) => { consultas++; return Clima.pronostico([seco], antesDe + (ahora - T0) * 0, 30 * 60000); } };
    const em = new Emisora(bib, loc, () => cfg, azarCon(5));
    const segs = [];
    for (reloj = T0; reloj < T0 + 70 * 60000; reloj += 1000) {
        if (em.tick(reloj, [], mundo) && em.actual) segs.push(Object.assign({}, em.actual));
    }
    const partes = segs.filter((s) => s.clase === 'tiempo');
    comprueba(`la emisora da el parte cada ${Ajustes.valor('radio_tiempo_min')} min`, partes.length >= 3 && partes.length <= 4,
        `${partes.length} partes en setenta minutos, ${consultas} consultas`);
    comprueba('con su titulo', partes.length && partes[0].titulo === 'El tiempo');
}

console.log('--- El temporal y las existencias de los pueblos');
if (seco) {
    const pueblo = Clima.pueblosEn(seco, 'sabana')[0];
    const otro = seco.puestos.find((p) => Clima.en(seco, dir(p), enTormenta).fuerza === 0);
    const mundo = { puestos: seco.puestos.map((p) => ({ puesto: p, planeta: Object.assign(seco, { seguridad: 1 }) })), saltos: () => 0 };
    const st = (p) => Contratos.existencias(p);
    const media = (o) => { const v = Object.values(o); return v.reduce((a, b) => a + b, 0) / Math.max(1, v.length); };
    const t0 = Contratos.temporal(pueblo, seco, enTormenta);
    comprueba(`en plena tormenta ${pueblo.nombre} gasta mas`, t0.mult > 1.5 && t0.episodio === 'tormenta', `×${t0.mult.toFixed(2)}`);
    comprueba('en calma, al ritmo de siempre', Contratos.temporal(pueblo, seco, enCalma).mult === 1);
    const a0 = media(st(pueblo)), b0 = otro ? media(st(otro)) : 0;
    Contratos.consume(mundo, 0.5, enCalma);
    const a1 = media(st(pueblo)), b1 = otro ? media(st(otro)) : 0;
    Contratos.consume(mundo, 0.5, enTormenta);
    const a2 = media(st(pueblo)), b2 = otro ? media(st(otro)) : 0;
    comprueba('media hora de tormenta vacia la despensa mas que media hora de calma', (a1 - a2) > (a0 - a1) * 1.5,
        `calma -${(a0 - a1).toFixed(1)}, tormenta -${(a1 - a2).toFixed(1)}`);
    if (otro) comprueba(`el pueblo de fuera (${otro.nombre}) gasta igual`, Math.abs((b0 - b1) - (b1 - b2)) < 1e-9);
    // Unas horas de tormenta: el pueblo queda por debajo de lo urgente y sus contratos lo dicen.
    for (let i = 0; i < 12; i++) Contratos.consume(mundo, 0.5, enTormenta);
    comprueba('tras unas horas de temporal sus existencias son urgentes', Object.values(st(pueblo)).some((v) => v < Ajustes.valor('stock_urgente')),
        JSON.stringify(st(pueblo)));
    Contratos.repone(mundo, enTormenta);
    const hacia = [];
    for (const x of mundo.puestos) for (const o of Contratos.ofertas(x.puesto.id)) if (o.destino === pueblo.id) hacia.push(o);
    const urg = hacia.filter((o) => o.urgente);
    comprueba('salen contratos de DEMANDA URGENTE hacia el pueblo', urg.length > 0, `${urg.length} de ${hacia.length}`);
    comprueba('y dicen que es por la tormenta', urg.length && urg.every((o) => o.clima === 'tormenta de polvo'), urg.map((o) => o.clima).join(', '));
}

console.log(fallos ? `\n${fallos} FALLOS` : '\nTODO CORRECTO');
process.exit(fallos ? 1 : 0);
