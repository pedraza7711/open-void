/**
 * ============================================================
 *  CLASES DE NAVE
 *
 *  Hasta ahora todos los pilotos volaban el MISMO casco; "comprar mejoras"
 *  solo subia niveles de estadistica sobre el (ver modulos.js). Esto añade
 *  una segunda dimension: la CLASE de nave, que decide el modelo, si tiene
 *  interior transitable, y un plus de estadisticas por encima de los
 *  modulos.
 *
 *  UNA SOLA NAVE A LA VEZ. Comprar una clase nueva sustituye a la que se
 *  tenia (fase 1: sin reventa ni flota). El campo que se guarda es
 *  `ship.shipModel`, el id de la clase -no ninguno de sus numeros-, por la
 *  misma razon que modulos.js guarda el NIVEL y no el numero: si se
 *  reequilibra una clase, las naves ya compradas valen lo nuevo.
 *
 *  Los stats de una clase son un PLUS que se SUMA por encima de lo que ya
 *  calcula Modulos.aplica (que siempre parte de la base + nivel, nunca
 *  acumula). Sumar un plus fijo despues de un calculo que ya es idempotente
 *  sigue siendo idempotente: llamar aplica() dos veces seguidas deja el
 *  mismo numero.
 *
 *  UNA SOLA CLASE EN VENTA (26/9/2026): todos vuelan la Freelancer MAX
 *  (`scout`) y progresan con los modulos (modulos.js). El crucero y el
 *  carguero quedan `retirada`: ninguna ciudad los vende, y quien tuviera
 *  uno pasa a la Freelancer al cargar su partida con el precio devuelto
 *  (aplica(), abajo; las cajas de su bodega las reacomoda server.js,
 *  migraNaveRetirada). Se dejan definidos para poder leer esas partidas.
 * ============================================================
 */

const Modulos = require('./modulos.js');

const NAVES = {
    scout: {
        id: 'scout',
        nombre: 'Cendal Laborer',
        blurb: 'La nave de todos: 38 m, bodega de popa con rampa, cabina para dos y literas. Se mejora con los módulos del astillero.',
        precio: 0,
        // El cliente la reconoce por la clase (ShipController.monta_freelancer).
        modeloCliente: '',
        // Su propio interior, el del modelo (server/bodegas.json).
        interior: 'scout',
        stats: {},
        // Propulsores, giro y casco para el IFCS (ver ifcs.js, PERFIL_BASE):
        // la Laborer ES el perfil base, una carguera pesada (desde el
        // 20/10/2026; antes, el de un caza ligero).
        vuelo: {},
    },
    crucero: {
        id: 'crucero',
        nombre: 'Crucero ligero',
        retirada: true,
        blurb: 'Bodega y blindaje muy por encima del explorador. Se puede recorrer a pie por dentro, aterrizada.',
        precio: 18000,
        // Mismo id que la fila de client/scripts/ModelosNave.gd: una sola
        // tabla de nombres entre servidor y cliente.
        modeloCliente: 'crucero',
        interior: 'crucero',
        stats: {
            cargoCapacity: 900,
            maxArmor: 150,
            maxShield: 120,
            maxHull: 150,
        },
        // Mas masa: empuja menos, gira mas despacio y cuesta mas pararlo.
        vuelo: {
            acel: { adelante: 44, atras: 26, lateral: 22, arriba: 34, abajo: 24 },
            giro: { cabeceo: 52, guinada: 42, alabeo: 95 },
            acelGiro: { cabeceo: 150, guinada: 120, alabeo: 300 },
            vmax: { precision: 25, scm: 150, nav: 340 },
            boost: 1.5,
            boostDuracion: 10,
        },
    },
    carguero: {
        id: 'carguero',
        nombre: 'Carguero Atlas',
        retirada: true,
        blurb: 'Una bodega de 14 m con portón lateral, cámara frigorífica y compartimento de contención. Lento, pesado y rentable.',
        precio: 45000,
        modeloCliente: 'carguero',
        interior: 'carguero',
        stats: {
            cargoCapacity: 1500,
            maxArmor: 220,
            maxShield: 90,
            maxHull: 260,
        },
        // Mucha masa: empuja poco, gira despacio y frenarlo lleva su tiempo.
        vuelo: {
            acel: { adelante: 28, atras: 16, lateral: 14, arriba: 22, abajo: 16 },
            giro: { cabeceo: 30, guinada: 24, alabeo: 55 },
            acelGiro: { cabeceo: 90, guinada: 70, alabeo: 180 },
            vmax: { precision: 18, scm: 110, nav: 260 },
            boost: 1.3,
            boostDuracion: 12,
        },
    },
};

const IDS = Object.keys(NAVES);


/** La definicion de esa clase, o la clase por defecto (scout) si no existe. */
function def(id) {
    return NAVES[id] || NAVES.scout;
}


function claseDe(ship) {
    return def(ship && ship.shipModel);
}


/**
 * Escribe en la nave los numeros que le tocan por su clase, POR ENCIMA de
 * lo que ya puso Modulos.aplica (que hay que llamar antes, o el plus de la
 * clase se pierde en el proximo recalculo de modulos).
 *
 * Idempotente: no depende de cuantas veces se llame, solo de shipModel y
 * de lo que Modulos.aplica ya haya dejado en la nave.
 */
function aplica(ship) {
    if (!ship) return;
    if (!ship.shipModel || !NAVES[ship.shipModel]) ship.shipModel = 'scout';
    // Una clase retirada pasa a la Freelancer, devolviendo lo que costo.
    // Una sola vez: despues ya es `scout`. `naveRetirada` lo recoge
    // server.js para reacomodar la bodega y avisar al piloto.
    if (NAVES[ship.shipModel].retirada) {
        const vieja = NAVES[ship.shipModel];
        ship.credits = (Number(ship.credits) || 0) + vieja.precio;
        ship.naveRetirada = { id: vieja.id, nombre: vieja.nombre, precio: vieja.precio };
        ship.shipModel = 'scout';
    }
    Modulos.aplica(ship);
    const clase = def(ship.shipModel);
    for (const campo of Object.keys(clase.stats)) {
        ship[campo] = baseDelCampo(campo, ship) + clase.stats[campo];
    }
    // Los muebles de bodega fabricados, dentro de la nave (deco_mejoras.js),
    // sobre todo lo demas.
    const bodega = require('./deco_mejoras').bono(ship, 'bodega');
    if (bodega > 0 && Number.isFinite(ship.cargoCapacity)) ship.cargoCapacity = Math.round(ship.cargoCapacity * (1 + bodega));
    if (ship.shield > ship.maxShield) ship.shield = ship.maxShield;
    if (ship.armor > ship.maxArmor) ship.armor = ship.maxArmor;
    if (ship.hull !== undefined && ship.maxHull !== undefined && ship.hull > ship.maxHull) {
        ship.hull = ship.maxHull;
    }
}


// El valor que Modulos.aplica ya dejo en ese campo (base+nivel), antes de
// sumarle el plus de la clase. Si el campo no lo toca ningun modulo -como
// maxHull, que hoy no es mejorable-, se toma el valor que ya trae la nave
// menos cualquier plus de clase previo: como no hay forma de "restar" un
// plus ya aplicado sin guardarlo aparte, para esos campos se asume que el
// unico origen posible es la clase y se parte de 0.
function baseDelCampo(campo, ship) {
    for (const id of Modulos.IDS) {
        if (Modulos.MODULOS[id].campo === campo) {
            // Con la pieza fabricada montada, si la hay (taller.js).
            return Modulos.valorDeNave(ship, id);
        }
    }
    return 0;
}


/** Que pasaria si se comprase esta clase aqui. No muta nada. */
function presupuesto(ship, id, vendidas) {
    const clase = NAVES[id];
    if (!clase) return { ok: false, razon: 'Esa nave no existe.' };
    if (clase.retirada || !Array.isArray(vendidas) || !vendidas.includes(id)) {
        return { ok: false, razon: 'Aquí no venden ' + clase.nombre.toLowerCase() + '.' };
    }
    if (ship.shipModel === id) {
        return { ok: false, razon: 'Ya tienes esa nave.' };
    }
    return {
        ok: true,
        id: id,
        nombre: clase.nombre,
        coste: clase.precio,
    };
}


/** Compra (cambia de) esa clase de nave. Muta la nave. */
function compra(ship, id, vendidas) {
    const q = presupuesto(ship, id, vendidas);
    if (!q.ok) return q;
    if ((ship.credits || 0) < q.coste) {
        return { ok: false, razon: q.nombre + ' cuesta ' + q.coste
            + ' y llevas ' + Math.floor(ship.credits || 0) + '.' };
    }
    ship.credits -= q.coste;
    ship.shipModel = id;
    aplica(ship);
    return Object.assign({}, q, { total: q.coste });
}


/** Bodega y vuelo de una clase, resumidos para la tienda. */
function fichaCarga(id) {
    const Bodegas = require('./bodegas');
    const falsa = { shipModel: id };
    const cap = Bodegas.capacidad(falsa);
    const carga = Bodegas.cargaDe(falsa);
    const IFCS = require('./ifcs');
    const perfil = IFCS.perfilDe(NAVES[id].vuelo);
    return {
        volumen: cap.volumen,
        pesoMax: cap.pesoMax,
        compartimentos: carga ? carga.zonas.filter((z) => z.tipo !== 'bodega').map((z) => z.tipo) : [],
        vmaxScm: perfil.vmax.scm,
        acelAdelante: perfil.acel.adelante,
    };
}


/** El catalogo de una ciudad tal y como se le enseña al piloto. */
function catalogo(ship, vendidas) {
    const out = [];
    for (const id of vendidas || []) {
        const clase = NAVES[id];
        if (!clase) continue;
        out.push({
            id: id,
            nombre: clase.nombre,
            blurb: clase.blurb,
            precio: clase.precio,
            interior: !!clase.interior,
            tuya: ship.shipModel === id,
            // Lo que importa para el oficio de transportista, a la vista al
            // elegir: nave rapida o nave de carga.
            bodega: fichaCarga(id),
        });
    }
    return out;
}


module.exports = {
    fichaCarga,
    NAVES,
    IDS,
    def,
    claseDe,
    aplica,
    presupuesto,
    compra,
    catalogo,
};
