'use strict';

// ============================================================
//  LA CANTINA Y LA TIENDA DE LOS PUEBLOS, VISTAS DESDE EL SERVIDOR
//
//  Se entra andando (LocalPueblo.gd); aqui solo se comprueba, con la pose
//  a pie del piloto (footX/Y/Z), que de verdad esta en la cantina o en la
//  tienda de algun pueblo de su sistema: para jugar a las tragaperras y
//  apostar desde la cantina (carreras_juego.enCantina) y para comerciar
//  con el chatarrero (juego/conexiones.js, c_chatarrero*).
// ============================================================

const Puestos = require('./puestos.js');
const Pueblos = require('./pueblos.js');

// Del centro de la sala (a 1 m del suelo) a lo mas lejos que se puede estar:
// media diagonal del edificio y un margen (el porche, o hablarle al chatarrero
// desde la calle, por el mostrador).
const MARGEN = { cantina: 2.0, tienda: 2.4 };
function radio(l) {
    const h = Pueblos.KIT.huellas[l.n] || [8, 8];
    return Math.hypot(h[0], h[1]) / 2 + MARGEN[l.tipo];
}

/**
 * El local de ese tipo donde esta el piloto (a pie), o null:
 * {puesto, planeta, local, id}. `puestoId` lo limita a ese pueblo.
 */
function donde(ships, ship, tipo, puestoId) {
    if (!ship || !ship.isOnFoot || ship.enEstacion) return null;
    const fx = ship.footX || 0, fy = ship.footY || 0, fz = ship.footZ || 0;
    for (const pl of ships.values()) {
        if (pl.entityType !== 'planet' || pl.systemId !== ship.systemId || !pl.puestos) continue;
        // Lejos del planeta, ni se mira.
        const dp = Math.hypot(fx - pl.x, fy - pl.y, fz - pl.z);
        if (dp > (pl.radius || 7000) * 1.6 + 2000) continue;
        for (const p of pl.puestos) {
            if (!p.pueblo || (puestoId && p.id !== puestoId)) continue;
            for (const l of Puestos.localesDe(p)) {
                if (l.tipo !== tipo) continue;
                const d = Math.hypot(fx - (pl.x + l.pos.x), fy - (pl.y + l.pos.y), fz - (pl.z + l.pos.z));
                if (d <= radio(l)) return { puesto: p, planeta: pl, local: l, id: 'pueblo_' + p.id };
            }
        }
    }
    return null;
}


module.exports = { radio, donde };
