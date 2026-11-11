/**
 * Ajustes del speeder S-03 (la moto de la Freelancer). Su fisica va en el juego
 * (client/scripts/Speeder.gd). Formato: ver server/ajustes.js.
 */
const SP = 'client/scripts/Speeder.gd';

module.exports = [
    {
        id: 'speeder_vel_max', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'VEL_MAX',
        nombre: 'Velocidad máxima', min: 5, max: 150, paso: 0.5, defecto: 41.7, unidad: 'm/s',
        explica: 'Velocidad punta sin turbo (41,7 m/s = 150 km/h).',
    },
    {
        id: 'speeder_vel_turbo', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'VEL_TURBO',
        nombre: 'Velocidad con turbo', min: 5, max: 200, paso: 0.5, defecto: 55.6, unidad: 'm/s',
        explica: 'Tope con el turbo (55,6 m/s = 200 km/h). También marca dónde los efectos (polvo, sonido) llegan al máximo.',
    },
    {
        id: 'speeder_vel_atras', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'VEL_ATRAS',
        nombre: 'Velocidad marcha atrás', min: 1, max: 50, paso: 0.5, defecto: 9, unidad: 'm/s',
        explica: 'Lo más rápido que va hacia atrás.',
    },
    {
        id: 'speeder_empuje', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'EMPUJE',
        nombre: 'Aceleración', min: 1, max: 60, paso: 0.5, defecto: 13, unidad: 'm/s²',
        explica: 'Lo rápido que coge velocidad.',
    },
    {
        id: 'speeder_empuje_turbo', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'EMPUJE_TURBO',
        nombre: 'Aceleración con turbo', min: 1, max: 80, paso: 0.5, defecto: 17, unidad: 'm/s²',
        explica: 'Lo rápido que coge velocidad con el turbo.',
    },
    {
        id: 'speeder_freno', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'FRENO',
        nombre: 'Frenada', min: 1, max: 150, paso: 1, defecto: 38, unidad: 'm/s²',
        explica: 'Lo fuerte que frena.',
    },
    {
        id: 'speeder_roce', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'ROCE',
        nombre: 'Rozamiento al soltar el gas', min: 0, max: 3, paso: 0.01, defecto: 0.22, unidad: '/s',
        explica: 'Lo que se va frenando sola al soltar el acelerador. 0 = sigue rodando para siempre.',
    },
    {
        id: 'speeder_agarre', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'AGARRE',
        nombre: 'Agarre lateral', min: 0.2, max: 30, paso: 0.1, defecto: 4.5, unidad: '/s',
        explica: 'Lo que se resiste a derrapar en las curvas. Más bajo = derrapa más.',
    },
    {
        id: 'speeder_agarre_esquiva', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'AGARRE_ESQUIVA',
        nombre: 'Agarre al esquivar', min: 0.2, max: 60, paso: 0.5, defecto: 16, unidad: '/s',
        explica: 'El agarre mientras esquiva un obstáculo solo.',
    },
    {
        id: 'speeder_giro_lento', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'GIRO_LENTO',
        nombre: 'Giro parado', min: 0.1, max: 8, paso: 0.05, defecto: 2, unidad: 'rad/s',
        explica: 'Lo rápido que gira casi parado.',
    },
    {
        id: 'speeder_giro_rapido', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'GIRO_RAPIDO',
        nombre: 'Giro a toda velocidad', min: 0.05, max: 5, paso: 0.05, defecto: 0.75, unidad: 'rad/s',
        explica: 'Lo rápido que gira a velocidad punta (gira menos cuanto más corre).',
    },
    {
        id: 'speeder_levita', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'LEVITA',
        nombre: 'Altura de levitación', min: 0.1, max: 3, paso: 0.05, defecto: 0.45, unidad: 'm',
        explica: 'A qué altura flota sobre el suelo.',
    },
    {
        id: 'speeder_gravedad', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'GRAVEDAD',
        nombre: 'Gravedad en los saltos', min: 1, max: 60, paso: 0.5, defecto: 16, unidad: 'm/s²',
        explica: 'Lo rápido que cae al saltar un cambio de rasante. Más bajo = vuela más en los saltos.',
    },
    {
        id: 'speeder_campo', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'CAMPO',
        nombre: 'Alcance del campo de levitación', min: 1, max: 30, paso: 0.5, defecto: 8, unidad: 'm',
        explica: 'Hasta qué altura sobre el suelo sigue empujando el campo que lo hace flotar.',
    },
    {
        id: 'speeder_muelle', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'MUELLE',
        nombre: 'Dureza de la suspensión', min: 5, max: 300, paso: 1, defecto: 80, unidad: '',
        explica: 'Lo duro que es el "muelle" que lo mantiene a su altura. Más alto = más pegado al suelo y más brusco.',
    },
    {
        id: 'speeder_amortigua', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'AMORTIGUA',
        nombre: 'Amortiguación', min: 0, max: 60, paso: 0.5, defecto: 14, unidad: '',
        explica: 'Lo que se frenan los rebotes de la suspensión. Más bajo = rebota más.',
    },
    {
        id: 'speeder_muro', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'MURO',
        nombre: 'Escalón que puede subir', min: 0.2, max: 15, paso: 0.1, defecto: 2.6, unidad: 'm',
        explica: 'Lo que puede subir de golpe el suelo delante sin que cuente como un muro contra el que choca.',
    },
    {
        id: 'speeder_alabeo', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'ALABEO_MAX',
        nombre: 'Inclinación en las curvas', min: 0, max: 1.2, paso: 0.02, defecto: 0.5, unidad: 'rad',
        explica: 'Lo que se tumba en las curvas (0,5 rad ≈ 29°).',
    },
    {
        id: 'speeder_esquiva_margen', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'ESQUIVA_MARGEN',
        nombre: 'Holgura de la esquiva', min: 0, max: 10, paso: 0.1, defecto: 1.8, unidad: 'm',
        explica: 'La esquiva automática pasa a esta distancia de los obstáculos (árboles, rocas).',
    },
    {
        id: 'speeder_desvio_max', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'DESVIO_MAX',
        nombre: 'Desvío máximo de la esquiva', min: 0, max: 2, paso: 0.05, defecto: 0.95, unidad: '',
        explica: 'Cuánto puede torcer la esquiva automática la dirección que llevas. 0 = no esquiva.',
    },
    {
        id: 'speeder_temblor', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'TEMBLOR',
        nombre: 'Vibración de la cámara', min: 0, max: 0.02, paso: 0.0002, defecto: 0.0022, unidad: 'rad',
        explica: 'Lo que tiembla la cámara a toda velocidad. 0 = nada.',
    },
    {
        id: 'speeder_efecto_desde', grupo: 'Speeder', lado: 'cliente', archivo: SP, c: 'VEL_EFECTO_DESDE',
        nombre: 'Efecto de velocidad desde', min: 0, max: 100, paso: 1, defecto: 12, unidad: 'm/s',
        explica: 'Por debajo de esta velocidad no se pinta el efecto de velocidad en pantalla.',
    },
];
