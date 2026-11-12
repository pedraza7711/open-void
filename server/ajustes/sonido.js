/**
 * Ajustes del sonido: radio de la nave, torre de control, IA de la nave.
 * Formato de cada entrada: ver server/ajustes.js.
 */
module.exports = [
    // ------------------------------------------------------------------ radio
    {
        id: 'radio_estatica', grupo: 'Radio de la nave', lado: 'cliente',
        nombre: 'Volumen de la estática', tipo: 'numero', min: 0, max: 2, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'Cuánto suena el siseo y los chasquidos de la interferencia por encima de la emisión. '
            + '1 es como sonaba al principio; 0,5 la mitad; 0 la quita del todo (la voz sigue sonando filtrada). '
            + 'Súbelo si quieres más ambiente de radio vieja, bájalo si tapa al locutor.',
    },
    {
        id: 'radio_interferencia', grupo: 'Radio de la nave', lado: 'cliente',
        nombre: 'Cuánta interferencia hay', tipo: 'numero', min: 0, max: 1.5, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Multiplica lo mala que llega la señal en cada sitio (lejos de una estación, en seguridad baja, '
            + 'en combate, en curvatura). No es solo el ruido: con más interferencia la voz suena más apagada y '
            + 'distorsionada y se desvanece más a menudo. 0 = señal siempre limpia.',
    },
    {
        id: 'radio_desvanecimientos', grupo: 'Radio de la nave', lado: 'cliente',
        nombre: 'Hondura de los cortes de señal', tipo: 'numero', min: 0, max: 2, paso: 0.05, defecto: 1, unidad: '×',
        explica: 'Con interferencia, la emisión baja de golpe a ratos, como una radio que pierde la señal. '
            + 'Esto dice cuánto baja: 0 = nunca baja; 1 = de fábrica; 2 = cortes el doble de hondos.',
    },
    {
        id: 'radio_agachada_db', grupo: 'Radio de la nave', lado: 'cliente',
        nombre: 'Cuánto se aparta la radio cuando hablan', tipo: 'numero', min: -40, max: 0, paso: 1, defecto: -14, unidad: 'dB',
        explica: 'Mientras hablan la IA de la nave o la torre de control, la radio baja este volumen para dejarlas oír '
            + '(la estática también). Más negativo = la radio se aparta más. -6 dB es la mitad de volumen; -14, casi un quinto.',
    },
    {
        id: 'radio_fondo_pie_db', grupo: 'Radio de la nave', lado: 'cliente',
        nombre: 'Radio de fondo a pie', tipo: 'numero', min: -20, max: 10, paso: 0.5, defecto: 0, unidad: 'dB',
        explica: 'Se suma al volumen de la radio que se oye de fondo caminando por la nave, el hangar, el ascensor o el subte '
            + '(que ya suena más baja que en la cabina). Negativo = más baja; positivo = más alta.',
    },

    // ------------------------------------------------------------------ torre
    {
        id: 'torre_realce_db', grupo: 'Torre de control', lado: 'cliente',
        nombre: 'Volumen de la voz de la torre', tipo: 'numero', min: -6, max: 12, paso: 0.5, defecto: 3.5, unidad: 'dB',
        explica: 'Ganancia de la voz de la controladora (se aplica después del compresor, así que se nota entera). '
            + '0 = como sonaba al principio; +3,5 dB ≈ una vez y media más fuerte; +6 dB ≈ el doble. '
            + 'Por encima de +8 los picos pueden empezar a saturar.',
    },
    {
        id: 'torre_squelch_db', grupo: 'Torre de control', lado: 'cliente',
        nombre: 'Volumen del clic de radio', tipo: 'numero', min: -40, max: 0, paso: 0.5, defecto: -9.5, unidad: 'dB',
        explica: 'El "chsss-clic" al abrir y cerrar el micro de la torre, respecto a la voz. '
            + 'Más negativo = más discreto.',
    },

    // ------------------------------------------------------------------ IA de la nave
    {
        id: 'ia_realce_db', grupo: 'IA de la nave', lado: 'cliente',
        nombre: 'Volumen de la voz de a bordo', tipo: 'numero', min: -12, max: 12, paso: 0.5, defecto: 0, unidad: 'dB',
        explica: 'Se suma al volumen que cada piloto pone en sus opciones para la IA de la nave. '
            + 'Sirve para subirla o bajarla para todos a la vez.',
    },
    {
        id: 'ia_refuerzo_combate_db', grupo: 'IA de la nave', lado: 'cliente',
        nombre: 'Refuerzo en combate', tipo: 'numero', min: 0, max: 16, paso: 0.5, defecto: 8, unidad: 'dB',
        explica: 'En los avisos de combate (ataque, escudos, casco...) la voz sube esto para oírse por encima de los disparos.',
    },
    {
        id: 'ia_agache_combate_db', grupo: 'IA de la nave', lado: 'cliente',
        nombre: 'Cuánto bajan los disparos cuando avisa', tipo: 'numero', min: -30, max: 0, paso: 1, defecto: -10, unidad: 'dB',
        explica: 'Mientras la IA da un aviso de combate, los sonidos de combate bajan esto para que se entienda el aviso.',
    },
    {
        id: 'motor_vol_ralenti', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'THRUSTER_VOL_RALENTI',
        nombre: 'Volumen de los propulsores al ralentí', min: 0, max: 1.5, paso: 0.01, defecto: 0.14, unidad: '',
        explica: 'Lo que se oyen los propulsores con la nave encendida y sin empujar.',
    },
    {
        id: 'motor_vol_maximo', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'THRUSTER_VOL_MAXIMO',
        nombre: 'Volumen de los propulsores a fondo', min: 0, max: 2, paso: 0.01, defecto: 0.75, unidad: '',
        explica: 'Lo que se oyen con el empuje al máximo.',
    },
    {
        id: 'motor_tono_ralenti', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'THRUSTER_TONO_RALENTI',
        nombre: 'Tono de los propulsores al ralentí', min: 0.3, max: 2, paso: 0.01, defecto: 0.85, unidad: '×',
        explica: 'Lo grave o agudo que suenan sin empujar (1 = tono original de la grabación).',
    },
    {
        id: 'motor_tono_maximo', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'THRUSTER_TONO_MAXIMO',
        nombre: 'Tono de los propulsores a fondo', min: 0.3, max: 3, paso: 0.01, defecto: 1.2, unidad: '×',
        explica: 'Lo agudo que suben con el empuje al máximo.',
    },
    {
        id: 'viento_vol_maximo', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'VIENTO_VOL_MAXIMO',
        nombre: 'Volumen máximo del viento', min: 0, max: 2, paso: 0.01, defecto: 0.8, unidad: '',
        explica: 'El rugido del aire volando rápido en atmósfera.',
    },
    {
        id: 'viento_vol_base', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'VIENTO_VOL_BASE',
        nombre: 'Volumen del aire en calma', min: 0, max: 1, paso: 0.01, defecto: 0.22, unidad: '',
        explica: 'El aire que se oye aunque se vaya despacio o se esté posado en un planeta.',
    },
    {
        id: 'oceano_vol_maximo', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'OCEANO_VOL_MAXIMO',
        nombre: 'Volumen del mar', min: 0, max: 2, paso: 0.01, defecto: 0.8, unidad: '',
        explica: 'El oleaje y el eco del empuje sobre el agua, volando bajo sobre el mar.',
    },
    {
        id: 'zumbido_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'ZUMBIDO_DB',
        nombre: 'Zumbido de la cabina', min: -60, max: 0, paso: 1, defecto: -24, unidad: 'dB',
        explica: 'El zumbido eléctrico de fondo de la cabina con la nave encendida.',
    },
    {
        id: 'motor_arranque_s', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'ARRANQUE_MOTOR',
        nombre: 'Duración del sonido de arranque', min: 0.2, max: 20, paso: 0.1, defecto: 4.5, unidad: 's',
        explica: 'Lo que tarda el sonido de los motores en subir al encenderlos.',
    },
    {
        id: 'motor_parada_s', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'PARADA_MOTOR',
        nombre: 'Duración del sonido de parada', min: 0.2, max: 20, paso: 0.1, defecto: 2.5, unidad: 's',
        explica: 'Lo que tarda en apagarse el sonido de los motores.',
    },
    {
        id: 'sonido_suavizado', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/ShipAudio.gd', c: 'SEGUIMIENTO',
        nombre: 'Suavizado de los sonidos de vuelo', min: 0.5, max: 20, paso: 0.1, defecto: 4, unidad: '1/s',
        explica: 'Lo rápido que el sonido sigue a lo que hace la nave. Más bajo = cambios más suaves pero más lentos.',
    },
    // La estructura que se oye (20/10/2026): crujidos, bataneo, caja suelta y tren.
    {
        id: 'estructura_crujidos_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'CRUJIDO_DB',
        nombre: 'Crujidos del casco', min: -40, max: 6, paso: 0.5, defecto: -10, unidad: 'dB',
        explica: 'El volumen de los crujidos y gemidos de la estructura cuando se tira de la nave (con la tensión a tope). '
            + 'Con poca tensión suenan unos 9 dB más bajos.',
    },
    {
        id: 'estructura_g_umbral', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'G_UMBRAL',
        nombre: 'Fuerza G a la que cruje el casco', min: 1.2, max: 8, paso: 0.1, defecto: 2.2, unidad: 'g',
        explica: 'Por debajo de esta fuerza G SOSTENIDA (la media del último segundo largo, no un tirón) el casco no cruje. '
            + 'Con la bodega cargada se llega antes: la carga multiplica lo que pasa de 1 g.',
    },
    {
        id: 'estructura_g_pleno', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'G_PLENO',
        nombre: 'Fuerza G a la que cruje a tope', min: 2, max: 12, paso: 0.1, defecto: 6, unidad: 'g',
        explica: 'A esta G sostenida (sin carga) los crujidos son continuos, fuertes y con gemidos.',
    },
    {
        id: 'estructura_peso_carga', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'PESO_CARGA',
        nombre: 'Cuánto cruje más con carga', min: 0, max: 3, paso: 0.05, defecto: 0.7, unidad: '×',
        explica: 'La carga de la bodega (0 vacía, 1 llena, 1,5 sobrecargada) multiplica la G que pasa de 1 por 1 + carga × esto. '
            + 'Con 0,7 y la bodega llena, 3 g pesan en el casco como 4,4 g.',
    },
    {
        id: 'estructura_bataneo_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'BATANEO_DB',
        nombre: 'Bataneo antes de la pérdida', min: -40, max: 6, paso: 0.5, defecto: -7, unidad: 'dB',
        explica: 'El traqueteo del fuselaje cuando el ángulo de ataque se acerca a la pérdida y dentro de ella (a tope).',
    },
    {
        id: 'estructura_bataneo_margen', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'BATANEO_MARGEN',
        nombre: 'Grados de aviso antes de la pérdida', min: 0.5, max: 10, paso: 0.5, defecto: 4, unidad: '°',
        explica: 'El bataneo (sonido y temblor de cabina) empieza estos grados ANTES del ángulo de pérdida del IFCS. '
            + 'Más = el aviso llega antes.',
    },
    {
        id: 'estructura_golpe_carga_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'GOLPE_CARGA_DB',
        nombre: 'Golpe de una caja suelta', min: -40, max: 6, paso: 0.5, defecto: -3, unidad: 'dB',
        explica: 'El golpe sordo en la bodega con el aviso «¡CRASH! Carga suelta», para una caja a 5 m/s o más. '
            + 'Una caja lenta suena hasta 12 dB más bajo.',
    },
    {
        id: 'estructura_tren_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'TREN_DB',
        nombre: 'Motor del tren de aterrizaje', min: -40, max: 6, paso: 0.5, defecto: -12, unidad: 'dB',
        explica: 'El motor mientras el tren sale o se recoge (recogerlo suena 1,5 dB más). El cierre al acabar suena 4 dB más.',
    },
    {
        id: 'estructura_toma_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'TOMA_DB',
        nombre: 'Golpe al tocar suelo', min: -40, max: 6, paso: 0.5, defecto: -2, unidad: 'dB',
        explica: 'El golpe del tren al posarse, con un toque duro. Uno suave suena hasta 14 dB más bajo.',
    },
    {
        id: 'estructura_toma_dura', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'TOMA_DURA',
        nombre: 'Velocidad de un toque duro', min: 0.5, max: 15, paso: 0.1, defecto: 4, unidad: 'm/s',
        explica: 'Bajando a esta velocidad al tocar suelo el golpe suena a tope y el casco cruje; a vez y media, gime.',
    },
    {
        id: 'estructura_fuera_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'FUERA_DB',
        nombre: 'Estructura vista desde fuera', min: -40, max: 0, paso: 0.5, defecto: -9, unidad: 'dB',
        explica: 'Con la cámara fuera de la cabina, los crujidos, el bataneo y la caja suelta bajan esto '
            + '(llegan por el casco: se oyen sentado dentro). El tren y la toma no cambian.',
    },
    // Hielo, motores tocados y efecto suelo (20/10/2026, telemetria del IFCS y sistemas).
    {
        id: 'estructura_hielo_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'HIELO_DB',
        nombre: 'Hielo que cuaja en el casco', min: -40, max: 6, paso: 0.5, defecto: -14, unidad: 'dB',
        explica: 'El chisporroteo del hielo al acumularse en el casco (volando con frío y humedad), con el casco muy helado. '
            + 'Con poco hielo suena unos 7 dB más bajo; cuanto más deprisa cuaja, más a menudo.',
    },
    {
        id: 'estructura_hielo_suelta_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'HIELO_SUELTA_DB',
        nombre: 'Placas de hielo que se sueltan', min: -40, max: 6, paso: 0.5, defecto: -8, unidad: 'dB',
        explica: 'El chasquido de las placas de hielo al desprenderse del casco: a ráfagas en la reentrada (a tope), '
            + 'sueltas y unos 10 dB más bajas al salir del frío.',
    },
    {
        id: 'estructura_hielo_bataneo', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'HIELO_BATANEO',
        nombre: 'Más bataneo con el casco helado', min: 0, max: 3, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Con el casco helado a tope el bataneo cerca de la pérdida suena 1 + esto veces más fuerte. '
            + 'Además empieza antes, porque el hielo adelanta la pérdida (eso lo pone el vuelo, «hielo_perdida»).',
    },
    {
        id: 'estructura_motor_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'MOTOR_DB',
        nombre: 'Motor tocado que suena áspero', min: -40, max: 6, paso: 0.5, defecto: -10, unidad: 'dB',
        explica: 'El traqueteo irregular de un motor dañado, del lado en que está (babor o estribor), con el motor muy mal '
            + 'y gas a fondo. Uno solo rozado suena unos 7 dB más bajo, y al ralentí otros 9.',
    },
    {
        id: 'estructura_tos_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'TOS_DB',
        nombre: 'Motor que tose', min: -40, max: 6, paso: 0.5, defecto: -6, unidad: 'dB',
        explica: 'Los petardazos de un motor que ya no rinde entero (salud por debajo del 60 %), de su lado; más a menudo '
            + 'cuanto peor está y más gas se le pide. Un motor que se para en marcha suena 2 dB más.',
    },
    {
        id: 'estructura_colchon_db', grupo: 'Sonido de la nave', lado: 'cliente', archivo: 'client/scripts/EstructuraSonora.gd', c: 'COLCHON_DB',
        nombre: 'Colchón de aire (efecto suelo)', min: -40, max: 6, paso: 0.5, defecto: -16, unidad: 'dB',
        explica: 'El retumbo grave de la panza volando rasante y deprisa sobre el suelo o el mar (efecto suelo a tope, '
            + 'a 70 m/s o más). Al entrar en el colchón, un golpe de aire 6 dB más fuerte.',
    },
    {
        id: 'musica_agache_db', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/MusicaFondo.gd', c: 'AGACHE_DB',
        nombre: 'Cuánto baja la música de fondo', min: -40, max: 0, paso: 1, defecto: -12, unidad: 'dB',
        explica: 'Cuando algo tiene que oírse por encima (la radio de la nave, las voces), la música de fondo baja esto.',
    },
    {
        id: 'musica_fundido_s', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/MusicaFondo.gd', c: 'FUNDIDO',
        nombre: 'Fundido de la música', min: 0.1, max: 10, paso: 0.1, defecto: 1.8, unidad: 's',
        explica: 'Lo que tarda la música en entrar, subir o bajar.',
    },
    {
        id: 'ambiente_lecho_db', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/SonidoAmbiente.gd', c: 'DB_LECHO',
        nombre: 'Ambiente de fondo del planeta', min: -40, max: 6, paso: 0.5, defecto: -8, unidad: 'dB',
        explica: 'El sonido continuo del lugar (bosque, desierto, ciudad...) a pie.',
    },
    {
        id: 'ambiente_viento_db', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/SonidoAmbiente.gd', c: 'DB_VIENTO',
        nombre: 'Viento a pie', min: -40, max: 6, paso: 0.5, defecto: -10, unidad: 'dB',
        explica: 'El viento que se oye a pie.',
    },
    {
        id: 'ambiente_puntual_db', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/SonidoAmbiente.gd', c: 'DB_PUNTUAL',
        nombre: 'Sonidos sueltos del entorno', min: -40, max: 6, paso: 0.5, defecto: -6, unidad: 'dB',
        explica: 'Pájaros, insectos, crujidos: los sonidos sueltos del lugar.',
    },
    {
        id: 'ambiente_pasos_db', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/SonidoAmbiente.gd', c: 'DB_PASO',
        nombre: 'Pasos', min: -40, max: 6, paso: 0.5, defecto: -20, unidad: 'dB',
        explica: 'El volumen de los pasos del piloto.',
    },
    {
        id: 'refineria_rumor_db', grupo: 'Música y ambiente', lado: 'cliente', archivo: 'client/scripts/RefineriaRumor.gd', c: 'VOLUMEN_DB',
        nombre: 'Rumor de la refinería', min: -60, max: 0, paso: 1, defecto: -17, unidad: 'dB',
        explica: 'Lo que se oye la refinería de a bordo desde otras partes de la nave.',
    },
    {
        id: 'radio_fundido_corte', grupo: 'Radio de la nave', lado: 'cliente', archivo: 'client/scripts/Radio.gd', c: 'FUNDIDO_CORTE',
        nombre: 'Fundido al cortar un tema', min: 0, max: 5, paso: 0.1, defecto: 0.6, unidad: 's',
        explica: 'Cuando una noticia corta la música, el tema se apaga en estos segundos (un corte seco suena a fallo).',
    },
    {
        id: 'radio_espera_locutor', grupo: 'Radio de la nave', lado: 'cliente', archivo: 'client/scripts/Radio.gd', c: 'ESPERA_LOCUTOR',
        nombre: 'Espera al locutor', min: 0, max: 120, paso: 1, defecto: 15, unidad: 's',
        explica: 'Si el locutor no cuenta una noticia en estos segundos, sale en el cartel de siempre.',
    },
    {
        id: 'radio_agudos', grupo: 'Radio de la nave', lado: 'cliente', archivo: 'client/scripts/Radio.gd', c: 'PASO_BAJO_NAVE',
        nombre: 'Agudos de la radio con buena señal', min: 1000, max: 20000, paso: 100, defecto: 4200, unidad: 'Hz',
        explica: 'Hasta qué frecuencia se oye la radio de la cabina con la señal limpia. Más alto = suena más clara y menos a radio.',
    },
    {
        id: 'radio_agudos_interferencia', grupo: 'Radio de la nave', lado: 'cliente', archivo: 'client/scripts/Radio.gd', c: 'PASO_BAJO_INTERFERENCIA',
        nombre: 'Agudos de la radio con mala señal', min: 500, max: 20000, paso: 100, defecto: 2400, unidad: 'Hz',
        explica: 'Con la peor señal, la radio se oye apagada hasta esta frecuencia.',
    },
    {
        id: 'radio_graves', grupo: 'Radio de la nave', lado: 'cliente', archivo: 'client/scripts/Radio.gd', c: 'PASO_ALTO_NAVE',
        nombre: 'Corte de graves de la radio', min: 20, max: 2000, paso: 10, defecto: 300, unidad: 'Hz',
        explica: 'Por debajo de esta frecuencia la radio de la cabina no tiene graves (como un altavoz pequeño). Más bajo = más cuerpo.',
    },
];
