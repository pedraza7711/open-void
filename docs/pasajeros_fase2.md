# Pasajeros — Fase 2: asientos y cuerpos sentados (plan, 03/11/2026)

Sigue a la Fase 1 (docs/pasajeros_fase1.md, programada). Se arranca sin la
prueba de fuego de los 10 viajes: el usuario lo decidió así. Si al jugarla
el viaje resulta monótono, el problema está en la Fase 1, no aquí.

> **Estado (03/11/2026): programada.** Lo que quedó distinto del plan:
> - **Servidor:** server/deco_nave.js (frenteDe, zonasDeAsientos, plazasDe,
>   ocupadas), bodegas.js (las cajas esquivan asientos y su hueco),
>   viajeros.js (plaza y clase al embarcar, sensibilidad y tarifa por clase,
>   FRASES ampliadas y `charla`), juego/viajeros.js (asientos y piezas en
>   s_viajeros, regalo, s_viajeros_cabina a los pasajeros jugadores) y
>   ajustes `viajeros_plazas_max`, `viajeros_asiento_frente` y
>   `viajeros_plaza_sens_*`/`viajeros_plaza_tarifa_*`. `viajeros_plazas` pasa
>   a ser el tamaño máximo de un encargo.
> - **Kit:** tools/blender_decoracion_pasaje.py (con `SOLO_PREFIJOS` en
>   blender_decoracion.py para rehacer solo esas piezas). La plaza quedó 14 cm
>   por delante del respaldo (con 11 la espalda se metía: árbitro de la pose).
> - **Cliente:** PoseSentada.gd (PilotoSentado lo usa), ViajeroSentado.gd,
>   ViajerosCabina.gd (cuerpos, asientos en vuelo, cámara del pasaje, voces),
>   página PASAJE en MFDLienzo, «[E] Hablar con…» por el sistema de apuntar de
>   HangarInterior, reglas de asiento en el fantasma de DecoNave.
> - **Sin fundido** al aparecer y desaparecer: se embarca a los mandos, y
>   desde ahí no se ve el pasaje.
> - **Ropa** elegida sentada (tests/viajeros_ropa_fotos.gd): fuera los abrigos
>   con faldón. Piel, pelo y barba varían por semilla.
> - **Voces:** server/viajeros_voces/genera.js, 112 frases en 4 voces (Diego,
>   Fede, Laura, andrea).
> - **Bancos:** tests/asientos_pasaje.js, arbitro_viajeros.js (clases de
>   asiento), client/tests/arbitro_pose_sentada.gd y viajeros_juego_real.gd
>   (fase 2 incluida). Todos pasan.

## Qué entra y qué no

Entra:
- **Asientos de pasaje** que el piloto compra y coloca en su nave con el modo
  decoración que ya existe. Las plazas de la nave son los asientos que tiene.
- **Cada viajero tiene un cuerpo** sentado en su plaza, con un aspecto fijo
  (cuerpo, ropa, pelo) y reacciones según el confort y las G.
- **Voces**: las frases que ya dicen (queja, susto, aplauso, reseña) grabadas
  con F5, varias voces, que suenan desde su asiento.
- **Verlos en vuelo**: una página **PASAJE** en la pantalla de carga de la
  cabina, con una cámara del pasaje y el confort encima. La cabina queda
  delante del mamparo y desde los mandos no se ve a nadie.
- **Hablarles a pie** (con la nave posada): [E] junto a un viajero y dice
  quién es, qué quiere y cómo lo lleva.

No entra (Fase 3 y siguientes):
- Andar: hacer fila, subir por la rampa, ir hasta la plaza o levantarse. En
  esta fase aparecen sentados al embarcar y se esfuman al bajar.
- Los asientos de otras naves y la nave de pasaje del astillero.
- Que vean a los viajeros los jugadores de fuera de la nave.

## 1. Los asientos (kit nuevo con Blender)

Tres piezas de ámbito `nave` y categoría nueva `nave_pasaje`, prefijo `ps_`:

| pieza | plazas | ancho × fondo | precio | efecto |
|---|---|---|---|---|
| Banco de pasaje | 2 | 1,2 × 0,6 | barato | ninguno |
| Butaca | 1 | 0,7 × 0,75 | medio | sensibilidad a las G ×0,85 |
| Butaca acolchada | 1 | 0,75 × 0,8 | caro | ×0,7 y tarifa ×1,15 |

- Modelos con Blender (MCP), con el estilo industrial de la Laborer: armazón
  metálico, tapicería, cinturón y reposabrazos. Cada pieza lleva **anclas de
  plaza**: un vacío por plaza en el punto de la cadera y con el frente marcado.
  El catálogo las copia como `plazas: [{x, y, z}]` en coordenadas de la pieza.
- El color pasa por el arreglo sRGB (ver color-srgb-kits) **desde el script**,
  no con parche.
- Se venden en la tienda de decoración (DecoTienda), como el resto de `nv_`.

### Reglas del servidor (deco_nave.js + bodegas.js)

- Un asiento va en el suelo de las salas, como cualquier pieza, y además:
  - **delante necesita 0,7 m libres** (sin piezas ni cajas) para poder
    sentarse; en la Fase 3 esto se convierte en un camino desde la rampa;
  - si cae en una **zona de estiba**, esa planta deja de valer para las
    cajas: `Bodegas.validaCaja` y `buscaHueco` toman los asientos como
    obstáculos. Es la elección del oficio: más plazas o más bodega;
  - no se puede poner encima de cajas, ni quitar o mover si hay un viajero
    sentado (`asiento_ocupado`).
- **Plazas de la nave = suma de las plazas de sus asientos**, con un tope en
  ajustes (`viajeros_plazas_max`, 8). Sustituye a `viajeros_plazas`. Sin
  asientos, el tablón explica cómo conseguirlos y no deja aceptar.
- **Regalo de arranque**: la primera vez que un piloto abre la pestaña
  Viajeros, recibe dos butacas en el inventario de decoración (una sola vez,
  `ship.regaloAsientos`).

### Asignación de plaza

- Al embarcar, cada viajero recibe una plaza (`v.plaza = "<idPieza>:<n>"`),
  la primera libre. Si son del mismo encargo, van juntos: primero los bancos.
  Se guarda con el encargo (sobrevive a reinicios y saltos).
- La clase de la plaza multiplica la sensibilidad (`_malestar`) y la tarifa
  al liquidar. **Hay que repetir el árbitro de la Fase 1** con las tres clases:
  la acolchada no puede volver rentable la curvatura con miedosos.

## 2. Los cuerpos (cliente)

**`ViajerosCabina.gd`** (nuevo): vive en el interior de la nave (el mismo
marco que DecoNave) y monta un cuerpo por viajero a bordo en su plaza.

- **Aspecto fijo**, sacado de una semilla del viajero (id del encargo + n):
  cuerpo masculino o femenino, un atuendo civil (lista blanca: nada de
  armaduras ni monos de piloto), pelo y tono. El mismo viajero se ve igual
  siempre. El tipo se nota: el apurado lleva ropa de oficina y maletín, el
  turista algo llamativo y cámara.
- **Pose sentada**: se saca de `PilotoSentado.gd` a un ayudante común
  (`PoseSentada.gd`): la toma «Sentarse» congelada, respiración lenta y
  cinemática inversa de dos huesos para manos y pies. PilotoSentado pasa a
  usarlo (sin cambiar lo que se ve: banco de comparación de la pose del piloto).
- **Reacciones** (procedurales, sin animaciones nuevas en Blender):
  - inercia: el tronco y la cabeza se van al lado contrario de las G
    laterales y longitudinales que mide la predicción del cliente, con un
    muelle (acelerar los echa atrás, girar los ladea);
  - por confort: ≥70 relajado (el turista mira alrededor, el apurado mira el
    reloj); 40-70 se agarra a los reposabrazos; <40 cabeza gacha y manos a la
    cara;
  - susto (aterrizaje duro, curvatura): sacudida corta;
  - aplauso: las dos manos al centro con IK, en ritmo, 2-3 s;
  - el que se queja levanta la cabeza hacia la cámara de cabina.
- Al embarcar aparecen con un fundido y al bajar se van igual (Fase 2).
- **Rendimiento**: con 8 cuerpos y la nave lejos de la cámara, sin IK ni
  muelles; la página PASAJE a 10 fps y a 512 × 320, solo mientras se ve.

**Página PASAJE** (MFDLienzo, pantalla `carga`: BODEGA · CAJAS · PASAJE):
la imagen de una cámara en el techo del pasaje (SubViewport) con el nombre y
el confort de cada uno sobre su cabeza, y el bocadillo del último que habló.

**A pie** ([E] cerca de un viajero, nave posada): bocadillo con el nombre,
el tipo, el deseo y el confort, y una frase con voz según cómo va.

## 3. Voces

- `server/viajeros_voces/genera.js`, como el locutor de las carreras: graba
  con F5 las FRASES de viajeros.js en
  `client/assets/sonido/viajeros/<voz>/<hash>.mp3` más un `indice.json`.
  Seis voces (tres de hombre y tres de mujer, de las que ya hay en
  `D:\FASE8 VOICE\voices`). Cada viajero tiene la suya según su semilla y su
  cuerpo.
- Faltan frases: el susto, el viajero que reza y el «¡bravo!» del aplauso.
  Unas 15-20 variantes por momento y por tipo, en el tono de la Fase 1.
- Suenan en 3D desde la plaza, si estás a pie en la nave. Desde los mandos
  suenan por el intercomunicador (filtro de radio, más bajo), sin pisar a la
  IA de la nave (cola compartida con IANave para no hablar a la vez).

## 4. Red

- `s_viajeros` ya va solo al dueño. Se añade a cada viajero `plaza` y
  `aspecto` (la semilla). A los jugadores que viajan de pasajeros
  (a_bordo.js) les llega `s_viajeros_cabina`, la misma lista sin el dinero,
  para que vean los cuerpos.
- Las reacciones se calculan en cada cliente con las G que ya recibe: no hay
  mensajes nuevos por fotograma.

## 5. Bancos y árbitros

- `tests/viajeros.js` (amplía): asientos válidos e inválidos (fuera, encima
  de cajas, sin espacio delante, en estiba), cajas que no caben donde hay
  asientos, plazas = suma, asignación de plaza juntos, no quitar uno ocupado,
  regalo una sola vez.
- `tests/arbitro_viajeros.js`: las tres clases de plaza; sigue valiendo todo
  lo de la Fase 1.
- **Árbitro de la pose** (`client/tests/arbitro_pose_sentada.gd`, sin
  ventana): para cada asiento y los dos cuerpos con varios atuendos, la cadera
  en el cojín (ni hundida ni flotando), los pies en el suelo, las manos en el
  reposabrazos o el regazo, sin atravesar el respaldo, y la inercia sin
  pasarse de un ángulo. Y que el piloto quede igual que antes.
- `client/tests/viajeros_cabina_real.gd` (juego real, con el lanzador de la
  Fase 1): coloca dos butacas y un banco, acepta, embarca y comprueba los
  cuerpos en su plaza, la página PASAJE, un susto, el aplauso, [E] a pie y
  que una caja no se pueda poner sobre un asiento. Fotos de todo.

## 6. Orden de trabajo

1. Servidor: asientos en deco_nave/bodegas, plazas, asignación, regalo y
   ajustes; bancos.
2. Blender: kit `ps_` (3 piezas con anclas) y catálogo; fotos.
3. `PoseSentada.gd` sacado de PilotoSentado, más el árbitro de la pose.
4. `ViajerosCabina.gd`: cuerpos, aspecto y reacciones; fotos.
5. Página PASAJE y [E] a pie.
6. Voces: frases nuevas, genera.js y reproducción.
7. Árbitro de la Fase 1 con clases y banco del juego real; memoria y docs.

## Decisiones tomadas (cambiables)

- Asientos colocados por el jugador con el modo decoración (el pedido
  original), no posiciones fijas de fábrica.
- En la zona de estiba quitan bodega; en la de tripulación no (pero allí
  hay poco sitio).
- Sin animaciones nuevas en Blender: todo procedural sobre «Sentarse».
- Voces pregrabadas con F5 (como el locutor), no en tiempo real.
