/**
 * Ajustes de los contratos de transporte, la economia viva de los puestos, los encargos entre
 * pilotos, las escoltas, las misiones de escuadron, el salvamento y las reparaciones a pie.
 * Formato: ver server/ajustes.js.
 */
module.exports = [
    // ------------------------------------------------------------ contratos
    {
        id: 'contratos_por_puesto', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'OFERTAS_POR_PUESTO',
        nombre: 'Ofertas en cada tablón', min: 1, max: 30, paso: 1, defecto: 6, unidad: '',
        explica: 'Cuántos contratos ofrece a la vez el tablón de cada puesto.',
    },
    {
        id: 'contratos_kg_menor', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'KG_MENOR',
        nombre: 'Peso de un encargo menor', min: 50, max: 10000, paso: 50, defecto: 600, unidad: 'kg',
        explica: 'Los encargos menores pesan como mucho esto (la Laborer sin mejorar carga 1500 kg).',
    },
    {
        id: 'contratos_max_activos', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'MAX_ACTIVOS',
        nombre: 'Contratos a la vez por piloto', min: 1, max: 20, paso: 1, defecto: 3, unidad: '',
        explica: 'Cuántos contratos puede tener aceptados un piloto al mismo tiempo.',
    },
    {
        id: 'convoy_min_pilotos', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'CONVOY_MIN_PILOTOS',
        nombre: 'Pilotos para un convoy', min: 1, max: 5, paso: 1, defecto: 2, unidad: '',
        explica: 'Un contrato de convoy (mucha carga, mejor pagado) solo lo acepta un escuadrón con al menos tantos pilotos en el puesto.',
    },
    {
        id: 'convoy_pago', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'CONVOY_PAGO',
        nombre: 'Plus de pago de un convoy', min: 1, max: 5, paso: 0.05, defecto: 1.7, unidad: '×',
        explica: 'Un convoy paga esto veces lo que pagaría la misma carga en contratos normales…',
    },
    {
        id: 'convoy_plus', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'CONVOY_PLUS',
        nombre: 'Prima fija de un convoy', min: 0, max: 20000, paso: 50, defecto: 600, unidad: 'cr',
        explica: '…más esta prima.',
    },
    {
        id: 'convoy_prob', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/contratos.js', c: 'CONVOY_PROB',
        nombre: 'Probabilidad de convoy', min: 0, max: 1, paso: 0.05, defecto: 0.4, unidad: '',
        explica: 'Cada vez que se repone un tablón sin convoy, probabilidad de que salga uno.',
    },
    {
        id: 'stock_consumo_h', grupo: 'Economía viva de los puestos', lado: 'servidor', archivo: 'server/contratos.js', c: 'CONSUMO_H',
        nombre: 'Consumo de existencias', min: 0, max: 100, paso: 0.5, defecto: 9, unidad: '/h',
        explica: 'Cada puesto tiene existencias (0-100) de lo que necesita. Esto es lo que gasta por hora.',
    },
    {
        id: 'stock_npc_h', grupo: 'Economía viva de los puestos', lado: 'servidor', archivo: 'server/contratos.js', c: 'SUMINISTRO_NPC_H',
        nombre: 'Lo que reponen los cargueros NPC', min: 0, max: 100, paso: 0.5, defecto: 4, unidad: '/h',
        explica: 'Existencias que reponen solos los cargueros NPC por hora, para que el mundo no se muera sin jugadores.',
    },
    {
        id: 'stock_por_caja', grupo: 'Economía viva de los puestos', lado: 'servidor', archivo: 'server/contratos.js', c: 'POR_CAJA',
        nombre: 'Existencias por caja entregada', min: 0, max: 50, paso: 0.5, defecto: 3, unidad: '',
        explica: 'Lo que sube la existencia de un puesto por cada caja que le entregan los pilotos.',
    },
    {
        id: 'stock_urgente', grupo: 'Economía viva de los puestos', lado: 'servidor', archivo: 'server/contratos.js', c: 'URGENTE',
        nombre: 'Umbral de demanda urgente', min: 0, max: 100, paso: 1, defecto: 20, unidad: '',
        explica: 'Con existencias por debajo de esto, los contratos hacia ese puesto salen como DEMANDA URGENTE y pagan de 2 a 4 veces.',
    },
    {
        id: 'contrato_alcance_terminal', grupo: 'Contratos de transporte', lado: 'servidor', archivo: 'server/juego/contratos.js', c: 'ALCANCE_TERMINAL',
        nombre: 'Distancia a la terminal', min: 1, max: 100, paso: 0.5, defecto: 8, unidad: 'm',
        explica: 'Lo más lejos de la terminal del puesto desde lo que se puede aceptar un contrato.',
    },
    // ------------------------------------------------------------ encargos entre pilotos
    {
        id: 'encargo_pago_min', grupo: 'Encargos entre pilotos', lado: 'servidor', archivo: 'server/contratos.js', c: 'ENCARGO_PAGO_MIN',
        nombre: 'Pago mínimo de un encargo', min: 0, max: 100000, paso: 10, defecto: 100, unidad: 'cr',
        explica: 'Lo menos que puede ofrecer un piloto por que otro le lleve su carga.',
    },
    {
        id: 'encargo_cajas_max', grupo: 'Encargos entre pilotos', lado: 'servidor', archivo: 'server/contratos.js', c: 'ENCARGO_CAJAS_MAX',
        nombre: 'Cajas por encargo', min: 1, max: 100, paso: 1, defecto: 12, unidad: '',
        explica: 'Cuántas cajas puede llevar un encargo como mucho.',
    },
    {
        id: 'encargos_max', grupo: 'Encargos entre pilotos', lado: 'servidor', archivo: 'server/contratos.js', c: 'ENCARGOS_MAX',
        nombre: 'Encargos publicados por piloto', min: 1, max: 50, paso: 1, defecto: 3, unidad: '',
        explica: 'Cuántos encargos sin aceptar puede tener publicados cada piloto.',
    },
    {
        id: 'encargo_vida_h', grupo: 'Encargos entre pilotos', lado: 'servidor', archivo: 'server/contratos.js', c: 'ENCARGO_VIDA_MS', mult: 3600000,
        nombre: 'Duración de un encargo publicado', min: 0.25, max: 72, paso: 0.25, defecto: 2, unidad: 'h',
        explica: 'Horas que un encargo sigue publicado sin que nadie lo acepte.',
    },
    // ------------------------------------------------------------ escoltas
    {
        id: 'escolta_pago_min', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'PAGO_MIN',
        nombre: 'Pago mínimo de una escolta', min: 0, max: 100000, paso: 10, defecto: 200, unidad: 'cr',
        explica: 'Lo menos que puede ofrecer un piloto por una escolta.',
    },
    {
        id: 'escolta_vida_min', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'VIDA_PUBLICADA_MS', mult: 60000,
        nombre: 'Duración de una petición de escolta', min: 1, max: 600, paso: 1, defecto: 60, unidad: 'min',
        explica: 'Minutos que sigue publicada una petición de escolta sin aceptar.',
    },
    {
        id: 'escolta_plazo_min', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'PLAZO_S', mult: 60,
        nombre: 'Plazo de una escolta', min: 1, max: 600, paso: 1, defecto: 90, unidad: 'min',
        explica: 'Minutos que hay para completar una escolta aceptada.',
    },
    {
        id: 'escolta_acepta_m', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'ACEPTA_M',
        nombre: 'Distancia para aceptar', min: 100, max: 100000, paso: 100, defecto: 5000, unidad: 'm',
        explica: 'Para aceptar una escolta hay que estar a menos de esto del cliente.',
    },
    {
        id: 'escolta_cerca_m', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'CERCA_M',
        nombre: 'Distancia de escolta', min: 100, max: 100000, paso: 100, defecto: 4000, unidad: 'm',
        explica: 'La escolta cuenta si el escolta va a menos de esto del escoltado.',
    },
    {
        id: 'escolta_llegada_m', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'LLEGADA_M',
        nombre: 'Distancia de llegada', min: 10, max: 10000, paso: 10, defecto: 600, unidad: 'm',
        explica: 'A esta distancia del destino se da la escolta por terminada.',
    },
    {
        id: 'escolta_cancela', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/escoltas.js', c: 'CANCELA_FRACCION',
        nombre: 'Lo que se paga si se cancela', min: 0, max: 1, paso: 0.05, defecto: 0.3, unidad: '×',
        explica: 'Si el cliente cancela una escolta ya empezada, el escolta cobra esta fracción del pago.',
    },
    {
        id: 'mision_grupo_puesto_m', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/misiones_grupo.js', c: 'EN_PUESTO_M',
        nombre: 'Misión de escuadrón: nave en el puesto', min: 10, max: 10000, paso: 10, defecto: 500, unidad: 'm',
        explica: 'Para una misión de escuadrón, la nave de cada miembro tiene que estar a menos de esto de la terminal…',
    },
    {
        id: 'mision_grupo_pie_m', grupo: 'Escoltas', lado: 'servidor', archivo: 'server/misiones_grupo.js', c: 'A_PIE_M',
        nombre: 'Misión de escuadrón: piloto a pie', min: 1, max: 1000, paso: 1, defecto: 60, unidad: 'm',
        explica: '…o el piloto a pie a menos de esto.',
    },
    // ------------------------------------------------------------ salvamento
    {
        id: 'salv_recompensa_naufrago', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'RECOMPENSA_NAUFRAGO',
        env: 'NAVES_RECOMPENSA_NAUFRAGO',
        nombre: 'Recompensa por náufrago', min: 0, max: 20000, paso: 10, defecto: 350, unidad: 'cr',
        explica: 'Créditos por cada náufrago rescatado y llevado a tierra.',
    },
    {
        id: 'salv_rep_naufrago', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'REPUTACION_NAUFRAGO',
        nombre: 'Reputación por náufrago', min: 0, max: 20, paso: 0.1, defecto: 1.5, unidad: '',
        explica: 'Reputación que da cada náufrago rescatado.',
    },
    {
        id: 'salv_max_a_bordo', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'MAX_A_BORDO',
        nombre: 'Náufragos a bordo', min: 1, max: 50, paso: 1, defecto: 6, unidad: '',
        explica: 'Cuántos náufragos caben a la vez en la nave.',
    },
    {
        tambien: [{ archivo: 'client/scripts/Salvamento.gd', c: 'ALCANCE_PIE', mult: 0.7777778 }],
        id: 'salv_alcance_pie', grupo: 'Salvamento', lado: 'ambos', archivo: 'server/salvamento.js', c: 'ALCANCE_PIE',
        nombre: 'Alcance a pie o nadando', min: 0.5, max: 30, paso: 0.5, defecto: 4.5, unidad: 'm',
        explica: 'A qué distancia hay que llegar a pie (o nadando) para coger a un náufrago o un resto.',
    },
    {
        tambien: [{ archivo: 'client/scripts/Salvamento.gd', c: 'ALCANCE_SPEEDER', mult: 0.8125 }],
        id: 'salv_alcance_speeder', grupo: 'Salvamento', lado: 'ambos', archivo: 'server/salvamento.js', c: 'ALCANCE_SPEEDER',
        nombre: 'Alcance desde el speeder', min: 0.5, max: 50, paso: 0.5, defecto: 8, unidad: 'm',
        explica: 'Lo mismo desde el speeder, en tierra.',
    },
    {
        tambien: [{ archivo: 'client/scripts/Salvamento.gd', c: 'ALCANCE_NAVE', mult: 0.8333333 }],
        id: 'salv_alcance_nave', grupo: 'Salvamento', lado: 'ambos', archivo: 'server/salvamento.js', c: 'ALCANCE_NAVE',
        nombre: 'Alcance desde la nave amarizada', min: 1, max: 200, paso: 1, defecto: 30, unidad: 'm',
        explica: 'Con la nave amarizada, a qué distancia se puede subir a un náufrago a bordo.',
    },
    {
        id: 'salv_recompensa_coop', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'RECOMPENSA_COOP',
        nombre: 'Recompensa del rescate a dos', min: 0, max: 50000, paso: 50, defecto: 1500, unidad: 'cr',
        explica: 'Por cada sección de un pecio rescatado entre dos pilotos (a repartir).',
    },
    {
        id: 'salv_rep_coop', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'REPUTACION_COOP',
        nombre: 'Reputación del rescate a dos', min: 0, max: 20, paso: 0.1, defecto: 1, unidad: '',
        explica: 'Reputación que se lleva cada uno de los dos.',
    },
    {
        id: 'salv_ventana_coop_ms', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'VENTANA_COOP_MS', env: 'NAVES_VENTANA_COOP_MS',
        nombre: 'Margen para tirar a la vez', min: 500, max: 60000, paso: 500, defecto: 6000, unidad: 'ms',
        explica: 'En el rescate a dos, los dos pilotos tienen que amarrar o tirar con esta diferencia de tiempo como mucho.',
    },
    {
        id: 'salv_por_planeta', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'MAX_POR_PLANETA',
        nombre: 'Incidentes en el mar por planeta', min: 0, max: 10, paso: 1, defecto: 1, unidad: '',
        explica: 'Cuántos incidentes de salvamento en el mar (náufragos, pecios, alijos) puede haber a la vez en cada planeta.',
    },
    {
        id: 'salv_tierra_por_planeta', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'MAX_TIERRA_POR_PLANETA',
        nombre: 'Incidentes en tierra por planeta', min: 0, max: 20, paso: 1, defecto: 4, unidad: '',
        explica: 'Cuántos incidentes en tierra (restos, zulos, cargueros partidos) puede haber a la vez en cada planeta, '
            + 'repartidos entre la ciudad, los pueblos y las ruinas. Los que provoca el director van aparte.',
    },
    {
        id: 'salv_probabilidad', grupo: 'Salvamento', lado: 'servidor', archivo: 'server/salvamento.js', c: 'PROBABILIDAD', env: 'NAVES_SALVAMENTO_PROBABILIDAD',
        nombre: 'Probabilidad de incidente', min: 0, max: 1, paso: 0.05, defecto: 0.35, unidad: '',
        explica: 'En cada sorteo (cada 30 s), probabilidad de que nazca un incidente donde falte.',
    },
    // ------------------------------------------------------------ reparaciones de a bordo
    {
        id: 'repara_s_por_min', grupo: 'Reparar la nave a pie', lado: 'servidor', archivo: 'server/sistemas_nave/index.js', c: 'REPARA_S_POR_MIN', env: 'NAVES_REPARA_S_POR_MIN',
        nombre: 'Segundos de juego por minuto de ficha', min: 0.5, max: 60, paso: 0.5, defecto: 6, unidad: 's',
        explica: 'Cada reparación tiene un tiempo en minutos en la ficha de la pieza; en el juego dura esto segundos por cada minuto. Más bajo = reparar es más rápido.',
    },
    {
        id: 'repara_alcance', grupo: 'Reparar la nave a pie', lado: 'servidor', archivo: 'server/sistemas_nave/index.js', c: 'ALCANCE_REPARA',
        nombre: 'Distancia para reparar', min: 2, max: 200, paso: 1, defecto: 45, unidad: 'm',
        explica: 'Lo lejos de la nave que se puede estar a pie para repararla.',
    },
    {
        id: 'arranque_emergencia_s', grupo: 'Reparar la nave a pie', lado: 'servidor', archivo: 'server/sistemas_nave/index.js', c: 'ARRANQUE_EMERGENCIA_MS', mult: 1000,
        nombre: 'Arranque de emergencia', min: 5, max: 600, paso: 5, defecto: 30, unidad: 's',
        explica: 'Si se piden motores y no arrancan (por averías), a los tantos segundos salta un arranque de emergencia para no dejar a nadie varado.',
    },
    {
        id: 'impacto_radio', grupo: 'Reparar la nave a pie', lado: 'servidor', archivo: 'server/sistemas_nave/index.js', c: 'RADIO_IMPACTO',
        nombre: 'Radio de daño de un impacto', min: 0.5, max: 20, paso: 0.5, defecto: 3, unidad: 'm',
        explica: 'Un impacto en el casco puede dañar las piezas que haya a esta distancia del punto de entrada.',
    },
];
