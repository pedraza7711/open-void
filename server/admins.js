/**
 * QUIEN ES ADMIN
 *
 * Una lista de nombres de piloto en `data/admins.json`:
 *
 *     { "pilotos": ["Pedro", "OtroAdmin"] }
 *
 * Se relee sola cuando el archivo cambia (se mira su fecha, como mucho una vez por segundo), asi que
 * para dar o quitar el rol basta con editarlo, sin reiniciar el servidor. Los nombres no distinguen
 * mayusculas. Ser admin abre el editor de mapa (editor_mapa.js); nada mas.
 *
 * NAVES_ADMINS="Nombre1,Nombre2" añade nombres sin tocar el archivo: es para los bancos.
 *
 * OJO: la autenticacion del juego es por nombre y contraseña (persistence.js). Un nombre de la lista
 * solo es seguro si ese piloto ya existe con su contraseña: si no, el primero que entre con ese
 * nombre se lo queda. Por eso conviene crear el piloto antes de ponerlo aqui.
 */
const fs = require('fs');
const path = require('path');
const { DATA } = require('./rutas.js');

const ARCHIVO = path.join(DATA, 'admins.json');

let _nombres = new Set();
let _mtime = -1;
let _mirado = 0;

function _normaliza(n) {
    return String(n || '').trim().toLowerCase();
}

function _relee() {
    const ahora = Date.now();
    if (ahora - _mirado < 1000) return;
    _mirado = ahora;
    let mtime = 0;
    try { mtime = fs.statSync(ARCHIVO).mtimeMs; } catch (e) { mtime = 0; }
    if (mtime === _mtime) return;
    _mtime = mtime;
    const lista = new Set();
    if (mtime > 0) {
        try {
            const datos = JSON.parse(fs.readFileSync(ARCHIVO, 'utf8'));
            for (const n of (Array.isArray(datos.pilotos) ? datos.pilotos : [])) {
                if (_normaliza(n)) lista.add(_normaliza(n));
            }
        } catch (e) {
            console.log('[ADMINS] admins.json no se entiende: ' + e.message);
        }
    }
    _nombres = lista;
}

function esAdmin(nombre) {
    const n = _normaliza(nombre);
    if (!n) return false;
    const extra = String(process.env.NAVES_ADMINS || '').split(',').map(_normaliza).filter(Boolean);
    if (extra.includes(n)) return true;
    _relee();
    return _nombres.has(n);
}

module.exports = { esAdmin, ARCHIVO };
