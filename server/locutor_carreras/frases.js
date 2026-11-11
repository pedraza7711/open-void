/**
 * ============================================================
 *  EL LOCUTOR DE LAS CARRERAS (cantina «La Última Vuelta»)
 *
 *  Lo que dice el comentarista de la tele de la cantina. Tono de narrador
 *  deportivo de toda la vida, con oficio y entusiasmo, pero con humor
 *  ironico: sabe que esto son cuatro chatarreros dando vueltas a un
 *  pedregal y que el publico ha venido a perder dinero. Sin cifras (F5
 *  las lee mal) y con pocas exclamaciones.
 *
 *  Todo se graba DE ANTEMANO (genera.js) en client/assets/sonido/
 *  locutor_carreras/: el juego no llama a F5. Por eso:
 *
 *   - GENERICAS: frases sin nombre, para cualquier carrera.
 *   - POR PILOTO: las de los pilotos de la casa (salen de server/carreras.js,
 *     PILOTOS), una tanda por piloto con su nombre y su mote. Un jugador no
 *     tiene voz grabada: si es el favorito, el lider o el ganador, el
 *     locutor tira de la variante «_jugador» o «_generico», sin nombre.
 *
 *  {n} es el nombre y {m} el mote («el Topo», «Chispa»...).
 * ============================================================
 */

const { PILOTOS } = require('../carreras.js');

const GENERICAS = {
    // Se abren las apuestas (antes del favorito y de la cuota alta).
    apertura: [
        'Buenas noches, señoras y señores, y bienvenidos a otra carrera. Las apuestas están abiertas, y sus ahorros, en peligro.',
        'Se abre la ventanilla. Recuerden que apostar es un deporte de riesgo. Sobre todo para la cartera.',
        'Atención en la cantina, que se abren las apuestas. La casa les desea mucha suerte. La casa miente.',
        'Empezamos. Las máquinas ya aceptan su dinero, que es lo que mejor se les da.',
        'Muy buenas, aficionados. Tenemos parrilla, tenemos pista y tenemos su dinero a punto de cambiar de manos.',
        'Abrimos apuestas. Si alguna vez se han preguntado a dónde va su sueldo, quédense, que se lo enseñamos.',
        'Señoras y señores, la carrera está servida. Las cuotas, en el tablón. El arrepentimiento, después.',
        'Se abre el plazo para apostar. Como siempre, esto es un juego de habilidad. De la casa.',
    ],
    favorito_jugador: [
        'El favorito de las casas es un piloto de carne y hueso. La casa no sabe si alegrarse o preocuparse.',
        'Las cuotas señalan como favorito a un piloto de los de verdad. Veremos si aguanta la presión de tener público.',
        'Hoy el favorito no es de la casa. Un piloto de fuera, y con pinta de saber lo que hace. Eso dicen las cuotas, que nunca se equivocan, salvo cuando sí.',
    ],
    cuota_alta_jugador: [
        'Y la cuota más alta se la lleva un piloto de fuera. Para los románticos, y para los que no tienen nada que perder.',
        'Quien pague más es un valiente de los que vienen de la calle. Si gana, la cantina entera invita. Si pierde, también, pero con menos ganas.',
        'Al fondo de las cuotas, un piloto sin contrato con la casa. Las máquinas lo pagan como un milagro. Los milagros, aquí, se cotizan.',
    ],
    salida: [
        'Pilotos a la parrilla. Cinco segundos para la salida. Cierren las apuestas y abran los ojos.',
        'Se colocan en la parrilla. Motores en marcha, nervios a la vista y alguno ya rezando.',
        'Parrilla formada. Ahora sí, señores, ya no hay vuelta atrás. Ni para ellos ni para su dinero.',
        'Todos en su sitio. El semáforo se lo piensa, y nosotros con él.',
        'Momento de tensión en la parrilla. Alguno mira al cielo. Allí arriba no le van a ayudar.',
        'Se acabó lo que se daba en las ventanillas. Ahora hablan los motores.',
    ],
    verde: [
        'Verde. Arrancan.',
        'Y se apaga el rojo. Salen todos, unos con más ganas que otros.',
        'Salida limpia. Bueno, limpia para lo que es esto.',
        'Arrancan, y la cantina contiene el aliento. Y la bebida.',
        'Se abre el semáforo y allá que van, como si les persiguiera el cobrador.',
        'Verde en la pista. Que empiece el espectáculo, y que acabe pronto el sufrimiento.',
    ],
    lider_generico: [
        'Cambio en cabeza. Hay nuevo líder, y no es de la casa. Aquí alguien está sudando.',
        'Un piloto de fuera se pone primero. Los corredores de la casa se miran unos a otros.',
        'Atención, que lidera un piloto de los de verdad. El tablón no se lo esperaba, y yo tampoco.',
        'Nuevo líder. Las cuotas decían otra cosa, pero las cuotas no conducen.',
    ],
    adelanta_generico: [
        'Adelantamiento entre los de arriba. Esto se mueve.',
        'Cambio de posiciones en la cabeza. Alguien se ha dormido en la curva.',
        'Hay movimiento delante. Unos ganan un puesto y otros pierden dinero.',
        'Adelanta un piloto de fuera, y lo hace con descaro. Me gusta.',
    ],
    ultima_generico: [
        'Campana. Última vuelta. Lo que no hayan hecho ya, ya no lo hacen.',
        'Última vuelta, señoras y señores. Aprieten los vasos.',
        'Entramos en la última vuelta con un piloto de fuera en cabeza. La casa, con la mano en el pecho.',
        'Se escucha la campana. Última vuelta, y aquí no se mueve nadie de su silla.',
    ],
    gana_jugador: [
        'Y gana un piloto de carne y hueso. La casa aplaude, porque no tiene otro remedio.',
        'Victoria para un piloto de fuera. Los de la casa ya están buscando excusas, y tienen muchas.',
        'Bandera a cuadros para un piloto de los de verdad. Hoy el dinero no ha ido a donde suele.',
        'Gana un piloto de fuera. Que alguien le invite a algo antes de que se lo gaste en otra carrera.',
    ],
    premio_nadie: [
        'Y en las máquinas, nadie ha acertado. La casa se lo queda todo. Como estaba previsto.',
        'Ningún acertante. El dinero se queda en casa, que es donde mejor está.',
        'Nadie cobra hoy. No se lo tomen a mal: piensen que han hecho un donativo al deporte.',
        'Cero acertantes. La casa agradece su generosidad y les espera en la próxima.',
        'Ni uno solo ha acertado. Si les sirve de consuelo, la casa tampoco lo esperaba. Bueno, sí.',
    ],
    premio_uno: [
        'Y tenemos un acertante en la cantina. Enhorabuena. Disfrútelo, que no se repite.',
        'Alguien cobra hoy. Que nadie se acerque a su mesa a pedir prestado.',
        'Un afortunado se lleva el premio. La casa lo apunta en su lista de personas a vigilar.',
        'Premio para uno de ustedes. Los demás, a mirar y a aprender. O a volver a apostar.',
        'Tenemos ganador en las máquinas. Lo verán sonreír. Es un fenómeno raro, aprovechen.',
    ],
    premio_varios: [
        'Varios acertantes en la cantina. Hoy la casa pierde, y lo dice con la boca pequeña.',
        'Cobran unos cuantos. La próxima ronda la pagan ellos, que lo sepan.',
        'Hay reparto de premios. Mal día para la casa, buen día para la barra.',
        'Varios afortunados. Por una vez, el dinero viaja en la dirección correcta.',
        'Unos cuantos cobran. La casa ya está revisando las cuotas, por si acaso.',
    ],
    // Cuando lleva rato sin decir nada en plena carrera.
    relleno: [
        'Ritmo altísimo en pista. Y en la barra, también.',
        'Recordamos a los presentes que gritarle a la pantalla no hace que el speeder vaya más rápido. Lo hemos comprobado.',
        'Qué manera de rozar las paredes. Alguien va a tener una conversación seria con su mecánico.',
        'Las gradas, a reventar. Bueno, a reventar de polvo.',
        'Desde aquí se ve cómo alguno toma las curvas con fe. Solo con fe.',
        'Si el circuito pudiera hablar, pediría que lo dejaran en paz.',
        'Carrera intensa. Las apuestas, más intensas todavía.',
        'Vemos al dron sufriendo para seguirlos. El dron, por cierto, no cobra horas extra.',
        'Hay pilotos que conducen y hay pilotos que sobreviven. Hoy tenemos de los dos.',
        'Aviso para los que acaban de llegar: no, no es demasiado tarde para lamentar su apuesta.',
        'Velocidad punta en la recta. Si alguien se pregunta si esto es seguro, la respuesta es no.',
        'Seguimos en directo. Los pilotos, con el corazón en la boca. El público, con la bebida en la mano.',
        'La telemetría dice que van muy rápido. Gracias, telemetría.',
        'Bonita carrera. Lástima que uno solo vaya a cobrar. Y no será usted.',
    ],
};

// Por piloto: [frase, frase...] con {n} y {m}.
const POR_PILOTO = {
    favorito: [
        'El favorito de las casas es {n}. Las máquinas lo pagan tan poco que casi da vergüenza apostarle.',
        'Las cuotas lo tienen claro: {n}, a quien en el paddock llaman {m}, sale como favorito.',
    ],
    cuota_alta: [
        'Y la cuota más alta es para {n}. Si gana, se jubilan ustedes. Si no, lo de siempre.',
        'Para los que viven al límite, {n}, {m}, paga lo que nadie más se atreve a pagar. Por algo será.',
    ],
    lider: [
        '{n} se pone en cabeza. Y la cantina, de pie.',
        'Nuevo líder: {n}. {m} manda en la carrera, al menos de momento.',
    ],
    adelanta: [
        'Adelanta {n}. Limpio, rápido y sin pedir permiso.',
        'Ojo a {n}, que pasa por el hueco que no había. {m} está con ganas.',
    ],
    ultima: [
        'Campana. Última vuelta, y en cabeza va {n}.',
        'Última vuelta. {n} lidera, y {m} no va a regalar nada.',
    ],
    gana: [
        'Bandera a cuadros. Gana {n}. Unos lo celebran, y la mayoría lo pagan.',
        '{n} cruza la meta en primer lugar. {m} se lleva la carrera, y alguno de ustedes, un disgusto.',
        'Victoria para {n}. Lo dijeron las cuotas, o no lo dijeron, eso ya depende de su apuesta.',
    ],
};

/** Todas las frases a grabar: [{evento, piloto, texto}]. */
function todas() {
    const out = [];
    for (const [evento, lista] of Object.entries(GENERICAS)) {
        for (const texto of lista) out.push({ evento, piloto: '', texto, plantilla: texto });
    }
    for (const [nombre, mote] of PILOTOS) {
        for (const [evento, lista] of Object.entries(POR_PILOTO)) {
            for (const t of lista) out.push({ evento, piloto: nombre, mote, plantilla: t, texto: t.replace(/\{n\}/g, nombre).replace(/\{m\}/g, mote) });
        }
    }
    return out;
}

module.exports = { GENERICAS, POR_PILOTO, todas };
