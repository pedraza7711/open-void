/**
 * Ajustes sueltos del mundo: estaciones, bases del desierto, cajas de carga, la torre de control
 * y la IA de la nave (lo que decide el servidor). Formato: ver server/ajustes.js.
 */
module.exports = [
    {
        id: 'estacion_acople', grupo: 'Estaciones', lado: 'servidor', archivo: 'server/juego/estaciones.js', c: 'ALCANCE_ACOPLE',
        nombre: 'Distancia para acoplarse', min: 20, max: 5000, paso: 10, defecto: 250, unidad: 'm',
        explica: 'A cuánto hay que acercarse con la nave a una estación para acoplarse.',
    },
    {
        id: 'estacion_max_dentro', grupo: 'Estaciones', lado: 'servidor', archivo: 'server/estaciones.js', c: 'MAX_DENTRO',
        nombre: 'Pilotos a la vez en una estación abandonada', min: 1, max: 50, paso: 1, defecto: 6, unidad: '',
        explica: 'Cuántos pilotos pueden estar dentro de la misma estación abandonada.',
    },
    {
        id: 'base_limpia_min', grupo: 'Bases del desierto', lado: 'servidor', archivo: 'server/bases_mundo.js', c: 'LIMPIA_MS', mult: 60000,
        env: 'NAVES_BASE_LIMPIA_MS',
        nombre: 'Base limpia: se repuebla a los', min: 1, max: 1440, paso: 1, defecto: 20, unidad: 'min',
        explica: 'Minutos que una base vaciada de guardias sigue vacía antes de volver a llenarse.',
    },
    {
        id: 'base_mudanza_min', grupo: 'Bases del desierto', lado: 'servidor', archivo: 'server/bases_mundo.js', c: 'MUDANZA_MS', mult: 60000,
        env: 'NAVES_BASE_MUDANZA_MS',
        nombre: 'La base se muda a los', min: 1, max: 1440, paso: 1, defecto: 30, unidad: 'min',
        explica: 'Minutos tras vaciarla hasta que la base se traslada a otro sitio del planeta.',
    },
    {
        id: 'cajas_alcance', grupo: 'Cajas de carga', lado: 'servidor', archivo: 'server/juego/cajas.js', c: 'ALCANCE_CAJA',
        nombre: 'Distancia para coger una caja', min: 1, max: 20, paso: 0.1, defecto: 4, unidad: 'm',
        explica: 'A qué distancia a pie se puede levantar o soltar una caja (el juego usa 2,2 m; esto es la holgura del servidor por la latencia).',
    },
    {
        id: 'cajas_alcance_nave', grupo: 'Cajas de carga', lado: 'servidor', archivo: 'server/juego/cajas.js', c: 'ALCANCE_NAVE',
        nombre: 'Distancia a la nave al estibar', min: 5, max: 500, paso: 1, defecto: 45, unidad: 'm',
        explica: 'Lo más lejos de su nave que puede estar quien coloca cajas en la bodega.',
    },
    {
        id: 'cajas_purga_dias', grupo: 'Cajas de carga', lado: 'servidor', archivo: 'server/cajas.js', c: 'PURGA_DIAS',
        nombre: 'Cajas abandonadas se borran a los', min: 1, max: 365, paso: 1, defecto: 7, unidad: 'días',
        explica: 'Días que una caja olvidada en el suelo o en un muelle sigue en el mundo.',
    },
    {
        id: 'torre_pausa_intrusion_s', grupo: 'Torre de control', lado: 'servidor', archivo: 'server/torre/index.js', c: 'PAUSA_INTRUSION_MS', mult: 1000,
        nombre: 'Repetir el aviso de intrusión cada', min: 5, max: 600, paso: 5, defecto: 25, unidad: 's',
        explica: 'Si una nave sin autorización sigue en la zona de la plataforma, la torre repite el aviso cada tantos segundos.',
    },
    {
        id: 'ia_impacto_brusco', grupo: 'IA de la nave', lado: 'servidor', archivo: 'server/ia_nave/index.js', c: 'IMPACTO_BRUSCO',
        nombre: 'Aterrizaje brusco a partir de', min: 1, max: 50, paso: 0.5, defecto: 6, unidad: 'm/s',
        explica: 'Si la nave toca el suelo más rápido que esto, la IA lo comenta (y lo apunta como aterrizaje brusco).',
    },
    {
        id: 'hito_pago_registro', grupo: 'Hitos', lado: 'servidor', archivo: 'server/hitos_juego.js',
        nombre: 'Pago por registrar un hito', min: 0, max: 5000, paso: 10, defecto: 120, unidad: 'cr',
        explica: 'Créditos de exploración la primera vez que un piloto llega a un hito (restos, antenas, campamentos...).',
    },
    {
        id: 'hito_pago_primero', grupo: 'Hitos', lado: 'servidor', archivo: 'server/hitos_juego.js',
        nombre: 'Prima al primero del servidor', min: 0, max: 20000, paso: 10, defecto: 400, unidad: 'cr',
        explica: 'Lo que se paga de más si nadie en el servidor había registrado ese hito (queda su nombre).',
    },
    {
        id: 'hito_rebrote_dias', grupo: 'Hitos', lado: 'servidor', archivo: 'server/hitos_juego.js',
        nombre: 'Un hito vuelve a dar botín a los', min: 0.01, max: 60, paso: 0.01, defecto: 3, unidad: 'días',
        explica: 'Cada piloto puede recoger lo que hay en un hito una vez cada tantos días.',
    },
    {
        id: 'hito_alcance_registro', grupo: 'Hitos', lado: 'servidor', archivo: 'server/hitos_juego.js',
        nombre: 'Distancia para registrar un hito', min: 10, max: 1000, paso: 5, defecto: 150, unidad: 'm',
        explica: 'A qué distancia del centro del hito hay que estar (a pie, en speeder o con la nave posada).',
    },
    {
        id: 'hito_alcance_recoger', grupo: 'Hitos', lado: 'servidor', archivo: 'server/hitos_juego.js',
        nombre: 'Distancia para recoger en un hito', min: 1, max: 60, paso: 0.5, defecto: 10, unidad: 'm',
        explica: 'A qué distancia (a pie) de la pieza principal del hito se recoge el botín.',
    },
];
