/**
 * ============================================================
 *  TORRE DE CONTROL: LO QUE DICE
 *
 *  Cintia, la controladora de todas las torres. Fraseologia de radio:
 *  corta, clara, de usted y sin exclamaciones. Profesional y serena, con
 *  algun toque seco cuando el piloto hace lo que no debe; nunca se rie de
 *  el como la IA de a bordo: esta trabajando.
 *
 *  SIN COLETILLAS CORTAS AL FINAL. F5 se come la ultima frase si es muy
 *  corta ("Buen viaje.", "Bienvenido."): se vio pasando todas por Whisper.
 *  Mejor unirla a la anterior o alargarla ("Le deseo un buen viaje.").
 *
 *  SIN CIFRAS. F5 las lee mal ("plataforma 1" sale como "plataforma un"),
 *  asi que nada de numeros: la plataforma es "la plataforma central" y el
 *  viento se dice con palabras.
 *
 *  Cada frase se dice en PIEZAS, una detras de otra, para que todo se
 *  pueda grabar de antemano:
 *
 *    cabecera  "contacto": "<piloto>, aqui torre de <ciudad>."
 *              "nombre":   "<piloto>, torre de <ciudad>."
 *    frase     una variante al azar del momento (fija: se pregraba)
 *    viento    en las autorizaciones, el parte de viento (fijo)
 *
 *  LA CABECERA NO SE DICE, SOLO SE LEE: va en el subtitulo delante de la
 *  frase. Es un texto distinto para cada piloto en cada ciudad, y grabarla
 *  en pleno juego pedia a F5 una sintesis por piloto y ciudad: con cientos
 *  de pilotos no daba abasto. Por eso las frases no deben depender de que
 *  se oiga el nombre: tienen que sonar bien solas.
 *
 *  MUCHAS VARIANTES, TODAS FIJAS: se pregraban una a una en segundo plano
 *  (index.js, `pregraba`) y al hablar se elige entre las que ya tienen voz,
 *  asi que anadir frases aqui no carga a F5 mientras se juega.
 * ============================================================
 */

const MOMENTOS = {
    // Entra en el espacio controlado de una ciudad.
    contacto: {
        cabecera: 'contacto',
        frases: [
            'Contacto radar. Solicite aterrizaje cuando esté listo.',
            'Le tenemos en radar. Avise cuando quiera aterrizar.',
            'Identificado en nuestro espacio. Quedo a la escucha para su aproximación.',
            'Contacto radar establecido. Pida autorización antes de acercarse a la plataforma.',
            'Bienvenido a nuestro espacio aéreo. Notifique intenciones.',
            'Le vemos. Si viene a aterrizar, pida autorización y le doy la senda.',
            'Le recibo con claridad. Entra en espacio controlado, notifique sus intenciones.',
            'Radar le identifica. Mantenga rumbo y altura hasta nueva instrucción.',
            'Buenas, le tengo en pantalla. Cuando quiera aterrizar, solicite pista.',
            'Entra en nuestra zona de control. Quedo a su disposición en esta frecuencia.',
            'Contacto confirmado. Le recuerdo que la plataforma solo se usa con autorización.',
            'Le tengo localizado en la aproximación. Avise si necesita plataforma.',
            'Espacio controlado de la ciudad. Esta frecuencia queda abierta para usted.',
            'Le sigo en radar. Si su destino es la ciudad, pida autorización de aterrizaje.',
            'Bienvenido. Tráfico tranquilo por ahora, solicite pista cuando le convenga.',
            'Recibido en nuestro espacio. No descienda sobre la plataforma sin autorización.',
        ],
    },
    // Pide aterrizar y la plataforma esta libre.
    autorizado: {
        cabecera: 'nombre',
        viento: true,
        frases: [
            'Autorizado a aterrizar en la plataforma central. Siga el pasillo luminoso.',
            'Autorizado a aterrizar. Plataforma central despejada. Siga las luces de aproximación.',
            'Pista libre. Autorizado a aterrizar en la plataforma central.',
            'Autorizado a aproximación y aterrizaje. Mantenga la senda de las luces.',
            'Plataforma despejada. Autorizado a aterrizar. Ajuste la senda con las luces del borde.',
            'Autorizado a aterrizar. Le espero en la plataforma central.',
            'Plataforma reservada a su nombre. Autorizado a aterrizar, siga las luces.',
            'Autorizado a aterrizar. Reduzca velocidad al entrar en el pasillo.',
            'Tiene la plataforma central. Autorizado a aproximación final.',
            'Autorizado a aterrizar. Baje con suavidad, la plataforma está despejada.',
            'Senda activada para usted. Autorizado a aterrizar en la plataforma central.',
            'Recibido, plataforma libre. Autorizado a aterrizar, mantenga el centro del pasillo.',
            'Autorizado a aterrizar. Las luces del pasillo ya están encendidas para usted.',
            'Plataforma central a su disposición. Autorizado a aterrizar, sin prisa.',
            'Autorizado a aterrizar. Vigile la deriva en el último tramo.',
        ],
    },
    // La plataforma estaba ocupada y se acaba de quedar libre.
    autorizado_espera: {
        cabecera: 'nombre',
        viento: true,
        frases: [
            'Gracias por la espera. Plataforma libre, autorizado a aterrizar.',
            'Ya puede. Plataforma central despejada, autorizado a aterrizar.',
            'Fin de la espera. Autorizado a aterrizar, siga el pasillo.',
            'La plataforma es suya. Autorizado a aterrizar.',
            'Plataforma despejada, gracias por su paciencia. Autorizado a aterrizar.',
            'Termina la espera. Le reservo la plataforma, autorizado a aterrizar.',
            'Ya ha salido el tráfico anterior. Autorizado a aterrizar en la plataforma central.',
            'Abandone el circuito de espera. Autorizado a aproximación y aterrizaje.',
            'Ahora sí. Plataforma central libre y autorizado a aterrizar.',
            'Le agradezco la espera. Pasillo encendido, autorizado a aterrizar.',
        ],
    },
    // Pide aterrizar y otra nave ocupa la plataforma.
    espera: {
        cabecera: 'nombre',
        frases: [
            'Plataforma ocupada. Mantenga en espera, le aviso en cuanto quede libre.',
            'Negativo, hay una nave en la plataforma. Haga un circuito de espera.',
            'Espere, por favor. La plataforma está ocupada. Le llamo yo.',
            'Plataforma ocupada. Mantenga altura y aléjese del pozo, no tardará mucho.',
            'Ahora mismo no es posible. Hay otra nave en la plataforma, mantenga en espera.',
            'Negativo por el momento. Mantenga circuito de espera, le doy prioridad en cuanto se libere.',
            'Plataforma en uso. Quédese en esta frecuencia, le aviso yo.',
            'Tengo la plataforma ocupada. Mantenga posición fuera del pasillo, por favor.',
            'Espera breve. Hay una nave despejando la plataforma, le llamo en cuanto termine.',
            'Recibido, pero la plataforma no está libre. Le pongo el primero de la cola.',
            'Mantenga en espera a distancia de la ciudad. La plataforma está ocupada.',
        ],
    },
    // Pide aterrizar teniendo ya autorizacion.
    ya_autorizado: {
        cabecera: 'nombre',
        frases: [
            'Ya está autorizado. Siga el pasillo luminoso.',
            'Su autorización sigue vigente. Plataforma central.',
            'Afirmativo, sigue autorizado. Le espero abajo.',
            'Confirmo, tiene autorización. Continúe la aproximación.',
            'Ya se la he dado. Plataforma central, siga las luces.',
            'Autorización en vigor. La plataforma le está esperando.',
            'Sigue autorizado a aterrizar. No necesita pedirlo otra vez.',
            'Afirmativo, nada ha cambiado. Continúe hacia la plataforma central.',
        ],
    },
    // La autorizacion caduca sin que haya aterrizado.
    caducada: {
        cabecera: 'nombre',
        frases: [
            'Su autorización ha caducado. Solicite de nuevo cuando esté listo.',
            'Cancelo su autorización por tiempo. Vuelva a pedirla si aún quiere aterrizar.',
            'Autorización vencida. La plataforma queda libre para otros.',
            'Ha pasado demasiado tiempo. Retiro la autorización, pida pista otra vez si la necesita.',
            'Le he retirado la reserva por tiempo. Solicite aterrizaje de nuevo cuando quiera.',
            'Autorización anulada. La plataforma no puede esperar indefinidamente.',
            'Su ventana de aterrizaje se ha cerrado. Vuelva a solicitarla cuando esté en aproximación.',
            'Libero la plataforma. Si sigue interesado, pida autorización de nuevo.',
        ],
    },
    // Baja sobre la plataforma sin permiso.
    intrusion: {
        cabecera: 'nombre',
        frases: [
            'No tiene autorización para la plataforma. Suba y solicite aterrizaje.',
            'Está en la zona de la plataforma sin autorización. Salga de ella, por favor.',
            'Atención, zona restringida. Solicite autorización antes de bajar.',
            'Nadie le ha autorizado a bajar ahí. Ganemos altura, por favor.',
            'Ascienda y aléjese de la plataforma. No tiene autorización para estar ahí.',
            'Atención, está descendiendo sin autorización. Interrumpa la aproximación.',
            'Le recuerdo que la plataforma necesita autorización. Abandone la zona y pida pista.',
            'No le tengo autorizado. Suba ahora mismo, por favor.',
            'Está ocupando espacio restringido. Ascienda y espere instrucciones.',
            'Interrumpa el descenso. Primero se pide pista, después se baja.',
            'Esto no es una aproximación autorizada. Salga de la zona de la plataforma.',
        ],
    },
    // Se posa con autorizacion.
    posado: {
        cabecera: 'nombre',
        frases: [
            'Toma confirmada. Sea bienvenido a la ciudad.',
            'Contacto con la plataforma confirmado. Bienvenido, la plataforma le baja al hangar.',
            'Aterrizaje registrado. Que tenga buena estancia.',
            'Ya está en tierra. Gracias por seguir la senda.',
            'Toma limpia. Bienvenido a la ciudad.',
            'En tierra y sin incidencias. Le bajamos al hangar, bienvenido.',
            'Aterrizaje confirmado. Puede apagar motores cuando quiera.',
            'Buena toma. La plataforma inicia el descenso al hangar.',
            'Toma registrada a su nombre. Disfrute de su estancia en la ciudad.',
            'Posado en la plataforma central. Gracias por una aproximación tan limpia.',
            'Confirmo contacto con la plataforma. Cierro su aproximación, bienvenido.',
            'Aterrizaje completado. Le paso al personal del hangar.',
        ],
    },
    // Se posa sin haber pedido permiso.
    posado_sin_permiso: {
        cabecera: 'nombre',
        frases: [
            'Ha aterrizado sin autorización. Queda anotado. La próxima vez, pida pista.',
            'Toma registrada, pero sin autorización. Le agradecería que avisara.',
            'Aterrizaje no coordinado. Esta vez ha salido bien. Avise la próxima.',
            'Veo que ha decidido aterrizar por su cuenta. Queda en el registro de la torre.',
            'Toma sin autorización. Le pido que en adelante solicite pista como todos.',
            'Ha bajado sin avisar. No ha pasado nada, pero podría haber pasado.',
            'Aterrizaje registrado sin permiso previo. Esta frecuencia existe por algo.',
            'Está en tierra, aunque nadie le ha dado pista. Lo anoto y seguimos.',
        ],
    },
    // Pide despegar estando posado.
    despegue: {
        cabecera: 'nombre',
        viento: true,
        frases: [
            'Autorizado a despegar con rumbo libre. Le deseo un buen vuelo.',
            'Despegue autorizado. Espacio despejado sobre la plataforma.',
            'Autorizado a despegar. Ascienda en vertical hasta salir del pozo.',
            'Puede despegar cuando quiera. Le deseo un buen viaje.',
            'Autorizado a despegar. Sin tráfico sobre la ciudad en este momento.',
            'Despegue autorizado. Suba en vertical y tome rumbo cuando deje atrás las torres.',
            'Espacio despejado. Autorizado a despegar, que tenga un buen vuelo.',
            'Autorizado a despegar. Mantenga la vertical hasta ganar altura.',
            'Recibido. Autorizado a despegar, rumbo a su discreción.',
            'Despegue autorizado. Gracias por su visita y buen viaje de regreso.',
            'Puede despegar. Le sigo en radar hasta que salga de nuestro espacio.',
            'Autorizado a despegar. Cuidado con el tráfico al cruzar el techo de la ciudad.',
        ],
    },
    // Despega sin haber pedido permiso.
    despegue_sin_permiso: {
        cabecera: 'nombre',
        frases: [
            'Despegue no coordinado. Le tenemos en radar. Avise la próxima vez.',
            'Le veo despegando sin autorización. Mantenga rumbo libre de tráfico.',
            'Despegue registrado. Sin aviso, pero registrado.',
            'Ha despegado sin pedir permiso. Ascienda en vertical y no se cruce con nadie.',
            'Despegue sin coordinar. La próxima vez, avise a la torre antes de encender.',
            'Le veo subir sin autorización. Lo dejo anotado, siga ascendiendo.',
            'Despegue por libre. Por suerte el cielo está tranquilo.',
            'No me ha pedido despegue, pero ya está en el aire. Mantenga la vertical.',
        ],
    },
    // Hay otra nave en la zona mientras se aproxima.
    trafico: {
        cabecera: 'nombre',
        frases: [
            'Atención, tráfico en la zona. Otra nave en nuestro espacio. Mantenga separación.',
            'Información de tráfico. Hay otra nave cerca. Vigile su altura.',
            'Precaución, tráfico en el área. Le aviso si se acerca.',
            'Tiene tráfico en nuestro espacio. Mantenga la vista fuera y el rumbo estable.',
            'Aviso de tráfico. Otra nave maniobra cerca de la ciudad, extreme la precaución.',
            'Hay más naves en la zona. Siga en el pasillo y no se desvíe.',
            'Tráfico en el sector. La plataforma sigue siendo suya, pero mire alrededor.',
            'Precaución, otra nave en las proximidades. Mantenga la separación.',
        ],
    },
    // Sale del espacio controlado.
    salida: {
        cabecera: 'nombre',
        frases: [
            'Abandona nuestro espacio controlado. Le deseamos un buen viaje.',
            'Sale de nuestra zona y deja libre la frecuencia. Que tenga un buen vuelo.',
            'Fuera de nuestro espacio. Le esperamos de vuelta cuando quiera.',
            'Deja de estar bajo el control de esta torre. Le deseamos un buen viaje.',
            'Sale de espacio controlado. Puede abandonar esta frecuencia, buen vuelo.',
            'Le pierdo en nuestro radar de aproximación. Que tenga un buen viaje.',
            'Fin del servicio de torre. Gracias por volar con nosotros.',
            'Ya está fuera de nuestra zona. Cuídese mucho ahí arriba.',
            'Cierro su seguimiento. Le deseo una buena travesía.',
            'Queda libre de nuestro control. Hasta su próxima visita a la ciudad.',
            'Abandona el espacio de la ciudad. Recibido, y que tenga buen vuelo.',
        ],
    },
    // Sale de la zona con actividad pirata reciente o una guarida cerca (emboscadas.js).
    salida_piratas: {
        cabecera: 'nombre',
        frases: [
            'Abandona nuestro espacio controlado. Atención: hay actividad pirata en las rutas bajas de la zona. Le recomendamos volar alto.',
            'Sale de nuestra zona. Le informo de emboscadas piratas recientes a baja altura. Precaución.',
            'Fuera de nuestro espacio. Tenemos avisos de piratas volando a ras de suelo por el sector. Vigile su cola.',
            'Deja nuestro control. Hay una guarida pirata activa en la región. Le deseamos un buen viaje, y prudencia.',
        ],
    },
    // Pide algo y no hay nada que pedir (lejos de cualquier ciudad).
    sin_torre: {
        cabecera: null,
        frases: [
            'No hay ninguna torre a su alcance.',
            'Sin respuesta. No hay ninguna torre de control al alcance de su radio.',
            'Frecuencia en silencio. Acérquese a una ciudad para hablar con su torre.',
            'Ninguna torre le recibe desde aquí. Está fuera de todo espacio controlado.',
        ],
    },
};

// El parte de viento: cambia por ciudad y por hora (index.js lo elige).
const VIENTOS = [
    'El viento está en calma.',
    'Viento flojo del norte.',
    'Viento flojo del sur.',
    'Viento flojo del este.',
    'Viento flojo del oeste.',
    'Viento moderado del oeste. Cuidado con las rachas.',
    'Sopla viento del norte, moderado y con rachas.',
    'Viento cruzado moderado. Corrija la deriva.',
    'Viento en calma y buena visibilidad sobre la ciudad.',
    'Viento flojo y variable. Nada que deba preocuparle.',
    'Viento moderado del sur, racheado en la vertical del pozo.',
    'Viento fuerte del este. Mantenga firme la corrección.',
    'Viento del noroeste, flojo, con alguna racha aislada.',
    'Viento del sureste, moderado y bastante constante.',
    'Calma total en superficie. Condiciones perfectas para la maniobra.',
    'Turbulencia ligera sobre los edificios. Viento flojo del oeste.',
];

/** Todas las piezas que no dependen de nadie: se pregraban. */
function fijas() {
    const lista = [];
    for (const m of Object.values(MOMENTOS)) lista.push(...m.frases);
    lista.push(...VIENTOS);
    return lista;
}

module.exports = { MOMENTOS, VIENTOS, fijas };
