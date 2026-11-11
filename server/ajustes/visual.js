/**
 * Ajustes de lo que se ve: la camara (persecucion, cabina, zoom de combate), las sacudidas, los
 * efectos (reentrada, lluvia en el cristal, tren de aterrizaje), los avisos en pantalla, los
 * radares y detectores, la vida de ambiente (trafico, peatones, speeders NPC) y el tiempo
 * (clima y oleaje). Todo va en el juego. Formato: ver server/ajustes.js.
 */
const CAM = 'client/scripts/CameraOrbit.gd';
const NAVE = 'client/scripts/ShipController.gd';

module.exports = [
    // ------------------------------------------------------------ camara
    {
        id: 'cam_mirar_lados', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'LOOK_YAW_LIMIT',
        nombre: 'Cuánto se puede mirar a los lados', min: 0.5, max: 3.1, paso: 0.05, defecto: 2.7, unidad: 'rad',
        explica: 'Giro máximo de la cabeza a izquierda y derecha en cabina (2,7 rad ≈ 155°). Más allá la cámara se mete en la nave.',
    },
    {
        id: 'cam_mirar_arriba', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'LOOK_PITCH_LIMIT',
        nombre: 'Cuánto se puede mirar arriba y abajo', min: 0.3, max: 1.55, paso: 0.05, defecto: 1.3, unidad: 'rad',
        explica: 'Giro máximo de la cabeza arriba y abajo (1,3 rad ≈ 75°).',
    },
    {
        id: 'cam_cabeza_aceleracion', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'GANANCIA_CABEZA',
        nombre: 'Movimiento de la cabeza al acelerar', min: 0, max: 10, paso: 0.1, defecto: 3, unidad: '×',
        explica: 'Cuánto se mueve la cabeza del piloto con las aceleraciones de la nave. 0 = cámara fija.',
    },
    {
        id: 'cam_cabeza_giro', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'GANANCIA_GIRO_CABEZA',
        nombre: 'Inclinación de la cabeza al girar', min: 0, max: 10, paso: 0.1, defecto: 2.5, unidad: '×',
        explica: 'Cuánto se ladea la cabeza con los giros.',
    },
    {
        id: 'cam_mira_curva', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'CURVA_GUINADA',
        nombre: 'Mirar hacia la curva', min: 0, max: 0.8, paso: 0.01, defecto: 0.21, unidad: 'rad',
        explica: 'Al girar, la cámara se adelanta hacia donde vas (como haría un piloto). 0 = no se adelanta.',
    },
    {
        id: 'cam_mira_curva_cabeceo', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'CURVA_CABECEO',
        nombre: 'Mirar hacia la curva (vertical)', min: 0, max: 0.5, paso: 0.01, defecto: 0.1, unidad: 'rad',
        explica: 'Lo mismo al subir o bajar el morro.',
    },
    {
        id: 'cam_mira_curva_ritmo', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'CURVA_RITMO',
        nombre: 'Rapidez al mirar a la curva', min: 0.1, max: 10, paso: 0.1, defecto: 2.2, unidad: '1/s',
        explica: 'Lo rápido que la cámara se adelanta a la curva.',
    },
    {
        id: 'cam_fov_rasante', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'FOV_RASANTE',
        nombre: 'Apertura de la vista en rasante', min: 0, max: 30, paso: 0.5, defecto: 7, unidad: '°',
        explica: 'Grados que se abre el campo de visión volando a ras de suelo a toda velocidad (sensación de velocidad). Más de 10 puede marear.',
    },
    {
        id: 'cam_temblor_persecucion', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'TEMBLOR_PERSECUCION',
        nombre: 'Temblor de la cámara exterior', min: 0, max: 100, paso: 1, defecto: 22, unidad: '×',
        explica: 'Cuánto tiembla la cámara de persecución con la vibración de la nave. 0 = nada.',
    },
    {
        id: 'cam_seguimiento', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'SEGUIMIENTO',
        nombre: 'Rapidez de la cámara exterior al girar', min: 0.5, max: 30, paso: 0.5, defecto: 6, unidad: '1/s',
        explica: 'Lo rápido que la cámara de persecución vuelve detrás de la nave cuando esta gira. La distancia ya no cambia con la velocidad: solo los giros se retrasan. Más alto = más rígida.',
    },
    {
        id: 'cam_retraso_acelera', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'RETRASO_ACELERA',
        nombre: 'Cámara exterior: se aleja al acelerar', min: 0, max: 0.4, paso: 0.01, defecto: 0.1, unidad: '× distancia',
        explica: 'Cuánto se aleja la cámara acelerando a fondo (0,1 = un 10 % de la distancia). Frenando se acerca la mitad como mucho. 0 = distancia fija.',
    },
    {
        id: 'cam_retraso_ritmo', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'RETRASO_RITMO',
        nombre: 'Cámara exterior: rapidez del alejamiento', min: 0.5, max: 15, paso: 0.5, defecto: 3, unidad: '1/s',
        explica: 'Lo que tarda la cámara en alejarse al acelerar y en volver a su sitio.',
    },
    {
        id: 'cam_mira_trayectoria', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'MIRA_TRAYECTORIA',
        nombre: 'Cámara exterior: mirar hacia donde va la nave', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '',
        explica: 'Qué parte del ángulo entre el morro y el rumbo real sigue la mirada (se ve el derrape, la deriva con viento y el morro alto al aterrizar). 0 = mira al morro como antes.',
    },
    {
        id: 'cam_mira_trayectoria_max', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'MIRA_TRAYECTORIA_MAX',
        nombre: 'Cámara exterior: tope del giro hacia el rumbo', min: 0, max: 40, paso: 1, defecto: 20, unidad: '°',
        explica: 'Lo más que se gira la mirada hacia el rumbo real, para que la nave no se salga del encuadre.',
    },
    {
        id: 'cam_mira_trayectoria_desde', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'MIRA_TRAYECTORIA_DESDE',
        nombre: 'Cámara exterior: velocidad para mirar al rumbo', min: 1, max: 100, paso: 1, defecto: 15, unidad: 'm/s',
        explica: 'Por debajo de esta velocidad el giro hacia el rumbo se va apagando (casi parado, el rumbo no significa nada).',
    },
    {
        id: 'cam_acerca_fov', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'ACERCA_FOV',
        nombre: 'Campo de visión al acercarse a los paneles', min: 15, max: 90, paso: 1, defecto: 48, unidad: '°',
        explica: 'Al acercar la vista a las pantallas de la cabina, el campo de visión baja a esto.',
    },
    {
        id: 'cam_acerca_ritmo', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'ACERCA_RITMO',
        nombre: 'Rapidez al acercarse a los paneles', min: 0.5, max: 30, paso: 0.5, defecto: 6, unidad: '1/s',
        explica: 'Lo rápido que se acerca y se aleja la vista de las pantallas.',
    },
    {
        id: 'cam_zoom_combate', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'ZOOM_COMBATE',
        nombre: 'Zoom de combate', min: 0.2, max: 1, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Con un blanco en la retícula, el campo de visión se cierra a esta fracción (0,6 = un 40 % más cerca). 1 = sin zoom.',
    },
    {
        id: 'cam_zoom_entra', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'ZOOM_ENTRA',
        nombre: 'Rapidez del zoom al entrar', min: 0.2, max: 20, paso: 0.1, defecto: 4, unidad: '1/s',
        explica: 'Lo rápido que se cierra el zoom de combate.',
    },
    {
        id: 'cam_zoom_sale', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'ZOOM_SALE',
        nombre: 'Rapidez del zoom al salir', min: 0.2, max: 20, paso: 0.1, defecto: 1.6, unidad: '1/s',
        explica: 'Lo rápido que se abre al perder el blanco.',
    },
    {
        id: 'cam_zoom_aguante', grupo: 'Cámara', lado: 'cliente', archivo: CAM, c: 'ZOOM_AGUANTE',
        nombre: 'El zoom aguanta', min: 0, max: 5, paso: 0.1, defecto: 0.6, unidad: 's',
        explica: 'Tras perder el blanco, segundos que aguanta el zoom antes de abrirse.',
    },
    {
        id: 'cam_vibracion_cabina', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'DESPLAZA',
        nombre: 'Vibración de la cabina', min: 0, max: 0.1, paso: 0.001, defecto: 0.018, unidad: 'm',
        explica: 'Cuánto se sacude la vista en cabina con los motores, los golpes y el combate. 0 = nada.',
    },
    {
        id: 'cam_vibracion_aire', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'AIRE',
        nombre: 'Vibración por el aire', min: 0, max: 3, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Cuánto tiembla la vista volando en la atmósfera por la turbulencia, el derrape y la pérdida (el casco sacude '
            + 'antes de caer). 0 = nada; las rachas siguen moviendo la nave igual.',
    },
    {
        id: 'cam_vibracion_bataneo', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'PRE_PERDIDA',
        nombre: 'Temblor antes de la pérdida', min: 0, max: 2, paso: 0.05, defecto: 0.45, unidad: '×',
        explica: 'Cuánto tiembla la vista en los últimos grados antes de la pérdida (los mismos en que se oye el bataneo; '
            + 'ver «Grados de aviso antes de la pérdida» en Sonido de la nave). Se multiplica por «Vibración por el aire». 0 = solo se oye.',
    },
    {
        id: 'cam_vibracion_hielo', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'HIELO',
        nombre: 'Más temblor con el casco helado', min: 0, max: 3, paso: 0.05, defecto: 0.8, unidad: '×',
        explica: 'Con el casco helado a tope, el temblor antes de la pérdida es 1 + esto veces mayor (y empieza antes: '
            + 'el hielo adelanta la pérdida).',
    },
    {
        id: 'cam_vibracion_motor', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'MOTOR',
        nombre: 'Vibración de un motor malo', min: 0, max: 3, paso: 0.05, defecto: 0.8, unidad: '×',
        explica: 'Cuánto sacude la vista un motor parado o dañado: a golpes hacia el lado del motor malo, más con gas. 0 = nada.',
    },
    {
        id: 'cam_vibracion_giro', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'GIRA',
        nombre: 'Vibración de la cabina (giro)', min: 0, max: 0.05, paso: 0.0005, defecto: 0.006, unidad: 'rad',
        explica: 'La parte de la sacudida que ladea la vista.',
    },
    {
        id: 'cam_vibracion_rasante_alt', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VibracionCabina.gd', c: 'RASANTE_ALT',
        nombre: 'Altura del vuelo rasante', min: 5, max: 100, paso: 1, defecto: 20, unidad: 'm',
        explica: 'Por debajo de esta altura y deprisa, la cabina tiembla (y se abre el campo de visión). Fuera de esto solo tiembla en la reentrada y con golpes.',
    },
    {
        id: 'cam_tercera_hombro', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/VistaTercera.gd', c: 'HOMBRO',
        nombre: 'Tercera persona: desplazamiento al hombro', min: -2, max: 2, paso: 0.05, defecto: 0.45, unidad: 'm',
        explica: 'A pie en tercera persona, cuánto se aparta la cámara a la derecha para que el personaje no tape el centro.',
    },
    {
        id: 'raton_vuelo', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'MOUSE_SENSITIVITY',
        nombre: 'Sensibilidad del ratón al volar', min: 0.001, max: 0.03, paso: 0.0005, defecto: 0.0065, unidad: '',
        explica: 'Lo que mueve la palanca virtual cada movimiento del ratón pilotando.',
    },
    {
        id: 'raton_vuelo_centra', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'MOUSE_DECAY',
        nombre: 'Vuelta al centro de la palanca de ratón', min: 0, max: 30, paso: 0.5, defecto: 9, unidad: '1/s',
        explica: 'Lo rápido que la palanca virtual del ratón vuelve sola al centro. 0 = se queda donde la dejes.',
    },
    {
        id: 'raton_vuelo_x4', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'MODO_X4',
        nombre: 'Ratón al volar estilo X4', min: 0, max: 1, paso: 1, defecto: 1, unidad: '',
        explica: '1 = puntero en pantalla: cuanto más lejos del centro, más deprisa gira la nave, sin arrastrar el ratón. 0 = la palanca antigua que vuelve sola al centro.',
    },
    {
        id: 'raton_x4_radio', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'X4_RADIO',
        nombre: 'X4: tamaño del círculo en pantalla', min: 0.05, max: 0.5, paso: 0.01, defecto: 0.22, unidad: '× alto',
        explica: 'Solo lo que se dibuja: el radio del círculo de mando en fracción del alto de la pantalla. Lo que hay que mover el ratón lo da el recorrido.',
    },
    {
        id: 'raton_x4_recorrido', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'X4_RECORRIDO',
        nombre: 'X4: recorrido de ratón hasta girar a tope', min: 100, max: 3000, paso: 10, defecto: 600, unidad: 'cuentas',
        explica: 'Cuentas de ratón del centro al borde del círculo. 600 son unos 1,9 cm a 800 ppp. Igual en cualquier resolución. Menos = más nervioso.',
    },
    {
        id: 'raton_x4_sensibilidad', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'X4_SENSIBILIDAD',
        nombre: 'X4: sensibilidad del puntero', min: 0.2, max: 4, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Multiplica el movimiento del ratón: 2 = la mitad de recorrido para girar a tope.',
    },
    {
        id: 'raton_x4_zona_muerta', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'X4_ZONA_MUERTA',
        nombre: 'X4: zona muerta del centro', min: 0, max: 0.5, paso: 0.01, defecto: 0.06, unidad: '× radio',
        explica: 'Con el puntero dentro de este círculo central la nave no gira (para ir recto sin afinar al píxel).',
    },
    {
        id: 'raton_x4_curva', grupo: 'Cámara', lado: 'cliente', archivo: 'client/scripts/FlightControls.gd', c: 'X4_CURVA',
        nombre: 'X4: curva de respuesta', min: 1, max: 3, paso: 0.1, defecto: 1.6, unidad: '',
        explica: '1 = el giro crece en línea con la distancia. Más alto = más fino cerca del centro y brusco en el borde.',
    },
    // ------------------------------------------------------------ efectos de la nave
    {
        id: 'nave_tren_altura', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'TREN_ALTITUD',
        nombre: 'Altura a la que se saca el tren', min: 20, max: 2000, paso: 10, defecto: 420, unidad: 'm',
        explica: 'Por debajo de esta altura sobre el terreno, la nave saca el tren de aterrizaje.',
    },
    {
        id: 'nave_reentrada_s', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'REENTRY_SECONDS',
        nombre: 'Lo que tarda el casco en calentarse', min: 0, max: 20, paso: 0.1, defecto: 2.6, unidad: 's',
        explica: 'Segundos de roce que tarda el casco en coger el calor de la reentrada (cabina caliente, marcos al rojo, aviso TEMP. CASCO).',
    },
    {
        id: 'nave_reentrada_borde', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'REENTRY_BORDE',
        nombre: 'Altura del borde de la atmósfera', min: 1, max: 6, paso: 0.1, defecto: 2.6, unidad: '× nubes',
        explica: 'Dónde empieza el fuego de reentrada, en veces la altura del techo de nubes. Es pleno a medio camino entre ese borde y las nubes, y se apaga al cruzarlas.',
    },
    {
        id: 'nave_reentrada_vel', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'REENTRY_MIN_SPEED',
        nombre: 'Velocidad mínima para la reentrada', min: 0, max: 500, paso: 5, defecto: 30, unidad: 'm/s',
        explica: 'Bajando más despacio que esto no hay plasma.',
    },
    {
        id: 'nave_alarma_casco', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'ALARMA_CASCO',
        nombre: 'Alarma general con el casco por debajo de', min: 0, max: 500, paso: 1, defecto: 30, unidad: 'puntos',
        explica: 'Con menos casco que esto, la cabina late en rojo y suena la alarma.',
    },
    {
        id: 'nave_lluvia_techo', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'LLUVIA_TECHO',
        nombre: 'Llueve hasta', min: 50, max: 5000, paso: 10, defecto: 900, unidad: 'm',
        explica: 'Por encima de esta altura no llueve: se vuela por encima del frente.',
    },
    {
        id: 'nave_lluvia_suelo', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'LLUVIA_SUELO',
        nombre: 'Lluvia a tope por debajo de', min: 0, max: 5000, paso: 10, defecto: 380, unidad: 'm',
        explica: 'Por debajo de esta altura llueve con toda su fuerza (entre las dos, a medias).',
    },
    {
        id: 'nave_salpica_techo', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'SALPICA_TECHO',
        nombre: 'Salpicaduras sobre el agua hasta', min: 1, max: 200, paso: 1, defecto: 32, unidad: 'm',
        explica: 'Volando a ras del mar por debajo de esta altura, la nave levanta agua.',
    },
    {
        id: 'nave_salpica_vel', grupo: 'Efectos de la nave', lado: 'cliente', archivo: NAVE, c: 'SALPICA_VELOCIDAD',
        nombre: 'Salpicaduras desde', min: 0, max: 300, paso: 1, defecto: 25, unidad: 'm/s',
        explica: 'Más despacio que esto no se levanta agua.',
    },
    {
        id: 'cristal_moja', grupo: 'Efectos de la nave', lado: 'cliente', archivo: 'client/scripts/SalpicaduraAgua.gd', c: 'MOJA',
        nombre: 'Lo rápido que se moja el cristal', min: 0.05, max: 5, paso: 0.05, defecto: 0.45, unidad: 's',
        explica: 'Segundos que tarda en mojarse el cristal de la cabina con las salpicaduras o la lluvia.',
    },
    {
        id: 'cristal_seca', grupo: 'Efectos de la nave', lado: 'cliente', archivo: 'client/scripts/SalpicaduraAgua.gd', c: 'SECA',
        nombre: 'Lo que tarda en secarse el cristal', min: 0.1, max: 30, paso: 0.1, defecto: 3.2, unidad: 's',
        explica: 'Segundos que tarda en secarse.',
    },
    // ------------------------------------------------------------ avisos de vuelo
    {
        id: 'aviso_terreno_vel', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'VEL_MINIMA',
        nombre: 'Aviso de terreno desde', min: 0, max: 500, paso: 5, defecto: 45, unidad: 'm/s',
        explica: 'Por debajo de esta velocidad no se avisa de colisión con el terreno (es una aproximación, no un choque).',
    },
    {
        id: 'aviso_terreno_s', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'CHOQUE_TERRENO',
        nombre: 'Antelación del aviso de terreno', min: 0.5, max: 30, paso: 0.5, defecto: 6, unidad: 's',
        explica: 'Se avisa cuando, al ritmo que vas, quedan estos segundos para tocar el terreno.',
    },
    {
        id: 'aviso_descenso', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'DESCENSO_MAX',
        nombre: 'Aviso de descenso rápido', min: 1, max: 300, paso: 1, defecto: 25, unidad: 'm/s',
        explica: 'Bajando más rápido que esto cerca del suelo, salta el aviso de descenso.',
    },
    {
        id: 'aviso_rasante_alt', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'RASANTE_ALT',
        nombre: 'Vuelo rasante: altura', min: 1, max: 300, paso: 1, defecto: 30, unidad: 'm',
        explica: 'El aviso de vuelo rasante salta volando por debajo de esta altura…',
    },
    {
        id: 'aviso_rasante_vel', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'RASANTE_VEL',
        nombre: 'Vuelo rasante: velocidad', min: 1, max: 1000, paso: 5, defecto: 120, unidad: 'm/s',
        explica: '…a más de esta velocidad…',
    },
    {
        id: 'aviso_rasante_s', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'RASANTE_SEG',
        nombre: 'Vuelo rasante: tiempo', min: 0, max: 60, paso: 0.5, defecto: 6, unidad: 's',
        explica: '…durante estos segundos seguidos.',
    },
    {
        id: 'aviso_estres', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'ESTRES_AVISO',
        nombre: 'Aviso de fuerza G', min: 0, max: 1, paso: 0.05, defecto: 0.75, unidad: '',
        explica: 'Con el estrés del piloto por encima de esta fracción (1 = desmayo), salta el aviso de G.',
    },
    {
        id: 'aviso_perdida', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'PERDIDA_AVISO',
        nombre: 'Aviso de pérdida', min: 0.05, max: 1, paso: 0.05, defecto: 0.5, unidad: '',
        explica: 'Cuánta pérdida (0 = el casco sostiene bien, 1 = pérdida total) hace falta para que la IA grite «Pérdida». Más bajo = avisa antes.',
    },
    {
        id: 'aviso_turbulencia', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'TURB_RACHA',
        nombre: 'Comentario de turbulencia', min: 0.5, max: 10, paso: 0.1, defecto: 2.6, unidad: 'm/s',
        explica: 'Con rachas por encima de esto durante unos segundos, la IA comenta la turbulencia (como mucho cada cuatro minutos).',
    },
    {
        id: 'aviso_viento_lado', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'VIENTO_LADO',
        nombre: 'Comentario de viento cruzado', min: 2, max: 40, paso: 0.5, defecto: 9, unidad: 'm/s',
        explica: 'Volando despacio cerca del suelo (aproximándose a posarse) con un viento de costado mayor que esto, la IA lo comenta.',
    },
    {
        id: 'aviso_hielo', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'HIELO_AVISO',
        nombre: 'Aviso de hielo en el casco', min: 0.02, max: 0.9, paso: 0.01, defecto: 0.25, unidad: '',
        explica: 'Con más hielo que esto en el casco (0 = nada, 1 = la capa entera) la IA lo comenta. Con más de «Aviso de hielo '
            + 'fuerte» lo dice como un aviso.',
    },
    {
        id: 'aviso_hielo_fuerte', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'HIELO_FUERTE',
        nombre: 'Aviso de hielo fuerte', min: 0.1, max: 1, paso: 0.01, defecto: 0.6, unidad: '',
        explica: 'Con más hielo que esto la IA avisa en serio: la nave pesa, sustenta mucho menos y entra antes en pérdida.',
    },
    {
        id: 'aviso_empuje_torcido', grupo: 'Avisos de vuelo', lado: 'cliente', archivo: 'client/scripts/AvisosVuelo.gd', c: 'TORCIDO_AVISO',
        nombre: 'Comentario de empuje torcido', min: 0.2, max: 20, paso: 0.1, defecto: 2, unidad: '°/s²',
        explica: 'Con un motor roto la nave guiña sola. Si lo que la tuerce (el empuje torcido o un lado tocado) pasa de esto un '
            + 'segundo y medio, la IA lo comenta.',
    },
    // ------------------------------------------------------------ pantallas y textos
    {
        id: 'radar_alcance', grupo: 'Radares y detectores', lado: 'cliente', archivo: NAVE, c: 'RADAR_RANGO',
        tambien: [{ archivo: 'client/scripts/AtmosphereRadar.gd', c: 'RANGO' }, { archivo: 'client/scripts/MainManager.gd', c: 'ALCANCE_F3' }],
        nombre: 'Alcance del radar', min: 500, max: 50000, paso: 100, defecto: 9000, unidad: 'm',
        explica: 'Alcance del radar de la cabina y del HUD (y de la lista de [F3]).',
    },
    {
        id: 'radar_pasivo', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/MainManager.gd', c: 'ALCANCE_PASIVO',
        nombre: 'Alcance del radar pasivo', min: 100, max: 50000, paso: 100, defecto: 2500, unidad: 'm',
        explica: 'Lo que se ve sin escanear. Más allá hace falta un escaneo [R].',
    },
    {
        id: 'escaneo_duracion_s', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/MainManager.gd', c: 'ESCANEO_DURACION_MS', mult: 1000,
        nombre: 'Duración del escaneo', min: 1, max: 120, paso: 1, defecto: 8, unidad: 's',
        explica: 'Segundos que dura un escaneo [R].',
    },
    {
        id: 'escaneo_recarga_s', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/MainManager.gd', c: 'ESCANEO_COOLDOWN_MS', mult: 1000,
        nombre: 'Recarga del escaneo', min: 0, max: 600, paso: 1, defecto: 25, unidad: 's',
        explica: 'Segundos que tarda en poder volver a escanear.',
    },
    {
        id: 'detector_pitido_desde', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/DetectorYacimientos.gd', c: 'PITIDO_DESDE',
        nombre: 'Detector de yacimientos: pita desde', min: 100, max: 20000, paso: 100, defecto: 2000, unidad: 'm',
        explica: 'A esta distancia de un yacimiento empieza a sonar el detector.',
    },
    {
        id: 'detector_radar_desde', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/DetectorYacimientos.gd', c: 'RADAR_DESDE',
        nombre: 'Detector: sale en el radar desde', min: 50, max: 20000, paso: 50, defecto: 600, unidad: 'm',
        explica: 'A esta distancia el yacimiento aparece en el radar.',
    },
    {
        id: 'detector_altura', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/DetectorYacimientos.gd', c: 'ALTURA_MAX',
        nombre: 'Detector: altura máxima', min: 50, max: 20000, paso: 50, defecto: 2500, unidad: 'm',
        explica: 'Por encima de esta altura el detector no detecta nada.',
    },
    {
        id: 'detector_ritmo_lejos', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/DetectorYacimientos.gd', c: 'INTERVALO_LEJOS',
        nombre: 'Detector: pitidos de lejos cada', min: 0.1, max: 10, paso: 0.05, defecto: 1.6, unidad: 's',
        explica: 'Separación entre pitidos al empezar a oírlo.',
    },
    {
        id: 'detector_ritmo_cerca', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/DetectorYacimientos.gd', c: 'INTERVALO_CERCA',
        nombre: 'Detector: pitidos de cerca cada', min: 0.02, max: 5, paso: 0.01, defecto: 0.16, unidad: 's',
        explica: 'Separación entre pitidos ya encima del yacimiento.',
    },
    {
        id: 'peces_ver', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/Cardumenes.gd', c: 'VER_DESDE',
        nombre: 'Bancos de peces: se ven desde', min: 100, max: 20000, paso: 100, defecto: 2500, unidad: 'm',
        explica: 'Distancia a la que se dibujan los bancos de peces.',
    },
    {
        id: 'peces_radar', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/Cardumenes.gd', c: 'RADAR_DESDE',
        nombre: 'Bancos de peces: en el radar desde', min: 100, max: 20000, paso: 100, defecto: 1500, unidad: 'm',
        explica: 'Distancia a la que salen en el radar.',
    },
    {
        id: 'peces_sonar', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/Cardumenes.gd', c: 'SONAR_DESDE',
        nombre: 'Bancos de peces: en el sonar desde', min: 100, max: 20000, paso: 100, defecto: 3000, unidad: 'm',
        explica: 'Distancia a la que salen en el sonar de pesca de la pantalla.',
    },
    {
        id: 'peces_escaneo', grupo: 'Radares y detectores', lado: 'cliente', archivo: 'client/scripts/Cardumenes.gd', c: 'ESCANEO_ALCANCE',
        nombre: 'Bancos de peces: alcance del escaneo', min: 1000, max: 200000, paso: 1000, defecto: 30000, unidad: 'm',
        explica: 'Hasta dónde encuentra bancos un escaneo.',
    },
    {
        id: 'chat_visible_s', grupo: 'Textos en pantalla', lado: 'cliente', archivo: 'client/scripts/Chat.gd', c: 'VISIBLE_S',
        nombre: 'El chat se ve durante', min: 1, max: 120, paso: 1, defecto: 12, unidad: 's',
        explica: 'Con el campo cerrado, segundos que se ve el chat tras el último mensaje.',
    },
    {
        id: 'chat_bocadillo_s', grupo: 'Textos en pantalla', lado: 'cliente', archivo: 'client/scripts/Chat.gd', c: 'BOCADILLO_S',
        nombre: 'Bocadillos sobre los pilotos', min: 1, max: 60, paso: 0.5, defecto: 7, unidad: 's',
        explica: 'Segundos que se ve el bocadillo de chat sobre la cabeza de otro piloto.',
    },
    {
        id: 'noticias_s', grupo: 'Textos en pantalla', lado: 'cliente', archivo: 'client/scripts/Noticias.gd', c: 'DURACION',
        nombre: 'Titulares en pantalla', min: 1, max: 60, paso: 0.5, defecto: 8, unidad: 's',
        explica: 'Segundos que se queda cada titular de noticia en pantalla.',
    },
    {
        id: 'hud_aviso_s', grupo: 'Textos en pantalla', lado: 'cliente', archivo: 'client/scripts/HudLimpio.gd', c: 'DURA_AVISO',
        nombre: 'Avisos del HUD', min: 0.5, max: 30, paso: 0.5, defecto: 4.5, unidad: 's',
        explica: 'Segundos que se ve un aviso suelto en el HUD limpio.',
    },
    {
        id: 'hud_panel_s', grupo: 'Textos en pantalla', lado: 'cliente', archivo: 'client/scripts/HudLimpio.gd', c: 'DURA_PANEL',
        nombre: 'Paneles del HUD', min: 0.5, max: 30, paso: 0.5, defecto: 3.5, unidad: 's',
        explica: 'Segundos que se ve un panel del HUD tras cambiar.',
    },
    {
        id: 'hud_lista_s', grupo: 'Textos en pantalla', lado: 'cliente', archivo: 'client/scripts/HudLimpio.gd', c: 'DURA_LISTA',
        nombre: 'Listas del HUD', min: 0.5, max: 60, paso: 0.5, defecto: 8, unidad: 's',
        explica: 'Segundos que se ve una lista (eventos, contactos) en el HUD limpio.',
    },
    // ------------------------------------------------------------ vida de ambiente
    {
        id: 'trafico_espera_min', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/TraficoAmbiental.gd', c: 'ESPERA_MIN',
        nombre: 'Tráfico aéreo: cada (mínimo)', min: 1, max: 600, paso: 1, defecto: 20, unidad: 's',
        explica: 'Las formaciones de naves de ambiente sobre los planetas salen cada entre este tiempo…',
    },
    {
        id: 'trafico_espera_max', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/TraficoAmbiental.gd', c: 'ESPERA_MAX',
        nombre: 'Tráfico aéreo: cada (máximo)', min: 1, max: 1200, paso: 1, defecto: 40, unidad: 's',
        explica: '…y este.',
    },
    {
        id: 'trafico_max', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/TraficoAmbiental.gd', c: 'MAX_FORMACIONES',
        nombre: 'Tráfico aéreo: formaciones a la vez', min: 0, max: 20, paso: 1, defecto: 2, unidad: '',
        explica: 'Cuántas formaciones de ambiente puede haber a la vez. 0 = sin tráfico.',
    },
    {
        id: 'peatones_espera_min', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/PeatonesAmbiente.gd', c: 'ESPERA_MIN',
        nombre: 'Peatones: cada (mínimo)', min: 1, max: 300, paso: 1, defecto: 8, unidad: 's',
        explica: 'Cada cuánto se plantea sacar un grupo de peatones (entre esto…',
    },
    {
        id: 'peatones_espera_max', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/PeatonesAmbiente.gd', c: 'ESPERA_MAX',
        nombre: 'Peatones: cada (máximo)', min: 1, max: 600, paso: 1, defecto: 16, unidad: 's',
        explica: '…y esto).',
    },
    {
        id: 'peatones_prob', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/PeatonesAmbiente.gd', c: 'PROBABILIDAD',
        nombre: 'Peatones: probabilidad', min: 0, max: 1, paso: 0.05, defecto: 0.2, unidad: '',
        explica: 'Cada vez que toca, probabilidad de que salga de verdad un grupo (con 1 el sitio se llena demasiado).',
    },
    {
        id: 'peatones_max', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/PeatonesAmbiente.gd', c: 'MAX_GRUPOS',
        nombre: 'Peatones: grupos a la vez', min: 0, max: 20, paso: 1, defecto: 3, unidad: '',
        explica: 'Cuántos grupos de peatones puede haber a la vez. 0 = ninguno.',
    },
    {
        id: 'speeders_npc_prob', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/SpeedersAmbiente.gd', c: 'S_PROBABILIDAD',
        nombre: 'Speeders NPC: probabilidad', min: 0, max: 1, paso: 0.05, defecto: 0.5, unidad: '',
        explica: 'Probabilidad de que salga un speeder NPC cada vez que toca.',
    },
    {
        id: 'speeders_npc_max', grupo: 'Vida de ambiente', lado: 'cliente', archivo: 'client/scripts/SpeedersAmbiente.gd', c: 'S_MAX',
        nombre: 'Speeders NPC a la vez', min: 0, max: 20, paso: 1, defecto: 2, unidad: '',
        explica: 'Cuántos speeders NPC puede haber a la vez. 0 = ninguno.',
    },
    // ------------------------------------------------------------ tiempo
    {
        id: 'clima_ventana_s', grupo: 'Clima y oleaje', lado: 'ambos', archivo: 'client/scripts/AmbientePlaneta.gd', c: 'CLIMA_VENTANA',
        tambien: [{ archivo: 'server/clima.js', c: 'CLIMA_VENTANA' }],
        nombre: 'Duración de un episodio de clima', min: 60, max: 7200, paso: 30, defecto: 600, unidad: 's',
        explica: 'El tiempo (tormentas de arena, ventiscas, brumas) cambia por ventanas de esta duración. Todos los pilotos ven lo mismo.',
    },
    {
        id: 'clima_prob', grupo: 'Clima y oleaje', lado: 'ambos', archivo: 'client/scripts/AmbientePlaneta.gd', c: 'CLIMA_PROB',
        tambien: [{ archivo: 'server/clima.js', c: 'CLIMA_PROB' }],
        nombre: 'Probabilidad de mal tiempo', min: 0, max: 1, paso: 0.05, defecto: 0.4, unidad: '',
        explica: 'En cada ventana, probabilidad de que haya episodio de mal tiempo. 0 = siempre despejado.',
    },
    {
        id: 'mar_ventana_s', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/OlasMar.gd', c: 'VENTANA_MAR',
        nombre: 'El estado del mar cambia cada', min: 60, max: 14400, paso: 60, defecto: 1200, unidad: 's',
        explica: 'Cada cuánto cambian el viento y el oleaje.',
    },
    {
        id: 'mar_prob_temporal', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/OlasMar.gd', c: 'PROB_TEMPORAL',
        nombre: 'Probabilidad de temporal', min: 0, max: 1, paso: 0.01, defecto: 0.08, unidad: '',
        explica: 'En cada cambio, probabilidad de que entre un temporal (olas grandes).',
    },
    {
        id: 'mar_viento_min', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/OlasMar.gd', c: 'VIENTO_MIN',
        nombre: 'Viento mínimo', min: 0, max: 30, paso: 0.5, defecto: 3, unidad: 'm/s',
        explica: 'El viento más flojo (mar casi en calma).',
    },
    {
        id: 'mar_viento_max', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/OlasMar.gd', c: 'VIENTO_MAX',
        nombre: 'Viento máximo', min: 1, max: 50, paso: 0.5, defecto: 26, unidad: 'm/s',
        explica: 'El viento de un temporal. Más alto = olas más grandes.',
    },
    {
        id: 'luz_ambiente_noche', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/LuzSitio.gd', c: 'AMBIENTE_NOCHE',
        nombre: 'Claridad de la noche', min: 0, max: 1, paso: 0.01, defecto: 0.1, unidad: '',
        explica: 'Luz de ambiente de noche en los planetas. Más alto = noches menos oscuras.',
    },
    {
        id: 'luz_ambiente_cueva', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/LuzSitio.gd', c: 'AMBIENTE_CUEVA',
        nombre: 'Claridad dentro de las cuevas', min: 0, max: 3, paso: 0.01, defecto: 1.1, unidad: '',
        explica: 'Luz de ambiente bajo tierra, en los túneles de las cuevas. Más alto = se ve más sin linterna.',
    },
    {
        id: 'luz_ambiente_dia', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/LuzSitio.gd', c: 'AMBIENTE_DIA',
        nombre: 'Luz de ambiente de día', min: 0, max: 5, paso: 0.05, defecto: 1.6, unidad: '',
        explica: 'Lo que ilumina el cielo las sombras de día. Más alto = sombras más claras.',
    },
    {
        id: 'niebla_suelo_distancia', grupo: 'Clima y oleaje', lado: 'cliente', archivo: 'client/scripts/LuzSitio.gd', c: 'NIEBLA_DISTANCIA',
        nombre: 'Alcance de la niebla a ras de suelo', min: 100, max: 5000, paso: 25, defecto: 2400, unidad: 'm',
        explica: 'La niebla de los edificios, las naves y lo que no es terreno cerca del suelo. Más alto = el aire más limpio y las ciudades menos blanquecinas a lo lejos.',
    },
    // ------------------------------------------------------------ vegetacion
    {
        id: 'arboles_densidad', grupo: 'Vegetación', lado: 'cliente', archivo: 'client/scripts/PlanetSurface.gd', c: 'DENSIDAD_ARBOL',
        nombre: 'Densidad de árboles', min: 0, max: 2, paso: 0.02, defecto: 0.117, unidad: '×',
        explica: 'Cuántos árboles salen en los bosques. Se nota al sembrar la zona siguiente (al moverse). Más alto cuesta más rendimiento.',
    },
    {
        id: 'arbustos_densidad', grupo: 'Vegetación', lado: 'cliente', archivo: 'client/scripts/PlanetSurface.gd', c: 'DENSIDAD_ARBUSTO',
        nombre: 'Densidad de arbustos', min: 0, max: 2, paso: 0.02, defecto: 0.114, unidad: '×',
        explica: 'Lo mismo con los arbustos.',
    },
    {
        id: 'arboles_lejos', grupo: 'Vegetación', lado: 'cliente', archivo: 'client/scripts/ImpostoresArboles.gd', c: 'ALCANCE',
        nombre: 'Distancia de los árboles lejanos', min: 300, max: 6000, paso: 50, defecto: 4000, unidad: 'm',
        explica: 'Hasta qué distancia se dibujan los árboles lejanos (los que son un dibujo plano). Más alto cuesta rendimiento.',
    },
];
