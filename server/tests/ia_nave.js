/**
 * LA IA DE LA NAVE
 *
 *     node server/tests/ia_nave.js
 *
 * Sin servidor ni F5: un reloj falso, un locutor falso y un mapa de naves
 * de mentira. Se mide:
 *
 *   - que las frases de fabrica estan bien: todas las situaciones tienen
 *     algo que decir, las frecuentes muchas variantes, y nada que F5 lea
 *     mal (cifras sueltas, exclamaciones),
 *   - que no repite, que respeta las etapas, las esperas y la pausa, y que
 *     un aviso urgente no espera a nada,
 *   - que los huecos salen en palabras y solo cuando tienen sentido,
 *   - y que el servidor ve los momentos solo: despegue, aterrizaje (y el
 *     brusco), que te fijen, escudo, casco, misiles y salvas, la
 *     bienvenida; que sin voz sale el subtitulo; y que recuerda al capitan.
 */

const fs = require('fs');
const os = require('os');
const path = require('path');
process.env.NAVES_DATA = fs.mkdtempSync(path.join(os.tmpdir(), 'naves_ia_'));

const Frases = require('../ia_nave/frases.js');
const Config = require('../ia_nave/config.js');
const { Cerebro, pilotoNuevo, femenina } = require('../ia_nave/cerebro.js');

let fallos = 0;
function comprueba(nombre, cond, detalle = '') {
    if (cond) console.log('  OK   ' + nombre + '   ' + detalle);
    else { fallos++; console.log('  MAL  ' + nombre + '   ' + detalle); }
}

const cfg = Config.normaliza({});
const frases = Frases.normaliza({});
const siempre = () => 0;   // azar que siempre dice que si (y elige la primera libre)


console.log('');
console.log('--- Las frases de fabrica ---');
{
    const vacios = Object.entries(frases).filter(([, m]) => !m.datos.length).map(([id]) => id);
    comprueba('todas las situaciones tienen algo que decir', vacios.length === 0, vacios.join(', '));
    const frecuentes = { despegue: 15, aterrizaje: 10, aterrizaje_brusco: 12, ataque: 12, misil_entrante: 10,
        escudo: 5, casco: 8, casco_critico: 8, curvatura: 12, carga_cargada: 8, entrega: 8 };
    const cortos = Object.entries(frecuentes).filter(([id, n]) => frases[id].datos.length < n)
        .map(([id, n]) => id + ' ' + frases[id].datos.length + '/' + n);
    comprueba('las situaciones frecuentes tienen muchas variantes', cortos.length === 0, cortos.join(', ') || 'todas');
    comprueba('despegue, aterrizaje y ataque, con remates de sobra',
        frases.despegue.remates.length >= 20 && frases.aterrizaje.remates.length >= 15 && frases.ataque.remates.length >= 15);
    const todas = Object.values(frases).flatMap((m) => m.datos.concat(m.remates)).map((l) => Frases.lee(l, [1]).texto);
    const malas = todas.filter((t) => /\d/.test(t.replace(/\{\w+\}/g, '')) || /!/.test(t));
    comprueba('nada que F5 lea mal: ni cifras sueltas ni exclamaciones', malas.length === 0, malas.slice(0, 2).join(' | '));
    const huecosRaros = todas.flatMap(Frases.huecos)
        .filter((k) => !['creditos', 'misiles', 'horas', 'vuelos', 'entregas', 'derribado', 'bruscos', 'criminal', 'cajasRotas', 'fallidos', 'nombre', 'firma', 'km'].includes(k));
    comprueba('solo huecos que el servidor sabe rellenar', huecosRaros.length === 0, huecosRaros.join(', '));
    comprueba('lo que no lleva cifras se puede grabar de antemano', Frases.fijas(frases).length > 300,
        Frases.fijas(frases).length + ' piezas');
    const editado = Frases.normaliza({ despegue: { prob: 7, datos: ['Uno.', '', 'E3|Tres.'] }, inventado: { datos: ['x'] } });
    comprueba('lo que llega del admin se pone en forma', editado.despegue.prob === 1
        && editado.despegue.datos.length === 2 && !editado.inventado && editado.aterrizaje.datos.length === frases.aterrizaje.datos.length);
}


console.log('');
console.log('--- Cuando habla y que dice ---');
{
    const cer = new Cerebro(() => frases, () => Object.assign({}, cfg, { pausaSeg: 0 }), siempre);
    const p = Object.assign(pilotoNuevo(), { vuelos: 20 });
    comprueba('etapas: fria, familiar, veterana',
        cer.etapa(pilotoNuevo()) === 1 && cer.etapa(p) === 2
        && cer.etapa(Object.assign(pilotoNuevo(), { vuelos: 60, entregas: 10 })) === 3);

    // Diez despegues seguidos, sin esperas: diez frases distintas.
    const sinEsperas = Object.assign({}, frases, { despegue: Object.assign({}, frases.despegue, { esperaSeg: 0 }) });
    const cer2 = new Cerebro(() => sinEsperas, () => Object.assign({}, cfg, { pausaSeg: 0 }), siempre);
    const dichos = [];
    for (let i = 0; i < 12; i++) {
        const r = cer2.decide('despegue', p, 1000 * i, {});
        p._finHabla = 0;
        dichos.push(r.partes.join(' '));
    }
    comprueba('no repite: doce despegues, doce frases', new Set(dichos).size === 12, dichos[0] + ' / ' + dichos[1]);
    comprueba('con el remate detras', dichos.every((d) => d.split('.').length > 2));

    const novato = pilotoNuevo();
    const r1 = [];
    for (let i = 0; i < 6; i++) { const r = cer2.decide('despegue', novato, 1000 * i, {}); novato._finHabla = 0; r1.push(r); }
    comprueba('en etapa fria no hay remates', r1.every((r) => r.partes.length === 1), r1[0].partes[0]);

    const e3 = Frases.normaliza({}).ataque.datos.filter((l) => l.startsWith('E3|')).map((l) => Frases.lee(l).texto);
    const ataques = [];
    const p2 = Object.assign(pilotoNuevo(), { vuelos: 20 });
    const sinEsperaAtaque = Object.assign({}, frases, { ataque: Object.assign({}, frases.ataque, { esperaSeg: 0 }) });
    const cer3 = new Cerebro(() => sinEsperaAtaque, () => cfg, siempre);
    for (let i = 0; i < 20; i++) ataques.push(cer3.decide('ataque', p2, 1000 * i, {}).partes[0]);
    comprueba('las frases de veterano no salen antes de tiempo', !ataques.some((a) => e3.includes(a)));

    // Espera del momento y pausa general.
    const cer4 = new Cerebro(() => frases, () => cfg, siempre);
    const p3 = Object.assign(pilotoNuevo(), { vuelos: 20 });
    comprueba('habla', !!cer4.decide('despegue', p3, 0, {}));
    comprueba('pero no vuelve a comentar el despegue en seguida', !cer4.decide('despegue', p3, 30000, {}));
    comprueba('ni otra cosa no urgente mientras dure la pausa', !cer4.decide('aterrizaje', p3, 10000, {}));
    comprueba('un aviso urgente no espera a nada', !!cer4.decide('misil_entrante', p3, 1000, {}));
    p3.nivel = 'silenciada';
    comprueba('silenciada, calla hasta en lo urgente', !cer4.decide('casco_critico', p3, 900000, {}));

    // Huecos.
    const cer5 = new Cerebro(() => ({ x: { activo: true, prob: 1, probRemate: 0, esperaSeg: 0, datos: ['Van {cajasRotas} cajas rotas.'], remates: [] },
        y: { activo: true, prob: 1, probRemate: 0, esperaSeg: 0, datos: ['Recompensa: {creditos} créditos.'], remates: [] } }),
    () => Object.assign({}, cfg, { pausaSeg: 0 }), siempre);
    comprueba('un contador por debajo de dos no se dice', !cer5.decide('x', Object.assign(pilotoNuevo(), { cajasRotas: 1 }), 0, {}));
    const r21 = cer5.decide('x', Object.assign(pilotoNuevo(), { cajasRotas: 21 }), 0, {});
    comprueba('en palabras y en femenino', r21 && r21.partes[0] === 'Van veintiuna cajas rotas.', r21 && r21.partes[0]);
    const rc = cer5.decide('y', pilotoNuevo(), 0, { creditos: 150 });
    comprueba('los creditos, en palabras', rc && rc.partes[0] === 'Recompensa: ciento cincuenta créditos.', rc && rc.partes[0]);
    comprueba('femenina(): doscientas, una', femenina('doscientos') === 'doscientas' && femenina('veintiún') === 'veintiuna');

    // Sin cifras en la voz: si el momento tiene alguna fija, siempre una fija.
    let azarV = 0;
    const cer6 = new Cerebro(() => ({ z: { activo: true, prob: 1, probRemate: 0, esperaSeg: 0,
        datos: ['Cobrados {creditos} créditos.', 'Recompensa cobrada.', 'Van {creditos} créditos.'], remates: [] } }),
    () => Object.assign({}, cfg, { pausaSeg: 0 }), () => { azarV = (azarV + 0.37) % 1; return azarV; });
    const dichas6 = [];
    for (let i = 0; i < 20; i++) { const r = cer6.decide('z', pilotoNuevo(), i * 1000, { creditos: 300 }); if (r) dichas6.push(r.partes[0]); }
    comprueba('con una fija a mano, nunca la de cifras', dichas6.length > 0 && dichas6.every((t) => t === 'Recompensa cobrada.'),
        dichas6.find((t) => t !== 'Recompensa cobrada.') || '');
    // Y los momentos que eran solo de cifras ya tienen fijas.
    const todas6 = Config.leeFrases();
    const soloHuecos = Object.entries(todas6).filter(([, m]) => m.datos.length
        && m.datos.every((l) => /\{\w+\}/.test(Frases.lee(l).texto))).map(([id]) => id);
    comprueba('ningun momento depende de una frase con cifras o nombres', soloHuecos.length === 0, soloHuecos.join(', '));
}


console.log('');
console.log('--- El servidor ve los momentos solo ---');
{
    let reloj = Date.UTC(2026, 8, 29, 12, 0, 0);
    Date.now = () => reloj;
    const IA = require('../ia_nave/index.js');
    const mandados = [];
    // Locutor falso: todo listo al instante, salvo lo que diga `lento`.
    const lento = new Set();
    const locutor = {
        pide(t) {
            return lento.has(t) ? { estado: 'pendiente' } : { estado: 'listo', archivo: 'voz/x.mp3', duracion: 2000, texto: t };
        },
        tiene: () => true, libre: () => false, salud: () => {}, resumen: () => ({}),
    };
    IA.inicia({ envia: (id, m) => mandados.push(Object.assign({ para: id }, m)), locutor, azar: siempre,
        seguridadDe: (s) => (s === 'Rens' ? 0.2 : 1) });
    // Sin pausa entre frases: aqui interesa ver que detecta cada momento.
    Config.escribeJson(Config.ARCHIVOS.config, Object.assign(Config.normaliza({}), { pausaSeg: 0 }));

    const naves = new Map();
    const yo = { id: 'p1', token: 'tok1', name: 'Kira', isNPC: false, systemId: 'Jita', isLanded: true, isWarping: false,
        shield: 100, maxShield: 100, hull: 100, maxHull: 100 };
    naves.set('p1', yo);
    const avanza = (ms) => { for (let t = 0; t < ms; t += 250) { reloj += 250; IA.tick(reloj, naves); } };
    const ultimo = () => mandados[mandados.length - 1] || {};
    const de = (m) => mandados.filter((x) => x.momento === m);

    IA.entra(yo);
    avanza(6000);
    comprueba('al entrar, la bienvenida a los pocos segundos', de('bienvenida').length === 1,
        de('bienvenida').length ? '"' + de('bienvenida')[0].partes.map((x) => x.texto).join(' ') + '"' : '');
    comprueba('...con su voz', de('bienvenida').length && de('bienvenida')[0].partes[0].archivo === 'voz/x.mp3');

    // Mientras habla no comenta otra cosa (salvo avisos): se le deja acabar.
    avanza(5000);
    yo.isLanded = false;
    avanza(5000);
    comprueba('despegue', de('despegue').length === 1, de('despegue').length ? de('despegue')[0].partes.map((x) => x.texto).join(' ') : '');

    yo.isLanded = true;
    avanza(5000);
    comprueba('aterrizaje limpio', de('aterrizaje').length === 1);

    // Uno brusco: el golpe llega en el mismo tic que el contacto.
    yo.isLanded = false;
    avanza(5000);
    yo.isLanded = true;
    IA.impactoAterrizaje(yo, 9.5);
    avanza(3000);
    comprueba('aterrizaje brusco', de('aterrizaje_brusco').length === 1,
        de('aterrizaje_brusco').length ? '"' + de('aterrizaje_brusco')[0].partes[0].texto + '"' : '');
    comprueba('...y lo cuenta en su recuerdo', IA._interno().pilotos.tok1.bruscos === 1 && IA._interno().pilotos.tok1.vuelos === 2);

    avanza(5000);
    yo.isLanded = false;
    yo.isWarping = true;
    avanza(1000);
    comprueba('curvatura', de('curvatura').length === 1);
    yo.isWarping = false;

    // Que te fijen: una vez, no mientras sigue fijando.
    const pirata = { id: 'n1', isNPC: true, systemId: 'Jita', lockedTargetId: 'p1' };
    naves.set('n1', pirata);
    avanza(5000);
    comprueba('un pirata nos fija: aviso', de('ataque').length === 1,
        de('ataque').length ? '"' + de('ataque')[0].partes.map((x) => x.texto).join(' ') + '"' : '');
    comprueba('solo una vez mientras siga fijandonos', de('ataque').length === 1);
    comprueba('es urgente', de('ataque')[0] && de('ataque')[0].urgente === true);

    yo.shield = 0;
    avanza(500);
    comprueba('escudo abajo', de('escudo').length === 1);
    yo.hull = 50;
    avanza(500);
    yo.hull = 20;
    avanza(500);
    comprueba('casco tocado y luego critico', de('casco').length === 1 && de('casco_critico').length === 1);

    // Dos misiles casi a la vez: una salva, no dos avisos.
    reloj += 20000;
    IA.misil(pirata, yo);
    IA.misil(pirata, yo);
    avanza(1000);
    comprueba('dos misiles juntos: una salva', de('misiles_salva').length === 1 && de('misil_entrante').length === 0);

    // Sin voz: el aviso urgente sale como subtitulo a los pocos segundos.
    reloj += 30000;
    for (const m of Object.values(Config.leeFrases().misil_entrante.datos)) lento.add(Frases.lee(m).texto);
    IA.misil(pirata, yo);
    avanza(1000);
    comprueba('sin voz aun no sale', de('misil_entrante').length === 0);
    avanza(3000);
    const sub = de('misil_entrante')[0];
    comprueba('pero a los pocos segundos sale el subtitulo', sub && sub.partes[0].archivo === '' && sub.partes[0].texto.length > 0,
        sub ? '"' + sub.partes[0].texto + '"' : '');

    // Salto a un sistema de seguridad baja.
    naves.delete('n1');
    reloj += 60000;
    yo.systemId = 'Rens';
    avanza(1000);
    comprueba('salto a seguridad baja: aviso', de('seguridad_baja').length === 1);

    // Muerte: cuenta.
    IA.evento(yo, 'muerte');
    comprueba('la muerte se cuenta en su recuerdo', IA._interno().pilotos.tok1.derribado === 1);

    // Silenciada no dice nada.
    IA.nivel(yo, 'silenciada');
    const antes = mandados.length;
    reloj += 60000;
    yo.shield = 100;
    avanza(500);
    yo.shield = 0;
    avanza(500);
    comprueba('silenciada, calla', mandados.length === antes);
    comprueba('un nivel inventado no se acepta', IA.nivel(yo, 'grita') === false && IA.nivelDe(yo) === 'silenciada');

    // Lo que recuerda va a disco, sin lo de esta sesion.
    IA.guarda();
    const disco = Config.leeJson(Config.ARCHIVOS.pilotos, {});
    comprueba('el recuerdo se guarda en disco', disco.tok1 && disco.tok1.vuelos === 3 && disco.tok1.nivel === 'silenciada'
        && !Object.keys(disco.tok1).some((k) => k.startsWith('_')), JSON.stringify(disco.tok1 || {}).slice(0, 120));
    comprueba('todos los mensajes van a su piloto', mandados.every((m) => m.para === 'p1' && m.type === 's_ia'));
}

console.log('');
console.log(fallos === 0 ? 'TODO CORRECTO' : fallos + ' FALLOS');
process.exit(fallos === 0 ? 0 : 1);
