/**
 * ============================================================
 *  CATALOGO DE PIEZAS DE SISTEMAS
 *
 *  Las piezas que viven DENTRO de la nave y que la hacen funcionar: el
 *  reactor, el cuadro, los nodos de datos, las bombas, los motores. Esto
 *  es la FICHA de cada tipo; donde va cada una en la Freelancer y con que
 *  se conecta esta en plano_freelancer.js.
 *
 *  UNA PIEZA ES UNA FICHA COMPLETA, NO UN NOMBRE. El jugador las va a
 *  ver detras de un registro, las va a oir fallar y las va a reparar con
 *  las manos (fases 2 y 3), asi que cada una dice:
 *
 *    - quien la fabrica y como se llama el modelo (marcas inventadas);
 *    - que hace, en dos frases con caracter;
 *    - medidas y masa, para que el modelo 3D que se le haga quepa en su
 *      hueco del plano;
 *    - sus PUERTOS: que redes le entran y le salen, y cuales necesita de
 *      verdad (`si`), cuales solo le hacen rendir (`rendimiento`), cuales
 *      solo habilitan una funcion concreta (`funcion`) y cuales solo hacen
 *      falta para arrancar (`arranque`);
 *    - lo que consume, genera y calienta, en kW;
 *    - su PRIORIDAD en el cuadro: cuando no llega la energia, se cortan
 *      primero los numeros altos;
 *    - como se repara: herramienta, minutos y componentes del taller
 *      (taller.js: comp_placa, comp_bobina, comp_inyector, comp_celda,
 *      comp_filtro);
 *    - sus MODOS DE FALLO, cada uno con lo que se nota (`sintoma`) y lo que
 *      hace (`efecto`). La fase 2 elige uno al romperla; la IA de a bordo
 *      lee el sintoma.
 *
 *  Funciones puras sobre datos: ver tests/sistemas_nave.js.
 * ============================================================
 */

// --- Las redes ---
//
// Cinco redes fisicas. `fluido` decide como se propaga: la corriente y los
// datos solo cruzan una pieza que FUNCIONA (un rele sin servicio no cierra,
// un nodo apagado no repite); el liquido cruza cualquier pieza que siga
// ENTERA, funcione o no (el refrigerante pasa por la camisa de un reactor
// parado igual que por la de uno en marcha).
const REDES = {
    potencia: {
        id: 'potencia', nombre: 'Bus primario', detalle: '800 V CC',
        color: '#e5484d', fluido: false,
        calibre: 'Barra flexible de cobre, 2 × 120 mm², funda trenzada',
        reparacion: { herramienta: 'soldador', minutos: 4, componentes: { comp_bobina: 1 } },
    },
    auxiliar: {
        id: 'auxiliar', nombre: 'Red de servicio', detalle: '28 V CC',
        color: '#f5a524', fluido: false,
        calibre: 'Manguera de 4 hilos, 10 mm², con malla',
        reparacion: { herramienta: 'soldador', minutos: 2, componentes: { comp_bobina: 1 } },
    },
    datos: {
        id: 'datos', nombre: 'Bus de datos', detalle: 'fibra óptica doble',
        color: '#3e9bff', fluido: false,
        calibre: 'Fibra óptica doble, cubierta antirroedores (sí, también en el espacio)',
        reparacion: { herramienta: 'empalmadora', minutos: 3, componentes: { comp_filtro: 1 } },
    },
    refrigerante: {
        id: 'refrigerante', nombre: 'Circuito de refrigeración', detalle: 'glicol-agua, 6 bar',
        color: '#30c48d', fluido: true,
        calibre: 'Tubería doble de acero, ida y retorno, 32 mm',
        reparacion: { herramienta: 'kit_juntas', minutos: 5, componentes: { comp_placa: 1 } },
    },
    combustible: {
        id: 'combustible', nombre: 'Línea de combustible', detalle: 'deuterio líquido, 18 bar',
        color: '#b07cf7', fluido: true,
        calibre: 'Tubo criogénico de 20 mm con camisa de vacío',
        reparacion: { herramienta: 'kit_juntas', minutos: 6, componentes: { comp_placa: 1, comp_inyector: 1 } },
    },
};

// --- Las herramientas (fase 3: se llevan en la mochila) ---
const HERRAMIENTAS = {
    escaner: { id: 'escaner', nombre: 'Escáner de circuitos', uso: 'Señala qué tramo no conduce y qué pieza no responde.' },
    soldador: { id: 'soldador', nombre: 'Soldador de plasma', uso: 'Empalmes de potencia y servicio; bobinados.' },
    empalmadora: { id: 'empalmadora', nombre: 'Empalmadora de fibra', uso: 'Fusiona fibra óptica cortada.' },
    kit_juntas: { id: 'kit_juntas', nombre: 'Kit de juntas y abrazaderas', uso: 'Tuberías con fuga o reventadas.' },
    llave: { id: 'llave', nombre: 'Llave de par', uso: 'Anclajes, bridas y tapas de registro.' },
};

// --- Los fabricantes (inventados) ---
const FABRICANTES = {
    cendal: { nombre: 'Astilleros Cendal', de: 'el astillero de la Laborer; cuadros, hidráulica y todo lo que no quiso comprar fuera' },
    norvik: { nombre: 'Norvik Energía', de: 'reactores y baterías; famosa por no explotar casi nunca' },
    vesta: { nombre: 'Vesta Aviónica', de: 'ordenadores de vuelo, sensores y la manía de duplicarlo todo' },
    ibarra: { nombre: 'Ibarra-Lund Propulsión', de: 'motores de plasma, maniobra e impulsores' },
    aral: { nombre: 'Termodinámica Aral', de: 'bombas, radiadores y tuberías que aguantan el vacío' },
    baluarte: { nombre: 'Baluarte Defensa', de: 'generadores y emisores de escudo' },
    mirval: { nombre: 'Forja Mirval', de: 'armamento ligero para naves civiles con mala suerte' },
    corvo: { nombre: 'Corvo Industrial', de: 'equipo de trabajo: drones, tomas, cabrestantes, sifones' },
};

// Atajos para escribir los puertos sin ruido.
const sale = (red, extra = {}) => Object.assign({ red, sentido: 'sale' }, extra);
const entra = (red, necesita = 'si', extra = {}) => Object.assign({ red, sentido: 'entra', necesita }, extra);
const ambos = (red, necesita = 'si', extra = {}) => Object.assign({ red, sentido: 'ambos', necesita }, extra);
// Sin refrigeracion las piezas calientes se ponen en regimen de
// emergencia: siguen, pero al 60 %. La fase 2 lo cambiara por calor de
// verdad que sube con el tiempo.
const frio = (sin = 0.6) => ambos('refrigerante', 'rendimiento', { sin });

const CATALOGO = {
    // ================= ENERGIA =================
    reactor: {
        nombre: 'Reactor de fusión compacto', modelo: 'NV-F3 «Rescoldo»', fabricante: 'norvik', familia: 'energia',
        descripcion: 'Un toroide de confinamiento magnético del tamaño de un frigorífico. Da toda la potencia de la nave '
            + 'con una pastilla de combustible que dura años; lo que no perdona es quedarse sin refrigeración.',
        medidas: [1.3, 2.4, 1.7], masa: 2850,
        puertos: {
            bus_a: sale('potencia'), bus_b: sale('potencia'),
            // Solo para ARRANCAR: un reactor en marcha se mantiene solo aunque
            // se pierda la bateria.
            arranque: entra('auxiliar', 'arranque'), frio: frio(0.6), ctl: ambos('datos', 'no'),
        },
        genera: { potencia: 4800 }, consumo: { auxiliar: 4 }, calor: 1100, prioridad: 0,
        reparacion: { herramienta: 'soldador', minutos: 14, componentes: { comp_bobina: 2, comp_celda: 1 } },
        fallos: [
            { id: 'confinamiento', nombre: 'Confinamiento inestable', efecto: 'Rinde a la mitad y da tirones de potencia.',
                sintoma: 'Zumbido grave que sube y baja; las luces de la nave parpadean al compás.' },
            { id: 'bobina', nombre: 'Bobina de campo quemada', efecto: 'Parada de seguridad: deja de generar.',
                sintoma: 'Un chasquido seco y silencio. El cuadro pasa a batería.' },
            { id: 'camisa', nombre: 'Fisura en la camisa de refrigeración', efecto: 'Pierde refrigerante y se calienta.',
                sintoma: 'Olor dulzón a glicol en la bahía técnica y vapor por la rejilla.' },
        ],
    },
    bateria: {
        nombre: 'Banco de baterías de servicio', modelo: 'NV-B40', fabricante: 'norvik', familia: 'energia',
        descripcion: 'Cuarenta módulos de estado sólido en un armario. Arrancan el reactor y mantienen toda la red '
            + 'de servicio cuando la nave está parada con el reactor en espera; para mover la nave no dan.',
        medidas: [0.9, 1.4, 1.2], masa: 410,
        puertos: { sal: sale('auxiliar') },
        genera: { auxiliar: 120 }, consumo: {}, calor: 4, prioridad: 0,
        reparacion: { herramienta: 'llave', minutos: 6, componentes: { comp_celda: 2 } },
        fallos: [
            { id: 'celdas', nombre: 'Celdas degradadas', efecto: 'Da la mitad de corriente.',
                sintoma: 'La consola avisa de tensión baja en cuanto se enciende algo grande.' },
            { id: 'termica', nombre: 'Fuga térmica en un módulo', efecto: 'El armario se aísla solo: deja de dar servicio.',
                sintoma: 'Pitido del armario y olor a plástico caliente tras las taquillas.' },
        ],
    },
    condensador: {
        nombre: 'Banco de supercondensadores', modelo: 'NV-C9 «Chispa»', fabricante: 'norvik', familia: 'energia',
        descripcion: 'Acumula energía del bus primario y la suelta de golpe: de aquí beben los cañones, la torreta, '
            + 'el lanzador y los drones. Es la barra de condensador del salpicadero.',
        medidas: [0.8, 2.0, 1.4], masa: 520,
        puertos: { ent: entra('potencia'), sal: sale('potencia'), frio: frio(0.7) },
        pasa: { potencia: 'operativa' },
        consumo: { potencia: 220 }, calor: 60, prioridad: 4,
        reparacion: { herramienta: 'soldador', minutos: 8, componentes: { comp_celda: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'celdas', nombre: 'Celdas hinchadas', efecto: 'Carga más despacio y aguanta menos.',
                sintoma: 'La barra de condensador sube a trompicones.' },
            { id: 'descarga', nombre: 'Descarga a masa', efecto: 'Se vacía de golpe y queda fuera de servicio.',
                sintoma: 'Un fogonazo azul tras el registro de la bodega y olor a ozono.' },
        ],
    },

    // ================= DISTRIBUCION =================
    cuadro: {
        nombre: 'Cuadro de distribución principal', modelo: 'CD-12', fabricante: 'cendal', familia: 'distribucion',
        descripcion: 'Un armario de dos metros con las barras del bus primario, los relés de cada ramal y una fila de '
            + 'disyuntores con tapa. Decide quién se queda sin corriente cuando no llega para todos.',
        medidas: [1.6, 0.5, 2.1], masa: 380,
        puertos: {
            ent_a: entra('potencia', 'no'), ent_b: entra('potencia', 'no'), barras: sale('potencia'),
            serv: ambos('auxiliar', 'no'), ctl: ambos('datos', 'no'),
        },
        pasa: { potencia: 'operativa', auxiliar: 'operativa' },
        consumo: {}, calor: 25, prioridad: 0,
        reparacion: { herramienta: 'soldador', minutos: 10, componentes: { comp_bobina: 2 } },
        fallos: [
            { id: 'rele', nombre: 'Relé pegado', efecto: 'Un ramal se queda sin corriente.',
                sintoma: 'Un piloto rojo fijo en la fila de relés.' },
            { id: 'barras', nombre: 'Arco en las barras', efecto: 'Todo el cuadro se dispara.',
                sintoma: 'Un trueno corto en la bodega y oscuridad hasta que entra la batería.' },
        ],
    },
    convertidor: {
        nombre: 'Convertidor de servicio', modelo: 'NV-K28', fabricante: 'norvik', familia: 'distribucion',
        descripcion: 'Baja los 800 V del bus primario a los 28 V de la red de servicio. Pequeño, caliente y '
            + 'silencioso hasta el día que silba.',
        medidas: [0.6, 0.8, 0.5], masa: 65,
        puertos: { ent: entra('potencia'), sal: sale('auxiliar') },
        genera: { auxiliar: 130 }, consumo: { potencia: 140 }, calor: 12, prioridad: 1,
        reparacion: { herramienta: 'soldador', minutos: 5, componentes: { comp_bobina: 1 } },
        fallos: [
            { id: 'puente', nombre: 'Puente rectificador quemado', efecto: 'Deja de dar servicio; tira la batería.',
                sintoma: 'Silbido agudo que se corta y olor a quemado en la bahía de estribor.' },
        ],
    },
    rele: {
        nombre: 'Caja de relés', modelo: 'CD-R4', fabricante: 'cendal', familia: 'distribucion',
        descripcion: 'Reparte el bus primario en ramales cortos hacia las piezas de su zona, con un disyuntor por '
            + 'salida. Va sellada contra el vacío porque casi todas viven fuera del casco presurizado.',
        medidas: [0.9, 1.4, 1.1], masa: 70,
        puertos: { ent: entra('potencia', 'no'), sal: sale('potencia'), serv: entra('auxiliar') },
        pasa: { potencia: 'operativa' },
        consumo: { auxiliar: 0.5 }, calor: 6, prioridad: 1,
        reparacion: { herramienta: 'soldador', minutos: 5, componentes: { comp_bobina: 1 } },
        fallos: [
            { id: 'contactos', nombre: 'Contactos soldados', efecto: 'La caja no conmuta: todo el ramal sin corriente.',
                sintoma: 'Las piezas de esa zona se apagan a la vez.' },
            { id: 'sello', nombre: 'Sello perforado', efecto: 'Entra polvo o vacío y se dispara de vez en cuando.',
                sintoma: 'Cortes intermitentes; escarcha alrededor de la tapa.' },
        ],
    },

    // ================= AVIONICA =================
    ordenador_vuelo: {
        nombre: 'Ordenador de vuelo', modelo: 'VA-9 «Tutor»', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'Uno de los dos canales del sistema de control de vuelo. Traduce los mandos en órdenes a cada '
            + 'propulsor; con un canal sobra, y por eso hay dos, lejos uno del otro.',
        medidas: [0.45, 0.6, 0.25], masa: 18,
        puertos: { datos: sale('datos'), serv: entra('auxiliar') },
        genera: { datos: 1 }, consumo: { auxiliar: 1.2 }, calor: 1, prioridad: 1,
        reparacion: { herramienta: 'escaner', minutos: 6, componentes: { comp_filtro: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'memoria', nombre: 'Memoria corrupta', efecto: 'El canal se reinicia en bucle y no manda.',
                sintoma: 'La pantalla de sistemas dice «CANAL A/B: REINICIANDO» cada pocos segundos.' },
            { id: 'fuente', nombre: 'Fuente interna fundida', efecto: 'Canal muerto.',
                sintoma: 'Sin pilotos en la caja.' },
        ],
    },
    imu: {
        nombre: 'Unidad de medición inercial', modelo: 'VA-G3', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'Tres giróscopos láser y tres acelerómetros en una caja que pesa como un ladrillo. Sin ella el '
            + 'control de vuelo no sabe hacia dónde mira la nave y no puede estabilizarla.',
        medidas: [0.25, 0.25, 0.2], masa: 9,
        puertos: { datos: ambos('datos'), serv: entra('auxiliar') },
        consumo: { auxiliar: 0.3 }, calor: 0.2, prioridad: 1,
        reparacion: { herramienta: 'escaner', minutos: 4, componentes: { comp_filtro: 1 } },
        fallos: [
            { id: 'deriva', nombre: 'Deriva de giróscopo', efecto: 'La estabilización tira suavemente hacia un lado.',
                sintoma: 'Con los mandos sueltos, la nave se va girando sola.' },
            { id: 'muerta', nombre: 'Unidad muerta', efecto: 'Sin estabilización: vuelo desacoplado forzoso.',
                sintoma: 'Aviso «SIN REFERENCIA INERCIAL» y la nave deja de frenar sola.' },
        ],
    },
    nodo_datos: {
        nombre: 'Nodo de datos y servicio', modelo: 'VA-N8', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'Concentrador de zona: repite el bus de datos hacia las piezas cercanas y les da los 28 V con '
            + 'un fusible por salida. Si cae, cae su zona entera.',
        medidas: [0.4, 0.5, 0.2], masa: 7,
        puertos: { datos: ambos('datos'), serv: ambos('auxiliar') },
        pasa: { datos: 'operativa', auxiliar: 'operativa' },
        consumo: { auxiliar: 2 }, calor: 1, prioridad: 1,
        reparacion: { herramienta: 'escaner', minutos: 4, componentes: { comp_filtro: 1 } },
        fallos: [
            { id: 'puerto', nombre: 'Puerto quemado', efecto: 'Una pieza de su zona pierde la señal.',
                sintoma: 'Una sola pieza deja de responder; las de al lado, bien.' },
            { id: 'nodo', nombre: 'Nodo caído', efecto: 'Toda su zona sin datos ni servicio.',
                sintoma: 'Media nave en rojo en la pantalla de sistemas.' },
        ],
    },
    consola: {
        nombre: 'Aviónica de cabina', modelo: 'VA-C6', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'Las seis pantallas, las placas de interruptores y sus tarjetas, detrás del pedestal. Es lo que '
            + 'el piloto ve; sin ella se vuela a ojo y de memoria.',
        medidas: [1.0, 0.4, 0.8], masa: 34,
        puertos: { datos: ambos('datos'), serv: entra('auxiliar') },
        consumo: { auxiliar: 3.5 }, calor: 2, prioridad: 1,
        reparacion: { herramienta: 'escaner', minutos: 5, componentes: { comp_filtro: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'pantalla', nombre: 'Pantalla fundida', efecto: 'Una pantalla en negro.',
                sintoma: 'Una MFD con rayas y luego negro.' },
            { id: 'tarjeta', nombre: 'Tarjeta gráfica caída', efecto: 'Todas las pantallas en negro.',
                sintoma: 'Cabina a oscuras salvo los pilotos de las placas.' },
        ],
    },
    sensores: {
        nombre: 'Cúpula de sensores', modelo: 'VA-S2 «Lince»', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'Radar de proa, cámara térmica y el escáner de yacimientos bajo una cúpula de cristal. Es lo '
            + 'que llena el radar de la cabina y responde al escaneo.',
        medidas: [0.7, 0.7, 0.35], masa: 28,
        puertos: { datos: ambos('datos'), serv: entra('auxiliar') },
        consumo: { auxiliar: 6 }, calor: 3, prioridad: 2,
        reparacion: { herramienta: 'escaner', minutos: 6, componentes: { comp_filtro: 2 } },
        fallos: [
            { id: 'cupula', nombre: 'Cúpula rajada', efecto: 'Alcance a la mitad.',
                sintoma: 'Los contactos lejanos aparecen y desaparecen.' },
            { id: 'antena', nombre: 'Antena del radar suelta', efecto: 'Radar muerto; queda la térmica.',
                sintoma: 'El radar de la cabina se queda en blanco.' },
        ],
    },
    radar_popa: {
        nombre: 'Radar dorsal de popa', modelo: 'VA-R1', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'Cubre lo que la cúpula de proa no ve: el hemisferio trasero. Es el que avisa del misil que '
            + 'viene por detrás.',
        medidas: [0.9, 0.9, 0.45], masa: 31,
        puertos: { datos: ambos('datos'), serv: entra('auxiliar') },
        consumo: { auxiliar: 9 }, calor: 4, prioridad: 2,
        reparacion: { herramienta: 'escaner', minutos: 5, componentes: { comp_filtro: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'motor', nombre: 'Motor de giro atascado', efecto: 'Solo ve un sector fijo.',
                sintoma: 'Los avisos traseros llegan tarde o no llegan.' },
        ],
    },
    comunicaciones: {
        nombre: 'Transceptor de comunicaciones', modelo: 'VA-T5', fabricante: 'vesta', familia: 'avionica',
        descripcion: 'La radio, el enlace con la torre de control y el canal de grupo, con las dos antenas de popa. '
            + 'Sin él, la torre no te oye y la emisora no te llega.',
        medidas: [0.5, 0.6, 0.3], masa: 14,
        puertos: { datos: ambos('datos'), serv: entra('auxiliar') },
        consumo: { auxiliar: 4 }, calor: 2, prioridad: 3,
        reparacion: { herramienta: 'escaner', minutos: 4, componentes: { comp_bobina: 1 } },
        fallos: [
            { id: 'antena', nombre: 'Antena arrancada', efecto: 'Alcance corto: solo a pocos kilómetros.',
                sintoma: 'La radio llega con ruido y se corta.' },
            { id: 'modulo', nombre: 'Módulo de radio frito', efecto: 'Sin comunicaciones.',
                sintoma: 'Silencio total en la torre y en la emisora.' },
        ],
    },

    // ================= PROPULSION =================
    motor_plasma: {
        nombre: 'Motor de plasma', modelo: 'IL-440 «Galerna»', fabricante: 'ibarra', familia: 'propulsion',
        descripcion: 'Acelera plasma con campos magnéticos usando la corriente del reactor: volar no gasta '
            + 'combustible. La postcombustión inyecta deuterio en la tobera y por eso sí lo gasta.',
        medidas: [2.7, 3.6, 2.7], masa: 3400,
        puertos: {
            pot: entra('potencia'), datos: entra('datos'), frio: frio(0.6),
            iny: entra('combustible', 'funcion', { funcion: 'postcombustion' }),
        },
        consumo: { potencia: 560 }, calor: 420, prioridad: 3,
        // En curvatura los motores se quedan al ralenti: el impulsor se lleva
        // la potencia.
        ralenti: { uso: 'curvatura', factor: 0.15 },
        empuje: 310, // kN por motor
        reparacion: { herramienta: 'soldador', minutos: 12, componentes: { comp_bobina: 2, comp_inyector: 1 } },
        fallos: [
            { id: 'bobinas', nombre: 'Bobinas aceleradoras dañadas', efecto: 'Empuje a la mitad.',
                sintoma: 'La llama de ese motor sale entrecortada y amarillenta.' },
            { id: 'inyector', nombre: 'Inyector obstruido', efecto: 'Sin postcombustión en ese motor.',
                sintoma: 'Al pisar la postcombustión, ese motor no cambia de color.' },
            { id: 'tobera', nombre: 'Tobera agrietada', efecto: 'Empuje torcido; el control compensa.',
                sintoma: 'Vibración en la góndola y un silbido metálico.' },
        ],
    },
    rcs: {
        nombre: 'Racimo de maniobra', modelo: 'IL-M3', fabricante: 'ibarra', familia: 'propulsion',
        descripcion: 'Un bloque de toberas pequeñas que empujan en varias direcciones: giran la nave y la mueven de '
            + 'lado. Cada racimo hace su parte; si falta uno, la nave gira peor hacia un lado.',
        medidas: [0.5, 0.5, 0.5], masa: 85,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 9 }, calor: 6, prioridad: 2,
        empuje: 14, // kN por tobera
        reparacion: { herramienta: 'llave', minutos: 4, componentes: { comp_inyector: 1 } },
        fallos: [
            { id: 'valvula', nombre: 'Válvula pegada', efecto: 'Una tobera no dispara.',
                sintoma: 'El giro hacia ese lado se nota perezoso.' },
            { id: 'bloque', nombre: 'Bloque reventado', efecto: 'El racimo entero fuera.',
                sintoma: 'Un golpe seco en el casco y la nave cuesta de girar.' },
        ],
    },
    curvatura: {
        nombre: 'Impulsor de curvatura', modelo: 'IL-W2 «Pliegue»', fabricante: 'ibarra', familia: 'viaje',
        descripcion: 'Dobla el espacio por delante de la nave para cruzar un sistema en minutos. Mientras funciona '
            + 'se come casi toda la potencia y los motores se quedan al ralentí.',
        medidas: [1.0, 3.6, 1.6], masa: 1900,
        puertos: { pot: entra('potencia'), datos: entra('datos'), frio: frio(0.5) },
        consumo: { potencia: 15 }, consumoEnUso: { potencia: 1900 }, uso: 'curvatura', calor: 380, prioridad: 3,
        reparacion: { herramienta: 'soldador', minutos: 12, componentes: { comp_bobina: 2, comp_celda: 1 } },
        fallos: [
            { id: 'anillos', nombre: 'Anillos desalineados', efecto: 'Curvatura más lenta.',
                sintoma: 'El túnel de curvatura tiembla y la nave tarda en salir.' },
            { id: 'nucleo', nombre: 'Núcleo inestable', efecto: 'No arranca.',
                sintoma: 'Aviso «CURVATURA NO DISPONIBLE» y un tono que no llega a subir.' },
        ],
    },
    salto: {
        nombre: 'Impulsor de salto', modelo: 'IL-J1 «Umbral»', fabricante: 'ibarra', familia: 'viaje',
        descripcion: 'Abre el salto entre sistemas quemando combustible en una cámara de cebado. Es lo único que '
            + 'gasta depósito además de la postcombustión.',
        medidas: [1.0, 3.2, 1.6], masa: 2100,
        puertos: { pot: entra('potencia'), datos: entra('datos'), frio: frio(0.5), comb: entra('combustible') },
        consumo: { potencia: 10 }, consumoEnUso: { potencia: 1200 }, uso: 'salto', calor: 300, prioridad: 3,
        reparacion: { herramienta: 'soldador', minutos: 14, componentes: { comp_bobina: 1, comp_inyector: 2 } },
        fallos: [
            { id: 'cebado', nombre: 'Cámara de cebado sucia', efecto: 'El salto gasta más combustible.',
                sintoma: 'La carga del salto se atasca a medio camino antes de seguir.' },
            { id: 'inductor', nombre: 'Inductor reventado', efecto: 'Sin salto.',
                sintoma: 'Aviso «SALTO NO DISPONIBLE».' },
        ],
    },

    // ================= TERMICA =================
    bomba_refrigerante: {
        nombre: 'Bomba de refrigerante', modelo: 'AR-P2', fabricante: 'aral', familia: 'termica',
        descripcion: 'Mueve el glicol por todo el circuito. Van dos en paralelo: con una sola la nave aguanta, '
            + 'con ninguna se calienta todo lo que tiene camisa.',
        medidas: [0.6, 0.9, 0.5], masa: 95,
        puertos: { circ: ambos('refrigerante', 'no'), serv: entra('auxiliar') },
        genera: { refrigerante: 1 }, pasa: { refrigerante: 'intacta' },
        consumo: { auxiliar: 11 }, calor: 3, prioridad: 1,
        reparacion: { herramienta: 'kit_juntas', minutos: 6, componentes: { comp_placa: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'rodete', nombre: 'Rodete gastado', efecto: 'Caudal a la mitad.',
                sintoma: 'Un traqueteo en el techo de la bodega.' },
            { id: 'motor', nombre: 'Motor de la bomba quemado', efecto: 'Bomba parada.',
                sintoma: 'El traqueteo para y sube la temperatura de todo.' },
        ],
    },
    colector_frio: {
        nombre: 'Colector de refrigerante', modelo: 'AR-M8', fabricante: 'aral', familia: 'termica',
        descripcion: 'Un cajón de acero con ocho bocas en el techo de popa de la bodega: las dos bombas empujan '
            + 'dentro y de él salen los ramales. Por eso una bomba parada no deja a nadie sin refrigerar.',
        medidas: [1.6, 0.6, 0.4], masa: 120,
        puertos: { circ: ambos('refrigerante', 'no') },
        pasa: { refrigerante: 'intacta' },
        consumo: {}, calor: 0, prioridad: 0,
        reparacion: { herramienta: 'kit_juntas', minutos: 8, componentes: { comp_placa: 2 } },
        fallos: [
            { id: 'brida', nombre: 'Brida floja', efecto: 'Pierde refrigerante despacio.',
                sintoma: 'Goteo verde desde el techo de la bodega sobre la rampa.' },
            { id: 'reventado', nombre: 'Colector reventado', efecto: 'Los ramales quedan separados de las bombas.',
                sintoma: 'Chorro de vapor en el techo de popa y alarma de temperatura en todo.' },
        ],
    },
    radiador: {
        nombre: 'Radiador de góndola', modelo: 'AR-R11', fabricante: 'aral', familia: 'termica',
        descripcion: 'La franja gris del lomo de cada góndola: once metros de paneles que irradian al espacio el '
            + 'calor del circuito. Sin radiador, el circuito solo pasea el calor de un sitio a otro.',
        medidas: [1.4, 11.0, 0.2], masa: 640,
        puertos: { circ: ambos('refrigerante', 'no') },
        pasa: { refrigerante: 'intacta' }, disipa: 1600,
        consumo: {}, calor: 0, prioridad: 0,
        reparacion: { herramienta: 'kit_juntas', minutos: 9, componentes: { comp_placa: 2 } },
        fallos: [
            { id: 'paneles', nombre: 'Paneles perforados', efecto: 'Disipa menos.',
                sintoma: 'Manchas de glicol helado en el lomo de la góndola.' },
            { id: 'colector', nombre: 'Colector reventado', efecto: 'El circuito pierde líquido por ahí.',
                sintoma: 'Una nube blanca saliendo de la góndola.' },
        ],
    },
    // La obra de astillero de la fase 5 (modulo radiador_dorsal): en el lomo
    // no caben once metros, asi que son dos alas abatibles cortas a los lados
    // de un colector central, con su propio circuito desde el colector frio.
    radiador_lomo: {
        nombre: 'Radiador dorsal', modelo: 'AR-D4', fabricante: 'aral', familia: 'termica',
        descripcion: 'Dos alas de paneles a los lados de un colector central, plegadas sobre el lomo entre el sifón y '
            + 'la torreta. Disipa menos de la mitad que uno de góndola, pero cuelga directamente del colector de '
            + 'refrigerante: si caen los dos de las góndolas, el circuito sigue enfriando.',
        medidas: [2.4, 3.0, 0.18], masa: 230,
        puertos: { circ: ambos('refrigerante', 'no') },
        pasa: { refrigerante: 'intacta' }, disipa: 700,
        consumo: {}, calor: 0, prioridad: 0,
        reparacion: { herramienta: 'kit_juntas', minutos: 6, componentes: { comp_placa: 1 } },
        fallos: [
            { id: 'paneles', nombre: 'Ala perforada', efecto: 'Disipa menos.',
                sintoma: 'Escarcha verde sobre el lomo, delante de la torreta.' },
            { id: 'bisagra', nombre: 'Bisagra de despliegue rota', efecto: 'Un ala queda plegada y no irradia.',
                sintoma: 'Golpeteo metálico en el techo de la bodega al maniobrar.' },
        ],
    },

    // ================= COMBUSTIBLE =================
    deposito: {
        nombre: 'Depósito de góndola', modelo: 'AR-D50', fabricante: 'aral', familia: 'combustible',
        descripcion: 'Un tanque criogénico de deuterio dentro de cada góndola. Solo se usa para la postcombustión '
            + 'y el salto; el colector de agua lo rellena en rasante.',
        medidas: [2.2, 5.0, 2.2], masa: 760,
        puertos: { sal: ambos('combustible', 'no') },
        genera: { combustible: 1 }, pasa: { combustible: 'intacta' },
        consumo: {}, calor: 0, prioridad: 0,
        reparacion: { herramienta: 'kit_juntas', minutos: 10, componentes: { comp_placa: 2 } },
        fallos: [
            { id: 'fuga', nombre: 'Fuga en el tanque', efecto: 'Pierde combustible poco a poco.',
                sintoma: 'El indicador de combustible baja sin usar la postcombustión.' },
            { id: 'aislante', nombre: 'Aislante dañado', efecto: 'El deuterio hierve y se purga.',
                sintoma: 'Chorros de vapor por la válvula de alivio de la góndola.' },
        ],
    },
    bomba_combustible: {
        nombre: 'Bomba de combustible', modelo: 'AR-F6', fabricante: 'aral', familia: 'combustible',
        descripcion: 'Saca el deuterio del depósito de su góndola y lo manda a los inyectores y al impulsor de '
            + 'salto. Vive en el pilón, en la caja de popa.',
        medidas: [0.9, 1.4, 1.1], masa: 60,
        puertos: { asp: ambos('combustible', 'no'), imp: ambos('combustible', 'no'), serv: entra('auxiliar') },
        pasa: { combustible: 'operativa' },
        consumo: { auxiliar: 6 }, calor: 2, prioridad: 2,
        reparacion: { herramienta: 'kit_juntas', minutos: 5, componentes: { comp_inyector: 1 } },
        fallos: [
            { id: 'cavitacion', nombre: 'Cavitación', efecto: 'Caudal irregular: la postcombustión falla a ratos.',
                sintoma: 'La postcombustión da tirones.' },
            { id: 'motor', nombre: 'Motor de la bomba quemado', efecto: 'Ese lado sin combustible.',
                sintoma: 'Los motores de esa góndola no responden a la postcombustión.' },
        ],
    },

    // ================= DEFENSA =================
    generador_escudo: {
        nombre: 'Generador de escudo', modelo: 'BD-G4 «Muralla»', fabricante: 'baluarte', familia: 'defensa',
        descripcion: 'Convierte la potencia en el campo que alimenta a los emisores. Es lo que recarga el escudo '
            + 'entre golpe y golpe.',
        medidas: [0.9, 2.0, 1.5], masa: 880,
        puertos: { pot: entra('potencia'), sal: sale('potencia'), datos: entra('datos'), frio: frio(0.6) },
        pasa: { potencia: 'operativa' },
        consumo: { potencia: 300 }, calor: 140, prioridad: 2,
        reparacion: { herramienta: 'soldador', minutos: 10, componentes: { comp_bobina: 2, comp_celda: 1 } },
        fallos: [
            { id: 'regulador', nombre: 'Regulador de campo dañado', efecto: 'El escudo recarga a la mitad.',
                sintoma: 'La barra de escudo sube con saltos.' },
            { id: 'nucleo', nombre: 'Núcleo saturado', efecto: 'Sin escudo hasta repararlo.',
                sintoma: 'Aviso «ESCUDO FUERA DE SERVICIO» y un zumbido que se apaga.' },
        ],
    },
    emisor_escudo: {
        nombre: 'Emisor de escudo', modelo: 'BD-E2', fabricante: 'baluarte', familia: 'defensa',
        descripcion: 'Proyecta medio escudo: uno el hemisferio de arriba, otro el de abajo. Con uno solo, el escudo '
            + 'cubre la mitad y se recarga la mitad.',
        medidas: [0.8, 0.8, 0.3], masa: 120,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 35 }, calor: 20, prioridad: 2,
        reparacion: { herramienta: 'soldador', minutos: 6, componentes: { comp_bobina: 1, comp_filtro: 1 } },
        fallos: [
            { id: 'lente', nombre: 'Lente de proyección rajada', efecto: 'Su hemisferio recarga despacio.',
                sintoma: 'El escudo parpadea por ese lado al recibir un impacto.' },
            { id: 'fundido', nombre: 'Emisor fundido', efecto: 'Su hemisferio sin escudo.',
                sintoma: 'Los golpes por ese lado van directos al blindaje.' },
        ],
    },

    // ================= ARMAS =================
    canon: {
        nombre: 'Cañón de cuello', modelo: 'FM-12 «Tábano»', fabricante: 'mirval', familia: 'armas',
        descripcion: 'Dos cañones gemelos en la torreta lateral del cuello, fijos al morro. Disparan alternando '
            + 'lado y beben del banco de condensadores.',
        medidas: [0.7, 3.6, 0.9], masa: 260,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 4 }, consumoEnUso: { potencia: 90 }, uso: 'disparando', calor: 30, prioridad: 5,
        reparacion: { herramienta: 'llave', minutos: 6, componentes: { comp_placa: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'cierre', nombre: 'Cierre encasquillado', efecto: 'Ese lado no dispara.',
                sintoma: 'La ráfaga solo sale por un lado.' },
            { id: 'bobinas', nombre: 'Bobinas de aceleración flojas', efecto: 'Disparos más lentos y cortos.',
                sintoma: 'Los proyectiles de ese lado caen antes.' },
        ],
    },
    torreta: {
        nombre: 'Torreta dorsal', modelo: 'FM-30 «Vigía»', fabricante: 'mirval', familia: 'armas',
        descripcion: 'La cúpula naranja del lomo, con su láser de seguimiento: es el arma que se fija sobre un '
            + 'objetivo y le dispara sola.',
        medidas: [2.7, 2.7, 1.2], masa: 940,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 6 }, consumoEnUso: { potencia: 140 }, uso: 'disparando', calor: 50, prioridad: 5,
        reparacion: { herramienta: 'llave', minutos: 9, componentes: { comp_placa: 1, comp_bobina: 1, comp_filtro: 1 } },
        fallos: [
            { id: 'corona', nombre: 'Corona de giro atascada', efecto: 'Solo dispara hacia popa.',
                sintoma: 'La torreta deja de seguir al objetivo.' },
            { id: 'laser', nombre: 'Cavidad láser dañada', efecto: 'Menos daño por disparo.',
                sintoma: 'El rayo sale más fino y anaranjado.' },
        ],
    },
    lanzador: {
        nombre: 'Lanzador ventral de misiles', modelo: 'FM-L6', fabricante: 'mirval', familia: 'armas',
        descripcion: 'Un tambor de seis misiles detrás de la compuerta de popa de la panza. Fabrica el siguiente '
            + 'misil con lo que le llega del condensador.',
        medidas: [1.4, 2.4, 0.8], masa: 610,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 20 }, calor: 8, prioridad: 5,
        reparacion: { herramienta: 'llave', minutos: 8, componentes: { comp_placa: 1, comp_inyector: 1 } },
        fallos: [
            { id: 'compuerta', nombre: 'Compuerta atascada', efecto: 'No sale ningún misil.',
                sintoma: 'Un golpe sordo en la panza al lanzar, y nada.' },
            { id: 'tambor', nombre: 'Tambor desalineado', efecto: 'Lanza más despacio.',
                sintoma: 'Chirrido entre lanzamiento y lanzamiento.' },
        ],
    },
    drones: {
        nombre: 'Bahía de drones de minería', modelo: 'CI-D4 «Hormiga»', fabricante: 'corvo', familia: 'utilidad',
        descripcion: 'Cuatro drones perforadores, plegados como cangrejos en una cuna plana detrás de la compuerta '
            + 'central de la panza. Salen, perforan y vuelven con el mineral al ritmo de los pulsos del láser.',
        medidas: [2.4, 1.6, 0.42], masa: 450,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 5 }, consumoEnUso: { potencia: 60 }, uso: 'minando', calor: 12, prioridad: 6,
        reparacion: { herramienta: 'llave', minutos: 6, componentes: { comp_placa: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'dron', nombre: 'Un dron perdido', efecto: 'Pulsos más lentos.',
                sintoma: 'Vuelven tres drones donde salían cuatro.' },
            { id: 'cuna', nombre: 'Cuna de carga rota', efecto: 'Los drones no pueden descargar: no se mina.',
                sintoma: 'Los drones dan vueltas bajo la nave sin entrar.' },
        ],
    },

    // ================= VIDA Y UTILIDAD =================
    soporte_vital: {
        nombre: 'Unidad de soporte vital', modelo: 'CE-V2', fabricante: 'cendal', familia: 'vida',
        descripcion: 'Oxígeno, depuración de CO₂, presión y temperatura de la parte habitable. Comparte el agua con '
            + 'el aseo, que está justo al otro lado de la pared.',
        medidas: [1.2, 1.6, 1.8], masa: 300,
        puertos: { serv: entra('auxiliar'), datos: ambos('datos', 'no') },
        consumo: { auxiliar: 18 }, calor: 8, prioridad: 0,
        reparacion: { herramienta: 'kit_juntas', minutos: 8, componentes: { comp_filtro: 2 } },
        fallos: [
            { id: 'filtros', nombre: 'Filtros de CO₂ saturados', efecto: 'El aire se vicia despacio.',
                sintoma: 'Aviso de CO₂ en la cabina y el aire huele a cerrado.' },
            { id: 'compresor', nombre: 'Compresor parado', efecto: 'Sin presurización: hay que ponerse el casco.',
                sintoma: 'Se taponan los oídos y salta la alarma de presión.' },
        ],
    },
    hidraulica: {
        nombre: 'Grupo hidráulico', modelo: 'CE-H3', fabricante: 'cendal', familia: 'utilidad',
        descripcion: 'Bomba, acumulador y válvulas que mueven el tren de aterrizaje y los dos pistones de la rampa. '
            + 'Con el grupo parado, el tren baja por gravedad y la rampa no se mueve.',
        medidas: [1.0, 1.2, 1.2], masa: 210,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 40 }, calor: 10, prioridad: 2,
        reparacion: { herramienta: 'kit_juntas', minutos: 7, componentes: { comp_placa: 1, comp_inyector: 1 } },
        fallos: [
            { id: 'fuga', nombre: 'Fuga de aceite', efecto: 'Tren y rampa lentos.',
                sintoma: 'Charco de aceite rojo bajo el registro de popa.' },
            { id: 'bomba', nombre: 'Bomba hidráulica gripada', efecto: 'La rampa no se mueve.',
                sintoma: 'La rampa no responde al botón; el tren cae de golpe.' },
        ],
    },

    // ================= MODULOS (solo si se han comprado) =================
    colector: {
        nombre: 'Toma ventral y electrolizador', modelo: 'CI-A1 «Sorbo»', fabricante: 'corvo', familia: 'modulo',
        descripcion: 'Una toma que traga agua en rasante y un electrolizador que la convierte en combustible y la '
            + 'manda a los depósitos de las góndolas.',
        medidas: [2.6, 1.4, 0.7], masa: 340,
        puertos: { pot: entra('potencia'), datos: entra('datos'), comb: entra('combustible') },
        consumo: { potencia: 160 }, calor: 70, prioridad: 6,
        reparacion: { herramienta: 'kit_juntas', minutos: 7, componentes: { comp_filtro: 1, comp_inyector: 1 } },
        fallos: [
            { id: 'rejilla', nombre: 'Rejilla atascada', efecto: 'Traga la mitad.',
                sintoma: 'El combustible sube despacio al ir en rasante.' },
            { id: 'celda', nombre: 'Celda electrolítica rota', efecto: 'No produce.',
                sintoma: 'La toma traga agua y la escupe por popa.' },
        ],
    },
    red_arrastre: {
        nombre: 'Cabrestante de arrastre', modelo: 'CI-W2', fabricante: 'corvo', familia: 'modulo',
        descripcion: 'Un tambor plano y su motor bajo el suelo de popa: sueltan y recogen la red por la panza, '
            + 'justo donde están las franjas de aviso.',
        medidas: [1.8, 1.0, 0.42], masa: 280,
        puertos: { pot: entra('potencia'), datos: entra('datos') },
        consumo: { potencia: 35 }, calor: 6, prioridad: 6,
        reparacion: { herramienta: 'llave', minutos: 6, componentes: { comp_placa: 1 } },
        fallos: [
            { id: 'cable', nombre: 'Cable deshilachado', efecto: 'La red se puede soltar con mucha carga.',
                sintoma: 'Crujidos al recoger.' },
        ],
    },
    sifon: {
        nombre: 'Sifón de gas', modelo: 'CI-S3 «Fumarola»', fabricante: 'corvo', familia: 'modulo',
        descripcion: 'Una toma dorsal con compresor para recoger gas dentro de las nubes de un gigante gaseoso.',
        medidas: [1.2, 2.0, 0.6], masa: 310,
        puertos: { pot: entra('potencia'), datos: entra('datos'), frio: frio(0.6) },
        consumo: { potencia: 120 }, calor: 60, prioridad: 6,
        reparacion: { herramienta: 'kit_juntas', minutos: 7, componentes: { comp_filtro: 1, comp_placa: 1 } },
        fallos: [
            { id: 'compresor', nombre: 'Compresor gripado', efecto: 'No recoge.',
                sintoma: 'Un chirrido en el lomo y la bodega no sube.' },
        ],
    },
    frigorifico: {
        nombre: 'Compresor frigorífico', modelo: 'AR-K4', fabricante: 'aral', familia: 'modulo',
        descripcion: 'Enfría la bodega entera a 4 °C para la carga refrigerada. Cuelga del techo de la bodega y '
            + 'tira el calor al circuito de refrigeración.',
        medidas: [1.4, 1.2, 0.6], masa: 190,
        puertos: { pot: entra('potencia'), datos: entra('datos'), frio: frio(0.4) },
        consumo: { potencia: 60 }, calor: 45, prioridad: 6,
        reparacion: { herramienta: 'kit_juntas', minutos: 6, componentes: { comp_placa: 1, comp_bobina: 1 } },
        fallos: [
            { id: 'gas', nombre: 'Pérdida de gas refrigerante', efecto: 'La bodega se calienta.',
                sintoma: 'Escarcha en el compresor y la bodega a 12 °C.' },
        ],
    },
    contencion: {
        nombre: 'Unidad de contención', modelo: 'CE-X1', fabricante: 'cendal', familia: 'modulo',
        descripcion: 'Sellos, sensores de fuga y extractores que hacen estanca la bodega para la mercancía '
            + 'peligrosa.',
        medidas: [1.0, 1.0, 0.5], masa: 140,
        puertos: { serv: entra('auxiliar'), datos: entra('datos') },
        consumo: { auxiliar: 5 }, calor: 2, prioridad: 6,
        reparacion: { herramienta: 'kit_juntas', minutos: 5, componentes: { comp_filtro: 1 } },
        fallos: [
            { id: 'sello', nombre: 'Sello de bodega roto', efecto: 'La bodega deja de ser estanca.',
                sintoma: 'Alarma de fuga en la bodega.' },
        ],
    },
};

// Cada tipo se sabe su id.
for (const [id, t] of Object.entries(CATALOGO)) t.tipo = id;

module.exports = { REDES, HERRAMIENTAS, FABRICANTES, CATALOGO };
