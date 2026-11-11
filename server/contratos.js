/**
 * CONTRATOS DE TRANSPORTE
 *
 * Cada puesto de carga tiene un TABLON con unas pocas ofertas, que salen de lo
 * que produce ese puesto y consume el destino (puestos.js: ECONOMIA). Una
 * oferta dice que, cuanto, de donde a donde, en que plazo, cuanto paga y que
 * reputacion pide la empresa.
 *
 * Aceptar NO completa nada: crea las cajas en los pales del muelle de origen
 * (cajas.js) y el contrato queda pendiente. Se cumple caja a caja, al dejarlas
 * en la bahia de entrega indicada del puesto destino ("Entrega 3/8"). Con la
 * ultima se LIQUIDA: pago base, mas bonos por rapidez, mercancia intacta y
 * carga bien amarrada, menos daños y retraso. Es el recibo de la idea.
 *
 * EL PLAZO SOLO CORRE CON EL PILOTO CONECTADO: se acumula `usadoS` por segundo
 * de conexion. Pasado el doble del plazo, el contrato falla.
 *
 * Persistente en data/contratos.json. No sabe de sockets: server.js valida la
 * geometria (terminal, bahias) y llama aqui.
 */

const fs = require('fs');
const Ajustes = require('./ajustes');
const path = require('path');
const { DATA } = require('./rutas');
const Cajas = require('./cajas');
const Puestos = require('./puestos');
const Reputacion = require('./reputacion');
const Clima = require('./clima');

const ARCHIVO = () => path.join(DATA, 'contratos.json');
const OFERTAS_POR_PUESTO = 6;
const CERCA_KM = 45;            // a que distancia un destino del mismo planeta pesa la mitad (ver _nuevaOferta)
const CERCA_EXP = 3;            // y con que fuerza cae a partir de ahi
const KG_MENOR = 600;           // un encargo menor cabe de sobra en la Freelancer (1500 kg sin mejorar)
const MAX_ACTIVOS = 3;
const VIDA_OFERTA_MIN = [30, 60];
const RECIBOS_MAX = 20;
const TARIFA = { normal: 1.0, fragil: 1.4, refrigerada: 1.3, peligrosa: 1.8, valiosa: 1.2 };
// Cuantas cajas por contrato, por talla.
const CAJAS = { S: [2, 8], M: [2, 6], L: [1, 3] };

// CONVOY (fase 4 del multijugador): muchas cajas medianas, mas de lo que
// carga una Freelancer sola, y mejor pagado. Solo lo acepta un escuadron con
// al menos CONVOY_MIN_PILOTOS pilotos en el puesto.
const CONVOY_MIN_PILOTOS = 2;
const CONVOY_CAJAS = [18, 24];
const CONVOY_PAGO = 1.7;
const CONVOY_PLUS = 600;
const CONVOY_PROB = 0.4;          // en cada reposicion de un tablon sin convoy
const CONVOY_VIDA_MIN = [40, 90];
const REPARTOS = ['iguales', 'cajas'];

let estado = null;   // { version, seq, ofertas: {puestoId: [c]}, activos: {id: c}, recibos: {token: [r]} }

function _vacio() {
    return { version: 1, seq: 4700, ofertas: {}, activos: {}, recibos: {}, stock: {} };
}

// ------------------------------------------------------------ economia viva
// Cada puesto tiene EXISTENCIAS (0-100) de lo que consume. Bajan con el uso
// (CONSUMO_H por hora), las reponen las entregas (cada caja, POR_CAJA) y, poco
// a poco, los cargueros NPC (SUMINISTRO_NPC_H), para que el mundo no se muera
// sin jugadores. Con menos de URGENTE, los contratos hacia ese puesto salen
// como DEMANDA URGENTE y pagan de 2 a 4 veces.
const STOCK_INICIAL = 60;
const CONSUMO_H = 9;
const SUMINISTRO_NPC_H = 4;
const POR_CAJA = 3;
const URGENTE = 20;

function _stock(puesto) {
    const e = _e();
    if (!e.stock) e.stock = {};
    const s = e.stock[puesto.id] || (e.stock[puesto.id] = {});
    for (const p of puesto.consume || []) if (!Number.isFinite(s[p])) s[p] = STOCK_INICIAL;
    return s;
}

/**
 * Avanza el consumo `horas` en todos los puestos del mundo. Con un temporal
 * en su comarca (clima.js) un pueblo gasta mas deprisa: los caminos se
 * cortan y se tira de la despensa.
 */
function consume(mundo, horas, ahora = Date.now()) {
    for (const { puesto, planeta } of mundo.puestos) {
        const s = _stock(puesto);
        const k = 0.6 + (_hash(puesto.id) % 80) / 100;      // cada puesto a su ritmo
        const m = temporal(puesto, planeta, ahora).mult;
        for (const p of Object.keys(s)) {
            s[p] = Math.max(0, Math.min(100, s[p] - (Ajustes.valor('stock_consumo_h') * k * m - Ajustes.valor('stock_npc_h')) * horas));
        }
    }
}

/** El temporal sobre un puesto ahora: {episodio, fuerza, mult} (mult 1 si no hay). */
function temporal(puesto, planeta, ahora = Date.now()) {
    if (!planeta || puesto.nx === undefined) return { episodio: '', fuerza: 0, mult: 1 };
    const c = Clima.en(planeta, [puesto.nx, puesto.ny, puesto.nz], ahora);
    return { episodio: c.episodio, fuerza: c.fuerza, mult: Clima.multConsumo(c.fuerza) };
}

function existencias(puesto) {
    return Object.assign({}, _stock(puesto));
}

function carga() {
    try {
        const d = JSON.parse(fs.readFileSync(ARCHIVO(), 'utf8'));
        estado = (d && d.activos) ? d : _vacio();
    } catch (e) {
        estado = _vacio();
    }
    return estado;
}

function _e() {
    if (!estado) carga();
    return estado;
}

function guarda() {
    try {
        fs.mkdirSync(DATA, { recursive: true });
        const tmp = ARCHIVO() + '.tmp';
        fs.writeFileSync(tmp, JSON.stringify(_e()));
        fs.renameSync(tmp, ARCHIVO());
    } catch (err) {
        console.error('[CONTRATOS] no se pudo guardar:', err.message);
    }
}

// Generador determinista (mulberry32) para el tablon.
function _rng(semilla) {
    let a = semilla >>> 0;
    return () => {
        a = (a + 0x6D2B79F5) >>> 0;
        let t = a;
        t = Math.imul(t ^ (t >>> 15), t | 1);
        t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function _hash(s) {
    let h = 2166136261;
    for (let i = 0; i < s.length; i++) { h ^= s.charCodeAt(i); h = Math.imul(h, 16777619); }
    return h >>> 0;
}

/**
 * Ruta entre dos puestos: km (para el pago), segundos estimados (para el
 * plazo) y alcance. `mundo.saltos(a, b)` = puertas entre dos sistemas.
 */
function ruta(mundo, a, b) {
    if (a.planeta.id === b.planeta.id) {
        const dot = a.puesto.nx * b.puesto.nx + a.puesto.ny * b.puesto.ny + a.puesto.nz * b.puesto.nz;
        const arco = Math.acos(Math.max(-1, Math.min(1, dot))) * (a.planeta.radius || 7000);
        return { alcance: 'local', km: arco / 1000, estimadoS: arco / 60 + 180 };
    }
    if (a.planeta.systemId === b.planeta.systemId) {
        const d = Math.hypot(a.planeta.x - b.planeta.x, a.planeta.y - b.planeta.y, a.planeta.z - b.planeta.z);
        return { alcance: 'interplanetario', km: d / 1000 + 6, estimadoS: d / 250 + 2 * (3500 / 60) + 240 };
    }
    const saltos = Math.max(1, mundo.saltos(a.planeta.systemId, b.planeta.systemId));
    return { alcance: 'intersistema', km: 30 * saltos + 10, estimadoS: saltos * (60 + 30000 / 250) + 2 * (3500 / 60) + 300 };
}

// Un ENCARGO MENOR es lo que cualquiera puede aceptar con la nave de inicio:
// local, cajas pequeñas, sin compartimento ni licencia, y sin reputacion.
// Cada tablon lleva al menos uno, o un novato con el explorador podria
// encontrarse un tablon entero de cajas grandes y rutas a otros sistemas.
function esMenor(c) {
    return c.alcance === 'local' && c.talla !== 'L' && c.kg <= Ajustes.valor('contratos_kg_menor') && !c.requisitos.compartimento
        && !c.requisitos.licencia && c.repMin === 0 && !c.fianza;
}

function _nuevaOferta(mundo, origen, rnd, ahora, menor = false, convoy = false, soloProducto = null) {
    const e = _e();
    let prods = origen.puesto.produce || [];
    if (soloProducto) prods = prods.filter((pr) => pr === soloProducto);
    if (menor) prods = prods.filter((pr) => ['normal', 'fragil'].includes((Cajas.producto(pr) || {}).categoria));
    // El convoy: mercancia corriente en cajas medianas, sin frio ni licencia:
    // lo dificil es el peso, no el trato.
    if (convoy) prods = prods.filter((pr) => { const q = Cajas.producto(pr) || {}; return q.categoria === 'normal' && (q.tallas || []).includes('M'); });
    if (!prods.length) return null;
    const producto = prods[Math.floor(rnd() * prods.length)];
    const p = Cajas.producto(producto);
    if (!p) return null;
    const destinos = mundo.puestos.filter((d) => d.puesto.id !== origen.puesto.id && (d.puesto.consume || []).includes(producto));
    if (!destinos.length) return null;
    // Local 60 %, a otro planeta 30 %, a otro sistema 10 % (si los hay).
    const grupos = {
        local: destinos.filter((d) => d.planeta.id === origen.planeta.id),
        interplanetario: destinos.filter((d) => d.planeta.id !== origen.planeta.id && d.planeta.systemId === origen.planeta.systemId),
        intersistema: destinos.filter((d) => d.planeta.systemId !== origen.planeta.systemId),
    };
    const tiro = rnd();
    let lista = tiro < 0.6 ? grupos.local : (tiro < 0.9 ? grupos.interplanetario : grupos.intersistema);
    if (menor) lista = grupos.local;
    if (convoy) lista = grupos.local.concat(grupos.interplanetario);
    if (!lista.length && !menor) lista = grupos.local.length ? grupos.local : (grupos.interplanetario.length ? grupos.interplanetario : grupos.intersistema);
    if (!lista.length) return null;
    // Mas probable cuanto mas le falta al destino.
    // Y, en el mismo planeta, cuanto mas cerca: con pueblos por todo el planeta (sectores.js) un
    // destino al azar caeria a mas de 100 km de media. A CERCA_KM pesa la mitad; al doble, la novena parte.
    const cerca = (d) => (d.planeta.id === origen.planeta.id ? 1 / (1 + Math.pow(ruta(mundo, origen, d).km / CERCA_KM, CERCA_EXP)) : 1);
    const pesos = lista.map((d) => (1 + (100 - (_stock(d.puesto)[producto] ?? STOCK_INICIAL)) / 25) * cerca(d));
    let tiroD = rnd() * pesos.reduce((a, b) => a + b, 0);
    let destino = lista[lista.length - 1];
    for (let k = 0; k < lista.length; k++) {
        tiroD -= pesos[k];
        if (tiroD <= 0) { destino = lista[k]; break; }
    }
    const r = ruta(mundo, origen, destino);
    const stockDestino = _stock(destino.puesto)[producto] ?? STOCK_INICIAL;
    const tallas = p.tallas.filter((t) => CAJAS[t] && (!menor || t !== 'L'));
    if (!tallas.length) return null;
    const talla = convoy ? 'M' : (menor && tallas.includes('S')) ? 'S' : (tallas[Math.floor(rnd() * tallas.length)] || 'S');
    // La carga valiosa va en pocas cajas: cada una vale una fortuna.
    const [nMin, nMax] = p.categoria === 'valiosa' ? [1, 3] : CAJAS[talla];
    const kgMedio = (Cajas.TALLAS[talla].kg[0] + Cajas.TALLAS[talla].kg[1]) / 2;
    let nCajas = nMin + Math.floor(rnd() * (nMax - nMin + 1));
    if (menor) nCajas = Math.max(1, Math.min(nCajas, 4, Math.floor(Ajustes.valor('contratos_kg_menor') / kgMedio)));
    if (convoy) nCajas = CONVOY_CAJAS[0] + Math.floor(rnd() * (CONVOY_CAJAS[1] - CONVOY_CAJAS[0] + 1));
    const kg = Math.round(nCajas * kgMedio);
    const valor = Math.round(kg * p.valorKg);
    const urgente = stockDestino < Ajustes.valor('stock_urgente');
    let pago = 250 + kg * (0.35 + r.km * 0.11) * (TARIFA[p.categoria] || 1);
    if (p.categoria === 'valiosa') pago += valor * 0.04;
    if (urgente) pago *= 2 + (Ajustes.valor('stock_urgente') - stockDestino) / 10;
    if (convoy) pago = pago * Ajustes.valor('convoy_pago') + Ajustes.valor('convoy_plus');
    pago = Math.round(pago / 10) * 10;
    const plazoS = Math.round((r.estimadoS * (urgente ? 1.6 : 2.2) + 600) / 60) * 60;
    const empresa = Puestos.EMPRESAS[origen.puesto.empresaId] || { id: '', nombre: '', repMin: 0 };
    let repMin = empresa.repMin + (r.alcance === 'interplanetario' ? 10 : 0) + (r.alcance === 'intersistema' ? 25 : 0)
        + (valor > 20000 ? 15 : 0);
    repMin = menor ? 0 : Math.min(convoy ? 40 : 90, repMin);
    const modeloDestino = Puestos.modelo(destino.puesto);
    const bahia = 1 + Math.floor(rnd() * Math.max(1, modeloDestino ? modeloDestino.bahias.length : 1));
    e.seq += 1 + Math.floor(rnd() * 5);
    const vidaMin = convoy ? CONVOY_VIDA_MIN : VIDA_OFERTA_MIN;
    const vida = vidaMin[0] + rnd() * (vidaMin[1] - vidaMin[0]);
    return {
        id: '#' + e.seq,
        empresaId: empresa.id, empresa: empresa.nombre,
        producto, nombreProducto: p.nombre, categoria: p.categoria,
        origen: origen.puesto.id, origenNombre: origen.puesto.nombre, origenPlaneta: origen.planeta.id,
        origenSistema: origen.planeta.systemId,
        destino: destino.puesto.id, destinoNombre: destino.puesto.nombre, destinoPlaneta: destino.planeta.id,
        destinoSistema: destino.planeta.systemId,
        bahia, alcance: r.alcance, km: Math.round(r.km * 10) / 10,
        nCajas, talla, kg, valor,
        pagoBase: pago, plazoS,
        fianza: p.categoria === 'valiosa' ? Math.round(valor * 0.2) : 0,
        repMin, urgente, menor,
        // Si el destino esta urgido por un temporal (clima.js), cual.
        clima: urgente ? (Clima.NOMBRE[temporal(destino.puesto, destino.planeta, ahora).episodio] || undefined) : undefined,
        // CONVOY: solo lo acepta un escuadron con al menos minPilotos en el puesto.
        convoy: convoy || undefined, minPilotos: convoy ? Ajustes.valor('convoy_min_pilotos') : undefined,
        requisitos: {
            compartimento: p.categoria === 'refrigerada' ? 'refrigerado' : (p.categoria === 'peligrosa' ? 'contencion' : null),
            licencia: p.categoria === 'peligrosa' ? 'peligrosas' : null,
            transpaleta: talla === 'L',
        },
        creado: ahora, caduca: Math.round(ahora + vida * 60000),
        estado: 'ofertado',
    };
}

/**
 * Repone los tablones: quita lo caducado y rellena hasta OFERTAS_POR_PUESTO.
 * `mundo`: { puestos: [{puesto, planeta}], saltos(a, b) }.
 */
function repone(mundo, ahora = Date.now()) {
    const e = _e();
    let cambio = false;
    for (const origen of mundo.puestos) {
        const id = origen.puesto.id;
        // Los encargos de pilotos no caducan aqui (hay que devolverles la
        // garantia: caducaEncargos) ni cuentan para rellenar el tablon.
        const todas = e.ofertas[id] || [];
        const deJugador = todas.filter((c) => c.deJugador);
        // El convoy no cuenta para los seis: va aparte, y como mucho uno.
        const convoyes = todas.filter((c) => c.convoy && !c.deJugador && c.caduca > ahora).slice(0, 1);
        const lista = todas.filter((c) => !c.deJugador && !c.convoy && c.caduca > ahora);
        if (lista.length + deJugador.length + convoyes.length !== todas.length) cambio = true;
        const rnd = _rng(_hash(id + ':' + Math.floor(ahora / 60000)) ^ e.seq);
        let intentos = 0;
        while (lista.length < Ajustes.valor('contratos_por_puesto') && intentos++ < Ajustes.valor('contratos_por_puesto') * 3) {
            const c = _nuevaOferta(mundo, origen, rnd, ahora);
            if (c) { lista.push(c); cambio = true; }
        }
        // Si alguien a quien este puesto abastece se ha quedado sin algo, el
        // tablon REACCIONA: la oferta mas vieja deja sitio a una urgente.
        const hayUrgente = lista.some((c) => c.urgente);
        const necesitado = !hayUrgente && (origen.puesto.produce || []).some((prod) => mundo.puestos.some(
            (d) => d.puesto.id !== id && (d.puesto.consume || []).includes(prod) && (_stock(d.puesto)[prod] ?? STOCK_INICIAL) < Ajustes.valor('stock_urgente')));
        if (necesitado) {
            for (let k = 0; k < 12; k++) {
                const c = _nuevaOferta(mundo, origen, rnd, ahora);
                if (c && c.urgente) {
                    lista.sort((x, y) => x.creado - y.creado);
                    if (lista.length >= Ajustes.valor('contratos_por_puesto')) lista.shift();
                    lista.push(c);
                    cambio = true;
                    break;
                }
            }
        }
        // Variedad: al menos una oferta de cada producto que el puesto puede
        // mandar a alguien. Con dos productos y siete ofertas al azar, a veces
        // la colonia ofrecia solo grano y ni un refrigerado.
        for (const prod of origen.puesto.produce || []) {
            if (lista.some((c) => c.producto === prod)) continue;
            const c = _nuevaOferta(mundo, origen, rnd, ahora, false, false, prod);
            if (!c) continue;
            lista.sort((x, y) => x.creado - y.creado);
            const i = lista.findIndex((x) => !x.urgente && !esMenor(x) && lista.filter((y) => y.producto === x.producto).length > 1);
            if (lista.length >= Ajustes.valor('contratos_por_puesto') && i >= 0) lista.splice(i, 1);
            if (lista.length < Ajustes.valor('contratos_por_puesto')) { lista.push(c); cambio = true; }
        }
        // Siempre un encargo menor: sustituye a la oferta mas vieja no urgente.
        if (!lista.some(esMenor)) {
            for (let k = 0; k < 8; k++) {
                const c = _nuevaOferta(mundo, origen, rnd, ahora, true);
                if (c && esMenor(c)) {
                    lista.sort((x, y) => x.creado - y.creado);
                    const i = lista.findIndex((x) => !x.urgente);
                    if (lista.length >= Ajustes.valor('contratos_por_puesto') && i >= 0) lista.splice(i, 1);
                    lista.push(c);
                    cambio = true;
                    break;
                }
            }
        }
        if (!convoyes.length && rnd() < Ajustes.valor('convoy_prob')) {
            const c = _nuevaOferta(mundo, origen, rnd, ahora, false, true);
            if (c) { convoyes.push(c); cambio = true; }
        }
        e.ofertas[id] = lista.concat(convoyes, deJugador);
    }
    if (cambio) guarda();
    return cambio;
}

function ofertas(puestoId) {
    return (_e().ofertas[puestoId] || []).slice();
}

function activosDe(token) {
    return Object.values(_e().activos).filter((c) => c.token === token);
}

function activo(id) {
    return _e().activos[id] || null;
}

function recibosDe(token) {
    return (_e().recibos[token] || []).slice();
}

/**
 * Aceptar una oferta: comprueba reputacion, deuda, contratos activos y que la
 * nave pueda con la carga; cobra la fianza y crea las cajas en el muelle.
 * `opciones.capacidad`: {pesoMax, volumen}; `opciones.nRanuras`: del muelle.
 */
function acepta(id, ship, opciones, ahora = Date.now()) {
    const e = _e();
    let puestoId = null;
    let c = null;
    for (const [pid, lista] of Object.entries(e.ofertas)) {
        const k = lista.findIndex((o) => o.id === id);
        if (k >= 0) { puestoId = pid; c = lista[k]; break; }
    }
    if (!c) return { ok: false, motivo: 'ya_no_esta' };
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    if (c.deJugador && c.cliente === ship.token) return { ok: false, motivo: 'es_tuyo' };
    // En escuadron: los miembros que estan en el puesto, con lo que carga cada uno.
    const esc = opciones.escuadron || null;
    if (c.convoy && !esc) return { ok: false, motivo: 'solo_escuadron' };
    if (esc && c.deJugador) return { ok: false, motivo: 'encargo_solo' };
    if (esc && (!Array.isArray(esc.miembros) || !esc.miembros.some((m) => m.token === ship.token))) {
        return { ok: false, motivo: 'sin_escuadron' };
    }
    if (c.convoy && esc.miembros.length < (c.minPilotos || Ajustes.valor('convoy_min_pilotos'))) return { ok: false, motivo: 'faltan_pilotos' };
    if ((ship.deuda || 0) > 0) return { ok: false, motivo: 'tienes_deuda' };
    if (activosDe(ship.token).length >= Ajustes.valor('contratos_max_activos')) return { ok: false, motivo: 'demasiados_contratos' };
    if (Reputacion.conEmpresa(ship, c.empresaId) < c.repMin) return { ok: false, motivo: 'reputacion' };
    const cap = opciones.capacidad || { pesoMax: 0, volumen: 0 };
    const pesoMax = esc ? esc.miembros.reduce((t, m) => t + (m.pesoMax || 0), 0) : cap.pesoMax;
    if (c.kg > pesoMax) return { ok: false, motivo: esc ? 'escuadron_pequeno' : 'nave_pequena' };
    if ((ship.credits || 0) < c.fianza) return { ok: false, motivo: 'sin_fianza' };
    // Refrigerada: camara (compartimento del carguero o modulo). Peligrosa:
    // licencia y contencion.
    const req = c.requisitos || {};
    if (req.compartimento === 'refrigerado' && !opciones.frio) return { ok: false, motivo: 'sin_frio' };
    if (req.compartimento === 'contencion' && !opciones.contencion) return { ok: false, motivo: 'sin_contencion' };
    if (req.licencia && !(Array.isArray(ship.licencias) && ship.licencias.includes(req.licencia))) {
        return { ok: false, motivo: 'sin_licencia' };
    }
    if (c.deJugador) return _aceptaEncargo(e, puestoId, c, ship, ahora);
    // Sitio en el muelle
    const huecos = [];
    const ocupadas = new Map();
    for (const q of Cajas.enMuelle(puestoId)) {
        const k = q.ubicacion.ranura;
        ocupadas.set(k, (ocupadas.get(k) || 0) + 1);
    }
    for (let nivel = 0; nivel < 2 && huecos.length < c.nCajas; nivel++) {
        for (let r = 1; r <= opciones.nRanuras && huecos.length < c.nCajas; r++) {
            if ((ocupadas.get(r) || 0) === nivel) { huecos.push({ ranura: r, nivel }); ocupadas.set(r, nivel + 1); }
        }
    }
    if (huecos.length < c.nCajas) return { ok: false, motivo: 'muelle_lleno' };

    ship.credits = (ship.credits || 0) - c.fianza;
    e.ofertas[puestoId] = e.ofertas[puestoId].filter((o) => o.id !== id);
    c.estado = 'aceptado';
    c.token = ship.token;
    c.piloto = ship.name || '';
    c.aceptado = ahora;
    c.usadoS = 0;
    c.cajaIds = [];
    c.entregadas = 0;
    c.perdidas = 0;
    // Cada caja, a nombre del miembro que la va a llevar (el pegamento la
    // estiba en su bodega si cabe; si no, le espera en el muelle).
    const asignadas = esc ? asignaCajas(c.nCajas, (Cajas.TALLAS[c.talla].kg[0] + Cajas.TALLAS[c.talla].kg[1]) / 2, esc.miembros)
        : null;
    if (esc) {
        c.escuadron = {
            grupoId: esc.grupoId || '',
            miembros: esc.miembros.map((m) => ({ token: m.token, nombre: m.nombre || '' })),
            reparto: REPARTOS.includes(esc.reparto) ? esc.reparto : 'iguales',
            porMiembro: {},
        };
    }
    for (const [k, h] of huecos.entries()) {
        const caja = Cajas.crea({
            producto: c.producto, talla: c.talla, token: asignadas ? asignadas[k] : ship.token, contratoId: c.id,
            empresaId: c.empresaId, origen: c.origen, destino: c.destino,
        }, { tipo: 'muelle', puestoId, ranura: h.ranura, nivel: h.nivel }, ahora);
        c.cajaIds.push(caja.id);
    }
    // El peso real de las cajas creadas (el de la oferta era una estimacion)
    c.kg = c.cajaIds.reduce((s, cid) => s + (Cajas.get(cid) || { kg: 0 }).kg, 0);
    c.valor = c.cajaIds.reduce((s, cid) => s + (Cajas.get(cid) || { valor: 0 }).valor, 0);
    e.activos[c.id] = c;
    guarda();
    return { ok: true, contrato: c };
}

/** Suma tiempo de conexion a los contratos activos de un piloto. */
function sumaTiempo(token, segundos) {
    let alguno = false;
    for (const c of activosDe(token)) {
        c.usadoS += segundos;
        alguno = true;
    }
    return alguno;
}

/** Una caja dejada en la bahia `bahia` del puesto `puestoId`: ¿cuenta? */
function puedeEntregar(caja, puestoId, bahia) {
    const c = activo(caja.contratoId);
    if (!c) return { ok: false, motivo: 'sin_contrato' };
    if (c.destino !== puestoId) return { ok: false, motivo: 'no_es_aqui' };
    if (c.bahia !== bahia) return { ok: false, motivo: 'bahia_equivocada', bahia: c.bahia };
    return { ok: true, contrato: c };
}

/** Anota una entrega (la caja ya se movio a 'entregada'). Devuelve el contrato y si esta completo. */
function anotaEntrega(caja, puestoDestino, quien) {
    const c = activo(caja.contratoId);
    if (!c) return null;
    c.entregadas += 1;
    if (c.escuadron && quien) c.escuadron.porMiembro[quien] = (c.escuadron.porMiembro[quien] || 0) + 1;
    if (puestoDestino) {
        const s = _stock(puestoDestino);
        if (Number.isFinite(s[caja.producto])) s[caja.producto] = Math.min(100, s[caja.producto] + Ajustes.valor('stock_por_caja'));
    }
    guarda();
    return { contrato: c, completo: c.entregadas + c.perdidas >= c.nCajas };
}

/** Anota cajas perdidas de un contrato (destruida la nave, abandonada...). */
function anotaPerdida(caja) {
    const c = activo(caja.contratoId);
    if (!c) return null;
    c.perdidas += 1;
    guarda();
    return { contrato: c, completo: c.entregadas + c.perdidas >= c.nCajas };
}

/**
 * El RECIBO: pago base, bonos, descuentos. Aplica creditos, fianza, deuda y
 * reputacion a la nave; cierra el contrato. `motivo`: 'entregado' o 'fallido'.
 */
function liquida(id, ship, motivo = 'entregado', ahora = Date.now()) {
    const e = _e();
    const c = e.activos[id];
    if (!c) return null;
    if (c.deJugador) return _liquidaEncargo(e, c, ship, motivo, ahora);
    // En escuadron no se toca ninguna nave: se devuelve el reparto y el
    // pegamento lo abona a cada uno (este o no conectado).
    const cuenta = c.escuadron ? { credits: 0, deuda: 0 } : ship;
    const cajas = c.cajaIds.map((cid) => Cajas.get(cid)).filter(Boolean);
    const entregadas = cajas.filter((k) => k.ubicacion.tipo === 'entregada');
    const perdidas = cajas.filter((k) => k.ubicacion.tipo !== 'entregada');
    const n = c.nCajas;
    const base = c.pagoBase;
    const lineas = [];
    let total = 0;
    const linea = (concepto, importe) => {
        importe = Math.round(importe);
        if (importe !== 0 || concepto === 'Pago base') lineas.push({ concepto, importe });
        total += importe;
    };
    let rep = 0;
    if (motivo === 'entregado' && entregadas.length > 0) {
        const parte = base * entregadas.length / n;
        linea('Pago base', parte);
        const aTiempo = c.usadoS <= c.plazoS;
        if (c.usadoS <= c.plazoS * 0.5) linea('Entrega rápida (antes de la mitad del plazo)', base * 0.08);
        if (entregadas.every((k) => k.estado >= 95)) linea('Mercancía intacta', base * 0.05);
        if (entregadas.every((k) => k.siempreAmarrada)) linea('Carga bien asegurada todo el viaje', base * 0.03);
        for (const k of entregadas) {
            if (k.estado < 100) {
                const d = (base / n) * (1 - k.estado / 100) * 1.5;
                if (d >= 1) linea(`Caja ${k.id} dañada (${Math.round(k.estado)} %)`, -d);
            }
        }
        if (!aTiempo) {
            const f = Math.min(0.5, (c.usadoS - c.plazoS) / c.plazoS);
            linea(`Fuera de plazo (${Math.round((c.usadoS - c.plazoS) / 60)} min)`, -base * f);
            rep -= 3;
        } else {
            rep += 2 + Math.min(3, base / 3000);
        }
        const media = entregadas.reduce((s, k) => s + k.estado, 0) / entregadas.length;
        rep -= (1 - media / 100) * 6;
    } else {
        rep -= 10;
    }
    for (const k of perdidas) {
        linea(`Caja ${k.id} no entregada`, -(base / n));
    }
    if (motivo !== 'entregado') rep -= 0;
    // Fianza y carga valiosa perdida
    let deudaNueva = 0;
    const valorPerdido = perdidas.filter((k) => k.categoria === 'valiosa').reduce((s, k) => s + k.valor, 0);
    if (c.fianza > 0) {
        if (valorPerdido > 0) {
            const cubre = Math.min(c.fianza, valorPerdido);
            lineas.push({ concepto: 'Fianza retenida por carga valiosa perdida', importe: 0, fianza: -cubre });
            deudaNueva = valorPerdido - cubre;
            if (c.fianza - cubre > 0) lineas.push({ concepto: 'Resto de la fianza devuelto', importe: 0, fianza: c.fianza - cubre });
            cuenta.credits = (cuenta.credits || 0) + (c.fianza - cubre);
        } else {
            lineas.push({ concepto: 'Fianza devuelta', importe: 0, fianza: c.fianza });
            cuenta.credits = (cuenta.credits || 0) + c.fianza;
        }
    }
    total = Math.max(0, total);
    if (deudaNueva > 0) {
        cuenta.deuda = (cuenta.deuda || 0) + deudaNueva;
        lineas.push({ concepto: 'Deuda con ' + c.empresa + ' por la carga valiosa', importe: 0, deuda: deudaNueva });
    }
    if (c.escuadron) return _liquidaEscuadron(e, c, { lineas, total, rep, motivo, entregadas, perdidas, cuenta }, ahora);
    ship.credits = (ship.credits || 0) + total;
    Reputacion.aplica(ship, c.empresaId, rep);
    const recibo = {
        contrato: c.id, empresa: c.empresa, producto: c.nombreProducto, origen: c.origenNombre, destino: c.destinoNombre,
        motivo, entregadas: entregadas.length, n, lineas, total, deudaNueva,
        reputacion: Math.round(rep * 10) / 10, t: ahora, usadoS: Math.round(c.usadoS), plazoS: c.plazoS,
    };
    c.estado = motivo;
    delete e.activos[id];
    const lista = e.recibos[c.token] || (e.recibos[c.token] = []);
    lista.unshift(recibo);
    if (lista.length > RECIBOS_MAX) lista.length = RECIBOS_MAX;
    guarda();
    return { recibo, contrato: c, perdidas };
}

/** Abandonar: se pierde la fianza, -8 de reputacion; la empresa recoge las cajas. */
function abandona(id, ship, ahora = Date.now()) {
    const c = activo(id);
    if (!c || c.token !== ship.token) return { ok: false, motivo: 'no_es_tuyo' };
    if (c.deJugador) {
        // Las cajas vuelven al muelle de origen (lo hace el pegamento, que
        // sabe de puestos) y el cliente recupera la garantia entera.
        const r = _liquidaEncargo(_e(), c, ship, 'abandonado', ahora);
        Reputacion.aplica(ship, '', -8);
        r.recibo.reputacion = -8;
        return Object.assign({ ok: true, recogidas: [] }, r);
    }
    const recogidas = [];
    for (const cid of c.cajaIds) {
        const k = Cajas.get(cid);
        if (!k || k.ubicacion.tipo === 'entregada' || k.ubicacion.tipo === 'perdida') continue;
        Cajas.mueve(cid, ['muelle', 'suelo', 'bodega', 'mano'], { tipo: 'perdida', motivo: 'recuperada', t: ahora },
            'recogida por la empresa', c.empresa);
        recogidas.push(cid);
    }
    Reputacion.aplica(ship, c.empresaId, -8);
    const e = _e();
    c.estado = 'abandonado';
    delete e.activos[id];
    const recibo = {
        contrato: c.id, empresa: c.empresa, producto: c.nombreProducto, origen: c.origenNombre, destino: c.destinoNombre,
        motivo: 'abandonado', entregadas: c.entregadas, n: c.nCajas,
        lineas: c.fianza > 0 ? [{ concepto: 'Fianza perdida', importe: 0, fianza: -c.fianza }] : [],
        total: 0, deudaNueva: 0, reputacion: -8, t: ahora, usadoS: Math.round(c.usadoS), plazoS: c.plazoS,
    };
    const lista = e.recibos[c.token] || (e.recibos[c.token] = []);
    lista.unshift(recibo);
    if (lista.length > RECIBOS_MAX) lista.length = RECIBOS_MAX;
    guarda();
    return { ok: true, recibo, recogidas };
}

/** Contratos cuyo tiempo usado pasa del doble del plazo: fallidos. */
function vencidos() {
    return Object.values(_e().activos).filter((c) => c.usadoS > c.plazoS * 2);
}

/** Lo que ve el cliente de una oferta o de un contrato activo. */
function paraCliente(c) {
    const o = Object.assign({}, c);
    delete o.token;
    delete o.cliente;
    if (c.escuadron) {
        // Sin tokens: los nombres y cuantas cajas ha entregado cada uno.
        o.escuadron = {
            reparto: c.escuadron.reparto,
            miembros: c.escuadron.miembros.map((m) => ({ nombre: m.nombre, cajas: c.escuadron.porMiembro[m.token] || 0 })),
        };
        o.responsable = c.piloto || '';
    }
    return o;
}

// ------------------------------------------------------------ escuadrones
//
// Un contrato aceptado PARA EL ESCUADRON: lo acepta uno (el responsable: su
// fianza, su deuda si se pierde carga valiosa, su reputacion si lo abandona),
// pero las cajas se reparten entre los miembros que estan en el puesto -a
// nombre de cada uno, en su bodega si cabe- y la paga y la reputacion se
// reparten al liquidar: a partes iguales o por cajas entregadas, como diga el
// lider. Un convoy solo se acepta asi.

/**
 * A quien le toca cada una de las `n` cajas: a quien le quede mas sitio en
 * kg, una a una (con `kg` por caja). Asi la Freelancer ampliada carga mas
 * que la de serie y nadie se queda con todo. Devuelve una lista de tokens.
 */
function asignaCajas(n, kg, miembros) {
    const libre = miembros.map((m) => ({ token: m.token, libre: m.pesoMax || 0 }));
    const out = [];
    for (let k = 0; k < n; k++) {
        let mejor = libre[0];
        for (const m of libre) if (m.libre > mejor.libre) mejor = m;
        out.push(mejor.token);
        mejor.libre -= kg;
    }
    return out;
}

/**
 * Como se reparte la paga `total` y la reputacion `rep` de un contrato de
 * escuadron. 'iguales': a partes iguales, cada uno con la reputacion entera.
 * 'cajas': segun las cajas que entrego cada uno (la reputacion que se gana,
 * tambien, hasta el doble; la que se pierde, la pierden todos). Lo que sobra
 * al redondear, al que mas entrego (o al primero). [{token, nombre, cajas, creditos, rep}]
 */
function repartoPaga(total, rep, miembros, porMiembro, reparto) {
    const n = miembros.length;
    const entregas = miembros.map((m) => (porMiembro && porMiembro[m.token]) || 0);
    const suma = entregas.reduce((a, b) => a + b, 0);
    const porCajas = reparto === 'cajas' && suma > 0;
    const out = miembros.map((m, k) => {
        const f = porCajas ? entregas[k] / suma : 1 / n;
        let r = rep;
        if (porCajas && rep > 0) r = Math.min(rep * 2, rep * n * f);
        return { token: m.token, nombre: m.nombre, cajas: entregas[k], creditos: Math.floor(total * f), rep: Math.round(r * 10) / 10 };
    });
    const resto = total - out.reduce((a, p) => a + p.creditos, 0);
    if (out.length) {
        let k = 0;
        if (porCajas) for (let i = 1; i < out.length; i++) if (out[i].cajas > out[k].cajas) k = i;
        out[k].creditos += resto;
    }
    return out;
}

/** Los contratos de escuadron en los que `token` va de miembro (sin ser el responsable). */
function deEscuadronDe(token) {
    return Object.values(_e().activos).filter((c) => c.escuadron && c.token !== token
        && c.escuadron.miembros.some((m) => m.token === token));
}

/** ¿Puede `token` cargar esta caja? (la suya, o la de un contrato de su escuadron) */
function puedeCargar(caja, token) {
    if (!caja || !token) return false;
    if (caja.token === token) return true;
    const c = caja.contratoId ? activo(caja.contratoId) : null;
    return !!(c && c.escuadron && c.escuadron.miembros.some((m) => m.token === token));
}

/** El lider del escuadron (o el responsable) cambia como se reparte la paga. */
function cambiaReparto(id, token, reparto, esLider) {
    const c = activo(id);
    if (!c || !c.escuadron) return { ok: false, motivo: 'ya_no_esta' };
    if (!c.escuadron.miembros.some((m) => m.token === token)) return { ok: false, motivo: 'no_es_tuyo' };
    if (!REPARTOS.includes(reparto)) return { ok: false, motivo: 'reparto_invalido' };
    if (!esLider && c.token !== token) return { ok: false, motivo: 'no_lider' };
    c.escuadron.reparto = reparto;
    guarda();
    return { ok: true, contrato: c };
}

function _liquidaEscuadron(e, c, k, ahora) {
    const esc = c.escuadron;
    const partes = repartoPaga(k.total, k.rep, esc.miembros, esc.porMiembro, esc.reparto);
    const base = {
        contrato: c.id, empresa: c.empresa, producto: c.nombreProducto, origen: c.origenNombre, destino: c.destinoNombre,
        motivo: k.motivo, entregadas: k.entregadas.length, n: c.nCajas, lineas: k.lineas, total: k.total,
        deudaNueva: k.cuenta.deuda || 0, reputacion: Math.round(k.rep * 10) / 10, t: ahora, usadoS: Math.round(c.usadoS),
        plazoS: c.plazoS, convoy: !!c.convoy,
        escuadron: { reparto: esc.reparto, partes: partes.map((p) => ({ nombre: p.nombre, cajas: p.cajas, creditos: p.creditos })) },
    };
    for (const p of partes) {
        const lista = e.recibos[p.token] || (e.recibos[p.token] = []);
        lista.unshift(Object.assign({}, base, { tuParte: p.creditos, reputacion: p.rep }));
        if (lista.length > RECIBOS_MAX) lista.length = RECIBOS_MAX;
    }
    c.estado = k.motivo;
    delete e.activos[c.id];
    guarda();
    return {
        recibo: base, contrato: c, perdidas: k.perdidas, reparto: partes,
        responsable: { token: c.token, creditos: k.cuenta.credits || 0, deuda: k.cuenta.deuda || 0 },
    };
}

function _reinicia() {
    estado = _vacio();
}

/** Suministro de una caja de `producto` a un puesto (pilotos de empresa). */
function anotaSuministro(puesto, producto) {
    const s = _stock(puesto);
    if (Number.isFinite(s[producto])) s[producto] = Math.min(100, s[producto] + Ajustes.valor('stock_por_caja'));
}

/** Una caja de rescate (su contrato fallo y alguien la recupero) en su destino. */
function recompensaRescate(caja) {
    return caja.rescate ? Math.round(caja.valor * 0.3) : 0;
}

// ------------------------------------------------------------ encargos de pilotos
//
// Un piloto publica en el tablon del puesto un contrato con SUS cajas: "llevad
// mis 6 cajas a Lirna, pago 4.000". El pago sale de su cuenta al publicar y
// queda en GARANTIA dentro del contrato (`garantia`): no lo tiene nadie. Si un
// transportista entrega, cobra la parte de cada caja entregada; lo que no se
// gana -cajas que no llegan, plazo vencido, abandono- vuelve al cliente, igual
// que si el encargo caduca sin que nadie lo acepte o el cliente lo retira.
// Las cajas esperan en el muelle del origen a nombre del cliente; al aceptar
// pasan a nombre del transportista y, al entregarlas, vuelven a ser del
// cliente, en el muelle del destino. No hay empresa: solo cuenta la
// reputacion general.

const ENCARGO_PAGO_MIN = 100;
const ENCARGO_PAGO_MAX = 1000000;
const ENCARGO_CAJAS_MAX = 12;
const ENCARGOS_MAX = 3;                 // publicados (sin aceptar) por piloto
const ENCARGO_VIDA_MS = 2 * 3600 * 1000;
const ORDEN_CATEGORIA = ['peligrosa', 'refrigerada', 'valiosa', 'fragil', 'normal', 'mineral'];

function _buscaOferta(id) {
    for (const [pid, lista] of Object.entries(_e().ofertas)) {
        const c = lista.find((o) => o.id === id);
        if (c) return { puestoId: pid, c };
    }
    return null;
}

/** ¿Es `id` un encargo de piloto publicado y sin aceptar? */
function encargoPublicado(id) {
    const r = id ? _buscaOferta(id) : null;
    return !!(r && r.c.deJugador);
}

/** Los encargos de `token`: los publicados (sin aceptar) y los que van de camino. */
function encargosDe(token) {
    const e = _e();
    const out = [];
    for (const lista of Object.values(e.ofertas)) for (const c of lista) if (c.deJugador && c.cliente === token) out.push(c);
    for (const c of Object.values(e.activos)) if (c.deJugador && c.cliente === token) out.push(c);
    return out;
}

/**
 * Publicar un encargo. `datos`: origen y destino ({puesto, planeta} del
 * mundo), cajas (objetos de cajas.js; el pegamento ya comprobo que son del
 * piloto y que estan en su bodega), pago, plazoS (opcional) y huecos (una
 * ranura del muelle de origen por caja). Cobra la garantia y pone la oferta
 * en el tablon, pero NO mueve las cajas: lo hace el pegamento y, si alguna no
 * se pudiera mover, llama a deshazPublicacion.
 */
function publica(ship, datos, mundo, ahora = Date.now()) {
    const e = _e();
    if (!ship.token) return { ok: false, motivo: 'sin_sesion' };
    const pago = Math.floor(Number(datos.pago));
    if (!Number.isFinite(pago) || pago < Ajustes.valor('encargo_pago_min') || pago > ENCARGO_PAGO_MAX) return { ok: false, motivo: 'pago_invalido' };
    if ((ship.credits || 0) < pago) return { ok: false, motivo: 'sin_creditos' };
    const cajas = datos.cajas || [];
    if (!cajas.length) return { ok: false, motivo: 'sin_cajas' };
    if (cajas.length > Ajustes.valor('encargo_cajas_max')) return { ok: false, motivo: 'demasiadas_cajas' };
    if (new Set(cajas.map((k) => k.id)).size !== cajas.length) return { ok: false, motivo: 'cajas_repetidas' };
    const { origen, destino } = datos;
    if (!origen || !destino || origen.puesto.id === destino.puesto.id) return { ok: false, motivo: 'ruta_invalida' };
    const publicados = Object.values(e.ofertas).reduce((n, l) => n + l.filter((c) => c.deJugador && c.cliente === ship.token).length, 0);
    if (publicados >= Ajustes.valor('encargos_max')) return { ok: false, motivo: 'demasiados_encargos' };
    if (!datos.huecos || datos.huecos.length < cajas.length) return { ok: false, motivo: 'muelle_lleno' };
    const r = ruta(mundo, origen, destino);
    const categoria = ORDEN_CATEGORIA.find((cat) => cajas.some((k) => k.categoria === cat)) || 'normal';
    const talla = ['L', 'M', 'S'].find((t) => cajas.some((k) => k.talla === t)) || 'S';
    const productos = [...new Set(cajas.map((k) => k.nombre))];
    const plazoPedido = Math.floor(Number(datos.plazoS));
    const plazoS = Number.isFinite(plazoPedido) && plazoPedido >= 600
        ? Math.min(plazoPedido, 48 * 3600) : Math.round((r.estimadoS * 2.2 + 600) / 60) * 60;
    e.seq += 1;
    const modeloDestino = Puestos.modelo(destino.puesto);
    const c = {
        id: '#E' + e.seq,
        deJugador: true, cliente: ship.token, clienteNombre: ship.name || '',
        empresaId: '', empresa: 'Encargo de ' + (ship.name || 'un piloto'),
        producto: cajas[0].producto, nombreProducto: productos.length === 1 ? productos[0] : productos.length + ' mercancías',
        categoria,
        origen: origen.puesto.id, origenNombre: origen.puesto.nombre, origenPlaneta: origen.planeta.id,
        origenSistema: origen.planeta.systemId,
        destino: destino.puesto.id, destinoNombre: destino.puesto.nombre, destinoPlaneta: destino.planeta.id,
        destinoSistema: destino.planeta.systemId,
        bahia: 1 + ((e.seq * 7) % Math.max(1, modeloDestino ? modeloDestino.bahias.length : 1)),
        alcance: r.alcance, km: Math.round(r.km * 10) / 10,
        nCajas: cajas.length, talla, kg: cajas.reduce((t, k) => t + (k.kg || 0), 0),
        valor: cajas.reduce((t, k) => t + (k.valor || 0), 0),
        pagoBase: pago, garantia: pago, plazoS,
        fianza: 0, repMin: 0, urgente: false, menor: false,
        requisitos: {
            compartimento: cajas.some((k) => k.categoria === 'refrigerada') ? 'refrigerado'
                : (cajas.some((k) => k.categoria === 'peligrosa') ? 'contencion' : null),
            licencia: cajas.some((k) => k.categoria === 'peligrosa') ? 'peligrosas' : null,
            transpaleta: talla === 'L',
        },
        cajaIds: cajas.map((k) => k.id),
        creado: ahora, caduca: ahora + (Ajustes.valor('encargo_vida_h') * 3600000),
        estado: 'ofertado',
    };
    ship.credits = (ship.credits || 0) - pago;
    (e.ofertas[origen.puesto.id] = e.ofertas[origen.puesto.id] || []).push(c);
    guarda();
    return { ok: true, contrato: c };
}

/**
 * SOLO BANCOS (y admin): pone en el tablon de `puestoId` una oferta nueva,
 * corriente o de convoy, con `nCajas` si se da. Devuelve la oferta o null.
 */
function ofertaDePrueba(mundo, puestoId, opciones = {}, ahora = Date.now()) {
    const e = _e();
    const origen = mundo.puestos.find((x) => x.puesto.id === puestoId);
    if (!origen) return null;
    const rnd = _rng(_hash(puestoId + ':prueba:' + ahora));
    for (let k = 0; k < 40; k++) {
        const c = _nuevaOferta(mundo, origen, rnd, ahora, false, !!opciones.convoy);
        if (!c || (!opciones.convoy && (c.categoria !== 'normal' || c.talla === 'L'))) continue;
        if (Number.isInteger(opciones.nCajas) && opciones.nCajas > 0) {
            const kgMedio = (Cajas.TALLAS[c.talla].kg[0] + Cajas.TALLAS[c.talla].kg[1]) / 2;
            c.nCajas = opciones.nCajas;
            c.kg = Math.round(c.nCajas * kgMedio);
        }
        c.repMin = 0;
        c.fianza = 0;
        (e.ofertas[puestoId] = e.ofertas[puestoId] || []).push(c);
        guarda();
        return c;
    }
    return null;
}

/** Deshace una publicacion a medias: fuera del tablon y la garantia de vuelta. */
function deshazPublicacion(id, ship) {
    const r = _buscaOferta(id);
    if (!r) return;
    _e().ofertas[r.puestoId] = _e().ofertas[r.puestoId].filter((o) => o.id !== id);
    ship.credits = (ship.credits || 0) + r.c.garantia;
    guarda();
}

/** El cliente retira su encargo sin aceptar: recupera la garantia. Las cajas siguen en el muelle, suyas. */
function retira(id, ship) {
    const r = _buscaOferta(id);
    if (!r || !r.c.deJugador) return { ok: false, motivo: 'ya_no_esta' };
    if (r.c.cliente !== ship.token) return { ok: false, motivo: 'no_es_tuyo' };
    _e().ofertas[r.puestoId] = _e().ofertas[r.puestoId].filter((o) => o.id !== id);
    ship.credits = (ship.credits || 0) + r.c.garantia;
    r.c.estado = 'retirado';
    guarda();
    return { ok: true, contrato: r.c };
}

/**
 * Los encargos sin aceptar cuyo tiempo en el tablon paso: se quitan y se
 * devuelven. El pegamento abona la garantia al cliente (conectado o no),
 * suelta las cajas del contrato y le avisa.
 */
function caducaEncargos(ahora = Date.now()) {
    const e = _e();
    const out = [];
    for (const [pid, lista] of Object.entries(e.ofertas)) {
        const vencidos = lista.filter((c) => c.deJugador && c.caduca <= ahora);
        if (!vencidos.length) continue;
        e.ofertas[pid] = lista.filter((c) => !vencidos.includes(c));
        for (const c of vencidos) { c.estado = 'caducado'; out.push(c); }
    }
    if (out.length) guarda();
    return out;
}

function _aceptaEncargo(e, puestoId, c, ship, ahora) {
    // Las cajas tienen que seguir en el muelle de origen.
    const cajas = c.cajaIds.map((cid) => Cajas.get(cid));
    if (cajas.some((k) => !k || k.ubicacion.tipo !== 'muelle' || k.ubicacion.puestoId !== puestoId)) {
        return { ok: false, motivo: 'ya_no_esta' };
    }
    e.ofertas[puestoId] = e.ofertas[puestoId].filter((o) => o.id !== c.id);
    c.estado = 'aceptado';
    c.token = ship.token;
    c.piloto = ship.name || '';
    c.aceptado = ahora;
    c.usadoS = 0;
    c.entregadas = 0;
    c.perdidas = 0;
    for (const k of cajas) Cajas.actualiza(k.id, { token: ship.token }, 'aceptada por ' + (ship.name || 'un transportista'), puestoId, ahora);
    e.activos[c.id] = c;
    guarda();
    return { ok: true, contrato: c };
}

/**
 * Cierra un encargo de piloto: el transportista cobra la parte de cada caja
 * entregada (solo si `motivo` es 'entregado'); el resto de la garantia vuelve
 * al cliente: `devolucion` dice cuanto y a quien, y el pegamento lo abona.
 * `perdidas`: las cajas que no llegaron (las que aun llevan el contrato).
 */
function _liquidaEncargo(e, c, ship, motivo, ahora) {
    const cajas = c.cajaIds.map((cid) => Cajas.get(cid)).filter(Boolean);
    const perdidas = cajas.filter((k) => k.contratoId === c.id);
    const n = c.nCajas;
    const entregadas = Math.min(n, c.entregadas || 0);
    const pago = motivo === 'entregado' ? Math.round(c.garantia * entregadas / n) : 0;
    const lineas = [{ concepto: 'Pago del encargo (' + entregadas + '/' + n + ' cajas)', importe: pago }];
    let rep = 0;
    if (motivo === 'entregado') {
        rep = c.usadoS <= c.plazoS ? 1 + Math.min(2, c.garantia / 4000) : -2;
        if (c.usadoS > c.plazoS) lineas.push({ concepto: 'Fuera de plazo', importe: 0 });
    } else if (motivo === 'fallido') {
        rep = -5;
    }
    ship.credits = (ship.credits || 0) + pago;
    if (rep) Reputacion.aplica(ship, '', rep);
    const recibo = {
        contrato: c.id, empresa: c.empresa, producto: c.nombreProducto, origen: c.origenNombre, destino: c.destinoNombre,
        motivo, entregadas, n, lineas, total: pago, deudaNueva: 0,
        reputacion: Math.round(rep * 10) / 10, t: ahora, usadoS: Math.round(c.usadoS || 0), plazoS: c.plazoS, encargo: true,
    };
    c.estado = motivo;
    delete e.activos[c.id];
    const lista = e.recibos[c.token] || (e.recibos[c.token] = []);
    lista.unshift(recibo);
    if (lista.length > RECIBOS_MAX) lista.length = RECIBOS_MAX;
    guarda();
    return { recibo, contrato: c, perdidas, devolucion: { token: c.cliente, creditos: c.garantia - pago, pagado: pago } };
}

module.exports = {
    CERCA_KM, CERCA_EXP,
    // Para el mando de eventos (ajustes_tablas.js).
    TARIFA,
    ofertaDePrueba, CONVOY_MIN_PILOTOS, CONVOY_CAJAS, REPARTOS, asignaCajas, repartoPaga, deEscuadronDe, puedeCargar, cambiaReparto,
    ENCARGO_PAGO_MIN, ENCARGO_PAGO_MAX, ENCARGO_CAJAS_MAX, ENCARGOS_MAX, ENCARGO_VIDA_MS,
    encargoPublicado, encargosDe, publica, deshazPublicacion, retira, caducaEncargos,
    URGENTE, KG_MENOR, esMenor, consume, temporal, existencias, recompensaRescate, anotaSuministro,
    OFERTAS_POR_PUESTO, MAX_ACTIVOS,
    carga, guarda, ruta, repone, ofertas, activosDe, activo, recibosDe, acepta, sumaTiempo,
    puedeEntregar, anotaEntrega, anotaPerdida, liquida, abandona, vencidos, paraCliente, _reinicia,
};
