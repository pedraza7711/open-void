/**
 * Ajustes del piloto a pie: caminar, correr, saltar, nadar, el arma con mira y las acciones con
 * las manos (cargar cajas, reparar). Van en el juego (PilotFPSController.gd, PilotoAPie.gd...).
 * Formato: ver server/ajustes.js.
 */
const FPS = 'client/scripts/PilotFPSController.gd';
const HANGAR = 'client/scripts/PilotoAPie.gd';

module.exports = [
    // ------------------------------------------------------------ fuera (planetas, estaciones)
    {
        id: 'pie_caminar', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'WALK_SPEED',
        nombre: 'Velocidad caminando', min: 0.5, max: 15, paso: 0.1, defecto: 3.9, unidad: 'm/s',
        explica: 'Velocidad normal a pie en planetas, ciudades, bases y estaciones.',
    },
    {
        id: 'pie_correr', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'SPRINT_SPEED',
        nombre: 'Velocidad corriendo', min: 1, max: 25, paso: 0.1, defecto: 6.6, unidad: 'm/s',
        explica: 'Velocidad con [Mayús] pulsado.',
    },
    {
        id: 'pie_agachado', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'CROUCH_SPEED',
        nombre: 'Velocidad agachado', min: 0.2, max: 10, paso: 0.05, defecto: 1.92, unidad: 'm/s',
        explica: 'Velocidad agachado.',
    },
    {
        id: 'pie_salto', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'JUMP_VELOCITY',
        nombre: 'Fuerza del salto', min: 1, max: 20, paso: 0.1, defecto: 5.2, unidad: 'm/s',
        explica: 'Velocidad hacia arriba al saltar. Más alto = salta más.',
    },
    {
        id: 'pie_raton', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'MOUSE_SENSITIVITY',
        nombre: 'Sensibilidad del ratón', min: 0.0005, max: 0.01, paso: 0.0001, defecto: 0.0022, unidad: '',
        explica: 'Lo que gira la vista por cada movimiento del ratón a pie.',
    },
    {
        id: 'pie_balanceo_ritmo', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'BOB_FREQ',
        nombre: 'Ritmo del balanceo al andar', min: 0, max: 15, paso: 0.1, defecto: 4.4, unidad: '',
        explica: 'Lo rápido que sube y baja la cámara con cada paso.',
    },
    {
        id: 'pie_balanceo', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'BOB_AMP',
        nombre: 'Amplitud del balanceo al andar', min: 0, max: 0.3, paso: 0.005, defecto: 0.06, unidad: 'm',
        explica: 'Cuánto sube y baja la cámara al andar. 0 = cámara quieta.',
    },
    {
        id: 'pie_nado', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'NADO_SPEED',
        nombre: 'Velocidad nadando', min: 0.2, max: 10, paso: 0.1, defecto: 2.2, unidad: 'm/s',
        explica: 'Velocidad nadando.',
    },
    {
        id: 'pie_nado_rapido', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'NADO_RAPIDO',
        nombre: 'Velocidad nadando deprisa', min: 0.2, max: 15, paso: 0.1, defecto: 3.2, unidad: 'm/s',
        explica: 'Velocidad nadando con [Mayús].',
    },
    {
        id: 'pie_buceo', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'VEL_BUCEO',
        nombre: 'Velocidad buceando', min: 0.2, max: 10, paso: 0.1, defecto: 1.8, unidad: 'm/s',
        explica: 'Lo rápido que se baja o se sube buceando.',
    },
    {
        id: 'pie_flote', grupo: 'Piloto a pie', lado: 'cliente', archivo: FPS, c: 'EMPUJE_FLOTE',
        nombre: 'Empuje para volver a flote', min: 0, max: 5, paso: 0.05, defecto: 0.7, unidad: 'm/s',
        explica: 'Sin tocar nada bajo el agua, lo rápido que se vuelve a la superficie.',
    },
    // ------------------------------------------------------------ dentro del hangar
    {
        id: 'hangar_caminar', grupo: 'Piloto a pie en el hangar', lado: 'cliente', archivo: HANGAR, c: 'VELOCIDAD',
        nombre: 'Velocidad caminando', min: 0.5, max: 20, paso: 0.1, defecto: 4.2, unidad: 'm/s',
        explica: 'Dentro del hangar de la ciudad (a su escala).',
    },
    {
        id: 'hangar_correr', grupo: 'Piloto a pie en el hangar', lado: 'cliente', archivo: HANGAR, c: 'VELOCIDAD_CORRIENDO',
        nombre: 'Velocidad corriendo', min: 1, max: 30, paso: 0.1, defecto: 7.4, unidad: 'm/s',
        explica: 'Corriendo dentro del hangar.',
    },
    {
        id: 'hangar_gravedad', grupo: 'Piloto a pie en el hangar', lado: 'cliente', archivo: HANGAR, c: 'GRAVEDAD',
        nombre: 'Gravedad', min: 1, max: 50, paso: 0.5, defecto: 16, unidad: 'm/s²',
        explica: 'Lo rápido que cae al saltar dentro del hangar.',
    },
    {
        id: 'hangar_salto', grupo: 'Piloto a pie en el hangar', lado: 'cliente', archivo: HANGAR, c: 'SALTO',
        nombre: 'Fuerza del salto', min: 1, max: 20, paso: 0.1, defecto: 5.2, unidad: 'm/s',
        explica: 'Velocidad hacia arriba al saltar dentro del hangar.',
    },
    {
        id: 'hangar_aceleracion', grupo: 'Piloto a pie en el hangar', lado: 'cliente', archivo: HANGAR, c: 'ACELERACION',
        nombre: 'Arranque al caminar', min: 1, max: 60, paso: 0.5, defecto: 14, unidad: '/s',
        explica: 'Lo rápido que alcanza la velocidad al empezar a andar. Más bajo = arranca más suave.',
    },
    {
        id: 'hangar_raton', grupo: 'Piloto a pie en el hangar', lado: 'cliente', archivo: HANGAR, c: 'SENSIBILIDAD',
        nombre: 'Sensibilidad del ratón', min: 0.0005, max: 0.01, paso: 0.0001, defecto: 0.0022, unidad: '',
        explica: 'Lo que gira la vista por cada movimiento del ratón en el hangar.',
    },
    // ------------------------------------------------------------ arma con mira
    {
        id: 'mira_respiracion', grupo: 'Arma con mira', lado: 'cliente', archivo: 'client/scripts/ArmaMano.gd', c: 'RESPIRA',
        nombre: 'Balanceo de la respiración', min: 0, max: 0.03, paso: 0.0002, defecto: 0.0042, unidad: 'rad',
        explica: 'Lo que se mueve la mira con la respiración al apuntar con precisión. 0 = mira quieta.',
    },
    {
        id: 'mira_aliento_s', grupo: 'Arma con mira', lado: 'cliente', archivo: 'client/scripts/ArmaMano.gd', c: 'ALIENTO_S',
        nombre: 'Aguantar la respiración', min: 0, max: 30, paso: 0.5, defecto: 4.5, unidad: 's',
        explica: 'Segundos que se puede aguantar el aliento para que la mira no se mueva.',
    },
    {
        id: 'mira_cansado_s', grupo: 'Arma con mira', lado: 'cliente', archivo: 'client/scripts/ArmaMano.gd', c: 'CANSADO_S',
        nombre: 'Temblor tras aguantar', min: 0, max: 30, paso: 0.5, defecto: 3, unidad: 's',
        explica: 'Después de aguantar el aliento, segundos que la mira tiembla más.',
    },
    // ------------------------------------------------------------ manos
    {
        id: 'cajas_amarre_s', grupo: 'Acciones a pie', lado: 'cliente', archivo: 'client/scripts/CargaAPie.gd', c: 'SEGUNDOS_AMARRE',
        nombre: 'Tiempo de amarrar una caja', min: 0, max: 10, paso: 0.1, defecto: 1.2, unidad: 's',
        explica: 'Segundos manteniendo [R] mirando la caja para amarrarla en la bodega.',
    },
    {
        id: 'cajas_estiba_s', grupo: 'Acciones a pie', lado: 'cliente', archivo: 'client/scripts/CargaAPie.gd', c: 'SEGUNDOS_ESTIBA',
        nombre: 'Tiempo de estibar una caja', min: 0, max: 10, paso: 0.1, defecto: 1, unidad: 's',
        explica: 'Segundos que se tarda en estibar una caja.',
    },
    {
        id: 'reparar_aleja', grupo: 'Acciones a pie', lado: 'cliente', archivo: 'client/scripts/SistemasNave.gd', c: 'ALEJA_CANCELA',
        nombre: 'Alejarse cancela la reparación', min: 0.5, max: 20, paso: 0.1, defecto: 2.5, unidad: 'm',
        explica: 'Si el piloto se aleja más que esto del sitio donde empezó a reparar, la reparación se deja.',
    },
    {
        id: 'subir_nave_alcance', grupo: 'Acciones a pie', lado: 'cliente', archivo: 'client/scripts/ModoAPie.gd', c: 'ALCANCE_SUBIR',
        nombre: 'Distancia para subir a la nave', min: 1, max: 60, paso: 0.5, defecto: 9, unidad: 'm',
        explica: 'A qué distancia de la nave posada se puede volver a subir.',
    },
];
