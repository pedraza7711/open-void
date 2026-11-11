/**
 * Ajustes de la mineria (asteroides y yacimientos), la prospeccion con el speeder, el sifon de
 * los gigantes gaseosos, la pesca y la refineria de a bordo. Formato: ver server/ajustes.js.
 */
module.exports = [
    // ------------------------------------------------------------ laser minero
    {
        id: 'mineria_pulso_s', grupo: 'Láser minero', lado: 'servidor', archivo: 'server/server.js', c: 'MINERIA_PULSO_S',
        nombre: 'Segundos por pulso', min: 0.5, max: 30, paso: 0.5, defecto: 4, unidad: 's',
        explica: 'Cada cuánto saca mineral el láser (las mejoras del láser lo recortan). Con 4 s y 1 unidad por pulso, una bodega '
            + 'de 20 unidades se llena en unos 80 segundos. Más bajo = se mina más deprisa.',
    },
    {
        id: 'mineria_por_pulso', grupo: 'Láser minero', lado: 'servidor', archivo: 'server/server.js', c: 'MINERIA_POR_PULSO',
        nombre: 'Unidades por pulso', min: 1, max: 20, paso: 1, defecto: 1, unidad: 'u',
        explica: 'Unidades de mineral que saca cada pulso del láser.',
    },
    {
        id: 'mineria_condensador_asteroide', grupo: 'Láser minero', lado: 'servidor',
        nombre: 'Gasto de condensador en asteroides', min: 0, max: 50, paso: 0.1, defecto: 7.2, unidad: '/s',
        explica: 'Condensador por segundo que gasta el láser minando un asteroide (el condensador se regenera a 6/s). '
            + 'Por encima de 6 el condensador baja mientras minas; 0 = minar no gasta.',
    },
    {
        id: 'mineria_condensador_superficie', grupo: 'Láser minero', lado: 'servidor',
        nombre: 'Gasto de condensador en superficie', min: 0, max: 50, paso: 0.1, defecto: 10.4, unidad: '/s',
        explica: 'Lo mismo minando un yacimiento en la superficie de un planeta.',
    },
    {
        tambien: [{ archivo: 'client/scripts/MainManager.gd', c: '_RESERVA_MINERIA_VISUAL' }],
        id: 'mineria_reserva', grupo: 'Láser minero', lado: 'ambos', archivo: 'server/server.js', c: 'MINING_CAP_RESERVE',
        nombre: 'Reserva de condensador', min: 0, max: 200, paso: 1, defecto: 20, unidad: '',
        explica: 'La minería nunca baja el condensador de aquí: siempre queda algo para disparar si te atacan mientras minas.',
    },
    {
        id: 'mineral_volumen', grupo: 'Láser minero', lado: 'servidor', archivo: 'server/economy.js', c: 'ORE_VOLUME',
        nombre: 'Volumen de una unidad de mineral', min: 1, max: 200, paso: 1, defecto: 25, unidad: 'm³',
        explica: 'Lo que ocupa en la bodega cada unidad de mineral. Una bodega base son 500 m³: con 25, caben 20 unidades. '
            + 'Más bajo = caben más unidades (y cada viaje rinde más).',
    },
    // ------------------------------------------------------------ yacimientos
    {
        id: 'yac_por_planeta', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'POR_PLANETA',
        nombre: 'Yacimientos de tierra por planeta', min: 0, max: 30, paso: 1, defecto: 4, unidad: '',
        explica: 'Cuántos yacimientos activos hay a la vez en la tierra de cada planeta (al agotarse uno, nace otro).',
    },
    {
        id: 'yac_por_planeta_mar', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'POR_PLANETA_MAR',
        nombre: 'Yacimientos submarinos por planeta', min: 0, max: 30, paso: 1, defecto: 2, unidad: '',
        explica: 'Además de los de tierra, en los planetas con mar.',
    },
    {
        id: 'yac_cantidad_min', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'CANTIDAD_MIN',
        nombre: 'Mineral mínimo de un yacimiento', min: 1, max: 5000, paso: 5, defecto: 60, unidad: 'u',
        explica: 'Unidades de mineral con las que nace un yacimiento, como poco.',
    },
    {
        id: 'yac_cantidad_max', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'CANTIDAD_MAX',
        nombre: 'Mineral máximo de un yacimiento', min: 1, max: 5000, paso: 5, defecto: 120, unidad: 'u',
        explica: 'Y como mucho.',
    },
    {
        id: 'yac_riqueza_min', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'RIQUEZA_MIN',
        nombre: 'Riqueza mínima', min: 0.1, max: 10, paso: 0.1, defecto: 1.6, unidad: '×',
        explica: 'La riqueza multiplica lo que da cada pulso del láser en un yacimiento. Este es el mínimo con el que nace.',
    },
    {
        id: 'yac_riqueza_max', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'RIQUEZA_MAX',
        nombre: 'Riqueza máxima', min: 0.1, max: 10, paso: 0.1, defecto: 2.5, unidad: '×',
        explica: 'Y el máximo.',
    },
    {
        id: 'yac_reposicion_min', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'REPOSICION_MS', mult: 60000,
        env: 'NAVES_YACIMIENTO_REPOSICION_MS',
        nombre: 'Tiempo hasta que nace otro', min: 0.5, max: 240, paso: 0.5, defecto: 5, unidad: 'min',
        explica: 'Minutos desde que se agota un yacimiento hasta que aparece uno nuevo en otro sitio.',
    },
    {
        id: 'yac_lejos_pilotos', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'LEJOS_DE_PILOTOS',
        nombre: 'Nacen lejos de los pilotos', min: 0, max: 20000, paso: 100, defecto: 2500, unidad: 'm',
        explica: 'Un yacimiento nuevo nunca aparece más cerca que esto de un piloto (no surge delante de tus narices).',
    },
    {
        id: 'yac_separacion', grupo: 'Yacimientos en los planetas', lado: 'servidor', archivo: 'server/yacimientos.js', c: 'ENTRE_YACIMIENTOS',
        nombre: 'Separación entre yacimientos', min: 0, max: 20000, paso: 100, defecto: 1500, unidad: 'm',
        explica: 'Distancia mínima entre dos yacimientos.',
    },
    // ------------------------------------------------------------ prospeccion
    {
        id: 'prosp_cristales', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'POR_YACIMIENTO',
        nombre: 'Cristales por yacimiento', min: 0, max: 50, paso: 1, defecto: 7, unidad: '',
        explica: 'Afloramientos de cristal que asoman alrededor de cada yacimiento, para recoger con el speeder.',
    },
    {
        id: 'prosp_dist_min', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'DIST_MIN',
        nombre: 'Distancia mínima de los cristales', min: 0, max: 5000, paso: 10, defecto: 120, unidad: 'm',
        explica: 'Los cristales salen a esta distancia del centro del yacimiento, como poco…',
    },
    {
        id: 'prosp_dist_max', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'DIST_MAX',
        nombre: 'Distancia máxima de los cristales', min: 10, max: 10000, paso: 10, defecto: 750, unidad: 'm',
        explica: '…y como mucho a esta.',
    },
    {
        id: 'prosp_rebrota_min', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'REBROTA_MS', mult: 60000,
        env: 'NAVES_AFLORAMIENTO_REBROTA_MS',
        nombre: 'Los cristales vuelven a salir a los', min: 0.5, max: 240, paso: 0.5, defecto: 10, unidad: 'min',
        explica: 'Minutos hasta que vuelve a crecer un cristal recogido.',
    },
    {
        tambien: [{ archivo: 'client/scripts/ProspeccionSpeeder.gd', c: 'RECOGER', mult: 0.7777778 }],
        id: 'prosp_alcance', grupo: 'Prospección con el speeder', lado: 'ambos', archivo: 'server/prospeccion.js', c: 'ALCANCE_RECOGER',
        nombre: 'Alcance para recoger', min: 1, max: 50, paso: 0.5, defecto: 9, unidad: 'm',
        explica: 'A qué distancia del cristal hay que pasar con el speeder para recogerlo.',
    },
    {
        id: 'prosp_carga_speeder', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'CARGA_SPEEDER',
        nombre: 'Capacidad de la parrilla del speeder', min: 1, max: 500, paso: 1, defecto: 40, unidad: 'u',
        explica: 'Unidades de cristal que caben en la parrilla del speeder.',
    },
    {
        id: 'prosp_pago_sondeo', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'PAGO_SONDEO',
        nombre: 'Pago base de un sondeo', min: 0, max: 5000, paso: 10, defecto: 120, unidad: 'cr',
        explica: 'Créditos por el informe de un sondeo con la sonda del speeder.',
    },
    {
        id: 'prosp_pago_riqueza', grupo: 'Prospección con el speeder', lado: 'servidor', archivo: 'server/prospeccion.js', c: 'PAGO_POR_RIQUEZA',
        nombre: 'Pago extra por riqueza', min: 0, max: 5000, paso: 10, defecto: 60, unidad: 'cr',
        explica: 'Créditos de más por cada punto de riqueza del yacimiento sondeado.',
    },
    {
        tambien: [{ archivo: 'client/scripts/ProspeccionSpeeder.gd', c: 'SONDEO_VEL', mult: 0.7777778 }],
        id: 'prosp_vel_sondeo', grupo: 'Prospección con el speeder', lado: 'ambos', archivo: 'server/prospeccion.js', c: 'VEL_SONDEO',
        nombre: 'Velocidad máxima para sondear', min: 0.5, max: 60, paso: 0.5, defecto: 9, unidad: 'm/s',
        explica: 'Más rápido que esto, la sonda no se clava.',
    },
    // ------------------------------------------------------------ sifon
    {
        tambien: [{ archivo: 'client/scripts/MFDLienzo.gd', c: 'GAS_MIN' }],
        id: 'gas_prof_min', grupo: 'Sifón de gas', lado: 'ambos', archivo: 'server/gas.js', c: 'PROF_MIN',
        nombre: 'Profundidad mínima para sorber', min: 0, max: 1000, paso: 5, defecto: 40, unidad: 'm',
        explica: 'Metros bajo la capa de nubes de un gaseoso a partir de los que el sifón empieza a sacar gas.',
    },
    {
        tambien: [{ archivo: 'client/scripts/MFDLienzo.gd', c: 'GAS_HELIO' }],
        id: 'gas_prof_helio', grupo: 'Sifón de gas', lado: 'ambos', archivo: 'server/gas.js', c: 'PROF_HELIO',
        nombre: 'Profundidad del Helio-3', min: 0, max: 1600, paso: 10, defecto: 700, unidad: 'm',
        explica: 'Desde esta profundidad el sifón saca Helio-3 (más valioso) en vez de Hidrógeno. Con la profundidad segura en 450, '
            + 'llegar aquí cuesta casco.',
    },
    {
        tambien: [{ archivo: 'client/scripts/MFDLienzo.gd', c: 'GAS_VEL' }],
        id: 'gas_vel_max', grupo: 'Sifón de gas', lado: 'ambos', archivo: 'server/gas.js', c: 'VEL_MAX',
        nombre: 'Velocidad máxima con el sifón', min: 1, max: 500, paso: 1, defecto: 70, unidad: 'm/s',
        explica: 'Más rápido que esto la toma se ahoga y no entra nada.',
    },
    {
        id: 'gas_pulso_s', grupo: 'Sifón de gas', lado: 'servidor', archivo: 'server/gas.js', c: 'PULSO_S',
        nombre: 'Segundos por unidad de Hidrógeno', min: 0.5, max: 60, paso: 0.5, defecto: 6, unidad: 's',
        explica: 'Con el sifón de nivel 1 (los niveles mejores lo recortan).',
    },
    {
        id: 'gas_helio_lento', grupo: 'Sifón de gas', lado: 'servidor', archivo: 'server/gas.js', c: 'HELIO_LENTO',
        nombre: 'El Helio-3 tarda', min: 1, max: 10, paso: 0.1, defecto: 2, unidad: '×',
        explica: 'Veces más que el Hidrógeno en sacar cada unidad.',
    },
    // ------------------------------------------------------------ pesca
    {
        id: 'pesca_altura', grupo: 'Pesca', lado: 'ambos', archivo: 'server/juego/bucle.js', c: 'PESCA_ALTURA',
        tambien: [{ archivo: 'client/scripts/MFDLienzo.gd', c: 'SONAR_CABLE' }, { archivo: 'client/scripts/RedPesca.gd', c: 'CABLE' }],
        nombre: 'Largo del cable de la red', min: 5, max: 100, paso: 1, defecto: 25, unidad: 'm',
        explica: 'Para pescar en rasante hay que ir como mucho a esta altura sobre el agua (la red cuelga de un cable de este largo).',
    },
    {
        id: 'pesca_vel_min', grupo: 'Pesca', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'PESCA_VEL_MIN', env: 'NAVES_PESCA_VEL_MIN',
        nombre: 'Velocidad mínima pescando', min: 0, max: 100, paso: 1, defecto: 15, unidad: 'm/s',
        explica: 'En rasante hay que ir al menos a esta velocidad para que la red pesque.',
    },
    {
        id: 'pesca_vel_max', grupo: 'Pesca', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'PESCA_VEL_MAX',
        nombre: 'Velocidad máxima pescando', min: 5, max: 300, paso: 1, defecto: 45, unidad: 'm/s',
        explica: 'Más rápido que esto la red se rompe.',
    },
    {
        id: 'pesca_pulso_s', grupo: 'Pesca', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'PESCA_PULSO_S', env: 'NAVES_PESCA_PULSO_S',
        nombre: 'Segundos por tirón en rasante', min: 0.2, max: 30, paso: 0.1, defecto: 1.5, unidad: 's',
        explica: 'Cada cuánto entra pescado en la red mientras se pesca en rasante sobre un banco.',
    },
    {
        tambien: [{ archivo: 'client/scripts/MFDLienzo.gd', c: 'SONAR_PAIRO_VEL' }],
        id: 'pesca_pairo_vel', grupo: 'Pesca', lado: 'ambos', archivo: 'server/juego/bucle.js', c: 'PESCA_PAIRO_VEL',
        nombre: 'Velocidad máxima al pairo', min: 0, max: 30, paso: 0.5, defecto: 4, unidad: 'm/s',
        explica: 'Amarizada y casi parada sobre el banco, la red se echa a mano: hay que ir más lento que esto.',
    },
    {
        id: 'pesca_pairo_pulso_s', grupo: 'Pesca', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'PESCA_PAIRO_PULSO_S',
        nombre: 'Segundos por tirón al pairo', min: 0.5, max: 60, paso: 0.5, defecto: 4, unidad: 's',
        explica: 'Al pairo se pesca más despacio (y la mitad por tirón), pero sin pilotar.',
    },
    {
        id: 'pesca_gracia_s', grupo: 'Pesca', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'PESCA_GRACIA_S',
        nombre: 'Margen al salirse del banco', min: 0, max: 30, paso: 0.5, defecto: 3, unidad: 's',
        explica: 'Salirse del banco (o de la altura o la velocidad) un momento no pierde el tirón en curso: se espera esto.',
    },
    {
        id: 'amarizaje_blando', grupo: 'Pesca', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'AMARIZAJE_BLANDO',
        nombre: 'Golpe al amarizar', min: 0, max: 1, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: 'Amarizar golpea esta fracción de lo que golpearía posarse igual de rápido en roca (el agua cede).',
    },
    {
        id: 'cardumen_por_planeta', grupo: 'Pesca', lado: 'servidor', archivo: 'server/cardumenes.js', c: 'POR_PLANETA',
        nombre: 'Bancos de peces por planeta', min: 0, max: 40, paso: 1, defecto: 6, unidad: '',
        explica: 'Cuántos bancos de peces hay a la vez en el mar de cada planeta.',
    },
    {
        id: 'cardumen_radio', grupo: 'Pesca', lado: 'servidor', archivo: 'server/cardumenes.js', c: 'RADIO',
        nombre: 'Tamaño de un banco', min: 10, max: 1000, paso: 5, defecto: 120, unidad: 'm',
        explica: 'Radio dentro del que se pesca en un banco.',
    },
    {
        id: 'cardumen_reposicion_min', grupo: 'Pesca', lado: 'servidor', archivo: 'server/cardumenes.js', c: 'REPOSICION_MS', mult: 60000,
        env: 'NAVES_CARDUMEN_REPOSICION_MS',
        nombre: 'Tiempo hasta que nace otro banco', min: 0.5, max: 120, paso: 0.5, defecto: 3, unidad: 'min',
        explica: 'Minutos desde que se agota un banco hasta que aparece otro.',
    },
    // ------------------------------------------------------------ refineria
    {
        id: 'refineria_s', grupo: 'Refinería de a bordo', lado: 'servidor', archivo: 'server/refineria.js', c: 'REFINADO_S', env: 'NAVES_REFINADO_S',
        nombre: 'Segundos por caja', min: 1, max: 300, paso: 1, defecto: 12, unidad: 's',
        explica: 'Lo que tarda la refinería en sacar cada caja de refinado.',
    },
    {
        id: 'refineria_enfriado_s', grupo: 'Refinería de a bordo', lado: 'servidor', archivo: 'server/refineria.js', c: 'ENFRIADO_S', env: 'NAVES_ENFRIADO_S',
        nombre: 'Enfriado de la caja', min: 0, max: 120, paso: 1, defecto: 8, unidad: 's',
        explica: 'La caja recién salida está al rojo: segundos hasta que se puede coger.',
    },
    {
        id: 'refineria_recalentar_s', grupo: 'Refinería de a bordo', lado: 'servidor', archivo: 'server/refineria.js', c: 'RECALENTAR_S', env: 'NAVES_RECALENTAR_S',
        nombre: 'Espera para recalentar', min: 0, max: 600, paso: 5, defecto: 60, unidad: 's',
        explica: 'Tras apagarla, lo que tarda la refinería en volver a estar caliente para seguir.',
    },
    {
        id: 'refineria_purga_s', grupo: 'Refinería de a bordo', lado: 'servidor', archivo: 'server/refineria.js', c: 'PURGA_S', env: 'NAVES_PURGA_S',
        nombre: 'Duración de la purga', min: 0, max: 60, paso: 0.5, defecto: 4, unidad: 's',
        explica: 'Lo que tarda en purgarse la refinería.',
    },
    {
        tambien: [{ archivo: 'client/scripts/MainManager.gd', c: 'REFINADO_UNIDADES' }],
        id: 'refinado_unidades', grupo: 'Refinería de a bordo', lado: 'ambos', archivo: 'server/cajas.js', c: 'REFINADO_UNIDADES',
        nombre: 'Mineral por caja de refinado', min: 1, max: 50, paso: 1, defecto: 5, unidad: 'u',
        explica: 'Unidades de mineral que lleva cada caja de refinado.',
    },
    // ------------------------------------------------------------ almacen
    {
        tambien: [{ archivo: 'client/scripts/AlmacenPanel.gd', c: 'CAPACIDAD_DEFECTO' }],
        id: 'almacen_capacidad', grupo: 'Almacén de casa', lado: 'ambos', archivo: 'server/almacen.js', c: 'CAPACIDAD',
        nombre: 'Capacidad del almacén', min: 20, max: 100000, paso: 20, defecto: 2000, unidad: 'u',
        explica: 'Unidades de mineral suelto que caben en el almacén de casa (una bodega base son 20).',
    },
    {
        tambien: [{ archivo: 'client/scripts/CargaAPie.gd', c: 'MAX_CAJAS_CASA' }],
        id: 'almacen_cajas', grupo: 'Almacén de casa', lado: 'ambos', archivo: 'server/almacen.js', c: 'CAJAS_MAX',
        nombre: 'Cajas en el almacén', min: 1, max: 1000, paso: 1, defecto: 60, unidad: '',
        explica: 'Cajas de refinado que caben en el almacén, aparte del mineral suelto.',
    },
    {
        tambien: [{ archivo: 'client/scripts/AlmacenPanel.gd', c: 'ALCANCE' }],
        id: 'almacen_alcance', grupo: 'Almacén de casa', lado: 'ambos', archivo: 'server/almacen.js', c: 'ALCANCE',
        nombre: 'Distancia para abrir el almacén', min: 5, max: 200, paso: 1, defecto: 34, unidad: 'm',
        explica: 'A qué distancia del centro de la casa hay que estar a pie para usar el almacén.',
    },
];
