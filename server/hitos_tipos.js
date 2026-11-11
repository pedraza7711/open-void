/**
 * LOS TIPOS DE HITO (23/10/2026)
 *
 * Que puede haber en un hito (hitos.js), de que familia de kit sale (tools/blender_hitos_<familia>_kit.py,
 * prefijo de 3 letras), donde es mas probable, que señal da en el radar y como se llama. El reparto lo
 * decide `peso(tipo, ctx)`: el peso base del tipo por el de su familia en la familia del planeta y por
 * `donde(ctx)` (la comarca, el estilo de pueblo, la cota). ctx = { familia, comarca, estilo, bioma, alt }.
 *
 * FIRMAS (lo que capta el radar antes de saber que es): metal, termica, energia, socorro, mineral, bio,
 * desconocida. `alcance` en metros: hasta donde se capta.
 */
'use strict';

// Familias de kit: prefijo y nombre.
const KITS = {
    hn: 'naufragios', ha: 'antenas', hc: 'campamentos', hm: 'mineria',
    hx: 'antiguos', hg: 'geologia', hv: 'militar', hs: 'ciencia',
    // Instalaciones en uso: solo en los satelites de los cumulos (sectores.js), nunca en la rejilla (peso 0).
    hf: 'funcional',
};

// Cuanto pesa cada familia de kit en cada familia de planeta.
const FAM = {
    templado: { hn: 1.0, ha: 1.0, hc: 0.9, hm: 0.7, hx: 1.0, hg: 0.9, hv: 0.8, hs: 1.0 },
    arido: { hn: 1.0, ha: 0.8, hc: 1.3, hm: 1.3, hx: 0.9, hg: 1.0, hv: 1.3, hs: 0.8 },
    helado: { hn: 1.0, ha: 1.1, hc: 0.8, hm: 0.8, hx: 0.8, hg: 0.9, hv: 0.9, hs: 1.4 },
    volcanico: { hn: 0.9, ha: 0.8, hc: 0.4, hm: 1.3, hx: 0.9, hg: 1.6, hv: 0.8, hs: 1.1 },
    canon: { hn: 0.9, ha: 0.9, hc: 1.0, hm: 1.3, hx: 1.0, hg: 1.5, hv: 1.0, hs: 0.8 },
    exotico: { hn: 0.9, ha: 0.8, hc: 0.7, hm: 0.7, hx: 1.6, hg: 1.3, hv: 0.6, hs: 1.3 },
};

const en = (ctx, ...comarcas) => comarcas.includes(ctx.comarca);
const SECO = (ctx) => ctx.estilo === 'desierto' || ctx.familia === 'arido' || ctx.familia === 'canon';
const FRIO = (ctx) => ctx.estilo === 'nieve' || ctx.familia === 'helado';
const VERDE = (ctx) => ctx.estilo === 'templado' || en(ctx, 'sabana', 'pradera', 'otono', 'taiga', 'bosque_nevado', 'canon_verde');
const FUEGO = (ctx) => ctx.familia === 'volcanico' || en(ctx, 'ceniza', 'azufre', 'lava', 'basalto');

/**
 * Los tipos. `nombre` es la plantilla (ver nombre()); `firma`/`alcance`, la señal; `donde`, el factor
 * por sitio (1 si no se dice). Ningun tipo se repite en dos familias.
 */
const TIPOS = {
    // ---------------------------------------------------------------- naufragios (hn_)
    capsula: { kit: 'hn', peso: 1.2, firma: 'socorro', alcance: 5000, nombre: 'Cápsula de escape del {nave}' },
    lanzadera: { kit: 'hn', peso: 1.0, firma: 'metal', alcance: 7000, nombre: 'Lanzadera {codigo} estrellada' },
    caza: { kit: 'hn', peso: 0.8, firma: 'metal', alcance: 6000, nombre: 'Caza derribado «{nave}»' },
    satelite: { kit: 'hn', peso: 0.8, firma: 'energia', alcance: 7000, nombre: 'Satélite caído {codigo}' },
    sonda: { kit: 'hn', peso: 0.7, firma: 'energia', alcance: 5000, nombre: 'Sonda {codigo}' },
    suministros: { kit: 'hn', peso: 0.9, firma: 'socorro', alcance: 4000, nombre: 'Contenedor de suministros {codigo}' },
    // ---------------------------------------------------------------- antenas y tecnica (ha_)
    torre_com: { kit: 'ha', peso: 1.0, firma: 'energia', alcance: 9000, nombre: 'Torre de comunicaciones {apellido}' },
    repetidor: { kit: 'ha', peso: 1.0, firma: 'energia', alcance: 8000, nombre: 'Repetidor {apellido}-{num}' },
    faro: { kit: 'ha', peso: 0.7, firma: 'energia', alcance: 9000, nombre: 'Faro de navegación {codigo}' },
    meteo: { kit: 'ha', peso: 0.9, firma: 'energia', alcance: 5000, nombre: 'Estación meteorológica {apellido}' },
    huerto_solar: { kit: 'ha', peso: 0.7, firma: 'energia', alcance: 5000, nombre: 'Huerto solar {codigo}',
        donde: (c) => (FRIO(c) ? 0.5 : 1.2) },
    generador: { kit: 'ha', peso: 0.7, firma: 'termica', alcance: 5000, nombre: 'Generador abandonado {codigo}' },
    // ---------------------------------------------------------------- campamentos (hc_)
    nomadas: { kit: 'hc', peso: 1.0, firma: 'termica', alcance: 6000, nombre: 'Campamento de los {apellido}',
        donde: (c) => (SECO(c) ? 2.0 : 0.3) },
    prospectores: { kit: 'hc', peso: 1.0, firma: 'termica', alcance: 5000, nombre: 'Campamento de prospección {apellido}' },
    chatarreros: { kit: 'hc', peso: 0.9, firma: 'metal', alcance: 5000, nombre: 'Desguace de {apellido}' },
    cazadores: { kit: 'hc', peso: 0.9, firma: 'termica', alcance: 4000, nombre: 'Refugio de cazadores {apellido}',
        donde: (c) => (VERDE(c) || FRIO(c) ? 1.8 : 0.3) },
    // ---------------------------------------------------------------- mineria y obra (hm_)
    bocamina: { kit: 'hm', peso: 1.0, firma: 'mineral', alcance: 5000, nombre: 'Mina {apellido}' },
    pozo: { kit: 'hm', peso: 0.9, firma: 'mineral', alcance: 5000, nombre: 'Pozo de extracción {codigo}' },
    excavadora: { kit: 'hm', peso: 0.8, firma: 'metal', alcance: 6000, nombre: 'Excavadora {codigo} abandonada' },
    grua: { kit: 'hm', peso: 0.6, firma: 'metal', alcance: 7000, nombre: 'Obra parada de {apellido}' },
    oleoducto: { kit: 'hm', peso: 0.7, firma: 'termica', alcance: 5000, nombre: 'Oleoducto roto {codigo}' },
    // ---------------------------------------------------------------- antiguos (hx_)
    monolito: { kit: 'hx', peso: 1.0, firma: 'desconocida', alcance: 7000, nombre: ['Monolito {epiteto}', 'Monolito de {apellido}', 'La Aguja {epiteto}'] },
    obelisco: { kit: 'hx', peso: 0.8, firma: 'desconocida', alcance: 7000, nombre: ['Obelisco {epiteto}', 'Obelisco {codigo}', 'Obelisco de {apellido}'] },
    circulo: { kit: 'hx', peso: 0.9, firma: 'desconocida', alcance: 5000, nombre: ['Círculo {epiteto}', 'Corro de {apellido}', 'Las Piedras {epiteto}'] },
    arco_tallado: { kit: 'hx', peso: 0.6, firma: 'desconocida', alcance: 6000, nombre: ['Puerta {epiteto}', 'Arco {epiteto}', 'Umbral de {apellido}'] },
    estatua: { kit: 'hx', peso: 0.7, firma: 'desconocida', alcance: 6000, nombre: ['El Guardián {epiteto}', 'El Centinela {epiteto}', 'La Estatua de {apellido}'] },
    piramide: { kit: 'hx', peso: 0.5, firma: 'desconocida', alcance: 8000, nombre: ['Escalinata {epiteto}', 'Zigurat {epiteto}', 'Terrazas de {apellido}'] },
    columnata: { kit: 'hx', peso: 0.7, firma: 'desconocida', alcance: 5000, nombre: ['Columnas {epiteto}', 'Pórtico {epiteto}', 'Columnas de {apellido}'] },
    // ---------------------------------------------------------------- geologia (hg_)
    arco_natural: { kit: 'hg', peso: 0.8, firma: 'mineral', alcance: 6000, nombre: 'Arco de {apellido}',
        donde: (c) => (SECO(c) ? 1.8 : 0.7) },
    chimeneas: { kit: 'hg', peso: 0.8, firma: 'mineral', alcance: 5000, nombre: ['Chimeneas {epiteto}', 'Chimeneas de {apellido}', 'Las Agujas {epiteto}'],
        donde: (c) => (SECO(c) ? 1.8 : 0.5) },
    geiser: { kit: 'hg', peso: 0.9, firma: 'termica', alcance: 6000, nombre: ['Géiser {apodo}', 'Géiser de {apellido}', 'Géiser {epiteto}'],
        donde: (c) => (en(c, 'geiseres') ? 4.0 : (FRIO(c) || FUEGO(c) ? 1.0 : 0.2)) },
    cristales: { kit: 'hg', peso: 0.8, firma: 'mineral', alcance: 6000, nombre: ['Cristales {epiteto}', 'Drusa de {apellido}', 'El Jardín {epiteto}'],
        donde: (c) => (en(c, 'cristales', 'luminosa') ? 4.0 : (c.familia === 'exotico' || FUEGO(c) ? 1.2 : 0.4)) },
    roca_equilibrio: { kit: 'hg', peso: 0.7, firma: 'mineral', alcance: 4000, nombre: ['Roca {apodo}', 'Piedra de {apellido}', 'La Roca {epiteto}'] },
    crater: { kit: 'hg', peso: 0.8, firma: 'mineral', alcance: 7000, nombre: 'Cráter {apellido}' },
    fumarolas: { kit: 'hg', peso: 0.8, firma: 'termica', alcance: 6000, nombre: ['Fumarolas {epiteto}', 'Fumarolas de {apellido}', 'Los Humos {epiteto}'],
        donde: (c) => (FUEGO(c) ? 3.0 : (en(c, 'geiseres') ? 1.5 : 0.1)) },
    cueva: { kit: 'hg', peso: 0.8, firma: 'bio', alcance: 4000, nombre: ['Cueva {epiteto}', 'Cueva de {apellido}', 'La Boca {epiteto}'] },
    esqueleto: { kit: 'hg', peso: 0.7, firma: 'bio', alcance: 6000, nombre: 'Esqueleto del {bestia}',
        donde: (c) => (SECO(c) || en(c, 'sabana', 'pradera', 'salar', 'tundra') ? 1.8 : 0.5) },
    // ---------------------------------------------------------------- militar (hv_)
    tanque: { kit: 'hv', peso: 1.0, firma: 'metal', alcance: 6000, nombre: 'Blindado {codigo}' },
    bunker: { kit: 'hv', peso: 0.9, firma: 'metal', alcance: 5000, nombre: 'Búnker {codigo}' },
    trinchera: { kit: 'hv', peso: 0.7, firma: 'metal', alcance: 4000, nombre: 'Línea {apellido}' },
    torreta: { kit: 'hv', peso: 0.7, firma: 'energia', alcance: 6000, nombre: 'Batería caída {codigo}' },
    control: { kit: 'hv', peso: 0.7, firma: 'energia', alcance: 5000, nombre: 'Puesto de control {codigo}' },
    mech: { kit: 'hv', peso: 0.5, firma: 'metal', alcance: 8000, nombre: 'Andador «{nave}»' },
    // ---------------------------------------------------------------- ciencia y socorro (hs_)
    socorro: { kit: 'hs', peso: 1.0, firma: 'socorro', alcance: 9000, nombre: 'Baliza de socorro {codigo}' },
    dron: { kit: 'hs', peso: 0.9, firma: 'energia', alcance: 5000, nombre: 'Dron {codigo} caído' },
    muestreo: { kit: 'hs', peso: 0.9, firma: 'energia', alcance: 4000, nombre: 'Punto de muestreo {codigo}' },
    laboratorio: { kit: 'hs', peso: 0.7, firma: 'energia', alcance: 6000, nombre: 'Laboratorio de campaña {apellido}' },
    // ---------------------------------------------------------------- instalaciones en uso (hf_): peso 0, solo satelites
    planta_mineral: { kit: 'hf', peso: 0, firma: 'termica', alcance: 12000, nombre: ['Planta de mineral {apellido}', 'Lavadero {apellido}', 'Fundición {apellido}'] },
    cargadero: { kit: 'hf', peso: 0, firma: 'mineral', alcance: 10000, nombre: ['Cargadero {apellido}', 'Cargadero {codigo}', 'Acopios de {apellido}'] },
    granja: { kit: 'hf', peso: 0, firma: 'bio', alcance: 9000, nombre: ['Granja {apellido}', 'Hacienda {apellido}', 'Finca de los {apellido}'] },
    invernaderos: { kit: 'hf', peso: 0, firma: 'bio', alcance: 9000, nombre: ['Invernaderos {apellido}', 'Viveros {apellido}', 'Huertas {codigo}'] },
    terminal_portuaria: { kit: 'hf', peso: 0, firma: 'metal', alcance: 12000, nombre: ['Terminal de carga {apellido}', 'Muelle seco {codigo}', 'Grúas de {apellido}'] },
    parque_tanques: { kit: 'hf', peso: 0, firma: 'termica', alcance: 10000, nombre: ['Tanques de {apellido}', 'Parque de tanques {codigo}', 'Salazones {apellido}'] },
    observatorio: { kit: 'hf', peso: 0, firma: 'energia', alcance: 12000, nombre: ['Observatorio {apellido}', 'Observatorio {epiteto}', 'Estación {codigo}'] },
    radiotelescopio: { kit: 'hf', peso: 0, firma: 'energia', alcance: 14000, nombre: ['Radiotelescopios {apellido}', 'Escucha {codigo}', 'Antenas {epiteto}'] },
    centro_logistico: { kit: 'hf', peso: 0, firma: 'metal', alcance: 11000, nombre: ['Almacenes {apellido}', 'Centro logístico {codigo}', 'Naves de {apellido}'] },
    estacion_servicio: { kit: 'hf', peso: 0, firma: 'termica', alcance: 10000, nombre: ['Repostaje {apellido}', 'Estación de servicio {codigo}', 'Surtidor de {apellido}'] },
    caserio: { kit: 'hf', peso: 0, firma: 'termica', alcance: 8000, nombre: ['Caserío de los {apellido}', 'Casas de {apellido}', 'Cortijo {apellido}'] },
    parque_eolico: { kit: 'hf', peso: 0, firma: 'energia', alcance: 12000, nombre: ['Parque eólico {apellido}', 'Molinos de {apellido}', 'Aerogeneradores {codigo}'] },
    fortin: { kit: 'hf', peso: 0, firma: 'metal', alcance: 11000, nombre: ['Fortín {apellido}', 'Guarnición {codigo}', 'Cuartel de {apellido}'] },
    puesto_radar: { kit: 'hf', peso: 0, firma: 'energia', alcance: 14000, nombre: ['Puesto de radar {codigo}', 'Vigía {apellido}', 'Estación de alerta {codigo}'] },
};

/** Peso del tipo `t` en un sitio (ctx): 0 si no puede ir alli. */
function peso(t, ctx) {
    const T = TIPOS[t];
    const fam = FAM[ctx.familia] || FAM.templado;
    return T.peso * (fam[T.kit] || 1.0) * (T.donde ? T.donde(ctx) : 1.0);
}

// ---------------------------------------------------------------- nombres y textos

const NAVES = ['Albatros', 'Cormorán', 'Vela Gris', 'Martín Pescador', 'Garza Roja', 'Lucero', 'Alción', 'Petrel',
    'Fragata Azul', 'Golondrina', 'Halcón Viejo', 'Mirlo', 'Esperanza Tardía', 'Cigüeña', 'Ánade', 'Correlimos',
    'Charrán', 'Avefría', 'Zarapito', 'Paíño', 'Sal de Plata', 'Tercera Luna', 'Buen Viaje', 'Rumbo Norte',
    'Marisma', 'Candil', 'Faena', 'Tormentaria', 'Ojo de Buey', 'Pez Volador'];
const APELLIDOS = ['Varga', 'Osei', 'Lindqvist', 'Moreau', 'Kessel', 'Abara', 'Tanaka', 'Duarte', 'Novak', 'Ferreira',
    'Halloran', 'Ibsen', 'Quispe', 'Raskin', 'Sorensen', 'Vela', 'Zubiri', 'Okafor', 'Brandt', 'Castellví', 'Mbeki',
    'Aranda', 'Petrov', 'Nakamura', 'Ollanta', 'Saavedra', 'Keller', 'Ruiz-Tagle', 'Adeyemi', 'Lund', 'Ishikawa',
    'Montero', 'Dvořák', 'Achterberg', 'Benavides', 'Corvino', 'Harmsen', 'Iturbe', 'Kowal', 'Mendaro'];
const EPITETOS = ['de los Siete Ecos', 'del Último Sol', 'de la Marea Quieta', 'de los Que Esperan', 'del Viento Sordo',
    'de la Ceniza Blanca', 'de las Mil Voces', 'del Ojo Cerrado', 'de la Puerta Baja', 'del Silencio Largo',
    'de la Sed', 'del Primer Frío', 'de los Nombres Borrados', 'de la Luz Doblada', 'del Rumor', 'de las Dos Sombras',
    'del Paso Lento', 'de la Lluvia Seca', 'del Eco Roto', 'de los Hijos del Polvo', 'de la Espera', 'del Hueso Blanco',
    'de la Brasa Fría', 'del Agua Vieja'];
const APODOS = ['el Viejo', 'la Ronca', 'Tartamudo', 'la Puntual', 'el Gruñón', 'la Abuela', 'el Terco', 'Bostezo',
    'la Viuda', 'el Mudo', 'la Silbadora', 'Cascarrabias', 'el Insomne', 'la Tímida', 'el Obispo', 'Medianoche',
    'el Sastre', 'la Chismosa', 'Remolón', 'la Novia', 'el Contable', 'Siete Vidas', 'la Duquesa', 'el Sordo',
    'Madrugada', 'el Notario', 'la Coja', 'Tres Dedos'];
const BESTIAS = ['gran rumiante', 'leviatán de arena', 'coloso sin nombre', 'devorador de rocas', 'gigante de cuernos',
    'arador de las llanuras', 'pastor de las nubes', 'gusano de costillas', 'titán del valle', 'buey de ceniza'];
const SIGLAS = ['KX', 'TR', 'VL', 'AS', 'NB', 'QR', 'ZT', 'MO', 'HD', 'RX', 'LP', 'GE', 'OB', 'SY', 'CT', 'PW'];

// La bitacora de cada familia: frases sueltas que se combinan (2 por hito). {nombre} = el del hito.
const BITACORA = {
    hn: ['Último registro: «Perdemos altitud. Si alguien oye esto, no os acerquéis por el norte».',
        'La caja negra sigue grabando. Lleva años grabando viento.',
        'En el asiento del piloto, una taza. Alguien pensaba volver a por ella.',
        'El código de transpondedor no está en ningún registro oficial. Curioso.',
        'Las marcas del casco dicen que no se cayó: lo bajaron.',
        'Hay huellas alrededor, antiguas. Alguien vino antes que tú y se llevó lo bueno. Casi todo.',
        'El manifiesto de carga lista «material sensible». El material sensible no está.',
        'Una nota pegada al panel: «No toques el botón rojo». El botón rojo está pulsado.'],
    ha: ['El equipo aún emite un pitido cada once minutos, a nadie.',
        'El último técnico dejó escrito el turno siguiente. Nadie vino a cubrirlo.',
        'Los registros de tráfico se cortan de golpe, el mismo día, a la misma hora.',
        'Hay un mensaje en bucle, cifrado, de cuatro segundos. Lleva años repitiéndose.',
        'El libro de mantenimiento termina con una palabra: «otra vez».',
        'Alguien grabó sus iniciales en la base. Y debajo, una fecha que todavía no ha llegado.'],
    hc: ['Las brasas están frías, pero no tanto.',
        'Una olla, tres cuencos, dos cucharas. Cuentas que no salen.',
        'En la lona, a mano: «Volvemos con la lluvia».',
        'Un mapa dibujado en una piel, con una cruz que no coincide con nada que conozcas.',
        'Alguien dejó la radio encendida en un canal vacío. Por si acaso.',
        'Hay una apuesta escrita con tiza en una caja. La ganó «Tuerto». Nadie sabe a qué.'],
    hm: ['La veta se agotó o se asustaron: las dos cosas dejan el mismo silencio.',
        'El parte del último turno: «Ruidos en el nivel 3. Seguimos».',
        'Las vagonetas siguen cargadas. Nadie se va sin cobrar, salvo con prisa.',
        'Un casco con una pegatina de un equipo deportivo que ya no existe.',
        'El contrato de explotación tenía cincuenta años. Duró cuatro.'],
    hx: ['Los glifos repiten la misma figura: algo que mira hacia arriba.',
        'Nadie sabe quién lo levantó. Todos los que lo estudiaron discreparon con entusiasmo.',
        'La piedra está tibia al tacto, también de noche.',
        'A cierta hora, la sombra señala exactamente hacia la ciudad más cercana. O es casualidad, o no.',
        'Hay ofrendas recientes: monedas, un tornillo, una foto doblada.',
        'La inscripción traducida dice, más o menos: «Aquí no». No aclara qué.'],
    hg: ['El terreno cuenta su historia en capas. La de arriba eres tú, ahora mismo.',
        'Los prospectores lo marcaron en sus mapas como «bonito, no rentable».',
        'Hay una placa conmemorativa a medio enterrar. El nombre está ilegible.',
        'Huele a azufre y a algo dulce que prefieres no investigar.',
        'Alguien escribió en la roca: «Estuve aquí». Debajo, otra letra: «Y yo».'],
    hv: ['La munición sigue en su sitio. La guerra, no.',
        'En la pared, la cuenta de días con rayitas. Se para en 214.',
        'Un parte de situación sin enviar: «Sin novedad». Hubo novedad.',
        'Los blindajes llevan insignias de una facción que se disolvió antes de que nacieras.',
        'Las órdenes eran «mantener la posición». Se mantuvo. Ellos no.'],
    hf: ['Hay gente trabajando. Alguien levanta la mano al verte pasar y sigue a lo suyo.',
        'El encargado dice que por aquí no pasa nadie. Lo dice contento.',
        'En la puerta, un tablón con los turnos de la semana y un dibujo de un niño.',
        'Te ofrecen café. Es malo, pero está caliente y es gratis.',
        'Todo funciona con piezas de tres fabricantes distintos y mucha fe.',
        'Preguntas qué tal el año. «Mejor que el pasado», dicen. Del pasado no cuentan nada.',
        'Un cartel pintado a mano: «Se compra chatarra. Se vende de todo».',
        'El perro del sitio te sigue hasta la nave y se queda mirando cómo despegas.'],
    hs: ['El protocolo de la baliza pide auxilio en cuatro idiomas y en código. Nadie contestó en ninguno.',
        'Los sensores registraron algo a las 03:12. Después, nada. Ni siquiera el ruido de fondo.',
        'Las muestras están etiquetadas con cariño. Alguna con dibujitos.',
        'El último informe acaba a mitad de frase: «Hemos observado que el».',
        'Una pegatina en la puerta: «Cuidado: científicos trabajando (a veces)».'],
};

/** Nombre del hito con su plantilla y su azar. */
function nombre(t, az) {
    const T = TIPOS[t];
    const uno = (l) => l[Math.floor(az() * l.length) % l.length];
    const num = () => 2 + Math.floor(az() * 97);
    const plantilla = Array.isArray(T.nombre) ? uno(T.nombre) : T.nombre;
    return plantilla
        .replace('{nave}', uno(NAVES))
        .replace('{apellido}', uno(APELLIDOS))
        .replace('{epiteto}', uno(EPITETOS))
        .replace('{apodo}', uno(APODOS))
        .replace('{bestia}', uno(BESTIAS))
        .replace('{codigo}', `${uno(SIGLAS)}-${num()}`)
        .replace('{num}', String(num()));
}

/** Dos frases de bitacora distintas para el hito. */
function bitacora(t, az) {
    const l = BITACORA[TIPOS[t].kit] || [];
    if (l.length < 2) return l.slice();
    const i = Math.floor(az() * l.length) % l.length;
    let j = Math.floor(az() * (l.length - 1)) % (l.length - 1);
    if (j >= i) j++;
    return [l[i], l[j]];
}

// Como lo dice la IA de la nave (y el radar antes de identificarla).
const FIRMAS = {
    metal: 'un eco metálico', termica: 'una fuente de calor', energia: 'una emisión de energía',
    socorro: 'una baliza de socorro', mineral: 'una anomalía mineral', bio: 'una firma biológica',
    desconocida: 'algo que no sé clasificar',
};

module.exports = { KITS, FAM, TIPOS, FIRMAS, peso, nombre, bitacora };
