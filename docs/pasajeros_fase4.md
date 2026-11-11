# Pasajeros — Fase 4: lo que pasa en ruta (plan, 03/11/2026)

Sigue a las fases 1 y 2 (encargo, confort, asientos y cuerpos) y a las
terminales (fase 6, adelantada). El riesgo que señalaron los árbitros de la
idea es la **monotonía**: un viaje se decide en el tablón y luego "solo se
vuela". Esta fase mete decisiones en mitad del vuelo, sin modelos nuevos.

> **Estado (03/11/2026): programada.** Lo que quedó distinto del plan:
> - **Servidor:** `viajeros.js` tiene un planificador por viaje (`c.ruta`): ocasiones cada 60-120 s, como
>   mucho `viajeros_ruta_max` (2) eventos y de uno en uno, nunca al final. La petición en curso sigue en
>   `c.desvio`, con `clase` desvio/bajada/urgencia, y se contesta con [6]/[7] (respondeDesvio). Nuevo:
>   `vuelvanAsientos`, `ladeo`, `pronostico` y `_fuerza` (solo bancos). En `juego/viajeros.js` están el
>   pronóstico (viento.js y clima.js en el rumbo, cada 10 s hasta 60 s), la vista (maravillas, o volar
>   bajo y despacio), el rumor (bases, ruinas, yacimientos y cuevas a menos de 80 km, con la zona
>   desplazada) y `c_viajeros_prueba` (NAVES_TEST_CAJAS=1).
> - **La urgencia** va al pueblo o terminal más cercano (todos tienen dispensario), no a la ciudad: así
>   se llega posándose como siempre.
> - **El ladeo** son dos cosas en los daños del IFCS (`juego/vuelo.js danosIFCS`): el lado de la
>   ventanilla sustenta menos (alaB/alaE, en vuelo de avión) y un **par por masa a un lado** nuevo
>   (`averia.cm` en toneladas, `averia_cm_alabeo`), que se nota también en estacionario. Está en
>   ifcs.js e IFCS.gd, y la paridad pasa.
> - **El árbitro** (tests/arbitro_viajeros_ruta.js) encontró que rechazar el desvío ganaba siempre (más
>   créditos por minuto y las mismas estrellas). Ahora decir que no a un desvío o a una bajada quita
>   una estrella a ese viajero.
> - **Cliente:** ViajerosHUD (línea de alerta, caja roja de urgencia, [5] con dos sentidos, ruta al
>   dispensario), PASAJE con la misma línea, cuerpos girados y foto del turista (ViajeroSentado
>   `ventana`), rumores en el Cuaderno (familia «Rumores», con su círculo de zona). Voces: 40 frases
>   nuevas en las 4 voces; tres frases nuevas de la IA de a bordo.
> - **Bancos:** tests/viajeros.js, arbitro_viajeros_ruta.js, ifcs_paridad (con `cm`) y
>   viajeros_ruta_real.js con fotos en _fotos_viajeros/ruta. Todos pasan.

## Lo que ya hay (fase 1) y se aprovecha

- **[5] Anuncio** ("abróchense"): amortigua los golpes durante unos segundos y
  tiene **credibilidad**. Si anuncias y no pasa nada, el siguiente vale menos.
- **[6]/[7] Desvío**: un viajero pide cambiar de destino y paga más. Pasa una
  vez por viaje, y si no contestas caduca a los 20 s.
- **Turista y maravilla**: el turista paga la vista si pasas cerca.
- **El IFCS ya sabe alabear la nave por un lado que pesa o sustenta menos**:
  son las averías `alaB`/`alaE`, que llegan al cliente por `danos` con paridad.
- **Las rachas son deterministas**: dependen de la posición y del reloj, y su
  fuerza depende del viento y del clima. Se pueden **predecir** por delante de
  la nave.

## Qué entra

### 1. Pronóstico de turbulencia (que anunciar sirva de algo)
- El servidor muestrea la fuerza de las rachas por delante de la nave, unos
  60 s en su rumbo y a su velocidad, y avisa si llega una zona fuerte. También
  avisa de las tormentas de `clima.js` en la ruta.
- **Cómo se ve**: un aviso en la tira "A bordo" y en la página PASAJE, del
  tipo "RACHAS FUERTES EN ~40 s", más una línea de la IA de a bordo. El aviso
  **no** amortigua nada: lo que amortigua es anunciar con [5] antes de entrar.
- Así la credibilidad del anuncio se convierte en una habilidad: anunciar
  cuando el pronóstico lo dice sube la confianza, y anunciar por anunciar la
  gasta.
- La alternativa es rodear la zona: más lento, pero sin golpes.

### 2. Turistas en la ventanilla (la nave se ladea)
- Cerca de una maravilla, un hito o una vista (costa, cañón, gigante
  gaseoso), los turistas y algún curioso **se levantan y se juntan en un
  lado**.
- **Lo que se nota en las manos**: el IFCS recibe un desequilibrio
  `alaB`/`alaE` proporcional a los kg en esa banda. La nave alabea hacia ese
  lado: en ASISTIDO compensa un 60 % y en REALISTA nada. Se reutiliza el
  camino de las averías, con la misma cuenta en el servidor y en el cliente.
- **Lo que se ve**: en la página PASAJE los cuerpos se giran e inclinan hacia
  la ventanilla. No andan, eso es la fase 3. En la tira "A bordo" sale
  "PASAJE A BABOR".
- **[5] cambia de sentido** mientras dure: "Vuelvan a sus asientos". Vuelven
  enseguida y el desequilibrio se va. Los turistas pierden algo de lo que
  pagaban por la vista, pero los demás lo agradecen. Si no se dice nada,
  vuelven solos al rato, y mientras tanto el miedoso sufre.
- La decisión: dejarles disfrutar (paga el turista) o volar recto (cómodos
  los demás).

### 3. Cambios de idea nuevos (además del desvío)
- **"Me bajo antes"**: un viajero pide bajarse en un pueblo o terminal que
  queda cerca de la ruta.
  - Si aceptas, hay que hacer una parada más. Él paga su parte proporcional y
    deja la plaza libre.
  - Si no, se enfada un poco.
  - Va por [6]/[7], igual que el desvío.
- **Urgencia médica**: un viajero se pone mal y hay que llevarlo a la **ciudad
  más cercana** (las ciudades tienen hospital) en pocos minutos.
  - Si llegas a tiempo, paga mucho y suma reputación.
  - El resto del pasaje lo vive según su tipo: el apurado se queja del rodeo
    y el tolerante lo entiende. Sus plazos se alargan lo que dure el rodeo.
  - Si rechazas o no llegas, es una mala reseña segura.
  - Es raro: como mucho uno de cada 15-20 viajes.
- Regla general: **un solo evento a la vez** y como mucho dos por viaje, nunca
  en los últimos 30 s antes de aterrizar.

### 4. Rumores (volar bien tiene premio)
- Si el viaje va tranquilo (confort alto un buen rato), un viajero
  charlatán cuenta algo: una guarida pirata, un pecio, un yacimiento, una
  ruina o una cueva.
- Se apunta en el **Cuaderno** (Mayús+R) como **zona aproximada**, igual que
  los rumores de bases nuevas. No da el sitio exacto, y en la zona se busca con
  el escáner o el speeder.
- Engancha el pasaje con salvamento, prospección y cuevas, que ya existen.

### 5. Voces y textos
- Frases nuevas para: pronóstico (IA de a bordo), ventanilla ("¡Mirad
  eso!"), "vuelvan a sus asientos" (respuestas), me bajo antes, urgencia (el
  enfermo y los demás) y rumores.
- Se graban con F5 en las 4 voces de viajeros (server/viajeros_voces/genera.js)
  y en la IA de a bordo.

### 6. Ajustes y bancos
- Todos los números nuevos van al grupo Viajeros del mando de ajustes:
  probabilidades, desequilibrio por kg, horizonte del pronóstico, pago de la
  urgencia, etc.
- **Árbitro de eventos** (tests/arbitro_viajeros_ruta.js), adversarial, con
  1.000 viajes simulados:
  - frecuencia por viaje;
  - nunca dos eventos a la vez;
  - ninguno al final del viaje;
  - lo que se gana o se pierde con cada decisión, para que ninguna opción
    gane siempre;
  - el anuncio con pronóstico vale más que el anuncio a ciegas.
- **Banco del alabeo**: con 3 turistas en la ventanilla, la nave alabea lo
  previsto en el servidor y en el cliente (paridad), y [5] lo corrige.
- **Banco en el juego real**: un viaje con fotos de la página PASAJE (cuerpos
  en la ventanilla), del aviso de rachas y del Cuaderno con el rumor.

## Qué no entra

- **Fase 3**: andar, levantarse de verdad o ir a la ventanilla andando. Aquí
  se giran en el asiento.
- **Fase 7**: fugitivo, contrabando en la valija y pirata infiltrado. Necesitan
  aduana y facciones.
- Que los jugadores pasajeros (a_bordo.js) voten o decidan algo.

## Orden de trabajo

1. Servidor: pronóstico de rachas, eventos nuevos en `viajeros.js` (con la
   regla de uno a la vez), ventanilla en `fxIFCS`/`danos` y rumores en el
   Cuaderno.
2. Árbitro de eventos y banco de paridad del alabeo.
3. Cliente:
   - avisos en ViajerosHUD y en la página PASAJE;
   - [5] con dos sentidos;
   - cuerpos girados hacia la ventanilla (ViajeroSentado);
   - [6]/[7] para los nuevos cambios de idea.
4. Voces F5.
5. Banco en el juego real con fotos y prueba del usuario.
