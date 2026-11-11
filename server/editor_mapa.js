/**
 * EL EDITOR DE MAPA (modo admin)
 *
 * Lo que los admins (admins.js) cambian del mundo desde el juego: objetos colocados en cualquier
 * sitio, piezas fijas del juego movidas, recoloreadas u ocultas, y la biblioteca de diseños hechos
 * con formas geometricas. El servidor valida, guarda y difunde; los clientes solo lo dibujan
 * (client/scripts/MapaEditado.gd) y los admins lo editan (EditorMapa.gd).
 *
 * ESTADO (data/editor/mapa.json):
 *     { version, seq,
 *       objetos: { id: Obj },
 *       fijas:   { clave: {pos?, rot?, escala?, colores?, oculto?} },
 *       disenos: { id: {nombre, autor, fecha, formas: [Forma]} } }
 *
 *   fuente.tipo 'copia': un duplicado de una pieza fija del juego; ref es la clave de esa pieza, y
 *   el cliente la clona de la que tiene dibujada.
 *
 *   Obj = { id, fuente: {tipo, ref}, marco: {tipo, ref}, pos[3], rot[4] (cuaternion x,y,z,w),
 *           escala[3], colores: {"<pieza>": Color}, solido, props }
 *   Color = { color: [r,g,b], emite, metal, rugosidad, alfa }
 *   Forma = { prim, pos[3], rot[4], escala[3], color: [r,g,b], emite, metal, alfa }
 *
 *   marco.tipo: sistema (ref = systemId), planeta (ref = planetId), ciudad / hangar / subte
 *   (ref = cityId). Las estaciones abandonadas NO son un marco: alli no se edita.
 *   La clave de una pieza fija es "<marco.tipo>:<marco.ref>/<ruta del nodo>".
 *
 * HISTORIAL. Cada operacion es una entrada con los cambios que hizo ({coleccion, clave, antes,
 * despues}); se apunta en data/editor/historial.jsonl (auditoria) y en la pila de su autor, que es la
 * que deshace y rehace. Deshacer no pisa lo que otro haya cambiado despues: si la pieza ya no esta
 * como la dejo esa entrada, se niega ('modificado_por_otro').
 *
 * PUNTOS DE GUARDADO. data/editor/puntos/<fecha>_<nombre>.json es una copia entera del estado.
 * Restaurar crea antes un punto automatico ("antes de restaurar ...") y es una entrada mas del
 * historial: tambien se puede deshacer.
 */
const fs = require('fs');
const path = require('path');

const MARCOS = ['sistema', 'planeta', 'ciudad', 'hangar', 'subte'];
const FUENTES = ['deco', 'modelo', 'diseno', 'forma', 'luz', 'texto', 'nave', 'personaje', 'copia'];
const PRIMS = ['caja', 'cilindro', 'esfera', 'cono', 'rampa', 'toro', 'capsula', 'plano'];
const MAX_OBJETOS = 5000;
const MAX_FORMAS = 200;
const MAX_DISENOS = 500;
const MAX_TEXTO = 200;
const MAX_COLORES = 64;
const LIMITE_POS = 5e6;
const ESCALA_MIN = 0.05;
const ESCALA_MAX = 50;
const MAX_PILA = 200;
const MAX_LOTE = 200;

function nuevoEstado() {
    return { version: 1, seq: 0, objetos: {}, fijas: {}, disenos: {} };
}

// ------------------------------------------------------------ validacion

const num = (v) => typeof v === 'number' && Number.isFinite(v);
const acota = (v, a, b) => Math.min(b, Math.max(a, v));

function vec(v, n, lim) {
    if (!Array.isArray(v) || v.length !== n || !v.every(num)) return null;
    if (lim !== undefined && v.some((x) => Math.abs(x) > lim)) return null;
    return v.map(Number);
}

function cuaternion(v) {
    const q = vec(v, 4, 2);
    if (!q) return null;
    const l = Math.hypot(q[0], q[1], q[2], q[3]);
    if (l < 1e-6) return null;
    return q.map((x) => x / l);
}

function escala(v) {
    const e = vec(v, 3);
    if (!e || e.some((x) => x < ESCALA_MIN || x > ESCALA_MAX)) return null;
    return e;
}

function color(c) {
    if (c === undefined || c === null) return null;
    if (Array.isArray(c) && (c.length === 3 || c.length === 4) && c.every(num)) return c.slice(0, 3).map((x) => acota(x, 0, 1));
    return null;
}

// Un color de pieza: lo que no venga o no valga, fuera.
function colorPieza(c) {
    if (!c || typeof c !== 'object') return null;
    const r = {};
    const col = color(c.color);
    if (col) r.color = col;
    if (num(c.emite)) r.emite = acota(c.emite, 0, 20);
    if (num(c.metal)) r.metal = acota(c.metal, 0, 1);
    if (num(c.rugosidad)) r.rugosidad = acota(c.rugosidad, 0, 1);
    if (num(c.alfa)) r.alfa = acota(c.alfa, 0, 1);
    return Object.keys(r).length ? r : null;
}

function colores(m) {
    if (m === undefined) return {};
    if (!m || typeof m !== 'object' || Array.isArray(m)) return null;
    const claves = Object.keys(m);
    if (claves.length > MAX_COLORES) return null;
    const r = {};
    for (const k of claves) {
        if (typeof k !== 'string' || k.length > 200) return null;
        const c = colorPieza(m[k]);
        if (c) r[k] = c;
    }
    return r;
}

function marco(m) {
    if (!m || typeof m !== 'object') return null;
    const tipo = String(m.tipo || '');
    const ref = String(m.ref || '');
    if (!MARCOS.includes(tipo) || !ref || ref.length > 120 || ref.includes('/')) return null;
    return { tipo, ref };
}

function texto(t, max) {
    return typeof t === 'string' && t.length <= max ? t : null;
}

// Las propiedades de cada tipo de objeto, saneadas.
function props(tipo, p) {
    p = p && typeof p === 'object' ? p : {};
    switch (tipo) {
        case 'luz':
            return {
                color: color(p.color) || [1, 1, 1],
                energia: num(p.energia) ? acota(p.energia, 0, 50) : 2,
                alcance: num(p.alcance) ? acota(p.alcance, 0.1, 200) : 8,
                foco: !!p.foco,
                angulo: num(p.angulo) ? acota(p.angulo, 1, 89) : 35,
            };
        case 'texto':
            return {
                texto: texto(p.texto, MAX_TEXTO) !== null ? p.texto : 'Texto',
                tamano: num(p.tamano) ? acota(p.tamano, 0.05, 20) : 1,
                color: color(p.color) || [1, 1, 1],
                brillo: num(p.brillo) ? acota(p.brillo, 0, 10) : 0,
            };
        case 'personaje':
            return {
                look: texto(p.look, 600) !== null ? p.look : '',
                atuendo: texto(p.atuendo, 80) !== null ? p.atuendo : 'Piloto',
                anim: texto(p.anim, 40) !== null ? p.anim : 'Idle',
            };
        default:
            return {};
    }
}

function fuente(f, estado) {
    if (!f || typeof f !== 'object') return null;
    const tipo = String(f.tipo || '');
    const ref = typeof f.ref === 'string' ? f.ref : '';
    if (!FUENTES.includes(tipo) || ref.length > 300) return null;
    switch (tipo) {
        case 'copia':
            // Una copia de una pieza fija del juego: ref es su clave ("<marco>/<ruta>[#i]").
            if (!claveFija(ref)) return null;
            break;
        case 'deco':
            if (!/^[a-z0-9_]+$/.test(ref)) return null;
            break;
        case 'modelo':
        case 'nave':
            if (!/^res:\/\/assets\/[^\s]+\.(glb|tscn)$/.test(ref) || ref.includes('..')) return null;
            break;
        case 'diseno':
            if (!estado.disenos[ref]) return null;
            break;
        case 'forma':
            if (!PRIMS.includes(ref)) return null;
            break;
        default:
            break;
    }
    return { tipo, ref };
}

// Un objeto completo, a partir de lo que manda el cliente. null si no vale.
function saneaObjeto(o, estado) {
    if (!o || typeof o !== 'object') return null;
    const f = fuente(o.fuente, estado);
    const m = marco(o.marco);
    const p = vec(o.pos, 3, LIMITE_POS);
    const r = o.rot === undefined ? [0, 0, 0, 1] : cuaternion(o.rot);
    const e = o.escala === undefined ? [1, 1, 1] : escala(o.escala);
    const c = colores(o.colores);
    if (!f || !m || !p || !r || !e || c === null) return null;
    return {
        fuente: f, marco: m, pos: p, rot: r, escala: e, colores: c,
        solido: o.solido === undefined ? !['luz', 'texto'].includes(f.tipo) : !!o.solido,
        props: props(f.tipo, o.props),
    };
}

function claveFija(k) {
    return typeof k === 'string' && k.length <= 300 && /^(sistema|planeta|ciudad|hangar|subte):[^/]+\/.+/.test(k);
}

function saneaFija(v) {
    if (!v || typeof v !== 'object') return null;
    const r = {};
    if (v.pos !== undefined) { r.pos = vec(v.pos, 3, LIMITE_POS); if (!r.pos) return null; }
    if (v.rot !== undefined) { r.rot = cuaternion(v.rot); if (!r.rot) return null; }
    if (v.escala !== undefined) { r.escala = escala(v.escala); if (!r.escala) return null; }
    if (v.colores !== undefined) { r.colores = colores(v.colores); if (r.colores === null) return null; }
    if (v.oculto !== undefined) r.oculto = !!v.oculto;
    return Object.keys(r).length ? r : null;
}

function saneaDiseno(d) {
    if (!d || typeof d !== 'object') return null;
    const nombre = String(d.nombre || '').trim();
    if (!nombre || nombre.length > 60 || !Array.isArray(d.formas) || !d.formas.length || d.formas.length > MAX_FORMAS) return null;
    const formas = [];
    for (const f of d.formas) {
        if (!f || !PRIMS.includes(f.prim)) return null;
        const p = vec(f.pos, 3, 1000);
        const r = f.rot === undefined ? [0, 0, 0, 1] : cuaternion(f.rot);
        const e = f.escala === undefined ? [1, 1, 1] : vec(f.escala, 3);
        if (!p || !r || !e || e.some((x) => x < 0.005 || x > 500)) return null;
        formas.push({
            prim: f.prim, pos: p, rot: r, escala: e,
            color: color(f.color) || [0.7, 0.7, 0.72],
            emite: num(f.emite) ? acota(f.emite, 0, 20) : 0,
            metal: num(f.metal) ? acota(f.metal, 0, 1) : 0,
            alfa: num(f.alfa) ? acota(f.alfa, 0, 1) : 1,
        });
    }
    return { nombre, formas };
}

// ------------------------------------------------------------ el editor

const copia = (x) => (x === undefined ? undefined : JSON.parse(JSON.stringify(x)));
const igual = (a, b) => JSON.stringify(a === undefined ? null : a) === JSON.stringify(b === undefined ? null : b);

class Editor {
    /**
     * `dir`: la carpeta donde guarda (data/editor). null = solo en memoria (los tests).
     */
    constructor(dir) {
        this.dir = dir;
        this.estado = nuevoEstado();
        this.n = 0;                      // numero de la ultima entrada del historial
        this.pilas = {};                 // autor -> {hechas: [entrada], deshechas: [entrada]}
        if (dir) this._carga();
    }

    // --- archivo

    _ruta(nombre) {
        return path.join(this.dir, nombre);
    }

    _carga() {
        try {
            fs.mkdirSync(this._ruta('puntos'), { recursive: true });
        } catch (e) { /* ya existe */ }
        try {
            const d = JSON.parse(fs.readFileSync(this._ruta('mapa.json'), 'utf8'));
            if (d && d.objetos && d.fijas && d.disenos) {
                this.estado = Object.assign(nuevoEstado(), d);
            }
        } catch (e) { /* sin mapa todavia */ }
        try {
            const lineas = fs.readFileSync(this._ruta('historial.jsonl'), 'utf8').trim().split('\n');
            const ultima = lineas.length ? JSON.parse(lineas[lineas.length - 1]) : null;
            this.n = ultima && num(ultima.n) ? ultima.n : 0;
        } catch (e) { this.n = 0; }
    }

    _guarda() {
        if (!this.dir) return;
        const ruta = this._ruta('mapa.json');
        fs.writeFileSync(ruta + '.tmp', JSON.stringify(this.estado));
        fs.renameSync(ruta + '.tmp', ruta);
    }

    _apunta(entrada) {
        if (!this.dir) return;
        fs.appendFileSync(this._ruta('historial.jsonl'), JSON.stringify(entrada) + '\n');
    }

    // --- nucleo: aplicar cambios y registrarlos

    _valor(col, clave) {
        if (col === '*') return this.estado;
        return this.estado[col][clave];
    }

    _pon(col, clave, valor) {
        if (col === '*') {
            this.estado = copia(valor);
            return;
        }
        if (valor === undefined || valor === null) delete this.estado[col][clave];
        else this.estado[col][clave] = copia(valor);
    }

    _pila(autor) {
        if (!this.pilas[autor]) this.pilas[autor] = { hechas: [], deshechas: [] };
        return this.pilas[autor];
    }

    // Aplica una lista de cambios {coleccion, clave, despues} y deja la entrada en el historial.
    _registra(autor, op, cambios, deshacible = true) {
        for (const c of cambios) {
            c.antes = copia(this._valor(c.coleccion, c.clave));
            this._pon(c.coleccion, c.clave, c.despues);
        }
        this.n += 1;
        const entrada = { n: this.n, t: Date.now(), autor, op, cambios };
        this._guarda();
        this._apunta(entrada);
        if (deshacible) {
            const p = this._pila(autor);
            p.hechas.push(entrada);
            if (p.hechas.length > MAX_PILA) p.hechas.shift();
            p.deshechas = [];
        }
        return entrada;
    }

    // Lo que hay que mandar a los clientes de una entrada: cada coleccion/clave con su valor nuevo.
    static difusion(entrada) {
        if (entrada.cambios.some((c) => c.coleccion === '*')) return { recarga: true, n: entrada.n };
        return {
            n: entrada.n,
            cambios: entrada.cambios.map((c) => ({ coleccion: c.coleccion, clave: c.clave, valor: c.despues === undefined ? null : c.despues })),
        };
    }

    // --- operaciones

    // Los cambios de una operacion sobre objetos o piezas fijas, sin aplicarlos. `nuevos`: objetos
    // que ya se van a crear en el mismo lote (cuentan para el limite).
    _prepara(d, nuevos) {
        switch (d.op) {
            case 'crea': {
                if (Object.keys(this.estado.objetos).length + nuevos >= MAX_OBJETOS) return { ok: false, motivo: 'demasiados_objetos' };
                const o = saneaObjeto(d.obj, this.estado);
                if (!o) return { ok: false, motivo: 'objeto_invalido' };
                this.estado.seq += 1;
                const id = 'm' + this.estado.seq.toString(36);
                o.id = id;
                return { ok: true, id, cambios: [{ coleccion: 'objetos', clave: id, despues: o }] };
            }
            case 'edita': {
                const viejo = this.estado.objetos[d.id];
                if (!viejo) return { ok: false, motivo: 'no_existe' };
                const junto = Object.assign(copia(viejo), d.cambios || {});
                junto.fuente = viejo.fuente;               // lo que es no cambia: se borra y se crea otro
                const o = saneaObjeto(junto, this.estado);
                if (!o) return { ok: false, motivo: 'objeto_invalido' };
                o.id = viejo.id;
                return { ok: true, id: d.id, cambios: [{ coleccion: 'objetos', clave: d.id, despues: o }] };
            }
            case 'borra': {
                if (!this.estado.objetos[d.id]) return { ok: false, motivo: 'no_existe' };
                return { ok: true, id: d.id, cambios: [{ coleccion: 'objetos', clave: d.id, despues: null }] };
            }
            case 'fija': {
                if (!claveFija(d.clave)) return { ok: false, motivo: 'clave_invalida' };
                const v = saneaFija(d.valor);
                if (!v) return { ok: false, motivo: 'valor_invalido' };
                return { ok: true, cambios: [{ coleccion: 'fijas', clave: d.clave, despues: v }] };
            }
            case 'restaura_fija': {
                if (!this.estado.fijas[d.clave]) return { ok: false, motivo: 'no_existe' };
                return { ok: true, cambios: [{ coleccion: 'fijas', clave: d.clave, despues: null }] };
            }
            default:
                return { ok: false, motivo: 'op_desconocida' };
        }
    }

    /**
     * Una operacion del editor. `datos.op` elige cual. Devuelve {ok, motivo?, id?, entrada?}.
     */
    opera(autor, datos) {
        const d = datos || {};
        switch (d.op) {
            case 'crea':
            case 'edita':
            case 'borra':
            case 'fija':
            case 'restaura_fija': {
                const p = this._prepara(d, 0);
                if (!p.ok) return p;
                const entrada = this._registra(autor, d.op, p.cambios);
                return p.id ? { ok: true, id: p.id, entrada } : { ok: true, entrada };
            }
            case 'lote': {
                // Varias operaciones como UNA entrada del historial: mover un grupo y deshacerlo de una
                // vez. O todas o ninguna.
                const ops = Array.isArray(d.ops) ? d.ops : [];
                if (!ops.length || ops.length > MAX_LOTE) return { ok: false, motivo: 'lote_invalido' };
                const cambios = [];
                const ids = [];
                let nuevos = 0;
                for (const o of ops) {
                    if (!o || !['crea', 'edita', 'borra', 'fija', 'restaura_fija'].includes(o.op)) return { ok: false, motivo: 'lote_invalido' };
                    const p = this._prepara(o, nuevos);
                    if (!p.ok) return p;
                    if (o.op === 'crea') nuevos += 1;
                    cambios.push(...p.cambios);
                    ids.push(p.id || '');
                }
                const entrada = this._registra(autor, 'lote', cambios);
                return { ok: true, ids, entrada };
            }
            case 'diseno_guarda': {
                const s = saneaDiseno(d.diseno);
                if (!s) return { ok: false, motivo: 'diseno_invalido' };
                let id = typeof d.id === 'string' && this.estado.disenos[d.id] ? d.id : null;
                if (!id) {
                    if (Object.keys(this.estado.disenos).length >= MAX_DISENOS) return { ok: false, motivo: 'demasiados_disenos' };
                    this.estado.seq += 1;
                    id = 'd' + this.estado.seq.toString(36);
                }
                s.autor = autor;
                s.fecha = Date.now();
                const entrada = this._registra(autor, 'diseno_guarda', [{ coleccion: 'disenos', clave: id, despues: s }]);
                return { ok: true, id, entrada };
            }
            case 'diseno_borra': {
                if (!this.estado.disenos[d.id]) return { ok: false, motivo: 'no_existe' };
                const usado = Object.values(this.estado.objetos).some((o) => o.fuente.tipo === 'diseno' && o.fuente.ref === d.id);
                if (usado) return { ok: false, motivo: 'diseno_en_uso' };
                const entrada = this._registra(autor, 'diseno_borra', [{ coleccion: 'disenos', clave: d.id, despues: null }]);
                return { ok: true, id: d.id, entrada };
            }
            default:
                return { ok: false, motivo: 'op_desconocida' };
        }
    }

    // Deshace la ultima entrada de `autor` si nadie ha tocado despues lo que cambio.
    deshace(autor) {
        const p = this._pila(autor);
        const e = p.hechas[p.hechas.length - 1];
        if (!e) return { ok: false, motivo: 'nada_que_deshacer' };
        for (const c of e.cambios) {
            if (!igual(this._valor(c.coleccion, c.clave), c.despues)) return { ok: false, motivo: 'modificado_por_otro' };
        }
        p.hechas.pop();
        const inverso = e.cambios.slice().reverse().map((c) => ({ coleccion: c.coleccion, clave: c.clave, despues: copia(c.antes) }));
        const entrada = this._registra(autor, 'deshace:' + e.n, inverso, false);
        p.deshechas.push(e);
        return { ok: true, entrada, deshecha: e.n };
    }

    rehace(autor) {
        const p = this._pila(autor);
        const e = p.deshechas[p.deshechas.length - 1];
        if (!e) return { ok: false, motivo: 'nada_que_rehacer' };
        for (const c of e.cambios) {
            if (!igual(this._valor(c.coleccion, c.clave), c.antes)) return { ok: false, motivo: 'modificado_por_otro' };
        }
        p.deshechas.pop();
        const otra = e.cambios.map((c) => ({ coleccion: c.coleccion, clave: c.clave, despues: copia(c.despues) }));
        const entrada = this._registra(autor, 'rehace:' + e.n, otra, false);
        p.hechas.push(e);
        return { ok: true, entrada, rehecha: e.n };
    }

    // Lo de la pila del autor, para el panel: las ultimas entradas deshacibles y rehacibles.
    pila(autor) {
        const p = this._pila(autor);
        const resume = (e) => ({ n: e.n, t: e.t, op: e.op, claves: e.cambios.map((c) => c.clave) });
        return { hechas: p.hechas.slice(-50).map(resume), deshechas: p.deshechas.slice(-50).map(resume) };
    }

    // --- puntos de guardado

    creaPunto(autor, nombre) {
        const limpio = String(nombre || '').trim().slice(0, 60) || 'punto';
        const fecha = Date.now();
        const slug = limpio.toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '').replace(/[^a-z0-9]+/g, '_').replace(/^_|_$/g, '') || 'punto';
        const id = new Date(fecha).toISOString().replace(/[-:]/g, '').replace(/\..+/, '') + '_' + slug;
        const punto = { id, nombre: limpio, fecha, autor, objetos: Object.keys(this.estado.objetos).length, estado: copia(this.estado) };
        if (this.dir) {
            const ruta = this._ruta(path.join('puntos', id + '.json'));
            fs.writeFileSync(ruta + '.tmp', JSON.stringify(punto));
            fs.renameSync(ruta + '.tmp', ruta);
        } else {
            this._puntosMemoria = this._puntosMemoria || {};
            this._puntosMemoria[id] = punto;
        }
        return { ok: true, id };
    }

    puntos() {
        let todos = [];
        if (this.dir) {
            let archivos = [];
            try { archivos = fs.readdirSync(this._ruta('puntos')).filter((f) => f.endsWith('.json')); } catch (e) { archivos = []; }
            for (const f of archivos) {
                try {
                    const p = JSON.parse(fs.readFileSync(this._ruta(path.join('puntos', f)), 'utf8'));
                    todos.push({ id: p.id, nombre: p.nombre, fecha: p.fecha, autor: p.autor, objetos: p.objetos });
                } catch (e) { /* uno roto no tapa los demas */ }
            }
        } else {
            todos = Object.values(this._puntosMemoria || {}).map((p) => ({ id: p.id, nombre: p.nombre, fecha: p.fecha, autor: p.autor, objetos: p.objetos }));
        }
        return todos.sort((a, b) => b.fecha - a.fecha);
    }

    restauraPunto(autor, id) {
        let punto = null;
        if (typeof id !== 'string' || !/^[A-Za-z0-9_]+$/.test(id)) return { ok: false, motivo: 'no_existe' };
        if (this.dir) {
            try { punto = JSON.parse(fs.readFileSync(this._ruta(path.join('puntos', id + '.json')), 'utf8')); } catch (e) { punto = null; }
        } else {
            punto = (this._puntosMemoria || {})[id] || null;
        }
        if (!punto || !punto.estado) return { ok: false, motivo: 'no_existe' };
        this.creaPunto(autor, 'antes de restaurar ' + punto.nombre);
        const nuevo = Object.assign(nuevoEstado(), copia(punto.estado));
        nuevo.seq = Math.max(nuevo.seq || 0, this.estado.seq);    // que no se repitan ids
        const entrada = this._registra(autor, 'restaura:' + id, [{ coleccion: '*', clave: '*', despues: nuevo }]);
        return { ok: true, entrada };
    }

    // --- lo que ven los clientes

    // Lo de un marco: sus objetos y las piezas fijas modificadas.
    marco(tipo, ref) {
        const objetos = Object.values(this.estado.objetos).filter((o) => o.marco.tipo === tipo && o.marco.ref === ref);
        const pre = tipo + ':' + ref + '/';
        const fijas = {};
        for (const k of Object.keys(this.estado.fijas)) {
            if (k.startsWith(pre)) fijas[k] = this.estado.fijas[k];
        }
        return { objetos, fijas };
    }

    disenos() {
        return this.estado.disenos;
    }
}

module.exports = { Editor, MARCOS, FUENTES, PRIMS, saneaObjeto, nuevoEstado };
