/**
 * ============================================================
 *  IA DE LA NAVE: CUANDO HABLA Y QUE DICE
 *
 *  Logica pura: recibe "ha pasado esto" (un momento de frases.js) y el
 *  recuerdo que tiene de ese capitan, y devuelve las piezas que va a
 *  decir, o null si esta vez calla. El banco (server/tests/ia_nave.js) la
 *  prueba con un reloj y un azar de mentira.
 *
 *  REGLAS, en este orden:
 *
 *   - Momento apagado, IA apagada o capitan que la ha silenciado: calla.
 *   - Cada momento tiene su espera (`esperaSeg`): diez despegues seguidos
 *     no son diez comentarios.
 *   - Lo que no es urgente espera a que acabe de hablar y a la pausa
 *     general (`pausaSeg`). Un aviso urgente (misil, casco critico) no
 *     espera a nada: el cliente corta lo que estuviera diciendo.
 *   - De cada vez que pasa, lo comenta con probabilidad `prob` (menos si
 *     el capitan la ha puesto "callada").
 *   - El dato, siempre; el remate, con `probRemate`. Nunca en etapa 1
 *     salvo que la frase lo diga.
 *   - No repite: evita las ultimas frases dichas de cada lista (casi toda
 *     la lista, si es corta). Solo si no queda otra, repite.
 * ============================================================
 */

const Frases = require('./frases.js');
const { cifra } = require('../radio/guiones.js');
const Idioma = require('../idioma.js');

// Contadores del capitan que pueden salir en una frase.
const CONTADORES = ['vuelos', 'entregas', 'derribado', 'bruscos', 'criminal', 'cajasRotas', 'fallidos'];
// Palabras femeninas que suelen ir detras de una cifra: "veintiuna cajas".
const FEMENINAS = /^(cajas|horas|veces|entregas|recompensas|unidades)\b/;
// Cuantas frases recientes de cada lista se evitan, como mucho.
const MEMORIA = 30;


/** Un capitan que la IA no conoce aun. */
function pilotoNuevo() {
    return {
        vuelos: 0, entregas: 0, derribado: 0, bruscos: 0, criminal: 0, cajasRotas: 0, fallidos: 0,
        minutosVuelo: 0, nivel: 'normal',
    };
}


/** "veintiún" / "doscientos" ante una palabra femenina: "veintiuna cajas", "doscientas horas". */
function femenina(numero) {
    return numero.replace(/ún$/, 'una').replace(/\bun$/, 'una').replace(/ientos\b/g, 'ientas');
}


class Cerebro {
    /**
     * `frases`: () => momentos normalizados (frases.js). `ajustes`: () =>
     * config (config.js). `azar`: () => [0,1).
     */
    constructor(frases, ajustes, azar) {
        this.frases = frases;
        this.ajustes = ajustes;
        this.azar = azar || Math.random;
    }

    /** 1 fria, 2 familiar, 3 veterana. */
    etapa(p) {
        const c = this.ajustes();
        if ((p.vuelos || 0) < c.etapa2Vuelos) return 1;
        if ((p.vuelos || 0) >= c.etapa3Vuelos && (p.entregas || 0) >= c.etapa3Entregas) return 3;
        return 2;
    }

    /** El valor de un hueco, ya en palabras, o null si no se puede decir. */
    valor(k, p, datos, enPalabras, idioma) {
        const cifra_ = enPalabras || cifra;
        // Los hitos (hitos_juego.js): el nombre del sitio y como suena la señal, tal cual
        // (o traducidos, si se sabe); los km, en palabras.
        if (k === 'nombre' || k === 'firma') {
            const t = String((datos || {})[k] || '').trim();
            if (t && idioma && idioma !== Idioma.BASE) return Idioma.traduce(t, idioma) || t;
            return t ? t : null;
        }
        if (k === 'km') {
            const v = Math.round(Number((datos || {})[k]));
            return isFinite(v) && v > 0 ? cifra_(v) : null;
        }
        if (k === 'creditos' || k === 'misiles') {
            const v = Number((datos || {})[k]);
            return isFinite(v) && v > 0 ? cifra_(v) : null;
        }
        if (k === 'horas') {
            const h = Math.floor((p.minutosVuelo || 0) / 60);
            return h >= 2 ? cifra_(h) : null;
        }
        if (CONTADORES.includes(k)) {
            const v = p[k] || 0;
            return v >= 2 ? cifra_(v) : null;
        }
        return null;
    }

    /** La frase con sus huecos rellenos, o null si falta alguno. */
    rellena(texto, p, datos, idioma) {
        let falta = false;
        const enPalabras = idioma && idioma !== Idioma.BASE ? (idioma === 'en' ? Idioma.cifraEn : null) : null;
        const out = texto.replace(/\{(\w+)\}(\s*)(\S*)/g, (m, k, esp, sig) => {
            let v = this.valor(k, p, datos, enPalabras, idioma);
            if (v === null) { falta = true; return m; }
            if (!enPalabras && FEMENINAS.test(sig)) v = femenina(v);
            return v + esp + sig;
        });
        if (falta) return null;
        // Si la frase (o una oracion) empieza por un hueco: mayuscula.
        return out.replace(/(^|[.?!]\s+)(\p{Ll})/gu, (m, a, l) => a + l.toUpperCase());
    }

    /** Elige de una lista (ya como lineas "E3|...") sin repetir lo reciente. */
    elige(lineas, clave, etapa, porDefecto, p, datos) {
        let cand = [];
        for (const l of lineas) {
            const f = Frases.lee(l, porDefecto);
            if (!f.texto || !f.etapas.has(etapa)) continue;
            const t = this.rellena(f.texto, p, datos);
            if (t) cand.push({ original: f.texto, texto: t, fija: t === f.texto });
        }
        if (!cand.length) return null;
        // SIN CIFRAS NI NOMBRES EN LA VOZ. Una frase con huecos ({creditos},
        // {nombre}...) es un texto distinto cada vez, y grabarlo pide a F5
        // en pleno juego: con cientos de pilotos no da abasto. Asi que, si
        // el momento tiene alguna fija (pregrabada), se elige entre esas; las
        // de huecos solo salen si no hay otra, y entonces sin voz (index.js).
        if (cand.some((c) => c.fija)) cand = cand.filter((c) => c.fija);
        if (!p._recientes) p._recientes = {};
        const recientes = p._recientes[clave] || [];
        // Se evita casi toda la lista si es corta: con cuatro frases, se
        // dicen las cuatro antes de repetir la primera.
        const evita = new Set(recientes.slice(-Math.min(MEMORIA, Math.max(0, cand.length - 1))));
        const libres = cand.filter((c) => !evita.has(c.original));
        const pool = libres.length ? libres : cand;
        const elegida = pool[Math.floor(this.azar() * pool.length)];
        recientes.push(elegida.original);
        while (recientes.length > MEMORIA) recientes.shift();
        p._recientes[clave] = recientes;
        // La plantilla elegida, para decirla en otro idioma (traduce()).
        this._original = elegida.original;
        return elegida.texto;
    }

    /**
     * Ha pasado `momento` a este capitan. Devuelve {momento, etapa, partes,
     * urgente} o null. `p` es su recuerdo (pilotoNuevo() y lo que se le
     * haya ido sumando); se anota en el lo que se dice. `datos`: los del
     * momento ({creditos}, {misiles}).
     */
    decide(momento, p, ahora, datos, forzar) {
        const cfg = this.ajustes();
        if (!cfg.encendida) return null;
        const m = this.frases()[momento];
        if (!m || !m.activo) return null;
        if (p.nivel === 'silenciada') return null;
        if (!p._ultimo) p._ultimo = {};
        // `forzar` (la guia del novato): sin espera, sin pausa y sin dado; el
        // cliente lo pone en cola detras de lo que este diciendo.
        if (!forzar) {
            if (ahora - (p._ultimo[momento] ?? -Infinity) < m.esperaSeg * 1000) return null;
            if (!m.urgente) {
                if (ahora < (p._finHabla || 0)) return null;
                if (ahora - (p._ultimaHabla ?? -Infinity) < cfg.pausaSeg * 1000) return null;
            }
            const prob = m.prob * (p.nivel === 'callada' && !m.urgente ? 0.35 : 1);
            if (this.azar() >= prob) return null;
        }

        const etapa = this.etapa(p);
        const dato = this.elige(m.datos, momento + ':d', etapa, [1, 2, 3], p, datos);
        if (!dato) return null;
        const partes = [dato];
        const originales = [this._original];
        if (m.remates.length && this.azar() < m.probRemate) {
            const remate = this.elige(m.remates, momento + ':r', etapa, [2, 3], p, datos);
            if (remate) { partes.push(remate); originales.push(this._original); }
        }
        p._ultimo[momento] = ahora;
        p._ultimaHabla = ahora;
        return { momento, etapa, partes, originales, datos, urgente: !!m.urgente };
    }

    /**
     * Lo que se ha decidido, en otro idioma: cada plantilla por su traduccion
     * (server/i18n/<idioma>/ia_nave.json) con los huecos rellenos en ese
     * idioma. null si falta alguna: entonces se dice en español.
     */
    traduce(r, p, idioma) {
        if (!r || !idioma || idioma === Idioma.BASE) return r ? r.partes : null;
        const out = [];
        for (const o of r.originales || []) {
            const t = Idioma.exacto(o, idioma);
            if (!t) return null;
            const lleno = this.rellena(t, p, r.datos, idioma);
            if (!lleno) return null;
            out.push(lleno);
        }
        return out.length ? out : null;
    }
}


module.exports = { Cerebro, pilotoNuevo, femenina, CONTADORES };
