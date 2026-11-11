/**
 * Ajustes del gamepad (mando de consola): zona muerta, curva, velocidad de mirar con el stick y
 * sentido de los ejes. Todo va en el cliente (client/scripts/Gamepad.gd, FlightControls.gd).
 * Formato: ver server/ajustes.js.
 */
const GP = 'client/scripts/Gamepad.gd';

module.exports = [
    {
        id: 'gamepad_zona_muerta', grupo: 'Gamepad', lado: 'cliente', archivo: GP, c: 'ZONA_MUERTA',
        nombre: 'Zona muerta de los sticks', min: 0, max: 0.5, paso: 0.01, defecto: 0.15, unidad: '× recorrido',
        explica: 'Lo que se puede mover el stick sin que pase nada. Súbela si la nave o la cámara se mueven solas con el stick suelto (sticks gastados).',
    },
    {
        id: 'gamepad_curva', grupo: 'Gamepad', lado: 'cliente', archivo: GP, c: 'CURVA',
        nombre: 'Curva de respuesta de los sticks', min: 1, max: 3, paso: 0.1, defecto: 1.5, unidad: '',
        explica: '1 = el mando crece en línea con lo que se empuja el stick. Más alto = más fino cerca del centro y brusco al fondo. Vale para volar, andar y el speeder.',
    },
    {
        id: 'gamepad_gatillo_zona', grupo: 'Gamepad', lado: 'cliente', archivo: GP, c: 'GATILLO_ZONA',
        nombre: 'Zona muerta de los gatillos', min: 0, max: 0.4, paso: 0.01, defecto: 0.08, unidad: '× recorrido',
        explica: 'Lo que se pueden apretar RT y LT sin que la nave o el speeder aceleren.',
    },
    {
        id: 'gamepad_mirar_vel', grupo: 'Gamepad', lado: 'cliente', archivo: GP, c: 'MIRAR_VEL',
        nombre: 'Velocidad de mirar con el stick derecho', min: 0.5, max: 8, paso: 0.1, defecto: 3, unidad: 'rad/s',
        explica: 'Lo deprisa que gira la vista con el stick derecho a tope, a pie y en el speeder (3 rad/s ≈ media vuelta por segundo).',
    },
    {
        id: 'gamepad_mirar_curva', grupo: 'Gamepad', lado: 'cliente', archivo: GP, c: 'MIRAR_CURVA',
        nombre: 'Curva de la mirada', min: 1, max: 3, paso: 0.1, defecto: 2, unidad: '',
        explica: 'Como la curva de los sticks, solo para mirar: más alto = apuntar fino con el stick poco empujado.',
    },
    {
        id: 'gamepad_mirar_invertir', grupo: 'Gamepad', lado: 'cliente',
        nombre: 'Invertir la mirada arriba/abajo', min: 0, max: 1, paso: 1, defecto: 0, unidad: '',
        explica: '1 = empujar el stick derecho hacia delante mira hacia abajo.',
    },
    {
        id: 'gamepad_cabeceo_avion', grupo: 'Gamepad', lado: 'cliente',
        nombre: 'Cabeceo de la nave como un avión', min: 0, max: 1, paso: 1, defecto: 1, unidad: '',
        explica: '1 = empujar el stick izquierdo hacia delante baja el morro (como un avión). 0 = lo sube.',
    },
];
