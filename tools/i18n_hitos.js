/**
 * Traduccion de los hitos (server/hitos_tipos.js): nombres, firmas del radar
 * y frases de bitacora. Los nombres salen de plantillas + listas, asi que se
 * generan aqui: los huecos de codigo ({codigo}, {num}) quedan como plantilla
 * {{0}}, y los de palabras (apellido, epiteto, apodo, bestia, nave) se
 * enumeran como textos exactos (asi no hace falta casar plantillas cortas).
 *
 *   node tools/i18n_hitos.js     -> server/i18n/en/hitos.json
 *                                   client/i18n/en/servidor_hitos.json
 */
'use strict';
const fs = require('fs');
const path = require('path');
const H = require('../server/hitos_tipos.js');

const src = fs.readFileSync(path.join(__dirname, '..', 'server', 'hitos_tipos.js'), 'utf8');
function lista(nombre) {
    const m = src.match(new RegExp('const ' + nombre + ' = \\[([\\s\\S]*?)\\];'));
    return eval('[' + m[1] + ']');
}
const L = {
    nave: lista('NAVES'), apellido: lista('APELLIDOS'), epiteto: lista('EPITETOS'),
    apodo: lista('APODOS'), bestia: lista('BESTIAS'),
};

// Las palabras de las listas (los apellidos y las naves son nombres propios: tal cual).
const EPITETO = {
    'de los Siete Ecos': 'of the Seven Echoes', 'del Último Sol': 'of the Last Sun', 'de la Marea Quieta': 'of the Still Tide',
    'de los Que Esperan': 'of Those Who Wait', 'del Viento Sordo': 'of the Deaf Wind', 'de la Ceniza Blanca': 'of the White Ash',
    'de las Mil Voces': 'of the Thousand Voices', 'del Ojo Cerrado': 'of the Closed Eye', 'de la Puerta Baja': 'of the Low Gate',
    'del Silencio Largo': 'of the Long Silence', 'de la Sed': 'of Thirst', 'del Primer Frío': 'of the First Cold',
    'de los Nombres Borrados': 'of the Erased Names', 'de la Luz Doblada': 'of the Bent Light', 'del Rumor': 'of the Murmur',
    'de las Dos Sombras': 'of the Two Shadows', 'del Paso Lento': 'of the Slow Step', 'de la Lluvia Seca': 'of the Dry Rain',
    'del Eco Roto': 'of the Broken Echo', 'de los Hijos del Polvo': 'of the Children of Dust', 'de la Espera': 'of the Waiting',
    'del Hueso Blanco': 'of the White Bone', 'de la Brasa Fría': 'of the Cold Ember', 'del Agua Vieja': 'of the Old Water',
};
const APODO = {
    'el Viejo': 'the Old One', 'la Ronca': 'the Hoarse', 'Tartamudo': 'Stutterer', 'la Puntual': 'the Punctual',
    'el Gruñón': 'the Grumbler', 'la Abuela': 'Granny', 'el Terco': 'the Stubborn', 'Bostezo': 'Yawn', 'la Viuda': 'the Widow',
    'el Mudo': 'the Mute', 'la Silbadora': 'the Whistler', 'Cascarrabias': 'Crosspatch', 'el Insomne': 'the Sleepless',
    'la Tímida': 'the Shy One', 'el Obispo': 'the Bishop', 'Medianoche': 'Midnight', 'el Sastre': 'the Tailor',
    'la Chismosa': 'the Gossip', 'Remolón': 'Slowpoke', 'la Novia': 'the Bride', 'el Contable': 'the Accountant',
    'Siete Vidas': 'Nine Lives', 'la Duquesa': 'the Duchess', 'el Sordo': 'the Deaf One', 'Madrugada': 'Daybreak',
    'el Notario': 'the Notary', 'la Coja': 'the Limper', 'Tres Dedos': 'Three Fingers',
};
const BESTIA = {
    'gran rumiante': 'great grazer', 'leviatán de arena': 'sand leviathan', 'coloso sin nombre': 'nameless colossus',
    'devorador de rocas': 'rock devourer', 'gigante de cuernos': 'horned giant', 'arador de las llanuras': 'plains plougher',
    'pastor de las nubes': 'cloud shepherd', 'gusano de costillas': 'ribbed worm', 'titán del valle': 'valley titan',
    'buey de ceniza': 'ash ox',
};

// Plantilla en español -> en ingles, con los mismos {huecos}.
const NOMBRES = {
    'Cápsula de escape del {nave}': 'Escape pod from the {nave}',
    'Lanzadera {codigo} estrellada': 'Crashed shuttle {codigo}',
    'Caza derribado «{nave}»': 'Downed fighter «{nave}»',
    'Satélite caído {codigo}': 'Fallen satellite {codigo}',
    'Sonda {codigo}': 'Probe {codigo}',
    'Contenedor de suministros {codigo}': 'Supply container {codigo}',
    'Torre de comunicaciones {apellido}': '{apellido} comms tower',
    'Repetidor {apellido}-{num}': '{apellido}-{num} relay',
    'Faro de navegación {codigo}': 'Navigation beacon {codigo}',
    'Estación meteorológica {apellido}': '{apellido} weather station',
    'Huerto solar {codigo}': 'Solar farm {codigo}',
    'Generador abandonado {codigo}': 'Abandoned generator {codigo}',
    'Campamento de los {apellido}': 'The {apellido} family camp',
    'Campamento de prospección {apellido}': '{apellido} prospecting camp',
    'Desguace de {apellido}': "{apellido}'s scrapyard",
    'Refugio de cazadores {apellido}': '{apellido} hunters\' shelter',
    'Mina {apellido}': '{apellido} Mine',
    'Pozo de extracción {codigo}': 'Extraction well {codigo}',
    'Excavadora {codigo} abandonada': 'Abandoned excavator {codigo}',
    'Obra parada de {apellido}': "{apellido}'s abandoned works",
    'Oleoducto roto {codigo}': 'Broken pipeline {codigo}',
    'Monolito {epiteto}': 'Monolith {epiteto}',
    'Monolito de {apellido}': "{apellido}'s Monolith",
    'La Aguja {epiteto}': 'The Needle {epiteto}',
    'Obelisco {epiteto}': 'Obelisk {epiteto}',
    'Obelisco {codigo}': 'Obelisk {codigo}',
    'Obelisco de {apellido}': "{apellido}'s Obelisk",
    'Círculo {epiteto}': 'Circle {epiteto}',
    'Corro de {apellido}': "{apellido}'s Ring",
    'Las Piedras {epiteto}': 'The Stones {epiteto}',
    'Puerta {epiteto}': 'Gate {epiteto}',
    'Arco {epiteto}': 'Arch {epiteto}',
    'Umbral de {apellido}': "{apellido}'s Threshold",
    'El Guardián {epiteto}': 'The Guardian {epiteto}',
    'El Centinela {epiteto}': 'The Sentinel {epiteto}',
    'La Estatua de {apellido}': 'The Statue of {apellido}',
    'Escalinata {epiteto}': 'Stairway {epiteto}',
    'Zigurat {epiteto}': 'Ziggurat {epiteto}',
    'Terrazas de {apellido}': "{apellido}'s Terraces",
    'Columnas {epiteto}': 'Columns {epiteto}',
    'Pórtico {epiteto}': 'Portico {epiteto}',
    'Columnas de {apellido}': "{apellido}'s Columns",
    'Arco de {apellido}': "{apellido}'s Arch",
    'Chimeneas {epiteto}': 'Chimneys {epiteto}',
    'Chimeneas de {apellido}': "{apellido}'s Chimneys",
    'Las Agujas {epiteto}': 'The Needles {epiteto}',
    'Géiser {apodo}': 'Geyser {apodo}',
    'Géiser de {apellido}': "{apellido}'s Geyser",
    'Géiser {epiteto}': 'Geyser {epiteto}',
    'Cristales {epiteto}': 'Crystals {epiteto}',
    'Drusa de {apellido}': "{apellido}'s Druse",
    'El Jardín {epiteto}': 'The Garden {epiteto}',
    'Roca {apodo}': 'Rock {apodo}',
    'Piedra de {apellido}': "{apellido}'s Stone",
    'La Roca {epiteto}': 'The Rock {epiteto}',
    'Cráter {apellido}': '{apellido} Crater',
    'Fumarolas {epiteto}': 'Fumaroles {epiteto}',
    'Fumarolas de {apellido}': "{apellido}'s Fumaroles",
    'Los Humos {epiteto}': 'The Smokes {epiteto}',
    'Cueva {epiteto}': 'Cave {epiteto}',
    'Cueva de {apellido}': "{apellido}'s Cave",
    'La Boca {epiteto}': 'The Mouth {epiteto}',
    'Esqueleto del {bestia}': 'Skeleton of the {bestia}',
    'Blindado {codigo}': 'Armored vehicle {codigo}',
    'Búnker {codigo}': 'Bunker {codigo}',
    'Línea {apellido}': '{apellido} Line',
    'Batería caída {codigo}': 'Fallen battery {codigo}',
    'Puesto de control {codigo}': 'Checkpoint {codigo}',
    'Andador «{nave}»': 'Walker «{nave}»',
    'Baliza de socorro {codigo}': 'Distress beacon {codigo}',
    'Dron {codigo} caído': 'Downed drone {codigo}',
    'Punto de muestreo {codigo}': 'Sampling point {codigo}',
    'Laboratorio de campaña {apellido}': '{apellido} field laboratory',
};
const TRAD = { epiteto: EPITETO, apodo: APODO, bestia: BESTIA };

const FIRMAS = {
    'un eco metálico': 'a metallic echo', 'una fuente de calor': 'a heat source', 'una emisión de energía': 'an energy emission',
    'una baliza de socorro': 'a distress beacon', 'una anomalía mineral': 'a mineral anomaly', 'una firma biológica': 'a biological signature',
    'algo que no sé clasificar': "something I can't classify",
};

const BITACORA = {
    'Último registro: «Perdemos altitud. Si alguien oye esto, no os acerquéis por el norte».': 'Last entry: «Losing altitude. If anyone hears this, stay away from the north».',
    'La caja negra sigue grabando. Lleva años grabando viento.': 'The black box is still recording. It has been recording wind for years.',
    'En el asiento del piloto, una taza. Alguien pensaba volver a por ella.': "On the pilot's seat, a mug. Someone meant to come back for it.",
    'El código de transpondedor no está en ningún registro oficial. Curioso.': "The transponder code isn't in any official registry. Curious.",
    'Las marcas del casco dicen que no se cayó: lo bajaron.': "The marks on the hull say it didn't fall: it was brought down.",
    'Hay huellas alrededor, antiguas. Alguien vino antes que tú y se llevó lo bueno. Casi todo.': 'There are old footprints around. Someone came before you and took the good stuff. Almost all of it.',
    'El manifiesto de carga lista «material sensible». El material sensible no está.': "The cargo manifest lists «sensitive material». The sensitive material isn't here.",
    'Una nota pegada al panel: «No toques el botón rojo». El botón rojo está pulsado.': 'A note stuck to the panel: «Don\'t touch the red button». The red button is pressed.',
    'El equipo aún emite un pitido cada once minutos, a nadie.': 'The equipment still beeps every eleven minutes, to no one.',
    'El último técnico dejó escrito el turno siguiente. Nadie vino a cubrirlo.': 'The last technician wrote down the next shift. Nobody came to cover it.',
    'Los registros de tráfico se cortan de golpe, el mismo día, a la misma hora.': 'The traffic logs stop abruptly, on the same day, at the same hour.',
    'Hay un mensaje en bucle, cifrado, de cuatro segundos. Lleva años repitiéndose.': 'There is a looping message, encrypted, four seconds long. It has been repeating for years.',
    'El libro de mantenimiento termina con una palabra: «otra vez».': 'The maintenance log ends with one word: «again».',
    'Alguien grabó sus iniciales en la base. Y debajo, una fecha que todavía no ha llegado.': "Someone carved their initials into the base. And below, a date that hasn't come yet.",
    'Las brasas están frías, pero no tanto.': 'The embers are cold, but not that cold.',
    'Una olla, tres cuencos, dos cucharas. Cuentas que no salen.': "A pot, three bowls, two spoons. The numbers don't add up.",
    'En la lona, a mano: «Volvemos con la lluvia».': 'On the canvas, by hand: «Back with the rain».',
    'Un mapa dibujado en una piel, con una cruz que no coincide con nada que conozcas.': "A map drawn on a hide, with a cross that matches nothing you know.",
    'Alguien dejó la radio encendida en un canal vacío. Por si acaso.': 'Someone left the radio on, on an empty channel. Just in case.',
    'Hay una apuesta escrita con tiza en una caja. La ganó «Tuerto». Nadie sabe a qué.': 'There is a bet chalked on a crate. «One-Eye» won it. Nobody knows what for.',
    'La veta se agotó o se asustaron: las dos cosas dejan el mismo silencio.': 'Either the vein ran out or they got scared: both leave the same silence.',
    'El parte del último turno: «Ruidos en el nivel 3. Seguimos».': 'The last shift report: «Noises on level 3. Carrying on».',
    'Las vagonetas siguen cargadas. Nadie se va sin cobrar, salvo con prisa.': 'The carts are still loaded. Nobody leaves without getting paid, unless in a hurry.',
    'Un casco con una pegatina de un equipo deportivo que ya no existe.': 'A helmet with a sticker of a sports team that no longer exists.',
    'El contrato de explotación tenía cincuenta años. Duró cuatro.': 'The mining lease was for fifty years. It lasted four.',
    'Los glifos repiten la misma figura: algo que mira hacia arriba.': 'The glyphs repeat the same figure: something looking upwards.',
    'Nadie sabe quién lo levantó. Todos los que lo estudiaron discreparon con entusiasmo.': 'Nobody knows who raised it. Everyone who studied it disagreed enthusiastically.',
    'La piedra está tibia al tacto, también de noche.': 'The stone is warm to the touch, even at night.',
    'A cierta hora, la sombra señala exactamente hacia la ciudad más cercana. O es casualidad, o no.': "At a certain hour, the shadow points exactly at the nearest city. Either it's chance, or it isn't.",
    'Hay ofrendas recientes: monedas, un tornillo, una foto doblada.': 'There are recent offerings: coins, a bolt, a folded photo.',
    'La inscripción traducida dice, más o menos: «Aquí no». No aclara qué.': "The translated inscription says, more or less: «Not here». It doesn't say what.",
    'El terreno cuenta su historia en capas. La de arriba eres tú, ahora mismo.': 'The ground tells its story in layers. The top one is you, right now.',
    'Los prospectores lo marcaron en sus mapas como «bonito, no rentable».': 'The prospectors marked it on their maps as «pretty, not profitable».',
    'Hay una placa conmemorativa a medio enterrar. El nombre está ilegible.': 'There is a half-buried memorial plaque. The name is illegible.',
    'Huele a azufre y a algo dulce que prefieres no investigar.': "It smells of sulfur and of something sweet you'd rather not investigate.",
    'Alguien escribió en la roca: «Estuve aquí». Debajo, otra letra: «Y yo».': 'Someone wrote on the rock: «I was here». Below, in other handwriting: «Me too».',
    'La munición sigue en su sitio. La guerra, no.': 'The ammunition is still in place. The war is not.',
    'En la pared, la cuenta de días con rayitas. Se para en 214.': 'On the wall, the days counted in tally marks. It stops at 214.',
    'Un parte de situación sin enviar: «Sin novedad». Hubo novedad.': 'An unsent situation report: «Nothing to report». There was something to report.',
    'Los blindajes llevan insignias de una facción que se disolvió antes de que nacieras.': 'The armor bears the insignia of a faction that dissolved before you were born.',
    'Las órdenes eran «mantener la posición». Se mantuvo. Ellos no.': 'The orders were «hold the position». The position held. They did not.',
    'El protocolo de la baliza pide auxilio en cuatro idiomas y en código. Nadie contestó en ninguno.': 'The beacon protocol calls for help in four languages and in code. Nobody answered in any of them.',
    'Los sensores registraron algo a las 03:12. Después, nada. Ni siquiera el ruido de fondo.': 'The sensors recorded something at 03:12. After that, nothing. Not even background noise.',
    'Las muestras están etiquetadas con cariño. Alguna con dibujitos.': 'The samples are labeled with care. Some with little drawings.',
    'El último informe acaba a mitad de frase: «Hemos observado que el».': 'The last report ends mid-sentence: «We have observed that the».',
    'Una pegatina en la puerta: «Cuidado: científicos trabajando (a veces)».': 'A sticker on the door: «Caution: scientists at work (sometimes)».',
};

// ------------------------------------------------------------ montaje
const out = {};
const usadas = new Set();
for (const t in H.TIPOS) { const n = H.TIPOS[t].nombre; (Array.isArray(n) ? n : [n]).forEach((x) => usadas.add(x)); }
for (const es of usadas) {
    const en = NOMBRES[es];
    if (!en) { console.log('SIN TRADUCIR', es); continue; }
    // Los huecos de palabras se enumeran; los de codigo quedan como {{n}}.
    let casos = [[es, en]];
    for (const k of ['nave', 'apellido', 'epiteto', 'apodo', 'bestia']) {
        if (!es.includes('{' + k + '}')) continue;
        const nuevos = [];
        for (const [a, b] of casos) for (const v of L[k]) {
            const tv = TRAD[k] ? TRAD[k][v] : v;
            if (!tv) { console.log('SIN TRADUCIR', k, v); continue; }
            nuevos.push([a.replace('{' + k + '}', v), b.replace('{' + k + '}', tv)]);
        }
        casos = nuevos;
    }
    // Plantillas de codigo demasiado cortas para casarlas sin riesgo («Sonda {{0}}»): enumeradas.
    if (es.includes('{codigo}') && (es.replace(/\{\w+\}/g, '').match(/\p{L}/gu) || []).length < 6) {
        const siglas = lista('SIGLAS');
        const nuevos = [];
        for (const [a, b] of casos) for (const sg of siglas) for (let n = 2; n <= 98; n++) {
            nuevos.push([a.replace('{codigo}', sg + '-' + n), b.replace('{codigo}', sg + '-' + n)]);
        }
        casos = nuevos;
    }
    for (let [a, b] of casos) {
        let i = 0;
        const idx = {};
        a = a.replace(/\{(codigo|num)\}/g, (m, k) => { idx[k] = i; return '{{' + (i++) + '}}'; });
        b = b.replace(/\{(codigo|num)\}/g, (m, k) => '{{' + idx[k] + '}}');
        out[a] = b;
    }
}
for (const k in H.FIRMAS) out[H.FIRMAS[k]] = FIRMAS[H.FIRMAS[k]] || (console.log('SIN TRADUCIR', H.FIRMAS[k]), undefined);
const bit = src.match(/const BITACORA = \{([\s\S]*?)\n\};/)[1];
for (const m of bit.matchAll(/'((?:[^'\\]|\\.)*)'/g)) {
    if (!BITACORA[m[1]]) console.log('SIN TRADUCIR', m[1]); else out[m[1]] = BITACORA[m[1]];
}
const texto = JSON.stringify(out, null, '\t') + '\n';
for (const f of ['server/i18n/en/hitos.json', 'client/i18n/en/servidor_hitos.json']) {
    fs.writeFileSync(path.join(__dirname, '..', f), texto);
}
console.log(Object.keys(out).length + ' entradas');
