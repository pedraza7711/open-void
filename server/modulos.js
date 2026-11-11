/**
 * ============================================================
 *  MODULOS DE NAVE
 *
 *  Donde se gastan los creditos. Hasta ahora habia UNA sola cosa que
 *  comprar -ampliar la bodega, tres veces, quince mil en total- y un
 *  piloto con dieciocho mil ya se la habia comido entera. Todo lo que
 *  produce dinero -la veta que se agota, la escasez que paga de mas, los
 *  restos de una batalla- desembocaba en un numero que sube en una
 *  esquina de la pantalla y no hace nada.
 *
 *  UN MODULO ES UN DATO, NO CODIGO. Cada uno dice que campo de la nave
 *  toca, desde que valor parte y cuanto lo mueve por nivel. Añadir el
 *  sexto es una fila en la tabla de abajo; no hay una funcion
 *  `comprarLaser` ni la habra. Es lo mismo que se hizo con los modelos de
 *  nave y con las facciones, y por el mismo motivo: lo que se enumera a
 *  mano se desincroniza.
 *
 *  SE GUARDA EL NIVEL, NO EL NUMERO. En el disco solo va
 *  `modulos: {bodega: 2}`; los 700 m3 de bodega salen de recalcularlos al
 *  entrar. Es la misma regla que sostiene los eventos del mundo -derivar,
 *  no guardar- y aqui evita una clase entera de fallos: si algun dia se
 *  reequilibra el paso de bodega, las naves ya compradas valen lo nuevo
 *  en vez de arrastrar para siempre un numero que se calculo con la tabla
 *  vieja. Y no puede haber descuadre entre el nivel y el efecto, porque
 *  solo hay una fuente.
 *
 *  El antiguo `cargoUpgrades` se convierte solo en `modulos.bodega` al
 *  cargar la partida: ningun piloto pierde lo que ya habia pagado.
 *
 *  Funciones puras sobre datos: se prueba con node sin levantar el juego
 *  (ver tests/modulos.js).
 * ============================================================
 */


// --- La tabla ---
//
// `campo` es el campo de la nave que se toca, `base` lo que vale sin
// comprar nada y `paso` cuanto lo mueve cada nivel. El paso puede ser
// NEGATIVO: el laser mejora bajando los segundos por pulso.
//
// Los costes van uno a uno y no por formula. Con una formula se escribe
// antes y se lee peor: lo que importa de una progresion es poder mirar
// los tres numeros juntos y ver si el tercero duele.
const MODULOS = {
    laser: {
        id: 'laser',
        label: 'Láser de minería',
        icono: '⛏',
        // Cuatro segundos por unidad es el ritmo con el que se diseño el
        // cinturon de un evento; a dos y medio la misma veta se pela en
        // poco mas de la mitad de tiempo, que es justo lo que decide si
        // llegas antes que la flota civil.
        campo: 'miningPulsoS',
        base: 4.0,
        paso: -0.5,
        unidad: 's por unidad',
        // Menos es mejor. El cliente lo necesita para no escribir una
        // flecha hacia arriba cuando el numero baja.
        mejorMenos: true,
        costes: [2000, 4000, 6000],
    },
    bodega: {
        id: 'bodega',
        label: 'Bodega ampliada',
        icono: '📦',
        // Los mismos numeros que tenia `ampliar_bodega`, a proposito:
        // esto sustituye a aquello y nadie tiene que notar el cambio.
        campo: 'cargoCapacity',
        base: 500,
        paso: 100,
        unidad: 'm³',
        // Y las cajas: en las clases con `pesoPorNivelBodega` (bodegas.json,
        // la Freelancer) cada nivel sube lo que aguanta la bodega.
        nota: 'Cada nivel: +100 m³ de mineral y +500 kg de cajas en la bodega.',
        costes: [2500, 5000, 7500],
    },
    motor: {
        id: 'motor',
        label: 'Motor de crucero',
        icono: '🚀',
        // Llegar el primero es EL verbo de los eventos: la veta se agota
        // y la flota civil tambien va de camino. Sin esto, la unica forma
        // de llegar antes es salir antes.
        campo: 'maxSpeed',
        base: 17.5,
        paso: 2.5,
        unidad: 'u/s',
        costes: [3000, 6000, 9000],
    },
    blindaje: {
        id: 'blindaje',
        label: 'Blindaje reforzado',
        icono: '🛡',
        // Lo que permite acercarse a una batalla a rascar los restos sin
        // que el primer pirata que te fiche lo decida todo.
        campo: 'maxArmor',
        base: 100,
        paso: 50,
        unidad: 'pts',
        costes: [2500, 5000, 7500],
    },
    // El oficio de transportista (fase 4): sin ellos, una nave sin
    // compartimentos propios no puede aceptar carga refrigerada ni peligrosa.
    frio: {
        id: 'frio',
        label: 'Cámara frigorífica',
        icono: '❄',
        campo: 'modFrio',
        base: 0,
        paso: 1,
        unidad: 'bodega a 4 °C',
        nota: 'Toda la bodega a 4 °C. De serie, la Laborer solo tiene frío en su rincón frigorífico.',
        costes: [6000],
    },
    contencion: {
        id: 'contencion',
        label: 'Contención de mercancías peligrosas',
        icono: '☢',
        campo: 'modContencion',
        base: 0,
        paso: 1,
        unidad: 'bodega estanca',
        nota: 'Toda la bodega estanca. De serie, la mercancía peligrosa solo va en el compartimento de contención.',
        costes: [9000],
    },
    escudo: {
        id: 'escudo',
        label: 'Escudo ampliado',
        icono: '🔵',
        // El escudo se regenera solo, asi que ampliarlo no es "mas vida":
        // es mas margen entre dos huidas. Por eso es el mas barato.
        campo: 'maxShield',
        base: 100,
        paso: 40,
        unidad: 'pts',
        costes: [2000, 4000, 6000],
    },
    // El combustible (combustible.js): solo lo gastan la postcombustion y
    // el salto galactico. Mas deposito es encadenar mas saltos seguidos.
    deposito: {
        id: 'deposito',
        label: 'Depósito ampliado',
        icono: '⛽',
        campo: 'combustibleMax',
        base: 100,
        paso: 50,
        unidad: 'u de combustible',
        nota: 'Un salto galáctico gasta 20 u; la postcombustión, 0,6 u por segundo.',
        costes: [3000, 6000],
    },
    // Repostar sin pararse: en rasante sobre el agua, a menos de 8 m y a
    // mas de 15 m/s, la toma traga agua y la electroliza en vuelo.
    colector: {
        id: 'colector',
        label: 'Colector de agua',
        icono: '🌊',
        campo: 'modColector',
        base: 0,
        paso: 1,
        unidad: 'toma ventral',
        nota: 'Reposta en rasante sobre el mar: a menos de 8 m del agua y a más de 15 m/s.',
        costes: [4000],
    },
    // La pesca (cardumenes.js): sin red no se pesca. Sobre un banco, en
    // rasante (a menos de 25 m del agua y entre 15 y 45 m/s) o al pairo.
    red: {
        id: 'red',
        label: 'Red de arrastre',
        icono: '🐟',
        campo: 'modRed',
        base: 0,
        paso: 1,
        unidad: 'red ventral',
        nota: 'Pesca sobre un cardumen: en rasante (menos de 25 m del agua, 15–45 m/s) o amarizada al pairo.',
        costes: [2500],
    },
    // Los gigantes gaseosos (gas.js): sin sifon no se recoge nada en las
    // nubes. Cada nivel sorbe mas deprisa.
    sifon: {
        id: 'sifon',
        label: 'Sifón de gas',
        icono: '🌀',
        campo: 'modSifon',
        base: 0,
        paso: 1,
        unidad: 'nivel de sifón',
        nota: 'Recoge gas dentro de las nubes de un gigante gaseoso, por debajo de 40 m y a menos de 70 m/s. Hidrógeno arriba; Helio-3 por debajo de 700 m.',
        costes: [2500, 4500],
    },
    // Y lo que deja bajar a por el Helio-3 sin que la presion se coma el
    // casco: de serie se aguantan 450 m, y el helio empieza en 700.
    casco_presion: {
        id: 'casco_presion',
        label: 'Casco de presión',
        icono: '🫧',
        campo: 'profSegura',
        base: 450,
        paso: 350,
        unidad: 'm de profundidad segura',
        nota: 'De serie, 450 m; cada nivel, 350 más. Por debajo de la profundidad segura, la presión aplasta el blindaje y luego el casco. El escudo no la para.',
        costes: [3500, 6500],
    },
    // Los sistemas de a bordo (sistemas_nave/, fase 5 del punto 21): obras
    // de astillero que no mueven un numero sino el grafo de la nave. Lo que
    // compran es redundancia: que un golpe concreto no apague lo de siempre.
    anillo_datos: {
        id: 'anillo_datos',
        label: 'Anillo de datos',
        icono: '🔗',
        campo: 'modAnilloDatos',
        base: 0,
        paso: 1,
        unidad: 'anillo cerrado',
        nota: 'De fábrica, la red de datos es una estrella alrededor del nodo de proa. Dos troncales más, del nodo de popa a las góndolas, la cierran en anillo: un corte ya no deja una góndola sin control.',
        costes: [5500],
    },
    radiador_dorsal: {
        id: 'radiador_dorsal',
        label: 'Radiador dorsal',
        icono: '♨',
        campo: 'modRadiadorDorsal',
        base: 0,
        paso: 1,
        unidad: 'radiador extra',
        nota: 'Un tercer radiador en el lomo, colgado del colector de refrigerante: si caen los de las góndolas, el circuito sigue enfriando.',
        costes: [7000],
    },
    alimentacion_doble: {
        id: 'alimentacion_doble',
        label: 'Segunda alimentación de góndolas',
        icono: '⚡',
        campo: 'modAlimDoble',
        base: 0,
        paso: 1,
        unidad: 'alimentación doble',
        nota: 'Cada góndola recibe también corriente desde los relés de popa, por el otro extremo del pilón: un corte en el pilón ya no la deja a oscuras.',
        costes: [6000],
    },
};

const IDS = Object.keys(MODULOS);

// EL ANDAMIAJE (industria.js): cuando en el sistema hay pilotos que
// fabrican una familia de piezas, la tienda de ese modulo sube y al final
// deja de venderlo. Lo pone el servidor al arrancar; sin el, la tienda es
// la de siempre (y asi lo ven los bancos).
let andamiajeFn = null;
function ponAndamiaje(fn) {
    andamiajeFn = typeof fn === 'function' ? fn : null;
}


/** La definicion de ese modulo, o null si el id no existe. */
function def(id) {
    return MODULOS[id] || null;
}


/** Cuantos niveles tiene ese modulo. Sale de sus costes: uno por nivel. */
function maxNivel(id) {
    const d = def(id);
    return d ? d.costes.length : 0;
}


/** Nivel comprado de ese modulo, acotado a lo que existe. */
function nivelDe(ship, id) {
    const n = Math.floor(Number((ship && ship.modulos || {})[id]) || 0);
    return Math.max(0, Math.min(maxNivel(id), n));
}


/**
 * Lo que vale ese campo con ese nivel.
 *
 * Se redondea a tres decimales porque el paso del laser es 0.5 sobre un
 * flotante y 4.0 - 3*0.5 tiene cola binaria: sin esto el cliente enseña
 * "2.4999999999999996 s por unidad".
 */
function valor(id, nivel) {
    const d = def(id);
    if (!d) return 0;
    const n = Math.max(0, Math.min(maxNivel(id), Math.floor(nivel) || 0));
    return Math.round((d.base + d.paso * n) * 1000) / 1000;
}


/**
 * Lo que vale el campo de ese modulo EN ESA NAVE: el nivel comprado mas la
 * pieza fabricada que lleve montada (taller.js), en pasos del modulo.
 * Naves.aplica parte de aqui para sumar el plus de la clase, asi que es el
 * unico sitio donde se junta todo. Require perezoso: taller.js tambien
 * necesita este modulo.
 */
function valorDeNave(ship, id) {
    const d = def(id);
    if (!d) return 0;
    const extra = require('./taller').extraDe(ship, id);
    const v = Math.round((valor(id, nivelDe(ship, id)) + d.paso * extra) * 1000) / 1000;
    // El laser no baja de un segundo por unidad, pieza buena o no.
    return id === 'laser' ? Math.max(1, v) : v;
}


/**
 * Escribe en la nave los numeros que le tocan por sus modulos.
 *
 * Se llama al entrar al juego y despues de cada compra, y es IDEMPOTENTE:
 * llamarla dos veces deja lo mismo, porque cada campo se calcula desde la
 * base y el nivel, nunca sumandole algo a lo que ya hubiera. Sumar sobre
 * lo anterior es como una bodega de 500 acaba valiendo 1.100 tras tres
 * reconexiones.
 *
 * Los valores ACTUALES -escudo, blindaje- no se tocan mas que para
 * acotarlos: comprar blindaje sube el maximo, no repara. Para eso esta el
 * taller de la ciudad, que se cobra aparte.
 */
function aplica(ship) {
    if (!ship) return;
    migra(ship);
    // Las piezas FABRICADAS (taller.js) suman pasos del modulo encima del
    // nivel comprado, segun su calidad y su desgaste. Se calcula aqui, desde
    // la base, para que siga siendo idempotente. Require perezoso: taller.js
    // tambien necesita este modulo.
    for (const id of IDS) {
        ship[MODULOS[id].campo] = valorDeNave(ship, id);
    }
    // Un maximo que baja -no pasa hoy, pero pasaria reequilibrando la
    // tabla- no puede dejar la nave con mas escudo del que cabe.
    if (ship.shield > ship.maxShield) ship.shield = ship.maxShield;
    if (ship.armor > ship.maxArmor) ship.armor = ship.maxArmor;
}


/**
 * Convierte una ficha vieja. `cargoUpgrades` era el unico modulo que
 * existia; pasa a ser el nivel de `bodega` y se borra.
 *
 * Vive aqui y no en persistence.js porque la conversion es una regla de
 * modulos: el dia que se jubile otro campo, se jubila en esta funcion.
 */
function migra(ship) {
    if (!ship.modulos || typeof ship.modulos !== 'object') ship.modulos = {};
    if (ship.cargoUpgrades !== undefined) {
        const viejo = Math.floor(Number(ship.cargoUpgrades) || 0);
        // El MAYOR de los dos, no "el viejo si no hay nuevo". El campo
        // antiguo solo puede significar niveles ya pagados, asi que
        // quedarse con el mas alto nunca le quita nada a nadie; con la
        // otra regla, una ficha que traiga los dos campos descuadrados se
        // queda en el mas bajo y el piloto paga dos veces lo mismo.
        ship.modulos.bodega = Math.min(maxNivel('bodega'),
            Math.max(Math.floor(Number(ship.modulos.bodega) || 0), viejo));
        delete ship.cargoUpgrades;
    }
    // Se acota lo que venga del disco: una ficha tocada a mano no puede
    // poner un nivel 9 ni inventarse un modulo.
    for (const id of Object.keys(ship.modulos)) {
        if (!MODULOS[id]) { delete ship.modulos[id]; continue; }
        ship.modulos[id] = nivelDe(ship, id);
    }
}


/**
 * Que pasaria si se comprase el siguiente nivel de ese modulo aqui.
 * No muta nada.
 *
 * `factor` es el recargo de la ciudad: el puerto vende de todo y por eso
 * cobra de mas, que es exactamente lo que ya hace con el mineral.
 *
 * @returns {{ok: boolean, razon?: string, ...}}
 */
function presupuesto(ship, id, vendidos, factor) {
    // Se migra ANTES de mirar el nivel. Sin esto, una ficha vieja que
    // llegase aqui sin haber pasado por `aplica` figuraria a nivel cero y
    // se le volveria a vender -y a cobrar- la ampliacion que ya tenia
    // pagada. Hoy el servidor migra al entrar, asi que no puede pasar;
    // esta aqui para que siga sin poder pasar cuando alguien añada otra
    // forma de llegar. Lo cazo el banco viejo de progresion.
    migra(ship);
    const d = def(id);
    if (!d) return { ok: false, razon: 'Ese módulo no existe.' };
    if (!Array.isArray(vendidos) || !vendidos.includes(id)) {
        return { ok: false, razon: 'Aquí no venden ' + d.label.toLowerCase() + '.' };
    }
    const nivel = nivelDe(ship, id);
    if (nivel >= maxNivel(id)) {
        return { ok: false, razon: d.label + ': ya está al máximo.' };
    }
    const a = andamiajeFn ? andamiajeFn(ship, id) : null;
    if (a && a.retirado) {
        return { ok: false, retirado: true, fabricantes: a.fabricantes,
            razon: d.label + ': aquí ya no lo venden. Hay ' + a.fabricantes
                + ' pilotos fabricándolo en el sistema: encárgaselo a uno en el mercado.' };
    }
    const coste = Math.ceil(d.costes[nivel] * (factor || 1.0) * (a ? a.factor : 1));
    return {
        ok: true,
        fabricantes: a ? a.fabricantes : 0,
        id: id,
        siguiente: nivel + 1,
        de: maxNivel(id),
        coste: coste,
        campo: d.campo,
        ahora: valor(id, nivel),
        despues: valor(id, nivel + 1),
        unidad: d.unidad,
    };
}


/** Compra el siguiente nivel. Muta la nave; las comprobaciones van antes. */
function compra(ship, id, vendidos, factor) {
    const q = presupuesto(ship, id, vendidos, factor);
    if (!q.ok) return q;
    if ((ship.credits || 0) < q.coste) {
        return { ok: false, razon: q.id + ' cuesta ' + q.coste
            + ' y llevas ' + Math.floor(ship.credits || 0) + '.' };
    }
    ship.credits -= q.coste;
    if (!ship.modulos) ship.modulos = {};
    ship.modulos[id] = q.siguiente;
    aplica(ship);
    return Object.assign({}, q, { total: q.coste, label: def(id).label });
}


/**
 * El catalogo de una ciudad tal y como se le enseña al piloto: cada
 * modulo con su nivel actual, lo que costaria el siguiente y en que se
 * nota. Lo calcula el SERVIDOR y no el cliente, por lo mismo que la tabla
 * de precios del mineral: lo que se enseña tiene que ser lo que se cobra.
 */
function catalogo(ship, vendidos, factor) {
    const out = [];
    for (const id of vendidos || []) {
        const d = def(id);
        if (!d) continue;
        const nivel = nivelDe(ship, id);
        const q = presupuesto(ship, id, vendidos, factor);
        out.push({
            id: id,
            label: d.label,
            icono: d.icono,
            unidad: d.unidad,
            nota: d.nota || '',
            mejorMenos: !!d.mejorMenos,
            nivel: nivel,
            de: maxNivel(id),
            ahora: valor(id, nivel),
            despues: q.ok ? q.despues : null,
            coste: q.ok ? q.coste : null,
            retirado: !!q.retirado,
            fabricantes: q.fabricantes || 0,
        });
    }
    return out;
}


module.exports = {
    MODULOS,
    IDS,
    def,
    maxNivel,
    nivelDe,
    valor,
    valorDeNave,
    aplica,
    migra,
    presupuesto,
    ponAndamiaje,
    compra,
    catalogo,
};
