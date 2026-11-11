/**
 * Ajustes de las cuevas y del tolmo que guarda su cofre (server/cuevas.js, server/juego/cuevas.js,
 * server/tolmo_ia.js). Formato: ver server/ajustes.js.
 */
const CUEVAS = 'server/cuevas.js';
const IA = 'server/tolmo_ia.js';

module.exports = [
    {
        id: 'cueva_repone_h', grupo: 'Cuevas', lado: 'servidor', archivo: CUEVAS, c: 'REPONE',
        nombre: 'Reponer tolmo y cofre a las', min: 0.05, max: 168, paso: 0.05, defecto: 6, unidad: 'h',
        explica: 'Horas que tarda una cueva en volver a tener su tolmo vivo y su cofre lleno, desde que lo matan o lo abren.',
    },
    {
        id: 'tolmo_salud', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'SALUD',
        nombre: 'Salud del tolmo', min: 100, max: 50000, paso: 50, defecto: 3200, unidad: '',
        explica: 'Puntos de vida del tolmo. Un rifle de pulsos quita 12 por tiro y uno de precisión 95 (190 a la cabeza).',
    },
    {
        id: 'tolmo_despierta_m', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'DESPIERTA',
        nombre: 'Se despierta si te acercas a', min: 2, max: 60, paso: 0.5, defecto: 16, unidad: 'm',
        explica: 'Distancia a la que el tolmo dormido nota a alguien. Un disparo en la guarida lo despierta siempre.',
    },
    {
        id: 'tolmo_zarpazo_m', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'ZARPAZO_M',
        nombre: 'Alcance del zarpazo', min: 2, max: 20, paso: 0.5, defecto: 8, unidad: 'm',
        explica: 'Más cerca que esto, el tolmo da zarpazos en vez de lanzar piedras.',
    },
    {
        id: 'tolmo_dano_zarpazo', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'DANO_ZARPAZO',
        nombre: 'Daño del zarpazo', min: 0, max: 500, paso: 1, defecto: 55, unidad: '',
        explica: 'Lo que quita un zarpazo que alcanza (la salud a pie es 100).',
    },
    {
        id: 'tolmo_dano_piedra', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'DANO_PIEDRA',
        nombre: 'Daño de la piedra', min: 0, max: 500, paso: 1, defecto: 45, unidad: '',
        explica: 'Lo que quita una piedra que da de lleno (menos si cae cerca).',
    },
    {
        id: 'tolmo_dano_puno', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'DANO_PUNO',
        nombre: 'Daño del puñetazo al suelo', min: 0, max: 500, paso: 1, defecto: 30, unidad: '',
        explica: 'Lo que quita la onda del puñetazo al suelo que remata el bramido, a menos de 9 m.',
    },
    {
        id: 'tolmo_piedra_vel', grupo: 'Tolmo', lado: 'servidor', archivo: IA, c: 'VEL_PIEDRA',
        nombre: 'Velocidad de la piedra', min: 5, max: 80, paso: 1, defecto: 26, unidad: 'm/s',
        explica: 'A qué velocidad sale la piedra. Más lenta, más fácil de esquivar.',
    },
];
