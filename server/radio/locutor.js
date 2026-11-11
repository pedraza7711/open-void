/**
 * ============================================================
 *  RADIO: EL LOCUTOR (F5-TTS)
 *
 *  Convierte texto en voz pidiendoselo al servidor de F5-TTS del usuario
 *  (D:\FASE8 VOICE, puerto 8000, API tipo OpenAI). Una frase tarda de cinco
 *  a diez segundos en una RTX 2060, asi que:
 *
 *   - NUNCA SE ESPERA. `pide(texto)` contesta al momento "listo" o
 *     "pendiente", y la sintesis sigue en segundo plano. La emisora vuelve
 *     a preguntar en el siguiente tic. Es lo que deja probar la parrilla
 *     entera con un locutor falso y un reloj falso.
 *   - UNA A LA VEZ, con prioridad: la noticia de un evento que empieza
 *     pasa delante del relleno. La GPU no gana nada con dos a la vez.
 *   - CACHE EN DISCO. El archivo se llama como el hash del texto y la voz:
 *     la misma frase con la misma voz no se vuelve a generar, ni tras un
 *     reinicio. Lo de mas de 48 h se borra (noticias, horas: no vuelven).
 *   - FRASES FIJAS. El relleno que sale siempre igual y las presentaciones
 *     de los temas se guardan como f_<hash> y no caducan mientras se usen:
 *     solo se borran tras un mes sin sonar (p. ej. al cambiar de voz, que
 *     cambia el hash de todas). En los ratos libres se graban de antemano
 *     (prioridad PREGRABA, detras de todo lo demas).
 *
 *  Si F5 no contesta, todo sigue: la radio pone musica y la noticia sale
 *  igual en pantalla. Se vuelve a probar cada medio minuto.
 *
 *  UN TURNO PARA TODOS. La radio, la IA de la nave y la torre tienen cada
 *  una su locutor, pero F5 es uno y la GPU tambien: con las tres pidiendo a
 *  la vez, F5 las generaba en paralelo y cada frase tardaba de treinta a
 *  cuarenta y cinco segundos (se vio con la torre: "PilotoCarga," en 40 s).
 *  Ahora hay un turno compartido: una sintesis cada vez, y en la cola pasa
 *  antes la prioridad de la tarea y, a igualdad, el `rango` del locutor
 *  (torre 0, IA 1, radio 2).
 *
 *  LOS BANCOS NO HABLAN. Un banco de extremo a extremo arranca el servidor
 *  con NAVES_DATA o PORT, en una carpeta temporal sin las voces ya grabadas:
 *  si F5 estaba encendido, la radio, la IA y la torre volvian a grabar todas
 *  sus frases fijas en cada banco, y luego se borraban con la carpeta. Asi
 *  que con NAVES_DATA o PORT no se pide nada a F5 (ni frases ni pregrabado),
 *  igual que las ayudas a novatos. NAVES_F5=1 lo enciende (lo ponen los
 *  bancos con un F5 de mentira) y NAVES_F5=0 lo apaga. Los bancos que
 *  inyectan su propia peticion no pasan por aqui.
 * ============================================================
 */

const fs = require('fs');
const path = require('path');
const crypto = require('crypto');
const Mp3 = require('./mp3.js');

const CADUCA_MS = 48 * 3600 * 1000;
const DIA = 24 * 3600 * 1000;
const CADUCA_FIJA_MS = 30 * DIA;
const PREGRABA = 2;
const REINTENTO_MS = 60 * 1000;
const SALUD_MS = 30 * 1000;
const PLAZO_MS = 120 * 1000;

/** ¿Se puede pedir voz a F5 en este proceso? Ver la cabecera. */
function f5Encendido() {
    const e = process.env.NAVES_F5;
    if (e === '1') return true;
    if (e === '0') return false;
    return !process.env.NAVES_DATA && !process.env.PORT;
}

// El turno de F5, comun a todos los locutores del proceso.
const turno = { ocupado: false, cola: [] };
function pideTurno(orden) {
    if (!turno.ocupado) { turno.ocupado = true; return Promise.resolve(); }
    return new Promise((res) => {
        turno.cola.push({ orden, res, llegada: turno.cola.length ? turno.cola[turno.cola.length - 1].llegada + 1 : 0 });
        turno.cola.sort((a, b) => a.orden - b.orden || a.llegada - b.llegada);
    });
}
function sueltaTurno() {
    const sig = turno.cola.shift();
    if (sig) sig.res();
    else turno.ocupado = false;
}


/** Duracion de un WAV PCM por su cabecera: bytes de datos / bytes por segundo. */
function duracionWav(buf) {
    if (buf.length < 44 || buf.toString('latin1', 0, 4) !== 'RIFF') return 0;
    let i = 12;
    let porSegundo = 0;
    while (i + 8 <= buf.length) {
        const id = buf.toString('latin1', i, i + 4);
        const tam = buf.readUInt32LE(i + 4);
        if (id === 'fmt ') porSegundo = buf.readUInt32LE(i + 16);
        if (id === 'data') return porSegundo ? Math.round(Math.min(tam, buf.length - i - 8) / porSegundo * 1000) : 0;
        i += 8 + tam + (tam % 2);
    }
    return 0;
}


// Cada cuanto se vuelve a leer la carpeta de voz (enDisco).
const LISTA_MS = 5000;

class Locutor {
    /**
     * `dir`: carpeta de voz/. `ajustes`: funcion que devuelve la config
     * viva (voz, velocidad, f5Url...). `pide`: fetch, inyectable.
     */
    constructor(dir, ajustes, peticion, etiqueta, rango, motor) {
        this.dir = dir;
        // El motor de F5 (server/idioma.js, MOTOR): 'f5-spanish' o 'f5-english'.
        // Entra en el nombre de los archivos salvo el español, para que lo ya
        // grabado siga valiendo.
        this.motor = motor || 'f5-spanish';
        // Quien pasa antes en el turno de F5 a igual prioridad: 0 la torre,
        // 1 la IA, 2 la radio.
        this.rango = rango === undefined ? 2 : rango;
        // Como firma en el registro: la IA de la nave usa el mismo locutor.
        this.etiqueta = etiqueta || '[RADIO]';
        this.ajustes = ajustes;
        this.fetch = peticion || ((...a) => fetch(...a));
        this.fetchInyectado = !!peticion;
        this.memo = new Map();      // clave -> {estado, archivo, duracion, texto, error, reintenta}
        // Lo que hay en la carpeta, leido de una vez (ver enDisco).
        this._lista = null;
        this._listaT = 0;
        this.cola = [];             // [{clave, texto, prioridad}]
        this.ocupado = false;
        this.disponible = false;
        this.ultimaSalud = 0;
        this.ultimoError = '';
        this.generadas = 0;
        this.apagado = !peticion && !f5Encendido();
        if (this.apagado) this.ultimoError = 'F5 apagado (banco de pruebas; NAVES_F5=1 lo enciende)';
    }

    clave(texto) {
        const a = this.ajustes();
        // Recordada por texto mientras no cambie la voz: el pregrabado repasa
        // cientos de frases cada pocos segundos y un sha1 por frase se notaba.
        const voz = [a.voz, a.velocidad, a.pasos, a.semilla].join('|') + (this.motor === 'f5-spanish' ? '' : '|' + this.motor);
        if (this._claveVoz !== voz) { this._claveVoz = voz; this._claves = new Map(); }
        let k = this._claves.get(texto);
        if (k === undefined) {
            k = crypto.createHash('sha1').update(voz + '|' + texto).digest('hex').slice(0, 20);
            if (this._claves.size > 20000) this._claves.clear();
            this._claves.set(texto, k);
        }
        return k;
    }

    /**
     * Estado de la voz de ese texto: {estado:'listo', archivo, duracion},
     * {estado:'pendiente'} o {estado:'error', error}. Si no esta, se
     * encola. `prioridad`: 0 va antes que 1.
     */
    pide(texto, prioridad, fija) {
        const t = String(texto || '').trim();
        if (!t) return { estado: 'error', error: 'texto vacío' };
        const clave = this.clave(t);
        const m = this.memo.get(clave);
        if (m && m.estado === 'listo') {
            if (fija) this.toca(m);
            return m;
        }
        if (m && m.estado === 'pendiente') {
            // Si alguien lo pide con mas prisa, sube en la cola.
            const enCola = this.cola.find((c) => c.clave === clave);
            if (enCola && prioridad < enCola.prioridad) enCola.prioridad = prioridad;
            if (enCola && fija) enCola.fija = true;
            return m;
        }
        if (m && m.estado === 'error' && Date.now() < m.reintenta) return m;

        const guardado = this.delDisco(clave, t, fija);
        if (guardado) return guardado;
        if (this.apagado) {
            const apagado = { estado: 'error', error: this.ultimoError, texto: t, reintenta: Infinity };
            this.memo.set(clave, apagado);
            return apagado;
        }
        const pendiente = { estado: 'pendiente', texto: t };
        this.memo.set(clave, pendiente);
        this.cola.push({ clave, texto: t, prioridad: prioridad === undefined ? 1 : prioridad, fija: !!fija });
        this.trabaja();
        return pendiente;
    }

    /** ¿Esta ya grabado? Sin encolar nada: para el pregrabado. */
    tiene(texto) {
        const t = String(texto || '').trim();
        const clave = this.clave(t);
        const m = this.memo.get(clave);
        if (m) return m.estado === 'listo';
        return !!this.delDisco(clave, t, true);
    }

    /**
     * Los archivos de la carpeta, releidos como mucho cada LISTA_MS. Antes
     * cada frase que faltaba costaba cuatro existsSync, y el pregrabado de
     * la radio, la IA y la torre repasa todas sus frases fijas cada pocos
     * segundos: con la voz sin grabar (F5 apagado, voz nueva) eran cientos
     * de llamadas al disco seguidas y un paron de ~125 ms del servidor
     * entero cada segundo (tests/arbitro_rendimiento.js). Lo que graba este
     * proceso entra en la lista al momento (genera).
     */
    enDisco() {
        const ahora = Date.now();
        if (!this._lista || ahora - this._listaT > LISTA_MS) {
            this._listaT = ahora;
            try { this._lista = new Set(fs.readdirSync(this.dir)); } catch (e) { this._lista = new Set(); }
        }
        return this._lista;
    }

    /** Lo que haya en disco con esa clave, o null. Una fija que estaba como normal pasa a fija. */
    delDisco(clave, t, fija) {
        const hay = this.enDisco();
        for (const nombre of ['f_' + clave, clave]) {
            for (const ext of ['mp3', 'wav']) {
                if (!hay.has(nombre + '.' + ext)) continue;
                let ruta = path.join(this.dir, nombre + '.' + ext);
                if (!fs.existsSync(ruta)) continue;
                const buf = fs.readFileSync(ruta);
                const duracion = ext === 'mp3' ? Mp3.duracionDe(buf) : duracionWav(buf);
                if (!(duracion > 0)) continue;
                let archivo = nombre + '.' + ext;
                if (fija && nombre === clave) {
                    try {
                        fs.renameSync(ruta, path.join(this.dir, 'f_' + archivo));
                        hay.add('f_' + archivo);
                        archivo = 'f_' + archivo;
                        ruta = path.join(this.dir, archivo);
                    } catch (e) { /* se queda como normal */ }
                }
                const listo = { estado: 'listo', archivo: 'voz/' + archivo, duracion, texto: t, ruta: ruta, tocado: 0 };
                this.memo.set(clave, listo);
                if (fija) this.toca(listo);
                return listo;
            }
        }
        return null;
    }

    /** Una fija que se usa no caduca: se le pone la fecha al dia (como mucho una vez al dia). */
    toca(m) {
        const ahora = Date.now();
        if (!m.ruta || !path.basename(m.ruta).startsWith('f_') || ahora - m.tocado < DIA) return;
        m.tocado = ahora;
        try { fs.utimesSync(m.ruta, new Date(ahora), new Date(ahora)); } catch (e) { /* a la proxima */ }
    }

    /** Borra la voz de estos textos (las presentaciones de un tema que ya no esta). */
    borra(textos) {
        for (const texto of textos) {
            const clave = this.clave(String(texto || '').trim());
            this.memo.delete(clave);
            this.cola = this.cola.filter((c) => c.clave !== clave);
            for (const nombre of ['f_' + clave, clave]) {
                for (const ext of ['mp3', 'wav']) {
                    try { fs.unlinkSync(path.join(this.dir, nombre + '.' + ext)); } catch (e) { /* no estaba */ }
                }
            }
        }
    }

    /** Nada en cola ni en marcha, y F5 contesta: momento de pregrabar. */
    libre() {
        return this.disponible && !this.ocupado && this.cola.length === 0;
    }

    /** Saca de la cola lo que ya no hace falta (p. ej. un recordatorio caducado). */
    olvida(texto) {
        const clave = this.clave(String(texto || '').trim());
        this.cola = this.cola.filter((c) => c.clave !== clave);
        const m = this.memo.get(clave);
        if (m && m.estado === 'pendiente') this.memo.delete(clave);
    }

    async trabaja() {
        if (this.ocupado) return;
        this.ocupado = true;
        try {
            while (this.cola.length) {
                this.cola.sort((a, b) => a.prioridad - b.prioridad);
                const tarea = this.cola.shift();
                this.enCurso = tarea;
                await this.sintetiza(tarea);
                this.enCurso = null;
            }
        } finally {
            this.ocupado = false;
        }
    }

    async sintetiza(tarea) {
        // Los bancos inyectan su propio F5 falso: sin turno, no hay GPU.
        const conTurno = !this.fetchInyectado;
        if (conTurno) await pideTurno(tarea.prioridad * 3 + this.rango);
        const a = this.ajustes();
        const t0 = Date.now();
        const controlador = new AbortController();
        const plazo = setTimeout(() => controlador.abort(), PLAZO_MS);
        try {
            const res = await this.fetch(a.f5Url + '/v1/audio/speech', {
                method: 'POST',
                headers: { 'Content-Type': 'application/json' },
                signal: controlador.signal,
                body: JSON.stringify({
                    engine: this.motor, model: this.motor,
                    input: tarea.texto, voice: a.voz, response_format: 'mp3',
                    speed: a.velocidad, nfe_step: a.pasos, seed: a.semilla,
                }),
            });
            if (!res.ok) {
                let detalle = '';
                try { detalle = (await res.text()).slice(0, 200); } catch (e) { /* nada */ }
                throw new Error('F5 contestó ' + res.status + ' ' + detalle);
            }
            const buf = Buffer.from(await res.arrayBuffer());
            // Pedimos mp3, pero si F5 no tiene ffmpeg a mano devuelve WAV.
            const esWav = buf.toString('latin1', 0, 4) === 'RIFF';
            const ext = esWav ? 'wav' : 'mp3';
            const duracion = esWav ? duracionWav(buf) : Mp3.duracionDe(buf);
            if (!(duracion > 0)) throw new Error('F5 devolvió un audio vacío o ilegible');
            fs.mkdirSync(this.dir, { recursive: true });
            const archivo = (tarea.fija ? 'f_' : '') + tarea.clave + '.' + ext;
            const ruta = path.join(this.dir, archivo);
            fs.writeFileSync(ruta + '.tmp', buf);
            fs.renameSync(ruta + '.tmp', ruta);
            if (this._lista) this._lista.add(archivo);
            this.memo.set(tarea.clave, { estado: 'listo', archivo: 'voz/' + archivo, duracion, texto: tarea.texto,
                ruta: ruta, tocado: Date.now() });
            this.disponible = true;
            this.ultimoError = '';
            this.generadas++;
            console.log(this.etiqueta + ' ' + (tarea.prioridad >= PREGRABA ? 'pregrabada' : 'voz lista') + ' en ' + ((Date.now() - t0) / 1000).toFixed(1) + ' s: "'
                + tarea.texto.slice(0, 70) + (tarea.texto.length > 70 ? '…' : '') + '"');
        } catch (e) {
            const msg = e && e.name === 'AbortError' ? 'F5 no contestó a tiempo' : (e && e.message) || String(e);
            this.memo.set(tarea.clave, { estado: 'error', error: msg, texto: tarea.texto, reintenta: Date.now() + REINTENTO_MS });
            this.disponible = false;
            if (msg !== this.ultimoError) console.log(this.etiqueta + ' el locutor no puede hablar: ' + msg);
            this.ultimoError = msg;
        } finally {
            clearTimeout(plazo);
            if (conTurno) sueltaTurno();
        }
    }

    /** Pregunta a F5 si esta vivo. Como mucho cada medio minuto. */
    async salud(ahora) {
        if (this.apagado) return false;
        if (ahora - this.ultimaSalud < SALUD_MS) return this.disponible;
        this.ultimaSalud = ahora;
        const controlador = new AbortController();
        const plazo = setTimeout(() => controlador.abort(), 3000);
        try {
            const res = await this.fetch(this.ajustes().f5Url + '/health', { signal: controlador.signal });
            const cuerpo = res.ok ? await res.json() : {};
            this.disponible = res.ok && (cuerpo.status === undefined || cuerpo.status === 'ready');
        } catch (e) {
            this.disponible = false;
        } finally {
            clearTimeout(plazo);
        }
        return this.disponible;
    }

    /** Borra las voces viejas del disco y de la memoria. */
    poda(ahora) {
        let archivos = [];
        try { archivos = fs.readdirSync(this.dir); } catch (e) { return; }
        for (const f of archivos) {
            const ruta = path.join(this.dir, f);
            try {
                const caduca = f.startsWith('f_') && !f.endsWith('.tmp') ? CADUCA_FIJA_MS : CADUCA_MS;
                if (ahora - fs.statSync(ruta).mtimeMs > caduca) {
                    fs.unlinkSync(ruta);
                    this.memo.delete(f.replace(/^f_/, '').replace(/\.(mp3|wav)(\.tmp)?$/, ''));
                }
            } catch (e) { /* otro proceso lo esta usando: a la proxima */ }
        }
    }

    resumen() {
        return {
            disponible: this.disponible,
            error: this.ultimoError,
            // Lo que se esta pregrabando no cuenta: no hay nadie esperandolo.
            enCola: this.cola.filter((c) => c.prioridad < PREGRABA).length
                + (this.enCurso && this.enCurso.prioridad < PREGRABA ? 1 : 0),
            generadas: this.generadas,
        };
    }
}


module.exports = { Locutor, duracionWav, PREGRABA };
