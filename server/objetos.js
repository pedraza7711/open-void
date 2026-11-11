'use strict';

// ============================================================
//  OBJETOS DEL PERSONAJE
//
//  Lo que se lleva ENCIMA el piloto a pie, no en la bodega de la nave:
//  armas de mano, municion, botiquines, llaves y lo que se rescata de las
//  estaciones abandonadas para venderlo. La bodega (cargoHold, cajas.js)
//  es carga a granel que mueve la nave; esto cabe en una mochila.
//
//  `valor` es lo que paga el mercado por una unidad: el botin de una
//  estacion vale lo que alguien quiera pagar por el, y ese precio vive
//  aqui y en ningun otro sitio.
// ============================================================

const CATALOGO = {
    // --- Armas (Fase 2 las dispara; hoy ya se encuentran y se guardan) ---
    pistola_ligera: { nombre: 'Pistola ligera', tipo: 'arma', apila: 1, valor: 400 },
    blaster: { nombre: 'Blaster', tipo: 'arma', apila: 1, valor: 950 },
    rifle_pulsos: { nombre: 'Rifle de pulsos', tipo: 'arma', apila: 1, valor: 1800 },
    // El francotirador de las bases del desierto: va en el kit inicial.
    rifle_precision: { nombre: 'Rifle de precisión', tipo: 'arma', apila: 1, valor: 2600 },
    // --- Municion y consumibles ---
    celula_energia: { nombre: 'Célula de energía', tipo: 'municion', apila: 60, valor: 2 },
    botiquin: { nombre: 'Botiquín', tipo: 'consumible', apila: 5, valor: 80 },
    parche_traje: { nombre: 'Parche de traje', tipo: 'consumible', apila: 5, valor: 60 },
    // --- Botin: no sirve para nada mas que para venderlo ---
    chatarra_placa: { nombre: 'Placa de chatarra', tipo: 'botin', apila: 20, valor: 35 },
    cable_superconductor: { nombre: 'Cable superconductor', tipo: 'botin', apila: 20, valor: 70 },
    // Se echa al deposito de la nave (combustible.js, +25 u) o se vende.
    celula_combustible: { nombre: 'Célula de combustible', tipo: 'consumible', apila: 10, valor: 120 },
    modulo_navegacion: { nombre: 'Módulo de navegación', tipo: 'botin', apila: 5, valor: 260 },
    nucleo_datos: { nombre: 'Núcleo de datos', tipo: 'botin', apila: 5, valor: 420 },
    reliquia_militar: { nombre: 'Reliquia militar', tipo: 'botin', apila: 3, valor: 900 },
    // --- Planos del taller (taller.js): se aprenden al usarlos ---
    plano_pz_laser: { nombre: 'Plano: Láser de minería', tipo: 'plano', plano: 'pz_laser', apila: 1, valor: 1500 },
    plano_pz_motor: { nombre: 'Plano: Motor de crucero', tipo: 'plano', plano: 'pz_motor', apila: 1, valor: 1800 },
    plano_pz_blindaje: { nombre: 'Plano: Blindaje reforzado', tipo: 'plano', plano: 'pz_blindaje', apila: 1, valor: 1600 },
    plano_pz_escudo: { nombre: 'Plano: Escudo ampliado', tipo: 'plano', plano: 'pz_escudo', apila: 1, valor: 1500 },
    plano_pz_deposito: { nombre: 'Plano: Depósito ampliado', tipo: 'plano', plano: 'pz_deposito', apila: 1, valor: 1800 },
    plano_pz_casco_presion: { nombre: 'Plano: Casco de presión', tipo: 'plano', plano: 'pz_casco_presion', apila: 1, valor: 2000 },
    plano_cons_celula: { nombre: 'Plano: Células de combustible', tipo: 'plano', plano: 'cons_celula', apila: 1, valor: 900 },
    plano_cons_municion: { nombre: 'Plano: Células de energía', tipo: 'plano', plano: 'cons_municion', apila: 1, valor: 700 },
    plano_cons_parche: { nombre: 'Plano: Parches de traje', tipo: 'plano', plano: 'cons_parche', apila: 1, valor: 600 },
    // --- Llaves (Fase 4 cierra puertas con ellas) ---
    llave_nivel_1: { nombre: 'Tarjeta de acceso I', tipo: 'llave', apila: 1, valor: 0 },
    llave_nivel_2: { nombre: 'Tarjeta de acceso II', tipo: 'llave', apila: 1, valor: 0 },
    llave_nivel_3: { nombre: 'Tarjeta de acceso III', tipo: 'llave', apila: 1, valor: 0 },
};

// Planos de muebles (taller.js, MUEBLES): [familia, nombre, donde se encuentran].
// Los de casa, en las estaciones abandonadas (eran hogares); los de nave, en
// las bases del desierto (son militares); en los pecios, de todo.
const PLANOS_MUEBLES = [
    ['dormitorio', 'Dormitorio y baño', 'casa'], ['salon', 'Salón', 'casa'], ['iluminacion', 'Iluminación', 'casa'],
    ['tecnologia', 'Tecnología', 'casa'], ['droides', 'Droides', 'casa'], ['almacenaje', 'Almacenaje', 'casa'],
    ['cocina', 'Cocina y cantina', 'casa'], ['taller', 'Taller y escritorio', 'casa'], ['plantas', 'Plantas y jardín', 'casa'],
    ['adornos', 'Adornos', 'casa'], ['ocio', 'Ocio y gimnasio', 'casa'], ['trofeos', 'Trofeos', 'casa'],
    ['arte', 'Arte y arquitectura', 'casa'],
    ['nave_puente', 'Puente de mando', 'nave'], ['nave_camarote', 'Camarote y pasillo', 'nave'],
    ['nave_bodega', 'Bodega de nave', 'nave'], ['nave_cocina', 'Cocina de a bordo', 'nave'],
    ['nave_droides', 'Droides de a bordo', 'nave'], ['nave_enfermeria', 'Enfermería', 'nave'],
    ['nave_trofeos', 'Trofeos de a bordo', 'nave'], ['nave_ambiente', 'Ambiente de a bordo', 'nave'],
];
for (const [id, nombre] of PLANOS_MUEBLES) {
    CATALOGO['plano_deco_' + id] = { nombre: 'Plano: Muebles · ' + nombre, tipo: 'plano', plano: 'deco_' + id, apila: 1, valor: 500 };
}
const _muebles = (ambito, peso) => PLANOS_MUEBLES.filter((m) => !ambito || m[2] === ambito)
    .map(([id]) => ['plano_deco_' + id, peso, 1, 1]);

// Cada entrada: [id, peso, minimo, maximo]. Una caja saca de 1 a 3 lineas.
// La rara no es "la comun con mas": es donde estan las armas y lo que se
// paga bien, para que abrir la caja grande del fondo sea una decision.
const TABLAS_BOTIN = {
    comun: [
        ['chatarra_placa', 30, 2, 6],
        ['cable_superconductor', 18, 1, 4],
        ['celula_energia', 22, 10, 30],
        ['botiquin', 10, 1, 2],
        ['celula_combustible', 10, 1, 2],
        ['parche_traje', 6, 1, 2],
        ['pistola_ligera', 4, 1, 1],
    ],
    rara: [
        ['modulo_navegacion', 22, 1, 2],
        ['nucleo_datos', 18, 1, 2],
        ['celula_combustible', 14, 2, 4],
        ['celula_energia', 12, 30, 60],
        ['blaster', 12, 1, 1],
        ['reliquia_militar', 8, 1, 1],
        ['rifle_pulsos', 5, 1, 1],
        ['botiquin', 9, 2, 3],
        // Planos del taller: raros, pero salen.
        ['plano_pz_laser', 2, 1, 1],
        ['plano_pz_motor', 2, 1, 1],
        ['plano_pz_blindaje', 2, 1, 1],
        ['plano_pz_escudo', 2, 1, 1],
        ['plano_pz_deposito', 1, 1, 1],
        ['plano_pz_casco_presion', 1, 1, 1],
        ['plano_cons_celula', 2, 1, 1],
        ['plano_cons_municion', 2, 1, 1],
        ['plano_cons_parche', 2, 1, 1],
    ],
};
// Las cajas raras segun donde esten: lo de siempre y los planos de muebles
// de ese sitio. Juntos pesan como una quinta parte de la tabla.
TABLAS_BOTIN.rara_estacion = TABLAS_BOTIN.rara.concat(_muebles('casa', 2.5));
TABLAS_BOTIN.rara_base = TABLAS_BOTIN.rara.concat(_muebles('nave', 4));
TABLAS_BOTIN.rara_pecio = TABLAS_BOTIN.rara.concat(_muebles('casa', 0.7), _muebles('nave', 2));

// Cuantas lineas saca una caja, segun el nivel de la estacion: en una de
// nivel 3 la misma caja rinde mas, que es lo que paga el riesgo.
const LINEAS_POR_NIVEL = { 1: [1, 2], 2: [1, 3], 3: [2, 3] };


/** La tabla rara de cada sitio: 'estacion', 'base' o 'pecio'. Las demas, tal cual. */
function tablaDe(tabla, sitio) {
    if (tabla !== 'rara') return tabla;
    return TABLAS_BOTIN['rara_' + sitio] ? 'rara_' + sitio : tabla;
}


function existe(id) {
    return Object.prototype.hasOwnProperty.call(CATALOGO, id);
}


/**
 * Lo que sale de una caja. `azar` es una funcion 0..1 YA SEMBRADA: la
 * misma caja de la misma estacion da siempre lo mismo, se abra cuando se
 * abra y la abra quien la abra.
 *
 * @returns {Array<{id: string, n: number}>}
 */
function tiraBotin(tabla, nivel, azar) {
    const lista = TABLAS_BOTIN[tabla] || TABLAS_BOTIN.comun;
    const [min, max] = LINEAS_POR_NIVEL[nivel] || LINEAS_POR_NIVEL[1];
    const lineas = min + Math.floor(azar() * (max - min + 1));
    const total = lista.reduce((s, e) => s + e[1], 0);
    const salida = [];
    for (let k = 0; k < lineas; k++) {
        let t = azar() * total;
        let elegido = lista[lista.length - 1];
        for (const e of lista) {
            t -= e[1];
            if (t <= 0) { elegido = e; break; }
        }
        const n = elegido[2] + Math.floor(azar() * (elegido[3] - elegido[2] + 1));
        // Dos lineas del mismo objeto se juntan: una caja con "3 placas y
        // 2 placas" se lee como un error.
        const ya = salida.find((s) => s.id === elegido[0]);
        if (ya) ya.n += n;
        else salida.push({ id: elegido[0], n: n });
    }
    return salida;
}


module.exports = {
    CATALOGO,
    TABLAS_BOTIN,
    PLANOS_MUEBLES,
    tablaDe,
    LINEAS_POR_NIVEL,
    existe,
    tiraBotin,
};
