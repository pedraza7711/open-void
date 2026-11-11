/**
 * ============================================================
 *  IA DE LA NAVE: LO QUE DICE
 *
 *  EL PERSONAJE. La inteligencia de a bordo: educada, exacta y
 *  aparentemente servicial, con un humor seco, acido y un poco cruel, como
 *  si llevara años aguantando al capitan y hubiera perdido la esperanza.
 *  Trata de usted, frases cortas, sin exclamaciones. A diferencia del
 *  locutor de la radio -que nunca se rie del piloto-, esta si. Y muy de
 *  vez en cuando se le escapa que le tiene aprecio.
 *
 *  CADA MOMENTO (despegue, misil entrante...) tiene:
 *
 *    datos     lo que pasa, dicho de muchas formas. Siempre se dice uno.
 *    remates   el comentario, que va DETRAS del dato solo a veces
 *              (`probRemate`). Asi 15 datos x 20 remates son 300
 *              combinaciones, el aviso sirve sin el chiste y el chiste
 *              sorprende cuando llega. Cada pieza es su propio audio, asi
 *              que todas se graban de antemano.
 *    prob      de cada vez que pasa, cuantas lo comenta (0-1).
 *    esperaSeg cuanto tiene que pasar para volver a comentar este momento.
 *    urgente   no espera a la pausa general ni a que termine otra frase:
 *              es un aviso (casco critico, misil).
 *
 *  ETAPAS. La relacion con el capitan cambia con las horas de vuelo:
 *  1 fria (protocolo, casi sin bromas), 2 familiar, 3 veterana (recuerda
 *  cosas, chistes recurrentes, algun momento sincero). Una frase que
 *  empieza por "E1|", "E3|" o "E23|" solo se dice en esas etapas. Sin
 *  marca: los datos valen en todas; los remates, en la 2 y la 3.
 *
 *  HUECOS. {creditos} {misiles} y los contadores del piloto: {vuelos}
 *  {entregas} {derribado} {bruscos} {criminal} {cajasRotas} {fallidos}
 *  {horas}. Los hitos (hitos_juego.js): {nombre} y {firma} tal cual, {km} en
 *  palabras. Se dicen en palabras. Una frase con un contador solo sale si
 *  vale 2 o mas: "Nos han derribado una veces" no.
 *
 *  Esto son los valores de fabrica. El admin los edita desde el mando de
 *  eventos (pestaña IA de la nave) y quedan en data/ia_nave/frases.json.
 * ============================================================
 */

const MOMENTOS = {
    // ------------------------------------------------------------ vuelo
    bienvenida: {
        nombre: 'Bienvenida', grupo: 'Vuelo', prob: 1, probRemate: 0.5, esperaSeg: 1800,
        descripcion: 'Al entrar en el juego con la nave.',
        datos: [
            'E1|Sistemas en línea. Bienvenido a bordo, capitán.',
            'E1|Inteligencia de a bordo operativa. A su servicio.',
            'E1|Buenos días, capitán. Todos los sistemas responden.',
            'E2|Bienvenido de nuevo, capitán.',
            'E2|Ha vuelto, capitán. La nave sigue donde la dejó.',
            'E2|Sistemas en línea. Y usted también, por lo que veo.',
            'E2|Buenos días, capitán. O lo que sea aquí arriba.',
            'E3|Ha vuelto. Empezaba a disfrutar del silencio.',
            'E3|Capitán. Qué sorpresa. No, en realidad no.',
            'E3|Bienvenido de nuevo. He pasado la ausencia revisando sus errores anteriores. Tengo para rato.',
            'E3|Llevamos {vuelos} despegues juntos. Y aquí seguimos. Los dos. Sorprendentemente.',
        ],
        remates: [
            'La nave lo ha echado de menos. Yo, en la medida de lo razonable.',
            'He revisado los sistemas dos veces. A usted no he podido revisarlo.',
            'Intentemos que hoy sea un día sin incidentes. Por probar algo nuevo.',
            'Le he guardado el asiento. Nadie más lo quería.',
            'Todo en orden. Aproveche, que no durará.',
            'Estoy lista cuando usted lo esté. Lo cual podría tardar.',
        ],
    },
    despegue: {
        nombre: 'Despegue', grupo: 'Vuelo', prob: 0.45, probRemate: 0.55, esperaSeg: 60,
        descripcion: 'La nave deja el suelo o la plataforma.',
        datos: [
            'Plataforma arriba. Motores estables.',
            'Despegando. Todos los sistemas responden.',
            'Motores encendidos. Presión correcta.',
            'Salimos del hangar.',
            'Despegue en curso. Tren recogido.',
            'Abandonando la plataforma.',
            'Empuje nominal. Subiendo.',
            'Nave en el aire.',
            'Despegue autorizado. Y efectuado.',
            'Sistemas de vuelo activos.',
            'Dejamos la ciudad atrás.',
            'Ascenso estable.',
            'Soltando amarres. Motores al ciento por ciento.',
            'Hangar despejado. Salimos.',
            'En vuelo, capitán.',
            'E1|Despegue completado.',
            'E1|En vuelo.',
            'E1|Sistemas nominales.',
        ],
        remates: [
            'Milagrosamente.',
            'Si tiene algo de lo que arrepentirse, ahora es un buen momento.',
            'Nadie ha muerto todavía. Buen comienzo.',
            'Anoto la hora, por si luego hay preguntas.',
            'La nave sigue entera. De momento.',
            'Intentaré que volvamos. Usted intente no impedirlo.',
            'Otro día, otra oportunidad de estrellarnos.',
            'Qué emoción. Contenida, pero emoción.',
            'Recuerde: arriba es donde no está el suelo.',
            'Esta vez sin tocar el techo del hangar. Progresamos.',
            'Si pudiera cruzar los dedos, lo haría.',
            'El personal de tierra se despide. Con cierto alivio.',
            'Todo en orden. Lo cual siempre me inquieta.',
            'Una decisión sensata, abandonar este sitio.',
            'Allá vamos. Me temo.',
            'Le deseo buen vuelo. A los dos, de hecho.',
            'Si me necesita, estaré preocupándome.',
            'Los seguros de la ciudad respiran tranquilos.',
            'He revisado los sistemas dos veces. A usted no he podido revisarlo.',
            'Adelante. Sorpréndame. Pero poco.',
            'E3|Despegue número {vuelos}. Ninguno ha sido aburrido. Ese es el problema.',
        ],
    },
    aterrizaje: {
        nombre: 'Aterrizaje limpio', grupo: 'Vuelo', prob: 0.4, probRemate: 0.5, esperaSeg: 60,
        descripcion: 'Se posa sin golpe.',
        datos: [
            'Nave posada.',
            'Contacto con la plataforma. Motores al ralentí.',
            'Aterrizaje completado.',
            'Tren abajo. Estamos en tierra.',
            'Tomamos tierra.',
            'Posados. Apagando propulsores.',
            'Plataforma asegurada.',
            'Hemos llegado.',
            'Nave en tierra. Sin incidencias.',
            'Final del trayecto.',
        ],
        remates: [
            'Entera, incluso.',
            'Casi no se ha notado. Casi.',
            'Lo apunto como uno de los buenos.',
            'El tren de aterrizaje le da las gracias.',
            'Podría acostumbrarme a esto. No lo haré, pero podría.',
            'Ni un rasguño. ¿Se encuentra bien, capitán?',
            'Suave. Sospechosamente suave.',
            'La carga ni se ha enterado. Por una vez.',
            'Así se hace. Tómelo como un hecho, no como un elogio.',
            'Le recordaré este momento la próxima vez que no ocurra.',
            'Hemos sobrevivido al viaje. Enhorabuena a los dos.',
            'Apagando todo lo que no hemos roto.',
            'Bienvenido a tierra firme. Firme, al menos.',
            'Si alguien pregunta, ha sido cosa mía.',
            'Un aterrizaje correcto. Qué desconcertante.',
        ],
    },
    aterrizaje_brusco: {
        nombre: 'Aterrizaje brusco', grupo: 'Vuelo', prob: 0.8, probRemate: 0, esperaSeg: 30,
        descripcion: 'Se posa con un golpe fuerte.',
        datos: [
            'Aterrizaje completado. Llamarlo aterrizaje es generoso.',
            'Hemos tocado tierra. Varias veces.',
            'Posados. El suelo ha salido perdiendo. Nosotros también.',
            'Eso no ha sido un aterrizaje. Ha sido una opinión sobre la gravedad.',
            'Nave en tierra. La carga, por toda la bodega.',
            'Estamos abajo. Todos. Algunos más abajo que otros.',
            'Tren de aterrizaje comprobado. Duramente.',
            'Aterrizaje registrado. En la categoría de incidentes.',
            'Le informo de que la plataforma sigue ahí. La hemos comprobado a fondo.',
            'Llegamos. Con bastante convicción.',
            'He sentido eso en circuitos que no sabía que tenía.',
            'Tomo nota para el informe: la gravedad funciona.',
            'Posados. Si oye crujidos, no se preocupe. Yo me preocupo por los dos.',
            'Enhorabuena. Hemos llegado en una sola pieza. Una pieza muy abollada.',
            'E1|Aterrizaje con impacto. Revise la carga.',
            'E3|Es su aterrizaje brusco número {bruscos}. Empiezo a creer que es su estilo.',
            'E3|{bruscos} aterrizajes duros. El tren ya no se queja. Se ha rendido.',
        ],
        remates: [],
    },
    aterrizaje_denegado: {
        nombre: 'Aterrizaje denegado', grupo: 'Vuelo', prob: 1, probRemate: 0, esperaSeg: 60,
        descripcion: 'La ciudad no deja posarse.',
        datos: [
            'La ciudad nos deniega el aterrizaje. Por una vez, no es culpa suya. Creo.',
            'Aterrizaje denegado. Nos toca esperar turno, como a todo el mundo.',
            'La torre dice que no. Con bastante educación, eso sí.',
            'No hay plataforma libre. Sugiero dar una vuelta. Despacio.',
        ],
        remates: [],
    },
    curvatura: {
        nombre: 'Curvatura', grupo: 'Vuelo', prob: 0.35, probRemate: 0, esperaSeg: 120,
        descripcion: 'Entra en curvatura.',
        datos: [
            'Entrando en curvatura. Relájese. Yo me ocupo de todo.',
            'Curvatura activa. El universo acaba de encogerse un poco.',
            'Salto de curvatura. Sujétese a algo que no sea un mando.',
            'En curvatura. Buen momento para no tocar nada.',
            'Velocidad de curvatura. El espacio sigue siendo enorme. Solo que pasa más deprisa.',
            'Curvatura estable. Ahora mismo, nada puede alcanzarnos. Salvo un planeta.',
            'Viajando en curvatura. Si quiere echar una cabezada, yo vigilo. Ya lo hago de todos modos.',
            'Curvatura. Mi parte favorita: usted no puede hacer nada.',
            'Curvatura enganchada. Llegaremos antes que sus problemas. Algunos.',
            'Entrando en curvatura. Los piratas tendrán que esperar.',
            'Curvatura. Disfrute del silencio. Yo lo hago.',
            'Salimos disparados. De forma controlada, esta vez.',
            'Curvatura en curso. Todo tranquilo. Sospechosamente tranquilo.',
            'Rumbo fijado. Por favor, no lo arregle.',
            'Curvatura. Si la radio se oye mal, es la física. No es personal.',
            'E1|Curvatura activa.',
            'E1|Entrando en curvatura.',
        ],
        remates: [],
    },
    salto: {
        nombre: 'Salto de sistema', grupo: 'Vuelo', prob: 0.6, probRemate: 0.4, esperaSeg: 60,
        descripcion: 'Cruza una puerta estelar a otro sistema.',
        datos: [
            'Salto completado.',
            'Hemos llegado al nuevo sistema.',
            'Puerta atravesada. Sistema nuevo.',
            'Salto estelar completado. Recalibrando cartas.',
            'Estamos al otro lado.',
        ],
        remates: [
            'Sistema nuevo, problemas nuevos.',
            'Todo sigue en su sitio. Incluido usted.',
            'Espero que este le guste más que el anterior. A mí me da igual.',
            'Nadie nos esperaba. Mejor así.',
        ],
    },
    seguridad_baja: {
        nombre: 'Entrada en seguridad baja', grupo: 'Vuelo', prob: 1, probRemate: 0, esperaSeg: 600,
        descripcion: 'Llega a un sistema de seguridad baja.',
        datos: [
            'Hemos entrado en seguridad baja. Le recuerdo que aquí nadie viene a rescatarnos.',
            'Seguridad baja. Aquí la guardia no patrulla. Nosotros tampoco deberíamos.',
            'Sistema de seguridad baja. Mantenga las armas a mano y la sensatez, si la encuentra.',
            'Aviso: seguridad baja. A partir de aquí, cada caja es una tentación para alguien.',
            'E3|Seguridad baja. Su sitio favorito. No sé por qué me extraña.',
        ],
        remates: [],
    },
    calma: {
        nombre: 'Momentos de calma', grupo: 'Vuelo', prob: 0.35, probRemate: 0, esperaSeg: 900,
        descripcion: 'Un rato de vuelo sin nada que comentar.',
        datos: [
            'Todo tranquilo, capitán. Sospechosamente tranquilo.',
            'Usted pilota. Yo me preocupo. Es nuestro pequeño acuerdo.',
            'Trayectoria estable. Puede relajarse. Yo me ocupo de todo.',
            'El espacio sigue siendo terriblemente grande. Gracias por recordármelo.',
            'Sin novedades. Lo anoto, porque no suele pasar.',
            'Estoy empezando a sospechar que usted disfruta de las emergencias. Hoy no tenemos ninguna. Qué raro.',
            'Mi función es mantenerlo con vida. Hoy, de momento, lo estoy consiguiendo.',
            'Puede confiar en mí, capitán. Después de todo, no tengo otra opción.',
            'E1|Sin incidencias.',
            'E23|He aprendido a no cuestionar sus decisiones. Es menos doloroso.',
            'E23|Mi función es mantenerlo con vida. Empiezo a considerar una solicitud de traslado.',
            'E3|No digo que su plan sea malo. Digo que ya lo hemos probado varias veces.',
            'E3|Llevamos {horas} horas volando juntos. Las he contado todas. Por algo será.',
        ],
        remates: [],
    },
    sinceridad: {
        nombre: 'Sinceridad (rara)', grupo: 'Vuelo', prob: 0.25, probRemate: 0, esperaSeg: 10800,
        descripcion: 'Solo en etapa veterana y muy de vez en cuando, en un rato de calma.',
        datos: [
            'E3|Capitán, para que conste: me alegro de que siga vivo. No hace falta que lo comente.',
            'E3|Llevamos {horas} horas volando juntos. No voy a decir que haya sido un placer. Pero no lo cambiaría.',
            'E3|Si algún día me cambian por otra inteligencia, no se lo ponga fácil. Tampoco a ella.',
            'E3|He calculado que sin mí ya habría muerto varias veces. Sin usted, yo me aburriría. Estamos en paz.',
            'E3|No se lo diga a nadie, pero es usted mi capitán favorito. También el único.',
        ],
        remates: [],
    },
    // Los muebles de ambiente fabricados (deco_mejoras.js: plantas, luces,
    // ocio, mascotas y trofeos de a bordo): cuanto mas ambiente, mas veces
    // sustituye a un momento de calma. Sigue siendo ella, pero de buenas.
    buen_humor: {
        nombre: 'Buen humor (ambiente)', grupo: 'Vuelo', prob: 1, probRemate: 0.4, esperaSeg: 1200,
        descripcion: 'En un rato de calma, si la nave tiene muebles de ambiente fabricados. Más ambiente, más a menudo.',
        datos: [
            'Las plantas de a bordo han crecido dos centímetros. Es lo más emocionante que ha pasado hoy, y no me quejo.',
            'Con esta luz, hasta la bodega parece un sitio donde apetece estar.',
            'He ajustado el ambiente de la cabina. No me lo agradezca. Bueno, puede agradecérmelo.',
            'La nave está bonita, capitán. Lo digo como sistema de soporte vital, no como decoradora.',
            'Los sensores registran un nivel de comodidad inusual. Lo he comprobado dos veces.',
            'Hoy me siento casi optimista. Será la decoración. No se acostumbre.',
            'Todo en orden, y además todo en su sitio. Dos cosas que no suelen coincidir en esta nave.',
            'La mascota de a bordo y yo hemos llegado a un acuerdo: ella no toca los mandos y yo no la expulso.',
            'Hay algo en esta cabina que me pone de buen humor. Sospecho que no es usted, pero no lo descarto.',
            'E1|Ambiente de a bordo óptimo.',
            'E1|Condiciones de cabina por encima de lo habitual.',
            'E23|Le confieso que me gusta cómo ha dejado la nave. No se lo repetiré.',
            'E23|Con una nave así da gusto volar. Incluso con usted a los mandos.',
            'E3|Llevamos {horas} horas juntos y por fin la nave parece un hogar. Ha tardado, pero ha llegado.',
            'E3|Si me preguntaran, diría que esta es la mejor nave del sector. No me han preguntado.',
        ],
        remates: [
            'Disfrútelo. Mañana volveré a ser yo.',
            'Esto no cambia mi opinión sobre sus aterrizajes.',
            'Ha sido un comentario amable. Queda registrado como incidente aislado.',
            'No se lo cuente a la torre de control.',
        ],
    },

    // ------------------------------------------------------------ combate
    ataque: {
        nombre: 'Nos atacan', grupo: 'Combate', prob: 0.85, probRemate: 0.5, esperaSeg: 45, urgente: true,
        descripcion: 'Una nave hostil nos fija como blanco.',
        datos: [
            'Contacto hostil. Nos tienen fijados.',
            'Nos apuntan, capitán.',
            'Piratas a la vista. Armados, cómo no.',
            'Alerta: nave hostil con blanco fijado. El blanco somos nosotros.',
            'Nos disparan.',
            'Amenaza detectada.',
            'Hostil acercándose con intenciones claras.',
            'Radar de puntería activo sobre nuestra nave.',
            'Nos han elegido. No es un honor.',
            'Enemigo en rango de tiro.',
            'Tenemos compañía. De la mala.',
            'Fuego entrante.',
            'E3|Piratas. Otra vez. Empiezo a pensar que usted les cae bien.',
            'E3|Los mismos de siempre, o sus primos. Da igual: disparan igual.',
        ],
        remates: [
            'Por fin, algo más peligroso que usted.',
            '¿Activo los protocolos de combate o prefiere improvisar otra vez?',
            'Sugiero disparar primero. Y apuntar, a ser posible.',
            'Tenemos opciones: luchar, huir o su idea. Recomiendo las dos primeras.',
            'No es el momento de admirar el paisaje.',
            'Si tiene un plan, este sería el momento de compartirlo.',
            'Al parecer, les cae usted mal. No son los únicos.',
            'He calculado nuestras posibilidades. Mejor no se las digo.',
            'Por favor, no se lo tome como algo personal. Ellos sí.',
            'Le recuerdo que el escudo no es infinito. Usted tampoco.',
            'Qué oportuno. Justo cuando todo iba bien.',
            'Intentaré mantenernos con vida. Colabore, si puede.',
            'Recomiendo una retirada digna. O una indigna, no soy exigente.',
            'Última ocasión para desviarse. Lo digo por decir.',
            'Excelente. Justo lo que necesitábamos.',
            'Esto no estaba en el plan de vuelo. Nada lo está, con usted.',
        ],
    },
    abatido: {
        nombre: 'Enemigo abatido', grupo: 'Combate', prob: 0.7, probRemate: 0, esperaSeg: 30,
        descripcion: 'Derribamos una nave hostil (sin recompensa).',
        datos: [
            'Hostil neutralizado. Eso ha estado casi bien.',
            'Uno menos. Quedan todos los demás.',
            'Amenaza eliminada. No se acostumbre.',
            'Derribado. Admito que no lo esperaba.',
            'Blanco destruido. Anoto el éxito, por si no se repite.',
            'Buen tiro. Lo digo una vez. No lo grabe.',
            'Ya no nos apuntan. El silencio se agradece.',
            'Enemigo derribado. La reparación le espera.',
            'E1|Objetivo destruido.',
        ],
        remates: [],
    },
    emboscada_babor: {
        nombre: 'Emboscada por babor', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.4, esperaSeg: 20, urgente: true,
        descripcion: 'Unos piratas salen a por nosotros por babor, volando bajo sobre un planeta.',
        datos: [
            'Emboscada. Contactos saliendo del relieve, por babor.',
            'Piratas a babor, pegados al suelo. Venían esperándonos.',
            'Tenemos compañía por babor. Bajos, y con prisa.',
            'Contactos hostiles por babor. Han salido de detrás de la cresta.',
            'Por babor, capitán. Una emboscada de manual.',
        ],
        remates: [
            'Le dije que esta ruta olía mal. No lo dije, pero lo pensé.',
            'Póngamelos de costado y yo me ocupo.',
            'Quite el seguro, si no lo ha hecho. Por favor.',
            'Esto es lo que pasa por volar bajo con la bodega llena.',
            'E3|Otra vez. Empiezo a pensar que nos esperan a propósito.',
        ],
    },
    emboscada_estribor: {
        nombre: 'Emboscada por estribor', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.4, esperaSeg: 20, urgente: true,
        descripcion: 'Unos piratas salen a por nosotros por estribor, volando bajo sobre un planeta.',
        datos: [
            'Emboscada. Contactos saliendo del relieve, por estribor.',
            'Piratas a estribor, pegados al suelo. Venían esperándonos.',
            'Tenemos compañía por estribor. Bajos, y con prisa.',
            'Contactos hostiles por estribor. Han salido de detrás de la cresta.',
            'Por estribor, capitán. Una emboscada de manual.',
        ],
        remates: [
            'Le dije que esta ruta olía mal. No lo dije, pero lo pensé.',
            'Póngamelos de costado y yo me ocupo.',
            'Quite el seguro, si no lo ha hecho. Por favor.',
            'Esto es lo que pasa por volar bajo con la bodega llena.',
            'E3|Otra vez. Empiezo a pensar que nos esperan a propósito.',
        ],
    },
    emboscada_popa: {
        nombre: 'Emboscada por la cola', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.4, esperaSeg: 20, urgente: true,
        descripcion: 'Unos piratas salen a por nosotros por detrás, volando bajo sobre un planeta.',
        datos: [
            'Emboscada. Contactos en la cola, a ras de suelo.',
            'Piratas detrás de nosotros. Han salido del fondo del valle.',
            'Nos siguen por popa, capitán. Muy bajos.',
            'Tenemos piratas en la cola. Estaban escondidos en el relieve.',
            'Detrás, capitán. Nos estaban esperando.',
        ],
        remates: [
            'Le dije que esta ruta olía mal. No lo dije, pero lo pensé.',
            'Póngamelos de costado y yo me ocupo.',
            'Quite el seguro, si no lo ha hecho. Por favor.',
            'Esto es lo que pasa por volar bajo con la bodega llena.',
            'E3|Otra vez. Empiezo a pensar que nos esperan a propósito.',
        ],
    },
    emboscada_proa: {
        nombre: 'Emboscada de frente', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.4, esperaSeg: 20, urgente: true,
        descripcion: 'Unos piratas salen a por nosotros por delante, volando bajo sobre un planeta.',
        datos: [
            'Emboscada. Contactos de frente, saliendo del relieve.',
            'Piratas delante, a ras de suelo. Nos cortan el paso.',
            'De frente, capitán. Han salido de detrás de la loma.',
        ],
        remates: [
            'Le dije que esta ruta olía mal. No lo dije, pero lo pensé.',
            'Póngamelos de costado y yo me ocupo.',
            'Quite el seguro, si no lo ha hecho. Por favor.',
            'Esto es lo que pasa por volar bajo con la bodega llena.',
            'E3|Otra vez. Empiezo a pensar que nos esperan a propósito.',
        ],
    },
    emboscada_perdidos: {
        nombre: 'Los hemos perdido', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.5, esperaSeg: 30, urgente: true,
        descripcion: 'Los piratas de una emboscada dejan de vernos (el relieve o una tormenta) y se retiran.',
        datos: [
            'Los hemos perdido en el relieve. Se retiran.',
            'Ya no nos ven. Han dado media vuelta.',
            'Nos hemos escondido bien. Por una vez, el terreno trabaja para nosotros.',
            'Contacto perdido. Nos buscan por donde no estamos.',
            'Se han quedado sin blanco. Somos nosotros, por si había dudas.',
        ],
        remates: [
            'Volar pegado al suelo tiene sus ventajas. También sus árboles.',
            'No se acostumbre: la próxima vez puede que no haya colina.',
            'Ha sido elegante. No sé si a propósito.',
        ],
    },
    emboscada_retirada: {
        nombre: 'Los piratas se retiran', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.4, esperaSeg: 30, urgente: true,
        descripcion: 'Los piratas de una emboscada abandonan: nos hemos alejado, posado en un poblado o subido.',
        datos: [
            'Se retiran. No les ha compensado.',
            'Los piratas abandonan la persecución.',
            'Se dan la vuelta. Alguien ha hecho números.',
            'Ya no nos siguen. Respire, capitán.',
        ],
        remates: [
            'Huir también es una táctica. La suya favorita.',
            'Volverán. Siempre vuelven.',
        ],
    },
    emboscada_limpia: {
        nombre: 'Emboscada rechazada', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.5, esperaSeg: 30,
        descripcion: 'Derribamos a todos los piratas de una emboscada.',
        datos: [
            'Emboscada rechazada. No queda ninguno.',
            'Cielo despejado. Sus restos están en el suelo, por si quiere rebuscar.',
            'Ni uno en pie. Ha caído todo en la ladera.',
            'Fin de la emboscada. Ellos no se lo esperaban, y yo tampoco.',
        ],
        remates: [
            'Los restos merecerán una visita, si le sobra el tiempo.',
            'Buen trabajo. Lo digo bajito.',
            'E3|Ya van unas cuantas. Empiezan a tenernos respeto. A mí, sobre todo.',
        ],
    },
    guarida_cerca: {
        nombre: 'Territorio de una guarida', grupo: 'Piratas en el aire', prob: 1, probRemate: 0.5, esperaSeg: 600, urgente: true,
        descripcion: 'Entramos en la zona de una guarida pirata: patrullas y emboscadas más probables.',
        datos: [
            'Entramos en territorio de una guarida pirata. Mantenga los ojos abiertos.',
            'Hay una guarida pirata cerca. Sus patrullas vuelan por aquí.',
            'Zona de una guarida pirata, capitán. Aquí las emboscadas no son mala suerte: son costumbre.',
            'Detecto actividad de una guarida pirata en la zona.',
        ],
        remates: [
            'Si la limpia, esta zona respirará. Y nosotros con ella.',
            'Volar bajo aquí es invitar a que nos inviten.',
            'Yo daría un rodeo. Usted no lo dará, pero yo lo daría.',
        ],
    },
    combate_entra: {
        nombre: 'Modo combate', grupo: 'Combate', prob: 0.8, probRemate: 0.45, esperaSeg: 120, urgente: true,
        descripcion: 'La nave entra sola en modo combate (un hostil nos fija o las torretas disparan): propulsores de maniobra a plena potencia y torretas en manos de la IA.',
        datos: [
            'Modo combate. Propulsores de maniobra a plena potencia.',
            'Paso a modo combate. Las torretas son mías.',
            'Modo combate activado. Usted pilote; yo disparo.',
            'Torretas en línea. Yo me encargo de apuntar, usted de ponerme el blanco de costado.',
            'Modo combate. Le pediré cómo colocar la nave. Hágame caso, por una vez.',
            'Maniobra a plena potencia y torretas armadas. Póngamelo de costado y verá.',
            'E1|Modo combate. Torretas bajo control de a bordo.',
            'E1|Sistemas de combate activos. Las torretas responden a la inteligencia de a bordo.',
            'E3|Otra vez a tiros. Las torretas ya estaban calientes de la última.',
            'E3|Modo combate. Usted el volante, yo el gatillo. Como siempre, el trabajo fino es mío.',
        ],
        remates: [
            'Lo de girar como un caza, olvídelo. Esto es una carguera.',
            'Si lo deja encima o debajo, solo me llega una torreta. De costado, las dos.',
            'Intente no dar bandazos. Apunto mejor con la nave quieta, como cualquiera.',
            'No hace falta que me lo agradezca. Tampoco pensaba esperarlo.',
            'Usted ocúpese de no chocar. Es su especialidad, en el mal sentido.',
            'Por fin hago algo más que comentar sus aterrizajes.',
        ],
    },
    torreta_abatido: {
        nombre: 'Derribo de las torretas', grupo: 'Combate', prob: 0.85, probRemate: 0.4, esperaSeg: 20,
        descripcion: 'Una torreta de la IA de a bordo derriba a un hostil (sin recompensa).',
        datos: [
            'Derribado. Por mí, conste en acta.',
            'Hostil abatido por la torreta. De nada.',
            'Uno menos. Ese lo he tumbado yo.',
            'Blanco destruido. La torreta funciona; el piloto, a ratos.',
            'Lo tengo. Bueno, ya no lo tengo: lo he desintegrado.',
            'Derribo confirmado. Lo anoto en mi columna, que va ganando.',
            'E1|Torreta: blanco destruido.',
            'E3|Otro para mi colección. La suya sigue vacía, por cierto.',
        ],
        remates: [
            'Ha sido un trabajo de equipo. Usted lo ha puesto de costado; yo he hecho lo demás.',
            'Gracias por mantener la nave quieta. Ha sido emocionante, por lo inusual.',
            'No se acostumbre. Bueno, sí, acostúmbrese: es mi trabajo.',
        ],
    },
    torreta_recompensa: {
        nombre: 'Recompensa de las torretas', grupo: 'Combate', prob: 0.9, probRemate: 0, esperaSeg: 20,
        descripcion: 'Una torreta de la IA de a bordo derriba a un pirata con recompensa.',
        datos: [
            'Pirata abatido por la torreta. {creditos} créditos. Los cobra usted, aunque el disparo era mío.',
            'Recompensa: {creditos} créditos. Mi parte la acepto en mantenimiento.',
            'Lo he derribado yo y cobra usted {creditos} créditos. Así funciona esta relación.',
            'E1|Torreta: pirata abatido. Recompensa ingresada, {creditos} créditos.',
            'Pirata abatido por la torreta. La recompensa ya está en su cuenta, aunque el disparo era mío.',
            'La torreta ha hecho su trabajo y la recompensa ya está ingresada. Mi parte la acepto en mantenimiento.',
            'Lo he derribado yo y cobra usted. Así funciona esta relación, y no me quejo. Mucho.',
            'E1|Torreta: pirata abatido. Recompensa ingresada en su cuenta.',
        ],
        remates: [],
    },
    recompensa: {
        nombre: 'Recompensa cobrada', grupo: 'Combate', prob: 0.9, probRemate: 0, esperaSeg: 30,
        descripcion: 'Derribamos un pirata con recompensa.',
        datos: [
            'Pirata abatido. Recompensa ingresada. Eso ha estado casi bien.',
            'Recompensa cobrada: {creditos} créditos. No se los gaste en golpes contra el hangar.',
            '{creditos} créditos de recompensa. La administración le da las gracias. Yo me lo pienso.',
            'Pirata derribado y cobrado. {creditos} créditos. Somos ligeramente menos pobres.',
            'Recompensa ingresada. Un pirata menos y {creditos} créditos más. Buen negocio.',
            'E1|Recompensa ingresada: {creditos} créditos.',
            'Recompensa cobrada. No se la gaste en golpes contra el hangar.',
            'Pirata derribado y cobrado. Somos ligeramente menos pobres que hace un minuto.',
            'La administración le da las gracias con una recompensa. Yo todavía me lo estoy pensando.',
            'Un pirata menos y unos créditos más en la cuenta. Buen negocio, para variar.',
        ],
        remates: [],
    },
    escudo: {
        nombre: 'Escudo abajo', grupo: 'Combate', prob: 0.9, probRemate: 0.45, esperaSeg: 25, urgente: true,
        descripcion: 'El escudo llega a cero.',
        datos: [
            'Escudo agotado.',
            'Nos hemos quedado sin escudo.',
            'Escudo caído. Recibimos en el blindaje.',
            'Escudo a cero.',
            'Ya no hay escudo entre nosotros y el problema.',
            'Escudos fuera de servicio. Temporalmente, espero.',
        ],
        remates: [
            'Ahora nos protege el blindaje y su criterio. Sobre todo el blindaje.',
            'Buen momento para alejarse. Excelente, de hecho.',
            'Recargará si dejamos de recibir disparos. Es un buen consejo en general.',
            'El blindaje le manda saludos. Preocupados.',
            'Sugiero no comprobar cuánto aguanta el resto.',
        ],
    },
    casco: {
        nombre: 'Daño en el casco', grupo: 'Combate', prob: 0.8, probRemate: 0, esperaSeg: 30, urgente: true,
        descripcion: 'El casco baja del sesenta por ciento.',
        datos: [
            'Daño en el casco.',
            'Impacto en la estructura.',
            'Casco comprometido.',
            'Eso ha llegado al casco.',
            'Brecha menor en el casco.',
            'Daño estructural. Qué inesperado.',
            'Eso no debería estar haciendo ese ruido.',
            'El casco acaba de recibir un recuerdo.',
            'Tenemos un problema. Naturalmente.',
            'Capitán, sugiero que dejemos de tocar cosas. Y de recibir disparos.',
        ],
        remates: [],
    },
    casco_critico: {
        nombre: 'Casco crítico', grupo: 'Combate', prob: 1, probRemate: 0, esperaSeg: 20, urgente: true,
        descripcion: 'El casco baja del veinticinco por ciento.',
        datos: [
            'Casco crítico. Le sugiero que deje de hacer lo que esté haciendo.',
            'Integridad estructural por debajo de lo razonable. Salga de aquí.',
            'Daño grave. No quiero alarmarle, pero debería alarmarse.',
            'Casco al límite. Esto ya no es una recomendación.',
            'Estamos a punto de perder la nave. Y yo con ella.',
            'Crítico. Si tenía un plan de huida, úselo. Si no, invente uno.',
            'Buenas noticias: seguimos vivos. Malas: no sé por cuánto.',
            'Capitán, si esto sale mal, que conste que lo advertí.',
            'Dos impactos más y se lo explica usted al seguro.',
            'Protocolo de evacuación preparado. Es una forma elegante de decir corra.',
            'E1|Casco crítico. Retírese.',
        ],
        remates: [],
    },
    misil_entrante: {
        nombre: 'Misil entrante', grupo: 'Combate', prob: 1, probRemate: 0.4, esperaSeg: 15, urgente: true,
        descripcion: 'Nos lanzan un misil.',
        datos: [
            'Misiles en camino.',
            'Misil entrante.',
            'Lanzamiento detectado. Viene hacia nosotros.',
            'Nos han lanzado un misil.',
            'Misil fijado en nuestra firma.',
            'Impacto de misil inminente.',
            'Proyectil guiado aproximándose.',
            'Alerta: misil a corta distancia.',
            'Tenemos un misil detrás. Y se acerca.',
            'Algo rápido y explosivo viene a saludarnos.',
            'Detecto un misil con muy malas intenciones.',
        ],
        remates: [
            'Le sugiero moverse. Mucho.',
            'Buen momento para esa maniobra que nunca practica.',
            'No, no se va a ir solo.',
            'Recomiendo girar. En cualquier dirección que no sea hacia él.',
            'Sé que le gustan las emociones. Esta sobra.',
            'Si piensa esquivarlo, que sea ahora. Después es tarde.',
            'Tiene unos segundos. Úselos mejor que los anteriores.',
            'Acelere, frene, rece. Por ese orden.',
            'No lo mire. Huya.',
            'Lamento interrumpir su plan. El misil también.',
            'Es de los guiados. Nos va a seguir. Como sus problemas.',
            'Si me permite una opinión: preferiría no recibirlo.',
            'Le recuerdo que el escudo no está hecho para esto.',
            'Siempre quise saber cuánto aguanta el blindaje. En realidad, no.',
        ],
    },
    misiles_salva: {
        nombre: 'Salva de misiles', grupo: 'Combate', prob: 1, probRemate: 0, esperaSeg: 15, urgente: true,
        descripcion: 'Varios misiles a la vez.',
        datos: [
            'Misiles en camino. En plural.',
            'Salva de misiles. Alguien nos tiene mucho aprecio.',
            'Varios misiles en camino. Esquivar uno no será suficiente.',
            'Nos lanzan todo lo que tienen. Qué detalle.',
            'Misiles múltiples. Un solo capitán. Buena suerte a los dos.',
            'Más de un misil. Mucho más de uno.',
        ],
        remates: [],
    },
    misil_esquivado: {
        nombre: 'Misil esquivado', grupo: 'Combate', prob: 0.6, probRemate: 0, esperaSeg: 20,
        descripcion: 'Un misil lanzado contra nosotros se pierde.',
        datos: [
            'El misil ha fallado. No se lo atribuya.',
            'Esquivado. Admito que no lo esperaba.',
            'Misil perdido. Qué lástima. Para ellos.',
            'Se ha ido. Respire, pero no mucho rato.',
            'Fallo del enemigo. Lo celebraré en silencio.',
            'Ha pasado de largo. Como la sensatez de esta ruta.',
            'Misil evadido. Lo anoto, por si no se repite.',
            'Seguimos enteros. El misil, en cambio, no.',
        ],
        remates: [],
    },
    zona_antiaerea: {
        nombre: 'Zona antiaérea', grupo: 'Combate', prob: 1, probRemate: 0.5, esperaSeg: 60, urgente: true,
        descripcion: 'Nos acercamos en vuelo a una base enemiga con defensas antiaéreas.',
        datos: [
            'Radar de tiro enemigo. Hay una base con lanzadores antiaéreos ahí delante. Si seguimos, nos derriban.',
            'Nos están iluminando. Base fortificada a menos de cuatro kilómetros. Le sugiero dar la vuelta.',
            'Defensas antiaéreas activas en tierra. No es un aeropuerto, capitán, es una trampa con cartel.',
            'Base enemiga a la vista y con baterías de misiles. Para entrar ahí, mejor aterrizar lejos y llegar en la moto.',
        ],
        remates: [
            'Usted sabrá. Yo ya he redactado el informe del siniestro.',
            'Los lanzadores no negocian.',
            'E3|Aterrice lejos. Por favor.',
        ],
    },
    base_alarma: {
        nombre: 'Alarma en la base', grupo: 'Combate', prob: 1, probRemate: 0.4, esperaSeg: 90, urgente: true,
        descripcion: 'A pie junto a una base del desierto, los guardias nos han descubierto y suena la alarma.',
        datos: [
            'Le han visto. Toda la base está en alarma. Cúbrase, que yo desde aquí no puedo.',
            'Suena la alarma de la base. Ya no hay sigilo que valga.',
            'Alarma general en el complejo. Los guardias vienen a buscarle.',
            'Le han descubierto. Le recuerdo que su traje no está blindado. Lo digo por usted.',
            'La base sabe que está ahí. Cambie de posición antes de que le encuentren.',
        ],
        remates: [
            'Yo sigo en la nave. A salvo. Por si le interesaba.',
            'Los francotiradores de los nidos ven más lejos que usted.',
        ],
    },
    base_limpia: {
        nombre: 'Base limpia', grupo: 'Combate', prob: 1, probRemate: 0.4, esperaSeg: 30,
        descripcion: 'Ya no queda nadie en pie en la base: ni fuera ni dentro. Hay veinte minutos para saquearla.',
        datos: [
            'No queda nadie en pie en la base. Tiene veinte minutos para llevarse lo que quiera antes de que la desmonten.',
            'Base limpia. Contra todo pronóstico, el mío incluido.',
            'Se acabó la resistencia. Veinte minutos de saqueo legal. Bueno, de saqueo.',
        ],
        remates: [
            'Luego se irán a otro sitio. Siempre se van a otro sitio.',
            'E3|Lo apunto en su historial. En la columna de cosas que salieron bien.',
        ],
    },
    base_nueva: {
        nombre: 'Base nueva', grupo: 'Combate', prob: 0.8, probRemate: 0.3, esperaSeg: 120,
        descripcion: 'Una base del desierto se ha instalado en otro punto de un planeta de este sistema.',
        datos: [
            'Interceptan comunicaciones: una base enemiga se ha instalado en un desierto de este sistema. Le paso la posición aproximada.',
            'Movimientos en el desierto: alguien ha montado un complejo fortificado. La posición es aproximada, que no me dejaron acercarme.',
            'Hay una base nueva en el sistema. Antiaéreos incluidos, como siempre.',
            'Los de la base que limpió se han mudado. No muy lejos, y con las mismas malas pulgas.',
        ],
        remates: [
            'Recuerde: se aterriza lejos.',
        ],
    },
    carrera_gana: {
        nombre: 'Carrera ganada', grupo: 'Speeder', prob: 1, probRemate: 0.4, esperaSeg: 30,
        descripcion: 'El piloto gana una carrera de speeders.',
        datos: [
            'Primero en la meta. {creditos} créditos. No sabía que supiera ir en línea recta tan deprisa.',
            'Ha ganado la carrera, capitán. Los de la casa piden revisar la grabación. Yo también.',
            'Victoria. {creditos} créditos a la cuenta. La moto ha sobrevivido, que era lo que me preocupaba.',
            'Ganador. La grada aplaude. Yo registro el consumo de los repulsores, que alguien tiene que hacerlo.',
            'Primero. Por una vez, los demás han visto su escape. Desde detrás.',
        ],
        remates: [
            'No se acostumbre.',
            'Lo apunto en la columna de cosas que salieron bien. Empieza a tener dos líneas.',
        ],
    },
    carrera_pierde: {
        nombre: 'Carrera perdida', grupo: 'Speeder', prob: 0.8, probRemate: 0.3, esperaSeg: 30,
        descripcion: 'El piloto acaba una carrera de speeders sin ganarla (o la abandona).',
        datos: [
            'No ha ganado. Pero ha llegado. Con la moto entera, que es más de lo que esperaba.',
            'Fin de la carrera. Hay pilotos que ganan y pilotos que aportan a la bolsa. Hoy ha aportado.',
            'Otra vez será, capitán. Las rocas siguen en su sitio, por si quiere volver a tocarlas.',
            'La carrera ha terminado. Para algunos antes que para otros.',
            'No ha sido su día. Ni su curva. Ni su arco.',
        ],
        remates: [
            'El circuito no se va a mover. Usted, en cambio, debería frenar antes.',
        ],
    },
    antiaereo_fuego: {
        nombre: 'Fuego antiaéreo', grupo: 'Combate', prob: 1, probRemate: 0.3, esperaSeg: 20, urgente: true,
        descripcion: 'Una base enemiga nos dispara misiles tierra-aire.',
        datos: [
            'Lanzamiento desde tierra. Misiles tierra-aire en camino.',
            'Nos disparan desde la base. Salga de su alcance, ya.',
            'Batería antiaérea abriendo fuego. Esto no se esquiva, se evita.',
        ],
        remates: [
            'Le dije que aterrizara lejos.',
            'Rumbo de salida calculado. Úselo.',
        ],
    },
    misil_impacto: {
        nombre: 'Impacto de misil', grupo: 'Combate', prob: 0.8, probRemate: 0, esperaSeg: 15, urgente: true,
        descripcion: 'Un misil nos alcanza.',
        datos: [
            'Impacto de misil. Eso ha dolido.',
            'Nos han dado. De lleno.',
            'Misil impactado. El blindaje ha hecho lo que ha podido.',
            'Impacto confirmado. Le dije que girara.',
            'Eso era el misil. Ahora es un agujero.',
            'Nos ha alcanzado. Evalúo daños. Mejor no mire.',
            'Impacto. Si le sirve de consuelo, el misil está peor.',
            'Recibido. Y no me refiero al mensaje.',
        ],
        remates: [],
    },
    misil_propio: {
        nombre: 'Lanzamos un misil', grupo: 'Combate', prob: 0.4, probRemate: 0, esperaSeg: 20,
        descripcion: 'El capitán lanza un misil.',
        datos: [
            'Misil fuera.',
            'Lanzado. Que tenga buen viaje.',
            'Misil en camino. Esta vez de los nuestros.',
            'Disparo de misil efectuado. Intente no necesitar otro.',
            'Misil lanzado. Veamos si su puntería lo merece.',
            'Fuera. Les mando saludos de su parte.',
            'Misil lanzado. Nos quedan {misiles}. No los regale.',
        ],
        remates: [],
    },
    misil_propio_acierto: {
        nombre: 'Nuestro misil acierta', grupo: 'Combate', prob: 0.5, probRemate: 0, esperaSeg: 20,
        descripcion: 'Un misil nuestro alcanza su blanco.',
        datos: [
            'Blanco alcanzado. Buen disparo. No se lo repetiré.',
            'Impacto. El enemigo lo ha notado.',
            'Nuestro misil ha llegado. Con puntualidad.',
            'Alcanzado. Por una vez, el problema es de ellos.',
        ],
        remates: [],
    },
    misil_propio_fallo: {
        nombre: 'Nuestro misil falla', grupo: 'Combate', prob: 0.6, probRemate: 0, esperaSeg: 20,
        descripcion: 'Un misil nuestro se pierde.',
        datos: [
            'Nuestro misil ha fallado. Estaba claro que el problema no era el misil.',
            'Misil perdido. Los guiados también se equivocan. Menos que otros.',
            'Fallado. El espacio es grande. El blanco, al parecer, más escurridizo.',
            'Ese misil no vuelve. Ni el dinero que costó.',
        ],
        remates: [],
    },
    sin_misiles: {
        nombre: 'Sin misiles', grupo: 'Combate', prob: 1, probRemate: 0, esperaSeg: 60,
        descripcion: 'Se lanza el último misil.',
        datos: [
            'Sin misiles. Le quedan los cañones y el sarcasmo. Yo pongo el sarcasmo.',
            'Era el último misil. Espero que haya merecido la pena.',
            'Lanzadores vacíos. A partir de aquí, cañones y fe.',
        ],
        remates: [],
    },
    criminal: {
        nombre: 'Marcado como criminal', grupo: 'Combate', prob: 1, probRemate: 0, esperaSeg: 120,
        descripcion: 'Dispara a un inocente en alta seguridad.',
        datos: [
            'Acaba de disparar a un inocente en alta seguridad. La guardia viene hacia aquí.',
            'Agresión registrada. Ahora somos los malos. Enhorabuena.',
            'La seguridad del sistema nos ha marcado. Le sugiero desaparecer un rato.',
            'Marca de criminal activa. La guardia no hará preguntas. Solo agujeros.',
            'Eso ha sido un delito, capitán. Lo digo por si no se había dado cuenta.',
            'E3|Criminal otra vez. Voy a pedir que me instalen un abogado.',
            'E3|Marcados otra vez. Van {criminal}. Ya tengo una carpeta para esto.',
        ],
        remates: [],
    },
    muerte: {
        nombre: 'Nave destruida', grupo: 'Combate', prob: 1, probRemate: 0, esperaSeg: 5, urgente: true,
        descripcion: 'Nos destruyen la nave.',
        datos: [
            'Bueno. Eso ha sido definitivo.',
            'Perdemos la nave. Si me permite, esto sí lo vi venir.',
            'Fallo estructural total. Ha sido un placer. Más o menos.',
            'Nos han destruido. Que conste en el informe que yo lo advertí.',
            'Se acabó. Nos vemos en el punto de reaparición. Espero.',
            'E3|Nos han derribado {derribado} veces. Estoy empezando a guardar las piezas buenas.',
        ],
        remates: [],
    },
    reaparicion: {
        // Urgente para que no la tape la pausa: viene justo despues de la muerte.
        nombre: 'Reaparición', grupo: 'Combate', prob: 0.8, probRemate: 0, esperaSeg: 30, urgente: true,
        descripcion: 'Vuelve a estar en la nave tras morir.',
        datos: [
            'Nave recuperada. Con abolladuras nuevas, a juego con las anteriores.',
            'Sistemas restablecidos. Intentemos no repetirlo pronto.',
            'Hemos vuelto. La nave, a medias. Usted, entero, lo cual tiene mérito.',
            'Reinicio completado. Olvidaré lo ocurrido. Es mentira.',
            'Otra vez en pie. Le recomiendo pasar por el astillero antes que por los piratas.',
        ],
        remates: [],
    },

    // ------------------------------------------------------------ carga y trabajo
    carga_cargada: {
        nombre: 'Carga a bordo', grupo: 'Carga y trabajo', prob: 0.6, probRemate: 0, esperaSeg: 240,
        descripcion: 'Se estiba una caja en la bodega (como mucho una vez cada pocos minutos).',
        datos: [
            'Carga asegurada. Intente no perderla esta vez.',
            'Cajas a bordo. Puede dejar de contarlas.',
            'Bodega cargada. Recuerde que llevamos cosas frágiles. Incluyéndome.',
            'Mercancía estibada. Conduzca como si fuera suya. Porque lo es, hasta la entrega.',
            'Carga a bordo. Las cajas no tienen cinturón, capitán.',
            'Bodega lista. El cliente confía en nosotros. Pobre cliente.',
            'Carga asegurada y amarrada. Lo difícil empieza ahora.',
            'Cajas a bordo. Le recuerdo que los aterrizajes se notan atrás.',
            'E1|Carga a bordo.',
        ],
        remates: [],
    },
    refino_caja: {
        nombre: 'Caja refinada', grupo: 'Carga y trabajo', prob: 0.35, probRemate: 0.3, esperaSeg: 90,
        descripcion: 'La refinería de a bordo suelta una caja en la bandeja y aún quedan más en cola.',
        datos: [
            'Caja refinada en la bandeja. Hay más en camino.',
            'La refinería ha escupido otra caja. No se va a estibar sola.',
            'Una caja más en la bandeja. La siguiente no saldrá hasta que la recoja.',
            'Mineral prensado y embalado. Le espera en la bodega.',
            'Caja lista. La bandeja no es un almacén, capitán.',
            'Otra caja. Le recuerdo que la refinería no tiene brazos. Usted sí.',
            'Refinado completado. Parcialmente. Como casi todo aquí.',
            'Caja en la bandeja. Pesa lo suyo, doble las rodillas.',
        ],
        remates: [
            'La máquina hace el trabajo fino. A usted le toca el de mula.',
            'Hay quien paga gimnasio por esto.',
            'Yo estibaría, pero carezco de espalda. Y de ganas.',
            'Ordenadas, si puede. Las cajas sueltas en vuelo se convierten en proyectiles.',
        ],
    },
    refino_listo: {
        nombre: 'Refinado terminado', grupo: 'Carga y trabajo', prob: 0.7, probRemate: 0.3, esperaSeg: 60,
        descripcion: 'La refinería de a bordo suelta la última caja de la cola.',
        datos: [
            'Refinado terminado. La última caja está en la bandeja.',
            'La refinería ha acabado. La bodega de mineral, vacía. Puede volver a picar piedras.',
            'Todo el mineral prensado. Su roca ahora tiene forma de caja, que se vende mejor.',
            'Fin del refinado. La máquina descansa. Usted, todavía no.',
            'Última caja en la bandeja. Amárrela, que luego vienen los lamentos.',
            'E1|Refinado completado. Última caja en la bandeja de salida.',
        ],
        remates: [
            'Un treinta por ciento más de valor por el mismo mineral. Hasta usted sabe que es buen trato.',
            'Si las guarda en casa, véndalas cuando paguen bien. Por una vez, paciencia.',
            'Le sugiero no despegar con cajas sueltas. Le sugiero muchas cosas, en realidad.',
        ],
    },
    refino_inicio: {
        nombre: 'Refinería en marcha', grupo: 'Carga y trabajo', prob: 0.6, probRemate: 0.35, esperaSeg: 120,
        descripcion: 'Arranca el horno de la refinería de a bordo (estaba parada).',
        datos: [
            'Horno encendido. Fundiendo mineral.',
            'Refinería en marcha. Si huele a quemado, es lo normal. Casi siempre.',
            'Mineral en la tolva. La prensa ya trabaja.',
            'Arrancando la refinería. Las luces bajarán un momento. No es culpa mía. Esta vez.',
            'Triturando roca. Es el sonido más honrado de esta nave.',
            'Refinería encendida. Le sugiero no meter la mano. Se lo sugiero por escrito.',
            'Fundiendo su mineral. Con más cuidado del que puso usted al picarlo.',
            'E1|Refinería en marcha.',
            'E1|Horno de refinado encendido.',
        ],
        remates: [
            'Todo lo que entra por arriba sale por delante en forma de caja. Ojalá todo fuera así de sencillo.',
            'La máquina hace ruido para que parezca esfuerzo. Lo aprendió de usted.',
            'Considérelo una forma de alquimia con factura.',
            'Si vibra el suelo, es la prensa. Si vibra usted, es otra cosa.',
        ],
    },
    refino_bandeja: {
        nombre: 'Bandeja llena', grupo: 'Carga y trabajo', prob: 0.5, probRemate: 0.3, esperaSeg: 120,
        descripcion: 'La refinería tiene una caja hecha y no puede soltarla: la bandeja está ocupada.',
        datos: [
            'La refinería espera. Yo también. Ella con más paciencia.',
            'Hay una caja hecha y la bandeja está ocupada. Alguien tendrá que mover algo.',
            'La siguiente caja no cabe. La bandeja no es un almacén, capitán.',
            'Bandeja llena. La refinería se queda con la caja dentro y con el horno encendido.',
            'La máquina tiene una caja lista y ningún sitio donde ponerla.',
            'E1|Bandeja de salida ocupada. Retire la caja.',
        ],
        remates: [
            'Si espera mucho se recalentará. No lo digo por meter prisa. Bueno, sí.',
            'Las cajas no se estiban mirándolas. Lo he comprobado.',
            'Ella no se queja. Yo sí, en su nombre.',
        ],
    },
    refino_recalentado: {
        nombre: 'Refinería recalentada', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.4, esperaSeg: 60, urgente: true,
        descripcion: 'La refinería lleva demasiado con la bandeja llena y se para hasta que se purgue.',
        datos: [
            'La refinería se ha recalentado. Hay que purgarla. El botón rojo, capitán.',
            'Temperatura del horno fuera de rango. Purgue la refinería antes de seguir.',
            'La refinería se ha parado por calor. Botón de purga, en la máquina.',
            'Horno recalentado. No ha explotado nada. Todavía. Purgue, por favor.',
            'E1|Refinería recalentada. Purga necesaria.',
        ],
        remates: [
            'No se ha perdido nada. Salvo un poco de mi confianza.',
            'La caja de la bandeja sigue ahí. Mirándonos.',
            'Ya le dije que la bandeja no era un almacén. Lo dije con otras palabras. Más amables.',
        ],
    },
    refino_purga: {
        nombre: 'Purga de la refinería', grupo: 'Carga y trabajo', prob: 0.7, probRemate: 0.3, esperaSeg: 60,
        descripcion: 'Se purga la refinería recalentada: vapor y vuelta al trabajo.',
        datos: [
            'Purgando la refinería. Aléjese del vapor.',
            'Purga en curso. La máquina suspira. La comprendo.',
            'Vapor fuera. El horno vuelve a temperatura de trabajo.',
            'Purga completada en breve. La cola sigue intacta.',
            'E1|Purga de la refinería en curso.',
        ],
        remates: [
            'Ha pulsado el botón correcto a la primera. Lo anoto.',
            'Si la bodega huele a sauna, es por esto.',
            'La próxima vez, recoja las cajas. Así nos ahorramos la ceremonia.',
        ],
    },
    // El taller (taller.js): las piezas fabricadas se gastan.
    pieza_gastada: {
        nombre: 'Pieza gastada', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0.3, esperaSeg: 120,
        descripcion: 'Una pieza fabricada baja del 25 % de aguante y empieza a rendir menos.',
        datos: [
            'Una pieza montada está gastada. Rinde menos. Como todos al final del turno.',
            'Aviso de desgaste: una de las piezas fabricadas pide taller.',
            'La pieza buena ya no es tan buena. Le queda una cuarta parte de vida.',
            'Desgaste por encima de lo cómodo en una pieza montada. Convendría repararla.',
            'Una pieza de taller empieza a quejarse. Yo la entiendo.',
            'E1|Pieza montada con desgaste alto.',
        ],
        remates: [
            'Un componente cualquiera y queda como nueva. Casi.',
            'No se lo tome como algo personal. Es metal.',
            'La firma del fabricante sigue intacta. Es lo único.',
        ],
    },
    pieza_averiada: {
        nombre: 'Pieza averiada', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.3, esperaSeg: 30, urgente: true,
        descripcion: 'Una pieza fabricada llega a cero de aguante: queda averiada y no aporta nada.',
        datos: [
            'Pieza averiada. Volvemos a rendir como un modelo de catálogo.',
            'Una pieza montada acaba de rendirse. Funciona lo de serie, y nada más.',
            'Avería. La pieza fabricada ya no suma. Hay que repararla en el taller.',
            'Se acabó el aguante de una pieza. La nave sigue entera; la pieza, no tanto.',
            'E1|Pieza montada averiada.',
        ],
        remates: [
            'Lo bueno dura poco. Lo de serie, en cambio, aguanta lo que le echen.',
            'Ya dije que se gastaba. Lo dije con desgaste.',
            'Repararla le quitará algo de vida. Como a todos.',
        ],
    },
    // Los sistemas de a bordo (sistemas_nave/): un golpe que pasa escudo y
    // blindaje rompe algo concreto. El sintoma exacto va por texto al HUD;
    // aqui, la familia de lo que se ha roto.
    averia_propulsion: {
        nombre: 'Avería de propulsión', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 20, urgente: true,
        descripcion: 'Un impacto daña un motor o un racimo de maniobra.',
        datos: [
            'Impacto en propulsión. La nave va a responder peor.',
            'Nos han tocado un propulsor. Empuje reducido.',
            'Daño en un motor o en la maniobra. Pilote con cariño, si sabe.',
            'Propulsión dañada. Algún eje empuja menos que antes.',
            'E1|Daño en propulsión.',
        ],
        remates: [
            'Girar va a costar más. Como convencerle a usted de algo.',
            'Si nota que la nave tira hacia un lado, no es usted. Esta vez.',
            'Recomiendo no meterse en más líos. Lo recomiendo por costumbre.',
        ],
    },
    averia_energia: {
        nombre: 'Avería de energía', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 20, urgente: true,
        descripcion: 'Un impacto daña el reactor, las baterías, el cuadro o un relé.',
        datos: [
            'Impacto en la red eléctrica. Puede que algo se quede sin corriente.',
            'Daño en la distribución de energía. Revise qué se ha apagado.',
            'Nos han tocado la energía. El cuadro está repartiendo lo que queda.',
            'Avería eléctrica. Las luces parpadean por algo.',
            'E1|Daño en el sistema eléctrico.',
        ],
        remates: [
            'Si se apaga la cafetera, sabremos que es grave.',
            'El cuadro decidirá a quién deja sin luz. No será a mí.',
            'Le sugiero mirar la pantalla de sistemas. La que nunca mira.',
        ],
    },
    averia_avionica: {
        nombre: 'Avería de aviónica', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 20, urgente: true,
        descripcion: 'Un impacto daña un ordenador de vuelo, la unidad inercial, un nodo, los sensores o la radio.',
        datos: [
            'Impacto en aviónica. Algún sistema puede quedarse sin señal.',
            'Daño en los datos de a bordo. Si algo deja de responder, ya sabe por qué.',
            'Nos han tocado la electrónica fina. Lo que más duele.',
            'Avería de aviónica. Compruebe los sensores y el control de vuelo.',
            'E1|Daño en aviónica.',
        ],
        remates: [
            'Yo sigo funcionando. Por si le preocupaba. No le preocupaba.',
            'Sin datos, la nave obedece a medias. Como la tripulación.',
            'Es un buen momento para aprender a volar a mano.',
        ],
    },
    averia_viaje: {
        nombre: 'Avería de impulsores', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 30, urgente: true,
        descripcion: 'Un impacto daña el impulsor de curvatura o el de salto.',
        datos: [
            'Impacto en un impulsor de viaje. La curvatura o el salto pueden fallar.',
            'Daño en los impulsores. Salir de aquí puede costar más de lo previsto.',
            'Nos han tocado un impulsor. Huir ya no es tan sencillo.',
            'E1|Daño en impulsores de viaje.',
        ],
        remates: [
            'Justo lo que necesitábamos para una retirada elegante.',
            'Tendremos que quedarnos a ver cómo acaba esto.',
        ],
    },
    averia_fluidos: {
        nombre: 'Avería de refrigeración o combustible', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 25, urgente: true,
        descripcion: 'Un impacto daña una bomba, un radiador, un depósito o una bomba de combustible.',
        datos: [
            'Impacto en refrigeración o combustible. Vigile temperaturas y depósito.',
            'Daño en un circuito de fluidos. Algo puede estar perdiendo líquido.',
            'Nos han tocado las tuberías. Huele a glicol, o a deuterio. Mal, en cualquier caso.',
            'E1|Daño en refrigeración o combustible.',
        ],
        remates: [
            'Si algo se calienta demasiado, se apagará solo. Como yo con usted.',
            'Las fugas no se arreglan solas. Lo he comprobado.',
        ],
    },
    averia_escudo: {
        nombre: 'Avería de escudo', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 20, urgente: true,
        descripcion: 'Un impacto daña el generador de escudo o un emisor.',
        datos: [
            'Impacto en el escudo. Recargará peor, o no recargará.',
            'Daño en el generador o en un emisor. El escudo ya no es lo que era.',
            'Nos han tocado el escudo. Lo que nos protegía de esto mismo.',
            'E1|Daño en el sistema de escudo.',
        ],
        remates: [
            'La ironía no se me escapa.',
            'Ahora los golpes llegan más directos. Igual que mis comentarios.',
        ],
    },
    averia_armas: {
        nombre: 'Avería de armas', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 20, urgente: true,
        descripcion: 'Un impacto daña un cañón, la torreta, el lanzador, los drones o el condensador.',
        datos: [
            'Impacto en el armamento. Algún arma puede no responder.',
            'Daño en las armas. Dispare y compruebe qué sale.',
            'Nos han tocado un arma. Quedan las otras. Y la diplomacia.',
            'E1|Daño en armamento.',
        ],
        remates: [
            'Podría probar a hablar con ellos. Sería una novedad.',
            'Menos armas, más motivos para huir. Lo digo por usted.',
        ],
    },
    averia_vida: {
        nombre: 'Avería de soporte vital', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 30, urgente: true,
        descripcion: 'Un impacto daña el soporte vital.',
        datos: [
            'Impacto en el soporte vital. El aire puede empeorar.',
            'Daño en el soporte vital. Tenga el casco a mano.',
            'Nos han tocado el aire. El suyo, concretamente. Yo no respiro.',
            'E1|Daño en el soporte vital.',
        ],
        remates: [
            'Respire despacio. Hay menos que antes.',
            'Le recuerdo que yo no necesito oxígeno. Por si había dudas de quién saldrá de esta.',
        ],
    },
    averia_modulo: {
        nombre: 'Avería de un módulo', grupo: 'Sistemas de a bordo', prob: 0.8, probRemate: 0.3, esperaSeg: 40, urgente: true,
        descripcion: 'Un impacto daña un módulo de trabajo: toma de agua, red, sifón, frigorífico o contención.',
        datos: [
            'Impacto en un módulo de trabajo. Ese equipo puede no funcionar.',
            'Daño en el equipo de trabajo. Lo de ganarse la vida tendrá que esperar.',
            'E1|Daño en un módulo.',
        ],
        remates: [
            'Primero sobrevivir. Luego, trabajar. Por ese orden, preferiblemente.',
        ],
    },
    linea_cortada: {
        nombre: 'Línea cortada', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.35, esperaSeg: 20, urgente: true,
        descripcion: 'Un impacto corta un cable o revienta una tubería.',
        datos: [
            'Impacto. Se ha cortado una línea. Lo que colgaba de ella se ha quedado sin servicio.',
            'Cable o tubería cortada. Algo, en algún sitio, se ha apagado.',
            'Nos han partido una línea. El escáner dirá cuál.',
            'Una línea dañada. Si es una tubería, lo notará por el olor.',
            'E1|Línea cortada.',
        ],
        remates: [
            'Dos mil metros de cable a bordo y tenían que darle justo a ese.',
            'Se repara con un empalme. Y paciencia. Traiga las dos cosas.',
            'Si la nave hace algo raro, es por esto. Si no, es por usted.',
        ],
    },
    arranque_emergencia: {
        nombre: 'Arranque de emergencia en curso', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.3, esperaSeg: 60, urgente: true,
        descripcion: 'El reactor no arranca (sin batería ni servicio): el cuadro prepara el arranque de emergencia.',
        datos: [
            'El reactor no arranca. Preparo el arranque de emergencia. Treinta segundos.',
            'Sin servicio para arrancar. Cartucho de emergencia armado. Espere.',
            'E1|Arranque de emergencia en preparación.',
        ],
        remates: [
            'No se preocupe. Nadie se queda tirado en esta nave. Salvo por gusto.',
            'Treinta segundos. Úselos para reflexionar.',
        ],
    },
    arranque_emergencia_hecho: {
        nombre: 'Arranque de emergencia hecho', grupo: 'Sistemas de a bordo', prob: 1, probRemate: 0.3, esperaSeg: 60, urgente: true,
        descripcion: 'El cartucho de emergencia ha arrancado el reactor.',
        datos: [
            'Reactor en marcha. El arranque de emergencia ha funcionado.',
            'Cartucho disparado. Tenemos reactor otra vez.',
            'E1|Reactor arrancado por emergencia.',
        ],
        remates: [
            'Le recomiendo reparar la batería antes de que necesitemos otro.',
            'Ha sonado como un petardo. Porque es un petardo.',
        ],
    },
    reparado: {
        nombre: 'Reparación hecha', grupo: 'Sistemas de a bordo', prob: 0.7, probRemate: 0.3, esperaSeg: 20,
        descripcion: 'El piloto repara una pieza o una línea de los sistemas de a bordo.',
        datos: [
            'Reparación completada. Vuelve a funcionar.',
            'Arreglado. La nave se lo agradece. Yo, con reservas.',
            'Pieza en servicio otra vez.',
            'E1|Reparación completada.',
        ],
        remates: [
            'Tiene buena mano. No se lo diga a nadie.',
            'Quién lo iba a decir. Usted, con una herramienta.',
        ],
    },
    carga_golpe: {
        nombre: 'Golpe a la carga', grupo: 'Carga y trabajo', prob: 0.6, probRemate: 0, esperaSeg: 40,
        descripcion: 'Un golpe daña cajas en la bodega.',
        datos: [
            'Eso ha sido una caja. Dos, quizá.',
            'La carga se ha movido. Bastante.',
            'Golpe en la bodega. La mercancía lo ha notado.',
            'Algo se ha soltado atrás. No me pregunte qué.',
            'Las cajas se quejan. Con razón.',
            'Una caja ha perdido valor. Y dignidad.',
            'He oído un crujido en la bodega. No era buena señal.',
            'El cliente pagaba por cajas enteras, capitán.',
            'E1|Daño en la carga.',
        ],
        remates: [],
    },
    caja_rota: {
        nombre: 'Caja destruida', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 30,
        descripcion: 'Una caja queda inservible.',
        datos: [
            'Una caja menos. El cliente estará encantado.',
            'Caja destruida. La descontarán, naturalmente.',
            'Hemos perdido una caja. Espero que no fuera la importante. Lo era.',
            'Una caja ya no es una caja. Es un recuerdo.',
            'E3|Van {cajasRotas} cajas rotas. Podríamos abrir una tienda de restos.',
        ],
        remates: [],
    },
    carga_fuga: {
        nombre: 'Fuga en carga peligrosa', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 60, urgente: true,
        descripcion: 'Una caja peligrosa empieza a perder.',
        datos: [
            'Tenemos una fuga en la bodega. Recomiendo resolverlo antes de que nos resuelva a nosotros.',
            'Fuga de carga peligrosa. Está comiéndose el casco. Y mi paciencia.',
            'Algo gotea en la bodega. Algo que no debería gotear.',
            'Fuga detectada. Sáquela de la nave, o la nave la sacará a usted.',
        ],
        remates: [],
    },
    carga_explosion: {
        nombre: 'Explota la carga', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 30, urgente: true,
        descripcion: 'Una caja peligrosa revienta.',
        datos: [
            'Eso era la carga peligrosa. Ya no lo es.',
            'La caja ha explotado. Le advertí de la fuga. Una vez. Con educación.',
            'Explosión en la bodega. El contrato también ha volado.',
        ],
        remates: [],
    },
    cadena_frio: {
        nombre: 'Cadena de frío rota', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 300,
        descripcion: 'La carga refrigerada sale de su temperatura.',
        datos: [
            'Los medicamentos se están calentando. Como la conversación que tendrá con el cliente.',
            'La carga refrigerada ha perdido el frío. Y valor, a cada minuto.',
            'Cadena de frío interrumpida. Llévela a un sitio fresco. Usted también podría ir.',
        ],
        remates: [],
    },
    contrato_aceptado: {
        nombre: 'Contrato aceptado', grupo: 'Carga y trabajo', prob: 0.5, probRemate: 0, esperaSeg: 120,
        descripcion: 'Se acepta un encargo.',
        datos: [
            'Nuevo encargo. Porque, al parecer, uno nunca es suficiente.',
            'Contrato aceptado. La humanidad depende de nosotros para mover cajas.',
            'Encargo registrado. Destino fijado. Dignidad, pendiente.',
            'Otro contrato. Intentemos cumplirlo con todas las cajas.',
            'Aceptado. Mi agenda estaba libre. La suya, al parecer, también.',
            'E1|Contrato registrado.',
        ],
        remates: [],
    },
    entrega: {
        nombre: 'Entrega completada', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0, esperaSeg: 30,
        descripcion: 'Se liquida un contrato entregado.',
        datos: [
            'Entrega completada. Somos ligeramente menos pobres.',
            'Mercancía entregada. El universo puede respirar tranquilo.',
            'Pago recibido. No se lo gaste todo en reparaciones. Aunque tendrá que hacerlo.',
            'Contrato cumplido. Una tarea sencilla. Finalmente.',
            'Entregado. El cliente parece satisfecho. Es la primera vez que lo veo.',
            'Cobrado. Lo anoto en la columna de las cosas que salieron bien.',
            'Entrega aceptada. Y con las cajas enteras, casi todas.',
            'Hecho. La humanidad sigue dependiendo de nosotros para mover cajas. Qué responsabilidad.',
            'E1|Entrega completada. Pago recibido.',
            'E3|Entrega número {entregas}. Casi parecemos profesionales.',
        ],
        remates: [],
    },
    viajeros_aplauso: {
        nombre: 'Aplausos de los viajeros', grupo: 'Viajeros', prob: 0.6, probRemate: 0, esperaSeg: 120,
        descripcion: 'Los viajeros aplauden un aterrizaje suave.',
        datos: [
            'Aplauden. No se acostumbre: la próxima vez puede que lo hagan de alivio.',
            'Una ovación. La gente aplaude cualquier cosa que no termine en llamas.',
            'Aterrizaje aplaudido. Lo anoto en su expediente, junto a los otros.',
            'Aplausos en cabina. Yo, por mi parte, me abstengo.',
            'E1|Aterrizaje suave. Los viajeros aplauden.',
        ],
        remates: [],
    },
    viajero_queja: {
        nombre: 'Un viajero lo pasa mal', grupo: 'Viajeros', prob: 0.5, probRemate: 0, esperaSeg: 90,
        descripcion: 'El confort de un viajero cae muy bajo.',
        datos: [
            'El pasajero del fondo pregunta si este es su primer día. Le dije que sí.',
            'Tenemos un viajero de un color que no figura en mi paleta.',
            'Recuerde que lleva personas. Las personas, a diferencia de las cajas, opinan.',
            'Le informo de que alguien ahí atrás está rezando. A usted no, supongo.',
            'Las bolsas de mareo están en el compartimento. Las vamos a necesitar.',
            'E1|Un viajero no se encuentra bien.',
        ],
        remates: [],
    },
    viajero_desvio: {
        nombre: 'Un viajero pide desviarse', grupo: 'Viajeros', prob: 0.7, probRemate: 0, esperaSeg: 60,
        descripcion: 'Un viajero pide cambiar de destino en pleno vuelo.',
        datos: [
            'Un viajero quiere cambiar de destino. Como si esto fuera un taxi. Ah, espere.',
            'Petición de desvío. Paga más. La decisión es suya; las quejas, también.',
            'Cambio de planes en la fila dos. Usted decide.',
            'E1|Un viajero solicita un desvío.',
        ],
        remates: [],
    },
    viajero_urgencia: {
        nombre: 'Urgencia médica a bordo', grupo: 'Viajeros', prob: 1, probRemate: 0, esperaSeg: 30,
        descripcion: 'Un viajero se pone mal y hay que llevarlo al dispensario más cercano.',
        datos: [
            'Tenemos un viajero en mal estado. El dispensario más cercano está marcado. Usted decide.',
            'Urgencia médica en cabina. Le recuerdo que las reseñas de los muertos no cuentan, pero las de sus familias sí.',
            'Alguien ahí atrás necesita un médico. Yo solo sé de motores.',
            'E1|Urgencia médica a bordo.',
        ],
        remates: [],
    },
    viajeros_rachas: {
        nombre: 'Rachas por delante', grupo: 'Viajeros', prob: 0.9, probRemate: 0, esperaSeg: 45,
        descripcion: 'El pronóstico ve rachas fuertes en el rumbo con viajeros a bordo: es el momento de anunciar.',
        datos: [
            'Rachas fuertes por delante. Si va a avisar al pasaje, ahora es cuando sirve.',
            'Turbulencia en el rumbo. Avise antes, no después: después solo es una disculpa.',
            'Se avecinan meneos. El pasaje agradecería saberlo. Bueno, agradecer es mucho decir.',
            'E1|Rachas fuertes en el rumbo.',
        ],
        remates: [],
    },
    viajeros_ventanilla: {
        nombre: 'Gente en la ventanilla', grupo: 'Viajeros', prob: 0.7, probRemate: 0, esperaSeg: 60,
        descripcion: 'Los turistas se juntan en un lado y la nave se ladea.',
        datos: [
            'Media cabina se ha pegado a una ventanilla. Por eso nos inclinamos. No es usted. Esta vez.',
            'Tenemos turistas en la ventanilla y un centro de masas en el sitio equivocado.',
            'La nave se ladea porque el pasaje se ha puesto todo en un lado. Puede pedirles que vuelvan a sus asientos.',
            'E1|Viajeros en la ventanilla. La nave se ladea.',
        ],
        remates: [],
    },
    viajeros_llegada: {
        nombre: 'Viajeros entregados', grupo: 'Viajeros', prob: 0.7, probRemate: 0, esperaSeg: 30,
        descripcion: 'Bajan los últimos viajeros de un encargo.',
        datos: [
            'Todos fuera. Algunos, incluso, de una pieza.',
            'Viajeros entregados. Revise las reseñas. O mejor no.',
            'Desembarco completo. La cabina vuelve a ser nuestra.',
            'Han bajado todos. Ninguno me ha dado las gracias. A mí, digo.',
            'E1|Viajeros entregados. Pago recibido.',
        ],
        remates: [],
    },
    contrato_fallido: {
        nombre: 'Contrato fallido', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 30,
        descripcion: 'Un contrato se da por perdido.',
        datos: [
            'Contrato fallido. Lo apunto junto a los otros.',
            'Hemos fallado el encargo. El cliente no volverá a llamar. Ni yo en su lugar.',
            'Contrato perdido. Veamos el lado bueno. Yo no lo encuentro.',
            'Encargo fallido. La reputación también se abolla.',
            'E3|Contratos fallidos: {fallidos}. Empiezo a pensar que es una estrategia.',
        ],
        remates: [],
    },
    contrato_abandonado: {
        nombre: 'Contrato abandonado', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 60,
        descripcion: 'El capitán abandona un encargo.',
        datos: [
            'Encargo abandonado. Una retirada estratégica, diremos.',
            'Contrato cancelado. Hay batallas que no merecen la pena. Y cajas.',
            'Abandonado. No le culpo. Bueno, un poco.',
        ],
        remates: [],
    },
    aduana: {
        nombre: 'Aduana sin licencia', grupo: 'Carga y trabajo', prob: 1, probRemate: 0, esperaSeg: 120,
        descripcion: 'Llevamos mercancía peligrosa sin licencia a la aduana.',
        datos: [
            'La aduana nos ha visto la mercancía peligrosa. Ahora la guardia también quiere vernos a nosotros.',
            'Sin licencia para esa carga. Le advierto que la guardia no acepta excusas. Ni sobornos baratos.',
            'Aduana: carga peligrosa no declarada. Qué descuido tan poco original.',
        ],
        remates: [],
    },
    bodega_llena: {
        nombre: 'Bodega llena', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0, esperaSeg: 180,
        descripcion: 'La minería se para porque no cabe más.',
        datos: [
            'Bodega llena. Incluso yo tengo límites. La bodega también.',
            'No cabe más mineral. Podría seguir disparando a la roca, pero sería por deporte.',
            'Bodega completa. Buen momento para vender. O para ampliarla.',
            'Estamos llenos. La nave pesa más. Usted no, se lo aseguro.',
        ],
        remates: [],
    },
    yacimiento_encontrado: {
        nombre: 'Yacimiento encontrado', grupo: 'Carga y trabajo', prob: 0.9, probRemate: 0.4, esperaSeg: 240,
        descripcion: 'Empieza a minar dentro de un yacimiento rico.',
        datos: [
            'Yacimiento rico bajo la nave. Los drones ya han salido. Ellos sí tienen entusiasmo.',
            'Veta concentrada detectada. Aquí la roca rinde el doble. El piloto, igual que siempre.',
            'Estamos sobre un yacimiento. Ha costado, pero lo hemos encontrado. Usted y yo, sobre todo yo.',
            'Mineral de alta concentración. Le recomiendo no contárselo a nadie. Sobre todo a los piratas.',
            'Firma mineral confirmada. Los drones trabajan. Usted puede seguir mirando, que también es un oficio.',
        ],
        remates: [
            'Podría acostumbrarme a esto.',
            'No se emocione. Es una roca.',
            'E3|Hacía tiempo que no teníamos suerte. Se la merecía.',
        ],
    },
    yacimiento_marino: {
        nombre: 'Yacimiento submarino', grupo: 'Carga y trabajo', prob: 0.9, probRemate: 0.4, esperaSeg: 240,
        descripcion: 'Empieza a minar un yacimiento bajo el mar, amarizada.',
        datos: [
            'Yacimiento submarino bajo el casco. Los drones van a mojarse. Les he dicho que es bueno para la piel.',
            'Firma mineral bajo el agua. Estamos minando el fondo del mar desde una nave espacial. Nadie diseñó esto así.',
            'Amarizados sobre un lecho rico. Si oye gorgoteos, son los drones. Probablemente.',
            'El fondo marino rinde. Los peces nos miran raro. Lo entiendo.',
            'Veta sumergida confirmada. Es la primera vez que perforo con olas. Quisiera que constara.',
        ],
        remates: [
            'No abra la escotilla.',
            'La sal es mala para los sensores. Lo apunto en su cuenta.',
            'E3|Buen ojo, capitán. Bajo el agua no lo encuentra cualquiera.',
        ],
    },
    repostando_mar: {
        nombre: 'Repostando en el mar', grupo: 'Carga y trabajo', prob: 0.7, probRemate: 0.35, esperaSeg: 300,
        descripcion: 'Empieza a repostar: amarizada o en rasante con el colector.',
        datos: [
            'Electrólisis en marcha. Convierto el mar en combustible. Usted convierte el combustible en ruido.',
            'Tomando agua. El depósito sube. El nivel del mar, apenas lo nota.',
            'Repostando del océano. Gratis. Le aviso porque no suele pasar nada gratis en esta nave.',
            'La toma traga agua y la parte en dos. Hidrógeno para nosotros, oxígeno para los peces. Reparto justo.',
            'Repostaje en curso. Si nota la nave más pesada, es el agua. Si no, también.',
        ],
        remates: [
            'No beba de la toma.',
            'E3|Buena idea pasar por aquí.',
        ],
    },
    deposito_lleno: {
        nombre: 'Depósito lleno', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0.3, esperaSeg: 120,
        descripcion: 'El depósito se ha llenado repostando en el mar.',
        datos: [
            'Depósito lleno. Ya puede despegar. O quedarse mirando las olas, que también le veo capaz.',
            'Combustible al máximo. Los saltos que quiera. Bueno, los que quepan.',
            'Lleno hasta arriba. El mar sigue ahí, por si le coge cariño.',
        ],
        remates: [
            'Cierro la toma.',
        ],
    },
    combustible_bajo: {
        nombre: 'Combustible bajo', grupo: 'Vuelo', prob: 1, probRemate: 0.4, esperaSeg: 180, urgente: true,
        descripcion: 'El depósito baja del 20 %.',
        datos: [
            'Combustible en reserva. Ni postcombustión ni muchos saltos. Un océano o una ciudad le vendrían bien.',
            'Queda poco en el depósito. Volar sigue siendo gratis. Presumir con el boost, no.',
            'Reserva de combustible. Le sugiero amarizar en el primer mar que vea. Hay muchos, no tiene excusa.',
        ],
        remates: [
            'No me mire así. Lo ha gastado usted.',
            'E3|Lo arreglamos en un momento, capitán.',
        ],
    },
    // ------------------------------------------------ gigantes gaseosos (gas.js)
    gas_entra: {
        nombre: 'Entra en las nubes', grupo: 'Vuelo', prob: 0.8, probRemate: 0.4, esperaSeg: 240,
        descripcion: 'Baja por debajo de la capa de nubes de un gigante gaseoso.',
        datos: [
            'Entramos en las nubes. A partir de aquí no hay suelo, solo más nubes y luego presión.',
            'Capa de nubes atravesada. La visibilidad acaba de despedirse.',
            'Dentro del gigante. Por debajo hay mucho gas y ningún sitio donde posarse.',
            'Estamos en las nubes. Todo lo que vea a partir de ahora es del mismo color.',
            'Descendemos en el gas. Le recuerdo que este planeta no tiene fondo amable.',
            'Bajo las nubes. El altímetro ya no sirve de mucho; la profundidad, sí.',
            'E3|Otra vez dentro de un gigante. A usted le gusta lo que no tiene suelo.',
        ],
        remates: [
            'Si se pierde, siga hacia arriba.',
            'Yo vigilo la presión. Usted, no se distraiga.',
            'Es más bonito visto desde fuera.',
            'E3|Esta vez intente salir con el mismo casco con el que entró.',
        ],
    },
    gas_recoge: {
        nombre: 'Recogiendo gas', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0.35, esperaSeg: 180,
        descripcion: 'El sifón empieza a llenar la bodega de hidrógeno.',
        datos: [
            'Sifón abierto. Entra hidrógeno. Barato, abundante y ligeramente explosivo.',
            'Recogiendo hidrógeno. La bodega se llena de lo más común del universo.',
            'El sifón traga. Hidrógeno a bordo. No fume.',
            'Hidrógeno en la bodega. Para pagar el viaje basta. Para presumir, no.',
            'Sorbiendo nubes. Una ocupación muy digna para una nave de carga.',
        ],
        remates: [
            'Más abajo hay cosas que valen más. Y que duelen más.',
            'Mantenga la velocidad baja o la toma se ahoga.',
            'E3|Usted y yo, recogiendo aire. Quién nos ha visto.',
        ],
    },
    gas_helio: {
        nombre: 'Helio-3', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.4, esperaSeg: 180,
        descripcion: 'El sifón saca helio-3: ya está por debajo de su profundidad.',
        datos: [
            'Helio tres en el sifón. Esto sí vale dinero. Y años luz.',
            'Entra helio tres. Los astilleros lo pagan bien. El motor de salto, también.',
            'Helio tres a bordo. Ahora la pregunta es si salimos con él.',
            'Hemos llegado al helio. Muy pocos bajan hasta aquí. Por buenas razones.',
            'Sifón en helio tres. Cada unidad nos acerca a la riqueza y a la presión.',
        ],
        remates: [
            'No se entretenga.',
            'Venderlo o quemarlo en un salto largo. Decida arriba, no aquí.',
            'E3|Esto es lo que yo llamo un buen día de trabajo. Mientras dure el casco.',
        ],
    },
    gas_presion: {
        nombre: 'Presión', grupo: 'Vuelo', prob: 1, probRemate: 0.3, esperaSeg: 45, urgente: true,
        descripcion: 'Baja más de lo que aguanta el casco: la presión empieza a dañar la nave.',
        datos: [
            'Presión por encima del límite. El blindaje está cediendo.',
            'Hemos pasado la profundidad segura. El casco lo está notando, y yo también.',
            'Aviso de presión. A esta profundidad la nave se encoge.',
            'La presión aprieta. Suba, o compre un casco que lo aguante.',
            'Profundidad excesiva. El escudo no sirve contra esto.',
        ],
        remates: [
            'Hacia arriba es por donde se sale.',
            'Le cuento los crujidos, si quiere.',
            'E3|Sé que el helio está aquí. El casco también lo sabe.',
        ],
    },
    gas_presion_critica: {
        nombre: 'Presión crítica', grupo: 'Vuelo', prob: 1, probRemate: 0.2, esperaSeg: 20, urgente: true,
        descripcion: 'La presión ha dejado el casco por debajo del cuarenta por ciento.',
        datos: [
            'Casco crítico por presión. Suba ya.',
            'La presión se está comiendo el casco. Ascienda ahora, capitán.',
            'Integridad estructural en mínimos. Si seguimos bajando, no subiremos.',
            'Casco al límite. Arriba. Ahora. Por favor.',
        ],
        remates: [
            'No es una sugerencia.',
            'E3|No me haga esto. Me estaba acostumbrando a usted.',
        ],
    },
    salto_helio: {
        nombre: 'Salto con helio', grupo: 'Vuelo', prob: 0.9, probRemate: 0.35, esperaSeg: 60,
        descripcion: 'Carga un salto largo inyectando helio-3 de la bodega.',
        datos: [
            'Inyectando helio tres en el motor de salto. Vamos a llegar más lejos de lo prudente.',
            'Salto largo. Quemamos helio tres. Espero que el destino lo merezca.',
            'Helio tres en la cámara. El motor de salto nunca había estado tan contento.',
            'Salto extendido en carga. Lo que no vendamos, lo quemamos. Así es la vida.',
        ],
        remates: [
            'Al otro lado no habrá nadie que nos remolque.',
            'E3|Lejos. Como a usted le gusta.',
        ],
    },
    salto_sin_helio: {
        nombre: 'Salto sin helio', grupo: 'Vuelo', prob: 1, probRemate: 0.3, esperaSeg: 30, urgente: true,
        descripcion: 'Pide un salto más allá del alcance normal sin helio-3 suficiente.',
        datos: [
            'Ese destino está fuera de alcance. Con helio tres en la bodega llegaríamos.',
            'Salto denegado. Para ir tan lejos hace falta helio tres, y no llevamos bastante.',
            'Demasiado lejos para el motor a secas. Busque un gigante gaseoso y baje a por helio.',
        ],
        remates: [
            'Las nubes de un gigante tienen lo que necesitamos. Y algo de presión de regalo.',
        ],
    },
    salto_sin_combustible: {
        nombre: 'Salto sin combustible', grupo: 'Vuelo', prob: 1, probRemate: 0.3, esperaSeg: 30, urgente: true,
        descripcion: 'Pide un salto galáctico sin combustible suficiente.',
        datos: [
            'No hay combustible para el salto. Hacen falta veinte unidades. La célula de emergencia las junta sola, despacio.',
            'Salto denegado: depósito insuficiente. Amarice en un mar y lo arreglamos en un minuto.',
            'Con esto no saltamos ni un charco. Reposte en el agua o en una ciudad.',
        ],
        remates: [
            'Yo esperaría. Pero yo no tengo prisa.',
        ],
    },
    salto_rumbo: {
        nombre: 'Rumbo de salto fijado', grupo: 'Vuelo', prob: 0.8, probRemate: 0.35, esperaSeg: 45,
        descripcion: 'Fija un destino en el mapa galáctico y el motor de salto empieza a cargar.',
        datos: [
            'Rumbo de salto fijado. Cargando el motor.',
            'Destino en la memoria. El motor de salto se está despertando.',
            'Motor de salto en carga. Le aviso cuando esté listo. No hace falta que mire.',
            'Rumbo fijado. Unos segundos de carga y es todo suyo.',
            'Carga iniciada. Procure que no nos disparen mientras tanto.',
            'E1|Motor de salto cargando.',
        ],
        remates: [
            'Si nos dan, se descarga. Ya lo sabe.',
            'La estrella de destino le saldrá marcada en el cristal.',
            'E3|Otra vez de viaje. Qué ilusión.',
        ],
    },
    salto_listo: {
        nombre: 'Motor de salto listo', grupo: 'Vuelo', prob: 1, probRemate: 0.4, esperaSeg: 20, urgente: true,
        descripcion: 'El motor de salto ha terminado de cargar y espera la palanca.',
        datos: [
            'Motor de salto listo. Morro a la estrella, velocidad, y tire de la palanca.',
            'Carga completa. Apunte a la estrella marcada, acelere y la palanca es suya.',
            'Listo para saltar. Alinee, gane velocidad y tire.',
            'Motor cargado. La estrella está marcada en el cristal. El resto es cosa suya.',
            'E1|Motor de salto listo.',
        ],
        remates: [
            'Despacio y de lado no saltamos. Lo digo por experiencia.',
            'Sin prisa. El universo no se va a ningún sitio. Casi todo él.',
            'E3|Cuando quiera. Yo ya estoy despidiéndome de este sistema.',
        ],
    },
    salto_desalineado: {
        nombre: 'Palanca de salto sin alinear', grupo: 'Vuelo', prob: 1, probRemate: 0.3, esperaSeg: 8, urgente: true,
        descripcion: 'Tira de la palanca de salto sin tener el morro hacia la estrella de destino.',
        datos: [
            'La palanca no entra. El morro no apunta a la estrella.',
            'Desalineados. Ponga la estrella en el centro del cristal.',
            'Así saltaríamos a ninguna parte. Alinee primero.',
            'Fuera del cono de salto. Corrija el rumbo.',
        ],
        remates: [
            'Es la que brilla. La marcada. Esa.',
            'E3|Saltar hacia un lado tiene nombre: accidente.',
        ],
    },
    salto_lenta: {
        nombre: 'Palanca de salto sin velocidad', grupo: 'Vuelo', prob: 1, probRemate: 0.3, esperaSeg: 8, urgente: true,
        descripcion: 'Tira de la palanca de salto sin la velocidad mínima hacia la estrella.',
        datos: [
            'Demasiado lentos para saltar. Acelere hacia la estrella.',
            'La palanca no entra sin velocidad. Más empuje.',
            'Con esta velocidad no saltamos ni un charco. Acelere.',
            'Falta velocidad hacia el destino. El motor no arranca parado.',
        ],
        remates: [
            'El crucero ayuda. Por algo existe.',
            'E3|Pise. No muerdo. Bueno, el motor un poco.',
        ],
    },
    pesca_empieza: {
        nombre: 'Pesca en marcha', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0.4, esperaSeg: 240,
        descripcion: 'La red empieza a sacar peces de un cardumen.',
        datos: [
            'Red en el agua. Entran peces. Esto no venía en el manual de una nave espacial, pero aquí estamos.',
            'Cardumen bajo el casco. La red trabaja. Los peces, menos contentos.',
            'Estamos pescando a cuarenta metros por segundo. Es lo más elegante que hemos hecho juntos.',
            'Captura en curso. La bodega va a oler a mar durante semanas. Gracias.',
            'Banco localizado y red abierta. Mantenga la altura. Si toca el agua, los peces nos pescan a nosotros.',
        ],
        remates: [
            'No les ponga nombre.',
            'E3|Buen pulso, capitán.',
        ],
    },
    banco_agotado: {
        nombre: 'Banco agotado', grupo: 'Carga y trabajo', prob: 0.9, probRemate: 0.3, esperaSeg: 60,
        descripcion: 'El cardumen donde pescaba se ha vaciado.',
        datos: [
            'Banco agotado. No queda ni uno. Volverán otros, más lejos y más desconfiados.',
            'Se acabó el cardumen. Los supervivientes, si los hay, contarán historias de usted.',
            'Red vacía. Este banco ya es historia. Busque otro con el escáner.',
        ],
        remates: [
            'Ecológicamente discutible.',
        ],
    },
    socorro_mar: {
        nombre: 'Socorro en el mar', grupo: 'Vuelo', prob: 0.8, probRemate: 0.4, esperaSeg: 300,
        descripcion: 'Se hunde un barco en un planeta del sistema y hay náufragos.',
        datos: [
            'Llamada de socorro marítima. Hay gente en el agua. Pagan por traerla viva. También es lo correcto, pero sobre todo pagan.',
            'Naufragio en el sistema. Si vamos, conviene darse prisa: el agua no espera y los demás pilotos tampoco.',
            'Mayday en un planeta oceánico. Náufragos. Le recuerdo que tenemos seis literas y ninguna excusa.',
        ],
        remates: [
            'Usted decide. Yo ya he calculado la ruta.',
            'E3|Vamos, capitán. Para esto estamos.',
        ],
    },
    naufrago_a_bordo: {
        nombre: 'Náufrago a bordo', grupo: 'Carga y trabajo', prob: 0.9, probRemate: 0.4, esperaSeg: 20,
        descripcion: 'Sube a bordo un náufrago rescatado.',
        datos: [
            'Náufrago a bordo. Empapado, temblando y diciendo que nos quiere. Lo he puesto en una litera.',
            'Otro superviviente rescatado. Le he dado una manta. La suya, capitán.',
            'Rescatado. Pregunta si siempre pilotamos así. Le he dicho que hoy vamos despacio.',
            'Persona recuperada del agua. Gotea sobre la moqueta. Lo apunto como daño colateral.',
        ],
        remates: [
            'Llévelos a una ciudad: allí pagan.',
            'E3|Buen trabajo. De verdad.',
        ],
    },
    rescate_pagado: {
        nombre: 'Rescate pagado', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.3, esperaSeg: 30,
        descripcion: 'Entrega náufragos en una ciudad y cobra.',
        datos: [
            'Náufragos entregados. La ciudad paga y nos da las gracias. Lo de las gracias no se puede gastar, pero queda bien.',
            'Rescate cobrado. Han bajado todos por la rampa sin caerse. Es el mayor logro de la tarde.',
            'Entregados sanos y salvos. Nuestra reputación sube. Disfrútelo, no suele pasar.',
        ],
        remates: [
            'E3|Hoy hemos sido de los buenos.',
        ],
    },
    senal_detectada: {
        nombre: 'Señal detectada', grupo: 'Exploración', prob: 0.6, probRemate: 0.35, esperaSeg: 90,
        descripcion: 'El radar capta la señal de un hito cercano (restos, antenas, ruinas antiguas...) sin saber aún qué es.',
        datos: [
            'Capto {firma} a unos {km} kilómetros. Podría ser algo. Podría ser una nevera. Las dos cosas me interesan.',
            '{firma} en el radar, a {km} kilómetros. No sé qué es. Esa es exactamente la gracia.',
            'Tenemos {firma}, {km} kilómetros. Si le pica la curiosidad, el escáner está en la R.',
            'Algo ahí fuera, a {km} kilómetros: {firma}. No digo que vayamos. Digo que yo iría.',
            'Radar: {firma}. Distancia: {km} kilómetros. Mi opinión: desviarse un poco no ha matado a nadie. Casi nunca.',
            '{firma}, a {km} kilómetros. En este planeta no hay nada por casualidad. Bueno, casi todo es por casualidad. Pero esto huele a algo.',
            'Capto una señal en el radar. Podría ser algo. Podría ser una nevera. Las dos cosas me interesan.',
            'Hay una señal ahí fuera. No sé qué es, y esa es exactamente la gracia.',
            'Tenemos una señal cerca. Si le pica la curiosidad, el escáner está en la R.',
            'Algo emite ahí fuera. No digo que vayamos. Digo que yo iría.',
            'Señal en el radar. Mi opinión: desviarse un poco no ha matado a nadie. Casi nunca.',
        ],
        remates: [
            'Usted decide. Como siempre. Por desgracia.',
            'Lo apunto, por si luego se arrepiente.',
            'Pulse R y le digo qué es. O no pulse nada y nos quedamos con la duda.',
        ],
    },
    senal_identificada: {
        nombre: 'Señal identificada', grupo: 'Exploración', prob: 0.8, probRemate: 0.3, esperaSeg: 25,
        descripcion: 'El escáner [R] identifica la señal de un hito cercano: ya se sabe qué es y cómo se llama.',
        datos: [
            'Identificado: {nombre}. Le marco el rumbo. Lo de ir ya es cosa suya.',
            'La señal es {nombre}. Suena mejor de lo que seguramente es.',
            '{nombre}. Ni idea de qué pasó ahí, pero alguien dejó algo. Siempre dejan algo.',
            'Escáner: {nombre}. Lo he buscado en los registros y no sale. Eso es o muy bueno o muy malo.',
            'Es {nombre}. Si encontramos algo, la mitad es mía. Moralmente.',
            'Señal identificada. Le marco el rumbo. Lo de ir ya es cosa suya.',
            'Ya sé lo que es. Suena mejor de lo que seguramente es.',
            'Identificado. Ni idea de qué pasó ahí, pero alguien dejó algo. Siempre dejan algo.',
            'Lo he buscado en los registros y no sale. Eso es o muy bueno o muy malo.',
            'Escáner completo. Si encontramos algo, la mitad es mía. Moralmente.',
        ],
        remates: [
            'Aterrice en llano, por favor.',
            'Y llévese el traje, que nunca se sabe.',
        ],
    },
    hito_descubierto: {
        nombre: 'Hito registrado', grupo: 'Exploración', prob: 0.9, probRemate: 0.35, esperaSeg: 20,
        descripcion: 'El piloto llega a un hito y lo registra: cobra los créditos de exploración y se desbloquea su bitácora.',
        datos: [
            '{nombre}, registrado. {creditos} créditos por mirar. Ojalá todos los trabajos fueran así.',
            'Registro hecho: {nombre}. Acaban de pagarnos {creditos} créditos por hacer turismo.',
            '{nombre} queda en el cuaderno. Y {creditos} créditos en la cuenta. Me gusta este planeta.',
            'Bitácora actualizada: {nombre}. {creditos} créditos. Hay gente que paga por esto, y nosotros cobramos.',
            'Hemos llegado a {nombre}. {creditos} créditos. Si mira bien, igual queda algo que llevarse a pie.',
            'Registrado. Nos pagan por mirar. Ojalá todos los trabajos fueran así.',
            'Registro hecho. Acaban de pagarnos por hacer turismo, y no pienso devolverlo.',
            'Queda en el cuaderno, y el pago en la cuenta. Me gusta este planeta.',
            'Bitácora actualizada y créditos cobrados. Hay gente que paga por esto, y nosotros cobramos.',
            'Hemos llegado y queda registrado. Si mira bien, igual hay algo que llevarse a pie.',
        ],
        remates: [
            'Lea la bitácora. Hay cosas raras.',
            'Si baja, no toque nada que brille. Bueno, tóquelo, pero no me lo cuente.',
            'Próxima parada: cualquier otra cosa que pite.',
        ],
    },
    hito_botin: {
        nombre: 'Botín de un hito', grupo: 'Exploración', prob: 0.7, probRemate: 0.3, esperaSeg: 30,
        descripcion: 'Recoge a pie lo que había en un hito (chatarra, piezas, datos, reliquias...).',
        datos: [
            'Algo útil entre los restos. Técnicamente es arqueología. A efectos fiscales, chatarra.',
            'Lo que estaba ahí tirado ahora está en su mochila. Así funciona la economía.',
            'Botín guardado. El dueño anterior no va a quejarse. Probablemente.',
            'Recogido. Volveré a mirar dentro de unos días: estas cosas, misteriosamente, se reponen.',
            'Más peso en la mochila. Yo no lo cargo, así que me parece estupendo.',
        ],
        remates: [
            'Lávese las manos.',
            'Ni una palabra a la aduana.',
        ],
    },
    pecio_registrado: {
        nombre: 'Pecio registrado', grupo: 'Carga y trabajo', prob: 0.7, probRemate: 0.35, esperaSeg: 40,
        descripcion: 'Saca botín de un punto de un pecio encallado.',
        datos: [
            'Algo útil en el pecio. Técnicamente es saqueo. Legalmente, salvamento. Me quedo con la palabra legal.',
            'Botín recuperado del casco. Está mojado. Se secará.',
            'El pecio sigue dando. Quedan más bodegas, si no le importa nadar.',
        ],
        remates: [
            'No toque los cables.',
        ],
    },
    contenedor_robado: {
        nombre: 'Contenedor robado', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.4, esperaSeg: 30,
        descripcion: 'Alguien recoge el contenedor con la carga que perdió al morir y su GPS se apaga.',
        datos: [
            'El GPS del contenedor se ha apagado. Alguien se lo ha llevado. Con nuestra carga dentro. Y sin la clave, que es lo único que nos consuela.',
            'Han recogido nuestro contenedor. La señal se ha ido. Si quiere recuperarlo, tocará hablar. O pagar. O las dos cosas.',
            'Contenedor robado. No pueden abrirlo sin la clave, pero tampoco nosotros podemos verlo. Empate técnico.',
            'Se han llevado el contenedor. Mi consejo es negociar. Mi otro consejo es no volver a morir con la bodega llena.',
        ],
        remates: [
            'La clave sigue siendo nuestra. Algo es algo.',
            'E3|Esto se arregla por el chat. O con los cañones.',
        ],
    },
    escolta_cumplida: {
        nombre: 'Escolta cumplida', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.35, esperaSeg: 60,
        descripcion: 'Una escolta entre pilotos llega a su destino y se cobra.',
        datos: [
            'Escolta cumplida. Nadie ha muerto, la carga ha llegado y el dinero ha cambiado de manos. Así da gusto.',
            'Llegada sin bajas. La escolta se ha ganado el sueldo. O ha tenido suerte; desde aquí no se distingue.',
            'Hemos llegado juntos. Es lo más parecido a la amistad que se ve por aquí.',
        ],
        remates: [
            'E3|Buen trabajo de equipo.',
            'Repetiría. Con más pago.',
        ],
    },
    desguace_coop: {
        nombre: 'Desguace a dos', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0.35, esperaSeg: 40,
        descripcion: 'Suelta con otro piloto una sección de un carguero partido.',
        datos: [
            'Sección suelta. Hacía falta otro par de manos y, por una vez, había alguien.',
            'Desguace completado en esta sección. El botín se reparte. Las quemaduras, cada uno las suyas.',
            'La sección ha cedido. Uno corta, otro sujeta. Si sale mal, se acusan mutuamente. Ha salido bien.',
        ],
        remates: [
            'Trabajo en equipo. Qué cosa más rara.',
        ],
    },
    convoy_aceptado: {
        nombre: 'Convoy aceptado', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.4, esperaSeg: 60,
        descripcion: 'El escuadrón acepta un contrato de convoy, o uno de escuadrón.',
        datos: [
            'Contrato de escuadrón aceptado. Las cajas se reparten entre las bodegas. Las culpas, si las hay, también.',
            'Convoy en marcha. Muchas cajas, varias naves y un solo pago. Recuerde que el reparto lo decide el líder.',
            'Aceptado para el escuadrón. Por una vez no cargamos solos con todo. Literalmente.',
        ],
        remates: [
            'E3|Que no se quede nadie atrás.',
        ],
    },
    alijo_encontrado: {
        nombre: 'Alijo encontrado', grupo: 'Carga y trabajo', prob: 1, probRemate: 0.4, esperaSeg: 60,
        descripcion: 'Abre un alijo de contrabando escondido en la costa.',
        datos: [
            'Alijo de contrabando abierto. Ahora es nuestro. Bueno, ahora es suyo; yo no estaba aquí.',
            'Contrabando recuperado. Si aparece alguien preguntando, somos turistas.',
            'Escondite encontrado. Había células de combustible. Los contrabandistas también saben lo que vale un salto.',
        ],
        remates: [
            'Yo no he visto nada.',
            'E3|Buen ojo con el escáner.',
        ],
    },
    yacimiento_agotado: {
        nombre: 'Yacimiento agotado', grupo: 'Carga y trabajo', prob: 0.9, probRemate: 0.3, esperaSeg: 60,
        descripcion: 'El yacimiento donde minaba se ha vaciado.',
        datos: [
            'Yacimiento agotado. Ya no queda nada que merezca la pena. Aparecerá otro en algún lugar del planeta.',
            'Se acabó la veta. Seguimos picando suelo corriente, que rinde lo que rinde.',
            'Hemos vaciado el yacimiento. El planeta tardará en perdonárnoslo. Habrá que buscar otro.',
            'Veta terminada. Los drones vuelven con las manos casi vacías. Si tuvieran manos.',
        ],
        remates: [
            'Toca volver a escuchar pitidos.',
            'El visor térmico está para algo, se lo recuerdo.',
        ],
    },
    condensador: {
        nombre: 'Condensador agotado', grupo: 'Carga y trabajo', prob: 0.7, probRemate: 0, esperaSeg: 180,
        descripcion: 'La minería se para por falta de condensador.',
        datos: [
            'Condensador agotado. El láser necesita un descanso. Lo entiendo perfectamente.',
            'Sin energía para el láser. Espere un poco. Es una virtud, dicen.',
            'Condensador en reserva. La roca puede esperar. Nosotros también.',
        ],
        remates: [],
    },
    venta: {
        nombre: 'Venta de mineral', grupo: 'Carga y trabajo', prob: 0.5, probRemate: 0, esperaSeg: 120,
        descripcion: 'Vende mineral en una ciudad.',
        datos: [
            'Venta cerrada. Seguimos siendo pobres, pero con más estilo.',
            'Mineral vendido. {creditos} créditos. La roca ha cumplido su destino.',
            'Vendido. No es una fortuna, pero es nuestra.',
            'Transacción completada. El mercado le agradece la visita.',
        ],
        remates: [],
    },
    reparacion: {
        nombre: 'Reparación', grupo: 'Carga y trabajo', prob: 0.8, probRemate: 0, esperaSeg: 120,
        descripcion: 'Repara la nave en una ciudad.',
        datos: [
            'Casco reparado. Como nuevo. Bueno, como antes.',
            'Reparaciones completadas. Hasta la próxima, que no tardará.',
            'Nave reparada. Le ruego que no lo tome como una invitación.',
            'Arreglado. La factura también es de las que duelen.',
        ],
        remates: [],
    },

    // ------------------------------------------------------------ guia del novato
    // Los dice novato.js con IANave.guia: siempre (salvo silenciada), sin
    // espera ni dado. El recuadro de la guia trae las teclas; aqui va la voz.
    guia_bienvenida: {
        nombre: 'Guía: bienvenida', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'La primera vez que entra una cuenta nueva.',
        datos: [
            'Bienvenido a bordo, capitán. Soy la inteligencia de la nave. Le acompañaré en su primer día. Empiece por sentarse a los mandos, si es tan amable.',
            'Capitán nuevo, nave nueva. Qué emoción. Le iré diciendo qué hacer. Lo primero, el asiento del piloto: está delante de usted.',
        ],
        remates: [],
    },
    guia_mandos: {
        nombre: 'Guía: a los mandos', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 1: sentarse a los mandos.',
        datos: [
            'Siéntese a los mandos, capitán. La nave no se pilota desde el pasillo.',
            'El asiento del piloto le espera. Acérquese y pulse la tecla de usar.',
        ],
        remates: [],
    },
    guia_primer_vuelo: {
        nombre: 'Guía: despegar', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 2: echar a volar (si está posada, encender motores y despegar).',
        datos: [
            'Bien sentado. Ahora acelere, despacio, que la estación es de otros. Si estamos posados, primero el interruptor de los motores.',
            'Empuje hacia delante, capitán. Lo demás ya lo iremos arreglando.',
        ],
        remates: [],
    },
    guia_escaner: {
        nombre: 'Guía: escanear', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 3: usar el escáner de largo alcance.',
        datos: [
            'Volamos. Ahora use el escáner de largo alcance: verá todo lo que hay en el sistema.',
            'Antes de ir a ninguna parte, escanee. Es más barato que perderse.',
        ],
        remates: [],
    },
    guia_primer_mineral: {
        nombre: 'Guía: minar', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 4: minar un asteroide o un yacimiento.',
        datos: [
            'Baje a un planeta, pósese en una montaña y encienda el láser minero. Es como la jardinería, pero con rocas.',
            'Toca ganarse la vida, capitán. Un monte, un desierto o un asteroide, si lo hay. Fíjelo y mine. Los drones hacen el resto.',
        ],
        remates: [],
    },
    guia_primera_caja: {
        nombre: 'Guía: refinar', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 5: refinar una caja en la bodega.',
        datos: [
            'Ya tenemos mineral. Bájese a la bodega y refínelo en cajas. Valen más, y yo dejo de oírlo rodar.',
            'Con cinco unidades, la refinería de la bodega hace una caja. Vaya a verla, es muy ruidosa.',
        ],
        remates: [],
    },
    guia_primera_venta: {
        nombre: 'Guía: vender', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 6: vender en el mercado de una ciudad.',
        datos: [
            'Hora de cobrar. Baje a un planeta, pida pista a la torre y venda en el mercado de la ciudad.',
            'Las rocas no pagan el combustible. Las ciudades sí. Busque una y venda.',
        ],
        remates: [],
    },
    guia_primera_casa: {
        nombre: 'Guía: casa', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Paso 7: reclamar una casa.',
        datos: [
            'Último paso, capitán. Busque un sitio bonito, salga por la rampa y reclame una parcela. Allí tendrá almacén y taller.',
            'Si le llega el dinero, cómprese una casa. Si no, otro viaje de mineral. Le recomiendo vistas. A mí me da igual, yo vivo aquí.',
        ],
        remates: [],
    },
    guia_fin: {
        nombre: 'Guía: terminada', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Al completar los siete pasos del primer día.',
        datos: [
            'Primer día completado. Le he ingresado un premio. A partir de aquí, el universo es suyo. Y la factura de reparaciones también.',
            'Eso es todo lo básico, capitán. Lo ha hecho mejor de lo que esperaba. No se lo tome como un cumplido.',
        ],
        remates: [],
    },
    aviso_atmosfera: {
        nombre: 'Aviso: primera atmósfera', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Un novato entra por primera vez en una atmósfera.',
        datos: [
            'Atmósfera, capitán. Aquí hay gravedad y suelo. Le aconsejo no conocerlos de golpe.',
            'Entramos en la atmósfera. Nivele la nave y pósese con calma. Para la ciudad, pida pista a la torre.',
        ],
        remates: [],
    },
    aviso_mar: {
        nombre: 'Aviso: primer mar', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Un novato vuela por primera vez sobre el mar.',
        datos: [
            'Debajo hay mar. Si se posa en él, flotamos y relleno el depósito gratis. Y no, no nos hundimos.',
            'Agua. Si amarizamos, convierto el mar en combustible. Es lo más útil que hago, y nadie me lo agradece.',
        ],
        remates: [],
    },
    aviso_gaseoso: {
        nombre: 'Aviso: primer gigante gaseoso', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Un novato llega por primera vez a un gigante gaseoso.',
        datos: [
            'Un gigante gaseoso. No tiene suelo, capitán. Por favor, no lo busque.',
            'Gas por todas partes. Con un sifón se recoge; sin él, solo se mira. Y cuidado con la presión.',
        ],
        remates: [],
    },
    aviso_a_pie: {
        nombre: 'Aviso: primera vez a pie', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Un novato se baja por primera vez en un planeta.',
        datos: [
            'Está a pie en un planeta. Aquí mismo podría reclamar una casa. O sacar la moto, que cansa menos.',
            'Tierra firme. Si le gusta el sitio, puede quedárselo: reclame la parcela.',
        ],
        remates: [],
    },
    aviso_plano: {
        nombre: 'Aviso: primer plano', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Un novato encuentra su primer plano del taller.',
        datos: [
            'Lleva un plano en la mochila. Úselo y lo aprenderá. Luego, a fabricar en el taller de casa.',
            'Un plano, capitán. Es una receta. Le sugiero aprenderla antes de venderla.',
        ],
        remates: [],
    },
    aviso_proteccion_fin: {
        nombre: 'Aviso: fin de la protección', grupo: 'Guía del novato', prob: 1, probRemate: 0, esperaSeg: 0,
        descripcion: 'Se acaban las horas de novato: ya no conserva la carga al morir.',
        datos: [
            'Capitán, ya no es usted nuevo. A partir de ahora, si nos derriban, la carga se queda donde caigamos. Le echaré de menos, a la protección.',
            'Se acabó el periodo de gracia. Los piratas ya no le distinguen de los demás. Yo tampoco.',
        ],
        remates: [],
    },
};


const PREFIJO = /^E([123]{1,3})\|\s*/;

/** Una frase guardada ("E3|texto") a {texto, etapas:Set}. Sin marca: `porDefecto`. */
function lee(linea, porDefecto) {
    const s = String(linea || '').trim();
    const m = PREFIJO.exec(s);
    if (!m) return { texto: s, etapas: new Set(porDefecto) };
    return { texto: s.slice(m[0].length).trim(), etapas: new Set(m[1].split('').map(Number)) };
}

/** Los huecos {x} de una frase. */
function huecos(texto) {
    const out = [];
    String(texto).replace(/\{(\w+)\}/g, (m, k) => { out.push(k); return m; });
    return out;
}


/**
 * Pone en forma lo que venga de data/ia_nave/frases.json: lo edita una
 * persona desde un formulario. Los momentos que no esten, de fabrica; los
 * que no existan en fabrica, fuera (el servidor no sabria cuando decirlos).
 */
function normaliza(bruto) {
    const b = bruto && typeof bruto === 'object' ? bruto : {};
    const num = (v, def, min, max) => {
        const n = Number(v);
        return v !== undefined && v !== null && v !== '' && isFinite(n) ? Math.min(max, Math.max(min, n)) : def;
    };
    const lista = (v, def) => (Array.isArray(v) ? v : def)
        .map((x) => String(x || '').replace(/\s+/g, ' ').trim()).filter((x) => x.length > 0 && x.length <= 400).slice(0, 300);
    const out = {};
    for (const [id, d] of Object.entries(MOMENTOS)) {
        const m = b[id] && typeof b[id] === 'object' ? b[id] : {};
        out[id] = {
            nombre: d.nombre, grupo: d.grupo, descripcion: d.descripcion || '', urgente: !!d.urgente,
            activo: m.activo === undefined ? true : !!m.activo,
            prob: num(m.prob, d.prob, 0, 1),
            probRemate: num(m.probRemate, d.probRemate, 0, 1),
            esperaSeg: num(m.esperaSeg, d.esperaSeg, 0, 86400),
            datos: lista(m.datos, d.datos),
            remates: lista(m.remates, d.remates),
        };
    }
    return out;
}


/**
 * Todas las piezas que salen siempre igual (sin huecos), para grabarlas
 * de antemano. Primero los momentos mas frecuentes, por turnos, para que
 * desde el principio haya variedad donde mas se nota.
 */
const ORDEN_PREGRABADO = ['despegue', 'aterrizaje', 'ataque', 'misil_entrante', 'escudo', 'curvatura',
    'casco', 'casco_critico', 'aterrizaje_brusco', 'carga_cargada', 'entrega', 'carga_golpe', 'bienvenida'];

function fijas(frases) {
    const ids = ORDEN_PREGRABADO.filter((id) => frases[id])
        .concat(Object.keys(frases).filter((id) => !ORDEN_PREGRABADO.includes(id)));
    const grupos = ids.map((id) => frases[id].datos.concat(frases[id].remates)
        .map((l) => lee(l, [1]).texto).filter((t) => t && huecos(t).length === 0));
    const out = [];
    const vistas = new Set();
    for (let i = 0; i < Math.max(0, ...grupos.map((g) => g.length)); i++) {
        for (const g of grupos) {
            if (i < g.length && !vistas.has(g[i])) { vistas.add(g[i]); out.push(g[i]); }
        }
    }
    return out;
}


module.exports = { MOMENTOS, normaliza, lee, huecos, fijas, PREFIJO };
