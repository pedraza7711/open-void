/**
 * Ajustes de los eventos del mundo: cada cuanto se sortea uno, cuanto dura cada tipo, cuanto
 * mueven los precios y el director que encadena campañas. Formato: ver server/ajustes.js.
 *
 * Las duraciones son las "de fabrica" de cada tipo: un evento creado a mano desde el mando con su
 * propia duracion la conserva.
 */
const H = 3600000;
const M = 60000;

module.exports = [
    // ------------------------------------------------------------ sorteo
    {
        id: 'eventos_intervalo_min', grupo: 'Sorteo de eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'INTERVALO_SORTEO_MS', mult: M,
        nombre: 'Cada cuánto se sortea un evento', min: 1, max: 240, paso: 1, defecto: 10, unidad: 'min',
        explica: 'Cada tantos minutos el servidor se plantea si sacar un evento nuevo (hallazgo, escasez, batalla, convoy...).',
    },
    {
        id: 'eventos_probabilidad', grupo: 'Sorteo de eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'PROBABILIDAD_SORTEO',
        nombre: 'Probabilidad en cada sorteo', min: 0, max: 1, paso: 0.05, defecto: 0.25, unidad: '',
        explica: 'Probabilidad de que salga evento en cada sorteo. Con 10 min y 0,25 sale uno cada 40 minutos de media. 0 = no salen solos.',
    },
    {
        id: 'eventos_max_vivos', grupo: 'Sorteo de eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'MAX_VIVOS',
        nombre: 'Eventos a la vez', min: 0, max: 50, paso: 1, defecto: 5, unidad: '',
        explica: 'Con tantos eventos en curso en el mundo no se sortean más.',
    },
    {
        id: 'eventos_demanda', grupo: 'Sorteo de eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'DEMANDA_POR_DEFECTO',
        nombre: 'Lo que falta en una escasez', min: 10, max: 10000, paso: 10, defecto: 600, unidad: 'u',
        explica: 'Unidades que le faltan a una ciudad en escasez cuando no se dice otra cosa (unas treinta bodegas).',
    },
    {
        id: 'eventos_mod_min', grupo: 'Sorteo de eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'MOD_MINIMO',
        nombre: 'Precio mínimo por eventos', min: 0.05, max: 1, paso: 0.05, defecto: 0.25, unidad: '×',
        explica: 'Por muchos eventos que se acumulen sobre una ciudad, un precio no baja de esta fracción…',
    },
    {
        id: 'eventos_mod_max', grupo: 'Sorteo de eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'MOD_MAXIMO',
        nombre: 'Precio máximo por eventos', min: 1, max: 10, paso: 0.1, defecto: 3, unidad: '×',
        explica: '…ni sube de esto.',
    },
    // ------------------------------------------------------------ duraciones
    {
        id: 'ev_hallazgo_h', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'EFECTO_POR_DEFECTO_MS', mult: H,
        nombre: 'Hallazgo de asteroides', min: 0.1, max: 48, paso: 0.1, defecto: 2, unidad: 'h',
        explica: 'Horas que dura un cinturón descubierto.',
    },
    {
        id: 'ev_hallazgo_recup_h', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'RECUPERACION_POR_DEFECTO_MS', mult: H,
        nombre: 'Hallazgo: vuelta del precio', min: 0, max: 168, paso: 0.5, defecto: 24, unidad: 'h',
        explica: 'Después, horas que tarda el precio de ese mineral en volver a la normalidad.',
    },
    {
        id: 'ev_escasez_h', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'ESCASEZ_EFECTO_MS', mult: H,
        nombre: 'Escasez', min: 0.1, max: 48, paso: 0.1, defecto: 3, unidad: 'h',
        explica: 'Horas que una ciudad en escasez paga de más.',
    },
    {
        id: 'ev_escasez_recup_h', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'ESCASEZ_RECUPERACION_MS', mult: H,
        nombre: 'Escasez: vuelta del precio', min: 0, max: 168, paso: 0.5, defecto: 8, unidad: 'h',
        explica: 'Y lo que tarda en volver el precio.',
    },
    {
        id: 'ev_batalla_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'BATALLA_EFECTO_MS', mult: M,
        nombre: 'Batalla (plazo máximo)', min: 1, max: 600, paso: 1, defecto: 30, unidad: 'min',
        explica: 'Una batalla suele decidirse en cinco minutos; esto es lo más que puede durar si ningún bando cae.',
    },
    {
        id: 'ev_batalla_recup_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'BATALLA_RECUPERACION_MS', mult: M,
        nombre: 'Batalla: vuelta a la normalidad', min: 0, max: 600, paso: 1, defecto: 10, unidad: 'min',
        explica: 'Minutos hasta que todo vuelve a su sitio tras la batalla.',
    },
    {
        id: 'ev_patrulla_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'PATRULLA_EFECTO_MS', mult: M,
        nombre: 'Patrulla pirata', min: 1, max: 600, paso: 1, defecto: 40, unidad: 'min',
        explica: 'Tiempo que tiene el piloto para limpiar o esquivar una patrulla antes de que se disperse sola.',
    },
    {
        id: 'ev_patrulla_recup_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'PATRULLA_RECUPERACION_MS', mult: M,
        nombre: 'Patrulla: vuelta a la normalidad', min: 0, max: 600, paso: 1, defecto: 5, unidad: 'min',
        explica: 'Minutos de recuperación tras una patrulla.',
    },
    {
        id: 'ev_convoy_h', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'CONVOY_EFECTO_MS', mult: H,
        nombre: 'Convoy de suministro', min: 0.1, max: 48, paso: 0.1, defecto: 2, unidad: 'h',
        explica: 'Horas que dura el efecto de un convoy que llega a una ciudad (abarata lo que trae).',
    },
    {
        id: 'ev_convoy_recup_h', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'CONVOY_RECUPERACION_MS', mult: H,
        nombre: 'Convoy: vuelta del precio', min: 0, max: 168, paso: 0.5, defecto: 10, unidad: 'h',
        explica: 'Horas que tarda el precio en volver tras el convoy.',
    },
    {
        id: 'ev_socorro_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'SOCORRO_EFECTO_MS', mult: M,
        nombre: 'Llamada de socorro', min: 1, max: 600, paso: 1, defecto: 20, unidad: 'min',
        explica: 'Minutos que hay para atender una llamada de socorro: es breve a propósito, la prisa es lo que la hace un socorro.',
    },
    {
        id: 'ev_socorro_recup_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'SOCORRO_RECUPERACION_MS', mult: M,
        nombre: 'Socorro: recuperación', min: 0, max: 600, paso: 1, defecto: 10, unidad: 'min',
        explica: 'Minutos de recuperación tras un socorro.',
    },
    {
        id: 'ev_derelicto_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'DERELICTO_EFECTO_MS', mult: M,
        nombre: 'Estación abandonada', min: 5, max: 1440, paso: 5, defecto: 90, unidad: 'min',
        explica: 'Minutos que sigue en el mapa una estación abandonada (si hay alguien dentro no se borra).',
    },
    {
        id: 'ev_derelicto_reposicion_min', grupo: 'Duración de los eventos', lado: 'servidor', archivo: 'server/eventos.js', c: 'DERELICTO_REPOSICION_MS', mult: M,
        nombre: 'Nueva estación abandonada a los', min: 0.5, max: 240, paso: 0.5, defecto: 2, unidad: 'min',
        explica: 'Cuando caduca la última estación abandonada, el servidor pone otra a los tantos minutos.',
    },
    // ------------------------------------------------------------ director
    {
        id: 'director_prob_calma', grupo: 'Director de campañas', lado: 'servidor', archivo: 'server/director.js', c: 'PROB_CALMA',
        nombre: 'Probabilidad de una calma larga', min: 0, max: 1, paso: 0.05, defecto: 0.15, unidad: '',
        explica: 'De vez en cuando el director deja un rato largo sin nada: un mundo que nunca descansa también se vuelve ruido.',
    },
    {
        id: 'director_prob_con_jugadores', grupo: 'Director de campañas', lado: 'servidor', archivo: 'server/director.js', c: 'PROB_CON_JUGADORES',
        nombre: 'Eventos donde hay pilotos', min: 0, max: 1, paso: 0.05, defecto: 0.7, unidad: '',
        explica: 'Parte de los eventos que cae en un sistema con jugadores dentro; el resto, en uno vacío. 1 = solo donde hay gente; 0 = solo donde no hay nadie. Si todos los sistemas están igual, no cuenta.',
    },
    {
        id: 'director_arcos_dia', grupo: 'Director de campañas', lado: 'servidor', archivo: 'server/director.js', c: 'MAX_ARCOS_DIA',
        nombre: 'Campañas por día', min: 0, max: 200, paso: 1, defecto: 22, unidad: '',
        explica: 'Tope de historias encadenadas que el director pone en marcha en 24 horas.',
    },
    {
        id: 'director_reintento_min', grupo: 'Director de campañas', lado: 'servidor', archivo: 'server/director.js', c: 'REINTENTO_MIN',
        nombre: 'Si el mundo está lleno, mirar a los', min: 1, max: 120, paso: 1, defecto: 5, unidad: 'min',
        explica: 'Con el mundo lleno de eventos, el director vuelve a intentarlo a los tantos minutos.',
    },
    {
        id: 'flota_entre_altas_s', grupo: 'Director de campañas', lado: 'servidor', archivo: 'server/npc_flota.js', c: 'ENTRE_ALTAS_MS', mult: 1000,
        nombre: 'Separación entre naves NPC de un evento', min: 1, max: 600, paso: 1, defecto: 25, unidad: 's',
        explica: 'Las naves NPC de un mismo evento van apareciendo con esta separación, para que no lleguen en formación.',
    },
];
