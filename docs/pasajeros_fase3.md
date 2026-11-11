# Pasajeros — Fase 3: embarque andando (plan, 03/11/2026)

Sigue a las fases 1, 2 y 4 y a las terminales. Hasta ahora los viajeros
**aparecen sentados** al embarcar y **se esfuman** al bajar. En esta fase se
les ve llegar: hacen fila en la terminal, cruzan la plaza, suben por la
rampa, recorren la bodega hasta su asiento y se sientan. Al llegar al destino
se levantan y hacen el camino al revés.

> **Estado (03/11/2026): programada.** Lo que quedó distinto del plan:
> - **Servidor:** `camino_nave.js` (rejilla de 25 cm, relleno para validar y A\* suavizado: 0,9 ms por
>   asiento). Hay dos reglas nuevas: `asiento_sin_camino` en deco_nave.valida y `corta_el_paso` en
>   bodegas.validaCaja. `viajeros.js`: estados `embarcando`/`desembarcando` con `v.anda` (tiempos en ms
>   del servidor y el camino), `andando()` cada segundo (acaba, o despega a medias: se quedan en el
>   andén, se sientan de golpe con susto o vuelven a su asiento). Sin `opciones.andando` todo sigue al
>   instante (los bancos de antes). El punto de pie delante del asiento está a 0,42 m (donde quedan los
>   pies sentado).
> - **Sentarse y levantarse sin animación nueva:** «Levantarse» es incorporarse del suelo y no sirve.
>   ViajeroSentado mezcla hueso a hueso la pose sentada con la toma «Idle» (`levanta` de 0 a 1) y sube la
>   cadera encima de los pies. Andando, el mismo nodo pasa a `modo = "andando"` (el avatar con
>   Caminar).
> - **El paso:** la toma «Caminar» avanza 0,62 m/s, no los 1,6 que supone AvatarPersonaje (todos los
>   avatares del juego patinan un poco por eso; aquí se corrige solo para los viajeros). Andan a
>   1,0 m/s, arrancando y frenando en 0,7 s.
> - **La rampa se abre sola** mientras suben o bajan (ShipController `_viajeros_andan`), aunque el piloto
>   siga a los mandos.
> - **La fila** va detrás del pie de la rampa, en su línea (3 m + 0,8 por persona).
> - **Hecho después (03/11/2026, lo pendiente):**
>   - **Terminales:** los que embarcan esperan sentados en un banco libre al aire libre (el quinto valor
>     de `vida.sentados` marca bancos, asientos y marquesinas; las salas no), se levantan y van a la
>     rampa pisando la plaza (`viajeros_terminal_fila_m` 16 m; el cliente ajusta el paso al banco que
>     le toca).
>   - **El speeder guardado** es obstáculo del camino (bodegas.json, `carga.speeder`).
>   - **El paso de todos los avatares:** «Caminar» es asimétrica. Con el pie izquierdo apoyado avanza
>     0,60 m/s y con el derecho 1,05, y AvatarPersonaje ajusta el ritmo al pie que apoya
>     (`_paso_caminar`). Era 1,6 para todo. Correr y Sprint siguen igual (no se pudieron medir bien). Los
>     paseantes de los pueblos andan a 0,8-1,2 m/s.
> - **Sigue sin hacer:** fuera no se esquivan los trastos del pueblo.
> - **Bancos:** tests/camino_nave.js, viajeros.js, viajeros_en_juego.js (embarque andando),
>   client/tests/arbitro_andar_viajeros.gd (pies, saltos, cadera; la toma arrastra el pie izquierdo
>   5-7 cm por paso, límite 9 cm) y viajeros_andar_real.js con fotos en _fotos_viajeros/andar (50 fps con
>   cuatro andando). Los de las fases 2 y 4 siguen pasando.

## Lo que ya hay y se aprovecha

- **Avatares** (AvatarPersonaje.gd) con 33 animaciones. Entre ellas está
  **Caminar**, y `mueve()` ya ajusta la velocidad de la animación al paso
  (1,6 m/s), así que los pies no patinan en recto.
- **Levantarse** existe en el catálogo (mocap, 5,4 s), pero nadie la usa
  todavía.
- **Sentarse** solo existe como bucle. **No hay animación de sentarse**:
  habrá que hacerla.
- Los paseantes de los pueblos ya andan por rutas: avanzan por una
  polilínea, giran suave y toman la altura del suelo.
- El interior de la nave tiene su marco: el umbral de la rampa es el (0, 0, 0)
  y el suelo está a 0,08. El pie de la rampa queda a unos 7,7 m hacia atrás.
  Los asientos con su hueco delante ya los da el servidor
  (`deco_nave.js frenteDe`).
- Los cuerpos sentados (ViajeroSentado) ya van pegados al casco, en vuelo y a
  pie.
- **Lo que falta del todo**:
  - **caminos dentro de la nave**: no hay navmesh ni rejilla;
  - **la regla de que desde la rampa se llegue a cada asiento**;
  - **un árbitro de pies que patinan** para humanos.

## Qué entra

### 1. El camino hasta cada asiento (servidor, con la misma cuenta en el cliente)
- Un módulo nuevo, `server/camino_nave.js`: una **rejilla de 25 cm** del
  suelo de la nave (las salas de bodegas.json), donde los muebles de
  decoración y las cajas son obstáculo, con un margen para los hombros.
  Calcula con **A\*** el camino del umbral al hueco de delante de cada
  asiento, y lo suaviza en pocos puntos.
- **Regla nueva al colocar** (modo decoración): un asiento sin camino desde la
  rampa no se puede poner (`asiento_sin_camino`). Tampoco se puede poner un
  mueble ni estibar una caja que deje a un asiento sin camino.
- El camino viaja con cada viajero (`camino`, en el marco del interior), así
  que el cliente no lo calcula: solo lo anda.

### 2. Los tiempos los manda el servidor
- Estados nuevos: `esperando → embarcando → a_bordo` y
  `a_bordo → desembarcando → bajado`.
- **Embarque**: al posarse en el origen (no hace falta estar a los mandos),
  salen en fila, uno cada ~1,5 s. Cada viajero tiene su `llegaS`, calculado
  con lo que mide su camino (fuera y dentro) a 1,3 m/s más lo que tarda en
  sentarse. Su plaza está reservada desde que sale de la fila.
- **Si despegas a medias**:
  - los que aún están fuera se quedan en el andén (siguen esperando, y se
    quejan);
  - los que van de pie dentro se agarran como pueden: se sientan de golpe y se
    llevan un susto que les baja el confort y no se recupera.
  - Despegar con la rampa llena se paga.
- **Desembarque**: al posarse en el destino se levantan, bajan andando y van
  hacia la terminal. El encargo se liquida cuando ha bajado el último. Si
  despegas mientras bajan, los que siguen dentro vuelven a su asiento,
  enfadados.
- Los tiempos corren con el reloj del servidor. El cliente coloca a cada uno
  por el tiempo que lleva andando, así que dos pilotos que miren lo ven igual
  y entrar o salir de la nave no lo reinicia.

### 3. Fuera: la fila y la plaza
- **La fila** se forma en el borde de la pista, del lado de la rampa y mirando
  a la nave, con una separación de 0,8 m entre cada uno.
- **En las terminales** los que esperan salen de los bancos y salas: los
  sentados de la terminal se levantan y van a la fila. En los pueblos salen de
  la puerta de la terminal de encargos.
- **El tramo de fuera** va de la fila al pie de la rampa y es una línea con la
  altura del suelo de la plaza. Después sube la rampa: la pendiente la da el
  propio casco.

### 4. Dentro: la bodega y el asiento
- Andan el camino del servidor dentro de la nave, ya sea el casco en vuelo o
  la copia del interior a pie, con los mismos marcos que los cuerpos sentados.
- **Sentarse (animación nueva)**: llegan delante del asiento, se giran de
  espaldas a él y bajan la cadera hasta la plaza en ~1,2 s, mezclando la pose
  de pie con la pose sentada de PoseSentada. Hay dos caminos y se queda el
  que pase el árbitro:
  - IK de cadera y rodillas;
  - **Levantarse al revés**.
- **Levantarse**: la animación que ya hay, recortada a ~2 s (el mocap tarda en
  arrancar), y de ahí a andar.
- **Se apartan**: si dos se cruzan en un pasillo estrecho, el que va hacia
  dentro espera. Es una cola por tramos de la rejilla, sin física.

### 5. Bancos
- **tests/camino_nave.js**:
  - con la bodega vacía hay camino a todo;
  - un mueble que corta el pasillo deja sin camino a lo de detrás y la regla
    lo rechaza;
  - la misma rejilla da el mismo camino en el cliente;
  - y es rápido: menos de 2 ms por asiento.
- **Árbitro de pies** (client/tests/arbitro_andar_viajeros.gd), con el mismo
  espíritu que los de las criaturas. Mide en cada fotograma los huesos de los
  pies de verdad y falla si:
  - un pie apoyado se desliza más de 3 cm por paso;
  - un pie se mete por debajo del suelo o de la rampa;
  - alguien atraviesa un mueble o a otro viajero;
  - al sentarse, la cadera no acaba en la plaza (como el árbitro de la pose
    sentada);
  - hay un salto de pose al pasar de andar a sentarse o de levantarse a andar.
- **tests/viajeros.js**: estados, tiempos, despegar a medias y desembarque.
- **Banco en el juego real** con fotos y un vídeo corto: la fila, la rampa, la
  bodega, sentarse y levantarse, con la nave en un pueblo y en una terminal.
  Más los fps con 8 viajeros andando.

## Qué no entra

- **Andar con la nave en vuelo** (ni el piloto ni ellos): sigue sin poder
  hacerse (`conexiones.js`).
- **Que lo vean otros jugadores desde fuera**: solo lo ve el piloto dueño y
  los pasajeros jugadores que van a bordo.
- **Animaciones nuevas en Blender**: se hace con las del catálogo y con IK.
- **Equipaje**.

## Orden de trabajo

1. `camino_nave.js` y la regla de colocación, con su banco.
2. Estados y tiempos en `viajeros.js` (embarque, desembarque, despegar a
   medias) y que se envíen.
3. Cliente:
   - el que anda (un `ViajeroAndando` que sigue el camino con Caminar);
   - sentarse y levantarse;
   - la fila de fuera, y en las terminales salir de los bancos.
4. Árbitro de pies y ajustes hasta que pase.
5. Banco en el juego real con fotos y vídeo; prueba del usuario.
