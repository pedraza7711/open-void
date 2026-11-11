/**
 * Ajustes de las ayudas para nuevos jugadores (server/novato.js): la guia del primer dia, los
 * hitos, la proteccion del novato y las gracias. Formato: ver server/ajustes.js.
 */
module.exports = [
    {
        id: 'novato_horas', grupo: 'Nuevos jugadores', lado: 'servidor', archivo: 'server/novato.js',
        nombre: 'Horas de novato', min: 0, max: 50, paso: 0.5, defecto: 3, unidad: 'h',
        explica: 'Horas de juego (conectado) que una cuenta nueva lleva la marca 🌱: mientras tanto, morir no le quita la carga propia y los piratas no le atacan en alta seguridad. 0 = sin protección.',
    },
    {
        id: 'novato_seguridad_piratas', grupo: 'Nuevos jugadores', lado: 'servidor', archivo: 'server/novato.js',
        nombre: 'Seguridad donde los piratas respetan al novato', min: 0, max: 1.1, paso: 0.1, defecto: 0.9, unidad: '',
        explica: 'En los sistemas con esta seguridad o más (los del centro del mapa) los piratas no atacan a los novatos. Más bajo = los protege en más sitios; 1,1 = en ninguno.',
    },
    {
        id: 'novato_premio_guia', grupo: 'Nuevos jugadores', lado: 'servidor', archivo: 'server/novato.js',
        nombre: 'Premio por acabar la guía', min: 0, max: 20000, paso: 50, defecto: 1000, unidad: 'cr',
        explica: 'Lo que cobra el piloto al completar los siete pasos del primer día (además de los hitos de cada paso).',
    },
    {
        id: 'novato_premio_hitos', grupo: 'Nuevos jugadores', lado: 'servidor', archivo: 'server/novato.js',
        nombre: 'Multiplicador de los premios de hitos', min: 0, max: 5, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Multiplica el premio de cada hito (primera venta 150 cr, primera casa 500 cr...). 0 = los hitos no pagan.',
    },
    {
        id: 'novato_gracias_premio', grupo: 'Nuevos jugadores', lado: 'servidor', archivo: 'server/novato.js',
        nombre: 'Premio por unas gracias', min: 0, max: 5000, paso: 10, defecto: 250, unidad: 'cr',
        explica: 'Lo que cobra un veterano cuando un novato le da las gracias con /gracias.',
    },
    {
        id: 'novato_gracias_max', grupo: 'Nuevos jugadores', lado: 'servidor', archivo: 'server/novato.js',
        nombre: 'Gracias por novato', min: 0, max: 50, paso: 1, defecto: 5, unidad: '',
        explica: 'Cuántos pilotos distintos puede agradecer cada novato. Pocas, para que no se use como fábrica de créditos.',
    },
];
