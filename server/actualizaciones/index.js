/**
 * ============================================================
 *  ACTUALIZACIONES DEL CLIENTE BETA
 *
 *  El lanzador que se reparte a los testers (lanzador/) pregunta aqui
 *  que version del juego hay y se baja los .pck que le falten:
 *
 *    GET /actualizaciones/manifest.json
 *    GET /actualizaciones/<archivo>.pck
 *
 *  Todo sale de server/actualizaciones/publicado/, que rellena
 *  tools/publicar_beta.ps1. Este modulo solo sirve archivos: no sabe
 *  nada de versiones. server.js solo tiene que:
 *
 *    Actualizaciones.sirve(req, res)   en su servidor HTTP
 * ============================================================
 */

const fs = require('fs');
const path = require('path');

const DIR = path.join(__dirname, 'publicado');
const TIPOS = { '.json': 'application/json; charset=utf-8', '.pck': 'application/octet-stream' };

/**
 * Sirve GET /actualizaciones/<archivo>. Devuelve false si la ruta no es
 * suya. Admite Range, para que una descarga de cientos de megas cortada
 * pueda seguir. El manifest no se cachea nunca; los .pck si, porque su
 * nombre lleva la version y no cambian de contenido.
 */
function sirve(req, res) {
    let url;
    try { url = decodeURIComponent((req.url || '').split('?')[0]); } catch (e) { return false; }
    const m = url.match(/^\/actualizaciones\/([^/\\]+)$/);
    if (!m) return false;
    if (req.method !== 'GET' && req.method !== 'HEAD') {
        res.writeHead(405); res.end(); return true;
    }
    const nombre = m[1];
    const ext = path.extname(nombre).toLowerCase();
    if (!TIPOS[ext] || nombre.startsWith('.')) { res.writeHead(404); res.end(); return true; }
    const ruta = path.join(DIR, nombre);
    let st;
    try { st = fs.statSync(ruta); } catch (e) { res.writeHead(404); res.end(); return true; }
    if (!st.isFile()) { res.writeHead(404); res.end(); return true; }
    const cabeceras = {
        'Content-Type': TIPOS[ext],
        'Accept-Ranges': 'bytes',
        'Cache-Control': ext === '.json' ? 'no-cache' : 'public, max-age=604800',
    };
    const rango = /^bytes=(\d*)-(\d*)$/.exec(req.headers.range || '');
    if (rango && (rango[1] || rango[2])) {
        let desde = rango[1] ? Number(rango[1]) : Math.max(0, st.size - Number(rango[2]));
        let hasta = rango[1] && rango[2] ? Number(rango[2]) : st.size - 1;
        hasta = Math.min(hasta, st.size - 1);
        if (desde > hasta) { res.writeHead(416, { 'Content-Range': 'bytes */' + st.size }); res.end(); return true; }
        res.writeHead(206, Object.assign(cabeceras, {
            'Content-Range': 'bytes ' + desde + '-' + hasta + '/' + st.size, 'Content-Length': hasta - desde + 1 }));
        if (req.method === 'HEAD') { res.end(); return true; }
        fs.createReadStream(ruta, { start: desde, end: hasta }).pipe(res);
        return true;
    }
    res.writeHead(200, Object.assign(cabeceras, { 'Content-Length': st.size }));
    if (req.method === 'HEAD') { res.end(); return true; }
    fs.createReadStream(ruta).pipe(res);
    return true;
}

module.exports = { sirve, DIR };
