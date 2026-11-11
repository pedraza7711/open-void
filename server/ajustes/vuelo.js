/**
 * Ajustes del vuelo: el IFCS (como se pilota la nave del jugador), la gravedad, el aterrizaje,
 * el combustible y el salto entre sistemas. Formato: ver server/ajustes.js.
 *
 * Lo que va "ambos" tiene copia en el cliente (client/scripts/IFCS.gd, PrediccionVuelo.gd): el
 * juego PREDICE la nave propia con las mismas cuentas, y si los dos lados no usan el mismo
 * numero la nave da tirones al corregirse.
 */
const IFCS_GD = 'client/scripts/IFCS.gd';
const PRED_GD = 'client/scripts/PrediccionVuelo.gd';

module.exports = [
    // ------------------------------------------------------------ IFCS: tacto de los mandos
    {
        id: 'ifcs_respuesta', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'TAU',
        tambien: [{ archivo: IFCS_GD, c: 'TAU' }],
        nombre: 'Tiempo de respuesta de los mandos (asistido)', min: 0.05, max: 1.5, paso: 0.01, defecto: 0.30, unidad: 's',
        explica: 'Con la ASISTENCIA encendida: cuánto tarda el control de vuelo en llevar la nave a la velocidad que pides con los mandos (si los '
            + 'propulsores dan de sí). Más pequeño = nave nerviosa y precisa; más grande = nave blanda, que tarda en obedecer. '
            + 'Sin asistencia manda «Tiempo de respuesta de los mandos (realista)».',
    },
    {
        id: 'ifcs_respuesta_freno', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'TAU_FRENO',
        tambien: [{ archivo: IFCS_GD, c: 'TAU_FRENO' }],
        nombre: 'Tiempo de respuesta del freno', min: 0.02, max: 1, paso: 0.01, defecto: 0.12, unidad: 's',
        explica: 'Lo mismo, pero al pulsar FRENO: lo rápido que la nave intenta quedarse quieta. Más pequeño = frenazo más seco.',
    },
    {
        id: 'ifcs_prox_frenada', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'PROX_FRENADA',
        tambien: [{ archivo: IFCS_GD, c: 'PROX_FRENADA' }],
        nombre: 'Asistencia de suelo: margen de frenada', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Con el mando abajo a fondo, la nave nunca baja más rápido de lo que podría frenar antes del suelo. Esto es '
            + 'qué parte de la frenada disponible se usa para calcularlo: más alto = deja bajar más deprisa (más riesgo); '
            + 'más bajo = baja con más prudencia.',
    },
    {
        id: 'ifcs_prox_minima', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'PROX_MINIMA',
        tambien: [{ archivo: IFCS_GD, c: 'PROX_MINIMA' }],
        nombre: 'Asistencia de suelo: bajada mínima', min: 0, max: 10, paso: 0.1, defecto: 1.5, unidad: 'm/s',
        explica: 'La velocidad de bajada que siempre se permite cerca del suelo, aunque la asistencia diga que no da para frenar.',
    },
    {
        id: 'ifcs_prox_margen', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'PROX_MARGEN',
        tambien: [{ archivo: IFCS_GD, c: 'PROX_MARGEN' }],
        nombre: 'Asistencia de suelo: colchón', min: 0, max: 20, paso: 0.5, defecto: 2, unidad: 'm',
        explica: 'Metros de margen sobre el suelo con los que la asistencia hace sus cuentas: más alto = la nave empieza a frenar antes.',
    },
    {
        id: 'ifcs_prox_ultimos', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'PROX_ULTIMOS',
        tambien: [{ archivo: IFCS_GD, c: 'PROX_ULTIMOS' }],
        nombre: 'Asistencia de suelo: los últimos metros', min: 0.05, max: 2, paso: 0.01, defecto: 0.2, unidad: '1/s',
        explica: 'Bajando cerca del suelo, la nave nunca baja más rápido que esto por cada metro de altura que le queda: con 0,2, '
            + 'a 40 m baja a 7,6 m/s y a 14 m (donde se da por posada) a unos 2,4 m/s. Más bajo = posados más suaves y más lentos; '
            + 'más alto = más rápidos, y el tren suena a toma dura.',
    },
    {
        id: 'ifcs_nivelar', grupo: 'Pilotaje (IFCS)', lado: 'ambos', archivo: 'server/ifcs.js', c: 'NIVELA_K',
        tambien: [{ archivo: IFCS_GD, c: 'NIVELA_K' }],
        nombre: 'Fuerza del autonivelado', min: 0.2, max: 10, paso: 0.1, defecto: 2.5, unidad: '1/s',
        explica: 'Con la orden NIVELAR encendida, lo rápido que la nave pone las alas a nivel y el morro en el horizonte en los ejes que no tocas.',
    },
    // ------------------------------------------------------------ vuelo realista en el aire (20/10/2026)
    {
        id: 'ifcs_respuesta_real', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'TAU_REAL',
        tambien: [{ archivo: IFCS_GD, c: 'TAU_REAL' }],
        nombre: 'Tiempo de respuesta de los mandos (realista)', min: 0.1, max: 3, paso: 0.05, defecto: 0.9, unidad: 's',
        explica: 'Como el tiempo de respuesta de los mandos, pero con la ASISTENCIA apagada (el vuelo realista). Más grande = la nave '
            + 'tarda más en coger la velocidad que pides y en pararse al soltar: se siente más pesada.',
    },
    {
        id: 'ifcs_combate_giro', grupo: 'Modo combate', lado: 'ambos', archivo: 'server/ifcs.js', c: 'COMBATE_GIRO',
        tambien: [{ archivo: IFCS_GD, c: 'COMBATE_GIRO' }],
        nombre: 'Giro máximo en modo combate', min: 1, max: 2, paso: 0.01, defecto: 1.15, unidad: '×',
        explica: 'Con un hostil encima (o las torretas disparando) la nave entra sola en MODO COMBATE: los propulsores de maniobra '
            + 'van a plena potencia. Esto multiplica el giro máximo. Poco: la Laborer sigue siendo una carguera.',
    },
    {
        id: 'ifcs_combate_acel', grupo: 'Modo combate', lado: 'ambos', archivo: 'server/ifcs.js', c: 'COMBATE_ACEL',
        tambien: [{ archivo: IFCS_GD, c: 'COMBATE_ACEL' }],
        nombre: 'Aceleración de giro en modo combate', min: 1, max: 4, paso: 0.05, defecto: 1.6, unidad: '×',
        explica: 'Lo que multiplica el modo combate la aceleración de giro: la nave empieza y deja de girar antes, '
            + 'que es lo que se nota al encarar o al dejar un pirata de costado para las torretas.',
    },
    {
        id: 'ifcs_combate_rigidez', grupo: 'Modo combate', lado: 'ambos', archivo: 'server/ifcs.js', c: 'COMBATE_RIGIDEZ',
        tambien: [{ archivo: IFCS_GD, c: 'COMBATE_RIGIDEZ' }],
        nombre: 'Firmeza del giro en modo combate', min: 0.1, max: 1, paso: 0.05, defecto: 0.4, unidad: '×',
        explica: 'Sin asistencia, multiplica la blandura del control de giro en modo combate: más pequeño = la nave aguanta '
            + 'mejor la actitud contra las rachas, y las torretas aciertan más.',
    },
    {
        id: 'ifcs_rigidez_giro', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'RIGIDEZ_GIRO',
        tambien: [{ archivo: IFCS_GD, c: 'RIGIDEZ_GIRO' }],
        nombre: 'Blandura del control de giro (realista)', min: 0.05, max: 1.5, paso: 0.01, defecto: 0.25, unidad: 's',
        explica: 'Sin asistencia, el control de vuelo persigue el giro que pides sin anular lo que empuja el aire: las rachas y la '
            + 'veleta mueven el morro. Más alto = control más blando, nave más zarandeada y que tarda más en obedecer.',
    },
    {
        id: 'ifcs_asistido_tope', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'ASISTIDO_TOPE',
        tambien: [{ archivo: IFCS_GD, c: 'ASISTIDO_TOPE' }],
        nombre: 'Precio de la asistencia: tope de velocidad en el aire', min: 0.3, max: 1, paso: 0.05, defecto: 0.8, unidad: '×',
        explica: 'Con la ASISTENCIA encendida los propulsores van ocupados anulando el aire y las rachas, y la nave no pasa de esta '
            + 'fracción de su velocidad máxima mientras está dentro de la atmósfera. 1 = la asistencia sale gratis.',
    },
    {
        id: 'aero_q_desde', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'AERO_Q_DESDE',
        tambien: [{ archivo: IFCS_GD, c: 'AERO_Q_DESDE' }],
        nombre: 'Empieza a volar como un avión', min: 0, max: 2, paso: 0.01, defecto: 0.15, unidad: '×',
        explica: 'Presión de aire (1 = la velocidad de sustentación de la nave a nivel del mar, 75 m/s en la Laborer) desde la que, '
            + 'sin asistencia, el control de vuelo deja de sostener la nave con los propulsores y empieza a hacerlo el casco. '
            + '0,15 son unos 29 m/s a nivel del mar.',
    },
    {
        id: 'aero_q_hasta', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'AERO_Q_HASTA',
        tambien: [{ archivo: IFCS_GD, c: 'AERO_Q_HASTA' }],
        nombre: 'Vuela del todo como un avión', min: 0.05, max: 4, paso: 0.01, defecto: 0.6, unidad: '×',
        explica: 'Presión de aire a partir de la cual la nave vuela solo con el casco: para subir hay que tirar del morro y para '
            + 'virar, alabear. 0,6 son unos 58 m/s a nivel del mar (más arriba, con menos aire, hace falta más velocidad).',
    },
    {
        id: 'aero_turb_giro', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'TURB_GIRO',
        tambien: [{ archivo: IFCS_GD, c: 'TURB_GIRO' }],
        nombre: 'Golpes de las rachas en el giro', min: 0, max: 20, paso: 0.5, defecto: 4, unidad: '°/s² por m/s',
        explica: 'Cuánto tuercen el morro y las alas las rachas de viento. Además de esto, las rachas empujan la nave y cambian su '
            + 'sustentación. 0 = las rachas solo empujan.',
    },
    {
        id: 'ifcs_nivelar_alfa', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'NIVELA_ALFA',
        tambien: [{ archivo: IFCS_GD, c: 'NIVELA_ALFA' }],
        nombre: 'Nivelar en vuelo de avión: rapidez', min: 0.2, max: 10, paso: 0.1, defecto: 3, unidad: '1/s',
        explica: 'Volando como un avión, NIVELAR no pone el morro en el horizonte sino la TRAYECTORIA (mantiene la altura). Esto es '
            + 'lo rápido que mueve el morro para conseguirlo.',
    },
    {
        id: 'ifcs_nivelar_senda', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'NIVELA_SENDA',
        tambien: [{ archivo: IFCS_GD, c: 'NIVELA_SENDA' }],
        nombre: 'Nivelar en vuelo de avión: firmeza', min: 0, max: 5, paso: 0.05, defecto: 0.8, unidad: '°/°',
        explica: 'Cuántos grados de más (o de menos) levanta el morro NIVELAR por cada grado que la nave suba o baje. Más alto = '
            + 'recupera la altura antes, pero puede cabecear arriba y abajo.',
    },
    {
        id: 'aire_viento', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/viento.js',
        tambien: [{ archivo: PRED_GD, c: 'VIENTO_MULT' }],
        nombre: 'Fuerza del viento sobre la nave', min: 0, max: 3, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'El viento de cada planeta (el mismo que levanta el oleaje, con sus temporales) empuja y deriva la nave. 0 = sin '
            + 'viento; 2 = el doble.',
    },
    {
        id: 'aire_turbulencia', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/viento.js',
        tambien: [{ archivo: PRED_GD, c: 'TURBULENCIA_MULT' }],
        nombre: 'Turbulencia', min: 0, max: 4, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Lo fuertes que son las rachas: más cerca del suelo, con más viento y en las tormentas de las comarcas, más. '
            + '0 = aire en calma.',
    },
    // ------------------------------------------------------------ averias, hielo y efecto suelo (20/10/2026)
    {
        id: 'averia_motor_guinada', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'AVERIA_MOTOR_GIRO',
        tambien: [{ archivo: IFCS_GD, c: 'AVERIA_MOTOR_GIRO' }],
        nombre: 'Motor roto: guiñada del empuje torcido', min: 0, max: 1, paso: 0.01, defecto: 0.2, unidad: '°/s² por m/s²·m',
        explica: 'Con un motor principal roto o flojo, el empuje de los demás queda a un lado y la nave guiña hacia el motor muerto: '
            + 'esto es cuánto por cada m/s² de empuje hacia delante y cada metro que se desvía el centro de empuje. Con el motor '
            + 'exterior de estribor muerto (3,6 m de desvío) y gas a fondo son unos 10 °/s² (en el aire, deprisa, la deriva la '
            + 'aguanta casi toda; despacio y en el vacío se nota entera). 0 = un motor roto solo resta empuje.',
    },
    {
        id: 'averia_ala_alabeo', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'AVERIA_ALA_ALABEO',
        tambien: [{ archivo: IFCS_GD, c: 'AVERIA_ALA_ALABEO' }],
        nombre: 'Lado tocado: alabeo hacia el lado que sustenta menos', min: 0, max: 10, paso: 0.1, defecto: 3, unidad: '°/s² por m/s²',
        explica: 'Si una góndola (y su pilón) está tocada, ese lado sustenta menos y la nave alabea hacia él mientras vuela como un avión: '
            + 'esto es cuánto por cada m/s² de sustentación y por cada punto de diferencia entre los dos lados. 0 = solo pierde sustentación.',
    },
    {
        id: 'averia_cm_alabeo', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'AVERIA_CM_ALABEO',
        tambien: [{ archivo: IFCS_GD, c: 'AVERIA_CM_ALABEO' }],
        nombre: 'Masa a un lado: alabeo', min: 0, max: 5, paso: 0.05, defecto: 0.7, unidad: '°/s² por g y tonelada',
        explica: 'Con peso de más a un lado (los viajeros que se juntan en una ventanilla) la nave alabea hacia él, también en '
            + 'estacionario: esto es cuánto por cada m/s² de gravedad y cada tonelada de diferencia. Tres turistas (240 kg) en '
            + 'un planeta normal son ~1,6 °/s²; la asistencia corrige su parte (averia_asistido_compensa).',
    },
    {
        id: 'averia_asistido_compensa', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'AVERIA_COMPENSA',
        tambien: [{ archivo: IFCS_GD, c: 'AVERIA_COMPENSA' }],
        nombre: 'Asistencia: cuánto compensa las averías', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Con la ASISTENCIA encendida el control de vuelo corrige el empuje torcido y el ala tocada, pero no del todo: esta es la '
            + 'fracción que corrige. 1 = no se nota nada; 0 = se nota igual que sin asistencia.',
    },
    {
        id: 'hielo_acumula', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_ACUMULA',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_ACUMULA' }],
        nombre: 'Hielo: lo rápido que se forma', min: 0, max: 0.2, paso: 0.001, defecto: 0.011, unidad: '/s',
        explica: 'En planetas helados, casquetes polares, a mucha altura o en ventisca, el casco se cubre de hielo poco a poco. Esto es '
            + 'cuánto por segundo con frío y humedad del todo (con 0,011, en plena ventisca unos minutos hasta el máximo). 0 = nunca hay hielo.',
    },
    {
        id: 'hielo_derrite', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_DERRITE',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_DERRITE' }],
        nombre: 'Hielo: lo rápido que se funde fuera del frío', min: 0, max: 0.5, paso: 0.005, defecto: 0.02, unidad: '/s',
        explica: 'Al salir del frío el hielo se funde a este ritmo (con 0,02, una capa entera en menos de un minuto).',
    },
    {
        id: 'hielo_sublima', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_SUBLIMA',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_SUBLIMA' }],
        nombre: 'Hielo: lo que se pierde en el vacío', min: 0, max: 0.1, paso: 0.001, defecto: 0.002, unidad: '/s',
        explica: 'En el espacio el hielo no se funde: se evapora muy despacio. Para quitárselo de golpe, la reentrada.',
    },
    {
        id: 'hielo_reentrada', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_REENTRADA',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_REENTRADA' }],
        nombre: 'Hielo: lo que lo funde la reentrada', min: 0, max: 5, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'Volando muy deprisa dentro del aire (por encima de la velocidad de calor) el roce calienta el casco y el hielo se va '
            + 'enseguida, más cuanto más denso es el aire.',
    },
    {
        id: 'hielo_v_calor', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_V_CALOR',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_V_CALOR' }],
        nombre: 'Hielo: velocidad a la que el roce lo funde', min: 50, max: 400, paso: 5, defecto: 200, unidad: 'm/s',
        explica: 'Por encima de esta velocidad respecto al aire, el calor del roce empieza a fundir el hielo.',
    },
    {
        id: 'hielo_peso', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_PESO',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_PESO' }],
        nombre: 'Hielo: lo que pesa la capa entera', min: 0, max: 1, paso: 0.01, defecto: 0.25, unidad: '×',
        explica: 'Una capa de hielo entera pesa como esta fracción de la nave vacía (0,25 = como algo más de media bodega): acelera, '
            + 'frena y sube peor.',
    },
    {
        id: 'hielo_sustentacion', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_SUST',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_SUST' }],
        nombre: 'Hielo: sustentación que quita', min: 0, max: 0.9, paso: 0.01, defecto: 0.3, unidad: '×',
        explica: 'Con la capa de hielo entera el casco sustenta esta fracción menos: hay que ir más deprisa o con más ángulo para sostenerse.',
    },
    {
        id: 'hielo_perdida', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_PERDIDA',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_PERDIDA' }],
        nombre: 'Hielo: grados que adelanta la pérdida', min: 0, max: 12, paso: 0.5, defecto: 6, unidad: '°',
        explica: 'Con la capa entera la nave entra en pérdida con estos grados menos de ángulo de ataque (con la Laborer, a 9° en vez de 15°).',
    },
    {
        id: 'hielo_resistencia', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'HIELO_CD',
        tambien: [{ archivo: IFCS_GD, c: 'HIELO_CD' }],
        nombre: 'Hielo: resistencia que añade', min: 0, max: 0.005, paso: 0.0001, defecto: 0.0004, unidad: '',
        explica: 'Lo que frena la capa de hielo entera, sumado a la resistencia del casco (0,0003 en la Laborer).',
    },
    {
        id: 'suelo_sustentacion', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'SUELO_SUST',
        tambien: [{ archivo: IFCS_GD, c: 'SUELO_SUST' }],
        nombre: 'Efecto suelo: sustentación de más', min: 0, max: 1.5, paso: 0.01, defecto: 0.35, unidad: '×',
        explica: 'A menos de media envergadura del suelo o del agua el aire rebota contra él y el casco sustenta más: hasta esta '
            + 'fracción de más pegado al suelo, y nada a media envergadura (14 m en la Laborer). En vuelo rasante sobre el mar se nota.',
    },
    {
        id: 'suelo_resistencia', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'SUELO_CDI',
        tambien: [{ archivo: IFCS_GD, c: 'SUELO_CDI' }],
        nombre: 'Efecto suelo: resistencia inducida de menos', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Lo mismo con la resistencia que da sustentar: pegada al suelo baja esta fracción.',
    },
    {
        id: 'suelo_colchon', grupo: 'Vuelo en el aire', lado: 'ambos', archivo: 'server/ifcs.js', c: 'SUELO_COLCHON',
        tambien: [{ archivo: IFCS_GD, c: 'SUELO_COLCHON' }],
        nombre: 'Efecto suelo: colchón de los propulsores', min: 0, max: 0.6, paso: 0.01, defecto: 0.12, unidad: '×',
        explica: 'Parada cerca del suelo, los propulsores de sustentación rinden esta fracción de más: la nave flota un poco al posarse '
            + 'y hay que bajarla con intención. 0 = sin colchón.',
    },
    {
        id: 'averia_ala_merma', grupo: 'Vuelo en el aire', lado: 'servidor', archivo: 'server/sistemas_nave/index.js', c: 'ALA_MERMA',
        nombre: 'Lado tocado: sustentación que pierde', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Las góndolas y sus pilones hacen de ala. Con todas sus piezas destrozadas ese lado sustenta esta fracción menos; '
            + 'con algunas, la parte que les toca. Las piezas al 60 % o más no cuentan (rinden enteras).',
    },
    {
        id: 'hielo_frio_helado', grupo: 'Vuelo en el aire', lado: 'servidor', archivo: 'server/juego/vuelo.js', c: 'FRIO_HELADO',
        nombre: 'Hielo: frío de los planetas helados', min: 0, max: 1, paso: 0.05, defecto: 0.7, unidad: '×',
        explica: 'Lo frío que es el aire en cualquier sitio de un planeta helado (1 = el máximo). En los casquetes polares de los '
            + 'demás, en altura y en las ventiscas el frío sale de su sitio.',
    },
    {
        id: 'hielo_altura_fria', grupo: 'Vuelo en el aire', lado: 'servidor', archivo: 'server/juego/vuelo.js', c: 'ALTURA_FRIA',
        nombre: 'Hielo: altura desde la que hace frío', min: 200, max: 3200, paso: 50, defecto: 1800, unidad: 'm',
        explica: 'Por encima de esta altura sobre el suelo el aire se enfría hasta helar del todo cerca del techo de la atmósfera '
            + '(3200 m): ahí arriba el casco coge hielo en cualquier planeta.',
    },
    {
        id: 'hielo_humedad', grupo: 'Vuelo en el aire', lado: 'servidor', archivo: 'server/juego/vuelo.js', c: 'HUMEDAD_BASE',
        nombre: 'Hielo: humedad del aire normal', min: 0, max: 1, paso: 0.05, defecto: 0.35, unidad: '×',
        explica: 'La humedad del aire fuera de las ventiscas y lloviznas (en los áridos y volcánicos, la tercera parte). Con más '
            + 'humedad el hielo se forma antes; en una ventisca es 1.',
    },
    // ------------------------------------------------------------ fuerza G
    {
        id: 'g_tolerancia_pos', grupo: 'Fuerza G del piloto', lado: 'ambos', archivo: 'server/ifcs.js', c: 'TOL_POSITIVA',
        tambien: [{ archivo: IFCS_GD, c: 'TOL_POSITIVA' }],
        nombre: 'G positivas que se aguantan', min: 1, max: 15, paso: 0.5, defecto: 5, unidad: 'g',
        explica: 'Por encima de estas G hacia arriba (el piloto se hunde en el asiento) el piloto empieza a estresarse: visión en gris '
            + 'y, si dura, desmayo. Más alto = piloto más duro.',
    },
    {
        id: 'g_tolerancia_neg', grupo: 'Fuerza G del piloto', lado: 'ambos', archivo: 'server/ifcs.js', c: 'TOL_NEGATIVA',
        tambien: [{ archivo: IFCS_GD, c: 'TOL_NEGATIVA' }],
        nombre: 'G negativas que se aguantan', min: 0.5, max: 10, paso: 0.5, defecto: 2.5, unidad: 'g',
        explica: 'Lo mismo hacia abajo (la sangre sube a la cabeza: visión en rojo). Se aguantan menos que las positivas.',
    },
    {
        id: 'g_estres_pos', grupo: 'Fuerza G del piloto', lado: 'ambos', archivo: 'server/ifcs.js', c: 'ESTRES_POR_G_POS',
        tambien: [{ archivo: IFCS_GD, c: 'ESTRES_POR_G_POS' }],
        nombre: 'Estrés por G positiva', min: 0, max: 0.5, paso: 0.01, defecto: 0.07, unidad: '/s',
        explica: 'Cuánto estrés se acumula por segundo por cada G de más. Con 0,07, a 9 g se pierde el conocimiento en unos 3,5 s. 0 = nunca se desmaya.',
    },
    {
        id: 'g_estres_neg', grupo: 'Fuerza G del piloto', lado: 'ambos', archivo: 'server/ifcs.js', c: 'ESTRES_POR_G_NEG',
        tambien: [{ archivo: IFCS_GD, c: 'ESTRES_POR_G_NEG' }],
        nombre: 'Estrés por G negativa', min: 0, max: 0.5, paso: 0.01, defecto: 0.12, unidad: '/s',
        explica: 'Lo mismo con G negativas. Con 0,12, a -4 g el desmayo llega en unos 5 s.',
    },
    {
        id: 'g_recuperacion', grupo: 'Fuerza G del piloto', lado: 'ambos', archivo: 'server/ifcs.js', c: 'RECUPERA',
        tambien: [{ archivo: IFCS_GD, c: 'RECUPERA' }],
        nombre: 'Recuperación del estrés', min: 0.01, max: 2, paso: 0.01, defecto: 0.2, unidad: '/s',
        explica: 'Lo rápido que se le pasa el estrés al piloto cuando vuelve a G normales. Más alto = se recupera antes.',
    },
    {
        id: 'g_inconsciente_s', grupo: 'Fuerza G del piloto', lado: 'ambos', archivo: 'server/ifcs.js', c: 'INCONSCIENTE_S',
        tambien: [{ archivo: IFCS_GD, c: 'INCONSCIENTE_S' }],
        nombre: 'Duración del desmayo', min: 0.5, max: 20, paso: 0.5, defecto: 3.5, unidad: 's',
        explica: 'Segundos que el piloto pasa inconsciente (sin mandos) al pasarse de G. El control de vuelo mantiene la nave mientras.',
    },
    // ------------------------------------------------------------ gravedad y aire
    {
        id: 'gravedad_alcance', grupo: 'Gravedad y aire', lado: 'ambos', archivo: 'server/juego/vuelo.js', c: 'GRAVEDAD_HASTA',
        tambien: [{ archivo: PRED_GD, c: 'GRAVEDAD_HASTA' }],
        nombre: 'Hasta dónde llega la gravedad', min: 2000, max: 60000, paso: 500, defecto: 14000, unidad: 'm',
        explica: 'Distancia sobre un planeta a la que su gravedad deja de tirar de la nave. Más alto = hay que alejarse más para flotar libre.',
    },
    {
        id: 'gravedad_desvanece', grupo: 'Gravedad y aire', lado: 'ambos', archivo: 'server/juego/vuelo.js', c: 'GRAVEDAD_DESVANECE',
        tambien: [{ archivo: PRED_GD, c: 'GRAVEDAD_DESVANECE' }],
        nombre: 'Transición de la gravedad', min: 100, max: 20000, paso: 100, defecto: 4000, unidad: 'm',
        explica: 'En los últimos metros de su alcance la gravedad se apaga poco a poco, para no dar un escalón. Esto es lo largo de esa transición.',
    },
    {
        id: 'aire_escala', grupo: 'Gravedad y aire', lado: 'ambos', archivo: 'server/juego/vuelo.js', c: 'AIRE_ESCALA',
        tambien: [{ archivo: PRED_GD, c: 'AIRE_ESCALA' }],
        nombre: 'Lo rápido que se enrarece el aire', min: 100, max: 5000, paso: 50, defecto: 1000, unidad: 'm',
        explica: 'Cada cuántos metros de altura cae la densidad del aire (que frena la nave y le da sustentación). Más alto = el aire '
            + 'espeso llega más arriba.',
    },
    // ------------------------------------------------------------ aterrizaje
    {
        id: 'posado_altura', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'TOUCHDOWN_ALTITUDE',
        nombre: 'Altura a la que cuenta como posado', min: 2, max: 40, paso: 0.5, defecto: 14, unidad: 'm',
        explica: 'A cuántos metros del suelo se considera que el tren toca. Muy bajo y sobre relieve fino la nave no llega a marcarse como posada.',
    },
    {
        id: 'posado_velocidad', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'LANDING_SPEED_LIMIT',
        nombre: 'Velocidad máxima para posarse', min: 2, max: 60, paso: 1, defecto: 14, unidad: 'm/s',
        explica: 'Por encima de esta velocidad la nave no se posa (rebota o se daña). Más alto = aterrizajes más fáciles.',
    },
    {
        id: 'posado_pendiente_ref', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'PENDIENTE_REF',
        nombre: 'Pendiente máxima que se tiene en cuenta', min: 0.1, max: 3, paso: 0.05, defecto: 0.7, unidad: '',
        explica: 'En terreno inclinado el margen de posado se estrecha. A partir de esta pendiente (0 llano; 1 = 45°) ya no se estrecha más.',
    },
    {
        id: 'posado_pendiente_altura', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'PESO_PENDIENTE_ALTITUD',
        nombre: 'Cuánto penaliza la pendiente la altura de posado', min: 0, max: 1, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'En la pendiente máxima, la altura a la que cuenta como posado se reduce en esta fracción. 0 = la pendiente no importa.',
    },
    {
        id: 'posado_pendiente_velocidad', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'PESO_PENDIENTE_VELOCIDAD',
        nombre: 'Cuánto penaliza la pendiente la velocidad de posado', min: 0, max: 1, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'En la pendiente máxima, la velocidad máxima para posarse se reduce en esta fracción. 0 = la pendiente no importa.',
    },
    {
        id: 'auto_aterrizaje_frenada', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'LANDING_DECEL_RATE',
        nombre: 'Aterrizaje automático: velocidad por metro', min: 0.05, max: 1, paso: 0.01, defecto: 0.25, unidad: '1/s',
        explica: 'El automático baja a una velocidad proporcional a la altura que queda: esto es cuántos m/s por cada metro. '
            + 'Más alto = descenso más rápido.',
    },
    {
        id: 'auto_aterrizaje_minima', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'LANDING_MIN_SPEED',
        nombre: 'Aterrizaje automático: velocidad mínima', min: 0.5, max: 30, paso: 0.5, defecto: 5, unidad: 'm/s',
        explica: 'La velocidad a la que el automático hace el último tramo y a la que arranca el despegue.',
    },
    {
        id: 'auto_aterrizaje_alcance', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'LANDING_RANGE',
        nombre: 'Alcance de la orden de aterrizar', min: 200, max: 6000, paso: 50, defecto: 1600, unidad: 'm',
        explica: 'Distancia máxima a un planeta desde la que se puede dar la orden de aterrizaje.',
    },
    {
        id: 'auto_aterrizaje_altura', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'LANDING_ARM_ALTITUDE',
        nombre: 'Altura para pedir el aterrizaje automático', min: 10, max: 2000, paso: 10, defecto: 100, unidad: 'm',
        explica: 'Sobre la plataforma, hay que estar por debajo de esta altura para que el automático se encargue. Más alto = el '
            + 'automático hace más trabajo y el piloto menos.',
    },
    {
        id: 'despegue_ganancia', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'CLIMB_ACCEL_RATE',
        nombre: 'Despegue: velocidad que se gana con la altura', min: 0.05, max: 2, paso: 0.05, defecto: 0.3, unidad: '1/s',
        explica: 'Al despegar en automático, cuántos m/s más se suben por cada metro de altura. Más alto = despegue más rápido.',
    },
    {
        id: 'suelo_rozamiento', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'GROUND_FRICTION',
        nombre: 'Rozamiento con el suelo', min: 0, max: 10, paso: 0.1, defecto: 2.2, unidad: '/s',
        explica: 'Lo que frena el tren contra el suelo a una nave posada que se desliza. Más alto = se para antes.',
    },
    {
        id: 'curvatura_margen_orbita', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/server.js', c: 'WARP_ORBIT_MARGIN',
        nombre: 'Holgura al salir de curvatura junto a un planeta', min: 0, max: 3000, paso: 25, defecto: 250, unidad: 'm',
        explica: 'Al llegar en curvatura a un planeta, la nave se queda esta distancia por encima de la atmósfera.',
    },
    {
        id: 'hangar_ascensor_s', grupo: 'Aterrizaje', lado: 'servidor', archivo: 'server/hangar_lift.js', c: 'HANGAR_LIFT_SECONDS',
        nombre: 'Retención en el ascensor del hangar', min: 5, max: 15, paso: 0.1, defecto: 5.4, unidad: 's',
        explica: 'Lo que la nave se queda sujeta al ascensor del hangar al despegar. Debe ser algo MÁS que lo que tarda el ascensor '
            + 'en subir (5 s en el juego): si es menos, la nave se suelta a medio camino y da un salto.',
    },
    {
        id: 'motores_calentamiento', grupo: 'Aterrizaje', lado: 'ambos', archivo: 'server/motores.js', c: 'CALENTAMIENTO_MS', mult: 1000,
        tambien: [{ archivo: 'client/scripts/ShipController.gd', c: 'MOTOR_CALENTAMIENTO', mult: 1 }],
        nombre: 'Calentamiento de los motores', min: 0, max: 30, paso: 0.5, defecto: 5, unidad: 's',
        explica: 'Segundos desde que se encienden los motores hasta que la nave puede despegar.',
    },
    // ------------------------------------------------------------ combustible
    {
        id: 'combustible_boost', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'CONSUMO_BOOST',
        env: 'NAVES_COMBUSTIBLE_BOOST',
        nombre: 'Gasto de la postcombustión', min: 0, max: 5, paso: 0.05, defecto: 0.6, unidad: 'u/s',
        explica: 'Unidades de combustible por segundo de postcombustión. 0 = el boost no gasta.',
    },
    {
        id: 'combustible_salto', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'COSTE_SALTO',
        env: 'NAVES_COMBUSTIBLE_SALTO',
        nombre: 'Combustible por salto', min: 0, max: 100, paso: 1, defecto: 20, unidad: 'u',
        explica: 'Lo que gasta cada salto entre sistemas (con un depósito de 100, cinco saltos).',
    },
    {
        id: 'combustible_emergencia', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'REGEN_EMERGENCIA',
        env: 'NAVES_COMBUSTIBLE_EMERGENCIA',
        nombre: 'Célula de emergencia', min: 0, max: 1, paso: 0.005, defecto: 0.02, unidad: 'u/s',
        explica: 'Con el depósito casi seco, la nave genera esto sola hasta tener para un salto: así nadie se queda varado para siempre. '
            + 'Con 0,02 tarda unos 17 minutos en juntar un salto.',
    },
    {
        id: 'combustible_mar', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'REPOSTA_MAR',
        env: 'NAVES_COMBUSTIBLE_MAR',
        nombre: 'Repostar amarizado', min: 0, max: 20, paso: 0.1, defecto: 2, unidad: 'u/s',
        explica: 'Lo que se recoge por segundo con la nave posada en el mar.',
    },
    {
        id: 'combustible_rasante', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'REPOSTA_RASANTE',
        env: 'NAVES_COMBUSTIBLE_RASANTE',
        nombre: 'Repostar en rasante con el colector', min: 0, max: 20, paso: 0.1, defecto: 1.5, unidad: 'u/s',
        explica: 'Lo que se recoge por segundo volando a ras del agua con el módulo colector.',
    },
    {
        id: 'combustible_rasante_altura', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'RASANTE_ALTURA',
        nombre: 'Rasante: altura máxima', min: 1, max: 60, paso: 1, defecto: 8, unidad: 'm',
        explica: 'Hay que ir por debajo de esta altura sobre el agua para que el colector recoja.',
    },
    {
        id: 'combustible_rasante_velocidad', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'RASANTE_VELOCIDAD',
        nombre: 'Rasante: velocidad mínima', min: 0, max: 100, paso: 1, defecto: 15, unidad: 'm/s',
        explica: 'Y por encima de esta velocidad: parado no entra agua por el colector.',
    },
    {
        id: 'combustible_precio', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'PRECIO_UNIDAD',
        env: 'NAVES_COMBUSTIBLE_PRECIO',
        nombre: 'Precio del combustible en ciudad', min: 0, max: 50, paso: 0.5, defecto: 3, unidad: 'cr/u',
        explica: 'Créditos por unidad al repostar pagando en una ciudad.',
    },
    {
        id: 'combustible_celula', grupo: 'Combustible', lado: 'servidor', archivo: 'server/combustible.js', c: 'CELULA',
        nombre: 'Combustible por célula de mochila', min: 1, max: 100, paso: 1, defecto: 25, unidad: 'u',
        explica: 'Lo que mete en el depósito una célula de combustible usada desde la mochila.',
    },
    // ------------------------------------------------------------ salto
    {
        id: 'salto_carga_s', grupo: 'Salto entre sistemas', lado: 'servidor', archivo: 'server/juego/salto.js', c: 'CARGA_SALTO_MS', mult: 1000,
        nombre: 'Carga del motor de salto', min: 0, max: 60, paso: 0.5, defecto: 6, unidad: 's',
        explica: 'Segundos que tarda en cargar el motor de salto tras fijar el rumbo en el mapa [F4]. Cargado, queda listo y espera a que el piloto tire de la palanca.',
    },
    {
        id: 'salto_alinea_grados', grupo: 'Salto entre sistemas', lado: 'ambos', archivo: 'server/juego/salto.js',
        env: 'NAVES_SALTO_ALINEA',
        nombre: 'Salto: margen de alineación', min: 1, max: 180, paso: 1, defecto: 8, unidad: '°',
        explica: 'Para que entre la palanca de salto el morro tiene que apuntar a la estrella de destino con este margen. Más bajo = hay que apuntar con más cuidado.',
    },
    {
        id: 'salto_vel_min', grupo: 'Salto entre sistemas', lado: 'ambos', archivo: 'server/juego/salto.js',
        env: 'NAVES_SALTO_VEL_MIN',
        nombre: 'Salto: velocidad mínima', min: 0, max: 400, paso: 5, defecto: 100, unidad: 'm/s',
        explica: 'Velocidad hacia la estrella de destino que hace falta para tirar de la palanca. Derrapar de lado no cuenta. En modo combate se llega a 170, en viaje a 380.',
    },
    {
        id: 'salto_entrada_s', grupo: 'Salto entre sistemas', lado: 'ambos', archivo: 'server/juego/salto.js',
        nombre: 'Salto: entrada en el hiperespacio', min: 0.5, max: 6, paso: 0.1, defecto: 2.2, unidad: 's',
        explica: 'Desde que la palanca llega arriba hasta el cambio de sistema: lo que tardan las estrellas en estirarse. Ya no se puede abortar.',
    },
    {
        id: 'salto_alcance', grupo: 'Salto entre sistemas', lado: 'servidor', archivo: 'server/galaxia.js', c: 'RANGO_SALTO',
        nombre: 'Alcance del salto', min: 1, max: 20, paso: 0.5, defecto: 4, unidad: 'años luz',
        explica: 'Hasta dónde llega un salto con el combustible normal. Más alto = la galaxia se recorre en menos saltos.',
    },
    {
        id: 'salto_alcance_helio', grupo: 'Salto entre sistemas', lado: 'servidor', archivo: 'server/juego/salto.js', c: 'HELIO_RANGO',
        nombre: 'Alcance máximo con Helio-3', min: 1, max: 40, paso: 0.5, defecto: 8, unidad: 'años luz',
        explica: 'Inyectando Helio-3 de la bodega, el salto llega hasta aquí.',
    },
    {
        id: 'salto_helio_por_al', grupo: 'Salto entre sistemas', lado: 'servidor', archivo: 'server/juego/salto.js', c: 'HELIO_POR_AL',
        nombre: 'Helio-3 por año luz extra', min: 0, max: 20, paso: 1, defecto: 2, unidad: 'u',
        explica: 'Unidades de Helio-3 que se gastan por cada año luz por encima del alcance normal.',
    },
    // ------------------------------------------------------------ NPC (vuelo sencillo)
    {
        id: 'npc_giro_cabeceo', grupo: 'Vuelo de los NPC', lado: 'servidor', archivo: 'server/server.js', c: 'FLY_PITCH_RATE',
        nombre: 'Cabeceo', min: 10, max: 300, paso: 5, defecto: 85, unidad: '°/s',
        explica: 'Lo rápido que suben o bajan el morro las naves NPC (las del jugador van con el IFCS y su ficha de nave).',
    },
    {
        id: 'npc_giro_guinada', grupo: 'Vuelo de los NPC', lado: 'servidor', archivo: 'server/server.js', c: 'FLY_YAW_RATE',
        nombre: 'Guiñada', min: 10, max: 300, paso: 5, defecto: 75, unidad: '°/s',
        explica: 'Lo rápido que giran a izquierda y derecha las naves NPC.',
    },
    {
        id: 'npc_giro_alabeo', grupo: 'Vuelo de los NPC', lado: 'servidor', archivo: 'server/server.js', c: 'FLY_ROLL_RATE',
        nombre: 'Alabeo', min: 10, max: 400, paso: 5, defecto: 140, unidad: '°/s',
        explica: 'Lo rápido que ruedan sobre sí mismas las naves NPC.',
    },
    {
        id: 'npc_aceleracion', grupo: 'Vuelo de los NPC', lado: 'servidor', archivo: 'server/server.js', c: 'FLY_THROTTLE_ACCEL',
        nombre: 'Aceleración', min: 10, max: 500, paso: 5, defecto: 120, unidad: 'm/s²',
        explica: 'Lo rápido que las naves NPC cambian de velocidad.',
    },
    {
        id: 'npc_velocidad', grupo: 'Vuelo de los NPC', lado: 'servidor', archivo: 'server/server.js', c: 'FLY_SPACE_SPEED',
        nombre: 'Velocidad máxima en el espacio', min: 20, max: 1000, paso: 10, defecto: 240, unidad: 'm/s',
        explica: 'Tope de velocidad de las naves NPC en el espacio.',
    },
    {
        id: 'npc_factor_atmosfera', grupo: 'Vuelo de los NPC', lado: 'servidor', archivo: 'server/server.js', c: 'FLY_ATMO_SPEED_FACTOR',
        nombre: 'Velocidad en atmósfera', min: 0.05, max: 1, paso: 0.05, defecto: 0.4, unidad: '×',
        explica: 'Dentro de la atmósfera, las naves NPC van a esta fracción de su velocidad del espacio.',
    },
];
