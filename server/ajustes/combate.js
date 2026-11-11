/**
 * Ajustes del combate: ley y castigos, muerte y reaparicion, batallas de flotas, defensas
 * antiaereas de las bases, y los enemigos a pie de las estaciones abandonadas y de las bases
 * del desierto. Formato: ver server/ajustes.js.
 */
module.exports = [
    // ------------------------------------------------------------ ley
    {
        id: 'ley_seguridad_alta', grupo: 'Ley y recompensas', lado: 'servidor', archivo: 'server/server.js', c: 'SEGURIDAD_ALTA',
        tambien: [{ archivo: 'server/contenedores.js', c: 'SEGURIDAD_ALTA' }],
        nombre: 'Seguridad a partir de la que hay ley', min: 0, max: 1.01, paso: 0.05, defecto: 0.8, unidad: '',
        explica: 'En sistemas con seguridad igual o mayor que esto, atacar a otro (o forzar un contenedor ajeno) te marca como '
            + 'criminal y la guardia va a por ti. Los sistemas cerca del centro del mapa son 1,0 y la seguridad baja con la distancia. Subirlo a 1,01 = no hay ley en ninguna parte.',
    },
    {
        id: 'ley_criminal_min', grupo: 'Ley y recompensas', lado: 'servidor', archivo: 'server/server.js', c: 'DURACION_CRIMINAL_MS', mult: 60000,
        tambien: [{ archivo: 'server/contenedores.js', c: 'CRIMINAL_MS' }],
        nombre: 'Cuánto dura la marca de criminal', min: 0.5, max: 60, paso: 0.5, defecto: 5, unidad: 'min',
        explica: 'Minutos que un piloto sigue marcado como criminal después de agredir en zona con ley.',
    },
    {
        id: 'restos_npc_min', grupo: 'Ley y recompensas', lado: 'servidor', archivo: 'server/server.js', c: 'DURACION_RESTOS_NPC_MS', mult: 60000,
        nombre: 'Cuánto flotan los restos de un NPC', min: 1, max: 120, paso: 1, defecto: 12, unidad: 'min',
        explica: 'Minutos que los restos de un NPC abatido (con algo de carga que rascar) siguen en el espacio antes de dispersarse.',
    },
    {
        id: 'carga_noticiable', grupo: 'Ley y recompensas', lado: 'servidor', archivo: 'server/server.js', c: 'CARGA_NOTICIABLE',
        nombre: 'Carga perdida que es noticia', min: 0, max: 50000, paso: 100, defecto: 2000, unidad: 'cr',
        explica: 'Si a un piloto lo derriban con carga que vale más que esto, la radio lo cuenta.',
    },
    // ------------------------------------------------------------ muerte
    {
        id: 'reaparicion_s', grupo: 'Muerte y reaparición', lado: 'servidor', archivo: 'server/server.js', c: 'RESPAWN_SECONDS',
        nombre: 'Tiempo muerto antes de reaparecer', min: 1, max: 120, paso: 1, defecto: 8, unidad: 's',
        explica: 'Segundos que pasa el piloto derribado antes de reaparecer en la estación.',
    },
    {
        id: 'reaparicion_casco', grupo: 'Muerte y reaparición', lado: 'servidor', archivo: 'server/server.js', c: 'RESPAWN_HULL_FRACTION',
        nombre: 'Casco al reaparecer', min: 0.05, max: 1, paso: 0.05, defecto: 0.35, unidad: '×',
        explica: 'La nave reaparece tocada: con esta fracción del casco. 1 = nueva (morir sale gratis); más bajo = reparar cuesta más.',
    },
    {
        id: 'reaparicion_blindaje', grupo: 'Muerte y reaparición', lado: 'servidor', archivo: 'server/server.js', c: 'RESPAWN_ARMOR_FRACTION',
        nombre: 'Blindaje al reaparecer', min: 0, max: 1, paso: 0.05, defecto: 0.25, unidad: '×',
        explica: 'Lo mismo con el blindaje.',
    },
    {
        id: 'reaparicion_sistemas', grupo: 'Muerte y reaparición', lado: 'servidor',
        nombre: 'Sistemas al reaparecer', min: 0.1, max: 1, paso: 0.05, defecto: 0.6, unidad: '',
        explica: 'Cada pieza de la nave reaparece a esta salud (0,6 = 60 %: funciona entera, pero sin margen). 1 = vuelve nueva y morir sale más barato que reparar. Los novatos protegidos vuelven nuevos.',
    },
    {
        id: 'reaparicion_dispersion', grupo: 'Muerte y reaparición', lado: 'servidor', archivo: 'server/server.js', c: 'RESPAWN_SPREAD',
        nombre: 'Dispersión al reaparecer', min: 0, max: 500, paso: 5, defecto: 45, unidad: 'm',
        explica: 'Radio alrededor de la estación en el que se reaparece, para no salir todos en el mismo punto.',
    },
    // ------------------------------------------------------------ batallas
    {
        id: 'batalla_escudo', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'ESCUDO',
        nombre: 'Escudo de cada nave de línea', min: 0, max: 2000, paso: 10, defecto: 120, unidad: '',
        explica: 'Lo que aguanta el escudo de cada nave de una batalla entre facciones. Junto con blindaje y casco decide cuánto dura la batalla.',
    },
    {
        id: 'batalla_blindaje', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'BLINDAJE',
        nombre: 'Blindaje de cada nave de línea', min: 0, max: 2000, paso: 10, defecto: 180, unidad: '',
        explica: 'Blindaje de cada nave de una batalla.',
    },
    {
        id: 'batalla_casco', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'CASCO',
        nombre: 'Casco de cada nave de línea', min: 10, max: 4000, paso: 10, defecto: 400, unidad: '',
        explica: 'Casco de cada nave de una batalla.',
    },
    {
        id: 'batalla_dano', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'DAÑO',
        nombre: 'Daño por disparo', min: 0, max: 100, paso: 0.5, defecto: 8, unidad: '',
        explica: 'Lo que quita cada disparo de una nave de batalla. Con los valores de fábrica un combate de seis naves dura unos cinco minutos.',
    },
    {
        id: 'batalla_alcance', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'ALCANCE_ARMA',
        nombre: 'Alcance de las armas', min: 50, max: 3000, paso: 10, defecto: 550, unidad: 'm',
        explica: 'Distancia desde la que pueden dispararse las naves de batalla.',
    },
    {
        id: 'batalla_radar', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'ALCANCE_RADAR',
        nombre: 'Alcance del radar', min: 100, max: 5000, paso: 10, defecto: 900, unidad: 'm',
        explica: 'Distancia a la que una nave de batalla ve al enemigo y va a por él.',
    },
    {
        id: 'batalla_distancia', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'DISTANCIA_OPTIMA',
        nombre: 'Distancia de combate preferida', min: 20, max: 3000, paso: 10, defecto: 350, unidad: 'm',
        explica: 'A qué distancia del enemigo intenta mantenerse cada nave de batalla.',
    },
    {
        id: 'batalla_velocidad', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'VELOCIDAD',
        nombre: 'Velocidad de maniobra', min: 1, max: 200, paso: 1, defecto: 16, unidad: 'm/s',
        explica: 'Lo rápido que se mueven las naves de batalla mientras combaten.',
    },
    {
        id: 'batalla_correa', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'CORREA',
        nombre: 'Cuánto se alejan del frente', min: 100, max: 10000, paso: 50, defecto: 1200, unidad: 'm',
        explica: 'Las naves de batalla no persiguen a nadie más allá de esta distancia del centro del combate.',
    },
    {
        id: 'batalla_restos', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'CARGA_RESTOS',
        nombre: 'Carga de los restos', min: 0, max: 100, paso: 1, defecto: 8, unidad: 'u',
        explica: 'Unidades que se pueden rascar de cada nave reventada en una batalla.',
    },
    {
        id: 'batalla_restos_min', grupo: 'Batallas de flotas (eventos)', lado: 'servidor', archivo: 'server/batalla.js', c: 'DURACION_RESTOS_MS', mult: 60000,
        nombre: 'Cuánto flotan los restos', min: 1, max: 120, paso: 1, defecto: 12, unidad: 'min',
        explica: 'Minutos que los restos de una batalla siguen en el espacio.',
    },
    // ------------------------------------------------------------ antiaereos
    {
        id: 'antiaereo_aviso', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'RADIO_AVISO',
        nombre: 'Distancia del aviso', min: 500, max: 20000, paso: 100, defecto: 4500, unidad: 'm',
        explica: 'A esta distancia de una base armada, la base avisa por radio a la nave que se acerca.',
    },
    {
        tambien: [{ archivo: 'client/scripts/AtmosphereRadar.gd', c: 'ZONA_FUEGO' }, { archivo: 'client/scripts/MapaMovil.gd', c: 'ZONA_FUEGO' }],
        id: 'antiaereo_fuego', grupo: 'Antiaéreos de las bases', lado: 'ambos', archivo: 'server/antiaereo.js', c: 'RADIO_FUEGO',
        nombre: 'Distancia de fuego', min: 200, max: 15000, paso: 100, defecto: 3200, unidad: 'm',
        explica: 'Más cerca que esto, la base dispara misiles tierra-aire.',
    },
    {
        id: 'antiaereo_techo', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'TECHO',
        nombre: 'Techo de los antiaéreos', min: 100, max: 10000, paso: 100, defecto: 2600, unidad: 'm',
        explica: 'Por encima de esta altura sobre la base, los antiaéreos no disparan.',
    },
    {
        id: 'antiaereo_suelo', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'SUELO',
        nombre: 'Fondo de la zona antiaérea', min: 100, max: 5000, paso: 100, defecto: 800, unidad: 'm',
        explica: 'Más de esto por debajo de la base (otra cara del planeta, otro planeta) ya no es su zona.',
    },
    {
        id: 'antiaereo_posada', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'RADIO_POSADA',
        nombre: 'Disparan a naves posadas hasta', min: 0, max: 10000, paso: 100, defecto: 1500, unidad: 'm',
        explica: 'Una nave posada en el suelo más cerca que esto también recibe misiles.',
    },
    {
        id: 'antiaereo_recarga', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'RECARGA_VLS_S',
        nombre: 'Recarga de cada lanzador', min: 1, max: 120, paso: 1, defecto: 7, unidad: 's',
        explica: 'Segundos entre misil y misil de un mismo lanzador.',
    },
    {
        id: 'antiaereo_en_aire', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'MAX_EN_AIRE',
        nombre: 'Misiles a la vez', min: 1, max: 10, paso: 1, defecto: 2, unidad: '',
        explica: 'Cuántos misiles puede tener una base en el aire al mismo tiempo contra una nave.',
    },
    {
        id: 'antiaereo_aviso_cada', grupo: 'Antiaéreos de las bases', lado: 'servidor', archivo: 'server/antiaereo.js', c: 'AVISO_CADA_S',
        nombre: 'Repetir el aviso cada', min: 5, max: 600, paso: 5, defecto: 45, unidad: 's',
        explica: 'Cada cuánto repite la base su aviso por radio.',
    },
    // ------------------------------------------------------------ a pie
    {
        id: 'pie_salud', grupo: 'Combate a pie', lado: 'servidor', archivo: 'server/juego/estaciones.js', c: 'SALUD_PIE',
        nombre: 'Salud del piloto a pie', min: 10, max: 1000, paso: 5, defecto: 100, unidad: '',
        explica: 'Salud con la que entra el piloto a una estación o base a pie.',
    },
    {
        id: 'pie_botiquin', grupo: 'Combate a pie', lado: 'servidor', archivo: 'server/juego/estaciones.js', c: 'CURA_BOTIQUIN',
        nombre: 'Lo que cura un botiquín', min: 1, max: 200, paso: 1, defecto: 40, unidad: '',
        explica: 'Salud que devuelve un botiquín.',
    },
    {
        id: 'pie_botiquin_s', grupo: 'Combate a pie', lado: 'servidor', archivo: 'server/juego/estaciones.js', c: 'CURA_SEGUNDOS',
        nombre: 'Tiempo de usar el botiquín', min: 0, max: 30, paso: 0.5, defecto: 3, unidad: 's',
        explica: 'Segundos que se tarda en aplicarse un botiquín.',
    },
    {
        id: 'pie_mult_cabeza', grupo: 'Combate a pie', lado: 'servidor', archivo: 'server/armas_mano.js', c: 'MULT_CABEZA',
        nombre: 'Multiplicador a la cabeza', min: 1, max: 10, paso: 0.25, defecto: 2, unidad: '×',
        explica: 'Un disparo a la cabeza hace esto veces el daño normal.',
    },
    // ------------------------------------------------------------ enemigos de las estaciones
    {
        id: 'est_enemigo_salud', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'SALUD',
        nombre: 'Salud base de un enemigo', min: 5, max: 500, paso: 5, defecto: 60, unidad: '',
        explica: 'Salud de un enemigo de nivel 1 (los de nivel 2 y 3 tienen más, en proporción).',
    },
    {
        id: 'est_enemigo_freno', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'FRENO_CADENCIA',
        nombre: 'Lentitud al disparar', min: 0.5, max: 5, paso: 0.1, defecto: 1.4, unidad: '×',
        explica: 'Los enemigos disparan esto veces más despacio que la cadencia de su arma. Más alto = salas menos letales.',
    },
    {
        id: 'est_enemigo_min_tiro_ms', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'MIN_ENTRE_DISPAROS_MS',
        nombre: 'Tiempo mínimo entre disparos', min: 0, max: 5000, paso: 50, defecto: 380, unidad: 'ms',
        explica: 'Aunque lleven un arma automática, nunca disparan más a menudo que esto.',
    },
    {
        id: 'est_enemigo_reaccion_ms', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'REACCION_MS',
        nombre: 'Tiempo de reacción', min: 0, max: 5000, paso: 50, defecto: 600, unidad: 'ms',
        explica: 'Lo que tardan en apretar el gatillo desde que te ven. Más bajo = doblar una esquina es más peligroso.',
    },
    {
        id: 'est_enemigo_vista', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'VISTA',
        nombre: 'Distancia a la que ven', min: 2, max: 100, paso: 1, defecto: 22, unidad: 'm',
        explica: 'Hasta dónde ven al piloto (de frente).',
    },
    {
        id: 'est_enemigo_oido', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'OIDO',
        nombre: 'Oyen pasos a', min: 0, max: 50, paso: 0.5, defecto: 5, unidad: 'm',
        explica: 'A esta distancia notan al piloto aunque esté a su espalda.',
    },
    {
        id: 'est_enemigo_oido_disparo', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'OIDO_DISPARO',
        nombre: 'Oyen disparos a', min: 0, max: 200, paso: 1, defecto: 16, unidad: 'm',
        explica: 'Hasta dónde oyen un disparo y vienen a mirar.',
    },
    {
        id: 'est_enemigo_vel_patrulla', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'VEL_PATRULLA',
        nombre: 'Velocidad patrullando', min: 0.2, max: 10, paso: 0.1, defecto: 1.6, unidad: 'm/s',
        explica: 'Lo rápido que caminan mientras patrullan.',
    },
    {
        id: 'est_enemigo_vel_combate', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'VEL_COMBATE',
        nombre: 'Velocidad en combate', min: 0.2, max: 10, paso: 0.1, defecto: 3, unidad: 'm/s',
        explica: 'Lo rápido que se mueven luchando.',
    },
    {
        id: 'est_enemigo_cubrirse', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'CUBRIRSE_BAJO',
        nombre: 'Se cubren con la salud por debajo de', min: 0, max: 1, paso: 0.05, defecto: 0.35, unidad: '×',
        explica: 'Fracción de salud a partir de la que un enemigo malherido se aparta de la línea de tiro.',
    },
    {
        id: 'est_enemigo_olvida', grupo: 'Enemigos de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_ia.js', c: 'OLVIDA_S',
        nombre: 'Te olvidan tras', min: 1, max: 120, paso: 1, defecto: 7, unidad: 's',
        explica: 'Segundos sin verte hasta que dejan de buscarte.',
    },
    // ------------------------------------------------------------ como pelean los NPC (combate_ia.js)
    {
        id: 'npc_afina_ms', grupo: 'Cómo pelean los enemigos y guardias', lado: 'servidor', archivo: 'server/combate_ia.js', c: 'AFINA_MS',
        nombre: 'Tiempo en afinar la puntería', min: 0, max: 10000, paso: 100, defecto: 2600, unidad: 'ms',
        explica: 'Desde que te descubren hasta que apuntan con toda su puntería. El primer tiro siempre es de aviso. Más alto = da más tiempo a cubrirse.',
    },
    {
        id: 'npc_afina_min', grupo: 'Cómo pelean los enemigos y guardias', lado: 'servidor', archivo: 'server/combate_ia.js', c: 'AFINA_MIN',
        nombre: 'Puntería al empezar', min: 0, max: 1, paso: 0.05, defecto: 0.35, unidad: '×',
        explica: 'Fracción de su puntería con la que disparan nada más verte (sube hasta la entera con el tiempo).',
    },
    {
        id: 'npc_supresion_m', grupo: 'Cómo pelean los enemigos y guardias', lado: 'servidor', archivo: 'server/combate_ia.js', c: 'SUPRESION_M',
        nombre: 'Distancia de un tiro que asusta', min: 0, max: 10, paso: 0.1, defecto: 2.2, unidad: 'm',
        explica: 'Un tiro que les pasa a menos de esto los pone bajo fuego: se agachan, se cubren y apuntan peor. 0 = la supresión no existe.',
    },
    {
        id: 'npc_supresion_cubre', grupo: 'Cómo pelean los enemigos y guardias', lado: 'servidor', archivo: 'server/combate_ia.js', c: 'SUPRESION_CUBRE',
        nombre: 'Supresión a la que se cubren', min: 0, max: 1, paso: 0.05, defecto: 0.65, unidad: '',
        explica: 'Con el fuego por encima de esto (0-1) dejan lo que hacen y se cubren. Más bajo = más miedosos.',
    },
    {
        id: 'pie_mult_piernas', grupo: 'Combate a pie', lado: 'servidor', archivo: 'server/armas_mano.js', c: 'MULT_PIERNAS',
        nombre: 'Multiplicador a las piernas', min: 0.1, max: 2, paso: 0.05, defecto: 0.75, unidad: '×',
        explica: 'Un disparo en las piernas hace esto veces el daño normal.',
    },
    {
        id: 'pie_rebobina_max_ms', grupo: 'Combate a pie', lado: 'servidor', archivo: 'server/armas_mano.js', c: 'REBOBINA_MAX_MS',
        nombre: 'Compensación de latencia máxima', min: 0, max: 1000, paso: 10, defecto: 300, unidad: 'ms',
        explica: 'Hasta cuánto atrás se mira dónde estaba un enemigo al recibir un disparo (lo que el jugador ve va retrasado). 0 = sin compensación: a los que corren casi no se les da.',
    },
    // ------------------------------------------------------------ peligros de las estaciones
    {
        id: 'est_arco_periodo_ms', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'ARCO_PERIODO_MS',
        nombre: 'Ciclo de los arcos eléctricos', min: 500, max: 20000, paso: 100, defecto: 3200, unidad: 'ms',
        explica: 'Los arcos eléctricos se encienden y se apagan: esto es lo que dura un ciclo completo.',
    },
    {
        id: 'est_arco_activo_ms', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'ARCO_ACTIVO_MS',
        nombre: 'Tiempo encendido del arco', min: 100, max: 20000, paso: 100, defecto: 1300, unidad: 'ms',
        explica: 'De cada ciclo, lo que el arco está encendido (y quema).',
    },
    {
        id: 'est_arco_cada_ms', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'ARCO_CADA_MS',
        nombre: 'Chispazo cada', min: 100, max: 5000, paso: 50, defecto: 700, unidad: 'ms',
        explica: 'Dentro de un arco encendido, cada cuánto te da un chispazo.',
    },
    {
        id: 'est_vacio_dps', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'DPS_VACIO',
        nombre: 'Daño del vacío', min: 0, max: 100, paso: 0.5, defecto: 7, unidad: '/s',
        explica: 'Salud por segundo que se pierde en una sala sin aire (hasta que se sella).',
    },
    {
        id: 'est_sello_s', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'SELLO_MS', mult: 1000,
        nombre: 'Duración del sellado', min: 5, max: 600, paso: 5, defecto: 60, unidad: 's',
        explica: 'Lo que dura sellada una sala con brecha después de sellarla.',
    },
    {
        id: 'est_mina_espera_ms', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'MINA_ESPERA_MS',
        nombre: 'Retardo de las minas', min: 0, max: 5000, paso: 50, defecto: 900, unidad: 'ms',
        explica: 'Desde que pisas una mina hasta que explota: el tiempo que tienes para apartarte.',
    },
    {
        id: 'est_mina_radio', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'MINA_RADIO_DANO',
        nombre: 'Radio de la explosión de mina', min: 0.5, max: 20, paso: 0.1, defecto: 4, unidad: 'm',
        explica: 'A quién alcanza la explosión de una mina.',
    },
    {
        id: 'est_torreta_vista', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'TORRETA_VISTA',
        nombre: 'Alcance de las torretas', min: 2, max: 100, paso: 1, defecto: 16, unidad: 'm',
        explica: 'Distancia a la que una torreta automática te ve y dispara.',
    },
    {
        id: 'est_torreta_cadencia_ms', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'TORRETA_CADENCIA_MS',
        nombre: 'Cadencia de las torretas', min: 100, max: 10000, paso: 50, defecto: 900, unidad: 'ms',
        explica: 'Tiempo entre disparos de una torreta.',
    },
    {
        id: 'est_torreta_reaccion_ms', grupo: 'Peligros de las estaciones abandonadas', lado: 'servidor', archivo: 'server/estacion_peligros.js', c: 'TORRETA_REACCION_MS',
        nombre: 'Reacción de las torretas', min: 0, max: 10000, paso: 50, defecto: 1000, unidad: 'ms',
        explica: 'Lo que tarda una torreta en disparar desde que te ve.',
    },
    // ------------------------------------------------------------ guardias de las bases
    {
        id: 'base_activa', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'ACTIVA',
        nombre: 'Distancia a la que despierta la base', min: 100, max: 10000, paso: 50, defecto: 1500, unidad: 'm',
        explica: 'Los guardias solo se mueven si hay un piloto a pie más cerca que esto.',
    },
    {
        id: 'base_salud', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'SALUD',
        nombre: 'Salud de un guardia', min: 5, max: 500, paso: 5, defecto: 70, unidad: '',
        explica: 'Salud de cada guardia de a pie.',
    },
    {
        id: 'base_salud_franco', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'SALUD_FRANCO',
        nombre: 'Salud de un francotirador', min: 5, max: 500, paso: 5, defecto: 55, unidad: '',
        explica: 'Salud de los francotiradores de las torres.',
    },
    {
        id: 'base_vista', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'VISTA',
        nombre: 'Distancia a la que ven los guardias', min: 10, max: 600, paso: 5, defecto: 120, unidad: 'm',
        explica: 'Hasta dónde ve un guardia (de frente).',
    },
    {
        id: 'base_vista_franco', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'VISTA_FRANCO',
        nombre: 'Distancia a la que ven los francotiradores', min: 10, max: 1500, paso: 10, defecto: 250, unidad: 'm',
        explica: 'Hasta dónde ve un francotirador.',
    },
    {
        id: 'base_vista_alarma', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'MULT_VISTA_ALARMA',
        nombre: 'Vista extra en alarma', min: 1, max: 4, paso: 0.05, defecto: 1.25, unidad: '×',
        explica: 'Con la base en alarma, los guardias ven esto veces más lejos (y en redondo).',
    },
    {
        id: 'base_oido_pasos', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'OIDO_PASOS',
        nombre: 'Oyen pasos a', min: 0, max: 100, paso: 1, defecto: 8, unidad: 'm',
        explica: 'A esta distancia notan al piloto aunque esté a su espalda.',
    },
    {
        id: 'base_oido_disparo', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'OIDO_DISPARO',
        nombre: 'Oyen disparos a', min: 0, max: 1000, paso: 5, defecto: 150, unidad: 'm',
        explica: 'Hasta dónde oyen un disparo normal.',
    },
    {
        id: 'base_oido_rifle', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'OIDO_RIFLE',
        nombre: 'Oyen el rifle de precisión a', min: 0, max: 2000, paso: 10, defecto: 320, unidad: 'm',
        explica: 'Hasta dónde oyen un disparo de rifle de precisión (no lleva silenciador).',
    },
    {
        id: 'base_punteria', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'PUNTERIA',
        nombre: 'Puntería de los guardias', min: 0, max: 1, paso: 0.01, defecto: 0.62, unidad: '',
        explica: 'Probabilidad de acertar de un guardia (0 = nunca, 1 = siempre).',
    },
    {
        id: 'base_punteria_franco', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'PUNTERIA_FRANCO',
        nombre: 'Puntería de los francotiradores', min: 0, max: 1, paso: 0.01, defecto: 0.55, unidad: '',
        explica: 'Probabilidad de acertar de un francotirador.',
    },
    {
        id: 'base_dano', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'DANO',
        nombre: 'Daño de los guardias', min: 0, max: 3, paso: 0.05, defecto: 0.55, unidad: '×',
        explica: 'Fracción del daño de su arma que hace cada tiro de un guardia.',
    },
    {
        id: 'base_freno_cadencia', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'FRENO_CADENCIA',
        nombre: 'Lentitud al disparar', min: 0.5, max: 5, paso: 0.1, defecto: 1.8, unidad: '×',
        explica: 'Disparan esto veces más despacio que la cadencia de su arma.',
    },
    {
        id: 'base_min_tiro_ms', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'MIN_ENTRE_DISPAROS_MS',
        nombre: 'Tiempo mínimo entre disparos', min: 0, max: 5000, paso: 50, defecto: 600, unidad: 'ms',
        explica: 'Nunca disparan más a menudo que esto.',
    },
    {
        id: 'base_reaccion_ms', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'REACCION_MS',
        nombre: 'Tiempo de reacción', min: 0, max: 5000, paso: 50, defecto: 700, unidad: 'ms',
        explica: 'Lo que tarda un guardia en disparar desde que te ve.',
    },
    {
        id: 'base_reaccion_franco_ms', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'REACCION_FRANCO_MS',
        nombre: 'Reacción del francotirador', min: 0, max: 10000, paso: 100, defecto: 2600, unidad: 'ms',
        explica: 'Lo que tarda el francotirador en disparar (antes se ve el destello de su mira).',
    },
    {
        id: 'base_mult_alcance', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'MULT_ALCANCE',
        nombre: 'Alcance extra al aire libre', min: 0.5, max: 5, paso: 0.05, defecto: 1.5, unidad: '×',
        explica: 'Fuera, las armas de los guardias llegan esto veces más lejos que en un pasillo (no el rifle de precisión).',
    },
    {
        id: 'base_vel_patrulla', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'VEL_PATRULLA',
        nombre: 'Velocidad patrullando', min: 0.2, max: 10, paso: 0.1, defecto: 1.5, unidad: 'm/s',
        explica: 'Lo rápido que caminan los guardias en su ronda.',
    },
    {
        id: 'base_vel_combate', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'VEL_COMBATE',
        nombre: 'Velocidad en combate', min: 0.2, max: 10, paso: 0.1, defecto: 3.2, unidad: 'm/s',
        explica: 'Lo rápido que se mueven luchando.',
    },
    {
        id: 'base_cubrirse', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'CUBRIRSE_BAJO',
        nombre: 'Se cubren con la salud por debajo de', min: 0, max: 1, paso: 0.05, defecto: 0.4, unidad: '×',
        explica: 'Fracción de salud a partir de la que un guardia malherido busca cobertura.',
    },
    {
        id: 'base_olvida', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'OLVIDA_S',
        nombre: 'Te olvidan tras', min: 1, max: 300, paso: 1, defecto: 14, unidad: 's',
        explica: 'Segundos sin verte hasta que un guardia deja de perseguirte.',
    },
    {
        id: 'base_busqueda', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'BUSQUEDA_S',
        nombre: 'Tiempo buscando', min: 1, max: 600, paso: 1, defecto: 25, unidad: 's',
        explica: 'Segundos que pasan buscando de dónde vino un tiro o un compañero caído.',
    },
    {
        id: 'base_alarma_s', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'ALARMA_MS', mult: 1000,
        nombre: 'Duración de la alarma', min: 5, max: 1800, paso: 5, defecto: 120, unidad: 's',
        explica: 'Segundos sin ver a nadie que tienen que pasar para que la base salga de la alarma.',
    },
    {
        id: 'base_correa', grupo: 'Guardias de las bases del desierto', lado: 'servidor', archivo: 'server/base_ia.js', c: 'CORREA',
        nombre: 'Cuánto se alejan de la base', min: 5, max: 1000, paso: 5, defecto: 60, unidad: 'm',
        explica: 'Un guardia de a pie no persigue a nadie más allá de esto desde el muro.',
    },
    // ------------------------------------------------------------ torretas de la Laborer (IA de a bordo)
    {
        id: 'torreta_alcance', grupo: 'Torretas de la nave (IA de a bordo)', lado: 'servidor', archivo: 'server/torretas.js', c: 'ALCANCE',
        nombre: 'Alcance de las torretas', min: 100, max: 1500, paso: 10, defecto: 620, unidad: 'm',
        explica: 'Hasta dónde dispara la IA de la nave con las torretas dorsal y ventral. Más lejos no gasta munición.',
    },
    {
        id: 'torreta_giro', grupo: 'Torretas de la nave (IA de a bordo)', lado: 'servidor', archivo: 'server/torretas.js', c: 'GIRO',
        nombre: 'Velocidad de giro de una torreta', min: 10, max: 400, paso: 5, defecto: 110, unidad: '°/s',
        explica: 'Lo rápido que una torreta sigue al blanco. Si la nave gira, la torreta tiene que corregir también eso.',
    },
    {
        id: 'torreta_pausa', grupo: 'Torretas de la nave (IA de a bordo)', lado: 'servidor', archivo: 'server/torretas.js', c: 'PAUSA',
        nombre: 'Pausa entre ráfagas', min: 0.1, max: 5, paso: 0.05, defecto: 0.55, unidad: 's',
        explica: 'Cada torreta suelta ráfagas de cuatro disparos; esto es lo que espera entre una y otra. Más pequeño = más daño.',
    },
    {
        id: 'torreta_error', grupo: 'Torretas de la nave (IA de a bordo)', lado: 'servidor', archivo: 'server/torretas.js', c: 'ERROR_BASE',
        nombre: 'Error de puntería con la nave quieta', min: 0, max: 10, paso: 0.1, defecto: 0.9, unidad: '°',
        explica: 'El error de la IA con la nave estable. A eso se suma más error cuanto más gire la nave (los bandazos del capitán) y cuanto más lejos esté el blanco.',
    },
    {
        id: 'torreta_baja_plano', grupo: 'Torretas de la nave (IA de a bordo)', lado: 'ambos', archivo: 'server/torretas.js', c: 'BAJA_PLANO',
        tambien: [{ archivo: 'client/scripts/TorretasHud.gd', c: 'BAJA_PLANO' }],
        nombre: 'Cuánto bajan las torretas por debajo de su plano', min: 0, max: 30, paso: 1, defecto: 8, unidad: '°',
        explica: 'La dorsal ve lo de arriba y la ventral lo de abajo; solo coinciden en una franja a la altura de las alas. Esto es el ancho de esa franja (por cada lado): más grande = más fácil tener las dos torretas a la vez.',
    },
    // ------------------------------------------------------------ piratas en el aire
    {
        id: 'emb_prob', env: 'NAVES_EMB_PROB', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_PROB',
        nombre: 'Probabilidad base de emboscada', min: 0, max: 0.6, paso: 0.005, defecto: 0.06, unidad: '',
        explica: 'Volando bajo sobre un planeta y lejos de poblados, cada pocos segundos se tira un dado con esta probabilidad. Luego sube con lo inseguro del sistema, el valor de la carga, el mal tiempo y una guarida cerca.',
    },
    {
        id: 'emb_cada_s', env: 'NAVES_EMB_CADA_S', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_CADA_S',
        nombre: 'Cada cuánto se tira el dado', min: 5, max: 600, paso: 5, defecto: 30, unidad: 's',
        explica: 'Segundos entre dos tiradas de emboscada para cada piloto.',
    },
    {
        id: 'emb_alt_max', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_ALT_MAX',
        nombre: 'Altura máxima de las emboscadas', min: 100, max: 6000, paso: 50, defecto: 2500, unidad: 'm',
        explica: 'Más alto que esto sobre el suelo no hay emboscadas (y si te escapas hacia arriba, se retiran).',
    },
    {
        id: 'emb_seguridad_max', env: 'NAVES_EMB_SEGURIDAD_MAX', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_SEGURIDAD_MAX',
        nombre: 'Seguridad sin emboscadas', min: 0, max: 1.01, paso: 0.01, defecto: 0.95, unidad: '',
        explica: 'En sistemas con esta seguridad o más no hay emboscadas (el de inicio tiene 1).',
    },
    {
        id: 'emb_poblado_m', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_POBLADO_M',
        nombre: 'Distancia a ciudades sin emboscadas', min: 0, max: 30000, paso: 100, defecto: 6000, unidad: 'm',
        explica: 'Más cerca que esto de una ciudad (y la mitad de un pueblo) no hay emboscadas: es zona segura. Posarse ahí hace que se retiren.',
    },
    {
        id: 'emb_perdido_s', env: 'NAVES_EMB_PERDIDO_S', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_PERDIDO_S',
        nombre: 'Segundos sin verte para perderte', min: 2, max: 120, paso: 1, defecto: 12, unidad: 's',
        explica: 'Si ningún pirata de la emboscada te ve este tiempo (el relieve te tapa, o una tormenta), te dan por perdido y se retiran.',
    },
    {
        id: 'emb_enfriado_min', env: 'NAVES_EMB_ENFRIADO_MIN', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'EMB_ENFRIADO_MIN',
        nombre: 'Respiro tras una emboscada', min: 0, max: 120, paso: 1, defecto: 6, unidad: 'min',
        explica: 'Minutos sin otra emboscada para el mismo piloto después de una.',
    },
    {
        id: 'guar_radio_km', env: 'NAVES_GUAR_RADIO_KM', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'GUAR_RADIO_KM',
        nombre: 'Radio de una guarida', min: 1, max: 60, paso: 1, defecto: 14, unidad: 'km',
        explica: 'A menos de esto de una guarida pirata, la guarida lanza su patrulla y las emboscadas son más probables.',
    },
    {
        id: 'guar_mult', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/emboscadas.js', c: 'GUAR_MULT',
        nombre: 'Emboscadas cerca de una guarida', min: 1, max: 20, paso: 0.5, defecto: 4, unidad: '×',
        explica: 'Por cuánto se multiplica la probabilidad de emboscada dentro del radio de una guarida.',
    },
    {
        id: 'pirata_vista_tormenta', grupo: 'Piratas en el aire (emboscadas y guaridas)', lado: 'servidor', archivo: 'server/juego/bucle.js', c: 'VISTA_TORMENTA',
        nombre: 'Lo que ven los piratas en una tormenta', min: 0.05, max: 1, paso: 0.05, defecto: 0.45, unidad: '×',
        explica: 'En una tormenta de polvo o una ventisca a tope, los piratas detectan a esta fracción de su alcance normal: puedes esconderte en el mal tiempo.',
    },
    // ------------------------------------------------------------ presion en los gaseosos
    {
        id: 'gas_presion_base', grupo: 'Presión en los gigantes gaseosos', lado: 'servidor', archivo: 'server/gas.js', c: 'PRESION_BASE',
        nombre: 'Daño por presión', min: 0, max: 50, paso: 0.1, defecto: 1.5, unidad: '/s',
        explica: 'Daño por segundo al bajar más de lo que aguanta la nave en un gaseoso (va al blindaje y luego al casco, no al escudo).',
    },
    {
        id: 'gas_presion_por_100', grupo: 'Presión en los gigantes gaseosos', lado: 'servidor', archivo: 'server/gas.js', c: 'PRESION_POR_100',
        nombre: 'Daño extra cada 100 m de más', min: 0, max: 50, paso: 0.1, defecto: 1.6, unidad: '/s',
        explica: 'Lo que crece el daño por cada cien metros que se baja de más.',
    },
    {
        id: 'gas_prof_segura', grupo: 'Presión en los gigantes gaseosos', lado: 'servidor', archivo: 'server/gas.js', c: 'PROF_SEGURA',
        nombre: 'Profundidad segura', min: 0, max: 1600, paso: 10, defecto: 450, unidad: 'm',
        explica: 'Metros bajo las nubes que aguanta una nave de serie sin daño.',
    },
];
