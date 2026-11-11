/**
 * ============================================================
 *  RADIO: BIBLIOTECA MUSICAL
 *
 *  Lo que hay en musica/ y cortinillas/, con la duracion de cada archivo
 *  (sin ella no se puede programar la parrilla). Medir un MP3 es leerlo
 *  entero, asi que el resultado se guarda en biblioteca.json y solo se
 *  vuelve a medir un archivo si cambia su tamaño o su fecha.
 *
 *  ELEGIR TEMA SIN REPETIRSE. Una radio que pone la misma cancion dos
 *  veces en media hora se nota enseguida. Nunca suena uno de los ultimos
 *  temas (la mitad de la biblioteca, hasta ocho), y lo que ya ha sonado
 *  hoy pesa menos. Eso en modo aleatorio; si no, suenan en el orden que
 *  el admin les ha dado arrastrandolos en la lista.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const Mp3 = require('./mp3.js');

const DIA = 24 * 3600 * 1000;


function listaMp3(dir) {
    try {
        return fs.readdirSync(dir).filter((f) => /\.mp3$/i.test(f));
    } catch (e) {
        return [];
    }
}


/** Titulo legible de un nombre de archivo: "02 - Mi_tema.mp3" -> "Mi tema". */
function tituloDeArchivo(archivo) {
    return archivo.replace(/\.mp3$/i, '').replace(/^\d+\s*[-._)]\s*/, '').replace(/[_]+/g, ' ').trim() || archivo;
}


/**
 * Pone al dia el indice de una carpeta. `previo` es el indice guardado
 * ({archivo: ficha}); devuelve el nuevo y si ha cambiado algo.
 */
function escaneaCarpeta(dir, previo) {
    const out = {};
    let cambio = false;
    const archivos = listaMp3(dir);
    for (const archivo of archivos) {
        let st;
        try { st = fs.statSync(path.join(dir, archivo)); } catch (e) { continue; }
        const viejo = previo && previo[archivo];
        if (viejo && viejo.tam === st.size && viejo.mtime === Math.floor(st.mtimeMs)) {
            out[archivo] = viejo;
            continue;
        }
        let buf;
        try { buf = fs.readFileSync(path.join(dir, archivo)); } catch (e) { continue; }
        const et = Mp3.etiquetas(buf);
        out[archivo] = {
            archivo: archivo,
            titulo: et.titulo || tituloDeArchivo(archivo),
            artista: et.artista || '',
            duracion: Mp3.duracionDe(buf),
            tam: st.size,
            mtime: Math.floor(st.mtimeMs),
        };
        cambio = true;
    }
    if (previo && Object.keys(previo).some((a) => !out[a])) cambio = true;
    return { indice: out, cambio: cambio };
}


/**
 * Los temas en el orden del admin: primero los de `orden`, luego los que
 * no aparecen (recien subidos), por titulo. El panel ordena igual.
 */
function ordena(temas, orden) {
    const pos = new Map((orden || []).map((a, i) => [a, i]));
    return temas.slice().sort((x, y) => {
        const px = pos.has(x.archivo) ? pos.get(x.archivo) : Infinity;
        const py = pos.has(y.archivo) ? pos.get(y.archivo) : Infinity;
        if (px !== py) return px < py ? -1 : 1;
        return String(x.titulo).localeCompare(String(y.titulo));
    });
}


class Biblioteca {
    /**
     * `dirs`: {musica, cortinillas}; `archivo`: donde se guarda el indice.
     */
    constructor(dirs, archivo) {
        this.dirs = dirs;
        this.archivo = archivo;
        let guardado = {};
        try { guardado = JSON.parse(fs.readFileSync(archivo, 'utf8')); } catch (e) { /* primera vez */ }
        this.musica = guardado.musica || {};
        this.cortinillas = guardado.cortinillas || {};
        // [{archivo, t}] de lo que ha sonado, para no repetir.
        this.sonado = Array.isArray(guardado.sonado) ? guardado.sonado : [];
        this.escaneado = 0;
    }

    /** Vuelve a mirar las carpetas. Barato si no ha cambiado nada. */
    escanea(ahora) {
        this.escaneado = ahora || Date.now();
        const m = escaneaCarpeta(this.dirs.musica, this.musica);
        const c = escaneaCarpeta(this.dirs.cortinillas, this.cortinillas);
        this.musica = m.indice;
        this.cortinillas = c.indice;
        if (m.cambio || c.cambio) this.guarda();
        return m.cambio || c.cambio;
    }

    guarda() {
        if (!this.archivo) return;
        try {
            const tmp = this.archivo + '.tmp';
            fs.writeFileSync(tmp, JSON.stringify({
                musica: this.musica, cortinillas: this.cortinillas, sonado: this.sonado,
            }));
            fs.renameSync(tmp, this.archivo);
        } catch (e) {
            console.log('[RADIO] no se pudo guardar la biblioteca: ' + e.message);
        }
    }

    /** Los temas que pueden sonar: medidos y no apagados por el admin. */
    temas(desactivados) {
        const fuera = new Set(desactivados || []);
        return Object.values(this.musica).filter((t) => t.duracion > 0 && !fuera.has(t.archivo));
    }

    /**
     * El siguiente tema, o null si no hay ninguno. Con `orden` (un array,
     * aunque este vacio) va en el orden de la lista: el que sigue al
     * ultimo que sono, saltando los apagados. Sin el, al azar.
     */
    elige(ahora, azar, desactivados, orden) {
        const tira = azar || Math.random;
        const temas = this.temas(desactivados);
        if (temas.length === 0) return null;
        this.sonado = this.sonado.filter((s) => ahora - s.t < DIA);
        if (Array.isArray(orden)) return this.apunta(this.siguienteEnOrden(temas, orden), ahora);
        const vetados = new Set(this.sonado.slice(-Math.min(8, Math.floor(temas.length / 2))).map((s) => s.archivo));
        const pool = temas.filter((t) => !vetados.has(t.archivo));
        const lista = pool.length ? pool : temas;
        const pesos = lista.map((t) => 1 / (1 + this.sonado.filter((s) => s.archivo === t.archivo).length));
        let r = tira() * pesos.reduce((a, b) => a + b, 0);
        let elegido = lista[lista.length - 1];
        for (let i = 0; i < lista.length; i++) {
            r -= pesos[i];
            if (r <= 0) { elegido = lista[i]; break; }
        }
        return this.apunta(elegido, ahora);
    }

    siguienteEnOrden(temas, orden) {
        // Se busca en la lista entera (apagados incluidos): si el ultimo
        // que sono se ha apagado despues, se sigue desde donde estaba.
        const lista = ordena(Object.values(this.musica), orden);
        const sonables = new Set(temas.map((t) => t.archivo));
        const ultimo = this.sonado.length ? this.sonado[this.sonado.length - 1].archivo : null;
        const desde = lista.findIndex((t) => t.archivo === ultimo);
        for (let i = 1; i <= lista.length; i++) {
            const t = lista[(desde + i + lista.length) % lista.length];
            if (sonables.has(t.archivo)) return t;
        }
        return temas[0];
    }

    apunta(tema, ahora) {
        this.sonado.push({ archivo: tema.archivo, t: ahora });
        this.guarda();
        return tema;
    }

    /** Una sintonia al azar, o null. */
    cortinilla(azar) {
        const lista = Object.values(this.cortinillas).filter((c) => c.duracion > 0);
        if (lista.length === 0) return null;
        return lista[Math.floor((azar || Math.random)() * lista.length)];
    }

    /** Cuantas veces ha sonado cada tema en las ultimas 24 h (para el admin). */
    vecesHoy(ahora) {
        const out = {};
        for (const s of this.sonado) {
            if (ahora - s.t < DIA) out[s.archivo] = (out[s.archivo] || 0) + 1;
        }
        return out;
    }
}


module.exports = { Biblioteca, escaneaCarpeta, tituloDeArchivo, ordena };
