/**
 * ============================================================
 *  RADIO: LA PARRILLA
 *
 *  Decide que suena en la emisora en cada instante. Hay UNA sola emision
 *  para todo el mundo: el servidor dice "desde tal hora suena tal archivo"
 *  y cada cliente lo reproduce desde el punto que toque. Quien entra a
 *  mitad de una cancion la oye desde la mitad, como en una radio de verdad.
 *
 *  Un SEGMENTO es {id, tipo, archivo, inicio, duracion, titulo, texto,
 *  clase}. `tipo`: musica | voz | cortinilla | silencio. `clase` (solo voz):
 *  noticia | aviso | cierre | recordatorio | relleno.
 *
 *  REGLAS:
 *
 *   - UN EVENTO QUE EMPIEZA SE CUENTA AL MOMENTO. Corta lo que este
 *     sonando (salvo otra noticia: esa se deja terminar), pone la
 *     cortinilla si hay y da la noticia. Para que la voz este lista justo
 *     entonces, la noticia se pide al locutor unos minutos ANTES de que
 *     empiece el evento: los del director y los del buzon llegan
 *     programados.
 *   - ENTRE TEMA Y TEMA puede hablar el locutor: primero los cierres de
 *     eventos que acaban de terminar, luego un recordatorio de algo que
 *     siga en curso (cada evento, como mucho cada `recordatorioMin`), y
 *     si no hay nada, relleno de vez en cuando. Lo que va a decir se pide
 *     al empezar el tema anterior, asi que tiene tres minutos para estar
 *     listo. Si no lo esta, no se espera: sigue la musica.
 *   - LA PRESENTACION del tema que viene es un audio aparte que suena
 *     justo detras de la frase de relleno (segmento con `presenta`). Asi
 *     las dos se graban una vez y se reutilizan por separado.
 *   - SIN MUSICA en la biblioteca, suenan silencios de medio minuto entre
 *     locuciones: la radio sigue viva aunque nadie haya subido temas.
 *
 *  Logica pura salvo lo que hacen la biblioteca y el locutor, que se
 *  inyectan: el banco (server/tests/radio.js) simula horas con un reloj
 *  falso y un locutor falso.
 * ============================================================
 */

const Eventos = require('../eventos.js');
const Ajustes = require('../ajustes');
const Guiones = require('./guiones.js');

const MIN = 60 * 1000;
// Con cuanta antelacion se pide la noticia de un evento programado.
const PREPARA_NOTICIA_MS = 3 * MIN;
// Si la voz de una noticia no esta lista en este tiempo tras empezar el
// evento (F5 caido), se renuncia a ella: ya salio en pantalla.
const ESPERA_NOTICIA_MS = 2 * MIN;
// Un evento que ya llevaba este rato empezado cuando la radio lo vio por
// primera vez (reinicio del servidor) no se anuncia como ultima hora.
const NOTICIA_VIEJA_MS = 5 * MIN;
const ESPERA_CIERRE_MS = 5 * MIN;
const SILENCIO_MS = 30 * 1000;
// Lo que hace un piloto se cuenta si se puede decir dentro de este rato;
// despues ya no es noticia.
const SUCESO_CADUCA_MS = 20 * MIN;
// Cuantos sucesos esperan turno como mucho. Con muchos pilotos la radio no
// puede contarlo todo, ni debe: seria una lista de sucesos con musica.
const SUCESOS_MAX = 4;
const DEDICATORIAS_MAX = 3;
// Cada cuantos minutos el parte del tiempo (clima.js). Ajuste radio_tiempo_min.
const TIEMPO_MIN = 20;
// Lo que se enseña en pantalla como titulo de cada locucion.
const TITULOS = { noticia: 'Última hora', aviso: 'Comunicado', boletin: 'Boletín del mercado', tiempo: 'El tiempo', dedicatoria: 'Dedicatoria' };


class Emisora {
    /**
     * `biblioteca`: {elige(ahora, azar, desactivados, orden), cortinilla(azar)}
     * `locutor`: {pide(texto, prioridad, fija), olvida(texto), resumen()}
     * `ajustes`: () => config viva (emisora, recordatorioMin, relleno, encendida, desactivados)
     */
    constructor(biblioteca, locutor, ajustes, azar) {
        this.biblioteca = biblioteca;
        this.locutor = locutor;
        this.ajustes = ajustes;
        this.azar = azar || Math.random;
        this.actual = null;
        this.cola = [];            // segmentos listos para sonar a continuacion (sin inicio)
        this.urgentes = [];        // {texto, clase, evId, desde}: noticias y avisos esperando su voz
        this.charla = null;        // {texto, clase, evId, fija, presenta}: lo que se dira al acabar el tema
        this.siguienteTema = null; // tema ya elegido (para poder presentarlo)
        this.seguimiento = new Map(); // evId -> {anunciada, cerrada, ultimoRecordatorio, noticia, cierre, cierreDesde}
        this.sucesos = [];         // {texto, tipo, clave, desde}: lo que han hecho los pilotos, por contar
        this.ultimoBoletin = null; // cuando se dio el ultimo boletin del mercado
        this.ultimoTiempo = null;  // cuando se dio el ultimo parte del tiempo (clima.js)
        this.memoria = { frases: [] };
        this.seq = 0;
        this.historial = [];       // ultimos segmentos, para el admin
    }

    ctx(extra) {
        return Object.assign({ emisora: this.ajustes().emisora, memoria: this.memoria, azar: this.azar }, extra || {});
    }

    /** Un comunicado del admin: se dice en cuanto su voz este lista, cortando lo que suene. */
    aviso(texto, ahora) {
        const t = Guiones.aviso(texto, this.ctx());
        this.urgentes.push({ texto: t, clase: 'aviso', evId: '', desde: ahora });
        this.locutor.pide(t, 0);
    }

    /**
     * Algo que ha hecho un piloto (ver Guiones.suceso). No corta nada: se
     * cuenta entre dos temas, delante de los recordatorios. `clave` evita
     * contar dos veces lo mismo (el mismo agresor marcado de nuevo).
     *
     * De cada tipo espera como mucho uno -salvo dedicatorias-: si caen
     * cinco piratas en un minuto, la radio cuenta el primero, que es lo
     * que haria una emisora de verdad. Devuelve si se ha admitido.
     */
    suceso(tipo, datos, ahora, clave) {
        const cfg = this.ajustes();
        if (!cfg.encendida) return false;
        if (tipo === 'dedicatoria' ? !cfg.dedicatorias : !cfg.sucesos) return false;
        this.sucesos = this.sucesos.filter((s) => ahora - s.desde < (Ajustes.valor('radio_suceso_caduca_min') * 60000));
        if (clave && this.sucesos.some((s) => s.clave === clave)) return false;
        const mismos = this.sucesos.filter((s) => s.tipo === tipo).length;
        if (mismos >= (tipo === 'dedicatoria' ? Ajustes.valor('radio_dedicatorias_max') : 1)) return false;
        if (this.sucesos.length >= Ajustes.valor('radio_sucesos_max')) return false;
        const texto = Guiones.suceso(tipo, datos, this.ctx());
        if (!texto) return false;
        this.sucesos.push({ texto, tipo, clave: clave || '', desde: ahora });
        // Se pide ya: cuando le toque, lo normal es que la voz este lista.
        this.locutor.pide(texto, 1);
        return true;
    }

    /** Termina el segmento actual ya (boton "saltar" del admin). */
    salta(ahora) {
        if (this.actual) this.actual.duracion = Math.max(0, ahora - this.actual.inicio);
    }

    /**
     * Un paso del reloj. Devuelve el segmento nuevo si ha cambiado lo que
     * suena (hay que avisar a los clientes), o null.
     *
     * `mundo`: {ciudades, sistemas, roles} para el relleno.
     */
    tick(ahora, eventos, mundo) {
        const cfg = this.ajustes();
        if (!cfg.encendida) {
            if (!this.actual) return null;
            this.actual = null;
            this.cola = [];
            return { apagada: true };
        }
        this.sigue(ahora, eventos || []);

        // 1. Ultima hora: noticias y avisos con la voz ya lista.
        const listas = [];
        this.urgentes = this.urgentes.filter((u) => {
            const r = this.locutor.pide(u.texto, 0);
            if (r.estado === 'listo') { listas.push(this.segmentoVoz(r, u)); return false; }
            if (r.estado === 'error' || ahora - u.desde > ESPERA_NOTICIA_MS) return false;
            return true;
        });
        if (listas.length) {
            const corta = !this.actual || !(this.actual.tipo === 'voz' && (this.actual.clase === 'noticia' || this.actual.clase === 'aviso'));
            const bloque = [];
            // La cortinilla solo si no venimos ya de un bloque de noticias.
            const cort = corta ? this.biblioteca.cortinilla(this.azar) : null;
            if (cort) bloque.push({ tipo: 'cortinilla', archivo: 'cortinillas/' + cort.archivo, duracion: cort.duracion, titulo: cort.titulo });
            bloque.push(...listas);
            // Las noticias van delante de lo que ya hubiera en cola.
            const noticiasEnCola = this.cola.filter((s) => s.clase === 'noticia' || s.clase === 'aviso');
            const resto = this.cola.filter((s) => !(s.clase === 'noticia' || s.clase === 'aviso'));
            this.cola = noticiasEnCola.concat(bloque, resto);
            if (corta && this.actual) {
                // Se corta: lo que sonaba termina ahora. La charla prevista
                // para despues de este tema ya no viene a cuento.
                this.actual.duracion = Math.max(0, ahora - this.actual.inicio);
                this.charla = null;
            }
        }

        // 2. ¿Ha terminado lo que suena?
        if (this.actual && ahora < this.actual.inicio + this.actual.duracion) return null;
        const anterior = this.actual;
        let sig = this.cola.shift() || null;
        if (!sig && anterior && anterior.tipo !== 'voz' && this.charla) {
            const r = this.locutor.pide(this.charla.texto, 1, this.charla.fija);
            if (r.estado === 'listo') sig = this.segmentoVoz(r, this.charla);
            // Un suceso cuya voz no llego vuelve a la cola, delante: se
            // contara al acabar el tema siguiente (si no caduca antes).
            else if (this.charla.suceso && r.estado !== 'error') this.sucesos.unshift(this.charla.suceso);
            // Una fija se deja terminar: aunque hoy llegue tarde, se guarda para otra vez.
            else if (!this.charla.fija) this.locutor.olvida(this.charla.texto);
            if (this.charla.presenta) {
                const p = this.locutor.pide(this.charla.presenta, 1, true);
                if (p.estado === 'listo') {
                    const seg = Object.assign(this.segmentoVoz(p, { clase: this.charla.clase, texto: this.charla.presenta }), { presenta: true });
                    if (sig) this.cola.unshift(seg); else sig = seg;
                }
            }
            if (this.charla.evId && sig) {
                const s = this.seguimiento.get(this.charla.evId);
                if (s && this.charla.clase === 'recordatorio') s.ultimoRecordatorio = ahora;
                if (s && this.charla.clase === 'cierre') s.cerrada = true;
            }
            this.charla = null;
        }
        if (!sig) sig = this.musica(ahora, eventos || [], mundo);
        sig.id = 's' + (++this.seq);
        sig.inicio = ahora;
        this.actual = sig;
        this.historial.push({ t: ahora, tipo: sig.tipo, clase: sig.clase || '', titulo: sig.titulo || '', texto: sig.texto || '' });
        if (this.historial.length > 30) this.historial.shift();
        return sig;
    }

    segmentoVoz(r, u) {
        const seg = { tipo: 'voz', clase: u.clase, archivo: r.archivo, duracion: r.duracion, texto: u.texto, evId: u.evId || '',
            titulo: TITULOS[u.clase] || 'Locutor' };
        // La misma locucion en otros idiomas, si ya esta grabada (radio/idiomas.js).
        // El segmento dura lo que la mas larga: cada uno oye la suya entera.
        const v = this.locutor.version ? this.locutor.version(u.texto) : null;
        if (v) {
            seg.idiomas = v;
            for (const id in v) seg.duracion = Math.max(seg.duracion, v[id].duracion || 0);
        }
        return seg;
    }

    /** El siguiente tema (o un silencio), y lo que dira el locutor al acabar. */
    musica(ahora, eventos, mundo) {
        const cfg = this.ajustes();
        const tema = this.siguienteTema || this.biblioteca.elige(ahora, this.azar, cfg.desactivados, cfg.aleatorio ? null : cfg.orden);
        this.siguienteTema = null;
        const seg = tema
            ? { tipo: 'musica', archivo: 'musica/' + tema.archivo, duracion: tema.duracion,
                titulo: tema.titulo, artista: tema.artista || '' }
            : { tipo: 'silencio', archivo: '', duracion: (Ajustes.valor('radio_silencio_s') * 1000), titulo: '' };
        this.planeaCharla(ahora, eventos, mundo, !tema);
        return seg;
    }

    /** Decide que se dira al terminar el tema que empieza ahora, y lo pide ya. */
    planeaCharla(ahora, eventos, mundo, sinMusica) {
        const cfg = this.ajustes();
        let charla = null;
        // Primero, cierres pendientes.
        for (const [id, s] of this.seguimiento) {
            if (s.cierre && !s.cerrada) {
                if (ahora - s.cierreDesde > ESPERA_CIERRE_MS) { s.cerrada = true; continue; }
                charla = { texto: s.cierre, clase: 'cierre', evId: id };
                break;
            }
        }
        // Luego, lo que han hecho los pilotos.
        if (!charla) {
            this.sucesos = this.sucesos.filter((s) => ahora - s.desde < (Ajustes.valor('radio_suceso_caduca_min') * 60000));
            const s = this.sucesos.shift();
            if (s) charla = { texto: s.texto, clase: s.tipo === 'dedicatoria' ? 'dedicatoria' : 'suceso', evId: '', suceso: s };
        }
        // El boletin del mercado, cada `boletinMin`. El primero, a mitad
        // de intervalo desde que arranca la radio: ni nada mas encender ni
        // media hora despues.
        if (this.ultimoBoletin === null) this.ultimoBoletin = ahora - (cfg.boletinMin * MIN) / 2;
        if (!charla && cfg.boletinMin > 0 && ahora - this.ultimoBoletin >= cfg.boletinMin * MIN
            && mundo && typeof mundo.mercado === 'function') {
            this.ultimoBoletin = ahora;
            let precios = [];
            try { precios = mundo.mercado(ahora) || []; } catch (e) { precios = []; }
            const texto = Guiones.boletin(precios, this.ctx());
            if (texto) charla = { texto, clase: 'boletin', evId: '' };
        }
        // El parte del tiempo (clima.js), cada `radio_tiempo_min`: los
        // episodios que vienen en comarcas con pueblos. Si no viene nada,
        // no se dice (salvo una vez de cada tres: la calma tambien es parte).
        if (this.ultimoTiempo === null) this.ultimoTiempo = ahora - (Ajustes.valor('radio_tiempo_min') * MIN) / 2;
        if (!charla && Ajustes.valor('radio_tiempo_min') > 0 && ahora - this.ultimoTiempo >= Ajustes.valor('radio_tiempo_min') * MIN
            && mundo && typeof mundo.clima === 'function') {
            this.ultimoTiempo = ahora;
            let lista = [];
            try { lista = mundo.clima(ahora) || []; } catch (e) { lista = []; }
            const ctx = this.ctx();
            const texto = Guiones.tiempo(lista, ctx, (ctx.azar || Math.random)() < 0.33);
            if (texto) charla = { texto, clase: 'tiempo', evId: '' };
        }
        // Luego, el recordatorio que mas tiempo lleve sin decirse.
        if (!charla) {
            let mejor = null;
            for (const ev of eventos) {
                const s = this.seguimiento.get(ev.id);
                if (!s || !s.anunciada || !Eventos.navegable(ev, ahora)) continue;
                const hace = ahora - (s.ultimoRecordatorio || ev.inicio);
                if (hace < cfg.recordatorioMin * MIN) continue;
                if (!mejor || hace > mejor.hace) mejor = { ev, hace };
            }
            if (mejor) {
                const texto = Guiones.recordatorio(mejor.ev, this.ctx());
                if (texto) charla = { texto, clase: 'recordatorio', evId: mejor.ev.id };
            }
        }
        // Si no, relleno de vez en cuando (siempre, si no hay musica).
        if (!charla && (sinMusica || this.azar() < cfg.relleno)) {
            this.siguienteTema = sinMusica ? null : this.biblioteca.elige(ahora, this.azar, cfg.desactivados, cfg.aleatorio ? null : cfg.orden);
            const hayEventos = eventos.some((ev) => Eventos.navegable(ev, ahora));
            const rel = Guiones.relleno(this.ctx({
                ahora: new Date(ahora), tema: this.siguienteTema, mundo: mundo, hayEventos: hayEventos }));
            charla = { clase: 'relleno', evId: '', texto: rel.texto, fija: rel.fija, presenta: rel.presenta };
        }
        this.charla = charla;
        if (charla) this.locutor.pide(charla.texto, 1, charla.fija);
        if (charla && charla.presenta) this.locutor.pide(charla.presenta, 1, true);
    }

    /** Sigue a cada evento: prepara su noticia, la lanza al empezar y prepara su cierre. */
    sigue(ahora, eventos) {
        const vistos = new Set();
        for (const ev of eventos) {
            vistos.add(ev.id);
            let s = this.seguimiento.get(ev.id);
            if (!s) {
                s = { anunciada: false, cerrada: false, ultimoRecordatorio: 0, noticia: '', cierre: '', cierreDesde: 0 };
                // Visto por primera vez cuando ya hacia rato que habia
                // empezado (reinicio): no es ultima hora, pero si se
                // recuerda.
                if (Eventos.empezado(ev, ahora) && ahora - ev.inicio > NOTICIA_VIEJA_MS) {
                    s.anunciada = true;
                    s.ultimoRecordatorio = ahora - 1e9;
                    if (!Eventos.navegable(ev, ahora)) s.cerrada = true;
                }
                this.seguimiento.set(ev.id, s);
            }
            if (!s.anunciada && ev.inicio - ahora < PREPARA_NOTICIA_MS) {
                if (!s.noticia) s.noticia = Guiones.noticia(ev, this.ctx());
                this.locutor.pide(s.noticia, 0);
                if (Eventos.empezado(ev, ahora)) {
                    s.anunciada = true;
                    s.ultimoRecordatorio = ahora;
                    this.urgentes.push({ texto: s.noticia, clase: 'noticia', evId: ev.id, desde: ahora });
                }
            }
            // Termino (batalla decidida, veta agotada, plazo cumplido): su cierre.
            if (s.anunciada && !s.cerrada && !s.cierre && Eventos.empezado(ev, ahora) && !Eventos.navegable(ev, ahora)) {
                s.cierre = Guiones.cierre(ev, this.ctx());
                s.cierreDesde = ahora;
                if (s.cierre) this.locutor.pide(s.cierre, 1);
                else s.cerrada = true;
            }
        }
        for (const id of [...this.seguimiento.keys()]) {
            const s = this.seguimiento.get(id);
            if (!vistos.has(id) && (s.cerrada || !s.cierre)) this.seguimiento.delete(id);
        }
    }

    /** Para s_radio y para el admin. */
    paraCliente(ahora) {
        const a = this.actual;
        return {
            ahora: ahora,
            emisora: this.ajustes().emisora,
            actual: a ? {
                id: a.id, tipo: a.tipo, clase: a.clase || '', archivo: a.archivo, inicio: a.inicio,
                duracion: a.duracion, titulo: a.titulo || '', artista: a.artista || '', texto: a.texto || '',
                evId: a.evId || '', idiomas: a.idiomas || null,
            } : null,
        };
    }

    resumen(ahora) {
        return Object.assign(this.paraCliente(ahora), {
            cola: this.cola.map((s) => ({ tipo: s.tipo, clase: s.clase || '', titulo: s.titulo || '', texto: s.texto || '' })),
            charla: this.charla ? { clase: this.charla.clase,
                texto: this.charla.texto + (this.charla.presenta ? ' ' + this.charla.presenta : '') } : null,
            siguienteTema: this.siguienteTema ? this.siguienteTema.titulo : '',
            urgentes: this.urgentes.map((u) => ({ clase: u.clase, texto: u.texto })),
            sucesos: this.sucesos.map((x) => ({ tipo: x.tipo, texto: x.texto })),
            historial: this.historial.slice().reverse(),
            locutor: this.locutor.resumen(),
        });
    }
}


module.exports = { Emisora, PREPARA_NOTICIA_MS };
