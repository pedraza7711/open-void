/**
 * Ajustes de la programacion de la radio del mundo (lo que decide el servidor). El volumen y la
 * estatica de la radio en la cabina estan en sonido.js. Formato: ver server/ajustes.js.
 */
module.exports = [
    {
        id: 'radio_suceso_caduca_min', grupo: 'Programación de la radio', lado: 'servidor', archivo: 'server/radio/emisora.js', c: 'SUCESO_CADUCA_MS', mult: 60000,
        nombre: 'Lo de los pilotos deja de ser noticia a los', min: 1, max: 240, paso: 1, defecto: 20, unidad: 'min',
        explica: 'Lo que hace un piloto (una recompensa, un derribo...) se cuenta en antena si da tiempo en estos minutos; después ya no.',
    },
    {
        id: 'radio_sucesos_max', grupo: 'Programación de la radio', lado: 'servidor', archivo: 'server/radio/emisora.js', c: 'SUCESOS_MAX',
        nombre: 'Sucesos esperando turno', min: 0, max: 50, paso: 1, defecto: 4, unidad: '',
        explica: 'Cuántos sucesos de pilotos esperan como mucho para ser contados. Con muchos pilotos la radio no puede contarlo todo.',
    },
    {
        id: 'radio_dedicatorias_max', grupo: 'Programación de la radio', lado: 'servidor', archivo: 'server/radio/emisora.js', c: 'DEDICATORIAS_MAX',
        nombre: 'Dedicatorias esperando turno', min: 0, max: 50, paso: 1, defecto: 3, unidad: '',
        explica: 'Cuántas dedicatorias de pilotos esperan como mucho a ser leídas.',
    },
    {
        id: 'radio_dedicatoria_espera_min', grupo: 'Programación de la radio', lado: 'servidor', archivo: 'server/radio/dedicatorias.js', c: 'ESPERA_MS', mult: 60000,
        nombre: 'Una dedicatoria cada', min: 0, max: 240, paso: 1, defecto: 10, unidad: 'min',
        explica: 'Minutos que tiene que esperar un piloto entre dos dedicatorias.',
    },
    {
        id: 'radio_dedicatoria_largo', grupo: 'Programación de la radio', lado: 'ambos', archivo: 'server/radio/dedicatorias.js', c: 'LARGO_MAX',
        tambien: [{ archivo: 'client/scripts/Radio.gd', c: 'DEDICATORIA_MAX' }],
        nombre: 'Largo máximo de una dedicatoria', min: 20, max: 500, paso: 10, defecto: 140, unidad: 'letras',
        explica: 'Las dedicatorias más largas no se admiten (el locutor las lee enteras).',
    },
    {
        id: 'radio_silencio_s', grupo: 'Programación de la radio', lado: 'servidor', archivo: 'server/radio/emisora.js', c: 'SILENCIO_MS', mult: 1000,
        nombre: 'Silencio si no hay nada que poner', min: 1, max: 600, paso: 1, defecto: 30, unidad: 's',
        explica: 'Si la radio se queda sin nada que emitir, espera esto antes de volver a mirar.',
    },
];
