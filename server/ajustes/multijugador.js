/**
 * Ajustes del multijugador: chat, escuadrones y amigos, vuelo en formacion, comercio entre
 * pilotos y contenedores de botin. Formato: ver server/ajustes.js.
 */
module.exports = [
    // ------------------------------------------------------------ chat
    {
        tambien: [{ archivo: 'client/scripts/Chat.gd', c: 'LARGO_MAX' }],
        id: 'chat_largo_max', grupo: 'Chat', lado: 'ambos', archivo: 'server/chat.js', c: 'LARGO_MAX',
        nombre: 'Largo máximo de un mensaje', min: 20, max: 2000, paso: 10, defecto: 300, unidad: 'letras',
        explica: 'Los mensajes más largos se cortan.',
    },
    {
        id: 'chat_cerca_m', grupo: 'Chat', lado: 'servidor', archivo: 'server/chat.js', c: 'CERCA_M',
        nombre: 'Alcance del canal local', min: 50, max: 100000, paso: 50, defecto: 5000, unidad: 'm',
        explica: 'El canal "cerca" llega a los pilotos que estén a menos de esta distancia.',
    },
    {
        id: 'chat_espera_comercio_s', grupo: 'Chat', lado: 'servidor', archivo: 'server/chat.js', c: 'ESPERA_COMERCIO_MS', mult: 1000,
        nombre: 'Espera en el canal de comercio', min: 0, max: 600, paso: 5, defecto: 30, unidad: 's',
        explica: 'Segundos que tiene que esperar un piloto entre dos anuncios en el canal de comercio.',
    },
    {
        id: 'chat_rafaga', grupo: 'Chat', lado: 'servidor', archivo: 'server/chat.js', c: 'RAFAGA',
        nombre: 'Mensajes por ráfaga', min: 1, max: 50, paso: 1, defecto: 5, unidad: '',
        explica: 'Antispam: como mucho tantos mensajes seguidos…',
    },
    {
        id: 'chat_rafaga_s', grupo: 'Chat', lado: 'servidor', archivo: 'server/chat.js', c: 'RAFAGA_MS', mult: 1000,
        nombre: 'Ventana de la ráfaga', min: 1, max: 120, paso: 1, defecto: 10, unidad: 's',
        explica: '…en esta ventana de segundos.',
    },
    // ------------------------------------------------------------ escuadron
    {
        id: 'grupo_max', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/grupos.js', c: 'MAX_MIEMBROS',
        nombre: 'Pilotos por escuadrón', min: 2, max: 20, paso: 1, defecto: 5, unidad: '',
        explica: 'Cuántos pilotos caben en un escuadrón.',
    },
    {
        id: 'grupo_invitacion_s', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/grupos.js', c: 'INVITACION_MS', mult: 1000,
        nombre: 'Caducidad de una invitación', min: 10, max: 3600, paso: 10, defecto: 120, unidad: 's',
        explica: 'Segundos que dura una invitación a escuadrón sin contestar.',
    },
    {
        id: 'amigos_max', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/grupos.js', c: 'AMIGOS_MAX',
        nombre: 'Amigos por piloto', min: 5, max: 1000, paso: 5, defecto: 100, unidad: '',
        explica: 'Tamaño máximo de la lista de amigos.',
    },
    {
        tambien: [{ archivo: 'client/scripts/MainManager.gd', c: 'FORMACION_SEPARACION' }],
        id: 'formacion_separacion', grupo: 'Escuadrones y formación', lado: 'ambos', archivo: 'server/formacion.js', c: 'SEPARACION_DEF',
        nombre: 'Separación en formación', min: 15, max: 300, paso: 1, defecto: 50, unidad: 'm',
        explica: 'Distancia en diagonal entre una nave y la de delante en la V, si el líder no dice otra.',
    },
    {
        id: 'formacion_alcance', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/formacion.js', c: 'ALCANCE',
        nombre: 'Alcance para pedir formación', min: 500, max: 200000, paso: 500, defecto: 20000, unidad: 'm',
        explica: 'Más lejos que esto del líder no se puede pedir ponerse en formación.',
    },
    {
        id: 'formacion_ganancia', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/formacion.js', c: 'GANANCIA',
        nombre: 'Fuerza de la corrección', min: 0.1, max: 10, paso: 0.1, defecto: 1.2, unidad: '1/s',
        explica: 'Lo que corrige el seguidor por cada metro que está fuera de su hueco. Más alto = se coloca antes (y más brusco).',
    },
    {
        id: 'formacion_correccion_max', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/formacion.js', c: 'CORRECCION_MAX',
        nombre: 'Velocidad máxima de corrección', min: 5, max: 1000, paso: 5, defecto: 150, unidad: 'm/s',
        explica: 'Tope de la velocidad extra con la que el seguidor va a su hueco (con 150, desde 2 km tarda unos 15 s).',
    },
    {
        id: 'formacion_suavizado', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/formacion.js', c: 'SUAVIZADO',
        nombre: 'Suavizado de la corrección', min: 0.1, max: 20, paso: 0.1, defecto: 2.5, unidad: '1/s',
        explica: 'Lo rápido que se suaviza la corrección: sin él, al llegar al hueco la nave pasaría de golpe de 150 m/s a 0.',
    },
    {
        id: 'formacion_giro', grupo: 'Escuadrones y formación', lado: 'servidor', archivo: 'server/formacion.js', c: 'GIRO',
        nombre: 'Rapidez al copiar la actitud', min: 0.1, max: 30, paso: 0.1, defecto: 6, unidad: '1/s',
        explica: 'Lo rápido que el seguidor gira para copiar la orientación del líder.',
    },
    // ------------------------------------------------------------ comercio
    {
        id: 'comercio_cerca_m', grupo: 'Comercio entre pilotos', lado: 'servidor', archivo: 'server/comercio.js', c: 'CERCA_M',
        nombre: 'Distancia para comerciar', min: 2, max: 5000, paso: 1, defecto: 50, unidad: 'm',
        explica: 'Para abrir un intercambio, los dos pilotos tienen que estar a menos de esto.',
    },
    {
        id: 'comercio_propuesta_s', grupo: 'Comercio entre pilotos', lado: 'servidor', archivo: 'server/comercio.js', c: 'PROPUESTA_MS', mult: 1000,
        nombre: 'Caducidad de una propuesta', min: 5, max: 3600, paso: 5, defecto: 60, unidad: 's',
        explica: 'Segundos que dura una propuesta de intercambio sin contestar.',
    },
    {
        id: 'comercio_mesa_min', grupo: 'Comercio entre pilotos', lado: 'servidor', archivo: 'server/comercio.js', c: 'MESA_MAX_MS', mult: 60000,
        nombre: 'Mesa abierta como mucho', min: 1, max: 240, paso: 1, defecto: 15, unidad: 'min',
        explica: 'Un intercambio abierto y olvidado se cierra solo a los tantos minutos.',
    },
    {
        id: 'comercio_dar_caja_m', grupo: 'Comercio entre pilotos', lado: 'servidor', archivo: 'server/comercio.js', c: 'DAR_CAJA_M',
        nombre: 'Distancia para dar una caja en mano', min: 1, max: 50, paso: 0.5, defecto: 5, unidad: 'm',
        explica: 'A pie, para pasarle una caja a otro piloto de mano a mano.',
    },
    // ------------------------------------------------------------ contenedores
    {
        id: 'contenedor_vida_h', grupo: 'Contenedores de botín', lado: 'servidor', archivo: 'server/contenedores.js', c: 'VIDA_MS', mult: 3600000,
        env: 'NAVES_CONTENEDOR_VIDA_MS',
        nombre: 'Lo que dura un contenedor', min: 0.1, max: 72, paso: 0.1, defecto: 2, unidad: 'h',
        explica: 'Horas que un contenedor de botín sigue en el mundo antes de desaparecer.',
    },
    {
        id: 'contenedor_alcance_nave', grupo: 'Contenedores de botín', lado: 'servidor', archivo: 'server/contenedores.js', c: 'ALCANCE_NAVE',
        nombre: 'Alcance desde la nave', min: 5, max: 1000, paso: 5, defecto: 80, unidad: 'm',
        explica: 'A qué distancia de un contenedor tiene que estar la nave para usarlo.',
    },
    {
        id: 'contenedor_alcance_pie', grupo: 'Contenedores de botín', lado: 'servidor', archivo: 'server/contenedores.js', c: 'ALCANCE_PIE',
        nombre: 'Alcance a pie', min: 1, max: 50, paso: 0.5, defecto: 8, unidad: 'm',
        explica: 'Lo mismo a pie.',
    },
    {
        id: 'contenedor_intentos', grupo: 'Contenedores de botín', lado: 'servidor', archivo: 'server/contenedores.js', c: 'INTENTOS_CLAVE',
        nombre: 'Intentos de clave', min: 1, max: 100, paso: 1, defecto: 5, unidad: '',
        explica: 'Intentos de adivinar la clave de un contenedor ajeno antes de que se bloquee…',
    },
    {
        id: 'contenedor_ventana_min', grupo: 'Contenedores de botín', lado: 'servidor', archivo: 'server/contenedores.js', c: 'VENTANA_CLAVE_MS', mult: 60000,
        nombre: 'Bloqueo por fallar la clave', min: 1, max: 240, paso: 1, defecto: 10, unidad: 'min',
        explica: '…durante tantos minutos.',
    },
    {
        id: 'contenedor_refugio', grupo: 'Contenedores de botín', lado: 'servidor', archivo: 'server/contenedores.js', c: 'SEGURIDAD_REFUGIO',
        nombre: 'Seguridad de refugio', min: 0, max: 1.01, paso: 0.05, defecto: 0.5, unidad: '',
        explica: 'En sistemas con al menos esta seguridad, un contenedor ajeno no se puede forzar.',
    },
];
