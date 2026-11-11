/**
 * Lo que el clima de las comarcas hace en el juego (server/clima.js; la cuenta de los episodios
 * esta en visual.js: clima_ventana_s y clima_prob). Formato: ver server/ajustes.js.
 */
module.exports = [
    {
        id: 'clima_ventisca_radar', grupo: 'Clima y oleaje', lado: 'ambos', archivo: 'server/clima.js', c: 'VENTISCA_RADAR',
        tambien: [{ archivo: 'client/scripts/AmbientePlaneta.gd', c: 'VENTISCA_RADAR' }],
        nombre: 'Radar en plena ventisca', min: 0, max: 1, paso: 0.05, defecto: 0.35, unidad: '',
        explica: 'Fracción del alcance que les queda al radar del speeder y al escáner de salvamento (restos, zulos, alijos) '
            + 'en lo peor de una ventisca. 1 = la ventisca no les afecta.',
    },
    {
        id: 'clima_temporal_consumo', grupo: 'Clima y oleaje', lado: 'servidor', archivo: 'server/clima.js', c: 'TEMPORAL_CONSUMO',
        nombre: 'Gasto de los pueblos con temporal', min: 1, max: 10, paso: 0.25, defecto: 3, unidad: '×',
        explica: 'En lo peor de una tormenta, llovizna o ventisca, los pueblos de esa comarca gastan sus existencias '
            + 'estas veces más deprisa, y sus contratos acaban saliendo como DEMANDA URGENTE.',
    },
    {
        id: 'clima_salv_prob', grupo: 'Clima y oleaje', lado: 'servidor', archivo: 'server/clima.js', c: 'CLIMA_SALV_PROB',
        nombre: 'Restos tras una tormenta', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '',
        explica: 'Al acabar una tormenta de polvo o una ventisca, probabilidad de que en esa comarca de cada planeta '
            + 'aparezcan restos o un zulo (van aparte del tope normal de salvamento).',
    },
    {
        id: 'clima_salv_max', grupo: 'Clima y oleaje', lado: 'servidor', archivo: 'server/clima.js', c: 'CLIMA_SALV_MAX',
        nombre: 'Incidentes del clima por planeta', min: 0, max: 10, paso: 1, defecto: 2, unidad: '',
        explica: 'Cuántos incidentes dejados por el clima puede haber a la vez en un planeta. 0 = el clima no deja ninguno.',
    },
    {
        id: 'radio_tiempo_min', grupo: 'Programación de la radio', lado: 'servidor', archivo: 'server/radio/emisora.js', c: 'TIEMPO_MIN',
        nombre: 'El parte del tiempo cada', min: 0, max: 240, paso: 1, defecto: 20, unidad: 'min',
        explica: 'Cada cuántos minutos el locutor anuncia las tormentas, brumas y ventiscas que vienen en comarcas con pueblos. 0 = nunca.',
    },
];
