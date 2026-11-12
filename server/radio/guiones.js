/**
 * ============================================================
 *  RADIO: LO QUE DICE EL LOCUTOR
 *
 *  EL PERSONAJE. Un locutor profesional, educado, sereno e imperturbable,
 *  con un humor seco e ironico: cuenta todo como si fuera perfectamente
 *  normal, aunque el mundo se este desmoronando. Registro formal ("les
 *  informamos", "se ruega"), frases cortas, ninguna exclamacion. La
 *  ironia sale del contraste entre la calma y lo que cuenta, y del remate
 *  seco; nunca se rie del piloto. Todo texto nuevo tiene que sonar asi.
 *
 *  Mismo sistema que las noticias del director (server/director.js): cada
 *  locucion se compone de piezas con varias variantes, y las piezas usadas
 *  hace poco se evitan. Los huecos {asi} se rellenan con datos del mundo.
 *
 *  PARA LA VOZ. F5-TTS lee lo que se le da tal cual, asi que aqui no hay
 *  cifras: la hora va en palabras y las cantidades en expresiones ("mas de
 *  la mitad"), que ademas le pegan mas al personaje que un numero exacto.
 * ============================================================
 */

const Eventos = require('../eventos.js');
const { pieza, rellena, conArticulo } = require('../director.js');

const MEMORIA = 80;


// ------------------------------------------------------------
//  Piezas
// ------------------------------------------------------------

const ENTRADILLAS = [
    'Interrumpimos la programación de {emisora} para informarles de lo siguiente.',
    'Última hora en {emisora}.',
    'Les habla {emisora}, con una noticia que acaba de llegar a la redacción.',
    'Disculpen la interrupción. Tenemos novedades.',
    'Una pausa en la música, si me lo permiten. El mundo, como de costumbre, no descansa.',
    'Atención, estimados pilotos. Esto acaba de ocurrir.',
];

const REMATES_NOTICIA = [
    'Les mantendremos informados.',
    'Seguiremos atentos, desde la comodidad de nuestro estudio.',
    'Más información, en cuanto alguien sobreviva para contarla.',
    'Volvemos con la música.',
    'Eso es todo por ahora. Conduzcan con prudencia, o al menos con estilo.',
    'Les iremos contando.',
];

const AVISO = [
    'Comunicado de la administración de la red estelar. {texto}',
    'Leemos un comunicado oficial, tal y como nos ha llegado. {texto}',
    'Nos piden que transmitamos lo siguiente. {texto}',
];

const RECORDATORIOS = {
    batalla: [
        'Un recordatorio amable: el combate sobre {ciudad} continúa. Se ruega a los pilotos que no tengan especial interés en convertirse en chatarra que elijan otra ruta.',
        'Les recordamos que en {ciudad} {a} y {b} siguen sin ponerse de acuerdo. El tráfico sigue cortado, y el paisaje, algo más metálico que de costumbre.',
        'Si tenían pensado pasar por {ciudad}, quizá prefieran pensarlo de nuevo. La batalla sigue en curso.',
        'Continúan los disparos sobre {ciudad}. Los restos que caen llevan {recurso}, para quien tenga más valor que sentido común.',
    ],
    patrulla: [
        'Recordamos que una patrulla pirata sigue rondando {ciudad}. Disparan a todo lo que se mueve, lo cual, al menos, es un criterio claro.',
        'Los piratas continúan instalados sobre {ciudad}. Se recomienda ir armado, o no ir.',
        'Un recordatorio para los pilotos que operan cerca de {ciudad}: la zona sigue ocupada por piratas. La guardia, por su parte, sigue ocupada en otra cosa.',
    ],
    escasez: [
        'En {ciudad} siguen buscando {recurso}. Todavía falta {cuanto} de lo que necesitan, y pagan en consecuencia.',
        'Recordamos que {ciudad} continúa sin {recurso}. Una bodega llena podría resolverles el día. Y a ustedes, el mes.',
        'La escasez de {recurso} en {ciudad} sigue ahí. Falta {cuanto}. Los precios, como era de esperar, no han bajado solos.',
    ],
    descubrimiento: [
        'La veta de {recurso} junto a {ciudad} sigue abierta. Queda {cuanto}, para quien llegue antes que los demás.',
        'Recordamos que cerca de {ciudad} hay {recurso} a la deriva. Queda {cuanto}. Los cargueros civiles no esperan a nadie.',
        'Sigue habiendo rocas con {recurso} junto a {ciudad}. Queda {cuanto}. La geología, por una vez, colabora.',
    ],
    convoy: [
        'El convoy sigue descargando {recurso} en {ciudad}. Buen momento para comprar. Para vender, ninguno.',
        'Recordamos que en {ciudad} sobra {recurso} mientras dure la descarga. La abundancia, como todo, es pasajera.',
    ],
    socorro: [
        'La nave a la deriva cerca de {ciudad} sigue emitiendo su señal. Lleva {recurso} y poca paciencia.',
        'Continúa la señal de socorro junto a {ciudad}. Quien acuda primero se llevará la carga y, con suerte, las gracias.',
    ],
    derelicto: [
        'La estación abandonada cerca de {ciudad} sigue ahí, esperando visitas. Sus bodegas, al parecer, también.',
        'Recordamos que hay una estación a la deriva junto a {ciudad}. Nadie contesta a bordo, lo cual rara vez es buena señal.',
    ],
};

const CIERRES = {
    batalla_gana: [
        'La batalla sobre {ciudad} ha concluido. Ganaron {ganador}. Los restos quedan a disposición de quien no tenga reparos.',
        'Termina el combate en {ciudad}, con victoria de {ganador}. El tráfico se reanuda, con más cuidado que antes.',
        'Nos confirman que {ganador} se han impuesto sobre {ciudad}. Los perdedores no han querido hacer declaraciones.',
    ],
    batalla_fin: [
        'Los combates sobre {ciudad} han cesado. Nadie se atribuye la victoria, lo cual suele querer decir que nadie la tuvo.',
    ],
    patrulla: [
        'La patrulla pirata ha abandonado {ciudad}. El espacio vuelve a ser tan seguro como lo era antes, que tampoco era mucho.',
        'Los piratas se han retirado de {ciudad}. Desconocemos adónde. Esperamos no tener que averiguarlo.',
    ],
    descubrimiento: [
        'La veta de {recurso} junto a {ciudad} se ha agotado. Lo que había, ya tiene dueño.',
        'No queda {recurso} en las rocas de {ciudad}. Quien llegó a tiempo, enhorabuena. Quien no, habrá otras.',
    ],
    escasez: [
        '{ciudad} ya tiene su {recurso}. Gracias a los pilotos que lo llevaron. El resto puede seguir con lo suyo.',
        'Se da por resuelta la escasez de {recurso} en {ciudad}. Los precios vuelven, despacio, a la normalidad.',
    ],
    socorro: [
        'La señal de socorro cerca de {ciudad} se ha apagado. Preferimos no especular sobre el motivo.',
    ],
};

const IDENTIFICACION = [
    'Están escuchando {emisora}. Música y noticias para quienes viajan entre las estrellas, y para quienes no tienen más remedio.',
    '{emisora}. Transmitiendo a todos los sistemas, lo quieran o no.',
    'Siguen con nosotros en {emisora}. Les agradecemos la compañía. Aquí fuera escasea.',
    'Esto es {emisora}, la voz serena de un universo que no lo es tanto.',
    'Sintonizan {emisora}. Si no era su intención, les rogamos que se queden de todos modos. No hay mucho más en el dial.',
    '{emisora}. Desde algún lugar entre dos sistemas, para todos ustedes.',
    'Les acompaña {emisora}. Música, noticias y la agradable sensación de que alguien sigue al mando.',
    'Esto es {emisora}. Si nos oyen con interferencias, piensen que podría ser peor. Podrían no oírnos.',
    '{emisora}, la emisora de la red estelar. La única, lo que simplifica mucho la competencia.',
    'Continúan en la frecuencia de {emisora}. Gracias por no cambiar de emisora. Tampoco tenían adónde.',
    'Aquí {emisora}. Emitimos las veinticuatro horas, porque en el espacio nadie ha sabido nunca cuándo es de noche.',
    '{emisora}. Acompañando a los pilotos desde que hay pilotos, y a los náufragos desde algo antes.',
    'Están ustedes en {emisora}. Pónganse cómodos, dentro de lo que permite una cabina.',
    'Les habla {emisora}. Hoy, como todos los días, intentaremos que el vacío suene un poco menos vacío.',
    'Esto es {emisora}. Nuestra señal llega a todos los sistemas. Nuestro sueldo, no tanto.',
    '{emisora}, en antena. Cualquier parecido de esta programación con la realidad es responsabilidad de la realidad.',
    'Sigue en antena {emisora}. Si alguien nos escucha desde una cápsula de escape, un saludo muy especial.',
    'Esto es {emisora}. Informamos con calma, porque con prisa las malas noticias no mejoran.',
    'Sintonizan {emisora}. Una voz amiga en la oscuridad. O, al menos, una voz.',
    '{emisora}. Transmitimos desde el mismo estudio de siempre, que es de lo poco que no ha cambiado de sitio.',
];

const HORA = [
    '{Son} {hora}, hora de la red estelar. Todo sigue en orden, dentro de lo que cabe.',
    'En la red estelar {son} {hora}. Si llegan tarde a algo, ya no es culpa nuestra.',
    '{Son} {hora} en la red estelar. Buen momento para revisar el combustible. O para no hacerlo y confiar en la suerte.',
    '{Son} {hora}. En la Tierra, a esta hora, habría sido la hora de algo. Ya no recuerdo de qué, pero era agradable.',
    'Les damos la hora: {son} {hora} en la red estelar. Ajusten sus relojes, o ignórenlos, como prefieran.',
    '{Son} {hora}, hora de la red estelar. El universo sigue en expansión y nosotros, en antena.',
    'Para quienes lleven la cuenta, {son} {hora}. Para quienes no, también.',
    'En la red estelar {son} {hora}. Hora oficial, aunque el sol más cercano opine otra cosa.',
    '{Son} {hora}. Si están de guardia, ánimo. Si no lo están, deberían estar durmiendo.',
    '{Son} {hora} en la red estelar. Buen momento para un café, si alguien encuentra café.',
    '{Son} {hora}, hora de la red estelar. Todos los sistemas funcionan con normalidad, salvo los que no.',
    'En este preciso instante {son} {hora}. Un instante después, ya no. El tiempo, ya saben.',
    '{Son} {hora} en la red estelar. Hora de comprobar el escudo, el blindaje y, si les queda tiempo, la conciencia.',
    'Les informamos de que {son} {hora}. Es todo lo que podemos garantizar con certeza.',
    '{Son} {hora}. Hace tiempo, a esta hora, alguien en la Tierra estaría regando un jardín. Lo menciono sin ningún motivo.',
];

const PRESENTA = [
    'A continuación, {titulo}.',
    'Seguimos con la música. Ahora suena {titulo}.',
    'Para acompañar el viaje, {titulo}.',
    'Les dejamos con {titulo}. Disfrútenla, mientras dure.',
    'Suena ahora {titulo}. Nos parece apropiada. No sabríamos decir para qué.',
    'Y ahora, {titulo}. Súbanle el volumen, si el ruido del motor lo permite.',
    'Continuamos con {titulo}.',
    'Les propongo {titulo}. En otras circunstancias, la habríamos bailado.',
    'Con ustedes, {titulo}.',
    'Viene ahora {titulo}. Una de mis favoritas esta semana, y la semana ha sido larga.',
    'Para los que viajan solos, y para los que no, {titulo}.',
    'Seguimos. Esto es {titulo}.',
    'Cambiamos de tercio con {titulo}.',
    'Lo siguiente es {titulo}. Pónganse cómodos.',
    'De la discoteca de la casa, {titulo}.',
    'Suena {titulo}. Si les trae recuerdos, no nos hacemos responsables.',
    'Ahora, {titulo}. Unos minutos en los que nada puede ir peor. En principio.',
    'Les dejo en compañía de {titulo}.',
    'Aquí tienen {titulo}, para amenizar el trayecto.',
    'Y para que el silencio no se ponga cómodo, {titulo}.',
];

const TRANQUILO = [
    'Sin novedades en los sistemas por el momento. Lo cual, en este oficio, siempre inquieta un poco.',
    'Ninguna noticia en la última hora. Aprovechen, que no suele durar.',
    'Todo tranquilo en la red estelar. Por ahora.',
    'No tenemos incidentes que comunicar. Seguimos buscando.',
    'Ni un sobresalto en la red estelar. Les avisaremos cuando llegue el primero, que llegará.',
    'Nada que destacar en los sistemas. La guardia estelar patrulla y los piratas, por lo visto, descansan.',
    'Los informes de los sistemas llegan vacíos. O todo va bien, o nadie ha tenido tiempo de escribirlos.',
    'Jornada tranquila en la red estelar. Disfrútenla con moderación.',
    'Seguimos sin noticias. Lo tomaremos como una buena noticia.',
    'Calma en todos los sistemas. Una calma perfectamente normal, que nadie debería encontrar sospechosa.',
    'No hay batallas, ni escaseces, ni señales de socorro. Por un momento, casi parece un sitio agradable.',
    'La redacción informa de que no hay nada que informar. La redacción se ha ido a por un café.',
    'Ningún incidente reseñable en las últimas horas. Hemos revisado el equipo, por si acaso.',
    'Todo en calma. Aprovechen para vender su carga antes de que alguien lo estropee.',
    'Sin novedad en la red estelar. Es la frase más bonita de este oficio, y la que menos veces se dice.',
    'Las rutas comerciales están despejadas. Les rogamos que no se lo cuenten a los piratas.',
    'Previsión para hoy: tranquilo. Previsión para mañana: ya veremos.',
    'Silencio en los canales de emergencia. Lo agradecemos de corazón.',
    'Ni una alarma en toda la red. Me han pedido que no lo diga muy alto, por si acaso.',
    'Nada nuevo bajo ninguno de los soles. Y tenemos bastantes.',
];

// Anuncios de las ciudades, sacados de lo que ofrece cada papel
// (server/economy.js CITY_ROLES).
const ANUNCIOS = {
    refineria: [
        '¿Su láser corta menos que antes? Las refinerías lo mejoran, y además funden su mineral a granel. Dicen que no huele. Mienten.',
        'Las refinerías recuerdan que pagan bien el Feldespato y el Corindón. No preguntan de dónde viene. Es parte del servicio.',
        'Refinerías de la red estelar. Convertimos piedra en dinero desde tiempos inmemoriales. El proceso exacto es secreto industrial.',
        'Las refinerías reparan su nave más barato que nadie. El acabado no es bonito, pero la nave, en general, vuelve a volar.',
        '¿Lleva la bodega llena de Feldespato? En la refinería se lo quitan de encima encantados. Es lo único que les hace ilusión.',
        'Refinerías: donde el mineral entra entero y sale fundido. Recomendamos no hacer lo mismo con la tripulación.',
        'Mejore su láser en la refinería. Cortará el mineral más deprisa y, con suerte, solo el mineral.',
        'Las refinerías pagan el Corindón por encima del mercado. El Agua Pesada, en cambio, la miran con cierto desdén. Cada uno tiene sus manías.',
        'Refinería. Hornos encendidos día y noche, sin festivos. Los operarios nos han pedido que lo recordemos.',
        'Si su nave cruje, la refinería se la repara a buen precio. Si el que cruje es usted, pruebe a dormir un poco.',
    ],
    astillero: [
        'El astillero amplía bodegas, monta motores y blinda cascos. No hace milagros, pero hace descuentos, que es casi lo mismo.',
        'Si su bodega se queda pequeña, el astillero tiene una solución. Si es usted quien se queda pequeño, no podemos ayudarle.',
        'El astillero monta motores nuevos. Llegará antes a todas partes, problemas incluidos.',
        'El astillero compra Piroxeno a muy buen precio. Pregunten en el mostrador. Sean amables.',
        'Astillero. Construimos cascos, ampliamos bodegas y escuchamos con paciencia su versión de cómo ocurrió el accidente.',
        'Blindaje de astillero: porque el vacío no perdona, y los piratas tampoco.',
        'En el astillero instalan sistemas de frío y de contención. No sabemos exactamente qué contienen. Mejor no preguntar.',
        'Su Laborer es una buena nave. Tras una visita al astillero, será una buena nave con más sitio. La diferencia se nota al cobrar.',
        'El astillero recuerda que las ampliaciones de bodega no se devuelven. Tampoco las naves que se pierden con la bodega llena.',
        'Astillero de la red estelar. Si su nave tiene arreglo, se lo arreglamos. Si no lo tiene, le haremos un presupuesto igualmente.',
    ],
    puerto: [
        'El puerto compra de todo y vende de todo. Nunca al mejor precio, pero siempre con una sonrisa. Más o menos.',
        'En el puerto hay de todo, con un pequeño recargo por la comodidad. La comodidad, como saben, se paga.',
        'El puerto monta cualquier módulo que le pidan. Un cuarto más caro, eso sí. La prisa también es un módulo.',
        'Puerto de la red estelar. Aquí no se le cierra la puerta a nadie, salvo a la hora de comer.',
        'Vender en el puerto es rápido y cómodo. Vender bien ya es otra cosa, pero no se puede tener todo.',
        'En el puerto encontrará láser, bodega, motor, blindaje, escudo y todo lo demás. Encontrar un buen precio es un deporte aparte.',
        'El puerto les desea un feliz aterrizaje. Y, si no es feliz, que al menos sea un aterrizaje.',
        'Puerto. Compramos lo que traiga, sea lo que sea. Nuestros tasadores ya no se sorprenden de nada.',
        'Si no sabe dónde vender, venda en el puerto. Si sabe dónde vender, también puede venir. No nos ofendemos.',
        'El puerto repara naves a precio estándar. Estándar en el sentido de que nadie sale nunca del todo contento.',
    ],
    avanzada: [
        'Las avanzadas pagan el Agua Pesada como nadie. También cobran las reparaciones como nadie. El universo busca el equilibrio.',
        'Si piensa acercarse a una avanzada, lleve Agua Pesada. Y blindaje. Sobre todo, blindaje.',
        'En las avanzadas no hay taller, hay apaños. Pero son apaños con mucha experiencia.',
        'Avanzadas de la red estelar. Lejos de todo, cerca de nada. Y con escudos de primera.',
        'Las avanzadas compran poco Corindón. Allí la piedra sobra. Lo que falta es todo lo demás.',
        'Visite una avanzada. Las vistas son espectaculares y el silencio, absoluto. Los precios de reparación, también.',
        'Si su nave necesita escudo o blindaje, la avanzada se lo monta. Allí saben mejor que nadie por qué hace falta.',
        'Las avanzadas agradecen cada tonelada de Agua Pesada. Literalmente. Hay quien ha visto llorar a un intendente.',
        'Avanzada. El último sitio donde repostar antes de ninguna parte.',
        'Las avanzadas recuerdan que el aislamiento no es un problema, sino un estilo de vida. Un estilo de vida con problemas.',
    ],
    // Las refinerias flotantes de los gigantes gaseosos (economy.js, gasera).
    gasera: [
        'Refinerías de gas. Combustible al mejor precio de la red, servido sobre un abismo de nubes. Las vistas no se cobran.',
        'Las refinerías flotantes recuerdan que debajo de la plataforma no hay suelo. Hay más nubes. Se ruega aparcar con cuidado.',
        '¿Quiere bajar a por helio tres? La refinería de gas le vende el sifón y el casco de presión. Lo que no le vende es la valentía.',
        'Refinería de gas. Reparar aquí sale caro: los repuestos suben en lanzadera desde muy lejos. Las malas decisiones bajan solas.',
        'Las refinerías flotantes compran el hidrógeno en el sitio. No lo pagan como en tierra, pero tampoco le obligan a volar.',
        'Si su casco cruje en las nubes, la refinería de gas tiene un casco que cruje menos. Es todo lo que podemos prometer.',
        'Refinería de gas. Destilamos combustible de lo que nos traen los pilotos. Algunos pilotos también vuelven.',
        'Los operarios de las refinerías flotantes no han visto el suelo en años. Dicen que no lo echan de menos. Nadie les cree.',
    ],
};

const CURIOSIDADES = [
    'Una curiosidad: en la red estelar hay {ciudades} ciudades repartidas en {sistemas} sistemas. Todas creen ser la más importante.',
    'Dato del día: los piratas y la guardia estelar llevan enfrentados desde que se tiene memoria. Ninguno recuerda por qué. Ninguno piensa preguntar.',
    'Recordamos a los pilotos que el espacio no tiene arcenes. Planifiquen en consecuencia.',
    'Una buena bodega es la mejor inversión de un piloto. La segunda mejor es no perderla.',
    'Dato del día: la Laborer es la nave que vuela todo el mundo. No porque sea la mejor, sino porque es la que hay.',
    'Una curiosidad: el Feldespato es el mineral más común de la red estelar. Por eso nadie le hace caso. Le pasa a mucha gente.',
    '¿Sabían ustedes que el Agua Pesada vale más en las avanzadas que en ningún otro sitio? Ahora lo saben. De nada.',
    'Dato del día: ningún piloto ha conseguido todavía aparcar en diagonal en el espacio. No hay líneas. Es un vacío legal.',
    'Una curiosidad: las {ciudades} ciudades de la red tienen algo en común. Todas se quejan de las demás.',
    'Recordamos que el espacio es muy grande y las naves, muy pequeñas. Las colisiones, sin embargo, ocurren. Nadie sabe cómo.',
    'Dato del día: los astilleros quieren el Piroxeno para hacer cascos. Su próxima nave podría estar ahora mismo en la bodega de otro.',
    'Una curiosidad: en el vacío no se propaga el sonido. Esta emisora es, por tanto, un pequeño milagro técnico. No lo piensen demasiado.',
    'Consejo del día: antes de despegar, compruebe la bodega. Después de despegar, ya es tarde para comprobar nada.',
    'Dato del día: {sistemas} sistemas, {ciudades} ciudades y una sola emisora. Nos sentimos muy acompañados.',
    'Una curiosidad: los precios del puerto nunca son los mejores, y el puerto nunca está vacío. La comodidad es una fuerza de la naturaleza.',
    'Consejo del día: si ve a lo lejos una batalla, no se acerque a mirar. La curiosidad ha perdido más naves que los piratas.',
    'Dato del día: la escasez en una ciudad sube los precios en esa ciudad. La escasez en todas las ciudades tiene otro nombre, y de eso no informamos hasta que se confirma.',
    'Una curiosidad: las refinerías funcionan sin parar. No es eficiencia. Es que nadie recuerda cómo se apagan.',
    'Consejo del día: un escudo cargado es mejor que un escudo descargado. Parece obvio. No lo es para todo el mundo.',
    'Dato del día: el blindaje protege el casco, el escudo protege el blindaje, y nada protege al piloto de sus propias decisiones.',
    'Una curiosidad: la luz de algunas estrellas que ven ustedes salió de ellas hace miles de años. Algunas ya no existen. Como tantas otras cosas.',
    'Consejo del día: no se fíen de una señal de socorro demasiado cerca de un campo de asteroides. Ni de una demasiado lejos.',
    'Dato del día: un asteroide tarda millones de años en formarse, y un minero con buen láser, unos minutos en deshacerlo. Es el progreso.',
    'Consejo del día: lleven siempre algo de crédito de reserva. Las reparaciones lejos de casa no aceptan promesas.',
    'Una curiosidad: el mismo mineral puede valer el doble en una ciudad que en otra. Por eso existen los comerciantes. Y por eso existen los piratas.',
    // Los gigantes gaseosos (gas.js).
    'Dato del día: los gigantes gaseosos no tienen suelo. Tienen nubes, luego más nubes y, al final, una presión que no perdona. Por eso allí todo flota.',
    'Una curiosidad: el helio tres que se saca de las nubes de un gigante alarga los saltos galácticos. Los astilleros lo pagan muy bien. Los que llegan lejos, también.',
    'Consejo del día: si baja a las nubes de un gigante gaseoso, vigile la profundidad. El escudo no sirve contra la presión, y el casco tiene memoria.',
    'Dato del día: cuanto más hondo se baja en un gigante gaseoso, mejor es el gas. Y peor es todo lo demás.',
    'Una curiosidad: los mapas de navegación marcan los sistemas con gigante gaseoso. No por su belleza, que la tienen, sino porque allí se reposta barato.',
];

// El locutor habla de si mismo. Es de la Tierra, que ya no existe, y la
// echa de menos con la misma calma con la que cuenta todo lo demas.
const OPINION = [
    'Si me permiten una opinión personal: echo de menos la lluvia. La de verdad, la que caía sin que nadie la programara.',
    'Una confesión, ya que estamos entre amigos. A veces todavía busco la Luna por la ventana. Luego recuerdo que no hay ventana. Ni Luna.',
    'Me preguntan a menudo qué es lo que más extraño de la Tierra. Contesto que el café. Es mentira. Lo extraño todo, pero el café es más fácil de explicar.',
    'En la Tierra teníamos una cosa llamada domingo. Nadie trabajaba, o eso decíamos. Aquí el domingo no existe, y lo peor es que nadie lo ha notado.',
    'Opinión personal: el espacio está muy bien, pero huele a metal. La Tierra olía a pan, a hierba cortada, a tormenta. Perdonen la digresión.',
    'Mi abuela decía que no hay mal que cien años dure. No llegó a conocer la red estelar. Aquí algunos males llevan bastante más.',
    'Recuerdo el mar. Era muy grande, estaba lleno de agua y nadie pagaba por ella. Visto desde aquí, parece una leyenda.',
    'Personalmente, no termino de acostumbrarme a que el cielo sea negro a todas horas. En la Tierra era azul. Casi siempre.',
    'Una opinión, si me lo permiten: las estrellas se veían mejor desde la Tierra. De cerca pierden mucho. Como casi todo.',
    'Hubo un tiempo en que la mayor preocupación de un locutor era el tráfico de la mañana. Echo de menos los atascos. Nunca pensé que diría esto.',
    'De niño soñaba con viajar entre las estrellas. Ahora viajo entre las estrellas y sueño con un patio con geranios. La vida tiene sentido del humor.',
    'En la Tierra había estaciones: primavera, verano, otoño e invierno. Aquí tenemos estaciones espaciales. No es lo mismo, aunque el nombre engañe.',
    'Opinión personal: la gravedad artificial está muy bien lograda, pero no es igual. Una manzana nunca cae con la misma convicción.',
    'Echo de menos las tardes largas de verano. Aquí todas las tardes son igual de largas, que es otra manera de decir que no hay tardes.',
    'Me contaron una vez que la Tierra se veía azul desde el espacio. Nunca la vi así. Cuando por fin salí, ya no quedaba nada que ver.',
    'Si me permiten, una reflexión. Pasamos siglos queriendo salir de la Tierra. Lo conseguimos. Ahora pasamos el día hablando de ella.',
    'Confieso que guardo una piedra de la Tierra en un cajón del estudio. Es una piedra normal. Es la piedra más valiosa de la red estelar, y no pienso venderla.',
    'En mi opinión, a este universo le falta un buen bar de esquina. Con servilletas en el suelo y la televisión encendida sin sonido. Ese tipo de civilización.',
    'Antes, cuando algo iba mal, uno salía a dar un paseo. Aquí, si sale a dar un paseo, lo que va mal es el paseo.',
    'Hoy me he acordado de las cartas de papel. Tardaban días en llegar y se leían despacio. Ahora las noticias llegan al instante y nadie las lee. Progreso, supongo.',
    'Personalmente, desconfío de un universo sin pájaros. No sé muy bien por qué. Algo me dice que no es buena señal.',
    'Una opinión personal: la Tierra no era perfecta. Pero tenía atardeceres, y eso compensaba bastantes cosas.',
    'Mi padre decía que uno es de donde tiene enterrados a los suyos. Según esa regla, ahora todos somos un poco de ninguna parte.',
    'A veces pienso en la última persona que salió de la Tierra. Espero que apagara la luz. Era lo correcto.',
    'Echo de menos el ruido de la ciudad. Aquí el único ruido es el de los motores, y ese no lo echa de menos nadie.',
    'Sinceramente, no sé qué fue de los gatos. Espero que estén bien. Los gatos siempre salían adelante.',
    'Hubo un tiempo en que la gente discutía por el tiempo que iba a hacer mañana. Hoy daría cualquier cosa por tener un tiempo que hiciera algo.',
    'Opinión personal: los minerales de la red estelar tienen nombres horribles. En la Tierra teníamos el cuarzo, el ámbar, el ópalo. Aquí, el Corindón. Juzguen ustedes.',
    'Me acuerdo del olor de los libros viejos. Aquí todo se lee en pantalla, y las pantallas no huelen a nada. Lo he comprobado.',
    'Si me permiten, les contaré que en la Tierra existía la siesta. Era una institución. La echo de menos más que a algunos gobiernos.',
    'Personalmente, nunca he entendido la prisa de los pilotos. Tenemos toda la eternidad por delante. Y, sin la Tierra, poco más.',
    'Recuerdo la nieve. Caía despacio, sin hacer ruido, y lo cubría todo. Aquí lo único que cae despacio es el precio del Feldespato.',
    'En mi opinión, la humanidad ha perdido muchas cosas por el camino. La Tierra, por ejemplo. Pero conserva la costumbre de quejarse, que es lo importante.',
    'Mi madre me decía que me abrigara al salir. En el espacio el consejo sigue siendo válido. Es de lo poco que ha sobrevivido.',
    'Echo de menos los mercados de fruta. Los colores, las voces, las naranjas. Ya nadie sabe lo que era una naranja. Era redonda. Y naranja.',
    'Una reflexión personal: en la Tierra nos quejábamos de que el mundo era pequeño. Ya tenemos lo que pedíamos. El universo es enorme, y está vacío.',
    'Confieso que a veces pongo una grabación de grillos mientras preparo el programa. Me ayuda a concentrarme. Y a no pensar demasiado.',
    'Opinión personal: en la Tierra, ver salir el sol no costaba nada. Aquí, cuando uno ve un sol muy de cerca, suele ser porque va a chocar con él.',
    'Recuerdo mi primera radio. Era de madera, pesaba muchísimo y sintonizaba tres emisoras. Hoy hay una sola emisora y llega a todas partes. No sé si hemos ganado.',
    'En la Tierra había una costumbre: sentarse en un banco a no hacer nada. Estaba muy bien vista. Aquí, uno se para a no hacer nada y lo abordan.',
    'Personalmente, echo de menos el horizonte. Una línea donde se acababa el mundo y empezaba el cielo. Aquí no se acaba nada. Resulta agotador.',
    'Me gusta pensar que en algún lugar la Tierra sigue girando, sin nosotros. Sé que no es así. Pero me gusta pensarlo, y esta es mi emisora.',
    'Una opinión, con todo respeto: la comida de la red estelar alimenta. Que es lo mejor que puede decirse de ella.',
    'Echo de menos las bicicletas. No llevaban a ninguna parte en especial, pero uno volvía contento. Justo al revés que las naves.',
    'Hoy se cumple otro día más sin la Tierra. No sé cuántos van. Dejé de contarlos por cortesía hacia el calendario.',
    'Si me permiten, opino que el silencio del espacio está sobrevalorado. En la Tierra, hasta el silencio hacía algo de ruido.',
    'Recuerdo los trenes. Iban por raíles, a una hora fija, y a veces llegaban a tiempo. Era una forma de civilización.',
    'Personalmente, sigo diciendo buenos días aunque aquí no haya días. Es una cuestión de principios.',
    'En la Tierra teníamos una frase: esto no es el fin del mundo. Dejamos de usarla por razones evidentes.',
    'Opinión personal: los piratas de antes llevaban loro y pata de palo. Los de ahora llevan torpedos. Hemos perdido encanto.',
    'Me acuerdo del olor de la tierra mojada después de la lluvia. Tenía un nombre, aunque ya no lo recuerdo. Supongo que ya no hace falta.',
    'Cuando alguien me pregunta de dónde soy, digo que de la Tierra. Me miran como si les hablara de un sitio inventado. En cierto modo, ya lo es.',
    'Una confesión: en el estudio tengo la foto de una playa. No sé qué playa es. La compré en una avanzada. Me basta con saber que existió.',
    'Personalmente, creo que el universo se sobrellevaría mejor con banda sonora. Por eso seguimos poniendo música. Es nuestra pequeña contribución.',
    'Recuerdo cuando la mayor catástrofe posible era perder las llaves de casa. Ahora no hay casa. Las llaves las conservo.',
    'En mi opinión, deberíamos haber cuidado mejor la Tierra. Es fácil decirlo ahora. También era fácil decirlo entonces, y lo decíamos, y aquí estamos.',
    'Echo de menos los árboles. Estaban quietos, daban sombra y no pedían nada. Pocos habitantes de la red estelar pueden decir lo mismo.',
    'Opinión personal: me alegra que sigan escuchando la radio. En la Tierra decían que la radio estaba muerta. Sobrevivió a la Tierra. Tómenlo como un aviso.',
    'A veces sueño que abro una ventana y entra aire fresco. Luego me despierto y compruebo que todas las escotillas están bien cerradas. Por si acaso.',
    'Una reflexión, para terminar: la Tierra ya no existe, pero ustedes sí. Cuídense. No hay repuesto.',
];


// ------------------------------------------------------------
//  Numeros en palabras
// ------------------------------------------------------------

const UNIDADES = ['cero', 'una', 'dos', 'tres', 'cuatro', 'cinco', 'seis', 'siete', 'ocho', 'nueve', 'diez',
    'once', 'doce', 'trece', 'catorce', 'quince', 'dieciséis', 'diecisiete', 'dieciocho', 'diecinueve', 'veinte',
    'veintiuna', 'veintidós', 'veintitrés'];
const DECENAS = { 3: 'treinta', 4: 'cuarenta', 5: 'cincuenta' };

const VEINTI = ['veinte', 'veintiuno', 'veintidós', 'veintitrés', 'veinticuatro', 'veinticinco',
    'veintiséis', 'veintisiete', 'veintiocho', 'veintinueve'];

/** 0-59 en palabras (masculino: minutos, cuentas). */
function numero(n) {
    if (n < 20) return n === 1 ? 'uno' : UNIDADES[n];
    if (n < 30) return VEINTI[n - 20];
    if (n >= 60) return String(n);
    const d = Math.floor(n / 10);
    const u = n % 10;
    return DECENAS[d] + (u ? ' y ' + (u === 1 ? 'uno' : UNIDADES[u]) : '');
}


/** "las catorce y media" / "la una en punto", con su articulo. */
function horaEnPalabras(fecha) {
    const h = fecha.getHours();
    const m = Math.round(fecha.getMinutes() / 5) * 5;
    const hh = (m === 60 ? h + 1 : h) % 24;
    const horas = hh === 1 ? 'la una' : 'las ' + (hh === 0 ? 'doce' : UNIDADES[hh]);
    const mm = m % 60;
    if (mm === 0) return horas + ' en punto';
    if (mm === 30) return horas + ' y media';
    if (mm === 15) return horas + ' y cuarto';
    return horas + ' y ' + numero(mm);
}


/** Cuanto queda de algo, dicho como lo diria el locutor. */
function cuanto(fraccion) {
    if (fraccion > 0.9) return 'prácticamente todo';
    if (fraccion > 0.6) return 'más de la mitad';
    if (fraccion > 0.4) return 'aproximadamente la mitad';
    if (fraccion > 0.15) return 'menos de la mitad';
    return 'muy poco';
}


// ------------------------------------------------------------
//  Composicion
// ------------------------------------------------------------

/** Elige una variante sin repetir las recientes y la apunta en `memoria.frases`. */
function elige(lista, grupo, memoria, azar) {
    if (!memoria.frases) memoria.frases = [];
    const p = pieza(lista, grupo, memoria, azar || Math.random);
    memoria.frases.push(p.clave);
    while (memoria.frases.length > MEMORIA) memoria.frases.shift();
    return p.texto;
}


function datosDe(ev, emisora) {
    const nombre = (id) => (id ? conArticulo(id) : '');
    return {
        emisora: emisora,
        ciudad: ev.ciudadNombre
            ? ev.ciudadNombre + (ev.planetaNombre ? ' de ' + ev.planetaNombre : '')
            : ev.sistema,
        recurso: ev.recurso,
        a: nombre(ev.faccionA),
        b: nombre(ev.faccionB),
        sistema: ev.sistema,
        cuanto: cuanto(Eventos.resto(ev)),
    };
}


/** La noticia de un evento que empieza: entradilla + su texto + remate. */
function noticia(ev, ctx) {
    const d = datosDe(ev, ctx.emisora);
    const cuerpo = String(ev.texto || '').trim();
    return [
        rellena(elige(ENTRADILLAS, 'entradilla', ctx.memoria, ctx.azar), d),
        cuerpo,
        rellena(elige(REMATES_NOTICIA, 'remate', ctx.memoria, ctx.azar), d),
    ].filter(Boolean).join(' ');
}


/** Un recordatorio de un evento que sigue en curso, con su estado de ahora. */
function recordatorio(ev, ctx) {
    const lista = RECORDATORIOS[ev.tipo];
    if (!lista) return '';
    return rellena(elige(lista, 'rec_' + ev.tipo, ctx.memoria, ctx.azar), datosDe(ev, ctx.emisora));
}


/** Como acabo un evento, o '' si su final no merece noticia. */
function cierre(ev, ctx) {
    const d = datosDe(ev, ctx.emisora);
    let clave = ev.tipo;
    if (ev.tipo === 'batalla') {
        const g = Eventos.ganador(ev);
        if (g) {
            clave = 'batalla_gana';
            d.ganador = conArticulo(g);
        } else {
            clave = 'batalla_fin';
        }
    }
    const lista = CIERRES[clave];
    if (!lista) return '';
    let texto = rellena(elige(lista, 'cierre_' + clave, ctx.memoria, ctx.azar), d);
    // "Ganaron la Guardia estelar": concordancia.
    if (clave === 'batalla_gana' && d.ganador.startsWith('la ')) {
        texto = texto.replace('Ganaron ' + d.ganador, 'Ganó ' + d.ganador)
            .replace(d.ganador + ' se han impuesto', d.ganador + ' se ha impuesto');
    }
    return texto;
}


/** Un comunicado del admin, con su presentacion. */
function aviso(texto, ctx) {
    return rellena(elige(AVISO, 'aviso', ctx.memoria, ctx.azar), { texto: String(texto).trim() });
}


/**
 * Algo que decir entre dos temas cuando no hay noticias. `ctx`: emisora,
 * memoria, azar, ahora (Date), tema (el que viene, {archivo, titulo}, o
 * null), mundo ({ciudades, sistemas, roles:[id]}), hayEventos.
 *
 * Devuelve {texto, fija, presenta}. `fija`: el texto sale siempre igual
 * (todo menos la hora), asi que su voz se guarda para siempre y se puede
 * grabar de antemano. `presenta`: la presentacion del tema que viene, o
 * ''. Va APARTE, en su propio audio: pegada a la frase, la combinacion
 * casi nunca se repetiria y no se aprovecharia ninguna de las dos.
 */
function relleno(ctx) {
    const tira = ctx.azar || Math.random;
    const hora = horaEnPalabras(ctx.ahora);
    const una = hora.startsWith('la una');
    const d = { emisora: ctx.emisora, hora: hora, Son: una ? 'Es' : 'Son', son: una ? 'es' : 'son' };
    const opciones = [
        ['id', 1.5], ['hora', 1.5], ['anuncio', 1.5], ['curiosidad', 1.2], ['opinion', 2],
        ['tranquilo', ctx.hayEventos ? 0 : 1.2],
    ];
    const total = opciones.reduce((a, o) => a + o[1], 0);
    let r = tira() * total;
    let tipo = 'id';
    for (const [t, w] of opciones) { r -= w; if (r <= 0) { tipo = t; break; } }
    let texto;
    if (tipo === 'hora') texto = rellena(elige(HORA, 'hora', ctx.memoria, tira), d);
    else if (tipo === 'anuncio') {
        const roles = ((ctx.mundo && ctx.mundo.roles) || Object.keys(ANUNCIOS)).filter((r0) => ANUNCIOS[r0]);
        const rol = roles.length ? roles[Math.floor(tira() * roles.length)] : 'puerto';
        texto = elige(ANUNCIOS[rol], 'anuncio_' + rol, ctx.memoria, tira);
    } else if (tipo === 'curiosidad') {
        texto = rellena(elige(CURIOSIDADES, 'curiosidad', ctx.memoria, tira), datosMundo(ctx.mundo));
        if (/cero/.test(texto)) texto = rellena(elige(IDENTIFICACION, 'id', ctx.memoria, tira), d);
    } else if (tipo === 'opinion') texto = elige(OPINION, 'opinion', ctx.memoria, tira);
    else if (tipo === 'tranquilo') texto = elige(TRANQUILO, 'tranquilo', ctx.memoria, tira);
    else texto = rellena(elige(IDENTIFICACION, 'id', ctx.memoria, tira), d);
    // Presentar el tema que viene, a veces.
    const presenta = ctx.tema && tira() < 0.6 ? presentacion(ctx.tema, ctx) : '';
    return { texto: texto, fija: tipo !== 'hora', presenta: presenta };
}


function datosMundo(mundo) {
    return {
        ciudades: numero((mundo && mundo.ciudades) || 0),
        sistemas: numero((mundo && mundo.sistemas) || 0),
    };
}


// Cada tema tiene sus propias presentaciones, siempre las mismas: asi se
// graban una vez y valen para siempre, se cambie el orden o no.
const PRESENTACIONES_POR_TEMA = 4;

/** Hash pequeño y estable de un texto (no criptografico: solo reparte). */
function hashTexto(t) {
    let h = 2166136261;
    for (let i = 0; i < t.length; i++) { h ^= t.charCodeAt(i); h = Math.imul(h, 16777619) >>> 0; }
    return h;
}

/** Las presentaciones de un tema ({archivo, titulo}), elegidas por su nombre de archivo. */
function presentaciones(tema) {
    let h = hashTexto(String(tema.archivo || tema.titulo));
    const indices = PRESENTA.map((_, i) => i);
    const out = [];
    while (out.length < Math.min(PRESENTACIONES_POR_TEMA, PRESENTA.length)) {
        h = Math.imul(h ^ (h >>> 15), 2246822519) >>> 0;
        out.push(indices.splice(h % indices.length, 1)[0]);
    }
    return out.map((i) => rellena(PRESENTA[i], { titulo: tema.titulo || tema.archivo }));
}

function presentacion(tema, ctx) {
    return elige(presentaciones(tema), 'presenta', ctx.memoria, ctx.azar || Math.random);
}


/**
 * Todo lo que el locutor puede decir de relleno y sale siempre igual,
 * para grabarlo en los ratos libres: primero las frases (una de cada
 * tipo por turnos, para que desde el principio haya variedad), luego las
 * presentaciones de cada tema. `ctx`: emisora, mundo, temas [{archivo, titulo}].
 */
function fijas(ctx) {
    const d = { emisora: ctx.emisora };
    const roles = ((ctx.mundo && ctx.mundo.roles) || Object.keys(ANUNCIOS)).filter((r0) => ANUNCIOS[r0]);
    const grupos = [
        OPINION,
        IDENTIFICACION.map((t) => rellena(t, d)),
        [...new Set(roles)].flatMap((r0) => ANUNCIOS[r0]),
        CURIOSIDADES.map((t) => rellena(t, datosMundo(ctx.mundo))).filter((t) => !/cero/.test(t)),
        TRANQUILO,
    ];
    const frases = [];
    for (let i = 0; i < Math.max(...grupos.map((g) => g.length)); i++) {
        for (const g of grupos) if (i < g.length) frases.push(g[i]);
    }
    return frases.concat((ctx.temas || []).flatMap(presentaciones));
}


// ------------------------------------------------------------
//  Lo que hacen los pilotos
// ------------------------------------------------------------
//
// No son eventos del director: salen de lo que pasa en el juego -una
// recompensa cobrada, una agresion en alta seguridad, una bodega que se
// pierde, un derribo entre pilotos- y de las dedicatorias. El locutor los
// cuenta entre dos temas, sin cortar la musica: son noticias de sociedad,
// no ultima hora.

const SUCESOS = {
    guarida: [
        'Aviso a la navegación en {planeta}: hay una guarida pirata activa y sus patrullas vuelan bajo. Quien lleve carga, que dé un rodeo.',
        'Desde {planeta} nos llegan noticias de una guarida pirata. Sus cazas salen a ras de suelo. Se recomienda volar alto, o no volar.',
        'Actividad pirata en {planeta}: una guarida en tierra lanza patrullas sobre las rutas. La seguridad del sector agradecerá que alguien la limpie.',
    ],
    guarida_limpia: [
        'Buenas noticias desde {planeta}: la guarida pirata ha caído y sus patrullas se han retirado. Las rutas respiran.',
        'En {planeta} ya no hay guarida. Alguien ha hecho limpieza, y las emboscadas en la zona se acaban, de momento.',
        'Se confirma desde {planeta}: la guarida pirata ha sido limpiada. Los transportistas de la zona brindan, con moderación.',
    ],
    recompensa: [
        'Nos informan de que {piloto} ha cobrado la recompensa por {npc} en {sistema}. {Creditos} créditos. {Npc}, por su parte, no ha cobrado nada.',
        'En {sistema}, {piloto} ha dado cuenta de {npc}. La administración le ha abonado {creditos} créditos, que es su manera de dar las gracias.',
        'Felicitamos a {piloto}, que acaba de cobrar {creditos} créditos por {npc} en {sistema}. El pirata no estaba disponible para felicitarle.',
        'Un pirata menos del que preocuparse en {sistema}: {npc} ha caído a manos de {piloto}. {Creditos} créditos de recompensa. Las cuentas claras.',
        '{piloto} ha cobrado {creditos} créditos por {npc}. Es un trabajo sucio, pero alguien tiene que hacerlo. Y alguien tiene que cobrarlo.',
    ],
    criminal: [
        'Comunicado de seguridad de {sistema}. {piloto} ha abierto fuego contra un inocente y la guardia lo tiene marcado. Se ruega no ponerse en medio.',
        'En {sistema}, {piloto} ha decidido que las normas eran más bien orientativas. La guardia estelar opina otra cosa, y va de camino a explicárselo.',
        'Aviso a los pilotos de {sistema}: {piloto} figura desde este momento como agresor. Si lo ven, no le devuelvan el saludo.',
        'La seguridad de {sistema} busca a {piloto}, por disparar donde no se debe. Le deseamos suerte. A la seguridad, quiero decir.',
    ],
    carga: [
        'Una pérdida sensible en {sistema}: la nave de {piloto} ha caído con la bodega llena. Carga por valor de {creditos} créditos. Quien pase por allí quizá encuentre algo.',
        'Lamentamos informar de que {piloto} ha perdido su nave en {sistema}, y con ella {creditos} créditos en mercancía. El seguro, como siempre, lo estudiará con calma.',
        'En {sistema} se ha perdido un cargamento de {creditos} créditos, junto con la nave de {piloto}. La carga no ha desaparecido. Simplemente ha cambiado de dueño potencial.',
    ],
    derribo: [
        'En {sistema}, {asesino} ha derribado a {piloto}. Entre pilotos, se entiende. La cortesía profesional ya no es lo que era.',
        '{piloto} ha sido derribado por {asesino} en {sistema}. No sabemos qué se dijeron antes. Sospechamos que poco.',
        'Nos llega que {asesino} y {piloto} han tenido un desacuerdo en {sistema}. Lo ganó {asesino}. {piloto} reaparecerá en breve, algo más sabio.',
    ],
    // Misiones de grupo (fase 4 del multijugador): al empezar y, sobre
    // todo, al acabar, con los nombres de quien las hizo.
    convoy_inicio: [
        'Sale un convoy de {origen} hacia {destino}. Lo llevan {pilotos}. Si se lo cruzan, cédanles el paso. O mejor, acompáñenlos.',
        'En {sistema}, {pilotos} han aceptado un convoy hasta {destino}. Mucha carga para pocas naves. Les deseamos rutas tranquilas.',
    ],
    convoy_fin: [
        'El convoy de {pilotos} ha llegado a {destino}. {Creditos} créditos a repartir. Hoy se cena caliente.',
        'Convoy entregado en {destino}. Felicidades a {pilotos}, que han demostrado que juntos también se cobra.',
        'Llega a {destino} el convoy de {pilotos}, entero. En esta red eso ya es noticia.',
    ],
    contrato_fin: [
        'El escuadrón de {pilotos} ha cumplido un contrato en {destino}. {Creditos} créditos, repartidos como haya dicho el líder.',
        'Entrega a varias manos en {destino}: {pilotos}. Trabajo de equipo, que se dice.',
    ],
    escolta_inicio: [
        '{escolta} escolta desde ahora a {mercante} hasta {destino}. Los piratas de {sistema} quedan avisados.',
        'En {sistema}, {mercante} viaja hacia {destino} con escolta. La escolta se llama {escolta}, y va armada.',
    ],
    escolta_fin: [
        '{mercante} ha llegado a {destino} con su carga, y {escolta} ha cobrado su escolta. Así funciona esto cuando funciona.',
        'Escolta cumplida en {destino}: {escolta} deja a {mercante} en tierra firme. {Creditos} créditos bien ganados.',
        'Nos alegra contar que {mercante} ha llegado a {destino} sin perder nada. Las gracias, a {escolta}.',
    ],
    desguace_fin: [
        'El carguero partido de {planeta} ya es historia. Lo han desguazado {pilotos}, a cuatro manos.',
        'En {planeta}, {pilotos} han desmontado el carguero estrellado. Uno cortaba, otro sujetaba. Nadie ha perdido un dedo, que sepamos.',
    ],
    // El final en tierra de un arco del director (salvamento.js): `texto`
    // ya trae la causa, que y donde; aqui solo se presenta.
    tierra: [
        'Noticias de tierra firme. {texto}. Avisamos por si alguien tiene el speeder a mano.',
        'Bajamos un momento a la superficie de {planeta}. {texto}.',
        'Lo que pasa arriba, a veces, termina abajo. {texto}. Quien llegue primero, se lo queda.',
        'Desde {planeta} nos cuentan lo siguiente. {texto}. Conduzcan con cuidado: el terreno no avisa.',
    ],
    // La industria (lotes.js, taller.js, industria.js): los hitos del
    // servidor, cada uno una sola vez o por lote.
    lote_excepcional: [
        'Atención, prospectores: {piloto} ha sondeado en {sistema} un lote fuera de lo común. {texto}. Quien tenga un taller ya sabe adónde ir. Quien no, también.',
        'En {sistema}, {piloto} ha dado con algo raro: {texto}. Dura lo que dura. Las vetas buenas no esperan a nadie.',
        'Nos llega desde {sistema} que {piloto} ha encontrado {texto}. Los fabricantes del sector ya están haciendo cuentas.',
    ],
    pieza_maestra: [
        'Del taller de {piloto} acaba de salir {texto}. Calidad de las que no se ven todos los días. El resto de fabricantes, tomen nota. O no.',
        'Felicitamos a {piloto}, que ha fabricado {texto}. Dicen que no hay pieza perfecta. Esta se acerca bastante, y lo sabe.',
    ],
    marca_fabricante: [
        '{piloto} ya ha vendido cien piezas de su taller. En esta red eso se llama tener marca. En otras, tener clientes.',
        'Cien piezas con la firma de {piloto} vuelan ya por la red. Si su nave rinde más de lo que debería, quizá sepan por qué.',
    ],
    saqueo: [
        'En {sistema}, {piloto} se ha llevado el contenedor de {propietario}. En alta seguridad eso tiene un nombre, y la guardia lo conoce.',
        'Comunicado de {sistema}: {piloto} ha recogido carga ajena, la de {propietario}. La guardia lo tiene marcado. {propietario} probablemente también.',
    ],
    dedicatoria: [
        'Nos escribe {piloto}, y leemos tal cual: {texto}. Queda dicho.',
        'Tenemos una dedicatoria de {piloto}. Dice así: {texto}. Con mucho gusto.',
        'Un mensaje de {piloto} para quien corresponda: {texto}. Nosotros solo lo transmitimos.',
        'Nos pide {piloto} que leamos lo siguiente: {texto}. Hecho. La radio también es un servicio público.',
        '{piloto} nos hace llegar estas palabras: {texto}. Sea quien sea el destinatario, esperamos que esté escuchando.',
    ],
};

const BOLETIN_ENTRADA = [
    'El boletín del mercado, para quienes viajan con la bodega llena.',
    'Pasamos a los precios del mineral. Tomen nota, o no, allá ustedes.',
    'Información para los mineros, que también son personas.',
    'El parte del mercado, cortesía de las oficinas de comercio de la red estelar.',
];

const BOLETIN_CARO = [
    'En {ciudad}, en {sistema}, pagan el {ore} a {precio} créditos la unidad. Un buen precio, dentro de lo que cabe.',
    'Quien lleve {ore}, que ponga rumbo a {ciudad}, en {sistema}: lo pagan a {precio} créditos.',
    '{ciudad}, en {sistema}, paga el {ore} a {precio} créditos. No preguntamos para qué lo quieren.',
];

const BOLETIN_BARATO = [
    'En cambio, en {ciudad} ya no quieren ver más {ore}. Lo pagan a {precio}, que es una forma educada de decir que no.',
    'Evítese {ciudad} con {ore} en la bodega: está saturada, y lo paga a {precio}.',
];

const BOLETIN_CALMA = [
    'Los precios del mineral están tranquilos en toda la red. Ni una ganga. Tampoco un robo.',
    'Mercado del mineral sin sobresaltos. Vendan donde les pille de camino.',
];

const BOLETIN_CIERRE = [
    'Eso es todo en el mercado.',
    'Fin del boletín. Buena venta.',
    'Los precios pueden cambiar. Los mineros, en cambio, rara vez.',
];


/**
 * Como se dice un nombre en antena. Los de piloto suelen venir con guiones
 * bajos y numeros, y los de los NPC con emojis: F5 leeria el guion y
 * deletrearia el numero. Sin nada pronunciable, `porDefecto`.
 */
function nombreHablado(n, porDefecto) {
    let t = String(n || '')
        .replace(/[_\-.]+/g, ' ')
        .replace(/\d+/g, ' ')
        .replace(/[^\p{L}\s']/gu, '')
        .replace(/\s+/g, ' ')
        .trim();
    if (t.length > 32) t = t.slice(0, 32).replace(/\s\S*$/, '');
    return t.length >= 2 ? t : (porDefecto || 'un piloto');
}

/** "Aura Prime", no "Aura_Prime": los ids de sistema llevan guion bajo. */
function sistemaHablado(s) {
    return String(s || '').replace(/\s*\(.*$/, '').replace(/_/g, ' ').trim() || 'la red estelar';
}

const CENTENAS = ['', 'ciento', 'doscientos', 'trescientos', 'cuatrocientos', 'quinientos',
    'seiscientos', 'setecientos', 'ochocientos', 'novecientos'];
const DECENAS_TODAS = ['', '', '', 'treinta', 'cuarenta', 'cincuenta', 'sesenta', 'setenta', 'ochenta', 'noventa'];

function menosDeMil(n) {
    if (n === 100) return 'cien';
    const c = Math.floor(n / 100);
    const r = n % 100;
    let t = '';
    if (r > 0 && r < 20) t = r === 1 ? 'un' : UNIDADES[r];
    else if (r >= 20 && r < 30) t = r === 21 ? 'veintiún' : VEINTI[r - 20];
    else if (r >= 30) {
        const u = r % 10;
        t = DECENAS_TODAS[Math.floor(r / 10)] + (u ? ' y ' + (u === 1 ? 'un' : UNIDADES[u]) : '');
    }
    return [CENTENAS[c], t].filter(Boolean).join(' ');
}

/**
 * Una cantidad en palabras, redondeada como la diria el locutor: de mil
 * para arriba, a dos cifras ("doce mil", no "doce mil trescientos
 * cuarenta y uno"). Apocopada, para ir delante de "creditos".
 */
function cifra(n) {
    n = Math.max(0, Math.round(Number(n) || 0));
    if (n >= 1000) {
        const mag = Math.pow(10, Math.floor(Math.log10(n)) - 1);
        n = Math.round(n / mag) * mag;
    }
    if (n === 0) return 'cero';
    if (n >= 1000000) return 'más de un millón de';
    const miles = Math.floor(n / 1000);
    const resto = n % 1000;
    const m = miles === 0 ? '' : miles === 1 ? 'mil' : menosDeMil(miles) + ' mil';
    return [m, resto ? menosDeMil(resto) : ''].filter(Boolean).join(' ');
}

/** Los nombres en antena: "Ana, Beto y Carla". */
function listaHablada(nombres) {
    const l = (Array.isArray(nombres) ? nombres : []).map((n) => nombreHablado(n)).filter(Boolean);
    if (l.length <= 1) return l[0] || 'unos pilotos';
    return l.slice(0, -1).join(', ') + ' y ' + l[l.length - 1];
}

function mayuscula(t) {
    return t ? t.charAt(0).toUpperCase() + t.slice(1) : t;
}

/**
 * La locucion de algo que ha hecho un piloto. `datos` segun el tipo:
 *   recompensa  {piloto, npc, creditos, sistema}
 *   criminal    {piloto, sistema}
 *   carga       {piloto, creditos, sistema}
 *   derribo     {piloto, asesino, sistema}
 *   dedicatoria {piloto, texto}
 * '' si el tipo no existe.
 */
function suceso(tipo, datos, ctx) {
    const lista = SUCESOS[tipo];
    if (!lista) return '';
    const d = datos || {};
    const npc = nombreHablado(d.npc, 'una nave pirata');
    const conArt = /^(un|una|el|la|los|las)\s/i.test(npc) ? npc : 'el ' + npc;
    const creditos = cifra(d.creditos);
    return mayuscula(rellena(elige(lista, 'suceso_' + tipo, ctx.memoria, ctx.azar), {
        piloto: nombreHablado(d.piloto),
        asesino: nombreHablado(d.asesino, 'otro piloto'),
        npc: conArt,
        Npc: mayuscula(conArt),
        sistema: sistemaHablado(d.sistema),
        creditos: creditos,
        Creditos: mayuscula(creditos),
        texto: String(d.texto || '').trim().replace(/[.\s]+$/, ''),
        pilotos: listaHablada(d.pilotos),
        mercante: nombreHablado(d.mercante),
        escolta: nombreHablado(d.escolta, 'su escolta'),
        propietario: nombreHablado(d.dueño, 'otro piloto'),
        origen: String(d.origen || 'el puesto'),
        destino: String(d.destino || 'su destino'),
        planeta: sistemaHablado(d.planeta || 'el planeta'),
    }));
}

/**
 * El boletin del mercado. `precios`: [{ore, ciudad, sistema, precio, base}],
 * la ciudad que mejor paga y la que peor de cada mineral (server.js). Se
 * cuenta lo que se sale de lo normal: lo que se paga muy por encima de su
 * precio base y, si la hay, una ciudad saturada. '' si no hay datos.
 */
function boletin(precios, ctx) {
    if (!precios || !precios.length) return '';
    const tira = ctx.azar || Math.random;
    const razon = (p) => p.precio / Math.max(1, p.base);
    const caros = precios.filter((p) => razon(p) >= 1.15).sort((a, b) => razon(b) - razon(a)).slice(0, 2);
    const baratos = precios.filter((p) => razon(p) <= 0.8).sort((a, b) => razon(a) - razon(b)).slice(0, 1);
    const d = (p) => ({ ciudad: p.ciudad, sistema: sistemaHablado(p.sistema), ore: p.ore, precio: cifra(p.precio) });
    const partes = [elige(BOLETIN_ENTRADA, 'bol_entrada', ctx.memoria, tira)];
    if (!caros.length && !baratos.length) partes.push(elige(BOLETIN_CALMA, 'bol_calma', ctx.memoria, tira));
    for (const p of caros) partes.push(rellena(elige(BOLETIN_CARO, 'bol_caro', ctx.memoria, tira), d(p)));
    for (const p of baratos) partes.push(rellena(elige(BOLETIN_BARATO, 'bol_barato', ctx.memoria, tira), d(p)));
    partes.push(elige(BOLETIN_CIERRE, 'bol_cierre', ctx.memoria, tira));
    return partes.join(' ');
}


// ------------------------------------------------------------ el tiempo
// El parte del tiempo (server/clima.js: Clima.pronostico): los episodios que
// vienen, o que siguen, en comarcas con pueblos. Sereno, un poco resignado.
const TIEMPO_ENTRADA = [
    'Y ahora, el tiempo. Que nadie se haga ilusiones.',
    'Vamos con el parte meteorológico, que es como el horóscopo pero se cumple.',
    'El tiempo en superficie, para quien todavía la pisa.',
    'Parte del tiempo. Lo leemos nosotros; lo sufren ustedes.',
];
const TIEMPO_VIENE = {
    tormenta: [
        'En {planeta} se espera una tormenta de polvo en {minutos} sobre {pueblos}. Cierren las escotillas y no se fíen del horizonte.',
        'Tormenta de polvo camino de {pueblos}, en {planeta}, en {minutos}. Si tienen que salir, salgan antes.',
    ],
    llovizna: [
        'Llovizna y bruma en {minutos} sobre {pueblos}, en {planeta}. Nada grave. Nada seco, tampoco.',
        'En {planeta}, {pueblos} tendrán bruma espesa en {minutos}. Vuelen por instrumentos o no vuelen.',
    ],
    ventisca: [
        'Ventisca en {minutos} sobre {pueblos}, en {planeta}. Los radares van a ver poco. Ustedes, menos.',
        'Se acerca una ventisca a {pueblos}, en {planeta}: llegará en {minutos}. El escáner del speeder se quedará medio ciego. Como todos.',
    ],
};
const TIEMPO_SIGUE = {
    tormenta: [
        'Sigue la tormenta de polvo sobre {pueblos}, en {planeta}. Le quedan {quedan}. Los pueblos ya tiran de la despensa.',
        'En {planeta}, {pueblos} siguen bajo la tormenta de polvo. Si alguien les lleva suministros, se lo pagarán bien.',
    ],
    llovizna: [
        'Continúa la bruma en {pueblos}, en {planeta}. Quedan {quedan} de no ver nada.',
    ],
    ventisca: [
        'La ventisca no afloja en {pueblos}, en {planeta}. Quedan {quedan}. Los radares, de vacaciones.',
        'Ventisca en curso en {planeta}, sobre {pueblos}. Los pueblos gastan más de lo que reciben. Es una forma de decir que necesitan carga.',
    ],
};
const TIEMPO_DESPUES = [
    'Cuando escampe, merece la pena dar una vuelta: el viento siempre deja algo al descubierto.',
    'Después de cada temporal aparece algo en el suelo. A veces es chatarra. A veces es otra cosa.',
    'Eso es todo. El tiempo, como el resto del universo, no acepta reclamaciones.',
    'Y recuerden: el clima no es personal. Solo lo parece.',
];
const TIEMPO_CALMA = [
    'El tiempo, sin novedad: en las comarcas con pueblos no se espera nada en la próxima media hora. Disfruten del aburrimiento.',
];

function minutosHablados(n) {
    const m = Math.max(0, Math.round(Number(n) || 0));
    if (m <= 1) return 'unos instantes';
    return numero(m) + ' minutos';
}

/**
 * El parte del tiempo. `lista`: Clima.pronostico ([{episodio, planeta,
 * pueblos, enMin, enCurso, quedaMin}]). Cuenta como mucho dos episodios;
 * '' si no hay nada que contar (vacio solo cuenta la calma si `calma`).
 */
function tiempo(lista, ctx, calma = false) {
    const tira = ctx.azar || Math.random;
    const l = (Array.isArray(lista) ? lista : []).slice();
    if (!l.length) return calma ? elige(TIEMPO_CALMA, 'tiempo_calma', ctx.memoria, tira) : '';
    // Primero lo que ya esta pasando, luego lo mas cercano; uno por planeta.
    l.sort((a, b) => (b.enCurso - a.enCurso) || (a.enMin - b.enMin));
    const vistos = new Set();
    const elegidos = [];
    for (const x of l) {
        if (vistos.has(x.planeta + x.episodio)) continue;
        vistos.add(x.planeta + x.episodio);
        elegidos.push(x);
        if (elegidos.length >= 2) break;
    }
    const partes = [elige(TIEMPO_ENTRADA, 'tiempo_entrada', ctx.memoria, tira)];
    for (const x of elegidos) {
        const grupo = x.enCurso ? TIEMPO_SIGUE : TIEMPO_VIENE;
        const frases = grupo[x.episodio];
        if (!frases) continue;
        const pueblos = (x.pueblos || []).slice(0, 3);
        partes.push(mayuscula(rellena(elige(frases, 'tiempo_' + (x.enCurso ? 'sigue_' : 'viene_') + x.episodio, ctx.memoria, tira), {
            planeta: sistemaHablado(x.planeta),
            pueblos: pueblos.length > 1 ? pueblos.slice(0, -1).join(', ') + ' y ' + pueblos[pueblos.length - 1] : (pueblos[0] || 'los pueblos'),
            minutos: minutosHablados(x.enMin),
            quedan: minutosHablados(x.quedaMin),
        })));
    }
    partes.push(elige(TIEMPO_DESPUES, 'tiempo_despues', ctx.memoria, tira));
    return partes.join(' ');
}


module.exports = {
    tiempo, TIEMPO_VIENE, TIEMPO_SIGUE,
    noticia, recordatorio, cierre, aviso, relleno, presentaciones, fijas,
    suceso, boletin, nombreHablado, sistemaHablado, cifra, SUCESOS,
    horaEnPalabras, numero, cuanto,
    RECORDATORIOS, CIERRES,
};
