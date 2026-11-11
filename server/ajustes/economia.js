/**
 * Ajustes de la economia: reparaciones, refinado, el mercado de minerales, el taller, la
 * industria (gremios, andamiaje, mercado de ciudad), las empresas de transporte y la vivienda.
 * Formato: ver server/ajustes.js.
 */
module.exports = [
    // ------------------------------------------------------------ reparaciones y venta
    {
        id: 'reparar_blindaje', grupo: 'Reparaciones y venta', lado: 'servidor', archivo: 'server/economy.js', c: 'REPAIR_PRICE_ARMOR',
        nombre: 'Precio por punto de blindaje', min: 0, max: 100, paso: 0.1, defecto: 2, unidad: 'cr',
        explica: 'Lo que cuesta reparar cada punto de blindaje en una ciudad (el escudo se regenera solo y no se cobra).',
    },
    {
        id: 'reparar_casco', grupo: 'Reparaciones y venta', lado: 'servidor', archivo: 'server/economy.js', c: 'REPAIR_PRICE_HULL',
        nombre: 'Precio por punto de casco', min: 0, max: 100, paso: 0.1, defecto: 5, unidad: 'cr',
        explica: 'Lo que cuesta reparar cada punto de casco. Es caro a propósito: es el castigo de que te revienten.',
    },
    {
        id: 'taller_sistemas_factor', grupo: 'Reparaciones y venta', lado: 'servidor',
        nombre: 'Taller: veces lo que cuesta a pie', min: 1, max: 20, paso: 0.5, defecto: 4, unidad: '×',
        explica: 'Reparar una pieza o una línea en el taller de una ciudad cuesta esto veces lo que valen los componentes que gastarías reparándola tú a pie (F8).',
    },
    {
        id: 'taller_sistemas_salud', grupo: 'Reparaciones y venta', lado: 'servidor',
        nombre: 'Taller: salud en que deja las piezas', min: 0.1, max: 1, paso: 0.05, defecto: 0.8, unidad: '',
        explica: 'Una pieza reparada en el taller sale a esta salud (0,8 = 80 %); la que ya está a eso o más no la toca. Al 100 % solo se deja reparándola a pie.',
    },
    {
        tambien: [{ archivo: 'client/scripts/NetworkManager.gd', c: 'REFINADO_BONUS' }],
        id: 'refinado_bonus', grupo: 'Reparaciones y venta', lado: 'ambos', archivo: 'server/economy.js', c: 'REFINADO_BONUS',
        nombre: 'Plus del mineral refinado', min: 1, max: 5, paso: 0.05, defecto: 1.3, unidad: '×',
        explica: 'Una caja de refinado se vende por esto veces lo que valdría su mineral en bruto.',
    },
    {
        id: 'entrega_a_mano', grupo: 'Reparaciones y venta', lado: 'servidor', archivo: 'server/economy.js', c: 'ENTREGA_A_MANO',
        nombre: 'Plus por entregar a mano', min: 1, max: 3, paso: 0.05, defecto: 1.1, unidad: '×',
        explica: 'Llevar la caja a pie hasta la bahía de un puesto paga esto veces más, encima del plus de refinado.',
    },
    // ------------------------------------------------------------ mercado de minerales
    {
        id: 'mercado_saturacion', grupo: 'Mercado de minerales', lado: 'servidor', archivo: 'server/mercado.js', c: 'SATURACION',
        nombre: 'Unidades hasta saturar', min: 10, max: 5000, paso: 10, defecto: 150, unidad: 'u',
        explica: 'Cuánto mineral hay que vender en una ciudad para que el precio caiga al mínimo. Más alto = vender mucho apenas hunde el precio.',
    },
    {
        id: 'mercado_mod_min', grupo: 'Mercado de minerales', lado: 'servidor', archivo: 'server/mercado.js', c: 'MOD_MINIMO',
        nombre: 'Precio mínimo al saturar', min: 0.05, max: 1, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'Con el mercado saturado, el mineral se paga a esta fracción de su precio. 1 = vender mucho no baja el precio nunca.',
    },
    {
        id: 'mercado_recuperacion_h', grupo: 'Mercado de minerales', lado: 'servidor', archivo: 'server/mercado.js', c: 'RECUPERACION_MS_COMPLETA', mult: 3600000,
        nombre: 'Horas para recuperarse del todo', min: 0.25, max: 72, paso: 0.25, defecto: 8, unidad: 'h',
        explica: 'Lo que tarda el precio en volver a la normalidad desde saturado (proporcional: medio saturado, la mitad).',
    },
    // ------------------------------------------------------------ taller
    {
        id: 'taller_calidad_catalogo', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'CALIDAD_CATALOGO',
        nombre: 'Calidad de un módulo de tienda', min: 0, max: 1, paso: 0.01, defecto: 0.35, unidad: '',
        explica: 'A qué calidad (0 a 1) equivale un módulo comprado en tienda. Lo fabricado por encima de esto rinde más; por debajo, igual que el de tienda.',
    },
    {
        id: 'taller_extra_calidad', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'EXTRA_POR_CALIDAD',
        nombre: 'Extra por calidad', min: 0, max: 20, paso: 0.1, defecto: 2.5, unidad: '',
        explica: 'Pasos de mejora de módulo por cada punto de calidad por encima del de tienda. Más alto = lo fabricado con buen mineral es mucho mejor.',
    },
    {
        id: 'taller_tope_mejora', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'TOPE_MEJORA',
        nombre: 'Tope de mejora por práctica', min: 0, max: 1, paso: 0.01, defecto: 0.2, unidad: '',
        explica: 'Fabricar un plano muchas veces lo mejora poco a poco hasta este tope (+20 %).',
    },
    {
        id: 'taller_serie_penaliza', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'SERIE_PENALIZA',
        nombre: 'Pérdida al fabricar en serie', min: 0, max: 0.5, paso: 0.01, defecto: 0.05, unidad: '',
        explica: 'Lo fabricado en serie sale esta fracción peor que lo fabricado de uno en uno.',
    },
    {
        id: 'taller_serie_s', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'SERIE_S', env: 'NAVES_TALLER_SERIE_S',
        nombre: 'Segundos por unidad en serie', min: 1, max: 600, paso: 1, defecto: 20, unidad: 's',
        explica: 'Lo que tarda el taller en sacar cada unidad de una serie.',
    },
    {
        id: 'taller_aguante_min_h', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'AGUANTE_MIN_H',
        nombre: 'Aguante mínimo de una pieza', min: 0.5, max: 200, paso: 0.5, defecto: 4, unidad: 'h',
        explica: 'Horas de uso que aguanta una pieza fabricada con el peor material antes de desgastarse.',
    },
    {
        id: 'taller_aguante_max_h', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'AGUANTE_MAX_H',
        nombre: 'Aguante máximo de una pieza', min: 0.5, max: 500, paso: 0.5, defecto: 20, unidad: 'h',
        explica: 'Y con el mejor.',
    },
    {
        id: 'taller_desgaste_bajo', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'DESGASTE_BAJO',
        nombre: 'Umbral de pieza gastada', min: 0, max: 1, paso: 0.05, defecto: 0.25, unidad: '×',
        explica: 'Por debajo de esta fracción de su aguante, una pieza rinde menos (y se avisa).',
    },
    {
        id: 'taller_rinde_bajo', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'RINDE_BAJO',
        nombre: 'Rendimiento de una pieza gastada', min: 0, max: 1, paso: 0.05, defecto: 0.85, unidad: '×',
        explica: 'Una pieza gastada da esta fracción de su extra.',
    },
    {
        id: 'taller_repara_pierde', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'REPARA_PIERDE',
        nombre: 'Aguante que se pierde al reparar', min: 0, max: 1, paso: 0.01, defecto: 0.1, unidad: '×',
        explica: 'Cada reparación deja el aguante máximo de la pieza esta fracción más bajo.',
    },
    {
        id: 'taller_inv_max', grupo: 'Taller', lado: 'servidor', archivo: 'server/taller.js', c: 'INV_MAX',
        nombre: 'Capacidad del taller', min: 5, max: 1000, paso: 5, defecto: 80, unidad: '',
        explica: 'Componentes y piezas que caben guardados en el taller.',
    },
    // ------------------------------------------------------------ industria
    {
        id: 'andamiaje_por_fabricante', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'ANDAMIAJE_POR_FABRICANTE',
        nombre: 'Andamiaje: subida por fabricante', min: 0, max: 1, paso: 0.01, defecto: 0.15, unidad: '',
        explica: 'Cada piloto que fabrica un producto en una ciudad sube su precio de andamiaje (lo que paga la ciudad) esta fracción.',
    },
    {
        id: 'andamiaje_tope', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'ANDAMIAJE_TOPE',
        nombre: 'Andamiaje: tope', min: 1, max: 5, paso: 0.05, defecto: 1.6, unidad: '×',
        explica: 'El andamiaje no sube el precio por encima de esto.',
    },
    {
        id: 'andamiaje_retira', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'ANDAMIAJE_RETIRA',
        nombre: 'Andamiaje: se retira con', min: 1, max: 50, paso: 1, defecto: 3, unidad: 'fabricantes',
        explica: 'Con tantos fabricantes, la ciudad ya no necesita ayuda y retira el andamiaje.',
    },
    {
        id: 'npc_compra', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'NPC_COMPRA',
        nombre: 'Lo que pagan los NPC por lo fabricado', min: 0, max: 2, paso: 0.05, defecto: 0.4, unidad: '×',
        explica: 'Vender una pieza a un comerciante NPC da esta fracción de su valor.',
    },
    {
        id: 'gremio_por_ciudad', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'GREMIO_POR_CIUDAD',
        nombre: 'Encargos de gremio por ciudad', min: 0, max: 20, paso: 1, defecto: 3, unidad: '',
        explica: 'Cuántos encargos del gremio hay abiertos a la vez en cada ciudad.',
    },
    {
        id: 'gremio_plazo_dias', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'GREMIO_PLAZO', mult: 86400000,
        nombre: 'Plazo de un encargo de gremio', min: 0.25, max: 30, paso: 0.25, defecto: 3, unidad: 'días',
        explica: 'Lo que dura abierto un encargo del gremio.',
    },
    {
        id: 'gremio_urgente', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'GREMIO_URGENTE',
        nombre: 'Plus de un encargo urgente', min: 1, max: 5, paso: 0.05, defecto: 1.5, unidad: '×',
        explica: 'Un encargo urgente del gremio paga esto veces más.',
    },
    {
        id: 'mercado_por_piloto', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/industria.js', c: 'MERCADO_POR_PILOTO',
        nombre: 'Ofertas en el mercado por piloto', min: 1, max: 100, paso: 1, defecto: 10, unidad: '',
        explica: 'Cuántas cosas puede tener a la venta cada piloto en el mercado de ciudad.',
    },
    {
        id: 'lote_precio_min', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/lotes.js', c: 'PRECIO_MIN',
        nombre: 'Precio del mineral más impuro', min: 0, max: 2, paso: 0.05, defecto: 0.7, unidad: '×',
        explica: 'El mineral se paga según la pureza de su lote: el más impuro, a esta fracción del precio de su clase…',
    },
    {
        id: 'lote_precio_rango', grupo: 'Industria y gremios', lado: 'servidor', archivo: 'server/lotes.js', c: 'PRECIO_RANGO',
        nombre: 'Lo que suma la pureza máxima', min: 0, max: 3, paso: 0.05, defecto: 0.6, unidad: '×',
        explica: '…y el más puro, a eso más esto (0,7 + 0,6 = 1,3 veces).',
    },
    // ------------------------------------------------------------ empresas
    {
        id: 'empresa_coste', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'COSTE_FUNDAR',
        nombre: 'Coste de fundar una empresa', min: 0, max: 1000000, paso: 500, defecto: 15000, unidad: 'cr',
        explica: 'Lo que cuesta fundar una empresa de transporte.',
    },
    {
        id: 'empresa_rep', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'REP_FUNDAR',
        nombre: 'Reputación para fundarla', min: 0, max: 100, paso: 1, defecto: 30, unidad: '',
        explica: 'Reputación de transportista que hace falta para poder fundar una empresa.',
    },
    {
        id: 'empresa_coste_piloto', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'COSTE_PILOTO',
        nombre: 'Contratar un piloto', min: 0, max: 200000, paso: 100, defecto: 6000, unidad: 'cr',
        explica: 'Lo que cuesta contratar cada piloto NPC para la empresa.',
    },
    {
        id: 'empresa_sueldo_h', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'SUELDO_H',
        nombre: 'Sueldo por hora de cada piloto', min: 0, max: 10000, paso: 10, defecto: 300, unidad: 'cr/h',
        explica: 'Lo que cobra cada piloto contratado por hora.',
    },
    {
        id: 'empresa_max_pilotos', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'MAX_PILOTOS',
        nombre: 'Pilotos por empresa', min: 1, max: 50, paso: 1, defecto: 8, unidad: '',
        explica: 'Cuántos pilotos puede tener una empresa como mucho.',
    },
    {
        id: 'empresa_carga_s', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'CARGA_S',
        nombre: 'Carga y descarga por viaje', min: 0, max: 3600, paso: 10, defecto: 240, unidad: 's',
        explica: 'Lo que tarda un piloto contratado en cargar y descargar en cada viaje.',
    },
    {
        id: 'empresa_kg_viaje', grupo: 'Empresas de transporte', lado: 'servidor', archivo: 'server/empresas.js', c: 'KG_VIAJE',
        nombre: 'Kilos por viaje', min: 50, max: 20000, paso: 50, defecto: 900, unidad: 'kg',
        explica: 'Lo que lleva cada piloto contratado en un viaje.',
    },
    // ------------------------------------------------------------ vivienda
    {
        id: 'casa_precio', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/viviendas.js', c: 'PRECIO',
        nombre: 'Precio de una casa', min: 0, max: 1000000, paso: 100, defecto: 1200, unidad: 'cr',
        explica: 'Lo que cuesta comprar una parcela con su casa (unos dos viajes de mineral).',
    },
    {
        id: 'casa_obras', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/viviendas.js', c: 'PRECIO_OBRAS',
        nombre: 'Precio de las obras', min: 0, max: 100000, paso: 10, defecto: 100, unidad: 'cr',
        explica: 'Lo que cuesta cambiar el estilo de la casa (además del extra del estilo nuevo).',
    },
    {
        id: 'casa_mudanza', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/viviendas.js', c: 'PRECIO_MUDANZA',
        nombre: 'Precio de la mudanza', min: 0, max: 100000, paso: 10, defecto: 300, unidad: 'cr',
        explica: 'Lo que cuesta mudar la casa entera (con muebles, almacén y cajas) a otra parcela.',
    },
    {
        id: 'casa_separacion', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/viviendas.js', c: 'MIN_SEPARATION',
        nombre: 'Separación entre casas', min: 60, max: 5000, paso: 10, defecto: 240, unidad: 'm',
        explica: 'Distancia mínima entre dos casas al comprar parcela (no menos de 60: se solaparían las plataformas).',
    },
    {
        id: 'casa_relieve_max', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/viviendas.js', c: 'MAX_RELIEF',
        nombre: 'Desnivel máximo de una parcela', min: 2, max: 200, paso: 1, defecto: 18, unidad: 'm',
        explica: 'No se puede comprar parcela en un sitio con más desnivel que esto (la casa quedaría encaramada en un pilar).',
    },
    {
        id: 'casa_margen_orilla', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/viviendas.js', c: 'MARGEN_ORILLA',
        nombre: 'Margen sobre el mar de una parcela', min: 0, max: 30, paso: 0.5, defecto: 1.5, unidad: 'm',
        explica: 'Ningún punto de la parcela puede quedar a menos de esta altura sobre el nivel del mar. Más alto aleja las casas de la costa.',
    },
    {
        tambien: [{ archivo: 'client/scripts/ColocarCasa.gd', c: 'ALCANCE' }],
        id: 'casa_alcance_colocar', grupo: 'Vivienda', lado: 'ambos', archivo: 'server/server.js', c: 'ALCANCE_COLOCAR',
        nombre: 'Alcance de la vista cenital', min: 20, max: 1000, paso: 10, defecto: 150, unidad: 'm',
        explica: 'A qué distancia del piloto se puede elegir el sitio de la casa desde la vista cenital.',
    },
    {
        tambien: [{ archivo: 'client/scripts/DecoGeometria.gd', c: 'MAX_OBJETOS' }],
        id: 'deco_max_casa', grupo: 'Vivienda', lado: 'ambos', archivo: 'server/decoracion.js', c: 'MAX_OBJETOS',
        nombre: 'Muebles por casa', min: 1, max: 2000, paso: 1, defecto: 150, unidad: '',
        explica: 'Cuántas piezas de decoración caben en una casa.',
    },
    {
        tambien: [{ archivo: 'client/scripts/DecoNave.gd', c: 'MAX_OBJETOS' }],
        id: 'deco_max_nave', grupo: 'Vivienda', lado: 'ambos', archivo: 'server/deco_nave.js', c: 'MAX_OBJETOS',
        nombre: 'Muebles por nave', min: 1, max: 1000, paso: 1, defecto: 80, unidad: '',
        explica: 'Cuántas piezas de decoración caben dentro de una nave.',
    },
    {
        id: 'deco_alcance', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/decoracion.js', c: 'ALCANCE_EDICION',
        nombre: 'Distancia para amueblar', min: 5, max: 500, paso: 1, defecto: 70, unidad: 'm',
        explica: 'A qué distancia del centro de la casa hay que estar para amueblarla.',
    },
    {
        id: 'deco_por_pieza', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/deco_tienda.js', c: 'MAX_POR_PIEZA',
        nombre: 'Unidades guardadas de una misma pieza', min: 1, max: 9999, paso: 1, defecto: 99, unidad: '',
        explica: 'Cuántas unidades de una misma pieza se pueden tener sin colocar.',
    },
    {
        id: 'obra_max_piezas', grupo: 'Vivienda', lado: 'ambos', archivo: 'server/vivienda_obra.js', c: 'MAX_PIEZAS',
        nombre: 'Piezas de obra por casa', min: 10, max: 3000, paso: 10, defecto: 400, unidad: '',
        explica: 'Cuántas piezas de construcción (paredes, suelos, adornos) caben en una parcela.',
    },
    {
        id: 'obra_pisos', grupo: 'Vivienda', lado: 'ambos', archivo: 'server/vivienda_obra.js', c: 'PISOS',
        nombre: 'Pisos de una casa hecha a mano', min: 1, max: 8, paso: 1, defecto: 4, unidad: '',
        explica: 'Cuántos pisos se pueden levantar con piezas. Más pisos, más alta se ve la parcela desde lejos.',
    },
    {
        id: 'obra_voladizo', grupo: 'Vivienda', lado: 'ambos', archivo: 'server/vivienda_obra.js', c: 'VOLADIZO',
        nombre: 'Voladizo de un suelo', min: 0, max: 4, paso: 1, defecto: 1, unidad: 'celdas',
        explica: 'Cuántas celdas puede salirse un suelo de lo que lo sostiene (paredes o columnas de debajo).',
    },
    {
        id: 'obra_devolucion', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/vivienda_obra.js', c: 'DEVOLUCION',
        nombre: 'Material devuelto al quitar una pieza', min: 0, max: 1, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'Fracción del material de una pieza que vuelve al almacén al desmontarla.',
    },
    {
        id: 'deco_max_compra', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/deco_tienda.js', c: 'MAX_COMPRA',
        nombre: 'Piezas por compra', min: 1, max: 999, paso: 1, defecto: 20, unidad: '',
        explica: 'Cuántas piezas se pueden comprar de una vez en la tienda de decoración.',
    },
    {
        id: 'mochila_huecos', grupo: 'Vivienda', lado: 'servidor', archivo: 'server/inventario.js', c: 'HUECOS',
        nombre: 'Huecos de la mochila', min: 1, max: 200, paso: 1, defecto: 20, unidad: '',
        explica: 'Cuántos huecos tiene la mochila del piloto.',
    },
    // ------------------------------------------------------------ el chatarrero de los pueblos
    {
        id: 'chatarrero_paga_botin', grupo: 'Chatarrero de los pueblos', lado: 'servidor', env: 'NAVES_CHATARRERO_BOTIN',
        nombre: 'Lo que paga por el botín', min: 0, max: 3, paso: 0.05, defecto: 1.15, unidad: '×',
        explica: 'Lo que paga el chatarrero de la tienda de un pueblo del desierto por el botín de la mochila (chatarra, cables, módulos, núcleos, reliquias), sobre su valor de mercado (tabla Objetos). Más de 1: le sale a cuenta venderlo aquí.',
    },
    {
        id: 'chatarrero_paga_resto', grupo: 'Chatarrero de los pueblos', lado: 'servidor', env: 'NAVES_CHATARRERO_RESTO',
        nombre: 'Lo que paga por lo demás', min: 0, max: 2, paso: 0.05, defecto: 0.5, unidad: '×',
        explica: 'Lo que paga el chatarrero por todo lo que no es botín (armas, consumibles, planos), sobre su valor. Por debajo de 1, para que comprar y revender no dé dinero.',
    },
];
