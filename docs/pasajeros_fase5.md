# Pasajeros — Fase 5: a otro planeta y a otro sistema (plan, 03/11/2026)

Hasta ahora un encargo de viajeros va de un pueblo a otro **del mismo planeta**
(15-150 km). Esta fase abre los viajes largos:
- **a otro planeta o luna del sistema**: despegar, salir de la atmósfera,
  curvatura y entrar en la del otro;
- **a otro sistema**: además, el salto.

Y con ellos llegan el espacio, la aduana y la licencia.

> **Estado (03/11/2026): programada.** Lo que quedó distinto del plan:
> - **La gravedad:** cada muestra del IFCS lleva `g0`, la G de reposo con que se comparan los
>   viajeros (juego/vuelo.js): 1 en el aire de un planeta; en el vacío, la gravedad del sitio cerca de
>   un cuerpo sin aire y 0 lejos. Lleva también `ingr` (ingravidez): el miedoso pierde
>   0,05 pts/s y el turista gana 0,03.
> - **Ofertas:** `_nuevaOferta` usa `Contratos.ruta`. A otro planeta pagan 900 + 8 cr/km y a otro
>   sistema 900 + 2.900 por salto; el plazo es 2,2 veces lo estimado + 10 min. Piden reputación
>   10 / 25 y, a otro sistema, la licencia `pasaje` (8.000 cr, en `LICENCIAS`). Las tranquilas son
>   siempre locales.
> - **A otro sistema solo salen hacia sistemas que el servidor tiene cargados** (el inicio y los ya
>   visitados): en un servidor recién arrancado, ninguno.
> - **El salto y la aduana:** `cambiaDeSistema` llama a `saltoViajeros` (juego/viajeros.js), que
>   cobra el salto por tipo (miedoso 30, tranquilo 8, turista 5, apurado 0) y, si una de las dos
>   puertas es >= 0,8, pasa la aduana. La tasa (60 cr por viajero) se apunta en `c.aduana` y sale en
>   el recibo. Sin licencia, los encargos a otro sistema fallan como `retenido` y la guardia te marca.
> - **Árbitro** (tests/arbitro_viajeros_largos.js): con 7 cr/km la luna rendía el 88 % de un local, y
>   se subió a 8 (95 %). A otro sistema, el 101 %.
> - **Bancos:** viajeros.js (el vacío), arbitro_viajeros_largos.js y viajeros_salto_en_juego.js (un
>   salto de verdad con la palanca: siguen a bordo, el salto les cuesta y la aduana cobra). Se
>   grabaron 84 voces nuevas (el salto y despegar a medias).

## Lo que ya hay y se aprovecha

- **Los contratos de carga ya lo hacen** (contratos.js): reparto local 60 %,
  a otro planeta 30 % y a otro sistema 10 %, con distancia, plazo estimado y
  reputación mínima según el alcance (`_ruta`, `mundo.saltos`). El mundo de los
  contratos ya conoce los puestos de todos los sistemas cargados.
- **Aduana** (juego/contratos.js `aduana`): al saltar por una puerta de alta
  seguridad (>= 0,8) se escanea la bodega. **Licencias** que se compran en la
  terminal (`LICENCIAS`, hoy solo «peligrosas»).
- **Los viajeros viven en el servidor**, guardados por piloto, así que
  sobreviven al salto. Las plazas salen de los asientos colocados, que van con
  la ficha.

## El problema que hay que arreglar antes

**En el espacio se marearían sin parar.** El confort mide las G con la
aceleración que nota la nave (`gVer` del IFCS) y la compara con 1 g. En
estacionario sobre un planeta da 1, pero navegando en el vacío da 0, y para el
módulo eso es un tirón de 1 g permanente. Hay que comparar con la gravedad del
sitio (0 en el espacio). Así el empuje de los motores en el vacío cuenta como
G, pero flotar no.

## Qué entra

### 1. Encargos largos en el tablón
- Además de los locales, salen encargos **a otro planeta o luna** y, menos,
  **a otro sistema**. Mismo reparto que la carga, más local: 70 / 22 / 8 %, y
  solo si hay destinos.
- En las terminales, más a menudo y de terminal a terminal: la línea entre
  mundos.
- **Plazo** con la estimación de la carga (despegue, viaje, entrada, saltos).
  **Pago** por tramos: más por planeta y bastante más por sistema.
  **Reputación mínima** según el alcance.
- **En el tablón**: el destino con su planeta o sistema y una etiqueta
  («OTRO PLANETA», «OTRO SISTEMA · 2 saltos»), como en la carga.

### 2. Lo que se vive en el viaje largo
- **Ingravidez**: con el arreglo de arriba no cuenta como G. El miedoso se
  marea algo (poco confort por minuto en el vacío), y al turista le gusta un
  poco.
- **El salto**: como la curvatura, un coste fijo por tipo al entrar en el
  hiperespacio. El miedoso sufre, el apurado lo celebra y el turista mira por
  la ventanilla. Tiene frases y voces propias.
- **Reentrada**: las G de entrar en una atmósfera ya las mide el IFCS. Los
  eventos de la fase 4 (rachas, ventanilla, peticiones) siguen funcionando en
  el planeta de llegada. En el espacio no hay ventanilla de paisaje, pero
  queda una opción: pasar cerca de un planeta o un gigante gaseoso.
- **Los desvíos y bajadas** siguen siendo del planeta donde se está.

### 3. Aduana y licencia de pasaje
- **Licencia nueva, «Transporte interestelar de pasajeros»**, en la misma
  tienda de licencias. Hace falta para **aceptar** encargos a otro sistema
  (como la de peligrosas para la carga).
- **Aduana de pasaje**: al saltar por una puerta de alta seguridad con
  viajeros a bordo, el control cobra una **tasa por viajero** (sale en el
  recibo). Sin la licencia, se pierde la fianza de esos viajeros y la guardia
  te marca, igual que con la carga.
  - Esto solo pasa si se llevan viajeros a otro sistema por un hueco (por
    ejemplo, un encargo aceptado antes de perder la licencia).

### 4. Reconstruir tras el salto
- El cliente rehace a los viajeros sentados al llegar al sistema nuevo (la
  cabina se rehace con la nave).
- El seguimiento de la cabina (CONTRATOS y EVENTOS) y la tira «A bordo»
  muestran el destino con su sistema. El botón RUMBO lleva:
  - al planeta de destino, si está en el sistema;
  - a la puerta o la estrella del salto, si está en otro.

### 5. Bancos
- **tests/viajeros.js**:
  - el reparto de alcances;
  - plazo y pago por alcance;
  - en el vacío, flotar no resta confort y empujar sí;
  - el salto cuesta por tipo;
  - la licencia y la aduana.
- **Árbitro de economía** (arbitro_viajeros.js, ampliado): los viajes largos
  rinden por minuto lo mismo o algo más que los locales (en la línea de la
  carga), sin que ninguno gane siempre. Aceptar y abandonar uno largo sigue
  sin salir a cuenta.
- **Banco en el servidor real**:
  - un encargo a otro planeta: despegar, curvatura, posarse y cobrar;
  - otro a otro sistema: saltar (como el banco del salto con palanca) con los
    viajeros a bordo; siguen ahí al llegar, la aduana cobra y se cobra al
    posarse.
- **Banco en el juego real**: fotos de la cabina con el pasaje tras el salto
  y del tablón con las etiquetas.

## Qué no entra

- **Fase 7**:
  - fugitivos que esquivan la aduana, contrabando en el equipaje y el pirata
    infiltrado;
  - línea regular y otros jugadores a bordo.
- **Andar en vuelo**: en un viaje largo siguen sentados todo el rato.
- **Estaciones espaciales como destino**: solo pueblos y terminales en tierra.

## Orden de trabajo

1. El arreglo de la gravedad en el confort, con su prueba.
2. Encargos largos (reparto, plazo, pago, reputación) y frases del salto.
3. Licencia, aduana de pasaje y tasa en el recibo.
4. Cliente: etiquetas del tablón, destino con sistema, RUMBO a la puerta.
5. Árbitro de economía, banco del servidor real con salto y banco del juego
   real con fotos.
