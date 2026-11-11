# Transporte de pasajeros — idea (borrador 2, 31/10/2026)

Gameplay de "micro de larga distancia" pero espacial: subís viajeros en un pueblo
y los llevás a otro pueblo, a la luna o a otro sistema. Lo que cambia respecto
al borrador 1 sale de dos árbitros adversariales (diseño y código), resumidos
al final.

## La idea en una frase
Es el único modo del juego donde **lo que llevás te juzga**: el vuelo realista
deja de ser un obstáculo y pasa a ser lo que vendés.

## 1. El ciclo de un viaje
1. En el pueblo, el tablero muestra encargos de viajeros: destino, distancia,
   otro planeta/sistema, plazo, pago y **qué quiere cada uno**.
2. Aceptás pagando una **fianza por plaza** (se pierde si abandonás).
3. Embarque: los viajeros suben por la rampa y se sientan en su plaza.
4. Viaje: la decisión central es **rápido y brusco** (curvatura, atajos,
   maniobras fuertes) o **lento y cómodo** (vuelo manual suave, rodeos).
5. Algo cambia en ruta (ver 4).
6. Al llegar: **parte de vuelo** (gráfico de G y rachas con la marca de cada
   queja), la reseña de cada viajero y el pago.

## 2. Viajeros con deseos que chocan (el corazón del modo)
No hay un solo número de confort; cada viajero quiere una cosa:
- **Apurado**: paga por llegar antes, aguanta los tumbos.
- **Miedoso**: exige suave; las G y las rachas le restan mucho.
- **Turista**: quiere pasar por una maravilla o un hito; paga la vista.
- **Callado / tolerante**: el de relleno; los primeros encargos del novato son
  de este tipo.
Con tres tipos a bordo, la ruta es un compromiso negociado y no "volar suave".

El confort se oye y se ve antes que leerse en una barra: cuchicheos, el
miedoso que reza, el chico que pregunta, gente agarrada al apoyabrazos,
aplausos al aterrizar suave. Las voces, pregrabadas con F5.

## 3. Lo que pasa en ruta (eventos que rompen el plan)
- **Cambio de idea**: "me bajo antes", "llevame a otro lado, pago doble",
  "está naciendo un bebé" (urgencia).
- **Turbulencia anunciada**: el anuncio sirve solo si va ANTES (se lee el
  pronóstico del clima); avisar después no amortigua nada.
- **Turistas que se juntan en una ventanilla**: la nave se ladea (centro de
  masa lateral) hasta que anunciás "vuelvan a sus asientos". El centro de
  masa se nota a propósito en este momento y no como castigo invisible.
- **Viajero que cuenta un rumor** (yacimiento, guarida, pecio): alimenta el
  salvamento y la prospección.
- Más adelante: fugitivo que quiere evitar la aduana, contrabando en una valija,
  pirata infiltrado. Con consecuencias que quedan: la torre te marca e
  inspecciona, reputación por facción, el fugitivo vuelve como contacto del
  director, y si el pirata gana se lleva la nave a una guarida (arco de rescate).

## 4. Asientos
- Muebles dentro de la Laborer (sistema `deco_nave` que ya existe) con
  **anclas de plaza**. Realista: **4-8 plazas, quitándole bodega**. Es una
  elección de oficio: más viajeros o más carga.
- Reglas del servidor: desde la rampa tiene que haber paso libre a cada plaza;
  los asientos no pueden pisar las zonas de estiba.
- Tipos al principio: banco (barato) y butaca. Cápsula y VIP, más adelante.

## 5. Ruta en pantalla
- **Chárter** (lo normal): baliza de destino, hora estimada contra el plazo y
  el aviso de riesgo del tramo (viento, emboscadas). El camino lo elegís vos.
- **Línea regular**: no es un modo aparte sino una **franquicia que se gana**:
  N viajes con buena reputación en el mismo corredor. Da viajeros recurrentes
  (la abuela de los martes) y VIP.

## 6. Economía y antiabuso
- Pago = tarifa base por distancia × clase de plaza × resultado (plazo y
  deseos cumplidos). Propina única al final, sacada del pago, nunca por
  aterrizaje.
- **Tarifa fija de embarque** que se come los tramos cortos; poca demanda entre
  pueblos cercanos (van en speeder). Tope de encargos por par de pueblos y hora.
- **Fianza por plaza**: abandonar la pierde; el viajero varado se vuelve un
  incidente del director que otro jugador puede rescatar.
- Rinde menos por kg que la carga y más por habilidad y riesgo; se puede
  combinar (viajeros en el habitáculo y cajas en la bodega).
- Los apeaderos sin protección pagan más: el riesgo de piratas va en el precio.

## 7. Multijugador (después de que el piloto solo se divierta)
- Jugadores como pasajeros (ya existe `a_bordo.js`): sus reseñas pesan poco;
  la reputación sale de los NPC y de datos medidos. Rampa trabada en vuelo.
  Expulsar en tierra es gratis.
- El pasajero jugador puede ser tripulante: torreta o copiloto que lee el viento.
- Si el piloto muere: los pasajeros jugadores reaparecen en el origen sin perder
  nada; el piloto pierde fianza y estrellas; seguro de pasaje opcional.

## 8. Límites del código (confirmados)
- **No se puede andar por la nave propia en vuelo**: al levantarse en el aire la
  nave se para en seco (`server/juego/conexiones.js:850`). En la v1 el piloto
  anuncia desde el asiento y se atiende a pie solo posado. Andar en vuelo sería
  un proyecto aparte.
- **Un pueblo tiene una sola pista** (radio 20 m en una plaza de 44,
  `server/pueblos.js:45`); la Laborer mide unos 38 m. Varios andenes no caben
  sin rehacer los 5 generadores de pueblos. La v1 usa la terminal y la pista
  que ya tienen.
- **La curvatura y el aterrizaje automático no pasan por el IFCS**: no hay G
  medidas ahí. El confort de la curvatura va por regla (coste fijo según el
  modo), el resto se mide con las `muestras` de G del servidor
  (`server/juego/vuelo.js:363`).
- **El salto y el cambio de sistema rehacen la nave**: los viajeros tienen que
  vivir en el servidor (como las cajas) y reconstruirse al llegar; durante el
  salto, siempre sentados.
- Los viajeros NO van en `ships` (se difundirían a todo el sistema): registro
  propio, solo al dueño y a quien esté dentro. Nombre en código: `viajero`
  (`pasajero` ya se usa en 15 sitios).
- Animaciones: solo existe "Sentarse" en bucle; levantarse, agarrarse, aplaudir
  y vomitar hay que hacerlas.
- El kit `tp_` heredaría el fallo de color sRGB: arreglarlo en el script antes.

## 9. Fases (corregidas)
1. **Encargo sin cuerpos**: viajeros como "carga viva" en el servidor, contrato
   entre dos pueblos existentes, deseos que chocan, masa en el IFCS, confort por
   las G medidas, parte de vuelo y reseña. **Prueba de fuego: 10 viajes seguidos
   por el mismo corredor. Si el 10 no se siente distinto del 1, se replantea
   antes de modelar nada.**
2. **Asientos y cuerpos sentados**: piezas con anclas de plaza, avatares
   sentados quietos (como `PilotoSentado`), voces de reacción.
3. **Embarque andando**: fila, rampa, pasillo, plaza; animaciones de levantarse
   y sentarse con árbitro antipatinaje.
4. **Eventos en ruta**: cambios de idea, ventanilla que ladea, anuncios previos,
   rumores.
5. **Otro planeta y otro sistema**: reconstrucción tras el salto, aduana y
   licencias (`server/juego/contratos.js:98`).
6. **Terminales propias** (kit `tp_`, varios andenes): solo si lo anterior
   funciona; empezar por un bioma.
7. **Dilemas, recurrentes, línea regular y multijugador**.

Recortado o postergado: cápsula de sueño (el salto es corto), limpiar el vómito
como mecánica (queda en reseña y propina), baño/expendedora/pantalla (mejoras de
mueble), empresa y gremio de transporte (se enganchan con lo que ya hay).

## 10. Veredicto de los árbitros
- **Diseño — riesgo de monotonía 7/10.** El fallo de fondo: el borrador 1 era
  una lista de rasgos sin decisión en el viaje, y con la curvatura (441 km en
  81 s) el problema no es llenar tramos largos sino que casi no hay viaje.
  De ahí salen los deseos que chocan, el "rápido y brusco o lento y cómodo" y
  los cambios en ruta.
- **Técnico — dificultad 7/10** (8 si se anda en vuelo). Se reutiliza mucho:
  contratos con plazo y liquidación, cajas persistentes, G por subpaso en el
  servidor, `deco_nave`, avatares con "Sentarse", el marco del interior que
  acompaña a la nave. Lo caro: andar en vuelo, el salto, la pista única y que
  no existan asientos con plazas.

## Preguntas abiertas
- ¿Tono con humor (aplausos, el que reza) o más sobrio?
- ¿Solo humanos o varias especies con necesidades distintas?
- ¿Solo la Laborer o más adelante una nave de pasaje en el astillero?
- ¿Andar en vuelo vale un proyecto aparte, o se queda en "posado"?
