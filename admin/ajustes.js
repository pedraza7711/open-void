/**
 * ============================================================
 *  MANDO DE EVENTOS: AJUSTES DEL JUEGO
 *
 *  Los numeros afinables del juego (server/ajustes.js): se leen con su
 *  explicacion y se guardan en data/ajustes.json. El servidor del juego
 *  mira ese archivo cada dos segundos y manda los valores nuevos a todos
 *  los pilotos conectados: un cambio se oye al momento, sin reiniciar.
 *
 *  Las TABLAS (fichas de naves, armas, precios...) van aparte: server/ajustes_tablas.js,
 *  guardadas en data/tablas.json.
 * ============================================================
 */

const Ajustes = require('../server/ajustes.js');
const Tablas = require('../server/ajustes_tablas.js');


function lista() {
    const tocados = Ajustes.tocados();
    const valores = Ajustes.valores();
    return Ajustes.CATALOGO.map((a) => Object.assign({}, a, {
        valor: valores[a.id],
        editado: Object.prototype.hasOwnProperty.call(tocados, a.id),
    }));
}


const RUTAS = {
    // Las tablas (naves, armas, precios...): server/ajustes_tablas.js.
    'GET /api/tablas': async () => ({ codigo: 200, cuerpo: { tablas: Tablas.paraMando() } }),

    // {tabla, ruta, valor} cambia una celda; {tabla, ruta, restaura: true} la vuelve a fabrica.
    'POST /api/tablas': async (datos) => {
        const d = datos || {};
        const r = Tablas.guarda(String(d.tabla || ''), String(d.ruta || ''), d.restaura ? undefined : d.valor);
        if (!r.ok) return { codigo: 400, cuerpo: r };
        console.log('[ADMIN] Tabla ' + d.tabla + ' ' + d.ruta + ' = ' + (d.restaura ? '(de fábrica)' : d.valor));
        return { codigo: 200, cuerpo: { ok: true, tablas: Tablas.paraMando() } };
    },

    'GET /api/ajustes': async () => ({ codigo: 200, cuerpo: { ajustes: lista() } }),

    // {id, valor} guarda; {id, restaura: true} vuelve al de fabrica.
    'POST /api/ajustes': async (datos) => {
        const id = String((datos || {}).id || '');
        const r = Ajustes.guarda(id, datos.restaura ? undefined : datos.valor);
        if (!r.ok) return { codigo: 400, cuerpo: r };
        console.log('[ADMIN] Ajuste ' + id + ' = ' + r.valor + (datos.restaura ? ' (de fábrica)' : ''));
        return { codigo: 200, cuerpo: { ok: true, ajustes: lista() } };
    },
};


module.exports = { RUTAS };
