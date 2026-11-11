/**
 * ============================================================
 *  APP DE ADMINISTRACION DE EVENTOS
 *
 *      node admin/app.js        ->  http://127.0.0.1:8090
 *
 *  Una app APARTE del juego. No abre ningun socket con el servidor ni
 *  toca su memoria: lee dos archivos que el servidor publica -el catalogo
 *  del mundo y la cola de eventos- y deja cartas en su buzon. Se puede
 *  arrancar y parar sin que el juego se entere, y si el juego esta
 *  apagado las cartas esperan a que arranque.
 *
 *  Solo escucha en 127.0.0.1 y exige una cabecera propia en cada peticion
 *  que cambia algo. La cabecera no es una contraseña: es lo que impide que
 *  una pagina web cualquiera abierta en el mismo ordenador le mande un
 *  POST a esta app -el navegador no deja poner cabeceras propias en una
 *  peticion a otro origen sin permiso, y aqui no se da-.
 * ============================================================
 */

const http = require('http');
const fs = require('fs');
const path = require('path');
const Buzon = require('../server/buzon.js');
const Eventos = require('../server/eventos.js');
const Plan = require('./plan.js');
const IA = require('./ia.js');
const RadioAdmin = require('./radio.js');
const IANaveAdmin = require('./ianave.js');
const AjustesAdmin = require('./ajustes.js');

const PUERTO = Number(process.env.ADMIN_PUERTO || 8090);
const PUBLICO = path.join(__dirname, 'public');
const MAX_CUERPO = 256 * 1024;
const DATA = require('../server/rutas.js').DATA;
const COLA = path.join(DATA, 'eventos.json');
// Los admins del editor de mapa (server/admins.js): el servidor del juego relee este archivo solo
// cuando cambia, asi que escribirlo aqui vale en el acto, sin cartas ni reinicios.
const ADMINS = path.join(DATA, 'admins.json');
const JUGADORES = path.join(DATA, 'players.json');
const MAX_ADMINS = 50;
// Si una carta lleva mas que esto sin contestar, el servidor del juego
// probablemente esta apagado. Mira el buzon cada cinco segundos.
const CARTA_OLVIDADA_MS = 20 * 1000;

const TIPOS_ESTATICOS = {
    '.html': 'text/html; charset=utf-8',
    '.js': 'text/javascript; charset=utf-8',
    '.css': 'text/css; charset=utf-8',
    '.svg': 'image/svg+xml',
    '.png': 'image/png',
};


function leeCola() {
    try {
        const bruto = JSON.parse(fs.readFileSync(COLA, 'utf8'));
        return Array.isArray(bruto.eventos) ? bruto.eventos : [];
    } catch (e) {
        return [];
    }
}


async function estado(ahora) {
    const catalogo = Buzon.leeCatalogo();
    const eventos = leeCola();
    const pendientes = Buzon.lee().map((c) => {
        const t = Number(String(c.nombre).split('_')[0]);
        return { nombre: c.nombre, desde: isFinite(t) ? t : ahora, error: c.error || '' };
    });
    return {
        ahora: ahora,
        catalogo: catalogo,
        // `disponible()` de verdad comprueba: para Claude, si hay
        // credenciales; para el servidor local, si contesta al pedirle
        // salud. Es async porque lo segundo solo se sabe preguntando.
        credenciales: await IA.disponible(),
        modelo: IA.MODELO,
        backend: IA.idBackend(),
        backendEtiqueta: IA.etiquetaBackend(),
        cola: Plan.resumenCola(eventos, ahora),
        respuestas: Buzon.respuestas(40),
        pendientes: pendientes,
        servidorDormido: pendientes.some((p) => ahora - p.desde > CARTA_OLVIDADA_MS),
        limites: catalogo ? catalogo.limites : null,
    };
}


// ------------------------------------------------------------
//  Admins del editor de mapa
// ------------------------------------------------------------

function leeAdmins() {
    try {
        const d = JSON.parse(fs.readFileSync(ADMINS, 'utf8'));
        return Array.isArray(d.pilotos) ? d.pilotos.map(String) : [];
    } catch (e) {
        return [];
    }
}


// Los nombres de los pilotos que existen (solo los nombres: nada mas de su ficha sale de aqui).
function pilotosConocidos() {
    try {
        const p = JSON.parse(fs.readFileSync(JUGADORES, 'utf8'));
        const fichas = Object.values(p.jugadores || {});
        return [...new Set(fichas.map((f) => f && f.name).filter((n) => typeof n === 'string' && n))]
            .sort((a, b) => a.localeCompare(b));
    } catch (e) {
        return [];
    }
}


// La lista que llega del navegador, limpia: nombres de 1 a 40 caracteres, sin repetir (sin mirar
// mayusculas, como el servidor), como mucho MAX_ADMINS. null si no es una lista.
function limpiaAdmins(lista) {
    if (!Array.isArray(lista)) return null;
    const vistos = new Set();
    const r = [];
    for (const x of lista) {
        const n = String(x == null ? '' : x).trim();
        if (!n || n.length > 40 || vistos.has(n.toLowerCase())) continue;
        vistos.add(n.toLowerCase());
        r.push(n);
        if (r.length >= MAX_ADMINS) break;
    }
    return r;
}


function escribeAdmins(lista) {
    fs.mkdirSync(path.dirname(ADMINS), { recursive: true });
    fs.writeFileSync(ADMINS + '.tmp', JSON.stringify({ pilotos: lista }, null, 2) + '\n');
    fs.renameSync(ADMINS + '.tmp', ADMINS);
}


function respuestaAdmins() {
    const conocidos = pilotosConocidos();
    const bajos = new Set(conocidos.map((n) => n.toLowerCase()));
    return {
        pilotos: leeAdmins().map((n) => ({ nombre: n, existe: bajos.has(n.toLowerCase()) })),
        conocidos: conocidos,
    };
}


// ------------------------------------------------------------
//  Rutas
// ------------------------------------------------------------

const RUTAS = {
    'GET /api/estado': async () => ({ codigo: 200, cuerpo: await estado(Date.now()) }),

    'GET /api/plan-manual': async () => {
        const catalogo = Buzon.leeCatalogo();
        if (!catalogo) return sinCatalogo();
        return { codigo: 200, cuerpo: { plan: Plan.planManual(catalogo), evento: Plan.eventoVacio(catalogo) } };
    },

    'POST /api/idea': async (datos) => {
        const ahora = Date.now();
        const catalogo = Buzon.leeCatalogo();
        const r = await IA.generaPlan({
            idea: datos.idea,
            catalogo: catalogo,
            cola: Plan.resumenCola(leeCola(), ahora),
            ahora: ahora,
        });
        if (!r.ok) return { codigo: r.tipo === 'entrada' ? 400 : 502, cuerpo: r };
        const inicio = inicioPedido(datos.inicio, ahora);
        return {
            codigo: 200,
            cuerpo: Object.assign({}, r, {
                inicio: inicio,
                vista: Plan.previsualiza(r.plan, inicio, ahora, catalogo, leeCola(), datos.campana),
            }),
        };
    },

    'POST /api/previsualiza': async (datos) => {
        const ahora = Date.now();
        const catalogo = Buzon.leeCatalogo();
        if (!catalogo) return sinCatalogo();
        const inicio = inicioPedido(datos.inicio, ahora);
        return { codigo: 200, cuerpo: { inicio: inicio, vista: Plan.previsualiza(datos.plan, inicio, ahora, catalogo, leeCola(), datos.campana) } };
    },

    'POST /api/envia': async (datos) => {
        const ahora = Date.now();
        const catalogo = Buzon.leeCatalogo();
        if (!catalogo) return sinCatalogo();
        const inicio = inicioPedido(datos.inicio, ahora);
        // Se vuelve a previsualizar AQUI, con la cola de este instante: lo
        // que vio el administrador hace dos minutos puede haber dejado de
        // valer -otro evento con el mismo hueco, una hora que ya paso-.
        const vista = Plan.previsualiza(datos.plan, inicio, ahora, catalogo, leeCola(), datos.campana);
        if (!vista.todoOk) {
            // TODO O NADA. Una campaña es una cadena de causas: mandar la
            // escasez sin la batalla que la explica deja en el mundo una
            // consecuencia sin causa.
            return { codigo: 409, cuerpo: { ok: false, razon: 'Hay eventos que el servidor no admitiría; no se ha mandado ninguno.', vista: vista } };
        }
        const cartas = vista.filas.map((f) => Buzon.deja(f.carta));
        return { codigo: 200, cuerpo: { ok: true, campana: vista.campana, cartas: cartas, vista: vista } };
    },

    'GET /api/admins': async () => ({ codigo: 200, cuerpo: respuestaAdmins() }),

    'POST /api/admins': async (datos) => {
        const lista = limpiaAdmins(datos.pilotos);
        if (lista === null) return { codigo: 400, cuerpo: { ok: false, razon: 'Falta la lista de pilotos.' } };
        escribeAdmins(lista);
        console.log('[ADMIN] Admins del editor de mapa: ' + (lista.join(', ') || '(ninguno)'));
        return { codigo: 200, cuerpo: Object.assign({ ok: true }, respuestaAdmins()) };
    },

    'POST /api/anula': async (datos) => {
        const orden = { accion: 'anular' };
        if (datos.id) orden.id = String(datos.id);
        else if (datos.campana) orden.campana = String(datos.campana);
        else return { codigo: 400, cuerpo: { ok: false, razon: 'Falta qué anular.' } };
        const carta = Buzon.deja(orden);
        return { codigo: 200, cuerpo: { ok: true, carta: carta } };
    },
};


// La pestaña Radio (admin/radio.js).
Object.assign(RUTAS, RadioAdmin.RUTAS);
// La pestaña IA de la nave (admin/ianave.js).
Object.assign(RUTAS, IANaveAdmin.RUTAS);
// La pestaña Ajustes del juego (admin/ajustes.js).
Object.assign(RUTAS, AjustesAdmin.RUTAS);


function sinCatalogo() {
    return { codigo: 503, cuerpo: { ok: false, razon: 'No hay catálogo del mundo. Arranca el servidor del juego una vez: lo escribe al arrancar.' } };
}


/**
 * La hora de inicio que llega del navegador. Si no llega, o es absurda,
 * dentro de dos minutos: da tiempo a que el servidor lea la carta sin que
 * cuente como llegada tarde.
 */
function inicioPedido(v, ahora) {
    const n = Number(v);
    if (!isFinite(n) || n <= 0) return ahora + 2 * 60 * 1000;
    return Math.round(n);
}


// ------------------------------------------------------------
//  HTTP
// ------------------------------------------------------------

function responde(res, codigo, cuerpo) {
    const texto = JSON.stringify(cuerpo);
    res.writeHead(codigo, {
        'Content-Type': 'application/json; charset=utf-8',
        'Cache-Control': 'no-store',
    });
    res.end(texto);
}


function leeCuerpo(req) {
    return new Promise((resolve, reject) => {
        let tam = 0;
        const trozos = [];
        req.on('data', (t) => {
            tam += t.length;
            if (tam > MAX_CUERPO) {
                reject(new Error('demasiado grande'));
                req.destroy();
                return;
            }
            trozos.push(t);
        });
        req.on('end', () => resolve(Buffer.concat(trozos).toString('utf8')));
        req.on('error', reject);
    });
}


function sirveEstatico(req, res) {
    let ruta = decodeURIComponent(new URL(req.url, 'http://x').pathname);
    if (ruta === '/') ruta = '/index.html';
    const archivo = path.normalize(path.join(PUBLICO, ruta));
    if (!archivo.startsWith(PUBLICO + path.sep)) {
        res.writeHead(403); res.end(); return;
    }
    fs.readFile(archivo, (err, datos) => {
        if (err) { res.writeHead(404); res.end('no existe'); return; }
        res.writeHead(200, {
            'Content-Type': TIPOS_ESTATICOS[path.extname(archivo)] || 'application/octet-stream',
            'Cache-Control': 'no-store',
        });
        res.end(datos);
    });
}


function crea() {
    return http.createServer(async (req, res) => {
        const url = new URL(req.url, 'http://x');
        const clave = req.method + ' ' + url.pathname;
        if (req.method === 'GET' && RadioAdmin.sirveAudio(req, res)) return;
        if (clave === 'POST /api/radio/sube') {
            // Un MP3 en crudo: ni JSON ni el tope de 256 KB.
            if (req.headers['x-naves-admin'] !== '1') {
                responde(res, 403, { ok: false, razon: 'Falta la cabecera X-Naves-Admin.' });
                return;
            }
            RadioAdmin.subida(req, res, responde);
            return;
        }
        if (!url.pathname.startsWith('/api/')) {
            if (req.method !== 'GET') { res.writeHead(405); res.end(); return; }
            sirveEstatico(req, res);
            return;
        }
        const ruta = RUTAS[clave];
        if (!ruta) { responde(res, 404, { ok: false, razon: 'No existe ' + clave }); return; }

        if (req.method !== 'GET') {
            if (req.headers['x-naves-admin'] !== '1') {
                responde(res, 403, { ok: false, razon: 'Falta la cabecera X-Naves-Admin.' });
                return;
            }
            if (!String(req.headers['content-type'] || '').startsWith('application/json')) {
                responde(res, 415, { ok: false, razon: 'Se esperaba JSON.' });
                return;
            }
        }
        let datos = {};
        if (req.method === 'POST') {
            try {
                const texto = await leeCuerpo(req);
                datos = texto ? JSON.parse(texto) : {};
            } catch (e) {
                responde(res, 400, { ok: false, razon: 'Cuerpo inválido: ' + e.message });
                return;
            }
        }
        try {
            const r = await ruta(datos);
            responde(res, r.codigo, r.cuerpo);
        } catch (e) {
            console.log('[ADMIN] ' + clave + ' reventó: ' + (e.stack || e.message));
            responde(res, 500, { ok: false, razon: 'Error interno: ' + e.message });
        }
    });
}


if (require.main === module) {
    const servidor = crea();
    servidor.on('error', (e) => {
        if (e.code === 'EADDRINUSE') {
            // Ya hay un mando abierto en ese puerto (otra ventana): el navegador lo usa igual.
            console.log('[ADMIN] Ya hay un mando de eventos abierto en http://127.0.0.1:' + PUERTO
                + ': usa esa página (o cierra la otra ventana del mando y vuelve a abrir este).');
            process.exit(0);
        }
        throw e;
    });
    servidor.listen(PUERTO, '127.0.0.1', async () => {
        console.log('[ADMIN] Mando de eventos en http://127.0.0.1:' + PUERTO);
        console.log('[ADMIN] Motor de IA: ' + IA.etiquetaBackend()
            + (IA.idBackend() === 'llamacpp' ? ' (' + (require('./backends/llamacpp.js').config().url) + ')'
                : IA.idBackend() === 'omniroute' ? ' (' + require('./backends/omniroute.js').config().url + ', modelo: '
                    + require('./backends/omniroute.js').config().modelo + ')' : ''));
        console.log('[ADMIN] Datos del juego en ' + path.dirname(COLA));
        if (!Buzon.leeCatalogo()) console.log('[ADMIN] Aviso: no hay catálogo del mundo; arranca el servidor del juego.');
        if (!(await IA.disponible())) {
            console.log('[ADMIN] Aviso: ' + IA.etiquetaBackend() + ' no está disponible ahora mismo; solo se podrán crear eventos a mano.');
        }
    });
}

module.exports = { crea, estado, RUTAS, limpiaAdmins };
