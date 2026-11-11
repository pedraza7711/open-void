/**
 * ============================================================
 *  PLANO DE SISTEMAS DE LA FREELANCER MAX
 *
 *  Donde va cada pieza del catalogo dentro de la nave y por donde pasa
 *  cada cable y cada tuberia. Es el plano de UNA clase de nave; si un dia
 *  vuelve a haber varias, cada una tendra el suyo.
 *
 *  COORDENADAS DEL GENERADOR, no del juego: las de
 *  naves/nave_freelancer_max/generar_freelancer_max.py, en metros, con X a
 *  estribor, Y hacia la proa y Z arriba. Asi cada posicion se comprueba
 *  contra la malla de verdad (el suelo de la bodega a 1,45; el casco de
 *  ±5 m; las gondolas centradas en x = ±9,4) y la fase 3 puede colgar los
 *  registros y los cables donde dice aqui. El cliente las pasa a las suyas
 *  con la misma transformacion que ya usa para el interior.
 *
 *  LOS SITIOS SON SITIOS DEL MODELO. Las cajas del pilon, los registros de
 *  pared de la bodega, las compuertas de la panza, la franja del lomo de
 *  las gondolas y las tuberias del techo de la bodega ya existen en la
 *  malla: aqui se dice que hay detras. Lo que no tenia sitio (el reactor,
 *  las baterias) va en las dos BAHIAS TECNICAS, el hueco de 1,7 m que queda
 *  entre la pared del habitaculo (x = ±3,3) y el casco (x = ±5).
 *
 *  LOS CABLES TIENEN RECORRIDO. Cada linea pasa por PASOS con nombre
 *  (pasamuros del mamparo, bandeja del techo, conducto del pilon), y entre
 *  paso y paso va en tramos rectos por los ejes, por dentro de paredes,
 *  suelos y techos, nunca cruzando el AIRE de una sala. No es decorado: la
 *  fase 2 corta la linea que pasa cerca del impacto y la fase 3 la dibuja y
 *  la señala con el escaner.
 *
 *  LA FREELANCER DE FABRICA no es perfecta, a proposito: tiene dos canales
 *  de ordenador de vuelo, dos alimentaciones del cuadro y dos bombas, pero
 *  el bus de datos es una ESTRELLA alrededor del nodo de proa y cada
 *  gondola cuelga de un solo conducto. Cerrar el anillo es una mejora de la
 *  fase 5.
 * ============================================================
 */

// --- Zonas: cajas [min, max] que contienen sus piezas (los bancos lo miran) ---
const ZONAS = {
    cabina: { nombre: 'Cabina', caja: [[-2.3, 9.0, 1.0], [2.3, 19.2, 6.8]] },
    cuello: { nombre: 'Cuello', caja: [[-2.4, 4.0, 1.3], [2.4, 9.2, 6.0]] },
    torretas_cuello: { nombre: 'Torretas del cuello', caja: [[-5.0, 4.0, 1.3], [5.0, 9.6, 5.6]] },
    habitaculo: { nombre: 'Habitáculo y bahías técnicas', caja: [[-5.1, -3.6, 0.9], [5.1, 5.3, 8.5]] },
    bodega: { nombre: 'Bodega', caja: [[-5.1, -17.5, 0.9], [5.1, -3.6, 8.5]] },
    lomo: { nombre: 'Lomo (exterior)', caja: [[-5.4, -17.5, 7.0], [5.4, 5.3, 9.6]] },
    panza: { nombre: 'Panza (exterior)', caja: [[-5.1, -17.5, 0.5], [5.1, 5.3, 1.5]] },
    costado_b: { nombre: 'Costado de babor', caja: [[-5.4, -17.5, 0.9], [-4.6, 5.3, 8.5]] },
    costado_e: { nombre: 'Costado de estribor', caja: [[4.6, -17.5, 0.9], [5.4, 5.3, 8.5]] },
    pilon_b: { nombre: 'Pilón de babor', caja: [[-6.6, -13.6, 2.4], [-5.0, 0.8, 6.5]] },
    pilon_e: { nombre: 'Pilón de estribor', caja: [[5.0, -13.6, 2.4], [6.6, 0.8, 6.5]] },
    gondola_b: { nombre: 'Góndola de babor', caja: [[-12.9, -17.0, 1.6], [-5.9, 2.4, 7.4]] },
    gondola_e: { nombre: 'Góndola de estribor', caja: [[5.9, -17.0, 1.6], [12.9, 2.4, 7.4]] },
};

// El AIRE: el hueco por donde se camina en cada sala, ya separado de paredes,
// suelo y techo lo que ocupa una canaleta. Un cable no puede cruzarlo: los
// recorridos van por dentro de paredes, suelos y techos (ver index.js,
// `encauza`) y el banco mide lo que queda al aire.
const AIRE = [
    { sala: 'bodega', caja: [[-3.5, -16.9, 1.8], [3.5, -4.35, 6.6]] },
    { sala: 'habitaculo', caja: [[-2.9, -3.3, 1.8], [2.9, 4.0, 4.4]] },
    { sala: 'cuello', caja: [[-1.2, 4.4, 2.4], [1.2, 8.9, 5.0]] },
    { sala: 'cabina', caja: [[-1.6, 9.5, 2.7], [1.6, 16.5, 5.4]] },
];

// Las SALAS enteras, de pared a pared y de suelo a techo. Entre dos caminos
// que cruzan el mismo aire, el cable va por el que menos pisa la sala: por
// dentro del tabique y no pegado a el por fuera.
const SALAS = [
    { sala: 'bodega', caja: [[-3.9, -17.2, 1.45], [3.9, -3.75, 7.8]] },
    { sala: 'habitaculo', caja: [[-3.225, -3.45, 1.45], [3.225, 4.0, 4.675]] },
    { sala: 'cuello', caja: [[-2.0, 4.2, 2.1], [2.0, 9.1, 5.5]] },
    { sala: 'cabina', caja: [[-2.0, 9.3, 2.35], [2.0, 17.5, 5.8]] },
];

// Las secciones del casco (CASCO en el generador): en cada y, una superelipse
// centrada en z, con su semiancho, alto arriba, alto abajo y exponente. Entre
// dos secciones se interpola. Ninguna pieza de dentro la cruza.
const CASCO = {
    secciones: [
        // y, ancho, arriba, abajo, z, n
        [5.2, 2.6, 2.4, 2.3, 3.8, 3.0],
        [4.3, 3.6, 3.1, 2.9, 4.1, 3.8],
        [3.2, 4.7, 3.75, 3.3, 4.35, 4.8],
        [2.2, 5.0, 3.95, 3.4, 4.4, 5.2],
        [-14.8, 5.0, 3.95, 3.4, 4.4, 5.2],
        [-16.6, 4.95, 3.9, 3.35, 4.4, 5.0],
        [-17.4, 4.8, 3.75, 3.2, 4.4, 4.8],
    ],
};

// La altura del suelo que se pisa en cada sala. Lo que va debajo (en la canaleta
// de 45 cm del habitaculo y la bodega) no puede asomar por encima.
const SUELOS = { habitaculo: 1.45, bodega: 1.45, cuello: 2.1, cabina: 2.35 };

// El piso tecnico de rejilla de las dos bahias (de la pared del habitaculo a donde
// el casco ya sube por encima), con su cara de arriba a 1,8: ahi se apoyan el
// reactor, las baterias, los reles de proa, el convertidor y el soporte vital.
const PISO_BAHIAS = { z: 1.8, x: [3.375, 4.7], y: [-3.4, 4.0] };

// Centro de masas aproximado: casi todo el peso esta en la bodega y en las
// gondolas. Los brazos de palanca de los racimos de maniobra salen de aqui.
const CENTRO_MASAS = [0, -3.0, 4.3];

// --- Pasos con nombre por donde van los cables ---
const PASOS = {
    // Mamparo entre habitaculo y bodega (y = -3,6): pasamuros altos y bajos.
    mamparo_b_alto: [-2.6, -3.6, 6.9], mamparo_e_alto: [2.6, -3.6, 6.9],
    mamparo_b_bajo: [-2.6, -3.6, 1.25], mamparo_e_bajo: [2.6, -3.6, 1.25],
    // Las tuberias que ya cuelgan del techo de la bodega (x = ±2,6, z = 7,2).
    techo_b_proa: [-2.6, -4.2, 7.2], techo_b_medio: [-2.6, -10.4, 7.2], techo_b_popa: [-2.6, -16.6, 7.2],
    techo_e_proa: [2.6, -4.2, 7.2], techo_e_medio: [2.6, -10.4, 7.2], techo_e_popa: [2.6, -16.6, 7.2],
    techo_cruce_popa: [0, -16.8, 7.2],
    // Detras de los registros de pared de la bodega, abajo (x = ±4,45).
    pared_b_proa: [-4.45, -4.6, 2.0], pared_b_popa: [-4.45, -16.0, 2.0],
    pared_e_proa: [4.45, -4.6, 2.0], pared_e_popa: [4.45, -16.0, 2.0],
    // Bajo el suelo de la bodega (entre el suelo, a 1,45, y la panza, a 1,0).
    panza_bodega_proa: [0, -4.5, 1.15], panza_bodega_medio: [0, -9.0, 1.15], panza_bodega_popa: [0, -15.5, 1.15],
    // Habitaculo: bandejas del techo y bajo el suelo.
    // Las bandejas del techo del habitaculo van DENTRO de la placa del techo
    // (de 4,675 a 4,825): por debajo se verian.
    hab_techo_b: [-2.4, 0.0, 4.75], hab_techo_e: [2.4, 0.0, 4.75],
    hab_suelo_centro: [0, -1.0, 1.15], hab_suelo_proa: [0, 2.9, 1.15],
    // Detras del cuadro, en la pared del habitaculo: la salida de arriba (al
    // techo) y la de abajo (bajo el suelo).
    cuadro_alto: [3.3, 0.5, 4.4], cuadro_bajo: [3.3, 0.5, 1.3],
    // Pasamuros de las bahias tecnicas, junto al mamparo.
    bahia_e_alto: [3.3, -3.2, 4.4], bahia_e_bajo: [3.3, -3.2, 1.3],
    bahia_b_alto: [-3.3, 3.4, 4.4], bahia_b_bajo: [-3.3, 2.0, 1.3],
    // Cuello: bandeja del techo y canaleta del suelo.
    cuello_suelo_popa: [-0.7, 4.6, 1.8], cuello_suelo_proa: [-0.7, 8.8, 1.8],
    cabina_suelo: [0, 11.5, 1.9],
    // Montante dentro del mamparo de la cabina (y = 9,2, a estribor de la
    // puerta): sube de bajo el suelo a por encima del techo, hacia los sensores.
    cabina_mamparo_bajo: [1.6, 9.2, 1.9], cabina_mamparo_alto: [1.6, 9.2, 6.0],
    // Pasacascos hacia los pilones, y los dos conductos que ya tiene cada
    // pilon: el inferior (z = 3,0) lleva potencia y datos; el superior
    // (z = 5,9), refrigerante y combustible.
    pasacasco_b_inf: [-5.0, -4.2, 3.0], pasacasco_b_sup: [-5.0, -4.2, 5.9], pasacasco_b_popa: [-5.0, -12.0, 5.9],
    pasacasco_e_inf: [5.0, -4.2, 3.0], pasacasco_e_sup: [5.0, -4.2, 5.9], pasacasco_e_popa: [5.0, -12.0, 5.9],
    pilon_b_inf_proa: [-6.0, -3.0, 3.0], pilon_b_inf_popa: [-6.0, -13.0, 3.0],
    pilon_b_sup_proa: [-6.0, -3.0, 5.9], pilon_b_sup_popa: [-6.0, -13.0, 5.9],
    pilon_e_inf_proa: [6.0, -3.0, 3.0], pilon_e_inf_popa: [6.0, -13.0, 3.0],
    pilon_e_sup_proa: [6.0, -3.0, 5.9], pilon_e_sup_popa: [6.0, -13.0, 5.9],
    // Dentro de las gondolas.
    gondola_b_proa: [-9.4, -1.0, 4.35], gondola_b_medio: [-9.4, -7.0, 4.35], gondola_b_popa: [-9.4, -12.4, 4.35],
    gondola_e_proa: [9.4, -1.0, 4.35], gondola_e_medio: [9.4, -7.0, 4.35], gondola_e_popa: [9.4, -12.4, 4.35],
};

// --- Las piezas ---
//
// `acceso`: desde donde se llega a ella y por donde (la fase 3 pone ahi el
// registro que se abre). `modulo`: el modulo de modulos.js que la mejora.
// `requiereModulo`: solo existe si se ha comprado ese modulo.
const P = [];
const pieza = (id, tipo, nombre, pos, zona, acceso, extra = {}) =>
    P.push(Object.assign({ id, tipo, nombre, pos, zona, acceso }, extra));

const LADOS = [
    { s: -1, l: 'b', nom: 'babor' },
    { s: 1, l: 'e', nom: 'estribor' },
];

// ---- Energia y distribucion ----
// Sobre su bancada, con la base a 1,8: el casco se curva por abajo (a x = 4,7 el
// fondo ya esta a 1,75) y una base mas baja se meteria en el.
pieza('reactor', 'reactor', 'Reactor', [4.05, -1.6, 2.65], 'habitaculo',
    { desde: 'exterior', por: 'Escotilla de servicio de estribor (la de delante)', punto: [5.6, -2.5, 4.6] });
// Bahia de babor, de popa a proa: reles de proa, la puerta lateral, baterias. Mas a
// proa el casco ya se estrecha y no caben.
pieza('bateria', 'bateria', 'Baterías de servicio', [-4.15, 1.4, 2.4], 'habitaculo',
    { desde: 'habitaculo', por: 'Panel entre la litera de proa y las taquillas', punto: [-2.3, 1.6, 2.4] });
pieza('convertidor', 'convertidor', 'Convertidor de servicio', [4.15, 0.0, 2.05], 'habitaculo',
    { desde: 'exterior', por: 'Bahía técnica de estribor, desde la escotilla de servicio', punto: [5.6, -2.5, 4.6] });
// El cuadro, en el habitaculo: pared de estribor, entre la cocina y el aseo,
// de espaldas a la bahia del reactor y el convertidor (cables cortisimos) y
// mirando a la sala. En la bodega quitaba sitio al compartimento frigorifico
// y la carga lo tapaba. `giro`: grados sobre Z; 0 es el frente hacia -Y.
pieza('cuadro', 'cuadro', 'Cuadro principal', [2.975, 0.525, 2.5], 'habitaculo',
    { desde: 'habitaculo', por: 'Pared de estribor, entre la cocina y el aseo', punto: [2.0, 0.525, 2.4] }, { giro: -90 });
pieza('condensador', 'condensador', 'Supercondensadores', [4.45, -6.45, 3.4], 'bodega',
    { desde: 'bodega', por: 'Registros de pared E-5 y E-6', punto: [3.2, -6.45, 2.4] });
// En la bahia de babor, entre la puerta lateral y las baterias: bajo el suelo del
// habitaculo solo hay 45 cm y la caja mide 1,1.
pieza('rele_proa', 'rele', 'Relés de proa', [-4.15, -2.6, 2.35], 'habitaculo',
    { desde: 'habitaculo', por: 'Panel bajo la litera de popa', punto: [-2.3, -2.6, 1.8] });
pieza('rele_popa', 'rele', 'Relés de popa', [-4.35, -15.4, 2.65], 'bodega',
    { desde: 'bodega', por: 'Registro de pared B-1, abajo', punto: [-3.2, -15.2, 2.0] });
for (const { s, l, nom } of LADOS) {
    pieza(`rele_g${l}`, 'rele', `Relés de la góndola de ${nom}`, [s * 5.95, -7.0, 4.4], `pilon_${l}`,
        { desde: 'exterior', por: `Caja central del pilón de ${nom}`, punto: [s * 5.95, -7.0, 2.0] });
}

// ---- Avionica ----
pieza('fcc_a', 'ordenador_vuelo', 'Ordenador de vuelo · canal A', [-0.8, 11.6, 1.9], 'cabina',
    { desde: 'cabina', por: 'Trampilla del suelo a la izquierda del asiento', punto: [-0.8, 12.4, 2.4] });
// Encima de las baterias, sobre su tapa.
pieza('fcc_b', 'ordenador_vuelo', 'Ordenador de vuelo · canal B', [-4.15, 1.4, 3.21], 'habitaculo',
    { desde: 'habitaculo', por: 'Panel alto detrás de las taquillas', punto: [-2.3, 3.6, 2.4] });
pieza('imu', 'imu', 'Unidad inercial', [0.4, -1.4, 1.15], 'habitaculo',
    { desde: 'habitaculo', por: 'Trampilla del suelo frente a la cocina', punto: [0.9, -1.0, 1.5] });
pieza('nodo_proa', 'nodo_datos', 'Nodo de proa', [0.6, 2.9, 1.15], 'habitaculo',
    { desde: 'habitaculo', por: 'Trampilla del suelo al pie de los escalones', punto: [0.6, 2.9, 2.0] });
pieza('nodo_popa', 'nodo_datos', 'Nodo de popa', [-4.45, -15.9, 3.4], 'bodega',
    { desde: 'bodega', por: 'Registro de pared B-1', punto: [-3.2, -15.9, 2.4] });
for (const { s, l, nom } of LADOS) {
    pieza(`nodo_g${l}`, 'nodo_datos', `Nodo de la góndola de ${nom}`, [s * 5.95, -4.5, 4.4], `pilon_${l}`,
        { desde: 'exterior', por: `Caja delantera del pilón de ${nom}`, punto: [s * 5.95, -4.5, 2.0] });
}
pieza('consola', 'consola', 'Aviónica de cabina', [0, 14.55, 2.75], 'cabina',
    { desde: 'cabina', por: 'Tapa trasera del pedestal', punto: [0, 13.9, 2.9] });
pieza('sensores', 'sensores', 'Sensores de proa', [0, 11.0, 6.0], 'cabina',
    { desde: 'exterior', por: 'La cúpula dorsal del morro', punto: [0, 11.0, 6.4] });
pieza('radar_popa', 'radar_popa', 'Radar de popa', [2.6, -15.8, 8.2], 'lomo',
    { desde: 'exterior', por: 'El radomo del lomo, a estribor', punto: [2.6, -15.0, 8.6] });
pieza('comunicaciones', 'comunicaciones', 'Comunicaciones', [-3.6, -15.5, 8.4], 'lomo',
    { desde: 'exterior', por: 'Base de la antena de babor', punto: [-3.0, -15.0, 8.6] });

// ---- Propulsion ----
// Numerados de izquierda a derecha mirando desde la cabina: 1 y 2 en babor
// (exterior, interior), 3 y 4 en estribor (interior, exterior).
const MOTORES = [
    { id: 'motor_1', l: 'b', x: -10.92, nombre: 'Motor 1 · babor exterior' },
    { id: 'motor_2', l: 'b', x: -7.88, nombre: 'Motor 2 · babor interior' },
    { id: 'motor_3', l: 'e', x: 7.88, nombre: 'Motor 3 · estribor interior' },
    { id: 'motor_4', l: 'e', x: 10.92, nombre: 'Motor 4 · estribor exterior' },
];
for (const m of MOTORES) {
    pieza(m.id, 'motor_plasma', m.nombre, [m.x, -14.9, 4.55], `gondola_${m.l}`,
        { desde: 'exterior', por: 'Carenado de popa de la góndola', punto: [m.x, -17.6, 2.0] },
        { modulo: 'motor', toberas: [[0, 1, 0]] });
}

// Racimos de maniobra: ocho en el casco (las toberas azules de los
// costados) y ocho en las gondolas. Cada racimo empuja hacia dentro con su
// tobera lateral y hacia arriba o hacia abajo con la vertical; los de proa
// de las gondolas tienen ademas una tobera que frena, y los de popa del
// casco una que empuja hacia delante. `toberas` son las direcciones de la
// FUERZA sobre la nave, no hacia donde apunta la tobera.
const RACIMOS = [];
for (const { s, l, nom } of LADOS) {
    for (const [y, z, donde, alto] of [[3.5, 7.4, 'proa', true], [3.5, 1.5, 'proa', false],
        [-16.5, 7.6, 'popa', true], [-16.5, 1.3, 'popa', false]]) {
        const toberas = [[-s, 0, 0], [0, 0, alto ? -1 : 1]];
        if (donde === 'popa') toberas.push([0, 1, 0]);
        RACIMOS.push({ id: `rcs_casco_${l}_${donde}_${alto ? 'alto' : 'bajo'}`, casco: true, l, donde,
            nombre: `Maniobra · casco ${nom} ${donde} ${alto ? 'alta' : 'baja'}`,
            pos: [s * 5.05, y, z], zona: `costado_${l}`, toberas });
    }
    for (const [y, z, donde, alto] of [[1.0, 6.7, 'proa', true], [1.0, 2.0, 'proa', false],
        [-13.0, 6.8, 'popa', true], [-13.0, 1.9, 'popa', false]]) {
        const toberas = [[-s, 0, 0], [0, 0, alto ? -1 : 1]];
        if (donde === 'proa') toberas.push([0, -1, 0]);
        RACIMOS.push({ id: `rcs_gondola_${l}_${donde}_${alto ? 'alto' : 'bajo'}`, casco: false, l, donde,
            nombre: `Maniobra · góndola ${nom} ${donde} ${alto ? 'alta' : 'baja'}`,
            pos: [s * 12.6, y, z], zona: `gondola_${l}`, toberas });
    }
}
for (const r of RACIMOS) {
    pieza(r.id, 'rcs', r.nombre, r.pos, r.zona,
        { desde: 'exterior', por: 'Tapa del racimo, desde fuera', punto: [r.pos[0] * 1.06, r.pos[1], Math.max(1.8, r.pos[2] - 1.0)] },
        { toberas: r.toberas });
}
pieza('curvatura', 'curvatura', 'Impulsor de curvatura', [-4.45, -12.75, 3.6], 'bodega',
    { desde: 'bodega', por: 'Registros de pared B-2 y B-3', punto: [-3.2, -12.75, 2.4] });
pieza('salto', 'salto', 'Impulsor de salto', [4.45, -12.75, 3.6], 'bodega',
    { desde: 'bodega', por: 'Registros de pared E-2 y E-3', punto: [3.2, -12.75, 2.4] });

// ---- Termica ----
pieza('colector_frio', 'colector_frio', 'Colector de refrigerante', [0, -15.6, 7.3], 'bodega',
    { desde: 'bodega', por: 'Techo de la bodega, sobre la rampa (con escalera)', punto: [0, -15.0, 1.6] });
for (const { s, l, nom } of LADOS) {
    const ab = l === 'b' ? 'A' : 'B';
    pieza(`bomba_frio_${l}`, 'bomba_refrigerante', `Bomba de refrigerante ${ab}`, [s * 2.6, -16.0, 6.8], 'bodega',
        { desde: 'bodega', por: `Techo de la bodega, popa ${nom} (escalera desde el pasillo)`, punto: [s * 0.6, -16.0, 1.6] });
    pieza(`radiador_${l}`, 'radiador', `Radiador de ${nom}`, [s * 9.4, -5.5, 7.05], `gondola_${l}`,
        { desde: 'exterior', por: `Lomo de la góndola de ${nom}`, punto: [s * 9.4, -5.5, 7.4] });
}

// ---- Combustible ----
for (const { s, l, nom } of LADOS) {
    pieza(`deposito_${l}`, 'deposito', `Depósito de ${nom}`, [s * 9.4, -5.0, 4.35], `gondola_${l}`,
        { desde: 'exterior', por: `Compuerta lateral de la góndola de ${nom}`, punto: [s * 12.9, -5.0, 2.0] },
        { modulo: 'deposito' });
    pieza(`bomba_comb_${l}`, 'bomba_combustible', `Bomba de combustible de ${nom}`, [s * 5.95, -9.2, 4.4], `pilon_${l}`,
        { desde: 'exterior', por: `Caja trasera del pilón de ${nom}`, punto: [s * 5.95, -9.2, 2.0] });
}

// ---- Defensa ----
pieza('escudo_gen', 'generador_escudo', 'Generador de escudo', [-4.45, -8.55, 3.4], 'bodega',
    { desde: 'bodega', por: 'Registros de pared B-4 y B-5', punto: [-3.2, -8.55, 2.4] }, { modulo: 'escudo' });
pieza('emisor_dorsal', 'emisor_escudo', 'Emisor dorsal', [0, -4.0, 8.75], 'lomo',
    { desde: 'exterior', por: 'Lomo, delante de la coraza', punto: [0, -4.6, 8.9] });
pieza('emisor_ventral', 'emisor_escudo', 'Emisor ventral', [0, 1.5, 1.0], 'panza',
    { desde: 'exterior', por: 'Panza, bajo el habitáculo', punto: [0, 1.5, 0.2] });

// ---- Armas ----
for (const { s, l, nom } of LADOS) {
    pieza(`canon_${l}`, 'canon', `Cañón de ${nom}`, [s * 4.05, 6.85, 3.45], 'torretas_cuello',
        { desde: 'exterior', por: `Cubo naranja de la torreta de ${nom}`, punto: [s * 4.6, 5.6, 2.0] });
}
pieza('torreta', 'torreta', 'Torreta dorsal', [0, -12.4, 8.5], 'lomo',
    { desde: 'bodega', por: 'Escotilla del techo de la bodega', punto: [0, -12.4, 1.6] });
pieza('lanzador', 'lanzador', 'Lanzador de misiles', [0, -13.0, 1.05], 'panza',
    { desde: 'exterior', por: 'Compuerta de popa de la panza', punto: [0, -13.0, 0.2] });
pieza('drones', 'drones', 'Drones de minería', [0, -8.0, 1.22], 'panza',
    { desde: 'exterior', por: 'Compuerta central de la panza', punto: [0, -8.0, 0.2] }, { modulo: 'laser' });

// ---- Vida y utilidad ----
pieza('soporte_vital', 'soporte_vital', 'Soporte vital', [4.05, 1.2, 2.7], 'habitaculo',
    { desde: 'habitaculo', por: 'Panel del aseo, junto al lavabo', punto: [2.6, 1.8, 2.4] });
// Tras el registro E-4: el E-1, junto a la rampa, lo tapa la refineria.
pieza('hidraulica', 'hidraulica', 'Grupo hidráulico', [4.4, -9.6, 2.9], 'bodega',
    { desde: 'bodega', por: 'Registro de pared E-4', punto: [3.2, -9.6, 2.4] });

// ---- Modulos ----
pieza('colector', 'colector', 'Colector de agua', [0, -3.0, 1.05], 'panza',
    { desde: 'exterior', por: 'Compuerta de proa de la panza', punto: [0, -3.0, 0.2] }, { requiereModulo: 'colector' });
pieza('red_arrastre', 'red_arrastre', 'Cabrestante de la red', [0, -16.4, 1.22], 'panza',
    { desde: 'exterior', por: 'Panza de popa, entre las franjas de aviso', punto: [0, -16.4, 0.2] }, { requiereModulo: 'red' });
pieza('sifon', 'sifon', 'Sifón de gas', [0, -6.5, 8.8], 'lomo',
    { desde: 'exterior', por: 'Lomo, sobre la coraza', punto: [0, -6.5, 9.2] }, { requiereModulo: 'sifon' });
pieza('frigorifico', 'frigorifico', 'Compresor frigorífico', [0, -10.0, 7.4], 'bodega',
    { desde: 'bodega', por: 'Techo de la bodega, en el centro', punto: [0, -10.0, 1.6] }, { requiereModulo: 'frio' });
pieza('contencion', 'contencion', 'Contención de bodega', [0, -14.6, 7.4], 'bodega',
    { desde: 'bodega', por: 'Techo de la bodega, popa', punto: [0, -14.6, 1.6] }, { requiereModulo: 'contencion' });
// Fase 5: el radiador dorsal, tendido sobre el lomo entre el sifon y la torreta.
pieza('radiador_dorsal', 'radiador_lomo', 'Radiador dorsal', [0, -9.3, 8.7], 'lomo',
    { desde: 'exterior', por: 'Lomo, entre el sifón y la torreta', punto: [0, -9.4, 9.2] }, { requiereModulo: 'radiador_dorsal' });

// --- Las lineas ---
//
// a y b son 'pieza.puerto'; `por`, los pasos intermedios. El recorrido
// completo es pos(a) -> pasos -> pos(b).
const L = [];
const linea = (red, a, b, por = [], extra = {}) => {
    const id = `${a}~${b}`;
    L.push(Object.assign({ id, red, a, b, por }, extra));
};
const deModulo = (m) => ({ requiereModulo: m });

// ---- Potencia (bus primario) ----
// Dos alimentaciones del cuadro por caminos distintos: una por arriba y
// otra por el suelo. Un solo impacto no se lleva las dos.
linea('potencia', 'reactor.bus_a', 'cuadro.ent_a', ['cuadro_alto'], { nombre: 'Alimentación A del cuadro' });
linea('potencia', 'reactor.bus_b', 'cuadro.ent_b', ['cuadro_bajo'], { nombre: 'Alimentación B del cuadro' });
linea('potencia', 'cuadro.barras', 'convertidor.ent', ['cuadro_bajo']);
linea('potencia', 'cuadro.barras', 'condensador.ent', ['cuadro_bajo', 'bahia_e_bajo', 'pared_e_proa']);
linea('potencia', 'cuadro.barras', 'escudo_gen.pot', ['cuadro_bajo', 'hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa']);
linea('potencia', 'cuadro.barras', 'curvatura.pot', ['cuadro_bajo', 'hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa']);
linea('potencia', 'cuadro.barras', 'salto.pot', ['cuadro_bajo', 'bahia_e_bajo', 'pared_e_proa']);
linea('potencia', 'cuadro.barras', 'rele_gb.ent', ['cuadro_bajo', 'hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa', 'pasacasco_b_inf', 'pilon_b_inf_proa']);
linea('potencia', 'cuadro.barras', 'rele_ge.ent', ['cuadro_bajo', 'bahia_e_bajo', 'pared_e_proa', 'pasacasco_e_inf', 'pilon_e_inf_proa']);
linea('potencia', 'cuadro.barras', 'rele_proa.ent', ['cuadro_bajo', 'hab_suelo_proa']);
linea('potencia', 'cuadro.barras', 'rele_popa.ent', ['cuadro_bajo', 'hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa', 'pared_b_popa']);
// Fase 5: segunda alimentacion de las gondolas, desde los reles de popa y
// entrando al pilon por popa (la primera entra por proa).
linea('potencia', 'rele_popa.sal', 'rele_gb.ent', ['pared_b_popa', 'pasacasco_b_popa', 'pilon_b_inf_popa'],
    Object.assign({ nombre: 'Segunda alimentación de la góndola de babor' }, deModulo('alimentacion_doble')));
linea('potencia', 'rele_popa.sal', 'rele_ge.ent', ['panza_bodega_popa', 'pared_e_popa', 'pasacasco_e_popa', 'pilon_e_inf_popa'],
    Object.assign({ nombre: 'Segunda alimentación de la góndola de estribor' }, deModulo('alimentacion_doble')));
linea('potencia', 'cuadro.barras', 'colector.pot', ['cuadro_bajo', 'hab_suelo_centro'], deModulo('colector'));
linea('potencia', 'cuadro.barras', 'sifon.pot', ['cuadro_alto', 'hab_techo_e', 'mamparo_e_alto', 'techo_e_proa'], deModulo('sifon'));
// Lo que bebe del condensador: las armas y los drones.
linea('potencia', 'condensador.sal', 'canon_b.pot', ['pared_e_proa', 'mamparo_e_bajo', 'hab_suelo_centro', 'hab_suelo_proa', 'cuello_suelo_popa']);
linea('potencia', 'condensador.sal', 'canon_e.pot', ['pared_e_proa', 'mamparo_e_bajo', 'hab_suelo_centro', 'hab_suelo_proa', 'cuello_suelo_popa']);
linea('potencia', 'condensador.sal', 'torreta.pot', ['pared_e_proa', 'techo_e_proa', 'techo_e_medio']);
linea('potencia', 'condensador.sal', 'lanzador.pot', ['pared_e_proa', 'panza_bodega_proa', 'panza_bodega_medio']);
linea('potencia', 'condensador.sal', 'drones.pot', ['pared_e_proa', 'panza_bodega_proa']);
// Del generador de escudo a sus emisores (guias de campo).
linea('potencia', 'escudo_gen.sal', 'emisor_dorsal.pot', ['techo_b_medio', 'techo_b_proa']);
linea('potencia', 'escudo_gen.sal', 'emisor_ventral.pot', ['pared_b_proa', 'mamparo_b_bajo', 'hab_suelo_centro']);
// Cajas de reles de gondola: sus dos motores y sus cuatro racimos.
for (const { l } of LADOS) {
    for (const m of MOTORES.filter((x) => x.l === l)) {
        linea('potencia', `rele_g${l}.sal`, `${m.id}.pot`, [`pilon_${l}_inf_popa`, `gondola_${l}_popa`]);
    }
    for (const r of RACIMOS.filter((x) => !x.casco && x.l === l)) {
        linea('potencia', `rele_g${l}.sal`, `${r.id}.pot`, r.donde === 'proa'
            ? [`pilon_${l}_inf_proa`, `gondola_${l}_proa`] : [`pilon_${l}_inf_popa`, `gondola_${l}_popa`]);
    }
}
// Racimos del casco: los de proa desde los reles de proa, los de popa desde
// los de popa.
for (const r of RACIMOS.filter((x) => x.casco)) {
    if (r.donde === 'proa') linea('potencia', `rele_proa.sal`, `${r.id}.pot`, ['hab_suelo_proa']);
    else linea('potencia', `rele_popa.sal`, `${r.id}.pot`, r.l === 'b' ? ['pared_b_popa'] : ['panza_bodega_popa', 'pared_e_popa']);
}
linea('potencia', 'rele_popa.sal', 'hidraulica.pot', ['pared_b_popa', 'panza_bodega_popa', 'pared_e_popa']);
linea('potencia', 'rele_popa.sal', 'red_arrastre.pot', ['pared_b_popa', 'panza_bodega_popa'], deModulo('red'));
linea('potencia', 'rele_popa.sal', 'frigorifico.pot', ['pared_b_popa', 'techo_b_popa', 'techo_b_medio'], deModulo('frio'));

// ---- Auxiliar (servicio, 28 V) ----
linea('auxiliar', 'convertidor.sal', 'cuadro.serv', ['cuadro_bajo']);
linea('auxiliar', 'bateria.sal', 'cuadro.serv', ['bahia_b_bajo', 'hab_suelo_centro', 'cuadro_bajo']);
linea('auxiliar', 'cuadro.serv', 'reactor.arranque', ['cuadro_bajo', 'bahia_e_bajo']);
linea('auxiliar', 'cuadro.serv', 'nodo_proa.serv', ['cuadro_bajo', 'hab_suelo_proa']);
linea('auxiliar', 'cuadro.serv', 'nodo_popa.serv', ['cuadro_bajo', 'hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa', 'pared_b_popa']);
linea('auxiliar', 'cuadro.serv', 'nodo_gb.serv', ['cuadro_bajo', 'hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa', 'pasacasco_b_inf', 'pilon_b_inf_proa']);
linea('auxiliar', 'cuadro.serv', 'nodo_ge.serv', ['cuadro_bajo', 'bahia_e_bajo', 'pared_e_proa', 'pasacasco_e_inf', 'pilon_e_inf_proa']);
linea('auxiliar', 'cuadro.serv', 'fcc_b.serv', ['cuadro_alto', 'hab_techo_e', 'hab_techo_b', 'bahia_b_alto']);
linea('auxiliar', 'cuadro.serv', 'soporte_vital.serv', ['cuadro_alto']);
linea('auxiliar', 'cuadro.serv', 'bomba_frio_b.serv', ['cuadro_alto', 'hab_techo_e', 'mamparo_e_alto', 'mamparo_b_alto', 'techo_b_proa', 'techo_b_popa']);
linea('auxiliar', 'cuadro.serv', 'bomba_frio_e.serv', ['cuadro_alto', 'hab_techo_e', 'mamparo_e_alto', 'techo_e_proa', 'techo_e_popa']);
linea('auxiliar', 'nodo_proa.serv', 'fcc_a.serv', ['hab_suelo_proa', 'cuello_suelo_popa', 'cuello_suelo_proa', 'cabina_suelo']);
linea('auxiliar', 'nodo_proa.serv', 'imu.serv', ['hab_suelo_centro']);
linea('auxiliar', 'nodo_proa.serv', 'consola.serv', ['hab_suelo_proa', 'cuello_suelo_popa', 'cuello_suelo_proa', 'cabina_suelo']);
linea('auxiliar', 'nodo_proa.serv', 'sensores.serv', ['hab_suelo_proa', 'cuello_suelo_popa', 'cuello_suelo_proa', 'cabina_mamparo_bajo', 'cabina_mamparo_alto']);
linea('auxiliar', 'nodo_proa.serv', 'rele_proa.serv', []);
linea('auxiliar', 'nodo_popa.serv', 'radar_popa.serv', ['techo_b_popa', 'techo_cruce_popa']);
linea('auxiliar', 'nodo_popa.serv', 'comunicaciones.serv', ['techo_b_popa']);
linea('auxiliar', 'nodo_popa.serv', 'rele_popa.serv', []);
linea('auxiliar', 'nodo_popa.serv', 'contencion.serv', ['techo_b_popa'], deModulo('contencion'));
for (const { l } of LADOS) {
    linea('auxiliar', `nodo_g${l}.serv`, `rele_g${l}.serv`, []);
    linea('auxiliar', `nodo_g${l}.serv`, `bomba_comb_${l}.serv`, [`pilon_${l}_inf_popa`]);
}

// ---- Datos ----
// Estrella alrededor del nodo de proa, con el canal B entrando por popa.
linea('datos', 'fcc_a.datos', 'nodo_proa.datos', ['cabina_suelo', 'cuello_suelo_proa', 'cuello_suelo_popa', 'hab_suelo_proa'], { nombre: 'Canal A al nodo de proa' });
linea('datos', 'fcc_b.datos', 'nodo_popa.datos', ['bahia_b_alto', 'hab_techo_b', 'mamparo_b_alto', 'techo_b_proa', 'techo_b_popa'], { nombre: 'Canal B al nodo de popa' });
linea('datos', 'nodo_proa.datos', 'nodo_popa.datos', ['hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa', 'pared_b_popa'], { nombre: 'Troncal proa-popa' });
linea('datos', 'nodo_proa.datos', 'nodo_gb.datos', ['hab_suelo_centro', 'mamparo_b_bajo', 'pared_b_proa', 'pasacasco_b_inf', 'pilon_b_inf_proa']);
linea('datos', 'nodo_proa.datos', 'nodo_ge.datos', ['hab_suelo_centro', 'mamparo_e_bajo', 'pared_e_proa', 'pasacasco_e_inf', 'pilon_e_inf_proa']);
linea('datos', 'imu.datos', 'nodo_proa.datos', ['hab_suelo_centro']);
linea('datos', 'imu.datos', 'fcc_b.datos', ['hab_suelo_centro', 'bahia_b_bajo']);
linea('datos', 'consola.datos', 'fcc_a.datos', ['cabina_suelo']);
linea('datos', 'consola.datos', 'nodo_proa.datos', ['cabina_suelo', 'cuello_suelo_proa', 'cuello_suelo_popa', 'hab_suelo_proa']);
linea('datos', 'reactor.ctl', 'nodo_proa.datos', ['bahia_e_bajo', 'hab_suelo_centro', 'hab_suelo_proa']);
linea('datos', 'cuadro.ctl', 'nodo_proa.datos', ['cuadro_bajo', 'hab_suelo_proa']);
for (const id of ['canon_b', 'canon_e']) linea('datos', 'nodo_proa.datos', `${id}.datos`, ['hab_suelo_proa', 'cuello_suelo_popa']);
linea('datos', 'nodo_proa.datos', 'sensores.datos', ['hab_suelo_proa', 'cuello_suelo_popa', 'cuello_suelo_proa', 'cabina_mamparo_bajo', 'cabina_mamparo_alto']);
linea('datos', 'nodo_proa.datos', 'emisor_ventral.datos', ['hab_suelo_proa']);
linea('datos', 'nodo_proa.datos', 'colector.datos', ['hab_suelo_centro'], deModulo('colector'));
// Fase 5: el anillo de datos. De fabrica, estrella en el nodo de proa; con
// estas dos troncales el nodo de popa llega a las gondolas por el otro lado.
linea('datos', 'nodo_popa.datos', 'nodo_gb.datos', ['pared_b_popa', 'pasacasco_b_popa', 'pilon_b_sup_popa'],
    Object.assign({ nombre: 'Anillo de datos, babor' }, deModulo('anillo_datos')));
linea('datos', 'nodo_popa.datos', 'nodo_ge.datos', ['techo_b_popa', 'techo_cruce_popa', 'techo_e_popa', 'pasacasco_e_popa', 'pilon_e_sup_popa'],
    Object.assign({ nombre: 'Anillo de datos, estribor' }, deModulo('anillo_datos')));
for (const r of RACIMOS.filter((x) => x.casco && x.donde === 'proa')) linea('datos', 'nodo_proa.datos', `${r.id}.datos`, ['hab_suelo_proa']);
for (const r of RACIMOS.filter((x) => x.casco && x.donde === 'popa')) {
    linea('datos', 'nodo_popa.datos', `${r.id}.datos`, r.l === 'b' ? ['pared_b_popa'] : ['pared_b_popa', 'panza_bodega_popa', 'pared_e_popa']);
}
for (const id of ['torreta', 'radar_popa', 'comunicaciones', 'escudo_gen', 'emisor_dorsal', 'curvatura', 'salto', 'hidraulica', 'lanzador', 'drones']) {
    const por = {
        torreta: ['techo_b_popa', 'techo_b_medio'], radar_popa: ['techo_b_popa', 'techo_cruce_popa'],
        comunicaciones: ['techo_b_popa'], escudo_gen: ['pared_b_popa'], emisor_dorsal: ['techo_b_popa', 'techo_b_proa'],
        curvatura: ['pared_b_popa'], salto: ['pared_b_popa', 'panza_bodega_popa', 'pared_e_popa'],
        hidraulica: ['pared_b_popa', 'panza_bodega_popa', 'pared_e_popa'],
        lanzador: ['pared_b_popa', 'panza_bodega_popa'], drones: ['pared_b_popa', 'panza_bodega_popa', 'panza_bodega_medio'],
    }[id];
    linea('datos', 'nodo_popa.datos', `${id}.datos`, por);
}
for (const [id, m] of [['sifon', 'sifon'], ['frigorifico', 'frio'], ['contencion', 'contencion']]) {
    linea('datos', 'nodo_popa.datos', `${id}.datos`, ['techo_b_popa'], deModulo(m));
}
linea('datos', 'nodo_popa.datos', 'red_arrastre.datos', ['pared_b_popa', 'panza_bodega_popa'], deModulo('red'));
for (const { l } of LADOS) {
    for (const m of MOTORES.filter((x) => x.l === l)) linea('datos', `nodo_g${l}.datos`, `${m.id}.datos`, [`pilon_${l}_inf_popa`, `gondola_${l}_popa`]);
    for (const r of RACIMOS.filter((x) => !x.casco && x.l === l)) {
        linea('datos', `nodo_g${l}.datos`, `${r.id}.datos`, r.donde === 'proa'
            ? [`pilon_${l}_inf_proa`, `gondola_${l}_proa`] : [`pilon_${l}_inf_popa`, `gondola_${l}_popa`]);
    }
}

// ---- Refrigerante ----
// Las dos bombas empujan en el colector del techo de popa, y de el salen
// tres ramales: el de babor (curvatura, escudo y el radiador de babor con
// sus motores), el de estribor (salto y condensador) y la linea directa del
// reactor, que sigue al radiador de estribor y a sus motores. El reactor
// tiene linea propia a proposito: no puede depender de que siga entero lo
// que haya delante de el.
linea('refrigerante', 'bomba_frio_b.circ', 'colector_frio.circ', ['techo_b_popa', 'techo_cruce_popa']);
linea('refrigerante', 'bomba_frio_e.circ', 'colector_frio.circ', ['techo_e_popa', 'techo_cruce_popa']);
linea('refrigerante', 'colector_frio.circ', 'curvatura.frio', ['techo_cruce_popa', 'techo_b_popa'], { nombre: 'Ramal de babor' });
linea('refrigerante', 'curvatura.frio', 'escudo_gen.frio', []);
linea('refrigerante', 'escudo_gen.frio', 'radiador_b.circ', ['pared_b_proa', 'pasacasco_b_sup', 'pilon_b_sup_proa', 'gondola_b_proa']);
linea('refrigerante', 'colector_frio.circ', 'salto.frio', ['techo_cruce_popa', 'techo_e_popa'], { nombre: 'Ramal de estribor' });
linea('refrigerante', 'salto.frio', 'condensador.frio', []);
// El ramal de estribor vuelve por el reactor: salto, condensador y reactor
// quedan en anillo y cada uno tiene dos caminos hasta el colector.
linea('refrigerante', 'condensador.frio', 'reactor.frio', ['pared_e_proa', 'mamparo_e_bajo', 'bahia_e_bajo']);
linea('refrigerante', 'colector_frio.circ', 'reactor.frio', ['techo_cruce_popa', 'techo_e_popa', 'techo_e_proa', 'mamparo_e_alto', 'bahia_e_alto'], { nombre: 'Línea directa del reactor' });
linea('refrigerante', 'reactor.frio', 'radiador_e.circ', ['bahia_e_alto', 'pasacasco_e_sup', 'pilon_e_sup_proa', 'gondola_e_proa']);
for (const m of MOTORES) linea('refrigerante', `radiador_${m.l}.circ`, `${m.id}.frio`, [`gondola_${m.l}_medio`, `gondola_${m.l}_popa`]);
linea('refrigerante', 'escudo_gen.frio', 'sifon.frio', ['techo_b_medio'], deModulo('sifon'));
linea('refrigerante', 'colector_frio.circ', 'frigorifico.frio', ['techo_cruce_popa', 'techo_b_popa', 'techo_b_medio'], deModulo('frio'));
// Fase 5: el radiador dorsal, directo del colector (sube por el techo de la bodega).
linea('refrigerante', 'colector_frio.circ', 'radiador_dorsal.circ', ['techo_cruce_popa'],
    Object.assign({ nombre: 'Circuito del radiador dorsal' }, deModulo('radiador_dorsal')));

// ---- Combustible ----
for (const { l } of LADOS) {
    linea('combustible', `deposito_${l}.sal`, `bomba_comb_${l}.asp`, [`gondola_${l}_medio`]);
    for (const m of MOTORES.filter((x) => x.l === l)) {
        linea('combustible', `bomba_comb_${l}.imp`, `${m.id}.iny`, [`pilon_${l}_sup_popa`, `gondola_${l}_popa`]);
    }
    linea('combustible', `bomba_comb_${l}.imp`, 'salto.comb', [`pilon_${l}_sup_popa`, `pasacasco_${l}_popa`, `techo_${l}_medio`]);
    linea('combustible', 'colector.comb', `deposito_${l}.sal`, ['panza_bodega_proa', `pasacasco_${l}_inf`, `pilon_${l}_inf_proa`, `gondola_${l}_proa`], deModulo('colector'));
}

module.exports = {
    clase: 'scout',
    nombre: 'Cendal Laborer',
    ZONAS, AIRE, SALAS, CASCO, SUELOS, PISO_BAHIAS, CENTRO_MASAS, PASOS,
    PIEZAS: P,
    LINEAS: L,
};
