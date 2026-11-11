/**
 * ============================================================
 *  RADIO: LAS DEDICATORIAS DE LOS PILOTOS
 *
 *  Un piloto escribe una frase y el locutor la lee en antena, para todo el
 *  mundo. Es lo unico de la radio que escribe un jugador, asi que aqui se
 *  decide que se admite:
 *
 *   - corta (hasta LARGO_MAX) y en una linea: el locutor la lee entera,
 *     y una parrafada no es una dedicatoria,
 *   - sin enlaces ni direcciones,
 *   - sin insultos ni groserias de una lista: la voz es la del locutor de
 *     todos, y lo que diga lo dice la emisora,
 *   - sin gritar: una frase casi toda en mayusculas se pasa a minusculas
 *     (F5 lee igual, pero en pantalla sale el subtitulo),
 *   - y una por piloto cada ESPERA_MS.
 *
 *  Logica pura: el banco (server/tests/radio.js) la prueba sin servidor.
 *  Si hace falta cortar por lo sano, el admin las apaga desde la radio
 *  (config.json, `dedicatorias: false`).
 * ============================================================
 */
const Ajustes = require('../ajustes');

const LARGO_MIN = 4;
const LARGO_MAX = 140;
const ESPERA_MS = 10 * 60 * 1000;

// Palabras que no se leen en antena, ya normalizadas (minusculas, sin
// tildes). Las RAICES cubren tambien sus derivados ("gilipolleces"); las
// PALABRAS solo sueltas, porque como trozo aparecen en palabras normales
// ("computadora" lleva "puta" dentro).
const RAICES = [
    'gilipoll', 'maricon', 'hijoputa', 'hijodeputa', 'mamon', 'cabron', 'subnormal',
    'follar', 'polla', 'mierd', 'putita', 'puton', 'zorra', 'capullo',
    'nigg', 'negrat', 'sudaca', 'faggot', 'fuck', 'shit', 'bitch', 'cunt', 'whore',
    'nazi', 'hitler', 'violar', 'violad',
];
// Ya normalizadas: "coño" queda "cono" (sin la tilde de la ñ).
const PALABRAS = ['puta', 'puto', 'putas', 'putos', 'marica', 'joder', 'jodete', 'cono', 'culo', 'ojete',
    'pene', 'tetas', 'folla', 'follo', 'mongolo', 'mongola'];


/** Minusculas, sin tildes y con el "leet" mas tipico deshecho: p0lla, m1erda. */
function normaliza(t) {
    return String(t).toLowerCase()
        .normalize('NFD').replace(/[̀-ͯ]/g, '')
        .replace(/0/g, 'o').replace(/1/g, 'i').replace(/3/g, 'e').replace(/4/g, 'a')
        .replace(/@/g, 'a').replace(/\$/g, 's').replace(/5/g, 's').replace(/7/g, 't');
}

/** Si el texto lleva algo de la lista. */
function grosero(texto) {
    const n = normaliza(texto);
    const palabras = n.split(/[^a-z]+/).filter(Boolean);
    // Tambien con las letras sueltas: "m i e r d a" o "m.i.e.r.d.a". Solo
    // raices largas: pegando palabras normales salen trozos cortos por azar.
    const pegado = n.replace(/[^a-z]+/g, '');
    for (const p of palabras) {
        if (PALABRAS.includes(p)) return true;
        if (RAICES.some((r) => p.includes(r))) return true;
    }
    return RAICES.some((r) => r.length >= 5 && pegado.includes(r));
}


/**
 * Limpia y valida una dedicatoria. Devuelve {ok, texto} o {ok:false, motivo}
 * con un motivo que se le puede enseñar al piloto tal cual.
 */
function valida(bruto) {
    let t = String(bruto == null ? '' : bruto)
        .replace(/[\u0000-\u001f\u007f]/g, ' ')
        .replace(/\s+/g, ' ')
        .trim();
    if (t.length < LARGO_MIN) return { ok: false, motivo: 'Escribe algo un poco más largo.' };
    if (t.length > Ajustes.valor('radio_dedicatoria_largo')) return { ok: false, motivo: 'Demasiado largo: como mucho ' + Ajustes.valor('radio_dedicatoria_largo') + ' caracteres.' };
    if (/(https?:|www\.|\.(com|net|org|es|gg|io)\b|discord)/i.test(t)) {
        return { ok: false, motivo: 'La radio no lee enlaces ni direcciones.' };
    }
    if (grosero(t)) return { ok: false, motivo: 'El locutor se niega a leer eso en antena.' };
    const letras = t.replace(/[^\p{L}]/gu, '');
    const mayus = t.replace(/[^\p{Lu}]/gu, '');
    if (letras.length >= 8 && mayus.length / letras.length > 0.6) {
        t = t.toLowerCase();
        t = t.charAt(0).toUpperCase() + t.slice(1);
    }
    // Sin la repeticion de signos ("!!!!!", "????") que F5 no sabe leer.
    t = t.replace(/([!?¡¿.,])\1+/g, '$1');
    return { ok: true, texto: t };
}


/** Quien ha mandado una y cuando, para la espera por piloto. */
class Buzon {
    constructor() { this.ultima = new Map(); }

    /** Milisegundos que le quedan a `quien` para poder mandar otra (0: ya puede). */
    espera(quien, ahora) {
        const t = this.ultima.get(quien);
        return t === undefined ? 0 : Math.max(0, t + (Ajustes.valor('radio_dedicatoria_espera_min') * 60000) - ahora);
    }

    apunta(quien, ahora) {
        this.ultima.set(quien, ahora);
        if (this.ultima.size > 5000) {
            for (const [k, v] of this.ultima) if (ahora - v > (Ajustes.valor('radio_dedicatoria_espera_min') * 60000)) this.ultima.delete(k);
        }
    }
}


module.exports = { valida, grosero, Buzon, LARGO_MAX, ESPERA_MS };
