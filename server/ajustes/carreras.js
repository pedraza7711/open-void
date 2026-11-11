/**
 * Ajustes de las carreras de speeders (server/carreras_juego.js; el modo
 * carrera del speeder, client/scripts/Speeder.gd). Formato: ver server/ajustes.js.
 */
module.exports = [
    {
        id: 'carrera_inscripcion_s', grupo: 'Carreras de speeders', lado: 'servidor', env: 'NAVES_CARRERA_INSCRIPCION_S',
        nombre: 'Inscripción abierta', min: 10, max: 600, paso: 5, defecto: 45, unidad: 's',
        explica: 'Lo que tarda en salir una carrera desde que se abre: el tiempo para apuntarse, llegar a la parrilla y apostar.',
    },
    {
        id: 'carrera_exhibicion_s', grupo: 'Carreras de speeders', lado: 'servidor', env: 'NAVES_CARRERA_EXHIBICION_S',
        nombre: 'Carrera de la casa cada', min: 0, max: 3600, paso: 10, defecto: 150, unidad: 's',
        explica: 'Con alguien cerca de un circuito parado este rato, la casa abre una carrera (sus pilotos corren aunque nadie se apunte). 0 = nunca.',
    },
    {
        id: 'cantina_exhibicion_s', grupo: 'Carreras de speeders', lado: 'servidor', env: 'NAVES_CANTINA_EXHIBICION_S',
        nombre: 'Carrera para la cantina cada', min: 0, max: 3600, paso: 10, defecto: 60, unidad: 's',
        explica: 'Con alguien en la cantina de una ciudad, la casa abre una carrera en un circuito del sistema (por turnos) este rato después de acabar la anterior, aunque no haya nadie en el planeta. 0 = nunca.',
    },
    {
        id: 'cantina_inscripcion_s', grupo: 'Carreras de speeders', lado: 'servidor', env: 'NAVES_CANTINA_INSCRIPCION_S',
        nombre: 'Apuestas abiertas (cantina)', min: 10, max: 600, paso: 5, defecto: 60, unidad: 's',
        explica: 'Lo que dura la inscripción (y las apuestas) de las carreras que la casa abre para la cantina.',
    },
    {
        id: 'ruleta_apuestas_s', grupo: 'Cantina: ruleta', lado: 'servidor', env: 'NAVES_RULETA_APUESTAS_S',
        nombre: 'Tiempo para apostar', min: 5, max: 300, paso: 5, defecto: 30, unidad: 's',
        explica: 'Lo que dura cada ronda de apuestas en la ruleta de la cantina antes del «no va más».',
    },
    {
        id: 'ruleta_min', grupo: 'Cantina: ruleta', lado: 'servidor',
        nombre: 'Ficha mínima', min: 1, max: 10000, paso: 1, defecto: 10, unidad: 'CR',
        explica: 'Lo menos que se puede poner en una casilla (en las anunciadas, por ficha).',
    },
    {
        id: 'ruleta_max_dentro', grupo: 'Cantina: ruleta', lado: 'servidor',
        nombre: 'Máximo por casilla de dentro', min: 10, max: 1000000, paso: 10, defecto: 1000, unidad: 'CR',
        explica: 'Lo más que un piloto puede tener en una misma casilla de dentro (pleno, caballo, transversal, cuadro, seisena) en una ronda.',
    },
    {
        id: 'ruleta_max_fuera', grupo: 'Cantina: ruleta', lado: 'servidor',
        nombre: 'Máximo por casilla de fuera', min: 10, max: 1000000, paso: 10, defecto: 5000, unidad: 'CR',
        explica: 'Lo más que un piloto puede tener en docenas, columnas o suertes sencillas (rojo/negro, par/impar, falta/pasa) en una ronda.',
    },
    {
        id: 'ruleta_max_ronda', grupo: 'Cantina: ruleta', lado: 'servidor',
        nombre: 'Máximo por ronda', min: 10, max: 10000000, paso: 10, defecto: 20000, unidad: 'CR',
        explica: 'Lo más que un piloto puede tener apostado en total en una ronda de la ruleta.',
    },
    {
        id: 'tragaperras_rtp', grupo: 'Cantina: tragaperras', lado: 'servidor', env: 'NAVES_TRAGAPERRAS_RTP',
        nombre: 'Retorno al jugador (RTP)', min: 50, max: 99.5, paso: 0.5, defecto: 95, unidad: '%',
        explica: 'Lo que devuelven las tragaperras, a la larga, de cada 100 CR apostados (contando el bote). Se ajustan todos los premios de la tabla para que salga esto. El resto se lo queda la casa.',
    },
    {
        id: 'tragaperras_min_linea', grupo: 'Cantina: tragaperras', lado: 'servidor',
        nombre: 'Apuesta mínima por línea', min: 1, max: 1000, paso: 1, defecto: 1, unidad: 'CR',
        explica: 'Lo menos que se puede apostar en cada línea (la tirada cuesta esto por las líneas jugadas: 1, 5, 10, 15 o 20).',
    },
    {
        id: 'tragaperras_max_linea', grupo: 'Cantina: tragaperras', lado: 'servidor',
        nombre: 'Apuesta máxima por línea', min: 1, max: 100000, paso: 1, defecto: 50, unidad: 'CR',
        explica: 'Lo más que se puede apostar en cada línea. Con 20 líneas, la tirada más cara es 20 veces esto.',
    },
    {
        id: 'tragaperras_bote_pct', grupo: 'Cantina: tragaperras', lado: 'servidor',
        nombre: 'Parte de cada apuesta que va al bote', min: 0, max: 10, paso: 0.1, defecto: 1, unidad: '%',
        explica: 'De cada tirada pagada, este tanto por ciento va al bote de la cantina (sale del RTP, no se suma).',
    },
    {
        id: 'tragaperras_bote_base', grupo: 'Cantina: tragaperras', lado: 'servidor',
        nombre: 'Semilla del bote', min: 0, max: 10000000, paso: 100, defecto: 2000, unidad: 'CR',
        explica: 'Con lo que vuelve a empezar el bote cuando alguien se lo lleva (lo pone la casa).',
    },
    {
        id: 'tragaperras_bote_cada', grupo: 'Cantina: tragaperras', lado: 'servidor', env: 'NAVES_TRAGAPERRAS_BOTE_CADA',
        nombre: 'El bote sale, de media, cada', min: 100, max: 100000000, paso: 1000, defecto: 300000, unidad: 'CR jugados',
        explica: 'Cada tirada se lleva el bote con probabilidad apuesta / esto: a más apuesta, más probable. Más alto = sale menos y crece más.',
    },
    {
        id: 'carrera_cuota_mult', grupo: 'Carreras de speeders', lado: 'servidor',
        nombre: 'Cuota de inscripción', min: 0, max: 10, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Multiplica lo que cuesta correr (150, 600 o 2000 CR según la categoría del circuito).',
    },
    {
        id: 'carrera_patrocinio_mult', grupo: 'Carreras de speeders', lado: 'servidor',
        nombre: 'Patrocinio de la bolsa', min: 0, max: 20, paso: 0.1, defecto: 1, unidad: '×',
        explica: 'Lo que pone la casa en la bolsa además de las cuotas (400, 2000 u 8000 CR según la categoría). Más = premios más jugosos.',
    },
    {
        id: 'carrera_apuesta_max', grupo: 'Carreras de speeders', lado: 'servidor',
        nombre: 'Apuesta máxima por carrera', min: 10, max: 1000000, paso: 10, defecto: 5000, unidad: 'CR',
        explica: 'Lo más que puede apostar un piloto en una misma carrera.',
    },
    {
        id: 'carrera_npc_ritmo', grupo: 'Carreras de speeders', lado: 'servidor',
        nombre: 'Ritmo de los pilotos de la casa', min: 0.5, max: 1.3, paso: 0.01, defecto: 1, unidad: '×',
        explica: 'Multiplica la velocidad de los pilotos de la casa en cada punto. Más alto = más difíciles de ganar.',
    },
    {
        id: 'carrera_npc_errores', grupo: 'Carreras de speeders', lado: 'servidor',
        nombre: 'Errores de los pilotos de la casa', min: 0, max: 5, paso: 0.1, defecto: 1, unidad: '×',
        explica: 'Cuántas veces se abren en una curva cerrada y pierden tiempo. 0 = nunca fallan.',
    },
    {
        id: 'carrera_choque_freno', grupo: 'Carreras de speeders', lado: 'cliente',
        nombre: 'Castigo por chocar en carrera', min: 0, max: 1, paso: 0.05, defecto: 0.45, unidad: '',
        explica: 'Lo que se pierde de velocidad, además del golpe, al chocar contra una roca o un arco en carrera (0,45 = un 45 %).',
    },
    {
        id: 'carrera_choque_aturde', grupo: 'Carreras de speeders', lado: 'cliente',
        nombre: 'Aturdido tras chocar', min: 0, max: 5, paso: 0.1, defecto: 0.9, unidad: 's',
        explica: 'Segundos que el speeder tarda en volver a acelerar a tope tras un choque fuerte en carrera.',
    },
];
