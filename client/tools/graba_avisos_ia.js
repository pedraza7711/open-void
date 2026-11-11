// Graba con F5 los avisos de vuelo de la IA de la nave (terreno, suba,
// descenso, rasante, fuerzas G). Van al cliente, ya grabados: un aviso de
// terreno no puede esperar los 15-20 s que tarda F5 en sintetizar una frase.
//
//   node client/tools/graba_avisos_ia.js            (todas las que falten)
//   node client/tools/graba_avisos_ia.js --todas    (las rehace todas)
//
// Salida: client/assets/sonidos/ia_avisos/<clave>_<n>.mp3 y avisos.json con
// los textos (los subtitulos). Mismo tono que el resto de la IA: de usted,
// sin exclamaciones ni cifras (F5 las lee mal).
const fs = require('fs');
const path = require('path');

const F5 = process.env.F5_URL || 'http://127.0.0.1:8000';
const VOZ = 'CAMPO_SPA';
const DIR = path.join(__dirname, '..', 'assets', 'sonidos', 'ia_avisos');

const AVISOS = {
    terreno: [
        'Terreno.',
        'Terreno, capitán. Delante, para ser exacta.',
        'Hay terreno delante. Se lo comento por si le parece relevante.',
    ],
    sube: [
        'Suba, capitán.',
        'Suba, capitán. Ahora, si no es mucha molestia.',
        'Le ruego que suba. Ya.',
    ],
    descenso: [
        'Baja demasiado deprisa.',
        'Ese descenso no es un aterrizaje, capitán. Es una opinión.',
        'Velocidad de descenso excesiva. Como casi todo lo que hace usted.',
    ],
    rasante: [
        'Muy bajo, capitán. Los pájaros empiezan a quejarse.',
        'Vuela usted tan bajo que voy a tener que cobrarle peaje al suelo.',
        'Rasante. Supongo que es a propósito.',
    ],
    fuerzas_g: [
        'Cuidado con las fuerzas, capitán. Lo necesito consciente.',
        'Si sigue apretando así, va a dormirse en el peor momento.',
        'Esa maniobra le ha dejado sin sangre en la cabeza. Se nota.',
    ],
    // El vuelo en el aire (20/10/2026, server/ifcs.js).
    perdida: [
        'Pérdida. Baje el morro.',
        'Pérdida, capitán. El casco ha dejado de sostenernos. Baje el morro y acelere.',
        'Estamos en pérdida. Las alas no son decorativas, pero tampoco hacen milagros.',
    ],
    turbulencia: [
        'Turbulencias. Le recomiendo no derramar nada.',
        'El aire está revuelto, capitán. Sujete la palanca con las dos manos, o con la que le quede.',
        'Zona de turbulencia. Si se marea, la bolsa está donde siempre.',
    ],
    viento: [
        'Viento cruzado fuerte. Corrija la deriva.',
        'Viento de costado, capitán. Nos empuja; usted decide si nos dejamos.',
        'Rachas laterales. Este aterrizaje va a tener carácter.',
    ],
    // Hielo en el casco y averias que tuercen la nave (20/10/2026, server/ifcs.js).
    hielo: [
        'Se está formando hielo en el casco, capitán. Pesa más y sustenta menos, como usted después de comer.',
        'Hielo en el casco. Yo no tiraría tanto del morro: ahora entramos antes en pérdida.',
        'Llevamos hielo encima. Salir del frío sería una idea excelente, y no lo digo a menudo.',
    ],
    hielo_fuerte: [
        'Mucho hielo, capitán. La nave pesa y el ala ya no da para tanto. Salga del frío.',
        'El hielo nos está ganando. Velocidad, morro suave y fuera de aquí, por favor.',
    ],
    hielo_fuera: [
        'Ya no queda hielo. Puede volver a volar como siempre. Es decir, regular.',
        'El casco está limpio otra vez. El frío no ha podido con nosotros; usted casi.',
    ],
    empuje_torcido: [
        'Un motor no empuja como los demás. La nave tira hacia ese lado; corríjalo con la guiñada.',
        'Empuje desigual, capitán. Si nota que la nave se le va de lado, no es usted. Por una vez.',
        'Tenemos un motor flojo. Mantener el rumbo le va a costar trabajo. Más del habitual.',
    ],
    // Las torretas de la IA (21/10/2026, server/torretas.js): lo que pide para
    // tener angulo. TorretasHud.gd las dice cuando el consejo se asienta.
    tor_bien: [
        'Así. Lo tengo con las dos torretas.',
        'Perfecto, capitán. Quieto ahí y déjeme a mí.',
        'Ese ángulo me sirve. No lo toque.',
        'Las dos torretas tienen tiro. Hasta usted lo ha hecho bien.',
    ],
    tor_levanta_ala_estribor: [
        'Levante el ala de estribor.',
        'Está arriba, a estribor. Levante esa ala y lo tengo con las dos.',
        'Ala de estribor arriba, capitán. Solo me llega la dorsal.',
    ],
    tor_levanta_ala_babor: [
        'Levante el ala de babor.',
        'Está arriba, a babor. Levante esa ala y lo tengo con las dos.',
        'Ala de babor arriba, capitán. Solo me llega la dorsal.',
    ],
    tor_baja_ala_estribor: [
        'Baje el ala de estribor.',
        'Lo tenemos debajo, a estribor. Baje esa ala y entra la dorsal.',
        'Ala de estribor abajo, capitán. La ventral sola no da abasto.',
    ],
    tor_baja_ala_babor: [
        'Baje el ala de babor.',
        'Lo tenemos debajo, a babor. Baje esa ala y entra la dorsal.',
        'Ala de babor abajo, capitán. La ventral sola no da abasto.',
    ],
    tor_alabee: [
        'Alabee. Lo quiero de costado.',
        'Lo tenemos justo encima o justo debajo. Alabee y póngamelo de lado.',
        'Gire sobre el eje, capitán. De costado me llegan las dos torretas.',
    ],
    tor_gire: [
        'Gire un poco. Póngamelo de costado.',
        'Lo tenemos en la cola, o en la proa a ras. Gire y que entre por un lado.',
        'Así no le veo bien. Gire hasta dejarlo de costado.',
    ],
    tor_morro: [
        'Lo tiene delante. Ese es suyo, capitán.',
        'Está en su morro. Dispare usted, que para algo tiene cañones.',
        'Blanco delante. Le cedo el honor. No lo desperdicie.',
    ],
    tor_seguro: [
        'Las armas siguen en seguro. Quítelo y le hago un favor.',
        'Me disparan y yo con el seguro puesto. Cuando quiera, capitán.',
        'Seguro puesto. Puedo apuntar, pero no disparar. Usted decide.',
    ],
    tor_quieto: [
        'Deje de dar bandazos. Así no acierto.',
        'Si sujeta la nave, acierto. Si no, adornamos el espacio.',
        'Estabilice, capitán. Las torretas no son adivinas.',
    ],
    tor_lejos: [
        'Está fuera de alcance. Acérquese o déjelo ir.',
        'Demasiado lejos para las torretas.',
    ],
    ala_tocada: [
        'Tenemos un costado tocado. Sustenta menos y la nave tiende a caer hacia él.',
        'Una góndola dañada, capitán. Si la nave se le inclina sola, ya sabe por qué.',
    ],
};

async function graba(texto, ruta) {
    const res = await fetch(F5 + '/v1/audio/speech', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify({
            engine: 'f5-spanish', model: 'f5-spanish', input: texto, voice: VOZ,
            response_format: 'mp3', speed: 1.0, nfe_step: 32, seed: 4321,
        }),
    });
    if (!res.ok) throw new Error('F5 contestó ' + res.status + ' ' + (await res.text()).slice(0, 200));
    const buf = Buffer.from(await res.arrayBuffer());
    const ext = buf.toString('latin1', 0, 4) === 'RIFF' ? '.wav' : '.mp3';
    const final = ruta + ext;
    fs.writeFileSync(final + '.tmp', buf);
    fs.renameSync(final + '.tmp', final);
    return path.basename(final);
}

(async () => {
    fs.mkdirSync(DIR, { recursive: true });
    const todas = process.argv.includes('--todas');
    const indice = {};
    for (const [clave, frases] of Object.entries(AVISOS)) {
        indice[clave] = [];
        for (let i = 0; i < frases.length; i++) {
            const base = path.join(DIR, clave + '_' + (i + 1));
            const hay = ['.mp3', '.wav'].find(e => fs.existsSync(base + e));
            let archivo = hay ? path.basename(base + hay) : null;
            if (!archivo || todas) {
                const t0 = Date.now();
                try {
                    archivo = await graba(frases[i], base);
                    console.log('grabado ' + archivo + ' en ' + ((Date.now() - t0) / 1000).toFixed(1) + ' s');
                } catch (e) {
                    console.log('FALLO ' + clave + '_' + (i + 1) + ': ' + e.message);
                    archivo = null;
                }
            }
            indice[clave].push({ texto: frases[i], archivo });
        }
    }
    fs.writeFileSync(path.join(DIR, 'avisos.json'), JSON.stringify(indice, null, 1));
    console.log('LISTO');
})();
