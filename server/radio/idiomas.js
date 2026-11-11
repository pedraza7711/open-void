/**
 * ============================================================
 *  RADIO: LA MISMA EMISION EN OTROS IDIOMAS
 *
 *  La radio es una sola emision para todos (emisora.js). Cada locucion se
 *  monta en español y, si se sabe traducir entera (idioma.js compuesto: las
 *  piezas de guiones.js y del director en server/i18n/<idioma>/radio.json),
 *  se graba tambien con el motor de F5 de ese idioma. El segmento lleva las
 *  dos: `idiomas: {en: {archivo, duracion, texto}}`, y cada cliente pone la
 *  de su idioma. Lo que no se sabe traducir (un comunicado del admin, una
 *  dedicatoria larga) suena en español para todos.
 *
 *  Envuelve al locutor español con su misma cara (pide, tiene, olvida...):
 *  la emisora no sabe nada de idiomas salvo `version()`.
 * ============================================================
 */
'use strict';
const Idioma = require('../idioma.js');

const MAX_TRAD = 2000;

class LocutorIdiomas {
    /** `base`: el locutor español. `otros`: {en: Locutor, ...}. */
    constructor(base, otros) {
        this.base = base;
        this.otros = otros || {};
        this.trad = new Map();    // 'en|texto' -> traduccion o ''
    }

    /** El texto en ese idioma, o '' si no se sabe entero. */
    traduce(texto, id) {
        const t = String(texto || '').trim();
        const k = id + '|' + t;
        if (this.trad.has(k)) return this.trad.get(k);
        const r = (t && Idioma.compuesto(t, id)) || '';
        this.trad.set(k, r);
        if (this.trad.size > MAX_TRAD) this.trad.delete(this.trad.keys().next().value);
        return r;
    }

    pide(texto, prioridad, fija) {
        const r = this.base.pide(texto, prioridad, fija);
        if (r.estado !== 'error') {
            for (const id in this.otros) {
                const tr = this.traduce(texto, id);
                if (tr) this.otros[id].pide(tr, prioridad, fija);
            }
        }
        return r;
    }

    /** Las versiones ya grabadas de ese texto: {en: {archivo, duracion, texto}} o null. */
    version(texto) {
        let out = null;
        for (const id in this.otros) {
            const tr = this.traduce(texto, id);
            if (!tr) continue;
            const r = this.otros[id].pide(tr, 1);
            if (r.estado === 'listo') (out = out || {})[id] = { archivo: r.archivo, duracion: r.duracion, texto: tr };
        }
        return out;
    }

    olvida(texto) {
        this.base.olvida(texto);
        for (const id in this.otros) {
            const tr = this.traduce(texto, id);
            if (tr) this.otros[id].olvida(tr);
        }
    }

    /** Pregrabado: lo que falta en otros idiomas de esa lista de fijas (en español). */
    faltan(lista) {
        const out = [];
        for (const id in this.otros) {
            for (const t of lista) {
                const tr = this.traduce(t, id);
                if (tr && !this.otros[id].tiene(tr)) out.push([id, tr]);
            }
        }
        return out;
    }

    tiene(t) { return this.base.tiene(t); }
    libre() { return this.base.libre() && Object.values(this.otros).every((l) => l.libre()); }
    borra(textos) {
        this.base.borra(textos);
        for (const id in this.otros) this.otros[id].borra((textos || []).map((t) => this.traduce(t, id)).filter(Boolean));
    }
    salud(ahora) { this.base.salud(ahora); for (const id in this.otros) this.otros[id].salud(ahora); }
    poda(ahora) { this.base.poda(ahora); for (const id in this.otros) this.otros[id].poda(ahora); }
    resumen() {
        const r = this.base.resumen();
        r.idiomas = {};
        for (const id in this.otros) r.idiomas[id] = this.otros[id].resumen();
        return r;
    }
}

module.exports = { LocutorIdiomas };
